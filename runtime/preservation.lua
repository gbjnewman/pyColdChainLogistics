-- Keep the last native observation of each eligible slot, never the item itself.
local M = {}

-- Return the earliest live expiry (even on first sight) and the observations
-- for the next visit. An empty inventory needs no persistent table.
function M.apply(inventory, preservation_credit, current_tick, spoil_ticks_by_item, observations)
    if not inventory or not inventory.valid then return nil end

    assert(type(preservation_credit) == "number" and preservation_credit >= 0,
        "Preservation credit must be a non-negative number")
    assert(type(current_tick) == "number" and current_tick >= 0,
        "Current simulation tick must be a non-negative number")

    local size = #inventory
    if observations and observations.capacity ~= size then observations = nil end
    local earliest
    for i = 1, size do
        local stack = inventory[i]
        local expiry = stack.valid_for_read and stack.spoil_tick or 0
        local name = expiry > current_tick and stack.name
        local durations = name and spoil_ticks_by_item[name]
        local quality = durations and stack.quality.name
        local duration = quality and durations[quality]
        local count = duration and stack.count
        -- Store expiry, name, quality and count together in one flat table.
        -- A separate persistent Lua table per occupied slot is costly in large saves.
        local start = (i - 1) * 4 + 1
        local previous_expiry = observations and observations[start]
        -- A withdrawal can leave the same goods behind. An addition,
        -- merge or changed expiry cannot establish continued storage.
        if duration and preservation_credit > 0 and previous_expiry == expiry
            and observations[start + 1] == name and observations[start + 2] == quality
            and count <= observations[start + 3] then
            local current = stack.spoil_percent
            local preserved = math.max(0, current - preservation_credit / duration)
            if preserved < current then
                stack.spoil_percent = preserved
                expiry = stack.spoil_tick
            end
        end

        if duration and expiry > current_tick then
            if not observations then observations = {capacity = size} end
            observations[start] = expiry
            observations[start + 1] = name
            observations[start + 2] = quality
            observations[start + 3] = count
            if not earliest or expiry < earliest then earliest = expiry end
        elseif previous_expiry then
            for field = start, start + 3 do observations[field] = nil end
        end
    end

    if earliest then return earliest, observations end
    return nil, nil
end

return M
