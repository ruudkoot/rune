# measure-P4: the fragment N as a shallow embedding in SML (HaMLet's discipline)

(Paths. `tools/...`, `../tools/...`, `research/...`, `logs/...`,
`proto/...` and `$D` in this file are relative to
`~/.cache/claude-rune-drafts/runespec/`, the drafts directory of the
session of 2026-10-07, where the built tool copies, the run scripts and
the logs stay (see README.md, "The tool copies"); `specimens/` and
`../../specimens/` there are this directory, `spec/specimens/` of the
Rune tree.)

Specimen: `N-P4-hamlet.sml` (2077 lines, 1589 code lines). Build and run:

    mlton -output tools/p4-run/n-p4 specimens/N-P4-hamlet.sml     # 1 compile, no warnings
    tools/p4-run/n-p4 N-P4-hamlet.sml  > tools/p4-run/run.log       # exit 0, 783 trace lines
    sml N-P4-hamlet.sml < /dev/null    > tools/p4-run/run-smlnj.log # same 783 lines (diff empty)

The discipline: one SML function clause per rule of the book, in the book's
order, headed `(* [Rule n] *)`; where several rules share a conclusion phrase
and differ only in what a premise yields (97-103, 104-106, 109-111, 112/113,
124/125, 133/134, 135-137, 141/142, 144-148; statically 34/35) SML's first-match
clauses cannot keep them apart, so they are one clause with one labelled branch
per rule, exactly as HaMLet writes them. Derived forms are functions on the bare
syntax (structure `Derived`, what HaMLet does at parse time): the rules never see
`case`, `if`, `fun`, tuples or infix. The state convention is written out (every
dynamic function takes `s` and returns `(result, s')`; HaMLet uses a global ref);
the exception convention is the SML exception `Pack of ExVal * State` (the packet
must carry the state because the state is threaded functionally; HaMLet's packet
carries a source location instead); FAIL is a datatype result (`orFAIL`), not an
exception as in HaMLet, so that the FAIL rules are visible branches. Rule 104 is
the one `handle` in the evaluator.

## 1. Lines per rule (code lines of the clause or branch; comment lines excluded)

Shared headers of a dispatch group (the first premise plus the `case`) are
listed under the group; the rule's own branch is listed under the rule.

| static | lines | static | lines | dynamic | lines | dynamic | lines |
|---|---|---|---|---|---|---|---|
| 1 | 3 | 33 | 3 | 90 | 3 | 125 | 5 |
| 2 | 5 | 34/35 hdr | 3 | 91 | 4 | 126 | 3 |
| 3 | 4 | 34 | 3 | 93 | 5 | 128 | 4 |
| 4 | 6 | 35 | 10 | 94 | 2 | 129 | 3 |
| 5 | 2 | 37 | 2 | 96 | 3 | 130 | 5 |
| 6 | 4 | 40 | 3 | 97-103 hdr | 7 | 132 | 3 |
| 7 | 3 | 41 | 10 | 97 | 3 | 133/134 hdr | 3 |
| 8 | 7 | 42 | 6 | 98 | 4 | 133 | 2 |
| 10 | 6 | 43 | 7 | 99 | 5 | 134 | 3 |
| 11 | 6 | 44 | 3 | 100 | 7 | 135-137 hdr | 3 |
| 12 | 2 | 46 | 5 | 101 | 9 | 135 | 4 |
| 13 | 6 | 47 | 5 | 102 | 2 (+3 shared) | 136 | 2 |
| 14 | 5 | 50 | 3 | 103 | 7 | 137 | 4 |
| 15 | 7 | 52 | 7 | 104 | 6 | 139 | 2 |
| 17 | 7 | 54 | 9 (+2 trace) | 105 | 2 | 143 | 3 |
| 20 | 3 | 86 | 7 | 106 | 4 | 144-148 hdr | 8 |
| 23 | 3 | 150 | 3 | 107 | 5 | 144 | 2 |
| 24 | 4 | 154 | 5 | 108 | 2 | 145 | 6 |
| 25 | 7 | | | 109 | 4 | 146 | 2 |
| 26 | 9 | | | 110 | 2 | 147 | 4 |
| 28 | 9 (+4 part 1) | | | 111 | 2 | 148 | 8 |
| 29 | 4 | | | 112 | 3 | 149 | 2 |
| 30 | 4 | | | 113 | 2 | | |
| 32 | 3 | | | 114 | 4 | | |
| | | | | 116 | 4 | | |
| | | | | 119 | 4 | | |
| | | | | 122 | 3 | | |
| | | | | 123 | 4 | | |
| | | | | 124 | 3 | | |

