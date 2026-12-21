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

local function product_amount(product)
    local amount = entry_amount(product)
    local probability = type(product.probability) == "number" and product.probability or 1
    return amount * probability
end

local function products_for(recipe)
    if type(recipe.results) == "table" then return recipe.results end
    if type(recipe.result) == "string" then
        return {{type = "item", name = recipe.result, amount = recipe.result_count or 1}}
    end
    return {}
end

local function category(recipe)
    if type(recipe.category) == "string" then return recipe.category end
    if type(recipe.categories) == "table" and type(recipe.categories[1]) == "string" then
        return recipe.categories[1]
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
    if type(recipe.main_product) == "string" and recipe.main_product ~= "" then
        return recipe.main_product
    end
    for _, product in ipairs(products) do
        if entry_type(product) == "item" then
            return entry_name(product)
        end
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
            local order = recipe.order
            if type(order) ~= "string" or order == "" then
                order = main_item and main_item.order
            end
            if type(order) ~= "string" or order == "" then
                order = main_name or recipe_name
            end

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

    for _, candidates in pairs(index) do
        table.sort(candidates, candidate_less)
    end
    return index
end
local function build_context(data_raw)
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
    local default_rocket_weight = constants.default_rocket_lift_weight or constants.rocket_lift_weight
    local rocket_weight = nil
    local rocket_silos = data_raw["rocket-silo"] or {}
    for name, silo in pairs(rocket_silos) do
        if name == "rocket-silo" and type(silo.lift_weight) == "number" then
            rocket_weight = silo.lift_weight
            break
        end
    end
    if not rocket_weight then
        for _, silo in pairs(rocket_silos) do
            if silo.launch_to_space_platforms == true and type(silo.lift_weight) == "number" then
                rocket_weight = silo.lift_weight
                break
            end
        end
    end
    rocket_weight = rocket_weight or default_rocket_weight
    if type(default_weight) ~= "number" or type(rocket_weight) ~= "number"
        or default_weight < 0 or rocket_weight <= 0 then
        return nil, "native default or rocket lift weight unavailable"
    end
    log(string.format(
        "[Py Cold Chain] Weight resolver constants: default_item=%s default_rocket=%s selected_rocket=%s",
        tostring(default_weight), tostring(default_rocket_weight), tostring(rocket_weight)
    ))
    for name, silo in pairs(rocket_silos) do
        log(string.format("[Py Cold Chain] Weight resolver rocket silo: %s lift_weight=%s launch_to_space_platforms=%s",
            name, tostring(silo.lift_weight), tostring(silo.launch_to_space_platforms)))
    end

    local items = {}
    for _, prototypes in pairs(data_raw) do
        if type(prototypes) == "table" then
            for name, prototype in pairs(prototypes) do
                if type(prototype) == "table" and type(prototype.stack_size) == "number" then
                    items[name] = prototype
                end
            end
        end
    end

    local recipe_index = build_recipe_index(data_raw.recipe, items, data_raw)
    for _, target in ipairs({"meat", "fish-egg", "adaptable-automucosa"}) do
        local candidates = recipe_index[target] or {}
        for i = 1, math.min(#candidates, 5) do
            local candidate = candidates[i]
            log(string.format(
                "[Py Cold Chain] Weight resolver candidate: item=%s rank=%d recipe=%s category=%s/%s subgroup=%s/%s order=%s productivity=%s intermediate=%s",
                target, i, candidate.name, candidate.category_name, candidate.category_order,
                candidate.subgroup_name, candidate.subgroup_order, candidate.order,
                tostring(candidate.recipe.allow_productivity), tostring(candidate.intermediate)
            ))
        end
    end

    return {
        items = items,
        recipe_index = recipe_index,
        default_weight = default_weight,
        rocket_weight = rocket_weight,
        cache = {},
        visiting = {},
        stack = {},
        cycle = {}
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
        local first = context.visiting[name]
        for i = first, #context.stack do
            context.cycle[context.stack[i]] = true
        end
        context.cycle[name] = true
        return context.default_weight, "recipe-cycle"
    end

    context.stack[#context.stack + 1] = name
    context.visiting[name] = #context.stack

    local candidates = context.recipe_index[name] or {}
    local selected = candidates[1]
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
                product_count = product_count + product_amount(product)
            end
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
    context.stack[#context.stack] = nil

    if context.cycle[name] then
        result, source = context.default_weight, "default-recipe-cycle"
    end

    if type(result) == "number" then context.cache[name] = result end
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
