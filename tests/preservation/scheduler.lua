local fixtures = require("tests.support.preservation-fixtures")
local config = require("script.config")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local research_force = require("tests.support.thermal-force")
local research = require("script.thermal-research")
local SPOILABLE_ITEM = fixtures.SPOILABLE_ITEM
local WAREHOUSE_POWER_CAPACITY = fixtures.WAREHOUSE_POWER_CAPACITY
local add_spoilable = fixtures.add_spoilable
local create_entity = fixtures.create_entity
local create_warehouse = fixtures.create_warehouse
local fill_inventory = fixtures.fill_inventory

return function()
    test("Count-neutral replacement detection", function()
        assert(prototypes.item.jellynut
            and prototypes.item.jellynut.get_spoil_ticks() > 0
            and executor.is_preservable("jellynut"),
            "The optimisation test requires a preservable Space Age jellynut item")

        config.skip_unchanged = true
        local fridge = create_entity("refrigerater", research_force(1))
        local inventory = fridge.get_inventory(defines.inventory.chest)
        local stack = add_spoilable(inventory)
        executor.probe_remove(fridge.unit_number)

        after_ticks(22, function()
            local entry = scheduler.entry_for(fridge.unit_number)
            assert(entry and entry.slot_state_ready and entry.count == 1,
                "The refrigerator did not establish its initial optimisation baseline")
            assert(entry.deadline and entry.deadline > entry.last,
                "The refrigerator did not record the original spoil deadline")

            local slot_index
            for i = 1, #inventory do
                if inventory[i].valid_for_read
                    and inventory[i].name == SPOILABLE_ITEM then
                    slot_index = i
                    break
                end
            end
            assert(slot_index, "Could not find the original test stack")

            assert(stack.set_stack { name = "jellynut", count = 1 },
                "Could not replace the test stack with jellynut")
            stack.spoil_tick = game.tick + 10000
            local replacement_spoil_tick = stack.spoil_tick

            local last = entry.last
            local remaining = entry.deadline - last
            local last_skipped_tick = last
                + math.floor((remaining - 1) / config.SKIP_DRIFT)
            local first_full_walk_tick = last_skipped_tick + 1

            -- Probe the two sides of the threshold directly. This avoids
            -- waiting hundreds of game ticks just to test the boundary.
            executor.process_entry(entry, last_skipped_tick)
            assert(entry.last == last,
                "The optimisation performed a full walk before the drift limit")
            assert(entry.slot_state[slot_index].name == SPOILABLE_ITEM,
                "The skipped walk changed the previous slot baseline")

            executor.process_entry(entry, first_full_walk_tick)
            local refreshed = scheduler.entry_for(fridge.unit_number)
            assert(refreshed and refreshed.last == first_full_walk_tick,
                "The optimisation did not perform a full walk at the drift limit")
            local observed = refreshed and refreshed.slot_state[slot_index]
            assert(observed and observed.name == "jellynut",
                "The full walk did not detect the count-neutral replacement: stack="
                    .. tostring(stack.name) .. ", state=" .. tostring(observed and observed.name)
                    .. ", force=" .. tostring(refreshed and refreshed.force_index)
                    .. "/" .. tostring(fridge.force.index)
                    .. ", rate=" .. tostring(refreshed and research.rate(refreshed))
                    .. ", last=" .. tostring(refreshed and refreshed.last)
                    .. ", deadline=" .. tostring(refreshed and refreshed.deadline)
                    .. ", full_walk=" .. tostring(first_full_walk_tick))
            assert(stack.spoil_tick == replacement_spoil_tick,
                "The replacement received preservation for time before it was observed")
        end)
    end)

    test("Legacy timing-state migration", function()
        local fridge = create_entity("refrigerater", research_force(1))
        add_spoilable(fridge.get_inventory(defines.inventory.chest))

        after_ticks(22, function()
            local entry = scheduler.entry_for(fridge.unit_number)
            assert(entry and entry.slot_state_ready,
                "The refrigerator did not establish a slot baseline before the simulated upgrade")

            storage.preservation_upgrade_test_unit = fridge.unit_number
            storage.preservation_state_version = 5
        end)
    end).after_reload_mods(function()
        after_ticks(2, function()
            local unit_number = storage.preservation_upgrade_test_unit
            assert(unit_number, "The simulated upgrade lost its test entity identifier")

            local entry = scheduler.entry_for(unit_number)
            assert(storage.preservation_state_version == 8,
                "The previous preservation state version was not migrated")
            assert(entry and entry.slot_state_ready == false,
                "The old preservation state retained a stale slot baseline")

            local entity = game.get_entity_by_unit_number(unit_number)
            if entity and entity.valid then
                entity.destroy { raise_destroy = true }
            end
            storage.preservation_upgrade_test_unit = nil
        end)
    end)

    test("Legacy refrigerator descriptor refresh", function()
        local fridge = create_entity("refrigerater", research_force(1))
        local entry = assert(scheduler.entry_for(fridge.unit_number))
        assert(entry.shared_thermal and entry.rate_key == nil,
            "A new refrigerator did not use the shared thermal descriptor")

        entry.shared_thermal = nil
        entry.force_index = nil
        entry.rate_key = "fridge"
        storage.preservation_state_version = 5

        after_ticks(2, function()
            assert(storage.preservation_state_version == 8,
                "The tracked-descriptor state version was not refreshed")
            local refreshed = scheduler.entry_for(fridge.unit_number)
            assert(refreshed and refreshed.shared_thermal and refreshed.rate_key == nil
                and refreshed.force_index == fridge.force.index,
                "The cached refrigerator descriptor was not refreshed")
            fridge.destroy { raise_destroy = true }
        end)
    end)

    test("Speed-adjusted probe budget", function()
        local previous_speed = game.speed
        local previous_probes = storage.probes
        local previous_window = config.reaction_window
        local ok, err = pcall(function()
            game.speed = 8
            config.reaction_window = config.PERIOD_MIN
            storage.probes = {}

            local probe_count = math.ceil(config.SLOT_BUDGET * 5)
            for i = 1, probe_count do
                storage.probes[i] = false
            end

            local budget = config.SLOT_BUDGET / game.speed
            local window = scheduler.probe_window()
            local probe_cost = #storage.probes / window
            assert(probe_cost <= budget * 0.25 + 1e-9,
                "Probe work exceeded one quarter of the speed-adjusted slot budget")
            assert(budget - probe_cost > 0,
                "Probe work exhausted the speed-adjusted slot budget")

            local period = scheduler.global_period()
            assert(period == period and period >= config.PERIOD_MIN and period <= config.PERIOD_MAX,
                "The scheduler produced an invalid refresh period at accelerated game speed")
        end)

        game.speed = previous_speed
        config.reaction_window = previous_window
        storage.probes = previous_probes
        assert(ok, err)
    end)

    test("Large-factory workload bounds", function()
        local unit_numbers = {}
        local expected_slots = 0

        for i = 1, 50 do
            local fridge = create_entity("refrigerater", research_force(1))
            local inventory = fridge.get_inventory(defines.inventory.chest)
            expected_slots = expected_slots + fill_inventory(inventory)
            unit_numbers[#unit_numbers + 1] = fridge.unit_number
        end

        for i = 1, 10 do
            local warehouse, proxy = create_warehouse()
            proxy.energy = WAREHOUSE_POWER_CAPACITY
            local inventory = warehouse.get_inventory(defines.inventory.chest)
            expected_slots = expected_slots + fill_inventory(inventory)
            unit_numbers[#unit_numbers + 1] = warehouse.unit_number
        end

        local function visit_all()
            local scanned = 0
            for _, unit_number in ipairs(unit_numbers) do
                for _, key in ipairs(scheduler.chunk_keys(unit_number)) do
                    local entry = scheduler.entry_for(key)
                    assert(entry, "A tracked inventory chunk disappeared from the scheduler")
                    assert(entry.to - entry.from + 1 <= config.MAX_ENTRY_SLOTS,
                        "A scheduler entry exceeded the configured slot limit")

                    entry.count = nil
                    if entry.shared_thermal then
                        assert(entry.force_index == entry.entity.force.index
                            and research.rate(entry) == 5,
                            "A factory refrigerator did not use its owning force's Thermal Engineering 1")
                    end
                    local cost = executor.process_entry(entry, game.tick)
                    local expected_cost = entry.to - entry.from + 1
                    assert(cost == expected_cost,
                        "An inventory visit scanned " .. tostring(cost) .. " of "
                            .. tostring(expected_cost) .. " slots for " .. tostring(key)
                            .. " (kind=" .. tostring(entry.kind)
                            .. ", rate=" .. tostring(entry.rate)
                            .. ", proxy_energy=" .. tostring(entry.proxy and entry.proxy.energy) .. ")")
                    assert(cost <= config.MAX_ENTRY_SLOTS,
                        "An inventory visit exceeded the configured slot limit")
                    scanned = scanned + cost
                end
            end
            return scanned
        end

        local initial_scanned = visit_all()
        assert(initial_scanned == expected_slots,
            "The initial workload visit scanned " .. tostring(initial_scanned)
                .. " of " .. tostring(expected_slots) .. " expected inventory slots")

        local total_work = 0
        local total_demand = 0
        for _, entry in ipairs(storage.queue) do
            total_work = total_work + entry.work
            total_demand = total_demand + (entry.rate or 0)
        end
        assert(total_work == storage.total_work,
            "The scheduler's total-work counter diverged from its queue")
        assert(math.abs(total_demand - storage.demand) < 0.000001,
            "The scheduler's demand counter diverged from its queue")
        local period = scheduler.global_period()
        assert(period >= config.PERIOD_MIN and period <= config.PERIOD_MAX,
            "The global scheduler period escaped its configured bounds")

        -- Force a due burst through the real scheduler. A tick may spend its
        -- available credit plus at most one inventory entry.
        for _, unit_number in ipairs(unit_numbers) do
            for _, key in ipairs(scheduler.chunk_keys(unit_number)) do
                local entry = scheduler.entry_for(key)
                scheduler.expedite(entry, game.tick)
            end
        end

        local grant = storage.credit + storage.demand
        if grant > storage.demand then grant = storage.demand end
        local spent = 0
        local visits = 0
        scheduler.tick(game.tick, function(entry, tick)
            visits = visits + 1
            local cost = executor.process_entry(entry, tick)
            spent = spent + cost
            return cost
        end)
        assert(visits > 0, "The scheduler did not process any entries in the due burst")
        assert(spent <= math.max(grant, 0) + config.MAX_ENTRY_SLOTS,
            "The scheduler spent more than its available credit plus one entry")
        assert(math.abs(storage.credit - (grant - spent)) < 0.000001,
            "The scheduler did not carry the actual work cost into its credit")

        after_ticks(22, function()
            local profiler = helpers.create_profiler()
            local scanned = visit_all()
            profiler.stop()

            assert(scanned == expected_slots,
                "The steady-state workload did not scan every inventory slot")
            helpers.write_file("preservation-benchmark.txt", {
                "",
                "50 refrigerators, 10 powered warehouses, ",
                expected_slots,
                " slots: ",
                profiler,
            })
        end)
    end)

    require("tests.preservation.scheduler-speed")()
end
