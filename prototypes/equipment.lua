local Pods = require("shared.pods")

local EQUIPMENT_SUBGROUP = "cc-equipment"
local THERMAL_TECHNOLOGY = "cc-thermal-engineering"
local CRYOGENIC_TECHNOLOGY = "cc-cryogenic-engineering"

local function has(prototype_type, name)
    local prototypes = data.raw[prototype_type]
    return prototypes ~= nil and prototypes[name] ~= nil
end

-- The equipment block is specific to the Full Py data set. Keep the optional
-- mod dependencies loadable in non-Py smoke environments, but do not create a
-- partial equipment tree when its required Py prototypes are absent.
local required = {
    {"item", "small-parts-01"},
    {"item", "inductor1"},
    {"item", "ceramic"},
    {"item", "copper-plate"},
    {"item", "steel-plate"},
    {"item", "electronic-circuit"},
    {"item", "capacitor1"},
    {"item", "copper-cable"},
    {"item", "iron-gear-wheel"},
    {"item", "steel-chest"},
    {"item", "assembling-machine-1"},
    {"item", "burner-inserter"},
    {"item", "automation-science-pack"},
    {"item", "py-science-pack-1"},
    {"item", "py-shed-basic"},
    {"item", "py-storehouse-basic"},
    {"item", "py-warehouse-basic"},
    {"container", "py-shed-basic"},
    {"container", "py-storehouse-basic"},
    {"container", "py-warehouse-basic"},
    {"technology", "ceramic"},
    {"technology", "electronics"},
    {"technology", "py-warehouse-research"},
    {"technology", "py-science-pack-1"},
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
    log("[Py Cold Chain] Equipment prototypes not created; missing Full Py prototypes: "
        .. table.concat(missing, ", "))
    return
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

    -- Only the Cooling Unit has a specified craft time. Other equipment
    -- recipes retain Factorio's default until their craft times are balanced.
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
    local source_entity = data.raw.inserter[source_name]
    local source_item = data.raw.item[source_name]
    if not source_entity or not source_item then
        return false
    end

    local entity = table.deepcopy(source_entity)
    entity.name = target_name
    entity.localised_name = {"entity-name." .. target_name}
    entity.minable = entity.minable or {mining_time = 0.2}
    entity.minable.result = target_name
    entity.fast_replaceable_group = nil
    entity.next_upgrade = nil

    local item = table.deepcopy(source_item)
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
        {type = "item", name = "capacitor1", amount = 1},
        {type = "item", name = "copper-cable", amount = 5},
        {type = "item", name = "cc-cooling-unit", amount = 1}
    }, "thermal", order)
    return true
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
    {type = "item", name = "small-parts-01", amount = 2},
    {type = "item", name = "inductor1", amount = 1},
    {type = "item", name = "ceramic", amount = 2},
    {type = "item", name = "copper-plate", amount = 4}
}, "thermal", "a[cc-cooling-unit]", 5)

-- Hidden native electrical consumer for refrigerated containers.
-- D2.3 configures the buffer and input flow for each accounting interval,
-- then consumes the collected joules in script. No automatic drain or draw.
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

-- Refrigerated storage keeps the basic PyIndustry storage role and inventory.
clone_container("py-shed-basic", "cc-refrigerated-shed", "b[cc-refrigerated-shed]")
recipe("cc-refrigerated-shed", "cc-refrigerated-shed", {
    {type = "item", name = "py-shed-basic", amount = 1},
    {type = "item", name = "steel-plate", amount = 5},
    {type = "item", name = "electronic-circuit", amount = 2},
    {type = "item", name = "capacitor1", amount = 2},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "thermal", "b[cc-refrigerated-shed]")

clone_container("py-storehouse-basic", "cc-refrigerated-storehouse", "c[cc-refrigerated-storehouse]")
recipe("cc-refrigerated-storehouse", "cc-refrigerated-storehouse", {
    {type = "item", name = "py-storehouse-basic", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 4},
    {type = "item", name = "capacitor1", amount = 4},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "cc-cooling-unit", amount = 2}
}, "thermal", "c[cc-refrigerated-storehouse]")

