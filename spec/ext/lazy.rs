(* ===================================================================== *)
(* runespec headroom H-lazy: lazy evaluation, a suspension in the state.  *)
(* An ADDITION to SML97 (spec/sml97/core.rs): what it adds, and in the    *)
(* comments what else must change.  Written from the H1 specimen          *)
(* H-rules-H1.md; the layer composer of M4 applies `extends`.  Load after *)
(* core.rs: bin/runespec spec/sml97/core.rs spec/ext/lazy.rs --check-spec *)
(* ===================================================================== *)

spec Ext.Lazy extends SML97

syntax
  reserved lazy

grammar
  exp     ::= lazy exp                            "suspension"
  pat     ::= lazy pat                            "forcing pattern"
  (* SML/NJ's `val lazy` and `fun lazy` forms are derived forms over these, 2-3 `derived` lines *)

semantics static

objects
  Type tau      ::= tau susp                      "suspension type"      (* one line added to Figure 10 *)

define susp : TyName                              builtin   (* a new type name of arity 1, without equality *)

semantics dynamic

objects
  Thunk th      ::= (exp, E)                      "an unevaluated suspension"   (* new class *)
  Mem mem         = Addr -fin-> Val | Thunk       (* the state's codomain gains Thunk: the one changed object line *)

metavars
  th : Thunk

semantics static

rule L1 "suspension"
  C |- exp => tau
  ------------------------------
  C |- lazy exp => tau susp
  comment "The body is typed but not evaluated; its type is wrapped."

rule L2 "forcing pattern"
  C |- pat => (VE, tau)
  ---------------------------------------
  C |- lazy pat => (VE, tau susp)
  comment "A forcing pattern matches a suspension of the pattern's type."

semantics dynamic

rule L3 "suspension"
  a notin Dom(mem of s)
  ---------------------------------------------------
  s, E |- lazy exp => a, s + {a |-> (exp, E)}
  comment "A thunk is allocated at a new address; as rule 99, written with the state. Execution: fresh a."

rule L4 "forcing an evaluated suspension"
  s(a) = v      s, E, v |- pat => VE/FAIL, s'
  ---------------------------------------------------
  s, E, a |- lazy pat => VE/FAIL, s'
  comment "The address holds a value already: match it, as rule 148 dereferences."

rule L5 "forcing an unevaluated suspension"
  s(a) = (exp, E')      s, E' |- exp => v, s'      s' + {a |-> v}, E, v |- pat => VE/FAIL, s''
  ---------------------------------------------------------------------------------------------
  s, E, a |- lazy pat => VE/FAIL, s''
  comment "The thunk is evaluated in its own environment and the address updated before the match: call-by-need, not call-by-name. A packet from exp propagates by the exception convention and the thunk is left unevaluated (reading L5.exn)."

execution
  premise a notin Dom(mem of s)    fresh a
  tail rule L4, L5                 (* the match of the forced value is the conclusion's result, as rule 148's is *)

reading L5.exn "a thunk that raises is not updated"
  A suspension whose evaluation raises a packet keeps its thunk; the next force
  evaluates it again and raises again (SML/NJ's choice).

(* What else must change (re-counted in spec/ext/README.md): the state's codomain (1 object line),
   rule 148 unchanged, the exception convention unchanged, Rec unchanged (a thunk is a value);
   2 static + 3 dynamic rules; 1 fresh; 1 reading; 1 define (the type name); 2 grammar lines.
   Nothing in the rules of core.rs is edited. *)
