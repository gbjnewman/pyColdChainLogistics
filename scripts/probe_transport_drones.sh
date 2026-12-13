#!/usr/bin/env bash
# Native depot seam, lifecycle, all-quality preservation and burst probe.
set -euo pipefail
root="$(git rev-parse --show-toplevel)"
cd "$root"
dir="$root/factorio-test-transport-drones-data-dir"
factorio-test mods install --frozen-lockfile --config test-configs/transport-drones/factorio-test.json
mkdir -p "$dir/mods"
ln -sfn "$root" "$dir/mods/pyColdChainLogistics"
ln -sfn "$root/test-fixtures/transport-drones-seam" "$dir/mods/py-cold-chain-drone-seam-test"
rm -f "$dir/mods/mod-settings.dat" "$dir/absent.zip" "$dir/supported.zip"
python - "$dir" <<'PY'
import hashlib
import json
import sys
import zipfile
from pathlib import Path

directory = Path(sys.argv[1])
name = "Transport_Drones_Continued_Fixed"
version = "2.1.14"
archive = directory / "mods" / f"{name}_{version}.zip"
digest = hashlib.sha256(archive.read_bytes()).hexdigest()
assert digest == "6b5dd5771e6228b4c793d2d70b80a86b753443623490dc949e9d09255c9a4ebd", digest
with zipfile.ZipFile(archive) as z:
    prefix = f"{name}_{version}/"
    info = json.loads(z.read(prefix + "info.json"))
    assert info["name"] == name and info["version"] == version
    for path in ("shared.lua", "script/depot_lifecycle/family_registry.lua",
                 "script/depot_families/supply_depot.lua",
                 "script/depot_families/request_depot.lua"):
        assert prefix + path in z.namelist(), path

    # Record the native companion creation and player blueprint seams for
    # the remaining lifecycle audit, without changing the pinned archive.
    for path in ("script/depot_families/supply_depot.lua",
                 "script/depot_families/request_depot.lua"):
        lines = z.read(prefix + path).decode("utf-8-sig").splitlines()
        for number, line in enumerate(lines, 1):
            if "create_entity" in line or "blueprint" in line or "read_tags" in line:
                lo, hi = max(0, number - 5), min(len(lines), number + 12)
                for i in range(lo, hi):
                    print(f"TD-LIFECYCLE-SOURCE {path}:{i+1}: {lines[i]}")
    # Locate the authoritative serialization/restoration of request-section
    # values, including whether max bounds are part of the upstream contract.
    for path in sorted(z.namelist()):
        if not path.startswith(prefix + "script/") or not path.endswith(".lua"):
            continue
        lines = z.read(path).decode("utf-8-sig", errors="replace").splitlines()
        for number, line in enumerate(lines):
            if any(token in line for token in ("save_to_blueprint_tags", "read_tags", "request_sections")):
                for i in range(max(0, number-8), min(len(lines), number+25)):
                    print(f"TD-BLUEPRINT-SERIALIZATION {path[len(prefix):]}:{i+1}: {lines[i]}")
    # Inspect the actual companion constructors and blueprint event handlers
    # before deciding whether a realistic failed creation can be induced.
    for path in sorted(z.namelist()):
        if not path.startswith(prefix + "script/") or not path.endswith(".lua"):
            continue
        lines = z.read(path).decode("utf-8-sig", errors="replace").splitlines()
        if not any("on_player_setup_blueprint" in line or "function" in line and "pair_for(" in line
                   for line in lines) and not any(word in path for word in ("depot_front", "companion", "family_registry")):
            continue
        for number, line in enumerate(lines, 1):
            if any(word in line for word in ("create_entity", "on_player_setup_blueprint",
                                             "save_to_blueprint_tags", "pair_for(", "can_place_entity")):
                for i in range(max(0, number-6), min(len(lines), number+18)):
                    print(f"TD-CONSTRUCTOR-SOURCE {path[len(prefix):]}:{i+1}: {lines[i]}")
    # Capture the exact upstream event registrations that consume blueprint
    # tags and revived depot ghosts. This is diagnostic only; the archive is
    # never modified.
    event_names = ("on_built_entity", "on_robot_built_entity",
                   "script_raised_revive", "script_raised_built",
                   "on_player_setup_blueprint", "on_blueprint_settings_pasted")
    event_paths = [prefix + "control.lua"] + [
        path for path in sorted(z.namelist())
        if path.startswith(prefix + "script/") and path.endswith(".lua")
    ]
    for path in event_paths:
        if path not in z.namelist():
            continue
        lines = z.read(path).decode("utf-8-sig", errors="replace").splitlines()
        for number, line in enumerate(lines):
            if any(event in line for event in event_names):
                for i in range(max(0, number-5), min(len(lines), number+12)):
                    print(f"TD-LIFECYCLE-EVENT-SOURCE {path[len(prefix):]}:{i+1}: {lines[i]}")
    # Record only the relevant source locations; the archive is never altered.
    import re
    for path in sorted(z.namelist()):
        if not path.startswith(prefix + "script/") or not path.endswith(".lua"):
            continue
        lines = z.read(path).decode("utf-8-sig", errors="replace").splitlines()
        for number, line in enumerate(lines, 1):
            if re.search(r"held_spoil_percent|function.*(?:process_pickup|hand_cargo_to|give_item|take_item)[(]", line):
                print(f"TD-TRANSIT-SOURCE {path[len(prefix):]}:{number}: {line.strip()}")
