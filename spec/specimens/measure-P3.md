# measure-P3: the rewriting paradigm (K, PLT Redex) against the README protocol

(Paths. `tools/...`, `../tools/...`, `research/...`, `logs/...`,
`proto/...` and `$D` in this file are relative to
`~/.cache/claude-rune-drafts/runespec/`, the drafts directory of the
session of 2026-10-07, where the built tool copies, the run scripts and
the logs stay (see README.md, "The tool copies"); `specimens/` and
`../../specimens/` there are this directory, `spec/specimens/` of the
Rune tree.)

Files: `N-P3-k.k` (716 lines) + `N-P3-k.md`; `N-P3-redex.rkt` (1286 lines).
Neither tool was installed; nothing ran. Reference: `N-H1.rs` (829 lines,
88 rules). Counting convention: a "rule line" is a line of the clause/rule
that encodes the book's rule (K: `rule`/`context` lines, continuation lines
included; Redex: every line of the clause including the bar), excluding
engine helpers (`[eng]`), `syntax`/`define-metafunction` declarations and
comments. Markers `// [n]` / `;; [n]` in the files let the counts be redone
with awk.

## 1. Lines per rule

K (170 lines / 88 rules; 7 and 96 are sort injections, 0 lines):

    1:1 2:2 3:2 4:2 5:1 6:2 7:0 8:1 10:1 11:1 12:1 13:1 14:4 15:4 17:5 20:1 23:1
    24:2 25:6 26:6 28:5 29:6 30:6 32:1 33:1 34:2 35:3 37:1 40:1 41:3 42:3 43:6
    44:1 46:1 47:1 | 50:1 52:1 54:4 86:6 | 90:1 91:1 93:1 94:1 96:0 97:1 98:1
    99:1 100:1 101:1 102:2 103:1 104:1 105:2 106:1 107:1 108:1 109:2 110:1 111:1
    112:2 113:1 114:1 116:1 119:1 122:1 123:2 124:4 125:1 126:1 128:2 129:2 130:4
    132:1 133:1 134:1 135:2 136:2 137:2 139:1 143:1 144:2 145:2 146:2 147:2 148:2
    149:2 | 150:1 154:4
    static Core 85, Modules 17, dynamic Core 68.  Derived forms: 19.

Redex (422 lines / 88 rules, plus 40 lines / 12 clauses for the exception
convention, listed separately):

    1:2 2:4 3:5 4:5 5:3 6:7 7:3 8:5 10:4 11:4 12:3 13:7 14:5 15:7 17:6 20:3 23:2
    24:4 25:9 26:5 28:15 29:12 30:12 32:3 33:2 34:4 35:5 37:3 40:3 41:7 42:4
    43:11 44:2 46:4 47:4 | 50:3 52:4 54:6 86:12 | 90:2 91:3 93:4 94:3 96:3 97:4
    98:4 99:5 100:4 101:4 102:5 103:5 104:3 105:4 106:4 107:3 108:2 109:3 110:3
    111:4 112:4 113:3 114:3 116:3 119:3 122:2 123:4 124:9 125:8 126:3 128:7
    129:10 130:18 132:2 133:3 134:3 135:3 136:4 137:5 139:3 143:3 144:4 145:4
    146:4 147:4 148:5 149:9 | 150:3 154:5
    static Core 184, Modules 33, dynamic Core 205.  Derived forms: 12.
    Exception-convention clauses: 93-p:3 app-p:7 107-p:3 114-p:3 123-p:7
    124-p:11 126-p:3 154-p:3 = 40.

Why Redex is 2.5x K per rule: each clause repeats the whole conclusion and
each premise is a full judgement with all its positions (C, phrase, result,
Cs; s, E, phrase, r, s'); each `<...>` option is a second clause (13, 25,
28, 29, 30, 43, 86, 124, 125, 128, 129, 130, 149: the book's one rule is
2-4 clauses). K's rule is one line because the context and the sub-phrase
results are implicit (cells, heating), i.e. K's brevity is bought with the
annotations of item 2.

## 2. Annotations beyond the book

K (counts over `N-P3-k.k`):
* 13 strictness attributes on productions + 11 `context` declarations
  (evaluation order, differing per semantics for handle/fn/mrule/val/valbind).
