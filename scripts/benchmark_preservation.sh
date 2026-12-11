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
    if [[ "$revision" == new ]]; then
        cases+=(freezer-small freezer-large mk1 mk2 mk3)
        for speed in 1 2 4 8; do
            cases+=("uniform-${speed}x" "mixed-${speed}x")
        done
    fi
    for case in "${cases[@]}"; do
        rm -f "$dir/script-output/benchmark-$case.txt"
        if [[ "$case" == uniform-* || "$case" == mixed-* ]]; then
            # Peak resident set includes engine startup, loaded data, and the
            # complete fixture process; it is not mod-only Lua heap memory.
            /usr/bin/time -f 'peak_rss_kib=%M' -o "$dir/benchmark-$revision-$case-memory.txt" \
                factorio --test-save "$dir/benchmark-$revision.zip" --test-arg "benchmark-$case" --test-ticks 3500 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-$revision-$case.log"
        else
            factorio --test-save "$dir/benchmark-$revision.zip" --test-arg "benchmark-$case" --test-ticks 1800 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-$revision-$case.log"
        fi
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
print("Mixed-tier comparison (same size and speed, full visits; times are measurements, not gates)")
print("Layout/speed   Slots  Queue  Work/tick  Peak work  Max gap  Late  Heap peak  Peak RSS MiB  Scheduler ms/tick  Thermal ms/tick  Probe ms/tick  Instrumented UPS")
def timings(name):
    report = (directory / f"benchmark-new-{name}.txt").read_text()
    values = dict(re.findall(r"(Scheduler total|Power pass total|Probe pass total|Instrumented elapsed) \(2400 ticks\): Duration: ([\d.]+)ms", report))
    assert set(values) == {"Scheduler total", "Power pass total", "Probe pass total", "Instrumented elapsed"}, (name, report)
    elapsed_ms = float(values["Instrumented elapsed"])
    assert elapsed_ms > 0, (name, report)
    return [float(values[k]) / 2400 for k in ("Scheduler total", "Power pass total", "Probe pass total")], 2400000 / elapsed_ms

for speed in (1, 2, 4, 8):
    names = [f"{layout}-{speed}x" for layout in ("uniform", "mixed")]
    uniform, mixed = (read("new", name) for name in names)
    for key in ("fridges", "warehouses", "slots", "queue", "cold_states", "probes"):
        assert uniform[key] == mixed[key], (speed, key, uniform, mixed)
    for name, row in zip(names, (uniform, mixed)):
        assert row["fridges"] == 200 and row["warehouses"] == row["cold_states"] == 40
        assert row["speed"] == speed and row["ticks"] == 2400
        assert row["visits"] >= row["queue"] and row["work_per_tick"] > 0
        memory = (directory / f"benchmark-new-{name}-memory.txt").read_text().strip()
        match = re.fullmatch(r"peak_rss_kib=(\d+)", memory)
        assert match and int(match[1]) > 0, (name, memory)
        (schedule, thermal, probe), ups = timings(name)
        print(f"{name:12s} {int(row['slots']):5d} {int(row['queue']):6d}"
              f" {row['work_per_tick']:10.3f} {row['max_work']:10.0f} {row['max_gap']:8.0f}"
              f" {row['max_lateness']:5.0f} {row['heap_peak']:10.0f} {int(match[1])/1024:13.1f}"
              f" {schedule:18.5f} {thermal:16.5f} {probe:14.5f} {ups:16.1f}")
print("MIXED TIER BENCHMARK PASS")
PY

# Compare the pre-optimisation freezer pass and HEAD on this same runner.
# Do not compare against the historical 1.1.0 inventory benchmark: it has no
# equivalent thermal-state implementation.
thermal_previous=9966bfba466944571e2804b2f6bc2cbeefe52ad9
git fetch --no-tags --depth=1 origin "$thermal_previous"
mkdir -p "$scratch/thermal-baseline"
git archive "$thermal_previous" | tar -x -C "$scratch/thermal-baseline"
source="$scratch/thermal-baseline"
cp "$root/test-configs/scenarios/thermal-sampling-benchmark.lua" "$source/tests/thermal-sampling-benchmark.lua"
printf '\n%s\n' 'if script.test_arg and script.test_arg:match("^thermal%-sampling%-") then require("tests.thermal-sampling-benchmark") end' >> "$source/control.lua"
ln -sfn "$source" "$dir/mods/pyColdChainLogistics"
factorio --create "$dir/benchmark-thermal-baseline.zip" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-thermal-baseline-create.log"

run_thermal_sampling() {
    local save="$1" report_name="$2" freezers speed report
    : > "$dir/$report_name.txt"
    for freezers in 1000 200 40; do
        for speed in 1 2 4 8; do
            rm -f "$dir/script-output/benchmark-thermal-sampling-$freezers-${speed}x.txt"
        done
        factorio --test-save "$dir/$save.zip" --test-arg "thermal-sampling-$freezers" --test-ticks 6000 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/$report_name-$freezers.log"
        grep -F "THERMAL-SAMPLE freezers=$freezers speed=8x ticks=1200" "$dir/$report_name-$freezers.log"
        for speed in 1 2 4 8; do
            report="$dir/script-output/benchmark-thermal-sampling-$freezers-${speed}x.txt"
            test -s "$report"
            cat "$report" >> "$dir/$report_name.txt"
        done
    done
    cat "$dir/$report_name.txt"
}

run_thermal_sampling benchmark-thermal-baseline benchmark-thermal-baseline
ln -sfn "$scratch/new" "$dir/mods/pyColdChainLogistics"
run_thermal_sampling benchmark-new benchmark-thermal-sampling

python - "$dir/benchmark-thermal-baseline.txt" "$dir/benchmark-thermal-sampling.txt" <<'PY'
import re, sys
from pathlib import Path

pattern = re.compile(
    r"THERMAL-SAMPLE freezers=(\d+) speed=(\d+)x ticks=(\d+)\n"
    r"Power pass total \((\d+ ticks)\): Duration: ([\d.]+)ms"
)
expected = {(count, speed) for count in (40, 200, 1000) for speed in (1, 2, 4, 8)}

def read(path):
    records = {}
    for freezers, speed, ticks, profiled_ticks, duration in pattern.findall(Path(path).read_text()):
        key = (int(freezers), int(speed))
        assert key not in records, f"Duplicate benchmark result: {key}"
        assert int(profiled_ticks.split()[0]) == int(ticks) == 1200, key
        assert float(duration) > 0, key
        records[key] = float(duration) / int(ticks)
    assert set(records) == expected, (
        f"Missing or unexpected cases in {path}: missing={expected - set(records)}, "
        f"unexpected={set(records) - expected}"
    )
    return records

baseline, current = (read(path) for path in sys.argv[1:])
print("Freezers  Speed  Baseline ms/tick  Current ms/tick  Reduction  Est. current one-core share")
for count, speed in sorted(expected):
    old, new = baseline[count, speed], current[count, speed]
    reduction = 100 * (old - new) / old
    core_share = new * 60 * speed / 10
    print(f"{count:8d}  {speed:5d}x  {old:16.5f}  {new:15.5f}  {reduction:8.2f}%  {core_share:25.2f}%")
print("THERMAL SAMPLING BENCHMARK PASS")
PY
