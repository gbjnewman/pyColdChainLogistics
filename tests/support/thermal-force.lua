-- Test-only real research forces for independent preservation rates.
local thermal = require("shared.thermal")
return function(tier)
    local name = "pccl-test-thermal-" .. tier
    local force = game.forces[name] or game.create_force(name)
    for i = 1, thermal.active_tiers do
        local technology = force.technologies[thermal.tiers[i].id]
        if technology.researched ~= (i <= tier) then technology.researched = i <= tier end
    end
    return force
end
