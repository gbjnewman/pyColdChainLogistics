local Perishables = require("shared.perishables")
local PodRuntime = require("runtime.pods")
local ThermalRuntime = require("runtime.thermal")
PodRuntime.register_events(ThermalRuntime.on_entity_built)
script.on_event(defines.events.on_object_destroyed, ThermalRuntime.on_object_destroyed)
script.on_event(defines.events.script_raised_teleported, ThermalRuntime.on_script_raised_teleported)
script.on_event(defines.events.on_tick, ThermalRuntime.on_tick)

local function log_runtime_perishable_audit()
    if not prototypes.quality or not prototypes.quality.normal then
        log("[Py Cold Chain] Runtime perishable prototype audit skipped: normal quality prototype unavailable")
        return
    end

    local qualities = Perishables.get_supported_qualities(prototypes.quality)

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
            "[Py Cold Chain] runtime eligible: %s stack=%s subgroup=%s spoil_ticks_by_quality=%s",
            item.name,
            tostring(item.stack_size),
            tostring(item.subgroup),
            item.qualities
        ))
    end
end

local function initialise()
    ThermalRuntime.init()
    PodRuntime.init()
    log_runtime_perishable_audit()
end

script.on_init(initialise)
script.on_configuration_changed(initialise)
