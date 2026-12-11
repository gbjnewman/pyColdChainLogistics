-- Register ordinary entities first, followed by items, recipes and technologies.
-- data-final-fixes.lua generates thermal tiers from the final loaded prototypes.
local storage = require("prototypes.storage")
local inserters = require("prototypes.inserters")
storage.register(inserters)
require("prototypes.items")
require("prototypes.recipes")
require("prototypes.technologies")

-- Create refrigerated Transport Drones items in data.lua, after upstream's
-- core prototypes but before its request-recipe generation in later stages.
local transport_drones = require("shared.transport-drones")
if mods[transport_drones.mod_name] then
    assert(mods[transport_drones.mod_name] == transport_drones.version,
        "Unsupported Transport Drones (Continuous) version " .. tostring(mods[transport_drones.mod_name])
            .. "; supported version is " .. transport_drones.version)
    require("compatibility.transport-drones-continued.items")
end
