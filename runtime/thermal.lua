-- Native electrical accounting for stationary refrigeration.
-- D2.4 owns facility registration and the lifetime of its hidden EEI.
-- D4 supplies the collection window and calls account; no events here.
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

-- Consume the previous interval's actual delivered joules and configure
-- the next interval. Return received joules and whether the visit exceeded
-- the configured collection window. No credit for power the EEI did not
-- actually receive, even if a delayed visit left the buffer full.
function M.account(state, tick, research_level, window_ticks)
    assert(window_ticks > 0, "Thermal collection window must be positive")
    local elapsed = tick - state.last_accounted_tick
    assert(elapsed >= 0, "Thermal accounting tick moved backwards")
    if elapsed == 0 then
        return 0, false
    end

    local name = state.entity.name
    local previous_target, previous_watts = Thermal.parameters(name, state.research_level)
    local next_target, next_watts = Thermal.parameters(name, research_level)
    local overdue = elapsed > state.window_ticks
    local interface = state.interface
    local received = interface.energy

    -- One read and one deduction. The buffer is empty before each new
    -- interval, so it cannot carry an artificial reserve between visits.
    local temperature = Thermal.advance_temperature(
        state.temperature, previous_target, previous_watts, received, elapsed)
    interface.energy = 0
    state.temperature = temperature
    configure(state, next_target, next_watts, research_level, tick, window_ticks)

    return received, overdue
end

return M
