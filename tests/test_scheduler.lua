-- Exercise the production scheduler, thermal owner and preservation pass.
-- Supply joules and stack values explicitly between visits.
defines = {
    inventory = {chest = 1, crafter_input = 2, crafter_output = 3},
    entity_status_diode = {red = 1, yellow = 2, green = 3},
    electric_interface_mode = {secondary_input = 5}
}
storage = {}
game = {tick = 0, surfaces = {}}
script = {active_mods = {}, register_on_object_destroyed = function() return 1 end}
log = function() end

local normal, rare = {name = "normal"}, {name = "rare"}
local duration_reads, research_reads, scans = 0, 0, 0
local cargo = {
    name = "cargo", stack_size = 100,
    get_spoil_ticks = function(quality)
        duration_reads = duration_reads + 1
        return quality == rare and 1200 or 600
    end
}
local discovery_item = {name = "short-lived", stack_size = 100, spoil_ticks = 61}
local shed = "cc-refrigerated-shed"
prototypes = {
    entity = {[shed] = {type = "container", get_inventory_size = function() return 1 end}},
    item = {cargo = cargo, [discovery_item.name] = discovery_item},
    quality = {normal = normal, rare = rare}
}

local stack = {valid_for_read = true, name = cargo.name, quality = rare, count = 1, spoil_tick = 600}
local inventory = {valid = true, stack}
local technology
local entity = {
    valid = true, name = shed, quality = normal, unit_number = 1, position = {x = 0, y = 0},
    force = {technologies = setmetatable({}, {__index = function(_, name)
        assert(name == "cc-thermal-efficiency-1")
        research_reads = research_reads + 1
        return technology
    end})},
    surface = {create_entity = function(args)
        return {valid = true, position = args.position, force = args.force}
    end},
    get_inventory = function(index)
        assert(index == defines.inventory.chest)
        scans = scans + 1
        return inventory
    end
}

local Runtime = require("runtime.thermal")
local Scheduler = require("runtime.scheduler")
Runtime.init()
assert(duration_reads == 2)
local state = Runtime.on_entity_built(entity, game.tick)
local interface = state.interface
local function check_status(mode, color, temperature)
    local status = assert(entity.custom_status)
    assert(status.diode == defines.entity_status_diode[color] and status.label[1] == "cc-status." .. mode)
    assert(status.label[2] == string.format("%.1f", temperature))
end
check_status("pending", "yellow", 28)
assert(interface.electric_interface_mode == defines.electric_interface_mode.secondary_input)
local function close(actual, expected)
    assert(math.abs(actual - expected) < 1e-8, string.format("expected %.12g, got %.12g", expected, actual))
end

local function supply_until(tick)
    interface.energy = interface.energy + (tick - game.tick) * interface.input_flow_limit
    assert(interface.energy <= interface.electric_buffer_size)
    game.tick = tick
end

