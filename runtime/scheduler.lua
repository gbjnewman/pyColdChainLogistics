-- Bounded facility scheduler: SPEC.md §4.
-- storage.thermal_facilities remains the single unit-number-keyed facility registry.
local Perishables = require("shared.perishables")
local M = {}

local MAX_CANDIDATES = 5
local MAX_EARLY_LEAD_TICKS = 4
local SLOT_BUDGET_MULTIPLIER = 4

local FACILITY_INVENTORIES = {
    ["cc-refrigerated-shed"] = {defines.inventory.chest},
    ["cc-refrigerated-storehouse"] = {defines.inventory.chest},
    ["cc-refrigerated-steel-chest"] = {defines.inventory.chest},
    ["cc-freezer-steel-chest"] = {defines.inventory.chest},
    ["cc-freezer-warehouse"] = {defines.inventory.chest},
    ["cc-packer"] = {defines.inventory.crafter_input, defines.inventory.crafter_output},
    ["cc-unpacker"] = {defines.inventory.crafter_input, defines.inventory.crafter_output}
}

local function facilities()
    storage.thermal_facilities = storage.thermal_facilities or {}
    return storage.thermal_facilities
end

local function state()
    if not storage.facility_scheduler or storage.facility_scheduler.schema ~= 1 then
        storage.facility_scheduler = {schema = 1, heap = {}}
    end
    return storage.facility_scheduler
end

local function supported_qualities()
    return Perishables.get_supported_qualities(prototypes.quality)
end

local function inventory_capacity(prototype, index, qualities)
    local maximum = 0

    if #qualities == 0 then
        maximum = prototype.get_inventory_size(index) or 0
    else
        for _, quality in ipairs(qualities) do
            local size = prototype.get_inventory_size(index, quality.prototype) or 0
            maximum = math.max(maximum, size)
        end
    end

    return maximum
end

local function build_capacity_cache()
    local qualities = supported_qualities()
    local capacities = {}
    local maximum_scan = 0

    for name, inventory_indices in pairs(FACILITY_INVENTORIES) do
        local prototype = prototypes.entity[name]
        if prototype then
            local scan_cost = 0
            local complete = true
            for _, index in ipairs(inventory_indices) do
                local size = inventory_capacity(prototype, index, qualities)
                if size == 0 then complete = false end
                scan_cost = scan_cost + size
            end
            -- Crafting inventories can depend on recipes, which are not yet
            -- generated. Block E/G must establish their complete scan bound.
            if complete then
                capacities[name] = scan_cost
                maximum_scan = math.max(maximum_scan, scan_cost)
            elseif prototype.type == "container" then
                error("Missing scheduled container inventory: " .. name)
            end
        end
    end

    return capacities, maximum_scan
end

