-- Register ordinary entities first, followed by items, recipes and technologies.
-- data-final-fixes.lua generates thermal tiers from the final loaded prototypes.
local storage = require("prototypes.storage")
local inserters = require("prototypes.inserters")
storage.register(inserters)
require("prototypes.items")
require("prototypes.recipes")
require("prototypes.technologies")
