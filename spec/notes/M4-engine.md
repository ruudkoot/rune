# M4, third part: the engine's constant and the define-bodies interpreter

Working notes, written as the work goes (the machine crashed once on
2026-10-10 at about 20:45 and the scratchpad with it; the numbers below
are kept here for that reason).  The machine: 16 logical CPUs, another
session loading it (load 8-21 while the first measurements were taken; the
machine rebooted at 20:53 and was quiet afterwards).  Every figure is user
CPU (`/usr/bin/time -f '%U %M'`) of `bin/runespec-mlton SPECS PROG --count
--oracle` with the sml97 files and the Rune layer, unless said otherwise.

## Baseline (HEAD f03e6f55, the engine of M4's second part)

Measured 2026-10-10 18:56-19:00, load 9-11, the three programs at once:

| program | user s | RSS MB | dyn attempts | unifications | tail calls | ms-dynamic |
|---|---|---|---|---|---|---|
| dec.fun.clauses_astra-tail-tuple (10^5) | 49.05 | 59 | 44,100,559 | 50,168,799 | 3,100,832 | 48,256 |
| dec.fun.clauses_multi (fib 20) | 5.75 | 60 | 4,367,939 | 5,092,069 | 356,605 | 5,365 |
| loop4 (tail-loop at 10^4 iterations) | 5.73 | 59 | 4,580,475 | 4,758,626 | 370,826 | 5,369 |

Per iteration of the tail loop: 458 attempts, 476 unifications, 37 tail
calls, 0.54 ms (M3 measured 0.31 ms on a quieter machine).  The Core list
through the harness (`tests/run-spec.sh --only tests/spec/core-programs.txt
--expect tests/spec/core-expected-failures.txt -j 4`, the wrapper's time
files with user CPU as a third field): 172 programs, wall 115.5 s, user
97.5 s; passed 158, failed 0, expected failures 7, skipped 2 (the two 10^6
loops on tests/spec-skip.txt).  The slowest: tail-tuple 51.5 s user, multi
5.1 s, fun-parameter-limit 0.8 s, everything else under 0.6 s.

Profile of loop4 (`mlton -profile time`, 4.00 s CPU, 0.28 s GC):
`SpecUnify.sortOk` 11.0 % (a 55-way string case at every binding, with the
string internals it drives: `Slice.sequence` 5.8, `collate.loop` 4.4,
`Sequence.make2` 3.3), `Term.deref` 7.7, the collector 6.5, `Term.mapFind.go`
6.5 (the association-list environments), `OrdMapFn.find.go` 4.2 (the
`sortsOfMeta` memo at every variable), `Engine.varFor` 2.8, `rulesFor.fn`
2.6 (the rule table searched by key string), `inst` 2.3, `unifyPhrase` 2.1,
`RsParse.findJudg` 1.9+0.7, `varForMeta` 1.6, `deliver.accept` 1.4,
`sortsOfMeta` 1.4, `unify` 1.4, poly-equal 1.2.

## Remedy (a): rules indexed by the conclusion's phrase constructor

`Engine.rulesForGoal`: the rules of a judgement grouped by the constructor
of their conclusion's phrase (rule 65's bare metavariable phrase is in every
group), the rule and judgement tables as StringMaps, and the members of a
shared premise filtered by the head of the delivered value before any
unification (`deliver`, `headOk`: the seven application rules 97-103 are
told apart by the operator's value, which is known only when it is
delivered).  Measured at load 21, the three at once:

| program | user s | dyn attempts | unifications | ms-dynamic |
|---|---|---|---|---|
| tail-tuple | 38.94 | 12,800,147 | 49,268,565 | 39,258 |
| multi | 4.01 | 1,288,343 | 5,004,185 | 3,843 |
| loop4 | 4.31 | 1,220,123 | 4,678,393 | 4,126 |

Attempts 3.4 times fewer; the unifications hardly move, since an attempt
that fails on the constructor never reached the unifier.

## Remedy (b): slots and compiled calls

