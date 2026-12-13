-- Real LuaPlayer path, run by Factorio --test-scenario, not raised events.
local transport = require("__pyColdChainLogistics__/shared/transport-drones")
local item = "pycc-test-spoilable"


local function td(method,...)
    return remote.call("transport_drones",method,...)
end

local function parts(owner)
    return remote.call("pycc-seam-observe","companions",owner.unit_number)
end

local function record_event(event,key)
    local state = storage.player_depot_test
    if not state or event.player_index ~= state.player_index then return end
    local entity = event.entity
    local operation = state.operation
    if not operation then return end
    local expected_surface = operation.surface_index or state.surface_index
    if not entity or not entity.valid or entity.surface.index ~= expected_surface then return end
    local pos = entity.position
    log("TD-PLAYER event: " .. key .. " " .. entity.name .. " at " .. serpent.line(pos)
        .. " expected=" .. serpent.line(operation))
    -- Player placement snaps odd-sized prototypes to the tile grid.
    -- Match the operation's local area, then require the actual built entity.
    if math.abs(pos.x-operation.x)>1 or math.abs(pos.y-(operation.y or 0))>1 then return end
    state.events[key] = (state.events[key] or 0)+1
    if key=="build" and state.blueprint_building and event.tags
        and event.tags.transport_depot_tags then
        state.blueprint_tagged_builds=(state.blueprint_tagged_builds or 0)+1
    end
end

script.on_event(defines.events.on_built_entity,function(e) record_event(e,"build") end)
script.on_event(defines.events.on_pre_player_mined_item,function(e) record_event(e,"pre_mine") end)
script.on_event(defines.events.on_player_mined_entity,function(e) record_event(e,"mine") end)
script.on_event(defines.events.on_player_rotated_entity,function(e) record_event(e,"rotate") end)
script.on_event(defines.events.on_player_flipped_entity,function(e) record_event(e,"flip") end)
script.on_event(defines.events.on_entity_settings_pasted,function(e)
    local state=storage.player_depot_test
    if state and e.player_index==state.player_index and state.paste_target==e.destination then
        assert(e.source==state.paste_source,"Settings paste source changed")
        state.paste_events=(state.paste_events or 0)+1
    end
end)

