#!/usr/bin/env bash
# Starts the compiler on other Linux systems, which have no compiler or C
# headers of their own, and runs its programs there without the package.
# Usage: systems.sh PKGDIR MOLDDIR IMAGE...
set -euo pipefail
pkg=$(readlink -f "$1") mold=$(readlink -f "$2")
shift 2
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
status=0
for image in "$@"; do
  docker pull -q "$image" >/dev/null
  echo "== $image ($(docker image inspect -f '{{index .RepoDigests 0}}' "$image" | sed 's/.*@//'))"
  # shellcheck disable=SC2016
  docker run --rm "$image" sh -c '. /etc/os-release; echo "$PRETTY_NAME, $(ldd --version 2>&1 | head -1)"; for c in gcc cc as ld; do ! command -v $c || echo "note: has its own $c"; done'
  for linker in "" mold; do
    out=$work/$(echo "$image-$linker" | tr ':/' '__')
    mkdir -p "$out"
    options=()
    [ -z "$linker" ] || options=(-fuse-ld=mold -B/mold/bin)
    if docker run --rm --network none --user "$(id -u)" -e TMPDIR=/out \
      -v "$pkg:/pkg:ro" -v "$mold:/mold:ro" -v "$here:/tests:ro" -v "$out:/out" \
      "$image" /tests/programs.sh /pkg /out "${options[@]}" &&
      docker run --rm --network none --user "$(id -u)" \
        -v "$here:/tests:ro" -v "$out:/out:ro" "$image" /tests/run.sh /out; then
      echo "ok    $image, linker ${linker:-GNU ld}: compiles, and its programs run without the package"
    else
      echo "FAIL  $image, linker ${linker:-GNU ld}"
      status=1
    fi
  done
done
rm -rf "$work"
exit $status
