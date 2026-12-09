local fixtures = require("tests.support.preservation-fixtures")
local scheduler = require("script.scheduler")
local add_spoilable_at = fixtures.add_spoilable_at
local create_platform = fixtures.create_platform
local create_platform_bay = fixtures.create_platform_bay
local extend_platform = fixtures.extend_platform

return function()
    test("a platform preserves only the ranges allocated to connected freezing bays", function()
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

        local entry = scheduler.entry_for(scheduler.platform_key(platform.surface.name))
        assert(entry and entry.work == total_bonus,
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

    test("a new item in a freezing platform bay is not preserved before its first observation", function()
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

    test("platform cargo-bay changes rebuild the connected layout and workload", function()
        local platform = create_platform()
        extend_platform(platform, 4, 15)

        create_platform_bay(
            platform, "preservation-platform-warehouse", { x = 6, y = 0 }, "normal")
        local entry = scheduler.entry_for(scheduler.platform_key(platform.surface.name))
        assert(entry and entry.work == 20 and entry.rate_key == "platform",
            "The first freezing bay did not establish its platform workload and rate")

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
                assert(#entry.connected_bays == 3 and entry.work == 40,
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
                    assert(entry.work == 40,
                        "Removing an ordinary bay changed the freezing-bay workload")
                    assert(not entry.slot_state_ready,
                        "Removing a cargo bay did not reset platform slot baselines")
                end)
            end)
        end)
    end)
end