Sorts interned to an id with a checker built once at load
(`SpecUnify.sortId`, `checkerOf`; a variable's `sorts` is an int); a rule's
metavariables numbered once (`Engine.infoOf`, `rinfo`), an application an
array of slots (`env`), the judgement calls and the conclusion compiled on
first use (`codeOf`, `ct`: a slot by index, an operation resolved to its
implementation by `Builtins.resolve`, ground subterms shared; the ellipsis
forms of rules 22, 78, 121 stay interpretive).  Sequential, load 9:

| program | user s | ms-dynamic |
|---|---|---|
| tail-tuple | 37.06 | 37,102 |
| multi | 3.65 | 3,435 |
| loop4 | 3.33 | 3,081 |

(the same binary measured alongside the harness's four jobs gave 39.6 /
5.1 / 5.2: user CPU on this machine inflates under contention, which is why
the final table is taken back to back on one quiet machine.)  Harness
after (b): 158 / 0 / 7 / 2, every output byte-identical to the baseline
run (`diff -rq` of the two harness directories without the time files).
Profile of loop4 after (b) (2.87 s CPU, 0.39 s GC): the collector 12.0 %,
`deref` 8.3, `mapFind.go` 7.4, `collate.loop` 6.7, `OrdMapFn.find.go` 4.3
(`acceptSorts` at every tail call: a StringMap lookup and a `String.extract`),
`unify0` 3.4, `make2` 2.8, `mapInsert.go` 2.8, poly-equal 2.5 (`sameCall`),
`unify` 2.5, `codeOf` 2.1, `inst` 2.1 (the side conditions), `runShared`
2.1, `runGroup` 1.8, `bindVar` 1.5.

## Remedy (c): the maps as balanced trees

`Term.Map` of an AVL tree ordered by `Term.compare` (`tmap`), `mapList` its
in-order entries (the printed form, the order the sorted list had); rows
keep association lists (`alistFind`, `alistPlus`); `Builtins.mapTreeOf`
beside `mapOfT`.  Built and the census identical before the crash; measured
below.

## The four builds back to back (after the reboot, load 7-8, one run at a time)

Measured 2026-10-10 21:00-21:12 with the binaries of HEAD (base), (a),
(a)+(b) and (a)+(b)+(c), each program run once under each, one after the
other (`measure.sh`): user CPU in seconds, then the per-iteration figures.

| program | base | (a) | (a)+(b) | (a)+(b)+(c) | attempts base → after | unifications base → after |
|---|---|---|---|---|---|---|
| tail-tuple (10^5) | 48.50 | 47.00 | 31.46 | 26.70 | 44.1 M → 12.8 M | 50.2 M → 49.3 M |
| multi (fib 20) | 6.21 | 6.23 | 3.65 | 2.14 | 4.37 M → 1.29 M | 5.09 M → 5.00 M |
| loop4 (10^4) | 5.10 | 5.01 | 2.62 | 2.18 | 4.58 M → 1.22 M | 4.76 M → 4.68 M |

The dynamic phase of loop4 went from 4,748 ms to 1,951 ms: 195 µs an
iteration, 122 attempts, 468 unifications and 37 tail calls; at some 40
judgements an iteration that is about 4.9 µs a judgement (M3: about 8 µs on a
quieter machine).  A million iterations is still 3 to 4 minutes of user CPU:
the target of a minute is not met by the three remedies alone.  Remedy (a)
alone is within the noise (the attempts it removes failed on one string
comparison each); (b) is the large one (the sort check and the string work
at every binding); (c) takes another 15 per cent.

The Core list through the harness on (a)+(b)+(c): passed 158, failed 0,
expected failures 7, skipped 2; 172 programs, wall 75.5 s, user 64.5 s
(baseline 115.5 / 97.5).

## Profile after the three remedies

loop4 under `mlton -profile time` on the (a)+(b)+(c) build: 1.77 s CPU
(0.29 s GC) against 4.00 s at the baseline.  The collector 14.1 %, then
the string internals (`Slice.collate.loop` 9.2, `Slice.sequence` 3.9,
`Sequence.make2` 2.9: the StringMap lookups that remain, `indexFor` and
`rulesForGoal` at every call, `judgOf` at every conclusion, `acceptSorts`
at every tail call, each with a `String.extract`), `deref` 4.4,
`unifyPhraseC` 3.9, `unify` 2.9, `solve1.fn` 2.4, `newEnv` 2.4, `bindVar`
1.9, `setVar` 1.9, the sort checkers 1.9+1.5, `unify0` 1.9, `slotOfMeta`
1.5, `runShared`/`runGroup`/`advanceSides`/`advance` 1.5 each.  What is
left is the engine's mechanics per judgement (an exception handler per
dynamic judgement in `solveFirst`, a member record per premise step, a
derivation node per conclusion even when not kept, a continuation
closure per premise) and no single item above 5 per cent: a further
factor of two would need the judgement key and the rule index resolved
into the compiled call and the records of the dynamic phase made
mutable, which this part did not do.

## The define bodies (defines.sml)

