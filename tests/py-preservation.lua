--- Native Factorio test, run only with the decay test fixture and --test-arg.
-- The same refrigerator and natural-control chest receive actual Py items
-- with equal remaining life. Measure when each stack really decays, not
-- merely whether its displayed freshness increases.
local config = require("script.config")
local research_test = require("tests.research-unlocks")
local storage_test = require("tests.storage-variants")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local research = require("script.thermal-research")
local research_force = require("tests.support.thermal-force")

local ITEM_NAMES = {"acetaldehyde", "petri-dish-bacteria", "agar", "yotoi-fruit"}
local EXPECTED_NUCLEAR_ITEM_NAMES = {"pu-239", "u-238", "th-233", "high-energy-waste-1"}
-- Independent expected outcomes from the pinned Py prototype audit.
local NATURAL_TRANSFORMATIONS = {
    {name = "redhot-coke", result = "coke"},
    {name = "time-crystal", result = "time-crystal"},
    {name = "charged-auog", result = "auog"},
    {name = "charged-dingrit", result = "dingrits"},
}
local natural_results = {}
for _, item in ipairs(NATURAL_TRANSFORMATIONS) do
    natural_results[item.name] = item.result
    assert(prototypes.item[item.name] and prototypes.item[item.result],
        "Missing Py transformation: " .. item.name)
end

