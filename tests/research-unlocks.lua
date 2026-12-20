-- Shared native research scenario, run in all five CI configurations.
local thermal = require("shared.thermal")
local transport_drones = require("shared.transport-drones")
local function ordinary_recipe_name(equipment)
    return equipment.unlock_recipe or equipment.ordinary
end

local research_test = {}

local function check_matrix(force)
    local ready = true
    local ready_by_tier = {}
    for tier = 1, thermal.active_tiers do
        local tech = force.technologies[thermal.tiers[tier].id]
        local unit = force.recipes[thermal.unit_name(tier)]
        assert(tech and tech.enabled and unit and not unit.hidden,
            "Passive thermal research or unit is unavailable")
        ready = ready and tech.researched and unit.enabled
        ready_by_tier[tier] = ready
    end
    for _, equipment in ipairs(thermal.equipment) do
        local name = thermal.variant_name(equipment)
        local recipe = force.recipes[name]
        if recipe then
            local ordinary = assert(force.recipes[ordinary_recipe_name(equipment)])
            assert(recipe.enabled == (ready_by_tier[1] and ordinary.enabled),
                force.name .. ": wrong conditional unlock for " .. recipe.name)
            assert(not recipe.hidden, "Generated passive recipe is hidden")
        elseif prototypes.entity[name] then
            error("Variant entity has no force recipe")
        end
    end
    if script.active_mods[transport_drones.mod_name] then
        for _, family in ipairs(transport_drones.families) do
            local previous = assert(force.recipes[family.base_recipe],
                "Missing native Transport Drones recipe " .. family.base_recipe)
            for tier = 1, transport_drones.tier_count do
                local recipe = assert(force.recipes[family.variants[tier].item],
                    "Missing refrigerated Transport Drones recipe " .. family.variants[tier].item)
                local expected = ready_by_tier[tier] and previous.enabled or false
                assert(recipe.enabled == expected,
                    force.name .. ": wrong native/thermal gate for " .. recipe.name)
                assert(not recipe.hidden, "Refrigerated Transport Drones recipe is hidden")
                previous = recipe
            end
        end
    end

    local tech = assert(force.technologies["cold-chain-freezing"])
    assert(tech.enabled)
    for level = 1, thermal.efficiency_max_level do
        local efficiency = assert(force.technologies[
            thermal.efficiency_technology .. "-" .. level],
            "Missing Thermal Efficiency level " .. level)
        local previous = level == 1 and thermal.tiers[4].id
            or (thermal.efficiency_technology .. "-" .. (level - 1))
        assert(efficiency.prototype.upgrade and efficiency.prototype.max_level == level,
            "Thermal Efficiency has an invalid finite level " .. level)
        assert(efficiency.prerequisites[previous],
            "Thermal Efficiency level " .. level .. " has the wrong prerequisite")
    end
    assert(force.technologies[thermal.efficiency_technology .. "-11"] == nil,
        "Thermal Efficiency must not offer a level beyond its hard cap")
    local freezer = force.recipes["freezing-py-warehouse-basic"] or force.recipes["preservation-warehouse"]
    local refrigerated = force.recipes["refrigerated-py-warehouse-basic"] or force.recipes["refrigerated-steel-chest"]
    assert(freezer and not freezer.hidden)
    assert(freezer.enabled == (ready and tech.researched and refrigerated.enabled),
        "Powered freezer bypassed its technology or equipment gate")
end

local function set_tech(force, name, researched)
    local technology = assert(force.technologies[name], "Missing technology: " .. name)
    technology.researched = researched
    check_matrix(force)
end

