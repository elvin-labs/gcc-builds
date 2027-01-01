#!/usr/bin/env bash
# Builds GCC, its assembler and linker, and its own C library into /pkg.
# Runs in the container of ../Dockerfile:
#
#   /src    the archives fetch.sh downloaded (read-only)
#   /repo   this repository (read-only)
#   /build  scratch space, /pkg the result, /out archive and logs
#
# RELEASE, if set, goes into the archive's name.
# DEADLINE (seconds since 1970) stops the build by itself, so that the logs
# survive a CI time limit. Finished steps are not repeated on the next run.
set -Eeuo pipefail

release=${GCC_BUILD:-gcc-16.2.0}
prefix=/pkg
sysroot=$prefix/sysroot
src=/build/src
jobs=${JOBS:-$(nproc)}
deadline=${DEADLINE:-$(($(date +%s) + 335 * 60))}

case $(uname -m) in
x86_64) arch=amd64 linux_arch=x86 gcc_options=() ;;
aarch64) arch=arm64 linux_arch=arm64 gcc_options=(--enable-fix-cortex-a53-843419) ;;
*) echo "unsupported machine: $(uname -m)" >&2; exit 1 ;;
esac
target=$(uname -m)-linux-gnu
triplet=(--build="$target" --host="$target" --target="$target")
export PATH=$prefix/bin:$PATH LC_ALL=C MAKEINFO=true

version() { awk -v name="$1" '$1 == name { print $2 }' "/repo/pins/$release.txt"; }

patches() { find /repo/patches -name "$1-$(version "$1")-*.patch" | sort; } # NAME

unpack() { # NAME DIR
  local url patch
  url=$(awk -v name="$1" '$1 == name { print $5 }' "/repo/pins/$release.txt")
  mkdir -p "$2"
  tar -xf "/src/${url##*/}" --strip-components=1 -C "$2" --no-same-owner
  for patch in $(patches "$1"); do
    echo "patching $1 with ${patch##*/}"
    patch -p1 --fuzz=0 --silent -d "$2" <"$patch"
  done
}

do_unpack() {
  local name dir pids=()
  for name in gcc binutils glibc libiconv gmp mpfr mpc isl; do
    dir=$src/$name
    # Inside GCC's source these are built with the compiler and linked in.
    case $name in gmp | mpfr | mpc | isl) dir=$src/gcc/$name ;; esac
    unpack "$name" "$dir" &
    pids+=($!)
  done
  for pid in "${pids[@]}"; do wait "$pid"; done
}

# The whole Linux tree is needed: leaving parts out drops headers and system
# call numbers without an error.
do_headers() {
  unpack linux "$src/linux"
  make -C "$src/linux" -j"$jobs" ARCH=$linux_arch INSTALL_HDR_PATH=$sysroot/usr headers_install
  find $sysroot/usr/include -name '.*' -type f -delete
  mkdir -p "$src/linux-licences"
  cp -R "$src"/linux/COPYING "$src"/linux/LICENSES "$src/linux-licences"
  rm -rf "$src/linux"
}

binutils() { # DIR LINK-FLAGS CONFIGURE-ARGUMENTS...
  local dir=/build/$1 link=$2
  shift 2
  rm -rf "$dir" && mkdir -p "$dir" && cd "$dir"
  "$src/binutils/configure" --prefix=$prefix --with-sysroot=$sysroot "${triplet[@]}" \
    --disable-shared --disable-nls --disable-multilib --disable-werror \
    --disable-gdb --disable-gdbserver --disable-sim --disable-gprofng --disable-gprof \
    --enable-deterministic-archives --without-zstd --without-debuginfod "$@"
  # The link flags are for libtool, which configure's own tests don't use.
  make -j"$jobs" configure-host
  make -j"$jobs" LDFLAGS="$link"
  make install LDFLAGS="$link"
  cd / && rm -rf "$dir"
}

# For the bootstrap only: it can load GCC's LTO plug-in, which the static
# binutils of the package can't.
do_binutils1() { binutils binutils1 '' --enable-plugins CFLAGS=-O2 CXXFLAGS=-O2; }

glibc() { # DIR
  rm -rf "/build/$1" && mkdir -p "/build/$1" && cd "/build/$1"
  "$src/glibc/configure" --prefix=/usr --build="$target" --host="$target" \
    --with-headers=$sysroot/usr/include --with-binutils=$prefix/bin \
    --disable-werror --disable-nscd --without-selinux \
    CFLAGS=-O2 CXXFLAGS=-O2
  make -j"$jobs"
  make install DESTDIR=$sysroot
  # GCC looks in lib/../lib64, a path that only works if lib exists.
  mkdir -p $sysroot/lib $sysroot/usr/lib
}

do_glibc1() { glibc glibc1; cd / && rm -rf /build/glibc1; }

