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
        ["moss"] = true, ["meat"] = true, ["rendering"] = true,
        ["bio-scafold"] = true, ["zipir-carcass"] = true,
        ["zipir-improved"] = true, ["cridren"] = true,
        ["adrenal-cortex"] = true, ["acetaldehyde"] = true,
        ["wood-seedling"] = true, ["auog-recharge"] = true
    }
    local recipe_count = 0
    for name, recipe in pairs(prototypes.recipe) do
        if recipe_names[string.lower(name):match("^[^%-]+") or string.lower(name)]
            or string.find(string.lower(name), "moss", 1, true)
            or string.find(string.lower(name), "meat", 1, true)
            or string.find(string.lower(name), "render", 1, true)
            or string.find(string.lower(name), "bio%-scafold")
            or string.find(string.lower(name), "zipir%-improved")
            or string.find(string.lower(name), "cridren", 1, true)
            or string.find(string.lower(name), "adrenal%-cortex")
            or string.find(string.lower(name), "acetaldehyde", 1, true)
            or string.find(string.lower(name), "wood%-seedling") then
            recipe_count = recipe_count + 1
            local effects = recipe.allowed_effects or {}
            local categories = table.concat(recipe.categories or {}, ",")
            log(string.format(
                "[Py Cold Chain] runtime recipe probe name=%s enabled=%s hidden=%s hide_player=%s decomposition=%s intermediate=%s productivity_effect=%s maximum_productivity=%s categories=%s subgroup=%s order=%s",
                name, tostring(recipe.enabled), tostring(recipe.hidden),
                tostring(recipe.hide_from_player_crafting), tostring(recipe.allow_decomposition),
                tostring(recipe.allow_as_intermediate), tostring(effects.productivity),
                tostring(recipe.maximum_productivity), categories,
                tostring(recipe.subgroup and recipe.subgroup.name), tostring(recipe.order)
            ))
        end
    end
    log("[Py Cold Chain] runtime recipe probe count=" .. tostring(recipe_count))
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
