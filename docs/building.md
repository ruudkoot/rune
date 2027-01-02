# Building Rune

Rune consists of the compiler `rune` (written in portable Standard ML) and the
virtual machine `runevm` (C17, and C99 with a switch). The compiler builds unchanged with **MLton**
and **Poly/ML**, as it must (the owner's rule, 2026-12-20). It built with **SML/NJ** 110.99.9 (for 64 and for 32
bits), **SML/NJ** 2026.2 and **MLKit** too, which are no longer required: a build of theirs that
breaks is dropped, not worked around, and all four are (2026-12-24: SML/NJ refuses flexible records
in `lib/aarch64` and `lib/binfmt` that MLton and Poly/ML take, and MLKit fails in signature matching). Their targets stay,
for a release that builds Rune again. The builds produce byte-identical
bytecode (`cross/*`, a suite of `make check-hosts`, verifies this). Nothing but the compiler and the
libraries it needs has to build with a compiler other than Rune (*Portability rules for compiler
sources*).

The compiler Rune ships is the one it compiled itself: **`bin/rune`** is
`bin/rune.rbc` running on `runevm`. The host builds `bin/rune-mlton`,
`bin/rune-smlnj-legacy`, `bin/rune-smlnj32`, `bin/rune-smlnj-dev`, `bin/rune-polyml` and `bin/rune-mlkit` have two jobs — to
bootstrap that one, and to check it: they are the hosts' suites (`make
check-hosts`), of which MLton's and Poly/ML's run each night and at a campaign's close, never in
`make check` ([testing.md](testing.md), *Hosts*). Everything that runs,
tests or measures the compiler goes through `bin/rune`, and building and
testing it needs no host but the Rune release that stage 0 starts from.

Native MLKit builds use a private source view under `build/mlkit-root`.
It separates compiler/tool caches from library-test compilation contexts;
a changed generated configuration discards that view before rebuilding.
The installed MLKit Basis cache is shared and the original source caches
are untouched. MLKit library subjects likewise compile private input
copies in their test directories. This prevents an older inlined compiler
identity from contaminating provenance after a warm rebuild.

The compiler knows no library location of its own: it takes the basis library
from `--lib DIR` (which it reads from `DIR/basis`) and refuses to compile
without it. Each of the `bin/rune*` is therefore a small wrapper script
that passes `--lib` for the tree it sits in, and the payload of a host build
lives next to it as `bin/rune-mlton.bin`, `bin/rune-polyml.bin`,
`bin/rune-mlkit.bin`, `bin/rune-smlnj-legacy.heap.amd64-linux`,
`bin/rune-smlnj-dev.heap.amd64-linux` or
`bin/rune-smlnj32.heap.x86-linux`. Because the wrapper puts `--lib` first, a
`--lib` of yours comes later on the command line and wins. Nothing absolute is
baked into `bin/rune.rbc`, so it does not depend on where the checkout is.

The compiler makes the register bytecode of `bin/runevm` unless told
`--target=stack`, the stack bytecode of `bin/runevm-stack`. `bin/rune.rbc`
and `runedoc.rbc` are register bytecode, which their wrappers
(`bin/rune-boot`, `runedoc-boot`) run on `runevm`. The
same programs in stack bytecode, `bin/rune.stack.rbc` and
`runedoc.stack.rbc`, are for the budgets of `runevm-stack`. The suites that run `runevm-stack` compile with
`bin/rune-stack`, the compiler under test (`RUNE=`, `bin/rune` by default)
with `--target=stack`; that wrapper is written whenever make reads its
Makefile, and is where the scripts of `tests/` look when they are run by
hand.


## Foreign-call dependency

`make FFI=auto|yes|no` controls the optional generic dynamic-call bridge.
`make ffi-libffi` provisions the pinned static library without installing system
packages; select it with `FFI_PREFIX=build/deps/libffi/native/install`. SDL3,
cross-target provisioning, installation and REPL use are described in the
[Runeffi release guide](ffi/release.md).
The default uses the native target's libffi development installation through
`pkg-config`; `yes` requires it and `no` preserves builds without it.
`SYS=none` uses unavailable operations. Cross targets use their own prefixes
and never inherit native libffi flags. See [the runtime contract](ffi/runtime.md)
for target prefixes, link metadata, capability limits and fixture commands.

## GMP dependency

`make GMP=auto|yes|no` controls the register VM's optional arithmetic backend.
`auto` checks a system installation through pkg-config; `yes` requires a
successful compile/link/run check, and `no` builds without GMP. Rune requires
GMP 6.3.0 or newer, matching header/library major versions and limb widths,
and no nails. Explicit unsupported requests fail clearly. Switching the mode
relinks the VM; it does not change bytecode primitive identities. The stack
VM and `build/librune.a` remain GMP-free. `bin/runevm-sml` is a GMP-free
register VM useful for checking the same bytecode on both builds.
`build/librunevm.a`, the register VM as the archive that native executables
are linked with (`rune --native -o PROG`; `make native-runtime`, part of
`make` on Linux on x86-64), has the backend `bin/runevm` has:
`build/native-link.txt`, the table of its imports, names the GMP library with
the others the executables need, and a GMP that is an archive
(`GMP_PREFIX`), as a libffi that is one, goes into `librunevm.a`.
`make native-runtime-windows` makes the two for executables of Windows
(`rune --native=x86_64-windows`) in `build/x86_64-windows` with
mingw-w64, GMP and libffi as `bin/runevm.exe` has them (*Windows*, below),
and `make native-runtime-aarch64` those of Linux on AArch64
(`--native=aarch64-linux`) in `build/aarch64-linux`: on such a machine with
its compiler and what `bin/runevm` has there, elsewhere as
`bin/runevm-aarch64` is built, with its GMP and without libffi.

CI and release builds use the pinned recipe rather than the system package:

```
make bin/rune-build
bin/rune-build build-gmp --enable-fat --with-pic --jobs 4
make GMP=yes GMP_PREFIX=build/deps/gmp/native
```

The x86 package uses `--enable-fat` to select suitable low-level routines at
runtime. The recipe also selects a generic compiler target triple: fat
assembly dispatch alone does not remove CPU-specific inline helpers from C. This follows
[GMP's package-build guidance](https://gmplib.org/manual/Notes-for-Package-Builds).
On non-x86 native machines omit that flag and select the intended target.
The provisioning recipe is Standard ML, compiled by the first of the Rune
release, Poly/ML and MLton before GMP configuration or VM creation. The
release runs it on the release's `runevm`. Its pure models also build as Rune
bytecode after bootstrapping; see [the build tool](../tools/builder/README.md).

The recipe verifies GMP 6.3.0's source archive SHA-256
`a3c2b80201b89e68616f4ad30bc66aee4927c3ce50e33929ca819d5c43538898`,
builds a static library, runs upstream tests, and records the source URL,
checksum, compiler, requested and configured options, target, commands and
installed library/header hashes. Reusing its cache verifies those installed
hashes. Downloads try GNU's HTTPS release site, then `gmplib.org`, with two
retries for transient failures at each site (15-second connection and
60-second transfer timeouts, a 180-second retry window). Every source must
match the same pinned checksum before an atomic cache update; a checksum
mismatch fails immediately. The record distinguishes a fresh download's URL
from reuse of a checksum-verified archive (`download_url: null`). Separate
download logs and statuses are kept under `build/deps/gmp-build/KEY/`; CI
uploads these with failed-run reports, and curl errors appear in its console.
`GMP_PREFIX` can also select a checked local prefix; absent pinned
metadata, provenance is explicitly local/unknown. System builds report
unknown source/build options instead of attributing them to the pinned recipe.
The recipe retains license notices beside the dependency. `--cc`, `--host`,
`--runner` and `--prefix` support separate cross-build trees; platform release
validation is recorded in the GMP roadmap.

Configuration evidence is in `build/gmp/KEY/config.json`; `runevm --version`
reports the header and linked-library versions and embedded provenance. The
runtime rechecks compatibility too. The pin is dependency provenance, not a
correctness proof: independent SML arithmetic and bounded oracle tests remain
required.

Each cross ABI has its own GMP prefix and generated header. Provision the
canonical packages before requesting GMP-enabled cross VMs:

```
make gmp-dep-windows gmp-dep-portability GMP=no JOBS=4
make windows portability GMP=yes GMP_PREFIX=build/deps/gmp/native
make test-intinf-cross GMP=yes GMP_PREFIX=build/deps/gmp/native JOBS=4
```

`GMP=no` on the provisioning command prevents a preexisting local GMP from
being required while the dependencies themselves are being built. It does not
disable those dependency builds or their upstream tests. Their prefixes are
`build/deps/gmp/{windows64,windows32,linux32,ppc64,aarch64}`; override
`GMP_CROSS_PREFIX`, or `GMP_WIN64_PREFIX`, `GMP_WIN32_PREFIX`,
`GMP_LINUX32_PREFIX`, `GMP_PPC64_PREFIX`, and `GMP_AARCH64_PREFIX` individually.
The native prefix remains `GMP_PREFIX`. Explicit `GMP=yes` fails if the requested
ABI's dependency cannot be checked; `auto` can use the SML fallback.

The x86 packages use fat builds. Packages linked into a PIE VM (the native
builds, Linux32, AArch64 and PowerPC) use `--with-pic`, avoiding text
relocations; and `make native-runtime` refuses a native one that is not
position-independent, which `lib/link` could not link. PowerPC defaults to
`GMP_PPC64_FLAGS=--disable-assembly`: the clang 18 optimized build failed an
upstream division check. The portable build passes the full upstream suite
and the [retained minimal case](bugreport/gmp/ppc64-division/BUGREPORT.md).
The failed library is not provisioned. AArch64 uses its explicit target.
Cross recipes specify both build and host triples and `CC_FOR_BUILD`, so WSL
or binfmt execution support cannot turn a target compiler into a build-tool
compiler. `--runner` runs the upstream checks under the selected emulator.

`build/gmp/PLATFORM/config.json` and `linked.json` record cross configuration,
inputs and output hashes. Unchanged links are reused; changing the backend,
headers, library or flags invalidates them. Windows links continue to reject
non-system DLL imports. The standard engine/count suites force SML on every
VM, including through `WSLENV`; `test-intinf-cross` separately checks GMP and
SML across architectures, available JIT tiers, actual GMP-free builds, limits,
forks and saved-world restoration. It preserves the free binaries before
rebuilding the enabled ones.

## Prerequisites

The build/configuration/package tool is compiled by the first of the Rune
release, Poly/ML and MLton, the same order as the compiler (`scripts/boot-host.sh`).
The release runs it on the release's `runevm`, so this tree's VM is not
required. Poly/ML and MLton produce a native executable and need no Rune VM
or target GMP dependency. Python 3 remains necessary for independent arithmetic oracles,
Jupyter/ZMTP peers and host provisioning. Standard ML owns compiler interruption,
VM limits and distribution assertions. The Windows icon is a checked canonical
asset paired with its PNG source digest; packaging needs no Pillow.

* A C compiler (`cc`; gcc 13 and clang 18 are tested), GNU make 4.3 or later, POSIX `sh`, `awk`. The VMs are built as C17 (`-std=c17`), and what they take from it beyond C99 is behind a test of `__STDC_VERSION__` (the header word of a `Value`, `runtime/vm.h`), so `make CFLAGS='-std=c99 -O2'` builds them too, a little slower. Where the compiler is gcc or clang the VM's loop goes from instruction to instruction by computed goto, a GNU extension; `make CFLAGS='-std=c99 -O2 -DRUNE_SWITCH'` builds the switch every C compiler has (`bin/runevm-switch` and `bin/runevm-stack-switch` are such VMs, which the tests `loop-switch/*` build and run in the level campaign).
* The Rune release that stage 0 starts from (v0.3, `RUNE_BOOT_VERSION`),
  which `make hosts` (`scripts/fetch-hosts.sh`) installs under
  `${RUNE_HOSTS:-~/.local/rune-hosts}/rune-0.3`, and `make` itself where it
  is missing, but never a `make -n`, `-q` or `-t` (*Bootstrapping*). It is the one host `make`, `make check`
  and `make doctor` need.
* For the hosts' suites alone, the SML systems that also build the compiler,
  which `make hosts HOSTS=all` installs there too (`HOSTS=mlton` one of
  them): MLton 20241230 (the binary release), SML/NJ 110.99.9 built for 64 bits and
  for 32 bits, SML/NJ 2026.2 (the development line, 64-bit only; `build.sh`
  compiles its bundled LLVM and needs CMake 3.23, a C++17 compiler and
  python3), Poly/ML 5.9.2 (built from source) and MLKit 4.7.25 (the
  binary release, whose SHA-256 is checked, on Linux x86-64; elsewhere built
  from the release's tag with the MLton just installed, which needs more
  memory than a machine of 16 GB has, so that this way is untested). An SML system the machine has on its `PATH` is never used,
  and none of these builds starts from one: MLton and MLKit are binaries,
  SML/NJ builds its C runtime and loads its compiler from the boot files of
  the same release, and Poly/ML bootstraps from its own portable image and
  rebuilds its compiler with the result. `make hosts HOSTS=...` runs the builds with
  `mlton`, `sml`, `poly`, `polyc` and `mlkit` replaced by commands that
  fail, so an accidental dependency on the machine's SML shows. MLKit finds
  its Basis Library only through `SML_LIB`, which every command that runs
  it sets (`MLKIT_LIB`, default `lib/mlkit` of the installed MLKit), and it
  keeps what it compiles in `MLB/` directories beside the sources, which
  `make clean` removes. `make hosts` keeps the archives it downloads in
  `<prefix>/src`, and an install takes one from there where it is whole
  rather than fetching it again (`scripts/fetch-hosts.sh --archives HOST...`
  fetches them alone); a machine that does not answer four connects in a
  row is given up for the rest of the run, SML/NJ's server among them (one
  machine as smlnj.cs.uchicago.edu and smlnj.org). It needs `curl` or
  `wget`, `tar`, `xz`, a C and a C++ compiler, GMP (`libgmp-dev`) and a C compiler that builds 32-bit
  programs (`gcc-multilib`), and, for SML/NJ 2026.2, CMake 3.23 or later
  and python3. The 2026.2 build is the slow one: it compiles LLVM. No root
  access. `make` needs a bootstrap compiler, the first of the Rune
  release, Poly/ML and MLton (`scripts/boot-host.sh`; `BOOTHOST` names one
  instead). Each compiles the compiler sources against its own Basis. The
  compiler that ships is compiled by that stage-0 image. `make
  check-hosts`, `make test-all`, `make check-cross` and the matrix targets
  need the six SML hosts; `make check` needs none.

`make doctor` checks what Rune needs to build and test itself (and the tools
of the test, sanitizer and profiling targets), by running the tools rather
than just looking for them: it compiles a C program and runs the release.
`make doctor SCOPE=all` checks the SML hosts and what fetches them too,
compiling a program with MLton, with `polyc` and with MLKit;
`SCOPE` names any of `scripts/doctor.sh`'s scopes. For everything that is missing it prints the install command of the
system's package manager (`apt`, `dnf`, `pacman` or `brew`) and exits with
status 1; optional tools only produce warnings.

The build and test targets run the same check for the tools they need, once,
before they first run (`scripts/doctor.sh --quiet --scope <scope>`; a stamp
`build/.doctor-<scope>` records success, so the check is repeated after
`make clean` or when the script changes). `make DOCTOR=no ...` skips it, and
`CC`, `MLTON`, `SMLNJ`, `SMLNJ32`, `POLY`, `POLYC`, `MLKIT` and `MLKIT_LIB`
name the tools to check.

## Targets

| Command | Result |
|---|---|
| `make hosts` | install the Rune 0.3 release under `${RUNE_HOSTS:-~/.local/rune-hosts}` (`make` does too, where it is missing); `make hosts HOSTS=all` adds MLton 20241230, SML/NJ 110.99.9 (64- and 32-bit), SML/NJ 2026.2, Poly/ML 5.9.2 and MLKit 4.7.25, which only the hosts' suites need, and `HOSTS=mlton` (or several names) installs some |
| `make` | `bin/rune` (the self-hosted compiler), `bin/runevm`, `bin/runevm-stack` and `bin/runedoc` |
| `make mlton` / `make smlnj-legacy` / `make smlnj32` / `make smlnj-dev` / `make polyml` / `make mlkit` | `bin/rune-mlton`, `bin/rune-smlnj-legacy`, `bin/rune-smlnj32`, `bin/rune-smlnj-dev`, `bin/rune-polyml`, `bin/rune-mlkit`; none of them is `bin/rune` |
| `make host-builds` | MLton's and Poly/ML's builds of the compiler (`make check-hosts` makes what its tests need itself) |
| `make runedoc` | `bin/runedoc`, the documentation generator ([docs/plans/docgen.md](plans/docgen.md)) compiled by `bin/rune` (Rune-only): `bin/runedoc.rbc` and the wrapper `bin/runedoc-boot` (`bin/runedoc.stack.rbc` is the stack-bytecode build) |
| `make rhc` | `bin/rhc`, the Haskell compiler of the haskell98 roadmap ([docs/plans/language/haskell98.md](plans/language/haskell98.md)) and the haskell2010 roadmap, of Haskell 2010 by default and of Haskell 98 by `--language=haskell98` ([rhc.md](rhc.md), *A module's language*), compiled by `bin/rune` from `rhc.build` with its own identity (*The compiler's identity*, below): `bin/rhc.rbc` and its wrapper. Rune alone builds it (D42). The runner makes it for the tests that need it. `make test-rhc` runs its tests (`tests/hs/core`; [testing.md](testing.md), *rhc's Core*), which the level campaign runs (the tag `check`, most of them in `make check`, and `nightly`) |
| `make vm` | `bin/runevm-stack`, and `bin/runevm`, `runtime/register`'s loop for the register bytecode |
| `make vm-asan` | `bin/runevm-stack-asan` and `bin/runevm-asan` with AddressSanitizer/UBSan; `make test-register-asan` runs `tests/lang` on the latter |
| `make vm-tsan` | `bin/runevm-tsan`, `bin/runevm` compiled by clang with ThreadSanitizer, `bin/runevm-tsan-race`, the same with a race planted in it, and the C tests `build/heap_test-tsan` and `build/io_test-tsan`; `make test-tsan` runs `tests/lang` and `tests/runtime` on them ([testing.md](testing.md), *ThreadSanitizer*) |
| `make test-register-jit` | `runtime/register` with every function compiled (`--jit=all`): `tests/lang` (at tier 2 too, and returning by `ret`, `--jit-returns=call`: [plans/native-frames.md](plans/native-frames.md), M7) and the Basis Library suite (`rune:jit`), every program of `tests/lang` and `tests/perf`, `tests/opt/prims.sml` and the compiler compiling itself printing and counting the same interpreted, compiled, with every other function compiled (`--jit-only=odd`, so that calls, returns and raises cross between the tiers both ways) and under `--jit-stress` (tiered up at the lowest thresholds and invalidated every fifth call) and every instruction occurring in them (the oracle `jit` of `tests/runner/oracles.sml`), `runevm --jit-check`, and a recursion 200,000 deep under a machine stack of 1 MB, which holds the driver to never nesting ([plans/jit.md](plans/jit.md), M3-M5); and the kernels of `tests/thunks`, SML programs over the primitives of suspensions in Haskell's reading ([ir.md](ir.md), *Suspensions*), compiled to both bytecodes at each level and run on every engine, tier and collector, as native code, on the census VM and through an image, which must print their `.expected` and count the same (`tests/runner/thunks.sml`); of the tag `check` (the level campaign), a part of it in `make check`. `make RUNE_JIT=0` builds `runtime/register` without the JIT. `RUNEVM_JIT=MODE` in the environment is the mode where no `--jit=` is given |
| `make plans` | print the committed plans again (`rune.plan`, `runeisa.plan`, `runeffi.plan`, and the Rune-only plans `runedoc.plan`, `rhc.plan`, `rprolog.plan`, which no host reads) with the compiler there is, after an edit of a build file they were made from (*How a host gets its list*, below) |
| `make boot` | `bin/rune.rbc` (the compiler compiled by the stage-0 image on `runevm`), the `bin/rune-boot` wrapper that runs it on `runevm`, and `bin/rune` → `rune-boot`; `bin/rune.stack.rbc` is the same compiler in the stack bytecode |
| `make test` | the programs of `tests/lang` and `tests/errors` compiled by `bin/rune-stack` (`bin/rune --target=stack`, written by every `make`, for `RUNE=` if you give one) and run on `bin/runevm-stack`, on the runner (`bin/rune-test run --tier test`; `tests/runner/lang.sml`), and `make test-steps`: the compiler's own tests, the runtime's limits and collector log, `bin/rune-windows vm` (bytecode files and options the VM must refuse with a message) and the C test of the heap. `make test-heap`, `test-gc`, `test-all`, `test-register`, `test-register-jit` and `test-register-native` run `tests/lang` in their ways the same way, each by its tag, and the rest of what they run as `make TARGET-steps` |
| `make test-all` | run the suite with `bin/rune` and with each of the six host builds, which need the hosts (`make hosts HOSTS=all`): the host builds' tests (`compile/HOST/*`, `lang/host-HOST/*`) are of the hosts' suites (`make check-hosts`), never part of `make check` |
| `make isa` | write the tables of the instruction sets and the primitives again from their descriptions in `src/isa`, with `runeisa` built by the self-hosted compiler (`bin/runeisa.rbc` on `bin/runevm-stack`): `runtime/stack/opcodes.def`, `runtime/prims.def`, `runtime/isa.h`, `runtime/stack/opcodes.h`, `runtime/prims_table.h`, `lib/compiler/backend/opcodes.sml`, `lib/compiler/backend/prims.sml`, and the register bytecode's `runtime/register/regs.def`, `regops.h`, `reg_cases.h`, `reg_labels.h`, `jit_emit.h`, `jit_cases.h` and `lib/compiler/backend/regcodes.sml`; they are committed |
| `make check-isa` | fail when one of those files is not what `src/isa` gives, with `runeisa` built by the self-hosted compiler and by MLton, or when a check of the descriptions does not refuse a description made wrong (`runeisa --test`, `src/isa/isatest.sml`): the runner's tests `isa/rune`, part of `make check`, and `isa/mlton`, of MLton's suite (`host:mlton`, `make check-hosts`), which `make check-isa` runs both of (an alias for one release, `bin/rune-test run --tier check-isa`; `isa/mlton` needs `make hosts HOSTS=mlton`) |
| `make codecs` | write again the parts of `lib/compiler/driver/unitbasis.sml`, `lib/compiler/core/midcodec.sml` and `lib/compiler/driver/unitmid.sml` marked as generated, each type's writer, reader, sameness and fingerprint, from the description of the codecs in `tools/codecs/compiler.sml`, with `bin/rune-codecs` ([units.md](units.md), *Codecs*); they are committed |
| `make check-codecs` | fail when one of those parts is not what the description gives, when a field added to a described type does not reach every traversal or one left unmarked is not refused (`rune-codecs --test`), or when a type with a field its description has not compiles and one whose description has it does not write, read, compare and fingerprint it (`rune-codecs --toy`); part of `make check` |
| `make test-ir` | the tests of the intermediate representations (`tests/ir`, [ir.md](ir.md)): the dumps of small programs compiled with the lint of every pass on |
| `make check-levels` | every program of `tests/lang` and `tests/perf` compiled to both bytecodes at `-O0` and `-O2`, whole and in units, with the lint at level 2, the register bytecode's at `-O2` and in units the same bytes as at level 0; every build must print and exit as the stack bytecode's at `-O0`, the register bytecode's at tier 2 of the JIT too |
| `make check-units` | every program of `tests/lang` and `tests/perf` compiled whole and a unit per file, at `-O0`, `-O1` and `-O2`, without the cache of units, through it and from it; all must print and exit the same, the builds through and from the cache be the bytes of the one without it, and the unit files linked or loaded do the same; and the compiler compiled in units compiling itself ([units.md](units.md)) |
| `make test-deps` | the dependency graph: files ordered by the modules they declare and use, each read in the fixity the files before it leave, a cycle refused, a unit that is not well-formed kept where it is written and warned of where others depend on it, a prelude, `strict` and a library warned of once, the graph as DOT, and an entry point with `-I` compiling the files it needs and only those (`bin/rune-scenarios deps`; [units.md](units.md), *The graph*, *Well-formed units*) |
| `make test-dynamic` | dynamic modules: a module through `_dynamic`, with an abstract type, a datatype declared in another order, a polymorphic value and an exception across the boundary, under the interpreter and `--jit=all`; a module of another signature refused; a plugin through `Dynamic.load`; two modules sharing a library's types; a whole program refused (`bin/rune-scenarios dynamic`; [units.md](units.md), *Dynamic modules*) |
| `make test-serve` | the compiler as a service, a prototype: `rune --serve` driven over its standard streams -- the diagnostics of a buffer with errors and without, the type of a function and of a variable at an offset, the requests it refuses (an unknown method, files it has not, an offset that is none), shutdown -- and what a request takes (`serve/*` of `tests/runner/protocols.sml`; the incremental roadmap's M12) |
| `make check-reproducible` | the compiler built from `rune.build` the same bytes in units and whole, without the cache, through a cold cache and warm, by one process and with `-j`, and from a copy of its sources elsewhere; the whole builds `bin/rune.rbc` (the oracle `reproducible` of `tests/runner/oracles.sml`; [units.md](units.md), *Parallel builds*) |
| `make test-build` | build files: a list, a library's exports, the words the language no longer has refused, a build file used twice and elaborated once, the plan of every build file read back as it is printed, the committed plans as the compiler prints them and as a host reads them, the compiler's identity over its closure, an edit of `lib/unicode` through `libraries` giving another and compiler B taking none of A's entries, one per compiler (a second, on a toy, with its own), a stale plan refused, an annotation, a path variable, a virtual module with either implementation and the other's units from the cache, a library's index after six edits that a stale `MANIFEST` once hid, whole, in units and with `--no-cache` through the store that held it, and a damaged record of it, and the errors (`bin/rune-scenarios buildfile`; [build.md](build.md), *A library's index*) |
| `make test-install` | `make install` staged with `DESTDIR` under another prefix, for the bytecode compiler and for the MLton and SML/NJ host builds: every build file and source of each library is installed, and a Basis Library is or the install refuses, the man pages carry the version, the installed `rune`, `runevm`, `runevm-stack`, `runedoc`, `rune-repl` (with `--dap`) and `rune-kernel --install` work from where they landed without naming the tree, `rune --native` makes an executable from the runtime installed with it, and `make uninstall` with the same options leaves no file (`bin/rune-scenarios install`); and that a tree whose `bin/rune-build.rbc` is of another instruction set is refused before anything is written |
| `make test-layers` | a compile and an analysis of `rune.build`, of `examples/virtual/table`'s programs and of `tests/layers/sharing` (a functor's parameter whose datatype two specifications give, MLton's codegen in small) the same static layer, by its hash and each export's, with and without the ABI layer loaded, and five edits that keep the static layer and move the ABI layer each rebuilding the client (`bin/rune-incremental layers`; [units.md](units.md), *The export basis*). `RUNE_LAYER_TREES` adds builds that are not in the tree, MLton's and HOL4's, each a test of its own, run alone (`bin/rune-incremental layers-tree BUILD`) |
| `make test-incremental` | the cache's scenarios: a project edited, reverted, broken, built at two levels, its cache damaged or shared by two compiles, each build holding to what it must compile again (`tests/incremental/SCENARIOS.md`), and a project edited mechanically, each warm build the bytes of compiling everything (`bin/rune-incremental mutate`), and the independent checks of the cache ([testing.md](testing.md), *The checks of the cache*) |
| `make test-cache-random` | the random edits at length, every warm build verified: what a change to a key runs |
| `make test-cache-mutants` | the mutants of the cache alone, each against the checks that must see it; `make test-compiler-mutants` includes them |
| `make test-rhc-mutants` | rhc's mutants (`tests/runner/hsmutantlist.sml`), each built into an rhc of its own and held to the jobs it names; `make check` prepares them and the level campaign builds the first, a canary of the sources; their runs are in no level |
| `make check-hs98 OLD=...` | 98 mode held (the haskell2010 roadmap's M3): this tree's rhc, or `NEW`'s, against `OLD`'s, each a tree or a commit, in Haskell 98 mode on `tests/hs/lang` (both targets, `-O1` and `-O2`), `errors`, `accept`, their views, D56's run set, the snapshot and the vendored files with pragmas, every difference failing but those `EXPECT` names by a decided exception (`tests/runner/hsstanding.sml`; [testing.md](testing.md), *98 mode held*); not part of `make check` |
| `make hs-manifest` | write `tests/hs/manifest.tsv` again, 98 mode's manifest of hashes (canonical Core, refusals, views), from what this tree's rhc says, for a commit that moves an item by a decision; the nightly `hs-standing/manifest/*` holds the tree to it ([testing.md](testing.md), *98 mode held*) |
| `make test-repl` | the REPL's transcripts on every mode of the JIT ([repl.md](repl.md)) |
| `make test-terminal` | programs on a terminal: the scripts of `tests/terminal` on the runtime pseudo-terminal and SML screen emulator; native ConPTY on Windows ([testing.md](testing.md), *Programs on a terminal*) |
| `make test-diagnostics` | diagnostics rendered with colour and excerpts (`tests/diagnostics`), and the contrast of the palette (`tests/color`) ([diagnostics.md](diagnostics.md)) |
| `make docs` | write the documentation of the libraries, `docs/lib`, with `bin/runedoc`, including `docs/lib/README.md`, the overview of them; it is committed, and `make check-docs` fails when it is not what the sources give (`runedoc --check`) |
| `make test-doc` | run the tests of the documentation generator with `bin/runedoc`, a test each on the runner (`doc/*`, `tests/runner/tools.sml`); `bin/rune-test run --accept 'doc/NAME'` rewrites what one expects |
| `make test-register-native` | `tests/lang` with every program made native code by `bin/rune --native` and run by `bin/runevm --native` ([native.md](native.md); `tests/native-skip.txt` lists what it leaves out and why), as it comes and under the low-pause collector with a cycle of incremental marking always under way (`--gc-stress-cycles`), for the barrier in native code, and the oracle `aot`, which holds the native code to what the VM prints and allocates; the executables, their debug information and the faults of the format are `native/exe/*` and `exe/*` (`bin/rune-test run 'native/* | exe/*'`). Linux on x86-64 only; elsewhere the tests are skipped. The ways under a collection before every `GC_STRESS`-th allocation and on a VM built with the sanitizers are in `make test-stress` and `make test-register-asan` |
| `make test-heap` | the collector and its hooks ([runtime.md](runtime.md), What is in place for the collector; [plans/heap-layout.md](plans/heap-layout.md), M7; [plans/garbage-collector-v2.md](plans/garbage-collector-v2.md), M2 and M3): the C test of them (`tests/runtime/heap_test.c`) on the runtime as built, with `-DRUNE_GC_BITS` and with `-DRUNE_BARRIER_CARDS`; `tests/lang` on `bin/runevm-gcbits`, whose collector sets the header's four bits on every object it copies, as it comes and with every function compiled and a collection at every 101st allocation; `tests/lang` on `bin/runevm-cards`, whose barrier also marks a card of the process's table; and `tests/lang` with the heap checked before and after every collection (`--gc-verify`), in a heap of 64 KiB with a nursery of 8 KiB. The C tests are in `make check`, the runs of `tests/lang` of the tag `check` (the level campaign), a part of them in `make check`; the C test on the runtime as built is part of `make test` too |
| `make test-gc` | the two collectors ([runtime.md](runtime.md), *The garbage collector*): `tests/lang` under `--gc throughput` and `--gc low-pause` on both VMs with the heap checked before and after every collection of a heap of 64 KiB and a nursery of 8 KiB (`--gc-verify`), under the low-pause collector with every function compiled and a collection at every 101st allocation, under each with the old space compacted at every full collection (`--gc-compact`), and on both VMs under the low-pause collector with a cycle of incremental marking always under way and the heap checked at every minor collection (`--gc-stress-cycles`). Of the tag `check` (the level campaign), a part of it in `make check` |
| `make test-register` | the suites through `runtime/register`'s first loop ([bytecode.md](bytecode.md), The register bytecode; [plans/middle-end.md](plans/middle-end.md), M5): `tests/lang` compiled by `bin/rune` (`bin/rune --target=registers`) and run by `bin/runevm`, the check that every program of `tests/lang` and `tests/perf` allocates on `runtime/register` what it allocates on `runevm-stack` and that the compiler on `runtime/register` makes the bytecode it makes on `runevm-stack`, with the check that the collector drops a waiting frame's dead registers and keeps its live ones at every tier (the oracle `register` of `tests/runner/oracles.sml`; `tests/register/dead-roots.sml`), and the Basis Library suite in the `rune:new` configuration; of the tag `check` (the level campaign), most of it in `make check`. `make perf-check` holds `runtime/register` to the budgets of `tests/perf` and `runevm-stack` to those of `tests/perf/stack` (`bin/rune-budget --stack`) |
| `make vm-census` / `make test-census` | `bin/runevm-census`, the census VM ([census.md](census.md)): `runtime/register`'s loop with the hooks of `runtime/census/census.h`, which writes a trace of every allocation, field, store into an object and death, and at every sample the stack and the instruction count; `test-census` runs it beside `bin/runevm --jit=off` on a program of `tests/perf` and checks the same `--count` line and output, that the trace accounts for every byte and object the count reports, the trace's consistency with the SML reader, summary mode and static census (`tests/runner/heapchecks.sml`); part of `make check` |
| `make bin/rune-topology` | the tool that prints the machine as the runtime reads it: its hardware threads, what the process may use, the tree of its cores, caches and memory nodes ([runtime.md](runtime.md), *The machine*); `make bin/rune-topology.exe` the one for Windows |
| `make heapsim` / `make check-heapsim` / `make check-gcsim` | `bin/heapsim`, `bin/heapsim-gen` and `bin/gcsim`, the simulators that replay a census trace under models of collectors ([tools/heapsim/README.md](../tools/heapsim/README.md)); `check-heapsim` holds heapsim's copier to an exact one on synthetic traces and to `bin/runevm --stats` at five heap settings on compile-sigs and intinf_fact, whose traces it makes (`tests/runner/heapchecks.sml` and `censustrace.sml`), and `check-gcsim` holds gcsim's models to traces whose answers are known in closed form and to heapsim's models (`tests/runner/heapchecks.sml`); both part of `make check` |
| `make check-cross` | compile every test, example and Basis Library suite program, the compiler and `runedoc` with all six builds and compare the bytecode (but `smlnj32`'s where the compile is in units: its broken `Word64` gives its hash, `Pickle.hash`, other values, which a program that keeps its units' identities carries; [plans/functors-units.md](plans/functors-units.md), D11), where a build of a host whose compiler fails a check now and then may fail it as `tests/cross/deviations.txt` says (a `HOST-FLAKY` line, told and not a failure; its bytes compared where it compiles: [testing.md](testing.md), *Expectations*), and the native code each build makes of the same programs with `--native` (`cross/@native`) (the oracle `cross` of `tests/runner/oracles.sml`); the tests `cross/*`, the hosts' suite `host:cross`, which needs all six hosts (`make hosts HOSTS=all`; `make check-hosts HOSTS=cross`), never part of `make check` |
| `make check-docs` | verify docs, tests and `.def` files are in sync, that the library's signatures have the tokens of their transcriptions, that the comments of `lib/basis` and `src` are in the language of doc comments (`runedoc --lint`, [doc-comments.md](doc-comments.md)), that `docs/lib` is up to date (which includes `docs/lib/README.md`, and that the Basis Library suite has a check for every specified member of every structure: `runedoc` reads the suite's labels), and that the structures the library says implement a signature are the ones the suite matches against it (`bin/rune-doc-check docs-claims`), and that the notes of the documentation and `tests/basis/deviations.txt` agree (`bin/rune-doc-check docs-notes`) |
| `make test-basis` | run the Basis Library suite (`tests/basis`) with `bin/rune` |
| `make perf-check` | verify the performance budgets of `tests/perf`: instructions executed and bytes and objects allocated (`runevm --count`, Rune as shipped) by benchmark programs, by the compiler compiling `examples/hello.sml`, the bootstrap and programs that scale the module language, and by `runedoc`, each with `RUNE_CACHE` empty so that a library's index is read from the frozen layer alone, as a first compile reads it, each at most 10 % above the recorded value, and the growth of the instruction count from n to 4n (`scale N EXPONENT`; for a compile of a generated program, `scale KIND ARGS... EXPONENT` names a bigger one, and the growth is by the applications of functors static interpretation would elaborate in each, which the generator writes on the program's first line: the expansion's copies held to linear, `compile-funnest*` and `compile-funapp*`); then the same on `runevm-stack` against `tests/perf/stack`. The numbers are the same on every machine. `sh bin/rune-budget --update` (and `--stack --update`) records new values after a deliberate change |
| `make bootstrap` | compile the compiler with `bin/rune` and check the result equals `bin/rune.rbc`, and again with `--target=stack` against `bin/rune.stack.rbc` |
| `make check` | the level milestone of all of the above, about 16 minutes: `make` builds the compilers and VMs and `make bin/rune-test` the runner (which `make` alone does not build: make it before running `bin/rune-test` by hand), and `bin/rune-test run --level milestone` makes what each test the level holds needs before it starts (`Test.needs`) and runs each of them as a test of the runner, at once where they share no files ([testing.md](testing.md), *Running the tests*, *Levels* and *What a test needs made*). `make check-tools`, an alias for one release, builds everything the tests need in one make |
| `make check-campaign` | all of the above but the hosts' tests, about 11 h at `-j 8`: the level campaign (`bin/rune-test run --level campaign`), at a campaign's close, made as `make check` makes ([testing.md](testing.md), *Levels*) |
| `make check-hosts` | every host's test, the level nightly less the campaign and `measure` ([testing.md](testing.md), *Hosts*): the hosts' suites (the tests tagged `host:NAME`: each host's build of the compiler compiling and running the tests, its Basis and library runs, the outside oracles of rprolog, rscheme and the libraries, and `cross/*`, which compares the seven builds), each host's matrix with its report (`matrix/report/HOST`, `tests/out/matrix/report-HOST.md`); `HOSTS=mlton` (or several names) runs those suites alone, with what they wait for. A missing host is an error here. Each night, and at a campaign's close |
| `make doctor` | check that the tools Rune's own targets need are installed and work, and print how to install missing ones; `SCOPE=all` checks the hosts' too |
| `make matrix-quick` | the Basis Library suite on Rune and on Rune's library compiled by each host (the `xc1` configurations), which needs the hosts (`make hosts HOSTS=all`); the hosts' (`make check-hosts`), not part of `make check` |
| `make matrix` | `matrix-quick` and the suite on each host's own library |
| `make perf` | the wall-clock times of the programs of `tests/perf` in the configurations of the matrix (`PERF_CONFIGS` selects others), one at a time, in `tests/out/perf/wall.md`; `rune` is Rune as shipped (`bin/rune` on `bin/runevm`), the stack VM `rune:stack` ([performance.md](performance.md)); not part of `make check` |
| `make install` | install `rune`, `runevm`, `runevm-stack`, `runedoc`, `rune-repl` with `rune-dap` and `rune-kernel` where they are built, the basis library, the man pages and the shell completions under `PREFIX` |
| `make uninstall` | remove them again |
| `make dist` | write the Linux archive, Windows archive and VS Code VSIX ([Distribution](#distribution)) |
| `make test-dist` | check those archives with stand-in binaries; in the level campaign, most of it in `make check` |
| `make airgap-kit` | write `dist/rune-big-<version>.tar.gz`, the air-gap kit ([testing.md](testing.md), *The air-gap kit*): the Linux x86-64 part of the archive with `runevm-stack` and the kit's case program in both bytecodes and as a native program; it refuses a binary that needs a glibc newer than 2.34 (`AIRGAP_GLIBC_MAX`); `AIRGAP_VM=bin/dist/runevm` ships the distribution's VM; not part of `make check` |
| `make test-airgap-kit` | make the kit, run it here at `--scale 1024 --mem-gb 4` and hold its summary line to `tools/airgap/expected`; Linux x86-64 only, and 4.5 GiB free; not part of `make check` |
| `make clean` | remove `bin/`, `build/`, generated files and test output |

`bin/rune` runs on the VM and is about 35× slower than a host build, which
shows in the test targets (the suite takes about 15 s at `-j16` instead of
3 s). While iterating, `make quick` and `bin/rune-test run --level
milestone --changed` run what a change needs ([testing.md](testing.md),
*Levels*). Every target that runs the compiler takes it from `$(RUNE)`, so
`make test RUNE=bin/rune-mlton` runs the same suite with the MLton build,
where MLton is installed (`make hosts HOSTS=mlton`). `RUNEVM=` selects the
VM the same way.

Make runs recipes, and the test scripts run test programs, in parallel on
all available CPUs; `make JOBS=4 check` limits that to 4 (`bin/rune-test`,
`bin/rune-suite` and the oracle `cross` of `tests/runner/oracles.sml` take `-j N`).

The matrix targets are described in [basis-compat.md](basis-compat.md) and
`tests/basis/README.md`. `RUNE_HOSTS` (or `make HOSTS_DIR=...`) is where the hosts
are; `MLTON`, `MLBUILD`, `SMLNJ`, `MLBUILD32`, `SMLNJ32`, `MLBUILD_DEV`,
`SMLNJ_DEV`, `POLY` and `POLYC` name their commands one by one.

`CC=clang make vm` selects another C compiler. `BOOTHOST=smlnj-legacy make` picks
that host to compile stage 0. With `BOOTHOST` unset, the bootstrap compiler
is the Rune release, then Poly/ML, then MLton. The release compiles the
current sources against the Basis shipped in the release.
`BOOTHOST=previous make` takes the previous `bin/rune.rbc` for stage 0 when
the instruction set (`ISA_OUT`) is the one it was built with
(`build/bootstrap/previous.isa`), and the release otherwise.

## Windows

`make windows` builds the VMs for Windows with mingw-w64, for 64 bits,
`bin/runevm-stack.exe` and `bin/runevm.exe`, and for 32 bits,
`bin/runevm-stack32.exe` and `bin/runevm32.exe`. `make test-windows` runs the
language suite and `tests/runtime` on all four (`bin/rune-test run --tier test-windows`, with
the stack bytecode of `bin/rune-stack` and once with the register bytecode of
`bin/rune`), then the Basis Library suite on each.
Neither is part of any other target: `make check` never compiles
`runtime/sys/sys_win.c`, and nothing else in the tree depends on it. The toolchains
have to be installed (`x86_64-w64-mingw32-gcc` and `i686-w64-mingw32-gcc`,
which `WINCC` and `WINCC32` override; `make doctor` says whether they are),
and running the result needs Windows -- or WSL, which starts an `.exe` for
you, which is how it was developed and tested.

Only the VM differs: the compiler, the library and the bytecode are the ones
everything else uses, so the suite is compiled once, with the ordinary
`bin/rune`, and run on each VM. A value is 64 bits wide on both VMs, so
`Int`, `Word` and the positions of files are the same as on any other; the
32-bit VM computes with SSE2, as the 64-bit one does, and is linked
large-address-aware, which gives it 4 GiB of address space under 64-bit
Windows. The link is refused if an `.exe` imports a DLL of the toolchain
rather than of Windows.

`make native-runtime-windows` builds the 64-bit register VM once more, as
`build/x86_64-windows/librunevm.a`, which `rune --native=x86_64-windows -o
PROG.exe` links a program's native code with, on Linux as on Windows, and
beside it `native-link.txt`, the table of what it imports of Windows' DLLs
(`runtime/register/README.md`, *Native executables*). Such a program needs
nothing of mingw-w64 to be made nor to run, and no VM. `make test-windows`
runs `tests/aot` and `tests/perf` made so, and the compiler, which compiles
itself there to the bytes of `bin/rune.rbc`
(`bin/rune-test run 'windows/exe/*'`).

The runner starts the VMs in a directory on the Windows side
(`$RUNE_WINDOWS_DIR`, or one for each tree under `rune-test-windows` in the
`TEMP` directory of Windows, so that two worktrees can run the tests at
once; `bin/rune-windows directory`), not in the tree, which WSL would hand them as
a network path, and passes `TZ` to them through `WSLENV`. It also runs a few programs with
`--count` on each VM and on `bin/runevm-stack`: the counts must agree.

`runtime/sys/sys_win.c` gives what Windows has -- the clock, the calendar, files,
directories, descriptors, the environment and running a command -- and
answers `ENOSYS` for what it does not do. Returned paths use native drive
and UNC syntax, such as `C:\Users\...`; `OS.Path` recognizes both Windows
separators and the volume. `OS.FileSys.getDir` and `fullPath` return
canonical paths including the volume. `/dev/null` is `NUL` and `/dev/tty`
the console, each to read or to write. The standard streams are put in binary mode before
`main` runs, since a Rune string is bytes and a `\n` must stay one.

Paths, arguments, environment variables and the text of the `Windows`
structure use wide APIs, converted as WTF-8: UTF-8 for Unicode, with lone
UTF-16 surrogates preserved. Other malformed input raises `OS.SysErr` with
`ilseq`. Long filesystem paths use extended prefixes and growing buffers;
Rune needs no UTF-8 manifest or machine-wide long-path setting. Native
process and Shell limits remain. `make test-windows-text` runs the native
wide-API oracle and compiler/fork probes on all four VMs, and is included in
`make test-windows` ([the Windows plan](plans/windows.md)).

Windows has no `fork`. `Posix.Process.fork` starts a second VM instead and
hands it everything of this one: the heap, the stacks, the program, and the
descriptors, sockets and directory streams (`runtime/image.c`); the child carries
on from the `fork` as a copied process would. `runevm --emulate-fork` takes
the same path on Linux, so that `make check` tests the image
(`tests/lang/rt.fork_image`), which the Windows suites cannot do under ASan.

**What a fork of this kind costs**, measured with `--emulate-fork` on a
64-bit Linux VM, best of five runs of twenty forks: about 30 ms, and about
3 to 4 ms for each MB of live heap -- so 30 ms with nothing live, 93 ms with
16 MB and 267 ms with 64 MB, against 0 to 2 ms for a real `fork`. Most of the
fixed part is starting a process; the rest is the image through a pipe.

The child checks the program in the image as it would a `.rbc`, since
`Runtime.restore` means an image can now come from a file rather than only
from a parent (`runtime/loader.c`, `validate_program`). That check costs about
3 µs for each KB of code: 14 µs for a program of the size of
`examples/hello.sml`, and 1.5 ms for `bin/rune.stack.rbc`, which at 479 KB of code
in 2,343 functions is the largest program in the tree. Against the 30 ms a
fork costs anyway that is under a tenth of a percent for an ordinary program
and about 5% for the largest, so there is no way to turn it off: an image that
is not checked is a way to run code that was never loaded.

Both VMs run every program of `tests/lang`; `tests/windows-skip.txt` names
those to leave out, with a reason for each, and is empty. The checks of the
Basis Library suite that do not pass are the `WINDOWS` lines of
`tests/basis/deviations.txt`, each saying what Windows does instead.

A healthy `make test-windows` takes about 11 minutes with 16 jobs
(2026-10-13). For each of the four VMs it reports all 281 programs of
`tests/lang` passing with none skipped, and `tests/runtime` 30 of 30; the
64-bit register VM runs both twice, at tier 1 and at tier 2. Of the
139,287 checks of the Basis Library suite, 194 fail on the stack bytecode
and 195 on the register bytecode, every one of them explained by a
`WINDOWS` line, and 6 are skipped as POSIX's alone. The tests of the
terminal, the debug adapter and the Jupyter kernel pass too.

Native Windows acceptance includes the compiler running on the Windows
VMs with Unicode and WTF-8 filenames (`make test-windows-text`). The
Windows suites require a native Windows host or WSL; they do not run in
continuous integration.

## MSYS2

The tree also builds on Windows itself, in a UCRT64 shell of
[MSYS2](https://www.msys2.org) (`MSYSTEM=UCRT64`; MINGW64 and CLANG64 work the
same way), with the packages

```
pacman -S --needed make git diffutils patch unzip \
  mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-gmp mingw-w64-ucrt-x86_64-python
```

`make hosts` fetches the Rune release and MLton's release for the shell's
environment, which is the only SML host there (`HOSTS=all` is the same):
SML/NJ, Poly/ML and MLKit are not fetched under MSYS2.
Their links in the hosts directory are links of Windows, which need the
Developer Mode of Windows or an administrator. Then `make` builds
`bin/rune-mlton`, the VMs, the self-hosted compiler and `runedoc`.
The runner does not run there (below), so the self-hosted compiler is held to
reproducing itself by hand, as the oracle `bootstrap` of
`tests/runner/oracles.sml` holds it:

```
make bin/rune.rbc bin/rune.stack.rbc
bin/rune-boot --build rune.build --whole --no-cache -o build/rune.stage2.rbc && cmp bin/rune.rbc build/rune.stage2.rbc
bin/rune-boot --target=stack --build rune.build --whole --no-cache -o build/rune.stage2.stack.rbc && cmp bin/rune.stack.rbc build/rune.stage2.stack.rbc
```

What is different there:

* The compiler of a MinGW environment makes programs of Windows, so the VMs
  are built with `SYS=win`, with mingw-w64's `printf` and the libraries of
  Windows that `runtime/sys/sys_win.c` calls, as `make windows` builds them; they
  are `bin/runevm.exe` and `bin/runevm-stack.exe`. `rune --native -o PROG.exe`
  links with what `make native-runtime-windows` makes, which `make` does not
  make by itself.
* Git for Windows sets `core.autocrlf`, which would check every file out with
  a CR before each LF; `.gitattributes` keeps them as they are stored. A file
  Git wrote before `.gitattributes` said so, in a checkout or a rebase from a
  commit without it, keeps its CRs: `git ls-files --eol` names it `w/crlf`,
  and `git checkout-index --force` of it writes it again.
* The runner, `bin/rune-test`, on which `make test`, `make quick`, `make
  bootstrap` and `make check` run their tests, starts each test with
  `/bin/sh`, and a test starts the wrappers of `bin/`, which are scripts of
  `sh`. A VM of Windows starts neither: `runtime/sys/sys_win.c` starts a
  program of Windows, or a batch file through `cmd`, and `/bin/sh` is a path
  of MSYS2 alone. Every test of the runner ends `not started`; what `make
  test` runs before it, `make test-steps` (`tests/runtime` and
  `build/heap_test`), passes.
* MLton's basis under MinGW opens a `TextIO` stream in text mode and gives
  every file of a drive the same `OS.FileSys.fileId`, so the compiler writes
  its bytecode and its lists of units with `BinIO`, and trusts
  a file's id only where it tells the output from its directory.
* The MSYS2 runtime rewrites what a native program is given: the retired
  `tests/run-tests.sh` passed 350 of the 352 programs of `tests/lang`, and
  the two others failed for that alone. `rt.args_name` passes the VM
  `--name /usr/local/bin/tool`, which arrives as
  `C:/msys64/usr/local/bin/tool`; and `basis.date_local_before_1970` runs in
  the zone `TZ` names, which MSYS2 drops for a native program when it has
  the rules of summer time after a comma, so the VM keeps the zone of Windows.

Nothing of this runs in continuous integration, and `make check` does not
run there: its tests are the runner's, which starts none of them (above).

## Another machine's VM

`make check` builds the VMs for this machine alone, so it says nothing about a
machine of another width or another order of bytes. `make portability` builds
them for two more, both Linux, so that only the VM differs:

| | |
|---|---|
| `bin/runevm-stack32`, `bin/runevm32` | a 32-bit x86, where a pointer is four bytes and the System V ABI aligns an `int64_t` to four |
| `bin/runevm-stack-ppc64`, `bin/runevm-ppc64` | a 64-bit PowerPC, big-endian; a wrapper that runs `bin/runevm-stack-ppc64.bin` (`bin/runevm-ppc64.bin`) under `qemu-ppc64`, as `bin/rune-mlton` wraps its payload |
| `bin/runevm-aarch64` | a 64-bit ARM, the register VM with its JIT (plans/jit.md M12, the second target of the code it makes); a wrapper that runs `bin/runevm-aarch64.bin` under `qemu-aarch64` |

The PowerPC and the ARM ones are built with clang, which cross-compiles
without a gcc for the target, using the linker and the headers of a sysroot
(`PPCROOT`, by default `/usr/powerpc64-linux-gnu`; `A64ROOT`,
`/usr/aarch64-linux-gnu`: the packages `libc6-dev-arm64-cross`,
`libgcc-13-dev-arm64-cross` and `binutils-aarch64-linux-gnu`). `make doctor
--scope portability` says what is missing and what to install.

That ARM VM is a cross build from another machine. On aarch64 Linux,
`make bin/runevm` is the host build and links the same encoder
(`JIT_SRCS_A64`: `runtime/register/jit/a64.c` and `asm_a64.c`). The x86-64
encoder stays on the host when the host is not aarch64, and on the 32-bit,
PowerPC and Windows VMs, where it also supplies `as_*` for a machine the
JIT does not target. GitHub Actions runs the host build on
`ubuntu-24.04-arm` (`.github/workflows/aarch64.yml`), and in a second job
the compiler with it, whose native code for that machine and executables
(`make native-runtime-aarch64`) it holds to the VM.

`make test-portability` runs `tests/lang` and `tests/runtime` on each, once with
the stack bytecode on `bin/runevm-stack32` and `bin/runevm-stack-ppc64` and once with
the register bytecode on `bin/runevm32`, `bin/runevm-ppc64` and
`bin/runevm-aarch64`, and the Basis Library suite as the configurations
`rune:linux32`, `rune:ppc64`, `rune:linux32-new`, `rune:ppc64-new` and
`rune:aarch64-new`; and the JIT's oracle (the oracle `jit` of `tests/runner/oracles.sml`) on the
ARM VM, every mode of its JIT against its interpreter. Then two things no
single VM can show:

* the counts of `--count` must agree **to the byte** on every VM of a bytecode,
  the stack's and the register one, and on this machine's. They are the instructions executed and the bytes and objects
  allocated, and they depend on the program and its input alone, so a VM that
  lays out a value differently says so here.
* an image of `Runtime.save` must cross **in every direction**: each VM writes
  one and each of the others reads it. The program prints its answer before
  saving and again once restored, so the two are compared with each other.

The PowerPC and ARM VMs are linked with an rpath as well as `-L`, so that they load both
when the wrapper starts it and when the kernel does. That second way is what a
fork by a second VM needs: it starts the child by exec of the VM's own binary,
and qemu-user does not emulate a program it is handed by exec -- the kernel has
to know what a PowerPC or ARM binary is, which means qemu registered under
`/proc/sys/fs/binfmt_misc`. On WSL systemd will not do that for itself, since
it ships `ConditionVirtualization=!wsl` for `systemd-binfmt.service` to keep
its own `WSLInterop` registration, which `make test-windows` needs; register
qemu beside that one rather than by starting the service, which flushes every
registration first (`tests/portability-skip.txt` has the command). Without it
the runner's capability `qemu` is missing, and the tests under qemu are not
run (`bin/rune-test doctor --tier test-portability` names the command),
since the child would never start and the parent would wait for it for
ever; `make doctor` checks the registration too. It does not survive a restart of WSL
unless the boot command in `/etc/wsl.conf` redoes it.

It found two bugs when it was written. A `Value` was 12 bytes on a 32-bit
Linux, where the ABI aligns an `int64_t` to four and every other target
Rune builds for aligns it to eight -- so every object of the heap was a
different size there, the counts disagreed, and an image would not have
crossed; the padding was written out then, and a `Value` has since become
one 64-bit word on every target ([runtime.md](runtime.md)). And
`runtime/sys/sys_posix.c` asked for `_POSIX_C_SOURCE` alone, under which an older
glibc's headers do not declare `realpath`.

Nothing here is part of `make check`, and nothing here is Windows: the VMs of
Windows are `make test-windows`, which carries an image between Windows and
this system in the same way.

## Installing

`make install` copies a built tree into `PREFIX`, which defaults to
`/usr/local` when the effective user is root and to `~/.local` otherwise:

```
$PREFIX/bin/rune                     wrapper: runevm + rune.rbc + --lib + --runtime
$PREFIX/bin/rhc                      wrapper: runevm + rhc.rbc + --share + --snapshot + --runtime (when built)
$PREFIX/bin/runedoc                  wrapper: runevm + runedoc.rbc + --lib
$PREFIX/bin/rune-repl                wrapper: runevm --restore rune-repl.img; `rune -i` too
$PREFIX/bin/runevm                   the VM: the register bytecode, with its JIT
$PREFIX/bin/runevm-stack             the VM of the stack bytecode
$PREFIX/lib/rune/rune.rbc            the compiler
$PREFIX/lib/rhc/rhc.rbc              the Haskell 2010 and Haskell 98 compiler (when built)
$PREFIX/lib/rhc/haskell98/           rhc's Haskell 98 Prelude and libraries (when built)
$PREFIX/lib/rhc/haskell2010/         rhc's Haskell 2010 Prelude and libraries (when built)
$PREFIX/lib/rhc/runtime/             the runtime layer both libraries take (when built)
$PREFIX/lib/rhc/rhc.layer/           rhc's precompiled snapshot of both libraries (when built)
$PREFIX/lib/rune/runedoc.rbc         the documentation generator
$PREFIX/lib/rune/rune-repl.img        the REPL, saved once started (docs/repl.md)
$PREFIX/lib/rune/runtime/            librunevm.a and native-link.txt, what
                                     `rune --native -o PROG` links a program
                                     with, and in x86_64-windows/ what it does
                                     for Windows, in aarch64-linux/ for AArch64
$PREFIX/lib/rune/basis/              library.build and the basis library sources,
                                     README.md, the overview runedoc reads
$PREFIX/share/man/man1/              rune.1, runevm.1, runevm-stack.1, runedoc.1
$PREFIX/share/bash-completion/completions/rune, runedoc
$PREFIX/share/zsh/site-functions/    _rune, _runevm, _runedoc
```

The installed `rune` and `runedoc` derive the library path from their own
location (`$(dirname $0)/../lib/rune`), so the tree can be moved or staged.
`runedoc` is installed when it is built, which `make install` sees to:
`runedoc --library ./mylib --out docs/mylib` documents a library of your own
on top of the installed Basis Library (`man runedoc`), and `runedoc --library
basis --out DIR` writes the pages of the Basis Library, without the test
inventory, which needs the suite of the sources. `rune --native -o PROG`
links a program with the two files of `runtime/` alone, needs no C compiler
where it runs, and is there where they are built, on Linux on x86-64;
`--native=x86_64-windows` and `--native=aarch64-linux` where `make
native-runtime-windows` or `make native-runtime-aarch64` was run before the
install. An install over an older one removes what that installed of
`runeopt`, which `rune --native` replaced ([native.md](native.md)). Installed
in the same way is the REPL, `rune-repl`, which `rune -i`
starts ([repl.md](repl.md)).

* As a normal user `make install` builds whatever is missing first.
* As root it builds **nothing** — it installs `bin/` as it stands and fails if
  it is empty. So the sequence is `make && sudo make install`, and a root
  install never leaves root-owned files in the checkout. A
  `bin/rune-build.rbc` that `bin/runevm` refuses, one of before a change of the
  primitives, it refuses too, before it writes anything: `make
  bin/rune-build.rbc` as a normal user.
* `make install PREFIX=/opt/rune` installs elsewhere; `DESTDIR=/tmp/stage`
  stages the whole tree under another root for packaging.
* `make install HOST=mlton` installs the MLton host build instead of the
  bytecode compiler: `$PREFIX/bin/rune-mlton` with its payload in
  `$PREFIX/lib/rune`, and `rune` as a symlink to it. `HOST=polyml`,
  `HOST=mlkit`, `HOST=smlnj-legacy` and `HOST=smlnj-dev` work the same way (an SML/NJ host installs the heap image, which runs
  with the SML/NJ that `make hosts HOSTS=smlnj-legacy` or `HOSTS=smlnj-dev` installed). `runevm` is installed either way, since it runs
  what the compiler produces.
* `make uninstall` (with the same `PREFIX`, `DESTDIR` and `HOST`) removes it.

`scripts/install.sh` does the work and takes the same settings as
`--prefix`, `--destdir`, `--host` and `--uninstall`.

An install also retains `lib/rune/rebuild`: the register VM's source and
transitive headers, compiler/link flags, binary and source hashes, and a
Standard ML relinking tool. Copy that directory to a writable location and run
`./rebuild` to relink the VM using its retained bytecode and matching VM. The
README also documents the independent native MLton build from retained sources. A pinned GMP install includes the
verified source archive, installed header/static library, license notices,
provisioning record and exact build recipe. The accompanying README describes
rebuilding GMP with the recorded target and options. Checked system builds
retain their known configuration and explicitly unknown source/build options.
GMP-free installs do not bundle a GMP library or source archive. This material
is removed with the rest of the installation by `--uninstall`.

On native MSYS2 builds, the provenance recorder and package builder resolve
the `.exe` file produced for a make target named without that suffix.

The installer verifies that the VM, runtime source and dependency artifacts
match their build records before packaging them; build again if they differ.
Staged installation, relocation to a path containing spaces, native output,
source relinking and removal are checked by `bin/rune-intinf install --mode sml` and `--mode gmp` in the
release acceptance sequence. Release builds must use the pinned provisioning
commands above; installing a checked system build does not turn it into a
pinned release.

## Distribution

`make dist` writes `dist/rune-<version>-linux.tar.gz` and
`dist/rune-<version>-windows.zip`, plus
`dist/rune-language-server-<version>.vsix` for VS Code. `<version>` is the version in
`runtime/version.h`. Each archive holds the register VM for every machine
of that system, under `runtime/<arch>/`, the compiler `lib/rune/rune.rbc`,
the REPL image, `rhc` (`lib/rhc/rhc.rbc`) with its libraries (`lib/rhc/haskell98`,
`lib/rhc/haskell2010` and the runtime layer both take, `lib/rhc/runtime`) and
precompiled snapshot of both (`lib/rhc/rhc.layer`),
and every library under `lib`: its build files, its
sources, and `README.md` where the library has one, from which a compile
derives its index ([build.md](build.md), *A library's index*), and the
frozen layer, `lib/rune/cache`, which holds the indexes of the libraries
it holds. Local build and cache directories (such as `.cm`, `.rune`, `.rhc`,
`MLB` and `__pycache__`) and stray compiled outputs are excluded when walking
source and asset trees. The Linux machines
are `x86_64`, `i686`, `aarch64` and big-endian `ppc64`. The Windows
machines are `x86_64` and `i686`.

Both archives also hold what `rune --native` links an executable with
([native.md](native.md), *The targets*), so that an installed release makes
native executables with no C compiler, assembler or linker: the runtime as an
archive, `librunevm.a`, and the table of what it imports, `native-link.txt`,
in `lib/rune/runtime` for `x86_64-linux` and in `x86_64-windows` and
`aarch64-linux` under it. Each is for its target whatever machine `rune` runs
on, and they are small beside the rest (compressed 0.9, 0.7 and 0.8 MB, of
some 140), so each archive has all three: a release for Linux makes a program
for Windows, and the other way round. The installed wrappers name the directory
(`--runtime`), those of `rhc`, `rprolog`, `rscheme` and `rlisp` too. `make
native-runtime-dist` makes them in `build/dist/TARGET`.

The ARM and PowerPC VMs in the archive are linked with
`/lib/ld-linux-aarch64.so.1` and `/lib64/ld64.so.1`. The qemu builds from
`make portability` keep the sysroot interpreter and are not the ones shipped.

The VMs built on x86-64 glibc are meant to start on glibc 2.34 (RHEL 9's). A
binary asks for the newest version of each symbol it uses, and glibc 2.38 gave
`fmod`, `strtol` and the `scanf`s new ones, so `runtime/sys/glibc_floor.h` binds
them to the older ones, which do the same for the VMs
(`-DRUNE_NEWEST_GLIBC` leaves them alone, and so does a build with a
sanitizer, whose library has some of them too). `make
airgap-kit` checks every binary it ships against that bound and names any symbol
past it. An executable that `rune --native` makes asks for the versions the
runtime's table names, so the bound is its too: the kit's check reads the
table, and so does `scenarios/dist/native`.

Each of those VMs is linked to the pinned static GMP, under
`build/deps/gmp/{native-dist,linux32,ppc64,aarch64,windows64,windows32}`.
`make dist` builds a missing package (`gmp-dep-dist-native`,
`gmp-dep-portability`, `gmp-dep-windows`) and refuses a VM that still
needs `libgmp.so`. The development `bin/runevm` follows `GMP=auto`, which
on this machine links the shared system library; the archive ships
`bin/dist/runevm` instead. The three runtimes of `rune --native` have the
same GMP in them, so an executable made by a release needs no `libgmp`, where
one made in a tree on this machine needs `libgmp.so.10`; `make-dist` refuses
a runtime without it.

GMP is not Rune's: it is under the GNU LGPL, version 3, or the GNU GPL,
version 2. Both archives have the texts of its licence and a note of what has
GMP in it in `lib/rune/licenses/gmp`, which an install copies; `make-dist`
(`--gmp-license DIR`) makes none without them. Whoever passes on an archive,
or an executable that a release made, passes on GMP with it, and has that
licence to keep.

`install.sh` on Linux and `install.bat` on Windows copy the VM for the
machine they are running on. As root, or in an elevated prompt, they
install for everyone (`/usr/local`, `%ProgramFiles%\Rune`); otherwise for
the current user (`~/.local`, `%LOCALAPPDATA%\Rune`). On Windows the
installer adds a Start menu entry named Rune that starts the REPL, and an
entry in Apps and Features that runs `uninstall.bat`. The entry's icon is
the canonical `share/rune.ico` (16, 32, 48 and 256 pixels), whose digest is
paired with `share/rune.png` and checked before packaging. The icon is also
linked into the Windows `runevm.exe`. `install.bat`
waits for a key after it finishes.

`:doc` reads the Basis documentation out of the REPL image, which was
loaded when `bin/rune-repl.img` was saved, so the archives do not carry
`docs/lib`.

`make test-dist` checks the archives with stand-in binaries, and with the
tree's own compiler, VM and runtime that an unpacked release makes a native
executable, which then runs (`scenarios/dist/native`; on Windows
`scenarios/dist/windows-native`); most of it is in
`make check`, all of it in the level campaign. `make dist` itself needs the Windows and portability
toolchains.

`make dist-vscode` builds just the VS Code package; `make vscode` stages it
under `build/vscode/extension` for development. Both use private copies of
the Linux and Windows x86-64 distribution VMs, server bytecode and fallback
Basis sources. They require Node.js 22 or later and npm; dependencies are
installed locally from `editors/vscode/package-lock.json`. `NODE`, `NPM`
and `VSIX_PUBLISHER` can select the tooling and publisher (default
`ruudkoot`). The manifest uses Rune's numeric release version directly or
`0.0.N` for a snapshot, with `N` the complete Git history's commit count.
The filename, metadata and startup log retain Rune's exact version,
including `-dirty`. No independent extension release number is maintained.
See [the extension guide](../editors/vscode/README.md) for installation,
Remote WSL, checkout library configuration and publishing.

## How the build works

* `rune.build` is the compiler's build file ([build.md](build.md)): the
  libraries it is written on (`libraries unicode json digest`), then
  `build/config.sml`, the compiler's library's sources through
  `lib/compiler/internal.build`, which the library names it a friend to use,
  the driver, and the self-hosted entry point; `rune --build rune.build`
  compiles it.
  `rune.plan` beside it is its plan, which the other SML systems read their
  list from (below). `scripts/gen-build-files.sh` generates `build/rune.mlb`
  (MLton), `build/rune.cm` (SML/NJ), `build/polyml-build.sml` (Poly/ML `use`
  script), `build/rune-mlkit.mlb` (MLKit: MLton's, without its annotations
  and with its own entry point) from the plan. **Add new source files to
  `rune.build` only, then `make plans`.**
* `runedoc.build` is the same for `runedoc` (Rune-only): the libraries it is
  written on (`libraries unicode json`), `build/config.sml`, the compiler's
  utilities, frontend and elaborator through `lib/compiler/frontend.build`,
  which come after the compiler from Mid on (`lib/compiler/mid.build`) and which
  the library names it a friend to use, then `src/doc` and
  `src/main/runedoc-rune-main.sml`. Its plan is `runedoc.plan` (in
  `RUNE_ONLY_PLANS`, read by no host); `bin/rune` compiles it to
  `bin/runedoc.rbc` (and `bin/runedoc.stack.rbc` for stack-bytecode budgets
  and tests).
* `runeisa.build` and `runeffi.build` are the same for `runeisa` and
  `runeffi`; the entry points are `src/main/runeisa-*-main.sml` and
  `runeffi-*-main.sml`, and each of the three host-built programs (`rune`,
  `runeisa`, `runeffi`) has its plan beside it. The SML/NJ builds
  run one after another, because CM keeps its results for all of them in the
  same `.cm` directories, and so do the MLKit builds, for their `MLB`
  directories. Each of SML/NJ 110.99.9's waits only for those of a width
  that is installed: where `make hosts` installed the 32-bit one alone
  (the nightly's job of `smlnj32`), its builds do not wait for the 64-bit
  one's, which could not be made.
* The version is git's. A tag that points at the commit checked out and
  starts with `v` is a release, and the version is the rest of its name,
  so `v1.2.3` is `1.2.3`. Any other tag is ignored. With no such tag the
  version is the commit's hash in ten digits, more only where ten are
  ambiguous, whatever the depth of the clone (git's own abbreviation grows
  with the objects a clone holds, and CI's jobs check out at two depths:
  each would say another version and rebuild all). `-dirty` follows
  either when a tracked file has changed. `scripts/gen-version.sh` writes it
  into `build/config.sml`, which every build of the four programs loads
  first, with the compiler's identity (below), and into `runtime/version.h`
  for the VMs (`Runtime.version`). make
  asks git on every run but writes the files only when they change, so
  a new commit, a checkout or the first edit of a clean tree rebuilds the
  programs and the VMs once. Of the runtime's objects only
  `build/librune/prims.o` includes the version (with `runtime/main.c`,
  which each VM compiles), so the rest of `build/librune.a` stays as it
  is. Without git or a repository the files keep the
  version they have, or say `unknown`. The manual pages are committed with
  none; `scripts/install.sh` gives each the version of what it installs.
* The instruction set and the primitives are described once, in Standard
  ML: `src/isa/stack.sml` and `src/isa/prims.sml`, in the language of
  `src/isa/isa.sml`. `runeisa` (`runeisa.build`, `src/isa`) writes from
  them `runtime/isa.h` (what the two instruction sets share: the `.rbc` version and
  each set's fingerprint), `runtime/stack/opcodes.h`, `runtime/prims_table.h`, `lib/compiler/backend/opcodes.sml`,
  `lib/compiler/backend/prims.sml`, and `runtime/stack/opcodes.def` and `runtime/prims.def`, which the
  scripts read. All of them are committed, so that the VM builds with a C
  compiler alone: `make isa` writes them again, and `make check-isa`, part of
  `make check`, fails when one is not what the descriptions give. The C
  dispatch table in `runtime/prims.c` is built from the generated
  `RUNE_PRIM_LIST` X-macro, so adding a primitive means: add it at the end of
  `src/isa/prims.sml`, run `make isa`, implement `p_<name>` in `runtime/prims.c`,
  document it in `docs/bytecode.md`. Its type there is read as an SML type
  (`Isa.primType`), and must be a function's of as many arguments as its
  arity: `lib/compiler/backend/prims.sml` carries the types (`PrimTys`) and
  the representations each takes and gives (`Prims.repsOf`) for the
  compiler's checks.
* Entry points: `src/main/mlton-main.sml`, `src/main/polyml-main.sml`,
  `src/main/mlkit-main.sml` and `src/main/rune-main.sml` (the self-hosted
  build) call `Main.main`; SML/NJ's `ml-build` exports `Main.main` directly.
  MLKit's `OS.Process.failure` is `~1`, an exit status of 255, so its entry
  points end a failure with `Posix.Process.exit 0w1`, the status of the
  other builds. Each of the `bin/rune*` files is a generated shell wrapper
  that passes `--lib` and execs the payload next to it (`rune.rbc` on
  `runevm`, `rune-mlton.bin`, `rune-polyml.bin`, `rune-mlkit.bin`, or the
  heap image with the `sml` that `make hosts HOSTS=smlnj-legacy` (and so
  on) installed).

### How a host gets its list

MLton, Poly/ML, SML/NJ and MLKit build the compiler from a flat list of
files, and they build it before there is a `rune` to read a build file with,
so they do not read one. Each of the three programs they build, `rune`,
`runeisa` and `runeffi`, has its plan committed beside
its build file: `rune.plan` is what `rune --plan rune.build` prints
([build.md](build.md), *The plan*). A plan is lines of words, and
`scripts/plan-files.sh rune.plan`, a few lines of `awk`, prints its files in
the order a compile takes them, which is what `rune --build-list rune.build`
prints: each library's files, the program's, then the libraries' final
files. It knows no build language, so a build file that reaches a library
through `libraries` gives a host the library's files too, and it refuses a
word a plan of its version does not have rather than guess.
`scripts/gen-build-files.sh` makes the hosts' build files from these lists,
and the `Makefile` its own (`SOURCES`, `BOOT_SRCS`), each without
`build/config.sml`, which a host's build loads first, and the program's entry
point, which is each system's own.

A plan says how it was made: the SHA-256 of each build file it was read from
(`input PATH SHA256`). After an edit of a build file, `make plans` prints those
four again with the compiler there is, and `runedoc.plan`, `rhc.plan` and
`rprolog.plan` with them, the plans of the programs Rune alone builds and no host
reads (for `rhc`, the haskell98 roadmap, D42), and over which `rhc`'s identity
is worked out (below); a plan whose build files have changed since it was
changed since it was printed is refused: `scripts/gen-version.sh`, which every
make runs, checks the hashes with `sha256sum` or `shasum` and stops the
build, saying which plan to print again. A plan edited by hand keeps its
hashes, so `make check` compares each committed plan with what `rune --plan`
prints of its build, byte for byte (`low-level/plans`). With neither tool,
the plans are trusted.

### The compiler's identity

`Config.identity` is a hash of what the compiler is made of, which the cache
of compiled units keys its entries by ([units.md](units.md), *The cache*): a
compiler built from other sources takes none of another's entries. The same
sources give the same identity on every host. `scripts/gen-version.sh` works
it out on every make, over `rune.plan`: the plan, less its `provenance`, and
every file of its closure, the libraries' included, in order. It leaves out
the two files that hold it, `build/config.sml` and
`lib/compiler/config.sml`, so that two makes with no edit give one identity.
So an edit of `lib/unicode` gives another identity whether `rune.build`
lists its files or reaches it through `libraries`, which the list of `files`
blocks the identity was once over did not see (the build-system roadmap's
E12 and D14).

What it still leaves out: the Basis Library, which no plan names, the VM and
the compiler that built it. The compiler is held to make the same bytes
whichever of these it runs on (`make check-cross`, S43), and a unit's entry
names the Basis units it used by their own identities.

`rune.build` and `runedoc.build` list `build/config.sml` as a file, which
make writes, and which `rune --build` reads as make left it: after an edit,
run make, or `sh scripts/gen-version.sh`, before `rune --build rune.build`,
or what it builds has the identity of the sources at the last make. A
checkout make has not run in has none, and `rune --build` says to run it.

`rune`, `runelsp`, `runedoc` and the REPL link `build/config.sml`, or
`lib/compiler/config.sml`, the same, and have one identity: `runelsp` takes
the batch compiler's entries. Another compiler built on the compiler's
internals has its own, over its own plan: it loads a `Config` of its own
first, as `rune.build` loads `build/config.sml`, and
`scripts/gen-version.sh --config PLAN FILE`, run at the top of the checkout,
writes `FILE` with the identity of `PLAN`'s closure, less `FILE` and the two
above. An edit of its own sources then changes its identity and not `rune`'s.
A program that reaches the compiler through `libraries compiler` has
`lib/compiler/config.sml`'s, which is right for a client such as `runelsp`,
whose own code does not change what a compile makes.

rhc, the Haskell compiler of the haskell98 and haskell2010 roadmaps, is such another
compiler: `rhc.build` loads `src/rhc/config.sml` first, which make writes
with `scripts/gen-version.sh --config rhc.plan src/rhc/config.sml` on every
make, as it writes `build/config.sml`, and `bin/rhc --version` prints it. It
names the parts of the compiler's library it is written on as a friend of
`lib/compiler/library.build`, and not through `libraries compiler`, which
would give it Rune's identity.

## Bootstrapping

The compiler is written in the language it compiles, so it builds itself, and
the result is the compiler you get:

1. `make boot` compiles the files of `rune.plan`, `build/config.sml` first
   and `src/main/rune-main.sml` last, into `build/bootstrap/rune.rbc` (stage 0). The
   compiler is the first of the Rune release (`scripts/fetch-hosts.sh`
   installs v0.3, `RUNE_BOOT_VERSION`, the newest release that builds the
   sources), Poly/ML and MLton (`scripts/boot-host.sh`). The release is
   run by its versioned directory, `${RUNE_HOSTS}/rune-0.3`, which `make`
   fetches where it is missing. A `make -n`, `-q` or `-t` fetches nothing:
   it still remakes the makefiles it includes, and so `bin/rune-build` and
   the choice of stage 0's compiler (`BOOTHOST_NOFETCH`), and without the
   release it stops there and says to run `make hosts`. The release is
   never run by the link `${RUNE_HOSTS}/rune`,
   which `fetch-hosts.sh` makes only where there is none: a tree's
   `bin/rune-build` and `bin/rune-stage0` run an image that release
   compiled on that release's VM, so moving the link would break every
   tree built before the move, and trees of different pins (a branch on
   v0.3 beside a checkout on v0.1) must build side by side on one machine.
   A new pin (`build/bootstrap/release`) remakes them. `BOOTHOST` names one of
   those, or `smlnj-legacy`, `smlnj32`, `smlnj-dev` or `mlkit`, instead,
   or `previous`: the previous `bin/rune.rbc` is stage 0 when the
   instruction set has not changed since it was built, and the release is
   when it has. That skips the release's two compiles, but the new
   `bin/rune.rbc` is then the previous compiler's output: a fault of one
   build is carried into the next, and where the compiler's output changed
   `make bootstrap` fails until a `make` without it. The release compiles those sources against the Basis
   shipped in the release, and that image (`build/bootstrap/rune-host.rbc`)
   runs on the release's `runevm`. Poly/ML and MLton compile them against
   their own Basis. The resulting compiler reads a private copy of this
   tree's Basis under `build/bootstrap/lib`, links to its files, and it
   emits this tree's bytecode.
2. `bin/rune-bootstrap` runs stage 0 on `bin/runevm`. It compiles the same
   sources into `bin/rune.rbc` (stage 1, register bytecode), through
   `rune.build` (`--build rune.build --whole --no-cache`), as every other
   way of building the compiler does (`make check-reproducible`): a library
   that `rune.build` names is found under `--lib`, and its files are named so
   in the bytes, where a host's list names them from the top of the
   checkout. `make boot`
   then writes `bin/rune-boot`, a wrapper that runs
   `runevm --heap-size $(RUNE_HEAP) bin/rune.rbc`, and points `bin/rune` at
   it. `make` and `make dist` do this too: the compiler and the indexes in
   a distribution archive are stage 1, not the bootstrap compiler.
3. `bin/rune` takes the same options as the host builds, so `make test` runs
   the whole suite with it and `cross/*` (`make check-hosts`) compares its bytecode with
   the six host builds on every test program, the examples, and the
   compiler sources themselves. `check-cross` knows it as the build `boot`,
   hence the name `bin/rune-boot`.
4. `make bootstrap` compiles the compiler with `bin/rune`, through
   `rune.build`, into `bin/rune.stage2.rbc` and checks with `cmp` that it is
   identical to `bin/rune.rbc`: the compiler reproduces itself byte for byte. It does the
   same with `--target=stack` against `bin/rune.stack.rbc`.

`RUNE_HEAP` (64 MiB) is only the size of the heap at first; it grows on
demand. Between 32 MiB and 256 MiB the bootstrap varies by under 3%, so the
default is chosen to keep the resident set down when `-j16` compilers run at
once.

All of this relies on the compiler being deterministic (ordered maps and
counter-generated stamps, rule 5 below) and on its sources staying inside the
language Rune accepts (rule 6). If stage 2 ever differs from stage 1, diff the
`runevm-stack --disasm` output of the two files, then the `--dump-lambda` /
`--dump-code` output of `bin/rune-mlton` and `bin/rune` on the first
differing input. `lib/compiler/util/ordmap.sml` (a functor applied twice) is the
module-system acceptance test of the bootstrap.

## Portability rules for compiler sources

The SML systems differ in ways that matter; the compiler's sources, and
those of the libraries it needs (`collections`, `unicode`, `digest`,
`binary` and `lib/compiler`), follow these rules so that one source tree
builds with Rune, MLton and Poly/ML and emits identical output. SML/NJ and
MLKit build it too while their builds work, but are no longer required
(the owner's rule, 2026-12-20), and nothing else has to build with a
compiler other than Rune:

1. Only the part of the SML Basis Library (2004 revision) that Rune's own
   basis provides is used—no SML/NJ library, no compiler-specific structures
   outside `src/main/`.
2. Every file contains only top-level `structure`, `signature` and `functor`
   declarations (required by SML/NJ's CM: kept while the SML/NJ builds
   are, no longer a requirement).
3. Never depend on `Int` being wider than 31 bits: 32-bit Rune will move
   to a 31-bit `int` (the owner, 2026-12-20), and `Int` is 32-bit on MLton,
   arbitrary on Poly/ML, 63-bit on 64-bit Rune and on MLKit, and 31-bit on
   the 32-bit SML/NJ. Source literals are kept as
   `IntInf.int`; bytecode immediates are limited to ±2^30; 64-bit values are
   serialized from `IntInf` with `quot`/`rem` (with explicit `IntInf`
   operations, see rule 6).
4. Reals are never converted to binary by the compiler; they travel to the VM
   as their literal text.
5. All iteration over maps uses the ordered `StringMap`/`IntMap` from
   `lib/compiler/util/ordmap.sml`, and every generated name/stamp comes from a counter,
   so output is deterministic across hosts. A hash table (`IntTable`,
   `lib/compiler/util/inttable.sml`) is only set and asked by key, never listed.
6. The compiler must be compilable by Rune itself, so its sources stay inside
   the language described in `docs/language.md`: in particular no literal or
   operator overloading at `IntInf.int` (write `IntInf.fromInt n` and
   `IntInf.+ (a, b)`), and only the Basis subset Rune provides.
7. A file of `lib/basis` that the hosts are given (the third column of
   `rune --basis-index lib/basis`) has no constant of a type that the
   library makes, but for `Word64` and `SysWord`: Rune reads one there by
   the library's own `_overload`, which a host has not. Write
   `Word8.fromInt 0`, `WideChar.chr 0` or `Word32.fromLarge 0wxFF`. A host
   leaves out a file that it refuses, and all that uses it;
   `low-level/hygiene-basis-constants` finds one without a host, by a copy
   of the library that has none of those lines.

## Using the compiler

```
bin/rune [options] file.sml ...      # produces first-file.rbc (or -o FILE): register bytecode
bin/runevm [options] file.rbc [args] # runs it, compiling the code that gets hot (--jit=MODE: off, baseline, opt (the default), all)
bin/rune --target=stack file.sml -o file.rbc  # stack bytecode instead
bin/runevm-stack [options] file.rbc [args] # runs that
bin/rune-mlton [options] file.sml ... # the same compiler, built by MLton
bin/rune --native file.sml -o prog    # an executable (Linux, x86-64)
RUNEVM_OPTIONS=--stats ./prog [args]  # runs it, with the options of runevm
```

The two targets make files of different instruction sets, which only their own VM
loads. What a program is given is the same on both: the words after the `.rbc`
file are `CommandLine.arguments ()`, and `TextIO.stdIn`, `stdOut` and `stdErr`
are the VM's standard streams.

A library other than the basis library is compiled with `--library NAME`:
the directory `NAME` of the `--lib` directory (`lib/test/property`, say),
or a path when `NAME` is absolute in the host's syntax or begins with `.`.
Absolute Windows drive and UNC paths are accepted directly, including paths
returned by `OS.FileSys.fullPath`. `runedoc --library` uses the same rule.
It has a `library.build` in
the basis library's form, whose `libraries NAME ... end` names the
libraries it is written on, from which a compile derives its index
([build.md](build.md), *A library's index*; `rune --basis-index DIR`
prints it); those are compiled first, and the files of all of them are
chosen as the basis library's are, by what the program names
(`lib/*` of `tests/runner/tools.sml`, `make test-lib`). A library other than the
basis library may not use `_prim`.

```
bin/rune --library test/property prog.sml   # prog.sml with the property-testing library
```

Run `bin/rune --help` and `bin/runevm --help` for the option lists, or
`man rune` and `man runevm` after `make install`. Exit
status of `rune`: 0 success, 1 compile error or usage error. Exit status of
`runevm` and `runevm-stack`: the program's `OS.Process.exit` status, 1 for an uncaught exception,
2 for VM errors (bad bytecode file, out of memory).
