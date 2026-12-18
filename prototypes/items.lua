local helpers = require("prototypes.helpers")
local logistic_fridge_types = helpers.logistic_fridge_types
local has_unloading_bay = helpers.has_unloading_bay
local graphics = require("prototypes.thermal-graphics")
local preservation_wagon = data.raw["cargo-wagon"]["preservation-wagon"]

local items = {
  -- Basic refrigerator
  {
      type = "item",
      name = "refrigerater",
      icon = "__pyColdChainLogistics__/graphics/icons/refrigerator.png",
      icon_size = 64,
      subgroup = "storage",
      order = "a[items]-d[refrigerater]",
      place_result = "refrigerater",
      stack_size = 50
  },

  -- Preservation warehouse
  {
      type = "item",
      name = "preservation-warehouse",
      icons = graphics.icons({
          icon = "__pyColdChainLogistics__/graphics/icons/preservation-warehouse.png",
          icon_size = 256,
      }, 4),
      subgroup = "storage",
      order = "a[items]-e[preservation-warehouse]",
      place_result = "preservation-warehouse",
      stack_size = 10
  },

  -- Preservation wagon
  {
      type = "item",
      name = "preservation-wagon",
      icons = {{
          icon = preservation_wagon.icon,
          icon_size = preservation_wagon.icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8},
      }},
      subgroup = "train-transport",
      order = "d[items]-d[preservation-wagon]",
      place_result = "preservation-wagon",
      stack_size = 5
  },

  -- Basic preservation inserter
  {
      type = "item",
      name = "preservation-fast-inserter",
      icons = {{
          icon = data.raw["inserter"]["fast-inserter"].icon,
          icon_size = data.raw["inserter"]["fast-inserter"].icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8}
      }},
      subgroup = "inserter",
      order = "d[preservation]-a[preservation-fast-inserter]",
      place_result = "preservation-fast-inserter",
      stack_size = 50
  },

  -- Long-range preservation inserter
  {
      type = "item",
      name = "preservation-long-inserter",
      icons = {{
          icon = data.raw["inserter"]["long-handed-inserter"].icon,
          icon_size = data.raw["inserter"]["long-handed-inserter"].icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8}
      }},
      subgroup = "inserter",
      order = "d[preservation]-b[preservation-long-inserter]",
      place_result = "preservation-long-inserter",
      stack_size = 50
  },

  -- Bulk preservation inserter
  {
      type = "item",
      name = "preservation-bulk-inserter",
      icons = {{
          icon = data.raw["inserter"]["bulk-inserter"].icon,
          icon_size = data.raw["inserter"]["bulk-inserter"].icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8}
      }},
      subgroup = "inserter",
      order = "d[preservation]-c[preservation-bulk-inserter]",
      place_result = "preservation-bulk-inserter",
      stack_size = 50
  },
}

-- Add logistic fridge items
for _, fridge_type in pairs(logistic_fridge_types) do
  table.insert(items, {
      type = "item",
      name = fridge_type.name,
      icons = {
          {
              icon = "__pyColdChainLogistics__/graphics/icons/refrigerator.png",
              icon_size = 64,
              tint = fridge_type.color
          }
      },
      subgroup = "storage",
      order = "a[items]-d[" .. fridge_type.name .. "]",
      place_result = fridge_type.name,
      stack_size = 50
  })
end

-- Add space platform warehouse item if mod is present
if mods["space-age"] then
  table.insert(items, {
      type = "item",
      name = "preservation-platform-warehouse",
      icons = graphics.icons({
          icons = {{
              icon = data.raw["cargo-bay"]["cargo-bay"].icon,
              icon_size = data.raw["cargo-bay"]["cargo-bay"].icon_size,
              tint = {r=0.6, g=0.8, b=1.0, a=0.8},
          }},
      }, 4),
      group = "space" ,
      subgroup = "space-platform",
      order = "c[items]-c[preservation-platform-warehouse]",
      place_result = "preservation-platform-warehouse",
      stack_size = 10
  })
  table.insert(items, {
      type = "item",
      name = "preservation-stack-inserter",
      icons = {{
          icon = data.raw["inserter"]["stack-inserter"].icon,
          icon_size = data.raw["inserter"]["stack-inserter"].icon_size,
          tint = {r=0.6, g=0.8, b=1.0, a=0.8}
      }},
      subgroup = "inserter",
      order = "d[preservation]-d[preservation-stack-inserter]",
      place_result = "preservation-stack-inserter",
      stack_size = 50
  })
    if has_unloading_bay then
    table.insert(items, {
      type = "item",
      name = "preservation-platform-unloading-bay",
      icons = graphics.icons({
          icons = {{
              icon = data.raw["cargo-bay"]["landing-pad-unloading-bay"].icon,
              icon_size = data.raw["cargo-bay"]["landing-pad-unloading-bay"].icon_size,
              tint = {r=0.6, g=0.8, b=1.0, a=0.8},
          }},
      }, 4),
      group = "space",
      subgroup = "space-platform",
      order = "d[items]-d[landing-pad-unloading-bay]",
      place_result = "preservation-platform-unloading-bay",
      stack_size = 10
  })
    end
end


-- Portable cold-chain logistics
table.insert(items, {
  type = "item",
  name = "portable-cold-chain-shell",
  icon = "__base__/graphics/icons/steel-chest.png",
  icon_size = 64,
  subgroup = "intermediate-product",
  order = "z[portable-pods]-a[shell]",
  stack_size = 50,
})
table.insert(items, {
  type = "item-with-inventory",
  name = "portable-cold-chain-pod",
  icon = "__base__/graphics/icons/steel-chest.png",
  icon_size = 64,
  subgroup = "intermediate-product",
  order = "z[portable-pods]-b[loaded]",
  stack_size = 1,
  inventory_size = 15,
  weight = 100,
})
table.insert(items, {
  type = "item",
  name = "portable-pod-packer",
  icon = "__base__/graphics/icons/steel-chest.png",
  icon_size = 64,
  subgroup = "storage",
  order = "z[portable-pods]-a[packer]",
  place_result = "portable-pod-packer",
  stack_size = 10,
})
table.insert(items, {
  type = "item",
  name = "portable-pod-unpacker",
  icon = "__base__/graphics/icons/steel-chest.png",
  icon_size = 64,
  subgroup = "storage",
  order = "z[portable-pods]-b[unpacker]",
  place_result = "portable-pod-unpacker",
  stack_size = 10,
})

data:extend(items)
