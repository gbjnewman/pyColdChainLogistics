-- Run both removal paths for each building on the same Py construction network.
local rig = require("rig")
local M = {}
local shed = "cc-refrigerated-shed"
local storehouse = "cc-refrigerated-storehouse"
local interface_name = "cc-refrigeration-power"

local function check_drop(inventory, name)
    assert(inventory.get_item_count() == 1 and inventory.get_item_count(name) == 1,
        "Mining must return exactly one " .. name)
end

local function place(state, x)
    local entity = rig.place(state.surface, state.force, state.name, x, 0)
    local interfaces = state.surface.find_entities_filtered{
        name = interface_name, position = entity.position, radius = 1
    }
    assert(#interfaces == 1 and interfaces[1].prototype.selectable_in_game == false,
        "Expected exactly one non-selectable interface for " .. state.name)
    local record = rig.state(entity)
    assert(record.next_due_tick and record.interface == interfaces[1], "Incorrect registration for " .. state.name)
    return {entity = entity, id = entity.unit_number, interface = interfaces[1], position = entity.position}
end

local function check_removed(state, building)
    assert(not building.entity.valid and not building.interface.valid, "Incomplete removal of " .. state.name)
    assert(state.surface.count_entities_filtered{
        name = interface_name, position = building.position, radius = 1
    } == 0, "Orphaned interface for " .. state.name)
    assert(not remote.call("cc-shed-test", "get", building.id), "Still registered after removal of " .. state.name)
end

script.on_event(defines.events.on_robot_mined_entity, function(event)
    local state = storage.lifecycle
    if state and state.robot and event.entity.unit_number == state.robot.id then
        check_drop(event.buffer, state.name)
        state.robot_mined_tick = event.tick
    end
end)

function M.init(surface, force)
    local function build(name, x, y)
        return assert(surface.create_entity{name = name, position = {x, y}, force = force}, name)
    end
    rig.grid(surface, force, 60, 0, 10000000)
    local port = build("py-roboport-mk01", 60, 4)
    local robots = port.get_inventory(defines.inventory.roboport_robot)
    assert(robots.insert{name = "py-construction-robot-mk01", count = 1} == 1)
    storage.lifecycle = {
        surface = surface, force = force, chest = build("storage-chest", 64, 4), name = shed, start = 10
    }
end

function M.tick(elapsed)
    local state = storage.lifecycle
    if not state or state.done then return end
    local age = elapsed - state.start
    if age == 0 then
        state.mined = place(state, 52)
        state.robot = place(state, 72)
    elseif age == 2 then
        local inventory = game.create_inventory(2)
        assert(state.mined.entity.mine{inventory = inventory, raise_destroyed = true}, "Could not mine " .. state.name)
        check_drop(inventory, state.name)
        inventory.destroy()
        assert(state.robot.entity.order_deconstruction(state.force), "Could not mark " .. state.name .. " for robots")
    elseif age == 5 then
        check_removed(state, state.mined)
    elseif state.robot_mined_tick and game.tick >= state.robot_mined_tick + 3
        and state.chest.get_item_count(state.name) > 0 then
        local inventory = state.chest.get_inventory(defines.inventory.chest)
        check_drop(inventory, state.name)
        check_removed(state, state.robot)
        if state.name == shed then
            inventory.clear()
            state.name, state.start, state.robot_mined_tick = storehouse, elapsed + 1, nil
            return
        end
        state.done = true
        log("[CC-SHED] PASS storehouse removal")
        log("[CC-SHED] PASS lifecycle")
    elseif elapsed >= 15000 then
        local action = state.robot_mined_tick and "deliver" or "deconstruct"
        error("Robot failed to " .. action .. " " .. state.name)
    end
end

return M
