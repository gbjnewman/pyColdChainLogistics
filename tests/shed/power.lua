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
    return state
end

local function check_container(p, t)
    if t == 1 then
        local state = rig.state(p.entity)
        assert(state.interface == p.interface and state.last_accounted_tick == p.deadline
            and state.last_scan_tick == p.deadline,
            "First visit or interface lost during reload")
    elseif t == 1500 then
        check_draw(p.entity, p.watts)
        local partial = check_draw(p.partial, p.watts / 2)
        p.partial_tick = partial.last_scan_tick - storage.start
        p.partial_drop = 28 - partial.temperature
    elseif t == 2000 then
        local partial = rig.state(p.partial)
        local status = p.partial.custom_status
        assert(status.label[1] == "cc-status.limited-cooling" and status.diode == defines.entity_status_diode.yellow,
            "Expected reduced cooling on " .. p.role)
        local elapsed = partial.last_scan_tick - storage.start
        near("half-power cooling", partial.temperature, 28 - elapsed / 360, 0.05)
        -- Integrate the measured temperature drops over the first two scans.
        -- Between 28°C and 5°C the prevented fraction is 0.8 * drop / 23.
        assert(p.partial_tick > 0 and elapsed > p.partial_tick)
        local expected = 0.8 / 46 * (p.partial_tick * p.partial_drop
            + (elapsed - p.partial_tick) * (p.partial_drop + 28 - partial.temperature))
        local cargo = p.partial.get_inventory(defines.inventory.chest)[p.cargo_slot]
        local saved = cargo.spoil_tick - p.ordinary[p.cargo_slot].spoil_tick
        assert(partial.preservation_remainder >= 0 and partial.preservation_remainder < 1)
        near("half-power credit", saved + partial.preservation_remainder, expected, 1e-6)
        log(string.format("[CC-SHED] %s half-power credit=%d remainder=%.9f expected=%.9f",
            p.role, saved, partial.preservation_remainder, expected))

        -- Insert a new stack between the last scan and the cooling check.
        local state = rig.state(p.entity)
        p.scan, p.cooling = state.last_scan_tick, state.next_due_tick
        p.above_target = state.temperature - 5
        p.remainder = state.preservation_remainder
        p.expiry = p.cold[p.cargo_slot].spoil_tick
        assert(p.cold[4].set_stack{name = "agar", count = 1})
        p.arrival_expiry = p.cold[4].spoil_tick
    elseif game.tick == p.cooling then
        local state = rig.state(p.entity)
        assert(state.last_accounted_tick == game.tick and state.temperature == 5)
        assert(state.last_scan_tick == p.scan and state.preservation_remainder == p.remainder
            and p.cold[p.cargo_slot].spoil_tick == p.expiry, "Cooling check applied cargo credit")
        -- Full power cools at 1/120 degree per tick, then holds at 5 degrees.
        local elapsed = game.tick - p.scan
        local moving = math.min(elapsed, p.above_target * 120)
        p.pending = 0.8 * (elapsed - moving * p.above_target / 46)
        near("credit held until scan", state.pending_preservation, p.pending, 1e-6)
    elseif t == 3700 then
        local state = rig.state(p.entity)
        near("operating temperature", state.temperature, 5, 0.001)
        assert(state.last_scan_tick > p.cooling and not state.pending_preservation)
        local saved = p.cold[p.cargo_slot].spoil_tick - p.expiry
        near("combined cooling and maintenance credit", saved + state.preservation_remainder - p.remainder,
            p.pending + 0.8 * (state.last_scan_tick - p.cooling), 1e-6)
        assert(p.cold[4].spoil_tick == p.arrival_expiry, "Cooling check counted as a cargo observation")
        p.cold[4].clear()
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
        p.visit = state.last_scan_tick
    elseif t == 5000 then
        check_draw(p.entity, p.watts / 4)
    elseif t == 5500 then
        local state = rig.state(p.entity)
        local cargo = p.cold[p.cargo_slot]
        local duration = cargo.prototype.get_spoil_ticks(cargo.quality)
        local normal_age = (p.ordinary[p.cargo_slot].spoil_percent - p.ordinary_start) * duration
        local cold_age = (cargo.spoil_percent - p.cold_start) * duration
        local interval = state.last_scan_tick - p.visit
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
        local status = p.entity.custom_status
        assert(status.label[1] == "cc-status.no-power" and status.diode == defines.entity_status_diode.red,
            "Missing outage on " .. p.role)
        p.source.power_production = 1000000 / 60
    elseif t == 12500 then
        check_draw(p.entity, p.watts / 4)
        assert(p.entity.custom_status.label[1] == "cc-status.maintenance")
    elseif t >= 12650 and not p.before then
        local state = rig.state(p.entity)
        near("recovery", state.temperature, 5, 0.001)
        -- Insert just before discovery with enough time for a measurable
        -- interval between first sighting and the expiry-driven follow-up.
        if state.next_due_tick - game.tick > 180 then return end
        local slot = p.cold[3]
        slot.set_stack{name = "petri-dish-bacteria", count = 1}
        p.discovery = state.next_due_tick - state.last_scan_tick
        slot.spoil_tick = state.next_due_tick + 120
        p.before = slot.spoil_tick
    elseif p.before and not p.expired then
        local slot = p.cold[3]
        if slot.valid_for_read and slot.name == "petri-dish" then
            assert(p.short_visits and p.short_visits > 0, "Expected consecutive visits before spoilage")
            p.expired = true
            log(string.format("[CC-SHED] PASS %s expiry tick=%d, short visits=%d", p.role, t, p.short_visits))
            return
        end
        assert(slot.valid_for_read and slot.name == "petri-dish-bacteria", "Unexpected spoilage result")
        assert(t < 24950, "Refrigerated bacteria failed to spoil")
        local state = rig.state(p.entity)
        if state.last_scan_tick ~= game.tick or slot.spoil_tick <= game.tick then return end
        assert(state.next_due_tick == slot.spoil_tick - 1, "Lost the native expiry deadline")
        local remainder = state.preservation_remainder
        assert(remainder >= 0 and remainder < 1)
        if not p.first_seen then
            assert(slot.spoil_tick == p.before, "New arrival received past credit")
            p.first_seen, p.first_remainder = game.tick, remainder
            p.last_visit, p.short_visits = game.tick, 0
            return
        end
        local interval = game.tick - p.first_seen
        local saved = slot.spoil_tick - p.before
        near("cumulative near-expiry credit", saved + remainder - p.first_remainder, interval * 0.8, 1e-6)
        if p.last_visit == p.first_seen then
            assert(interval > 0 and interval < p.discovery, "Expected a shorter deadline-driven visit")
            log(string.format("[CC-SHED] PASS %s power credit=%d remainder=%.9f", p.role, saved, remainder))
        end
        if game.tick == p.last_visit + 1 then p.short_visits = p.short_visits + 1 end
        p.last_visit = game.tick
    end
end

function M.tick(t)
    for _, p in ipairs(storage.power) do check_container(p, t) end
end

return M
