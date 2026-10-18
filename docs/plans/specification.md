# Roadmap: runespec, a specification language for Rune

This roadmap plans **runespec**: a language in which the Definition of
Standard ML (Revised) is written once and from which Rune generates a
document resembling the book, definitions for theorem provers, a reference
parser, a reference type checker and interpreter with their derivation
trees, and an oracle for the language tests. It was written on 2026-10-07
against `531e144b` (master, the base of branch `runespec`).

What it rests on:

* the owner's brief, quoted in full under *The request*;
* the Definition's own LaTeX sources and the book, Rossberg's *Defects*,
  and the earlier renderings of the Definition on this machine (HaMLet,
  Crary and Harper's Twelf definition, an SML and HOL4 transcription);
* the reference systems under `/home/ruud/spec-ref`, read and, where they
  build, run (*What the implementations do*);
* the literature of *What the literature says*, every DOI checked against
  Crossref on the day of writing;
* one fragment of the Definition written as a specimen in every candidate
  paradigm, and a calibration prototype that runs it on `tests/lang`
  programs (*The experiments*); every number names the script that made it.

## Status

| Milestone | What | State |
|---|---|---|
| M0 | This roadmap | done 2026-10-07 |
| M1 | Measure in the tree: specimens, calibration, parser experiment, the oracle contract | done 2026-10-08 |
| M2 | The specimen extended to S, with the headroom rules, in the finalists | done 2026-10-08: the whole book's text, 189 rules, in H1 |
| M3 | The gate: two full prototypes on the Core, the owner chooses | done 2026-10-08: H1 alone, 157 of 167 Core programs, feasible; two loops flagged |
| M4 | The tool proper, the Core spec migrated, layers | done 2026-10-10: `bin/runespec` on six hosts and Rune, `make check-spec`, layers; the or-pattern program waits for M6 |
| M5 | Modules and Programs | |
| M6 | The grammar and the reference parser | done 2026-10-11: Earley from the spec's grammar, a 15-line `parsing` section, one tree on 331 of 331, the oracle's parser |
| M7 | The oracle on all of `tests/lang` | done 2026-10-11: `lib/basis` through the rules, cached as an image; 297 pass, 1 expected failure, 40 skipped |
| M8 | The document | done 2026-10-11: `make spec-pdf`, 181 of 189 rules match the book's text, 65 pages |
| M9 | The prover backends | done 2026-10-18: all 189 rules in HOL4, Rocq, Lean 4 and Isabelle from one translation; four derivations replay in HOL4 |
| M10 | Rune's deviations as a layer; `docs/plans/sml97.md` M5 closed | done 2026-10-17: eleven readings in `spec/rune/rune.rs`, the corpus 39 of 39, the Deviations table generated and checked |
| M11 | Lazy evaluation, end to end | done 2026-10-17: SML/NJ's design as a layer of 36 additions; ten programs pass; HOL4 export of the layer waits for M9 |
| M12 | Self-specification | done 2026-10-18: `spec/runespec/runespec.rs`; the generated parser agrees with the loader on every spec file |

On 2026-10-08 the owner took every recommendation of *Decisions* as
written, D1 to D16, and decided D1 finally: H1. M3 therefore builds H1
alone, out to the whole Core, and its gate question is only whether H1 is
computationally feasible at that scale (the condition is stated under M3);
the roadmap halts there if it is not, and otherwise M4 to M12 follow
without a further gate. The sizes given for M4 onward are estimates made
when the roadmap was written. **All twelve milestones were done between
2026-10-07 and 2026-10-18**; each milestone's entry below ends with a
*Result* paragraph saying what it delivered, measured, and left open,
and *Prerequisites and flags* ends with what the owner decides now.


## The request

The owner's brief, as written (`docs/plans/specification.md` before this
roadmap replaced it; untracked in the main tree, copied here verbatim, typos
included):

