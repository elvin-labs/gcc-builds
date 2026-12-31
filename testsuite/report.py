#!/usr/bin/env python3
"""Puts the results of all parts of GCC's test suite together.

    report.py RESULTS [sample]

RESULTS holds one directory per job, COMPILER_ARCH_NAME, with the files of
run.sh. Prints the counts per compiler, architecture and mode, and every
unexpected result with the places it happened in, first those that known.txt
doesn't explain. Fails if there are any of these, if a part is missing or didn't
finish, or if two parts ran the same test. With "sample", missing parts are fine.
"""
import collections, json, pathlib, re, sys

bad_kinds = ("FAIL", "XPASS", "UNRESOLVED", "ERROR", "WARNING", "KPASS")
kinds = ("PASS", "FAIL", "XFAIL", "XPASS", "UNRESOLVED", "UNSUPPORTED", "UNTESTED", "ERROR", "WARNING")
counts = collections.defaultdict(collections.Counter)
parts = collections.defaultdict(dict)
bad = collections.defaultdict(set)
problems = []
known = []  # (reason, pattern)
for line in pathlib.Path(__file__).with_name("known.txt").read_text().splitlines():
    if line.startswith("= "):
        reason = line[2:]
    elif line and not line.startswith("#"):
        known.append((reason, re.compile(line)))


def explain(where, test):
    return next((reason for reason, pattern in known if pattern.search(f"{where}: {test}")), None)


for info_file in sorted(pathlib.Path(sys.argv[1]).glob("*/*.json")):
    info = json.loads(info_file.read_text())
    compiler, arch = info_file.parent.name.split("_")[:2]
    mode = "static" if "-static" in info["board"] else "normal"
    where = (compiler, arch, mode, info["tool"])
    parts[where][info["part"]] = info
    if info["status"]:
        problems.append(f"{' '.join(where)}, part {info['part']}: stopped early, status {info['status']}")
    if len(parts[where]) == 1:
        elsewhere = set()
    here = set()
    for line in info_file.with_suffix(".sum").read_text(errors="replace").splitlines():
        kind, colon, test = line.partition(": ")
        if colon and kind in kinds:
            here.add(test)
            counts[where][kind] += 1
            if kind in bad_kinds:
                reason = explain(" ".join(where), test)
                counts[where]["known" if reason else "new"] += 1
                bad[reason or "", info["tool"], kind, test].add(" ".join(where[:3]))
    # Then the parts didn't share the tests out alike, and others ran nowhere.
    if twice := here & elsewhere:
        problems.append(f"{' '.join(where)}, part {info['part']}: {len(twice)} results that another part has too, such as {min(twice)}")
    elsewhere |= here

print("| Compiler | Machine | Programs | Tests | Passed | Failed as expected | Explained | **Unexplained** | Not supported | Machine hours |")
print("|---|---|---|---|---|---|---|---|---|---|")
for where, found in sorted(parts.items()):
    total = next(iter(found.values()))["parts"]
    # Groups are dealt out in turn, so all parts have the same number or one less.
    groups = [found[n]["groups"] for n in sorted(found)]
    if "sample" not in sys.argv[2:] and (sorted(found) != list(range(total)) or groups != sorted(groups, reverse=True) or groups[0] - groups[-1] > 1):
        problems.append(f"{' '.join(where)}: parts {sorted(found)} of {total} with {groups} groups of tests")
    c = counts[where]
    compiler, arch, mode, tool = where
    hours = sum(i["seconds"] for i in found.values()) / 3600
    print(f"| {compiler} | {arch} | {mode} | {tool} | {c['PASS']:,} | {c['XFAIL']:,} | {c['known']:,} | **{c['new']:,}** | {c['UNSUPPORTED'] + c['UNTESTED']:,} | {hours:.1f} |")

for reason in sorted({key[0] for key in bad}):
    found = sorted((key[1:], where) for key, where in bad.items() if key[0] == reason)
    print(f"\n## {reason or 'Not explained'}: {len(found)} different results\n\n```")
    for (tool, kind, test), where in found:
        print(f"{kind}: {tool}: {test}\n    {len(where)}: {', '.join(sorted(where))}")
    print("```")
if any(not key[0] for key in bad):
    problems.append("failures that known.txt doesn't explain")
for problem in problems:
    print("\nPROBLEM:", problem)
sys.exit(bool(problems))
