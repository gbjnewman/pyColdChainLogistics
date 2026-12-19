-- Force-scoped preservation capabilities. Existing MK equipment temporarily
-- retains its original rate as a floor until the canonical-ID migration.
-- Only research/lifecycle events read technologies; visits read cached rates.
local scheduler = require("script.scheduler")
local research = {}

function research.record(force, tick, rate)
    storage.force_thermal_history = storage.force_thermal_history or {}
    local histories = storage.force_thermal_history
    local index = force.index
    local history = histories[index]
    if not history then
        history = {{tick = tick, rate = rate}}
        histories[index] = history
        return
    end
    if history[#history].rate == rate then return end

    -- Retain the snapshot preceding the oldest pending visit on this force.
    -- Walk the existing queue only when a capability actually changes.
    local earliest = tick
    for _, entry in pairs(storage.queue or {}) do
        if entry.shared_thermal and entry.force_index == index then
            earliest = math.min(earliest, entry.last or tick)
            entry.count = nil
            scheduler.expedite(entry, tick)
        end
    end
    local keep = 1
    for i = 2, #history do
        if history[i].tick > earliest then break end
        keep = i
    end
    if keep > 1 then
        local trimmed = {}
        for i = keep, #history do trimmed[#trimmed + 1] = history[i] end
        history = trimmed
        histories[index] = history
    end
    if history[#history].tick == tick then
        history[#history].rate = rate
    else
        history[#history + 1] = {tick = tick, rate = rate}
    end
end

function research.forget(index)
    if storage.force_thermal_history then storage.force_thermal_history[index] = nil end
end

local function history_for(entry)
    local histories = storage.force_thermal_history
    return histories and histories[entry.force_index]
end

function research.rate(entry)
    local history = history_for(entry)
    return math.max(entry.fixed_rate, history and history[#history].rate or 1)
end

-- Split at research boundaries, not at visit boundaries. The temporary
-- prototype floor also covers time preceding the first known research sample.
function research.recovery(entry, from_tick, to_tick, at_rate)
    local history = history_for(entry)
    local rate, cursor, recover = entry.fixed_rate, from_tick, 0
    for _, change in ipairs(history or {}) do
        if change.tick <= cursor then
            rate = math.max(entry.fixed_rate, change.rate)
        elseif change.tick < to_tick then
            recover = recover + at_rate(cursor, change.tick, rate)
            cursor = change.tick
            rate = math.max(entry.fixed_rate, change.rate)
        else
            break
        end
    end
    return recover + at_rate(cursor, to_tick, rate)
end

-- Factorio does not provide a general entity-force-change event. Observe
-- ownership during the existing visit. If ownership changed at an unknown
-- time, discard that interval rather than credit it to the wrong force.
function research.observe(entry, tick)
    local entity = entry.entity
    if not (entity and entity.valid) then return end
    local index = entity.force.index
    if entry.force_index ~= index then
        entry.force_index = index
        entry.last = tick
        entry.count = nil
        entry.slot_state_ready = false
        entry.stack_state_ready = false
        entry.line_state = nil
    end
end

return research
