-- Give one agar access to alternating preservation visits using real inserters.
-- Measure time left at the same point in each round trip, including transit.
local rig = require("rig")
local M = {}
local shed = "cc-refrigerated-shed"
local observation = 20000

function M.init(surface, force)
    rig.grid(surface, force, -30, 15, 2000000)
    storage.loop = {b = rig.place(surface, force, shed, -31, 19)}
end

local function build(r)
    local surface, force = r.b.surface, r.b.force
    r.a = rig.place(surface, force, shed, -34, 19)
    r.single = rig.place(surface, force, shed, -26, 19)
    r.ordinary = rig.place(surface, force, "py-shed-basic", -26, 11)
    r.forward = rig.place(surface, force, "fast-inserter", -32.5, 18.5, defines.direction.west)
    r.reverse = rig.place(surface, force, "fast-inserter", -32.5, 19.5, defines.direction.east)
    r.forward.disabled_by_script = true
    r.reverse.disabled_by_script = true
end

local function slot(entity)
    return entity.get_inventory(defines.inventory.chest)[1]
end

local function remaining(entity)
    local stack = slot(entity)
    assert(stack.valid_for_read and stack.count == 1, "Expected one circulation sample")
    if stack.name == "biocrud" then return nil end
    assert(stack.name == "agar" and stack.quality.name == "normal")
    return stack.spoil_tick - game.tick
end

local function release(r, from, to, arm, t)
    r.from, r.to, r.arm = from, to, arm
    r.release, r.pickup, r.arrival = t, nil, nil
    arm.disabled_by_script = false
end

local function start(r, t)
    local a = rig.state(r.a)
    if a.temperature > 5 then return end
    local b, single = rig.state(r.b), rig.state(r.single)
    assert(a.last_accounted_tick == game.tick and single.last_accounted_tick == game.tick)
    assert(single.temperature == 5 and b.temperature == 5 and b.last_accounted_tick < game.tick)
    for _, entity in ipairs({r.ordinary, r.single, r.a}) do
        assert(entity.insert{name = "agar", count = 1, spoil_percent = 0.8} == 1)
    end
    r.start, r.previous, r.cycles, r.gains = t, remaining(r.a), 0, 0
    assert(r.previous == remaining(r.ordinary) and r.previous == remaining(r.single))
    log(string.format("[CC-SHED] circulation start=%d remaining=%d duration=%d",
        t, r.previous, slot(r.a).prototype.get_spoil_ticks("normal")))
    release(r, r.a, r.b, r.forward, t)
end

local function transfer(r, t)
    if not r.arrival then
        assert(t - r.release < 300, "Circulation inserter stalled")
        if not r.pickup and not slot(r.from).valid_for_read then r.pickup = t end
        if not slot(r.to).valid_for_read then return end
        assert(r.pickup and r.pickup < t, "Expected transit between Sheds")
        r.arm.disabled_by_script = true
        r.arrival = t
    end
    local left = remaining(r.to)
    if not left then
        r.spoiled = t - r.start
        return
    end
    local state = rig.state(r.to)
    if state.last_accounted_tick ~= game.tick then return end
    assert(state.temperature == 5 and t > r.arrival, "Expected a cooled visit after delivery")
    local back = r.to == r.a
    log(string.format("[CC-SHED] circulation to=%s release=%d pickup=%d arrival=%d visit=%d remaining=%d",
        back and "A" or "B", r.release, r.pickup, r.arrival, t, left))
    if back then
        -- Ignore a one-tick difference from native spoilage rounding.
        if left > r.previous + 1 then r.gains = r.gains + 1 end
        r.previous, r.cycles = left, r.cycles + 1
    end
    release(r, r.to, r.from, back and r.forward or r.reverse, t)
end

function M.tick(t)
    local r = storage.loop
    -- Offset placement by about half the discovery interval. Follow actual
    -- visits from then on, including any early service by the scheduler.
    if t == 900 then build(r) end
    if not r.a or r.done then return end
    if not r.start then return start(r, t) end
    local elapsed = t - r.start
    if not r.ordinary_expiry and not remaining(r.ordinary) then r.ordinary_expiry = elapsed end
    if not r.single_expiry and not remaining(r.single) then r.single_expiry = elapsed end
    if not r.spoiled then transfer(r, t) end
    if elapsed == observation then
        assert(r.ordinary_expiry and r.single_expiry and r.single_expiry > r.ordinary_expiry)
        assert(r.cycles >= 2 and r.arrival, "Expected repeated completed transfers")
        log(string.format("[CC-SHED] PASS circulation elapsed=%d ordinary_expiry=%d single_expiry=%d " ..
            "cycles=%d gains=%d loop_expiry=%s remaining=%d", elapsed, r.ordinary_expiry,
            r.single_expiry, r.cycles, r.gains, r.spoiled or "live", r.spoiled and 0 or remaining(r.to)))
        r.done = true
    end
end

return M
