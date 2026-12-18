-- Portable cold-chain pod packing and unpacking.
-- Actual item stacks are transferred; recipes never reconstruct cargo metadata.
local scheduler = require("script.scheduler")
local executor = require("script.executor")
local config = require("script.config")

local PACKER_NAME = "portable-pod-packer"
local UNPACKER_NAME = "portable-pod-unpacker"
local POD_NAME = "portable-cold-chain-pod"
local SHELL_NAME = "portable-cold-chain-shell"
local PORT_NAME = "portable-pod-output-port"
local POWER_PROXY_NAME = config.PORTABLE_POD_PROXY_NAME

local IDLE_TICKS = 120
local VISIT_TICKS = 30
local specs = {
    [PACKER_NAME] = {kind = "portable-packer", output_filter = POD_NAME, work = 48},
    [UNPACKER_NAME] = {kind = "portable-unpacker", input_filter = POD_NAME, work = 32},
}
local machine_names = {PACKER_NAME, UNPACKER_NAME}
local helper_names = {PORT_NAME, POWER_PROXY_NAME}

local function valid(entity) return entity and entity.valid end
local function output_position(entity)
    return {x = entity.position.x + 1, y = entity.position.y}
end
local function power_proxy_position(entity)
    -- The hidden roboport must not occupy the packer's inserter drop tile.
    -- Keep it adjacent to the machine, within the packer's local power area.
    return {x = entity.position.x, y = entity.position.y + 1}
end
local function set_status(entity, label, diode)
    if not valid(entity) then return end
    if label then
        entity.custom_status = {diode = diode, label = {"portable-pods." .. label}}
    else
        entity.custom_status = nil
    end
end
local function create_or_find(surface, name, position, force)
    local entity = surface.find_entity(name, position)
    if valid(entity) then return entity end
    return surface.create_entity {name = name, position = position, force = force}
end
local function ensure_power_proxy(entity)
    local position = power_proxy_position(entity)
    local proxy = entity.surface.find_entity(POWER_PROXY_NAME, position)
    if valid(proxy) then
        proxy.destructible = false
        return proxy
    end
    proxy = entity.surface.create_entity {
        name = POWER_PROXY_NAME,
        position = position,
        force = entity.force,
    }
    if valid(proxy) then
        proxy.destructible = false
        -- Do not grant a free initial battery charge. The proxy must fill from
        -- the connected factory network before it can charge a loaded pod.
        proxy.energy = 0
    end
    return proxy
end
local function ensure_helpers(entity, spec)
    local output = create_or_find(entity.surface, PORT_NAME, output_position(entity), entity.force)
    if valid(output) then
        output.destructible = false
        local inventory = output.get_inventory(defines.inventory.chest)
        if inventory then
            if spec.output_filter then
                inventory.set_filter(1, spec.output_filter)
                inventory.set_bar(2)
            else
                inventory.set_bar()
            end
        end
    end
    local input = entity.get_inventory(defines.inventory.chest)
    if input and spec.input_filter then input.set_filter(1, spec.input_filter) end
    local power_proxy
    if spec.kind == "portable-packer" then
        power_proxy = ensure_power_proxy(entity)
    end
    return output, power_proxy
end
local function spill_and_destroy_output(output, position, force)
    if not valid(output) then return end
    local inventory = output.get_inventory(defines.inventory.chest)
    if inventory then
        output.surface.spill_inventory {
            position = position or output.position,
            inventory = inventory,
            enable_looted = true,
            force = force or output.force,
        }
    end
    output.destroy()
end
local function stack_signature(stack)
    if not stack.valid_for_read then return "-" end
    local quality = stack.quality and stack.quality.name or "normal"
    return table.concat({stack.name, stack.count, quality, stack.spoil_tick or 0}, ":")
end
local function snapshot_inventory(inventory)
    local snapshot = {}
    for index = 1, #inventory do snapshot[index] = stack_signature(inventory[index]) end
    return snapshot
end
local function update_input_signature(entry, inventory, tick)
    local current = snapshot_inventory(inventory)
    local previous = entry.input_signature or {}
    local changed = #current ~= #previous
    if not changed then
        for index = 1, #current do
            if current[index] ~= previous[index] then changed = true; break end
        end
    end
    entry.input_signature = current
    if changed then entry.last_change_tick = tick end
end
local function idle_schedule(entry, tick)
    if config.probes_on then
        scheduler.schedule(entry, tick)
    else
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
    end
end
local function is_eligible_cargo(stack)
    return stack.valid_for_read and not stack.is_item_with_inventory
        and stack.name ~= POD_NAME and stack.name ~= SHELL_NAME
