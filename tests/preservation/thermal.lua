local fixtures = require("tests.support.preservation-fixtures")
local config = require("script.config")
local scheduler = require("script.scheduler")
local executor = require("script.executor")
local cold = require("script.thermal-state")
local research = require("script.thermal-research")
local unlocks = require("script.thermal-unlocks")
local thermal = require("shared.thermal")
local WAREHOUSE_POWER_CAPACITY = fixtures.WAREHOUSE_POWER_CAPACITY
local add_spoilable = fixtures.add_spoilable
local add_spoilable_at = fixtures.add_spoilable_at
local create_entity = fixtures.create_entity
local create_warehouse = fixtures.create_warehouse
local register_fixture = fixtures.register_fixture
local set_rate = fixtures.set_rate

-- Factorio runtime energy rates are stored in joules per tick (60 ticks/second).
local function watts_to_joules_per_tick(watts)
    return watts / 60
end

-- The electric-network GUI lists input (consumption) and output (production).
-- These are flow statistics, not the configured maximum input or output.
local function reported_flow_watts(pole, prototype_name, category)
    local stats = pole.electric_network_statistics
    assert(stats and stats.valid, "Power test pole has no valid network statistics")
    return stats.get_flow_count {
        name = prototype_name,
        category = category,
        precision_index = defines.flow_precision_index.five_seconds,
    } * 60
end

local function assert_power_watts(actual, expected, label)
    local tolerance = math.max(1000, math.abs(expected) * 0.01)
    assert(math.abs(actual - expected) <= tolerance,
        ("%s: expected %.3f MW, got %.3f MW")
            :format(label, expected / 1000000, actual / 1000000))
end

local function assert_only_proxy_consumes(stats, proxy_name)
    for name, energy in pairs(stats.input_counts) do
        if name ~= proxy_name and energy > 0 then
            error(("Unexpected electrical consumer %s in isolated freezer network")
                :format(name))
        end
    end
end

