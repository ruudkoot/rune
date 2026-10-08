# The gate report of M3: H1 on the whole Core

Milestone M3 of `docs/plans/specification.md` asked one question the
nucleus could not answer: whether H1, the book's rules run by search under
premise kinds and readings, is computationally feasible at the scale where
the risks live. This report is the gate's record for the owner: what was
built, the results on the harness, the numbers against the feasibility
condition, every number of M1 measured again at this scale, the four
decisions D2, D3, D6 and D7 against the evidence, and what M4 carries over
or redoes. Every number names the log or the command that made it; the
logs are under `tests/out/spec-proto/`, the engine's own record of the
three passes is `tools/spec-proto/M3-STATUS.md`. Date: 2026-10-08,
worktree `runespec` at d21240b8 plus this pass (uncommitted). The machine
rules of the worktree applied throughout: `ulimit -v 3000000`, `nice -n
19`, one build at a time, `Holmake -j 1`.

## (a) What M3 built, in three passes and a fourth

The engine of M1 (`tools/spec-proto/`, 3,086 lines then) became an oracle
of the specification harness over the whole book, in three passes
recorded in `M3-STATUS.md`, each a commit on the branch:

1. **The oracle over the Core** (4f648c43, *M3, first engine pass*).
   `tests/spec/oracle-runespec.sh` runs the engine under the contract of
   `tests/spec/README.md`; `fromast.sml` converts Rune's AST to the
   spec's phrase terms with the derived forms of Appendix A; the Core's
   restrictions of 2.9 and 4.11 are checked; the rejection vocabulary of
   `README.md` maps to `tests/spec/kinds.txt`; `open`, `abstype`, the
   replications and the initial basis of the prelude run from the rules.
   Core rows 140 of 152, errors 50 of 67; the three loop programs out of
   memory (`core.log`, `err.log`, `mod.log`).
2. **The loops and the feasibility condition** (a23fc76e, *second engine
   pass*). The tail-call schema of D7: 21 lines `tail rule N` in the
   `execution` section of `core.rs`, inferred from the rule text and
   checked by `--check-spec`; a loop of a million iterations runs in 50
   MB; the verdict against the condition written (section (c)).
   Core 141 of 152 (`core2.log`).
