-- Historical releases already had a runtime script. Without this file,
-- Factorio treats adding the candidate control.lua as installing a new mod,
-- runs on_init before migrations, and does not model a real version upgrade.
-- Only seed the old registry schema; no candidate code or migrations here.
script.on_init(function()
    storage.Fridges = {}
    storage.Warehouses = {}
    storage.Wagons = {}
    storage.PreservationInserters = {}
    storage.PlatformWarehouses = {}
    storage.tick = 0
end)
