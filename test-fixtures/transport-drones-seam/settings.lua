-- Isolated experiment; do not register against absent or untested versions.
if mods["Transport_Drones_Continued_Fixed"] ~= "2.1.14" then return end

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
})