end
local function process_packer(entry, tick, input, output)
    update_input_signature(entry, input, tick)
    local shell_index
    for index = 1, #input do
        local stack = input[index]
        if stack.valid_for_read and stack.name == SHELL_NAME then
            shell_index = index
            break
        end
    end
    if not shell_index then
        set_status(entry.entity, nil)
        idle_schedule(entry, tick)
        return entry.work
    end
    local shell = input[shell_index]
    local cargo_indices = {}
    local needs_charge = false
    for index = 1, #input do
        if index ~= shell_index then
            local stack = input[index]
            if is_eligible_cargo(stack) then
                cargo_indices[#cargo_indices + 1] = index
                if (stack.spoil_tick or 0) > 0 and executor.is_preservable(stack.name) then
                    needs_charge = true
                end
            end
        end
    end
    if #cargo_indices == 0 then
        set_status(entry.entity, nil)
        idle_schedule(entry, tick)
        return entry.work
    end
    local last_change = entry.last_change_tick or tick
    if tick - last_change < IDLE_TICKS then
        set_status(entry.entity, "waiting", defines.entity_status_diode.yellow)
        scheduler.schedule(entry, tick, last_change + IDLE_TICKS)
        return entry.work
    end
    if output[1].valid_for_read then
        set_status(entry.entity, "output-blocked", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
    if needs_charge then
        local proxy = entry.power_proxy
        if not valid(proxy) then
            set_status(entry.entity, "setup-failed", defines.entity_status_diode.red)
            scheduler.schedule(entry, tick, tick + VISIT_TICKS)
            return entry.work
        end
        if proxy.energy < config.PORTABLE_POD_CHARGE_ENERGY then
            local connected = proxy.is_connected_to_electric_network()
            set_status(entry.entity, connected and "charging" or "no-power",
                connected and defines.entity_status_diode.yellow or defines.entity_status_diode.red)
            scheduler.schedule(entry, tick, tick + VISIT_TICKS)
            return entry.work
        end
    end
    local pod_spec = {name = POD_NAME, count = 1}
    if shell.quality and shell.quality.name then pod_spec.quality = shell.quality.name end
    if not output[1].set_stack(pod_spec) then
        set_status(entry.entity, "output-blocked", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
    local pod_inventory = output[1].get_inventory(defines.inventory.item_main)
    if not pod_inventory then
        output[1].clear()
        set_status(entry.entity, "setup-failed", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
    local moved, destination = false, 1
    for _, source_index in ipairs(cargo_indices) do
        if destination > #pod_inventory then break end
        local source = input[source_index]
        local before = source.valid_for_read and source.count or 0
        if pod_inventory[destination].transfer_stack(source)
            and (not source.valid_for_read or source.count < before) then
            moved = true
            destination = destination + 1
        end
    end
    if not moved then
        output[1].clear()
        set_status(entry.entity, "transfer-failed", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        if not entry.transfer_error_logged then
            log("pyColdChainLogistics: portable pod packer could not transfer cargo into its nested inventory.")
            entry.transfer_error_logged = true
        end
        return entry.work
    end
    local pod_work = 0
    local preservation_failed = false
    if needs_charge then
        local registered, scanned, charged = executor.register_portable_pod(
            output[1].item, config.PORTABLE_POD_CHARGE_TICKS, tick)
        pod_work = scanned or 0
        if registered and charged then
            entry.power_proxy.energy = entry.power_proxy.energy - config.PORTABLE_POD_CHARGE_ENERGY
        elseif not registered then
            preservation_failed = true
            if not entry.preservation_error_logged then
                log("pyColdChainLogistics: portable pod was packed but its LuaItem preservation record could not be created; cargo will spoil normally.")
                entry.preservation_error_logged = true
            end
        end
    end

    shell.count = shell.count - 1
    entry.last_change_tick = tick
    entry.input_signature = snapshot_inventory(input)
    entry.transfer_error_logged = nil
    entry.preservation_error_logged = nil
    if preservation_failed then
        set_status(entry.entity, "preservation-failed", defines.entity_status_diode.red)
    else
        set_status(entry.entity, "packed", defines.entity_status_diode.green)
    end
    scheduler.schedule(entry, tick, tick + IDLE_TICKS)
    return entry.work + pod_work
end
local function first_empty_slot(inventory)
    for index = 1, #inventory do
        if not inventory[index].valid_for_read then return inventory[index] end
    end
end
local function process_unpacker(entry, tick, input, output)
    local pod_stack = input[1]
    if not pod_stack.valid_for_read or pod_stack.name ~= POD_NAME then
        set_status(entry.entity, nil)
        idle_schedule(entry, tick)
        return entry.work
    end
    local pod_item = pod_stack.item
    local pod_inventory = pod_stack.get_inventory(defines.inventory.item_main)
    if not pod_inventory then
        set_status(entry.entity, "setup-failed", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        if not entry.invalid_pod_logged then
            log("pyColdChainLogistics: portable pod unpacker received an item without an accessible nested inventory.")
            entry.invalid_pod_logged = true
        end
        return entry.work
    end
    entry.invalid_pod_logged = nil
    local cargo_stack
    for index = 1, #pod_inventory do
        if pod_inventory[index].valid_for_read then cargo_stack = pod_inventory[index]; break end
    end
    if cargo_stack then
        local target = first_empty_slot(output)
        if not target then
            set_status(entry.entity, "output-blocked", defines.entity_status_diode.red)
            scheduler.schedule(entry, tick, tick + VISIT_TICKS)
            return entry.work
        end
        -- Bring preservation current before a stack leaves the nested pod.
        -- This uses the same scheduler entry and bills its bounded walk here.
        local pod_work = executor.visit_portable_pod(pod_item, tick)
        local before = cargo_stack.count
        if not target.transfer_stack(cargo_stack)
            or (cargo_stack.valid_for_read and cargo_stack.count == before) then
            set_status(entry.entity, "transfer-failed", defines.entity_status_diode.red)
            scheduler.schedule(entry, tick, tick + VISIT_TICKS)
            if not entry.transfer_error_logged then
                log("pyColdChainLogistics: portable pod unpacker could not transfer a cargo stack to its output inventory.")
                entry.transfer_error_logged = true
            end
            return entry.work + pod_work
        end
        entry.transfer_error_logged = nil
        set_status(entry.entity, "unpacking", defines.entity_status_diode.yellow)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work + pod_work
    end
    local shell_spec = {name = SHELL_NAME, count = 1}
    if pod_stack.quality and pod_stack.quality.name then shell_spec.quality = pod_stack.quality.name end
    if output.insert(shell_spec) ~= 1 then
        set_status(entry.entity, "output-blocked", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
    executor.unregister_portable_pod(pod_item and pod_item.item_number)
    pod_stack.clear()
    set_status(entry.entity, "unpacked", defines.entity_status_diode.green)
    scheduler.schedule(entry, tick)
    return entry.work
end
local function recover_invalid_entry(entry)
    local output = entry.output
    if valid(output) then spill_and_destroy_output(output, output.position, output.force) end
    if valid(entry.power_proxy) then entry.power_proxy.destroy() end
    executor.probe_remove(entry.key)
    executor.forget(entry.key)
    scheduler.queue_remove(entry.key)
end
local M = {}
function M.names() return machine_names end
function M.helper_names() return helper_names end
function M.is_machine(name) return specs[name] ~= nil end
function M.is_helper(name) return name == PORT_NAME or name == POWER_PROXY_NAME end
function M.is_entry(entry)
    return entry and (entry.kind == "portable-packer" or entry.kind == "portable-unpacker")
end
function M.track(entity)
    local spec = specs[entity.name]
    if not spec or not valid(entity) then return false end
    local existing = scheduler.entry_for(entity.unit_number)
    if existing and M.is_entry(existing) and existing.entity == entity
        and valid(existing.output)
        and (spec.kind ~= "portable-packer" or valid(existing.power_proxy)) then return true end
    if existing then scheduler.queue_remove(entity.unit_number) end
    local output, power_proxy = ensure_helpers(entity, spec)
    local entry = {
        key = entity.unit_number, kind = spec.kind, entity = entity,
        output = output, power_proxy = power_proxy, work = spec.work,
        input_signature = {}, last_change_tick = game.tick,
    }
    scheduler.queue_add(entry)
    if config.probes_on then
        executor.probe_add {entity = entity, inventory = defines.inventory.chest, uid = entity.unit_number}
    end
    if not valid(output) then
        set_status(entity, "setup-failed", defines.entity_status_diode.red)
        if not entry.setup_error_logged then
            log("pyColdChainLogistics: portable pod machine could not create its output chest; it will retry.")
            entry.setup_error_logged = true
        end
    end
    return true
end
function M.rebuild_all()
    for _, surface in pairs(game.surfaces) do
        local entities = surface.find_entities_filtered {name = machine_names}
        for _, entity in pairs(entities) do M.track(entity) end
    end
end
function M.remove(entity)
    if not valid(entity) then return end
    local key = entity.unit_number
    local entry = scheduler.entry_for(key)
    local output = valid(entry and entry.output) and entry.output
        or entity.surface.find_entity(PORT_NAME, output_position(entity))
    local power_proxy = valid(entry and entry.power_proxy) and entry.power_proxy
        or entity.surface.find_entity(POWER_PROXY_NAME, power_proxy_position(entity))
    executor.probe_remove(key)
    executor.forget(key)
    scheduler.queue_remove(key)
    if valid(output) then spill_and_destroy_output(output, entity.position, entity.force) end
    if valid(power_proxy) then power_proxy.destroy() end
end
function M.process_entry(entry, tick)
    local entity = entry.entity
    local spec = valid(entity) and specs[entity.name] or nil
    if not spec then recover_invalid_entry(entry); return 0 end
    if not valid(entry.output)
        or (spec.kind == "portable-packer" and not valid(entry.power_proxy)) then
        local output, power_proxy = ensure_helpers(entity, spec)
        entry.output = output
        if spec.kind == "portable-packer" then entry.power_proxy = power_proxy end
        if not valid(entry.output) then
            set_status(entity, "setup-failed", defines.entity_status_diode.red)
            scheduler.schedule(entry, tick, tick + VISIT_TICKS)
            return entry.work
        end
        entry.setup_error_logged = nil
    end
    local input = entity.get_inventory(defines.inventory.chest)
    local output = entry.output.get_inventory(defines.inventory.chest)
    if not input or not output then
        set_status(entity, "setup-failed", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
    if entry.kind == "portable-packer" then return process_packer(entry, tick, input, output) end
    return process_unpacker(entry, tick, input, output)
end
return M
