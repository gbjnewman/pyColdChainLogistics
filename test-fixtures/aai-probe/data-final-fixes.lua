local mode = settings.startup["aai-loaders-mode"].value
local loaders = data.raw["loader-1x1"]
local function has_badge(value, path)
    if type(value) ~= "table" then return false end
    if value.filename == path then
        return value.width == 512 and value.height == 512
    end
    for _, child in pairs(value) do
        if has_badge(child, path) then return true end
    end
    return false
end

local count = 0
for name, loader in pairs(loaders) do
    if name:match("^aai%-.*loader$") and not name:match("%-cold%-chain%-loader$") then
        local ordinary = data.raw.item[name]
        if ordinary and ordinary.place_result == name and data.raw.recipe[name] and not data.raw.recipe[name].hidden then
            count = count + 1
            do
                local tier = 1
                local variant = (name:gsub("%-loader$", "-cold-chain-loader"))
                for old_tier = 1, 3 do
                    local old = name:gsub("%-loader$", "-cold-chain-mk"..old_tier.."-loader")
                    assert(not loaders[old] and not data.raw.item[old] and not data.raw.recipe[old],
                        "Obsolete MK loader leaked: " .. old)
                    assert(not data.raw["storage-tank"][old.."-pipe"])
                end
                if mode == "graphics-only" then
                    assert(not loaders[variant] and not data.raw.item[variant]
                        and not data.raw.recipe[variant]
                        and not data.raw["storage-tank"][variant.."-pipe"],
                        "graphics-only variant leaked: "..variant)
                else
                    local entity = assert(loaders[variant], variant)
                    local recipe = assert(data.raw.recipe[variant], variant)
                    assert(entity.speed == loader.speed, "wrong mechanical speed")
                    assert(entity.filter_count == loader.filter_count, "wrong filter count")
                    assert(entity.max_belt_stack_size == loader.max_belt_stack_size, "wrong stack size")
                    local item = assert(data.raw.item[variant])
                    assert(item.place_result == variant)
                    local badge = "__pyColdChainLogistics__/graphics/icons/new-icons/thermal-mk"..tier..".png"
                    assert(item.icons and item.icons[#item.icons].icon == badge
                        and item.icons[#item.icons].icon_size == 512,
                        "wrong AAI loader item badge: "..variant)
                    assert(entity.icons and entity.icons[#entity.icons].icon == badge
                        and entity.icons[#entity.icons].icon_size == 512,
                        "wrong AAI loader entity badge: "..variant)
                    assert(has_badge(entity.stateless_visualisation, badge)
                        or has_badge(entity.stateless_visualisation_variations, badge),
                        "missing AAI loader in-world badge: "..variant)
                    assert(entity.minable.result == variant)
                    assert(not recipe.enabled and not recipe.hidden)
                    local previous = name
                    assert(recipe.ingredients[1].name == previous)
                    assert(recipe.ingredients[2].name == "cold-chain-cooling-unit-mk"..tier)
                    assert(not entity.next_upgrade)
                    local pipe = data.raw["storage-tank"][name.."-pipe"]
                    local variant_pipe = data.raw["storage-tank"][variant.."-pipe"]
                    assert((pipe ~= nil) == (variant_pipe ~= nil), "wrong companion pipe")
                end
            end
        end
    end
    if mode == "graphics-only" then assert(not name:match("%-cold%-chain%-loader$")) end
end
if mode ~= "graphics-only" then
    assert(count >= 3, "ordinary loader tiers missing")
    if mods["space-age"] then assert(loaders["aai-turbo-cold-chain-loader"]) end
end
local py_config = mods["pyhardmode"] and "pyhard" or mods["pyalternativeenergy"] and "py" or "none"
log("AAI-TEST PASS: prototype matrix mode="..mode.." space_age="..tostring(not not mods["space-age"])
    .." py="..py_config.." ordinary="..count)
