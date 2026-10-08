(* ===================================================================== *)
(* runespec headroom H-effect: a type-and-effect system, effect rows on   *)
(* arrows.  An ADDITION to SML97 that replaces the expression judgements. *)
(* Written from H-rules-H1.md; the layer composer of M4 applies `extends` *)
(* and `replaces`.  Load after core.rs:                                   *)
(*   runespec-proto spec/sml97/core.rs spec/ext/effects.rs --check-spec   *)
(* ===================================================================== *)

spec Ext.Effects extends SML97

semantics static

objects
  Effect eps    ::= {eff1, ..., effn | rho_e}     "an effect row with a remainder"   (* new *)
  EffVar rho_e                                    (* effect variables *)
  Eff eff       ::= exn | ref | io                (* the effects; a library may add *)
  Type tau      ::= tau1 -eps-> tau2              "replaces the function type tau1 -> tau2"   (* 1 line changed *)
  TypeScheme sigma ::= forall alpha^(k) rho_e^(m). tau   (* 1 line changed: effect variables in the prefix *)

metavars
  eps : Effect   rho_e : EffVar   eff : Eff   m : nat

(* defines touched: Clos (4.8) and instantiation sigma > tau (4.5) gain a second kind of bound variable: 2 defines *)

judgement C |- atexp => tau ! eps    "Atomic Expressions"   (* replaces C |- atexp => tau: a second output, the effect *)
judgement C |- exp => tau ! eps      "Expressions"          (* replaces C |- exp => tau *)
judgement C |- match => tau ! eps    "Matches"              (* replaces C |- match => tau *)
judgement C |- mrule => tau ! eps    "Match Rules"          (* replaces C |- mrule => tau *)

rule 8e "application"
  C |- exp => tau' -eps1-> tau ! eps2      C |- atexp => tau' ! eps3
  ----------------------------------------------------------------------
  C |- exp atexp => tau ! eps1 union eps2 union eps3
  comment "Replaces rule 8: the latent effect of the function joins the effects of evaluating the operator and the operand."

rule 11e "raise exception"
  C |- exp => exn ! eps
  -------------------------------------
  C |- raise exp => tau ! eps union {exn}
  comment "Replaces rule 11: raising has the effect exn."

rule 12e "function"
  C |- match => tau ! eps
  ------------------------------------
  C |- fn match => tau ! {}
  comment "Replaces rule 12: a function has no effect of its own; its latent effect sits on the arrow (rule 14e)."

rule 14e "match rule"
  C |- pat => (VE, tau)      C + VE |- exp => tau' ! eps      tynames VE subset T of C
  ------------------------------------------------------------------------------------------
  C |- pat => exp => tau -eps-> tau' ! {}
  comment "Replaces rule 14: the body's effect becomes the arrow's latent effect."

rule 15e "value declaration"
  U = tyvars(tyvarseq)
  C + U |- valbind => VE      VE' = Clos_{C,valbind} VE      U inter tyvars VE' = {}
  -----------------------------------------------------------------------------------
  C |- val tyvarseq valbind => VE' in Env
  comment "The text of rule 15, unchanged: only Clos changes, generalising the effect variables with the type variables (reading 15e.close). Listed to count the edit."

convention effect eps : Effect union over premises   (* the accumulating-output convention: a rule written without `! eps` gets the union
                                                        of its premises' effects, as the state convention threads s; declared, not expanded, here *)

execution
  equality Effect by row-unification       (* the same machinery as RowType *)

reading 15e.close "effect variables are generalised with type variables"
  Clos_{C,valbind} binds the effect variables of VE not free in C as it binds
  the type variables (Talpin and Jouvelot 1994).

(* What else must change (re-counted in spec/ext/README.md): every static rule whose judgement is C |- exp => tau,
   C |- atexp => tau, C |- match => tau or C |- mrule => tau (rules 1-14 of core.rs: 14 texts) must carry `! eps` in
   its conclusion and union its premises' effects, a mechanical edit of the rule text, or the `convention effect`
   above keeps the book's text and only 8e, 11e, 12e, 14e are written; Clos and instantiation gain a second kind of
   bound variable (2 defines); Type and TypeScheme change (2 object lines); the printer and the LaTeX of arrows.
   The dynamic semantics is untouched.  4 rules replaced, 1 restated (15e), 4 judgements replaced, 1 convention. *)
