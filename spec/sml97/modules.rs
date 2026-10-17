(* ===================================================================== *)
(* runespec: The Definition of Standard ML (Revised), 1997 -- Modules.    *)
(*                                                                       *)
(* spec SML97.Modules: Chapter 3 (syntax of Modules), Chapter 5 (static  *)
(* semantics of Modules), Chapter 7 (dynamic semantics of Modules) and   *)
(* the Modules parts of Appendices A, B and C, in the form core.rs uses. *)
(* Load after core.rs: the classes, judgements, defines and conventions  *)
(* of the Core are used here.  programs.rs (Chapter 8) loads after it.   *)
(*                                                                       *)
(* Conventions of this file, beyond core.rs's:                           *)
(*   - Section numbers are those of the 1997 book: 5.1 objects, 5.2     *)
(*     type realisation, 5.3 signature instantiation, 5.4 functor        *)
(*     signature instantiation, 5.5 enrichment, 5.6 signature matching,  *)
(*     5.7 the rules; 7.1 reduced syntax, 7.2 compound objects, 7.3 the  *)
(*     rules.  The 1990 book's consistency, well-formedness, admissi-    *)
(*     bility, type explication, principal and equality-principal        *)
(*     signatures survive in the sources only as deleted text and are    *)
(*     not part of the 1997 language.                                    *)
(*   - ASCII spellings: `>=` is the book's >= (instantiation of a        *)
(*     signature or functor signature), `>` between environments is the  *)
(*     book's succ (E1 enriches E2) and `<` its prec, so that            *)
(*     `Sigma >= E' < E` is signature matching (5.6); `phi(E)` applies a *)
(*     realisation; `(T) E` and `(T)(E, (T') E')` are the closures with  *)
(*     T bound; `E |> I` is the book's down-arrow (cut-down, 7.2); `IB`  *)
(*     is the interface basis; `:>` the opaque constraint.               *)
(*   - A rule's `comment` is OUR OWN short note, as in core.rs.          *)
(* ===================================================================== *)

spec SML97.Modules

(* --------------------------------------------------------------------- *)
(* 3  Syntax of Modules                                                    *)
(* --------------------------------------------------------------------- *)

syntax                                            (* Sections 3.1-3.3: the further reserved words and identifier classes *)
  reserved eqtype functor include sharing sig signature struct structure where :>
  class sigid   : SigId                           (* 3.2: signature identifiers; alphanumeric, not starting with a prime *)
  class funid   : FunId                           (* functor identifiers; alphanumeric, not starting with a prime *)
  (* 3.2: with these classes all identifier classes are disjoint; the class of an occurrence is decided by the grammar.
     3.3: a fixity directive occurring in the strdec of let strdec in ... end, local strdec in ... end or struct strdec end
     has no scope beyond that phrase, so fixity is local to a basic structure expression, in particular to a functor body.
     There are no further special constants; comments and lexical analysis are as for the Core. *)

grammar                                           (* 3.4, Figures 6-8: the grammar of Modules *)
  (* Figure 6: structure and signature expressions *)
  strexp  ::= struct strdec end                   "basic"
            | longstrid                           "structure identifier"
            | strexp : sigexp                     "transparent constraint"
            | strexp :> sigexp                    "opaque constraint"
            | funid ( strexp )                    "functor application"
            | let strdec in strexp end            "local declaration"
  strdec  ::= dec                                 "declaration"
            | structure strbind                   "structure"
            | local strdec1 in strdec2 end        "local"
            |                                     "empty"
            | strdec1 <;> strdec2                 "sequential"
  strbind ::= strid = strexp <and strbind>
  sigexp  ::= sig spec end                        "basic"
            | sigid                               "signature identifier"
            | sigexp where type tyvarseq longtycon = ty   "type realisation"
  sigdec  ::= signature sigbind
  sigbind ::= sigid = sigexp <and sigbind>
  (* Figure 7: specifications *)
  spec    ::= val valdesc                         "value"
            | type typdesc                        "type"
            | eqtype typdesc                      "eqtype"
            | datatype datdesc                    "datatype"
            | datatype tycon = datatype longtycon "replication"
            | exception exdesc                    "exception"
            | structure strdesc                   "structure"
            | include sigexp                      "include"
            |                                     "empty"
            | spec1 <;> spec2                     "sequential"
            | spec sharing type longtycon1 = ... = longtyconn   "sharing (n >= 2)"
  valdesc ::= vid : ty <and valdesc>
  typdesc ::= tyvarseq tycon <and typdesc>
  datdesc ::= tyvarseq tycon = condesc <and datdesc>
  condesc ::= vid <of ty> < | condesc>
  exdesc  ::= vid <of ty> <and exdesc>
  strdesc ::= strid : sigexp <and strdesc>
  (* Figure 8: functors and top-level declarations *)
  fundec  ::= functor funbind
  funbind ::= funid ( strid : sigexp ) = strexp <and funbind>   "functor binding"
  topdec  ::= strdec <topdec>                     "structure-level declaration"
            | sigdec <topdec>                     "signature declaration"
            | fundec <topdec>                     "functor declaration"
  (* Figure 8's restriction is restriction 3.4.topdec below; the derived forms of Figures 18 and 19 are in `derived` *)

(* --------------------------------------------------------------------- *)
(* 5.1  Semantic objects of the static semantics of Modules                *)
(* --------------------------------------------------------------------- *)

semantics static

objects                                           (* Figure 11: the further compound objects; the simple objects are the Core's *)
  Sig Sigma     ::= (T) E                         "signature: the prefix (T) binds type names in E"
  FunSig Phi    ::= (T) (E, (T') E')              "functor signature: (T) binds in E and in (T') E'"
  SigEnv G        = SigId -fin-> Sig
  FunEnv F        = FunId -fin-> FunSig
  Basis B         = T, F, G, E
  Realisation phi = TyName -> TypeFcn             (* 5.2: t and phi(t) have the same arity, phi(t) admits equality if t does;
                                                     Supp phi, the t with phi(t) <> t, is finite.  Bound names may be changed
                                                     (5.1); their arity and equality attributes are preserved. *)
  (* 5.1: there is no object for structures: structure expressions elaborate to environments, as structure-level
     declarations do, and matching a structure against a signature is defined on environments. *)

(* --------------------------------------------------------------------- *)
(* 7.2  Semantic objects of the dynamic semantics of Modules               *)
(* --------------------------------------------------------------------- *)

semantics dynamic

objects                                           (* Figure 14: the compound objects extra to the Core's *)
  FunctorClosure  = (strid : I, strexp, B)        (* (StrId * Int) * StrExp * Basis *)
  Int I           = SI, TI, VI                    "interface: a view of a structure"
  StrInt SI       = StrId -fin-> Int
  TyInt TI        = TyCon -fin-> ValInt
  ValInt VI       = VId -fin-> IdStatus
  DSigEnv G       = SigId -fin-> Int              (* Figure 14 reuses the static names G, F and B for the dynamic objects *)
  DFunEnv F       = FunId -fin-> FunctorClosure
  DBasis B        = F, G, E
  IntBasis IB     = G, I                          "interface basis: the value-free part of a basis that evaluates signature expressions"
  (* 7.1, the reduced syntax (6.1 extended): `of ty` is omitted from constructor and exception descriptions, `: ty` from value
     descriptions, and `sharing type ...` on a specification and `where type ...` on a signature expression are omitted; so
     rules 176, 179 and 180 read the descriptions without their types and rules 64 and 78 have no dynamic counterpart. *)

metavars                                          (* the Modules metavariables; the static class where the book reuses a letter *)
  B : Basis   F : FunEnv   G : SigEnv   Sigma : Sig   Phi : FunSig   phi : Realisation
  I : Int   SI : StrInt   TI : TyInt   VI : ValInt   IB : IntBasis

(* --------------------------------------------------------------------- *)
(* Operations on the Modules objects (5.1-5.6, 7.2).  `where` gives the   *)
(* book's definition; `builtin` marks the one operation the book defines  *)
(* in prose, the application of a realisation with its change of bound   *)
(* names.  Projection, injection and modification are as for the Core.   *)
(* --------------------------------------------------------------------- *)

define T of B, F of B, G of B, E of B, G of IB, I of IB : TyNameSet, FunEnv, SigEnv, Env, SigEnv, Int   (* 5.1, 7.2 projection, as 4.3: the metavariable names the component *)
  where T of (T, F, G, E) = T                     (* and so for the other components, for the dynamic basis (F, G, E) and the interface basis (G, I) *)
define C of B : Context                                        (* 5.1: the context of a basis, with no explicit type variables *)
  where C of B = (T of B, {}, E of B)
define B(longstrid), B(longtycon), B(funid), B(sigid), IB(sigid), IB(longtycon)   (* 5.1, 7.2: a basis applied to an identifier, as 4.3 *)
  where B(longstrid) = (E of B)(longstrid)
    and B(longtycon) = (E of B)(longtycon)
    and B(funid) = (F of B)(funid)
    and B(sigid) = (G of B)(sigid)
    and IB(sigid) = (G of IB)(sigid)
    and IB(strid1.....stridk.tycon) = (TI of (SI of ... (SI of (SI of (I of IB))(strid1)) ... (stridk)))(tycon)
define B + E, B + SE, B + G, B + F, B + T, B + (T, E), B + B', IB + I, IB + G   (* 5.1, 7.2 modification, as 4.3: the component of the argument's class is modified, a set by union *)
  where B + E = (T of B, F of B, G of B, (E of B) + E)       (* and so for the dynamic basis, whose T is empty *)
    and B + SE = B + (SE in Env)
    and B + G = (T of B, F of B, (G of B) + G, E of B)
    and B + F = (T of B, (F of B) + F, G of B, E of B)
    and B + T = ((T of B) union T, F of B, G of B, E of B)
    and B + (T, E) = ((T of B) union T, F of B, G of B, (E of B) + E)
    and (G, I) + I' = (G, I + I')
    and (G, I) + G' = (G + G', I)
define B (+) E, B (+) SE, B (+) G, B (+) F, B (+) B', B (+) {strid |-> E}   (* 5.1: modification extending T of B by the type names of the argument *)
  where B (+) E = B + (tynames E, E)
    and B (+) SE = B + (tynames SE, SE)
    and B (+) G = B + (tynames G, G)
    and B (+) F = B + (tynames F, F)
    and B (+) B' = B + (tynames B', B')                       (* Chapter 8's B_STAT (+) B_STAT': 5.1's principle on a basis *)
define tynames Sigma, tynames Phi, tynames B : TyNameSet        (* 4.2 on the Modules objects: the prefix (T) binds, as Lambda and forall do *)
  where tynames ((T) E) = tynames E \ T
    and tynames ((T)(E, (T') E')) = (tynames E union (tynames E' \ T')) \ T
    and tynames B = tynames (F of B) union tynames (G of B) union tynames (E of B)   (* 5.7 intends tynames B subset T of B for the basis of a topdec *)
define Supp phi, Yield phi : TyNameSet                         (* 5.2: the support and the yield of a realisation *)
  where Supp phi = {t ; phi(t) <> t}
    and Yield phi = the type names occurring in some phi(t) with t in Supp phi
define phi(A) : Object                            builtin   (* 5.2: phi extended to objects replaces each t by phi(t); first the bound names of
                                                                every prefix (T) in A are changed so that T inter (Supp phi union Yield phi) = {} *)
define Sigma >= E : bool                                       (* 5.3 signature instantiation: E is an instance of Sigma *)
  where (T1) E1 >= E2  iff  phi(E1) = E2 for some realisation phi with Supp phi subset T1
define Phi >= (E, (T') E') : bool                              (* 5.4 functor signature instantiation: (E, (T') E') is a functor instance *)
  where (T1)(E1, (T1') E1') >= (E2, (T2') E2')  iff  phi(E1, (T1') E1') = (E2, (T2') E2') for some realisation phi with Supp phi subset T1
define E1 > E2 : bool                                          (* 5.5 enrichment: E1 may have more components and be more polymorphic than E2 *)
  where (SE1, TE1, VE1) > (SE2, TE2, VE2)  iff  Dom SE1 includes Dom SE2 and SE1(strid) > SE2(strid) for all strid in Dom SE2
                                             and Dom TE1 includes Dom TE2 and TE1(tycon) > TE2(tycon) for all tycon in Dom TE2
                                             and Dom VE1 includes Dom VE2 and VE1(vid) > VE2(vid) for all vid in Dom VE2
    and (sigma1, is1) > (sigma2, is2)  iff  sigma1 > sigma2 and (is1 = is2 or is2 = #v)
    and (theta1, VE1) > (theta2, VE2)  iff  theta1 = theta2 and (VE1 = VE2 or VE2 = {})
define Sigma >= E' < E : bool                                  (* 5.6 signature matching: E matches Sigma if such an E' exists; it is unique given Sigma and E *)
  where Sigma >= E' < E  iff  Sigma >= E' and E > E'
define E well-formed, phi(E) well-formed : bool                 (* 4.9's well-formedness of type structures, over an environment (rule 64) *)
  where E well-formed  iff  every type structure in TE of E and in the environments of SE of E is well-formed
define Inter VE : ValInt, Inter E : Int, Inter B : IntBasis   (* 7.2: the interface of an environment, obtained by removing the values; the interface basis of a basis *)
  where Inter VE = {vid |-> is ; VE(vid) = (v, is)}
    and Inter (SE, TE, VE) = (SI, TI, VI)
          where VI = Inter VE
                SI = {strid |-> Inter E ; SE(strid) = E}
                TI = {tycon |-> Inter VE' ; TE(tycon) = VE'}
    and Inter (F, G, E) = (G, Inter E)
define VE |> VI : ValEnv, SE |> SI : StrEnv, TE |> TI : TyEnv, E |> I : Env   (* 7.2 cut-down: E restricted to the view I, the effect of a signature
                                                                                  ascription; VE and VI need not have the same domain, the status is VI's *)
  where VE |> VI = {vid |-> (v, is) ; VE(vid) = (v, is') and VI(vid) = is}
    and SE |> SI = {strid |-> E |> I ; SE(strid) = E and SI(strid) = I}
    and TE |> TI = {tycon |-> VE' |> VI' ; TE(tycon) = VE' and TI(tycon) = VI'}
    and (SE, TE, VE) |> (SI, TI, VI) = (SE |> SI, TE |> TI, VE |> VI)
  (* 7.2: an interface can also be obtained from the static Sigma of a signature expression, by replacing every (theta, VE) by VE
     and every (sigma, is) by is; the dynamic rules 162-181 compute it separately to keep the two semantics apart. *)

(* --------------------------------------------------------------------- *)
(* 5.7  Inference rules of the static semantics of Modules                 *)
(* A sentence A |- phrase => A' with A a basis, a context or an           *)
(* environment.  5.7's theorem: if tynames F union tynames G union        *)
(* tynames E subset T of B then every basis of the derivation of          *)
(* B |- topdec => B' satisfies the same, and every Core context has        *)
(* tynames E subset T.                                                     *)
(* --------------------------------------------------------------------- *)

semantics static

judgement B |- strexp => E           "Structure Expressions"
judgement B |- strdec => E           "Structure-level Declarations"
judgement B |- strbind => SE         "Structure Bindings"
judgement B |- sigexp => E           "Signature Expressions"
judgement B |- sigexp => Sigma       "Signature Expressions"        (* the second form, rule 65; keyed by the output class *)
judgement B |- sigdec => G           "Signature Declarations"
judgement B |- sigbind => G          "Signature Bindings"
judgement B |- spec => E             "Specifications"
judgement C |- valdesc => VE         "Value Descriptions"
judgement C |- typdesc => TE         "Type Descriptions"
judgement C |- datdesc => VE, TE     "Datatype Descriptions"
judgement C, tau |- condesc => VE    "Constructor Descriptions"
judgement C |- exdesc => VE          "Exception Descriptions"
judgement B |- strdesc => SE         "Structure Descriptions"
judgement B |- fundec => F           "Functor Declarations"
judgement B |- funbind => F          "Functor Bindings"
judgement B |- topdec => B'          "Top-level Declarations"

rule 50 "basic structure expression"
  B |- strdec => E
  -------------------------------------
  B |- struct strdec end => E
  comment "5.7 Structure Expressions. A structure is its environment; no structure name is generated (Appendix G.3)."

rule 51 "structure identifier"
  B(longstrid) = E
  ----------------------------
  B |- longstrid => E

rule 52 "transparent constraint"
  B |- strexp => E      B |- sigexp => Sigma      Sigma >= E' < E
  -------------------------------------------------------------------
  B |- strexp : sigexp => E'
  comment "Signature matching (5.6): E' is the instance of Sigma that E enriches, so the type names of E show through. Reading 5.6.match."

rule 53 "opaque constraint"
  B |- strexp => E      B |- sigexp => (T') E'
  (T') E' >= E'' < E      T' inter (T of B) = {}
  ----------------------------------------------------
  B |- strexp :> sigexp => E'
  comment "E matches the signature as in rule 52, but the result is the signature's own E' with its bound names T' kept abstract and new (Appendix G.2)."

rule 54 "functor application"
  B |- strexp => E      B(funid) >= (E'', (T') E'), E > E''
  (tynames E union T of B) inter T' = {}
  ---------------------------------------------------------------
  B |- funid ( strexp ) => E'
  comment "The functor signature is instantiated (5.4) so that the argument enriches the parameter instance; the result's bound names T' are renamed apart, so each application generates new datatypes. Sharing between parameter and result is a shared name in both. Reading 54.names."

rule 55 "local declaration" : strexp
  B |- strdec => E1      B (+) E1 |- strexp => E2
  ---------------------------------------------------
  B |- let strdec in strexp end => E2
  comment "(+) keeps the names generated by strdec apart from those generated in strexp."

rule 56 "declaration"
  C of B |- dec => E
  ---------------------------
  B |- dec => E
  comment "5.7 Structure-level Declarations. The Core judgement in the context of B; no principality condition (Appendix G.8)."

rule 57 "structure declaration"
  B |- strbind => SE
  --------------------------------------------
  B |- structure strbind => SE in Env

rule 58 "local declaration" : strdec
  B |- strdec1 => E1      B (+) E1 |- strdec2 => E2
  --------------------------------------------------------
  B |- local strdec1 in strdec2 end => E2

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
  comment "5.7 Structure Bindings. The names of E are added to T of B for the rest of the binding (not (+): E itself is not in scope). The ascribed forms are derived (Figure 18)."

rule 62 "basic signature expression"
  B |- spec => E
  --------------------------------
  B |- sig spec end => E
  comment "5.7 Signature Expressions. The first judgement gives an environment; rule 65 closes it to a signature."

rule 63 "signature identifier"
  B(sigid) = (T) E      T inter (T of B) = {}
  -------------------------------------------------
  B |- sigid => E
  comment "The signature's bound names are opened; they can always be renamed to be new (reading 54.names)."

rule 64 "type realisation"
  B |- sigexp => E      tyvarseq = alpha^(k)      C of B |- ty => tau
  E(longtycon) = (t, VE)      t notin T of B
  phi = {t |-> Lambda alpha^(k). tau}      Lambda alpha^(k). tau admits equality, if t does      phi(E) well-formed
  --------------------------------------------------------------------------------------------------------------
  B |- sigexp where type tyvarseq longtycon = ty => phi(E)
  comment "where type realises a flexible type name of the signature (not one of B) by a type function; equality and the well-formedness of datatypes (a datatype's name may only be realised by a type name, 4.9) are preserved. Appendix G.1; the and type form is derived (Figure 19)."

rule 65 "signature expression"
  B |- sigexp => E      T = tynames E \ (T of B)
  -------------------------------------------------
  B |- sigexp => (T) E
  comment "The type names the specification generated are bound; those of B stay free. Used where a signature is bound, constrains or is a parameter (rules 52, 53, 67, 86)."

rule 66 "signature declaration"
  B |- sigbind => G
  ----------------------------------------
  B |- signature sigbind => G
  comment "5.7 Signature Declarations."

rule 67 "signature binding"
  B |- sigexp => Sigma      <B |- sigbind => G>
  ----------------------------------------------------------------
  B |- sigid = sigexp <and sigbind> => {sigid |-> Sigma} <+ G>
  comment "5.7 Signature Bindings. The bindings of one declaration do not see each other."

rule 68 "value specification"
  C of B |- valdesc => VE
  ------------------------------------------
  B |- val valdesc => Clos VE in Env
  comment "5.7 Specifications. The types are closed: a specified value is as polymorphic as its type allows."

rule 69 "type specification"
  C of B |- typdesc => TE      forall (t, VE) in Ran TE, t does not admit equality
  -----------------------------------------------------------------------------------
  B |- type typdesc => TE in Env
  comment "The new names (rule 80) do not admit equality under type; reading 80.equality."

rule 70 "eqtype specification"
  C of B |- typdesc => TE      forall (t, VE) in Ran TE, t admits equality
  ---------------------------------------------------------------------------
  B |- eqtype typdesc => TE in Env
  comment "The same with equality: a matching structure must bind an equality type."

rule 71 "datatype specification"
  C of B (+) TE |- datdesc => VE, TE      forall (t, VE') in Ran TE, t notin T of B
  TE maximises equality
  ------------------------------------------------------------------------------------
  B |- datatype datdesc => (VE, TE) in Env
  comment "As rule 17: TE is both input and output, the names are new, as many as possible admit equality. Execution: recursive TE."

rule 72 "datatype replication specification"
  B(longtycon) = (theta, VE)      TE = {tycon |-> (theta, VE)}
  ----------------------------------------------------------------
  B |- datatype tycon = datatype longtycon => (VE, TE) in Env
  comment "As rule 18: the type structure of B is copied with its constructors (Appendix G.6)."

rule 73 "exception specification"
  C of B |- exdesc => VE
  ----------------------------------------------
  B |- exception exdesc => VE in Env
  comment "VE holds monotypes only (rule 83)."

rule 74 "structure specification"
  B |- strdesc => SE
  --------------------------------------------------
  B |- structure strdesc => SE in Env

rule 75 "include specification"
  B |- sigexp => E
  ------------------------------------
  B |- include sigexp => E
  comment "The environment of the included signature, with its names as rule 62 or 63 gives them; include sigid1 ... sigidn is derived (Figure 19)."

rule 76 "empty specification" : spec
  ---------------------------
  B |-  => {} in Env

rule 77 "sequential specification"
  B |- spec1 => E1      B (+) E1 |- spec2 => E2      Dom(E1) inter Dom(E2) = {}
  ---------------------------------------------------------------------------------
  B |- spec1 <;> spec2 => E1 + E2
  comment "No identifier may be specified twice in a sequence (also restriction 3.5.descriptions); spec2 sees spec1's names through (+)."

rule 78 "sharing specification"
  B |- spec => E      E(longtyconi) = (ti, VEi), i = 1..n
  t in {t1, ..., tn}      t admits equality, if some ti does
  {t1, ..., tn} inter T of B = {}      phi = {t1 |-> t, ..., tn |-> t}
  ------------------------------------------------------------------------------
  B |- spec sharing type longtycon1 = ... = longtyconn => phi(E)
  comment "The n type names, all flexible (not of B), are identified with one of them, which admits equality if any did (Appendix G.3). Arity equality is implicit in phi being a realisation. Reading 78.choice; sharing longstrid1 = ... is derived (Figure 19)."

rule 79 "value description"
  C |- ty => tau      <C |- valdesc => VE>
  ----------------------------------------------------------------
  C |- vid : ty <and valdesc> => {vid |-> (tau, #v)} <+ VE>
  comment "5.7 Value Descriptions. A type, not a scheme; rule 68 closes it. The status is v: a specified value is never a constructor."

rule 80 "type description"
  tyvarseq = alpha^(k)      t notin T of C      arity t = k
  <C |- typdesc => TE      t notin tynames TE>
  ---------------------------------------------------------------------
  C |- tyvarseq tycon <and typdesc> => {tycon |-> (t, {})} <+ TE>
  comment "5.7 Type Descriptions. A new type name of the right arity with an empty constructor environment: datatype s = C type t sharing type t = s is legal, but t binds no constructors. Execution: fresh t (reading 80.fresh)."

rule 81 "datatype description"
  tyvarseq = alpha^(k)      C, alpha^(k) t |- condesc => VE      arity t = k
  <C |- datdesc' => VE', TE'      forall (t', VE'') in Ran TE', t <> t'>
  -----------------------------------------------------------------------------
  C |- tyvarseq tycon = condesc <and datdesc'> =>
        (Clos VE <+ VE'>, {tycon |-> (t, Clos VE)} <+ TE'>)
  comment "5.7 Datatype Descriptions. As rule 28: t is free here and rule 71's recursion fixes it; the descriptions of one datdesc get distinct names."

rule 82 "constructor description"
  <C |- ty => tau'>      <<C, tau |- condesc => VE>>
  --------------------------------------------------------------------------
  C, tau |- vid <of ty> << | condesc>> =>
        {vid |-> (tau, #c)} <+ {vid |-> (tau' -> tau, #c)}> <<+ VE>>
  comment "5.7 Constructor Descriptions. As rule 29."

rule 83 "exception description"
  <C |- ty => tau      tyvars(tau) = {}>      <<C |- exdesc => VE>>
  --------------------------------------------------------------------------
  C |- vid <of ty> <<and exdesc>> =>
        {vid |-> (exn, #e)} <+ {vid |-> (tau -> exn, #e)}> <<+ VE>>
  comment "5.7 Exception Descriptions. As rule 30, but a specified exception's type may contain no type variables (there is no val to scope them)."

rule 84 "structure description"
  B |- sigexp => E      <B + tynames E |- strdesc => SE>
  ----------------------------------------------------------------
  B |- strid : sigexp <and strdesc> => {strid |-> E} <+ SE>
  comment "5.7 Structure Descriptions. The environment of the signature, its names added to T of B for the rest of the description, as rule 61."

rule 85 "functor declaration"
  B |- funbind => F
  ------------------------------------
  B |- functor funbind => F
  comment "5.7 Functor Declarations."

rule 86 "functor binding"
  B |- sigexp => (T) E      B (+) {strid |-> E} |- strexp => E'
  T inter (T of B) = {}      T' = tynames E' \ ((T of B) union T)
  <B |- funbind => F>
  --------------------------------------------------------------------
  B |- funid ( strid : sigexp ) = strexp <and funbind> =>
        {funid |-> (T)(E, (T') E')} <+ F>
  comment "5.7 Functor Bindings. The parameter's names T act as constants in the body ((+) puts them in T of B); the names the body generates, T', are bound in the result, so every name free in the functor signature is free in B. The ascribed forms are derived (Figure 18). Reading 54.names."

rule 87 "structure-level declaration" : topdec
  B |- strdec => E      <B (+) E |- topdec => B'>
  B'' = (tynames E, E) in Basis <+ B'>      tyvars B'' = {}
  --------------------------------------------------------------
  B |- strdec <topdec> => B''
  comment "5.7 Top-level Declarations. The names of E enter T of the basis; no free type variable may enter the basis (Appendix G.8: so that none is reported; reading 87.free)."

rule 88 "signature declaration" : topdec
  B |- sigdec => G      <B (+) G |- topdec => B'>
  B'' = (tynames G, G) in Basis <+ B'>
  --------------------------------------------------------------
  B |- sigdec <topdec> => B''
  comment "A signature contains no type variables, so no condition on them."

rule 89 "functor declaration" : topdec
  B |- fundec => F      <B (+) F |- topdec => B'>
  B'' = (tynames F, F) in Basis <+ B'>      tyvars B'' = {}
  --------------------------------------------------------------
  B |- fundec <topdec> => B''
  comment "As rule 87; a functor body may leave a type variable free in F."

(* --------------------------------------------------------------------- *)
(* 7.3  Inference rules of the dynamic semantics of Modules                *)
(* A sentence s, A |- phrase => A', s' with A a basis, an interface       *)
(* basis or empty; written without s and p as the book writes them, the  *)
(* state and exception conventions of 6.7 restoring them.  Only strexp,  *)
(* strdec, strbind and topdec can have a side effect or raise a packet.  *)
(* --------------------------------------------------------------------- *)

semantics dynamic

judgement B |- strexp => E/p         under state, packets   "Structure Expressions"
judgement B |- strdec => E/p         under state, packets   "Structure-level Declarations"
judgement B |- strbind => SE/p       under state, packets   "Structure Bindings"
judgement IB |- sigexp => I                                 "Signature Expressions"
judgement IB |- sigdec => G                                 "Signature Declarations"
judgement IB |- sigbind => G                                "Signature Bindings"
judgement IB |- spec => I                                   "Specifications"
judgement |- valdesc => VI                                  "Value Descriptions"
judgement |- typdesc => TI                                  "Type Descriptions"
judgement |- datdesc => VI, TI                              "Datatype Descriptions"
judgement |- condesc => VI                                  "Constructor Descriptions"
judgement |- exdesc => VI                                   "Exception Descriptions"
judgement IB |- strdesc => SI                               "Structure Descriptions"
judgement B |- funbind => F                                 "Functor Bindings"
judgement B |- fundec => F                                  "Functor Declarations"
judgement B |- topdec => B'/p        under state, packets   "Top-level Declarations"

rule 150 "basic structure expression"
  B |- strdec => E
  -------------------------------------
  B |- struct strdec end => E
  comment "7.3 Structure Expressions."

rule 151 "structure identifier"
  B(longstrid) = E
  ----------------------------
  B |- longstrid => E

rule 152 "transparent constraint"
  B |- strexp => E      Inter B |- sigexp => I
  ------------------------------------------------
  B |- strexp : sigexp => E |> I
  comment "The signature is evaluated to an interface in the interface basis of B, and E is cut down to it (7.2): a later open of the structure produces no more components than the static semantics saw."

rule 153 "opaque constraint"
  B |- strexp => E      Inter B |- sigexp => I
  ------------------------------------------------
  B |- strexp :> sigexp => E |> I
  comment "Dynamically the same as rule 152: abstraction is static."

rule 154 "functor application"
  B(funid) = (strid : I, strexp', B')
  B |- strexp => E      B' + {strid |-> E |> I} |- strexp' => E'
  ------------------------------------------------------------------
  B |- funid ( strexp ) => E'
  comment "The closure's body is evaluated in the closure's basis with the argument cut down to the parameter interface, so that an open of strid inside the body sees what the static elaboration saw."

rule 155 "local declaration" : strexp
  B |- strdec => E      B + E |- strexp => E'
  -----------------------------------------------
  B |- let strdec in strexp end => E'

rule 156 "declaration"
  E of B |- dec => E'
  ---------------------------
  B |- dec => E'
  comment "7.3 Structure-level Declarations. The Core judgement in the environment of B."

rule 157 "structure declaration"
  B |- strbind => SE
  --------------------------------------------
  B |- structure strbind => SE in Env

rule 158 "local declaration" : strdec
  B |- strdec1 => E1      B + E1 |- strdec2 => E2
  ------------------------------------------------------
  B |- local strdec1 in strdec2 end => E2

rule 159 "empty declaration" : strdec
  ---------------------------
  B |-  => {} in Env

rule 160 "sequential declaration"
  B |- strdec1 => E1      B + E1 |- strdec2 => E2
  ------------------------------------------------------
  B |- strdec1 <;> strdec2 => E1 + E2

rule 161 "structure binding"
  B |- strexp => E      <B |- strbind => SE>
  -------------------------------------------------------------
  B |- strid = strexp <and strbind> => {strid |-> E} <+ SE>
  comment "7.3 Structure Bindings. The conventions evaluate the bindings left to right; the ascribed forms are derived (Figure 18)."

rule 162 "basic signature expression"
  IB |- spec => I
  ----------------------------------
  IB |- sig spec end => I
  comment "7.3 Signature Expressions. A signature expression evaluates to an interface in an interface basis: no values are involved."

rule 163 "signature identifier"
  IB(sigid) = I
  ----------------------
  IB |- sigid => I

rule 164 "signature declaration"
  IB |- sigbind => G
  -------------------------------------------
  IB |- signature sigbind => G
  comment "7.3 Signature Declarations."

rule 165 "signature binding"
  IB |- sigexp => I      <IB |- sigbind => G>
  ---------------------------------------------------------------
  IB |- sigid = sigexp <and sigbind> => {sigid |-> I} <+ G>
  comment "7.3 Signature Bindings."

rule 166 "value specification"
  |- valdesc => VI
  -----------------------------------------
  IB |- val valdesc => VI in Int
  comment "7.3 Specifications. The descriptions need no basis: an interface records domains and statuses only."

rule 167 "type specification"
  |- typdesc => TI
  -----------------------------------------
  IB |- type typdesc => TI in Int

rule 168 "eqtype specification"
  |- typdesc => TI
  -----------------------------------------
  IB |- eqtype typdesc => TI in Int

rule 169 "datatype specification"
  |- datdesc => VI, TI
  ------------------------------------------------
  IB |- datatype datdesc => (VI, TI) in Int
  comment "The constructors enter the value interface with status c, so that a cut-down keeps them constructors."

rule 170 "datatype replication specification"
  IB(longtycon) = VI      TI = {tycon |-> VI}
  ---------------------------------------------------------------------
  IB |- datatype tycon = datatype longtycon => (VI, TI) in Int
  comment "The replicated constructors are found in the interface basis, which is why specifications see structures through Inter."

rule 171 "exception specification"
  |- exdesc => VI
  ---------------------------------------------
  IB |- exception exdesc => VI in Int

rule 172 "structure specification"
  IB |- strdesc => SI
  -----------------------------------------------
  IB |- structure strdesc => SI in Int

rule 173 "include specification"
  IB |- sigexp => I
  --------------------------------------
  IB |- include sigexp => I

rule 174 "empty specification" : spec
  --------------------------
  IB |-  => {} in Int

rule 175 "sequential specification"
  IB |- spec1 => I1      IB + I1 |- spec2 => I2
  ----------------------------------------------------
  IB |- spec1 <;> spec2 => I1 + I2
  comment "spec2 sees spec1's interface (for replication)."

rule 176 "value description"
  <|- valdesc => VI>
  ------------------------------------------------------------
  |- vid <and valdesc> => {vid |-> #v} <+ VI>
  comment "7.3 Value Descriptions. The reduced syntax has dropped : ty; a specified value has status v."

rule 177 "type description"
  <|- typdesc => TI>
  ------------------------------------------------------------
  |- tyvarseq tycon <and typdesc> => {tycon |-> {}} <+ TI>
  comment "7.3 Type Descriptions. No constructors."

rule 178 "datatype description"
  |- condesc => VI      <|- datdesc' => VI', TI'>
  --------------------------------------------------------------------------------------
  |- tyvarseq tycon = condesc <and datdesc'> => VI <+ VI'>, {tycon |-> VI} <+ TI'>
  comment "7.3 Datatype Descriptions. As rule 128 over interfaces."

rule 179 "constructor description"
  <|- condesc => VI>
  ---------------------------------------------------------
  |- vid < | condesc> => {vid |-> #c} <+ VI>
  comment "7.3 Constructor Descriptions. The reduced syntax has dropped of ty."

rule 180 "exception description"
  <|- exdesc => VI>
  ---------------------------------------------------------
  |- vid <and exdesc> => {vid |-> #e} <+ VI>
  comment "7.3 Exception Descriptions. Likewise; status e."

rule 181 "structure description"
  IB |- sigexp => I      <IB |- strdesc => SI>
  ----------------------------------------------------------------
  IB |- strid : sigexp <and strdesc> => {strid |-> I} <+ SI>
  comment "7.3 Structure Descriptions."

rule 182 "functor binding"
  Inter B |- sigexp => I      <B |- funbind => F>
  --------------------------------------------------------------------
  B |- funid ( strid : sigexp ) = strexp <and funbind> =>
        {funid |-> (strid : I, strexp, B)} <+ F>
  comment "7.3 Functor Bindings. A functor closure: the parameter's interface (for the cut-down of rule 154), the body and the basis of the declaration. The book prints IB for B in the option and the conclusion; the judgement is B |- funbind => F and the closure stores B (a typographical error, as HaMLet notes)."

rule 183 "functor declaration"
  B |- funbind => F
  ------------------------------------
  B |- functor funbind => F
  comment "7.3 Functor Declarations."

rule 184 "structure-level declaration" : topdec
  B |- strdec => E      B' = E in Basis      <B + B' |- topdec => B''>
  --------------------------------------------------------------------------
  B |- strdec <topdec> => B' <'>
  comment "7.3 Top-level Declarations. As printed, the conclusion of the optional form gives B'' alone; the intent is B' + B'' (Rossberg's defect list: a typographical error in rules 184-186), which the Programs rules and main.sml's loop use."

rule 185 "signature declaration" : topdec
  Inter B |- sigdec => G      B' = G in Basis      <B + B' |- topdec => B''>
  ---------------------------------------------------------------------------------
  B |- sigdec <topdec> => B' <'>
  comment "The signature declaration is evaluated in the interface basis of B; the typographical error of rule 184 recurs."

rule 186 "functor declaration" : topdec
  B |- fundec => F      B' = F in Basis      <B + B' |- topdec => B''>
  --------------------------------------------------------------------------
  B |- fundec <topdec> => B' <'>
  comment "As rule 184."

(* --------------------------------------------------------------------- *)
(* Appendix A  Derived forms of Modules (Figures 18 and 19)                *)
(* The equivalent form of the program-level form exp ; <program> is in   *)
(* programs.rs.  Appendix B: the full grammar of Modules is Figures 6-8   *)
(* with these derived forms.                                               *)
(* --------------------------------------------------------------------- *)

derived strbind  strid : sigexp = strexp <and strbind>      ==> strid = strexp : sigexp <and strbind>
derived strbind  strid :> sigexp = strexp <and strbind>     ==> strid = strexp :> sigexp <and strbind>
derived strexp   funid ( strdec )                           ==> funid ( struct strdec end )
derived funbind  funid ( strid : sigexp ) : sigexp' = strexp <and funbind>    ==> funid ( strid : sigexp ) = strexp : sigexp' <and funbind>
derived funbind  funid ( strid : sigexp ) :> sigexp' = strexp <and funbind>   ==> funid ( strid : sigexp ) = strexp :> sigexp' <and funbind>
derived funbind  funid ( spec ) <: sigexp> = strexp <and funbind>    ==> funid ( strid : sig spec end ) = let open strid in strexp <: sigexp> end <and funbind>     "strid new"
derived funbind  funid ( spec ) <:> sigexp> = strexp <and funbind>   ==> funid ( strid : sig spec end ) = let open strid in strexp <:> sigexp> end <and funbind>   "strid new"
derived spec     type tyvarseq tycon = ty                   ==> include sig type tyvarseq tycon end where type tyvarseq tycon = ty
derived spec     type tyvarseq1 tycon1 = ty1 and ... and tyvarseqn tyconn = tyn   ==> type tyvarseq1 tycon1 = ty1 ; ... ; type tyvarseqn tyconn = tyn
derived spec     include sigid1 ... sigidn                  ==> include sigid1 ; ... ; include sigidn
derived spec     spec sharing longstrid1 = ... = longstridk ==> spec sharing type longtycon1 = longtycon1' ... sharing type longtyconm = longtyconm'
          (* the equivalent form holds every sharing type longstridi.longtycon = longstridj.longtycon (1 <= i < j <= k) with both sides
             long type constructors specified by spec, directly or through signature identifiers and include; the order is immaterial *)
derived sigexp   sigexp where type tyvarseq1 longtycon1 = ty1 and type ... and type tyvarseqn longtyconn = tyn
                                                            ==> sigexp where type tyvarseq1 longtycon1 = ty1 where type ... where type tyvarseqn longtyconn = tyn

(* Appendix C and D: the initial bases bind no signatures and no functors, F0 = {} and G0 = {}; the lines are in core.rs's basis sections. *)

(* --------------------------------------------------------------------- *)
(* Appendix B  How the grammar of Modules is parsed (core.rs has the Core  *)
(* part and docs/spec.md the line forms).                                  *)
(* --------------------------------------------------------------------- *)

parsing
  (* strdec1 <;> strdec2 is associative (rules 60 and 162): a list nested to the right, as the Core's; spec1 <;> spec2
     nests to the left, so that a sharing specification's spec is everything before it; topdec ::= strdec <topdec> is
     a list already, whose members are not empty *)
  sequence strdec (R), spec (L), topdec (R)
  (* a core declaration at structure level is one strdec of its own, as HaMLet (Parser.grm) and Rune
     (src/frontend/parser.sml) read it: the dec of strdec ::= dec is not a sequence, the empty declaration or local *)
  level strdec/dec  excludes dec/dec <;> dec, dec/, dec/local dec in dec end
  (* a strdec at top level is one topdec of its own (the same reading); with it no topdec holds a strdec followed by a
     semicolon, which is restriction 3.4.topdec *)
  level topdec/strdec <topdec>  excludes strdec/strdec <;> strdec
  (* Rossberg's rule for Figure 7 (sml-defects, section 3): sequential and sharing specifications are left-associative
     at one level, the sharing specification's spec is not empty; the same for Figure 19's sharing of structures *)
  sharing spec/spec sharing type longtycon = ... = longtyconn
  sharing spec/spec sharing longstrid = ... = longstridk
  (* the two functor forms of Figure 18 over a spec accept one text when neither has its result signature *)
  prefer funbind/funid ( spec ) <: sigexp> = strexp <and funbind>  over funbind/funid ( spec ) <:> sigexp> = strexp <and funbind>
  (* where a derived form of Figure 19 and the grammar accept one text with one meaning, the grammar's reading is kept:
     include sigid is include sigexp, and the single type abbreviation and the single where type are their base forms *)
  prefer spec/include sigexp  over spec/include sigid ... sigidn
  prefer spec/type tyvarseq tycon = ty  over spec/type tyvarseq tycon = ty and ... and tyvarseqn tyconn = tyn
  prefer sigexp/sigexp where type tyvarseq longtycon = ty  over sigexp/sigexp where type tyvarseq longtycon = ty and type ... and type tyvarseqn longtyconn = tyn

(* --------------------------------------------------------------------- *)
(* execution  What the engine needs that the rules do not say; nothing   *)
(* here changes what is typeset.                                           *)
(* --------------------------------------------------------------------- *)

execution
  mode B |- strexp => E           : in in out
  mode B |- strdec => E           : in in out
  mode B |- strbind => SE         : in in out
  mode B |- sigexp => E           : in in out
  mode B |- sigexp => Sigma       : in in out
  mode B |- sigdec => G           : in in out
  mode B |- sigbind => G          : in in out
  mode B |- spec => E             : in in out
  mode C |- valdesc => VE         : in in out
  mode C |- typdesc => TE         : in in out
  mode C |- datdesc => VE, TE     : in in out out
  mode C, tau |- condesc => VE    : in in in out
  mode C |- exdesc => VE          : in in out
  mode B |- strdesc => SE         : in in out
  mode B |- fundec => F           : in in out
  mode B |- funbind => F          : in in out
  mode B |- topdec => B'          : in in out
  mode B |- strexp => E/p         : in in out      (* the state is threaded, in before and out after, as in core.rs *)
  mode B |- strdec => E/p         : in in out
  mode B |- strbind => SE/p       : in in out
  mode IB |- sigexp => I          : in in out
  mode IB |- sigdec => G          : in in out
  mode IB |- sigbind => G         : in in out
  mode IB |- spec => I            : in in out
  mode |- valdesc => VI           : in out
  mode |- typdesc => TI           : in out
  mode |- datdesc => VI, TI       : in out out
  mode |- condesc => VI           : in out
  mode |- exdesc => VI            : in out
  mode IB |- strdesc => SI        : in in out
  mode B |- funbind => F          : in in out
  mode B |- fundec => F           : in in out
  mode B |- topdec => B'/p        : in in out
  (* fresh names: rule 80's t is a new type name of arity k (reading 80.fresh); its equality attribute is undetermined until the
     condition of rule 69 or 70 settles it (reading 80.equality); rule 71's names come from the skeleton and 4.9's fixpoint *)
  premise  t notin T of C                   fresh t
  (* recursive: rule 71 as rule 17; the skeleton is {tycon |-> (t, {})}, t fresh of arity |tyvarseq|; agree on the t *)
  premise  C of B (+) TE |- datdesc => VE, TE   recursive TE by tynames
  (* signature instantiation and matching are functions of the signature and the environment (reading 5.6.match): the
     realisation is read off E at the paths of the bound names, then E > E' is checked by the clauses of 5.5; the
     instantiation of rule 54 also renames the result's bound names T' apart (reading 54.names) *)
  premise  Sigma >= E' < E                  function
  premise  (T') E' >= E'' < E               function
  premise  B(funid) >= (E'', (T') E'), E > E''   function
  (* after: evaluated once the judgement premises of the rule are solved *)
  premise  T = tynames E \ (T of B)         function, after      (* rule 65 *)
  premise  T' = tynames E' \ ((T of B) union T)   function, after   (* rule 86 *)
  premise  T inter (T of B) = {}            check, after         (* rules 63 and 86: satisfied by renaming (63: the lookup B(sigid) returns the
                                                                     signature with its bound names renamed apart, reading 54.names) and by construction (86) *)
  premise  T' inter (T of B) = {}           check, after         (* rule 53: T' is rule 65's, disjoint by construction *)
  premise  (tynames E union T of B) inter T' = {}   check, after   (* rule 54: T' are the new names the instantiation chose (reading 54.names) *)
  premise  tyvars B'' = {}                  check, after         (* rules 87 and 89: reading 87.free *)
  premise  forall (t, VE') in Ran TE, t notin T of B   check, after   (* rule 71: the t are new by the skeleton *)
  premise  B'' = (tynames E, E) in Basis + B'   function, after  (* rules 87-89, with and without the option *)
  premise  B'' = (tynames E, E) in Basis    function, after
  premise  B'' = (tynames G, G) in Basis + B'   function, after
  premise  B'' = (tynames G, G) in Basis    function, after
  premise  B'' = (tynames F, F) in Basis + B'   function, after
  premise  B'' = (tynames F, F) in Basis    function, after
  (* rule 78: t is chosen among the ti (reading 78.choice: the engine's generator yields the first ti that admits equality, else
     t1, so the search is one step), then the conditions on the choice are checked; the indexed lookup runs once per
     longtyconi and binds the vectors t^(k) and VE^(k); phi is checked to be a realisation (5.2: the arities agree) *)
  premise  t in {t1, ..., tn}               generator
  premise  t admits equality, if some ti does   check
  premise  {t1, ..., tn} inter T of B = {}  check
  premise  phi = {t1 |-> t, ..., tn |-> t}  function
  premise  E(longtyconi) = (ti, VEi), i = 1..n   lookup
  (* rule 64 *)
  premise  E(longtycon) = (t, VE)           lookup
  premise  t notin T of B                   check
  premise  phi = {t |-> Lambda alpha^(k). tau}   function
  premise  Lambda alpha^(k). tau admits equality, if t does   check
  premise  phi(E) well-formed               check
  (* the rest follows from the dataflow *)
  premise  forall (t, VE) in Ran TE, t does not admit equality   check
  premise  forall (t, VE) in Ran TE, t admits equality           check
  premise  B(longstrid) = E                 lookup
  premise  B(sigid) = (T) E                 lookup
  premise  B(longtycon) = (theta, VE)       lookup
  premise  TE = {tycon |-> (theta, VE)}     function
  premise  tyvars(tau) = {}                 check
  premise  t notin tynames TE               check
  premise  Dom(E1) inter Dom(E2) = {}       check
  premise  B(funid) = (strid : I, strexp', B')   lookup
  premise  IB(sigid) = I                    lookup
  premise  IB(longtycon) = VI               lookup
  premise  TI = {tycon |-> VI}              function
  premise  B' = E in Basis                  function            (* rules 184-186 *)
  premise  B' = G in Basis                  function
  premise  B' = F in Basis                  function
  (* the tail-call schema (D7, core.rs): the dynamic rules whose last premise is a judgement with the conclusion's outputs
     and state; the engine runs that premise in tail position (--check-spec reports the shape against this list) *)
  tail rule 150, 154, 155, 156, 158, 162, 164, 173, 183, 184, 185, 186

(* --------------------------------------------------------------------- *)
(* reading  What the book leaves open in Modules, each named and          *)
(* attached to the rule or section it decides.                             *)
(* --------------------------------------------------------------------- *)

reading 54.names "generative type names are counters"
  The names a derivation generates in Modules are the least type names not
  yet used in it, as 17.fresh: the bound names T' of a functor signature,
  renamed apart at each application (rule 54's side condition, which the
  book says can always be satisfied by renaming); the names T' a functor
  body generates (rule 86), which rule 54 then renames per application; the
  names of a type or datatype specification (rules 71 and 80); and the bound
  names of an opaque constraint's signature (rule 53's T') and of B(sigid)
  (rule 63), renamed to be disjoint from T of B.  Two applications of one
  functor give two sets of names (generativity; the calibration's
  err.functor_generative_types).

reading 5.6.match "matching finds the realisation by the structure's type names"
  Sigma >= E' < E (5.6) asks for a realisation phi with Supp phi subset T.
  The engine reads phi off E: for each bound t of Sigma = (T) E0, located at
  a type constructor of E0's type environments, phi(t) is the type function E
  binds to that constructor; E' is phi(E0) cut down to the domains of E0; the
  enrichment E > E' (5.5) is then checked componentwise, a value by the
  instantiation of its scheme in E to the type in E'.  Functor signature
  instantiation (rule 54) matches the parameter the same way and applies phi
  to the result.  (HaMLet's Sig.match reads the same.)

reading 78.choice "the shared name is the first that admits equality"
  Rule 78 lets t be any of t1 ... tn with the equality condition; the engine
  takes the first ti that admits equality if any does, else t1.

reading 80.fresh "type names of specifications are a counter"
  t notin T of C in rule 80 is satisfied as 17.fresh; the arity is that of
  tyvarseq.

reading 80.equality "the equality attribute of a specified type is the specification's"
  Rule 80 admits any new t; rules 69, 70 and 71 then require that it does not
  admit equality, admits it, or is settled by "TE maximises equality".  The
  engine gives the name of rule 80 no equality under type, equality under
  eqtype, and the fixpoint of 4.9 under datatype, so that the conditions hold
  rather than being searched for.

reading 87.free "a free type variable at top level is an error"
  Rules 87 and 89 require tyvars B'' = {}.  Appendix G.8 says the purpose is
  that no free type variable is reported to the user, and that an
  implementation may either replace such variables by arbitrary monotypes or
  refuse to elaborate.  The engine refuses: a type variable of E still
  undetermined once the top-level declaration has elaborated (after the
  defaulting of E.default and the closing of 4.11.records) fails the
  condition, as does an explicit type variable rules 15 and 26 could not
  generalise (the calibration's err.toplevel_tyvar).  HaMLet refuses likewise
  and adds, as intended but not stated, that no undetermined type remains.
  A functor's result is part of F: rule 89's tyvars B'' = {} reaches into
  the result signature of a functor declaration, so `functor F () = struct
  val id = (fn x => x) (fn x => x) end` is rejected at the declaration (its
  id's type holds a type variable the value restriction left undetermined),
  as Rune rejects it (ty.infer.valuerestriction, kind toplevel-free-tyvar);
  the layer takes the rule's text, which Rune and the book agree on.  HaMLet
  reads its undetermined-types check per top-level declaration without
  looking into a functor's result, lets the declaration through and fails
  at the second application (`B.id true`, type mismatch), Rossberg's
  Section 5.7 principality item: the corpus's minor_functor_principal, a
  difference of kind and place, not of verdict.

(* --------------------------------------------------------------------- *)
(* restriction  3.5 Syntactic restrictions of Modules and Figure 8's       *)
(* restriction on top-level declarations.                                  *)
(* --------------------------------------------------------------------- *)

restriction 3.5.bindings "No binding strbind, sigbind or funbind may bind the same identifier twice."
restriction 3.5.descriptions "No description valdesc, typdesc, datdesc, exdesc or strdesc may describe the same identifier twice; this applies also to value identifiers within a datdesc."
restriction 3.5.tyvarseq "No tyvarseq may contain the same tyvar twice."
restriction 3.5.tyvars "Any tyvar occurring on the right side of a datdesc of the form tyvarseq tycon = ... must occur in the tyvarseq; similarly, in a signature expression of the form sigexp where type tyvarseq longtycon = ty, any tyvar occurring in ty must occur in tyvarseq."
restriction 3.5.reserved "No datdesc, valdesc or exdesc may describe true, false, nil, :: or ref; no datdesc or exdesc may describe it."
restriction 3.4.topdec "No topdec may contain, as an initial segment, a strdec followed by a semicolon."

(* ===================================================================== *)
(* Census (printed by `bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs --check-spec`) *)
(*   rules: static 50-89 (40 texts, 60 instances), dynamic 150-186 (37     *)
(*     texts, 51 instances): 77 rule texts, 111 instances, each number     *)
(*     once; option expansion gives the instances the loader reports.     *)
(*   judgements: 17 static (the 16 sections of 5.7 and the second form of  *)
(*     signature expressions), 16 dynamic (7.3).                          *)
(*   grammar: 16 phrase classes of Figures 6-8, 39 productions, 29 named.  *)
(*   defines: 15, of which builtin 1: phi(A), the application of a         *)
(*     realisation (5.2).                                                  *)
(*   premises over the 111 instances: 205 (134 judgement, 1 recursive (71),*)
(*     1 generator (78), 2 fresh (80), 22 after, 14 function(rev), 15      *)
(*     function, 14 check, 2 delayed (81)).                                *)
(*   execution: 33 mode lines, 43 premise entries, 1 recursive; readings 6;*)
(*     restrictions 6; derived forms 12.                                   *)
(*   warnings: 0 loader; 4 mode (rule 81's t, as rule 28's); 2 undetermined*)
(*     outputs (rule 81's t).                                               *)
(* ===================================================================== *)
