-- Compare the native assembler interfaces without invoking the pod transaction.
local rig = require("rig")
local combined = "cc-test-combined"
local shell, filled = "cc-empty-pod", "cc-test-filled"
local pack, unpack_recipe = "cc-test-pack", "cc-test-unpack"
local input, output = defines.inventory.crafter_input, defines.inventory.crafter_output
local quality = script.active_mods.quality

local function machine(surface, force, name, x, y, recipe)
    local entity = rig.place(surface, force, name, x, y)
    -- The packaged build handler disables the two real machines.
    if name == combined then entity.disabled_by_script = true end
    entity.set_recipe(recipe)
    assert(entity.disabled_by_script and entity.get_recipe().name == recipe)
    return entity
end

local function pod(name, serial)
    return {name = name, count = 1, tags = {pod = {serial = serial, energy_j = 42000}}}
end

local function insert(inv, item)
    assert(inv.insert(item) == item.count, "Could not seed " .. item.name)
end

local function seed(inv, loose, serial, count)
    insert(inv, pod(loose and shell or filled, serial))
    if loose then insert(inv, {name = "agar", count = count, spoil_percent = 0.25}) end
end

local function describe(stack)
    local detail
    if stack.name == "agar" then
        detail = " expiry=" .. stack.spoil_tick
    else
        detail = " tags=" .. serpent.line(stack.tags)
    end
    return stack.name .. " x" .. stack.count .. " " .. stack.quality.name .. detail
end