print(f"TD-SEAM archive PASS: {name} {version} {digest}; dependencies={info['dependencies']}")
(directory / "config.ini").write_text(
    f"[path]\nread-data={Path.home() / 'factorio/data'}\nwrite-data={directory}\n"
)
mods = [{"name": n, "enabled": True} for n in
        ("base", "quality", "recycler", "pyColdChainLogistics", "py-cold-chain-drone-seam-test")]
mods += [{"name": n, "enabled": False} for n in
         (name, "space-age", "elevated-rails", "factorio-test")]
(directory / "mods" / "mod-list.json").write_text(json.dumps({"mods": mods}))
PY

factorio --create "$dir/absent.zip" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-absent.log"
grep -Fq "TD-SEAM init PASS: inactive" "$dir/drone-absent.log"
if grep -Fq "TD-SEAM adapter PASS:" "$dir/drone-absent.log"; then
    echo "Adapter unexpectedly loaded without Transport Drones" >&2
    exit 1
fi

python - "$dir/mods/mod-list.json" <<'PY'
import json
import sys
from pathlib import Path
path = Path(sys.argv[1])
data = json.loads(path.read_text())
for mod in data["mods"]:
    if mod["name"] == "Transport_Drones_Continued_Fixed":
        mod.update(enabled=True, version="2.1.14")
path.write_text(json.dumps(data))
PY
rm -f "$dir/mods/mod-settings.dat"
factorio --create "$dir/supported.zip" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-create.log"
for marker in "prototype PASS: pycc-seam-supply-machine" "prototype PASS: pycc-seam-request" \
              "adapter PASS: supply_depot" "adapter PASS: request_depot" "init PASS: supported" "construction, road attachment, update and chest-first revival PASS"; do
    grep -Fq "TD-SEAM $marker" "$dir/drone-create.log"
done

factorio --benchmark "$dir/supported.zip" --benchmark-ticks 2 --benchmark-runs 1 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-reload.log"
for marker in "adapter PASS: supply_depot" "adapter PASS: request_depot" "reload: supported" "populated reload and update PASS" "removal PASS"; do
    grep -Fq "TD-SEAM $marker" "$dir/drone-reload.log"
done

