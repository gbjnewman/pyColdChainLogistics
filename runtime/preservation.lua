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
    -- Each change starts a run at its original slot offset. A number starts
    -- live cargo, false starts a gap and nil continues the preceding run.
    -- Flat S7 records used nil for empty slots. Read those once into a
    -- fresh table so we can release the old array's allocated capacity.
    local previous = observations
    local grouped = previous and previous.grouped
    if not grouped then observations = nil end
    local old_expiry, old_name, old_quality, old_count
    local last_expiry, last_name, last_quality, last_count = false
    local earliest
    for i = 1, size do
        local stack = inventory[i]
        local expiry = stack.valid_for_read and stack.spoil_tick or 0
        local name = expiry > current_tick and stack.name
        local durations = name and spoil_ticks_by_item[name]
        local quality = durations and stack.quality.name
        local duration = quality and durations[quality]
        local count = duration and stack.count
        -- Read the previous run before reusing its space. Its other slots
        -- must still be compared with the old values if this stack changes.
        local start = (i - 1) * 4 + 1
        local marker = previous and previous[start]
        if marker ~= nil then
            old_expiry, old_name = marker, previous[start + 1]
            old_quality, old_count = previous[start + 2], previous[start + 3]
        elseif not grouped then
            old_expiry = nil
        end
        -- A withdrawal can leave the same goods behind. An addition,
        -- merge or changed expiry cannot establish continued storage.
        if duration and preservation_credit > 0 and old_expiry == expiry
            and old_name == name and old_quality == quality and count <= old_count then
            local current = stack.spoil_percent
            local preserved = math.max(0, current - preservation_credit / duration)
            if preserved < current then
                stack.spoil_percent = preserved
                expiry = stack.spoil_tick
            end
        end

        if duration and expiry > current_tick then
            if not earliest or expiry < earliest then earliest = expiry end
        else
            expiry, name, quality, count = false, nil, nil, nil
        end

        if expiry ~= last_expiry or name ~= last_name or quality ~= last_quality or count ~= last_count then
            if not observations then observations = {capacity = size, grouped = true} end
            observations[start], observations[start + 1] = expiry, name
            observations[start + 2], observations[start + 3] = quality, count
            last_expiry, last_name, last_quality, last_count = expiry, name, quality, count
        elseif grouped and marker ~= nil then
            for field = start, start + 3 do observations[field] = nil end
        end
    end

    if earliest then return earliest, observations end
    return nil, nil
end

return M
