-- Minimal historical prototype fixture, not an archived release.
-- Deliberately define only the OLD IDs, with no rename migrations.
local coldchain = mods.coldchainrework ~= nil

local function equipment(kind, base, name)
    local entity = table.deepcopy(assert(data.raw[kind][base]))
    entity.name = name
    entity.minable = {mining_time = 0.2, result = name}
    entity.next_upgrade = nil
    local item = table.deepcopy(assert(data.raw.item[base]))
    item.name = name
    item.place_result = name
    local recipe = {
        type = "recipe", name = name, enabled = false,
        ingredients = {{type = "item", name = "iron-plate", amount = 1}},
        results = {{type = "item", name = name, amount = 1}},
    }
    data:extend{entity, item, recipe}
end

local function technology(name, recipes)
    local tech = table.deepcopy(data.raw.technology.automation)
    tech.name = name
    tech.prerequisites = {}
    tech.effects = {}
    for _, recipe in ipairs(recipes) do
        tech.effects[#tech.effects + 1] = {type = "unlock-recipe", recipe = recipe}
    end
    data:extend{tech}
end

if coldchain then
    equipment("container", "steel-chest", "refrigerator")
    equipment("logistic-container", "passive-provider-chest", "logistic-refrigerator-passive-provider")
    equipment("logistic-container", "requester-chest", "logistic-refrigerator-requester")
    equipment("logistic-container", "buffer-chest", "logistic-refrigerator-buffer")
    equipment("container", "steel-chest", "preservation-warehouse")
    technology("refrigerator", {"refrigerator"})
    technology("logistic-refrigerator", {
        "logistic-refrigerator-passive-provider", "logistic-refrigerator-requester", "logistic-refrigerator-buffer",
    })
    technology("preservation-warehouse", {"preservation-warehouse"})
else
    equipment("inserter", "fast-inserter", "preservation-inserter")
    technology("preservation-inserter", {"preservation-inserter"})
    if mods["space-age"] then
        equipment("cargo-bay", "cargo-bay", "preservation-platform-warehouse")
        local tech = assert(data.raw.technology["space-platform"])
        tech.effects = tech.effects or {}
        tech.effects[#tech.effects + 1] = {
            type = "unlock-recipe", recipe = "preservation-platform-warehouse",
        }
    end
end