# Converts source files and texts from and to other encodings than UTF-8
# (-finput-charset, -fexec-charset). glibc can do that too, but not in a static
# program: it would load the tables from the system it runs on.
do_libiconv() {
  rm -rf /build/libiconv && mkdir -p /build/libiconv/build && cd /build/libiconv/build
  "$src/libiconv/configure" --prefix=/build/libiconv --build="$target" --host="$target" \
    --enable-static --disable-shared --disable-nls --enable-extra-encodings CFLAGS=-O2
  make -j"$jobs"
  # With HP-UX's table of names it knows a few more, above all "UTF8".
  rm lib/iconv.lo lib/libiconv.la
  make -C lib CPPFLAGS=-Dhpux
  make install
}

# The compiler is linked fully static, so it needs nothing from the system it
# runs on. The LTO plug-in is a shared library by nature: it gets link flags of
# its own, because it doesn't link with --static.
#
# --enable-shared=libgcc: only libgcc also as a shared library. Without that
# option there would be no libgcc_eh.a, which glibc needs.
#
# --with-specs: the static linker of the package can't load the LTO plug-in, so
# without this option -flto would fail. Only the build itself has a linker that
# can, and asks for it with -fuse-linker-plugin. --enable-linker-plugin-flags
# passes that on to the plug-in's own link, where GCC 14's libtool drops it from
# the compiler flags; without it the plug-in would be incomplete.
#
# --with-libiconv-*: GCC passes these only to the compiler, not to the
# libraries for its users' programs.
#
# --enable-fix-cortex-a53-843419 (arm64), as in Debian: GNU ld avoids a pair of
# instructions that early Cortex-A53 processors can get wrong. mold ignores it.
do_gcc_configure() {
  rm -rf /build/gcc && mkdir -p /build/gcc && cd /build/gcc
  "$src/gcc/configure" --prefix=$prefix --with-sysroot=$sysroot "${triplet[@]}" \
    --enable-languages=c,c++ --with-build-config=bootstrap-lto-lean \
    --with-boot-ldflags="--static -fuse-linker-plugin" \
    --with-specs='%{!fuse-linker-plugin:%{!fno-use-linker-plugin:-fno-use-linker-plugin}}' \
    --enable-linker-plugin-flags="LDFLAGS='-static-libgcc -fuse-linker-plugin'" \
    --enable-shared=libgcc --enable-checking=release \
    --disable-multilib --disable-nls --disable-plugin --disable-libcc1 \
    --disable-libsanitizer --disable-libvtv --disable-libssp \
    --with-libstdcxx-zoneinfo=static --without-zstd \
    --with-libiconv-prefix=/build/libiconv --with-libiconv-type=static \
    --with-pkgversion="unofficial build, github.com/elvin-labs/gcc-builds" "${gcc_options[@]}"
}

watch_stages() {
  local now last=
  while sleep 5; do
    now=$(cat stage_current 2>/dev/null || true)
    [ -n "$now" ] && [ "$now" != "$last" ] || continue
    printf '%s\t%s\t%s\n' "$(date +%s)" "$now" "$(df -m --output=avail /build | tail -1)" >>/out/logs/stages.tsv
    last=$now
  done
}

do_gcc_build() {
  cd /build/gcc
  watch_stages &
  watcher=$!
  trap 'kill "$watcher" 2>/dev/null || true' EXIT
  # -O2 without -g: smaller and faster to build, the same code.
  # -fPIC for the libraries: only then can their static versions also go into
  # -static-pie programs and shared libraries. Measured: programs run as fast.
  make -j"$jobs" profiledbootstrap STAGE1_CFLAGS=-O2 BOOT_CFLAGS='-O2 -fuse-linker-plugin' \
    CFLAGS_FOR_TARGET='-O2 -fPIC' CXXFLAGS_FOR_TARGET='-O2 -fPIC'
  # configure decides by running small programs. They are linked with the new C
  # library but start with the container's older one; a program that can't
  # start would silently turn a feature off.
  if grep -rl --include=config.log "version .GLIBC_.* not found" .; then
    echo "test programs of these configure runs couldn't start" >&2
    return 1
  fi
}

do_gcc_install() { cd /build/gcc && make install; }

# The C library once more, now compiled by the GCC it belongs to.
do_glibc2() { glibc glibc2; }

# -all-static: libtool takes "-static" for itself and still links dynamically.
do_binutils2() { binutils binutils2 -all-static --disable-plugins CFLAGS=-O2 CXXFLAGS=-O2; }

do_locale() {
  cd /build/glibc2
  mkdir -p $sysroot/usr/lib/locale
  I18NPATH=$src/glibc/localedata ./testrun.sh locale/localedef --no-archive --prefix=$sysroot \
    -i "$src/glibc/localedata/locales/C" -f "$src/glibc/localedata/charmaps/UTF-8" C.UTF-8
  ls -l $sysroot/usr/lib/locale/C.utf8
}

