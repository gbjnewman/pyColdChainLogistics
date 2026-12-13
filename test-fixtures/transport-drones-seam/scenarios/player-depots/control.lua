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
    local inv=record.cargo.get_inventory(defines.inventory.chest)
    local host=record.family=="supply" and record.companions.condition or record.companions.declaration
    local behavior=host.get_or_create_control_behavior()
    if write then
        inv.set_bar(3)
        assert(inv.set_filter(1,{name=item,quality="rare",comparator="="}))
        assert(inv.set_filter(2,{name="iron-plate",quality="normal",comparator="="}))
        behavior.circuit_condition={first_signal={type="virtual",name="signal-A"},comparator=">",constant=12}
        behavior.circuit_condition_enabled=true
        if record.family=="request" then
            local sections=host.get_logistic_sections()
            local section=sections.get_section(1) or sections.add_section()
            section.set_slot(1,{value={type="item",name=item,quality="rare",comparator="="},min=11,max=11})
            section.set_slot(2,{value={type="item",name="iron-plate",quality="normal",comparator="="},min=23,max=23})
        end
    end
    local result={bar=inv.get_bar(),condition_enabled=behavior.circuit_condition_enabled,
        condition=behavior.circuit_condition}
    for i=1,2 do result["filter"..i]=inv.get_filter(i) or false end
    if record.family=="request" then
        local section=host.get_logistic_sections().get_section(1)
        for i=1,2 do result["request"..i]=section and section.get_slot(i) or false end
    end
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
    -- build_blueprint skips uncharted chunks when skip_fog_of_war=true.
    -- Include both the vanilla baseline and depot destination regions.
    player.force.chart(destination,{{20,-8},{144,24}})
    state.cleanup_surfaces[#state.cleanup_surfaces+1]=destination

    -- Prove the engine blueprint build path independently with a vanilla
    -- placeable entity before attributing a failure to depot prototypes.
    local baseline_tiles={}
    for x=20,44 do for y=16,24 do
        baseline_tiles[#baseline_tiles+1]={name="grass-1",position={x,y}}
    end end
    destination.set_tiles(baseline_tiles,false,false,false,true)
    local baseline_source=assert(destination.create_entity{
        name="steel-chest",position={24,20},force=player.force,
    },"Could not create vanilla blueprint baseline source")
    local baseline=player.cursor_stack
    assert(baseline and baseline.valid)
    baseline.clear()
    assert(baseline.set_stack{name="blueprint",count=1})
    local baseline_mapping=baseline.create_blueprint{
        surface=destination,force=player.force,area={{23,19},{25,21}},
    }
    assert(baseline.is_blueprint_setup() and next(baseline_mapping),
        "Vanilla blueprint baseline capture failed")
    for _,cost in pairs(baseline.cost_to_build) do
        assert(player.insert{name=cost.name,count=cost.count,
            quality=cost.quality and cost.quality.name or "normal"}==cost.count,
            "Could not provide vanilla blueprint baseline cost")
    end
    assert(player.teleport({40,25},destination),
        "Could not place player on vanilla blueprint destination surface")
    local baseline_can_place=destination.can_place_entity{
        name="steel-chest",position={40,20},force=player.force,
    }
    log("TD-PLAYER vanilla blueprint placement check: can-place="
        ..tostring(baseline_can_place).." tile="..destination.get_tile({40,20}).name
        .." force="..player.force.name.." surface="..destination.name)
    assert(baseline_can_place,"Vanilla blueprint target is not placeable")
    local baseline_position={x=40,y=20}
    assert(player.can_build_from_cursor{
        position=baseline_position,build_mode=defines.build_mode.forced,skip_fog_of_war=true,
    },"Player cannot build the vanilla blueprint at the baseline position")
    player.build_from_cursor{
        position=baseline_position,build_mode=defines.build_mode.forced,skip_fog_of_war=true,
    }
    local baseline_ghosts=destination.find_entities_filtered{
        type="entity-ghost",ghost_name="steel-chest",
        area={{36,16},{48,28}},
    }
    local baseline_entities={}
    for _,entity in pairs(destination.find_entities_filtered{area={{36,16},{48,28}}}) do
        baseline_entities[#baseline_entities+1]={name=entity.name,type=entity.type,
            ghost_name=entity.ghost_name,position=entity.position}
    end
    log("TD-PLAYER vanilla blueprint baseline: entries="..baseline.get_blueprint_entity_count()
        .." ghosts="..#baseline_ghosts.." cursor="..tostring(player.cursor_stack.valid_for_read)
        .." cursor-name="..tostring(player.cursor_stack.name)
        .." cursor-blueprint="..tostring(player.is_cursor_blueprint())
        .." cursor-empty="..tostring(player.is_cursor_empty())
        .." entities="..serpent.line(baseline_entities))
    assert(#baseline_ghosts==1,"Vanilla player blueprint placement did not create one chest ghost")
    for _,ghost in pairs(baseline_ghosts) do
        if ghost.valid then ghost.destroy() end
    end
    baseline_source.destroy()
    baseline.clear()
    log("TD-PLAYER vanilla blueprint build PASS")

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
        local entries=assert(blueprint.get_blueprint_entities())
        local depot_entry,tagged
        tagged=0
        for _,entry in pairs(entries) do
            if entry.name==source.depot.name then depot_entry=entry end
        end
        assert(depot_entry,"Blueprint did not contain its depot entity")
        -- Invoke the pinned upstream callback with the actual player index and
        -- LuaItemStack. The callback performs depot resolution and writes tags.
        remote.call("pycc-seam-observe","blueprint_setup",player.index,blueprint)
        -- The upstream callback can strip hidden companion entities and
        -- rewrite the blueprint entity array. Read back the engine's new
        -- array rather than retaining stale entity numbers from capture.
        entries=assert(blueprint.get_blueprint_entities())
        depot_entry=nil
        for _,entry in pairs(entries) do
            if entry.name==source.depot.name then depot_entry=entry end
            local tags=blueprint.get_blueprint_entity_tag(entry.entity_number,"transport_depot_tags")
            if tags then
                assert(serpent.line(tags,{sortkeys=true})==serpent.line(expected_tags,{sortkeys=true}),
                    "Upstream blueprint callback serialized different depot settings")
                tagged=tagged+1
            end
        end
        assert(depot_entry and tagged>0,
            "Upstream blueprint callback did not retain and tag the selected depot")
        log("TD-PLAYER blueprint tag payload PASS: "..source.family
            .." tier="..source.tier.." tagged-entities="..tagged)

        local origin={x=56+(i-1)*22,y=0}
        local costs=blueprint.cost_to_build
        local player_inventory=assert(player.get_main_inventory())
        player_inventory.clear()
        for _,cost in pairs(costs) do
            local quality=cost.quality and cost.quality.name or "normal"
            assert(player.insert{name=cost.name,count=cost.count,quality=quality}==cost.count,
                "Could not provide blueprint build cost: "..cost.name)
        end
        local expected_position={x=origin.x+depot_entry.position.x,
            y=origin.y+depot_entry.position.y}
        -- The native depot placement requires the road tiles used by the
        -- genuine player-placement cases. Lay them before blueprint building.
        local road_tiles={}
        for x=math.floor(expected_position.x)-5,math.ceil(expected_position.x)+5 do
            for dy=-4,-2 do
                road_tiles[#road_tiles+1]={name="transport-drone-road",
                    position={x,math.floor(expected_position.y)+dy}}
            end
        end
        destination.set_tiles(road_tiles,false,false,false,true)
        local can_place=destination.can_place_entity{
            name=source.depot.name,position=expected_position,
            direction=source.depot.direction,force=player.force,
        }
        log("TD-PLAYER blueprint build attempt: "..source.family.." tier="..source.tier
            .." origin="..serpent.line(origin).." depot="..serpent.line(expected_position)
            .." costs="..serpent.line(costs).." can-place="..tostring(can_place)
            .." entities="..serpent.line(entries))
        assert(player.teleport({expected_position.x,expected_position.y+5},destination))
        state.operation={x=expected_position.x,y=expected_position.y,surface_index=destination.index}
        state.events={}
        state.blueprint_building=true
        state.blueprint_tagged_builds=0
        local build_position={x=origin.x,y=origin.y}
        local can_build=player.can_build_from_cursor{
            position=build_position,build_mode=defines.build_mode.forced,skip_fog_of_war=true,
        }
        log("TD-PLAYER blueprint build attempt: "..source.family.." tier="..source.tier
            .." can-build="..tostring(can_build).." events="..serpent.line(state.events))
        assert(can_build,"Player cannot place the depot blueprint: "..source.family.." tier="..source.tier)
        player.build_from_cursor{
            position=build_position,build_mode=defines.build_mode.forced,skip_fog_of_war=true,
        }
        local built=destination.find_entities_filtered{
            type="entity-ghost",
            area={{origin.x-2,origin.y-2},{origin.x+20,origin.y+10}},
        }
        log("TD-PLAYER blueprint build result: ghosts="..#built
            .." events="..serpent.line(state.events)
            .." tagged-builds="..tostring(state.blueprint_tagged_builds))
        local depot_ghost
        for _,ghost in pairs(built) do
            if ghost.valid and ghost.ghost_name==source.depot.name then depot_ghost=ghost end
        end
        assert(depot_ghost,"Blueprint build omitted the depot ghost")
        local depot_position=depot_ghost.position
        state.operation={x=depot_position.x,y=depot_position.y,surface_index=destination.index}
        assert(player.teleport({depot_position.x,depot_position.y+5},destination))
        state.operation={x=depot_position.x,y=depot_position.y,surface_index=destination.index}
        state.events={}
        state.blueprint_building=true
        state.blueprint_tagged_builds=0
        local revived,tagged_ghosts=0,0
        for _,ghost in pairs(built) do
            if ghost.valid and ghost.type=="entity-ghost" then
                local tags=ghost.tags
                if tags and tags.transport_depot_tags then tagged_ghosts=tagged_ghosts+1 end
                local _,entity=ghost.revive{raise_revive=true}
                assert(entity and entity.valid,"Tagged blueprint ghost failed to revive")
                revived=revived+1
            end
        end
        state.blueprint_building=false
        log("TD-PLAYER blueprint build result: ghosts="..#built
            .." revived="..revived.." tagged-ghosts="..tagged_ghosts
            .." events="..serpent.line(state.events))
        assert(revived>0 and tagged_ghosts>0,
            "Engine did not revive tagged blueprint entities")

        local found=destination.find_entities_filtered{name=source.depot.name,
            area={{depot_position.x-6,depot_position.y-6},{depot_position.x+6,depot_position.y+6}}}
        assert(#found==1 and found[1].type~="entity-ghost",
            "Blueprint did not restore exactly one real depot")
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
            .." tier="..source.tier.." tagged-build-events="..state.blueprint_tagged_builds)
        blueprint.clear()
    end
    state.operation=nil
    state.blueprint_building=false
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
