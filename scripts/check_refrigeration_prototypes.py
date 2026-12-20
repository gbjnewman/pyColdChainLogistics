"""Check the generated thermal prototypes against actual loaded Factorio data."""

import argparse
from copy import deepcopy
import json
from collections import defaultdict
from pathlib import Path

EQUIPMENT = {
    "inserter": ("inserter", 1),
    "steel-chest": ("container", 4),
    "passive-provider-chest": ("logistic-container", 4),
    "active-provider-chest": ("logistic-container", 4),
    "storage-chest": ("logistic-container", 4),
    "requester-chest": ("logistic-container", 4),
    "buffer-chest": ("logistic-container", 4),
}

PY_STORAGE = {
    f"py-{family}-{role}": ("container" if role == "basic" else "logistic-container", units)
    for family, units in (("shed", 8), ("storehouse", 16), ("warehouse", 24), ("deposit", 32))
    for role in ("basic", "passive-provider", "active-provider", "storage", "requester", "buffer")
}

PY_PACKS = [
    ["automation-science-pack", "py-science-pack-1"],
    ["logistic-science-pack"], ["py-science-pack-2"],
    ["chemical-science-pack", "py-science-pack-3"],
]
BASE_PACKS = [
    ["automation-science-pack", "logistic-science-pack"],
    ["chemical-science-pack"], ["production-science-pack"],
    ["utility-science-pack"],
]
MECHANICAL_FIELDS = (
    "collision_box", "collision_mask", "selection_box", "inventory_size",
    "logistic_mode", "trash_inventory_size", "max_logistic_slots", "inventory_type",
    "rotation_speed", "extension_speed",
    "energy_per_movement", "energy_per_rotation", "energy_source",
    "pickup_position", "insert_position", "stack_size_bonus",
    "max_health", "heating_energy", "surface_conditions",
)

PRESERVATION_INSERTERS = {
    "fast-inserter": {
        "variant": "preservation-fast-inserter",
        "movement": "10kJ", "rotation": "10kJ", "drain": "0.5kW",
        "ingredients": {"fast-inserter": 1, "electronic-circuit": 2,
                        "cold-chain-cooling-unit-mk1": 1},
    },
    "long-handed-inserter": {
        "variant": "preservation-long-inserter",
        "movement": "15kJ", "rotation": "15kJ", "drain": "0.7kW",
        "ingredients": {"long-handed-inserter": 1, "electronic-circuit": 3,
                        "cold-chain-cooling-unit-mk1": 1},
    },
    "bulk-inserter": {
        "variant": "preservation-bulk-inserter",
        "movement": "25kJ", "rotation": "25kJ", "drain": "1kW",
        "ingredients": {"bulk-inserter": 1, "advanced-circuit": 2,
                        "cold-chain-cooling-unit-mk1": 2},
    },
    "stack-inserter": {
        "variant": "preservation-stack-inserter",
        "movement": "40kJ", "rotation": "40kJ", "drain": "2kW",
        "ingredients": {"stack-inserter": 1, "advanced-circuit": 4,
                        "processing-unit": 1, "cold-chain-cooling-unit-mk1": 4},
    },
}


TIER_TINTS = (
    (0.7, 0.9, 1), (0.35, 0.7, 1),
    (0.65, 0.4, 1), (0.35, 0.95, 0.95),
)


def colour(tint=None):
    if tint is None:
        return (1, 1, 1, 1)
    if isinstance(tint, dict):
        channels = [tint.get(c, 0) for c in "rgb"]
        alpha = tint.get("a")
    else:
        channels = tint[:3]
        alpha = tint[3] if len(tint) > 3 else None
    scale = 255 if max(*channels, alpha or 0) > 1 else 1
    return (*[c / scale for c in channels], 1 if alpha is None else alpha / scale)


def badge_filename(tier):
    return "thermal-freezer.png" if tier == 4 else f"thermal-mk{tier}.png"


