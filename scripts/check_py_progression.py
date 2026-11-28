"""Report the effective Py technology tree and recipe ingredient unlocks."""

import argparse
import json
from collections import defaultdict
from pathlib import Path

TECHNOLOGIES = [
    "refrigerater", "logistic-refrigerater", "preservation-wagon",
    "preservation-fast-inserter", "preservation-warehouse-tech",
    "electric-engine", "engine", "processing-unit", "plastics", "railway",
    "logistics", "logistic-system", "fast-inserter", "bulk-inserter",
    "steel-processing", "electronics", "py-science-pack-1",
    "py-science-pack-2", "py-science-pack-3",
]
PRODUCTS = {
    "refrigerater", "logistic-refrigerater-passive-provider",
    "logistic-refrigerater-requester", "logistic-refrigerater-buffer",
    "preservation-fast-inserter", "preservation-long-inserter",
    "preservation-bulk-inserter", "preservation-wagon", "preservation-warehouse",
    "steel-chest", "engine-unit", "electric-engine-unit", "electronic-circuit",
    "advanced-circuit", "processing-unit", "uranium-fuel-cell", "plastic-bar",
    "rubber", "small-parts-01", "mechanical-parts-01", "iron-plate",
    "steel-plate", "copper-plate", "glass", "pipe", "battery", "battery-mk01",
    "concrete", "nichrome", "py-warehouse-basic", "cargo-wagon",
    "fast-inserter", "long-handed-inserter", "bulk-inserter",
    "passive-provider-chest", "requester-chest", "buffer-chest",
}


def name(entry):
    return entry.get("name") if isinstance(entry, dict) else entry[0]


def packs(tech):
    return ",".join(sorted(name(entry) for entry in tech.get("unit", {}).get("ingredients", [])))


def report(data):
    technologies, recipes = data["technology"], data["recipe"]
    unlocks = defaultdict(list)
    for tech_name, tech in technologies.items():
        if tech.get("enabled", True) and not tech.get("hidden", False):
            for effect in tech.get("effects", []):
                if effect["type"] == "unlock-recipe":
                    unlocks[effect["recipe"]].append(f"{tech_name}({packs(tech)})")

    for tech_name in TECHNOLOGIES:
        if tech_name in technologies:
            tech = technologies[tech_name]
            print(f"TECH {tech_name} packs={packs(tech)} "
                  f"prerequisites={','.join(sorted(tech.get('prerequisites', [])))}")

    for recipe_name, recipe in sorted(recipes.items()):
        if recipe.get("hidden", False):
            continue
        for product in recipe.get("results", []):
            if name(product) in PRODUCTS and (not isinstance(product, dict) or product.get("type", "item") == "item"):
                print(f"RECIPE {name(product)} via {recipe_name} "
                      f"enabled={recipe.get('enabled', True)} "
                      f"unlock={';'.join(sorted(unlocks[recipe_name]))} "
                      f"ingredients={','.join(name(i) for i in recipe.get('ingredients', []))}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("data", type=Path)
    args = parser.parse_args()
    report(json.loads(args.data.read_text(encoding="utf-8")))