return function()
    test("Existing equipment follows its force research without retroactive credit", function()
        local a = game.create_force("pccl-thermal-rate-a")
        local b = game.create_force("pccl-thermal-rate-b")
        local chest_a = create_entity("refrigerater", a)
        local chest_b = create_entity("refrigerater", b)
        a.technologies[thermal.tiers[1].id].researched = true
        b.technologies[thermal.tiers[1].id].researched = true
        local entry_a = assert(scheduler.entry_for(chest_a.unit_number))
        local entry_b = assert(scheduler.entry_for(chest_b.unit_number))
        local sa = add_spoilable_at(chest_a.get_inventory(defines.inventory.chest), 1)
        local sb = add_spoilable_at(chest_b.get_inventory(defines.inventory.chest), 1)
        local start = game.tick
        executor.process_entry(entry_a, start)
        executor.process_entry(entry_b, start)
        -- Keep a genuinely outstanding interval across the research event.
        -- Completed intervals are deliberately pruned from rate history.
        executor.probe_remove(chest_a.unit_number)
        executor.probe_remove(chest_b.unit_number)
        scheduler.schedule_at(entry_a, start, 1000)
        scheduler.schedule_at(entry_b, start, 1000)
        local initial_a, initial_b = sa.spoil_tick, sb.spoil_tick
        assert(entry_a.shared_thermal and entry_b.shared_thermal)
        assert(research.rate(entry_a) == 5 and research.rate(entry_b) == 5,
            "Identical equipment did not use its force research")

        local function recovered(from_tick, to_tick, rate)
            return to_tick - from_tick - (math.floor(to_tick / rate) - math.floor(from_tick / rate))
        end

        after_ticks(60, function()
            local boundary = game.tick
            a.technologies[thermal.tiers[2].id].researched = true
            a.technologies[thermal.tiers[3].id].researched = true
            assert(research.rate(entry_a) == 20 and research.rate(entry_b) == 5,
                "Research did not update the existing machine or leaked across forces")
            -- The history function must split an interval which spans the
            -- research event, even when the scheduler has not visited yet.
            assert(entry_a.last == start, "The test interval was already visited")
            assert(research.recovery(entry_a, boundary - 20, boundary + 20, recovered)
                == recovered(boundary - 20, boundary, 5) + recovered(boundary, boundary + 20, 20),
                "Research retroactively changed the previous interval")
            after_ticks(60, function()
                local now = game.tick
                executor.process_entry(entry_a, now)
                executor.process_entry(entry_b, now)
                assert(sa.spoil_tick - initial_a ==
                    recovered(start, boundary, 5) + recovered(boundary, now, 20),
                    "Existing chest did not follow the force's elapsed research history")
                assert(sb.spoil_tick - initial_b == recovered(start, now, 5),
                    "Other force's chest changed preservation rate")
                a.technologies[thermal.tiers[2].id].researched = false
                assert(research.rate(entry_a) == 5, "Research reversal did not restore the lower capability")
                a.technologies[thermal.tiers[1].id].researched = false
                assert(research.rate(entry_a) == 1, "Unresearched equipment retained a prototype rate")
                chest_a.force = b
                executor.process_entry(entry_a, game.tick)
                assert(entry_a.force_index == b.index and entry_a.last == game.tick,
                    "Ownership change did not rebase the preservation interval")
                game.merge_forces(a, game.forces.neutral)
                game.merge_forces(b, game.forces.neutral)
            end)
        end)
    end)

    test("Portable pod reserve uses joules and dispatch cost", function()
        local inv = game.create_inventory(2)
        local function make_pod(index, cost)
            assert(inv[index].set_stack {name = "portable-cold-chain-pod", count = 1})
            local pod = inv[index].item
            local cargo = pod.get_inventory(defines.inventory.item_main)
            local stack = add_spoilable_at(cargo, 1)
            stack.spoil_tick = game.tick + 600
            executor.register_portable_pod(pod, 2250, cost, game.tick)
            local entry = assert(scheduler.entry_for("portable:" .. tostring(pod.item_number)))
            scheduler.schedule_at(entry, game.tick, 1000)
            return pod, stack, stack.spoil_tick
        end

        local baseline, baseline_stack, baseline_deadline = make_pod(1, 1000)
        local efficient, efficient_stack, efficient_deadline = make_pod(2, 250)
        after_ticks(4, function()
            executor.visit_portable_pod(baseline, game.tick)
            executor.visit_portable_pod(efficient, game.tick)
            assert(executor.portable_pod_charge(baseline) == 250,
                "Baseline pod did not spend two full ticks of energy")
            assert(executor.portable_pod_charge(efficient) == 1250,
                "Efficient pod did not spend four ticks at its dispatch cost")
            assert(baseline_stack.spoil_tick == baseline_deadline + 2
                and efficient_stack.spoil_tick == efficient_deadline + 4,
                "Pod preservation did not follow available energy")
            assert(not scheduler.entry_for("portable:" .. tostring(baseline.item_number)),
                "Insufficient reserve for a full tick left the pod active")
            executor.visit_portable_pod(efficient, game.tick)
            assert(executor.portable_pod_charge(efficient) == 1250,
                "A repeated visit spent energy twice")
            after_ticks(5, function()
                executor.visit_portable_pod(efficient, game.tick)
                assert(executor.portable_pod_charge(efficient) == 0
                    and efficient_stack.spoil_tick == efficient_deadline + 9,
                    "Efficient pod did not exhaust its finite reserve")
                inv.destroy()
            end)
        end)
    end)

    test("Thermal Efficiency scales maintenance power and preserves charge throughput", function()
        local force = game.create_force("pccl-efficiency-power-a")
        local other = game.create_force("pccl-efficiency-power-b")
        local freezer_name = prototypes.entity["freezing-py-warehouse-basic"]
            and "freezing-py-warehouse-basic" or "preservation-warehouse"
        local freezer = create_entity(freezer_name, force)
        local other_freezer = create_entity(freezer_name, other)
        local entry = assert(scheduler.entry_for(freezer.unit_number))
        local other_entry = assert(scheduler.entry_for(other_freezer.unit_number))
        local proxy, other_proxy = entry.proxy, other_entry.proxy
        -- Keep the second force's freezer and its power interface outside the
        -- measured network. Electric networks are not force-scoped.
        local far_position = {x = freezer.position.x + 1000, y = freezer.position.y}
        assert(other_freezer.teleport(far_position),
            "Could not isolate the second force's freezer")
        assert(other_proxy.teleport(far_position),
            "Could not isolate the second force's power interface")
        assert(proxy.type == "electric-energy-interface",
            "The powered freezer is not using the runtime-adjustable interface")
        local base_usage = proxy.power_usage
        local base_flow = proxy.get_electric_input_flow_limit()
        assert(base_flow and base_flow > 0, "Freezer source has no buffer-recharge limit")
        local capacity = proxy.electric_buffer_size
        local other_usage = other_proxy.power_usage
        force.technologies[thermal.tiers[4].id].researched = true
        local final_technology = assert(force.technologies[
            thermal.efficiency_technology .. "-" .. thermal.efficiency_max_level],
            "Final Thermal Efficiency technology is missing")
        assert(final_technology.prototype.max_level == thermal.efficiency_max_level,
            "Thermal Efficiency does not have its finite level cap")

        for level, percent in ipairs(thermal.efficiency_energy_percent) do
            local completed = level - 1
            if completed > 0 then
                force.technologies[thermal.efficiency_technology .. "-" .. completed].researched = true
            end
            assert(research.efficiency_level(force) == completed,
                "Thermal Efficiency did not resolve the completed research level")
            unlocks.sync(force)
            local scale = percent / 100
            assert(math.abs(proxy.power_usage - base_usage * scale) < 1,
                "Thermal Efficiency level " .. (level - 1) .. " set the wrong maintenance draw")
            assert(math.abs(proxy.get_electric_input_flow_limit() - base_flow) < 1,
                "Thermal Efficiency changed the fixed buffer-recharge throughput")
            assert(other_proxy.power_usage == other_usage,
                "Thermal Efficiency leaked between forces")
            assert(proxy.electric_buffer_size == capacity,
                "Thermal Efficiency changed the freezer's thermal capacity")
        end

        local position = freezer.position
        local surface = freezer.surface
        local pole = surface.create_entity {
            name = "substation", position = {x = position.x + 5, y = position.y}, force = force,
        }
        assert(pole, "Could not place the efficiency test substation")
        register_fixture(pole)
        local generator = surface.create_entity {
            name = "electric-energy-interface",
            position = {x = position.x + 8, y = position.y}, force = force,
        }
        assert(generator, "Could not create the efficiency test generator")
        register_fixture(generator)
        generator.power_production = watts_to_joules_per_tick(100000000)
        generator.power_usage = 0
        generator.output_flow_limit = watts_to_joules_per_tick(10000000)
        generator.energy = generator.electric_buffer_size
        assert(pole.electric_network_id == proxy.electric_network_id
            and pole.electric_network_id == generator.electric_network_id,
            "The efficiency test power network is not connected")
        assert(other_proxy.electric_network_id ~= proxy.electric_network_id,
            "The second force's freezer shares the measured electrical network")

        local expected_usage = base_usage * 0.25 * 60
        local expected_input = 10000000
        proxy.energy = 0
        after_ticks(360, function()
            local seconds = 6
            local reported = reported_flow_watts(pole, proxy.name, "input")
            local produced = reported_flow_watts(pole, generator.name, "output")
            local stored = proxy.energy / seconds
            assert_power_watts(reported, expected_input,
                "Level-10 freezer network consumption")
            assert_power_watts(produced, expected_input,
                "Level-10 freezer generator output")
            assert_power_watts(stored, expected_input - expected_usage,
                "Level-10 freezer buffer growth")
            assert_only_proxy_consumes(pole.electric_network_statistics, proxy.name)
            assert(proxy.energy > 0 and proxy.energy < capacity,
                "Level-10 freezer did not retain a partial native energy buffer")
            -- Verify a newly built freezer after research, but keep its proxy
            -- out of the isolated network measurement above.
            local late_freezer = create_entity(freezer_name, force)
            local late_proxy = assert(scheduler.entry_for(late_freezer.unit_number)).proxy
            assert(math.abs(late_proxy.power_usage - base_usage * 0.25) < 1
                and math.abs(late_proxy.get_electric_input_flow_limit() - base_flow) < 1,
                "A freezer built after research did not inherit efficiency and buffer-charge settings")
            game.merge_forces(force, game.forces.neutral)
            game.merge_forces(other, game.forces.neutral)
        end)
    end)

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

    test("Native energy buffer and electrical network reporting", function()
        local warehouse = create_entity("preservation-warehouse")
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
        local generator_position = {x = p.x + 8, y = p.y}
        local generator = surface.create_entity {
            name = "electric-energy-interface", position = generator_position,
            force = warehouse.force,
        }
        assert(generator, "Could not create power test source")
        register_fixture(generator)
        generator.power_production = watts_to_joules_per_tick(100000000)
        generator.power_usage = 0
        generator.energy = generator.electric_buffer_size
        proxy.energy = 0

        assert(pole.electric_network_id == proxy.electric_network_id,
            "Freezer power proxy is not connected to the measured network")
        assert(pole.electric_network_id == generator.electric_network_id,
            "Test generator is not connected to the measured network")

        local idle = settings.startup["fridge-power-consumption"].value * 1000000
        local capacity = settings.startup["fridge-power-capacity"].value * 1000000
        local input_limit = proxy.get_electric_input_flow_limit() * 60
        assert(math.abs(input_limit - idle * 3) < 1,
            "Freezer input-flow limit does not match its configured 3x charging limit")
        assert(math.abs(proxy.electric_buffer_size - capacity) < 1,
            "Freezer buffer does not match its configured capacity")

        local ticks, seconds = 360, 6
        local initial_energy = proxy.energy
        after_ticks(ticks, function()
            local gained = proxy.energy - initial_energy
            local reported = reported_flow_watts(pole, proxy.name, "input")
            local buffer_rate = gained / seconds
            local delivered = idle + buffer_rate
            assert_power_watts(reported, input_limit, "Charging reported consumption")
            assert_power_watts(reported_flow_watts(pole, generator.name, "output"),
                delivered, "Charging reported production")
            assert_power_watts(delivered, input_limit, "Charging delivered power")
            assert_power_watts(buffer_rate, idle * 2, "Charging buffer growth")
            assert_only_proxy_consumes(pole.electric_network_statistics, proxy.name)
            assert(math.abs(state.level - proxy.energy / capacity) < 0.000001,
                "Thermal level did not follow the charging buffer")
            log(("COLD-POWER charging: consumption=%gMW delivered=%gMW buffer=%gMW")
                :format(reported / 1000000, delivered / 1000000,
                    buffer_rate / 1000000))

            proxy.energy = proxy.electric_buffer_size
            local full_start = proxy.energy
            local inv = warehouse.get_inventory(defines.inventory.chest)
            local stack = add_spoilable_at(inv, #inv)
            after_ticks(ticks, function()
                local full = proxy.energy
                local full_draw = reported_flow_watts(pole, proxy.name, "input")
                local full_buffer_rate = (full - full_start) / seconds
                assert(full == proxy.electric_buffer_size, "Powered buffer did not stay full")
                assert(state.level == 1, "Full charge is not full preservation")
                assert_power_watts(full_draw, idle, "Fully charged reported consumption")
                assert_power_watts(reported_flow_watts(pole, generator.name, "output"),
                    idle, "Fully charged reported production")
                assert_power_watts(idle + full_buffer_rate, idle,
                    "Fully charged delivered power")
                assert_power_watts(full_buffer_rate, 0, "Fully charged buffer growth")
                assert_only_proxy_consumes(pole.electric_network_statistics, proxy.name)

                -- Start the outage from a known partial charge so recovery
                -- remains below capacity for the entire measurement window.
                proxy.energy = proxy.electric_buffer_size / 2
                local outage_start = proxy.energy
                local baseline = stack.spoil_tick
                generator.destroy()
                after_ticks(ticks, function()
                    local outage_energy = proxy.energy
                    local loss_rate = (outage_energy - outage_start) / seconds
                    local outage_draw = reported_flow_watts(pole, proxy.name, "input")
                    log(("COLD-POWER outage: consumption=%gMW delivered=%gMW buffer=%gMW")
                        :format(outage_draw / 1000000, (idle + loss_rate) / 1000000,
                            loss_rate / 1000000))
                    -- With no source attached, the consumption graph is zero;
                    -- the freezer still consumes stored buffer energy internally.
                    assert_power_watts(outage_draw, 0, "Power-outage reported consumption")
                    assert_power_watts(idle + loss_rate, 0, "Power-outage delivered power")
                    assert_power_watts(loss_rate, -idle, "Power-outage buffer loss")
                    assert(state.level < 0.5 and state.level > 0.4,
                        "Cold did not decay gradually during the outage")
                    assert(stack.spoil_tick > baseline,
                        "Outage discarded residual cold")
                    assert_only_proxy_consumes(pole.electric_network_statistics, proxy.name)

                    local restored = surface.create_entity {
                        name = "electric-energy-interface",
                        position = generator_position,
                        force = warehouse.force,
                    }
                    assert(restored, "Could not restore the test power source")
                    register_fixture(restored)
                    restored.power_production = watts_to_joules_per_tick(100000000)
                    restored.power_usage = 0
                    restored.energy = restored.electric_buffer_size
                    assert(pole.electric_network_id == restored.electric_network_id,
                        "Restored generator did not rejoin the freezer network")

                    after_ticks(ticks, function()
                        local recovered = proxy.energy - outage_energy
                        local recovery_rate = recovered / seconds
                        local recovery_draw = reported_flow_watts(pole, proxy.name, "input")
                        assert_power_watts(recovery_draw, input_limit,
                            "Power-restoration reported consumption")
                        assert_power_watts(reported_flow_watts(pole, restored.name, "output"),
                            idle + recovery_rate, "Power-restoration reported production")
                        assert_power_watts(idle + recovery_rate, input_limit,
                            "Power-restoration delivered power")
                        assert_power_watts(recovery_rate, idle * 2,
                            "Power-restoration buffer growth")
                        assert(state.level < 1 and state.level > 0.4,
                            "Cold did not recover gradually with restored power")
                        assert(math.abs(state.level - proxy.energy / capacity) < 0.000001,
                            "Thermal level did not follow the recovering buffer")
                        assert_only_proxy_consumes(pole.electric_network_statistics, proxy.name)
                        log(("COLD-POWER recovery: consumption=%gMW delivered=%gMW buffer=%gMW")
                            :format(recovery_draw / 1000000,
                                (idle + recovery_rate) / 1000000,
                                recovery_rate / 1000000))
                    end)
                end)
            end)
        end)
    end)

    test("Insufficient electrical supply preserves in proportion to delivered energy", function()
        local freezer = create_entity("preservation-warehouse")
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
        local supply_watts = 5000000
        generator.power_production = watts_to_joules_per_tick(supply_watts)
        generator.power_usage = 0
        -- Limit delivery as well as generation: a precharged interface can
        -- otherwise supply more than its generation rate from stored energy.
        generator.input_flow_limit = 0
        generator.output_flow_limit = watts_to_joules_per_tick(supply_watts)
        generator.energy = generator.electric_buffer_size
        assert(pole.electric_network_id == proxy.electric_network_id
            and pole.electric_network_id == generator.electric_network_id,
            "Underpowered source and freezer are not on the same network")
        local idle = settings.startup["fridge-power-consumption"].value * 1000000
        local input_limit = proxy.get_electric_input_flow_limit() * 60
        assert(math.abs(input_limit - idle * 3) < 1,
            "Freezer input-flow limit does not match its configured 3x charging limit")
        assert(supply_watts < idle,
            "The test source must provide less power than the freezer's idle consumption")
        assert_power_watts(generator.power_production * 60, supply_watts,
            "Underpowered test generator production setting")
        assert_power_watts(generator.output_flow_limit * 60, supply_watts,
            "Underpowered test generator output limit")

        proxy.energy = proxy.electric_buffer_size / 2
        local initial_energy = proxy.energy
        after_ticks(360, function()
            executor.check_warehouse_power(game.tick)
            local reported = reported_flow_watts(pole, proxy.name, "input")
            local buffer_rate = (proxy.energy - initial_energy) / 6
            local delivered = idle + buffer_rate
            local produced = reported_flow_watts(pole, generator.name, "output")
            log(("COLD-POWER underpowered: consumption=%gMW production=%gMW delivered=%gMW buffer=%gMW")
                :format(reported / 1000000, produced / 1000000, delivered / 1000000,
                    buffer_rate / 1000000))
            assert_power_watts(produced, supply_watts, "Underpowered reported production")
            assert_power_watts(delivered, supply_watts, "Underpowered delivered power")
            assert_power_watts(buffer_rate, supply_watts - idle, "Underpowered buffer loss")
            assert_power_watts(reported, produced, "Underpowered reported consumption")
            assert_only_proxy_consumes(pole.electric_network_statistics, proxy.name)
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
        local force = game.create_force("pccl-fridge-rate-history")
        local fridge = create_entity("refrigerater", force)
        local entry = assert(scheduler.entry_for(fridge.unit_number))
        local stack = add_spoilable(fridge.get_inventory(defines.inventory.chest))
        assert(entry.shared_thermal and research.rate(entry) == 1,
            "An unresearched legacy refrigerator did not use the base thermal rate")

        local function recovered(from_tick, to_tick, rate)
            return to_tick - from_tick
                - (math.floor(to_tick / rate) - math.floor(from_tick / rate))
        end

        after_ticks(22, function()
            executor.process_entry(entry, game.tick)
            local baseline = stack.spoil_tick
            local start = game.tick
            force.technologies[thermal.tiers[1].id].researched = true
            assert(research.rate(entry) == 5, "Thermal Engineering 1 did not improve the refrigerator")
            local history = storage.force_thermal_history[force.index]
            local high_rate_start = history[#history].tick
            assert(history[#history].rate == 5, "The high-rate research boundary was not recorded")
            after_ticks(14, function()
                force.technologies[thermal.tiers[1].id].researched = false
                assert(research.rate(entry) == 1, "Reversing Thermal Engineering did not restore base preservation")
                history = storage.force_thermal_history[force.index]
                local lower_rate_start = history[#history].tick
                assert(history[#history].rate == 1, "The base-rate research boundary was not recorded")
                after_ticks(5, function()
                    local now = game.tick
                    executor.process_entry(entry, now)
                    local expected = recovered(start, high_rate_start, 1)
                        + recovered(high_rate_start, lower_rate_start, 5)
                        + recovered(lower_rate_start, now, 1)
                    local actual = stack.spoil_tick - baseline
                    assert(actual >= 10 and actual <= expected,
                        "Research-boundary recovery was outside the expected range: actual="
                            .. tostring(actual) .. ", expected_max=" .. tostring(expected)
                            .. ", high_start=" .. tostring(high_rate_start)
                            .. ", base_start=" .. tostring(lower_rate_start)
                            .. ", start=" .. tostring(start) .. ", now=" .. tostring(now))
                    game.merge_forces(force, game.forces.neutral)
                end)
            end)
        end)
    end)

    test("Normal decay and complete preservation", function()
        -- The legacy warehouse-rate setting must not control the canonical freezer.
        set_rate("warehouse", 1)

        local force = game.create_force("pccl-unresearched-refrigerator")
        local fridge = create_entity("refrigerater", force)
        local fridge_entry = assert(scheduler.entry_for(fridge.unit_number))
        assert(fridge_entry.shared_thermal and research.rate(fridge_entry) == 1,
            "An unresearched refrigerator did not use the base thermal rate")
        local warehouse, proxy = create_warehouse()
        proxy.energy = WAREHOUSE_POWER_CAPACITY
        assert(proxy.energy == proxy.electric_buffer_size,
            "The test freezer proxy was not fully charged")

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
                    "A fully charged powered freezer did not fully preserve its contents")
                game.merge_forces(force, game.forces.neutral)
            end)
        end)
    end)

end
