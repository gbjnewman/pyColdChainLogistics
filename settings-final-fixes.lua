-- Py's decay recipes and timers are gated separately from engine spoilage.
-- Set only the startup default. Factorio still loads the player's saved value.
local decay = data.raw["bool-setting"] and data.raw["bool-setting"]["py-enable-decay"]
if mods["pyalternativeenergy"] and decay then
    decay.default_value = true
end
