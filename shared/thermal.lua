-- Stationary thermal model: SPEC.md §4.
-- Temperatures in Celsius, power in watts, energy in joules, time in ticks.
-- No Factorio runtime dependencies.
local M = {}

M.warm_temperature = 28

local refrigeration_targets = {5, 4.6, 4.2, 3.8, 3.4, 3, 2.6, 2.2, 1.8, 1.4, 1}
local freezing_targets = {-18, -25, -35, -45, -60, -75, -90, -105, -120, -135, -150}
local power_fractions = {1, 0.89, 0.79, 0.69, 0.60, 0.52, 0.44, 0.37, 0.32, 0.27, 0.25}

local equipment = {
    ["cc-refrigerated-shed"] = {targets = refrigeration_targets, watts = 200000},
    ["cc-refrigerated-storehouse"] = {targets = refrigeration_targets, watts = 400000},
    ["cc-freezer-warehouse"] = {targets = freezing_targets, watts = 2000000},
    ["cc-packer"] = {targets = freezing_targets, watts = 500000},
    ["cc-unpacker"] = {targets = freezing_targets, watts = 500000}
}

local maintenance_fraction = 0.25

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

-- supplied_joules is actual energy allocated to cooling/maintenance
-- during the interval, excluding charging or other electrical loads.
-- The electrical adapter owns buffer accounting and energy consumption.
function M.advance_temperature(temperature, target, cooling_watts, supplied_joules, elapsed_ticks)
    if elapsed_ticks <= 0 then
        return temperature
    end

    local seconds = elapsed_ticks / 60
    local power_fraction = math.max(0, math.min(1, supplied_joules / (cooling_watts * seconds)))

    -- 0% warms at 1/6 C/s, 25% holds, 100% cools at 1/2 C/s.
    local change = (maintenance_fraction - power_fraction) * (2 / 3) * seconds
    if change < 0 then
        -- Do not snap an already colder facility upwards if its target changes.
        return math.max(math.min(temperature, target), temperature + change)
    end
    return math.min(M.warm_temperature, temperature + change)
end

return M
