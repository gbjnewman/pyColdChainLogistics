-- Compare two inserter-fed lines with the same cargo and release schedule.
local rig = require("rig")
local M = {}

local function lane(surface, force, name, y)
    local function place(prototype, x)
        return rig.place(surface, force, prototype, x, y + 0.5, defines.direction.west)
    end
    local input = place("steel-chest", -2.5)
    place("fast-inserter", -1.5)
    local shed = rig.place(surface, force, name, 0, y)
    local exit = place("fast-inserter", 1.5)
    local output = place("steel-chest", 2.5)
    return {input = input, shed = shed, exit = exit, output = output.get_inventory(defines.inventory.chest)}
end

function M.init(surface, force)
    rig.grid(surface, force, 5, -36, 2000000)
    storage.lanes = {
        lane(surface, force, "cc-refrigerated-shed", -40),
        lane(surface, force, "py-shed-basic", -32)
    }
    storage.transfer = {index = 1}
end

local samples = {
    {name = "between visits", visits = 0},
    {name = "before visit", visits = 1, lead = 180},
    {name = "several visits", visits = 3}
}

function M.tick(t)
    local run = storage.transfer
    local sample = samples[run.index]
    if not sample then return end
    local shed = storage.lanes[1].shed
    local state = rig.state(shed)
    if not run.feed then
        -- Start when cooled. For the second sample allow the input inserter
        -- three seconds before the actual scheduled deadline.
        if state.temperature > 5.001 then return end
        if sample.lead and state.next_due_tick - game.tick ~= sample.lead then return end
        for _, line in ipairs(storage.lanes) do
            line.exit.disabled_by_script = true
            assert(line.input.insert{name = "agar", count = 1, spoil_percent = 0.25} == 1)
        end
        run.feed, run.visits = t, 0
    elseif not run.release then
        if state.last_accounted_tick == game.tick then
            assert(shed.get_item_count("agar") == 1, "Agar missed a visit for " .. sample.name)
            run.visits = run.visits + 1
            run.first_visit, run.last_visit = run.first_visit or t, t
        end
        if t - run.feed < 200 or run.visits < sample.visits then return end
        assert(run.visits == sample.visits, "Unexpected visit for " .. sample.name)
        for _, line in ipairs(storage.lanes) do line.exit.disabled_by_script = false end
        run.release = t
    elseif t == run.release + 400 then
        local cold, ordinary = storage.lanes[1].output[1], storage.lanes[2].output[1]
        assert(cold.valid_for_read and cold.name == "agar" and ordinary.valid_for_read
            and ordinary.name == "agar", "Transfer failed for " .. sample.name)
        local saved = cold.spoil_tick - ordinary.spoil_tick
        log(string.format("[CC-SHED] %s credit=%d ticks, cold=%.6f ordinary=%.6f spoiled, visits=%d feed=%d release=%d",
            sample.name, saved, cold.spoil_percent, ordinary.spoil_percent, run.visits, run.feed, run.release))
        if sample.visits <= 1 then
            assert(saved == 0, "Unexpected credit for " .. sample.name)
        else
            assert(saved > 0 and saved <= run.last_visit - run.first_visit,
                "Expected credit only for observed storage")
        end
        cold.clear()
        ordinary.clear()
        storage.transfer = {index = run.index + 1}
        if run.index == #samples then log("[CC-SHED] PASS transfers") end
    end
end

return M