`src/spec/defines.sml`, installed after the loader (`Defines.install`):
the clauses of the `where` bodies, the matcher, the comprehensions, the
pointwise form, the result coercion; `Builtins.resolve` tries the text's
clauses of a name first and the builtin of the name is the base case.
What docs/spec.md's `define` section says runs: on the sml97 files 93
clauses read, 50 run, 43 kept as text (`--check-spec`, `define bodies`).
The engine's table went from 34 to 31: `(+)`, `Rec`, `Inter` and the
cut-down left it, `subst` (the text's `tau{tau^(k)/alpha^(k)}`) joined;
the 31 are 15 marked in the text, 9 notation and bases, 7 schemas and
readings (the table is three lists in builtins.sml, and `--count`'s
`builtins=` is their sum).  The spec text gained the "and so for" clauses
the book's prose covers: core.rs `C (+) E`, `C (+) (VE, TE)`; modules.rs
`B + SE`, `B + G`, `B + F`, `B + T`, `(G, I) + G'`, `B (+) SE`, `B (+) G`,
`B (+) F`, and `B (+) B'` with its form added to the head (5.1's principle
on a basis, which Chapter 8's `B_STAT (+) B_STAT'` needs).  No rule's text
changed.

What the engine needed beside the interpreter: the sorts of the
environment classes tell a ValEnv from a TyEnv from a StrEnv by their
entries (`SpecUnify.checkerOf`: the book's clauses `VE |> VI`, `TE |> TI`
and `SE |> SI` take two finite maps apart only by their classes); the
Modules classes Int, IntBasis, StrInt, TyInt, ValInt, Realisation,
FunctorClosure and the book's FinMap got checkers; `of` reads TE, VE and
SE of a Context through its E, and G of B, G of IB, I of IB; the base `+`
takes `C + (T, X)` and `B + (T, X)` for any X the environment takes and a
tuple written for an Env or a Basis; the base map application words an
undefined lookup by the class of its key and renames a signature apart
(reading 54.names) whatever map it is found in.

Checks: the Core harness on the interpreter build passed 158, failed 0,
expected failures 7, skipped 2, and `diff -rq` of its output directory
against the baseline run's shows no difference outside the time files
(1142 files); `--check-spec` on the sml97 files and on each of the five
layers has 0 loader warnings, and its text is the baseline's apart from
the `define bodies` block and the `engine:` line; the HOL export of the
20 rules is byte-identical to spec/generated/hol; `--derive static` of
dec.fun.clauses_multi is byte-identical, and of exp.handle_rules and
mod.functor_basic identical up to the numbers of unresolved type
variables and generated type names (`'55329` against `'55311`): remedy
(a)'s `headOk` no longer allocates the variables of an output pattern
that cannot match, so the global counter advances less; the trees are the
same line for line otherwise.

## The cost of interpreting the bodies

User CPU of the three programs, the (a)+(b)+(c) build (`c`) against the
interpreter build, measured one after the other.  First build of the
interpreter, every clause attempt resolving its metavariables' sorts and
classes through the loader's tables (load 8-10): tail-tuple 25.3 → 37.2 s,
multi 2.33 → 3.27 s, loop4 2.21 → 3.60 s, 40 to 60 per cent more.  With
each clause's metavariables resolved once at install (the final build;
the load rose to 10-13 during this run, the pairs alternated twice):
loop4 2.27 / 2.94 against 3.00 / 3.30 s, multi 2.21 / 2.90 against
2.99 / 3.55 s, that is 15 to 35 per cent more; the Core list through the
harness 64.5 → 74.2 s user (the second run under a higher load).  Where
it goes: every `+`, `(+)`, `Rec` and lookup of the dynamic phase first
tries the text's clauses of its name (13 for `+`, 12 for the lookups),
and `E + VE` runs as the book writes it, through `E + ({}, {}, VE)` and a
second `+`.  The author judges the cost acceptable for an oracle that the
roadmap wants to read the text ("Light on the machine" is the harness in
`make check`'s budget, which it is: 82 s wall at -j 4), and notes that a
dispatch on the first argument's constructor, resolved when a rule is
compiled, would take most of it back.

## check-spec, and where the tree stands

`make check-spec` runs the sml97 census on bin/runespec (the self-hosted
build, so that make check still exercises it) and the five others, the HOL
check and the harness on $(RUNESPEC): `make check-spec
RUNESPEC=bin/runespec-mlton JOBS=4` took 39.7 s wall, 81.5 s user, 13.4 s
system at load 9-12 (the six censuses took about seven minutes on
bin/runespec alone), all six censuses at 0 loader warnings, the HOL files
what `--hol` gives, the harness 158 / 0 / 7 / 2.  The final self-hosted
build (`make bin/runespec`) took 53.9 s wall when every part was rebuilt.

Not done: the two 10^6 loops stay on tests/spec-skip.txt (a million
iterations is 3 to 4 minutes of user CPU on this machine, under the three
remedies, with the interpreter's cost on top); `--derive static` numbers
its unresolved variables and generated type names differently from
M4's second part (remedy (a)); `--count`'s `builtins=` is 31.  Open for a
later part: the judgement key and the rule index resolved into the
compiled call, the member records of the dynamic phase mutable, a
constructor-indexed dispatch for the text's clauses.
