local cargo = "raw-fish"
local pack_recipe = "cc-pack-rare-" .. cargo
local unpack_recipe = "cc-unpack-rare-" .. cargo
local filled_name = "cc-filled-rare-" .. cargo
local function find(inv, name)
    for i = 1, #inv do
        if inv[i].valid_for_read and inv[i].name == name then return inv[i] end
    end
end
local function inv(entity, which)
    return entity.get_inventory(defines.inventory[which])
end

script.on_init(function()
    local surface = game.surfaces.nauvis
    surface.request_to_generate_chunks({x = 500, y = 500}, 2)
    surface.force_generate_chunk_requests()
    local tiles = {}
    for x = 490, 520 do for y = 490, 520 do
        tiles[#tiles + 1] = {name = "grass-1", position = {x, y}}
    end end
    surface.set_tiles(tiles, true, true, true)
    surface.always_day = true
    local force = game.forces.player
    force.unlock_quality("rare")
    force.recipes[pack_recipe].enabled = true
    force.recipes[unpack_recipe].enabled = true
    local function create(name, x, y)
        return assert(surface.create_entity{name = name, position = {x, y}, force = force, raise_built = true})
    end
    local packer = create("cc-packer", 500.5, 500.5)
    local unpacker = create("cc-unpacker", 504.5, 500.5)
    create("medium-electric-pole", 502.5, 503.5)
    for x = 497, 509, 4 do create("solar-panel", x + 0.5, 507.5) end
    packer.set_recipe(pack_recipe, "normal")
    unpacker.set_recipe(unpack_recipe, "normal")
    local count
    for _, ingredient in ipairs(force.recipes[pack_recipe].ingredients) do
        if ingredient.name == cargo then count = ingredient.amount end
    end
    assert(count and count > 0)
    local input = inv(packer, "crafter_input")
    assert(input.insert{name = "cc-empty-pod", count = 1, quality = "rare"} == 1)
    assert(input.insert{name = cargo, count = count, spoil_percent = 0.3} == count)
    storage.packer, storage.unpacker, storage.count = packer, unpacker, count
    storage.stage = 1
end)

script.on_nth_tick(15, function()
    if storage.stage == 3 then return end
    assert(game.tick < 1800, "pod roundtrip timed out at stage " .. storage.stage
        .. "; packer energy=" .. storage.packer.energy)
    if storage.stage == 1 then
        local filled = find(inv(storage.packer, "crafter_output"), filled_name)
        if not filled then return end
        local t = assert(filled.tags)
        assert(t.cargo.count == storage.count and t.cargo.quality == "normal")
        assert(filled.quality.name == "rare" and t.pod.quality == "rare")
        assert(t.cargo.spoil_percent >= 0.3 and t.cargo.spoil_percent < 0.31)
        assert(t.pod.energy_j == 120000)
        local expected = 10000 + storage.count * prototypes.item[cargo].weight
        assert(filled.prototype.weight >= expected and filled.prototype.weight < expected + 1.01)
        storage.serial, storage.freshness = t.pod.serial, t.cargo.spoil_percent
        assert(inv(storage.unpacker, "crafter_input").insert(filled) == 1)
        filled.clear()
        storage.stage = 2
    else
        local output = inv(storage.unpacker, "crafter_output")
        local returned = find(output, "cc-empty-pod")
        if not returned then return end
        local fish = assert(find(output, cargo))
        assert(output.get_item_count(cargo) == storage.count)
        assert(fish.quality.name == "normal" and math.abs(fish.spoil_percent - storage.freshness) < 0.001)
        assert(returned.tags.pod.serial == storage.serial and returned.quality.name == "rare")
        assert(returned.tags.pod.energy_j > 0 and returned.tags.pod.energy_j <= 120000)
        storage.stage = 3
        log("[CC-POD-ROUNDTRIP] PASS generated recipe, charged pack, explicit weight, freshness, unpack and reusable pod")
    end
end)