-- Reacquire inventories after each recipe change. A count returned by set_recipe
-- alone cannot establish that the displaced stack retained its metadata.
local function contents(entity)
    local items = {}
    for _, index in ipairs({input, output, defines.inventory.crafter_trash}) do
        local inv = entity.get_inventory(index)
        if inv then
            for i = 1, #inv do
                if inv[i].valid_for_read then
                    items[#items + 1] = entity.get_inventory_name(index) .. " " .. describe(inv[i])
                end
            end
        end
    end
    for _, drop in pairs(entity.surface.find_entities_filtered{
        type = "item-entity", position = entity.position, radius = 5
    }) do
        items[#items + 1] = "ground " .. describe(drop.stack)
    end
    return table.concat(items, ", ")
end

local function change_recipe(line, x, y, occupied, switch)
    local e = line.entity
    local probe = machine(e.surface, e.force, e.name, x, y, line.recipe)
    local packing = line.recipe == pack
    if occupied == "input" then seed(probe.get_inventory(input), packing, 31, 5) end
    if occupied == "output" then seed(probe.get_inventory(output), not packing, 32, 10) end
    local before = contents(probe)
    local target = switch and (packing and unpack_recipe or pack) or nil
    local removed = probe.set_recipe(target)
    local selected = probe.get_recipe()
    assert((selected and selected.name) == target)
    local after = contents(probe)
    local returned = probe.set_recipe(line.recipe)
    assert(probe.get_recipe().name == line.recipe and probe.disabled_by_script)
    log(string.format("[CC-SHED] machines %s %s to=%s before=[%s] removed=%s after=[%s] on_return=%s reselected=[%s]",
        line.label, occupied, target or "clear", before, serpent.line(removed), after,
        serpent.line(returned), contents(probe)))
end

script.on_init(function()
    local surface, force = rig.prepare_surface()
    storage.start, storage.lines = game.tick, {}
    local function lane(name, recipe, x, y)
        local source = rig.grid(surface, force, x, y, 2000000)
        source.power_production = 0
        source.energy = source.electric_buffer_size
        local e = machine(surface, force, name, x + 0.5, y + 4.5, recipe)
        storage.lines[#storage.lines + 1] = {entity = e, source = source, recipe = recipe,
            label = name .. "/" .. recipe}
    end
    lane("cc-packer", pack, -40, -40)
    lane("cc-unpacker", unpack_recipe, -40, 0)
    lane(combined, pack, 10, -40)
    lane(combined, unpack_recipe, 10, 0)
    log("[CC-SHED] machines placed agar runtime weight=" .. tostring(prototypes.item.agar.weight)
        .. " trash_index=" .. tostring(defines.inventory.crafter_trash))
end)

-- Drain the idle machine every tick for a second and meter its actual refill.
-- Repeat with the source empty, then restore supply before placing any arms.
local function power(line, t)
    local e, source = line.entity, line.source
    if t == 180 then
        line.idle, line.initial, line.received = e.energy, source.energy, 0
    else
        line.received = line.received + e.energy
    end
    e.energy = 0
    if t == 240 then
        line.refill, line.spent = line.received, line.initial - source.energy
        line.received, source.energy = 0, 0
    elseif t == 300 then
        log(string.format("[CC-SHED] machines %s slots=%d/%d idle_J=%.3f refill_J=%.3f grid_J=%.3f outage_J=%.3f",
            line.label, #e.get_inventory(input), #e.get_inventory(output), line.idle,
            line.refill, line.spent, line.received))
        assert(line.received == 0, line.label .. " refilled during the outage")
        assert(line.refill > 0 and math.abs(line.refill - line.spent) < 1,
            line.label .. " expected a refill matching source depletion")
        source.power_production = source.output_flow_limit
        source.energy = source.electric_buffer_size
    end
end

local function chest_and_arm(entity, side, row)
    local x = entity.position.x + side * (entity.prototype.tile_width + 1) / 2
    local y = entity.position.y + row
    local chest = rig.place(entity.surface, entity.force, "steel-chest", x + side, y)
    rig.place(entity.surface, entity.force, "fast-inserter", x, y, defines.direction.west)
    return chest.get_inventory(defines.inventory.chest)
end

local function check_pod(inv, name, serial)
    for i = 1, #inv do
        local stack = inv[i]
        if stack.valid_for_read and stack.name == name then
            local tag = stack.tags.pod
            assert(tag.serial == serial and tag.energy_j == 42000, "Pod metadata changed")
            return
        end
    end
    error("Missing " .. name .. " serial " .. serial)
end

local function transfer(line, t)
    if t ~= 300 and t ~= 480 and t ~= 660 and t ~= 1200 and t ~= 1320 and t ~= 1770 then return end
    local e = line.entity
    local packing = line.recipe == pack
    local incoming, outgoing = packing and shell or filled, packing and filled or shell
    local from, to = e.get_inventory(input), e.get_inventory(output)
    if t == 300 then
        line.feed = chest_and_arm(e, -1, 0)
        insert(line.feed, pod(outgoing, 11))
    elseif t == 480 then
        check_pod(line.feed, outgoing, 11)
        line.feed.clear()
        if quality then
            local wrong = pod(incoming, 12)
            wrong.quality = "uncommon"
            insert(line.feed, wrong)
        end
    elseif t == 660 then
        if quality then
            check_pod(line.feed, incoming, 12)
            line.feed.clear()
        end
        assert(from.is_empty() and to.is_empty())
        insert(line.feed, pod(incoming, 13))
        if packing then
            insert(chest_and_arm(e, -1, 1), {name = "agar", count = 10, spoil_percent = 0.25})
        end
    elseif t == 1200 then
        log("[CC-SHED] machines " .. line.label .. " fed=[" .. contents(e) .. "]")
        check_pod(from, incoming, 13)
        assert(from.get_item_count("agar") == (packing and 10 or 0) and to.is_empty())
        -- Simulate an earlier batch waiting for an output inserter.
        seed(to, not packing, 14, 10)
        line.blocked = contents(e)
    elseif t == 1320 then
        assert(contents(e) == line.blocked and e.disabled_by_script, "Blocked inventory changed")
        line.take = chest_and_arm(e, 1, 0)
    elseif t == 1770 then
        check_pod(from, incoming, 13)
        check_pod(line.take, outgoing, 14)
        assert(from.get_item_count("agar") == (packing and 10 or 0))
        assert(to.is_empty() and line.take.get_item_count("agar") == (packing and 0 or 10))
        log("[CC-SHED] machines " .. line.label .. " blocked=[" .. line.blocked .. "] released=[" .. contents(e) .. "]")
    end
end

script.on_event(defines.events.on_tick, function()
    local t = game.tick - storage.start
    for i, line in ipairs(storage.lines) do
        if t == 1 then
            local x = -59.5 + (i - 1) * 36
            for j, occupied in ipairs({"empty", "input", "output"}) do
                change_recipe(line, x + (j - 1) * 12, 17.5, occupied, false)
                if line.entity.name == combined then
                    change_recipe(line, x + (j - 1) * 12, -15.5, occupied, true)
                end
            end
        end
        if t >= 180 and t <= 300 then power(line, t) end
        if t >= 300 then transfer(line, t) end
    end
    if t == 1770 then log("[CC-SHED] PASS machines") end
end)
