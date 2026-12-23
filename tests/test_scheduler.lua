-- Exercise the production scheduler, thermal owner and preservation pass with
-- a single shed. Supply joules and stack values explicitly between visits.
defines = {
    inventory = {chest = 1, crafter_input = 2, crafter_output = 3},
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

local stack = {valid_for_read = true, prototype = cargo, quality = rare, spoil_percent = 0.5, spoil_tick = 600}
local inventory = {valid = true, stack}
local technology
local entity = {
    valid = true, name = shed, unit_number = 1, position = {x = 0, y = 0},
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
Runtime.init()
local state = Runtime.on_entity_built(entity, game.tick)
local interface = state.interface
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
    local energy, buffer = interface.energy, interface.electric_buffer_size
    local before, spoil = scans, stack.spoil_percent
    discovery_item.spoil_ticks = duration
    Runtime.init()
    assert(state.next_due_tick == expected_due and #storage.facility_scheduler.heap == 1)
    assert(state.last_accounted_tick == last and state.research_level == level and state.temperature == temperature)
    assert(state.interface == interface and interface.energy == energy and interface.electric_buffer_size == buffer)
    assert(scans == before and stack.spoil_percent == spoil)
end

local function visit(tick, expected_due, expected_watts)
    supply_until(tick)
    duration_reads, research_reads, scans = 0, 0, 0
    Runtime.on_tick{tick = tick}
    assert(scans == 1 and research_reads == 1 and duration_reads == 1)
    assert(state.last_accounted_tick == tick and state.next_due_tick == expected_due)
    assert(interface.energy == 0 and not state.collection_overdue)
    close(interface.input_flow_limit, expected_watts / 60)
    close(interface.electric_buffer_size, expected_watts / 60 * (expected_due - tick + 1))
    -- Full cooling stays within the linear 28 to 5 degree segment throughout
    -- this test. Its average prevented ageing rate is half the endpoint rate.
    local cooled = tick / 120
    close(state.temperature, 28 - cooled)
    close(stack.spoil_percent, 0.5 - (0.8 * cooled / 23) * 0.5 * tick / 1200)
end

-- Keep the one-tick placement deadline and the existing two-tick buffer.
rebuild(0, 61, 1)
assert(state.window_ticks == 2)
visit(1, 61, 200000)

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

print("Scheduler rebuild tests passed.")