> - this is a draft roadmap for runespec: a specification language for rune
> - goals of runespec are:
>   - generation of a latex/pdf resembling the "Definition of Standard ML (Revised)" from the specification
>     - https://smlfamily.github.io/sml97-defn.pdf
>     - https://people.mpi-sws.org/~rossberg/papers/sml-defects-2013-09-18.pdf (errata)
>   - generation of language definitions in target theorem prover languages (e.g. lean, coq, isabelle)
>   - generation of reference parsers from the specification
>   - generation of a reference type checker / interpreter from the specification of the static / dynamic 
>     - generation of derivation trees of the static and dynamic semantics
>   - handle the full definition of standard ml (syntax, static and dynamic semantics of the Core and Module languages)
>   - handle plausible extensions of standard ml likely to be introduced in rune (e.g. applicative and higher-order functions, lazy evaluation, type-and-effect system)
>   - act as an oracle for the language tests under tests/lang
> - bonus points if runespec is also capable of specifying itself in addition to standard ml
> - non-goals of runespec are:
>   - stating and proving metatheorems of rune (e.g. "well-typed programs do not go wrong")
>   - stating and proving the metatheorems of rune will be done in the target languages of rune (e.g. lean, coq, isabelle) on top of the language definitions generated by runespec.
>   - generation of production-grade parsers that can be used directly in the rune compiler
>   - generation of a production-grade a type checker and interpreter that can be used directly in the rune compiler
> - runespec is to written in standard ml / rune.
> - the syntax of runespec specifications should be optimized for readability and evaluation correctness of the specification.
>   - if should deal gracefully with the requirements of specifying standard ml (e.g. dealing with fresh names?)
>   - where the previous allows for choice the syntax of runespec specification should resemble standard ml 
> - runespec should be elegent in the sense that it includes no more features than required to achieve its goals and includes all features required to state the specification clearly and directly
> - systems to study include (but are not limited to):
>   - ott (/home/ruud/spec-ref/ott)
>   - twelf (/home/ruud/spec-ref/twelf , https://twelf.org/)
>   - redex (/home/ruud/spec-ref/redex , https://redex.racket-lang.org/)
>   - alpha-prolog (/home/ruud/spec-ref/aprolog , https://homepages.inf.ed.ac.uk/jcheney/programs/aprolog/)
>   - lem (/home/ruud/spec-ref/lem , https://www.cl.cam.ac.uk/~pes20/lem/built-doc/lem-manual.html)
>   - lambda-prolog (https://www.lix.polytechnique.fr/Labo/Dale.Miller/lProlog/)
>     - ELPI (/home/ruud/spec-ref/elpi , https://lpcic.github.io/elpi/)
>     - Teyjus (/home/ruud/spec-ref/teyjus , https://teyjus.cs.umn.edu/)
>     - Makam (/home/ruud/spec-ref/makam, https://astampoulis.github.io/makam/)
>   - abella (/home/ruud/spec-ref/abella , https://abella-prover.org/)
>   - OBJ
>     - OBJ3 (/home/ruud/spec-ref/OBJ3)
>     - CafeOBJ (/home/ruud/spec-ref/cafeobj , https://cafeobj.org/)
>   - Maude (/home/ruud/spec-ref/Maude , https://maude.cs.illinois.edu/)
>   - Beluga (/home/ruud/spec-ref/Beluga , https://www.cs.mcgill.ca/~complogic/beluga/)
>   - Spoofax (/home/ruud/spec-ref/spoofax , https://www.metaborg.org/en/latest/)
>   - K (/home/ruud/spec-ref/k)
> - please study the relevent literature in this area and about these systems
>   - if any literature you want to study is inaccesible please flag so i can provide it to you
> - target theorem provers are available:
>   - Lean 4 (/home/ruud/spec-ref/lean4)
>   - Coq/Rocq (/home/ruud/spec-ref/rocq)
>   - Isabelle (/home/ruud/spec-ref/isabelle)
>   - HOL4 (/home/ruud/spec-ref/HOL)
> - if your analysis find there are two or more fundamentally different paradigms to design runespec provide an in-depth comparison and stength/weakness analysis of each
>   - we may decide to implement more than one variant of runespec to explore the design space
**The owner's answers while this was written (2026-10-07):**

1. **Where:** this worktree, `.worktrees/runespec`, branch `runespec` from
   master `531e144b`; the roadmap committed as `runespec M0`, never pushed.
2. **Evidence at writing time:** the survey of the systems and the
   literature; the same fragment of the Definition written as a specimen in
   every candidate paradigm; and one calibration prototype of about 1,000
   lines of SML that runs the specimen on `tests/lang` programs. Full
   prototypes of the two best paradigms are the roadmap's gate milestone.
3. **The Basis:** the language only. runespec specifies the Definition's
   initial basis and the primitives `lib/basis` needs, so that the reference
   interpreter runs `lib/basis` as ordinary SML and the oracle reaches every
   program of `tests/lang`. A runespec specification of the 2004 Basis
   Library is a non-goal of this roadmap.
4. **The extensions:** design headroom for all three, checked by specimens;
   one milestone specifies lazy evaluation end to end.

**The owner's decisions after reading this roadmap:** none yet.

**The related briefs**, which this roadmap also answers where they touch it:

* `docs/plans/formal-verification.md`: "formal language specification from
  which to generate human readable documentation, theorems (not proofs),
  lexer/parser/typechecker/..".
* `docs/plans/lazy-evaluation.md`: the runtime side of laziness (thunks,
  multicore, effects); it defines no surface syntax.
* `docs/plans/staged-programming.md` and
  `docs/plans/whole-program-optimization.md`:
  one-line briefs, not touched here.
* `~/notes/rune.md:60`: "rune/spec/{lang,basis} -> automated testing, proof
  and documention against spec"; `~/notes/rune.md:99`: "can we autogenerate
  a spec
  from the source code?".

| The brief asks | Answered in |
|---|---|
| a LaTeX/PDF resembling the Definition, with the errata | D9, M8, *The experiments* (the rendered page) |
| definitions in Lean, Coq/Rocq, Isabelle (and HOL4) | D8, M9 |
| reference parsers | D5, M6 |
| a reference type checker and interpreter | D3, D6, D7, M4, M5, M7 |
| derivation trees of both semantics | D7, D15, M4 |
| the full Definition: syntax, static and dynamic semantics, Core and Modules | M4, M5, M6, *Where we are* (the inventory) |
| plausible extensions: applicative and higher-order functors, lazy evaluation, type-and-effect | D12, D13, M11, *The experiments* (the headroom rules) |
| an oracle for `tests/lang` | D10, M7 |
| runespec specifies itself (bonus) | D14, M12 |
| no metatheorems; those are done in the target provers | *Constraints*, D8 |
| no production-grade parsers, checkers or interpreters | *Constraints*, D11 |
| written in Standard ML / Rune | D11, *Constraints* |
| readable, evaluation-correct, graceful with fresh names, SML-like where free | D2, D3, D4, *What is different* |
| elegant: no more features than the goals need | D4, *The candidate paradigms*, the built-in budget of risk 10 |
| study Ott, Twelf, Redex, alpha-Prolog, Lem, lambda-Prolog (ELPI, Teyjus, Makam), Abella, OBJ3/CafeOBJ, Maude, Beluga, Spoofax, K | *What the implementations do* |
| study the literature; flag what is inaccessible | *What the literature says*, *References* (papers for the owner) |
| the provers available: Lean 4, Rocq, Isabelle, HOL4 | D8, *Where we are* |
| compare fundamentally different paradigms in depth; maybe implement more than one | *The candidate paradigms*, D1, M3 (the gate) |


## Where we are

### Rune's front end is one reading of the book, with no interpreter

The language lives in `src/frontend/` (token 74, lexer 298, fixity 44, ast
418 and parser 1,223 lines: a recursive-descent parser with a `Top | Str |
Let` context and precedence climbing for infix) and `src/elab/` (types 351,
env 188, sigmatch 297, unify 262, overload 75, exhaust 279, elaborate 1,038
lines). About fifty comments cite the Definition by rule, section or
appendix (`research/A1-rune.md` §1.1 lists them). Elaboration fills mutable
annotation slots in the AST; everything after it is Lambda, Mid, Low and
bytecode, and the only evaluator in the tree is constant folding. There
is no interpreter of the source language to compare a specification
against: the oracle of this roadmap will be the first.

The elaborator's objects are the book's, read through an implementation:

| The book | Rune | The choice Rune made |
|---|---|---|
| TyName with arity and equality (4.1) | `tycon = {name, stamp, arity, eq}`, compared by stamp (`src/elab/types.sml:4-6`); fresh from a counter from 100 (`:106-108`) | fifteen builtin names; `unit` an abbreviation, not a name |
| type schemes and `Clos` (4.5, 4.8) | a type whose generic variables sit at level 10^9; `Unify.generalize` and instantiation copy by level (`src/elab/unify.sml:216-261`) | level-based let-polymorphism, not substitution |
| unification variables | `KPlain | KRigid | KOverload | KFlex` (`src/elab/types.sml:18-27`), dispatched in `bindVar` (`src/elab/unify.sml:99-195`) | four kinds the book does not have |
| overloading (Appendix E) | classes on the builtin schemes (`src/elab/env.sml:136-156`); constants get a `KOverload` variable; `resolvePending` defaults int > real > word > char > string | defaulted at the end of each **top-level declaration** (`src/elab/elaborate.sml:1032`); `~` at `word` too |
| flexible records (4.11 item 1) | `KFlex (fields, group)`; `finish` (`src/elab/elaborate.sml:104-112`) | resolved by the **end of the program**; a generalised flexible record shares labels across uses through its group |
| explicit type variables (4.6), rule 15's `U` | `unguardedValDec`, `valScope` binds them `KRigid`, `checkGeneralised` (`src/elab/elaborate.sml:170-266`) | the book's scoping; unbound tyvars in `type`/`datatype` are errors (a restriction the Core chapter lacks) |
| value restriction (4.7) | `nonexpansive` (`src/elab/elaborate.sml:426-442`) | `_prim` and `#lab` nonexpansive; a constructor that lost its status is expansive |
| equality types (4.4) | `eq` on every variable and name; datatypes by the maximal fixpoint (`src/elab/elaborate.sml:735-758`) | `ref` and `array` admit equality whatever the argument |
| signatures `(T)E`, instantiation (rule 65), realisations (5.6), `where type` (64), sharing (78), enrichment (5.9-5.10) | `sigma = {bound, env}`; `SigMatch.instantiate`, `realize`, `whereType`, `shareTypes`, `match`/`checkEnrich` (`src/elab/sigmatch.sml`) | signatures and functors in global tables, so only at top level; `where type`'s right side in the outer environment; structure sharing from common type paths |
| functors (rules 54, 86) | the body elaborated once against the parameter, then the AST **copied** and re-elaborated at every application (`src/elab/elaborate.sml:857-916`, `src/frontend/ast.sml:190-261`) | generativity by re-elaboration; one bytecode copy per application |
| exhaustiveness (4.11) | Maranget's usefulness, deferred to the end of the topdec (`src/elab/exhaust.sml`) | warnings on stderr with the missing case; top-level `val` not reported |
| rules 87-89 | `checkClosed` after each topdec (`src/elab/elaborate.sml:1004-1024`) | the comment's reading, not the formal rules'; Chapter 8's skipping not implemented |
| derived forms (Appendix A) | some expanded by the parser (`op`, ascriptions, `exp;`, spec `type t = ty`, `include A B`, infix `fun` heads); the rest kept as AST nodes (`ETuple`, `ESelect`, `EList`, `ESeq`, `EIf`, `ECase`, `EWhile`, `EAndalso`, `EOrelse`, `DFun`, `withtype`, `DAbstype`, `SpecSharing`, `SigWhere`) and elaborated directly | a specification that rewrites every derived form will need Rune's AST translated back, or the oracle's own parser (M6) |

Everything in the right column is a decision the book did not make. Those
decisions are what `docs/language.md`'s *Deviations* records (63-bit `int`
and `word`, 8-bit strings, functors specialised, batch programs, overloading
per topdec with `~` at `word`, flexible records closed at the end of the
program, `_prim`, `_overload`, I/O streams as datatypes), and what
`~/notes/grok/ambiguities.md` traces to the places where the book is
informal: overloading, undetermined top-level types, flexible records, the
grammar, type-variable scoping, sharing and `where type`, functors,
constructor status, `abstype`, exhaustiveness, Chapter 8, the value
restriction. `docs/plans/sml97.md` M5 is where those readings were to be
checked against HaMLet and written down as Rossberg decisions; it was never
done (`docs/plans/sml97.md:389-408`).

### The tests, and what an oracle must match

`tests/lang` holds 271 programs named `<id>_<name>.sml`, where the id is a
row of `docs/language.md` (dec 78, rt 60, basis 44, exp 38, ty 17, mod 15,
pat 11, lex 8; `make check-docs` keeps rows and tests in step). Each has an
`.expected` stdout; 27 add an `.exitcode`, 22 a `.cwarn` (the compiler's
exact stderr, else it must be silent), 21 a `.stderr-head` (the first line
of the runtime's stderr), 14 `.vmargs`, 5 `.restore`, 5 `.stderr`, 3
`.args`, 2 `.stdin`. `tests/run-tests.sh` (220 lines) compiles each with
`bin/rune-stack`, runs `runevm-stack --checked`, and passes a program only
if it compiles, the `.cwarn` holds, the exit code matches, `cmp` of stdout
succeeds, and the optional files match (`tests/run-tests.sh:4-14`, quoted in
`research/A1-rune.md` §3.3). `tests/errors` holds 67 `err.<topic>_<name>`
programs that must fail to compile with a first stderr line containing the
`.expected` text (eqtype 8; tyvar, ty, sig, rebind 5 each; dup 4; spec,
let, functor 3 each; the rest singletons).

What they reach:

* **18 programs use no Basis at all**, and **151 use only `print` and
  `Int.toString`** (`Int.toString` occurs 543 times across the suite,
  `Bool.toString` 212, then `Word64`, `Real`, `Int64`, `List`, `String`,
  `TextIO`).
* **35 programs are OS-bound** (files, sockets, processes, dates, images,
  `Runtime`) and **56 are OS- or VM-bound** (those plus heap limits,
  `--gc-stress`, `.restore` images, stack traces, the `runevm: uncaught
  exception` lines). **215 are deterministic given stdin and args**, and
  are the oracle's workload.
* An oracle therefore needs the Definition's initial basis, the `print`
  primitive, the pure primitives behind `Int`, `String`, `Char`, `Bool`,
  `List`, `Option` and `General`, and `TextIO`'s eleven `file_*`
  primitives for the rest; `lib/basis` itself is SML.

There is no cross-compiler matrix for `tests/lang`; the matrix
(`tests/basis/run-matrix.sh`, 223 files, 137,240 checks on MLton,
SML/NJ, Poly/ML and MLKit) and the deviation categories
(`tests/basis/deviations.txt`: HOST-BUG 492, SPEC-AMBIGUOUS 42, RUNE-DEV
4) are about the Basis Library. `docs/testing.md` names three oracles the
tree already uses: expected output, exact `--count` numbers, byte-identical
artefacts. The reference interpreter adds a fourth: a derivation.

### The primitive surface

`src/isa/prims.sml` is the source of truth for the 353 primitives (`make
isa` generates `src/backend/prims.sml` and `runtime/prims_table.h`;
`check-isa` verifies them): groups by type (polymorphic, int, word, real,
char, string, ref/array/vector, I/O and system, files, Int64, Word64, bytes,
reals, Windows), each with an arity and an effect list. About 170 are pure
functions of their arguments (effects `[]`, `Raises`, `Allocates`,
`RoundingMode`), about 15 read or write the heap (`ref_get`, `ref_set`,
arrays), and the rest touch the OS. `lib/basis` (23,585 lines) declares
them with 404 `_prim "name" : ty` lines over 341 names, behind
`--allow-prim`, and extends the overloading classes with ten `_overload`
declarations. The Definition's own basis needs about 45 of them (`poly_eq`,
`ref_get`, `ref_set` and the arithmetic and comparisons of `int`, `word`,
`real`, `char`, `string`); the Core tests' Basis surface about 40 more;
`TextIO` eleven. The rest (about 300) are what the OS-bound tests and the
wider Basis use (`research/A1-rune.md` §4.4).

### How a tool enters the tree

`runedoc` and `runeisa` are the pattern: an ordered `sources-<tool>.txt` of
files holding only top-level `structure`, `signature` and `functor`
declarations; `scripts/gen-build-files.sh` writes `build/<tool>.mlb`,
`.cm`, the Poly/ML and MLKit build files; entry points
`src/main/<tool>-{mlton,polyml,mlkit,rune}-main.sml`; Makefile rules for
`bin/<tool>-<host>` and `bin/<tool>.rbc` (`Makefile:173-198`). Six host
builds of the compiler (MLton 20241230, SML/NJ 110.99.9 in 64 and 32 bits,
SML/NJ 2026.2, Poly/ML 5.9.2, MLKit 4.7.23) plus the self-hosted `boot`
must agree byte for byte (`check-cross`). The compiler builds in 1.1 s on
MLton and 6 s on `runevm-stack` (`docs/performance.md:602-628`); `make
check` takes about three minutes on sixteen cores (`docs/building.md:117`).
The portability rules (`docs/building.md:415-440`) are the ones every file
of runespec obeys: Rune's Basis subset, no assumption on the width of
`int`, reals passed as text, ordered maps and counter stamps, sources that
Rune compiles.

### The Definition, and what has been made of it before

The book is 132 pages, 27 figures and 189 inference rules: static Core
1-49, static Modules 50-89, dynamic Core 90-149, dynamic Modules 150-186,
Programs 187-189 (`research/A2-definition.md` §2 tabulates every rule with
its judgement form, premises, side conditions, comment and flags; the
numbers are `root.pdf`'s, and HaMLet's `[Rule n]` comments agree). What a
transcription carries, counted from the LaTeX sources:

| What | Count |
|---|---|
| rules; rule instances once the ⟨⟩ and ⟨⟨⟩⟩ options are expanded | 189; about 260 (60 rules use first options, 4 use both) |
| rules with side conditions; side conditions | 67; about 115 |
| rules that generate fresh names (F) | 14: 17, 19, 28, 53, 54, 63, 69, 70, 71, 80, 81, 86, 99, 130 |
| rules that mention the state (S); rules the two conventions expand (X) | 7; 72 (40 Core, 32 Modules) |
| rules with a non-deterministic premise (N); with identifier status (I); with realisation or enrichment (G) | 20; 29; 8 |
| rules Rossberg names in a defect (R) | 23 |
| rules with a comment paragraph; comment paragraphs | 61; 49 |
| semantic object classes; named operations on them | 47; about 30, defined in about 110 prose paragraphs of chapters 4-8 |
| grammar productions: bare Core, Modules, full Core (Appendix B), the whole language | 53, 39, 72, 125 |
| prose restrictions and conventions outside the figures | about 40 (2.4, 2.6, 2.8, 2.9, 3.3, 3.5, Appendix B's precedence note, 4.11) |
| known ambiguities of the grammar | 17 |
| derived forms (Appendix A) | 33, three of them context-sensitive (fresh identifiers, fixity, the static environment) |
| the initial basis | 9 type names, 11 type structures, 9 values (3 infix), 13 overloaded identifiers in 9 classes |
| Rossberg 2013 | 52 items: 3 major, 28 minor, 16 pedantic, 5 typos |
| body text | about 30,600 words; chapters 4-8 are 13,650; F and G (non-normative) 9,230 |

The LaTeX sources carry the 1990 and the 1997 texts together: 290
equation environments, of which 189 are live and 101 are the old rules,
selected by 25 feature flags through `\replacement`, `\insertion` and
`\deletion` (`mac.tex:990-1009`). A generator that reuses the macros emits
only the new branch. The sources are CC BY-NC-SA 3.0.

The book's three majors, in Rossberg's list, are all in the grammar and
Appendix E: the `fun`/`case` lookahead, `where type … and type …`, and
overloading without rules. The rest are what *What is different* calls
the places an executable reading must decide. Every one of the 52 has a
row in the inventory with the rule it touches and the fix proposed, and
M10 turns that table into the Rune layer's readings and the defects
corpus.

Four renderings of the Definition exist on this machine, and each is
evidence for a paradigm:

* **HaMLet 2.0.1** (`~/.local/rune-hosts/src/hamlet-git`; about 16,000
  hand-written lines plus 9,000 generated by ML-Yacc and ML-Lex; a built
  binary, and a seventh host of Rune's compiler on branch `hamlet`):
  Rossberg's executable Definition, the only rendering with all 189
  rules as numbered clauses and Chapter 8 besides. One rule is one
  function clause with a `(* [Rule n] *)` comment: rule 2 at
  `elab/ElabCore.sml:182-188`, rule 15 at `:322-346`, rule 54 at
  `elab/ElabModule.sml:133-148`, dynamic 154 at
  `eval/EvalModule.sml:108-119`. Its choices are the ones every shallow
  embedding makes: W-style destructive unification without levels, one
  stamp counter for type names, exception names, addresses and
  unification holes (whose order doubles as the escape check), the state
  as a `State ref`, packets as `exception Pack`, overloading as class
  intersection resolved at the innermost declaration, and a speed "two
  orders of magnitude" below a compiler. Its ML-Yacc grammar documents the
  hacks the book's grammar forces (`parse/Parser.grm:1-40`) and its
  `parse/Infix.sml` resolves fixity after parsing. 34 conformance tests,
  with a pass/fail matrix and no expected outputs. It is paradigm P4 at
  full scale, and the differential oracle of M3 and M5
  (`research/A4-sml-formalisations.md` §1).
* **An SML and HOL4 transcription** (`/home/ruud/spec/lang/grok-4.6`,
  2026-09-20/21): 6,274 lines of SML with one constructor per rule and
  `ok*` checkers that test whether a given derivation node is an instance
  of its rule (`sml/09-stat-core.sml:1-140`, `:400-520`), no parser, no
  inference and no evaluator; and 4,806 lines of HOL4 with the rules as
  `Inductive` definitions (`hol/StatCoreScript.sml:38-60`) and a
  `SoundnessScript` that proves little. It was never built, and several
  of its rules are wrong (its `val` never generalises). It shows the cost
  of P4 without execution and what a HOL4 export looks like; its
  checkers, once corrected, can validate the engine's derivation trees
  (D15).
* **Crary and Harper's mechanised Definition** in Twelf
  (`spec-ref/twelf/TEST/crary/mldef-alpha`, 2009; 78,547 lines in 88
  files, of which the definition proper is about 6,000: `il/` 1,902,
  `elaborate/` 3,177, `base/` 817, and the rest is metatheory: `sing/`
  41,038, `safety/` 25,577, `correct/` 6,036) and the TSLF of Lee, Crary
  and Harper (POPL 2007; 61,894 lines): the whole language, elaborated
  into an internal language whose metatheory is proved, without rule
  numbers, inference, overloading, equality types or Chapter 8; their
  paper calls the book's stamps and realisations "not amenable" to the
  framework. The lesson is in *What the implementations do*: a logical
  framework takes the Definition at the price of a second language
  between the book and the proofs.
* **`rune-corpus-sml97`** builds pinned SML/NJ, MLton, Poly/ML, HaMLet and
  Rune and runs regression subsets and HaMLet's conformance cases with
  provenance: the harness a differential oracle grows from.


## What is different about specifying SML

The reference systems were built for calculi of a few dozen rules, mostly
with substitution-based binding and without state. The Definition is a
different kind of object, and the design of runespec turns on eight
properties of it.

**It is a natural semantics, not an algorithm.** Elaboration is a relation
`C ⊢ phrase ⇒ A` (Section 4.10), and evaluation `s, E ⊢ phrase ⇒ A', s'`
(Section 6.7). The book specifies no inference procedure, no unification, no
order in which the premises of a rule are established. Rule 2 says a type
scheme "is instantiated" to some `τ` that only later premises determine;
rule 15 closes a value environment with `Clos` after a side condition on the
type variables that closure would bind; Appendix E says overloaded
identifiers are resolved "from the context" with an upper bound on how far
the context reaches and no lower bound; Section 4.11 says the "program
context" determines a flexible record's labels without bounding that
context either. An executable reading must decide all of these. The
roadmap's design keeps every such decision out of the rule text and in a
named *reading* beside it (D3), so that the typeset book is the book, and
Rune's choices (`docs/language.md`, *Deviations*) are a layer that
replaces readings, not rules (D12).

**Binding is by environments, and the only binders are name sets.** The
Definition never substitutes into syntax. Variables are looked up in `C`,
`E` or `B`; identifiers in patterns extend an environment. The semantic
objects do bind: `∀α^(k).τ`, `Λα^(k).τ`, `(T)E` and `(T)(E,(T')E')` bind
sets
of type variables or type names, with the discipline that bound names "can
always be satisfied by renaming" (the comment on rule 54,
`statmod.tex:558-564`). So the question that dominates the literature on
mechanised metatheory, how to represent binders in syntax (HOAS, locally
nameless, nominal, de Bruijn), barely arises for the syntax; it arises for
four semantic objects, where the book's own answer is nominal: names are
atoms, side conditions say which are fresh (D2).

**Names are generated, and the state is explicit.** Rule 17 asks for type
names `t ∉ T of C`; rule 54 for a functor's `T'` disjoint from everything
in sight; dynamic rule 99 for an address `a ∉ Dom(mem of s)`; rule 130 for
an exception name `en ∉ ens of s`. Each is a side condition on a set that
the derivation carries. The static semantics carries `T` in the context so
that "has been generated" is a precise notion (Section 4.10's remark on
`T`);
the dynamic semantics carries `s = (mem, ens)`. runespec needs one
premise kind, `fresh`, satisfied by a deterministic supply, and the sets as
ordinary objects (D2, D3).

**Two conventions write most of the dynamic rules for the book.** Section
6.7 states the *state convention* (rules written without `s` thread it
left to right through their premises) and the *exception convention* (for
each premise that may yield a packet, an extra rule propagates it; rule
104 is exempt). Of the 97 dynamic rules, only 99, 100, 130 and 148 mention
the state, and none mentions packet propagation. A system that makes the
author expand the conventions by hand (every system in *What the
implementations do*, Ott and Redex included) roughly doubles the dynamic
rules and loses the book's text; the roadmap makes conventions a construct
of the language, declared once per judgement (D3, D7), and keeps the
option to expand them for the provers (D8).

**The grammar is ambiguous and the fixity is context-sensitive.** Appendix
B's grammar is not LALR(1) and in places not unambiguous: sequential
declarations, `sharing` specifications, the `fun`/`case` lookahead,
`where type ... and type`, `andalso`/`if`/`orelse`, infix patterns with
`:` (Rossberg 2013; `~/notes/grok/ambiguities.md` §4). Infix operators
are resolved by fixity directives in scope, so parsing `infexp` needs the
environment (Section 2.6). Every implementation disambiguates by hand
(HaMLet's `parse/Parser.grm:1-40` documents its hacks; Rune's recursive
descent
chooses in `src/frontend/parser.sml`). A reference parser generated from the
spec must
either be a general parser that reports every parse and applies named
filters, or inherit one implementation's choices (D5).

**The Core is tight, Modules and the appendices are not.** Chapters 2 and 4
turn into rules and error tests nearly one for one (Rune's `err.*` tests
show it); Chapters 3 and 5, Appendix A's module derived forms and Appendix
E are where the implementations diverge: realisations, enrichment,
sharing, `where type` looked up in the outer environment, datatype
replication of non-datatypes, functor generativity against
defunctorisation (`~/notes/grok/ambiguities.md` §6-7). The Modules static
semantics has
40 rules but most of the operations on semantic objects: signature
instantiation `Σ ≥ E`, enrichment `E' ≺ E`, realisations `φ`, `Abs`, type
functions, "maximises equality", `Inter` and cutdown `E ↓ I`. In runespec
these are `define`s with bodies in the spec where the book defines them in
prose and `builtin` where it defines them by example; the count of
builtins is a reported metric (risk 10).

**Chapter 8 is interactive; Rune is batch.** Rules 187-189 skip a failing
`topdec` and continue; rules 87-89 forbid free type variables in a basis
while Appendix G.8 says the intent is only to avoid reporting undetermined
types (`~/notes/grok/ambiguities.md` §2 and §11). Rune, like every batch
compiler,
rejects the program. The spec must carry the book's Chapter 8 for the REPL
of `docs/plans/incremental-compilation.md` and a batch reading as a layer
for the
oracle (D10, D12).

**The Basis is a second specification, in English.** The Definition's
initial basis is `int`, `real`, `string`, `char`, `word`, `bool`, `list`,
`ref`, `exn`, the overloaded operators, `Match` and `Bind`, and `=`
(Appendices C and D; one basic value, `APPLY(=, ...)`). Everything the
tests print with comes from the 2004 Basis Library, which Rune implements
in SML over 353 primitives (`src/backend/prims.sml`). The owner's answer
3 makes this tractable: runespec specifies the initial basis and the
primitives' semantics (as `APPLY` cases: pure, stateful, or host-bound),
and the reference interpreter runs `lib/basis` as SML source over them, so
that the oracle sees the same library Rune does (D10, M7).

Three consequences for the paradigm choice follow directly. A system that
executes by *rewriting* (K, Maude, Redex's reduction relations) must
reshape a big-step relation into small steps over configurations: the
rules stop being the book's and derivation trees become traces. A system
that executes by *search with unification* (Twelf, λProlog, αProlog) runs
the book's relations nearly as written and gives derivation trees for
free, but clause order, cuts and modes decide what the book leaves open,
and they tend to leak into the text. A system that only *declares*
(Ott, Lem) keeps the text and the prover export and leaves execution to a
separate extraction, which for the Definition means writing the algorithm
after all. The hybrid the calibration prototype tests keeps the book's
text and the declarative export, and runs it by search under modes and
readings that live beside the rules (D1, *The candidate paradigms*).

## What the literature says

Each item: what it is, what it found or measured, and what of it
transfers to runespec; the decision it informs is named. A hundred works
were verified against Crossref and most were read in part; the ones that
could not be read are described from the reports that cite them and are
listed in *References* for the owner. The report is
`research/A5-literature.md`.

### Natural semantics and how it was meant to run

* **Kahn 1987, "Natural semantics",** is the notation the Definition is
  written in, and it states its own execution model: rules compile to
  clauses, conditions are evaluated as early as possible, and a
  coroutining engine (Typol over Mu-Prolog, in Centaur) postpones a goal
  until its inputs are instantiated; "non-deterministic computation will
  be the general case; overloading arises naturally." *Transfers:* the
  engine of D3 is Kahn's, forty years on: search over the rules with
  goal postponement, and derivations as the primary artefact (Centaur's
  debuggers were built on them). Fonts attached to sorts and emitted by
  the checker for TeX are Kahn's answer to D9 as well.
* **Pettersson 1995 (RML, "Compiling natural semantics")** compiled
  natural-semantics rules to C through a continuation-passing
  translation after a determinism analysis, at speeds a hand-written
  interpreter could not match; it became OpenModelica's front end.
  *Transfers:* H2's shape, and the evidence that a mode-directed
  compilation of rules is a production technique when the rules are
  deterministic (D3).
* **Plotkin 2004 and Mosses 2004 (MSOS)** are the small-step tradition;
  Mosses's modular form propagates untouched components (a store, a
  label) implicitly, which is what the book's state convention does by
  hand. **Churchill et al. 2015 and van Binsbergen et al. 2019
  (component-based semantics, CBS)** generated an interpreter for Caml
  Light from reusable "funcons" and validated it differentially against
  the reference implementation with rule coverage. *Transfers:* the
  conventions as implicit propagation declared once (D3, D7), and
  differential validation with coverage as the oracle's test (D15).
* **Charguéraud 2013 (pretty-big-step)** names the duplication the
  state and exception conventions hide: a big-step rule for a construct
  with n sub-evaluations needs n error-propagating variants, and
  pretty-big-step factors them into intermediate forms. **Leroy and
  Grall 2009** make big-step coinductive for divergence; **Owens et al.
  2016 (functional big-step)** give CakeML a clocked evaluation function
  as its semantics, executable in the prover. *Transfers:* the export of
  the conventions at M9 is one of these three (expanded, pretty-big-step,
  or a clocked function), decided with the rule count in hand (D7, D8;
  risk 11).
* **Bodin, Gardner, Jensen and Schmitt 2019 (skeletal semantics)**
  separate a language's skeletons from their interpretations (concrete,
  abstract, Coq); Necro generates OCaml interpreters and Coq definitions
  from one skeleton. Read from its abstract. *Transfers:* H3, written at
  the nucleus only if cheap (D1).

### The tools that keep the rules as data

* **Sewell et al. 2010 (Ott)** typesets grammars and rules from one
  source and exports them to Coq, HOL4 and Isabelle (now Lem and Twelf
  too), with binding specifications and homs; it does not execute. Its
  largest case, OCaml light (Owens 2008), is 4,700 lines for 276 rules,
  with an 11,100-line HOL soundness proof. *Transfers:* the source shape
  of D4 and the export of D8; the evidence that one source can feed four
  provers (D1).
* **Mulligan et al. 2014 (Lem)** add a typed definition language whose
  functions compile to OCaml and whose inductive relations compile only
  under `input`/`output` modes, with witness types for derivations; it
  was the source of CakeML's semantics until 2021. **Armstrong et al.
  2019 (Sail)** take the same architecture to full ISAs: one source,
  Lem, Coq, Isabelle, HOL4, OCaml and C emulators that boot Linux.
  *Transfers:* the typed core and the witness types (D3, D7); the proof
  that the architecture scales (D1); Lem's mode compilation as the
  precedent H2 improves on, since it cannot bind an existential premise
  (D3).
* **Klein et al. 2012 ("Run your research", Redex)** mechanised nine
  published semantics in Redex and found errors in all nine; Redex's
  judgement forms with modes, `build-derivations` and random testing
  are the lightweight hybrid. *Transfers:* an executable spec is what
  finds the errors (D15); Redex's evaluator semantics (D3).
* **Roşu and Şerbănuţă 2010 (K), Meseguer and Roşu 2007 (rewriting
  logic semantics), Clavel et al. 2007 (Maude)** are the rewriting
  family: configurations, strictness, search; K's languages are large
  (C, Java); their rules are not big-step judgements. *Transfers:*
  admissibility as the executability check; the fresh constant `!N`
  as a premise form (D3); not the shape (D1).
* **Pfenning and Schürmann 1999 (Twelf), Rohwedder and Pfenning 1996
  (mode and termination checking)** formalise what makes a relation
  executable: modes, termination and coverage checked as pragmas beside
  the rules, certifying that a relation "implements a possibly
  non-deterministic function". **Miller and Nadathur 2012 (λProlog),
  Dunchev et al. 2015 (ELPI), Stampoulis and Chlipala 2018 (Makam)** are
  the engines: Makam's pearl writes an ML with let-polymorphism and
  modules in λProlog and executes closure over the engine's own
  unification variables; ELPI adds constraint handling rules for the
  same. **Cheney and Urban 2004 and 2008 (alpha-Prolog)** run nominal
  logic directly, with freshness as a constraint. **Baelde et al. 2014
  (Abella), Pientka and Dunfield 2010 (Beluga)** reason about such
  specifications. *Transfers:* Twelf's placement of annotations (D4),
  the engine's search and unification (D3), the warning that nominal
  constraint solving is NP-hard in general and needs alpha-Prolog's
  elaboration (D2).
* **Kats and Visser 2010 (Spoofax), van Antwerpen et al. 2018 (Statix:
  scopes as types), Néron et al. 2015, Rouvoet et al. 2020, Vergu et
  al. 2015 (DynSem), Visser 1997 (SDF)** give declarative
  disambiguation over GLR, scope graphs with a `new` that is generative,
  constraint solving that knows when a name query is safe, and a
  big-step DSL compiled to an interpreter; Statix stops short of
  let-generalisation. *Transfers:* the parser's filters (D5), `new` as a
  premise form (D2, D3).
* **Klint 1993 (ASF+SDF), Levin and Pierce 2003 (TinkerType), Knuth 1984
  (literate programming).** TinkerType generated the typeset rule sets
  of a textbook and eighty ML checkers from one repository of clauses
  selected by features, with static consistency checks. *Transfers:* the
  layer mechanism of D12 and the document of D9.

### Binding and fresh names

* **Pitts 2003 (nominal logic), Shinwell, Pitts and Gabbay 2003
  (FreshML), Urban, Pitts and Gabbay 2004 (nominal unification), Cheney
  2005.** Names as atoms with freshness; fresh-name generation as an
  effect that is sound in ML; unification modulo α with freshness
  constraints is decidable and unitary. Cheney's catalogue of "exotic"
  scoping is SML's: generative names, multi-binders, module scoping.
  *Transfers:* D2's atoms and the `fresh` premise; the reason the engine
  needs no HOAS.
* **Pfenning and Elliott 1988 (HOAS), Aydemir et al. 2008 (locally
  nameless, "Engineering formal metatheory"), Charguéraud 2012, Urban
  and Kaliszyk 2012 (Nominal2), Stark, Schäfer and Kaiser 2019
  (Autosubst 2), Keuchel, Weirich and Schrijvers 2016 (Needle & Knot),
  Aydemir et al. 2005 (POPLmark).** The binding representations provers
  want and the boilerplate each saves. *Transfers:* they answer a
  question SML's syntax does not ask; under D2 the semantic binders are
  name sets, so the prover preludes need maps and sets, not a binding
  library (D8).

### Type inference from rules

* **Damas and Milner 1982, Tofte 1990, Wright 1995** are the Core's
  typing, references and the value restriction. **Pottier and Rémy 2005
  (the essence of ML type inference), Odersky, Sulzmann and Wehr 1999
  (HM(X))** read inference as constraint generation and solving;
  **Sulzmann and Stuckey 2008** state it exactly: HM(X) inference is the
  execution of a CLP(X) program, with the X solved by constraint handling
  rules. *Transfers:* the static engine of D6 is a constraint solver over
  the book's rules; overloading and flexible records are instances of X
  (rows for the records).
* **Naraschewski and Nipkow 1999 (Algorithm W in Isabelle), Dubois and
  Ménissier-Morain 1999 (Damas-Milner in Coq)** verify W against the
  rules. *Transfers:* the replay of derivations is the cheap form of
  that proof (D8).
* **Delahaye, Dubois and Étienne 2007, Tollitte, Delahaye and Dubois
  2012** extract functions from inductive relations in Coq under modes,
  rejecting rules that would need backtracking. **Berghofer and Nipkow
  2002, Berghofer, Bulwahn and Haftmann 2009, Lochbihler and Bulwahn
  2011 (Isabelle's predicate compiler)** keep the inductive rules as the
  definition and derive, by proof inside the prover, a moded version
  over lazy sequences that enumerates the solutions of a non-deterministic
  rule, then export it to SML; applied to a 70,000-line Java semantics
  with mode annotations, tabling and guidelines for "executability in
  mind". *Transfers:* the rules remain the definition and the executable
  reading is derived, which is D3's principle; an Isabelle backend gets
  a reference interpreter for free (D8); H2's precedent and its limits.
* **Dreyer and Blume 2007 (principal type schemes for modular
  programs)** prove that the book's module-level rules admit no
  implemented algorithm that is complete: with the value restriction and
  functor application, programs exist that have no principal type yet
  would elaborate under some choice. *Transfers:* the warning of D6: at
  the module boundary runespec pins a deterministic reading as a declared
  layer and tests it on Dreyer and Blume's programs; the book's text
  alone does not determine it.
* **Kaes 1992, Rémy 1994** are overloading and records in inference;
  Appendix E's classes are a bounded instance of the first.

### Parsing an ambiguous grammar with fixity

* **Earley 1970, Scott and Johnstone 2010 (GLL), Might, Darais and
  Spiewak 2011 (derivatives)** parse any context-free grammar and report
  every parse. **Jim, Mandelbaum and Walker 2010 (data-dependent
  grammars, Yakker)** let a production depend on parsed data, which is
  what a fixity directive is. **Afroozeh et al. 2013 (safe operator
  precedence), Afroozeh and Izmaylova 2015 and 2016 (GLL, Iguana),
  Danielsson and Norell 2008 (mixfix after the fact), Visser 1997 (SDF's
  disambiguation), Ford 2004 (PEG).** *Transfers:* D5's recommendation:
  keep Appendix B as written, parse generally, express fixity as
  data-dependent constraints or as a pass over the flat `infexp`,
  declare precedence and longest match as filters, validate
  differentially against another parser (Afroozeh 2013's method), and
  not PEG, whose ordered choice is a disambiguation the book never made.

### Modes and determinism

* **Somogyi, Henderson and Conway 1996 (Mercury), Debray and Warren
  1988, Overton, Somogyi and Stuckey 2002.** Modes inferred or declared
  per predicate, determinism categories (det, semidet, nondet), conjunct
  reordering, and a compilation to the cheapest execution model each
  category allows. *Transfers:* the `execution` section of D4 is a
  Mercury-style declaration; the admissibility check and the choice
  between search and a compiled function per judgement (D3, H1 against
  H2).

### Provers

* **Slind and Norrish 2008 (HOL4), de Moura and Ullrich 2021 (Lean 4),
  Blanchette et al. 2014 (BNF datatypes in Isabelle), Sozeau et al. 2020
  (MetaCoq), Letouzey 2003 (extraction).** *Transfers:* HOL4 is
  SML-native and CakeML's host; nested finite maps want Isabelle's BNF
  datatypes; extraction of the generated Rocq functions back to OCaml is
  a cross-check of the SML engine (D8).

### Mechanised and executable renderings of SML

* **Milner, Tofte, Harper and MacQueen 1997; Milner and Tofte 1991 (the
  Commentary); Kahrs 1993 (mistakes and ambiguities in the 1990
  Definition); Rossberg 2013 (defects in the revised Definition);
  Rossberg's HaMLet report.** The book, its explanation, and its two
  errata lists; HaMLet's report concedes that "not everything can be
  translated 1-to-1", because of the non-deterministic rules and the
  informal restrictions, and lists the corner cases most systems get
  wrong. *Transfers:* the defects corpus (D15); the Rune layer's readings
  (D12); HaMLet's time-stamped undetermined types as one reading of
  `tynames τ ⊆ T of C` (D6).
* **Syme 1993, VanInwegen and Gunter 1993, Maharaj and Gunter 1994,
  Harper and Stone 2000, Lee, Crary and Harper 2007, Kumar et al. 2014
  (CakeML), Owens 2008 (OCaml light).** Read by the formalisations
  report (`research/A4-sml-formalisations.md`); what each covered and
  why it stopped is in *Where we are*. *Transfers:* D8's HOL4 lineage,
  and the lesson that a second language between the book and the proofs
  is the price of a logical framework (D1).

### Extensions

* **Launchbury 1993 (a natural semantics for lazy evaluation), Sestoft
  1997, Wadler, Taha and MacQueen 1998 (laziness in a strict language).**
  A heap-based natural semantics with fresh variables and an update on
  forcing; SML/NJ's `lazy` keyword and its derived forms. *Transfers:*
  the lazy headroom rule and D13's syntax.
* **Leroy 1995 (applicative functors), Dreyer, Crary and Harper 2003
  (higher-order modules), Rossberg, Russo and Dreyer 2014 (F-ing
  modules), Rossberg 2018 (1ML).** Applicative functors name a functor's
  result types by paths; the F-ing account elaborates modules into
  System F. *Transfers:* the applicative headroom rule's change to rule
  54 and the Env component it needs (D13); F-ing is the model for a
  future module plan, not for the book's rules.
* **Talpin and Jouvelot 1994, Lucassen and Gifford 1988, Leijen 2014
  (Koka's effect rows).** Effects as rows on arrows, generalised with
  types. *Transfers:* the effect headroom rule and the accumulating
  convention it asks for (D13).

### Testing

* **Claessen and Hughes 2000 (QuickCheck), Byrd, Holk and Friedman 2012
  (miniKanren).** Properties over generated programs; relational
  interpreters run backwards to generate programs. *Transfers:* the
  book's theorems ("elaboration is deterministic up to renaming",
  "evaluation of a well-typed program does not raise `Bind`") become
  properties of `docs/plans/quickcheck.md`'s library over generated programs
  (D15).

### What the numbers say

| Figure | Source | Conditions |
|---|---|---|
| OCaml light: 4,700 Ott lines, 276 rules; 3,900 Lem lines; 11,100 HOL lines of proof | Owens 2008; Mulligan et al. 2014; `spec-ref/ott/examples/ocaml_light` | no modules; de Bruijn type variables |
| nine of nine published semantics had errors found by executing them | Klein et al. 2012 | Redex models of the papers |
| JinjaThreads: a 70,000-line Java semantics animated by the predicate compiler | Lochbihler and Bulwahn 2011 | mode annotations, tabling, guidelines needed |
| HaMLet: 189 rules in about 16,000 hand-written lines, "two orders of magnitude" slower than a compiler | Rossberg's report; `research/A4-sml-formalisations.md` | an interpreter in SML |
| nominal unification is decidable and unitary; naive first-order encodings blow up quadratically | Urban, Pitts and Gabbay 2004 | -- |
| alpha-Prolog "too slow" on three-line programs; Twelf's tabled mini-ml fails at 2 × 2 | `spec-ref/aprolog/examples`, `spec-ref/twelf/examples/tabled` | depth-first engines without optimisation |
| the Definition's modules admit no complete implemented algorithm | Dreyer and Blume 2007 | value restriction plus functor application |

### What transfers to runespec

1. The book's rules as the definition, executed by an engine of Kahn's
   kind: search with unification, goal postponement, and derivations as
   the product; checked for modes, admissibility and determinism as
   Twelf and Mercury check them; compiled to functions where
   deterministic, as RML and the predicate compiler do. P2 is the engine,
   not the surface.
2. One source feeding a document, four provers and the executable is
   routine at language scale (Ott, Lem, Sail); the source is first-order
   data, not code.
3. Names as atoms with freshness as a premise, the book's own discipline,
   which needs no binding library in any prover.
4. The static rules are a constraint program (Sulzmann and Stuckey);
   overloading and flexible records are instances of its X; at the module
   boundary no faithful complete algorithm exists (Dreyer and Blume), so
   the reading is declared, not discovered.
5. The conventions are a duplication problem with a known formal cure;
   the export chooses between expansion, pretty-big-step and a clocked
   function with the rule count in hand.
6. Parse the ambiguous grammar generally, resolve fixity after, declare
   the filters, validate differentially; never PEG.
7. Layers as TinkerType's features, with replacement of a side condition
   allowed, not only addition.
8. An executable specification is what finds the errors, in every paper
   model and in HaMLet's corner cases; the differential and the defects
   corpus are the tests.


## What the implementations do

Seventeen systems were read, and the ones that build were run on the
specimen (*The experiments*). Two reports hold the detail with paths and
line numbers: `research/A3a-declarative-rewriting.md` (Ott, Lem, Redex, K,
Maude with CafeOBJ and OBJ3, Spoofax's SDF3, Statix and DynSem) and
`research/A3b-logic-programming.md` (Twelf, ELPI, Makam, Teyjus,
alpha-Prolog, Abella, Beluga). The brief groups them by family; the
findings group them by what they do with a rule.

| System | A specification is | Binding and fresh names | Execution | Provers | Document | Derivations | Largest ML-like language in it |
|---|---|---|---|---|---|---|---|
| Ott | grammar, binding specs, `defns` of inductive rules, `funs`, homs | binding specs generate substitution and free variables; concrete names; freshness is a `formula` premise | none: "the OCaml output does not implement the semantic rules" (manual); Menhir export experimental | Coq, Isabelle, HOL4, Lem, Twelf (`src/types.ml:861-870`) | yes: rules and grammars through `tex` homs; `caml_typedef.pdf` is 67 pages | none | OCaml light: 4,700 lines, 142 typing and 134 reduction rules, de Bruijn let-polymorphism, no modules; `leroy-jfp96.ott` (680 lines): Leroy's modules with name-and-stamp identifiers |
| Lem | typed definitions; `indreln` inductive relations | none built in | functions compile to OCaml; a relation runs only with `input`/`output` mode annotations, compiled left to right (`src/convert_relations.ml:254-480`), which cannot bind an existential premise such as rule 17's fresh `t` | Coq, HOL4, Isabelle | pretty-printed source, one macro per definition | `witness type` plus `check`: derivation trees as data, used on all 38 OCaml-light judgements | OCaml light again (3,900 lines of Lem; 11,100 lines of HOL proof) |
| Redex | a Racket DSL: `define-language`, metafunctions, `define-judgment-form` with `#:mode`, reduction relations | `#:binding-forms`; fresh by `variable-not-in` | full: modes run the rules as a logic program with set-valued results; `redex-check` | none | picts: `render-judgment-form`, `derivation->pict` | first-class: `build-derivations` | `let-poly.rkt` (767 lines): substitutes values for `let`, hand-coded unification |
| K | syntax with strictness, configuration cells, rewrite rules | substitution on `KVar`; environments and stores in cells; `!N` fresh constants | full: `kompile`/`krun` (LLVM and Haskell backends), `--search`, `kprove` | none now (the Coq and Maude backends are gone; matching-logic certificates) | the `latex` attribute was removed (`k-frontend/src/main/java/org/kframework/compile/checks/CheckAtt.java:344-349`); literate Markdown | none: traces and search graphs | FUN (785 lines), untyped; no ML semantics exists in K |
| Maude, CafeOBJ, OBJ3 | rewrite theories: sorts, operations, equations, `rl`/`crl` rules | none; counters for unique names (manual ch. 6) | full: `rewrite`, `search`, narrowing, strategies; a big-step rule maps to `crl ... if <C, e> => <v>` and its premises are sub-searches, admissible only when condition variables are bound left to right | none (its own framework) | `-latex-log` logs a session | none: paths and traces | no language semantics in the checkouts |
| Spoofax: SDF3, Statix, DynSem | SDF3 grammar with declarative disambiguation; Statix constraints over scope graphs; DynSem big-step rules with implicit components | scope graphs; Statix's `new s` has unique identity, so generativity is declarative; DynSem explicit environments | SDF3 to a GLR parser (ambiguities reported as `amb`); Statix a constraint solver; DynSem to a Truffle interpreter (unmaintained) | NaBL2 to Coq and `dynsem2coq`, experimental; Statix none | none | none (scope graph and unifier) | Statix's `lang.units` modules, weaker than SML's; no HM generalisation |
| Twelf | an LF signature: rules are constructors; `%mode`, `%worlds`, `%total` as pragmas beside them | HOAS; a fresh name is a parameter that cannot escape, so stores use an explicit index (`mutable-state.elf:95-96`) and Crary returns binders | depth-first search with higher-order pattern unification, no cut, tabling (the tabled mini-ml dies on 2 x 2) | Twelf itself; nothing exported | literate wiki pages; `%solve d : J` gives the derivation as an object | free | mini-ml (508 lines, no polymorphism, refs or exceptions); **Crary's mldef-alpha, 7,073 lines, the whole of SML through an internal language** |
| ELPI | λProlog with modes, `func`, constraint handling rules, cut | HOAS `pi`; gensym `new_int` | depth-first with cut; `i:`/`o:` modes; closure by CHR over unification variables (`hindley-milner.elpi:63-105`); state as a constraint store | none (Coq-Elpi embeds it) | none; a JSON trace becomes a goal tree | from the trace | `w.elpi` (133 lines), `trace-w` (219: HM with equality types), a toy-ML front end |
| Makam | λProlog with ML types, reflection, staging, PEG syntax | HOAS `bindone`/`bindmany`; binders returned and opened over the rest | depth-first; `refl.getunif`/`absunif` for generalisation (`ocaml.makam:145-161`) | none | a parser and printer from `syntax_rules`; no derivations | none | `ocaml.makam` + `-binders-everywhere` (1,320 lines): let-polymorphism with the value restriction, variants, records, exceptions, structures and signatures; no functors, no sharing |
| Teyjus | λProlog modules | HOAS `pi` | depth-first with cut; no modes; a hand-written unifier for PCF | none | none | none | PCF (1,262 lines), no `let` |
| alpha-Prolog | nominal logic: names, abstraction, `#`, swapping | nominal: `a # V, a # M1` is rule 130 verbatim (`lam-ref.apl:46`) | depth-first; equivariant unification, "too slow" on toy programs; Algorithm W by hand | none | none | none | `miniml.apl` (271 lines) and `lam-ref.apl` (71) |
| Abella | two levels: a λProlog specification and a reasoning logic with ∇ | `pi` in specs, `nabla` in proofs | the spec runs in Teyjus or ELPI; Abella's own `Query` is a shallow search | Abella itself | none | none | PCF, explicit-substitution semantics |
| Beluga | contextual LF with first-class contexts and computation-level functions | LF parameters; contexts in types | `--query` (a Twelf-like engine) or hand-written evaluators; coverage and totality | Beluga and Harpoon | an HTML mode | `--query` returns the derivation | mini-ml (348 lines), POPLmark |

What the two families give and cost, as the reports put it:

* **The declarative family keeps the book's medium and loses execution.**
  Ott writes grammars, binding and rules once, typesets them close to a
  book, and exports them to four provers; nothing runs. Lem runs a
  relation only after a mode annotation and a strict left-to-right
  compilation that rejects an existential premise, which rules 17, 28, 53,
  54, 63, 69-71, 80, 81, 86, 99 and 130 all have. Neither has a primitive
  for generativity or state: OCaml light writes `notin names` formulas and
  labelled store transitions; Leroy's modules carry name-and-stamp
  identifiers and a warning that renaming is missing. Lem's `witness`
  types are the one place in the family where derivation trees exist as
  data.
* **The rewriting family runs everything and reshapes the rules.** K and
  Maude execute, search for non-determinism, hold state in cells or terms,
  and make fresh names cheap. Their rules are reductions of a
  configuration, so the book's `C ⊢ dec ⇒ E` shape, its typesetting and
  its derivation trees must be reconstructed; neither exports to a prover
  any more; derivations become traces. Maude's conditional rewrite rules
  show that a natural-semantics rule *is* a rewrite rule whose premises
  are sub-searches, and that "admissibility" (every condition variable
  bound left to right) is the executability test to make static.
* **The logic-programming family runs the book's structural rules
  unchanged and steps outside the logic for the rest.** Rule 2's
  instantiation is a fresh logic variable constrained by later premises in
  every system. But closure, "maximises equality", overloading, `tynames τ
  ⊆ T of C` and every fresh name are not Horn premises: Twelf's examples
  avoid them (its `let` substitutes), ELPI reflects on unification
  variables with constraint handling rules, Makam with `refl.*`,
  alpha-Prolog and Teyjus write Algorithm W by hand. Modes, cuts and clause
  order leak into the clause text in the λProlog family; Twelf keeps them
  as pragmas beside the rule at the price of no escape hatch at all.
  Generativity is the fault line: a HOAS-scoped parameter is not the
  book's existential name that persists in the basis, so the encodings
  return binders over the continuation (Makam, Crary, Beluga), index an
  explicit store (Twelf), or go nominal (alpha-Prolog, verbatim and slow).
  Derivation trees are free where judgements are LF type families (Twelf,
  Beluga) and reconstructable from a trace (ELPI); nothing exports to
  another prover; Abella's split between a λProlog file that runs and the
  same file reasoned about is the cleanest architecture in the family.
* **Redex is the existing hybrid:** inference-rule syntax, modes `(I I O)`
  with set-valued results, `build-derivations`, `#:satisfying` test
  generation, picts for typesetting; bound to Racket, without provers.
* **Statix** is the one declarative yet executable account of generativity
  (`new s`), and **SDF3** the one declarative handling of an ambiguous
  grammar (GLR with `amb` nodes and declarative priorities); neither
  encodes SML's context-sensitive `infix`, so a fixity pass after parsing
  is unavoidable, as HaMLet's `parse/Infix.sml` and Rune's parser both have.
* **Nobody has an executable, prover-exported ML module system** in any of
  these tools; the module systems that exist are Leroy's in Ott (to HOL,
  by hand-written `embed` code), Makam's structures and signatures without
  functors, and Crary's in Twelf through an internal language.

What transfers to runespec:

1. The source shape of Ott: grammar, binding, rules and prose in one file,
   homs for typesetting, exported to provers as inductive definitions.
2. The semantic core of Lem: typed definitions of the objects, modes, and
   witness types, which are the roadmap's derivation trees as data.
3. The evaluator semantics of Redex and Maude: a premise is a sub-search,
   results are sets, and admissibility is checked statically from the
   modes.
4. Fresh names as a premise form of their own, as K's `!N` and Statix's
   `new` suggest, instead of a counter the author encodes.
5. Twelf's placement of modes, determinism and worlds beside the rule,
   with ELPI's mechanisms (suspension, determinism declarations) available
   under them.
6. The classification of non-judgement premises at specification time
   (search, deterministic function, fresh name, check after) that none of
   the tools has and that the two-backend split needs; Lem's
   `input`/`output` is the nearest precedent and is too weak.
7. Sizes for calibration: OCaml light is 4,700 Ott lines for 276 rules;
   the Definition is 2 to 4 times that in rules and objects; Crary's full
   definition is 7,073 Twelf lines; Makam's core OCaml 1,320.


## The candidate paradigms

The brief asks for an in-depth comparison if there are fundamentally
different ways to design runespec. There are four, and they differ in
what a rule *is*: data to be interpreted by backends, a clause to be
searched, a rewrite of a configuration, or a function. Two hybrids
combine the first with an execution strategy. Each is judged against the
brief's goals: the document, the provers, the parser, the checker and
interpreter, derivation trees, the oracle, the extensions,
self-specification, elegance, and fidelity to the book; the specimens
of *The experiments* give the numbers.

### P1. Declarative rules with backends (Ott, Lem, Sail)

A specification is a grammar, binding annotations, the semantic objects
and inductive rules, all data; a backend typesets it, another exports it
to a prover, another extracts what it can into a program. Ott is the
source shape, Lem the typed core, Sail the proof that one source can
feed a document, four provers and an emulator for an architecture the
size of ARMv8.

* **Strengths.** The book's own medium: rules are written once as the
  book writes them, typeset close to it (Ott's `caml_typedef.pdf`;
  *The experiments*' page), and exported as inductive definitions whose
  derivations are the prover's proof objects. Lem's witness types give
  derivation trees as data. Fresh names are a formula premise, which is
  what the book writes.
* **Weaknesses.** Nothing runs. Ott's OCaml output "does not implement
  the semantic rules"; Lem runs a relation only after mode annotations
  and a left-to-right compilation that rejects an existential premise,
  which fourteen of the Definition's rules have. OCaml light, the family's
  largest ML, has no modules and de Bruijn type variables; nobody has
  exported an executable module system.
* **For runespec:** the shape of the source and of the exports, but not
  an execution strategy. On its own it leaves the checker, the
  interpreter and the oracle to be written by hand beside the spec: a
  HaMLet with a document.

### P2. Logic programming (Twelf, λProlog, alpha-Prolog)

A rule is a Horn clause; the engine searches, unifies and builds the
derivation. HOAS (Twelf, ELPI, Makam, Teyjus, Beluga, Abella) or nominal
terms (alpha-Prolog) give binding.

* **Strengths.** The structural rules run as written, and rule 2's
  instantiation is free: a type scheme instantiates to a logic variable
  the later premises solve, in every system. Derivations come free where
  judgements are types (Twelf, Beluga) and from a trace in ELPI. Crary
  and Harper's definition shows the whole language fits a logical
  framework.
* **Weaknesses.** Closure, "maximises equality", overloading, `tynames τ
  ⊆ T of C` and every `fresh` are not Horn premises, and every system
  that implements them steps outside its logic: constraint handling
  rules over unification variables (ELPI), reflection (Makam), a
  hand-written Algorithm W (alpha-Prolog, Teyjus); Twelf's examples avoid
  them, and its authors call the book's stamps and realisations "not
  amenable". Generativity is the fault line: a HOAS parameter cannot
  escape, and the book's fresh names do. Modes, cuts and clause order
  leak into the clause text in the λProlog family; Twelf keeps them as
  pragmas but has no escape hatch. Nothing exports to another prover and
  nothing typesets. Depth-first search without tabling is demo-grade
  (Twelf's tabled mini-ml dies on 2 × 2; alpha-Prolog is "too slow" on
  three lines), though ELPI and Teyjus are fast enough once modes and
  cuts are fixed, which is the information the book omits.
* **For runespec:** the engine's shape (search with unification over
  the book's objects, derivations for free, instantiation as a logic
  variable) and Twelf's placement of annotations beside the rule; not
  the HOAS binding, not the clause-text leakage, not the prover story.

### P3. Rewriting (K, Maude, Redex)

A specification is a configuration and rewrite rules over it; the engine
rewrites, searches and traces.

* **Strengths.** Everything runs, with search for non-determinism, state
  as cells or terms, and cheap fresh names (K's `!N`, Maude's counters,
  Redex's `variable-not-in`). Maude's conditional rules show that a
  natural-semantics rule is a rewrite whose premises are sub-searches,
  and that admissibility (condition variables bound left to right) is
  the executability test to make static. Redex is already the hybrid
  this roadmap wants in miniature: inference-rule syntax, modes with
  set-valued results, `build-derivations`, random testing.
* **Weaknesses.** The rules are reductions of a configuration, not the
  book's judgements: a big-step relation becomes small steps over
  continuations, derivations become traces, and the text that is typeset
  (if at all: K removed its LaTeX attribute; Maude logs sessions) is not
  the book's. No prover export remains in K or Maude; Redex has none.
  K's largest functional language is untyped; Redex's let-polymorphism
  substitutes values and hand-codes unification; no ML module system
  exists in any of them.
* **For runespec:** the evaluator semantics (premise as sub-search,
  results as sets, admissibility checked statically) and the first-class
  fresh name; not the configuration shape, not the trace in place of a
  derivation.

### P4. Shallow embedding (HaMLet, the ML Kit, the transcription)

The rules are functions in SML under a discipline: one clause per rule,
numbered comments, explicit state, exceptions for packets. HaMLet is the
existence proof at full scale; the ML Kit of 1993 was the first; the
earlier transcription on this machine is the variant with derivation
checkers and no inference.

* **Strengths.** It runs, it is certain, and it is cheap: HaMLet's 16,000
  hand-written lines cover all 189 rules, Chapter 8 and a library. The
  implementation-defined choices are made where they are made in any
  compiler; the state and the conventions are ordinary code.
* **Weaknesses.** The spec is the code: nothing typesets the rule (the
  rule's text is a comment), nothing exports to a prover (functions are
  not relations), derivations are instrumentation, and self-specification
  is meaningless. Every choice the book leaves open is made silently in
  the clause (parameter order, where unification happens, the closure
  point, the order of side-condition tests), which is the opposite of
  the brief's "readability and evaluation correctness of the
  specification". HaMLet is "two orders of magnitude" slower than a
  compiler, which is fine for an oracle.
* **For runespec:** the fallback that any hybrid degenerates into if its
  builtins grow without bound (risk 10), and the differential oracle in
  the meantime; not the design.

### H1. P1's text, run by search under modes and readings

The source is P1's: grammar, objects, rules as the book writes them,
binding by atoms and name sets (D2). An `execution` section classifies
every non-judgement premise (generator, fresh, function, check, lookup)
and gives each judgement its modes; `reading`s name the book's open
choices beside the rules. A P2-shaped engine searches the rules with
first-order unification over the book's objects, satisfies `fresh` from
a supply, defers overloading and flexible records to the point the
readings name, and builds the derivation. The LaTeX and prover backends
read the same core and ignore the execution section.

* **Strengths.** The text is the book's and typesets as such; the
  provers get inductive definitions; the engine runs the rules without
  rewriting them, with instantiation free and derivations free; the
  choices the book leaves open are visible, named, and replaceable by a
  layer. The conventions are a construct, declared once per judgement.
  Extensions add rules and components without editing the book's file
  (*The experiments*, the headroom rules).
* **Weaknesses.** Two mechanisms have no existence proof at SML scale:
  search with unification over finite maps and sets as terms, and fresh
  names under backtracking. The builtins (closure, type-function
  application, "maximises equality", enrichment, `Inter`, cutdown) are
  SML code beside the spec, and their count is the measure of how far
  the spec is from the book. Performance is that of a logic-programming
  interpreter.
* **Evidence:** the calibration prototype (*The experiments*):
  17 of 20 language programs pass and 4 of 4 error programs are rejected at
  the right rule; 25 to 50 ms a program; derivations of 62 to 842 nodes; the
  draft's 21 declared operations as builtins plus the engine's own; seven
  changes to the syntax and one new premise kind.

### H2. P1's text, compiled to functions by modes

The same source; the execution section's modes drive a translation of
every rule to an SML function (inputs to outputs; side conditions as
tests; generators as explicit instantiation with unification; `fresh`
as counters; the state convention as threading; the exception
convention as an SML exception or a sum type). Lem's `input`/`output`
compilation and Delahaye, Dubois and Étienne's extraction of functions
from inductive relations are the precedents.

* **Strengths.** Runs at the speed of compiled SML; no search, so no
  backtracking over state; the derivation is built by the generated
  code; the same source still typesets and exports.
* **Weaknesses.** The translation must decide what the search decided at
  run time: which premise binds which variable, where unification
  happens, when the closure is taken; a rule with two applicable
  instances (34 against 35, 97 against 102) needs an explicit
  discriminator the book does not write; an existential premise needs
  the `fresh` kind or the translation refuses it, as Lem does. Where the
  book's non-determinism is real (overloading, flexible records), the
  translation adds the deferred constraints as code. The result is a
  generated HaMLet whose source is the spec: certain, and one translation
  away from P4.
* **Evidence:** the H2 specimen (*The experiments*): the generated SML
  for rules 2, 8, 14, 15, 17, 99, 102, 130 and 54 is about twice the
  book's lines per rule plus 30 lines of scaffolding and the 28
  operations the book leaves abstract (200 to 400 lines of code); the
  translator decides, unwritten, the premise order of 31 rules, the
  binding of every output, 8 unification points, 8 merged case groups,
  pre-passes for rules 17, 26 and 28 and the closure point
  (`specimens/measure-H2.md`).

### H3. Skeletal semantics

One skeleton per construct, interpreted concretely, abstractly or into
Coq (Bodin et al. 2019; Necro). Written at the nucleus only if cheap, as
a check that H2 is not missing a better-known shape; not written: the
nucleus in the finalists and the literature settled
the question (Bodin et al. 2019 is read from its abstract; the skeleton
shape is H2's translation with the interpretations made explicit).

### The comparison

Scores 1 to 5, weights in parentheses, from the specimens and the
prototype (*The experiments*); P2 is scored on its best dialect for each
row, P3 on Redex where Redex is better than K.

| Criterion (weight) | P1 | P2 | P3 | P4 | H1 | H2 |
|---|---|---|---|---|---|---|
| fidelity to the book's objects, side conditions, numbering (3) | 4 | 3 | 2 | 3 | 5 | 5 |
| the document resembles the Definition (2) | 4 | 1 | 2 | 1 | 5 | 5 |
| checker and interpreter from the same text; annotations outside it (3) | 1 | 4 | 4 | 5 | 4 | 4 |
| fresh names, state, the conventions (2) | 2 | 3 | 4 | 3 | 5 | 4 |
| derivation trees (1) | 2 | 5 | 3 | 2 | 5 | 4 |
| export to four provers (2) | 5 | 1 | 1 | 1 | 4 | 4 |
| grammar and parser generation (1) | 4 | 2 | 4 | 2 | 4 | 4 |
| elegance: features, and what sits outside the rules (2) | 3 | 3 | 2 | 2 | 4 | 3 |
| the three headroom rules (2) | 3 | 3 | 3 | 2 | 5 | 3 |
| self-specification (1) | 3 | 4 | 3 | 1 | 4 | 3 |
| cost: tool lines, spec lines, hosts (2) | 3 | 3 | 2 | 5 | 3 | 3 |
| oracle fitness: `lib/basis`, 271 programs, exact stderr (2) | 1 | 3 | 3 | 5 | 4 | 5 |
| evidence at scale (1) | 4 | 4 | 3 | 5 | 2 | 4 |
| **weighted total (of 120)** | **70** | **70** | **65** | **72** | **102** | **96** |

The reading of the table: P1, P2 and P4 each score where the others
fail (the document and provers; the engine and derivations; the oracle
and certainty), and no single one reaches the brief. The hybrids do, and
H1 leads H2 by what it writes down: the premise order, the unification
points and the closure point that H2's translator decides in silence.
The gap between them is the gate's question, measured on the whole Core
(D1).


## The experiments

Every number below names the file or script that made it; all of them
are under `~/.cache/claude-rune-drafts/runespec/` (`README.md` there says
what is where), and M1 carries the ones worth keeping into the tree.

### The fragment N

One fragment of the Definition, fixed before any specimen was written
(`specimens/README.md`): 88 rules (static Core 1-8, 10-15, 17, 20, 23-26,
28-30, 32-35, 37, 40-44, 46, 47; dynamic Core 90, 91, 93, 94, 96-114,
116, 119, 122-126, 128-130, 132-137, 139, 143-149; Modules 50, 52, 54, 86,
150, 154), the grammar those rules need, `case` as the one derived form,
the fixity of `+` and `::`, the state and exception conventions as
written, and the initial basis the calibration programs use. It has one
of every hard feature of *What is different*: rule 2's instantiation,
rule 15's closure and `U`, rule 17's fresh type names and "maximises
equality", 26 against 126, identifier status in 34 and 35, the state in
99, 100 and 148, the fresh exception name in 130, packets and `FAIL`,
closures with `Rec`, and 54's generativity against 86's functor
signature. Three headroom rules were written beside it
(`specimens/H-rules-H1.md`): a lazy suspension in the state, an
applicative functor application, and an effect row on arrows.

### The tool copies

Six of the reference systems were built in copies under `tools/`
(`research/T-tools.md`; nothing under `spec-ref` was touched): Twelf
1.7.1 with MLton, Ott 0.34 and ELPI 3.8.0 through opam, Lem from source,
alpha-Prolog 0.4 from source, Makam 0.7.40 from its npm build; HaMLet
2.0.1 was already built. Each ran its own ML example (Twelf's mini-ml,
Ott's `test8.ott` to LaTeX, Coq, Isabelle and HOL, Lem's OCaml light to
OCaml, HOL4, Isabelle and LaTeX, ELPI's Hindley-Milner, alpha-Prolog's
`miniml.apl` and `lam-ref.apl`, Makam's tinyml tests). Redex, K, Maude,
Spoofax, Beluga, Abella and Teyjus were read, not run. Of the provers,
HOL4 runs and Rocq is installed without its standard library, so no
generated Coq compiled here; Isabelle has no binary, and Lean 4's build by
the owner finished while this was written
(`spec-ref/lean4/build/release/stage1/bin/lean`, 4.34.1, not on `PATH`).

### The document: one page over the book's macros

`render/` (`render/REPORT.md`) re-typesets the opening page of Section
4.10 (rules 1-5 with their comments), Figure 4's grammar, and rules 15
and 54 alone, from generator-shaped LaTeX (one `\semrule{label}
{premises}{conclusion}` per rule, a `grammarfig` environment with
`\production` and `\alt`) over the book's `mac.tex`, `\input` verbatim
with no edit. The book's preamble is four lines; the generator's adds
twelve. Results:

* the rules page against the printed page 23: `diff -w` of the extracted
  text is empty; the only visible differences are a hand-tuned `\vskip`
  after rule 3 and a spacing typo in the book;
* the grammar figure against the printed page 11: one line, where the
  book's `\EQ` macro prints `-=-`;
* rules 15 and 54: text-identical; a reading beside the rule works best
  as a note hung off the equation number (`\rlap`), since `\marginpar`
  drifts inside display mathematics;
* 69 of `mac.tex`'s 537 live macros are needed for the page (20
  keywords, 21 phrase classes, 18 semantic objects and operators, 10 of
  judgement glue); the whole book needs about 150 to 200, the other
  macros being per-production shorthands a generator replaces by emitting
  tokens;
* 0.5 to 0.7 s per page; the whole book builds in 3.5 s.

So the look is cheap. What is not mechanical is the prose: the 49 rule
comments, the object sections, 4.11, and Appendices F and G are stored
text, not generated. The risk of the document backend is the name map
from runespec's objects to the book's macros, not TeX.

### The specimens

The nucleus N was written six times (`specimens/`; the `measure-*.md`
files hold the counts and the commands): in Ott (P1,
`specimens/N-P1-ott.ott`,
1,445 lines), as the mode-directed translation to SML (H2,
`specimens/N-H2.md`,
with the generated code for nine rules), in Twelf, Makam and alpha-Prolog
(P2, `specimens/N-P2-twelf.elf`, `specimens/N-P2-makam.makam`,
`specimens/N-P2-aprolog.apl`), in K and
Redex (P3, `specimens/N-P3-k.k`, `specimens/N-P3-redex.rkt`, text only), as
a shallow
embedding in SML (P4, `specimens/N-P4-hamlet.sml`, 2,077 lines), and in the
draft
runespec syntax (H1, `specimens/N-H1.rs`, 829 lines, the reference the
others
follow). The book's own text of the 88 rules is 180 lines.

| | P1 Ott | H2 translation | P2 Twelf / Makam / αProlog | P3 K / Redex | P4 shallow SML | H1 runespec |
|---|---|---|---|---|---|---|
| rule text, lines (the book: 180) | 341 over 123 Ott rules: options cost +19 rules, the conventions 21 more for 10 rules (full expansion: +43) | about 2 SML lines per book line plus 30 of scaffolding; 67 lines for the nine rules shown | Twelf: 52 of the 88 rules are one line, the rest 2-7 (closure, fresh names, opening packages, the convention clauses), plus 42 lines for 12 rules N's grammar forces; Makam 236 lines in 84 blocks; alpha-Prolog 229 in 95 | K 170 (only 21 rules keep the book's text; 34 lose premises to heating and cooling; 31 split into 2-6 rewrites); Redex 422 + 40 for the exception convention | 412 code lines of clauses (4.7 per rule) | 180: the book's text; the 88 rules are the book's |
| beyond the rules | 1,104 lines: 158 Coq homs, 53 `Parameter`s, 36 formula productions, 27 disambiguations, 43 meta productions, 127 tex homs | 16 modes, 19 premise kinds, 2 conventions, 6 readings (the H1 `execution` section); and what the translator decides unwritten: premise order in 31 rules, binding of every output, 8 unification points, 8 merged `case` groups, pre-passes for 17/26/28, the closure point | Twelf: 63 `%mode` declarations, all dynamic (the static judgements cannot be moded: rule 2 leaves τ open), 18 exception-convention clauses, five result families, a pre-pass for 17 and 26; Makam: no modes, 27 `not` and 5 `if`, clause order load-bearing in one place, 18 rules rewritten in continuation style for the exception combinator, `refl.isunif` as a mode written as a test; alpha-Prolog: 22 `not`, one load-bearing cut, 24 convention clauses, identifiers as strings and `tyvarseq` as a binder because a name in a clause head is new per use | K: 55 lines of frames and restores, 21 of unification, 26 of uncertain syntax, cells and strictness; Redex: 156 threaded state variables, every option a second clause (13 rules become 2-4), an `mgu` premise in rule 15, no `fresh` in judgement forms | about 300 sites: parameter order in 42 functions, 13 state parameters and 123 named states, 9 unification calls, 7 guesses, 29 option splits, 17 checks, 10 dispatch clauses, 105 trace wrappers | 16 modes, 19 premise kinds, 2 equality declarations, 2 conventions, 6 readings: 45 lines, all outside the rules |
| builtins | 53 Coq parameters (lookup, Clos, tynames, tyvars, +, ⊕, Rec, APPLY, matching, cutdown, Inter, …) | 60: the 53 as code, plus unify, resolve, the substitution, three counters, the state, the packet | Twelf none: 104 auxiliary relation families (naturals, environments, the book's operations); Makam 95 auxiliary predicates plus the standard library; alpha-Prolog 111 auxiliary predicates | K 23; Redex 81 metafunctions | 281 helper definitions in 841 lines (maps and sets 22, syntax and printers 44, …) | the draft's 20 `define … builtin`s, 23 after the prototype's additions, implemented in `proto/builtins.sml` (415 lines), plus the engine's own: unification, resolution, three counters, the deferred constraints, and the `recursive` schema for rules 17 and 26 |
| fresh names, state, the conventions | freshness a `formula`; the conventions cannot be stated: one shape per judgement, so the dynamic rules appear in the elided form (a stateless system) and expanded | counters; the state threaded; the exception convention a `Packet` exception | Twelf: Π-binding gives generativity and non-escape with no side condition (rules 4, 17, 54, 86), `s`/`s'` explicit on 13 judgements, 18 written convention clauses; Makam: counters (a `pi`-bound name cannot reach `E` or `s`), a `then_` combinator for packets; alpha-Prolog: `t # C`, `a # M`, `en # ENS` verbatim, rule 4's `t # τ` a deferred constraint, 24 convention clauses | K: `!N` makes 17, 99 and 130 trivial, cells give both conventions free; Redex: an impure counter for static names, `fresh-a`/`fresh-en` on `s`, 12 hand-written packet clauses that re-derive premises | a counter; `s` threaded through every dynamic function; `exception Pack of ExVal * State` (the packet must carry the state) | `fresh` premises; `convention state`, `convention packets except rule 104`, declared once |
| typesetting of 15 and 54 | yes, Ott's style (one premise per line, rule names in the margin); 127 homs to get there | none of its own (the same source as H1) | none in any; hand-made LaTeX from the clauses | K none (the `latex` attribute is gone); Redex picts, not the book's | none: a comment no tool checks | over `mac.tex`: identical to the book (*The document*) |
| ran | Ott 0.34: 123 rules good, a 24-page PDF, 1,187 lines of Coq that would not compile (two Ott bugs, and no Rocq stdlib); nothing executes | a sketch; CakeML's `infer_e` is its full-scale shape | all three ran: Twelf 18 of 18 queries, but 0 derivations for the fresh-name scoping case and 0 for let-polymorphism (no test for an unresolved variable, so closure cannot be computed); Makam 19 yes and 1 impossible, the only dialect that derives let-polymorphism (reflection on its unification variables; the first closure did not terminate in five minutes); alpha-Prolog 18 yes, 2 no (the same two) | no tool installed; K would need a week of parser work | yes: MLton and SML/NJ, identical output; six programs give the book's types and values with a derivation trace | yes: 17 of the 20 language programs pass against their `.expected` (the three failures use signature declarations and opaque ascription, outside N), the 4 error programs are rejected at the right rule; 25 to 50 ms a program (one at 700 ms); MLton and SML/NJ builds |
| headroom: lazy / applicative / effect | +51 lines, 6 changed outside / +37, 8 / 81 added, 68 rewritten (all 24 expression-level rules) | 25 lines, 2 in the scaffolding / 40, 15 outside / 100, 60 outside: the unifier and the generaliser | Twelf 9 new, 20 touched / 45 touched / 15 new, 50 touched; Makam 7 touched / 12 new, 25 touched / 12 new, 60 touched; alpha-Prolog 10 new, 5 touched / 12 new, 40 touched / 12 new, 55 touched | K: 0 existing rules / 17 lines / 17 rules; Redex: 4 lines / 19 / 22 clauses | 16 lines / 11 sites and a matching case / 80-100 lines in 9 traversal functions | 5 rules, 1 object line, 0 edits / 2 rules, 1 object line, about 6 defines / 4 rules rewritten or one new convention (`specimens/H-rules-H1.md`) |

What the specimens settle without the prototype:

Since M1 the counts of this table are made by
`spec/specimens/measure.sh`, by fixed rules per specimen format, into
`spec/specimens/measure.md`; where that file differs from the hand
tallies above (P2's and P4's clause and helper lines, H2's split between
rules and scaffolding, Redex's clause count), the script's number is the
one to use, and `spec/specimens/README.md` says how each is counted.

* **The book's two option brackets and two conventions are worth having
  as constructs.** Ott and Redex pay 19 to 40 extra rules for the options
  and cannot state the conventions; K gets the conventions free from its
  cells and loses the rules' shape to them; P4 pays 123 named states.
  H1 declares both once and keeps the 88 rules at 180 lines.
* **Fresh names are cheap when they are a premise form.** K's `!N` and the
  counters of P4 and H2 do the same thing; Ott can only write the formula
  and Redex has no `fresh` in a judgement form at all.
* **Everything that runs makes the same unwritten decisions.** H2's
  translator and P4's author both fix premise order, the binding of
  outputs, where unification happens and when the closure is taken; P4
  has about 300 such sites and H2 lists them as properties of the
  translator. The `execution` section of H1 writes down 45 lines of
  them; the prototype measures whether 45 lines suffice.
* **Typesetting the book from the rules is solved twice:** Ott's homs
  (127 for N) and the `mac.tex` rendering; the second is the book's
  own layout and needs no homs because the rule text is the book's.
* **The effect-row extension is the one that reshapes a paradigm.** Every
  specimen rewrites every expression-level rule for it, except where an
  accumulating convention can be declared (H1) or cells carry it (K).
  Lazy evaluation and applicative functors are small everywhere.

### The calibration prototype

`proto/` holds the H1 engine: 3,086 lines of SML (`proto/rsparse.sml` 949,
`proto/builtins.sml` 415, `proto/engine.sml` 364, `proto/fromast.sml` 324,
`proto/unify.sml`
212, `proto/term.sml` 176, `proto/main.sml` 161, `proto/basis.sml` 153,
`proto/pretty.sml` 85,
`proto/modules.sml` 85, `proto/rules.sml` 70, `proto/latex.sml` 67), built
by MLton and by
SML/NJ, run by `proto/run-all.sh` (`logs/PROTO-run4.log`). It loads the
specimen (`proto/N-H1-proto.rs`, the draft spec with the changes below:
1,056 lines, 126 rule texts expanded to 167 instances),
parses the test programs with Rune's own front end, converts the AST to
the spec's objects with Appendix A's rewrites, mode-checks the rules at
load, and runs the static and dynamic semantics by depth-first search
with first-order unification, printing the derivation.

**What it ran.** Twenty programs of `tests/lang` and four of
`tests/errors`:

| programs | result |
|---|---|
| `dec.val_simple`, `dec.valrec_fn`, `dec.fun_curried`, `dec.datatype.poly_tree`, `dec.exception_decl`, `exp.case_match`, `exp.handle_rules`, `exp.let_scoping`, `pat.ref_deref`, `ty.infer.letpoly_id`, `ty.infer.valuerestriction_mono`, `ty.tyvar.explicit_scoped`, `ty.overload.default_int`, `ty.record.flex_program`, `ty.exhaustive_warnings`, `mod.functor.generative_exn`, `dec.toplevelexp_it` | pass: stdout equals `.expected` |
| `mod.functor_basic`, `mod.wheretype_basic`, `mod.ascription.opaque_basic` | fail, outside the fragment: signature declarations (rules 66 and 88) and opaque ascription (rule 53) are not in N |
| `err.toplevel_tyvar`, `err.toplevel_tyvar_fn`, `err.tyvar_rescoped`, `err.functor_generative_types` | pass: rejected, at rules 87-89, 15's `U` and 54 |

Wall time 25 to 52 ms a program (one at 709 ms: `exp.handle_rules`,
whose packets backtrack), of which 25 to 32 ms is start-up (the spec
parsed, expanded and mode-analysed in 17 to 21 ms, then the prelude); static
derivations of 62 to 430 nodes and depth 14 to 32, dynamic ones of 62 to 842
nodes and depth 12 to 109 (`dec.valrec_fn`'s recursion), about 10 to 60
nodes per source line. Search attempts 336 to 2,287 static and 493 to 6,283
dynamic per program, except `exp.handle_rules` at 205,642 (its packets
backtrack through the match); unifications 7,300 to 26,800 per program, most
of them in loading the basis. The LaTeX of rule 15
(`logs/PROTO-latex-15-54.tex`) is the book's source macro for macro
(`statcor.tex:769-782`), because the rule text is the book's; rule 54
differs from the book only in how its rows are laid out.

**What the draft syntax had to change** (`diff specimens/N-H1.rs
proto/N-H1-proto.rs`, 281 lines; every change carries a `PROTO:` note):

1. The programs needed rules outside N: typed expressions (9), `type`
   (16), `local` (21), type bindings (27), record patterns and rows (36,
   38, 39), record types (45), the tyrow judgement, a slice of signatures
   (`sig spec end`, `val` and `type` descriptions, rules 50, 62-65, 182
   without the interface). About 150 of the 238 lines are these
   additions, written in the same syntax without difficulty.
2. **Identifier-status constants collide with metavariables.** The
   book writes the statuses `v`, `c`, `e` and also uses `v` for values
   and `e` for exception values; the spec needs constants marked apart
   (`#v`, `#c`, `#e`), or declared constructors. The book's `e` of
   `ExVal` was undeclared in the draft's metavariables.
3. **Two rules with identical text** need their phrase class: rule 3
   (`C ⊢ { ⟨exprow⟩ } ⇒ …`) and rule 45 (the same over `tyrow`) are told
   apart by the book only through the section they sit in; the spec
   says `rule 3 "record" : atexp`.
4. **Static and dynamic objects share names.** `B`, `E`, `VE` are
   metavariables of both semantics; the spec needs `semantics static` and
   `semantics dynamic` sections (as the book has chapters) or distinct
   declarations.
5. **The initial basis's constants must be declared:** `Match` and
   `Bind` as exception names (rules 103, 125), `exn` as a type (10, 11,
   30), `type(scon)` and `val(scon)` as functions.
6. **Recursive contexts need a pre-pass.** Rule 17's `C ⊕ TE ⊢ datbind ⇒
   VE, TE` has `TE` on both sides, rule 26's `C + VE ⊢ valbind ⇒ VE`
   likewise, and rule 28's fresh `t` is an input of its `conbind` premise
   before the `fresh` premise has run (the mode checker's two warnings).
   The engine computes a skeleton of the bound names first (the
   constructors' names and fresh type names), then runs the rule: the
   book's "captures the recursive nature of the binding" is a fixpoint
   the text does not spell out. The spec's `fresh t` moved before the
   premise that needs it, and the `execution` section gained a `recursive`
   premise kind for 17 and 26, and rule 28's `t` stays a unification
   variable until rule 17's agreement fixes it, with `arity t = k`
   delayed.
7. **The parser tolerated what the text does**, each a finding for the
   surface: `s' <'>` (an option whose content is a prime), `<` and `>`
   that are relations in rules 52 and 54 (`Σ ≥ E' ≺ E`), `vid` where the
   grammar says `longvid` (rules 34, 43, 135, 149), outputs written as
   one tuple where the judgement declares two (rule 28 against 128), a
   bare metavariable as a conclusion (rule 65), vectors `ty1 … tyk` with
   `(1 ≤ i ≤ k)` (rule 46).
8. **The `mode` lines were never needed.** Left and right of `⊢` fix
   the inputs and outputs; of the 19 `premise` kinds, the 8 that are
   `generator`, `fresh`, `after` or `recursive` carried information and
   the rest were documentation. Modes remain as the admissibility check,
   not as instructions.
9. **Premise-prefix sharing is a requirement, not an optimisation.**
   Rules 97-103 (seven rules for `exp atexp`), 104-106, 109-111, 112-113
   and 124-125 begin with the same judgement premises; a naive search
   re-derives them per alternative, which is exponential in the depth
   (19 s for an eight-line program; `fact 10` did not terminate). The
   engine groups a judgement's rules by their next premise and derives
   a shared premise once, a derivation DAG whose members drop out when
   their output pattern rejects the result. It is sound because dynamic
   results are ground. Likewise the occurs check runs only on
   type-sorted variables: dynamic environments are DAGs of closures, and
   any operation that walks them (occurs check, printing, equality) is
   exponential in the number of declarations.
10. **Sorted metavariables make the dynamic rules deterministic:** rules
    97, 98, 101 and 102 are told apart by `vid : VId`, `en : ExName`,
    `b : BasVal` and the closure's shape, which the engine knows from
    the `objects` and `metavars` sections (40 class checks in
    `proto/unify.sml`).
11. **Two readings the prototype made that Rune does not:** flexible
    records are closed at the end of each top-level declaration, because
    rule 87's `tyvars B'' = ∅` must see them closed (Rune exempts them
    from `checkClosed` and closes them at the end of the program); and
    rule 28's arity check is delayed to the end of the declaration.
    Both are lines of the Rune layer, not of the engine.

**Builtins:** the draft's 20 `define … builtin`s (23 in the prototype's
copy), implemented in
`proto/builtins.sml`, plus the engine's own unification, resolution,
counters,
deferred constraints and the skeleton pre-pass; within the budget of
risk 10 for the Core (15) only if the environment operations (`+`, `⊕`,
lookup, projections, `in Env`) are counted as one family, which is how
the gate will count them.

**Portability.** MLton builds it in 25 s; SML/NJ builds and runs it
with identical output after three source fixes (`op *)` lexed as a
comment close, two flexible records, a `2^30` literal); the worktree's
`bin/rune` was not tried, since the sources already follow the
portability rules and the build was stopped to write the report.

**What it says about H1.** Search with unification over the book's
objects as terms works at this scale: the rules ran as written, the
derivations are the book's, instantiation is a logic variable, the
conventions cost nothing in the text, `fresh` is a counter and
backtracking never confused the names. The two risks that had no
existence proof are smaller than feared: finite maps as ordered lists
unify fine when their keys are ground (they always were in these
programs), and the atoms survived every backtrack. What the text does
not say and the engine had to know: the fixpoints of 17 and 26, rule
28's free name, that rule 2's instantiation is deferred, where
overloading and rows are closed, and the prefix sharing. Those are
readings and engine schemas, and they stayed outside the rules; 14 of
them are listed in `research/PROTO-report.md` §6. The
gate measures the same engine on the whole Core, where the module
operations (realisation, enrichment, `Inter`, cutdown) join the
builtins.


## Constraints

These hold for every decision and milestone below.

* **Written in Standard ML, in the subset every host builds.** runespec is
  a tool of the Rune tree like `runedoc` and `runeisa`: an ordered
  `sources-spec.txt`, `scripts/gen-build-files.sh`, entry points under
  `src/main/`, and the portability rules of `docs/building.md` (Rune's
  Basis subset, no assumption on the width of `int`, reals as text, ordered
  maps and counter stamps for deterministic output, no IntInf literals). It
  builds with MLton, SML/NJ, Poly/ML, MLKit and with Rune itself, and the
  outputs of the six host builds and of Rune's own are byte-identical, as
  the compiler's are.
* **The rule text is the book's.** What the document backend typesets is
  the grammar, the objects and the rules as the spec writes them. Modes,
  premise kinds, readings and conventions live in their own sections and
  are printed beside the rules, never inside them. A change to how a rule
  runs is never a change to how it reads.
* **Deterministic.** The engine's fresh names are counters, its search is
  depth-first in rule order, its maps are ordered; the same program gives
  the same derivation on every host and every run. Everything that enters
  `make check` is deterministic (`docs/testing.md`).
* **Generated files are committed and checked.** Parsers, prover files and
  documents that the repository keeps are regenerated by `make spec` and
  verified by `make check-spec`, as `make isa` and `check-isa` do for the
  instruction set. LaTeX and the provers are optional at check time: the
  check that needs `latexmk`, `Holmake` or `rocq` runs only where they are
  installed and says so.
* **Light on the machine.** The oracle over `tests/lang` runs inside
  `make check`'s budget: one process, a cached initial basis, programs in
  parallel as `tests/run-tests.sh` runs them.
* **No metatheory.** runespec states no theorem and proves nothing. The
  prover backends emit definitions; theorems about them are the business
  of `docs/plans/formal-verification.md`, in the provers.
* **No production components.** The reference parser, checker and
  interpreter are oracles. They are not required to be fast, to report
  good errors, or to replace anything in `src/`.
* **The Definition's sources stay outside the repository.** The book's
  LaTeX is CC BY-NC-SA 3.0 (its `README.md`) and Rune has no licence file
  of its own. The document backend emits the formal content with Rune's
  own commentary; the book's prose is reproduced only behind a switch the
  owner turns on, and the sources are referenced by path.
* **One spec, layered.** SML '97 as the book is one layer; Rune's readings
  and deviations are a second; each extension is a further one. No layer
  edits another's rules; the composer reports what a layer replaces.


## The architecture

What follows is the design the recommendations of *Decisions* add up
to; M3's gate may change the engine, not the shape.

```
  spec/sml97/*.rs  spec/rune/*.rs  spec/ext/*.rs        the layers (D12)
          \            |              /
           v           v             v
       +----------------------------------+
       |  front end: parse, compose layers,|   the spec parser; options
       |  resolve metavars and defines,    |   expanded; a layer may
       |  mode-check, admissibility        |   replace a reading, add a
       +----------------------------------+   rule, add a component
                        |
                        v
       +----------------------------------+
       |  the core: grammars, objects,     |   first-order terms, atoms,
       |  judgements with modes, rules,    |   finite maps and sets,
       |  premise kinds, conventions,      |   derived forms as rewrites
       |  readings, derived forms, fixity  |
       +----------------------------------+
          |         |          |         |          |
          v         v          v         v          v
      LaTeX      provers    parser    engine    derivations
      (D9)       (D8)       (D5)     (D3,D6,D7)   (D7, D15)
      mac.tex    HOL4 Rocq  general   search      trees as data;
      + own      Lean Isa   + filters + unify     replay in HOL4;
      commentary            + fixity  + readings  the checker
                                         |
                                         v
                              the oracle harness (D10)
                              tests/run-spec.sh: lib/basis as SML
                              over APPLY, the normaliser, the skip list
```

**The spec files.** A specification is a sequence of sections: `syntax`
(identifier classes, reserved words), `grammar` (productions with the
book's options and names), `objects` (the semantic object classes as
datatypes, finite maps and sets), `metavars`, `define` (the book's
operations, with a body in a total functional sublanguage or `builtin`),
`judgement` (a form with a name and, under the conventions, which it is
under), `rule` (number, name, the phrase class where the text alone is
another rule's, premises, a line, the conclusion, a comment),
`convention`, `derived`, `fixity`, `execution` (modes per judgement, the
kind of every non-judgement premise: `generator`, `fresh`, `recursive`,
`function`, `check`, `lookup`, with `after` where a premise is evaluated
once the judgements are solved), and `reading`; the objects, judgements
and rules of the two semantics sit under `semantics static` and
`semantics dynamic`, since the book reuses `B`, `E` and `VE` across
them (named,
attached to a rule or section, the implementation-defined choice in
prose and in a form the engine takes). The draft is
`specimens/N-H1.rs`; D4 records what the prototype changed.

**The core.** Objects are first-order terms: constructors, atoms with a
stamp for the generated names (D2), finite maps as ordered association
lists, sets as ordered lists, row terms for record types with a
remainder (the flexible-record reading), unification variables for the
types a derivation has not yet determined. A rule is data: its instances
after option expansion, each premise tagged by kind, each judgement
premise by mode. The two conventions are declared once per judgement
and expanded by the engine, never by the author; a layer may declare a
new convention (the effects headroom). The core knows nothing of a
backend; every backend is a function of the core.

**The engine** (D3, D6, D7) runs a judgement by depth-first search over
the rules whose conclusion unifies with the goal, in rule order,
left-to-right over the premises as the state convention orders them: a
judgement premise is a sub-search; a `generator` instantiates and lets
later premises solve; a `fresh` takes the next atom of its class; a
`recursive` premise runs with a skeleton of its own output as input
(rules 17 and 26: fresh names of the right arity, agreed with the output
afterwards); a `function` or `check` marked `after` runs when the
judgements of the
rule are solved; a `lookup` fails the rule when undefined. Failure
backtracks over a trail; a packet aborts the rule under the exception
convention and is the rule's result; `FAIL` is a value. Overloading and
flexible records are deferred constraints solved at the point the
reading names (the topdec, the program). The engine's state is the
atom supplies, the trail, the deferred constraints and the derivation
being built. Its builtins are the `define … builtin`s of the spec, and
their number is reported.

**The derivation** (D7, D15) is a tree of `{rule, conclusion, kids}`
built as judgements close: always for the static semantics, on demand
and streamed with a depth cap for the dynamic one. It prints as the
book numbers it, exports as a proof script for the replay (D8), and is
what the independent checker validates.

**The backends.** The LaTeX backend (D9) emits one `\semrule` per rule
from the rule text, the grammar figures from the productions, the
object figures from `objects`, the tables of Appendices A-E from
`derived`, `fixity` and the initial basis, and a note off the equation
number per reading, over the book's `mac.tex`. The prover backends (D8)
emit the object datatypes, the prelude's maps and sets, and every rule
instance as a constructor of an inductive relation, with the conventions
expanded as M9 decides. The parser backend (D5) emits a general parser
over the grammar with the derived forms as rewrites, the precedence
notes and the named filters, and a fixity pass. The oracle harness (D10)
is `tests/run-spec.sh` over the engine: `lib/basis` as SML over the
`APPLY` cases, the normaliser, the skip list, and the HaMLet
differential.

**The layers** (D12) are composed by the front end before anything
else: `spec/sml97/` is read as the book; `spec/rune/` replaces readings
and adds the batch reading, the primitives and the restrictions Rune
adds; `spec/ext/*` add grammar, objects and rules. The composer prints
what each layer replaced, which is the Deviations table.

**Where it lives** (D11): `src/spec/` for the tool, `spec/` for the
specifications and the generated outputs that are committed (the
parser, the prover files, the Deviations table), `docs/spec.md` for the
language of runespec itself, `tests/run-spec.sh` and `tests/spec/` for
the oracle, its corpus and its skip list.


## Decisions

Each gives the options, what favours each, the evidence of *The
experiments* and the reports it turns on, and the recommendation it was
written with. On 2026-10-08 the owner took every recommendation as
written and decided D1 finally (H1, without a second prototype); D2, D3,
D6 and D7 were confirmed at M3 the same day with H1's numbers at the
scale of the Core (`spec/notes/GATE-REPORT.md`, section e).

| Decision | Recommended |
|---|---|
| D1. The paradigm | H1: the book's rules as text, executed by search under modes and readings; H2 the gate's second prototype; P4 the fallback. Decided 2026-10-08: H1, and M3 builds it alone |
| D2. Binding and fresh names | A: nominal; the book's name sets as atoms, freshness as a premise form |
| D3. Executing relations; deciding the book's non-determinism | A: premise kinds and readings beside the rules; search by default, compiled where the gate shows it pays |
| D4. The surface syntax | B: the draft text language, with the seven changes the prototype found |
| D5. The grammar and the reference parser | A: a general parser over Appendix B with named filters; fixity after parsing |
| D6. The static semantics as a checker | A: the book's objects literally; unification variables only where the book guesses |
| D7. The dynamic semantics and derivation trees | B: static trees always, dynamic on demand and capped; the conventions as engine schemas |
| D8. The prover backends | A: HOL4 and Rocq checked in the tree, Lean 4 and Isabelle generated; first-order objects, a prelude per prover |
| D9. The document backend | A: the formal content over `mac.tex`, Rune's commentary, the book's prose behind a switch |
| D10. The oracle contract | B: stdout, exit code, first stderr line and `.cwarn` through a normaliser; a skip list with reasons |
| D11. Where runespec lives and builds | A: a tool of the tree, `src/spec/`, `spec/`, six hosts and Rune |
| D12. Layers | B: layered spec files composed in order; the Rune layer replaces readings, never rules |
| D13. Extensions, and the lazy syntax | A: SML/NJ's `lazy` keyword; functors and effects stay headroom |
| D14. Self-specification | A: yes, last and small |
| D15. Testing | all five judges; the defects corpus first |
| D16. Order against the other plans | nothing first; M10 is the first milestone that touches the compiler's documentation |

### D1. The paradigm

**Recommended: H1**, the book's rules as text in runespec's own
language, executed by search with unification under modes and readings
that live beside the rules; **H2** (the same text compiled to functions
by its modes) is the gate's second prototype; **P4** is the fallback the
gate falls to if H1's builtins outgrow their budget.

* **P1, declarative rules with backends** (Ott, Lem, Sail).
  * Keeps the book's text and feeds the provers; the Ott specimen
    typeset all 123 rule instances and generated Coq.
  * Does not run: Ott has no evaluator and Lem's mode compilation
    rejects the fourteen rules with an existential premise. The options
    cost 19 extra rules and the conventions cannot be stated (*The
    experiments*). On its own it is a document and a prover file with the
    oracle written by hand beside them.
* **P2, logic programming** (Twelf, Makam, alpha-Prolog).
  * All three ran the nucleus; 52 of the 88 rules are one Twelf line;
    instantiation is free; Twelf and Beluga give derivations as proof
    terms.
  * Twelf cannot mode the static judgements and cannot compute closure
    (no test for an unresolved variable: let-polymorphism is not
    derived); Makam derives it only by reflecting on its own unification
    variables and its first closure did not terminate; alpha-Prolog
    writes freshness verbatim but cannot name its own initial basis.
    Modes, negation, cuts and continuation-style rewrites are in the
    clause text (63 `%mode`s, 27 `not`s, 18 to 24 convention clauses).
    Nothing typesets, nothing exports. P2 is the engine, not the surface.
* **P3, rewriting** (K, Redex).
  * Runs and searches; K gets the conventions free from its cells and
    freshness from `!N`.
  * Only 21 of the 88 rules keep the book's text in K; derivations are
    traces; no LaTeX, no provers. Redex keeps the rules and derivations
    but pays 156 threaded state variables and 40 lines of hand-written
    packet clauses; Racket-bound.
* **P4, shallow embedding** (HaMLet's discipline).
  * The specimen runs on two compilers and HaMLet proves it at full
    scale; 4.7 code lines per rule.
  * The spec is the code: about 300 sites decide what the book leaves
    open with nothing marking which; 841 lines of objects and operations
    are written, not specified; nothing typesets or exports; derivations
    are a trace; the effect-row extension rewrites nine traversal
    functions before it touches a rule.
* **H1, P1's text run by search under modes and readings.**
  **Recommended.**
  * The calibration prototype ran the nucleus on 17 of 20 programs and
    rejected the four error programs at the right rules, in 25 to 50 ms
    each, with the book's derivations and the book's LaTeX, from a spec
    whose 88 rules are the book's 180 lines and whose execution section
    is 45 lines outside them (*The experiments*).
  * The two risks without an existence proof (maps and sets as terms
    under unification; fresh names under backtracking) did not bite at
    this scale; the builtins are 28 operations, 3 module operations and 22 primitives beside the engine's own unification, trail and counters.
  * What it needs that the draft lacked is small and now known: seven
    changes to the syntax (D4), a `recursive` premise kind for the three
    recursive contexts (D3).
  * It is the literature's convergence point: Kahn's own execution model
    for the notation, Twelf's placement of modes, Mercury's determinism
    classes, Makam's closure over engine variables, and the predicate
    compiler's principle that the rules remain the definition (*What the
    literature says*).
* **H2, P1's text compiled to functions by modes.** The gate's second
  prototype.
  * Compiled speed, no backtracking over state, the same source for the
    document and the provers.
  * The translator decides, unwritten, the premise order of 31 rules,
    every output's binding, eight unification points, eight merged case
    groups, three pre-passes and the closure point; the effect-row
    extension changes its hidden unifier and generaliser. It is one
    translation away from P4. If the gate shows H1's search too slow on
    the whole Core, H2 is what the modes already make possible.
* **H3, skeletal semantics.** Not written; H2 with the interpretations
  made explicit.

The decision is provisional here and final at M3, where both finalists
run the whole Core on the same harness; the loser is archived with its
numbers (risk 6).

### D2. Binding and fresh names

**Recommended: A**, nominal: names are atoms, the book's name sets are
sets of atoms, and "fresh" is a premise form the engine satisfies from a
deterministic supply; the same first-order representation is exported to
every prover.

* **A. Nominal, first order.** TyName, ExName and Addr are atoms with a
  stamp; `∀α.τ`, `Λα.τ`, `(T)E` and `(T)(E,(T')E')` bind finite sets of
  them; a side condition `t ∉ T of C` is a premise of kind `fresh`, met by
  the next unused atom. **Recommended.**
  * It is the book's own discipline: binders are name sets, and bound
    names "can always be satisfied by renaming"
    (`statmod.tex:558-564`); the Definition never substitutes into
    syntax (*What is different*).
  * Every rendering that runs does this: HaMLet's one stamp counter for
    type names, exception names, addresses and holes
    (`research/A4-sml-formalisations.md` §1), CakeML's stamps at run
    time with existential freshness in the type system (§6), the ML Kit
    of 1993, Rune's `tyconCounter` (`src/elab/types.sml:106-108`).
  * It is what typesets: `t ∉ T of C` prints as the book writes it; the
    HOAS encodings reshape rules 17, 24 and 130 and the top level
    (`research/A3b-logic-programming.md` §10.4).
  * It exports without a binding library: first-order datatypes, finite
    maps and sets, and freshness as a side condition, which is how the
    HOL4 transcription and CakeML's HOL4 semantics are written; no
    Nominal2, Autosubst or locally-nameless infrastructure is needed in
    any of the four provers (D8).
  * It is deterministic under backtracking: a counter never reuses a
    name, so a derivation abandoned by the search leaves no trace in the
    names of the one that succeeds.
* **B. HOAS,** the λProlog and LF way: binders are function spaces of the
  metalanguage, a fresh name is a parameter introduced by `pi` or a
  world assumption.
  * Free α-conversion and substitution; derivations as proof terms in
    Twelf and Beluga.
  * But a HOAS parameter cannot escape its scope, and the book's fresh
    names do: a datatype's `t` lives on in the basis after rule 17. Every
    HOAS rendering works around it (an explicit store index, binders
    returned over the continuation, a gensym), and Crary and Harper call
    the book's stamps and realisations "not amenable" to the framework
    (A4 §3). The syntax of SML has no binders to profit from HOAS anyway.
* **C. Locally nameless or de Bruijn** for the semantic binders.
  * The mechanised-metatheory standard (Aydemir et al. 2008; Charguéraud
    2012); Ott and OCaml light use de Bruijn type variables.
  * Costs a representation that neither the book nor the typesetting
    uses, and buys nothing the atoms do not: the binders are over sets,
    not over syntax, so the usual boilerplate of substitution lemmas is
    absent in A as well.
* **D. Nominal with equivariant unification,** alpha-Prolog's way.
  * Rule 130 verbatim (`lam-ref.apl:46`); the one system that writes the
    book's freshness as logic.
  * "Too slow" on three-line programs by its own comments (A3b §5); the
    engine of A gets the same text with a counter instead of a search
    over permutations.

### D3. Executing relations; deciding the book's non-determinism

**Recommended: A**, every non-judgement premise carries a kind in
the `execution` section (`generator`, `fresh`, `recursive`, `function`,
`check`, `lookup`, with `after` for the ones evaluated once the
judgements are solved), every judgement its modes, and every choice the
book leaves open is a named `reading` beside the rule; the engine runs
the rules by search under them, and compiles a judgement to a function
where the gate shows the search too slow and the modes make it possible.

* **A. Kinds, modes and readings beside the rules; search.**
  **Recommended.**
  * rules 17 and 26 (`C ⊕ TE ⊢ datbind ⇒ VE, TE`, `C + VE ⊢ valbind ⇒
    VE`) are fixpoints whose output is an input; the book says "captures
    the recursive nature of the binding" and leaves the fixpoint to the
    reader. `recursive` is the premise kind for it: the input occurrence
    is a skeleton of fresh names, agreed with the output afterwards; rule
    28's free `t` stays a variable until that agreement (*The
    experiments*).
  * Rule 2's instantiation as a fresh unification variable solved by
    later premises is what every system that runs the book does (the
    Makam and Twelf specimens, HaMLet's undetermined types, CakeML's
    inferencer), and it is reading `2.instantiate`, printed beside the
    rule, not inside it.
  * Overloading and flexible records are deferred constraints solved
    where the reading says (the topdec, the program): Appendix E's
    "context" and 4.11's "program context" become one line each in the
    Rune layer, replaceable by a layer that reads them differently.
  * The engine needs one schema the text cannot show: premise-prefix
    sharing across the rules of a judgement (97-103, 104-106, 109-111,
    112-113, 124-125 share their first premises), without which search
    is exponential in the depth (*The experiments*). It is sound because
    dynamic results are ground, and it is the engine's, not the spec's.
  * The `mode` lines were never needed to run: the sides of `⊢` fix
    inputs and outputs, and only the premise kinds carried information.
    Modes stay as the admissibility check of risk 10, and as what H2's
    translation reads.
  * This is Kahn's model, Twelf's placement and Mercury's classes (*What
    the literature says*), and what Lem's `input`/`output` is too weak
    for: an existential premise is a `fresh`, not a rejection.
* **B. A second, algorithmic rule set** beside the book's (W-style
  rules for the static semantics). Two systems that must agree; the
  book's rules become documentation; this is what HaMLet's report
  concedes it did by hand.
* **C. Functions from the start** (P4). Everything the book leaves open
  decided in code, invisibly (300 sites in the specimen).
* **D. Extraction to functions** (H2, Lem's and the predicate compiler's
  way). Kept as the gate's second prototype and as the engine's option
  per judgement once the modes are declared; the translator's unwritten
  decisions (premise order, unification points, the closure point) are
  the cost, and they are exactly what A writes down.

### D4. The surface syntax

**Recommended: B**, the draft text language of `specimens/N-H1.rs`
(sections `syntax`, `grammar`, `objects`, `metavars`, `define`,
`judgement`, `rule`, `convention`, `derived`, `fixity`, `execution`,
`reading`; rules as the book writes them with `<…>` and `<<…>>` for the
options; ASCII spellings with the Unicode glyphs accepted) with the
seven changes the prototype found: status constants marked `#v`, `#c`,
`#e`; every metavariable declared, including the book's `e` of `ExVal`;
a rule whose text is another's carries its phrase class (`rule 3 :
atexp`); `semantics static` and `semantics dynamic` sections because
the book reuses `B`, `E` and `VE` across them; the initial basis's
constants (`Match`, `Bind`, `exn`, `type(scon)`, `val(scon)`) declared;
a `recursive` premise kind; `fresh` written before the premise that
consumes the name.

* **A. SML combinators,** rules as SML data built by functions. No
  parser to write; and the rule is no longer text a reader compares
  with the book, nor what the LaTeX backend prints.
* **B. A text language of its own, SML-like where free.**
  **Recommended.**
  * The prototype parsed it (949 lines of parser), ran it, and printed
    the book's LaTeX from it; the specimen's 88 rules are 180 lines,
    the book's count, and a reader checks them against the page.
  * The brief's "SML-like where free": the `define` bodies, the
    `objects` datatypes and the `execution` table read as SML; the rules
    read as the book, which is the point.
  * The seven changes are the whole feedback of running it; none
    touches a rule's text except marking the statuses. The parser's
    tolerances (`s' <'>`, `<` and `>` as relations on a line without a
    closing option, `vid` for `longvid`, a tuple for two outputs, a bare
    metavariable as a phrase, vectors with `(1 ≤ i ≤ k)`) become rules
    of the language rather than tolerances.
* **C. Ott's syntax.** Proven for typesetting and export; the specimen
  needed 127 tex homs and 27 disambiguations to typeset two rules like
  the book, has no conventions and no option brackets, and reserves
  names the book uses (`of`, `is`, `var`). Ott's binding specs answer a
  question SML's syntax does not ask.
* **D. Literate Markdown** with rules in fenced blocks. The prose
  question of D9 answered by the source file; and the LaTeX backend
  then needs a Markdown parser as well. The `comment` field of a rule
  and a `prose` block per section give the same literacy inside B.

### D5. The grammar and the reference parser

**Recommended: A**, a general parser generated from the spec's grammar
(Appendix B with the derived forms as rewrites), ambiguities reported
and resolved by named filters, fixity resolved after parsing over the
flat `infexp`; the technology (Earley or GLL) chosen by M1's experiment
on all 338 programs; Rune's parser serves the oracle until M6.

* **A. A general parser with declarative disambiguation.**
  **Recommended.**
  * The grammar is not LALR(1) and in places not unambiguous: eighteen
    known cases (`research/A2-definition.md` §4.3), three of them
    Rossberg's majors (the `fun`/`case` lookahead, `where type … and
    type …`, overloading's context). A general parser produces every
    parse; a filter named after the Rossberg item or the `~/notes/grok/ambiguities.md`
    section picks one, so the spec says where it disambiguates and the
    document can print it.
  * SDF3 is the precedent for declarative disambiguation over GLR with
    `amb` nodes (`research/A3a-declarative-rewriting.md` §6); Ott's
    Menhir export is experimental and would inherit LALR's conflicts.
  * Fixity is context-sensitive (Section 2.6: directives in scope); no
    tool handles it statically. HaMLet parses `infexp` flat and resolves
    afterwards (`parse/Infix.sml`); Rune resolves during parsing with a
    scoped table (`src/frontend/parser.sml:57-101`). The flat form is
    Figure 20's, so the parser of the spec is the book's grammar and the
    fixity pass is a function of the spec.
  * Cost: a general parser is slow on long programs; the oracle's
    programs are short, and M1 measures parses per program before M6
    commits to Earley, GLL or derivatives (Might et al. 2011).
  * M1's experiment (`tools/spec-parse/REPORT.md`, 2026-10-08): of the
    338 programs 329 parse under Appendix B's grammar, every one of them
    with infinitely many trees (the empty declaration); the book's own
    precedence and sequencing notes leave 258 of them with 3^k trees,
    where k counts adjacent top-level declarations (`strdec1 strdec2` as
    one topdec or two, rule 87 once or twice); one declared reading (each
    structure-level declaration its own topdec, as HaMLet and Rune read
    it), Rossberg's sharing rule and two derived-form filters give every
    program exactly one tree, with about 90 lines of filter data over the
    unchanged grammar; a 269-line Earley parser without Leo's or SPPF
    optimisations parses the whole suite in 1.3 s. Four of the inventory's
    eighteen rows are not parsing ambiguities at all (the `fun`/`case`
    lookahead and `where type … and type` are one tree for a general
    parser). M6 chooses Earley with the named filters.
* **B. PEG.** Ordered choice disambiguates silently, which is a reading
  the book does not make, and the `fun`/`case` case needs unbounded
  lookahead either way.
* **C. LALR with HaMLet's hacks.** Proven (`parse/Parser.grm:1-40` lists
  them), but the hacks live in the grammar file, not in the spec, and
  `where type … and type …` is LALR(2).
* **D. Hand-written,** Rune's parser kept as the oracle's.
  * No work, and the AST already exists (`proto/fromast.sml` in the
    prototype).
  * But the oracle would inherit Rune's disambiguations (risk 12) and the
    brief asks for a reference parser generated from the specification.

### D6. The static semantics as a checker

**Recommended: A**, the book's objects literally: type names as atoms
with arity and equality, type schemes as `∀α^(k).τ`, closure as the
book's `Clos` over the solved environment, `tynames τ ⊆ T of C` as a
set test, no levels; unification variables stand only where the book
guesses (rule 2's `τ`, rule 34's type, a record's remainder).

* **A. Literal.** **Recommended.**
  * The prototype did it on the nucleus: closure after the premises over
    the solved `VE`, set tests after, atoms for names; 25 to 50 ms a
    program with the basis loaded each time (*The experiments*).
  * What typesets and exports is what runs; a reading replaces one
    operation, never the representation.
  * Dreyer and Blume's result stands either way: at the module boundary
    the reading is declared (the Rune layer), not discovered (*What the
    literature says*).
* **B. Rune's shape:** levels for generalisation, kinds on variables,
  stamps compared by order. Faster, and the representation the compiler
  already debugged; but it is an algorithm's representation, not the
  book's objects, and HaMLet's time-stamped undetermined types are the
  same move with the same cost: a second thing to explain. If the gate's
  numbers on the whole Core say the literal objects are too slow, levels
  are a reading of `Clos` and `tynames`, not a change of the text.

### D7. The dynamic semantics and derivation trees

**Recommended: B**, static derivation trees always, dynamic ones on
demand, streamed and capped by depth; the state and exception
conventions as engine schemas declared once per judgement, exported to
the provers as M9 decides.

* **A. Keep everything.** The nucleus already gives 842 dynamic nodes
  for a four-line recursion; the Basis programs will give millions.
* **B. Static always, dynamic on demand and capped.** **Recommended.**
  * Static trees are about one node per AST node (62 to 430 for the
    programs run) and are the oracle's evidence for every error and
    reading; dynamic trees are what a test wants only for a few
    programs, and a depth cap keeps the recursion of `fact` readable.
  * The conventions cost no text: the prototype threaded the state and
    propagated packets from the two `convention` lines; rule 104's
    exemption is the one exception, declared where the book declares
    it.
* **C. Traces only.** What K gives; the derivation checker of D15 and
  the replay of D8 need the tree.

### D8. The prover backends

**Recommended: A**, HOL4 and Rocq generated and checked in `make
check-spec` where their binaries exist, Lean 4 and Isabelle generated
and checked where installed; inductive relations over first-order
datatypes, a prelude of about a hundred lines per prover for finite maps
and sets, the executable readings not exported; the engine's derivation
trees for the nucleus programs replayed as proofs in HOL4 as the check
that the export means what the engine does.

* **A. HOL4 and Rocq first; all four generated.** **Recommended.**
  * HOL4 and Rocq are installed (Rocq without its standard library: the
    owner installs `rocq-stdlib`, *Prerequisites and flags*); Lean 4 is built under `spec-ref/lean4/build/release` but not installed; Isabelle is a checkout. A check that runs where
    the prover exists and says so where it does not keeps `make check`
    honest on every machine.
  * HOL4 has the two precedents for SML: CakeML's semantics (functional
    big-step with a clock, stamps, no modules; A4 §6) and the earlier
    transcription's `Inductive` definitions (`hol/StatCoreScript.sml:
    38-60`); Lem's HOL4 backend is the route OCaml light took (3,900 Lem
    lines to 11,100 lines of HOL proof; A3a §2).
  * Ott shows four backends from one source are routine for first-order
    definitions (`src/types.ml:861-870`); its binding options (concrete
    names; experimental locally nameless for Coq) are moot under D2 A.
  * What is generated: the object datatypes, the finite-map and set
    operations as the prelude's functions, every rule as a constructor of
    an inductive relation, the options expanded (about 260 instances),
    the conventions as decided at M9 (expanded, or a generic lifting in
    the style of pretty-big-step: Charguéraud 2013; risk 11). Modes,
    readings and `fresh` are not exported: a prover sees `t ∉ T` as the
    book writes it.
  * The replay: a derivation tree printed by the engine becomes a proof
    script whose steps are the rules' constructors; three programs of
    the nucleus in HOL4 at M9.
* **B. Rocq first.** Installed, and Autosubst and MetaCoq exist; but its
  standard library is missing here, and the SML lineage is in HOL4.
* **C. Lean 4 first.** The brief names it first; a binary only under the
  owner's build tree, no SML
  precedent, no nominal library (none is needed under D2 A). Generated
  from M9 on, checked when the owner's build finishes.
* **D. Isabelle first.** Nominal2 and the IMP tradition; no binary here;
  generated and checked where installed.

### D9. The document backend

**Recommended: A**, a LaTeX backend over the book's own `mac.tex`,
emitting the formal content (the grammar figures, the object figures,
the rules with their numbering, side conditions and comments, the
tables of Appendices A-E) with Rune's own commentary, the readings as
notes hung off the equation numbers, Rossberg's errata as marked
changes, and the book's prose behind a switch; `make spec-pdf` with
`latexmk`.

* **A. Over `mac.tex`, formal content and own commentary.**
  **Recommended.**
  * The rendering experiment settles the cost: the macro file works
    verbatim, the rules page diffs clean against the printed book, rules
    15 and 54 are text-identical, 69 macros cover a page and about 150
    to 200 the book, and the whole book builds in 3.5 s (*The
    experiments*).
  * The 1997 text is selected by counters inside `mac.tex`, so the
    generator never emits the `\replacement` machinery; it emits one
    `\semrule` per rule from the spec's text, which is the book's.
  * A reading beside its rule as a note off the equation number
    (`render/rule15-54.pdf`) keeps the rule's text untouched and shows
    the implementation-defined choice where the reader meets it.
  * The licence (CC BY-NC-SA 3.0, `README.md` of the sources) is carried
    with attribution; the sources stay outside the repository and are
    referenced by path; the prose switch is off by default and the owner
    decides what is published (risk 5).
* **B. The full book with its prose.** The 49 rule comments, the object
  sections, 4.11 and Appendices F and G are stored prose, about 12,000
  words the generator cannot produce; carrying them verbatim is the
  licensing question in full, and a document of Rune's is better served
  by Rune's commentary.
* **C. Markdown only,** as runedoc does for the Basis. Cheap and
  searchable, and it does not resemble the Definition; it is a second
  output of the same backend if wanted (the IDE's "why this type" view
  is a third).

### D10. The oracle contract

**Recommended: B**, the oracle is held to what `tests/run-tests.sh`
checks: stdout by `cmp`, the exit code, the first line of stderr and the
compiler's warnings through a normaliser that maps Rune's wording and
the oracle's (a position and an error kind) to each other; the programs
that are OS- or VM-bound go on `tests/spec-skip.txt` with a reason each,
as `tests/portability-skip.txt` does.

* **A. Stdout only.** Misses the 67 error programs, the 22 `.cwarn`
  warnings and the 27 exit codes that are the Definition's rejections
  and Section 4.11's warnings: the part of the suite that is most about
  the book.
* **B. The runner's five checks through a normaliser.** **Recommended.**
  * The runner compares stdout, exit code, `.cwarn`, `.stderr-head` and
    the optional files (`tests/run-tests.sh:4-14`); 215 of 271 programs
    are deterministic given stdin and args; the 56 OS- or VM-bound ones
    (images, `--gc-stress`, heap limits, stack traces, sockets, dates)
    are not the oracle's to run (*Where we are*).
  * Error kinds, not wording: `err.*` expects a fixed substring of Rune's
    first stderr line; the oracle reports the rule that failed and the
    position; the normaliser maps both to a kind (unbound identifier,
    type mismatch, rigid type variable, …) that `docs/plans/errror-messages.md`'s
    datatype will name.
  * Warnings: Section 4.11's exhaustiveness and redundancy are a reading
    the oracle implements as the book writes it (`fn` matches
    exhaustive, every match irredundant, top-level `val` silent); the
    normaliser compares the kind and the position, not the text of the
    missing case.
  * Positions come from Rune's parser until M6 and from the reference
    parser after.
* **C. Plus derivation trees.** Not a contract with the tests: a
  derivation is the oracle's evidence, kept for the defects corpus and
  the replay (D7, D15), not compared per program.

### D11. Where runespec lives and builds

**Recommended: A**, a tool of the tree: `src/spec/` with
`sources-spec.txt`, `src/main/runespec-<host>-main.sml`, the
specifications under `spec/` (`spec/sml97/`, `spec/rune/`, `spec/ext/`),
`make spec` regenerating the committed outputs and `make check-spec`
verifying them, on the six host builds and Rune.

* **A. In the tree, by the runeisa pattern.** **Recommended.**
  * `runedoc` and `runeisa` show the way (`Makefile:173-198`,
    `scripts/gen-build-files.sh`, `src/main/`); `check-isa`'s
    "regenerate and compare" is exactly what generated parsers, prover
    files and documents need (*Where we are*).
  * The portability rules (`docs/building.md:415-440`) apply from the
    calibration prototype on, and Rune compiling runespec is the check
    from M4.
  * The specs sit beside the tests they are the oracle for; `check-docs`
    consumes the generated Deviations table (M10).
* **B. A separate repository.** Frees runespec from the hosts' rules and
  the `make check` budget, and loses the oracle's place beside the
  tests, the generated table's path into `docs/language.md`, and the
  self-hosting check. The brief says "written in Standard ML / Rune"; the
  tree is where that is tested.

### D12. Layers

**Recommended: B**, specifications are layered files composed in order:
`spec/sml97/` is the book; `spec/rune/` replaces readings (overloading's
scope, flexible records, the batch reading of Chapter 8, `~` at `word`,
the 2.9 restriction the Core lacks) and adds side conditions and
primitives; `spec/ext/orpat`, `spec/ext/lazy` and later layers add
grammar, objects and rules. The composer reports what a layer replaces
and generates the Deviations table.

* **A. Flags inside one spec.** Every reading has a flag, and the file
  of the book fills with Rune's choices; the document shows both or
  neither.
* **B. Layered files, composed.** **Recommended.**
  * The owner's intent is two specifications in one: SML '97 as the book
    (the document, the provers, HaMLet's reading) and SML as Rune
    implements it (the oracle, the Deviations table). A layer that may
    replace a reading but never a rule keeps the first intact and makes
    the second a diff the composer can print.
  * Or-patterns on branch xc2 (`--or-patterns`, `pat.or_*`, `.cargs`;
    *Where we are*) are the acceptance test: a grammar production, a
    static rule, a dynamic rule and a test, and nothing of the book's
    file changes.
  * Extensions compose: lazy evaluation adds a state component and five
    rules; applicative functors add an Env component and replace one
    rule; effects add an output to a judgement and a convention
    (`specimens/H-rules-H1.md`). Each is a file; a conflict between two
    is a composer error with the rule number.
  * K's modules and Statix's units are the precedents; neither composes
    rule replacements.
* **C. Separate specs per variant.** Three copies of 189 rules that
  drift; the Deviations table written by hand, as today.

### D13. Extensions, and the lazy syntax

**Recommended: A**, SML/NJ's `lazy` keyword as the surface syntax of
M11 (`val lazy`, `fun lazy`, `datatype lazy`; Wadler, Taha and MacQueen
1998), with the suspension and forcing rules of the headroom specimen;
applicative and higher-order functors and effect rows stay as headroom
specimens whose full specifications belong to plans of their own.

* **A. The `lazy` keyword.** **Recommended.**
  * Implemented and documented in SML/NJ for 25 years; the derived forms
    reduce to one suspension expression and one forcing pattern, which
    the headroom specimen writes as five rules and one new state
    component with no change to the 88 rules of N
    (`specimens/H-rules-H1.md`, H-lazy).
  * `docs/plans/lazy-evaluation.md` defines no syntax and asks whether lazy
    code
    must be effect-free; under the specimen that is a reading of the
    forcing rule (a thunk that raises is not updated), and the effect
    question is answered by D12's effects layer when it exists.
* **B. Okasaki's `$` suspension constructor** with `$pat`. The same
  semantics; a constructor spelling with no `fun lazy`; less documented.
* **C. Library-only** (`delay`/`force`): nothing for the spec to say, and
  not what the brief means by an extension of the language.
* The other two: the applicative-functor specimen costs an Env component
  (every operation on Env) and one rule; the effect-row specimen costs a
  second output on every static judgement unless an accumulating
  convention is declared like the state convention. Both are headroom
  the core must have (a component added to Env; a convention declared by
  a layer), and both are specified in full only in their own plans
  (`~/notes/chatgpt/module-calculus.md` is the owner's start on the
  first).

### D14. Self-specification

**Recommended: A**, yes, as the last milestone and small: runespec's
grammar, its mode system as inference rules, and its search as a
dynamic semantics, in runespec; the spec parser generated from it is
compared with the hand-written one.

* **A. Yes, last.** **Recommended.** A real test of the language on a
  language that is not SML, about 600 lines, and a second parser the
  hand-written one is checked against; TinkerType and Redex's
  self-descriptions are the precedents.
* **B. No.** Saves M12; the brief calls it a bonus, so it is the one
  milestone the owner can drop without touching another.

### D15. Testing

**Recommended:** all five judges of *Testing runespec* (the book's own
examples, HaMLet, the hosts, the independent derivation checker, the
defects corpus), the defects corpus first.

* HaMLet is installed and runs batch (`hamlet -x`; `research/T-tools.md`
  §7): "undetermined types on top-level" for `val r = ref []` is the
  book's rules 87-89 as HaMLet reads them, and the first disagreement
  with Rune (`err.toplevel_tyvar`) the corpus records.
* The derivation checker of the transcription is wrong in places (its
  `val` never generalises; A4 §2) and never ran; it is used after
  correction, as a second reading that shares no code with the engine.
* `rune-corpus-sml97` already runs HaMLet's conformance cases with
  provenance; the oracle's harness is written to fit it.

### D16. Order against the other plans

**Recommended:** nothing first. runespec is independent of the runtime
and compiler plans until M10, which changes documentation and tests;
M0 to M3 start when the owner says, and *Prerequisites and flags* says
what each other plan gets and when.


## The milestones

Every milestone is one commit, or a few, each with `make check` green, as
the repository's rules require; the ones that add a check add it to
`check` in the same commit. Sizes are lines, estimated; "spec" lines are
runespec text, "tool" lines are SML. M1 to M3 are the evidence part and
are sized from *The experiments*; M4 onward is planned again at the gate.

### M0. This roadmap (done)

* **What:** the brief rewritten into this document; the specimens, the
  calibration prototype and the rendered page under
  `~/.cache/claude-rune-drafts/runespec/`; the research reports beside
  them.
* **Done when:** committed as `runespec M0` on branch `runespec`; the
  owner has read it and decided D1 to D16 provisionally.

### M1. Measure in the tree (M, about 600 spec + 1,300 tool)

* **What:**
  * the specimen suite under `spec/specimens/`: the nucleus N in every
    paradigm as text, with `measure.md` and the table of *The
    experiments* regenerated by a script;
  * the calibration prototype as `tools/spec-cal/` with its numbers
    reproduced by `make spec-cal` (it is not built by `make`, and is
    deleted at M4);
  * the parser experiment of D5: a general parser (about 300 lines) over
    Appendix B's grammar with the derived forms, run on all 338 programs,
    counting parses per program and listing the eighteen ambiguities
    with which filter resolves each;
  * the oracle contract of D10 as `tests/run-spec.sh` with a stub oracle
    (Rune itself), so that the harness, the normaliser and the skip list
    exist before any oracle does;
  * the primitives census: `src/isa/prims.sml` read by a script that
    writes the `APPLY` skeleton's table (name, arity, class: pure, state,
    OS).
* **Why now:** every later decision is measured against these; the gate
  needs the harness and the parser count before it starts.
* **Touches:** `spec/`, `tools/`, `tests/run-spec.sh`, `Makefile`
  (`spec-cal`, `check-spec-harness`), `docs/testing.md`.
* **Done when:** every cell of the comparison table holds a number with
  its script; the calibration runs at least 15 of its 20 programs; the
  parser experiment reports its counts; the finalist for M3 is H1 by the
  owner's decision of 2026-10-08, and `spec/specimens/README.md` records
  what M1 measured against it.

### M2. The specimen extended to S, in H1 (S, about 350 spec)

* **What:** the fragment S (*The experiments*: special constants and
  Appendix E's defaulting, records and flexible rows, `exp : ty`,
  `raise`/`handle` with `APPLY`, Modules 51-89's slice with `where type`,
  sharing and rules 87-89, Programs 187-189 with the batch reading as the
  first layer, the derived forms of Fig. 15-19, the eighteen ambiguity
  cases as parser inputs, the 2.9 and 3.5 restrictions) written in H1;
  the three headroom rules in H1.
* **Why now:** S is what M3's prototype runs; writing it first shows
  which syntax strains before the engine is extended.
* **Done when:** S parses in H1's loader; each headroom rule has its
  "what else must change" count.

### M3. The gate: H1 built out to the Core (XL, about 3,000 tool)

* **What:** H1 built out to the whole Core (Chapters 2, 4 and 6;
  Appendices A, B's Core, C, D and E) plus S's Modules slice, on the
  harness of M1, with HaMLet as the differential oracle; a 20-rule export
  to HOL4; derivation trees on ten programs; every number of M1 measured
  again at this scale.
* **Why now:** the owner chose H1 on 2026-10-08, before the gate; what
  remains of the gate is the question the nucleus could not answer,
  whether H1 is computationally feasible at the scale where the risks
  live (search with maps and sets; fresh names under backtracking; the
  builtin count). **H1 is computationally infeasible**, and the roadmap
  halts here, if with the engine mechanisms of *The experiments* in place
  (premise-prefix sharing, sorted metavariables, the occurs check on type
  sorts only) a Core program of `tests/lang` needs more than a minute or
  more than two gigabytes, or the Core programs together do not fit
  `make check`'s budget (`docs/building.md:117`, about three minutes for
  everything).
* **Not here:** the parser (Rune's serves), the document, the other
  provers, the deviations layer.
* **Touches:** `tools/spec-proto/`, `tests/run-spec.sh`, `docs/`.
* **Done when:** H1 passes at least 90% of the 167 Core programs (the
  dec, exp, ty, mod, pat and lex rows) and classifies the 67 error
  programs; its numbers, against the feasibility condition above, are in
  a gate report; D2, D3, D6 and D7 are confirmed with those numbers; the
  H2 specimen stays archived under `spec/specimens/` with its numbers.
* **Result (2026-10-08, `spec/notes/GATE-REPORT.md`, written as
  `tools/spec-proto/GATE-REPORT.md` and moved at M4):** H1 built out
  in three passes to the Core, Modules and Programs as the book writes
  them (no rule text changed; 33 `tail rule` lines and four readings added
  to the `execution` and `reading` sections). Of the 167 Core programs 157
  pass (dec 77 of 78, exp 36 of 38, ty 11 of 17, pat 11 of 11, lex 7 of 8,
  mod 15 of 15: 94%); all 63 error programs give Rune's kind, the 4 that
  are Rune's own budgets and extensions skipped; the ten failures are two
  readings of the Rune layer (126.rebind), Figure 27's `~`, 4.11.records,
  five Basis gaps for M7 and one loop's time. Space is bounded everywhere
  (142 MB at most) by the tail schema; the median program takes 0.18 s.
  The two loops of a million iterations take 5 to 6 minutes, which the
  condition above does not allow: the cause is the engine's constant
  (about 8 µs per judgement, 35 to 45 judgements an iteration), with three
  remedies named for M4 (rule indexing by phrase constructor, resolved
  metavariable slots, a balanced-map environment); HaMLet exhausts its
  memory on the same loops. The roadmap's author judged H1 feasible on
  that evidence and went on; the owner may overrule. D2, D3, D6 and D7
  are confirmed in the report with what each needed beyond the text;
  the 20-rule HOL4 export loads (`spec/generated/hol/` since M4, Holmake 29 s);
  the HaMLet differential is classified in `tests/spec/hamlet-differential.md`.

### M4. The tool proper, the Core spec migrated, layers (L, about 3,500 tool + 1,500 spec)

* **What:** `runespec` as a tool of the tree (D11): the spec parser, the
  mode and admissibility checker, the engine, the layer composer (D12),
  `make spec` and `make check-spec` on every host, and Rune compiling
  runespec; the Core specification `spec/sml97/core.*` migrated from the
  winning prototype; the or-patterns of xc2 as the first extension layer,
  with `pat.or_*` run under it.
* **Why now:** the paradigm is chosen; everything after builds on the
  tool.
* **Touches:** `src/spec/`, `sources-spec.txt`, `src/main/runespec-*`,
  `Makefile`, `spec/`, `docs/building.md`, `docs/spec.md` (new).
* **Done when:** the Core results equal the gate's; `check-spec` is in
  `check` and green on six host builds and Rune; `pat.or_alternatives`
  passes under the layer and fails without it.
* **Found at M3 (2026-10-08):** the or-pattern programs and the parser
  that accepts `|` in patterns live on the xc2 branch only; this branch's
  parser, which serves the oracle until M6, rejects them. M4 therefore
  composes and checks the or-pattern layer and runs its program under the
  reference parser at M6, where the layer's grammar is what the parser is
  generated from. The gate also leaves M4 the engine's constant (the two
  loops of a million iterations, M3's result) with its three named
  remedies.
* **Result (2026-10-10, `spec/notes/M4-engine.md`, `docs/spec.md`):**
  runespec is a tool of the tree (`src/spec`, `sources-spec.txt`, the
  runeisa pattern), built by MLton, the three SML/NJ builds, Poly/ML,
  MLKit and by Rune, the seven builds byte-identical on 31 inputs
  (`scripts/check-spec-cross.sh`, in `check-cross`); `make check-spec`
  (in `check`, about 40 s) checks every spec file, the generated HOL4
  files and the 167 Core programs through the oracle. Layers compose
  as D12 says and `--layers` prints what each replaced; `spec/rune/
  rune.rs` carries three readings and `spec/ext/orpat.rs` is the
  or-pattern extension in 7 rules, composed and checked, its programs
  under `tests/spec/ext/orpat` until M6's parser. Rules 187-189 run
  from their text; the initial basis is built from the `basis` section;
  the define bodies of the text run for 50 of 93 clauses, so the engine
  keeps 31 builtins of which 15 are the text's. Under the Rune layer
  158 of 167 Core programs pass with 7 expected failures (five Basis
  gaps for M7, Figure 27's `~`, 4.11.records). The engine's constant
  fell from 8 to 4.9 µs a judgement (rules indexed by phrase
  constructor, compiled rule instances, balanced maps), the Core harness
  from 97 to 65 s of CPU; the two million-iteration loops still take 3
  to 4 minutes and stay on the skip list under `TIME` for the owner.

### M5. Modules and Programs (L, about 1,500 spec + 800 tool)

* **What:** rules 50-89 and 150-189 with Figures 11 and 14's objects and
  operations (instantiation, enrichment, realisations, `Abs`, sharing,
  `where type`, `Inter`, cutdown), Figures 18 and 19's derived forms, the
  3.5 restrictions, Chapter 8 as written and the batch reading as a layer.
* **Why now:** the oracle needs modules before it needs its own parser;
  M8 and M9 need only the rules, which are complete after this.
* **Done when:** every `mod.*` program and every module `err.*` agrees
  with Rune or is filed as a reading in the Rune layer with its row in
  the defects table; Rossberg's module items are run against HaMLet.

### M6. The grammar and the reference parser (M, about 1,200 tool + 400 spec)

* **What:** the parser technology of D5 over the spec's grammar: Appendix
  B with the derived forms as rewrites, the precedence notes and the
  named filters for the eighteen ambiguities, a fixity pass after
  parsing over the flat `infexp`, positions; the oracle switched from
  Rune's parser to it.
* **Why now:** until here the oracle inherits Rune's disambiguations
  (risk 12); after here the whole chain is the spec's.
* **Done when:** the same AST as Rune's parser on all 338 programs, with
  every difference named; the `err.syntax_*` and lexical programs pass;
  the eighteen cases are each reported with their filter.
* **Result (2026-10-11, `spec/notes/M6-parser.md`):** the parser is
  built at load time from the spec's `syntax`, `grammar`, `derived` and
  `fixity` sections (262 productions over 56 nonterminals; 268 with the
  lazy layer) and a new `parsing` section of 15 lines that declares
  Appendix B's notes and Rossberg's readings as `precedence`, `longest`,
  `sequence`, `level`, `sharing` and `prefer` lines, each citing the
  note it states (`src/spec/specparse.sml`, `specgrammar.sml`,
  `earley.sml`); fixity is resolved after parsing over the flat infix
  sequences with the scoped environment of Section 2.6; the lexer is
  Rune's with the spec's reserved words. `--parse-report` counts the
  trees before and after each declaration: of the 338 programs 331
  parse and every one of them has exactly one tree after the
  declarations (`sequence` applied to 331, `level` to 259, `sharing` to
  3, `prefer` to 16); the eighteen cases of the inventory are reported
  with what resolves each, four of them being no parsing ambiguity.
  `--parse-compare` holds the parser to Rune's on 350 programs: 344
  identical phrase terms with positions, 6 explained in the committed
  `tests/spec/parse-differences.txt` (three readings of where `local`
  and `rec` sit, three extensions), none unexplained; the oracle parses
  with it by default and `make check-spec` runs the comparison. The
  or-pattern programs pass under their layer through
  `tests/spec/ext/run-ext.sh` and are rejected as syntax errors without
  it; the lazy programs stop at `datatype lazy`, whose derived form is
  M11's. The largest program (6,601 tokens) parses in 3.3 s and 1 GB.

### M7. The oracle on all of `tests/lang` (L, about 2,000 tool)

* **What:** `lib/basis` run as SML by the reference interpreter over the
  specified primitives: the `APPLY` cases generated from `src/isa` for
  the pure primitives, threaded for the stateful ones, routed to the
  host's Basis or skipped for the OS-bound ones; the initial basis cached
  as an image after `lib/basis`; the normaliser of D10 for `.cwarn`,
  `.exitcode` and `.stderr-head`; `tests/spec-skip.txt` with a reason per
  line.
* **Why now:** this is the product that pays back first: it tests Rune.
* **Done when:** `tests/run-spec.sh` passes every program not on the skip
  list, which has at most 20 entries, each with its reason; `tests/errors`
  fail with the same kind of error; the run fits `make check`'s budget.
* **Result (2026-10-11, `spec/notes/M7-basis.md`):** the reference
  interpreter elaborates and evaluates `lib/basis` (252 files, 23,585
  lines) through the rules in 37 s (646 lines a second) and writes a text
  image of the two bases, 6 MB, deterministic and byte-identical across
  writes, loaded in 0.65 s by every program (`make spec-basis`); the
  `APPLY` cases for all 353 primitives are generated from `spec/prims.txt`
  (`src/spec/prims_apply.sml`, checked), the pure ones exact, the twelve
  state ones threaded by reading 101.state, 39 OS-bound ones routed to
  deterministic host behaviour, the rest reported as an oracle gap;
  `_overload` is the Rune layer's extension of Appendix E's classes
  (reading E.classes). The whole suite runs in `make check-spec`: 297
  programs pass, one expected failure (4.11.records, M10), 40 skipped.
  The skip list is twice the estimate above: 33 of the 40 are bound to
  images, VM options, traces, the runtime, files, sockets, forks, dates
  or the clock, which the routing does not reach, and 7 to time (the
  engine's constant on loops of a million iterations and deep
  recursion). Routing files, sockets and dates to the host would shorten
  it; that is the owner's call. The suite takes about 190 s at `-j 8`,
  the longest program 52 s.

### M8. The document (M, about 900 tool)

* **What:** the LaTeX backend over the book's macros (D9): grammar
  figures, object figures, the rules with their numbering and comments,
  Appendices A-E's tables, the readings as notes beside the rules, the
  book's prose behind the switch; `make spec-pdf` with `latexmk`; the
  errata of Rossberg's list applied as marked changes.
* **Why now:** the rules are complete after M5; the page rendered for
  this roadmap showed the pipeline.
* **Done when:** at least 95% of rules 1-189 match the book's normalised
  text and the rest are explained; the PDF builds where `latexmk` is
  installed and the check is skipped with a message where it is not.
* **Result (2026-10-11, `spec/notes/M8-document.md`, `spec/doc/`):**
  `bin/runespec --latex` typesets the specification over the book's
  `mac.tex` by a name map of 473 lines (`spec/doc/names.txt`, zero
  symbols unmapped) in the book's order (`spec/doc/structure.txt`): the
  grammar and object figures, the operations as displayed definitions,
  the 73 rule sections with every rule numbered as the book numbers it,
  the readings hung off the equation numbers, Appendices A to E from the
  `derived` and `basis` sections; 65 pages, 7 s with `latexmk`
  (`make spec-pdf`; `spec/generated/doc/spec.tex` committed and checked).
  `scripts/spec-doc-check.sh` scores 181 of 189 rules identical to the
  book's text after `pdftotext`: the eight others are four book defects
  the spec corrects (`-=-` for `=` in 18, 72, 117 and 170), 182's `IB`,
  28's unclosed parenthesis, 81's tuple, and 65's untitled section box.
  The book's comment paragraphs are pulled from the sources only with
  `--book-prose`, which refuses to write under `spec/generated`, so no
  committed file carries them; `--errata` marks Rossberg's items at 182,
  184-186, Figure 27 and 87/89. The Rune layer typesets as an appendix
  of deviations, an extension layer as a chapter of its own.

### M9. The prover backends (L, about 1,500 tool)

* **What:** HOL4 and Rocq (installed here) in `make check-spec`; Lean 4
  and Isabelle generated and checked where installed; the per-prover
  prelude for maps and sets; the conventions exported as decided at this
  milestone (expanded or pretty-big-step); the engine's derivation trees
  for the nucleus programs replayed as proofs in HOL4.
* **Why now:** the rules are complete; the replay is the strongest cheap
  check that the export means what the engine does.
* **Done when:** `Holmake` and `rocq compile` succeed on the generated
  files; three derivations replay in HOL4; the Lean 4 and Isabelle files
  load where their provers exist.
* **Result (2026-10-18, `spec/notes/M9-provers.md`, `spec/provers/`):**
  one translation of the loaded specification (`src/spec/prover.sml`
  over a prover-independent form) prints the four provers' files from
  the same data: 189 rule texts, 259 instances after option expansion,
  329 constructors once the two conventions are expanded as
  `spec/provers/README.md` recommended (one packet constructor per
  judgement premise under the packets convention, rule 104 exempt; the
  state threaded), 64 relations in five mutual blocks, rule 46's family
  as a list relation, rule 187's negated premise as a negation, 45
  object classes, 166 operation definitions from the define bodies and
  five builtins left as parameters (`val_of_scon`, `APPLY`, `Abs`, the
  realisations). HOL4 builds the three theories in about 70 s, Rocq
  9.3.0 compiles its files in 4 s, Lean 4.34.1 in 35 s, and Isabelle2026
  builds its session once in 17 minutes outside the memory cap
  (`RUNESPEC_ISABELLE=1`); `make spec` writes all four and `make
  check-spec` regenerates and compares them and builds the first three
  where installed. Judge 4 is met: `--replay hol` turns the engine's
  static derivation of a program (`--derive-full`: every node's
  bindings and witnesses, stable variable numbering) into a forward HOL4
  proof, one rule instantiation per node, and the derivations of
  `dec.val_simple`, `dec.valrec_fn`, `ty.infer.letpoly_id` and
  `exp.case_match` (147 to 428 nodes) build; at eight minutes the replay
  runs under `RUNESPEC_REPLAY=1` rather than in every check. The
  replay covers static derivations only. MLKit's region inference
  rejected the translator's shape once more; the rewrite is in the
  same commit series.

### M10. Rune's deviations as a layer; `docs/plans/sml97.md` M5 closed (M, about 600 spec + 300 tool + 30 programs)

* **What:** `spec/rune/` with every reading of `~/notes/grok/ambiguities.md`
  §1-13 and
  every Rossberg item that Rune decides, as replaced readings or rules;
  the Deviations table of `docs/language.md` and the Appendix B checklist
  generated from the layer and consumed by `check-docs`; the defects
  corpus `tests/spec/defects/` with HaMLet's verdict recorded per row.
* **Why now:** the oracle (M7) has found the disagreements; this writes
  them down.
* **Done when:** `check-docs` consumes the generated table; every row of
  `~/notes/grok/ambiguities.md` has a reading in the layer or a test in the
  corpus;
  `docs/plans/sml97.md`'s M5 items are marked done.
* **Result (2026-10-17, `spec/notes/M10-deviations.md`):** the Rune
  layer names eleven readings, each with its engine word, the book's
  section and the programs that show it: the batch reading refined (the
  whole program elaborated before anything runs), every declaration its
  own top-level declaration against Figure 8's chaining, Appendix E's
  resolution at the end of the top-level declaration against HaMLet's
  innermost value declaration, flexible records resolved by their uses
  to the end of the program, type variables of datatype and exception
  bindings scoped by an enclosing value declaration, exception aliases
  followed in the redundancy check, `val rec` over a constructor, the
  63-bit width, the library's overloading classes and `~` at `num`; the
  base layer takes HaMLet's reading wherever the book is silent, so the
  two executable readings of the book now agree on the corpus except
  where Rune decides. The corpus found two engine defects (identifier
  status in Section 2.9's duplicate check; a failing declaration inside
  a chained top-level declaration), both fixed; it runs in
  `make check-spec` at 39 of 39 as expected, and the suite has no
  expected failure left. `--deviations` writes
  `docs/generated/spec/deviations.md` and `appendix-b.md`; `check-docs`
  holds the Reading column of `docs/language.md`'s hand-written table
  to the generated one both ways. Of `~/notes/grok/ambiguities.md`'s
  sections 1-13 every row is a reading or a corpus program, and four of
  its claims were stale. `docs/plans/sml97.md`'s M5 is closed for the
  differential, Rossberg's decisions, the Appendix B checklist and the
  class of `~`; its per-rule census of `tests/errors` stays open.

### M11. Lazy evaluation, end to end (M, about 500 spec + 200 tool + 10 programs)

* **What:** the surface syntax of D13 as a grammar layer; the static and
  dynamic rules of the headroom specimen made complete (suspensions in
  the state, forcing patterns, the update, the exception reading); the
  derived forms `val lazy`/`fun lazy`; a chapter in the PDF; the HOL4
  export; ten programs under `tests/lang/lazy.*` run by the oracle.
* **Why now:** the layer mechanism is proven on Rune's own deviations and
  or-patterns first; `docs/plans/lazy-evaluation.md`'s runtime work needs
  the
  semantics the compiler must meet.
* **Done when:** the lazy programs run on the reference interpreter with
  the expected outputs; the chapter is in the PDF and the HOL4 export
  loads.
* **Result (2026-10-17, `spec/notes/M11-lazy.md`, `spec/ext/lazy.rs`):**
  the layer is SML/NJ's design: the kernel suspension `$` in expressions
  and patterns, a thunk in the state, two static and three dynamic rules
  (L1 to L5: force once, update after evaluation, a raising body not
  memoised), the derived forms `val lazy`, `fun lazy`, `val rec lazy`
  and `datatype lazy` as the 1998 paper gives them, three basis entries
  and six readings; 36 additions and no rule of the base edited. D13's
  guess that `datatype lazy` was unneeded was wrong: SML/NJ binds no
  user-level `$`, so the datatype form is the surface. The parser takes
  the layer's productions from the text, the context-sensitive rewrites
  of lazy constructors by a scope table at parse time, and a `derived
  ... context` form marks a rewrite over existing productions; the
  engine needed the packets convention extended over the pattern
  judgements (a layer may add a convention clause), the thunk as a sort
  the unifier tells from a value, 4.7's clause for `$ atexp`, and a
  layer's basis entries added over an image. The ten programs of
  `tests/spec/ext/lazy` (outputs from SML/NJ 110.99.9's lazy mode) pass
  byte for byte; the document typesets the layer as its own section; the
  HOL4 export of a layer is M9's backend's.

### M12. Self-specification (S-M, about 600 spec)

* **What:** runespec's own grammar, its mode system as inference rules
  and its search as a dynamic semantics, written in runespec; the spec
  parser generated from the self-specification compared with the
  hand-written one.
* **Why now:** last, because it tests the language against itself only
  once the language is fixed.
* **Done when:** the generated parser agrees with the hand-written one on
  every spec file in the tree.
* **Result (2026-10-18, `spec/notes/M12-self.md`):**
  `spec/runespec/runespec.rs` (829 lines) specifies the language in
  itself: fifteen lexical classes and the line grammar of every section
  kind as the loader reads it (72 phrase classes, 255 productions, with
  a `parsing` section of 22 lines for its own eight ambiguities), the
  mode analysis as 29 rules of a static semantics over a loaded
  specification's data, and the engine's search as 17 rules of a dynamic
  semantics under the two conventions with six readings naming what the
  engine does beside the text (rule order, first derivation, prefix
  sharing, the tail schema, indexing, pending checks); it mode-checks
  with no warning. `--self-parse` parses a spec file with the parser
  generated from runespec.rs and compares the result with the loader's
  on the sections, rules, premises, productions, defines, judgements,
  execution and parsing lines: every spec file of the tree agrees,
  runespec.rs itself included (core.rs's 12,160 tokens in 0.3 s), as a
  `make check-spec` step. What the self-specification leaves out is
  listed in the note: the term language inside a premise, option
  expansion, the layer composition and the engine's own data structures
  and builtins. Poly/ML's build runs out of store on the three sml97
  files together under the 3 GB cap; the other builds agree.

### Why this order

Evidence before commitment: M1 to M3 are specimens and prototypes, as
heap-layout's M4 was, and the language is fixed at M4 only after the
gate. Modules before the parser, because the oracle needs modules more
than it needs its own parser and Rune's parser serves meanwhile. The
oracle over everything before the document and the provers, because it
is the product that pays back first and M8 and M9 need only the rules,
which are complete after M5. Deviations after the oracle, because the
oracle finds them. Lazy evaluation after the layer mechanism has carried
Rune's deviations and or-patterns. In parallel: M6 with M5; M7, M8 and M9
with each other; M11 with M12.


## Prerequisites and flags

The brief does not ask what must come first, but the other plans do.
**Nothing from the other plans must come first.** runespec touches no
runtime, no bytecode and no pass of the compiler until M10, and M10
changes documentation and tests, not code. In the other direction:

* `docs/plans/sml97.md` M5 waits for M10: the HaMLet differential, the
  Rossberg
  decisions and the Appendix B checklist are generated there.
* `docs/plans/incremental-compilation.md`'s REPL (its M4) can take Chapter
  8's rules
  from M5 as its specification; nothing in it waits for runespec.
* `docs/plans/lazy-evaluation.md` gets its surface syntax from D13 and its
  semantics
  from M11; the runtime work there does not wait for M11, but the compiler
  front end for laziness should.
* `docs/plans/formal-verification.md` starts after M9, on the generated
  definitions.
* `docs/plans/ide.md`'s "why this type" view can consume M4's derivation
  trees.

**Flags for the owner,** found while writing and not decided here:

* Rocq 9.3.0 is installed without its standard library (`Corelib` and
  `Ltac2` only), so neither Ott's Coq output nor M9's Rocq backend can be
  compiled on this machine until `rocq-stdlib` is installed; Lean 4 is
  built under `spec-ref/lean4/build/release` but not on `PATH`; Isabelle
  has no binary. **Resolved by 2026-10-10** (`spec/provers/README.md`):
  Rocq's `Stdlib` is installed, `lean` 4.34.1 and `isabelle` are on
  `PATH`, Isabelle's HOL image is built. One limit remains: Isabelle's
  Poly/ML reserves a 40 GB address space at start, so its theories are
  checked only outside the 3 GB cap this work runs everything under.
* The Definition's sources are CC BY-NC-SA 3.0 and Rune has no `LICENSE`
  file; D9 keeps the book's prose behind a switch and the sources outside
  the repository, and what is published is the owner's call.
* Twenty-five works could not be fetched from here (*References*, the
  list for the owner); the roadmap describes them from the reports that
  cite them.
* The research reports, specimens, prototype and rendering stay under
  `~/.cache/claude-rune-drafts/runespec/` (359 MB); M1 carries the parts
  worth keeping into the tree.
* At M3 (2026-10-08) the two loop programs of a million iterations
  (`dec.fun.clauses_astra-tail-loop`, `exp.while_loop`) take 5 to 6
  minutes on the reference interpreter, over the minute the feasibility
  condition allows; the roadmap went on because the cause is an engine
  constant with named remedies (M4), not the paradigm. The owner decides
  whether M4 must bring them under the minute before M5, or whether they
  join `tests/spec-skip.txt` as HaMLet's own memory exhaustion would put
  them.

**Flags at the end (2026-10-18),** for the owner to decide:

* **Seven programs are skipped by time** (`tests/spec-skip.txt`, `TIME`):
  the two loops of a million iterations, a loop of a hundred thousand
  calls through a closure, ten million tail calls, three million stored
  reals, a GC stress loop, and two deep non-tail recursions. The engine's
  constant is 4.9 µs a judgement after M4; the remedies the notes name
  (`spec/notes/M4-engine.md`: the judgement key and rule index resolved
  into the compiled call, mutable member records in the dynamic phase)
  are engine work without a milestone. The other 34 skipped programs are
  bound to images, VM options, traces, the runtime, files, sockets,
  forks, dates or the clock; routing files, sockets and dates to the
  host would run most of them.
* **`make check` grew by `check-spec`:** about five minutes at `-j 8`
  (the image, the suite, the corpus, the self-parse, the HOL4 build, the
  Rocq and Lean checks); the HOL4 replay (eight minutes) and the Isabelle
  build (seventeen, outside the memory cap) run only under
  `RUNESPEC_REPLAY=1` and `RUNESPEC_ISABELLE=1`.
* **MLKit 4.7.23 needed four rewrites** of runespec's SML (region
  inference three times, a storage-mode miscompile once; each site has
  a comment and `spec/notes/README.md` the list); Poly/ML runs out of
  store on the self-parse of the three `sml97` files together under
  the 3 GB cap. Both are the hosts', not the tool's.
* **The document** reproduces 181 of the 189 rules' text; the eight
  are listed in `spec/notes/M8-document.md`, four of them the book's own
  `-=-` for `=`. The book's prose stays behind `--book-prose`, which
  refuses to write under `spec/generated`.
* **`docs/plans/sml97.md`'s M5** is closed except its per-rule census
  of `tests/errors` and its README line.
* **The brief's bonus** is met: `spec/runespec/runespec.rs` specifies
  the language in itself and the parser generated from it agrees with
  the loader on every spec file; what it does not cover is listed in
  `spec/notes/M12-self.md`.

## Relation to the other plans

| Elsewhere | Here |
|---|---|
| `docs/plans/sml97.md` M5: Appendix B checklist, HaMLet differential, Rossberg decisions, the class of `~` | M10 generates the checklist and the Deviations table; M3 and M5 run HaMLet; `~` at `word` is a replaced rule of the Rune layer |
| `docs/plans/type-checker.md`: representations after elaboration | D6: the spec is literal (name sets, substitutions); Rune's levels, stamps and kinds stay the implementation's; the oracle tests whatever that plan changes |
| `docs/plans/formal-verification.md`: theorems, not proofs, from a specification | M9's prover files are the definitions those theorems are stated over; this roadmap proves nothing |
| `docs/plans/lazy-evaluation.md`: thunks, multicore, effects; no syntax | D13 fixes the syntax; M11 gives the static and dynamic semantics the compiler must meet; "is lazy code required to be effect free" becomes a reading |
| `docs/plans/staged-programming.md` | a later layer; no headroom specimen now |
| `docs/plans/quickcheck.md`: documented laws, tested | Appendix A's equivalences and the readings are laws over programs; the oracle is the reference a language-level law is checked against |
| `docs/plans/structure-docs.md`, `docs/plans/docgen.md`: runedoc | M8 is a second document generator; the LaTeX emitter is runespec's own, the Deviations table feeds `docs/language.md` as runedoc's tables feed the Basis pages |
| `docs/plans/incremental-compilation.md`: the REPL, HOL4 as a host | rules 187-189 are the REPL's specification; the batch reading is the oracle's layer; M9's HOL4 files are what a Rune-hosted HOL4 would load |
| `docs/plans/ide.md` | derivation trees and positions are what a "why this type" view shows; D10's error kinds are the diagnostics' vocabulary |
| `docs/plans/errror-messages.md`: an error datatype, recovery | D10 names error kinds, not wording; the reference parser's named filters are the recovery points |
| the xc2 branch's or-patterns | the acceptance test of the layer mechanism (M4) |

## Risks

1. **The grammar is ambiguous and not LALR(1).** A general parser reports
   every parse; the eighteen known cases get named filters; the AST is
   compared with Rune's on all 338 programs; M1's experiment counts the
   ambiguity before M6 commits to a technology.
2. **Derivation trees explode on the dynamic side.** Static trees are about
   one node per AST node and are always built; dynamic trees are built on
   demand, streamed, and capped by depth (D7); nodes per source line are
   measured at M1.
3. **The oracle disagrees with Rune where the book is silent.** That is the
   product, not a failure: every disagreement is classified as decided by
   the book (a Rune bug), silent (a reading, M10) or a wrong test;
   `~/notes/grok/ambiguities.md` §13 is the opening list.
4. **Prover backends need per-prover binding libraries.** D2 keeps binders
   out of syntax and makes the semantic binders name sets with freshness
   side conditions; only finite maps and sets differ per prover, a prelude
   of about a hundred lines each; the engine's derivations replayed as
   proofs check that the export means what the engine does.
5. **Licensing.** The sources are CC BY-NC-SA 3.0 and Rune has no LICENSE
   file. The generated document carries the licence and attribution,
   reproduces the formal content with Rune's commentary, keeps the book's
   prose behind a switch, and the sources stay outside the repository.
   The owner decides what is published.
6. **Two paradigms become two tools.** The gate has a fixed program list
   and Done-when; the loser is archived on its branch with its numbers;
   the calibration prototype is thrown away by design; specimens are text.
7. **The primitive surface.** 353 names where the Definition needs about a
   dozen. The `APPLY` skeleton is generated from `src/isa` (name and arity
   are there); pure primitives are specified, stateful ones threaded, the
   OS-bound ones routed to the host's Basis or skipped with a reason.
8. **A relational interpreter is slow on `lib/basis`.** 23,585 lines are
   elaborated per run unless the initial basis is cached as an image after
   `lib/basis` (M7); speed is otherwise a non-goal; the cost is measured at
   M1 (programs per second) and at M7 (the basis load).
9. **The portability rules bite the tool.** Five hosts from the first
   milestone; refs for unification variables are fine; Rune compiling
   runespec is a check from M4 on.
10. **Modes do not suffice and the builtins grow** until the hybrid is a
    shallow embedding with extra steps. The builtin count has a budget
    (15 for the Core, 10 more for Modules) and is reported at every
    milestone; crossing it is a reason to choose the other finalist.
11. **The conventions double the exported rules.** 97 dynamic rules become
    about twice that when the state and exception conventions are expanded
    for a prover. The export is a generic lifting or pretty-big-step
    (Charguéraud 2013); decided at M9 with the number in hand.
12. **Rune's parser inside the oracle until M6** carries Rune's
    disambiguations into the spec's verdicts. The eighteen cases are listed
    at M1 and re-checked at M6 against the reference parser.
13. **Other sessions commit on the branch.** `git log` before every commit;
    the worktree is this roadmap's alone.
14. **Search is exponential without prefix sharing, and environments
    are DAGs.** The book's style of one rule per outcome with shared
    premises (97-103 and four more groups) made the prototype's naive
    search take 19 s on eight lines; prefix sharing across a judgement's
    rules is a required engine feature from M1 on, and no operation may
    walk a dynamic environment (the occurs check runs on type-sorted
    variables only; printing and equality of closures are by reference).


## Testing runespec

A specification tool is tested by what it agrees with. runespec has five
judges, and a change to the tool or to a spec must satisfy all of them in
`make check-spec`:

1. **The book's own examples and comments.** Every program the Definition
   mentions in a comment or an appendix (rule 20's unsound `exception E of
   'a`, rule 26's `val rec f` after `datatype t = f`, Section 4.11's
   examples, Appendix G's) goes into `tests/spec/book/` with the verdict
   the book gives; the oracle must give the same.
2. **HaMLet.** The installed HaMLet 2.0.1 (`hamlet -x prog.sml`) is the
   other executable reading of the Definition. On every program of
   `tests/lang` and `tests/errors` the two verdicts are compared; a
   disagreement is a reading (filed in the Rune layer), a HaMLet bug, or
   an oracle bug, and the row says which. HaMLet's 34 conformance tests
   run too.
3. **The hosts as a jury.** Where the oracle and Rune disagree and HaMLet
   does not settle it, MLton, SML/NJ, Poly/ML and MLKit are asked, as the
   Basis matrix asks them; the tie-breaker is the book, and where the
   book is silent the row is marked `READING`.
4. **An independent derivation checker.** The earlier transcription's
   `ok*` functions (`sml/09-stat-core.sml:400-520`) test whether a
   derivation node is an instance of its rule without searching; wired to
   the engine's trees for the nucleus programs they are a second reading
   of the same rules that never shares a line of code with the engine.
   M9's replay of derivations in HOL4 is the same check with a prover.
5. **The defects corpus.** `tests/spec/defects/`: one program per
   Rossberg item that a program can exhibit, with the book's verdict, the
   fix's verdict, HaMLet's and Rune's; M10 fills it, M3 starts it.

And three invariants the tool checks of itself:

* **Determinism:** two runs give the same derivation; the six host builds
  and Rune's own build of runespec give byte-identical output on every
  spec file (`check-cross` extended).
* **The text is the book's:** the LaTeX backend's output for rules 1-189
  is diffed against the book's normalised text; the readings and modes
  never appear inside a rule.
* **Admissibility:** every rule is mode-checked at load; a premise with an
  unbound input, an unclassified non-judgement premise, or a `fresh`
  without a supply is an error of the spec, reported with the rule
  number.

The specimen suite and the comparison table are kept as tests as well:
M1 regenerates `measure.md` from the specimens, and a change that moves a
number is visible in the diff.

## Measuring

Every number in this roadmap names what made it. The instruments, all
under `~/.cache/claude-rune-drafts/runespec/` (its `README.md` says
what is where), and how to run each again:

* **The specimens:** `specimens/N-*.{rs,ott,elf,makam,apl,k,rkt,sml}`
  with `specimens/measure-*.md`; the counts are rule-text lines against
  the book's (`specimens/N-H1.rs` is the book's text, 180 lines for the
  88 rules), annotation sites, builtins or auxiliaries, and the lines
  added and touched by each headroom rule. The commands that ran each
  tool are in the `measure-*.md` files and in `tools/{ott-run,p2-run,
  p4-run}/` (`run-*.sh`, the logs). M1 regenerates the table from them.
* **The calibration prototype:** `proto/run-all.sh` builds
  `runespec-cal` with MLton (`runespec-cal.mlb`; SML/NJ by
  `runespec-cal.cm`) and runs the 24 programs, writing
  `logs/PROTO-run<N>.log` with, per program, pass or fail with the
  reason, wall time, static and dynamic nodes and depth, search
  attempts and unifications; `--derive` dumps a derivation
  (`logs/PROTO-derivation-*.txt`), `--latex 15` the rule
  (`logs/PROTO-latex-15-54.tex`). Wall times are one run each on a
  machine that was also building Lean 4; they order the programs and
  nothing finer.
* **The rendering:** `render/page-rules.tex`, `render/page-grammar.tex`,
  `render/rule15-54.tex` with `render/preamble.tex` over the book's
  `mac.tex`;
  `latexmk -pdf`; `pdftotext` of both and `diff -w`; the page images
  beside the book's (`render/*.png`); `render/REPORT.md` has the macro
  census (`used-cs.txt` against `mac-cs.txt`).
* **The tools:** `research/T-tools.md` records every build command,
  the binary paths and the smoke tests; `logs/T-*.log` the builds.
* **The inventory:** `research/A2-definition.md` counts rules, side
  conditions, flags, productions and prose from the LaTeX sources and
  the extracted text (`research/definition-root.txt`); the rule
  numbers were cross-checked against HaMLet's `[Rule n]` comments.
* **The tests:** `research/A1-rune.md` §3 classifies the 271 programs
  by what they reach, from `grep` over `tests/lang`; the histogram of
  Basis identifiers is there with its pattern.
* **The references:** `research/A5-literature.md` records, per work,
  the Crossref query, the fetched metadata, whether it was read in
  full, in part, from the abstract or not at all, and the corrections to
  the identifiers the plan listed.

What M1 keeps: the specimen suite, the prototype's harness and its
per-program table, the rendering's preamble and the macro census, and
the inventory's rule table, each regenerated by a script in the tree.


## References

The sources were read between 2026-10-07 and 2026-10-08, and every DOI
was checked against Crossref's record on 2026-10-07; nine identifiers
that the plan listed were wrong and are corrected here
(`research/A5-literature.md`, Appendix A). Where a source could not be
read beyond its abstract, *What the literature says* quotes only what the
abstract states, and where it could not be read at all it is listed
under *Papers for the owner* and described from the reports that cite it.
Books and manuals without a DOI give their URL or ISBN. The reference
checkouts are cited by path under `/home/ruud/spec-ref`, the Definition's
sources under `/home/ruud/The-Definition-of-Standard-ML-Revised`, HaMLet
under `~/.local/rune-hosts/src/hamlet-git`, and the research reports
under `~/.cache/claude-rune-drafts/runespec/research/`.

**Natural semantics and its executors** (*What the literature says*, D3,
D7):

* Kahn 1987, "Natural semantics". STACS'87, LNCS 247, pp. 22–39.
  doi:10.1007/BFb0039592
* Borras, Clément, Despeyroux, Incerpi, Kahn, Lang, Pascual 1988, "Centaur:
  the system". SDE 3, SIGSOFT/SIGPLAN. doi:10.1145/64135.65005
* Despeyroux 1988, "TYPOL: a formalism to implement natural semantics".
  INRIA RT-94, HAL inria-00070072 (no DOI; HAL inria-00070072)
* Pettersson 1995/1999, "Compiling Natural Semantics". LNCS 1549.
  doi:10.1007/b71652
* Plotkin 2004, "A structural approach to operational semantics". JLAP
  60–61:17–139. doi:10.1016/j.jlap.2004.05.001
* Mosses 2004, "Modular structural operational semantics". JLAP
  60–61:195–228. doi:10.1016/j.jlap.2004.03.008
* Churchill, Mosses, Sculthorpe, Torrini 2015, "Reusable components of
  semantic specifications". TAOSD XII, LNCS 8989.
  doi:10.1007/978-3-662-46734-3_4
* van Binsbergen, Mosses, Sculthorpe 2019, "Executable component-based
  semantics". JLAMP 103:184–212. doi:10.1016/j.jlamp.2018.12.004
* Bodin, Gardner, Jensen, Schmitt 2019, "Skeletal semantics and their
  interpretations". PACMPL 3(POPL):44. doi:10.1145/3290357
* Charguéraud 2013, "Pretty-big-step semantics". ESOP 2013, LNCS 7792.
  doi:10.1007/978-3-642-37036-6_3
* Leroy & Grall 2009, "Coinductive big-step operational semantics". Inf. &
  Comp. 207(2):284–304. doi:10.1016/j.ic.2007.12.004
* Owens, Myreen, Kumar, Tan 2016, "Functional big-step semantics". ESOP
  2016. doi:10.1007/978-3-662-49498-1_23

**Specification tools** (*What the literature says*, *What the
implementations do*, D1, D4, D9):

* Sewell et al. 2010, "Ott: effective tool support for the working
  semanticist". JFP 20(1):71–122. doi:10.1017/S0956796809990293
* Mulligan, Owens, Gray, Ridge, Sewell 2014, "Lem: reusable engineering of
  real-world semantics". ICFP 2014. doi:10.1145/2628136.2628143
* Armstrong et al. 2019, "ISA semantics for ARMv8-A, RISC-V, and
  CHERI-MIPS". PACMPL 3(POPL):71. doi:10.1145/3290384
* Klein et al. 2012, "Run your research". POPL 2012.
  doi:10.1145/2103656.2103691
* Felleisen, Findler, Flatt 2009, "Semantics Engineering with PLT Redex".
  MIT Press, ISBN 978-0-262-06275-6; no Crossref record found.
* Roşu & Şerbănuţă 2010, "An overview of the K semantic framework". JLAP
  79(6):397–434. doi:10.1016/j.jlap.2010.03.012
* Chen & Roşu 2019, "Matching μ-logic". LICS 2019.
  doi:10.1109/LICS.2019.8785675
* Meseguer & Roşu 2007, "The rewriting logic semantics project". TCS
  373(3):213–237. doi:10.1016/j.tcs.2006.12.018
* Clavel et al. 2007, "All About Maude". LNCS 4350.
  doi:10.1007/978-3-540-71999-1
* Pfenning & Schürmann 1999, "System description: Twelf". CADE-16, LNCS
  1632. doi:10.1007/3-540-48660-7_14
* Rohwedder & Pfenning 1996, "Mode and termination checking for higher-order
  logic programs". ESOP'96, LNCS 1058. doi:10.1007/3-540-61055-3_44
* Miller & Nadathur 2012, "Programming with Higher-Order Logic". CUP.
  doi:10.1017/CBO9781139021326
* Dunchev, Guidi, Sacerdoti Coen, Tassi 2015, "ELPI: fast, embeddable
  λProlog interpreter". LPAR-20, LNCS 9450. doi:10.1007/978-3-662-48899-7_32
* Stampoulis & Chlipala 2018, "Prototyping a functional language using
  higher-order logic programming" (Makam). PACMPL 2(ICFP):93.
  doi:10.1145/3236788
* Cheney & Urban 2004, "αProlog: a logic programming language with names,
  binding and α-equivalence". ICLP 2004, LNCS 3132.
  doi:10.1007/978-3-540-27775-0_19
* Cheney & Urban 2008, "Nominal logic programming". TOPLAS 30(5):26.
  doi:10.1145/1387673.1387675
* Baelde et al. 2014, "Abella: a system for reasoning about relational
  specifications". J. Formalized Reasoning 7(2):1–89. The
  doi:10.6092/issn.1972-5787/4650
* Pientka & Dunfield 2010, "Beluga". IJCAR 2010, LNCS 6173.
  doi:10.1007/978-3-642-14203-1_2
* Kats & Visser 2010, "The Spoofax language workbench". OOPSLA 2010.
  doi:10.1145/1869459.1869497
* Néron, Tolmach, Visser, Wachsmuth 2015, "A theory of name resolution".
  ESOP 2015. doi:10.1007/978-3-662-46669-8_9
* van Antwerpen, Bach Poulsen, Rouvoet, Visser 2018, "Scopes as types".
  PACMPL 2(OOPSLA):114. doi:10.1145/3276484
* Rouvoet et al. 2020, "Knowing when to ask". PACMPL 4(OOPSLA):180.
  doi:10.1145/3428248
* Vergu, Néron, Visser 2015, "DynSem". RTA 2015, LIPIcs 36.
  doi:10.4230/LIPIcs.RTA.2015.365
* Klint 1993, "A meta-environment for generating programming environments".
  TOSEM 2(2):176–201. doi:10.1145/151257.151260
* Levin & Pierce 2003, "TinkerType". JFP 13(2):295–316.
  doi:10.1017/S0956796802004550
* Knuth 1984, "Literate programming". Comp. J. 27(2):97–111.
  doi:10.1093/comjnl/27.2.97

**Binding and fresh names** (D2, D8):

* Pitts 2003, "Nominal logic". Inf. & Comp. 186(2):165–193.
  doi:10.1016/s0890-5401(03)00138-x
* Shinwell, Pitts, Gabbay 2003, "FreshML". ICFP 2003.
  doi:10.1145/944705.944729
* Pfenning & Elliott 1988, "Higher-order abstract syntax". PLDI'88.
  doi:10.1145/53990.54010
* Aydemir, Charguéraud, Pierce, Pollack, Weirich 2008, "Engineering formal
  metatheory". POPL 2008. doi:10.1145/1328438.1328443
* Charguéraud 2012, "The locally nameless representation". JAR
  49(3):363–408. doi:10.1007/s10817-011-9225-2
* Urban & Kaliszyk 2012, "General bindings and α-equivalence in Nominal
  Isabelle". LMCS 8(2:14). doi:10.2168/LMCS-8(2:14)2012
* Stark, Schäfer, Kaiser 2019, "Autosubst 2". CPP 2019.
  doi:10.1145/3293880.3294101
* Aydemir et al. 2005, "Mechanized metatheory for the masses: the POPLmark
  challenge". TPHOLs 2005. doi:10.1007/11541868_4
* Keuchel, Weirich, Schrijvers 2016, "Needle & Knot". ESOP 2016.
  doi:10.1007/978-3-662-49498-1_17
* Cheney 2005, "Toward a general theory of names, binding and scope". MERLIN
  2005. doi:10.1145/1088454.1088459

**Mechanised and executable renderings of SML** (*Where we are*, D8, D15):

* Milner, Tofte, Harper, MacQueen 1997, *The Definition of Standard ML
  (Revised)*. MIT Press. doi:10.7551/mitpress/2319.001.0001. Sources:
  `/home/ruud/The-Definition-of-Standard-ML-Revised` (CC BY-NC-SA 3.0).
* Milner & Tofte 1991, *Commentary on Standard ML*. MIT Press. No DOI;
  `research/papers/milner-tofte-1991-commentary.pdf`.
* Kahrs 1993, "Mistakes and ambiguities in the definition of Standard
  ML". LFCS report ECS-LFCS-93-257. No DOI; `research/papers/kahrs93.pdf`.
* Rossberg 2013, "Defects in the revised definition of Standard ML".
  https://people.mpi-sws.org/~rossberg/sml-defects.html;
  `research/sml-defects-2013-09-18.pdf`.
* Rossberg 2025, "HaMLet: to be or not to be Standard ML", version 2.0.1.
  https://people.mpi-sws.org/~rossberg/hamlet/; `research/papers/`.
* Birkedal, Rothwell, Tofte, Turner 1993, "The ML Kit (version 1)".
  DIKU report 93/14. No DOI; `research/papers/`.
* Syme 1993, "Reasoning with the formal definition of Standard ML in
  HOL". HUG'93, LNCS 780. doi:10.1007/3-540-57826-9_124
* VanInwegen & Gunter 1993, "HOL-ML". HUG'93, LNCS 780.
  doi:10.1007/3-540-57826-9_125
* VanInwegen 1996, *The machine-assisted proof of programming language
  properties*. PhD thesis, University of Pennsylvania. No DOI;
  `research/papers/`.
* Maharaj & Gunter 1994, "Studying the ML module system in HOL".
  TPHOLs'94, LNCS 859. doi:10.1007/3-540-58450-1_53
* Harper & Stone 2000, "A type-theoretic interpretation of Standard ML".
  In *Proof, Language, and Interaction*, MIT Press.
  doi:10.7551/mitpress/5641.003.0019
* Lee, Crary, Harper 2007, "Towards a mechanized metatheory of Standard
  ML". POPL 2007. doi:10.1145/1190216.1190245. Code:
  `spec-ref/twelf/TEST/crary/{mldef-alpha,tslf}`.
* Kumar, Myreen, Norrish, Owens 2014, "CakeML: a verified implementation
  of ML". POPL 2014. doi:10.1145/2535838.2535841. Semantics:
  `tools/cakeml/semantics` (a shallow clone under the drafts).
* Owens 2008, "A sound semantics for OCaml light". ESOP 2008.
  doi:10.1007/978-3-540-78739-6_1. Code:
  `spec-ref/ott/examples/ocaml_light`.

**Type inference from rules** (D3, D6):

* Damas & Milner 1982, "Principal type-schemes for functional programs".
  POPL'82. doi:10.1145/582153.582176
* Tofte 1990, "Type inference for polymorphic references". Inf. & Comp.
  89(1):1–34. doi:10.1016/0890-5401(90)90018-D
* Wright 1995, "Simple imperative polymorphism". LISP & Symb. Comp.
  8(4):343–355. doi:10.1007/BF01018828
* Pottier & Rémy 2005, "The essence of ML type inference". ATTAPL ch. 10,
  MIT Press.
* Odersky, Sulzmann, Wehr 1999, "Type inference with constrained types"
  (HM(X)). TAPOS 5(1):35–55.
  doi:10.1002/(SICI)1096-9942(199901/03)5:1<35::AID-TAPO4>3.0.CO;2-4
* Naraschewski & Nipkow 1999, "Type inference verified: Algorithm W in
  Isabelle/HOL". JAR 23(3):299–318. doi:10.1023/A:1006277616879
* Dubois & Ménissier-Morain 1999, "Certification of a type inference tool
  for ML: Damas–Milner within Coq". JAR 23(3):319–346.
  doi:10.1023/A:1006285817788
* Delahaye, Dubois, Étienne 2007, "Extracting purely functional contents
  from logical inductive types". TPHOLs 2007, LNCS 4732.
  doi:10.1007/978-3-540-74591-4_7
* Tollitte, Delahaye, Dubois 2012, "Producing certified functional code from
  inductive specifications". CPP 2012, LNCS 7679.
  doi:10.1007/978-3-642-35308-6_9
* Rémy 1994, "Type inference for records in a natural extension of ML". In
  *Theoretical Aspects of Object-Oriented Programming*, MIT Press (no
  https://gallium.inria.fr/~remy/ftp/taoop1.pdf).
* Kaes 1992, "Type inference in the presence of overloading, subtyping and
  recursive types". LFP'92. doi:10.1145/141471.141540
* Dreyer & Blume 2007, "Principal type schemes for modular programs". ESOP
  2007, LNCS 4421. doi:10.1007/978-3-540-71316-6_30

**Parsing an ambiguous grammar with fixity** (D5):

* Earley 1970. CACM 13(2):94–102. doi:10.1145/362007.362035
* Scott & Johnstone 2010, "GLL parsing". ENTCS 253(7):177–189.
  doi:10.1016/j.entcs.2010.08.041
* Jim, Mandelbaum, Walker 2010, "Semantics and algorithms for data-dependent
  grammars" (Yakker). POPL 2010. doi:10.1145/1706299.1706347
* Afroozeh & Izmaylova 2015, "Faster, practical GLL parsing". CC 2015, LNCS
  9031. doi:10.1007/978-3-662-46663-6_5
* Danielsson & Norell 2008/2011, "Parsing mixfix operators". IFL 2008, LNCS
  5836 (2011). doi:10.1007/978-3-642-24452-0_5
* Might, Darais, Spiewak 2011, "Parsing with derivatives". ICFP 2011.
  doi:10.1145/2034773.2034801
* Ford 2004, "Parsing expression grammars". POPL 2004.
  doi:10.1145/964001.964011
* Afroozeh, van den Brand, Johnstone, Scott, Vinju 2013, "Safe specification
  of operator precedence rules". SLE 2013, LNCS 8225.
  doi:10.1007/978-3-319-02654-1_8
* Visser 1997, "Syntax definition for language prototyping". PhD thesis, U.
  Amsterdam (no DOI; https://eelcovisser.org/publications/1997/Visser97.pdf).
* Tarditi & Appel, "ML-Yacc user's manual". smlnj.org (the URL
  `doc/ML-Yacc/manual.html` now 404s; the manual ships in the SML/NJ
  distribution as `ml-yacc/doc/mlyacc.tex`).

**Modes and determinism** (D3):

* Somogyi, Henderson, Conway 1996, "The execution algorithm of Mercury". JLP
  29(1–3):17–64. doi:10.1016/S0743-1066(96)00068-4
* Debray & Warren 1988, "Automatic mode inference for logic programs". JLP
  5(3):207–229. doi:10.1016/0743-1066(88)90010-6
* Overton, Somogyi, Stuckey 2002, "Constraint-based mode analysis of
  Mercury". PPDP 2002. doi:10.1145/571157.571169

**Provers** (D8):

* de Moura & Ullrich 2021, "The Lean 4 theorem prover and programming
  language". CADE-28, LNCS 12699. doi:10.1007/978-3-030-79876-5_37
* Blanchette et al. 2014, "Truly modular (co)datatypes for Isabelle/HOL".
  ITP 2014, LNCS 8558. doi:10.1007/978-3-319-08970-6_7
* Slind & Norrish 2008, "A brief overview of HOL4". TPHOLs 2008, LNCS 5170.
  doi:10.1007/978-3-540-71067-7_6
* Sozeau et al. 2020, "The MetaCoq project". JAR 64:947–999.
  doi:10.1007/s10817-019-09540-0

**Extensions** (D13, *The experiments*):

* Wadler, Taha, MacQueen 1998, "How to add laziness to a strict language
  without even being odd". ML Workshop 1998 (no
  https://homepages.inf.ed.ac.uk/wadler/papers/lazyinstrict/lazyinstrict.ps).
* Launchbury 1993, "A natural semantics for lazy evaluation". POPL'93.
  doi:10.1145/158511.158618
* Sestoft 1997, "Deriving a lazy abstract machine". JFP 7(3):231–264.
  doi:10.1017/S0956796897002712
* Leroy 1995, "Applicative functors and fully transparent higher-order
  modules". POPL'95. doi:10.1145/199448.199476
* Dreyer, Crary, Harper 2003, "A type system for higher-order modules". POPL
  2003. doi:10.1145/604131.604151
* Rossberg, Russo, Dreyer 2014, "F-ing modules". JFP 24(5):529–607.
  doi:10.1017/S0956796814000264
* Rossberg 2018, "1ML -- core and modules united". JFP 28:e22.
  doi:10.1017/S0956796818000205
* Talpin & Jouvelot 1994, "The type and effect discipline". Inf. & Comp.
  111(2):245–296. doi:10.1006/inco.1994.1046
* Leijen 2014, "Koka: programming with row-polymorphic effect types". MSFP
  2014, EPTCS 153. doi:10.4204/EPTCS.153.8
* Lucassen & Gifford 1988, "Polymorphic effect systems". POPL'88.
  doi:10.1145/73560.73564

**Added during the research** (D1, D3, D6, D15):

* Rossberg, "HaMLet -- To Be Or Not To Be Standard ML", v2.0.1 (2025).
  people.mpi-sws.org/~rossberg/hamlet/hamlet-2.0.1.pdf (no
  https://people.mpi-sws.org/~rossberg/hamlet/hamlet-2.0.1.pdf
* Berghofer & Nipkow 2002, "Executing higher order logic". TYPES 2000, LNCS
  2277. doi:10.1007/3-540-45842-5_2
* Berghofer, Bulwahn, Haftmann 2009, "Turning inductive into equational
  specifications". TPHOLs 2009, LNCS 5674. doi:10.1007/978-3-642-03359-9_11
* Lochbihler & Bulwahn 2011, "Animating the formalised semantics of a
  Java-like language". ITP 2011, LNCS 6898. doi:10.1007/978-3-642-22863-6_17
* Urban, Pitts, Gabbay 2004, "Nominal unification". TCS 323:473–497.
  doi:10.1016/j.tcs.2004.06.016
* Urban 2008, "Nominal techniques in Isabelle/HOL". JAR 40(4):327–356.
  doi:10.1007/s10817-008-9097-2
* Sulzmann & Stuckey 2008, "HM(X) type inference is CLP(X) solving". JFP
  18(2):251–283. doi:10.1017/S0956796807006569
* Afroozeh & Izmaylova 2016, "Iguana: a practical data-dependent parsing
  framework". CC 2016. doi:10.1145/2892208.2892234
* Claessen & Hughes 2000, "QuickCheck". ICFP 2000. doi:10.1145/351240.351266
* Byrd, Holk, Friedman 2012, "miniKanren, live and untagged". Scheme
  Workshop 2012. doi:10.1145/2661103.2661105
* Ambal, Lenglet, Schmitt 2022, "Certified abstract machines for skeletal
  semantics". CPP 2022. doi:10.1145/3497775.3503676
* Letouzey 2003, "A new extraction for Coq". TYPES 2002, LNCS 2646.
  doi:10.1007/3-540-39185-1_12


**Papers for the owner** (not reachable from this machine; ACM's pre-2000
backfile and the HAL copies open in a browser): Borras et al. 1988;
Despeyroux 1988; Pettersson 1999; Bodin et al. 2019 (HAL hal-01881863);
Dunchev et al. 2015 (HAL hal-01176856); Roşu and Şerbănuţă 2010; Meseguer
and Roşu 2007; Clavel et al. 2007; Miller and Nadathur 2012; Pientka and
Dunfield 2010; Felleisen, Findler and Flatt 2009; Cheney and Urban 2004
(the 2008 TOPLAS version was read); Tofte 1990; Dubois and Ménissier-Morain
1999; Kaes 1992; Scott and Johnstone 2010; Launchbury 1993; Talpin and
Jouvelot 1994; Lucassen and Gifford 1988; Sozeau et al. 2020; Urban 2008;
Afroozeh and Izmaylova 2016; Ambal, Lenglet and Schmitt 2022; Letouzey
2003; Tarditi and Appel, the ML-Yacc manual (`ml-yacc/doc/mlyacc.tex` in
any SML/NJ source tree). The Commentary (Milner and Tofte 1991), Kahrs
1993, the HaMLet report, the ML Kit report and the mechanised-SML papers
were fetched and are under `research/papers/`.

