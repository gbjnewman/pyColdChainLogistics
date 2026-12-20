"""Assert Py progression against the actual Factorio data-stage output."""

import argparse
import json
from collections import defaultdict
from pathlib import Path
from statistics import median

SCIENCE = [
    "automation-science-pack", "py-science-pack-1", "logistic-science-pack",
    "py-science-pack-2", "chemical-science-pack", "py-science-pack-3",
]
# Technology -> (number of cumulative science packs, exact unlocked recipes).
EXPECTED = {
    "preservation-warehouse-tech": (6, ["preservation-warehouse"]),
}

CAPACITIES = [
    ("container", "refrigerater", "steel-chest"),
    ("container", "preservation-warehouse", "py-warehouse-basic"),
    ("cargo-wagon", "preservation-wagon", "cargo-wagon"),
    *[("logistic-container", "logistic-refrigerater-" + kind, kind + "-chest")
      for kind in ("passive-provider", "requester", "buffer")],
]

def name(entry):
    return entry["name"] if isinstance(entry, dict) else entry[0]


# Candidate inputs are intentionally explicit: we are designing a small
# thermal progression, not trying to enumerate every item in the modpack.
THERMAL_EQUIPMENT = [
    "inserter", "long-handed-inserter", "fast-inserter", "bulk-inserter",
    "steel-chest", "passive-provider-chest", "requester-chest", "buffer-chest",
    "cargo-wagon", "py-warehouse-basic",
]
THERMAL_MATERIALS = [
    "engine-unit", "electric-engine-unit", "electronic-circuit",
    "advanced-circuit", "processing-unit", "plastic-bar", "rubber",
    "steel-plate", "copper-plate", "aluminium-plate", "titanium-plate",
    "niobium-plate", "small-parts-01", "small-parts-02", "mechanical-parts-01", "mechanical-parts-02",
    "electronics-mk01", "electronics-mk02", "fan", "pump", "heat-exchanger",
    "heating-system", "cryocooler", "cryostat", "cooling-system", "battery-mk01",
]
# Latest acceptable research gates for the agreed first design. The actual
# variant recipe and full prerequisite assertions belong to the prototype batch.
THERMAL_EQUIPMENT_GATES = dict(zip(THERMAL_EQUIPMENT, (
    1, 2, 3, 4, 1, 3, 3, 3, 2, 2,
)))
THERMAL_MATERIAL_GATES = {
    "engine-unit": 2, "electronic-circuit": 2, "plastic-bar": 2,
    "pump": 3, "rubber": 3, "niobium-plate": 3,
    "electric-engine-unit": 4, "advanced-circuit": 4,
    "heat-exchanger": 6, "processing-unit": 6,
}
PY_SCIENCE_RANK = {pack: rank for rank, pack in enumerate(
    SCIENCE + ["production-science-pack", "py-science-pack-4",
               "utility-science-pack", "space-science-pack"], start=1)}
PY_SCIENCE_RANK["military-science-pack"] = 3


