--- The executor: every Lua<->C++ inventory crossing the mod makes.
--
-- A visit is one fused pass: it reads each stack once and, in that same pass,
-- rewrites its spoil tick, learns the range's earliest deadline and counts the
-- real cost to bill the scheduler. Reading and writing are not split into
-- separate passes - measured, a second pass re-pays the LuaItemStack creation
-- per slot and costs ~60% more than doing both at once.
--
-- Two properties make visiting safe at any time. Recovery is derived from the
-- time actually elapsed since an entry was last visited, but it is applied only
-- to stacks whose slot signature still matches the previous visit. A changed
-- stack becomes the new baseline without receiving recovery for the interval
-- before it was observed. And a visit is charged what it really cost rather
-- than a prediction. The scheduler permits at most one due entry beyond the
-- available credit and carries that overrun forward as negative credit.
--
-- @module script.executor

local config = require("script.config")
local scheduler = require("script.scheduler")

local floor = math.floor

local FRESHNESS_MARGIN = config.FRESHNESS_MARGIN
local SKIP_DRIFT = config.SKIP_DRIFT
local quality_enabled = script.feature_flags.quality

local executor = {}

---- Stack handle cache ----

-- Indexing an inventory (`inv[i]`) creates a fresh LuaItemStack userdata each
-- time; measured, that creation is ~40% of a fused walk and all of its GC
-- churn. A slot handle stays valid as long as its inventory does, so they are
-- built once and reused across walks: 2.10 -> 1.04 us per slot.
--
-- Keyed by entry key - one array per slot range - and filled lazily INSIDE
-- the walk, one slot as it is examined. That way creation is billed as part
-- of the visit that needed it, a capped walk builds handles only as far as
-- it actually reached, and no visit can build more than it walks, whichever
-- chunk of a large container comes due first. alive() drops dead entities
-- before any walk, and a valid entity implies valid handles. Module-local
-- and rebuilt lazily after every load - handles must never reach `storage`.
local stack_handles = {}

-- LuaInventory handles, same lifecycle, same keys (entry.key for walk
-- entries, unit_number for container probes). Each get_inventory call is a
-- method LOOKUP, and in this engine every method lookup mints a fresh
-- ~90-byte closure besides the ~60-byte inventory userdata; cached, the
-- steady state pays neither.
local inv_handles = {}

--- The cached inventory handle for this key, revalidated on every use.
local function inv_for(key, entity, inventory)
    local inv = inv_handles[key]
    if inv and inv.valid then return inv end
    inv = entity.get_inventory(inventory)
    inv_handles[key] = inv
    return inv
end

--- The (lazily filled) handle array for one entry's slot range.
local function stacks_for(key)
    local stacks = stack_handles[key]
    if not stacks then
        stacks = {}
        stack_handles[key] = stacks
    end
    return stacks
end

--- Drop one entry's cached handles (its entity was removed or replaced).
function executor.forget(key)
    if key then
        stack_handles[key] = nil
        inv_handles[key] = nil
    end
end

---- Prototype cache ----

local preservable = {} -- item name -> whether preservation may extend its spoil tick
local bay_bonus = {}   -- bay prototype -> quality name -> slots it grants

local eligible_prototype = require("script.preservation-eligibility")

function executor.init_cache()
    stack_handles = {}
    inv_handles = {}
    preservable = {}
    bay_bonus = {}
    local worst_quality = 1
    local ok = pcall(function()
        for _, quality in pairs(prototypes.quality) do
            local multiplier = quality.spoil_ticks_multiplier
            if multiplier < worst_quality then worst_quality = multiplier end
        end
    end)
    if not ok then worst_quality = 1 end

    -- The shortest eligible spoil life, quality-adjusted: the number the
    -- config derives the discovery guarantee from. nil when nothing eligible spoils.
    local min_spoil
    for name, proto in pairs(prototypes.item) do
        local ticks = proto.get_spoil_ticks()
        if ticks > 0 then
            local can_preserve = eligible_prototype(name, proto)
            preservable[name] = can_preserve
            if can_preserve and (not min_spoil or ticks < min_spoil) then
                min_spoil = ticks
            end
        end
    end
    if min_spoil and worst_quality < 1 then
        min_spoil = floor(min_spoil * worst_quality)
    end
    config.set_min_spoil(min_spoil)
end

--- Whether an item is eligible for preservation.
-- Nuclear decay and the approved non-biological Py transformations retain
-- their natural decay rate, regardless of preservation equipment.
-- Spoilable prototypes are cached at load. The platform probe also sees
-- ordinary items, so it lazily caches those negative results when encountered.
local function item_is_preservable(name)
    local can_preserve = preservable[name]
    if can_preserve == nil then
        local proto = prototypes.item[name]
        can_preserve = proto ~= nil and proto.get_spoil_ticks() > 0
            and eligible_prototype(name, proto)
        preservable[name] = can_preserve
    end
    return can_preserve
end




function executor.is_preservable(name)
    return item_is_preservable(name)
end

---- Preserving stacks ----

