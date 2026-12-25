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

-- Sum the inventories of one building at one quality. Crafting inventories
-- without a complete prototype size still need a recipe-aware bound in E/G.
local function scan_cost(prototype, inventory_indices, quality)
    local total = 0
    for _, index in ipairs(inventory_indices) do
        local size = prototype.get_inventory_size(index, quality)
        if not size or size <= 0 then return nil end
        total = total + size
    end
    return total
end

local function build_capacity_cache(qualities)
    local capacities = {}
    local maximum_scan = 0

    for name, inventory_indices in pairs(FACILITY_INVENTORIES) do
        local prototype = prototypes.entity[name]
        if prototype then
            local costs = {}
            for _, quality in ipairs(qualities) do
                local cost = scan_cost(prototype, inventory_indices, quality.prototype)
                if cost then
                    costs[quality.name] = cost
                    maximum_scan = math.max(maximum_scan, cost)
                elseif prototype.type == "container" then
                    error("Missing scheduled container inventory: " .. name .. " " .. quality.name)
                end
            end
            if next(costs) then capacities[name] = costs end
        end
    end

    return capacities, maximum_scan
end

local function build_spoil_cache(qualities)
    local active_mods = script.active_mods or {}
    local durations = {}
    local minimum
    local eligible_count = 0

    for name, prototype in pairs(prototypes.item) do
        local by_quality
        for _, quality in ipairs(qualities) do
            local ticks = Perishables.get_eligible_spoil_ticks(prototype, active_mods, quality.prototype)
            if ticks then
                if not by_quality then
                    by_quality = {}
                    durations[name] = by_quality
                    eligible_count = eligible_count + 1
                end
                by_quality[quality.name] = ticks
                if not minimum or ticks < minimum then minimum = ticks end
            end
        end
    end

    log(string.format("[Py Cold Chain] Runtime perishable prototype audit: %d eligible across %d qualities",
        eligible_count, #qualities))
    -- A nil cache lets the thermal owner skip inventory access entirely.
    return minimum and durations, minimum
end

local function ordinary_due_tick(facility, earliest_spoil_tick, minimum_spoil_ticks)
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

-- A pending ordinary deadline marks a cooling check, including a tie.
-- Only the selected deadline goes in the heap.
local function schedule_next(facility, minimum_spoil_ticks, cooling_ticks)
    local tick = facility.last_accounted_tick
    local due = ordinary_due_tick(facility, facility.earliest_spoil_tick, minimum_spoil_ticks)
    local pending = facility.pending_ordinary_tick
    facility.pending_ordinary_tick = nil
    if cooling_ticks then
        if pending and tick < pending then
            -- The extra visit fell short. Wait for ordinary work before
            -- predicting again, even if the grid holds just above target.
            due = math.min(pending, due)
        elseif tick + cooling_ticks <= due then
            facility.pending_ordinary_tick = due
            due = tick + cooling_ticks
        end
    end
    facility.next_due_tick = due
end

local function less(left_id, right_id)
    local registry = storage.thermal_facilities
    local left = registry[left_id]
    local right = registry[right_id]
    if left.next_due_tick ~= right.next_due_tick then
        return left.next_due_tick < right.next_due_tick
    end
    return left_id < right_id
end

local function swap(heap_state, left, right)
    local heap = heap_state.heap
    local registry = storage.thermal_facilities
    local left_id, right_id = heap[left], heap[right]
    heap[left], heap[right] = right_id, left_id
    registry[left_id].heap_index = right
    registry[right_id].heap_index = left
end

local function sift_up(heap_state, index)
    local heap = heap_state.heap
    while index > 1 do
        local parent = math.floor(index / 2)
        if not less(heap[index], heap[parent]) then break end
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
        if right <= #heap and less(heap[right], heap[left]) then
            smallest = right
        end
        if not less(heap[smallest], heap[index]) then break end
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

    local registry = storage.thermal_facilities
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
        storage.thermal_facilities[last_id].heap_index = index
        if index > 1 and less(last_id, heap[math.floor(index / 2)]) then
            sift_up(heap_state, index)
        else
            sift_down(heap_state, index)
        end
    end
end

local function select_candidate(heap_state, latest_due_tick, remaining_slots, tick)
    local registry = storage.thermal_facilities
    local skipped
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
            -- A prediction needs the full collection interval. It still
            -- counts towards the five candidates inspected for early work.
            local early_cooling = facility.pending_ordinary_tick and facility.next_due_tick > tick
            if not early_cooling and facility.scan_cost <= remaining_slots and facility.last_accounted_tick < tick then
                selected_id = unit_number
                break
            end
            skipped = skipped or {}
            skipped[#skipped + 1] = unit_number
        end
    end

    if skipped then
        for _, unit_number in ipairs(skipped) do
            push(heap_state, unit_number, registry[unit_number])
        end
    end

    return selected_id, selected_id and registry[selected_id] or nil
end

local function due_work_pending(heap_state, tick)
    local first = heap_state.heap[1]
    return first ~= nil and storage.thermal_facilities[first].next_due_tick <= tick
end

function M.get_scan_cost(entity_name, quality_name)
    local costs = storage.facility_scheduler.capacity_by_entity[entity_name]
    return costs and costs[quality_name or "normal"]
end

function M.init()
    local qualities = Perishables.get_supported_qualities(prototypes.quality)
    if #qualities == 0 then qualities[1] = {name = "normal"} end
    local capacities, maximum_scan = build_capacity_cache(qualities)
    local durations, minimum = build_spoil_cache(qualities)
    local heap_state = {
        heap = {},
        capacity_by_entity = capacities,
        max_scan_slots = maximum_scan,
        slots_per_tick = maximum_scan * SLOT_BUDGET_MULTIPLIER,
        spoil_ticks_by_item = durations,
        minimum_spoil_ticks = minimum
    }
    storage.facility_scheduler = heap_state

    -- The thermal owner initialises the registry before rebuilding this heap.
    for unit_number, facility in pairs(storage.thermal_facilities) do
        facility.heap_index = nil
        local entity = facility.entity
        local cost = entity and entity.valid and M.get_scan_cost(entity.name, entity.quality.name)

        if cost then
            facility.scan_cost = cost
            facility.scheduler_registered = true
            facility.last_accounted_tick = facility.last_accounted_tick or game.tick
            local due = ordinary_due_tick(
                facility,
                facility.earliest_spoil_tick,
                heap_state.minimum_spoil_ticks
            )
            -- The current EEI buffer was sized for the saved deadline, including
            -- the first scan after placement. Only a visit can extend that window.
            if due and (not facility.next_due_tick or due < facility.next_due_tick) then
                facility.next_due_tick = due
                facility.pending_ordinary_tick = nil
            elseif due and facility.pending_ordinary_tick then
                facility.pending_ordinary_tick = math.min(facility.pending_ordinary_tick, due)
            end
            push(heap_state, unit_number, facility)
        else
            facility.scan_cost = nil
            facility.scheduler_registered = nil
            facility.next_due_tick = nil
            facility.pending_ordinary_tick = nil
        end
    end
end

-- Call after the thermal owner adds its record to storage.thermal_facilities.
function M.register(unit_number, tick)
    local heap_state = storage.facility_scheduler
    local facility = assert(storage.thermal_facilities[unit_number],
        "Facility must be registered before scheduling: " .. tostring(unit_number))
    local entity = assert(facility.entity and facility.entity.valid and facility.entity,
        "Cannot schedule an invalid facility: " .. tostring(unit_number))
    local cost = assert(M.get_scan_cost(entity.name, entity.quality.name),
        "No inventory capacity cached for: " .. entity.name)

    if facility.scheduler_registered and facility.scan_cost == cost then return facility end
    remove_from_heap(heap_state, facility)

    facility.scan_cost = cost
    facility.scheduler_registered = true
    facility.last_accounted_tick = facility.last_accounted_tick or tick or game.tick
    facility.earliest_spoil_tick = nil
    facility.pending_ordinary_tick = nil
    -- Discover pre-existing cargo at the first budgeted visit rather
    -- than scanning outside the scheduler's slot budget.
    facility.next_due_tick = (tick or game.tick) + 1
    push(heap_state, unit_number, facility)
    return facility
end

-- Removes scheduler membership only; the thermal owner removes the registry record.
function M.remove(unit_number)
    local facility = storage.thermal_facilities[unit_number]
    if not facility then return false end

    remove_from_heap(storage.facility_scheduler, facility)
    facility.heap_index = nil
    facility.scan_cost = nil
    facility.scheduler_registered = nil
    facility.next_due_tick = nil
    facility.pending_ordinary_tick = nil
    facility.earliest_spoil_tick = nil
    return true
end

function M.get_slot_budget()
    return storage.facility_scheduler.slots_per_tick
end

-- visit(unit_number, facility_state, tick, spoil_ticks_by_item) applies the elapsed preservation
-- credit in one inventory pass and returns the earliest future native spoil_tick
-- and, while cooling, the ticks to target at full power.
-- Return nil if no eligible stack remains, or false if the facility was removed.
-- after_visit runs only after the new deadline has been selected.
function M.run(tick, visit, after_visit)
    assert(type(tick) == "number" and tick >= 0, "Invalid scheduler tick")
    assert(type(visit) == "function", "Scheduler visit callback is required")

    local heap_state = storage.facility_scheduler
    local registry = storage.thermal_facilities
    if heap_state.last_run_tick == tick then return 0 end
    heap_state.last_run_tick = tick
    local remaining = heap_state.slots_per_tick
    local first = heap_state.heap[1]
    if not first or registry[first].next_due_tick > tick + MAX_EARLY_LEAD_TICKS then
        return 0, remaining
    end
    local used = 0
    local visited = {}
    local revisit_due = false

    local function service(unit_number, facility)
        visited[#visited + 1] = {unit_number = unit_number, facility = facility}
        local cost = facility.scan_cost
        remaining = remaining - cost
        used = used + cost
        local earliest, cooling_ticks = visit(unit_number, facility, tick, heap_state.spoil_ticks_by_item)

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
        schedule_next(facility, heap_state.minimum_spoil_ticks, cooling_ticks)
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