def audit_thermal_inputs(recipes, unlocks, producers, ancestors, science):
    # Report the actual final prototype data. Research tier is a lower
    # bound: a machine, feedstock or alternative producer can add further
    # constraints. Unknown packs are not silently treated as early research.
    tech_ranks = {}

    def tech_rank(technology):
        if technology not in tech_ranks:
            packs = set().union(*(science(t) for t in
                                 {technology} | ancestors(technology)))
            tech_ranks[technology] = max(
                (PY_SCIENCE_RANK.get(p, 99) for p in packs), default=0)
        return tech_ranks[technology]

    def recipe_gate(recipe_name):
        if recipes[recipe_name].get("enabled", True):
            return 0, "enabled by default"
        technologies = sorted(unlocks[recipe_name], key=lambda t: (tech_rank(t), t))
        if not technologies:
            return 99, "no visible research unlock"
        rank = tech_rank(technologies[0])
        return rank, ", ".join(t for t in technologies if tech_rank(t) == rank)

    def rank_label(rank):
        labels = ["start", "automation", "Py1", "logistic", "Py2",
                  "chemical", "Py3", "production", "Py4", "utility", "space"]
        return labels[rank] if rank < len(labels) else "unknown"

    def describe_ingredient(item):
        if isinstance(item, dict):
            return f"{item.get('amount', '?')} {name(item)}"
        return f"{item[1]} {name(item)}"

    print("\nTHERMAL INPUT AUDIT — nominal research gates from final prototypes")
    print("These are research bounds, not proof of full production-chain access.")
    for label, items in (("Equipment", THERMAL_EQUIPMENT),
                         ("Materials", THERMAL_MATERIALS)):
        print(f"\n{label}")
        for item in items:
            routes = sorted(producers[item], key=lambda r: (recipe_gate(r)[0], r))
            if not routes:
                print(f"  {item}: no visible producer found")
                continue
            best = recipe_gate(routes[0])[0]
            # Prefer the recipe with the canonical equipment/item ID, plus
            # up to two other earliest routes for alternative Py processes.
            selected = ([item] if item in routes else [])
            selected += [r for r in routes if r not in selected
                         and recipe_gate(r)[0] == best][:2]
            if not selected:
                selected = routes[:1]
            for recipe_name in selected:
                recipe = recipes[recipe_name]
                rank, gate = recipe_gate(recipe_name)
                ingredients = ", ".join(describe_ingredient(i)
                                        for i in recipe.get("ingredients", []))
                print(f"  {item}: {rank_label(rank)} | {recipe_name} | "
                      f"{gate} | {ingredients}")

    for item, tier in THERMAL_EQUIPMENT_GATES.items():
        assert item in producers[item], f"{item}: ordinary recipe missing"
        rank, gate = recipe_gate(item)
        assert rank <= tier, (item, rank_label(rank), gate, rank_label(tier))
    for item, tier in THERMAL_MATERIAL_GATES.items():
        assert any(recipe_gate(r)[0] <= tier for r in producers[item]), (
            item, f"no known producer by {rank_label(tier)}")
    print("PASS: thermal design equipment and material research-gate bounds.")



