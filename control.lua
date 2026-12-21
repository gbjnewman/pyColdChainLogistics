local Perishables = require("shared.perishables")
local PodRuntime = require("runtime.pods")
PodRuntime.register_events()

local function log_runtime_weight_probes()
    local ok, constants = pcall(function() return prototypes.utility_constants end)
    if ok and constants then
        log(string.format("[Py Cold Chain] runtime weight constants default_item=%s default_rocket=%s",
            tostring(constants.default_item_weight), tostring(constants.default_rocket_lift_weight)))
    end
    for _, name in ipairs({
        "meat", "fish-egg", "acetaldehyde", "adaptable-automucosa", "adrenal-cortex",
        "wood-seedling", "skin-zipir", "cridren", "fish", "bonemeal", "bio-scafold",
        "wood-seeds", "moss", "zipir-carcass", "caged-ulric", "chitin",
        "sodium-alginate", "bonemeal", "stone-wool", "fawogae-substrate",
        "zipir1", "reca", "antiviral", "gh", "caged-arthurian", "cridren-seeds",
        "soil", "barrel", "silver-plate", "yaedols", "used-auog"
    }) do
        local item = prototypes.item[name]
        if item then
            log(string.format("[Py Cold Chain] runtime weight probe item=%s weight=%s stack=%s subgroup=%s",
                name, tostring(item.weight), tostring(item.stack_size),
                tostring(item.subgroup and item.subgroup.name)))
        end
    end
    local recipe_names = {
        "Moss-1", "Moss-1-chlorinated", "moss-zn", "moss-mk02",
        "rendering", "auog-recharge-glowing-mushroom-mk01",
        "full-render-ulrics", "bonemeal-to-bones-and-meat", "print-meat",
        "bio-scafold", "bio-scafold-2", "zipir-carcass", "zipir-improved-10",
        "cridren-1", "acetaldehyde-1", "wood-seedling"
    }
    for _, name in ipairs(recipe_names) do
        local recipe = prototypes.recipe[name]
        if recipe then
            local effects = recipe.allowed_effects or {}
            local ingredients, products = {}, {}
            for _, ingredient in ipairs(recipe.ingredients or {}) do
                ingredients[#ingredients + 1] = string.format("%s:%s:%s",
                    tostring(ingredient.type), tostring(ingredient.name), tostring(ingredient.amount))
            end
            for index, product in ipairs(recipe.products or {}) do
                local ok, amount = pcall(function() return recipe:get_product_amount(index) end)
                products[#products + 1] = string.format(
                    "%s:%s:amount=%s:ignored_productivity=%s:ignored_stats=%s:catalyst=%s:extra=%s:probability=%s",
                    tostring(product.type), tostring(product.name), tostring(ok and amount or "error"),
                    tostring(product.ignored_by_productivity), tostring(product.ignored_by_stats),
                    tostring(product.catalyst_amount), tostring(product.extra_count_fraction),
                    tostring(product.probability))
            end
            log(string.format(
                "[Py Cold Chain] runtime recipe probe name=%s enabled=%s hidden=%s hide_player=%s decomposition=%s intermediate=%s productivity_effect=%s maximum_productivity=%s categories=%s subgroup=%s order=%s ingredients=[%s] products=[%s]",
                name, tostring(recipe.enabled), tostring(recipe.hidden),
                tostring(recipe.hide_from_player_crafting), tostring(recipe.allow_decomposition),
                tostring(recipe.allow_as_intermediate), tostring(effects.productivity),
                tostring(recipe.maximum_productivity), table.concat(recipe.categories or {}, ","),
                tostring(recipe.subgroup and recipe.subgroup.name), tostring(recipe.order),
                table.concat(ingredients, ","), table.concat(products, ",")
            ))
        end
    end
end

local function log_runtime_perishable_audit()
    log_runtime_weight_probes()
    if not prototypes.quality or not prototypes.quality.normal then
        log("[Py Cold Chain] Runtime perishable prototype audit skipped: normal quality prototype unavailable")
        return
    end

    local qualities = Perishables.get_supported_qualities(prototypes.quality)

    local active_mods = script.active_mods or {}
    local eligible = {}

    for name, prototype in pairs(prototypes.item) do
        local quality_results = {}
        for _, quality in ipairs(qualities) do
            local ok, accepted = pcall(Perishables.is_eligible, prototype, active_mods, quality.prototype)
            if not ok then
                log("[Py Cold Chain] Runtime perishable eligibility error for " .. name .. ": " .. tostring(accepted))
            elseif accepted then
                local ticks = Perishables.get_spoil_ticks(prototype, quality.prototype)
                quality_results[#quality_results + 1] = quality.name .. ":" .. tostring(ticks)
            end
        end

        if #quality_results > 0 then
            local subgroup = prototype.subgroup
            eligible[#eligible + 1] = {
                name = name,
                stack_size = prototype.stack_size,
                weight = prototype.weight,
                subgroup = subgroup and subgroup.name or nil,
                qualities = table.concat(quality_results, ",")
            }
        end
    end

    table.sort(eligible, function(a, b)
        return a.name < b.name
    end)

    log(string.format(
        "[Py Cold Chain] Runtime perishable prototype audit: %d eligible across %d qualities",
        #eligible,
        #qualities
    ))

    for _, item in ipairs(eligible) do
        log(string.format(
            "[Py Cold Chain] runtime eligible: %s stack=%s weight=%s subgroup=%s spoil_ticks_by_quality=%s",
            item.name,
            tostring(item.stack_size),
            tostring(item.weight),
            tostring(item.subgroup),
            item.qualities
        ))
    end
end

local function initialise()
    PodRuntime.init()
    log_runtime_perishable_audit()
    PodRuntime.audit_generated_weights()
end

script.on_init(initialise)
script.on_configuration_changed(initialise)
