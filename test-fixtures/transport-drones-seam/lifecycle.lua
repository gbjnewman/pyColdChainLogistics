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

local function make_surface(name)
    local surface = game.create_surface(name)
    surface.request_to_generate_chunks({16,0}, 2)
    surface.force_generate_chunk_requests()
    for _, entity in pairs(surface.find_entities_filtered{area={{-16,-16},{48,16}}}) do
        if entity.valid then entity.destroy() end
    end
    local tiles = {}
    for x=-16,48 do for y=-12,12 do
        tiles[#tiles+1] = {name="grass-1",position={x,y}}
    end end
    surface.set_tiles(tiles, false, false, false, true)
    return surface
end

local function road(surface, left, right, y)
    local tiles = {}
    for x=math.floor(left)-5,math.ceil(right)+5 do
        for dy=-4,-2 do
            tiles[#tiles+1] = {name="transport-drone-road",position={x,math.floor(y)+dy}}
        end
    end
    surface.set_tiles(tiles, false, false, false, true)
end

local function connector(entity, colour)
    local wire = assert(entity.get_wire_connector(defines.wire_connector_id["circuit_" .. colour], true),
        "Missing native " .. colour .. " circuit endpoint on " .. entity.name)
    return wire
end

local function check_wire(owner, combinator)
    for _, colour in ipairs({"red","green"}) do
        assert(connector(owner, colour).is_connected_to(connector(combinator, colour)),
            "Depot " .. colour .. " wire lost: " .. owner.name)
    end
end

local function check_force(record, force)
    local depot, cargo = record.depot, record.cargo
    assert(depot.valid and cargo.valid and depot.force == force and cargo.force == force,
        "Force merge split or replaced a depot")
    local current, p = cargo_of(depot.surface, depot, record.family, record.tier)
    assert(current == cargo, "Force merge changed cargo companion")
    if record.family == "supply" then
        assert(p.condition.force == force, "Force merge left supply condition on old force")
    else
        assert(p.declaration.force == force and p.drone.force == force,
            "Force merge left requester companions on old force")
    end
    assert(record.combinator.valid and record.combinator.force == force)
    check_wire(record.family == "supply" and cargo or depot, record.combinator)
    check_registration(depot, cargo, record.family)
    local stack = cargo.get_inventory(defines.inventory.chest)[1]
    assert(stack.valid_for_read and stack.name == item and stack.count == 7
        and stack.quality.name == "rare" and stack.spoil_tick > record.deadline,
        "Force lifecycle did not preserve cargo")
    record.deadline = stack.spoil_tick
end

local function start_force_case(state)
    local surface = make_surface("pycc-depot-force")
    road(surface, 8, 28, 0)
    local force = game.create_force("pycc-depot-lifecycle-force")
    state.force_surface = surface.index
    state.force_index = force.index
    state.force_depots = {}
    for i, family in ipairs({"supply","request"}) do
        local position = {x=i*12,y=0}
        local depot = build(surface, family, 2, position, force, false)
        local cargo = cargo_of(surface, depot, family, 2)
        local combinator = assert(surface.create_entity{name="constant-combinator",
            position={position.x,4},force=force})
        local owner = family == "supply" and cargo or depot
        for _, colour in ipairs({"red","green"}) do
            assert(connector(owner, colour).connect_to(connector(combinator, colour)),
                "Native circuit wiring failed: " .. family)
        end
        check_wire(owner, combinator)
        local stack = cargo.get_inventory(defines.inventory.chest)[1]
        assert(stack.set_stack{name=item,count=7,quality="rare"})
        stack.spoil_tick = game.tick + 20000
        state.force_depots[i] = {family=family,tier=2,depot=depot,cargo=cargo,
            combinator=combinator,deadline=stack.spoil_tick,owner_unit=owner.unit_number}
        check_registration(depot,cargo,family)
    end
    state.phase = "before-merge"
    state.due = game.tick + 900
end

local function copy_blueprint(state)
    local source = assert(game.get_surface(state.force_surface))
    local destination = make_surface("pycc-depot-blueprint")
    local inv = game.create_inventory(1)
    local blueprint = inv[1]
    assert(blueprint.set_stack{name="blueprint",count=1})
    blueprint.create_blueprint{surface=source,force="player",area={{7,-2},{29,7}}}
    assert(blueprint.is_blueprint_setup(), "Engine did not capture the depot blueprint")
    local ghosts = blueprint.build_blueprint{surface=destination,force="player",
        position={18,0},raise_built=true,skip_fog_of_war=true}
    assert(#ghosts > 0, "Engine did not build any depot blueprint ghosts")

    -- Prepare roads relative to the engine's snapped blueprint position,
    -- not a guessed blueprint-centre offset. No real depot is created
    -- by the fixture: all copies must come from the returned ghosts.
    local supply = transport.supply[2]
    local requester = transport.request[2]
    local depot_positions = {}
    for _, ghost in ipairs(ghosts) do
        if ghost.valid and ghost.type == "entity-ghost" then
            local name = ghost.ghost_name
            if name == supply.machine or name == supply.chests[0] then
                depot_positions.supply = ghost.position
            elseif name == requester.entity or name == requester.stock[0] then
                depot_positions.request = ghost.position
            end
        end
    end
    assert(depot_positions.supply and depot_positions.request,
        "Native blueprint did not include both refrigerated depot families")
    assert(depot_positions.supply.y == depot_positions.request.y,
        "Blueprint changed depot layout")
    road(destination, depot_positions.supply.x, depot_positions.request.x, depot_positions.supply.y)
    for _, ghost in ipairs(ghosts) do
        if ghost.valid and ghost.type == "entity-ghost" then
            local _, revived = ghost.revive{raise_revive=true}
            assert(revived and revived.valid, "Could not revive native blueprint entity")
        end
    end
    inv.destroy()

    state.blueprint_surface = destination.index
    state.blueprint_depots = {}
    for i, family in ipairs({"supply","request"}) do
        local variant = transport[family][2]
        local name = family == "supply" and variant.machine or variant.entity
        local found = destination.find_entities_filtered{name=name}
        assert(#found == 1, "Blueprint did not recreate exactly one " .. name)
        local depot = found[1]
        local cargo = cargo_of(destination, depot, family, 2)
        local owner = family == "supply" and cargo or depot
        local combinators = destination.find_entities_filtered{name="constant-combinator",
            position={depot.position.x,depot.position.y+4}}
        assert(#combinators == 1, "Blueprint did not recreate the circuit peer")
        check_wire(owner, combinators[1])
        local network = check_registration(depot,cargo,family)
        local original = state.force_depots[i]
        assert(network ~= check_registration(original.depot,original.cargo,family),
            "Separate surfaces share a road network")
        local inventory = cargo.get_inventory(defines.inventory.chest)
        assert(inventory.is_empty(), "Blueprint duplicated live cargo")
        local stack = inventory[1]
        assert(stack.set_stack{name=item,count=7,quality="rare"})
        stack.spoil_tick = game.tick + 20000
        state.blueprint_depots[i] = {family=family,tier=2,depot=depot,cargo=cargo,
            combinator=combinators[1],deadline=stack.spoil_tick,owner_unit=owner.unit_number}
    end
    log("TD-LIFECYCLE blueprint and red/green wires PASS")
    state.phase = "blueprint"
    state.due = game.tick + 900
end

local function observe_force_case(state)
    if state.phase == "before-merge" then
        local force = assert(game.forces[state.force_index])
        for _, record in ipairs(state.force_depots) do check_force(record, force) end
        game.merge_forces(force, game.forces.player)
        state.phase = "merged"
        state.due = game.tick + 900
        return false
    elseif state.phase == "merged" then
        for _, record in ipairs(state.force_depots) do check_force(record, game.forces.player) end
        log("TD-LIFECYCLE force merge PASS")
        copy_blueprint(state)
        return false
    elseif state.phase == "blueprint" then
        for _, record in ipairs(state.blueprint_depots) do check_force(record, game.forces.player) end
        for _, record in ipairs(state.force_depots) do check_force(record, game.forces.player) end
        assert(game.delete_surface(game.get_surface(state.force_surface)), "Live depot surface deletion failed")
        state.phase = "deleted"
        state.due = game.tick + 900
        return false
    elseif state.phase == "deleted" then
        assert(not game.get_surface(state.force_surface), "Deleted depot surface survived")
        for _, record in ipairs(state.force_depots) do
            assert(not record.depot.valid and not record.cargo.valid
                and not td("get_depot_info", record.owner_unit),
                "Surface deletion stranded a native registration")
        end
        for _, record in ipairs(state.blueprint_depots) do check_force(record, game.forces.player) end
        -- The second surface must still be registered and preserving;
        -- delete it too and check its native records independently.
        assert(game.delete_surface(game.get_surface(state.blueprint_surface)))
        state.phase = "deleted-copy"
        state.due = game.tick + 900
        return false
    elseif state.phase == "deleted-copy" then
        assert(not game.get_surface(state.blueprint_surface))
        for _, record in ipairs(state.blueprint_depots) do
            assert(not record.depot.valid and not record.cargo.valid
                and not td("get_depot_info", record.owner_unit),
                "Blueprint surface deletion stranded a native registration")
        end
        log("TD-LIFECYCLE live surface deletion and isolation PASS")
        return true
    end
    error("Unknown lifecycle phase " .. tostring(state.phase))
end

function lifecycle.observe(state)
    if game.tick < state.due then return false end
    if state.force_surface then return observe_force_case(state) end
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
    start_force_case(state)
    return false
end


-- Actual construction robots, not script revival or synthetic robot events.
function lifecycle.start_robots()
    local surface = make_surface("pycc-depot-robots")
    road(surface,8,40,0)
    local force = game.forces.player
    local function place(name,x,y)
        return assert(surface.create_entity{name=name,position={x,y},force=force},
            "Could not place robot fixture " .. name)
    end
    local port = place("roboport",18,6)
    local power = place("electric-energy-interface",21,11)
    place("substation",18,11)
    power.power_production = 10000000
    power.power_usage = 0
    power.energy = power.electric_buffer_size
    port.energy = port.electric_buffer_size
    local provider = place("passive-provider-chest",14,6)
    local sink = place("storage-chest",22,6)
    assert(port.get_inventory(defines.inventory.roboport_robot).insert{
        name="construction-robot",count=10} == 10)
    local state = {surface_index=surface.index,provider=provider,sink=sink,
        phase="building",timeout=game.tick+3600,records={},built={},attempts={},mined={},products={}}
    for i,family in ipairs({"supply","request"}) do
        local variant = transport[family][2]
        local name = family == "supply" and variant.machine or variant.entity
        local position = {x=i*12,y=0}
        assert(provider.get_inventory(defines.inventory.chest).insert{
            name=variant.item,count=1} == 1)
        assert(surface.create_entity{name="entity-ghost",inner_name=name,position=position,
            force=force,direction=defines.direction.north,expires=false})
        state.records[i] = {family=family,position=position,name=name,item=variant.item,
            quality=family == "supply" and "rare" or "epic",tier=2}
    end
    -- Ordinary upstream supply depot as a matched engine/adapter control.
    assert(provider.get_inventory(defines.inventory.chest).insert{name="supply-depot",count=1} == 1)
    assert(surface.create_entity{name="entity-ghost",inner_name="supply-depot-machine",
        position={36,0},force=force,direction=defines.direction.north,expires=false})
    state.records[3] = {family="supply",position={x=36,y=0},name="supply-depot-machine",
        item="supply-depot",quality="uncommon",tier=0}
    return state
end

function lifecycle.robot_built(state,event)
    local entity = event.entity
    if not state or not entity.valid or entity.surface.index ~= state.surface_index then return end
    for _,record in ipairs(state.records) do
        if entity.name == record.name then
            assert(event.robot.valid and event.robot.type == "construction-robot")
            assert(not state.built[record.name],"Duplicate robot depot construction")
            state.built[record.name] = entity.unit_number
        end
    end
end

function lifecycle.robot_pre_mined(state,event)
    local entity = event.entity
    if not state or not entity.valid or entity.surface.index ~= state.surface_index then return end
    for _,record in ipairs(state.records) do
        if entity.unit_number == record.owner_unit then
            assert(event.robot.valid and event.robot.type == "construction-robot")
            -- A pre-mining event is an attempt, not a completed operation.
            -- Factorio can retry it while the robot cannot mine the entity.
            state.attempts[record.name] = (state.attempts[record.name] or 0)+1
            local inv = record.cargo.valid and record.cargo.get_inventory(defines.inventory.chest)
            log("TD-LIFECYCLE robot mining attempt: " .. record.name
                .. " tick=" .. game.tick .. " cargo=" .. tostring(inv and inv.get_item_count(item)))
        end
    end
end

function lifecycle.robot_mined(state,event)
    local entity = event.entity
    if not state or not event.robot.valid or event.robot.surface.index ~= state.surface_index then return end
    if not entity.valid then
        log("TD-LIFECYCLE robot mined entity already invalid at observation")
        return
    end
    for _,record in ipairs(state.records) do
        if entity.unit_number == record.owner_unit then
            assert(event.robot.type == "construction-robot")
            assert((state.attempts[record.name] or 0)>0,"Missing robot pre-mining event")
            assert(not state.mined[record.name],"Duplicate completed robot depot mining")
            state.mined[record.name] = true
            log("TD-LIFECYCLE robot mined: " .. record.name
                .. " attempts=" .. state.attempts[record.name])
        end
    end
end

-- The product event is independent of entity validity after earlier mod handlers.
function lifecycle.robot_product(state,event)
    if not state or not event.robot.valid or event.robot.surface.index ~= state.surface_index then return end
    local product = event.item_stack
    for _,record in ipairs(state.records) do
        if product.name == record.item then
            assert(event.robot.type == "construction-robot")
            state.products[record.name] = (state.products[record.name] or 0)+product.count
            assert(state.products[record.name] == 1,"Duplicate mined depot product: " .. record.name)
            log("TD-LIFECYCLE robot mining product: " .. record.name)
        end
    end
end

function lifecycle.observe_robots(state)
    local surface = assert(game.get_surface(state.surface_index))
    if game.tick > state.timeout then
        for _,record in ipairs(state.records) do
            local inv = record.cargo and record.cargo.valid and record.cargo.get_inventory(defines.inventory.chest)
            log("TD-LIFECYCLE robot timeout: " .. record.name
                .. " owner_valid=" .. tostring(record.owner and record.owner.valid)
                .. " depot_valid=" .. tostring(record.depot and record.depot.valid)
                .. " cargo=" .. tostring(inv and inv.get_item_count(item)))
        end
        error("Robot depot lifecycle timed out: " .. state.phase
            .. " attempts=" .. serpent.line(state.attempts)
            .. " mined=" .. serpent.line(state.mined)
            .. " products=" .. serpent.line(state.products))
    end
    if state.phase == "building" then
        for _,record in ipairs(state.records) do
            if not state.built[record.name] then return false end
        end
        for _,record in ipairs(state.records) do
            local depot = assert(surface.find_entity(record.name,record.position))
            assert(depot.unit_number == state.built[record.name],"Robot built identity changed")
            local cargo,p
            if record.tier == 0 then
                cargo = assert(surface.find_entity("supply-depot-chest",record.position))
                p = parts(cargo)
                assert(p.entity == cargo and p.assembler == depot and p.condition.valid)
                local info = assert(td("get_depot_info",cargo.unit_number))
                assert(info.entity == cargo and info.connected and info.network_id)
            else
                cargo,p = cargo_of(surface,depot,record.family,record.tier)
                check_registration(depot,cargo,record.family)
            end
            local stack = cargo.get_inventory(defines.inventory.chest)[1]
            assert(stack.set_stack{name=item,count=7,quality=record.quality})
            stack.spoil_tick = game.tick+20000
            record.depot,record.cargo,record.companions = depot,cargo,p
            record.owner = record.family == "supply" and cargo or depot
            record.owner_unit = record.owner.unit_number
            record.deadline = stack.spoil_tick
        end
        log("TD-LIFECYCLE robot construction PASS")
        state.phase,state.due,state.timeout = "preserving",game.tick+900,game.tick+3600
    elseif state.phase == "preserving" then
        if game.tick < state.due then return false end
        for _,record in ipairs(state.records) do
            local stack = record.cargo.get_inventory(defines.inventory.chest)[1]
            assert(stack.valid_for_read and stack.count == 7,"Robot-built depot cargo changed")
            if record.tier == 0 then
                assert(stack.spoil_tick == record.deadline,"Ordinary supply gained preservation")
            else
                assert(stack.spoil_tick > record.deadline,"Robot-built depot failed to preserve cargo")
            end
            assert(record.owner.order_deconstruction(game.forces.player),
                "Could not order robot deconstruction: " .. record.name)
        end
        state.phase,state.timeout = "mining",game.tick+3600
    elseif state.phase == "mining" then
        for _,record in ipairs(state.records) do
            if record.owner.valid or not state.products[record.name] then return false end
            assert((state.attempts[record.name] or 0)>0,"Missing genuine robot mining attempt")
        end
        if #surface.find_entities_filtered{type="construction-robot"} > 0 then return false end
        local inventory = state.sink.get_inventory(defines.inventory.chest)
        local provided = state.provider.get_inventory(defines.inventory.chest)
        for _,record in ipairs(state.records) do
            assert(not record.depot.valid and not record.cargo.valid
                and not td("get_depot_info",record.owner_unit),
                "Robot mining stranded a depot: " .. record.name)
            local p = record.companions
            if record.family == "supply" then assert(not p.condition.valid)
            else assert(not p.declaration.valid and not p.drone.valid) end
            assert(inventory.get_item_count(record.item)+provided.get_item_count(record.item) == 1,
                "Robot mining did not return exactly one depot item: " .. record.name)
            local quality = record.quality
            local total = inventory.get_item_count{name=item,quality=quality}
                + provided.get_item_count{name=item,quality=quality}
            for _,ground in ipairs(surface.find_entities_filtered{type="item-entity"}) do
                local stack = ground.stack
                if stack.valid_for_read and stack.name == item and stack.quality.name == quality then
                    total = total+stack.count
                end
            end
            assert(total == 7,"Robot mining lost or duplicated cargo: " .. record.name)
        end
        log("TD-LIFECYCLE robot mining PASS")
        assert(game.delete_surface(surface))
        return true
    end
    return false
end

-- Engine death emits on_entity_died, rather than script_raised_destroy.
-- Empty depots isolate registration and companion teardown.
function lifecycle.check_death()
    local surface = make_surface("pycc-depot-death")
    road(surface,8,28,0)
    for i,family in ipairs({"supply","request"}) do
        local depot = build(surface,family,2,{x=i*12,y=0},"player",false)
        local cargo,p = cargo_of(surface,depot,family,2)
        check_registration(depot,cargo,family)
        local owner = family == "supply" and cargo or depot
        local unit = owner.unit_number
        assert(owner.die(),"Native depot death failed: " .. family)
        assert(not depot.valid and not cargo.valid and not td("get_depot_info",unit),
            "Depot death stranded registration or companion: " .. family)
        if family == "supply" then assert(not p.condition.valid)
        else assert(not p.declaration.valid and not p.drone.valid) end
    end
    assert(game.delete_surface(surface))
    log("TD-LIFECYCLE native death PASS")
end


-- Compare ordinary and refrigerated depots through the same native operations.
-- No player events are synthesized: script rotation/flip are engine calls,
-- not evidence of the player-specific event handlers.
local function configuration_depot(surface,family,tier,position)
    local depot,cargo,p
    if tier == 0 then
        local name = family == "supply" and "supply-depot-machine" or "request-depot-item"
        depot = assert(surface.create_entity{name=name,position=position,
            direction=defines.direction.north,force="player",raise_built=true})
        if family == "supply" then
            cargo = assert(surface.find_entity("supply-depot-chest",depot.position))
            p = parts(cargo)
            assert(p.entity == cargo and p.assembler == depot and p.condition.valid)
        else
            p = parts(depot)
            cargo = p.stock
            assert(p.entity == depot and cargo.valid and p.declaration.valid and p.drone.valid)
        end
    else
        depot = build(surface,family,tier,position,"player",false)
        cargo,p = cargo_of(surface,depot,family,tier)
    end
    local owner = family == "supply" and cargo or depot
    local info = assert(td("get_depot_info",owner.unit_number))
    assert(info.entity == owner and info.connected and info.network_id)
    return {family=family,tier=tier,depot=depot,cargo=cargo,owner=owner,
        parts=p,unit=owner.unit_number,position=position}
end

local function check_configuration_owner(record)
    assert(record.owner.valid and record.depot.valid and record.cargo.valid,
        "Configuration operation destroyed a depot or cargo companion")
    local p = parts(record.owner)
    assert(p.entity == record.owner)
    if record.family == "supply" then
        assert(p.assembler == record.depot and p.condition == record.parts.condition and p.condition.valid)
    else
        assert(p.stock == record.cargo and p.declaration == record.parts.declaration
            and p.drone == record.parts.drone and p.declaration.valid and p.drone.valid)
    end
    return assert(td("get_depot_info",record.unit))
end

local function configure_inventory(record)
    local inv = record.cargo.get_inventory(defines.inventory.chest)
    record.bar_supported = inv.supports_bar()
    record.filters_supported = inv.supports_filters()
    if record.bar_supported then inv.set_bar(3) end
    if record.filters_supported then
        assert(inv.set_filter(1,{name=item,quality="rare",comparator="="}))
        assert(inv.set_filter(2,{name="iron-plate",quality="normal",comparator="="}))
    end
    local stack = inv[1]
    assert(stack.set_stack{name=item,count=7,quality="rare"})
    stack.spoil_tick = game.tick+20000
    record.deadline = stack.spoil_tick
    if record.family == "request" then
        local sections = assert(record.parts.declaration.get_logistic_sections())
        local section = sections.get_section(1) or sections.add_section()
        section.set_slot(1,{value={type="item",name=item,quality="rare",comparator="="},min=11,max=11})
        section.set_slot(2,{value={type="item",name="iron-plate",quality="normal",comparator="="},min=23,max=23})
    end
end

local function check_inventory_configuration(record)
    local inv = record.cargo.get_inventory(defines.inventory.chest)
    assert(inv.supports_bar() == record.bar_supported and inv.supports_filters() == record.filters_supported)
    if record.bar_supported then assert(inv.get_bar() == 3,"Inventory bar changed") end
    if record.filters_supported then
        local a,b = inv.get_filter(1),inv.get_filter(2)
        assert(a and a.name == item and a.quality == "rare" and a.comparator == "=")
        assert(b and b.name == "iron-plate" and b.quality == "normal" and b.comparator == "=")
    end
    local stack = inv[1]
    assert(stack.valid_for_read and stack.name == item and stack.count == 7 and stack.quality.name == "rare")
    if record.family == "request" then
        local section = assert(record.parts.declaration.get_logistic_sections().get_section(1))
        local a,b = section.get_slot(1),section.get_slot(2)
        assert(a and a.value.name == item and a.value.quality == "rare" and a.min == 11 and a.max == 11)
        assert(b and b.value.name == "iron-plate" and b.value.quality == "normal" and b.min == 23 and b.max == 23)
    end
    return stack
end

local function orientation_result(record)
    local owner = record.owner
    local direction,mirror = owner.direction,owner.mirroring
    local rotated = owner.rotate{}
    check_configuration_owner(record)
    if rotated then assert(owner.rotate{reverse=true},"Could not restore rotated depot") end
    assert(owner.direction == direction and owner.mirroring == mirror)
    local flipped = owner.flip{horizontal=true}
    check_configuration_owner(record)
    if flipped then assert(owner.flip{horizontal=true},"Could not restore flipped depot") end
    assert(owner.direction == direction and owner.mirroring == mirror)
    return {rotatable=owner.rotatable,supports_direction=owner.supports_direction,rotate=rotated,flip=flipped}
end

local function check_upgrade_capabilities(ordinary,record)
    for _,key in ipairs({"depot","cargo"}) do
        local base,variant = ordinary[key].prototype,record[key].prototype
        log("TD-LIFECYCLE resolved groups: " .. base.name .. "=" .. tostring(base.fast_replaceable_group)
            .. " " .. variant.name .. "=" .. tostring(variant.fast_replaceable_group))
        -- The data-stage fixture independently asserts exact authored fields.
        -- A missing group resolves to the prototype's own name; an explicit
        -- container group must instead remain identical across variants.
        if key == "depot" then
            assert(base.fast_replaceable_group == base.name
                and variant.fast_replaceable_group == variant.name,
                "Depot machine no longer has its native isolated replacement group")
        else
            assert(base.fast_replaceable_group == "container"
                and variant.fast_replaceable_group == base.fast_replaceable_group,
                "Cargo chest no longer inherits the native container replacement group")
        end
        local base_upgrade,variant_upgrade = base.next_upgrade,variant.next_upgrade
        assert((base_upgrade and base_upgrade.name) == (variant_upgrade and variant_upgrade.name),
            "Refrigeration changed native automatic upgrade target")
        log("TD-LIFECYCLE upgrade capability: " .. variant.name
            .. " group=" .. tostring(variant.fast_replaceable_group)
            .. " next=" .. tostring(variant_upgrade and variant_upgrade.name))
    end
    local next_variant = transport[record.family][record.tier+1]
    if next_variant then
        local next_name = record.family == "supply" and next_variant.chests[0] or next_variant.entity
        local allowed = record.owner.surface.can_fast_replace{name=next_name,position=record.owner.position,
            force=record.owner.force,direction=record.owner.direction}
        log("TD-LIFECYCLE fast replacement capability: " .. record.owner.name .. " -> " .. next_name
            .. " allowed=" .. tostring(allowed))
        local place_name = record.family == "supply" and next_variant.machine or next_variant.entity
        local player_place_allowed = record.owner.surface.can_fast_replace{name=place_name,
            position=record.depot.position,force=record.depot.force,direction=record.depot.direction}
        log("TD-LIFECYCLE placed-item replacement capability: " .. record.depot.name
            .. " -> " .. place_name .. " allowed=" .. tostring(player_place_allowed))
    end
end

function lifecycle.start_configuration()
    local surface = make_surface("pycc-depot-configuration")
    road(surface,0,36,0)
    local state = {surface_index=surface.index,due=game.tick+900,records={}}
    for i,family in ipairs({"supply","request"}) do
        local ordinary = configuration_depot(surface,family,0,{x=(i-1)*24,y=0})
        local refrigerated = configuration_depot(surface,family,2,{x=(i-1)*24+12,y=0})
        configure_inventory(ordinary)
        configure_inventory(refrigerated)
        assert(ordinary.bar_supported == refrigerated.bar_supported
            and ordinary.filters_supported == refrigerated.filters_supported,"Inventory capabilities changed")
        local base,variant = orientation_result(ordinary),orientation_result(refrigerated)
        for k,v in pairs(base) do
            assert(variant[k] == v,"Native orientation capability changed: " .. family .. "/" .. k)
        end
        check_upgrade_capabilities(ordinary,refrigerated)
        log("TD-LIFECYCLE orientation PASS: " .. family .. " " .. serpent.line(base))
        state.records[i] = {ordinary,refrigerated}
    end
    return state
end


-- Script-created blueprints exercise the engine's own capture/revival path,
-- not the upstream on_player_setup_blueprint handler. Compare the actual
-- restored configuration with ordinary depots; do not assume hidden tags
-- are serialized by this path.
local function blueprint_configuration(record)
    local source = record.depot.surface
    local destination = make_surface("pycc-config-copy-" .. record.family .. "-" .. record.tier)
    local inv = game.create_inventory(1)
    local blueprint = inv[1]
    assert(blueprint.set_stack{name="blueprint",count=1})
    local position = record.position
    blueprint.create_blueprint{surface=source,force="player",
        area={{position.x-5,position.y-3},{position.x+5,position.y+3}}}
    assert(blueprint.is_blueprint_setup(),"Configuration blueprint capture failed")
    local ghosts = blueprint.build_blueprint{surface=destination,force="player",
        position={18,0},raise_built=true,skip_fog_of_war=true}
    local depot_position
    for _,ghost in ipairs(ghosts) do
        if ghost.valid and ghost.type == "entity-ghost"
            and (ghost.ghost_name == record.depot.name or ghost.ghost_name == record.cargo.name) then
            depot_position = ghost.position
        end
    end
    assert(depot_position,"Configuration blueprint omitted the depot")
    road(destination,depot_position.x,depot_position.x,depot_position.y)
    for _,ghost in ipairs(ghosts) do
        if ghost.valid and ghost.type == "entity-ghost" then
            local _,revived = ghost.revive{raise_revive=true}
            assert(revived and revived.valid,"Configuration blueprint revival failed")
        end
    end
    inv.destroy()
    local found = destination.find_entities_filtered{name=record.depot.name}
    assert(#found == 1,"Configuration blueprint duplicated or omitted depot")
    local depot = found[1]
    local cargo,p
    if record.family == "supply" then
        cargo = assert(destination.find_entity(record.cargo.name,depot.position))
        p = parts(cargo)
        assert(p.assembler == depot and p.entity == cargo and p.condition.valid)
    else
        p = parts(depot)
        cargo = p.stock
        assert(p.entity == depot and cargo.valid and p.declaration.valid and p.drone.valid)
    end
    local owner = record.family == "supply" and cargo or depot
    local info = assert(td("get_depot_info",owner.unit_number))
    assert(info.entity == owner and info.connected and info.network_id)
    local cargo_inv = cargo.get_inventory(defines.inventory.chest)
    assert(cargo_inv.is_empty(),"Configuration blueprint copied live cargo")
    local result = {bar=cargo_inv.supports_bar() and cargo_inv.get_bar() or false}
    for slot=1,2 do
        local filter = cargo_inv.supports_filters() and cargo_inv.get_filter(slot)
        result["filter"..slot] = filter and {
            name=filter.name,quality=filter.quality,comparator=filter.comparator} or false
    end
    if record.family == "request" then
        local section = p.declaration.get_logistic_sections().get_section(1)
        for slot=1,2 do
            local filter = section and section.get_slot(slot)
            result["request"..slot] = filter and filter.value and {
                name=filter.value.name,quality=filter.value.quality,
                comparator=filter.value.comparator,min=filter.min,max=filter.max} or false
        end
    end
    assert(game.delete_surface(destination))
    return result
end

local function compare_blueprint_configuration(ordinary,refrigerated)
    local base,variant = blueprint_configuration(ordinary),blueprint_configuration(refrigerated)
    assert(serpent.line(base,{sortkeys=true}) == serpent.line(variant,{sortkeys=true}),
        "Script blueprint configuration differs from upstream: " .. ordinary.family
            .. " base=" .. serpent.line(base) .. " variant=" .. serpent.line(variant))
    -- If the ordinary engine path restored a configured field, require its
    -- exact value; otherwise report the omission without claiming coverage.
    if base.bar ~= false and base.bar == 3 then assert(variant.bar == 3) end
    if base.filter1 then
        assert(base.filter1.name == item and base.filter1.quality == "rare"
            and base.filter1.comparator == "=","Ordinary blueprint altered configured filter 1")
    end
    if base.filter2 then
        assert(base.filter2.name == "iron-plate" and base.filter2.quality == "normal"
            and base.filter2.comparator == "=","Ordinary blueprint altered configured filter 2")
    end
    if base.request1 then
        assert(base.request1.name == item and base.request1.quality == "rare"
            and base.request1.min == 11 and base.request1.max == 11)
    end
    if base.request2 then
        assert(base.request2.name == "iron-plate" and base.request2.quality == "normal"
            and base.request2.min == 23 and base.request2.max == 23)
    end
    log("TD-LIFECYCLE script blueprint configuration parity PASS: " .. ordinary.family
        .. " restored=" .. serpent.line(base))
end

-- Death can intentionally destroy inventory in the ordinary game. Compare
-- exact survivors against upstream rather than assuming death equals mining.
local function populated_death(record)
    local stack = check_inventory_configuration(record)
    local deadline = stack.spoil_tick
    local surface = record.owner.surface
    assert(record.owner.die(),"Populated depot death failed")
    assert(not record.depot.valid and not record.cargo.valid and not td("get_depot_info",record.unit),
        "Populated depot death stranded registration or companion")
    local p = record.parts
    if record.family == "supply" then assert(not p.condition.valid)
    else assert(not p.declaration.valid and not p.drone.valid) end
    local total = 0
    local position = record.position
    for _,entity in pairs(surface.find_entities_filtered{type="item-entity",
        area={{position.x-5,position.y-5},{position.x+5,position.y+5}}}) do
        local spilled = entity.stack
        if spilled.valid_for_read and spilled.name == item then
            assert(spilled.quality.name == "rare" and spilled.spoil_tick == deadline,
                "Populated death changed surviving cargo freshness or quality")
            total = total+spilled.count
        end
    end
    assert(total <= 7,"Populated death duplicated cargo")
    return total
end

function lifecycle.observe_configuration(state)
    if game.tick < state.due then return false end
    for _,pair in ipairs(state.records) do
        local ordinary,refrigerated = pair[1],pair[2]
        local a,b = check_configuration_owner(ordinary),check_configuration_owner(refrigerated)
        assert(a.connected and b.connected,"Depot disconnected after restoring orientation")
        local base,variant = check_inventory_configuration(ordinary),check_inventory_configuration(refrigerated)
        assert(base.spoil_tick == ordinary.deadline,"Ordinary depot gained preservation")
        assert(variant.spoil_tick > refrigerated.deadline,"Configured refrigerated depot stopped preserving")
        log("TD-LIFECYCLE inventory configuration PASS: " .. ordinary.family
            .. " bar=" .. tostring(ordinary.bar_supported) .. " filters=" .. tostring(ordinary.filters_supported))
        compare_blueprint_configuration(ordinary,refrigerated)
        local base_count,variant_count = populated_death(ordinary),populated_death(refrigerated)
        assert(base_count == variant_count,"Populated death cargo outcome differs from upstream: " .. ordinary.family)
        log("TD-LIFECYCLE populated death PASS: " .. ordinary.family .. " survivors=" .. base_count)
    end
    assert(game.delete_surface(game.get_surface(state.surface_index)))
    return true
end

return lifecycle
