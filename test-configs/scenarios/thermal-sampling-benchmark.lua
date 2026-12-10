-- Injected into the current tree by benchmark_preservation.sh, never shipped.
-- Isolate the real per-tick freezer power pass from inventory and probe work.
assert(not script.active_mods["factorio-test"]
    and not script.active_mods["py-cold-chain-release-upgrade-test"],
    "Thermal sampling benchmark must not load gameplay or migration fixtures")

local scheduler = require("script.scheduler")
local executor = require("script.executor")

local FREEZER = "freezing-warehouse"
local FREEZER_COUNT = 1000
local GRID_WIDTH = 32
local SPACING = 9
local WARMUP_TICKS = 120
local MEASURE_TICKS = 1200

-- Descending counts keep every freezer in each measured subset continuously
-- sampled from the first phase. This avoids introducing missed-tick paths
-- merely by changing the size of the active sample set.
local phases = {}
for _, count in ipairs({1000, 200, 40}) do
    for _, speed in ipairs({1, 2, 4, 8}) do
        phases[#phases + 1] = {freezers = count, speed = speed}
    end
end

local uids, proxies, all_index = {}, {}, {}
local results = {}
local phase_index, phase = 0, nil
local warmup_remaining, measured_ticks = 0, 0
local profiler
local started, finished, report_written = false, false, false
local queue_size, total_work

local function count_keys(values)
    local count = 0
    for _ in pairs(values) do count = count + 1 end
    return count
end

local function select_phase(index)
    phase_index = index
    phase = phases[index]
    local index_subset = {}

    for i = 1, phase.freezers do
        local uid = uids[i]
        local key = assert(all_index[uid], "Freezer missing from warehouse index")
        local entry = assert(scheduler.entry_for(key), "Freezer scheduler entry missing")
        assert(entry.cold_state, "Freezer has no thermal state")
        local proxy = assert(proxies[i] and proxies[i].valid and proxies[i],
            "Freezer power proxy missing")

        index_subset[uid] = key
    end

    storage.warehouse_index = index_subset
    assert(count_keys(storage.warehouse_index) == phase.freezers,
        "Incorrect active freezer sample count")

    game.speed = phase.speed
    warmup_remaining = WARMUP_TICKS
    measured_ticks = 0
    profiler = helpers.create_profiler(true)
end

local original_power = executor.check_warehouse_power
function executor.check_warehouse_power(tick)
    if finished then return end
    if not started or not phase then
        return original_power(tick)
    end

    if warmup_remaining > 0 then
        original_power(tick)
        warmup_remaining = warmup_remaining - 1
        return
    end

    profiler.restart()
    original_power(tick)
    profiler.stop()
    measured_ticks = measured_ticks + 1

    if measured_ticks == MEASURE_TICKS then
        assert(count_keys(storage.warehouse_index) == phase.freezers,
            "A freezer power proxy became invalid during measurement")
        local profiler_text = tostring(profiler)
        assert(profiler_text ~= "", "Profiler returned no timing data")
        results[#results + 1] = {
            freezers = phase.freezers,
            speed = phase.speed,
            ticks = measured_ticks,
            profiler_text = profiler_text,
        }
        log(("THERMAL-SAMPLE freezers=%d speed=%dx ticks=%d profiler=%s")
            :format(phase.freezers, phase.speed, measured_ticks, profiler_text))

        if phase_index < #phases then
            select_phase(phase_index + 1)
        else
            phase = nil
            finished = true
        end
    end
end

local function setup()
    assert(prototypes.entity[FREEZER], "Freezing warehouse prototype is unavailable")

    local surface = game.surfaces.nauvis
    local extent = GRID_WIDTH * SPACING
    surface.request_to_generate_chunks({x = extent / 2, y = extent / 2}, 10)
    surface.force_generate_chunk_requests()

    local area = {{-8, -8}, {extent + 8, extent + 8}}
    for _, obstacle in ipairs(surface.find_entities_filtered{
        area = area, type = {"tree", "simple-entity", "cliff"},
    }) do
        obstacle.destroy()
    end

    local tiles = {}
    for x = 0, extent - 1 do
        for y = 0, extent - 1 do
            tiles[#tiles + 1] = {name = "grass-1", position = {x, y}}
        end
    end
    surface.set_tiles(tiles, true)

    for i = 1, FREEZER_COUNT do
        local x = ((i - 1) % GRID_WIDTH) * SPACING
        local y = math.floor((i - 1) / GRID_WIDTH) * SPACING
        local entity = assert(surface.create_entity{
            name = FREEZER,
            position = {x, y},
            force = game.forces.player,
            raise_built = true,
        }, "Failed to place freezer " .. i)
        local proxy = assert(surface.find_entity("cold-chain-power-proxy", entity.position),
            "Freezer power proxy was not created")
        proxy.energy = proxy.electric_buffer_size
        uids[i], proxies[i] = entity.unit_number, proxy
    end

    for uid, key in pairs(storage.warehouse_index) do
        all_index[uid] = key
    end
    assert(count_keys(all_index) == FREEZER_COUNT,
        "Expected exactly 1,000 indexed freezers")

    local cold_states = {}
    for i = 1, FREEZER_COUNT do
        local entry = assert(scheduler.entry_for(all_index[uids[i]]))
        assert(entry.cold_state, "Freezer entry has no thermal state")
        cold_states[entry.cold_state] = true
    end
    assert(count_keys(cold_states) == FREEZER_COUNT,
        "Expected one thermal state per freezer")

    queue_size, total_work = #storage.queue, storage.total_work

    -- The benchmark measures check_warehouse_power only. Keep the real
    -- on_tick call path, but remove the inventory scheduler and count probes
    -- after setup so neither can contaminate the profiler window.
    scheduler.tick = function() end
    executor.run_probes = function() end

    started = true
    select_phase(1)
end

local function write_report()
    local output = {}
    for _, result in ipairs(results) do
        output[#output + 1] = (
            "THERMAL-SAMPLE freezers=%d speed=%dx ticks=%d\nPower pass total (%d ticks): "
        ):format(result.freezers, result.speed, result.ticks, result.ticks)
        output[#output + 1] = result.profiler_text
        output[#output + 1] = "\n"
    end
    -- helpers.write_file accepts one localised string; a 12-case table would
    -- exceed Factorio's 20-parameter localised-string limit.
    helpers.write_file("benchmark-thermal-sampling.txt", table.concat(output))
end

script.on_nth_tick(1, function()
    if not started then
        setup()
    elseif finished and not report_written then
        assert(#results == #phases, "Thermal sampling benchmark ended early")
        assert(#storage.queue == queue_size and storage.total_work == total_work,
            "Inventory queue changed during isolated thermal sampling")
        write_report()
        report_written = true
        script.finish_test(true)
    end
end)
