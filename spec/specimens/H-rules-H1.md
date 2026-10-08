# The three headroom rules, in the H1 draft syntax

Each is written as an ADDITION to spec SML97.N (an overlay `spec Ext.<name>
extends SML97.N`): what it adds, what it replaces, and what else must change.
The count of "what else must change" is the measurement.

## H-lazy  (lazy evaluation: a suspension in the state)

```
spec Ext.Lazy extends SML97.N

grammar
  exp     ::= ... | lazy exp                      "suspension"      (* new *)
  pat     ::= ... | lazy pat                      "forcing pattern" (* new *)
  (* or SML/NJ's `val lazy` / `fun lazy` forms as derived forms over these *)

objects
  Type tau      ::= ... | tau susp                                   (* new *)
  Val v         ::= ... | a                       (* an address now may hold a thunk *)
  Mem mem         = Addr -fin-> Val | Thunk
  Thunk         ::= (exp, E)                                         (* new *)

(* static: one rule each *)
rule L1 "suspension"
  C |- exp => tau
  ------------------------------
  C |- lazy exp => tau susp

rule L2 "forcing pattern"
  C |- pat => (VE, tau)
  ---------------------------------------
  C |- lazy pat => (VE, tau susp)

(* dynamic: allocate a thunk; force on match; update after forcing *)
rule L3 "suspension"
  a notin Dom(mem of s)
  ---------------------------------------------------
  s, E |- lazy exp => a, s + {a |-> (exp, E)}

rule L4 "forcing an evaluated suspension"
  s(a) = v      s, E, v |- pat => VE/FAIL, s'
  ---------------------------------------------------
  s, E, a |- lazy pat => VE/FAIL, s'

rule L5 "forcing an unevaluated suspension"
  s(a) = (exp, E')      s, E' |- exp => v, s'      s' + {a |-> v}, E, v |- pat => VE/FAIL, s''
  ---------------------------------------------------------------------------------------------
  s, E, a |- lazy pat => VE/FAIL, s''
  comment "The update s' + {a |-> v} is what makes the semantics call-by-need
           rather than call-by-name (Launchbury 1993). Under the exception
           convention a packet raised by exp propagates from the forcing
           pattern; the suspension is left unevaluated (re-raising on the
           next force), which is SML/NJ's choice."

execution
  premise a notin Dom(mem of s)    fresh a
reading L5.exn "a thunk that raises is not updated"  (* the choice above, named *)
```
What else must change: the state's codomain (`Mem` gains `Thunk`: 1 object
line), rule 148 unchanged, the exception convention unchanged, `Rec` unchanged
(a thunk is a value); 2 static + 3 dynamic rules; one `fresh`; one reading.
Nothing in the 88 rules of N is edited. The derived forms `val lazy f = ...`
(SML/NJ, Wadler-Taha-MacQueen 1998) add 2-3 `derived` lines.
Headroom verdict: the state as an explicit object with a `fresh` premise is
exactly what laziness needs; the conventions compose.

## H-applicative  (applicative functors, à la Leroy 1995 / Moscow ML)

