-- Portable cold-chain pod packing and unpacking.
-- Actual item stacks are transferred; recipes never reconstruct cargo metadata.
local scheduler = require("script.scheduler")
local executor = require("script.executor")
local config = require("script.config")
local limits = require("shared.portable-pod-limits")

local PACKER_NAME = "portable-pod-packer"
local UNPACKER_NAME = "portable-pod-unpacker"
local POD_NAME = "portable-cold-chain-pod"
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
        name = POWER_PROXY_NAME, position = position, force = entity.force,
    }
    if valid(proxy) then
        proxy.destructible = false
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
                -- String filters accept normal quality only. Both ports
                -- must accept the same reusable pod at every quality.
                inventory.set_filter(1, {name = spec.output_filter, quality = "normal", comparator = ">="})
                inventory.set_bar(2)
            else
                inventory.set_bar()
            end
        end
    end
    local input = entity.get_inventory(defines.inventory.chest)
    if input and spec.input_filter then
        input.set_filter(1, {name = spec.input_filter, quality = "normal", comparator = ">="})
    end
    local power_proxy
    if spec.kind == "portable-packer" then power_proxy = ensure_power_proxy(entity) end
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
    local identity = 0
    if stack.name == POD_NAME then
        local item = stack.item
        identity = item and item.item_number or 0
    end
    return table.concat({stack.name, stack.count, quality, stack.spoil_tick or 0, identity}, ":")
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
        and stack.name ~= POD_NAME
