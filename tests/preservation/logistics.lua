local fixtures = require("tests.support.preservation-fixtures")
local config = require("script.config")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local SPOILABLE_ITEM = fixtures.SPOILABLE_ITEM
local WAREHOUSE_POWER_CAPACITY = fixtures.WAREHOUSE_POWER_CAPACITY
local add_spoilable = fixtures.add_spoilable
local add_spoilable_at = fixtures.add_spoilable_at
local create_entity = fixtures.create_entity
local create_platform = fixtures.create_platform
local create_platform_bay = fixtures.create_platform_bay
local create_preservation_wagon = fixtures.create_preservation_wagon
local create_warehouse = fixtures.create_warehouse
local extend_platform = fixtures.extend_platform
local register_fixture = fixtures.register_fixture
local set_rate = fixtures.set_rate
local register_fixture = fixtures.register_fixture
local reserve_position = fixtures.reserve_position

return function()
    test("Independent equipment preservation rates", function()
        set_rate("fridge", 1)
        set_rate("wagon", 5)
        set_rate("inserter", 0)
        set_rate("warehouse", 0)
        set_rate("platform", 1)

        local fridge = create_entity("refrigerater")
        local wagon = create_preservation_wagon()
        local inserter = create_entity("preservation-fast-inserter")
        local warehouse, proxy = create_warehouse()
        proxy.energy = WAREHOUSE_POWER_CAPACITY

        local platform, hub = create_platform()
        extend_platform(platform, 4, 7)
        create_platform_bay(
            platform, "preservation-platform-warehouse", { x = 6, y = 0 }, "normal")
        local inventory = hub.get_inventory(defines.inventory.hub_main)
        local first_bonus_slot = hub.prototype.get_inventory_size(
            defines.inventory.hub_main, hub.quality.name) + 1

        local fridge_entry = scheduler.entry_for(fridge.unit_number)
        local wagon_entry = scheduler.entry_for(wagon.unit_number)
        local inserter_entry = scheduler.entry_for(inserter.unit_number)
        local warehouse_entry = scheduler.entry_for(warehouse.unit_number)
        local platform_entry = scheduler.entry_for(scheduler.platform_key(platform.surface.name))
        assert(fridge_entry and fridge_entry.rate_key == "fridge",
            "Refrigerators were not assigned their independent rate")
        assert(wagon_entry and wagon_entry.rate_key == "wagon",
            "Preservation wagons were not assigned their independent rate")
        assert(inserter_entry and inserter_entry.rate_key == "inserter",
            "Preservation inserters were not assigned their independent rate")
        assert(warehouse_entry and warehouse_entry.rate_key == "warehouse",
            "Freezing warehouses were not assigned their independent rate")
        assert(platform_entry and platform_entry.rate_key == "platform",
            "Space Age storage was not assigned its independent rate")

        local fridge_stack = add_spoilable(fridge.get_inventory(defines.inventory.chest))
        local wagon_stack = add_spoilable(
            wagon.get_inventory(defines.inventory.cargo_wagon))
        local held_stack = inserter.held_stack
        assert(held_stack.set_stack { name = SPOILABLE_ITEM, count = 1 },
            "Could not put the test item into the inserter hand")
        held_stack.spoil_tick = game.tick + 10000
        local warehouse_stack = add_spoilable(
            warehouse.get_inventory(defines.inventory.chest))
        local platform_stack = add_spoilable_at(inventory, first_bonus_slot)

        local entries = {
            fridge_entry, wagon_entry, inserter_entry, warehouse_entry, platform_entry,
        }
        for _, entry in ipairs(entries) do
            executor.process_entry(entry, game.tick)
            -- Keep the scheduler from visiting these entries before the
            -- controlled second pass below.
            scheduler.schedule_at(entry, game.tick, 1000)
        end

        local fridge_baseline = fridge_stack.spoil_tick
        local wagon_baseline = wagon_stack.spoil_tick
        local inserter_baseline = held_stack.spoil_tick
        local warehouse_baseline = warehouse_stack.spoil_tick
        local platform_baseline = platform_stack.spoil_tick

        after_ticks(22, function()
            for _, entry in ipairs(entries) do
                executor.process_entry(entry, game.tick)
            end

            assert(fridge_stack.spoil_tick == fridge_baseline,
                "The refrigerator did not use its rate-1 setting")
            assert(wagon_stack.spoil_tick > wagon_baseline
                and wagon_stack.spoil_tick < wagon_baseline + 22,
                "The wagon did not use its independent rate-5 setting")
            assert(held_stack.spoil_tick > inserter_baseline,
                "The inserter did not use its rate-0 full-preservation setting")
            assert(warehouse_stack.spoil_tick > warehouse_baseline,
                "The powered warehouse did not use its rate-0 full-preservation setting")
            assert(platform_stack.spoil_tick == platform_baseline,
                "Space Age storage did not use its independent rate-1 setting")
        end)
    end)

    test("Inserter held-stack preservation", function()
        local inserter = create_entity("preservation-fast-inserter")
        local held_stack = inserter.held_stack
        assert(held_stack.set_stack { name = SPOILABLE_ITEM, count = 1 },
            "Could not put the test item into the inserter hand")
        held_stack.spoil_tick = game.tick + 10000

        after_ticks(22, function()
            local baseline = held_stack.spoil_tick
            after_ticks(22, function()
                assert(held_stack.valid_for_read, "The inserter's test item unexpectedly spoiled")
                assert(held_stack.spoil_tick > baseline,
                    "A preservation inserter did not extend its held item's spoil tick")
            end)
        end)
    end)

    test("Active inserter transfer measurements", function()
        local inserter_types = {
            "preservation-fast-inserter",
            "preservation-long-inserter",
            "preservation-bulk-inserter",
            "preservation-stack-inserter",
        }
        local rates = {20, 10, 5, 0}
        local remaining_fractions = {0.10, 0.35, 0.60, 0.85}
        local full_life = prototypes.item[SPOILABLE_ITEM].get_spoil_ticks()
        local recovery_window = math.floor(full_life * 0.20)
        local timeout = math.min(2000, math.floor(full_life * 0.10))
        local blocked_hold_ticks = 120
        assert(timeout > blocked_hold_ticks,
            "The test item does not have enough spoil life for the inserter measurement")

        local function destroy_entity(entity)
            if entity and entity.valid then
                entity.destroy { raise_destroy = true }
            end
        end

        local function destroy_rig(rig)
            local unit_number = rig.inserter.unit_number
            destroy_entity(rig.inserter)
            executor.probe_remove(unit_number)
            for _, key in ipairs(scheduler.chunk_keys(unit_number)) do
                executor.forget(key)
                scheduler.queue_remove(key)
            end
            destroy_entity(rig.source)
            destroy_entity(rig.destination)
            destroy_entity(rig.pole)
            destroy_entity(rig.generator)
        end

        local function create_rig(name, start_tick, blocked)
            local surface = game.surfaces.nauvis
            local force = game.forces.player
            local index = reserve_position()
            local inserter, source, destination, pole, generator

            -- Use the inserter's native pickup/drop vectors. Search for a
            -- clear patch that can also hold both chests and the power supply.
            for attempt = 0, 7 do
                local target = {x = index * 256, y = attempt * 32}
                surface.request_to_generate_chunks(target, 1)
                surface.force_generate_chunk_requests()
                local position = surface.find_non_colliding_position(name, target, 8, 1)
                if position then
                    local candidate = surface.create_entity {
                        name = name,
                        position = position,
                        direction = defines.direction.east,
                        force = force,
                        raise_built = true,
                    }
                    if candidate then
                        local pickup = candidate.pickup_position
                        local drop = candidate.drop_position
                        local pole_position = {x = position.x, y = position.y + 5}
                        local generator_position = {x = position.x, y = position.y + 8}
                        local placeable = pickup and drop
                            and (pickup.x ~= drop.x or pickup.y ~= drop.y)
                            and surface.can_place_entity {
                                name = "steel-chest", position = pickup, force = force,
                            }
                            and surface.can_place_entity {
                                name = "steel-chest", position = drop, force = force,
                            }
                            and surface.can_place_entity {
                                name = "substation", position = pole_position, force = force,
                            }
                            and surface.can_place_entity {
                                name = "electric-energy-interface",
                                position = generator_position, force = force,
                            }
                        if placeable then
                            source = surface.create_entity {
                                name = "steel-chest", position = pickup,
                                force = force, raise_built = true,
                            }
                            destination = surface.create_entity {
                                name = "steel-chest", position = drop,
                                force = force, raise_built = true,
                            }
                            pole = surface.create_entity {
                                name = "substation", position = pole_position,
                                force = force, raise_built = true,
                            }
                            generator = surface.create_entity {
                                name = "electric-energy-interface",
                                position = generator_position,
                                force = force, raise_built = true,
                            }
                            if source and destination and pole and generator then
                                inserter = candidate
                                break
                            end
                        end

                        destroy_entity(source)
                        destroy_entity(destination)
                        destroy_entity(pole)
                        destroy_entity(generator)
                        source, destination, pole, generator = nil, nil, nil, nil
                        local unit_number = candidate.unit_number
                        destroy_entity(candidate)
                        executor.probe_remove(unit_number)
                        for _, key in ipairs(scheduler.chunk_keys(unit_number)) do
                            executor.forget(key)
                            scheduler.queue_remove(key)
                        end
                    end
                end
            end

            assert(inserter and source and destination and pole and generator,
                "Could not create a powered transfer rig for " .. name)

            inserter.pickup_target = source
            inserter.drop_target = destination
            assert(inserter.pickup_target == source and inserter.drop_target == destination,
                "Could not bind the inserter to its source and destination chests")

            generator.power_production = 100000000
            generator.power_usage = 0
            generator.energy = generator.electric_buffer_size

            register_fixture(inserter)
            register_fixture(source)
            register_fixture(destination)
            register_fixture(pole)
            register_fixture(generator)

            local entry = assert(scheduler.entry_for(inserter.unit_number),
                name .. " was not registered with the preservation scheduler")
            assert(entry.kind == "inserter" and entry.stack_state_ready,
                name .. " did not receive an initialized inserter scheduler entry")

            local source_inventory = source.get_inventory(defines.inventory.chest)
            local destination_inventory = destination.get_inventory(defines.inventory.chest)
            local items = {}

            if blocked then
                local inserted = destination_inventory.insert {name = "stone", count = 100000}
                assert(inserted > 0, "Could not fill the blocked inserter destination")
                for i = 1, #destination_inventory do
                    assert(destination_inventory[i].valid_for_read,
                        "Blocked inserter destination still has an empty slot")
                end
                assert(destination_inventory.insert {name = SPOILABLE_ITEM, count = 1} == 0,
                    "Blocked inserter destination unexpectedly accepts spoilable items")

                local stack = source_inventory[1]
                assert(stack.set_stack {name = SPOILABLE_ITEM, count = 1})
                local spoil_tick = start_tick + math.floor(full_life * remaining_fractions[1])
                stack.spoil_tick = spoil_tick
                items[1] = {
                    initial_spoil_tick = spoil_tick,
                    remaining = spoil_tick - start_tick,
                    observation_ticks = {},
                }
            else
                for i, fraction in ipairs(remaining_fractions) do
                    local stack = source_inventory[i]
                    assert(stack.set_stack {name = SPOILABLE_ITEM, count = 1},
                        "Could not seed " .. name .. " source slot " .. i)
                    local spoil_tick = start_tick + math.floor(full_life * fraction)
                    stack.spoil_tick = spoil_tick
                    assert(stack.spoil_percent > 0 and stack.spoil_percent < 1,
                        "Test item did not retain the requested freshness range")
                    items[i] = {
                        initial_spoil_tick = spoil_tick,
                        remaining = spoil_tick - start_tick,
                        observation_ticks = {},
                    }
                end
            end

            return {
                name = name,
                inserter = inserter,
                source = source,
                destination = destination,
                source_inventory = source_inventory,
                destination_inventory = destination_inventory,
                entry = entry,
                items = items,
                recovery_window = recovery_window,
                last_observation_tick = entry.last,
                active_item = nil,
            }
        end

        local function item_for_tick(rig, spoil_tick)
            for _, item in ipairs(rig.items) do
                local recovered = spoil_tick - item.initial_spoil_tick
                if recovered >= 0 and recovered <= rig.recovery_window then
                    return item
                end
            end
        end

        local function sample_rig(rig, tick)
            -- Capture the scheduler's actual observation, not merely whether
            -- the hand happened to be occupied when this test callback ran.
            if rig.entry.last ~= rig.last_observation_tick then
                rig.last_observation_tick = rig.entry.last
                local state = rig.entry.stack_state
                if state then
                    local item = item_for_tick(rig, state.spoil_tick)
                    if item then
                        local observations = item.observation_ticks
                        if observations[#observations] ~= rig.entry.last then
                            observations[#observations + 1] = rig.entry.last
                        end
                    end
                end
            end

            local held = rig.inserter.held_stack
            local item
            if held.valid_for_read then
                assert(held.name == SPOILABLE_ITEM,
                    rig.name .. " spoiled an item before completing its transfer")
                item = item_for_tick(rig, held.spoil_tick)
                assert(item, rig.name .. " held a stack with an unrecognised spoil tick")
                if not item.pickup_tick then item.pickup_tick = tick end
                item.held_samples = (item.held_samples or 0) + 1
            end

            if item ~= rig.active_item then
                if rig.active_item then rig.active_item.drop_tick = tick end
                if item then
                    assert(not item.drop_tick, rig.name .. " picked up the same item twice")
                end
                rig.active_item = item
            end
        end

        local function expected_recovery(item, rate)
            local recovered = 0
            local observations = item.observation_ticks
            for i = 2, #observations do
                local from_tick, to_tick = observations[i - 1], observations[i]
                local elapsed = to_tick - from_tick
                if rate == 0 then
                    recovered = recovered + elapsed
                else
                    local aged = math.floor(to_tick / rate) - math.floor(from_tick / rate)
                    recovered = recovered + elapsed - aged
                end
            end
            return recovered
        end

        local function report_active_rig(rig, rate)
            local found = 0
            for i = 1, #rig.destination_inventory do
                local stack = rig.destination_inventory[i]
                if stack.valid_for_read then
                    assert(stack.name == SPOILABLE_ITEM,
                        rig.name .. " delivered an item after it had spoiled")
                    assert(stack.count == 1,
                        rig.name .. " combined test items with different freshness")
                    local item = item_for_tick(rig, stack.spoil_tick)
                    assert(item and not item.final_spoil_tick,
                        rig.name .. " delivered an item with an unrecognised spoil tick")
                    item.final_spoil_tick = stack.spoil_tick
                    found = found + 1
                end
            end
            assert(found == #rig.items, rig.name .. " did not deliver every test item")

            local total_held, minimum_held, maximum_held = 0, math.huge, 0
            local observed, repeated, recovered_items, recovered_ticks = 0, 0, 0, 0
            for _, item in ipairs(rig.items) do
                assert(item.pickup_tick and item.drop_tick and item.held_samples,
                    rig.name .. " did not expose a complete sampled hand interval")
                local held_ticks = item.drop_tick - item.pickup_tick
                assert(held_ticks >= 1, rig.name .. " produced an invalid held interval")

                local expected = expected_recovery(item, rate)
                local actual = item.final_spoil_tick - item.initial_spoil_tick
                assert(actual == expected,
                    string.format("%s at rate %d: actual recovery %d, expected %d from %d observations",
                        rig.name, rate, actual, expected, #item.observation_ticks))
                assert(#item.observation_ticks >= 2 or actual == 0,
                    rig.name .. " recovered an item without observing it repeatedly")

                total_held = total_held + held_ticks
                minimum_held = math.min(minimum_held, held_ticks)
                maximum_held = math.max(maximum_held, held_ticks)
                if #item.observation_ticks > 0 then observed = observed + 1 end
                if #item.observation_ticks >= 2 then repeated = repeated + 1 end
                if actual > 0 then recovered_items = recovered_items + 1 end
                recovered_ticks = recovered_ticks + actual

                log(("INSERTER-ITEM rate=%d type=%s remaining=%d held=%d observations=%d recovery=%d"):format(
                    rate, rig.name, item.remaining, held_ticks,
                    #item.observation_ticks, actual))
            end

            log(("INSERTER-SUMMARY rate=%d type=%s transferred=%d held_avg=%.1f held_min=%d held_max=%d observed=%d repeated=%d recovered_items=%d recovered_ticks=%d"):format(
                rate, rig.name, #rig.items, total_held / #rig.items,
                minimum_held, maximum_held, observed, repeated,
                recovered_items, recovered_ticks))
        end

        local function report_blocked_rig(rig, rate, tick)
            local item = rig.items[1]
            local held = rig.inserter.held_stack
            assert(held.valid_for_read and held.name == SPOILABLE_ITEM,
                "Blocked control inserter did not retain its item")
            assert(item.pickup_tick and tick - item.pickup_tick >= blocked_hold_ticks,
                "Blocked control inserter did not hold its item for the measurement window")
            assert(#item.observation_ticks >= 2,
                "Blocked control inserter was not observed repeatedly")
            local expected = expected_recovery(item, rate)
            local actual = held.spoil_tick - item.initial_spoil_tick
            assert(actual == expected and actual > 0,
                string.format("Blocked control at rate %d: actual recovery %d, expected %d",
                    rate, actual, expected))
            log(("INSERTER-BLOCKED rate=%d held=%d observations=%d recovery=%d"):format(
                rate, tick - item.pickup_tick, #item.observation_ticks, actual))
        end

        local function start_group(index)
            local rate = rates[index]
            if not rate then return end

            set_rate("inserter", rate)
            local start_tick = game.tick
            local group = {rate = rate, start_tick = start_tick, active = {}}
            for _, name in ipairs(inserter_types) do
                group.active[#group.active + 1] = create_rig(name, start_tick, false)
            end
            group.blocked = create_rig("preservation-fast-inserter", start_tick, true)

            local function sample()
                local tick = game.tick
                for _, rig in ipairs(group.active) do sample_rig(rig, tick) end
                sample_rig(group.blocked, tick)

                local active_complete = true
                for _, rig in ipairs(group.active) do
                    if rig.source_inventory.get_item_count(SPOILABLE_ITEM) ~= 0
                        or rig.destination_inventory.get_item_count(SPOILABLE_ITEM) ~= #rig.items
                        or rig.inserter.held_stack.valid_for_read then
                        active_complete = false
                        break
                    end
                end

                local blocked_item = group.blocked.items[1]
                local blocked_complete = group.blocked.inserter.held_stack.valid_for_read
                    and blocked_item.pickup_tick
                    and tick - blocked_item.pickup_tick >= blocked_hold_ticks

                if active_complete and blocked_complete then
                    for _, rig in ipairs(group.active) do report_active_rig(rig, rate) end
                    report_blocked_rig(group.blocked, rate, tick)
                    for _, rig in ipairs(group.active) do destroy_rig(rig) end
                    destroy_rig(group.blocked)
                    after_ticks(1, function() start_group(index + 1) end)
                elseif tick - start_tick > timeout then
                    local progress = {}
                    for _, rig in ipairs(group.active) do
                        progress[#progress + 1] = ("%s source=%d destination=%d"):format(
                            rig.name,
                            rig.source_inventory.get_item_count(SPOILABLE_ITEM),
                            rig.destination_inventory.get_item_count(SPOILABLE_ITEM))
                    end
                    error(("Active inserter transfer timed out at rate %d: %s"):format(
                        rate, table.concat(progress, "; ")))
                else
                    after_ticks(1, sample)
                end
            end

            after_ticks(1, sample)
        end

        start_group(1)
    end)

    test("Quality-scaled logistic chest preservation", function()
        local entries, stacks, baselines = {}, {}, {}
        local start = game.tick
        for _, ordinary in ipairs({"storage-chest", "active-provider-chest"}) do
            for tier = 1, 3 do
                local name = "refrigerated-" .. ordinary .. "-mk" .. tier
                local surface = game.surfaces.nauvis
                local next_position = fixtures.reserve_position()
                local position = assert(surface.find_non_colliding_position(name,
                    {x = next_position * 12, y = 0}, 32, 1))
                local entity = register_fixture(assert(surface.create_entity{
                    name = name, position = position, quality = "rare",
                    force = game.forces.player, raise_built = true,
                }))
                local inv = entity.get_inventory(defines.inventory.chest)
                assert(#inv == prototypes.entity[ordinary].get_inventory_size(
                    defines.inventory.chest, "rare"))
                local stack = add_spoilable_at(inv, #inv)
                executor.probe_remove(entity.unit_number)
                local keys = scheduler.chunk_keys(entity.unit_number)
                assert(#keys > 1, "Rare chest did not exercise chunking")
                for _, key in ipairs(keys) do
                    local entry = scheduler.entry_for(key)
                    assert(executor.process_entry(entry, start) <= config.MAX_ENTRY_SLOTS)
                    scheduler.schedule_at(entry, start, 1000)
                end
                entries[#entries + 1] = scheduler.entry_for(keys[#keys])
                stacks[#stacks + 1] = stack
                baselines[#baselines + 1] = stack.spoil_tick
            end
        end
        after_ticks(100, function()
            local now = game.tick
            for i, entry in ipairs(entries) do
                local rate = entry.fixed_rate
                assert(entry.last == start)
                executor.process_entry(entry, now)
                local aged = math.floor(now / rate) - math.floor(start / rate)
                assert(stacks[i].spoil_tick == baselines[i] + now - start - aged,
                    entry.entity.name .. ": wrong tail-slot recovery")
            end
        end)
    end)

    test("Fixed-tier preservation across equipment", function()
        local entries, stacks, baselines, rates, chest_counts, chest_work = {}, {}, {}, {}, {}, {}
        local start = game.tick

        local function add(entity, stack, tier)
            local entry = assert(scheduler.entry_for(entity.unit_number), "New variant untracked")
            local rate = ({5, 10, 20})[tier]
            assert(entry.fixed_rate == rate and entry.rate_key == "mk" .. tier,
                "Wrong fixed rate on " .. entity.name)
            executor.probe_remove(entity.unit_number)
            local cost = executor.process_entry(entry, start)
            scheduler.schedule_at(entry, start, 1000)
            entries[#entries + 1] = entry
            stacks[#stacks + 1] = stack
            baselines[#baselines + 1] = stack.spoil_tick
            rates[#rates + 1] = rate
            return cost
        end

        local ordinary = create_entity("steel-chest")
        assert(not scheduler.entry_for(ordinary.unit_number),
            "Ordinary equipment was automatically upgraded or tracked")
        for tier = 1, 3 do
            local chest = create_entity("refrigerated-steel-chest-mk" .. tier)
            local chest_stack = add_spoilable(chest.get_inventory(defines.inventory.chest))
            chest_counts[tier] = #scheduler.chunk_keys(chest.unit_number)
            chest_work[tier] = add(chest, chest_stack, tier)

            local inserter = create_entity("refrigerated-inserter-mk" .. tier)
            local held = inserter.held_stack
            assert(held.set_stack {name = SPOILABLE_ITEM, count = 1})
            held.spoil_tick = start + 10000
            assert(add(inserter, held, tier) == 1, "Inserter cost more than one slot")
        end
        local wagon = create_preservation_wagon("refrigerated-cargo-wagon-mk2")
        add(wagon, add_spoilable(wagon.get_inventory(defines.inventory.cargo_wagon)), 2)
        assert(chest_counts[1] == chest_counts[2] and chest_counts[2] == chest_counts[3],
            "Thermal tier multiplied the number of queue entries")
        assert(chest_work[1] == chest_work[2] and chest_work[2] == chest_work[3],
            "Same equipment capacity incurred different scan costs")

        after_ticks(50, function()
            -- Change every legacy rate mid-interval; fixed tiers bypass the
            -- history and must keep exactly their original recovery.
            set_rate("fridge", 1)
            set_rate("inserter", 1)
            set_rate("wagon", 1)
            after_ticks(50, function()
                local now = game.tick
                for i, entry in ipairs(entries) do
                    assert(entry.last == start, "Unexpected scheduler visit")
                    executor.process_entry(entry, now)
                    local aged = math.floor(now / rates[i]) - math.floor(start / rates[i])
                    local expected = baselines[i] + (now - start) - aged
                    assert(stacks[i].spoil_tick == expected,
                        entry.entity.name .. ": fixed recovery mismatch")
                end
            end)
        end)
    end)

    test("Train discovery and wagon preservation", function()
        local wagon = create_preservation_wagon()
        local entry = scheduler.entry_for(wagon.unit_number)
        assert(entry and entry.kind == "container" and entry.rate_key == "wagon",
            "The train-created event did not register the preservation wagon with its own rate")

        local stack = add_spoilable(
            wagon.get_inventory(defines.inventory.cargo_wagon))

        after_ticks(22, function()
            local baseline = stack.spoil_tick
            after_ticks(22, function()
                assert(stack.spoil_tick > baseline,
                    "A tracked preservation wagon did not slow cargo spoilage")
            end)
        end)
    end)
end
