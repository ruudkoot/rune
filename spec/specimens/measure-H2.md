# measure-H2: P1 text + mode-directed translation to SML (N-H2.md)

(Paths. `tools/...`, `../tools/...`, `research/...`, `logs/...`,
`proto/...` and `$D` in this file are relative to
`~/.cache/claude-rune-drafts/runespec/`, the drafts directory of the
session of 2026-10-07, where the built tool copies, the run scripts and
the logs stay (see README.md, "The tool copies"); `specimens/` and
`../../specimens/` there are this directory, `spec/specimens/` of the
Rune tree.)

The specimen is `N-H2.md`: the P1 rule text (identical to `N-P1-ott.ott` /
`N-H1.rs`) plus the translation of §1 and the SML it yields for rules 2, 8,
14, 15, 17, 99, 102, 130, 54.  "Specimen text" below means the generated SML,
since that is what one would maintain in this paradigm (Lem keeps the rules
and regenerates; CakeML keeps the SML by hand).

## 1. Lines per rule (generated SML, comments and blank lines excluded)

| rule | book lines (premises+conclusion) | SML lines | notes |
|------|------|------|------|
| 2    | 3  | 5  | lookup with failure + `instantiate` |
| 8    | 3  | 6  | fresh `tau`, `unify` against the output pattern |
| 14   | 4  | 6  | `resolve` before the `tynames` check |
| 15   | 5  | 8  | `resolve`, `Clos` after, `check` |
| 17   | 4  | 11 | pre-pass TE0, `maximiseEquality`, consistency check |
| 99   | 4  | 5  | inside the merged `case` of 97-103 |
| 102  | 4  | 7  | with 103 as the `NONE` arm |
| 130  | 4  | 9  | two clauses for `<and exbind>` |
| 54   | 4  | 10 | matching algorithm, realisation, freshening |
| **9 rules** | **35** | **67** | plus 30 lines of scaffolding (uvars, unify, counters, state, Packet) shared by all 88 |

Ratio about 2x per rule, plus a fixed cost of ~30 lines; for all 88 rules the
estimate is 88 x 2 + 30 + the 28 operations the book leaves abstract (Clos,
Rec, APPLY, signature matching, cutdown, ...: 200-400 lines of real code).

## 2. Annotations beyond the book (the translation's inputs)

Taken from the `execution` section of N-H1.rs, which is the whole input of
the translation besides the rule text:

* 16 `mode` lines (one per judgement form);
* 19 `premise` kind lines: 3 `generator`, 3 `fresh`, 2 `function, after`,
  3 `check, after`, 1 `function`, 1 `check`, 1 `lookup`, 2 `check` (status),
  3 `function` (matching, APPLY);
* 2 `equality ... by unification` lines;
* 2 `convention` lines (state, packets; "except rule 104");
* 6 `reading`s (instantiate, close, fresh x3, default, records).

What the *translation itself* decides without any annotation (N-H2.md §3):
premise order (31 rules with 2+ premises), binding of outputs (every
premise), unification points (8 static rules), merging of overlapping rules
into a `case` (8 groups, 24 rules), pre-passes for two-phase rules (17, 26,
28), the resolve/closure point (15, 28), failure as exceptions, the reduced
syntax of 6.1.  None of these is written anywhere; they are properties of the
translator, and in CakeML of the inferencer's author.

## 3. Built-ins (not written in the specimen's language)

Everything the Ott specimen lists as a Coq `Parameter` (53, measure-P1.md
§3) is *code* here, written by hand: `lookup`, `Clos` with the value
restriction, `tyvars`/`tynames` of a context, `Rec`, `APPLY`, signature
matching (`Sig.match` = compute the realisation of 5.12), `Realisation.apply`
and `freshen`, `maximiseEquality`, `cutdown`, `Inter`.  Plus what the
translation adds: `unify` (with occurs check), `resolve`, the global
substitution, three counters, the `state` record, `Packet`.  So the built-in
count is 53 + 7 = 60 operations, of which 7 are artefacts of the paradigm.

## 4. How fresh names, state and the conventions read

* Fresh names (17, 28, 99, 130): counters, `freshTyName`, `freshAddr`,
  `freshExName`; the side conditions `t notin T of C`, `a notin Dom(mem of
  s'')`, `en notin ens of s` are not evaluated -- "true by construction".
  The reader sees `val a = freshAddr s''` where the book says `a notin
  Dom(mem of s'')`; the connection is a comment.
