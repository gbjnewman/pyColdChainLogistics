-- Stationary refrigeration: native electrical accounting and facility ownership.
local Thermal = require("shared.thermal")
local Scheduler = require("runtime.scheduler")
local Preservation = require("runtime.preservation")
local M = {}

-- The freezer supports direct registration. Automatic placement and
-- discovery wait for powered pod storage in Block E.
local container_lifecycle = {
    ["cc-refrigerated-shed"] = true,
    ["cc-refrigerated-storehouse"] = true,
    ["cc-refrigerated-steel-chest"] = true,
    ["cc-freezer-steel-chest"] = false
}

local decay = script.active_mods.pyalternativeenergy and settings.startup["py-enable-decay"]
local diode = defines.entity_status_diode

local function display_status(state)
    if not container_lifecycle[state.entity.name] then return end
    local mode = state.operating_status or "pending"
    local label = {"cc-status." .. mode, string.format("%.1f", state.temperature)}
    local color = diode.yellow
    if mode == "cooling" or mode == "maintenance" then color = diode.green end
    if mode == "no-power" then color = diode.red end
    if decay and not decay.value then
        label = {"cc-status.decay-disabled", label}
        if color == diode.green then color = diode.yellow end
    end
    state.entity.custom_status = {diode = color, label = label}
end

-- Report the completed interval. The new input limit describes the next one.
local function operating_status(before, temperature, target, received, full_joules)
    if received == 0 then return "no-power" end
    if temperature <= target then return "maintenance" end
    if temperature > before then return "warming" end
    if temperature == before then return "holding" end
    if received < full_joules * (1 - 1e-9) then return "limited-cooling" end
    return "cooling"
end

-- SPEC.md defines five linked two-level technologies, not ten single levels.
function M.research_level(force)
    local level = 0
    for first = 1, 9, 2 do
        local technology = force.technologies["cc-thermal-efficiency-" .. first]
        if not technology then break end
        if technology.researched then
            level = first + 1
        else
            level = math.max(level, math.min(first, technology.level - 1))
            break
        end
    end
    return level
end

local function set_thermal_interval(state, research_level)
    local target = Thermal.parameters(state.entity.name, research_level)
    -- Fallback between ordinary visits when no perishable timers exist.
    state.thermal_interval_ticks = Thermal.cooling_ticks(Thermal.warm_temperature, target)
    return target
end

local function reconcile_interface(state)
    local entity = state.entity
    local interface = state.interface

    if interface.electric_interface_mode ~= defines.electric_interface_mode.secondary_input then
        interface.electric_interface_mode = defines.electric_interface_mode.secondary_input
    end
    if interface.force ~= entity.force then
        interface.force = entity.force
    end

    local position = entity.position
    local interface_position = interface.position
    if interface.surface_index ~= entity.surface_index
        or interface_position.x ~= position.x
        or interface_position.y ~= position.y then
        assert(interface.teleport(position, entity.surface),
            "Could not align refrigeration power interface for facility " .. entity.unit_number)
    end
end

-- Only called once the next due tick is known. A due tick equal to the
-- current tick means earliest possible service is the following tick.
function M.configure_next(state, tick, research_level)
    assert(state.last_accounted_tick == tick, "Configure only at the accounting tick")
    local interface = state.interface
    local target, cooling_watts = Thermal.parameters(state.entity.name, research_level)
    local joules_per_tick = Thermal.request_watts(state.temperature, target, cooling_watts) / 60
    local planned_ticks = math.max(1, assert(state.next_due_tick, "Missing thermal deadline") - tick)
    local window_ticks = planned_ticks + 1

    interface.electric_buffer_size = joules_per_tick * window_ticks
    interface.input_flow_limit = joules_per_tick
    state.research_level = research_level
    state.window_ticks = window_ticks
end

-- Consume actual delivered joules from the completed interval exactly once.
-- The scheduler selects the next deadline after preservation, not here.
function M.account(state, tick)
    local elapsed = tick - state.last_accounted_tick
    assert(elapsed >= 0, "Thermal accounting tick moved backwards")
    if elapsed == 0 then return 0, false, 0 end

    local previous_target, previous_watts = Thermal.parameters(state.entity.name, state.research_level)
    local interface = state.interface
    local received = interface.energy
    local overdue = elapsed > state.window_ticks
    local before = state.temperature
    local temperature, preservation_credit = Thermal.advance_temperature_and_preservation(
        before, previous_target, previous_watts, received, elapsed)

    interface.energy = 0
    state.temperature = temperature
    state.last_accounted_tick = tick
    local mode = operating_status(before, temperature, previous_target, received, previous_watts * elapsed / 60)
    if mode ~= state.operating_status or temperature ~= before then
        state.operating_status = mode
        display_status(state)
    end
    return received, overdue, preservation_credit
end

function M.init()
    storage.thermal_facilities = storage.thermal_facilities or {}
    storage.thermal_destroyed_objects = {}

    -- Configuration changes rebuild prototype caches and heap membership, not
    -- saved thermal state, destruction registrations or unaccounted energy.
    for id, state in pairs(storage.thermal_facilities) do
        if not state.entity or not state.entity.valid then
            if state.interface and state.interface.valid then state.interface.destroy() end
            storage.thermal_facilities[id] = nil
        else
            state.destruction_registration_number = state.destruction_registration_number
                or script.register_on_object_destroyed(state.entity)
            storage.thermal_destroyed_objects[state.destruction_registration_number] = id
            if state.interface and state.interface.valid then
                reconcile_interface(state)
            end
            set_thermal_interval(state, M.research_level(state.entity.force))
            display_status(state)
        end
    end

    Scheduler.init()

    -- One filtered search per surface at init/configuration change. Never pass
    -- an absent Py prototype or an empty name filter to the engine.
    local names = {}
    for name, active in pairs(container_lifecycle) do
        if active and prototypes.entity[name] then names[#names + 1] = name end
    end
    if #names == 0 then return end
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered{name = names}) do
            if not M.get(entity.unit_number) then M.register(entity, game.tick) end
        end
    end
