#!/bin/sh
# Checks the package itself: nothing in it may depend on the system it runs on.
# Usage: package.sh /pkg
set -eu
pkg=$1
export PATH="$pkg/bin:$PATH"
fail=0

# A statically linked program has no loader ("INTERP") and needs no library.
n=0
# shellcheck disable=SC2044 # no spaces in the package's names
for file in $(find "$pkg/bin" "$pkg/libexec" "$pkg"/*-linux-gnu/bin -type f -perm -u+x ! -name '*.so*'); do
  readelf -h "$file" >/dev/null 2>&1 || continue
  n=$((n + 1))
  if readelf -lW "$file" | grep -q INTERP; then
    echo "FAIL not static: $file"
    fail=1
  fi
done
echo "$n programs checked, all must be static"
[ "$n" -gt 10 ] || fail=1

for lang in c c++; do
  outside=$(echo | gcc -x $lang -E -v - 2>&1 |
    sed -n '/^#include </,/^End of search/p' | grep '^ ' | while read -r dir; do
    case $(readlink -f "$dir") in "$pkg"/*) ;; *) echo "$dir" ;; esac
  done)
  if [ -n "$outside" ]; then
    echo "FAIL $lang headers from outside the package: $outside"
    fail=1
  fi
done

for file in cc1 cc1plus collect2 as ld; do
  path=$(gcc -print-prog-name=$file)
  case $path in "$pkg"/*) ;; *) echo "FAIL $file is $path"; fail=1 ;; esac
done
for file in libc.a libm.a libpthread.a crt1.o libgcc.a libgcc_eh.a libstdc++.a libgomp.a libatomic.a libquadmath.a libc.so.6; do
  case $(readlink -f "$(gcc -print-file-name=$file)") in
  "$pkg"/*) ;;
  *) [ "$(uname -m)$file" = aarch64libquadmath.a ] || { echo "FAIL no $file"; fail=1; } ;;
  esac
done
case $(uname -m):$(gcc -### -x c /dev/null 2>&1) in
aarch64:*--fix-cortex-a53-843419* | x86_64:*) ;;
*) echo "FAIL no workaround for Cortex-A53 by default"; fail=1 ;;
esac
[ -s "$pkg/sysroot/usr/lib/locale/C.utf8/LC_CTYPE" ] || { echo "FAIL no C.UTF-8 locale"; fail=1; }

gcc --version | head -1
as --version | head -1
[ $fail = 0 ] && echo "package ok"
exit $fail
