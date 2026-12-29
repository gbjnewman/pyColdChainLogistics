-- Keep the last native observation of each eligible slot, never the item itself.
local M = {}

-- Build consecutive ranges without overwriting unread ranges when a stack
-- changes. Only the used prefix is copied to storage. This scratch space is
-- shared across visits and never holds a stack or an inventory.
local ranges = {}

-- Return the earliest live expiry, observations and the facility's fractional
-- credit for the next scan. An empty inventory needs no persistent table.
function M.apply(inventory, preservation_credit, current_tick, spoil_ticks_by_item, observations, remainder)
    if not inventory or not inventory.valid then return nil end

    assert(type(preservation_credit) == "number" and preservation_credit >= 0,
        "Preservation credit must be a non-negative number")
    assert(type(current_tick) == "number" and current_tick >= 0,
        "Current simulation tick must be a non-negative number")

    -- Divide the credit once for the entire scan. Unused whole ticks expire
    -- here, even if no resident can receive them or a stack reaches its cap.
    local credit = preservation_credit + (remainder or 0)
    local whole = math.floor(credit)
    remainder = credit - whole
    local size = #inventory
    if observations and observations.capacity ~= size then observations = nil end
    -- Each range stores first slot, last slot, expiry, item, quality and count.
    -- Flat S7 saves instead have four fields at the original slot offset.
    local grouped = observations and observations.ranges
    local read, used = 1, 0
    local earliest, last_slot
    local last_expiry, last_name, last_quality, last_count
    for i = 1, size do
        local stack = inventory[i]
        local expiry = stack.valid_for_read and stack.spoil_tick or 0
        local name = expiry > current_tick and stack.name
        local durations = name and spoil_ticks_by_item[name]
        local quality = durations and stack.quality.name
        local duration = quality and durations[quality]
        local count = duration and stack.count
        local previous
        if grouped then
            if observations[read] and i > observations[read + 1] then read = read + 6 end
            if observations[read] and i >= observations[read] then previous = read + 2 end
        elseif observations then
            previous = (i - 1) * 4 + 1
        end
        -- A withdrawal can leave the same goods behind. An addition,
        -- merge or changed expiry cannot establish continued storage.
        if duration and whole > 0 and previous and observations[previous] == expiry
            and observations[previous + 1] == name and observations[previous + 2] == quality
            and count <= observations[previous + 3] then
            local target = math.min(expiry + whole, current_tick + duration)
            if target > expiry then
                stack.spoil_tick = target
                expiry = stack.spoil_tick
            end
        end

        if duration and expiry > current_tick then
            if not earliest or expiry < earliest then earliest = expiry end
            if last_slot ~= i - 1 or expiry ~= last_expiry or name ~= last_name
                or quality ~= last_quality or count ~= last_count then
                ranges[used + 1] = i
                ranges[used + 3], ranges[used + 4] = expiry, name
                ranges[used + 5], ranges[used + 6] = quality, count
                used = used + 6
                last_expiry, last_name, last_quality, last_count = expiry, name, quality, count
            end
            last_slot, ranges[used - 4] = i, i
        end
    end

    if not earliest then return nil, nil, remainder end
    if not grouped then observations = {capacity = size, ranges = true} end
    for field = 1, used do observations[field] = ranges[field] end
    for field = used + 1, #observations do observations[field] = nil end
    return earliest, observations, remainder
end

return M
