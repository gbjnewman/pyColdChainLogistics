-- Shared definitions for the ordinary data-stage prototypes.
local helpers = {}

local logistic_fridge_types = {
{name = "logistic-refrigerater-passive-provider", color = {r=0.8, g=0.2, b=0.2}, logistic_mode = "passive-provider", type = "logistic-container", trash_inventory_size = 0},
{name = "logistic-refrigerater-requester", color = {r=0.2, g=0.2, b=0.8}, logistic_mode = "requester", type = "logistic-container", trash_inventory_size = 10},
{name = "logistic-refrigerater-buffer", color = {r=0.2, g=0.8, b=0.2}, logistic_mode = "buffer", type = "logistic-container", trash_inventory_size = 10}
}

-- Check the prototype itself rather than assuming every Space Age-compatible
-- mod set provides it; the rest of the mod does not depend on this entity.
local has_unloading_bay = mods["space-age"]
  and data.raw["cargo-bay"]
  and data.raw["cargo-bay"]["landing-pad-unloading-bay"] ~= nil

-- Helper function to recursively apply preservation tint to sprite structures
local function apply_preservation_tint(obj)
  local tint = {r=0.6, g=0.8, b=1.0, a=1.0}

  if type(obj) ~= "table" then return end

  -- Handle sprite-like objects (with filename/tint properties)
  if obj.filename then
      obj.tint = tint
      return
  end

  -- Handle layers property specifically
  if obj.layers then
      for _, layer in pairs(obj.layers) do
          apply_preservation_tint(layer)
      end
  end

  -- Recursively process all table values
  for _, value in pairs(obj) do
      if type(value) == "table" then
          apply_preservation_tint(value)
      end
  end
end

helpers.logistic_fridge_types = logistic_fridge_types
helpers.has_unloading_bay = has_unloading_bay
helpers.apply_preservation_tint = apply_preservation_tint

return helpers