do_licences() {
  local name dir out patch
  for name in gcc binutils glibc libiconv gmp mpfr mpc isl linux; do
    case $name in
    gmp | mpfr | mpc | isl) dir=$src/gcc/$name ;;
    linux) dir=$src/linux-licences ;;
    *) dir=$src/$name ;;
    esac
    out=$prefix/share/licenses/$name
    mkdir -p "$out"
    (cd "$dir" && find . -maxdepth 1 -type f \( -name 'COPYING*' -o -name 'LICENSE*' -o -name LICENSES \) -exec cp {} "$out" \;)
    [ -n "$(ls "$out")" ]
  done
  cp -R "$src/linux-licences/LICENSES" $prefix/share/licenses/linux/
  {
    echo "Unofficial build of GCC $(version gcc), not from the GNU project."
    echo "Built by https://github.com/elvin-labs/gcc-builds, commit ${COMMIT:-unknown}."
    echo "Built from exactly these files:"
    echo
    awk '!/^#/ && NF { print $5; print "  SHA-256 " $3 }' "/repo/pins/$release.txt"
    for name in gcc binutils glibc libiconv gmp mpfr mpc isl linux; do
      for patch in $(patches "$name"); do
        echo
        echo "$name with the changes in patches/${patch##*/} of the repository"
        echo "  SHA-256 $(sha256sum "$patch" | cut -d ' ' -f 1)"
      done
    done
  } >$prefix/SOURCES.txt
}

is_elf() { [ "$(head -c 4 "$1" | od -An -tx1 | tr -d ' ')" = 7f454c46 ]; }

do_finish() {
  local file
  cp $prefix/bin/strip /build/strip # can't change its own file while it runs
  # /pkg/include/c++ stays: libstdc++'s headers.
  rm -rf $prefix/share/{info,man,locale,doc,gcc-*} $prefix/include/*.h $prefix/lib/bfd-plugins \
    $prefix/lib/lib{bfd,opcodes,ctf,ctf-nobfd,sframe}.a \
    ${sysroot:?}/{etc,var,sbin} ${sysroot:?}/usr/{bin,sbin,libexec,share} \
    $sysroot/usr/lib64/{gconv,audit} \
    $prefix/bin/{*lto-dump,gcov-dump,gcov-tool} \
    $prefix/libexec/gcc/"$target"/*/install-tools $prefix/lib/gcc/"$target"/*/install-tools
  find $prefix -name '*.la' -delete
  # gcc-ar is ar with the LTO plug-in, which a static ar can't load. It isn't
  # needed: without plug-in, -flto also puts normal code into the object files.
  rm $prefix/libexec/gcc/"$target"/*/liblto_plugin.so
  for file in ar nm ranlib; do
    ln -f $prefix/bin/$file $prefix/bin/gcc-$file
    ln -f $prefix/bin/$file "$prefix/bin/$target-gcc-$file"
  done
  while IFS= read -r -d '' file; do
    is_elf "$file" || continue
    case $file in
    *.o) /build/strip --strip-debug "$file" ;;
    *) /build/strip --strip-unneeded "$file" ;;
    esac
  done < <(find $prefix -type f \( -perm -u+x -o -name '*.o' -o -name '*.so*' \) -print0)
  find $prefix -type f -name '*.a' -size +8c -exec sh -c 'for f; do /build/strip --strip-debug "$f" 2>/dev/null || true; done' _ {} +
  du -sm $prefix $prefix/* $sysroot/usr/* | sort -n
}

do_check() { /repo/tests/package.sh $prefix && /repo/tests/programs.sh $prefix /build/check; }

do_pack() {
  local name
  name=gcc-$(version gcc)${RELEASE:+-$RELEASE}-$arch
  tar -C / --sort=name --owner=0 --group=0 --numeric-owner \
    --mtime="@$(stat -c %Y "$src/gcc/gcc/BASE-VER")" -cf - pkg | gzip -9n >"/out/$name.tar.gz"
  (cd /out && sha256sum "$name.tar.gz" | tee "$name.tar.gz.sha256")
  ls -l /out
}

# One step: its own log, its time, and an end at the deadline.
run_step() {
  local step=$1 log=/out/logs/$1.log start status=0 left
  [ ! -e "/build/done/$step" ] || return 0
  start=$(date +%s)
  left=$((deadline - start))
  echo "== $step ($((left / 60)) min left)"
  if [ "$left" -le 0 ]; then
    status=124
  else
    { TIMEFORMAT='%U %S'; time timeout --kill-after=60 "$left" "$0" "$step" >"$log" 2>&1; } 2>/build/cpu || status=$?
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$step" "$(($(date +%s) - start))" "$(tail -1 /build/cpu 2>/dev/null)" \
    "$status" "$(df -m --output=avail /build | tail -1 | tr -d ' ')" | tee -a /out/logs/steps.tsv
  if [ "$status" != 0 ]; then
    [ "$status" != 124 ] || echo "stopped at the deadline"
    tail -n 60 "$log" 2>/dev/null || true
    exit "$status"
  fi
  touch "/build/done/$step"
}

if [ $# = 1 ]; then
  "do_$1"
  exit
fi

mkdir -p /build/done /out/logs
echo "$release for $arch with $jobs jobs: $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1), $(df -h --output=avail /build | tail -1) free"
for step in unpack headers binutils1 glibc1 libiconv gcc_configure gcc_build gcc_install \
  glibc2 binutils2 locale licences finish check pack; do
  run_step $step
done
