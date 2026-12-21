local Rules = require("shared.preservation")

local function near(actual, expected, epsilon, label)
    assert(math.abs(actual - expected) <= (epsilon or 0.000001),
        string.format("%s: expected %.9f, got %.9f", label or "value", expected, actual))
end

local refrigeration = Rules.facilities["cc-refrigerated-shed"]
local freezer = Rules.facilities["cc-freezer-warehouse"]
local machine = Rules.facilities["cc-packer"]

local cold = 0
for _ = 1, 60 * 60 do
    cold = Rules.advance_cold(cold, refrigeration, 1, 1)
end
near(cold, refrigeration.max_cold, 0.000001, "refrigeration reaches its ceiling")

cold = refrigeration.max_cold
for _ = 1, 120 * 60 do
    cold = Rules.advance_cold(cold, refrigeration, 0, 1)
end
near(cold, 0, 0.000001, "unpowered refrigeration warms")

cold = 0
for _ = 1, 120 * 60 do
    cold = Rules.advance_cold(cold, freezer, 1, 1)
end
near(cold, 1, 0.000001, "deep freezer reaches full freezing")

cold = 1
for _ = 1, 120 * 60 do
    cold = Rules.advance_cold(cold, freezer, 0, 1)
end
near(cold, 0, 0.000001, "unpowered deep freezer warms")

assert(Rules.base_power_w(refrigeration, 0) > Rules.base_power_w(refrigeration, refrigeration.max_cold),
    "warm refrigeration must draw more power than maintenance")
near(Rules.base_power_w(refrigeration, refrigeration.max_cold), 5000, 0.001,
    "refrigeration maintenance draw")
near(Rules.interface_power_w(machine, 0, 2), 60000, 0.001,
    "machine cooling plus two pod charging loads")

near(Rules.advance_spoil_percent(0.2, 1000, 15, 1), 0.2, 0.000001,
    "deep freezing stops ageing")
near(Rules.advance_spoil_percent(0.2, 1000, 15, 0.75), 0.20375, 0.000001,
    "refrigeration slows ageing proportionally")

near(Rules.charge_energy(0, 120000, 1, 360), 120000, 0.001,
    "full-rate charging reaches reserve")
near(Rules.charge_energy(0, 120000, 0.5, 360), 60000, 0.001,
    "partial power charges proportionally")
near(Rules.charge_energy(120000, 120000, 1, 60), 120000, 0.001,
    "full pod remains full")

local stack = {
    valid_for_read = true,
    name = "raw-fish",
    quality = {name = "normal"},
    count = 10,
    spoil_tick = 1000
}
local snapshot = Rules.apply_stack_preservation(stack, nil, 15, 0.75, 100)
assert(stack.spoil_tick == 1000, "new stack must receive no retroactive preservation")

snapshot = Rules.apply_stack_preservation(stack, snapshot, 15, 0.75, 115)
assert(stack.spoil_tick == 1011, "fractional refrigeration compensation must apply whole ticks")
near(snapshot.remainder, 0.25, 0.000001, "fractional preservation remainder")

snapshot = Rules.apply_stack_preservation(stack, snapshot, 15, 0.75, 130)
assert(stack.spoil_tick == 1022, "fractional remainder must carry between scans")
near(snapshot.remainder, 0.5, 0.000001, "carried fractional remainder")

stack.count = 11
local changed = Rules.apply_stack_preservation(stack, snapshot, 15, 1, 145)
assert(stack.spoil_tick == 1022, "changed stack must receive no retroactive preservation")
near(changed.remainder, 0, 0.000001, "changed stack resets remainder")

print("Cold preservation, freshness accounting and pod charging tests passed.")
