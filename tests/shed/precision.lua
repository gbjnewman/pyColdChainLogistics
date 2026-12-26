-- Isolate native spoilage writes from power delivery, scheduling and transfers.
local Thermal = require("__pyColdChainLogistics__.shared.thermal")
local Preservation = require("__pyColdChainLogistics__.runtime.preservation")
local Perishables = require("__pyColdChainLogistics__.shared.perishables")
local M = {}

local cargo = "rich-biocrud"
local elapsed_ticks = 60 * 1795
-- Independent expectations from SPEC.md §4, in research order.
local targets = {
    {"cc-refrigerated-shed", {5, 6, 7, 8, 9, 10, 12, 14, 16, 18, 20}},
    {"cc-freezer-warehouse", {100, 150, 200, 300, 500, 750, 1000, 1500, 2500, 5000, 0}}
}

local function sample(qualities)
    local inventory = game.create_inventory(#qualities)
    for i, quality in ipairs(qualities) do
        local stack = inventory[i]
        assert(stack.set_stack{name = cargo, quality = quality.name, count = 1})
        stack.spoil_percent = 0.25
    end
    return inventory
end

local function start()
    local qualities = Perishables.get_supported_qualities(prototypes.quality)
    local control = sample(qualities)
    local durations, initial = {}, {}
    for i, quality in ipairs(qualities) do
        local stack = control[i]
        local ticks = assert(Perishables.get_eligible_spoil_ticks(stack.prototype, script.active_mods, quality.prototype))
        assert(stack.spoil_tick > game.tick + elapsed_ticks and stack.spoil_percent > 0)
        durations[quality.name] = ticks
        initial[i] = {name = quality.name, percent = stack.spoil_percent, deadline = stack.spoil_tick}
    end
    local timers = {[cargo] = durations}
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
                local inventory = sample(qualities)
                for i, before in ipairs(initial) do
                    assert(inventory[i].spoil_tick == before.deadline and inventory[i].spoil_percent == before.percent)
                end
                -- Start with an observed resident so every measured interval
                -- exercises the native write, including the first one.
                local _, observations = Preservation.apply(inventory, 0, game.tick, timers)
                cases[#cases + 1] = {inventory = inventory, observations = assert(observations),
                    interval = interval, credit = credit,
                    temp = temp, expected = elapsed_ticks * rate, visits = 0}
            end
        end
    end
    storage.precision = {start = game.tick, cases = cases, initial = initial, control = control,
        timers = timers}
end

local function report(run, inventory, label, control)
    local readings = {}
    for i, before in ipairs(run.initial) do
        local stack = inventory[i]
        assert(stack.valid_for_read and stack.name == cargo and stack.quality.name == before.name)
        local age = (stack.spoil_percent - before.percent) * run.timers[cargo][before.name]
        local deadline_age = elapsed_ticks - (stack.spoil_tick - before.deadline)
        if control then
            assert(deadline_age == elapsed_ticks and math.abs(age - elapsed_ticks) < 1e-5,
                "Untreated inventory did not age normally")
        end
        readings[i] = string.format("%s=%.6f/%d", before.name, age, deadline_age)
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
            expiry, case.observations = Preservation.apply(case.inventory, case.credit, game.tick,
                run.timers, case.observations)
            assert(expiry)
            case.visits = case.visits + 1
        end
    end
    if elapsed ~= elapsed_ticks then return end
    log("[CC-SHED] precision age in ticks from spoil_percent/spoil_tick, durations=" ..
        helpers.table_to_json(run.timers[cargo]))
    report(run, run.control, "untreated", true)
    for _, case in ipairs(run.cases) do
        assert(case.visits * case.interval == elapsed)
        report(run, case.inventory, string.format("C=%.1f interval=%d visits=%d expected=%.6f",
            case.temp, case.interval, case.visits, case.expected))
    end
    storage.precision = nil
    log(string.format("[CC-SHED] PASS precision cases=%d elapsed=%d", #run.cases, elapsed))
end

return M
