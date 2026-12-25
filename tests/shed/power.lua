local rig = require("rig")
local M = {}

local function near(label, actual, expected, tolerance)
    assert(math.abs(actual - expected) <= tolerance,
        string.format("%s expected %.8f +/- %.8f, got %.8f", label, expected, tolerance, actual))
end

local function inventory(surface, force, name, x, y, quality)
    local entity = assert(surface.create_entity{
        name = name, position = {x, y}, force = force, quality = quality, raise_built = true
    }, name)
    local inv = entity.get_inventory(defines.inventory.chest)
    assert(inv.supports_bar() and inv.supports_filters(), "Missing native inventory controls on " .. name)
    -- Put cargo at the far end to catch a Storehouse scan limited to Shed size.
    inv.set_bar(#inv)
    assert(inv.set_filter(#inv - 1, "agar"))
    inv[#inv - 1].set_stack{name = "agar", count = 1}
    inv[2].set_stack{name = "redhot-coke", count = 1}
    return entity, inv
end

local function setup(surface, force, role, watts, x, limited_x, y, quality)
    local source = rig.grid(surface, force, x, y, 1000000)
    rig.grid(surface, force, limited_x, y, watts / 2)
    local name = "cc-refrigerated-" .. role
    local entity, cold = inventory(surface, force, name, x + 4, y, quality)
    local partial = inventory(surface, force, name, limited_x + 4, y, quality)
    local basic, ordinary = inventory(surface, force, "py-" .. role .. "-basic", x + 10, y, quality)
    assert(not remote.call("cc-shed-test", "get", basic.unit_number), "Ordinary container registered")
    assert(#cold == #ordinary, "Inventory size differs from " .. basic.name)
    local state = rig.state(entity)
    return {
        source = source, entity = entity, cold = cold, ordinary = ordinary, partial = partial,
        interface = state.interface, deadline = state.next_due_tick, role = role, watts = watts,
        cargo_slot = #ordinary - 1
    }
end

function M.init(surface, force)
    storage.power = {
        setup(surface, force, "shed", 200000, 0, -50, 0, "normal"),
        setup(surface, force, "storehouse", 400000, 32, 65, -40,
            script.active_mods.quality and "legendary" or "normal")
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
    log(string.format("[CC-SHED] %s tick=%d collected=%.3f J over %d ticks, %.2f W, %.5f C",
        entity.name, game.tick, state.interface.energy, elapsed, draw, state.temperature))
    -- Allow for the electric network step falling on either side of on_tick.
    near("delivered watts", draw, watts, math.max(1, watts * 3 / elapsed))
end

local function check_container(p, t)
    if t == 1 then
        local state = rig.state(p.entity)
        assert(state.interface == p.interface and state.last_accounted_tick == p.deadline,
            "First visit or interface lost during reload")
    elseif t == 1500 then
        check_draw(p.entity, p.watts)
        check_draw(p.partial, p.watts / 2)
    elseif t == 2000 then
        local partial = rig.state(p.partial)
        near("half-power cooling", partial.temperature, 28 - (partial.last_accounted_tick - storage.start) / 360, 0.05)
    elseif t == 3700 then
        local state = rig.state(p.entity)
        near("operating temperature", state.temperature, 5, 0.001)
        for _, inv in ipairs({p.cold, p.ordinary}) do
            local filter = inv.get_filter(p.cargo_slot)
            assert(filter and (filter == "agar" or filter.name == "agar"), "Lost slot filter")
            assert(inv.get_bar() == #inv and #inv == p.cargo_slot + 1, "Inventory or bar changed")
        end
        log(string.format("[CC-SHED] %s quality=%s native slots=%d bar=%d filter=agar",
            p.role, p.entity.quality.name, #p.cold, p.cold.get_bar()))
        p.cold_start = p.cold[p.cargo_slot].spoil_percent
        p.ordinary_start = p.ordinary[p.cargo_slot].spoil_percent
        assert(p.cold_start < p.ordinary_start, "No cooldown preservation on " .. p.role)
        p.visit = state.last_accounted_tick
    elseif t == 5000 then
        check_draw(p.entity, p.watts / 4)
    elseif t == 5500 then
        local state = rig.state(p.entity)
        local cargo = p.cold[p.cargo_slot]
        local duration = cargo.prototype.get_spoil_ticks(cargo.quality)
        local normal_age = (p.ordinary[p.cargo_slot].spoil_percent - p.ordinary_start) * duration
        local cold_age = (cargo.spoil_percent - p.cold_start) * duration
        local interval = state.last_accounted_tick - p.visit
        assert(interval > 0, "No maintenance visit")
        near("maintenance ageing credit", normal_age - cold_age, 0.8 * interval, 2)
        for _, inv in ipairs({p.cold, p.ordinary}) do
            assert(inv[2].valid_for_read and inv[2].name == "redhot-coke" and inv[2].spoil_tick > game.tick,
                "Expected a live excluded stack")
        end
        near("excluded timer", p.cold[2].spoil_tick, p.ordinary[2].spoil_tick, 0)
        log(string.format("[CC-SHED] %s maintenance %.3f ticks credit over %d ticks", p.role, normal_age - cold_age, interval))
        p.source.power_production = 0
        p.source.energy = 0
    elseif t == 8500 then
        check_draw(p.entity, 0)
    elseif t == 9100 then
        local state = rig.state(p.entity)
        assert(state.temperature > 10, p.role .. " did not warm during outage")
        p.source.power_production = 1000000 / 60
    elseif t == 12500 then
        check_draw(p.entity, p.watts / 4)
    elseif t == 12650 then
        local state = rig.state(p.entity)
        near("recovery", state.temperature, 5, 0.001)
        -- A stack due just after the next visit should get credit and cause
        -- the following visit to happen before the discovery deadline.
        local slot = p.cold[3]
        slot.set_stack{name = "petri-dish-bacteria", count = 1}
        p.discovery = state.next_due_tick - state.last_accounted_tick
        slot.spoil_tick = state.next_due_tick + 2
        p.before = slot.spoil_tick
    elseif game.tick == p.before then
        -- The extra cooling visit changes the phase after recovery. Sample
        -- at the original expiry and again at the new scheduler deadline.
        local slot = p.cold[3]
        assert(slot.valid_for_read and slot.name == "petri-dish-bacteria" and slot.spoil_tick > p.before,
            "Near-expiry stack did not survive the first visit")
        local state = rig.state(p.entity)
        p.visit = state.last_accounted_tick
        p.check_credit_tick = state.next_due_tick
        p.before_percent = slot.spoil_percent
        p.sample_tick = game.tick
    elseif game.tick == p.check_credit_tick then
        local slot = p.cold[3]
        local interval = rig.state(p.entity).last_accounted_tick - p.visit
        assert(interval > 0 and interval < p.discovery, "Expected a shorter deadline-driven visit")
        local ticks = slot.prototype.get_spoil_ticks(slot.quality)
        local actual = game.tick - p.sample_tick - (slot.spoil_percent - p.before_percent) * ticks
        log(string.format("[CC-SHED] native credit %.6f, requested %.6f ticks", actual, interval * 0.8))
        near("fractional credit readback", actual, interval * 0.8, 1)
        log("[CC-SHED] PASS " .. p.role .. " power")
    elseif p.check_credit_tick and game.tick > p.check_credit_tick and not p.expired then
        -- Follow the same stack through the final one-tick visits. Rounding
        -- must not turn refrigerated storage into permanent stasis.
        local slot = p.cold[3]
        if slot.valid_for_read and slot.name == "petri-dish" then
            p.expired = true
            log(string.format("[CC-SHED] PASS %s expiry tick=%d, short visits=%d", p.role, t, p.short_visits or 0))
        elseif slot.valid_for_read and slot.name == "petri-dish-bacteria" then
            local state = rig.state(p.entity)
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

function M.tick(t)
    for _, p in ipairs(storage.power) do check_container(p, t) end
end

return M
