-- Thermal variants shared by the data stage and runtime.
-- Generated equipment uses its ordinary item/recipe/entity ID as the source.
-- Retained variants can set `unlock_recipe` to name their ordinary equipment gate.
local thermal = {}

-- Three research levels, followed by powered deep freezing. Equipment
-- has one passive variant, regardless of the research level.
thermal.active_tiers = 3

-- Powered-freezer maintenance energy consumption, as a percentage of the
-- prototype baseline. The prototype buffer-recharge limit remains unchanged.
thermal.efficiency_technology = "cold-chain-thermal-efficiency"
thermal.efficiency_max_level = 10
thermal.efficiency_energy_percent = {100, 89, 79, 69, 60, 52, 44, 37, 32, 27, 25}

thermal.tiers = {
    { id = "cold-chain-refrigeration-mk1", rate_key = "mk1", rate = 5,  count = 50 },
    { id = "cold-chain-refrigeration-mk2", rate_key = "mk2", rate = 10, count = 100 },
    { id = "cold-chain-refrigeration-mk3", rate_key = "mk3", rate = 20, count = 200 },
    { id = "cold-chain-freezing", rate_key = "warehouse", rate = 0, count = 1500 },
}

thermal.equipment = {
    { ordinary = "inserter",               type = "inserter",           kind = "inserter",  units = 1 },
    -- Keep the existing powered preservation inserters as the canonical
    -- cold-chain versions. They retain their intended additional energy draw.
    { ordinary = "long-handed-inserter", type = "inserter", kind = "inserter",
        units = 1, variant = "preservation-long-inserter", existing = true },
    { ordinary = "fast-inserter", type = "inserter", kind = "inserter",
        units = 1, variant = "preservation-fast-inserter", existing = true },
    { ordinary = "bulk-inserter", type = "inserter", kind = "inserter",
        units = 2, variant = "preservation-bulk-inserter", existing = true },
    { ordinary = "stack-inserter", type = "inserter", kind = "inserter",
        units = 4, mod = "space-age", variant = "preservation-stack-inserter", existing = true },
    { ordinary = "steel-chest",            type = "container",          kind = "container", units = 4 },
    { ordinary = "passive-provider-chest", type = "logistic-container", kind = "container", units = 4 },
    { ordinary = "active-provider-chest",  type = "logistic-container", kind = "container", units = 4 },
    { ordinary = "storage-chest",          type = "logistic-container", kind = "container", units = 4 },
    { ordinary = "requester-chest",        type = "logistic-container", kind = "container", units = 4 },
    { ordinary = "buffer-chest",           type = "logistic-container", kind = "container", units = 4 },
    { ordinary = "cargo-wagon", type = "cargo-wagon", kind = "container", units = 8,
        variant = "preservation-wagon", existing = true },
    -- Legacy refrigerators are distinct storage roles. Keep their persisted
    -- prototype IDs; unlock them from the matching ordinary chest recipe.
    { ordinary = "refrigerater", type = "container", kind = "container", units = 4,
        variant = "refrigerater", existing = true, unlock_recipe = "steel-chest" },
    { ordinary = "logistic-refrigerater-passive-provider", type = "logistic-container",
        kind = "container", units = 4, variant = "logistic-refrigerater-passive-provider",
        existing = true, unlock_recipe = "passive-provider-chest" },
    { ordinary = "logistic-refrigerater-requester", type = "logistic-container",
        kind = "container", units = 4, variant = "logistic-refrigerater-requester",
        existing = true, unlock_recipe = "requester-chest" },
    { ordinary = "logistic-refrigerater-buffer", type = "logistic-container",
        kind = "container", units = 4, variant = "logistic-refrigerater-buffer",
        existing = true, unlock_recipe = "buffer-chest" },
}

-- PyIndustry has four explicit storage families, each with ordinary and
-- five logistic counterparts. Cooling costs follow the relative building
-- costs (20/40/60/80 steel in the original basic recipes), keeping the
-- existing warehouse's 24 units. PyHard capacity reductions do not make
-- refrigeration hardware cheaper; logistics hardware is paid by the base
-- equipment recipe. Only the basic warehouse can be deep-frozen.
for _, family in ipairs({
    {name = "shed", units = 8},
    {name = "storehouse", units = 16},
    {name = "warehouse", units = 24},
    {name = "deposit", units = 32},
}) do
    for _, role in ipairs({"basic", "passive-provider", "active-provider", "storage", "requester", "buffer"}) do
        thermal.equipment[#thermal.equipment + 1] = {
            ordinary = "py-" .. family.name .. "-" .. role,
            type = role == "basic" and "container" or "logistic-container",
            kind = "container",
            units = family.units, mod = "pyindustry",
            freezing = family.name == "warehouse" and role == "basic",
        }
    end
end

-- AAI discovers its native loader family by name and companion pipe.
-- Collect only available ordinary AAI loader-1x1 prototypes, once per stage.
-- Exclude our own variants on runtime reinitialisation.
function thermal.add_aai_loaders(entities)
    local existing, names = {}, {}
    for _, equipment in ipairs(thermal.equipment) do
        existing[equipment.ordinary] = true
    end
    for name, entity in pairs(entities or {}) do
        if entity.type == "loader-1x1" and name:match("^aai%-.*loader$")
            and not name:match("%-cold%-chain%-loader$")
            and not existing[name] then
            names[#names + 1] = name
        end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        thermal.equipment[#thermal.equipment + 1] = {
            ordinary = name, type = "loader-1x1", kind = "loader",
            units = 2, mod = "aai-loaders",
        }
    end
end

function thermal.variant_name(equipment, tier)
    if tier == 4 then return "freezing-" .. equipment.ordinary end
    assert(tier == nil or tier == 1, "Refrigerated equipment has no MK variants")
    if equipment.variant then return equipment.variant end
    if equipment.kind == "loader" then
        -- Retain AAI's aai-...-loader naming contract.
        return (equipment.ordinary:gsub("%-loader$", "-cold-chain-loader"))
    end
    return "refrigerated-" .. equipment.ordinary
end

function thermal.unit_name(tier)
    return "cold-chain-cooling-unit-mk" .. tier
end

return thermal
