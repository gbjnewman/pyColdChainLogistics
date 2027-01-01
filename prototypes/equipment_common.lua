local Pods = require("shared.pods")
local M = {}
local subgroup = "cc-equipment"
local cryogenic = "cc-cryogenic-engineering"

local function hide(prototype)
    prototype.hidden = true
    prototype.hidden_in_factoriopedia = true
end

function M.missing(required)
    local missing = {}
    for _, entry in ipairs(required) do
        local kind, name = entry[1], entry[2]
        if not (data.raw[kind] and data.raw[kind][name]) then
            missing[#missing + 1] = kind .. "/" .. name
        end
    end
    return missing
end

function M.technology(source, name, order, prerequisites)
    local technology = table.deepcopy(data.raw.technology[source])
    technology.name = name
    technology.localised_name = {"technology-name." .. name}
    technology.localised_description = {"technology-description." .. name}
    technology.order = "z[py-cold-chain]-" .. order
    technology.prerequisites = prerequisites
    technology.effects = {}
    -- Retain the planned costs and unlocks until the first pod journey works.
    if name == cryogenic then
        technology.enabled = false
        hide(technology)
    end
    return technology
end

-- Every equipment recipe makes one item of its own name. Register its
-- unlock on the owning technology before the branch extends both technologies.
function M.recipe(technology, name, order, ingredients, seconds)
    data:extend({{
        type = "recipe",
        name = name,
        categories = {"crafting"},
        enabled = false,
        hidden = technology.name == cryogenic,
        hidden_in_factoriopedia = technology.name == cryogenic,
        ingredients = ingredients,
        results = {{type = "item", name = name, amount = 1}},
        subgroup = subgroup,
        order = order,
        energy_required = seconds
    }})
    local effects = technology.effects
    effects[#effects + 1] = {type = "unlock-recipe", recipe = name}
end

-- Clone both halves of a placeable container or inserter, preserving the
-- source's inventory, mechanics and mining time.
local function clone(entity_type, source_name, target_name, order)
    local entity = table.deepcopy(data.raw[entity_type][source_name])
    entity.name = target_name
    entity.localised_name = {"entity-name." .. target_name}
    entity.fast_replaceable_group = nil
    entity.next_upgrade = nil

    -- Py normalises mining drops to results, which takes precedence over result.
    entity.minable = entity.minable or {mining_time = entity_type == "container" and 2 or 0.2}
    entity.minable.results = nil
    entity.minable.result = target_name
    entity.minable.count = 1

    local item = table.deepcopy(data.raw.item[source_name])
    item.name = target_name
    item.localised_name = {"item-name." .. target_name}
    item.place_result = target_name
    item.subgroup = subgroup
    item.order = order

    return entity, item
end

function M.container(technology, source, name, order, ingredients)
    local entity, item = clone("container", source, name, order)
    local freezer = technology.name == cryogenic
    entity.localised_description = {freezer and "cc-description.freezer" or "cc-description.refrigerator"}
    item.localised_description = entity.localised_description
    if freezer then
        hide(entity)
        hide(item)
    end
    data:extend({entity, item})
    M.recipe(technology, name, order, ingredients)
end

function M.machine(technology, name, order, ingredients)
    local item = data.raw.item[name]
    hide(item)
    hide(data.raw["assembling-machine"][name])
    item.localised_name = {"item-name." .. name}
    item.subgroup = subgroup
    item.order = order
    M.recipe(technology, name, order, ingredients)
end

-- The runtime configures the buffer and flow limit for each collection window.
local power_interface = {
    type = "electric-energy-interface",
    name = "cc-refrigeration-power",
    localised_name = {"item-name.cc-cooling-unit"},
    icon = "__base__/graphics/icons/accumulator.png",
    icon_size = 64,
    hidden = true,
    hidden_in_factoriopedia = true,
    selectable_in_game = false,
    flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable"},
    collision_mask = {layers = {}},
    collision_box = {{-0.1, -0.1}, {0.1, 0.1}},
    selection_box = {{-0.1, -0.1}, {0.1, 0.1}},
    create_ghost_on_death = false,
    is_military_target = false,
    gui_mode = "none",
    energy_source = {
        type = "electric",
        -- Fixed priorities use the prototype flow limit even when Lua reports
        -- a different limit. Runtime selects secondary input on the dynamic EEI.
        usage_priority = "dynamic",
        buffer_capacity = "1J",
        input_flow_limit = "0W",
        output_flow_limit = "0W",
        drain = "0W",
        render_no_power_icon = false,
        render_no_network_icon = false
    },
    energy_usage = "0W",
    energy_production = "0W"
}

function M.add_shared(stack_inserter)
    if not data.raw["item-subgroup"][subgroup] then
        data:extend({{type = "item-subgroup", name = subgroup, group = "logistics", order = "zz[cc-equipment]"}})
    end
    data:extend({
        power_interface,
        {
            type = "item",
            name = "cc-cooling-unit",
            localised_name = {"item-name.cc-cooling-unit"},
            icon = "__base__/graphics/icons/accumulator.png",
            icon_size = 64,
            subgroup = subgroup,
            order = "a[cc-cooling-unit]",
            stack_size = 50
        }
    })

    local empty = data.raw["item-with-tags"][Pods.empty]
    hide(empty)
    empty.localised_name = {"item-name." .. Pods.empty}
    empty.subgroup = "cc-pods"
    empty.order = "a[empty-pod]"

    -- Preserve placed inserters and items in development saves. Handling
    -- is deferred, so these prototypes have no recipe or research unlock.
    local sources = {"inserter", "long-handed-inserter", "fast-inserter", "bulk-inserter", stack_inserter}
    for index, source in ipairs(sources) do
        if data.raw.inserter[source] and data.raw.item[source] then
            local entity, item = clone("inserter", source, "cc-" .. source, "d[cc-inserter-" .. index .. "]")
            hide(entity)
            hide(item)
            data:extend({entity, item})
        end
    end
end

return M
