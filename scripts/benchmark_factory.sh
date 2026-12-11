#!/usr/bin/env bash
# Native whole-world timing; use the same populated save for both arms.
# Only the disposable control tree disables the preservation tick handler.
set -euo pipefail
dir="$(realpath "$1")"
root="$(git rev-parse --show-toplevel)"
mod="$dir/mods/pyColdChainLogistics"
original="$(readlink "$mod")"
scratch="$(mktemp -d "$dir/factory-source.XXXXXX")"
server_pid=""
cp "$dir/mods/mod-list.json" "$scratch/mod-list.json"
if [[ -f "$dir/mods/mod-settings.dat" ]]; then
    cp "$dir/mods/mod-settings.dat" "$scratch/mod-settings.dat"
fi
cleanup() {
    if [[ -n "$server_pid" ]]; then
        kill -TERM "$server_pid" 2>/dev/null || true
        wait "$server_pid" || true
    fi
    ln -sfn "$original" "$mod"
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
mkdir -p "$scratch/candidate" "$dir/saves"
git archive HEAD | tar -x -C "$scratch/candidate"
cp -a "$scratch/candidate" "$scratch/control"
cp -a "$scratch/candidate" "$scratch/seed"
cp "$root/test-configs/scenarios/native-factory-benchmark.lua" "$scratch/seed/tests/native-factory-benchmark.lua"
printf '\n%s\n' 'require("tests.native-factory-benchmark")' >> "$scratch/seed/control.lua"
python - "$scratch/control/control.lua" "$dir/mods/mod-list.json" "$scratch/server.json" <<'PY'
import json, sys
from pathlib import Path

control, mod_list, server = map(Path, sys.argv[1:])
source = control.read_text()
registration = "script.on_event(defines.events.on_tick, OnTick)"
assert source.count(registration) == 1, "Control must disable exactly one runtime registration"
control.write_text(source.replace(registration, "-- Native benchmark control: preservation tick disabled"))
data = json.loads(mod_list.read_text())
mods = {entry["name"]: entry for entry in data["mods"]}
for name in ("factorio-test", "py-cold-chain-release-upgrade-test", "py-cold-chain-decay-test"):
    mods[name] = {"name": name, "enabled": False}
mod_list.write_text(json.dumps({"mods": list(mods.values())}))
data = json.loads((Path.home() / "factorio/data/server-settings.example.json").read_text())
data.update(name="Native factory benchmark", visibility={"public": False, "lan": False},
            require_user_verification=False, auto_pause=False, autosave_interval=0)
server.write_text(json.dumps(data))
PY
rm -f "$dir/mods/mod-settings.dat" "$dir/saves/native-factory-ready.zip"
ln -sfn "$scratch/seed" "$mod"
factorio --create "$scratch/initial.zip" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-factory-create.log"
factorio --start-server "$scratch/initial.zip" --server-settings "$scratch/server.json" \
    --bind 127.0.0.1 --port 34197 --mod-directory "$dir/mods" -c "$dir/config.ini" > "$dir/benchmark-factory-seed.log" 2>&1 &
server_pid=$!
save="$dir/saves/native-factory-ready.zip"
complete=false
for _ in $(seq 1 120); do
    if grep -q "Error while running event" "$dir/benchmark-factory-seed.log"; then break; fi
    if [[ -f "$save" ]] && unzip -tq "$save" >/dev/null 2>&1 && grep -Fq "FACTORY-SEED PASS" "$dir/benchmark-factory-seed.log"; then
        complete=true
        break
    fi
    if ! kill -0 "$server_pid" 2>/dev/null; then break; fi
    sleep 1
done
kill -TERM "$server_pid" 2>/dev/null || true
wait "$server_pid" || true
server_pid=""
if [[ "$complete" != true ]] || grep -q "Error while running event" "$dir/benchmark-factory-seed.log"; then
    tail -100 "$dir/benchmark-factory-seed.log"
    exit 1
fi
grep -F "FACTORY-SEED PASS" "$dir/benchmark-factory-seed.log"
sha256sum "$save"
# Each run starts from the same warmed save. Alternate arm order to reduce
# order effects. The candidate is an unmodified archive of the tested commit.
for pair in 1 2 3; do
    arms=(control candidate)
    if (( pair % 2 == 0 )); then arms=(candidate control); fi
    for arm in "${arms[@]}"; do
        ln -sfn "$scratch/$arm" "$mod"
        /usr/bin/time -f 'peak_rss_kib=%M' -o "$dir/benchmark-factory-$pair-$arm-memory.txt" \
            factorio --benchmark "$save" --benchmark-ticks 2400 --benchmark-runs 1 \
            --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/benchmark-factory-$pair-$arm.log"
    done
done
python - "$dir" <<'PY' | tee "$dir/benchmark-factory-report.txt"
import re, statistics, sys
from pathlib import Path

directory = Path(sys.argv[1])
results = {"control": [], "candidate": []}
print("Pair  Arm        Mean ms/tick   Native UPS   Peak RSS MiB")
for pair in (1, 2, 3):
    for arm in results:
        log = (directory / f"benchmark-factory-{pair}-{arm}.log").read_text()
        matches = re.findall(r"Performed (\d+) updates in ([\d.]+) ms", log)
        assert len(matches) == 1, (pair, arm, matches)
        ticks, ms = matches[0]
        assert int(ticks) == 2400 and float(ms) > 0
        value = float(ms) / int(ticks)
        results[arm].append(value)
        memory = (directory / f"benchmark-factory-{pair}-{arm}-memory.txt").read_text().strip()
        match = re.fullmatch(r"peak_rss_kib=(\d+)", memory)
        assert match and int(match[1]) > 0
        print(f"{pair:4d}  {arm:9s}  {value:12.6f}  {1000/value:11.1f}  {int(match[1])/1024:12.1f}")
control, candidate = (statistics.median(results[arm]) for arm in ("control", "candidate"))
paired_delta = statistics.median(c - b for b, c in zip(results["control"], results["candidate"]))
print(f"Median control={control:.6f} ms/tick; candidate={candidate:.6f} ms/tick")
print(f"Median paired incremental preservation cost={paired_delta:.6f} ms/tick")
print("NATIVE FACTORY BENCHMARK PASS")
PY
