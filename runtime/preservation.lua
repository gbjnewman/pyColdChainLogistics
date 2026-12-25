-- Apply one facility preservation credit to an existing native inventory.
-- No item movement, replacement, history or per-slot persistent state.
local M = {}

local function get_preserved_spoil_percent(current_spoil_percent, preservation_credit, spoil_ticks)
    return math.max(0, current_spoil_percent - preservation_credit / spoil_ticks)
end

-- Return the earliest future eligible native spoil_tick, or nil if none remain.
-- The caller supplies the inventory and accounting tick; scheduling and
-- building/inventory selection deliberately remain outside this module.
function M.apply(inventory, preservation_credit, current_tick, spoil_ticks_by_item)
    if not inventory or not inventory.valid then return nil end

    assert(type(preservation_credit) == "number" and preservation_credit >= 0,
        "Preservation credit must be a non-negative number")
    assert(type(current_tick) == "number" and current_tick >= 0,
        "Current simulation tick must be a non-negative number")

    local earliest_spoil_tick

    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read then
            local current_spoil_tick = stack.spoil_tick

            -- Zero means non-perishable. An expired stack is left to Factorio.
            if current_spoil_tick > current_tick then
                local durations = spoil_ticks_by_item[stack.name]
                local spoil_ticks = durations and durations[stack.quality.name]
                if spoil_ticks then
                    if preservation_credit > 0 then
                        local current = stack.spoil_percent
                        local preserved = get_preserved_spoil_percent(current, preservation_credit, spoil_ticks)
                        if preserved < current then
                            stack.spoil_percent = preserved
                            current_spoil_tick = stack.spoil_tick
                        end
                    end
                    if current_spoil_tick > current_tick
                        and (not earliest_spoil_tick or current_spoil_tick < earliest_spoil_tick) then
                        earliest_spoil_tick = current_spoil_tick
                    end
                end
            end
        end
    end

    return earliest_spoil_tick
end

return M