def check_icons(source, layers, tier):
    original = source.get("icons") or [{"icon": source["icon"]}]
    assert len(layers) == len(original) + 1, layers
    assert layers[-1]["icon"].endswith(badge_filename(tier)), layers
    assert layers[-1].get("icon_size") == 512, layers[-1]
    assert colour(layers[-1].get("tint")) == (1, 1, 1, 1), layers[-1]
    for before, after in zip(original, layers[:-1]):
        assert before["icon"] == after["icon"], (before, after)
        expected = tuple(a * b for a, b in zip(colour(before.get("tint")), (*TIER_TINTS[tier - 1], 1)))
        actual = colour(after.get("tint"))
        assert all(abs(a - b) < 1e-5 for a, b in zip(actual, expected)), (after, expected)


def sprite_filenames(value):
    """Return all sprite source paths nested in a prototype graphics structure."""
    if isinstance(value, dict):
        result = [value["filename"]] if isinstance(value.get("filename"), str) else []
        for child in value.values():
            result.extend(sprite_filenames(child))
        return result
    if isinstance(value, list):
        result = []
        for child in value:
            result.extend(sprite_filenames(child))
        return result
    return []


def sprite_nodes(value):
    """Return sprite dictionaries nested in a prototype graphics structure."""
    if isinstance(value, dict):
        result = [value] if isinstance(value.get("filename"), str) else []
        for child in value.values():
            result.extend(sprite_nodes(child))
        return result
    if isinstance(value, list):
        result = []
        for child in value:
            result.extend(sprite_nodes(child))
        return result
    return []


def check_world_mark(graphics, tier, context):
    expected = badge_filename(tier)
    matches = [sprite for sprite in sprite_nodes(graphics)
               if sprite.get("filename", "").endswith(expected)]
    assert matches, (
        f"{context}: missing in-world {expected} badge", sprite_filenames(graphics))
    assert all((sprite.get("width"), sprite.get("height")) == (512, 512)
               for sprite in matches), (context, matches)


def quantities(entries):
    return {e["name"]: e["amount"] for e in entries}


def check_legacy_refrigerator_recipe(data, *, tiberium=False):
    """Verify legacy refrigerator recipes use thermal materials in every profile."""
    if tiberium:
        assert "tiberium-fuel-cell" in data["item"]
        assert "tiberium-fuel-cell" in data["recipe"]
    cooling = {"cold-chain-cooling-unit-mk1": 4}
    recipe = data["recipe"]["refrigerater"]
    assert not recipe.get("enabled", True) and not recipe.get("hidden", False)
    assert recipe.get("alternative_unlock_methods") == ["cold-chain-refrigeration-mk1"]
    assert quantities(recipe["ingredients"]) == {"steel-chest": 1, **cooling}
    assert quantities(recipe["results"]) == {"refrigerater": 1}
    for kind in ("passive-provider", "requester", "buffer"):
        recipe = data["recipe"]["logistic-refrigerater-" + kind]
        assert not recipe.get("enabled", True) and not recipe.get("hidden", False)
        assert recipe.get("alternative_unlock_methods") == ["cold-chain-refrigeration-mk1"]
        assert quantities(recipe["ingredients"]) == {kind + "-chest": 1, **cooling}
        assert quantities(recipe["results"]) == {"logistic-refrigerater-" + kind: 1}
    print("PASS legacy refrigerator recipes: ordinary storage gates and MK1 cooling units (Tiberium-independent).")


def remap_mining_result(minable, source_item, target_item):
    """Return the source mining definition with only its depot item replaced."""
    expected = deepcopy(minable)
    if expected.get("result") is not None:
        assert expected.get("results") is None, expected
        assert expected["result"] == source_item, (expected, source_item)
        expected["result"] = target_item
        return expected

    results = expected.get("results")
    assert results, expected
    matches = 0
    for result in results:
        if result.get("name") == source_item and result.get("type", "item") == "item":
            result["name"] = target_item
            matches += 1
    assert matches == 1, (expected, source_item, matches)
    return expected


