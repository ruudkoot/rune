# N-H2: the P1 text compiled to SML functions by a mode-directed translation

(Paths. `tools/...`, `../tools/...`, `research/...`, `logs/...`,
`proto/...` and `$D` in this file are relative to
`~/.cache/claude-rune-drafts/runespec/`, the drafts directory of the
session of 2026-10-07, where the built tool copies, the run scripts and
the logs stay (see README.md, "The tool copies"); `specimens/` and
`../../specimens/` there are this directory, `spec/specimens/` of the
Rune tree.)

Specimen N of the Definition of Standard ML (Revised), 88 rules, in the shape
"declarative rules + a translation to code", as Lem does for `indreln`
(`src/convert_relations.ml`) and as CakeML does by hand (a relational
`type_e` beside a functional `infer_e`).  The source text is `N-P1-ott.ott`
(or `N-H1.rs`: the rules are the same words); the modes come from the
`execution` section of `N-H1.rs`.  This file shows what the translation has to
know and do beyond the rule text, with the SML it produces for rules 2, 8, 14,
15, 17, 99, 102, 130 and 54.

## 1. The translation

### 1.1 Judgements become functions, by mode

Every judgement form gets one function, inputs left of `|-` and the phrase,
outputs right of `=>` (the `execution` section of N-H1.rs, `mode ... : in in out`):

| judgement (book)                 | mode (N-H1.rs)   | SML function                                   |
|----------------------------------|------------------|------------------------------------------------|
| `C |- atexp => tau`              | in in out        | `elabAtexp : ctx -> atexp -> ty`               |
| `C |- exp => tau`                | in in out        | `elabExp : ctx -> exp -> ty`                   |
| `C |- match => tau`              | in in out        | `elabMatch : ctx -> match -> ty`               |
| `C |- mrule => tau`              | in in out        | `elabMrule : ctx -> mrule -> ty`               |
| `C |- dec => E`                  | in in out        | `elabDec : ctx -> dec -> env`                  |
| `C |- valbind => VE`             | in in out        | `elabValbind : ctx -> valbind -> venv`         |
| `C |- datbind => VE, TE`         | in in out out    | `elabDatbind : ctx -> datbind -> venv * tenv`  |
| `C, tau |- conbind => VE`        | in in in out     | `elabConbind : ctx -> ty -> conbind -> venv`   |
| `C |- pat => (VE, tau)`          | in in out out    | `elabPat : ctx -> pat -> venv * ty`            |
| `E |- exp => v/p` (+ s)          | in in out        | `evalExp : state -> denv -> exp -> value * state` raising `Packet` |
| `E, v |- match => v'/p/FAIL`     | in in in out     | `evalMatch : state -> denv -> value -> match -> value option * state` |
| `B |- strexp => E`               | in in out        | `elabStrexp : basis -> strexp -> env`          |

The dynamic judgements are "under state, packets" (N-H1.rs): the translation
threads `s` as an extra input and output and turns `p` into an SML exception
(§1.4).

### 1.2 Premises become code, in an order the translation chooses

For a rule, the translation keeps a set of *known* variables (the inputs of
the conclusion, after matching its phrase) and emits code for the premises one
by one, each premise only once every variable it needs is known.  This is
exactly Lem's `build_code` (`convert_relations.ml:1930-2035`, see §4); the
kinds of premises are the `premise` declarations of N-H1.rs:

* **judgement premise** `C' |- phrase' => out` -> a call `f C' phrase'`,
  provided `C'` and `phrase'` are known.  Its result is matched against the
  output term `out`:
  - a fresh variable: bound (`val tau = ...`);
  - a *type pattern* (`tau' -> tau`, `exn -> tau`, `tau^(k) t`) or a variable
    that is *already known* (rule 25: `tau` from the pattern premise and from
    the exp premise; rule 14: none): the translation cannot "match" a type
    against a pattern that contains unknowns, so it **unifies**
    (`unify (result, Arrow (tau', tau))` with `tau'`, `tau` fresh unification
    variables).  This is the step that makes the relation Algorithm W-shaped.
  - a *value pattern* in the dynamic semantics (`E |- exp => (match, E', VE)`,
    rule 102; `=> ref`, rule 99; `=> vid`, rule 97): an SML `case` on the
    result.  The rules 97-103 all conclude `E |- exp atexp => ...` and differ
    only in this pattern, so the translation **merges** them into one function
    clause with one `case` (§2, `evalExp ... (App _)`); the book has seven
    rules and says nothing about them being exclusive.
