local config = require("script.config")
local executor = require("script.executor")
local scheduler = require("script.scheduler")
local fixtures = require("tests.support.preservation-fixtures")
local add_spoilable = fixtures.add_spoilable
local create_entity = fixtures.create_entity
local create_warehouse = fixtures.create_warehouse
local fill_inventory = fixtures.fill_inventory
local WAREHOUSE_POWER_CAPACITY = fixtures.WAREHOUSE_POWER_CAPACITY

local function with_scheduler(run)
    local saved = {}
    local keys = {"queue", "index", "heap_due", "heap_key", "total_work", "demand",
        "credit", "probes", "probe_index", "probe_acc", "probe_cursor", "warehouse_index"}
    for _, key in ipairs(keys) do saved[key] = storage[key] end
    local speed, reaction, stagger = game.speed, config.reaction_window, config.STAGGER_MAX
    scheduler.reset_state()
    local ok, err = pcall(run)
    game.speed, config.reaction_window, config.STAGGER_MAX = speed, reaction, stagger
    for _, key in ipairs(keys) do storage[key] = saved[key] end
    assert(ok, err)
end

-- The represented slot work is charged by the real scheduler. Drive consecutive
-- logical ticks synchronously to make due order and accounting observable.
local function tick_and_measure(tick, visit)
    local grant = math.min(storage.credit + storage.demand, storage.demand)
    local spent = 0
    scheduler.tick(tick, function(entry, now)
        assert(entry.due <= now, "An entry was processed before it was due")
        local cost = visit(entry, now)
        spent = spent + cost
        return cost
    end)
    assert(spent <= math.max(grant, 0) + config.MAX_ENTRY_SLOTS + 1e-6,
        "Inventory work exceeded credit plus one bounded visit")
    assert(math.abs(storage.credit - (grant - spent)) < 1e-6,
        "The scheduler did not carry the measured slot cost")
    return spent
end

