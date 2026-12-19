local helpers = require("prototypes.helpers")
local logistic_fridge_types = helpers.logistic_fridge_types
local has_unloading_bay = helpers.has_unloading_bay
local apply_preservation_tint = helpers.apply_preservation_tint
local graphics = require("prototypes.thermal-graphics")
local portable_pod_config = require("shared.portable-pod-config")
local portable_pod_charge_ticks = mods["pccl-portable-pod-poc"]
  and portable_pod_config.test_charge_ticks or portable_pod_config.charge_ticks
local portable_pod_charge_energy = portable_pod_charge_ticks * portable_pod_config.energy_per_tick

-- Load mod settings
local settings = {
  small_chest_capacity = settings.startup["fridge-small-chest-capacity"].value,
  large_chest_capacity = settings.startup["fridge-large-chest-capacity"].value,
  power_consumption = settings.startup["fridge-power-consumption"].value,
  power_capacity = settings.startup["fridge-power-capacity"].value,
  platform_bonus_capacity = settings.startup["fridge-space-plantform-capacity"].value
}

--[[ ------------------------- Basic Refrigerator ------------------------- ]]--

local refrigerator = table.deepcopy(data.raw.container["steel-chest"])
refrigerator.type = "container"
refrigerator.name = "refrigerater"
refrigerator.icon = "__pyColdChainLogistics__/graphics/icons/refrigerator.png"
refrigerator.icon_size = 64
refrigerator.minable.result = "refrigerater"
refrigerator.order = "a[items]-c[refrigerater]"
refrigerator.picture = {
  layers = {
      {
          filename = "__pyColdChainLogistics__/graphics/hr-refrigerator.png",
          priority = "extra-high",
          width = 66,
          height = 74,
          shift = util.by_pixel(0, -2),
          scale = 0.5
      },
      {
          filename = "__pyColdChainLogistics__/graphics/hr-refrigerator-shadow.png",
          priority = "extra-high",
          width = 112,
          height = 46,
          shift = util.by_pixel(12, 4.5),
          draw_as_shadow = true,
          scale = 0.5
      }
  }
}
refrigerator.logistic_mode = nil
refrigerator.inventory_size = settings.small_chest_capacity
refrigerator.trash_inventory_size = nil


--[[ ------------------------- Logistic Fridges ------------------------- ]]--
local logistic_fridges = {}
for _, fridge_type in pairs(logistic_fridge_types) do
local logistic_fridge = table.deepcopy(refrigerator)
logistic_fridge.name = fridge_type.name
logistic_fridge.logistic_mode = fridge_type.logistic_mode
logistic_fridge.trash_inventory_size = fridge_type.trash_inventory_size
logistic_fridge.minable.result = fridge_type.name
logistic_fridge.icons = {
  {
    icon = "__pyColdChainLogistics__/graphics/icons/refrigerator.png",
    icon_size = 64,
    tint = fridge_type.color
  }
}
-- Apply tint to entity sprite
for _, sprite in pairs(logistic_fridge.picture.layers) do
  sprite.tint = fridge_type.color
end
logistic_fridge.type = fridge_type.type
table.insert(logistic_fridges, logistic_fridge)
end


--[[ ------------------------- Power Proxy ------------------------- ]]--

-- The warehouse's footprint, shared with the power proxy that lives inside it.
local warehouse_collision_box = {{-2.8, -2.8}, {2.8, 2.8}}

-- Create hidden power entity for warehouse power consumption
local power_proxy = table.deepcopy(data.raw["roboport"]["roboport"])
power_proxy.name = "warehouse-power-proxy"
power_proxy.icon = "__pyColdChainLogistics__/graphics/icons/preservation-warehouse.png"
power_proxy.icon_size = 256

-- Configure power settings
power_proxy.energy_source = {
  type = "electric",
  usage_priority = "secondary-input",
  input_flow_limit = (3 * settings.power_consumption).."MW",
  buffer_capacity = settings.power_capacity.."MJ"
}
power_proxy.recharge_minimum = (settings.power_capacity * 0.05).."MJ"
power_proxy.energy_usage = settings.power_consumption.."MW"

