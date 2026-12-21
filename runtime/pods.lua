local Pods = require("shared.pods")
local M = {}

local function register(entity)
    if not entity or not entity.valid or
        (entity.name ~= Pods.packer and entity.name ~= Pods.unpacker) then return end
    -- The script owns the whole transaction, never the native craft callback.
    -- active was writable on earlier 2.1 builds.
    local ok = pcall(function() entity.disabled_by_script = true end)
    if not ok then entity.active = false end
    storage.pod_machines[entity.unit_number] = entity
end

function M.init()
    storage.pod_machines = {}
    storage.next_pod_serial = storage.next_pod_serial or 0
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered{name = {Pods.packer, Pods.unpacker}}) do
            register(entity)
        end
    end
end

local function find_stack(inv, name, quality)
    for i = 1, #inv do
        local stack = inv[i]
        if stack.valid_for_read and stack.name == name and stack.quality.name == quality then
            return stack
        end
    end
end

local function collect_cargo(inv, name, quality, count)
    local remaining, weighted_spoil, portions = count, 0, {}
    for i = 1, #inv do
        local stack = inv[i]
        if stack.valid_for_read and stack.name == name and stack.quality.name == quality then
            local n = math.min(remaining, stack.count)
            weighted_spoil = weighted_spoil + n * stack.spoil_percent
            portions[#portions + 1] = {stack = stack, count = n}
            remaining = remaining - n
            if remaining == 0 then return portions, weighted_spoil / count end
        end
    end
end

local function recipe_count(recipe, cargo, mode)
    local entries = mode == "pack" and recipe.ingredients or recipe.products
    for _, entry in ipairs(entries) do
        if entry.name == cargo and entry.type == "item" then return entry.amount end
    end
end

local function pack(entity, input, output, cargo, pod_quality, cargo_quality, count, filled)
    local shell = find_stack(input, Pods.empty, pod_quality)
    if not shell then return end
    local portions, freshness = collect_cargo(input, cargo, cargo_quality, count)
    if not portions then return end
    local source = prototypes.item[cargo]
    local expected_count, expected_weight = Pods.full_load(source.stack_size, source.weight, pod_quality)
    local native_weight = prototypes.item[filled].weight
    -- A changed prototype must never let a generated item understate cargo mass.
    if count ~= expected_count or native_weight + 0.001 < Pods.tare + count * source.weight
        or math.abs(native_weight - expected_weight) > 1.001 then return end

    local old = shell.tags and shell.tags.pod
    local stored = old and old.energy_j or 0
    local reserve = Pods.reserve()
    local needed = math.max(0, reserve - stored)
    if entity.energy < needed then return end
    local serial = old and old.serial or (storage.next_pod_serial + 1)
    local manifest = {schema = 1,
        pod = {serial = serial, quality = pod_quality, energy_j = stored + needed,
            power_w = Pods.power_w, packed_tick = game.tick},
        cargo = {name = cargo, count = count, quality = cargo_quality, spoil_percent = freshness}}
    if output.insert{name = filled, count = 1, quality = pod_quality, tags = manifest} ~= 1 then
        output.clear()
        return
    end

    -- No other script or native update runs between output insertion and commit.
    for _, portion in ipairs(portions) do
        if portion.stack.count == portion.count then portion.stack.clear()
        else portion.stack.count = portion.stack.count - portion.count end
    end
    shell.clear()
    entity.energy = entity.energy - needed
    if not old or not old.serial then storage.next_pod_serial = serial end
end

local function unpack(entity, input, output, cargo, pod_quality, cargo_quality, count, filled)
    local stack = find_stack(input, filled, pod_quality)
    if not stack then return end
    local manifest = stack.tags
    if not manifest or manifest.schema ~= 1 or not manifest.pod or not manifest.cargo then return end
    local p, c = manifest.pod, manifest.cargo
    if p.quality ~= pod_quality or c.name ~= cargo or c.count ~= count or c.quality ~= cargo_quality then return end
    local ticks = prototypes.item[cargo].get_spoil_ticks(c.quality)
    if ticks <= 0 then return end
    local remaining, spoil = Pods.account(p, c, game.tick, ticks)
    -- For an expired payload, restore the actual item and let Factorio perform
    -- the native spoil transformation in its real output inventory.
    local expired = spoil >= 1
    local restored = {name = cargo, count = count, quality = c.quality,
        spoil_percent = math.min(spoil, 0.999999)}
    local empty = {name = Pods.empty, count = 1, quality = pod_quality,
        tags = {schema = 1, pod = {serial = p.serial, quality = p.quality, energy_j = remaining}}}
    if output.insert(restored) ~= count or output.insert(empty) ~= 1 then
        output.clear()
        return
    end
    stack.clear()
    if expired then
        for i = 1, #output do
            local item = output[i]
            if item.valid_for_read and item.name == cargo then item.spoil_tick = math.max(1, game.tick - 1) end
        end
    end
end

local function process(entity)
    if entity.disabled_by_control_behavior or entity.to_be_deconstructed() then return end
    local recipe, quality = entity.get_recipe()
    if not recipe or not recipe.enabled then return end
    local mode, pod_quality, cargo = Pods.parse_recipe(recipe.name)
    if not mode or (mode == "pack") ~= (entity.name == Pods.packer) then return end
    local count = recipe_count(recipe, cargo, mode)
    if not count or count <= 0 then return end
    local input = entity.get_inventory(defines.inventory.crafter_input)
    local output = entity.get_inventory(defines.inventory.crafter_output)
    -- One batch at a time makes rollback exact and avoids mixing output batches.
    if not input or not output or not output.is_empty() then return end
    local filled = Pods.filled_name(cargo, pod_quality)
    local cargo_quality = quality and quality.name or "normal"
    if mode == "pack" then pack(entity, input, output, cargo, pod_quality, cargo_quality, count, filled)
    else unpack(entity, input, output, cargo, pod_quality, cargo_quality, count, filled) end
end

function M.audit_generated_weights()
    local checked, mismatches = 0, 0
    for name, filled in pairs(prototypes.item) do
        local quality, cargo = name:match("^cc%-filled%-(%a+)%-(.+)$")
        if quality then
            local source = prototypes.item[cargo]
            local recipe = prototypes.recipe[Pods.recipe_name("pack", cargo, quality)]
            local count
            if recipe then
                for _, ingredient in ipairs(recipe.ingredients) do
                    if ingredient.type == "item" and ingredient.name == cargo then
                        count = ingredient.amount
                        break
                    end
                end
            end
            if source and count and type(source.weight) == "number" then
                checked = checked + 1
                local expected = math.ceil(Pods.tare + count * source.weight)
                if math.abs(filled.weight - expected) > 1.001 then
                    mismatches = mismatches + 1
                    log(string.format(
                        "[Py Cold Chain] Filled pod weight mismatch: %s actual=%s expected=%s",
                        name, tostring(filled.weight), tostring(expected)
                    ))
                end
            end
        end
    end
    log(string.format("[Py Cold Chain] Filled pod runtime weight audit: checked=%d mismatches=%d",
        checked, mismatches))
end

function M.register_events()
    local built = {defines.events.on_built_entity, defines.events.on_robot_built_entity,
        defines.events.script_raised_built, defines.events.script_raised_revive,
        defines.events.on_entity_cloned}
    if defines.events.on_space_platform_built_entity then
        built[#built + 1] = defines.events.on_space_platform_built_entity
    end
    script.on_event(built, function(event)
        register(event.destination or event.entity or event.created_entity)
    end)
    script.on_nth_tick(15, function()
        for id, entity in pairs(storage.pod_machines or {}) do
            if entity.valid then process(entity)
            else storage.pod_machines[id] = nil end
        end
    end)
end

return M
