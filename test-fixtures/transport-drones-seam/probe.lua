-- Called through Transport Drones' own external-family registration mechanism.
-- No lifecycle or logistics implementations are copied.
local upstream = "__Transport_Drones_Continued_Fixed__/"
local shared = require(upstream .. "shared")

local function describe_map(name)
    local map = shared[name]
    assert(type(map) == "table", "Missing shared name table " .. name)
    local relevant = {}
    for key, value in pairs(map) do
        if type(key) == "string" and
            (key:find("supply%-depot") or key:find("request%-depot")) then
            relevant[key] = value
        end
    end
    log("TD-SEAM map " .. name .. ": " .. serpent.line(relevant, {sortkeys = true, maxlevel = 4}))
end

return function(family)
    local library = require(upstream .. "script/depot_families/" .. family)
    assert(type(library) == "table", "Missing upstream family library " .. family)
    for _, field in ipairs({"new", "update", "on_removed"}) do
        assert(type(library[field]) == "function", family .. " missing " .. field)
    end
    for _, field in ipairs({"corpse_offsets", "metatable"}) do
        assert(type(library[field]) == "table", family .. " missing " .. field)
    end
    assert(rawequal(shared, require(upstream .. "shared")), "Shared require is not cached")
    assert(rawequal(library, require(upstream .. "script/depot_families/" .. family)),
        "Family require is not cached")
    for _, name in ipairs({"chest_front_name", "chest_front_owner", "chest_front_level",
        "companion_family", "item_depot_chests"}) do
        describe_map(name)
    end
    log("TD-SEAM adapter PASS: " .. family)
    return library
end
