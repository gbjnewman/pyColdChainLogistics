-- Apply one facility preservation credit to an existing native inventory.
-- No item movement, replacement, history or per-slot persistent state.
local Perishables = require("shared.perishables")
local M = {}

local function get_preserved_spoil_percent(current_spoil_percent, preservation_credit, spoil_ticks)
    return math.max(0, current_spoil_percent - preservation_credit / spoil_ticks)
end

-- Returns the number of stacks whose native spoil percentage was reduced.
-- The caller supplies the inventory and accounting tick; scheduling and
-- building/inventory selection deliberately remain outside this module.
function M.apply(inventory, preservation_credit, current_tick, active_mods)
    if not inventory or not inventory.valid then
        return 0
    end

    assert(type(preservation_credit) == "number" and preservation_credit >= 0,
        "Preservation credit must be a non-negative number")
    assert(type(current_tick) == "number" and current_tick >= 0,
        "Current simulation tick must be a non-negative number")

    if preservation_credit == 0 then
        return 0
    end

    active_mods = active_mods or script.active_mods or {}
    local preserved_stacks = 0

    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read then
            local current_spoil_tick = stack.spoil_tick

            -- Zero means non-perishable. An expired stack is left to Factorio.
            if current_spoil_tick > current_tick then
                local prototype = stack.prototype
                local quality = stack.quality

                if Perishables.is_eligible(prototype, active_mods, quality) then
                    local spoil_ticks = Perishables.get_spoil_ticks(prototype, quality)
                    local current_spoil_percent = stack.spoil_percent
                    local preserved_spoil_percent = get_preserved_spoil_percent(
                        current_spoil_percent,
                        preservation_credit,
                        spoil_ticks
                    )

                    -- Fractional spoil percentage avoids rounding small credits
                    -- up to a full tick on every short-interval visit. Zero is
                    -- the full-freshness ceiling.
                    if preserved_spoil_percent ~= current_spoil_percent then
                        stack.spoil_percent = preserved_spoil_percent
                        preserved_stacks = preserved_stacks + 1
                    end
                end
            end
        end
    end

    return preserved_stacks
end

return M
