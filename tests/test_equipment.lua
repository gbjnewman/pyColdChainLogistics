local function deepcopy(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, child in pairs(value) do
        copy[deepcopy(key, seen)] = deepcopy(child, seen)
    end
    return copy
end

table.deepcopy = deepcopy

local raw = {
    item = {},
    ["item-with-tags"] = {},
    container = {},
    inserter = {},
    ["assembling-machine"] = {},
    technology = {},
    ["item-subgroup"] = {},
    recipe = {}
}

data = {raw = raw}
function data:extend(prototypes)
    for _, prototype in ipairs(prototypes) do
        local collection = self.raw[prototype.type]
        if not collection then
            collection = {}
            self.raw[prototype.type] = collection
        end
        assert(collection[prototype.name] == nil,
            "duplicate test prototype: " .. prototype.type .. "/" .. prototype.name)
        collection[prototype.name] = prototype
    end
end

log = function() end

local item_names = {
    "small-parts-01", "inductor1", "ceramic", "copper-plate",
    "steel-plate", "electronic-circuit", "capacitor1", "copper-cable",
    "iron-gear-wheel", "steel-chest", "assembling-machine-1", "burner-inserter",
    "automation-science-pack", "py-science-pack-1",
    "py-shed-basic", "py-storehouse-basic", "py-warehouse-basic",
    "cc-packer", "cc-unpacker",
    "inserter", "long-handed-inserter", "fast-inserter",
    "bulk-inserter", "py-stack-inserter"
}

for _, name in ipairs(item_names) do
    raw.item[name] = {
        type = "item",
        name = name,
        icon = "__base__/graphics/icons/iron-plate.png",
        icon_size = 64,
        subgroup = "intermediate-product",
        order = "a",
        stack_size = 100
    }
end

for name, inventory_size in pairs({
    ["py-shed-basic"] = 75,
    ["py-storehouse-basic"] = 150,
    ["py-warehouse-basic"] = 450
}) do
    raw.container[name] = {
        type = "container",
        name = name,
        inventory_size = inventory_size,
        minable = {mining_time = 2, result = name},
        fast_replaceable_group = "py-storage"
    }
end

for _, name in ipairs({
    "inserter", "long-handed-inserter", "fast-inserter",
    "bulk-inserter", "py-stack-inserter"
}) do
    raw.inserter[name] = {
        type = "inserter",
        name = name,
        rotation_speed = 0.1,
        energy_source = {type = "electric", drain = "1kW"},
        minable = {mining_time = 0.2, result = name},
        fast_replaceable_group = "inserter",
        next_upgrade = "fast-inserter"
    }
end

for _, name in ipairs({"cc-packer", "cc-unpacker"}) do
    raw["assembling-machine"][name] = {
        type = "assembling-machine",
        name = name
    }
end

raw["item-with-tags"]["cc-empty-pod"] = {
    type = "item-with-tags",
    name = "cc-empty-pod",
    stack_size = 1
}

local function technology(name, count, time)
    return {
        type = "technology",
        name = name,
        icon = "__base__/graphics/technology/electronics.png",
        icon_size = 256,
        prerequisites = {},
        effects = {},
        unit = {
            count = count,
            time = time,
            ingredients = {{"automation-science-pack", 1}}
        }
    }
end

raw.technology.ceramic = technology("ceramic", 50, 30)
raw.technology.electronics = technology("electronics", 100, 30)
raw.technology["py-warehouse-research"] = technology("py-warehouse-research", 40, 20)
raw.technology["py-science-pack-1"] = technology("py-science-pack-1", 100, 50)

require("prototypes.equipment")

local function ingredient_amount(recipe_name, item_name)
    local prototype = assert(raw.recipe[recipe_name], "missing recipe " .. recipe_name)
    for _, ingredient in ipairs(prototype.ingredients) do
        if ingredient.name == item_name then
            return ingredient.amount
        end
    end
    return nil
end

local function has_unlock(technology_name, recipe_name)
    local prototype = assert(raw.technology[technology_name], "missing technology " .. technology_name)
    for _, effect in ipairs(prototype.effects) do
        if effect.type == "unlock-recipe" and effect.recipe == recipe_name then
            return true
        end
    end
    return false
end

assert(raw.item["cc-cooling-unit"], "Cooling Unit item was not created")
assert(raw.recipe["cc-cooling-unit"], "Cooling Unit recipe was not created")
assert(ingredient_amount("cc-cooling-unit", "small-parts-01") == 2)
assert(ingredient_amount("cc-cooling-unit", "inductor1") == 1)
assert(ingredient_amount("cc-cooling-unit", "ceramic") == 2)
assert(ingredient_amount("cc-cooling-unit", "copper-plate") == 4)
assert(raw.recipe["cc-cooling-unit"].energy_required == 5)

assert(raw.container["cc-refrigerated-shed"].inventory_size == 75)
assert(raw.container["cc-refrigerated-shed"].minable.result == "cc-refrigerated-shed")
assert(raw.container["cc-refrigerated-storehouse"].inventory_size == 150)
assert(raw.container["cc-freezer-warehouse"].inventory_size == 450)
assert(ingredient_amount("cc-refrigerated-shed", "cc-cooling-unit") == 1)
assert(ingredient_amount("cc-refrigerated-storehouse", "cc-cooling-unit") == 2)
assert(ingredient_amount("cc-freezer-warehouse", "cc-cooling-unit") == 4)

assert(raw.inserter["cc-inserter"].rotation_speed == raw.inserter.inserter.rotation_speed)
assert(raw.inserter["cc-fast-inserter"].energy_source.drain == raw.inserter["fast-inserter"].energy_source.drain)
assert(raw.inserter["cc-py-stack-inserter"], "Py stack inserter counterpart missing")
assert(raw.inserter["cc-burner-inserter"] == nil, "burner inserter counterpart must not be created")
assert(ingredient_amount("cc-fast-inserter", "cc-cooling-unit") == 1)

assert(ingredient_amount("cc-empty-pod", "cc-cooling-unit") == 1)
assert(ingredient_amount("cc-packer", "burner-inserter") == 2)
assert(ingredient_amount("cc-packer", "cc-cooling-unit") == 1)
assert(ingredient_amount("cc-unpacker", "burner-inserter") == 2)
assert(ingredient_amount("cc-unpacker", "cc-cooling-unit") == 1)

local thermal = raw.technology["cc-thermal-engineering"]
assert(thermal.prerequisites[1] == "ceramic")
assert(thermal.prerequisites[2] == "electronics")
assert(thermal.prerequisites[3] == "py-warehouse-research")
assert(#thermal.unit.ingredients == 1)
assert(thermal.unit.ingredients[1][1] == "automation-science-pack")
assert(has_unlock("cc-thermal-engineering", "cc-cooling-unit"))
assert(has_unlock("cc-thermal-engineering", "cc-refrigerated-shed"))
assert(has_unlock("cc-thermal-engineering", "cc-inserter"))

local cryogenic = raw.technology["cc-cryogenic-engineering"]
assert(cryogenic.prerequisites[1] == "cc-thermal-engineering")
assert(cryogenic.prerequisites[2] == "py-science-pack-1")
assert(#cryogenic.unit.ingredients == 2)
assert(cryogenic.unit.ingredients[1][1] == "automation-science-pack")
assert(cryogenic.unit.ingredients[2][1] == "py-science-pack-1")
assert(has_unlock("cc-cryogenic-engineering", "cc-freezer-warehouse"))
assert(has_unlock("cc-cryogenic-engineering", "cc-empty-pod"))
assert(has_unlock("cc-cryogenic-engineering", "cc-packer"))
assert(has_unlock("cc-cryogenic-engineering", "cc-unpacker"))

assert(raw.recipe["cc-pack-normal-fish"] == nil,
    "cargo-specific full-load recipes are deliberately outside this block")

print("Equipment prototype generation tests passed.")
