local has_unloading_bay = require("prototypes.helpers").has_unloading_bay
local preservation_wagon = data.raw["cargo-wagon"]["preservation-wagon"]

local ingredLR = mods["space-age"] and {
  {"automation-science-pack", 1},
  {"logistic-science-pack", 1},
  {"chemical-science-pack", 1},
  {"production-science-pack", 1},
  {"agricultural-science-pack", 1}
} or {
  {"automation-science-pack", 1},
  {"logistic-science-pack", 1},
  {"chemical-science-pack", 1},
  {"production-science-pack", 1},
}

local ingredPW = mods["space-age"] and {
  {"automation-science-pack", 1},
  {"logistic-science-pack", 1},
  {"chemical-science-pack", 1},
  {"production-science-pack", 1},
  {"utility-science-pack", 1},
  {"space-science-pack", 1},
  {"metallurgic-science-pack", 1},
  {"agricultural-science-pack", 1},
  {"electromagnetic-science-pack", 1},
  {"cryogenic-science-pack", 1}
} or {
  {"automation-science-pack", 1},
  {"logistic-science-pack", 1},
  {"chemical-science-pack", 1},
  {"production-science-pack", 1},
  {"utility-science-pack", 1},
  {"space-science-pack", 1},
}

-- The stack preservation inserter only exists when Space Age provides the
-- stack-inserter it is based on
local inserter_unlocks = {
  {type = "unlock-recipe", recipe = "preservation-fast-inserter"},
  {type = "unlock-recipe", recipe = "preservation-long-inserter"},
  {type = "unlock-recipe", recipe = "preservation-bulk-inserter"}
}
if mods["space-age"] then
  table.insert(inserter_unlocks, {type = "unlock-recipe", recipe = "preservation-stack-inserter"})
end

local technologies = {
  -- Basic refrigerator
  {
      type = "technology",
      name = "refrigerater",
      icons = {{
          icon = "__pyColdChainLogistics__/graphics/icons/refrigerator.png",
          icon_size = 64
      }},
      prerequisites = {"electric-engine", "processing-unit", "plastics"},
      effects = {
          {type = "unlock-recipe", recipe = "refrigerater"}
      },
      unit = {
          count = 50,
          ingredients = {
              {"automation-science-pack", 1},
              {"logistic-science-pack", 1}
          },
          time = 30
      }
  },

  -- Logistic refrigerator
  {
      type = "technology",
      name = "logistic-refrigerater",
      icon = "__pyColdChainLogistics__/graphics/icons/refrigerator.png",
      icon_size = 64,
      prerequisites = {"refrigerater", "logistic-system"},
      effects = {
          {type = "unlock-recipe", recipe = "logistic-refrigerater-passive-provider"},
          {type = "unlock-recipe", recipe = "logistic-refrigerater-requester"},
          {type = "unlock-recipe", recipe = "logistic-refrigerater-buffer"}
      },
      unit = {
          count = 200,
          ingredients = ingredLR,
          time = 30
      }
  },

  -- Preservation warehouse
  {
      type = "technology",
      name = "preservation-warehouse-tech",
      icon = "__pyColdChainLogistics__/graphics/icons/preservation-warehouse.png",
      icon_size = 256,
      prerequisites = {"logistic-refrigerater"},
      unit = {
          count = 1500,
          ingredients = ingredPW,
          time = 60
      },
      effects = {
          {type = "unlock-recipe", recipe = "preservation-warehouse"}
      }
  },

  -- Preservation wagon
  {
      type = "technology",
      name = "preservation-wagon",
      icons = {{
          icon = preservation_wagon.icon,
          icon_size = preservation_wagon.icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8},
      }},
      prerequisites = {"railway", "refrigerater"},
      effects = {
          {type = "unlock-recipe", recipe = "preservation-wagon"}
      },
      unit = {
          count = 100,
          ingredients = {
              {"automation-science-pack", 1},
              {"logistic-science-pack", 1},
              {"chemical-science-pack", 1},
              {"production-science-pack", 1}
          },
          time = 30
      }
  },

  -- Historical preservation-inserter research ID. The retirement pass hides
  -- this technology; current inserter recipes use Thermal Engineering.
  {
      type = "technology",
      name = "preservation-fast-inserter",
      icon_size = 256,
      icon_mipmaps = 4,
      icons = {{
          icon = data.raw["inserter"]["inserter"].icon,
          icon_size = data.raw["inserter"]["inserter"].icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8}
      }},
      prerequisites = {"logistics", "refrigerater"},
      unit = {
          count = 50,
          ingredients = {
              {"automation-science-pack", 1},
              {"logistic-science-pack", 1}
          },
          time = 30
      },
      effects = inserter_unlocks,
      order = "a-d-a"
  }
}

-- Preservation platform-cargo-bay
if mods["space-age"] then
  local platform_warehouse_unlocks = {
      {type = "unlock-recipe", recipe = "preservation-platform-warehouse"}
  }
  if has_unloading_bay then
      table.insert(platform_warehouse_unlocks,
          {type = "unlock-recipe", recipe = "preservation-platform-unloading-bay"})
  end
  table.insert(technologies, {
      type = "technology",
      name = "preservation-platform-warehouse",
      icons = {{
          icon = data.raw["cargo-bay"]["cargo-bay"].icon,
          icon_size = data.raw["cargo-bay"]["cargo-bay"].icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8},
      }},
      icon_size = 256,
      prerequisites = {"preservation-warehouse-tech"},
      unit = {
          count = 1500,
          ingredients = ingredPW,
          time = 60
      },
      effects = platform_warehouse_unlocks
  })
end

data:extend(technologies)