def check_transport_drones(data, items):
    """Validate the optional depot prototype matrix against final loaded upstream prototypes."""
    recipes = data["recipe"]
    machines = data["assembling-machine"]
    containers = data["container"]
    families = (
        ("supply", "supply-depot", "supply-depot-machine"),
        ("request", "request-depot-item", "request-depot-item"),
    )
    qualities = (
        (0, ""), (1, "-uncommon"), (2, "-rare"),
        (3, "-epic"), (5, "-legendary"),
    )

    active_qualities = []
    for level, suffix in qualities:
        supply_source = "supply-depot-chest" + suffix
        request_source = "request-depot-stock-chest" + suffix
        supply_present = supply_source in containers
        request_present = request_source in containers
        assert supply_present == request_present, (
            "Transport Drones quality source prototypes are incomplete", level)
        if supply_present:
            active_qualities.append((level, suffix, supply_source, request_source))
    assert active_qualities and active_qualities[0][0] == 0, (
        "Transport Drones normal-quality cargo prototypes are missing")

    for family, base_item, base_entity in families:
        source_item = items[base_item]
        source_entity = machines[base_entity]
        for tier in range(1, 4):
            item_name = f"refrigerated-transport-{family}-depot-mk{tier}"
            entity_name = item_name + "-machine" if family == "supply" else item_name
            item = items[item_name]
            entity = machines[entity_name]
            assert item["place_result"] == entity_name, (family, tier, item.get("place_result"))
            check_world_mark({
                "graphics_set": entity.get("graphics_set"),
                "stateless_visualisation": entity.get("stateless_visualisation"),
                "stateless_visualisation_variations": entity.get("stateless_visualisation_variations"),
            }, tier, entity_name)
            assert entity["minable"] == remap_mining_result(
                source_entity["minable"], base_item, item_name), (family, tier, entity["minable"])
            assert item["stack_size"] == source_item["stack_size"], (family, tier)
            for field in MECHANICAL_FIELDS:
                assert source_entity.get(field) == entity.get(field), (
                    family, tier, field, source_entity.get(field), entity.get(field))

            recipe = recipes[item_name]
            previous = base_item if tier == 1 else (
                f"refrigerated-transport-{family}-depot-mk{tier-1}")
            cooling_unit = f"cold-chain-cooling-unit-mk{tier}"
            ingredients = quantities(recipe["ingredients"])
            assert set(ingredients) == {previous, cooling_unit}, (
                family, tier, ingredients)
            assert ingredients[previous] == 1 and ingredients[cooling_unit] > 0, (
                family, tier, ingredients)
            assert quantities(recipe["results"]) == {item_name: 1}, (family, tier)
            assert recipe.get("alternative_unlock_methods") == [
                f"cold-chain-refrigeration-mk{tier}"], (family, tier)
            assert not recipe.get("enabled", True) and not recipe.get("hidden", False), (
                family, tier, recipe)
            assert f"request-{item_name}" in recipes, (
                "Transport Drones request recipe missing for " + item_name)

            for level, suffix, supply_source, request_source in active_qualities:
                source_name = (supply_source if family == "supply" else request_source)
                target_name = item_name + (
                    "-chest" if family == "supply" else "-stock-chest") + suffix
                source_chest = containers[source_name]
                target_chest = containers[target_name]
                assert target_chest["minable"] == remap_mining_result(
                    source_chest["minable"], base_item, item_name), (
                        family, tier, level, target_name, target_chest["minable"])
                assert target_chest["inventory_size"] == source_chest["inventory_size"], (
                    family, tier, level, target_name)
                assert target_chest.get("placeable_by", {}).get("item") == item_name, (
                    family, tier, level, target_name)
                for field in MECHANICAL_FIELDS:
                    assert source_chest.get(field) == target_chest.get(field), (
                        family, tier, level, field, source_chest.get(field),
                        target_chest.get(field))
    print("PASS Transport Drones depot recipes, research gates, family mechanics and "
          f"{len(active_qualities)} upstream cargo-chest quality variants.")


