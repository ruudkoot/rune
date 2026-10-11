# The specification oracle harness

What `tests/run-spec.sh` asks of an oracle, and how it judges the answer.
This is decision D10 of `docs/plans/specification.md`: the oracle of the
Definition is held to what `tests/run-tests.sh` checks of a program, through
a normaliser that compares the kind and position of a diagnostic rather
than its wording. The harness, the normaliser, the kinds table and the skip
list exist before any oracle does (milestone M1); the oracle that runs here
today is a stub, Rune itself (`oracle-rune.sh`), and M3's prototype is the
first real one. `docs/testing.md`, *The specification oracle*, is the
page for readers of the tree; this file is the contract for whoever writes
an oracle.

## Running it

    sh tests/run-spec.sh [--oracle CMD] [--rune BIN] [--vm BIN]
                         [--skip FILE] [--out DIR] [-j N] [FILTER]

Every program of `tests/lang` and `tests/errors` whose name is not on the
skip list (`tests/spec-skip.txt`, or `--skip FILE`) and contains `FILTER`
(a substring; all when absent) is run through the oracle, `N` at a time
(default: the CPUs). The outcome is one line per program, in file order,
`PASS NAME` or `FAIL NAME: why`, a `HOLE NAME: ...` line for every
diagnostic the kinds table has no entry for, and a summary

    run-spec: passed N, failed M, skipped K, holes H

The exit status is 0 only when nothing failed and there is no hole. What
the oracle printed for `NAME` is kept under `--out DIR` (default
`tests/out/spec`): `NAME.stdout`, `NAME.stderr`, the warning lines in
`NAME.warn` and the rest of standard error in `NAME.rterr`, and the
normalised warnings in `NAME.warn.norm` beside the test's in
`NAME.cwarn.norm`. `--rune` and `--vm` name the compiler and VM for the
stub (default `bin/rune-stack`, `bin/runevm-stack`); they reach the oracle
as the environment variables `RUNE` and `RUNEVM`, with `SPEC_OUT` for the
output directory, and another oracle may ignore all three. `make
check-spec-harness` is this script with the stub.

## The oracle command

`CMD` is split on blanks and run as

    CMD PROG.sml [ARGS...]

from the root of the tree, with the program's `.stdin` sibling on standard
input (else `/dev/null`) and the words of its `.args` sibling as `ARGS`.
The oracle finds any other sibling it needs beside `PROG.sml` (the stub
reads `PROG.vmargs`). It must behave in one of two ways.

**The program is rejected** (it does not elaborate, or does not parse): exit
with status 2 and print on standard error, first, one line

    FILE:LINE:COL: error: MESSAGE

`FILE` is the path it was given; `LINE` and `COL` are 1-based; `MESSAGE` is
free text, which the normaliser maps to a kind. Further lines are ignored.

**The program is accepted**: print its warnings on standard error, each a
line

    FILE:LINE:COL: warning: MESSAGE

then run the program with `ARGS` and standard input, letting its standard
output through unchanged, and exit with the program's exit status. A
program that ends by an uncaught exception exits 1 with the runtime's
first line of standard error, `runevm: uncaught exception NAME [PAYLOAD]`
(`docs/language.md`, *Runtime behaviour*, row `rt.exn.uncaught`); the
harness drops the name of the runtime before the colon on both sides, so
`uncaught exception Match` is the same line. Everything on standard error
that is not a warning line is taken to be the program's own (and the
runtime's), in order; the warning lines may come before, after or between,
since they are picked out by their shape.

Status 2 of an accepted program is the program's, not a rejection: the
harness reads an exit of 2 as a rejection only when the first non-warning
line of standard error is an `error:` line. No program outside the skip
list expects status 2.

## What passes

For `tests/lang/NAME.sml`, as `tests/run-tests.sh:4-14` states it for the
compiler and VM, with the diagnostics through the normaliser:

1. the oracle's warnings, normalised to a set of `KIND@LINE:COL`, equal
   the test's `.cwarn` normalised the same way (the empty set when there is
   no `.cwarn`);
