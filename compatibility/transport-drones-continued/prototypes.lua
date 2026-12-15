local transport_drones = require("shared.transport-drones")
local thermal = require("shared.thermal")
local graphics = require("prototypes.thermal-graphics")

local transport_drones_version = mods[transport_drones.mod_name]
assert(transport_drones.supported_versions[transport_drones_version],
    "pyColdChainLogistics: unsupported Transport Drones (Continuous) version "
        .. tostring(transport_drones_version)
        .. "; supported versions are " .. transport_drones.supported_versions_text)

local function source_prototype(type_name, name)
    local group = assert(data.raw[type_name], "Missing prototype type " .. type_name)
    return assert(group[name],
        "Transport Drones " .. transport_drones_version .. " is missing " .. type_name .. "/" .. name)
end

local function assert_name_available(type_name, name)
    assert(not data.raw[type_name][name],
        "pyColdChainLogistics prototype name already exists: " .. type_name .. "/" .. name)
end

local function has_mining_result(minable, item_name)
    if not minable then return false end
    if minable.result ~= nil then
        return minable.results == nil and minable.result == item_name
    end
    local matches = 0
    for _, result in ipairs(minable.results or {}) do
        if result.name == item_name and (result.type == nil or result.type == "item") then
            matches = matches + 1
        end
    end
    return matches == 1
end

local function set_mining_result(prototype, source_item_name, item_name)
    local minable = assert(prototype.minable,
        "Transport Drones source entity has no mining result: " .. prototype.name)
    if minable.result ~= nil then
        assert(minable.results == nil and minable.result == source_item_name,
            "Unexpected Transport Drones mining result for " .. prototype.name
                .. ": expected " .. source_item_name .. ", got " .. serpent.line(minable))
        minable.result = item_name
        return
    end

    local matches = 0
    for _, result in ipairs(assert(minable.results,
        "Transport Drones source entity has no mining products: " .. prototype.name)) do
        if result.name == source_item_name and (result.type == nil or result.type == "item") then
            result.name = item_name
            matches = matches + 1
        end
    end
    assert(matches == 1,
        "Unexpected Transport Drones mining products for " .. prototype.name
            .. ": expected exactly one " .. source_item_name .. ", got "
            .. serpent.line(minable))
end

local function set_placeable_by(prototype, item_name)
    -- The request depot's upstream placeable_by metadata differs from the
    -- supply depot. The refrigerated item is the only valid placement item.
    prototype.placeable_by = {item = item_name, count = 1}
end

local function tint_entity_graphics(prototype, tier)
    local tint = graphics.tints[tier]
    for _, field in ipairs({
        "picture", "pictures", "platform_picture",
        "hand_base_picture", "hand_open_picture", "hand_closed_picture",
        "animation", "animations", "graphics_set", "structure",
        "working_visualisations",
    }) do
        graphics.tint_graphics(prototype[field], tint)
    end
    if prototype.color then prototype.color = tint end
end

local function ingredient(name, amount)
    return {type = "item", name = name, amount = amount}
end

local families = {
    {
        base_item = "supply-depot",
        base_entity = "supply-depot-machine",
        base_recipe = "supply-depot",
        variants = transport_drones.supply,
        chest_field = "chests",
        source_chest_name = transport_drones.source_supply_chest_name,
    },
    {
        base_item = "request-depot-item",
        base_entity = "request-depot-item",
        base_recipe = "request-depot-item",
        variants = transport_drones.request,
        chest_field = "stock",
        source_chest_name = transport_drones.source_request_stock_name,
    },
}

