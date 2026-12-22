local Perishables = require("shared.perishables")

local eligible, excluded = Perishables.collect(data.raw, mods)
Perishables.log_audit(eligible, excluded, mods)

require("prototypes.pods")

-- Select exactly one equipment recipe branch. An incomplete PyIndustry
-- installation is reported by the Py branch and never falls back to vanilla.
if mods["pyindustry"] then
    require("prototypes.equipment")
else
    require("prototypes.equipment_vanilla")
end
