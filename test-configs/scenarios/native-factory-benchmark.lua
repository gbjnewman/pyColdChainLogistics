-- Seed a disposable native benchmark save, then unregister the fixture.
-- This file is injected only during save generation, never during measurement.
local scheduler = require("script.scheduler")
local config = require("script.config")
local routes, freezers, started, slots = {}, {}, nil, 0
local item = "yumako"
local east = defines.direction.east

local function setup()
    local surface = game.surfaces.nauvis
    local force = game.forces.player
    for tier = 1, 3 do
        force.technologies["cold-chain-refrigeration-mk" .. tier].researched = true
    end
    local area = {{90, 90}, {350, 350}}
    surface.request_to_generate_chunks({x = 220, y = 220}, 7)
    surface.force_generate_chunk_requests()
    for _, entity in ipairs(surface.find_entities_filtered {
        area = area, type = {"tree", "simple-entity", "cliff"},
    }) do entity.destroy() end
    local tiles = {}
    for x = 90, 349 do
        for y = 90, 349 do
            tiles[#tiles + 1] = {name = "grass-1", position = {x = x, y = y}}
        end
    end
    surface.set_tiles(tiles, true)

    local function place(name, x, y, direction)
        return assert(surface.create_entity {
            name = name, position = {x = x, y = y}, direction = direction,
            force = force, raise_built = true,
        }, "Cannot place " .. name .. " at " .. x .. "," .. y)
    end
    local function power(x, y)
        local pole = place("substation", x, y)
        local generator = place("electric-energy-interface", x, y + 3)
        generator.power_production = 100000000 / 60
        generator.power_usage = 0
        generator.energy = generator.electric_buffer_size
        assert(pole.electric_network_id == generator.electric_network_id)
        return pole
    end
    local function inventory(entity, count)
        local inv = assert(entity.get_inventory(defines.inventory.chest))
        assert(scheduler.entry_for(entity.unit_number), "Missing scheduler entry")
        slots = slots + #inv
        if count then
            for i = 1, #inv do
                assert(inv[i].set_stack{name = item, count = count})
                inv[i].spoil_tick = game.tick + 10000
            end
        end
        return inv
    end
    local function arm(x, y)
        local inserter = place("fast-inserter", x, y, east)
        if inserter.pickup_position.x > inserter.position.x then
            inserter.direction = defines.direction.west
        end
        assert(inserter.pickup_position.x < inserter.position.x)
        return inserter
    end

    -- 100 continuously supplied native belt routes, each with two tracked
    -- chests. There is no scripted replenishment or transfer in the sample.
    for i = 0, 99 do
        local x, y = 100.5 + (i % 10) * 24, 100.5 + math.floor(i / 10) * 16
        local loader, unloader = arm(x + 1, y), arm(x + 10, y)
        local source = place("refrigerated-steel-chest-mk" .. (i % 3 + 1),
            loader.pickup_position.x, loader.pickup_position.y)
        for dx = 2, 9 do place("transport-belt", x + dx, y, east) end
        local destination = place("refrigerated-steel-chest-mk" .. ((i + 1) % 3 + 1),
            unloader.drop_position.x, unloader.drop_position.y)
        loader.pickup_target = source
        unloader.drop_target = destination
        assert(loader.pickup_target == source and unloader.drop_target == destination)
        local pole = power(x + 6, y + 5)
        assert(loader.electric_network_id == pole.electric_network_id
            and unloader.electric_network_id == pole.electric_network_id,
            "Route inserters lack power")
        local input = inventory(source, prototypes.item[item].stack_size)
        local output = inventory(destination)
        routes[#routes + 1] = {input = input, output = output}
    end

    -- 40 stocked deep freezers with their real powered buffers.
    for i = 0, 39 do
        local x, y = 105 + (i % 10) * 24, 270 + math.floor(i / 10) * 20
        local freezer = place("freezing-warehouse", x, y)
        inventory(freezer, 1)
        local proxy = assert(surface.find_entity("cold-chain-power-proxy", freezer.position))
        local pole = place("substation", x + 5, y)
        local generator = place("electric-energy-interface", x + 8, y)
        generator.power_production = 100000000 / 60
        generator.power_usage = 0
        generator.energy = generator.electric_buffer_size
        assert(proxy.electric_network_id == pole.electric_network_id
            and generator.electric_network_id == pole.electric_network_id,
            "Freezer lacks power")
        proxy.energy = proxy.electric_buffer_size
        freezers[#freezers + 1] = proxy
    end
    assert(storage.total_work == slots)
    assert(game.speed == 1 and not config.skip_unchanged)
    started = game.tick
end

script.on_nth_tick(1, function()
    if not started then setup(); return end
    if game.tick - started < 900 then return end
    local delivered = 0
    for _, route in ipairs(routes) do
        local count = route.output.get_item_count(item)
        assert(count > 0, "Route did not deliver cargo during warmup")
        assert(route.input.get_item_count(item) > 600
            and route.output.get_insertable_count(item) > 600,
            "Insufficient cargo or receiving capacity for the measured interval")
        delivered = delivered + count
    end
    for _, proxy in ipairs(freezers) do
        assert(proxy.energy >= proxy.electric_buffer_size * 0.99,
            "Freezer is not fully supplied")
    end
    assert(storage.total_work == slots)
    log(("FACTORY-SEED PASS routes=%d freezers=%d slots=%d queue=%d delivered=%d")
        :format(#routes, #freezers, slots, #storage.queue, delivered))
    script.on_nth_tick(1, nil)
    game.server_save("native-factory-ready")
end)
