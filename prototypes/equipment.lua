local Pods = require("shared.pods")
local Equipment = require("prototypes.equipment_common")

-- The equipment block is specific to the Full Py data set. Keep the optional
-- mod dependencies loadable in non-Py smoke environments, but do not create a
-- partial equipment tree when its required Py prototypes are absent.
local required = {
    {"item", "small-parts-01"},
    {"item", "inductor1"},
    {"item", "ceramic"},
    {"item", "copper-plate"},
    {"item", "steel-plate"},
    {"item", "electronic-circuit"},
    {"item", "capacitor1"},
    {"item", "copper-cable"},
    {"item", "iron-gear-wheel"},
    {"item", "steel-chest"},
    {"item", "assembling-machine-1"},
    {"item", "burner-inserter"},
    {"item", "automation-science-pack"},
    {"item", "py-science-pack-1"},
    {"item", "py-shed-basic"},
    {"item", "py-storehouse-basic"},
    {"item", "py-warehouse-basic"},
    {"container", "py-shed-basic"},
    {"container", "py-storehouse-basic"},
    {"container", "py-warehouse-basic"},
    {"technology", "ceramic"},
    {"technology", "electronics"},
    {"technology", "py-warehouse-research"},
    {"technology", "py-science-pack-1"},
    {"assembling-machine", Pods.packer},
    {"assembling-machine", Pods.unpacker},
    {"item", Pods.packer},
    {"item", Pods.unpacker},
    {"item-with-tags", Pods.empty}
}

local missing = Equipment.missing(required)
if #missing > 0 then
    log("[Py Cold Chain] Equipment prototypes not created; missing Full Py prototypes: "
        .. table.concat(missing, ", "))
    return
end

Equipment.add_shared("py-stack-inserter")

-- Keep the research costs of Ceramic and Py Science Pack 1.
local thermal = Equipment.technology("ceramic", "cc-thermal-engineering", "a[thermal-engineering]",
    {"ceramic", "electronics", "py-warehouse-research"})
thermal.unit.ingredients = {{"automation-science-pack", 1}}

local cryogenic = Equipment.technology("py-science-pack-1", "cc-cryogenic-engineering", "b[cryogenic-engineering]",
    {thermal.name, "py-science-pack-1"})
cryogenic.unit.ingredients = {
    {"automation-science-pack", 1},
    {"py-science-pack-1", 1}
}

Equipment.recipe(thermal, "cc-cooling-unit", "a[cc-cooling-unit]", {
    {type = "item", name = "small-parts-01", amount = 2},
    {type = "item", name = "inductor1", amount = 1},
    {type = "item", name = "ceramic", amount = 2},
    {type = "item", name = "copper-plate", amount = 4}
}, 5)

Equipment.container(thermal, "py-shed-basic", "cc-refrigerated-shed", "b[cc-refrigerated-shed]", {
    {type = "item", name = "py-shed-basic", amount = 1},
    {type = "item", name = "steel-plate", amount = 5},
    {type = "item", name = "electronic-circuit", amount = 2},
    {type = "item", name = "capacitor1", amount = 2},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

Equipment.container(thermal, "py-storehouse-basic", "cc-refrigerated-storehouse", "c[cc-refrigerated-storehouse]", {
    {type = "item", name = "py-storehouse-basic", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 4},
    {type = "item", name = "capacitor1", amount = 4},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "cc-cooling-unit", amount = 2}
})

Equipment.container(cryogenic, "py-warehouse-basic", "cc-freezer-warehouse", "e[cc-freezer-warehouse]", {
    {type = "item", name = "py-warehouse-basic", amount = 1},
    {type = "item", name = "steel-plate", amount = 20},
    {type = "item", name = "electronic-circuit", amount = 10},
    {type = "item", name = "capacitor1", amount = 10},
    {type = "item", name = "copper-cable", amount = 40},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 4}
})

Equipment.recipe(cryogenic, Pods.empty, "f[cc-empty-pod]", {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 5},
    {type = "item", name = "capacitor1", amount = 5},
    {type = "item", name = "copper-cable", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

Equipment.machine(cryogenic, Pods.packer, "f[cc-packer]", {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 10},
    {type = "item", name = "capacitor1", amount = 5},
    {type = "item", name = "copper-cable", amount = 20},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

Equipment.machine(cryogenic, Pods.unpacker, "g[cc-unpacker]", {
    {type = "item", name = "assembling-machine-1", amount = 1},
    {type = "item", name = "burner-inserter", amount = 2},
    {type = "item", name = "steel-plate", amount = 10},
    {type = "item", name = "electronic-circuit", amount = 8},
    {type = "item", name = "capacitor1", amount = 3},
    {type = "item", name = "copper-cable", amount = 15},
    {type = "item", name = "iron-gear-wheel", amount = 10},
    {type = "item", name = "cc-cooling-unit", amount = 1}
})

data:extend({thermal, cryogenic})

log("[Py Cold Chain] Equipment prototypes and recipes added: Cooling Unit, refrigerated storage, "
    .. "Freezer Warehouse, Empty Pod, Packer and Unpacker.")
