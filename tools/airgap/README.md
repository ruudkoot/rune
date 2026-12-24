# The air-gap kit

What this is: a test of Rune's huge objects and resource limits on a machine with more memory than the one Rune is
developed on: the owner's air-gapped one, Linux on x86-64 with 1.5 TB of RAM ([testing.md](../../docs/testing.md),
*The air-gap kit*, in Rune's tree, which this file is copied from). It needs Linux on x86-64, `/bin/sh`, glibc at least the version the line `glibc-needs` of `KIT`
names, and the usual tools (`awk`, `sed`, `od`, `dd`, `df`, `timeout`, `sha256sum`); no network, no root, no
compiler. An engine whose binary cannot start there (a glibc too old, a library missing: `KIT` lists what each
binary is linked against) is skipped with code `E`.

## Running it

```
tar xzf rune-big-COMMIT.tar.gz
cd rune-big-COMMIT
sh run.sh
```

It prints one line per case and engine, and a last line that begins `RUNE-BIG`. Copy that last line by hand: it is
what to send back. Everything else is in `work/run.log`, should a case need a closer look.

Options: `--scale N` divides every object's size by N (to try the kit on a small machine); `--mem-gb G` believes
no more than G GiB are free; `--only B05,B07` runs those cases; `--engines ij` runs only those engines;
`--time-mult M` multiplies every timeout; `--work DIR` puts the work files (images, a sparse file, the log)
there; `--keep` keeps them; `--ignore-caps` skips each case's check of a maxLen against the full size (to try the
cases themselves on a build that has today's caps). For testing the kit itself: `--timeout S` gives
every case S seconds, and `RUNBIG_WRAP="cmd args"` puts a command before every case's. For trying a build with other limits:
`--vm-opts "OPTIONS"` adds runevm options to every case (`RUNEVM_OPTIONS` for the native program), and
`--heap-limit B` gives every sized case a heap limit of B bytes and an address space 1 GiB larger.

## The cases

| Case | What it checks | Size at scale 1 | Engines |
|---|---|---|---|
| B00 | each engine starts and reports its maxLens | | i j o s n |
| B01 | `maxLen + 1` raises `Size`, before anything is made, for every array, vector and string structure (67 checks) | none | i j o s n |
| B02 | an object of exactly `String.maxSize`, `Word8Array.maxLen`, `CharArray.maxLen`, `RealArray.maxLen`, `Array.maxLen`, `Vector.maxLen`, each where 70% of free memory holds it | up to free memory | i |
| B03 | `Size` from `--heap-limit` (64 MiB) for an array and a byte array, after which the program carries on with its data intact | 128 MiB asked | i j o s n |
| B04 | `Size` from a mapping the system refuses (`ulimit -v` 48 MiB above the VM's own size), and the program carries on | 1 GiB asked | i j o s n |
| B05 | a string of 2^32 + 16 bytes: length, `sub` at 0, 1, 2^32 - 1, 2^32, 2^32 + 1 and the end, `Subscript` past it, `=` with a copy (string and polymorphic), `<>` with one that differs in the last byte, `compare` | 3 x 4 GiB | i j o s n |
| B06 | a `Word8Array` of 2^36 bytes: `update` and `sub` at the same indices, a slice at the end | 64 GiB | i j o s n |
| B07 | an `Array` of 2^32 + 10 elements: young pairs stored at the boundary indices and 64 high ones, six rounds of minor collections and three forced major ones, every stored value checked after each round | 32 GiB | i j o s n |
| B08 | a `RealArray` of 2^33 reals | 64 GiB | i j o s n |
| B09 | a `Word8Array` of 2^40 bytes (1 TiB), when memory allows | 1 TiB | i |
| B10 | an image (`Runtime.save`) holding a string of 2^32 + 16 bytes, restored by `--restore` and checked; or a clean refusal by an exception | 4 GiB, and as much disk | i j s n |
| B11 | a `Vector` of 2^32 + 10 elements, `=` with a copy and `<>` with one that differs at the end | 3 x 32 GiB | i j |
| B12 | `TextIO.inputAll` of a (sparse) file of 2^32 + 10 bytes | 2 x 4 GiB | i |
| B13 | the kit's compiler compiles `src/big.sml`, for `n` to a native executable (`rune --native`, linked with the kit's `rune/lib/rune/runtime`), and the program it makes gives B01's line (it is compared by what it does: it holds the library's paths) | | i n |

Engines: `i` the register VM's interpreter (`runevm --jit=off`), `j` its JIT's first tier (`--jit=all`), `o` its
second (`--jit=all --jit-tier=2`), `s` the stack VM (`runevm-stack`), `n` the native executable (`rune --native`).

Each case's program is `progs/big.rbc` (`progs/big-stack.rbc` for the stack VM, `progs/big-native`, an executable of its own),
compiled from `src/big.sml` when the kit was made; the case and its sizes are its arguments. Each case has a
heap limit of what it needs, an eighth more and a GiB; a case whose heap limit exceeds free memory
(`MemAvailable`) is skipped. Every run has that `--heap-limit`, `ulimit -v` (the heap limit and 4 GiB more) and a
timeout (5 minutes and 4 to 12 seconds per GiB).

## Reading the summary

`RUNE-BIG f86b0468f s1 m1100 48/49 F:B07n:w S:B02i:P,B09i:M N:B10*:r #s9`, of which

- the version the kit was made from (`runtime/version.h`'s: a commit, `-dirty` after it for uncommitted changes);
- `s` the scale (`u` after it: `--ignore-caps`, no maxLen checked against the full sizes), `m` the GiB the kit took as free;
- passed / run (skips not counted);
- `F:` the failures, `S:` the skips: a case, the engines (`*` for every engine it ran on), a code;
- `N:` passes worth a note: `r` for B10, which passed by refusing the image cleanly, as expected (`n` always, since
  a run with native code writes no image; the others at full scale, where its string takes the length escape and an
  image refuses it);
- `K:n` when n files of the kit differ from its manifest;
- `#` two characters computed from the rest of the line (each byte times its place, mod 1296, in base 36), so
  that a wrong or swapped character in copying it shows (Rune's tree checks a line it is sent:
  `bin/runevm build/airgap/kit.rbc check-line 'THE LINE'`).

Failure codes: `c` a maxLen is below the size the case is about; `w` a wrong answer; `z` `Size`
where none was expected, or not the exception expected; `e` another exception; `h` the VM stopped at the heap
limit; `m` the VM stopped, out of memory; `q` the VM stopped at the equality limit; `o` stack overflow; `f` a
fatal error (a VM bug or bad bytecode); `a` another exit 2; `k` killed by a signal (a crash, or the kernel's OOM
killer); `t` the timeout; `x` anything else. Skip codes: `M` memory, `D` disk, `E` the engine is missing or does
not start, `P` the program found nothing it could try.

## In Rune's tree

`make airgap-kit` writes `dist/rune-big-VERSION.tar.gz` (`kit.sml`'s `make`, from the VMs, the compiler and the
case program as built), and `make test-airgap-kit` makes it, runs it here with `--scale 1024 --mem-gb 4` and
compares its line with `expected` (`kit.sml`'s `test`). A change that moves a case changes `expected` with it.
`run.sh` is the one shell script: the machine the kit goes to has `/bin/sh` and nothing of Rune's but the kit.
