local Pods = require("shared.pods")
local Perishables = require("shared.perishables")
local Rules = require("shared.preservation")
local PodRuntime = require("runtime.pods")

local M = {}

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function ensure_storage()
    storage.cold_facilities = storage.cold_facilities or {}
    storage.cold_machines = storage.cold_machines or {}
    storage.cold_storage = storage.cold_storage or {}
    storage.cold_destroy_registrations = storage.cold_destroy_registrations or {}
end

local function get_power_fraction(interface)
    if not interface or not interface.valid then return 0 end

    local ok, fraction = pcall(function()
        local network = interface.electric_network
        if not network then return 0 end
        local parent = network.parent_network
        local flow = parent and parent.flow_last_tick
        return flow and flow.secondary_demand_usage or 0
    end)

    if not ok or type(fraction) ~= "number" then return 0 end
    return clamp(fraction, 0, 1)
end

local function find_or_create_interface(entity, existing)
    if existing and existing.valid then
        local position = existing.position
        if existing.surface == entity.surface
            and position.x == entity.position.x
            and position.y == entity.position.y then
            return existing
        end
        existing.destroy()
    end

    local matches = entity.surface.find_entities_filtered{
        name = Rules.interface_name,
        position = entity.position
    }

    local interface
    for _, candidate in pairs(matches) do
        if not interface then
            interface = candidate
        else
            candidate.destroy()
        end
    end

    if not interface then
        interface = entity.surface.create_entity{
            name = Rules.interface_name,
            position = entity.position,
            force = entity.force
        }
    end

    if interface and interface.valid then
        pcall(function()
            interface.destructible = false
            interface.force = entity.force
        end)
        interface.power_usage = 0
    end

    return interface
end

local function remove_record(id, record)
    record = record or storage.cold_facilities[id]
    if record then
        if record.interface and record.interface.valid then
            record.interface.destroy()
        end
        if record.destroy_registration then
            storage.cold_destroy_registrations[record.destroy_registration] = nil
        end
    end

    storage.cold_facilities[id] = nil
    storage.cold_machines[id] = nil
    storage.cold_storage[id] = nil
end

local function update_interface_power(record, charging_pods)
    if not record.entity or not record.entity.valid then return end
    if not record.interface or not record.interface.valid then
        record.interface = find_or_create_interface(record.entity, record.interface)
    end
    if not record.interface or not record.interface.valid then return end

    local spec = Rules.facilities[record.entity.name]
    if not spec then return end

    -- LuaEntity.power_usage is energy per tick, so convert watts at 60 UPS.
    local usage = Rules.interface_power_w(spec, record.cold, charging_pods) / Rules.ticks_per_second
    if math.abs((record.interface.power_usage or 0) - usage) > 0.01 then
        record.interface.power_usage = usage
    end
end

local function register(entity)
    if not entity or not entity.valid then return end
    local spec = Rules.facilities[entity.name]
    if not spec or not entity.unit_number then return end

    ensure_storage()
    local id = entity.unit_number
    local record = storage.cold_facilities[id]

    if not record then
        record = {
            cold = 0,
            last_tick = game.tick,
            snapshots = {},
            cold_integral = 0,
            cold_integral_ticks = 0,
            last_power_fraction = 0
        }
    end

    record.entity = entity
    record.cold = clamp(record.cold or 0, 0, spec.max_cold)
    record.last_tick = record.last_tick or game.tick
    record.snapshots = record.snapshots or {}
    record.cold_integral = record.cold_integral or 0
    record.cold_integral_ticks = record.cold_integral_ticks or 0
    record.last_power_fraction = record.last_power_fraction or 0
    record.interface = find_or_create_interface(entity, record.interface)

    if not record.destroy_registration and script.register_on_object_destroyed then
        record.destroy_registration = script.register_on_object_destroyed(entity)
    end
    if record.destroy_registration then
        storage.cold_destroy_registrations[record.destroy_registration] = id
    end

    storage.cold_facilities[id] = record
    if spec.kind == "machine" then
        storage.cold_machines[id] = record
        storage.cold_storage[id] = nil
    else
        storage.cold_storage[id] = record
        storage.cold_machines[id] = nil
    end

    update_interface_power(record, 0)
end

local function get_inventories(entity, spec)
    if spec.kind == "machine" then
        return {
            {key = "input", inventory = entity.get_inventory(defines.inventory.crafter_input)},
            {key = "output", inventory = entity.get_inventory(defines.inventory.crafter_output)}
        }
    end

    return {
        {key = "chest", inventory = entity.get_inventory(defines.inventory.chest)}
    }
end