def check_preservation_inserters(data, items, space_age):
    """Check the canonical legacy-identity inserters and their powered mechanics."""
    recipes = data["recipe"]
    energy_fields = {"energy_per_movement", "energy_per_rotation", "energy_source"}
    for ordinary, spec in PRESERVATION_INSERTERS.items():
        if ordinary == "stack-inserter" and not space_age:
            continue
        variant = spec["variant"]
        base = data["inserter"][ordinary]
        entity = data["inserter"][variant]
        item = items[variant]
        minable = entity.get("minable") or {}
        mined = ({minable["result"]: 1} if minable.get("result")
                 else quantities(minable.get("results", [])))
        assert mined == {variant: 1}, (variant, minable)
        assert item["place_result"] == variant, variant
        assert item["stack_size"] == items[ordinary]["stack_size"], variant
        for field in MECHANICAL_FIELDS:
            if field not in energy_fields:
                assert base.get(field) == entity.get(field), (
                    variant, field, base.get(field), entity.get(field))
        assert entity["energy_per_movement"] == spec["movement"], variant
        assert entity["energy_per_rotation"] == spec["rotation"], variant
        energy = entity["energy_source"]
        assert energy["type"] == "electric" and energy["usage_priority"] == "secondary-input", variant
        assert energy["drain"] == spec["drain"], variant
        recipe = recipes[variant]
        assert not recipe.get("enabled", True) and not recipe.get("hidden", False), variant
        assert quantities(recipe["ingredients"]) == spec["ingredients"], (
            variant, quantities(recipe["ingredients"]))
        assert quantities(recipe["results"]) == {variant: 1}, variant

    for ordinary in ("fast-inserter", "long-handed-inserter", "bulk-inserter", "stack-inserter"):
        obsolete = "refrigerated-" + ordinary
        assert obsolete not in items and obsolete not in data["inserter"] and obsolete not in recipes, obsolete
    print("PASS canonical preservation inserters: ordinary mechanics, powered draw and Mk1 research material.")


def check_preservation_wagon(data, items):
    """The legacy preservation-wagon identity is the sole thermal cargo wagon."""
    base = data["cargo-wagon"]["cargo-wagon"]
    entity = data["cargo-wagon"]["preservation-wagon"]
    item = items["preservation-wagon"]
    for field in MECHANICAL_FIELDS:
        if field != "inventory_size":
            assert base.get(field) == entity.get(field), (
                "preservation-wagon", field, base.get(field), entity.get(field))
    assert entity["inventory_size"] == 40 or entity["inventory_size"] == base["inventory_size"], (
        "preservation-wagon capacity must retain its established 40 slots or follow Py's final base capacity",
        entity["inventory_size"], base["inventory_size"])
    minable = entity.get("minable") or {}
    mined = ({minable["result"]: 1} if minable.get("result")
             else quantities(minable.get("results", [])))
    assert mined == {"preservation-wagon": 1}, minable
    assert item["place_result"] == "preservation-wagon"
    assert item["stack_size"] == items["cargo-wagon"]["stack_size"]
    recipe = data["recipe"]["preservation-wagon"]
    assert not recipe.get("enabled", True) and not recipe.get("hidden", False)
    assert quantities(recipe["ingredients"]) == {
        "cargo-wagon": 1, "cold-chain-cooling-unit-mk1": 8}
    assert quantities(recipe["results"]) == {"preservation-wagon": 1}
    assert recipe.get("alternative_unlock_methods") == ["cold-chain-refrigeration-mk1"]
    assert "refrigerated-cargo-wagon" not in items
    assert "refrigerated-cargo-wagon" not in data["cargo-wagon"]
    assert "refrigerated-cargo-wagon" not in data["recipe"]
    print("PASS canonical preservation wagon: cargo-wagon mechanics, research gate and cooling-unit recipe.")


