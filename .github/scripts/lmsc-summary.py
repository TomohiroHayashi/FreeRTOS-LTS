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
    return "%.1f (%.1f-%.1f)" % (statistics.mean(values), min(values), max(values))


def main():
    root = sys.argv[1]
    data = defaultdict(lambda: defaultdict(list))   # version -> metric -> [seconds]
    for path in glob.glob(os.path.join(root, "**", "timings-*.csv"), recursive=True):
        for row in csv.reader(open(path, encoding="utf-8")):
            if len(row) == 4:
                data[row[0]][row[1]].append(float(row[3]))
    meta = {}
    for path in glob.glob(os.path.join(root, "**", "meta-*.txt"), recursive=True):
        meta[os.path.basename(path)[5:-4]] = open(path, encoding="utf-8").read().strip().splitlines()

    versions = sorted(data, key=version_key)
    if not versions:
        print("No results were found.")
        return 1

    rounds = max(len(m.get("iarbuild", [])) for m in data.values())
    print("## Build time by LMSC Tools version")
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
    print("### Daemon start (first compile after the daemon starts)")
    print()
    print("One measurement per version. It includes the license check and depends on the license")
    print("server and on licenses still held by earlier runs, so do not read small differences into it.")
    print()
    print("| LMSC Tools | First compile (s) |")
    print("|---|---:|")
    for v in versions:
        s = data[v].get("daemon_startup", [])
        print("| %s | %s |" % (v, "%.1f" % s[0] if s else "n/a"))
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
