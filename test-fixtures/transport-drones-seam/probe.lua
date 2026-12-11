-- The upstream family registry loads this adapter; use the exact 2.1.14 map shapes.
local upstream = "__Transport_Drones_Continued_Fixed__/"
local maps = require(upstream .. "shared")

-- Test-only observer: read actual owned companion references, not a spatial
-- search (non-selectable and collisionless entities can be omitted).
-- Resolve the lifecycle lazily: the family registry is loading now.
if not remote.interfaces["pycc-seam-observe"] then
    remote.add_interface("pycc-seam-observe", {
        companions = function(index)
            local lifecycle = require(upstream .. "script/depot_lifecycle")
            local depot = assert(lifecycle.get_depot_by_index(tostring(index)), "Missing owned depot " .. tostring(index))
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
