local Perishables = require("shared.perishables")

local eligible, excluded = Perishables.collect(data.raw, mods)
log(string.format("[Py Cold Chain] Perishable prototype audit: %d eligible, %d excluded",
    #eligible, #excluded))
if mods["pyalternativeenergy"] and settings.startup["py-enable-decay"] then
    log("[Py Cold Chain] py-enable-decay=" .. tostring(settings.startup["py-enable-decay"].value))
end

require("prototypes.pods")

-- Select exactly one equipment recipe branch. An incomplete PyIndustry
-- installation is reported by the Py branch and never falls back to vanilla.
if mods["pyindustry"] then
    require("prototypes.equipment")
else
    require("prototypes.equipment_vanilla")
end
