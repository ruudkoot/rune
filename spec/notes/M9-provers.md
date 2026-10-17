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
| constructors after the conventions are expanded | 329: the 259 instances, plus 70 packet constructors `rule_N_pk` of the exception convention (one per judgement premise under `packets` whose result is not written as a packet; rule 104 exempt) |
| relations | 64 (one per judgement: 16 + 14 static/dynamic Core, 17 + 16 Modules, 1 Programs) in 5 inductive blocks (`elab_core`, `eval_core`, `elab_modules`, `eval_modules`, `exec_programs`) |
| list relations (indexed families) | 1 (`elab_ty_list`, rule 46) |
| judgement parameters | 0 (every judgement has a rule; `--rules` makes the others parameters) |
| object classes | 45 (39 datatype blocks; the rest abbreviations), 33 phrase classes, 11 identifier classes |
| operations defined | OPS_COUNT definitions (4.2-4.9, 5.1-5.6, 6.3-6.7, 7.2) |
| builtins left as parameters | 5: `val_of_scon` (6.2), `APPLY` (6.4), `Abs_Env` (4.9), `realise_Env` and `realise_Sig` (5.2, phi(E) with its renaming); `scoped` (4.6) and `reduced` (6.1) occur in no rule |

Files and sizes: HOL4 HOL_SIZES; Rocq ROCQ_SIZES; Lean 4 LEAN_SIZES; Isabelle ISA_SIZES.

## The checks (spec/provers/README.md section 5 has the commands)

| prover | result | time |
|---|---|---|
| HOL4 (Trindemossen 2), `Holmake -j 1` | HOL_RESULT | HOL_TIME |
| Rocq 9.3.0, `coqc` | ROCQ_RESULT | ROCQ_TIME |
| Lean 4.34.1, `lean -j1 -s 1024` | LEAN_RESULT | LEAN_TIME |
| Isabelle2026, `isabelle build` | ISA_RESULT | ISA_TIME |

`make check-spec`'s added time: CHECKSPEC_ADDED.

## The replay (judge 4)

`--replay hol` on the three nucleus programs, each static derivation as one HOL4 theory of forward proofs (one
`MATCH_MP` per node), built against the generated theories:

| program | top-level declarations | nodes | environment constants | Holmake |
|---|---|---|---|---|
| dec.valrec_fn | R1_TOPDECS | R1_NODES | R1_ENVS | R1_RESULT |
| ty.infer.letpoly_id | R2_TOPDECS | R2_NODES | R2_ENVS | R2_RESULT |
| exp.case_match | R3_TOPDECS | R3_NODES | R3_ENVS | R3_RESULT |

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
