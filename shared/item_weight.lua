local M = {}

local function is_flag_set(flags, wanted)
    if type(flags) ~= "table" then return false end
    if flags[wanted] == true then return true end
    for _, flag in pairs(flags) do
        if flag == wanted then return true end
    end
    return false
end

local function entry_name(entry)
    if type(entry) ~= "table" then return nil end
    return entry.name or entry[1]
end

local function entry_type(entry)
    return type(entry) == "table" and (entry.type or "item") or "item"
end

local function entry_amount(entry)
    if type(entry) ~= "table" then return 1 end
    if type(entry.amount) == "number" then return entry.amount end
    if type(entry.amount_min) == "number" and type(entry.amount_max) == "number" then
        return (entry.amount_min + entry.amount_max) / 2
    end
    if type(entry[2]) == "number" then return entry[2] end
    return 1
end

local function product_amount(product, allow_productivity)
    local amount = entry_amount(product)
    local probability = type(product.probability) == "number" and product.probability or 1
    local extra = type(product.extra_count_fraction) == "number" and product.extra_count_fraction or 0
    local expected = amount * probability + extra
    if allow_productivity then
        local ignored = type(product.ignored_by_productivity) == "number"
            and product.ignored_by_productivity
            or (type(product.ignored_by_stats) == "number" and product.ignored_by_stats or 0)
        expected = math.max(0, expected - ignored)
    end
    return expected
end

local function products_for(recipe)
    if type(recipe.results) == "table" then return recipe.results end
    if type(recipe.result) == "string" then
        return {{type = "item", name = recipe.result, amount = recipe.result_count or 1}}
    end
    return {}
end

local function category(recipe)
    if type(recipe.categories) == "table" then
        local first = recipe.categories[1]
        if type(first) == "string" and first ~= "" then return first end
        if type(first) == "table" and type(first.name) == "string" then return first.name end
    end
    if type(recipe.category) == "string" and recipe.category ~= "" then
        return recipe.category
    end
    return "crafting"
end

local function uses_as_catalyst(recipe, item_name, products)
    local returns_catalyst = false
    for _, product in ipairs(products) do
        if entry_type(product) == "item" and entry_name(product) == item_name
            and type(product.catalyst_amount) == "number" and product.catalyst_amount > 0 then
            returns_catalyst = true
            break
        end
    end
    if not returns_catalyst then return false end
    for _, ingredient in ipairs(recipe.ingredients or {}) do
        if entry_type(ingredient) == "item" and entry_name(ingredient) == item_name then
            return true
        end
    end
    return false
end

local diagnostic_items = {
    ["meat"] = true,
    ["fish-egg"] = true,
    ["acetaldehyde"] = true,
    ["adaptable-automucosa"] = true,
    ["adrenal-cortex"] = true,
    ["wood-seedling"] = true,
    ["fish-egg-mk02"] = true,
    ["skin-zipir"] = true,
    ["cridren"] = true,
    ["fish"] = true,
    ["bonemeal"] = true,
    ["bio-scafold"] = true,
    ["wood-seeds"] = true,
    ["moss"] = true,
    ["zipir-carcass"] = true,
    ["chitin"] = true,
    ["sodium-alginate"] = true,
    ["stone-wool"] = true,
    ["fawogae-substrate"] = true,
    ["zipir1"] = true,
    ["reca"] = true,
    ["antiviral"] = true,
    ["gh"] = true,
    ["caged-arthurian"] = true,
    ["cridren-seeds"] = true,
    ["soil"] = true,
    ["barrel"] = true,
    ["silver-plate"] = true,
    ["yaedols"] = true,
    ["used-auog"] = true
}

