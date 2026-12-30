-- Factorio's --instrument-mod loads this file in each mod's Lua state.
-- Inspect the installed ZIP without including a diagnostic API in the mod.
if script.mod_name == "pyColdChainLogistics" then
    remote.add_interface("cc-shed-test", {
        get = function(id)
            local state = storage.thermal_facilities[id]
            local scheduler = storage.facility_scheduler
            local heap = scheduler.heap
            if not state then
                for _, scheduled in ipairs(heap) do
                    assert(scheduled ~= id, "Removed shed is still scheduled")
                end
                return nil
            end
            assert(heap[state.heap_index] == id, "Missing shed scheduler entry")
            return {
                scan_cost = state.scan_cost,
                max_scan_slots = scheduler.max_scan_slots,
                slots_per_tick = scheduler.slots_per_tick,
                has_timers = scheduler.spoil_ticks_by_item ~= nil,
                heap_size = #heap,
                collection_overdue = state.collection_overdue,
                temperature = state.temperature,
                preservation_remainder = state.preservation_remainder,
                last_accounted_tick = state.last_accounted_tick,
                last_scan_tick = state.last_scan_tick,
                pending_preservation = state.pending_preservation,
                pending_ordinary_tick = state.pending_ordinary_tick,
                next_due_tick = state.next_due_tick,
                interface = state.interface
            }
        end
    })
end
