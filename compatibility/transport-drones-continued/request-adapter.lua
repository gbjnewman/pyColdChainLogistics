local transport_drones = require("shared.transport-drones")
local upstream = "__Transport_Drones_Continued_Fixed__/"
local maps = require(upstream .. "shared")
local library = require(upstream .. "script/depot_families/request_depot")
local configured = false

-- See the supply adapter: Transport Drones invokes this function for each
-- registered request depot entity name.
return function(family)
    assert(family == "request_depot",
        "Unexpected Transport Drones family for refrigerated request adapter: " .. tostring(family))

    if not configured then
        local original = assert(maps.item_depot_chests["request-depot-item"],
            "Transport Drones 2.1.14 request depot mapping is missing")
        assert(maps.companion_family and maps.requester_depot_names,
            "Transport Drones 2.1.14 request depot maps are incomplete")

        for tier = 1, transport_drones.tier_count do
            local request = transport_drones.request[tier]
            assert(not maps.item_depot_chests[request.entity],
                "Transport Drones request depot mapping already exists: " .. request.entity)

            local stock_names = {}
            for _, quality in ipairs(transport_drones.qualities) do
                local stock = request.stock[quality.level]
                stock_names[quality.level] = stock
                maps.companion_family[stock] = "request"
            end

            maps.item_depot_chests[request.entity] = {
                declaration = original.declaration,
                stock = stock_names,
            }
            maps.companion_family[request.entity] = "request"
            maps.requester_depot_names[request.entity] = true
        end
        configured = true
    end

    return library
end
