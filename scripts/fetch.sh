#!/usr/bin/env bash
# Downloads every source of one build and checks it: SHA-256 first, then the
# project's signature.   Usage: fetch.sh gcc-16.2.0 DIR, with a name from pins/
set -Eeuo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
pins=$here/pins/$1.txt
mkdir -p "$2"
dir=$(cd "$2" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The checksum is pinned, so a mirror can't change a file unnoticed.
download() { # URL FILE
  local url=$1 file=$2 try
  for try in "$url" "${url/https:\/\/ftp.gnu.org/https:\/\/mirrors.kernel.org}" "$url"; do
    curl -fsSL --retry 3 --connect-timeout 20 --max-time 900 -o "$file.part" "$try" &&
      mv "$file.part" "$file" && return 0
  done
  echo "could not download $url" >&2
  return 1
}

fetch() { # NAME VERSION SHA256 KEY URL
  local name=$1 sha=$3 key=$4 url=$5 file sig status
  file=$dir/${url##*/}
  [ -e "$file" ] || download "$url" "$file"
  echo "$sha  $file" | sha256sum --check --quiet
  if [ "$key" = - ]; then
    echo "ok  ${file##*/}  checksum only"
    return 0
  fi
  case $url in
    *kernel.org*) sig=${url%.xz}.sign ;; # signs the unpacked .tar
    *) sig=$url.sig ;;
  esac
  [ -e "$dir/${sig##*/}" ] || download "$sig" "$dir/${sig##*/}"
  gpg --homedir "$tmp" --batch --quiet --dearmor <"$here/keys/$name.asc" >"$tmp/$name.gpg"
  status=$(case $sig in
    *.sign) xz -dc "$file" ;;
    *) cat "$file" ;;
  esac | gpgv --status-fd 1 --keyring "$tmp/$name.gpg" "$dir/${sig##*/}" - 2>/dev/null) || {
    echo "bad signature: $file" >&2
    return 1
  }
  if ! awk -v key="$key" '$2 == "VALIDSIG" && $3 == key { ok = 1 } END { exit !ok }' <<<"$status"; then
    echo "$file is not signed by $key" >&2
    return 1
  fi
  echo "ok  ${file##*/}  signed by $key"
}

pids=()
while read -r name version sha key url; do
  case $name in '' | '#'*) continue ;; esac
  fetch "$name" "$version" "$sha" "$key" "$url" &
  pids+=($!)
done <"$pins"
for pid in "${pids[@]}"; do wait "$pid"; done

# GCC's signed archive lists the checksums of the libraries it wants.
[[ $1 = gcc-* ]] || exit 0
gcc=$(ls "$dir"/gcc-*.tar.xz)
tar -xOf "$gcc" --occurrence=1 "$(basename "$gcc" .tar.xz)/contrib/prerequisites.sha512" |
  grep -E '^[0-9a-f]+ +(gmp|mpfr|mpc|isl)-' >"$tmp/prerequisites"
[ "$(wc -l <"$tmp/prerequisites")" = 4 ]
(cd "$dir" && sha512sum --check --quiet "$tmp/prerequisites")
echo "ok  gmp, mpfr, mpc and isl are the files GCC names"
