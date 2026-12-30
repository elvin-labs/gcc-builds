#!/usr/bin/env python3
"""Puts the results of all parts of GCC's test suite together.

    report.py RESULTS [sample]

RESULTS holds one directory per job, COMPILER_ARCH_NAME, with the files of
run.sh. Prints the counts per compiler, architecture and mode, and every
unexpected result with the places it happened in. Fails if a part is missing
or didn't finish, not if tests failed: that is for the reader to judge. With
"sample", missing parts are fine.
"""
import collections, json, pathlib, sys

bad_kinds = ("FAIL", "XPASS", "UNRESOLVED", "ERROR", "WARNING", "KPASS")
kinds = ("PASS", "FAIL", "XFAIL", "XPASS", "UNRESOLVED", "UNSUPPORTED", "UNTESTED", "ERROR", "WARNING")
counts = collections.defaultdict(collections.Counter)
parts = collections.defaultdict(dict)
bad = collections.defaultdict(set)
problems = []

for info_file in sorted(pathlib.Path(sys.argv[1]).glob("*/*.json")):
    info = json.loads(info_file.read_text())
    compiler, arch = info_file.parent.name.split("_")[:2]
    mode = "static" if "-static" in info["board"] else "normal"
    where = (compiler, arch, mode, info["tool"])
    parts[where][info["part"]] = info
    if info["status"]:
        problems.append(f"{' '.join(where)}, part {info['part']}: stopped early, status {info['status']}")
    for line in info_file.with_suffix(".sum").read_text(errors="replace").splitlines():
        kind, colon, test = line.partition(": ")
        if colon and kind in kinds:
            counts[where][kind] += 1
            if kind in bad_kinds:
                bad[info["tool"], kind, test].add(" ".join(where[:3]))

print("| Compiler | Machine | Programs | Tests | Passed | Failed as expected | **Unexpected** | Not supported | Machine hours |")
print("|---|---|---|---|---|---|---|---|---|")
for where, found in sorted(parts.items()):
    total = next(iter(found.values()))["parts"]
    # Groups are dealt out in turn, so all parts have the same number or one less.
    groups = [found[n]["groups"] for n in sorted(found)]
    if "sample" not in sys.argv[2:] and (sorted(found) != list(range(total)) or groups != sorted(groups, reverse=True) or groups[0] - groups[-1] > 1):
        problems.append(f"{' '.join(where)}: parts {sorted(found)} of {total} with {groups} groups of tests")
    c = counts[where]
    compiler, arch, mode, tool = where
    unexpected = sum(c[k] for k in bad_kinds)
    hours = sum(i["seconds"] for i in found.values()) / 3600
    print(f"| {compiler} | {arch} | {mode} | {tool} | {c['PASS']:,} | {c['XFAIL']:,} | **{unexpected:,}** | {c['UNSUPPORTED'] + c['UNTESTED']:,} | {hours:.1f} |")

print(f"\n{len(bad)} different unexpected results\n")
print("```")
for (tool, kind, test), where in sorted(bad.items()):
    print(f"{kind}: {tool}: {test}\n    {len(where)}: {', '.join(sorted(where))}")
print("```")
for problem in problems:
    print("\nINCOMPLETE:", problem)
sys.exit(bool(problems))
