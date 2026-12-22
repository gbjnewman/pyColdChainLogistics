local Pods = require("shared.pods")

local EQUIPMENT_SUBGROUP = "cc-equipment"
local THERMAL_TECHNOLOGY = "cc-thermal-engineering"
local CRYOGENIC_TECHNOLOGY = "cc-cryogenic-engineering"

local function has(prototype_type, name)
    local prototypes = data.raw[prototype_type]
    return prototypes ~= nil and prototypes[name] ~= nil
end

-- This branch is selected only when PyIndustry is not installed. Every
-- required source below is part of the supported vanilla base-game set.
local required = {
    {"item", "steel-plate"},
    {"item", "electronic-circuit"},
    {"item", "iron-gear-wheel"},
    {"item", "copper-cable"},
    {"item", "steel-chest"},
    {"item", "battery"},
    {"item", "assembling-machine-1"},
    {"item", "burner-inserter"},
    {"item", "automation-science-pack"},
    {"item", "logistic-science-pack"},
    {"item", "chemical-science-pack"},
    {"container", "steel-chest"},
    {"inserter", "inserter"},
    {"inserter", "long-handed-inserter"},
    {"inserter", "fast-inserter"},
    {"inserter", "bulk-inserter"},
    {"item", "inserter"},
    {"item", "long-handed-inserter"},
    {"item", "fast-inserter"},
    {"item", "bulk-inserter"},
    {"technology", "steel-processing"},
    {"technology", "electronics"},
    {"technology", "battery"},
    {"technology", "chemical-science-pack"},
    {"assembling-machine", Pods.packer},
    {"assembling-machine", Pods.unpacker},
    {"item", Pods.packer},
    {"item", Pods.unpacker},
    {"item-with-tags", Pods.empty}
}

