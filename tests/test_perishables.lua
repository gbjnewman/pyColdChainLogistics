local Perishables = require("shared.perishables")

local function item(name, options)
    options = options or {}
    return {
        name = name,
        stack_size = options.stack_size or 100,
        spoil_ticks = options.spoil_ticks,
        subgroup = options.subgroup or "test-items",
        weight = options.weight or 1000,
        spoil_result = options.spoil_result
    }
end

assert(Perishables.is_eligible(item("ordinary-perishable", {spoil_ticks = 600}), {}))
assert(not Perishables.is_eligible(item("non-perishable"), {}))
assert(not Perishables.is_eligible(item("empty-stack", {stack_size = 0, spoil_ticks = 600}), {}))
assert(not Perishables.is_eligible(item("py-nuclear-item", {
    spoil_ticks = 600,
    subgroup = "py-nuclear"
}), {}))

local py_ae_items = {
    "redhot-coke",
    "time-crystal",
    "charged-auog",
    "charged-dingrit"
}
for _, name in ipairs(py_ae_items) do
    assert(Perishables.is_eligible(item(name, {spoil_ticks = 600}), {}),
        name .. " should remain eligible without Py Alternative Energy")
    assert(not Perishables.is_eligible(item(name, {spoil_ticks = 600}), {
        pyalternativeenergy = "test-version"
    }), name .. " should be excluded when Py Alternative Energy is active")
end

local quality_sensitive = {
    name = "quality-sensitive-perishable",
    stack_size = 10,
    subgroup = "test-items",
    get_spoil_ticks = function(quality)
        return quality == "normal" and 600 or 0
    end
}
assert(Perishables.is_eligible(quality_sensitive, {}, "normal"))
assert(not Perishables.is_eligible(quality_sensitive, {}, "rare"))

local supported_qualities = Perishables.get_supported_qualities({
    normal = {}, uncommon = {}, rare = {}, epic = {}, legendary = {},
    ["quality-unknown"] = {}
})
assert(#supported_qualities == 5, "internal quality-unknown must not become a pod quality tier")
assert(supported_qualities[1].name == "normal" and supported_qualities[5].name == "legendary",
    "supported pod qualities must follow native player-facing quality order")

local eligible, excluded = Perishables.collect({
    item = {
        ["ordinary-perishable"] = item("ordinary-perishable", {spoil_ticks = 600}),
        ["py-nuclear-item"] = item("py-nuclear-item", {spoil_ticks = 600, subgroup = "py-nuclear"})
    },
    ["item-with-tags"] = {
        ["tagged-perishable"] = item("tagged-perishable", {spoil_ticks = 600})
    }
}, {})

assert(#eligible == 2, "collect should include both eligible item prototype types")
assert(#excluded == 1 and excluded[1].name == "py-nuclear-item",
    "collect should record the excluded nuclear subgroup")

print("Perishable eligibility tests passed.")
