# The prover backends: preludes and hand translation targets (M9)

What is here is the part of M9 of `docs/plans/specification.md` that does not touch the engine: the
per-prover prelude (D8: a prelude of about a hundred lines per prover for finite maps and sets), a
hand-translated sample that fixes the idiom the backend must emit per prover, and the record of what each
installed prover does with them. The HOL4 prelude stays generated (`spec/generated/hol/SpecPreludeScript.sml`
by `runespec --hol`); the three here are written by hand and are the backend's targets. Every claim below
is backed by a command that was run and its output under `tests/out/spec/provers/<prover>/` (not committed:
`tests/out` is ignored; the numbers are quoted here). All runs were on 2026-10-10 under the worktree's
machine rules, `ulimit -v 3000000; nice -n 19 timeout 600`, one prover at a time.

```
spec/provers/
  README.md                    this file
  rocq/SpecPrelude.v           Rocq 9.3.0, checked            61 lines
  rocq/SpecSample.v            rules 1, 2, 3 (+3.1), 6 (+6.1)  289 lines, checked
  lean/SpecPrelude.lean        Lean 4.34.1, checked           55 lines
  lean/SpecSample.lean                                        279 lines, checked
  isabelle/SpecPrelude.thy     Isabelle2026 (repository), NOT checked (see 1.4)   66 lines
  isabelle/SpecSample.thy                                                         241 lines
  isabelle/ROOT                the session SpecProvers = HOL + the two theories
```

## 1. Smoke tests: the provers, their versions and their libraries

### 1.1 Rocq 9.3.0 (`rocq`, `coqc`; the standard library is installed)

* `coqc --version`: "The Rocq Prover, version 9.3.0, compiled with OCaml 4.14.1"; `coqc -where` is
  `~/.local/lib/coq`. Its `theories/` holds Corelib (Init, Lists, Strings, Numbers, ... : 15 directories) and
  `user-contrib/` holds `Ltac2` and `Stdlib` (Arith, Bool, Lists, Logic, Strings, Sorting, ZArith, ... : 44
  entries, `Stdlib/Lists/List.vo` among them). The roadmap's flag (*Prerequisites and flags*: "Rocq 9.3.0 is
  installed without its standard library") is out of date: `rocq-stdlib` is installed now
  (`tests/out/spec/provers/rocq/version.out`).
* `From Stdlib Require Import List.` (9.x's name): compiles, 1.09 s cold, 0.32 s warm
  (`smoke_stdlib.out`). `rocq compile smoke_stdlib.v` likewise, 0.30 s (`smoke_rocq_compile.out`).
* `Require Import List.` (the old name): compiles with the warning `deprecated-missing-stdlib`: "Loading
  Stdlib without prefix is deprecated. Use "From Stdlib Require List"" (`smoke_old.out`). The backend emits
  the `From Stdlib` form.
* `From Corelib Require Import Init.Prelude.` (what Rocq ships without the stdlib): 0.17 s (`smoke_corelib.out`).
* Reserved words met (`smoke_keywords*.out`): `is` is a keyword in 9.3 (`Definition is := 1.` is a syntax
  error), so the book's metavariable `is` is `is_`; `match` is a keyword, so the phrase class `match` is
  `match_`; `Context`, `Dom`, `Ran`, `exn`, `ref`, `exp`, `dec`, `ty`, `pat`, `atexp`, `T_`, `U`, `E`, `C_`
  are accepted.

### 1.2 Lean 4.34.1 (`lean`, `lake`; Init and Std shipped, no Mathlib)

* `lean --version`: "Lean (version 4.34.1, commit 5045d005...)", `lake --version`: "Lake version
  5.0.0-src+5045d00"; `lean --print-prefix` is `~/.local/lean4`, whose `lib/lean` holds `Init.olean` (402 MB
  of oleans) and `Std.olean` (348 MB).
