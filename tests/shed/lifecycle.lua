-- Two independent removal paths on a private Py construction network.
local rig = require("rig")
local M = {}
local shed_name = "cc-refrigerated-shed"
local interface_name = "cc-refrigeration-power"

local function check_drop(inventory)
    assert(inventory.get_item_count() == 1 and inventory.get_item_count(shed_name) == 1,
        "Mining must return exactly one Refrigerated Shed")
end

local function place(surface, force, x)
    local shed = assert(surface.create_entity{
        name = shed_name, position = {x, 0}, force = force, raise_built = true
    })
    local interfaces = surface.find_entities_filtered{
        name = interface_name, position = shed.position, radius = 1
    }
    assert(#interfaces == 1 and interfaces[1].prototype.selectable_in_game == false,
        "Expected exactly one non-selectable shed interface")
    local state = remote.call("cc-shed-test", "get", shed.unit_number)
    assert(state and state.next_due_tick, "New shed was not scheduled")
    return {entity = shed, id = shed.unit_number, interface = interfaces[1], position = shed.position}
end

local function check_removed(surface, shed)
    assert(not shed.entity.valid and not shed.interface.valid, "Shed or interface survived removal")
    assert(surface.count_entities_filtered{
        name = interface_name, position = shed.position, radius = 1
    } == 0, "Orphaned shed interface")
    assert(not remote.call("cc-shed-test", "get", shed.id), "Removed shed still registered")
end

script.on_event(defines.events.on_robot_mined_entity, function(event)
    local state = storage.lifecycle
    if state and state.robot and event.entity.unit_number == state.robot.id then
        check_drop(event.buffer)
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
    storage.lifecycle = {surface = surface, force = force, chest = build("storage-chest", 64, 4)}
end

function M.tick(elapsed)
    local state = storage.lifecycle
    if not state or state.done then return end
    if elapsed == 10 then
        state.mined = place(state.surface, state.force, 52)
        state.robot = place(state.surface, state.force, 72)
    elseif elapsed == 12 then
        local inventory = game.create_inventory(2)
        assert(state.mined.entity.mine{inventory = inventory, raise_destroyed = true}, "Shed mining failed")
        check_drop(inventory)
        inventory.destroy()
        assert(state.robot.entity.order_deconstruction(state.force), "Could not mark shed for robots")
    elseif elapsed == 15 then
        check_removed(state.surface, state.mined)
    elseif state.robot_mined_tick and game.tick >= state.robot_mined_tick + 3
        and state.chest.get_item_count(shed_name) > 0 then
        check_drop(state.chest.get_inventory(defines.inventory.chest))
        check_removed(state.surface, state.robot)
        state.done = true
        log("[CC-SHED] PASS lifecycle")
    elseif elapsed >= 15000 then
        error(state.robot_mined_tick and "Robot failed to deliver shed" or "Robot failed to deconstruct shed")
    end
end

return M
