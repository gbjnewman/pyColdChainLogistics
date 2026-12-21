local Pods = require("shared.pods")

local shell_icon = "__base__/graphics/icons/steel-chest.png"
local group = "cc-pods"
local prototypes_to_add = {
    {type = "item-subgroup", name = group, group = "logistics", order = "zz[cc-pods]"},
    {type = "recipe-category", name = "cc-packing"},
    {type = "recipe-category", name = "cc-unpacking"},
    {type = "item-with-tags", name = Pods.empty, icon = shell_icon, icon_size = 64,
        subgroup = group, order = "a", stack_size = 1}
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
    -- The script owns crafting. A hidden ElectricEnergyInterface supplies the
    -- variable freezing and charging load without enabling native crafting.
    entity.energy_usage = "1W"
    entity.energy_source = {
        type = "electric", usage_priority = "secondary-input",
        buffer_capacity = "1J", input_flow_limit = "1W", drain = "0W"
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

data:extend(prototypes_to_add)
