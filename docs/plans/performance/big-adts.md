# Roadmap: compiling big datatypes in linear time

**Rune compiles a datatype of many constructors, and a match of many arms, in time quadratic in their size** (the
figures are the experiments', marked there).
- **A datatype of 10,000 constructors and a `fn` naming each takes 10.9e9 instructions,** about 10 s on an idle
  machine (`docs/plans/lifting-limits.md`, its M2); the declaration alone of 50,000 takes 390 s, and one of 100,000
  would take some 25 minutes [inferred: x4 of 390 s]. Every stage that sees the datatype or the match grows as N^2:
  elaborate, translate, Simplify, ToMid, Lower, Registers (E1).
- **Three walls come first.** A match on 3,000 int constants and a two-column match of 10,000 rules are compile errors
  on the budgets; past 65,536 constructors a program that names a high tag compiles and is refused at load (E1, E2).
- **The tools are worse.** `--units`, the REPL and the language server build a key of the whole constructor list for
  every constructor: 497 s and 65.5 GB allocated for the declaration of 10,000 under `--units`, 103-113 s for each
  check of a file of 5,000 in the language server, after every edit (E1).
- **Some of it runs slowly too.** A match on N int constants, or on a few of a big datatype's constructors, runs as a
  chain of one test per arm (E3).

**What it plans** (the figures are the prototypes', marked in the experiments):
- **A guard** (M1, D1): every shape at N and 4N on every path, per stage, counts not times; the shapes and paths
  already linear in `make check`, the rest and 100,000 nightly.
- **Every stage linear** (M2-M8, D2, D3, D6, D7, D9), each with a change of a few dozen to 300 lines with its tests:
  maps and merge sorts in the elaborator, one pass to split a match's column, no chain of joins for Simplify, a
  datatype's constructors kept as a vector in `Ty`, linear loop heads in Registers, the unit basis shared by a stamp
  each constructor carries, linear lints. Most change no output; M6 moves every pinned bytecode once (D2 B), and M5
  and M7 the unit format's version (D3 B, D6 C). E2's prototypes compile every
  shape at 100,000 at -O0, -O1 and -O2, and five of them under `--units` and both lint levels, with exponents of at
  most 1.07, and the bootstrap's compile (*Measuring*) takes 7.4% fewer instructions.
- **Dispatch by a table or by halving** (M9, D4, D5) for 32 or more int or char constants or sparse constructor
  arms: a `SWITCH` that takes an int for dense runs of constants, a table with holes for sparse tags, a halving for
  the rest; halving alone is 220 times fewer bytecode instructions a call at 10,000 constants; at a threshold of 32 the
  compiler it builds is byte for byte the same (the table with holes and the int switch not yet measured there).
- **Datatypes past 65,536 constructors** (M10, D10), as long as at most 65,536 of them carry an argument (the nullary
  ones to 2^30 - 1, and 1,000,000 in one match until Lower splits a `SWITCH`): 43 lines in the prototype, no cost at
  run time, no change of format.
- **rhc** (M11): the shared passes linear on rhc too; its front end's own sites handed to the haskell2010 campaign
  (*Appendix: rhc's front end*), as the brief asks.

**It objects to the brief, and to the target set with it, in four places** (*What the brief gets wrong*): the cost is
in arms and constants as much as in constructors; the worst paths are the tools, not the compile; part of the cost is
at run time; and the target of 100,000 needs a decision on how tags past 65,535 are numbered and loaded, which the
compiler cannot make alone.

Writing it found seven defects (*Appendix: defects*), and that one of the sites, Registers' search for loop heads, costs
every compile: 5.3% of the bootstrap's compile (E2) [counted].

It was written on 2026-12-01 against master `fb0af07f2`, on branch `big-adts`, and decided the same day. The owner
took every recommendation but three: D3 B keeps a datatype's constructors as a vector in `Ty`'s own representation
(M5); D4 C adds a `SWITCH` on ints to the halving (M9); D6 C carries the stamp in each constructor's information (M7).
It was built on branch `big-adts` from 2026-12-01 to 2026-12-06: *At the close* says what was built against what was
planned, and what is left to the owner; *After the close*, the three fixes the owner then asked.

What it rests on:
- **The code:** a reading of every pass that sees a datatype or a match, in Rune and in rhc (the exploration, *Where
  we are*).
- **Six experiments** (*The experiments*): a census of every stage on every path, to 50,000 where a compile finished
  within 600 s (E1); throwaway fixes of every site but one, measured where a shape reaches it, and byte-identical but
  for D2's V2 (E2); dispatch at run time (E3); seven other compilers on the same programs (E4); rhc before and after
  the shared fixes (E5); tags past 65,535 (E6).
- **Throwaway prototypes,** kept as patches (*Appendix: prototypes*).

## Status

Written 2026-12-01 against master `fb0af07f2`; decided by the owner the same day (*Decisions*); implemented from
2026-12-01 to 2026-12-06 on branch `big-adts`, each milestone built in a worktree of its own, merged there, and pushed
once `make check` and the targets its change asks for passed on the merged tip in a fresh worktree (*At the close*).
The owner asked for three fixes after the close, built the same way on 2026-12-06 (F1 to F3, *After the close*).

| Milestone | Decision | State |
|---|---|---|
| M1. The guard | D1, D8 | done: `e28389885`; `ebccb877d` (M1b: the guard's list measured again after M2 to M5, four breaks of the merge fixed) |
| M2. Registers: loop heads and switch tables | | done: `3613a1b05` |
| M3. Elaborating datatypes, specifications and tuple matches | D9 | done: `7732ed489` |
| M4. Match compilation | D4 (the compile) | done: `9ae8e3f78` |
| M5. Datatype facts in the middle and back end | D3 | done: `29e303c00` |
| M6. Simplify | D2 | done: `9c6e065e2` |
| M7. The unit basis, the REPL and the language server | D6, D7 | done: `3b6e9ba1b` |
| M8. The lints | D7 | done: `c4f7f1f24` |
| M9. Dispatch at run time | D4 C, D5 | done: `54513adec`; `655feb5b1` (its drivers under the units oracle's loader) |
| M10. Past 65,536 constructors | D10 | done: `ea22fc90f` |
| M11. rhc on the shared passes, and the hand-over | | done: `db9d03309` |
| F1. Wide constants made once each (defect 8) | | done: `df419909e` |
| F2. A first column that is a variable in every rule | | done: `1d5db3bf5`, `2bea5ba86` |
| F3. `SWITCHWORD`, and `SWITCHINT` below 0 | | done: `11b324493`, `438d2ac28` |

**Open with the owner.** What *At the close* puts to the owner: Registers' stack at 100,000 string constants (D8),
the departures; *Appendix: rhc's front end* to the haskell2010 campaign.

## Found while writing this roadmap

Each item's figures are its experiment's, marked there.

- **Ordinary code pays for one of these sites** (E2): Registers' search for loop heads asks every block about every
  block (`lib/compiler/backend/regs.sml:387-394`). Making it linear saves 5.31% of the bootstrap's compile; with every
  fix, the bootstrap's compile takes 7.4% fewer instructions, with byte-identical output.
- **Past 65,536 constructors a program that names a high tag compiles and cannot run** (E2, E6): an object's header
  holds the tag in 16 bits (`runtime/value.h:115`), and both VMs and runeopt refuse a tag above 65,535 at load
  (`runtime/register/isa_regs.c:24`, `runtime/stack/isa_stack.c:169`, `src/opt/rbc.sml:268`); the compiler gives no
  error. Defect 1.
- **A match on 3,000 int constants is a compile error** (E1): MatchComp translates the constant's type for every row
  at every level, against the declaration's type budget. Defect 2.
- **`docs/plans/lifting-limits.md`'s M2 made the redundancy check linear, but not on a tuple** (E1, E2): a two-column
  match of 10,000 rules is refused on `--match-work`. Defect 3.
- **An earlier fix of the unit basis left half of its cost** (E1): the comment at
  `lib/compiler/driver/unitbasis.sml:2028-2031` records that a datatype's sibling list, once written whole for every
  constructor (7 MB for MLton's DotColor), is written once; the key that finds it is still built whole for every
  constructor. `--units`, the REPL and the language server are the slowest paths by far: 497 s for the declaration of
  10,000 constructors.
- **The language server analyses a big datatype again after any edit of its file**, a comment's too (E1). Defect 4.
- **AstLint at level 2 is 87% of a signature's compile** (E1): an insertion sort whose every comparison explodes both
  labels into lists of characters (`lib/compiler/elab/astlint.sml:125-136`). Defect 5.
- **`runevm --count` is silently ignored with `--restore`** (E1): the restore path (`runtime/main.c:256-307`) never
  applies `--count` and takes the image's flag (`runtime/image.c:647`). Defect 6.
- **The REPL exits with status 0 when a file it loads fails to compile** (E1): it prints `uncaught exception Fail:
  use: ... has errors` (`src/repl/repl.sml:275-277`), so a script that loads a file cannot tell. Defect 7.
- **rhc's chain meets two Simplify sites nobody had listed** (E2, E5): `callOnce`
  (`lib/compiler/core/simplify.sml:1584-1587`) takes a census of the whole body (`usesItself`, `:1589`) before it asks
  whether the call is in the body's own code (`calledHere`), and `keepFun` weighs a body by its whole size rather than
  the bounded `sizeAtMost` (`:1546`). Two lines; rhc's Simplify becomes linear.
- **rhc's declaration alone is quadratic in one line** (E5): `lib/language/haskell/coretomid.sml:382-384` takes the
  length of the constructor list for every constructor: 79% of rhc's compile of a 20,000-constructor `data`.
- **Corrections to the exploration** (the reading of the code before the experiments, *Where we are*): the plain
  shapes never reach the back end at -O1, which folds the one call on a constant, so every measurement of the back end
  uses a live argument (E1); stringSwitch's grouping is quadratic within a length group
  (`lib/compiler/core/matchcomp.sml:433-440`, E2); ToMid's cost has two halves, the fold and `Ty.conArg` per `Decon`
  (E2); the exploration's rhc citations of `src/rhc/desugar.sml` (a file of 143 lines; the citations reach line 1,595)
  are of `lib/language/haskell/desugar.sml` (E5); the elaborator's descriptors
  (`lib/compiler/elab/elaborate.sml:1468-1484`) are O(K N) with K at most 256 open constructors (`Ty.flatTags`,
  `lib/compiler/core/ty.sml:517`), a constant (E2).

## The request

The owner's brief, as written. It is `docs/plans/performance/big-adts.md` in the main tree, untracked (451 bytes, md5
`cab0f66449827c7b372390d8ceda0efe`), which this roadmap replaces on its branch:

> - this is a draft roadmap to improve compilation speed of adts with a lot of constructors
>   - read critically and object where you disagree
> - during the lifting-limits.md roadmap we found there are more places where compilation is quadratic in the number of constructors of a data type. fix this in rune.
> - you may check rhc as well, but if the same issue exists in its frontend then i will ask the haskell2010 agent to fix it to avoid merge conflicts

Asked on 2026-11-30, the owner set the target: every pass linear or N log N in a datatype's constructors and a match's
arms, to 100,000 constructors compiled in seconds, held by a scaling test in `make check`; the campaign could use the
whole machine.

Read as requests, with the target, it asks for four things, and asks that each be questioned:

1. **Find every place** where compiling is quadratic in the number of a datatype's constructors, beyond the one
   lifting-limits fixed (match analysis, its M2).
2. **Fix them in Rune.**
3. **Look at rhc**, and where its front end has the same problem, report it rather than fix it: the haskell2010
   campaign owns that code, and fixes there from two campaigns would conflict.
4. **Reach 100,000 constructors** compiled in seconds, every pass linear or N log N, and hold it with a scaling test
   in `make check`.

## What the brief gets wrong, leaves open, or makes dangerous

The brief asks to be questioned. Where the evidence disagrees with it, or with the target set with it, or adds to
them:

**"Quadratic in the number of constructors" is too narrow.**
- **Three walls come before the time does.** A match on 3,000 int constants, or 5,000 string constants, is a compile
  error at -O1 (`type translation exceeds 50000000 steps`): MatchComp translates the constant's type again for every
  row at every level, against the declaration's type budget (E1). A two-column match of 10,000 rules is a compile error
  on the match budget: the index of lifting-limits' M2 covers a column of constructors, not a tuple of them (E1). And
  past 65,536 constructors a program that names a high tag compiles but cannot run: both VMs and runeopt refuse a tag
  above 65,535 at load, and the compiler says nothing (E1, E2, E6) [counted]. SML sets none of these limits.
- **Arms and constants cost as constructors do.** Generated code that has a big datatype also has its inverse, a match
  on N int or string constants, and a two-column match (a comparison by pairs). Each has a quadratic stage of its own
  (E1). This roadmap covers constructors, arms and constant arms; the costs in the number of datatypes of a group and
  in a signature's size are listed and fixed only where cheap (D9; E1) [counted; read].
- **One stage that is quadratic in arms is quadratic in ordinary code too.** Registers finds a function's loop heads by
  asking every block about every block (`lib/compiler/backend/regs.sml:387-394`). Making it linear saves 5.31% of the
  bootstrap's compile, and all the fixes together 7.4% (E2) [counted]. The brief's work pays on every compile, not
  only on big datatypes.

**The whole-program compile is not the worst path.** `--units`, the REPL and the language server keep a unit basis, and
its writer builds a key of every constructor's whole sibling list for each constructor: the declaration alone of
10,000 constructors takes 497 s and allocates 65.5 GB under `--units`, and the language server spends 103-113 s on
every check of a file of 5,000 constructors, a comment's edit too (E1) [timed, load 20-31; counted]. The lints add
quadratic checks at level 1 (the REPL's) and one worse than quadratic at level 2 (the tests'). A target held only on
`bin/rune prog.sml` would leave the tools users wait on.

**The compile is half of it.** A match on constructors runs in constant time on every engine, because a `SWITCH` goes
through a table. A match on N int or char constants runs as a chain of N tests (14,124 bytecode instructions a call
at 10,000), and one on sparse tags as a chain of tag tests (1,811 at 10,000) (E3) [counted]. Whether run time is in
scope is a decision (D4, D5), not an assumption; the evidence favours fixing both, from 32 arms up, where a build of
`rune.build` does not notice (E3).

**"Fix this in rune" has a floor the compiler cannot lift alone.** With every fix, every shape compiles at 100,000
constructors in time linear in its size, but none of the 46 programs naming a tag above 65,535 runs (E2) [counted].
The owner's target of 100,000 needs a decision on how tags past 65,535 are numbered and loaded (D10).

**What it serves.** No real program is near these sizes: the bootstrap's largest datatype and match have 73
constructors and arms, the Basis's 12; the largest elsewhere are MLton's DotColor (468 constructors) and a generated
parser's action table (948 int arms) (E1) [estimate]. The fixes serve generated code, and their constraint is that
real code must not pay for them; it does not (it gains, above).

**100,000 is ahead of every other implementation.** No compiler measured compiles a 100,000-arm match in seconds; only
OCaml (with a stack beyond 8 MiB) and SML/NJ (without its printing) compile a 100,000-constructor declaration linearly
in seconds, GHC -O0 does linearly in 239 s, and Moscow ML refuses more than 249 constructors (E4) [counted; timed,
load 21-37]. Every quadratic site in Rune is a list searched once per element, with a linear form (one, off the
default path, is not prototyped) [inferred], so the target is reachable, and E2 reached it for the compile.

**rhc.** The brief expects rhc's front end may share the problem. It does, and the shared passes are the other half
of rhc's cost. rhc's -O1 makes N nested functions, not joins, and our Simplify, Lower and Registers are quadratic on
them: the shared fixes make the shared stages linear on rhc at -O1 (exponents 1.01-1.08; at -O2 a few terms remain,
M6) and cut their instructions 2.3 to 50 times (the whole compile's 1.4 to 14 times), a 1,000-constructor type
deriving `Ord` from 7.56e9 to 1.09e9 instructions for the whole compile (E2, E5) [counted]. But most of rhc's time and
nearly all its allocation is its front end's: Core to Mid allocates 96-99% of the bytes, and a function of 5,000
clauses takes about as long after the shared fixes as before (E5) [timed, load 19-30]. What remains is the front
end's: Mid's text built by nested concatenation, the Report's match order, CoreLint, `deriving`. It goes to the
haskell2010 campaign, as the brief says (*Appendix: rhc's front end*); this roadmap fixes the shared passes and holds
rhc on them (M11).

**What is not a problem, or only a small one.** Deep recursion: the passes recurse once per rule or constructor, but
need at most about 470 bytes a constructor, 47 MB at 100,000, inside the 1 GiB default stack (E1) [counted to 10,000;
inferred beyond]. Equality on a big datatype: its admission is constant per type, and `=` on a nullary datatype
becomes an immediate compare; deciding that walks the constructors on every `=`
(`lib/compiler/core/simplify.sml:244-251`), quadratic only in the number of `=` on the type, which M6 fixes [read].

## Where we are

Before the experiments, three read-only agents read every pass for costs in a datatype's size (the exploration below;
its list is *Appendix: every site*, column X). Citations are against `fb0af07f2`. A datatype's constructors are
numbered by name, not by position: `Types.tagNames` sorts the names (`lib/compiler/elab/types.sml:191-200`), so that a
specification and the datatype that matches it number alike. Every constructor's information carries the whole list
of its siblings, by name and whether each has an argument (`lib/compiler/elab/elaborate.sml:2051,2065-2066`): one
list, shared by the N constructors [read].

A match is compiled by `MatchComp.trees` into a decision tree when it has two rules or more
(`lib/compiler/core/matchcomp.sml:686`): a column of constructors becomes a chain of tag tests, one per constructor
the column names, and each rule's body becomes a join point that the tree's leaves jump to. ToMid folds the chain of
tag tests into one `Case` (`lib/compiler/core/tomid.sml:248-258`), and Lower makes that a `SWITCH` when it is dense
enough, or a chain of tests when it is not (`lib/compiler/backend/lower.sml:704-736`). The stack VM, the register VM,
both JIT tiers and runeopt dispatch a `SWITCH` through a table (`runtime/stack/interp_cases.h:395-407`,
`runtime/register/reg_cases.h:552-566`, `runtime/register/jit/emit.c:1132-1153`, `src/opt/x64.sml:701-716`) [read].

What follows is each stage that is not linear, in the order a compile meets it, with its share of a compile from E1.
*Appendix: every site* lists each one with its complexity, the path that reaches it, and the milestone that fixes it.

### Elaborating a datatype

Five loops in the elaboration of a `datatype` declaration are each quadratic in its constructors
(`lib/compiler/elab/elaborate.sml:2047-2075`) [read]:
- `Types.tagNames` sorts the names by insertion (`lib/compiler/elab/types.sml:192-194`), copying the prefix it walks;
- `tagOf` finds each constructor's tag by walking the sorted names (`lib/compiler/elab/elaborate.sml:2048-2050`);
- the siblings list asks, for each name, `List.exists` over every constructor; a nullary constructor never stops it
  early (`:2051`);
- the duplicate check walks the constructors already seen (`:2057`);
- the arguments are sorted by tag by insertion, from a list in the reverse of the declaration's order (`:2072-2075`).
They run for every datatype declaration, `abstype` included (`:2125`), and for every datatype specification in a
signature (`:2705`), so a signature, the structure ascribed to it and a functor's parameter each pay them. The
declaration alone of 10,000 constructors is 2.24e9 instructions, 99.6% of them in elaborate, and 55.5e9 at 50,000
(E1) [counted]. A datatype specification in a functor's signature also sorts by insertion (`specDatatypes`,
`:1193-1196`), as do an `_export`'s layouts (`consLayout`, `:1375-1382`); the language server's tracking finds each
constructor's span with `List.find` (`:2079-2080`) [read].

### Analysing a match

Lifting-limits' M2 made the redundancy check linear in the rules of a column of constructors, with an index by the
first column's head (`lib/compiler/elab/exhaust.sml:182-197`). A tuple is one head, `HRec`, for every row, so
`specializeIn` (`:206-219`) merges every earlier row back for each rule that `checkRedundant` asks about
(`:342-348`): a two-column match of N rules spends about N^2 steps (N^2/2 rows merged, each a step and another in the
next column) and stops between 8,500 and 10,000 rules on `--match-work`'s 100,000,000 (E1) [read; counted].

### Compiling the match: MatchComp

A column of constructors costs four quadratic terms (`lib/compiler/core/matchcomp.sml:562-584`) [read]: the tags it
names are gathered with `List.exists` and `ts @ [t]`; each tag's `hasArg` is `List.nth (cons, t)`; each tag's branch
filters every row with `List.mapPartial rowFor rows`; and the rules are fetched with `List.nth (rules, i)` (`:681`). A
column of constants is split one constant per level (`oneConstant`, `:627-639`), re-stripping the rows at each
(`:524`), and asks `literal` of both constants for every row (`:616-625`); `literal` builds the constant's expression
(`:401`), whose type is translated again each time (`sconTy`, `:38-49`) against the declaration's type budget. So a
match on 3,000 int constants is a compile error at -O1 (`type translation exceeds 50000000 steps`), and one on 5,000
strings (E1) [counted]. Strings are split by halving, but gathered with `acc @ [s]` (`:650`) and filtered per string
(`:656`). The tree is wrapped in one join per rule, nested N deep (`:683`) [read]. Translate is 10-76% of a live
match's compile, 28-76% where the match names every constructor or constant (E1) [counted].

### Simplify on a chain of joins

Each rule's join is jumped to once, so `simpJoin` (`lib/compiler/core/simplify.sml:1515`) asks `placeJump`
(`:1952-1982`) to put its body at the jump. `placeJump` walks down through every join still nested inside, rebuilding
each on the way back (`:1964`), and at the `Case` steps over the arms already placed (`inArms`, `:1973-1978`): about N
steps a join, N^2 in all. A join of one parameter (`C x => ...`) also asks `constantOutside` (`:1889-1901`, from
`knownCon` `:1732`), which walks the whole scope: 17% of `args`' profile (E1). Each known-tag test asks
`Ty.datatypeOf` and filters the constructor list (`tagLeft`, `:968-987`): on the default path the chain is folded
first, but off it (a match too big for a tree, or `--passes` without `trees`) the nested cases make it cubic
(`:1412-1442`) [read]. Simplify is 13-33% of a live match over constructors named once each (`fn`, `args`, `mixed`,
`missing`), 2-6% of the others (E1) [counted]. rhc reaches Simplify with a different chain, N nested functions behind
suspensions, and pays per function a census or a size of the whole rest of the chain (`:1357`, `:1546`, `:1589`)
(E5) [read; inferred from a profile].

### ToMid, Lower, the registers

- ToMid folds the chain into a `Case`, testing each tag against the arms so far with `List.exists`
  (`lib/compiler/core/tomid.sml:254`): N^2/2, 3% of a compile (E1) [read; counted].
- Lower asks a constructor's representation (`repOfTy`, `lib/compiler/backend/lower.sml:208-249`) for every `Con0`
  (`:454`), parameter (`:400`, `:408`), let-bound variable (`:787`) and `Con` (`:625`), and `repOfTy` rebuilds the
  datatype's constructor list (`Ty.datatypeOf`, `lib/compiler/core/ty.sml:524-531`) each time: a list literal of every
  constructor spends 46% of its compile in Lower (E1) [counted]. `Rep.fields` finds a layout by tag with `List.find`
  (`lib/compiler/backend/rep.sml:29-35`); `Results.sumWidth` asks for every candidate function's result
  (`lib/compiler/backend/results.sml:155-165`); `Ty.conArg` per `Decon` (`lib/compiler/core/ty.sml:800`). When the
  tags are sparse, Lower emits a chain of tag tests and counts the arms left at each
  (`lib/compiler/backend/lower.sml:704-736`) [read].
- Registers finds the loop heads by asking, for each block, whether any block jumps to it
  (`lib/compiler/backend/regs.sml:387-394`); a `Switch`'s successors are a list made anew each time
  (`lib/compiler/backend/low.sml:113`). A function with an N-arm switch has N blocks: 2N^2 steps and N^2 cells. A
  `SWITCH`'s table is filled with `List.find` per entry (`lib/compiler/backend/regs.sml:349-355`,
  `lib/compiler/backend/stack.sml:382-389`). Registers is 16-70% of a live match's compile, 94% at -O0 (E1) [read;
  counted].

### The unit basis: `--units`, the REPL, the language server

A unit's basis is written with each constructor's information once, keyed by its contents (`once`,
`lib/compiler/driver/unitbasis.sml:2032-2035`). The key of a constructor's information includes its whole sibling list
(`coninfo`, `:2070-2078`; `keyConinfo`, `:2080-2089`), so each of N constructors builds a key of N names, about 80 KB
at 10,000 [estimate], and the table compares keys that long. The comment at `:2028-2031` records the fix of an earlier
quadratic cost, the sibling list written whole for every constructor (7 MB for MLton's DotColor): the bytes became
linear, the key did not. The writer is generated (`tools/codecs/compiler.sml:41`, the key's instance `:364`).
`layoutOf` sorts by insertion (`lib/compiler/driver/unitbasis.sml:525-536`). Every path that keeps a unit basis pays
this: `--units`, the REPL, which compiles each input as a unit, and the language server, whose analysis keeps each
unit's basis (`lib/compiler/api/analysis-engine.sml:180-208`) [read]. At 10,000 constructors `--units` takes 497 s for
the declaration alone and allocates 65.5 GB; the language server spends 103-113 s on every check at 5,000, and an edit
of a comment costs the same (E1) [counted; timed, load 20-31].

### The lints

At `--lint=1` (the REPL's and the compiler library's level), LowShapes
(`lib/compiler/backend/lowshapes.sml:122-131,166-186,532-535`), MidLint (`lib/compiler/core/midlint.sml:551-572`) and
the check before Lower are each quadratic; at `--lint=2` (the tests') every Mid pass's check is, and LowLint's
dominance walk (`lib/compiler/backend/lowlint.sml:113`) and LambdaLint's `conArg`
(`lib/compiler/core/lambdalint.sml:55`) are [read]. On a signature, AstLint's enrichment check sorts each datatype's
constructor names by insertion and explodes both labels for every comparison (`lib/compiler/elab/astlint.sml:125-136`,
at `:665` and `:672`): 87% of a lint-2 compile of a 10,000-constructor signature, 529 s in E1 (over 600 s in E2's run
of the same compile) [counted; timed, load 30].

### How deep the compiler recurses

The exploration found seven passes that recurse once for each rule or constructor without a tail call (MatchComp's
`chain`, `lib/compiler/core/matchcomp.sml:585-587`; ToMid's join branch, `lib/compiler/core/tomid.sml:266-269`;
Simplify's joins and `placeJump`, `lib/compiler/core/simplify.sml:1517`; Lower's `joinOf`,
`lib/compiler/backend/lower.sml:789-799`; `Mid.sizeOfExp`; `Lambda.size`; UnitFile's `items`,
`lib/compiler/backend/unitfile.sml:302`) [read]. E1 found the deepest stacks in expand, shake, midcanon, registers and
elaborate (*E1*), which the list misses; the figures below are E1's, of the whole compile. The stack a compile needs
grows linearly, at most about 470 bytes a constructor: some 47 MB at 100,000, under runevm's 1 GiB default (E1)
[counted to 10,000; inferred beyond].

### rhc

rhc builds Mid itself and never meets MatchComp or ToMid; it reaches Simplify, Lower and Registers
(`src/rhc/main.sml:124-139`). Its front end has its own quadratic sites, about twenty, the largest at its default
-O1: Mid's text built by nested string concatenation (`lib/language/haskell/coretomid.sml`), a match compiled in the
Report's order into N nested two-way cases (`lib/language/haskell/match.sml:342-358`), and a per-constructor `length`
(`lib/language/haskell/coretomid.sml:382-384`) (E5) [read; counted in E5].

## What the implementations do

E4 compiled the same programs with seven other compilers and read why each grows as it does. In short [counted;
seconds timed, user+sys for the others and wall for Rune; load 20-37]:

| Compiler | A declaration of N | A `fn` naming each | N int constants | Two columns (`pair`) |
|---|---|---|---|---|
| MLton 20210117 / 20241230 | quadratic: 194 s at 100,000 | quadratic: 234 s at 50,000 | quadratic, 8.1 GB at 10,000 | worst: 204 s at 2,000 |
| SML/NJ 110.79 / 110.99.9 | linear without the top level's printing: 3.6 s at 100,000 | quadratic: 97 s at 20,000 (67 s on 110.99.9) | quadratic | quadratic |
| Poly/ML 5.7.1 / 5.9.2 | over 2: past 600 s at 20,000 | over 2: 230 s at 10,000 (5.9.2) | worst: 131 s at 2,000 | 158 s at 10,000 |
| MLKit 4.7.25 | quadratic: 251 s at 20,000 | quadratic | quadratic | quadratic |
| Moscow ML 2.10.1 | refuses more than 249 constructors | | | |
| OCaml 4.14.1 | linear: 4.0 s at 50,000; a stack overflow at 100,000 with 8 MiB | quadratic: 112 s at 20,000 | quadratic | 12.8 GB at 5,000 |
| GHC 9.4.7 -O0 | linear: 239 s and 2.5 GB at 100,000 | near linear to 10,000, then 1.5-1.6: 300 s at 50,000 | 1.4-1.7 | 1.5-1.7 |
| Rune at `fb0af07f2` | quadratic: 390 s at 50,000 | quadratic: 430 s at 25,000 | refused at 3,000 | refused at 10,000 |
| Rune with E2's fixes | linear: 0.64e9 instructions at 100,000, 7 s at load 25 | linear: 2.0e9 instructions at 100,000 | linear: 3.9e9 | linear: 2.9e9 |

- **The same sites.** MLton's declaration checks duplicates over all pairs
  (`/home/ruud/reference/mlton/mlton/ast/ast-atoms.fun:184-208`), as Rune's does
  (`lib/compiler/elab/elaborate.sml:2057`); its match compiler groups rows by searching a list
  (`/home/ruud/reference/mlton/mlton/match-compile/match-compile.fun:913-924`). OCaml's redundancy check and row
  grouping are each N^2/2 (`/home/ruud/reference/ocaml4/typing/parmatch.ml:2064-2075`,
  `/home/ruud/reference/ocaml4/lambda/matching.ml:1671-1682`), and its switch clustering a search over every pair of
  intervals (`/home/ruud/reference/ocaml4/lambda/switch.ml:743-760`). SML/NJ keeps rule sets as sorted lists
  (`/home/ruud/reference/smlnj-legacy/base/compiler/FLINT/trans/matchcomp.sml:539-566`). Every quadratic site read in
  another compiler is a list searched once per element, or (OCaml's switch clustering) a search over pairs, as in Rune
  (E4) [read].
- **Limits.** Moscow ML refuses more than 249 constructors (`mosml-ver-2.10.1/src/compiler/Elab.sml:1877-1881` in
  `~/.local/rune-hosts/src/mosml-2.10.1.tar.gz`); OCaml 4.14.1 refuses more than 246 constructors with arguments
  (`/home/ruud/reference/ocaml4/typing/typedecl.ml:383-386,1677-1680`,
  `/home/ruud/reference/ocaml4/utils/config.mlp:116`; 244 in OCaml 5), and allows any number of constant ones. Rune's
  runtime refuses tags above 65,535 (E6) [read].
- **Derived instances.** GHC derives `Eq`, `Ord` and `Enum` of an enumeration in constant size, through the tag
  (`dataToTag#`, `tag2con`; `/home/ruud/reference/ghc/compiler/GHC/Tc/Deriv/Generate.hs:257-260,455-462,620-640`);
  rhc's are N clauses (E5) [read].
- **Dispatch at run time.** Everyone uses a jump table for a dense switch and a binary search between dense chunks for
  sparse switches and integers, but MLton's amd64 back end (a chain when sparse) and Poly/ML (conditionals for sparse
  integers); Moscow ML and Poly/ML use one table over the whole tag range (E4). Rune has the table, but chains for
  integers and sparse tags (E3) [read].

**What it means.** The owner's target of 100,000 constructors compiled in seconds is ahead of every implementation for
matches, and of all but OCaml and SML/NJ (and GHC, linearly but in minutes) for declarations. It is not a research
problem: E2 reached it for the compile with changes of a few hundred lines that alter no output [inferred].

## The experiments

Six experiments, run on 2026-12-01 by three agents in worktrees of their own, against `fb0af07f2`
(`.worktrees/ba-base`, never modified). Everything they made is under `~/.cache/claude-rune-drafts/big-adts/results/`:
within an experiment, a bare file name is in its directory (`results/E1/` for E1). The machine ran at a 1-minute load
of 20 to 38 for most of the day (5 to 39 in all), so every claim rests on counts and times are indications.

All programs come from one generator, `results/gen/gen-adt.py SHAPE N [live] [--lang ocaml|haskell] [--deriving
CLASSES]`, so that every experiment measures the same programs. Its SML shapes:

| Shape | What |
|---|---|
| `decl` | a datatype of N nullary constructors, nothing else |
| `fn` | `decl` and a `fn` naming each constructor (MLton's `DotColor.toString`) |
| `args` | N constructors of `int`, a `fn` deconstructing each |
| `mixed` | half nullary, half of `int`, a `fn` naming each |
| `ofint`, `ofstring` | the inverse: a `fn` on N int or string constants (char constants: E3's driver `ofchar`) |
| `eq`, `eqargs` | polymorphic `=` on the datatype, nullary or of `int` |
| `sig`, `sigopen` | the datatype in a signature, a structure ascribed to it and a functor over it |
| `pair` | a two-column match with a catch-all (equality by tags, written out) |
| `list` | a list literal of every constructor |
| `missing` | `fn` without its last arm (a warning naming the missing constructor) |
| `sparse` | a `fn` naming every fifth constructor and a wildcard |

`live` makes the matched value come from `CommandLine.arguments` and applies the function twice: without it, -O1
folds the one call on a constant, and Lower and Registers never see the match (E1). Every measurement of the back end
uses it. E3's drivers (`drive-KIND N`) call a shape's function K times on values picked by a fixed generator.

| # | Question | Agent | Decides |
|---|---|---|---|
| E1 | Where the time goes, per stage and path, and how it grows | C | the milestones' scope; D1, D7, D8, D9 |
| E2 | What the fixes cost and gain | P | D2, D3, D6, D7, D9; the milestones' sizes |
| E3 | Whether dispatch at run time matters | C | D4, D5 |
| E4 | What the other compilers do | R | *What the implementations do*; D1 |
| E5 | rhc, before and after the shared fixes | R | *Appendix: rhc's front end*; M11 |
| E6 | Tags past 65,535 | P | D10 |

### E1. Where the time goes: a census of the stages and paths

**Question.** Where does compiling a datatype of N constructors, and a match of N arms over it, spend its time, per
stage and per path (whole program at -O0, -O1, -O2; `--units`; the lints; the REPL; the language server), and how does
each stage grow from N to 4N? Which stages are not linear, and does each match a site the exploration found
(*Appendix: every site*), or is there a site nobody has found? How deep does the compiler recurse, and does the
default stack hold at 100,000 constructors? How big are the datatypes and matches real code has? **Settles:** the
milestones' scope and order; D1's thresholds; D7 (lints, LSP), D8 (deep recursion), D9 (costs in the number of
datatypes of a group and in a signature's size).

**How.** Agent C, tree `.worktrees/ba-c`, reference `ba-base` (`fb0af07f2`). Programs from `results/gen/gen-adt.py
SHAPE N` (13 shapes), and its `live` form, which agent C added: the value the shape's function is applied to comes
from `CommandLine.arguments` and the function is applied twice. Without it -O1 folds the one call on a constant in
Simplify, and Lower and Registers see 3 nodes (`fn` at 1,000: the second `shake` leaves 3 nodes,
`raw-meas/fn/P1-1000.txt`) [counted]: the back end's costs would be invisible. N = 1k, 2k, 5k, 10k, 12.5k, 20k, 25k,
50k, 100k on P1 and P4, to 20k on the others; a shape stops on a path after its first run over 300 s or its first
failure. Every compile under `job.sh`, `timeout 600`, `--heap-limit 6000000000`, `RUNE_CACHE=` (`scripts/run1.sh`,
`chain.sh`). Per-stage instructions come from an instrument, `stage-instructions.patch` (8 lines of
`lib/compiler/util/pass.sml`: `--pass-stats` prints each stage's instructions beside its time), built by `bin/rune
--build rune.build --whole --no-cache`: it counts 10,875,512,154 instructions for `fn` at 10,000 where ba-base's
`bin/rune.rbc` counts 10,875,511,030 (`raw-meas/fn/P1-10000.txt`, `raw/fn/P1-10000.txt`), the same compiler plus its
prints [counted]. Paths: P1 default (-O1, registers), P2 -O0 (on `fn`, `decl`, `args`, `ofint`, `sparse`), P3 -O2 (on
the `live` forms of `fn`, `args`, `eq`, `eqargs`, `mixed`, `ofint`, and `decl`), P4 `--units` (no store, so the basis
units the program needs are compiled too), P5 `--lint=1`, P6 `--lint=2`, P7 the REPL loading the file, P8 the language
server's analysis of it through the LSP oracle (`tools/lsp/oracle.sml`: a cold check, then a comment appended and its
check, then the restore; each check's instructions). For P7, `runevm --count` is ignored with `--restore` (below), so
the REPL ran from an image made with `--count` (`scripts/run-repl.sh`). Attribution within a stage: flat profiles by
`perf record` of `runevm --jit-perf-map`, which names the JIT's code by SML function (`perf/`; shares, not counts), and
reading. Deep recursion: the smallest `--stack-size` a compile passes with, bisected (`scripts/bisect-stack.sh`).
Real sizes: a token-level count of constructors and arms (`sizes/scan-sizes.py`) [estimate]. Files: `README.md`; raw
output `raw-meas/`, `raw-repl/`, `raw-lsp/`, `raw-budget/`, `raw/` (by `bin/rune.rbc` itself); every point
`points.tsv`; every 4N ratio `growth.tsv`; `summary.txt`. The campaign's job slots were short (agent P's gates held
most of them), so P2, P3, P5 and P6 went to 20,000 only and several plain P1 shapes were stopped (`README.md`). The
machine ran at a 1-minute load of 20 to 38 for most of the day: times are indications, and the same compile of `fn` at
10,000 took 23.6 s at load 26 (`raw/fn/P1-10000.txt`) and, in a run whose output was not kept, 10.4 s at load 5.2
[timed].

**Result: the sanity check holds.** `fn` at 10,000 compiles in 10.88e9 instructions (`raw/fn/P1-10000.txt`: 23.6 s at
load 26; elaborate 4.6 s, translate 7.6 s, simplify 7.4 s), and 43.3e9 instructions at 20,000 (187.5 s at load 25,
`raw/fn/P1-20000.txt`); `decl` alone at 10,000 is 2.24e9 instructions, 99.6% of it in elaborate
(`raw/decl/P1-10000.txt`) [counted; timed, load 25-26]. Lifting-limits' M2 recorded about 10 s, and 39 s at 20,000
(`docs/plans/lifting-limits.md:2993`): the same compile.

**Result: every stage that sees the datatype or the match is quadratic, and nothing else is** (P1; each stage's
share of the instructions at 4N, its exponent from N to 4N in brackets, `growth.tsv`; stages under 1% left out)
[counted]:

| Shape (P1) | N to 4N | Total at 4N | elaborate | translate | mid | simplify | lower | registers |
|---|---|---:|---|---|---|---|---|---|
| `decl` | 12.5k-50k | 55.5e9 | 100% (1.99) | | | | | |
| `fn` | 5k-20k | 43.3e9 | 21% (1.98) | 57% (2.00) | 4% (1.99) | 19% (2.00) | | |
| `fn` live | 5k-20k | 61.0e9 | 15% (1.98) | 40% (2.00) | 3% (1.99) | 13% (2.00) | | 29% (2.00) |
| `args` live | 5k-10k (2N) | 21.9e9 | 8% (1.93) | 29% (1.99) | 4% (1.98) | 33% (2.00) | 6% (1.97) | 20% (1.99) |
| `mixed` live | 5k-20k | 70.4e9 | 12% (1.97) | 35% (2.00) | 3% (1.82) | 22% (2.00) | 2% (1.42) | 25% (2.00) |
| `sparse` live | 12.5k-50k | 82.9e9 | 67% (1.99) | 10% (2.00) | | 2% (1.99) | 1% (1.97) | 19% (2.00) |
| `list` live | 5k-20k | 16.8e9 | 53% (1.99) | | | | 46% (1.98) | |
| `eq` live | 12.5k-50k | 55.5e9 | 100% (1.99) | | | | | |
| `eqargs` live | 12.5k-50k | 44.4e9 | 100% (1.99) | | | | | |
| `sig` live | 5k-20k | 19.0e9 | 100% (1.97) | | | | | |
| `missing` live | 5k-20k | 61.0e9 | 15% (1.98) | 40% (2.00) | 3% (1.99) | 13% (2.00) | | 29% (2.00) |
| `pair` live | 1k-2k (2N) | 2.53e9 | 11% (1.94) | 11% (1.97) | | 6% (1.96) | | 70% (2.00) |
| `ofint` live | 1k-2k (2N) | 5.00e9 | 2% (1.82) | 76% (2.00) | | 3% (1.97) | 2% (1.89) | 16% (1.99) |
| `ofstring` live | 1k-2k (2N) | 7.10e9 | 1% (1.82) | 28% (2.04) | | 3% (1.94) | 1% (1.81) | 65% (1.97) |

Every exponent is 1.8 to 2.04 but `mixed` live's lower (1.42, 2% of the compile); the other stages (lex, parse,
midcanon, expand, shake, lift, workers, refs, uncurry, emit) stay under 1% at every N. No shape reached 100,000 on P1,
and none ran from 25,000 to 100,000, so no exponent is taken there: the largest that compiled were `decl`, `sparse`
live, `eq` live and `eqargs` live at 50,000 (390, 302, 343 and 492 s; `decl` 55.5e9 instructions,
`raw-meas/decl/P1-50000.txt`) and `fn` live at 25,000 (430 s; 95.2e9 instructions) [counted; timed, load 20-31]. At
100,000 the declaration alone would take about 2.2e11 instructions, some 25 minutes at these loads [inferred: x4 for
x2]. -O2 changes nothing: `fn` live at 20,000 counts 61,018,593,228 instructions at -O2 against 61,018,593,141 at -O1
(`raw-meas/fn-live/P3-20000.txt`) [counted]. So do `decl`, `eq`, `mixed`, `args` and `ofint` (within 180 instructions
of -O1 wherever both finished), but one shape: `eqargs` at -O2 makes an equality function for the datatype, itself an
N-arm switch, and Lower and Registers are quadratic on it: 34.6e9 instructions at 20,000 against 7.2e9 at -O1
(`raw-meas/eqargs-live/P3-20000.txt`: lower 9.7e9, registers 17.6e9), from 2.21e9 at 5,000 [counted]. E2's fixes make
it linear (exponent 1.02 to 100,000).

**Result: three shapes stop on a budget, not a timeout** (`raw-meas/*/P1-*.txt`, `raw-budget/`) [counted]:
- `ofint` (a match on N int constants) fails with `type translation exceeds 50000000 steps` from 3,000 constants
  (2,500 compiles); `ofstring` (N string constants) from 5,000 (4,500 compiles). The constant split asks `literal` of
  both constants for every row at every level (`lib/compiler/core/matchcomp.sml:616-625`, `:627-639`; for strings
  `stringOf` per row per string, `:645-658`), and `literal` builds the constant's expression (`:401`, `sconExp`
  `:76`), whose `sconTy` translates the elaborated type (`:38-49`, `Ty.fromTypes`): each translation spends
  `Types.step` (`lib/compiler/elab/types.sml:57-63`) against the per-declaration budget that
  `lib/compiler/core/translate.sml:442,946` opens. The profile of `ofint` at 5,000 is `Types.prune`, `MatchComp.same`,
  `via`, `sconExp`, `sconTy`, `IntInf.toString` and libc's `printf` (`perf/P1-ofint-live-5000.txt`). The O(N^2) of the
  split was found (*Where we are*); that it is a compile error from 3,000 int constants was not. MLton's
  `/home/ruud/reference/mlton/regression/cobol.sml:839` (ML-Yacc's actions, 948 arms on `(int, _)`) is a third of the
  way there. -O0 (no decision trees) compiles `ofint` at 10,000 (`raw-meas/ofint/P2-10000.txt`); the REPL refuses it
  from 5,000 as -O1 does, though it exits 0 (`raw-repl/ofint/P7-5000.txt`, defect 7).
- `pair` (`fn (C0, C0) => true | ... | _ => false`) fails with `match analysis exceeds 100000000 steps` at 10,000
  (8,500 compiles, `raw-budget/pair/P1-8500.txt`). A new site: the redundancy check
  (`lib/compiler/elab/exhaust.sml:342-348`) asks `usefulIn` of each rule against an index of the rules before it
  (`:247-254`), and the index is by the first column's head (`:182-197`); a tuple pattern is one head, `HRec`, for
  every row, so `specializeIn` (`:206-219`) merges back every earlier row for each rule: about N^2 steps (N^2/2 rows
  merged, each a step and another in the next column). The index of lifting-limits' M2 made a column of constructors
  linear; a tuple of them is still quadratic [read; counted: the failure].

**Result: the stages' costs are the sites the exploration listed** (profiles `perf/P1-*.txt`; the mapping [read],
the shares from the profiles):
- elaborate (`decl`, `eq`, `sig`; 99.7-100% of the total): `DDatatype`'s loops,
  `lib/compiler/elab/elaborate.sml:2047-2075`, and `Types.tagNames`' insertion sort,
  `lib/compiler/elab/types.sml:191-199`. The profile of `decl` at 10,000: `Types.ins` 26% (the sort's `ins`,
  `lib/compiler/elab/types.sml:193-194`), two `List.exists` 24% and 17% (siblings
  `lib/compiler/elab/elaborate.sml:2051`, duplicates `:2057`), `Elaborate.go` 12% (`tagOf`, `:2048-2050`),
  `Elaborate.ins` 2% (`sortedArgs`, `:2072-2075`). `sig` spends 2.1 times `decl`'s at 20,000 (19.0e9 against 8.98e9):
  the specification, the structure's declaration and the functor's parameter each elaborate the datatype [counted;
  inferred].
- translate (`fn`, `args`, `mixed`): MatchComp's column split, `lib/compiler/core/matchcomp.sml:560-590`:
  `MatchComp.conOf` 9-31% of the whole compile's profile and `rowFor` 2-6% (`List.mapPartial rowFor rows` per
  constructor, `:576`), `@` and `List.exists` (the tags, `:563-565`); for constants, `oneConstant` and `literal`,
  above.
- simplify: `Simplify.go` and `inArms` (`placeJump` on the chain of rule joins,
  `lib/compiler/core/simplify.sml:1952-1982`); `Simplify.constantOutside` 17% of `args`' profile (`:1889-1901`,
  through `knownCon` `:1732`: a one-parameter join).
- mid (2.6-3.7%): ToMid's If folding, `lib/compiler/core/tomid.sml:254` (`List.exists` per arm).
- lower (`list`, 46%): `Ty.datatypeOf` rebuilds the constructor list (`lib/compiler/core/ty.sml:531`, the profile's
  `map` 31%) for every `Con0` (`lib/compiler/backend/lower.sml:454`, through `repOfTy` `:232`).
- registers (16-70% when the match is live; 94% at -O0): the loop heads, `lib/compiler/backend/regs.sml:387-394`:
  `Low.succs`, `Vector.go`, `Regs.blockIndex`, `List.exists` and `@` are 49-52% of the profiles of `pair` and
  `ofstring` and 87% of -O0's `fn` (`perf/P2-fn-5000.txt`). -O0 compiles everything through it: `fn` at 20,000 takes
  150e9 instructions at -O0, 93.9% in registers, against 43.3e9 at -O1 (`raw-meas/fn/P2-20000.txt`) [counted].
No P1 stage's growth went unexplained by the listed sites, apart from the two budget failures above.

**Result: the lints add quadratic checks, and lint 2 one worse than quadratic on signatures** (P5, P6) [counted]:
- At `--lint=1`, LowShapes, MidLint and the check before Lower are each O(N^2): for `args` live at 10,000, `check
  shapes` 6.98e9 instructions (10,002 shaped), `check mid` 1.58e9, `check prelower` 1.56e9
  (`raw-meas/args-live/P5-10000.txt`); the compile goes from 21.9e9 (P1) to 32.5e9. `fn` live: 15.3e9 to 18.7e9.
- At `--lint=2` every Mid pass's check is O(N^2) (each about 1.16e9 for `fn` live at 10,000;
  `lib/compiler/core/midlint.sml:551-572`): `fn` live takes 28.0e9, `args` live 45.2e9 at 10,000.
- A new site: on a signature, `check astlint` (level 2) is worse than quadratic. `sig` live at `--lint=2` spends
  0.76e9 instructions in it at 2,000, 6.90e9 at 5,000 and 33.4e9 at 10,000 (exponent 2.28 from 5,000 to 10,000), 87%
  of a 38.4e9 compile that took 529 s, where `--lint=1` takes 4.96e9 (`raw-meas/sig-live/P6-*.txt`, `P5-10000.txt`).
  The profile is `AstLint.ins` 16%, the runtime's `p_string_explode` 18%, and allocation 47%
  (`perf/P6-sig-live-2000.txt`): the enrichment check sorts each datatype's constructor names by insertion
  (`sortLabels`, `lib/compiler/elab/astlint.sml:132-136`, at `:665` and `:672`), and every comparison (`labelAfter`,
  `:126-131`) asks `numeric` of both labels, which explodes each into a list (`:125`) [read]. The exploration listed
  `sortLabels`; that it is 87% of a lint-2 compile of a signature, and grows faster than N^2, it did not. Why faster
  than N^2 is not established.

**Result: the paths that keep a unit basis are the worst** (P4, P7, P8; `summary.txt`) [counted; timed, load 20-31]:

| Path | Shape | Largest N compiled | Instructions | Wall | Peak RSS | Stopped at |
|---|---|---:|---:|---:|---:|---|
| P1 | `fn` | 25,000 | 67.6e9 | 244 s | 152 MB | 50,000 (timeout) |
| P4 `--units` | `fn` | 10,000 | 27.5e9 | 519 s | 1,666 MB | 10,000 (519 s) |
| P4 | `decl` | 10,000 | 14.4e9 | 497 s | 1,620 MB | 10,000 (497 s) |
| P4 | `args` live | 5,000 | 8.76e9 | 136 s | 485 MB | 10,000 (timeout) |
| P7 REPL | `fn` | 10,000 | 36.7e9 | 495 s | 1,692 MB | 10,000 (495 s) |
| P7 | `decl` | 10,000 | 15.4e9 | 580 s | 1,636 MB | 10,000 (580 s) |
| P7 | `args` | 5,000 | 19.5e9 | 229 s | 513 MB | 10,000 (timeout) |
| P8 LSP, each check | `decl` | 5,000 | 4.05e9 cold, 4.02e9 after an edit | 112 s, 103 s | 480 MB | 5,000 (three checks, 329 s) |
| P8, each check | `fn` | 5,000 | 4.11e9 cold, 4.07e9 after an edit | 106 s, 103 s | 535 MB | 5,000 (325 s) |
| P8, each check | `sig` | 5,000 | 8.31e9 cold, 8.25e9 after an edit | 200 s, 197 s | 556 MB | 5,000 (607 s) |
| P4 | `sig` live | 5,000 | 7.43e9 | 179 s | 448 MB | 10,000 (timeout) |

- P4: `unit-export` is 84% of `decl`'s instructions at 10,000 (12.1e9 and 386 of its 497 s) and 44% of `fn`'s, and
  more of the time, since the work is in primitives that count one instruction each (string concatenation,
  `Int.toString`, comparisons of long keys): `fn` at 2,000 spends 20.6 of its 24.3 s in `unit-export` for 0.48e9 of
  1.13e9 instructions. Bytes allocated grow as N^2 too: 65.5 GB for `decl` at 10,000, x4.01 from 5,000. The profile is
  libc's `printf`, `p_string_concat_list`, `p_string_concat`, `memmove`, `allocate` (`perf/P4-fn-2000.txt`,
  `P4-decl-2000.txt`): `coninfo`'s key of the whole sibling list, made for every constructor
  (`lib/compiler/driver/unitbasis.sml:2070-2078`), and `keyConinfo` (`:2080-2089`), through `once` (`:2032-2035`) at
  `:2110,2116`.
- P7, the REPL, has the same profile (`perf/P7-decl-2000.txt`): it compiles each input as a unit, through the same
  export.
- P8, the language server: every check, the edit of a comment too, costs as much as the cold one (16.4 GB allocated
  per check at 5,000, `raw-lsp/decl/P8-5000.jsonl`): nothing of the datatype's analysis is kept across an edit of the
  file that declares it. The profile is the unit export's again (`perf/P8-decl-2000.txt`): the analysis keeps each
  unit's basis as the compiler's units do (`UnitBasis.result`, `lib/compiler/api/analysis-engine.sml:180-208`), so
  every check of the file pays `coninfo`'s keys [inferred from the profile and the code]. `fn`, `args` and `ofint` cost
  what `decl` does (1.21e10 to 1.24e10 for three checks at 5,000): the analysis does not translate the match. `sig`
  costs twice that (8.31e9 a check at 5,000, 200 s, 33.5 GB allocated, `raw-lsp/sig/P8-5000.jsonl`): the specification
  and the structure each hold the datatype [inferred].

**Result: deep recursion is linear and small** (`stack/`) [counted]:

| Compile | N | Stack it needs | A constructor | Fails just below, in |
|---|---:|---:|---:|---|
| `fn` live | 2,000 / 5,000 / 10,000 | 0.50 / 1.23 / 2.42 MB | 242-250 B | expand |
| `args` live, `mixed` live | 5,000 | 1.28 MB | 256 B | shake |
| `list` live | 5,000 | 1.64 MB | 328 B | shake |
| `pair` live | 5,000 | 2.20 MB | 439 B | registers |
| `fn` at -O0 | 5,000 | 2.20 MB | 439 B | registers |
| `ofint` live | 2,000 | 0.93 MB | 467 B | expand |
| `decl` | 10,000 | 1.23 MB | 123 B | elaborate |
| `sig` live, `sparse` live | 5,000 | 0.66 MB | 133 B | midcanon |

The stack grows linearly in N (`fn` live x4.9 for x5), at most some 470 bytes a constructor: about 47 MB at 100,000
and 470 MB at 1,000,000, inside runevm's default of 1 GiB (`runtime/runtime.c:69`) [inferred: linear from 2,000 to
10,000]. The deepest passes are the first Mid passes over the chain of N nested rule joins that MatchComp makes
(`lib/compiler/core/matchcomp.sml:683`), and Registers.

**Result: real code is far from these sizes** (`sizes/top.txt`) [estimate]. The bootstrap's largest datatype is the
token type, 73 constructors (`lib/compiler/frontend/token.sml:4`), and its largest match that token's `toString`, 73
arms (`:37`); the Basis Library's are 12. In the repository the largest are the tests that lifting-limits added
(`tests/lang/ty.exhaustive_constructors-1000.sml`: 1,000 constructors, a 1,001-arm `fn`) and a 206-constructor
opcode type (`examples/benchmarks/shared/cacheprof-architecture.sml:26`). Elsewhere: MLton's DotColor, 468
constructors (`/home/ruud/reference/mlton/lib/mlton/basic/dot-color.sml:10`), MLKit's `PrimName.prim`, 285
(`/home/ruud/reference/mlkit/src/Compiler/Backend/PrimName.sml:3`); the largest matches are generated parsers'
actions: 948 arms on integers (`/home/ruud/reference/mlton/regression/cobol.sml:839`), 608 in MLKit's copy, 248 in
SML/NJ's C grammar. In `/home/ruud/rune-corpus-sml97`, 112 constructors and 165 arms (Poly/ML's sources). So the
bootstrap has no big datatype or match for the fixes to speed up (E3's builds of `rune.build` agree; E2's gain on the
bootstrap's compile comes from large functions, not big datatypes); the target is generated code.

**What broke** (the numbers are those of *Appendix: defects*) [counted].
- Defect 2. A match on 3,000 int constants, or 5,000 string constants, is a compile error at -O1 (`type translation
  exceeds 50000000 steps`), though SML sets no limit (`raw-budget/ofint/P1-3000.txt`,
  `raw-meas/ofstring-live/P1-5000.txt`).
- Defect 3. A two-column match of 10,000 rules over a datatype is a compile error (`match analysis exceeds 100000000
  steps`, `raw-meas/pair-live/P1-10000.txt`): the redundancy check's index does not reach inside a tuple.
- Defect 6. `runevm --count` is silently ignored with `--restore`: `runtime/image.c:647` sets `vm->count` from the
  image, and the restore path (`runtime/main.c:256-307`) sets `checked`, `jit` and `gc_verify` from the command line
  again but not `count` (which only `runtime/main.c:332`, on the path without `--restore`, applies). Reproducer:
  `bin/runevm --count --restore bin/rune-repl.img -- -q -e 'val () = ()'` prints no count.
- Defect 4. The language server analyses the whole datatype again after any edit of its file, a comment too
  (`raw-lsp/decl/P8-5000.jsonl`).
- Defect 5. `--lint=2` on a signature with a datatype of 10,000 constructors takes 529 s, 87% of it in AstLint's
  `sortLabels` (`raw-meas/sig-live/P6-10000.txt`) [timed, load 30].
- Defect 7. Given a file that fails to compile, the REPL prints `uncaught exception Fail: use: ... has errors` and
  exits with status 0 (`raw-repl/ofint/P7-5000.txt`) [counted: the exit status in the raw file]; the chain took the
  REPL's `ofint` at 5,000 to 25,000 for compiles. Reproducer: `gen-adt.py ofint 5000` (the run's plain form), loaded
  with `scripts/run-repl.sh`.

**What it means.** For the milestones: the declaration's elaboration is the floor under every shape (`decl` alone is a
quadratic 55.5e9 instructions at 50,000), so M3 (the elaboration) is needed by every shape; then MatchComp's split
(10-76% of a live match's compile, and the constants' budget failure), Registers' loop heads (16-70%, 94% at -O0),
Simplify's chain (13-33% over constructors named once each), Lower's per-use datatype scans (46% of a long list
literal) and ToMid (3%); and on the unit-basis paths, which the REPL and the language server are, the sibling keys,
which alone take 6.4 of the 8.3 minutes of `decl` at 10,000 [counted; timed, load 20-31]. The redundancy check on
tuples and AstLint's enrichment sort are two sites the exploration did not list. For D1: every stage over 1% is
quadratic, and grows by 7.1 to 16.0 from N to 4N where E1 measured 4N (15.0 to 16.0 but `mixed` live's lower, 7.1, and
mid, 12.5), with exponents of 1.42 to 2.04 over the table; E2's fixes bring every stage to 3.2-4.6 (exponents
0.84-1.10), and an N log N stage gives 4.73 from 2,000 to 8,000 [counted; inferred]. So a guard on the ratio of counts
at N and 4N, under 6, tells them apart, already at 2,000 and 8,000. On P4, P7 and P8 the instructions undercount the
cost (20.6 s for 0.48e9 instructions): the guard needs the bytes allocated too (`runevm --count` gives both; 65.5 GB
at 10,000) [counted; timed]. For D7: the language server is unusable at 5,000 constructors (103-113 s a check, after
every edit), and lint 2, which the tests run, nearly doubles a compile (x1.8 to x2.1) and is worse than quadratic on
signatures: the evidence favours making both linear with the rest. For D8: the evidence favours keeping the recursion
and the default stack, with the guard compiling 100,000 under `--stack-size 67108864` (64 MiB), so that a pass whose
depth or frame grows is caught. For D9: a signature's specification costs as much again as the declaration (`sig` 2.1
times `decl`); the cost in the number of datatypes was not measured. The strongest argument against putting the
census's weight on 100,000: real code tops out under 1,000 (a match on 1,000 int constants compiles in 1.09e9
instructions today, `raw-meas/ofint/P1-1000.txt`) [counted], so the fixes serve generated code alone.

**What would have flipped it.** A stage with an exponent above 1.15 that no listed site explains: two did (the tuple
redundancy check; AstLint's sort on signatures), so the exploration's list is not complete. The stack needing more than
linear room: it did not. Real code near 10,000: it is not.

**Not established.** Any exponent between 25,000 and 100,000 (nothing on ba-base compiles 100,000 within 600 s; the 4N
pairs are 5,000-20,000 or 12,500-50,000). The REPL on `sig` past 5,000 (7.94e9 instructions there, less the empty
session, `raw-repl/sig/P7-5000.txt`; 10,000 passed 600 s). Why AstLint grows faster than N^2. The stacks of the
compilers the hosts build (MLton, SML/NJ, Poly/ML). The cost in datatypes per group (D9).

### E2. The fixes: what they cost and gain

**Question.** For every quadratic site the exploration listed, and for those found while measuring: what does a linear
fix gain, how large is it, what does it cost the bootstrap's compile, and does every output stay byte for byte the
same? Which shape of match compilation (D2), of datatype facts (D3) and of the unit basis's sharing key (D6) does that
favour, and must the lints and the language server be fixed too (D7)?

**How.** Agent P in two trees with disjoint files: the front end (F) in `.worktrees/ba-pf` by a fork of P, the middle
and back end (M) in `.worktrees/ba-pm`. Every site is an edit script applied to a copy of ba-base's sources, one patch
and one compiler per site (`F-SITE.patch`, `M-SITE.patch`; `bin/pf-SITE`, `bin/pm-SITE`), built by `bin/rune --build
rune.build --whole --no-cache` as the reference `base-snap` is; measuring builds carry agent C's `pass.sml` (each
stage's instructions). Both halves together: `FM-all.patch` (tree `pfm-all`). Programs from `gen-adt.py` (C's `live`
variant keeps the match alive into the back end), rhc's from its `--lang haskell`. Counts by `runevm --count`
(`runs/COMPILER/SHAPE-N-PATH.txt`); gates: tests/lang, tests/errors, tests/basis and misc (949 compiles: stderr, exit
status, bytecode md5), 86 programs in units (every unit file), the bootstrap's compile (`tests/runner/budgets.sml`'s,
*Measuring*; count and md5) at lint 0 and 2, compared by `cmp` with `base-snap` and `base-scratch` (ba-base built by
agent P in `ba-pm`; it embeds other paths to the Basis and counts 158 instructions more on `decl` at 2,000). The two
halves are below as (F) and (M); README-F.md and README-M.md give every file and command.

**Result.** With both halves every stage of the compiler is linear on every shape and path measured, to 100,000
constructors (the whole compile's exponent at most 1.07 between 25,000 and 100,000; of a stage, the elaborate stage's
maps and merge sort, 1.06-1.08, and stringSwitch's halving on ofstring, 1.10) [counted, `fm-growth.tsv`]; every output
of the gates is byte-identical; the bootstrap's compile is 7.4% cheaper (2,482,072,911 instructions against
2,680,359,705), most of it Regs' loop heads (-5.3%) and Lower's per-use scans of a datatype (-1.7%), which cost the
compiler's own big functions too. But at 100,000 the code of every shape that names a tag above 65,535 does not run:
both VMs refuse it when they load it, "bad operand for CON0" (46 of the 54 programs at 100,000; decl on every path and
missing at -O1 and -O2, which name only C0 and C1, run; `runs/pfm-all-meas/*-100000-*.txt`, the `runs:` line; all 54
run at 50,000 and print what they should), since an object's header holds its tag in 16 bits (runtime/value.h:115,
`uint16_t contag`; the check, runtime/register/isa_regs.c:24 and runtime/stack/isa_stack.c:169). The compiler says
nothing [read]. So the target of 100,000 constructors needs a decision on tags past 65,535 (D10), not only fixes of the
compiler's passes.

| shape | path | FM-all at 25,000 | at 100,000 | exponent | the stage of largest exponent, exponent |
|---|---|---|---|---|---|
| args-live | P1 | 874,202,755 | 3,583,410,149 | 1.02 | elaborate 1.06 |
| args-live | P2 | 824,940,455 | 3,365,758,024 | 1.01 | elaborate 1.06 |
| args-live | P3 | 874,202,807 | 3,583,410,280 | 1.02 | elaborate 1.06 |
| args-live | P4 | 1,365,714,219 | 5,654,043,927 | 1.02 | elaborate 1.07 |
| args-live | P5 | 1,316,325,969 | 5,420,442,929 | 1.02 | elaborate 1.06 |
| args-live | P6 | 1,896,599,523 | 7,780,840,201 | 1.02 | check shapes 1.05 |
| decl | P1 | 147,331,345 | 640,233,858 | 1.06 | elaborate 1.08 |
| decl | P2 | 148,149,517 | 642,027,021 | 1.06 | elaborate 1.08 |
| decl | P3 | 147,331,392 | 640,233,927 | 1.06 | elaborate 1.08 |
| decl | P4 | 364,926,705 | 1,567,104,296 | 1.05 | elaborate 1.08 |
| decl | P5 | 148,478,139 | 642,355,621 | 1.06 | elaborate 1.08 |
| decl | P6 | 194,145,379 | 846,686,708 | 1.06 | check astlint 1.08 |
| eq-live | P1 | 158,166,217 | 679,419,899 | 1.05 | elaborate 1.07 |
| eq-live | P2 | 157,889,818 | 675,243,491 | 1.05 | elaborate 1.07 |
| eq-live | P3 | 158,166,238 | 679,419,880 | 1.05 | elaborate 1.07 |
| eqargs-live | P1 | 219,074,497 | 931,986,959 | 1.04 | elaborate 1.07 |
| eqargs-live | P2 | 218,695,546 | 927,408,052 | 1.04 | elaborate 1.07 |
| eqargs-live | P3 | 415,926,436 | 1,720,760,914 | 1.02 | elaborate 1.07 |
| fn-live | P1 | 479,602,592 | 2,016,107,880 | 1.04 | mid 1.07 |
| fn-live | P2 | 464,606,316 | 1,944,715,109 | 1.03 | elaborate 1.07 |
| fn-live | P3 | 479,602,679 | 2,016,107,985 | 1.04 | mid 1.07 |
| fn-live | P4 | 804,181,170 | 3,394,739,785 | 1.04 | elaborate 1.07 |
| fn-live | P5 | 668,458,377 | 2,826,073,468 | 1.04 | mid 1.07 |
| fn-live | P6 | 879,948,053 | 3,730,366,027 | 1.04 | mid 1.07 |
| list-live | P1 | 359,130,326 | 1,462,552,086 | 1.01 | elaborate 1.06 |
| list-live | P2 | 327,581,241 | 1,324,795,623 | 1.01 | elaborate 1.06 |
| list-live | P3 | 359,130,325 | 1,462,552,076 | 1.01 | elaborate 1.06 |
| missing-live | P1 | 490,668,320 | 2,072,045,536 | 1.04 | elaborate 1.07 |
| missing-live | P2 | 475,663,921 | 2,000,644,721 | 1.04 | elaborate 1.07 |
| missing-live | P3 | 490,668,279 | 2,072,045,601 | 1.04 | elaborate 1.07 |
| mixed-live | P1 | 665,106,451 | 2,734,844,796 | 1.02 | elaborate 1.06 |
| mixed-live | P2 | 634,376,604 | 2,590,295,080 | 1.01 | elaborate 1.06 |
| mixed-live | P3 | 665,106,503 | 2,734,844,883 | 1.02 | elaborate 1.06 |
| ofint-live | P1 | 933,337,099 | 3,882,737,341 | 1.03 | elaborate 1.06 |
| ofint-live | P2 | 807,719,303 | 3,344,174,377 | 1.02 | elaborate 1.06 |
| ofint-live | P3 | 933,337,129 | 3,882,737,397 | 1.03 | elaborate 1.06 |
| ofint-live | P4 | 1,302,629,330 | 5,456,816,281 | 1.03 | elaborate 1.07 |
| ofint-live | P5 | 1,493,390,216 | 6,266,502,313 | 1.03 | check lower 1.06 |
| ofint-live | P6 | 2,027,049,151 | 8,495,030,513 | 1.03 | check lower 1.06 |
| ofstring-live | P1 | 1,268,272,103 | 5,575,945,820 | 1.07 | translate 1.10 |
| ofstring-live | P2 | 837,998,079 | 3,473,086,897 | 1.03 | elaborate 1.06 |
| ofstring-live | P3 | 1,268,272,124 | 5,575,945,810 | 1.07 | translate 1.10 |
| pair-live | P1 | 700,854,030 | 2,889,783,966 | 1.02 | elaborate 1.06 |
| pair-live | P2 | 697,651,853 | 2,865,726,158 | 1.02 | elaborate 1.06 |
| pair-live | P3 | 700,854,117 | 2,889,784,031 | 1.02 | elaborate 1.06 |
| sig-live | P1 | 425,679,738 | 1,814,543,992 | 1.05 | elaborate 1.07 |
| sig-live | P2 | 430,749,208 | 1,823,513,511 | 1.04 | elaborate 1.07 |
| sig-live | P3 | 425,679,821 | 1,814,544,075 | 1.05 | elaborate 1.07 |
| sig-live | P4 | 869,168,307 | 3,644,752,051 | 1.03 | elaborate 1.07 |
| sig-live | P5 | 440,113,187 | 1,859,352,344 | 1.04 | elaborate 1.07 |
| sig-live | P6 | 896,234,197 | 3,829,825,777 | 1.05 | elaborate 1.06 |
| sparse-live | P1 | 226,016,735 | 932,158,374 | 1.02 | elaborate 1.07 |
| sparse-live | P2 | 223,119,507 | 907,176,056 | 1.01 | elaborate 1.07 |
| sparse-live | P3 | 226,016,875 | 932,158,439 | 1.02 | elaborate 1.07 |

#### E2 (F). The front end's fixes: what they cost and gain

**Question.** For each front-end site the exploration found (elaborating a `datatype` declaration and specification,
the unit basis's sharing key, the lints, the language server): what does a linear fix gain, how large is it, what does
it cost the bootstrap's compile, and does every output stay byte for byte the same?

**How.** Agent P's F half (a fork of P), tree `.worktrees/ba-pf`, which holds every fix (`F-all.patch` = `git -C
ba-pf diff`). Each site is an edit script (`scripts/edits/SITE.py`) applied to a copy of ba-base's sources
(`scripts/mk-site.sh`): its patch `F-SITE.patch`, its compiler `bin/pf-SITE.rbc`, built by `bin/rune --build rune.build
--whole --no-cache` in the copy (`scripts/build-snap.sh`). The reference `base-snap` is ba-base built the same way.
Stacked variants measure a site where another quadratic would swamp it: `F-s1` = tagNames + DDatatype, `F-s2` = F-s1 +
specDatatypes, `F-s3` = F-s2 + descriptors, `F-s1u` = F-s1 + the unit key, `F-s1ul` = F-s1u + layoutOf, `F-s1a` = F-s1
+ astlint. One helper serves most sites: `Types.sortBy`, a stable merge sort (15 lines, in every patch that sorts).
Programs: `gen-adt.py` shapes, among them `sigopen`, added by this fork (a functor parameter's datatype with 200 open
constructors). Paths: P1 (default), P4 (`--units --no-cache`), P5 (`--lint=1`), P6 (`--lint=2`), P7 (the REPL, an
image built from each tree: `scripts/build-repl.sh`), P8 (the language server's oracle, agent C's harness, built
against each tree's compiler library: `scripts/build-oracle.sh`). Counts: `runevm --count` (`runs/COMPILER/SHAPE-N-
PATH.txt`); per stage, agent C's measuring patch (`base-meas`, `pf-all-meas`, `pf-allx-meas`; `elab-stage.tsv`). Gates:
`scripts/gate.sh` (tests/lang, tests/errors, tests/basis, misc: 949 compiles), `boot.sh`, `units-gate.sh` (86 programs
in units, every unit file), `boot-units.sh` (the bootstrap in units). README-F.md lists every file and command.

**Result.** Every site fixed is linear where it was quadratic, F-all is linear in the front end's stages on every
path measured, and every output is byte-identical [counted]. Exponents between 10k and 40k unless said (linear: an
exponent of at most 1.15). Base P1 figures are base-scratch's (agent P's), which counts 158 instructions more than
base-snap on decl 2k. Paths in the tables are under `lib/compiler/`: `elab/types.sml`, `elab/elaborate.sml`,
`elab/exhaust.sml`, `elab/astlint.sml`, `driver/unitbasis.sml`, `api/analysis-engine.sml`.

| site (ba-base) | patch, lines +/- (without the helper) | shape, path | before | after | exponent before / after |
|---|---|---|---|---|---|
| `Types.tagNames`, `lib/compiler/elab/types.sml:191-199` | F-tagnames, +17/-3 (+1/-3) | decl P1 | 2,242,884,473 / 35,616,165,997 | 1,880,981,892 / 31,259,976,441 | 1.99 / 2.03 (DDatatype left) |
| DDatatype, `lib/compiler/elab/elaborate.sml:2048-2051,2057,2072-2075,2079-2080` | F-ddatatype, +34/-11 (+18/-11) | decl P1 | the same | 417,839,569 / 4,598,293,894 | 1.99 / 1.73 (tagNames left) |
| both | F-s1, +35/-14 | decl P1 | the same | 55,936,507 / 242,103,897 | 1.99 / 1.06 |
| specDatatypes' sort, :1193-1196; identify's pair, :1140-1144 | F-specdatatypes, +27/-8 (+11/-8) | sig-live P1, F-s1 / F-s2 | 574,487,167 / 5,594,600,961 | 167,255,499 / 693,501,157 | 1.64 / 1.03 |
| descriptors, :1468-1484; openAt, :1435-1438; byTag, :1323-1325 | F-descriptors, +36/-8 (+20/-8) | sigopen P1, F-s2 / F-s3 | 349,467,322 / 1,425,630,147 | 235,844,541 / 975,191,503 | 1.01 / 1.02 |
| the unit basis's key, `lib/compiler/driver/unitbasis.sml:2070-2089,2110,2116` (writer), `:1885,2847,2881` (reader) | F-unitkey, +52/-3 | decl P4 | base 156,575,463 / 2,312,162,929 (1k / 4k) | alone 2,778,183,751 / 41,420,090,276 (DDatatype left); over F-s1 at 2k 501,980,680 to 38,499,366 | 1.94 / 1.95 alone |
| `UnitBasis.layoutOf`, :525-536 | F-layoutof, +17/-3 (+1/-3) | sig-live P4, F-s1u / F-s1ul | 2,112,844,137 / 22,653,683,616 | 754,743,372 at 10k | 1.70 / (F-all 1.01) |
| | | decl P4, F-s1ul | | 138,535,665 / 599,390,046 | 1.06 |
| `AstLint.sortLabels`, `lib/compiler/elab/astlint.sml:132-136` | F-astlint, +17/-4 (+1/-4) | sig-live P6, 10k, F-s1 / F-s1a | 33,977,307,986 | 761,669,860 | base 1.76 (1k-4k: 425,433,302 / 4,865,643,454), over 600 s at 10k / F-all 1.02 |
| (new) Exhaust on a tuple's first column, `lib/compiler/elab/exhaust.sml:206-221,247-255,342-349` | F-exhaust, +28/-6 | pair P1, the elaborate stage | base-meas 75,365,976 / 289,769,585 (1k / 2k), refused at 10k | F-all v2 85,454,835 / 375,973,016 | 1.94 (1k-2k) / 1.07 |
| `lib/compiler/api/analysis-engine.sml:676` | F-analysis, +3/-1 | decl P8, 1k | 525,298,921 | 525,747,410 | not reached by the oracle's edit [read] |
| consLayout, `lib/compiler/elab/elaborate.sml:1375-1382` (`_export`) | F-conslayout, +17/-3 (+1/-3) | none | | | [read] |
| (D9) dupTycons, :2027-2033 | F-dupcheck, +9/-7 | none | | | [read] |
| (D9) elabSpecs' `@`, :2679 | F-specbound, +2/-1 | none | | | [read] |
| all | F-all, +163/-58 (v1 without Exhaust: `F-all-v1.patch`, +135/-52) | below | | | |

F-all [counted] (`pf-all` = v1 for P1-P6 and P8, `pf-allx` = v2 for the gates, pair and P7; on decl, sig-live and
sigopen their counts differ by under 400 instructions):

| shape, path | base | F-all 10k / 40k | exponent before / after |
|---|---|---|---|
| decl P1 | 2,242,884,473 / 35,616,165,997 | 55,936,793 / 242,104,170 | 1.99 / 1.06 |
| sig-live P1 | 4,948,381,263 / 76,342,723,386 | 167,255,858 / 693,501,596 | 1.97 / 1.03 |
| sigopen P1 | 4,218,092,329 at 10k, over 600 s at 40k | 235,844,859 / 975,191,503 (F-s3) | / 1.02 |
| decl P4 | 156,575,463 / 2,312,162,929 (1k / 4k) | 138,535,832 / 599,390,137 | 1.94 / 1.06 |
| sig-live P4 | 349,732,614 / 4,768,454,237 (1k / 4k) | 347,512,091 / 1,412,668,945 | 1.88 / 1.01 |
| fn-live P4, 2k | 1,136,848,504, unit-export 483,895,914 | 577,498,780, unit-export 10,595,803 | M's stages left: unit-passes 527,926,208 in both |
| decl P5 | 2,243,848,666 / 35,617,520,158 | 56,901,193 / 243,458,472 | 1.99 / 1.05 |
| sig-live P5 | 4,956,066,632 at 10k | 174,941,376 / 710,937,131 | / 1.01 |
| decl P6 | 2,260,667,262 / 35,693,434,423 | 73,719,691 / 319,372,790 | 1.99 / 1.06 |
| sig-live P6 | 425,433,302 / 4,865,643,454 (1k / 4k), over 600 s at 10k | 354,438,489 / 1,461,316,399 | 1.76 / 1.02 |
| decl P7, less an empty session | 165,235,174 / 2,484,998,963 (1k / 4k) | 13,978,720 / 60,312,803 (1k / 4k); 158,552,818 at 10k | 1.95 / 1.05 |
| fn P7, the same | 395,705,606 / 5,936,973,066 (1k / 4k) | 244,467,064 / 3,512,358,818 (1k / 4k) | 1.95 / 1.92 (M's stages) |
| decl P8 | 525,298,921 / 7,760,152,563 (1k / 4k) | 607,078,967 / 2,655,815,008 | 1.94 / 1.06 |
| sig-live P8 | 1,111,392,688 / 4,068,769,535 (1k / 2k) | 1,452,982,061 / 6,260,038,242 | 1.87 (2N) / 1.05 |

The elaborate stage alone (`elab-stage.tsv`, `scripts/elab-table.py`) [counted]: at 10k base-meas counts
1,786,162,597 (eqargs) to 4,915,705,853 (sig) on every shape, F-all 45,869,646 (decl) to 173,446,914 (sigopen);
F-all's exponent is 1.06 to 1.08 on all fourteen shapes measured (decl, sigopen, pair; args, eq, eqargs, fn, list,
missing, mixed, ofint, ofstring, sig, sparse live). The empty REPL session counts 92,032,444 (base) and 91,879,562 (v2)
(`runs/repl-*/decl-0-P7.txt`).

Where the language server's cost is [counted] (decl P8 at 1k, `runs/oracle-*/decl-1000-P8.txt`): base 525,298,921,
F-ddatatype 439,576,474, F-unitkey 166,064,495, F-all 57,199,872: most of it is the unit basis writer, which the
server runs for every check it keeps.

The bootstrap's compile (`gates/*/boot.txt`) [counted]: base-snap 2,680,359,705 instructions; F-all v2 2,679,863,092
(-496,613, -0.019%: Exhaust's spread saves more on the compiler's own tuple matches than the maps cost); v1 without
it 2,680,549,511 (+0.0071%). Per site alone: tagNames +50,139; DDatatype +178,711 (maps and a merge sort where most
datatypes have a handful of constructors); descriptors +24,287; dupcheck +22,015; unitkey, layoutOf, astlint and
analysis +4,843 to +9,694, the noise of a differently built compiler (astlint and analysis do not run). The bytecode's
md5 is the same for every compiler (`3b698605...`). `--lint=2` on the bootstrap: v2 5,742,948,400 against 5,743,240,869
(base-scratch), no message.

Gates [counted]: tests/lang (401), tests/errors (221), tests/basis (240), misc (87): every stderr, exit status and
bytecode md5 the same as base-scratch's (`gates/pf-allx/*.txt`, `gates/pf-all/*.txt`); per site, lang and errors the
same where run. In units: 86 programs, 2,902 unit files, every .rbu, .rbi and list the same as base-snap's
(`units-units.txt`); the bootstrap in units: the bytecode and all 546 unit files the same, 3,113,125,510 instructions
against 3,117,602,305 (`boot-units.txt`).

**What broke / defects found.**
- Not in the exploration: Exhaust's index (`lib/compiler/elab/exhaust.sml:167-199`, lifting-limits' M2) helps only a
  first column whose heads differ. A match on a tuple has one head there, HRec, so `checkRedundant` (`:342-349`)
  checks each rule through `usefulIn` (`:247-255`) and `specializeIn` (`:206-221`) over every row before it: the
  elaborate stage grows with exponent 1.94 (pair, 1k-2k) and at 10k the compile is refused, "match analysis exceeds
  100000000 steps" (`:28`; `runs/base-meas/pair-live-10000-P1.txt`). F-exhaust spreads a product-typed first column
  into its fields once, as the specialisation by HRec would, and makes a missing case's witness whole again; the same
  warnings (tests/lang, tests/errors, the bootstrap), 85,454,835 instructions at 10k, linear. Reproducer: `gen-adt.py
  pair 10000 live`.
- Not ours (M): `ofint-live` and `ofstring-live` at 10k are refused, "type translation exceeds 50000000 steps"
  (`lib/compiler/core/translate.sml:442,946`), at base and F-all (`runs/pf-all-meas/ofint-live-10000-P1.txt`).
  Reproducer: `gen-adt.py ofint 10000 live`.
- Harness, fixed: a compiler built in another directory embeds the Basis Library's paths differently (158
  instructions on decl 2k), so per-site counts are against base-snap, built as the prototypes are; `--emit-units`
  writes absolute paths into its list of units (the gate drops the directory); P's chain.sh stopped a chain on the
  wait for a job slot (it now times the run itself).

**What it means.**
- *D6 (the unit basis's sharing key).* Keying a constructor's information by its own fields and the place of its
  list of siblings, found once per datatype by the stamp of the type its scheme makes (F-unitkey), keeps every unit
  file byte-identical (86 programs and the bootstrap in units) and takes unit-export from 483,895,914 to 10,595,803
  instructions on fn at 2k; with layoutOf and DDatatype the units path is linear (1.06 and 1.01). The evidence favours
  A (by identity, no format change). The strongest argument against: it rests on an invariant the code does not
  state, that a datatype's stamp determines its siblings; the prototype checks only the list's length and first
  name, and a datatype that broke the invariant in the middle of its list would be shared wrongly and silently. A
  milestone would state the invariant where `siblings` is made (`lib/compiler/elab/elaborate.sml:2051`) and check it
  at `--lint=2`, or carry the stamp in `Ast.coninfo`. The generated writer was edited by hand: the codec description
  (`tools/codecs/compiler.sml:41,364`; `tools/codecs/emit.sml:135-136,143-160`) needs a form of `Shared` keyed by a
  function of the enclosing value [estimate: 40-60 lines], or `make check-codecs` fails.
- *D7 (lints and the language server).* Lint 2 has the front end's worst cost (sig-live P6: over 600 s at 10k; F-s1's
  33,977,307,986 at 10k is nearly all lint) [counted]: `sortLabels`' insertion sort with `labelAfter`, which explodes
  both labels into character lists at every comparison, on the enrichment of every datatype specification
  (`lib/compiler/elab/astlint.sml:665`). One line over the helper makes it linear. The REPL and the language server
  are quadratic through the unit basis writer and DDatatype, and linear with F-all (P7 1.05, P8 1.06). The evidence
  favours fixing the lints and these paths in the milestones of the compile; the argument against, that lint 2 runs
  only in tests, does not hold for the REPL and the server, which users run and which are linear only once the unit
  writer is.
- *D9 (costs in the number of datatypes of a group and in a signature's size).* dupTycons and the bound names' copy
  are fixed in 9 and 2 lines; no measured shape reaches them [read]. Cheap enough to land with M3; the argument
  against: no known program has thousands of datatypes in one `datatype ... and` or of specifications in one signature
  [inferred].
- *Descriptors* cost O(K * N) for K open constructors, and K is at most Ty.flatTags = 256
  (`lib/compiler/core/ty.sml:517`, `lib/compiler/elab/elaborate.sml:2286`): linear in N before the fix (1.01), 1.46
  to 1.48 times cheaper after it [counted]. A cheap constant, not a scaling site.
- *Milestone sizes* [estimate, from the patches]: M3 (tagNames, DDatatype, specDatatypes, identify, descriptors,
  openAt, consLayout, dupTycons, the bound names, Exhaust's spread) about 150 lines changed (F-s3 +66/-30, the rest
  about +56/-30) plus tests; M7 (unit files, REPL, LSP: the key, layoutOf, analysis-engine) about 60 lines of compiler
  and 40-60 of codec generator; M8's front-end part (astlint) 1 line over the helper.

**What would have flipped it.** A unit file or warning that differed (D6 would need a content hash or a format
change); the bootstrap past +0.3% (the worst site costs +0.0067%, F-all v2 -0.019%); a front-end stage of F-all still
quadratic on some path. None happened.

**Not established.** consLayout (`_export`), identify (one datatype specified twice through sharing), dupTycons and
the bound names' copy: no shape reaches them, [read] only. `lib/compiler/api/analysis-engine.sml:676` is not reached
by the oracle's scenario (a comment edit; it runs when a unit is elaborated again for a rerouted name), so its gain is
[read]. The REPL beyond 10k and the P8 base beyond 4k (the chains stopped there). Whether the host compilers (MLton,
SML/NJ, Poly/ML, MLKit) build the patches: they use only the Basis and lib/compiler/util's maps, so [inferred] yes;
not built.

#### E2 (M). The middle and back end's fixes: what they cost and gain

**Question.** For each site the exploration found in Core, Mid and the back end (MatchComp, ToMid, Simplify, Lower,
Results, Rep, Regs, Stack, the lints), and for those found while measuring: what does a linear fix gain, how large is
it, what does it cost the bootstrap's compile, does every output stay byte for byte the same, and which shape of match
compilation (D2: V1 = D2 A, Simplify places a chain of join points in one walk; V2 = D2 B, MatchComp puts a rule
reached by one leaf in that leaf) and of datatype facts (D3) does the evidence favour?

**How.** Agent P, tree `.worktrees/ba-pm`, which holds every (M) fix (`M-all2.patch` = `git -C ba-pm diff`). As in the
F half, each site is an edit script (`scripts/edits/m_SITE.py`) applied to a copy of ba-base's sources
(`scripts/mk-msite.sh`, list in `scripts/msites.txt`): its patch `M-SITE.patch`, a compiler `bin/pm-SITE.rbc` (for the
bootstrap's count and the gates) and `bin/pm-SITE-meas.rbc` (with agent C's measuring `pass.sml`: every stage's
instructions), built by `bin/rune --build rune.build --whole --no-cache` (`scripts/build-snap.sh`). The references are
`base-snap` and `base-meas`, ba-base built the same way. Sites that read a datatype's facts (`M-simpfacts`,
`M-lowerfacts`, `M-lints`) carry `M-tyfacts`, on which they rest. `M-all` is the ten sites the exploration found with
V1, `M-allv2` the same with V2, `M-all2` = M-all + `M-simpfun` (a site found on rhc), `FM-all` = F-all + M-all (tree
`pfm-all`). rhc: `bin/rhc*` built from the same trees by `scripts/build-rhc.sh` (lib/language/haskell and src/rhc
untouched), with agent R's instrument (`results/E5/pass-instructions.patch`) in `rhcbase-meas`, `rhcpm-all-meas`,
`rhcpm-fun-meas` (= M-all2). Programs: `gen-adt.py SHAPE N live` (C's variant: the match stays live into Lower and
Registers; without it Simplify folds the one call and the back end sees nothing); rhc's from `gen-adt.py SHAPE N live
--lang haskell [--deriving Ord]`. Per site, the shapes whose stage it touches at 2,500 and 10,000
(`scripts/m-plan.txt`, `m-table.tsv` by `scripts/m-table.py`); M-all at 10,000 and 40,000; FM-all at 1,000 to 100,000
on P1-P6 and at 25,000 (`scripts/pfm-plan*.txt`, `fm-growth.tsv` by `scripts/growth.py`); PN = -O1 without the
optional pass `trees` (MatchComp by backtracking: the off-path chains of Cases). Gates as in the F half
(`scripts/gates-all.sh`), plus the benchmarks of tests/perf run (`scripts/perf-runs.sh`), examples/benchmarks' 510
programs (`lists/bench.list`, as lifting-limits E3 made it) and the compiler built by V2 run
(`scripts/v2-selfcheck.sh`). README-M.md lists every file.

**Result.** Every site fixed is linear in its stage where it was quadratic; with all of them every Core, Mid and
back-end stage is linear on every shape and path measured; V1 keeps every output byte-identical; the bootstrap's
compile is 7.4% cheaper [counted]. Exponents between 2,500 and 10,000 for a site, its stage's instructions
(`m-table.tsv`):

| site (ba-base) | patch, lines +/- | shape, path, stage | base 2.5k / 10k | site 2.5k / 10k | exponent before / after |
|---|---|---|---|---|---|
| Regs' loop heads, `lib/compiler/backend/regs.sml:387-394` | M-regsloops, +14/-9 | fn-live P1, registers | 278,277,253 / 4,413,898,530 | 28,208,009 / 413,626,786 | 1.99 / 1.94 (the SWITCH table left) |
| a SWITCH's table, `lib/compiler/backend/regs.sml:349-355`, `lib/compiler/backend/stack.sml:382-389` | M-switch, +8/-2 | the same | the same | 253,289,754 / 4,014,028,527 | 1.99 (loop heads left); both: see M-all |
| MatchComp's column of constructors, `lib/compiler/core/matchcomp.sml:560-584`, the rules' indices, `:681` | M-matchcomp, +153/-21 | fn-live P1, translate | 387,046,515 / 6,160,332,765 | 3,145,482 / 12,255,884 | 2.00 / 0.98 |
| its constants, `:627-639` (the chain oneConstant makes), strings, `:648-666`, groupBy, `:433-440` | (the same patch) | ofint-live P1, translate | 5,922,301,185 at 2.5k; refused at 10k (type budget) | 10,335,308 / 43,513,903 | / 1.04 |
| | | ofstring-live P1, translate | 3,105,114,420 at 2.5k; refused at 10k | 14,876,175 / 69,227,046 | / 1.11 |
| ToMid's fold of tag tests, `lib/compiler/core/tomid.sml:244-254` | M-tomid, +5/-3 | fn-live P1, mid | 25,505,946 / 401,728,446 | 1,882,854 / 8,191,412 | 1.99 / 1.06 |
| | | args-live P1, mid | 53,164,472 / 811,028,392 | 29,542,128 / 417,492,106 | 1.97 / 1.91 (conArg left) |
| Ty.conArg per Decon, `lib/compiler/core/ty.sml:793-812` (D3 A: Ty.factsOf) | M-tyfacts, +49/-16 | args-live P1, mid | the same | 28,292,064 / 411,553,484 | 1.97 / 1.93 (ToMid's fold left); both: see M-all |
| (D2 V1) Simplify on a chain of join points, `lib/compiler/core/simplify.sml:1361-1391,1512-1517,1729-1735,1889-1901,1952-1982` | M-simpchain, +121/-12 | fn-live P1, simplify | 126,661,036 / 2,006,616,792 | 2,466,839 / 9,859,403 | 1.99 / 1.00 |
| | | args-live P1, simplify | 455,639,482 / 7,220,509,578 | 6,542,831 / 24,122,105 | 1.99 / 0.94 |
| | | mixed-live P1, simplify | 249,285,137 / 3,938,842,141 | 4,797,921 / 17,139,393 | 1.99 / 0.92 |
| (D2 V2) a rule of one leaf in its leaf, `lib/compiler/core/matchcomp.sml:683` | M-v2 over M-matchcomp, +24/-1 | fn-live P1, simplify | the same | 610,848 / 2,418,348 | 1.99 / 0.99 |
| | | args-live P1, simplify | the same | 4,651,345 / 16,555,333 | 1.99 / 0.92 |
| Lower.repOfTy, `lib/compiler/backend/lower.sml:208-249`; Rep.fields, `lib/compiler/backend/rep.sml:29-35`; Results.sumWidth, `lib/compiler/backend/results.sml:155-165` | M-lowerfacts, +28/-10 over M-tyfacts | list-live P1, lower | 125,558,744 / 1,928,772,708 | 4,531,146 / 19,670,110 | 1.97 / 1.06 |
| Lower's fallback IfTag chain, `lib/compiler/backend/lower.sml:704-736` (compile time) | M-lowercase, +6/-3 | sparse-live P1, lower | 2,872,517 / 38,182,317 | 691,460 / 2,565,759 | 1.87 / 0.95 |
| Simplify's immediate, `lib/compiler/core/simplify.sml:244-251`; eqKindOf, `:358`; tagLeft, `:968-987` | M-simpfacts, +25/-8 over M-tyfacts | PN fn-live, simplify, 1k / 2k | 2,373,057,612 / 18,823,106,000 | 78,156,555 / 312,346,302 | 2.99 / 2.00 (2N) |
| MidLint's Case, `lib/compiler/core/midlint.sml:551-572`; LowShapes' Switch and `declared`, `lib/compiler/backend/lowshapes.sml:166-186,532-535`; LowLint's dominance, `lib/compiler/backend/lowlint.sml:113-115` | M-lints, +94/-15 over M-tyfacts | fn-live P6, every check | 815,984,926 / 12,684,940,766 | 36,377,419 / 154,502,128 | 1.98 / 1.04 |
| | | args-live P6, every check | 1,530,011,553 / 23,234,289,550 | 106,042,228 / 401,491,594 | 1.96 / 0.96 |
| (new) Simplify's callOnce and keepFun on nested local functions, `lib/compiler/core/simplify.sml:1546,1584-1589` | M-simpfun, +2/-2 | rhc `case`, simplify (below) | | | |

M-all, the ten sites with V1 (`runs/pm-all-meas/`): every stage from translate on is linear between 10,000 and 40,000.
Their sum (every stage but lex, select, parse and elaborate) [counted]: fn-live 62,147,029 to 254,993,255 (exponent
1.02), args-live 148,693,856 to 587,624,387 (0.99), mixed-live 103,542,426 to 406,855,544 (0.99), list-live 62,610,649
to 237,193,040 (0.96), missing-live 62,149,086 to 254,995,254 (1.02), ofint-live 177,122,730 to 726,408,511 (1.02),
ofstring-live 319,607,879 to 1,079,333,281 (0.88), sparse-live 17,939,473 to 57,180,348 (0.84); by stage, list-live's
lower 19,670,138 to 80,226,207, simplify 7,714,146 to 28,690,660, registers 9,174,814 to 36,444,814. The whole compile
still grows with exponent 1.89-1.99 there, all of it the elaborate stage, the F half's; pair-live is still refused at
10,000 by Exhaust (F-exhaust's).

Both halves together (FM-all): the table at the head of E2 (`fm-growth.tsv`, between 25,000 and 100,000) [counted].
The largest exponent of a stage is translate's on ofstring-live, 1.10 (stringSwitch's halving by length and
character, N log N); then the elaborate stage's, 1.06-1.08 (F's maps and merge sort, N log N), and mid on fn-live,
1.07.

**The bootstrap's compile** (`tests/runner/budgets.sml`'s compile of `rune.plan`'s files from ba-base's sources,
`--target=registers`, by `scripts/boot.sh`; `gates/*/boot.txt`) [counted]: base-snap
2,680,359,705 instructions; M-all 2,482,554,989 (-197,804,716, -7.38%); FM-all 2,482,072,911 (-7.40%); every bytecode
md5 the same (`3b698605...`). Per site alone: M-regsloops 2,537,993,575 (-5.31%: the loop-head search is quadratic in
a function's blocks, and the compiler has large functions [inferred]); M-lowerfacts 2,635,497,420 (-1.67%, with
M-tyfacts); M-matchcomp 2,671,254,267 (-0.34%); M-simpfun 2,671,728,677 (-0.32%); M-tyfacts 2,675,134,926 (-0.19%);
M-simpfacts 2,674,950,174 and M-lints 2,675,125,232 (each with M-tyfacts: the lints do not run at lint 0); M-simpchain
2,679,020,265 (-0.05%); M-switch 2,680,157,010; M-lowercase 2,680,525,621 (+0.006%); M-tomid 2,680,707,094 (+0.013%,
the worst: an IntMap where the arms are few). `--lint=2` on the bootstrap: M-all 5,386,536,854 against base-scratch's
5,743,240,869 (-6.2%), no message, the same bytecode.

**Gates** [counted]: M-all and FM-all: tests/lang (401), tests/errors (221), tests/basis (240), misc (87): every
stderr, exit status and bytecode md5 the same as base-scratch's (`gates/pm-all/`, `gates/pfm-all/`, `gates/pm-all2/`);
in units, 86 programs and every unit file the same as base-snap's (`units-units.txt`). M-all2's bootstrap:
2,473,909,687 (-7.70%), at lint 2 5,377,891,552, no message; FM-all's at lint 2 5,386,273,455, no message. tests/ir
(68 files, as tests/runner/tools.sml's irOne compiles them: the stack target at `--lint=3`, each file's dump flags; 17
stop alike, the 5 that expect a lint's breach among them and the rest for want of the files they run after): every
dump, message and exit status of M-all2 the same as base-scratch's (`scripts/ir-gate.sh`, `gates/*/ir.txt`); none of
them breaches the lints M-lints changes, whose messages on a breach are therefore [read] only. Every program of the
per-site and M-all runs prints what base's prints and, where base compiles it, its bytecode md5 is base's (`runs/*/`,
the `md5` lines).

**V2 against V1** [counted]. V2 is the smaller change (+24/-1 over M-matchcomp, against V1's +121/-12) and removes the
chain before Simplify: on fn-live at 10k translate makes 60,584 nodes and Mid 10,215 where base and V1 make 80,606 and
30,237 (`runs/*/fn-live-10000-P1.txt`), and Simplify's stage is 2,418,348 instructions against V1's 9,859,403. But it
changes the code: the order of a closure's captured variables (`CLOSURE 4 27 2 3 2` against `2 2 3` and the ENV reads
after it, in tests/lang/rt.exit_status.sml), since the rule's variables are bound where the leaf is and no longer as a
join point's parameters. Bytecode differs for 80 of 401 tests/lang programs, 188 of 240 tests/basis, 8 of the 33 misc
compiles that make code, 1,238 lines of the units gate's 2,902 unit files' md5s, and all 510 programs of
examples/benchmarks (each links parts of the Basis Library whose code moves); every warning and error is the same; the
9 run benchmarks of tests/perf compile to the same bytecode (`gates/pm-allv2/perf.txt`). The bootstrap's bytecode is
4,166 bytes smaller (5,571,923 against 5,576,089), its compile 2,467,494,270 instructions (M-allv2) against
2,482,554,989 (M-all, -0.61%); M-v2 alone 2,653,549,707 against M-matchcomp's 2,671,254,267. The compiler V2 builds,
run (`gates/v2-selfcheck.txt`): compiling tests/perf/compile-sigs.sml 32,369,266 instructions against 32,367,645 for
the compiler base builds (+0.005%), examples/hello.sml 1,825,453 against 1,826,376 (-0.05%), the same output: V2's
code is neither better nor worse, only different.

**rhc** (`runs/rhc*-meas/hs-*.txt` by `scripts/rhc-plan.sh`; first measured by hand in `tmp/`) [counted]. rhc's -O1
makes an N-arm case N nested local functions, the Report's fail thunks (`lib/language/haskell/match.sml:342-358`),
each used once by `thunk_make` and never called (Mid before Simplify: `rhc-case4-after-mid.mid.gz`, base-rhc
`--no-store --dump-after=mid` of `gen-adt.py case 4 live --lang haskell`): no chain of join points, so neither V1 nor
V2 reaches it. Two Simplify tests then cost a walk of everything inside each function: `callOnce`
(`lib/compiler/core/simplify.sml:1584-1587`) takes `usesItself` (`:1589`), a census of the whole body, before
`calledHere`, which fails at once; and keepFun weighs a local function whose body may be inlined by `size (#body f)`
(`:1546`), Mid.weightOfExp of the whole body, not `sizeAtMost`. M-simpfun tests calledHere first and weighs by
sizeAtMost (which counts as weightOfExp does); both tests are pure, so the code is the same. Simplify's instructions
(`rhc-table.tsv`, `runs/rhc*-meas/hs-*.txt`, R's instrument):

| program | base 500 / 1,000 / 2,000 | M-all (no M-simpfun) | M-all2 | exponent base / M-all2 (1k-2k) |
|---|---|---|---|---|
| `case`, Simplify | 268,326,112 / 1,046,774,184 / 4,170,317,820 | 268,350,713 / 1,046,811,285 / 4,170,379,921 | 11,950,597 / 16,964,757 / 27,035,930 | 1.99 / 0.67 |
| `case`, whole compile | 642,095,339 / 1,557,173,712 / 5,086,826,267 | 632,025,703 / 1,518,225,611 / 4,933,121,144 | 375,625,563 / 488,379,077 / 789,777,160 | 1.71 / 0.69 |
| `case`, Lower | 23,435,056 / 60,352,521 / 191,465,440 | 13,558,802 / 21,665,767 / 38,157,686 | the same as M-all | 1.67 / 0.82 |
| `decl` deriving Ord, Simplify | 1,576,857,560 / 6,271,425,384 / not run | 1,576,900,730 / 6,271,499,054 / not run | 19,855,748 / 32,416,526 / 57,558,199 | 1.99 (500-1k) / 0.83 |
| `decl` deriving Ord, whole compile | 2,235,680,972 / 7,559,675,222 / not run | 2,176,881,770 / 7,328,272,485 / not run | 619,836,804 / 1,089,189,911 / 2,436,601,493 | 1.76 (500-1k) / 1.16 |

[counted] Every bytecode md5 and output is base's where base ran. What M-all2 leaves superlinear in rhc's `decl`
deriving Ord is outside Simplify: Mid's reading of rhc's text, 277,582,920 to 526,293,708 (0.92), and rhc's own front
end (agent R's E5). The census after an inlined call (`lib/compiler/core/simplify.sml:1357`), which agent R also
names, is not reached by these programs once M-simpfun is in [inferred from the counts]; it would be by a chain of
local functions each called once.

**Off the default path** (PN: -O1 without `trees`, MatchComp by backtracking; `runs/*/fn-live-*-PN.txt`) [counted]:
base's Simplify on fn-live counts 2,373,057,612 instructions at 1,000 and 18,823,106,000 at 2,000 (exponent 2.99
between N and 2N: a chain of Cases of one variable, each default's TagNot list copied and searched, and tagLeft
filtering every constructor by a search of that list); M-simpfacts 78,156,555, 312,346,302 and 1,258,815,411 at 4,000
(2.00); M-all the same, 4,987,832,380 at 8,000. What is left is quadratic: TagNot's list grows by one tag per level
and is searched for every arm (`not' @ List.map #1 arms`, `lib/compiler/core/simplify.sml:1437`; `live`, `:1412`), and
`kept` merges each level's Case into the rest by a search (`:1442`). Making those linear needs TagNot as a set and the
merge by one [estimate: 30-50 lines]; not prototyped.

**What broke / defects found.**
- Not in the exploration, and the largest: a constructor's tag is 16 bits in an object's header (runtime/value.h:115),
  and both VMs refuse a tag above 65,535 when they load the code (runtime/register/isa_regs.c:24, RK_TAG;
  runtime/stack/isa_stack.c:169, OPND_TAG). The compiler numbers a datatype's constructors past it without a word, so
  at 100,000 constructors 46 of FM-all's 54 programs compile and are refused at load, "bad operand for CON0", "for
  CON", "for JUMPIFNOTTAG" (`runs/pfm-all-meas/*-100000-*.txt`); at 50,000 all 54 run. Reproducer: `gen-adt.py fn
  100000 live`, compiled by any compiler that finishes (FM-all: 2,016,107,880 instructions), then `bin/runevm
  prog.rbc`.
- Not in the exploration: Simplify's `callOnce`/`usesItself` (`lib/compiler/core/simplify.sml:1584-1589`) and
  keepFun's `size (#body f)` (`:1546`) are quadratic in a chain of nested local functions: rhc's -O1 match (above;
  agent R found them too, by profile). Fixed by M-simpfun, 2 lines, the code the same. Reproducer: `gen-adt.py case
  1000 live --lang haskell`, rhc -O1.
- MatchComp's constants (`lib/compiler/core/matchcomp.sml:627-639`) also hit the type budget: each level calls
  `literal` (`:401`) on every row, which calls sconExp and sconTy, `Ty.fromTypes` per row per level, so `ofint` and
  `ofstring` at 10,000 are refused, "type translation exceeds 50000000 steps"
  (`lib/compiler/core/translate.sml:442,946`; base-scratch and base-meas `ofint-live-10000-P1.txt`; agent C finds it
  from 3,000 ints). M-matchcomp asks once per row and compiles them. Reproducer: `gen-adt.py ofint 10000 live`.
- stringSwitch's groupBy (`lib/compiler/core/matchcomp.sml:433-440`) appends to a group per element: quadratic in
  strings of one length (all of ofstring's); and Regs' loop heads were 5.3% of the bootstrap's own compile [counted],
  the largest single gain on code that has no big datatype.
- The `fn` shape without `live` never reaches Lower or Registers (Simplify folds the one call on a constant): agent
  C's `live` variant is what measures the back end.
- Harness: `build-snap.sh`'s rhc build failed ("CoreMap.find" unbound, `logs/build-rhc*.log` of 02:38) because the
  library `language/haskell` was read from ba-base's lib against the tree's lib/compiler; `build-rhc.sh` builds with
  the tree's own lib.

**What it means.**
- *D2 (match compilation's shape).* Both variants are linear and small. V1 keeps every output byte-identical but is
  the larger and subtler change: it has to predict, from one walk, what knownBool, knownCon, flattenJoin and the
  parameter-return rewrite would do, and call spend () where they would; a chain broken by a join point jumped to
  twice is walked again from there (quadratic in the number of breaks: not seen in any shape, nor in the bootstrap,
  whose count V1 alone lowers by 0.05%). V2 is 25 lines, makes Simplify's work on a match nearly nothing and the
  bootstrap 0.6% cheaper to compile, but changes code (the order of a closure's captures) in a fifth of tests/lang,
  most of tests/basis and every benchmark, so every pinned bytecode and unit file would move once; no run count of
  tests/perf moves, and the compiler it builds runs within 0.05% of base's. The evidence favours V2 for the milestone
  if the owner accepts that one-time change of code, else V1. Either way a chain of join points MatchComp does not
  make (another front end's, or one inlining builds) stays quadratic in Simplify unless V1 lands too. The strongest
  argument against V2: "output byte-identical" is the campaign's gate, and V2 breaks it for a reason that has nothing
  to do with big datatypes; against V1: 120 lines that must track every rewrite Simplify may add before simpJoin, or
  silently stop matching it.
- *D3 (datatype facts).* A (side tables per stamp) works and is byte-identical: Ty.factsOf keeps datatypeOf's answer
  with each constructor by its tag, ncons, and whether some constructor has an argument and some none, per stamp and
  generation; its users (conArg, repOfTy, Rep.fields by a vector, sumWidth, Simplify's immediate, eqKindOf and
  tagLeft, the lints) are O(1) or O(their own arms) per use. The strongest argument against: invalidation. The tables
  it caches are written directly outside Ty's binders, `Ty.datatypes` in five places
  (`lib/compiler/driver/unitbasis.sml:1840,4242`; `lib/compiler/core/midtext.sml:812`;
  `lib/compiler/elab/elaborate.sml:1276,2782`) and `Ty.realizations`, which the facts' argument types are made
  through, in three (`lib/compiler/driver/unitbasis.sml:1815,1838,4243`), so the prototype forgets at the start of
  every pass that asks (ToMid, Simplify, Lower, MidLint, LowShapes, LambdaLint) and on every bind; a new pass that
  asks and forgets nothing would read stale facts after a unit is loaded. B (vectors in Ty's datatype representation)
  would remove that hazard but touch `datatypeInfo` and its about fifteen readers (lower, results, lowshapes,
  midcanon, expand, simplify, midlint, midtext), the unit basis's writer and reader of `Ty.datatypes`
  (`lib/compiler/driver/unitbasis.sml:2698,4242`: a codec change and a unit format bump), MidText, and elaborate's
  direct writes [read].
- *D7 (lints).* MidLint, LowShapes and LowLint are quadratic in a big switch at lint 1 (the REPL, the compiler
  library) and lint 2 (tests): fn-live's checks 12.7e9 instructions at 10k against 0.15e9 with M-lints. LowLint's
  dominance (binary lifting, +40 lines) is the only fix that is not a table look-up. The evidence favours making them
  linear with M8; the argument against (lint 2 runs in tests only) does not hold for lint 1.
- *Milestone sizes* [estimate, from the patches, comment lines included]: M2 (Regs and Stack) +22/-11; M4 (MatchComp)
  +153/-21; M5 (Ty.factsOf +49/-16, ToMid +5/-3, Lower, Rep, Results +28/-10, the fallback +6/-3) +88/-32; M6
  (Simplify: V1 +121/-12 or V2 +24/-1; simpfacts +25/-8; simpfun +2/-2) +50 to +150; M8's back-end part (lints)
  +94/-15. Each with tests: a scaling guard per site (D1).

**What would have flipped it.** A bytecode or warning that differed under V1 or D3 A (none: every gate the same); the
bootstrap past +0.3% (the worst site +0.013%, all together -7.4%); a stage of M-all or FM-all still quadratic on a
shape or path (none: `fm-growth.tsv`); V2's code measurably slower (no: within 0.05%).

**Not established.** Whether the hosts that build the compiler (MLton, SML/NJ, Poly/ML, MLKit) build the patches: they
use only the Basis, IntTable, IntMap and StringMap of lib/compiler/util [inferred: yes; not built]. Off the default
path (PN) only M-simpfacts' part is prototyped. The census after an inlined call
(`lib/compiler/core/simplify.sml:1357`) has no program here. V2's effect on run time beyond tests/perf and the
compiler's own compile. rhc's other shapes: E5 measured them after the shared fixes. The REPL (P7) and the language
server (P8) with M-all or FM-all: not measured (the F half measured them with F-all, where `fn` on P7 keeps an
exponent of 1.92 in M's stages). Per site agent P was asked for 10,000 and 40,000; base does not finish most shapes at
40,000 within 600 s, so a site's exponent is between 2,500 and 10,000, and M-all's and FM-all's are at 10,000-40,000
and 25,000-100,000. Simplify's immediate and eqKindOf: no shape makes many `=` on a big datatype, so their gain is
[read]. The lints' messages on a breach of the rules M-lints rewrites (a Case with a repeated or missing arm, a
Switch's tags, a use not dominated by its definition): no test breaches them, so they are the same by reading only
[read].

### E3. Does run-time dispatch matter?

**Question.** A match over N constructors is a table jump where the tags are dense; where they are sparse, and on
int, char or string constants, how does a dispatch's cost grow with N on each tier (the register VM with and without
its JIT, the stack VM, runeopt's native code)? What would a binary search, or a table with holes, cost at compile time
and gain at run time, there and on a build of `rune.build`? **Settles:** D4 (constant matches at run time), D5 (sparse
constructor tags at run time).

**How.** Agent C, tree `.worktrees/ba-c`. Drivers `results/gen/gen-adt.py drive-KIND N` (agent C added them): the
shape's function applied K times (the program's first argument) to values a fixed LCG picks from a vector of N, the
sum printed; KIND `fn` (N nullary constructors, every one named: dense tags), `sparse` (every fifth named and a
wildcard), `args` (N constructors of `int`), `mixed` (half nullary, half of `int`), `ofint`, `ofchar`, `ofstring` (a
match on N constants and a wildcard). N = 100, 1,000, 10,000 (100 and 256 for chars); 100,000 does not compile on
ba-base within the census's limits (E1). Per call (`scripts/measure.sh`, `raw/run-*.txt`, `dispatch.tsv`,
`table.txt`): bytecode instructions (`runevm --count`, the same with the JIT on or off; the stack VM's, which the
native program counts too), machine instructions (`perf stat -e instructions:u`), and wall time pinned to a CPU of
its own (best of 3), each as the difference between K1 calls (10^6; 10^5 for the chains at 10,000) and fewer,
divided by the calls between; at 10,000 between K1/10 and K1, so that the JIT's compile of the 10,000-arm function
(0.209 s, `runevm --jit-stats`) is left out. A call is one iteration of the driver's loop: the LCG, the pick, the
call, the dispatch and the sum. Compiles under `--type-work` and `--match-work` at their most, 1e9 (at 3,000 int
constants the default stops the compile, E1). Three compilers: `base` (ba-base's `bin/rune.rbc`); `proto`
(`E3-dispatch.patch`, +120 -1 lines: MatchComp splits a column of 8 or more int or char literals by every constant at
once, the rows grouped by one merge sort, and finds the value by halving with `int_lt`/`char_lt` down to three
equality tests, `lib/compiler/core/matchcomp.sml`; Lower finds a case of 8 or more arms that no table fits by halving
on `ConTag` down to four `IfTag` tests, the default compiled once, `lib/compiler/backend/lower.sml`); `holes`
(`proto` with Lower's table taken up to 8 slots an arm, `top < 8n+8`, for every case of 3 or more arms,
`E3-dispatch-holes8.patch`; not measured on `rune.build`). A build of `rune.build` (*Measuring*): `rune.build`
compiled from ba-base's sources by each compiler, `--whole --no-cache`, and the compilers so made compiling it again
(`scripts/boot.sh`, `boot/`); `proto32` is `proto` with both thresholds at 32 (`E3-dispatch-min32.patch`). Every
driver printed the same sum under every compiler and tier, and the 401 programs of `tests/lang` printed the same under
`base` and `proto` (`gate/lang-base.txt`, `gate/lang-proto.txt`: the md5 of each run's output) [counted]. The
machine ran at a 1-minute load of 23-39: times are indications only; the counts carry the result.

**Result: how each tier dispatches** [read]. Lower makes a `Switch` where three or more arms fit a table about four
times their number (`lib/compiler/backend/lower.sml:714`, `top < 4 * n + 8`), else an `IfTag` on the first arm and the
rest after it (`:727-735`): a sparse case is a chain of n tests. Registers makes the `Switch` a `SWITCH` and a table
of `1 + max tag` jumps (`lib/compiler/backend/regs.sml:347-357`), through which every tier jumps in O(1): the register
VM (`runtime/register/reg_cases.h:552-566`), the stack VM (`runtime/stack/interp_cases.h:395-407`), the JIT (a bounds
check and a jump table, `runtime/register/jit/emit.c:1132-1153`), runeopt (a `.long` table,
`src/opt/x64.sml:701-716`). `SWITCH` takes a constructor only (`runtime/register/reg_cases.h:564`,
`runtime/stack/interp_cases.h:406`: `SWITCH on non-constructor`), so a match on ints or chars has no table: MatchComp
tests one constant per level (`oneConstant`, `lib/compiler/core/matchcomp.sml:627-639`), an If chain at run time. Six
or more strings go to `stringSwitch` (`:426-484`): halving on the length, then on a character, then comparisons.

**Result: dense tags cost the same at every N; sparse tags, ints and chars cost N; strings log N** (per call,
`table.txt`) [counted]:

| Driver | N | Bytecode (register VM) | JIT, machine instr. | Interpreter, machine instr. | Native, machine instr. |
|---|---|---|---|---|---|
| `fn` | 100 / 1k / 10k | 27 / 27 / 27 | 115 / 125 / 114 | 824 / 824 / 824 | 214 / 214 / 214 |
| `args` | 100 / 1k / 10k | 28 / 28 / 28 | 111 / 137 / 108 | 861 / 861 / 861 | 222 / 222 / 222 |
| `mixed` | 100 / 1k / 10k | 27 / 27 / 26.9 | 111 / 128 / 108 | 815 / 815 / 812 | 211 / 211 / 211 |
| `sparse`, base | 100 / 1k / 10k | 42.3 / 204 / 1,811 | 148 / 633 / 5,455 | 1,081 / 4,158 / 34,695 | 333 / 1,628 / 14,486 |
| `sparse`, proto | 100 / 1k / 10k | 36.6 / 46.1 / 55.8 | 119 / 137 / 146 | 1,043 / 1,296 / 1,552 | 277 / 341 / 406 |
| `sparse`, holes | 100 / 1k / 10k | 25.2 / 25.2 / 25.2 | 103 / 105 / 102 | 760 / 760 / 760 | 198 / 198 / 198 |
| `ofint`, base | 100 / 1k / 10k | 174 / 1,517 / 14,124 | 282 / 2,101 / 18,878 | 5,413 / 47,486 / 442,508 | 1,175 / 10,127 / 94,175 |
| `ofint`, proto | 100 / 1k / 10k | 44.2 / 54.4 / 64.3 | 109 / 157 / 131 | 1,266 / 1,536 / 1,807 | 308 / 375 / 442 |
| `ofchar`, base | 100 / 256 | 176 / 410 | 346 / 724 | 5,488 / 12,821 | 1,299 / 3,015 |
| `ofchar`, proto | 100 / 256 | 46.2 / 50.5 | 129 / 125 | 1,343 / 1,453 | 345 / 376 |
| `ofstring` (all) | 100 / 1k | 59.8 / 76.0 | 208 / 318 | 1,883 / 2,375 | 536 / 658 |

The chains are linear: less `holes`' 25.2 (the same loop with a table), `sparse` base takes 17, 179 and 1,786
bytecode instructions a call, ten times more for every ten times N; `ofint` base grows 8.7 and 9.3 times a decade.
The prototype's grow by about 10 a decade (a halving is three instructions). At 10,000 the JIT spends some 33 us a call
on `ofint` against 1.2 us with the prototype, and 5.9 us on `sparse` against tens to hundreds of ns [timed, load
24-29; noisy]. `ofstring` is unchanged by the prototype: `stringSwitch` already halves. At 10,000 its register target
did not compile within 600 s under either compiler (Regs' loop heads, E1); its stack bytecode did (`compile.tsv`).

**Result: what the prototype costs at compile time** (`compile.tsv`) [counted]:
- Constants get cheaper to compile: `ofint` at 10,000 takes 45.4e9 instructions for the register target where base
  takes 113.2e9, and 5.62e9 for the stack target against 93.2e9: the one-pass split removes MatchComp's O(N^2); what is
  left on the register target is Regs' loop heads (E1). At 1,000, 0.54e9 against 1.17e9; `ofchar` at 256, 62e6
  against 110e6. The code grows: 976,402 bytes against 747,073 for `ofint` at 10,000 (+31%; +29% for the stack
  target).
- Sparse tags: at 10,000 `proto` takes 5.97e9 against base's 5.54e9 (+7.7%: more blocks for Regs' loop heads) and
  `holes` 5.10e9 (-8.0%: a table makes no IfTag blocks); code 440,854 and 420,222 bytes against 412,220 (+6.9%,
  +1.9%). For the stack target the three are within 2.1%.
- `fn`, `args`, `mixed` and `ofstring` compile to the same number of bytes, their instructions within the 11
  thousand that E1's instrument adds (`proto` carries `stage-instructions.patch`).

**Result: on a build of `rune.build` the prototype at 8 is a small loss** (`boot/`) [counted]:

| | Compiling rune.build (compile cost) | The compiler it made, compiling rune.build (run time) |
|---|---:|---:|
| base | 5,109,742,340 | 5,109,718,585 |
| proto (thresholds 8) | 5,112,246,781 (+0.049%) | 5,111,342,393 (+0.032%) |
| proto32 (thresholds 32) | 5,110,492,101 (+0.015%) | 5,109,729,790 (+0.0002%) |

The compilers so made produced the same bytecode (`boot/cmp.txt`, `cmp32.txt`). `proto`'s is 2,764 bytes larger
(5,579,343 against 5,576,579). `proto32`'s is byte for byte base's: no match of the compiler's names 32 sparse tags or
32 int or char constants, so its run differs from base's by the 11,205 instructions that a path one character longer
costs (the .rbc's name: the counts are deterministic but depend on the path's length), and its compile by the checks
the prototype makes of every constant column (+0.015%). At threshold 8 the compiler's own small matches (E1:
73 arms at most), written most frequent first, which an IfTag or If chain tests first and a halving does not, lose
0.03% [inferred].

**What broke.** Nothing in the prototypes: the drivers' sums, the 401 `tests/lang` runs and the output of the builds
of `rune.build` agree [counted]. Found on the way: the JIT compiles a 10,000-arm function in 0.209 s on its first
calls (449 KB of code) [timed, load 24-29], a cost that a per-call figure taken from 0 calls includes (`raw/old/`: 218
machine instructions a call for `fn` at 10,000 against 114 in the steady state) [counted].

**What it means.** For D4: the evidence favours splitting a column of int or char constants by every constant at once
in MatchComp, as strings already are. The same change makes the split linear at compile time and lifts the type
budget's failure at 3,000 constants (E1), and at run time turns an N-deep chain into a halving: 220 times fewer
bytecode instructions and 213 times fewer native ones at 10,000. At a threshold of 8 it costs a build of `rune.build`
0.05% and the compiler it makes 0.03% to run; at 32 the compiler it makes is byte for byte the same and the build
costs 0.015% more, while every gain above (from 100 constants up) stays. A table for ints would need `SWITCH` to take
an int on four tiers and in the loader's checks, for a further two to three times at most (`fn`'s 27 against the
prototype's 64 at 10,000): not worth it at these sizes. For D5: sparse tags favour a table with holes where it stays
within some 8 slots an arm (25 bytecode instructions a call at any N, 8% cheaper to compile, 2% more code), and a
halving beyond it (56 at 10,000 against the chain's 1,811); the prototype of the holes widens the table for every case
of 3 or more arms and was not measured on `rune.build`, so a threshold of 32 for it is untested. The strongest
argument against both: no program in the repository, the corpus or the other systems' sources has a constant match
above 948 arms or a sparse match of more than a few dozen (E1), where the chain costs about 1,500 instructions a call
and the change saves microseconds; and at a low threshold the change costs a build of `rune.build` a little. The case
for them is generated code at the sizes this roadmap targets, and that the compile-time fix comes with them.

**What would have flipped it.** The JIT or native code making a chain cheap enough not to matter: it does not (the
JIT's chain at 10,000 is 18,878 machine instructions a call against 131). The halving costing more than the chain at
small N: it costs less from 100 on the drivers (`ofint` 44 against 174, `sparse` 37 against 42), but on the
compiler's own matches the chain wins by 0.03%.

**Not established.** 100,000 (no driver compiles on ba-base); `ofstring` at 10,000 on the register tier; whether the
loss on `rune.build` comes from Lower's halving or from MatchComp's (each variant changed both); the table with holes
on `rune.build`, at any threshold; times beyond indications.

### E4. What the other compilers do

**Question.** How do the other implementations compile a datatype of N constructors and a match of N arms: how long,
how their cost grows, where it goes where it is not linear, and how they dispatch at run time? Is "100,000
constructors in seconds" (D1) something any of them does? **Settles:** *What the implementations do*; the sanity of
D1's target; evidence for M4 (the column split), D4 and D5 (dispatch).

**How.** Agent R, no Rune tree touched (rhc is E5). Seven implementations: the system's MLton 20210117 (`mlton`, amd64
code generator), SML/NJ 110.79 (32-bit, `sml`, the program `use`d in batch), Poly/ML 5.7.1 (`poly -q --use`), OCaml
4.14.1 (`ocamlopt`) and GHC 9.4.7 (`-O0` and `-O1`), and the repository's MLKit 4.7.25 and Moscow ML 2.10.1
(`mosmlc`), from `~/.local/rune-hosts` (`compile-one.sh`); and, as a spot check, the repository's own MLton 20241230,
SML/NJ 110.99.9 (64-bit) and Poly/ML 5.9.2. Programs from `results/gen/gen-adt.py` (agent R added `--lang ocaml` and
`--lang haskell`; the SML output is unchanged): `decl`; `fn`, `ofint`, `eq` and `pair` in their `live` form (the value
comes from the command line, so no optimiser folds the match away; OCaml's `eq` is its polymorphic `=`, GHC's a
derived Eq); and for GHC `fnderiv`, `fn` with `deriving (Eq, Ord, Enum, Show)`. SML/NJ also as `smlnjq`: the program
inside a structure with `Control.Print.signatures := 0`, because its top level prints every binding and that printing
is quadratic of its own. N = 10 (the fixed cost), 1,000, 2,000, 5,000, 10,000, 20,000, 50,000, 100,000; each compile
under `timeout 600`, pinned to one CPU, counted by `perf stat -e instructions:u` (machine instructions of the compiler
and every process it starts: assembler, linker), timed by GNU time with its peak RSS, its program run and its line
checked; three runs where the first took under 10 s; a series stops after a run over 300 s or before one its
predecessor predicts quadratically past the timeout (`compile-one.sh`, `series.sh`, `run-all.sh`; raw `raw/times.tsv`,
`raw/series.log`; `summarize.py` makes `summary.tsv`, `table.py` makes `table.md`). Growth is of net instructions
(less the N = 10 compile's) between successive N, as an exponent. Machine instructions are comparable within one
compiler, not with Rune's bytecode instructions (E1). The 1-minute load was 21 to 37 throughout (the other agents'
work): times are indications.

**Result: every implementation is quadratic somewhere, most on the match; two declare 100,000 constructors in
seconds.** Per compiler and shape, the largest N compiled, the processor time and peak memory there, and the growth
of net instructions between successive N (`table.md`, from `summary.tsv`) [counted; seconds timed, load 21-37]:

| Compiler | Shape | Largest N | user+sys s | peak RSS MB | exponents (N pairs from 2000) | ended |
|---|---|---:|---:|---:|---|---|
| MLton 20210117 | decl | 100000 | 194.22 | 842 | 2000-5000: 1.74; 5000-10000: 1.80; 10000-20000: 1.90; 20000-50000: 1.97; 50000-100000: 1.93 | done |
| MLton 20210117 | fn-live | 50000 | 234.15 | 2329 | 2000-5000: 1.55; 5000-10000: 1.75; 10000-20000: 1.84; 20000-50000: 1.90 | stopped at 100000: status 124 ok no |
| MLton 20210117 | ofint-live | 10000 | 127.75 | 8113 | 2000-5000: 1.64; 5000-10000: 1.85 | stopped before 20000: 153.75 s at 10000 predicts over 600 s |
| MLton 20210117 | eq-live | 100000 | 197.67 | 863 | 2000-5000: 1.75; 5000-10000: 1.67; 10000-20000: 1.87; 20000-50000: 1.97; 50000-100000: 1.93 | done |
| MLton 20210117 | pair-live | 2000 | 204.36 | 698 |  | stopped before 5000: 296.29 s at 2000 predicts over 600 s |
| MLton 20241230 | decl | 20000 | 13.50 | 672 | 2000-5000: 2.10; 5000-10000: 1.53; 10000-20000: 1.92 | done |
| MLton 20241230 | fn-live | 20000 | 50.12 | 1267 | 2000-5000: 1.58; 5000-10000: 1.66; 10000-20000: 1.83 | done |
| SML/NJ 110.79 32-bit, printing | decl | 100000 | 35.44 | 88 | 2000-5000: 1.39; 5000-10000: 1.67; 10000-20000: 1.58; 20000-50000: 1.78; 50000-100000: 1.88 | done |
| SML/NJ 110.79 32-bit, printing | fn-live | 20000 | 108.49 | 133 | 2000-5000: 1.75; 5000-10000: 1.88; 10000-20000: 2.03 | stopped at 50000: status 124 ok no |
| SML/NJ 110.79 32-bit, printing | ofint-live | 20000 | 153.63 | 188 | 2000-5000: 1.69; 5000-10000: 1.92; 10000-20000: 2.09 | stopped before 50000: 191.74 s at 20000 predicts over 600 s |
| SML/NJ 110.79 32-bit, quiet | decl | 100000 | 3.60 | 93 | 2000-5000: 1.59; 5000-10000: 1.08; 10000-20000: 1.40; 20000-50000: 1.09; 50000-100000: 1.13 | done |
| SML/NJ 110.79 32-bit, quiet | fn-live | 20000 | 97.18 | 134 | 2000-5000: 1.70; 5000-10000: 1.85; 10000-20000: 2.03 | stopped at 50000: status 124 ok no |
| SML/NJ 110.79 32-bit, quiet | ofint-live | 20000 | 289.53 | 159 | 2000-5000: 1.64; 5000-10000: 1.91; 10000-20000: 2.09 | stopped after 20000: 344.44 s > 300 s |
| SML/NJ 110.79 32-bit, quiet | eq-live | 100000 | 5.51 | 97 | 2000-5000: 1.05; 5000-10000: 1.14; 10000-20000: 1.19; 20000-50000: 1.13; 50000-100000: 1.15 | done |
| SML/NJ 110.79 32-bit, quiet | pair-live | 20000 | 132.31 | 223 | 2000-5000: 1.62; 5000-10000: 1.84; 10000-20000: 2.00 | stopped before 50000: 164.88 s at 20000 predicts over 600 s |
| SML/NJ 110.99.9 64-bit, printing | decl | 20000 | 5.96 | 51 | 2000-5000: 1.41; 5000-10000: 1.54; 10000-20000: 1.61 | done |
| SML/NJ 110.99.9 64-bit, quiet | decl | 20000 | 1.80 | 51 | 2000-5000: 1.27; 5000-10000: 1.25; 10000-20000: 1.16 | done |
| SML/NJ 110.99.9 64-bit, quiet | fn-live | 20000 | 67.41 | 184 | 2000-5000: 1.70; 5000-10000: 1.95; 10000-20000: 2.08 | done |
| Poly/ML 5.7.1 | decl | 10000 | 165.54 | 1233 | 2000-5000: 1.78; 5000-10000: 2.17 | stopped at 20000: status 124 ok yes |
| Poly/ML 5.7.1 | fn-live | 10000 | 191.38 | 1238 | 2000-5000: 1.62; 5000-10000: 2.11 | stopped before 20000: 219.88 s at 10000 predicts over 600 s |
| Poly/ML 5.7.1 | ofint-live | 2000 | 131.42 | 91 |  | stopped before 5000: 133.12 s at 2000 predicts over 600 s |
| Poly/ML 5.7.1 | eq-live | 20000 | 486.06 | 4791 | 2000-5000: 1.87; 5000-10000: 2.16; 10000-20000: 1.81 | stopped after 20000: 617.70 s > 300 s |
| Poly/ML 5.7.1 | pair-live | 10000 | 158.41 | 1465 | 2000-5000: 2.80; 5000-10000: 0.62 | stopped before 20000: 183.54 s at 10000 predicts over 600 s |
| Poly/ML 5.9.2 | decl | 10000 | 125.56 | 1241 | 2000-5000: 1.77; 5000-10000: 2.27 | stopped at 20000: status 124 ok yes |
| Poly/ML 5.9.2 | fn-live | 10000 | 229.55 | 1264 | 2000-5000: 1.85; 5000-10000: 2.58 | stopped before 20000: 247.14 s at 10000 predicts over 600 s |
| MLKit 4.7.25 | decl | 20000 | 251.22 | 428 | 2000-5000: 1.60; 5000-10000: 1.77; 10000-20000: 1.82 | stopped after 20000: 313.02 s > 300 s |
| MLKit 4.7.25 | fn-live | 20000 | 247.89 | 1426 | 2000-5000: 1.68; 5000-10000: 1.76; 10000-20000: 1.89 | stopped after 20000: 330.94 s > 300 s |
| MLKit 4.7.25 | ofint-live | 20000 | 248.22 | 1459 | 2000-5000: 1.60; 5000-10000: 1.69; 10000-20000: 1.89 | stopped after 20000: 342.90 s > 300 s |
| MLKit 4.7.25 | eq-live | 20000 | 296.82 | 428 | 2000-5000: 1.66; 5000-10000: 1.97; 10000-20000: 1.76 | stopped after 20000: 416.70 s > 300 s |
| MLKit 4.7.25 | pair-live | 5000 | 159.84 | 1384 | 2000-5000: 1.88 | stopped before 10000: 169.58 s at 5000 predicts over 600 s |
| Moscow ML 2.10.1 | decl | 249 | 0.05 | 7 | 50-100: 1.72; 100-200: 1.70; 200-249: 1.96 | refuses more than 249 constructors; measured at 10, 50, 100, 200, 249 |
| Moscow ML 2.10.1 | fn-live | 249 | 0.13 | 7 | 50-100: 1.36; 100-200: 1.53; 200-249: 1.55 | refuses more than 249 constructors; measured at 10, 50, 100, 200, 249 |
| Moscow ML 2.10.1 | ofint-live | 249 | 0.10 | 7 | 50-100: 1.33; 100-200: 1.48; 200-249: 1.43 | refuses more than 249 constructors; measured at 10, 50, 100, 200, 249 |
| Moscow ML 2.10.1 | eq-live | 249 | 0.08 | 7 | 50-100: 1.60; 100-200: 1.82; 200-249: 1.74 | refuses more than 249 constructors; measured at 10, 50, 100, 200, 249 |
| Moscow ML 2.10.1 | pair-live | 249 | 0.20 | 7 | 50-100: 1.58; 100-200: 1.65; 200-249: 1.75 | refuses more than 249 constructors; measured at 10, 50, 100, 200, 249 |
| OCaml 4.14.1 | decl | 50000 | 4.00 | 127 | 2000-5000: 1.32; 5000-10000: 1.04; 10000-20000: 1.06; 20000-50000: 1.00 | stopped at 100000: status 2 ok no |
| OCaml 4.14.1 | fn-live | 20000 | 112.13 | 125 | 2000-5000: 1.83; 5000-10000: 1.94; 10000-20000: 2.01 | stopped before 50000: 135.62 s at 20000 predicts over 600 s |
| OCaml 4.14.1 | ofint-live | 10000 | 113.78 | 96 | 2000-5000: 1.93; 5000-10000: 1.98 | stopped before 20000: 153.74 s at 10000 predicts over 600 s |
| OCaml 4.14.1 | eq-live | 50000 | 2.97 | 127 | 2000-5000: 1.23; 5000-10000: 0.97; 10000-20000: 1.13; 20000-50000: 1.01 | stopped at 100000: status 2 ok no |
| OCaml 4.14.1 | pair-live | 5000 | 323.47 | 12758 | 2000-5000: 2.11 | 5000 rerun by hand (agent R) under mem.sh 14 with BA_MEM=16G: compiled, 353 s wall, 12.8 GB peak (raw/ocaml-pair-5000-16G.out); the series was not continued |
| GHC 9.4.7 -O0 | decl | 100000 | 238.59 | 2469 | 2000-5000: 1.09; 5000-10000: 1.03; 10000-20000: 0.98; 20000-50000: 1.07; 50000-100000: 1.05 | done |
| GHC 9.4.7 -O0 | fn-live | 50000 | 300.31 | 1477 | 2000-5000: 1.17; 5000-10000: 1.25; 10000-20000: 1.48; 20000-50000: 1.63 | stopped after 50000: 361.06 s > 300 s |
| GHC 9.4.7 -O0 | ofint-live | 20000 | 332.50 | 912 | 2000-5000: 1.39; 5000-10000: 1.55; 10000-20000: 1.68 | stopped after 20000: 425.67 s > 300 s |
| GHC 9.4.7 -O0 | eq-live | 100000 | 208.39 | 2192 | 2000-5000: 1.06; 5000-10000: 1.02; 10000-20000: 1.03; 20000-50000: 1.06; 50000-100000: 1.10 | done |
| GHC 9.4.7 -O0 | pair-live | 10000 | 223.24 | 739 | 2000-5000: 1.51; 5000-10000: 1.70 | stopped before 20000: 242.88 s at 10000 predicts over 600 s |
| GHC 9.4.7 -O0 | fnderiv-live | 50000 | 407.45 | 2650 | 2000-5000: 1.11; 5000-10000: 1.17; 10000-20000: 1.29; 20000-50000: 1.45 | stopped after 50000: 424.53 s > 300 s |
| GHC 9.4.7 -O1 | decl | 50000 | 292.77 | 1600 | 2000-5000: 1.11; 5000-10000: 1.15; 10000-20000: 1.17; 20000-50000: 1.35 | stopped after 50000: 324.46 s > 300 s |
| GHC 9.4.7 -O1 | fn-live | 10000 | 118.74 | 656 | 2000-5000: 1.23; 5000-10000: 1.36 | stopped before 20000: 159.54 s at 10000 predicts over 600 s |
| GHC 9.4.7 -O1 | ofint-live | 10000 | 194.51 | 583 | 2000-5000: 1.28; 5000-10000: 1.44 | stopped before 20000: 243.71 s at 10000 predicts over 600 s |
| GHC 9.4.7 -O1 | eq-live | 20000 | 98.58 | 861 | 2000-5000: 1.13; 5000-10000: 1.13; 10000-20000: 1.18 | stopped before 50000: 111.48 s at 20000 predicts over 600 s |
| GHC 9.4.7 -O1 | pair-live | 10000 | 244.10 | 796 | 2000-5000: 1.46; 5000-10000: 1.64 | stopped before 20000: 260.36 s at 10000 predicts over 600 s |
| GHC 9.4.7 -O1 | fnderiv-live | 10000 | 233.98 | 743 | 2000-5000: 1.25; 5000-10000: 1.38 | stopped before 20000: 243.73 s at 10000 predicts over 600 s |

Read by shape [counted; seconds timed, load 21-37; Rune's from E1, wall seconds, load 20-31]:

- **The declaration.** Linear in OCaml 4.14.1 (exponent 1.00-1.06 from 5,000; 4.0 s at 50,000), in SML/NJ 110.79 once
  its top level prints nothing (smlnjq, 1.09-1.13 from 20,000; 3.6 s at 100,000) and in GHC 9.4.7 at -O0 (0.98-1.07
  from 5,000; 2.4 ms a constructor, 239 s at 100,000 and 2.5 GB); superlinear in GHC at -O1 (1.11-1.35; 293 s at
  50,000). Quadratic in MLton 20210117 (1.93-1.97; 194 s at 100,000), SML/NJ as `use` prints it (1.88), Poly/ML 5.7.1
  (2.17; 166 s at 10,000, past 600 s at 20,000) and MLKit 4.7.25 (1.82; 251 s at 20,000). Moscow ML 2.10.1 refuses
  more than 249 constructors. OCaml stops at 100,000 on its stack, not its time (below). Rune (E1, P1, wall seconds)
  takes 28 s at 20,000 and 390 s at 50,000.
- **A match of N arms (`fn`).** Quadratic everywhere measured: MLton 20210117 1.90 (234 s at 50,000), SML/NJ 110.79
  2.03 (97-108 s at 20,000, past 600 s at 50,000), Poly/ML 5.7.1 2.11 (191 s at 10,000), MLKit 4.7.25 1.89 (248 s at
  20,000), OCaml 4.14.1 1.94-2.01 (21 s at 10,000, 112 s at 20,000), GHC 9.4.7 near linear to 10,000 and then not
  (-O0: 1.17-1.25, then 1.48 and 1.63; 300 s at 50,000; -O1 1.36 at 10,000, 119 s). Rune (E1) takes 217 s at 20,000.
- **Integer constants (`ofint`: the inverse, then `fn`).** Quadratic everywhere: MLton 20210117 1.85 (128 s and 8.1 GB
  at 10,000), SML/NJ 110.79 2.09 (154 s at 20,000), Poly/ML 5.7.1 (131 s at 2,000), MLKit 4.7.25 1.89 (248 s at
  20,000), OCaml 4.14.1 1.98 (114 s at 10,000), GHC 9.4.7 1.68 at -O0 (333 s at 20,000) and 1.44 at -O1 (195 s at
  10,000). Rune (E1) takes 22 s at 2,000.
- **Equality (`eq`).** Linear where equality is no code per type or is derived by tags: OCaml 4.14.1's polymorphic `=`
  (0.97-1.13 from 5,000; 3.0 s at 50,000), SML/NJ 110.79 (1.15; 5.5 s at 100,000), GHC 9.4.7's derived Eq (1.02-1.10
  at -O0 to 100,000, 208 s; 1.13-1.18 at -O1). Quadratic where the declaration is (MLton 20210117 1.93, 198 s at
  100,000; Poly/ML 5.7.1 1.81-2.16, 486 s and 4.8 GB at 20,000; MLKit 4.7.25 1.76-1.97, 297 s at 20,000). Rune (E1)
  takes 343 s at 50,000.
- **Two columns (`pair`: N rows of two constructor patterns and a catch-all).** The hardest shape for MLton, MLKit,
  OCaml and GHC (Poly/ML's hardest is `ofint`; SML/NJ's `ofint` and `fn`): MLton 20210117 2.26 between 1,000 and 2,000
  (204 s at 2,000), Poly/ML 5.7.1 2.80 between 2,000 and 5,000 and 0.62 to 10,000 (106 s at 5,000, 158 s at 10,000;
  its instruction counts vary by up to 14% between runs, its parallel collector [inferred]), OCaml 4.14.1 1.97 then
  2.11 (30 s and 1.9 GB at 2,000; at 5,000 it passed the 8 GB cap, and with a 16 GB cap through `mem.sh` took 323 s
  and 12.8 GB: `raw/ocaml-pair-5000-16G.out`), MLKit 4.7.25 1.88 (160 s at 5,000), GHC 9.4.7 1.70 at -O0 (223 s at
  10,000) and 1.46-1.64 at -O1 (244 s at 10,000), SML/NJ 110.79 2.00 (132 s at 20,000). Rune (E1) takes 6.3 s at 2,000
  and 53 s at 5,000.
- **Derived instances (GHC 9.4.7: `fn` with `deriving (Eq, Ord, Enum, Show)`).** Near linear to 20,000 and then not:
  1.11-1.29 at -O0 to 20,000 (88 s), 1.45 to 50,000 (407 s); 1.21-1.38 at -O1 (234 s at 10,000). GHC derives Eq, Ord
  and Enum of an enumeration by tags (below); rhc, the same program's nearest kin, is quadratic and stops at
  1,000-2,000 (E5).

So no SML implementation, and neither OCaml nor GHC, compiles a match of 100,000 arms in seconds on this machine
[timed, load 21-37]; two compile a declaration of 100,000 constructors in a few seconds (OCaml with a larger stack,
SML/NJ without printing). D1's target is past the state of the art for matches, not for declarations.

**Result: the repository's newer hosts change no conclusion.** The system's MLton, SML/NJ and Poly/ML are older than
the ones the Makefile builds Rune with (`~/.local/rune-hosts`, `Makefile:259-267`: MLton 20241230,
SML/NJ 110.99.9 as `smlnj-legacy`, Poly/ML 5.9.2). `decl` and `fn` live on those, at N = 10, 2,000, 5,000,
10,000 and 20,000 (the same scripts, compilers `mlton2`, `smlnj2`, `smlnjq2`, `poly2` in the table) [counted; seconds
timed, load 21-31]:

- **MLton 20241230** is quadratic as 20210117 is: `decl` 1.92 between 10,000 and 20,000 (20210117: 1.90), `fn` 1.83
  (1.84), with the same counts within 4% (`decl` at 20,000: 1.15e10 instructions against 1.11e10).
- **SML/NJ 110.99.9 (64-bit)**: the declaration is near linear to 20,000 once the top level prints nothing (quiet
  1.16 between 10,000 and 20,000; printing 1.61); `fn` is quadratic (2.08; 67 s at 20,000, where 110.79 took 97 s).
- **Poly/ML 5.9.2** is quadratic as 5.7.1 is, and on `fn` worse: `decl` 2.27 between 5,000 and 10,000 (5.7.1: 2.17),
  `fn` 2.58 (2.11), 230 s at 10,000 (191 s); `decl` at 20,000 passed the 600 s timeout, as 5.7.1's did.


**Result: why, read in their sources.** Each compiler's superlinear term where a number surprised, read in the
reference sources (which are newer than the installed hosts: MLton 20241230 against 20210117, SML/NJ 110.99.9's
legacy tree and the dev tree against 110.79, Poly/ML's git tree against 5.7.1, GHC 9.14 against 9.4.7, OCaml 4.14.4
against 4.14.1; the algorithms cited are old enough to be in the installed ones [inferred]) [read]:

- **MLton (20210117 measured; 20241230 sources), the declaration.** The syntax check of a `datatype` compares every
  constructor with every one before it: `reportDuplicates`
  (`/home/ruud/reference/mlton/mlton/ast/ast-atoms.fun:184-208`, a loop over the prefix for each element) on all the
  declaration's constructors (`:458-464`): N^2/2 comparisons, as Rune's `lib/compiler/elab/elaborate.sml:2057` does.
  `-verbose 2` puts the time in `parseAndElaborate` (12.9 s of 15.2 s at 20,000, `prof/mlton-verbose-decl-20000.txt`)
  [timed, load 28].
- **MLton, the match.** The match compiler groups a column's rows by constructor by inserting each row into a list
  of the groups found so far (`/home/ruud/reference/mlton/mlton/match-compile/match-compile.fun:913-924`), and finds
  the constructors no arm names by `Vector.exists` over the groups for each constructor (`:976-986`); constants the
  same way (`:803-816`): N^2/2 steps each. `-verbose 2` on `fn` at 20,000 puts 23.1 s in `defunctorize`, where
  the match compiler runs, 10.6 s in `parseAndElaborate` and 0.3 s in the amd64 code generator
  (`prof/mlton-verbose-fn-live-20000.txt`) [timed, load 24]. (That code generator sorts a jump table's cases by
  insertion, `/home/ruud/reference/mlton/mlton/codegen/amd64-codegen/amd64-generate-transfers.fun:1991-1994`,
  quadratic on ascending input; it did not show here.)
- **SML/NJ (110.79 measured; 110.99.9 legacy and dev sources).** Its top level prints every binding, the datatype with
  its N constructors too: `use` of the bare declaration grows with an exponent of 1.88 between 50,000 and 100,000, the
  same program inside a structure with `Control.Print.signatures := 0` (smlnjq) 1.13. Its match compiler is
  superlinear: `Stats.summary` puts 0.35 s, 2.11 s and 15.1 s in `matchcomp` at 2,000, 5,000 and 10,000 arms, and
  0.51, 1.86 and 6.75 s in MLRISC's register allocator (`prof/smlnj-stats-fn-live-*.txt`) [timed, load 30]. The legacy
  match compiler keeps sets of rules as sorted lists and intersects them for every case of every decision
  (`/home/ruud/reference/smlnj-legacy/base/compiler/FLINT/trans/matchcomp.sml:539-566`; `member` by
  `SortedList.member`, `:64`).
- **Poly/ML 5.7.1 (git sources).** Its profiler (`PolyML.Profiling.profile ProfileTime`) puts the declaration's time
  in the code made for it, spread over several quadratic sites whose samples grow 4.5 to 8.5 times from 2,000 to 5,000
  constructors (2.5 times N; `prof/poly-prof-decl-*.out`) [timed, load 25-33]; on `ofint` at 1,000 the x86 code
  emitter (`X86OUTPUTCODE.generateCode`, 1,570 of 7,367 samples) and register allocation lead
  (`prof/poly-prof-ofint-live-1000.out`). The declaration's: `IntSet.mergeLists` (279 to 1,530; sets of registers as
  sorted lists, `/home/ruud/reference/polyml/mlsource/MLCompiler/CodeTree/IntSet.sml:60-100`), `addToClosure` (112 to
  504; a `List.find` over the closure built so far for each item added,
  `/home/ruud/reference/polyml/mlsource/MLCompiler/CodeTree/CodetreeFunctions.ML:479-483`), the top level's
  `printAndEnter` ordering (27 to 188), `noDuplicates` (18 to 135) and `searchList` (13 to 111).
- **MLKit 4.7.25.** Its phase timings (`-timings`) account for 0.33 s of 7.9 s at 2,000 constructors
  (`prof/mlkit-timings-decl-2000.txt`); a profile is a third collector (`evacuate` 23%) and the rest code without
  names (`prof/mlkit-perf-decl-2000.txt`): not attributed [timed, load 28].
- **Moscow ML 2.10.1** refuses a datatype of more than 249 constructors ("Implementation restriction",
  `mosml-ver-2.10.1/src/compiler/Elab.sml:1877-1881` in `~/.local/rune-hosts/src/mosml-2.10.1.tar.gz`; `maxBlockTag`,
  from its block tags) and checks duplicates against every later constructor
  (`mosml-ver-2.10.1/src/compiler/Elab.sml:1869-1874`).
- **OCaml (4.14.1 measured; 4.14.4 sources), the declaration** is linear, but `ocamlopt` dies of `Stack overflow` at
  100,000 constructors: the description of the constructors recurses once per constructor without a tail call
  (`/home/ruud/reference/ocaml4/typing/datarepr.ml:101-119`; the backtrace names `datarepr.ml` line 99 of 4.14.1).
  With `ulimit -s unlimited` it compiles in 10.4e9 instructions, 2.13 times 50,000's (gross; 2.17 net)
  (`raw/ocaml-decl-100000-unlimited.txt`) [counted]. **OCaml, the match** is quadratic: `-dtimings` puts 2.7 s and
  11.5 s in typing and 1.7 s and 6.3 s in translation at 5,000 and 10,000 arms (`prof/ocaml-dtimings-fn-live-*.txt`)
  [timed, load 26-30]. In typing, the redundancy check reverses and filters every earlier clause for each clause
  (`/home/ruud/reference/ocaml4/typing/parmatch.ml:2064-2075`, `check_unused`); in translation, the match compiler
  groups rows by a `List.find_opt` over the groups found so far
  (`/home/ruud/reference/ocaml4/lambda/matching.ml:1671-1682`), and the switch compiler clusters the cases by a
  dynamic programme over every pair of intervals (`/home/ruud/reference/ocaml4/lambda/switch.ml:743-760`): N^2/2 each.
- **GHC (9.4.7 measured; 9.14 sources).** `-ddump-timings` on `fnderiv` (2,000 and 5,000) puts most of the time in
  code generation at -O0 (6.7 s of 9.7 s at 2,000), and at -O1 splits it between the simplifier and code generation
  (14.7 s and 12.6 s of 31.6 s at 2,000; 42.6 s and 51.1 s of 105.5 s at 5,000) [timed, load 25-33]; code generation
  allocates linearly at -O0 (1.98e9 to 4.91e9, 2.48 times for 2.5 times N) and superlinearly at -O1 (3.57e9 to
  12.8e9); the desugarer, where the pattern-match checker runs, allocates 0.26e9 then 1.43e9 (5.5 times: quadratic)
  (`prof/ghc-timings-fnderiv-live-*.txt`; GHC's allocation counts are its own and deterministic) [counted].
  GHC derives Eq, Ord and Enum of an enumeration in constant size, by comparing constructor tags (`dataToTag#`) and
  indexing a table of constructors (`tag2con`): `/home/ruud/reference/ghc/compiler/GHC/Tc/Deriv/Generate.hs:257-260`
  (Eq), `:455-462` (Ord), `:620-640` (Enum); Show and Read stay a clause per constructor.

**Result: dispatch at run time** [read]:

| Compiler | Constructors, dense | Constructors, sparse (with a default) | Integer constants |
|---|---|---|---|
| MLton (amd64) | jump table when at least 8 cases and their range under twice their number | linear chain of compare-and-branch | the same (`Cases.Word`) |
| SML/NJ | `SWITCH` (jump table) on dense chunks of at least 4, binary search between chunks | the same | the same; strings by equality tests |
| Poly/ML | indexed case (jump table) when more than 4 | the same (the range is known) | jump table when more than 7 and at least a third dense, else conditionals |
| MLKit | binary search with jump tables for dense groups | the same | the same |
| Moscow ML | `SWITCH` jump table on the tag | the same | dense segments (span under 255 and 4 times their points) in a balanced binary tree of intervals |
| OCaml | jump tables and binary decisions from interval clusters (Kannan and Proebsting's correction to Bernstein) | the same | the same; strings by a binary search on machine words |
| GHC | jump tables for regions with holes of at most 7 and more than 5 entries, a balanced binary tree between | the same | the same |

Sources: MLton `/home/ruud/reference/mlton/mlton/codegen/amd64-codegen/amd64-generate-transfers.fun:1983-2001` (table)
and `:892-940` (chain); SML/NJ `/home/ruud/reference/smlnj/compiler/CPS/convert/switch.sml:48` (`switchLimit = 4`),
`:79-115` (`groupCases`), `:117-201` (`taggedNumSwitch`, binary search between chunks in `switch'`), `:282-327`
(`dataconSwitch`); Poly/ML
`/home/ruud/reference/polyml/mlsource/MLCompiler/CodeTree/CodetreeStaticLinkAndCases.ML:322-346`; MLKit
`/home/ruud/reference/mlkit/src/Compiler/Backend/X64/CodeGenUtilX64.sml:654-682` (`JumpTables.binary_search_new`;
`jump_tables` is the constant `true`, `/home/ruud/reference/mlkit/src/Compiler/Backend/CodeGenUtil.sml:152`); Moscow
ML `mosml-ver-2.10.1/src/compiler/Back.sml:157` (`Kswitch`), `:195-215`, `:774-797` (`compDecision`), in
`~/.local/rune-hosts/src/mosml-2.10.1.tar.gz`; OCaml `/home/ruud/reference/ocaml4/lambda/switch.ml:722-760`; GHC
`/home/ruud/reference/ghc/compiler/GHC/Cmm/Switch.hs:64-75` (the constants), `:321-341` (`createSwitchPlan`).

**What broke.** Nothing miscompiled: every program that compiled printed its line [counted]. Limits met, none a bug of
ours: Moscow ML's 249 constructors (an implementation restriction it states); OCaml's stack at 100,000 constructors
(`Stack overflow` in `datarepr.ml` under the default 8 MiB stack, `raw/ocaml-decl-100000-unlimited.txt`); OCaml
also allows at most 246 constructors with arguments (`/home/ruud/reference/ocaml4/typing/typedecl.ml:383-386`;
`max_tag = 245`, `/home/ruud/reference/ocaml4/utils/config.mlp:116`) [read], so `args` and `mixed` are not OCaml
programs past that (not run). SML/NJ 110.79 is a 32-bit build; nothing reached its address space [counted: peak RSS
at most 223 MB].

**What it means.**

- **D1 (the target).** On matches, every implementation measured is quadratic, and none compiles a match of
  100,000 arms in seconds; on declarations, OCaml and SML/NJ are linear and do 100,000 in a few seconds, GHC is linear
  at -O0 with a large constant, MLton, Poly/ML and MLKit are quadratic. So "100,000 constructors and arms in seconds" is
  ahead of every SML compiler and of OCaml and GHC on matches: an ambitious target, not an unreasonable one, since
  every quadratic cost read in their sources is the same kind as Rune's (a list searched for each element: duplicate
  checks, grouping rows by constructor, sets as lists, insertion sorts) and has a linear form. The evidence favours
  keeping the target, measured by counts (E1, D1's B), and not citing the other compilers as a ceiling [inferred].
- **M4 (MatchComp's split).** OCaml and MLton group rows by constructor into one switch per column, as Rune's
  MatchComp does, and still pay N^2 in the grouping (a list of groups searched per row): the shape is right, the
  grouping must be a table. Two columns are the worst case for MLton, MLKit, OCaml and GHC (MLton 2.26; OCaml 2.11 and
  12.8 GB at 5,000; MLKit 1.88): each of the first column's N groups then pays for its second column in proportion to
  N (in MLton, the constructors no arm names are listed per case,
  `/home/ruud/reference/mlton/mlton/match-compile/match-compile.fun:976-986`) [read for MLton, inferred for the
  others], so a two-column shape belongs in M1's guard beside the one-column ones. GHC derives Eq, Ord and Enum on
  enumerations in constant size by tags, which no SML compiler needs (SML's `=` is built in) but rhc does (E5).
- **D4 and D5 (dispatch at run time).** Every implementation but MLton's amd64 back end compiles a sparse switch of
  constructors to a jump table: a binary search over dense tables in SML/NJ, MLKit, OCaml and GHC; one table over the
  whole tag range in Moscow ML and Poly/ML. Integers go to a binary search over dense tables (SML/NJ, MLKit, OCaml,
  GHC; Moscow ML a tree of dense segments), except Poly/ML's sparse integers, which become conditionals; MLton's falls
  back to a linear chain of compares. Rune's Lower falls back to a linear IfTag chain on sparse tags and never makes a
  switch of integer constants (*Where we are*, `lib/compiler/backend/lower.sml:704-736`; E3). The evidence favours a
  binary search over dense chunks (D5's B for tags; for integers D4's C, of which the recommended B is the halving
  half), the common design, with Kannan and Proebsting's clustering (OCaml) or GHC's simpler hole-splitting as the two
  worked examples [read].

**What would have flipped it.** One SML compiler linear on matches to 100,000 would have made D1's target the state
of the art and pointed at its design; none is [timed]. A compiler that kept a sparse switch a linear chain by choice
(MLton alone does, and only in one back end) would have argued against D5.

**Not established.** The system hosts measured are older than the sources read; each cited algorithm is old enough
to be in the measured versions too [inferred], not checked line by line. The repository's newer MLton, SML/NJ and
Poly/ML were measured only on `decl` and `fn` to 20,000. MLKit's quadratic declaration is not
attributed (its time is outside its phase timings, a third of it in its collector). GHC's desugarer's quadratic term
is placed in the phase, not the function. Times are under a load of 21-37 on 16 CPUs and are indications; the
instruction counts are machine instructions of whole process trees, not comparable across compilers or with Rune's
bytecode counts. Moscow ML was measured only to its limit (249). LLVM and C back ends (MLton's, GHC's) were not
measured.

### E5. rhc, before and after

**Question.** Does rhc, which shares Mid and the back end with Rune (`rhc.build` uses `lib/compiler/mid.build`), meet
the same walls on many constructors and many arms; which of its costs are its own front end's (another campaign's:
reported, not fixed) and which the shared passes' (this roadmap's); is the exploration's list of front-end sites right;
and what do the shared fixes buy it? **Settles:** the appendix for the haskell2010 agent; what M11 must show for rhc;
evidence for D2 and D3 from a second front end.

**How.** Agent R, tree `.worktrees/ba-r`, which holds one measurement-only edit outside rhc's front end:
`pass-instructions.patch` (`lib/compiler/util/pass.sml`: with `PASS_INSTRUCTIONS` set, each `--pass-stats` line also
gives the stage's bytecode instructions and bytes allocated). rhc built from it by `bin/rune --build rhc.build` (no
make, so rhc's identity and ba-base's snapshot layer stay valid); it writes byte-identical bytecode to ba-base's
`bin/rhc` (six shapes at N = 40, -O1 and -O2) and counts within about 2,000 instructions of it (2,015 on `fn` at 500)
[counted]. Programs from `results/gen/gen-adt.py SHAPE N live --lang haskell` (agent R added the Haskell output):
`decl` with no deriving, with each of Eq, Ord, Enum, Bounded, Show, Read, Ix alone (with the superclasses the Report
needs) and with all seven; `fn` (N clauses), `case` (one case of N arms), `record` (a field shared by all
constructors, its selector and an update), `pair` (two columns), `ofint` (integer literals), `list` (a list literal of
every constructor). N = 10, 500, 1,000, 2,000, 5,000, 10,000, 20,000; `--no-store` unless said; under `timeout 600`,
`--heap-limit 6000000000`, `runevm --count`, pinned (`rhc-one.sh`, `rhc-series.sh`; raw `raw/rhc.tsv`, `raw/stats/`,
`raw/series.log`; `summarize.py` makes `stages.tsv` and `growth.tsv`). The front end is `startup` (everything before
`desugar`: reading, renaming, types, classes, deriving), `desugar`, CoreLint (between `desugar` and `coretomid`, in no
stage: the remainder, GAP) and `coretomid`; the shared part is `mid` (Mid's reader) and every pass after. Growth is
net of the N = 10 compile. Profiles: `perf record` of `runevm --jit-perf-map` (`perf-one.sh`, `perf/`), shares for
attribution only.

**Result: rhc is quadratic on every program that matches on many constructors, and stops early.** At -O1, per program
at the largest N measured (for `list`, 1,000; it ran to 5,000): instructions / bytes allocated of the compile and of
each stage, and the processor seconds (user + system) of `coretomid` and `simplify`; the compile's wall time and the
1-minute load beside its total (`table-app-O1.md`, made by `apptable.py` from `stages.tsv`):

| Program | N | total (wall s, load) | startup | desugar | CoreLint (GAP) | coretomid | simplify | lower | registers |
|---|---:|---|---|---|---|---|---|---|---|
| decl | 20,000 | 3.6e9 / 1.3e9 (11.48 s, 26.92) | 4.7e8 / 7.5e8 | 1.8e8 / 2.5e8 | 2e7 / 2.8e7 | 2.8e9 / 6.6e7 / 3.2 s | 8.8e6 / 1.6e7 / 0.1 s | 6.9e6 / 1.1e7 | 4.1e6 / 7.9e6 |
| decl, deriving Bounded | 20,000 | 3.6e9 / 1.3e9 (9.98 s, 38.88) | 4.8e8 / 7.6e8 | 1.8e8 / 2.5e8 | 2.1e7 / 3e7 | 2.8e9 / 6.6e7 / 3.3 s | 8.8e6 / 1.6e7 / 0.1 s | 1.3e7 / 2.5e7 | 4.1e6 / 8e6 |
| decl, deriving Eq | 2,000 | 4.2e9 / 2.9e10 (108.46 s, 28.49) | 7.4e7 / 1.9e8 | 2e8 / 3.6e8 | 3.3e8 / 6.1e8 | 1e8 / 2.3e10 / 60.4 s | 2.7e9 / 3.5e9 / 20.5 s | 5.4e8 / 1.4e9 | 2.7e7 / 5.6e7 |
| decl, deriving Ord | 1,000 | 8.2e9 / 4.8e10 (185.55 s, 28.49) | 5.6e7 / 1.5e8 | 1.7e8 / 2.7e8 | 2.6e8 / 4.8e8 | 7.3e7 / 3.6e10 / 88.4 s | 6.8e9 / 8.8e9 / 53.0 s | 4.4e8 / 1.1e9 | 4.3e7 / 8.9e7 |
| decl, deriving Enum | 2,000 | 8.8e9 / 4.8e10 (270.16 s, 26.93) | 7.9e7 / 2e8 | 2.3e8 / 2.9e8 | 1.8e8 / 3.3e8 | 7.8e7 / 3.6e10 / 108.3 s | 6.9e9 / 8.9e9 / 54.5 s | 9.4e8 / 2.4e9 | 4.2e7 / 8.5e7 |
| decl, deriving Show | 2,000 | 3.7e9 / 4.7e10 (182.41 s, 33.98) | 8.7e7 / 1.9e8 | 1.5e8 / 2.7e8 | 1.8e8 / 3.3e8 | 8e7 / 4.2e10 / 120.2 s | 2.5e9 / 3.3e9 / 25.3 s | 3.1e8 / 7.5e8 | 4.2e7 / 7.8e7 |
| decl, deriving Read | 1,000 | 3.9e9 / 6.2e10 (225.07 s, 23.59) | 5.8e7 / 1.2e8 | 2.6e8 / 2.3e8 | 8.1e7 / 1.2e8 | 1.5e9 / 5.9e10 / 148.4 s | 8.5e8 / 1.1e9 / 8.7 s | 2.1e8 / 4e8 | 1e8 / 2e8 |
| decl, deriving Ix | 1,000 | 2e10 / 1.1e11 (421.71 s, 32.55) | 9.4e7 / 2.2e8 | 4e8 / 6.3e8 | 7.1e8 / 1.3e9 | 2.6e8 / 7.9e10 / 233.9 s | 1.6e10 / 2.1e10 / 118.3 s | 1.3e9 / 3.1e9 | 1.3e8 / 2.7e8 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix | 500 | 7.9e9 / 5e10 (164.50 s, 32.55) | 7.8e7 / 1.7e8 | 2.8e8 / 3.6e8 | 2.7e8 / 4.8e8 | 4.9e8 / 4e10 / 100.4 s | 4.9e9 / 6.4e9 / 32.4 s | 5.7e8 / 1.3e9 | 1.4e8 / 2.7e8 |
| fn | 2,000 | 5.5e9 / 2.6e10 (97.97 s, 24.74) | 7.5e7 / 1.8e8 | 1.3e8 / 2.1e8 | 1.7e8 / 3.2e8 | 7.1e7 / 1.8e10 / 41.9 s | 4.5e9 / 5.8e9 / 36.1 s | 2.9e8 / 7.1e8 | 2.8e7 / 5.2e7 |
| case | 2,000 | 5.4e9 / 2.6e10 (112.74 s, 26.07) | 5.9e7 / 1.3e8 | 1.1e8 / 1.6e8 | 1.7e8 / 3.2e8 | 7.1e7 / 1.8e10 / 59.9 s | 4.5e9 / 5.8e9 / 37.1 s | 2.9e8 / 7.1e8 | 2.8e7 / 5.2e7 |
| pair | 2,000 | 4.2e9 / 2.9e10 (120.14 s, 24.39) | 8.2e7 / 2e8 | 1.9e8 / 3.1e8 | 3.3e8 / 6.1e8 | 1e8 / 2.3e10 / 57.2 s | 2.7e9 / 3.5e9 / 22.6 s | 5.4e8 / 1.4e9 | 2.7e7 / 5.6e7 |
| ofint | 2,000 | 1.2e10 / 5.6e10 (234.89 s, 26.34) | 1e8 / 2.6e8 | 2.2e8 / 2.9e8 | 1.9e8 / 3.4e8 | 8.1e7 / 3.9e10 / 109.4 s | 9.9e9 / 1.3e10 / 81.5 s | 9.5e8 / 2.4e9 | 5e7 / 9.7e7 |
| list | 1,000 | 3.9e8 / 4.6e9 (9.64 s, 24.94) | 3.1e7 / 9.2e7 | 5.2e7 / 4.4e7 | 8.6e6 / 1.4e7 | 9.5e7 / 4.1e9 / 7.0 s | 1.2e7 / 2.3e7 / 0.1 s | 8.2e7 / 1.9e8 | 1.1e7 / 2e7 |
| record | 20,000 | 1.1e11 / 1.6e11 (527.41 s, 24.04) | 6.6e9 / 2e10 | 9e9 / 8e8 | 1.2e10 / 1.5e8 | 2.9e9 / 3.2e8 / 4.3 s | 5.9e7 / 9.6e7 / 0.5 s | 2.6e10 / 3.9e10 | 5.2e10 / 1e11 |

(`pair` and `decl deriving Eq` have the same shape, N two-column clauses and a catch-all, and count within a few
percent of each other; so do `fn` and `case`.) Growth between the pairs shown, net of the N = 10 compile
(`table-grow-O1.md`, from `growth.tsv`, which has every pair) [counted]:

| Program (N1-N2) | startup | desugar | CoreLint | coretomid | simplify | lower | registers | coretomid bytes |
|---|---|---|---|---|---|---|---|---|
| decl (10,000-20,000) | 1.08 | 1.09 | 1.09 | **1.99** | (fixed) | 1.00 | (fixed) | 1.06 |
| decl, deriving Eq (1,000-2,000) | 1.21 | **1.75** | **1.92** | **1.81** | **2.00** | **1.90** | 1.01 | **2.01** |
| decl, deriving Ord (500-1,000) | 1.17 | **1.66** | **1.85** | **1.64** | **2.00** | **1.81** | 1.02 | **2.00** |
| decl, deriving Enum (1,000-2,000) | 1.20 | **1.67** | **1.80** | **1.69** | **2.00** | **1.91** | 1.02 | **2.01** |
| decl, deriving Show (1,000-2,000) | 1.18 | **1.63** | **1.83** | **1.67** | **1.99** | **1.75** | 1.03 | **2.00** |
| decl, deriving Read (500-1,000) | 1.06 | 1.31 | 1.05 | **1.93** | **1.89** | 1.28 | 1.05 | **1.99** |
| decl, deriving Ix (500-1,000) | 1.12 | **1.61** | **1.83** | **1.72** | **2.00** | **1.79** | 1.03 | **2.01** |
| fn (1,000-2,000) | 1.21 | **1.67** | **1.88** | **1.79** | **2.00** | **1.83** | 1.02 | **2.01** |
| case (1,000-2,000) | 1.08 | **1.63** | **1.88** | **1.79** | **2.00** | **1.83** | 1.02 | **2.01** |
| pair (1,000-2,000) | 1.20 | **1.74** | **1.92** | **1.81** | **2.00** | **1.90** | 1.01 | **2.01** |
| ofint (1,000-2,000) | 1.26 | **1.67** | **1.79** | **1.65** | **2.00** | **1.89** | 1.02 | **2.01** |
| list (1,000-2,000) | 1.08 | 1.36 | 1.05 | **1.96** | 1.02 | **1.87** | 1.03 | **2.01** |
| record (5,000-10,000) | **1.80** | **1.86** | **1.98** | **1.93** | 1.00 | **1.99** | **2.00** | 1.01 |

`record` ran to 20,000 and `list` to 5,000; at their largest pairs [counted]: `record` (10,000-20,000) startup 1.88,
desugar 1.92, CoreLint 1.99, coretomid 1.96, simplify 1.00, lower 1.99, registers 2.00, coretomid bytes 1.02; `list`
(2,000-5,000) startup 1.09, desugar 1.51, CoreLint 1.06, coretomid 1.98, simplify 1.01, lower 1.94, registers 1.04,
coretomid bytes 2.01.

The declaration alone is quadratic too, but only through one line (below); the plain declaration of 20,000
constructors costs 3.6e9 instructions, 79% of them in `coretomid` [counted]. Rune, for comparison, compiles a `fn` of
1,000 arms in 0.77 s and of 20,000 in 217 s (E1, `results/E1/points.tsv`, the default -O1 path) [timed, load 20-28];
rhc needs 20-22 s for 1,000 arms and 98-113 s for 2,000, and its series stopped there (5,000 predicted past 600 s)
[timed, load 25-32].

**Result: two halves, each quadratic.** Instructions and bytes go to different places:

- **coretomid (rhc's) allocates in N^2**: its bytes grow with a net exponent of 1.99-2.01 on every match shape, and it
  is the largest allocation of every one (36.3 GB of 47.5 GB for Ord at 1,000; 79 GB of 107 GB for Ix) and the
  largest processor time (88 s of Ord's, 234 s of Ix's) [counted; timed]. Its instructions are small: the copying is
  the VM's string primitive, which an instruction count does not see.
- **simplify (ours) runs in N^2 instructions**: net exponent 2.00 on every match shape, the largest instruction count
  of every one (6.84e9 of 8.23e9 for Ord at 1,000; 1.64e10 of 2.03e10 for Ix) [counted]. `lower` is near quadratic
  (1.75-1.99; Read 1.28) and `registers` quadratic on the one -O1 shape that makes a true N-way switch (record, 2.00:
  5.2e10 instructions at 20,000, with `lower` 2.6e10); `mid` (Mid's reader) and the rest are linear.
- CoreLint (1.79-1.98), `desugar` (1.61-1.86) and `startup` (1.06-1.26; record 1.80) follow, smaller on the match
  shapes, as large on record (`growth.tsv`); Read's and list's are small but for coretomid (and Read's `simplify`, 1.89,
  list's `lower`, 1.87).

The exploration's root is right: at -O1 the Report's order makes every N-arm match N nested two-way cases, each behind
a suspension (`lib/language/haskell/match.sml:342-358`); coretomid's text then nests N deep, and Mid's Simplify meets
N nested functions (each suspension's code), each holding the rest of the match. That is not Rune's chain: Rune's
MatchComp groups a column into one switch and puts its rules in a chain of N joins
(`lib/compiler/core/matchcomp.sml:683`, the exploration), which Simplify's `placeJump` pays for. On rhc's chain the
profile names the census (`Mid.appAtomsOfRhs`), `Mid.weightOfExp` and `IntTable` (`perf/fn---2000-O1.txt`,
`perf/decl-Eq-2000-O1.txt`), and Simplify takes a weight or a census of each function's whole body
(`lib/compiler/core/simplify.sml:1546`, `size (#body f)` for every function of a `Fun`; `:1589`, `usesItself`;
`:1357`, the census of what a once-called function inlined to) [read]: N functions times the rest of the chain.

**Result: the exploration's list, site by site** (the appendix has each with its fix, under the appendix's number,
which the prose below uses; bare file names are under `lib/language/haskell/`):

| The exploration's site | Appendix site | Verdict | Evidence |
|---|---|---|---|
| coretomid's text by nested `^` (`coretomid.sml:1052-1061`, `:1097-1102`, `:491-492`, `:483`, `:496-497`, `:1320-1327`) | 1 | **Confirmed, the largest** | coretomid's bytes, net exponent 1.99-2.01 on every match shape [counted]; `:1320-1327` itself (one N-way case's arms) is linear: the cost is the nesting |
| list literals (`desugar.sml:304-313`), derived Read's `++` (`derive.sml:79-81`, `:275`), character chains (`coretomid.sml:1336-1340`) | 1 | Confirmed [read]; list measured | each nests an expression N deep, which site 1 copies at every level; `list`: coretomid's bytes 1.05e9, 4.13e9, 1.66e10 at 500, 1,000, 2,000 (exponent 2.00-2.01) [counted] |
| `caseCon` lists every constructor (`desugar_core.sml:493`), coverage `:504` | 5 | Confirmed | `desugar` exponent 1.61-1.86 on the match shapes and record (1.92 for `record` at 10,000-20,000) [counted]; read |
| `length cs` per case (`coretomid.sml:1302`) | 6 | Confirmed [read] | inside coretomid's instructions (1.6-1.9 on match shapes), not isolated |
| CoreLint `caseOf` (`corelint.sml:370`, `:375`, `:384`) | 4 | Confirmed | the GAP, exponent 1.79-1.98 (record 1.98 at 5,000-10,000) [counted] |
| `clauses @ [(f, r)]` (`infer.sml:780`; "`src/rhc/desugar.sml:79`") | 7 | Confirmed; **path wrong** | `fn` less `case` under `--typecheck-only`: 3.2e8, 1.24e9, 7.6e9 instructions at 10,000, 20,000, 50,000 (exponent 1.95, 1.98) [counted]; the second is `lib/language/haskell/desugar.sml:79`, as are the exploration's other `src/rhc/desugar.sml` lines |
| `coreunits.sml:65-66` `distinct` | 11 | Confirmed [read] | store mode: see the store, below |
| -O2: Sestoft (`match.sml:477`, `:529`, `:542`, `:493`/`:544`) and the Core simplifier's case-merge (`coresimplify_simp.sml:897`, `:901`, `:912`, `:436-439`; `coresimplify_base.sml:93`; `coresimplify_cheap.sml:85-91`) | 10 | Confirmed [read]; `:473` is not a site (a row's own fields) | -O2: `desugar` 1.86-2.02, Core passes 1.50-1.85 (below) [counted] |
| Interfaces: `modiface.sml:205` (`:139-145`), `src/rhc/iface.sml:104`, `:35-41`, `:106`, `src/rhc/driver.sml:488`, `modules.sml:165`, `:250`, `src/rhc/iface.sml:200` | 11 | Confirmed [read] | insertion sorts and filters per name; only with a store, explicit sub-lists or `--dump-iface` |
| Records: `infer.sml:1630`, `desugar.sml:1584`, `:682`, `:1571`, `:646`, `infer.sml:1035-1063` | 8 | Confirmed `:1630`, `:1584`, `:682`; `:1571` and `:646` linear for one shared field (quadratic in distinct fields) | record: `startup` 1.80, `desugar` 1.86, CoreLint 1.98 at 5,000-10,000 [counted] |
| Narrower: `rename.sml:461`, `infer.sml:438`, `coretomid.sml:508`, `coreunits.sml:74`, HsLint, `src/rhc/names.sml:173-182` | narrower | Confirmed [read] | not measured |
| Output: `match.sml:298-329`, `coreinterp.sml:359-376` | output | Confirmed [read] | run time |
| **New:** `length cs` per constructor (`coretomid.sml:382-384`) | 3 | **New site** | the plain declaration's only superlinear stage: coretomid instructions 1.99 (10,000-20,000), 79% of the compile at 20,000 [counted] |

Without Core to Mid (`--parse-only`, `--typecheck-only`, `--desugar-only`, to 50,000; `--desugar-only` to 20,000;
`split.txt`) [counted]: reading is linear (1.01-1.03; 2.7e8 instructions for 50,000 clauses); checking one `case` of N
arms is linear (1.08), a function of N clauses is not (1.61 between 10,000 and 20,000, 1.76 to 50,000): the
difference, 1.24e9 instructions and 4.8 GB at 20,000, 7.6e9 and 30 GB at 50,000, is the per-clause cost of checking
(`infer.sml:780` and its like). Desugaring with CoreLint is quadratic on both: `fn` 2.26e10 instructions and 43.8 GB
at 20,000 (net exponent 1.95), larger than the type checker's whole cost by twelve times. Checking a type that derives
all seven classes is quadratic too: 7.85e9 instructions at 20,000, 3.79e10 and 131 GB at 50,000 (1.72).

**Result: -O2.** At -O2 the picture changes where Sestoft's order and the Core simplifier's case-merge
(`coresimplify_simp.sml:888-902`) turn a chain into one case of N alternatives: `fn` at 2,000 takes 1.34e9
instructions and 2.0 GB (98 s at -O1: 5.47e9 and 25.7 GB; 5.1 s at -O2) [counted; timed, load 24-26], and at 5,000
6.79e9 and 9.8 GB (24 s). Between 2,000 and 5,000 coretomid's bytes, Mid's `simplify` and `lower` become linear
(net exponents 1.02, 1.00, 1.04); what stays quadratic is rhc's `desugar` (1.92: Sestoft's lists), `core-simplify`
(1.87: case-merge), CoreLint (1.97, now on one case of N alternatives), `core-cheap` (1.90) and `core-specialise`
(1.67), and on our side `registers` (1.99: the N-way switch, 1.68e9 instructions at 5,000) (`growth.tsv`) [counted].
Derived instances keep their chains even at -O2: `decl` with all seven classes at 1,000 takes 2.2e10 instructions
and 105.6 GB (coretomid 78 GB; Read's N-deep `++` and Ord's clauses), 490 s [counted; timed, load 25]. At -O2
(`table-app-O2.md`, `table-grow-O2.md`):

| Program | N | total (wall s, load) | startup | desugar | CoreLint (GAP) | Core passes | coretomid | simplify | lower | registers |
|---|---:|---|---|---|---|---|---|---|---|---|
| fn | 2,000 | 1.3e9 / 2e9 (5.09 s, 25.72) | 7.5e7 / 1.9e8 | 2.5e8 / 3e8 | 1.6e8 / 3e8 | 4.4e8 / 4.9e8 / 1.2 s | 3.8e7 / 3.7e7 / 0.2 s | 2.5e6 / 3.8e6 / 0.0 s | 8.5e6 / 1.3e7 | 2.7e8 / 5.2e8 |
| fn | 10,000 | 2.5e10 / 3.6e10 (100.77 s, 25.28) | 6.1e8 / 1.7e9 | 4.9e9 / 6.3e9 | 3.9e9 / 7.3e9 | 7.8e9 / 7.3e9 / 28.5 s | 7.5e8 / 1.5e8 / 0.8 s | 2.1e7 / 3.6e7 / 0.1 s | 4.3e7 / 6.4e7 | 6.7e9 / 1.3e10 |
| case | 10,000 | 2.4e10 / 3.4e10 (110.51 s, 23.87) | 2.9e8 / 4.6e8 | 4.6e9 / 5.1e9 | 3.9e9 / 7.3e9 | 7.8e9 / 7.3e9 / 31.0 s | 7.5e8 / 1.5e8 / 0.8 s | 2.1e7 / 3.6e7 / 0.1 s | 4.3e7 / 6.4e7 | 6.7e9 / 1.3e10 |
| pair | 5,000 | 5.3e10 / 8.3e10 (297.00 s, 27.55) | 2.4e8 / 5.9e8 | 3.4e10 / 5.1e10 | 2e9 / 3.6e9 | 2.7e9 / 2.3e9 / 11.7 s | 3.7e8 / 4.2e7 / 0.6 s | 6.1e6 / 1.2e7 / 0.1 s | 1.4e7 / 2.5e7 | 1.4e10 / 2.5e10 |
| ofint | 10,000 | 5.8e10 / 1.4e11 (508.67 s, 25.88) | 1e9 / 3e9 | 8e9 / 7.8e9 | 3.9e9 / 7.3e9 | 9.4e9 / 9.4e9 / 45.9 s | 7.7e8 / 5.2e10 / 206.0 s | 4e8 / 1.4e8 / 1.5 s | 3.2e9 / 8.1e9 | 3e10 / 5.5e10 |
| record | 10,000 | 3e10 / 4.3e10 (138.27 s, 25.48) | 1.8e9 / 5.3e9 | 2.4e9 / 4e8 | 3.1e9 / 7.3e7 | 2.1e9 / 1.6e9 / 4.9 s | 7.4e8 / 1.4e8 / 1.0 s | 2.6e7 / 4.2e7 / 0.3 s | 6.5e9 / 9.7e9 | 1.3e10 / 2.6e10 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix | 1,000 | 2.2e10 / 1.1e11 (490.18 s, 24.67) | 1.6e8 / 3.1e8 | 3.6e9 / 5.4e9 | 8.2e8 / 1.5e9 | 7.9e9 / 8.9e9 / 23.7 s | 2e9 / 7.8e10 / 275.4 s | 2.1e9 / 2.5e9 / 18.4 s | 3.3e8 / 6.7e8 | 3.9e9 / 6.6e9 |

| Program (N1-N2) | startup | desugar | CoreLint | CORE | coretomid | simplify | lower | registers | coretomid bytes |
|---|---|---|---|---|---|---|---|---|---|
| fn (2,000-5,000) | 1.32 | **1.92** | **1.97** | **1.78** | **1.82** | 1.00 | 1.04 | **1.99** | 1.02 |
| fn (5,000-10,000) | 1.47 | **1.96** | **1.99** | **1.85** | **1.90** | **2.05** | 1.09 | **1.99** | 0.75 |
| case (5,000-10,000) | 1.08 | **1.95** | **1.99** | **1.85** | **1.90** | **2.05** | 1.09 | **1.99** | 0.75 |
| pair (2,000-5,000) | 1.30 | **2.02** | **1.98** | **1.77** | **1.92** | 1.00 | 1.01 | **2.00** | 1.02 |
| ofint (5,000-10,000) | **1.56** | **1.94** | **1.98** | **1.63** | **1.87** | **5.29** | **1.98** | **2.00** | **3.18** |
| record (5,000-10,000) | **1.80** | **1.86** | **1.98** | **1.50** | **1.93** | 1.00 | **1.99** | **2.00** | 1.01 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix (500-1,000) | 1.12 | **1.90** | **1.82** | **1.52** | **1.88** | **2.15** | **1.50** | **1.96** | **2.01** |

`ofint` keeps a chain at -O2: the merged case of N integer literals becomes N nested `if`s in Core to Mid
(`coretomid.sml:1336-1340`), so `coretomid` allocates 52 GB at 10,000 (bytes 1.95-1.99 to 5,000, then 3.18), and
Mid, which has no switch on integers, hands Lower and Registers an N-deep chain (`registers` 3.0e10 instructions at
10,000, exponent 2.00); Mid's `simplify` there jumps from 1.1e7 to 4.0e8 instructions between 5,000 and 10,000
(E5's builds), which this study did not explain [counted].

(`simplify` at -O2 on `fn` and `case` is 2.1e7 instructions at 10,000: its exponent there means little.) This is the
strongest evidence for the appendix's site 2: the -O1 order's chain, not the number of constructors, is what costs
most, and -O2 already shows the shape to aim for [inferred].

**Result: the store.** With a store (`--store DIR`, a new one; `store`), then again into the same store (`store2`),
against `--no-store` (`full`), on `fn` [counted]:

| N | full: total | store: total / `desugar` stage | store2: total / `startup` / `desugar` |
|---:|---|---|---|
| 500 | 4.98e8 | 8.29e8 / 3.71e8 | 7.59e8 / 1.19e8 / 2.06e8 |
| 1,000 | 1.52e9 | 2.80e9 / 1.34e9 | 2.62e9 / 4.42e8 / 7.61e8 |
| 2,000 | 5.47e9 | 1.05e10 / 5.15e9 | 9.96e9 / 1.73e9 / 2.97e9 |

Keeping the unit (inside the `desugar` stage, which grows from 1.26e8 without a store to 5.15e9 at 2,000) adds 3.3e8,
1.28e9 and 5.03e9 instructions at 500, 1,000 and 2,000 (exponent 1.95, 1.98); taking it back from the store (`store2`)
adds 9.5e7, 4.0e8 and 1.65e9 to `startup` and 1.7e8, 7.0e8 and 2.84e9 to `desugar` at 500, 1,000 and 2,000
(2.02-2.08). The profile of the first names `Pickle.go` (the store's hash, `lib/compiler/util/pickle.sml:185-195`,
linear in what it hashes) at 6% and `RuneStringVectorFn.go` at 4% (`perf/fn---1000-O1-store.txt`): N^2 bytes hashed,
from the unit's text, index and fingerprints (`src/rhc/driver.sml:142`, `HsModIface.fingerprints`; `:784-790`, the
index hashed whole; `coreunits.sml:228-244`, whose `distinct` is the appendix's site 11) [inferred: not placed line by
line]. With a store, then, rhc's `fn` of 2,000 clauses costs twice what it costs without one, and so does compiling it
again from the store.

**After the shared fixes (E2's M prototypes).** rhc built by agent P from M-all2 (M-all's ten sites and M-simpfun,
which bounds the weight at `lib/compiler/core/simplify.sml:1546` and takes `usesItself`'s census at `:1589` only when
the function is called there; `results/E2/M-READY`, `M-all2.patch`) with `pass-instructions.patch`
(`results/E2/bin/rhcpm-fun-meas.rbc`), against rhc from ba-base's sources built the same way
(`results/E2/bin/rhcbase-meas.rbc`: P's build way counts 9-19% fewer instructions than this section's own build,
so before and after are both from P's builds). Both have rhc's identity, so ba-base's snapshot layer serves them. The
same `full` series, -O1 and -O2 (`rhc-after.sh`; raw `raw/rhc-after.tsv`, `raw/rhc-pbase.tsv`, `raw/stats-after/`,
`raw/stats-pbase/`, `raw/series-after.log`, `raw/series-pbase.log`; `summarize.py after`, `summarize.py pbase`,
`compare.py` makes `compare.tsv` and `compare.md`). Per program at the largest N both reached [counted; wall seconds
timed, with the load of each run]:

| Program | -O | N | total instr before / after | shared before / after | front before / after | wall s before / after (load) | after: coretomid's bytes of all | after: N pair | after's net exponents: total, front, shared; simplify, lower, registers |
|---|---|---:|---|---|---|---|---|---|---|
| case | 1 | 5,000 | 2.9e10 / 2.1e9 | 2.7e10 / 5.9e8 | 1.5e9 / 1.5e9 | 540.94 / 391.04 (25.97, 30.15) | 98% | 2,000-5,000 | 1.51, 1.77, 1.01; 1.00, 1.01, 1.02 |
| case | 2 | 20,000 | 7e10 / 5.2e10 | 1.9e10 / 6.1e8 | 5.1e10 / 5.1e10 | 141.57 / 230.48 (9.58, 18.04) | 0% | 10,000-20,000 | 1.90, 1.92, 0.47; 1.38, 1.12, 1.16 |
| decl | 1 | 20,000 | 3.6e9 / 3.6e9 | 1e8 / 1e8 | 3.5e9 / 3.5e9 | 4.18 / 5.28 (11.45, 23.98) | 6% | 10,000-20,000 | 1.77, 1.78, 1.06; (fixed), 1.00, (fixed) |
| decl, deriving Bounded | 1 | 20,000 | 3.6e9 / 3.6e9 | 1.1e8 / 1e8 | 3.5e9 / 3.5e9 | 4.37 / 6.16 (7.39, 12.55) | 6% | 10,000-20,000 | 1.77, 1.78, 1.06; (fixed), 1.00, (fixed) |
| decl, deriving Enum | 1 | 2,000 | 7.8e9 / 9.1e8 | 7.3e9 / 4.5e8 | 4.6e8 / 4.6e8 | 87.74 / 83.72 (8.17, 20.44) | 97% | 2,000-5,000 | 1.45, 1.75, 1.01; 1.00, 1.02, 1.02 |
| decl, deriving Eq | 1 | 5,000 | 2e10 / 3.4e9 | 1.8e10 / 6.5e8 | 2.8e9 / 2.8e9 | 403.00 / 429.99 (18.61, 26.54) | 97% | 2,000-5,000 | 1.65, 1.85, 1.01; 1.00, 1.02, 1.01 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix | 1 | 1,000 | 2.4e10 / 5.5e9 | 2.2e10 / 2.9e9 | 2.6e9 / 2.6e9 | 284.92 / 283.17 (9.67, 13.53) | 97% | 500-1,000 | 1.30, 1.67, 1.03; 1.02, 1.04, 1.04 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix | 2 | 1,000 | 1.9e10 / 1.4e10 | 6.2e9 / 1.6e9 | 1.3e10 / 1.3e10 | 190.23 / 245.67 (9.09, 20.37) | 86% | 500-1,000 | 1.57, 1.64, 1.08; 1.30, 1.16, 1.13 |
| decl, deriving Ix | 1 | 1,000 | 1.8e10 / 2.5e9 | 1.7e10 / 1.4e9 | 1.1e9 / 1.1e9 | 173.44 / 165.37 (8.84, 18.49) | 97% | 500-1,000 | 1.26, 1.64, 1.02; 1.02, 1.04, 1.03 |
| decl, deriving Ord | 1 | 2,000 | 2.8e10 / 2.2e9 | 2.7e10 / 8.8e8 | 1.4e9 / 1.4e9 | 352.77 / 367.27 (13.89, 25.95) | 98% | 1,000-2,000 | 1.43, 1.77, 1.02; 1.01, 1.01, 1.02 |
| decl, deriving Read | 1 | 2,000 | 1e10 / 7.4e9 | 5.1e9 / 2.3e9 | 5.2e9 / 5.2e9 | 394.95 / 388.36 (9.58, 13.37) | 99% | 1,000-2,000 | 1.62, 1.92, 1.08; 1.05, 1.08, 1.08 |
| decl, deriving Show | 1 | 2,000 | 3.3e9 / 8.9e8 | 2.9e9 / 4.9e8 | 4.1e8 / 4.1e8 | 87.88 / 100.89 (13.76, 23.17) | 97% | 1,000-2,000 | 1.25, 1.58, 1.02; 1.01, 1.01, 1.03 |
| fn | 1 | 5,000 | 2.9e10 / 2.2e9 | 2.7e10 / 5.9e8 | 1.7e9 / 1.7e9 | 510.23 / 504.65 (28.40, 29.79) | 98% | 2,000-5,000 | 1.53, 1.78, 1.01; 1.00, 1.01, 1.02 |
| fn | 2 | 20,000 | 7.2e10 / 5.4e10 | 1.9e10 / 6.1e8 | 5.4e10 / 5.4e10 | 158.60 / 186.15 (9.98, 18.11) | 0% | 10,000-20,000 | 1.90, 1.93, 0.47; 1.38, 1.12, 1.16 |
| list | 1 | 5,000 | 3.3e9 / 2.4e9 | 1.4e9 / 4.8e8 | 1.9e9 / 1.9e9 | 178.08 / 190.60 (8.32, 13.07) | 99% | 2,000-5,000 | 1.62, 1.82, 1.02; 1.01, 1.04, 1.04 |
| ofint | 1 | 2,000 | 1.1e10 / 1e9 | 1e10 / 5.1e8 | 4.9e8 / 4.9e8 | 151.71 / 135.22 (18.04, 30.97) | 97% | 1,000-2,000 | 1.27, 1.58, 1.02; 1.01, 1.03, 1.02 |
| ofint | 2 | 10,000 | 4.2e10 / 2e10 | 2.3e10 / 1.1e9 | 1.9e10 / 1.9e10 | 188.84 / 209.19 (6.52, 21.22) | 72% | 5,000-10,000 | 1.76, 1.76, 1.64; 5.41, 1.35, 1.08 |
| pair | 1 | 2,000 | 3.6e9 / 8.3e8 | 3e9 / 2.9e8 | 5.4e8 / 5.4e8 | 110.36 / 86.49 (26.01, 23.04) | 96% | 2,000-5,000 | 1.64, 1.84, 1.01; 1.00, 1.02, 1.01 |
| pair | 2 | 5,000 | 4.1e10 / 3.2e10 | 9.5e9 / 8.6e7 | 3.2e10 / 3.2e10 | 75.68 / 160.44 (7.04, 16.44) | 0% | 2,000-5,000 | 1.99, 1.99, 1.01; 1.00, 1.02, 1.00 |
| record | 1 | 20,000 | 7.8e10 / 2.6e10 | 5.3e10 / 1.1e9 | 2.5e10 / 2.5e10 | 374.11 / 133.35 (25.47, 27.83) | 1% | 10,000-20,000 | 1.88, 1.93, 1.01; 1.00, 0.96, 1.00 |
| record | 2 | 20,000 | 8.4e10 / 3.1e10 | 5.3e10 / 1e9 | 3e10 / 3e10 | 176.02 / 87.25 (6.96, 17.28) | 1% | 10,000-20,000 | 1.83, 1.87, 1.02; 1.00, 1.01, 1.00 |

(The -O2 rows of `fn` and `case` show a shared exponent of 0.47 between 10,000 and 20,000: their shared part, 6.1e8
instructions at 20,000, is mostly Mid's reader (3.9e8 of it), which grows by 17% there; not examined.)

- **Ours, now linear at -O1.** On every -O1 program the shared part (`mid` onwards) grows with a net exponent of
  1.01-1.08 between the two largest N, and `simplify`, `lower` and `registers` each with 0.96-1.08 [counted]:
  M-simpfun took Simplify's per-function weight and census off rhc's chain, and M-all's Lower and Registers fix the
  N-way switch. On the match shapes the shared instructions fall 2.3 to 50 times at the largest N both reached
  (derived Read 2.3, `list` 3.0, Show 5.9, the rest 7 to 50: `fn` at 5,000 from 2.7e10 to 5.9e8, `record` at 20,000
  from 5.3e10 to 1.06e9), and at -O2 4 to 110 times (`pair` at 5,000: 9.5e9 to 8.6e7). At -O2 the shared part is then
  a small share (`fn` at 20,000: 6.1e8 of 5.4e10), but not all linear: simplify 1.38 on `fn` and `case`, 1.30 on all
  seven classes; lower 1.35 on `ofint` (`compare.md`). The largest term is `ofint`'s Simplify, which jumps from 9.7e6
  to 3.9e8 instructions between 5,000 and 10,000, exactly as before the fixes (P's builds, before and after alike;
  `stages-pbase.tsv`); small beside the front end (1.9e10).
- **The haskell2010 agent's, unchanged.** The front end counts the same instructions before and after (it is the
  same code) and is now nearly all of the compile: at -O1 its exponent is 1.58-1.93, and `coretomid` allocates 96-99%
  of the bytes on every match shape. So the wall time barely moves where the match is a chain (`fn` at 5,000: 505 s
  after, 510 s before; `decl` deriving Eq at 5,000: 430 s and 403 s) [timed, load 19-30: within the noise], though
  the total instructions fall 1.4 to 14 times. It moves where the shared part was the cost: `record` at 20,000 from
  374 s to 133 s at -O1, 176 s to 87 s at -O2. At -O2 the front end (desugar, the Core passes, CoreLint,
  `coretomid`'s instructions) is the whole quadratic cost (front exponent 1.64-1.99). The after-runs ran at a higher
  load than most of the before-runs, so wall times compare poorly; the counts do.

So the shared fixes do what M11 should hold rhc to at -O1 (its shared stages linear), and rhc's compile of a big
datatype is now the front end's: sites 1, 2, 4, 5 and 9 of the appendix, in that order of weight [inferred].

**What broke / defects.** No miscompile: every program printed what it must at every N it compiled (`raw/rhc.tsv`,
column ok), and so did every program the before and after builds compiled (`raw/rhc-pbase.tsv`, `raw/rhc-after.tsv`)
[counted]. The exploration's `src/rhc/desugar.sml:79` (and :304-313, :682, :966, :1464, :1571, :1584, :1592-1595,
:1632, :1647, :1656) are in `lib/language/haskell/desugar.sml`: `src/rhc/desugar.sml` has 143 lines [read]. One new
site: `lib/language/haskell/coretomid.sml:382-384` (`length cs` per constructor), the whole of the plain
declaration's superlinear cost.

**What it means.**

- **M11 (rhc on the shared passes).** Measured, not predicted: with E2's M-all2 rhc's shared stages are linear on every
  program (1.01-1.08), and its compile is bounded by its own front end (coretomid's N^2 bytes, CoreLint, the
  desugaring; at 20,000 arms desugaring and CoreLint alone are 2.3e10 instructions) [counted]. So M11 can hold rhc's
  shared stages (instructions of `mid` onwards, net exponent at most 1.15 between N and 4N) at -O1 on `fn`, `case`,
  `record` and derived Eq, and leave the total to the haskell2010 agent's sites 1, 2, 4 and 5 (the appendix); at -O2
  the shared terms above wait for M6.
- **D2 (the match's shape) and M6.** rhc's chain is N nested functions, not N joins: D2's A and B are about Rune's
  joins and do not reach it, and M-simpfun (`lib/compiler/core/simplify.sml:1546`, a bounded weight; `:1589`,
  `usesItself` only where the function is called) does: with it Simplify is linear on rhc's chain (1.00-1.05). The
  evidence favours M-simpfun in M6 beside whichever of A and B D2 picks. Strongest argument against: the haskell2010
  agent's site 2 would take rhc's chain away anyway (at -O2 Simplify was small before the fixes: 2.1e7 instructions at
  10,000).
- **M2 (Registers) and M5 (Lower; D3).** Lower and Registers on a true N-way switch are quadratic in rhc (record at
  -O1, every match at -O2: `registers` 1.99-2.00, 6.7e9 instructions for one switch of 10,000 at -O2, and `lower` 1.99
  on record) [counted], as the exploration read them for Rune (`lib/compiler/backend/regs.sml:349`, `:387-394`): a fix
  there helps both front ends at once, and is the one shared cost -O2 does not remove [inferred].

**What would have flipped it.** A front end linear and the shared passes alone quadratic would have made rhc wholly
this roadmap's; or the reverse. Neither: both halves are quadratic, with comparable time [inferred].

**Not established.** The shared Simplify's quadratic terms on rhc's chain are placed by reading and a profile's
shares (above), not measured site by site. Within the front end, sites 6, 7 and 11 of the appendix are read and their
stages' growth measured, not isolated from each other (site 7's checking half is: `fn` less `case`). The time split
between coretomid and Simplify is processor time under a load of 23-39 (indications); the bytes and instructions are
exact. `--lint=off` (no CoreLint) was not run. rhc's `--units`, `--desugar-units` and the store's link memo were not
measured; the store only on `fn` to 2,000 (decl with all seven classes at small N).

### E6. Constructor tags past 65,535

**Question.** E2 found that past 65,536 constructors a program that names a high tag cannot run: both VMs refuse a tag
above 65,535 when they load it, and the compiler says nothing. How does a tag travel through Rune, what would each way
of letting a datatype have more constructors cost, and which is sound? (D10.)

**How.** Agent P, reading ba-base (`fb0af07f2`) and a prototype of option B in a fresh tree `.worktrees/ba-p6`
(seeded from ba-base; FM-all + M-simpfun of E2 applied so that a program of 100,000 constructors compiles in
seconds, then E6's edits: `E6-B.patch` = `E6-runtime.patch` + `E6-tags.patch`, edit scripts in `edits/`;
`E6-tags.patch` is a diff against E2's `pfm-all2` tree, so only `E6-runtime.patch` applies to `fb0af07f2`). The VMs
built by `make vm` through build.sh (`build-vm.log`), the compiler `bin/p6.rbc` by `bin/rune --build rune.build
--whole --no-cache` (`build-p6.sh`), runeopt `bin/runeopt-p6.rbc` likewise (`build-runeopt.log`); E2's `pfm-all2`
(FM-all + M-simpfun, no E6) is the reference. Programs: `gen-adt.py fn|mixed|args N live` and E3's drivers
`drive-fn`, `drive-mixed` (K = 1,000,000 dispatches). `e6-run.sh` compiles each for both bytecodes and runs it on
ba-p6's register VM (JIT default, `--jit=off`, `--jit=all --jit-tier=2`), on ba-p6's stack VM and, for comparison, on
ba-base's register VM (`runs/p6/`); `e6-runeopt.sh` checks the stack bytecode with both runeopts and runs it native
(`runs/runeopt/`); `e6-perf.sh` runs tests/perf's benchmarks and the drivers on both VMs (`perf.txt`); E2's gates and
bootstrap count on `p6` (`../E2/gates/p6/`). A first build of p6 carried the "dirty" identity `make vm` wrote into
build/config.sml, which misses lib/cache (the compile of `fn 1000 live` cost 107,136,191 instructions against
18,056,789: `runs/p6-dirty-identity/fn-1000.txt`, `runs/p6/fn-1000.txt`) [counted]; its runs are kept apart
(`runs/p6-dirty-identity/`) and every number below is the rebuilt one's.

**How a tag travels** [read]:
- A nullary constructor is an immediate, `T_CON0`, its tag as 2t+1 in 63 bits (`runtime/value.h:29,137,237`): no
  limit of 16 bits. A constructor with an argument is an object `K_CON`, its tag in the header's `uint16_t contag`
  (`runtime/value.h:115`) beside the `pad` byte, which heap-layout keeps free for a descriptor of raw fields
  (`runtime/value.h:114`). The same contag is a suspension's state (`THUNK_*`, `runtime/value.h:89-101`) and an
  indirection's (`IND_RUNNING`, `runtime/value.h:102-111`).
- Bytecode: every operand of both instruction sets is 32 bits (`runtime/register/isa_regs.c:93`,
  `runtime/stack/isa_stack.c:158-159`), written four bytes each by `lib/compiler/backend/emit.sml:29,122-127` (`u32`
  at `:18-19`) and sized at `lib/compiler/backend/code.sml:24`; the operand kind `Tag` says "0 to 65535"
  (`src/isa/isa.sml:18`), which the loaders check (`runtime/register/isa_regs.c:24`, `runtime/stack/isa_stack.c:169`)
  and runeopt's (`src/opt/rbc.sml:268`). The 16 bits are the loaders' rule, not the encoding's.
- The instructions (bodies in `src/isa/regs.sml` and `src/isa/stack.sml`, which the VMs are made from): CON0 makes the
  immediate (`src/isa/regs.sml:223`, `src/isa/stack.sml:75`); CON and CONN allocate with `(uint16_t)` of the tag
  (`src/isa/regs.sml:362-366,497-502`; `src/isa/stack.sml:111-113,281-285`); CONTAG, JUMPIFNOTTAG and SWITCH take an
  immediate's tag from the word and a boxed one's from contag (`src/isa/regs.sml:372-375,420-426,486-495`;
  `src/isa/stack.sml:125-126,237-238,261-262`); DECON and FIELD compare contag only under `--checked`
  (`src/isa/regs.sml:367-370,504-508`). SWITCH's table holds at most 1,000,000 targets (its `Count`,
  `runtime/register/isa_regs.c:30`).
- The JIT: an immediate's tag by a shift, a boxed one's by a 16-bit load (`runtime/register/jit/masm.c:1457-1480`); a
  test of a tag compares the word 2t+1 as a 32-bit immediate while t is below 2^30 (`:1488-1520`, `small` at `:1494`);
  an allocation writes the header as `kind | contag << 16` in one 32-bit store (`:1695`, `:1712`); a suspension's
  state is written as contag's low byte (`:1317-1324`); `runtime/register/jit/emit.c:46` (CON0), `:1022-1025` (CON),
  `:1132-1153` (SWITCH, a table of 32-bit offsets); `runtime/register/jit/compile.c:342-343` (`(uint16_t)contag`).
- runeopt: CON0 as a 64-bit constant (`src/opt/x64.sml:374-376,577`); the tag of a value by `sar` or `movzwl
  OBJ_CONTAG` (`src/opt/x64_layout.sml:235-245`); SWITCH a `.long` table (`src/opt/x64.sml:701-718`); JUMPIFNOTTAG a
  `cmp $t` (`src/opt/x64.sml:748-752`).
- The rest of the runtime: images write and read contag as 16 bits (`runtime/image.c:160`; `:555`, `:563`); the heap
  allocates with a `uint16_t contag` (`runtime/heap.c:161,196`); polymorphic equality's two walks test contag before
  the fields (`runtime/runtime.c:581,683`); the sharer hashes and compares it (`runtime/gc/share.c:54,67`); the
  collector writes only `IND_RUNNING` (`runtime/gc/copy.c:478`).
- The compiler: a tag is an SML int from the elaborator to the bytecode (Mid's `Con0 of int * Ty.ty`, `Case of atom *
  (int * exp) list * ...`, `lib/compiler/core/mid.sml:45,55,76`; Low's `Con0`, `IfTag`, `Switch`,
  `lib/compiler/backend/low.sml:44,82-83`; Regs, `lib/compiler/backend/regs.sml:229,260-263`); unit files write it as
  a varint (`tools/codecs/compiler.sml:39`, `nat`; `lib/compiler/util/pickle.sml:41-44`). Tags are numbered by the
  constructors' names sorted (`lib/compiler/elab/types.sml:191-200`, `lib/compiler/elab/elaborate.sml:2047`), so that
  a specification and its datatype number alike.
- rhc numbers a datatype's constructors in their declaration's order (`lib/language/haskell/coretomid.sml:1660-1667`),
  which its derived Ord and Enum rely on [inferred].

**The options** [read, but B, prototyped]:
- **A. Refuse at elaboration** a datatype of more than 65,536 constructors: one test in DDatatype
  (`lib/compiler/elab/elaborate.sml:2047`) and a message; specifications go through DDatatype too. No change to the
  runtime; the bar stays at 65,536 constructors of either kind. About +8 lines [estimate; B's refusal below is the
  same test on a different count].
- **B. Nullary tags past 65,535, boxed ones refused past 65,536 (prototyped).** The loaders accept CON0's and
  JUMPIFNOTTAG's tag up to 2^30 - 1 (`TAG_IMM_MAX`, `runtime/value.h`; `runtime/register/isa_regs.c`,
  `runtime/stack/isa_stack.c`, `src/opt/rbc.sml`), every other tag operand still to 65,535 (`TAG_BOXED_MAX`): no
  instruction, operand kind, encoding or ISA fingerprint changes. A datatype of more than 65,536 constructors numbers
  those with an argument first, by their names, then the nullary ones, by theirs (`Types.tagNamesWith`); at most
  65,536 its tags are as before. That rule is on names and arities alone, which a specification gives as its datatype
  does, so the two still number alike. Elaboration refuses a datatype of more than 65,536 constructors with an
  argument: "datatype t has 100000 constructors with an argument: at most 65536 can be told apart (a constructor's tag
  is 16 bits in its object)". `E6-B.patch` +43/-8, 6 files.
- **C. A 24-bit contag, the pad byte with it.** `runtime/value.h`'s header and its accessors, `runtime/image.c`'s
  format (16 to 24 bits: a format bump), the JIT's loads (`runtime/register/jit/masm.c:1465,1478,1506`: a 32-bit load
  and a shift for every boxed tag) and its header stores (`:1695`, `:1712`), the suspension's state, which the JIT
  writes as contag's low byte (`:1321`, `:1324`) and would move, runeopt's templates (`src/opt/x64_layout.sml:244` and
  the allocation), the `(uint16_t)` casts of the VMs' bodies (`src/isa/regs.sml:364,500`;
  `src/isa/stack.sml:112,284`), `runtime/heap.c` and the loaders. It takes the byte heap-layout keeps for a descriptor
  of raw fields (`runtime/value.h:114`), so it must wait for or overrule that decision. About 60-100 lines in 12
  files and an image format bump [estimate]; one more instruction on every test of a boxed tag in the JIT and
  runeopt [inferred].
- **D. An escape: contag 65535 means "big", the real tag in an extra field.** Every reader of a boxed tag tests for
  the escape (CONTAG, SWITCH, JUMPIFNOTTAG and the checked DECON and FIELD in both VMs;
  `runtime/register/jit/masm.c:1457-1520`; `src/opt/x64_layout.sml:235-245`), every allocation of a big constructor
  makes the extra field, and every field index of one moves by one (Lower's layouts, Rep.fields, Ty.layoutOf,
  LowShapes, RegVerify), or new instructions do it, which changes the ISA fingerprint. Equality, sharing, images and
  the collector need nothing (the tag is an ordinary immediate field). A compare and a branch on every test of a boxed
  tag of every datatype, unless big datatypes get instructions of their own; about 150-250 lines [estimate].

**Result.** B runs every shape of up to 65,536 constructors with an argument at any size the compiler reaches, on
every engine, and costs nothing at run time and nothing measurable at compile time [counted]:
- `fn 100000 live` (nullary tags to 99,999, a SWITCH of 100,000): compiles for the register and the stack bytecode
  (1,976,769,086 and 1,951,665,223 instructions; drive-fn 100000 2,960,743,845 and 6,273,062,619) and prints
  `C99999C99999` on the register VM with its JIT by default, with `--jit=off` and at tier 2, on the stack VM, and
  native through runeopt (`runs/runeopt/fn-100000.txt`); ba-base's register VM and runeopt refuse the same bytecode,
  "bad operand for CON0".
- `drive-fn 100000` (a million dispatches through a SWITCH of 100,000): 5,661,862 everywhere; 27,802,780 instructions
  on the register VM in all three JIT settings, 34,204,204 on the stack VM and natively. `drive-mixed 100000`
  (50,000 nullary and 50,000 boxed): 16,400,162,958 on every VM and JIT setting (not run native); 26,852,780
  instructions on the register VM and 35,254,204 on the stack VM.
- `mixed 100000 live`: the 50,000 boxed constructors take tags 0-49,999 and the nullary ones 50,000-99,999; it prints
  200000 on every engine, ba-base's VM too (no tag it names is above 65,535).
- `args 65536 live` compiles and runs (131072); `args 65537 live` and `args 100000 live` are refused with the message
  above (`runs/p6/args-*.txt`), followed by errors at every use of the constructors, which the refusal leaves unbound.
- Run counts: every benchmark of tests/perf and E3's drivers at 1,000, compiled once by ba-base's compiler, counts the
  same on ba-base's VMs as on ba-p6's, register (JIT default and off) and stack alike (`perf.txt`): the loaders are
  the only change to a VM. Pinned, drive-fn 1000 and drive-mixed 1000 at K = 10,000,000 run in 0.90 and 0.96 s on
  ba-base's VM and 0.76 and 0.73 s on ba-p6's, the same code [timed, load 9.4-9.8: noise].
- The bootstrap's compile (E2's measure, `../E2/gates/p6/boot.txt`): 2,473,434,080 instructions against pfm-all2's
  2,473,427,609 (+6,471, +0.0003%), the same bytecode (md5 `3b698605...`). Gates (`../E2/gates/p6/`): tests/lang 401,
  tests/errors 221, tests/basis 240, misc 87, 86 programs in units and tests/ir's 68: every message, exit status,
  bytecode and unit file the same as base-scratch's and base-snap's.

**What broke / defects found.**
- The compiler numbers constructors past 65,535 and the loaders refuse the code (E2): with B or A that becomes an
  error at the declaration [read].
- The prototype's refusal allows up to 2^30 constructors, but a dense match on more than 1,000,000 of them makes a
  SWITCH the loaders refuse (its `Count`, `runtime/register/isa_regs.c:30`, `runtime/stack/isa_stack.c:176`,
  `src/opt/rbc.sml:276`): the bar for nullary tags is SWITCH's table, 1,000,000, unless Lower splits a table [read; no
  program of a million constructors was run].
- After the refusal elaboration leaves the datatype's constructors unbound, so every use of one is an error too
  (`runs/p6/args-100000.txt`) [counted]: a milestone binds them anyway, or stops after the first error.
- `make vm` writes a "dirty" identity into build/config.sml (scripts/gen-version.sh), and a compiler built with it
  misses lib/cache: six times the instructions on `fn 1000` (`runs/p6-dirty-identity/`) [counted]. A harness pitfall,
  not a defect.

**What the implementations do** [read]:
- OCaml numbers constant and non-constant constructors apart: a constant one is an immediate, its own counter
  (`Cstr_constant idx_const`, `/home/ruud/reference/ocaml5/typing/datarepr.ml:120-122`), a non-constant one a block
  tag of another (`Cstr_block idx_nonconst`, `:123-125`), and refuses more than `max_tag + 1` = 244 non-constant
  constructors in OCaml 5 (`/home/ruud/reference/ocaml5/typing/typedecl.ml:423-426`, "Too many non-constant
  constructors -- maximum is 244", `:2137-2141`; `/home/ruud/reference/ocaml5/utils/config.common.ml.in:95`), 246 in
  the OCaml 4.14.1 that E4 ran (`/home/ruud/reference/ocaml4/utils/config.mlp:116`). Option B, with a bar 268 times
  lower (266 times OCaml 4.14's).
- GHC keeps every constructor's tag in its info table, the zero-based tag in the 32-bit field a constructor's table
  has for it (`/home/ruud/reference/ghc/rts/include/rts/storage/InfoTables.h:201-204`); a pointer's low bits hold the
  tag of a small family, and a big family uses them for evaluatedness only, the last value lumping every constructor
  past it, whose tag is read from the info table (`/home/ruud/reference/ghc/compiler/GHC/StgToCmm/Closure.hs:336-352`).
  An escape like D, kept in the static table rather than in each object.
- MLton packs a datatype's nullary constructors into as many tag bits as they need, up to a pointer's width
  (`/home/ruud/reference/mlton/mlton/backend/packed-representation.fun:1822-1831`), and tells boxed ones apart by the
  type index in their objects' header (`:1530-1564`): no small bar.

**What it means (D10).** The evidence favours **B**: 43 lines, no run-time cost, no ISA or format change, every
engine already holding a nullary tag in full, and the bar for constructors with an argument (65,536) 268 times OCaml
5's (266 times OCaml 4.14's) [counted; read]. A alone is the fallback, if the owner would rather not have two
numbering rules: the same refusal at 65,536 constructors of either kind. C and D lift the bar for boxed constructors
at a price paid by every program (a format bump and the pad byte for C, a test on every boxed tag for D) for
datatypes nobody has shown to exist [inferred: E1's largest real datatypes]. The strongest argument against B: it
keeps two rules (by names to 65,536 constructors, boxed-first above) and a bar that a datatype of 65,537 constructors
with arguments still hits, and rhc cannot use the boxed-first rule, since its tags are its constructors' order; rhc's
front end must refuse a boxed constructor past position 65,535 itself (the haskell2010 agent's), or Mid's reader must
refuse a boxed tag past 65,535 in Mid given as text (rhc's, `tests/ir`'s).

**What would have flipped it.** A run count or a bootstrap bytecode that moved under B (none); an engine that read a
nullary tag in 16 bits (none: the VMs, both JIT tiers and runeopt all ran tags to 99,999); a real program with more
than 65,536 constructors with arguments (none known) [counted; inferred].

**Not established.** Images (`Runtime.save`) of a program with big nullary tags: immediates are written as words
[read], not run. rhc on more than 65,536 constructors. A program of more than 1,000,000 nullary constructors. The
host builds of E6-B were not run: its `lib/compiler/elab/types.sml` and `lib/compiler/elab/elaborate.sml` are compiled
by every host, and its literal 1073741824 (2^30, `val immediateTags`) is past what a 31-bit host's `int` holds
(`smlnj32`, `Makefile:724`) [inferred]; M10 writes the bound so that such an `int` holds it. Options C and D:
[estimate] only.

## Constraints

- **The output does not change.** Every fix of a compile-time cost leaves the bytecode, the unit files, the warnings
  and their witnesses byte for byte as they were, over `tests/` and the bootstrap, on every path (whole program,
  `--units`, the REPL, the language server). E2's gates held this for whole programs and `--units` (tests, 86 programs
  in units, the bootstrap) for every site but D2's variant B, which changes closures' capture order [counted]; the
  REPL's and the language server's outputs were not gated. The decisions change output in four places, each once and
  in its own milestone: D2 B the order of closures' captures (M6, every pinned bytecode re-recorded), D3 B and D6 C the
  unit format (M5, M7: one move of its version), and the run-time decisions (D4, D5, D10) the code of matches and
  datatypes past their thresholds (M9, M10).
- **Tags by name.** A constructor's tag is its rank among its datatype's names (`lib/compiler/elab/types.sml:191-200`;
  list's and order's constructors keep their declaration's order, `:197-198`) [read], so that a specification and the
  datatype that matches it, compiled apart, number alike. The fixes keep the order; D10's options must keep a rule on
  names and arities alone (B numbers the boxed first past 65,536 constructors).
- **The hosts build the compiler.** MLton, SML/NJ, Poly/ML and MLKit compile `lib/compiler` (`make host-builds`,
  `check-cross`): a fix may use the Basis and `lib/compiler/util` (`ordmap.sml`'s maps, `inttable.sml`), nothing
  newer. Their `int` has 31 or 32 bits on some of them: no tag or count above 2^30 - 1 in the compiler's sources
  [read].
- **The bootstrap does not pay.** A fix may cost the bootstrap's compile at most 0.3% of its instructions, as
  lifting-limits' milestones did; E2's fixes save 7.4% [counted]. The run-time decisions may cost the compiler's run
  at most 0.3% (E3: at a threshold of 32 the compiler a build of `rune.build` makes is byte for byte the same).
- **The unit format and the codecs.** The unit basis writer is generated from `tools/codecs/compiler.sml`; a hand edit
  of `lib/compiler/driver/unitbasis.sml` fails `make check-codecs`. A change to what a unit file holds bumps its
  version: D6 C does (M7), D3 B may (M5) [read].
- **The budgets stay.** `--type-work` and `--match-work` keep their defaults and their purpose (inference and
  usefulness are exponential in general; lifting-limits D2). No shape of this roadmap may come near them once fixed: a
  budget that a linear compile reaches is a site, not a limit.
- **rhc shares Mid and the back end** (`src/rhc/main.sml:124-139`): every change to `lib/compiler/core` and
  `lib/compiler/backend` keeps rhc's output too (`make test-rhc` and the hs tiers of `make check`), and rhc's front end
  (`lib/language/haskell`, `src/rhc`) is not touched [read].
- **Other campaigns.** The haskell2010 branch changes `lib/compiler/backend/prims.sml`, `opcodes.sml` and
  `regcodes.sml`, the register VM's fast primitives, both JIT tiers (`runtime/register/jit/emit.c`, `masm.c`, `masm.h`,
  `templates.c`) and runeopt (`src/opt/x64.sml`, `x64_layout.sml`) (`git diff` from its merge base `dd262a7ab`)
  [read]; no milestone here needs those files, but D10's C and D would (`masm.c`, `x64_layout.sml`). The
  concurrent-runtime roadmap plans the header and the collector; D10's options C and D touch the header.
- **Counts are the evidence.** Compile costs are held by `runevm --count`'s instructions and bytes allocated, which are
  deterministic given the inputs, the paths and `RUNE_CACHE=` (`docs/plans/compiler-determinism.md`); times on this
  machine are indications only.

## The architecture

Nothing here is a new pass. Every site is a list searched once for each of its own elements, or a fact rebuilt at each
use, and each has a linear form that changes no output (E2) [read; counted]. What the roadmap adds is a rule, the
tables that let the passes keep it, and a guard that holds them to it.

### The rule

A pass that walks a datatype's constructors, a match's rules or a switch's arms does a constant (or logarithmic)
amount of work for each, not a walk of the others. Concretely:
- a sequence searched by key is a map (`StringMap`, `IntMap`, `IntTable`) or a vector indexed by tag, built once;
- a sequence sorted is sorted once, by a merge sort (E2's `Types.sortBy`, stable, so that every order that was
  insertion's is the same);
- a list grown at its end inside a fold is grown at its head and reversed once;
- a fact about a datatype (its constructors, their arguments, their representation and layout) is computed once per
  datatype and found by its stamp;
- a walk that a rewrite asks for at each of N nested places (a census, a size, a search for the one jump) is bounded,
  done once for the chain, or not asked.

### Per-datatype facts (M3, M5; D3)

The elaborator makes a datatype's tags, its siblings list and its arguments by tag from one sorted array of its names
and a map from name to tag (E2's F-ddatatype). The middle and back end ask `Ty.datatypeOf`, `Lower.repOfTy`,
`Rep.fields` and `Ty.conArg` through `Ty`'s own representation of a datatype, which holds its constructors as a vector
by tag with their count and representation (D3 B): there is no second copy to go stale.

### Match compilation (M3, M4, M6, M9; D2, D4)

MatchComp splits a column in one pass: a table from each constructor's tag, or each constant, to its rows in the
rules' order, wildcard rows going into every branch; constants grouped and dispatched by halving from 32 arms (D4).
MatchComp makes no join for a rule that has one leaf, so that no chain of joins reaches Simplify (D2 B). The
redundancy check spreads a tuple's first column into its fields once, so that lifting-limits' index applies to every
column (M3).

### The unit basis (M7; D6)

A constructor's information is shared by the identity of its datatype (its stamp), not by a key made of its contents;
the writer stays generated, from a codec description that can say so.

### The guard (M1; D1)

A program generator in the tree, each stage's instructions and bytes allocated in `--pass-stats`, and a tier of `make
check` that compiles at N and 4N every shape and path none of whose stages is still listed as quadratic, and holds the
ratio of each stage's counts; a nightly tier compiles the rest at N and 4N, and every shape at 100,000 (or the bar D10
sets), and runs them.

### What stays as it is

The order of tags by name (below 65,537 constructors; D10); the budgets and their defaults; the recursion of the passes
and the default stack (D8); a dense `SWITCH`'s table on every engine; rhc's front end.

## Decisions

Ten decisions, each with its options, the evidence and a recommendation. The owner decided them on 2026-12-01: every
one as recommended but D3, D4 and D6, as each says under its heading. D1 and D10 set the bar; D2 to D7 choose how the
milestones fix what E1 found; D8 says what is left alone, D9 what is fixed only where cheap.

| Decision | Recommended | Decided (2026-12-01) | Lands in |
|---|---|---|---|
| D1. The target and its guard | B: per-stage counts at N and 4N, the linear shapes and paths in `make check`, the rest and 100,000 nightly | B, as recommended | M1 |
| D2. What MatchComp hands Simplify | B if the owner accepts one change of code, else A | B, as recommended: the change of code accepted | M6 |
| D3. Datatype facts in the middle and back end | A: a table per stamp | **B: vectors in `Ty`'s representation**, against the recommendation | M5 |
| D4. Matches on constants | B: grouped in one pass, halving from 32 arms | **C: B and a `SWITCH` on ints**, against the recommendation | M4, M9 |
| D5. Sparse tags at run time | B: from 32 arms a table with holes, halving beyond | B, as recommended | M9 |
| D6. The unit basis's sharing key | A: the datatype's stamp | **C: the stamp carried in `Ast.coninfo`**, against the recommendation | M7 |
| D7. The lints and the language server | A: linear with the rest | A, as recommended | M7, M8 |
| D8. Deep recursion | A: keep it, guard the stack | A, as recommended | M1 |
| D9. Costs in the number of datatypes and specifications | A: the cheap ones with M3 | A, as recommended | M3 |
| D10. Datatypes past 65,536 constructors | B: boxed tags below 65,536, nullary below 2^30 | B, as recommended | M10 |

D3 B and D6 C each change what a unit file holds, and D4 C what the engines accept: *The milestones* say where (M5,
M7, M9), and *Constraints* what that changes.

### D1. The target and its guard

**Decided (the owner, 2026-12-01):** B, as recommended.

What "linear" means, and what holds it.
- **A. Small: fix the sites, add no guard.** The next quadratic site is found by the next user.
- **B. Medium: per-stage counts at N and 4N, and a nightly at the bar. Recommended.** A program generator in the tree
  (`tools/generate/` or `tests/scale/`, from `gen-adt.py`), each stage's instructions and bytes allocated in
  `--pass-stats`, and a tier of `make check` that compiles every shape at a small N and at 4N (2,000 and 8,000: under
  a second each once fixed [estimate: from FM-all's counts at 25,000, E2]) on each path (whole program at -O0, -O1,
  -O2, and -O1 without `trees`; `--units`; `--lint=2`; the REPL; the language server's oracle) and requires the ratio
  of each stage's instructions, and of its bytes allocated, to stay under 6 (linear gives 3.2 to 4.6 with E2's fixes,
  N log N 4.73 between 2,000 and 8,000; the quadratic stages E1 measured give 7.1 to 16). A stage still quadratic is
  listed, with the milestone that fixes it, and its shape and path run in the nightly tier until then; the nightly
  tier also compiles each shape at 100,000 and runs it.
- **C. Small: absolute budgets in `tests/perf`.** A count for each shape at one N, held to a recorded value. It catches
  a regression in the constant as well as in the growth, but every unrelated change of the compiler moves it, and a
  budget recorded at one N says nothing about the exponent.

**The evidence.** Every stage that sees the datatype grows by 7.1 to 16.0 from N to 4N where E1 measured 4N (15.0 to
16.0 but `mixed` live's lower, 7.1, and mid, 12.5; exponents 1.42-2.04 over E1's table), every other stays under 1% of
the compile (E1), and E2's fixes bring every stage to 3.2-4.6 (exponents 0.84-1.10) [counted]; an N log N stage gives
4.73 from 2,000 to 8,000 [inferred]. A bound of 6 separates them at 2,000 and 8,000. The unit basis's cost is in
primitives that count one instruction each (20.6 s for 0.48e9 instructions, E1) [counted; timed]: bytes allocated catch
it where instructions do not. A whole compile's count would not do: a stage of 2% moves the compile's ratio by under
0.3 [inferred], so each milestone holds the stages it fixes. Strongest argument against: a ratio guard catches growth,
not a constant that is merely large; a site that is linear but slow passes it (none was measured in Rune; GHC's 2.4 ms
a constructor is one elsewhere, E4). **What would reopen it:** a stage whose ratio sits between 4.73 and 6 on some
shape (N log N with a large log, or worse). Lands in M1.

### D2. What MatchComp hands Simplify

**Decided (the owner, 2026-12-01):** B, as recommended: no join for a rule of one leaf, and the one change of
code it makes to every pinned bytecode accepted (M6).

MatchComp wraps the tree in one join per rule, nested N deep (`lib/compiler/core/matchcomp.sml:683`), and Simplify
places each once-jumped join with a walk of the rest of the chain [read].
- **A. Medium: one walk over the chain in Simplify (E2's V1, +121/-12).** Simplify gathers the once-jumped joins of
  the chain with their jumps in one walk and places them in one rewrite, doing what `knownBool`, `knownCon`,
  `flattenJoin` and the parameter's return would. Every output byte-identical.
- **B. Small: no join for a rule of one leaf (E2's V2, +24/-1). Recommended if the owner accepts one change of code.**
  MatchComp puts the body of a rule that the tree reaches once in its leaf, so no chain reaches Simplify. Simplify's
  work on a match becomes nearly nothing and the bootstrap's compile 0.6% cheaper again, but the order of a closure's
  captures changes in 80 of 401 `tests/lang` programs, 188 of 240 `tests/basis` programs and every benchmark: every
  pinned bytecode moves once. No run count of `tests/perf` moves; the compiler it builds runs within 0.05% of base's.
- **C. Both.** B for MatchComp's chains, A for chains other front ends or inlining make.

**The evidence.** E2: both linear (fn's Simplify 2.0e9 at 10,000 to 9.9M with A, 2.4M with B) [counted]. A must track
every rewrite Simplify may add before `simpJoin`, or silently stop matching it; a chain broken by a join jumped to twice
is walked again from there [read]. B is 25 lines but breaks the gate "output unchanged" for a reason unrelated to big
datatypes. Neither reaches rhc's chain of nested functions; that is M6's `simpfun` (two lines) whatever D2 says.
**What would reopen it:** a front end other than MatchComp making long chains of joins (then C). Lands in M6.

### D3. Datatype facts in the middle and back end

**Decided (the owner, 2026-12-01):** B, against the recommendation of A: a datatype's constructors kept as a vector by
tag in `Ty`'s own representation, with their count and representation, so that no side table can go stale (M5).

`Ty.datatypeOf` rebuilds a datatype's constructor list at each call, and `Lower.repOfTy`, `Rep.fields`,
`Results.sumWidth`, `Ty.conArg` and Simplify's equality helpers ask it, or scan it, for each use [read].
- **A. Medium: a table per stamp (E2's `Ty.factsOf`, +49/-16). Recommended.** The constructors as a vector by tag, their
  count and their representation, kept per stamp with a generation counter, and forgotten when the tables they are
  made from change.
- **B. Large: vectors in `Ty`'s representation of a datatype.** Removes the invalidation hazard but touches
  `datatypeInfo` and its about fifteen readers (Lower, Results, LowShapes, MidCanon, Expand, Simplify, MidLint,
  MidText), the unit basis's writer and reader of `Ty.datatypes` (`lib/compiler/driver/unitbasis.sml:2698,4242`), and
  the elaborator's direct writes (E2) [read]; about 300 lines [estimate: not prototyped]. The unit files change unless
  the vector is written as the list was, element by element in the same order [inferred].

**The evidence.** E2: A is byte-identical and makes Lower on a list of every constructor linear (1.93e9 to 19.7M);
Lower's facts alone save 1.67% of the bootstrap's compile [counted]. Strongest argument against A: `Ty.datatypes` is
written directly in five places and `Ty.realizations` in three
(`lib/compiler/driver/unitbasis.sml:1815,1838,1840,4242-4243`, `lib/compiler/core/midtext.sml:812`,
`lib/compiler/elab/elaborate.sml:1276,2782`), so the prototype forgets the table at the start of every pass that asks;
M5 routes those writes through `Ty`'s binders so that the generation moves with them [read]. **What would reopen it:**
a stale fact found by `--lint=2` (then B). Lands in M5.

### D4. Matches on constants

**Decided (the owner, 2026-12-01):** C, against the recommendation of B: a column of constants grouped in one pass
(M4), a dense run of 32 or more int or char constants dispatched through a `SWITCH` that takes an int, and a halving
for the rest (M9).

- **A. Small: the compile only.** MatchComp groups a column's int and char constants in one pass (word constants too:
  not prototyped); the code stays a chain of N tests.
- **B. Medium: grouped in one pass, and a halving dispatch from 32 constants. Recommended.** As strings already are
  (`stringSwitch`): the column's constants sorted once and dispatched by halving with `int_lt` or `char_lt`.
- **C. Large: B with a `SWITCH` on ints.** A table for dense ints needs `SWITCH` to take an int on four engines and in
  the loader's checks, for two or three times fewer instructions than B at most.

**The evidence.** E3: the chain costs 14,124 bytecode instructions a call at 10,000 constants, B 64 (220 times fewer;
213 times fewer native instructions); the compile of `ofint` at 10,000 goes from 113.2e9 to 45.4e9 instructions (E3,
both under budgets raised to 1e9; at the defaults base refuses it) and the type budget's refusal at 3,000 goes (E1, E2:
43.5M for the split). At a threshold of 8 a build of `rune.build` costs 0.049% more and the compiler it makes runs
0.032% slower; at 32 the compiler is byte-identical and the build costs 0.015% more [counted]. Strongest argument
against B: no real program has more than 948 constant arms (E1), where the chain costs microseconds [estimate].
**What would reopen it:** a workload with dense int matches of thousands of arms in a loop (then C). Lands in M4 (the
compile) and M9 (the dispatch).

### D5. Sparse constructor tags at run time

**Decided (the owner, 2026-12-01):** B, as recommended.

A match that names a few of a big datatype's constructors and has a default compiles to a chain of tag tests when the
tags are sparse (`lib/compiler/backend/lower.sml:704-736`) [read].
- **A. Small: keep the chain**, made linear to compile (E2's `M-lowercase`, +6/-3).
- **B. Medium: from 32 arms, a table with holes up to 8 slots an arm, a halving beyond; today's density below 32.
  Recommended.**
- **C. Medium: a halving always.**

**The evidence.** E3: per call at 10,000, the chain 1,811 bytecode instructions (5,455 machine instructions under the
JIT), a halving 55.8, a table with holes 25.2 at any N (102 machine instructions under the JIT); the table is 8% cheaper
to compile than the chain and 2% more code [counted]. No patch makes a table with holes from 32 arms:
`E3-dispatch-holes8.patch` widens the table (`top < 8n+8`) for every switch of 3 or more arms and was not measured on
a build of `rune.build`, so M9 measures that the compiler stays byte-identical rather than assuming it. Strongest
argument against: a table's size follows the datatype, not the match, and no program in the corpus has a sparse match
of more than a few dozen arms (E1) [estimate]. **What would reopen it:** code size on the native back end. Lands in M9.

### D6. The unit basis's sharing key

**Decided (the owner, 2026-12-01):** C, against the recommendation of A: each constructor's information carries its
datatype's stamp, and the unit basis shares the sibling list by it (M7).

- **A. Small: share a constructor's information by its datatype's stamp. Recommended.** The sibling list is found once
  per datatype; the codec description gains a form of `Shared` keyed by a function of the value (`tools/codecs/`, 40-60
  lines [estimate]), so that the writer stays generated.
- **B. Small: a hash of the content.** Still reads the whole list once per constructor: linear in bytes hashed per
  constructor, quadratic in all.
- **C. Medium: carry the stamp in `Ast.coninfo`.** A derives each constructor's stamp from the type its scheme makes;
  C carries it as a field, set where a constructor's information is made (eleven places in `elaborate.sml`, `env.sml`,
  `exhaust.sml`, `astlint.sml` and `unitbasis.sml`) [read]. A stamp is valid only within one compile, and a unit file
  names a type by its anchor, never by stamp (`lib/compiler/driver/unitbasis.sml:591-601`), so the field is written as
  an anchor and mapped back when a unit is read: the unit format's version moves
  (`lib/compiler/driver/unitbasis.sml:78`), and every unit file, the cached basis and every store are written again
  once. C still needs A's keyed form of `Shared`, keyed by the field, and still rests on one stamp having one sibling
  list, which M7 checks at `--lint=2` either way: it removes A's derivation of the stamp, not the invariant. About
  100-150 lines more than A [estimate: not prototyped].

**The evidence.** E2: A keeps every unit file byte-identical (86 programs and the bootstrap in units) and takes
`unit-export` on `fn` at 2,000 from 483,895,914 to 10,595,803 instructions; with M3's DDatatype and `layoutOf` the units
path is linear (exponents 1.06 and 1.01) [counted]. Strongest argument against A: the invariant is not stated anywhere
today; the prototype checks only the list's length and first name [read]. M7 states it where `siblings` is made
(`lib/compiler/elab/elaborate.sml:2051`) and checks it at `--lint=2`. **What would reopen it:** a datatype whose
siblings differ under one stamp (a realisation, a functor's copy): then C. Lands in M7.

### D7. The lints and the language server

**Decided (the owner, 2026-12-01):** A, as recommended.

- **A. Medium: linear with the rest. Recommended.** MidLint, LowShapes and LowLint (binary lifting for dominance, the
  one fix that is not a look-up), LambdaLint and AstLint's sort.
- **B. None: exempt the lints**, documented as quadratic.

**The evidence.** E1, E2: at lint 1, the REPL's and the compiler library's, `args` at 10,000 compiles in 32.5e9
instructions against 21.9e9 at lint 0; at lint 2 AstLint is 87% of a signature's compile; with the fixes the checks of
`fn` at lint 2 go from 12.7e9 to 0.15e9 instructions, and a signature's from over 600 s to 0.35e9. The language server
is linear once the unit basis is (D6), its 525M instructions for three checks at 1,000 becoming 57M [counted].
Strongest argument against: lint 2 runs only in tests; it does not hold for lint 1. **What would reopen it:** nothing
measured. Lands in M7 (the language server) and M8 (the lints).

### D8. Deep recursion

**Decided (the owner, 2026-12-01):** A, as recommended.

- **A. None: keep the recursion and the default stack, and guard it. Recommended.** M1's nightly compiles 100,000 under
  `--stack-size 67108864` (64 MiB; runevm takes a count of bytes, `runtime/main.c:97-104,147-148`).
- **B. Medium: make the passes that recurse once per element iterative**: the seven the exploration listed (*Where we
  are*), and those whose stacks E1 found deepest (expand, shake, midcanon, registers, elaborate).

**The evidence.** E1: the deepest compile needs about 470 bytes a constructor, 47 MB at 100,000 and some 470 MB at a
million [counted to 10,000; inferred beyond], under runevm's 1 GiB. Strongest argument against: the hosts' stacks were
not measured (MLton, SML/NJ and Poly/ML grow theirs [read]). **What would reopen it:** a bar of millions of
constructors. Lands in M1.

### D9. Costs in the number of datatypes and specifications

**Decided (the owner, 2026-12-01):** A, as recommended.

- **A. Small: fix the cheap ones with M3. Recommended.** The duplicate check of a `datatype ... and` group
  (`lib/compiler/elab/elaborate.sml:2027-2033`, 9 lines) and the bound names copied per specification (`:2679`, 2
  lines).
- **B. None: leave them listed.**

**The evidence.** E2: 11 lines in all, no measured shape reaches them [read]. Strongest argument against: no known
program has thousands of datatypes in one group or specifications in one signature [inferred]. Lands in M3.

### D10. Datatypes past 65,536 constructors

**Decided (the owner, 2026-12-01):** B, as recommended.

A constructor with an argument keeps its tag in the object's 16-bit `contag` (`runtime/value.h:115`); a nullary one is
an immediate with 63 bits to spare (`runtime/value.h:29`). The bytecode's operands are 32 bits; only the loaders' check
of the operand kind "tag" stops at 65,535 (`runtime/register/isa_regs.c:24`, `runtime/stack/isa_stack.c:169`,
`src/opt/rbc.sml:268`). Today the compiler numbers past it silently and a program that names a tag above 65,535 is
refused at load (E2, E6) [read; counted].
- **A. Small: refuse at elaboration any datatype of more than 65,536 constructors** (about 8 lines [estimate]). The bar
  becomes 65,536.
- **B. Small: numbered so that the boxed stay below 65,536, the nullary below 2^30. Recommended.** The loaders accept a
  nullary constructor's tag (`CON0`, `JUMPIFNOTTAG`) up to 2^30 - 1 = 1,073,741,823, every other tag up to 65,535 as
  now; a datatype of more than 65,536 constructors numbers those with an argument first and the nullary ones after,
  each group by name; a datatype with more than 65,536 constructors with an argument is refused with a message ("at
  most 65536 can be told apart"). E6's prototype: +43/-8 in six files.
- **C. Medium: a 24-bit tag from the header's `pad` byte.** About 60-100 lines in twelve files [estimate]; an image
  format bump; takes the byte heap-layout keeps for a descriptor of raw fields (`runtime/value.h:114`); one more
  instruction on every boxed tag test [inferred].
- **D. Large: an escape.** `contag` 65,535 means "big", the real tag in an extra field: a test on every read of a boxed
  tag on every engine, and every field's index moved by one or new opcodes [estimate: 150-250 lines].

**The evidence.** E6: under B, `fn` at 100,000 runs on the register VM (the JIT off, on, and tier 2), the stack VM and
runeopt; a million dispatches through a 100,000-entry switch count the same in every JIT setting (27,802,780;
34,204,204 on the stack VM and native), within 4% of a switch of 1,000; the `tests/perf` programs and E3's drivers
count identically on both VMs; the bootstrap's compile takes 0.0003% more instructions with the same bytecode; every
gate is the same [counted]. Below 65,537 constructors nothing changes, and the rule depends only on names and arities,
so a specification and its datatype still number alike. OCaml likewise gives boxed and nullary constructors separate
tag spaces (two counters, in declaration order), with a limit of 246 boxed constructors (244 in OCaml 5's sources);
GHC keeps a 32-bit tag per constructor in its info table; MLton tells boxed constructors apart by the object's type
index (E6) [read]. Strongest argument against B: two numbering rules where there was one, and a limit of 65,536
constructors with an argument that remains. rhc numbers its constructors in declaration order
(`lib/language/haskell/coretomid.sml:1660-1667`) and cannot take the rule, so Mid's reader refuses a boxed tag above
65,535 in Mid given as text (rhc's and `tests/ir`'s); rhc keeps declaration order and may refuse a boxed constructor
past position 65,535 itself (the haskell2010 campaign's). A dense match on more than 1,000,000 nullary constructors
makes a `SWITCH` larger than its table's limit (`runtime/register/isa_regs.c:30`, `runtime/stack/isa_stack.c:176`,
`src/opt/rbc.sml:276`): the bar for nullary constructors in one match is 1,000,000 unless Lower splits the table
[read]. **What would reopen it:** a program with more than 65,536 constructors with arguments (then D, or C if
heap-layout gives up the byte). Lands in M10.

## The milestones

Each milestone is one commit or a few, and each commit leaves `make check` green. One that touches the compiler's
sources also passes the host builds and `make check-cross`; one that touches `lib/compiler/core` or
`lib/compiler/backend` also passes `make test-rhc`; one that touches the runtime passes `make test-portability` and
`make test-windows`. "Byte-identical" below means E2's gates: the bytecode, exit status and stderr of every
`tests/lang`, `tests/errors` and `tests/basis` compile and of the 87 misc compiles (`results/E2/lists/misc.list`:
`tests/compiler`, `flexrec`, `functors`, `overloading`, `perf`, `thunks`, `units`), every unit file of E2's 86
programs in units (`results/E2/lists/units.list`), `tests/ir` at `--lint=3`, and the bootstrap's bytecode at lint 0
and 2, the same as before the milestone. "Held in a stage" means that the stage leaves `tests/scale/expected.tsv` for
those shapes and paths and its ratio stays under M1's bound. The sizes are each milestone's own lines of code and
tests [estimate], from E2's and E3's patches where there is one.

**Order.** M1 comes first, so that each later milestone turns its stages in the guard from listed to held. M2 to M5
stand alone and can go side by side; M2 first, since it is the bootstrap's largest gain. M6 needs M4's MatchComp
(D2 B changes it) and M5's vectors; M7 needs M3's elaboration for its paths to be linear end to end, and comes after M5
so that one move of the unit format's version covers both (D3 B, D6 C); M8 needs M5; M9 needs M4 and M5, whose code
its prototype also rewrites (it is rebased onto them); M10 needs M3, since E6's prototype of the tags was made on E2's
elaboration fixes; M11 needs M2, M5 and M6, and comes last. Four milestones change more than the compiler's speed, and
each says so: M6 moves every pinned bytecode once (D2 B), M5 and M7 the unit format (D3 B, D6 C), M9 what the engines
accept, and perhaps the ISA's fingerprint (D4 C).

| Milestone | Rests on | After | Size [estimate] |
|---|---|---|---|
| M1. The guard | D1, D8 | none | 550 |
| M2. Registers: loop heads and switch tables | | M1 | 60 |
| M3. Elaborating datatypes, specifications and tuple matches | D9 | M1 | 250 |
| M4. Match compilation | D4 (the compile) | M1 | 250 |
| M5. Datatype facts in the middle and back end | D3 B | M1 | 300 |
| M6. Simplify | D2 B | M4, M5 | 100 |
| M7. The unit basis, the REPL and the language server | D6 C, D7 | M3, M5 | 300 |
| M8. The lints | D7 | M5 | 150 |
| M9. Dispatch at run time | D4 C, D5 | M4, M5 | 550 |
| M10. Past 65,536 constructors | D10 | M1, M3 | 100 |
| M11. rhc on the shared passes, and the hand-over | the brief | M2, M5, M6 | 50 |

### M1. The guard (D1, D8; size, about 550 lines [estimate]; after none)

* **What:**
  - A generator of the shapes (E1's `decl`, `fn`, `args`, `ofint`, `ofstring`, `eq`, `eqargs`, `sig`, `sigopen`,
    `pair`, `list`, `missing`, `sparse`, `mixed`, each with its live form, and E3's drivers) as an SML tool, a mode of
    `tools/generate` (`tools/generate/README.md`), so that no Python is needed; and its Haskell forms for rhc (E5).
  - Per-stage counts: each stage's instructions and bytes allocated in `--pass-stats`, behind a flag of it (for
    example `--pass-stats=count`), from E1's `stage-instructions.patch` or E5's `pass-instructions.patch`.
  - A tier `make check-scale` in `make check`, and its nightly half. The paths: the whole program at -O0, -O1, -O2 and
    -O1 without `trees` (E2's PN), `--units`, `--lint=2`, the REPL and the language server's oracle
    (`tools/lsp/oracle.sml`), with `RUNE_CACHE=`, counted by `runevm --count` and the per-stage counts. A file
    `tests/scale/expected.tsv` lists each (shape, path, stage) still quadratic, with the milestone that fixes it;
    every other stage is held: the ratio of its instructions, and of its bytes allocated, between 2,000 and 8,000
    stays under 6. `make check` compiles only the shapes and paths none of whose stages is listed, so that it stays
    within minutes [estimate]; the nightly compiles the others at 2,000 and 8,000, holds their unlisted stages, and
    fails on a listed stage that no longer grows (so that the list shrinks with the milestones).
  - A nightly tier: every shape at 100,000 (or D10's bar) under `--stack-size 67108864` (64 MiB: runevm takes a count
    of bytes, `runtime/main.c:97-104,147-148`), compiled and run.
  - The defects that need no decision: `runevm --count` with `--restore` (defect 6: the restore path,
    `runtime/main.c:256-307`, applies the flag as `runtime/main.c:332` does without `--restore`); a REPL given files
    to load exits non-zero when one fails (defect 7, `src/repl/repl.sml:275-277`); and a tag operand the loaders would
    refuse becomes an error at code generation, where Lower makes an operation that carries a tag
    (`lib/compiler/backend/low.sml:44,58,60-61,82`): a boxed tag above 65,535, or any tag above 65,535 in `CON0` and
    `JUMPIFNOTTAG` until M10 (defect 1). That only turns a refusal at load into an error at compile time, breaks
    nothing that runs today, and needs no decision.
* **What does not land:** a timing test; any fix of a site; a refusal of big datatypes at elaboration (D10 A or B, M10).
* **Starts from:** `results/gen/gen-adt.py`, `results/E1/scripts/run1.sh`, `results/E1/stage-instructions.patch` or
  `results/E5/pass-instructions.patch`, `results/E2/scripts/`, E1's oracle harness (`results/E1/scripts/run-lsp.sh`,
  `chain-lsp.sh`).
* **Rests on:** D1 B, D8 A.
* **Done when:** `make check-scale` passes on master with every quadratic stage listed in `expected.tsv`, and the
  nightly fails when a listed stage is removed from the list; the nightly tier runs (its 100,000 shapes listed as
  expected failures until their milestones); `bin/runevm --count --restore bin/rune-repl.img -- -q -e 'val () = ()'`
  prints its count; the REPL loading a file with a type error exits non-zero; a program that names a tag
  above 65,535 (a `tests/ir` file, since a datatype that big takes minutes to elaborate until M3) is refused at
  compile time with a message, not at load; `tests/perf`'s and the bootstrap's counts unchanged.
* **Touches:** `tools/generate/`, `tests/scale/`, `tests/runner/`, `Makefile`, `lib/compiler/util/pass.sml`,
  `runtime/main.c`, `src/repl/repl.sml`, `lib/compiler/backend/lower.sml` (the tag check), `tests/ir/`, docs.

### M2. Registers: loop heads and switch tables (size, about 60 lines [estimate]; after M1)

* **What:** the loop heads found in one pass over the blocks, recording for each block the highest block that jumps to
  it (`lib/compiler/backend/regs.sml:387-394`); a `Switch`'s successors not rebuilt per question
  (`lib/compiler/backend/low.sml:113`); a `SWITCH`'s table filled from one array
  (`lib/compiler/backend/regs.sml:349-355`, `lib/compiler/backend/stack.sml:382-389`).
* **What does not land:** anything in Lower.
* **Starts from:** `results/E2/M-regsloops.patch` (+14/-9), `M-switch.patch` (+8/-2).
* **Done when:** byte-identical; the bootstrap's compile about 5.3% fewer instructions (E2); `fn`, `pair`, `ofstring`
  and `-O0`'s shapes held in registers.
* **Touches:** `lib/compiler/backend/regs.sml`, `low.sml`, `stack.sml`, `tests/scale/expected.tsv`.

### M3. Elaborating datatypes, specifications and tuple matches (D9; size, about 250 lines [estimate]; after M1)

* **What:**
  - `Types.tagNames` by a stable merge sort (`Types.sortBy`, `lib/compiler/elab/types.sml:191-200`), which M3 lands
    once for every later use; in `DDatatype`, one array of the sorted names and a map from name to tag and argument,
    the duplicate check by membership, the arguments by tag from the map (`lib/compiler/elab/elaborate.sml:2047-2080`).
  - `specDatatypes` and `identify` (`:1140-1144,1193-1196`), the descriptors (`:1323-1325,1435-1438,1468-1484`),
    `consLayout` (`:1375-1382`).
  - D9: the group's duplicate check (`:2027-2033`) and the bound names (`:2679`).
  - The redundancy check spreads a tuple's first column into its fields once, so that the index applies to each
    (`lib/compiler/elab/exhaust.sml:206-221,247-255,342-349`), with every warning's witness whole as before.
* **Starts from:** `results/E2/F-s3.patch` (it carries `Types.sortBy`), the part of `F-conslayout.patch` that is not
  its own copy of `Types.sortBy`, `F-dupcheck.patch`, `F-specbound.patch`, `F-exhaust.patch`.
* **Done when:** byte-identical, warnings included; `decl`, `eq`, `eqargs`, `sig`, `sigopen` and `pair` held in
  elaborate; `pair` at 10,000 compiles; the bootstrap's compile within +0.01% (E2: +0.0071% without the tuple spread,
  -0.019% with it).
* **Touches:** `lib/compiler/elab/types.sml`, `elaborate.sml`, `exhaust.sml`, `tests/scale/expected.tsv`, `tests/lang/`.

### M4. Match compilation (D4, the compile, common to A and B; size, about 250 lines [estimate]; after M1)

* **What:** MatchComp splits a column in one pass: a table from tag to rows in the rules' order, wildcard rows into
  every branch, the constructors as a vector, the rules zipped with their index (`lib/compiler/core/matchcomp.sml:
  560-584,681`); constants grouped in one pass, each constant's expression and type made once (`:401,524,616-639`;
  the type budget no longer reached); strings gathered without `@` and grouped once per length
  (`:433-440,645-658`).
* **What does not land:** the halving dispatch (M9).
* **Starts from:** `results/E2/M-matchcomp.patch` (+153/-21).
* **Done when:** byte-identical; `fn`, `args`, `mixed`, `ofint`, `ofstring`, `missing` held in translate; `ofint` and
  `ofstring` at 10,000 compile at -O1.
* **Touches:** `lib/compiler/core/matchcomp.sml`, `tests/scale/expected.tsv`.

### M5. Datatype facts in the middle and back end (D3 B; size, about 300 lines [estimate]; after M1)

* **What:**
  - `Ty.datatypes` holds each datatype's constructors as a vector by tag, with their count, whether some have
    arguments and some none, and their representation, in place of a list (`lib/compiler/core/ty.sml:524-531`);
    `Ty.datatypeOf` hands them out without rebuilding them. Every writer builds the new form: `Ty`'s binders and the
    direct writes (`lib/compiler/driver/unitbasis.sml:1815,1838,1840,4242-4243`, `lib/compiler/core/midtext.sml:812`,
    `lib/compiler/elab/elaborate.sml:1276,2782`), so that no copy of the facts can go stale (D3 B).
  - Its readers by index or by the counts kept: `Ty.conArg` (`lib/compiler/core/ty.sml:793-812`), ToMid's fold with a
    table of tags seen (`lib/compiler/core/tomid.sml:244-254`), `Lower.repOfTy`
    (`lib/compiler/backend/lower.sml:208-249`), `Rep.fields` by index (`lib/compiler/backend/rep.sml:29-35`),
    `Results.sumWidth` (`lib/compiler/backend/results.sml:155-165`), Lower's sparse fallback's bookkeeping
    (`lib/compiler/backend/lower.sml:704-736`), and the other readers of `datatypeInfo` (LowShapes, MidCanon, Expand,
    Simplify, MidLint, MidText) [read].
  - The unit basis writes `Ty.datatypes` (`lib/compiler/driver/unitbasis.sml:2698`) as it wrote the list, element by
    element in the same order, so that unit files do not change if it can [inferred]; otherwise the unit format's
    version moves once, with M7's.
* **What does not land:** a side table of facts with a generation (D3 A).
* **Starts from:** the users' halves of `results/E2/M-tomid.patch`, of `M-lowerfacts.patch` (its lower, rep and
  results hunks) and `M-lowercase.patch`; `M-tyfacts.patch` shows what each user needs, not where it now lives.
* **Done when:** byte-identical, unit files included (or their version moved with M7's, and every unit file the same
  from one compile to the next); `list`, `args`, `sparse` held in mid and lower; the bootstrap's compile about 1.7%
  fewer instructions (E2: the side table's gain; the vectors' measured here).
* **Touches:** `lib/compiler/core/ty.sml`, `tomid.sml`, `midtext.sml`, `midcanon.sml`, `expand.sml`, `simplify.sml`,
  `midlint.sml`, `lib/compiler/backend/lower.sml`, `rep.sml`, `results.sml`, `lowshapes.sml`,
  `lib/compiler/driver/unitbasis.sml` (and `tools/codecs/` if the codec changes), `lib/compiler/elab/elaborate.sml`.

### M6. Simplify (D2 B; size, about 100 lines [estimate]; after M4, M5)

* **What:**
  - D2 B: MatchComp puts the body of a rule that the tree reaches once in its leaf, so that no chain of joins reaches
    Simplify (`lib/compiler/core/matchcomp.sml:683`), with every pinned bytecode and count re-recorded in the same
    commit (the order of a closure's captures changes in 80 of 401 `tests/lang` programs, 188 of 240 `tests/basis`
    programs and every benchmark, E2).
  - rhc's chain of nested functions: `callOnce` asks `calledHere` before taking a census of the body
    (`lib/compiler/core/simplify.sml:1586,1589`), and `keepFun` weighs by `sizeAtMost` (`:1546`) (E2's `simpfun`,
    +2/-2).
  - The equality helpers and the known-tag test through M5's vectors (`:244-251,324-334,358,968-987`); the off-path
    cubic, `TagNot` as a set and the merge of cases (`:1412,1437,1442`; 30-50 lines, not prototyped).
  - `flattenJoin`'s walk of the scope for each tuple parameter (`:1794`, `:1804`; not prototyped); the census after an
    inlined call (`:1357`), checked with a chain of local functions each called once.
  - rhc's shared terms at -O2 that E2's fixes leave (E5): Simplify 1.38 on `fn` and `case` and 1.30 on all seven
    classes, Lower 1.35 on `ofint`, and Simplify's jump from 9.7e6 to 3.9e8 instructions on `ofint` between 5,000
    and 10,000 constants, before and after the fixes; their cause is not found.
* **What does not land:** D2 A's one walk over a chain of joins in Simplify; a chain of joins that inlining or another
  front end makes stays quadratic there (D2's C, if one is ever found).
* **Starts from:** the part of `results/E2/M-v2.patch` not in `M-matchcomp.patch`; `M-simpfun.patch`; the part of
  `M-simpfacts.patch` not in `M-tyfacts.patch`, moved onto M5's vectors.
* **Done when:** the pins re-recorded in the commit that changes them, and nothing else moved: `tests/perf`'s run
  counts unchanged, the compiler's run within 0.1% of instructions (E2: 0.05%); `fn`, `args`, `mixed` held in
  simplify; -O1 without `trees` held in simplify; rhc's `case` and `decl` deriving Ord (E2's rhc programs) held in
  simplify; the cause of rhc's -O2 shared terms found, and each held or left in `expected.tsv` with its cause.
* **Touches:** `lib/compiler/core/matchcomp.sml`, `lib/compiler/core/simplify.sml`, every pinned bytecode and count
  (`tests/`, `examples/benchmarks/count-budgets.tsv`).

### M7. The unit basis, the REPL and the language server (D6 C, D7; size, about 300 lines [estimate]; after M3, M5)

* **What:**
  - D6 C: `Ast.coninfo` carries its datatype's stamp (`lib/compiler/frontend/ast.sml:56`), set in the eleven places
    that make a constructor's information (in `lib/compiler/elab/elaborate.sml`, `env.sml`, `exhaust.sml`,
    `astlint.sml` and `lib/compiler/driver/unitbasis.sml`) [read]; written in unit files as its type's anchor and
    mapped back when a unit is read, as type names are (`lib/compiler/driver/unitbasis.sml:591-601`); left out of the
    fingerprints (`fpConinfo`, `:716-720`, writes the name and the tag only).
  - The sibling list shared by that stamp, through a keyed form of `Shared` in the codec description
    (`tools/codecs/compiler.sml:41,364`, the emitter), the writer regenerated
    (`lib/compiler/driver/unitbasis.sml:2032,2070-2089,2110,2116`).
  - The unit format's version moves (`lib/compiler/driver/unitbasis.sml:78`), once with M5's if M5 changes the format.
  - The invariant, one stamp one sibling list, stated where `siblings` is made (`lib/compiler/elab/elaborate.sml:2051`)
    and checked at `--lint=2`.
  - `layoutOf` by merge sort (`lib/compiler/driver/unitbasis.sml:525-536`); the analysis engine's `origin` by a map
    (`lib/compiler/api/analysis-engine.sml:676`).
* **What does not land:** the stamp derived from a constructor's scheme (D6 A).
* **Starts from:** `results/E2/F-unitkey.patch` (the sharing by a derived stamp, in a hand-edited writer), the part of
  `F-layoutof.patch` that is not its own copy of `Types.sortBy` (M3's), `F-analysis.patch`.
* **Done when:** unit files written again once under the new version, and from then on every unit file the same from
  one compile to the next (E2's 86 programs in units, the bootstrap in units); a unit written before the change refused
  by its version, not misread; `make check-codecs`; the nightly cache tiers (`make test-cache-mutants`) pass;
  `decl`, `sig` and `fn` held on `--units`, the REPL and the language server (with M3).
* **Touches:** `lib/compiler/frontend/ast.sml`, `tools/codecs/`, `lib/compiler/driver/unitbasis.sml`,
  `lib/compiler/elab/elaborate.sml`, `env.sml`, `exhaust.sml`, `astlint.sml`, `lib/compiler/api/analysis-engine.sml`.

### M8. The lints (D7; size, about 150 lines [estimate]; after M5)

* **What:** MidLint's `Case` by a table of tags (`lib/compiler/core/midlint.sml:551-572`); LowShapes' `Switch`, `meet`
  and `declared` (`lib/compiler/backend/lowshapes.sml:122-131,166-186,532-535`; `meet`, `:122-131`, not prototyped);
  LowLint's dominance by binary lifting (`lib/compiler/backend/lowlint.sml:113`); LambdaLint's `conArg` through M5
  (`lib/compiler/core/lambdalint.sml:55`); AstLint's `sortLabels` by merge sort with each label's key made once
  (`lib/compiler/elab/astlint.sml:125-136`).
* **Starts from:** the part of `results/E2/M-lints.patch` not in `M-tyfacts.patch` (+94/-15 with it), the part of
  `F-astlint.patch` that is not its own copy of `Types.sortBy`.
* **Done when:** every lint still reports what it did on `tests/ir`'s and the lint tests' broken programs; `--lint=1`
  and `--lint=2` held on every shape; the bootstrap's compile at lint 2 cheaper than after M5 (E2: M-all's lint-2
  bootstrap is 6.2% cheaper; the lints' own share was not measured, about 3% [inferred]).
* **Touches:** `lib/compiler/core/midlint.sml`, `lib/compiler/backend/lowshapes.sml`,
  `lib/compiler/backend/lowlint.sml`, `lib/compiler/core/lambdalint.sml`, `lib/compiler/elab/astlint.sml`.

### M9. Dispatch at run time (D4 C, D5; size, about 550 lines [estimate]; after M4, M5)

* **What:**
  - A column of 32 or more int or char constants (word constants too: not prototyped) sorted once and split into dense
    runs, with the density Lower uses for tags; each run of 32 or more through a `SWITCH` that takes an int, a halving
    on the sorted constants between runs and for the rest (`int_lt`, `char_lt`), as `stringSwitch` halves strings
    (D4 C; E4: the common design, a jump table per dense chunk and a binary search between them).
  - The `SWITCH` on an int: today it stops the VM on anything but a constructor (`runtime/register/reg_cases.h:552-566`,
    "SWITCH on non-constructor"). Either `SWITCH` takes an int or a char as its index, with Lower first subtracting
    the run's lowest constant by an operation that cannot raise, or a new opcode carries that base as an operand;
    M9 chooses, on the stack VM (`runtime/stack/interp_cases.h:395-407`), the register VM, both JIT tiers
    (`runtime/register/jit/emit.c:1132-1153`), runeopt (`src/opt/x64.sml:701-716`) and the loaders. A new opcode, or
    a change of an operand kind, moves the ISA's fingerprint (`src/isa/isagen.sml:53-74`): every `.rbc` and image is
    made again once [read].
  - D5: a sparse `Case` keeps today's density below 32 arms, and from 32 arms uses a table with holes up to 8 slots an
    arm, a halving beyond (`lib/compiler/backend/lower.sml:704-736`). The thresholds are named constants.
* **Starts from:** `results/E3/E3-dispatch-min32.patch` (the halving) and the table test of
  `E3-dispatch-holes8.patch` (`top < 8n+8`), restricted here to 32 arms or more, which no prototype does; both
  against `fb0af07f2`: the MatchComp half rebased on M4's one-pass grouping, which it duplicates, and the Lower half
  on M5's `caseOf`. No prototype has the `SWITCH` on ints.
* **Done when:** the compiler a build of `rune.build` makes byte-identical, measured (E3 measured it at a threshold of
  32 without the holes or the int switch); E3's drivers: `ofint` at 10,000 at most 35 bytecode instructions a call
  (E3: a constructor `SWITCH` costs 27, the halving 64), `ofchar` at 256 at most 35, `sparse` at most 30; every
  driver prints the same sum on every engine (stack VM, register VM with the JIT off and on and at tier 2, runeopt);
  the drivers added to `tests/perf` with their counts; `make test-portability` and `make test-windows` (the runtime
  changes).
* **Touches:** `lib/compiler/core/matchcomp.sml`, `lib/compiler/backend/lower.sml`, `low.sml`, `regs.sml`, `stack.sml`,
  `src/isa/` (if the ISA changes), `runtime/stack/interp_cases.h`, `runtime/register/reg_cases.h`,
  `runtime/register/isa_regs.c`, `runtime/stack/isa_stack.c`, `runtime/register/jit/emit.c`, `src/opt/x64.sml`,
  `src/opt/rbc.sml`, `tests/perf/`.

### M10. Past 65,536 constructors (D10; size, about 100 lines [estimate]; after M1, M3)

* **What:**
  - The loaders accept a nullary constructor's tag up to 2^30 - 1 in `CON0` and `JUMPIFNOTTAG`, and every other tag
    up to 65,535 as now (`runtime/register/isa_regs.c:24`, `runtime/stack/isa_stack.c:169`, `src/opt/rbc.sml:268`),
    told apart by the opcode as `E6-B.patch` does; the bounds in `runtime/value.h` (`TAG_BOXED_MAX`, `TAG_IMM_MAX`).
    No operand kind changes: the ISA fingerprint hashes the kinds' names (`src/isa/isagen.sml:53-74`), so a split of
    `Tag` would make every .rbc and image stale; the kind's comment (`src/isa/isa.sml:18`, "0 to 65535") is updated.
  - `Types.tagNames`' rule for a datatype of more than 65,536 constructors: those with an argument first, then the
    nullary ones, each by name; the same in every specification; more than 65,536 with an argument refused, the
    constructors bound all the same so that no use of them errs again (E6 found the prototype's refusal cascading).
    The bound 2^30 - 1 = 1,073,741,823 is written so that a 31-bit host's `int` holds it: no literal 1073741824 in
    the compiler's sources (E6's prototype has one).
  - Mid's reader (`lib/compiler/core/midtext.sml`) refuses a boxed tag above 65,535 in Mid given as text (rhc,
    `tests/ir`); not prototyped.
  - Lower splits a `SWITCH` past its table's limit of 1,000,000 (`runtime/register/isa_regs.c:30`), or the limit is
    stated as the bar.
  - M1's check of tag operands lets a nullary tag through to 2^30 - 1; the `dec.datatype` row of `docs/language.md`
    (`:73`) states the limit.
* **What does not land:** a wider `contag` (D10 C, D).
* **Starts from:** `results/E6/E6-B.patch` (+43/-8; its `lib/compiler/elab/types.sml` and `elaborate.sml` half,
  `E6-tags.patch`, is a diff against E2's `pfm-all2` tree, that is against M3's F-tagnames and F-ddatatype).
* **Done when:** `fn`, `mixed` and E3's `drive-fn` at 100,000 run on every engine (stack VM, register VM with the JIT
  off, on and at tier 2, runeopt) and count as E6 measured; `args` at 65,537 is refused with the message and nothing
  else; an image holding a large nullary tag saves and restores; `tests/perf` and the bootstrap's counts unchanged;
  `make host-builds` and `check-cross` pass; M1's nightly runs every shape at 100,000.
* **Touches:** `runtime/value.h`, `runtime/register/isa_regs.c`, `runtime/stack/isa_stack.c`, `src/isa/isa.sml` (the
  comment only), `src/opt/rbc.sml`, `lib/compiler/elab/types.sml`, `elaborate.sml`, `lib/compiler/core/midtext.sml`,
  `lib/compiler/backend/lower.sml`, `docs/language.md`.

### M11. rhc on the shared passes, and the hand-over (the brief; size, about 50 lines [estimate]; after M2, M5, M6)

* **What:** rhc's Haskell shapes in the guard, held on its shared stages only (`mid` onwards: M1's per-stage counts)
  at -O1; at -O2 their shared stages stay listed in `expected.tsv` (Simplify 1.38 on `fn` and `case`; the `ofint`
  term) until M6 finds why. *Appendix: rhc's front end* handed to the haskell2010 campaign with E5's reproducers, as
  the brief asks. No change to `lib/language/haskell` or `src/rhc`.
* **Done when:** rhc's stages from `mid` onwards held at -O1 for `fn`, `case`, `record` and derived Eq (E5's
  programs); the haskell2010 campaign has the appendix.
* **Touches:** `tests/scale/`, `tests/runner/`.

## Testing

- **The guard (M1)** holds growth per stage: every shape at 2,000 and 8,000 on every path, each stage's instructions
  and bytes allocated, ratio under 6; `tests/scale/expected.tsv` names each (shape, path, stage) still quadratic and
  shrinks with each milestone. `make check` compiles the shapes and paths that have no listed stage; the nightly
  compiles the others, and compiles and runs every shape at 100,000 (D10's bar) under `--stack-size 67108864`.
- **Byte-identical gates** (each milestone's *Done when*) hold that nothing else moved: the bytecode, exit status and
  stderr of every `tests/lang`, `tests/errors`, `tests/basis` and misc compile (`results/E2/lists/misc.list`), the unit
  files of E2's 86 programs in units (`results/E2/lists/units.list`) and of the bootstrap in units, `tests/ir` at
  `--lint=3`, and the bootstrap at lint 0 and 2. E2 ran them as `results/E2/scripts/gate.sh`, `units-gate.sh`,
  `ir-gate.sh`, `boot.sh` and `boot-units.sh`; M1 makes them a script in the tree that a milestone runs against its
  parent commit.
- **Warnings and witnesses** are part of the gate: M3's redundancy check on tuples and M4's split must name the same
  missing case as before (E2's gates compare stderr).
- **The lints check the fixes.** `make check` compiles at `--lint=2`; M7 adds a check there of its invariant (one
  stamp, one sibling list).
- **Where output changes on purpose** (M6, M5, M7, M9, M10), the milestone re-records what moves in the same commit and
  shows that nothing else did: `tests/perf`'s run counts, the compiler's run, and, for the unit format, every unit file
  the same from one compile to the next.
- **Run-time dispatch (M9)** is held by E3's drivers on every engine (stack VM, register VM with the JIT off and on,
  runeopt), each printing the same sum, and by their counts in `tests/perf`.
- **rhc (M11)**: E5's Haskell shapes, held on the shared stages at -O1 (at -O2 listed until M6 finds why); `make
  test-rhc` and the hs tiers for its output.
- **The hosts**: `make host-builds` and `check-cross` for every milestone that touches the compiler's sources, since
  the fixes use maps and arrays the hosts must build (E2 did not build them: [inferred] yes), and M10's bound must fit
  a 31-bit `int`.

## Relation to the other plans

- **Lifting-limits** (`docs/plans/lifting-limits.md`, merged): its M2 made the redundancy check linear in a column of
  constructors and found the costs this roadmap takes up (*At the close*, M2). Its budgets stay as they are; M3
  extends its index to tuples [read].
- **The performance roadmap** (`docs/plans/performance.md`) measured scaling in signatures and functors (its E19) and
  made signature matching's sort a merge sort (`lib/compiler/elab/sigmatch.sml:273-283`); this roadmap does the same
  for the datatype's own elaboration [read].
- **The IR roadmap** (`docs/plans/performance/ir-and-optimization.md`, a brief): whatever it makes of Mid and Low, M1's
  guard is the constraint it inherits, and M4 to M6's rule (no walk of the rest per element) applies to its passes.
- **haskell2010** (`docs/plans/language/haskell2010.md`, its integration branch): owns rhc's front end and receives
  *Appendix: rhc's front end*. It changes `lib/compiler/backend/prims.sml`, `opcodes.sml` and `regcodes.sml`, the
  register VM's fast primitives, both JIT tiers and runeopt; M9's `SWITCH` on ints (D4 C) touches the JIT, runeopt and
  perhaps the opcodes too, so whichever of the two merges second resolves the other's edits. M2, M5, M8 and M10 touch
  other files of `lib/compiler/backend` [read].
- **Heap layout** (`docs/plans/heap-layout.md`): keeps the header's `pad` byte for a descriptor of raw fields (its D1
  B's second half, undecided; `runtime/value.h:114`); D10's option C would take it [read].
- **Compiler determinism** (`docs/plans/compiler-determinism.md`): the guard's counts rest on it.
- **The Basis's lists and the bounded stack** (`docs/plans/performance/basis.md`): D8 keeps the passes' recursion
  because E1 measured it linear and small.

## Risks

- **A fix that changes output silently.** Every site's linear form must reproduce the old order exactly: tags, sibling
  lists, the arms' order, the rows' order in each branch, the warnings' witnesses. E2's gates found none [counted]; the
  gates stay in each milestone.
- **The vectors' writers (D3 B).** Every writer of `Ty.datatypes`, the five direct ones included, must build the new
  form; one missed is a type error in the compiler's own build, not a miscompile [read].
- **The unit basis's invariant (D6 C).** Sharing by stamp is wrong if two constructors of one stamp ever have
  different sibling lists; carrying the stamp does not change that. M7 states and checks it; a stamp pickled wrongly
  across units is caught by the version's move and the units gate [read].
- **Format and ISA moves.** M5 and M7 change the unit format and M9 perhaps the ISA's fingerprint: every store, cached
  basis, `.rbc` and image is made again once, and an old one must be refused by its version, not misread [read].
- **Merges with haskell2010.** M9 changes the JIT, runeopt and perhaps `lib/compiler/backend/opcodes.sml` and
  `regcodes.sml`, which the haskell2010 branch also changes (`dd262a7ab`..): whichever merges second resolves the
  other's edits [read].
- **The guard's constant.** A ratio bound catches growth, not a large constant (a site that is linear but slow passes
  it; none was measured in Rune) [inferred]; the nightly's 100,000 runs give the absolute check.
- **Hosts.** The fixes were built only by Rune; a host that lacks a structure they use breaks `check-cross`
  [inferred: they use the Basis and `lib/compiler/util` only], and a literal past 2^30 - 1 breaks a 31-bit host
  (E6's prototype has one).
- **D10.** Any wider tag touches the header, the loaders, the JIT and runeopt, which other campaigns also change
  [read].

## Measuring

- Counts, not times: `runevm --count` (instructions, bytes and objects allocated) with `RUNE_CACHE=`, paths of one
  length, a new output file each time (`docs/plans/compiler-determinism.md`); per stage, E1's 8-line instrument
  (`results/E1/stage-instructions.patch`) or E5's (`results/E5/pass-instructions.patch`), which M1 makes a flag of
  `--pass-stats`.
- Two measures of the bootstrap, which are not comparable. **The bootstrap's compile** is the bootstrap budget's
  compile (`tests/runner/budgets.sml`: `rune.plan`'s files, `--target=registers`), 2,680,359,705 instructions at
  `fb0af07f2` (E2, `results/E2/scripts/boot.sh`) [counted]; the 7.4%, 5.3% and 1.7% gains and the 0.3% bar are of it.
  **A build of `rune.build`** is E3's whole build (`--build rune.build --whole --no-cache`, by ba-base's compiler with
  E1's instrument), 5,109,742,340 instructions (`results/E3/boot/`) [counted]; E3's 0.049% and 0.015% are of it, and
  "the compiler it makes" is the compiler that build makes.
- Growth as the ratio between N and 4N and its exponent; "linear" is an exponent of at most 1.15.
- Other compilers by `perf stat -e instructions:u` of the whole process tree (E4).
- Times only as indications: this machine ran at a 1-minute load of 20 to 38 for most of the experiments (5 to 39 in
  all), and the same compile of `fn` at 10,000 took 23.6 s at load 26 and, in a run whose output was not kept, 10.4 s
  at load 5 (E1) [timed, load 5.2 and 26].
- Where the experiments' tools are: the generator `results/gen/gen-adt.py`; E1's run scripts and LSP oracle harness;
  E2's gate scripts and prototypes; E3's drivers; E4's per-compiler scripts; E5's rhc scripts. All under
  `~/.cache/claude-rune-drafts/big-adts/results/`.

## At the close

The milestones were built from 2026-12-01 to 2026-12-06 by five agents, each in worktrees of its own (a usage limit
stopped them from 2026-12-02 to 2026-12-05). Each milestone's branch was merged into `big-adts` as it became ready
(M3, M4, M2, M5, M1, M1b, M6, M8, M10, M11, M7, M9), the later ones after merging `big-adts` into themselves, and a
merged tip was checked in a fresh worktree before it was pushed: `make check`, and the targets its changes ask for
(`check-cross`, `test-portability`, `test-windows`; at the last tip also `check-codecs`, `check-isa`,
`test-incremental`, `test-cache-mutants`, `test-rhc`, `test-register-jit`, `test-opt`, `test-native`, `test-stress`,
`test-register-asan`). Apart from load (the two `err.ty_astra-inference-limit` timeouts of SML/NJ's error tests, and
WSL's interop timing out on `test-windows`, `UtilAcceptVsock: accept4 failed 110`, each passing run again alone), the
gates failed twice: on M1's merge, where four tests met M2 to M5 (fixed in M1b), and on the last merge, where M9's
three dispatch drivers read the units loader's arguments as their count (`655feb5b1`). Implementing it found five more
defects (8 to 12, *Appendix: defects*) and three more sites (*Appendix: every site*, the last rows).

### What it gives

- **The guard's list** held 401 (shape, path, stage) rows when M1 landed and holds 3 at the close
  (`tests/scale/expected.tsv`); none is a site of Rune's passes that this roadmap plans: `ofstring` at 100,000
  (Registers' stack, the owner's, below) and Simplify on rhc's `fn` and `case` at -O2 (rhc's inline cap, *Appendix:
  rhc's front end*, site 12). Every other shape and path holds its ratio under 6, per stage, in `make check` or the
  nightly [counted].
- **At 100,000** constructors (65,536 for `args`, `eqargs` and `sigopen`, whose every constructor carries an argument)
  every shape but `ofstring` compiles at -O1 under the guard's 64 MiB stack and runs, each in 1 to 8 s at load 2
  (`make scale-nightly` on `54513adec`, whose compiler `655feb5b1` keeps: 21 of 21) [timed, load 2]. `fn` compiles in
  1.91e9 instructions (10.9e9 at 10,000 before), the declaration alone in 6.47e8 (390 s at 50,000 before), `ofint` in
  3.02e9 (a compile error at 3,000 before), `mixed` in 2.65e9 (`~/.cache/claude-rune-drafts/big-adts/close/big/`)
  [counted].
- **The bootstrap's compile** (*Measuring*: `fb0af07f2`'s sources, `--target=registers`, no cache) takes
  2,458,355,699 instructions by the last tip's compiler against 2,680,232,824 by the base's (`bc1c224e9`): 8.28% fewer
  (E2's prototypes: 7.4%), and 5.77% fewer bytes allocated; at lint 2, 5.97% fewer (5,743,130,970 to 5,400,194,348).
  The compiler it makes is 4,274 bytes smaller (5,576,143 to 5,571,869) [counted] (D2 B's captures and M9's dispatch
  [inferred]).
- **Dispatch** (M9; instructions a call on the register VM, against the base): a match on 10,000 int constants 24
  (14,101), on 256 chars 26 (410), on 1,000 sparse constructors 25.2 (204), every 20th of 1,000 or 10,000 constructors
  by halving 40.2 or 49.9 (72.8 or 510.8); every engine prints the base's sums [counted].

### What was built against what was planned

- **M1** (D1 B, D8 A), as planned, with three additions: a `SWITCH` of more than 1,000,000 arms refused at code
  generation; defect 6's other half, in the native runtime's restore; and a compile of every shape at 50 in `make
  check`. The gate scripts became `bin/rune-test gate` (`tests/runner/gate.sml`). The list was first measured on M1's
  base; M1b measured it again once M2 to M5 had merged, and held defect 1 by `scale/tags` (70,001 generated
  constructors) in place of two `.mid` tests that M5's reader refused. The bootstrap +0.018% (the tag check in
  `resolve`). The REPL path measures the compile only.
- **M2**, as planned, except that `low.sml` is unchanged: Registers keeps a bool a block for its loop heads. The
  bootstrap -5.38% (E2 said 5.3%); `tests/perf/bootstrap.budget` re-based.
- **M3** (D9), as planned; the bootstrap -0.018%. Its Touches missed `tests/runner/cachemutantlist.sml` (mutant A4).
  It found the site of a first column that is a variable in every rule (below; F2 after the close).
- **M4** (D4, the compile), as planned, except that whether a constructor has an argument comes from the rows'
  `coninfo`, not from a vector built at each split (which made `pair` quadratic). A column of constants that go through
  a function (`_overload ... via`) is split as before (*Gaps*), and wide ones made about 2N^2 globals (defect 8, F1
  after the close). The bootstrap -0.68%.
- **M5** (D3 B), as planned; the unit format did not change. The bootstrap -1.31% (the roadmap said about 1.7%: that
  was D3 A's side table). MidText now refuses a datatype's constructors not written in the order of their tags
  (`tests/ir/mid-read-tags.mid`); a commit that let it read sparse tags in order (`b3490798b`, on `bai-m6`) was
  reverted and can be picked.
- **M6** (D2 B), as planned, and one site more: `calledHere` now stops at a use that is not a call (the term of
  rhc's -O2 `ofint`). D2 B moved the pinned bytecode once (80 of 401 `tests/lang` programs, 188 of 240 basis,
  8 misc, 3 `tests/ir` dumps), no run count. The bootstrap -1.04%.
- **M7** (D6 C, D7), as planned: the stamp in each constructor's information, `SharedBy` in the codecs, the unit
  format's version 23 to 24, its invariant checked at lint 2. It touched one line of `astlint.sml` (M8's file). The
  REPL's totals, which also compile a printer of N arms at lint 1, held only once M6 and M8 had merged.
- **M8** (D7), as planned, and LowShapes' memory at -O0 with the lints on a two-column match (defect 9), held by a
  new path of the guard, `O0lint2`. The bootstrap at lint 2 -0.28%.
- **M9** (D4 C, D5), as planned: a new opcode `SWITCHINT` (the ISA's fingerprints move: stack `00b83124` to
  `00f9a5a6`, register `002a62f3` to `00c8d2a8`), runs of 32 or more int or char constants from 0 to 2^30 - 1 by
  table, sparse constructors by a table with holes or by halving from 32 arms. Negative runs are left to halving (a
  unit's Mid keeps a `Case`'s keys as naturals; F3 after the close). It had to touch `lambda.sml`, `lambdalint.sml`,
  `tomid.sml`, `mid.sml`, `midlint.sml`, `regverify.sml`, `lowlint.sml` and `lowshapes.sml` (a `Switch` on values in
  Lambda and Low), which its Touches did not list. What moved, on purpose: `exp.case_int_switch`, `exp.case_sparse_tags`,
  `ty.exhaustive_constructors-1000`, `dec.fun.clauses_astra-function-clause-many` at -O1 and -O2, the three dispatch
  budgets in `tests/perf`, `tests/ir/trees-values`, five benchmarks' bytecode. The bootstrap +0.046% (lint 2 +0.026%).
- **M10** (D10 B), as planned, except that the limit of 1,000,000 arms of one `SWITCH` is stated, not split (a
  `SWITCH` has no base to offset by). The bootstrap +0.0015%.
- **M11**, as planned, measured through rhc's Mid (`rhc --dump-after=coretomid`, then `rune --pass-stats=count
  --read-mid`; rhc has no counts per stage): within 0.21% in instructions of a counting rhc. At -O2 nothing grows at
  500 and 2,000, so `fn` and `case` are measured at 5,000 and 20,000, nightly. M6 had already found half of rhc's -O2
  term (`calledHere`); the rest is rhc's inline cap (`lib/language/haskell/coresimplify_simp.sml:81`), handed over
  (*Appendix: rhc's front end*, *After big-adts*).

### After the close: three fixes the owner asked (F1 to F3)

The owner read *At the close* on 2026-12-06 and asked for three fixes, and for the column of constants made through a
function to be recorded as a gap (*Gaps*, `e42cfe20a`). Each fix was built in a worktree of its own from `245afcdca`
(`bai-f1` to `bai-f3`), merged into `big-adts`, and the merged tip `f58a19c05` checked in a fresh worktree as before:
`make check` (33,616 tests) and `check-codecs`, `check-isa`, `check-templates`, `test-incremental`,
`test-cache-mutants`, `test-rhc`, `check-cross`, `test-register-jit`, `test-opt`, `test-native`, `test-stress`,
`test-register-asan`, `test-portability`, `test-windows` and `scale-nightly` (22 of 22, `wildfirst` at 100,000 in
10.7 s) passed the first time; `test-int64` failed only defect 14's three runs [counted].

- **F1, wide constants** (defect 8; `df419909e`, merged as `5d6175801`). MatchComp asked whether a row's constant is
  written as itself by making it (`literal`, through `sconExp`), which for a `WideString` or `WideChar` hoists a new
  global each time; `same`, `other` and `stringOf` now ask `itself`, which makes nothing and gives the same answer for
  every constant [read]. A match on N such constants makes N globals: at N = 256, -O1, the compile takes 7.79e7
  instructions (4.32e9 before), the bytecode 81,552 bytes (23,195,280), and the program's run 193,126 instructions and
  0.43 MB (95.8M and 210 MB); -O0 is unchanged [counted]. The decision tree is the same (the same tests in the translate
  dumps). Output moved only where a program has such a match: `tests/lang/lex.string_wide_ddd` and
  `ty.overload.literal_wide` (smaller bytecode, the same printed output) and the new `tests/perf/dispatch_wide` (64 wide
  strings, budgets on both engines, which the old compiler's 4,519,860 instructions break). The bootstrap's compile is
  the same to the instruction. The column is still split one constant at a time (*Gaps*).
- **F2, a first column that is a variable in every rule** (`1d5db3bf5`, the guard's shape `2bea5ba86`, merged as
  `b58c6c651`). The redundancy check (`lib/compiler/elab/exhaust.sml`) made the default matrix of every earlier rule
  again, and scanned it, for each rule whose first pattern is a variable or `_`: R^2. It now keeps that matrix beside
  the first column's index, as an index of its own, given the wildcard rows added since it was last asked; the default's
  default is kept the same way. Rows are given only when a rule asks, so a match that never asks counts the same steps
  as before. A late rule with a constructor or constant in the first column is handled; a first column whose
  constructors come to cover the whole datatype after many wildcard rows is not (from then on each wildcard rule is
  checked under every constructor, as before). `--typecheck-only` at 1,000, 2,000, 4,000 and 8,000 rules: 2.47e7,
  4.35e7, 8.17e7, 1.60e8 instructions (6.00e7, 1.86e8, 6.54e8, 2.46e9 before); at 100,000, -O1, under the guard's 64 MiB
  stack, 3.25e9 instructions (refused before: "match analysis exceeds 100000000 steps") [counted]. The guard has a new
  shape, `wildfirst` (`rune-generate adt wildfirst`), on every path, none of its stages listed; the largest exponent of
  a stage from 2,000 to 8,000 is 1.09, from 8,000 to 100,000 at -O1 1.05 [counted]. Every warning and witness is the
  same byte for byte (the gates, a new test of 1,000 rules under `--match-work=40000` that the base refused, and 6,000
  random matches checked by both compilers); `--match-work` counts differ in 376 of 1,071,878 matches of the gates'
  compiles (358 fewer steps, 18 one more). The bootstrap +0.027%.
- **F3, `SWITCHWORD`, and `SWITCHINT` below 0** (`11b324493`; `Pickle.int` `438d2ac28`; merged as `f58a19c05`). A new
  opcode, `SWITCHWORD` (stack `SWITCHWORD n b`, register `SWITCHWORD s n b`: the word less b, unsigned, through the
  table of n JUMPs after it, or past them), on both VMs, both JIT tiers, runeopt and the loaders' checks; the ISA's
  fingerprints move once more (stack `00f9a5a6` to `005813cf`, register `00c8d2a8` to `007de7ab`). MatchComp groups a
  column of 32 or more word constants as M9 groups ints, and dispatches dense runs by table, halving between them with
  the word compare: `word`, `Word8`, `Word16` and `Word32` (which are `word` in Lambda and Mid, and immediates on every
  host the VM runs on), from 0 to 2^30 - 1; `Word64` and words of 2^30 or more by halving only. Runs of ints now go by
  table from -2^30 to 2^30 - 1, runs that span 0 included: a value `Case`'s keys are signed in Mid, its text and the
  unit's Mid (zigzag), so the unit format's version moves from 24 to 25; the unit files are the same length (no `Case` a
  unit file carries has a key of 64 or more). `Pickle.int` now zigzags without making the number's double, which a key
  of -2^30 or 2^30 - 1 would overflow on a host of 31-bit ints (SML/NJ's 32-bit build); it writes the same bytes. A call
  of `tests/perf/dispatch_negint` (1,000 ints from -500 to 499) takes 26.0 instructions on the register VM (53.25
  before), of `dispatch_word` (1,000 words) 32.5 (1,660.4) [counted]; every engine prints the same sums. Bytecode moved
  only where a program has such a column: `exp.case_int_switch` (its run from -20 is one table now), the new
  `exp.case_negint_switch`, `exp.case_word_switch`, `dispatch_negint`, `dispatch_word`, `tests/register/int64-switch`,
  and the DLX simulator's decode in `examples/benchmarks` (44 `Word32` opcodes, one `SWITCHWORD`). The bootstrap
  +0.0036% (lint 2 +0.026%), and the compiler it builds is the same byte for byte (the compiler has no such column). It
  fixed a defect of M9's on the way (13) and found one older than big-adts (14).

### Gaps

What this roadmap leaves quadratic on purpose, as the owner decided.

- **A column of constants made through a function** (the owner, 2026-12-06). A type registered with `_overload ...
  via f` makes each of its literals by applying f to the literal's text (once, at the program's start, for a wide
  string or character; where it is used, for the others): `IntInf` (through f past the immediates, through a
  conversion from `int` within them), `Position`, `SysWord`, `WideString` and `WideChar` in the Basis (`Real32` too,
  which no pattern names), and any type of a program's own. The compiler does not know f, so two
  constants written differently may be one value: MatchComp cannot group such a column, and splits it one constant at
  a time, keeping every row of another constant in both branches (`lib/compiler/core/matchcomp.sml:853-880,901-919` at
  `245afcdca`). A match on N such constants is quadratic to compile and tests them one after another at run time. It
  stays: such matches are rare, and generated code matches on `int`, `char`, `string` and `word`, which are linear.
  What would close it: for the Basis's own types, whose literals are equal exactly where their values are (digits for
  `IntInf`, `Position` and `SysWord`; code points for `WideString` and `WideChar`), group by that value as M4 groups
  ints and dispatch by halving with the type's comparison; a type of a program's own would stay as it is. No shape of
  the guard holds it.

### For the owner

1. **The merge.** `big-adts` merges into master as it stands; the brief, untracked in the main tree at
   `docs/plans/performance/big-adts.md`, is in the way and must be set aside first (it is quoted in *The request*).
2. **Registers' stack at 100,000 string constants (D8).** `ofstring` at 100,000 compiles under runevm's default 1 GiB
   stack and runs, but needs 64 to 80 MiB in Registers, past the guard's 64 MiB: `List.tabulate` at
   `lib/compiler/backend/regs.sml:405` recurses once per block, 144 bytes a frame, and `ofString` has 498,764 blocks,
   149,382 of them copies of `stringSwitch`'s one-jump default block (defect 10). Options: a tabulate that does not
   recurse (D8 B for one pass); the guard's bound raised; or the row left listed. Fewer copies of the default block
   would also shrink the code.
3. **Wide constants** (defect 8): a match on N `WideString` or `WideChar` constants made about 2N^2 globals at -O1;
   fixed after the close (F1), which changed such programs' bytecode, not what they print.
4. **Two sites left** (*Appendix: every site*, the last rows): a first column that is a variable in every rule, which
   lifting-limits' M2 left out (a choice of column other than the first); and a column of constants through a
   function. The owner asked on 2026-12-06 for the first to be fixed after the close (F2), and the second recorded as
   a gap (*Gaps*). F2 leaves one case of the first as it was: a first column whose constructors come to cover the
   whole datatype after many wildcard rows.
5. **Departures to confirm:** M2's bool a block, M4's arguments from `coninfo`, M5's reader refusing tags out of order
   (or pick `b3490798b`), M10's stated `SWITCH` limit, M11's -O2 sizes; the files M3, M7 and M9 touched beyond their
   Touches; F3's MidLint, which checks no range on an int's or a char's keys (MatchComp's bounds and Lower's guard
   hold it, and rhc makes no value `Case`), and its rewrite of `Pickle.int` (the same bytes), which its brief did not
   list.
6. **An older failure** (defect 14): `make test-int64` fails `rt.div_constant` on `runevm-rawhomes` with the JIT on,
   as it did at the campaign's base `bc1c224e9`; F3 left it.
7. ***Appendix: rhc's front end*** goes to the haskell2010 campaign; its site 12 is the cap behind the guard's two hs
   rows, which fail with "take it out" once the cap's term is gone.
8. **Clean-up,** once merged: the worktrees `.worktrees/ba-*`, `bai-*` and `bac-*`, the local branches `bai-*` (never
   pushed), the user slice `~/.config/systemd/user/ba.slice`, and the drafts under
   `~/.cache/claude-rune-drafts/big-adts/`.

## References

### Papers

- Lennart Augustsson. Compiling pattern matching. FPCA 1985, LNCS 201.
- Robert L. Bernstein. Producing good code for the case statement. Software: Practice and Experience 15(10), 1985.
- Sampath Kannan and Todd A. Proebsting. Correction to "Producing good code for the case statement". Software:
  Practice and Experience 24(2), 1994.
- Simon L. Peyton Jones. The Implementation of Functional Programming Languages. Prentice Hall, 1987 (chapter 4, by
  Simon Peyton Jones and Philip Wadler, and chapter 5, by Philip Wadler, on pattern matching).
- Peter Sestoft. ML pattern match compilation and partial evaluation. Partial Evaluation, LNCS 1110, 1996.

### Sources (under /home/ruud/reference)

- MLton (`mlton/`): `mlton/ast/ast-atoms.fun`, `mlton/match-compile/match-compile.fun`,
  `mlton/codegen/amd64-codegen/amd64-generate-transfers.fun`, `mlton/backend/packed-representation.fun`.
- SML/NJ legacy (`smlnj-legacy/`: FLINT's `base/compiler/FLINT/trans/matchcomp.sml`) and dev (`smlnj/`:
  `compiler/CPS/convert/switch.sml`).
- Poly/ML (`polyml/mlsource/MLCompiler/CodeTree/`: `IntSet.sml`, `CodetreeFunctions.ML`,
  `CodetreeStaticLinkAndCases.ML`).
- MLKit (`mlkit/src/Compiler/Backend/`: `X64/CodeGenUtilX64.sml`, `CodeGenUtil.sml`, `PrimName.sml`).
- OCaml 4.14.4 (`ocaml4/`: `typing/parmatch.ml`, `lambda/matching.ml`, `lambda/switch.ml`, `typing/datarepr.ml`,
  `typing/typedecl.ml`, `utils/config.mlp`) and OCaml 5.5.1 (`ocaml5/`: `typing/typedecl.ml`, `typing/datarepr.ml`,
  `utils/config.common.ml.in`).
- GHC 9.14.1 (`ghc/compiler/GHC/`: `Tc/Deriv/Generate.hs`, `HsToCore/Match.hs`, `Cmm/Switch.hs`,
  `StgToCmm/Closure.hs`; `ghc/rts/include/rts/storage/InfoTables.h`).
- Moscow ML 2.10.1 from `~/.local/rune-hosts/src/mosml-2.10.1.tar.gz` (`src/compiler/Elab.sml`, `Back.sml`).
- The installed compilers E4 ran are named with their versions there.

## Appendix: rhc's front end on many constructors and many arms (for the haskell2010 agent)

This appendix is for the agent that owns rhc's front end (`lib/language/haskell/`, `src/rhc/`). It stands alone:
what was measured, how to reproduce it, and each site with its file and line, its growth and a suggested fix. The
big-adts roadmap does not change these files. It fixes the shared Mid and back end (`lib/compiler/core`,
`lib/compiler/backend`), which rhc reaches through `MidPipeline` (`src/rhc/main.sml:124-139`), and measures what
rhc gains from that (milestone M11 of the big-adts roadmap).

Citations are against `fb0af07f2` (`/home/ruud/rune/.worktrees/ba-base`). Paths without a directory are under
`lib/language/haskell/`. Markers: `[counted]` bytecode instructions or bytes allocated, from `runevm --count` and the
instrumented `--pass-stats` (deterministic); `[timed, load L]` processor seconds on a machine at 1-minute load L
(indications only); `[read]` read in the code, not run. Raw data: `~/.cache/claude-rune-drafts/big-adts/results/E5/`
(`stages.tsv`, `growth.tsv`, `raw/stats/`, `perf/`).

### The finding in short

At the default `-O1`, rhc is quadratic in the number of constructors on every program that matches on them, and
the constant is large: a type of 1,000 constructors deriving Ord takes 8.2e9 instructions and 47.5 GB of
allocation, about 185 s on this machine; deriving Ix, 421 s; a function of 1,000 clauses, 1.5e9 instructions and
6.6 GB [counted; times timed, load 28-33]. Rune's own compiler (`bin/rune`, the SML front end) takes 0.77 s for 1,000
arms [timed, load 20-28]. The costs:

- **rhc's front end** builds Mid's text by string concatenation nested as deep as the match, so `coretomid` allocates
  bytes in N^2 (net exponent 2.00 on every match shape): 36 GB of the 47.5 GB above, and 88 s of processor time; the
  compile took 185 s of wall time [counted; timed, load 28]. CoreLint (between `desugar` and `coretomid`) and the
  desugaring are quadratic too, smaller.
- **the shared Mid passes** (ours) meet the shape the Report's match order makes, N nested two-way cases each behind
  a suspension, and `simplify` is quadratic in instructions (exponent 2.00), `lower` nearly (1.75-1.99): 6.8e9 of
  the 8.2e9 instructions above [counted]. The big-adts roadmap fixes those.
- **rhc's front end without Core to Mid**: desugaring with CoreLint is quadratic on its own (2.26e10 instructions and
  43.8 GB for a function of 20,000 clauses), and checking a function of N clauses is (7.6e9 instructions more than a
  `case` of the same arms at 50,000); with a store, keeping or reading the unit doubles a compile of 2,000 clauses
  [counted].

At -O2, where Sestoft's order and the Core simplifier's case-merge already end in one case of N alternatives, the
chain's costs go (a function of 2,000 clauses: 1.3e9 instructions and 5 s against 5.5e9 and 98 s at -O1), and what
stays quadratic is the desugaring, the Core passes, CoreLint and, on our side, Registers [counted; timed, load 25-26].
So rhc needs both the roadmap's shared fixes and the front-end sites below. The changes that would help most: site 2
(at -O1, group a match's clauses by constructor into one N-way case, as -O2 in effect does), site 1 (build Mid's text
in linear time), then sites 4 and 5 (CoreLint and `caseCon` by sets) and site 9 (derive Eq, Ord, Enum, Ix of an
enumeration by tags) [inferred].

### How to reproduce

Programs (one generator for the whole campaign; `live` makes the value come from `getArgs`, so that no pass folds
the match away; with `--deriving` main applies each class to that value):

    G=~/.cache/claude-rune-drafts/big-adts/results/gen/gen-adt.py
    python3 $G fn 1000 live --lang haskell > Main.hs                      # toString C0 = "C0"; ... (N clauses)
    python3 $G case 1000 live --lang haskell > Main.hs                    # toString x = case x of C0 -> "C0"; ...
    python3 $G decl 1000 live --lang haskell --deriving Eq > Main.hs      # data T = C0 | ... deriving (Eq)
    python3 $G decl 20000 live --lang haskell > Main.hs                   # the declaration alone
    python3 $G record 1000 live --lang haskell > Main.hs                  # C_i { f :: Int }, a selector, an update
    python3 $G pair 1000 live --lang haskell > Main.hs                    # same C0 C0 = True; ...; same _ _ = False
    python3 $G ofint 1000 live --lang haskell > Main.hs                   # ofInt 0 = C0; ...; ofInt _ = C0 (with fn's)

(`--deriving Ord` adds Eq, `--deriving Ix` adds Eq and Ord, as the Report needs.) Compile and count with
ba-base's rhc, under the limits the runs had:

    B=/home/ruud/rune/.worktrees/ba-base
    timeout 600 $B/bin/runevm --count --heap-limit 6000000000 $B/bin/rhc.rbc --share $B/share/rhc \
        --snapshot $B/bin/rhc.layer --no-store --pass-stats [-O2] Main.hs -o out.rbc

Each stage's instructions and bytes, as below, need `pass-instructions.patch` (in the E5 directory: 16 lines added to
`lib/compiler/util/pass.sml`, measurement only): apply it to a checkout of `fb0af07f2`, build with `bin/rune --build
rhc.build -o rhc-meas.rbc` (not make, so that rhc's identity and the snapshot layer stay valid), and run that in place
of `$B/bin/rhc.rbc` with `PASS_INSTRUCTIONS=1`; without it `--pass-stats` gives each stage's processor time. `startup`
is everything before the stage `desugar`: loading, the snapshot, reading, renaming, kinds, types, classes and
deriving. CoreLint runs between `desugar` and `coretomid` and is in no stage (`src/rhc/main.sml:415`, `:80-83`, on
unless `--lint=off`); below it is the remainder, GAP. `--typecheck-only` and `--desugar-only` stop after checking and
after desugaring.

### Where it goes, at -O1

Per program, the largest N measured (for `list`, 1,000; it ran to 5,000): instructions / bytes allocated of the whole
compile and of each part, and the processor seconds of `coretomid` and `simplify`, with the compile's wall time and
the 1-minute load [counted; times timed]. Front end: startup, desugar, CoreLint, coretomid; shared: simplify, lower,
registers (and `mid`, linear, not shown). `stages.tsv` has every stage of every run.

| Program | N | total (wall s, load) | startup | desugar | CoreLint (GAP) | coretomid | simplify | lower | registers |
|---|---:|---|---|---|---|---|---|---|---|
| decl | 20,000 | 3.6e9 / 1.3e9 (11.48 s, 26.92) | 4.7e8 / 7.5e8 | 1.8e8 / 2.5e8 | 2e7 / 2.8e7 | 2.8e9 / 6.6e7 / 3.2 s | 8.8e6 / 1.6e7 / 0.1 s | 6.9e6 / 1.1e7 | 4.1e6 / 7.9e6 |
| decl, deriving Bounded | 20,000 | 3.6e9 / 1.3e9 (9.98 s, 38.88) | 4.8e8 / 7.6e8 | 1.8e8 / 2.5e8 | 2.1e7 / 3e7 | 2.8e9 / 6.6e7 / 3.3 s | 8.8e6 / 1.6e7 / 0.1 s | 1.3e7 / 2.5e7 | 4.1e6 / 8e6 |
| decl, deriving Eq | 2,000 | 4.2e9 / 2.9e10 (108.46 s, 28.49) | 7.4e7 / 1.9e8 | 2e8 / 3.6e8 | 3.3e8 / 6.1e8 | 1e8 / 2.3e10 / 60.4 s | 2.7e9 / 3.5e9 / 20.5 s | 5.4e8 / 1.4e9 | 2.7e7 / 5.6e7 |
| decl, deriving Ord | 1,000 | 8.2e9 / 4.8e10 (185.55 s, 28.49) | 5.6e7 / 1.5e8 | 1.7e8 / 2.7e8 | 2.6e8 / 4.8e8 | 7.3e7 / 3.6e10 / 88.4 s | 6.8e9 / 8.8e9 / 53.0 s | 4.4e8 / 1.1e9 | 4.3e7 / 8.9e7 |
| decl, deriving Enum | 2,000 | 8.8e9 / 4.8e10 (270.16 s, 26.93) | 7.9e7 / 2e8 | 2.3e8 / 2.9e8 | 1.8e8 / 3.3e8 | 7.8e7 / 3.6e10 / 108.3 s | 6.9e9 / 8.9e9 / 54.5 s | 9.4e8 / 2.4e9 | 4.2e7 / 8.5e7 |
| decl, deriving Show | 2,000 | 3.7e9 / 4.7e10 (182.41 s, 33.98) | 8.7e7 / 1.9e8 | 1.5e8 / 2.7e8 | 1.8e8 / 3.3e8 | 8e7 / 4.2e10 / 120.2 s | 2.5e9 / 3.3e9 / 25.3 s | 3.1e8 / 7.5e8 | 4.2e7 / 7.8e7 |
| decl, deriving Read | 1,000 | 3.9e9 / 6.2e10 (225.07 s, 23.59) | 5.8e7 / 1.2e8 | 2.6e8 / 2.3e8 | 8.1e7 / 1.2e8 | 1.5e9 / 5.9e10 / 148.4 s | 8.5e8 / 1.1e9 / 8.7 s | 2.1e8 / 4e8 | 1e8 / 2e8 |
| decl, deriving Ix | 1,000 | 2e10 / 1.1e11 (421.71 s, 32.55) | 9.4e7 / 2.2e8 | 4e8 / 6.3e8 | 7.1e8 / 1.3e9 | 2.6e8 / 7.9e10 / 233.9 s | 1.6e10 / 2.1e10 / 118.3 s | 1.3e9 / 3.1e9 | 1.3e8 / 2.7e8 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix | 500 | 7.9e9 / 5e10 (164.50 s, 32.55) | 7.8e7 / 1.7e8 | 2.8e8 / 3.6e8 | 2.7e8 / 4.8e8 | 4.9e8 / 4e10 / 100.4 s | 4.9e9 / 6.4e9 / 32.4 s | 5.7e8 / 1.3e9 | 1.4e8 / 2.7e8 |
| fn | 2,000 | 5.5e9 / 2.6e10 (97.97 s, 24.74) | 7.5e7 / 1.8e8 | 1.3e8 / 2.1e8 | 1.7e8 / 3.2e8 | 7.1e7 / 1.8e10 / 41.9 s | 4.5e9 / 5.8e9 / 36.1 s | 2.9e8 / 7.1e8 | 2.8e7 / 5.2e7 |
| case | 2,000 | 5.4e9 / 2.6e10 (112.74 s, 26.07) | 5.9e7 / 1.3e8 | 1.1e8 / 1.6e8 | 1.7e8 / 3.2e8 | 7.1e7 / 1.8e10 / 59.9 s | 4.5e9 / 5.8e9 / 37.1 s | 2.9e8 / 7.1e8 | 2.8e7 / 5.2e7 |
| pair | 2,000 | 4.2e9 / 2.9e10 (120.14 s, 24.39) | 8.2e7 / 2e8 | 1.9e8 / 3.1e8 | 3.3e8 / 6.1e8 | 1e8 / 2.3e10 / 57.2 s | 2.7e9 / 3.5e9 / 22.6 s | 5.4e8 / 1.4e9 | 2.7e7 / 5.6e7 |
| ofint | 2,000 | 1.2e10 / 5.6e10 (234.89 s, 26.34) | 1e8 / 2.6e8 | 2.2e8 / 2.9e8 | 1.9e8 / 3.4e8 | 8.1e7 / 3.9e10 / 109.4 s | 9.9e9 / 1.3e10 / 81.5 s | 9.5e8 / 2.4e9 | 5e7 / 9.7e7 |
| list | 1,000 | 3.9e8 / 4.6e9 (9.64 s, 24.94) | 3.1e7 / 9.2e7 | 5.2e7 / 4.4e7 | 8.6e6 / 1.4e7 | 9.5e7 / 4.1e9 / 7.0 s | 1.2e7 / 2.3e7 / 0.1 s | 8.2e7 / 1.9e8 | 1.1e7 / 2e7 |
| record | 20,000 | 1.1e11 / 1.6e11 (527.41 s, 24.04) | 6.6e9 / 2e10 | 9e9 / 8e8 | 1.2e10 / 1.5e8 | 2.9e9 / 3.2e8 / 4.3 s | 5.9e7 / 9.6e7 / 0.5 s | 2.6e10 / 3.9e10 | 5.2e10 / 1e11 |

(`pair` and `decl deriving Eq` have the same shape, N clauses of two constructor patterns and a catch-all, and count
within a few percent of each other; so do `fn` and `case`.)

Growth, net of the N = 10 compile: the exponent between the pairs shown (2.0 is quadratic; bold from 1.5)
[counted]. "(fixed)" is a stage that does not grow.

| Program (N1-N2) | startup | desugar | CoreLint | coretomid | simplify | lower | registers | coretomid bytes |
|---|---|---|---|---|---|---|---|---|
| decl (10,000-20,000) | 1.08 | 1.09 | 1.09 | **1.99** | (fixed) | 1.00 | (fixed) | 1.06 |
| decl, deriving Eq (1,000-2,000) | 1.21 | **1.75** | **1.92** | **1.81** | **2.00** | **1.90** | 1.01 | **2.01** |
| decl, deriving Ord (500-1,000) | 1.17 | **1.66** | **1.85** | **1.64** | **2.00** | **1.81** | 1.02 | **2.00** |
| decl, deriving Enum (1,000-2,000) | 1.20 | **1.67** | **1.80** | **1.69** | **2.00** | **1.91** | 1.02 | **2.01** |
| decl, deriving Show (1,000-2,000) | 1.18 | **1.63** | **1.83** | **1.67** | **1.99** | **1.75** | 1.03 | **2.00** |
| decl, deriving Read (500-1,000) | 1.06 | 1.31 | 1.05 | **1.93** | **1.89** | 1.28 | 1.05 | **1.99** |
| decl, deriving Ix (500-1,000) | 1.12 | **1.61** | **1.83** | **1.72** | **2.00** | **1.79** | 1.03 | **2.01** |
| fn (1,000-2,000) | 1.21 | **1.67** | **1.88** | **1.79** | **2.00** | **1.83** | 1.02 | **2.01** |
| case (1,000-2,000) | 1.08 | **1.63** | **1.88** | **1.79** | **2.00** | **1.83** | 1.02 | **2.01** |
| pair (1,000-2,000) | 1.20 | **1.74** | **1.92** | **1.81** | **2.00** | **1.90** | 1.01 | **2.01** |
| ofint (1,000-2,000) | 1.26 | **1.67** | **1.79** | **1.65** | **2.00** | **1.89** | 1.02 | **2.01** |
| list (1,000-2,000) | 1.08 | 1.36 | 1.05 | **1.96** | 1.02 | **1.87** | 1.03 | **2.01** |
| record (5,000-10,000) | **1.80** | **1.86** | **1.98** | **1.93** | 1.00 | **1.99** | **2.00** | 1.01 |

(`growth.tsv`, columns net_exp_i and net_exp_b, has every stage and every pair of N.) `record` ran to 20,000 and
`list` to 5,000; at their largest pairs [counted]: `record` (10,000-20,000) startup 1.88, desugar 1.92, CoreLint 1.99,
coretomid 1.96, simplify 1.00, lower 1.99, registers 2.00, coretomid bytes 1.02; `list` (2,000-5,000) startup 1.09,
desugar 1.51, CoreLint 1.06, coretomid 1.98, simplify 1.01, lower 1.94, registers 1.04, coretomid bytes 2.01.

Without Core to Mid, to 50,000 (`--parse-only`, `--typecheck-only`, `--desugar-only`, this last to 20,000;
`split.txt`) [counted]: reading is linear (1.01-1.03); checking one `case` of N arms is linear (net exponent 1.08 to
50,000), checking a function of N clauses is not (1.61 between 10,000 and 20,000, 1.76 between 20,000 and 50,000, and
32 GB allocated at 50,000): the difference, 1.24e9 instructions and 4.8 GB at 20,000 and 7.6e9 and 30 GB at 50,000, is
the per-clause cost of checking (site 7). Desugaring and CoreLint together (desugar-only less typecheck-only) are
quadratic on both: `fn` 5.77e9 instructions at 10,000 and 2.26e10 and 43.8 GB at 20,000 (exponent 1.95); `case` the
same within 6%. Checking a type that derives all seven classes: 7.85e9 instructions at 20,000, 3.79e10 and 131 GB at
50,000 (1.72).

### The sites

Ordered by measured weight. "Shapes" says which programs above reach the site.

**1. Mid's text built by nested concatenation** (`coretomid.sml:1052-1061` `thunk`, `:1097-1102` `thunkCode`,
`:496-497` `letv`, `:483` `makeSusp`, `:491-492` `thunkEntry`/`thunkExit`, `:728-737` `branching`; the literal
chain `:1336-1340`). Core to Mid writes Mid as text in continuation-passing style: each binder's string is
`"(fun " ^ def ^ " (let (...) " ^ ... ^ rest ^ "))"`, where `rest` is the text of everything in its scope. The
Report's match order binds each clause's failure continuation (`let fail_i = <the clauses after it>`), so a match of
N clauses nests N such binders, and every level copies the text of every level inside it. **Growth:** bytes
allocated by `coretomid`, exponent 1.99-2.01 on every match shape (fn, case, pair, ofint, and every derived class
but Bounded); 36.3 GB for a type of 1,000 constructors deriving Ord, 79 GB deriving Ix [counted]; the largest
processor time of the compile (88 s in Ord's 185 s, 234 s in Ix's 422 s) [timed, load 28-33]. The instructions stay
small (the copying is the VM's string primitive), so an instruction count alone misses this site. Any expression
nested N deep pays it too: a list literal of N constructors (`desugar.sml:304-313`, nested conses) allocates 1.66e10
bytes in `coretomid` at 2,000 (exponent 2.01), derived Read's chain of N `++` (`derive.sml:79-81`) 5.9e10 at 1,000.
**Shapes:** every match of many clauses or arms, written or derived, and every N-deep expression.
**Fix:** build the text as a rope (a tree of pieces, or a reversed list of strings) and flatten it once at the end
(`String.concat`), keeping the continuation style; or make Mid's tree directly instead of its text (larger: `mid`,
Mid's reader, then has nothing to read). Either is linear.

**2. The Report's order makes N nested two-way cases** (`match.sml:342-358` `report`, through `C.caseCon`,
`:245`, `:268`). Each clause becomes `let fail_i = <rest> in case x of C_i -> rhs; _ -> fail_i`. Correct, but
it is the shape that sites 1, 3, 4 and 5 multiply by N, and the one that makes Mid's `simplify` (ours) quadratic: N
suspensions, N joins, N cases on the same variable nested N deep. **Growth:** the root of the exponents above; -O2,
whose Sestoft order and case-merge end in one case of N alternatives, compiles `fn` of 2,000 in 1.34e9 instructions
and 2.0 GB where -O1 takes 5.47e9 and 25.7 GB, with coretomid's bytes and Mid's `simplify` linear (see -O2 below).
**Fix:** before the Report's order, group a run of clauses whose first column is a constructor pattern (no guards,
literals, lazy or nested patterns in that column), each constructor at most once in the run, into one case of N
alternatives; each alternative matches the clause's other columns as before and falls through to the clauses after
the run; the Report's order stays for the rest. This is the constructor rule of Wadler's chapter in Peyton Jones,
*The Implementation of Functional Programming Languages* (Prentice Hall, 1987) and Augustsson's *Compiling pattern
matching* (FPCA 1985). It forces the scrutinee exactly when the first clause does, so the Report's semantics hold
[inferred]. GHC's desugarer groups so (`/home/ruud/reference/ghc/compiler/GHC/HsToCore/Match.hs:229`,
`matchConFamily`). With it, a derived Eq of N constructors (`C_i C_i = True`, a constructor in both columns) is one
case of N two-way cases rather than a chain of N [read].

**3. `length cs` once per constructor** (`coretomid.sml:382-384`). The table of constructors computes
`count = length cs` inside the fold over `cs`. **Growth:** the declaration alone: `coretomid` instructions
exponent 1.99 between 10,000 and 20,000 (2.83e9 at 20,000, 79% of the compile) [counted]; the profile names an
anonymous `go` at 37% of the samples (`perf/decl---20000-O1.txt`). **Shapes:** every `data` declaration. **Fix:**
`val n = length cs` before the fold. This alone makes the plain declaration linear: every other stage grows with
an exponent of 1.00-1.09 there.

**4. CoreLint's case check** (`corelint.sml:352-389` `caseOf`: `List.find` over the type's constructors for each
alternative, `:370`; `member (k, seen)` over the alternatives seen, `:375`; `missing` filters every constructor by
membership in `seen`, `:384`); and on a case of N literals, `dups` (`:411-414`) checks each literal against the rest.
**Growth:** GAP instructions, exponent 1.79-1.98 on the match shapes and record (1.97-1.99 at -O2, where the match is
one case of N alternatives; 1.82 for all seven classes); 7.1e8 for Ix at 1,000, 1.2e10 for record at 20,000
[counted]. Runs at the default level (`--lint=off` turns it off). **Fix:** a set (`CoreMap`) of the type's
constructors, of the alternatives seen and of the literals.

**5. Every two-way test lists every constructor** (`desugar_core.sml:488-511` `caseCon`: `all` is every constructor of
the type, `:493`; `covered` is `List.all` over them of `List.exists` over the alternatives, `:504`; called per test
from `match.sml:245`, `:268`, `:479`). **Growth:** part of `desugar`, exponent 1.61-1.86 on the match shapes and
record [counted]; with CoreLint (`--desugar-only` less `--typecheck-only`), 2.26e10 instructions and 43.8 GB for `fn`
at 20,000 (1.95) [counted]; on an N-alternative case (record selectors, updates) it is N^2 alone. **Fix:** count the
alternatives against the type's constructor count (a map from type to its constructors and their number, built once),
or a set of the alternatives' names.

**6. `length cs` per case** (`coretomid.sml:1302`, `exhaustive = length conAlts = length cs`), and the
constructor table's per-case work: with N nested cases, N times N. **Growth:** in `coretomid`'s instructions,
exponent 1.64-1.93 on the match shapes (with site 1's walking) [counted]. **Fix:** keep the constructor count in
`tyconInfo` (computed once).

**7. A function's clauses appended one at a time** (`infer.sml:770-787` `collect`, `clauses @ [(f, r)]` at `:780`; the
same in `desugar.sml:69-87`, `:79`; an earlier reading of the code cited the second as `src/rhc/desugar.sml:79`, a
file of 143 lines: it is this file). N^2/2 cons cells for a function of N clauses, twice. **Growth:**
`--typecheck-only` of `fn` less that of `case` (one clause): 3.2e8, 1.24e9, 7.6e9 instructions and 1.2, 4.8, 30 GB at
10,000, 20,000, 50,000 (exponent 1.95, 1.98) [counted]; checking a `case` of N arms is linear (1.08). **Fix:** cons in
reverse and `List.rev` once per binding.

**8. Records** (`infer.sml:1630`, `cons @ [(ckey, 0)]` per constructor that has the field; `desugar.sml:1584-1595`,
the selector: `holders` filters every constructor, then a `caseCon` of N alternatives, site 5; `:682-690`, the update:
the same). **Growth:** `record` between 5,000 and 10,000: `startup` 1.80, `desugar` 1.86, CoreLint 1.98; at 20,000 the
compile is 1.1e11 instructions, of which `startup` 6.6e9, `desugar` 9.0e9, CoreLint 1.2e10 [counted]. The shared
`lower` and `registers` (1.99, 2.00; 2.6e10 and 5.2e10 at 20,000) are ours: the selector and the update are true N-way
switches, which Lower and Registers handle in N^2 (milestones M5 and M2 of the big-adts roadmap: Lower, Registers).
**Fix:** cons in reverse (`infer.sml:1630`); site 5's fix.

**9. Derived instances are N clauses where a constant would do** (`derive.sml`: Eq is N clauses and a catch-all, Ord N
clauses and two N-arm tag cases, Enum N clauses for `fromEnum` and an N-arm literal case for `toEnum`, Ix about ten
N-arm tag cases and a list of every constructor; see `bin/rhc --dump-derived`). Each is then a match of N clauses:
sites 1-6 multiplied by the number of such matches (Ix is the worst: 2.0e10 instructions and 107 GB at 1,000)
[counted; read]. **Fix:** for an enumeration (every constructor nullary), derive Eq, Ord, Enum and Ix by comparing and
indexing constructor tags, in constant code size, as GHC does (`dataToTag#` and a `tag2con` table:
`/home/ruud/reference/ghc/compiler/GHC/Tc/Deriv/Generate.hs:257-260` Eq, `:455-462` Ord, `:620-640` Enum). Show and
Read stay N clauses (GHC's too). This needs a primitive that reads a constructor's tag in Core, and one that makes the
constructor of a tag (Mid has the tag of a nullary constructor: `con0 TAG`).

**10. -O2 only.** Sestoft's order (`match.sml:389-490`) still builds two-way tests: the negative facts are a list
grown per test (`Neg (k :: nots)`, `:483`, searched by `List.exists`, `:477` and `:430`), each leaf finds its clause by
`List.nth (lifted, i)` (`:529`, `:542`), and the tree is built twice (`:493` to count leaves, `:544`). The Core
simplifier then merges the chain: case-merge filters the inner case's alternatives by `List.exists` over the outer's
(`coresimplify_simp.sml:888-902`), the dead-default test is `List.all` over the type's constructors of `List.exists`
over the alternatives (`:906-915`), and `pickCon` (`coresimplify_simp.sml:436-439`), `fieldTys`
(`coresimplify_base.sml:88-100`) and `strictFields` (`coresimplify_cheap.sml:85-91`) search lists of constructors
per use. **Growth:** see the -O2 table below. **Fix:** a map from constructor to alternative in the simplifier; a
`Neg` set; `lifted` as a vector.

**11. Interfaces and the store** (only where a unit is kept: not with `--no-store`): `coreunits.sml:65-66` `distinct`
by `member` over the names a declaration uses (a derived method names N constructors), called per declaration when a
unit is indexed (`:236-243`); `modiface.sml:139-145` and `src/rhc/iface.sml:35-41`, insertion sorts of names
(`modiface.sml:205`, `src/rhc/iface.sml:106`: a module's exports, N constructors); `src/rhc/driver.sml:488` [read].
**Growth:** keeping a unit of `fn` adds 3.3e8, 1.28e9, 5.03e9 instructions at 500, 1,000, 2,000 (exponent 1.96-1.97),
reading it back 2.02-2.08 (below) [counted]; which of these sites carries it is not measured [inferred]. **Fix:**
`distinct` by a set; a merge sort; and look for text hashed per declaration that holds the whole match.

**Narrower, read only** (each quadratic in the number of something a program rarely has many of, or small in the
profiles): `coretomid.sml:775` (`named`, a walk of a binding's scope for the selector-shape test `projection`, `:825`;
`CoreToMid.namedBy` and `CoreToMid.walk` take 1.6% of the samples of derived Read at 1,000,
`perf/decl-Read-1000-O1.txt`); `HsModIface.insert` (`modiface.sml:139-145`, site 11's insertion sort) is on the
default path too, 3.2% of the samples of `record` at 2,000 (`perf/record---2000-O1.txt`); `rename.sml:461`
(an instance's methods against the scope), `infer.sml:436-440` (defaulting groups by `List.partition` and `@`),
`coretomid.sml:507-510` (Integer literals by `List.find`), `coreunits.sml:74-75` (exports by `member`), HsLint at
level 2 (`hslint_infer.sml:356`, clauses appended; `hslint_env.sml:564`, fields appended; `:581`, a filter of every
field per field), Prelude lookups by `List.find` over the Prelude's exports (`src/rhc/names.sml:173-182`).
None was measured on its own [read].

**Output quality** (run time, not compile time): at -O1 an N-arm match is up to N tests and N suspensions where
one switch would do (site 2); a derived `toEnum` is a chain of N `==` method calls (`match.sml:298-329`, the
literal rule (h)); the Core interpreter scans a case's alternatives (`coreinterp.sml:359-376`) [read].

### What the shared passes do, and what is ours

Not yours, for context. On rhc's Mid at -O1, `simplify` is quadratic on every match shape (net exponent 2.00) and the
largest instruction count (6.8e9 of 8.2e9 for Ord at 1,000); `lower` is near quadratic (1.75-1.99; Read 1.28);
`registers` is quadratic on a true N-way switch (record and every -O2 match, 1.99-2.00); `mid`, Mid's reader, is
linear. The profile of Simplify names the census (`Mid.appAtomsOfRhs`), `Mid.weightOfExp` and `IntTable` (`perf/`),
and the code takes a weight or a census of a function's whole body for every function
(`lib/compiler/core/simplify.sml:1546`, `:1589`, `:1357`), which a chain that nests the rest of the match in each
function makes N^2 [read]. Registers looks up each switch index by `List.find` (`lib/compiler/backend/regs.sml:349`)
and finds loop heads by scanning every block's successors for each block (`:387-394`) [read]. The roadmap fixes these
(milestones M2, M5 and M6 of the big-adts roadmap: Registers, Lower, Simplify) and its M11 measures rhc after them;
none of them is in your files.

### -O2

At -O2 Sestoft's order and the Core simplifier's case-merge (site 10) turn a chain of N clauses into one case of N
alternatives before Core to Mid, and the chain's costs go: `fn` at 2,000 takes 1.34e9 instructions, 2.0 GB and
5.1 s (at -O1 5.47e9, 25.7 GB and 98 s); at 10,000, 2.50e10, 36 GB and 101 s [counted; timed, load 24-26].
coretomid's bytes and Mid's `simplify` and `lower` are linear there (on `fn`, 2,000 to 5,000: 1.02, 1.00, 1.04;
`simplify` at 10,000 is 2.1e7 instructions, too small for its exponent to mean anything). What stays quadratic is
rhc's `desugar` (Sestoft's lists), the Core passes (`core-simplify`: 6.57e9 instructions at 10,000, the case-merge),
CoreLint, `coretomid`'s instructions (sites 3 and 6), and on the shared side `registers` on the one N-way switch
(6.7e9 at 10,000). Derived instances keep chains even at -O2 (`decl` with all seven classes at 1,000: 2.2e10
instructions, 105.6 GB, coretomid 78 GB; Read's N-deep `++` and Ord's clauses).

| Program | N | total (wall s, load) | startup | desugar | CoreLint (GAP) | Core passes | coretomid | simplify | lower | registers |
|---|---:|---|---|---|---|---|---|---|---|---|
| fn | 2,000 | 1.3e9 / 2e9 (5.09 s, 25.72) | 7.5e7 / 1.9e8 | 2.5e8 / 3e8 | 1.6e8 / 3e8 | 4.4e8 / 4.9e8 / 1.2 s | 3.8e7 / 3.7e7 / 0.2 s | 2.5e6 / 3.8e6 / 0.0 s | 8.5e6 / 1.3e7 | 2.7e8 / 5.2e8 |
| fn | 10,000 | 2.5e10 / 3.6e10 (100.77 s, 25.28) | 6.1e8 / 1.7e9 | 4.9e9 / 6.3e9 | 3.9e9 / 7.3e9 | 7.8e9 / 7.3e9 / 28.5 s | 7.5e8 / 1.5e8 / 0.8 s | 2.1e7 / 3.6e7 / 0.1 s | 4.3e7 / 6.4e7 | 6.7e9 / 1.3e10 |
| case | 10,000 | 2.4e10 / 3.4e10 (110.51 s, 23.87) | 2.9e8 / 4.6e8 | 4.6e9 / 5.1e9 | 3.9e9 / 7.3e9 | 7.8e9 / 7.3e9 / 31.0 s | 7.5e8 / 1.5e8 / 0.8 s | 2.1e7 / 3.6e7 / 0.1 s | 4.3e7 / 6.4e7 | 6.7e9 / 1.3e10 |
| pair | 5,000 | 5.3e10 / 8.3e10 (297.00 s, 27.55) | 2.4e8 / 5.9e8 | 3.4e10 / 5.1e10 | 2e9 / 3.6e9 | 2.7e9 / 2.3e9 / 11.7 s | 3.7e8 / 4.2e7 / 0.6 s | 6.1e6 / 1.2e7 / 0.1 s | 1.4e7 / 2.5e7 | 1.4e10 / 2.5e10 |
| ofint | 10,000 | 5.8e10 / 1.4e11 (508.67 s, 25.88) | 1e9 / 3e9 | 8e9 / 7.8e9 | 3.9e9 / 7.3e9 | 9.4e9 / 9.4e9 / 45.9 s | 7.7e8 / 5.2e10 / 206.0 s | 4e8 / 1.4e8 / 1.5 s | 3.2e9 / 8.1e9 | 3e10 / 5.5e10 |
| record | 10,000 | 3e10 / 4.3e10 (138.27 s, 25.48) | 1.8e9 / 5.3e9 | 2.4e9 / 4e8 | 3.1e9 / 7.3e7 | 2.1e9 / 1.6e9 / 4.9 s | 7.4e8 / 1.4e8 / 1.0 s | 2.6e7 / 4.2e7 / 0.3 s | 6.5e9 / 9.7e9 | 1.3e10 / 2.6e10 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix | 1,000 | 2.2e10 / 1.1e11 (490.18 s, 24.67) | 1.6e8 / 3.1e8 | 3.6e9 / 5.4e9 | 8.2e8 / 1.5e9 | 7.9e9 / 8.9e9 / 23.7 s | 2e9 / 7.8e10 / 275.4 s | 2.1e9 / 2.5e9 / 18.4 s | 3.3e8 / 6.7e8 | 3.9e9 / 6.6e9 |

Growth at -O2 (CORE: the Core passes together) [counted]:

| Program (N1-N2) | startup | desugar | CoreLint | CORE | coretomid | simplify | lower | registers | coretomid bytes |
|---|---|---|---|---|---|---|---|---|---|
| fn (2,000-5,000) | 1.32 | **1.92** | **1.97** | **1.78** | **1.82** | 1.00 | 1.04 | **1.99** | 1.02 |
| fn (5,000-10,000) | 1.47 | **1.96** | **1.99** | **1.85** | **1.90** | **2.05** | 1.09 | **1.99** | 0.75 |
| case (5,000-10,000) | 1.08 | **1.95** | **1.99** | **1.85** | **1.90** | **2.05** | 1.09 | **1.99** | 0.75 |
| pair (2,000-5,000) | 1.30 | **2.02** | **1.98** | **1.77** | **1.92** | 1.00 | 1.01 | **2.00** | 1.02 |
| ofint (5,000-10,000) | **1.56** | **1.94** | **1.98** | **1.63** | **1.87** | **5.29** | **1.98** | **2.00** | **3.18** |
| record (5,000-10,000) | **1.80** | **1.86** | **1.98** | **1.50** | **1.93** | 1.00 | **1.99** | **2.00** | 1.01 |
| decl, deriving Eq, Ord, Enum, Bounded, Show, Read, Ix (500-1,000) | 1.12 | **1.90** | **1.82** | **1.52** | **1.88** | **2.15** | **1.50** | **1.96** | **2.01** |

`ofint` keeps a chain at -O2: the merged case of N integer literals becomes N nested `if`s in Core to Mid
(`coretomid.sml:1336-1340`), so `coretomid` allocates 52 GB at 10,000 (bytes 1.95-1.99 to 5,000, then 3.18), and
Mid, which has no switch on integers, hands Lower and Registers an N-deep chain (`registers` 3.0e10 instructions at
10,000, exponent 2.00); Mid's `simplify` there jumps from 1.1e7 to 4.0e8 instructions between 5,000 and 10,000
(this study's own builds), which it did not explain [counted].

This is site 2's case: the -O1 order's chain, not the number of constructors, is what costs most, and -O2 shows
the shape to aim for at -O1 [inferred].

### With a store

With a store (`--store DIR`, a new one; `store`), then again into the same store (`store2`), against
`--no-store` (`full`), on `fn` [counted]:

| N | full: total | store: total / `desugar` stage | store2: total / `startup` / `desugar` |
|---:|---|---|---|
| 500 | 4.98e8 | 8.29e8 / 3.71e8 | 7.59e8 / 1.19e8 / 2.06e8 |
| 1,000 | 1.52e9 | 2.80e9 / 1.34e9 | 2.62e9 / 4.42e8 / 7.61e8 |
| 2,000 | 5.47e9 | 1.05e10 / 5.15e9 | 9.96e9 / 1.73e9 / 2.97e9 |

Keeping the unit (inside the `desugar` stage, which grows from 1.26e8 without a store to 5.15e9 at 2,000) adds 3.3e8,
1.28e9 and 5.03e9 instructions at 500, 1,000 and 2,000 (exponent 1.95, 1.98); taking it back from the store (`store2`)
adds 9.5e7, 4.0e8 and 1.65e9 to `startup` and 1.7e8, 7.0e8 and 2.84e9 to `desugar` at 500, 1,000 and 2,000
(2.02-2.08). The profile of the first names `Pickle.go` (the store's hash, `lib/compiler/util/pickle.sml:185-195`,
linear in what it hashes) at 6% and `RuneStringVectorFn.go` at 4% (`perf/fn---1000-O1-store.txt`): N^2 bytes hashed,
from the unit's text, index and fingerprints (`src/rhc/driver.sml:142`, `HsModIface.fingerprints`; `:784-790`, the
index hashed whole; `coreunits.sml:228-244`, whose `distinct` is site 11) [inferred: not placed line by line]. With a
store, then, rhc's `fn` of 2,000 clauses costs twice what it costs without one, and so does compiling it again from
the store.

### After the shared fixes

Measured with the big-adts roadmap's prototype of every shared fix
(`~/.cache/claude-rune-drafts/big-adts/results/E2/M-all2.patch`: MatchComp, ToMid, Simplify, Lower, Registers and the
lints, plus two lines that bound Simplify's per-function weight and census at `lib/compiler/core/simplify.sml:1546`
and `:1589`), against ba-base's sources built the same way, on the same programs (`compare.md` in the E5 directory)
[counted]:

- **The shared stages are linear** on every -O1 program: `mid` onwards grows with a net exponent of 1.01-1.08, and
  `simplify`, `lower` and `registers` each with 0.96-1.08; on the match shapes their instructions fall 2.3 to 50 times
  at the largest N both reached (`fn` at 5,000: 2.7e10 to 5.9e8; `record` at 20,000: 5.3e10 to 1.06e9).
- **What remains is yours**, unchanged instruction for instruction: at -O1 the front end grows with 1.58-1.93 and
  `coretomid` allocates 96-99% of the bytes on every match shape, so the wall time of a chain barely moves (`fn` at
  5,000: 505 s after, 510 s before; `decl` deriving Eq at 5,000: 430 s and 403 s) [timed, load 19-30], while
  `record`, whose cost was the shared switch, goes from 374 s to 133 s at 20,000. At -O2 the front end (desugar, the
  Core passes, CoreLint) is nearly all of the instructions (`fn` at 20,000: 5.4e10 of which the shared part 6.1e8).
- At -O2 the shared stages stay small but not all linear (Simplify 1.38 on `fn` and `case`, 1.30 on all seven
  classes; Lower 1.35 on `ofint`); the largest term is `ofint`'s Simplify, which jumps from 9.7e6 to 3.9e8
  instructions between 5,000 and 10,000, exactly as before the fixes (the roadmap's before and after builds alike);
  small beside the front end (1.9e10), and ours.

So, after the shared fixes, the order of your sites by weight is: 1 (coretomid's text), 2 (the Report's chain), 4 and 5
(CoreLint, `caseCon`), 9 (derived instances), 7 (clauses appended) [inferred].

### After big-adts: the hand-over to the haskell2010 campaign

This is for the haskell2010 campaign, which owns rhc's front end (`lib/language/haskell/`, `src/rhc/`). It brings the
big-adts roadmap's *Appendix: rhc's front end* (E5, measured at `fb0af07f2`) up to date at branch `big-adts`
`9c6e065e2`, where milestones M1 to M6 are merged: the guard, Registers, elaboration, match compilation, datatype facts
in the middle and back end, and Simplify. The site numbers are the appendix's, so the two can be read side by side;
each site's suggested fix there still stands. Paths without a directory are under `lib/language/haskell/`. Markers:
`[counted]` bytecode instructions or bytes allocated (`runevm --count`, per stage `--pass-stats` with counts;
deterministic); `[timed, load L]` processor or wall seconds at 1-minute load L (indications only); `[read]` read in the
code; `[inferred]` concluded, not run.

The front end is the same code at `9c6e065e2` as at `fb0af07f2`: `git diff fb0af07f2 9c6e065e2 -- lib/language/haskell
src/rhc rhc.build share/rhc src/main/rhc-main.sml` is empty, so every `file:line` below holds at both [read]. Its
counts are E5's (E5's before and after builds, compiled by the same compiler as here) plus a fixed 106,000 to 108,000
instructions at every N, nearly all in `startup` (a larger rhc to load), and 40 bytes in `coretomid` [counted, 31
runs]. What changed is everything around it.

#### The state after M1-M6

- **The shared stages are linear at -O1.** On every program measured, `mid` and every pass after it grow with a net
  exponent of 1.01 to 1.06 between the two sizes, and `simplify`, `lower` and `registers` each with 1.00 to 1.05
  [counted]. On every program but the plain declaration (which they never weighed on), their instructions fell 1.7 to
  25 times against E5's before-build at the same N (`fn` at 2,000: 4.56e9 to 2.68e8; `record` at 10,000: 1.37e10 to
  5.54e8).
- **What remains is rhc's front end.** Startup (reading, renaming, types, classes, deriving), `desugar`, CoreLint and
  `coretomid` are now 44 to 65% of the instructions of an -O1 compile of the match shapes and `list` (5 to 51% before
  the shared fixes), 92% of `record`'s and 97% of a plain declaration's. They are 87 to 99% of the bytes and 84
  to 98% of the processor time. On every match shape `coretomid` alone takes 92 to 96% of the processor time
  (table below) [counted; timed, load 23-25]. The front end grows with a net exponent of 1.58 to 1.88, so it is all
  of the growth.
- **-O2.** The front end, with rhc's Core passes, is 89 to 99% of the instructions. The shared stages are linear but
  for a mix that rhc's own Core simplifier makes: it inlines at most 400 times per value declaration per round (site
  12). With that cap lifted in a measuring copy, every shared stage is linear (1.00 to 1.05) [counted]. On `fn` the
  cap changes nothing up to 5,000 (every shared stage's count the same with and without it) and acts between 5,000
  and 10,000 [counted].

Per program at its larger N (-O1, `--no-store`) [counted; times timed]. "Front" is a share of the instructions,
bytes and processor seconds. "Net exponents" are of the total, front and shared, from N/2 (N/2 = 500 for Ix and Read,
5,000 for record, 10,000 for decl), net of the N = 10 compile. "Before" is E5's before-build (`fb0af07f2`) at the same
N, total and shared:

| Program | N | total instr / bytes | front: instr, bytes, processor | net exponents | before: total / shared | wall s (load) |
|---|---:|---|---|---|---|---|
| fn | 2,000 | 6.29e8 / 1.89e10 | 57%, 98%, 95% | 1.36, 1.63, 1.03 | 4.93e9 / 4.56e9 | 52.5 (23.0) |
| case | 2,000 | 6.01e8 / 1.88e10 | 55%, 98%, 97% | 1.34, 1.62, 1.03 | 4.90e9 / 4.56e9 | 48.7 (24.9) |
| decl, deriving Eq | 2,000 | 8.37e8 / 2.39e10 | 65%, 99%, 96% | 1.47, 1.73, 1.02 | 3.59e9 / 3.04e9 | 72.8 (25.2) |
| decl, deriving Ix | 1,000 | 2.48e9 / 8.15e10 | 44%, 98%, 96% | 1.26, 1.64, 1.02 | 1.81e10 / 1.70e10 | 249.9 (24.4) |
| decl, deriving Read | 1,000 | 2.54e9 / 5.81e10 | 56%, 98%, 95% | 1.38, 1.71, 1.04 | 3.29e9 / 1.88e9 | 191.0 (25.4) |
| ofint | 2,000 | 9.99e8 / 4.03e10 | 49%, 99%, 98% | 1.27, 1.58, 1.02 | 1.06e10 / 1.01e10 | 123.6 (23.0) |
| list | 2,000 | 6.18e8 / 1.65e10 | 64%, 99%, 97% | 1.44, 1.69, 1.03 | 7.71e8 / 3.75e8 | 36.7 (25.2) |
| record | 10,000 | 7.11e9 / 6.33e9 | 92%, 91%, 84% | 1.80, 1.88, 1.01 | 2.02e10 / 1.37e10 | 29.7 (25.2) |
| decl | 20,000 | 3.58e9 / 1.13e9 | 97%, 87%, 90% | 1.77, 1.78, 1.06 | 3.57e9 / 1.01e8 | 10.8 (25.2) |

At -O2: `fn` at 20,000 takes 5.43e10 instructions, 99% of them front (before: 7.23e10, of which 1.86e10 shared). The
same holds for `ofint` at 10,000 (1.95e10, 96%), `pair` at 2,000 (5.19e9, 99%), `record` at 10,000 (8.81e9, 94%) and
`decl` deriving all seven classes at 1,000 (1.42e10, 89%) [counted].

#### The sites, in order of weight

Weight is at -O1, the default, unless the site is -O2's. "Now" is the share of a compile at the sizes above.

| # | Site (`file:line` at `9c6e065e2`) | What is quadratic, and why | Weight now [counted; seconds timed] |
|---|---|---|---|
| 1 | Mid's text by nested `^`: `coretomid.sml:1052-1061` `thunk`, `:1097-1102` `thunkCode`, `:496-497` `letv`, `:483` `makeSusp`, `:491-492`, `:728-737` `branching`; the literal chain `:1336-1340` | each binder's text is built around the text of its whole scope, so an expression nested N deep (the chain of site 2, derived Read's `++`, a list literal, ofint's `if`s) copies N^2 bytes. The copying is the VM's string primitive, which an instruction count hardly sees | 98-99% of the bytes and 92-96% of the processor time of every -O1 match compile (`fn` 2,000: 1.82e10 bytes, 39 of 43 s; Ix 1,000: 7.88e10 bytes, 191 of 202 s) |
| 2 | The Report's order: `match.sml:342-358` `report`, through `C.caseCon` at `:245`, `:268` | a match of N clauses becomes N nested two-way cases, each behind a suspension: the shape that sites 1, 4, 5 and 6 multiply by N | `fn` 2,000 at -O1 against -O2: 1.89e10 against 1.07e9 bytes, 42.7 against 3.4 s processor; instructions now 6.29e8 against 9.09e8 |
| 4 | CoreLint's case check: `corelint.sml:352-389` `caseOf` (`:370`, `:375`, `:384`); on literals `dups`, `:411-414` | each alternative is searched for among the type's constructors and the alternatives seen; `missing` filters every constructor | 17% of `fn`'s -O1 instructions at 2,000 (1.09e8); 32% of `record`'s at 10,000 (2.25e9); 17% of `fn`'s -O2 at 20,000 (9.27e9) |
| 5 | Every two-way test lists every constructor: `desugar_core.sml:488-511` `caseCon` (`:493`, `:504`), called from `match.sml:245`, `:268`, `:479` | `covered` checks every constructor of the type against the alternatives, per test | `desugar` 17% of `fn`'s -O1 at 2,000 (1.09e8), 25% of `record`'s at 10,000 (1.78e9) |
| 9 | Derived instances as N clauses: `derive.sml` (Eq, Ord, Enum, Ix; `bin/rhc --dump-derived`) | each derived method is a match of N clauses, so sites 1-6 times the number of methods | Ix at 1,000: 2.48e9 instructions, 8.15e10 bytes, 202 s processor; all seven classes at -O2, 1,000: 1.42e10, 8.83e10, 319 s |
| 10 | -O2: Sestoft's order `match.sml:389-490` (`:430`, `:477`, `:483`, `:493`, `:529`, `:542`, `:544`); the Core simplifier's case-merge `coresimplify_simp.sml:888-902`, `:906-915`, `pickCon` `:436-439`, `coresimplify_base.sml:88-100`, `coresimplify_cheap.sml:85-91` | negative facts kept in a list grown per test; each leaf's clause found by `List.nth`; the tree built twice; the case-merge filters by `List.exists`; constructors found in lists per use | `fn` at 20,000: `desugar` 1.58e10 (29%), the Core passes 2.40e10 (44%); `pair` at 2,000: `desugar` 4.32e9 of 5.19e9 |
| 8 | Records: `infer.sml:1630`; the selector `desugar.sml:1584-1595`; the update `:682-690` | the field's constructors appended one at a time; the selector and the update test every constructor (site 5) | `record` at 10,000: front 6.55e9 of 7.11e9 (`startup` 1.79e9, `desugar` 1.78e9, CoreLint 2.25e9) |
| 7 | A function's clauses appended one at a time: `infer.sml:770-787` (`:780`), `desugar.sml:69-87` (`:79`) | `clauses @ [(f, r)]` per clause, in the checker and in the desugarer | checking `fn` less checking `case`, at 20,000: 1.24e9 instructions, 4.84e9 bytes |
| 3 | `length cs` per constructor: `coretomid.sml:382-384` | the constructor table counts the type's constructors once for each constructor | `decl` at 20,000: `coretomid` 2.83e9 of 3.58e9 (79%) |
| 11 | Interfaces and the store (only with a store): `coreunits.sml:65-66` `distinct` (from `:236-243`); `modiface.sml:139-145`, `:205`; `src/rhc/iface.sml:35-41`, `:106`; `src/rhc/driver.sml:488` | `distinct` by `member`; insertion sorts of names; the unit's text hashed per declaration [inferred: not placed line by line] | `fn` at 1,000 into a new store: +1.20e9 instructions (the compile 4.9 times `--no-store`'s); from the store again: +1.11e9 |
| 6 | `length cs` per case: `coretomid.sml:1302` | the constructor count taken per case, N cases deep | `coretomid`'s instructions: 6.96e7 at `fn` 2,000, -O1 (11%); 2.87e9 at `fn` 20,000, -O2 (5%) |
| 12 | **New: rhc's inline cap.** `coresimplify_simp.sml:81` `maxInlines = 400`, spent by `inlining ()` (`:85`) at `:560` (a known local lambda), `:564` (a cast), `:571` (a global); reset per value declaration (`:950`) and per instantiation (`:977`); `maxRounds = 6` at `coresimplify.sml:14` | past the cap, the Core that Core to Mid gets mixes inlined arms with calls, and the mix differs at each N. So the Mid the shared passes get is not one shape grown. Simplify and Lower are linear on each shape but grow faster than linearly across the mix | the shared Simplify at -O2: `ofint` 6.62e7 at 10,000, `fn` 4.65e7 at 20,000 (under 0.5% of the compile). The cap also moves the front end: `ofint` at 10,000 allocates 7.23e10 bytes with it, 4.22e10 without (308 s and 176 s processor) |

Not a growth site, for the same campaign: rhc numbers its constructors in declaration order
(`coretomid.sml:1660-1667`). Under the roadmap's D10 (M10, not merged at `9c6e065e2`), Mid's reader refuses a boxed
tag above 65,535 in Mid's text. rhc may refuse a boxed constructor past position 65,535 itself [read].

#### Reproducers and counts now

Each line runs from a checkout of `big-adts` set up as in *How to reproduce* (`gen` and `$R` are defined there). Then
the stage named on the `pass` line. Counts are at the two sizes, with the net exponent (net of the N = 10 compile)
[counted]. "Since E5" compares with E5's runs of the same program.

- **1.** `gen fn 1000 && $R --no-store -O1 -o out.rbc Main.hs`, then 2000. `coretomid`'s bytes go from 4.51e9 to
  1.82e10 (2.01). Also `gen decl 500 Read` and 1000: 1.43e10 to 5.65e10 (1.99). `gen list 1000` and 2000: 3.99e9 to
  1.61e10 (2.01). `gen ofint 1000` and 2000: 9.74e9 to 3.91e10 (2.01). Since E5: the same bytes. Its share of the
  processor time of `fn` at 2,000 grew from about half (42 of 82 s in E5's before-build, load 23) to 92% (39 of 43 s,
  load 23), because the shared Simplify, which took 36 s of the rest, is gone [timed].
- **2.** `gen fn 2000 && $R --no-store -O1 -o out.rbc Main.hs`, then the same with `-O2`. -O1 takes 6.29e8
  instructions, 1.89e10 bytes and 42.7 s; -O2 takes 9.09e8, 1.07e9 and 3.4 s [counted; timed, load 23]. Since E5: -O1
  took 4.93e9 instructions before the shared fixes, 4.56e9 of them shared (Simplify on the chain). Now -O1 runs fewer
  instructions than -O2, but still allocates 18 times the bytes and takes 13 times the time: the chain's cost is
  wholly the front end's.
- **4.** `gen fn 5000 && $R --no-store --desugar-only Main.hs`, then 10000. The remainder after the stages (CoreLint)
  goes from 5.88e8 to 2.32e9 (1.99). In full compiles: `fn` 1,000 to 2,000, 3.33e7 to 1.09e8 (1.82); `record` 5,000
  to 10,000, 5.74e8 to 2.25e9 (1.97). Since E5: the same.
- **5.** The same two runs: `desugar` goes from 4.39e8 to 1.54e9 (1.87). In full compiles: `fn` 1,000 to 2,000,
  5.41e7 to 1.09e8 (1.64); `record` 5,000 to 10,000, 5.19e8 to 1.78e9 (1.83). Since E5: the same.
- **9.** `gen decl 500 Ix && $R --no-store -O1 -o out.rbc Main.hs`, then 1000. The front end goes from 3.88e8 to
  1.10e9 instructions (1.64), and the bytes from 2.08e10 to 8.15e10 (1.98). `gen decl 1000 Eq` and 2000: the front end
  from 1.97e8 to 5.47e8 (1.73). `gen decl 500 Eq,Ord,Enum,Bounded,Show,Read,Ix` and 1000 at `-O2`: the total from
  4.99e9 to 1.42e10 (1.57), the front end 1.64. Since E5: the same front end. Ix's total fell from 1.81e10 to 2.48e9 as
  the shared part went.
- **10.** `gen fn 10000 && $R --no-store -O2 -o out.rbc Main.hs`, then 20000. `desugar` goes from 4.03e9 to 1.58e10
  (1.97), the `core-*` passes from 6.45e9 to 2.40e10 (1.90), CoreLint from 2.34e9 to 9.27e9 (1.99). `gen pair 1000`
  and 2000 at `-O2`: `desugar` from 1.10e9 to 4.32e9 (2.00). Since E5: the same. The shared `registers`, quadratic
  before (1.99-2.00 at -O2), is now 1.01-1.16, so these are 99% of `fn`'s -O2 compile.
- **8.** `gen record 5000 && $R --no-store -O1 -o out.rbc Main.hs`, then 10000. `startup` goes from 5.19e8 to 1.79e9
  (1.81), `desugar` from 5.19e8 to 1.78e9 (1.83), CoreLint from 5.74e8 to 2.25e9 (1.97), `coretomid` from 1.96e8 to
  7.40e8 (1.93). Since E5: the shared `lower` and `registers` on the selector's and update's N-way switch (1.99, 2.00
  before) are now 1.01 and 1.00. The total at 10,000 fell from 2.02e10 to 7.11e9, and the front end is now 92% of it.
- **7.** `gen fn 10000 && $R --no-store --typecheck-only Main.hs`, the same with `gen case 10000`, then both at 20000.
  `fn` less `case` goes from 3.19e8 to 1.24e9 instructions (1.96) and from 1.22e9 to 4.84e9 bytes (1.99). Checking
  `case` alone is linear (1.08). Since E5: the same (E5: 3.2e8 and 1.24e9).
- **3.** `gen decl 10000 && $R --no-store -O1 -o out.rbc Main.hs`, then 20000. `coretomid` goes from 7.14e8 to 2.83e9
  instructions (1.99); every other stage grows 1.00-1.09. Since E5: the same.
- **11.** `gen fn 500 && $R --store st -O1 -o out.rbc Main.hs`, run twice (into a new store, then again from it),
  then the same with 1000 in a new `st`. What the store adds over `--no-store`: keeping the unit goes from 3.10e8 to
  1.20e9 instructions (1.95), reading it back from 2.63e8 to 1.11e9 (2.08), in `desugar` and `startup`. Since E5: the
  same exponents; 1.20e9 against E5's 1.28e9, which an earlier build of rhc counted [counted].
- **6.** In the runs of sites 1 and 10: `coretomid`'s instructions go from 2.22e7 to 6.96e7 (1.80) on `fn` at -O1,
  1,000 to 2,000, and from 7.43e8 to 2.87e9 (1.95) on `fn` at -O2, 10,000 to 20,000. Since E5: the same.
- **12.** `gen ofint 5000 && $R --no-store -O2 -o out.rbc Main.hs`, then 10000. Do the same for `gen fn 10000` and
  20000, and for `gen decl 500 Eq,Ord,Enum,Bounded,Show,Read,Ix` and 1000. Then do it all again with
  `coresimplify_simp.sml:81` set to `val maxInlines = 1000000000` (measuring copy). Shared stages, with the cap
  against without it:

  | Program (N1 to N2), -O2 | cap: `simplify` | cap: `lower` | cap: `registers`, `mid` | no cap: `simplify`, `lower`, `registers`, `mid` | at N2, cap against no cap: total instr / bytes / processor s |
  |---|---|---|---|---|---|
  | fn (10,000 to 20,000) | 1.82e7 to 4.65e7 (1.38) | 3.48e7 to 7.51e7 (1.12) | 1.16, 0.23 | 1.00, 1.02, 1.03, 1.02 | 5.43e10 / 5.69e10 / 233 against 6.60e10 / 5.77e10 / 283 |
  | ofint (5,000 to 10,000) | 9.67e6 to 6.62e7 (2.84) | 2.85e7 to 7.10e7 (1.34) | 1.08, 0.95 | 1.00, 1.02, 1.02, 1.01 | 1.95e10 / 7.23e10 / 308 against 2.15e10 / 4.22e10 / 176 |
  | decl, all seven classes (500 to 1,000) | 3.67e7 to 8.54e7 (1.30) | 7.08e7 to 1.52e8 (1.16) | 1.14, 1.05 | 1.03, 1.05, 1.04, 1.03 | 1.42e10 / 8.83e10 / 319 against 1.25e10 / 7.22e10 / 239 |

  With the cap, `coretomid`'s text barely grows on `fn` (bytes 0.39, `mid` 0.23: more arms stay calls at 20,000)
  and grows faster than quadratically on `ofint` (bytes 3.18: 5.75e9 to 5.21e10). Without the cap: 1.01 and 1.99.
  `case` at -O2 is the same Core as `fn` and grew alike in E5's runs (Simplify 1.38); in the guard below its shared
  stages count the same as `fn`'s at 5,000 and 20,000 [counted]. Since
  E5: E5 left `ofint`'s Simplify jump unexplained (9.7e6 to 3.9e8, 5.41). It was two things. M6 fixed one in the
  shared Simplify (`calledHere` walked the rest of the chain; 3.9e8 to 6.6e7 at 10,000). The rest, and every other
  -O2 term above, is this cap: the roadmap's M6 helper found it, re-measured here at `9c6e065e2`. Removing the cap is
  not free: it bounds code size, and without it the Core passes run 47% more instructions on `fn` at 20,000 (3.53e10
  against 2.40e10). A budget that scales with the declaration, or a cap per inlined body rather than per declaration,
  would keep the bound and give every N one shape [inferred]. Run-time quality: past the cap the rest stay calls
  [read]. In the guard: `bin/rune-test run scale/hs-fn/O2` (fn on -O2 at 5,000 and 20,000; listed, see below).

#### In the scaling guard (big-adts M11)

The scaling guard holds rhc's shared stages (`tests/runner/scale.sml`, `tests/scale/expected.tsv`; docs/testing.md,
*The scaling guard*). Its shapes `hs-fn`, `hs-case`, `hs-record` and `hs-eq` are E5's `fn`, `case`, `record` and
`decl` deriving `Eq`, from `bin/rune-generate adt SHAPE N live --lang haskell` (the same programs as E5's
`gen-adt.py`). rhc takes no `--pass-stats=count` (`src/rhc/options.sml:214`), so the guard has rhc's front end write
the program's Mid (`bin/rhc -O1|-O2 --no-store --dump-after=coretomid`), then compiles that Mid with `bin/rune
--pass-stats=count -O1|-O2 --read-mid`. That runs the same passes at the same level. Against a counting rhc (the
measuring copy above), every shared stage has the same node count, its instructions within 0.21% and its bytes within
1.3% (`fn`, `case` and `decl` deriving `Eq` at 2,000 on -O1, `fn` at 500 on -O1 and at 2,000 on -O2) [counted]. The
guard also runs rhc's bytecode and rune's bytecode of the same Mid at 50, and requires that they print the same.

| Shape, path | sizes | largest ratio of a shared stage, instructions / bytes [counted] | held |
|---|---|---|---|
| `hs-fn`, `hs-case` on O1 | 500 to 2,000 | `registers` 2.84 / `registers` 2.81 | yes, in `make check` |
| `hs-record` on O1 | 500 to 2,000 | `mid` 2.07 / `workers` 2.11 | yes |
| `hs-eq` on O1 | 500 to 2,000 | `lift` 2.93 / `lift` 2.88 | yes |
| `hs-record` on O2 | 500 to 2,000 | `midcanon` 3.46 / `midcanon` 3.38 | yes |
| `hs-eq` on O2 | 500 to 2,000 | `registers` 2.78 / `registers` 2.69 | yes |
| `hs-fn`, `hs-case` on O2 | 5,000 to 20,000 | `simplify` 9.60 / 14.96 (3.71 without the cap); the rest at most `uncurry` 4.84 | `simplify` listed (M11), nightly |

Shared stages here are `mid` on, without rune's own `expand` and `emit`. From 500 to 2,000 `fn` on -O2 grows by at
most 3.64 (`workers`), its Simplify by 2.44: the cap does not act there (at 5,000 every shared stage counts the same
with and without it). So the guard compiles `fn` and `case` on -O2 at 5,000 and 20,000. When the haskell2010
campaign removes the cap's term, `bin/rune-test run scale/hs-fn/O2` fails with "take it out of
tests/scale/expected.tsv": the two rows go, and the pairs are held from then on.

#### How to reproduce

In a checkout of branch `big-adts` at `9c6e065e2` or later (on this machine, through your campaign's job wrapper;
the largest runs above take 4 to 7 minutes at load 25):

    patch -p1 < ~/.cache/claude-rune-drafts/big-adts/impl/m11/rhc/rhc-count.patch   # per-stage counts (measuring)
    make bin/rhc                                                                      # rhc.rbc, bin/rhc.layer
    gen () { python3 ~/.cache/claude-rune-drafts/big-adts/results/gen/gen-adt.py "$1" "$2" live --lang haskell \
               ${3:+--deriving "$3"} > Main.hs; }
    R="env PASS_INSTRUCTIONS=1 timeout 600 bin/runevm --count --heap-limit 6000000000 bin/rhc.rbc --share share/rhc \
       --snapshot bin/rhc.layer --pass-stats"
    gen fn 2000 && $R --no-store -O1 -o out.rbc Main.hs && bin/runevm out.rbc        # prints C1999C1999

- **Per-stage counts need a measuring edit.** rhc takes no `--pass-stats=count`: `src/rhc/options.sml:214` knows only
  `--pass-stats`. Its main sets `Pass.instructions` but not `Pass.allocated` (`src/main/rhc-main.sml:4`). So
  `--pass-stats` alone gives each stage's seconds, and `runevm --count` the whole compile's instructions and bytes.
  `rhc-count.patch` adds two lines after `rhc-main.sml:4`: `Pass.allocated` from `Runtime.stats`, and `Pass.counting`
  when `PASS_INSTRUCTIONS` is set. Every `pass` line then ends `, I instructions, B bytes`, as rune's does with
  `--pass-stats=count` (`src/driver/options.sml:368`, `src/main/rune-main.sml:4`). Taking `--pass-stats=count` in
  `src/rhc/options.sml` and keeping the `Pass.allocated` line would make this permanent (three lines) [inferred].
- **The stages.** `startup` is everything before the stage `desugar`: loading rhc and the snapshot, reading, renaming,
  kinds, types, classes, deriving. CoreLint runs between `desugar` and `coretomid` (`src/rhc/main.sml:80-83`, called
  at `:415`; on unless `--lint=off`) and is in no stage: it is most of the remainder, the count less the stages' sum
  (with `--desugar-only`, nearly all of it). At -O2 the Core passes are `core-*`. The shared part is `mid` and every
  stage after it. `--typecheck-only` prints no stage, so the count is the whole.
- **Without make**, as measured here (no make in this campaign's trees): the sources by `git archive 9c6e065e2
  rune.build rhc.build lib src`, the patch applied, built by `ba-base`'s `runevm` and `rune.rbc` with
  `--lib TREE/lib --build rhc.build --whole --no-cache`. Copy `src/rhc/config.sml` (rhc's identity) and
  `bin/rhc.layer` from a tree that make built (here `.worktrees/bai-m11`, at `a307e1ccd`), so that the snapshot layer
  serves the build. A make build counts somewhat more: `bai-m11`'s `bin/rhc` (make, at `a307e1ccd`, M6's last commit
  before its merges) takes 7.25e8 instructions for `fn` at 2,000 against 6.29e8 here, and 3.60e9 against 3.58e9 for
  `decl` at 20,000 [counted]. Exponents are the same [inferred].
- **Scripts and data**, in `~/.cache/claude-rune-drafts/big-adts/impl/m11/rhc/`:
  - `build-rhc.sh` builds as above.
  - `rhc-one.sh SHAPE DERIV N OPT MODE` runs one compile. It is E5's `rhc-one.sh` with this directory's paths:
    modes `full`, `tc`, `ds`, `store`, `store2`; the output checked; `RHC=m11` or `m11nocap` picks the build.
  - `batch.sh` and `list1` to `list3` are the runs made.
  - `report.py` makes the tables: `python3 report.py runs`, `growth TAG:SHAPE:DERIV:OPT:MODE:N1:N2`, and `compare`
    (beside E5's before and after runs).
  - Raw data: `raw/rhc-m11.tsv`, `raw/rhc-m11nocap.tsv`, `raw/stats-m11/`, `raw/stats-m11nocap/`.
  - E5's scripts, profiles and before/after data are in `~/.cache/claude-rune-drafts/big-adts/results/E5/`.

#### What would hold them

M11 puts rhc's `fn`, `case`, `record` and derived Eq into the scaling guard (`tests/scale/`), judged at -O1 only from
the `mid` stage on, so a fix of any site above can be held by extending those rows to the front end's stages (and to
CoreLint once it is a stage or a `Pass.checkAt` check).

## Appendix: every site

Every place found to cost more than linear time in a datatype's constructors (N), a match's rules (R) or a switch's
arms, on `fb0af07f2`, and one constant factor that M3 removes (the descriptors). "Path" is where a compile meets it:
P1 the default compile, -O0, -O2, `--units`, lint levels, the REPL, the language server (LSP). "Found" names the
exploration (X, *Where we are*), or the experiment that found it. The last column is the milestone that fixes it. The
costs and paths are read in the code [read]; the refusals were met in the experiments [counted]. The last three rows
were found while building it; their citations are at `54513adec`.

| Site | Where | Cost | Path | Found | Fixed in |
|---|---|---|---|---|---|
| Tags by insertion sort | `lib/compiler/elab/types.sml:191-200` | N^2/4 | every datatype | X, E1 | M3 |
| `tagOf` per constructor | `lib/compiler/elab/elaborate.sml:2048-2050` | N^2/2 | every datatype | X | M3 |
| Siblings: `exists` per name | `lib/compiler/elab/elaborate.sml:2051` | N^2 | every datatype | X | M3 |
| Duplicate constructors | `lib/compiler/elab/elaborate.sml:2057` | N^2/2 | every datatype | X | M3 |
| Arguments by tag, insertion | `lib/compiler/elab/elaborate.sml:2072-2075` | N^2/4 | every datatype | X | M3 |
| Span per constructor | `lib/compiler/elab/elaborate.sml:2079-2080` | N^2/2 | LSP | X | M3 |
| `specDatatypes`' sort | `lib/compiler/elab/elaborate.sml:1193-1196` | N^2 | functor signatures | X | M3 |
| `identify` | `lib/compiler/elab/elaborate.sml:1140-1144` | N^2 | sharing of two specs | X | M3 |
| Descriptors, `openAt`, `byTag` | `lib/compiler/elab/elaborate.sml:1323-1325,1435-1438,1468-1484` | K N, K at most 256 | functor applications | X, E2 | M3 |
| `consLayout` | `lib/compiler/elab/elaborate.sml:1375-1382` | N^2 | `_export` | X | M3 |
| A group's duplicate tycons | `lib/compiler/elab/elaborate.sml:2027-2033` | D^2 | `datatype ... and` | X | M3 (D9) |
| Bound names per spec | `lib/compiler/elab/elaborate.sml:2679` | specs x names | signatures | X | M3 (D9) |
| Redundancy on a tuple | `lib/compiler/elab/exhaust.sml:206-221,247-255,342-349` | R^2/2; refused at 10,000 | P1 | E1 | M3 |
| Column split: tags | `lib/compiler/core/matchcomp.sml:563-565` | N^2/2 + N^2/2 cells | P1, -O2 | X | M4 |
| Column split: `List.nth (cons, t)` | `lib/compiler/core/matchcomp.sml:568` | N^2/2 | P1, -O2 | X | M4 |
| Column split: rows per tag | `lib/compiler/core/matchcomp.sml:576` | N R | P1, -O2 | X | M4 |
| Rules by `List.nth` | `lib/compiler/core/matchcomp.sml:681` | R^2/2 | P1, -O2 | X | M4 |
| Constants one per level | `lib/compiler/core/matchcomp.sml:524,627-639` | R^2 | P1, -O2 | X | M4 |
| A constant's type per row | `lib/compiler/core/matchcomp.sml:401,38-49,616-625` | R^2 type steps; refused at 3,000 | P1, -O2 | E1 | M4 |
| Strings: `acc @ [s]`, filter per string, grouping | `lib/compiler/core/matchcomp.sml:433-440,645-658` | R^2 | P1, -O2 | X, E2 | M4 |
| A chain of R joins | `lib/compiler/core/matchcomp.sml:683` | (shape) | P1, -O2 | X | M6 (D2) |
| `placeJump` on the chain | `lib/compiler/core/simplify.sml:1515,1952-1982` | R^2 | P1, -O2 | X | M6 |
| `constantOutside` per one-parameter join | `lib/compiler/core/simplify.sml:1732,1889-1901` | R^2 | P1, -O2 | X, E1 | M6 |
| `flattenJoin` | `lib/compiler/core/simplify.sml:1794,1804` | R^2 | tuple parameters | X | M6 |
| `callOnce`'s census, `keepFun`'s size | `lib/compiler/core/simplify.sml:1589,1546` | N^2 | rhc's chain | E5, E2 | M6 |
| Census after inlining | `lib/compiler/core/simplify.sml:1357` | N^2 | rhc's chain (not reached after the above) | E5 | M6 (checked) |
| `tagLeft`, nested cases | `lib/compiler/core/simplify.sml:968-987,1412-1442` | N^3 | -O1 without `trees` | X, E2 | M6 |
| Equality helpers | `lib/compiler/core/simplify.sml:244-251,324-334,358` | N per `=` | P1, -O2 | X | M6 |
| ToMid's fold | `lib/compiler/core/tomid.sml:244-254` | R^2/2 | P1, -O2 | X | M5 |
| `Ty.conArg` per `Decon` | `lib/compiler/core/ty.sml:793-812` | N per use | P1, lints | X, E2 | M5 |
| `Ty.datatypeOf` rebuilt | `lib/compiler/core/ty.sml:524-531` | N per use | every user | X | M5 |
| `Lower.repOfTy` | `lib/compiler/backend/lower.sml:208-249` (uses `:400,408,430,454,625,787`) | N per use | P1 | X, E1 | M5 |
| `Rep.fields` by `List.find` | `lib/compiler/backend/rep.sml:29-35` | tag per use | P1 | X | M5 |
| `Results.sumWidth` | `lib/compiler/backend/results.sml:155-165` | N^2 per function | P1 whole program | X | M5 |
| Lower's sparse fallback | `lib/compiler/backend/lower.sml:704-736` | n^2 compile; n tests a call | P1 | X, E3 | M5, M9 |
| Loop heads | `lib/compiler/backend/regs.sml:387-394`, `lib/compiler/backend/low.sml:113` | blocks^2 | every function | X, E1, E2 | M2 |
| SWITCH table | `lib/compiler/backend/regs.sml:349-355`, `lib/compiler/backend/stack.sml:382-389` | n x cases | P1 | X | M2 |
| Int and char constants at run time | `lib/compiler/core/matchcomp.sml:627-639` (the chain, `oneConstant`); `runtime/register/reg_cases.h:562-564` (`SWITCH` takes only a constructor) | R tests a call | run time | E3 | M9 |
| The unit basis's key | `lib/compiler/driver/unitbasis.sml:2032,2070-2089,2110,2116` | N^2 bytes | `--units`, REPL, LSP | X, E1 | M7 |
| `layoutOf` | `lib/compiler/driver/unitbasis.sml:525-536` | N^2 | `--units`, REPL, LSP | X | M7 |
| Analysis engine's `origin` | `lib/compiler/api/analysis-engine.sml:676` | keys x definitions | LSP | X | M7 |
| AstLint's sort | `lib/compiler/elab/astlint.sml:125-136,665,672` | worse than N^2 | lint 2 | X, E1 | M8 |
| MidLint's `Case` | `lib/compiler/core/midlint.sml:551-572` | N^2 (three) | lint 1, 2 | X | M8 |
| LowShapes' `Switch`, `meet`, `declared` | `lib/compiler/backend/lowshapes.sml:122-131,166-186,532-535` | N^2 | lint 1, 2 | X | M8 |
| LowLint's dominance | `lib/compiler/backend/lowlint.sml:113` | N^2 on chains | lint 2 | X | M8 |
| LambdaLint's `conArg` | `lib/compiler/core/lambdalint.sml:55` | tag per use | lint 2 | X | M8 (through M5) |
| Tags above 65,535 | `runtime/value.h:115`, `runtime/register/isa_regs.c:24`, `runtime/stack/isa_stack.c:169`, `src/opt/rbc.sml:268` | refused at load | run time | E2 | M1 (a compile-time error), M10 (D10) |
| A first column that is a variable in every rule (`fun f (x, C0) = ... \| f (x, C1) = ...`) | `lib/compiler/elab/exhaust.sml:227,247` (the default matrix, rule by rule) at `54513adec` | R^2; refused at 10,000 | P1 | M3 | F2 (*After the close*) |
| A column of constants through a function (`_overload ... via`: `WideString`, `WideChar`, `IntInf`, `Position`, `SysWord`) | `lib/compiler/core/matchcomp.sml:94-120,408` (`sconExp`, `literal`) at `54513adec` | R^2 to split, R^2 globals (defect 8) | P1, -O2 | M4 | a gap (*At the close*, *Gaps*) |
| Registers' list of blocks (depth, not time) | `lib/compiler/backend/regs.sml:401` (`List.tabulate`, `lib/basis/list.sml:89-91`) at `54513adec` | 144 bytes of stack a block | 100,000 string constants | M10 | open: the owner's (D8) |

rhc's front end's sites are in *Appendix: rhc's front end*.

## Appendix: defects

Found while writing this roadmap, on `fb0af07f2`; reproducers use
`~/.cache/claude-rune-drafts/big-adts/results/gen/gen-adt.py`. Each failure was met in an experiment's run, its file
named in the experiment [counted]. Defects 8 to 12 were found while building it, 13 and 14 after the close (F3);
their reproducers are under `~/.cache/claude-rune-drafts/big-adts/impl/`.

| # | Defect | Where | Reproducer | Fixed in |
|---|---|---|---|---|
| 1 | Past 65,536 constructors a program compiles, and if it names a tag above 65,535 it is refused at load ("bad operand for CON0") | `runtime/value.h:115`, `runtime/register/isa_regs.c:24`, `runtime/stack/isa_stack.c:169`, `src/opt/rbc.sml:268`; no check in the compiler | `gen-adt.py fn 100000 live`, compiled by E2's `FM-all` (on ba-base the compile takes too long) | M1 (a compile-time error), M10 (D10) |
| 2 | A match on 3,000 int constants (5,000 strings) is a compile error at -O1: `type translation exceeds 50000000 steps` | `lib/compiler/core/matchcomp.sml:401,38-49,616-639,645-658` | `gen-adt.py ofint 3000 live` | M4 |
| 3 | A two-column match of 10,000 rules is a compile error: `match analysis exceeds 100000000 steps` | `lib/compiler/elab/exhaust.sml:206-221,342-349` | `gen-adt.py pair 10000 live` | M3 |
| 4 | The language server analyses a big datatype again after any edit of its file, a comment's too, at the cost of a cold check | `lib/compiler/api/analysis-engine.sml:180-208` (through the unit basis writer) | E1's `raw-lsp/decl/P8-5000.jsonl` | M7 (made linear; not incremental) |
| 5 | `--lint=2` on a signature of 10,000 constructors takes 529 s, 87% in AstLint's sort | `lib/compiler/elab/astlint.sml:125-136,665,672` | `gen-adt.py sig 10000 live`, `--lint=2` | M8 |
| 6 | `runevm --count` is silently ignored with `--restore` | the restore path, `runtime/main.c:256-307`, never applies `--count`; `runtime/image.c:647` takes the image's flag | `bin/runevm --count --restore bin/rune-repl.img -- -q -e 'val () = ()'` | M1 |
| 7 | Given a file that fails to compile, the REPL prints `uncaught exception Fail: use: ... has errors` and exits with status 0 | `src/repl/repl.sml:275-277` | `gen-adt.py ofint 5000`, loaded with `results/E1/scripts/run-repl.sh` (`results/E1/raw-repl/ofint/P7-5000.txt`) | M1 |
| 8 | A match on N `WideString` or `WideChar` constants makes about 2N^2 hoisted globals at -O1 (40, 144, 544 at N = 4, 8, 16), N of them used: `literal` asks `sconExp`, which makes one each time | `lib/compiler/core/matchcomp.sml:94-120,408` at `54513adec` | `impl/m4/defects/wide{4,8,16}.sml`, `--dump-after=translate` | F1 |
| 9 | LowShapes at -O0 with the lints, on a two-column match with a catch-all: memory faster than N^2 (143 MB at 200 rules, 831 MB at 400, out of memory at 1,000 under 3 GB) | `lib/compiler/backend/lowshapes.sml` (`Switch`, `meet`, `declared`) | `impl/m3/defects/shapes-pairs-{200,400,1000}.sml`, `-O0 --lint=2` | M8 |
| 10 | `ofstring` at 100,000 overflows a 64 MiB stack in Registers (needs 64 to 80 MiB; 498,764 blocks in one function, 149,382 of them copies of `stringSwitch`'s one-jump default block) | `lib/compiler/backend/regs.sml:401` at `54513adec` | `impl/m10/defects/ofstring-stack.md` (`gen-adt.py ofstring 100000 live`, `--stack-size 67108864`) | open: the owner's (D8) |
| 11 | `bin/rune-test gate` runs in a fixed `run/gate` (two gates in one tree collide unless `RUNE_TEST_RUN` differs) and compares whole `.rbc` files, ISA fingerprint included, so a milestone that moves the ISA cannot use it as it is | `tests/runner/gate.sml` | M9's gates (zeroing the fingerprint by hand) | open |
| 12 | `make codecs` builds the compiler before regenerating the unit basis's codec, so it fails while the compiler's sources are half changed, waiting on the codec | `Makefile` (`codecs`) | M7's first codec change | open |
| 13 | The register JIT's `SWITCHINT` (M9) stops the program, "SWITCHINT on non-int", on an int past 63 bits under `RUNE_INT64` (a box), where the C engines go past the table | `runtime/register/jit/emit.c` (`emit_SWITCHINT`) at `245afcdca` | `impl/f3/defects/int64-switch-jit/repro.sh` | F3 |
| 14 | `make test-int64` fails `tests/lang/rt.div_constant.sml` at `--int-bits=64` on `runevm-rawhomes` with the JIT on ("primitive intinf_sub: wrong argument type" at baseline and opt, `intinf_ge` at all); the JIT off and `runevm-int64` pass. Older than big-adts: the same at `bc1c224e9` | the JIT on `runevm-rawhomes` (not found) | `impl/f3/defects/rawhomes-div-constant/repro.sh` | open |

## Appendix: prototypes

Throwaway patches against `fb0af07f2` (but `E6-tags.patch`, below), under
`~/.cache/claude-rune-drafts/big-adts/results/`; none is committed. Lines are added/removed: for E2's patches
non-blank lines (`git apply --numstat`, which counts every line, gives a few more: `F-tagnames.patch` +18/-3 against
+17/-3), for the others every line [counted].

Some patches contain others, so that applied as listed they conflict [counted]: `M-lowerfacts.patch`,
`M-simpfacts.patch` and `M-lints.patch` each contain `M-tyfacts.patch` whole (`ty.sml` +48/-16, `tomid.sml` +2);
`M-v2.patch` contains `M-matchcomp.patch`; `F-specdatatypes.patch`, `F-conslayout.patch`, `F-layoutof.patch` and
`F-astlint.patch` each carry their own copy of `Types.sortBy` (+17 in `types.sml`), as `F-tagnames.patch`, `F-s1.patch`
and `F-s3.patch` do. The sizes below say so ("over M-tyfacts", "with the helper"). M3 lands `Types.sortBy` once and
later milestones use it; each milestone's *Starts from* names the part of a patch that an earlier milestone does not
hold, and its size is of its own lines [estimate].

| Patch | What | Lines | Milestone |
|---|---|---|---|
| `E2/F-tagnames.patch`, `F-ddatatype.patch`, `F-s1.patch` | `Types.tagNames` by merge sort; `DDatatype` by maps | +35/-14 together, with the helper | M3 |
| `E2/F-specdatatypes.patch`, `F-descriptors.patch`, `F-s3.patch` | specifications, `identify`, the descriptors | F-s3 +66/-30, with the helper | M3 |
| `E2/F-exhaust.patch` | the redundancy check spreads a tuple's first column | +28/-6 | M3 |
| `E2/F-conslayout.patch`, `F-dupcheck.patch`, `F-specbound.patch` | `_export` layouts; D9's two | +17/-3 with the helper (+1/-3 without), +9/-7, +2/-1 | M3 |
| `E2/F-unitkey.patch`, `F-layoutof.patch`, `F-analysis.patch` | the unit basis's key by a derived stamp (D6 A; the decided C carries it), writer edited by hand; `layoutOf`; the analysis engine | +52/-3, +17/-3 with the helper (+1/-3 without), +3/-1 | M7 |
| `E2/F-astlint.patch` | AstLint's sort | +17/-4 with the helper (+1/-4 without) | M8 |
| `E2/F-all.patch` | every F patch | +163/-58 | |
| `E2/M-regsloops.patch`, `M-switch.patch` | Registers' loop heads; switch tables | +14/-9, +8/-2 | M2 |
| `E2/M-matchcomp.patch` | MatchComp's split, constants, strings | +153/-21 | M4 |
| `E2/M-tyfacts.patch`, `M-tomid.patch`, `M-lowerfacts.patch`, `M-lowercase.patch` | `Ty.factsOf` (D3 A, not the decided B: it shows what each user needs), ToMid, Lower, Rep, Results | +49/-16, +5/-3, +28/-10 over M-tyfacts, +6/-3 | M5 |
| `E2/M-simpchain.patch` (D2 A, not decided), `M-v2.patch` (D2 B, decided), `M-simpfun.patch`, `M-simpfacts.patch` | Simplify | +121/-12, +24/-1 over M-matchcomp, +2/-2, +25/-8 over M-tyfacts | M6 |
| `E2/M-lints.patch` | MidLint, LowShapes, LowLint, LambdaLint | +94/-15 over M-tyfacts | M8 |
| `E2/M-all.patch`, `M-all2.patch`, `M-allv2.patch`, `FM-all.patch`, `FM-all2.patch` | the combinations E2 measured (`FM-all2` = FM-all + M-simpfun, E6's base) | | |
| `E3/E3-dispatch.patch`, `E3-dispatch-holes8.patch`, `E3-dispatch-min32.patch` | halving for constants and sparse tags; holes for every case of 3 or more arms; threshold 32 (no prototype of D4 C's `SWITCH` on ints) | +120/-1, +121/-2, +120/-1 | M9 |
| `E6/E6-B.patch` (= `E6-runtime.patch` +18/-6 and `E6-tags.patch` +25/-2, the latter against E2's `pfm-all2` tree's `types.sml` and `elaborate.sml`) | D10 B: the loaders, boxed-first numbering, the refusal | +43/-8 | M10 |
| `E1/stage-instructions.patch`, `E5/pass-instructions.patch` | per-stage instruction counts in `--pass-stats` (measuring only) | +7/-1, +16/-2 | M1 |
