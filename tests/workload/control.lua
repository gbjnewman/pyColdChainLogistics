-- Same map and inputs for both packages. Only the separate
-- diagnostic replay reads the registry or samples the cargo after placement.
local rig = require("rig")
local case = require("workload")
local groups = math.ceil(case.count / 6)
local width = math.ceil(math.sqrt(groups))
local watts = 4000000
local expiry = 2400
local outage, restore = 5400, 9000

local function centre(i)
    local offset = math.floor(width / 2)
    return (i % width - offset) * 20, (math.floor(i / width) - offset) * 20
end

script.on_init(function()
    local surface = game.surfaces.nauvis
    local radius = math.floor(width / 2) * 20 + 10
    surface.request_to_generate_chunks({0, 0}, math.ceil(radius / 32) + 1)
    surface.force_generate_chunk_requests()
    for y = -radius, radius, 16 do
        local tiles = {}
        for dy = 0, 15 do
            for x = -radius, radius do
                tiles[#tiles + 1] = {name = "landfill", position = {x, y + dy}}
            end
        end
        surface.set_tiles(tiles, true, true, true)
    end
    storage.sources, storage.samples = {}, {}
    storage.start, storage.built = game.tick, 0
    for i = 0, groups - 1 do
        local x, y = centre(i)
        storage.sources[i + 1] = rig.grid(surface, game.forces.player, x, y, watts)
    end
    log("[S5] prepared " .. case.count)
end)

local function build(i)
    local x, y = centre(math.floor(i / 6))
    local small = i % 2 == 0
    local role = small and "shed" or "storehouse"
    local entity = rig.place(game.surfaces.nauvis, game.forces.player, "cc-refrigerated-" .. role,
        x + (small and -6 or 6), y + 6 * (math.floor(i % 6 / 2) - 1))
    -- Each group of six contains all three fill levels for both roles.
    if case.empty or i % 3 == 0 then return end
    local inv = entity.get_inventory(defines.inventory.chest)
    local filled = i % 3 == 1 and math.floor(#inv / 2) or #inv
    local count = (filled - 1) * prototypes.item.agar.stack_size
    assert(inv[1].set_stack{name = "petri-dish-bacteria", count = 1})
    inv[1].spoil_tick = storage.start + expiry
    assert(inv[1].spoil_tick == storage.start + expiry)
    assert(inv.insert{name = "agar", count = count, spoil_percent = 0.125} == count)
    assert(inv[filled].name == "agar")
    storage.samples[#storage.samples + 1] = {inventory = inv, initial = inv[2].spoil_tick}
end

local function observe(t)
    local m = remote.call("cc-workload", "snapshot", game.tick, t == restore)
    local live, saved = 0, 0
    for _, sample in ipairs(storage.samples) do
        local inv = sample.inventory
        if inv[1].name == "petri-dish-bacteria" then
            live = live + 1
        else
            assert(inv[1].name == "petri-dish")
        end
        assert(inv[2].name == "agar")
        saved = saved + inv[2].spoil_tick - sample.initial
    end
    m.tick, m.samples, m.live = t, #storage.samples, live
    if m.samples > 0 then m.saved = saved / m.samples end
    if t == case.finish then
        assert(m.first == case.count, "Expected every facility to receive service")
        m.recovery_limit = case.finish - restore
        m.recovery_timeout = m.recovery_ticks == nil
    end
    log("[S5] snapshot " .. helpers.table_to_json(m))
end

script.on_event(defines.events.on_tick, function(event)
    local t = event.tick - storage.start
    if t <= 0 then return end
    if storage.built < case.count then
        local target = math.ceil(case.count * math.min(t, case.spread) / case.spread)
        for i = storage.built, target - 1 do build(i) end
        storage.built = target
    end
    if t == case.checkpoint then
        assert(storage.built == case.count)
        if remote.interfaces["cc-workload"] then
            local snapshot = remote.call("cc-workload", "snapshot", game.tick)
            assert(snapshot.first == case.count and snapshot.scans == case.count and snapshot.visits == case.count,
                "Save checkpoint needs exactly one scan of each facility")
        elseif game.is_multiplayer() then
            -- Pause the loopback server until the runner requests a clean save.
            game.tick_paused = true
            log(string.format("[S7] checkpoint tick=%d buildings=%d", t, storage.built))
        end
    end
    if t == outage or t == restore then
        for _, source in ipairs(storage.sources) do
            source.power_production = t == outage and 0 or watts / 60
            source.energy = 0
        end
    end
    if t == expiry + 2 or t == outage or t == restore or t == case.finish then
        if remote.interfaces["cc-workload"] then observe(t) end
        if t == case.finish then
            assert(storage.built == case.count)
            local expected = case.empty and 0 or case.count - math.ceil(case.count / 3)
            assert(#storage.samples == expected, "Unexpected number of loaded buildings")
            log("[S5] complete " .. t)
        end
    end
end)