factorio --benchmark "$dir/supported.zip" --benchmark-ticks 14000 --benchmark-runs 1 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-preservation.log"
for marker in "refrigerated depot construction, all active qualities and burst registration PASS" \
              "refrigerated cargo preservation across all active qualities and all tiers PASS" \
              "refrigerated depot removal PASS"; do
    grep -Fq "TD-SEAM $marker" "$dir/drone-preservation.log"
done
echo "TD-SEAM all-quality registration, lifecycle and burst preservation PASS"
grep -Fq "TD-TRANSIT baseline delivery PASS:" "$dir/drone-preservation.log"
grep -Fq "TD-TRANSIT selected mode PASS: native" "$dir/drone-preservation.log"
for case in source-tier-upgrade-after-pickup source-tier-downgrade-after-pickup; do
    grep -Fq "TD-TRANSIT source tier change PASS: $case" "$dir/drone-preservation.log"
done
for case in ordinary-to-mk3 mk1-to-mk3 mk3-to-ordinary; do
    grep -Fq "TD-LIFECYCLE destination PASS: $case" "$dir/drone-preservation.log"
done
grep -Fq "TD-LIFECYCLE mined replacement and preservation PASS" "$dir/drone-preservation.log"
grep -Fq "TD-LIFECYCLE force merge PASS" "$dir/drone-preservation.log"
grep -Fq "TD-LIFECYCLE blueprint and red/green wires PASS" "$dir/drone-preservation.log"
grep -Fq "TD-LIFECYCLE live surface deletion and isolation PASS" "$dir/drone-preservation.log"
grep -Fq "TD-LIFECYCLE robot construction PASS" "$dir/drone-preservation.log"
grep -Fq "TD-LIFECYCLE robot mining PASS" "$dir/drone-preservation.log"
grep -Fq "TD-LIFECYCLE native death PASS" "$dir/drone-preservation.log"
for family in supply request; do
    grep -Fq "TD-LIFECYCLE orientation PASS: $family" "$dir/drone-preservation.log"
    grep -Fq "TD-LIFECYCLE inventory configuration PASS: $family" "$dir/drone-preservation.log"
    grep -Fq "TD-LIFECYCLE populated death PASS: $family" "$dir/drone-preservation.log"
    grep -Fq "TD-LIFECYCLE script blueprint configuration parity PASS: $family" "$dir/drone-preservation.log"
done
grep -Fq "TD-LIFECYCLE fast replacement capability:" "$dir/drone-preservation.log"
for case in circuit-supply-ordinary circuit-supply-mk2 circuit-request-ordinary circuit-request-mk2; do
    grep -Fq "TD-CIRCUIT blocked PASS: $case" "$dir/drone-preservation.log"
    grep -Fq "TD-CIRCUIT resumed delivery PASS: $case" "$dir/drone-preservation.log"
done
grep -Fq "TD-REROUTE PASS: refused-reroute" "$dir/drone-preservation.log"
if grep -Fq "PYCC-TD transit wrappers installed:" "$dir/drone-preservation.log"; then
    echo "Native mode unexpectedly installed transit wrappers" >&2
    exit 1
fi

