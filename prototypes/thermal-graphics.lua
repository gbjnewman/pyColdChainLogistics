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

local BADGE_SIZE = 512
local BADGE_REFERENCE_SIZE = 64
local BADGE_ROOT = "__pyColdChainLogistics__/graphics/icons/new-icons/"

local badge_files = {
    [1] = "thermal-mk1.png",
    [2] = "thermal-mk2.png",
    [3] = "thermal-mk3.png",
    [4] = "thermal-freezer.png",
}

local function badge_path(tier)
    local filename = assert(badge_files[tier],
        "Unknown cold-chain badge tier: " .. tostring(tier))
    return BADGE_ROOT .. filename
end

function graphics.icons(source, tier)
    local result = source.icons and table.deepcopy(source.icons)
        or {{icon = source.icon, icon_size = source.icon_size or 64}}
    local badge = badge_path(tier)
    -- A freezing prototype can be used as the source for the non-Py fallback
    -- freezer. Preserve its existing badge rather than appending it twice.
    if result[#result] and result[#result].icon == badge then return result end
    for _, layer in ipairs(result) do
        layer.icon_size = layer.icon_size or source.icon_size or 64
        layer.tint = tinted_color(layer.tint, graphics.tints[tier])
    end
    result[#result + 1] = {
        icon = badge,
        icon_size = BADGE_SIZE,
    }
    return result
end

-- Reuse mechanical graphics. Never tint shadows or light sprites.
function graphics.tint_graphics(sprite, tint)
    if type(sprite) ~= "table" then return end
    if sprite.filename or sprite.filenames or sprite.stripes then
        local tier_badge = sprite.filename and (
            sprite.filename:match("/thermal%-mk%d+%.png$") ~= nil
            or sprite.filename:match("/thermal%-freezer%.png$") ~= nil)
        if not tier_badge and not sprite.draw_as_shadow and not sprite.draw_as_light then
            sprite.tint = tint
        end
        return
    end
    for _, child in pairs(sprite) do
        if type(child) == "table" then graphics.tint_graphics(child, tint) end
    end
end


-- Add the existing menu tier badge to the primary in-world sprite.
-- Scale and position it from the entity footprint so small containers get a
-- compact corner mark and larger buildings remain identifiable at normal zoom.
local function badge_geometry(bounds)
    local left, top, right, bottom = -0.5, -0.5, 0.5, 0.5
    if type(bounds) == "table" and bounds[1] and bounds[2] then
        left, top = bounds[1][1], bounds[1][2]
        right, bottom = bounds[2][1], bounds[2][2]
    end

    local footprint = math.max(right - left, bottom - top)
    local scale = math.min(0.6, 0.25 + math.max(0, footprint - 1) * 0.07)
    local inset = 0.12
    return scale, {right - scale - inset, top + scale + inset}
end

local function badge_sprite(tier, scale, shift, animation)
    local badge = {
        filename = badge_path(tier),
        width = BADGE_SIZE,
        height = BADGE_SIZE,
        priority = "high",
        -- Keep the established world-space footprint while using the full
        -- 512px source artwork rather than cropping it to the old 64px size.
        scale = scale * BADGE_REFERENCE_SIZE / BADGE_SIZE,
        shift = shift,
        rotate_shift = true,
    }
    if animation then
        badge.frame_count = 1
        badge.line_length = 1
    end
    return badge
end

local function has_badge(value, path)
    if type(value) ~= "table" then return false end
    if value.filename == path then return true end
    for _, child in pairs(value) do
        if has_badge(child, path) then return true end
    end
    return false
end

local function add_badge(sprite, tier, scale, shift)
    if type(sprite) ~= "table" then return false end

    local path = badge_path(tier)
    if has_badge(sprite, path) then return true end

    local animation = sprite.frame_count ~= nil or sprite.line_length ~= nil
        or sprite.animation_speed ~= nil or sprite.max_advance ~= nil
        or sprite.filenames ~= nil or sprite.stripes ~= nil

    if sprite.layers then
        sprite.layers[#sprite.layers + 1] = badge_sprite(tier, scale, shift, animation)
        return true
    end

    if sprite.filename or sprite.filenames or sprite.stripes then
        local original = table.deepcopy(sprite)
        local render_layer = sprite.render_layer
        for key in pairs(sprite) do sprite[key] = nil end
        local badge = badge_sprite(tier, scale, shift, animation)
        if render_layer then
            original.render_layer = render_layer
            badge.render_layer = render_layer
        end
        sprite.layers = {original, badge}
        return true
    end

    local marked = false
    for _, child in pairs(sprite) do
        if type(child) == "table" then
            marked = add_badge(child, tier, scale, shift) or marked
        end
    end
    return marked
end

function graphics.add_tier_mark(sprite, tier, bounds)
    local scale, shift = badge_geometry(bounds)
    return add_badge(sprite, tier, scale, shift)
end

-- Cargo-bay graphics are grouped by render layer. Put the badge on the
-- building body only, not on its shadow, connection tiles or cargo hatch.
local function add_cargo_bay_mark(picture, tier, bounds)
    if type(picture) ~= "table" then return false end
    if picture.render_layer then
        if picture.render_layer == "object" then
            return graphics.add_tier_mark(picture, tier, bounds)
        end
        return false
    end

    local marked = false
    for _, child in pairs(picture) do
        if type(child) == "table" then
            marked = add_cargo_bay_mark(child, tier, bounds) or marked
        end
    end
    return marked
end

local function add_stateless_mark(entity, tier, bounds)
    local path = badge_path(tier)
    if has_badge(entity.stateless_visualisation, path)
        or has_badge(entity.stateless_visualisation_variations, path) then
        return true
    end

    local scale, shift = badge_geometry(bounds)
    local visualisation = {
        animation = badge_sprite(tier, scale, shift, true),
        count = 1,
        probability = 1,
        render_layer = "object",
        can_lay_on_the_ground = false,
    }
    local existing = entity.stateless_visualisation
    if existing then
        if existing.animation or existing.light or existing.nested_visualisations then
            entity.stateless_visualisation = {existing, visualisation}
        else
            table.insert(existing, visualisation)
        end
    elseif entity.stateless_visualisation_variations
        and #entity.stateless_visualisation_variations > 0 then
        for index, variation in ipairs(entity.stateless_visualisation_variations) do
            local badge = table.deepcopy(visualisation)
            if variation.animation or variation.light or variation.nested_visualisations then
                entity.stateless_visualisation_variations[index] = {variation, badge}
            else
                table.insert(variation, badge)
            end
        end
    else
        entity.stateless_visualisation = visualisation
    end
    entity.draw_stateless_visualisations_in_ghost = true
    return true
end

-- Use an entity-anchored overlay when its primary artwork is directional,
-- animated, or otherwise unsuitable for a direct sprite-layer insertion.
function graphics.add_stateless_tier_mark(entity, tier)
    if type(entity) ~= "table" then return false end
    return add_stateless_mark(entity, tier, entity.selection_box or entity.collision_box)
end

function graphics.add_building_tier_mark(entity, tier)
    local bounds = entity.selection_box or entity.collision_box

    if entity.type == "cargo-bay" then
        local marked = false
        local graphics_set = entity.graphics_set
        local platform_graphics_set = entity.platform_graphics_set
        if graphics_set and graphics_set.picture then
            marked = add_cargo_bay_mark(graphics_set.picture, tier, bounds) or marked
        end
        if platform_graphics_set and platform_graphics_set.picture then
            marked = add_cargo_bay_mark(platform_graphics_set.picture, tier, bounds) or marked
        end
        return marked
    end

    if entity.graphics_set then
        local visual = entity.graphics_set.animation or entity.graphics_set.picture
        if visual then return graphics.add_tier_mark(visual, tier, bounds) end
    end

    local visual = entity.picture or entity.pictures or entity.animation or entity.animations
    if visual then return graphics.add_tier_mark(visual, tier, bounds) end

    -- Some vanilla logistic-container prototypes expose no mod-accessible
    -- body sprite. Add a static, data-stage visualisation instead of replacing
    -- the engine's built-in chest artwork with a different picture.
    return add_stateless_mark(entity, tier, bounds)
end

return graphics
