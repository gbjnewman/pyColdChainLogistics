-- Native, test-only scheduler instrumentation. Injected into a temporary
-- candidate by the official AAI compatibility workflow; not shipped.
local scheduler = require("script.scheduler")
local executor = require("script.executor")
local config = require("script.config")
local case = script.test_arg:sub(5)
local loader, entry, started, baseline
local loaders, meter = {}, nil
local warmup, duration = 360, 1200
local original_process, original_tick = executor.process_entry, scheduler.tick

function executor.process_entry(e, tick)
    local before = e.last
    local cost = original_process(e, tick)
    if meter then
        meter.work = meter.work + cost
        meter.tick_work = meter.tick_work + cost
        if cost > 0 then
            meter.visits = meter.visits + 1
            meter.gap = math.max(meter.gap, tick - before)
        end
    end
    return cost
end

function scheduler.tick(tick, process)
    if not meter then return original_tick(tick, process) end
    local grant = math.min(storage.credit + storage.demand, storage.demand)
    meter.tick_work = 0
    meter.timer.restart()
    original_tick(tick, process)
    meter.timer.stop()
    assert(meter.tick_work <= math.max(grant, 0) + config.MAX_ENTRY_SLOTS + 0.000001,
        "Actual loader work exceeded scheduler credit bound")
    meter.max_work = math.max(meter.max_work, meter.tick_work)
    meter.ticks = meter.ticks + 1
end

local function place(name, x, y, kind)
    return assert(game.surfaces.nauvis.create_entity{
        name = name, position = {x, y}, direction = defines.direction.east,
        type = kind, force = "player", raise_built = true,
    }, "Failed to place " .. name)
end