local function process_perishable_inventories(record, tick, elapsed_ticks, average_cold)
    local entity = record.entity
    if not entity or not entity.valid then return end

    local spec = Rules.facilities[entity.name]
    if not spec then return end

    local snapshots = record.snapshots or {}
    local active_mods = script.active_mods or {}

    for _, descriptor in ipairs(get_inventories(entity, spec)) do
        local inventory = descriptor.inventory
        if inventory then
            local previous = snapshots[descriptor.key] or {}
            local current = {}

            for slot = 1, #inventory do
                local stack = inventory[slot]
                if stack.valid_for_read
                    and Perishables.is_eligible(stack.prototype, active_mods, stack.quality) then
                    current[slot] = Rules.apply_stack_preservation(
                        stack,
                        previous[slot],
                        elapsed_ticks,
                        average_cold,
                        tick
                    )
                end
            end

            snapshots[descriptor.key] = current
        end
    end

    record.snapshots = snapshots
end

local function next_pod_serial()
    storage.next_pod_serial = (storage.next_pod_serial or 0) + 1
    return storage.next_pod_serial
end

local function normalize_pod_energy(pod, reserve)
    pod.energy_j = clamp(tonumber(pod.energy_j) or 0, 0, reserve)
    if pod.energy_j >= reserve - 0.01 then
        pod.energy_j = reserve
        pod.charge_requested_tick = nil
    end
end

local function update_empty_pod(record, stack, tick, power_fraction)
    local tags = stack.tags or {}
    local pod = tags.pod or {}
    local reserve = Pods.reserve()

    pod.serial = pod.serial or next_pod_serial()
    pod.quality = stack.quality.name
    pod.power_w = pod.power_w or Pods.power_w
    normalize_pod_energy(pod, reserve)

    local continuous = pod.machine_id == record.entity.unit_number
        and pod.last_inside_tick == tick - 1
    local charge_ready = continuous and pod.charge_requested_tick == tick - 1

    if charge_ready and pod.energy_j < reserve then
        pod.energy_j = Rules.charge_energy(pod.energy_j, reserve, power_fraction, 1)
        normalize_pod_energy(pod, reserve)
    end

    pod.machine_id = record.entity.unit_number
    pod.last_inside_tick = tick
    if pod.energy_j < reserve then
        pod.charge_requested_tick = tick
    else
        pod.charge_requested_tick = nil
    end

    tags.schema = 1
    tags.pod = pod
    stack.tags = tags
    return pod.energy_j < reserve
end

local function cargo_spoil_ticks(cargo)
    local prototype = prototypes.item[cargo.name]
    if not prototype then return 0 end
    return Perishables.get_spoil_ticks(prototype, cargo.quality) or 0
end

local function update_filled_pod(record, stack, tick, power_fraction, average_cold)
    local tags = stack.tags
    if not tags or tags.schema ~= 1 or not tags.pod or not tags.cargo then return false end

    local pod = tags.pod
    local cargo = tags.cargo
    local reserve = Pods.reserve()

    if pod.quality and pod.quality ~= stack.quality.name then return false end
    pod.quality = stack.quality.name
    pod.serial = pod.serial or next_pod_serial()
    pod.power_w = pod.power_w or Pods.power_w
    pod.energy_j = clamp(tonumber(pod.energy_j) or 0, 0, reserve)
    cargo.spoil_percent = clamp(cargo.spoil_percent or 0, 0, 1)
    pod.packed_tick = tonumber(pod.packed_tick) or (tick - 1)

    local continuous = pod.machine_id == record.entity.unit_number
        and pod.last_inside_tick == tick - 1
    local spoil_ticks = cargo_spoil_ticks(cargo)

    if continuous then
        cargo.spoil_percent = Rules.advance_spoil_percent(
            cargo.spoil_percent,
            spoil_ticks,
            1,
            average_cold
        )
    else
        -- Account for transit only up to the previous tick. The current tick is
        -- treated as inside the machine, so onboard reserve is not consumed.
        local account_tick = math.max(0, tick - 1)
        local remaining, spoil = Pods.account(pod, cargo, account_tick, spoil_ticks)
        pod.energy_j = clamp(remaining, 0, reserve)
        cargo.spoil_percent = clamp(spoil, 0, 1)
    end

    local charge_ready = continuous and pod.charge_requested_tick == tick - 1
    if charge_ready and pod.energy_j < reserve then
        pod.energy_j = Rules.charge_energy(pod.energy_j, reserve, power_fraction, 1)
        normalize_pod_energy(pod, reserve)
    end

    pod.machine_id = record.entity.unit_number
    pod.last_inside_tick = tick
    pod.packed_tick = tick
    if pod.energy_j < reserve then
        pod.charge_requested_tick = tick
    else
        pod.energy_j = reserve
        pod.charge_requested_tick = nil
    end

    tags.pod = pod
    tags.cargo = cargo
    stack.tags = tags
    return pod.energy_j < reserve
end

