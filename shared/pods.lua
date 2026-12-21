local M = {
    empty = "cc-empty-pod",
    packer = "cc-packer",
    unpacker = "cc-unpacker",
    supported_qualities = {
        normal = true,
        uncommon = true,
        rare = true,
        epic = true,
        legendary = true
    },
    power_w = 200, -- provisional gameplay balance
    reserve_seconds = 600
}

function M.filled_name(cargo, pod_quality)
    return "cc-filled-" .. pod_quality .. "-" .. cargo
end

function M.recipe_name(mode, cargo, pod_quality)
    return "cc-" .. mode .. "-" .. pod_quality .. "-" .. cargo
end

function M.parse_recipe(name)
    local mode, pod_quality, cargo = name:match("^cc%-(%a+)%-(%a+)%-(.+)$")
    if (mode ~= "pack" and mode ~= "unpack") or not M.supported_qualities[pod_quality] then return nil end
    return mode, pod_quality, cargo
end

function M.reserve()
    return M.power_w * M.reserve_seconds
end

function M.account(pod, cargo, tick, spoil_ticks)
    local packed_tick = tonumber(pod.packed_tick) or tick
    local elapsed = math.max(0, tick - packed_tick)
    local power_w = math.max(0, tonumber(pod.power_w) or M.power_w)
    local energy_j = math.max(0, tonumber(pod.energy_j) or 0)
    local powered_ticks = power_w > 0 and energy_j * 60 / power_w or 0
    local ageing_ticks = math.max(0, elapsed - powered_ticks)
    local spoil = math.max(0, tonumber(cargo.spoil_percent) or 0)

    if type(spoil_ticks) == "number" and spoil_ticks > 0 then
        spoil = math.min(1, spoil + ageing_ticks / spoil_ticks)
    end

    return math.max(0, energy_j - elapsed * power_w / 60), spoil
end

return M