# Factorio 2.1.25 provides a real player in a headless test scenario.
# Require the scenario completion marker as well as the process exit code.
run_player_scenario() {
    local mode="$1"
    local log="$dir/drone-player-$mode.log"
    local fixture_link="$dir/mods/py-cold-chain-drone-seam-test"
    local original_fixture
    original_fixture="$(readlink -f "$fixture_link")"
    local player_fixture="$dir/player-$mode-fixture"
    mkdir -p "$player_fixture"
    cp -a "$original_fixture/." "$player_fixture/"
    cat >> "$player_fixture/settings-final-fixes.lua" <<'LUA'
local player_scenario = assert(data.raw["bool-setting"]["pycc-seam-player-scenario"])
assert(not player_scenario.default_value)
player_scenario.default_value = true
LUA
    ln -sfn "$player_fixture" "$fixture_link"
    rm -f "$dir/mods/mod-settings.dat"
    timeout 120s factorio --test-scenario py-cold-chain-drone-seam-test/player-depots \
        --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$log"
    ln -sfn "$original_fixture" "$fixture_link"
    rm -f "$dir/mods/mod-settings.dat"
    grep -Fq "TD-SEAM isolated player scenario profile" "$log"
    grep -Fq "TD-PLAYER scenario mode: $mode" "$log"
    grep -Fq "TD-PLAYER upstream companion creation failure branches PASS" "$log"
    grep -Fq "TD-PLAYER blueprint configuration roundtrip PASS" "$log"
    for family in supply request; do
        for tier in 0 2; do
            grep -Fq "TD-PLAYER blueprint engine restoration PASS: $family tier=$tier" "$log"
        done
    done
    grep -Fq "TD-PLAYER real player lifecycle PASS" "$log"
    grep -Fq "TD-PLAYER settings paste and native tag parity PASS" "$log"
    for family in supply request; do
        for tier in 0 2; do
            grep -Fq "TD-PLAYER build and orientation PASS: $family tier=$tier" "$log"
            grep -Fq "TD-PLAYER mining PASS: $family tier=$tier" "$log"
        done
    done
}
run_player_scenario native

# Select the opt-in mode using an isolated copy of the test fixture. The
# production setting default and the repository's fixture stay unchanged.
cold_fixture="$dir/cold-chain-fixture"
mkdir -p "$cold_fixture"
cp -a "$root/test-fixtures/transport-drones-seam/." "$cold_fixture/"
cat > "$cold_fixture/settings-final-fixes.lua" <<'LUA'
local mode = assert(data.raw["string-setting"]["pycc-transport-drones-transit-spoilage"])
assert(mode.default_value == "native" and not mode.hidden)
mode.default_value = "cold-chain"
LUA
ln -sfn "$cold_fixture" "$dir/mods/py-cold-chain-drone-seam-test"
rm -f "$dir/mods/mod-settings.dat" "$dir/cold-chain.zip"
factorio --create "$dir/cold-chain.zip" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-cold-create.log"
factorio --benchmark "$dir/cold-chain.zip" --benchmark-ticks 26000 --benchmark-runs 1 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-cold-transit.log"
grep -Fq "PYCC-TD transit wrappers installed: cold-chain" "$dir/drone-cold-transit.log"
grep -Fq "TD-TRANSIT selected mode PASS: cold-chain" "$dir/drone-cold-transit.log"
for case in source-tier-upgrade-after-pickup source-tier-downgrade-after-pickup; do
    grep -Fq "TD-TRANSIT source tier change PASS: $case" "$dir/drone-cold-transit.log"
done
for case in ordinary-to-mk3 mk1-to-mk3 mk3-to-ordinary; do
    grep -Fq "TD-LIFECYCLE destination PASS: $case" "$dir/drone-cold-transit.log"
done
grep -Fq "TD-LIFECYCLE mined replacement and preservation PASS" "$dir/drone-cold-transit.log"
grep -Fq "TD-LIFECYCLE force merge PASS" "$dir/drone-cold-transit.log"
grep -Fq "TD-LIFECYCLE blueprint and red/green wires PASS" "$dir/drone-cold-transit.log"
grep -Fq "TD-LIFECYCLE live surface deletion and isolation PASS" "$dir/drone-cold-transit.log"
grep -Fq "TD-LIFECYCLE robot construction PASS" "$dir/drone-cold-transit.log"
grep -Fq "TD-LIFECYCLE robot mining PASS" "$dir/drone-cold-transit.log"
grep -Fq "TD-LIFECYCLE native death PASS" "$dir/drone-cold-transit.log"
for family in supply request; do
    grep -Fq "TD-LIFECYCLE orientation PASS: $family" "$dir/drone-cold-transit.log"
    grep -Fq "TD-LIFECYCLE inventory configuration PASS: $family" "$dir/drone-cold-transit.log"
    grep -Fq "TD-LIFECYCLE populated death PASS: $family" "$dir/drone-cold-transit.log"
    grep -Fq "TD-LIFECYCLE script blueprint configuration parity PASS: $family" "$dir/drone-cold-transit.log"
