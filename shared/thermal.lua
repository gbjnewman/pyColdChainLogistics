-- Stationary thermal model: SPEC.md §4.
-- Temperatures in Celsius, power in watts, energy in joules, time in ticks.
-- No Factorio runtime dependencies.
local M = {}

M.warm_temperature = 28

local refrigeration_targets = {5, 4.6, 4.2, 3.8, 3.4, 3, 2.6, 2.2, 1.8, 1.4, 1}
local freezing_targets = {-18, -25, -35, -45, -60, -75, -90, -105, -120, -135, -150}
local power_fractions = {1, 0.89, 0.79, 0.69, 0.60, 0.52, 0.44, 0.37, 0.32, 0.27, 0.25}

-- Build the 23 temperature/rate anchors in ascending temperature order.
-- Rates are fractions of normal ageing, not shelf-life multipliers.
local refrigeration_multipliers = {5, 6, 7, 8, 9, 10, 12, 14, 16, 18, 20}
local freezing_multipliers = {100, 150, 200, 300, 500, 750, 1000, 1500, 2500, 5000}
local ageing_anchors = {}

for i = #freezing_targets, 1, -1 do
    local multiplier = freezing_multipliers[i]
    ageing_anchors[#ageing_anchors + 1] = {
        temperature = freezing_targets[i],
        rate = multiplier and 1 / multiplier or 0
    }
end
for i = #refrigeration_targets, 1, -1 do
    ageing_anchors[#ageing_anchors + 1] = {
        temperature = refrigeration_targets[i],
        rate = 1 / refrigeration_multipliers[i]
    }
end
ageing_anchors[#ageing_anchors + 1] = {
    temperature = M.warm_temperature,
    rate = 1
}

-- Precompute each segment's slope and cumulative integral once at module load.
-- The integral is the area under relative ageing rate versus temperature.
local cumulative_ageing_area = 0
for i, anchor in ipairs(ageing_anchors) do
    if i == 1 then
        anchor.slope_from_previous = 0
        anchor.cumulative_area = 0
    else
        local previous = ageing_anchors[i - 1]
        local width = anchor.temperature - previous.temperature
        anchor.slope_from_previous = (anchor.rate - previous.rate) / width
        cumulative_ageing_area = cumulative_ageing_area
            + width * (previous.rate + anchor.rate) * 0.5
        anchor.cumulative_area = cumulative_ageing_area
    end
end