--- Push one stack's spoil time back, never past brand new.
--
-- The "brand new" ceiling needs the item's full spoil life - which depends
-- on its prototype AND its quality. Asking for either allocates: reading
-- `stack.prototype` or `stack.quality` mints a ~60-byte userdata per call,
-- which at scale made the garbage collector sweep the whole retained handle
-- set every few hundred ticks. The life is instead derived from two FREE
-- number reads: spoil_percent tells how far along the item is, so
-- remaining / (1 - percent) IS the full life, exact across every quality
-- and mod (verified to zero error against get_spoil_ticks). No prototype
-- cache, no quality detection, no per-slot allocation.
--
-- @param stack LuaItemStack, already known to be valid_for_read
-- @return number|nil The tick it will now spoil on, or nil if it cannot spoil
local function preserve_stack(stack, recover, tick)
    local current = stack.spoil_tick
    if current <= 0 then return nil end

    local share = 1 - stack.spoil_percent
    if share > 0 then
        local limit = tick + floor((current - tick) / share + 0.5)
            - FRESHNESS_MARGIN
        if current < limit then
            local extended = current + recover
            current = extended < limit and extended or limit
            stack.spoil_tick = current
        end
    end
    return current
end

--- Walk one slot range of an inventory, preserving what can spoil.
--
-- The earliest spoil tick falls out of values the pass reads anyway, so every
-- kind reports it and the scheduler shortens the period of whatever holds
-- something close to dying. For freezers that keeps the no-spoil promise; for
-- refrigerators and wagons it makes a dying item's last stretch exact - the
-- slowdown must be applied before the raw spoil tick arrives, or the item
-- dies early inside a working fridge.
--
-- @param stacks Cached per-slot handles covering [from, to]
-- @param from,to Slot range this entry owns (a large inventory is split)
-- @param cap Optional limit on how many stacks are preserved
-- @return number Slots examined - the visit's real cost
-- @return number|nil Earliest tick anything in range spoils
local function walk(inv, stacks, from, to, recover, tick, cap,
                    slot_state, slot_state_ready)
    if inv.is_empty() then
        if slot_state then
            for i = from, to do slot_state[i] = nil end
        end
        return 1
    end

    local scanned, preserved = to - from + 1, 0
    local deadline

    -- The body of preserve_stack, inlined. A Lua call per slot measured at 39%
    -- of this loop's total cost - the walk is the one place in the mod where
    -- that is worth the duplicated lines. See preserve_stack for why the
    -- ceiling comes from spoil_percent and not the prototype.
    --
    -- A slot only receives recovery when its signature (item name, stack count,
    -- quality when enabled, and spoil tick) matches the previous visit. A changed stack may contain
    -- items inserted after that visit, so it becomes the new baseline without
    -- receiving recovery for that interval.
    local ceiling = tick - FRESHNESS_MARGIN

    for i = from, to do
        local stack = stacks[i]
        if stack == nil then
            stack = inv[i]
            stacks[i] = stack
        end

        if stack.valid_for_read then
            local spoils_at = stack.spoil_tick
            local name = spoils_at > 0 and stack.name
            local eligible = name and preservable[name]
            if eligible or (eligible == nil and item_is_preservable(name)) then
                local count = stack.count
                local quality
                if quality_enabled then quality = stack.quality.name end
                local previous = slot_state and slot_state[i]
                local unchanged = not slot_state or
                    (slot_state_ready and previous
                     and previous.name == name
                     and previous.count == count
                     and previous.quality == quality
                     and previous.spoil_tick == spoils_at)

                if unchanged then
                    local share = 1 - stack.spoil_percent
                    if share > 0 then
                        local limit = ceiling + floor((spoils_at - tick) / share + 0.5)
                        if spoils_at < limit then
                            local extended = spoils_at + recover
                            spoils_at = extended < limit and extended or limit
                            stack.spoil_tick = spoils_at
                        end
                    end
                end

                if slot_state then
                    local state = previous
                    if not state then
                        state = {}
                        slot_state[i] = state
                    end
                    if not unchanged then
                        state.name = name
                        state.count = count
                        state.quality = quality
                    end
                    state.spoil_tick = spoils_at
                end
            else
                spoils_at = nil
                if slot_state then slot_state[i] = nil end
            end

            if spoils_at then
                if not deadline or spoils_at < deadline then
                    deadline = spoils_at
                end
                preserved = preserved + 1
                if cap and preserved >= cap then
                    scanned = i - from + 1
                    break
                end
            end
        elseif slot_state then
            slot_state[i] = nil
        end
    end
    return scanned, deadline
end

---- Processing one entry ----

--- Ticks of spoilage to undo, given how long since this entry's last visit.
--
-- Deriving recovery from elapsed time rather than a fixed per-pass constant is
-- what lets the scheduler visit whenever it has budget: visited after 60 ticks
-- an entry gets exactly twice the nudge of one visited after 30, so the
-- effective spoil rate is identical either way. Counting whole rate boundaries
-- crossed makes the slowed rate exact without carrying a remainder.
local RATE_KEYS = { "fridge", "warehouse", "platform" }

local RATE_KEY_BY_KIND = {
    container = "fridge",
    warehouse = "warehouse",
    platform = "platform",
}

local cold = require("script.thermal-state")
local research = require("script.thermal-research")
local space_age = script.active_mods["space-age"] ~= nil

