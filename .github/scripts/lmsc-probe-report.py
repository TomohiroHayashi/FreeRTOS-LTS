#!/usr/bin/env python3
"""Turn the probe results of lmsc-probe.sh into a Markdown report.

Usage: lmsc-probe-report.py <results dir>   (reads probe-*.csv and probe-*.txt)
"""
import csv
import glob
import os
import sys
from collections import defaultdict


def vkey(v):
    return tuple(int(p) for p in v.split("."))


def main():
    root = sys.argv[1]
    table = defaultdict(lambda: defaultdict(dict))   # scenario -> label -> version -> seconds
    order = defaultdict(list)                        # scenario -> labels in the order they ran
    for path in sorted(glob.glob(os.path.join(root, "**", "probe-*.csv"), recursive=True)):
        for row in csv.reader(open(path, encoding="utf-8")):
            if len(row) != 4:
                continue
            scenario, version, label, seconds = row
            if label not in order[scenario]:
                order[scenario].append(label)
            table[scenario][label][version] = float(seconds)
    if not table:
        print("No probe results were found.")
        return 1

    print("## LMSC license probe: when does the next build wait?")
    print()
    print("This is a diagnostic run, not a benchmark. It looks for the event that makes the LMSC daemon")
    print("check the license again, and for the time that check takes. Seconds per step.")
    for scenario, title, col in (
        ("discover", "Daemon and state scenarios (one column per LMSC Tools version)", "LMSC Tools"),
        ("upgrade", "Upgrade scenario (installed over 1.13; the column is the version installed second)", "Upgrade to"),
    ):
        if scenario not in table:
            continue
        versions = sorted({v for lab in table[scenario].values() for v in lab}, key=vkey)
        print()
        print("### " + title)
        print()
        print("| Step | " + " | ".join("%s %s" % (col, v) for v in versions) + " |")
        print("|---|" + "---:|" * len(versions))
        for label in order[scenario]:
            cells = []
            for v in versions:
                s = table[scenario][label].get(v)
                cells.append("n/a" if s is None else ("**%.2f**" % s if s >= 5 else "%.2f" % s))
            print("| %s | %s |" % (label, " | ".join(cells)))
        print()
        print("A value in bold is 5 s or more.")

    print()
    print("### Log of each job")
    for path in sorted(glob.glob(os.path.join(root, "**", "probe-*.txt"), recursive=True)):
        print()
        print("<details><summary>%s</summary>" % os.path.basename(path))
        print()
        print("```")
        print(open(path, encoding="utf-8").read().rstrip())
        print("```")
        print()
        print("</details>")
    return 0


if __name__ == "__main__":
    sys.exit(main())
