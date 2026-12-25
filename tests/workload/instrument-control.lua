-- Observe one diagnostic replay. The timing runs omit --instrument-mod.
if script.mod_name ~= "pyColdChainLogistics" then return end

local runtime = require("runtime.thermal")
local account = runtime.account
local seen = {}
local previous_tick, spent
local totals = {visits = 0, first = 0, slots = 0, peak = 0, late = 0, overdue = 0, delay = 0}

-- Both schedulers keep the old deadline until Thermal.visit returns.
-- Count each missed electrical window, including consecutive overruns
-- for the same building when the runtime suppresses duplicate warnings.
function runtime.account(state, tick)
    local energy, overdue, credit = account(state, tick)
    if previous_tick ~= tick then previous_tick, spent = tick, 0 end
    spent = spent + state.scan_cost
    assert(spent <= storage.facility_scheduler.slots_per_tick, "Scheduler exceeded its slot budget")
    totals.peak = math.max(totals.peak, spent)
    totals.slots = totals.slots + state.scan_cost
    totals.visits = totals.visits + 1
    if not seen[state] then
        seen[state] = true
        totals.first = totals.first + 1
    end
    if tick > state.next_due_tick then
        totals.late = totals.late + 1
        totals.delay = math.max(totals.delay, tick - state.next_due_tick)
    end
    if overdue then totals.overdue = totals.overdue + 1 end
    return energy, overdue, credit
end

local function snapshot(tick)
    local count, temperature, cold, pending = 0, 0, 0, 0
    for _, state in pairs(storage.thermal_facilities) do
        count = count + 1
        temperature = temperature + state.temperature
        if math.abs(state.temperature - 5) <= 1e-9 then cold = cold + 1 end
        if state.next_due_tick <= tick then pending = pending + 1 end
    end
    totals.budget = storage.facility_scheduler.slots_per_tick
    totals.cold = cold
    totals.mean_temp = count > 0 and temperature / count or 0
    totals.pending = pending
    return totals
end

remote.add_interface("cc-workload", {snapshot = snapshot})
