-- Native migration test. The old source is intentionally synthetic;
-- the candidate uses its shipped JSON and Lua migrations unmodified.
local coldchain = script.active_mods.coldchainrework ~= nil
local pre_rename = script.active_mods.pyColdChainLogistics == "0.2.1"
local seeding = coldchain or pre_rename
local space_age = script.active_mods["space-age"] ~= nil

local function place(surface, name, x, y, quality)
    local pos = assert(surface.find_non_colliding_position(name, {x, y}, 12, 1))
    return assert(surface.create_entity{
        name = name, position = pos, quality = quality,
        force = game.forces.player, raise_built = true,
    }, "Could not place " .. name)
end

script.on_init(function()
    assert(seeding, "Original-ID fixture must start with a historical seed")
    storage.case = coldchain and "coldchain-rework" or "pre-0.3"
    if pre_rename then
        settings.global["fridge-freeze-rate"] = {value = 7}
        assert(settings.global["fridge-freeze-rate"].value == 7)
        storage.legacy_rate = 7
    end
    storage.records, storage.techs = {}, {}
    local surface = game.surfaces.nauvis
    surface.request_to_generate_chunks({x = 45, y = 20}, 3)
    surface.force_generate_chunk_requests()
    local tiles = {}
    for _, entity in ipairs(surface.find_entities_filtered{
        area = {{-8, -8}, {100, 60}}, type = {"tree", "simple-entity", "cliff"},
    }) do entity.destroy() end
    for x = -8, 99 do
        for y = -8, 59 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
    end
    surface.set_tiles(tiles, true)
    local force = game.forces.player
    game.create_force("migration-unresearched")
    local quality = space_age and "rare" or "normal"
    local function research(old, new)
        local tech = assert(force.technologies[old])
        tech.researched = true
        assert(tech.researched)
        storage.techs[#storage.techs + 1] = {old = old, new = new}
    end
    local mapping
    if coldchain then
        research("refrigerator", "refrigerater")
        research("logistic-refrigerator", "logistic-refrigerater")
        research("preservation-warehouse", "preservation-warehouse-tech")
        mapping = {
            {"refrigerator", "refrigerater"},
            {"logistic-refrigerator-passive-provider", "logistic-refrigerater-passive-provider"},
            {"logistic-refrigerator-requester", "logistic-refrigerater-requester"},
            {"logistic-refrigerator-buffer", "logistic-refrigerater-buffer"},
            {"preservation-warehouse", "preservation-warehouse"},
        }
    else
        research("preservation-inserter", "preservation-fast-inserter")
        mapping = {{"preservation-inserter", "preservation-fast-inserter"}}
        if space_age then
            force.technologies["space-platform"].researched = true
            assert(force.recipes["preservation-platform-warehouse"].enabled,
                "Old space-platform research did not unlock cargo bay")
            assert(not force.technologies["preservation-platform-warehouse"],
                "Seed must predate dedicated cargo bay research")
            storage.platform_grant = true
        end
    end
    storage.carrier = place(surface, "steel-chest", 0, 20)
    local inventory = storage.carrier.get_inventory(defines.inventory.chest)
    storage.blueprints = game.create_inventory(#mapping)
    for i, pair in ipairs(mapping) do
        local old, new = pair[1], pair[2]
        if old ~= new then
            assert(not prototypes.entity[new] and not prototypes.item[new]
                and not prototypes.recipe[new], "Seed already contains replacement ID " .. new)
        end
        assert(force.recipes[old].enabled, "Old recipe not unlocked: " .. old)
        local entity = place(surface, old, i * 12, 0, quality)
        -- Keep a legal single-item fast-inserter hand stationary. A native
        -- inserter can otherwise update its hand before the seed is saved.
        local held = entity.type == "inserter"
        if held then
            entity.disabled_by_script = true
            assert(entity.disabled_by_script and not entity.active,
                "Could not disable the historical inserter")
        end
        local count = held and 1 or 3
        local stack = held and entity.held_stack or entity.get_inventory(defines.inventory.chest)[1]
        assert(stack.set_stack{name = "iron-plate", count = count, quality = quality})
        assert(inventory[i].set_stack{name = old, count = 2, quality = quality})
        local assembler = place(surface, "assembling-machine-2", i * 12, 12)
        assembler.set_recipe(old)
        assert(assembler.get_recipe().name == old)
        local bp = storage.blueprints[i]
        assert(bp.set_stack{name = "blueprint", count = 1})
        bp.set_blueprint_entities{{entity_number = 1, name = old, position = {x = 0, y = 0}}}
        storage.records[i] = {
            entity = entity, unit = entity.unit_number, name = new,
            old = old, quality = quality, assembler = assembler, count = count,
        }
    end
end)

local function verify_contents(record, phase)
    local e = record.entity
    local stack = e.type == "inserter" and e.held_stack
        or e.get_inventory(defines.inventory.chest)[1]
    assert(stack.valid_for_read and stack.name == "iron-plate" and stack.count == record.count
        and stack.quality.name == record.quality,
        phase .. " contents mismatch: " .. e.name .. " expected=" .. record.count
        .. " actual=" .. tostring(stack.valid_for_read and stack.count or 0)
        .. " item=" .. tostring(stack.valid_for_read and stack.name or "empty")
        .. " quality=" .. tostring(stack.valid_for_read and stack.quality.name or "none"))
end

local function verify()
    assert(not seeding and script.active_mods.pyColdChainLogistics,
        "Candidate not loaded")
    if storage.legacy_rate then
        for _, name in ipairs{"fridge-freeze-rate", "fridge-wagon-freeze-rate", "fridge-inserter-freeze-rate"} do
            assert(settings.global[name].value == storage.legacy_rate,
                "Historical shared rate lost: " .. name)
        end
    end
    local force = game.forces.player
    local unresearched = game.forces["migration-unresearched"]
    local inventory = storage.carrier.get_inventory(defines.inventory.chest)
    for i, record in ipairs(storage.records) do
        local e, name = record.entity, record.name
        assert(e.valid and e.unit_number == record.unit and e.name == name
            and e.quality.name == record.quality, "Entity identity lost: " .. name)
        verify_contents(record, "Migrated")
        local item = inventory[i]
        assert(item.valid_for_read and item.name == name and item.count == 2
            and item.quality.name == record.quality, "Inventory item lost: " .. name)
        assert(force.recipes[name].enabled and not unresearched.recipes[name].enabled,
            "Incorrect migrated recipe access: " .. name)
        local recipe = record.assembler.get_recipe()
        assert(recipe and recipe.name == name, "Assembler recipe lost: " .. name)
        local bp = storage.blueprints[i].get_blueprint_entities()
        assert(bp and #bp == 1 and bp[1].name == name, "Blueprint entity lost: " .. name)
        if record.old ~= name then
            assert(not prototypes.entity[record.old] and not prototypes.item[record.old]
                and not prototypes.recipe[record.old], "Old ID still exists: " .. record.old)
        end
    end
    for _, tech in ipairs(storage.techs) do
        assert(force.technologies[tech.new].researched
            and not unresearched.technologies[tech.new].researched,
            "Research identity lost or leaked: " .. tech.new)
    end
    if storage.platform_grant then
        assert(force.technologies["space-platform"].researched)
        assert(force.recipes["preservation-platform-warehouse"].enabled,
            "Pre-0.3 platform entitlement lost")
        assert(not force.technologies["preservation-platform-warehouse"].researched
            and not force.technologies["cold-chain-platform-freezing"].researched,
            "Unearned platform research granted")
        assert(not unresearched.recipes["preservation-platform-warehouse"].enabled,
            "Platform recipe leaked to an unresearched force")
        force.reset_technology_effects()
        assert(force.recipes["preservation-platform-warehouse"].enabled,
            "Platform entitlement lost on technology effect reset")
    end
    for _, f in ipairs{force, unresearched} do
        assert(not f.technologies["cold-chain-refrigeration-mk1"].researched
            and not f.recipes["refrigerated-steel-chest-mk1"].enabled,
            "Unearned new refrigeration granted")
    end
end

script.on_nth_tick(1, function()
    if script.test_arg == "original-id-reload" then
        verify()
        log("RELEASE-RELOAD PASS: " .. storage.case)
        script.finish_test(true)
    elseif game.is_multiplayer() then
        if seeding then
            if game.tick == 120 then
                for _, record in ipairs(storage.records) do
                    assert(record.entity.valid and record.entity.name == record.old
                        and record.entity.unit_number == record.unit, "Seed identity changed")
                    verify_contents(record, "Before upgrade")
                end
                game.server_save("legacy-upgrade-ready")
                log("RELEASE-SEED PASS: " .. storage.case)
            end
        elseif not storage.checked then
            verify()
            storage.checked = true
            game.server_save("legacy-upgrade-migrated")
            log("RELEASE-UPGRADE PASS: " .. storage.case)
        end
    end
end)
