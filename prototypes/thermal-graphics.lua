local graphics = {}

graphics.tints = {
    {r = 0.7, g = 0.9, b = 1},
    {r = 0.35, g = 0.7, b = 1},
    {r = 0.65, g = 0.4, b = 1},
    {r = 0.35, g = 0.95, b = 0.95},
}

-- Compound the tier tint with any tint inherited from a layered icon.
-- Factorio accepts both named and positional colours, in 0-1 or 0-255.
local function tinted_color(original, tint)
    if not original then return table.deepcopy(tint) end
    local r = original.r or original[1] or 0
    local g = original.g or original[2] or 0
    local b = original.b or original[3] or 0
    local a = original.a or original[4]
    local scale = math.max(r, g, b, a or 0) > 1 and 255 or 1
    return {
        r = r / scale * tint.r,
        g = g / scale * tint.g,
        b = b / scale * tint.b,
        a = a and a / scale or 1,
    }
end

function graphics.icons(source, tier)
    local result = source.icons and table.deepcopy(source.icons)
        or {{icon = source.icon, icon_size = source.icon_size or 64}}
    for _, layer in ipairs(result) do
        layer.icon_size = layer.icon_size or source.icon_size or 64
        layer.tint = tinted_color(layer.tint, graphics.tints[tier])
    end
    result[#result + 1] = {
        icon = "__pyColdChainLogistics__/graphics/icons/thermal-mk" .. tier .. ".png",
        icon_size = 64,
    }
    return result
end

-- Reuse mechanical graphics. Never tint shadows or light sprites.
function graphics.tint_graphics(sprite, tint)
    if type(sprite) ~= "table" then return end
    if sprite.filename or sprite.filenames or sprite.stripes then
        if not sprite.draw_as_shadow and not sprite.draw_as_light then
            sprite.tint = tint
        end
        return
    end
    for _, child in pairs(sprite) do
        if type(child) == "table" then graphics.tint_graphics(child, tint) end
    end
end

return graphics
