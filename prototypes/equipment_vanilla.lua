local Pods = require("shared.pods")
local Equipment = require("prototypes.equipment_common")

-- This branch is selected only when PyIndustry is not installed. Every
-- required source below is part of the supported vanilla base-game set.
local required = {
    {"item", "steel-plate"},
    {"item", "electronic-circuit"},
    {"item", "iron-gear-wheel"},
    {"item", "copper-cable"},
    {"item", "steel-chest"},
    {"item", "battery"},
    {"item", "assembling-machine-1"},
    {"item", "burner-inserter"},
    {"item", "automation-science-pack"},
    {"item", "logistic-science-pack"},
    {"item", "chemical-science-pack"},
    {"container", "steel-chest"},
    {"inserter", "inserter"},
    {"inserter", "long-handed-inserter"},
    {"inserter", "fast-inserter"},
    {"inserter", "bulk-inserter"},
    {"item", "inserter"},
    {"item", "long-handed-inserter"},
    {"item", "fast-inserter"},
    {"item", "bulk-inserter"},
    {"technology", "steel-processing"},
    {"technology", "electronics"},
    {"technology", "battery"},
    {"technology", "chemical-science-pack"},
    {"assembling-machine", Pods.packer},
    {"assembling-machine", Pods.unpacker},
    {"item", Pods.packer},
    {"item", Pods.unpacker},
    {"item-with-tags", Pods.empty}
}

local missing = Equipment.missing(required)
if #missing > 0 then
    error("[Py Cold Chain] Cannot create vanilla equipment; missing required base prototypes: "
        .. table.concat(missing, ", "))
end

-- Stack Inserter is an optional Space Age source prototype.
local stack_entity = data.raw.inserter["stack-inserter"] ~= nil
local stack_item = data.raw.item["stack-inserter"] ~= nil
if stack_entity ~= stack_item then
    error("[Py Cold Chain] Incomplete Space Age Stack Inserter prototype pair")
end
Equipment.add_shared("stack-inserter")

local thermal = Equipment.technology("steel-processing", "cc-thermal-engineering", "a[thermal-engineering]",
    {"steel-processing", "electronics"})
thermal.unit = {
    count = 50,
    ingredients = {{"automation-science-pack", 1}},
    time = 15
}

local cryogenic = Equipment.technology("chemical-science-pack", "cc-cryogenic-engineering", "b[cryogenic-engineering]",
    {thermal.name, "battery", "chemical-science-pack"})
cryogenic.unit = {
    count = 100,
    ingredients = {
        {"automation-science-pack", 1},
        {"logistic-science-pack", 1},
        {"chemical-science-pack", 1}
    },
    time = 30
}

Equipment.recipe(thermal, "cc-cooling-unit", "a[cc-cooling-unit]", {
    {type = "item", name = "steel-plate", amount = 2},
    {type = "item", name = "electronic-circuit", amount = 2},
    {type = "item", name = "iron-gear-wheel", amount = 2},
    {type = "item", name = "copper-cable", amount = 5}
}, 5)

Equipment.container(thermal, "steel-chest", "cc-refrigerated-steel-chest", "b[cc-refrigerated-steel-chest]", {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 5},
    {type = "item", name = "electronic-circuit", amount = 2},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

Equipment.container(cryogenic, "steel-chest", "cc-freezer-steel-chest", "c[cc-freezer-steel-chest]", {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 4},
    {type = "item", name = "battery", amount = 2},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "iron-gear-wheel", amount = 5},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

Equipment.recipe(cryogenic, Pods.empty, "f[cc-empty-pod]", {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 5},
    {type = "item", name = "battery", amount = 5},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

Equipment.machine(cryogenic, Pods.packer, "g[cc-packer]", {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 10},
    {type = "item", name = "battery", amount = 5},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

Equipment.machine(cryogenic, Pods.unpacker, "h[cc-unpacker]", {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 8},
    {type = "item", name = "battery", amount = 3},
    {type = "item", name = "copper-cable", amount = 15},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

data:extend({thermal, cryogenic})

log("[Py Cold Chain] Vanilla equipment prototypes and recipes added: Cooling Unit, "
    .. "Refrigerated Steel Chest, Freezer Steel Chest, Empty Pod, Packer and Unpacker.")
