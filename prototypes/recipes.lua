local helpers = require("prototypes.helpers")
local logistic_fridge_types = helpers.logistic_fridge_types
local has_unloading_bay = helpers.has_unloading_bay

-- Determine energy cell type based on available mods.
-- The Tiberium mod's internal name is "Factorio-Tiberium"; the old spelling
-- ("Tirberium") never matched, so this substitution has never happened for
-- anyone. info.json carries a hidden optional dependency on it so its items are
-- defined by the time this runs; the data.raw check keeps us on the vanilla
-- cell rather than referencing an item that is not there, should a version of
-- that mod ever not ship it.
local energy_cell = "uranium-fuel-cell"
if mods["Factorio-Tiberium"] and data.raw.item["tiberium-fuel-cell"] then
  energy_cell = "tiberium-fuel-cell"
end

local recipes = {
  -- Basic refrigerator
  {
      type = "recipe",
      name = "refrigerater",
      enabled = false,
      ingredients = {
          {type = "item", name = "steel-chest", amount = 1},
          {type = "item", name = "electric-engine-unit", amount = 1},
          {type = "item", name = "processing-unit", amount = 1},
          {type = "item", name = energy_cell, amount = 1},
          {type = "item", name = "plastic-bar", amount = 10}
      },
      results = {{type = "item", name = "refrigerater", amount = 1}}
  },

  -- Preservation warehouse
  {
      type = "recipe",
      name = "preservation-warehouse",
      enabled = false,
      ingredients = {
          {type = "item", name = "concrete", amount = 200},
          {type = "item", name = "plastic-bar", amount = 100},
          {type = "item", name = "steel-plate", amount = 50},
          {type = "item", name = "battery", amount = 50},
          {type = "item", name = "processing-unit", amount = 10},
          {type = "item", name = "electric-engine-unit", amount = 5}
      },
      results = {{type = "item", name = "preservation-warehouse", amount = 1}}
  },

  -- Canonical preservation wagon. Thermal research and the native cargo-wagon
  -- recipe are both required; the runtime applies those two unlock gates.
  {
      type = "recipe",
      name = "preservation-wagon",
      enabled = false,
      alternative_unlock_methods = {"cold-chain-refrigeration-mk1"},
      ingredients = {
          {type = "item", name = "cargo-wagon", amount = 1},
          {type = "item", name = "cold-chain-cooling-unit-mk1", amount = 8}
      },
      results = {{type = "item", name = "preservation-wagon", amount = 1}}
  },

  -- Basic preservation inserter
  {
      type = "recipe",
      name = "preservation-fast-inserter",
      enabled = false,
      ingredients = {
          {type = "item", name = "fast-inserter", amount = 1},
          {type = "item", name = "electronic-circuit", amount = 2},
          {type = "item", name = "cold-chain-cooling-unit-mk1", amount = 1}
      },
      results = {{type = "item", name = "preservation-fast-inserter", amount = 1}}
  },

  -- Long-range preservation inserter
  {
      type = "recipe",
      name = "preservation-long-inserter",
      enabled = false,
      ingredients = {
          {type = "item", name = "long-handed-inserter", amount = 1},
          {type = "item", name = "electronic-circuit", amount = 3},
          {type = "item", name = "cold-chain-cooling-unit-mk1", amount = 1}
      },
      results = {{type = "item", name = "preservation-long-inserter", amount = 1}}
  },

  -- Stack preservation inserter
  {
      type = "recipe",
      name = "preservation-bulk-inserter",
      enabled = false,
      ingredients = {
          {type = "item", name = "bulk-inserter", amount = 1},
          {type = "item", name = "advanced-circuit", amount = 2},
          {type = "item", name = "cold-chain-cooling-unit-mk1", amount = 2}
      },
      results = {{type = "item", name = "preservation-bulk-inserter", amount = 1}}
  },

}

-- Add logistic fridge recipes
for _, fridge_type in pairs(logistic_fridge_types) do
  table.insert(recipes, {
      type = "recipe",
      name = fridge_type.name,
      enabled = false,
      ingredients = {
          {type = "item", name = "refrigerater", amount = 1},
          {type = "item", name = "processing-unit", amount = 1},
          {type = "item", name = "advanced-circuit", amount = 2}
      },
      results = {{type = "item", name = fridge_type.name, amount = 1}}
  })
end

-- Add space platform warehouse recipe if mod is present
if mods["space-age"] then
  table.insert(recipes, {
      type = "recipe",
      name = "preservation-platform-warehouse",
      enabled = false,
      ingredients = {
          {type = "item", name = "preservation-warehouse", amount = 1},
          {type = "item", name = "cargo-bay", amount = 1}
      },
      results = {{type = "item", name = "preservation-platform-warehouse", amount = 1}}
  })
  table.insert(recipes, {
      type = "recipe",
      name = "preservation-stack-inserter",
      enabled = false,
      ingredients = {
          {type = "item", name = "stack-inserter", amount = 1},
          {type = "item", name = "advanced-circuit", amount = 4},
          {type = "item", name = "processing-unit", amount = 1},
          {type = "item", name = "cold-chain-cooling-unit-mk1", amount = 4}
      },
      results = {{type = "item", name = "preservation-stack-inserter", amount = 1}}
  })
  if has_unloading_bay then
  table.insert(recipes, {
      type = "recipe",
      name = "preservation-platform-unloading-bay",
      enabled = false,
      ingredients = {
          {type = "item", name = "preservation-warehouse", amount = 1},
          {type = "item", name = "landing-pad-unloading-bay", amount = 1}
      },
      results = {{type = "item", name = "preservation-platform-unloading-bay", amount = 1}}
  })
  end
end


-- Portable cold-chain logistics. Technology and final balance are deferred.
table.insert(recipes, {
  type = "recipe",
  name = "portable-cold-chain-pod",
  enabled = false,
  energy_required = 10,
  ingredients = {
    {type = "item", name = "steel-plate", amount = 4},
    {type = "item", name = "plastic-bar", amount = 4},
    {type = "item", name = "battery", amount = 1},
    {type = "item", name = "electronic-circuit", amount = 1},
  },
  results = {{type = "item", name = "portable-cold-chain-pod", amount = 1}},
})
table.insert(recipes, {
  type = "recipe",
  name = "portable-pod-packer",
  enabled = false,
  energy_required = 10,
  ingredients = {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "refrigerater", amount = 1},
    {type = "item", name = "processing-unit", amount = 2},
    {type = "item", name = "electric-engine-unit", amount = 1},
  },
  results = {{type = "item", name = "portable-pod-packer", amount = 1}},
})
table.insert(recipes, {
  type = "recipe",
  name = "portable-pod-unpacker",
  enabled = false,
  energy_required = 10,
  ingredients = {
    {type = "item", name = "steel-chest", amount = 1},
    {type = "item", name = "refrigerater", amount = 1},
    {type = "item", name = "processing-unit", amount = 2},
    {type = "item", name = "electric-engine-unit", amount = 1},
  },
  results = {{type = "item", name = "portable-pod-unpacker", amount = 1}},
})

data:extend(recipes)
