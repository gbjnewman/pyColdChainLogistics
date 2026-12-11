local graphics = {}

graphics.tints = {
    [1] = {r = 0.7, g = 0.9, b = 1},
    [2] = {r = 0.35, g = 0.7, b = 1},
    [3] = {r = 0.65, g = 0.4, b = 1},
    [4] = {r = 0.85, g = 0.9, b = 1},
}

local function tinted_color(color, tint)
    if type(color) ~= "table" then return color end
    return {
        r = color.r * tint.r,
        g = color.g * tint.g,
        b = color.b * tint.b,
        a = color.a,
    }
end

function graphics.icons(source, tier)
    local layers = {}
    if source.icons then
        for _, layer in ipairs(source.icons) do
            local copy = table.deepcopy(layer)
            copy.tint = tinted_color(copy.tint, graphics.tints[tier])
            layers[#layers + 1] = copy
        end
    elseif source.icon then
        layers[1] = {
            icon = source.icon,
            icon_size = source.icon_size or 64,
            tint = graphics.tints[tier],
        }
    end

    layers[#layers + 1] = {
        icon = "__pyColdChainLogistics__/graphics/icons/thermal-mk" .. tier .. ".png",
        icon_size = 64,
    }
    return layers
end

function graphics.tint_graphics(sprite, tint)
    if type(sprite) ~= "table" then return end
    if sprite.filename and not sprite.draw_as_shadow and not sprite.draw_as_light then
        sprite.tint = tinted_color(sprite.tint, tint)
    end
    for _, value in pairs(sprite) do
        if type(value) == "table" then
            graphics.tint_graphics(value, tint)
        end
    end
end

return graphics
