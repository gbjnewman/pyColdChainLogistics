local Perishables = require("shared.perishables")

local eligible, excluded = Perishables.collect(data.raw, mods)
Perishables.log_audit(eligible, excluded, mods)

require("prototypes.pods")
require("prototypes.equipment")
require("prototypes.preservation")
