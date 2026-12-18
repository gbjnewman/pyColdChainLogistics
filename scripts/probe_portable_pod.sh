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

if ! factorio --benchmark "$dir/portable-pod-poc.zip" --benchmark-ticks 2400 \
    --benchmark-runs 1 --mod-directory "$mods" -c "$dir/config.ini" \
    2>&1 | tee "$dir/portable-pod-reload.log"; then
    tail -160 "$dir/portable-pod-reload.log"
    exit 1
fi

for marker in \
    "PORTABLE-POD POC RELOAD PASS:" \
    "PORTABLE-POD POC BELT PASS:" \
    "PORTABLE-LOOP POC CHARGE PASS:" \
    "PORTABLE-POD POC PASS:" \
    "PORTABLE-LOOP POC PASS:"; do
    grep -Fq "$marker" "$dir/portable-pod-reload.log"
done

echo "PORTABLE-POD POC PASS: Factorio 2.1.25 native item-with-inventory probe"
