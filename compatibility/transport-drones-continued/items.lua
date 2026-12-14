local transport_drones = require("shared.transport-drones")
local thermal = require("shared.thermal")
local graphics = require("prototypes.thermal-graphics")

local transport_drones_version = mods[transport_drones.mod_name]
assert(transport_drones.supported_versions[transport_drones_version],
    "Unsupported Transport Drones version while creating refrigerated depot items: "
        .. tostring(transport_drones_version)
        .. "; supported versions are " .. transport_drones.supported_versions_text)

-- Transport Drones creates its request-recipe prototypes in data-final-fixes.
-- Create these visible item prototypes in data-updates so that upstream sees
-- them when it builds the request-recipe catalogue.
for _, family in ipairs(transport_drones.families) do
    local source_item = assert(data.raw.item[family.base_item],
        "Missing Transport Drones source item " .. family.base_item)

    for tier = 1, transport_drones.tier_count do
        local variant = family.variants[tier]
        local item_name = variant.item
        assert(not data.raw.item[item_name],
            "Refrigerated Transport Drones item already exists: " .. item_name)

        local item = table.deepcopy(source_item)
        item.name = item_name
        -- Keep a valid upstream place_result until the matching refrigerated
        -- entity is added in data-final-fixes after Transport Drones runs.
        item.place_result = family.base_entity
        item.icon = nil
        item.icons = graphics.icons(source_item, tier)
        item.localised_name = {
            "cold-chain.refrigerated-variant",
            source_item.localised_name or {"item-name." .. family.base_item},
            tostring(tier),
        }
        item.localised_description = {
            "cold-chain.refrigeration-description",
            tostring(thermal.tiers[tier].rate),
        }
        item.hidden_in_factoriopedia = false
        item.factoriopedia_alternative = nil
        item.order = (source_item.order or "z") .. "[cold-chain]-" .. tier

        if source_item.dark_background_icons and #source_item.dark_background_icons > 0 then
            item.dark_background_icons = graphics.icons({
                icons = source_item.dark_background_icons,
                icon_size = source_item.icon_size,
            }, tier)
        end

        data:extend({item})
    end
end
