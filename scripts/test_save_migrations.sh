#!/usr/bin/env bash
# Exercise historical source trees in real saved games. A test-only candidate
# version forces Factorio's real upgrade lifecycle even before release prep.
set -euo pipefail

dir="$(realpath "$1")"
root="$(git rev-parse --show-toplevel)"
# Historical source trees are disposable; a rerun must not inherit files
# from an earlier git archive or leave a running headless server.
fixture="$dir/mods/py-cold-chain-release-upgrade-test"
previous_fixture=""
if [[ -L "$fixture" ]]; then
    previous_fixture="$(readlink "$fixture")"
elif [[ -e "$fixture" ]]; then
    echo "Unexpected non-symlink test fixture: $fixture" >&2
    exit 1
fi
scratch="$(mktemp -d "$dir/upgrade-source.XXXXXX")"
candidate="$scratch/candidate"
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
    ln -sfn "$root" "$dir/mods/pyColdChainLogistics"
    if [[ -n "$previous_fixture" ]]; then
        ln -sfn "$previous_fixture" "$fixture"
    else
        rm -f "$fixture"
    fi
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
mkdir -p "$candidate" "$dir/saves"
git archive HEAD | tar -x -C "$candidate"
python - "$candidate/info.json" "$dir/mods/mod-list.json" <<'PY'
import json
import sys
from pathlib import Path

info, mod_list = map(Path, sys.argv[1:])
data = json.loads(info.read_text())
if tuple(map(int, data["version"].split("."))) <= (1, 2, 0):
    data["version"] = "1.2.1"
info.write_text(json.dumps(data))
data = json.loads(mod_list.read_text())
mods = {entry["name"]: entry for entry in data["mods"]}
mods["factorio-test"] = {"name": "factorio-test", "enabled": False}
mods["py-cold-chain-release-upgrade-test"] = {
    "name": "py-cold-chain-release-upgrade-test", "enabled": True}
mod_list.write_text(json.dumps({"mods": list(mods.values())}))
PY
ln -sfn "$root/test-fixtures/release-upgrade" "$fixture"

# The test runner deliberately suppresses autosaves. Generate and migrate
# the live save on a loopback-only headless server, then reload in test mode.
python - "$dir/upgrade-server-settings.json" <<'PY'
import json
import sys
from pathlib import Path

data = json.loads((Path.home() / "factorio/data/server-settings.example.json").read_text())
data.update(name="Local migration test", visibility={"public": False, "lan": False},
            require_user_verification=False, auto_pause=False, autosave_interval=0)
Path(sys.argv[1]).write_text(json.dumps(data))
PY

save_on_server() {
    local input="$1" output="$2" logfile="$3" marker="$4"
    factorio --start-server "$input" --server-settings "$dir/upgrade-server-settings.json" \
        --bind 127.0.0.1 --port 34197 --mod-directory "$dir/mods" -c "$dir/config.ini" > "$logfile" 2>&1 &
    server_pid=$!
    local pid=$server_pid
    local completed=false
    for _ in $(seq 1 120); do
        if grep -q "Error while running event" "$logfile"; then break; fi
        if [[ -f "$output" ]] && unzip -tq "$output" > /dev/null 2>&1 && grep -Fq "$marker" "$logfile"; then
            completed=true
            break
        fi
        if ! kill -0 "$pid" 2>/dev/null; then break; fi
        sleep 1
    done
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" || true
    server_pid=""
    if [[ "$completed" != true ]] || grep -q "Error while running event" "$logfile"; then
        tail -100 "$logfile"
        ls -l "$dir/saves"
        return 1
    fi
    grep -E "RELEASE-(SEED|UPGRADE)" "$logfile"
}

for entry in "1.0.1 1aa55da2e2aebf8196df66d77791e7a38e94334a" "1.0.2 019b38553759d02c373eb653189fd6bdc2e2ff55" "1.1.0 a68e9c1f4c05dade9f70f8312c2198096bb6c5ad" "1.2.0 361c87adbabede45fe4a465480f21ed8a8ee162f"; do
    read -r version previous <<< "$entry"
    history="$scratch/previous-$version"
    git fetch --no-tags --depth=1 origin "$previous"
    mkdir -p "$history"
    git archive "$previous" | tar -x -C "$history"
    ln -sfn "$history" "$dir/mods/pyColdChainLogistics"
    rm -f "$dir/mods/mod-settings.dat" "$dir/saves/legacy-upgrade-ready.zip" "$dir/saves/legacy-upgrade-migrated.zip"
    factorio --create "$dir/previous-$version-seed.zip" --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/release-create-$version.log"
    save_on_server "$dir/previous-$version-seed.zip" "$dir/saves/legacy-upgrade-ready.zip" "$dir/release-seed-$version.log" "RELEASE-SEED PASS: $version"

    ln -sfn "$candidate" "$dir/mods/pyColdChainLogistics"
    save_on_server "$dir/saves/legacy-upgrade-ready.zip" "$dir/saves/legacy-upgrade-migrated.zip" "$dir/release-upgrade-$version.log" "RELEASE-UPGRADE PASS: $version"

    factorio --test-save "$dir/saves/legacy-upgrade-migrated.zip" --test-arg release-reload --test-ticks 100 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/release-reload-$version.log"
    grep -Fq "RELEASE-RELOAD PASS: $version" "$dir/release-reload-$version.log"
