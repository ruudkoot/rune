# The corpora

What rtt ([docs/plans/language/rtt.md](../../docs/plans/language/rtt.md)) is
tested on beyond the repository: exports of Lean's libraries, Rocq's compiled
files, and the tests of the Lean Kernel Arena. They are fetched by checksum and
by commit, built in a sandbox, and kept outside the tree in
`${RUNE_CORPORA:-~/.local/rune-corpora}`.

```sh
make corpora                          # the sets, and which are here
make corpora CORPORA=lean             # fetch, build and export one, with what it needs
make corpora CORPORA="lean arena"     # several
```

`make corpora` is `bin/rune-corpora`, which has more: `fetch` (only fetch),
`verify` (read what is here and compare it with the table), `path` (where a set
is), and the options that `bin/rune-corpora --help` lists.

## The table

`corpora.json` is the whole of it, and the only file to edit for another pin:

* **`sources`**: what is fetched. An archive has its URL, size and SHA-256; a
  repository its URL and one commit, whose name is the hash of what it holds.
  Each has its licence.
* **`needs`**: programs of the machine, each with a probe and how to install it.
* **`sets`**: what a name of `CORPORA` makes: its sources, the sets it needs,
  the memory it is held to, the megabytes of disk it takes while it is built,
  the minutes it may take, the lines of shell that build it (`network` for
  those that may use the network, `build` for the others), and its `outputs`.

An output has a size and a SHA-256. A directory of files with one ending has
their number, the sum of their sizes, and the SHA-256 of their listing: a line
`SHA256  PATH` for each file in the order of the paths' bytes. In a set's
directory, for the ending `.vo` under `lib/coq`, that is

```sh
cd lib/coq && find . -name '*.vo' | sed 's|^[.]/||' | LC_ALL=C sort | xargs sha256sum | sha256sum
```

A build whose outputs differ from the table's is refused, and what was there
before stays. Each set has a `SHA256SUMS` of its outputs (`sha256sum -c`) and a
`receipt.json`, which says what it was made from. After a change to the table a
set made from other pins counts as missing until it is made again.

| Set | What | Disk | Built in | Outputs |
|---|---|---|---|---|
| `lean-tools` | Lean 4.38.0-rc1's toolchain, and `lean4export` at the commit that the arena pins | 3.8 GB | 3 to 5 min | `bin/lean`, `bin/lean4export` |
| `lean` | exports in format 3.2.0 | 1.0 GB | 16 to 18 min | `init-prelude.ndjson` (4,008,938 bytes), `init.ndjson` (396,791,172), `std.ndjson` (655,560,418) |
| `arena` | the arena's small tests, by their verdicts | 0.1 GB | 84 min with `--jobs 2` | `tests` (466 files, 80,110,672 bytes), `more` (14 files, 25,512,341 bytes) |
| `rocq` | Rocq 9.3.1 with Corelib and Ltac2, and Stdlib 9.2.0 | 1.1 GB | 58 min | `lib/coq`: 692 `.vo` files (67 of Corelib, 43 of Ltac2, 582 of Stdlib), 44,956,138 bytes |

The disk is what stays, beside 0.7 GB of `sources`. The times are of 2026-12-26 with
`--jobs 3` on a machine of 16 threads that had two to three times as much to do as it
had threads, and with 8 GB of memory for this and all that ran beside it. Of
the arena's tests three take 1.9, 1.0 and 0.9 GB to make, and no other more than
0.35 GB, which is what its 5 GB are for with the four jobs of the default.

## What is promised

**The same bytes on every machine** of one kind: Linux on x86-64, which Lean's
toolchain here is for. In the sandbox a build sees the machine's `/usr` and
nothing else of it. The directories have the same names everywhere, and there is
no user, no home, no time zone and no network, so that none of these can reach
an output. What was checked, and how, is below.

* **Lean's exports** hold declarations, no paths and no dates. The export of
  `Init.Prelude` that the arena's own machine made is the one made here, byte
  for byte; so are the arena's other tests. The exporter that the toolchain
  bundles (`leanexport`) gives the same bytes as the pinned `lean4export`.
* **The arena's tests** are not taken from its archive
  `lean-arena-tests.tar.gz`: its address always serves the newest one, so that
  the archive of a commit cannot be had again. They are made from the commit's
  sources by the recipe in `arena.sml`, which does what the arena's `lka.py`
  does without elan, the network and Python packages. All 466 equal those of
  the archive as it was on 2026-12-22.
