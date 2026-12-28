-- Observe one diagnostic replay. The timing runs omit --instrument-mod.
if script.mod_name ~= "pyColdChainLogistics" then return end

local account
local seen = {}
local previous_tick, spent
local totals = {visits = 0, first = 0, slots = 0, peak = 0, late = 0, overdue = 0, delay = 0,
    first_overdue = 0, later_delay = 0}

-- Both schedulers keep the old deadline until Thermal.visit returns.
-- Count each missed electrical window, including consecutive overruns
-- for the same building when the runtime suppresses duplicate warnings.
local function observe(state, tick)
    local energy, overdue, credit = account(state, tick)
    if previous_tick ~= tick then previous_tick, spent = tick, 0 end
    spent = spent + state.scan_cost
    assert(spent <= storage.facility_scheduler.slots_per_tick, "Scheduler exceeded its slot budget")
    totals.peak = math.max(totals.peak, spent)
    totals.slots = totals.slots + state.scan_cost
    totals.visits = totals.visits + 1
    local delay = tick - state.next_due_tick
    if not seen[state] then
        seen[state] = true
        totals.first = totals.first + 1
        if overdue then totals.first_overdue = totals.first_overdue + 1 end
    else
        totals.later_delay = math.max(totals.later_delay, delay)
    end
    if delay > 0 then
        totals.late = totals.late + 1
        totals.delay = math.max(totals.delay, delay)
    end
    if overdue then totals.overdue = totals.overdue + 1 end
    return energy, overdue, credit
end

-- Let the package resolve its own relative imports. Instrument mode starts
-- in the test mod's directory, so requiring the module here cannot do that.
local load_module = require
function require(name)
    local module = load_module(name)
    if name == "runtime.thermal" then
        require = load_module
        account, module.account = module.account, observe
    end
    return module
end

local function snapshot(tick)
    assert(account and totals.visits > 0, "Workload observer did not attach")
    local count, temperature, cold, pending, fields = 0, 0, 0, 0, 0
    for _, state in pairs(storage.thermal_facilities) do
        count = count + 1
        temperature = temperature + state.temperature
        if math.abs(state.temperature - 5) <= 1e-9 then cold = cold + 1 end
        if state.next_due_tick <= tick then pending = pending + 1 end
        if state.slot_observations then
            for _ in pairs(state.slot_observations) do fields = fields + 1 end
        end
    end
    totals.observation_fields = fields
    totals.budget = storage.facility_scheduler.slots_per_tick
    totals.cold = cold
    totals.mean_temp = count > 0 and temperature / count or 0
    totals.pending = pending
    return totals
end

remote.add_interface("cc-workload", {snapshot = snapshot})
