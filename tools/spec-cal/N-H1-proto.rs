(* ===================================================================== *)
(* runespec, draft surface syntax (H1), specimen N of                    *)
(* The Definition of Standard ML (Revised), 1997.                        *)
(*                                                                       *)
(* Conventions of this draft:                                            *)
(*   - A spec is sections: syntax, grammar, objects, metavars, define,   *)
(*     judgement, rule, derived, fixity, execution, reading.             *)
(*   - Rule text is the book's: premises above a line of dashes,         *)
(*     conclusion below; side conditions are premises that are not       *)
(*     judgements (an equation, a membership, a predicate). The LaTeX    *)
(*     backend typesets the rule text and nothing else.                  *)
(*   - <...> and <<...>> are the book's first and second options, in     *)
(*     grammar and in rules (all present or all absent, per instance).   *)
(*   - Metavariables are declared once with their object class;          *)
(*     primes and digits decorate them (tau', VE1).                      *)
(*   - Everything that decides what the book leaves open lives in the    *)
(*     `execution` and `reading` sections, never in a rule.              *)
(*   - ASCII spellings: |- for turnstile, => for the arrow of a          *)
(*     sentence, -> for function types, notin, (+) for ⊕, |> for ↓,      *)
(*     > for instantiation σ ≻ τ, < for enrichment, >= for Σ ≥ E.        *)
(*     The parser also accepts the Unicode glyphs.                       *)
(* ===================================================================== *)

spec SML97.N

(* --------------------------------------------------------------------- *)
(* 2  Syntax of the Core (Figures 1-4), the slice N needs                  *)
(* --------------------------------------------------------------------- *)

syntax                                            (* Section 2.4, Figure 1 *)
  class scon    : SCon                            (* special constants *)
  class vid     : VId      lab : Lab     tycon : TyCon    tyvar : TyVar
  class strid   : StrId    funid : FunId
  class longvid : LongVId     = strid.* vid       (* Section 2.4: long ids *)
  class longtycon : LongTyCon = strid.* tycon
  class longstrid : LongStrId = strid.* strid
  reserved  and as case datatype do else end exception fn fun handle if in
            infix infixr let local nonfix of op open orelse raise rec then
            type val with withtype while struct sig signature structure
            functor

grammar                                           (* Figures 2-4, 6-8 *)
  atexp   ::= scon                                "special constant"
            | <op> longvid                        "value identifier"
            | { <exprow> }                        "record"
            | let dec in exp end                  "local declaration"
            | ( exp )
  exprow  ::= lab = exp <, exprow>                "expression row"
  exp     ::= atexp
            | exp atexp                           "application"
            | exp : ty                            "typed (PROTO: added, rule 9)"
            | exp handle match                    "handle exception"
            | raise exp                           "raise exception"
            | fn match                            "function"
  match   ::= mrule < | match>
  mrule   ::= pat => exp
  dec     ::= val tyvarseq valbind                "value declaration"
            | datatype datbind                    "datatype declaration"
            | exception exbind                    "exception declaration"
            | type typbind                        "type declaration (PROTO: added, rule 16)"
            | local dec1 in dec2 end              "local declaration (PROTO: added, rule 21)"
            | dec1 <;> dec2                       "sequential declaration"
            |                                     "empty declaration"
  valbind ::= pat = exp <and valbind>
            | rec valbind
  typbind ::= tyvarseq tycon = ty <and typbind>   "(PROTO: added, rule 27)"
  datbind ::= tyvarseq tycon = conbind <and datbind>
  conbind ::= <op> vid <of ty> < | conbind>
  exbind  ::= <op> vid <of ty> <and exbind>
  atpat   ::= _                                   "wildcard"
            | scon
            | <op> longvid
            | { <patrow> }
            | ( pat )
  patrow  ::= ...                                 "wildcard"
            | lab = pat <, patrow>
  pat     ::= atpat
            | <op> longvid atpat                  "constructed pattern"
            | pat : ty                            "typed"
            | <op> vid <: ty> as pat              "layered"
  ty      ::= tyvar
            | tyseq longtycon                     "type construction"
            | { <tyrow> }                         "record type (PROTO: added, rule 45)"
            | ty -> ty'                           "function type"
            | ( ty )
  tyrow   ::= lab : ty <, tyrow>                  "type-expression row (PROTO: added)"
  tyseq   ::= ty | | ( ty1 , ... , tyn )          "n >= 2"
  tyvarseq ::= tyvar | | ( tyvar1 , ... , tyvarn )
  strexp  ::= struct strdec end                   "generative"
            | longstrid
            | strexp : sigexp                     "transparent constraint"
            | funid ( strexp )                    "functor application"
  strdec  ::= dec | structure strbind | strdec1 <;> strdec2 |
  strbind ::= strid = strexp <and strbind>
  funbind ::= funid ( strid : sigexp ) = strexp <and funbind>
  sigexp  ::= sig spec end                        "(PROTO: added; N's rules 52/86 mention sigexp without a grammar)"
  spec    ::= val valdesc | type typdesc | spec1 <;> spec2 |      "(PROTO: added, the slice the tests need)"
  valdesc ::= vid : ty <and valdesc>              "(PROTO: added)"
  typdesc ::= tyvarseq tycon <and typdesc>        "(PROTO: added)"

(* --------------------------------------------------------------------- *)
(* 4.2  Compound objects of the static semantics (Figure 10)              *)
(* --------------------------------------------------------------------- *)

objects
  TyVar alpha                                     (* with equality attribute *)
  TyName t          with arity : nat, equality : bool
  Type tau      ::= alpha                         "type variable"
                  | rho                           "record type"
                  | tau1 -> tau2                  "function type"
                  | tau^(k) t                     "constructed type"
  RowType rho     = Lab -fin-> Type
  TypeScheme sigma ::= forall alpha^(k). tau
  TypeFcn theta    ::= Lambda alpha^(k). tau
  TyStr           = TypeFcn * ValEnv
  TyEnv TE        = TyCon -fin-> TyStr
  IdStatus is   ::= #v | #c | #e      (* PROTO: #-constants; plain v collided with the metavariable v *)
  ValEnv VE       = VId -fin-> TypeScheme * IdStatus
  StrEnv SE       = StrId -fin-> Env
  Env E           = SE, TE, VE
  TyNameSet T     = set TyName
  TyVarSet U      = set TyVar
  Context C       = T, U, E
  (* Modules, Figure 11 *)
  Sig Sigma     ::= (T) E
  FunSig Phi    ::= (T) (E, (T') E')
  SigEnv G        = SigId -fin-> Sig
  FunEnv F        = FunId -fin-> FunSig
  Basis B         = T, F, G, E

(* Figure 13: compound objects of the dynamic semantics *)
  Addr a
  ExName en
  BasVal b      ::= =
  SVal sv                                         (* special values *)
  Val v         ::= sv | b | (vid, v')            "constructed"
                  | en | (en, v')                 "exception value"
                  | a | r | (match, E, VE)        "address, record, closure"
                  | ref | :=                      (* the assignment ops *)
  Record r        = Lab -fin-> Val
  ExVal e         = en | (en, v)       (* PROTO: the book's e in ExVal was undeclared *)
  Pack p        ::= [ ExVal ]
  Mem mem         = Addr -fin-> Val
  ExNameSet ens   = set ExName
  State s         = mem, ens
  DValEnv  VE     = VId -fin-> Val * IdStatus     (* the dynamic VE *)
  DEnv     E      = SE, TE, VE                    (* the dynamic Env *)
  FAIL                                            (* pattern failure *)
  Int I           = (* interface, Section 7.2 *)  IE, TE, VE'
  DBasis B        = F, G, E

metavars
  C : Context   B : Basis   E : Env   VE : ValEnv   TE : TyEnv   SE : StrEnv
  T : TyNameSet   U : TyVarSet   tau : Type   sigma : TypeScheme
  theta : TypeFcn   rho : RowType   alpha : TyVar   t : TyName   k : nat
  Sigma : Sig   Phi : FunSig   F : FunEnv
  s : State   mem : Mem   a : Addr   en : ExName   ens : ExNameSet
  v : Val   r : Record   b : BasVal   p : Pack   I : Int

(* --------------------------------------------------------------------- *)
(* Operations on objects (Sections 4.3-4.9, 6.6, 7.2). A `define` names   *)
(* an operation of the book; `where` gives its definition in runespec's   *)
(* total functional sublanguage, `builtin` defers it to the engine.       *)
(* --------------------------------------------------------------------- *)

define type(scon) : Type                          builtin   (* 4.1: int/real/string/char/word *)
define val(scon) : Val                            builtin   (* 6.2 *)
define C(longvid) : (TypeScheme * IdStatus)?      builtin   (* 4.3, lookup through SE *)
define C(longtycon) : TyStr?                      builtin
define E(longvid) : (Val * IdStatus)?             builtin   (* 6.3 *)
define B(longstrid), B(funid)                     builtin
define T of C, U of C, E of C, is of (sigma, is)  builtin   (* projections *)
define tyvars(tyvarseq) : TyVarSet                builtin
define tyvars VE, tyvars tau : TyVarSet           builtin   (* 4.2 *)
define tynames tau, tynames VE, tynames E : TyNameSet  builtin   (* 4.2 *)
define arity t : nat                              builtin
define sigma > tau                                           (* 4.5 instantiation *)
  where forall alpha^(k). tau' > tau  iff  tau = tau'{alpha^(k) := tau^(k)} for some tau^(k)
define tau^(k) theta : Type                                  (* 4.4 application of a type function *)
  where tau^(k) (Lambda alpha^(k). tau') = tau'{alpha^(k) := tau^(k)}
define Clos_{C,valbind} VE : ValEnv                          (* 4.8 closure, with the value restriction *)
  where Clos_{C,valbind} VE = { vid |-> (Clos_{C,valbind} tau, is) ; VE(vid) = (tau, is) }
    and Clos_{C,valbind} tau = forall alpha^(k). tau
          where alpha^(k) = tyvars tau \ tyvars C        if valbind is non-expansive
                alpha^(k) = empty                          otherwise
define nonexpansive valbind : bool                           (* 4.7 *)      builtin
define C + VE, C + U, C (+) E, C (+) TE, C (+) (VE, TE), E1 + E2, B (+) E   builtin   (* 4.3 *)
define VE in Env, TE in Env, (VE, TE) in Env, rho in Type   builtin   (* injections *)
define TE maximises equality : bool               builtin   (* 4.9 *)
define Clos VE : ValEnv  where Clos VE = Clos_{C,nonexp} VE   (* 4.8, used in rule 28 *)
define Rec VE : DValEnv                                       (* 6.6 *)
  where Dom (Rec VE) = Dom VE
    and (Rec VE)(vid) = ((match', E', VE), v)   if VE(vid) = ((match', E', VE'), v)
        (Rec VE)(vid) = VE(vid)                 otherwise
define APPLY(b, v) : Val | Pack                   builtin   (* 6.4 *)
define Sigma >= E' < E                                       (* 5.? instantiation and enrichment *)
  where (T) E1 >= E'  iff  E' = phi(E1) for a realisation phi with Supp phi subset T
    and E' < E  iff  E enriches E'                           builtin   (* 5.11 *)
define Phi >= (E'', (T') E'), E > E''                        builtin   (* 5.? functor instance *)
define Inter B : IntBasis, E |> I : DEnv          builtin   (* 7.2 *)
define s + {a |-> v}, s + {en}, mem of s, ens of s  builtin
define Match, Bind : ExName                       builtin   (* PROTO: 6.5 basic exceptions, used in rules 103/125 *)
define exn : Type                                 builtin   (* PROTO: the type exn of rules 10/11/30 *)

(* --------------------------------------------------------------------- *)
(* 4.10  Inference rules of the static semantics for the Core              *)
(* --------------------------------------------------------------------- *)

semantics static                               (* PROTO: added; B is the metavariable of both Basis and DBasis *)

judgement C |- atexp => tau          "Atomic Expressions"
judgement C |- exprow => rho         "Expression Rows"
judgement C |- exp => tau            "Expressions"
judgement C |- match => tau          "Matches"
judgement C |- mrule => tau          "Match Rules"
judgement C |- dec => E              "Declarations"
judgement C |- valbind => VE         "Value Bindings"
judgement C |- datbind => VE, TE     "Datatype Bindings"
judgement C, tau |- conbind => VE    "Constructor Bindings"
judgement C |- exbind => VE          "Exception Bindings"
judgement C |- atpat => (VE, tau)    "Atomic Patterns"
judgement C |- patrow => (VE, rho)   "Pattern Rows"
judgement C |- pat => (VE, tau)      "Patterns"
judgement C |- ty => tau             "Type Expressions"
judgement C |- tyrow => rho          "Type-expression Rows"   (* PROTO: added *)

rule 1 "special constant"
  --------------------------------
  C |- scon => type(scon)

rule 2 "value identifier"
  C(longvid) = (sigma, is)      sigma > tau
  ----------------------------------------------
  C |- longvid => tau
  comment "The instantiation of type schemes allows different occurrences
           of a single longvid to assume different types. Note that the
           identifier status is not used in this rule."

rule 3 "record" : atexp                          (* PROTO: ": atexp" added; the text alone is also rule 45's *)
  <C |- exprow => rho>
  ------------------------------------------
  C |- { <exprow> } => {} <+ rho> in Type

rule 4 "local declaration"
  C |- dec => E      C (+) E |- exp => tau      tynames tau subset T of C
  ------------------------------------------------------------------------
  C |- let dec in exp end => tau
  comment "The use of (+) ensures that type names generated by the first
           sub-phrase are different from type names generated by the
           second. The side condition prevents type names generated by dec
           from escaping outside the local declaration."

rule 5
  C |- exp => tau
  ------------------------
  C |- ( exp ) => tau

rule 6 "expression row"
  C |- exp => tau      <C |- exprow => rho>
  --------------------------------------------------------
  C |- lab = exp <, exprow> => {lab |-> tau} <+ rho>

rule 7
  C |- atexp => tau
  -----------------------
  C |- atexp => tau

rule 8 "application"
  C |- exp => tau' -> tau      C |- atexp => tau'
  ---------------------------------------------------
  C |- exp atexp => tau
rule 9 "typed expression"                         (* PROTO: added, not in N *)
  C |- exp => tau      C |- ty => tau
  ------------------------------------------
  C |- exp : ty => tau


rule 10 "handle"
  C |- exp => tau      C |- match => exn -> tau
  -------------------------------------------------
  C |- exp handle match => tau

rule 11 "raise"
  C |- exp => exn
  ----------------------------
  C |- raise exp => tau
  comment "Note that tau does not occur in the premise; thus a raise
           expression has 'arbitrary' type."

rule 12 "function"
  C |- match => tau
  ---------------------------
  C |- fn match => tau

rule 13 "match"
  C |- mrule => tau      <C |- match => tau>
  ----------------------------------------------
  C |- mrule < | match> => tau

rule 14 "match rule"
  C |- pat => (VE, tau)      C + VE |- exp => tau'      tynames VE subset T of C
  ----------------------------------------------------------------------------------
  C |- pat => exp => tau -> tau'

rule 15 "value declaration"
  U = tyvars(tyvarseq)
  C + U |- valbind => VE      VE' = Clos_{C,valbind} VE      U inter tyvars VE' = {}
  -----------------------------------------------------------------------------------
  C |- val tyvarseq valbind => VE' in Env
  comment "Here VE will contain types rather than general type schemes.
           The closure of VE allows value identifiers to be used
           polymorphically, via rule 2. The side-condition on U ensures that
           the type variables in tyvarseq are bound by the closure operation,
           if they occur free in the range of VE."

rule 16 "type declaration"                        (* PROTO: added, not in N *)
  C |- typbind => TE
  ------------------------------------
  C |- type typbind => TE in Env

rule 17 "datatype declaration"
  C (+) TE |- datbind => VE, TE      forall (t, VE') in Ran TE, t notin (T of C)
  TE maximises equality
  --------------------------------------------------------------------------------
  C |- datatype datbind => (VE, TE) in Env
  comment "The side conditions express that the elaboration of each
           datatype binding generates new type names and that as many of
           these new names as possible admit equality. Adding TE to the
           context on the left of the turnstile captures the recursive
           nature of the binding."

rule 20 "exception declaration"
  C |- exbind => VE
  ------------------------------------------
  C |- exception exbind => VE in Env
  comment "No closure operation is used here, as this would make the
           type system unsound."
rule 21 "local declaration"                       (* PROTO: added, not in N *)
  C |- dec1 => E1      C (+) E1 |- dec2 => E2
  --------------------------------------------------
  C |- local dec1 in dec2 end => E2


rule 23 "empty declaration"
  ---------------------------
  C |-  => {} in Env

rule 24 "sequential declaration"
  C |- dec1 => E1      C (+) E1 |- dec2 => E2
  --------------------------------------------------
  C |- dec1 <;> dec2 => E1 + E2

rule 25 "value binding"
  C |- pat => (VE, tau)      C |- exp => tau      <C |- valbind => VE'>
  -----------------------------------------------------------------------
  C |- pat = exp <and valbind> => VE <+ VE'>

rule 26 "recursive value binding"
  C + VE |- valbind => VE      tynames VE subset T of C
  ---------------------------------------------------------
  C |- rec valbind => VE
  comment "Modifying C by VE on the left captures the recursive nature of
           the binding. From rule 25 we see that any type scheme occurring
           in VE will have to be a type. Also note that C + VE may
           overwrite identifier status."

rule 27 "type binding"                            (* PROTO: added, not in N *)
  tyvarseq = alpha^(k)      C |- ty => tau      <C |- typbind => TE>
  ---------------------------------------------------------------------
  C |- tyvarseq tycon = ty <and typbind> => {tycon |-> (Lambda alpha^(k). tau, {})} <+ TE>

rule 28 "datatype binding"
  tyvarseq = alpha^(k)      C, alpha^(k) t |- conbind => VE      arity t = k
  <C |- datbind' => VE', TE'      forall (t', VE'') in Ran TE', t <> t'>
  -----------------------------------------------------------------------------
  C |- tyvarseq tycon = conbind <and datbind'> =>
        (Clos VE <+ VE'>, {tycon |-> (t, Clos VE)} <+ TE'>)

rule 29 "constructor binding"
  <C |- ty => tau'>      <<C, tau |- conbind => VE>>
  --------------------------------------------------------------------------
  C, tau |- vid <of ty> << | conbind>> =>
        {vid |-> (tau, #c)} <+ {vid |-> (tau' -> tau, #c)}> <<+ VE>>

rule 30 "exception binding"
  <C |- ty => tau>      <<C |- exbind => VE>>
  --------------------------------------------------------------------------
  C |- vid <of ty> <<and exbind>> =>
        {vid |-> (exn, #e)} <+ {vid |-> (tau -> exn, #e)}> <<+ VE>>

rule 32 "wildcard pattern"
  ---------------------------
  C |- _ => ({}, tau)

rule 33
  -------------------------------------
  C |- scon => ({}, type(scon))

rule 34 "variable pattern"
  vid notin Dom(C) or is of C(vid) = #v
  ---------------------------------------------
  C |- vid => ({vid |-> (tau, #v)}, tau)

rule 35 "constructor pattern"
  C(longvid) = (sigma, is)      is <> #v      sigma > tau^(k) t
  ----------------------------------------------------------------
  C |- longvid => ({}, tau^(k) t)
  comment "The context C determines which of rules 34 and 35 applies."
rule 36 "record pattern"                          (* PROTO: added, not in N *)
  <C |- patrow => (VE, rho)>
  --------------------------------------------------------------
  C |- { <patrow> } => ({} <+ VE>, {} <+ rho> in Type)

rule 38 "wildcard pattern row"                    (* PROTO: added, not in N *)
  -------------------------------
  C |- ... => ({}, rho)

rule 39 "pattern row"                             (* PROTO: added, not in N *)
  C |- pat => (VE, tau)      <C |- patrow => (VE', rho)      Dom VE inter Dom VE' = {}>
  --------------------------------------------------------------------------------------
  C |- lab = pat <, patrow> => (VE <+ VE'>, {lab |-> tau} <+ rho>)


rule 37
  C |- pat => (VE, tau)
  -------------------------------
  C |- ( pat ) => (VE, tau)

rule 40
  C |- atpat => (VE, tau)
  ------------------------------
  C |- atpat => (VE, tau)

rule 41 "constructed pattern"
  C(longvid) = (sigma, is)      is <> #v      sigma > tau' -> tau      C |- atpat => (VE, tau')
  ---------------------------------------------------------------------------------------------
  C |- longvid atpat => (VE, tau)

rule 42 "typed pattern"
  C |- pat => (VE, tau)      C |- ty => tau
  ---------------------------------------------
  C |- pat : ty => (VE, tau)

rule 43 "layered pattern"
  vid notin Dom(C) or is of C(vid) = #v
  <C |- ty => tau>      C |- pat => (VE, tau)      vid notin Dom VE
  --------------------------------------------------------------------
  C |- vid <: ty> as pat => ({vid |-> (tau, #v)} + VE, tau)

rule 44 "type variable"
  tyvar = alpha
  --------------------
  C |- tyvar => alpha
rule 45 "record type" : ty                        (* PROTO: added, not in N *)
  <C |- tyrow => rho>
  --------------------------------------------
  C |- { <tyrow> } => {} <+ rho> in Type


rule 46 "type construction"
  tyseq = ty1 ... tyk      C |- tyi => taui  (1 <= i <= k)      C(longtycon) = (theta, VE)
  --------------------------------------------------------------------------------------------
  C |- tyseq longtycon => tau^(k) theta

rule 47 "function type"
  C |- ty => tau      C |- ty' => tau'
  ------------------------------------------
  C |- ty -> ty' => tau -> tau'
rule 48                                           (* PROTO: added, not in N *)
  C |- ty => tau
  -----------------------
  C |- ( ty ) => tau

rule 49 "type-expression row"                     (* PROTO: added, not in N *)
  C |- ty => tau      <C |- tyrow => rho>
  --------------------------------------------------------
  C |- lab : ty <, tyrow> => {lab |-> tau} <+ rho>


(* --------------------------------------------------------------------- *)
(* 6.7  Inference rules of the dynamic semantics for the Core              *)
(*      The judgements are declared under the two conventions: the rules  *)
(*      are written without s and p, as in the book (Section 6.7).        *)
(* --------------------------------------------------------------------- *)

semantics dynamic                              (* PROTO: added *)

convention state s : State                       (* 6.7, the state convention *)
convention packets p : Pack  except rule 104     (* 6.7, the exception convention *)

judgement E |- atexp => v/p        under state, packets   "Atomic Expressions"
judgement E |- exprow => r/p       under state, packets
judgement E |- exp => v/p          under state, packets   "Expressions"
judgement E, v |- match => v'/p/FAIL   under state, packets
judgement E, v |- mrule => v'/p/FAIL   under state, packets
judgement E |- dec => E'/p         under state, packets   "Declarations"
judgement E |- valbind => VE/p     under state, packets
judgement |- datbind => VE, TE
judgement |- conbind => VE
judgement E |- exbind => VE        under state, packets   "Exception Bindings"
judgement E, v |- atpat => VE/FAIL     under state
judgement E, r |- patrow => VE/FAIL    under state
judgement E, v |- pat => VE/FAIL       under state

rule 90
  ------------------------------
  E |- scon => val(scon)

rule 91
  E(longvid) = (v, is)
  ---------------------------
  E |- longvid => v
rule 92 "record"                                  (* PROTO: added, not in N *)
  <E |- exprow => r>
  ------------------------------------------
  E |- { <exprow> } => {} <+ r> in Val


rule 93 "local declaration"
  E |- dec => E'      E + E' |- exp => v
  ----------------------------------------------
  E |- let dec in exp end => v

rule 94
  E |- exp => v
  ---------------------
  E |- ( exp ) => v
rule 95 "expression row"                          (* PROTO: added, not in N *)
  E |- exp => v      <E |- exprow => r>
  --------------------------------------------------------
  E |- lab = exp <, exprow> => {lab |-> v} <+ r>


rule 96
  E |- atexp => v
  ---------------------
  E |- atexp => v

rule 97 "constructor application"
  E |- exp => vid      vid <> ref      E |- atexp => v
  --------------------------------------------------------
  E |- exp atexp => (vid, v)

rule 98 "exception constructor application"
  E |- exp => en      E |- atexp => v
  ------------------------------------------
  E |- exp atexp => (en, v)

rule 99 "ref"
  s, E |- exp => ref, s'      s', E |- atexp => v, s''      a notin Dom(mem of s'')
  ------------------------------------------------------------------------------------
  s, E |- exp atexp => a, s'' + {a |-> v}
  comment "The side condition ensures that a new address is chosen. There
           are no rules concerning disposal of inaccessible addresses."

rule 100 "assignment"
  s, E |- exp => :=, s'      s', E |- atexp => {1 |-> a, 2 |-> v}, s''
  ------------------------------------------------------------------------
  s, E |- exp atexp => {} in Val, s'' + {a |-> v}

rule 101 "basic value application"
  E |- exp => b      E |- atexp => v      APPLY(b, v) = v'/p
  ---------------------------------------------------------------
  E |- exp atexp => v'/p

rule 102 "closure application"
  E |- exp => (match, E', VE)      E |- atexp => v      E' + Rec VE, v |- match => v'
  ---------------------------------------------------------------------------------------
  E |- exp atexp => v'

rule 103
  E |- exp => (match, E', VE)      E |- atexp => v      E' + Rec VE, v |- match => FAIL
  ------------------------------------------------------------------------------------------
  E |- exp atexp => [Match]

rule 104 "handle, no exception"
  E |- exp => v
  ---------------------------------
  E |- exp handle match => v
  comment "This is the only rule to which the exception convention does
           not apply."

rule 105
  E |- exp => [e]      E, e |- match => v
  ------------------------------------------
  E |- exp handle match => v

rule 106
  E |- exp => [e]      E, e |- match => FAIL
  ---------------------------------------------
  E |- exp handle match => [e]

rule 107 "raise"
  E |- exp => e
  --------------------------
  E |- raise exp => [e]

rule 108 "function"
  -----------------------------------
  E |- fn match => (match, E, {})

rule 109
  E, v |- mrule => v'
  ------------------------------------
  E, v |- mrule < | match> => v'

rule 110
  E, v |- mrule => FAIL
  ----------------------------
  E, v |- mrule => FAIL

rule 111
  E, v |- mrule => FAIL      E, v |- match => v'/FAIL
  --------------------------------------------------------
  E, v |- mrule | match => v'/FAIL

rule 112 "match rule"
  E, v |- pat => VE      E + VE |- exp => v'
  ------------------------------------------------
  E, v |- pat => exp => v'

rule 113
  E, v |- pat => FAIL
  --------------------------------
  E, v |- pat => exp => FAIL

rule 114
  E |- valbind => VE
  ----------------------------------------------
  E |- val tyvarseq valbind => VE in Env

rule 115                                          (* PROTO: added, not in N *)
  |- typbind => TE
  ----------------------------------------------
  E |- type typbind => TE in Env

rule 116
  |- datbind => VE, TE
  ----------------------------------------------
  E |- datatype datbind => (VE, TE) in Env

rule 119
  E |- exbind => VE
  ------------------------------------------
  E |- exception exbind => VE in Env
rule 120 "local declaration"                      (* PROTO: added, not in N *)
  E |- dec1 => E1      E + E1 |- dec2 => E2
  ------------------------------------------------
  E |- local dec1 in dec2 end => E2


rule 122
  --------------------------
  E |-  => {} in Env

rule 123
  E |- dec1 => E1      E + E1 |- dec2 => E2
  ------------------------------------------------
  E |- dec1 <;> dec2 => E1 + E2

rule 124 "value binding"
  E |- exp => v      E, v |- pat => VE      <E |- valbind => VE'>
  -------------------------------------------------------------------
  E |- pat = exp <and valbind> => VE <+ VE'>

rule 125
  E |- exp => v      E, v |- pat => FAIL
  ---------------------------------------------
  E |- pat = exp <and valbind> => [Bind]

rule 126 "recursive value binding"
  E |- valbind => VE
  -------------------------------
  E |- rec valbind => Rec VE

rule 127                                          (* PROTO: added, not in N *)
  <|- typbind => TE>
  -----------------------------------------------------
  |- tyvarseq tycon = ty <and typbind> => {tycon |-> {}} <+ TE>

rule 128
  |- conbind => VE      <|- datbind' => VE', TE'>
  ------------------------------------------------------------------------------------
  |- tyvarseq tycon = conbind <and datbind'> => VE <+ VE'>, {tycon |-> VE} <+ TE'>

rule 129
  <|- conbind => VE>
  -----------------------------------------------------
  |- vid < | conbind> => {vid |-> (vid, #c)} <+ VE>

rule 130 "exception binding"
  en notin ens of s      s' = s + {en}      <s', E |- exbind => VE, s''>
  --------------------------------------------------------------------------
  s, E |- vid <and exbind> => {vid |-> (en, #e)} <+ VE>, s' <'>
  comment "The two side conditions ensure that a new exception name is
           generated and recorded as 'used' in subsequent states."

rule 132
  ----------------------
  E, v |- _ => {}

rule 133
  v = val(scon)
  ------------------------
  E, v |- scon => {}

rule 134
  v <> val(scon)
  ---------------------------
  E, v |- scon => FAIL

rule 135 "variable pattern"
  vid notin Dom(E) or is of E(vid) = #v
  --------------------------------------------
  E, v |- vid => {vid |-> (v, #v)}

rule 136
  E(longvid) = (v, is)      is <> #v
  ------------------------------------
  E, v |- longvid => {}

rule 137
  E(longvid) = (v', is)      is <> #v      v <> v'
  -------------------------------------------------
  E, v |- longvid => FAIL
rule 138 "record pattern"                         (* PROTO: added, not in N *)
  v = {} <+ r> in Val      <E, r |- patrow => VE/FAIL>
  ----------------------------------------------------------
  E, v |- { <patrow> } => {} <+ VE/FAIL>

rule 140 "wildcard pattern row"                   (* PROTO: added, not in N *)
  ------------------------------
  E, r |- ... => {}

rule 141                                          (* PROTO: added, not in N *)
  E, r(lab) |- pat => FAIL
  ---------------------------------------------
  E, r |- lab = pat <, patrow> => FAIL

rule 142 "pattern row"                            (* PROTO: added, not in N *)
  E, r(lab) |- pat => VE      <E, r |- patrow => VE'/FAIL>
  ---------------------------------------------------------------
  E, r |- lab = pat <, patrow> => VE <+ VE'/FAIL>


rule 139
  E, v |- pat => VE/FAIL
  ------------------------------
  E, v |- ( pat ) => VE/FAIL

rule 143
  E, v |- atpat => VE/FAIL
  ------------------------------
  E, v |- atpat => VE/FAIL

rule 144 "constructed pattern"
  E(longvid) = (vid, #c)      vid <> ref      v = (vid, v')      E, v' |- atpat => VE/FAIL
  --------------------------------------------------------------------------------------------
  E, v |- longvid atpat => VE/FAIL

rule 145
  E(longvid) = (vid, #c)      vid <> ref      v notin {vid} x Val
  -----------------------------------------------------------------
  E, v |- longvid atpat => FAIL

rule 146
  E(longvid) = (en, #e)      v = (en, v')      E, v' |- atpat => VE/FAIL
  --------------------------------------------------------------------------
  E, v |- longvid atpat => VE/FAIL

rule 147
  E(longvid) = (en, #e)      v notin {en} x Val
  -----------------------------------------------
  E, v |- longvid atpat => FAIL

rule 148 "ref pattern"
  s(a) = v      s, E, v |- atpat => VE/FAIL, s
  --------------------------------------------------
  s, E, a |- ref atpat => VE/FAIL, s

rule 149 "layered pattern"
  E, v |- pat => VE/FAIL
  ------------------------------------------------------
  E, v |- vid as pat => {vid |-> (v, #v)} + VE/FAIL

(* --------------------------------------------------------------------- *)
(* 5.14 / 7.3  The Modules slice                                           *)
(* --------------------------------------------------------------------- *)

semantics static                               (* PROTO: added *)
judgement B |- strexp => E         "Structure Expressions"
judgement B |- strdec => E         "Structure-level Declarations"   (* PROTO: added; rule 50 uses it, N declares nothing *)
judgement B |- strbind => SE       "Structure Bindings"             (* PROTO: added *)
judgement B |- sigexp => E         "Signature Expressions"          (* PROTO: added; rules 62-64's form *)
judgement B |- sigexp => Sigma     "Signature Expressions"          (* PROTO: added; rules 52/86 use it (rule 65's form) *)
judgement B |- spec => E           "Specifications"                 (* PROTO: added *)
judgement C |- valdesc => VE       "Value Descriptions"             (* PROTO: added *)
judgement C |- typdesc => TE       "Type Descriptions"              (* PROTO: added *)
judgement C |- typbind => TE       "Type Bindings"                  (* PROTO: added, rule 27 *)
judgement B |- funbind => F        "Functor Bindings"
semantics dynamic                              (* PROTO: added *)
judgement B |- strexp => E/p       under state, packets   (* dynamic *)
judgement B |- strdec => E/p       under state, packets   (* PROTO: added *)
judgement B |- strbind => SE/p     under state, packets   (* PROTO: added *)
judgement B |- funbind => F                               (* PROTO: added; rule 182 without the interface I *)
judgement |- typbind => TE                                (* PROTO: added, rule 127 *)
semantics static                               (* PROTO: added *)

rule 50 "generative structure expression"
  B |- strdec => E
  -------------------------------------
  B |- struct strdec end => E

rule 52 "transparent constraint"
  B |- strexp => E      B |- sigexp => Sigma      Sigma >= E' < E
  -------------------------------------------------------------------
  B |- strexp : sigexp => E'

rule 54 "functor application"
  B |- strexp => E      B(funid) >= (E'', (T') E'), E > E''
  (tynames E union T of B) inter T' = {}
  ---------------------------------------------------------------
  B |- funid ( strexp ) => E'
  comment "The side condition can always be satisfied by renaming bound
           names in the functor signature; it ensures that the type names
           generated by the functor body are new."

rule 56                                           (* PROTO: added, not in N *)
  C of B |- dec => E
  ---------------------------
  B |- dec => E

rule 57                                           (* PROTO: added, not in N *)
  B |- strbind => SE
  --------------------------------------------
  B |- structure strbind => SE in Env

rule 59 : strdec                                  (* PROTO: added, not in N; ": strdec" since rule 76 reads the same *)
  ---------------------------
  B |-  => {} in Env

rule 60                                           (* PROTO: added, not in N *)
  B |- strdec1 => E1      B (+) E1 |- strdec2 => E2
  --------------------------------------------------------
  B |- strdec1 <;> strdec2 => E1 + E2

rule 61 "structure binding"                       (* PROTO: added, not in N *)
  B |- strexp => E      <B + tynames E |- strbind => SE>
  -------------------------------------------------------------
  B |- strid = strexp <and strbind> => {strid |-> E} <+ SE>

rule 62                                           (* PROTO: added, not in N *)
  B |- spec => E
  --------------------------------
  B |- sig spec end => E

rule 65                                           (* PROTO: added, not in N *)
  B |- sigexp => E      T = tynames E \ (T of B)
  -------------------------------------------------
  B |- sigexp => (T) E

rule 68 "value specification"                     (* PROTO: added, not in N *)
  C of B |- valdesc => VE
  ------------------------------------------
  B |- val valdesc => Clos VE in Env

rule 69 "type specification"                      (* PROTO: added, not in N; "t does not admit equality" left to the fresh names *)
  C of B |- typdesc => TE
  ------------------------------------------
  B |- type typdesc => TE in Env

rule 76 : spec                                    (* PROTO: added, not in N *)
  ---------------------------
  B |-  => {} in Env

rule 77                                           (* PROTO: added, not in N *)
  B |- spec1 => E1      B (+) E1 |- spec2 => E2      Dom(E1) inter Dom(E2) = {}
  ---------------------------------------------------------------------------------
  B |- spec1 <;> spec2 => E1 + E2

rule 79 "value description"                       (* PROTO: added, not in N *)
  C |- ty => tau      <C |- valdesc => VE>
  ----------------------------------------------------------------
  C |- vid : ty <and valdesc> => {vid |-> (tau, #v)} <+ VE>

rule 80 "type description"                        (* PROTO: added, not in N *)
  tyvarseq = alpha^(k)      t notin T of C      arity t = k      <C |- typdesc => TE      t notin tynames TE>
  --------------------------------------------------------------------------------------------------------------
  C |- tyvarseq tycon <and typdesc> => {tycon |-> (t, {})} <+ TE>

rule 86 "functor binding"
  B |- sigexp => (T) E      B (+) {strid |-> E} |- strexp => E'
  T inter (T of B) = {}      T' = tynames E' \ ((T of B) union T)
  <B |- funbind => F>
  --------------------------------------------------------------------
  B |- funid ( strid : sigexp ) = strexp <and funbind> =>
        {funid |-> (T)(E, (T') E')} <+ F>

semantics dynamic                              (* PROTO: added *)

rule 150
  B |- strdec => E
  -------------------------------------
  B |- struct strdec end => E

rule 156                                          (* PROTO: added, not in N *)
  E of B |- dec => E'
  ---------------------------
  B |- dec => E'

rule 157                                          (* PROTO: added, not in N *)
  B |- strbind => SE
  --------------------------------------------
  B |- structure strbind => SE in Env

rule 159 : strdec                                 (* PROTO: added, not in N *)
  ---------------------------
  B |-  => {} in Env

rule 160                                          (* PROTO: added, not in N *)
  B |- strdec1 => E1      B + E1 |- strdec2 => E2
  --------------------------------------------------------
  B |- strdec1 <;> strdec2 => E1 + E2

rule 161 "structure binding"                      (* PROTO: added, not in N *)
  B |- strexp => E      <B |- strbind => SE>
  -------------------------------------------------------------
  B |- strid = strexp <and strbind> => {strid |-> E} <+ SE>

rule 182 "functor binding"                        (* PROTO: added, not in N; the book's `Inter B |- sigexp => I` is dropped:
                                                     the prototype takes I = sigexp and E |> I = E (no cut-down) *)
  <B |- funbind => F>
  --------------------------------------------------------------------
  B |- funid ( strid : sigexp ) = strexp <and funbind> =>
        {funid |-> (strid : sigexp, strexp, B)} <+ F>

rule 154 "functor application"
  B(funid) = (strid : I, strexp', B')
  B |- strexp => E      B' + {strid |-> E |> I} |- strexp' => E'
  ------------------------------------------------------------------
  B |- funid ( strexp ) => E'

(* --------------------------------------------------------------------- *)
(* Appendix A  Derived forms (the slice N needs)                           *)
(* --------------------------------------------------------------------- *)

derived atexp  ( exp1 , ... , expn )             ==> { 1 = exp1 , ... , n = expn }      "n >= 2"
derived exp    case exp of match                 ==> ( fn match ) ( exp )
derived exp    if exp1 then exp2 else exp3       ==> case exp1 of true => exp2 | false => exp3
derived exp    ( exp1 ; ... ; expn ; exp )       ==> case exp1 of _ => ... case expn of _ => exp
derived dec    fun tyvarseq fvalbind             ==> val tyvarseq rec fvalbind'    (* Fig. 17: one clause per function in N *)
derived atpat  ( pat1 , ... , patn )             ==> { 1 = pat1 , ... , n = patn }

(* --------------------------------------------------------------------- *)
(* Appendix C  The initial static basis (slice): fixity and overloading     *)
(* --------------------------------------------------------------------- *)

fixity
  infix  7 * / div mod
  infix  6 + - ^
  infixr 5 :: @
  infix  4 = <> < > <= >=
  infix  3 := o

(* --------------------------------------------------------------------- *)
(* execution  What the engine needs that the book does not say: modes,    *)
(* the kinds of the non-judgement premises, and the order of evaluation   *)
(* of premises (the book's left-to-right, except where stated).           *)
(* Nothing here changes what the LaTeX backend typesets.                   *)
(* --------------------------------------------------------------------- *)

execution
  mode C |- atexp => tau        : in in out
  mode C |- exp => tau          : in in out
  mode C |- match => tau        : in in out
  mode C |- mrule => tau        : in in out
  mode C |- dec => E            : in in out
  mode C |- valbind => VE       : in in out
  mode C |- datbind => VE, TE   : in in out out
  mode C, tau |- conbind => VE  : in in in out
  mode C |- exbind => VE        : in in out
  mode C |- atpat => (VE, tau)  : in in out out
  mode C |- patrow => (VE, rho) : in in out out
  mode C |- pat => (VE, tau)    : in in out out
  mode C |- ty => tau           : in in out
  mode C |- tyrow => rho        : in in out   (* PROTO: added *)
  mode E |- exp => v/p          : in in out      (* and every dynamic judgement: inputs left of |- *)
  mode B |- strexp => E         : in in out
  mode B |- funbind => F        : in in out
  mode B |- strdec => E         : in in out   (* PROTO: added, and the other added judgements likewise *)

  (* non-judgement premises: how each kind is satisfied *)
  premise  sigma > tau            generator   (* instantiate the bound variables with fresh unification variables *)
  premise  sigma > tau^(k) t      generator
  premise  sigma > tau' -> tau    generator
  premise  C (+) TE |- datbind => VE, TE   recursive TE by tynames   (* PROTO: TE is both input and output: the input is the
                                                 skeleton {tycon |-> (t, {})} with fresh t of arity |tyvarseq|; the output must agree on the t *)
  premise  C + VE |- valbind => VE          recursive VE               (* PROTO: rule 26; the input VE is {vid |-> (tau, #v)} with fresh tau *)
  premise  forall (t, VE') in Ran TE, t notin (T of C)   check, after  (* PROTO: was `t notin (T of C) fresh t`; the t are fresh by the skeleton *)
  premise  t notin T of C          fresh t     (* a new TyName of arity k: rule 80 (PROTO: moved here; rule 28's t is fixed by rule 17's fixpoint) *)
  premise  a notin Dom(mem of s'') fresh a    (* a new address, rule 99 *)
  premise  en notin ens of s      fresh en    (* a new ExName, rule 130 *)
  premise  VE' = Clos_{C,valbind} VE   function, after    (* evaluated after the judgement premises *)
  premise  U inter tyvars VE' = {}     check, after        (* a test on solved objects *)
  premise  tynames tau subset T of C   check, after
  premise  tynames VE subset T of C    check, after
  premise  TE maximises equality       function, after
  premise  tyvarseq = alpha^(k)        function
  premise  arity t = k                 check       (* PROTO: delayed until t is known (rule 28's t is fixed by rule 17's fixpoint) *)
  premise  C(longvid) = (sigma, is)    lookup      (* fails if undefined *)
  premise  vid notin Dom(C) or is of C(vid) = #v   check
  premise  is <> #v                     check
  premise  Sigma >= E' < E             function     (* signature matching: realisation then enrichment, Section 5.12 *)
  premise  B(funid) >= (E'', (T') E'), E > E''   function
  premise  APPLY(b, v) = v'/p          function

  (* unification variables stand for types not yet determined (rule 2's tau);
     equations between objects are solved by first-order unification;
     a record type with an unknown remainder is a row variable (4.11 item 1). *)
  equality Type by unification
  equality RowType by row-unification

(* --------------------------------------------------------------------- *)
(* reading  The implementation-defined choices, each named, each attached *)
(* to the rule or section it decides. The LaTeX backend prints them as    *)
(* notes beside the rule. An overlay (spec SML97.Rune) may replace them.  *)
(* --------------------------------------------------------------------- *)

reading 2.instantiate "instantiation is deferred"
  sigma > tau holds for the tau that the remaining premises of the enclosing
  derivation determine; the engine instantiates the bound variables of sigma
  with fresh unification variables and lets later premises solve them.

reading 15.close "when the closure is taken"
  Clos_{C,valbind} VE is computed once every premise of rule 15 holds, over
  the solved form of VE. Type variables of VE still undetermined at that
  point are generalised if valbind is non-expansive (Section 4.7) and left
  free otherwise.

reading 17.fresh "type names are a counter"
  t notin T of C is satisfied by the least TyName not yet used in the
  derivation; two elaborations of the same datatype declaration give two
  names (generativity). The equality attribute is settled by the fixpoint of
  "TE maximises equality" (Section 4.9).

reading 99.fresh, 130.fresh "addresses and exception names are counters"
  as 17.fresh, over the state.

reading E.default "overloading is defaulted at the end of the topdec"
  (Appendix E, left open by the book; this is Rune's reading, docs/language.md)
  An overloaded identifier or special constant whose class is not determined
  by the end of the enclosing top-level declaration takes the default of its
  class (int, real, string, char, word).

reading 4.11.records "flexible records are closed at the end of the program"
  (Section 4.11 item 1, left open; Rune's reading).
