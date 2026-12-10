local fixtures = require("tests.support.preservation-fixtures")
local config = require("script.config")
local scheduler = require("script.scheduler")
local executor = require("script.executor")
local cold = require("script.thermal-state")
local DEFAULT_RATES = fixtures.DEFAULT_RATES
local WAREHOUSE_POWER_CAPACITY = fixtures.WAREHOUSE_POWER_CAPACITY
local WAREHOUSE_POWER_THRESHOLD = fixtures.WAREHOUSE_POWER_THRESHOLD
local add_spoilable = fixtures.add_spoilable
local add_spoilable_at = fixtures.add_spoilable_at
local create_entity = fixtures.create_entity
local create_warehouse = fixtures.create_warehouse
local register_fixture = fixtures.register_fixture
local set_rate = fixtures.set_rate

return function()
    test("Temperature history integration", function()
        local state = cold.new(100, 0, 0)
        local a = {cold_state = state, cold_seen = 0}
        local b = {cold_state = state, cold_seen = 0}
        cold.sample(state, 100, 1)
        assert(cold.recovery(a, 1) == 0, "Cooling credited an earlier warm tick")
        for tick = 2, 6 do cold.sample(state, 100, tick) end
        cold.sample(state, 0, 7)
        cold.sample(state, 100, 8)
        assert(cold.recovery(a, 7) == 5, "Intermediate outage was lost")
        assert(cold.recovery(b, 8) == 5, "Independent chunk baseline was lost")
        cold.sample(state, 50, 9)
        cold.sample(state, 50, 10)
        assert(cold.recovery(a, 2) == 1 and cold.recovery(b, 2) == 1)
        cold.sample(state, 100, 20)
        assert(cold.recovery(a, 10) == 0, "Unobserved interval gained preservation")
        cold.sample(state, 100, 21, true)
        assert(cold.recovery(a, 1) == 0 and state.level == 0, "Unheated proxy preserved items")

        -- Check the original integration formula, including clamping and
        -- non-consecutive samples, independently of the hot-path implementation.
        for _, capacity in ipairs({0, 100}) do
            local actual = cold.new(capacity, 25, 0)
            local previous = capacity > 0 and 25 / capacity or 0
            local total, last = 0, 0
            for _, sample in ipairs({
                {1, 0}, {2, 25}, {3, 100}, {4, 125}, {5, 25, true},
                {6, 75}, {6, 100}, {9, 100}, {10, 50}, {11, 0},
            }) do
                local tick, energy, frozen = sample[1], sample[2], sample[3]
                local level = 0
                if not frozen and capacity > 0 then
                    level = math.max(0, math.min(1, energy / capacity))
                end
                if tick == last + 1 then total = total + math.min(previous, level) end
                cold.sample(actual, energy, tick, frozen)
                assert(actual.level == level and actual.total == total and actual.tick == tick,
                    "Thermal sampling changed the integration formula")
                previous, last = level, tick
            end
        end
    end)

    test("Native energy buffer charge and discharge", function()
        local warehouse = create_entity("freezing-warehouse")
        local proxy = assert(warehouse.surface.find_entity(config.COLD_PROXY_NAME, warehouse.position))
        register_fixture(proxy)
        local entry = assert(scheduler.entry_for(warehouse.unit_number))
        local state = assert(entry.cold_state)
        for _, key in ipairs(scheduler.chunk_keys(warehouse.unit_number)) do
            assert(scheduler.entry_for(key).cold_state == state, "Inventory chunks do not share cold state")
        end
        assert(proxy.energy == 0 and state.level == 0, "New freezers must start warm")
        local p, surface = warehouse.position, warehouse.surface
        local pole = surface.create_entity {
            name = "substation", position = {x = p.x + 5, y = p.y},
            force = warehouse.force,
        }
        assert(pole, "Could not place power test substation")
        register_fixture(pole)
        local generator = surface.create_entity {
            name = "electric-energy-interface", position = {x = p.x + 8, y = p.y},
            force = warehouse.force,
        }
        assert(generator, "Could not create power test source")
        register_fixture(generator)
        generator.power_production = 100000000
        generator.power_usage = 0
        generator.energy = generator.electric_buffer_size
        proxy.energy = 0

        after_ticks(60, function()
            local charge = proxy.energy
            assert(math.abs(charge - 20000000) < 1000000, "Unexpected native charge: " .. charge)
            assert(state.level > 0 and state.level < 0.01, "Native cold state did not follow energy")
            proxy.energy = proxy.electric_buffer_size
            local inv = warehouse.get_inventory(defines.inventory.chest)
            local stack = add_spoilable_at(inv, #inv)
            after_ticks(60, function()
                local full = proxy.energy
                assert(full == proxy.electric_buffer_size, "Powered buffer did not stay full")
                assert(state.level == 1, "Full charge is not full preservation")
                local baseline = stack.spoil_tick
                generator.destroy()
                after_ticks(60, function()
                    local loss = full - proxy.energy
                    log(("COLD-NATIVE charge-J/s=%g full-J=%g loss-J/s=%g"):format(charge, full, loss))
                    assert(math.abs(loss - 10000000) < 1000000, "Unexpected discharge rate")
                    assert(state.level < 1 and state.level > 0.99, "Cold did not decay gradually")
                    assert(stack.spoil_tick > baseline, "Outage discarded residual cold")
                end)
            end)
        end)
    end)

    test("Insufficient electrical supply preserves in proportion to delivered energy", function()
        local freezer = create_entity("freezing-warehouse")
        local surface, position = freezer.surface, freezer.position
        local proxy = assert(surface.find_entity(config.COLD_PROXY_NAME, position))
        local keys = scheduler.chunk_keys(freezer.unit_number)
        local first = assert(scheduler.entry_for(keys[1]))
        local tail = assert(scheduler.entry_for(keys[#keys]))
        local state = first.cold_state
        assert(state and tail.cold_state == state and #keys > 1,
            "Freezer chunks do not share their thermal state")

        local pole = surface.create_entity {
            name = "substation", position = {x = position.x + 5, y = position.y},
            force = freezer.force,
        }
        assert(pole, "Could not place the underpowered test substation")
        register_fixture(pole)
        local generator = surface.create_entity {
            name = "electric-energy-interface", position = {x = position.x + 8, y = position.y},
            force = freezer.force,
        }
        assert(generator, "Could not create the underpowered test source")
        register_fixture(generator)
        generator.power_production = 5000000
        generator.power_usage = 0
        generator.energy = generator.electric_buffer_size
        local demand = settings.startup["fridge-power-consumption"].value * 1000000
        assert(generator.power_production < demand,
            "The test source must provide less power than the freezer's configured demand")

        proxy.energy = proxy.electric_buffer_size / 2
        local initial_energy = proxy.energy
        after_ticks(60, function()
            executor.check_warehouse_power(game.tick)
            assert(proxy.energy > proxy.electric_buffer_size * 0.4
                and proxy.energy < proxy.electric_buffer_size * 0.6,
                "The underpowered network unexpectedly filled or exhausted the freezer buffer")
            assert(math.abs(state.level - proxy.energy / state.capacity) < 0.000001,
                "Thermal level did not follow the actual partially charged buffer")

            local inventory = freezer.get_inventory(defines.inventory.chest)
            local stack = add_spoilable_at(inventory, #inventory)
            executor.process_entry(tail, game.tick)
            local baseline = stack.spoil_tick
            local integrated_before = math.floor(state.total)

            after_ticks(60, function()
                executor.check_warehouse_power(game.tick)
                executor.process_entry(tail, game.tick)
                local credited = math.floor(state.total) - integrated_before
                assert(credited > 0 and credited < 60,
                    "Insufficient supply did not produce a fractional cold-recovery interval")
                assert(stack.spoil_tick - baseline == credited,
                    "The tail chunk did not receive exactly its independently accumulated cold recovery")
                assert(proxy.energy > proxy.electric_buffer_size * 0.4
                    and proxy.energy < proxy.electric_buffer_size * 0.6
                    and state.level > 0.4 and state.level < 0.6,
                    "The underpowered freezer incorrectly behaved as fully charged or fully warm")
            end)
        end)
    end)

    test("Preservation-rate history", function()
        local fridge = create_entity("refrigerater")
        local stack = add_spoilable(fridge.get_inventory(defines.inventory.chest))

        after_ticks(22, function()
            local baseline = stack.spoil_tick

            set_rate("fridge", 1)
            after_ticks(5, function()
                set_rate("fridge", DEFAULT_RATES.fridge)
                after_ticks(14, function()
                    local recovered = stack.spoil_tick - baseline
                    assert(recovered >= 10 and recovered <= 14,
                        "Expected only the rate-5 portions of the interval to be recovered; got "
                            .. recovered .. " ticks")
                end)
            end)
        end)
    end)

    test("Legacy shared-rate migration", function()
        local previous_fridge = settings.global["fridge-freeze-rate"].value
        local previous_wagon = settings.global["fridge-wagon-freeze-rate"].value
        local previous_inserter = settings.global["fridge-inserter-freeze-rate"].value
        local previous_version = storage.preservation_rate_settings_version

        settings.global["fridge-freeze-rate"] = { value = 7 }
        settings.global["fridge-wagon-freeze-rate"] = { value = 20 }
        settings.global["fridge-inserter-freeze-rate"] = { value = 20 }
        storage.preservation_rate_settings_version = nil

        assert(config.migrate_legacy_rates(),
            "The legacy preservation settings were not migrated")
        assert(settings.global["fridge-wagon-freeze-rate"].value == 7,
            "The old shared rate was not copied to preservation wagons")
        assert(settings.global["fridge-inserter-freeze-rate"].value == 7,
            "The old shared rate was not copied to preservation inserters")

        settings.global["fridge-wagon-freeze-rate"] = { value = 9 }
        assert(not config.migrate_legacy_rates(),
            "The legacy settings migration ran more than once")
        assert(settings.global["fridge-wagon-freeze-rate"].value == 9,
            "A later migration overwrote a player's wagon setting")

        settings.global["fridge-freeze-rate"] = { value = previous_fridge }
        settings.global["fridge-wagon-freeze-rate"] = { value = previous_wagon }
        settings.global["fridge-inserter-freeze-rate"] = { value = previous_inserter }
        storage.preservation_rate_settings_version = previous_version
        config.refresh()
    end)

    test("Independent rates on new saves", function()
        local previous_fridge = settings.global["fridge-freeze-rate"].value
        local previous_wagon = settings.global["fridge-wagon-freeze-rate"].value
        local previous_inserter = settings.global["fridge-inserter-freeze-rate"].value
        local previous_version = storage.preservation_rate_settings_version

        storage.preservation_rate_settings_version = nil
        config.initialize_rate_settings()
        settings.global["fridge-freeze-rate"] = { value = 7 }
        settings.global["fridge-wagon-freeze-rate"] = { value = 13 }
        settings.global["fridge-inserter-freeze-rate"] = { value = 17 }

        assert(not config.migrate_legacy_rates(),
            "A new save incorrectly ran the legacy shared-rate migration")
        assert(settings.global["fridge-wagon-freeze-rate"].value == 13,
            "A new save's wagon setting was overwritten")
        assert(settings.global["fridge-inserter-freeze-rate"].value == 17,
            "A new save's inserter setting was overwritten")

        settings.global["fridge-freeze-rate"] = { value = previous_fridge }
        settings.global["fridge-wagon-freeze-rate"] = { value = previous_wagon }
        settings.global["fridge-inserter-freeze-rate"] = { value = previous_inserter }
        storage.preservation_rate_settings_version = previous_version
        config.refresh()
    end)

    test("Normal decay and complete preservation", function()
        set_rate("fridge", 1)
        set_rate("warehouse", 0)

        local fridge = create_entity("refrigerater")
        local warehouse, proxy = create_warehouse()
        proxy.energy = WAREHOUSE_POWER_CAPACITY
        assert(proxy.energy > WAREHOUSE_POWER_THRESHOLD,
            "The test warehouse proxy could not be powered")

        local fridge_stack = add_spoilable(
            fridge.get_inventory(defines.inventory.chest))
        local warehouse_stack = add_spoilable(
            warehouse.get_inventory(defines.inventory.chest))

        after_ticks(22, function()
            local fridge_baseline = fridge_stack.spoil_tick
            local warehouse_baseline = warehouse_stack.spoil_tick

            after_ticks(22, function()
                assert(fridge_stack.spoil_tick == fridge_baseline,
                    "An ordinary refrigerator preserved items at rate 1")
                assert(warehouse_stack.spoil_tick > warehouse_baseline,
                    "A powered warehouse with rate 0 did not fully preserve its contents")
            end)
        end)
    end)

    test("Power-outage preservation accounting", function()
        local warehouse, proxy = create_warehouse()
        proxy.energy = WAREHOUSE_POWER_CAPACITY
        assert(proxy.energy > WAREHOUSE_POWER_THRESHOLD,
            "The test warehouse proxy could not be powered")

        local stack = add_spoilable(
            warehouse.get_inventory(defines.inventory.chest))

        after_ticks(3, function()
            local baseline = stack.spoil_tick
            proxy.energy = 0

            after_ticks(10, function()
                proxy.energy = WAREHOUSE_POWER_CAPACITY

                -- The next ordinary inventory visit is still ahead. If the
                -- outage interval was incorrectly credited, the item will
                -- already have received preservation by this point.
                after_ticks(10, function()
                    assert(stack.spoil_tick == baseline,
                        "The warehouse credited preservation across its power outage")

                    after_ticks(12, function()
                        assert(stack.spoil_tick > baseline,
                            "Preservation did not resume after warehouse power was restored")
                    end)
                end)
            end)
        end)
    end)
end
