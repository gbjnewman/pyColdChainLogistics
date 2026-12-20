--- Fridge Mod Control Script
-- Preservation mechanics for refrigerators, warehouses and related entities:
-- everything this mod tracks slows or stops the spoilage of what it holds.
--
-- Three files share the work. `script/scheduler.lua` owns *when*: the entry
-- queue, the due-order heap, adaptive periods and the per-tick slot budget.
-- `script/executor.lua` owns *what*: every inventory read and write, one fused
-- pass per visit. `script/config.lua` owns every constant and setting. This
-- file only wires them to the game: which prototypes are tracked, and what
-- each event does to the queue.
--
-- @module control
-- @author LightningMaster
-- @license MIT
-- @copyright 2025

local config = require("script.config")
local scheduler = require("script.scheduler")
local executor = require("script.executor")
local portable_pods = require("script.portable-pods")

local function process_scheduled_entry(entry, tick)
    if portable_pods.is_entry(entry) then
        return portable_pods.process_entry(entry, tick)
    end
    return executor.process_entry(entry, tick)
end
local thermal = require("shared.thermal")
local transport_drones = require("shared.transport-drones")
local unlocks = require("script.thermal-unlocks")
local thermal_research = require("script.thermal-research")
local cold = require("script.thermal-state")
local legacy = require("script.legacy-recipe-access")

local floor = math.floor

local PRESERVATION_STATE_VERSION = 7

---- Tracked entities ----

-- One descriptor per prototype this mod preserves. Everything else derives
-- from this table: the surface scan, the event filter, and what a new entity
-- becomes when built. A name cannot be handled by one and missed by another.
--
--   kind         how the entry is processed
--   inventory    which inventory to walk
--   rate_key     which legacy setting or thermal tier controls it
--   fixed_rate   immutable drone tier rate
--   shared_thermal   use the owning force's research progression
local TRACKED = {}
local TRANSPORT_DEPOT_BUILD_NAMES = script.active_mods[transport_drones.mod_name]
    and transport_drones.build_by_name or {}

local function describe(names, spec)
    for _, name in pairs(names) do
        TRACKED[name] = spec
    end
end

-- In PyIndustry, preservation-warehouse is retained as a legacy migration
-- source; the canonical powered freezer is the generated Py warehouse.
-- Without PyIndustry, the established preservation-warehouse identity is the
-- canonical standalone freezer and uses gradual cold-state accounting.
if prototypes.entity["freezing-py-warehouse-basic"] then
    describe({ "preservation-warehouse" },
             { kind = "warehouse", rate_key = "warehouse",
               inventory = defines.inventory.chest })
else
    describe({ "preservation-warehouse" },
             { kind = "warehouse", inventory = defines.inventory.chest, cold = true })
end

-- Freezing cargo bays and unloading bays do not hold items themselves; they
-- grant capacity to the platform hub, which is what actually gets preserved.
describe({ "preservation-platform-warehouse",
           "preservation-platform-unloading-bay" },
         { kind = "bay" })

-- Build descriptors once. No equipment/technology lookup occurs on tick.
-- Powered freezing uses a native electrical buffer and integrated recovery.
local function describe_thermal_equipment()
    for _, equipment in ipairs(thermal.equipment) do
        local inventory
        if equipment.type == "cargo-wagon" then
            inventory = defines.inventory.cargo_wagon
        elseif equipment.kind == "container" then
            inventory = defines.inventory.chest
        end
        TRACKED[thermal.variant_name(equipment)] = {
            kind = equipment.kind,
            inventory = inventory,
            shared_thermal = true,
        }
        if equipment.freezing then
            TRACKED[thermal.variant_name(equipment, 4)] = {
                kind = "warehouse", inventory = inventory, cold = true,
            }
        end
    end
end

-- Transport Drones' machine entities own separate cargo containers. Track
-- only the supply front chest and request stock chest, never declaration or
-- drone inventories. Their preservation rate is fixed by the depot tier.
local function describe_transport_drones_equipment()
    if not script.active_mods[transport_drones.mod_name] then return end
    for tier = 1, transport_drones.tier_count do
        local tier_spec = thermal.tiers[tier]
        local spec = {
            kind = "container",
            inventory = defines.inventory.chest,
            rate_key = tier_spec.rate_key,
            fixed_rate = tier_spec.rate,
        }
        local supply = transport_drones.supply[tier]
        local request = transport_drones.request[tier]
        for _, quality in ipairs(transport_drones.qualities) do
            TRACKED[supply.chests[quality.level]] = spec
            TRACKED[request.stock[quality.level]] = spec
        end
    end
