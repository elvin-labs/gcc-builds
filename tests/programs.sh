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
# Source files and texts in other encodings than UTF-8, without any help from
# the system: a letter a with dots in Latin-1, a Japanese one in Shift-JIS.
printf 'int main(void) { return !(L'"'\\344'"' == 0xe4 && (unsigned char)'"'\\344'"' == 0x43); }\n' >"$out/latin1.c"
printf 'int main() { return !(U'"'\\202\\240'"' == 0x3042); }\n' >"$out/sjis.cpp"
gcc -finput-charset=ISO-8859-1 -fexec-charset=IBM1047 -static "$@" -o "$out/features_latin1" "$out/latin1.c"
gcc -finput-charset=UTF8 -c -o "$out/utf8.o" "$here/features.c"
g++ -finput-charset=SHIFT_JIS -static "$@" -o "$out/features_sjis" "$out/sjis.cpp"
echo "compiled"
"$here/run.sh" "$out"
