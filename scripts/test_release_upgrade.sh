#!/usr/bin/env bash
# Exercise historical source trees in real saved games. A test-only candidate
# version forces Factorio's real upgrade lifecycle even before release prep.
set -euo pipefail

dir="$(realpath "$1")"
root="$(git rev-parse --show-toplevel)"
candidate="$dir/upgrade-candidate"
mkdir -p "$candidate" "$dir/saves"
git archive HEAD | tar -x -C "$candidate"
python - "$candidate/info.json" "$dir/mods/mod-list.json" <<'PY'
import json
import sys
from pathlib import Path

info, mod_list = map(Path, sys.argv[1:])
data = json.loads(info.read_text())
if tuple(map(int, data["version"].split("."))) <= (1, 1, 0):
    data["version"] = "1.1.1"
info.write_text(json.dumps(data))
data = json.loads(mod_list.read_text())
mods = {entry["name"]: entry for entry in data["mods"]}
mods["factorio-test"] = {"name": "factorio-test", "enabled": False}
mods["py-cold-chain-release-upgrade-test"] = {
    "name": "py-cold-chain-release-upgrade-test", "enabled": True}
mod_list.write_text(json.dumps({"mods": list(mods.values())}))
PY
ln -sfn "$root/test-configs/release-upgrade-fixture" "$dir/mods/py-cold-chain-release-upgrade-test"

for entry in "1.0.2 019b38553759d02c373eb653189fd6bdc2e2ff55" "1.1.0 a68e9c1f4c05dade9f70f8312c2198096bb6c5ad"; do
    read -r version previous <<< "$entry"
    history="$dir/previous-$version"
    git fetch --no-tags --depth=1 origin "$previous"
    mkdir -p "$history"
    git archive "$previous" | tar -x -C "$history"
    ln -sfn "$history" "$dir/mods/pyColdChainLogistics"
    rm -f "$dir/mods/mod-settings.dat" "$dir/saves/_autosave-legacy-upgrade-ready.zip" "$dir/saves/_autosave-legacy-upgrade-migrated.zip"
    factorio --create "$dir/previous-$version-seed.zip" --mod-directory "$dir/mods" -c "$dir/config.ini"
    factorio --test-save "$dir/previous-$version-seed.zip" --test-arg release-seed --test-ticks 160 --mod-directory "$dir/mods" -c "$dir/config.ini" | tee "$dir/release-seed-$version.log"
    grep -q "RELEASE-SEED PASS: $version" "$dir/release-seed-$version.log"
    test -f "$dir/saves/_autosave-legacy-upgrade-ready.zip"

    ln -sfn "$candidate" "$dir/mods/pyColdChainLogistics"
    factorio --test-save "$dir/saves/_autosave-legacy-upgrade-ready.zip" --test-arg release-upgrade --test-ticks 300 --mod-directory "$dir/mods" -c "$dir/config.ini" | tee "$dir/release-upgrade-$version.log"
    grep -q "RELEASE-UPGRADE PASS: $version" "$dir/release-upgrade-$version.log"
    test -f "$dir/saves/_autosave-legacy-upgrade-migrated.zip"

    factorio --test-save "$dir/saves/_autosave-legacy-upgrade-migrated.zip" --test-arg release-reload --test-ticks 10 --mod-directory "$dir/mods" -c "$dir/config.ini" | tee "$dir/release-reload-$version.log"
    grep -q "RELEASE-RELOAD PASS: $version" "$dir/release-reload-$version.log"
done

ln -sfn "$root" "$dir/mods/pyColdChainLogistics"
