-- Loaded by the external CI mod on fresh maps, after all prototype changes.
local Perishables = require("__pyColdChainLogistics__.shared.perishables")
local Progression = require("progression")
local M = {}

local function check_product(products, name, context)
    local product = products and products[1]
    assert(product and #products == 1 and product.type == "item" and product.name == name
        and product.amount == 1 and (product.independent_probability or 1) == 1,
        context .. " must return exactly one " .. name .. ", got " .. serpent.line(products))
end

local function check_placeable(name, source)
    local item = assert(prototypes.item[name], "Missing item " .. name)
    local entity = assert(prototypes.entity[name], "Missing entity " .. name)
    assert(item.place_result and item.place_result.name == name, "Wrong placement for " .. name)
    local mining = entity.mineable_properties
    assert(mining.minable, "Cannot mine " .. name)
    check_product(mining.products, name, "Mining " .. name)
    if source then
        local original = assert(prototypes.entity[source], "Missing source " .. source)
        assert(mining.mining_time == original.mineable_properties.mining_time,
            name .. " changed the mining time of " .. source)
    end
    return item, entity
end

local function check_branch(py)
    local owners = Progression.check(py)
    local thermal, cryogenic = "cc-thermal-engineering", "cc-cryogenic-engineering"
    local function check_visibility(prototype, hidden)
        assert(prototype.hidden == hidden and prototype.hidden_in_factoriopedia == hidden,
            "Unexpected visibility for " .. prototype.name)
    end
    local function equipment(name, technology, ingredients, source)
        local item = assert(prototypes.item[name], "Missing item " .. name)
        local recipe = assert(prototypes.recipe[name], "Missing recipe " .. name)
        local hidden = technology == cryogenic
        assert(not recipe.enabled, name .. " must require research")
        check_visibility(item, hidden)
        check_visibility(recipe, hidden)
        check_product(recipe.products, name, "Recipe " .. name)
        local unlocks = owners[name]
        assert(unlocks and #unlocks == 1 and unlocks[1].name == technology,
            name .. " needs exactly one unlock from " .. technology)
        for _, ingredient in pairs(recipe.ingredients) do
            assert(ingredient.type == "item" and ingredients[ingredient.name] == ingredient.amount,
                name .. " unexpected ingredient " .. serpent.line(ingredient))
            ingredients[ingredient.name] = nil
        end
        assert(not next(ingredients), name .. " missing ingredients " .. serpent.line(ingredients))
        if name ~= "cc-cooling-unit" and name ~= "cc-empty-pod" then
            local _, entity = check_placeable(name, source)
            check_visibility(entity, hidden)
            if source then
                local key = hidden and "cc-description.freezer" or "cc-description.refrigerator"
                assert(item.localised_description[1] == key and entity.localised_description[1] == key,
                    "Unexpected storage description for " .. name)
            end
        end
    end

    local component = py and "capacitor1" or "battery"
    equipment("cc-empty-pod", cryogenic, {
        ["steel-chest"] = 1, ["steel-plate"] = 10, ["electronic-circuit"] = 5,
        [component] = 5, ["copper-cable"] = 10, ["cc-cooling-unit"] = 1
    })
    equipment("cc-packer", cryogenic, {
        ["assembling-machine-1"] = 1, ["burner-inserter"] = 2, ["steel-plate"] = 10,
        ["electronic-circuit"] = 10, [component] = 5, ["copper-cable"] = 20,
        ["iron-gear-wheel"] = 10, ["cc-cooling-unit"] = 1
    })
    equipment("cc-unpacker", cryogenic, {
        ["assembling-machine-1"] = 1, ["burner-inserter"] = 2, ["steel-plate"] = 10,
        ["electronic-circuit"] = 8, [component] = 3, ["copper-cable"] = 15,
        ["iron-gear-wheel"] = 10, ["cc-cooling-unit"] = 1
    })
    if py then
        equipment("cc-cooling-unit", thermal, {
            ["small-parts-01"] = 2, inductor1 = 1, ceramic = 2, ["copper-plate"] = 4
        })
        equipment("cc-refrigerated-shed", thermal, {
            ["py-shed-basic"] = 1, ["steel-plate"] = 5, ["electronic-circuit"] = 2,
            capacitor1 = 2, ["copper-cable"] = 10, ["cc-cooling-unit"] = 1
        }, "py-shed-basic")
        equipment("cc-refrigerated-storehouse", thermal, {
            ["py-storehouse-basic"] = 1, ["steel-plate"] = 10, ["electronic-circuit"] = 4,
            capacitor1 = 4, ["copper-cable"] = 20, ["cc-cooling-unit"] = 2
        }, "py-storehouse-basic")
        equipment("cc-freezer-warehouse", cryogenic, {
            ["py-warehouse-basic"] = 1, ["steel-plate"] = 20, ["electronic-circuit"] = 10,
            capacitor1 = 10, ["copper-cable"] = 40, ["iron-gear-wheel"] = 10, ["cc-cooling-unit"] = 4
        }, "py-warehouse-basic")
        assert(not prototypes.recipe["cc-refrigerated-steel-chest"] and not prototypes.recipe["cc-freezer-steel-chest"])
    else
        equipment("cc-cooling-unit", thermal, {
            ["steel-plate"] = 2, ["electronic-circuit"] = 2, ["iron-gear-wheel"] = 2, ["copper-cable"] = 5
        })
        equipment("cc-refrigerated-steel-chest", thermal, {
            ["steel-chest"] = 1, ["steel-plate"] = 5, ["electronic-circuit"] = 2,
            ["copper-cable"] = 10, ["cc-cooling-unit"] = 1
        }, "steel-chest")
        equipment("cc-freezer-steel-chest", cryogenic, {
            ["steel-chest"] = 1, ["steel-plate"] = 10, ["electronic-circuit"] = 4, battery = 2,
            ["copper-cable"] = 20, ["iron-gear-wheel"] = 5, ["cc-cooling-unit"] = 1
        }, "steel-chest")
        assert(not prototypes.recipe["cc-refrigerated-shed"] and not prototypes.recipe["cc-refrigerated-storehouse"]
            and not prototypes.recipe["cc-freezer-warehouse"])
    end
    assert(prototypes.recipe["cc-cooling-unit"].energy == 5, "Cooling Unit should take 5 seconds")

    local stack = py and "py-stack-inserter" or "stack-inserter"
    for _, source in ipairs({"inserter", "long-handed-inserter", "fast-inserter", "bulk-inserter", stack}) do
        local name = "cc-" .. source
        assert(not prototypes.recipe[name] and not owners[name], "Unexpected deferred recipe " .. name)
        if source ~= stack or prototypes.entity[source] then
            local item, entity = check_placeable(name, source)
            assert(item.hidden and entity.hidden and item.hidden_in_factoriopedia and entity.hidden_in_factoriopedia,
                "Expected hidden development prototypes for " .. name)
        end
    end

    local interface = assert(prototypes.entity["cc-refrigeration-power"], "Missing power interface")
    assert(interface.type == "electric-energy-interface" and interface.selectable_in_game == false,
        "Refrigeration needs a non-selectable power interface")
