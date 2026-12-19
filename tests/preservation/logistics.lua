local fixtures = require("tests.support.preservation-fixtures")
local config = require("script.config")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local research = require("script.thermal-research")
local research_force = require("tests.support.thermal-force")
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
local reserve_position = fixtures.reserve_position

return function()
    test("Shared refrigerator and wagon research with powered freezer independence", function()
        set_rate("fridge", 1)
        set_rate("warehouse", 1)
        set_rate("platform", 1)

        local fridge = create_entity("refrigerater", research_force(1))
        local wagon = create_preservation_wagon("preservation-wagon", research_force(2))
        local inserter = create_entity("preservation-fast-inserter", research_force(3))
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
        assert(fridge_entry and fridge_entry.shared_thermal and research.rate(fridge_entry) == 5,
            "Legacy refrigerators did not use their owning force's Thermal Engineering research")
        assert(wagon_entry and wagon_entry.shared_thermal and research.rate(wagon_entry) == 10,
            "Preservation wagons did not use the owning force's Thermal Engineering research")
        assert(inserter_entry and inserter_entry.shared_thermal
            and research.rate(inserter_entry) == 20,
            "Preservation inserters did not use the owning force's thermal research")
        assert(warehouse_entry and warehouse_entry.cold_state
            and warehouse_entry.rate_key == nil,
            "The standalone freezer did not use cold-state accounting")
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
        local wagon_start = game.tick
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
            local now = game.tick
            for _, entry in ipairs(entries) do
                executor.process_entry(entry, now)
            end

            local wagon_rate = research.rate(wagon_entry)
            local aged = math.floor(now / wagon_rate) - math.floor(wagon_start / wagon_rate)
            local fridge_rate = research.rate(fridge_entry)
            local fridge_aged = math.floor(now / fridge_rate) - math.floor(wagon_start / fridge_rate)
            assert(fridge_stack.spoil_tick == fridge_baseline + 22 - fridge_aged,
                "The legacy refrigerator was incorrectly controlled by its retired global rate setting")
            assert(wagon_stack.spoil_tick == wagon_baseline + 22 - aged,
                "The preservation wagon did not use its force's research rate")
            assert(held_stack.spoil_tick > inserter_baseline,
                "The inserter did not use its Thermal Engineering research rate")
            assert(warehouse_stack.spoil_tick > warehouse_baseline,
                "The powered freezer did not preserve independently of the legacy warehouse-rate setting")
            assert(platform_stack.spoil_tick == platform_baseline,
                "Space Age storage did not use its independent rate-1 setting")
        end)
    end)

    test("Inserter held-stack preservation", function()
        local inserter = create_entity("preservation-fast-inserter", research_force(3))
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
        local rates = {20, 10, 5, 1}
        local remaining_fractions = {0.10, 0.35, 0.60, 0.85}
        local qualities = {"normal", "uncommon", "rare", "epic"}
        local full_life = prototypes.item[SPOILABLE_ITEM].get_spoil_ticks()
        local recovery_window = math.floor(full_life * 0.20)
        local timeout = math.min(2000, math.floor(full_life * 0.10))
        local blocked_hold_ticks = 120
        assert(timeout > blocked_hold_ticks,
            "The test item does not have enough spoil life for the transfer measurement")

        local function count_item(inventory, name)
            local count = 0
            for i = 1, #inventory do
                local stack = inventory[i]
                if stack.valid_for_read and stack.name == name then
                    count = count + stack.count
                end
            end
            return count
        end

        local function create_rig(name, start_tick, blocked, force)
            local surface = game.surfaces.nauvis
            force = force or game.forces.player
            local target = {x = reserve_position() * 24, y = 100}
            local position = surface.find_non_colliding_position(name, target, 32, 1)
            if not position then
                surface.request_to_generate_chunks(target, 1)
                surface.force_generate_chunk_requests()
                position = surface.find_non_colliding_position(name, target, 32, 1)
            end
            assert(position, "Could not find a position for " .. name)

            local inserter = register_fixture(assert(surface.create_entity {
                name = name, position = position, direction = defines.direction.east,
                force = force, raise_built = true,
            }, "Could not create " .. name))
            local source = register_fixture(assert(surface.create_entity {
                name = "steel-chest", position = inserter.pickup_position,
                force = force, raise_built = true,
            }, "Could not create the source chest for " .. name))
            local destination = register_fixture(assert(surface.create_entity {
                name = "steel-chest", position = inserter.drop_position,
                force = force, raise_built = true,
            }, "Could not create the destination chest for " .. name))
            local pole = register_fixture(assert(surface.create_entity {
                name = "substation", position = {x = position.x, y = position.y + 5},
                force = force, raise_built = true,
            }, "Could not power " .. name))
            local generator = register_fixture(assert(surface.create_entity {
                name = "electric-energy-interface",
                position = {x = position.x, y = position.y + 8},
                force = force, raise_built = true,
            }, "Could not create the power source for " .. name))

            inserter.pickup_target = source
            inserter.drop_target = destination
            assert(inserter.pickup_target == source and inserter.drop_target == destination,
                name .. " could not bind its source and destination")
            generator.power_production = 100000000 / 60 -- 100 MW; runtime values are J/tick.
            generator.power_usage = 0
            generator.energy = generator.electric_buffer_size

            local source_inventory = source.get_inventory(defines.inventory.chest)
            local destination_inventory = destination.get_inventory(defines.inventory.chest)
            local probe = source_inventory[1]
            assert(probe.set_stack {
                name = SPOILABLE_ITEM,
                count = prototypes.item[SPOILABLE_ITEM].stack_size,
            }, "Could not seed " .. name .. " with the pickup-capacity probe")
            local transfer_count = inserter.inserter_target_pickup_count
            assert(transfer_count > 0 and transfer_count <= probe.count,
                name .. " reported an invalid natural pickup count: " .. transfer_count)

            local items = {}
            local fractions = blocked and {remaining_fractions[1]} or remaining_fractions
            for i, fraction in ipairs(fractions) do
                local stack = source_inventory[i]
                local quality_name = blocked and qualities[1] or qualities[i]
                assert(prototypes.quality[quality_name], "Missing test quality " .. quality_name)
                assert(stack.set_stack {
                    name = SPOILABLE_ITEM, count = transfer_count, quality = quality_name,
                }, "Could not seed " .. name .. " transfer batch " .. i)
                local remaining = math.floor(full_life * fraction)
                local spoil_tick = start_tick + remaining
                stack.spoil_tick = spoil_tick
                assert(stack.spoil_percent > 0 and stack.spoil_percent < 1,
                    "Test item did not retain the requested freshness")
                items[i] = {
                    initial_spoil_tick = spoil_tick,
                    remaining = remaining,
                    quality_name = quality_name,
                    observation_ticks = {},
                }
            end

            local entry = assert(scheduler.entry_for(inserter.unit_number),
                name .. " was not registered with the preservation scheduler")
            return {
                name = name,
                blocked = blocked,
                destination_blocked = false,
                inserter = inserter,
                source = source,
                destination = destination,
                pole = pole,
                generator = generator,
                source_inventory = source_inventory,
                destination_inventory = destination_inventory,
                entry = entry,
                items = items,
                transfer_count = transfer_count,
                last_observation_tick = entry.last,
                active_item = nil,
            }
        end

        local function item_for_tick(rig, spoil_tick)
            for _, item in ipairs(rig.items) do
                local recovered = spoil_tick - item.initial_spoil_tick
                if recovered >= 0 and recovered <= recovery_window then return item end
            end
        end

        local function sample(rig, tick)
            if rig.entry.last ~= rig.last_observation_tick then
                rig.last_observation_tick = rig.entry.last
                local state = rig.entry.stack_state
                if state then
                    local item = item_for_tick(rig, state.spoil_tick)
                    if item then
                        item.observation_ticks[#item.observation_ticks + 1] = rig.entry.last
                    end
                end
            end

            local held = rig.inserter.held_stack
            local item
            if held.valid_for_read then
                assert(held.name == SPOILABLE_ITEM and held.count == rig.transfer_count,
                    rig.name .. " did not hold the expected spoilable stack")
                item = item_for_tick(rig, held.spoil_tick)
                assert(item and held.quality.name == item.quality_name,
                    rig.name .. " held a stack with an unrecognised spoil tick or quality")
                if not item.pickup_tick then item.pickup_tick = tick end
                item.held_samples = (item.held_samples or 0) + 1

                if rig.blocked and not rig.destination_blocked then
                    rig.destination_inventory.insert {name = "stone", count = 100000}
                    for i = 1, #rig.destination_inventory do
                        assert(rig.destination_inventory[i].valid_for_read,
                            "Blocked destination has an empty slot")
                    end
                    assert(rig.destination_inventory.insert {name = SPOILABLE_ITEM, count = 1} == 0,
                        "Blocked destination unexpectedly accepts the test item")
                    rig.destination_blocked = true
                end
            end

            if item ~= rig.active_item then
                if rig.active_item then rig.active_item.drop_tick = tick end
                if item then assert(not item.drop_tick, rig.name .. " picked up the same stack twice") end
                rig.active_item = item
            end
        end

        local function expected_recovery(item, rate)
            local recovered = 0
            for i = 2, #item.observation_ticks do
                local from_tick, to_tick = item.observation_ticks[i - 1], item.observation_ticks[i]
                local elapsed = to_tick - from_tick
                local aged = math.floor(to_tick / rate) - math.floor(from_tick / rate)
                recovered = recovered + elapsed - aged
            end
            return recovered
        end

        local function report_item(rig, item, rate, blocked, tick)
            local held_ticks
            if blocked then
                held_ticks = tick - item.pickup_tick
            else
                held_ticks = item.drop_tick - item.pickup_tick
            end
            assert(held_ticks >= 1 and item.held_samples,
                rig.name .. " did not expose a complete sampled hand interval")

            local actual = item.final_spoil_tick - item.initial_spoil_tick
            local expected = expected_recovery(item, rate)
            assert(actual == expected,
                string.format("%s at rate %d: actual recovery %d, expected %d from %d observations",
                    rig.name, rate, actual, expected, #item.observation_ticks))
            if #item.observation_ticks < 2 then
                assert(actual == 0, rig.name .. " recovered a stack without repeated observations")
            end

            local intervals = {}
            for i = 2, #item.observation_ticks do
                intervals[#intervals + 1] = item.observation_ticks[i] - item.observation_ticks[i - 1]
            end
            local interval_report = #intervals > 0 and table.concat(intervals, ",") or "none"
            if blocked then
                assert(#item.observation_ticks >= 2,
                    "Blocked control did not demonstrate repeated observations")
                if rate > 1 then
                    assert(actual > 0, "Research-enabled blocked control recovered no spoil time")
                end
                log(("INSERTER-BLOCKED rate=%d count=%d held=%d observations=%d intervals=%s recovery=%d"):format(
                    rate, rig.transfer_count, held_ticks, #item.observation_ticks, interval_report, actual))
            else
                log(("INSERTER-TRANSFER rate=%d type=%s count=%d remaining=%d held=%d observations=%d intervals=%s recovery=%d"):format(
                    rate, rig.name, rig.transfer_count, item.remaining, held_ticks,
                    #item.observation_ticks, interval_report, actual))
            end
        end

        local function report(rig, rate, blocked, tick)
            if blocked then
                local item = rig.items[1]
                local held = rig.inserter.held_stack
                assert(held.valid_for_read and held.name == SPOILABLE_ITEM
                    and held.count == rig.transfer_count,
                    "Blocked control did not retain its complete pickup stack")
                assert(rig.destination_blocked
                    and count_item(rig.destination_inventory, SPOILABLE_ITEM) == 0,
                    "Blocked control destination was not full")
                item.final_spoil_tick = held.spoil_tick
                assert(item.pickup_tick and tick - item.pickup_tick >= blocked_hold_ticks,
                    "Blocked control did not hold its stack for the measurement window")
                report_item(rig, item, rate, true, tick)
                return
            end

            assert(count_item(rig.source_inventory, SPOILABLE_ITEM) == 0
                and count_item(rig.destination_inventory, SPOILABLE_ITEM)
                    == rig.transfer_count * #rig.items
                and not rig.inserter.held_stack.valid_for_read,
                rig.name .. " did not complete all transfer cycles")

            local found = 0
            for i = 1, #rig.destination_inventory do
                local stack = rig.destination_inventory[i]
                if stack.valid_for_read then
                    local item = item_for_tick(rig, stack.spoil_tick)
                    assert(stack.name == SPOILABLE_ITEM and stack.count == rig.transfer_count
                        and item and stack.quality.name == item.quality_name
                        and not item.final_spoil_tick,
                        string.format("%s delivered unexpected output: name=%s count=%d quality=%s spoil_tick=%d expected_count=%d",
                            rig.name, stack.name, stack.count, stack.quality.name,
                            stack.spoil_tick, rig.transfer_count))
                    item.final_spoil_tick = stack.spoil_tick
                    found = found + 1
                end
            end
            assert(found == #rig.items, rig.name .. " did not deliver every transfer batch")

            for _, item in ipairs(rig.items) do
                assert(item.pickup_tick and item.drop_tick,
                    rig.name .. " did not expose a complete transfer interval")
                report_item(rig, item, rate, false, tick)
            end
        end

        local function destroy_rig(rig)
            local unit_number = rig.inserter.unit_number
            if rig.inserter.valid then rig.inserter.destroy {raise_destroy = true} end
            executor.probe_remove(unit_number)
            for _, key in ipairs(scheduler.chunk_keys(unit_number)) do
                executor.forget(key)
                scheduler.queue_remove(key)
            end
            for _, entity in ipairs({rig.source, rig.destination, rig.pole, rig.generator}) do
                if entity.valid then entity.destroy {raise_destroy = true} end
            end
        end

        local function start_group(index)
            local rate = rates[index]
            if not rate then return end
            local force = research_force(4 - index)
            local start_tick = game.tick
            local group = {}
            for _, name in ipairs(inserter_types) do
                group[#group + 1] = create_rig(name, start_tick, false, force)
            end
            local blocked = create_rig("preservation-fast-inserter", start_tick, true, force)

            local function step()
                local tick = game.tick
                local complete = true
                for _, rig in ipairs(group) do
                    sample(rig, tick)
                    if count_item(rig.source_inventory, SPOILABLE_ITEM) ~= 0
                        or count_item(rig.destination_inventory, SPOILABLE_ITEM)
                            ~= rig.transfer_count * #rig.items
                        or rig.inserter.held_stack.valid_for_read then
                        complete = false
                    end
                end
                sample(blocked, tick)
                local blocked_complete = blocked.inserter.held_stack.valid_for_read
                    and blocked.items[1].pickup_tick
                    and tick - blocked.items[1].pickup_tick >= blocked_hold_ticks

                if complete and blocked_complete then
                    for _, rig in ipairs(group) do report(rig, rate, false, tick) end
                    report(blocked, rate, true, tick)
                    for _, rig in ipairs(group) do destroy_rig(rig) end
                    destroy_rig(blocked)
                    after_ticks(1, function() start_group(index + 1) end)
                elseif tick - start_tick > timeout then
                    local details = {}
                    for _, rig in ipairs(group) do
                        details[#details + 1] = ("%s source=%d destination=%d held=%s status=%s energy=%.0f"):format(
                            rig.name,
                            count_item(rig.source_inventory, SPOILABLE_ITEM),
                            count_item(rig.destination_inventory, SPOILABLE_ITEM),
                            tostring(rig.inserter.held_stack.valid_for_read),
                            tostring(rig.inserter.status),
                            rig.inserter.energy)
                    end
                    details[#details + 1] = ("blocked source=%d destination=%d held=%s status=%s energy=%.0f"):format(
                        count_item(blocked.source_inventory, SPOILABLE_ITEM),
                        count_item(blocked.destination_inventory, SPOILABLE_ITEM),
                        tostring(blocked.inserter.held_stack.valid_for_read),
                        tostring(blocked.inserter.status),
                        blocked.inserter.energy)
                    error(("Inserter transfer timed out at rate %d: %s"):format(
                        rate, table.concat(details, "; ")))
                else
                    after_ticks(1, step)
                end
            end
            after_ticks(1, step)
        end

        start_group(1)
    end)

    test("Quality-scaled logistic chest preservation", function()
        local entries, stacks, baselines = {}, {}, {}
        local start = game.tick
        for _, ordinary in ipairs({"storage-chest", "active-provider-chest"}) do
            for tier = 1, 3 do
                local name = "refrigerated-" .. ordinary
                local surface = game.surfaces.nauvis
                local next_position = fixtures.reserve_position()
                local position = assert(surface.find_non_colliding_position(name,
                    {x = next_position * 12, y = 0}, 32, 1))
                local entity = register_fixture(assert(surface.create_entity{
                    name = name, position = position, quality = "rare",
                    force = research_force(tier), raise_built = true,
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
                local rate = research.rate(entry)
                assert(entry.last == start)
                executor.process_entry(entry, now)
                local aged = math.floor(now / rate) - math.floor(start / rate)
                assert(stacks[i].spoil_tick == baselines[i] + now - start - aged,
                    entry.entity.name .. ": wrong tail-slot recovery")
            end
        end)
    end)

    test("Shared research preservation across equipment", function()
        local entries, stacks, baselines, rates, chest_counts, chest_work = {}, {}, {}, {}, {}, {}
        local start = game.tick

        local function add(entity, stack, tier)
            local entry = assert(scheduler.entry_for(entity.unit_number), "New variant untracked")
            local rate = ({5, 10, 20})[tier]
            assert(entry.shared_thermal and not entry.fixed_rate and research.rate(entry) == rate,
                "Wrong shared research rate on " .. entity.name)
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
            local force = research_force(tier)
            local chest = create_entity("refrigerated-steel-chest", force)
            local chest_stack = add_spoilable(chest.get_inventory(defines.inventory.chest))
            chest_counts[tier] = #scheduler.chunk_keys(chest.unit_number)
            chest_work[tier] = add(chest, chest_stack, tier)

            for _, name in ipairs({"refrigerated-inserter", "preservation-fast-inserter"}) do
                local inserter = create_entity(name, force)
                local held = inserter.held_stack
                assert(held.set_stack {name = SPOILABLE_ITEM, count = 1})
                held.spoil_tick = start + 10000
                assert(add(inserter, held, tier) == 1, "Inserter cost more than one slot")
            end
        end
        local wagon = create_preservation_wagon("preservation-wagon", research_force(2))
        add(wagon, add_spoilable(wagon.get_inventory(defines.inventory.cargo_wagon)), 2)
        assert(chest_counts[1] == chest_counts[2] and chest_counts[2] == chest_counts[3],
            "Thermal tier multiplied the number of queue entries")
        assert(chest_work[1] == chest_work[2] and chest_work[2] == chest_work[3],
            "Same equipment capacity incurred different scan costs")

        after_ticks(50, function()
            -- Legacy settings must not affect shared-research equipment.
            set_rate("fridge", 1)
            after_ticks(50, function()
                local now = game.tick
                for i, entry in ipairs(entries) do
                    assert(entry.last == start, "Unexpected scheduler visit")
                    executor.process_entry(entry, now)
                    local aged = math.floor(now / rates[i]) - math.floor(start / rates[i])
                    local expected = baselines[i] + (now - start) - aged
                    assert(stacks[i].spoil_tick == expected,
                        entry.entity.name .. ": shared research recovery mismatch")
                end
            end)
        end)
    end)

    test("Train discovery and wagon preservation", function()
        local wagon = create_preservation_wagon("preservation-wagon", research_force(2))
        local entry = scheduler.entry_for(wagon.unit_number)
        assert(entry and entry.kind == "container" and entry.shared_thermal
            and research.rate(entry) == 10,
            "The train-created event did not register the preservation wagon with its force's research")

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

    -- Prepared terrain keeps the native transport experiment independent of
    -- map obstacles. Fixtures still use the ordinary build and removal paths.
    local function route_area(x, y, half_width, height)
        local surface = game.surfaces.nauvis
        local area = {{x - half_width, y - 4}, {x + half_width, y + height}}
        surface.request_to_generate_chunks({x = x, y = y + height / 2},
            math.ceil(math.max(half_width, height) / 32) + 2)
        surface.force_generate_chunk_requests()
        for _, entity in ipairs(surface.find_entities_filtered {
            area = area, type = {"tree", "simple-entity", "cliff"},
        }) do entity.destroy() end
        local tiles = {}
        for tx = x - half_width, x + half_width do
            for ty = y - 4, y + height do
                tiles[#tiles + 1] = {name = "grass-1", position = {x = tx, y = ty}}
            end
        end
        surface.set_tiles(tiles, true)
        return surface
    end

    local function route_entity(surface, name, x, y, direction, force)
        return register_fixture(assert(surface.create_entity {
            name = name, position = {x = x, y = y},
            direction = direction, force = force or game.forces.player, raise_built = true,
        }, "Could not create route entity " .. name))
    end

    local function observe_route_stack(rig)
        local stack = rig.inventory[1]
        if not stack.valid_for_read then return end
        assert(stack.name == SPOILABLE_ITEM and stack.count == 1,
            "Route did not retain the test item")
        if rig.entry and rig.entry.slot_state[1] and not rig.first_seen then
            rig.first_seen = rig.entry.last
        end
    end

    local function verify_route_dwell(rig, tick, label)
        local stack = rig.inventory[1]
        assert(stack.valid_for_read and stack.name == SPOILABLE_ITEM and stack.count == 1,
            label .. " lost its cargo")
        local recovered = stack.spoil_tick - rig.deadline
        local expected = 0
        if rig.entry then
            assert(rig.first_seen and rig.entry.last > rig.first_seen,
                label .. " did not receive repeated observations")
            expected = rig.entry.last - rig.first_seen
                - (math.floor(rig.entry.last / rig.rate) - math.floor(rig.first_seen / rig.rate))
            assert(expected > 0, label .. " did not demonstrate preservation")
        end
        assert(recovered == expected, label .. " recovered " .. recovered
            .. " ticks, expected " .. expected .. " from observed dwell")
        log(("%s rate=%d elapsed=%d recovered=%d remaining=%d first_observation=%d last_observation=%d")
            :format(label, rig.rate, tick - rig.start, recovered, stack.spoil_tick - tick,
                rig.first_seen or 0, rig.entry and rig.entry.last or 0))
    end

    test("Native belt transit and refrigerated destination dwell", function()
        local x, y = 2001, 201
        local surface = route_area(x + 16, y, 28, 82)
        local rigs = {}
        local east = defines.direction.east
        local belt_length, dwell = 32, 600
        for tier = 0, 3 do
            local row = y + tier * 20
            local force = research_force(tier)
            local first
            for offset = 0, belt_length - 1 do
                local belt = route_entity(surface, "transport-belt", x + offset + 0.5, row + 0.5, east, force)
                if offset == 0 then first = belt end
            end
            local arm = route_entity(surface, "fast-inserter", x + belt_length + 0.5, row + 0.5, east, force)
            -- Resolve native inserter geometry rather than assuming its
            -- prototype direction convention matches belt direction.
            if arm.pickup_position.x > arm.position.x then arm.direction = defines.direction.west end
            local name = tier == 0 and "steel-chest" or "refrigerated-steel-chest"
            local chest = route_entity(surface, name, arm.drop_position.x, arm.drop_position.y, east, force)
            arm.drop_target = chest
            assert(arm.drop_target == chest and arm.pickup_position.x < arm.position.x,
                "Belt unloading inserter does not face the destination")
            local pole = route_entity(surface, "substation", arm.position.x, row + 5, east, force)
            local source = route_entity(surface, "electric-energy-interface", arm.position.x, row + 8, east, force)
            source.power_production = 100000000 / 60
            source.power_usage = 0
            source.energy = source.electric_buffer_size
            assert(pole.electric_network_id == source.electric_network_id
                and pole.electric_network_id == arm.electric_network_id,
                "Belt unloader is not on the source network")
            local line = first.get_transport_line(1)
            assert(line.insert_at_back {name = SPOILABLE_ITEM, count = 1},
                "Could not seed the moving belt")
            assert(#line == 1 and line[1].valid_for_read, "Belt seed is missing")
            line[1].spoil_tick = game.tick + 10000
            local entry = scheduler.entry_for(chest.unit_number)
            assert((tier == 0 and not entry) or (tier > 0 and entry),
                "Unexpected destination scheduler registration")
            rigs[#rigs + 1] = {inventory = chest.get_inventory(defines.inventory.chest),
                entry = entry, rate = ({1, 5, 10, 20})[tier + 1],
                start = game.tick, deadline = line[1].spoil_tick}
        end
        local function step()
            local tick = game.tick
            local complete = true
            for _, rig in ipairs(rigs) do
                if not rig.arrival and rig.inventory[1].valid_for_read then
                    rig.arrival = tick
                    assert(rig.inventory[1].spoil_tick == rig.deadline,
                        "Uncooled belt transit gained or lost spoil deadline")
                    assert(tick - rig.start > 60, "Item bypassed the belt route")
                    log(("BELT-ROUTE rate=%d tiles=%d transit=%d remaining=%d")
                        :format(rig.rate, belt_length, tick - rig.start, rig.deadline - tick))
                end
                observe_route_stack(rig)
                if not rig.arrival or tick - rig.arrival < dwell then complete = false end
            end
            if complete then
                for _, rig in ipairs(rigs) do
                    verify_route_dwell(rig, tick, "BELT-DWELL")
                end
            else
                assert(tick - rigs[1].start < 4000, "Belt route failed to deliver or dwell")
                after_ticks(1, step)
            end
        end
        after_ticks(1, step)
    end)

    test("Moving cargo wagons preserve during rail transit", function()
        local x, y = 2001, 321
        local surface = route_area(x, y, 160, 58)
        local east = defines.direction.east
        local duration, speed = 600, 0.2
        local rigs = {}
        for tier = 0, 3 do
            local row = y + tier * 16
            local force = research_force(tier)
            for rail_x = x - 150, x + 150, 2 do
                route_entity(surface, "straight-rail", rail_x, row, east, force)
            end
            local name = tier == 0 and "cargo-wagon" or "preservation-wagon"
            local wagon = route_entity(surface, name, x, row, east, force)
            local loco = route_entity(surface, "locomotive", x + 6, row, east, force)
            local train = assert(wagon.train, "Wagon has no train")
            assert(train.id == loco.train.id and #train.carriages == 2, "Route train did not couple")
            train.manual_mode = true
            local inventory = wagon.get_inventory(defines.inventory.cargo_wagon)
            local stack = add_spoilable_at(inventory, 1)
            local entry = scheduler.entry_for(wagon.unit_number)
            assert((tier == 0 and not entry) or (tier > 0 and entry),
                "Unexpected wagon scheduler registration")
            rigs[#rigs + 1] = {wagon = wagon, train = train, origin = wagon.position.x,
                inventory = inventory, entry = entry, rate = ({1, 5, 10, 20})[tier + 1],
                start = game.tick, deadline = stack.spoil_tick}
            -- Controlled speed on real rolling stock, not a simulated cargo
            -- timer. The straight track has clearance in both directions.
            train.speed = speed
        end
        local function step()
            local tick = game.tick
            local elapsed = tick - rigs[1].start
            for _, rig in ipairs(rigs) do
                observe_route_stack(rig)
                if elapsed < duration then
                    rig.train.speed = speed
                else
                    rig.train.speed = 0
                    local distance = math.abs(rig.wagon.position.x - rig.origin)
                    assert(distance >= 100 and distance <= 130,
                        "Train did not complete the controlled moving route: " .. distance)
                    verify_route_dwell(rig, tick, "RAIL-DWELL")
                    log(("RAIL-ROUTE rate=%d tiles=%.3f transit=%d")
                        :format(rig.rate, distance, elapsed))
                end
            end
            if elapsed < duration then after_ticks(1, step) end
        end
        after_ticks(1, step)
    end)
end
