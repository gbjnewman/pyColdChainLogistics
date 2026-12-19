#!/usr/bin/env bash
# Factorio 2.1.25 proof of concept for portable item-with-inventory pods.
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
source_dir="${1:-$root/factorio-test-data-dir}"
dir="$(mktemp -d "${RUNNER_TEMP:-/tmp}/pccl-portable-pod-poc.XXXXXX")"
mods="$dir/mods"

if [[ ! -d "$source_dir/mods" ]]; then
    echo "Portable pod POC: missing installed Space Age test mods at $source_dir/mods" >&2
    exit 1
fi

mkdir -p "$mods"

for archive in "$source_dir/mods/"*.zip; do
    [[ -e "$archive" ]] || continue
    ln -s "$archive" "$mods/$(basename "$archive")"
done

ln -sfn "$root" "$mods/pyColdChainLogistics"
ln -sfn "$root/test-fixtures/portable-pod-poc" "$mods/pccl-portable-pod-poc"

python - "$mods" <<'PY'
import json
import sys
from pathlib import Path

mods_dir = Path(sys.argv[1])
enabled = {
    "base",
    "space-age",
    "quality",
    "elevated-rails",
    "recycler",
    "pyColdChainLogistics",
    "pccl-portable-pod-poc",
}
names = set(enabled)

for archive in mods_dir.glob("*.zip"):
    stem = archive.stem
    if "_" in stem:
        names.add(stem.rsplit("_", 1)[0])

(mods_dir / "mod-list.json").write_text(json.dumps({
    "mods": [
        {"name": name, "enabled": name in enabled}
        for name in sorted(names)
    ]
}))
PY

cat > "$dir/config.ini" <<EOF
[path]
read-data=$HOME/factorio/data
write-data=$dir
EOF

if ! factorio --create "$dir/portable-pod-poc.zip" --map-gen-seed 12345 \
    --mod-directory "$mods" -c "$dir/config.ini" \
    2>&1 | tee "$dir/portable-pod-create.log"; then
    tail -120 "$dir/portable-pod-create.log"
    exit 1
fi
grep -Fq "PORTABLE-POD POC INIT PASS:" "$dir/portable-pod-create.log"

# Use the same server-save method as the Transport Drones in-flight probe.
# Neither benchmark nor test-save mode wrote the requested autosave.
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

transit_save="$dir/saves/pccl-rocket-transit.zip"
capture_log="$dir/portable-pod-rocket-capture.log"
factorio --start-server "$dir/portable-pod-poc.zip" \
    --server-settings "$dir/server-settings.json" \
    --mod-directory "$mods" -c "$dir/config.ini" >"$capture_log" 2>&1 &
server_pid=$!
stop_server() {
    if kill -0 "$server_pid" 2>/dev/null; then
        kill -INT "$server_pid" 2>/dev/null || true
    fi
    wait "$server_pid" || true
}
trap stop_server EXIT

# Rocket ascent occurs after roughly 2,500 simulation ticks. Allow up to
# 120 seconds for the server to reach that event and finish writing the ZIP.
saved=0
for _ in $(seq 1 240); do
    if test -s "$transit_save" && unzip -tq "$transit_save" >/dev/null 2>&1; then
        saved=1
        break
    fi
    if ! kill -0 "$server_pid" 2>/dev/null; then break; fi
    sleep 0.5
done
stop_server
trap - EXIT
if [[ "$saved" != 1 ]]; then
    tail -200 "$capture_log" >&2
    echo "Portable pod rocket POC: server did not write a valid transit save" >&2
    exit 1
fi

for marker in \
    "PORTABLE-POD POC RELOAD PASS:" \
    "PORTABLE-POD POC BELT PASS:" \
    "PORTABLE-POD POC PASS:" \
    "PORTABLE-LOOP POC CHARGE PASS:" \
    "PORTABLE-LOOP POC PASS:" \
    "PORTABLE-POD ROCKET CAPACITY PASS:" \
    "PORTABLE-POD ROCKET ASCENDING PASS:" \
    "PORTABLE-POD ROCKET TRANSIT SAVE REQUESTED:"; do
    grep -Fq "$marker" "$capture_log"
done

if ! factorio --benchmark "$transit_save" --benchmark-ticks 2400 \
    --benchmark-runs 1 --mod-directory "$mods" -c "$dir/config.ini" \
    2>&1 | tee "$dir/portable-pod-rocket-resume.log"; then
    tail -200 "$dir/portable-pod-rocket-resume.log"
    exit 1
fi

for marker in \
    "PORTABLE-POD ROCKET RELOAD PASS:" \
    "PORTABLE-POD ROCKET ARRIVAL PASS:" \
    "PORTABLE-POD ROCKET PLATFORM UNLOAD PASS:" \
    "PORTABLE-POD ROCKET POC PASS:"; do
    grep -Fq "$marker" "$dir/portable-pod-rocket-resume.log"
done

echo "PORTABLE-POD POC PASS: native item-with-inventory rocket and platform lifecycle probe"