local function describe_entries(entries, products, allow_productivity)
    local output = {}
    for _, entry in ipairs(entries or {}) do
        local label
        if products then
            label = string.format("%s:%s:expected=%s:ignored_productivity=%s:ignored_stats=%s:extra_fraction=%s:probability=%s",
                entry_type(entry), tostring(entry_name(entry)),
                tostring(product_amount(entry, allow_productivity)),
                tostring(entry.ignored_by_productivity), tostring(entry.ignored_by_stats),
                tostring(entry.extra_count_fraction), tostring(entry.probability))
        else
            label = string.format("%s:%s:%s", entry_type(entry), tostring(entry_name(entry)),
                tostring(entry_amount(entry)))
        end
        output[#output + 1] = label
    end
    return table.concat(output, ",")
end

local function candidate_less(a, b)
    if a.exact ~= b.exact then return a.exact end
    if a.catalyst ~= b.catalyst then return not a.catalyst end
    if a.intermediate ~= b.intermediate then return a.intermediate end
    if a.category_order ~= b.category_order then return a.category_order < b.category_order end
    if a.subgroup_order ~= b.subgroup_order then return a.subgroup_order < b.subgroup_order end
    if a.order ~= b.order then return a.order < b.order end
    return a.name < b.name
end

local function prototype_name(value)
    if type(value) == "table" then return value.name end
    return value
end

local function main_product_name(recipe, products)
    if type(recipe.main_product) == "string" then
        if recipe.main_product ~= "" then return recipe.main_product end
        return nil
    end
    if #products == 1 and entry_type(products[1]) == "item" then
        return entry_name(products[1])
    end
    return nil
end

local function build_recipe_index(recipe_prototypes, items, data_raw)
    local index = {}
    local categories = data_raw["recipe-category"] or {}
    local subgroups = data_raw["item-subgroup"] or {}

    for recipe_name, recipe in pairs(recipe_prototypes or {}) do
        if type(recipe) == "table" and recipe.hidden ~= true and recipe.allow_decomposition ~= false then
            local products = products_for(recipe)
            local main_name = main_product_name(recipe, products)
            local main_item = main_name and items[main_name] or nil
            local category_name = category(recipe)
            local category_prototype = categories[category_name]
            local subgroup_name = prototype_name(recipe.subgroup)
                or prototype_name(main_item and main_item.subgroup)
                or ""
            local subgroup_prototype = subgroups[subgroup_name]
            local order = type(recipe.order) == "string" and recipe.order or ""

            local seen = {}
            for _, product in ipairs(products) do
                local item_name = entry_name(product)
                if entry_type(product) == "item" and item_name and not seen[item_name] then
                    seen[item_name] = true
                    local candidates = index[item_name]
                    if not candidates then
                        candidates = {}
                        index[item_name] = candidates
                    end
                    candidates[#candidates + 1] = {
                        name = recipe_name,
                        recipe = recipe,
                        exact = recipe_name == item_name,
                        catalyst = uses_as_catalyst(recipe, item_name, products),
                        intermediate = recipe.allow_as_intermediate ~= false,
                        category_name = category_name,
                        subgroup_name = subgroup_name,
                        category_order = category_prototype and category_prototype.order or "",
                        subgroup_order = subgroup_prototype and subgroup_prototype.order or "",
                        order = order
                    }
                end
            end
        end
    end

    for item_name, candidates in pairs(index) do
        table.sort(candidates, candidate_less)
        if diagnostic_items[item_name] then
            local item = items[item_name]
            log(string.format(
                "[Py Cold Chain] weight diagnostic item=%s stack=%s subgroup=%s order=%s weight=%s coefficient=%s",
                item_name, tostring(item and item.stack_size),
                tostring(prototype_name(item and item.subgroup)), tostring(item and item.order),
                tostring(item and item.weight), tostring(item and item.ingredient_to_weight_coefficient)
            ))
            local candidate_limit = (item_name == "meat" or item_name == "moss") and 30 or 8
            for rank = 1, math.min(#candidates, candidate_limit) do
                local candidate = candidates[rank]
                log(string.format(
                    "[Py Cold Chain] weight candidate item=%s rank=%d recipe=%s exact=%s catalyst=%s intermediate=%s category=%s legacy_category=%s category_order=%s subgroup=%s subgroup_order=%s order=%s main_product=%s hidden=%s hide_player=%s enabled=%s decomposition=%s intermediate_flag=%s productivity=%s categories=%s ingredients=[%s] products=[%s]",
                    item_name, rank, candidate.name, tostring(candidate.exact), tostring(candidate.catalyst),
                    tostring(candidate.intermediate), tostring(candidate.category_name),
                    tostring(candidate.recipe.category), tostring(candidate.category_order),
                    tostring(candidate.subgroup_name), tostring(candidate.subgroup_order),
                    tostring(candidate.order), tostring(candidate.recipe.main_product),
                    tostring(candidate.recipe.hidden), tostring(candidate.recipe.hide_from_player_crafting),
                    tostring(candidate.recipe.enabled), tostring(candidate.recipe.allow_decomposition),
                    tostring(candidate.recipe.allow_as_intermediate), tostring(candidate.recipe.allow_productivity),
                    table.concat(candidate.recipe.categories or {}, ","),
                    describe_entries(candidate.recipe.ingredients, false),
                    describe_entries(products_for(candidate.recipe), true, candidate.recipe.allow_productivity == true)
                ))
            end
        end
    end
    return index
end
local function build_context(data_raw)
    local items = {}
    for _, prototypes in pairs(data_raw) do
        if type(prototypes) == "table" then
            for name, prototype in pairs(prototypes) do
                if type(prototype) == "table"
                    and type(prototype.stack_size) == "number"
                    and prototype.stack_size > 0 then
                    items[name] = prototype
                end
            end
        end
    end
    local recipe_index = build_recipe_index(data_raw.recipe, items, data_raw)

    local constants_collection = data_raw["utility-constants"] or {}
    local constants = constants_collection.default
    if not constants then
        for _, candidate in pairs(constants_collection) do
            constants = candidate
            break
        end
    end
    if not constants then return nil, "utility constants unavailable" end

    local default_weight = constants.default_item_weight
    local rocket_weight = constants.default_rocket_lift_weight or constants.rocket_lift_weight
    if type(default_weight) ~= "number" or type(rocket_weight) ~= "number"
        or default_weight < 0 or rocket_weight <= 0 then
        return nil, "native default or rocket lift weight unavailable"
    end

    return {
        items = items,
        recipe_index = recipe_index,
        default_weight = default_weight,
        rocket_weight = rocket_weight,
        cache = {},
        visiting = {}
    }
end

local function resolve_weight(context, name)
    if context.cache[name] ~= nil then return context.cache[name], "calculated" end
    local item = context.items[name]
    if not item then return context.default_weight, "default-missing-prototype" end

    if type(item.weight) == "number" then
        return item.weight, "explicit"
    end

    if is_flag_set(item.flags, "only-in-cursor") and is_flag_set(item.flags, "spawnable") then
        return 0, "cursor-spawnable"
    end

    if context.visiting[name] then
        -- Break only the recursive ingredient reference. The outer item still
        -- resolves from its recipe using this default weight as the ingredient.
        return context.default_weight, "default-recipe-cycle"
    end

    context.visiting[name] = true

    local candidates = context.recipe_index[name] or {}
    local selected = candidates[1]
    if diagnostic_items[name] then
        log(string.format("[Py Cold Chain] weight selected item=%s recipe=%s candidate_count=%d", name,
            tostring(selected and selected.name), #candidates))
    end
    local result, source

    if not selected then
        result, source = context.default_weight, "default-no-recipe"
    else
        local recipe = selected.recipe
        local recipe_weight = 0
        for _, ingredient in ipairs(recipe.ingredients or {}) do
            local amount = entry_amount(ingredient)
            if entry_type(ingredient) == "fluid" then
                recipe_weight = recipe_weight + amount * 100
            else
                local ingredient_name = entry_name(ingredient)
                local ingredient_weight = context.default_weight
                if ingredient_name then
                    ingredient_weight = resolve_weight(context, ingredient_name)
                end
                recipe_weight = recipe_weight + ingredient_weight * amount
            end
        end

        local product_count = 0
        for _, product in ipairs(products_for(recipe)) do
            if entry_type(product) == "item" then
                product_count = product_count + product_amount(product, recipe.allow_productivity == true)
            end
        end

        if diagnostic_items[name] then
            log(string.format("[Py Cold Chain] weight calculation item=%s recipe=%s recipe_weight=%s product_count=%s productivity=%s",
                name, selected.name, tostring(recipe_weight), tostring(product_count), tostring(recipe.allow_productivity)))
        end
        if recipe_weight <= 0 or product_count <= 0 or type(item.stack_size) ~= "number"
            or item.stack_size <= 0 then
            result, source = context.default_weight, "default-invalid-recipe"
        else
            local coefficient = type(item.ingredient_to_weight_coefficient) == "number"
                and item.ingredient_to_weight_coefficient or 0.5
            local intermediate = (recipe_weight / product_count) * coefficient
            if intermediate <= 0 then
                result, source = context.default_weight, "default-zero-intermediate"
            else
                if recipe.allow_productivity ~= true then
                    local simple = context.rocket_weight / item.stack_size
                    if simple >= intermediate then
                        result, source = simple, "simple-no-productivity"
                    end
                end
                if result == nil then
                    local stack_amount = context.rocket_weight / intermediate / item.stack_size
                    if stack_amount <= 1 then
                        result, source = intermediate, "intermediate"
                    else
                        result = context.rocket_weight / math.floor(stack_amount) / item.stack_size
                        source = "rocket-stack-rounded"
                    end
                end
            end
        end
    end

    context.visiting[name] = nil

    if type(result) == "number" then context.cache[name] = result end
    if diagnostic_items[name] then
        log(string.format("[Py Cold Chain] weight resolved item=%s weight=%s source=%s", name, tostring(result), tostring(source)))
    end
    return result, source
end

function M.new(data_raw)
    local context, err = build_context(data_raw)
    if not context then
        return {resolve = function() return nil, err end}
    end

    return {
        default_weight = context.default_weight,
        rocket_weight = context.rocket_weight,
        resolve = function(name)
            return resolve_weight(context, name)
        end
    }
end

return M
