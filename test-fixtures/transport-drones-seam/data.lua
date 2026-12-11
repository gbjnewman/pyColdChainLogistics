if mods["Transport_Drones_Continued_Fixed"] ~= "2.1.14" then return end

-- Define cargo before Transport Drones generates request prototypes.
-- This item exists only in the standalone test fixture.
local spoilable = table.deepcopy(data.raw.item["iron-plate"])
spoilable.name = "pycc-test-spoilable"
spoilable.spoil_ticks = 36000
spoilable.spoil_result = "iron-plate"
spoilable.hidden = false
data:extend({spoilable})
