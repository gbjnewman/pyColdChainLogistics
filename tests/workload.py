"""S5 paired Factorio workloads. Run on a GitHub runner with pinned Py mods."""

import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess

from compatibility import DIAGNOSTIC, PROFILE, prepare


ROOT = Path(os.environ["RUNNER_TEMP"]) / "workload"
COUNT = int(os.environ["FACILITIES"])
QUALITY = os.environ["QUALITY"] == "on"
FINISH = 14400
REPEATS = 2
PACKAGE = "pyColdChainLogistics_2.0.0.zip"


def run(directory, name, *args):
    path = directory / f"{name}.log"
    print(f"{directory.name} {name}", flush=True)
    with path.open("w") as output:
        result = subprocess.run(["factorio", "--mod-directory", str(directory / "mods"), *args],
                                stdout=output, stderr=subprocess.STDOUT)
    lines = path.read_text(errors="replace").splitlines()
    for line in lines:
        if "[S5]" in line or "avg:" in line:
            print(line[:500])
    if result.returncode:
        print("\n".join(lines[-30:]))
        raise SystemExit(f"{directory.name} {name} failed ({result.returncode})")
    return lines


def timings(lines):
    # Factorio's verbose per-tick CSV reports nanoseconds. Keep construction
    # spikes separate from the common window with every building in place.
    ticks = FINISH + 1
    samples, scripts = [], []
    for line in lines:
        if re.match(r"^t\d+,", line):
            tick, update, script, *_ = line.split(",")
            if int(tick[1:]) != len(samples) % ticks:
                raise SystemExit(f"Unexpected benchmark tick {tick}")
            samples.append(int(update) / 1_000_000)
            scripts.append(int(script) / 1_000_000)
    if lines.count("tick,wholeUpdate,scriptUpdate,") != REPEATS:
        raise SystemExit("Unexpected Factorio timing columns")
    if len(samples) != ticks * REPEATS:
        print("\n".join(line[:220] for line in lines[-8:]))
        raise SystemExit(f"Expected {ticks * REPEATS} updates, got {len(samples)}")
    results = []
    for start in range(0, len(samples), ticks):
        run = samples[start:start + ticks]
        active = run[1801:]
        results.append(dict(mean_ms=statistics.fmean(active), worst_ms=max(active),
                            script_ms=statistics.fmean(scripts[start + 1801:start + ticks]),
                            p99_ms=statistics.quantiles(active, n=100)[-1],
                            worst_tick=1801 + active.index(max(active)), overall_ms=statistics.fmean(run),
                            overall_worst_ms=max(run), overall_worst_tick=run.index(max(run))))
    return results


def compare(revision, spread):
    directory = ROOT / f"{revision}-{spread}"
    prepare(directory, QUALITY, diagnostic=True, decay=True)
    mods = directory / "mods"
    if revision == "d6":
        shutil.copyfile(Path("baseline/dist") / PACKAGE, mods / PACKAGE)
    fixture = mods / f"{DIAGNOSTIC}_1.0.0"
    shutil.copytree("tests/workload", fixture, dirs_exist_ok=True)
    (fixture / "workload.lua").write_text(
        f"return {{count={COUNT}, spread={spread}, finish={FINISH}}}\n")
    save = str(directory / "map.zip")
    run(directory, "setup", "--create", save, "--map-gen-seed", "12345")
    benchmark = ["--benchmark", save, "--benchmark-ticks", str(FINISH + 1)]
    observed = run(directory, "observe", "--instrument-mod", DIAGNOSTIC, *benchmark)
    snapshots = [json.loads(line.split("[S5] snapshot ")[1]) for line in observed if "[S5] snapshot " in line]
    if len(snapshots) != 4 or snapshots[-1]["tick"] != FINISH:
        raise SystemExit("Missing scheduler observations")
    timed = run(directory, "timing", *benchmark, "--benchmark-runs", str(REPEATS),
                "--benchmark-verbose", "wholeUpdate,scriptUpdate")
    if sum("[S5] complete" in line for line in timed) != REPEATS:
        raise SystemExit("Incomplete timing run")
    record = dict(profile=PROFILE, quality=QUALITY, count=COUNT, revision=revision, spread=spread,
                  snapshots=snapshots, timing=timings(timed))
    (directory / "results.json").write_text(json.dumps(record, indent=2))
    print("S5_RESULT " + json.dumps(record, separators=(",", ":")), flush=True)


if __name__ == "__main__":
    # Reverse the order for the second pair to spread first-run effects.
    for spread, versions in [(1, ("d6", "current")), (1800, ("current", "d6"))]:
        for revision in versions:
            compare(revision, spread)
