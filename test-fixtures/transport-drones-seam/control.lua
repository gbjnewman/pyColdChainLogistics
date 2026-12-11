local supported = script.active_mods["Transport_Drones_Continued_Fixed"] == "2.1.14"
local machine_name, chest_name = "pycc-seam-supply-machine", "pycc-seam-supply-chest"
local request_name, stock_name = "pycc-seam-request", "pycc-seam-request-stock"
local function td(method, ...)
    return remote.call("transport_drones", method, ...)
end
local function one(surface, pos, name)
    local found = surface.find_entities_filtered{position = pos, name = name}
    assert(#found == 1, "Expected one " .. name .. " at " .. serpent.line(pos) .. ", got " .. #found)
    return found[1]
end
local function owned(entity)
    return remote.call("pycc-seam-observe", "companions", entity.unit_number)
end
local function check_owned(entity, name, position)
    assert(entity and entity.valid, "Missing owned companion " .. name)
    assert(entity.name == name, "Wrong owned companion: " .. entity.name .. " != " .. name)
    assert(entity.position.x == position.x and entity.position.y == position.y,
        "Wrong companion position for " .. name .. ": " .. serpent.line(entity.position))
    return entity
end
local function check_depot(entity, expected_type)
    local info = assert(td("get_depot_info", entity.unit_number), "Depot not registered: " .. entity.name)
    assert(info.type == expected_type, "Wrong family name: " .. tostring(info.type))
    assert(info.entity == entity, "Wrong registered entity")
    assert(info.connected and info.network_id, "No road attachment: " .. entity.name)
    assert(td("force_depot_update", entity.unit_number), "First update failed: " .. entity.name)
    return info.network_id
end
local function verify()
    local s = storage.seam
    local surface = game.get_surface(s.surface_index)
    local chest1 = one(surface, {0,0}, chest_name)
    local chest2 = one(surface, {8,0}, chest_name)
    local machine1 = one(surface, {0,0}, machine_name)
    local machine2 = one(surface, {8,0}, machine_name)
    local request = one(surface, {16,0}, request_name)
    local stock = one(surface, {16,0}, stock_name)
    local req, sup1, sup2 = owned(request), owned(chest1), owned(chest2)
    assert(req.entity == request and req.stock == stock, "Request stock ownership mismatch")
    check_owned(req.declaration, "request-depot-declaration-chest", request.position)
    check_owned(req.drone, "request-depot-drone-chest", request.position)
    assert(sup1.entity == chest1 and sup1.assembler == machine1, "Machine-first pair ownership mismatch")
    assert(sup2.entity == chest2 and sup2.assembler == machine2, "Chest-first pair ownership mismatch")
    check_owned(sup1.condition, "supply-depot-condition-chest", chest1.position)
    check_owned(sup2.condition, "supply-depot-condition-chest", chest2.position)
    assert(#td("get_all_depots") == 3, "Expected exactly three registered depots")
    local network = check_depot(chest1, machine_name)
    assert(check_depot(chest2, machine_name) == network, "Chest-first depot on wrong network")
    assert(check_depot(request, request_name) == network, "Request depot on wrong network")
    assert(td("get_network_item_supply", network, "iron-plate") == 30, "Supply not published")
    assert(chest1.get_inventory(defines.inventory.chest).get_item_count("iron-plate") == 10)
    assert(chest2.get_inventory(defines.inventory.chest).get_item_count("iron-plate") == 20)
    assert(stock.get_inventory(defines.inventory.chest).get_item_count("copper-plate") == 7)
    return surface, chest1, chest2, machine1, machine2, request, stock, network, req, sup1, sup2
end

script.on_init(function()
    for _, name in ipairs({machine_name, chest_name, request_name, stock_name}) do
        assert((prototypes.entity[name] ~= nil) == supported, "Unexpected depot prototype " .. name)
        if name ~= stock_name then
            assert((settings.startup["transport_drones_add_" .. name] ~= nil) == supported,
                "Unexpected registration setting " .. name)
        end
    end
    log("TD-SEAM init PASS: " .. (supported and "supported" or "inactive"))
    if not supported then return end
    local surface = game.create_surface("pycc-seam-world")
    surface.request_to_generate_chunks({0,0}, 2)
    surface.force_generate_chunk_requests()
    for _, e in pairs(surface.find_entities_filtered{area = {{-5,-5},{22,5}}}) do
        if e.valid then e.destroy() end
    end
    local tiles = {}
    for x = -5, 22 do
        for y = -5, 5 do
            tiles[#tiles+1] = {name = y == -2 and "transport-drone-road" or "grass-1", position = {x,y}}
        end
    end
    surface.set_tiles(tiles, false, false, false, true)
    local function build(name, pos)
        return assert(surface.create_entity{
            name = name, position = pos, direction = defines.direction.north,
            force = "player", raise_built = true,
        }, "Failed to build " .. name)
    end
    build(machine_name, {0,0})
    local chest1 = one(surface, {0,0}, chest_name)
    assert(chest1.insert{name="iron-plate",count=10} == 10)
    -- Blueprint-style two-ghost revival with the chest revived first.
    local machine_ghost = assert(surface.create_entity{
        name="entity-ghost", inner_name=machine_name, position={8,0},
        direction=defines.direction.north, force="player", expires=false,
    })
    local chest_ghost = assert(surface.create_entity{
        name="entity-ghost", inner_name=chest_name, position={8,0},
        direction=defines.direction.north, force="player", expires=false,
    })
    local _, chest2 = chest_ghost.revive{raise_revive=true}
    assert(chest2 and chest2.valid, "Chest-first revival failed")
    assert(not machine_ghost.valid, "Upstream did not adopt machine ghost")
    assert(chest2.insert{name="iron-plate",count=20} == 20)
    build(request_name, {16,0})
    assert(one(surface, {16,0}, stock_name).insert{name="copper-plate",count=7} == 7)
    storage.seam = {surface_index=surface.index, pending=true}
    verify()
    log("TD-SEAM construction, road attachment, update and chest-first revival PASS")
end)

script.on_load(function()
    log("TD-SEAM reload: " .. (supported and "supported" or "inactive"))
end)

script.on_event(defines.events.on_tick, function()
    if not supported or not storage.seam or not storage.seam.pending then return end
    local surface, chest1, chest2, machine1, machine2, request, stock, network, req, sup1, sup2 = verify()
    log("TD-SEAM populated reload and update PASS")
    request.destroy{raise_destroy=true}
    assert(not stock.valid, "Stock companion stranded")
    assert(not req.declaration.valid and not req.drone.valid, "Request companion stranded")
    assert(#surface.find_entities_filtered{name={
        "request-depot-declaration-chest","request-depot-drone-chest"}} == 0,
        "Extra request companion stranded")
    chest1.destroy{raise_destroy=true}
    chest2.destroy{raise_destroy=true}
    assert(not machine1.valid and not machine2.valid, "Supply machine stranded")
    assert(not sup1.condition.valid and not sup2.condition.valid, "Owned condition companion stranded")
    assert(#surface.find_entities_filtered{name="supply-depot-condition-chest"} == 0,
        "Supply condition companion stranded")
    assert(#td("get_all_depots") == 0, "Depot registration stranded")
    assert(td("get_network_item_supply", network, "iron-plate") == 0, "Network supply stranded")
    storage.seam.pending = false
    log("TD-SEAM removal PASS")
end)
