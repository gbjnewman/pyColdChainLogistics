-- Alternate control.lua for a fresh map with only one placement batch.
local rig = require("rig")
local joules_per_tick = 400000 / 60
local resumed = false

local function near(label, actual, expected)
    assert(math.abs(actual - expected) < 1e-6,
        string.format("%s expected %.9f, got %.9f", label, expected, actual))
end

script.on_init(function()
    local surface, force = rig.prepare_surface()
    storage.start = game.tick
    storage.batch = {}
    -- Six normal Storehouses per 4 MW supply. All first scans have the
    -- same deadline, and creation order gives increasing unit numbers.
    repeat
        local i = #storage.batch
        local grid = math.floor(i / 6)
        local x, y = -54 + (grid % 5) * 26, -48 + math.floor(grid / 5) * 26
        if i % 6 == 0 then rig.grid(surface, force, x, y, 4000000) end
        local entity = rig.place(surface, force, "cc-refrigerated-storehouse",
            x + (i % 2 == 0 and -6 or 6), y + 6 * (math.floor(i % 6 / 2) - 1))
        local state = rig.state(entity)
        if i == 0 then
            -- The first Storehouse will have observed this slot before the checkpoint.
            local resident = entity.get_inventory(defines.inventory.chest)[1]
            assert(resident.set_stack{name = "agar", count = 1})
            storage.initial_expiry = resident.spoil_tick
            storage.q = math.floor(state.slots_per_tick / state.scan_cost)
            assert(storage.q >= 4 and state.has_timers)
            log(string.format("[CC-SHED] congestion budget=%d cost=%d Q=%d batch=%d",
                state.slots_per_tick, state.scan_cost, storage.q, 2 * storage.q + 1))
        end
        assert(state.next_due_tick == storage.start + 1)
        near("initial buffer", state.interface.electric_buffer_size, 2 * joules_per_tick)
        storage.batch[i + 1] = {entity = entity, interface = state.interface}
    until #storage.batch == 2 * storage.q + 1
end)

script.on_load(function() resumed = storage.checkpoint end)

script.on_event(defines.events.on_tick, function(event)
    local t = event.tick - storage.start
    if t == 0 then return end
    local q, batch = storage.q, storage.batch
    if t == 1 and not resumed then
        -- The loopback server runs without instrument mode. Inspect native
        -- buffers here and let the runner save the paused map on shutdown.
        assert(not storage.checkpoint and not remote.interfaces["cc-shed-test"], "Expected the loopback server")
        for i, building in ipairs(batch) do
            near("first tick buffer " .. i, building.interface.energy, i <= q and 0 or joules_per_tick)
        end
        storage.checkpoint = true
        game.tick_paused = true
        log(string.format("[CC-SHED] checkpoint tick=1 visited=%d waiting=%d", q, q + 1))
        return
    end

    assert(resumed, "Expected the saved backlog")
    if not remote.interfaces["cc-shed-test"] then
        -- A second server run starts from the tick-one backlog. The first
        -- Storehouse reaches maintenance at full power before its next scan.
        if t == 2760 then
            storage.cooled = true
            game.tick_paused = true
            log("[CC-SHED] checkpoint tick=2760")
        end
        return
    end
    if storage.cooled then
        local first = rig.state(batch[1].entity)
        if t == 2761 then
            local elapsed = first.last_scan_tick - storage.start
            assert(first.last_accounted_tick == storage.start + 2760 and elapsed < 2760)
            near("pending credit after reload", first.pending_preservation, (2760 ^ 2 - elapsed ^ 2) / 6900)
            log(string.format("[CC-SHED] reload pending=%.9f", first.pending_preservation))
        elseif first.last_scan_tick == event.tick then
            local resident = batch[1].entity.get_inventory(defines.inventory.chest)[1]
            local saved = resident.spoil_tick - storage.initial_expiry
            assert(not first.pending_preservation)
            near("settled credit after reload", saved + first.preservation_remainder,
                2760 ^ 2 / 6900 + 0.8 * (t - 2760))
            log(string.format("[CC-SHED] PASS pending credit settled tick=%d saved=%d", t, saved))
        end
        return
    end
    if t == 2 or t == 3 then
        if t == 2 then
            -- Full cooling from 28°C prevents 0.8 * t² / (2 * 23 * 120) ticks of ageing.
            local remainder = rig.state(batch[1].entity).preservation_remainder
            near("saved first-tick remainder", remainder, 1 / 6900)
            log(string.format("[CC-SHED] reload remainder=%.9f", remainder))
            -- Same cargo and expiry, but this slot has no pre-save observation.
            local inv = batch[1].entity.get_inventory(defines.inventory.chest)
            assert(inv[1].spoil_tick == storage.initial_expiry, "First visit changed the expiry")
            assert(inv[2].set_stack{name = "agar", count = 1})
            inv[2].spoil_tick = storage.initial_expiry
        end
        local visited = 0
        for i, building in ipairs(batch) do
            local state = rig.state(building.entity)
            assert(state.heap_size == #batch and state.interface == building.interface)
            local first = math.ceil(i / q)
            if first > t then
                assert(not state.last_scan_tick and state.last_accounted_tick == storage.start
                    and state.next_due_tick == storage.start + 1)
                near("saturated buffer", state.interface.energy, 2 * joules_per_tick)
                near("capacity", state.interface.electric_buffer_size, 2 * joules_per_tick)
            else
                assert(state.last_scan_tick == storage.start + first and state.last_accounted_tick == state.last_scan_tick
                    and state.next_due_tick > event.tick)
                assert(state.collection_overdue == (first == 3), "Unexpected overdue state for " .. i)
                near("refill", state.interface.energy, (t - first) * joules_per_tick)
                -- Full power cools 1/120°C per tick. The final building
                -- receives only two ticks of energy over three elapsed ticks.
                local expected = first == 3 and 28 - 1 / 72 or 28 - first / 120
                near("temperature " .. i, state.temperature, expected)
                if first == t then visited = visited + 1 end
            end
        end
        assert(visited == (t == 2 and q or 1))
        local last = rig.state(batch[#batch].entity)
        log(string.format("[CC-SHED] resumed tick=%d visited=%d last=%.9f C buffer=%.3f J",
            t, visited, last.temperature, last.interface.energy))
        if t == 3 then storage.follow_up = last.next_due_tick end
    elseif event.tick == storage.follow_up then
        local last = rig.state(batch[#batch].entity)
        assert(last.last_scan_tick > storage.start + 3 and not last.collection_overdue)
        local inv = batch[1].entity.get_inventory(defines.inventory.chest)
        assert(inv[1].spoil_tick > storage.initial_expiry, "Resident lost its observation on reload")
        assert(inv[2].spoil_tick == storage.initial_expiry, "Post-reload arrival received past credit")
        local first = rig.state(batch[1].entity)
        local elapsed = first.last_scan_tick - storage.start
        local saved = inv[1].spoil_tick - storage.initial_expiry
        near("resident credit after reload", saved + first.preservation_remainder, elapsed ^ 2 / 6900)
        log(string.format("[CC-SHED] reload resident credit=%d arrival credit=0 remainder=%.9f",
            saved, first.preservation_remainder))
        log(string.format("[CC-SHED] PASS congestion batch=%d recovered tick=%d", #batch, t))
    end
end)
