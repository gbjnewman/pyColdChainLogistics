-- Apply one facility preservation credit to an existing native inventory.
-- No item movement, replacement, history or per-slot persistent state.
local Perishables = require("shared.perishables")
local M = {}

local function rounded_credit_ticks(preservation_credit)
    assert(type(preservation_credit) == "number" and preservation_credit >= 0,
        "Preservation credit must be a non-negative number")
    return math.floor(preservation_credit + 0.5)
end

-- Returns the number of stacks whose native spoil deadline was extended.
-- The caller supplies the inventory and accounting tick; scheduling and
-- building/inventory selection deliberately remain outside this module.
function M.apply(inventory, preservation_credit, current_tick, active_mods)
    if not inventory or not inventory.valid then
        return 0
    end

    assert(type(current_tick) == "number" and current_tick >= 0,
        "Current simulation tick must be a non-negative number")

    local credit_ticks = rounded_credit_ticks(preservation_credit)
    if credit_ticks == 0 then
        return 0
    end

    active_mods = active_mods or script.active_mods or {}
    local extended_stacks = 0

    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read then
            local current_spoil_tick = stack.spoil_tick

            -- Zero means non-perishable. An expired stack is left to Factorio;
            -- assigning a past spoil_tick can trigger an immediate spoil.
            if current_spoil_tick > current_tick then
                local prototype = stack.prototype
                local quality = stack.quality

                if Perishables.is_eligible(prototype, active_mods, quality) then
                    local spoil_ticks = Perishables.get_spoil_ticks(prototype, quality)
                    local full_freshness_deadline = current_tick + spoil_ticks

                    -- Never reduce an existing deadline or extend beyond the
                    -- deadline of a newly produced stack of this quality.
                    if current_spoil_tick < full_freshness_deadline then
                        local extended_spoil_tick = math.min(
                            current_spoil_tick + credit_ticks,
                            full_freshness_deadline
                        )

                        if extended_spoil_tick > current_spoil_tick then
                            stack.spoil_tick = extended_spoil_tick
                            extended_stacks = extended_stacks + 1
                        end
                    end
                end
            end
        end
    end

    return extended_stacks
end

return M
