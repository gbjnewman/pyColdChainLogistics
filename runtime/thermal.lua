-- Stationary refrigeration: native electrical accounting and facility ownership.
-- Building-specific event wiring remains in D5/D6/V4/E.
local Thermal = require("shared.thermal")
local Scheduler = require("runtime.scheduler")
local Preservation = require("runtime.preservation")
local M = {}

local supported_facilities = {
    ["cc-refrigerated-shed"] = true,
    ["cc-refrigerated-storehouse"] = true,
    ["cc-refrigerated-steel-chest"] = true,
    ["cc-freezer-steel-chest"] = true
}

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
    -- At full power cooling is 0.5 degrees per nominal second.
    -- Used only if no eligible positive spoil duration exists at all.
    state.thermal_interval_ticks = math.ceil((Thermal.warm_temperature - target) * 120)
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
    local temperature, preservation_credit = Thermal.advance_temperature_and_preservation(
        state.temperature, previous_target, previous_watts, received, elapsed)

    interface.energy = 0
    state.temperature = temperature
    state.last_accounted_tick = tick
    return received, overdue, preservation_credit
end

function M.init()
    storage.thermal_facilities = storage.thermal_facilities or {}
    -- Configuration changes rebuild prototype caches and heap membership, not
    -- saved thermal state or unaccounted energy. Invalid parents are removed.
    for id, state in pairs(storage.thermal_facilities) do
        if not state.entity.valid then
            if state.interface.valid then state.interface.destroy() end
            storage.thermal_facilities[id] = nil
        else
            set_thermal_interval(state, M.research_level(state.entity.force))
        end
    end
    Scheduler.init()
end

function M.get(unit_number)
    return storage.thermal_facilities[unit_number]
end

-- Register the existing thermal record before assigning its first deadline.
-- The first inventory scan is budgeted by the scheduler, not done here.
function M.register(entity, tick)
    assert(entity and entity.valid and entity.unit_number, "Invalid thermal facility")
    assert(supported_facilities[entity.name], "Unsupported thermal facility: " .. entity.name)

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

    local ok, err = pcall(function()
        interface.destructible = false
        interface.energy = 0
        set_thermal_interval(state, research_level)
        Scheduler.register(id, tick)
        M.configure_next(state, tick, research_level)
    end)
    if not ok then
        M.remove(id)
        error(err, 0)
    end

    return state
end

-- Remove from the heap before deleting the single shared registry record.
function M.remove(unit_number)
    local state = M.get(unit_number)
    if not state then return false end
    Scheduler.remove(unit_number)
    if state.interface.valid then state.interface.destroy() end
    storage.thermal_facilities[unit_number] = nil
    return true
end

-- Scheduler visit: account for elapsed energy and capture the earliest
-- post-preservation spoil deadline in the same whole-container scan.
function M.visit(unit_number, state, tick)
    local entity = state.entity
    if not entity.valid then
        M.remove(unit_number)
        return false
    end
    assert(state.interface.valid, "Missing refrigeration power interface for facility " .. unit_number)

    local _, overdue, credit = M.account(state, tick)
    if overdue and not state.collection_overdue then
        log("[Py Cold Chain] Facility " .. unit_number
            .. " exceeded its electrical collection window; buffer may have saturated")
    end
    state.collection_overdue = overdue

    local inventory = assert(entity.get_inventory(defines.inventory.chest),
        "Missing stationary container inventory")
    local _, earliest = Preservation.apply(inventory, credit, tick)
    set_thermal_interval(state, M.research_level(entity.force))
    return earliest
end

function M.after_visit(unit_number, state, tick)
    M.configure_next(state, tick, M.research_level(state.entity.force))
end

function M.on_tick(event)
    Scheduler.run(event.tick, M.visit, M.after_visit)
end

return M