local function process_machine_pods(record, tick, power_fraction, average_cold)
    local entity = record.entity
    local input = entity.get_inventory(defines.inventory.crafter_input)
    local output = entity.get_inventory(defines.inventory.crafter_output)
    local charging_pods = 0

    local function process_inventory(inventory)
        if not inventory then return end
        for slot = 1, #inventory do
            local stack = inventory[slot]
            if stack.valid_for_read then
                local charging = false
                if stack.name == Pods.empty then
                    charging = update_empty_pod(record, stack, tick, power_fraction)
                elseif stack.name:sub(1, 10) == "cc-filled-" then
                    charging = update_filled_pod(record, stack, tick, power_fraction, average_cold)
                end
                if charging then charging_pods = charging_pods + 1 end
            end
        end
    end

    process_inventory(input)
    process_inventory(output)
    return charging_pods
end

local function process_machine_tick(id, record, tick)
    local entity = record.entity
    if not entity or not entity.valid then
        remove_record(id, record)
        return
    end

    local spec = Rules.facilities[entity.name]
    if not spec then return end

    if not record.interface or not record.interface.valid then
        record.interface = find_or_create_interface(entity, record.interface)
    end

    local fraction = get_power_fraction(record.interface)
    record.last_power_fraction = fraction

    local next_cold, average_cold = Rules.advance_cold(record.cold, spec, fraction, 1)
    record.cold = next_cold
    record.cold_integral = (record.cold_integral or 0) + average_cold
    record.cold_integral_ticks = (record.cold_integral_ticks or 0) + 1

    local charging_pods = process_machine_pods(record, tick, fraction, average_cold)
    update_interface_power(record, charging_pods)
end

local function process_machine_inventory_interval(record, tick)
    local elapsed = record.cold_integral_ticks or 0
    local average_cold = elapsed > 0 and (record.cold_integral / elapsed) or record.cold

    process_perishable_inventories(record, tick, elapsed, average_cold)
    record.cold_integral = 0
    record.cold_integral_ticks = 0
    record.last_inventory_tick = tick
end

local function process_storage_interval(id, record, tick)
    local entity = record.entity
    if not entity or not entity.valid then
        remove_record(id, record)
        return
    end

    local spec = Rules.facilities[entity.name]
    if not spec then return end

    if not record.interface or not record.interface.valid then
        record.interface = find_or_create_interface(entity, record.interface)
    end

    local elapsed = math.max(0, tick - (record.last_tick or tick))
    local fraction = get_power_fraction(record.interface)
    record.last_power_fraction = fraction

    local next_cold, average_cold = Rules.advance_cold(record.cold, spec, fraction, elapsed)
    record.cold = next_cold
    record.last_tick = tick

    process_perishable_inventories(record, tick, elapsed, average_cold)
    update_interface_power(record, 0)
end

function M.init()
    ensure_storage()
    storage.cold_machines = {}
    storage.cold_storage = {}

    local names = {}
    for name in pairs(Rules.facilities) do
        -- A vanilla smoke configuration does not load the Py storage prototypes.
        -- Never pass unknown prototype names to find_entities_filtered.
        if prototypes.entity[name] then
            names[#names + 1] = name
        end
    end
    table.sort(names)

    local found = {}
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered{name = names}) do
            register(entity)
            if entity.unit_number then found[entity.unit_number] = true end
        end
    end

    for id, record in pairs(storage.cold_facilities) do
        if not found[id] or not record.entity or not record.entity.valid then
            remove_record(id, record)
        end
    end
end

function M.register_events()
    ensure_storage()

    local built = {
        defines.events.on_built_entity,
        defines.events.on_robot_built_entity,
        defines.events.script_raised_built,
        defines.events.script_raised_revive,
        defines.events.on_entity_cloned
    }
    if defines.events.on_space_platform_built_entity then
        built[#built + 1] = defines.events.on_space_platform_built_entity
    end

    script.on_event(built, function(event)
        register(event.destination or event.entity or event.created_entity)
    end)

    if defines.events.on_object_destroyed then
        script.on_event(defines.events.on_object_destroyed, function(event)
            local id = storage.cold_destroy_registrations[event.registration_number]
            if id then
                remove_record(id, storage.cold_facilities[id])
            end
        end)
    end

    -- One registered-entity scheduler. Only the small Packer/Unpacker input
    -- and output inventories are checked every tick so pods never spend their
    -- onboard reserve while inside. Stationary inventories are scanned every
    -- 15 ticks; there is no per-tick world or storage-inventory scan.
    script.on_nth_tick(1, function()
        local tick = game.tick

        for id, record in pairs(storage.cold_machines or {}) do
            if record.entity and record.entity.valid then
                process_machine_tick(id, record, tick)
            else
                remove_record(id, record)
            end
        end

        if tick % Rules.scheduler_interval == 0 then
            for id, record in pairs(storage.cold_storage or {}) do
                process_storage_interval(id, record, tick)
            end

            for id, record in pairs(storage.cold_machines or {}) do
                if record.entity and record.entity.valid then
                    process_machine_inventory_interval(record, tick)
                else
                    remove_record(id, record)
                end
            end

            PodRuntime.process_all()
        end
    end)
end

return M
