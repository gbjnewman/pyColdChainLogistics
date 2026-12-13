-- The upstream family registry loads this adapter; use the exact 2.1.14 map shapes.
local upstream = "__Transport_Drones_Continued_Fixed__/"
local maps = require(upstream .. "shared")
local libraries = {}
local native_drone = require(upstream .. "script/transport_drone")
-- This adapter executes in the integration mod's control environment. Supply
-- the globals the upstream modules normally receive from their own entrypoint.
shared = maps
util = require("__core__.lualib.util")
local function test_log(level,format_string,...)
    local ok,message=pcall(string.format,format_string,...)
    log("TD-SEAM upstream "..level..": "..(ok and message or tostring(format_string)))
end
drone_log=drone_log or setmetatable({}, {__index=function(_,level)
    return function(format_string,...) test_log(level,format_string,...) end
end})
local depot_mixins = require(upstream .. "script/depot_mixins")
local depot_front = require(upstream .. "script/depot_front")

local function companion_creation_failure_probes()
    local function fake_entity(name,outcomes)
        local calls,created=0,{}
        local surface={name="pycc-failure-injection"}
        surface.create_entity=function(args)
            calls=calls+1
            if not outcomes[calls] then return nil end
            local entity={name=args.name,destructible=true}
            created[#created+1]=entity
            return entity
        end
        return {name=name,surface=surface,position={x=4,y=6},
            force=game.forces.player,quality={level=0}},created,function() return calls end
    end
    local function item_case(outcomes,expect_declaration,expect_stock,label)
        local entity,created,calls=fake_entity("request-depot-item",outcomes)
        local declaration,stock=depot_mixins.create_item_depot_chests(entity)
        assert(calls()==2,"Item companion helper did not attempt both creations: "..label)
        assert((declaration~=nil)==expect_declaration and (stock~=nil)==expect_stock,
            "Unexpected partial companion result: "..label)
        if declaration then assert(not declaration.destructible) end
        if stock then assert(not stock.destructible) end
        assert(#created==(expect_declaration and 1 or 0)+(expect_stock and 1 or 0))
    end
    item_case({true,true},true,true,"both-created")
    item_case({true,false},true,false,"stock-fails")
    item_case({false,true},false,true,"declaration-fails")
    item_case({false,false},false,false,"both-fail")

    local function cleanup_case(has_declaration,has_stock)
        local function companion()
            local entity={valid=true}
            entity.destroy=function() entity.valid=false end
            entity.get_inventory=function() return {} end
            return entity
        end
        local declaration=has_declaration and companion() or nil
        local stock=has_stock and companion() or nil
        local depot={declaration_chest=declaration,stock_chest=stock,
            output_inventory={},_declared_lines={},_declared_lines_from={},
            _decl_sections={},_decl_sections_from={}}
        depot_mixins.destroy_item_depot_chests(depot,{})
        assert(not declaration or not declaration.valid,"Partial declaration companion was stranded")
        assert(not stock or not stock.valid,"Partial stock companion was stranded")
        assert(depot.declaration_chest==nil and depot.stock_chest==nil
            and depot.output_inventory==nil and depot._declared_lines==nil
            and depot._declared_lines_from==nil and depot._decl_sections==nil
            and depot._decl_sections_from==nil,"Partial companion caches were not cleared")
    end
    cleanup_case(true,false)
    cleanup_case(false,true)
    cleanup_case(true,true)

    local missing,_,missing_calls=fake_entity("pycc-unmapped-request",{})
    local declaration,stock=depot_mixins.create_item_depot_chests(missing)
    assert(not declaration and not stock and missing_calls()==0,
        "Unmapped depot unexpectedly attempted companion creation")

    local drone,_,drone_calls=fake_entity("request-depot-item",{})
    local ok=pcall(depot_mixins.create_drone_chest,drone)
    assert(not ok and drone_calls()==1,
        "Failed drone companion creation did not fail before registration")

    local function front_failure(name,label)
        local surface={find_entities_filtered=function() return {} end,
            create_entity=function() return nil end}
        local built={name=name,surface=surface,position={x=8,y=9},
            direction=defines.direction.north,force=game.forces.player,
            last_user=nil,quality={level=0}}
        local created,reason=pcall(depot_front.pair_for,built)
        assert(not created and tostring(reason):find("could not create",1,true),
            "Fronted depot "..label.." failure was not explicit")
    end
    front_failure("supply-depot-chest","chest-first")
    front_failure("supply-depot-machine","machine-first")
    log("TD-PLAYER upstream companion creation failure branches PASS (injected surface failures)")
end


local function log_map(label, values)
    for level, name in pairs(values or {}) do
        log("TD-SOURCE map " .. label .. " quality=" .. tostring(level)
            .. " name=" .. tostring(name))
    end
end

log_map("supply-front-chest", maps.chest_front_name["supply-depot-machine"])
log_map("request-stock-chest", maps.item_depot_chests["request-depot-item"].stock)
for chest, level in pairs(maps.chest_front_level) do
    if chest:match("^supply%-depot%-chest") then
        log("TD-SOURCE map supply-front-level chest=" .. chest .. " quality=" .. tostring(level))
    end
end

-- Test-only observer: read actual owned companion references, not a spatial
-- search (non-selectable and collisionless entities can be omitted).
-- Use the family library callback injected by the upstream lifecycle after
-- registration. Factorio only permits require during control-stage parsing.
if not remote.interfaces["pycc-seam-observe"] then
    remote.add_interface("pycc-seam-observe", {
        -- Test-only snapshot of the actual upstream drone payload; no
        -- mutation and no production polling. The requester uniquely owns
        -- a single drone in each generated native route.
        cargo_for_request = function(unit)
            for _, drone in pairs(native_drone.get_all_drones()) do
                local requester = drone.request_depot
                if requester and requester.entity and requester.entity.valid
                    and requester.entity.unit_number == unit and drone.held_item then
                    return {
                        name = drone.held_item,
                        count = drone.held_count,
                        quality = drone.held_quality or "normal",
                        spoil_percent = drone.held_spoil_percent or 0,
                        target = drone.target_depot and drone.target_depot.entity.valid
                            and drone.target_depot.entity.unit_number or nil,
                        reserved_key = drone.items_reserved_key,
                        transit = drone.pycc_transit,
                        index = drone.index,
                    }
                end
            end
        end,
        reservations = function(index)
            local depot = assert(libraries.supply_depot.get_depot(tostring(index)))
            return depot.items_on_the_way or {}
        end,
        companion_creation_failure_probes = companion_creation_failure_probes,
        blueprint_setup = function(player_index, stack)
            -- Factorio only permits require during control-stage parsing.
            -- The upstream control entrypoint has already loaded this module
            -- by the time the scenario invokes the remote interface.
            local blueprint_tags =
                package.loaded[upstream .. "script/depot_lifecycle/blueprint_tags"]
                or package.loaded["script/depot_lifecycle/blueprint_tags"]
            assert(type(blueprint_tags)=="table"
                and type(blueprint_tags.on_player_setup_blueprint)=="function",
                "Upstream blueprint tag module was not loaded during control parsing")
            return blueprint_tags.on_player_setup_blueprint({
                player_index = player_index,
                stack = stack,
            })
        end,
        blueprint_tags = function(index)
            local depot = assert(libraries.supply_depot.get_depot(tostring(index)))
            return assert(depot:save_to_blueprint_tags())
        end,
        companions = function(index)
            local lib = assert(libraries.supply_depot, "Supply library not loaded")
            assert(type(lib.get_depot) == "function", "Lifecycle dependency was not injected")
            local depot = assert(lib.get_depot(tostring(index)), "Missing owned depot " .. tostring(index))
            return {
                entity = depot.entity, assembler = depot.assembler,
                declaration = depot.declaration_chest, stock = depot.stock_chest,
                drone = depot.drone_chest, condition = depot.condition_chest,
            }
        end,
    })
end

return function(family)
    local library = require(upstream .. "script/depot_families/" .. family)
    libraries[family] = library
    for _, field in ipairs({"new", "update", "on_removed"}) do
        assert(type(library[field]) == "function", family .. " missing " .. field)
    end
    for _, field in ipairs({"corpse_offsets", "metatable"}) do
        assert(type(library[field]) == "table", family .. " missing " .. field)
    end
    if family == "supply_depot" then
        local machine, chest = "pycc-seam-supply-machine", "pycc-seam-supply-chest"
        assert(maps.chest_front_name["supply-depot-machine"][0] == "supply-depot-chest")
        assert(maps.chest_front_owner["supply-depot-chest"] == "supply-depot-machine")
        maps.chest_front_name[machine] = {[0] = chest}
        maps.chest_front_owner[chest] = machine
        maps.chest_front_level[chest] = 0
        maps.companion_family[machine] = "supply"
        maps.companion_family[chest] = "supply"
    else
        assert(family == "request_depot")
        local original = maps.item_depot_chests["request-depot-item"]
        assert(original.declaration == "request-depot-declaration-chest")
        assert(original.stock[0] == "request-depot-stock-chest")
        maps.item_depot_chests["pycc-seam-request"] = {
            declaration = original.declaration,
            stock = {[0] = "pycc-seam-request-stock"},
        }
        maps.companion_family["pycc-seam-request"] = "request"
        maps.requester_depot_names["pycc-seam-request"] = true
    end
    -- Observing actual upstream-created companions is the identity test, not
    -- comparing repeated require calls made by the adapter.
    log("TD-SEAM adapter PASS: " .. family)
    return library
end
