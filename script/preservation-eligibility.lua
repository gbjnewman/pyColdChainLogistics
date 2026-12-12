-- PyAE uses spoilage for heat loss, a repeating crystal timer and temporary
-- energetic animal states as well as biological decay. None should be slowed
-- by refrigeration. Scope these IDs to PyAE so unrelated mods are unaffected.
local natural_py_transformations = script.active_mods["pyalternativeenergy"] and {
    ["redhot-coke"] = true,
    ["time-crystal"] = true,
    ["charged-auog"] = true,
    ["charged-dingrit"] = true,
} or {}

local function eligible_prototype(name, proto)
    local subgroup = proto.subgroup
    return not natural_py_transformations[name]
        and not (subgroup and subgroup.name == "py-nuclear")
end


return eligible_prototype
