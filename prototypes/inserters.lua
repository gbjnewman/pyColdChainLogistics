local apply_preservation_tint = require("prototypes.helpers").apply_preservation_tint

--[[ ------------------------- Preservation Inserters ------------------------- ]]--

-- Base preservation inserter (based on fast inserter)
local preservation_inserter = table.deepcopy(data.raw["inserter"]["fast-inserter"])
preservation_inserter.name = "preservation-fast-inserter"
preservation_inserter.minable.result = "preservation-fast-inserter"

-- Configure energy usage
preservation_inserter.energy_per_movement = "10kJ"
preservation_inserter.energy_per_rotation = "10kJ"
preservation_inserter.energy_source = {
  type = "electric",
  usage_priority = "secondary-input",
  drain = "0.5kW"
}

-- Apply preservation tint
apply_preservation_tint(preservation_inserter.platform_picture.sheet)
apply_preservation_tint(preservation_inserter.hand_base_picture)
apply_preservation_tint(preservation_inserter.hand_open_picture)
apply_preservation_tint(preservation_inserter.hand_closed_picture)
preservation_inserter.next_upgrade = "preservation-bulk-inserter"

-- Long-range preservation inserter (based on long-handed inserter)
local preservation_long_inserter = table.deepcopy(data.raw["inserter"]["long-handed-inserter"])
preservation_long_inserter.name = "preservation-long-inserter"
preservation_long_inserter.minable.result = "preservation-long-inserter"

-- Configure energy usage
preservation_long_inserter.energy_per_movement = "15kJ"
preservation_long_inserter.energy_per_rotation = "15kJ"
preservation_long_inserter.energy_source = {
  type = "electric",
  usage_priority = "secondary-input",
  drain = "0.7kW"
}

-- Apply preservation tint
apply_preservation_tint(preservation_long_inserter.platform_picture.sheet)
apply_preservation_tint(preservation_long_inserter.hand_base_picture)
apply_preservation_tint(preservation_long_inserter.hand_open_picture)
apply_preservation_tint(preservation_long_inserter.hand_closed_picture)

-- Stack preservation inserter (based on stack inserter)
local preservation_stack_inserter = table.deepcopy(data.raw["inserter"]["bulk-inserter"])
preservation_stack_inserter.name = "preservation-bulk-inserter"
preservation_stack_inserter.minable.result = "preservation-bulk-inserter"

-- Configure energy usage
preservation_stack_inserter.energy_per_movement = "25kJ"
preservation_stack_inserter.energy_per_rotation = "25kJ"
preservation_stack_inserter.energy_source = {
  type = "electric",
  usage_priority = "secondary-input",
  drain = "1kW"
}

-- Apply preservation tint
apply_preservation_tint(preservation_stack_inserter.platform_picture.sheet)
apply_preservation_tint(preservation_stack_inserter.hand_base_picture)
apply_preservation_tint(preservation_stack_inserter.hand_open_picture)
apply_preservation_tint(preservation_stack_inserter.hand_closed_picture)

if mods["space-age"] then
  preservation_stack_inserter.next_upgrade = "preservation-stack-inserter"
end

-- Bulk preservation inserter (based on stack inserter)
local preservation_bulk_inserter = nil
if mods["space-age"] then
  preservation_bulk_inserter = table.deepcopy(data.raw["inserter"]["stack-inserter"])
  preservation_bulk_inserter.name = "preservation-stack-inserter"
  preservation_bulk_inserter.minable.result = "preservation-stack-inserter"

  -- Configure energy usage
  preservation_bulk_inserter.energy_per_movement = "40kJ"
  preservation_bulk_inserter.energy_per_rotation = "40kJ"
  preservation_bulk_inserter.energy_source = {
    type = "electric",
    usage_priority = "secondary-input",
    drain = "2kW"
  }

  -- Apply preservation tint
  apply_preservation_tint(preservation_bulk_inserter.platform_picture.sheet)
  apply_preservation_tint(preservation_bulk_inserter.hand_base_picture)
  apply_preservation_tint(preservation_bulk_inserter.hand_open_picture)
  apply_preservation_tint(preservation_bulk_inserter.hand_closed_picture)
end

return {
  preservation_inserter,
  preservation_long_inserter,
  preservation_stack_inserter,
  preservation_bulk_inserter
}
