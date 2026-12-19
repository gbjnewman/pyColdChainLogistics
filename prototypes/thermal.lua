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

-- Outside PyIndustry there is no ordinary warehouse or Mk3 warehouse to
-- upgrade. Make a separate, equivalent deep freezer without changing the
-- old warehouse or requiring its legacy research.
if not data.raw.container["freezing-py-warehouse-basic"] then
    local source = data.raw.container["preservation-warehouse"]
    local source_item = data.raw.item["preservation-warehouse"]
    local name = "freezing-warehouse"
    local entity, item = table.deepcopy(source), table.deepcopy(source_item)
    for _, p in ipairs({entity, item}) do
        p.name, p.icon = name, nil
        p.icons = graphics.icons(source_item, 4)
        p.localised_name = {"cold-chain.freezing-warehouse"}
        p.localised_description = {"cold-chain.freezing-description"}
        p.hidden_in_factoriopedia = false
    end
    entity.minable.result = name
    entity.placeable_by = {item = name, count = 1}
    entity.next_upgrade, entity.fast_replaceable_group = nil, nil
    graphics.tint_graphics(entity.picture, graphics.tints[4])
    assert(graphics.add_building_tier_mark(entity, 4),
        "Could not add deep-freezing mark to " .. name)
    if source_item.dark_background_icons and #source_item.dark_background_icons > 0 then
        item.dark_background_icons = graphics.icons({icons = source_item.dark_background_icons, icon_size = source_item.icon_size}, 4)
    end
    item.place_result = name
    local r = recipe(name, {
        ingredient("refrigerated-steel-chest", 4),
        ingredient("heat-exchanger", 2), ingredient("processing-unit", 2),
        ingredient("electric-engine-unit", 4),
    }, 1, entity.localised_name, entity.localised_description, 4)
    r.alternative_unlock_methods = {thermal.tiers[4].id}
    r.localised_description = {"cold-chain.conditional-recipe", entity.localised_description}
    data:extend({entity, item, r})
end

-- Give the new freezer a distinct native power entity, while the legacy
-- warehouse (and platform bays) retain their old behavior and settings.
local freezer = data.raw.container["freezing-py-warehouse-basic"]
    or data.raw.container["freezing-warehouse"]
local proxy = table.deepcopy(data.raw.roboport["warehouse-power-proxy"])
proxy.name = "cold-chain-power-proxy"
-- Attribute network statistics to the freezer the proxy powers.
proxy.localised_name = table.deepcopy(freezer.localised_name or {"cold-chain.freezing-warehouse"})
proxy.collision_box = table.deepcopy(freezer.collision_box)
if mods["pyhardmode"] then
    -- PyHard heat consumers have much larger thermal inertia than their
    -- ordinary Py counterparts. Keep the existing settings as the baseline:
    -- triple capacity and increase maintenance by 50%, doubling both times.
    local watts = settings.startup["fridge-power-consumption"].value * 1.5
    local capacity = settings.startup["fridge-power-capacity"].value * 3
    proxy.energy_usage = watts .. "MW"
    proxy.energy_source.input_flow_limit = (watts * 3) .. "MW"
    proxy.energy_source.buffer_capacity = capacity .. "MJ"
    proxy.recharge_minimum = (capacity * 0.05) .. "MJ"
end
data:extend({proxy})
