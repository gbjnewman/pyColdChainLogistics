local transport_drones = require("__pyColdChainLogistics__/shared/transport-drones")
local version = mods[transport_drones.mod_name]
if not transport_drones.supported_versions[version] then return end


for _, name in ipairs({"pycc-test-spoilable", "pycc-transit-chain-start", "pycc-transit-chain-next", "pycc-transit-vanishing"}) do
    assert(data.raw.recipe["request-" .. name], "Transport Drones did not generate the test cargo request recipe: " .. name)
end

if mods["space-age"] then
    for _, name in ipairs({"pycc-transit-trigger", "pycc-transit-trigger-consumed", "biter-egg"}) do
        assert(data.raw.recipe["request-" .. name], "Missing contextual cargo request recipe: " .. name)
    end
end

-- The upstream request-recipe generator must see every refrigerated depot
-- item; otherwise these depots cannot be requested through the drone network.
for tier = 1, transport_drones.tier_count do
    for _, item_name in ipairs({
        transport_drones.supply[tier].item,
        transport_drones.request[tier].item,
    }) do
        assert(data.raw.recipe["request-" .. item_name],
            "Transport Drones did not generate a request recipe for " .. item_name)
    end
end
log("TD-SEAM refrigerated depot request recipes PASS")

-- Record the exact upstream prototype families before creating fixture aliases.
-- These observations are used to design the production quality/name adapters.
for type_name, group in pairs(data.raw) do
    for name, prototype in pairs(group) do
        if name:match("^supply%-depot%-machine")
            or name:match("^supply%-depot%-chest")
            or name:match("^request%-depot%-item")
            or name:match("^request%-depot%-stock%-chest") then
            local minable = prototype.minable
            local result = minable and minable.result or "-"
            log("TD-SOURCE prototype " .. type_name .. "/" .. name
                .. " inventory=" .. tostring(prototype.inventory_size)
                .. " quality_inventory=" .. tostring(prototype.quality_affects_inventory_size)
                .. " minable=" .. tostring(result)
                .. " fast_replaceable=" .. tostring(prototype.fast_replaceable_group)
                .. " next_upgrade=" .. tostring(prototype.next_upgrade)
                .. " placeable_by=" .. tostring(prototype.placeable_by and prototype.placeable_by.item))
        end
    end
end

for _, name in ipairs({"supply-depot", "request-depot-item"}) do
    for type_name, group in pairs(data.raw) do
        local prototype = group[name]
        if prototype then
            log("TD-SOURCE prototype " .. type_name .. "/" .. name
                .. " place_result=" .. tostring(prototype.place_result)
                .. " enabled=" .. tostring(prototype.enabled)
                .. " hidden=" .. tostring(prototype.hidden))
        end
    end
end

for _, name in ipairs({"supply-depot", "request-depot-item"}) do
    local recipe = assert(data.raw.recipe[name], "Missing source recipe " .. name)
    local ingredients = {}
    for _, ingredient in ipairs(recipe.ingredients or {}) do
        ingredients[#ingredients + 1] = ingredient.name .. ":" .. tostring(ingredient.amount)
    end
    log("TD-SOURCE recipe " .. name .. " enabled=" .. tostring(recipe.enabled)
        .. " hidden=" .. tostring(recipe.hidden) .. " ingredients=" .. table.concat(ingredients, ","))
end

for name, quality in pairs(data.raw.quality or {}) do
    log("TD-SOURCE quality " .. name
        .. " level=" .. tostring(quality.level)
        )
end

-- Check the authored prototype fields separately from engine-resolved groups.
for tier = 1, transport_drones.tier_count do
    local supply,request = transport_drones.supply[tier],transport_drones.request[tier]
    for _,pair in ipairs({
        {type="assembling-machine",base="supply-depot-machine",variant=supply.machine},
        {type="assembling-machine",base="request-depot-item",variant=request.entity},
        {type="container",base="supply-depot-chest",variant=supply.chests[0]},
        {type="container",base="request-depot-stock-chest",variant=request.stock[0]},
    }) do
        local base,variant = data.raw[pair.type][pair.base],data.raw[pair.type][pair.variant]
        log("TD-LIFECYCLE authored upgrade: " .. pair.base .. "=" .. tostring(base.fast_replaceable_group)
            .. " " .. pair.variant .. "=" .. tostring(variant.fast_replaceable_group))
        assert(base.fast_replaceable_group == variant.fast_replaceable_group,
            "Authored fast-replacement group differs: " .. pair.variant)
        assert(base.next_upgrade == variant.next_upgrade,
            "Authored next upgrade differs: " .. pair.variant)
    end
end

-- Create only normal-quality fixture aliases. No recipes or production variants.
local function alias(original, name)
    local found
    for _, group in pairs(data.raw) do
        local prototype = group[original]
        if prototype and prototype.collision_box and prototype.selection_box then
            assert(not found, "Ambiguous depot entity " .. original)
            found = prototype
        end
    end
    assert(found, "Missing depot entity " .. original)
    local copy = table.deepcopy(found)
    copy.name = name
    data:extend({copy})
    log("TD-SEAM prototype PASS: " .. name .. " (" .. found.type .. ")")
end

alias("supply-depot-machine", "pycc-seam-supply-machine")
alias("request-depot-item", "pycc-seam-request")
alias("supply-depot-chest", "pycc-seam-supply-chest")
alias("request-depot-stock-chest", "pycc-seam-request-stock")
