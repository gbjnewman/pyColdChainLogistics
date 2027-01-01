-- One isolated network per building. Add inserters only after metering storage.
local rig = require("rig")
local py = script.active_mods.pyindustry
local timers = (py or script.active_mods["space-age"]) ~= nil
local cargo = py and "agar" or "raw-fish"
local product = py and "biocrud" or "spoilage"
local cooling, maintenance = 2760, 3600
local batch = 100

local function station(surface, force, name, x, y)
    local source = rig.grid(surface, force, x, y, 2000000)
    source.power_production = 0
    source.electric_buffer_size = 1000000000
    source.energy = source.electric_buffer_size
    local prototype = prototypes.entity[name]
    local entity = rig.place(surface, force, name, x + (prototype.tile_width % 2) / 2,
        y + 5 + (prototype.tile_height % 2) / 2)
    return {source = source, initial = source.energy, entity = entity,
        inventory = entity.get_inventory(defines.inventory.chest)}
end

script.on_init(function()
    local surface, force = rig.prepare_surface()
    storage.start, storage.pairs = game.tick, {}
    local function pair(role, basic, y)
        local cold = station(surface, force, "cc-refrigerated-" .. role, -30, y)
        local ordinary = station(surface, force, basic, 30, y)
        assert(#cold.inventory == #ordinary.inventory)
        assert(not remote.call("cc-shed-test", "get", ordinary.entity.unit_number))
        storage.pairs[#storage.pairs + 1] = {role = role, cold = cold, ordinary = ordinary,
            index = 1, near = 0, lost = 0, control_lost = 0}
    end
    if py then
        pair("shed", "py-shed-basic", -40)
        pair("storehouse", "py-storehouse-basic", 0)
    else
        pair("steel-chest", "steel-chest", 0)
    end
    log("[CC-SHED] buffers cargo=" .. cargo)
end)

local function energy(p, t)
    local state = rig.state(p.cold.entity)
    assert(state.temperature == 5 and state.has_timers == timers)
    local cold = p.cold.initial - p.cold.source.energy
    local ordinary = p.ordinary.initial - p.ordinary.source.energy
    assert(cold > 0 and ordinary == 0, "Unexpected storage power draw")
    if t == cooling then
        p.cooling = cold
    else
        assert(cold > p.cooling)
        log(string.format("[CC-SHED] buffers %s cooling_J=%.3f maintenance_J=%.3f ordinary_total_J=%.3f",
            p.role, p.cooling, cold - p.cooling, ordinary))
        if not timers then log("[CC-SHED] buffers lifetime and losses skipped (no eligible timers)") end
    end
end

-- A zero lead inserts just after a scan. Other leads are relative to the
-- scheduled deadline. Record the actual first observation, including early visits.
local samples = {
    {remaining = 7200, lead = 0}, {remaining = 7200, lead = 30},
    {remaining = 120, lead = 0}, {remaining = 120, lead = 180},
    {remaining = 120, lead = 100}, {remaining = 120, lead = 30}
}

local function seed(line, remaining)
    local stack = line.inventory[1]
    assert(stack.set_stack{name = cargo, count = 1})
    stack.spoil_tick = game.tick + remaining
    assert(stack.spoil_tick == game.tick + remaining, "Could not match native expiries")
end

local function spoiled(line)
    local stack = line.inventory[1]
    assert(stack.valid_for_read and (stack.name == cargo or stack.name == product))
    return stack.name == product
end

local function lifetime(p, sample)
    if not p.arrival then
        local state = rig.state(p.cold.entity)
        if sample.lead == 0 then
            if state.last_scan_tick ~= game.tick then return end
        elseif state.next_due_tick - game.tick ~= sample.lead then
            return
        end
        assert(state.temperature == 5)
        seed(p.cold, sample.remaining)
        seed(p.ordinary, sample.remaining)
        p.arrival = game.tick
        return
    end
    local elapsed = game.tick - p.arrival
    if not p.control and spoiled(p.ordinary) then p.control = elapsed end
    if not spoiled(p.cold) then
        if not p.first and rig.state(p.cold.entity).last_scan_tick == game.tick then p.first = elapsed end
        return
    end
    assert(p.control and math.abs(p.control - sample.remaining) <= 1, "Unexpected control lifetime")
    if sample.remaining == 120 then
        -- Would the item still be usable after a four-second wait?
        p.near = p.near + 1
        if elapsed <= 240 then p.lost = p.lost + 1 end
        if p.control <= 240 then p.control_lost = p.control_lost + 1 end
    else
        assert(p.first and elapsed > p.control, "No useful refrigeration benefit")
    end
    log(string.format("[CC-SHED] buffers %s remaining=%d lead=%d first_scan=%s cold_ticks=%d ordinary_ticks=%d",
        p.role, sample.remaining, sample.lead, p.first or "none", elapsed, p.control))
    p.cold.inventory.clear()
    p.ordinary.inventory.clear()
    p.arrival, p.first, p.control = nil, nil, nil
    p.index = p.index + 1
end

local function feed(line)
    local entity = line.entity
    local y = math.floor(entity.position.y) + 0.5
    local function place(name, x)
        return rig.place(entity.surface, entity.force, name, x, y, defines.direction.west)
    end
    local offset = (entity.prototype.tile_width + 1) / 2
    local left, right = entity.position.x - offset, entity.position.x + offset
    local input = place("steel-chest", left - 1)
    place("fast-inserter", left)
    place("fast-inserter", right)
    line.output = place("steel-chest", right + 1)
    assert(input.insert{name = cargo, count = batch} == batch)
end

local function throughput(p)
    if not p.start then
        if timers then
            log(string.format("[CC-SHED] buffers %s near=%d lost_by_240=%d ordinary_lost=%d",
                p.role, p.near, p.lost, p.control_lost))
        end
        feed(p.cold)
        feed(p.ordinary)
        p.start = game.tick
        return
    end
    local elapsed = game.tick - p.start
    if elapsed >= 7200 then
        error(string.format("%s stalled cold=%d ordinary=%d", p.role,
            p.cold.output.get_item_count(cargo), p.ordinary.output.get_item_count(cargo)))
    end
    for _, line in ipairs({p.cold, p.ordinary}) do
        if not line.ticks and line.output.get_item_count(cargo) == batch then line.ticks = elapsed end
    end
    if p.cold.ticks and p.ordinary.ticks then
        log(string.format("[CC-SHED] PASS buffers %s delivered=%d cold_ticks=%d ordinary_ticks=%d",
            p.role, batch, p.cold.ticks, p.ordinary.ticks))
        p.done = true
    end
end

script.on_event(defines.events.on_tick, function()
    local t = game.tick - storage.start
    if t < cooling then return end
    for _, p in ipairs(storage.pairs) do
        if t == cooling or t == cooling + maintenance then energy(p, t) end
        if t > cooling + maintenance and not p.done then
            local sample = timers and samples[p.index]
            if sample then lifetime(p, sample) else throughput(p) end
        end
    end
end)
