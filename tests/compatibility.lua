--- Compatibility checks that run with and without Space Age.

local config = require("script.config")
local transport_drones = require("shared.transport-drones")
local research_test = require("tests.research-unlocks")
local storage_test = require("tests.storage-variants")

describe("Compatibility", function()
    test("Game configuration and prototype availability", function()
        assert(prototypes.entity["refrigerater"],
            "The refrigeration entity prototype is missing")
        assert(config.rates
            and config.rates.fridge >= 0
            and config.rates.wagon >= 0
            and config.rates.inserter >= 0
            and config.rates.warehouse >= 0
            and config.rates.platform >= 0,
            "The five runtime preservation-rate settings were not loaded")
        assert(config.SLOT_BUDGET and config.SLOT_BUDGET > 0,
            "The scheduler slot budget was not loaded")

        if script.active_mods["pyindustry"] then
            assert(not script.active_mods["pyalienlife"],
                "The standalone PyIndustry test unexpectedly loaded PyAlienLife")
            assert(script.active_mods["pypostprocessing"],
                "PyIndustry did not load its required PyPostProcessing dependency")

            local py_warehouse = prototypes.entity["py-warehouse-basic"]
            local preservation_warehouse = prototypes.entity["preservation-warehouse"]
            assert(py_warehouse and preservation_warehouse,
                "The PyIndustry or preservation warehouse prototype is missing")

            local py_capacity = py_warehouse.get_inventory_size(defines.inventory.chest)
            local preservation_capacity = preservation_warehouse.get_inventory_size(
                defines.inventory.chest)
            assert(py_capacity and preservation_capacity == py_capacity,
                "The freezing warehouse did not inherit the standalone PyIndustry warehouse capacity")
        end

        local transport_drones_version = script.active_mods[transport_drones.mod_name]
        if transport_drones_version then
            assert(transport_drones.supported_versions[transport_drones_version],
                "The unsupported Transport Drones version loaded: " .. transport_drones_version)

            for tier = 1, transport_drones.tier_count do
                local supply = transport_drones.supply[tier]
                local request = transport_drones.request[tier]
                assert(prototypes.item[supply.item]
                    and prototypes.entity[supply.machine]
                    and prototypes.recipe[supply.item]
                    and prototypes.recipe["request-" .. supply.item],
                    "Refrigerated supply depot Mk" .. tier .. " is incomplete or not requestable")
                assert(prototypes.item[supply.item].place_result.name == supply.machine,
                    "Refrigerated supply item has the wrong place result")
                assert(prototypes.item[request.item]
                    and prototypes.entity[request.entity]
                    and prototypes.recipe[request.item]
                    and prototypes.recipe["request-" .. request.item],
                    "Refrigerated request depot Mk" .. tier .. " is incomplete or not requestable")
                assert(prototypes.item[request.item].place_result.name == request.entity,
                    "Refrigerated request item has the wrong place result")

                for _, quality in ipairs(transport_drones.qualities) do
                    local source_supply = assert(prototypes.entity[
                        transport_drones.source_supply_chest_name(quality.level)])
                    local refrigerated_supply = assert(prototypes.entity[
                        supply.chests[quality.level]])
                    local source_request = assert(prototypes.entity[
                        transport_drones.source_request_stock_name(quality.level)])
                    local refrigerated_request = assert(prototypes.entity[
                        request.stock[quality.level]])

                    local source_supply_size
                    local refrigerated_supply_size
                    local source_request_size
                    local refrigerated_request_size
                    if prototypes.quality and prototypes.quality[quality.name] then
                        source_supply_size = source_supply.get_inventory_size(defines.inventory.chest, quality.name)
                        refrigerated_supply_size = refrigerated_supply.get_inventory_size(defines.inventory.chest, quality.name)
                        source_request_size = source_request.get_inventory_size(defines.inventory.chest, quality.name)
                        refrigerated_request_size = refrigerated_request.get_inventory_size(defines.inventory.chest, quality.name)
                    else
                        source_supply_size = source_supply.get_inventory_size(defines.inventory.chest)
                        refrigerated_supply_size = refrigerated_supply.get_inventory_size(defines.inventory.chest)
                        source_request_size = source_request.get_inventory_size(defines.inventory.chest)
                        refrigerated_request_size = refrigerated_request.get_inventory_size(defines.inventory.chest)
                    end
                    assert(refrigerated_supply_size == source_supply_size,
                        "Refrigerated supply chest changed " .. quality.name .. " capacity")
                    assert(refrigerated_request_size == source_request_size,
                        "Refrigerated request chest changed " .. quality.name .. " capacity")
                end
            end
        else
            for tier = 1, transport_drones.tier_count do
                local supply = transport_drones.supply[tier]
                local request = transport_drones.request[tier]
                assert(not prototypes.item[supply.item] and not prototypes.entity[supply.machine]
                    and not prototypes.recipe[supply.item],
                    "Transport Drones supply prototypes leaked into a configuration without the mod")
                assert(not prototypes.item[request.item] and not prototypes.entity[request.entity]
                    and not prototypes.recipe[request.item],
                    "Transport Drones request prototypes leaked into a configuration without the mod")
            end
        end

        if script.active_mods["space-age"] then
            assert(prototypes.item["yumako"]
                and prototypes.item["yumako"].get_spoil_ticks() > 0,
                "The Space Age test configuration did not load its spoilable item")
        else
            assert(not prototypes.item["yumako"],
                "The base-game-only test configuration unexpectedly loaded Space Age content")
        end
    end)

    test("Default preservation rates", function()
        for name, expected in pairs{
            ["fridge-freeze-rate"] = 5,
            ["fridge-wagon-freeze-rate"] = 10,
            ["fridge-inserter-freeze-rate"] = 20,
            ["fridge-warehouse-freeze-rate"] = 0,
            ["fridge-platform-freeze-rate"] = 0,
        } do
            local setting = assert(prototypes.mod_setting[name], "Missing setting: " .. name)
            assert(setting.default_value == expected, "Unexpected default: " .. name)
        end
    end)


    test("Research-dependent equipment unlocks", function()
        research_test.run()
    end)

    test("Storage capacity, logistics and inventory chunking", function()
        storage_test.run()
    end)
end)
