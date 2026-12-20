local Pods = require("shared.pods")
local Perishables = require("shared.perishables")

local shell_icon = "__base__/graphics/icons/steel-chest.png"
local group = "cc-pods"
local prototypes_to_add = {
    {type = "item-subgroup", name = group, group = "logistics", order = "zz[cc-pods]"},
    {type = "recipe-category", name = "cc-packing"},
    {type = "recipe-category", name = "cc-unpacking"},
    {type = "item-with-tags", name = Pods.empty, icon = shell_icon, icon_size = 64,
        subgroup = group, order = "a", stack_size = 1, weight = Pods.tare}
}

-- Retain native inserter/recipe interfaces. The script owns the conversion;
-- ordinary crafting never consumes the input or creates an untagged pod.
local function machine(name, category)
    local source = assert(data.raw["assembling-machine"]["assembling-machine-1"],
        "Cold chain requires an assembling machine prototype for its recipe interface")
    local entity = table.deepcopy(source)
    entity.name = name
    entity.localised_name = {"entity-name." .. name}
    entity.minable = {mining_time = 0.2, result = name}
    entity.next_upgrade = nil
    entity.fast_replaceable_group = nil
    entity.crafting_categories = {category}
    entity.fixed_recipe = nil
    entity.fixed_quality = nil
    entity.ingredient_count = 2
    entity.module_slots = 0
    entity.allowed_effects = {}
    entity.energy_usage = "200kW"
    entity.energy_source = {
        type = "electric", usage_priority = "secondary-input",
        buffer_capacity = "240kJ", input_flow_limit = "200kW", drain = "0W"
    }
    entity.fluid_boxes = nil
    local item = {type = "item", name = name, icon = "__base__/graphics/icons/assembling-machine-1.png",
        icon_size = 64, subgroup = group, order = "b[" .. name .. "]", stack_size = 10,
        place_result = name}
    prototypes_to_add[#prototypes_to_add + 1] = entity
    prototypes_to_add[#prototypes_to_add + 1] = item
end

machine(Pods.packer, "cc-packing")
machine(Pods.unpacker, "cc-unpacking")

local function fixed_item(name, amount, quality, product)
    local entry = {type = "item", name = name, amount = amount,
        quality_min = quality, quality_max = quality}
    if product then entry.affected_by_quality = false end
    return entry
end

local function cargo_item(name, amount, product, highest)
    local entry = {type = "item", name = name, amount = amount,
        quality_min = "normal", quality_max = highest}
    if product then entry.affected_by_quality = false end
    return entry
end

local function recipe(name, category, label, ingredients, results)
    return {
        type = "recipe", name = name, categories = {category},
        localised_name = label, icon = shell_icon, icon_size = 64,
        subgroup = group, order = name, enabled = false,
        energy_required = 1, ingredients = ingredients, results = results,
        hide_from_player_crafting = true, allow_productivity = false,
        allow_quality = false, can_set_quality = true,
        allow_decomposition = false, allow_as_intermediate = false,
        allow_intermediates = false, auto_recycle = false
    }
end

local eligible = Perishables.collect(data.raw, mods)
local qualities = Perishables.get_supported_qualities(data.raw.quality)
local highest = qualities[#qualities] and qualities[#qualities].name or "normal"
local generated, missing = 0, 0
for _, cargo in ipairs(eligible) do
    local source = data.raw[cargo.prototype_type][cargo.name]
    local label = source.localised_name or {"item-name." .. cargo.name}
    if type(cargo.weight) ~= "number" or cargo.weight <= 0 then
        missing = missing + 1
        log("[Py Cold Chain] Pod cargo needs resolved weight: " .. cargo.name)
    else
        for _, q in ipairs(qualities) do
            local count, weight = Pods.full_load(cargo.stack_size, cargo.weight, q.name)
            if count then
                local filled = Pods.filled_name(cargo.name, q.name)
                local quality_label = {"quality-name." .. q.name}
                prototypes_to_add[#prototypes_to_add + 1] = {
                    type = "item-with-tags", name = filled, icon = shell_icon, icon_size = 64,
                    localised_name = {"cc-pods.filled", label, quality_label},
                    subgroup = group, order = "c[" .. cargo.name .. "]-" .. q.name,
                    stack_size = 1, weight = weight
                }
                prototypes_to_add[#prototypes_to_add + 1] = recipe(
                    Pods.recipe_name("pack", cargo.name, q.name), "cc-packing",
                    {"cc-pods.pack", label, quality_label},
                    {fixed_item(Pods.empty, 1, q.name), cargo_item(cargo.name, count, false, highest)},
                    {fixed_item(filled, 1, q.name, true)})
                prototypes_to_add[#prototypes_to_add + 1] = recipe(
                    Pods.recipe_name("unpack", cargo.name, q.name), "cc-unpacking",
                    {"cc-pods.unpack", label, quality_label},
                    {fixed_item(filled, 1, q.name)},
                    {fixed_item(Pods.empty, 1, q.name, true), cargo_item(cargo.name, count, true, highest)})
                generated = generated + 1
            end
        end
    end
end

data:extend(prototypes_to_add)
log(string.format("[Py Cold Chain] Generated %d filled pod variants; %d cargo types need resolved weights", generated, missing))
