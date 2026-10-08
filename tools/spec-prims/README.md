# tools/spec-prims: the primitives census

`spec-prims` writes `spec/prims.txt`, the census of the VM's primitives
that milestone M1 of `docs/plans/specification.md` asks for: the table
the reference interpreter's `APPLY` skeleton is built from. Its source
of truth is `src/isa/prims.sml`, the description of the 353 primitives
in the language of `src/isa/isa.sml`, which it compiles in exactly as
`runeisa` does (the first three files of `sources-isa.txt`), so that the
census cannot drift from what the compiler and the VM are generated
from.

The file has one line per primitive, in the table's order (a primitive's
number is its place among the non-comment lines, from 0), with five
tab-separated fields:

* `NAME`, what `lib/basis` binds with `_prim "NAME"`;
* `ARITY`, the number of arguments;
* `CLASS`: `pure` when the description gives no effects or only
  `Raises`, `Allocates` or `RoundingMode`; `state` when it reads or
  writes the heap (`ReadsHeap`, `WritesHeap`) and nothing of the
  system; `os` when it has `System`, `SavesImage` or `NewWorld`, which
  takes in every primitive described with the default `anything`;
* `TYPE`, the type the description gives it, or `-` if it has none;
* `CORE`: `core` when one of the files of `lib/basis` that the Core
  programs' basis is made of (`pervasive.sml`, `int.sml`, `string.sml`,
  `char.sml`, `list.sml`, `general.sml`, `bool.sml`, `option.sml`) holds
  the text `_prim "NAME"`, else `-`. These are the `APPLY` cases the
  Core programs need (M3). The flag comes from scanning those files for
  `_prim "` and taking what follows up to the closing quote; a name that
  is not a primitive (`_prim "int64"` names a type) is ignored.

A trailer of comment lines counts the primitives per class, per arity
and per group (the headings of `src/isa/prims.sml`, in order) and lists
the core primitives by file. The header says all of this too, so the
file explains itself.

## Building

    tools/spec-prims/build.sh [OUT]

builds the program with MLton (`$MLTON` when set, as the Makefile exports
it, else `mlton` on the `PATH`), niced, into `OUT` (default
`bin/spec-prims`). `specprims.mlb` lists the sources: the compiler's
ordered maps, `src/isa/isa.sml`, `src/isa/prims.sml`, `specprims.sml`
and `mlton-main.sml`, the entry point, kept apart so that every source
file holds only top-level declarations as the portability rules of
`docs/building.md` require. The same rules keep the program to the Basis
subset Rune provides, with ordered output and no assumption on the width
of `int`, so that it can be built by the other hosts, or by Rune.

`make spec-prims` does the build and the run; `make check-spec-prims`
runs the check.

## Running

    bin/spec-prims [--root DIR] [--check]

`--root DIR` names the root of the tree (default `.`): `lib/basis` is
read under it, for the core flag, and `spec/prims.txt` is written under
it, with the `spec` directory made when it is missing. The file is
rewritten only when it is not already what `src/isa` gives.

`--check` writes nothing. It regenerates the table and compares it with
the file: when they agree it prints

    spec-prims: spec/prims.txt is what src/isa gives

and exits 0; otherwise it prints `spec-prims: spec/prims.txt is not what
src/isa gives; run make spec-prims` on standard error and exits 1, as
`runeisa --check` does for the generated tables. It is meant for `make
check-spec-harness`, so that a change to `src/isa/prims.sml` or to the
Core files of `lib/basis` that is not followed by `make spec-prims`
fails the check.

The description is checked as `runeisa` checks it (`Isa.check`: unique
names, arities in range) before anything is written; a description that
fails it, or a core file that cannot be read, is named on standard error
and the program exits 1.
