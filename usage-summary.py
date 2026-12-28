#!/usr/bin/python3
"""Usage coverage: which menu actions, effects and compositions the GUI tests used, of all Kdenlive offers."""
import sys
from pathlib import Path

report = Path(sys.argv[1])
seen = {"have": {}, "used": {}}
for line in (report / "usage.tsv").read_text(errors="replace").splitlines():
    fields = line.split("\t")
    if len(fields) == 3 and fields[0] in seen:
        seen[fields[0]].setdefault(fields[1], set()).add(fields[2])

unused = []
for kind, offered in sorted(seen["have"].items()):
    used = offered & seen["used"].get(kind, set())
    print(f"{kind + 's':14} {len(used):4} of {len(offered):4} used ({100 * len(used) / len(offered):.1f}%)")
    unused += [f"{kind}\t{name}\n" for name in sorted(offered - used)]
(report / "unused.txt").write_text("".join(unused))