* Under `ulimit -v 3000000`, `lean SmokeInit.lean` aborts at start-up with "failed to create thread:
  Resource temporarily unavailable" (and dumps core, 14 to 34 s), with or without `-j1`/`-j0`
  (`smoke_lean_SmokeInitlean.out` and the two beside it). The cause is the thread stack reservation: with
  `-s 1024` (1 MB thread stacks, the default is larger) and `-j1` the same file compiles in 2.87 s, 493 MB
  resident (`smoke_lean_-j1_-s_1024_SmokeInitlean.out`). **Every Lean run under the cap is
  `lean -j1 -s 1024`.**
* `import Std` under the cap fails: "failed to read file
  '.../Std/Sync/Channel.olean.private'" (`smoke_lean_-j1_-s_1024_Smokelean.out`); the file exists (1.4 MB),
  so it is the address-space cap on the memory-mapped oleans, not the installation. The prelude and the
  sample import nothing (Init only), and need nothing more.
* No `lakefile` is needed: `lean -o DIR/SpecPrelude.olean SpecPrelude.lean` writes the olean, and
  `LEAN_PATH=DIR lean SpecSample.lean` finds it (`LEAN_PATH` is added to the toolchain's own path).

### 1.3 HOL4 Trindemossen 2 (`hol`, `hol.bare`, `Holmake`)

* The banner (`hol4/version.out`): "HOL4 [Trindemossen 2 (stdknl, built Mon Sep 21 00:05:04 2026)]".
* `Holmake -j 1` on a copy of `spec/generated/hol` (copied to `tests/out/spec/provers/hol4/gen` so that
  nothing is written under `spec/generated`): the three theories build, 23.47 s in all, SpecObj 16.2 s of
  it, 470 MB resident (`hol4/Holmake.out`). Trindemossen's Holmake writes its products into a `.hol`
  subdirectory of the source directory, which a build in `spec/generated/hol` would create there.
* HOL4 generalises the free variables of a clause (`<<HOL message: Generalising variables "is", "sigma" in
  clause #1>>`, and `k` in rules 28 and 28.1): the generated `SpecRulesScript.sml` relies on it. Rocq and
  Lean do not; see 3.

### 1.4 Isabelle (repository clone, Isabelle2026; the HOL image is built; not checkable under the cap)

* `isabelle version` prints "Isabelle" only (a repository clone without identifier);
  `ISABELLE_HOME=~/.local/isabelle`, whose `ANNOUNCE` is "Announcing Isabelle2026" and `NEWS` "New in
  Isabelle2026 (October 2026)" (`isabelle/version.out`). The roadmap's flag ("Isabelle has no binary") is
  out of date too.
* The HOL image exists: `~/.isabelle/heaps/polyml-5.9.2_x86_64_32-linux/HOL` (296 MB, built 8 October) with
  `Pure` and the build databases under `log/`. `isabelle build -n -v HOL` (dry run, no build) lists
  `Session HOL/HOL (main)` as finished with nothing unfinished, in 6.6 s (`isabelle/build_n_HOL.out`). No
  image was built.
* `isabelle process` no longer exists in Isabelle2026 ("Unknown Isabelle tool"): NEWS says it was renamed
  `isabelle ML_process` with `-T` removed, and that theories are processed with `isabelle process_theories`
  (`-l HOL -f FILE.thy`) or `isabelle build`. The check here is `isabelle build -D spec/provers/isabelle`
  over the ROOT beside the theories.
* **Why it could not run under `ulimit -v 3000000`.** Two reservations of address space, not of memory:
  1. The JVM that runs every Isabelle tool reserves a 4 GB ZGC heap (`ISABELLE_TOOL_JAVA_OPTIONS` in the
     clone's `etc/settings`): "Failed to reserve 4G address space for Java heap". This one is solved without
     touching `~/.isabelle`: `USER_HOME=tests/out/spec/provers/isabelle/userhome` makes Isabelle read
     `userhome/.isabelle/etc/settings` (serial GC, 640 MB heap, 128 MB class space, 64 MB code cache, the
     same exported as `JAVA_TOOL_OPTIONS` because `getsettings` computes the classpath with a second JVM),
     with `contrib` symlinked to `~/.isabelle/contrib`, the HOL and Pure images symlinked and their build
     databases copied (`isabelle/getenv_override.out`). With it the dry run above succeeds under the cap.
  2. The ML process then fails: "Unable to initialise memory allocator"
     (`isabelle/build_SpecProvers.out`). Poly/ML 5.9.2 in the x86_64_32 mode Isabelle uses reserves its
     32-bit-compressed heap region at start-up whatever `--maxheap` says: the binary started directly with
     `--maxheap 1000` fails under caps of 3, 6, 12, 17, 20 and 34 GB and starts under 40 GB
     (`isabelle/polyml_ulimit.out`). The 64-bit Poly/ML (`x86_64-linux`) starts under the 3 GB cap, but no
     HOL image exists for that platform, and building one is a full HOL build.
  So the two Isabelle theories are **unchecked**; checking against Pure is not meaningful (they import
  Main). To check them, the owner runs, with the override above, under a cap of address space that Poly/ML
  accepts while the resident memory stays bounded by the heap limits:
  ```
  USER_HOME=$PWD/tests/out/spec/provers/isabelle/userhome ulimit -v 40000000; nice -n 19 timeout 600 \
      isabelle build -v -o threads=1 -D spec/provers/isabelle
  ```
  (`ML_OPTIONS="--minheap 300 --maxheap 1500 --enablegcsharing"` in the override settings bounds the ML
  heap; `-Xmx640m` the JVM's). The two theories were written against the HOL4 scripts with the pitfalls of
  section 3 in mind, but a definition or a proof in them may still fail at that first run.
* **M9's check writes that user home itself.** `RUNESPEC_ISABELLE=1 make check-spec` (scripts/check-spec-provers.sh)
  makes `tests/out/spec/provers/isabelle/userhome/.isabelle/` with `etc/settings` (`-Xmx640m`, a 128 MB class
  space, a 64 MB code cache, exported as `JAVA_TOOL_OPTIONS` too; `ML_OPTIONS` as above; the launcher's own
  collector, since naming a second one makes the JVM refuse to start), `contrib` linked to `~/.isabelle/contrib`,
  the HOL and Pure images linked and their build databases copied, and runs `isabelle build -o threads=1 -D` on the
  copy of `spec/generated/isabelle` with no address-space cap.  Section 5 has the result.

## 2. The preludes: one name table

The HOL4 prelude is 48 lines; the three hand-written ones give the same operations under the same names,
plus `memSet`/`notin`, `memb`, `emptySet`, `emptyMap`, `singletonMap`, `inDom`, which the HOL4 export writes
inline (`MEM`, `[]`, `[(k, v)]`) and the backend's name table maps. Tuples and the option type are each
prover's own (`SOME`/`Some`/`some`/`Some`, `NONE`/`None`/`none`/`None`, `#`/`*`/`×`/`×`).

| book / HOL4 (`SpecPreludeScript.sml`) | Rocq `SpecPrelude.v` | Lean `SpecPrelude.lean` | Isabelle `SpecPrelude.thy` |
|---|---|---|---|
| `atom = num` | `atom := nat` | `abbrev atom := Nat` | `type_synonym atom = nat` |
| `MEM x s` (x ∈ s) | `memSet x s : Prop` (In) | `memSet x s : Prop` (∈) | `memSet x s` (`x ∈ set s`) |
| `~MEM a s` (a ∉ s, the fresh premise of D2) | `notin a s : Prop` | `notin a s : Prop` | `notin a s` |
| `insertSet`, `unionSet`, `interSet`, `diffSet`, `setOfList` | same, `{A} \`{EqDec A}` | same, `[DecidableEq α]` | same (equality is polymorphic) |
| `subsetSet s t` (EVERY) | `subsetSet : Prop` (incl) | `subsetSet : Prop` (∀ x ∈ s) | `subsetSet` (`set s ⊆ set t`) |
| `lookupMap m k = SOME v` | `lookupMap m k = Some v` | `lookupMap m k = some v` | `lookupMap m k = Some v` |
| `Dom`, `Ran` (MAP FST, MAP SND) | `Dom`, `Ran` | `Dom`, `Ran` | `Dom`, `Ran` |
| `plusMap f g` (f + g, g wins) | `plusMap` | `plusMap` | `plusMap` |
| `[]`, `[(k, v)]` | `emptyMap`, `singletonMap k v` | same | same |

Decisions the table carries:

* **Functions compute, predicates are propositions.** `insertSet`, `unionSet`, `interSet`, `diffSet`,
  `lookupMap`, `plusMap` are executable in every prover (the replay of a derivation evaluates them by
  `simpl`/`decide`/`simp`); `memSet`, `notin`, `subsetSet` are `Prop` in Rocq and Lean and `bool` in
  Isabelle, so a rule's side condition reads as the book writes it, with no `= true`. The boolean
  operations of 4.4 that recurse (`admits_eq_Type`, `tyvar_admits_eq`) are `bool` everywhere and are lifted
  with `= true` inside a `Prop` (`generalises` in the samples); the backend's name table therefore carries a
  sort (function, boolean operation, predicate) per operation.
* **Decidable equality.** HOL4 and Isabelle have polymorphic equality. Rocq gets a class `EqDec` with
  instances for `nat`, `bool`, `string`, pairs, lists, options, and one per atom-with-attributes type
  (`tyname`: `decide equality; apply eq_dec`, in the sample); Lean gets `[DecidableEq α]` and
  `deriving DecidableEq` on those types. No nested datatype needs an instance: keys are strings and atoms,
  set elements are tynames, tyvars and atoms.
* **Fresh names** are `notin a (Dom ...)`, a side condition, as D2 and D8 say; no counter is exported.
* Sets are lists equal up to order and repetition, as in HOL4; a quotient or the prover's own finite sets
  (Rocq's `MSets`, Lean's `Finset` needs Mathlib, Isabelle's `fset`) would cost a second representation
  that the replay does not need.

Check commands and times (`tests/out/spec/provers/<prover>/SpecPrelude.out`):

| prover | command (under `ulimit -v 3000000; nice -n 19 timeout 600`) | time |
|---|---|---|
| Rocq | `coqc -Q spec/provers/rocq Spec spec/provers/rocq/SpecPrelude.v` | 0.50 s (0.37 s with `-o` into `tests/out`, `compile_o.out`) |
| Lean | `lean -j1 -s 1024 -o tests/out/spec/provers/lean/SpecPrelude.olean spec/provers/lean/SpecPrelude.lean` | 1.65 s, 517 MB resident |
| Isabelle | `isabelle build -D spec/provers/isabelle` (session SpecProvers) | not run: 1.4 |

Each prelude ends with the shape of a sanity lemma the backend may emit (`lookupMap_plusMap_left`: a key
bound in `g` is bound the same in `f + g`), proved in Rocq and Lean, unchecked in Isabelle.

## 3. The samples: the idiom per prover, and the pitfalls met

`SpecSample.{v,lean,thy}` translate by hand, from `spec/generated/hol/SpecObjScript.sml` and
`SpecRulesScript.sml`: the identifier classes, the seven object datatypes with their abbreviations, the
grammar (16 phrase classes, one mutual block), the three uninterpreted builtins, the projections and lookups
of 4.3, the two operations of 4.4 that rule 2's `sigma > tau` needs (`admits_eq_Type`, `subst_Type`),
`generalises` (4.5), and rules 1, 2, 3 and 3.1 of the static Core; rule 6 with 6.1 is added so that the
inductive block is mutual (`elab_atexp` with `elab_exprow`), as the whole export is, and `elab_exp` is the
parameter judgement. Each ends with the one-line derivation `{} : {}` in the empty context, the shape of the
replay. Times: Rocq 0.61 s (`rocq/SpecSample.out`), Lean 15.6 s, 650 MB resident, of which the 16-type
mutual block is most (`lean/SpecSample.out`), Isabelle not run.

What is fixed, per prover:

| | Rocq | Lean 4 | Isabelle |
|---|---|---|---|
| object datatype | `Inductive t : Type := C : a -> b -> t.` | `inductive t : Type \| C : a → b → t` | `datatype t = C a b` |
| nested through list/prod/option | accepted; emit `Scheme All for list/prod/option.` once first, or 9.3 warns `register-all` for every nested type (52 warnings for the sample) | accepted (nested-mutual too) | accepted (BNF) |
| the grammar's mutual block | `Inductive ... with ... .` | `mutual ... end` | `datatype ... and ...` |
| constructors | global names, as HOL4 | in the type's namespace: one `open t1 t2 ...` line after the block gives HOL4's names | global names |
| uninterpreted builtin (`type_of_scon`, `exn`, `tyname_ref`) | `Parameter` | `opaque` with an `Inhabited` instance (`deriving Inhabited`); an `axiom` is refused by the code generator in every definition that uses it | `consts` |
| judgement without chosen rules (`elab_exp`) | `Parameter ... : ... -> Prop` | `opaque ... : ... → Prop` | `consts ... :: "... ⇒ bool"` |
| the relations | `Inductive elab_atexp : context -> atexp -> semtype -> Prop := ... with elab_exprow ...` | `mutual inductive ... : ... → Prop ... end` | `inductive elab_atexp :: "..." and elab_exprow :: "..." where` |
| a rule | `\| rule_2 : forall C_ longvid tau sigma is_, P1 -> P2 -> elab_atexp ...` | `\| rule_2 : ∀ C_ longvid tau sigma is_, P1 → P2 → elab_atexp ...` | `rule_2: "⟦ P1; P2 ⟧ ⟹ elab_atexp ..."` |
| free variables of a rule | bound by the clause's `forall`, every one (no generalisation) | the same (`autoImplicit false`) | generalised by `inductive`, as HOL4 |
| map lookup premise | `lookup_LongVId_Context C_ longvid = Some (sigma, is_)` | `... = some (sigma, is_)` | `... = Some (sigma, is_)` |
| side condition | the Prop form, or `b = true` | the same | the bool |
| mutual induction | `Scheme ... := Minimality for ... with ...` | `elab_atexp.rec` (motives per relation) | `elab_atexp_elab_exprow.induct` |
| nested recursion in an operation | inner `fix` closures (see below) | `mutual def ... end` with auxiliaries `f_Row`, `f_Types` | HOL4's own shape under `fun` (unchecked) |

Pitfalls met and their decisions:

* **Reserved words.** `match` (Rocq, Lean) is the class `match_` in all four provers from here on (the HOL4
  export keeps `match`; the name table maps it); `is` (Rocq) is the metavariable `is_`; `context` (Isabelle:
  an outer-syntax keyword) is the type `ctxt` there (Rocq accepts `Context` as a constructor and
  `context` as a type; Lean both). `Type` was already `semtype` in HOL4. `String.length` shadows
  `List.length` in Rocq once `String` is imported after `List`: the backend qualifies `List.length`.
* **Binders named like their type.** HOL4 separates types from terms, so the generated rules bind `exp :
  exp`, `atexp : atexp`. Rocq and Lean do not: a binder `(exp : exp)` is legal, but a later binder of type
  `exp` in the same rule would see the variable. The samples bind rule variables without type annotations
  (`forall C_ lab exp exprow tau rho,`), which both provers infer from the relation's signature; the backend
  annotates only a binder no premise determines (none in the 27 generated instances: HOL4's "Generalising
  variable" messages name the ones it had to invent, `is`, `sigma`, `k`, all determined).
* **Nested recursion.** HOL4's `admits_eq_Type` and `subst_Type` recurse on `Type_rec row` and
  `Type_con taus t` for the tails of the nested lists (and `subst_Type` rebuilds through a `case`), which
  HOL4's termination prover accepts. Rocq's guard wants a structural argument, and in a mutual `Fixpoint` it
  does not see `tau` through the pair inside the list ("Recursive call to admits_eq_Type has principal
  argument equal to tau instead of row'"), so the recursion over each nested list is an inner `fix` closure
  with the `t` of `Type_con` captured; Lean's structural recursion accepts a `mutual` block with auxiliaries
  `admits_eq_Row`, `admits_eq_Types t` (and the well-founded fallback would too); Isabelle keeps HOL4's
  shape under `fun`, whose `size` measure is what HOL4 uses (unchecked). The backend therefore emits these
  operations from one description in three shapes, or (simpler, and recommended) keeps a hand-written
  operations file per prover, as `hol.sml` hand-wrote the HOL4 operations (M9 took the first way: one description
  in the prover-independent form of `pir.sml`, section 5).
* **Prop versus bool.** `generalises` quantifies (`exists taus`), so it is a `Prop`/`bool` predicate using
  the boolean `admits_eq_Type` with `= true` in Rocq and Lean; HOL4 and Isabelle do not distinguish.
  `EVERY`/`ZIP`/`LENGTH` are `Forall`/`combine`/`List.length` (Rocq), `∀ x ∈ l`/`zip`/`length` (Lean),
  `∀(a, u) ∈ set`/`zip`/`length` (Isabelle).
* **Positivity, universes, termination.** No issue: the relations are first order over first-order
  datatypes; every datatype is in `Type`/`Type 0`, no universe polymorphism is needed; the only termination
  work is the nested recursion above.
* **Isabelle's string literals** cannot contain a prime, so the two primes of 2.4 are `[CHR 0x27, CHR 0x27]`.

## 4. The conventions: what M9 must decide before the dynamic rules are exported

The HOL4 backend of M3 refused dynamic rules (`hol.sml`, replaced by `prover.sml` in M9: "the state and exception
conventions are exported as M9 decides"; section 5 has what M9 decided, EXPANDED for both). The two shapes, for rule 99 (`s, E |- exp => ref, s'    s', E |- atexp => v, s''    a ∉
Dom(mem of s'')  /  s, E |- exp atexp => a, s'' + {a |-> v}`), in Rocq syntax over a `state` with
`mem_of_State`, a `val` with `Val_ref` and `Val_addr`, and an outcome `out := Out_val v | Out_pack p`:

**A. Expanded** (the engine's `convention state` and `convention packets` applied to every rule instance;
one constructor per book rule plus one packet constructor per judgement premise, except rule 104):

```coq
Inductive eval_exp : state -> env -> exp -> out -> state -> Prop :=
| rule_99 : forall s E exp atexp s' s'' v a,
    eval_exp s E exp (Out_val Val_ref) s' ->
    eval_atexp s' E atexp (Out_val v) s'' ->
    notin a (Dom (mem_of_State s'')) ->
    eval_exp s E (Exp_exp_atexp exp atexp) (Out_val (Val_addr a)) (plus_State_mem s'' (singletonMap a v))
| rule_99_p1 : forall s E exp atexp s' p,                 (* the packet convention, first premise *)
    eval_exp s E exp (Out_pack p) s' ->
    eval_exp s E (Exp_exp_atexp exp atexp) (Out_pack p) s'
| rule_99_p2 : forall s E exp atexp s' s'' p,             (* second premise *)
    eval_exp s E exp (Out_val Val_ref) s' -> eval_atexp s' E atexp (Out_pack p) s'' ->
    eval_exp s E (Exp_exp_atexp exp atexp) (Out_pack p) s''
```

**B. Pretty-big-step lifting** (Charguéraud 2013): the state and the packet travel inside the outcome, a
rule is split at each premise into an intermediate judgement, and one generic abort rule per intermediate
judgement replaces the packet constructors:

```coq
Inductive eval_exp : state -> env -> exp -> outs -> Prop :=         (* outs := Outs_val v s | Outs_pack p s *)
| rule_99a : forall s E exp atexp o1 o,
    eval_exp s E exp o1 -> eval_app1 E atexp o1 o -> eval_exp s E (Exp_exp_atexp exp atexp) o
with eval_app1 : env -> atexp -> outs -> outs -> Prop :=              (* after exp: the shared tail of 97-103 *)
| rule_99b : forall E atexp s' o2 o,
    eval_atexp s' E atexp o2 -> eval_app2 o2 o -> eval_app1 E atexp (Outs_val Val_ref s') o
| abort_app1 : forall E atexp p s', eval_app1 E atexp (Outs_pack p s') (Outs_pack p s')
with eval_app2 : outs -> outs -> Prop :=                               (* after atexp: rule 99's own step *)
| rule_99c : forall v s'' a, notin a (Dom (mem_of_State s'')) ->
    eval_app2 (Outs_val v s'') (Outs_val (Val_addr a) (plus_State_mem s'' (singletonMap a v)))
| abort_app2 : forall p s'', eval_app2 (Outs_pack p s'') (Outs_pack p s'').
```

**Recommendation: A, expanded**, for the reasons that decide M9's "done when":

1. The replay. M9 is done when three of the engine's derivation trees replay in HOL4: under A a derivation
   node is one constructor application with the book's rule number, which is exactly what the engine
   prints (`judge` 4: a tree of rule instances); under B each node of a rule with n premises becomes n+1
   constructors across intermediate judgements the book does not have, and the replay needs a second table
   from book rules to chains of constructors.
2. One shape per judgement in four provers. A keeps `judgement E |- exp => v/p under state, packets` as one
   relation with the state in and out, the same in HOL4, Rocq, Lean and Isabelle, with the prelude of
   section 2 and nothing else; B adds about one intermediate relation per premise position of the 97
   dynamic rules (the shared prefixes of 97-103 and the four other groups reduce it, and that sharing is
   itself a decision per group).
3. The cost of A is mechanical and already paid elsewhere: the static export expands options (20 rules into
   27 instances); the dynamic one expands options and then the two conventions, about twice the rules
   (risk 11's number), generated from the two `convention` lines and rule 104's exemption, read by provers
   and not by people. The earlier transcription wrote the same expansion by hand (`DynCoreScript.sml`).
4. What B buys is not needed here: it removes duplication a person would maintain (the generator maintains
   it), and it supports coinductive divergence (the export is a definition for the replay and for
   soundness-style proofs, not for divergence); a clocked functional big step (CakeML) is a third shape that
   is not a relation at all and is out of scope for D8.

The one thing to decide with A is the outcome type: `out` as a sum `Out_val v | Out_pack p` per judgement
(the book's `v/p`), with `FAIL` a third summand for the match judgements (`v'/p/FAIL`), rather than a
separate relation per outcome, so that the packet constructor of a premise is one shape.

## 5. The backends (M9, part 2): what they emit, and the per-prover times

The engine side of M9 is `src/spec/pir.sml` (the prover-independent form of the export: types, expressions,
definitions, inductive blocks, and one printer per prover) and `src/spec/prover.sml` (the translator of the loaded
specification into it: the objects of every section, the grammar, the outcome sum, the operations, and every rule
instance with the conventions expanded); `src/spec/replay.sml` writes a program's static derivation as a HOL4 proof.
`docs/spec.md`, *The provers*, is the user's page; `spec/notes/M9-provers.md` has the counts.  What changed here
against sections 2-4:

* **The preludes are the backend's own and copied.** `runespec --<prover>` copies `spec/provers/<prover>/SpecPrelude.*`
  into the generated directory (HOL4's prelude moved here, `hol/SpecPreludeScript.sml`, and is copied too), so that
  each generated directory is self-contained and the hand-written file is the one place to edit.  The preludes
  changed in one way: **sets and maps are sorted lists** (`insertSetBy`, `plusMapBy` over an order: `str_lt` for
  strings, `lab_lt` for record labels as the engine orders them, `<` for numbers; `SpecObj` adds the variants over
  type names, by stamp).  The sorted list is the canonical form the engine prints, which is what lets the replay
  fit a kid's theorem to the premise it discharges by evaluation alone (`EVAL` on `plusMap VE [...]` gives the list
  the engine printed).  `memb` is the boolean membership the functions use (`memSet`/`notin` stay Props in Rocq and
  Lean); `take2`, `strcat`, `fresh_tyvars`, `subsets` serve 4.4 and 4.9.
* **The samples stay as written** (`SpecSample.*`): they still compile against the new preludes (Rocq checked),
  and remain the record of the idiom; the generated `SpecObj`/`SpecRules` files are the backend's targets now.
* **The conventions are expanded as section 4 recommends** (A): `rule_N` for the normal case, `rule_N_pk` for the
  packet of judgement premise k, the state threaded as `s0, s1, ...`; the outcome is one polymorphic sum `'a outcome`
  (the decision at the end of section 4), with a side condition `~(is_pack o)` where a rule writes the smaller
  union (rule 111's `v'/FAIL`).
* **Rocq's nested recursion**: the recommendation of section 3 is taken one step further.  The operations are
  written once in the form with explicit list auxiliaries (`tyvars_Row_acc`, `admits_eq_Types`, ...: the shape Lean's
  structural recursion and HOL4's and Isabelle's `fun`/`Definition` take as mutual groups), and the Rocq printer
  inlines every auxiliary as an inner `fix` of the main `Fixpoint` at each call site, then defines it standalone
  (section 3's idiom, mechanically); a mutual `Fixpoint` over the grammar's own mutual types (`nonexpansive_*`,
  `pat_binds`) is printed as such, which Rocq accepts.
* **Names**: a clause variable that collides with a type name or a reserved word gets `_v` in Rocq and Lean
  (`exp_v`, `scon_v`, `is_v`); `is_v` in Isabelle, where a trailing underscore (`C_`, `T_`, `F_`, `I_`, `is_`) gets a
  `v` as well (`C_v`: a bad name otherwise); HOL4 keeps the metavariables (with the `_` of `C_`, `T_`, `F_`).
  Classes: `Type` is `semtype`, `match` is `match_`, `Int` (the interface) is `intf`, `Val` is `dval`, `Record` is
  `recval`, `Sig` is `sigobj`, `FunSig` is `funsig`, Chapter 8's pair of bases is `progbasis`; `context` is
  `ctxt`, `spec` is `sigspec` and `match` keeps its name in Isabelle (a keyword and a theorem's name; a trailing
  underscore, `context_`, `match_`, is a bad name for its datatype package), `state` is `state_` in Lean.  The constructors are `Class_head` (`Val_tuple2`,
  `ExVal_ExName`), the injections two-level where the book nests them (`Val_ExVal (ExVal_ExName en)`).
* **Parameters**: `val_of_scon`, `APPLY`, `Abs_Env`, `realise_Env`, `realise_Sig` (section 2's `type_of_scon`, `exn`
  and `tyname_ref` are definitions now, over the type names of the initial basis with the engine's stamps).

Check commands and times (one prover at a time, under `ulimit -v 3000000; nice -n 19 timeout 900`, from a copy of
`spec/generated/<prover>` as `make check-spec` makes under `tests/out/spec/provers/`):

| prover | files (lines) | command | time | result |
|---|---|---|---|---|
| HOL4 | 122 + 1389 + 2816 | `Holmake -j 1` | 68 s (SpecObj 48.5 s) | builds |
| HOL4, the replay | 418 + 880 + 941 (dec.valrec_fn, ty.infer.letpoly_id, exp.case_match) | `Holmake -j 1` in `tests/out/spec/provers/replay` (INCLUDES = ../hol) | 455 s (1m21s, 2m54s, 3m04s) | builds: 170, 365 and 428 nodes replayed |
| Rocq | 114 + 1221 + 2211 | `coqc -Q . Spec SpecPrelude.v; SpecObj.v; SpecRules.v` | 3 s | compiles (one warning: `nonexpansive_exp`'s group is not fully mutual) |
| Lean 4 | 78 + 1055 + 2219 | `lean -j1 -s 1024 -o X.olean X.lean` (LEAN_PATH=.) for the three files | 35 s | compiles (240 linter warnings: unused pattern variables) |
| Isabelle | 115 + 1072 + 1314 + ROOT | `isabelle build -o threads=1 -D .` (RUNESPEC_ISABELLE=1, with the user home of 1.4; no address-space cap) | 1024 s (SpecObj 123 s, SpecRules 887 s: the five `inductive` blocks take 190, 360, 160, 150 and 20 s) | builds |
