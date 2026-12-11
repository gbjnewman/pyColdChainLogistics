-- Optional Transport Drones items must exist before its data-final-fixes
-- pass generates request recipes for visible item prototypes.
local transport_drones = require("shared.transport-drones")

if mods[transport_drones.mod_name] then
    assert(mods[transport_drones.mod_name] == transport_drones.version,
        "Unsupported Transport Drones (Continuous) version " .. tostring(mods[transport_drones.mod_name])
            .. "; supported version is " .. transport_drones.version)
    require("compatibility.transport-drones-continued.items")
end
