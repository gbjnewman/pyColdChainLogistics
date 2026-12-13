-- The upstream family registry loads this adapter; use the exact 2.1.14 map shapes.
local upstream = "__Transport_Drones_Continued_Fixed__/"
local maps = require(upstream .. "shared")
local libraries = {}
local native_drone = require(upstream .. "script/transport_drone")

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
