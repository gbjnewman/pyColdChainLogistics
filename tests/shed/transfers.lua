-- Compare two inserter-fed lines with the same cargo and release schedule.
local rig = require("rig")
local M = {}

local function lane(surface, force, name, y)
    local function place(prototype, x)
        return rig.place(surface, force, prototype, x, y + 0.5, defines.direction.west)
    end
    local input = place("steel-chest", -2.5)
    place("fast-inserter", -1.5)
    rig.place(surface, force, name, 0, y)
    local exit = place("fast-inserter", 1.5)
    local output = place("steel-chest", 2.5)
    return {input = input, exit = exit, output = output.get_inventory(defines.inventory.chest)}
end

function M.init(surface, force)
    rig.grid(surface, force, 5, -36, 2000000)
    storage.lanes = {
        lane(surface, force, "cc-refrigerated-shed", -40),
        lane(surface, force, "py-shed-basic", -32)
    }
end

local samples = {
    {name = "between visits", feed = 3900, release = 4100, collect = 4500},
    {name = "before visit", feed = 5200, release = 5450, collect = 5800},
    {name = "several visits", feed = 6200, release = 11200, collect = 11600}
}

function M.tick(t)
    for _, sample in ipairs(samples) do
        if t == sample.feed then
            for _, line in ipairs(storage.lanes) do
                line.exit.disabled_by_script = true
                assert(line.input.insert{name = "agar", count = 1, spoil_percent = 0.25} == 1)
            end
        elseif t == sample.release then
            for _, line in ipairs(storage.lanes) do line.exit.disabled_by_script = false end
        elseif t == sample.collect then
            local cold, ordinary = storage.lanes[1].output[1], storage.lanes[2].output[1]
            assert(cold.valid_for_read and cold.name == "agar" and ordinary.valid_for_read
                and ordinary.name == "agar", "Transfer failed for " .. sample.name)
            local saved = cold.spoil_tick - ordinary.spoil_tick
            log(string.format("[CC-SHED] %s credit=%d ticks, cold=%.6f ordinary=%.6f spoiled",
                sample.name, saved, cold.spoil_percent, ordinary.spoil_percent))
            if sample == samples[1] then
                assert(saved == 0, "Unexpected credit between visits")
            else
                assert(saved > 0, "Missing transfer credit for " .. sample.name)
            end
            cold.clear()
            ordinary.clear()
            if sample == samples[#samples] then log("[CC-SHED] PASS transfers") end
        end
    end
end

return M