local function minimum_spoil_duration()
    local qualities = supported_qualities()
    local active_mods = script.active_mods or {}
    local minimum = nil
    local eligible_count = 0

    local function consider(prototype, quality)
        local ticks = Perishables.get_eligible_spoil_ticks(prototype, active_mods, quality)
        if ticks and (not minimum or ticks < minimum) then minimum = ticks end
        return ticks
    end

    for _, prototype in pairs(prototypes.item) do
        local eligible = false
        if #qualities == 0 then
            eligible = consider(prototype)
        else
            for _, quality in ipairs(qualities) do
                if consider(prototype, quality.prototype) then eligible = true end
            end
        end
        if eligible then eligible_count = eligible_count + 1 end
    end

    log(string.format("[Py Cold Chain] Runtime perishable prototype audit: %d eligible across %d qualities",
        eligible_count, #qualities))
    return minimum
end

local function next_due_tick(facility, earliest_spoil_tick, minimum_spoil_ticks)
    local last = facility.last_accounted_tick
    local due = earliest_spoil_tick and (earliest_spoil_tick - 1) or nil
    if minimum_spoil_ticks then
        local discovery_due = last + minimum_spoil_ticks - 1
        if not due or discovery_due < due then due = discovery_due end
    end
    -- Without any eligible spoilable prototypes, a thermal-only facility
    -- still needs to account for its electricity. The thermal owner supplies
    -- the full-power warm-to-target interval, not a fixed polling cadence.
    if not due and facility.thermal_interval_ticks then
        due = last + facility.thermal_interval_ticks
    end
    return due
end

local function less(heap_state, left_id, right_id)
    local registry = facilities()
    local left = registry[left_id]
    local right = registry[right_id]
    if left.next_due_tick ~= right.next_due_tick then
        return left.next_due_tick < right.next_due_tick
    end
    return left_id < right_id
end

local function swap(heap_state, left, right)
    local heap = heap_state.heap
    local registry = facilities()
    local left_id, right_id = heap[left], heap[right]
    heap[left], heap[right] = right_id, left_id
    registry[left_id].heap_index = right
    registry[right_id].heap_index = left
end

local function sift_up(heap_state, index)
    local heap = heap_state.heap
    while index > 1 do
        local parent = math.floor(index / 2)
        if not less(heap_state, heap[index], heap[parent]) then break end
        swap(heap_state, index, parent)
        index = parent
    end
end

local function sift_down(heap_state, index)
    local heap = heap_state.heap
    while index * 2 <= #heap do
        local left = index * 2
        local right = left + 1
        local smallest = left
        if right <= #heap and less(heap_state, heap[right], heap[left]) then
            smallest = right
        end
        if not less(heap_state, heap[smallest], heap[index]) then break end
        swap(heap_state, index, smallest)
        index = smallest
    end
end

local function push(heap_state, unit_number, facility)
    if not facility.next_due_tick then return end
    assert(not facility.heap_index, "Duplicate scheduler entry: " .. unit_number)
    local heap = heap_state.heap
    heap[#heap + 1] = unit_number
    facility.heap_index = #heap
    sift_up(heap_state, #heap)
end

local function pop(heap_state)
    local heap = heap_state.heap
    if #heap == 0 then return nil end

    local registry = facilities()
    local removed_id = heap[1]
    local last_id = table.remove(heap)
    local removed = registry[removed_id]
    if removed then removed.heap_index = nil end

    if #heap > 0 then
        heap[1] = last_id
        registry[last_id].heap_index = 1
        sift_down(heap_state, 1)
    end

    return removed_id
end

local function remove_from_heap(heap_state, facility)
    local index = facility.heap_index
    if not index then return end

    local heap = heap_state.heap
    local last_id = table.remove(heap)
    facility.heap_index = nil

    if index <= #heap then
        heap[index] = last_id
        facilities()[last_id].heap_index = index
        if index > 1 and less(heap_state, last_id, heap[math.floor(index / 2)]) then
            sift_up(heap_state, index)
        else
            sift_down(heap_state, index)
        end
    end
end

local function select_candidate(heap_state, latest_due_tick, remaining_slots, tick)
    local registry = facilities()
    local skipped = {}
    local inspected = 0
    local selected_id = nil

    while #heap_state.heap > 0 and inspected < MAX_CANDIDATES do
        local unit_number = heap_state.heap[1]
        local facility = registry[unit_number]

        if not facility then
            pop(heap_state)
        elseif facility.next_due_tick > latest_due_tick then
            break
        else
            pop(heap_state)
            inspected = inspected + 1
            if facility.scan_cost <= remaining_slots and facility.last_accounted_tick < tick then
                selected_id = unit_number
                break
            end
            skipped[#skipped + 1] = unit_number
        end
    end

    for _, unit_number in ipairs(skipped) do
        local facility = registry[unit_number]
        if facility and facility.scheduler_registered then
            push(heap_state, unit_number, facility)
        end
    end

    return selected_id, selected_id and registry[selected_id] or nil
end

local function due_work_pending(heap_state, tick)
    local first = heap_state.heap[1]
    return first ~= nil and facilities()[first].next_due_tick <= tick
end

function M.init()
    local heap_state = state()
    local registry = facilities()
    local capacities, maximum_scan = build_capacity_cache()

    heap_state.heap = {}
    heap_state.capacity_by_entity = capacities
    heap_state.max_scan_slots = maximum_scan
    heap_state.slots_per_tick = maximum_scan * SLOT_BUDGET_MULTIPLIER
    heap_state.minimum_spoil_ticks = minimum_spoil_duration()
    heap_state.last_run_tick = nil

    for unit_number, facility in pairs(registry) do
        facility.heap_index = nil
        local entity = facility.entity
        local cost = entity and entity.valid and capacities[entity.name] or nil

        if cost then
            facility.scan_cost = cost
            facility.scheduler_registered = true
            facility.last_accounted_tick = facility.last_accounted_tick or game.tick
            local due = next_due_tick(
                facility,
                facility.earliest_spoil_tick,
                heap_state.minimum_spoil_ticks
            )
            -- The current EEI buffer was sized for the saved deadline, including
            -- the first scan after placement. Only a visit can extend that window.
            if due and (not facility.next_due_tick or due < facility.next_due_tick) then
                facility.next_due_tick = due
            end
            push(heap_state, unit_number, facility)
        else
            facility.scan_cost = nil
            facility.scheduler_registered = nil
            facility.next_due_tick = nil
        end
    end
end

-- Call after the thermal owner adds its record to storage.thermal_facilities.
function M.register(unit_number, tick)
    local heap_state = state()
    local facility = assert(facilities()[unit_number],
        "Facility must be registered before scheduling: " .. tostring(unit_number))
    local entity = assert(facility.entity and facility.entity.valid and facility.entity,
        "Cannot schedule an invalid facility: " .. tostring(unit_number))
    local cost = assert(heap_state.capacity_by_entity[entity.name],
        "No inventory capacity cached for: " .. entity.name)

    if facility.scheduler_registered and facility.scan_cost == cost then return facility end
    remove_from_heap(heap_state, facility)

    facility.scan_cost = cost
    facility.scheduler_registered = true
    facility.last_accounted_tick = facility.last_accounted_tick or tick or game.tick
    facility.earliest_spoil_tick = nil
    -- Discover pre-existing cargo at the first budgeted visit rather
    -- than scanning outside the scheduler's slot budget.
    facility.next_due_tick = (tick or game.tick) + 1
    push(heap_state, unit_number, facility)
    return facility
end

-- Removes scheduler membership only; the thermal owner removes the registry record.
function M.remove(unit_number)
    local facility = facilities()[unit_number]
    if not facility then return false end

    remove_from_heap(state(), facility)
    facility.heap_index = nil
    facility.scan_cost = nil
    facility.scheduler_registered = nil
    facility.next_due_tick = nil
    facility.earliest_spoil_tick = nil
    return true
end

function M.get_scan_cost(entity_name)
    return state().capacity_by_entity and state().capacity_by_entity[entity_name]
end

function M.get_slot_budget()
    return state().slots_per_tick or 0
end

-- visit(unit_number, facility_state, tick) applies the elapsed preservation
-- credit in one inventory pass and returns the earliest future native spoil_tick.
-- Return nil if no eligible stack remains, or false if the facility was removed.
-- after_visit runs only after the new deadline has been selected.
function M.run(tick, visit, after_visit)
    assert(type(tick) == "number" and tick >= 0, "Invalid scheduler tick")
    assert(type(visit) == "function", "Scheduler visit callback is required")

    local heap_state = state()
    local registry = facilities()
    if heap_state.last_run_tick == tick then return 0 end
    heap_state.last_run_tick = tick
    if #heap_state.heap == 0 then return 0, heap_state.slots_per_tick or 0 end

    local remaining = heap_state.slots_per_tick or 0
    local used = 0
    local visited = {}
    local revisit_due = false

    local function service(unit_number, facility)
        visited[#visited + 1] = {unit_number = unit_number, facility = facility}
        local cost = facility.scan_cost
        remaining = remaining - cost
        used = used + cost
        local earliest = visit(unit_number, facility, tick)

        if registry[unit_number] ~= facility or not facility.scheduler_registered then
            return
        end
        if earliest == false then
            M.remove(unit_number)
            return
        end
        assert(earliest == nil or (type(earliest) == "number" and earliest > tick),
            "Visit must return a future spoil_tick or nil")

        facility.last_accounted_tick = tick
        facility.earliest_spoil_tick = earliest
        facility.next_due_tick = next_due_tick(
            facility,
            earliest,
            heap_state.minimum_spoil_ticks
        )
        if facility.next_due_tick and facility.next_due_tick <= tick then
            revisit_due = true
        end
        if after_visit then after_visit(unit_number, facility, tick) end
    end

    local ok, err = pcall(function()
        -- Due facilities always take priority.
        while remaining > 0 do
            local unit_number, facility = select_candidate(heap_state, tick, remaining, tick)
            if not unit_number then break end
            service(unit_number, facility)
        end

        -- Only use residual capacity early when no due work remains.
        while remaining > 0 and not revisit_due and not due_work_pending(heap_state, tick) do
            local lead = math.min(
                math.ceil(remaining / heap_state.max_scan_slots),
                MAX_EARLY_LEAD_TICKS
            )
            if lead <= 0 then break end

            local unit_number, facility = select_candidate(
                heap_state,
                tick + lead,
                remaining,
                tick
            )
            if not unit_number then break end
            if facility.next_due_tick <= tick then
                push(heap_state, unit_number, facility)
                break
            end

            service(unit_number, facility)
        end
    end)

    -- Selected facilities stay out of the heap until this tick ends.
    for _, entry in ipairs(visited) do
        local facility = entry.facility
        if registry[entry.unit_number] == facility
            and facility.scheduler_registered
            and facility.next_due_tick
            and not facility.heap_index then
            push(heap_state, entry.unit_number, facility)
        end
    end

    if not ok then error(err, 0) end
    return used, remaining
end

return M