-- Find the segment whose lower anchor is at or immediately below temperature.
local function find_ageing_segment(temperature)
    local low = 1
    local high = #ageing_anchors - 1

    while low <= high do
        local middle = math.floor((low + high) * 0.5)
        local lower = ageing_anchors[middle]
        local upper = ageing_anchors[middle + 1]

        if temperature < lower.temperature then
            high = middle - 1
        elseif temperature >= upper.temperature then
            low = middle + 1
        else
            return middle
        end
    end

    return math.max(1, math.min(#ageing_anchors - 1, low))
end

-- Continuous, piecewise-linear relative ageing as specified in SPEC.md §4.
-- Clamp outside the warm/stasis endpoints; interpolate rates, not multipliers.
function M.relative_ageing(temperature)
    local first = ageing_anchors[1]
    local last = ageing_anchors[#ageing_anchors]
    if temperature <= first.temperature then return first.rate end
    if temperature >= last.temperature then return last.rate end

    local index = find_ageing_segment(temperature)
    local lower = ageing_anchors[index]
    local upper = ageing_anchors[index + 1]
    return lower.rate + upper.slope_from_previous * (temperature - lower.temperature)
end

-- Antiderivative of relative ageing with respect to temperature.
-- Segment slopes and cumulative areas are immutable module-local cached data.
local function integrated_ageing_at(temperature)
    local first = ageing_anchors[1]
    local last = ageing_anchors[#ageing_anchors]
    if temperature <= first.temperature then return 0 end
    if temperature >= last.temperature then
        return last.cumulative_area + (temperature - last.temperature) * last.rate
    end

    local index = find_ageing_segment(temperature)
    local lower = ageing_anchors[index]
    local upper = ageing_anchors[index + 1]
    local offset = temperature - lower.temperature

    return lower.cumulative_area
        + lower.rate * offset
        + 0.5 * upper.slope_from_previous * offset * offset
end

-- Integrate ageing over a linear temperature change. The antiderivative makes
-- this exact across any number of piecewise-linear ageing-curve segments.
local function integrate_linear_temperature_ageing(start_temperature, end_temperature, elapsed_ticks)
    if elapsed_ticks <= 0 then return 0 end
    if start_temperature == end_temperature then
        return M.relative_ageing(start_temperature) * elapsed_ticks
    end

    local area = integrated_ageing_at(end_temperature) - integrated_ageing_at(start_temperature)
    return area / (end_temperature - start_temperature) * elapsed_ticks
end

local equipment = {
    ["cc-refrigerated-shed"] = {targets = refrigeration_targets, watts = 200000},
    ["cc-refrigerated-storehouse"] = {targets = refrigeration_targets, watts = 400000},
    ["cc-refrigerated-steel-chest"] = {targets = refrigeration_targets, watts = 100000},
    ["cc-freezer-steel-chest"] = {targets = freezing_targets, watts = 500000},
    ["cc-freezer-warehouse"] = {targets = freezing_targets, watts = 2000000},
    ["cc-packer"] = {targets = freezing_targets, watts = 500000},
    ["cc-unpacker"] = {targets = freezing_targets, watts = 500000}
}

local maintenance_fraction = 0.25
-- Accumulating fractional joules can leave a fully supplied interval a
-- fraction of a tick short of an exact temperature. Use the same tolerance
-- for scheduling and settling that interval. One full-power tick is 1/120°C.
local temperature_epsilon = 1e-9

function M.cooling_ticks(temperature, target)
    if temperature <= target then return nil end
    return math.max(1, math.ceil((temperature - target - temperature_epsilon) * 120))
end

-- Research level 0 is the equipment's initial unlock; levels 1–10
-- reduce both active cooling and maintenance demand.
function M.parameters(name, research_level)
    local config = assert(equipment[name], "Unknown thermal equipment: " .. tostring(name))
    local index = research_level + 1
    local fraction = assert(power_fractions[index], "Invalid Thermal Efficiency level")
    return config.targets[index], config.watts * fraction
end

-- Request maintenance rather than active cooling at the operating target.
function M.request_watts(temperature, target, cooling_watts)
    if temperature <= target then
        return cooling_watts * maintenance_fraction
    end
    return cooling_watts
end

-- Reconstruct the interval's linear temperature trajectory from average
-- supplied power. Return the ending temperature plus moving/holding durations.
local function temperature_trajectory(temperature, target, cooling_watts, supplied_joules, elapsed_ticks)
    if elapsed_ticks <= 0 then
        return temperature, 0, 0
    end

    local seconds = elapsed_ticks / 60
    local power_fraction = math.max(0, math.min(1, supplied_joules / (cooling_watts * seconds)))

    -- 0% warms at 1/6 C/s, 25% holds, 100% cools at 1/2 C/s.
    local change_per_second = (maintenance_fraction - power_fraction) * (2 / 3)
    local change = change_per_second * seconds
    if math.abs(change) <= temperature_epsilon then
        return temperature, 0, elapsed_ticks
    end
    local next_temperature

    if change < 0 then
        -- Do not snap an already colder facility upwards if its target changes.
        next_temperature = math.max(math.min(temperature, target), temperature + change)
        if temperature > target and next_temperature <= target + temperature_epsilon then
            next_temperature = target
        end
    else
        next_temperature = math.min(M.warm_temperature, temperature + change)
    end

    local moving_ticks = elapsed_ticks
    if next_temperature == temperature then
        moving_ticks = 0
    elseif change_per_second < 0 and next_temperature == target then
        moving_ticks = (temperature - target) / -change_per_second * 60
    elseif change_per_second > 0 and next_temperature == M.warm_temperature then
        moving_ticks = (M.warm_temperature - temperature) / change_per_second * 60
    end

    moving_ticks = math.max(0, math.min(elapsed_ticks, moving_ticks))
    return next_temperature, moving_ticks, elapsed_ticks - moving_ticks
end

-- Advance temperature and calculate the ageing prevented over the same
-- interval. Average power is deliberately treated as constant throughout it.
-- The second result is fractional preservation ticks for the inventory pass.
function M.advance_temperature_and_preservation(
    temperature, target, cooling_watts, supplied_joules, elapsed_ticks)
    if elapsed_ticks <= 0 then
        return temperature, 0
    end

    local next_temperature, moving_ticks, holding_ticks = temperature_trajectory(
        temperature, target, cooling_watts, supplied_joules, elapsed_ticks)

    local effective_age_ticks = integrate_linear_temperature_ageing(
        temperature, next_temperature, moving_ticks)
        + M.relative_ageing(next_temperature) * holding_ticks

    local preservation_credit = elapsed_ticks - effective_age_ticks
    -- Guard only against floating-point drift; the mathematical result is [0, elapsed_ticks].
    preservation_credit = math.max(0, math.min(elapsed_ticks, preservation_credit))

    return next_temperature, preservation_credit
end

-- Preserve the original temperature-only API for callers that do not need
-- freshness accounting.
function M.advance_temperature(temperature, target, cooling_watts, supplied_joules, elapsed_ticks)
    local next_temperature = temperature_trajectory(
        temperature, target, cooling_watts, supplied_joules, elapsed_ticks)
    return next_temperature
end

return M
