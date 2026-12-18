-- Test-only prototypes for the native item-with-inventory feasibility probe.
-- This fixture is installed only by scripts/probe_portable_pod.sh.
local pod = {
    type = "item-with-inventory",
    name = "pccl-poc-loaded-pod",
    icon = "__base__/graphics/icons/steel-chest.png",
    icon_size = 64,
    subgroup = "storage",
    order = "z[pccl]-portable-pod-poc",
    stack_size = 1,
    inventory_size = 4,
}

local spoilable = table.deepcopy(data.raw.item["iron-plate"])
spoilable.name = "pccl-poc-spoilable"
spoilable.icon = "__base__/graphics/icons/iron-plate.png"
spoilable.icon_size = 64
spoilable.spoil_ticks = 3600
spoilable.spoil_result = "iron-plate"
spoilable.hidden = false
spoilable.order = "z[pccl]-portable-pod-poc"

data:extend({pod, spoilable})
