#!/usr/bin/python3
"""Summarise coverage.sh's reports: totals per area, and the functions no test runs."""
import json
import sys
from collections import defaultdict
from pathlib import Path

report = Path(sys.argv[1])


def load(name):
    return json.loads((report / f"{name}.json").read_text())["files"]


areas = defaultdict(lambda: defaultdict(lambda: [0, 0]))
for part in ("unit", "gui", "all"):
    for f in load(part):
        parts = f["file"].split("/")
        area = parts[1] if len(parts) > 2 else "(top level)"
        for line in f["lines"]:
            if line.get("gcovr/noncode"):
                continue
            for key in (area, "TOTAL"):
                areas[key][part][0] += line["count"] > 0
                areas[key][part][1] += 1

print(f"{'area':22} {'lines':>7} {'unit':>6} {'gui':>6} {'all':>6}")
for area, p in sorted(areas.items(), key=lambda a: (a[0] == "TOTAL", -a[1]["all"][1])):
    pct = [100 * hit / total if total else 0 for hit, total in (p[k] for k in ("unit", "gui", "all"))]
    print(f"{area:22} {p['all'][1]:7} " + " ".join(f"{x:5.1f}%" for x in pct))

# A header's function appears once per file that includes it: run anywhere counts as run
functions = {}
for f in load("all"):
    for fn in f.get("functions", []):
        key = (f["file"], fn.get("demangled_name") or fn["name"])
        functions[key] = functions.get(key, 0) + fn["execution_count"]
never = sorted(k for k, n in functions.items() if not n)
(report / "functions.txt").write_text("".join(f"{file}\t{name}\n" for file, name in never))
print(f"\nfunctions never run: {len(never)} of {len(functions)} (listed in functions.txt)")