* 26 `[macro]` attributes (derived forms, options, `op`).
* 55 `[eng]` lines: frames (`restoreC`, `restoreEnv`, `valClose`, `mruleBody`,
  `arrowFrom`, `vbExp`, `vbUnify`, `vbRest`, `plusVEL`, `dbRest`, `dbJoin`,
  `conOf`, `conRest`, `exOf`, `exRest`, `conPat`, `typedPat(2)`, `layered`,
  `freshen`, `funClose`, `funRest`, `plusF`, `appFrame`, `handleFrame`,
  `rethrow`, `orElse`, `mrBody`, `andBind`, `layer`, `applyFunctor`, `restoreB`,
  `elabPat`, `matchPat`, `matchv`, `bindTyNames`, `datatypeDone`,
  `tynamesIn`, `recCheck`, `recUnify`), the packet rule, the FAIL rule, glue.
* 21 lines of unification (`=T=`), 2 engine cells (`<mgu>`, `<nextUv>`),
  11 `<nextUv>` increments, 7 `!N:Int` fresh names.
* Premise reorderings / rewrites: 17 (pre-pass for the circular TE); 26 (VE
  guessed with fresh uv's, then equated); 28 (`t` from `C(tycon)` instead
  of chosen); 4, 14, 26 (`tynames ... subset T of C` checked on the
  partially solved form at the time the frame fires, not on the final
  solved form: a reading the book leaves open); 25 (pat before exp, as the
  book's premise order; the unification is a third step).
* Cell discipline: 5 static cells, 5 dynamic cells; the `<C>` cell is a term
  `ctx(T,U,E)` saved/restored by frames (13 restores).
* 26 `//?` lines of syntax I could not verify (contexts with holes in
  non-first positions, empty productions, symbolic id tokens, `wildPat`,
  functions in macro RHS, result-sort injections into every phrase sort).
* Clause order: irrelevant except `[owise]` (1 use, `recAux`).

Redex (counts over `N-P3-redex.rkt`):
* 32 `#:mode` + 32 `#:contract` declarations (every judgement, including
  `unify`/`uh`); modes fix the premise order (left-to-right, "no guessing").
* 30 `where` premises and 33 `side-condition` premises in clauses; 21
  unquoted Racket escapes (`,(fresh-uv)`, `,(inst ...)`, `,@` splices,
  `,(apply append ...)`).
* 81 metafunctions (316 lines) + 40 lines of unification/substitution.
* One extra output `Cs` on all 15 static judgements; `r ::= v p` and
  `vf ::= VEd FAIL` and `any` as result sorts (the book's `v/p`, `VE/FAIL`).
* 12 exception-convention clauses (40 lines) and 156 occurrences of threaded
  state variables `s_i`; the "r not v" trick where a last premise passes
  through (93, 94, 96, 102, 105, 109-112, 150, 154: no p-clause needed).
* Premise reorderings: 17 (skeleton pre-pass), 26 (guess, then `eq-VE`), 28
  (`t` from `C-tycon`), 54 (phi before renaming), 15 (`mgu` before Clos).
* 14 `; ?` lines of uncertain syntax (mostly `,@` in templates and reuse of
  `VE+` on non-VE maps, both easily fixed).
* Clause order: irrelevant for judgment forms (all clauses tried, depth
  first); relevant for metafunctions (`mgu`'s `#f` fallback, `desugar`'s
  catch-all, `C-vid`'s `#f`).

## 3. Built-ins

K: 23 `[builtin]` declarations with no body: `lookupVId`, `lookupTyCon`,
`inDomC`, the 8 `tyvars`/`tynames` functions, `substTy`, `arity`/`admitsEq`
tables, `maximiseEq`, `nonexpansive`, `sigMatch`, `funMatch`, `applyReal`,
`renameTn`, `occurs`, `applyMgu`, `initC`/`initE`/`initB`, `lookupV`,
`inDomE`, `apply` (2 cases written), `cutdown`, `lookupF`, `basisPlusStr`,
`isConvOf`/`isExvOf`/`isExVal`. Written out: `Clos` (3 lines), `Clos VE`
(2), `Rec` (4), `typeApp` (1), unification (21). K's own: `Map`/`Set`/`Int`
with `[_ <- _]`, `in_keys`, `|Set`, `-Set`, `<=Set`; `!N`; strictness;
configuration abstraction; `[owise]`. K has no usable `mgu` today: the
tutorial's `T = T => .K` + `?T` needs the symbolic backend and is marked
obsolete; `unification.k` is a set of `[impure]` hooks for that backend.

Redex: nothing is built in; everything is a metafunction (81) or a Racket
escape. Honest stubs: `sig-match`, `fun-match` (`error "builtin"`),
`maximise-equality`, `cutdown`, `apply-real-E` (identity), `arity` (a hash
filled by rule 17's skeleton: a side effect), `VE+` (a Racket hash fold).
Written out: `Clos` (7 lines, with the value restriction and the applied
substitution), `Rec` (5), `inst` (Racket, 4), `unify` (40), `type-app`,
`subst-τ`, `tyvars`/`tynames` (6 metafunctions, 25 lines), `nonexpansive`
(11). Redex's own: `redex-match?` in side conditions, `judgment-holds`
inside `mgu`, `racket/set`. `variable-not-in` was not usable for freshness
(see 4).

## 4. Fresh names, state, conventions: the rules as written

Rule 17 (fresh TyName), K:

    rule <k> datatype DB => bindTyNames(DB) ~> DB ~> datatypeDone(C) ...</k> <C> C </C>
    rule <k> bindTyNames(TVS TC = _ and DB) => bindTyNames(DB) ...</k>
         <C> C => oplusTE(C, TC |-> (Lambda tyvarList(TVS) . con(tyvarTypes(TVS), tn(!N:Int)), .Map)) </C>
    rule <k> dbres(VE, TE) ~> datatypeDone(C) => env(.Map, maximiseEq(TE), VE) ...</k> <C> _ => C </C>

`t notin T of C` is `!N`: K's global fresh counter; `T of C` plays no part
in freshness. The book's rule is three K rules because `TE` is on both
sides of its turnstile.

Rule 17, Redex:

    [(where TE_0 (tyname-skeleton C datbind))
     (⊢datbind (C⊕TE C TE_0) datbind (VE TE) Cs)
     (side-condition (all-notin (ran-tynames TE) (T-of C)))
     (where TE_1 (maximise-equality TE))
     -------------------------------------------- "17"
     (⊢dec C (datatype datbind) (env () TE_1 VE) Cs)]

`tyname-skeleton` draws `(tn n)` from a Racket counter (impure: metafunctions
are cached, so the counter lives in a `where` with `,(fresh-tn)` inside a
`side-condition` that also fills the arity table). The book's side
condition is kept as a check after the fact. There is no `fresh` in
`define-judgment-form` (it exists only in `reduction-relation`), and
`variable-not-in` needs a term containing every name already chosen, which
two sibling premises do not share (let-poly.rkt threads a continuation to
get exactly that).

Rule 99 (ref, state), K:

    rule <k> (refV V:Val):Exp => addr(!N:Int) ...</k> <mem> M => M[addr(!N) <- V] </mem>

`s, s', s''` are gone: the `<mem>` cell is the state and K threads it; the
two premises (`exp => ref`, `atexp => v`) are the `seqstrict` of
application. `a notin Dom(mem of s'')` is `!N`.

Rule 99, Redex:

    [(⇓exp s DE exp ref s_1)
     (⇓atexp s_1 DE atexp v s_2)
     (where a (fresh-a s_2))
     -------------------------------------------- "99"
     (⇓exp s DE (app exp atexp) a (s+a s_2 a v))]

This is the book's rule 99 verbatim, with `a notin Dom(mem of s'')` made
deterministic (`fresh-a` = max address + 1, a pure metafunction on `s_2`).
State threading is explicit and costs one metavariable per premise.

Rule 130 (fresh ExName), K:

    rule <k> VID and EB => EB ~> plusVEL(VID |-> (en(!N:Int), e)) ...</k>  <ens> S => S |Set SetItem(en(!N)) </ens>

(one of four productions). `en notin ens of s` is `!N`; `s' = s + {en}` is
the `<ens>` update; the `<s', E |- exbind => VE, s''>` premise is the
`EB ~> plusVEL(...)` continuation.

Rule 130, Redex:

    [(where en (fresh-en s))
     (where s_1 (s+en s en))
     (⇓exbind s_1 DE exbind VEd s_2)
     -------------------------------------------- "130b"
     (⇓exbind s DE (vid and exbind) (VE+ ((vid (en e))) VEd) s_2)]

The book's two side conditions are two `where`s, in the book's order; four
clauses for the four option combinations (18 lines).

Rule 102 (closures), K:

    rule <k> (clos(M, E', VE) V:Val):Exp => matchv(M, V) ~> appFrame(E) ...</k> <env> E => plusVE(E', recVE(VE)) </env>
    rule <k> V':Val ~> appFrame(E) => V' ...</k> <env> _ => E </env>

The context change `E' + Rec VE` is a cell update plus a frame that undoes
it; rule 103 is `FAIL ~> appFrame(E) => [enMatch]`.

Rule 102, Redex:

    [(⇓exp s DE exp (clos match DE_1 VEd) s_1)
     (⇓atexp s_1 DE atexp v s_2)
     (⇓match s_2 (E+VE DE_1 (Rec VEd)) v match r s_3)
     -------------------------------------------- "102"
     (⇓exp s DE (app exp atexp) r s_3)]

The book's rule, with `r` (not `v'`) so that a packet from the match
passes through without a p-clause.

The two conventions:
* K: the state convention is configuration abstraction (0 lines/rule); the
  exception convention is one rule
  `rule <k> [EV] ~> (KI:KItem => .K) ...</k> requires notBool isHandleFrame(KI)`,
  with rule 104's exemption as the `isHandleFrame` test. The `/FAIL` of
  patterns is likewise one rule `FAIL ~> (_:PatFrame => .K)`.
* Redex: both expanded by hand. State: every dynamic judgement has `s` in
  and `s'` out, premises chained `s -> s_1 -> s_2` (156 state-variable
  occurrences); pattern judgements take `s` in only (148 reads it, no rule
  writes it). Packets: 12 clauses (93, app x2, 107, 114, 123 x2, 124 x3, 126,
  154), 40 lines; vacuous for 119/130 (an exbind cannot raise). Each
  p-clause re-derives the premises before the raising one: with judgment
  forms evaluated depth-first, every application re-evaluates its function
  part up to three times (97-103 share it, plus app-p2), so evaluation is
  exponential in nesting depth unless the clauses are merged into one with
  a result sort `r` and a metafunction dispatch (which is no longer the
  book's rule).

## 5. Rules 15 and 54 typeset

The book (statcor.tex / statmod.tex were not available locally; the LaTeX
below is a sketch from the extracted text):

    \frac{\begin{array}{c} U = \tyvars(\tyvarseq) \\
      C + U \vdash \valbind \Rightarrow \VE \qquad
      \VE' = \Clos_{C,\valbind}\VE \qquad U \cap \tyvars\,\VE' = \emptyset \end{array}}
    {C \vdash \VAL\ \tyvarseq\ \valbind \Rightarrow \VE'\ \In\ \Env}\ (15)

    \frac{\begin{array}{c} B \vdash \strexp \Rightarrow E \\
      B(\funid) \geq (E'', (T')E'),\ E \succ E'' \\
      (\tynames\,E \cup T\ \of\ B) \cap T' = \emptyset \end{array}}
    {B \vdash \funid\,(\,\strexp\,) \Rightarrow E'}\ (54)

K: there is no typesetting; the rule is its source text, and it is not the
book's rule but two or three rewrites:

    rule <k> val TVS VB:ValBind => VB ~> valClose(TVS, VB, C) ...</k> <C> C => plusU(C, tyvarsSeq(TVS)) </C>
    rule <k> ve(VE) ~> valClose(TVS, VB, C) => env(.Map, .Map, clos(C, VB, applyMguVE(M, VE))) ...</k>
         <C> _ => C </C> <mgu> M </mgu>
         requires tyvarsSeq(TVS) intersectSet tyvarsVE(clos(C, VB, applyMguVE(M, VE))) ==K .Set

    rule <k> FID ( E:Env ) => freshen(applyRealT(funMatch(T, EF, E), TP), applyReal(funMatch(T, EF, E), EP)) ...</k>
         <F>... FID |-> (T) (EF, (TP) EP) ...</F>
    rule <k> freshen(SetItem(TN) Ts, E) => freshen(Ts, renameTn(E, TN, tn(!N:Int))) ...</k>
    rule <k> freshen(.Set, E) => E ...</k>

A reader can recover rule 15 from the pair (the first rule is "C + U", the
second is "Clos and the side condition"), but nothing prints it. K 3.x's
`kompile --pdf` would have printed exactly these rewrites with cells drawn
as bubbles, not the book's inference rule.

Redex (`render-judgment-form` with `judgment-form-cases '("15")` and the
compound rewriters in the file; premises in one row, bar, conclusion,
name at right; sketch):

    U = tyvars(tyvarseq)   C + U ⊢ valbind ⇒ VE ∣ Cs   S = mgu(Cs)   VE₁ = Clos C,valbind VE [S]   U ∩ tyvars VE₁ = ∅
    ───────────────────────────────────────────────────────────────────────────────────────────────── [15]
                        C ⊢ (val tyvarseq valbind) ⇒ ((), (), VE₁) ∣ Cs

    B ⊢ strexp ⇒ E ∣ Cs   (funsig T E_F (sig T₁ E₁)) = B(funid)   S = φ with E ≻ φ(E_F), Supp φ ⊆ T   (T₂ E₂) = T₁ fresh in φ(E₁)
    ─────────────────────────────────────────────────────────────────────────────────────────────────────────── [54]
                                     B ⊢ (fapp funid strexp) ⇒ E₂ ∣ Cs

The book's four premises of 15 are there plus one engine premise
(`S = mgu(Cs)`) and one engine output (`∣ Cs`) in every judgement; 54's
`≥`/`≻` premise is two `where`s and its side condition is the renaming
premise. Without the 13 rewriters supplied in the file, every judgement
and metafunction prints as an s-expression
(`(⊢dec C (val tyvarseq valbind) (env () () VE_1) Cs)`); `where` prints
as `pat = term`, `side-condition` prints the Racket expression. The output
is a pict (PDF/PS via `render-judgment-form ... file`), not LaTeX; the
layout (one row of premises, sans-serif metafunction names, subscripts
from `_1`) is Redex's, not the book's.

## 6. Would it run

K: no. Needs K 7.x (`kup install k`), then
`kompile N-P3-k.k --main-module SML-N-STATIC --syntax-module SML-N-SYNTAX`
and the same for `SML-N-DYNAMIC`, then `krun prog.sml`. Missing: the bodies
of 23 builtins (lookups through `SE`, `tyvars`/`tynames`, substitution,
`sigMatch`/`funMatch`, `initC`/`initE`), the 26 `//?` lines (K's contexts
with holes in non-first positions, empty productions, symbolic ids, result
sorts injected into every phrase sort: the last will produce parse
ambiguities and must become a separate program-syntax module), and
`maximiseEq`. With those filled, the Core calibration programs (let, fn,
datatype, exception, ref, handle, the initial basis via `apply`) run on
`SML-N-DYNAMIC`; `SML-N-STATIC` infers their types; modules need sigexp
elaboration, which is outside N. Expect to fight K's parser for a day on
`Exp AtExp` juxtaposition against `Dec Dec`.

Redex: no. Needs Racket + `redex`. Missing: 2 `error` stubs (`sig-match`,
`fun-match`), 14 `; ?` lines (`,@` splices in templates must be `(∪ ...)`
calls; `VE+`'s contract must be `any`; `u-orient`'s `redex-match?` and
rule 145/147's are fine), `maximise-equality`. With those, `judgment-holds
(⊢dec C0 dec E Cs)` and `(⇓dec s0 E0 dec r s)` run the Core programs, and
`build-derivations` gives their derivation trees; performance is
exponential in the nesting of applications (item 4), so the calibration
programs that nest `map`/`print` deeply will be slow or need the merged
clauses. Modules as for K.

## 7. The headroom rules

### H-lazy

K (new lines ~12; existing rules changed: 0):

    syntax Type ::= Type "susp"                                    // static
    syntax Exp  ::= "delay" Exp | "force" Exp [strict]
    context delay HOLE
    rule <k> delay T:Type => T susp ...</k>
    rule <k> force T:Type => T =T= (uv(N) susp) ~> uv(N) ...</k> <nextUv> N => N +Int 1 </nextUv>
    syntax Val ::= susp(Exp, DEnv)                                 // dynamic: a |-> (exp, E) in mem
    rule <k> delay X:Exp => addr(!N:Int) ...</k> <env> E </env> <mem> M => M[addr(!N) <- susp(X, E)] </mem>
    rule <k> force A:Addr => V ...</k> <mem>... A |-> V:Val ...</mem> requires notBool isSusp(V)
    rule <k> force A:Addr => X ~> update(A) ~> restoreEnv(E0) ...</k> <env> E0 => E </env> <mem>... A |-> susp(X, E) ...</mem>
    rule <k> V:Val ~> update(A) => V ...</k> <mem>... A |-> (_ => V) ...</mem>
    syntax KItem ::= update(Addr)

The new state component is the range of `<mem>` (or a new `<susps>` cell:
1 line, 2 rules mention it). The exception convention under forcing is
free: the packet rule discards `update(A)` and `restoreEnv(E0)`, so the
suspension stays unforced and the handler's frame restores the env. The
`delay` must not be `strict` (its argument is not evaluated): one line of
care.

Redex (new lines ~22; existing lines changed: 4):

    (exp ::= .... (delay exp) (force exp))   (τ ::= .... (susp τ))
    (mv ::= v (susp exp DE))   (mem ::= ((a mv) ...))            ; the new state component
    [(⊢exp C exp τ Cs) --- "L1" (⊢exp C (delay exp) (susp τ) Cs)]
    [(⊢exp C exp τ_1 Cs) (where τ ,(fresh-uv)) --- "L2" (⊢exp C (force exp) τ ((τ_1 = (susp τ)) ,@Cs))]
    [(where a (fresh-a s)) --- "L3" (⇓exp s DE (delay exp) a (s+a s a (susp exp DE)))]
    [(⇓exp s DE exp a s_1) (where v (s-at s_1 a)) --- "L4" (⇓exp s DE (force exp) v s_1)]
    [(⇓exp s DE exp a s_1) (where (susp exp_1 DE_1) (s-at s_1 a))
     (⇓exp s_1 DE_1 exp_1 v s_2) --- "L5" (⇓exp s DE (force exp) v (s+a s_2 a v))]
    [(⇓exp s DE exp a s_1) (where (susp exp_1 DE_1) (s-at s_1 a))
     (⇓exp s_1 DE_1 exp_1 p s_2) --- "L5-p" (⇓exp s DE (force exp) p s_2)]   ; forcing raises: s_2 keeps the suspension
    [(⇓exp s DE exp p s_1) --- "L4-p" (⇓exp s DE (force exp) p s_1)]

Changed outside: the contracts of `s-at`, `s+a`, `fresh-a` (`v` -> `mv`)
and the `mem` grammar; rule 148's `(where v (s-at s a))` now fails on a
suspension (correct: no rule). Two of the seven new clauses are the
exception convention.

### H-applicative

K (1 alternative rule for 54 + 3 lines; the Basis component: 17 lines
with `env(` in 25 places change arity):

    syntax TyName ::= tnApp(FunId, Set, Int)                       // t' named from tynames of the argument
    rule <k> FID ( E:Env ) => stamp(FID, tynamesEnv(E), applyRealT(funMatch(T, EF, E), TP), applyReal(funMatch(T, EF, E), EP)) ...</k>
         <F>... FID |-> (T) (EF, (TP) EP) ...</F>                  // replaces rule 54's freshen(...)
    syntax Env ::= stamp(FunId, Set, Set, Env) [function]
    rule stamp(FID, TA, SetItem(tn(I)) Ts, E) => stamp(FID, TA, Ts, renameTn(E, tn(I), tnApp(FID, TA, I)))
    rule stamp(_, _, .Set, E) => E
    // functor funid : funsigexp as a spec: a structure's Env carries a functor env
    syntax Env ::= env(Map, Map, Map, Map)                          // (SE, TE, VE, FE)

`F(A)` twice yields equal `tnApp(F, tynames A, i)`; `!N` is not used. The
new Basis component is the costly half: `env/3` -> `env/4` touches 17 lines
(25 occurrences: `plusVE`, `oplusTE`, `plusEnv`, rules 15, 17, 20, 23, 86,
the sigexp result and `initC`), plus `lookupVId`/`tynamesEnv` bodies.

Redex (1 alternative clause + 1 metafunction; Basis component: 19 lines
with `(env ` in 24 places):

    (t ::= .... (tn-app funid T natural))
    (define-metafunction SML-N stamp : funid T (t ...) E -> (T E)
      [(stamp funid T_A () E) (() E)]
      [(stamp funid T_A ((tn natural) t ...) E)
       ((t_f t_r ...) E_r) (where t_f (tn-app funid T_A natural))
       (where ((t_r ...) E_r) (stamp funid T_A (t ...) (rename-tn-E (tn natural) t_f E)))])
    [(⊢strexp B strexp E Cs)
     (where (funsig T E_F (sig T_1 E_1)) (B-funid B funid))
     (where S (fun-match T E_F E))
     (where (T_2 E_2) (stamp funid (tynames-E E) T_1 (apply-real-E S E_1)))
     -------------------------------------------- "54-app"
     (⊢strexp B (fapp funid strexp) E_2 Cs)]
    (E ::= (env SE TE VE F))                                          ; the new component

Changed outside: 19 lines (the `env` patterns in `C-vid`, `C-tycon`,
`C+VE`, `C⊕TE`, `E+`, `tyvars-E`, `tynames-E`, `apply-S-C`, `C-of-B`,
`B⊕E`, rules 15, 17, 20, 23, 86 x2); plus `funbind` must be allowed in
`strdec` (grammar, 1 line) and rule 86 must be reachable from a structure
body (1 clause, outside N). Same shape of cost as K: the data type is open
in neither.

### H-effect

K: the result of every expression rule becomes `tau ! eps`; a second kind
of unification variable for rows; `Clos` generalises both.

    syntax Eff  ::= "{" Set "|" Row "}"                              // {exn, ref | rho}
    syntax Row  ::= ev(Int) | ".Row"                                 // row variable, closed row
    syntax Type ::= Type "-" Eff "->" Type   [klabel(effTy)]
    syntax TRes ::= Type "!" Eff           syntax KResult ::= TRes
    rule <k> (T1 ! E1) (T2 ! E2) => T1 =T= (T2 -{.Set | ev(N)}-> uv(N +Int 1)) ~> uv(N +Int 1) ! union(E1, union(E2, {.Set | ev(N)})) ...</k>
         <nextUv> N => N +Int 2 </nextUv>                            // rule 8: unions effects
    rule <k> raise (T ! E) => T =T= exn ~> uv(N) ! union(E, {SetItem(exn) | .Row}) ...</k> <nextUv> N => N +Int 1 </nextUv>
    rule <k> (refV V) => ... </k>  // dynamic unchanged; static: ref : 'a -{ref|rho}-> 'a ref in initC
    rule <k> {S1 | ev(N)} =E= {S2 | R} => .K ...</k> <mgu> M => M[N <- {S2 -Set S1 | R}] </mgu> requires S1 <=Set S2   // row unification, 4 rules
    rule clos(C, VB, (VID |-> (forall .Set . T, IS)) VE) => (VID |-> (forall ((tyvarsTy(T) |Set rowvarsTy(T)) -Set tyvarsCtx(C)) . T, IS)) clos(C, VB, VE) requires nonexpansive(VB)

Changed outside: every static expression rule (17 rules: 1-14) changes its
result shape from `T` to `T ! E`; `KResult`; the function-type cases of
`=T=`, `substTy`, `tyvarsTy`, `instF` (4 functions); `initC`; `arrowFrom`
(rule 14) must build `T -E-> T'` from the body's effect. The dynamic
semantics is untouched. About 30 lines changed, 15 added.

Redex: every static judgement gets a second output `ε` and the contract
changes; row unification is 4 more `uh` clauses; `Clos` generalises row
variables.

    (ε ::= (eff (ek ...) rv))  (ek ::= exn ref)  (rv ::= (ev natural) ·)
    (τ ::= .... (τ -ε-> τ))
    #:mode (⊢exp I I O O O)  #:contract (⊢exp C exp τ ε Cs)         ; and ⊢atexp, ⊢exprow, ⊢match, ⊢mrule
    [(⊢exp C exp τ_1 ε_1 Cs_1) (⊢atexp C atexp τ_2 ε_2 Cs_2)
     (where τ ,(fresh-uv)) (where rv ,(fresh-ev))
     -------------------------------------------- "8"
     (⊢exp C (app exp atexp) τ (ε∪ ε_1 (ε∪ ε_2 (eff () rv))) ((τ_1 = (τ_2 -(eff () rv)-> τ)) ,@(∪ Cs_1 Cs_2)))]
    [(⊢exp C exp τ_1 ε Cs) (where τ ,(fresh-uv))
     -------------------------------------------- "11"
     (⊢exp C (raise exp) τ (ε∪ ε (eff (exn) ·)) ((τ_1 = (con () (tn 5))) ,@Cs))]
    [(uh ((rv = (eff (set- (ek_2 ...) (ek_1 ...)) rv_2)) any ...) S) ---- "u-row"
     (uh (((eff (ek_1 ...) rv) = (eff (ek_2 ...) rv_2)) any ...) S) (side-condition (⊆ (ek_1 ...) (ek_2 ...)))]  ; + 3 more
    (Clos-ve (α_C ...) ((vid ((∀ () τ) is)) ...)) -> ((vid ((∀ (set- (∪ (tyvars-τ τ) (rowvars-τ τ)) (α_C ...)) τ) is)) ...)

Changed outside: the 22 clauses of `⊢atexp`/`⊢exprow`/`⊢exp`/`⊢match`/
`⊢mrule` (every one gains an output and threads/unions it), 5 contracts
and modes, `subst-τ`/`tyvars-τ`/`tynames-τ`/`apply-S-τ`/`inst` (5
functions gain a case), `Clos-ve`, the initial `C0`. The dynamic judgements
are untouched. About 35 lines changed, 20 added.

## Closing: what rewriting gives and costs for a big-step Definition

K (10 lines):
1. Gives an interpreter and an inferencer from one syntax, and the two
   conventions of 6.7 for free (cells; one unwinding rule).
2. Gives `--search` and `kprove`, which N cannot use: the book has no
   non-determinism left once fresh names are a counter.
3. Costs the rules: 21 of 88 keep the book's text; 34 lose their premises
   to heating/cooling; 31 are split into 2-6 rewrites with frames.
4. Costs 55 lines of frames and restores: the continuation that the
   book's derivation tree keeps implicit must be written by hand.
5. Costs explicit unification (21 lines): the tutorial's `?T`/`T = T => .K`
   inference is marked obsolete.
6. Fresh names are the one thing K does better than the book: `!N` is
   the side condition `t notin T of C`, and it is global.
7. No typesetting at all in current K; the source is the only rendering,
   and it is not the book's rule.
8. No derivation trees: `krun` gives a final configuration, `--search`
   gives traces of configurations; a derivation would have to be rebuilt
   from the `~>` stack, which the frames erase as they fire.
9. Patterns, closures and `Rec` fit K well (one rule each); `let`, `val`,
   `datatype`, `handle` do not (context changes between premises).
10. Would run, with a week of K-parser work and 23 builtins; the result is
    an executable, not a specification a reader checks against the book.

Redex (10 lines):
1. Gives derivation trees, not traces: `build-derivations` returns the
   tree the book means, with rule names; `derivation->pict` draws it.
2. Gives `render-judgment-form`: inference rules, in Redex's pict style,
   needing one rewriter per judgement/metafunction to look like the book.
3. Gives `redex-check` and `generate-term #:satisfying` on the judgements.
4. Costs modes: every judgement is annotated, premises are ordered, and
   the book's "guessed" objects (rule 2's tau, 17's TE, 26's VE, 32's tau)
   become fresh variables + constraints + an `mgu` call in rule 15.
5. Costs the two conventions by hand: 156 state variables, 12 packet
   clauses; and the packet clauses re-derive premises (exponential).
6. Costs the options: 13 book rules become 2-4 clauses each.
7. Costs 81 metafunctions (316 lines): the book's prose operations and
   finite maps are all written out; nothing is built in.
8. Fresh names are the weak point: no `fresh` in judgment forms;
   static names are an impure Racket counter, dynamic ones are pure
   functions of `s` (which is how the book wants them).
9. The static rules keep the book's shape (premises are judgements, side
   conditions are `where`/`side-condition`) with one extra output; the
   dynamic rules keep it exactly, once the conventions are expanded.
10. Would run, with Racket and two days of fixes; and it would be a
    specification a reader checks against the book, slowly.

A reduction-relation (Redex's native form) was not used: it is small-step
over evaluation contexts, so it inherits all of K's costs (frames, no
derivations) without K's cells and strictness attributes.
