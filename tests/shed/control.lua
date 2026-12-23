-- Test a fresh map saved by --create and reloaded by the headless tick runner.
local checks = require("prototypes")
local lifecycle = require("lifecycle")
local power = require("power")
local transfers = require("transfers")
local reloaded = false

script.on_init(function()
    checks.check()
    if not script.active_mods.pyindustry or not settings.startup["py-enable-decay"].value then return end

    local surface, force = game.surfaces.nauvis, game.forces.player
    surface.request_to_generate_chunks({0, 0}, 3)
    surface.force_generate_chunk_requests()
    local tiles = {}
    for x = -70, 90 do
        for y = -60, 30 do
            tiles[#tiles + 1] = {name = "landfill", position = {x, y}}
        end
    end
    surface.set_tiles(tiles, true, true, true)
    storage.start = game.tick
    lifecycle.init(surface, force)
    power.init(surface, force)
    transfers.init(surface, force)
    -- This save will receive a configuration change on reload. Leave a
    -- Storehouse undiscovered to exercise the surface search independently.
    if script.active_mods.quality then
        local placed = assert(surface.create_entity{
            name = "cc-refrigerated-storehouse", position = {20, 18}, force = force, raise_built = false
        })
        assert(not remote.call("cc-shed-test", "get", placed.unit_number))
        storage.undiscovered = placed
    end
end)

script.on_load(function() reloaded = true end)
script.on_configuration_changed(function(event)
    if not storage.power or not event.mod_changes[script.mod_name] then return end
    for _, p in ipairs(storage.power) do
        local state = remote.call("cc-shed-test", "get", p.entity.unit_number)
        assert(state.interface == p.interface and state.next_due_tick == p.deadline,
            "Configuration change lost the initial collection window for " .. p.role)
        assert(p.entity.surface.count_entities_filtered{
            name = "cc-refrigeration-power", position = p.entity.position, radius = 1
        } == 1, "Configuration change duplicated the interface for " .. p.role)
    end
    if storage.undiscovered then
        local state = remote.call("cc-shed-test", "get", storage.undiscovered.unit_number)
        assert(state and state.interface.valid and state.next_due_tick == game.tick + 1,
            "Existing Storehouse was not scheduled on configuration change")
        log("[CC-SHED] PASS storehouse discovery")
    end
    log("[CC-SHED] PASS configuration")
end)

script.on_event(defines.events.on_tick, function(event)
    if not storage.start then return end
    local elapsed = event.tick - storage.start
    if elapsed == 1 then
        assert(reloaded, "Expected to reload the saved Shed fixtures")
        log("[CC-SHED] PASS reload")
    end
    lifecycle.tick(elapsed)
    power.tick(elapsed)
    transfers.tick(elapsed)
end)
