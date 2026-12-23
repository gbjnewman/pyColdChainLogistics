-- Loaded by the external CI mod on fresh maps, after all prototype changes.
local Perishables = require("__pyColdChainLogistics__.shared.perishables")
local M = {}

local function check_product(products, name, context)
    local product = products and products[1]
    assert(product and #products == 1 and product.type == "item" and product.name == name
        and product.amount == 1 and (product.independent_probability or 1) == 1,
        context .. " must return exactly one " .. name .. ", got " .. serpent.line(products))
end

local function check_equipment(name, technology, source)
    local item = assert(prototypes.item[name], "Missing item " .. name)
    local recipe = assert(prototypes.recipe[name], "Missing recipe " .. name)
    assert(not recipe.enabled, name .. " is enabled before research")
    check_product(recipe.products, name, "Recipe " .. name)

    local unlocked = false
    for _, effect in pairs(technology.effects) do
        if effect.type == "unlock-recipe" and effect.recipe == name then unlocked = true end
    end
    assert(unlocked, technology.name .. " does not unlock " .. name)

    if name == "cc-cooling-unit" or name == "cc-empty-pod" then return end
    local entity = assert(prototypes.entity[name], "Missing entity " .. name)
    assert(item.place_result and item.place_result.name == name, "Wrong placement for " .. name)
    local mining = entity.mineable_properties
    assert(mining.minable, "Cannot mine " .. name)
    check_product(mining.products, name, "Mining " .. name)
    if source then
        local original = assert(prototypes.entity[source], "Missing source " .. source)
        assert(mining.mining_time == original.mineable_properties.mining_time,
            name .. " changed the mining time of " .. source)
    end
end

local function check_branch(py)
    local thermal = assert(prototypes.technology["cc-thermal-engineering"], "Missing Thermal Engineering")
    local cryogenic = assert(prototypes.technology["cc-cryogenic-engineering"], "Missing Cryogenic Engineering")
    check_equipment("cc-cooling-unit", thermal)
    check_equipment("cc-empty-pod", cryogenic)
    check_equipment("cc-packer", cryogenic)
    check_equipment("cc-unpacker", cryogenic)
    if py then
        check_equipment("cc-refrigerated-shed", thermal, "py-shed-basic")
        check_equipment("cc-refrigerated-storehouse", thermal, "py-storehouse-basic")
        check_equipment("cc-freezer-warehouse", cryogenic, "py-warehouse-basic")
    else
        check_equipment("cc-refrigerated-steel-chest", thermal, "steel-chest")
        check_equipment("cc-freezer-steel-chest", cryogenic, "steel-chest")
    end
    for _, name in ipairs({"inserter", "long-handed-inserter", "fast-inserter", "bulk-inserter"}) do
        check_equipment("cc-" .. name, thermal, name)
    end
    local stack = py and "py-stack-inserter" or "stack-inserter"
    if prototypes.entity[stack] then check_equipment("cc-" .. stack, thermal, stack) end

    local interface = assert(prototypes.entity["cc-refrigeration-power"], "Missing power interface")
    assert(interface.type == "electric-energy-interface" and interface.selectable_in_game == false,
        "Refrigeration needs a non-selectable power interface")
end

local function audit_spoilage(qualities)
    local nuclear = 0
    for name, item in pairs(prototypes.item) do
        if item.get_spoil_ticks("normal") > 0 then
            local timers = {}
            local subgroup = item.subgroup.name
            if subgroup == "py-nuclear" then nuclear = nuclear + 1 end
            for _, quality in ipairs(qualities) do
                local ticks = item.get_spoil_ticks(quality.prototype)
                local eligible = Perishables.get_eligible_spoil_ticks(item, script.active_mods, quality.prototype)
                if subgroup == "py-nuclear" then assert(not eligible, "Nuclear item eligible " .. name) end
                timers[#timers + 1] = quality.name .. "=" .. ticks .. (eligible and "" or "(excluded)")
            end
            local result = item.spoil_result and item.spoil_result.name
                or (item.spoil_to_trigger_result and "trigger" or "none")
            log(string.format("[CC-SHED] %s stack=%d subgroup=%s result=%s ticks=%s",
                name, item.stack_size, subgroup, result, table.concat(timers, ",")))
        end
    end
    return nuclear
end

local function check_decay(qualities, nuclear)
    local decay = assert(settings.startup["py-enable-decay"], "Missing Py decay setting").value
    log("[CC-SHED] py-enable-decay=" .. tostring(decay))
    local sprouts = assert(prototypes.item["sea-sponge-sprouts-mk04"], "Missing Py sprouts")
    if not decay then
        assert(sprouts.get_spoil_ticks("normal") == 0, "Py decay opt-out did not take effect")
        return
    end
    assert(Perishables.get_eligible_spoil_ticks(sprouts, script.active_mods, "normal") == 2 * 60 * 60,
        "Expected an eligible two-minute Py sprout timer")
    assert(sprouts.spoil_result and sprouts.spoil_result.name == "sea-sponge-sprouts-mk03",
        "Wrong Py sprout spoil result")
    assert(nuclear > 0, "No nuclear timers to check")
    for _, name in ipairs({"redhot-coke", "time-crystal", "charged-auog", "charged-dingrit"}) do
        local item = assert(prototypes.item[name], "Missing Py transformation " .. name)
        for _, quality in ipairs(qualities) do
            assert(item.get_spoil_ticks(quality.prototype) > 0
                and not Perishables.get_eligible_spoil_ticks(item, script.active_mods, quality.prototype),
                "Expected excluded timer for " .. name .. " at " .. quality.name)
        end
    end
end

function M.check()
    local py = script.active_mods.pyindustry
    local qualities = Perishables.get_supported_qualities(prototypes.quality)
    assert(#qualities == (script.active_mods.quality and 5 or 1), "Unexpected supported qualities")
    check_branch(py)
    local nuclear = audit_spoilage(qualities)
    if py then check_decay(qualities, nuclear) end
    log("[CC-SHED] PASS prototypes")
end

return M
