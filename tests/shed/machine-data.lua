-- Loaded only on the machine comparison map. The test recipe names keep
-- both real machines outside the provisional pod conversion path.
local combined = table.deepcopy(data.raw["assembling-machine"]["cc-packer"])
combined.name = "cc-test-combined"
combined.crafting_categories = {"cc-packing", "cc-unpacking"}
combined.minable = nil

local filled = table.deepcopy(data.raw["item-with-tags"]["cc-empty-pod"])
filled.name = "cc-test-filled"

data:extend({
    combined,
    filled,
    {
        type = "recipe",
        name = "cc-test-pack",
        categories = {"cc-packing"},
        enabled = true,
        hide_from_player_crafting = true,
        ingredients = {
            {type = "item", name = "cc-empty-pod", amount = 1},
            {type = "item", name = "agar", amount = 10}
        },
        results = {{type = "item", name = filled.name, amount = 1}}
    },
    {
        type = "recipe",
        name = "cc-test-unpack",
        categories = {"cc-unpacking"},
        enabled = true,
        hide_from_player_crafting = true,
        ingredients = {{type = "item", name = filled.name, amount = 1}},
        results = {
            {type = "item", name = "cc-empty-pod", amount = 1},
            {type = "item", name = "agar", amount = 10}
        },
        main_product = "cc-empty-pod"
    }
})

local agar = data.raw.item.agar
log("[CC-SHED] machines agar declared weight=" .. tostring(agar and agar.weight or "unspecified"))
