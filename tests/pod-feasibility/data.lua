local icon = "__base__/graphics/icons/steel-chest.png"

local function pod_item(name, order, weight)
    return {
        type = "item-with-tags",
        name = name,
        icon = icon,
        icon_size = 64,
        subgroup = "intermediate-product",
        order = order,
        stack_size = 1,
        weight = weight
    }
end

data:extend({
    pod_item("cc-proof-empty-pod", "z[proof]-a[empty]", 100),
    pod_item("cc-proof-filled-pod-normal", "z[proof]-b[normal]", 1000),
    pod_item("cc-proof-filled-pod-uncommon", "z[proof]-c[uncommon]", 2000),
    pod_item("cc-proof-filled-pod-rare", "z[proof]-d[rare]", 3000),
    pod_item("cc-proof-overweight-pod", "z[proof]-z[overweight]", 1000000000000),

    {
        type = "recipe",
        name = "cc-proof-pack",
        categories = {"crafting"},
        enabled = true,
        hide_from_player_crafting = true,
        energy_required = 1,
        ingredients = {
            {
                type = "item",
                name = "cc-proof-empty-pod",
                amount = 1,
                quality_min = "normal",
                quality_max = "normal"
            },
            {
                type = "item",
                name = "raw-fish",
                amount = 10,
                quality_min = "normal",
                quality_max = "legendary"
            }
        },
        results = {
            {
                type = "item",
                name = "cc-proof-filled-pod-normal",
                amount = 1,
                quality_min = "normal",
                quality_max = "normal",
                affected_by_quality = false
            }
        },
        allow_productivity = false,
        allow_quality = false,
        can_set_quality = true,
        raise_on_crafted = true
    },
    {
        type = "recipe",
        name = "cc-proof-pack-rare-pod",
        categories = {"crafting"},
        enabled = true,
        hide_from_player_crafting = true,
        energy_required = 1,
        ingredients = {
            {
                type = "item",
                name = "cc-proof-empty-pod",
                amount = 1,
                quality_min = "rare",
                quality_max = "rare"
            },
            {
                type = "item",
                name = "raw-fish",
                amount = 10,
                quality_min = "normal",
                quality_max = "legendary"
            }
        },
        results = {
            {
                type = "item",
                name = "cc-proof-filled-pod-rare",
                amount = 1,
                quality_min = "rare",
                quality_max = "rare",
                affected_by_quality = false
            }
        },
        allow_productivity = false,
        allow_quality = false,
        can_set_quality = true,
        raise_on_crafted = true
    }
})
