local config = require("script.config")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local fixtures = require("tests.support.preservation-fixtures")
local research_force = require("tests.support.thermal-force")

local function proxy_count(entity, name)
    return #entity.surface.find_entities_filtered{name = name, position = entity.position}
end

return function()
    test("Repeated warehouse build notification keeps one proxy", function()
        local warehouse, proxy = fixtures.create_warehouse()
        local uid = warehouse.unit_number
        local keys = scheduler.chunk_keys(uid)
        assert(#keys > 1, "This test needs a multi-chunk warehouse")
        proxy.energy = fixtures.WAREHOUSE_POWER_CAPACITY
        script.raise_script_built {entity = warehouse}
        local copies = warehouse.surface.find_entities_filtered {
            name = proxy.name, position = warehouse.position,
        }
        assert(#copies == 1 and copies[1] == proxy, "The duplicate build left a second power proxy")
        assert(proxy.energy == fixtures.WAREHOUSE_POWER_CAPACITY, "The duplicate build lost the original charge")
        for _, key in ipairs(keys) do
            assert(scheduler.entry_for(key).proxy == proxy, "A chunk stopped using the original proxy")
        end
        assert(fixtures.probe_for(uid), "The built warehouse lost its probe")
        warehouse.destroy {raise_destroy = true}
        assert(not proxy.valid and not fixtures.probe_for(uid) and #scheduler.chunk_keys(uid) == 0,
            "Warehouse destruction left a proxy, probe, or scheduler chunk")
    end)

    test("Cloning warehouse and proxy leaves one owned proxy", function()
        local warehouse, proxy = fixtures.create_warehouse()
        local surface = warehouse.surface
        local position = {warehouse.position.x, warehouse.position.y + 24}
        surface.request_to_generate_chunks(position, 1)
        surface.force_generate_chunk_requests()
        surface.clone_entities {entities = {warehouse, proxy}, destination_offset = {0, 24}}
        local clone = fixtures.register_fixture(assert(surface.find_entity(warehouse.name, position)))
        local key = clone.unit_number
        local entry = assert(scheduler.entry_for(key), "Clone was not tracked")
        local clone_proxy = fixtures.register_fixture(entry.proxy)
        assert(clone_proxy ~= proxy and proxy_count(clone, proxy.name) == 1,
            "Cloning the native proxy alongside the warehouse duplicated the clone's supply")
        assert(#scheduler.chunk_keys(key) == #scheduler.chunk_keys(warehouse.unit_number),
            "Cloning omitted warehouse chunks")
        clone.destroy {raise_destroy = true}
        assert(not clone_proxy.valid and proxy.valid, "Removing the clone touched the wrong power proxy")
    end)

    test("A revived warehouse is registered and script mining removes every chunk", function()
        local surface = game.surfaces.nauvis
        local position = assert(surface.find_non_colliding_position("preservation-warehouse", {12, 0}, 32, 1))
        local ghost = assert(surface.create_entity {
            name = "entity-ghost", inner_name = "preservation-warehouse",
            position = position, force = game.forces.player,
        })
        fixtures.register_fixture(ghost)
        local _, revived = ghost.revive {raise_revive = true}
        local warehouse = fixtures.register_fixture(assert(revived, "Could not revive warehouse"))
        local uid = warehouse.unit_number
        local keys = scheduler.chunk_keys(uid)
        local inventory = warehouse.get_inventory(defines.inventory.chest)
        local first = assert(scheduler.entry_for(keys[1]), "Revival failed to track the warehouse")
        local tail = assert(scheduler.entry_for(keys[#keys]), "Revival lost the tail chunk")
        assert(#keys > 1 and tail.to == #inventory and tail.proxy == first.proxy)
        assert(fixtures.probe_for(uid))
        local proxy = fixtures.register_fixture(first.proxy)
        local stack = fixtures.add_spoilable_at(inventory, #inventory)
        proxy.energy = fixtures.WAREHOUSE_POWER_CAPACITY
        executor.process_entry(tail, game.tick)
        assert(tail.slot_state[#inventory] and stack.valid_for_read)
        local buffer = game.create_inventory(20)
        local mined = warehouse.mine {inventory = buffer, raise_destroyed = true}
        local count = buffer.get_item_count(fixtures.SPOILABLE_ITEM)
        buffer.destroy()
        assert(mined and count == 1, "Mining did not transfer the tail item")
        assert(not proxy.valid and not fixtures.probe_for(uid), "Mining left a proxy or probe behind")
        for _, key in ipairs(keys) do
            assert(not scheduler.entry_for(key), "Mining left a warehouse chunk behind")
        end
    end)

    test("Fast replacement establishes a fresh observation for transferred contents", function()
        local force = research_force(2)
        local old = fixtures.create_entity("refrigerated-steel-chest", force)
        local surface, pos = old.surface, old.position
        local old_uid = old.unit_number
        local stack = fixtures.add_spoilable_at(old.get_inventory(defines.inventory.chest), 1)
        local deadline = stack.spoil_tick
        executor.process_entry(scheduler.entry_for(old_uid), game.tick)
        after_ticks(6, function()
            -- Replace through the ordinary counterpart rather than through
            -- removed MK prototypes. Preserve the native fast-replacement path.
            local ordinary = fixtures.register_fixture(assert(surface.create_entity {
                name = "steel-chest", position = pos,
                force = force, fast_replace = true, raise_built = true,
            }))
            assert(not old.valid and not scheduler.entry_for(ordinary.unit_number),
                "Ordinary replacement did not retire the refrigerated entity")
            local chest = fixtures.register_fixture(assert(surface.create_entity {
                name = "refrigerated-steel-chest", position = pos,
                force = force, fast_replace = true, raise_built = true,
            }))
            assert(not ordinary.valid, "Cold-chain replacement did not replace the ordinary chest")
            assert(not old.valid and chest.unit_number ~= old_uid, "The fixture did not fast replace the chest")
            local replacement = chest.get_inventory(defines.inventory.chest)[1]
            assert(replacement.valid_for_read and replacement.spoil_tick == deadline,
                "Fast replacement discarded or changed the test stack")
            local tracked = assert(scheduler.entry_for(chest.unit_number), "Upgrade was not tracked")
            executor.process_entry(tracked, game.tick)
            assert(replacement.spoil_tick == deadline, "Upgrade recovered time before observation")
            after_ticks(2 * config.PERIOD_MIN, function()
                assert(not fixtures.probe_for(old_uid) and #scheduler.chunk_keys(old_uid) == 0,
                    "Retired upgrade slots or probe were not swept")
                assert(replacement.spoil_tick > deadline, "Preservation did not resume after the upgrade")
            end)
        end)
    end)

    test("A force merge keeps the live warehouse and its power proxy together", function()
        local warehouse, proxy = fixtures.create_warehouse()
        local source = game.create_force("cold-chain-lifecycle-source")
        local destination = game.create_force("cold-chain-lifecycle-destination")
        warehouse.force, proxy.force = source, source
        local source_index = source.index
        -- Model the per-force grant that historical configuration migration records.
        storage.legacy_recipe_access[source_index] = {["preservation-long-inserter"] = true}
        source.technologies["preservation-fast-inserter"].researched = true
        assert(source.recipes["preservation-long-inserter"].enabled, "The source grant was not applied")
        local entry = scheduler.entry_for(warehouse.unit_number)
        local stack = fixtures.add_spoilable_at(warehouse.get_inventory(defines.inventory.chest), 1)
        proxy.energy = fixtures.WAREHOUSE_POWER_CAPACITY
        local energy = proxy.energy
        executor.process_entry(entry, game.tick)
        local deadline = stack.spoil_tick
        game.merge_forces(source, destination)
        after_ticks(1, function()
            assert(warehouse.force == destination and proxy.force == destination,
                "The force merge split the warehouse from its proxy")
            assert(not storage.legacy_recipe_access[source_index]
                and not destination.recipes["preservation-long-inserter"].enabled,
                "Merging a force retained its retired grant or passed it to the destination")
            assert(entry.proxy == proxy and proxy.energy > 0.9 * energy and proxy_count(warehouse, proxy.name) == 1,
                "The force merge replaced or reset the original proxy")
        end)
        after_ticks(config.PERIOD_MIN + 2, function()
            assert(stack.spoil_tick > deadline, "The merged warehouse lost preservation")
            storage.lifecycle_merge_test = {
                uid = warehouse.unit_number, proxy_uid = proxy.unit_number, force = destination.index,
                deadline = stack.spoil_tick,
            }
        end)
    end).after_reload_mods(function()
        local saved = assert(storage.lifecycle_merge_test, "The merged warehouse fixture was not saved")
        local entry = assert(scheduler.entry_for(saved.uid), "Reload lost the scheduler entry")
        local warehouse, proxy = entry.entity, entry.proxy
        local force = assert(game.forces[saved.force])
        assert(warehouse.valid and warehouse.unit_number == saved.uid and warehouse.force == force
            and proxy.valid and proxy.unit_number == saved.proxy_uid and proxy.force == force
            and proxy_count(warehouse, proxy.name) == 1,
            "Reload lost the merged warehouse or its tracked power proxy")
        local stack = warehouse.get_inventory(defines.inventory.chest)[1]
        assert(stack.spoil_tick >= saved.deadline, "Reload lost the merged warehouse's spoil deadline")
        after_ticks(config.PERIOD_MIN + 2, function()
            assert(stack.spoil_tick > saved.deadline, "Preservation did not resume after the reload")
            warehouse.destroy {raise_destroy = true}
            assert(not proxy.valid, "Removing the reloaded warehouse left its proxy")
            game.merge_forces(force, game.forces.player)
            storage.lifecycle_merge_test = nil
        end)
    end)

    test("Freezer removal and replacement discard the old proxy and cold history", function()
        local freezer = fixtures.create_entity("freezing-warehouse")
        local surface, position, force = freezer.surface, freezer.position, freezer.force
        local uid = freezer.unit_number
        local proxy = assert(surface.find_entity(config.COLD_PROXY_NAME, position))
        local keys = scheduler.chunk_keys(uid)
        local first = assert(scheduler.entry_for(keys[1]))
        local state = assert(first.cold_state)
        assert(#keys > 1, "The freezer lifecycle test requires multiple chunks")
        proxy.energy = proxy.electric_buffer_size / 2

        after_ticks(5, function()
            assert(state.total > 0, "The original freezer did not accumulate thermal history")
            freezer.destroy {raise_destroy = true}
            assert(not proxy.valid, "Removing the freezer left its power proxy behind")
            assert(not storage.warehouse_index[uid], "Removing the freezer left its power index entry")
            for _, key in ipairs(keys) do
                assert(not scheduler.entry_for(key), "Removing the freezer left a scheduler chunk")
            end
            assert(#surface.find_entities_filtered {
                name = config.COLD_PROXY_NAME, position = position,
            } == 0, "Removing the freezer left a cold proxy at its position")

            local replacement = fixtures.register_fixture(assert(surface.create_entity {
                name = "freezing-warehouse", position = position,
                force = force, raise_built = true,
            }))
            local replacement_uid = replacement.unit_number
            local replacement_proxy = assert(surface.find_entity(
                config.COLD_PROXY_NAME, position))
            local replacement_keys = scheduler.chunk_keys(replacement_uid)
            local replacement_first = assert(scheduler.entry_for(replacement_keys[1]))
            local replacement_state = assert(replacement_first.cold_state)
            assert(replacement_uid ~= uid and replacement_state ~= state,
                "The replacement inherited the removed freezer's identity or thermal state")
            assert(replacement_proxy.energy == 0 and replacement_state.level == 0
                and replacement_state.total == 0 and replacement_state.tick == game.tick,
                "The replacement did not start with a fresh, warm thermal baseline")
            assert(#replacement_keys == #keys, "The replacement did not rebuild every inventory chunk")
            for _, key in ipairs(replacement_keys) do
                local entry = assert(scheduler.entry_for(key))
                assert(entry.cold_state == replacement_state and entry.cold_seen == 0,
                    "Replacement chunks did not share a fresh thermal state and independent baseline")
            end
            assert(#surface.find_entities_filtered {
                name = config.COLD_PROXY_NAME, position = position,
            } == 1, "The replacement did not own exactly one cold proxy")

            local inventory = replacement.get_inventory(defines.inventory.chest)
            local stack = fixtures.add_spoilable_at(inventory, #inventory)
            local tail = assert(scheduler.entry_for(replacement_keys[#replacement_keys]))
            executor.process_entry(tail, game.tick)
            local deadline = stack.spoil_tick
            after_ticks(2 * config.PERIOD_MIN + 2, function()
                assert(replacement_state.total == 0 and stack.spoil_tick == deadline,
                    "A warm replacement inherited preservation from the removed freezer")
                replacement.destroy {raise_destroy = true}
                assert(not replacement_proxy.valid
                    and #scheduler.chunk_keys(replacement_uid) == 0,
                    "Removing the replacement left its proxy or scheduler chunks")
            end)
        end)
    end)

    test("Count-only skip schedules a visit by the drift limit", function()
        config.skip_unchanged = true
        local fridge = fixtures.create_entity("refrigerater")
        local inventory = fridge.get_inventory(defines.inventory.chest)
        local stack = fixtures.add_spoilable_at(inventory, 1)
        local entry = scheduler.entry_for(fridge.unit_number)
        stack.spoil_tick = game.tick + (config.PERIOD_MIN + 5) * config.SKIP_DRIFT
        executor.process_entry(entry, game.tick)
        local baseline = entry.last
        local limit = baseline + math.ceil((entry.deadline - baseline) / config.SKIP_DRIFT)
        assert(entry.due == baseline + config.PERIOD_MIN)
        after_ticks(config.PERIOD_MIN + 1, function()
            assert(entry.last == baseline, "The first visit should still be a count-only skip")
            assert(entry.due == limit, "A count-only skip scheduled the next visit after the drift limit")
            assert(stack.set_stack {name = "jellynut", count = 1})
            stack.spoil_tick = game.tick + 10000
            local deadline = stack.spoil_tick
            after_ticks(limit - game.tick + 1, function()
                assert(entry.last == limit and entry.slot_state[1].name == "jellynut",
                    "The scheduler failed to observe the replacement at the drift limit")
                assert(stack.spoil_tick == deadline, "The replacement inherited unobserved recovery")
            end)
        end)
    end)

    test("A quality-only replacement needs a new baseline", function()
        local fridge = fixtures.create_entity("refrigerater")
        local inventory = fridge.get_inventory(defines.inventory.chest)
        local stack = fixtures.add_spoilable_at(inventory, 1)
        local entry = scheduler.entry_for(fridge.unit_number)
        local inserter = fixtures.create_entity("preservation-fast-inserter")
        inserter.disabled_by_script = true
        local held = inserter.held_stack
        assert(held.set_stack {name = fixtures.SPOILABLE_ITEM, count = 1})
        local deadline = stack.spoil_tick
        held.spoil_tick = deadline
        local hand = scheduler.entry_for(inserter.unit_number)
        for _, target in ipairs({entry, hand}) do executor.process_entry(target, game.tick) end
        after_ticks(6, function()
            for _, item in ipairs({stack, held}) do
                assert(item.set_stack {name = fixtures.SPOILABLE_ITEM, count = 1, quality = "legendary"})
                item.spoil_tick = deadline
                assert(item.quality.name == "legendary" and item.spoil_tick == deadline)
            end
            for _, target in ipairs({entry, hand}) do executor.process_entry(target, game.tick) end
            assert(stack.spoil_tick == deadline and held.spoil_tick == deadline,
                "A quality-only replacement inherited the previous item's preservation")
            after_ticks(6, function()
                for _, target in ipairs({entry, hand}) do executor.process_entry(target, game.tick) end
                assert(stack.spoil_tick > deadline and held.spoil_tick > deadline,
                    "The replacement did not earn preservation after observation")
            end)
        end)
    end)
end
