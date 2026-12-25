local M = {}

function M.prepare_surface()
    local surface = game.surfaces.nauvis
    surface.request_to_generate_chunks({0, 0}, 3)
    surface.force_generate_chunk_requests()
    local tiles = {}
    for x = -70, 90 do
        for y = -60, 30 do
            tiles[#tiles + 1] = {name = "landfill", position = {x, y}}
        end
    end
    surface.set_tiles(tiles, true, true, true)
    return surface, game.forces.player
end

function M.place(surface, force, name, x, y, direction)
    return assert(surface.create_entity{
        name = name, position = {x, y}, force = force, direction = direction, raise_built = true
    }, name)
end

-- Each rig has an isolated electric network. Limit generation at the source
-- so the production consumer collects only what the grid can supply.
function M.grid(surface, force, x, y, watts)
    M.place(surface, force, "substation", x, y)
    local source = M.place(surface, force, "electric-energy-interface", x, y - 4)
    source.electric_interface_mode = defines.electric_interface_mode.secondary_output
    source.electric_buffer_size = watts
    source.power_usage = 0
    source.power_production = watts / 60
    source.output_flow_limit = watts / 60
    source.energy = 0
    return source
end

function M.state(entity)
    return assert(remote.call("cc-shed-test", "get", entity.unit_number), entity.name .. " was not registered")
end

return M
