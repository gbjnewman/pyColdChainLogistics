--- Compatibility checks that run with and without Space Age.

local config = require("script.config")

test("the refrigeration mod loads in the selected game configuration", function()
    assert(prototypes.entity["refrigerater"],
        "The refrigeration entity prototype is missing")
    assert(config.rates
        and config.rates.fridge >= 0
        and config.rates.wagon >= 0
        and config.rates.inserter >= 0
        and config.rates.warehouse >= 0
        and config.rates.platform >= 0,
        "The five runtime preservation-rate settings were not loaded")
    assert(config.SLOT_BUDGET and config.SLOT_BUDGET > 0,
        "The scheduler slot budget was not loaded")

    if script.active_mods["pyindustry"] then
        assert(script.active_mods["pypostprocessing"],
            "PyIndustry did not load its required PyPostProcessing dependency")

        local py_warehouse = prototypes.entity["py-warehouse-basic"]
        local preservation_warehouse = prototypes.entity["preservation-warehouse"]
        assert(py_warehouse and preservation_warehouse,
            "The PyIndustry or preservation warehouse prototype is missing")

        local py_capacity = py_warehouse.get_inventory_size(defines.inventory.chest)
        local preservation_capacity = preservation_warehouse.get_inventory_size(
            defines.inventory.chest)
        assert(py_capacity and preservation_capacity == py_capacity,
            "The freezing warehouse did not inherit the standalone PyIndustry warehouse capacity")
    end

    if script.active_mods["space-age"] then
        assert(prototypes.item["yumako"]
            and prototypes.item["yumako"].get_spoil_ticks() > 0,
            "The Space Age test configuration did not load its spoilable item")
    else
        assert(not prototypes.item["yumako"],
            "The base-game-only test configuration unexpectedly loaded Space Age content")
    end
end)

-- Inspect the actual Py prototypes after the entire mod stack has loaded.
if script.active_mods["pymodpack"] then
    test("report effective Pyanodons refrigeration progression", function()
        local technologies = prototypes.technology
        local recipes = prototypes.recipe
        local function packs(technology)
            local out = {}
            for _, ingredient in pairs(technology.research_unit_ingredients or {}) do
                out[#out + 1] = ingredient.name
            end
            table.sort(out)
            return table.concat(out, ",")
        end

        local unlocks = {}
        for name, technology in pairs(technologies) do
            if technology.enabled and not technology.hidden then
                for _, effect in pairs(technology.effects or {}) do
                    if effect.type == "unlock-recipe" then
                        unlocks[effect.recipe] = unlocks[effect.recipe] or {}
                        table.insert(unlocks[effect.recipe], name .. "(" .. packs(technology) .. ")")
                    end
                end
            end
        end

        local names = {
            "refrigerater", "logistic-refrigerater", "preservation-wagon",
            "preservation-fast-inserter", "preservation-warehouse-tech",
            "electric-engine", "processing-unit", "plastics", "railway",
            "logistics", "logistic-system", "automation", "steel-processing",
            "py-science-pack-1", "py-science-pack-2", "py-science-pack-3"
        }
        for _, name in ipairs(names) do
            local tech = technologies[name]
            if tech then
                local prerequisites = {}
                for prerequisite, _ in pairs(tech.prerequisites) do
                    prerequisites[#prerequisites + 1] = prerequisite
                end
                table.sort(prerequisites)
                log("PY-AUDIT TECH " .. name .. " packs=" .. packs(tech)
                    .. " prerequisites=" .. table.concat(prerequisites, ","))
            end
        end

        local candidates = {
            "refrigerater", "logistic-refrigerater-passive-provider",
            "logistic-refrigerater-requester", "logistic-refrigerater-buffer",
            "preservation-fast-inserter", "preservation-long-inserter",
            "preservation-bulk-inserter", "preservation-wagon", "preservation-warehouse",
            "steel-chest", "engine-unit", "electric-engine-unit", "electronic-circuit",
            "advanced-circuit", "processing-unit", "uranium-fuel-cell", "plastic-bar",
            "rubber", "small-parts-01", "mechanical-parts-01", "iron-plate",
            "steel-plate", "copper-plate", "glass", "pipe", "battery", "concrete",
            "nichrome", "py-warehouse-basic", "cargo-wagon",
            "fast-inserter", "long-handed-inserter", "bulk-inserter",
            "passive-provider-chest", "requester-chest", "buffer-chest"
        }
        local wanted = {}
        for _, name in ipairs(candidates) do wanted[name] = true end
        for name, recipe in pairs(recipes) do
            if not recipe.hidden then
                for _, product in pairs(recipe.products) do
                    if product.type == "item" and wanted[product.name] then
                        local requirements = {}
                        for _, ingredient in pairs(recipe.ingredients) do
                            requirements[#requirements + 1] = ingredient.name
                        end
                        local recipe_unlocks = unlocks[name] or {}
                        table.sort(recipe_unlocks)
                        log("PY-AUDIT RECIPE " .. product.name .. " via " .. name
                            .. " enabled=" .. tostring(recipe.enabled)
                            .. " unlock=" .. table.concat(recipe_unlocks, ";")
                            .. " ingredients=" .. table.concat(requirements, ","))
                    end
                end
            end
        end
    end)
end