Totals: the 88 rules of N occupy about 400 code lines (4.5 lines/rule; the
book's rules are 2-4 lines each); the four rule structures together (ElabCore,
ElabModule, EvalCore, EvalModule, including the 28 scaffolding rules outside N
that the programs need: 36/38/39/48, 92/95/138/140-142, 51/56-62/65/68-70/76/77,
151/152/156-162/166-168/174/175/182) are 748 code lines. The other 841 code
lines are objects and operations (StatObj 332, DynObj 137), syntax and derived
forms (139), maps/sets/trace (62), the initial basis (69), the LaTeX extractor
(28) and the driver with the test programs (71).

## 2. Annotations beyond the book (what the code says that the rules do not)

Counted over the file:

- **Parameter order and judgement shape.** Every judgement is a curried
  function `elabX C phrase`, `evalX s E phrase`, `evalPat s (E, v) pat`:
  inputs left of `|-` first, phrase last, result as a tuple. The book's
  `C, tau |- conbind` becomes `elabConBind (C, tau)`. 42 rule-bearing
  functions carry this choice; the modes of the H1 `execution` section are
  these parameter positions, fixed once per function.
- **State parameters.** 13 dynamic judgement functions take `s` and return a
  pair: 13 extra parameters and 13 extra result components. Inside the
  clauses the threading names 123 intermediate states (`s1`, `s2`, `s3`,
  `s'`, `s''`); the book writes them in 4 rules (99, 100, 130, 148).
- **Explicit unification.** 9 `unifyOr` calls stand where the book writes the
  same metavariable twice (rules 8, 10, 11, 13, 25, 26, 41, 42, 43); 4
  `instance` calls (rules 2, 35, 41, and `generalises`) and 7 `guess` calls
  (rules 8, 11, 32, 34, and the guessed VE of rule 26) create unification
  variables. `generalises`, `tyfcnEquals`, `typeEquals` (enrichment) are 25
  more lines of equality that the book writes as `=` and `>`.
- **The closure point.** Rule 15 computes `Clos (C, valbind) VE` after
  `elabValBind` returns; `Clos` itself (22 lines) walks the solved VE,
  separates type variables from unification variables, and destructively
  turns the latter into invented bound variables. The reading 15.close of
  H1 is this line of code.