-- Disable all roboport functionality
power_proxy.charging_energy = "0W"
power_proxy.radar_range = 0
power_proxy.logistics_radius = 0
power_proxy.construction_radius = 0
power_proxy.robot_slots_count = 0
power_proxy.material_slots_count = 0
power_proxy.stationing_offset = {0, 0}
power_proxy.charging_offsets = {}

-- Remove all animations and visual elements
power_proxy.base = {
  filename = "__core__/graphics/empty.png",
  width = 1,
  height = 1
}
power_proxy.base_patch = nil
power_proxy.base_animation = nil
power_proxy.door_animation_up = nil
power_proxy.door_animation_down = nil
power_proxy.recharging_animation = nil
power_proxy.spawn_and_station_height = 0

-- Configure entity placement and interaction.
--
-- The proxy is copied from the roboport, and Space Age gives the roboport
-- heating_energy in its *data* stage - so the copy inherits it and the proxy is
-- a freezable entity. It is created at the warehouse's own position, i.e. dead
-- centre of a 6x6 building, and the engine heats an entity only when a heat
-- source's bounding box, grown by its heating_radius (1 tile for a heat pipe),
-- overlaps the target's *collision* box. A pipe laid against the warehouse
-- reaches 2.2 tiles in from the wall; a 0.6-tile box at the centre is 2.8 away,
-- so no reachable tile could ever heat it. On a freezing planet the warehouse
-- therefore read as "cold" for good - a demand the player had no way to meet,
-- however completely they ringed the building in heat pipes.
--
-- Giving the proxy the warehouse's own footprint makes a heat pipe laid against
-- any side of the building reach it, which is what the building looks like it
-- should need. The box is inert - collision_mask is empty, so it obstructs
-- nothing - and selection still uses selection_box, which stays small, so
-- clicks continue to land on the warehouse.
power_proxy.selection_box = {{-0.3, -0.3}, {0.3, 0.3}}
power_proxy.collision_box = warehouse_collision_box
power_proxy.collision_mask = {layers = {}}
power_proxy.flags = {
  "not-blueprintable",
  "not-deconstructable",
  "placeable-off-grid",
  "not-on-map",
  "not-repairable",
  "not-upgradable"
}
power_proxy.selection_priority = 1

-- Space Age mod compatibility
if mods["space-age"] then
  power_proxy.surface_conditions = {}
end


-- The packer uses a small hidden roboport buffer as a one-pod charger. Its
-- energy is transferred into the pod once a complete charge is available.
-- The buffer refills from the factory network after each charge; the pod has
-- no live electrical connection once it leaves the packer.
local portable_pod_power_proxy = table.deepcopy(power_proxy)
portable_pod_power_proxy.name = portable_pod_config.proxy_name
portable_pod_power_proxy.energy_source = {
  type = "electric",
  usage_priority = "secondary-input",
  input_flow_limit = portable_pod_config.charge_power_mw .. "MW",
  buffer_capacity = (portable_pod_charge_energy * 1.25) .. "J",
}
portable_pod_power_proxy.recharge_minimum = portable_pod_charge_energy .. "J"
portable_pod_power_proxy.energy_usage = "1W"
portable_pod_power_proxy.heating_energy = nil
portable_pod_power_proxy.heating_radius = nil
-- Keep the proxy's interaction footprint away from inserter drop positions.
-- It is hidden and collisionless; the packer remains the inserter target.
portable_pod_power_proxy.collision_box = {{-0.05, -0.05}, {0.05, 0.05}}
portable_pod_power_proxy.selection_box = {{-0.05, -0.05}, {0.05, 0.05}}
portable_pod_power_proxy.selection_priority = 0
portable_pod_power_proxy.render_recharge_icon = false

--[[ ------------------------- Preservation Warehouse ------------------------- ]]--

local warehouse = table.deepcopy(data.raw.container["steel-chest"])
warehouse.name = "preservation-warehouse"
warehouse.type = "container"

-- Basic properties
warehouse.flags = {"placeable-neutral", "placeable-player", "player-creation"}
warehouse.icon = nil
warehouse.icons = graphics.icons({
  icon = "__pyColdChainLogistics__/graphics/icons/preservation-warehouse.png",
  icon_size = 256,
}, 4)
warehouse.icon_size = nil
warehouse.minable = {mining_time = 6, result = "preservation-warehouse"}
warehouse.inventory_size = settings.large_chest_capacity
warehouse.corpse = "big-remnants"