-- Test every spoilable item in Py's nuclear subgroup, not just the items
-- known when this test was written. New Py nuclear materials must stay excluded.
local NUCLEAR_ITEM_NAMES = {}
local nuclear_item_set = {}
for name, prototype in pairs(prototypes.item) do
    local subgroup = prototype.subgroup
    if subgroup and subgroup.name == "py-nuclear" then
        local spoil_ticks = prototype.get_spoil_ticks()
        if spoil_ticks and spoil_ticks > 0 then
            NUCLEAR_ITEM_NAMES[#NUCLEAR_ITEM_NAMES + 1] = name
            nuclear_item_set[name] = true
        end
    end
end
table.sort(NUCLEAR_ITEM_NAMES)

for _, name in ipairs(EXPECTED_NUCLEAR_ITEM_NAMES) do
    assert(nuclear_item_set[name],
        "Expected spoilable item missing from the Py nuclear subgroup: " .. name)
end
assert(#NUCLEAR_ITEM_NAMES > 0, "No spoilable items found in the Py nuclear subgroup")
local TEST_ITEMS = {}
for _, name in ipairs(ITEM_NAMES) do
    TEST_ITEMS[#TEST_ITEMS + 1] = {name = name, preservable = true}
end
for _, name in ipairs(NUCLEAR_ITEM_NAMES) do
    TEST_ITEMS[#TEST_ITEMS + 1] = {name = name, preservable = false}
end
-- Append these after the existing matrix so capacity-limited cases retain
-- all their previous coverage. The large warehouse cases test every item.
for _, item in ipairs(NATURAL_TRANSFORMATIONS) do
    TEST_ITEMS[#TEST_ITEMS + 1] = {name = item.name, preservable = false}
end
local RATES = {1, 5, 10, 20}
-- Use partially aged stacks to keep the native run short enough for CI.
-- Report the loaded fresh lifespan too, so the tested rate can be interpreted
-- in terms of actual Py prototypes. 480 ticks = 8 game seconds remaining.
local REMAINING = 480

-- Time crystals transform into themselves. Their new deadline, rather than
-- their name, distinguishes a natural rollover from the original stack.
local function transformed(stack, name, deadline)
    if not stack.valid_for_read or stack.name ~= name then return true end
    return natural_results[name] == name and game.tick >= deadline
        and stack.spoil_tick ~= deadline
end

local function assert_natural_result(stack, name)
    local expected = natural_results[name]
    if expected then
        assert(stack.valid_for_read and stack.name == expected and stack.count == 1,
            "Wrong natural transformation result: " .. name)
    end
end

local state
local rate_index = 1

local function create(surface, name, x, force)
    surface.request_to_generate_chunks({x, 0}, 1)
    surface.force_generate_chunk_requests()
    local position = assert(surface.find_non_colliding_position(name, {x, 0}, 64, 1),
        "No position for " .. name)
    return assert(surface.create_entity{
        name = name, position = position, force = force or game.forces.player,
        raise_built = true,
    }, "Could not create " .. name)
end

local function begin()
    assert(settings.startup["py-enable-decay"].value, "Py decay must be enabled")
    if rate_index == 1 then
        log("PY-DECAY configuration: " .. (script.active_mods["pyhardmode"] and "pyhard" or "py"))
        research_test.run()
        storage_test.run()
        log("PY-DECAY storage matrix PASS")
        log("PY-DECAY research matrix PASS")
        log("PY-DECAY nuclear subgroup coverage: " .. #NUCLEAR_ITEM_NAMES .. " spoilable items")
        assert(config.rates.fridge == 5 and config.rates.wagon == 10
            and config.rates.inserter == 20 and config.rates.warehouse == 0
            and config.rates.platform == 0, "Unexpected rates in the fresh Py save")
    end
    local rate = RATES[rate_index]
    local old_rates = {}
    for key, value in pairs(config.rates) do old_rates[key] = value end
    config.rates.fridge = rate
    executor.record_rate_change(game.tick, old_rates, config.rates)

    local surface = game.surfaces.nauvis
    local fridge = create(surface, "refrigerater", 0)
    -- The PyHardMode steel chest has only 20 slots; the full nuclear
    -- subgroup matrix needs more. Use an ordinary, non-refrigerated Py
    -- warehouse as the natural-decay control for every item.
    local ordinary = create(surface, "py-warehouse-basic", 8)
    local start = game.tick
    local warm = ordinary.get_inventory(defines.inventory.chest)
    assert(#warm >= #TEST_ITEMS,
        "Natural-decay control inventory is too small for the Py decay matrix")
    local cases = {}
    local function insert_stack(stack, name)
        assert(stack.set_stack{name = name, count = 1}, "Cannot insert " .. name)
        stack.spoil_tick = start + REMAINING
        assert(stack.spoil_tick == start + REMAINING, "Unexpected initial spoil tick")
    end
    for i, item in ipairs(TEST_ITEMS) do
        local proto = assert(prototypes.item[item.name], "Missing Py item " .. item.name)
        assert(proto.get_spoil_ticks() > REMAINING,
            item.name .. " is not an active spoilable Py item")
        if item.preservable then
            assert(proto.subgroup.name ~= "py-nuclear",
                item.name .. " should be a biological preservation control")
        else
            assert(proto.subgroup.name == "py-nuclear" or natural_results[item.name],
                item.name .. " is not an expected natural transformation")
        end
        insert_stack(warm[i], item.name)
    end
    local function add_case(entity, expected_rate, last_chunk)
        local inv = entity.get_inventory(defines.inventory.chest)
        -- Smaller PyHardMode chests cannot hold the entire matrix.
        -- Test the largest prefix they can contain; the large warehouse
        -- cases cover all exclusions at each research preservation level.
        local items = TEST_ITEMS
        if #inv < #TEST_ITEMS then
            items = {}
            for i = 1, #inv do
                items[i] = TEST_ITEMS[i]
            end
        end
        assert(#items > 0, "Test inventory has no slots for the Py decay matrix")
        local offset = last_chunk and (#inv - #items) or 0
        local keys = scheduler.chunk_keys(entity.unit_number)
        for _, key in ipairs(keys) do
            local entry = assert(scheduler.entry_for(key))
            if expected_rate then
                assert(entry.shared_thermal and research.rate(entry) == expected_rate,
                    "Wrong research rate on " .. entity.name)
            else
                assert(not entry.shared_thermal, "Legacy control unexpectedly uses shared research")
            end
            assert(entry.to - entry.from + 1 <= config.MAX_ENTRY_SLOTS,
                "Chunk exceeded scheduler work cap")
            assert(entry.kind == "container" and not entry.proxy,
                "Passive refrigeration created a powered warehouse proxy")
        end
        local records = {}
        for i, item in ipairs(items) do
            local name = item.name
            local proto = assert(prototypes.item[name], "Missing Py item " .. name)
            local fresh = proto.get_spoil_ticks()
            assert(fresh > REMAINING, name .. " is not an active spoilable Py item")
            if item.preservable then
                assert(proto.subgroup.name ~= "py-nuclear",
                    name .. " should be eligible for preservation")
            else
                assert(proto.subgroup.name == "py-nuclear" or natural_results[name],
                    name .. " is not an expected natural transformation")
            end
            insert_stack(inv[offset + i], name)
            local record = {
                name = name,
                fresh = fresh,
                slot = offset + i,
                preservable = item.preservable,
                original_spoil_tick = start + REMAINING,
            }
            if rate == 1 and item.preservable then
                -- Rate 1 bypasses inventory recovery entirely.
                record.first_seen = 0
                record.first_remaining = REMAINING
            end
            records[i] = record
        end
        cases[#cases + 1] = {entity = entity, inventory = inv, records = records, keys = keys}
    end
    add_case(fridge)
    if rate_index > 1 then
        local tier = rate_index - 1
        local force = research_force(tier)
        add_case(create(surface, "refrigerated-steel-chest-mk1", 16, force), rate)
        -- Exercise the last chunks of the inherited Full Py/PyHardMode
        -- warehouse capacity rather than measuring only the first chunk.
        add_case(create(surface, "refrigerated-py-warehouse-basic-mk1", 28, force),
            rate, true)
        -- Cover all new sizes and the actual logistic inventory path. Keep
        -- the cases spread out and use the last chunk of each large entity.
        for index, ordinary in ipairs({
            "storage-chest", "active-provider-chest", "py-shed-basic",
            "py-storehouse-basic", "py-deposit-basic", "py-warehouse-requester",
            "py-deposit-buffer",
        }) do
            add_case(create(surface, "refrigerated-" .. ordinary .. "-mk1",
                -16 * index, force), rate, true)
        end
    end
    local inserter_cases = {}
    if rate_index == 1 then
        local function add_inserter(name, x)
            local inserter = create(surface, "refrigerated-inserter-mk1", x, research_force(1))
            inserter.disabled_by_script = true
            local held = inserter.held_stack
            insert_stack(held, name)
            inserter_cases[#inserter_cases + 1] = {
                entity = inserter, stack = held, name = name,
                original_spoil_tick = start + REMAINING,
            }
        end
        add_inserter("pu-239", 48)
        for i, item in ipairs(NATURAL_TRANSFORMATIONS) do
            add_inserter(item.name, 240 + i * 12)
        end
    end
    state = {
        rate = rate, start = start, ordinary = ordinary, warm = warm,
        cases = cases, inserter_cases = inserter_cases,
    }
end

local decay_done = false
local function observe()
    local tick = game.tick
    local s = state
    local elapsed = tick - s.start
    local all_decayed = true
    for _, case in ipairs(s.cases) do
        for i, record in ipairs(case.records) do
            local cold, warm = case.inventory[record.slot], s.warm[i]
            local chunk = math.floor((record.slot - 1) / config.MAX_ENTRY_SLOTS)
            local entry = assert(scheduler.entry_for(
                scheduler.chunk_key(case.entity.unit_number, chunk)), "Untracked cold storage")
            -- Initial inventory discovery is intentionally conservative.
            if record.preservable and not record.first_seen
                and entry.slot_state and entry.slot_state[record.slot] then
                assert(cold.valid_for_read and cold.name == record.name,
                    "Item decayed before first observation")
                record.first_seen = entry.last - s.start
                record.first_remaining = cold.spoil_tick - entry.last
            elseif not record.preservable and entry.slot_state_ready
                and not record.checked then
                assert(not (entry.slot_state and entry.slot_state[record.slot]),
                    record.name .. " entered the preservation slot baseline")
                record.checked = true
            end
            local deadline = record.original_spoil_tick
            if not record.preservable and not record.cold_elapsed
                and not transformed(cold, record.name, deadline) then
                assert(cold.spoil_tick == deadline,
                    record.name .. " had its natural decay deadline extended")
            end
            if not record.warm_elapsed and transformed(warm, record.name, deadline) then
                record.warm_elapsed = elapsed
                assert_natural_result(warm, record.name)
                assert(math.abs(elapsed - REMAINING) <= 1,
                    record.name .. ": natural decay did not match its initial spoil tick")
            end
            if not record.cold_elapsed and transformed(cold, record.name, deadline) then
                record.cold_elapsed = elapsed
                assert_natural_result(cold, record.name)
                if record.preservable then
                    assert(record.first_seen, "Cold item decayed without a baseline")
                    local nominal = record.first_seen + record.first_remaining * s.rate
                    local tolerance = (config.PERIOD_MIN + 2) * s.rate
                    assert(elapsed >= nominal - tolerance and elapsed <= nominal + 2,
                        string.format("%s %s at %dx: expiry %d, expected %d +/- %d",
                            case.entity.name, record.name, s.rate, elapsed, nominal, tolerance))
                else
                    assert(math.abs(elapsed - REMAINING) <= 1,
                        record.name .. ": refrigeration changed its natural decay time")
                end
            end
            if record.cold_elapsed and record.warm_elapsed and not record.preservable then
                assert(math.abs(record.cold_elapsed - record.warm_elapsed) <= 1,
                    record.name .. ": refrigerated decay differed from the natural control")
            end
            if not (record.cold_elapsed and record.warm_elapsed) then all_decayed = false end
        end
    end
    for _, case in ipairs(s.inserter_cases) do
        local entry = assert(scheduler.entry_for(case.entity.unit_number),
            "Refrigerated inserter was not registered")
        if entry.last > s.start and not case.checked then
            assert(entry.deadline == nil and entry.stack_state == nil,
                case.name .. " was tracked for inserter preservation")
            case.checked = true
        end
        if not case.elapsed then
            if not transformed(case.stack, case.name, case.original_spoil_tick) then
                assert(case.stack.spoil_tick == case.original_spoil_tick,
                    "Refrigerated inserter extended the decay deadline: " .. case.name)
            else
                case.elapsed = elapsed
                assert(case.checked, "The scheduler did not observe the excluded held item")
                assert_natural_result(case.stack, case.name)
                assert(math.abs(elapsed - REMAINING) <= 1,
                    case.name .. " in an inserter did not decay naturally")
            end
        end
        if not case.elapsed then all_decayed = false end
    end

    assert(elapsed <= REMAINING * s.rate + 2, "Item failed to decay within its expected lifetime")
    if not all_decayed then return end

    for _, case in ipairs(s.cases) do
        for _, record in ipairs(case.records) do
            if record.preservable then
                log(string.format("PY-DECAY %s | %s | rate=%dx | fresh=%d ticks | normal=%d ticks | cold=%d ticks | first_seen=%d ticks | observed=%.2fx",
                    case.entity.name, record.name, s.rate, record.fresh, record.warm_elapsed,
                    record.cold_elapsed, record.first_seen, record.cold_elapsed / record.warm_elapsed))
            else
                log(string.format("PY-DECAY EXCLUSION %s | %s | normal=%d ticks | cold=%d ticks",
                    case.entity.name, record.name, record.warm_elapsed, record.cold_elapsed))
            end
        end
        case.entity.destroy{raise_destroy = true}
    end
    for _, case in ipairs(s.inserter_cases) do case.entity.destroy{raise_destroy = true} end
    s.ordinary.destroy{raise_destroy = true}
    state = nil
    rate_index = rate_index + 1
    if rate_index > #RATES then
        log("PY-DECAY PASS: biological preservation, Py nuclear and natural transformation exclusions, legacy rates, shared research levels and natural controls")
        decay_done = true
    end
end

-- Verify the actual new freezer's native power profile and the last
-- inventory chunk on both Full Py and PyHardMode.
local trial
local function cold_trial()
    local surface = game.surfaces.nauvis
    if not trial then
        local freezer = create(surface, "freezing-py-warehouse-basic", 60)
        local pos = freezer.position
        local proxy = assert(surface.find_entity(config.COLD_PROXY_NAME, pos))
        local entry = assert(scheduler.entry_for(freezer.unit_number))
        local inv = freezer.get_inventory(defines.inventory.chest)
        local keys = scheduler.chunk_keys(freezer.unit_number)
        assert(#keys > 1 and storage.warehouse_index[freezer.unit_number] == entry.key)
        for _, key in ipairs(keys) do
            assert(scheduler.entry_for(key).cold_state == entry.cold_state,
                "Powered warehouse allocated multiple cold states")
        end
        assert(proxy.energy == 0 and entry.cold_state.level == 0)
        local hard = script.active_mods["pyhardmode"] ~= nil
        local capacity = hard and 9000000000 or 3000000000
        local maintenance = hard and 15000000 or 10000000
        assert(proxy.electric_buffer_size == capacity, "Incorrect native thermal profile")
        local pole = assert(surface.create_entity{
            name = "substation", position = {x = pos.x + 5, y = pos.y},
            force = freezer.force,
        })
        local generator = assert(surface.create_entity{
            name = "electric-energy-interface", position = {x = pos.x + 8, y = pos.y},
            force = freezer.force,
        })
        generator.power_production = 100000000 / 60 -- 100 MW; runtime values are J/tick.
        generator.power_usage = 0
        generator.energy = generator.electric_buffer_size
        trial = {start = game.tick, freezer = freezer, proxy = proxy, entry = entry,
            pole = pole, generator = generator, capacity = capacity, maintenance = maintenance,
            stack = inv[#inv], nuclear_stack = inv[#inv - 1]}
        return
    end
    local t = trial
    if t.done then return end
    local elapsed = game.tick - t.start
    local charge_ticks = math.ceil(t.capacity / (2 * t.maintenance) * 60)
    local warm_ticks = math.ceil(t.capacity / t.maintenance * 60)
    local outage_tick = charge_ticks + 120
    for _, case in ipairs(t.natural_cases or {}) do
        if not case.elapsed then
            if not transformed(case.stack, case.name, case.deadline) then
                assert(case.stack.spoil_tick == case.deadline,
                    "Powered freezer extended " .. case.name)
            else
                case.elapsed = game.tick - t.nuclear_inserted
                assert_natural_result(case.stack, case.name)
                assert(math.abs(case.elapsed - REMAINING) <= 1,
                    case.name .. " did not transform naturally in the freezer")
                log("PY-DECAY COLD EXCLUSION PASS: " .. case.name)
            end
        end
    end
    if t.nuclear_deadline and not t.nuclear_elapsed then
        if t.nuclear_stack.valid_for_read and t.nuclear_stack.name == "pu-239" then
            assert(t.nuclear_stack.spoil_tick == t.nuclear_deadline,
                "Powered freezing extended a Py nuclear decay deadline")
        else
            t.nuclear_elapsed = game.tick - t.nuclear_inserted
            assert(math.abs(t.nuclear_elapsed - REMAINING) <= 1,
                "Py nuclear item in a fully cold freezer did not decay naturally")
            log("PY-DECAY COLD EXCLUSION PASS: nuclear decay continued at full cold")
        end
    end
    if elapsed == 60 then
        t.charge = t.proxy.energy
        assert(math.abs(t.charge - t.maintenance * 2) < t.maintenance * 0.15,
            "Wrong native charging power: " .. t.charge)
        assert(t.entry.cold_state.level > 0 and t.entry.cold_state.level < 0.02)
    elseif elapsed == charge_ticks + 60 then
        assert(t.proxy.energy >= t.capacity * 0.999, "Native freezer did not reach full cold on schedule")
        assert(t.entry.cold_state.level >= 0.999)
        assert(t.stack.set_stack{name = ITEM_NAMES[1], count = 1})
        t.stack.spoil_tick = game.tick + REMAINING
        assert(t.nuclear_stack.set_stack{name = "pu-239", count = 1})
        t.nuclear_stack.spoil_tick = game.tick + REMAINING
        t.nuclear_deadline = t.nuclear_stack.spoil_tick
        t.nuclear_inserted = game.tick
        local inv = t.freezer.get_inventory(defines.inventory.chest)
        t.natural_cases = {}
        for i, item in ipairs(NATURAL_TRANSFORMATIONS) do
            local stack = inv[#inv - 1 - i]
            assert(stack.set_stack{name = item.name, count = 1})
            stack.spoil_tick = game.tick + REMAINING
            t.natural_cases[i] = {stack = stack, name = item.name, deadline = stack.spoil_tick}
            local key = scheduler.chunk_key(t.freezer.unit_number,
                math.floor((#inv - 2 - i) / config.MAX_ENTRY_SLOTS))
            scheduler.expedite(assert(scheduler.entry_for(key)), game.tick)
        end
        local chunk = math.floor((#inv - 2)
            / config.MAX_ENTRY_SLOTS)
        local nuclear_entry = assert(scheduler.entry_for(
            scheduler.chunk_key(t.freezer.unit_number, chunk)),
            "Freezer's nuclear item chunk was not registered")
        scheduler.expedite(nuclear_entry, game.tick)
    elseif elapsed == outage_tick then
        assert(t.proxy.energy >= t.capacity * 0.999 and t.entry.cold_state.level >= 0.999)
        t.baseline = t.stack.spoil_tick
        t.generator.destroy()
    elseif elapsed == outage_tick + 60 then
        local loss = t.capacity - t.proxy.energy
        assert(math.abs(loss - t.maintenance) < t.maintenance * 0.15,
            "Wrong native thermal loss: " .. loss)
        assert(t.entry.cold_state.level < 1 and t.entry.cold_state.level > 0.99)
        assert(t.stack.valid_for_read and t.stack.spoil_tick > t.baseline,
            "Tail chunk stopped preserving immediately on power cut")
        t.loss = loss
    elseif elapsed == outage_tick + warm_ticks + 60 then
        assert(t.proxy.energy <= t.maintenance / 60 and t.entry.cold_state.level <= 0.001,
            "Native freezer did not warm to ambient on schedule")
        local pos = t.freezer.position
        t.generator = assert(surface.create_entity{
            name = "electric-energy-interface", position = {x = pos.x + 8, y = pos.y},
            force = t.freezer.force,
        })
        t.generator.power_production = 100000000 / 60 -- 100 MW; runtime values are J/tick.
        t.generator.power_usage = 0
        t.generator.energy = t.generator.electric_buffer_size
    elseif elapsed == outage_tick + warm_ticks + 120 then
        assert(t.nuclear_elapsed, "Nuclear item was not observed decaying in the freezer")
        for _, case in ipairs(t.natural_cases) do
            assert(case.elapsed, case.name .. " was not observed transforming in the freezer")
        end
        assert(t.entry.cold_state.level > 0 and t.entry.cold_state.level < 0.02,
            "Freezer did not resume cooling after an outage")
        log(("PY-DECAY COLD PASS: capacity=%g J charge=%g J/s loss=%g J/s charge_ticks=%d warm_ticks=%d restored_temperature=%.3fC"):format(
            t.capacity, t.charge, t.loss, charge_ticks, warm_ticks, -100 * t.entry.cold_state.level))
        t.freezer.destroy{raise_destroy = true}
        t.pole.destroy()
        t.generator.destroy()
        t.done = true
    end
end

-- Controlled route using actual Py item stacks: 10 seconds uncooled,
-- 60 seconds in one passive storage tier, then back to ordinary storage.
-- Scripted inventory transfers retain freshness; the test does not pretend
-- that a factory's actual belt, loader or train transit time is known.
local route
local function mixed_route()
    if not route then
        local surface = game.surfaces.nauvis
        local warm = create(surface, "steel-chest", 160)
        local inv = warm.get_inventory(defines.inventory.chest)
        route = {start = game.tick, warm = warm, cases = {}}
        for tier, rate in ipairs({5, 10, 20}) do
            local entity = create(surface, "refrigerated-steel-chest-mk1", 160 + tier * 12, research_force(tier))
            local cold = entity.get_inventory(defines.inventory.chest)[1]
            assert(inv[tier].set_stack{name = "acetaldehyde", count = 1})
            assert(inv[tier].spoil_tick == game.tick + 1800, "Unexpected fresh Py lifespan")
            route.cases[tier] = {entity = entity, cold = cold, warm = inv[tier], rate = rate}
        end
        return
    end
    if route.done then return end
    local elapsed = game.tick - route.start
    if elapsed == 600 then
        for _, c in ipairs(route.cases) do
            local deadline = c.warm.spoil_tick
            assert(deadline - game.tick == 1200, "Ordinary transport was preserved")
            assert(c.cold.transfer_stack(c.warm) and not c.warm.valid_for_read)
            assert(c.cold.spoil_tick == deadline, "Cold transfer changed incoming freshness")
        end
    elseif elapsed == 4200 then
        local previous = 0
        for _, c in ipairs(route.cases) do
            assert(c.cold.valid_for_read and c.cold.name == "acetaldehyde", "Buffer failed to preserve item")
            local deadline = c.cold.spoil_tick
            local remaining = deadline - game.tick
            local nominal = 1200 - 3600 / c.rate
            -- Discovery and the final partial refresh lose a small amount
            -- of credited cold residence, never grant extra time.
            assert(remaining <= nominal + 2 and remaining >= nominal - 120,
                ("Mixed route %dx remaining=%d, nominal=%d"):format(c.rate, remaining, nominal))
            assert(remaining > previous, "Higher tier failed to improve useful delivery life")
            previous = remaining
            assert(c.warm.transfer_stack(c.cold) and not c.cold.valid_for_read)
            assert(c.warm.spoil_tick == deadline, "Warm transfer changed outgoing freshness")
            c.deadline = deadline
            log(("PY-DECAY ROUTE %dx: 600 warm ticks + 3600 cold ticks, remaining=%d ticks; nominal=%d"):format(
                c.rate, remaining, nominal))
        end
    elseif elapsed > 4200 then
        local done = true
        for _, c in ipairs(route.cases) do
            if not c.expired then
                local valid = c.warm.valid_for_read and c.warm.name == "acetaldehyde"
                if valid then
                    assert(c.warm.spoil_tick == c.deadline, "Warm storage received recovery")
                    assert(game.tick <= c.deadline + 1, "Warm route failed to decay")
                    done = false
                else
                    assert(math.abs(game.tick - c.deadline) <= 1, "Warm route decay deadline changed")
                    c.expired = true
                end
            end
        end
        if done then
            for _, c in ipairs(route.cases) do c.entity.destroy{raise_destroy = true} end
            route.warm.destroy{raise_destroy = true}
            route.done = true
            log("PY-DECAY ROUTE PASS: useful cold buffer life and normal decay on return")
        end
    end
end

script.on_nth_tick(1, function()
    cold_trial()
    if not decay_done then
        if state then observe() else begin() end
    end
    mixed_route()
    if decay_done and trial.done and route.done then
        log("PY-DECAY COMPLETE PASS")
        script.finish_test(true)
    end
end)
