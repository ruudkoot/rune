# rtt

rtt checks proofs of Lean 4 and of Rocq with kernels of its own, and is to
compile programs of both through Rune. It is written in Standard ML and built
by Rune alone (`make rtt`; `rtt.build`). The plan, with the decisions and the
measurements behind them, is
[plans/language/rtt.md](plans/language/rtt.md).

**What works today.** The program, its commands and its report are here, and so
are the readers of Lean's exports and of Rocq's `.vo` files: `rtt check` reads
such a file to its end and refuses one that is malformed, and `rtt check
--read-only` says what it holds. No kernel and no eraser is written yet, so that
every file that can be read is *declined*. Box, the language that compiled
programs go through, is whole as a library: its lint, its text, its evaluator
and the files of Peregrine; no command uses it yet.

## The commands

```sh
bin/rtt check [OPTION...] FILE      # check the proofs in FILE and print a report
bin/rtt compile [-o OUTPUT] FILE    # compile the program in FILE
bin/rtt --version                   # rtt's version and the versions it reads
bin/rtt --help
```

`FILE` is an export of Lean, as `lean4export` writes it, or a `.vo` of Rocq;
`compile` is also to read the `.ast` files of Peregrine. What a file is, its
contents say, not its name.

| Option of `check` | |
|---|---|
| `--json` | the report as one object of JSON on one line |
| `--read-only` | nothing is checked: what the file holds comes after the report (below); not with `--json` |
| `--memory MIB` | how much of memory the check may hold; 4096 MiB unless it is given |
| `--time SECONDS` | how long it may take; without end unless it is given |
| `-Q DIR NAME`, `-R DIR NAME` | where the libraries are that a `.vo` requires (below) |

A `.vo` requires other libraries and names them, `Stdlib.Lists.List`. `-Q DIR
NAME`, given as often as there are directories, says that the files in `DIR` are
the libraries whose names begin with `NAME`, as it does for `rocq`; `-R` is taken
for the same, since the two differ in what a source may leave out alone. With one
of them every library that `FILE` requires, itself or through another, is found
and read before it. Without one, `FILE` is read alone.

### The answer

The first line of `rtt check` is one of four verdicts, and the exit code says
the same:

| Verdict | Exit code | It says |
|---|---|---|
| `accepted` | 0 | every declaration was checked |
| `rejected` | 1 | the file is wrong: it is not well formed, or a declaration does not check |
| `declined` | 2 | the file uses something, or needs a check, that rtt does not have; nothing is said of the proofs |
| `out of resources` | 3 | a bound on memory, on time, on depth or on the size of a table was reached first; nothing is said of the proofs either |
| none | 4 | the command line is wrong, the file cannot be read, or rtt has a fault; the reason is on the standard error |

Codes 0, 1 and 2 are those of the Lean kernel arena, where every other code
counts as a failure of the checker.

The lines after the verdict are the report: the files, whose rules were
followed, why the verdict is not *accepted*, how much was checked, the axioms
that the theorems use, the constants computed by arithmetic of rtt's own, and
what was not checked. It is made from what the kernel did, never from what the
file says of itself.

```text
$ bin/rtt check Init.ndjson
declined
  files       Init.ndjson
  rules       Lean 4.38.0-rc1
  because     the kernel for Lean is not written yet: the file was read, with its 68493 declarations
  unchecked   every declaration
```

With `--json` the report is an object with the same parts (`CheckReport.json`),
all of them always, and the exit code beside the verdict:

```json
{"verdict":"declined","exitCode":2,"files":["Init.ndjson"],"rules":"Lean 4.38.0-rc1","reasons":[{"declaration":null,"why":"the kernel for Lean is not written yet: the file was read, with its 68493 declarations"}],"counts":{},"axioms":[],"native":[],"unchecked":["every declaration"]}
```

**The limits** are rtt's own, since Rune's VM ends a program whose memory is
full with status 2, which is *declined* here. `--memory` is for what is alive
after a collection; the process takes up to about twice that, so a limit well
below the machine's memory is what lets rtt write its report. The stack has the
limit that the VM gives it, 1 GiB (`runevm --stack-size`), and passing it is *out
of resources* too, and so are the bounds of the tables: 2^29 terms, names and
numbers, and 2^31 values in one declaration.

