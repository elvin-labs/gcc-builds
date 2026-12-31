#!/usr/bin/env bash
# Runs one part of GCC's own test suite on the finished package.
# Usage: run.sh TOOL PART PARTS [BOARD]
#   TOOL   gcc, g++, libstdc++, libgomp, libatomic or libitm
#   PART   which part to run, from 0 to PARTS - 1
#   BOARD  DejaGnu's target board: unix, or unix/-static for static programs
#
# /pkg  the package        /src  GCC's source of the same version
# /out  gets TOOL.sum (one line per test), TOOL.log and TOOL.json (what ran)
#
# DEADLINE (seconds since 1970) stops the tests early; the results until then
# are kept, and the script fails.
set -euo pipefail
tool=$1 part=$2 parts=$3 board=${4:-unix}
jobs=${JOBS:-$(nproc)}
triplet=$(/pkg/bin/gcc -dumpmachine)
# The full name, as GCC's own build passes it on: many tests look for
# *-*-linux*, which x86_64-linux-gnu isn't.
machine=$(/src/config.sub "$triplet")

# Unless told to link statically, the tests link programs to the package's C
# library, which is newer than Debian's. So it has to be the container's too.
# One process moves all the files: between them nothing else could start.
if [ "$(id -u)" = 0 ]; then
  lib=/usr/lib/$triplet
  mkdir "$lib/new"
  cp -L /pkg/sysroot/lib64/*.so* "$(/pkg/bin/gcc -print-file-name=libgcc_s.so.1)" "$lib/new/"
  loader=$(basename "$(echo /pkg/sysroot/lib*/ld-linux-*.so.*)")
  [ -e "$lib/new/$loader" ] || cp -L /pkg/sysroot/lib/"$loader" "$lib/new/"
  [ "$(readlink -f "/lib64/$loader" || true)" = "$lib/$loader" ] ||
    [ "$(readlink -f "/lib/$loader" || true)" = "$lib/$loader" ]
  mv -f -t "$lib" "$lib"/new/*
  # Where this C library looks for its conversion tables (iconv).
  mkdir -p /usr/lib64 && ln -s "$lib/gconv" /usr/lib64/gconv
  # It crashes if they are of another version.
  echo ok | iconv -f ISO-8859-1 -t ISO-8859-15 >/dev/null
  mkdir -p /work && chown tester:tester /work /out
  # Some tests ask this file of GCC's build folder what the assembler and the
  # linker can do. Ours can do all of it; if not, those tests would fail.
  grep -A25 'auto-host.h' /src/gcc/testsuite/lib/target-supports.exp |
    grep -oE '\b(HAVE|ENABLE)_[A-Z0-9_]+ == 0' | sed 's/^/#define /; s/ == 0/ 1/' | sort -u >/auto-host.h
  # Some tests check that a file can't be read, which root always can.
  exec setpriv --reuid tester --regid tester --init-groups "$0" "$@"
fi

export PATH="/pkg/bin:$PATH" HOME=/work USER=tester LC_ALL=C
cmp /pkg/sysroot/lib64/libc.so.6 "/usr/lib/$triplet/libc.so.6"

case $tool in
gcc | g++) tests=/src/gcc/testsuite ;;
*) tests=/src/${tool/libstdc++/libstdc++-v3}/testsuite ;;
esac

# The processes share the tests through a folder of marker files: whoever
# creates file N first runs the Nth group of ten. The files of the other parts
# are here already, so no process of this part takes them.
mkdir "/work/$tool-parallel"
export GCC_RUNTEST_PARALLELIZE_DIR=/work/$tool-parallel
groups=20000 # more than any of the tools has
for ((n = 0; n < groups; n++)); do
  ((n % parts == part)) || echo "$GCC_RUNTEST_PARALLELIZE_DIR/$n"
done | xargs -r touch

# What the build of libgomp would say about offloading to graphics cards.
cat >/work/libgomp-test-support.exp <<'END'
set offload_plugins ""
set offload_targets ""
set offload_additional_options ""
set offload_additional_lib_paths ""
END

# For libgomp's affinity tests, from the same place.
mkdir /work/include
echo '#define HAVE_PTHREAD_AFFINITY_NP 1' >/work/include/config.h

# glibc warns when a static program uses a function like dlopen, and the tests
# take that for a failure. The linker's --no-warnings would hide its errors too.
case $board in
*-static*)
  mkdir /work/ld
  cat >/work/ld/ld <<'END'
#!/usr/bin/perl
# Runs the real linker and leaves out glibc's warning, with the line before it
# that names the function.
pipe(my $messages, my $to) or die;
my $pid = fork() // die;
if (!$pid) { open(STDERR, ">&", $to); exec "LINKER", @ARGV or exit 127 }
close $to;
my $where = "";
while (<$messages>) {
  if (/: in function `.*':$/) { print STDERR $where; $where = $_; next }
  if (/: warning: Using '.*' in statically linked applications requires at runtime the shared libraries/) { $where = ""; next }
  print STDERR $where, $_;
  $where = "";
}
print STDERR $where;
waitpid($pid, 0);
exit($? >> 8 || $? & 127);
END
  sed -i "s#LINKER#$(/pkg/bin/gcc -print-prog-name=ld)#" /work/ld/ld
  chmod +x /work/ld/ld
  export COMPILER_PATH=/work/ld
  [ "$(/pkg/bin/gcc -print-prog-name=ld)" = /work/ld/ld ]
  ;;
esac

[ "$tool" != libgomp ] || export CPATH=/work/include
# As GCC's own build does: functions a test only declares may stay undefined.
[ "$tool" != libstdc++ ] || export CXXFLAGS="-g -O2 -ffunction-sections -fdata-sections -Wl,--gc-sections"

pids=()
for ((n = 1; n <= jobs; n++)); do
  mkdir "/work/$n"
  # The parts agree on who runs what by counting the tests, so all have to see
  # them in the same order. GCC doesn't sort all of its lists, and the order of
  # a folder's files can differ between two machines.
  cat >"/work/$n/site.exp" <<END
if {[info commands unsorted_glob] eq ""} {
  rename glob unsorted_glob
  proc glob args { lsort [unsorted_glob {*}\$args] }
}
set tmpdir "/work/$n"
set objdir "/work/$n"
set srcdir "$tests"
set build_triplet $machine
set host_triplet $machine
set target_triplet $machine
set target_alias $triplet
set CFLAGS ""
set CXXFLAGS ""
set HOSTCC "/pkg/bin/gcc"
set HOSTCXX "/pkg/bin/g++"
set HOSTCFLAGS ""
set HOSTCXXFLAGS ""
set GCC_UNDER_TEST "/pkg/bin/gcc"
set GXX_UNDER_TEST "/pkg/bin/g++"
set HAVE_LIBSTDCXX_V3 1
set FLOCK flock
set libiconv ""
END
  (cd "/work/$n" && exec timeout -k 60 $((${DEADLINE:-$(date +%s) + 86400} - $(date +%s))) \
    runtest --tool "$tool" --target_board="$board" >/dev/null 2>run.err) &
  pids+=($!)
done
status=0
for pid in "${pids[@]}"; do
  wait "$pid" || { code=$?; [ $code = 1 ] || status=$code; } # 1: a test failed
done
cat /work/*/run.err >&2
done_groups=$(find "$GCC_RUNTEST_PARALLELIZE_DIR" -type f | wc -l)
done_groups=$((done_groups - groups + (groups - part + parts - 1) / parts))
[ ! -e "$GCC_RUNTEST_PARALLELIZE_DIR/$groups" ] || { echo "too many groups" >&2; exit 1; }

/src/contrib/dg-extract-results.sh /work/[0-9]*/"$tool".sum >"/out/$tool.sum"
/src/contrib/dg-extract-results.sh -L /work/[0-9]*/"$tool".log >"/out/$tool.log"
cat >"/out/$tool.json" <<END
{"tool": "$tool", "part": $part, "parts": $parts, "board": "$board",
 "groups": $done_groups, "seconds": $SECONDS, "processes": $jobs, "status": $status}
END
sed -n '/=== .* Summary ===/,$p' "/out/$tool.sum"
cat "/out/$tool.json"
exit $status
