if mods["Transport_Drones_Continued_Fixed"] ~= "2.1.14" then return end

-- Only create two unplaced test names. No recipes or production variants.
local function alias(original, name)
    local found
    for _, group in pairs(data.raw) do
        local prototype = group[original]
        if prototype and prototype.collision_box and prototype.selection_box then
            assert(not found, "Ambiguous depot entity " .. original)
            found = prototype
        end
    end
    assert(found, "Missing depot entity " .. original)
    local copy = table.deepcopy(found)
    copy.name = name
    data:extend({copy})
    log("TD-SEAM prototype PASS: " .. name .. " (" .. found.type .. ")")
end

alias("supply-depot-machine", "pycc-seam-supply-machine")
alias("request-depot-item", "pycc-seam-request")