local function ground(width, height)
    local surface = game.surfaces.nauvis
    surface.request_to_generate_chunks({width / 2, height / 2}, math.ceil(math.max(width, height) / 64) + 1)
    surface.force_generate_chunk_requests()
    for _, entity in ipairs(surface.find_entities_filtered{
        area = {{0, 0}, {width, height}}, type = {"tree", "simple-entity", "cliff"},
    }) do entity.destroy() end
    local tiles = {}
    for x = 0, width - 1 do
        for y = 0, height - 1 do tiles[#tiles + 1] = {name = "landfill", position = {x, y}} end
    end
    surface.set_tiles(tiles, true)
end

local function replace(percent, position)
    local line = loader.get_transport_line(1)
    line.clear()
    line.force_insert_at(position or 0, {name = "yumako", count = 4, spoil_percent = percent}, 4)
    assert(#line == 1 and line[1].count == 4, "Expected native stacked belt item")
    return line[1].spoil_tick, line.get_item_position(1)
end

local function visit(tick)
    executor.process_entry(entry, tick)
    scheduler.schedule_at(entry, tick, 1000)
    local line = loader.get_transport_line(1)
    assert(#line == 1 and line[1].count == 4, "Preservation altered native stack")
    return line[1].spoil_tick, line.get_item_position(1)
end

local function signatures(tick, elapsed)
    if elapsed == 0 then
        ground(8, 8)
        for tier = 1, 2 do
            game.forces.player.technologies["cold-chain-refrigeration-mk" .. tier].researched = true
        end
        loader = place("aai-cold-chain-mk2-loader", 3.5, 3.5, "output")
        entry = assert(scheduler.entry_for(loader.unit_number))
        scheduler.schedule_at(entry, tick, 1000)
        baseline = replace(0.25)
    elseif elapsed == 1 then
        local deadline, pos = visit(tick)
        assert(deadline == baseline)
        baseline = {deadline = deadline, position = pos}
    elseif elapsed == 21 then
        local deadline, pos = replace(0.5, baseline.position)
        assert(pos == baseline.position and deadline ~= baseline.deadline, "Replacement must differ only in freshness: "..pos.." vs "..baseline.position.." deadline "..deadline.." vs "..baseline.deadline)
        assert(visit(tick) == deadline, "Count-neutral replacement received retrospective recovery")
        baseline.deadline = deadline
    elseif elapsed == 41 then
        local deadline, pos = visit(tick)
        assert(deadline == baseline.deadline + 18, "Unchanged Mk2 stacked item did not recover 18 ticks")
        baseline = {deadline = deadline, position = pos}
    elseif elapsed == 61 then
        -- Reposition an otherwise identical stack. The line's native
        -- coordinate is part of the signature, not just its item count.
        replace(0.5, 0.25)
        local line = loader.get_transport_line(1)
        line[1].spoil_tick = baseline.deadline
        assert(line.get_item_position(1) ~= baseline.position)
        assert(visit(tick) == baseline.deadline, "Moved stack received retrospective recovery")
    elseif elapsed == 81 then
        local deadline, pos = visit(tick)
        baseline = {deadline = deadline, position = pos}
    elseif elapsed == 101 then
        -- Rotate with an otherwise exact signature. Orientation must
        -- invalidate the elapsed-time baseline, even at identical counts.
        local before = loader.direction
        assert(loader.rotate(), "Native loader rotation failed")
        assert(loader.direction ~= before, "Native loader direction unchanged")
        replace(0.5, baseline.position)
        loader.get_transport_line(1)[1].spoil_tick = baseline.deadline
        assert(visit(tick) == baseline.deadline, "Rotated stack received retrospective recovery")
    elseif elapsed == 121 then
        assert(visit(tick) == baseline.deadline + 18, "Rotated loader failed to resume recovery")
        log("AAI-VALIDATION PASS: native four-item stack, count-neutral replacement, movement, rotation, and resumed recovery")
        script.finish_test(true)
    end
end

local function setup_benchmark()
    local count = assert(tonumber(case:match("(%d+)$")))
    local refrigerated = case:match("^refrigerated") ~= nil
    if refrigerated then
        for tier = 1, 3 do
            game.forces.player.technologies["cold-chain-refrigeration-mk" .. tier].researched = true
        end
    end
    local cols = 32
    ground(cols * 5 + 2, math.ceil(count / cols) * 4 + 2)
    for i = 0, count - 1 do
        local x, y = 1.5 + (i % cols) * 5, 1.5 + math.floor(i / cols) * 4
        local chest = place("steel-chest", x, y)
        -- Half backed up, half empty: both are common in an idle factory.
        if i % 2 == 0 then assert(chest.insert{name = "yumako", count = 100, spoil_percent = 0.25} == 100) end
        local name = refrigerated and ("aai-cold-chain-mk" .. (i % 3 + 1) .. "-loader") or "aai-loader"
        loaders[#loaders + 1] = place(name, x + 1, y, "output")
        place("transport-belt", x + 2, y)
    end
end

local function expected_work()
    local work, entries, occupied = 0, 0, 0
    for _, entity in ipairs(loaders) do
        local e = scheduler.entry_for(entity.unit_number)
        local slots = 0
        for lane = 1, entity.get_max_transport_line_index() do
            slots = slots + 1 + #entity.get_transport_line(lane)
            occupied = occupied + #entity.get_transport_line(lane)
        end
        if case:match("^refrigerated") then
            assert(e and e.work == slots, "Loader work does not match native lane occupancy")
            work, entries = work + slots, entries + 1
        else
            assert(not e, "Ordinary loader entered refrigeration queue")
        end
    end
    assert(occupied > 0, "Benchmark did not populate belt lanes")
    assert(#storage.queue == entries and storage.total_work == work, "Unexpected aggregate work")
    return work, entries, occupied
end

script.on_nth_tick(1, function()
    local tick = game.tick
    if not started then
        started = tick
        if case == "signatures" then signatures(tick, 0) else setup_benchmark() end
        return
    end
    local elapsed = tick - started
    if case == "signatures" then signatures(tick, elapsed); return end
    if elapsed == warmup then
        expected_work()
        meter = {timer = helpers.create_profiler(true), work = 0, max_work = 0,
            visits = 0, gap = 0, ticks = 0}
    elseif elapsed == warmup + duration then
        local work, entries, occupied = expected_work()
        assert(meter.ticks == duration, "Incorrect profiling window")
        if entries > 0 then
            assert(meter.visits > entries and meter.gap <= config.PERIOD_MAX + 60, "Loader refresh starved")
        else
            assert(meter.visits == 0 and meter.work == 0, "Ordinary loader incurred preservation work")
        end
        local line = ("AAI-VALIDATION PASS: %s | loaders=%d | occupied=%d | queue=%d | slots=%d | work_per_tick=%.3f | max_work=%d | max_gap=%d | visits=%d"):format(
            case, #loaders, occupied, entries, work, meter.work / meter.ticks, meter.max_work, meter.gap, meter.visits)
        log(line)
        helpers.write_file("aai-" .. case .. ".txt", {"", line, "\nScheduler total (1200 ticks): ", meter.timer, "\n"})
        script.finish_test(true)
    end
end)
