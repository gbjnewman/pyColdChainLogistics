"""Run the packaged mod in isolated GitHub Actions directories using pinned mods."""

import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time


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
    return text


def save_checkpoint(directory, save, marker):
    """Wait for the fixture to pause, then save on clean server shutdown."""
    template = Path(os.environ["RUNNER_TEMP"]) / "factorio/data/server-settings.example.json"
    options = json.loads(template.read_text())
    options.update(name="Cold Chain scheduler test", visibility={"public": False, "lan": False},
                   auto_pause=False, autosave_interval=0)
    settings = directory / "server-settings.json"
    settings.write_text(json.dumps(options))
    command = ["factorio", "--mod-directory", str(directory / "mods"), "--start-server", str(save),
               "--bind", "127.0.0.1", "--server-settings", str(settings)]
    log = directory / "checkpoint.log"
    print(f"{PROFILE} {directory.name} saving at {marker}", flush=True)
    with log.open("w") as output, subprocess.Popen(
            command, stdin=subprocess.PIPE, stdout=output, stderr=subprocess.STDOUT) as server:
        try:
            deadline = time.monotonic() + 120
            while server.poll() is None and time.monotonic() < deadline:
                if marker in log.read_text(errors="replace"):
                    server.communicate(b"/quit\n", timeout=60)
                    break
                time.sleep(0.25)
        finally:
            if server.poll() is None:
                server.kill()
    text = log.read_text(errors="replace")
    if server.returncode or marker not in text:
        print("\n".join(text.splitlines()[-55:]))
        raise SystemExit(f"{directory.name} checkpoint failed ({server.returncode})")
    print(next(line for line in text.splitlines() if marker in line))


def check_buffers(quality):
    directory = ROOT / f"buffers-quality-{'on' if quality else 'off'}"
    save = directory / "buffers.zip"
    prepare(directory, quality, diagnostic=True, decay=True)
    fixture = directory / "mods" / f"{DIAGNOSTIC}_1.0.0"
    shutil.copyfile(fixture / "buffers.lua", fixture / "control.lua")
    run(directory, "placement", ["--create", str(save), "--map-gen-seed", "12345"],
        ["[CC-SHED] buffers cargo="])
    roles = ("shed", "storehouse") if PY else ("steel-chest",)
    ticks = "100000" if PY or quality else "14000"
    run(directory, "buffers", ["--benchmark", str(save), "--benchmark-ticks", ticks,
                               "--benchmark-runs", "1"],
        ["[CC-SHED] PASS buffers " + role for role in roles])


def check_machines(quality):
    directory = ROOT / f"machines-quality-{'on' if quality else 'off'}"
    save = directory / "machines.zip"
    prepare(directory, quality, diagnostic=True, decay=True)
    fixture = directory / "mods" / f"{DIAGNOSTIC}_1.0.0"
    shutil.copyfile(fixture / "machine-data.lua", fixture / "data-final-fixes.lua")
    shutil.copyfile(fixture / "machines.lua", fixture / "control.lua")
    run(directory, "placement", ["--create", str(save), "--map-gen-seed", "12345"],
        ["[CC-SHED] machines placed"])
    run(directory, "machines", ["--benchmark", str(save), "--benchmark-ticks", "1800",
                                 "--benchmark-runs", "1"],
        ["[CC-SHED] PASS machines"])


def check_congestion(quality):
    directory = ROOT / f"congestion-quality-{'on' if quality else 'off'}"
    save = directory / "backlog.zip"
    prepare(directory, quality, diagnostic=True, decay=True)
    fixture = directory / "mods" / f"{DIAGNOSTIC}_1.0.0"
    # Keep all other gameplay fixtures out of this map's scheduling budget.
    shutil.copyfile(fixture / "congestion.lua", fixture / "control.lua")
    checkpoint = fixture / "checkpoint.lua"
    checkpoint.write_text("return 1\n")
    run(directory, "placement", ["--create", str(save), "--map-gen-seed", "12345"],
        ["[CC-SHED] congestion budget="])
    # Server saves retain the paused state. Start each checkpoint from the
    # same unpaused placement and resume each saved map in benchmark mode.
    cooled = directory / "cooled.zip"
    shutil.copyfile(save, cooled)
    save_checkpoint(directory, save, "[CC-SHED] checkpoint tick=1")
    text = run(directory, "resume", ["--benchmark", str(save), "--benchmark-ticks", "3000",
                                     "--benchmark-runs", "1"],
               ["[CC-SHED] resumed tick=2", "[CC-SHED] resumed tick=3", "[CC-SHED] PASS congestion"])
    if text.count("exceeded its electrical collection window") != 1:
        raise SystemExit(f"{directory.name} expected one overdue electrical window")
    (directory / "checkpoint.log").rename(directory / "backlog-checkpoint.log")
    checkpoint.write_text("return 2760\n")
    save_checkpoint(directory, cooled, "[CC-SHED] checkpoint tick=2760")
    run(directory, "credit", ["--benchmark", str(cooled), "--benchmark-ticks", "1000",
                              "--benchmark-runs", "1"],
        ["[CC-SHED] reload pending=", "[CC-SHED] PASS pending credit"])


def check(phase, quality, case, decay=None):
    directory = ROOT / f"{case}-quality-{'on' if quality else 'off'}"
    save = directory / "map.zip"
    if phase == "gameplay":
        cases = ["reload", "scan costs"]
        if PY:
            cases.extend(["shed transition", "storehouse transition", "hold"])
        else:
            cases.extend(["chest power", "chest recovery", "chest removal"])
        if not PY and quality:
            cases.append("chest freshness")
        elif decay:
            cases.extend(["lifecycle", "storehouse removal", "transfers", "circulation", "observations",
                          f"precision cases=66 elapsed=107700 timers=2 qualities={5 if quality else 1}",
                          "shed power", "storehouse power", "shed expiry", "storehouse expiry"])
        else:
            cases.append("thermal only")
        if quality and (not PY or decay):
            # Reload one map normally and trigger a real configuration change
            # before the first scheduler tick on the other, changing only the test mod.
            fixture = directory / "mods" / f"{DIAGNOSTIC}_1.0.0"
            info = json.loads((fixture / "info.json").read_text())
            info["version"] = "1.0.1"
            (fixture / "info.json").write_text(json.dumps(info))
            fixture.rename(fixture.with_name(f"{DIAGNOSTIC}_1.0.1"))
            cases.extend(["configuration", "storehouse discovery" if PY else "chest discovery"])
        # The precision samples start on tick 1 and finish 60 long visits later.
        run(directory, phase, ["--benchmark", str(save), "--benchmark-ticks", "107702" if decay else "11500",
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
        if phase == "gameplay":
            check_buffers(quality)
        if phase == "load":
            check(phase, quality, "default")
        elif phase in ("prototypes", "gameplay") and PY:
            if phase == "gameplay":
                check_machines(quality)
                check_congestion(quality)
            check(phase, quality, "decay-off", False)
            check(phase, quality, "decay-on", True)
        elif phase in ("prototypes", "gameplay"):
            check(phase, quality, "equipment")
        else:
            raise SystemExit(f"Unknown phase or profile: {phase} / {PROFILE}")
