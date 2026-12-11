local supported = script.active_mods["Transport_Drones_Continued_Fixed"] == "2.1.14"

script.on_init(function()
    for _, name in ipairs({"pycc-seam-supply-machine", "pycc-seam-request"}) do
        assert((prototypes.entity[name] ~= nil) == supported, "Unexpected depot prototype " .. name)
        assert((settings.startup["transport_drones_add_" .. name] ~= nil) == supported,
            "Unexpected registration setting " .. name)
    end
    log("TD-SEAM init PASS: " .. (supported and "supported" or "inactive"))
end)

script.on_load(function()
    log("TD-SEAM reload: " .. (supported and "supported" or "inactive"))
end)
