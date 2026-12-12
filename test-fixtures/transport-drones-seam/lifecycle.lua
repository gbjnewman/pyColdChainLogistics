-- Native depot lifecycle tests, isolated from the transit routes.
local transport = require("__pyColdChainLogistics__/shared/transport-drones")
local lifecycle = {}
local item = "pycc-test-spoilable"

local function td(method, ...)
    return remote.call("transport_drones", method, ...)
end

local function parts(entity)
    return remote.call("pycc-seam-observe", "companions", entity.unit_number)
end

local function cargo_of(surface, depot, family, tier)
    local variant = transport[family][tier]
    local name = family == "supply" and variant.chests[0] or variant.stock[0]
    local found = surface.find_entities_filtered{position=depot.position, name=name}
    assert(#found == 1, "Expected exactly one owned cargo chest: " .. name)
    local cargo = found[1]
    local p = parts(family == "supply" and cargo or depot)
    if family == "supply" then
        assert(p.entity == cargo and p.assembler == depot and p.condition.valid,
            "Supply companion ownership changed")
    else
        assert(p.entity == depot and p.stock == cargo and p.declaration.valid and p.drone.valid,
            "Request companion ownership changed")
    end
    return cargo, p
end

local function build(surface, family, tier, position, force, ghost)
    local variant = transport[family][tier]
    local name = family == "supply" and variant.machine or variant.entity
    local entity
    if ghost then
        local g = assert(surface.create_entity{name="entity-ghost", inner_name=name,
            position=position, direction=defines.direction.north, force=force, expires=false})
        local _, revived = g.revive{raise_revive=true}
        assert(revived and revived.valid, "Refrigerated depot revival failed")
        entity = revived
    else
        entity = assert(surface.create_entity{name=name, position=position,
            direction=defines.direction.north, force=force, raise_built=true})
    end
    return entity
end

local function check_registration(depot, cargo, family)
    local owner = family == "supply" and cargo or depot
    local info = assert(td("get_depot_info", owner.unit_number))
    assert(info.entity == owner and info.type == depot.name and info.connected and info.network_id,
        "Lifecycle depot not correctly registered: " .. depot.name)
    return info.network_id
end

function lifecycle.start()
    local surface = game.create_surface("pycc-depot-lifecycle")
    surface.request_to_generate_chunks({16,0}, 2)
    surface.force_generate_chunk_requests()
    for _, entity in pairs(surface.find_entities_filtered{area={{-8,-8},{40,8}}}) do
        if entity.valid then entity.destroy() end
    end
    local tiles = {}
    for x=-8,40 do for y=-8,8 do
        tiles[#tiles+1] = {name=y >= -4 and y <= -2
            and "transport-drone-road" or "grass-1", position={x,y}}
    end end
    surface.set_tiles(tiles, false, false, false, true)
    local state = {surface_index=surface.index, due=game.tick+900, depots={}}
    for i, family in ipairs({"supply","request"}) do
        local position = {x=i*12,y=0}
        local depot = build(surface, family, 1, position, "player", false)
        local cargo = cargo_of(surface, depot, family, 1)
        local stack = cargo.get_inventory(defines.inventory.chest)[1]
        assert(stack.set_stack{name=item,count=7,quality="rare"})
        stack.spoil_tick = game.tick + 20000
        state.depots[i] = {family=family, position=position, tier=1, depot=depot, cargo=cargo,
            deadline=stack.spoil_tick}
        check_registration(depot, cargo, family)
    end
    return state
end

-- A native script mining operation is not a player/robot mining simulation.
-- Test the returned mining result and any physical cargo the upstream spills.
-- Then re-place the next tier via genuine engine ghost revival.
local function replace_by_mining(surface, record, tier)
    local family, old = record.family, record.tier
    local cargo, depot = record.cargo, record.depot
    local old_owner = family == "supply" and cargo or depot
    local owner_unit = old_owner.unit_number
    local p = parts(old_owner)
    local old_stack = cargo.get_inventory(defines.inventory.chest)[1]
    assert(old_stack.valid_for_read and old_stack.count == 7 and old_stack.quality.name == "rare")
    local deadline = old_stack.spoil_tick
    assert(deadline > record.deadline, "Preservation did not run before mining")
    local buffer = game.create_inventory(20)
    assert(old_owner.mine{inventory=buffer, raise_destroyed=true}, "Depot mining failed: " .. family)
    assert(not cargo.valid and not depot.valid, "Mining stranded a depot companion: " .. family)
    if family == "supply" then
        assert(not p.condition.valid, "Mining stranded supply condition")
    else
        assert(not p.declaration.valid and not p.drone.valid, "Mining stranded request companions")
    end
    assert(not td("get_depot_info", owner_unit), "Mined depot remains registered")
    assert(buffer.get_item_count(transport[family][old].item) == 1,
        "Mining returned the wrong depot item: " .. family)

    local delivered = 0
    local function inspect(stack)
        if stack.valid_for_read and stack.name == item then
            assert(stack.quality.name == "rare" and stack.spoil_tick == deadline,
                "Mining changed cargo quality or freshness: " .. family)
            delivered = delivered + stack.count
        end
    end
    for i=1,#buffer do inspect(buffer[i]) end
    local ground = surface.find_entities_filtered{type="item-entity",
        area={{record.position.x-5,-5},{record.position.x+5,5}}}
    for _, entity in pairs(ground) do inspect(entity.stack) end
    assert(delivered == 7, "Mining lost or duplicated cargo: " .. family .. " count=" .. delivered)

    local replacement = build(surface, family, tier, record.position, "player", true)
    local replacement_cargo = cargo_of(surface, replacement, family, tier)
    local inv = replacement_cargo.get_inventory(defines.inventory.chest)
    local function transfer(stack)
        if stack.valid_for_read and stack.name == item then
            assert(inv.insert(stack) == stack.count, "Replacement cargo transfer failed")
            stack.clear()
        end
    end
    for i=1,#buffer do transfer(buffer[i]) end
    for _, entity in pairs(ground) do
        if entity.valid and entity.stack.valid_for_read and entity.stack.name == item then
            transfer(entity.stack)
            if entity.valid then entity.destroy() end
        end
    end
    buffer.destroy()
    assert(inv.get_item_count{name=item,quality="rare"} == 7 and inv[1].spoil_tick == deadline,
        "Rebuilt tier did not retain cargo exactly: " .. family)
    check_registration(replacement, replacement_cargo, family)
    record.depot, record.cargo, record.tier, record.deadline = replacement, replacement_cargo, tier, deadline
    log("TD-LIFECYCLE mine/revive PASS: " .. family .. " mk" .. old .. " -> mk" .. tier)
end

function lifecycle.observe(state)
    if game.tick < state.due then return false end
    local surface = assert(game.get_surface(state.surface_index))
    if not state.phase then
        for _, record in ipairs(state.depots) do replace_by_mining(surface, record, 3) end
        state.phase = "upgraded"
        state.due = game.tick + 900
        return false
    elseif state.phase == "upgraded" then
        for _, record in ipairs(state.depots) do replace_by_mining(surface, record, 1) end
        state.phase = "downgraded"
        state.due = game.tick + 900
        return false
    end
    for _, record in ipairs(state.depots) do
        local stack = record.cargo.get_inventory(defines.inventory.chest)[1]
        assert(stack.valid_for_read and stack.name == item and stack.count == 7
            and stack.quality.name == "rare" and stack.spoil_tick > record.deadline,
            "Preservation did not resume after downgrade: " .. record.family)
        local cargo, p = cargo_of(surface, record.depot, record.family, record.tier)
        local owner = record.family == "supply" and cargo or record.depot
        local unit = owner.unit_number
        owner.destroy{raise_destroy=true}
        assert(not cargo.valid and not record.depot.valid and not td("get_depot_info", unit),
            "Replacement depot teardown failed")
        if record.family == "supply" then assert(not p.condition.valid)
        else assert(not p.declaration.valid and not p.drone.valid) end
    end
    game.delete_surface(surface)
    log("TD-LIFECYCLE mined replacement and preservation PASS")
    return true
end

return lifecycle
