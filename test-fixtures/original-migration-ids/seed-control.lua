-- Historical releases already had a runtime script. Without this file,
-- Factorio treats adding the candidate control.lua as installing a new mod,
-- runs on_init before migrations, and does not model a real version upgrade.
-- Only seed the old registry schema; no candidate code or migrations here.
script.on_init(function()
    -- Factorio permits only the defining mod to write its runtime setting.
    -- The companion fixture depends on this mod and verifies the value.
    if script.active_mods.pyColdChainLogistics == "0.2.1" then
        settings.global["fridge-freeze-rate"] = {value = 7}
        assert(settings.global["fridge-freeze-rate"].value == 7)
    end
    storage.Fridges = {}
    storage.Warehouses = {}
    storage.Wagons = {}
    storage.PreservationInserters = {}
    storage.PlatformWarehouses = {}
    storage.tick = 0
end)