3. **The Modules semantics as the book writes it** (d21240b8, *the
   Modules pass*). Chapters 5 and 7 run from their text: realisations,
   signature matching by the five clauses of 5.5, rule 64's six
   conditions, rule 78's indexed family and generator, the cut-down `E
   |> I`, the functor closures, the 12 Modules tail rules. Core 142 of
   152, mod 15 of 15, errors 63 of 63 (`core3.log`, `mod3.log`,
   `err3.log`). The HaMLet differential was classified in the same
   milestone (d35125b7, `tests/spec/hamlet-differential.md`).
4. **This pass**: the 20-rule export to HOL4 (`hol.sml`, 958 lines; the
   option `--hol RULES --out DIR`; the generated `tools/spec-proto/hol/`
   with its `Holmakefile`), the derivation trees of ten programs
   (`tests/out/spec-proto/derivations/`), the numbers of M1 taken again
   (section (d)), and this report.

The engine is 6,400 lines of SML in 19 files (`wc -l tools/spec-proto/*.sml`),
against M1's 3,086 and the roadmap's estimate of about 3,000 for M3.

## (b) The results on the harness

The commands (M3-STATUS.md, the Modules pass; `--out` names the run):

    sh tools/spec-proto/build.sh
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" --out tests/out/spec-proto/harness3 -j 4 --only tests/out/spec-proto/core-152.txt   # core3.log
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" --out tests/out/spec-proto/harness3 -j 4 --only tests/out/spec-proto/mod-15.txt    # mod3.log
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" --out tests/out/spec-proto/harness3 -j 4 --only tests/out/spec-proto/err-67.txt    # err3.log

| row | programs | pass | fail | log |
|---|---|---|---|---|
| dec | 78 | 77 | 1 | `core3.log` |
| exp | 38 | 36 | 2 | `core3.log` |
| ty | 17 | 11 | 6 | `core3.log` |
| pat | 11 | 11 | 0 | `core3.log` |
| lex | 8 | 7 | 1 | `core3.log` |
| Core rows together | 152 | **142** | 10 | `core3.log`: `passed 142, failed 10, skipped 0, holes 0` |
| mod | 15 | **15** | 0 | `mod3.log`: `passed 15, failed 0` |
| errors | 67 | **63** | 0 | `err3.log`: `passed 63, failed 0, skipped 4, holes 0` (the 4 are the `budget` and `extension` entries of `tests/spec-skip.txt`, Rune's) |

The Done-when asks 90 per cent of the 167 Core programs (the dec, exp, ty,
mod, pat and lex rows): 157 of 167 pass, **94.0 per cent**, and every one of
the 67 error programs maps to a kind (0 holes). The ten remaining failures
(`core3.log`, the `FAIL` lines), each with its cause:

| program | what the oracle does | cause |
|---|---|---|
| `dec.fun.clauses_astra-function-clause-constructor-shadow` | `uncaught exception Bind` | reading 126.rebind: rule 126 evaluates the valbind in `E`, where the rebound `A` is still a constructor; HaMLet does the same; Rune's reading is the Rune layer's (M4) |
| `exp.fn_astra-constructor-scope` | `uncaught exception Bind` | the same reading |
| `ty.overload.default_wordneg` | `overloaded operator not defined at type word` | reading E.negation: Figure 27 types `~` at `realint`; Rune and the Basis extend it to `word`; the Rune layer's |
| `ty.record.flex_program` | `unresolved flexible record` at `fun getX r = #x r` | reading 4.11.records: the book's "program context" read as the top-level declaration, as HaMLet reads it; Rune resolves a generalised row by its later uses; the Rune layer's |
| `lex.int64_literals` | `unbound structure Int64` | Basis gap, M7 |
| `ty.overload.literal_real32` | `unbound structure Real32` | Basis gap, M7 |
| `ty.overload.literal_wide` | `unbound structure WideChar` | Basis gap, M7 |
| `ty.eqtype_basic` | `unbound type constructor array` | Basis gap, M7 |
| `ty.overload.literal_intinf` | `integer constant ... out of range for the type int` | Basis gap (the class Int of `IntInf.int`), M7; reading E.scon |
| `exp.while_loop` | `oracle failure` (the wrapper's 300 s timeout) | the engine's constant on a million-iteration loop: section (c) |

So: two programs are one Rune-layer reading, one program each the two
other readings, five are the Basis beyond the Core prelude, one is time.
No oracle bug is among them. The other 157 pass with stdout, exit code and
the 4.11 warnings identical to Rune's under the normaliser of D10.

HaMLet on the same programs (`tests/out/spec-hamlet.log`,
`tests/spec/hamlet-differential.md`): 221 of 292 over all rows; of the ten
above it fails 7 the same way (the two `Bind` programs, `default_wordneg`,
`flex_program`, the two loops by memory, `literal_intinf` by its Basis).

## (c) The feasibility condition

The condition (`docs/plans/specification.md`, M3): H1 is infeasible if a
Core program of `tests/lang` needs more than a minute or more than two
gigabytes, or the Core programs together do not fit `make check`'s budget
of about three minutes.

**Space: bounded.** Per program, the maximum resident set of the oracle
run (`/usr/bin/time -f '%e %M'`, `harness3/times/NAME.time`, the Core
152): maximum 142 MB (`dec.fun.clauses_astra-fun-parameter-limit`), the
three loops 65 MB each (`exp.while_loop.time`,
`dec.fun.clauses_astra-tail-loop.time`, `-tail-tuple.time`), against 3.0 GB
and `Out of memory` in the first pass (`core.log`). What bounded it is the
tail-call schema declared in the text (M3-STATUS.md, *The tail-call
schema*): `tail rule 93, 94, 96, 102, 104, 105, 109, 110, 111, 112, 113,
118, 120, 124, 139, 141, 142, 143, 144, 146, 148` in `core.rs`'s
`execution` section and `tail rule 150, 154, 155, 156, 158, 162, 164, 173,
183, 184, 185, 186` in `modules.rs`'s, 33 rules and 35 instances, the
shape inferred from the rule text and reported against the declaration by
`--check-spec` (`tests/out/spec-proto/check-spec-m3.txt`, the line `tail
calls`). No rule's text changed. The scaled loops keep a heap of 31 MB at
10^3 and at 10^4 iterations alike, a trail of at most 7,781 entries (the
static phase's) and drop the 9 frames each iteration pushes (M3-STATUS.md,
the table *The three loops, before and after*).

**Time.** Over the Core 152 (`harness3/times`, the 152 files named in
`core-152.txt`; one file per run, `%e` seconds):

| | value |
|---|---|
| median | 0.18 s |
| maximum | the two million-iteration loops: `dec.fun.clauses_astra-tail-loop` 279.6 s in the harness, 308.7 s standalone; `exp.while_loop` cut by the wrapper at 300 s, 368.8 s standalone (M3-STATUS.md, second pass, `--count` runs under a 900 s limit) |
| next | `dec.fun.clauses_astra-tail-tuple` (10^5 iterations) 32.0 s; `dec.fun.clauses_multi` (`fib 20`, 22k calls) 3.2 s; everything else under 0.8 s |
| the 152 together | 654.7 s of machine time, 11 minutes |
| the 150 without the two million-iteration loops | 62.3 s |
| the 149 without the three loops | 30.4 s |
| mod, 15 | 2.6 s together, maximum 0.21 s |
| errors, 63 | 15.8 s together, maximum 1.53 s |

So every Core program but two is inside the minute by a wide margin, and
the 150 fit the three-minute budget three times over; the two
million-iteration loops are a factor of five to six off the minute, and
they alone put the 152 past the budget.

**The engine's constant.** The loops are not a shape any more (an
iteration keeps nothing): they are what it costs to interpret a rule at
every step. An iteration of `tail-loop` is 35 to 45 nested dynamic
judgements and some 450 rule attempts (`--count`: 458 million attempts for
10^6 iterations, 37.0 million tail calls), at about 8 microseconds a
judgement over a flat profile (`mlton -profile time`: `deref` 9 per cent,
the collector 10, string allocation and comparison 16, `sortOk` 8,
lookups 7; M3-STATUS.md, *The tail-call schema*). Three remedies, none of
them in the rule text, for M4's engine:

1. rules indexed by the phrase constructor of their conclusion (today the
   seven application rules 97-103 and the six other `exp` rules are all
   tried on every `exp`);
2. metavariable slots resolved at load time instead of named environments
   and sort strings looked up at every binding;
3. the environment as a balanced map (`E + VE` copies about 100 cells of
   the prelude's value environment at every rule 112; `src/util/ordmap.sml`
   is in the tree).

**HaMLet on the same loops** (`tests/spec/hamlet-differential.md`, rows
`dec.fun.clauses_astra-tail-loop`, `exp.while_loop`, `rt.deeprec_closure`,
`rt.tailcall_loop`): `Out of memory. Unable to allocate heap with
3,502,616,576 bytes`, a million nested evaluations of rule 108 in
`EvalCore.sml`, which has no tail calls (`doc/Manual.tex:73`). The other
executable reading of the book does not run them at all.

**The verdict, as the roadmap's author judges it.** H1 is feasible: the
space condition is met everywhere, the time condition is met by every
Core program but the two million-iteration loops, the mod and error rows
are seconds, and the loops' remainder is an engine constant with three
named remedies that M4 does when it writes the tool proper, not a property
of search over the book's rules. The gate asked whether search with maps
and sets, fresh names under backtracking and the builtin count hold up at
the Core's scale; they do (sections (d) and (e)). The owner may overrule:
the condition as written says "more than a minute" for a program, and two
programs take four to six minutes until the remedies are in; if the owner
holds to the letter, the two can be skipped in `make check`'s list as
HaMLet's are, or M4 takes the constant first and measures again.

## (d) Every number of M1, measured again at this scale

M1's numbers are the specimen table (`spec/specimens/measure.md`, the H1
row, regenerated by `sh measure.sh`) and the calibration prototype's run
(`docs/plans/specification.md`, *The calibration prototype*;
`tests/out/spec-proto/run-final.log` is the same 24 programs on this
engine). M3's are the three spec files, `--check-spec`
(`tests/out/spec-proto/check-spec-m3.txt`) and the ten derivation runs
(`tests/out/spec-proto/derivations/SUMMARY.log`, one `--count` line per
program; `NAME.time` the wall seconds and kilobytes).

| number | M1 (N, 88 rules) | M3 (the book, 189 rules) | made by |
|---|---|---|---|
| lines of spec | 829 (`N-H1.rs`) | 2,392: `core.rs` 1,369, `modules.rs` 916, `programs.rs` 107 | `wc -l` |
| rule-text lines, per rule | 180 for 88, 2.0 | 395 for 189, 2.09: core 218 for 109 (2.00), modules 170 for 77 (2.21), programs 7 for 3 | the H1 awk of `measure.sh` (lines of the `rule` blocks without the dashes, the header and the `comment`) over each file |
| annotation sites | 45: 16 mode, 19 premise, 2 equality, 2 convention, 6 readings | 210: 64 mode, 92 premise entries (89 kinds and 3 `recursive`), 2 equality, 2 convention, 22 `tail` lines, 18 readings; beside them 17 restrictions (2 warnings) and 33 derived forms | `--check-spec` (`execution:`, `readings:`, `restrictions:`, `derived forms:`), `grep -c` over the `execution` sections |
| builtins | 20 marked `builtin` in N-H1.rs (23 in the prototype's copy), 28 implemented | 14 marked (13 Core, 1 Modules); 34 implemented: 28 Core and 6 Modules, against the budget of risk 10 (15 and 10) | `--check-spec` (`defines: 51, builtin 14`; `engine: 34 builtins`) |
| APPLY cases | 22 primitives beyond `=` in `basis.sml` (M3-TODO item 6) | 91: `=`, the 12 overloaded operators of Figure 27, 78 primitives of `spec/prims.txt` (42 of its 43 `core` ones, 36 of Real and Word) | `--check-spec` (`91 APPLY cases (78 primitives)`) |
| static derivation, nodes and depth | 62 to 430, depth 14 to 32 | 164 to 413, depth 16 to 32 (the ten programs, table below) | `derivations/*.err` |
| dynamic derivation, nodes and depth | 62 to 842, depth 12 to 109 | 175 to 932, depth 16 to 109; one program capped | `derivations/*.err` |
| nodes per source line | about 10 to 60 | static 13 to 41, dynamic 13 to 215 (`dec.valrec_fn`: 858 dynamic nodes over 4 lines) | the table below |
| search attempts | 336 to 2,287 static, 493 to 6,283 dynamic (`exp.handle_rules` 205,642) | 855 to 2,260 static, 1,453 to 7,046 dynamic (`exp.handle_rules` 205,990) | `derivations/*.err` |
| unifications | 7,300 to 26,800 a program, most in the basis | 67,900 to 76,800 (`exp.handle_rules` 310,351), of which about 65,000 are the prelude's (a four-line program: 67,271) | `derivations/*.err` |
| wall time per program | 25 to 52 ms (`exp.handle_rules` 709 ms) | 150 to 366 ms with both trees printed (`ms-total`); wall 0.15 to 0.37 s; the harness's median 0.18 s without trees | `derivations/*.err`, `*.time`; `harness3/times` |
| the fixed cost | 25 to 32 ms, the spec parsed in 17 to 21 ms | 180 to 212 ms: the three spec files loaded in 44 to 53 ms (`ms-load`), the prelude 135 to 159 ms (`ms-prelude`: 70 to 90 static, 14 to 19 dynamic; 209 declarations in 10 structures, M3-STATUS.md) | `derivations/*.err` |
| the HaMLet differential | 218 of 292 (`tests/out/spec-hamlet.log`, M1, unclassified) | 221 of 292 after the column and kinds fixes; the 71 rows classified: 24 HAMLET-GAP, 19 POSITION, 14 KIND-GRANULARITY, 6 READING (three readings R1-R3), 6 HAMLET-FAILURE, 1 BOOK-DECIDED, 1 RUNE-EXTENSION | `tests/spec/hamlet-differential.md`, *By class* |

The ten programs (`--derive both --count`, each a separate run; the
dynamic tree to the default cap of 1,000; `NAME.txt` the two trees, one
per top-level declaration, `NAME.err` the `--count` line, `NAME.time` the
`/usr/bin/time` line):

| program | source lines | static nodes | depth | dynamic nodes | depth | wall s | RSS MB | tree lines |
|---|---|---|---|---|---|---|---|---|
| `dec.valrec_fn` | 4 | 164 | 24 | 858 | 109 | 0.19 | 36 | 1,030 |
| `dec.datatype.poly_tree` | 7 | 294 | 29 | 684 | 53 | 0.18 | 36 | 986 |
| `dec.exception_decl` | 10 | 301 | 28 | 352 | 36 | 0.17 | 32 | 669 |
| `exp.handle_rules` | 10 | 413 | 32 | 415 (capped) | 36 | 0.37 | 73 | 871 |
| `exp.let_scoping` | 13 | 175 | 18 | 175 | 16 | 0.15 | 28 | 368 |
| `pat.ref_deref` | 10 | 178 | 16 | 178 | 18 | 0.17 | 29 | 388 |
| `ty.infer.letpoly_id` | 9 | 347 | 26 | 760 | 48 | 0.18 | 36 | 1,131 |
| `mod.functor_basic` | 18 | 407 | 31 | 932 | 47 | 0.22 | 46 | 1,365 |
| `mod.ascription.opaque_basic` | 9 | 274 | 20 | 284 | 22 | 0.16 | 33 | 584 |
| `mod.wheretype_basic` | 8 | 218 | 20 | 273 | 32 | 0.17 | 34 | 507 |

Source lines are the non-blank, non-comment lines of the program. The
wall time and RSS include the spec load and the prelude. `exp.handle_rules`
is the one program whose dynamic phase went past the cap: its `deep 1000`
recursion ran as tail calls below depth 1,000 (`--count`: 12,882 tail
calls, the trail at 37,803 entries) and the dump ends with the cap line.

**One derivation checked against the book.** `dec.valrec_fn.txt`, lines
1-38, the static tree of `val rec fact = fn 0 => 1 | n => n * fact (n - 1)`:
rule 15 (`val tyvarseq valbind`) over rule 26 (`rec valbind`) over rule
25 (`pat = exp`); under 25 the pattern `fact` through rule 40 to rule 34
(a variable pattern, `{fact |-> (int -> int, v)}`) and the expression
through rule 12 (`fn match`) to rule 13 with its option (`13.1`, `mrule |
match`), each `mrule` by rule 14; the first rule's pattern `0` by 40 and
33 (a special constant pattern), its body `1` by 7 and 1; the second's
pattern `n` by 40 and 34, its body `n * fact (n - 1)`, which the derived
forms have made `* {1 = n, 2 = fact (- {1 = n, 2 = 1})}`, by rule 8
(application) with the operator `*` through 7 and 2 (a value identifier
instantiated at `int * int -> int`) and the record argument by 3.1, 6.1
and 6 (the rows), inside which `fact (- ...)` is rule 8 again, `fact` by
7 and 2 at `int -> int` (rule 26's `C + VE` has given it that type, which
is what makes the recursion monomorphic, the book's comment to rule 26),
and `(- {1 = n, 2 = 1})` by rule 5. The context grows from `E{10,12,150}`
to `E{10,12,151}` under rule 26 (the `VE` of the recursion added) and to
`E{10,12,152}` under rule 14 (the pattern's `n` added). The dynamic tree
(lines 39-44) is rule 114 over 126 over 124, the closure by rule 108 and
the pattern by 143 and 135, with the closure's `VE` showing `fact` bound
to itself by `Rec` (rule 126). That is the book's derivation, rule for
rule.

**The format, and what a replay needs.** One node per line, `[rule
N<.i>] INPUTS |- PHRASE => OUTPUTS`, the kids indented by two spaces
(`README.md`, *The derivation format*). Judge 4 of *Testing runespec*, an
independent checker that tests whether a node is an instance of its rule
without searching, and M9's replay in HOL4, need three things the line
does not carry: the inputs and outputs in full rather than abbreviated
and cut (a printer's change: `Term.short` and `Deriv.cut` are the
abbreviations), the phrase as the spec's term rather than pretty-printed
(a printer's change), and the state before and after a dynamic node and
the instantiated side conditions (an engine change: `Engine.deriv` keeps
`rule`, `inst`, `key`, `ins`, `phrase`, `outs`, `kids`). A fourth thing
the dumps showed, under D7 below: the node of a rule concluded by the
exception convention does not keep the derivation of the premise that
raised.

## (e) D2, D3, D6 and D7 against the evidence

**D2, nominal and first order: confirmed.** Names are atoms with a stamp
(`term.sml`, `Atom (kind, stamp)`), one counter for type names, exception
names, addresses and unification variables (`Term.fresh`), never reset,
so a derivation the search abandons leaves no trace in the names of the
one that succeeds: the static phase backtracks through 4.4 million rule
attempts in `fib 20` (M3-STATUS.md, first pass) and the counters never
confused a name. No phrase term carries a binder: `fromast.sml` builds
first-order terms, and the only fresh syntactic names are the derived
forms' `vid new` of `# lab` and `while`, generated there. Names are
renamed apart where the book says they are: rule 54 renames the result's
`T'` (reading 54.names), rule 63's lookup returns the signature with its
bound names renamed apart, and rules 53, 54, 63, 71, 80 and 86 take fresh
names from the counter, so `T inter (T of B) = {}` holds by construction
(M3-STATUS.md, the Modules pass, item 2). The HOL4 export carries the same
representation without a binding library: `tyname = TyName atom num bool`
in `SpecObjScript.sml`, `t notin T of C` as `~MEM t (T_of_Context C_)`, as
D8 wanted. What needed more than the atom: its **equality attribute**,
which the book settles after the name exists. A datatype's fresh name
starts at the maximal attribute and `TE maximises equality` lowers it
(M3-STATUS.md, first pass, item 7; `Term.setEq`); a specification's fresh
name of rule 80 has an undetermined attribute until rule 69 or 70 settles
it (reading 80.equality); the unifier discharges equality obligations
once a unification's structure has unified (`Unify.eqPending`, 17 lines,
the Modules pass). In the export the attribute rides beside the stamp,
names compare by stamp (`same_tyname`), and `maximises_TyEnv` quantifies
over the sets of names to flip. The second thing: an exception name must
remember its `vid` for the oracle's `uncaught exception` line
(`Term.exnames`), a table beside the atom.

**D3, kinds and readings beside the rules: confirmed, with the kinds that
carried information named.** `--check-spec` over the 259 instances: 445
premises, 296 judgement (4 recursive, 2 negated, 1 family), 4 generator,
5 fresh, 32 `after` (22 check, 10 function), 42 function(rev), 22
function, 33 check, 6 delayed. The kinds that carried information the
dataflow does not: `generator` (rules 2, 35, 41, 78: instantiate and let
the later premises solve), `fresh` (99, 130, 80: a counter), `recursive`
(17, 19, 26, 71: the skeleton agreed with the output), `after` (the
closure of 15 and the set tests of 4, 14, 17, 26, 53, 54, 63, 65, 86-89:
evaluated once the judgements are solved), `lookup` (fails when
undefined), and `tail` (the 33 rules of D7's schema). The 64 **mode lines
were never consulted** by the engine: `RsParse.modes` is read by
`--check-spec` and by the admissibility analysis alone, which reports 8
violations, all rule 28's and rule 81's free `t` that the recursion of 17
and 71 fixes (`check-spec-m3.txt`, `warnings: 0 loader, 8 mode, 8
undetermined outputs`). The 18 **readings** sufficed: 2.instantiate,
15.close, 17.fresh, 99.fresh/130.fresh, E.default, E.scon, 4.11.records,
4.11.warnings, 54.names, 5.6.match, 78.choice, 80.fresh, 80.equality,
87.free and 8.batch are the engine's; 126.rebind, E.negation and
4.4.closed name Rune's choice for the Rune layer. What the kinds did not
cover and the engine added as code, each a candidate for a kind at M4:
the condition forms of Modules (`@>=<` matching, `@funsiginst`, `@in` as
a one-candidate generator, `@admits`, `@implies`, `@some`, `@not`,
`@wellformed`), the iterated family `@iterate` of rules 22 and 121, the
indexed lookup of rule 78, the delayed `arity t = k`, and the negated
premise of rule 187, which is not run (M3-TODO item 21).

**D6, the book's objects literally: confirmed.** `term.sml`'s terms are
the objects of Figures 9, 10, 12 and 13 (`Env`, `Context`, `con`, `->`,
`rec`, `forall`, `Lambda`, tuples, finite maps as sorted association
lists, sets as sorted lists), the same objects section that
`SpecObjScript.sml` is generated from. Unification variables stand only
where the book guesses: rule 2's instantiation (`Builtins.instantiate`),
the free outputs of rules 11, 32, 34 and 38 (the 8 `undetermined outputs`
of `--check-spec`), and a record's remainder (`Con ("row", [m, tail])`).
Closure is `Clos` over the solved `VE` after the premises (reading
15.close), `tynames tau subset T of C` is a set test `after`, and there
are no levels. What the **equality attribute** needed: a flag on the
variable (`Unify.forceEq`: binding it forces the term to admit equality),
`''a` instantiated as an equality variable and generalised as `''aN`,
an overloaded class losing `real` under it, and `eqPending` above. What
the **rows** needed: a row variable with a tail, `equality RowType by
row-unification` in the `execution` section, and reading 4.11.records to
close it at the end of the top-level declaration with restriction
4.11.flexible as the error (`Main.defaultVars`). What overloading needed:
a class on the variable (`ovl`) defaulted where reading E.default says.
The cost of the literal objects at this scale: a median of 0.18 s a
program and 142 MB at most (section (c)), after two engine fixes
invisible in the text (a `Dom` membership as a lookup, the sorts of a
metavariable memoised: 20 per cent each, M3-STATUS.md, first pass). The
one deviation from "literal" is in the dynamic phase: two closures compare
by their match (`Term.isClosure`), because rule 136 compares a matched
value with `E(longvid)` even when `longvid` is a variable and a closure's
environment is a DAG that contains it.

**D7, static trees always, dynamic on demand and capped: confirmed, with
one defect found.** Every oracle run builds the static trees (the 4.11
warnings are computed from them, `exhaust.sml`); the oracle builds no
dynamic tree (`Engine.keepDynDeriv` false), and `--derive dyn` builds it
to `--derive-cap` (default 1,000), below which the rules run as tail calls
without nodes and the dump says so. The ten dumps above are the evidence:
164 to 413 static nodes, 175 to 932 dynamic, the cap reached once. The
schema is 33 lines of `execution` text (section (c)). The defect: a rule
concluded by the **exception convention keeps no node for the premise
that raised** (`engine.sml:776-777`, `abortWith` finishes the member
without `advance`), so under `[rule 102] ... deep 2 => [en53043]` the dump
shows the premises evaluated before the packet and nothing for the match
that raised (a three-line probe; the same is why the `deep 1000` subtree
of `exp.handle_rules` is absent). The book's convention concludes the
rule from the premises up to the one yielding the packet, so that
premise's derivation belongs in the tree; M4 keeps it, and the replay of
M9 needs it.

## (f) What M4 carries over, and what it redoes

Carried over from the prototype, with the lines of `wc -l` on 2026-10-08:

- `rsparse.sml` (1,366): the loader of the surface language, with the 23
  findings of `spec/sml97/README.md` on what the book's text needed; the
  premise table matched by specificity and class; the tail-shape
  inference; the mode analysis.
- `engine.sml` (823) and `unify.sml` (266): search with premise-prefix
  sharing, sorted metavariables, the occurs check on type sorts only, the
  state and exception conventions as schemas, the tail-call schema, the
  equality obligations.
- `term.sml` (207): the objects as terms, the atoms and their tables.
- `modules.sml` (157): the defines of 5.2-5.6 (realisation, enrichment,
  matching), which the `where` interpreter below may replace.
- `hol.sml` (958): the HOL4 backend's naming of datatypes, constructors
  and variables, the class-directed translation with its coercions, the
  reachability over the objects and grammar sections, the `Inductive`
  layout; its operations text is below under redo.
- the three spec files (2,392 lines) with their `execution`, `reading`
  and `restriction` sections; the harness lists `core-152.txt`,
  `mod-15.txt`, `err-67.txt`; the oracle wrapper
  `tests/spec/oracle-runespec.sh`; the rejection vocabulary of `README.md`
  and the runespec block of `tests/spec/kinds.txt`.

Redone at M4, each with what it replaces and its size today:

1. **The top-level loop of rules 87-89 and 184-189** (`main.sml`, the
   functions `runStatic`, `runDynamic`, `topdec`, `program`: about 90
   lines): rules 187-189 run from their text, which needs the negated
   judgement premise of 187 as an engine schema, `plus` on `Basis +
   Basis`, and the `|-STAT`/`|-DYN` keys; rules 184-186 as the Rune layer
   replaces them (the book's typographical `B'`).
2. **The initial basis from the parsed `basis` section** instead of
   `basis.sml`'s copy (241 lines; the 93 entries all parse,
   `check-spec-m3.txt`), including the overloading classes and defaults
   of Appendix E.
3. **Reading E.scon**: special constants typed by their kind alone today,
   with the literal-range check at the VM's 63 bits in `fromast.sml`
   (lines 31-43); the overloading of constants within their class
   (Appendix E.1), which is also where `ty.overload.literal_intinf` goes.
4. **The `where` bodies interpreted** or the honest count kept: the spec
   marks 14 defines `builtin` and the engine implements 34
   (`builtins.sml`, 543 lines; `modules.sml`), because `Clos`, `Rec`,
   `+`, `(+)`, `maximises`, `nonexpansive`, the lookups, the injections,
   `Inter`, the cut-down, matching and enrichment are SML functions of the
   book's `where` text. The HOL4 export has the same 20 bodies a second
   time, transcribed by hand into `hol.sml`'s operations text (about 190
   lines of HOL); a `where` interpreter would generate both.
5. **The engine's constant** on the loops: the three remedies of section
   (c), in `engine.sml` and `unify.sml`, and the gate's time taken again.
6. **The Rune layer's readings** as a layer (D12): 126.rebind,
   E.negation, 4.11.records' second reading, 4.4.closed (kept as
   Rune's), the overloading classes of Rune over `basis overloading`
   (Int with Int64 and IntInf, Real with Real32, String and Char with the
   wide ones); the five Basis programs then pass at M7 with the
   structures.
7. **`fromast.sml`** (597): the derived forms of Appendix A and the
   restrictions of 2.9 and 3.5 written in SML over Rune's AST; M6's
   reference parser reads the `grammar` and `derived` sections instead.
8. **The derivation record**: the exception convention's missing kid,
   the full printing and the state in the node (section (e), D7), for
   judge 4 and M9.

Stays as it is: `exhaust.sml` (296, the 4.11 warnings as a restriction's
implementation beside the rules), `prelude.sml` (260, M7's Basis grows
it), `errors.sml` (55), `pretty.sml` (90), `deriv.sml` (15),
`latex.sml` (67).

## The 20-rule export to HOL4

The rules chosen are the static Core's 1 to 15 with 17, 20, 26, 28 and
29: the atomic expressions, rows, expressions, matches and declarations
of 4.10 through rule 15's closure, then the datatype declaration (17, with
its recursive premise and its fresh names `t notin T of C`), the exception
declaration (20), the recursive binding (26, the other recursive premise),
the datatype binding (28, with `tyvarseq = alpha^(k)`, the type-name
abuse `(t, Clos VE)` and `arity t = k`) and the constructor binding (29,
four option instances). Together they exercise instantiation (rule 2's
`sigma > tau`), closure (15's `Clos_{C,valbind} VE` with 4.7's
non-expansiveness), the fresh names and `maximises equality` (17), the
recursive premises (17, 26), the injections (`VE in Env`, `(VE, TE) in
Env`, `{} <+ rho> in Type`), the subclass abuses the book allows (a type
for a scheme in 29, a type name for a type function in 28, `alpha^(k)` for
a type vector, `vid` for a `longvid`), and the option expansion (27
instances for 20 rules). Rules 16, 18, 19, 21-25 and 27 were left out for
the count; they bring nothing the twenty do not, except rule 22's
iterated family, which the backend refuses with a message.

    tools/spec-proto/runespec-proto spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs \
        --hol 1-15,17,20,26,28,29 --out tools/spec-proto/hol
    cd tools/spec-proto/hol && ulimit -v 3000000 && nice -n 19 timeout 900 Holmake -j 1     # tests/out/spec-proto/holmake.log

The backend reports `27 instances of 20 rules; 9 relations, 3 parameters;
14 object classes (7 datatype blocks), 16 phrase classes, 9 identifier
classes`. The files are 761 lines together (`SpecPreludeScript.sml` 48,
`SpecObjScript.sml` 472, `SpecRulesScript.sml` 241), under the brief's
2,000. `Holmake -j 1` succeeds: from clean in 28.8 s wall
(`holmake.log`: SpecPrelude 2.3 s, SpecObj 15.9 s, SpecRules 0.2 s, the
rest Holmake's linking), 17.3 s when the prelude's objects are cached. HOL
says three things in the log, each the book's reading: it generalises
`sigma` and `is` in rule 2's clause and `k` in rule 28's, the variables
that occur in the hypotheses alone, which is the existential the book's
"for some" means.

What HOL4 wanted, found by its rejections and fixed in the backend:

1. **`type` is a reserved word of `Datatype`** ("Wanted `=`; got `:`" in
   `ParseDatatype`): the class `Type` is the HOL type `semtype`; every
   other class is its name in lower case.
2. **A name a quotation does not know is a variable of a polymorphic
   type**, not an error at the name ("contains free type variable 'a" in
   `Hol_reln`, at clause 8 of `pat_binds`): the backend's hand-written
   operations named the infix pattern's constructor
   `Pat_pat1_vid_pat2` where the generator, through the loader's
   `baseName`, emits `Pat_pat_vid_pat`; the operations text now uses the
   generator's names, which is the argument for generating it too (item
   4 of section (f)).

What was done by construction rather than by a rejection: recursion over
the object datatypes written as the earlier transcription wrote it
(`/home/ruud/spec/lang/grok-4.6/hol/StatOpsScript.sml`: recursion on
`Type_rec row` and `Type_con taus t` rather than mutual functions over
the nested lists, so that HOL's termination prover finds the measure
itself), `nonexpansive`, `pat_binds` and `binds_exp` as inductive
relations (the book's grammar `nexp` is one), `End` on its own line,
HOL's constants `T`, `F`, `C` avoided by writing the metavariables `T_`,
`F_`, `C_`.

**What the dynamic rules would need** (M9 decides between the two): the
state convention threads a state through every premise, so either each
dynamic rule is expanded (`s_{i-1}, E |- phrase_i => A_i, s_i` for its n
premises) or the judgement is lifted to a state-passing relation once;
the exception convention adds, per rule with n judgement premises, up to
n instances concluding with the packet of the first premise that raises
(rule 104 exempt), about 112 further clauses for the dynamic Core's 74
instances if expanded, or one generic lifting in the pretty-big-step
style (Charguéraud 2013, risk 11); `APPLY`, `val(scon)` and the basic
values as parameters; the fresh premises `a notin Dom(mem of s)` and `en
notin ens of s` as the side conditions the book writes; and the objects
block must follow the phrase block, because `FcnClosure = Match * Env *
ValEnv` makes the dynamic objects depend on the grammar (the generator
orders blocks by dependency; the phrase classes would become one more
block in that order).

## Open

- The exception convention's missing derivation kid (D7), an engine
  change of a few lines in `Engine.abortWith`, left for M4 so that the
  gate's numbers stand as measured.
- `exp.while_loop` and `dec.fun.clauses_astra-tail-loop` against the
  minute: the owner's decision, section (c).
- The `--hol` export refuses rule 22's iterated family, rule 46's indexed
  family, the negated premise of 187 and every dynamic rule; M9 widens it.
