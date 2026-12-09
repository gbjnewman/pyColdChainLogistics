local fixtures = require("tests.support.preservation-fixtures")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local SPOILABLE_ITEM = fixtures.SPOILABLE_ITEM
local add_spoilable = fixtures.add_spoilable
local create_entity = fixtures.create_entity
local probe_for = fixtures.probe_for

return function()
    test("a refrigerator slows spoilage after its first inventory baseline", function()
        local fridge = create_entity("refrigerater")
        local stack = add_spoilable(fridge.get_inventory(defines.inventory.chest))

        after_ticks(22, function()
            local baseline = stack.spoil_tick
            after_ticks(22, function()
                assert(stack.valid_for_read, "The test item unexpectedly spoiled")
                assert(stack.spoil_tick > baseline,
                    "A refrigerator did not extend the item's spoil tick")
            end)
        end)
    end)

    test("an item inserted into an empty slot is not preserved before it is observed", function()
        local fridge = create_entity("refrigerater")

        -- Let the empty inventory be visited and let its count probe establish
        -- a zero-item baseline before inserting the test item.
        after_ticks(35, function()
            local stack = add_spoilable(
                fridge.get_inventory(defines.inventory.chest))
            local inserted_spoil_tick = stack.spoil_tick

            after_ticks(7, function()
                assert(stack.spoil_tick == inserted_spoil_tick,
                    "A newly observed item received retroactive preservation")

                after_ticks(22, function()
                    assert(stack.spoil_tick > inserted_spoil_tick,
                        "Preservation did not resume after the new item became the baseline")
                end)
            end)
        end)
    end)

    test("a count-changed stack becomes a new baseline before preservation resumes", function()
        local fridge = create_entity("refrigerater")

        -- Isolate the slot-signature path. The count probe has its own
        -- expedited-arrival behaviour, which is covered separately.
        executor.probe_remove(fridge.unit_number)

        local stack = add_spoilable(fridge.get_inventory(defines.inventory.chest))

        after_ticks(22, function()
            -- Changing the count models a merge without depending on the
            -- engine's rules for merging items with different freshness.
            stack.count = stack.count + 1
            local changed_spoil_tick = stack.spoil_tick

            after_ticks(22, function()
                assert(stack.spoil_tick == changed_spoil_tick,
                    "A count-changed stack received retroactive preservation")

                after_ticks(22, function()
                    assert(stack.spoil_tick > changed_spoil_tick,
                        "Preservation did not resume after the changed stack became the baseline")
                end)
            end)
        end)
    end)

    test("a same-count item replacement becomes a new baseline before preservation resumes", function()
        assert(prototypes.item.jellynut
            and prototypes.item.jellynut.get_spoil_ticks() > 0,
            "The replacement test requires the Space Age jellynut item")

        local fridge = create_entity("refrigerater")
        local inventory = fridge.get_inventory(defines.inventory.chest)
        local stack = add_spoilable(inventory)
        executor.probe_remove(fridge.unit_number)

        after_ticks(22, function()
            local entry = scheduler.entry_for(fridge.unit_number)
            assert(entry and entry.slot_state_ready,
                "The refrigerator did not establish its initial slot baseline")

            assert(stack.set_stack { name = "jellynut", count = 1 },
                "Could not replace the test stack with jellynut")
            stack.spoil_tick = game.tick + 10000
            local replacement_spoil_tick = stack.spoil_tick

            after_ticks(22, function()
                assert(stack.spoil_tick == replacement_spoil_tick,
                    "A replacement with a different item name received retroactive preservation")

                after_ticks(22, function()
                    assert(stack.spoil_tick > replacement_spoil_tick,
                        "Preservation did not resume after the replacement became the baseline")
                end)
            end)
        end)
    end)

    test("removing the last spoilable stack clears its slot baseline and deadline", function()
        local fridge = create_entity("refrigerater")
        local inventory = fridge.get_inventory(defines.inventory.chest)
        local stack = add_spoilable(inventory)
        executor.probe_remove(fridge.unit_number)

        local slot_index
        for i = 1, #inventory do
            if inventory[i].valid_for_read
                and inventory[i].name == SPOILABLE_ITEM then
                slot_index = i
                break
            end
        end
        assert(slot_index, "Could not find the inserted test stack")

        after_ticks(22, function()
            local entry = scheduler.entry_for(fridge.unit_number)
            assert(entry and entry.deadline,
                "The refrigerator did not record the test item's spoil deadline")

            stack.clear()

            after_ticks(22, function()
                assert(entry.deadline == nil,
                    "A removed item left a stale spoil deadline")
                assert(entry.slot_state[slot_index] == nil,
                    "A removed item left a stale slot baseline")
            end)
        end)
    end)

    test("a player fast-transfer event expedites the affected refrigerator", function()
        local fridge = create_entity("refrigerater")
        local entry = scheduler.entry_for(fridge.unit_number)

        after_ticks(35, function()
            assert(entry.slot_state_ready,
                "The refrigerator did not establish its empty-inventory baseline")

            local stack = add_spoilable(
                fridge.get_inventory(defines.inventory.chest))
            local inserted_spoil_tick = stack.spoil_tick
            local player = game.players[1]
            assert(player, "The Factorio Test save has no player")

            entry.count = 1
            scheduler.schedule_at(entry, game.tick, 100)
            script.raise_player_fast_transferred {
                player_index = player.index,
                entity = fridge,
                from_player = true,
                is_split = false,
            }

            assert(entry.due == game.tick,
                "The player fast-transfer event did not expedite the refrigerator")
            assert(entry.count == nil,
                "The player fast-transfer event did not invalidate the item-count baseline")

            after_ticks(1, function()
                assert(stack.spoil_tick == inserted_spoil_tick,
                    "The newly transferred item received retroactive preservation")

                after_ticks(22, function()
                    assert(stack.spoil_tick > inserted_spoil_tick,
                        "Preservation did not resume after the transferred item became the baseline")
                end)
            end)
        end)
    end)

    test("the inventory count probe expedites an unannounced insertion", function()
        local fridge = create_entity("refrigerater")
        local entry = scheduler.entry_for(fridge.unit_number)
        local probe_index, probe = probe_for(fridge.unit_number)
        assert(probe_index and probe,
            "The refrigerator did not receive an inventory count probe")

        -- This is the probe path used for inserter, robot and script deliveries.
        -- Insert directly so the test does not need to construct a logistic network.
        probe.baseline = 0
        entry.count = 1
        scheduler.schedule_at(entry, game.tick, 100)
        add_spoilable(fridge.get_inventory(defines.inventory.chest))

        storage.probe_cursor = probe_index
        storage.probe_acc = 1
        executor.run_probes(game.tick)

        assert(probe.baseline == 1,
            "The count probe did not update its baseline after the insertion")
        assert(entry.due == game.tick,
            "The count probe did not expedite the affected refrigerator")
        assert(entry.count == nil,
            "The count probe did not invalidate the item-count baseline")
    end)
end
