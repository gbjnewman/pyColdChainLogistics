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
    assert(state.interface.electric_interface_mode == defines.electric_interface_mode.secondary_input
        and state.interface.output_flow_limit == 0 and state.interface.is_connected_to_electric_network(),
        "Expected a connected secondary consumer with no output")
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
        assert(interval > 0, "No maintenance visit")
        near("maintenance ageing credit", normal_age - cold_age, 0.8 * interval, 2)
        for _, inv in ipairs({p.cold, p.ordinary}) do
            assert(inv[2].valid_for_read and inv[2].name == "redhot-coke" and inv[2].spoil_tick > game.tick,
                "Expected a live excluded stack")
        end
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
        -- A stack due just after the next visit should get credit and cause
        -- the following visit to happen before the discovery deadline.
        local slot = p.cold[3]
        slot.set_stack{name = "petri-dish-bacteria", count = 1}
        p.discovery = state.next_due_tick - state.last_accounted_tick
        slot.spoil_tick = state.next_due_tick + 2
        p.before = slot.spoil_tick
    elseif t == 15000 then
        local slot = p.cold[3]
        assert(slot.valid_for_read and slot.name == "petri-dish-bacteria" and slot.spoil_tick > p.before,
            "Near-expiry stack did not survive the first visit")
        p.visit = rig.state(p.shed).last_accounted_tick
        p.before_percent = slot.spoil_percent
        p.sample_tick = game.tick
    elseif t == 15950 then
        local slot = p.cold[3]
        local interval = rig.state(p.shed).last_accounted_tick - p.visit
        assert(interval > 0 and interval < p.discovery, "Expected a shorter deadline-driven visit")
        local ticks = slot.prototype.get_spoil_ticks(slot.quality)
        local actual = game.tick - p.sample_tick - (slot.spoil_percent - p.before_percent) * ticks
        log(string.format("[CC-SHED] native credit %.6f, requested %.6f ticks", actual, interval * 0.8))
        near("fractional credit readback", actual, interval * 0.8, 1)
        log("[CC-SHED] PASS power")
    elseif t > 15950 and not p.expired then
        -- Follow the same stack through the final one-tick visits. Rounding
        -- must not turn refrigerated storage into permanent stasis.
        local slot = p.cold[3]
        if slot.valid_for_read and slot.name == "petri-dish" then
            p.expired = true
            log(string.format("[CC-SHED] PASS expiry tick=%d, short visits=%d", t, p.short_visits or 0))
        elseif slot.valid_for_read and slot.name == "petri-dish-bacteria" then
            local state = rig.state(p.shed)
            if state.last_accounted_tick == game.tick and p.last_visit == game.tick - 1 then
                p.short_visits = (p.short_visits or 0) + 1
            end
            p.last_visit = state.last_accounted_tick
            if t == 24950 then
                error(string.format("Bacteria still live after %d one-tick visits, %d ticks remaining",
                    p.short_visits or 0, slot.spoil_tick - game.tick))
            end
        else
            error("Expected petri-dish-bacteria to spoil into petri-dish")
        end
    end
end

return M