end
local function payload_limit(pod_inventory)
    return math.floor(limits.base_payload * #pod_inventory / limits.base_slots)
end
local function fitting_count(stack, remaining)
    local weight = stack.prototype.weight
    if weight <= 0 then return stack.count end
    return math.min(stack.count, math.floor(remaining / weight))
end
local function process_packer(entry, tick, input, output)
    update_input_signature(entry, input, tick)
    local pod_index, pod_inventory
    for index = 1, #input do
        local stack = input[index]
        if stack.valid_for_read and stack.name == POD_NAME then
            local inventory = stack.get_inventory(defines.inventory.item_main)
            if inventory and inventory.is_empty() then
                pod_index, pod_inventory = index, inventory
                break
            end
        end
    end
    if not pod_index then
        set_status(entry.entity, nil)
        idle_schedule(entry, tick)
        return entry.work
    end
    local pod = input[pod_index]
    local max_payload = payload_limit(pod_inventory)
    -- Fail closed for modded qualities that exceed the declared rocket weight.
    if max_payload + limits.tare > pod.prototype.weight then
        set_status(entry.entity, "payload-limit", defines.entity_status_diode.red)
        idle_schedule(entry, tick)
        return entry.work
    end
    -- Plan the actual batch before moving cargo; only a batch that includes
    -- eligible spoilables requires power. Excess cargo remains in the input.
    local cargo_indices, remaining, needs_charge = {}, max_payload, false
    for index = 1, #input do
        if #cargo_indices >= #pod_inventory then break end
        local stack = input[index]
        if index ~= pod_index and is_eligible_cargo(stack) then
            local amount = fitting_count(stack, remaining)
            if amount > 0 then
                cargo_indices[#cargo_indices + 1] = index
                remaining = remaining - amount * stack.prototype.weight
                if stack.spoil_tick > 0 and executor.is_preservable(stack.name) then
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
    local pod_item = pod.item
    local remaining_charge = executor.portable_pod_charge(pod_item)
    -- Keep the reserve in joules. Research will supply the capacity and
    -- per-tick cost separately; the latter is captured at dispatch.
    local joules_per_tick = config.PORTABLE_POD_ENERGY_PER_TICK
    local capacity_joules = config.PORTABLE_POD_CHARGE_TICKS * joules_per_tick
    local energy_needed = math.max(0, capacity_joules - remaining_charge)
    if needs_charge and energy_needed > 0 then
        local proxy = entry.power_proxy
        if not valid(proxy) or proxy.energy < energy_needed then
            local connected = valid(proxy) and proxy.is_connected_to_electric_network()
            set_status(entry.entity, connected and "charging" or "no-power",
                connected and defines.entity_status_diode.yellow or defines.entity_status_diode.red)
            idle_schedule(entry, tick)
            return entry.work
        end
    end
    if output[1].valid_for_read or not output[1].swap_stack(pod) then
        set_status(entry.entity, "output-blocked", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
    -- Move the item itself. Resolve the inventory again after moving it.
    pod_inventory = output[1].get_inventory(defines.inventory.item_main)
    if not pod_inventory then
        pod.swap_stack(output[1])
        set_status(entry.entity, "setup-failed", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
    local moved, destination, remaining = false, 1, max_payload
    local packed_preservable = false
    for _, source_index in ipairs(cargo_indices) do
        if destination > #pod_inventory then break end
        local source = input[source_index]
        local amount = fitting_count(source, remaining)
        if amount > 0 then
            local before, weight = source.count, source.prototype.weight
            pod_inventory[destination].transfer_stack(source, amount)
            local transferred = before - (source.valid_for_read and source.count or 0)
            if transferred > 0 then
                remaining = remaining - transferred * weight
                moved = true
                local cargo = pod_inventory[destination]
                if cargo.spoil_tick > 0 and executor.is_preservable(cargo.name) then
                    packed_preservable = true
                end
                destination = destination + 1
            end
        end
    end
    if not moved then
        pod.swap_stack(output[1])
        set_status(entry.entity, "transfer-failed", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        if not entry.transfer_error_logged then
            log("pyColdChainLogistics: portable pod packer could not transfer cargo into its nested inventory.")
            entry.transfer_error_logged = true
        end
        return entry.work
    end
    local pod_work = 0
    if packed_preservable then
        if energy_needed > 0 then
            entry.power_proxy.energy = entry.power_proxy.energy - energy_needed
        end
        pod_work = executor.register_portable_pod(output[1].item,
            math.max(remaining_charge, capacity_joules), joules_per_tick, tick)
    end
    entry.last_change_tick = tick
    entry.input_signature = snapshot_inventory(input)
    entry.transfer_error_logged = nil
    set_status(entry.entity, "packed", defines.entity_status_diode.green)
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
        local item = pod_stack.item
        local pod_work = executor.visit_portable_pod(item, tick)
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
        pod_work = pod_work + executor.portable_pod_after_unload(item)
        entry.transfer_error_logged = nil
        set_status(entry.entity, "unpacking", defines.entity_status_diode.yellow)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work + pod_work
    end
    local target = first_empty_slot(output)
    if not target or not target.swap_stack(pod_stack) then
        set_status(entry.entity, "output-blocked", defines.entity_status_diode.red)
        scheduler.schedule(entry, tick, tick + VISIT_TICKS)
        return entry.work
    end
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
    executor.probe_remove(key)
    executor.forget(key)
    scheduler.queue_remove(key)
    if valid(output) then spill_and_destroy_output(output, entity.position, entity.force) end
    if entity.name == PACKER_NAME then
        local proxy = valid(entry and entry.power_proxy) and entry.power_proxy
            or entity.surface.find_entity(POWER_PROXY_NAME, power_proxy_position(entity))
        if valid(proxy) then proxy.destroy() end
    end
end
function M.process_entry(entry, tick)
    local entity = entry.entity
    local spec = valid(entity) and specs[entity.name] or nil
    if not spec then recover_invalid_entry(entry); return 0 end
    if not valid(entry.output)
        or (spec.kind == "portable-packer" and not valid(entry.power_proxy)) then
        entry.output, entry.power_proxy = ensure_helpers(entity, spec)
        if not valid(entry.output)
            or (spec.kind == "portable-packer" and not valid(entry.power_proxy)) then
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
