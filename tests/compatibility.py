"""Run the packaged mod in isolated GitHub Actions directories using pinned mods."""

import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys


PROFILE = os.environ["PROFILE"]
PY = PROFILE != "vanilla"
ROOT = Path(os.environ["RUNNER_TEMP"]) / "loading-compatibility"
DIAGNOSTIC = "cc-shed-test"


def decay_settings(enabled):
    """A saved player choice in Factorio's mod-settings.dat property tree.

    https://wiki.factorio.com/Mod_settings_file_format
    Only short ASCII keys, dictionaries and one boolean are needed here.
    """
    def dictionary(**fields):
        result = struct.pack("<BBI", 5, 0, len(fields))
        for key, value in fields.items():
            result += bytes([0, len(key)]) + key.encode("ascii") + value
        return result

    setting = dictionary(value=bytes([1, 0, enabled]))
    return struct.pack("<4HB", 2, 1, 25, 0, 0) + dictionary(**{
        "startup": dictionary(**{"py-enable-decay": setting}),
        "runtime-global": dictionary(),
        "runtime-per-user": dictionary(),
    })


def prepare(directory, quality, diagnostic, decay):
    mods = directory / "mods"
    mods.mkdir(parents=True)
    shutil.copy("dist/pyColdChainLogistics_2.0.0.zip", mods)
    enabled = {"base", "pyColdChainLogistics"}
    optional = {"space-age", "elevated-rails", "quality", "recycler", "factorio-test"}
    if PY:
        lock = json.loads(Path(f"test-configs/{PROFILE}/factorio-test.lock.json").read_text())
        enabled.update(set(lock["mods"]) - {"factorio-test"})
        for archive in Path(f"factorio-test-{PROFILE}-data-dir/mods").glob("*.zip"):
            (mods / archive.name).symlink_to(archive.resolve())
        if decay is not None:
            (mods / "mod-settings.dat").write_bytes(decay_settings(decay))
    elif quality:
        enabled.update({"space-age", "elevated-rails"})
    if quality:
        enabled.update({"quality", "recycler"})
    if diagnostic:
        enabled.add(DIAGNOSTIC)
        shutil.copytree("tests/shed", mods / f"{DIAGNOSTIC}_1.0.0")
    entries = [{"name": name, "enabled": name in enabled} for name in sorted(enabled | optional)]
    (mods / "mod-list.json").write_text(json.dumps({"mods": entries}))


def run(directory, phase, args, expected):
    command = ["factorio", "--mod-directory", str(directory / "mods")]
    if phase != "load":
        command.extend(["--instrument-mod", DIAGNOSTIC])
    print(f"::group::{PROFILE} {directory.name} {phase}", flush=True)
    log = directory / f"{phase}.log"
    with log.open("w") as output:
        result = subprocess.run(command + args, stdout=output, stderr=subprocess.STDOUT)
    text = log.read_text(errors="replace")
    for line in text.splitlines():
        if "[CC-SHED]" in line or "[Py Cold Chain]" in line:
            print(line)
    missing = [token for token in expected if token not in text]
    if result.returncode or missing:
        print("\n".join(text.splitlines()[-55:]))
        raise SystemExit(f"{directory.name} {phase} failed ({result.returncode}), missing {missing}")
    print("::endgroup::")


def check(phase, quality, case, decay=None):
    directory = ROOT / f"{case}-quality-{'on' if quality else 'off'}"
    save = directory / "map.zip"
    if phase == "gameplay":
        cases = ["reload", "scan costs", "shed transition", "storehouse transition", "hold"]
        if decay:
            cases.extend(["lifecycle", "storehouse removal", "transfers",
                          "shed power", "storehouse power", "shed expiry", "storehouse expiry"])
        else:
            cases.append("thermal only")
        if quality and decay:
            # Reload one map normally and trigger a real configuration change
            # before the first scheduler tick on the other, changing only the test mod.
            fixture = directory / "mods" / f"{DIAGNOSTIC}_1.0.0"
            info = json.loads((fixture / "info.json").read_text())
            info["version"] = "1.0.1"
            (fixture / "info.json").write_text(json.dumps(info))
            fixture.rename(fixture.with_name(f"{DIAGNOSTIC}_1.0.1"))
            cases.extend(["configuration", "storehouse discovery"])
        run(directory, phase, ["--benchmark", str(save), "--benchmark-ticks", "25000" if decay else "11500",
                               "--benchmark-runs", "1"],
            ["[CC-SHED] PASS " + name for name in cases])
        return
    prepare(directory, quality, phase == "prototypes", decay)
    expected = ["Loading mod pyColdChainLogistics 2.0.0", "Runtime perishable prototype audit:",
                f"across {5 if quality else 1} qualities"]
    if PY:
        expected.append("[Py Cold Chain] py-enable-decay=" + ("false" if decay is False else "true"))
    if phase == "prototypes":
        expected.append("[CC-SHED] PASS prototypes")
    run(directory, phase, ["--create", str(save), "--map-gen-seed", "12345"], expected)
    if not save.stat().st_size:
        raise SystemExit(f"Empty save {save}")


if __name__ == "__main__":
    phase = sys.argv[1]
    for quality in (False, True):
        if phase == "load":
            check(phase, quality, "default")
        elif phase in ("prototypes", "gameplay") and PY:
            check(phase, quality, "decay-off", False)
            check(phase, quality, "decay-on", True)
        elif phase == "prototypes":
            check(phase, quality, "equipment")
        else:
            raise SystemExit(f"Unknown phase or profile: {phase} / {PROFILE}")
