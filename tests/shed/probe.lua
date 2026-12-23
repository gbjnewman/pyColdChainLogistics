local rig = require("rig")
local M = {}

local function report(label, e)
    log(string.format("[CC-SHED] probe %s tick=%d net=%s connected=%s mode=%d production=%.3f usage=%.3f in=%.3f out=%.3f stored=%.3f capacity=%.3f",
        label, game.tick, tostring(e.electric_network_id), tostring(e.is_connected_to_electric_network()),
        e.electric_interface_mode, e.power_production, e.power_usage, e.input_flow_limit, e.output_flow_limit,
        e.energy, e.electric_buffer_size))
end

function M.init(surface, force)
    local source = rig.grid(surface, force, -30, -40, 6000000)
    local probes = {source = source}
    storage.probes = probes
    for i, name in ipairs({"original", "mode", "vanilla", "input", "buffer", "usage", "priority", "pole"}) do
        local prototype = "cc-test-" .. name
        if name == "original" or name == "mode" then prototype = "cc-refrigeration-power" end
        if name == "vanilla" then prototype = "electric-energy-interface" end
        local e = rig.place(surface, force, prototype, -35 + i, -37)
        if name == "mode" or name == "vanilla" then
            e.electric_interface_mode = defines.electric_interface_mode.secondary_input
            e.power_production = 0
            e.power_usage = 0
        end
        e.electric_buffer_size = 5000000
        e.input_flow_limit = 200000 / 60
        e.energy = 0
        probes[name] = e
    end
end

function M.tick(t)
    if t == 50 or t == 500 then
        for name, probe in pairs(storage.probes) do report(name, probe) end
        report("main", storage.power.interface)
        report("grid", storage.power.source)
        report("half", rig.state(storage.power.partial).interface)
    end
end

return M
