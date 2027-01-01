#!/usr/bin/env bash
# Puts the files of a release together: the compilers, mold, the exact sources
# and the checksums of them all. Prints the text for the release's page.
# Usage: release.sh PARTS FILES NAME
#   PARTS  one directory per artifact of the workflow run
#   FILES  the result, a new directory
set -Eeuo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
parts=$(readlink -f "$1") name=$3
mkdir "$2"
files=$(readlink -f "$2")

builds=()
for pins in "$repo"/pins/*.txt; do
  build=$(basename "$pins" .txt)
  builds+=("$build")
  for arch in amd64 arm64; do
    case $build in
    mold-*) part=$parts/mold-$arch ;;
    *) part=$parts/$build-$arch ;;
    esac
    (cd "$part" && sha256sum --check --quiet "$build-$name-$arch.tar.gz.sha256")
    cp "$part/$build-$name-$arch.tar.gz" "$files/"
  done
  # The GPL asks for the exact sources. None of them may be missing.
  while read -r _ _ sha _ url; do
    echo "$sha  $parts/sources/${url##*/}"
  done < <(grep -Ev '^(#|$)' "$pins") | sha256sum --check --quiet
done
[ -s "$parts/sources/gcc-builds-scripts.tar.gz" ]

tar -C "$parts" --sort=name --owner=0 --group=0 --numeric-owner \
  --transform "s,^sources,sources-$name," -cf "$files/sources-$name.tar" sources
(cd "$files" && sha256sum -- * >/tmp/SHA256SUMS && mv /tmp/SHA256SUMS .)
ls -l "$files" >&2

version() { awk -v name="$1" '$1 == name { print $2; exit }' "$repo"/pins/gcc-*.txt; }
cat <<END
Unofficial builds of GCC for Linux, each one a folder that brings everything it needs. They do not come from the GNU project, and it doesn't support them.

| Archive | What it is |
|---|---|
$(for build in "${builds[@]}"; do
  case $build in
  mold-*) echo "| \`$build-$name-*.tar.gz\` | mold ${build#mold-}, a faster linker, as one static program |" ;;
  *) echo "| \`$build-$name-*.tar.gz\` | GCC ${build#gcc-} for C and C++, with binutils $(version binutils), glibc $(version glibc) and its later fixes, and the headers of Linux $(version linux) |" ;;
  esac
done)
| \`sources-$name.tar\` | The exact sources of all of them, and the scripts that built them |

\`amd64\` is for x86-64 processors, \`arm64\` for 64-bit ARM. The folder of GCC must be at \`/pkg\`:

\`\`\`sh
sha256sum --check --ignore-missing SHA256SUMS
sudo tar -C / -xzf gcc-16.2.0-$name-amd64.tar.gz
/pkg/bin/g++ -O2 -static -o hello hello.cpp
\`\`\`

To check that a file was built by this repository's workflow, and from which commit:

\`\`\`sh
gh attestation verify gcc-16.2.0-$name-amd64.tar.gz -R elvin-labs/gcc-builds
\`\`\`

These exact files passed GCC's own test suite, apart from the failures explained in [\`known.txt\`](https://github.com/elvin-labs/gcc-builds/blob/$name/testsuite/known.txt). What the builds can't do is in the [README](https://github.com/elvin-labs/gcc-builds/blob/$name/README.md). The files of a release never change; a fix comes as a new release.
END
