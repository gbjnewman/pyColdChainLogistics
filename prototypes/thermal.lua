-- Generate from final ordinary prototypes, after the existing compatibility
-- adjustments. Passive tier recipes are unlocked by the runtime; the
-- powered freezer uses a native energy proxy.
local thermal = require("shared.thermal")
local graphics = require("prototypes.thermal-graphics")
local tech = data.raw.technology

local full_py = not mods["space-age"]
for _, mod in ipairs({
    "pycoalprocessing", "pyfusionenergy", "pyindustry", "pyrawores",
    "pypetroleumhandling", "pyhightech", "pyalienlife",
    "pyalternativeenergy", "pypostprocessing"
}) do
    full_py = full_py and not not mods[mod]
end

-- Non-Py material equivalents: plastic seals and batteries at Mk2, and
-- low-density structures at Mk3. Actual prerequisite units are inherited
-- below, so partial Py configurations need not use vanilla science costs.
local components = full_py and {
    { {"engine-unit", 1}, {"electronic-circuit", 2}, {"plastic-bar", 10} },
    { {"pump", 1}, {"rubber", 4}, {"niobium-plate", 2} },
    { {"electric-engine-unit", 1}, {"advanced-circuit", 1}, {"niobium-plate", 4} },
} or {
    { {"engine-unit", 1}, {"electronic-circuit", 2}, {"plastic-bar", 10} },
    { {"pump", 1}, {"plastic-bar", 4}, {"battery", 2} },
    { {"electric-engine-unit", 1}, {"advanced-circuit", 1}, {"low-density-structure", 4} },
}

local prerequisites = full_py and {
    {"py-science-pack-1", "engine", "electronics", "plastics"},
    {"logistic-science-pack", "rubber", "niobium"},
    {"py-science-pack-2", "electric-engine", "basic-electronics"},
    {"py-science-pack-3", "advanced-circuit", "advanced-material-processing-2"},
} or {
    {"logistic-science-pack", "engine", "electronics", "plastics"},
    {"chemical-science-pack", "battery", "engine"},
    {"production-science-pack", "electric-engine", "advanced-circuit", "low-density-structure"},
    {"utility-science-pack", "processing-unit", "nuclear-power"},
}

local science = full_py and {
    {"automation-science-pack", "py-science-pack-1"},
    {"logistic-science-pack"}, {"py-science-pack-2"},
    {"chemical-science-pack", "py-science-pack-3"},
} or {
    {"automation-science-pack", "logistic-science-pack"},
    {"chemical-science-pack"}, {"production-science-pack"},
    {"utility-science-pack"},
}

-- Py research scales far more steeply than vanilla. Keep introductory
-- refrigeration at the ordinary warehouse research cost, place Mk2/Mk3
-- near the lower end of their actual science stages, and keep the existing
-- Freezing count. These are additional researches after their material gates.
-- Reference technologies supply science-pack proportions, not new prerequisites.
local py_research_costs = {
    {count = 50,   time = 45,  reference = "py-warehouse-research"},
    {count = 160,  time = 60,  reference = "logistic-system"},
    {count = 450,  time = 90,  reference = "basic-electronics"},
    {count = 1500, time = 120, reference = "advanced-circuit"},
}

local function ingredient(name, amount)
    return {type = "item", name = name, amount = amount}
end

local function recipe(name, inputs, amount, localised_name, description, tier)
    return {
        type = "recipe", name = name,
        enabled = false, hidden = false,
        hidden_in_factoriopedia = false,
        ingredients = inputs, results = {ingredient(name, amount)},
        localised_name = localised_name, localised_description = description,
    }
end

