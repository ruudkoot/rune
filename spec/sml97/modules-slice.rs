(* ===================================================================== *)
(* runespec: the Modules slice the calibration programs need.             *)
(*                                                                       *)
(* spec SML97.ModulesSlice: NOT the book's Chapters 3, 5 and 7.  This is  *)
(* the slice of the Modules grammar, objects and rules that the H1        *)
(* prototype carried (specimen N plus the rules its programs met), kept   *)
(* here so that `tools/spec-proto/run-all.sh` runs the four Modules       *)
(* programs with spec/sml97/core.rs.  The rule texts are the book's where *)
(* they appear; rules 54 and 182 carry the prototype's simplifications,   *)
(* marked in their comments.  M3 replaces this file by modules.rs, the    *)
(* whole of Chapters 5 and 7, in the form core.rs uses.                   *)
(* Load after core.rs: it uses core.rs's classes, judgements and defines. *)
(* ===================================================================== *)

spec SML97.ModulesSlice

syntax                                            (* Section 3.2, Figure 5 *)
  class sigid   : SigId                           (* signature identifiers *)
  class funid   : FunId                           (* functor identifiers *)
  reserved eqtype functor include sharing sig signature struct structure where

grammar                                           (* Figures 6-8, the slice *)
  strexp  ::= struct strdec end                   "generative"
            | longstrid                           "structure identifier"
            | strexp : sigexp                     "transparent constraint"
            | funid ( strexp )                    "functor application"
  strdec  ::= dec                                 "declaration"
            | structure strbind                   "structure"
            |                                     "empty"
            | strdec1 <;> strdec2                 "sequential"
  strbind ::= strid = strexp <and strbind>
  sigexp  ::= sig spec end                        "basic"
  spec    ::= val valdesc                         "value"
            | type typdesc                        "type"
            |                                     "empty"
            | spec1 <;> spec2                     "sequential"
  valdesc ::= vid : ty <and valdesc>
  typdesc ::= tyvarseq tycon <and typdesc>
  funbind ::= funid ( strid : sigexp ) = strexp <and funbind>

semantics static

objects                                           (* Figure 11, the slice *)
  Sig Sigma     ::= (T) E
  FunSig Phi    ::= (T) (E, (T') E')
  SigEnv G        = SigId -fin-> Sig
  FunEnv F        = FunId -fin-> FunSig
  Basis B         = T, F, G, E

semantics dynamic

objects                                           (* Figure 14, the slice *)
  Int I           = IE, TE, VE                    (* interfaces, 7.2 *)
  FunctorClosure  = (strid : I, strexp, B)
  DFunEnv F       = FunId -fin-> FunctorClosure
  DBasis B        = F, G, E

metavars
  B : Basis   F : FunEnv   G : SigEnv   Sigma : Sig   Phi : FunSig   I : Int

define B(longstrid), B(funid), B(sigid)                       (* 5.1: a basis applied to an identifier *)
  where B(longstrid) = (E of B)(longstrid)
    and B(funid) = (F of B)(funid)
define C of B : Context                                       (* 5.1 *)
  where C of (T, F, G, E) = (T, {}, E)
define T of B, F of B, G of B, E of B, B + E, B (+) E, B + T   builtin   (* 5.1 projections and modification, as 4.3 *)
define Sigma >= E' < E : bool                                 (* 5.12 instantiation and 5.11 enrichment: signature matching *)
  where (T) E1 >= E'  iff  E' = phi(E1) for a realisation phi with Supp phi subset T
    and E' < E  iff  E enriches E'
define Phi >= (E'', (T') E'), E > E''                         (* 5.12: functor signature instantiation, rule 54 *)
  where (T) (E1, (T') E1') >= (E'', (T') E')  iff  (E'', (T') E') = phi(E1, (T') E1') for a realisation phi with Supp phi subset T
define Inter B : IntBasis, E |> I : DEnv          builtin   (* 7.2 interfaces and cut-down; the prototype takes E |> I = E *)

semantics static

judgement B |- strexp => E         "Structure Expressions"
judgement B |- strdec => E         "Structure-level Declarations"
judgement B |- strbind => SE       "Structure Bindings"
judgement B |- sigexp => E         "Signature Expressions"
judgement B |- sigexp => Sigma     "Signature Expressions"          (* rule 65's form; keyed by the output class *)
judgement B |- spec => E           "Specifications"
judgement C |- valdesc => VE       "Value Descriptions"
judgement C |- typdesc => TE       "Type Descriptions"
judgement B |- funbind => F        "Functor Bindings"

rule 50 "generative structure expression"
  B |- strdec => E
  -------------------------------------
  B |- struct strdec end => E
  comment "5.14 Structure Expressions (slice)."

rule 52 "transparent constraint"
  B |- strexp => E      B |- sigexp => Sigma      Sigma >= E' < E
  -------------------------------------------------------------------
  B |- strexp : sigexp => E'
  comment "The signature is matched (5.12): an instance E' of Sigma that E enriches."

rule 54 "functor application"
  B |- strexp => E      B(funid) >= (E'', (T') E'), E > E''
  (tynames E union T of B) inter T' = {}
  ---------------------------------------------------------------
  B |- funid ( strexp ) => E'
  comment "The functor signature is instantiated to the argument; the bound names of the result are renamed apart, so each application generates new types."

rule 56 "declaration"
  C of B |- dec => E
  ---------------------------
  B |- dec => E
  comment "5.14 Structure-level Declarations (slice): the Core judgement in the context of B."

rule 57 "structure declaration"
  B |- strbind => SE
  --------------------------------------------
  B |- structure strbind => SE in Env

rule 59 "empty declaration" : strdec
  ---------------------------
  B |-  => {} in Env
  comment "Reads as rule 76; the class strdec names the judgement."

rule 60 "sequential declaration"
  B |- strdec1 => E1      B (+) E1 |- strdec2 => E2
  --------------------------------------------------------
  B |- strdec1 <;> strdec2 => E1 + E2

rule 61 "structure binding"
  B |- strexp => E      <B + tynames E |- strbind => SE>
  -------------------------------------------------------------
  B |- strid = strexp <and strbind> => {strid |-> E} <+ SE>
  comment "5.14 Structure Bindings (slice)."

rule 62 "basic signature expression"
  B |- spec => E
  --------------------------------
  B |- sig spec end => E
  comment "5.14 Signature Expressions (slice)."

rule 65 "signature expression"
  B |- sigexp => E      T = tynames E \ (T of B)
  -------------------------------------------------
  B |- sigexp => (T) E
  comment "The type names the specification generated are bound in the signature."

rule 68 "value specification"
  C of B |- valdesc => VE
  ------------------------------------------
  B |- val valdesc => Clos VE in Env
  comment "5.14 Specifications (slice)."

rule 69 "type specification"
  C of B |- typdesc => TE
  ------------------------------------------
  B |- type typdesc => TE in Env
  comment "The book adds: the new names do not admit equality; the prototype's fresh names have no equality attribute."

rule 76 "empty specification" : spec
  ---------------------------
  B |-  => {} in Env

rule 77 "sequential specification"
  B |- spec1 => E1      B (+) E1 |- spec2 => E2      Dom(E1) inter Dom(E2) = {}
  ---------------------------------------------------------------------------------
  B |- spec1 <;> spec2 => E1 + E2

rule 79 "value description"
  C |- ty => tau      <C |- valdesc => VE>
  ----------------------------------------------------------------
  C |- vid : ty <and valdesc> => {vid |-> (tau, #v)} <+ VE>
  comment "5.14 Value Descriptions (slice)."

rule 80 "type description"
  tyvarseq = alpha^(k)      t notin T of C      arity t = k      <C |- typdesc => TE      t notin tynames TE>
  --------------------------------------------------------------------------------------------------------------
  C |- tyvarseq tycon <and typdesc> => {tycon |-> (t, {})} <+ TE>
  comment "5.14 Type Descriptions (slice). Execution: fresh t."

rule 86 "functor binding"
  B |- sigexp => (T) E      B (+) {strid |-> E} |- strexp => E'
  T inter (T of B) = {}      T' = tynames E' \ ((T of B) union T)
  <B |- funbind => F>
  --------------------------------------------------------------------
  B |- funid ( strid : sigexp ) = strexp <and funbind> =>
        {funid |-> (T)(E, (T') E')} <+ F>
  comment "5.14 Functor Bindings (slice): the parameter's names T are bound, and the body's new names T' are bound in the result."

semantics dynamic

judgement B |- strexp => E/p       under state, packets   "Structure Expressions"
judgement B |- strdec => E/p       under state, packets   "Structure-level Declarations"
judgement B |- strbind => SE/p     under state, packets   "Structure Bindings"
judgement B |- funbind => F                               "Functor Bindings"

rule 150 "generative structure expression"
  B |- strdec => E
  -------------------------------------
  B |- struct strdec end => E
  comment "7.3 Structure Expressions (slice)."

rule 154 "functor application"
  B(funid) = (strid : I, strexp', B')
  B |- strexp => E      B' + {strid |-> E |> I} |- strexp' => E'
  ------------------------------------------------------------------
  B |- funid ( strexp ) => E'
  comment "The functor closure's body is evaluated with the argument cut down to the interface (the prototype's cut-down is the identity)."

rule 156 "declaration"
  E of B |- dec => E'
  ---------------------------
  B |- dec => E'
  comment "7.3 Structure-level Declarations (slice)."

rule 157 "structure declaration"
  B |- strbind => SE
  --------------------------------------------
  B |- structure strbind => SE in Env

rule 159 "empty declaration" : strdec
  ---------------------------
  B |-  => {} in Env

rule 160 "sequential declaration"
  B |- strdec1 => E1      B + E1 |- strdec2 => E2
  --------------------------------------------------------
  B |- strdec1 <;> strdec2 => E1 + E2

rule 161 "structure binding"
  B |- strexp => E      <B |- strbind => SE>
  -------------------------------------------------------------
  B |- strid = strexp <and strbind> => {strid |-> E} <+ SE>
  comment "7.3 Structure Bindings (slice)."

rule 182 "functor binding"
  <B |- funbind => F>
  --------------------------------------------------------------------
  B |- funid ( strid : sigexp ) = strexp <and funbind> =>
        {funid |-> (strid : sigexp, strexp, B)} <+ F>
  comment "7.3 Functor Bindings, simplified: the book's premise Inter B |- sigexp => I is dropped and the interface is the sigexp itself (the prototype's E |> I is the identity)."

execution
  mode B |- strexp => E           : in in out
  mode B |- strdec => E           : in in out
  mode B |- strbind => SE         : in in out
  mode B |- sigexp => E           : in in out
  mode B |- sigexp => Sigma       : in in out
  mode B |- spec => E             : in in out
  mode C |- valdesc => VE         : in in out
  mode C |- typdesc => TE         : in in out
  mode B |- funbind => F          : in in out
  mode B |- strexp => E/p         : in in out
  mode B |- strdec => E/p         : in in out
  mode B |- strbind => SE/p       : in in out
  premise  t notin T of C             fresh t     (* rule 80: a new TyName of arity k *)
  premise  t notin tynames TE         check
  premise  Sigma >= E' < E            function    (* signature matching: realisation then enrichment, 5.12 *)
  premise  B(funid) >= (E'', (T') E'), E > E''   function
  premise  (tynames E union T of B) inter T' = {}   check, after
  premise  T inter (T of B) = {}      check, after
  premise  T' = tynames E' \ ((T of B) union T)   function, after
  premise  T = tynames E \ (T of B)   function, after
  premise  Dom(E1) inter Dom(E2) = {}   check
  premise  B(funid) = (strid : I, strexp', B')   lookup
