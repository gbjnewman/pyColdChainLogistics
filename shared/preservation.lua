local M = {}

M.interface_name = "cc-cold-power-interface"
M.scheduler_interval = 15
M.ticks_per_second = 60
M.pod_charge_rate_w = 20000
M.interface_max_power_w = 200000

-- One Cooling Unit is the initial 20 kW cooling / 5 kW maintenance baseline.
-- These are implementation defaults, not final Py gameplay balance.
M.facilities = {
    ["cc-refrigerated-shed"] = {
        kind = "storage",
        max_cold = 0.75,
        cooling_seconds = 60,
        warming_seconds = 120,
        cooling_power_w = 20000,
        maintenance_power_w = 5000
    },
    ["cc-refrigerated-storehouse"] = {
        kind = "storage",
        max_cold = 0.75,
        cooling_seconds = 60,
        warming_seconds = 120,
        cooling_power_w = 40000,
        maintenance_power_w = 10000
    },
    ["cc-freezer-warehouse"] = {
        kind = "storage",
        max_cold = 1,
        cooling_seconds = 120,
        warming_seconds = 120,
        cooling_power_w = 80000,
        maintenance_power_w = 20000
    },
    ["cc-packer"] = {
        kind = "machine",
        max_cold = 1,
        cooling_seconds = 120,
        warming_seconds = 120,
        cooling_power_w = 20000,
        maintenance_power_w = 5000
    },
    ["cc-unpacker"] = {
        kind = "machine",
        max_cold = 1,
        cooling_seconds = 120,
        warming_seconds = 120,
        cooling_power_w = 20000,
        maintenance_power_w = 5000
    }
}

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

function M.base_power_w(spec, cold)
    local progress = clamp((cold or 0) / spec.max_cold, 0, 1)
    return spec.maintenance_power_w
        + (spec.cooling_power_w - spec.maintenance_power_w) * (1 - progress)
end

function M.interface_power_w(spec, cold, charging_pods)
    return M.base_power_w(spec, cold)
        + math.max(0, charging_pods or 0) * M.pod_charge_rate_w
end

-- power_fraction is the actual secondary-demand satisfaction reported by
-- Factorio's electric network, not a boolean connectivity check.
function M.advance_cold(cold, spec, power_fraction, elapsed_ticks)
    cold = clamp(cold or 0, 0, spec.max_cold)
    power_fraction = clamp(power_fraction or 0, 0, 1)
    elapsed_ticks = math.max(0, elapsed_ticks or 0)

    local demand = M.base_power_w(spec, cold)
    local available = demand * power_fraction
    local cooling_factor = 0
    local warming_factor = 0

    if power_fraction >= 0.999999 then
        cooling_factor = 1
    elseif available >= spec.maintenance_power_w then
        local span = spec.cooling_power_w - spec.maintenance_power_w
        if span > 0 then
            cooling_factor = clamp((available - spec.maintenance_power_w) / span, 0, 1)
        else
            cooling_factor = 1
        end
    elseif spec.maintenance_power_w > 0 then
        warming_factor = clamp(
            (spec.maintenance_power_w - available) / spec.maintenance_power_w,
            0,
            1
        )
    else
        warming_factor = 1
    end

    local elapsed_seconds = elapsed_ticks / M.ticks_per_second
    local cooling_rate = spec.max_cold / spec.cooling_seconds
    local warming_rate = spec.max_cold / spec.warming_seconds
    local next_cold = clamp(
        cold + (cooling_rate * cooling_factor - warming_rate * warming_factor) * elapsed_seconds,
        0,
        spec.max_cold
    )

    return next_cold, (cold + next_cold) / 2
end

function M.advance_spoil_percent(spoil_percent, spoil_ticks, elapsed_ticks, average_cold)
    spoil_percent = clamp(spoil_percent or 0, 0, 1)
    if type(spoil_ticks) ~= "number" or spoil_ticks <= 0 then
        return spoil_percent
    end

    local relative_ageing = 1 - clamp(average_cold or 0, 0, 1)
    return clamp(
        spoil_percent + math.max(0, elapsed_ticks or 0) * relative_ageing / spoil_ticks,
        0,
        1
    )
end

function M.charge_energy(energy_j, reserve_j, power_fraction, elapsed_ticks)
    energy_j = math.max(0, energy_j or 0)
    reserve_j = math.max(0, reserve_j or 0)
    if reserve_j == 0 then return 0 end

    local added = M.pod_charge_rate_w
        * clamp(power_fraction or 0, 0, 1)
        * math.max(0, elapsed_ticks or 0)
        / M.ticks_per_second
    local next_energy = math.min(reserve_j, energy_j + added)
    if next_energy >= reserve_j - 0.01 then return reserve_j end
    return next_energy
end

function M.stack_signature(stack)
    if not stack or not stack.valid_for_read then return nil end
    if type(stack.spoil_tick) ~= "number" or stack.spoil_tick <= 0 then return nil end

    local quality = stack.quality and stack.quality.name or "normal"
    return table.concat({
        tostring(stack.name),
        tostring(quality),
        tostring(stack.count),
        tostring(stack.spoil_tick),
        tostring(stack.item_number or "")
    }, "\31")
end

-- A new or changed stack receives no preservation for the preceding interval.
-- Fractional tick compensation is retained between scans to avoid systematic
-- rounding loss at refrigeration levels such as 75%.
function M.apply_stack_preservation(stack, previous, elapsed_ticks, average_cold, current_tick)
    local signature = M.stack_signature(stack)
    if not signature then return nil end

    if not previous or previous.signature ~= signature then
        return {signature = signature, remainder = 0}
    end

    if stack.spoil_tick <= current_tick then
        return {signature = signature, remainder = 0}
    end

    local total = math.max(0, elapsed_ticks or 0)
        * clamp(average_cold or 0, 0, 1)
        + (previous.remainder or 0)
    local whole_ticks = math.floor(total)
    local remainder = total - whole_ticks

    if whole_ticks > 0 then
        stack.spoil_tick = stack.spoil_tick + whole_ticks
    end

    return {
        signature = M.stack_signature(stack),
        remainder = remainder
    }
end

return M
