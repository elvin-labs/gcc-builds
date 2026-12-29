#!/bin/sh
# Compiles the test programs with the package and runs them.
# Usage: programs.sh /pkg OUTDIR [more g++ options]
set -eu
pkg=$1
out=$2
shift 2
here=$(cd "$(dirname "$0")" && pwd)
export PATH="$pkg/bin:$PATH"
mkdir -p "$out"

gcc -O2 -std=gnu17 -static "$@" -o "$out/features_c" "$here/features.c" -lm
g++ -O2 -std=gnu++20 -static "$@" -o "$out/features_cpp" "$here/features.cpp"
g++ -O2 -std=gnu++20 -static-pie -fPIE "$@" -o "$out/features_pie" "$here/features.cpp"
g++ -O2 -std=gnu++23 -static -fopenmp "$@" -o "$out/features_cpp23" "$here/features23.cpp"
g++ -O2 -std=gnu++20 -shared -fPIC "$@" -o "$out/library.so" "$here/features.cpp"
echo "compiled"
"$here/run.sh" "$out"