-- Powered inserter counterparts retain the source inserter's mechanical data.
-- Burner inserters are intentionally excluded: they have no electrical supply.
local inserters = {
    {"inserter", "cc-inserter"},
    {"long-handed-inserter", "cc-long-handed-inserter"},
    {"fast-inserter", "cc-fast-inserter"},
    {"bulk-inserter", "cc-bulk-inserter"},
    {"py-stack-inserter", "cc-py-stack-inserter"}
}

for index, pair in ipairs(inserters) do
    clone_inserter(pair[1], pair[2], "d[cc-inserter-" .. index .. "]")
end

-- The warehouse and the pod/machine equipment unlock with Cryogenic Engineering.
clone_container("py-warehouse-basic", "cc-freezer-warehouse", "e[cc-freezer-warehouse]")
recipe("cc-freezer-warehouse", "cc-freezer-warehouse", {
    {type = "item", name = "py-warehouse-basic", amount = 1},
    {type = "item", name = "steel-plate", amount = 20},
    {type = "item", name = "electronic-circuit", amount = 10},
    {type = "item", name = "capacitor1", amount = 10},
    {type = "item", name = "copper-cable", amount = 40},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 4}
}, "cryogenic", "e[cc-freezer-warehouse]")

local empty_pod = data.raw["item-with-tags"][Pods.empty]
empty_pod.localised_name = {"item-name." .. Pods.empty}
empty_pod.subgroup = "cc-pods"
empty_pod.order = "a[empty-pod]"

recipe(Pods.empty, Pods.empty, {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 5},
    {type = "item", name = "capacitor1", amount = 5},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "cryogenic", "f[cc-empty-pod]")

local packer_item = data.raw.item[Pods.packer]
packer_item.localised_name = {"item-name." .. Pods.packer}
packer_item.subgroup = EQUIPMENT_SUBGROUP
packer_item.order = "f[cc-packer]"

recipe(Pods.packer, Pods.packer, {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 10},
    {type = "item", name = "capacitor1", amount = 5},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "cryogenic", "f[cc-packer]")

local unpacker_item = data.raw.item[Pods.unpacker]
unpacker_item.localised_name = {"item-name." .. Pods.unpacker}
unpacker_item.subgroup = EQUIPMENT_SUBGROUP
unpacker_item.order = "g[cc-unpacker]"

recipe(Pods.unpacker, Pods.unpacker, {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 8},
    {type = "item", name = "capacitor1", amount = 3},
    {type = "item", name = "copper-cable", amount = 15},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
}, "cryogenic", "g[cc-unpacker]")

-- Reuse the science-pack costs of the agreed prerequisite technologies:
-- Ceramic (50 / 30 s) for Thermal Engineering and Py Science Pack 1 (100 / 50 s)
-- for Cryogenic Engineering. Only their prerequisite and effect sets are new.
local thermal = table.deepcopy(data.raw.technology.ceramic)
thermal.name = THERMAL_TECHNOLOGY
thermal.localised_name = {"technology-name." .. THERMAL_TECHNOLOGY}
thermal.localised_description = {"technology-description." .. THERMAL_TECHNOLOGY}
thermal.order = "z[py-cold-chain]-a[thermal-engineering]"
thermal.prerequisites = {"ceramic", "electronics", "py-warehouse-research"}
thermal.effects = thermal_effects
thermal.unit = table.deepcopy(data.raw.technology.ceramic.unit)
thermal.unit.ingredients = {{"automation-science-pack", 1}}

local cryogenic = table.deepcopy(data.raw.technology["py-science-pack-1"])
cryogenic.name = CRYOGENIC_TECHNOLOGY
cryogenic.localised_name = {"technology-name." .. CRYOGENIC_TECHNOLOGY}
cryogenic.localised_description = {"technology-description." .. CRYOGENIC_TECHNOLOGY}
cryogenic.order = "z[py-cold-chain]-b[cryogenic-engineering]"
cryogenic.prerequisites = {THERMAL_TECHNOLOGY, "py-science-pack-1"}
cryogenic.effects = cryogenic_effects
cryogenic.unit = table.deepcopy(data.raw.technology["py-science-pack-1"].unit)
cryogenic.unit.ingredients = {
    {"automation-science-pack", 1},
    {"py-science-pack-1", 1}
}

add(thermal)
add(cryogenic)
data:extend(additions)

log("[Py Cold Chain] Equipment prototypes and recipes added: Cooling Unit, refrigerated storage, "
    .. "cold-chain inserters, Freezer Warehouse, Empty Pod, Packer and Unpacker.")