return function()
    for _, speed in ipairs({1, 2, 4, 8}) do
        test("Arrival and refresh timing at " .. speed .. "x", function()
            after_ticks(1, function()
                with_scheduler(function()
                    game.speed = speed
                    local start = game.tick
                    local budget = config.SLOT_BUDGET / speed
                    local existing = {key = 1, work = 1}
                    scheduler.queue_add(existing)
                    assert(existing.due - start == config.PERIOD_MIN,
                        "An isolated small arrival lost its prompt first visit")
                    local small_period = scheduler.global_period()
                    assert(small_period == config.PERIOD_MIN)
                    -- Model an entry already due while new construction joins
                    -- the queue. Its deadline stays ahead of first arrivals.
                    scheduler.schedule_at(existing, start - config.PERIOD_MIN, config.PERIOD_MIN)

                    local arrivals = {}
                    local sizes = {1, 24, config.MAX_ENTRY_SLOTS}
                    local bins = {}
                    for i = 1, 240 do
                        local entry = {key = i + 1, work = sizes[(i - 1) % #sizes + 1]}
                        arrivals[#arrivals + 1] = entry
                        scheduler.queue_add(entry)
                        local delay = entry.due - start - config.PERIOD_MIN
                        bins[delay] = (bins[delay] or 0) + entry.work
                        assert(delay >= 0 and delay <= config.STAGGER_MAX)
                    end
                    local first_horizon = arrivals[#arrivals].due - start
                    assert(first_horizon < config.PERIOD_MIN + config.STAGGER_MAX, "Test unexpectedly reached the stagger cap")
                    local bulk_period = scheduler.global_period()
                    assert(bulk_period > small_period and bulk_period <= config.PERIOD_MAX)

                    local seen, revisited = {}, {}
                    local first, max_late, max_gap, max_spent = 0, 0, 0, 0
                    local start_deadline = start + config.SAFETY + config.PERIOD_MIN + 5
                    existing.deadline = start_deadline
                    local horizon = math.ceil(arrivals[#arrivals].due + 3 * bulk_period)
                    for tick = start, horizon do
                        local spent = tick_and_measure(tick, function(entry, now)
                            local previous = seen[entry.key]
                            if previous then
                                revisited[entry.key] = true
                                max_gap = math.max(max_gap, now - previous)
                            elseif entry ~= existing then
                                first = first + 1
                            end
                            seen[entry.key] = now
                            max_late = math.max(max_late, now - math.ceil(entry.due))
                            scheduler.schedule(entry, now)
                            if entry == existing then
                                if not previous then
                                    assert(now == start, "New arrivals starved an already due entry")
                                    assert(entry.due == start_deadline - config.SAFETY,
                                        "The known deadline did not shorten the refresh interval")
                                elseif previous == start then
                                    assert(now < start_deadline, "The established entry missed its spoil deadline")
                                    entry.deadline = nil
                                end
                            end
                            return entry.work
                        end)
                        max_spent = math.max(max_spent, spent)
                    end
                    assert(first == #arrivals, "A bulk arrival never got its first visit")
                    for _, entry in ipairs(arrivals) do
                        assert(revisited[entry.key], "An arrival never got a recurring visit")
                    end
                    local peak = 0
                    for _, work in pairs(bins) do peak = math.max(peak, work) end
                    log(("Scheduler %dx: first due work=%d, first-work horizon=%d, peak visit work=%d, late=%d, gap=%d")
                        :format(speed, peak, first_horizon, max_spent, max_late, max_gap))
                    local arrival_window = math.max(config.PERIOD_MIN, first_horizon - config.PERIOD_MIN)
                    assert(max_late <= arrival_window and max_gap <= math.ceil(bulk_period) + arrival_window,
                        "The mixed workload exceeded its measured refresh-latency allowance")
                    local burst_limit = 2 * budget + config.MAX_ENTRY_SLOTS
                    assert(peak <= burst_limit and max_spent <= burst_limit,
                        "This unclamped burst exceeded twice the speed-adjusted budget plus one entry")
                end)
            end)
        end)
    end

    test("Clamped arrivals retain the discovery window", function()
        after_ticks(1, function()
            with_scheduler(function()
                game.speed = 8
                config.STAGGER_MAX = config.PERIOD_MIN
                local arrivals = {}
                for i = 1, 100 do
                    local entry = {key = i, work = config.MAX_ENTRY_SLOTS}
                    scheduler.queue_add(entry)
                    arrivals[i] = entry
                end
                local last_due = game.tick + config.PERIOD_MIN + config.STAGGER_MAX
                assert(arrivals[1].due < last_due and arrivals[#arrivals].due == last_due,
                    "A large burst was no longer staggered up to the discovery cap")
                for _, entry in ipairs(arrivals) do
                    assert(entry.due <= last_due, "An arrival was scheduled beyond the discovery cap")
                end
                local first = {}
                for tick = game.tick, last_due + config.PERIOD_MAX do
                    tick_and_measure(tick, function(entry, now)
                        first[entry.key] = first[entry.key] or now
                        scheduler.schedule(entry, now)
                        return entry.work
                    end)
                end
                for _, entry in ipairs(arrivals) do
                    assert(first[entry.key], "A capped arrival never received a first visit")
                end
            end)
        end)
    end)

    test("Active speed transitions process real arrivals and existing inventories", function()
        local previous_speed = game.speed
        local speeds = {1, 2, 4, 8}
        local established = create_entity("refrigerater")
        local established_entry = scheduler.entry_for(established.unit_number)
        local original_tick = established_entry.last
        add_spoilable(established.get_inventory(defines.inventory.chest))
        local function run_phase(index)
            local last = established_entry.last
            local speed = speeds[index]
            game.speed = speed
            local start = game.tick
            local arrivals = {}
            for _, name in ipairs({"refrigerater", "preservation-warehouse"}) do
                local entity
                if name == "preservation-warehouse" then
                    local proxy
                    entity, proxy = create_warehouse()
                    proxy.energy = WAREHOUSE_POWER_CAPACITY
                else
                    entity = create_entity(name)
                end
                fill_inventory(entity.get_inventory(defines.inventory.chest))
                for _, key in ipairs(scheduler.chunk_keys(entity.unit_number)) do
                    arrivals[#arrivals + 1] = scheduler.entry_for(key)
                end
            end
            after_ticks(2 * config.PERIOD_MIN, function()
                game.speed = previous_speed
                assert(established_entry.last > last and established_entry.slot_state_ready,
                    "An existing real inventory stopped refreshing during arrivals")
                for _, entry in ipairs(arrivals) do
                    assert(entry.last > start and entry.slot_state_ready,
                        "A real arrival was not observed at the active game speed")
                end
                if speeds[index + 1] then run_phase(index + 1) end
            end)
        end
        after_ticks(2 * config.PERIOD_MIN, function()
            assert(established_entry.last > original_tick and established_entry.slot_state_ready,
                "The individually constructed inventory did not establish a baseline")
            run_phase(1)
        end)
    end)

    test("Active speed transitions retain due work and adapt subsequent visits", function()
        after_ticks(1, function()
            with_scheduler(function()
                game.speed = 1
                local tick = game.tick
                for i = 1, 180 do
                    scheduler.queue_add {key = i, work = i % 2 == 0 and 24 or config.MAX_ENTRY_SLOTS}
                end
                local previous_period
                for _, speed in ipairs({1, 2, 4, 8, 1}) do
                    local first = storage.queue[1]
                    local previous_due, credit = first.due, storage.credit
                    game.speed = speed
                    assert(first.due == previous_due and storage.credit == credit,
                        "A speed change discarded pending work or carried credit")
                    local period = scheduler.global_period()
                    if previous_period then
                        if speed == 1 then
                            assert(period < previous_period, "Returning to normal speed did not shorten the period")
                        else
                            assert(period > previous_period, "Speeding up did not stretch the period")
                        end
                    end
                    local visited = {}
                    local max_late, visits = 0, 0
                    for now = tick, tick + 3 * config.PERIOD_MAX do
                        tick_and_measure(now, function(entry, when)
                            max_late = math.max(max_late, when - math.ceil(entry.due))
                            if not visited[entry.key] then visits = visits + 1 end
                            visited[entry.key] = true
                            scheduler.schedule(entry, when)
                            assert(math.abs(entry.due - when - period) < 1e-6,
                                "An active entry kept its old-speed period after a visit")
                            return entry.work
                        end)
                    end
                    assert(visits == #storage.queue, "The speed transition starved an active entry")
                    assert(max_late <= config.PERIOD_MAX, "A speed change stalled an entry for over one maximum period")
                    assert(math.abs(storage.demand - storage.total_work / period) < 1e-6,
                        "Per-entry demand did not converge to the new period")
                    log(("Scheduler transition to %dx: period=%.2f, late=%d, entries=%d")
                        :format(speed, period, max_late, visits))
                    tick = tick + 3 * config.PERIOD_MAX + 1
                    previous_period = period
                end
            end)
        end)
    end)

    test("Live probe pacing follows the budget through speed transitions", function()
        local chest = create_entity("steel-chest")
        local inventory = chest.get_inventory(defines.inventory.chest)
        assert(inventory.insert {name = "iron-plate", count = 3} == 3)
        with_scheduler(function()
            config.reaction_window = config.PERIOD_MIN
            -- Independent ring records share one live inventory. This tests the
            -- native probe read without generating hundreds of identical chests.
            local count = 157
            for i = 1, count do
                executor.probe_add {uid = -i, entity = chest, inventory = defines.inventory.chest}
            end
            local cursor, accumulated = 1, 0
            local tick = game.tick
            for _, speed in ipairs({1, 2, 4, 8, 1}) do
                game.speed = speed
                local window = scheduler.probe_window()
                local per_tick = count / window
                local limit = config.SLOT_BUDGET / speed / 4
                assert(per_tick <= limit)
                local total, coverage = 0, {}
                -- Include a partial extra window so fractional credit survives
                -- into the next speed. A complete window must cover the ring.
                local horizon = window + 3
                for _ = 1, horizon do
                    for _, probe in ipairs(storage.probes) do probe.baseline = nil end
                    accumulated = accumulated + per_tick
                    local visits, expected = 0, {}
                    while accumulated >= 1 do
                        accumulated = accumulated - 1
                        if cursor > count then cursor = 1 end
                        expected[cursor] = true
                        cursor = cursor + 1
                        visits = visits + 1
                    end
                    executor.run_probes(tick)
                    tick = tick + 1
                    local observed = 0
                    for i, probe in ipairs(storage.probes) do
                        assert((probe.baseline ~= nil) == (expected[i] == true),
                            "A probe was read out of ring order")
                        if probe.baseline ~= nil then
                            assert(probe.baseline == 3, "The probe did not read the live inventory")
                            coverage[i] = true
                            observed = observed + 1
                        end
                    end
                    assert(observed == visits and storage.probe_cursor == cursor,
                        "The probe ring did not spend its fractional visit allowance in order")
                    assert(math.abs(storage.probe_acc - accumulated) < 1e-9,
                        "Probe credit was lost across a speed transition")
                    total = total + observed
                end
                for i = 1, count do assert(coverage[i], "A probe was skipped for a full window") end
                assert(total <= limit * horizon + 1, "Actual probe reads exceeded their allocation")
                log(("Scheduler probes at %dx: visits=%d in %d ticks, window=%d")
                    :format(speed, total, horizon, window))
            end
            -- The inventory cache is module-local and is not reset with storage.
            for i = 1, count do executor.forget(-i) end
        end)
    end)
end