- **Circular rules broken into two passes.** Rule 17's `C (+) TE |- datbind
  => VE, TE` and rule 26's `C + VE |- valbind => VE` have the result on both
  sides; the code guesses first (`recDatBind` = rule 28 part 1, 4 lines;
  `recValBind` = 12 lines) and unifies or checks afterwards. HaMLet does the
  same.
- **Dispatch by a premise's outcome.** 10 clauses dispatch on the first
  premise's value (`which` refs: 97-103, 104-106, 109-111, 112/113, 124/125,
  133/134, 135-137, 141/142, 144-148, 34/35). The side condition `vid <> ref`
  of rule 97 is an `if` that selects 99; the book has two rules with
  overlapping conclusions.
- **Options.** 29 `case x_opt of NONE => default | SOME x => ...` splits
  encode the book's `< ... >` convention (one per optional premise).
- **Side-condition order.** 17 `check` calls test side conditions after the
  judgement premises they mention (4, 14, 15, 17, 26, 28, 54, 86) or before
  them where the book lists them first (41's `is <> v`, 43's identifier
  status). The book's left-to-right order of premises becomes the order of
  `val` bindings, which is also the evaluation order under the state
  convention.
- **Exception structure.** One `handle` (rule 104), 4 `Trace.raiseAs` /
  `raise Pack` sites (103, 106, 107, 125), 4 `mapRES` for the `VE/FAIL`
  results (142, 149 and two helpers). 25 `raise Error` sites carry error
  messages the book does not have (type mismatch, unknown identifier,
  runtime type errors that the book excludes by typing).
- **Trace.** 105 wrappers `R "n" show (fn () => ...)`, one per clause or
  branch, each with a printer for its conclusion: pure overhead for the
  derivation, 3 lines of every clause.
- **Omitted on purpose.** Section 4.6's implicit scoping of type variables
  (rule 15's U is `tyvars(tyvarseq)` only), overloading (Appendix E) and
  flexible records (4.11) are not implemented; N's initial basis has `+ - * <`
  on int only.

## 3. Built-ins: everything is code

Nothing is deferred to an engine; the price is 281 helper definitions (fun/and
clauses outside the 42 rule-bearing functions) in 841 code lines:

| what | definitions | code lines |
|---|---|---|
| finite maps and sets (`Map`, `Set`) | 22 | 36 |
| trace (`Trace`) | 4 | 24 |
| syntax datatypes and printers | 44 | 103 |
| derived forms (Fig. 15-17) | 25 | 36 |
| static objects and ops: TyName stamps, unification (`unify`, `bind`, `occurs`, `makeEquality`), instantiation, type-function application, `tyvars`/`tynames`/`undet` over types and environments, equality types, realisation, enrichment, signature matching (`sigMatch`, `sigRename`), printers | 95 | 332 |
| dynamic objects and ops: fresh addresses and exception names from the state, `Rec`, `Inter`, `cutdown`, `equal`, `APPLY`, printers | 40 | 137 |
| in ElabCore: `Clos` with the value restriction (non-expansiveness, `bindsPat`), `maximiseEquality`, `recValBind`, `recDatBind`, lookups | 26 | ~95 |
| initial bases (static and dynamic), plus `not`/`length`/`map` as SML source elaborated by the rules | 2 | 69 |
| LaTeX extractor, driver, test programs | 17 | 99 |

H1's `builtin` list (type(scon), lookups, projections, tyvars, tynames, arity,
instantiation, Clos, nonexpansive, the +/(+) operators, injections, maximises
equality, Rec, APPLY, Sigma >= E' < E, Inter, cutdown, state update) maps
one-to-one onto functions here: 24 named operations, 320 lines.

## 4. How fresh names, state and the conventions read

Rule 17 (fresh TyName via a counter, the equality fixpoint, the side condition
tested after the fact):

```sml
    | elabDec C (dec as DATATYPEDec datbind) =
      (* [Rule 17] *)
      R "17" (cj "C" (ppDec dec) showEnvE) (fn () =>
      let val TE_rec   = recDatBind C datbind      (* [Rule 28, part 1]: the TE of C (+) TE, before it exists *)
          val (VE, TE) = elabDatBind (oplusTE (C, TE_rec)) datbind
      in maximiseEquality TE                       (* TE maximises equality *)
       ; check (Map.all (fn (_, (theta, _)) => not (memTN (tynameOfType (#2 theta), Tof C))) TE,
                "inconsistent type names")        (* forall (t, VE') in Ran TE, t notin T of C *)
       ; fromVEandTE (VE, TE) end)
```
with `recDatBind` choosing `t = freshTyName (tycon, k, true)` from a global
counter (HaMLet's `Stamp`); `t notin T of C` is then a test that cannot fail.

Rule 99 (state threaded `s -> s1 -> s2`, the fresh address read off the state):

```sml
               (* [Rule 99]  s, E |- exp => ref, s'   s', E |- atexp => v, s''   a notin Dom(mem of s'') *)
               let val _       = which := "99"
                   val (v, s2) = evalAtExp s1 E atexp
                   val a       = freshAddr s2                 (* 1 + the largest address in mem of s2 *)
               in (Addr a, insertAddr (s2, a, v)) end      (* a, s'' + {a |-> v} *)
```

Rule 130 (the optional premise under the state convention: `s'` then `s''`):

```sml
      (* [Rule 130]  en notin ens of s   s' = s + {en}   <s', E |- exbind => VE, s''> *)
      R "130" (cj "E" (ppExBind exbind) showVE) (fn () =>
      let val en        = freshExName (s, vid)
          val s'        = insertExName (s, en)
          val (VE, s'') = case exbind_opt of NONE => (Map.empty, s') | SOME exbind' => evalExBind s' E exbind'
      in (Map.insert (VE, vid, (ExVal (ExName en), IS.e)), s'') end)
```

Rules 102/103 (Rec, the match result as `orFAIL`, the packet carrying `s3`):

```sml
         | FcnClosure (match, E', VE) =>
             let val _       = which := "102"
                 val (v, s2) = evalAtExp s1 E atexp
             in case evalMatch s2 (plusVE (E', Rec VE), v) match of   (* E' + Rec VE, v |- match => v'/FAIL *)
                  (RES v', s3) => (* [Rule 102] *) (v', s3)
                | (FAIL, s3)   => (* [Rule 103]  => [Match] *)
                    ( which := "103"
                    ; Trace.raiseAs "103" (...) (Pack (ExName enMatch, s3)) )
             end
```

The exception convention is nothing in the source and everything in the trace:
a packet raised in rule 107 climbs through 94 and 96 as

    [rule 107] s, E |- raise E 7 => [E 7], s(mem={}, ens={Match,Bind,E})
  [rule 94] => [E 7], s(mem={}, ens={Match,Bind,E})   (exception convention)
[rule 96] => [E 7], s(mem={}, ens={Match,Bind,E})   (exception convention)

until rule 104's `handle` (the exemption) hands it to 105. The state convention
is the 123 `s_i` names; the trace prints the state after every conclusion.

## 5. One-rule LaTeX

There is nothing to typeset from: the rule is the code, and the code has
parameter order, unification calls, `which` refs and a trace wrapper in it.
The only way the book's text can travel with the clause is a literate comment
beside it. The file carries two such blocks and a 28-line extractor that reads
its own source and prints them:

```
\inferrule[15]{U = tyvars(tyvarseq) \\ C + U \vdash valbind \Rightarrow VE VE' = Clos_{C,valbind} VE U \cap tyvars VE' = \emptyset}{C \vdash \mathbf{val} tyvarseq valbind \Rightarrow VE' \;\mathrm{in}\; Env}
\inferrule[54]{B \vdash strexp \Rightarrow E B(funid) \geq (E'', (T')E'), E \succ E'' \\ (tynames E \cup T of B) \cap T' = \emptyset}{B \vdash funid ( strexp ) \Rightarrow E'}
```

What a doc backend would need: a comment grammar (premises, `---`, conclusion,
metavariable classes for italics/subscripts, the option brackets), a
token-level mapping from ASCII to the book's symbols, and, crucially, nothing
that checks the comment against the clause: `(*@rule 15 ... @*)` can say
anything. HaMLet's own convention is thinner still: `(* [Rule n] *)` names the
rule and the reader opens the book.

## 6. Did it run

Yes, with MLton (`mlton -output tools/p4-run/n-p4 specimens/N-P4-hamlet.sml`,
clean) and with SML/NJ (`sml N-P4-hamlet.sml < /dev/null`, identical output
after one type annotation for a flex record). All six programs elaborate and
evaluate; the prelude (`not`, `length`, `map` as SML source) runs through the
same rules with the trace off:

| program | static result | dynamic result | rule instances |
|---|---|---|---|
| 1 `val id = fn x => x; val p = (id 1, id true)` | `id : forall 'a. 'a -> 'a`, `p : int * bool` | `p = (1, true)` | 64 |
| 2 `datatype 'a opt = None \| Some of 'a; val x = Some 3; val y = case x of ...` | `TE {opt |-> Lambda 'a. 'a opt/8 ...}`, `y : int` | `y = 3` | 75 |
| 3 `exception E of int; val r = (raise E 7) handle E n => n + 1; val r2 = ...` | `E : int -> exn (e)`, `r : int` | `r = 8`, `r2 = 2`, ens gains `E` | 101 |
| 4 `val c = ref 0; val u = c := 1; val v = case c of ref x => x` | `c : int ref`, `v : int` | `c = a1`, mem `a1 |-> 1`, `v = 1` | 84 |
| 5 `fun fact n = if n < 1 then 1 else n * fact (n - 1); val f5 = fact 5` | `fact : int -> int` | `f5 = 120` | 353 |
| 6 `functor F (X : sig type t val x : t end) = ...; structure S = ... : ...; structure R = F (S); val z = R.y` | `F |-> ({t/9})(...)`, `R |-> VE {y : t/10}`, phi = `{t/9 |-> t/10}` | `z = A` | 104 |

The trace (`tools/p4-run/run.log`, 783 lines) prints each conclusion after its
premises, indented by depth, so it reads as the derivation tree; the types in
it are as solved at that moment (rule 34 prints `'_25`, rule 15 prints the
closed scheme), which is the price of printing while inferring.

## 7. The three headroom rules

**H-lazy** (a suspension in the state; `tau susp`; force-and-update):

```sml
(* objects *)  datatype Val = ... | Susp of Addr                              (* a |-> (exp, E) in mem *)
type State = {mem : (Addr * Val) list, thunks : (Addr * (Exp * Env)) list, ens : ExName list}
(* static *)   val tSusp = freshTyName ("susp", 1, false)
    | elabExp C (DELAYExp exp) = R "L1" ... (fn () => consType ([elabExp C exp], tSusp))
    | elabExp C (FORCEExp exp) = R "L2" ... (fn () =>
        let val tau = guess false in unifyOr "force" (elabExp C exp, consType ([tau], tSusp)); tau end)
(* dynamic *)
    | evalExp s E (DELAYExp exp) =      (* [Rule L3]  a notin Dom(mem of s) *)
        let val a = freshAddr s in (Susp a, insertThunk (s, a, (exp, E))) end
    | evalExp s E (FORCEExp exp) =      (* [Rule L4]  s, E |- exp => a, s'   s'(a) = (exp', E')   s', E' |- exp' => v, s''  => v, s'' + {a |-> v} *)
        let val (v0, s1) = evalExp s E exp
            val a = case v0 of Susp a => a | _ => raise Error "runtime type error: suspension expected"
        in case findThunk (s1, a) of
             SOME (exp', E') => let val (v, s2) = evalExp s1 E' exp' in (v, insertAddr (s2, a, v)) end
           | NONE => (valOf (findAddr (s1, a)), s1)                       (* [Rule L5] already forced *)
        end
```
Cost outside the 5 new clauses: 2 syntax constructors and 2 printer clauses;
1 `Val` constructor and 2 printer/equality clauses; the new state component
touches every `State` record literal and projection (`freshAddr`, `insertAddr`,
`insertExName`, `showState`, `s0`: 5 sites) plus 2 new helpers; 1 tyname in
the initial basis. About 16 lines changed, 25 added. The exception convention
under forcing is free in SML: a packet raised while forcing propagates with
`s2`, and the thunk is left unforced (Launchbury's choice; memoising the
packet would be 2 more lines in L4).

**H-applicative** (rule 54 with `(T')E'` named from the argument; `functor`
specs):

```sml
(* one new Basis component: the applications made so far *)
type Basis = {T : TyNameSet, F : FunSig Map.map, G : Sig Map.map, E : Env,
              A : ((FunId * TyName list) * (TyNameSet * Env)) list ref}
    | elabStrExp B (APPStrExp (funid, strexp)) =     (* [Rule 54']  F(A) twice gives equal t *)
      let val E = elabStrExp B strexp
          val (T_f, (E_f, (T_f', E_f'))) = findFunId (B, funid)
          val (E'', phi) = sigMatch (E, (T_f, E_f))
          val key = (funid, List.map (fn t => tynameOfType (#2 (valOf (findRealisation (phi, t))))) T_f)
      in case List.find (fn (k, _) => k = key) (!(#A B)) of
           SOME (_, (T', E')) => E'                                        (* the same names as last time *)
         | NONE => let val r = sigRename (T_f', realiseE phi E_f')
                   in #A B := (key, r) :: !(#A B); #2 r end
      end
    | elabSpec B (FUNCTORSpec (funid, strid, sigexp, sigexp')) =           (* functor funid : funsigexp *)
      ... elabFunBind-shaped: (T)(E, (T')E') into an F component of the signature's E ...
```
Cost: the key is only sound when the functor's argument signature has type
names to key on (a functor over `val`s alone would still generate); the
`Basis` record gains a field, which touches `Cof`, `oplusEB`, `plusTB`,
`plusFB`, `B0` (5 sites); the functor spec needs an `F` component in `Env`
(the static `Env` datatype and its 11 constructor/pattern sites, `plusE`,
`tynamesE`, `realiseE`, `enriches`, `matchE`) or a parallel map in `Sig`. About
10 lines for the new rule, 20-40 for the spec depending on where F lives.

**H-effect** (`C |- exp => tau ! eps`, rows `{exn, ref | rho}`, Clos over row
variables):

```sml
datatype Type' = TyVar of TyVar | RowType of ... | FunType of Type * Effect * Type | ...
and Effect' = EffRow of string list * Effect option | EffVar of int | EffDet of Effect
withtype Type = Type' ref and Effect = Effect' ref
    | elabExp C (APPExp (exp, atexp)) =                                    (* [Rule 8']  eps = eps1 U eps2 U latent *)
      let val (tau_exp, eps1) = elabExp C exp
          val (tau', eps2)    = elabAtExp C atexp
          val tau = guess false  val eps = guessEff ()
      in unifyOr "application" (tau_exp, fnT (tau', eps, tau)); (tau, unionEff [eps1, eps2, eps]) end
    | elabExp C (RAISEExp exp) =                                           (* [Rule 11']  ! {exn | rho} *)
      let val (tau_exp, eps) = elabExp C exp in unifyOr "raise" (tau_exp, tauExn); (guess false, unionEff [eps, effRow ["exn"]]) end
    | elabExp C (HANDLEExp (exp, match)) =                                 (* [Rule 10']  the handler removes exn *)
      ... (tau, unionEff [removeEff ("exn", eps), eps_match]) ...
```
Cost: every static clause that returns a type returns a pair (rules 1-14 and
the 5 pattern-side uses through 25: 22 clauses change their result and their
`cj` printer); `unify` gets an effect-row case with row variables (~15 lines);
`tyvarsType`, `undetType`, `tynamesType`, `substTyVars`, `realiseType`,
`typeEquals`, `showType`, `occurs`, `makeEquality` learn the third field of
`FunType` and the `Effect` tree (9 functions, ~25 lines); `Clos` generalises
effect variables as a second kind of bound variable (scheme becomes
`TyVar list * EffVar list * Type`, touching `instance`, `generalises`,
`showScheme`, the initial basis' 15 schemes); `fnT` gets a third argument at
its 12 call sites. About 80-100 lines outside the rewritten rules, i.e. the
second output is cheap in the rules and expensive in the objects.

## Closing: what the shallow embedding gives and what it costs

It runs, today, under two compilers, with no engine between the rule and the
machine: 88 rules became 400 lines of clauses, every premise a `val`, every
side condition a `check`, and six programs produced the book's values and
types with a trace that is the derivation. It is certain in the sense that
matters for an implementation: HaMLet is the proof that this discipline scales
to the whole Definition, and the file's structure is HaMLet's.

What it costs, against runespec's goals: the rule text is gone, replaced by
code that fixes modes, parameter order, the point of closure, the order of
side conditions, the dispatch on a premise's outcome, the state names and the
error messages (about 300 annotation sites counted above) with nothing marking
which of these the book said and which the implementer chose. For the PDF
there is nothing to typeset but a comment that no tool checks. For provers
there is a program, not a relation: the rule as a function is one direction of
the rule, with unification standing in for equality. For derivations there is
a trace printed while inferring, not a derivation object (the grok P4 shape
stores derivations but then cannot infer). For self-specification the 841 lines
of objects and operations are not specified at all, only written, and each
headroom rule reopens them: H-effect changes 9 traversal functions before it
changes a rule.

## Note: the other P4 shape (/home/ruud/spec/lang/grok-4.6/sml/09-stat-core.sml)

Five lines on how it differs: (1) it is a derivation datatype, one constructor
per rule with every object of the rule as a field (`ElabExpApp of context *
expElab * atexpElab * ty * ty`), plus `ok*` checkers that test a supplied
tree against the rule's equations and side conditions; (2) there is no
inference: no unification, no fresh variables, no instantiation search, so the
book's "sigma > tau for some tau" becomes an equality test on a tau someone
else chose; (3) HaMLet's shape is the inference function and has no
derivation object at all, only this trace; (4) grok's shape keeps the rule's
objects visible in the book's order and can be checked by hand, but cannot
run a program, and its trees must come from a P4-style inferencer; (5) it
spends 764 lines on the static core alone (a datatype of about 50 constructors
and its checkers), against 307 + 332 here for the static core with its objects.
