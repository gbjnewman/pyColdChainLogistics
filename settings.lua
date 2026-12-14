-- Py compatibility overrides some storage capacity settings.
local py_storage = not not (mods["pyalienlife"] and mods["pypostprocessing"])
local py_warehouse = mods["pyindustry"] ~= nil

data:extend({
    {
        type = "int-setting",
        name = "fridge-small-chest-capacity",
        setting_type = "startup",
        default_value = 24,
        minimum_value = 1,
        maximum_value = 96,
        order = "a",
        hidden = py_storage
    },
    {
        type = "int-setting",
        name = "fridge-large-chest-capacity",
        setting_type = "startup",
        default_value = 200,
        minimum_value = 1,
        maximum_value = 1024,
        order = "b",
        hidden = py_warehouse
    },
    {
        type = "int-setting",
        name = "fridge-space-plantform-capacity",
        setting_type = "startup",
        default_value = 20,
        minimum_value = 1,
        maximum_value = 200,
        order = "b",
        hidden = not mods["space-age"] or py_storage
    },
    {
        type = "int-setting",
        name = "fridge-freeze-rate",
        setting_type = "runtime-global",
        default_value = 5,
        minimum_value = 0,
        maximum_value = 100,
        order = "c[rate]-a"
    },
    {
        type = "int-setting",
        name = "fridge-wagon-freeze-rate",
        setting_type = "runtime-global",
        default_value = 10,
        minimum_value = 0,
        maximum_value = 100,
        order = "c[rate]-b"
    },
    {
        type = "int-setting",
        name = "fridge-inserter-freeze-rate",
        setting_type = "runtime-global",
        default_value = 20,
        minimum_value = 0,
        maximum_value = 100,
        order = "c[rate]-c"
    },
    {
        type = "int-setting",
        name = "fridge-warehouse-freeze-rate",
        setting_type = "runtime-global",
        default_value = 0,
        minimum_value = 0,
        maximum_value = 100,
        order = "c[rate]-d"
    },
    {
        type = "int-setting",
        name = "fridge-platform-freeze-rate",
        setting_type = "runtime-global",
        default_value = 0,
        minimum_value = 0,
        maximum_value = 100,
        order = "c[rate]-e",
        hidden = not mods["space-age"]
    },
    {
        -- Skip re-walking a freezer whose item count has not changed since the
        -- last pass. Off by default: see the locale description for what it
        -- trades away.
        type = "bool-setting",
        name = "fridge-large-factory-optimization",
        setting_type = "startup",
        default_value = false,
        order = "c[perf]-a"
    },
    {
        -- Inventory slots the mod aims to process per tick.
        type = "int-setting",
        name = "fridge-slot-budget",
        setting_type = "runtime-global",
        default_value = 200,
        minimum_value = 20,
        maximum_value = 4000,
        order = "c[perf]-b"
    },
    {
        -- Longest gap between two passes over the same container, in ticks.
        type = "int-setting",
        name = "fridge-max-refresh-gap",
        setting_type = "runtime-global",
        default_value = 300,
        minimum_value = 60,
        maximum_value = 900,
        order = "c[perf]-c"
    },
    {
        -- How quickly machine-fed insertions are noticed, in ticks. Only
        -- consulted when a mod adds items that spoil faster than the normal
        -- refresh rhythm can guarantee; see the locale description.
        type = "int-setting",
        name = "fridge-reaction-window",
        setting_type = "runtime-global",
        default_value = 30,
        minimum_value = 10,
        maximum_value = 600,
        order = "c[perf]-d"
    },
    {
        type = "double-setting",
        name = "fridge-power-consumption",
        setting_type = "startup",
        default_value = 10.0,
        minimum_value = 0.01,
        order = "d"
    },
    {
        type = "double-setting", 
        name = "fridge-power-capacity",
        setting_type = "startup",
        default_value = 3000,
        minimum_value = 0.1,
        order = "e"
    }
})


-- Optional Transport Drones (Continuous) integration.
local transport_drones = require("shared.transport-drones")
local transport_drones_version = mods[transport_drones.mod_name]
if transport_drones_version then
    assert(transport_drones.supported_versions[transport_drones_version],
        "pyColdChainLogistics: unsupported Transport Drones (Continuous) version "
            .. tostring(transport_drones_version)
            .. "; supported versions are " .. transport_drones.supported_versions_text)

    local registrations = {
        {
            type = "string-setting",
            name = "pycc-transport-drones-transit-spoilage",
            setting_type = "startup",
            default_value = "native",
            allowed_values = {"native", "cold-chain"},
            order = "c[transport-drones]-a",
        }
    }
    local supply_adapter =
        "__pyColdChainLogistics__/compatibility/transport-drones-continued/supply-adapter"
    local request_adapter =
        "__pyColdChainLogistics__/compatibility/transport-drones-continued/request-adapter"

    local function register_family_entity(entity_name, adapter, order)
        registrations[#registrations + 1] = {
            type = "string-setting",
            name = "transport_drones_add_" .. entity_name,
            setting_type = "startup",
            default_value = adapter,
            allow_blank = false,
            hidden = true,
            order = "z[pycc-transport-drones]-" .. order,
        }
    end

    for tier = 1, transport_drones.tier_count do
        local supply = transport_drones.supply[tier]
        register_family_entity(supply.machine, supply_adapter, supply.machine)
        for _, quality in ipairs(transport_drones.qualities) do
            register_family_entity(supply.chests[quality.level], supply_adapter,
                supply.chests[quality.level])
        end

        local request = transport_drones.request[tier]
        register_family_entity(request.entity, request_adapter, request.entity)
    end

    data:extend(registrations)
end