-- Visual appearance
warehouse.picture = {
  layers = {
      {
          filename = "__pyColdChainLogistics__/graphics/preservation-warehouse-front.png",
          priority = "extra-high",
          width = 1024,
          height = 1024,
          shift = util.by_pixel(0, -30),
          scale = 0.25
      },
      {
          filename = "__pyColdChainLogistics__/graphics/preservation-warehouse-shadow.png",
          priority = "extra-high",
          width = 1024,
          height = 600,
          shift = util.by_pixel(64, 1.5),
          draw_as_shadow = true,
          scale = 0.31
      }
  }
}

-- Collision and selection properties
warehouse.collision_box = table.deepcopy(warehouse_collision_box)
warehouse.selection_box = {{-3, -2.8}, {3, 3}}
assert(graphics.add_building_tier_mark(warehouse, 4),
  "Could not add deep-freezing mark to preservation-warehouse")
warehouse.collision_mask = {
  layers = {
      item = true,
      object = true,
      player = true,
      water_tile = true
  }
}


--[[ ------------------------- Space Platform Warehouse ------------------------- ]]--

-- Create space platform warehouse (Space Age mod compatibility)
local space_warehouse = nil
if mods["space-age"] then
  -- Create entity from cargo bay base
  space_warehouse = table.deepcopy(data.raw["cargo-bay"]["cargo-bay"])
  space_warehouse.type = "cargo-bay"
  space_warehouse.name = "preservation-platform-warehouse"
  space_warehouse.icon = nil
  space_warehouse.icons = graphics.icons({
    icons = {{
      icon = data.raw["cargo-bay"]["cargo-bay"].icon,
      icon_size = data.raw["cargo-bay"]["cargo-bay"].icon_size,
      tint = {r=0.6, g=0.8, b=1.0, a=0.8},
    }},
  }, 4)

  -- Apply preservation tint to all graphics
  apply_preservation_tint(space_warehouse.graphics_set.picture)
  apply_preservation_tint(space_warehouse.graphics_set.connections)
  apply_preservation_tint(space_warehouse.platform_graphics_set.picture)
  apply_preservation_tint(space_warehouse.platform_graphics_set.connections)

  for _, hatch_def in pairs(space_warehouse.hatch_definitions) do
      apply_preservation_tint(hatch_def.hatch_graphics.layers)
  end

  -- Configure basic properties
  space_warehouse.minable = {mining_time = 8, result = "preservation-platform-warehouse"}
  space_warehouse.inventory_size_bonus = settings.platform_bonus_capacity
  space_warehouse.surface_conditions = {}
  assert(graphics.add_building_tier_mark(space_warehouse, 4),
    "Could not add deep-freezing mark to preservation-platform-warehouse")
end

--[[ ------------------------- Space Platform Unloading Bay ------------------------- ]]--

-- Create the unloading bay only when the required Space Age prototype exists.
local space_warehouse_unloading = nil
if has_unloading_bay then
  -- Create entity from cargo bay base
  space_warehouse_unloading = table.deepcopy(data.raw["cargo-bay"]["landing-pad-unloading-bay"])
  space_warehouse_unloading.type = "cargo-bay"
  space_warehouse_unloading.name = "preservation-platform-unloading-bay"
  space_warehouse_unloading.icon = nil
  space_warehouse_unloading.icons = graphics.icons({
    icons = {{
      icon = data.raw["cargo-bay"]["landing-pad-unloading-bay"].icon,
      icon_size = data.raw["cargo-bay"]["landing-pad-unloading-bay"].icon_size,
      tint = {r=0.6, g=0.8, b=1.0, a=0.8},
    }},
  }, 4)

  -- Apply preservation tint to all graphics
  apply_preservation_tint(space_warehouse_unloading.graphics_set.picture)
  apply_preservation_tint(space_warehouse_unloading.graphics_set.connections)

  --for _, hatch_def in pairs(space_warehouse_unloading.hatch_definitions) do
  --    apply_preservation_tint(hatch_def.hatch_graphics.layers)
  --end

  -- Configure basic properties
  space_warehouse_unloading.allow_unloading=true
  space_warehouse_unloading.minable = {mining_time = 8, result = "preservation-platform-unloading-bay"}
  space_warehouse_unloading.inventory_size_bonus = settings.platform_bonus_capacity
  space_warehouse_unloading.surface_conditions = {}
  assert(graphics.add_building_tier_mark(space_warehouse_unloading, 4),
    "Could not add deep-freezing mark to preservation-platform-unloading-bay")
