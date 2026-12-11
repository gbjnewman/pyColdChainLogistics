-- The old runtime-global setting applied to all preservation categories.
data:extend{{
    type = "int-setting",
    name = "fridge-freeze-rate",
    setting_type = "runtime-global",
    default_value = 5,
    minimum_value = 0,
    maximum_value = 100,
}}
