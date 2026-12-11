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

    # Temporary source inspection for the cold-chain runtime interception.
    # The verified ZIP is not modified, copied or uploaded.
    fields = ("held_item", "held_count", "held_spoil_percent", "held_quality",
              "items_reserved_key", "process_pickup", "hand_cargo_to",
              "clear_drone_data", "clear_reservations", "spill_item_stack",
              "reject_delivery", "deliver_item(", "give_item(", "take_item(")
    for path in sorted(z.namelist()):
        if not path.startswith(prefix + "script/") or not path.endswith(".lua"):
            continue
        relative = path[len(prefix):]
        lines = z.read(path).decode("utf-8-sig", errors="replace").splitlines()
        main = relative == "script/transport_drone.lua"
        lifecycle = relative.startswith("script/depot_lifecycle/")
        hits = [i for i, line in enumerate(lines)
                if any(field in line for field in fields)
                or (main and any(term in line for term in
                    ("require(", "register_metatable", "metatable", "return transport_drone")))
                or (lifecycle and "transport_drone" in line)]
        if not hits:
            continue
        # Include nearby control flow only in drone ownership/transfer paths.
        radius = 4 if relative.startswith("script/transport_drone") or relative == "script/bridge_import.lua" else 0
        selected = sorted({j for i in hits for j in
                           range(max(0, i-radius), min(len(lines), i+radius+1))})
        print(f"TD-CARGO-AUDIT FILE {relative} hits={len(hits)}")
        for j in selected:
            print(f"TD-CARGO-AUDIT {relative}:{j+1}: {lines[j]}")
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