function research_test.run()
    local a = game.create_force("cold-chain-research-equipment-first")
    local b = game.create_force("cold-chain-research-thermal-first")
    local mk1, mk2, mk3 = thermal.tiers[1].id, thermal.tiers[2].id, thermal.tiers[3].id
    local fast = "fast-inserter"
    local refrigerated_fast = "preservation-fast-inserter"

    -- Retired technology is hidden at the prototype level and disabled on
    -- a fresh force. Its original recipes must not be automatically granted.
    local hidden = prototypes.get_technology_filtered{{filter = "hidden"}}
    for _, name in ipairs{
        "refrigerater", "logistic-refrigerater", "preservation-warehouse-tech",
        "preservation-wagon", "preservation-fast-inserter",
        "preservation-long-inserter-tech", "preservation-bulk-inserter-tech",
        "preservation-platform-warehouse",
    } do
        local technology = a.technologies[name]
        if technology then
            assert(hidden[name] and not technology.enabled and not technology.researched,
                "Retired technology is visible or enabled: " .. name)
            for _, effect in pairs(technology.prototype.effects) do
                if effect.type == "unlock-recipe" then
                    assert(not a.recipes[effect.recipe].enabled, "Legacy recipe leaked: " .. effect.recipe)
                end
            end
        end
    end
    for _, obsolete in ipairs({
        "refrigerated-fast-inserter", "refrigerated-long-handed-inserter",
        "refrigerated-bulk-inserter", "refrigerated-stack-inserter",
    }) do
        assert(not prototypes.item[obsolete] and not prototypes.entity[obsolete]
            and not prototypes.recipe[obsolete], "Duplicate generated inserter remains: " .. obsolete)
    end
    assert(prototypes.entity["preservation-fast-inserter"]
        and prototypes.entity["preservation-long-inserter"]
        and prototypes.entity["preservation-bulk-inserter"]
        and prototypes.recipe["preservation-fast-inserter"],
        "Canonical preservation inserter family is incomplete")
    check_matrix(a)
    check_matrix(b)
    assert(not a.recipes[fast].enabled and not b.recipes[fast].enabled,
        "Fresh test forces already have fast inserters")

    -- Both research orders use real engine research events, not a call to
    -- the synchronizer. Scripted research permits out-of-order prerequisites.
    set_tech(a, fast, true)
    assert(a.recipes[fast].enabled and not a.recipes[refrigerated_fast].enabled)
    assert(not b.recipes[fast].enabled)
    set_tech(a, mk1, true)
    assert(a.recipes[refrigerated_fast].enabled)
    assert(not b.recipes[refrigerated_fast].enabled, "Research leaked to another force")

    set_tech(b, mk1, true)
    assert(not b.recipes[refrigerated_fast].enabled)
    set_tech(b, fast, true)
    assert(b.recipes[refrigerated_fast].enabled, "Thermal-first order did not unlock")

    -- Later research does not change the equipment recipe gate. The
    -- cumulative research checks in check_matrix still protect freezing.
    set_tech(a, "cold-chain-freezing", true)
    set_tech(a, mk3, true)
    assert(a.recipes[refrigerated_fast].enabled)
    set_tech(a, mk2, true)
    assert(a.recipes[refrigerated_fast].enabled)

    a.reset_technology_effects()
    check_matrix(a)
    assert(a.recipes[refrigerated_fast].enabled, "Technology effects reset lost conditional access")
    set_tech(a, fast, false)
    assert(not a.recipes[refrigerated_fast].enabled)
    set_tech(a, fast, true)
    set_tech(a, mk1, false)
    assert(not a.recipes[refrigerated_fast].enabled)
    set_tech(a, mk1, true)
    check_matrix(b)

    -- Check the late ordinary recipe gate independently of technology names.
    -- Reconstruct the actual producers from the final loaded tech effects.
    local ordinary_names = {}
    for _, equipment in ipairs(thermal.equipment) do
        if a.recipes[thermal.variant_name(equipment)] then
            ordinary_names[ordinary_recipe_name(equipment)] = true
        end
    end
    if script.active_mods[transport_drones.mod_name] then
        for _, family in ipairs(transport_drones.families) do
            ordinary_names[family.base_recipe] = true
        end
    end
    local producers = {}
    for _, technology in pairs(a.technologies) do
        for _, effect in pairs(technology.prototype.effects or {}) do
            if effect.type == "unlock-recipe" and ordinary_names[effect.recipe] then
                producers[effect.recipe] = technology.name
            end
        end
    end
    -- Research each real equipment gate. All supported recipes have an
    -- ordinary recipe enabled by default or an actual unlock effect.
    for _, equipment in ipairs(thermal.equipment) do
        if a.recipes[thermal.variant_name(equipment)] then
            if not a.recipes[ordinary_recipe_name(equipment)].enabled then
                local producer = assert(producers[ordinary_recipe_name(equipment)],
                    "No producer tech for " .. ordinary_recipe_name(equipment))
                set_tech(a, producer, true)
            end
            assert(a.recipes[thermal.variant_name(equipment)].enabled,
                "Late ordinary unlock did not enable its refrigerated variant: " .. ordinary_recipe_name(equipment))
        end
    end

    if script.active_mods[transport_drones.mod_name] then
        for _, family in ipairs(transport_drones.families) do
            if not a.recipes[family.base_recipe].enabled then
                local producer = assert(producers[family.base_recipe],
                    "No producer tech for " .. family.base_recipe)
                set_tech(a, producer, true)
            end
            for tier = 1, transport_drones.tier_count do
                assert(a.recipes[family.variants[tier].item].enabled,
                    "Native-first unlock failed for " .. family.variants[tier].item)
            end
        end
    end

    local freezer = a.recipes["freezing-py-warehouse-basic"] or a.recipes["preservation-warehouse"]
    assert(freezer.enabled, "Freezing research and ordinary equipment should enable freezer")
    set_tech(a, "cold-chain-freezing", false)
    assert(not freezer.enabled)
    set_tech(a, "cold-chain-freezing", true)
    assert(freezer.enabled)

    if script.active_mods["space-age"] then
        local platform = assert(a.technologies["cold-chain-platform-freezing"])
        assert(platform.enabled and not hidden[platform.name])
        for _, recipe in ipairs{"cold-chain-freezing-cargo-bay", "cold-chain-freezing-unloading-bay"} do
            if a.recipes[recipe] then assert(not a.recipes[recipe].enabled) end
        end
        set_tech(a, platform.name, true)
        assert(a.recipes["cold-chain-freezing-cargo-bay"].enabled)
        if a.recipes["cold-chain-freezing-unloading-bay"] then
            assert(a.recipes["cold-chain-freezing-unloading-bay"].enabled)
        end
        assert(not a.recipes["preservation-platform-warehouse"].enabled)
        a.reset_technology_effects()
        assert(a.recipes["cold-chain-freezing-cargo-bay"].enabled)
        assert(not a.recipes["preservation-platform-warehouse"].enabled)
    end

    -- Repeat the ordinary-first order for the entire equipment matrix,
    -- not only fast inserters. This catches the late logistics/warehouse
    -- gates and verifies that higher tiers respect the cumulative chain.
    b.reset()
    for ordinary in pairs(ordinary_names) do
        if not b.recipes[ordinary].enabled then
            set_tech(b, assert(producers[ordinary]), true)
        end
    end
    check_matrix(b)
    for tier = 1, thermal.active_tiers do
        set_tech(b, thermal.tiers[tier].id, true)
        for _, equipment in ipairs(thermal.equipment) do
            if ordinary_names[ordinary_recipe_name(equipment)] then
                assert(b.recipes[thermal.variant_name(equipment)].enabled,
                    "Ordinary-first unlock failed: " .. ordinary_recipe_name(equipment))
            end
        end
        if script.active_mods[transport_drones.mod_name] then
            for _, family in ipairs(transport_drones.families) do
                assert(b.recipes[family.variants[tier].item].enabled,
                    "Ordinary-first Transport Drones unlock failed: " .. family.variants[tier].item)
            end
        end
    end

    -- Reset and merge are separate lifecycle events; assert the resulting
    -- force's actual recipe state rather than assuming merge semantics.
    b.reset()
    check_matrix(b)
    assert(not b.recipes[refrigerated_fast].enabled)
    game.merge_forces(a, b)
    check_matrix(b)
    b.reset()
    game.merge_forces(b, game.forces.neutral)
end

return research_test
