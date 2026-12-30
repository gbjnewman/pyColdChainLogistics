-- Observe one diagnostic replay. The timing runs omit --instrument-mod.
if script.mod_name ~= "pyColdChainLogistics" then return end

local visit, on_tick, observed_tick
local seen = {}
local previous_tick, spent, scans, power
local restored_at, buildings, confirmed_cold
local totals = {visits = 0, first = 0, slots = 0, peak = 0, late = 0, overdue = 0, delay = 0,
    first_overdue = 0, later_delay = 0, scans = 0, scan_peak = 0, power_only = 0, power_peak = 0}

local function cold(state)
    return math.abs(state.temperature - 5) <= 1e-9
end

local function observe(id, state, tick, timers, scan)
    local scheduler = storage.facility_scheduler
    local last = seen[state]
    assert(last ~= tick, "Duplicate facility visit")
    if previous_tick ~= tick then previous_tick, spent, scans, power = tick, 0, 0, 0 end
    -- Older builds always scan this decay-enabled workload and omit the flag.
    if scheduler.power_checks_per_tick then assert(type(scan) == "boolean", "Missing scan flag") end
    if scan == false then
        power = power + 1
        assert(power <= scheduler.power_checks_per_tick, "Scheduler exceeded its power budget")
        totals.power_peak = math.max(totals.power_peak, power)
        totals.power_only = totals.power_only + 1
    else
        scans, spent = scans + 1, spent + state.scan_cost
        assert(spent <= scheduler.slots_per_tick, "Scheduler exceeded its slot budget")
        totals.scan_peak = math.max(totals.scan_peak, scans)
        totals.scans = totals.scans + 1
        totals.peak = math.max(totals.peak, spent)
        totals.slots = totals.slots + state.scan_cost
    end
    totals.visits = totals.visits + 1
    local delay = tick - state.next_due_tick
    -- A facility only counts once its temperature has been updated since
    -- restoration. Replace its previous contribution on subsequent visits.
    if restored_at and last and last > restored_at and cold(state) then confirmed_cold = confirmed_cold - 1 end
    local expiry, cooling = visit(id, state, tick, timers, scan)
    if restored_at and cold(state) then confirmed_cold = confirmed_cold + 1 end
    seen[state] = tick
    if not last then
        totals.first = totals.first + 1
        if state.collection_overdue then totals.first_overdue = totals.first_overdue + 1 end
    else
        totals.later_delay = math.max(totals.later_delay, delay)
    end
    if delay > 0 then
        totals.late = totals.late + 1
        totals.delay = math.max(totals.delay, delay)
    end
    -- Count consecutive overruns even when the runtime suppresses duplicate warnings.
    if state.collection_overdue then totals.overdue = totals.overdue + 1 end
    return expiry, cooling
end

local function observe_tick(event)
    on_tick(event)
    observed_tick = event.tick
    -- The scheduler has restored all skipped and serviced entries by now.
    if restored_at and confirmed_cold == buildings and not totals.recovery_ticks then
        local first = storage.facility_scheduler.heap[1]
        if first and storage.thermal_facilities[first].next_due_tick > event.tick then
            totals.recovery_ticks = event.tick - restored_at
        end
    end
end

-- Let the package resolve its own relative imports. Instrument mode starts
-- in the test mod's directory, so requiring the module here cannot do that.
local load_module = require
function require(name)
    local module = load_module(name)
    if name == "runtime.thermal" then
        require = load_module
        visit, module.visit = module.visit, observe
        on_tick, module.on_tick = module.on_tick, observe_tick
    end
    return module
end

local function snapshot(tick, restored)
    assert(observed_tick == tick and totals.visits > 0, "Expected the scheduler to run before the snapshot")
    local count, temperature, at_target, pending, fields = 0, 0, 0, 0, 0
    for _, state in pairs(storage.thermal_facilities) do
        count = count + 1
        temperature = temperature + state.temperature
        if cold(state) then at_target = at_target + 1 end
        if state.next_due_tick <= tick then pending = pending + 1 end
        if state.slot_observations then
            for _ in pairs(state.slot_observations) do fields = fields + 1 end
        end
    end
    if restored then restored_at, buildings, confirmed_cold = tick, count, 0 end
    totals.observation_fields = fields
    totals.budget = storage.facility_scheduler.slots_per_tick
    totals.power_budget = storage.facility_scheduler.power_checks_per_tick or 0
    totals.cold = at_target
    totals.mean_temp = count > 0 and temperature / count or 0
    totals.pending = pending
    return totals
end

remote.add_interface("cc-workload", {snapshot = snapshot})