* **Rocq's `.vo` files** hold the version of the OCaml compiler that built Rocq
  (`md_ocaml`), and digests that follow from it, so OCaml is pinned as well and
  built from its source. Corelib and Ltac2, 110 files, made by one Rocq that
  OCaml 4.14.1 had built and by one that 4.14.2 had, differed in nothing else.
  Every file also holds Rocq's own version (90301 for 9.3.1), and a Rocq reads
  no other's, so the set keeps the `rocq` and `rocqchk` that made it. There is no
  Stdlib 9.3: 9.2.0 is the one that is released for Rocq 9.3. Rocq publishes no
  archive of compiled files.

**What is not promised:** the programs that a set holds beside its outputs
(Rocq's, OCaml's) are linked with the machine's C library and GMP, by its C
compiler. They have no checksum, and `/usr` can make a build fail.
(`lean4export` has one: Lean's toolchain brings its own compiler and linker,
and the C library to link with.) The sets that ask for the network while they
are built (`network` in the table) fetch compiled files that other people's
servers chose, by the hash of their *inputs*: only the export's checksum says
that they were the right ones.

## The sandbox

A build is other people's code: Lake's scripts, Lean's metaprograms, Rocq's
plugins. It runs in [bubblewrap](https://github.com/containers/bubblewrap)
(`sandbox.sml`), without the home directory, without this repository and,
except in the lines under `network`, without the network. Where `bwrap` is
missing, or may not make a sandbox, the command stops and says how to install
it: there is no way to build without one. The memory is capped by a systemd
scope where the user has a manager (inside the slice that the command runs in,
if it runs in one), and the command says so where nothing caps it.

What was fetched is kept in `sources/`, and what a build printed in
`logs/SET.log`. A set is built in a directory `.making-SET-PID` and renamed into
place at the end. `--keep` leaves it for a look; the next `make` removes
those that a killed run left. To remove a corpus, remove its directory; the
sources can go too, but a set made again fetches them again.

A test may run a set's programs where they are: `lean`, `leanexport` and
`lean4export` of `lean-tools/bin`, `rocq` and `rocqchk` of `rocq/bin` find what
belongs to them beside themselves. (`rocq` is a script of three lines that tells
`rocq.opt` where the OCaml libraries are, whose place findlib fixes when it is
built.)

## Archives that are here already

`--archives DIR` (or `RUNE_CORPORA_ARCHIVES`, with `:` between several) names a
directory to look in before the network. An archive is found by its name, or by
its size when it has another, and used when it has the table's checksum; a
clone is used when it holds the commit. They are linked or copied, never moved.
With `--offline` nothing else is used.

## Prepared sets

The sets that `make corpora` marks *(new)* have their sources pinned and their
build written down, but were never built: their outputs have no checksums, and
their memory, disk and time are estimates. The first build prints what it got.
Build once more in another directory (`--prefix`), and write the numbers into
the table when both agree.

* `mathlib`, `cslib`, `cedar`, `navier-stokes-euler`, `con-leche` and
  `reachability` are the arena's large tests, at the commits that it pins, each
  with the toolchain that it names. The arena's own export of Mathlib has
  6,744,548,877 bytes and 118,667,316 lines. Lean maps Mathlib's 6.19 GB of
  compiled files for it: with less memory than that it runs, but reads them
  from the disk over and over.
* `lean-tools-rc2`, `tauceti` and `riemann-hypothesis`: the proof of the Riemann
  hypothesis fetches the Mathlib and the Tau Ceti that its manifest pins, not
  the commit of `tauceti`.
* `mathcomp` is built by opam from two package indexes pinned by commit, whose
  entries have the checksums of the packages.

## How a test finds a corpus

`tests/runner/corpora.sml`, in the runner:

```sml
Corpora.requires "lean" (Test.it "init" ...)     (* skipped where the set is not here *)
Corpora.file ("lean", "init.ndjson")             (* a path for the test's command line *)
Corpora.find "lean"                              (* Found DIRECTORY, or Absent WHY, in a job *)
```

A test that is skipped names the command that makes its corpus. `docs/testing.md`,
*The corpora of rtt*, says at which level such a test belongs.