end


--[[ ------------------------- Preservation Wagon ------------------------- ]]--

local preservation_wagon = table.deepcopy(data.raw["cargo-wagon"]["cargo-wagon"])
preservation_wagon.name = "preservation-wagon"
-- Preserve the established Base/Space Age wagon capacity. Full Py's final
-- compatibility pass deliberately replaces this with its adjusted base capacity.
preservation_wagon.inventory_size = 40
preservation_wagon.minable.result = "preservation-wagon"
preservation_wagon.color = {r=0.6, g=0.8, b=1.0, a=0.8}
preservation_wagon.allow_manual_color = false


--[[ ------------------------- Portable Cold-Chain Pods ------------------------- ]]--

local portable_pod_packer = table.deepcopy(data.raw.container["steel-chest"])
portable_pod_packer.name = "portable-pod-packer"
portable_pod_packer.icon = "__base__/graphics/icons/steel-chest.png"
portable_pod_packer.icon_size = 64
portable_pod_packer.picture = table.deepcopy(refrigerator.picture)
portable_pod_packer.inventory_size = 16
portable_pod_packer.inventory_type = "with_filters_and_bar"
portable_pod_packer.minable = {mining_time = 1, result = "portable-pod-packer"}
portable_pod_packer.order = "z[portable-pods]-a[packer]"
portable_pod_packer.fast_replaceable_group = nil
portable_pod_packer.rotatable = false

local portable_pod_unpacker = table.deepcopy(data.raw.container["steel-chest"])
portable_pod_unpacker.name = "portable-pod-unpacker"
portable_pod_unpacker.icon = "__base__/graphics/icons/steel-chest.png"
portable_pod_unpacker.icon_size = 64
portable_pod_unpacker.picture = table.deepcopy(refrigerator.picture)
portable_pod_unpacker.inventory_size = 1
portable_pod_unpacker.inventory_type = "with_filters_and_bar"
portable_pod_unpacker.minable = {mining_time = 1, result = "portable-pod-unpacker"}
portable_pod_unpacker.order = "z[portable-pods]-b[unpacker]"
portable_pod_unpacker.fast_replaceable_group = nil
portable_pod_unpacker.rotatable = false

local portable_pod_output_port = table.deepcopy(data.raw.container["steel-chest"])
portable_pod_output_port.name = "portable-pod-output-port"
portable_pod_output_port.icon = "__base__/graphics/icons/steel-chest.png"
portable_pod_output_port.icon_size = 64
portable_pod_output_port.picture = table.deepcopy(data.raw.container["steel-chest"].picture)
portable_pod_output_port.inventory_size = 16
portable_pod_output_port.inventory_type = "with_filters_and_bar"
portable_pod_output_port.minable = nil
portable_pod_output_port.fast_replaceable_group = nil
portable_pod_output_port.rotatable = false
portable_pod_output_port.flags = {
  "placeable-neutral", "placeable-off-grid", "not-blueprintable",
  "not-deconstructable", "not-repairable", "not-upgradable",
}

local storage = {}

function storage.register(inserters)
  data:extend({
    refrigerator,
    power_proxy,
    portable_pod_power_proxy,
    warehouse,
    preservation_wagon,
    table.unpack(inserters)
  })
  data:extend({
    portable_pod_packer,
    portable_pod_unpacker,
    portable_pod_output_port,
  })



  -- Register logistic fridge entities
  for _, logistic_fridge in pairs(logistic_fridges) do
    data:extend({logistic_fridge})
  end

  -- Register space platform warehouse if mod is present
  if space_warehouse then
    data:extend({space_warehouse})
    if has_unloading_bay then
      data:extend({space_warehouse_unloading})
    end

  end
end

return storage
