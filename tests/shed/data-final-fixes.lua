-- Compare prototype and script flow limits on the same isolated network.
for _, variant in ipairs({"input", "buffer", "usage", "priority", "pole"}) do
    local probe = table.deepcopy(data.raw["electric-energy-interface"]["cc-refrigeration-power"])
    probe.name = "cc-test-" .. variant
    local source = probe.energy_source
    if variant == "input" then source.input_flow_limit = "200kW" end
    if variant == "buffer" then source.buffer_capacity = "5MJ" end
    if variant == "usage" then probe.energy_usage = "1W" end
    if variant == "priority" then source.usage_priority = "tertiary" end
    if variant == "pole" then probe.flags = {"player-creation", "placeable-off-grid"} end
    data:extend{probe}
end
