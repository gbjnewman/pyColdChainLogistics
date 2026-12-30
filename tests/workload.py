"""Paired Factorio workloads. Run on a GitHub runner with pinned Py mods."""

import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
from zipfile import ZipFile

from compatibility import DIAGNOSTIC, PROFILE, prepare, save_checkpoint


ROOT = Path(os.environ["RUNNER_TEMP"]) / "workload"
COUNT = int(os.environ["FACILITIES"])
QUALITY = os.environ["QUALITY"] == "on"
PAIR = os.environ["BASELINE"]
BASELINE, CANDIDATE = ("s1", "s2") if PAIR == "s1-s2" else (PAIR, "current")
STALL_PROBE = os.environ.get("STALL_PROBE") == "true"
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


def timings(lines, detailed):
    # Factorio's verbose per-tick CSV reports nanoseconds. Keep construction
    # spikes separate from the common window with every building in place.
    ticks = FINISH + 1
    headers = [line.rstrip(",").split(",") for line in lines if line.startswith("tick,")]
    if len(headers) != REPEATS or any(header != headers[0] for header in headers):
        raise SystemExit(f"Missing or inconsistent timing headers: {headers}")
    columns = headers[0]
    counters = set(columns) - {"tick", "timestamp"}
    if not {"wholeUpdate", "scriptUpdate"}.issubset(counters) or (detailed and len(counters) <= 2):
        raise SystemExit(f"Unexpected Factorio timing columns: {columns}")
    whole, script = columns.index("wholeUpdate"), columns.index("scriptUpdate")
    rows = []
    for line in lines:
        if re.match(r"^t\d+,", line):
            row = line.rstrip(",").split(",")
            if len(row) != len(columns) or int(row[0][1:]) != len(rows) % ticks:
                raise SystemExit(f"Unexpected benchmark row: {line}")
            rows.append(row)
    if len(rows) != ticks * REPEATS:
        print("\n".join(line[:220] for line in lines[-8:]))
        raise SystemExit(f"Expected {ticks * REPEATS} updates, got {len(rows)}")
    results = []
    for start in range(0, len(rows), ticks):
        replay = rows[start:start + ticks]
        run = [int(row[whole]) / 1_000_000 for row in replay]
        active = run[1801:]
        worst_tick = 1801 + active.index(max(active))
        results.append(dict(mean_ms=statistics.fmean(active), worst_ms=max(active),
                            script_ms=statistics.fmean(int(row[script]) for row in replay[1801:]) / 1_000_000,
                            p99_ms=statistics.quantiles(active, n=100)[-1],
                            ticks_ge_200ms=sum(ms >= 200 for ms in active),
                            worst_tick=worst_tick, overall_ms=statistics.fmean(run),
                            overall_worst_ms=max(run), overall_worst_tick=run.index(max(run))))
        if detailed:
            # Counters may overlap. Keep the original per-tick CSV in timing.log.
            results[-1]["worst_counters_ms"] = {
                name: int(value) / 1_000_000 for name, value in zip(columns, replay[worst_tick])
                if name in counters
            }
    return results


def compare(revision, spread, empty=False):
    detailed = STALL_PROBE and spread == 1
    directory = ROOT / (f"{revision}-{spread}" + ("-empty" if empty else ""))
    prepare(directory, QUALITY, diagnostic=True, decay=True)
    mods = directory / "mods"
    if revision != "current":
        source = "baseline" if revision == BASELINE else "s2"
        shutil.copyfile(Path(source) / "dist" / PACKAGE, mods / PACKAGE)
    fixture = mods / f"{DIAGNOSTIC}_1.0.0"
    shutil.copytree("tests/workload", fixture, dirs_exist_ok=True)
    # In the batch map every first visit fits before tick 600, and no second
    # visit is due yet. Keep the server save separate from all timing runs.
    checkpoint = 600 if PAIR in ("s7-flat", "pre-s7") and COUNT == 1000 and spread == 1 else None
    (fixture / "workload.lua").write_text(
        f"return {{count={COUNT}, spread={spread}, finish={FINISH}, "
        f"checkpoint={checkpoint or 'nil'}, empty={str(empty).lower()}}}\n")
    save = str(directory / "map.zip")
    run(directory, "setup", "--create", save, "--map-gen-seed", "12345")
    benchmark = ["--benchmark", save, "--benchmark-ticks", str(FINISH + 1)]
    observed = run(directory, "observe", "--instrument-mod", DIAGNOSTIC, *benchmark)
    snapshots = [json.loads(line.split("[S5] snapshot ")[1]) for line in observed if "[S5] snapshot " in line]
    if [s["tick"] for s in snapshots] != [2402, 5400, 9000, FINISH]:
        raise SystemExit("Missing scheduler observations")
    final = snapshots[-1]
    if final["scans"] + final["power_only"] != final["visits"]:
        raise SystemExit("Inconsistent scheduler work totals")
    final["overdue_after_restore"] = final["overdue"] - snapshots[2]["overdue"]
    timed = run(directory, "timing", *benchmark, "--benchmark-runs", str(REPEATS),
                "--benchmark-verbose", "all" if detailed else "wholeUpdate,scriptUpdate")
    if sum("[S5] complete" in line for line in timed) != REPEATS:
        raise SystemExit("Incomplete timing run")
    record = dict(profile=PROFILE, quality=QUALITY, count=COUNT, revision=revision, spread=spread,
                  empty=empty, snapshots=snapshots, timing=timings(timed, detailed))
    if checkpoint:
        path = Path(save)
        before = path.stat().st_mtime_ns
        save_checkpoint(directory, path, f"[S7] checkpoint tick={checkpoint} buildings={COUNT}")
        if path.stat().st_mtime_ns == before:
            raise SystemExit("Server did not replace the initial map with the populated save")
        with ZipFile(path) as archive:
            record["checkpoint"] = dict(tick=checkpoint, zip_bytes=path.stat().st_size,
                                        unpacked_bytes=sum(entry.file_size for entry in archive.infolist()))
        print("S7_SAVE", revision, json.dumps(record["checkpoint"]), flush=True)
    (directory / "results.json").write_text(json.dumps(record, indent=2))
    print("S5_RESULT " + json.dumps(record, separators=(",", ":")), flush=True)


if __name__ == "__main__":
    # Reverse the order for the second pair to spread first-run effects.
    for spread, versions in [(1, (BASELINE, CANDIDATE)), (1800, (CANDIDATE, BASELINE))]:
        for revision in versions:
            compare(revision, spread)
    if STALL_PROBE:
        for revision in ("current", BASELINE):
            compare(revision, 1, empty=True)