local function rate_for(entry)
    if entry.cold_state then return 0 end -- always maintain slot baselines
    if entry.shared_thermal then return research.rate(entry) end
    return entry.fixed_rate or config.rates[entry.rate_key or RATE_KEY_BY_KIND[entry.kind]]
end

local function copy_rates(rates)
    local copy = {}
    for i = 1, #RATE_KEYS do
        local key = RATE_KEYS[i]
        copy[key] = rates[key]
    end
    return copy
end

local function rates_equal(a, b)
    if not (a and b) then return false end
    for i = 1, #RATE_KEYS do
        local key = RATE_KEYS[i]
        if a[key] ~= b[key] then return false end
    end
    return true
end

local function recovery_at_rate(from_tick, to_tick, rate)
    local elapsed = to_tick - from_tick
    if elapsed <= 0 or rate == 1 then return 0 end
    if rate == 0 then return elapsed end

    local aged = floor(to_tick / rate) - floor(from_tick / rate)
    return elapsed - aged
end

--- Preserve the rates that applied to each category during an elapsed interval.
-- Runtime setting changes are recorded as tick/rate-snapshot boundaries.
function executor.reset_rate_history(tick)
    storage.preservation_rate_history = {
        { tick = tick, rates = copy_rates(config.rates) },
    }
    storage.freeze_rate_history = nil
end

