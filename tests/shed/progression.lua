-- Inspect the final research graph and sources for direct equipment inputs.
-- This checks recipe access, without simulating extraction or factory layout.
local M = {}
local thermal = "cc-thermal-engineering"
local cryogenic = "cc-cryogenic-engineering"

local function describe(tech)
    local prerequisites, packs = {}, {}
    for id in pairs(tech.prerequisites) do prerequisites[#prerequisites + 1] = id end
    for _, pack in pairs(tech.research_unit_ingredients) do packs[#packs + 1] = pack.name .. "*" .. pack.amount end
    log("[CC-SHED] gate=" .. tech.name .. " prerequisites=" .. table.concat(prerequisites, ",")
        .. " packs=" .. table.concat(packs, ","))
end

local function check_gate(name, prerequisites, packs, extra_path_pack)
    local gate = assert(prototypes.technology[name], "Missing " .. name)
    describe(gate)
    for _, tech in pairs(gate.prerequisites) do describe(tech) end
    local required, allowed = {}, {}
    for _, id in ipairs(prerequisites) do
        assert(gate.prerequisites[id], name .. " missing prerequisite " .. id)
        required[id] = true
    end
    for id in pairs(gate.prerequisites) do
        assert(required[id], name .. " unexpected prerequisite " .. id)
    end
    for _, pack in pairs(gate.research_unit_ingredients) do
        assert(pack.amount == 1 and not allowed[pack.name], name .. " invalid cost for " .. pack.name)
        allowed[pack.name] = true
    end
    for _, id in ipairs(packs) do assert(allowed[id], name .. " missing " .. id) end
    assert(#gate.research_unit_ingredients == #packs, name .. " unexpected packs "
        .. serpent.line(gate.research_unit_ingredients))

    -- Py Warehouse Research needs Py1 even though Thermal Engineering costs only Automation.
    if extra_path_pack then allowed[extra_path_pack] = true end

    -- Visit the required chain first. A producer unlocked by independent
    -- research is a fallback only if its entire chain fits the same pack set.
    local paths = {}
    local function visit(tech, kind, hidden_gate)
        if paths[tech.name] then return true end
        if hidden_gate then
            assert(tech.hidden and not tech.enabled, tech.name .. " must be hidden and disabled")
        elseif not tech.enabled or tech.hidden then
            return false, "unavailable " .. tech.name
        end
        for _, pack in pairs(tech.research_unit_ingredients) do
            if not allowed[pack.name] then return false, tech.name .. " needs " .. pack.name end
        end
        for _, parent in pairs(tech.prerequisites) do
            local ok, reason = visit(parent, kind)
            if not ok then return false, tech.name .. " -> " .. reason end
        end
        -- The deferred gate must never count as a source for an ingredient.
        if not hidden_gate then paths[tech.name] = kind end
        return true
    end
    for _, parent in pairs(gate.prerequisites) do
        local ok, reason = visit(parent, "required")
        if not ok then log("[CC-SHED] " .. name .. " blocked=" .. reason) end
    end
    local _, gate_error = visit(gate, "required", name == cryogenic)
    return function(tech)
        local available, blocker = visit(tech, "side")
        if available then return paths[tech.name] end
        return nil, blocker
    end, gate_error
end

local function producer(recipe, item)
    if recipe.hidden then return false end
    for _, category in pairs(recipe.categories) do
        if category:find("recycling", 1, true) then return false end
    end
    for _, ingredient in pairs(recipe.ingredients) do
        if ingredient.type == "item" and ingredient.name == item then return false end
    end
    return true
end

local function check_inputs(gate, path, owners, expected_unlocks)
    local inputs, unlocks = {}, 0
    for _, effect in pairs(prototypes.technology[gate].effects) do
        if effect.type == "unlock-recipe" then
            unlocks = unlocks + 1
            for _, ingredient in pairs(prototypes.recipe[effect.recipe].ingredients) do
                inputs[ingredient.name] = {}
            end
        end
    end
    assert(unlocks == expected_unlocks, gate .. " unexpected unlocks " .. serpent.line(prototypes.technology[gate].effects))
    -- A product can have many recipes with unrelated names and unlocks.
    for name, recipe in pairs(prototypes.recipe) do
        for _, product in pairs(recipe.products) do
            local input = inputs[product.name]
            if input and product.type == "item" and producer(recipe, product.name) then
                if recipe.enabled then input.initial = name end
                for _, tech in ipairs(owners[name] or {}) do
                    local kind, reason = path(tech)
                    if kind then
                        input[kind] = name .. " via " .. tech.name
                    else
                        input[#input + 1] = name .. " via " .. reason
                    end
                end
            end
        end
    end
    local missing = {}
    for item, input in pairs(inputs) do
        local source = input.initial or input.required or input.side
        local kind = input.initial and "initial" or input.required and "required" or "side"
        if not source then
            missing[#missing + 1] = item
            kind, source = "blocked", #input > 0 and table.concat(input, ", ") or "no accessible producer"
        end
        log("[CC-SHED] " .. gate .. " input=" .. item .. " " .. kind .. "=" .. source)
    end
    if #missing > 0 then return gate .. " missing early sources for " .. table.concat(missing, ", ") end
end

function M.check(py)
    local owners = {}
    for _, tech in pairs(prototypes.technology) do
        for _, effect in pairs(tech.effects) do
            if effect.type == "unlock-recipe" then
                local list = owners[effect.recipe] or {}
                list[#list + 1] = tech
                owners[effect.recipe] = list
            end
        end
    end
    local local_path, local_error = check_gate(thermal, py and {"ceramic", "electronics", "py-warehouse-research"}
        or {"steel-processing", "electronics"}, {"automation-science-pack"}, py and "py-science-pack-1")
    if py and local_error then
        for _, name in ipairs({"py-shed-basic", "py-storehouse-basic", "py-warehouse-basic"}) do
            local recipe = prototypes.recipe[name]
            if recipe then log("[CC-SHED] " .. name .. " ingredients=" .. serpent.line(recipe.ingredients)) end
        end
    end
    local local_inputs = check_inputs(thermal, local_path, owners, py and 3 or 2)
    local cold_path, cold_error = check_gate(cryogenic, py and {thermal, "py-science-pack-1"}
        or {thermal, "battery", "chemical-science-pack"}, py and {"automation-science-pack", "py-science-pack-1"}
        or {"automation-science-pack", "logistic-science-pack", "chemical-science-pack"})
    local cold_inputs = check_inputs(cryogenic, cold_path, owners, 4)
    local failure = local_error or cold_error or local_inputs or cold_inputs
    assert(not failure, failure)
    log("[CC-SHED] PASS progression")
    return owners
end

return M