def check(data, full_py, industry, space_age, transport_drones=False):
    check_legacy_refrigerator_recipe(data)
    recipes, tech = data["recipe"], data["technology"]
    items = {**data["item"], **data.get("item-with-entity-data", {})}
    check_preservation_inserters(data, items, space_age)
    check_preservation_wagon(data, items)
    equipment = dict(EQUIPMENT)
    if industry:
        equipment.update(PY_STORAGE)

    expected = {}
    for ordinary, (kind, units) in equipment.items():
        expected[f"refrigerated-{ordinary}"] = (ordinary, kind, units, 1)
        if ordinary == "py-warehouse-basic":
            expected["freezing-py-warehouse-basic"] = (ordinary, kind, units, 4)

    actual = {n for n in items if n.startswith("refrigerated-")}
    if transport_drones:
        actual = {n for n in actual if not n.startswith("refrigerated-transport-")}
        check_transport_drones(data, items)
    if "freezing-py-warehouse-basic" in items:
        actual.add("freezing-py-warehouse-basic")
    assert actual == set(expected), (actual - set(expected), set(expected) - actual)

    for variant, (ordinary, kind, units, tier) in expected.items():
        base, entity = data[kind][ordinary], data[kind][variant]
        assert all(base.get(k) == entity.get(k) for k in MECHANICAL_FIELDS), (
            variant, [k for k in MECHANICAL_FIELDS if base.get(k) != entity.get(k)])
        assert entity["minable"]["result"] == variant, variant
        assert items[variant]["place_result"] == variant, variant
        assert items[variant]["stack_size"] == items[ordinary]["stack_size"], variant
        check_icons(items[ordinary], items[variant]["icons"], tier)
        check_icons(items[ordinary], entity["icons"], tier)
        if kind in ("container", "logistic-container"):
            check_world_mark(
                entity.get("picture") or entity.get("pictures")
                or entity.get("stateless_visualisation")
                or entity.get("stateless_visualisation_variations"),
                tier, variant)
        else:
            check_world_mark(
                entity.get("stateless_visualisation")
                or entity.get("stateless_visualisation_variations"),
                tier, variant)
        if items[ordinary].get("dark_background_icons"):
            check_icons({"icons": items[ordinary]["dark_background_icons"]},
                        items[variant]["dark_background_icons"], tier)
        assert entity["localised_name"] == items[variant]["localised_name"]
        assert entity["localised_description"] == items[variant]["localised_description"]
        recipe = recipes[variant]
        assert not recipe.get("enabled", True), variant
        assert not recipe.get("hidden", False), variant
        required_tech = f"cold-chain-refrigeration-mk{tier}" if tier < 4 else "cold-chain-freezing"
        assert recipe.get("alternative_unlock_methods") == [required_tech], variant
        assert quantities(recipe["results"]) == {variant: 1}, variant
        prior = ordinary if tier == 1 else f"refrigerated-{ordinary}"
        inputs = {prior: 1}
        if tier < 4:
            inputs[f"cold-chain-cooling-unit-mk{tier}"] = units
        else:
            inputs.update({"heat-exchanger": 2, "processing-unit": 2,
                           "electric-engine-unit": 4})
        assert quantities(recipe["ingredients"]) == inputs, variant
        next_upgrade = None
        if tier == 1 and ordinary == "py-warehouse-basic":
            next_upgrade = "freezing-py-warehouse-basic"
        assert entity.get("next_upgrade") == next_upgrade, variant
        if next_upgrade:
            assert entity["fast_replaceable_group"] == data[kind][next_upgrade]["fast_replaceable_group"]

    # Legacy research remains present with unchanged effects, but it no
    # longer appears in the visible progression or unlocks on fresh forces.
    retired = {
        "refrigerater", "logistic-refrigerater", "preservation-warehouse-tech",
        "preservation-wagon", "preservation-fast-inserter",
        "preservation-long-inserter-tech", "preservation-bulk-inserter-tech",
        "preservation-platform-warehouse",
    } & tech.keys()
    for name in retired:
        assert tech[name]["hidden"] and not tech[name].get("enabled", True), name
        for effect in tech[name].get("effects", []):
            if effect["type"] == "unlock-recipe":
                assert not recipes[effect["recipe"]].get("enabled", True), effect
    for name, technology in tech.items():
        if not technology.get("hidden", False) and technology.get("enabled", True):
            assert not retired.intersection(technology.get("prerequisites", [])), name

    # The established preservation-warehouse identity is the standalone
    # freezer outside PyIndustry and remains the legacy migration source in Py.
    legacy_freezer = items["preservation-warehouse"]
    check_icons({"icon": "__pyColdChainLogistics__/graphics/icons/preservation-warehouse.png"},
                legacy_freezer["icons"], 4)
    check_world_mark(data["container"]["preservation-warehouse"].get("picture"), 4,
                     "preservation-warehouse")

    if not industry:
        freezer_recipe = recipes["preservation-warehouse"]
        assert items["preservation-warehouse"]["place_result"] == "preservation-warehouse"
        assert not freezer_recipe.get("enabled", True) and not freezer_recipe.get("hidden", False)
        assert quantities(freezer_recipe["ingredients"]) == {
            "refrigerated-steel-chest": 4, "heat-exchanger": 2,
            "processing-unit": 2, "electric-engine-unit": 4}
        assert freezer_recipe.get("alternative_unlock_methods") == ["cold-chain-freezing"]
    assert "freezing-warehouse" not in items
    assert "freezing-warehouse" not in data["container"]
    assert "freezing-warehouse" not in recipes

    if space_age:
        platform = tech["cold-chain-platform-freezing"]
        assert not platform.get("hidden", False) and platform.get("enabled", True)
        assert platform["icons"][-1]["icon"].endswith("thermal-freezer.png"), platform["icons"]
        for name in ("preservation-platform-warehouse", "preservation-platform-unloading-bay"):
            if name in data["cargo-bay"]:
                entity = data["cargo-bay"][name]
                check_world_mark(entity.get("graphics_set", {}).get("picture"), 4,
                                 name + " planetary artwork")
                platform_graphics = entity.get("platform_graphics_set", {}).get("picture")
                if platform_graphics:
                    check_world_mark(platform_graphics, 4, name + " platform artwork")
                assert items[name]["icons"][-1]["icon"].endswith("thermal-freezer.png"), (
                    name, items[name].get("icons"))
        assert {"cold-chain-freezing", "space-platform"} <= set(platform["prerequisites"])
        freezer = "freezing-py-warehouse-basic" if industry else "preservation-warehouse"
        bays = {"preservation-platform-warehouse": ("cold-chain-freezing-cargo-bay", "cargo-bay")}
        if "preservation-platform-unloading-bay" in recipes:
            bays["preservation-platform-unloading-bay"] = (
                "cold-chain-freezing-unloading-bay", "landing-pad-unloading-bay")
            assert "landing-pad-unloading-bay" in platform["prerequisites"]
        assert {e["recipe"] for e in platform["effects"]} == {v[0] for v in bays.values()}
        for old, (new, ordinary) in bays.items():
            assert quantities(recipes[old]["ingredients"]) == {
                "preservation-warehouse": 1, ordinary: 1}
            assert quantities(recipes[new]["ingredients"]) == {freezer: 1, ordinary: 1}
            assert quantities(recipes[new]["results"]) == {old: 1}
            assert not recipes[new].get("enabled", True)
        print("PASS visible Space Age freezing bays use the new freezer and retain legacy recipes.")
    print(f"PASS {len(retired)} retired research prototypes are hidden and disabled by default.")

    # Each tier's research must grant access to its actual manufacturing
    # materials, and the equipment recipes must have no static unlocks yet.
    unlocks, producers = defaultdict(set), defaultdict(set)
    for name, t in tech.items():
        for effect in t.get("effects", []):
            if effect["type"] == "unlock-recipe":
                unlocks[effect["recipe"]].add(name)
    for name, r in recipes.items():
        if r.get("hidden", False):
            continue
        for result in r.get("results", []):
            if result.get("type", "item") == "item":
                producers[result["name"]].add(name)

    def ancestors(name):
        pending, seen = list(tech[name].get("prerequisites", [])), set()
        while pending:
            p = pending.pop()
            if p not in seen:
                seen.add(p)
                pending.extend(tech[p].get("prerequisites", []))
        return seen

    def science(name):
        return {i[0] for i in tech[name].get("unit", {}).get("ingredients", [])}

    def unlocked_ingredient(ingredient, prior_tech):
        return any(recipes[r].get("enabled", True) or unlocks[r] & prior_tech
                   for r in producers[ingredient])

    components = [
        {"engine-unit": 1, "electronic-circuit": 2, "plastic-bar": 10},
        {"pump": 1, "rubber": 4, "niobium-plate": 2} if full_py else
        {"pump": 1, "plastic-bar": 4, "battery": 2},
        {"electric-engine-unit": 1, "advanced-circuit": 1, "niobium-plate": 4}
        if full_py else
        {"electric-engine-unit": 1, "advanced-circuit": 1, "low-density-structure": 4},
    ]
    packs, previous = set(), None
    for tier, tier_packs in enumerate(PY_PACKS if full_py else BASE_PACKS, 1):
        packs.update(tier_packs)
        tech_name = f"cold-chain-refrigeration-mk{tier}" if tier < 4 else "cold-chain-freezing"
        t = tech[tech_name]
        assert not t.get("hidden", False), tech_name
        assert t.get("enabled", True), tech_name
        check_icons(items["refrigerater"], t["icons"], tier)
        prior = ancestors(tech_name)
        assert not prior.intersection(retired), tech_name
        assert tech_name not in prior and (previous is None or previous in prior), tech_name
        assert science(tech_name) == packs, (tech_name, science(tech_name), packs)
        assert all(science(p) <= packs for p in prior), tech_name
        # Py costs use the lower end of the actual loaded research stage,
        # not vanilla's much smaller science cycle durations/counts.
        expected_cost = ((50, 45), (160, 60), (450, 90), (1500, 120)) if full_py else (
            (50, 30), (100, 30), (200, 30), (1500, 60))
        assert (t["unit"]["count"], t["unit"]["time"]) == expected_cost[tier - 1], tech_name
        if full_py:
            expected_amounts = (
                (2, 1), (3, 2, 1), (6, 3, 2, 1), (20, 10, 6, 3, 2, 1),
            )
            ordered_packs = [p for group in PY_PACKS[:tier] for p in group]
            assert dict(t["unit"]["ingredients"]) == dict(zip(ordered_packs, expected_amounts[tier - 1])), tech_name
        if tier < 4:
            unit = f"cold-chain-cooling-unit-mk{tier}"
            check_icons({"icon": "__pyColdChainLogistics__/graphics/icons/cooling-unit.png"},
                        items[unit]["icons"], tier)
            r = recipes[unit]
            assert not r.get("enabled", True) and not r.get("hidden", False)
            assert quantities(r["results"]) == {unit: 4}
            assert quantities(r["ingredients"]) == components[tier-1]
            assert unlocks[unit] == {tech_name}, (unit, unlocks[unit])
            for item in components[tier-1]:
                assert unlocked_ingredient(item, prior), (tech_name, item)
        else:
            for item in ("heat-exchanger", "processing-unit", "electric-engine-unit"):
                assert unlocked_ingredient(item, prior), (tech_name, item)
        print(f"PASS {tech_name}: {', '.join(sorted(packs))}")
        previous = tech_name

    for name in expected:
        assert not unlocks[name], (name, unlocks[name])

    # The ordinary equipment gate must be real, visible and independent of
    # thermal research. Verify it against the final loaded technology tree.
    for ordinary, (kind, units) in equipment.items():
        if kind not in ("container", "logistic-container"):
            continue
        base_recipe = recipes[ordinary]
        gates = sorted(t for t in unlocks[ordinary]
                       if not tech[t].get("hidden", False) and tech[t].get("enabled", True))
        assert base_recipe.get("enabled", True) or gates, (ordinary, "No ordinary equipment unlock")
        print(f"STORAGE {ordinary}: {data[kind][ordinary]['inventory_size']} slots, "
              f"{units} cooling units, ordinary gate: {', '.join(gates) or 'default'}; "
              f"ordinary ingredients: {quantities(base_recipe['ingredients'])}")

    name = "freezing-py-warehouse-basic" if industry else "preservation-warehouse"
    if not industry:
        # The original technology remains as a hidden migration source. It
        # must not be an active unlock for the canonical freezer recipe.
        assert all(
            tech[technology].get("hidden", False)
            and not tech[technology].get("enabled", True)
            for technology in unlocks[name]
        ), (name, unlocks[name])
    proxy = data["electric-energy-interface"]["cold-chain-power-proxy"]
    legacy_proxy = data["roboport"]["warehouse-power-proxy"]
    assert proxy["collision_box"] == proxy["selection_box"], (
        "Electrical freezer proxy must keep its small, non-thermal collision footprint")
    assert proxy["energy_source"]["usage_priority"] == "secondary-input"
    assert proxy["energy_source"].get("buffer_capacity")
    assert proxy["energy_source"].get("input_flow_limit"), \
        "EII must retain a native buffer-recharge limit"
    assert proxy.get("energy_usage")
    assert float(proxy["energy_source"]["input_flow_limit"].removesuffix("MW")) == \
        3 * float(proxy["energy_usage"].removesuffix("MW"))
    if space_age:
        freezer = data["container"][name]
        legacy_proxy = data["roboport"]["warehouse-power-proxy"]
        assert not freezer.get("heating_energy"), (
            "Powered freezer must not require Space Age environmental heating")
        assert not proxy.get("heating_energy"), (
            "Freezer power interface must not inherit environmental heating")
        assert not legacy_proxy.get("heating_energy"), (
            "Legacy warehouse power proxy must not inherit roboport heating")

    for level in range(1, 11):
        efficiency = tech[f"cold-chain-thermal-efficiency-{level}"]
        previous = "cold-chain-freezing" if level == 1 else f"cold-chain-thermal-efficiency-{level - 1}"
        assert efficiency.get("upgrade") and efficiency.get("max_level") == level
        assert efficiency.get("prerequisites") == [previous]
        assert efficiency.get("unit", {}).get("count_formula") == "50 * L"
    assert "cold-chain-thermal-efficiency-11" not in tech
    print(f"PASS {len(expected)} generated equipment variants, recipes, mechanical fields and upgrade paths.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("data", type=Path)
    parser.add_argument("--full-py", action="store_true")
    parser.add_argument("--industry", action="store_true")
    parser.add_argument("--space-age", action="store_true")
    parser.add_argument("--transport-drones", action="store_true",
                        help="Validate refrigerated Transport Drones depot prototypes")
    parser.add_argument("--tiberium-recipe-only", action="store_true",
                        help="Check the legacy recipe in the dedicated Tiberium profile")
    args = parser.parse_args()
    data = json.loads(args.data.read_text(encoding="utf-8"))
    if args.tiberium_recipe_only:
        if args.full_py or args.industry or args.space_age or args.transport_drones:
            parser.error("--tiberium-recipe-only expects the dedicated base-game profile")
        check_legacy_refrigerator_recipe(data, tiberium=True)
    else:
        check(data, args.full_py, args.industry or args.full_py, args.space_age,
              args.transport_drones)
