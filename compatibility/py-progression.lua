-- Full Pyanodons progression, after PyPostProcessing (and PyHardMode) have
-- finalized their technologies and recipes. Partial Py installations and
-- Space Age retain the original progression.
for _, mod in ipairs({
    "pycoalprocessing", "pyfusionenergy", "pyindustry", "pyrawores",
    "pypetroleumhandling", "pyhightech", "pyalienlife",
    "pyalternativeenergy", "pypostprocessing"
}) do
    if not mods[mod] then return end
end
if mods["space-age"] then return end

local tech = data.raw.technology
local recipes = data.raw.recipe

local function ingredients(name, items)
    local result = {}
    for _, item in ipairs(items) do
        result[#result + 1] = {type = "item", name = item[1], amount = item[2]}
    end
    recipes[name].ingredients = result
end

-- Derive science requirements from the final Py prerequisites, not vanilla
-- science names or a hard-coded list of packs. A tier reference is used only
-- for the fridge's deliberate Py1 research floor.
local function research(name, prerequisites, tier_reference)
    local technology = tech[name]
    local amounts, order, time = {}, {}, 0
    local function include(source)
        local unit = assert(tech[source].unit, "Missing research unit: " .. source)
        time = math.max(time, unit.time)
        for _, ingredient in ipairs(unit.ingredients) do
            local pack, amount = ingredient[1], ingredient[2]
            if not amounts[pack] then order[#order + 1] = pack end
            amounts[pack] = math.max(amounts[pack] or 0, amount)
        end
    end
    for _, prerequisite in ipairs(prerequisites) do include(prerequisite) end
    if tier_reference then include(tier_reference) end
    local packs = {}
    for _, pack in ipairs(order) do
        packs[#packs + 1] = {pack, amounts[pack]}
    end
    technology.prerequisites = prerequisites
    technology.unit.ingredients = packs
    technology.unit.time = time
end

-- Py1: a passive refrigerator need not require nuclear fuel or blue circuits.
ingredients("refrigerater", {
    {"steel-chest", 1}, {"engine-unit", 1},
    {"electronic-circuit", 2}, {"plastic-bar", 10}
})
research("refrigerater", {
    "steel-processing", "engine", "electronics", "plastics", "py-science-pack-1"
}, "railway")

-- The canonical preservation wagon follows the same thermal recipe in Py.
-- Its hidden legacy technology ID remains for P4 research migration.
ingredients("preservation-wagon", {
    {"cargo-wagon", 1}, {"cold-chain-cooling-unit-mk1", 8}
})
research("preservation-wagon", {"refrigerater", "railway"})

-- Logistic science: upgrade the corresponding ordinary logistic chest.
for _, kind in ipairs({"passive-provider", "requester", "buffer"}) do
    ingredients("logistic-refrigerater-" .. kind, {
        {kind .. "-chest", 1}, {"refrigerater", 1}, {"electronic-circuit", 2}
    })
end
research("logistic-refrigerater", {"refrigerater", "logistic-system"})

-- Inserter recipes are gated by their ordinary inserter recipe and
-- Thermal Engineering 1. The ordinary inserter technologies retain their
-- native Py progression; no parallel preservation-inserter research is added.

-- Py3: retain the existing powered, full-freeze warehouse recipe and its
-- substantial research cost, gated by the actual blue-circuit technology.
research("preservation-warehouse-tech", {
    "logistic-refrigerater", "advanced-circuit", "electric-engine",
    "concrete", "battery-mk01", "py-warehouse-research"
})