```
spec Ext.Applicative extends SML97.N

objects
  FunSig Phi    ::= (T)(E, (T') E')   | applicative (T)(E, (T') E')   (* new tag *)
  (* or: Basis B = T, F, G, E unchanged; the applicative functor's T' is
     a function of the argument's type names, written as a stamp path *)

rule 54a "applicative functor application"    (* replaces rule 54 for applicative F *)
  B |- strexp => E      B(funid) = applicative (T)(E'', (T') E')      E > E''
  T'' = T' [funid, tynames E]        (* names determined by funid and the argument, not fresh *)
  ---------------------------------------------------------------------------------
  B |- funid ( strexp ) => E' { T' := T'' }

rule 86a "applicative functor binding"
  B |- sigexp => (T) E      B (+) {strid |-> E} |- strexp => E'
  T inter (T of B) = {}      T' = tynames E' \ ((T of B) union T)
  ------------------------------------------------------------------------
  B |- functor applicative funid ( strid : sigexp ) = strexp =>
        {funid |-> applicative (T)(E, (T') E')}

(* higher-order: a functor specification in a signature *)
grammar
  spec    ::= ... | functor funid ( strid : sigexp ) : sigexp'          (* new, Fig. 7 extension *)
objects
  Env E           = SE, TE, VE, FE        (* a functor environment inside Env: new component *)
rule S1 "functor specification"
  B |- sigexp => (T) E      B (+) {strid |-> E} |- sigexp' => (T') E'
  --------------------------------------------------------------------
  B |- functor funid ( strid : sigexp ) : sigexp' => {funid |-> (T)(E, (T') E')} in Env

execution
  premise T'' = T' [funid, tynames E]    function      (* a deterministic naming: a hash of (funid, argument names) *)
reading 54a.names "applicative names are paths"  F(A).t = F(A).t for equal A; see Leroy 1995, Rossberg-Russo-Dreyer 2014.
```
What else must change: `Env` gains a component FE (so `E1 + E2`, `(+)`,
`Inter`, `E |> I`, enrichment and instantiation must treat it: ~6 defines
touched, every Modules rule that destructures Env by components -- in N only
rule 86's `{strid |-> E}` is unaffected; in the full book 5.x rules 57-63
(structure-level declarations) need the component), one premise kind
(`function`) for the naming, and the dynamic rule 154 gains a case for
`applicative` closures (no change in shape). Verdict: adding a Basis/Env
component is the expensive part (it is in the full spec too: every projection
and operation on Env is a `define`); the rule change itself is one rule.

## H-effect  (a type-and-effect system: effect rows on arrows)

```
spec Ext.Effects extends SML97.N

objects
  Effect eps     ::= { eff1, ..., effn | rho_e }   "a row with a remainder"
  EffVar rho_e
  Eff eff        ::= exn | ref | io | ...
  Type tau       ::= ... | tau1 -eps-> tau2        (* replaces tau1 -> tau2 *)
  TypeScheme sigma ::= forall alpha^(k) rho_e^(m). tau

judgement C |- exp => tau ! eps        (* replaces C |- exp => tau: a second output *)

rule 8e "application"
  C |- exp => tau' -eps1-> tau ! eps2      C |- atexp => tau' ! eps3
  ----------------------------------------------------------------------
  C |- exp atexp => tau ! eps1 union eps2 union eps3

rule 11e "raise"
  C |- exp => exn ! eps
  -------------------------------------
  C |- raise exp => tau ! eps union {exn}

rule 12e "function"
  C |- match => tau ! eps
  ------------------------------------
  C |- fn match => tau ! {}          (* the latent effect is on the arrow, see 14e *)

rule 14e "match rule"
  C |- pat => (VE, tau)      C + VE |- exp => tau' ! eps      tynames VE subset T of C
  ------------------------------------------------------------------------------------------
  C |- pat => exp => tau -eps-> tau' ! {}

rule 15e "value declaration"
  U = tyvars(tyvarseq)
  C + U |- valbind => VE      VE' = Clos_{C,valbind} VE      U inter tyvars VE' = {}
  -----------------------------------------------------------------------------------
  C |- val tyvarseq valbind => VE' in Env
  (* unchanged text; Clos now also generalises effect variables rho_e: a define change *)

execution
  equality Effect by row-unification       (* the same machinery as RowType *)
reading 15e.close "effect variables are generalised with type variables" (Talpin-Jouvelot 1994)
```
What else must change: EVERY static rule whose judgement is `C |- exp => tau`
(in N: 1-14 and the match/mrule rules: ~16 rules) must carry `! eps` in its
conclusion and union the premises' effects -- a mechanical edit of the rule
text, or a `judgement ... with effect eps accumulated` convention like the
state convention (then the rule text stays the book's and only 8e/11e/12e/14e
are written). `Clos` and instantiation gain a second kind of variable (2
defines); `Type` changes (1 object line); the printer/LaTeX of arrows. The
dynamic semantics is untouched. Verdict: the "accumulating output" convention
is the design question -- the Definition's own state convention is the
precedent, so the engine's convention mechanism should be general enough to
declare a new one (an extension declares `convention effect eps : Effect
union over premises`).
