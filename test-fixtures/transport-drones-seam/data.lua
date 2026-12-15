local transport_drones = require("__pyColdChainLogistics__/shared/transport-drones")
local version = mods[transport_drones.mod_name]
if not transport_drones.supported_versions[version] then return end
require("contract-feasibility")("data")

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

-- Contextual spoil triggers are a Space Age feature. Exercise both an actual
-- script trigger and a native item result without relying on a particular egg.
if mods["space-age"] then
    local trigger = table.deepcopy(spoilable)
    trigger.name = "pycc-transit-trigger"
    trigger.spoil_to_trigger_result = {
        items_per_trigger = 3,
        trigger = {
            type = "direct",
            action_delivery = {
                type = "instant",
                source_effects = {{type="script", effect_id="pycc-transit-context"}},
            },
        },
    }
    local consumed = table.deepcopy(trigger)
    consumed.name = "pycc-transit-trigger-consumed"
    consumed.spoil_result = nil
    data:extend({trigger, consumed})
end