* **equation** `x = e` (`VE' = Clos_{C,valbind} VE`, `U = tyvars(tyvarseq)`,
  `s' = s + {en}`): a `let` once the right-hand side is known.  The N-H1.rs
  marker `function, after` says *when*: after the judgement premises (§1.3).
* **side condition / check** (`tynames VE subset T of C`,
  `U inter tyvars VE' = {}`, `is <> v`, `vid notin Dom VE`, `arity t = k`):
  a boolean test on *solved* objects, emitted as soon as its variables are
  known, raising `Elab` if false.  The book has no failure rules; "no rule
  applies" becomes an exception.
* **lookup** `C(longvid) = (sigma, is)`: a map lookup; `NONE` is an `Elab`
  failure (the book: no rule applies).
* **generator** `sigma > tau` (N-H1.rs: `premise sigma > tau generator`):
  the book's existential "for some tau^(k)" is replaced by *instantiation with
  fresh unification variables*: `tau := tau'{alpha^(k) := u^(k)}`, `u` fresh.
  Later premises constrain `u` by unification.  This changes rule 2 from
  "there exists an instance" to "the most general instance, refined later";
  the two agree only because SML types are principal (not a statement of the
  book; the reading `2.instantiate` of N-H1.rs).
* **fresh** `t notin T of C`, `a notin Dom(mem of s'')`, `en notin ens of s`:
  a counter (`17.fresh`, `99.fresh`, `130.fresh`).  `T of C` is then never
  computed: the side condition is true by construction.

### 1.3 The closure point and the two-phase rules

`Clos_{C,valbind} VE` in rule 15 must see the *solved* VE: every unification
caused by later premises of the enclosing derivation must already have
happened.  The translation evaluates it after all judgement premises of rule
15 (there are none after it in the rule, but the unification variables of VE
may still be unsolved and must be resolved through the global substitution
first: `resolve`).  Generalisation then quantifies the unification variables
of `VE` not free in `C` (`tyvars C` over the resolved context, or levels as in
real implementations).  Rule 17 has `TE` on both sides of `|-`: the
translation needs a **pre-pass** that invents the type names (rule 28's `t`,
one per tycon) and builds a provisional `TE` for the left-hand side, then
checks the result equals it (HaMLet does the same; the book's rule is a
fixpoint).  `TE maximises equality` is a second fixpoint (4.9), computed after.

### 1.4 The conventions

*State convention*: every dynamic function takes `s` and returns `s'`; the
premises are evaluated left to right, each receiving the previous state (the
book fixes this order in 6.7, so this is the one ordering the book *does*
say).  *Exception convention*: a packet `p` from a premise abandons the rule
and becomes the conclusion's result; in SML that is `exception Packet of
exval` propagating through the calls, with rules 104-106 as a `handle`.
Alternatively `(value, pack) either` with a bind at every premise (Lem's
option monad); rule 104 is the only place where the distinction shows.

## 2. The generated SML (rules 2, 8, 14, 15, 17, 99, 102, 130, 54)

```sml
(* ------------------------------------------------------------------ *)
(* Scaffolding the translation needs and the book does not have.      *)
(* ------------------------------------------------------------------ *)
type uvar = int                                   (* unification variable *)
datatype ty = TyVar of tyvar | UVar of uvar | Arrow of ty * ty
            | Rec of (lab * ty) list | Con of ty list * tyname
datatype tyscheme = Forall of tyvar list * ty
exception Elab of string                          (* "no rule applies"   *)
exception Unify of ty * ty
val subst : (uvar * ty) list ref = ref []         (* the global substitution of W *)
fun resolve tau = (* apply !subst, recursively *) tau
fun unify (t1, t2) = (* first-order unification with occurs check, extends !subst *) ()
fun check b msg = if b then () else raise Elab msg
val uvarCount = ref 0
fun freshUVar () = (uvarCount := !uvarCount + 1; UVar (!uvarCount))
val tnCount = ref 0                               (* reading 17.fresh: a counter *)
fun freshTyName (tycon, arity) = (tnCount := !tnCount + 1; TyName.mk (!tnCount, tycon, arity))
fun instantiate (Forall (alphas, tau)) =          (* sigma > tau, reading 2.instantiate *)
      substTyVars (ListPair.zip (alphas, List.map (fn _ => freshUVar ()) alphas)) tau

