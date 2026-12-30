-- A precharged source on an isolated network supplies one building. Its
-- energy loss includes the final tick of each window, even after the visit
-- has emptied the building's own electrical buffer.
local rig = require("rig")
local M = {}
local arrival = 2760
local hold_start = arrival - 6

local function setup(surface, force, role, watts, x, y)
    local source = rig.grid(surface, force, x, y, watts)
    source.power_production = 0
    source.electric_buffer_size = watts * 200
    source.energy = source.electric_buffer_size
    local entity = rig.place(surface, force, "cc-refrigerated-" .. role, x + 4, y)
    return {source = source, initial = source.energy, entity = entity, role = role, watts = watts}
end

function M.init(surface, force)
    storage.steady = {
        setup(surface, force, "shed", 200000, -55, -40),
        setup(surface, force, "storehouse", 400000, -25, -40)
    }
    storage.hold = setup(surface, force, "shed", 200000, 32, 0)
end

local function check_energy(p, full_ticks, maintenance_ticks)
    local actual = p.initial - p.source.energy
    local expected = p.watts * (full_ticks + maintenance_ticks / 4) / 60
    assert(math.abs(actual - expected) < 1, string.format(
        "%s tick %d expected %.3f J, received %.3f J", p.role, game.tick, expected, actual))
    return actual
end

local function before_check(p, state)
    assert(state.next_due_tick == storage.start + arrival and state.temperature > 5)
    p.scan = state.last_scan_tick
    p.ordinary = assert(state.pending_ordinary_tick)
    assert(p.ordinary > state.next_due_tick)
end

local function after_check(p, state)
    assert(state.last_accounted_tick == game.tick and state.last_scan_tick == p.scan,
        "Cooling check changed the inventory scan time")
    assert(state.next_due_tick == p.ordinary and not state.pending_ordinary_tick,
        "Cooling check changed the ordinary deadline")
end

local function check_steady(p, t)
    local state = rig.state(p.entity)
    local watts = state.interface.input_flow_limit * 60
    if t == arrival - 1 then
        before_check(p, state)
        assert(math.abs(watts - p.watts) < 1)
    elseif t == arrival then
        after_check(p, state)
        assert(state.temperature == 5)
        assert(math.abs(watts - p.watts / 4) < 1)
        log(string.format("[CC-SHED] %s reached 5 C tick=%d cooling=%.3f J maintenance=%.0f W",
            p.role, t, check_energy(p, t, 0), watts))
    else
        -- 8,400 ticks cover at least three full maintenance windows even
        -- with no eligible prototypes. Check the cumulative draw as well.
        assert(state.temperature == 5 and math.abs(watts - p.watts / 4) < 1)
        assert(state.last_accounted_tick > storage.start + arrival)
        log(string.format("[CC-SHED] PASS %s transition tick=%d total=%.3f J",
            p.role, t, check_energy(p, arrival, t - arrival)))
    end
end

function M.tick(t)
    if t == arrival - 1 or t == arrival or t == arrival + 8400 then
        for _, p in ipairs(storage.steady) do check_steady(p, t) end
    end

    local p = storage.hold
    if t == hold_start then
        before_check(p, rig.state(p.entity))
        p.source.output_flow_limit = p.watts / 4 / 60
        p.visits = 0
    elseif t >= arrival and t <= arrival + 300 then
        local state = rig.state(p.entity)
        if state.last_accounted_tick == game.tick then p.visits = p.visits + 1 end
        if t == arrival then after_check(p, state) end
        if t == arrival + 300 then
            -- With decay off the original thermal deadline is tick 2761,
            -- so one new ordinary interval and its extra check can also fit.
            assert(p.visits <= (state.has_timers and 1 or 3), "Repeated cooling retries on a holding grid")
            assert(math.abs(state.temperature - 5.05) < 0.001)
            assert(math.abs(state.interface.input_flow_limit * 60 - p.watts) < 1)
            check_energy(p, hold_start, t - hold_start)
            log(string.format("[CC-SHED] PASS hold temperature=%.5f visits=%d", state.temperature, p.visits))
        end
    end
end

return M