function executor.record_rate_change(tick, old_rates, new_rates)
    local history = storage.preservation_rate_history
    if not history or #history == 0 then
        history = {
            { tick = 0, rates = copy_rates(old_rates or config.rates) },
        }
        storage.preservation_rate_history = history
    end

    -- Discard transitions older than every entry's last visit. Keep the rate
    -- snapshot that was active at the oldest outstanding visit as the baseline.
    local earliest = tick
    for _, entry in pairs(storage.queue or {}) do
        if entry.last and entry.last < earliest then
            earliest = entry.last
        end
    end

    local keep = 1
    for i = 2, #history do
        if history[i].tick <= earliest then
            keep = i
        else
            break
        end
    end

    if keep > 1 then
        local trimmed = {}
        for i = keep, #history do
            trimmed[#trimmed + 1] = history[i]
        end
        history = trimmed
        storage.preservation_rate_history = history
    end

    local last = history[#history]
    if last.tick == tick then
        last.rates = copy_rates(new_rates)
    else
        history[#history + 1] = {
            tick = tick,
            rates = copy_rates(new_rates),
        }
    end
end

function executor.ensure_rate_history(tick)
    local history = storage.preservation_rate_history
    if not history or #history == 0 then
        executor.reset_rate_history(tick)
    elseif not rates_equal(history[#history].rates, config.rates) then
        executor.record_rate_change(tick, history[#history].rates, config.rates)
    end
end

--- Ticks of spoilage to undo, given how long since this entry's last visit.
-- Rate changes split the interval so a new setting is never applied
-- retrospectively. Each entry uses its own category's rate.
local function recovery_for(entry, elapsed, tick)
    if entry.cold_state then return cold.recovery(entry, elapsed) end
    local from_tick = tick - elapsed
    if entry.shared_thermal then
        return research.recovery(entry, from_tick, tick, recovery_at_rate)
    end
    -- Transitional drone tiers keep their fixed rate. Legacy refrigerators,
    -- warehouses and platform storage continue to use their global-setting history.
    if entry.fixed_rate then
        return recovery_at_rate(from_tick, tick, entry.fixed_rate)
    end
    local key = entry.rate_key or RATE_KEY_BY_KIND[entry.kind]
    local history = storage.preservation_rate_history
    if not history or #history == 0 then
        return recovery_at_rate(from_tick, tick, config.rates[key])
    end

    local rate = history[1].rates[key]
    local cursor = from_tick
    local recover = 0

    for i = 2, #history do
        local change = history[i]
        if change.tick <= cursor then
            rate = change.rates[key]
        elseif change.tick < tick then
            recover = recover + recovery_at_rate(cursor, change.tick, rate)
            cursor = change.tick
            rate = change.rates[key]
        else
            break
        end
    end

    return recover + recovery_at_rate(cursor, tick, rate)
end

---- Space Age platform slots ----

local PRESERVATION_BAYS = {
    ["preservation-platform-warehouse"] = true,
    ["preservation-platform-unloading-bay"] = true,
}

--- How many slots a cargo bay adds to its hub, adjusted for its own quality.
-- Cached per prototype and quality; neither can change without a reload.
local function bay_capacity(bay)
    local quality = bay.quality
    local name = quality and quality.name or "normal"
    local by_quality = bay_bonus[bay.name]
    if not by_quality then
        by_quality = {}
        bay_bonus[bay.name] = by_quality
    end
    local bonus = by_quality[name]
    if bonus == nil then
        bonus = bay.prototype.get_inventory_size_bonus(name) or 0
        by_quality[name] = bonus
    end
    return bonus
end

--- Rebuild bounded scheduler entries from the hub's actual cargo-bay layout.
-- Factorio exposes one shared inventory. Allocate the quality-adjusted bay
-- bonuses in unit-number order, after the hub's native slots. Ordinary bays
-- advance the cursor without creating work.
function executor.refresh_platform(hub, tick, excluded_bay)
    if not (hub and hub.valid and hub.type == "space-platform-hub") then return end

    local name = hub.surface.name
    local inv = hub.get_inventory(defines.inventory.hub_main)
    local inventory_size = inv and #inv or 0
    local base_size = hub.prototype.get_inventory_size(
        defines.inventory.hub_main, hub.quality.name) or 0
    local connected_bays = hub.get_cargo_bays()
    local bays, freezing_bays, ranges = {}, {}, {}
    local signature = {hub.unit_number, base_size, inventory_size}
    local cursor = base_size + 1
    table.sort(connected_bays, function(a, b) return a.unit_number < b.unit_number end)

    for _, bay in ipairs(connected_bays) do
        if bay ~= excluded_bay and bay.valid and bay.cargo_bay_connection_owner == hub then
            local capacity = bay_capacity(bay)
            bays[#bays + 1] = bay
            signature[#signature + 1] = table.concat({
                bay.unit_number, bay.name, bay.quality.name, capacity,
            }, ":")
            if PRESERVATION_BAYS[bay.name] then
                freezing_bays[#freezing_bays + 1] = bay
                local last = math.min(inventory_size, cursor + capacity - 1)
                for first = cursor, last, config.MAX_ENTRY_SLOTS do
                    ranges[#ranges + 1] = {
                        from = first, to = math.min(last, first + config.MAX_ENTRY_SLOTS - 1),
                    }
                end
            end
            cursor = cursor + capacity
        end
    end

    local layout = table.concat(signature, "|")
    for i, range in ipairs(ranges) do
        local key = scheduler.platform_key(name, i - 1)
        local entry = scheduler.entry_for(key)
        local work = range.to - range.from + 1
        if entry then
            if entry.bay_signature ~= layout or entry.from ~= range.from or entry.to ~= range.to then
                entry.slot_state, entry.slot_state_ready = {}, false
                entry.last, entry.deadline, entry.count = tick, nil, nil
                entry.primed = false
                executor.forget(key)
                scheduler.set_work(entry, work)
                scheduler.expedite(entry, tick)
            end
        else
            entry = {key = key, kind = "platform", rate_key = "platform", surface = name,
                work = work, slot_state = {}, slot_state_ready = false}
            scheduler.queue_add(entry)
        end
        entry.entity, entry.hub_size = hub, inventory_size
        entry.from, entry.to = range.from, range.to
        entry.bays, entry.connected_bays, entry.bay_signature = freezing_bays, bays, layout
    end

    local chunk = #ranges
    while true do
        local key = scheduler.platform_key(name, chunk)
        if not scheduler.entry_for(key) then break end
        executor.forget(key)
        scheduler.queue_remove(key)
        chunk = chunk + 1
    end
    if #ranges == 0 then
        executor.probe_remove(name)
    elseif config.probes_on then
        executor.probe_add {surface = name}
    end
end

local function platform_inventory(entry, tick)
    local hub = entry.entity
    if not (hub and hub.valid) then
        local surface = game.surfaces[entry.surface]
        hub = surface and surface.platform and surface.platform.hub
        if not (hub and hub.valid) then
            executor.forget(entry.key)
            scheduler.queue_remove(entry.key)
            return nil
        end
    end

    local inv = hub == entry.entity and inv_for(entry.key, hub, defines.inventory.hub_main)
    -- A same-version save can still have one unbounded entry. Missing geometry
    -- triggers the same rebuild as a resized inventory or a replacement hub.
    if not inv or #inv ~= entry.hub_size then
        executor.refresh_platform(hub, tick)
        if scheduler.entry_for(entry.key) ~= entry then return nil end
        inv = inv_for(entry.key, hub, defines.inventory.hub_main)
    end
    return inv
end

--- Find an ordinary entry's inventory, or nil when it cannot preserve now.
local function contents_of(entry)
    local kind = entry.kind
    if kind == "warehouse" and not entry.cold_state
        and entry.proxy.energy <= config.WAREHOUSE_ENERGY then
        return nil  -- unpowered: its contents spoil normally
    end

    return inv_for(entry.key, entry.entity, entry.inventory)
end

--- Is this entry still real? Cleans up after itself if not.
local function alive(entry)
    local entity = entry.entity
    if entity and entity.valid then
        if entry.kind ~= "warehouse" then return true end
        local proxy = entry.proxy
        if proxy and proxy.valid then return true end
    elseif entry.proxy and entry.proxy.valid then
        entry.proxy.destroy()
    end
    executor.forget(entry.key)
    scheduler.queue_remove(entry.key)
    return false
end

---- Portable pod preservation ----
-- Persist charge independently of scheduled work. Empty and depleted pods
-- have no queue entry, and destruction events reclaim their stored reserve.
local function pod_state(item)
    if not (item and item.valid) then return end
    local states = storage.portable_pod_states
    return states and states[item.item_number]
end

local function stop_pod(entry)
    scheduler.queue_remove(entry.key)
    executor.forget(entry.key)
    entry.slot_state = nil
    entry.slot_state_ready = false
    entry.deadline = nil
    entry.active = false
end

function executor.portable_pod_destroyed(event)
    local states = storage.portable_pod_states
    local entry = states and states[event.useful_id]
    if entry and entry.registration == event.registration_number then
        stop_pod(entry)
        states[event.useful_id] = nil
    end
end

local function process_portable_pod(entry, tick)
    local item = entry.item
    if not (item and item.valid and item.item_number == entry.item_number) then
        stop_pod(entry)
        storage.portable_pod_states[entry.item_number] = nil
        return 0
    end
    local inventory = item.get_inventory(defines.inventory.item_main)
    if not (inventory and inventory.valid) then
        stop_pod(entry)
        return 0
    end
    local elapsed = math.max(0, tick - entry.charge_last_tick)
    local recover = math.min(elapsed, floor(entry.energy_joules / entry.joules_per_tick))
    local scanned, deadline = walk(inventory, {}, 1, #inventory, recover, tick,
        nil, entry.slot_state, entry.slot_state_ready)
    -- An active record was established with eligible cargo. The unpacker
    -- stops it on the exact tick the last eligible stack leaves.
    entry.energy_joules = entry.energy_joules - recover * entry.joules_per_tick
    entry.charge_last_tick = tick
    entry.slot_state_ready = true
    entry.last = tick
    entry.deadline = deadline
    if entry.energy_joules < entry.joules_per_tick or not deadline then
        stop_pod(entry)
    else
        scheduler.set_work(entry, scanned)
        scheduler.schedule(entry, tick)
    end
    return scanned
end

-- Reserve is physical energy, independent of the dispatch-time cost.
function executor.portable_pod_charge(item)
    local entry = pod_state(item)
    return entry and entry.energy_joules or 0
end

function executor.register_portable_pod(item, energy_joules, joules_per_tick, tick)
    assert(energy_joules >= 0 and joules_per_tick > 0,
        "Invalid portable pod energy parameters")
    local entry = pod_state(item)
    if not entry then
        local number = item.item_number
        entry = {
            key = "portable:" .. tostring(number), kind = "portable-pod",
            item = item, item_number = number,
            registration = script.register_on_object_destroyed(item),
        }
        storage.portable_pod_states = storage.portable_pod_states or {}
        storage.portable_pod_states[number] = entry
    elseif entry.active then
        stop_pod(entry)
    end
    entry.energy_joules = energy_joules
    entry.joules_per_tick = joules_per_tick
    entry.charge_last_tick = tick
    entry.slot_state = {}
    local inventory = item.get_inventory(defines.inventory.item_main)
    local scanned, deadline = walk(inventory, {}, 1, #inventory, 0, tick,
        nil, entry.slot_state, false)
    entry.slot_state_ready = true
    entry.deadline = deadline
    entry.work = scanned
    if deadline and energy_joules >= joules_per_tick then
        entry.active = true
        scheduler.queue_add(entry)
        entry.last = tick
        -- First visit must respect near-expiry cargo as well as arrival pacing.
        scheduler.expedite(entry, math.max(tick, deadline - config.SAFETY))
    else
        stop_pod(entry)
    end
    return scanned
end

function executor.visit_portable_pod(item, tick)
    local entry = pod_state(item)
    if not entry or not entry.active or entry.charge_last_tick >= tick then return 0 end
    return process_portable_pod(entry, tick)
end

-- Called immediately after a successful unpack transfer. Do not consume
-- charge while empty, or while only non-preservable cargo remains.
function executor.portable_pod_after_unload(item)
    local entry = pod_state(item)
    if not entry or not entry.active then return 0 end
    local inventory = item.get_inventory(defines.inventory.item_main)
    local scanned = 0
    for i = 1, #inventory do
        scanned = scanned + 1
        local stack = inventory[i]
        if stack.valid_for_read and stack.spoil_tick > 0
            and item_is_preservable(stack.name) then return scanned end
    end
    stop_pod(entry)
    return scanned
end

function executor.rebuild_portable_pods(reset_timing)
    local states = storage.portable_pod_states
    if not states then return end
    for number, entry in pairs(states) do
        if not (entry.item and entry.item.valid and entry.item.item_number == number) then
            states[number] = nil
        elseif entry.active then
            if reset_timing then
                local elapsed = math.max(0, game.tick - entry.charge_last_tick)
                local spent_ticks = math.min(elapsed, floor(entry.energy_joules / entry.joules_per_tick))
                entry.energy_joules = entry.energy_joules - spent_ticks * entry.joules_per_tick
                entry.charge_last_tick = game.tick
                entry.slot_state = {}
                entry.slot_state_ready = false
            end
            if entry.energy_joules >= entry.joules_per_tick then
                scheduler.queue_add(entry)
            else
                stop_pod(entry)
            end
        end
    end
end

--- Preserve one entry's contents. Returns the slots the visit actually cost.
local function process(entry, tick)
    local inv, cap
    if entry.kind == "platform" then
        inv = platform_inventory(entry, tick)
        if not inv then return 0 end
    else
        if not alive(entry) then return 0 end
        inv, cap = contents_of(entry)
    end
    if not inv then
        -- Nothing to preserve: an unpowered warehouse, a platform without a
        -- hub. Do not bank the elapsed time - a warehouse that lost power must
        -- not retroactively freeze everything when it comes back. `work` keeps
        -- the full-walk figure: it is what a visit *might* cost, and shrinking
        -- it would let a base-wide power cut collapse the whole budget.
        entry.last = tick
        if entry.primed then
            -- Steady state: forget what it held, so nothing stale keeps a
            -- long-dead warehouse looking urgent.
            entry.deadline, entry.count = nil, nil
            scheduler.schedule(entry, tick)
        else
            -- Never read since (re)creation: this is a transient, not a
            -- verdict. A rebuilt or freshly built proxy may still be
            -- charging, and a rebuild-seeded deadline may be genuinely
            -- urgent - "cannot preserve right now" must not become "no
            -- hurry to look again". Keep the knowledge and retry fast
            -- until the first real read settles the entry's state.
            scheduler.schedule_at(entry, tick, config.PERIOD_MIN)
        end
        return 1
    end

    -- Large factory optimisation. Asking the game how many items a container
    -- holds is one question; reading five hundred slots is five hundred. If
    -- the answer has not moved, the previous reading still stands and the walk
    -- can wait. `last` is left alone, so whichever visit does walk recovers
    -- the whole skipped interval at once.
    --
    -- What is lost meanwhile is display: an untouched spoil_tick means the
    -- freshness bar really does drain until the next walk snaps it back. So
    -- skipping is bounded by that drift rather than by time - at most
    -- 1/SKIP_DRIFT of what the contents had left when they were last read.
    -- Long-lived goods coast for thousands of ticks; something with a minute
    -- to live is barely deferred at all, and anything near spoiling is not
    -- deferred, which is what keeps the freezer's promise intact.
    --
    -- This optional optimisation uses total item count as its cheap change
    -- signal. A count-neutral replacement can therefore wait until the next
    -- full walk; it is off by default.
    if config.skip_unchanged and entry.count and entry.deadline then
        local full_walk_by = entry.last + math.ceil((entry.deadline - entry.last) / SKIP_DRIFT)
        if tick < full_walk_by
            and inv.get_item_count() == entry.count then
            scheduler.schedule(entry, tick, full_walk_by)
            return 1
        end
    end

    local slot_state
    if entry.kind == "container" or entry.kind == "warehouse"
        or entry.kind == "platform" then
        slot_state = entry.slot_state
        if not slot_state then
            slot_state = {}
            entry.slot_state = slot_state
            entry.slot_state_ready = false
        end
    end

    local elapsed = tick - entry.last
    if elapsed > 0 then entry.last = tick end

    local rate = rate_for(entry)
    local recover = elapsed > 0 and recovery_for(entry, elapsed, tick) or 0
    if recover <= 0 and rate == 1
        and not (slot_state and not entry.slot_state_ready) then
        entry.deadline = nil
        scheduler.schedule(entry, tick)
        return 0
    end

    local scanned, deadline = walk(inv, stacks_for(entry.key),
        entry.from or 1, entry.to or #inv, recover, tick, cap,
        slot_state, entry.slot_state_ready)
    if slot_state then entry.slot_state_ready = true end
    scheduler.set_work(entry, scanned)
    entry.deadline = deadline
    entry.primed = true
    entry.seen = nil  -- retired flag; clear it out of older saves
    if config.skip_unchanged then entry.count = inv.get_item_count() end

    scheduler.schedule(entry, tick)
    return scanned
end

--- Preserve an inserter's held stack. One slot, no inventory to resolve.
-- The held stack's spoil tick doubles as the entry's deadline, so a blocked
-- hand holding something short-lived is revisited before it can die there.
local function process_inserter(entry, tick)
    if not alive(entry) then return 0 end

    local elapsed = tick - entry.last
    if elapsed > 0 then entry.last = tick end

    local held = entry.entity.held_stack
    local spoils_at, name, count, quality
    local unchanged = false

    if held and held.valid_for_read then
        local spoil_tick = held.spoil_tick
        name = spoil_tick > 0 and held.name
        if name and item_is_preservable(name) then
            spoils_at = spoil_tick
            count = held.count
            if quality_enabled then quality = held.quality.name end
            local previous = entry.stack_state
            unchanged = entry.stack_state_ready and previous
                and previous.name == name
                and previous.count == count
                and previous.quality == quality
                and previous.spoil_tick == spoils_at
        end
    end

    local rate = rate_for(entry)
    local recover = elapsed > 0 and recovery_for(entry, elapsed, tick) or 0
    if recover > 0 and unchanged then
        entry.deadline = preserve_stack(held, recover, tick)
    elseif spoils_at and rate ~= 1 then
        -- A newly arrived or changed stack gets no recovery for the interval
        -- before it was observed, but its real deadline still drives the queue.
        entry.deadline = spoils_at
    else
        entry.deadline = nil
    end

    if spoils_at then
        local state = entry.stack_state
        if not state then
            state = {}
            entry.stack_state = state
        end
        state.name = name
        state.count = count
        state.quality = quality
        state.spoil_tick = held.spoil_tick
    else
        entry.stack_state = nil
    end
    entry.stack_state_ready = true

    scheduler.schedule(entry, tick)
    return 1
end

--- Preserve only items observed in the same local loader lane and position.
-- Moving items can pass between visits; never credit a new arrival for the
-- whole elapsed interval. Loader line handles are ephemeral and are not
-- stored in the scheduler. No connected transport belt is walked.
local function process_loader(entry, tick)
    if not alive(entry) then return 0 end

    local entity = entry.entity
    local elapsed = tick - entry.last
    entry.last = tick
    local recover = elapsed > 0 and recovery_for(entry, elapsed, tick) or 0
    if entry.loader_direction ~= entity.direction
        or entry.loader_type ~= entity.loader_type then
        entry.line_state = nil
        entry.loader_direction, entry.loader_type = entity.direction, entity.loader_type
    end
    local lanes = entry.line_state or {}
    entry.line_state = lanes
    local work, deadline = 0, nil
    for lane = 1, entity.get_max_transport_line_index() do
        local line = entity.get_transport_line(lane)
        local previous = lanes[lane] or {}
        lanes[lane] = previous
        local count = #line
        work = work + 1 + count
        for index = 1, count do
            local stack = line[index]
            local spoils_at = stack.valid_for_read and stack.spoil_tick or 0
            if spoils_at > 0 and item_is_preservable(stack.name) then
                local position = line.get_item_position(index)
                local quality = stack.quality.name
                local state = previous[index]
                if recover > 0 and state
                    and state.position == position and state.name == stack.name
                    and state.count == stack.count and state.quality == quality
                    and state.spoil_tick == spoils_at then
                    preserve_stack(stack, recover, tick)
                    spoils_at = stack.spoil_tick
                end
                state = state or {}
                state.position, state.name, state.count = position, stack.name, stack.count
                state.quality, state.spoil_tick = quality, spoils_at
                previous[index] = state
                if not deadline or spoils_at < deadline then deadline = spoils_at end
            else
                previous[index] = false
            end
        end
        for index = count + 1, #previous do previous[index] = nil end
    end

    entry.deadline = deadline
    scheduler.set_work(entry, work)
    scheduler.schedule(entry, tick)
    return work
end

--- Sample every tracked warehouse's energy buffer. A transition resets every
-- chunk's elapsed-time baseline, so a power cut and restoration between normal
-- inventory visits cannot be mistaken for continuous powered operation.
function executor.check_warehouse_power(tick)
    local index = storage.warehouse_index
    if not index then return end

    -- The warehouse index stores stable keys, not queue positions. Resolve
    -- them against the current queue so swap-removal remains safe. Hoist
    -- the table lookups out of the per-warehouse loop.
    local positions, queue = storage.index, storage.queue
    for uid, key in pairs(index) do
        local position = positions[key]
        local entry = position and queue[position]
        local proxy = entry and entry.proxy

        if not (proxy and proxy.valid) then
            index[uid] = nil
        elseif entry.cold_state then
            local state = entry.cold_state
            -- Space Age's frozen-state sensor remains a zero-draw roboport:
            -- ElectricEnergyInterface entities do not expose the same thermal state.
            local heat_proxy = entry.heat_proxy
            local on_platform = space_age and entry.entity and entry.entity.valid
                and entry.entity.surface.platform ~= nil
            local frozen = on_platform
                and not (heat_proxy and heat_proxy.valid and not heat_proxy.frozen) or false
            cold.sample(state, proxy.energy, tick, frozen)
            local degrees = floor(state.level * 100)
            if (degrees ~= state.displayed or frozen ~= state.frozen) and entry.entity.valid then
                state.displayed, state.frozen = degrees, frozen
                entry.entity.custom_status = {
                    diode = degrees == 100 and defines.entity_status_diode.green
                        or defines.entity_status_diode.yellow,
                    label = frozen and {"cold-chain.heating-required"}
                        or {"cold-chain.temperature", -degrees},
                }
            end
        else
            local powered = proxy.energy > config.WAREHOUSE_ENERGY
            if entry.powered == nil then
                entry.powered = powered
            elseif entry.powered ~= powered then
                entry.powered = powered
                local keys = scheduler.chunk_keys(uid)
                for i = 1, #keys do
                    local chunk = scheduler.entry_for(keys[i])
                    if chunk then
                        chunk.last = tick
                        chunk.deadline = nil
                        chunk.count = nil
                        scheduler.expedite(chunk, tick)
                    end
                end
            end
        end
    end
end

---- Probes ----
--
-- One cheap question per tracked entity: has anything new arrived since the
-- last look? A count that went UP means something was inserted by an
-- inserter, robot or script - the paths no event covers - so the entity's
-- walk entries are pulled forward to learn the newcomer's deadline within
-- the reaction window instead of a full heartbeat. The inventory walk also
-- compares per-slot signatures, so detectable count-neutral replacements
-- are caught when the slot is next visited. Probes are the fast path, not the
-- correctness mechanism.
--
-- Probes are deliberately NOT queue entries. A trip through the due-order
-- heap costs ~25us of machinery - pop, dispatch, billing, reschedule -
-- before any work happens: fine print under a 50-slot walk, a 3x markup on
-- a single cheap question. Every probe shares one fixed period and unit
-- cost, so they live in a flat ring instead: a cursor walks the array at
-- size/window probes per tick with no heap traffic at all. Their budget
-- share is still charged - global_period subtracts it - and the window
-- widens automatically past a quarter of the budget (scheduler.probe_window).
--
-- probe = { entity, inventory, uid }   an ordinary container
--       | { surface }                  a platform hub
-- plus `baseline`, the count at the last look, refreshed whether or not it
-- fired, so steady feeding cannot re-trigger it forever.

--- Register a probe watching an entity or a platform surface. Idempotent.
function executor.probe_add(probe)
    local probes, index = storage.probes, storage.probe_index
    if not probes then return end  -- save predates the ring; rebuild syncs it
    local key = probe.uid or probe.surface
    if index[key] then return end
    probes[#probes + 1] = probe
    index[key] = #probes
end

--- Drop the probe watching this unit_number or surface name, if any.
function executor.probe_remove(key)
    inv_handles[key] = nil
    local probes, index = storage.probes, storage.probe_index
    if not probes then return end
    local position = index[key]
    if not position then return end

    index[key] = nil
    local last = #probes
    if position ~= last then
        probes[position] = probes[last]
        index[probes[position].uid or probes[position].surface] = position
    end
    probes[last] = nil
    if storage.probe_cursor and storage.probe_cursor > #probes then
        storage.probe_cursor = 1
    end
end

--- Follow a surface rename for the probe watching it, if any.
function executor.probe_rename_surface(old_name, new_name)
    local index = storage.probe_index
    if not index then return end
    if not index[old_name] then return end
    if index[new_name] then
        -- Same policy as the queue merge: the renamed probe's baseline is
        -- the current one, so the stale holder of the name goes.
        executor.probe_remove(new_name)
    end
    -- Re-read the position: the removal above may have swapped the ring.
    local position = index[old_name]
    index[old_name] = nil
    index[new_name] = position
    storage.probes[position].surface = new_name
end

--- Ask one probe its question. Returns false when its target is gone.
local function check_probe(probe, tick)
    local count

    if probe.surface then
        -- The platform hub: plates and ore churn through it constantly, so a
        -- raw count would fire every window. One get_contents call instead,
        -- summing only names eligible for preservation.
        local target = scheduler.entry_for(scheduler.platform_key(probe.surface))
        if not target then return false end
        local hub = target.entity
        local inv = hub and hub.valid and inv_for(target.key, hub, defines.inventory.hub_main)
        if inv then
            count = 0
            local contents = inv.get_contents()
            for i = 1, #contents do
                local item = contents[i]
                local name = item.name
                if item_is_preservable(name) then
                    count = count + item.count
                end
            end
        end
        if count and probe.baseline and count > probe.baseline then
            local chunk = 0
            while target do
                target.count = nil
                scheduler.expedite(target, tick + chunk)
                chunk = chunk + 1
                target = scheduler.entry_for(scheduler.platform_key(probe.surface, chunk))
            end
        end
    else
        local entity = probe.entity
        if not (entity and entity.valid) then return false end
        count = inv_for(probe.uid, entity, probe.inventory).get_item_count()
        if probe.baseline and count > probe.baseline then
            -- Every chunk, staggered a tick apart: the newcomer could sit in
            -- any slot, and the merge that absorbed it could have shifted any
            -- stack's spoil time. Chunks already due sooner are left alone.
            local keys = scheduler.chunk_keys(probe.uid)
            for i = 1, #keys do
                local chunk = scheduler.entry_for(keys[i])
                if chunk then
                    chunk.count = nil
                    scheduler.expedite(chunk, tick + i - 1)
                end
            end
        end
    end

    probe.baseline = count
    return true
end

--- Advance the probe ring: size/window questions per tick, fractional pace
-- carried in probe_acc, dead targets swapped out as the cursor meets them.
function executor.run_probes(tick)
    local probes = storage.probes
    if not probes or #probes == 0 then return end

    local due = (storage.probe_acc or 0) + #probes / scheduler.probe_window()
    local cursor = storage.probe_cursor or 1
    while due >= 1 do
        due = due - 1
        if cursor > #probes then cursor = 1 end
        local probe = probes[cursor]
        if check_probe(probe, tick) then
            cursor = cursor + 1
        else
            -- The swap put an unvisited probe at `cursor`; do not advance.
            executor.probe_remove(probe.uid or probe.surface)
        end
        if #probes == 0 then break end
    end
    storage.probe_acc = due
    storage.probe_cursor = cursor
end

--- Visit one due entry, whatever its kind. The scheduler's tick callback.
function executor.process_entry(entry, tick)
    if entry.shared_thermal then research.observe(entry, tick) end
    local kind = entry.kind
    if kind == "portable-pod" then
        return process_portable_pod(entry, tick)
    elseif kind == "inserter" then
        return process_inserter(entry, tick)
    elseif kind == "loader" then
        return process_loader(entry, tick)
    elseif kind == "probe" then
        -- Probes briefly lived in the queue during development; sweep any
        -- stragglers out of saves from that window.
        scheduler.queue_remove(entry.key)
        return 1
    end
    return process(entry, tick)
end

return executor
