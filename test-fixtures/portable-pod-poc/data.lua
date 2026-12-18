-- Test-only prototypes for the native item-with-inventory feasibility probe.
-- This fixture is installed only by scripts/probe_portable_pod.sh.
local pod = table.deepcopy(assert(
    data.raw["item-with-inventory"]["portable-cold-chain-pod"],
    "The production portable pod prototype is missing"))
pod.name = "pccl-poc-loaded-pod"
pod.subgroup = "storage"
pod.order = "z[pccl]-portable-pod-poc"
pod.stack_size = 1
pod.inventory_size = 4

local spoilable = table.deepcopy(data.raw.item["iron-plate"])
spoilable.name = "pccl-poc-spoilable"
spoilable.icon = "__base__/graphics/icons/iron-plate.png"
spoilable.icon_size = 64
spoilable.spoil_ticks = 3600
spoilable.spoil_result = "iron-plate"
spoilable.hidden = false
spoilable.order = "z[pccl]-portable-pod-poc"

-- The rocket probe needs a long-lived perishable so its spoil metadata stays unchanged throughout transit.
local rocket_spoilable = table.deepcopy(spoilable)
rocket_spoilable.name = "pccl-poc-rocket-spoilable"
rocket_spoilable.order = "z[pccl]-portable-pod-rocket-poc"
rocket_spoilable.spoil_ticks = 200000
rocket_spoilable.weight = 1000

-- A zero-weight, test-only item used to allocate dynamic rocket payload slots.
-- It is swapped out for the real loaded pod before launch.
local rocket_slot = table.deepcopy(data.raw.item["iron-plate"])
rocket_slot.name = "pccl-poc-rocket-slot"
rocket_slot.order = "z[pccl]-rocket-slot"
rocket_slot.stack_size = 1
rocket_slot.weight = 0
rocket_slot.hidden = true

local single_slot_source = table.deepcopy(data.raw.container["steel-chest"])
single_slot_source.name = "pccl-poc-single-slot-chest"
single_slot_source.icon = "__base__/graphics/icons/steel-chest.png"
single_slot_source.icon_size = 64
single_slot_source.inventory_size = 1
single_slot_source.inventory_type = "with_filters_and_bar"
single_slot_source.minable = nil
single_slot_source.fast_replaceable_group = nil
single_slot_source.rotatable = false
single_slot_source.flags = {
    "placeable-neutral", "placeable-off-grid",
    "not-blueprintable", "not-deconstructable",
}

local rocket_silo = table.deepcopy(assert(
    data.raw["rocket-silo"]["rocket-silo"],
    "Space Age rocket silo prototype is missing"))
rocket_silo.name = "pccl-poc-rocket-silo"
rocket_silo.launch_to_space_platforms = true
rocket_silo.lift_weight = 300
rocket_silo.energy_source = {type = "void"}
rocket_silo.energy_usage = "1W"
rocket_silo.active_energy_usage = "1W"
rocket_silo.minable = nil
rocket_silo.fast_replaceable_group = nil

data:extend({pod, spoilable, rocket_spoilable, rocket_slot, single_slot_source, rocket_silo})