for _, family in ipairs(families) do
    local source_item = source_prototype("item", family.base_item)
    local source_entity = source_prototype("assembling-machine", family.base_entity)
    local source_recipe = source_prototype("recipe", family.base_recipe)

    assert(source_item.place_result == family.base_entity,
        "Unexpected Transport Drones place result for " .. family.base_item)
    assert(has_mining_result(source_entity.minable, family.base_item),
        "Unexpected Transport Drones mining result for " .. family.base_entity
            .. ": expected " .. family.base_item .. ", got "
            .. serpent.line(source_entity.minable))

    for tier = 1, transport_drones.tier_count do
        local variant = family.variants[tier]
        local item_name = variant.item
        local entity_name = family.base_entity == "supply-depot-machine"
            and variant.machine or variant.entity
        local previous_item = tier == 1 and family.base_item
            or family.variants[tier - 1].item
        local tier_spec = assert(thermal.tiers[tier], "Missing thermal tier " .. tier)
        local localised_name = {
            "cold-chain.refrigerated-variant",
            source_entity.localised_name or {"entity-name." .. family.base_entity},
            tostring(tier),
        }
        local description = {
            "cold-chain.refrigeration-description",
            tostring(tier_spec.rate),
        }

        local item = assert(data.raw.item[item_name],
            "Missing early refrigerated Transport Drones item " .. item_name)
        assert_name_available("assembling-machine", entity_name)
        assert_name_available("recipe", item_name)
        assert(data.raw.item[previous_item], "Missing upgrade input item " .. previous_item)
        assert(data.raw.item[thermal.unit_name(tier)], "Missing cooling unit " .. thermal.unit_name(tier))

        item.place_result = entity_name
        item.icon = nil
        item.icons = graphics.icons(source_item, tier)
        item.localised_name = localised_name
        item.localised_description = description
        item.hidden_in_factoriopedia = false
        item.factoriopedia_alternative = nil
        item.order = (source_item.order or "") .. "[cold-chain]-" .. tier
        item.dark_background_icons = nil
        if source_item.dark_background_icons and #source_item.dark_background_icons > 0 then
            item.dark_background_icons = graphics.icons({
                icons = source_item.dark_background_icons,
                icon_size = source_item.icon_size,
            }, tier)
        end

        local entity = table.deepcopy(source_entity)
        entity.name = entity_name
        entity.icon = nil
        entity.icons = graphics.icons(source_item, tier)
        entity.localised_name = localised_name
        entity.localised_description = description
        entity.hidden_in_factoriopedia = false
        entity.factoriopedia_alternative = nil
        entity.order = item.order
        set_mining_result(entity, family.base_item, item_name)
        set_placeable_by(entity, item_name)
        tint_entity_graphics(entity, tier)
        assert(graphics.add_building_tier_mark(entity, tier),
            "Could not add tier mark to Transport Drones depot " .. entity_name)

        local recipe = table.deepcopy(source_recipe)
        recipe.name = item_name
        recipe.enabled = false
        recipe.hidden = false
        recipe.hidden_in_factoriopedia = false
        recipe.ingredients = {
            ingredient(previous_item, 1),
            ingredient(thermal.unit_name(tier), transport_drones.cooling_units_per_depot),
        }
        recipe.results = {ingredient(item_name, 1)}
        recipe.result = nil
        recipe.result_count = nil
        recipe.normal = nil
        recipe.expensive = nil
        recipe.main_product = item_name
        recipe.localised_name = localised_name
        recipe.localised_description = {"cold-chain.conditional-recipe", description}
        recipe.alternative_unlock_methods = {tier_spec.id}
        recipe.order = item.order

        local additions = {entity, recipe}
        local chest_names = variant[family.chest_field]
        for _, quality in ipairs(transport_drones.qualities) do
            local source_chest_name = family.source_chest_name(quality.level)
            local source_chest = source_prototype("container", source_chest_name)
            local chest_name = chest_names[quality.level]
            assert_name_available("container", chest_name)
            assert(source_chest.inventory_size,
                "Transport Drones source cargo chest has no inventory size: " .. source_chest_name)
            assert(has_mining_result(source_chest.minable, family.base_item),
                "Unexpected Transport Drones cargo chest mining result: " .. source_chest_name
                    .. ": " .. serpent.line(source_chest.minable))

            local chest = table.deepcopy(source_chest)
            chest.name = chest_name
            chest.localised_name = localised_name
            chest.localised_description = description
            chest.icon = nil
            chest.icons = graphics.icons(source_item, tier)
            set_mining_result(chest, family.base_item, item_name)
            set_placeable_by(chest, item_name)
            tint_entity_graphics(chest, tier)

            assert(chest.inventory_size == source_chest.inventory_size,
                "Refrigerated cargo chest capacity changed for " .. chest_name)
            additions[#additions + 1] = chest
        end

        data:extend(additions)
        log("pyColdChainLogistics: registered refrigerated Transport Drones depot "
            .. entity_name .. " with " .. transport_drones.cooling_units_per_depot
            .. " cooling units")
    end
end
