local M = {subgroup = "cc-equipment"}

-- Clone both halves of a placeable container or inserter, preserving the
-- source's inventory, mechanics and mining time.
function M.clone(add, entity_type, source_name, target_name, order)
    local entity = table.deepcopy(data.raw[entity_type][source_name])
    entity.name = target_name
    entity.localised_name = {"entity-name." .. target_name}
    entity.fast_replaceable_group = nil
    entity.next_upgrade = nil

    -- Py normalises mining drops to results, which takes precedence over result.
    entity.minable = entity.minable or {mining_time = entity_type == "container" and 2 or 0.2}
    entity.minable.results = nil
    entity.minable.result = target_name
    entity.minable.count = 1

    local item = table.deepcopy(data.raw.item[source_name])
    item.name = target_name
    item.localised_name = {"item-name." .. target_name}
    item.place_result = target_name
    item.subgroup = M.subgroup
    item.order = order

    add(entity)
    add(item)
end

-- The runtime configures the buffer and flow limit for each collection window.
M.power_interface = {
    type = "electric-energy-interface",
    name = "cc-refrigeration-power",
    localised_name = {"item-name.cc-cooling-unit"},
    icon = "__base__/graphics/icons/accumulator.png",
    icon_size = 64,
    hidden = true,
    hidden_in_factoriopedia = true,
    selectable_in_game = false,
    flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable"},
    collision_mask = {layers = {}},
    collision_box = {{-0.1, -0.1}, {0.1, 0.1}},
    selection_box = {{-0.1, -0.1}, {0.1, 0.1}},
    create_ghost_on_death = false,
    is_military_target = false,
    gui_mode = "none",
    energy_source = {
        type = "electric",
        -- Fixed priorities use the prototype flow limit even when Lua reports
        -- a different limit. Runtime selects secondary input on the dynamic EEI.
        usage_priority = "dynamic",
        buffer_capacity = "1J",
        input_flow_limit = "0W",
        output_flow_limit = "0W",
        drain = "0W",
        render_no_power_icon = false,
        render_no_network_icon = false
    },
    energy_usage = "0W",
    energy_production = "0W"
}

return M
