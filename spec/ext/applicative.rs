(* ===================================================================== *)
(* runespec headroom H-applicative: applicative functors (Leroy 1995,     *)
(* Moscow ML) and a functor specification in a signature (higher order).  *)
(* An ADDITION to SML97 and its Modules.  Written from H-rules-H1.md; the  *)
(* layer composer of M4 applies `extends` and `replaces`.  Load after     *)
(* core.rs and modules-slice.rs:                                           *)
(*   runespec-proto spec/sml97/core.rs spec/sml97/modules-slice.rs spec/ext/applicative.rs --check-spec *)
(* ===================================================================== *)

spec Ext.Applicative extends SML97

syntax
  reserved applicative

grammar
  funbind ::= applicative funid ( strid : sigexp ) = strexp <and funbind>   "applicative functor binding"
  spec    ::= functor funid ( strid : sigexp ) : sigexp'                     "functor specification"    (* Figure 7 extended *)

semantics static

objects
  FunSig Phi    ::= (T)(E, (T') E') | applicative (T)(E, (T') E')   "a functor signature, tagged applicative"   (* 1 line changed *)
  Env E           = SE, TE, VE, FE                                  "a functor environment component"          (* 1 line changed *)
  FunEnv FE       = FunId -fin-> FunSig                             (* inside Env, for functor specifications *)

metavars
  FE : FunEnv

define T' [funid, T] : TyNameSet                  builtin   (* the result names of an applicative functor: a deterministic function of funid and
                                                                the argument's type names (a stamp path), not fresh *)
(* defines touched by the new Env component FE: E1 + E2, C (+) E, Inter B, E |> I, enrichment E' < E and
   instantiation Sigma >= E' must carry FE: about 6 defines, each a case added *)

rule 54a "applicative functor application"
  B |- strexp => E      B(funid) = applicative (T)(E'', (T') E')      E > E''
  T'' = T' [funid, tynames E]
  ---------------------------------------------------------------------------------
  B |- funid ( strexp ) => E' {T' := T''}
  comment "Replaces rule 54 for an applicative funid: the result's names are determined by funid and the argument, so two applications to equal arguments share their types. Execution: function."

rule 86a "applicative functor binding"
  B |- sigexp => (T) E      B (+) {strid |-> E} |- strexp => E'
  T inter (T of B) = {}      T' = tynames E' \ ((T of B) union T)
  <B |- funbind => F>
  ------------------------------------------------------------------------
  B |- applicative funid ( strid : sigexp ) = strexp <and funbind> => {funid |-> applicative (T)(E, (T') E')} <+ F>
  comment "Rule 86 with the tag; the premises are rule 86's."

rule S1 "functor specification"
  B |- sigexp => (T) E      B (+) {strid |-> E} |- sigexp' => (T') E'
  --------------------------------------------------------------------
  B |- functor funid ( strid : sigexp ) : sigexp' => {funid |-> (T)(E, (T') E')} in Env
  comment "A functor in a signature: its signature is elaborated as rule 86 elaborates a binding, and recorded in the new FE component of Env."

execution
  premise T'' = T' [funid, tynames E]    function      (* a deterministic naming: a hash of (funid, argument names) *)

reading 54a.names "applicative names are paths"
  F(A).t = F(A).t for equal A; the names of an applicative functor's result are
  a function of the functor and its argument (Leroy 1995; Rossberg, Russo and
  Dreyer 2014).

(* What else must change (re-counted in spec/ext/README.md): Env gains FE (1 object line, FunSig 1 line, 1 new class),
   so E1 + E2, (+), Inter, E |> I, enrichment and instantiation treat it (about 6 defines), and every rule that
   destructures Env by components; in the Modules slice none does (rule 86's {strid |-> E} is unaffected), in the
   book's Chapter 5 rules 57-63 need the component; 1 premise kind (function) for the naming; the dynamic rule 154
   gains a case for applicative closures (no change in shape); 3 rules added, 1 replaced (54), 2 grammar lines. *)
