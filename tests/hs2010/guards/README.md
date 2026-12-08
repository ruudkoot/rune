# D14's oracle test: pattern guards in Sestoft's trees

At `-O2` rhc matches a clause's pattern guard of one of its variables, `p <- v`, as a test of Sestoft's decision
tree (the haskell2010 roadmap's D14, C; `HsMatch.guarded`), so that what a guard that failed tested is known to the
guards and the clauses after it. A's translation, every guard in its clause's right-hand side as the Report's order
has it, is the oracle: `bin/rhc --guards=opaque` keeps it at `-O2` too.

Each program here is compiled by `bin/rhc -XHaskell2010 -O2` both ways, `--guards=tree` and `--guards=opaque`, and
both bytecodes run on the register VM with `NAME.stdin` print `NAME.expected` (GHC 9.4.7's output) and end with
`NAME.exitcode`, 0 where there is none (`hs2010/guards/NAME`, `tests/runner/hsguards.sml`). Each is here for a test
the trees take, so its two bytecodes differ, but a program with `NAME.budget`, a sharing budget of
`tests/hs/perf`'s form, each way's bytecode run on its lines `a` and `b` under `bin/runevm --count`.

| Program | What it holds |
|---|---|
| `sestoft` | E3's: `h`'s second clause does not test `Just` again once its guard `Just k <- m` has failed |
| `arms` | tests of a clause's variable, of a field, of a test's variable; several guards each led by one; case alternatives; an as-pattern's variable; a tuple and a list; guards that stay in their clause |
| `bottoms` | a test forces what the Report's order forces, once the clause's patterns have matched |
| `lifted` | arms reached at several leaves, each a function of its clause's variables and its tests' |
| `where` | a clause with a `where` keeps its guards: its bindings, made once for all of them, are not made again for each |
| `fallthrough` | a pattern guard's fall-through is bound once and lazily (rule (c)'s `y`), evaluated only where its guard fails; the trees take none of its tests |

`-XHaskell2010` is 2010's language over Haskell 98's library, which checks where the 2010 library does not yet. The
same test runs over the 2010 table's run programs that have a pattern guard (`hs2010/guards/table`) and over the
2010 corpus (`hs2010/guards/corpus`, nightly: E8's run tier run, its accept tier compiled), both with
`--language=haskell2010` and pending until rhc checks a 2010 program.