local function rebuild(tick, duration, expected_due)
    supply_until(tick)
    local last, level, temperature = state.last_accounted_tick, state.research_level, state.temperature
    local scan, pending = state.last_scan_tick, state.pending_preservation
    local energy, buffer = interface.energy, interface.electric_buffer_size
    local before, expiry, fraction = scans, stack.spoil_tick, state.preservation_remainder
    discovery_item.spoil_ticks = duration
    duration_reads = 0
    Runtime.init()
    assert(duration_reads == 2, "Expected one prototype read per cargo quality during rebuild")
    assert(state.next_due_tick == expected_due and #storage.facility_scheduler.heap == 1)
    assert(state.last_accounted_tick == last and state.research_level == level and state.temperature == temperature)
    assert(state.last_scan_tick == scan and state.pending_preservation == pending)
    assert(state.interface == interface and interface.energy == energy and interface.electric_buffer_size == buffer)
    assert(scans == before and stack.spoil_tick == expiry and state.preservation_remainder == fraction)
end

local function visit(tick, expected_due, expected_watts)
    supply_until(tick)
    duration_reads, research_reads, scans = 0, 0, 0
    Runtime.on_tick{tick = tick}
    assert(scans == 1 and research_reads == 1 and duration_reads == 0)
    assert(state.last_accounted_tick == tick and state.last_scan_tick == tick and state.next_due_tick == expected_due)
    assert(interface.energy == 0 and not state.collection_overdue)
    close(interface.input_flow_limit, expected_watts / 60)
    close(interface.electric_buffer_size, expected_watts / 60 * (expected_due - tick + 1))
    -- Full cooling stays within the linear 28 to 5 degree segment throughout
    -- this test. Its average prevented ageing rate is half the endpoint rate.
    local cooled = tick / 120
    close(state.temperature, 28 - cooled)
    -- The first tick establishes residence and carries only a fraction.
    local saved = 0.8 * tick * tick / (2 * 120 * 23)
    assert(stack.spoil_tick == 600 + math.floor(saved))
    assert(state.earliest_spoil_tick == stack.spoil_tick)
    close(state.preservation_remainder, saved - math.floor(saved))
end

-- Keep the one-tick placement deadline and the existing two-tick buffer.
rebuild(0, 61, 1)
assert(state.window_ticks == 2)
visit(1, 61, 200000)
check_status("cooling", "green", state.temperature)

-- Lengthening discovery cannot delay this visit. An early visit starts
-- the new window from the actual visit tick, using the new research level.
technology = {level = 2, researched = false}
rebuild(30, 121, 61)
visit(57, 177, 178000)

-- Shortening discovery advances the visit, including when already overdue.
rebuild(70, 31, 87)
visit(87, 117, 178000)
rebuild(110, 11, 97)
visit(111, 121, 178000)

-- The sole remaining timer is now excluded. Keep the saved collection
-- window and settle the joules using only the power allowance.
cargo.subgroup = "py-nuclear"
rebuild(111, 0, 121)
assert(not storage.facility_scheduler.minimum_spoil_ticks)
local before, expiry = state.temperature, stack.spoil_tick
scans = 0
supply_until(121)
local used, remaining, power = Scheduler.run(121, Runtime.visit, Runtime.after_visit)
assert(used == 0 and remaining == 4 and power == 1 and scans == 0)
assert(state.temperature < before and interface.energy == 0)
assert(not state.earliest_spoil_tick and not state.slot_observations and stack.spoil_tick == expiry)
assert(not state.preservation_remainder and not state.pending_preservation)
assert(state.next_due_tick == 2808 and state.pending_ordinary_tick == 121 + state.thermal_interval_ticks)
print("Scheduler rebuild, cached preservation and thermal-only tests passed.")

-- Level 1 reaches 4.6°C after 2,808 full-power ticks. Preserve the prediction
-- and collected energy during a rebuild, then miss the target by one tick.
rebuild(2700, 0, 2808)
supply_until(2807)
Runtime.on_tick{tick = game.tick}
assert(state.last_accounted_tick == 121 and interface.energy > 0)
supply_until(2808)
interface.energy = interface.energy - 0.75 * interface.input_flow_limit
Runtime.on_tick{tick = game.tick}
close(state.temperature, 4.6 + 1 / 120)
check_status("limited-cooling", "yellow", state.temperature)
close(interface.input_flow_limit, 178000 / 60)
local pending = 121 + state.thermal_interval_ticks
assert(state.next_due_tick == pending and not state.pending_ordinary_tick)
rebuild(2808, 0, pending)
check_status("limited-cooling", "yellow", state.temperature)
Runtime.on_tick{tick = 2809}
assert(state.last_accounted_tick == 2808)

-- A holding grid permits one prediction per ordinary interval. Even a tiny
-- accumulated energy error must not turn that into repeated cooling checks.
local function deliver(tick, fraction)
    interface.energy = (tick - game.tick) * interface.input_flow_limit * fraction
    game.tick = tick
    Runtime.on_tick{tick = tick}
end
deliver(pending, 0.25 - 1e-13)
check_status("holding", "yellow", state.temperature)
assert(state.next_due_tick == pending + 1)
deliver(pending + 1, 0.25)
assert(state.next_due_tick == pending + state.thermal_interval_ticks)
deliver(state.next_due_tick, 1)
close(state.temperature, 4.6)
check_status("maintenance", "green", 4.6)
local stable = entity.custom_status
for i = 1, 4 do
    deliver(state.next_due_tick, 1 - 1e-13)
    close(interface.input_flow_limit, 44500 / 60)
    assert(state.temperature == 4.6 and not state.pending_ordinary_tick)
    assert(entity.custom_status == stable, "Unchanged maintenance status rewritten")
end
deliver(state.next_due_tick, 0.5)
check_status("warming", "yellow", state.temperature)
deliver(state.next_due_tick, 0)
check_status("no-power", "red", state.temperature)
print("Cooling deadline, rebuild, weak grid and steady maintenance tests passed.")

-- Start 12 full-power ticks above target. The first scan observes the stack,
-- then the predicted transition must leave its expiry and fraction alone.
for _, stalled in ipairs({false, true}) do
    storage, game.tick, technology = {}, 0, nil
    cargo.subgroup, stack.spoil_tick, scans = nil, 600, 0
    discovery_item.spoil_ticks = 61
    Runtime.init()
    local building = Runtime.on_entity_built(entity, 0)
    building.temperature = 5.1
    local function settle(tick, fraction)
        local source = building.interface
        source.energy = (tick - building.last_accounted_tick) * source.input_flow_limit * fraction
        game.tick = tick
        return Scheduler.run(tick, Runtime.visit, Runtime.after_visit)
    end
    settle(1, 1)
    assert(building.next_due_tick == 12 and building.pending_ordinary_tick == 61)
    local observations, carry = building.slot_observations, building.preservation_remainder
    local slots, left, checks = settle(12, stalled and 0.25 or 1)
    check_status(stalled and "holding" or "maintenance", stalled and "yellow" or "green", building.temperature)
    assert(slots == 0 and left == 4 and checks == 1 and scans == 1)
    assert(building.last_scan_tick == 1 and building.last_accounted_tick == 12)
    assert(building.next_due_tick == 61 and not building.pending_ordinary_tick)
    assert(building.slot_observations == observations and building.preservation_remainder == carry)
    assert(stack.spoil_tick == 600 and building.earliest_spoil_tick == 600)
    close(building.interface.input_flow_limit, (stalled and 200000 or 50000) / 60)
    local pending_credit = building.pending_preservation
    close(pending_credit, 0.8 * 11 * (1 - (11 / 120) / (stalled and 23 or 46)))
    game.tick = 13
    Runtime.on_tick{tick = game.tick}
    assert(building.last_accounted_tick == 12 and scans == 1)

    -- Rebuild discovery from the last scan, preserving unspent credit.
    discovery_item.spoil_ticks = 51
    Runtime.init()
    assert(building.next_due_tick == 51 and building.pending_preservation == pending_credit)
    for i, tick in ipairs({51, 101}) do
        slots, left, checks = settle(tick, 1)
        assert(slots == 1 and left == 3 and checks == 0 and scans == i + 1)
        assert(building.last_scan_tick == tick and not building.pending_preservation)
        -- Area above 5°C is a 12-tick triangle plus the optional 11-tick hold.
        local area = 12 * 0.1 / 2 + (stalled and 11 * 11 / 120 or 0)
        local expected = 0.8 * (tick - area / 23)
        assert(stack.spoil_tick == 600 + math.floor(expected))
        close(building.preservation_remainder, expected - math.floor(expected))
    end
end
print("Power-only checks and single settlement across rebuild passed.")

-- A full two-tick buffer collected over three elapsed ticks.
storage, game.tick, technology = {}, 0, nil
cargo.subgroup, stack.spoil_tick, scans = nil, 600, 0
discovery_item.spoil_ticks = 61
Runtime.init()
local delayed = Runtime.on_entity_built(entity, 0)
delayed.interface.energy = delayed.interface.electric_buffer_size
game.tick = 3
Runtime.on_tick{tick = game.tick}
local cooled = 1 / 72 -- (2/3 supplied - 1/4 holding) * 2/3 degrees/sec * 3/60 sec
close(delayed.temperature, 28 - cooled)
local first_credit = 0.8 * cooled * 3 / (2 * 23)
assert(stack.spoil_tick == 600)
close(delayed.preservation_remainder, first_credit)
assert(delayed.collection_overdue and delayed.last_accounted_tick == 3)
assert(delayed.interface.energy == 0 and scans == 1)
-- A second late visit can now credit the entire observed interval.
local elapsed = delayed.window_ticks + 1
game.tick = game.tick + elapsed
delayed.interface.energy = delayed.interface.electric_buffer_size
Runtime.on_tick{tick = game.tick}
local end_cooled = 28 - delayed.temperature
assert(delayed.collection_overdue and delayed.last_accounted_tick == game.tick and scans == 2)
local saved = first_credit + 0.8 * (cooled + end_cooled) * elapsed / (2 * 23)
assert(stack.spoil_tick == 600 + math.floor(saved))
close(delayed.preservation_remainder, saved - math.floor(saved))
print("Saturated buffer and full elapsed freshness tests passed.")

-- Hold the expiry constant to isolate changes to identity and capacity.
do
    local Preservation = require("runtime.preservation")
    local timers = {cargo = {normal = 600, rare = 1200}, other = {normal = 600}}
    local candidate = {valid_for_read = true, name = "cargo", quality = rare,
        count = 1, spoil_tick = 600}
    local slots = {valid = true, candidate}
    local expiry, observations
    local function observe(tick, expected)
        expiry, observations = Preservation.apply(slots, 10, tick, timers, observations)
        assert(expiry == expected and candidate.spoil_tick == 600)
        assert((observations ~= nil) == (expected ~= nil))
    end
    observe(10, 600)
    candidate.quality = normal
    observe(20, 600)
    candidate.name = "other"
    observe(30, 600)
    slots[2] = {valid_for_read = false}
    observe(40, 600)
    candidate.name = "excluded"
    observe(50, nil)
    candidate.name = "other"
    observe(60, 600)
    candidate.valid_for_read = false
    observe(70, nil)
    candidate.valid_for_read = true
    observe(80, 600)
    observe(600, nil)
end
print("Changed identity, inventory resize and stale slot cleanup tests passed.")

-- Credit is shared across slots, capped per quality and never saved as whole
-- ticks for a later arrival. Use exact binary fractions to check the carry.
do
    local Preservation = require("runtime.preservation")
    local timers = {cargo = {normal = 600, rare = 1200}}
    local slots = {valid = true}
    for i, quality in ipairs({normal, rare, rare}) do
        slots[i] = {valid_for_read = true, name = "cargo", quality = quality, count = 1, spoil_tick = 600}
    end
    local observations, remainder
    local function scan(tick, credit, expected, fraction)
        local deadline
        deadline, observations, remainder = Preservation.apply(slots, credit, tick, timers, observations, remainder)
        assert(deadline == expected and remainder == fraction)
    end
    scan(100, 90.75, 600, 0.75) -- first sight
    scan(101, 0.25, 601, 0)
    assert(slots[1].spoil_tick == 601 and slots[2].spoil_tick == 601 and slots[3].spoil_tick == 601)
    -- Simulate an overlarge request to exercise the two different fresh caps.
    scan(102, 800.5, 702, 0.5)
    assert(slots[1].spoil_tick == 702 and slots[2].spoil_tick == 1302 and slots[3].spoil_tick == 1302)
    scan(103, 0.25, 702, 0.75)
    for _, slot in ipairs(slots) do slot.valid_for_read = false end
    scan(200, 75.5, nil, 0.25)
    assert(not observations)
    slots[1].valid_for_read = true
    scan(250, 40.5, 702, 0.75)
    scan(251, 0.25, 703, 0)
    scan(703, 100, nil, 0)
    assert(slots[1].spoil_tick == 703 and not observations)
end
print("Fractional carry, whole-tick caps and expiry tests passed.")

-- A mock engine records the requested write but reports an unchanged expiry.
-- Both the next observation and the scheduler must use the readback.
do
    local Preservation = require("runtime.preservation")
    local timers = {cargo = {normal = 600, rare = 600}, other = {normal = 600}}
    local slots = {valid = true}
    local writes = {}
    local native = {
        __index = function(slot, key)
            if key == "spoil_tick" then return slot.expiry end
        end,
        __newindex = function(slot, key, value)
            assert(key == "spoil_tick")
            writes[slot] = value
        end
    }
    for i = 1, 5 do
        slots[i] = setmetatable({valid_for_read = true, name = "cargo", quality = normal,
            count = 2, expiry = 600}, native)
    end
    local observations, tick = nil, 0
    local function visit(credited, expected_ranges)
        tick = tick + 10
        writes = {}
        local expiry
        expiry, observations = Preservation.apply(slots, 5, tick, timers, observations)
        assert(expiry == 600)
        for i, slot in ipairs(slots) do
            assert(writes[slot] == (credited[i] and slot.expiry + 5 or nil))
        end
        assert(#observations == expected_ranges * 6, "Unexpected number of slot ranges")
    end
    local all = {true, true, true, true, true}
    visit({}, 1)
    -- Overwriting the first slot must not change the previous run for its neighbours.
    slots[1].count = 3
    visit({false, true, true, true, true}, 2)
    slots[1].count = 2
    visit(all, 1)
    slots[2].valid_for_read, slots[3].name = false, "excluded"
    visit({true, false, false, true, true}, 2)
    slots[2].valid_for_read, slots[3].name = true, "cargo"
    visit({true, false, false, true, true}, 1)
    visit(all, 1)
    slots[2].quality, slots[3].name, slots[4].expiry = rare, "other", 650
    visit({true, false, false, false, true}, 5)
    visit(all, 5)
    slots[2].quality, slots[3].name, slots[4].expiry = normal, "cargo", 600
    visit({true, false, false, false, true}, 1)
    -- In a flat S7 save, omitted slots were empty, even between identical stacks.
    observations = {capacity = 5, 600, "cargo", "normal", 2,
        [17] = 600, [18] = "cargo", [19] = "normal", [20] = 2}
    visit({true, false, false, false, true}, 1)
    visit(all, 1)
end
print("Shared slot observations, gaps and rejoining stacks passed.")

-- Recreate the D4 ordering with equal costs. The first early scan uses one
-- quarter of the budget, shortening the second candidate's lead to three.
local function setup_scheduler()
    storage = {thermal_facilities = {}}
    game.tick = 0
    discovery_item.spoil_ticks = 61
    prototypes.entity[shed].get_inventory_size = function(_, quality)
        return quality == rare and 5 or 2
    end
    -- Opposite maxima across two inventories must not add up to eight.
    prototypes.entity["cc-packer"] = {type = "assembling-machine", get_inventory_size = function(index, quality)
        if index == defines.inventory.crafter_input then return quality == rare and 4 or 1 end
        return quality == rare and 1 or 4
    end}
    Scheduler.init()
    assert(Scheduler.get_slot_budget() == 20)
end

local function register(id, quality, tick)
    local facility = {entity = {valid = true, name = shed, quality = quality}}
    storage.thermal_facilities[id] = facility
    Scheduler.register(id, tick or 0)
    return facility
end

setup_scheduler()
register(2, rare)
register(1, rare)
local trace = {}
for tick = 1, 58 do
    local spent, left = Scheduler.run(tick, function() end, function(id, facility, actual)
        trace[#trace + 1] = string.format("%d:%d->%d", actual, id, facility.next_due_tick)
    end)
    assert(spent + left == 20 and left >= 0)
    if tick > 1 and tick < 57 then assert(spent == 0) end
end
assert(table.concat(trace, ",") == "1:1->61,1:2->61,57:1->117,58:2->118")
print("Idle and early visit trace passed: " .. table.concat(trace, ","))

-- A normal building still fits after the fourth rare one is skipped.
setup_scheduler()
local small = register(1, normal)
for id = 2, 5 do register(id, rare) end
register(6, normal)
used, remaining = Scheduler.run(1, function() end)
assert(used == 19 and remaining == 1)
local skipped = storage.thermal_facilities[5]
assert(skipped.next_due_tick == 1 and storage.facility_scheduler.heap[1] == 5)
assert(storage.thermal_facilities[6].last_accounted_tick == 1)
prototypes.entity[shed].get_inventory_size = function(_, quality)
    return quality == rare and 5 or 3
end
Scheduler.init()
assert(small.scan_cost == 3 and skipped.scan_cost == 5 and Scheduler.get_slot_budget() == 20)
print("Mixed building quality and capacity rebuild tests passed.")

-- A tied cooling deadline is due-only, but a later ordinary candidate can
-- still use spare slots. A shortened discovery deadline supersedes cooling.
setup_scheduler()
local tied = register(1, normal)
local ordinary = register(2, normal)
Scheduler.run(1, function(id)
    if id == 1 then return nil, 60 end
    return 63
end)
assert(tied.pending_ordinary_tick == 61)
Scheduler.run(58, function(id) assert(id == 2) end)
assert(tied.last_accounted_tick == 1 and ordinary.last_accounted_tick == 58)
discovery_item.spoil_ticks = 60
Scheduler.init()
assert(tied.next_due_tick == 60 and not tied.pending_ordinary_tick)

-- A cooling prediction tied with discovery survives a rebuild. Both tasks
-- settle together at the deadline even with spare capacity one tick earlier.
setup_scheduler()
local combined = register(1, normal)
Scheduler.run(1, function() return nil, 40 end)
discovery_item.spoil_ticks = 41
Scheduler.init()
assert(combined.next_due_tick == 41 and combined.pending_ordinary_tick == 41)
Scheduler.run(40, function() error("Tied cooling check ran early") end)
used, remaining, power = Scheduler.run(41, function(_, _, _, timers, scan) assert(timers and scan) end)
assert(used == 2 and remaining == 18 and power == 0 and combined.last_scan_tick == 41)

-- A missed extra check respects the scan's earlier spoil deadline.
-- When a backlog spans both deadlines, account once from the actual visit.
setup_scheduler()
local short = register(1, normal)
local late = register(2, normal)
Scheduler.run(1, function(id) return id == 1 and 32 or nil, 20 end)
used, remaining, power = Scheduler.run(21, function(_, _, _, timers, scan)
    assert(timers and scan == false)
    return nil, 1
end)
assert(used == 0 and remaining == 20 and power == 2)
assert(short.earliest_spoil_tick == 32 and short.last_scan_tick == 1)
assert(short.next_due_tick == 31 and late.next_due_tick == 61)
Scheduler.run(31, function() return nil, 2 end)
assert(short.next_due_tick == 33 and short.pending_ordinary_tick == 91)
local count = 0
used, remaining, power = Scheduler.run(95, function(_, _, _, _, scan)
    assert(scan)
    count = count + 1
    return nil, 10
end)
assert(used == 4 and power == 0 and short.last_scan_tick == 95 and late.last_scan_tick == 95)
assert(count == 2 and short.next_due_tick == 105 and short.pending_ordinary_tick == 155)
print("Tied, shortened and late cooling deadline tests passed.")

-- Spend all scan slots before power work, then reverse the order. After
-- 64 checks a scan in fifth place fits, while sixth place waits one tick.
for _, excess in ipairs({0, 4, 5}) do
    setup_scheduler()
    local limit = storage.facility_scheduler.power_checks_per_tick
    assert(limit == 64)
    local last = limit + excess
    local offset = excess == 0 and 4 or 0
    for tick = 1, math.ceil(last / 10) do
        for id = (tick - 1) * 10 + 1, math.min(tick * 10, last) do
            register(offset + id, normal, tick - 1)
        end
        Scheduler.run(tick, function() return nil, 40 - tick end)
    end
    local first_scan = excess == 0 and 1 or last + 1
    for id = first_scan, first_scan + 3 do register(id, rare, 39) end
    local seen = {}
    local function observe(id, _, _, _, scan)
        assert(not seen[id] and scan == (id >= first_scan and id < first_scan + 4))
        seen[id] = true
    end
    used, remaining, power = Scheduler.run(40, observe)
    assert(power == limit and used == (excess == 5 and 0 or 20))
    for id = limit + 1, last do
        assert(not seen[id] and storage.thermal_facilities[id].next_due_tick == 40)
    end
    Scheduler.run(40, function() error("Repeated work on the same tick") end)
    used, remaining, power = Scheduler.run(41, observe)
    assert(power == excess and used == (excess == 5 and 20 or 0))
    for id = 1, last + 4 do assert(seen[id]) end
end
print("Independent power allowance, scan fit and backlog progress passed.")

local function check_order(tick, expected, slots, spoil_tick)
    local order = {}
    local spent, left = Scheduler.run(tick, function(id, facility)
        assert(facility.last_accounted_tick < tick, "Repeated visit to " .. id)
        order[#order + 1] = id
        if spoil_tick then return spoil_tick(id, tick) end
    end)
    local actual = table.concat(order, ",")
    assert(actual == expected, "Tick " .. tick .. " expected " .. expected .. ", got " .. actual)
    assert(spent == slots and left == Scheduler.get_slot_budget() - slots and left >= 0)
    for index, id in ipairs(storage.facility_scheduler.heap) do
        assert(storage.thermal_facilities[id].heap_index == index, "Lost heap index for " .. id)
    end
end

-- Reverse registration order to break ties by unit number. Units 1–4
-- consume 2 + 5 + 5 + 5 slots, leaving room for one normal Shed.
for fit = 5, 6 do
    setup_scheduler()
    local last = 4 + fit
    for id = last, 1, -1 do register(id, (id == 1 or id == last) and normal or rare) end
    if fit == 5 then
        check_order(1, "1,2,3,4,9", 19)
    else
        check_order(1, "1,2,3,4", 17)
    end
    local last_waiting = fit == 5 and last - 1 or last
    for id = 5, last_waiting do
        local waiting = storage.thermal_facilities[id]
        assert(waiting.next_due_tick == 1 and waiting.last_accounted_tick == 0)
    end
    assert(Runtime.remove(6))
    if fit == 5 then
        check_order(2, "5,7,8", 15)
    else
        check_order(2, "5,7,8,9", 20)
        check_order(3, "10", 2)
    end
end

-- A normal Shed due on tick 3 would fit early, but a rare Shed is still
-- due on tick 2. The overdue building goes first even with the larger ID.
setup_scheduler()
register(1, normal)
check_order(1, "1", 2, function() return 4 end)
register(2, normal, 1)
for id = 3, 6 do register(id, rare, 1) end
check_order(2, "2,3,4,5", 17)
check_order(3, "6,1", 7)

-- A one-tick spoil horizon keeps unit 2 due. Visit it only once per tick
-- and defer early work on unit 1 until its own deadline.
setup_scheduler()
register(1, rare)
local expiring = register(2, normal)
local function spoil_soon(id, tick)
    if id == 1 then return 5 end
    return tick + 1
end
check_order(1, "1,2", 7, spoil_soon)
for tick = 2, 3 do
    check_order(tick, "2", 2, spoil_soon)
    assert(expiring.next_due_tick == tick)
end
check_order(4, "2,1", 7)
assert(expiring.next_due_tick == 64)
print("Five-candidate limit, skipped removal, backlog and near-expiry tests passed.")
