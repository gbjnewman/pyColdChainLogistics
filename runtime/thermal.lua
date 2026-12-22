-- Stationary refrigeration: native electrical accounting and facility ownership.
-- D4 supplies the collection window and schedules updates.
-- Facility-specific entity event wiring remains outside this module.
local Thermal = require("shared.thermal")
local M = {}

local function configure(state, target, cooling_watts, research_level, tick, window_ticks)
    local interface = state.interface
    local joules_per_tick = Thermal.request_watts(state.temperature, target, cooling_watts) / 60

    -- The EEI has no automatic energy consumption or production.
    -- Its buffer holds at most one collection window of requested energy.
    interface.electric_buffer_size = joules_per_tick * window_ticks
    interface.input_flow_limit = joules_per_tick

    state.research_level = research_level
    state.last_accounted_tick = tick
    state.window_ticks = window_ticks
end

-- Start exactly once on a newly registered facility. The caller supplies
-- valid parent (state.entity) and EEI (state.interface) references.
function M.start_accounting(state, tick, research_level, window_ticks)
    assert(state.last_accounted_tick == nil, "Thermal accounting already started")
    assert(window_ticks > 0, "Thermal collection window must be positive")
    local target, cooling_watts = Thermal.parameters(state.entity.name, research_level)

    state.temperature = state.temperature or Thermal.warm_temperature
    state.interface.energy = 0
    configure(state, target, cooling_watts, research_level, tick, window_ticks)
end

-- Consume the previous interval's actual delivered joules, calculate its
-- preservation credit, and configure the next interval. The third result is
-- fractional preservation ticks for the caller's immediate inventory pass.
-- No credit for power the EEI did not actually receive, even if a delayed
-- visit left the buffer full.
function M.account(state, tick, research_level, window_ticks)
    assert(window_ticks > 0, "Thermal collection window must be positive")
    local elapsed = tick - state.last_accounted_tick
    assert(elapsed >= 0, "Thermal accounting tick moved backwards")
    if elapsed == 0 then
        return 0, false, 0
    end

    local name = state.entity.name
    local previous_target, previous_watts = Thermal.parameters(name, state.research_level)
    local next_target, next_watts = Thermal.parameters(name, research_level)
    local overdue = elapsed > state.window_ticks
    local interface = state.interface
    local received = interface.energy

    -- One read and one deduction. The buffer is empty before each new
    -- interval, so it cannot carry an artificial reserve between visits.
    local temperature, preservation_credit = Thermal.advance_temperature_and_preservation(
        state.temperature, previous_target, previous_watts, received, elapsed)
    interface.energy = 0
    state.temperature = temperature
    configure(state, next_target, next_watts, research_level, tick, window_ticks)

    return received, overdue, preservation_credit
end

-- Initialise only missing state. Never reset temperatures, accounting
-- timestamps or collected energy on configuration changes or save/load.
function M.init()
    storage.thermal_facilities = storage.thermal_facilities or {}
end

function M.get(unit_number)
    return storage.thermal_facilities[unit_number]
end

-- Stationary facilities supported by the shared thermal/electrical lifecycle.
-- Build/removal event wiring and scheduling remain separate responsibilities.
local supported_facilities = {
    ["cc-refrigerated-shed"] = true,
    ["cc-refrigerated-storehouse"] = true,
    ["cc-refrigerated-steel-chest"] = true,
    ["cc-freezer-steel-chest"] = true
}

-- The caller supplies the current research level and collection window,
-- rather than coupling this registry to research prototypes or a scheduler.
function M.register(entity, tick, research_level, window_ticks)
    assert(entity and entity.valid and entity.unit_number, "Invalid thermal facility")
    assert(supported_facilities[entity.name], "Unsupported thermal facility: " .. entity.name)

    local id = entity.unit_number
    local existing = M.get(id)
    if existing then
        assert(existing.entity == entity and existing.interface.valid,
            "Invalid existing thermal facility: " .. id)
        return existing
    end

    -- Check accounting parameters before creating the native consumer.
    assert(window_ticks > 0, "Thermal collection window must be positive")
    Thermal.parameters(entity.name, research_level)

    local interface = entity.surface.create_entity({
        name = "cc-refrigeration-power",
        position = entity.position,
        force = entity.force,
        raise_built = false
    })
    assert(interface and interface.valid, "Could not create refrigeration power interface")

    local state = {entity = entity, interface = interface, temperature = Thermal.warm_temperature}

    -- If initialisation fails, do not leave an unregistered power consumer.
    local ok, err = pcall(function()
        interface.destructible = false
        M.start_accounting(state, tick, research_level, window_ticks)
    end)
    if not ok then
        if interface.valid then interface.destroy() end
        error(err, 0)
    end

    storage.thermal_facilities[id] = state
    return state
end

-- Use the saved unit number: the parent may already have been destroyed.
-- Idempotent removal also handles an already-invalid interface reference.
function M.remove(unit_number)
    local state = M.get(unit_number)
    if not state then return false end
    if state.interface.valid then state.interface.destroy() end
    storage.thermal_facilities[unit_number] = nil
    return true
end

-- Scheduler-facing update. Missing/removed parents return nil; callers
-- must discard their pending work. An unexpectedly missing interface on
-- a live parent is an error, not permission to reset its thermal state.
function M.update(unit_number, tick, research_level, window_ticks)
    local state = M.get(unit_number)
    if not state then return nil end
    if not state.entity.valid then
        M.remove(unit_number)
        return nil
    end
    assert(state.interface.valid, "Missing refrigeration power interface for facility " .. unit_number)
    return M.account(state, tick, research_level, window_ticks)
end

return M
