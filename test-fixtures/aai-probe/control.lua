local names = {"aai-loader", "aai-cold-chain-mk1-loader", "aai-cold-chain-mk2-loader", "aai-cold-chain-mk3-loader"}
local mode = settings.startup["aai-loaders-mode"].value
local part = "pccl-loader-test-spoilable"
local extended = require("extended")

local function research(force, ordinary)
    for _, technology in pairs(force.technologies) do
        for _, effect in pairs(technology.prototype.effects or {}) do
            if effect.type == "unlock-recipe" and effect.recipe == ordinary then
                technology.researched = true
                return
            end
        end
    end
    assert(force.recipes[ordinary].enabled, "no ordinary recipe research")
end

-- Discover every generated loader family from the actual force recipes,
-- independently of the production thermal equipment list.
local function loader_families(force)
    local families = {}
    for name in pairs(force.recipes) do
        -- Strip the tier suffix, including its leading hyphen. The basic
        -- aai-loader has no speed component between aai and that suffix.
        local ordinary, matched = name:gsub("%-cold%-chain%-mk1%-loader$", "-loader")
        if matched == 1 and name:match("^aai%-") then
            families[#families+1] = ordinary
        end
    end
    assert(#families >= 3, "Missing generated loader families")
    table.sort(families)
    return families
end

local function check_loader_matrix(force, families)
    local ready = true
    for tier = 1, 3 do
        local tech = assert(force.technologies["cold-chain-refrigeration-mk"..tier])
        local unit = assert(force.recipes["cold-chain-cooling-unit-mk"..tier])
        ready = ready and tech.researched and unit.enabled
        for _, ordinary in ipairs(families) do
            local name = ordinary:gsub("%-loader$", "-cold-chain-mk"..tier.."-loader")
            local variant = assert(force.recipes[name], name)
            assert(variant.enabled == (ready and force.recipes[ordinary].enabled),
                force.name .. ": incorrect loader access " .. name)
        end
    end
end

local function check_research()
    local a = game.create_force("aai-equipment-first")
    local b = game.create_force("aai-thermal-first")
    local function unlock(force,tier)
        force.technologies["cold-chain-refrigeration-mk"..tier].researched = true
    end
    -- Fast loader has a gated ordinary recipe in the base game.
    local ordinary, mk1 = "aai-fast-loader", "aai-fast-cold-chain-mk1-loader"
    assert(not a.recipes[mk1].enabled and not b.recipes[mk1].enabled)
    research(a,ordinary)
    assert(a.recipes[ordinary].enabled and not a.recipes[mk1].enabled)
    unlock(a,1)
    assert(a.recipes[mk1].enabled and not b.recipes[mk1].enabled)
    unlock(b,1)
    assert(b.recipes[mk1].enabled == b.recipes[ordinary].enabled)
    research(b,ordinary)
    assert(b.recipes[mk1].enabled)
    unlock(a,3)
    assert(not a.recipes["aai-fast-cold-chain-mk3-loader"].enabled)
    unlock(a,2)
    assert(a.recipes["aai-fast-cold-chain-mk3-loader"].enabled)
    a.reset_technology_effects()
    assert(a.recipes["aai-fast-cold-chain-mk3-loader"].enabled)
    log("AAI-TEST PASS: research orders, cumulative tiers, and reset")

    local families = loader_families(a)
    -- Thermal-first for every available speed, including Py-specific speeds.
    for _, name in ipairs(families) do
        if not a.recipes[name].enabled then research(a, name) end
        assert(a.recipes[name].enabled, name)
        check_loader_matrix(a, families)
    end
    -- Equipment-first for every speed; force reset must clear thermal access.
    b.reset()
    check_loader_matrix(b, families)
    for _, name in ipairs(families) do
        if not b.recipes[name].enabled then research(b, name) end
        assert(b.recipes[name].enabled, name)
        check_loader_matrix(b, families)
    end
    for tier = 1, 3 do
        unlock(b, tier)
        check_loader_matrix(b, families)
    end
    -- Revoking a lower tier must close every dependent recipe even when
    -- higher research remains earned. Reapplying effects must restore it.
    a.technologies["cold-chain-refrigeration-mk1"].researched = false
    check_loader_matrix(a, families)
    unlock(a, 1)
    a.reset_technology_effects()
    check_loader_matrix(a, families)
    b.reset()
    check_loader_matrix(b, families)
    storage.research_families = families
    log("AAI-TEST PASS: all loader research families and force reset")
end

local function pipes(test)
    if not prototypes.entity[test.loader.name.."-pipe"] then return {} end
    return test.loader.surface.find_entities_filtered{
        name=test.loader.name.."-pipe", position=test.loader.position, radius=1.5}
end

local function snapshot(entity)
    local line = entity.get_transport_line(1)
    assert(#line > 0, "expected backed-up lane")
    local stack = line[1]
    assert(stack.name == part)
    return {count=#line, position=line.get_item_position(1), spoil_tick=stack.spoil_tick}
end

local function report(tick)
    local transferred
    for i, test in ipairs(storage.tests) do
        local companion = pipes(test)
        assert(#companion == (mode == "lubricated" and 1 or 0), "wrong AAI companion count")
        local count = test.loader.get_transport_line(1).get_item_count() + test.loader.get_transport_line(2).get_item_count()
        local belt_count = test.belt.get_transport_line(1).get_item_count() + test.belt.get_transport_line(2).get_item_count()
        local chest_count = test.chest.get_item_count(part)
        if tick == 60 and mode == "lubricated" then
            assert(count + belt_count == 0 and chest_count == 100, "loader moved without lubricant")
            local fluid = companion[1].get_fluid_filter(1)
            test.fluid = fluid and fluid.name or "lubricant"
            test.fill = companion[1].insert_fluid{name=test.fluid,amount=10}
            assert(test.fill > 0)
        elseif tick == 180 then
            assert(chest_count < 100, "loader did not transfer")
            if mode == "lubricated" then
                assert(companion[1].get_fluid_count(test.fluid) < test.fill, "loader did not consume lubricant")
            end
            transferred = transferred or chest_count
            assert(chest_count == transferred, "variant throughput differs")
            test.first, test.belt_first = snapshot(test.loader), snapshot(test.belt)
        elseif tick == 780 then
            local last, belt_last = snapshot(test.loader), snapshot(test.belt)
            assert(last.count == test.first.count and last.position == test.first.position, "loader not stationary")
            assert(belt_last.spoil_tick == test.belt_first.spoil_tick, "ordinary belt preserved")
            local gained = last.spoil_tick - test.first.spoil_tick
            local expected = i == 1 and 0 or 600 * (1 - 1 / ({5,10,20})[i-1])
            log("AAI-TEST preservation "..test.loader.name.." gained="..gained.." expected="..expected)
            -- Sampling phases differ by up to a scheduler period. Check
            -- positive recovery and distinguish ordinary loader behaviour.
            if i == 1 then assert(gained == 0)
            else assert(gained >= expected-150 and gained <= expected+150, "wrong stationary recovery") end
        end
    end
    if tick == 780 then
        log("AAI-TEST PASS: throughput, stationary preservation, and ordinary belt isolation")
    end
end

script.on_init(function()
    if mode == "graphics-only" then
        for _,name in ipairs(names) do
            if name ~= "aai-loader" then assert(not prototypes.entity[name]) end
        end
        log("AAI-TEST PASS: graphics-only mode")
        return
    end
    check_research()
    local surface=game.surfaces[1]
    surface.request_to_generate_chunks({0,0},1)
    surface.force_generate_chunk_requests()
    local tiles={}
    for x=-2,7 do for y=-2,16 do tiles[#tiles+1]={name="landfill",position={x,y}} end end
    surface.set_tiles(tiles,true)
    storage.tests={}
    for i,name in ipairs(names) do
        local y=i*3+0.5
        -- Each route uses a real force with its own thermal research.
        -- The prototype MK suffix no longer grants a preservation rate.
        local force = game.create_force("aai-preservation-" .. i)
        for tier = 1, i - 1 do
            force.technologies["cold-chain-refrigeration-mk" .. tier].researched = true
        end
        local chest=assert(surface.create_entity{name="steel-chest",position={0.5,y},force=force})
        chest.insert{name=part,count=100,spoil_percent=0.5}
        local belt=assert(surface.create_entity{name="transport-belt",position={2.5,y},direction=defines.direction.east,force=force})
        local loader=assert(surface.create_entity{name=name,position={1.5,y},direction=defines.direction.east,type="output",force=force,raise_built=true})
        storage.tests[i]={chest=chest,belt=belt,loader=loader}
    end
    extended.setup(surface, names)
end)

script.on_event(defines.events.on_tick,function(e)
    if mode == "graphics-only" then return end
    -- Factorio applies merges at the end of a tick. Verify the resulting
    -- force only after the source has actually been destroyed.
    if e.tick == 1 then
        local destination = game.forces["aai-thermal-first"]
        -- Deliberately stale conditional recipe access tests the merge
        -- resynchronisation rather than merely the engine's research policy.
        destination.recipes["aai-fast-cold-chain-mk1-loader"].enabled = true
        game.merge_forces(game.forces["aai-equipment-first"], destination)
    elseif e.tick == 3 then
        assert(not game.forces["aai-equipment-first"], "Source force was not merged")
        local destination = assert(game.forces["aai-thermal-first"])
        check_loader_matrix(destination, storage.research_families)
        for tier = 1, 3 do
            assert(not destination.technologies["cold-chain-refrigeration-mk"..tier].researched,
                "Source thermal research leaked into destination")
        end
        local fresh = game.create_force("aai-equipment-first")
        check_loader_matrix(fresh, storage.research_families)
        game.merge_forces(fresh, game.forces.neutral)
        game.merge_forces(destination, game.forces.neutral)
        storage.research_families = nil
        log("AAI-TEST PASS: deferred force merge and recreation")
    end
    if e.tick==60 or e.tick==180 or e.tick==780 then report(e.tick) end
    extended.tick(e.tick)
end)
