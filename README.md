# gcc-builds

Scripts that build GCC for Linux from the GNU project's signed sources, as one
folder that brings everything it needs: the C and C++ compilers, the assembler
and linker, the C library and the Linux headers.

**These builds are unofficial. They do not come from the GNU project, the Free
Software Foundation or any Linux distribution, and none of them supports or
endorses them.** For GCC itself, go to <https://gcc.gnu.org/>.

Finished builds are on the [releases page](../../releases). The files of a
release never change; a fix comes as a new release. Test builds are attached to
the [workflow runs](../../actions) and deleted after two weeks.

## What is in a build

| Part | Version |
|---|---|
| GCC, C and C++ only | 16.2.0 or 14.4.0 |
| binutils (assembler, linker) | 2.47 |
| glibc (C library), with the `C.UTF-8` locale | 2.44 and its later fixes, up to 2026-12-30 |
| Linux headers | 6.18.71 |
| libiconv (inside the compiler, for source files that aren't UTF-8) | 1.19.1 |

For amd64 and arm64. The folder must be at `/pkg`:

```sh
sudo tar -C / -xzf gcc-16.2.0-DATE-amd64.tar.gz
/pkg/bin/g++ -O2 -static -o hello hello.cpp
```

To check that a downloaded file was built by this repository's workflow, and
from which commit:

```sh
gh attestation verify gcc-16.2.0-DATE-amd64.tar.gz -R elvin-labs/gcc-builds
```

- The compiler is statically linked: it needs no library of the system it runs
  on.
- Link programs with `-static` or `-static-pie`. They then contain the C and
  C++ libraries and run without `/pkg`, also on systems with an older C library.
- As with every static glibc, C++ programs linked like this can't write numbers,
  money or dates in the style of another locale, and `iconv` needs the
  conversion tables of glibc 2.44 on the system: with older ones it can crash.
- Built tuned (`profiledbootstrap` with `bootstrap-lto-lean`): the compiler is
  first trained on real code, which makes it faster.
- arm64: GNU ld, the linker in the package, avoids a pair of instructions that
  early Cortex-A53 processors can get wrong, as on Debian. mold doesn't.
- Left out: other languages, 32-bit programs, the sanitizers, compiler
  plug-ins, translated messages, and the shared libstdc++.
- Link-time optimization (`-flto`) works without GCC's linker plug-in, which a
  static linker can't load. Code from static libraries (`.a`) is linked as it
  is, without that optimization.

## How it is built

1. [`scripts/fetch.sh`](scripts/fetch.sh) downloads the archives listed in
   [`pins/`](pins) and checks each one's SHA-256 and its project's signature,
   with the keys in [`keys/`](keys). isl has no signature, but GCC's signed
   archive lists its checksum.
2. [`scripts/build.sh`](scripts/build.sh) builds in a Debian 13 container
   pinned by digest ([`Dockerfile`](Dockerfile)): first binutils and glibc with
   Debian's compiler, then GCC with itself, then glibc and binutils again with
   the new GCC. Nothing is patched except glibc: it gets the fixes from its own
   branch for 2.44, among them 15 security fixes, as one unchanged file in
   [`patches/`](patches) that says how to check it.
3. [`tests/`](tests) checks that nothing in the package depends on the system,
   and compiles and runs programs on several Linux distributions.
4. [`bench/`](bench) compares it with Debian's g++ on the same machine.
5. [`testsuite/`](testsuite) runs GCC's own test suite on the finished package,
   once with normal programs and once with static ones. The failures that are
   left are explained in [`known.txt`](testsuite/known.txt), most of them by
   comparing with Debian's packages of the same versions.

[`scripts/mold.sh`](scripts/mold.sh) builds [mold](https://github.com/rui314/mold),
a faster linker, as one static program. To use it, add `-fuse-ld=mold` and
`-B` with the folder that holds its `ld.mold`.

The workflow [`release.yml`](.github/workflows/release.yml) does all of this in
one go and prepares a release only if every step passed. A person publishes it.

On your own computer (needs Docker, about 15 GB of disk and some hours):

```sh
scripts/fetch.sh gcc-16.2.0 sources
docker build -t gcc-builds-env .
mkdir -p build pkg out
docker run --rm -v "$PWD:/repo:ro" -v "$PWD/sources:/src:ro" \
  -v "$PWD/build:/build" -v "$PWD/pkg:/pkg" -v "$PWD/out:/out" \
  gcc-builds-env /repo/scripts/build.sh
```

For GCC 14.4.0, fetch `gcc-14.4.0` instead and add `-e GCC_BUILD=gcc-14.4.0` to
the last command.

## Sources and licences

The scripts in this repository are under the GPL, version 3 or later
([`LICENSE`](LICENSE)). What they build keeps its own licences:

GCC and binutils are under the GPL, version 3 or later. The GCC Runtime Library
Exception lets you distribute programs compiled with GCC under your own terms.
glibc and libiconv are under the LGPL, version 2.1 or later; a program linked
with `-static` contains parts of glibc, and the LGPL has conditions for passing
such a program on.
Each build holds all licence texts in `share/licenses`, and `SOURCES.txt` names
the exact files it was made from.

Every release holds the exact source archives and these scripts in one file,
`sources-DATE.tar`. Every workflow run that offers a compiler offers them too, as
the artifact `sources`.
