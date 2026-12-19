--- Integration tests for the preservation runtime.
--
-- These tests run inside Factorio through Factorio Test. Space Age is enabled
-- by factorio-test.json so yumako provides a known spoilable item.
--
-- The rate-history tests change the config snapshot directly. Script-written
-- runtime settings do not raise the player-only setting-changed event; this
-- exercises category-specific rate boundaries without changing saved settings
-- or forcing an early inventory visit.

local config = require("script.config")
local executor = require("script.executor")
local scheduler = require("script.scheduler")

local SPOILABLE_ITEM = "yumako"
local DEFAULT_RATES = {
    fridge = 5,
    wagon = 10,
    inserter = 20,
    warehouse = 0,
    platform = 0,
}
local WAREHOUSE_POWER_THRESHOLD = 1200000
local WAREHOUSE_POWER_CAPACITY = 3000000000

assert(prototypes.item[SPOILABLE_ITEM]
    and prototypes.item[SPOILABLE_ITEM].get_spoil_ticks() > 0,
    "The preservation tests require Space Age and its yumako item")

local fixtures = {}
local platforms = {}
local next_position = 0

local function reserve_position()
    next_position = next_position + 1
    return next_position
end

local function register_fixture(entity)
    fixtures[#fixtures + 1] = {
        entity = entity,
        unit_number = entity.unit_number,
    }
    return entity
end

local function create_entity(name, force)
    local next_position = reserve_position()
    local surface = game.surfaces.nauvis
    local target = { x = next_position * 12, y = 0 }
    local position = surface.find_non_colliding_position(name, target, 32, 1)
    if not position then
        -- The benchmark creates enough fixtures to leave the test scenario's
        -- initially generated area. Generate the target chunk before retrying.
        surface.request_to_generate_chunks(target, 1)
        surface.force_generate_chunk_requests()
        position = surface.find_non_colliding_position(name, target, 32, 1)
    end
    assert(position, "Could not find a position for " .. name)

    local entity = surface.create_entity {
        name = name,
        position = position,
        force = force or game.forces.player,
        raise_built = true,
    }
    assert(entity, "Could not create " .. name)
    return register_fixture(entity)
end

local function create_warehouse()
    local warehouse = create_entity("preservation-warehouse")
    local proxy = game.surfaces.nauvis.find_entity(
        "warehouse-power-proxy", warehouse.position)
    assert(proxy, "Building a preservation warehouse did not create its power proxy")
    register_fixture(proxy)
    return warehouse, proxy
end

