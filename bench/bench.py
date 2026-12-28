#!/usr/bin/env python3
"""Compares this package's GCC with the system's g++ on one machine.

    bench.py compile|link|run RESULTS.json [seconds]

Every round runs every variant once, in a new random order, so that a slow
moment of the machine hits all of them alike. Reported are medians: CPU time
(user + system) and wall time in milliseconds.

/pkg       the package
/linkers   mold/ld.mold and lld/ld.lld, one directory each
"""
import ctypes, json, os, pathlib, random, resource, shutil, statistics, subprocess, sys, time

here = pathlib.Path(__file__).resolve().parent
work = pathlib.Path("/tmp/bench")
programs = sorted((here / "programs").iterdir())
flags = {".c": ["-O2", "-std=gnu17"], ".cpp": ["-O2", "-std=gnu++20"]}
system = {".c": "/usr/bin/gcc", ".cpp": "/usr/bin/g++"}
ours = {".c": "/pkg/bin/gcc", ".cpp": "/pkg/bin/g++"}
linkers = {
    "ld": [],
    "mold": ["-fuse-ld=mold", "-B/linkers/mold"],
    "mold 1 thread": ["-fuse-ld=mold", "-B/linkers/mold", "-Wl,--thread-count=1"],
    "lld": ["-fuse-ld=lld", "-B/linkers/lld"],
    "lld 1 thread": ["-fuse-ld=lld", "-B/linkers/lld", "-Wl,--threads=1"],
}


def cpu_of_children():
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    return usage.ru_utime + usage.ru_stime


def run(command):
    """Runs command and returns (cpu ms, wall ms).

    The CPU time includes processes the command leaves behind: mold does its
    work in one, and exits before that has ended.
    """
    before, start = cpu_of_children(), time.perf_counter()
    process = subprocess.Popen([str(c) for c in command], stdout=subprocess.DEVNULL)
    _, status = os.waitpid(process.pid, 0)
    wall = time.perf_counter() - start
    process.returncode = os.waitstatus_to_exitcode(status)
    if process.returncode:
        sys.exit(f"exit {process.returncode}: {' '.join(map(str, command))}")
    while True:
        try:
            os.wait()
        except ChildProcessError:
            break
    return (cpu_of_children() - before) * 1000, wall * 1000


def precompiled(compiler, name):
    """Precompiles bits/stdc++.h into a directory to pass with -I."""
    directory = work / f"pch-{name}"
    (directory / "bits").mkdir(parents=True)
    text = subprocess.run([compiler, "-x", "c++", "-E", "-"], input="#include <bits/stdc++.h>\n",
                          capture_output=True, text=True, check=True).stdout
    header = next(line.split('"')[1] for line in text.splitlines() if line.startswith("# ") and "bits/stdc++.h" in line)
    run([compiler, *flags[".cpp"], "-x", "c++-header", header, "-o", directory / "bits/stdc++.h.gch"])
    shutil.copy(header, directory / "bits/stdc++.h")
    return directory


def uses_stdcpp(program):
    return "bits/stdc++.h" in program.read_text()


def compile_cases():
    """Source to object file, and the full command from source to program."""
    pch = {"system": precompiled(system[".cpp"], "system"), "ours": precompiled(ours[".cpp"], "ours")}
    for program in programs:
        kind = program.suffix
        for name, compiler in (("system", system[kind]), ("ours", ours[kind])):
            for cached in (False, True):
                if cached and not uses_stdcpp(program):
                    continue
                include = [f"-I{pch[name]}"] if cached else []
                suffix = "+pch" if cached else ""
                base = [compiler, *flags[kind], *include]
                yield program.name, f"object {name}{suffix}", [*base, "-c", program, "-o", work / "o.o"]
                full = [*base, program, "-o", work / "o", "-lm"]
                if name == "system":
                    yield program.name, f"program system{suffix}", full
                else:
                    for linker in ("mold 1 thread",):
                        yield program.name, f"program ours static {linker}{suffix}", [*full, "-static", *linkers[linker]]


def link_cases():
    for program in programs:
        kind = program.suffix
        for name, compiler in (("system", system[kind]), ("ours", ours[kind])):
            obj = work / f"{program.name}.{name}.o"
            run([compiler, *flags[kind], "-c", program, "-o", obj])
            base = [compiler, obj, "-o", work / "l", "-lm"]
            if name == "system":
                yield program.name, "system shared ld", base
                yield program.name, "system static ld", [*base, "-static"]
            else:
                for linker, options in linkers.items():
                    yield program.name, f"ours static {linker}", [*base, "-static", *options]


def run_cases():
    for program in programs:
        kind = program.suffix
        outputs = {}
        for name, command in (
            ("system shared", [system[kind]]),
            ("system static", [system[kind], "-static"]),
            ("ours static ld", [ours[kind], "-static"]),
            ("ours static mold", [ours[kind], "-static", *linkers["mold"]]),
        ):
            binary = work / f"{program.name}.{name.replace(' ', '-')}"
            run([*command, *flags[kind], program, "-o", binary, "-lm"])
            outputs[name] = subprocess.run([binary], capture_output=True, check=True).stdout
            sizes[f"{program.name} {name}"] = binary.stat().st_size
            yield program.name, name, [binary]
        if len(set(outputs.values())) != 1:
            different.append(program.name)


PR_SET_CHILD_SUBREAPER = 36  # processes left behind become our children
if ctypes.CDLL(None).prctl(PR_SET_CHILD_SUBREAPER, 1, 0, 0, 0):
    sys.exit("prctl failed")

what, result_file = sys.argv[1], sys.argv[2]
seconds = float(sys.argv[3]) if len(sys.argv) > 3 else {"compile": 900, "link": 120, "run": 300}[what]
shutil.rmtree(work, ignore_errors=True)
work.mkdir()
sizes, different = {}, []
cases = list({"compile": compile_cases, "link": link_cases, "run": run_cases}[what]())
for case in cases:  # once unmeasured: fills the file cache
    run(case[2])
samples = {case[:2]: [] for case in cases}
end = time.monotonic() + seconds
rounds = 0
while rounds < 2 or time.monotonic() < end:
    random.shuffle(cases)
    for program, variant, command in cases:
        samples[program, variant].append(run(command))
    rounds += 1

result = {"what": what, "rounds": rounds, "different_output": different, "sizes": sizes, "median": {}, "spread": {}}
for (program, variant), values in sorted(samples.items()):
    cpu, wall = zip(*values)
    result["median"].setdefault(program, {})[variant] = [round(statistics.median(v), 2) for v in (cpu, wall)]
    quarter = statistics.quantiles(cpu, n=4)
    result["spread"].setdefault(program, {})[variant] = round((quarter[2] - quarter[0]) / max(statistics.median(cpu), 1e-9), 3)
pathlib.Path(result_file).write_text(json.dumps(result, indent=1) + "\n")

for column, title in ((0, "CPU ms"), (1, "wall ms")):
    print(f"\n### {what}: {title}, median of {rounds} rounds\n")
    for header in sorted({tuple(sorted(v)) for v in result["median"].values()}, key=len):
        print("| program | " + " | ".join(header) + " |\n|" + "---|" * (len(header) + 1))
        for program, variants in result["median"].items():
            if tuple(sorted(variants)) == header:
                print(f"| {program} | " + " | ".join(f"{variants[v][column]:.1f}" for v in header) + " |")
        print()
if different:
    print("different output:", ", ".join(different))
