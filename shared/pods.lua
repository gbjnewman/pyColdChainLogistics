local M = {
    empty = "cc-empty-pod",
    packer = "cc-packer",
    unpacker = "cc-unpacker",
    tare = 10000,
    base_slots = 15,
    base_payload = 100000,
    power_w = 200, -- provisional gameplay balance
    reserve_seconds = 600,
    slots = {normal = 15, uncommon = 20, rare = 24, epic = 29, legendary = 38}
}

function M.full_load(stack_size, weight, quality)
    local slots = M.slots[quality]
    if not slots or type(weight) ~= "number" or weight <= 0 then return nil end
    local payload = M.base_payload * slots / M.base_slots
    local count = math.min(slots * stack_size, math.floor(payload / weight))
    if count < 1 or count > 65535 then return nil end
    -- Round upward to an integral native weight unit, never understate mass.
    return count, math.ceil(M.tare + count * weight)
end

function M.filled_name(cargo, quality)
    return "cc-filled-" .. quality .. "-" .. cargo
end

function M.recipe_name(mode, cargo, quality)
    return "cc-" .. mode .. "-" .. quality .. "-" .. cargo
end

function M.parse_recipe(name)
    local mode, quality, cargo = name:match("^cc%-(%a+)%-(%a+)%-(.+)$")
    if (mode ~= "pack" and mode ~= "unpack") or not M.slots[quality] then return nil end
    return mode, quality, cargo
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
