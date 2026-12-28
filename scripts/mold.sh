#!/usr/bin/env bash
# Builds mold, a fast linker, as one static program for this machine's CPU.
# Runs in the official Rust image. mold's own downloads aren't static, because
# a static program can't load GCC's LTO plug-in; this package doesn't need that.
#
#   /src  the archive fetch.sh downloaded, /repo  this repository (both read-only)
#   /out  the result
set -Eeuo pipefail

version=$(awk '$1 == "mold" { print $2 }' /repo/pins/mold-*.txt)
case $(uname -m) in
x86_64) feature=x86_64 ;;
aarch64) feature=arm64 ;;
esac
host=$(rustc -vV | sed -n 's/^host: //p')
# Use the Rust of the image, not the newest one mold would download.
export RUSTUP_TOOLCHAIN=${RUSTUP_TOOLCHAIN:-$(rustc -V | cut -d' ' -f2)}
# addrsig: from mold's own .cargo/config.toml, which RUSTFLAGS replaces.
export RUSTFLAGS="-Ctarget-feature=+crt-static -Cllvm-args=-addrsig"

mkdir -p /tmp/mold && cd /tmp/mold
tar -xf "/src/v$version.tar.gz" --strip-components=1 --no-same-owner
cargo vendor --locked "$PWD/.vendor" >/tmp/vendor.toml
cargo build --release --frozen --config /tmp/vendor.toml --target "$host" \
  --package mold --no-default-features --features "$feature"

out=/out/mold
mkdir -p $out/bin $out/share/licenses
install -m 755 "target/$host/release/mold" $out/bin/mold
strip $out/bin/mold
ln -sf mold $out/bin/ld.mold
cp LICENSE $out/share/licenses/mold
# The notices of every library that is linked in.
cargo tree --frozen --config /tmp/vendor.toml --target "$host" --package mold --edges normal \
  --no-default-features --features "$feature" --prefix none --format '{p}' | awk '{print $1}' | sort -u |
  while read -r crate; do
    [ -d ".vendor/$crate" ] || continue
    {
      sed -n '/^license/p' ".vendor/$crate/Cargo.toml"
      find ".vendor/$crate" -type f \( -iname 'LICEN[SC]E*' -o -iname 'COPYING*' \) -print -exec cat {} \;
    } >"$out/share/licenses/$crate"
  done
if grep -q INTERP <<<"$(readelf -lW $out/bin/mold)"; then
  echo "mold is not static" >&2
  exit 1
fi
$out/bin/mold --version
ls -l $out/bin $out/share/licenses
