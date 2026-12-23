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
end)

script.on_load(function() reloaded = true end)
script.on_configuration_changed(function(event)
    if not storage.power or not event.mod_changes[script.mod_name] then return end
    local p = storage.power
    local state = remote.call("cc-shed-test", "get", p.shed.unit_number)
    assert(state.interface == p.interface and state.next_due_tick == p.deadline,
        "Configuration change lost the initial collection window")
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
