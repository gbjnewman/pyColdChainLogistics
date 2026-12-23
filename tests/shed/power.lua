local rig = require("rig")
local M = {}

local function near(label, actual, expected, tolerance)
    assert(math.abs(actual - expected) <= tolerance,
        string.format("%s expected %.8f +/- %.8f, got %.8f", label, expected, tolerance, actual))
end

local function inventory(surface, force, name, x)
    local entity = rig.place(surface, force, name, x, 0)
    local inv = entity.get_inventory(defines.inventory.chest)
    inv[1].set_stack{name = "agar", count = 1}
    inv[2].set_stack{name = "redhot-coke", count = 1}
    return entity, inv
end

function M.init(surface, force)
    local source = rig.grid(surface, force, 0, 0, 1000000)
    rig.grid(surface, force, -50, 0, 100000)
    local shed, cold = inventory(surface, force, "cc-refrigerated-shed", 4)
    local partial = inventory(surface, force, "cc-refrigerated-shed", -46)
    local _, ordinary = inventory(surface, force, "py-shed-basic", 10)
    storage.power = {
        source = source, shed = shed, cold = cold, ordinary = ordinary, partial = partial,
        interface = rig.state(shed).interface, deadline = rig.state(shed).next_due_tick
    }
end

local function check_draw(entity, watts)
    local state = rig.state(entity)
    local elapsed = game.tick - state.last_accounted_tick
    assert(elapsed > 0, "Expected a partially filled collection window")
    local draw = state.interface.energy * 60 / elapsed
    log(string.format("[CC-SHED] tick=%d collected=%.3f J over %d ticks, %.2f W, %.5f C",
        game.tick, state.interface.energy, elapsed, draw, state.temperature))
    -- Allow for the electric network step falling on either side of on_tick.
    near("delivered watts", draw, watts, math.max(1, watts * 3 / elapsed))
end

function M.tick(t)
    local p = storage.power
    if t == 1 then
        local state = rig.state(p.shed)
        assert(state.interface == p.interface and state.last_accounted_tick == p.deadline,
            "First visit or interface lost during reload")
    elseif t == 1500 then
        check_draw(p.shed, 200000)
        check_draw(p.partial, 100000)
    elseif t == 2000 then
        local partial = rig.state(p.partial)
        near("half-power cooling", partial.temperature, 28 - (partial.last_accounted_tick - storage.start) / 360, 0.05)
    elseif t == 3700 then
        local state = rig.state(p.shed)
        near("operating temperature", state.temperature, 5, 0.001)
        assert(p.cold[1].spoil_percent < p.ordinary[1].spoil_percent, "No cooldown preservation")
        p.cold_start = p.cold[1].spoil_percent
        p.ordinary_start = p.ordinary[1].spoil_percent
        p.visit = state.last_accounted_tick
    elseif t == 5000 then
        check_draw(p.shed, 50000)
    elseif t == 5500 then
        local state = rig.state(p.shed)
        local duration = p.cold[1].prototype.get_spoil_ticks(p.cold[1].quality)
        local normal_age = (p.ordinary[1].spoil_percent - p.ordinary_start) * duration
        local cold_age = (p.cold[1].spoil_percent - p.cold_start) * duration
        local interval = state.last_accounted_tick - p.visit
        near("maintenance ageing credit", normal_age - cold_age, 0.8 * interval, 2)
        near("excluded timer", p.cold[2].spoil_tick, p.ordinary[2].spoil_tick, 0)
        log(string.format("[CC-SHED] maintenance %.3f ticks credit over %d ticks", normal_age - cold_age, interval))
        p.source.power_production = 0
        p.source.energy = 0
    elseif t == 8500 then
        check_draw(p.shed, 0)
    elseif t == 9100 then
        local state = rig.state(p.shed)
        assert(state.temperature > 10, "Shed did not warm during outage")
        p.source.power_production = 1000000 / 60
    elseif t == 12500 then
        check_draw(p.shed, 50000)
    elseif t == 12650 then
        local state = rig.state(p.shed)
        near("recovery", state.temperature, 5, 0.001)
        -- Drive the next scan to a near-expiry deadline, then exercise the
        -- fractional credit path again over a much shorter interval.
        local slot = p.cold[3]
        slot.set_stack{name = "petri-dish-bacteria", count = 1}
        slot.spoil_tick = state.next_due_tick + 2
        p.before = slot.spoil_tick
    elseif t == 15950 then
        local slot = p.cold[3]
        assert(slot.valid_for_read and slot.name == "petri-dish-bacteria" and slot.spoil_tick > p.before,
            "Near-expiry stack did not survive short visits")
        assert(rig.state(p.shed).last_accounted_tick > p.before, "Expected a shorter deadline-driven visit")
        log("[CC-SHED] PASS power")
    end
end

return M