* State (99, 100, 148): threaded, `(v, s'') = evalAtexp s' E atexp`; rule 148
  reads `s(a)` as `State.lookupMem (s, a)` and returns `s` unchanged.  The
  book's 47 convention-elided rules each gain a state parameter and result.
* Exception convention: `exception Packet of exval`; raised in 103, 106, 107,
  125 (`raise Packet (ExName en_Match)`), handled only by rules 104-106
  (`handle Packet e => ...`).  Rule 104's exemption is automatic: a `handle`
  catches what its body raises.  The convention is not visible in the code of
  any other rule, which is both its virtue (as in the book) and its cost (the
  order in which a rule's premises raise is now the evaluation order).
* State + exception together: a raised `Packet` loses the state `s'` the
  premise had produced unless it is stored in the exception (`Packet of
  exval * state`) -- the book's convention says the packet carries `s'`; the
  SML exception does not, so the sketch is subtly wrong for `ref` effects
  before a raise (CakeML's `Rerr` result carries the state; an `either`
  return type would too).  This is the kind of thing the translation must
  decide and the book does not say.

## 5. Rules 15 and 54 as LaTeX

The P1 text is the same as the Ott specimen's, so the LaTeX is Ott's
(measure-P1.md §5).  The SML of §2 is not typeset; a Lem-style generator
would print the generated function beside the rule (Lem's `-tex` prints the
`indreln` only, not the generated functions).

## 6. Does it run?

Not as such: the SML of N-H2.md is a sketch of the translator's output for 9
rules, not a compiled program (the scaffolding functions `unify`, `resolve`,
`Sig.match`, ... are signatures with `(* ... *)` bodies).  Evidence that the
paradigm runs:

* Lem: `tools/lem/lem -ocaml` on an `indreln` with `f : input -> output`
  generates OCaml (`convert_relations.ml`); for N's *dynamic* rules this
  works in principle (every output is produced by a premise); for the
  *static* rules it cannot (no unification: `sigma > tau` with `tau` an
  output has "No translation").  Not run on N: writing N in Lem is another
  specimen.
* CakeML: `compiler/inference/inferScript.sml` is the hand-written H2 for the
  CakeML type system, proved sound and complete (`proofs/infer_eSoundScript.sml:562`,
  `proofs/infer_eCompleteScript.sml:1768`); it runs in HOL4 via `cv_compute`
  (`infer_cvScript.sml`) and as extracted CakeML.  Not run here (no build).
* HaMLet (`N-P4-hamlet.sml`) is the same shape written directly in SML.

## 7. Headroom cost

* **H-lazy**: rule text as in measure-P1.md §7.  The translation needs: a
  new `value` arm or a `memval` type for the range of `mem` (changes the
  `state` record and `State.addMem`/`lookupMem`); `evalExp` gains two
  clauses (`Delay`: fresh address + store the closure; `Force`: lookup, case
  on suspension/value, evaluate, update); the exception convention under
  forcing is the `Packet` propagating out of the nested `evalExp` -- the
  suspension is left un-updated, as in Launchbury; `elabExp` gains two
  clauses with `unify (tau, Susp tau')` for `force`.  About 25 lines, 2 of
  them in the scaffolding; the merged `case` of 97-103 is untouched.
* **H-applicative**: `elabStrexp (FunApp ...)` gets a second definition (or a
  flag): `T'` from `applicativeNames (funid, tynames E)` (a memo table keyed
  by `(funid, tynames E)` -- the translation must decide *where the table
  lives*: in `B`, or global); the spec `functor funid : funsigexp` adds a
  clause to `elabSpec` (a function N does not have) and `elabFunsigexp`; the
  new Env component `FE` changes the `env` record, `Env.fromVE`,
  `Env.fromVETE`, `Env.plus`, `Ctx.oplusE`, `Sig.match` (functor specs must
  be matched: a new case of the matching algorithm, the real cost).  About
  40 lines, 15 of them outside the new rules.
* **H-effect**: every `elab*` function of the expression level returns
  `ty * effect` (16 rules rewritten, exactly as in the Ott copy
  `tools/ott-run/H-effect-ott.ott`); `Arrow` gets an effect field (so
  `unify` gets a case for rows: row unification with a remainder variable --
  a second unifier, ~30 lines); `tyscheme` binds effect variables too, so
  `instantiate` and `Clos` generalise over a second kind of variable (both
  change, `tyvars C` must also collect row variables); `eps_union` is a row
  operation.  About 100 lines, 60 outside the rules themselves: the unifier
  and the generaliser.  This is where H2 is weakest: the translation's
  hidden machinery (unification, generalisation) is exactly what the
  headroom rule changes, and the rule text gives no handle on it.
