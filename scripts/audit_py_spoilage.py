"""Inventory every final spoilable item in a pinned Py configuration.

Read-only: do not change prototypes or infer gameplay policy from names.
Scan all prototype types, including ItemPrototype subclasses.
"""
import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path


def item_names(entries):
    for entry in entries or []:
        if isinstance(entry, dict):
            if entry.get("type", "item") == "item":
                yield entry["name"]
        elif isinstance(entry, list):
            yield entry[0]


def audit(data):
    consumers = defaultdict(set)
    producers = defaultdict(set)
    for name, recipe in data.get("recipe", {}).items():
        for item in item_names(recipe.get("ingredients")):
            consumers[item].add(name)
        for item in item_names(recipe.get("results")):
            producers[item].add(name)
    rows = []
    for kind, prototypes in sorted(data.items()):
        if not isinstance(prototypes, dict):
            continue
        for name, proto in sorted(prototypes.items()):
            if not isinstance(proto, dict):
                continue
            ticks = proto.get("spoil_ticks", 0)
            if not isinstance(ticks, (int, float)) or ticks <= 0:
                continue
            subgroup = proto.get("subgroup", "")
            group = data.get("item-subgroup", {}).get(subgroup, {}).get("group", "")
            row = {
                "name": name,
                "type": kind,
                "subgroup": subgroup,
                "group": group,
                "ticks": ticks,
                "result": proto.get("spoil_result"),
                "trigger": proto.get("spoil_to_trigger_result"),
                "quality_affects_spoil_ticks": proto.get("quality_affects_spoil_ticks", True),
                "quality_change": proto.get("spoil_quality_change", 0),
                "quality_min": proto.get("spoil_quality_min"),
                "quality_max": proto.get("spoil_quality_max"),
                "hidden": proto.get("hidden", False),
                "eligible": subgroup != "py-nuclear" and name not in {
                    "redhot-coke", "time-crystal", "charged-auog", "charged-dingrit",
                },
                "producer_recipes": sorted(producers[name]),
                "consumer_recipes": sorted(consumers[name]),
            }
            rows.append(row)
    rows.sort(key=lambda row: (row["name"], row["type"]))
    assert rows, "No spoilable prototypes found; check the decay fixture"
    assert len({row["name"] for row in rows}) == len(rows), "Duplicate item names"
    for name in ("acetaldehyde", "redhot-coke", "time-crystal", "pu-239"):
        assert any(row["name"] == name for row in rows), f"Missing expected decay item: {name}"
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("data", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--profile", required=True, choices=("full-py", "pyhardmode"))
    args = parser.parse_args()
    rows = audit(json.loads(args.data.read_text(encoding="utf-8")))
    counts = Counter(row["subgroup"] for row in rows)
    eligible = [row for row in rows if row["eligible"]]
    result = {
        "profile": args.profile,
        "count": len(rows),
        "eligible": len(eligible),
        "excluded": len(rows) - len(eligible),
        "shortest_eligible_ticks": min(row["ticks"] for row in eligible),
        "subgroups": dict(sorted(counts.items())),
        "items": rows,
    }
    args.output.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("PY-SPOIL SUMMARY " + json.dumps({k: v for k, v in result.items() if k != "items"}, sort_keys=True))
    for row in rows:
        compact = {k: v for k, v in row.items() if k not in ("producer_recipes", "consumer_recipes")}
        print("PY-SPOIL ITEM " + json.dumps(compact, sort_keys=True, separators=(",", ":")))
    print(f"PY-SPOIL COMPLETE {args.profile}: {len(rows)} items")


if __name__ == "__main__":
    main()
