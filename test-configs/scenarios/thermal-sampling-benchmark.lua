-- Injected into the current tree by benchmark_preservation.sh, never shipped.
-- Isolate the real per-tick freezer power pass from inventory and probe work.
assert(not script.active_mods["factorio-test"]
    and not script.active_mods["py-cold-chain-release-upgrade-test"],
    "Thermal sampling benchmark must not load gameplay or migration fixtures")

local scheduler = require("script.scheduler")
local executor = require("script.executor")

local FREEZER = "freezing-warehouse"
local FREEZER_COUNT = tonumber((script.test_arg or ""):match("^thermal%-sampling%-(%d+)$"))
assert(FREEZER_COUNT == 40 or FREEZER_COUNT == 200 or FREEZER_COUNT == 1000,
    "Expected thermal-sampling-40, thermal-sampling-200 or thermal-sampling-1000")

local SPACING = 9
local WARMUP_TICKS = 120
local MEASURE_TICKS = 1200
local speeds = {1, 2, 4, 8}

local results = {}
local phase_index, phase_speed = 0, nil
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
    phase_speed = speeds[index]
    game.speed = phase_speed
    warmup_remaining = WARMUP_TICKS
    measured_ticks = 0
    profiler = helpers.create_profiler(true)
end

local original_power = executor.check_warehouse_power
function executor.check_warehouse_power(tick)
    if finished then return end
    if not started then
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
        assert(count_keys(storage.warehouse_index) == FREEZER_COUNT,
            "A freezer power proxy became invalid during measurement")
        results[#results + 1] = {
            freezers = FREEZER_COUNT,
            speed = phase_speed,
            ticks = measured_ticks,
            profiler = profiler,
        }
        log(("THERMAL-SAMPLE freezers=%d speed=%dx ticks=%d")
            :format(FREEZER_COUNT, phase_speed, measured_ticks))

        if phase_index < #speeds then
            select_phase(phase_index + 1)
        else
            finished = true
        end
    end
end

local function setup()
    assert(prototypes.entity[FREEZER], "Freezing warehouse prototype is unavailable")

    local grid_width = math.ceil(math.sqrt(FREEZER_COUNT))
    local grid_height = math.ceil(FREEZER_COUNT / grid_width)
    local extent_x, extent_y = grid_width * SPACING, grid_height * SPACING
    local radius = math.ceil(math.max(extent_x, extent_y) / 64) + 2

    local surface = game.surfaces.nauvis
    surface.request_to_generate_chunks({
        x = extent_x / 2,
        y = extent_y / 2,
    }, radius)
    surface.force_generate_chunk_requests()

    local area = {{-8, -8}, {extent_x + 8, extent_y + 8}}
    for _, obstacle in ipairs(surface.find_entities_filtered{
        area = area, type = {"tree", "simple-entity", "cliff"},
    }) do
        obstacle.destroy()
    end

    local tiles = {}
    for x = -8, extent_x + 8 do
        for y = -8, extent_y + 8 do
            tiles[#tiles + 1] = {name = "grass-1", position = {x, y}}
        end
    end
    surface.set_tiles(tiles, true)

    for i = 1, FREEZER_COUNT do
        local x = ((i - 1) % grid_width) * SPACING
        local y = math.floor((i - 1) / grid_width) * SPACING
        local entity = assert(surface.create_entity{
            name = FREEZER,
            position = {x, y},
            force = game.forces.player,
            raise_built = true,
        }, "Failed to place freezer " .. i)
        local proxy = assert(surface.find_entity("cold-chain-power-proxy", entity.position),
            "Freezer power proxy was not created")
        proxy.energy = proxy.electric_buffer_size
    end

    assert(count_keys(storage.warehouse_index) == FREEZER_COUNT,
        "Indexed freezer count does not match the requested workload")

    local cold_states = {}
    for _, key in pairs(storage.warehouse_index) do
        local entry = assert(scheduler.entry_for(key), "Freezer scheduler entry missing")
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
    for _, result in ipairs(results) do
        local filename = ("benchmark-thermal-sampling-%d-%dx.txt")
            :format(result.freezers, result.speed)
        -- Keep the profiler as a LocalisedString parameter so Factorio renders
        -- its duration. One small file per case stays below the 20-parameter
        -- LocalisedString limit.
        helpers.write_file(filename, {
            "",
            ("THERMAL-SAMPLE freezers=%d speed=%dx ticks=%d\nPower pass total (%d ticks): ")
                :format(result.freezers, result.speed, result.ticks, result.ticks),
            result.profiler,
            "\n",
        })
    end
end

script.on_nth_tick(1, function()
    if not started then
        setup()
    elseif finished and not report_written then
        assert(#results == #speeds, "Thermal sampling benchmark ended early")
        assert(#storage.queue == queue_size and storage.total_work == total_work,
            "Inventory queue changed during isolated thermal sampling")
        write_report()
        report_written = true
        script.finish_test(true)
    end
end)
