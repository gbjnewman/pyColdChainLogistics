local Perishables = require("shared.perishables")

local function log_runtime_perishable_audit()
    if not prototypes.quality or not prototypes.quality.normal then
        log("[Py Cold Chain] Runtime perishable prototype audit skipped: normal quality prototype unavailable")
        return
    end

    local qualities = {}
    for name, quality in pairs(prototypes.quality) do
        qualities[#qualities + 1] = {name = name, prototype = quality}
    end
    table.sort(qualities, function(a, b)
        return a.name < b.name
    end)

    local active_mods = script.active_mods or {}
    local eligible = {}

    for name, prototype in pairs(prototypes.item) do
        local quality_results = {}
        for _, quality in ipairs(qualities) do
            local ok, accepted = pcall(Perishables.is_eligible, prototype, active_mods, quality.prototype)
            if not ok then
                log("[Py Cold Chain] Runtime perishable eligibility error for " .. name .. ": " .. tostring(accepted))
            elseif accepted then
                local ticks = Perishables.get_spoil_ticks(prototype, quality.prototype)
                quality_results[#quality_results + 1] = quality.name .. ":" .. tostring(ticks)
            end
        end

        if #quality_results > 0 then
            local subgroup = prototype.subgroup
            eligible[#eligible + 1] = {
                name = name,
                stack_size = prototype.stack_size,
                weight = prototype.weight,
                subgroup = subgroup and subgroup.name or nil,
                qualities = table.concat(quality_results, ",")
            }
        end
    end

    table.sort(eligible, function(a, b)
        return a.name < b.name
    end)

    log(string.format(
        "[Py Cold Chain] Runtime perishable prototype audit: %d eligible across %d qualities",
        #eligible,
        #qualities
    ))

    for _, item in ipairs(eligible) do
        log(string.format(
            "[Py Cold Chain] runtime eligible: %s stack=%s weight=%s subgroup=%s spoil_ticks_by_quality=%s",
            item.name,
            tostring(item.stack_size),
            tostring(item.weight),
            tostring(item.subgroup),
            item.qualities
        ))
    end
end

script.on_init(log_runtime_perishable_audit)
script.on_configuration_changed(log_runtime_perishable_audit)