end

local function audit_spoilage(qualities)
    local nuclear = 0
    for name, item in pairs(prototypes.item) do
        if item.get_spoil_ticks("normal") > 0 then
            local timers = {}
            local subgroup = item.subgroup.name
            if subgroup == "py-nuclear" then nuclear = nuclear + 1 end
            for _, quality in ipairs(qualities) do
                local ticks = item.get_spoil_ticks(quality.prototype)
                local eligible = Perishables.get_eligible_spoil_ticks(item, script.active_mods, quality.prototype)
                if subgroup == "py-nuclear" then assert(not eligible, "Nuclear item eligible " .. name) end
                timers[#timers + 1] = quality.name .. "=" .. ticks .. (eligible and "" or "(excluded)")
            end
            local result = item.spoil_result and item.spoil_result.name
                or (item.spoil_to_trigger_result and "trigger" or "none")
            log(string.format("[CC-SHED] %s stack=%d subgroup=%s result=%s ticks=%s",
                name, item.stack_size, subgroup, result, table.concat(timers, ",")))
        end
    end
    return nuclear
end

local function check_decay(qualities, nuclear)
    local decay = assert(settings.startup["py-enable-decay"], "Missing Py decay setting").value
    log("[CC-SHED] py-enable-decay=" .. tostring(decay))
    local sprouts = assert(prototypes.item["sea-sponge-sprouts-mk04"], "Missing Py sprouts")
    if not decay then
        assert(sprouts.get_spoil_ticks("normal") == 0, "Py decay opt-out did not take effect")
        return
    end
    assert(Perishables.get_eligible_spoil_ticks(sprouts, script.active_mods, "normal") == 2 * 60 * 60,
        "Expected an eligible two-minute Py sprout timer")
    assert(sprouts.spoil_result and sprouts.spoil_result.name == "sea-sponge-sprouts-mk03",
        "Wrong Py sprout spoil result")
    assert(nuclear > 0, "No nuclear timers to check")
    for _, name in ipairs({"redhot-coke", "time-crystal", "charged-auog", "charged-dingrit"}) do
        local item = assert(prototypes.item[name], "Missing Py transformation " .. name)
        for _, quality in ipairs(qualities) do
            assert(item.get_spoil_ticks(quality.prototype) > 0
                and not Perishables.get_eligible_spoil_ticks(item, script.active_mods, quality.prototype),
                "Expected excluded timer for " .. name .. " at " .. quality.name)
        end
    end
end

function M.check()
    local py = script.active_mods.pyindustry
    local qualities = Perishables.get_supported_qualities(prototypes.quality)
    assert(#qualities == (script.active_mods.quality and 5 or 1), "Unexpected supported qualities")
    check_branch(py)
    local nuclear = audit_spoilage(qualities)
    if py then check_decay(qualities, nuclear) end
    log("[CC-SHED] PASS prototypes")
end

return M
