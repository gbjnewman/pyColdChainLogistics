#!/usr/bin/env bash
# Run both revisions on the same runner and same Factorio installation.
set -euo pipefail
dir="$(realpath "$1")"
root="$(git rev-parse --show-toplevel)"
previous=a68e9c1f4c05dade9f70f8312c2198096bb6c5ad
git fetch --no-tags --depth=1 origin "$previous"
scratch="$(mktemp -d "$dir/benchmark-source.XXXXXX")"
cp "$dir/mods/mod-list.json" "$scratch/mod-list.json"
if [[ -f "$dir/mods/mod-settings.dat" ]]; then
    cp "$dir/mods/mod-settings.dat" "$scratch/mod-settings.dat"
fi
cleanup() {
    ln -sfn "$root" "$dir/mods/pyColdChainLogistics"
    cp "$scratch/mod-list.json" "$dir/mods/mod-list.json"
    rm -f "$dir/mods/mod-settings.dat"
    if [[ -f "$scratch/mod-settings.dat" ]]; then
        cp "$scratch/mod-settings.dat" "$dir/mods/mod-settings.dat"
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$scratch/old" "$scratch/new"
git archive "$previous" | tar -x -C "$scratch/old"
git archive HEAD | tar -x -C "$scratch/new"
python - "$dir/mods/mod-list.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text())
mods = {mod["name"]: mod for mod in data["mods"]}
# Factorio enables newly discovered mods absent from the list. Disable both
# test mods explicitly, even if an earlier fixture left a directory behind.
for name in ("factorio-test", "py-cold-chain-release-upgrade-test"):
    mods[name] = {"name": name, "enabled": False}
p.write_text(json.dumps({"mods": list(mods.values())}))
PY
rm -f "$dir/mods/mod-settings.dat"
for revision in old new; do
    source="$scratch/$revision"
    cp "$root/test-configs/scenarios/thermal-benchmark.lua" "$source/tests/thermal-benchmark.lua"
    printf '\nif script.test_arg and script.test_arg:match("^benchmark-") then require("tests.thermal-benchmark") end\n' >> "$source/control.lua"
    if [[ "$revision" == new ]]; then
        cp "$root/test-configs/scenarios/thermal-sampling-benchmark.lua" "$source/tests/thermal-sampling-benchmark.lua"
        printf '\n%s\n' 'if script.test_arg and script.test_arg:match("^thermal%-sampling%-") then require("tests.thermal-sampling-benchmark") end' >> "$source/control.lua"
    fi
    ln -sfn "$source" "$dir/mods/pyColdChainLogistics"
    factorio --create "$dir/benchmark-$revision.zip" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-$revision-create.log"
    cases=(legacy-small legacy-large)
    if [[ "$revision" == new ]]; then cases+=(freezer-small freezer-large mk1 mk2 mk3); fi
    for case in "${cases[@]}"; do
        rm -f "$dir/script-output/benchmark-$case.txt"
        factorio --test-save "$dir/benchmark-$revision.zip" --test-arg "benchmark-$case" --test-ticks 1800 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-$revision-$case.log"
        grep -F "BENCH $case |" "$dir/benchmark-$revision-$case.log"
        cp "$dir/script-output/benchmark-$case.txt" "$dir/benchmark-$revision-$case.txt"
        cat "$dir/benchmark-$revision-$case.txt"
    done
done
python - "$dir" <<'PY'
import re, sys
from pathlib import Path
directory = Path(sys.argv[1])
def read(revision, name):
    return {key: float(value) for key, value in re.findall(
        r"(\w+)=([\d.]+)", (directory / f"benchmark-{revision}-{name}.txt").read_text())}
for name in ("legacy-small", "legacy-large"):
    old, new = read("old", name), read("new", name)
    for key in ("fridges", "warehouses", "slots", "queue", "cold_states"):
        assert old[key] == new[key], (name, key, old, new)
    assert new["work_per_tick"] <= old["work_per_tick"] * 1.02, (name, old, new)
    assert new["max_gap"] <= old["max_gap"] + 20, (name, old, new)
for size in ("small", "large"):
    old, freezer = read("new", f"legacy-{size}"), read("new", f"freezer-{size}")
    for key in ("fridges", "warehouses", "slots", "queue"):
        assert old[key] == freezer[key], (size, key, old, freezer)
    assert freezer["cold_states"] == freezer["warehouses"], (size, freezer)
    assert freezer["work_per_tick"] <= old["work_per_tick"] * 1.02, (size, old, freezer)
    assert freezer["max_gap"] <= old["max_gap"] + 20, (size, old, freezer)
tiers = [read("new", f"mk{i}") for i in (1, 2, 3)]
for other in tiers[1:]:
    for key in ("fridges", "warehouses", "slots", "queue", "cold_states"):
        assert other[key] == tiers[0][key], (key, tiers)
print("BENCH COMPARISON PASS")
PY

for freezers in 1000 200 40; do
    for speed in 1 2 4 8; do
        rm -f "$dir/script-output/benchmark-thermal-sampling-$freezers-${speed}x.txt"
    done
done
for freezers in 1000 200 40; do
    factorio --test-save "$dir/benchmark-new.zip" --test-arg "thermal-sampling-$freezers" --test-ticks 6000 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-thermal-sampling-$freezers.log"
    grep -F "THERMAL-SAMPLE freezers=$freezers speed=8x ticks=1200" "$dir/benchmark-thermal-sampling-$freezers.log"
done
: > "$dir/benchmark-thermal-sampling.txt"
for freezers in 1000 200 40; do
    for speed in 1 2 4 8; do
        report="$dir/script-output/benchmark-thermal-sampling-$freezers-${speed}x.txt"
        test -s "$report"
        cat "$report" >> "$dir/benchmark-thermal-sampling.txt"
    done
done
cat "$dir/benchmark-thermal-sampling.txt"

python - "$dir/benchmark-thermal-sampling.txt" <<'PY'
import re, sys
from pathlib import Path

report = Path(sys.argv[1]).read_text()
pattern = re.compile(
    r"THERMAL-SAMPLE freezers=(\d+) speed=(\d+)x ticks=(\d+)\n"
    r"Power pass total \((\d+ ticks)\): Duration: ([\d.]+)ms"
)
records = {}
for freezers, speed, ticks, profiled_ticks, duration in pattern.findall(report):
    key = (int(freezers), int(speed))
    assert key not in records, f"Duplicate benchmark result: {key}"
    assert int(profiled_ticks.split()[0]) == int(ticks), key
    records[key] = (int(ticks), float(duration))

expected = {(count, speed) for count in (40, 200, 1000) for speed in (1, 2, 4, 8)}
assert set(records) == expected, (
    f"Missing or unexpected thermal benchmark cases: missing={expected - set(records)}, "
    f"unexpected={set(records) - expected}"
)

print("Freezers  Speed  Total ms  ms/tick  Est. CPU ms/s  Est. one-core share")
for count in (40, 200, 1000):
    for speed in (1, 2, 4, 8):
        ticks, total_ms = records[(count, speed)]
        assert ticks == 1200 and total_ms > 0, (count, speed, ticks, total_ms)
        per_tick = total_ms / ticks
        per_second = per_tick * 60 * speed
        core_share = per_second / 10
        print(f"{count:8d}  {speed:5d}x  {total_ms:8.3f}  {per_tick:7.5f}  "
              f"{per_second:14.3f}  {core_share:18.2f}%")
print("THERMAL SAMPLING BENCHMARK PASS")
PY
