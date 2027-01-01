-- Compare the packaged refrigerator with an ordinary Steel Chest of the same quality.
local rig = require("rig")
local M = {}
local name = "cc-refrigerated-steel-chest"
local space_age = script.active_mods["space-age"] ~= nil
local watts = 100000

function M.init(surface, force)
    -- A precharged, isolated source makes the energy spent on each phase measurable.
    local source = rig.grid(surface, force, 0, 0, watts)
    source.power_production = 0
    source.electric_buffer_size = watts * 200
    source.energy = source.electric_buffer_size
    local function chest(prototype, x)
        local entity = assert(surface.create_entity{
            name = prototype, force = force, position = {x, 0}, raise_built = true,
            quality = space_age and "legendary" or "normal"
        })
        local inv = entity.get_inventory(defines.inventory.chest)
        inv.set_bar(#inv)
        if inv.supports_filters() then assert(inv.set_filter(#inv - 1, "raw-fish")) end
        assert(inv[#inv - 1].set_stack{name = "raw-fish", count = 1})
        return entity, inv
    end
    local entity, cold = chest(name, 4)
    local basic, ordinary = chest("steel-chest", -4)
    local freezer = rig.place(surface, force, "cc-freezer-steel-chest", 0, 4)
    assert(not remote.call("cc-shed-test", "get", basic.unit_number))
    assert(not remote.call("cc-shed-test", "get", freezer.unit_number))
    assert(#cold == #ordinary and cold.supports_filters() == ordinary.supports_filters())
    local state = rig.state(entity)
    assert(state.next_due_tick == game.tick + 1 and state.heap_size == 1)
    assert(entity.custom_status.label[1] == "cc-status.pending")
    assert(not basic.custom_status and not freezer.custom_status)
    storage.power = {{
        entity = entity, role = "steel chest", id = entity.unit_number, interface = state.interface,
        deadline = state.next_due_tick, cold = cold, ordinary = ordinary, source = source,
        initial = source.energy, slot = #cold - 1
    }}
end

local function check_inventory(p, state)
    for _, inv in ipairs({p.cold, p.ordinary}) do
        assert(inv.get_bar() == #inv and #inv == p.slot + 1)
        if inv.supports_filters() then
            local filter = inv.get_filter(p.slot)
            assert(filter and (filter == "raw-fish" or filter.name == "raw-fish"))
        end
    end
    if space_age then
        assert(p.ordinary[p.slot].spoil_tick == p.initial_expiry, "Ordinary fish expiry changed")
        local saved = p.cold[p.slot].spoil_tick - p.ordinary[p.slot].spoil_tick
        assert(state.last_scan_tick > p.deadline and saved > 0, "No refrigeration benefit")
        log("[CC-SHED] PASS chest freshness saved=" .. saved)
    else
        assert(not state.last_scan_tick and not state.pending_preservation)
        assert(state.last_accounted_tick > p.deadline)
        log("[CC-SHED] PASS thermal only")
    end
end

function M.tick(t)
    local p = storage.power[1]
    if t == 1 then
        local state = rig.state(p.entity)
        assert(state.interface == p.interface and state.last_accounted_tick == p.deadline)
        assert(state.has_timers == space_age and (state.last_scan_tick ~= nil) == space_age)
        if space_age then
            p.initial_expiry = p.ordinary[p.slot].spoil_tick
            assert(p.initial_expiry > game.tick and p.cold[p.slot].spoil_tick == p.initial_expiry)
        end
        assert(math.abs(p.interface.input_flow_limit * 60 - watts) < 1)
        assert(p.entity.surface.count_entities_filtered{
            name = "cc-refrigeration-power", position = p.entity.position, radius = 1
        } == 1)
    -- Full cooling takes 2,760 ticks. By tick 4,000 the pinned Space Age
    -- map has also reached its first ordinary scan after cooling.
    elseif t == 2760 or t == 4000 then
        local state = rig.state(p.entity)
        assert(state.temperature == 5 and math.abs(p.interface.input_flow_limit * 60 - watts / 4) < 1)
        local spent = p.initial - p.source.energy
        local expected = watts * (2760 + (t - 2760) / 4) / 60
        assert(math.abs(spent - expected) < 1, "Incorrect chest energy draw at tick " .. t)
        if t == 4000 then
            log("[CC-SHED] PASS chest power joules=" .. spent)
            check_inventory(p, state)
            p.source.energy = 0
        end
    -- Allow one complete collection window on each side of the outage.
    elseif t == 7700 then
        local state = rig.state(p.entity)
        assert(state.temperature > 5 and math.abs(p.interface.input_flow_limit * 60 - watts) < 1)
        -- The last Space Age interval still includes power delivered before
        -- the cut. The base map has since settled a fully unpowered window.
        local mode = space_age and "cc-status.warming" or "cc-status.no-power"
        assert(p.entity.custom_status.label[1] == mode, serpent.line(p.entity.custom_status))
        log("[CC-SHED] chest outage temperature=" .. state.temperature)
        p.source.energy = p.initial
    elseif t == 11400 then
        local state = rig.state(p.entity)
        assert(state.temperature == 5 and math.abs(p.interface.input_flow_limit * 60 - watts / 4) < 1)
        assert(p.entity.custom_status.label[1] == "cc-status.maintenance")
        log("[CC-SHED] PASS chest recovery")
        p.cold.clear()
        local drops = game.create_inventory(1)
        assert(p.entity.mine{inventory = drops, raise_destroyed = true})
        assert(drops[1].name == name and drops[1].count == 1)
        drops.destroy()
    elseif t == 11403 then
        assert(not p.entity.valid and not p.interface.valid)
        assert(not remote.call("cc-shed-test", "get", p.id))
        log("[CC-SHED] PASS chest removal")
    end
end

return M