end

--- The tracked names that exist in this game, as a find_entities_filtered list.
-- The stack inserter needs Space Age and the unloading bay additionally needs
-- Factorio 2.1; filtering on the prototype covers both without version guards.
local function tracked_names()
    local present = {}
    for name in pairs(TRACKED) do
        if prototypes.entity[name] then present[#present + 1] = name end
    end
    table.sort(present)  -- pairs() order is not stable across saves
    return present
end

---- Runtime events ----

--- Start tracking an entity, creating whatever it needs to work.
local function track(entity)
    local spec = TRACKED[entity.name]
    if not spec then return end

    if spec.kind == "bay" then
        local hub = entity.cargo_bay_connection_owner
        if hub and hub.valid then executor.refresh_platform(hub, game.tick) end
        return
    end

    -- Build notifications can be raised again for the same entity. The
    -- scheduler already deduplicates keys, so check before creating a proxy.
    if scheduler.entry_for(entity.unit_number) then return end

    if not spec.inventory then
        local entry = {
            key = entity.unit_number,
            kind = spec.kind,
            rate_key = spec.rate_key,
            fixed_rate = spec.fixed_rate,
            shared_thermal = spec.shared_thermal,
            force_index = spec.shared_thermal and entity.force.index or nil,
            entity = entity,
            stack_state_ready = spec.kind == "inserter",
            work = spec.kind == "loader" and 2 or nil,
        }
        scheduler.queue_add(entry)
        return
    end

    local proxy, heat_proxy, cold_state, base_power_usage, base_input_flow_limit
    if spec.kind == "warehouse" then
        proxy = entity.surface.create_entity {
            name = spec.cold and config.COLD_PROXY_NAME or config.PROXY_NAME,
            position = entity.position,
            force = entity.force,
        }
        if not proxy then return end
        if spec.cold then
            proxy.electric_interface_mode = defines.electric_interface_mode.secondary_input
            proxy.energy = 0
            if script.active_mods["space-age"] and entity.surface.platform then
                heat_proxy = entity.surface.create_entity {
                    name = config.HEAT_PROXY_NAME,
                    position = entity.position,
                    force = entity.force,
                }
                assert(heat_proxy, "Could not create the Space Age freezer heat proxy")
                heat_proxy.energy = heat_proxy.electric_buffer_size
            end
            cold_state = cold.new(proxy.electric_buffer_size, 0, game.tick)
            base_power_usage = proxy.power_usage
            -- The EII runtime limit is the sole input cap. The energy-source
            -- prototype intentionally has no second buffer-recharge limit.
            base_input_flow_limit = base_power_usage * 3 / 60
            proxy.input_flow_limit = base_input_flow_limit
            thermal_research.apply_freezer(proxy, entity.force,
                base_power_usage, base_input_flow_limit)
        end
    end

    -- Split a large inventory into one entry per slot range, so no single visit
    -- can cost more than MAX_ENTRY_SLOTS however big the container is.
    local inv = entity.get_inventory(spec.inventory)
    local slots = inv and #inv or 1
    local max_slots = config.MAX_ENTRY_SLOTS
    for chunk = 0, floor((slots - 1) / max_slots) do
        local from = chunk * max_slots + 1
        local to = from + max_slots - 1
        local entry = {
            key = scheduler.chunk_key(entity.unit_number, chunk),
            kind = spec.kind,
            rate_key = spec.rate_key,
            fixed_rate = spec.fixed_rate,
            shared_thermal = spec.shared_thermal,
            force_index = spec.shared_thermal and entity.force.index or nil,
            entity = entity,
            uid = entity.unit_number,
            proxy = proxy,
            heat_proxy = heat_proxy,
            cold_state = cold_state,
            cold_seen = cold_state and 0 or nil,
            base_power_usage = base_power_usage,
            base_input_flow_limit = base_input_flow_limit,
            inventory = spec.inventory,
            from = from,
            to = to < slots and to or slots,
        }
        if spec.kind == "container" or spec.kind == "warehouse" then
            entry.slot_state = {}
            entry.slot_state_ready = true
        end
        if spec.kind == "warehouse" and not cold_state and from == 1 then
            entry.powered = proxy.energy > config.WAREHOUSE_ENERGY
        end
        scheduler.queue_add(entry)
    end

    if config.probes_on then
        executor.probe_add {
            entity = entity,
            inventory = spec.inventory,
            uid = entity.unit_number,
        }
    end
end

-- Transport Drones creates its cargo chest from the depot build handler using
-- surface.create_entity, so the companion does not raise its own build event.
-- Defer one exact-position lookup by one tick; this is not a world scan.
--
-- Use a persistent FIFO linked by unit number. The previous map-based
-- implementation enumerated and sorted the entire backlog on every tick,
-- even though it only processed 50 entries. This queue makes enqueue and
-- dequeue O(1), with at most 50 records and exact-position lookups per tick.
local function append_transport_drone_discovery(queue, unit_number, record)
    if queue.records[unit_number] then return end
    record.next_unit_number = nil
    queue.records[unit_number] = record
    if queue.tail then
        local tail = assert(queue.records[queue.tail],
            "Transport Drones discovery queue lost its tail")
        tail.next_unit_number = unit_number
    else
        queue.head = unit_number
    end
    queue.tail = unit_number
end

local function queue_transport_drone_discovery(entity, depot_spec, tick)
    local unit_number = entity.unit_number
    if not unit_number then return end
    local queue = storage.transport_drone_depot_discovery
    if not queue then
        queue = {head = nil, tail = nil, records = {}}
        storage.transport_drone_depot_discovery = queue
    end
    if queue.records[unit_number] then return end

    append_transport_drone_discovery(queue, unit_number, {
        surface_index = entity.surface.index,
        position = {x = entity.position.x, y = entity.position.y},
        family = depot_spec.family,
        tier = depot_spec.tier,
        due_tick = (tick or game.tick) + 1,
    })
end

local MAX_TRANSPORT_DRONE_DISCOVERIES_PER_TICK = 50

local function discover_transport_drone_cargo(tick)
    local queue = storage.transport_drone_depot_discovery
    if not queue then return end

    local processed = 0
    while queue.head and processed < MAX_TRANSPORT_DRONE_DISCOVERIES_PER_TICK do
        local unit_number = queue.head
        local record = assert(queue.records[unit_number],
            "Transport Drones discovery queue lost its head")
        if not record.cancelled and record.due_tick > tick then break end

        queue.head = record.next_unit_number
        if not queue.head then queue.tail = nil end
        queue.records[unit_number] = nil
        record.next_unit_number = nil
        processed = processed + 1

        if not record.cancelled then
            local surface = game.surfaces[record.surface_index]
            if surface and surface.valid then
                local depot = record.family == "supply"
                    and transport_drones.supply[record.tier]
                    or transport_drones.request[record.tier]
                local found = surface.find_entities_filtered {
                    position = record.position,
                    name = depot.cargo_names,
                }
                if #found == 1 then
                    track(found[1])
                else
                    log("pyColdChainLogistics: Transport Drones cargo discovery failed for "
                        .. record.family .. " Mk" .. record.tier
                        .. " depot " .. unit_number .. "; expected one companion, found "
                        .. #found)
                end
            else
                log("pyColdChainLogistics: Transport Drones cargo discovery lost surface for depot "
                    .. unit_number)
            end
        end
    end

    if not queue.head then
        storage.transport_drone_depot_discovery = nil
    end
end

--- @function OnEntityCreated
-- on_entity_cloned reports the new entity as `destination`; without it a
-- cloned freezer was never tracked.
local function OnEntityCreated(event)
    local entity = event.created_entity or event.entity or event.destination
    if not (entity and entity.valid) then return end

    local depot_spec = TRANSPORT_DEPOT_BUILD_NAMES[entity.name]
    if depot_spec then
        queue_transport_drone_discovery(entity, depot_spec, event.tick)
        return
    end

    if portable_pods.is_machine(entity.name) then
        portable_pods.track(entity)
        return
    end

    local spec = TRACKED[entity.name]
    if spec then
        track(entity)
    elseif entity.type == "cargo-bay" then
        -- A newly connected ordinary bay can bring an older freezing bay into
        -- the hub's connected set, so refresh on every cargo-bay construction.
        local hub = entity.cargo_bay_connection_owner
        if hub and hub.valid then executor.refresh_platform(hub, event.tick) end
    end
end

--- @function OnTrainCreated
-- Rolling stock can appear without any build event. Subsurface carries a train
-- through a tunnel by create_entity-ing a copy of each carriage on the far
-- surface and destroy()-ing the original, and neither half raises one, so a
-- preservation wagon came out the other end untracked and silently stopped
-- preserving its cargo from its first transit onwards.
local function OnTrainCreated(event)
    local train = event.train
    if not (train and train.valid) then return end
    for _, carriage in pairs(train.carriages) do
        -- Chunk 0 keeps the bare unit_number, so that is what to test for.
        if carriage.valid and TRACKED[carriage.name]
            and not scheduler.entry_for(carriage.unit_number) then
            track(carriage)
        end
    end
end

--- @function OnEntityRemoved
local function OnEntityRemoved(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end

    if entity.type == "cargo-bay" then
        local hub = entity.cargo_bay_connection_owner
        if not (hub and hub.valid and hub.type == "space-platform-hub") then
            local platform = entity.surface.platform
            hub = platform and platform.hub
        end
        if hub and hub.valid then
            executor.refresh_platform(hub, event.tick, entity)
        end
        return
    end

    if TRANSPORT_DEPOT_BUILD_NAMES[entity.name] then
        local queue = storage.transport_drone_depot_discovery
        local record = queue and queue.records[entity.unit_number]
        if record then record.cancelled = true end
        return
    end

    if portable_pods.is_machine(entity.name) then
        portable_pods.remove(entity)
        return
    end

    local spec = TRACKED[entity.name]
    if not spec then return end

    local entry = scheduler.entry_for(entity.unit_number)
    if entry and entry.proxy and entry.proxy.valid then entry.proxy.destroy() end
    if entry and entry.heat_proxy and entry.heat_proxy.valid then entry.heat_proxy.destroy() end
    executor.probe_remove(entity.unit_number)
    for _, key in pairs(scheduler.chunk_keys(entity.unit_number)) do
        executor.forget(key)
        scheduler.queue_remove(key)
    end
end

--- Re-check a container a player just moved items in or out of.
--
-- Nothing tells a mod that an item entered a chest, so a stack put into a
-- freezer is invisible until that container's next visit. Drop one in with
-- less life left than that and it spoils inside a working freezer. Player
-- transfers are observable though, and rare enough to act on directly: one
-- player action touches one container, where priming in bulk would hand back
-- the very stall this scheduler exists to avoid.
--
-- `last` is deliberately untouched. The executor compares slot signatures
-- on the next walk and does not preserve a changed stack for the interval
-- before it was observed.
--
-- @function OnPlayerMovedItems
local function OnPlayerMovedItems(event)
    local entity = event.entity
    if not (entity and entity.valid and entity.unit_number) then return end

    -- Every chunk, since the stack could have landed in any slot, and every
    -- kind - a nearly-spoiled stack dropped into a refrigerator needs its
    -- deadline learned just as urgently as one dropped into a freezer.
    -- Dropping the item count also stops the large-factory skip
    -- short-circuiting the very visit that was asked for.
    for _, key in pairs(scheduler.chunk_keys(entity.unit_number)) do
        local entry = scheduler.entry_for(key)
        if entry then
            entry.count = nil
            scheduler.expedite(entry, event.tick)
        end
    end
end

--- Reset timing data when code is updated without an info.json version change.
-- This also covers development copies where Factorio does not raise
-- on_configuration_changed for a same-version source edit.
local function reset_preservation_timing(tick)
    executor.reset_rate_history(tick)
    for _, entry in pairs(storage.queue) do
        -- Same-version development updates may change an entity's tracking
        -- descriptor without a Factorio configuration-change event. Refresh
        -- the cached descriptor before resetting its timing baseline.
        local entity = entry.entity
        local spec = entity and entity.valid and TRACKED[entity.name]
        if spec then
            entry.kind = spec.kind
            entry.inventory = spec.inventory
            entry.rate_key = spec.rate_key
            entry.fixed_rate = spec.fixed_rate
            entry.shared_thermal = spec.shared_thermal
            entry.force_index = spec.shared_thermal and entity.force.index or nil
        end
        entry.last = tick
        entry.count = nil
        if entry.kind == "container" or entry.kind == "warehouse"
            or entry.kind == "platform" then
            entry.slot_state = {}
            entry.slot_state_ready = false
        elseif entry.kind == "loader" then
            entry.line_state = nil
        elseif entry.kind == "inserter" then
            entry.stack_state = nil
            entry.stack_state_ready = false
        end
        if entry.cold_state then
            local state = entry.cold_state
            if entry.from == 1 and entity and entity.valid then
                local previous = entry.proxy
                local energy = previous and previous.valid and previous.energy or 0
                if previous and previous.valid then previous.destroy() end
                local proxy = entity.surface.create_entity {
                    name = config.COLD_PROXY_NAME,
                    position = entity.position,
                    force = entity.force,
                }
                assert(proxy, "Could not rebuild the cold-chain power interface")
                proxy.electric_interface_mode = defines.electric_interface_mode.secondary_input
                proxy.energy = math.min(energy, proxy.electric_buffer_size)
                local base_power_usage = proxy.power_usage
                local base_input_flow_limit = base_power_usage * 3 / 60
                proxy.input_flow_limit = base_input_flow_limit
                thermal_research.apply_freezer(proxy, entity.force,
                    base_power_usage, base_input_flow_limit)
                local previous_heat_proxy = entry.heat_proxy
                if previous_heat_proxy and previous_heat_proxy.valid then previous_heat_proxy.destroy() end
                local heat_proxy
                if script.active_mods["space-age"] and entity.surface.platform then
                    heat_proxy = entity.surface.create_entity {
                        name = config.HEAT_PROXY_NAME,
                        position = entity.position,
                        force = entity.force,
                    }
                    assert(heat_proxy, "Could not rebuild the Space Age freezer heat proxy")
                    heat_proxy.energy = heat_proxy.electric_buffer_size
                end
                state.capacity = proxy.electric_buffer_size
                state.level = cold.level(proxy.energy, state.capacity)
                state.total, state.tick = 0, tick
                for _, key in ipairs(scheduler.chunk_keys(entry.uid)) do
                    local chunk = scheduler.entry_for(key)
                    if chunk then
                        chunk.proxy = proxy
                        chunk.heat_proxy = heat_proxy
                        chunk.base_power_usage = base_power_usage
                        chunk.base_input_flow_limit = base_input_flow_limit
                        chunk.cold_state = state
                        chunk.cold_seen = 0
                    end
                end
            else
                entry.cold_seen = 0
            end
        elseif entry.kind == "warehouse" then
            local proxy = entry.proxy
            entry.powered = proxy and proxy.valid
                and proxy.energy > config.WAREHOUSE_ENERGY or false
        end
    end
end

--- @function OnTick
local function OnTick(event)
    -- The state-version check below also covers development updates where
    -- Factorio does not raise on_configuration_changed for a same-version edit.
    scheduler.init_state()
    local history = storage.preservation_rate_history
    local state_changed = storage.preservation_state_version ~= PRESERVATION_STATE_VERSION
        or not history or #history == 0
    if state_changed then
        storage.preservation_state_version = PRESERVATION_STATE_VERSION
        reset_preservation_timing(event.tick)
        -- Same-version development updates can change both tracked descriptors
        -- and recipe gates; refresh force recipe state with the new schema.
        unlocks.sync_all()
    end
    executor.ensure_rate_history(event.tick)
    -- One-time initialization for same-version development upgrades.
    if not storage.force_thermal_history then unlocks.sync_all() end
    executor.check_warehouse_power(event.tick)
    discover_transport_drone_cargo(event.tick)
    if config.probes_on then executor.run_probes(event.tick) end
    scheduler.tick(event.tick, process_scheduled_entry)
end

--- @function OnSurfaceRenamed
-- Platform entries and their probes are keyed by surface name; follow it.
local function OnSurfaceRenamed(event)
    -- Release inventory and slot handles under both sets of chunk keys.
    for _, name in ipairs({event.old_name, event.new_name}) do
        local chunk = 0
        while true do
            local key = scheduler.platform_key(name, chunk)
            if not scheduler.entry_for(key) then break end
            executor.forget(key)
            chunk = chunk + 1
        end
    end
    scheduler.rename_surface(event.old_name, event.new_name)
    executor.probe_rename_surface(event.old_name, event.new_name)
end

--- Match the probe ring to config.probes_on.
--
-- probes_on only changes at load boundaries in practice (it depends on which
-- prototypes can spoil), but a save from before the ring existed needs its
-- tables created, and probe_add is idempotent, so re-syncing is always safe.
local function sync_probes()
    storage.probes = storage.probes or {}
    storage.probe_index = storage.probe_index or {}
    if not config.probes_on then
        storage.probes, storage.probe_index = {}, {}
        storage.probe_acc, storage.probe_cursor = 0, 1
        return
    end

    for _, entry in pairs(storage.queue) do
        if entry.kind == "platform" then
            executor.probe_add { surface = entry.surface }
        elseif portable_pods.is_entry(entry) and entry.entity and entry.entity.valid then
            executor.probe_add {
                entity = entry.entity,
                inventory = defines.inventory.chest,
                uid = entry.entity.unit_number,
            }
        elseif entry.inventory and entry.entity and entry.entity.valid then
            executor.probe_add {
                entity = entry.entity,
                inventory = entry.inventory,
                uid = entry.uid or entry.entity.unit_number,
            }
        end
    end
end

--- @function OnSettingsChanged
local function OnSettingsChanged(event)
    local previous_rates = config.rates
    config.refresh()

    -- Legacy rate migration writes runtime settings during configuration
    -- changes. A pre-scheduler save has no queue yet, and the ensuing
    -- migration/init_entities pass builds fresh entries and rate history
    -- from the migrated settings. Do not reschedule or probe nonexistent state.
    if not storage.queue then return end

    local rates_changed = false
    for key, rate in pairs(config.rates) do
        if previous_rates[key] ~= rate then
            rates_changed = true
            break
        end
    end

    if rates_changed then
        local tick = event and event.tick or game.tick
        executor.record_rate_change(tick, previous_rates, config.rates)
        for _, entry in pairs(storage.queue) do
            entry.count = nil
            scheduler.expedite(entry, tick)
        end
    end

    sync_probes()
end

---- Initialisation ----

--- Rebuild the queue from scratch by scanning every surface.
--
-- Retain deadlines, last-visit ticks and slot signatures across ordinary
-- configuration changes. A storage-schema migration resets timing baselines
-- because older saves have no slot signatures or rate history. Warehouse
-- timing always restarts because its power proxy is recreated.
local function init_entities(reset_timing)
    local memory = {}
    if storage.queue then
        for _, entry in pairs(storage.queue) do
            if entry.kind ~= "probe" then
                memory[entry.key] = {
                    deadline = entry.deadline,
                    last = entry.last,
                    slot_state = entry.slot_state,
                    slot_state_ready = entry.slot_state_ready,
                    stack_state = entry.stack_state,
                    stack_state_ready = entry.stack_state_ready,
                    bay_signature = entry.bay_signature,
                }
                -- Preserve the charge of an existing warehouse when its
                -- power proxy is rebuilt. Only its first chunk owns it.
                if entry.kind == "warehouse" and entry.from == 1
                    and entry.proxy and entry.proxy.valid then
                    memory[entry.key].warehouse_energy = entry.proxy.energy
                end
            end
        end
    end

    scheduler.reset_state()
    -- Existing cargo chests are found by the scan below; pending one-tick
    -- discoveries from the previous configuration are therefore redundant.
    -- The configuration-change scan below rediscovers any existing cargo
    -- chests, so pending one-tick build notifications need not survive an update.
    storage.transport_drone_depot_discovery = nil
    portable_pods.rebuild_all()
    executor.rebuild_portable_pods(reset_timing)

    local names = tracked_names()
    if #names == 0 then return end

    for _, surface in pairs(game.surfaces) do
        local entities = surface.find_entities_filtered { name = names }
        -- Pre-queue saves (or a missing queue entry) can still have a charged
        -- native proxy. Recover that charge before clearing the old proxies.
        for _, entity in pairs(entities) do
            local spec = TRACKED[entity.name]
            if spec.kind == "warehouse" then
                local known = memory[entity.unit_number]
                if not known or known.warehouse_energy == nil then
                    local proxy = surface.find_entity(
                        spec.cold and config.COLD_PROXY_NAME or config.PROXY_NAME, entity.position)
                    if proxy and proxy.force == entity.force then
                        known = known or {}
                        known.warehouse_energy = proxy.energy
                        memory[entity.unit_number] = known
                    end
                end
            end
        end
        local proxy_names = {config.PROXY_NAME, config.COLD_PROXY_NAME}
        if script.active_mods["space-age"] then
            proxy_names[#proxy_names + 1] = config.HEAT_PROXY_NAME
        end
        for _, proxy in pairs(surface.find_entities_filtered {name = proxy_names}) do
            proxy.destroy()
        end
        for _, entity in pairs(entities) do
            track(entity)
        end
    end

    local now = game.tick
    for _, entry in pairs(storage.queue) do
        local known = memory[entry.key]
        if known and entry.kind ~= "portable-pod" then
            entry.deadline = known.deadline

            if entry.kind == "warehouse" then
                if known.warehouse_energy ~= nil and entry.proxy and entry.proxy.valid then
                    entry.proxy.energy = math.min(known.warehouse_energy,
                        entry.proxy.electric_buffer_size)
                end
                if reset_timing or not known.slot_state_ready then
                    entry.slot_state = {}
                    entry.slot_state_ready = false
                else
                    entry.slot_state = known.slot_state or {}
                    entry.slot_state_ready = true
                end
                -- The power proxy was recreated above. Start a new power
                -- interval rather than crediting time before that proxy existed.
                entry.last = now
                if entry.cold_state then
                    if entry.from == 1 then
                        local state = entry.cold_state
                        state.level = cold.level(entry.proxy.energy, state.capacity)
                        state.total, state.tick = 0, now
                    end
                    entry.cold_seen = 0
                else
                    entry.powered = entry.proxy and entry.proxy.valid
                        and entry.proxy.energy > config.WAREHOUSE_ENERGY or false
                end

            elseif entry.kind == "container" then
                if reset_timing or not known.slot_state_ready then
                    entry.slot_state = {}
                    entry.slot_state_ready = false
                    entry.last = now
                else
                    entry.slot_state = known.slot_state or {}
                    entry.slot_state_ready = true
                    if known.last and known.last < entry.last then
                        entry.last = known.last
                    end
                end

            elseif entry.kind == "platform" then
                if reset_timing or not known.slot_state_ready
                    or known.bay_signature ~= entry.bay_signature then
                    entry.deadline = nil
                    entry.slot_state = {}
                    entry.slot_state_ready = false
                    entry.last = now
                else
                    entry.slot_state = known.slot_state or {}
                    entry.slot_state_ready = true
                    if known.last and known.last < entry.last then
                        entry.last = known.last
                    end
                end

            elseif entry.kind == "inserter" then
                if reset_timing or not known.stack_state_ready then
                    entry.stack_state = nil
                    entry.stack_state_ready = false
                    entry.last = now
                else
                    entry.stack_state = known.stack_state
                    entry.stack_state_ready = true
                    if known.last and known.last < entry.last then
                        entry.last = known.last
                    end
                end

            elseif reset_timing then
                entry.last = now
            elseif known.last and known.last < entry.last then
                entry.last = known.last
            end

            if entry.deadline then
                local when = entry.deadline - config.SAFETY
                if when < now then when = now end
                scheduler.expedite(entry, when)
            end
        end
    end
end

--- Initialise or migrate the preservation timing data stored in the save.
-- The first version with slot snapshots and rate history cannot reconstruct
-- those values for existing entries, so it starts their timing baseline now.
local function migrate_storage()
    local history = storage.preservation_rate_history
    local history_missing = not history or #history == 0

    if storage.preservation_state_version == PRESERVATION_STATE_VERSION then
        executor.ensure_rate_history(game.tick)
        return history_missing
    end

    storage.preservation_state_version = PRESERVATION_STATE_VERSION
    executor.reset_rate_history(game.tick)
    return true
end

local function init_events()
    if script.active_mods["aai-loaders"] then
        thermal.add_aai_loaders(prototypes.get_entity_filtered{{filter = "type", type = "loader-1x1"}})
    end
    describe_thermal_equipment()
    describe_transport_drones_equipment()
    config.refresh()
    executor.init_cache()

    local filter = {}
    for _, name in pairs(tracked_names()) do
        filter[#filter + 1] = { filter = "name", name = name }
    end
    for _, name in ipairs(portable_pods.names()) do
        filter[#filter + 1] = { filter = "name", name = name }
    end
    local depot_names = {}
    for name in pairs(TRANSPORT_DEPOT_BUILD_NAMES) do
        depot_names[#depot_names + 1] = name
    end
    table.sort(depot_names)
    for _, name in ipairs(depot_names) do
        filter[#filter + 1] = { filter = "name", name = name }
    end
    -- Track ordinary cargo bays too: they can connect or disconnect a freezing
    -- bay and shift the slot ranges contributed by bays later in the chain.
    filter[#filter + 1] = { filter = "type", type = "cargo-bay" }

    -- An area clone can copy the invisible proxy as well as the warehouse.
    -- The warehouse's build path owns a new proxy regardless of clone order.
    local clone_filter = {table.unpack(filter)}
    clone_filter[#clone_filter + 1] = { filter = "name", name = config.PROXY_NAME }
    clone_filter[#clone_filter + 1] = { filter = "name", name = config.COLD_PROXY_NAME }
    for _, name in ipairs(portable_pods.helper_names()) do
        clone_filter[#clone_filter + 1] = { filter = "name", name = name }
    end
    script.on_event(defines.events.on_entity_cloned, function(event)
        local destination = event.destination
        if not destination.valid then return end
        if destination.name == config.PROXY_NAME or destination.name == config.COLD_PROXY_NAME
            or portable_pods.is_helper(destination.name) then
            destination.destroy()
        else
            OnEntityCreated(event)
        end
    end, clone_filter)

    for _, event in pairs {
        defines.events.on_built_entity,                 -- player built
        defines.events.on_robot_built_entity,           -- robot built
        defines.events.on_space_platform_built_entity,  -- space platform
        defines.events.script_raised_built,             -- script created
        defines.events.script_raised_revive,            -- revived
    } do
        script.on_event(event, OnEntityCreated, filter)
    end

    for _, event in pairs {
        defines.events.on_player_mined_entity,          -- player removed
        defines.events.on_robot_mined_entity,           -- robot removed
        defines.events.on_space_platform_mined_entity,  -- space platform
        defines.events.on_entity_died,                  -- destroyed
        defines.events.script_raised_destroy,           -- script removed
    } do
        script.on_event(event, OnEntityRemoved, filter)
    end

    -- The only item movement into a container a mod can observe. Unfiltered
    -- because both carry an arbitrary entity; the handler drops anything it is
    -- not already tracking in one lookup.
    script.on_event(defines.events.on_player_fast_transferred, OnPlayerMovedItems)
    script.on_event(defines.events.on_gui_closed, OnPlayerMovedItems)

    script.on_event(defines.events.on_tick, OnTick)
    script.on_event(defines.events.on_object_destroyed, executor.portable_pod_destroyed)
    -- The only notice a mod gets that rolling stock exists when whatever built
    -- it raised no build event. Unfiltered: the event carries no entity to
    -- filter on, and the handler drops a train of untracked carriages in one
    -- lookup each.
    script.on_event(defines.events.on_train_created, OnTrainCreated)
    script.on_event(defines.events.on_surface_renamed, OnSurfaceRenamed)
    script.on_event(defines.events.on_runtime_mod_setting_changed, OnSettingsChanged)
    unlocks.register_events()
end

---- Lifecycle ----

script.on_load(init_events)

script.on_init(function()
    legacy.migrate()
    scheduler.init_state()
    init_events()
    local reset_timing = migrate_storage()
    init_entities(reset_timing)
    unlocks.sync_all()
end)

script.on_configuration_changed(function(event)
    legacy.migrate(event)
    config.refresh()
    scheduler.init_state()
    init_events()
    local reset_timing = migrate_storage()
    init_entities(reset_timing)
    unlocks.sync_all()
end)

-- Register the regression suite only when Factorio Test is enabled. It is not
-- a runtime dependency and has no effect in an ordinary game.
if script.active_mods["factorio-test"] then
    local test_files = { "tests.compatibility" }
    if script.active_mods["space-age"] then
        test_files[#test_files + 1] = "tests.preservation"
    end
    require("__factorio-test__/init")(test_files)
end

-- Native headless Py decay experiment; the normal runtime never registers it.
if script.active_mods["py-cold-chain-decay-test"] and script.test_arg == "py-decay" then
    require("tests.py-preservation")
end
