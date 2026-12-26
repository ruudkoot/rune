# rtt

rtt checks proofs of Lean 4 and of Rocq with kernels of its own, and is to
compile programs of both through Rune. It is written in Standard ML and built
by Rune alone (`make rtt`; `rtt.build`). The plan, with the decisions and the
measurements behind them, is
[plans/language/rtt.md](plans/language/rtt.md).

**What works today.** The program, its commands and its report are here, and
both commands answer *declined* for every file: no reader, no kernel and no
eraser is written yet. `rtt check` tells an export of Lean from a `.vo` of Rocq
by its first bytes, and says of a `.vo` whether it is of the version it is made
for.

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
| `--memory MIB` | how much of memory the check may hold; 4096 MiB unless it is given |
| `--time SECONDS` | how long it may take; without end unless it is given |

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
  because     reading an export of Lean is not written yet
              the kernel for Lean is not written yet
  unchecked   every declaration
```

With `--json` the report is an object with the same parts (`CheckReport.json`),
all of them always, and the exit code beside the verdict:

```json
{"verdict":"declined","exitCode":2,"files":["Init.ndjson"],"rules":"Lean 4.38.0-rc1","reasons":[{"declaration":null,"why":"reading an export of Lean is not written yet"},{"declaration":null,"why":"the kernel for Lean is not written yet"}],"counts":{},"axioms":[],"native":[],"unchecked":["every declaration"]}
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
checkers again.

## What a yes rests on

For `rtt check`: the exporter that wrote the file (for Lean; a `.vo` is Rocq's
own), the reader, the kernel, `IntInf` and GMP, Rune's compiler, its VM and
collector. That is a different set from Lean's (C++, its compiler) and from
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
| `src/rtt` | the commands: `check.build` with `check.sml`, `check_lean.sml` and `check_rocq.sml`; `compile.sml`; the command line and `main.sml` |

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

**Tests** are run by `make test-rtt` ([testing.md](testing.md), *rtt's tests*).

rtt is not part of `make install` nor of `make dist` yet.