done
grep -Fq "TD-LIFECYCLE fast replacement capability:" "$dir/drone-cold-transit.log"
for case in circuit-supply-ordinary circuit-supply-mk2 circuit-request-ordinary circuit-request-mk2; do
    grep -Fq "TD-CIRCUIT blocked PASS: $case" "$dir/drone-cold-transit.log"
    grep -Fq "TD-CIRCUIT resumed delivery PASS: $case" "$dir/drone-cold-transit.log"
done
for case in refused-reroute partial-reroute reserved-expiry; do
    grep -Fq "TD-REROUTE PASS: $case" "$dir/drone-cold-transit.log"
done
grep -Fq "TD-TRANSIT native expiry contract PASS" "$dir/drone-cold-transit.log"
grep -Fq "TD-TRANSIT parked hold PASS: parked-hold" "$dir/drone-cold-transit.log"
for case in ordinary mk1 mk2 mk3 rare-mk2 expiry spoil-chain consumed; do
    grep -Fq "TD-TRANSIT case PASS: $case" "$dir/drone-cold-transit.log"
done
grep -Fq "TD-SEAM refrigerated cargo preservation across all active qualities and all tiers PASS" "$dir/drone-cold-transit.log"
run_player_scenario cold-chain

# Space Age supplies the native contextual spoil-trigger feature. Use the
# same pinned archive, isolated fixture and cold-chain setting, then restore
# the normal standalone profile before continuing existing checks.
cp "$dir/mods/mod-list.json" "$dir/context-base-mod-list.json"
python - "$dir/mods/mod-list.json" <<'PY'
import json
import sys
from pathlib import Path
path = Path(sys.argv[1])
data = json.loads(path.read_text())
for mod in data["mods"]:
    if mod["name"] in ("space-age", "elevated-rails"):
        mod["enabled"] = True
path.write_text(json.dumps(data))
PY
rm -f "$dir/mods/mod-settings.dat" "$dir/context.zip"
factorio --create "$dir/context.zip" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-context-create.log"
factorio --benchmark "$dir/context.zip" --benchmark-ticks 14000 --benchmark-runs 1 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/drone-context-transit.log"
grep -Fq "TD-CONTEXT engine PASS:" "$dir/drone-context-transit.log"
for case in context-result context-consumed biter-egg; do
    grep -Fq "TD-CONTEXT journey PASS: $case" "$dir/drone-context-transit.log"
done
grep -Fq "TD-TRANSIT selected mode PASS: cold-chain" "$dir/drone-context-transit.log"
mv "$dir/context-base-mod-list.json" "$dir/mods/mod-list.json"
ln -sfn "$root/test-fixtures/transport-drones-seam" "$dir/mods/py-cold-chain-drone-seam-test"
rm -f "$dir/mods/mod-settings.dat"



# Save a real drone while it is carrying a rare-quality refrigerated batch.
# Reload the exact same in-flight server save in the same mode and across both
# mode transitions. The fixture requests the server save only after pickup+200,
# so the snapshot is demonstrably mid-route, not a pre-dispatch depot save.
make_save_fixture() {
    local mode="$1" kind="$2"
    local fixture="$dir/$kind-$mode-fixture"
    mkdir -p "$fixture"
    cp -a "$root/test-fixtures/transport-drones-seam/." "$fixture/"
    cat > "$fixture/settings-final-fixes.lua" <<LUA
local mode = assert(data.raw["string-setting"]["pycc-transport-drones-transit-spoilage"])
mode.default_value = "$mode"
local save_test = assert(data.raw["bool-setting"]["pycc-seam-$kind-save-test"])
save_test.default_value = true
LUA
    printf '%s' "$fixture"
}

