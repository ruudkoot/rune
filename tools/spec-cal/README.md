# spec-cal: the H1 calibration engine

This directory holds the calibration prototype of the specification
roadmap (`docs/plans/specification.md`, section "The calibration
prototype", and milestone M1): a throwaway engine in Standard ML that
loads the draft runespec surface `N-H1-proto.rs` (the nucleus N of the
Definition with the additions the test programs needed, 1,056 lines, 126
rule texts expanded to 167 instances) and runs the static and dynamic
semantics of the Definition as rules, by depth-first search with
first-order unification, on programs of `tests/lang` and `tests/errors`.
It parses the programs with Rune's own front end (`src/util`,
`src/frontend`, `src/elab/types.sml`, `src/core/ty.sml`,
`src/elab/overload.sml`, linked by path, not copied), converts the AST to
the spec's objects, mode-checks the rules at load, and prints the
program's output and, on request, the derivation.

It is kept for its numbers: `RESULTS.md` is the table of
`research/PROTO-report.md` reproduced in the tree, and `make spec-cal`
regenerates it. It is not built by `make` and is not part of `make
check`, and it is deleted at M4, when the real engine replaces it. Do not
extend it.

## Building

The compiler's sources are named relative to this directory
(`../../src/...`) in `runespec-cal.mlb`, `runespec-cal.cm` and
`sources.txt`. One build at a time; all three compilers print the same
single warning (a non-exhaustive match in `engine.sml`, line 260).

MLton (the build `make spec-cal` uses; 20 s):

    sh tools/spec-cal/build.sh          # MLTON=... names another mlton

Rune itself, from the tree root (1.5 s; the binary runs on `bin/runevm`
and is four to five times slower than MLton's):

    bin/rune -o tools/spec-cal/runespec-cal.rbc \
      $(sed -e 's|^\.\./\.\./||' -e '/^src\//!s|^|tools/spec-cal/|' \
            tools/spec-cal/sources.txt)
    bin/runevm tools/spec-cal/runespec-cal.rbc \
      tools/spec-cal/N-H1-proto.rs tests/lang/dec.val_simple.sml --count

SML/NJ, from this directory (4 s with 110.79 once CM's binfiles of the
compiler's sources exist; CM writes them into `.cm/` directories beside
the sources, which git ignores):

    ml-build runespec-cal.cm RunNJ.entry runespec-cal-nj
    sml @SMLload=runespec-cal-nj.x86-linux N-H1-proto.rs PROG.sml --count

The sources follow the portability rules of `docs/building.md`: top-level
structures only, no `IntInf` literals, no assumption on the width of
`int` (words wrap at 2^28), and the Basis subset Rune provides.

## Running one program

    runespec-cal SPEC PROG.sml [--derive static|dyn|both] [--latex N]
                               [--count] [--static-only] [--trace]

`SPEC` is `N-H1-proto.rs`. Standard output is what the program prints
through the dynamic semantics, in the form of Rune's `.expected` files;
standard error carries the loader's `mode:` lines (two, for rule 28's
free type name), an `error:` line when a declaration is rejected, and
with `--count` one `count:` line: static and dynamic derivation nodes
and depth, search attempts (rule applications whose conclusion unified,
including the ones backtracked), unifications, rules and builtins
loaded, and the timer's readings in milliseconds.

* `--derive static|dyn|both` prints the derivation of each top-level
  declaration, one node per line, `[rule N] inputs |- phrase => outputs`,
  indented by depth.
* `--latex N` prints rule N in the book's macros (repeatable); with no
  program only the spec is loaded and the prelude elaborated.
* `--static-only` elaborates without evaluating (the error programs).
* `--trace` prints every rule attempt (`try rule N.i on phrase`),
  indented by depth.
* `--no-prelude` skips the seven library functions elaborated as SML
  source at start-up (`not`, `ignore`, `!`, `length`, `map`, `hd`,
  `foldl`).

The exit status is 0 when the program ran, 1 when it was rejected or is
outside the fragment N.

## run-all.sh

    bash tools/spec-cal/run-all.sh

runs the 20 language programs with `--count` and the 4 error programs
with `--count --static-only`, from the tree root, and prints one line a
program: `PASS` when the exit status is 0 and standard output equals
`tests/lang/PROG.expected` (for the error programs, when the program was
rejected with an `error:` line), the wall time around the process, the
non-blank, non-comment source lines, the `count:` numbers and the first
line of standard error that is neither `mode:` nor `count:` (the reason
of a rejection). It writes `tests/out/spec-cal/PROG.out`, `PROG.err` and
`run-all.log` (the table); `tests/out` is ignored by git.
`RUNESPEC_CAL="bin/runevm tools/spec-cal/runespec-cal.rbc"` runs another
binary through the same harness; the counts are the same whichever
compiler built the engine.

The counts are deterministic. The wall times are one run on a shared
machine; they order the programs and nothing finer. Three of the twenty
programs fail by design: `mod.functor_basic`, `mod.wheretype_basic` and
`mod.ascription.opaque_basic` use signature declarations (rules 66 and
88) and opaque ascription (rule 53), which are not in N.

## Size

| file | lines | what |
|---|---|---|
| `term.sml` | 176 | the book's objects as first-order terms; maps as sorted association lists; fresh-name counters; printing |
| `unify.sml` | 212 | unification with a trail, occurs check on type sorts only, sorted variables, overloading classes, row unification |
| `rules.sml` | 70 | the rule language as data |
| `rsparse.sml` | 949 | the parser of `N-H1-proto.rs` (sections, grammar, judgements, rules, options, execution table) and the mode analysis |
| `builtins.sml` | 415 | the book's operations (`define ... builtin` and the uninterpreted `where`s): 28 entries |
| `modules.sml` | 85 | signature matching, functor instantiation, the rule-17 agreement on type names |
| `pretty.sml` | 85 | SML-like printing of phrase terms |
| `engine.sml` | 364 | depth-first search with premise-prefix sharing; the state and exception conventions; delayed checks; recursive premises; families; fresh names |
| `deriv.sml` | 15 | derivation printing |
| `fromast.sml` | 324 | Rune's AST to phrase terms; the derived forms, the scoping of explicit type variables, the reduced syntax |
| `basis.sml` | 153 | the initial basis slice; 22 `APPLY` primitives; the prelude |
| `latex.sml` | 67 | rules in the book's macros |
| `main.sml` | 161 | the top-level loop (rules 87 to 89 and 184 to 189), defaulting, timing, counters |
| `run.sml`, `runnj.sml` | 10 | the entry points (MLton and Rune; SML/NJ) |
| engine total | 3,086 | |
| `N-H1-proto.rs` | 1,056 | the spec copy; every change from `specimens/N-H1.rs` carries a `PROTO:` note |
| `runespec-cal.mlb`, `runespec-cal.cm`, `sources.txt` | 87 | the source lists for MLton, SML/NJ and Rune |
| `build.sh`, `run-all.sh` | 54 | the build and the harness |
