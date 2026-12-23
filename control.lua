local PodRuntime = require("runtime.pods")
local ThermalRuntime = require("runtime.thermal")
PodRuntime.register_events(ThermalRuntime.on_entity_built)
script.on_event(defines.events.on_object_destroyed, ThermalRuntime.on_object_destroyed)
script.on_event(defines.events.script_raised_teleported, ThermalRuntime.on_script_raised_teleported)
script.on_event(defines.events.on_tick, ThermalRuntime.on_tick)

local function initialise()
    ThermalRuntime.init()
    PodRuntime.init()
end

script.on_init(initialise)
script.on_configuration_changed(initialise)
