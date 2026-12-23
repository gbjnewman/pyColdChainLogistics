local M = {}

M.SUPPORTED_QUALITY_NAMES = {"normal", "uncommon", "rare", "epic", "legendary"}

local PY_ALTERNATIVE_ENERGY_EXCLUSIONS = {
    ["redhot-coke"] = true,
    ["time-crystal"] = true,
    ["charged-auog"] = true,
    ["charged-dingrit"] = true
}

local function get_subgroup_name(prototype)
    local subgroup = prototype.subgroup
    if type(subgroup) == "string" then
        return subgroup
    end
    if subgroup ~= nil then
        return subgroup.name
    end
    return nil
end

local function get_spoil_ticks(prototype, quality)
    if type(prototype.get_spoil_ticks) == "function" then
        return prototype.get_spoil_ticks(quality)
    end
    return prototype.spoil_ticks
end

local function exclusion_reason(prototype, active_mods)
    if get_subgroup_name(prototype) == "py-nuclear" then
        return "py-nuclear subgroup"
    end

    if active_mods
        and active_mods["pyalternativeenergy"]
        and PY_ALTERNATIVE_ENERGY_EXCLUSIONS[prototype.name] then
        return "intentional Py Alternative Energy transformation"
    end

    return nil
end

function M.get_spoil_ticks(prototype, quality)
    return get_spoil_ticks(prototype, quality)
end

function M.get_supported_qualities(quality_prototypes)
    local supported = {}
    for _, name in ipairs(M.SUPPORTED_QUALITY_NAMES) do
        local quality = quality_prototypes and quality_prototypes[name]
        if quality then
            supported[#supported + 1] = {name = name, prototype = quality}
        end
    end
    return supported
end

-- Return the duration used for eligibility so preservation can reuse it.
function M.get_eligible_spoil_ticks(prototype, active_mods, quality)
    if not prototype or type(prototype.stack_size) ~= "number" or prototype.stack_size <= 0 then
        return nil
    end

    local spoil_ticks = get_spoil_ticks(prototype, quality)
    if type(spoil_ticks) ~= "number" or spoil_ticks <= 0 then
        return nil
    end

    if exclusion_reason(prototype, active_mods) then return nil end
    return spoil_ticks
end

function M.is_eligible(prototype, active_mods, quality)
    return M.get_eligible_spoil_ticks(prototype, active_mods, quality) ~= nil
end

function M.collect(data_raw, active_mods)
    local eligible = {}
    local excluded = {}
    local seen = {}

    for prototype_type, prototypes in pairs(data_raw) do
        if type(prototypes) == "table" then
            for name, prototype in pairs(prototypes) do
                if type(prototype) == "table"
                    and not seen[name]
                    and type(prototype.stack_size) == "number"
                    and prototype.stack_size > 0 then
                    local spoil_ticks = get_spoil_ticks(prototype)
                    if type(spoil_ticks) == "number" and spoil_ticks > 0 then
                        seen[name] = true
                        local record = {
                            name = name,
                            prototype_type = prototype_type,
                            stack_size = prototype.stack_size,
                            spoil_ticks = spoil_ticks,
                            subgroup = get_subgroup_name(prototype),
                            spoil_result = prototype.spoil_result
                        }
                        local reason = exclusion_reason(prototype, active_mods)
                        if reason then
                            record.reason = reason
                            excluded[#excluded + 1] = record
                        else
                            eligible[#eligible + 1] = record
                        end
                    end
                end
            end
        end
    end

    table.sort(eligible, function(a, b)
        return a.name < b.name
    end)
    table.sort(excluded, function(a, b)
        return a.name < b.name
    end)

    return eligible, excluded
end

return M
