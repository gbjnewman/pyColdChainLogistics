-- Test a fresh map saved by --create and reloaded by the headless tick runner.
local checks = require("prototypes")
local circulation = require("circulation")
local lifecycle = require("lifecycle")
local observations = require("observations")
local power = require("power")
local precision = require("precision")
local rig = require("rig")
local transfers = require("transfers")
local transition = require("transition")
local vanilla = require("vanilla")
local py = script.active_mods.pyindustry
local reloaded = false

local function check_status(entity, mode)
    local status = assert(entity.custom_status, "Missing status on " .. entity.name)
    local label = status.label
    if storage.no_decay then
        assert(label[1] == "cc-status.decay-disabled" and status.diode == defines.entity_status_diode.yellow)
        label = label[2]
    else
        assert(status.diode == defines.entity_status_diode.green)
    end
    assert(label[1] == "cc-status." .. mode and label[2] == string.format("%.1f", rig.state(entity).temperature),
        "Unexpected " .. entity.name .. " reading " .. serpent.line(status))
    log("[CC-SHED] PASS status " .. entity.name .. " " .. serpent.line(status))
end

local function check_scan_cost(entity)
    local state = rig.state(entity)
    local inventory = entity.get_inventory(defines.inventory.chest)
    assert(state.scan_cost == #inventory, "Scan cost differs from native capacity for " .. entity.name)
    assert(state.scan_cost <= state.max_scan_slots and state.slots_per_tick == 4 * state.max_scan_slots,
        "Invalid scan budget")
    if py then
        assert(state.has_timers == settings.startup["py-enable-decay"].value, "Unexpected Py timer cache")
    end
    log(string.format("[CC-SHED] %s quality=%s scan=%d budget=%d",
        entity.name, entity.quality.name, state.scan_cost, state.slots_per_tick))
end

script.on_init(function()
    checks.check()
    local surface, force = rig.prepare_surface()
    storage.start = game.tick
    if py then
        transition.init(surface, force)
        if not settings.startup["py-enable-decay"].value then
            storage.no_decay = storage.steady[1].entity
            return
        end
        lifecycle.init(surface, force)
        power.init(surface, force)
        transfers.init(surface, force)
        circulation.init(surface, force)
    else
        vanilla.init(surface, force)
    end
    -- These saves receive a configuration change on reload. Omit the build
    -- event for one container to exercise the surface search independently.
    if script.active_mods.quality then
        local placed = assert(surface.create_entity{
            name = py and "cc-refrigerated-storehouse" or "cc-refrigerated-steel-chest",
            position = {20, 18}, force = force, raise_built = false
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
            "Existing container was not scheduled on configuration change")
        log("[CC-SHED] PASS " .. (py and "storehouse" or "chest") .. " discovery")
    end
    log("[CC-SHED] PASS configuration")
end)

script.on_event(defines.events.on_tick, function(event)
    if not storage.start then return end
    local elapsed = event.tick - storage.start
    if py then transition.tick(elapsed) end
    if elapsed == 1 or elapsed == 2760 then
        -- These isolated supplies start charged, including the first tick.
        for _, p in ipairs(py and storage.steady or storage.power) do
            check_status(p.entity, elapsed == 1 and "cooling" or "maintenance")
        end
    end
    if elapsed == 1 then
        assert(reloaded, "Expected to reload the saved refrigeration fixtures")
        log("[CC-SHED] PASS reload")
        if storage.no_decay then
            check_scan_cost(storage.no_decay)
        else
            for _, p in ipairs(storage.power) do check_scan_cost(p.entity) end
            if storage.undiscovered then check_scan_cost(storage.undiscovered) end
        end
        log("[CC-SHED] PASS scan costs")
    end
    if not py then return vanilla.tick(elapsed) end
    if storage.no_decay then
        if elapsed == 5800 then
            local state = rig.state(storage.no_decay)
            assert(state.last_accounted_tick > storage.start + 1 and state.interface.energy > 0
                and math.abs(state.temperature - 5) < 0.001, "Cooling stopped with decay disabled")
            assert(not state.last_scan_tick and not state.pending_preservation,
                "Unexpected inventory work with decay disabled")
            log("[CC-SHED] PASS thermal only")
        end
        return
    end
    lifecycle.tick(elapsed)
    observations.tick(elapsed)
    power.tick(elapsed)
    transfers.tick(elapsed)
    circulation.tick(elapsed)
    precision.tick(elapsed)
end)