local missing = {}
for _, required_prototype in ipairs(required) do
    local prototype_type, name = required_prototype[1], required_prototype[2]
    if not has(prototype_type, name) then
        missing[#missing + 1] = prototype_type .. "/" .. name
    end
end

if #missing > 0 then
    error("[Py Cold Chain] Cannot create vanilla equipment; missing required base prototypes: "
        .. table.concat(missing, ", "))
end

local additions = {}
local thermal_effects = {}
local cryogenic_effects = {}

local function add(prototype)
    additions[#additions + 1] = prototype
end

if not has("item-subgroup", EQUIPMENT_SUBGROUP) then
    add({
        type = "item-subgroup",
        name = EQUIPMENT_SUBGROUP,
        group = "logistics",
        order = "zz[cc-equipment]"
    })
end

local function recipe(name, result, ingredients, technology, order, energy_required)
    local prototype = {
        type = "recipe",
        name = name,
        categories = {"crafting"},
        enabled = false,
        ingredients = ingredients,
        results = {{type = "item", name = result, amount = 1}},
        subgroup = EQUIPMENT_SUBGROUP,
        order = order
    }

    if energy_required then
        prototype.energy_required = energy_required
    end

    add(prototype)
    local effect = {type = "unlock-recipe", recipe = name}
    if technology == "thermal" then
        thermal_effects[#thermal_effects + 1] = effect
    else
        cryogenic_effects[#cryogenic_effects + 1] = effect
    end
end

local function clone_container(source_name, target_name, order)
    local entity = table.deepcopy(data.raw.container[source_name])
    entity.name = target_name
    entity.localised_name = {"entity-name." .. target_name}
    entity.minable = entity.minable or {mining_time = 2}
    entity.minable.result = target_name
    entity.fast_replaceable_group = nil
    entity.next_upgrade = nil

    local item = table.deepcopy(data.raw.item[source_name])
    item.name = target_name
    item.localised_name = {"item-name." .. target_name}
    item.place_result = target_name
    item.subgroup = EQUIPMENT_SUBGROUP
    item.order = order

    add(entity)
    add(item)
end

local function clone_inserter(source_name, target_name, order)
    local entity = table.deepcopy(data.raw.inserter[source_name])
    entity.name = target_name
    entity.localised_name = {"entity-name." .. target_name}
    entity.minable = entity.minable or {mining_time = 0.2}
    entity.minable.result = target_name
    entity.fast_replaceable_group = nil
    entity.next_upgrade = nil

    local item = table.deepcopy(data.raw.item[source_name])
    item.name = target_name
    item.localised_name = {"item-name." .. target_name}
    item.place_result = target_name
    item.subgroup = EQUIPMENT_SUBGROUP
    item.order = order

    add(entity)
    add(item)
    recipe(target_name, target_name, {
        {type = "item", name = source_name, amount = 1},
        {type = "item", name = "steel-plate", amount = 2},
        {type = "item", name = "electronic-circuit", amount = 1},
        {type = "item", name = "copper-cable", amount = 5},
        {type = "item", name = "cc-cooling-unit", amount = 1}
    }, "thermal", order)
end

-- One shared, non-tiered Cooling Unit.
add({
    type = "item",
    name = "cc-cooling-unit",
    localised_name = {"item-name.cc-cooling-unit"},
    icon = "__base__/graphics/icons/accumulator.png",
    icon_size = 64,
    subgroup = EQUIPMENT_SUBGROUP,
    order = "a[cc-cooling-unit]",
    stack_size = 50
})

recipe("cc-cooling-unit", "cc-cooling-unit", {
    {type = "item", name = "steel-plate", amount = 2},
    {type = "item", name = "electronic-circuit", amount = 2},
    {type = "item", name = "iron-gear-wheel", amount = 2},
    {type = "item", name = "copper-cable", amount = 5}
}, "thermal", "a[cc-cooling-unit]", 5)

-- Hidden native electrical consumer. D2.3 configures its bounded buffer
-- and input flow at runtime; no automatic drain or consumption is added.
add({
    type = "electric-energy-interface",
    name = "cc-refrigeration-power",
    localised_name = {"item-name.cc-cooling-unit"},
    icon = "__base__/graphics/icons/accumulator.png",
    icon_size = 64,
    hidden = true,
    hidden_in_factoriopedia = true,
    flags = {
        "placeable-off-grid", "not-on-map", "not-blueprintable",
        "not-deconstructable", "not-selectable-in-game"
    },
    collision_mask = {layers = {}},
    collision_box = {{-0.1, -0.1}, {0.1, 0.1}},
    selection_box = {{-0.1, -0.1}, {0.1, 0.1}},
    create_ghost_on_death = false,
    is_military_target = false,
    gui_mode = "none",
    energy_source = {
        type = "electric",
        usage_priority = "secondary-input",
        buffer_capacity = "1J",
        input_flow_limit = "0W",
        output_flow_limit = "0W",
        drain = "0W",
        render_no_power_icon = false,
        render_no_network_icon = false
    },
    energy_usage = "0W",
    energy_production = "0W"
})

-- Clone the final loaded Steel Chest prototype so inventory capacity,
-- quality scaling and native container behaviour are inherited.
clone_container("steel-chest", "cc-refrigerated-steel-chest", "b[cc-refrigerated-steel-chest]")
recipe("cc-refrigerated-steel-chest", "cc-refrigerated-steel-chest", {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 5},
    {type = "item", name = "electronic-circuit", amount = 2},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "thermal", "b[cc-refrigerated-steel-chest]")

clone_container("steel-chest", "cc-freezer-steel-chest", "c[cc-freezer-steel-chest]")
recipe("cc-freezer-steel-chest", "cc-freezer-steel-chest", {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 4},
    {type = "item", name = "battery", amount = 2},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "iron-gear-wheel", amount = 5},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "cryogenic", "c[cc-freezer-steel-chest]")

-- Keep the source inserter's complete mechanical behaviour and energy use.
-- Burner inserters are deliberately excluded because they are not electric.
local inserters = {
    {"inserter", "cc-inserter"},
    {"long-handed-inserter", "cc-long-handed-inserter"},
    {"fast-inserter", "cc-fast-inserter"},
    {"bulk-inserter", "cc-bulk-inserter"}
}

for index, pair in ipairs(inserters) do
    clone_inserter(pair[1], pair[2], "d[cc-inserter-" .. index .. "]")
end

-- Stack Inserter is an optional Space Age source prototype.
local has_stack_entity = has("inserter", "stack-inserter")
local has_stack_item = has("item", "stack-inserter")
if has_stack_entity ~= has_stack_item then
    error("[Py Cold Chain] Incomplete Space Age Stack Inserter prototype pair")
elseif has_stack_entity then
    clone_inserter("stack-inserter", "cc-stack-inserter", "d[cc-inserter-5]")
end

local empty_pod = data.raw["item-with-tags"][Pods.empty]
empty_pod.localised_name = {"item-name." .. Pods.empty}
empty_pod.subgroup = "cc-pods"
empty_pod.order = "a[empty-pod]"

recipe(Pods.empty, Pods.empty, {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 5},
    {type = "item", name = "battery", amount = 5},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "cryogenic", "f[cc-empty-pod]")

local packer_item = data.raw.item[Pods.packer]
packer_item.localised_name = {"item-name." .. Pods.packer}
packer_item.subgroup = EQUIPMENT_SUBGROUP
packer_item.order = "g[cc-packer]"

recipe(Pods.packer, Pods.packer, {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 10},
    {type = "item", name = "battery", amount = 5},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "cryogenic", "g[cc-packer]")

local unpacker_item = data.raw.item[Pods.unpacker]
unpacker_item.localised_name = {"item-name." .. Pods.unpacker}
unpacker_item.subgroup = EQUIPMENT_SUBGROUP
unpacker_item.order = "h[cc-unpacker]"

recipe(Pods.unpacker, Pods.unpacker, {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 8},
    {type = "item", name = "battery", amount = 3},
    {type = "item", name = "copper-cable", amount = 15},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "cryogenic", "h[cc-unpacker]")

-- Vanilla capability technologies use only base-game science packs.
local thermal = table.deepcopy(data.raw.technology["steel-processing"])
thermal.name = THERMAL_TECHNOLOGY
thermal.localised_name = {"technology-name." .. THERMAL_TECHNOLOGY}
thermal.localised_description = {"technology-description." .. THERMAL_TECHNOLOGY}
thermal.order = "z[py-cold-chain]-a[thermal-engineering]"
thermal.prerequisites = {"steel-processing", "electronics"}
thermal.effects = thermal_effects
thermal.unit = {
    count = 50,
    ingredients = {{"automation-science-pack", 1}},
    time = 15
}

local cryogenic = table.deepcopy(data.raw.technology["chemical-science-pack"])
cryogenic.name = CRYOGENIC_TECHNOLOGY
cryogenic.localised_name = {"technology-name." .. CRYOGENIC_TECHNOLOGY}
cryogenic.localised_description = {"technology-description." .. CRYOGENIC_TECHNOLOGY}
cryogenic.order = "z[py-cold-chain]-b[cryogenic-engineering]"
cryogenic.prerequisites = {
    THERMAL_TECHNOLOGY,
    "battery",
    "chemical-science-pack"
}
cryogenic.effects = cryogenic_effects
cryogenic.unit = {
    count = 100,
    ingredients = {
        {"automation-science-pack", 1},
        {"logistic-science-pack", 1},
        {"chemical-science-pack", 1}
    },
    time = 30
}

add(thermal)
add(cryogenic)
data:extend(additions)

log("[Py Cold Chain] Vanilla equipment prototypes and recipes added: Cooling Unit, "
    .. "Refrigerated Steel Chest, Freezer Steel Chest, cold-chain inserters, "
    .. "Empty Pod, Packer and Unpacker.")