-- Prerequisite science should include the real final technology tree's
-- transitive requirements, not just the nominal tier label.
local function research_unit(tier, required)
    local amounts, order, seen = {}, {}, {}
    local function add(pack, amount)
        if not amounts[pack] then order[#order + 1] = pack end
        amounts[pack] = math.max(amounts[pack] or 0, amount)
    end
    local function include(name)
        if seen[name] then return end
        seen[name] = true
        local technology = assert(tech[name], "Missing thermal prerequisite: " .. name)
        for _, parent in ipairs(technology.prerequisites or {}) do include(parent) end
        for _, item in ipairs(technology.unit and technology.unit.ingredients or {}) do
            add(item[1], item[2])
        end
    end
    for i = 1, tier do
        for _, pack in ipairs(science[i]) do add(pack, 1) end
    end
    for _, name in ipairs(required) do include(name) end
    local cost = full_py and py_research_costs[tier]
    if cost then
        local reference = assert(tech[cost.reference], "Missing Py research cost reference: " .. cost.reference)
        for _, item in ipairs(reference.unit.ingredients) do add(item[1], item[2]) end
    end
    local packs = {}
    for _, pack in ipairs(order) do packs[#packs + 1] = {pack, amounts[pack]} end
    return {count = cost and cost.count or thermal.tiers[tier].count, ingredients = packs,
            time = cost and cost.time or (tier == 4 and 60 or 30)}
end

local cooling_unit_icon = {icon = "__pyColdChainLogistics__/graphics/icons/cooling-unit.png", icon_size = 64}
local fridge_icon = data.raw.item["refrigerater"]
for tier, spec in ipairs(thermal.tiers) do
    local required = {}
    local previous = thermal.tiers[tier - 1]
    if previous then required[#required + 1] = previous.id end
    for _, name in ipairs(prerequisites[tier]) do
        -- The science pack itself is included even if an overhaul does not
        -- supply a technology with the same name.
        if tech[name] then required[#required + 1] = name end
    end
    local effects = {}
    if tier <= 3 then
        local name = thermal.unit_name(tier)
        local localised_name = {"cold-chain.cooling-unit", tostring(tier)}
        local description = {"cold-chain.cooling-unit-description", tostring(tier)}
        local inputs = {}
        for _, item in ipairs(components[tier]) do
            inputs[#inputs + 1] = ingredient(item[1], item[2])
        end
        data:extend({
            {
                type = "item", name = name, icons = graphics.icons(cooling_unit_icon, tier),
                subgroup = "intermediate-product", order = "z[cold-chain]-" .. tier,
                stack_size = 100, hidden_in_factoriopedia = false,
                localised_name = localised_name, localised_description = description,
            },
            recipe(name, inputs, 4, localised_name, description, tier),
        })
        effects[1] = {type = "unlock-recipe", recipe = name}
        effects[2] = {
            type = "nothing", icons = graphics.icons(fridge_icon, tier),
            effect_description = {"cold-chain.conditional-unlock"},
        }
    else
        effects[1] = {type = "nothing", icons = graphics.icons(fridge_icon, tier),
            effect_description = {"cold-chain.freezing-unlock"}}
    end
    data:extend({{
        type = "technology", name = spec.id, icons = graphics.icons(fridge_icon, tier),
        enabled = true, hidden = false,
        hidden_in_factoriopedia = false,
        prerequisites = required,
        unit = research_unit(tier, required),
        effects = effects,
        localised_name = tier == 4 and {"cold-chain.freezing"} or {"cold-chain.thermal-engineering", tostring(tier)},
        localised_description = tier == 4 and {"cold-chain.freezing-description"}
            or {"cold-chain.refrigeration-description", tostring(spec.rate)},
    }})
end

local efficiency_ingredients = {}
for _, pack in ipairs(science[4]) do
    efficiency_ingredients[#efficiency_ingredients + 1] = {pack, 1}
end
for level = 1, thermal.efficiency_max_level do
    local previous = level == 1 and thermal.tiers[4].id
        or (thermal.efficiency_technology .. "-" .. (level - 1))
    data:extend({{
        type = "technology",
        name = thermal.efficiency_technology .. "-" .. level,
        icons = graphics.icons(fridge_icon, 4),
        enabled = true,
        hidden = false,
        hidden_in_factoriopedia = false,
        upgrade = true,
        show_levels_info = true,
        max_level = level,
        prerequisites = {previous},
        unit = {
            count_formula = "50 * L",
            ingredients = table.deepcopy(efficiency_ingredients),
            time = 60,
        },
        effects = {{
            type = "nothing",
            effect_description = {"cold-chain.thermal-efficiency-effect"},
        }},
        localised_name = {"cold-chain.thermal-efficiency"},
        localised_description = {"cold-chain.thermal-efficiency-description"},
        order = "z[cold-chain]-thermal-efficiency",
    }})
end

-- AAI's API builds new speed tiers; we need identical mechanical variants of
-- already-generated loaders instead. Copy the final entity, item and its
-- associated fluid tank (when present), retaining AAI's runtime naming.
if mods["aai-loaders"] and settings.startup["aai-loaders-mode"].value ~= "graphics-only" then
    thermal.add_aai_loaders(data.raw["loader-1x1"])
end

for _, equipment in ipairs(thermal.equipment) do
    local ordinary = equipment.ordinary
    local entity = data.raw[equipment.type] and data.raw[equipment.type][ordinary]
    local item = data.raw.item[ordinary]
        or (data.raw["item-with-entity-data"] and data.raw["item-with-entity-data"][ordinary])
    if not equipment.existing and (not equipment.mod or mods[equipment.mod])
        and entity and item and item.place_result == ordinary
        and data.raw.recipe[ordinary] and entity.minable
        and (equipment.kind ~= "loader" or not data.raw.recipe[ordinary].hidden) then
        -- One passive prototype. The only distinct upgrade is the powered
        -- warehouse freezer, not a higher passive research level.
        local variants = equipment.freezing and {1, 4} or {1}
        for _, tier in ipairs(variants) do
            local spec = thermal.tiers[tier]
            local name = thermal.variant_name(equipment, tier)
            local ordinary_name = entity.localised_name or {"entity-name." .. ordinary}
            local localised_name = tier == 4 and {"cold-chain.freezing-variant", ordinary_name}
                or {"cold-chain.refrigerated-equipment", ordinary_name}
            local description = tier == 4 and {"cold-chain.freezing-description"}
                or {equipment.kind == "loader" and "cold-chain.research-loader-description"
                    or "cold-chain.research-preservation-description"}
            local new_entity = table.deepcopy(entity)
            local new_item = table.deepcopy(item)
            for _, prototype in ipairs({new_entity, new_item}) do
                prototype.name = name
                prototype.icon = nil
                prototype.icons = graphics.icons(item, tier)
                prototype.localised_name = localised_name
                prototype.localised_description = description
                prototype.hidden_in_factoriopedia = false
                prototype.factoriopedia_alternative = nil
                prototype.order = (item.order or "") .. "[cold-chain]-" .. tier
            end
            new_entity.minable.result = name
            new_entity.minable.results = nil
            new_entity.placeable_by = {item = name, count = 1}
            -- Inherit native fast replacement; only the distinct powered
            -- warehouse has an explicit next-upgrade target.
            new_entity.fast_replaceable_group = equipment.type ~= "cargo-wagon"
                and (entity.fast_replaceable_group or (equipment.freezing and "cold-chain-" .. ordinary)) or nil
            new_entity.next_upgrade = equipment.freezing and tier == 1
                and thermal.variant_name(equipment, 4) or nil
            if equipment.type == "cargo-wagon" then
                new_entity.color = graphics.tints[tier]
                new_entity.allow_manual_color = false
            else
                for _, field in ipairs({
                    "picture", "platform_picture", "hand_base_picture",
                    "hand_open_picture", "hand_closed_picture",
                }) do
                    graphics.tint_graphics(new_entity[field], graphics.tints[tier])
                end
            end
            if item.dark_background_icons and #item.dark_background_icons > 0 then
                new_item.dark_background_icons = graphics.icons({icons = item.dark_background_icons, icon_size = item.icon_size}, tier)
            end
            if equipment.type == "container" or equipment.type == "logistic-container" then
                if not graphics.add_building_tier_mark(new_entity, tier) then
                    local function describe(value)
                        if type(value) ~= "table" then return type(value) end
                        local keys = {}
                        for key, child in pairs(value) do
                            keys[#keys + 1] = tostring(key) .. ":" .. type(child)
                        end
                        table.sort(keys)
                        return table.concat(keys, ",")
                    end
                    error("Could not add tier mark to storage building " .. name
                        .. " (picture=" .. describe(new_entity.picture)
                        .. "; pictures=" .. describe(new_entity.pictures)
                        .. "; animation=" .. describe(new_entity.animation)
                        .. "; animations=" .. describe(new_entity.animations)
                        .. "; stateless_visualisation=" .. describe(new_entity.stateless_visualisation)
                        .. "; stateless_visualisation_variations=" .. describe(new_entity.stateless_visualisation_variations)
                        .. "; graphics_set=" .. describe(new_entity.graphics_set) .. ")")
                end
            else
                assert(graphics.add_stateless_tier_mark(new_entity, tier),
                    "Could not add in-world tier mark to " .. equipment.kind .. " " .. name)
            end
            if equipment.kind == "loader" then
                -- Leave the original mechanical belt animation/speed intact.
                graphics.tint_graphics(new_entity.structure, graphics.tints[tier])
                local source_pipe = data.raw["storage-tank"][ordinary .. "-pipe"]
                if source_pipe then
                    local pipe = table.deepcopy(source_pipe)
                    pipe.name = name .. "-pipe"
                    pipe.localised_name = localised_name
                    data:extend({pipe})
                end
            end
            new_item.place_result = name
            local previous = tier == 1 and ordinary or thermal.variant_name(equipment, 1)
            local inputs = {ingredient(previous, 1)}
            if tier <= 3 then
                local units = equipment.units
                if equipment.kind == "loader" then
                    -- 2 units at 15 items/s; one extra per additional 15/s.
                    units = math.max(2, 1 + math.ceil(entity.speed / 0.03125))
                end
                inputs[#inputs + 1] = ingredient(thermal.unit_name(tier), units)
            else
                inputs[#inputs + 1] = ingredient("heat-exchanger", 2)
                inputs[#inputs + 1] = ingredient("processing-unit", 2)
                inputs[#inputs + 1] = ingredient("electric-engine-unit", 4)
            end
            local variant_recipe = recipe(name, inputs, 1, localised_name, description, tier)
            do
                -- Factoriopedia explains the research gate without adding a
                -- static unlock effect (which would bypass the other gate).
                variant_recipe.alternative_unlock_methods = {spec.id}
                variant_recipe.localised_description = {"cold-chain.conditional-recipe", description}
            end
            data:extend({new_entity, new_item, variant_recipe})
        end
    end
end

-- Outside PyIndustry, reuse the established preservation-warehouse identity
-- as the powered deep freezer. Do not create a duplicate freezer entity/item.
-- In PyIndustry, the ordinary Py warehouse has its own generated freezer;
-- preservation-warehouse remains only as a legacy migration source.
if not data.raw.container["freezing-py-warehouse-basic"] then
    local freezer = assert(data.raw.container["preservation-warehouse"],
        "Missing standalone preservation warehouse")
    local item = assert(data.raw.item["preservation-warehouse"],
        "Missing standalone preservation warehouse item")
    local freezer_recipe = assert(data.raw.recipe["preservation-warehouse"],
        "Missing standalone preservation warehouse recipe")
    freezer_recipe.ingredients = {
        ingredient("refrigerated-steel-chest", 4),
        ingredient("heat-exchanger", 2),
        ingredient("processing-unit", 2),
        ingredient("electric-engine-unit", 4),
    }
    freezer_recipe.enabled = false
    freezer_recipe.alternative_unlock_methods = {thermal.tiers[4].id}
    freezer_recipe.localised_description = {
        "cold-chain.conditional-recipe", {"cold-chain.freezing-description"},
    }
    freezer.localised_description = {"cold-chain.freezing-description"}
    item.localised_description = {"cold-chain.freezing-description"}
end

-- New powered freezer entities use the cold proxy. The old warehouse proxy
-- remains available for Py legacy saves until the P4 migration.
local freezer = data.raw.container["freezing-py-warehouse-basic"]
    or data.raw.container["preservation-warehouse"]
local proxy = table.deepcopy(assert(
    data.raw["electric-energy-interface"]["electric-energy-interface"],
    "Missing native electric-energy-interface prototype"))
proxy.name = "cold-chain-power-proxy"
local watts = settings.startup["fridge-power-consumption"].value
local capacity = settings.startup["fridge-power-capacity"].value
if mods["pyhardmode"] then
    -- Preserve PyHard's existing 1.5x maintenance and 3x thermal capacity.
    watts = watts * 1.5
    capacity = capacity * 3
end
proxy.icon = "__pyColdChainLogistics__/graphics/icons/preservation-warehouse.png"
proxy.icon_size = 256
proxy.energy_source = {
    type = "electric",
    usage_priority = "secondary-input",
    buffer_capacity = capacity .. "MJ",
    input_flow_limit = (watts * 3) .. "MW",
    output_flow_limit = "0W",
}
proxy.energy_usage = watts .. "MW"
proxy.energy_production = "0W"
-- Reuse the existing roboport's native Space Age heating requirement. The
-- EII is a FreezableEntity, so no second sensor entity is needed.
if mods["space-age"] then
    proxy.heating_energy = data.raw.roboport["warehouse-power-proxy"].heating_energy
end
proxy.localised_name = table.deepcopy(freezer.localised_name or {"cold-chain.freezing-warehouse"})
proxy.gui_mode = "none"
proxy.picture = {filename = "__core__/graphics/empty.png", width = 1, height = 1}
proxy.pictures, proxy.animation, proxy.animations = nil, nil, nil
proxy.collision_box = table.deepcopy(freezer.collision_box)
proxy.selection_box = {{-0.3, -0.3}, {0.3, 0.3}}
proxy.collision_mask = {layers = {}}
proxy.flags = {
    "not-blueprintable", "not-deconstructable", "placeable-off-grid",
    "not-on-map", "not-repairable", "not-upgradable",
}
proxy.selection_priority = 1
proxy.selectable_in_game = false
proxy.minable, proxy.placeable_by = nil, nil
proxy.allow_copy_paste = false
if mods["space-age"] then proxy.surface_conditions = {} end
data:extend({proxy})

if mods["space-age"] then
    -- Retain the obsolete sensor prototype only so saves from the unreleased
    -- two-proxy development build can load; runtime initialization removes it.
    local heat_proxy = table.deepcopy(data.raw.roboport["warehouse-power-proxy"])
    heat_proxy.name = "cold-chain-heat-proxy"
    heat_proxy.localised_name = table.deepcopy(
        freezer.localised_name or {"cold-chain.freezing-warehouse"})
    -- No current runtime code creates this entity. It exists only for cleanup
    -- of saves created while the earlier two-proxy experiment was in use.
    heat_proxy.energy_usage = "0W"
    heat_proxy.energy_source.input_flow_limit = "0W"
    heat_proxy.energy_source.output_flow_limit = "0W"
    heat_proxy.energy_source.buffer_capacity = "1J"
    heat_proxy.energy_source.drain = "0W"
    heat_proxy.recharge_minimum = "0J"
    heat_proxy.charging_energy = "0W"
    heat_proxy.collision_box = table.deepcopy(freezer.collision_box)
    heat_proxy.collision_mask = {layers = {}}
    heat_proxy.surface_conditions = {}
    data:extend({heat_proxy})
end
