local transport_drones = {
    mod_name = "Transport_Drones_Continued_Fixed",
    supported_versions = {
        ["2.1.14"] = true,
        ["2.1.15"] = true,
    },
    supported_versions_text = "2.1.14, 2.1.15",
    tier_count = 3,

    -- Shipped initial balance: 80 normal-quality cargo slots versus 48 in a steel chest.
    -- Four cooling units scaled by capacity gives 6.67; rounded to eight.
    -- Revisit only if player feedback or practical balance measurements identify a problem.
    cooling_units_per_depot = 8,

    qualities = {
        {level = 0, name = "normal", suffix = ""},
        {level = 1, name = "uncommon", suffix = "-uncommon"},
        {level = 2, name = "rare", suffix = "-rare"},
        {level = 3, name = "epic", suffix = "-epic"},
        {level = 5, name = "legendary", suffix = "-legendary"},
    },
}

transport_drones.quality_by_level = {}
for _, quality in ipairs(transport_drones.qualities) do
    transport_drones.quality_by_level[quality.level] = quality
end

local function quality_suffix(level)
    local quality = assert(transport_drones.quality_by_level[level],
        "Unsupported Transport Drones quality level " .. tostring(level))
    return quality.suffix
end

function transport_drones.source_supply_chest_name(level)
    return "supply-depot-chest" .. quality_suffix(level)
end

function transport_drones.source_request_stock_name(level)
    return "request-depot-stock-chest" .. quality_suffix(level)
end

transport_drones.supply = {}
transport_drones.request = {}
transport_drones.cargo_names = {}
transport_drones.depot_names = {}
transport_drones.build_by_name = {}

for tier = 1, transport_drones.tier_count do
    local supply_item = "refrigerated-transport-supply-depot-mk" .. tier
    local supply_machine = supply_item .. "-machine"
    local supply_chests = {}
    local supply_cargo_names = {}

    for _, quality in ipairs(transport_drones.qualities) do
        local name = supply_item .. "-chest" .. quality.suffix
        supply_chests[quality.level] = name
        supply_cargo_names[#supply_cargo_names + 1] = name
        transport_drones.cargo_names[#transport_drones.cargo_names + 1] = name
    end

    transport_drones.supply[tier] = {
        item = supply_item,
        machine = supply_machine,
        chests = supply_chests,
        cargo_names = supply_cargo_names,
    }
    transport_drones.depot_names[#transport_drones.depot_names + 1] = supply_machine
    transport_drones.build_by_name[supply_machine] = {
        family = "supply",
        tier = tier,
        cargo_names = supply_cargo_names,
    }

    local request_item = "refrigerated-transport-request-depot-mk" .. tier
    local request_stock = {}
    local request_cargo_names = {}

    for _, quality in ipairs(transport_drones.qualities) do
        local name = request_item .. "-stock-chest" .. quality.suffix
        request_stock[quality.level] = name
        request_cargo_names[#request_cargo_names + 1] = name
        transport_drones.cargo_names[#transport_drones.cargo_names + 1] = name
    end

    transport_drones.request[tier] = {
        item = request_item,
        entity = request_item,
        stock = request_stock,
        cargo_names = request_cargo_names,
    }
    transport_drones.depot_names[#transport_drones.depot_names + 1] = request_item
    transport_drones.build_by_name[request_item] = {
        family = "request",
        tier = tier,
        cargo_names = request_cargo_names,
    }
end

table.sort(transport_drones.cargo_names)
table.sort(transport_drones.depot_names)

transport_drones.families = {
    {
        name = "supply",
        base_item = "supply-depot",
        base_entity = "supply-depot-machine",
        base_recipe = "supply-depot",
        variants = transport_drones.supply,
    },
    {
        name = "request",
        base_item = "request-depot-item",
        base_entity = "request-depot-item",
        base_recipe = "request-depot-item",
        variants = transport_drones.request,
    },
}

return transport_drones