local function create_platform()
    local platform = game.forces.player.create_space_platform {
        name = "preservation-test-" .. game.tick .. "-" .. (#platforms + 1),
        planet = "nauvis",
        starter_pack = {
            name = "space-platform-starter-pack",
            quality = "normal",
        },
    }
    assert(platform, "Could not create the test space platform")

    local hub = platform.apply_starter_pack(true)
    assert(hub, "Could not apply the test platform starter pack")
    platforms[#platforms + 1] = platform
    return platform, hub
end

local function extend_platform(platform, first_x, last_x)
    local tiles = {}
    for x = first_x, last_x do
        for y = -2, 1 do
            tiles[#tiles + 1] = {
                name = "space-platform-foundation",
                position = { x = x, y = y },
            }
        end
    end
    platform.surface.set_tiles(tiles, false, false, false, false)
end

local function create_platform_bay(platform, name, position, quality)
    local bay = platform.surface.create_entity {
        name = name,
        position = position,
        quality = quality or "normal",
        force = game.forces.player,
        raise_built = true,
    }
    assert(bay, "Could not create platform cargo bay " .. name)
    assert(bay.cargo_bay_connection_owner == platform.hub,
        "Test cargo bay did not connect to its platform hub")
    return register_fixture(bay)
end

--- Create rolling stock without a build event, so on_train_created must track it.
local function create_preservation_wagon(name, force)
    local surface = game.surfaces.nauvis
    local x, y = 1001, 81

    for rail_x = x - 20, x + 20, 2 do
        local rail = surface.create_entity {
            name = "straight-rail",
            position = { x = rail_x, y = y },
            direction = defines.direction.east,
            force = force or game.forces.player,
        }
        assert(rail, "Could not create test rail at " .. rail_x)
        register_fixture(rail)
    end

    local wagon = surface.create_entity {
        name = name or "preservation-wagon",
        position = { x = x, y = y },
        direction = defines.direction.east,
        force = force or game.forces.player,
    }
    assert(wagon, "Could not create preservation wagon on the test rail")
    register_fixture(wagon)

    local locomotive = surface.create_entity {
        name = "locomotive",
        position = { x = x + 6, y = y },
        direction = defines.direction.east,
        force = force or game.forces.player,
    }
    assert(locomotive, "Could not create test locomotive")
    register_fixture(locomotive)

    return wagon
end

local function fill_inventory(inventory)
    local filled = 0
    for i = 1, #inventory do
        local stack = inventory[i]
        if not stack.valid_for_read then
            assert(stack.set_stack { name = SPOILABLE_ITEM, count = 1 },
                "Could not fill inventory slot " .. i)
            stack.spoil_tick = game.tick + 10000
            filled = filled + 1
        end
    end
    return filled
end

local function probe_for(unit_number)
    local probes = storage.probes or {}
    for i = 1, #probes do
        local probe = probes[i]
        if probe.uid == unit_number then return i, probe end
    end
end

local function add_spoilable_at(inventory, index)
    local stack = inventory[index]
    assert(stack and stack.set_stack { name = SPOILABLE_ITEM, count = 1 },
        "Could not put the test item into inventory slot " .. index)
    stack.spoil_tick = game.tick + 10000
    return stack
end

local function add_spoilable(inventory)
    assert(inventory, "Entity has no chest inventory")
    assert(inventory.insert { name = SPOILABLE_ITEM, count = 1 } == 1,
        "Could not insert the test item")

    local stack
    for i = 1, #inventory do
        local candidate = inventory[i]
        if candidate.valid_for_read and candidate.name == SPOILABLE_ITEM then
            stack = candidate
            break
        end
    end

    assert(stack, "Inserted test item could not be found in the inventory")
    stack.spoil_tick = game.tick + 10000
    return stack
end

local function reset_rates()
    config.rates = {
        fridge = DEFAULT_RATES.fridge,
        wagon = DEFAULT_RATES.wagon,
        inserter = DEFAULT_RATES.inserter,
        warehouse = DEFAULT_RATES.warehouse,
        platform = DEFAULT_RATES.platform,
    }
end

local function set_rate(key, rate)
    local previous = {}
    for name, value in pairs(config.rates) do
        previous[name] = value
    end
    config.rates[key] = rate
    executor.record_rate_change(game.tick, previous, config.rates)
end

local function destroy_fixture(fixture)
    local entity = fixture.entity
    if entity.valid then
        entity.destroy { raise_destroy = true }
    end

    local unit_number = fixture.unit_number
    if unit_number then
        executor.probe_remove(unit_number)
        for _, key in pairs(scheduler.chunk_keys(unit_number)) do
            executor.forget(key)
            scheduler.queue_remove(key)
        end
    end
end

local function register_hooks()
    before_each(function()
        fixtures = {}
        platforms = {}
        next_position = 0
        reset_rates()
        config.skip_unchanged = false
        executor.reset_rate_history(game.tick)
    end)

    after_each(function()
        for i = #fixtures, 1, -1 do
            destroy_fixture(fixtures[i])
        end
        for i = #platforms, 1, -1 do
            if platforms[i].valid then platforms[i].destroy(1) end
        end
        local upgrade_unit = storage.preservation_upgrade_test_unit
        if upgrade_unit then
            local entity = game.get_entity_by_unit_number(upgrade_unit)
            if entity and entity.valid then
                entity.destroy { raise_destroy = true }
            end
            storage.preservation_upgrade_test_unit = nil
        end
        reset_rates()
        config.skip_unchanged = false
        executor.reset_rate_history(game.tick)
    end)
end

return {
    register_hooks = register_hooks,
    DEFAULT_RATES = DEFAULT_RATES,
    SPOILABLE_ITEM = SPOILABLE_ITEM,
    WAREHOUSE_POWER_CAPACITY = WAREHOUSE_POWER_CAPACITY,
    WAREHOUSE_POWER_THRESHOLD = WAREHOUSE_POWER_THRESHOLD,
    add_spoilable = add_spoilable,
    add_spoilable_at = add_spoilable_at,
    create_entity = create_entity,
    create_platform = create_platform,
    create_platform_bay = create_platform_bay,
    create_preservation_wagon = create_preservation_wagon,
    create_warehouse = create_warehouse,
    extend_platform = extend_platform,
    fill_inventory = fill_inventory,
    probe_for = probe_for,
    register_fixture = register_fixture,
    reserve_position = reserve_position,
    set_rate = set_rate,
}