def audit_thermal_balance(data):
    """Report costs from final loaded prototypes, not assumed vanilla data."""
    technologies, recipes = data["technology"], data["recipe"]

    def rank(unit):
        return max((PY_SCIENCE_RANK.get(name(pack), 99)
                    for pack in unit["ingredients"]), default=0)

    def finite(technology):
        unit = technology.get("unit", {})
        return (technology.get("enabled", True) and not technology.get("hidden", False)
                and isinstance(unit.get("count"), (int, float))
                and unit["count"] > 0 and unit.get("time", 0) > 0
                and unit.get("ingredients"))

    def pack_totals(unit):
        return ", ".join(f"{name(p)}={unit['count'] * (p[1] if isinstance(p, list) else p['amount']):g}"
                         for p in unit["ingredients"])

    efficiency = technologies["cold-chain-thermal-efficiency-10"]
    efficiency_unit = efficiency["unit"]
    assert efficiency.get("upgrade") and efficiency.get("max_level") == 10
    assert efficiency.get("prerequisites") == ["cold-chain-thermal-efficiency-9"]
    assert efficiency_unit.get("count_formula") == "50 * L"
    assert rank(efficiency_unit) == rank(technologies["cold-chain-freezing"]["unit"])
    assert "cold-chain-thermal-efficiency-11" not in technologies
    print("BALANCE Thermal Efficiency: 10 finite levels, 50 * L units, "
          f"same Py science stage as Cryogenic Engineering ({rank(efficiency_unit)}).")

    print("\nBALANCE RESEARCH — finite visible research at the same highest science stage")
    for tier, thermal_name in enumerate((
        "cold-chain-refrigeration-mk1", "cold-chain-refrigeration-mk2",
        "cold-chain-refrigeration-mk3", "cold-chain-freezing",
    ), 1):
        unit = technologies[thermal_name]["unit"]
        stage = rank(unit)
        peers = [t["unit"] for key, t in technologies.items()
                 if not key.startswith("cold-chain-") and finite(t) and rank(t["unit"]) == stage]
        assert peers, f"No same-stage research comparator for {thermal_name}"
        counts = [u["count"] for u in peers]
        lab_seconds = [u["count"] * u["time"] for u in peers]
        print(f"BALANCE Mk{tier}: {unit['count']:g} cycles x {unit['time']:g}s; "
              f"lab-seconds={unit['count'] * unit['time']:g}; {pack_totals(unit)}")
        print(f"BALANCE Mk{tier} peers: n={len(peers)}, median cycles={median(counts):g}, "
              f"median lab-seconds={median(lab_seconds):g}; count range={min(counts):g}–{max(counts):g}")
    for technology in ("py-warehouse-research", "railway", "logistic-science-pack",
                       "logistic-system", "bulk-inserter", "electric-engine",
                       "basic-electronics", "py-science-pack-3", "advanced-circuit",
                       "advanced-material-processing-2"):
        if technology in technologies and finite(technologies[technology]):
            u = technologies[technology]["unit"]
            print(f"BALANCE comparator {technology}: {u['count']:g} x {u['time']:g}s; {pack_totals(u)}")

    def ingredients(r):
        return ", ".join(f"{p['amount']:g} {p['name']}" for p in r["ingredients"])

    print("\nBALANCE COMPONENTS — direct costs per actual recipe batch")
    for recipe_name in ("cold-chain-cooling-unit-mk1", "cold-chain-cooling-unit-mk2",
                        "cold-chain-cooling-unit-mk3", "refrigerater",
                        "freezing-py-warehouse-basic"):
        r = recipes[recipe_name]
        print(f"BALANCE recipe {recipe_name}: {ingredients(r)} -> "
              + ", ".join(f"{p['amount']:g} {p['name']}" for p in r["results"]))

    print("\nBALANCE CAPACITY — passive cooling units per tier")
    for ordinary in ("steel-chest", "py-shed-basic", "py-storehouse-basic",
                     "py-warehouse-basic", "py-deposit-basic"):
        slots = data["container"][ordinary]["inventory_size"]
        variant = recipes[f"refrigerated-{ordinary}"]
        units = next(p["amount"] for p in variant["ingredients"]
                     if p["name"] == "cold-chain-cooling-unit-mk1")
        print(f"BALANCE storage {ordinary}: {slots} slots, {units} units, "
              f"{slots / units:g} slots/unit")

    print("\nBALANCE LIFESPANS — nominal stationary storage, no time in warm logistics")
    for item in ("acetaldehyde", "petri-dish-bacteria", "agar", "yotoi-fruit"):
        proto = data["item"][item]
        seconds = proto["spoil_ticks"] / 60
        print(f"BALANCE spoil {item}: natural={seconds:g}s, Mk1={5*seconds:g}s, "
              f"Mk2={10*seconds:g}s, Mk3={20*seconds:g}s")