end

function M.get(unit_number)
    return storage.thermal_facilities[unit_number]
end

-- Register the existing thermal record before assigning its first deadline.
-- The first inventory scan is budgeted by the scheduler, not done here.
function M.register(entity, tick)
    assert(entity and entity.valid and entity.unit_number, "Invalid thermal facility")
    assert(container_lifecycle[entity.name] ~= nil, "Unsupported thermal facility: " .. entity.name)

    local id = entity.unit_number
    local existing = M.get(id)
    if existing then
        assert(existing.entity == entity and existing.interface.valid,
            "Invalid existing thermal facility: " .. id)
        return existing
    end

    local research_level = M.research_level(entity.force)
    local interface = entity.surface.create_entity({
        name = "cc-refrigeration-power",
        position = entity.position,
        force = entity.force,
        raise_built = false
    })
    assert(interface and interface.valid, "Could not create refrigeration power interface")

    local state = {
        entity = entity,
        interface = interface,
        temperature = Thermal.warm_temperature,
        last_accounted_tick = tick
    }
    storage.thermal_facilities[id] = state

    storage.thermal_destroyed_objects = storage.thermal_destroyed_objects or {}

    local ok, err = pcall(function()
        state.destruction_registration_number = script.register_on_object_destroyed(entity)
        storage.thermal_destroyed_objects[state.destruction_registration_number] = id
        interface.destructible = false
        interface.electric_interface_mode = defines.electric_interface_mode.secondary_input
        interface.energy = 0
        set_thermal_interval(state, research_level)
        Scheduler.register(id, tick)
        M.configure_next(state, tick, research_level)
        display_status(state)
    end)
    if not ok then
        M.remove(id)
        error(err, 0)
    end

    return state
end

function M.on_entity_built(entity, tick)
    if entity and entity.valid and container_lifecycle[entity.name] then
        return M.register(entity, tick)
    end
end

-- Object-destruction registration covers mining, death and script destruction
-- without competing with the pod module's existing build-event handler.
function M.on_object_destroyed(event)
    local registrations = storage.thermal_destroyed_objects
    local unit_number = registrations and registrations[event.registration_number]
    if unit_number then
        M.remove(unit_number)
    end
end

-- Script teleports can move the hidden EEI immediately. Other position or force
-- changes are reconciled at the facility's next scheduled visit.
function M.on_script_raised_teleported(event)
    local entity = event.entity
    if not entity or not entity.valid then return end

    local state = M.get(entity.unit_number)
    if not state then return end
    assert(state.interface and state.interface.valid,
        "Missing refrigeration power interface for facility " .. entity.unit_number)
    reconcile_interface(state)
end

-- Remove from the heap before deleting the single shared registry record.
function M.remove(unit_number)
    local state = M.get(unit_number)
    if not state then return false end
    local registration_number = state.destruction_registration_number
    if registration_number and storage.thermal_destroyed_objects then
        storage.thermal_destroyed_objects[registration_number] = nil
    end

    Scheduler.remove(unit_number)
    if state.interface and state.interface.valid then state.interface.destroy() end
    storage.thermal_facilities[unit_number] = nil
    return true
end

-- Every visit accounts for one electrical interval. Only a scan consumes
-- the credit accumulated since the previous inventory pass.
function M.visit(unit_number, state, tick, spoil_ticks_by_item, scan)
    local entity = state.entity
    if not entity.valid then
        M.remove(unit_number)
        return false
    end
    assert(state.interface and state.interface.valid,
        "Missing refrigeration power interface for facility " .. unit_number)

    local _, overdue, credit = M.account(state, tick)
    if overdue and not state.collection_overdue then
        log("[Py Cold Chain] Facility " .. unit_number
            .. " exceeded its electrical collection window; buffer may have saturated")
    end
    state.collection_overdue = overdue

    local earliest
    if scan then
        credit = credit + (state.pending_preservation or 0)
        local inventory = assert(entity.get_inventory(defines.inventory.chest),
            "Missing stationary container inventory")
        earliest, state.slot_observations, state.preservation_remainder = Preservation.apply(
            inventory, credit, tick, spoil_ticks_by_item, state.slot_observations, state.preservation_remainder)
        state.pending_preservation = nil
    elseif spoil_ticks_by_item then
        state.pending_preservation = (state.pending_preservation or 0) + credit
    else
        state.pending_preservation = nil
        state.slot_observations = nil
        state.preservation_remainder = nil
    end
    reconcile_interface(state)
    -- The previous interval is settled. Use one level for the new deadline and draw.
    state.research_level = M.research_level(entity.force)
    local target = set_thermal_interval(state, state.research_level)
    return earliest, Thermal.cooling_ticks(state.temperature, target)
end

function M.after_visit(unit_number, state, tick)
    M.configure_next(state, tick, state.research_level)
end

function M.on_tick(event)
    Scheduler.run(event.tick, M.visit, M.after_visit)
end

return M