create_fixture_save() {
    local origin="$1" kind="$2"
    local fixture save seed log
    fixture="$(make_save_fixture "$origin" "$kind")"
    ln -sfn "$fixture" "$dir/mods/py-cold-chain-drone-seam-test"
    save="$dir/saves/pycc-td-$kind-$origin.zip"
    seed="$dir/$kind-$origin-seed.zip"
    log="$dir/drone-$kind-save-$origin.log"
    rm -f "$dir/mods/mod-settings.dat" "$save" "$seed"
    factorio --create "$seed" --map-gen-seed 12345 --mod-directory "$dir/mods" -c "$dir/config.ini" \
        2>&1 | tee "$dir/drone-$kind-create-$origin.log"
    factorio --start-server "$seed" --server-settings "$dir/server-settings.json" \
        --mod-directory "$dir/mods" -c "$dir/config.ini" >"$log" 2>&1 &
    local server_pid=$!
    local saved=0
    for _ in $(seq 1 120); do
        if test -s "$save" && unzip -tq "$save" >/dev/null 2>&1; then
            saved=1
            break
        fi
        if ! kill -0 "$server_pid" 2>/dev/null; then break; fi
        sleep 0.25
    done
    if [[ "$saved" != 1 ]]; then
        kill -INT "$server_pid" 2>/dev/null || true
        wait "$server_pid" || true
        cat "$log"
        echo "Server did not produce the $kind save for $origin" >&2
        return 1
    fi
    kill -INT "$server_pid"
    wait "$server_pid" || true
    grep -Fq "TD-${kind^^} SAVE REQUESTED: mode=$origin" "$log"
}

verify_inflight_reload() {
    local origin="$1" target="$2"
    local fixture save log
    fixture="$(make_save_fixture "$target" inflight)"
    ln -sfn "$fixture" "$dir/mods/py-cold-chain-drone-seam-test"
    save="$dir/saves/pycc-td-inflight-$origin.zip"
    log="$dir/drone-inflight-reload-$origin-to-$target.log"
    rm -f "$dir/mods/mod-settings.dat"
    factorio --benchmark "$save" --benchmark-ticks 12000 --benchmark-runs 1 \
        --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$log"
    grep -Fq "TD-INFLIGHT RELOAD PASS: $origin -> $target" "$log"
    grep -Fq "TD-INFLIGHT DELIVERY PASS: $origin -> $target" "$log"
    grep -Fq "TD-TRANSIT case PASS: inflight-save" "$log"
    if [[ "$origin" != "$target" ]]; then
        grep -Fq "PYCC-TD transit configuration boundary: mode=$target" "$log"
    fi
}

mkdir -p "$dir/saves"
python - "$HOME/factorio/data/server-settings.example.json" "$dir/server-settings.json" <<'PY'
import json
import sys
from pathlib import Path
source, destination = map(Path, sys.argv[1:])
settings = json.loads(source.read_text())
settings["visibility"] = {"public": False, "lan": False}
settings["require_user_verification"] = False
settings["auto_pause"] = False
settings["autosave_interval"] = 0
destination.write_text(json.dumps(settings))
PY
create_fixture_save cold-chain inflight
verify_inflight_reload cold-chain cold-chain
verify_inflight_reload cold-chain native
create_fixture_save native inflight
verify_inflight_reload native cold-chain
echo "TD-INFLIGHT save/load and startup-mode transition matrix PASS"

