#!/usr/bin/env python3
"""Turn the per-version results of lmsc-ci.sh into a Markdown report.

Usage: lmsc-summary.py <results dir>   (reads timings-*.csv and meta-*.txt, prints Markdown)
"""
import csv
import glob
import os
import statistics
import sys
from collections import defaultdict


def version_key(v):
    return tuple(int(p) for p in v.split("."))


def fmt(values):
    if not values:
        return "n/a"
    return "%.2f (%.2f-%.2f)" % (statistics.mean(values), min(values), max(values))


def main():
    root = sys.argv[1]
    data = defaultdict(lambda: defaultdict(list))   # version -> metric -> [seconds], in round order
    by_round = defaultdict(lambda: defaultdict(dict))   # version -> metric -> {round: seconds}
    for path in glob.glob(os.path.join(root, "**", "timings-*.csv"), recursive=True):
        for row in csv.reader(open(path, encoding="utf-8")):
            if len(row) == 4:
                by_round[row[0]][row[1]][int(row[2])] = float(row[3])
    for v, metrics in by_round.items():
        for metric, rows in metrics.items():
            data[v][metric] = [rows[r] for r in sorted(rows)]
    meta = {}
    for path in glob.glob(os.path.join(root, "**", "meta-*.txt"), recursive=True):
        meta[os.path.basename(path)[5:-4]] = open(path, encoding="utf-8").read().strip().splitlines()

    versions = sorted(data, key=version_key)
    if not versions:
        print("No results were found.")
        return 1

    rounds = max(len(m.get("iarbuild", [])) for m in data.values())

    def meta_value(v, key):
        for line in meta.get(v, []):
            if line.startswith(key + ": "):
                return line[len(key) + 2:]
        return "n/a"

    first = versions[0]
    print("## Performance benchmark: build time by LMSC Tools version")
    print()
    print("This is a performance benchmark, not a functional test. It measures how long clean builds of the same")
    print("sources take with each LMSC Tools version. Shorter is faster.")
    print()
    print("| | |")
    print("|---|---|")
    print("| Source | 78 files (FreeRTOS-Kernel, coreMQTT, coreJSON, backoffAlgorithm, coreHTTP, coreSNTP, corePKCS11 core, FreeRTOS-Plus-TCP, AWS IoT SDKs, `examples/iar-cmake/main.c`). List: `examples/iar-cmake/README.md` |")
    print("| CMake project | `examples/iar-cmake`, preset `default` (Ninja, Debug, 2 jobs), `iccarm` / `iasmarm` through `iccarm.cmake` |")
    print("| EWARM project | `examples/iar-ewarm/lts_iar.ewp`, `iarbuild lts_iar.ewp -build Debug -parallel 2` |")
    print("| OS | %s |" % meta_value(first, "os"))
    print("| Compiler | %s |" % meta_value(first, "iccarm"))
    print("| Build tools | %s; %s |" % (meta_value(first, "cmake"), meta_value(first, "iarbuild")))
    print()
    print("Each LMSC Tools version runs in its own job and a new container. On GitHub-hosted runners every job is also a new VM, so the machine can differ between versions:")
    print()
    print("| LMSC Tools | Daemon | Runner | CPU |")
    print("|---|---|---|---|")
    for v in versions:
        print("| %s | %s | %s | %s |" % (v, meta_value(v, "installed").split(", ")[-1], meta_value(v, "runner"), meta_value(v, "cpu")))
    print()
    print("Seconds per clean build, **with the license daemon already running**: average (min-max) over %d rounds." % rounds)
    print("The daemon is started and warmed up in its own step before any timing starts.")
    print()
    print("| LMSC Tools | CMake configure | CMake build | CMake total | iarbuild (EWARM project) |")
    print("|---|---:|---:|---:|---:|")
    for v in versions:
        m = data[v]
        total = [a + b for a, b in zip(m.get("cmake_configure", []), m.get("cmake_build", []))]
        print("| %s | %s | %s | %s | %s |" % (v, fmt(m.get("cmake_configure", [])), fmt(m.get("cmake_build", [])),
                                               fmt(total), fmt(m.get("iarbuild", []))))
    print()
    print("### Each round")
    print()
    print("Seconds for every round, in the order they ran. CMake total is configure plus build.")
    print()
    cols = list(range(1, rounds + 1))
    for title, getter in (
        ("CMake total", lambda v: {r: by_round[v]["cmake_configure"].get(r, 0) + by_round[v]["cmake_build"][r]
                                   for r in by_round[v]["cmake_build"]}),
        ("iarbuild (EWARM project)", lambda v: by_round[v]["iarbuild"]),
    ):
        print("**%s**" % title)
        print()
        print("| LMSC Tools | " + " | ".join("Round %d" % r for r in cols) + " |")
        print("|---|" + "---:|" * len(cols))
        for v in versions:
            vals = getter(v)
            print("| %s | " % v + " | ".join("%.2f" % vals[r] if r in vals else "n/a" for r in cols) + " |")
        print()
    print("### Daemon start (first compile after the daemon starts)")
    print()
    print("One measurement per version. It includes the license check and depends on the license")
    print("server and on licenses still held by earlier runs, so do not read small differences into it.")
    print()
    print("| LMSC Tools | First compile (s) |")
    print("|---|---:|")
    for v in versions:
        s = data[v].get("daemon_startup", [])
        print("| %s | %s |" % (v, "%.2f" % s[0] if s else "n/a"))
    print()
    print("### What ran")
    print()
    print("```")
    for v in versions:
        for line in meta.get(v, []):
            print("%s: %s" % (v, line))
    print("```")
    bad = [v for v in versions if any("changed" in l or "replaced" in l or "not running" in l or "several" in l for l in meta.get(v, []))]
    if bad:
        print()
        print("> The daemon changed while timing %s. Those timings include a daemon start." % ", ".join(bad))
    return 0


if __name__ == "__main__":
    sys.exit(main())
