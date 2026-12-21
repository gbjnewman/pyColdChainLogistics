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
    local elapsed = math.max(0, tick - pod.packed_tick)
    local powered_ticks = pod.energy_j * 60 / pod.power_w
    local ageing = math.max(0, elapsed - powered_ticks)
    return math.max(0, pod.energy_j - elapsed * pod.power_w / 60),
        cargo.spoil_percent + ageing / spoil_ticks
end

return M
