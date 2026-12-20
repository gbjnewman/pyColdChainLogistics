local fixtures = require("tests.support.preservation-fixtures")
local config = require("script.config")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local add_spoilable_at = fixtures.add_spoilable_at
local create_platform = fixtures.create_platform
local create_platform_bay = fixtures.create_platform_bay
local extend_platform = fixtures.extend_platform

return function()
    test("Freezing-bay slot allocation", function()
        local platform, hub = create_platform()
        extend_platform(platform, 4, 15)

        local freezing_legendary = create_platform_bay(
            platform, "preservation-platform-warehouse", { x = 6, y = 0 }, "legendary")
        local ordinary = create_platform_bay(
            platform, "cargo-bay", { x = 10, y = 0 }, "normal")
        local freezing_normal = create_platform_bay(
            platform, "preservation-platform-warehouse", { x = 14, y = 0 }, "normal")

        local bays = hub.get_cargo_bays()
        table.sort(bays, function(a, b) return a.unit_number < b.unit_number end)
        assert(#bays == 3, "Expected three connected cargo bays on the test platform")

        local inventory = hub.get_inventory(defines.inventory.hub_main)
        local base_size = hub.prototype.get_inventory_size(
            defines.inventory.hub_main, hub.quality.name)
        local cursor = base_size
        local ranges = {}
        local total_bonus = 0
        for _, bay in ipairs(bays) do
            local capacity = bay.prototype.get_inventory_size_bonus(bay.quality.name)
            ranges[bay.unit_number] = { from = cursor + 1, to = cursor + capacity }
            cursor = cursor + capacity
            if bay.name == "preservation-platform-warehouse" then
                total_bonus = total_bonus + capacity
            end
        end

        assert(#inventory == cursor,
            "Hub inventory size did not match its base size plus connected bay bonuses")
        assert(ranges[freezing_legendary.unit_number].to
            - ranges[freezing_legendary.unit_number].from + 1 == 50,
            "Legendary freezing bay did not contribute its quality-scaled 50 slots")
        assert(ranges[ordinary.unit_number].to
            - ranges[ordinary.unit_number].from + 1 == 20,
            "Ordinary cargo bay did not contribute 20 slots")
        assert(ranges[freezing_normal.unit_number].to
            - ranges[freezing_normal.unit_number].from + 1 == 20,
            "Normal freezing bay did not contribute 20 slots")

        local work, chunk = 0, 0
        while true do
            local entry = scheduler.entry_for(scheduler.platform_key(platform.surface.name, chunk))
            if not entry then break end
            assert(entry.work <= config.MAX_ENTRY_SLOTS, "A platform chunk exceeds the visit limit")
            work, chunk = work + entry.work, chunk + 1
        end
        assert(work == total_bonus,
            "The platform's initial scheduler workload did not include its freezing-bay slots")

        local base_stack = add_spoilable_at(inventory, 1)
        local first_stack = add_spoilable_at(
            inventory, ranges[freezing_legendary.unit_number].from)
        local ordinary_stack = add_spoilable_at(
            inventory, ranges[ordinary.unit_number].from)
        local last_stack = add_spoilable_at(
            inventory, ranges[freezing_normal.unit_number].from)

        after_ticks(22, function()
            local base_baseline = base_stack.spoil_tick
            local first_baseline = first_stack.spoil_tick
            local ordinary_baseline = ordinary_stack.spoil_tick
            local last_baseline = last_stack.spoil_tick

            after_ticks(22, function()
                assert(first_stack.spoil_tick > first_baseline,
                    "The legendary freezing bay's slots were not preserved")
                assert(last_stack.spoil_tick > last_baseline,
                    "The normal freezing bay's slots were not preserved")
                assert(base_stack.spoil_tick == base_baseline,
                    "The hub's original inventory was incorrectly preserved")
                assert(ordinary_stack.spoil_tick == ordinary_baseline,
                    "An ordinary cargo bay's slots were incorrectly preserved")
            end)
        end)
    end)

    test("New-stack observation boundary", function()
        local platform, hub = create_platform()
        extend_platform(platform, 4, 7)
        create_platform_bay(
            platform, "preservation-platform-warehouse", { x = 6, y = 0 }, "normal")

        local inventory = hub.get_inventory(defines.inventory.hub_main)
        local first_bonus_slot = hub.prototype.get_inventory_size(
            defines.inventory.hub_main, hub.quality.name) + 1

        after_ticks(35, function()
            local stack = add_spoilable_at(inventory, first_bonus_slot)
            local inserted_spoil_tick = stack.spoil_tick

            after_ticks(7, function()
                assert(stack.spoil_tick == inserted_spoil_tick,
                    "A newly inserted platform item received retroactive preservation")

                after_ticks(22, function()
                    assert(stack.spoil_tick > inserted_spoil_tick,
                        "Platform preservation did not resume after the new item became its baseline")
                end)
            end)
        end)
    end)

    test("Cargo-bay layout changes", function()
        local platform = create_platform()
        extend_platform(platform, 4, 15)

        create_platform_bay(
            platform, "preservation-platform-warehouse", { x = 6, y = 0 }, "normal")
        local entry = scheduler.entry_for(scheduler.platform_key(platform.surface.name))
        assert(entry and entry.work == 20 and entry.rate_key == "platform",
            "The first freezing bay did not establish its platform workload and rate")

        local function workload()
            local work, chunk = 0, 0
            while true do
                local visit = scheduler.entry_for(scheduler.platform_key(platform.surface.name, chunk))
                if not visit then return work end
                work, chunk = work + visit.work, chunk + 1
            end
        end
        local first_signature = entry.bay_signature

        after_ticks(22, function()
            assert(entry.slot_state_ready,
                "The platform did not establish its initial slot baseline")

            local ordinary = create_platform_bay(
                platform, "cargo-bay", { x = 10, y = 0 }, "normal")
            assert(entry.bay_signature ~= first_signature,
                "Building an ordinary cargo bay did not refresh the platform layout")
            assert(#entry.connected_bays == 2 and entry.work == 20,
                "An ordinary cargo bay was not included in the layout without adding preservation work")
            assert(not entry.slot_state_ready,
                "Adding a cargo bay did not reset platform slot baselines")

            after_ticks(22, function()
                assert(entry.slot_state_ready,
                    "The platform did not establish a baseline after the layout change")

                create_platform_bay(
                    platform, "preservation-platform-warehouse", { x = 14, y = 0 }, "normal")
                local full_signature = entry.bay_signature
                assert(#entry.connected_bays == 3 and workload() == 40,
                    "Adding a second freezing bay did not increase platform preservation work")
                assert(not entry.slot_state_ready,
                    "Adding a freezing bay did not reset platform slot baselines")

                after_ticks(22, function()
                    assert(entry.slot_state_ready,
                        "The platform did not establish a baseline after adding the second freezing bay")

                    ordinary.destroy { raise_destroy = true }

                    assert(entry.bay_signature ~= full_signature,
                        "Removing an ordinary cargo bay did not refresh the platform layout")
                    assert(#entry.connected_bays == 2 and #entry.bays == 2,
                        "The removed ordinary bay remained in the connected or freezing-bay lists")
                    assert(workload() == 40,
                        "Removing an ordinary bay changed the freezing-bay workload")
                    assert(not entry.slot_state_ready,
                        "Removing a cargo bay did not reset platform slot baselines")
                end)
            end)
        end)
    end)

    test("Large mixed platforms share bounded visits", function()
        local tail_stacks = {}
        local largest_visit = 0
        for platform_index = 1, 2 do
            local platform, hub = create_platform()
            extend_platform(platform, 4, 27)
            local inventory = hub.get_inventory(defines.inventory.hub_main)
            local cursor = hub.prototype.get_inventory_size(defines.inventory.hub_main, hub.quality.name)
            local slots, expected = {}, 0
            for i, quality in ipairs({"legendary", "normal", "rare", "legendary", "normal", "rare"}) do
                local freezing = i ~= 2 and i ~= 5
                local bay = create_platform_bay(platform,
                    freezing and "preservation-platform-warehouse" or "cargo-bay",
                    {x = 2 + 4 * i, y = 0}, quality)
                local capacity = bay.prototype.get_inventory_size_bonus(quality)
                if freezing then
                    for slot = cursor + 1, cursor + capacity do slots[slot] = true end
                    expected = expected + capacity
                end
                cursor = cursor + capacity
            end
            local tail = add_spoilable_at(inventory, cursor)
            tail_stacks[#tail_stacks + 1] = {stack = tail, deadline = tail.spoil_tick}

            local work, chunk = 0, 0
            while true do
                local entry = scheduler.entry_for(scheduler.platform_key(platform.surface.name, chunk))
                if not entry then break end
                work, chunk = work + entry.work, chunk + 1
                for slot = entry.from, entry.to do
                    assert(slots[slot], "A platform chunk overlaps or includes ordinary slots")
                    slots[slot] = nil
                end
                local cost = executor.process_entry(entry, game.tick)
                largest_visit = math.max(largest_visit, cost)
                assert(cost == entry.to - entry.from + 1, "Platform visit was billed incorrectly")
            end
            assert(work == expected and not next(slots) and chunk >= 4,
                "The complete freezing allocation was not scheduled")

            local old_name = platform.surface.name
            local tail_entry = scheduler.entry_for(scheduler.platform_key(old_name, chunk - 1))
            platform.surface.name = "preservation-renamed-" .. game.tick .. "-" .. platform_index
            assert(not scheduler.entry_for(scheduler.platform_key(old_name, chunk - 1))
                and scheduler.entry_for(scheduler.platform_key(platform.surface.name, chunk - 1)) == tail_entry,
                "A platform rename did not move the tail chunk")
        end
        assert(largest_visit == config.MAX_ENTRY_SLOTS, "The regression did not exercise a full chunk")
        after_ticks(90, function()
            for _, item in ipairs(tail_stacks) do
                assert(item.stack.spoil_tick > item.deadline,
                    "A platform tail chunk did not receive scheduled preservation")
            end
        end)
    end)

    test("Effective hub resize resets platform observations", function()
        local platform, hub = create_platform()
        extend_platform(platform, 4, 15)
        local freezer = create_platform_bay(
            platform, "preservation-platform-warehouse", {x = 6, y = 0}, "legendary")
        local ordinary = create_platform_bay(platform, "cargo-bay", {x = 10, y = 0}, "normal")
        local inventory = hub.get_inventory(defines.inventory.hub_main)
        local name = platform.surface.name
        local entry = scheduler.entry_for(scheduler.platform_key(name))
        local old_signature, old_size, old_from = entry.bay_signature, #inventory, entry.from
        local stack = add_spoilable_at(inventory, old_from)
        executor.process_entry(entry, game.tick)
        assert(entry.slot_state[old_from], "The old slot observation was not recorded")

        after_ticks(1, function()
            local deadline = stack.spoil_tick
            -- Simulate an integration removing a connected bay without a build
            -- or removal event. Factorio still updates the hub's inventory.
            ordinary.destroy()
            assert(#inventory < old_size and freezer.cargo_bay_connection_owner == hub,
                "The fixture did not resize the surviving hub")
            assert(entry.bay_signature == old_signature, "Unexpected event-driven layout refresh")
            executor.process_entry(entry, game.tick)
            assert(entry.bay_signature ~= old_signature and entry.from == old_from
                and entry.hub_size == #inventory, "A visit reused the pre-resize mapping")
            assert(stack.spoil_tick == deadline, "The first visit recovered time across a resize")
            after_ticks(55, function()
                assert(stack.spoil_tick > deadline,
                    "Preservation did not resume after observing the resized inventory")
            end)
        end)
    end)

    test("Freezer power interface retains Space Age heating", function()
        local platform = create_platform()
        -- A newly created test platform has not yet completed a trip. Park it
        -- explicitly at the cold solar-system edge so the native FreezableEntity
        -- sensor is tested against a known cold space location.
        platform.space_location = "solar-system-edge"
        assert(platform.space_location and platform.space_location.name == "solar-system-edge",
            "Could not park the test platform at the solar-system edge")
        local surface = platform.surface
        local tiles = {}
        for x = 4, 15 do
            for y = -4, 4 do
                tiles[#tiles + 1] = {
                    name = "space-platform-foundation", position = {x = x, y = y},
                }
            end
        end
        surface.set_tiles(tiles, false, false, false, false)
        local freezer = surface.create_entity {
            name = "preservation-warehouse", position = {x = 8, y = 0},
            force = game.forces.player, raise_built = true,
        }
        assert(freezer, "Could not create a powered freezer on the space platform")
        fixtures.register_fixture(freezer)
        local entry = assert(scheduler.entry_for(freezer.unit_number),
            "Space-platform freezer was not tracked")
        local proxy = fixtures.register_fixture(entry.proxy)
        local heat_proxy = fixtures.register_fixture(entry.heat_proxy)
        assert(proxy.type == "electric-energy-interface",
            "Space-platform freezer did not receive the native energy interface")
        assert(heat_proxy and heat_proxy.type == "roboport"
            and heat_proxy.prototype.heating_energy > 0,
            "Space-platform freezer did not receive its native heat-state sensor")
        proxy.energy = proxy.electric_buffer_size
        heat_proxy.energy = heat_proxy.electric_buffer_size
        after_ticks(1, function()
            assert(heat_proxy.frozen,
                "The roboport heat sensor did not freeze in Nauvis orbit")
            executor.check_warehouse_power(game.tick)
            assert(entry.cold_state.level == 0,
                "A frozen freezer sensor did not block thermal preservation")

            local pipe = surface.create_entity {
            name = "heat-pipe", position = {x = 12, y = 0}, force = game.forces.player,
        }
        assert(pipe, "Could not place a heat pipe against the freezer")
            fixtures.register_fixture(pipe)
            local heater = surface.create_entity {
                name = "heat-interface", position = {x = 13, y = 0}, force = game.forces.player,
            }
            assert(heater and heater.temperature,
                "Could not create a Space Age heat source for the freezer test")
            fixtures.register_fixture(heater)
            heater.temperature = 1000
            after_ticks(120, function()
                executor.check_warehouse_power(game.tick)
                assert(not heat_proxy.frozen,
                    "A heat pipe could not thaw the freezer's native heat-state sensor")
                assert(entry.cold_state.level > 0,
                    "The freezer did not resume thermal sampling after external heating")
            end)
        end)
    end)

    test("Legacy platform entries split before their first visit", function()
        local platform, hub = create_platform()
        extend_platform(platform, 4, 11)
        create_platform_bay(platform, "preservation-platform-warehouse", {x = 6, y = 0}, "legendary")
        create_platform_bay(platform, "preservation-platform-warehouse", {x = 10, y = 0}, "normal")
        local name = platform.surface.name
        local entry = scheduler.entry_for(scheduler.platform_key(name))
        local second = scheduler.entry_for(scheduler.platform_key(name, 1))
        local slot = entry.from
        local inventory = hub.get_inventory(defines.inventory.hub_main)
        local stack = add_spoilable_at(inventory, slot)
        executor.process_entry(entry, game.tick)
        scheduler.set_work(entry, entry.work + second.work)
        scheduler.queue_remove(second.key)
        entry.hub_size, entry.from, entry.to = nil, nil, nil
        entry.bay_signature = "legacy layout"
        local deadline = stack.spoil_tick
        after_ticks(1, function()
            local cost = executor.process_entry(entry, game.tick)
            assert(cost == config.MAX_ENTRY_SLOTS, "The legacy visit was not bounded")
            assert(scheduler.entry_for(scheduler.platform_key(name, 1)),
                "The legacy visit did not schedule the remaining slots")
            assert(stack.spoil_tick == deadline, "The legacy mapping granted retroactive preservation")
        end)
    end)
end