done


# Test the original migration names independently of the published 1.x saves.
# Minimal old prototypes are intentionally synthetic; the candidate is the
# real committed mod. Limit these cases to the native Base/Space Age profiles.
case "$(basename "$dir")" in
    factorio-test-data-dir|factorio-test-no-space-age-data-dir) ;;
    *) exit 0 ;;
esac

ln -sfn "$root/test-fixtures/original-migration-ids" "$fixture"
old_mod="$dir/mods/coldchainrework"
if [[ -e "$old_mod" || -L "$old_mod" ]]; then
    echo "Refusing to overwrite existing Cold Chain Rework fixture" >&2
    exit 1
fi
# Extend the existing cleanup without changing the historical test loop.
trap 'if [[ -L "$old_mod" && "$(readlink "$old_mod")" == "$scratch/coldchainrework" ]]; then rm -f "$old_mod"; fi; cleanup' EXIT

for scenario in pre-0.3 coldchain-rework; do
    if [[ "$scenario" == pre-0.3 ]]; then
        name=pyColdChainLogistics
        version=0.2.1
    else
        name=coldchainrework
        version=1.0.2
    fi
    seed="$scratch/$name"
    mkdir -p "$seed"
    cp "$root/test-fixtures/original-migration-ids/seed-data.lua" "$seed/data.lua"
    cp "$root/test-fixtures/original-migration-ids/seed-control.lua" "$seed/control.lua"
    if [[ "$scenario" == pre-0.3 ]]; then
        cp "$root/test-fixtures/original-migration-ids/seed-settings.lua" "$seed/settings.lua"
    fi
    python - "$seed/info.json" "$dir/mods/mod-list.json" "$name" "$version" <<'PY'
import json, sys
from pathlib import Path
info, mod_list = map(Path, sys.argv[1:3])
name, version = sys.argv[3:]
info.write_text(json.dumps(dict(name=name, version=version, title="Historical prototype seed",
    author="Test fixture", factorio_version="2.1", dependencies=["base >= 2.1.2", "? space-age"])))
data = json.loads(mod_list.read_text())
mods = {entry["name"]: entry for entry in data["mods"]}
for key in ("pyColdChainLogistics", "coldchainrework"):
    mods[key] = {"name": key, "enabled": key == name}
mod_list.write_text(json.dumps({"mods": list(mods.values())}))
PY
    ln -sfn "$seed" "$dir/mods/$name"
    rm -f "$dir/mods/mod-settings.dat" "$dir/saves/legacy-upgrade-ready.zip" "$dir/saves/legacy-upgrade-migrated.zip"
    factorio --create "$dir/original-$scenario-seed.zip" --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/original-create-$scenario.log"
    save_on_server "$dir/original-$scenario-seed.zip" "$dir/saves/legacy-upgrade-ready.zip" "$dir/original-seed-$scenario.log" "RELEASE-SEED PASS: $scenario"

    ln -sfn "$candidate" "$dir/mods/pyColdChainLogistics"
    python - "$dir/mods/mod-list.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text())
for entry in data["mods"]:
    if entry["name"] in ("pyColdChainLogistics", "coldchainrework"):
        entry["enabled"] = entry["name"] == "pyColdChainLogistics"
p.write_text(json.dumps(data))
PY
    save_on_server "$dir/saves/legacy-upgrade-ready.zip" "$dir/saves/legacy-upgrade-migrated.zip" "$dir/original-upgrade-$scenario.log" "RELEASE-UPGRADE PASS: $scenario"
    factorio --test-save "$dir/saves/legacy-upgrade-migrated.zip" --test-arg original-id-reload --test-ticks 100 --mod-directory "$dir/mods" -c "$dir/config.ini" 2>&1 | tee "$dir/original-reload-$scenario.log"
    grep -Fq "RELEASE-RELOAD PASS: $scenario" "$dir/original-reload-$scenario.log"
done