def check(data):
    technologies, recipes = data["technology"], data["recipe"]
    unlocks, visible_unlocks, producers = defaultdict(set), defaultdict(set), defaultdict(set)
    for tech_name, tech in technologies.items():
        for effect in tech.get("effects", []):
            if effect["type"] == "unlock-recipe":
                unlocks[effect["recipe"]].add(tech_name)
                if tech.get("enabled", True) and not tech.get("hidden", False):
                    visible_unlocks[effect["recipe"]].add(tech_name)
    for recipe_name, recipe in recipes.items():
        if recipe.get("hidden", False):
            continue
        for product in recipe.get("results", []):
            if isinstance(product, dict) and product.get("type", "item") != "item":
                continue
            producers[name(product)].add(recipe_name)

    def ancestors(tech_name):
        seen = set()
        pending = list(technologies[tech_name].get("prerequisites", []))
        while pending:
            prereq = pending.pop()
            if prereq not in seen:
                seen.add(prereq)
                pending.extend(technologies[prereq].get("prerequisites", []))
        return seen

    def science(tech_name):
        return {name(p) for p in technologies[tech_name].get("unit", {}).get("ingredients", [])}

    for tech_name, (tier, recipe_names) in EXPECTED.items():
        tech = technologies[tech_name]
        assert tech.get("hidden") and not tech.get("enabled", True), tech_name
        packs = science(tech_name)
        assert packs == set(SCIENCE[:tier]), (tech_name, packs)
        prereqs = ancestors(tech_name)
        assert tech_name not in prereqs, f"Cycle at {tech_name}"
        for prereq in prereqs:
            assert science(prereq) <= packs, (tech_name, prereq, science(prereq) - packs)
        actual = {effect["recipe"] for effect in tech["effects"]
                  if effect["type"] == "unlock-recipe"}
        assert actual == set(recipe_names), (tech_name, actual)
        for recipe_name in recipe_names:
            recipe = recipes[recipe_name]
            assert not recipe.get("enabled", True), f"{recipe_name} available before research"
            assert unlocks[recipe_name] == {tech_name}, (recipe_name, unlocks[recipe_name])
            for ingredient in recipe["ingredients"]:
                item = name(ingredient)
                assert any(
                    recipes[producer].get("enabled", True) or unlocks[producer] & prereqs
                    for producer in producers[item]
                    if any(name(p) == item for p in recipes[producer]["results"])
                ), f"{recipe_name}: {item} has no producer unlocked by its prerequisites"
            print(f"PASS {recipe_name}: {', '.join(SCIENCE[:tier])}; "
                  f"ingredients: {', '.join(name(i) for i in recipe['ingredients'])}")

    # Legacy refrigerator research IDs remain hidden for P4 migration. Their
    # recipes use the shared thermal material and are gated by the matching
    # ordinary chest recipe plus Thermal Engineering 1.
    legacy_refrigerator_techs = {
        "refrigerater": {"refrigerater"},
        "logistic-refrigerater": {
            "logistic-refrigerater-passive-provider",
            "logistic-refrigerater-requester",
            "logistic-refrigerater-buffer",
        },
    }
    for tech_name, recipe_names in legacy_refrigerator_techs.items():
        technology = technologies[tech_name]
        assert technology.get("hidden") and not technology.get("enabled", True), tech_name
        actual = {effect["recipe"] for effect in technology["effects"]
                  if effect["type"] == "unlock-recipe"}
        assert actual == recipe_names, (tech_name, actual)
        for recipe_name in recipe_names:
            recipe = recipes[recipe_name]
            assert not recipe.get("enabled", True), recipe_name
            assert not visible_unlocks[recipe_name], (recipe_name, visible_unlocks[recipe_name])
            assert recipe.get("alternative_unlock_methods") == ["cold-chain-refrigeration-mk1"]

    assert {name(i) for i in recipes["refrigerater"]["ingredients"]} == {
        "steel-chest", "cold-chain-cooling-unit-mk1"}
    wagon = recipes["preservation-wagon"]
    assert not wagon.get("enabled", True)
    assert {name(i): i["amount"] for i in wagon["ingredients"]} == {
        "cargo-wagon": 1, "cold-chain-cooling-unit-mk1": 8}
    assert wagon.get("alternative_unlock_methods") == ["cold-chain-refrigeration-mk1"]
    legacy_wagon_tech = technologies["preservation-wagon"]
    assert legacy_wagon_tech["hidden"] and not legacy_wagon_tech.get("enabled", True)
    assert {effect["recipe"] for effect in legacy_wagon_tech["effects"]
            if effect["type"] == "unlock-recipe"} == {"preservation-wagon"}
    for kind in ("passive-provider", "requester", "buffer"):
        assert {name(i) for i in recipes["logistic-refrigerater-" + kind]["ingredients"]} == {
            kind + "-chest", "cold-chain-cooling-unit-mk1"}
    for prototype_type, target, source in CAPACITIES:
        actual = data[prototype_type][target]["inventory_size"]
        expected = data[prototype_type][source]["inventory_size"]
        assert actual == expected, (target, actual, expected)
        print(f"PASS {target}: {actual} slots, matching {source}")
    print("PASS: legacy refrigerator research remains hidden; fridge recipes use Thermal Engineering materials; "
          "canonical warehouse/wagon gates and 6 inherited capacities.")
    audit_thermal_inputs(recipes, visible_unlocks, producers, ancestors, science)
    audit_thermal_balance(data)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("data", type=Path)
    args = parser.parse_args()
    check(json.loads(args.data.read_text(encoding="utf-8")))
