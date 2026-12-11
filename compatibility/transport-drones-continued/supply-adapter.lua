local transport_drones = require("shared.transport-drones")
local upstream = "__Transport_Drones_Continued_Fixed__/"
local maps = require(upstream .. "shared")
local library = require(upstream .. "script/depot_families/supply_depot")
local configured = false

-- Transport Drones' family registry calls each configured adapter with the
-- family key. The same adapter path is used for the machine and every quality
-- chest, so map all tiers once and return the existing upstream library.
return function(family)
    assert(family == "supply_depot",
        "Unexpected Transport Drones family for refrigerated supply adapter: " .. tostring(family))

    if not configured then
        assert(maps.chest_front_name and maps.chest_front_owner and maps.chest_front_level,
            "Transport Drones 2.1.14 supply depot maps are incomplete")
        assert(maps.companion_family, "Transport Drones 2.1.14 companion map is missing")

        for tier = 1, transport_drones.tier_count do
            local supply = transport_drones.supply[tier]
            assert(not maps.chest_front_name[supply.machine],
                "Transport Drones supply machine map already exists: " .. supply.machine)

            local chest_names = {}
            for _, quality in ipairs(transport_drones.qualities) do
                local chest = supply.chests[quality.level]
                assert(not maps.chest_front_owner[chest],
                    "Transport Drones supply chest owner already exists: " .. chest)
                chest_names[quality.level] = chest
                maps.chest_front_owner[chest] = supply.machine
                maps.chest_front_level[chest] = quality.level
                maps.companion_family[chest] = "supply"
            end

            maps.chest_front_name[supply.machine] = chest_names
            maps.companion_family[supply.machine] = "supply"
        end
        configured = true
    end

    return library
end
