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

if ! factorio --benchmark "$dir/portable-pod-poc.zip" --benchmark-ticks 3600 \
    --benchmark-runs 1 --mod-directory "$mods" -c "$dir/config.ini" \
    2>&1 | tee "$dir/portable-pod-reload.log"; then
    tail -200 "$dir/portable-pod-reload.log"
    exit 1
fi

for marker in \
    "PORTABLE-POD POC RELOAD PASS:" \
    "PORTABLE-POD POC BELT PASS:" \
    "PORTABLE-POD POC PASS:" \
    "PORTABLE-LOOP POC PASS:" \
    "PORTABLE-POD ROCKET CAPACITY PASS:"; do
    grep -Fq "$marker" "$dir/portable-pod-reload.log"
done

# Benchmark mode deliberately does not write autosaves. Use Factorio's test-save
# runner for the real transit capture, then reload that exact save in a second run.
if ! factorio --test-save "$dir/portable-pod-poc.zip" \
    --test-arg capture-transit --test-ticks 5000 \
    --mod-directory "$mods" -c "$dir/config.ini" \
    2>&1 | tee "$dir/portable-pod-rocket-capture.log"; then
    tail -200 "$dir/portable-pod-rocket-capture.log"
    exit 1
fi
grep -Fq "PORTABLE-POD ROCKET TRANSIT SAVE REQUESTED:" "$dir/portable-pod-rocket-capture.log"
grep -Fq "PORTABLE-POD ROCKET TRANSIT CAPTURE PASS:" "$dir/portable-pod-rocket-capture.log"

transit_save="$(find "$dir" -type f -name '*pccl-rocket-transit*.zip' -print -quit)"
if [[ -z "$transit_save" ]]; then
    echo "Portable pod rocket POC: transit autosave was not created" >&2
    find "$dir" -maxdepth 3 -type f -print >&2
    tail -200 "$dir/portable-pod-reload.log" >&2
    exit 1
fi

if ! factorio --test-save "$transit_save" \
    --test-arg resume-transit --test-ticks 5000 \
    --mod-directory "$mods" -c "$dir/config.ini" \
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
