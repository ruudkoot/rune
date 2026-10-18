# M9: the prover backends and the replay (the counts)

What `make spec` writes and `make check-spec` holds (docs/plans/specification.md, D8 and M9; docs/spec.md, *The
provers*; spec/provers/README.md for the idiom per prover and the times).  Every number below is printed by
`bin/runespec-mlton spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs --<prover> --out DIR` (the
last line of its output) or by `--replay hol`, on the sml97 files alone (the Rune layer replaces readings, which
change no rule; an extension's rules would join the inductives under their labels).

## The export, per prover

The same data goes to the four provers; the counts are the same for each (one translation, four printers:
src/spec/pir.sml):

| | count |
|---|---|
| rule texts loaded | 189 (static Core 49, dynamic Core 60, static Modules 40, dynamic Modules 37, Programs 3) |
| rule instances exported (after option expansion) | 259 (static 128, dynamic 125, programs 6) |
| constructors after the conventions are expanded | 329: the 259 instances, plus 70 packet constructors `rule_N_pk` (k the number of the premise) of the exception convention (one per judgement premise under `packets` whose result is not written as a packet; rule 104 exempt) |
| relations | 64 (one per judgement: 16 + 14 static/dynamic Core, 17 + 16 Modules, 1 Programs) in 5 inductive blocks (`elab_core`, `eval_core`, `elab_modules`, `eval_modules`, `exec_programs`) |
| list relations (indexed families) | 1 (`elab_ty_list`, rule 46) |
| judgement parameters | 0 (every judgement has a rule; `--rules` makes the others parameters) |
| object classes | 45 (39 datatype blocks; the rest abbreviations), 33 phrase classes, 11 identifier classes |
| operations defined | 166 definitions (4.2-4.9, 5.1-5.6, 6.3-6.7, 7.2; two of them the inductive relations `enriches` of 5.5 and `cutdown_DEnv` of 7.2), after 24 for the objects (the type names of the initial basis with the engine's stamps, `type_of_scon`, the projections of the attribute classes) |
| builtins left as parameters | 5: `val_of_scon` (6.2), `APPLY` (6.4), `Abs_Env` (4.9), `realise_Env` and `realise_Sig` (5.2, phi(E) with its renaming); `scoped` (4.6) and `reduced` (6.1) occur in no rule |

Files and sizes (lines; the prelude is the hand-written one of spec/provers/<prover>, copied): HOL4 `SpecPreludeScript.sml`
122, `SpecObjScript.sml` 1389, `SpecRulesScript.sml` 2816 (4327); Rocq `SpecPrelude.v` 114, `SpecObj.v` 1221, `SpecRules.v`
2211 (3546); Lean 4 `SpecPrelude.lean` 78, `SpecObj.lean` 1055, `SpecRules.lean` 2219 (3352); Isabelle `SpecPrelude.thy` 115,
`SpecObj.thy` 1072, `SpecRules.thy` 1314 and the session `ROOT` (2508).

## The checks (spec/provers/README.md section 5 has the commands)

| prover | result | time |
|---|---|---|
| HOL4 (Trindemossen 2), `Holmake -j 1` | builds (SpecPrelude 3.1 s, SpecObj 48.5 s, SpecRules 4.8 s; no generalised type variable in a definition) | 68 s |
| HOL4, the replay of the three derivations below | builds (1m21s, 2m54s, 3m04s) | 455 s |
| Rocq 9.3.0, `coqc` | compiles (a warning: `nonexpansive_exp` and `conexp` are not fully mutual) | 3 s |
| Lean 4.34.1, `lean -j1 -s 1024` | compiles (240 linter warnings, unused pattern variables) | 35 s |
| Isabelle2026, `isabelle build -o threads=1` (RUNESPEC_ISABELLE=1: the small-heap user home, no address-space cap) | builds (SpecPrelude 1.8 s, SpecObj 123 s, SpecRules 887 s, the inductive blocks the bulk) | 1024 s |

`make check-spec`'s added time (Isabelle not run, as by default): about 9.5 minutes of its 11.75 (705 s on the MLton build with `JOBS=4`: the four
exports and their comparison take a few seconds, HOL4 68 s, the replay 455 s, Rocq 4 s, Lean 33 s; the rest is the
loader checks and the harness).  Under `ulimit -v 3000000`, `nice -n 19`, each prover step is under 900 s.

## The host builds

`make bin/runespec-mlton`, `bin/runespec-smlnj-legacy` and `bin/runespec-polyml` build (SML/NJ reserves `funsig`, which
the translator used as a variable, refuses a flex record it cannot resolve and a redundant match alternative, all
corrected).  `make bin/runespec-mlkit` does not: MLKit 4.7.23's region inference stops in `prover.sml` with "cannot
subtract effects / Impossible: Mul: diffef failed" (the failure basis.sml met in M7, in another shape).  Bisected to
`export`'s `objDecls`, the one list of SpecObj's declarations: every part of it compiles alone (the identifier and
atom abbreviations, the datatype blocks, the outcome sum, the operations, the Lean instances), and so does the
datatype-block part once `datadefOf` and `attrDefs` copy their class name and walk the lists by plain recursion
(`datadefsOf`, `attrDefsOf`, kept), but their concatenation into one `decl list` does not.  Open: the MLKit build of
runespec after M9 (`make check-cross` cannot include it).

## The replay (judge 4)

`--replay hol` on the three nucleus programs, each static derivation as one HOL4 theory of forward proofs (one
`MATCH_MP` per node), built against the generated theories:

| program | top-level declarations | nodes | environment constants | Holmake |
|---|---|---|---|---|
| dec.valrec_fn | 3 | 170 | 18 | builds, 1m15s (418 lines) |
| ty.infer.letpoly_id | 9 | 365 | 40 | builds, 3m04s (880 lines) |
| exp.case_match | 7 | 428 | 19 | builds, 3m30s (941 lines) |
| dec.val_simple (the fourth of the task's list, not a check-spec step) | 8 | 147 | 22 | builds, 1m04s (389 lines) |

What the derivation dump needed beyond `--derive`'s lines, now behind `--derive-full` (deriv.sml) and used by the
replay through the engine's `keepBinds` (engine.sml):

* **the bindings of every rule application**: a node printed only its inputs, phrase and outputs; the replay
  instantiates every variable of the rule's clause, including those only a side condition mentions (`sigma` and
  `is` of rule 2, `VE'` of rule 15, the fresh `tau` of rules 11, 32, 34, 38), so each node carries the rule's
  metavariable environment;
* **positions dropped**: the phrases carry `@pos` wrappers, which the printer strips (`deref`);
* **variable numbering**: a free unification variable prints as `'?N` by its number, the same at every node
  (the values are resolved after the whole program ran);
* **the type-name stamps**: a type name prints as `TyName stamp arity equality`, the stamps the engine's (the
  initial basis's `int` is 1, ... as builtins.sml creates them), so that `type_of_scon` and the rules' values agree;
* **nothing cut**: the dump cuts inputs, phrases and outputs at 40, 60 and 80 characters;
* **closed rows as sorted lists**, **environments once** (hash-consed as `env_k` constants of the script).

The replay does not cover: the dynamic semantics (no theorem about evaluation), the indexed family of rule 46,
the Modules rules whose witnesses are the engine's readings (54.names, 5.6.match: rule 54's `Phi`, rule 63's
renaming), and the packet constructors (never used by a static derivation).