An acceptance does not say that a theorem means what its name says, nor that
the file is what the prover holds.

### What a file holds

`rtt check --read-only FILE` reads a file as `rtt check` does and checks nothing.
Its verdict is *declined*, or *rejected* where the file is malformed, or *out of
resources* at a limit, which are those of `rtt check`, and after the report of a
file that could be read come lines of a word and what it says. They are always
the same and in this order. For an export of Lean:

| Line | Says |
|---|---|
| `names`, `levels`, `expressions`, `declarations` | how many the file gives, the anonymous name and the level zero included, which it leaves out |
| `axioms`, `definitions`, `theorems`, `opaques`, `quotients`, `inductive-blocks` | the declarations by kind |
| `mutual-blocks`, `nested-blocks` | blocks of more than one type; blocks that have auxiliary types for the nesting in them |
| `constructors`, `recursors`, `rules` | in those blocks, with the rules of the recursors |
| `var-expressions` to `bytes-expressions` | the expressions by kind (`var`, `sort`, `const`, `app`, `lam`, `pi`, `let`, `proj`, `nat`, `str`, `bytes`) |
| `expressions-before-theorems` | those given for a theorem, after the declaration before it |
| `expressions-needed-later` | those under a type, the value of a definition or a rule, which a later declaration can ask for: the others are of proofs |
| `most-in-use N D` | the most expressions that are given and not yet used for the last time, and the number of the declaration there, from 1 |
| `most-new N NAME` | the most expressions given for one declaration, and which |
| `tree-size` | the nodes of all types, values and rules, were every expression written out as a tree |
| `largest-tree N NAME` | the largest of those, and whose it is |
| `deepest-binders N NAME` | the most binders around a leaf, and in which declaration |
| `largest-variable`, `largest-level`, `largest-natural-bits` | the largest index of a variable, the nodes of the largest level, the bits of the largest literal |
| `naturals-from-B-bits N` | literals of B to B + 31 bits; the lines without one are left out |
| `declarations-with-new-below-2^K N` | declarations for which between 2^(K-1) and 2^K - 1 expressions are given (none for K = 0); as before |

For a `.vo` of Rocq, or for it and all that it requires:

| Line | Says |
|---|---|
| `libraries` | how many were read |
| `assumptions`, `definitions`, `opaque-constants`, `primitives` | the constants by what they are, those in modules, functors and module types among them |
| `inductive-blocks`, `types`, `constructors` | the inductive types, and the blocks they were declared in |
| `mutual-blocks`, `coinductive-blocks`, `template-blocks`, `primitive-records` | blocks of more than one type; of coinductive ones; those that are polymorphic by what they are applied to; types with primitive projections |
| `polymorphic-declarations` | constants and blocks that bind levels or qualities |
| `without-guard-check`, `without-positivity-check`, `without-universe-check` | declarations that say of themselves that Rocq left the check out |
| `modules`, `functors`, `module-types` | modules within the library; those of them and of the types that have a parameter; module types |
| `levels`, `level-constraints`, `qualities` | what the libraries and their proofs add to the global graph |
| `proofs`, `missing-proofs` | the proofs of opaque constants, which the constants name by number: those of one functor's applications name one proof |
| `terms`, and `rel-terms` to `array-terms` | the terms by Rocq's constructors, one that a file shares counted once |
| `objects`, `objects-read-over` | the objects of OCaml that the files have, and those of them that nothing is known of |

These are the figures by which the milestones of the plan choose bounds and
layouts, and by which two versions of a corpus are told apart.

## Exports of Lean

An export is a file of `lean4export`: JSON, a value a line. The first line says
who wrote it, for which Lean, in which format; the others give names, levels and
expressions, each with its number, and declarations that refer to them by these
numbers. The structure `LeanExport` of `lib/language/lean` reads it, and gives
the declarations one at a time.

### A malformed file

What is not to the letter an export is not read further, and the reason names
the line. Which verdict it is follows from what the four say:

| Verdict | For |
|---|---|
| `rejected` | what no version of the format has: a line that is not JSON or was cut, bytes that are not UTF-8, half a surrogate pair (as `\ud800`, or as three bytes), a member given twice, one that is missing or of the wrong sort; a name, level or expression whose number is not the one after the last of its kind, or that refers to a number not given yet; a literal that is no number, or not of whole bytes; a first line that does not name a format, or another line that does; an empty file |
| `declined` | what a later version may have: a format that is not one of the pins; a member, a kind of line, of name, of level or of expression, or a word (of the kinds of binders, hints, safeties, quotients) that is not of the format |
| `out of resources` | what is beyond a bound of rtt's own: a number that counts something (a number of parameters) of 10^9 or more, a variable's index or the number of a field of 2^29 or more, a literal past what `IntInf` holds (some 40 million digits), a store that is full, the VM's limit on the heap |

So a malformed file is never *accepted*, a fault in it never ends rtt with code
4, and what a newer exporter adds is not held against the proofs. Three
consequences:

* A file that was cut *between* two lines is a shorter file, and nothing in the
  format says otherwise.
* The arena of Lean's kernels has two files whose numbers are out of order or
  leave some out (`level-index-out-of-order`, `sparse-name-index`), for which it
  takes either answer: here they are *rejected*.
* That a file is well-formed says nothing of its declarations. A variable that
  no binder binds, a constant that is not declared, a name that is declared
  twice or a projection from what is no structure is for the kernel.

### Where the exporter and its description differ

The files and the exporter's source are followed, not the description beside it
(`format_ndjson.md`), which is of the format 3.1.0:

* From 3.2.0 on, a type of an inductive block has `isImpredicative`, `isK`,
  `hasProjections`, `hasEta` and `hasLargeElim`, and no `isReflexive`. The
  reader asks for those of the format that the first line names. None is
  believed: the kernel works them out.
* A literal of bytes, `byteArrayVal`, with its bytes in hexadecimal, is not
  described.
* An `opaque` always has `isUnsafe`, though the exporter's own parser goes on
  without it.

The names and the annotations of binders, and whether a `let` is one that does
not depend on its value, are checked and not kept: they mean nothing to the
kernel. An `mdata` is what it is around.

## Compiled libraries of Rocq

A `.vo` is a header with the number of a version and four values that OCaml's
`Marshal` wrote, each with an MD5 digest: what the library declares, the proofs of
its opaque constants, a summary, and code for Rocq's virtual machine. The
structures `RocqVo` and `RocqLibraries` of `lib/language/rocq` read them.

| Verdict | For |
|---|---|
| `rejected` | what Rocq does not write: segments that do not fill the file, a digest that is not that of its bytes, a value that is not of the type that is due there, down to each block's tag and size; a library that was compiled with another version of one that it requires, libraries that require one another in a circle, a file with another library than its name says |
| `declined` | a file of another version of Rocq; rewrite rules and their symbols; a segment, or a primitive type or operation, that is not known here; a library that none of the directories has |
| `out of resources` | values that are 200,000 deep in one another; a file whose declarations are many times its size by what they share; a store that is full |

* **What is read over.** Two parts of a file are for Rocq's tactics and notations.
  Their types are not written down anywhere, not in Rocq's own checker either, and
  the reader passes over them, once it has seen that they are values at all.
  `objects-read-over` counts what is in them, a fifth of the objects of Corelib
  and Stdlib.
* **What is dropped.** The code for the virtual machine is checked and not kept:
  the kernel computes by the terms.
* **NaN.** Rocq holds all NaNs to be one value and writes the bits that the
  machine happened to make. Here every NaN of a file has the bits
  `7FF8000000000000`.
* **What is left to the kernel.** Whether a variable has a binder, a constant is
  declared, or a constructor's type goes with its context.

## The versions

One version of each system is read at a time, and its rules are followed:

| | Version | Files |
|---|---|---|
| Lean | 4.38.0-rc1 | exports of the formats 3.1.0 and 3.2.0 |
| Rocq | 9.3.1 | `.vo` files of version 90301 |

A `.vo` of another version is *declined*, one of Rocq 9.3.0 (90300) among them:
the guard of 9.3.0 accepts closed proofs of `False` that 9.3.1 refuses, so the
two follow different rules.

