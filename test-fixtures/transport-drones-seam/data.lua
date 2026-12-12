if mods["Transport_Drones_Continued_Fixed"] ~= "2.1.14" then return end

-- Define cargo before Transport Drones generates request prototypes.
-- This item exists only in the standalone test fixture.
local spoilable = table.deepcopy(data.raw.item["iron-plate"])
spoilable.name = "pycc-test-spoilable"
spoilable.spoil_ticks = 36000
spoilable.spoil_result = "iron-plate"
spoilable.hidden = false
data:extend({spoilable})

-- Additional native transit cases: a spoil-result chain and complete decay.
local chain_start = table.deepcopy(spoilable)
chain_start.name = "pycc-transit-chain-start"
chain_start.spoil_result = "pycc-transit-chain-next"
local chain_next = table.deepcopy(spoilable)
chain_next.name = "pycc-transit-chain-next"
chain_next.spoil_ticks = 2000
local vanishing = table.deepcopy(spoilable)
vanishing.name = "pycc-transit-vanishing"
vanishing.spoil_result = nil
data:extend({chain_start, chain_next, vanishing})
