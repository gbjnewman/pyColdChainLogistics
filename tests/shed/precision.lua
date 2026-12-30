-- Isolate native spoilage writes from power delivery, scheduling and transfers.
local Thermal = require("__pyColdChainLogistics__.shared.thermal")
local Preservation = require("__pyColdChainLogistics__.runtime.preservation")
local Perishables = require("__pyColdChainLogistics__.shared.perishables")
local M = {}

local cargo = {"rich-biocrud", "animal-sample-01"}
local elapsed_ticks = 60 * 1795
-- Independent expectations from SPEC.md §4, in research order.
local targets = {
    {"cc-refrigerated-shed", {5, 6, 7, 8, 9, 10, 12, 14, 16, 18, 20}},
    {"cc-freezer-warehouse", {100, 150, 200, 300, 500, 750, 1000, 1500, 2500, 5000, 0}}
}

local function sample(items)
    local inventory = game.create_inventory(#items)
    for i, item in ipairs(items) do
        local stack = inventory[i]
        assert(stack.set_stack{name = item.name, quality = item.quality, count = 1})
        stack.spoil_percent = 0.25
    end
    return inventory
end

local function start()
    local qualities = Perishables.get_supported_qualities(prototypes.quality)
    local timers, initial = {}, {}
    for _, name in ipairs(cargo) do
        timers[name] = {}
        for _, quality in ipairs(qualities) do
            timers[name][quality.name] = assert(Perishables.get_eligible_spoil_ticks(
                prototypes.item[name], script.active_mods, quality.prototype))
            initial[#initial + 1] = {name = name, quality = quality.name}
        end
    end
    assert(timers[cargo[1]].normal ~= timers[cargo[2]].normal, "Expected two distinct spoil timers")
    local control = sample(initial)
    local first = 1
    for i, before in ipairs(initial) do
        local stack = control[i]
        assert(stack.spoil_tick > game.tick + elapsed_ticks and stack.spoil_percent > 0)
        before.percent, before.deadline = stack.spoil_percent, stack.spoil_tick
        if before.deadline < initial[first].deadline then first = i end
    end
    local cases = {}
    for _, target in ipairs(targets) do
        for level, multiplier in ipairs(target[2]) do
            local temp, watts = Thermal.parameters(target[1], level - 1)
            local rate = multiplier == 0 and 0 or 1 / multiplier
            for _, interval in ipairs({1, 60, 1795}) do
                -- The same maintenance interval always has the same credit.
                local joules = Thermal.request_watts(temp, temp, watts) * interval / 60
                local final, credit = Thermal.advance_temperature_and_preservation(temp, temp, watts, joules, interval)
                assert(final == temp and math.abs(interval - credit - interval * rate) < 1e-8)
                local inventory = sample(initial)
                for i, before in ipairs(initial) do
                    assert(inventory[i].spoil_tick == before.deadline and inventory[i].spoil_percent == before.percent)
                end
                -- Prime residence before measuring any credit.
                local expiry, observations, remainder = Preservation.apply(inventory, 0, game.tick, timers)
                assert(expiry == initial[first].deadline and remainder == 0)
                cases[#cases + 1] = {inventory = inventory, observations = assert(observations),
                    interval = interval, credit = credit, remainder = remainder,
                    temp = temp, rate = rate, visits = 0}
            end
        end
    end
    storage.precision = {start = game.tick, cases = cases, initial = initial, control = control,
        timers = timers, first = first, qualities = #qualities}
end

local function report(run, inventory, label, expected, remainder)
    local readings = {}
    for i, before in ipairs(run.initial) do
        local stack = inventory[i]
        assert(stack.valid_for_read and stack.name == before.name and stack.quality.name == before.quality)
        local age = (stack.spoil_percent - before.percent) * run.timers[before.name][before.quality]
        local deadline_age = elapsed_ticks - (stack.spoil_tick - before.deadline)
        local reading = string.format("%s/%s=%.6f/%d", before.name, before.quality, age, deadline_age)
        assert(math.abs(age - deadline_age) < 1e-5 and math.abs(deadline_age - expected - remainder) < 1e-5,
            label .. " native age mismatch " .. reading)
        if expected == 0 then assert(deadline_age == 0 and age == 0, "Stasis drift " .. reading) end
        readings[i] = reading
    end
    log("[CC-SHED] precision " .. label .. " " .. table.concat(readings, " "))
    inventory.destroy()
end

function M.tick(t)
    if t == 1 then return start() end
    local run = storage.precision
    if not run then return end
    local elapsed = game.tick - run.start
    for _, case in ipairs(run.cases) do
        if elapsed % case.interval == 0 then
            local expiry
            expiry, case.observations, case.remainder = Preservation.apply(case.inventory, case.credit, game.tick,
                run.timers, case.observations, case.remainder)
            assert(case.remainder >= 0 and case.remainder < 1)
            -- Every resident gets the same whole ticks, so the earliest slot stays first.
            local native = case.inventory[run.first].spoil_tick
            local age = elapsed - (native - run.initial[run.first].deadline)
            if expiry ~= native or math.abs(age - elapsed * case.rate - case.remainder) >= 1e-5 then
                error(string.format("C=%.1f interval=%d elapsed=%d native=%d reported=%s age=%d expected=%.9f remainder=%.17g",
                    case.temp, case.interval, elapsed, native, tostring(expiry), age, elapsed * case.rate, case.remainder))
            end
            case.visits = case.visits + 1
        end
    end
    if elapsed ~= elapsed_ticks then return end
    log("[CC-SHED] precision age in ticks from spoil_percent/spoil_tick, durations=" ..
        helpers.table_to_json(run.timers))
    report(run, run.control, "untreated", elapsed, 0)
    for _, case in ipairs(run.cases) do
        assert(case.visits * case.interval == elapsed)
        local expected = elapsed * case.rate
        report(run, case.inventory, string.format("C=%.1f interval=%d visits=%d expected=%.6f remainder=%.17g",
            case.temp, case.interval, case.visits, expected, case.remainder), expected, case.remainder)
    end
    storage.precision = nil
    log(string.format("[CC-SHED] PASS precision cases=%d elapsed=%d timers=%d qualities=%d",
        #run.cases, elapsed, #cargo, run.qualities))
end

return M