2. the exit status equals `.exitcode` (0 when absent);
3. standard output equals `.expected` byte for byte;
4. when `.stderr-head` exists, the first non-warning line of standard
   error equals it (less the runtime's name).

A `.stderr` (the whole of standard error, exactly) and a `.restore` (an
image restored by a second VM) are not asked of an oracle; those programs
are on the skip list.

For `tests/errors/NAME.sml`: the oracle exits 2, and the kind of the first
line of its standard error equals the kind of the `.expected` text.
Positions are not compared, because the `.expected` text is a piece of a
message and carries none (two of them carry a whole line). A failure
reports both kinds and both texts.

## The normaliser and the kinds table

    sh tests/spec/normalise.sh [--kinds FILE] [--kind] [FILE...]

reads diagnostic lines and prints, for each, `KIND@LINE:COL` when the line
has the shape above, and `KIND` alone when it has no position (or always,
with `--kind`). `KIND` is the kind of the first line of `kinds.txt` whose
substring occurs in `MESSAGE`; `other` when none does. It is POSIX sh and
awk.

`kinds.txt` is lines `KIND<TAB>FIXED-SUBSTRING`, with `#` comments; the
order is the precedence, and the file's comments say why each block is
where it is. The kinds are named after the Definition's failures
(`unbound-identifier`, `type-mismatch`, `equality-type`, `rigid-tyvar`,
`signature-mismatch`, `duplicate-binding`, `syntax`, `fixity`, `lexical`,
`flex-record`, `overload`, `type-escape`, `toplevel-free-tyvar`, ...) and
the three warnings of Section 4.11 are `nonexhaustive-match`,
`redundant-match` and `nonexhaustive-binding` (`src/elab/exhaust.sml:242-277`).
The substrings are Rune's today, chosen so that every one of the 67
`tests/errors/*.expected` texts and every `.cwarn` line has a kind; an
oracle with wording of its own adds its substrings under the same kinds.
Two rules of thumb when adding a line: Rune wraps a failure in its context
(`function argument: type mismatch between X and Y (type t does not admit
equality)`), so the entry for what is inside the parentheses goes before
the entry for what is around them; and a `.expected` text is a piece of a
line, so the substring must be inside the piece, not only inside the line
(`tests/errors/err.sig_val_general.expected` ends at `but`).

A `HOLE` is a diagnostic that maps to `other`: the oracle's, reported with
the line, or the tests' (`.cwarn`, `.expected`), which the harness checks
for every program selected, skipped or not, before running anything. A
hole fails the run, since a kind of `other` on both sides would pass a
comparison that compared nothing.

## The skip list

`tests/spec-skip.txt` has the format of `tests/portability-skip.txt`: a
program's name first on its line, then `CATEGORY: reason`; the header
defines the categories (`IMAGE`, `VM-OPTIONS`, `TRACE`, `STDERR-EXACT`,
`RUNTIME`, `OS`, `SOCKET`, `FORK`, `DATE`, `CLOCK`, `RUNE`). On it is what
is bound to this VM or to the operating system by its nature, and the four
`tests/errors` programs whose rejection is Rune's rather than the book's (a
budget, an extension); not what the current oracle happens to lack. M7
revisits it when `lib/basis` runs on the real oracle.

## What M3's oracle has to do

Read `PROG.sml`, elaborate it by the book, and either exit 2 with an
`error:` line whose message contains a substring that `kinds.txt` maps to
the right kind (add the oracle's wording to the table under the kind the
rule names), or evaluate it with `print` and the primitives the programs
reach, with warnings as `warning:` lines placed by the parser's
positions (D10: Rune's parser's until M6, since then the reference
parser's, which places them where Rune's does). Run
`sh tests/run-spec.sh --oracle 'CMD'` and read the `FAIL` and `HOLE` lines;
a program the oracle cannot run yet is not put on the skip list, it stays a
`FAIL` until it can.

## Since M4 and M7: the real oracle, the lists, the image

`tests/spec/oracle-runespec.sh` is the reference interpreter under this
contract: `bin/runespec` (the self-hosted build; `RUNESPEC=bin/
runespec-mlton` for the faster loop) with the spec files of
`spec/sml97` and the Rune layer `spec/rune/rune.rs`, starting from the
image of the two bases that `make spec-basis` writes to
`tests/out/spec/basis.img` after elaborating and evaluating `lib/basis`
through the rules (`docs/spec.md`, *The Basis Library*). Two options of
`run-spec.sh` serve it: `--only FILE` names the programs to run (one per
line; `tests/spec/core-programs.txt` is the 167 Core programs of the
roadmap's M3 gate), and `--expect FILE` names programs that must FAIL
with a reason each (`tests/spec/core-expected-failures.txt` for the Core
list, `tests/spec/expected-failures.txt` for the whole suite): a listed
program that fails is reported as an expected failure, a listed program
that passes is a FAIL, so the list cannot rot. The summary line then
reads `run-spec: passed N, failed M, expected failures E, skipped K,
holes H`. `tests/spec-skip.txt` keeps the programs no reading of the
book can run (its header names the categories, among them `TIME` for the
loops the engine's constant makes slow); the kinds table has a block for
runespec's own wordings and one for HaMLet's (`oracle-hamlet.sh`), and
`oracle-gap` for a primitive the interpreter does not implement.
