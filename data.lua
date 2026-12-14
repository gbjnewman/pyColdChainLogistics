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
local transport_drones_version = mods[transport_drones.mod_name]
if transport_drones_version then
    assert(transport_drones.supported_versions[transport_drones_version],
        "Unsupported Transport Drones (Continuous) version " .. tostring(transport_drones_version)
            .. "; supported versions are " .. transport_drones.supported_versions_text)
    require("compatibility.transport-drones-continued.items")
end