(* rule 2  "value identifier"                                               *)
(*   C(longvid) = (sigma, is)      sigma > tau                              *)
(*   -------------------------------------------                            *)
(*   C |- longvid => tau                                                    *)
fun elabAtexp C (LongVid longvid) =
      let val (sigma, _) = case Ctx.lookupVId C longvid of
                             SOME x => x | NONE => raise Elab "rule 2: unbound longvid"
      in instantiate sigma end                    (* tau is OUT: the generator decides it *)
  | elabAtexp C atexp = ...

(* rule 8  "application"                                                    *)
(*   C |- exp => tau' -> tau      C |- atexp => tau'                        *)
(*   -----------------------------------------------                        *)
(*   C |- exp atexp => tau                                                  *)
and elabExp C (App (exp, atexp)) =
      let val tauFun = elabExp C exp              (* premise 1, in the book's order *)
          val tau'   = elabAtexp C atexp          (* premise 2 binds tau'           *)
          val tau    = freshUVar ()               (* tau: an unknown of the output pattern *)
      in unify (tauFun, Arrow (tau', tau));       (* the output pattern "tau' -> tau" *)
         tau end
  | elabExp C (Atexp atexp) = elabAtexp C atexp   (* rule 7 *)
  | elabExp C exp = ...

(* rule 14 "match rule"                                                     *)
(*   C |- pat => (VE, tau)   C + VE |- exp => tau'   tynames VE subset T of C *)
(*   -----------------------------------------------------------------------  *)
(*   C |- pat => exp => tau -> tau'                                         *)
and elabMrule C (Mrule (pat, exp)) =
      let val (VE, tau) = elabPat C pat
          val tau' = elabExp (Ctx.plusVE (C, VE)) exp
      in check (TyNameSet.subset (tynames_VE (VEnv.map resolve VE), Ctx.T C))
               "rule 14: tynames VE subset T of C";          (* check, after *)
         Arrow (tau, tau') end

(* rule 15 "value declaration"                                              *)
(*   U = tyvars(tyvarseq)   C + U |- valbind => VE                          *)
(*   VE' = Clos_{C,valbind} VE   U inter tyvars VE' = {}                    *)
(*   ---------------------------------------------------                    *)
(*   C |- val tyvarseq valbind => VE' in Env                                *)
and elabDec C (Val (tyvarseq, valbind)) =
      let val U   = tyvars_of_tyvarseq tyvarseq
          val VE  = elabValbind (Ctx.plusU (C, U)) valbind
          val VE' = Clos (C, valbind) (VEnv.map resolve VE)  (* function, after: the closure point *)
      in check (TyVarSet.isEmpty (TyVarSet.inter (U, tyvars_VE VE')))
               "rule 15: U inter tyvars VE' = {}";
         Env.fromVE VE' end

(* rule 17 "datatype declaration"                                           *)
(*   C (+) TE |- datbind => VE, TE   forall (t, VE') in Ran TE, t notin T of C *)
(*   TE maximises equality                                                  *)
(*   -------------------------------------------------                      *)
(*   C |- datatype datbind => (VE, TE) in Env                               *)
  | elabDec C (Datatype datbind) =
      let val TE0 = TEnv.fromList                 (* pre-pass: TE is an INPUT on the left *)
                      (List.map (fn (tyvarseq, tycon, _) =>
                                   (tycon, (freshTyName (tycon, length tyvarseq), VEnv.empty)))
                                (Datbind.toList datbind))
          val (VE, TE) = elabDatbind (Ctx.oplusTE (C, TE0)) datbind
          (* t notin T of C: true by construction (fresh counter), never tested *)
          val TE' = maximiseEquality TE           (* 4.9, a fixpoint over the equality attribute *)
      in check (TEnv.sameNames (TE', TE0)) "rule 17: TE on the left is the TE on the right";
         Env.fromVETE (VE, TE') end

(* ------------------------------------------------------------------ *)
(* Dynamic semantics: s threaded, p as an SML exception.              *)
(* ------------------------------------------------------------------ *)
datatype value = SVal of scon | BasVal of basval | Con of vid | ConApp of vid * value
               | ExName of en | ExApp of en * value | Addr of addr
               | Record of (lab * value) list | Closure of match * denv * dvenv
               | Ref | Assign
exception Packet of exval                         (* the exception convention *)
type state = { mem : (addr * value) list, ens : en list }
val addrCount = ref 0  and enCount = ref 0        (* reading 99.fresh, 130.fresh *)
fun freshAddr (s : state) = (addrCount := !addrCount + 1; Addr.mk (!addrCount))   (* a notin Dom(mem of s) *)
fun freshExName (s : state) = (enCount := !enCount + 1; ExName.mk (!enCount))     (* en notin ens of s     *)

(* rules 97-103, one clause: the first premise's output pattern selects the rule *)
fun evalExp s E (App (exp, atexp)) =
      let val (f, s') = evalExp s E exp                    (* premise 1 of all seven rules *)
      in case f of
           Ref =>                                            (* rule 99 "ref" *)
             (* s, E |- exp => ref, s'   s', E |- atexp => v, s''   a notin Dom(mem of s'') *)
             (* ----------------------------------------------------------------------- *)
             (* s, E |- exp atexp => a, s'' + {a |-> v}                                 *)
             let val (v, s'') = evalAtexp s' E atexp
                 val a = freshAddr s''
             in (Addr a, State.addMem (s'', a, v)) end
         | Closure (match, E', VE) =>                        (* rule 102 "closure application" *)
             (* E |- exp => (match, E', VE)   E |- atexp => v   E' + Rec VE, v |- match => v' *)
             (* ------------------------------------------------------------------------- *)
             (* E |- exp atexp => v'                                                      *)
             let val (v, s'') = evalAtexp s' E atexp
             in case evalMatch s'' (DEnv.plusVE (E', Rec VE)) v match of
                  (SOME v', s''') => (v', s''')
                | (NONE, s''')    => raise Packet (ExName en_Match)   (* rule 103, [Match] *)
             end
         | Con vid       => (* rule 97 *) let val (v, s'') = evalAtexp s' E atexp in (ConApp (vid, v), s'') end
         | ExName en     => (* rule 98 *) let val (v, s'') = evalAtexp s' E atexp in (ExApp (en, v), s'') end
         | Assign        => (* rule 100 *) let val (Record [(_, Addr a), (_, v)], s'') = evalAtexp s' E atexp
                                          in (Record [], State.addMem (s'', a, v)) end
         | BasVal b      => (* rule 101 *) let val (v, s'') = evalAtexp s' E atexp in (APPLY (b, v), s'') end
         | _             => raise Elab "rules 97-103: no rule applies"
      end
  | evalExp s E exp = ...

(* rule 130 "exception binding"                                             *)
(*   en notin ens of s   s' = s + {en}   <s', E |- exbind => VE, s''>        *)
(*   -----------------------------------------------------------------        *)
(*   s, E |- vid <and exbind> => {vid |-> (en, e)} <+ VE>, s' <'>             *)
and evalExbind s E (ExBind (vid, NONE)) =
      let val en = freshExName s
          val s' = State.addEn (s, en)
      in (VEnv.single (vid, (ExName en, IdStatus.e)), s') end
  | evalExbind s E (ExBind (vid, SOME exbind)) =
      let val en = freshExName s
          val s' = State.addEn (s, en)
          val (VE, s'') = evalExbind s' E exbind
      in (VEnv.plus (VEnv.single (vid, (ExName en, IdStatus.e)), VE), s'') end

(* rule 54 "functor application"                                            *)
(*   B |- strexp => E   B(funid) >= (E'', (T')E'), E > E''                    *)
(*   (tynames E union T of B) inter T' = {}                                 *)
(*   --------------------------------------------                           *)
(*   B |- funid(strexp) => E'                                               *)
and elabStrexp B (FunApp (funid, strexp)) =
      let val E = elabStrexp B strexp
          val (T, (Eparam, (T', Eres))) = case Basis.lookupFunId B funid of
                                            SOME phi => phi | NONE => raise Elab "rule 54: unbound funid"
          (* B(funid) >= (E'', (T')E'), E > E'': signature matching, 5.12, is an algorithm here:
             find the realisation phi with Supp phi subset T such that E enriches phi(Eparam) *)
          val phi  = Sig.match (T, Eparam) E              (* raises Elab if E does not enrich *)
          val E''  = Realisation.apply phi Eparam
          (* (tynames E union T of B) inter T' = {}: rename the bound names T' away *)
          val psi  = Realisation.freshen T' (TyNameSet.union (tynames_E E, Basis.T B))
          val E'   = Realisation.apply psi (Realisation.apply phi Eres)
      in E' end
```

## 3. What the translation adds that the book does not say

Counted over the nine rules above (and the same kinds recur in all 88):

1. **Order of premises** (every rule with two or more premises): the book's
   static rules are unordered; the translation evaluates left to right
   (rules 8, 14, 15, 17, 54) -- 5 decisions here, 31 in N.
2. **Which premise binds which variable** (8: `tau'` from the atexp premise,
   `tau` from the unification; 14: `tau` from `pat`; 15: `VE` from valbind,
   then `VE'`; 17: `TE` from the pre-pass; 54: `E` from strexp, `E''`, `T'`,
   `E'` from the matching algorithm) -- every output of every premise.
3. **Where unification happens**: at every output term that is a pattern or
   a repeated variable: rule 8 (`tau' -> tau`), rule 10 (`exn -> tau`), 14
   (none: `tau` is output of `pat` only), 25 (`tau` twice), 35/41
   (`tau^(k) t`, `tau' -> tau`), 42 (`tau` twice), 43 (`tau` twice): 8 of the
   32 static rules unify; the book never mentions unification.
4. **The generator**: rule 2 (and 35, 41) instantiate with fresh unification
   variables; the existential of 4.5 becomes "most general instance, refined
   later" -- correct only by principal typing.
5. **The closure point**: rule 15 closes over the *resolved* `VE` after all
   premises; needs `resolve` and `tyvars C` (or levels).  Rule 28's `Clos VE`
   likewise.
6. **Two-phase rules**: 17 (TE on the left), 26 (`C + VE |- valbind => VE`:
   VE on the left is the *same* VE: a fresh-uvar pre-pass for the bound
   vids, then unify), 28 (`t` chosen before the conbind premise).
7. **Freshness as counters** (17, 28, 99, 130): `t notin T of C`, `a notin
   Dom(mem of s'')`, `en notin ens of s` are never tested.
8. **Merging overlapping rules into a case** on the first premise's output:
   97-103 (7 rules -> 1 clause), 104-106, 109-111, 112/113, 124/125, 133/134,
   136/137, 144-147: the translation assumes the rules are exclusive and that
   the shared first premise can be evaluated once (Lem would evaluate it per
   rule).
9. **The conventions as code**: `s` threaded in 47 rules; `Packet` as an SML
   exception, raised at 103, 106, 107, 125 and handled at 104-106.
10. **Failure**: `Elab` where no rule applies (lookups, checks), FAIL as
    `NONE`, three-way results for matches (`value option` + exception).
11. **Algorithms the book leaves existential**: signature matching (52, 54:
    "there exists phi"), `TE maximises equality` (a fixpoint),
    `Clos`, `Rec`, `APPLY`, `|>`, record/row operations: 53 Parameters in
    the Ott file, all become real code here.
12. **The reduced syntax** of 6.1: the dynamic functions must be written on
    the full syntax (ignore `: ty`, `of ty`) or a pre-pass erases them.

Roughly: 150 lines of SML for 9 rules whose book text is 30 lines; the
other 120 lines are items 1-12.

## 4. How Lem does it (cited)

Lem's `indreln` (manual §7.6, `research/lem-manual.txt` lines 938-967):

    indreln_name ::= [ x : typschm witness_opt check_opt functions_opt ]
    functions_opt ::= x : typ ; ...   "Types should use only input and output"

i.e. a relation declared `[r : t1 -> t2 -> bool witness type W; check c; f : input -> output]`
gets, per *mode annotation*, a generated function `f` (Ott's Lem backend
emits exactly this for test10.ott: `tests/backends/textests/out10.lem:39`
`[reduce : term -> term -> bool witness type reduce_witness; check reduce_check; eval : input -> output]`).
The implementation is `tools/lem/src/convert_relations.ml`:

* `mode_spec` (lines 254-260) = a list of `Rel_mode_in | Rel_mode_out` plus
  whether to produce a witness and an *output monad*: `list` (all results),
  `option`, `unique`, or `bool` (lines 312-360, `src_t_to_mode`; the comment
  at 327 says "Out_pure is broken; only Out_list is working").
* The code model (lines 459-475): `IF (e, c)` -> `if e then c else fail`;
  `CALL (fn, inputs, output patterns, c)` -> `bind (fn inputs) (function
  | pats -> c | _ -> fail)`; `LET (p, e, c)` -> `match e with p -> c | _ -> fail`;
  `RETURN`.
* `build_code` (lines 1930-2035): keeps the set `known` of bound variables
  (initially the input patterns, line 1878); emits every equality whose
  both sides are known and every side condition that is ground as `IF`s;
  uses an equality with one known side as a `LET`; then `search_ind` picks
  the **first** relational premise (textual order) for which some generated
  mode of that relation has all its inputs known (modes sorted by number of
  inputs, "TODO: Sort it cleverly", line 1991), binds its outputs by
  patterns (`extract_patterns`), and recurses; when nothing is selectable
  and outputs remain unknown it reports `report_no_translation` ("No
  translation for relation ..., mode ...; Blocking rule is ...", lines
  1816-1826).  Non-linear patterns are linearised into equalities
  (`linearize`, lines 507-540).
* **No unification.**  An output must be *determined* by a call or an
  equation.  `sigma > tau` as a premise with `tau` unknown (rule 2) has no
  translation in mode `C, longvid : input -> output`; one would have to
  write the relation with an explicit substitution argument, or make
  instantiation a function (which is what §2 does).  Lem's relation-to-
  function generation is therefore a *mode checker + scheduler*, not an
  inference-algorithm generator: it covers the dynamic semantics of N (every
  output is a value computed by a premise) and not the static one.
* Can Lem execute inductive relations otherwise?  No: for OCaml it only
  emits the generated functions (and witness types / `check` functions);
  for HOL4/Isabelle/Coq it emits `Hol_reln` / `inductive` / `Inductive`,
  which are not executable without the prover's own code extraction.  The
  Lem rendering of ocaml_light (`tools/lem/examples/ocaml_light/caml_typedef.lem`
  lines 1477, 1625, 1631) has its `genName : input -> output`,
  `getKind : input -> input -> output` annotations **commented out**: the
  typing relation of that example is not executed through Lem.

## 5. CakeML: typeSystem versus the inferencer

From the files in `tools/cakeml` (HOL4 scripts now; the `.lem` sources were
retired):

* `semantics/typeSystemScript.sml:677` `Inductive type_e:` is the P1 side,
  relational.  Its variable rule (lines 737-742):
  `(tvs = LENGTH targs) /\ EVERY (check_freevars (num_tvs tenvE) []) targs /\
  (lookup_var n tenvE tenv = SOME (tvs,t)) ==> type_e tenv tenvE (Var n)
  (deBruijn_subst 0 targs t)` -- `targs` is existential: the book's
  `sigma > tau` verbatim, de Bruijn instead of named `alpha^(k)`.
* `compiler/inference/inferScript.sml` is the H2 side, written by hand in a
  state-exception monad `M` over `infer_st` (a substitution and a counter):
  `fresh_uvar` (line 57), `n_fresh_uvar` (62), `t_unify` (93); `infer_e l
  ienv (Var id)` (922-926) = lookup, `n_fresh_uvar tvs`, `infer_deBruijn_subst
  uvs t` -- §2's `instantiate`; `App` (949-953) = infer the arguments then
  `constrain_op` (the unification of rule 8); `Let` (978-993) carries the
  comment "Don't do polymorphism for non-top-level lets" with the
  generalising version commented out -- a *design choice of the inferencer*
  that the relational type system does not make; `Letrec` (995-1007) =
  `n_fresh_uvar` for the bound names, `add_constraints`, `apply_subst_list`,
  `generalise_list`: the two-phase rule 26 and the closure point of §1.3,
  explicit.
* The two are related by theorems, not by a translation:
  `compiler/inference/proofs/infer_eSoundScript.sml:562 Theorem infer_e_sound`,
  `infer_eCompleteScript.sml:1768 Theorem infer_e_complete`,
  `inferSoundScript.sml:898 Theorem infer_d_sound`,
  `inferCompleteScript.sml:612 Theorem infer_d_complete_canon`.

From knowledge (not checked in these files): the CakeML inferencer is
verified sound and complete with respect to `type_e` (Tan, Myreen, Kumar,
Fox, Owens, Norrish, "The verified CakeML compiler backend", JFP 2019, §4;
the original POPL 2014 paper, `research/kumar-cakeml-popl2014.txt`, had
soundness only), and the completeness proof is where items 1-6 of §3 are
discharged: every choice the inferencer makes (order, instantiation,
closure point) is shown to lose no typing of `type_e`.  The dynamic
semantics (`semantics/evaluateScript.sml`) is functional big-step (Owens,
Myreen, Kumar, Tan, ESOP 2016, `research/owens-functional-big-step-2016.txt`):
`evaluate st env es = (st', Rval vs)` or `(st', Rerr (Rraise v | Rabort a))`
with a clock -- that is §1.4's state threading and exception convention
written once as a function, which is why CakeML has no relational dynamic
semantics to translate (an older relational `alt_semantics/` is kept and
proved equivalent).  So CakeML is "P1 text for the static semantics, H2 code
by hand for both, equivalence by proof"; the translation of §1 is what the
inferencer's author did in their head and then proved.