The versions are the structure `Pins` of `lib/language/cic`, which `rtt --version`
prints. Both systems change their rules between versions, so a pin moves in a
commit of its own, which runs the corpora and the comparisons with the official
checkers again, and for Rocq makes the files of `tests/rtt/rocq/small` again.

## What a yes rests on

For `rtt check`: the exporter that wrote the file (for Lean; a `.vo` is Rocq's
own), the reader with the libraries that read JSON and UTF-8 for it
(`lib/json`, `lib/unicode`), or OCaml's values and their digests
(`lib/ocamlmarshal`, `lib/digest`), the kernel, `IntInf` and GMP, Rune's compiler, its
VM and collector. That is a different set from Lean's (C++, its compiler) and from
Rocq's (OCaml), which is what makes a second yes worth having.

For `rtt compile`: that, the exporter of what the kernel's export leaves out,
the forms of functions that Lean's compiler uses in place of the kernel's, the
eraser's casts, the tables of numbers and externs, and the array analysis.

### Checking stands alone

Nothing that compiling needs is in what a yes rests on. `rtt check` has a build
file of its own, `src/rtt/check.build`, which `rtt.build` uses. Compiled alone
it loads what its files name, and what those name in turn, and nothing else;
`rune --basis-deps` prints that list. The test `rtt/check-alone`
(`tests/runner/rttchecks.sml`) holds it to a list of libraries that checking may
name, and refuses

* a unit of Box (`lib/language/box`) or of the compiler (`lib/compiler`), and
  any other library that is not on the list;
* a file in a folder `erase` or `runtime` of `lib/language/lean` or
  `lib/language/rocq`, where the erasers and what compiled programs run on
  have their place;
* a unit of the program from outside `src/rtt`.

`rtt/check-alone-faults` plants such faults and wants each refused. A library
added to the list is a library added to the trusted base, so it needs a reason.

## How it is made

| Place | Holds |
|---|---|
| `lib/language/cic` | what both kernels share: the store of terms, names, verdicts, the report, the pins |
| `lib/language/lean` | Lean: the reader, the levels, the kernel, the eraser |
| `lib/language/rocq` | Rocq: the reader, the universe graph, the kernel, the eraser |
| `lib/language/box` | Box, the typed erased language, and what makes Mid of it |
| `src/rtt` | the commands: `check.build` with `check.sml`, `check_lean.sml` and `check_rocq.sml`; `read_only.sml` with `lean_census.sml`; `compile.sml`; the command line and `main.sml` |

**The store of terms** (`TERM_STORE`) is what the parts meet at. A term is a
number, given in the order of the file, and its node is asked for its kind and
its parts without allocation. One signature serves both theories, since it
holds syntax alone: a name, a sort, a level, an instance or a binder's
annotation is a number to it, and the theory keeps the table that says what the
number stands for. `PlainStore` is the store written to be read; readers and
kernels name `TermStore`, which is `PackedStore`: a word of 63 bits a node, with
what does not fit it in side tables, 2^29 terms at most. Only `PackedStoreFn`
knows how a word is laid out. Both are held to the same suite
(`tests/lib/language/cic/term_store.sml`), random terms are made in both and
compared, and the packed one is tested with hashes that are worth nothing too,
so that two nodes are told apart by what they say.

**The memory of a kernel** (`KernelMemory`) is its tables: what it has worked
out, by the identities of values. They have one bound together and are emptied
together, within a declaration when they reach it and after one when they hold
more than is worth keeping. That costs work and changes no answer, so a bound
of one entry, and emptying after every declaration, are modes to test a kernel
in.

**Box** ([its overview](../lib/language/box/README.md)) is where the erasers
arrive and the way to Mid starts. Its terms are those of MetaRocq's erased
language and its types are those of Mid, so what an eraser could not type is a
cast, and nothing else is believed: `BoxLint` types every node and refuses what
is not marked. `BoxEval` says what a program means, by an evaluator that keeps
the constructor of every value and stops with the place where a cast is wrong;
what the erasers and the compiled programs do is held to it. `PeregrineBox`
reads the programs that Peregrine compiles, with their types recovered as far as
one type says all that comes to a place, and writes ours for its evaluator to
judge.

**Tests** are run by `make test-rtt` ([testing.md](testing.md), *rtt's tests*).

rtt is not part of `make install` nor of `make dist` yet.
