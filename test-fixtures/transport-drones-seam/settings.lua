-- Absent is fine. A present, unverified version must fail before prototypes
-- are generated or a populated save can be loaded with missing depot names.
local version = mods["Transport_Drones_Continued_Fixed"]
if not version then return end
require("contract-feasibility")("settings")
local transport_drones = require("__pyColdChainLogistics__/shared/transport-drones")
assert(transport_drones.supported_versions[version],
    "TD-SEAM unsupported Transport Drones version: " .. version
        .. "; expected one of " .. transport_drones.supported_versions_text)

data:extend({
    {
        type = "string-setting",
        name = "transport_drones_add_pycc-seam-supply-machine",
        setting_type = "startup",
        default_value = "__py-cold-chain-drone-seam-test__/supply-adapter",
        hidden = true,
    },
    {
        type = "string-setting",
        name = "transport_drones_add_pycc-seam-supply-chest",
        setting_type = "startup",
        default_value = "__py-cold-chain-drone-seam-test__/supply-adapter",
        hidden = true,
    },
    {
        type = "string-setting",
        name = "transport_drones_add_pycc-seam-request",
        setting_type = "startup",
        default_value = "__py-cold-chain-drone-seam-test__/request-adapter",
        hidden = true,
    },
    {
        type = "bool-setting",
        name = "pycc-seam-inflight-save-test",
        setting_type = "startup",
        default_value = false,
        hidden = true,
    },
    {
        type = "bool-setting",
        name = "pycc-seam-player-scenario",
        setting_type = "startup",
        default_value = false,
        hidden = true,
    },
    {
        type = "bool-setting",
        name = "pycc-seam-depot-save-test",
        setting_type = "startup",
        default_value = false,
        hidden = true,
    },
})
