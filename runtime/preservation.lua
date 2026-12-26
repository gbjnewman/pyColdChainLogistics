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
    if observations and observations.size ~= size then observations = nil end
    local earliest
    for i = 1, size do
        local stack = inventory[i]
        local expiry = stack.valid_for_read and stack.spoil_tick or 0
        local name = expiry > current_tick and stack.name
        local durations = name and spoil_ticks_by_item[name]
        local quality = durations and stack.quality.name
        local duration = quality and durations[quality]
        local prior = observations and observations[i]

        local count = duration and stack.count
        -- A withdrawal can leave the same goods behind. An addition,
        -- merge or changed expiry cannot establish continued storage.
        if duration and preservation_credit > 0 and prior and prior.name == name
            and prior.quality == quality and prior.expiry == expiry and count <= prior.count then
            local current = stack.spoil_percent
            local preserved = math.max(0, current - preservation_credit / duration)
            if preserved < current then
                stack.spoil_percent = preserved
                expiry = stack.spoil_tick
            end
        end

        if duration and expiry > current_tick then
            if not observations then observations = {size = size} end
            local record = prior or {}
            record.name, record.quality, record.count, record.expiry = name, quality, count, expiry
            observations[i] = record
            if not earliest or expiry < earliest then earliest = expiry end
        elseif prior then
            observations[i] = nil
        end
    end

    if earliest then return earliest, observations end
    return nil, nil
end

return M