# Reload the same settled, populated 55-depot save with unchanged startup
# settings (persisted scheduler state) and with a mode change (configuration
# scan and rebuilt scheduler registrations). Both must preserve cargo.
verify_depot_reload() {
    local target="$1"
    local fixture log
    fixture="$(make_save_fixture "$target" depot)"
    ln -sfn "$fixture" "$dir/mods/py-cold-chain-drone-seam-test"
    log="$dir/drone-depot-reload-native-to-$target.log"
    rm -f "$dir/mods/mod-settings.dat"
    factorio --benchmark "$dir/saves/pycc-td-depot-native.zip" --benchmark-ticks 8000 --benchmark-runs 1 \
        --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$log"
    grep -Fq "TD-DEPOT RELOAD PASS: mode=$target depots=55" "$log"
    grep -Fq "TD-DEPOT PRESERVATION PASS: mode=$target" "$log"
    grep -Fq "TD-SEAM refrigerated depot removal PASS" "$log"
    if [[ "$target" != native ]]; then
        grep -Fq "PYCC-TD transit configuration boundary: mode=$target" "$log"
    fi
}
create_fixture_save native depot
verify_depot_reload native
verify_depot_reload cold-chain
ln -sfn "$root/test-fixtures/transport-drones-seam" "$dir/mods/py-cold-chain-drone-seam-test"
rm -f "$dir/mods/mod-settings.dat"
echo "TD-DEPOT populated save/load and configuration rediscovery matrix PASS"

# Real published prior version, not a fabricated version of the research ZIP.
# Use a separate installation so the positive test and its populated save
# remain untouched.
unsupported="$root/factorio-test-transport-drones-unsupported-data-dir"
factorio-test mods install --frozen-lockfile --config test-configs/transport-drones-unsupported/factorio-test.json
mkdir -p "$unsupported/mods"
ln -sfn "$root" "$unsupported/mods/pyColdChainLogistics"
ln -sfn "$root/test-fixtures/transport-drones-seam" "$unsupported/mods/py-cold-chain-drone-seam-test"
rm -f "$unsupported/mods/mod-settings.dat" "$unsupported/rejected.zip"
python - "$dir" "$unsupported" <<'PY'
import hashlib
import json
import sys
import zipfile
from pathlib import Path

source, target = map(Path, sys.argv[1:])
name = "Transport_Drones_Continued_Fixed"
version = "2.1.13"
archive = target / "mods" / f"{name}_{version}.zip"
with zipfile.ZipFile(archive) as z:
    info = json.loads(z.read(f"{name}_{version}/info.json"))
    assert info["name"] == name and info["version"] == version, info
print(f"TD-SEAM negative archive: {name} {version} {hashlib.sha256(archive.read_bytes()).hexdigest()}")
mods = json.loads((source / "mods" / "mod-list.json").read_text())
for mod in mods["mods"]:
    if mod["name"] == name:
        mod["version"] = version
(target / "mods" / "mod-list.json").write_text(json.dumps(mods))
(target / "config.ini").write_text(
    f"[path]\nread-data={Path.home() / 'factorio/data'}\nwrite-data={target}\n"
)
PY

expected="pyColdChainLogistics: unsupported Transport Drones (Continuous) version 2.1.13; supported version is 2.1.14"
if factorio --create "$unsupported/rejected.zip" --map-gen-seed 12345 --mod-directory "$unsupported/mods" -c "$unsupported/config.ini" 2>&1 | tee "$unsupported/drone-reject-create.log"; then
    echo "Unsupported version unexpectedly allowed game creation" >&2
    exit 1
fi
grep -Fq "$expected" "$unsupported/drone-reject-create.log"
test ! -e "$unsupported/rejected.zip"
if factorio --benchmark "$dir/supported.zip" --benchmark-ticks 2 --benchmark-runs 1 --mod-directory "$unsupported/mods" -c "$unsupported/config.ini" 2>&1 | tee "$unsupported/drone-reject-reload.log"; then
    echo "Unsupported version unexpectedly allowed populated save reload" >&2
    exit 1
fi
grep -Fq "$expected" "$unsupported/drone-reject-reload.log"
echo "TD-SEAM unsupported version rejection PASS: fresh game and populated save"