local function setup(player)
    assert(settings.startup["pycc-seam-player-scenario"].value,
        "Player scenario requires its isolated fixture profile")
    assert(#td("get_all_depots")==0,"Player scenario started with unrelated depot registrations")
    log("TD-PLAYER scenario mode: " .. settings.startup["pycc-transport-drones-transit-spoilage"].value)
    local surface = game.create_surface("pycc-real-player")
    surface.request_to_generate_chunks({72,0},5)
    surface.force_generate_chunk_requests()
    for _,entity in pairs(surface.find_entities_filtered{area={{-12,-12},{144,12}}}) do
        if entity.valid then entity.destroy() end
    end
    local tiles = {}
    for x=-12,144 do for y=-12,12 do
        tiles[#tiles+1] = {name=y>=-4 and y<=-2 and "transport-drone-road" or "grass-1",position={x,y}}
    end end
    surface.set_tiles(tiles,false,false,false,true)
    assert(player.character and player.character.valid,"Test scenario needs a real character")
    assert(player.teleport({0,5},surface))
    player.force.chart(surface,{{-12,-12},{144,12}})
    local state = {player_index=player.index,surface_index=surface.index,
        phase="build",records={},events={},cleanup_surfaces={},started=game.tick}
    storage.player_depot_test = state
    return state
end

local function build_one(state,player,family,tier,x)
    local variant = transport[family][tier]
    local name = tier == 0 and (family=="supply" and "supply-depot-machine" or "request-depot-item")
        or (family=="supply" and variant.machine or variant.entity)
    local item_name = tier==0 and (family=="supply" and "supply-depot" or "request-depot-item")
        or variant.item
    state.operation,state.events = {x=x},{}
    assert(player.teleport({x,5}))
    assert(player.clear_cursor())
    assert(player.cursor_stack.set_stack{name=item_name,count=1})
    assert(player.can_build_from_cursor{position={x,0},direction=defines.direction.north})
    player.build_from_cursor{position={x,0},direction=defines.direction.north}
    local found = player.surface.find_entities_filtered{name=name,area={{x-1,-1},{x+1,1}}}
    log("TD-PLAYER placement result: " .. name .. " count=" .. #found
        .. " cursor=" .. tostring(player.cursor_stack.valid_for_read)
        .. " events=" .. serpent.line(state.events))
    assert((state.events.build or 0)>0,"Missing genuine player build event: " .. name)
    assert(not player.cursor_stack.valid_for_read,"Player placement did not consume depot item")
    assert(#found==1,"Player placement did not create exactly one depot")
    local depot = found[1]
    local position = depot.position
    local cargo,p
    if family=="supply" then
        cargo = assert(player.surface.find_entity(tier==0 and "supply-depot-chest" or variant.chests[0],position))
        p = parts(cargo)
        assert(p.entity==cargo and p.assembler==depot and p.condition.valid)
    else
        p = parts(depot)
        cargo = p.stock
        assert(p.entity==depot and cargo.valid and p.declaration.valid and p.drone.valid)
    end
    local owner = family=="supply" and cargo or depot
    local info = assert(td("get_depot_info",owner.unit_number))
    assert(info.entity==owner and info.connected and info.network_id)
    local stack = cargo.get_inventory(defines.inventory.chest)[1]
    assert(stack.set_stack{name=item,count=7,quality="rare"})
    stack.spoil_tick = game.tick+20000
    return {family=family,tier=tier,x=position.x,y=position.y,item_name=item_name,depot=depot,cargo=cargo,
        owner=owner,unit=owner.unit_number,companions=p,deadline=stack.spoil_tick}
end

local function check_owner(record)
    assert(record.depot.valid and record.cargo.valid and record.owner.valid)
    local p = parts(record.owner)
    if record.family=="supply" then
        assert(p.entity==record.cargo and p.assembler==record.depot and p.condition==record.companions.condition)
    else
        assert(p.entity==record.depot and p.stock==record.cargo and p.declaration==record.companions.declaration
            and p.drone==record.companions.drone)
    end
    local info = assert(td("get_depot_info",record.unit))
    assert(info.entity==record.owner)
    return info
end

local function orient(state,player,record)
    state.operation,state.events = {x=record.x,y=record.y},{}
    local owner=record.owner
    local dir,mirror=owner.direction,owner.mirroring
    assert(owner.rotate{by_player=player},"Player-associated rotate failed")
    assert((state.events.rotate or 0)>0,"Missing native player rotation event")
    check_owner(record)
    assert(owner.rotate{by_player=player,reverse=true})
    assert(owner.direction==dir)
    assert(owner.flip{horizontal=true,by_player=player},"Player-associated flip failed")
    assert((state.events.flip or 0)>0,"Missing native player flip event")
    check_owner(record)
    assert(owner.flip{horizontal=true,by_player=player})
    assert(owner.direction==dir and owner.mirroring==mirror)
    assert(check_owner(record).connected)
end

-- Use the native player-associated paste event, without raising it ourselves.
-- The blueprint serializer is the upstream method, not a fixture encoding.
local function configuration(record, write)
    local host=record.family=="supply" and record.companions.condition or record.companions.declaration
    local behavior=host.get_or_create_control_behavior()
    local result={}
    if record.family=="supply" then
        local inv=record.cargo.get_inventory(defines.inventory.chest)
        if write then
            inv.set_bar(3)
            assert(inv.set_filter(1,{name=item,quality="rare",comparator="="}))
            assert(inv.set_filter(2,{name="iron-plate",quality="normal",comparator="="}))
            behavior.circuit_condition={first_signal={type="virtual",name="signal-A"},comparator=">",constant=12}
            behavior.circuit_condition_enabled=true
        end
        result.bar=inv.get_bar()
        for i=1,2 do result["filter"..i]=inv.get_filter(i) or false end
    else
        if write then
            behavior.circuit_condition={first_signal={type="virtual",name="signal-A"},comparator=">",constant=12}
            behavior.circuit_condition_enabled=true
            local sections=host.get_logistic_sections()
            local section=sections.get_section(1) or sections.add_section()
            -- Transport Drones request declarations persist minimum quantities;
            -- max bounds are not part of its request-section tag contract.
            section.set_slot(1,{value={type="item",name=item,quality="rare",comparator="="},min=11})
            section.set_slot(2,{value={type="item",name="iron-plate",quality="normal",comparator="="},min=23})
        end
        local section=host.get_logistic_sections().get_section(1)
        for i=1,2 do result["request"..i]=section and section.get_slot(i) or false end
    end
    result.condition_enabled=behavior.circuit_condition_enabled
    result.condition=behavior.circuit_condition
    return result
end

local function compare_configuration(a,b,label)
    assert(serpent.line(a,{sortkeys=true})==serpent.line(b,{sortkeys=true}),
        label.." base="..serpent.line(a).." variant="..serpent.line(b))
end

local function paste_configuration(state,player,source,target)
    local expected=configuration(source,true)
    local original=configuration(target,false)
    assert(serpent.line(expected,{sortkeys=true})~=serpent.line(original,{sortkeys=true}),
        "Settings paste fixture did not configure distinct source and target")
    local tags=remote.call("pycc-seam-observe","blueprint_tags",source.unit)
    assert(type(tags)=="table" and next(tags),"Upstream returned no configured blueprint tags")
    log("TD-PLAYER native serialized tags: "..source.family.." tier="..source.tier.." "..serpent.line(tags))
    state.paste_source,state.paste_target=source.owner,target.owner
    state.paste_events=0
    target.owner.copy_settings(source.owner,player)
    assert(state.paste_events==1,"Expected genuine player-associated settings-pasted event")
    state.paste_source,state.paste_target=nil,nil
    assert(check_owner(target).connected)
    local stack=target.cargo.get_inventory(defines.inventory.chest)[1]
    assert(stack.valid_for_read and stack.name==item and stack.count==7 and stack.quality.name=="rare"
        and stack.spoil_tick==target.deadline,"Settings paste changed live cargo")
    local observed=configuration(target,false)
    log("TD-PLAYER settings paste PASS: "..source.family.." tier="..source.tier
        .." restored="..serpent.line(observed))
    return expected,observed,tags
end

local function check_settings_pairs(state,player)
    local initial=#state.records
    local results={}
    for i=1,initial do
        local source=state.records[i]
        local target=build_one(state,player,source.family,source.tier,48+(i-1)*12)
        local expected,observed,tags=paste_configuration(state,player,source,target)
        state.records[#state.records+1]=target
        if source.tier==0 then
            results[source.family]={expected=expected,observed=observed,tags=tags}
        else
            local base=assert(results[source.family])
            compare_configuration(base.expected,expected,"Configured source differs by tier")
            compare_configuration(base.observed,observed,"Settings paste differs by tier")
            compare_configuration(base.tags,tags,"Native serialized blueprint tags differ by tier")
        end
    end
    log("TD-PLAYER settings paste and native tag parity PASS")
end

local function blueprint_configuration_roundtrip(state,player,sources)
    local destination=game.create_surface("pycc-blueprint-roundtrip")
    destination.request_to_generate_chunks({96,0},5)
    destination.force_generate_chunk_requests()
    local tiles={}
    for x=48,144 do for y=-8,8 do
        tiles[#tiles+1]={name="grass-1",position={x,y}}
    end end
    destination.set_tiles(tiles,false,false,false,true)
    state.cleanup_surfaces[#state.cleanup_surfaces+1]=destination

    for i,source in ipairs(sources) do
        assert(player.teleport({source.x,5},source.depot.surface))
        local blueprint=player.cursor_stack
        assert(blueprint and blueprint.valid)
        blueprint.clear()
        assert(blueprint.set_stack{name="blueprint",count=1})
        local area={{source.x-5,source.y-3},{source.x+5,source.y+3}}
        local mapping=blueprint.create_blueprint{surface=source.depot.surface,
            force=source.depot.force,area=area}
        assert(blueprint.is_blueprint_setup() and next(mapping),
            "Engine blueprint capture failed: "..source.family.." tier="..source.tier)
        local expected_tags=remote.call("pycc-seam-observe","blueprint_tags",source.unit)
        assert(type(expected_tags)=="table" and next(expected_tags),
            "Upstream depot tag serializer returned no data")

        -- Invoke the pinned upstream setup callback with the real player and
        -- real blueprint stack. GUI drag selection is unavailable headlessly.
        remote.call("pycc-seam-observe","blueprint_setup",player.index,blueprint)
        local entries=assert(blueprint.get_blueprint_entities())
        local depot_entry,tagged_entry,serialized_tags
        local tagged=0
        for _,entry in pairs(entries) do
            if entry.name==source.depot.name then depot_entry=entry end
            local tags=blueprint.get_blueprint_entity_tag(entry.entity_number,"transport_depot_tags")
            if tags then
                assert(serpent.line(tags,{sortkeys=true})==serpent.line(expected_tags,{sortkeys=true}),
                    "Upstream blueprint callback serialized different depot settings")
                tagged=tagged+1
                tagged_entry,serialized_tags=entry,tags
            end
        end
        assert(depot_entry and tagged_entry and tagged>0,
            "Upstream blueprint callback did not retain and tag the selected depot")
        log("TD-PLAYER blueprint setup callback PASS: "..source.family
            .." tier="..source.tier.." tagged-entities="..tagged)

        -- The headless test runner cannot perform the GUI blueprint placement
        -- gesture. Exercise the engine's real tagged-ghost/revival lifecycle
        -- using the exact tag payload produced by the upstream callback.
        local origin={x=56+(i-1)*22,y=0}
        local target_position={x=origin.x+tagged_entry.position.x,
            y=origin.y+tagged_entry.position.y}
        local road_tiles={}
        for x=math.floor(target_position.x)-5,math.ceil(target_position.x)+5 do
            for dy=-4,-2 do
                road_tiles[#road_tiles+1]={name="transport-drone-road",
                    position={x,math.floor(target_position.y)+dy}}
            end
        end
        destination.set_tiles(road_tiles,false,false,false,true)
        -- Generated chunks contain trees/resources even after their tiles are
        -- replaced. Keep the synthetic blueprint destination deterministic
        -- and free of unrelated map entities before testing ghost revival.
        local removed_obstacles=0
        for _,entity in pairs(destination.find_entities_filtered{
            area={{target_position.x-6,target_position.y-6},
                {target_position.x+6,target_position.y+6}},
        }) do
            if entity.valid then
                entity.destroy()
                removed_obstacles=removed_obstacles+1
            end
        end
        log("TD-PLAYER blueprint destination cleared: "..source.family
            .." tier="..source.tier.." removed-entities="..removed_obstacles)
        local direction=tagged_entry.direction or defines.direction.north
        local mirror=tagged_entry.mirror or false
        local quality=tagged_entry.quality
            or (source.depot.quality and source.depot.quality.name) or "normal"
        local can_place=destination.can_place_entity{
            name=tagged_entry.name,position=target_position,
            direction=direction,force=player.force,
            build_check_type=defines.build_check_type.ghost_revive,
        }
        local can_manual=destination.can_place_entity{
            name=tagged_entry.name,position=target_position,
            direction=direction,force=player.force,
            build_check_type=defines.build_check_type.manual,
        }
        local can_script=destination.can_place_entity{
            name=tagged_entry.name,position=target_position,
            direction=direction,force=player.force,
            build_check_type=defines.build_check_type.script,
        }
        local original_can_place=source.depot.surface.can_place_entity{
            name=source.depot.name,position=source.depot.position,
            direction=source.depot.direction,force=source.depot.force,
        }
        local nearby={}
        for _,entity in pairs(destination.find_entities_filtered{
            area={{target_position.x-3,target_position.y-3},{target_position.x+3,target_position.y+3}},
        }) do
            nearby[#nearby+1]={name=entity.name,type=entity.type,position=entity.position}
        end
        local tile_names={}
        for y=math.floor(target_position.y)-4,math.floor(target_position.y)+2 do
            tile_names[#tile_names+1]=destination.get_tile({math.floor(target_position.x),y}).name
        end
        log("TD-PLAYER blueprint entity placement: "..source.family.." tier="..source.tier
            .." metadata="..serpent.line(tagged_entry)
            .." source-direction="..tostring(source.depot.direction)
            .." source-mirror="..tostring(source.depot.mirroring)
            .." can-place="..tostring(can_place)
            .." manual="..tostring(can_manual).." script="..tostring(can_script)
            .." original="..tostring(original_can_place)
            .." tiles="..serpent.line(tile_names).." nearby="..serpent.line(nearby))
        local ghost=assert(destination.create_entity{
            name="entity-ghost",inner_name=tagged_entry.name,
            position=target_position,direction=direction,mirror=mirror,
            force=player.force,quality=quality,
            tags={transport_depot_tags=serialized_tags},
        },"Could not create tagged depot ghost from upstream blueprint payload")
        assert(ghost.type=="entity-ghost"
            and serpent.line(ghost.tags.transport_depot_tags,{sortkeys=true})
                ==serpent.line(expected_tags,{sortkeys=true}),
            "Engine did not retain the upstream blueprint tags on the ghost")
        local revive_ok,revived=ghost.revive{raise_revive=true}
        log("TD-PLAYER ghost revive result: "..source.family.." tier="..source.tier
            .." can-place="..tostring(can_place).." result="..tostring(revive_ok)
            .." entity="..tostring(revived).." position="..serpent.line(target_position))
        assert(revive_ok and revived and revived.valid,
            "Tagged blueprint ghost failed to revive: "..source.family.." tier="..source.tier)
        log("TD-PLAYER tagged blueprint ghost revival PASS: "..source.family
            .." tier="..source.tier.." entity="..tagged_entry.name)

        local found=destination.find_entities_filtered{name=source.depot.name,
            area={{target_position.x-6,target_position.y-6},{target_position.x+6,target_position.y+6}}}
        assert(#found==1 and found[1].type~="entity-ghost",
            "Tagged ghost revival did not restore exactly one real depot")
        local depot=found[1]
        local cargo,p
        if source.family=="supply" then
            cargo=assert(destination.find_entity(source.cargo.name,depot.position))
            p=parts(cargo)
            assert(p.assembler==depot and p.entity==cargo and p.condition.valid)
        else
            p=parts(depot)
            cargo=p.stock
            assert(p.entity==depot and cargo.valid and p.declaration.valid and p.drone.valid)
        end
        local owner=source.family=="supply" and cargo or depot
        local target={family=source.family,tier=source.tier,x=depot.position.x,y=depot.position.y,
            item_name=source.item_name,depot=depot,cargo=cargo,owner=owner,
            unit=owner.unit_number,companions=p}
        assert(check_owner(target).connected)
        local observed=configuration(target,false)
        local expected=configuration(source,false)
        compare_configuration(expected,observed,"Blueprint restoration changed depot settings")
        local stack=cargo.get_inventory(defines.inventory.chest)[1]
        assert(stack.set_stack{name=item,count=7,quality="rare"})
        stack.spoil_tick=game.tick+20000
        target.deadline=stack.spoil_tick
        state.records[#state.records+1]=target
        log("TD-PLAYER blueprint engine restoration PASS: "..source.family
            .." tier="..source.tier)
        blueprint.clear()
    end
    state.operation=nil
    log("TD-PLAYER blueprint configuration roundtrip PASS")
end

local function mine(state,player,record)
    state.operation,state.events={x=record.x,y=record.y,
        surface_index=record.depot.surface.index},{}
    assert(player.teleport({record.x,5},record.depot.surface))
    local inv=assert(player.get_main_inventory())
    inv.clear()
    local stack=record.cargo.get_inventory(defines.inventory.chest)[1]
    assert(stack.valid_for_read and stack.name==item and stack.count==7 and stack.quality.name=="rare")
    local deadline=stack.spoil_tick
    if record.tier==0 then assert(deadline==record.deadline)
    else assert(deadline>record.deadline,"Player-built depot did not preserve cargo") end
    assert(player.mine_entity(record.owner,true),"Real player mining failed: " .. record.item_name)
    assert((state.events.pre_mine or 0)>0,"Missing genuine pre-player mining event")
    assert(not record.owner.valid and not record.cargo.valid and not record.depot.valid
        and not td("get_depot_info",record.unit),"Player mining stranded depot")
    local p=record.companions
    if record.family=="supply" then assert(not p.condition.valid)
    else assert(not p.declaration.valid and not p.drone.valid) end
    assert(inv.get_item_count(record.item_name)==1,"Player mining returned wrong depot item")
    local total=0
    local function inspect(s)
        if s.valid_for_read and s.name==item then
            assert(s.quality.name=="rare" and s.spoil_tick==deadline,
                "Player mining changed cargo freshness or quality")
            total=total+s.count
        end
    end
    for i=1,#inv do inspect(inv[i]) end
    for _,ground in ipairs(player.surface.find_entities_filtered{type="item-entity",
        area={{record.x-5,-5},{record.x+5,5}}}) do inspect(ground.stack) end
    assert(total==7,"Player mining lost or duplicated cargo: "..record.item_name)
    log("TD-PLAYER mining PASS: "..record.family.." tier="..record.tier
        .." pre="..tostring(state.events.pre_mine).." completion="..tostring(state.events.mine))
end

script.on_event(defines.events.on_tick,function()
    local state=storage.player_depot_test
    if not state then
        local player=game.get_player(1)
        if not player then
            assert(game.tick<120,"No real player created by --test-scenario")
            return
        end
        if game.tick<5 then return end
        state=setup(player)
        for i,family in ipairs({"supply","request"}) do
            for j,tier in ipairs({0,2}) do
                local record=build_one(state,player,family,tier,(i-1)*24+(j-1)*12)
                orient(state,player,record)
                state.records[#state.records+1]=record
                log("TD-PLAYER build and orientation PASS: "..family.." tier="..tier)
            end
        end
        check_settings_pairs(state,player)
        remote.call("pycc-seam-observe","companion_creation_failure_probes")
        local sources={state.records[1],state.records[2],state.records[3],state.records[4]}
        blueprint_configuration_roundtrip(state,player,sources)
        state.due=game.tick+900
        state.phase="preserve"
        return
    end
    if game.tick<state.due then return end
    local player=assert(game.get_player(state.player_index))
    for _,record in ipairs(state.records) do mine(state,player,record) end
    assert(#td("get_all_depots")==0,"Player scenario stranded native depot registrations")
    assert(player.teleport({0,5},game.get_surface(state.surface_index)))
    for _,surface in ipairs(state.cleanup_surfaces) do
        if surface.valid then assert(game.delete_surface(surface)) end
    end
    log("TD-PLAYER real player lifecycle PASS")
    script.finish_test(true)
end)
