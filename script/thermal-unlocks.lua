-- Synchronize only the explicit supported equipment variants, and only
-- when a force's research/recipe state may have changed. The same events
-- record force-level preservation capability without technology polling.
local thermal = require("shared.thermal")
local transport_drones = require("shared.transport-drones")
local legacy = require("script.legacy-recipe-access")
local research = require("script.thermal-research")

local unlocks = {}

function unlocks.sync(force)
    if not (force and force.valid) then return end
    legacy.sync(force)
    local technologies, recipes = force.technologies, force.recipes

    -- Require the whole thermal chain, including the cooling-unit unlocks.
    -- A script can reverse a lower tier without reversing its successors.
    local ready = {}
    local previous_ready = true
    for tier = 1, thermal.active_tiers do
        local technology = technologies[thermal.tiers[tier].id]
        local component = recipes[thermal.unit_name(tier)]
        previous_ready = previous_ready and technology and technology.researched
            and component and component.enabled or false
        ready[tier] = previous_ready
    end

    local rate = 1
    for tier = 1, thermal.active_tiers do
        if ready[tier] then rate = thermal.tiers[tier].rate end
    end
    research.record(force, game.tick, rate)
    research.sync_efficiency(force)

    local freezing = technologies[thermal.tiers[4].id]
    local freezing_ready = ready[3] and freezing and freezing.researched or false
    for _, equipment in ipairs(thermal.equipment) do
        local ordinary = recipes[equipment.unlock_recipe or equipment.ordinary]
        local equipment_ready = ordinary and ordinary.enabled or false
        local refrigerated = recipes[thermal.variant_name(equipment)]
        if refrigerated then
            local enabled = equipment_ready and ready[1]
            if refrigerated.enabled ~= enabled then refrigerated.enabled = enabled end
        end
        if equipment.freezing then
            local recipe = recipes[thermal.variant_name(equipment, 4)]
            if recipe then recipe.enabled = equipment_ready and freezing_ready end
        end
    end
    -- Refrigerated transport depots must satisfy both gates: the native
    -- Transport Drones recipe is unlocked, and the corresponding cumulative
    -- refrigeration tier (including its cooling-unit recipe) is ready.
    if script.active_mods[transport_drones.mod_name] then
        for _, family in ipairs(transport_drones.families) do
            local previous = recipes[family.base_recipe]
            for tier = 1, transport_drones.tier_count do
                local recipe = recipes[family.variants[tier].item]
                if recipe then
                    local enabled = previous and previous.enabled and ready[tier] or false
                    if recipe.enabled ~= enabled then recipe.enabled = enabled end
                    previous = recipe
                end
            end
        end
    end

    local standalone = not recipes["freezing-py-warehouse-basic"]
        and recipes["preservation-warehouse"]
    if standalone then
        local chest = recipes["refrigerated-steel-chest"]
        standalone.enabled = freezing_ready and chest and chest.enabled or false
    end
end

function unlocks.sync_all()
    for _, force in pairs(game.forces) do unlocks.sync(force) end
end

function unlocks.register_events()
    script.on_event({
        defines.events.on_research_finished,
        defines.events.on_research_reversed,
    }, function(event) unlocks.sync(event.research.force) end)
    script.on_event({
        defines.events.on_force_created,
        defines.events.on_technology_effects_reset,
    }, function(event) unlocks.sync(event.force) end)
    script.on_event(defines.events.on_force_reset, function(event)
        legacy.forget(event.force.index)
        unlocks.sync(event.force)
    end)
    script.on_event(defines.events.on_forces_merged, function(event)
        legacy.forget(event.source_index)
        research.forget(event.source_index)
        unlocks.sync(event.destination)
    end)
    script.on_event(defines.events.on_game_created_from_scenario, unlocks.sync_all)
end

return unlocks
