local Rules = require("shared.preservation")

local source = data.raw["electric-energy-interface"]
    and data.raw["electric-energy-interface"]["electric-energy-interface"]
assert(source, "Py Cold Chain requires Factorio's electric-energy-interface prototype")

local interface = table.deepcopy(source)
interface.name = Rules.interface_name
interface.localised_name = {"entity-name.cc-cold-power-interface"}
interface.icon = "__base__/graphics/icons/accumulator.png"
interface.icon_size = 64
interface.flags = {
    "placeable-off-grid",
    "not-on-map",
    "not-blueprintable",
    "not-deconstructable",
    "not-repairable",
    "not-flammable"
}
interface.hidden = true
interface.hidden_in_factoriopedia = true
interface.selectable_in_game = false
interface.gui_mode = "none"
interface.minable = nil
interface.placeable_by = nil
interface.max_health = 1
interface.healing_per_tick = 0
interface.collision_box = {{-0.01, -0.01}, {0.01, 0.01}}
interface.selection_box = {{-0.01, -0.01}, {0.01, 0.01}}
interface.collision_mask = {layers = {}}
interface.picture = {
    filename = "__core__/graphics/empty.png",
    size = 1
}
interface.pictures = nil
interface.animation = nil
interface.animations = nil
interface.light = nil
interface.energy_source = {
    type = "electric",
    usage_priority = "secondary-input",
    buffer_capacity = "3.334kJ",
    input_flow_limit = "200kW",
    drain = "0W"
}
interface.energy_usage = nil
interface.energy_production = nil

data:extend({interface})
