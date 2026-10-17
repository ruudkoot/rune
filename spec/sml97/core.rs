(* ===================================================================== *)
(* runespec: The Definition of Standard ML (Revised), 1997 -- the Core.   *)
(*                                                                       *)
(* spec SML97.Core: Chapter 2 (syntax), Chapter 4 (static semantics),    *)
(* Chapter 6 (dynamic semantics) and the parts of Appendices A-E that    *)
(* bear on the Core, in the H1 surface language with the seven changes   *)
(* of D4 (docs/plans/specification.md) applied.                          *)
(*                                                                       *)
(* Conventions of this file:                                             *)
(*   - Rule text is the book's: premises above a line of dashes,         *)
(*     conclusion below.  The number is the book's number; the name is   *)
(*     the book's label (the grammar's right column or the equation's    *)
(*     own comment).  Side conditions are premises that are not          *)
(*     judgements.  Premises on one line are separated by two or more    *)
(*     spaces; a premise never breaks across lines.                      *)
(*   - <...> and <<...>> are the book's first and second options.        *)
(*   - #c #e #v are the identifier status constants (the book sets them  *)
(*     in sans-serif; in ASCII v would collide with the metavariable v). *)
(*   - Every metavariable is declared in `metavars`; primes and digits   *)
(*     decorate it (tau', VE1); Xn stands for the n-th X of a sequence.  *)
(*   - `rule N "name" : class` names the judgement where the phrase      *)
(*     alone does not (rules 3 and 45 read the same).                    *)
(*   - `semantics static` and `semantics dynamic` separate the two       *)
(*     semantics, since the book reuses E, VE, TE, SE across them.       *)
(*   - A rule's `comment` is OUR OWN short note: the book's comment      *)
(*     paragraphs are CC BY-NC-SA and stay outside the repository; the   *)
(*     document backend attaches them from the sources behind a switch.  *)
(*   - What the book leaves open lives in `execution` and `reading`,     *)
(*     never in a rule.  Sections 2.9 and 4.11 are `restriction`s.       *)
(*   - ASCII spellings: |- turnstile, => the arrow of a sentence, -> the *)
(*     function type, (+) for the book's circled plus, > for             *)
(*     instantiation (sigma generalises tau), notin, subset, inter,      *)
(*     union, \ for set difference, |-> for the maplet, Lambda, forall.  *)
(*     The loader also accepts the Unicode glyphs.                       *)
(* ===================================================================== *)

spec SML97.Core

(* --------------------------------------------------------------------- *)
(* 2  Syntax of the Core                                                   *)
(* --------------------------------------------------------------------- *)

syntax                                            (* Sections 2.1-2.5, Figure 1 *)
  reserved abstype and andalso as case datatype do else end exception fn fun handle if in infix infixr
           let local nonfix of op open orelse raise rec then type val with withtype while
  reserved ( ) [ ] { } , : ; ... _ | = => -> #     (* 2.1: = is also the identifier of equality; it may not be re-bound *)
  class scon    : SCon                            (* 2.2: special constants *)
  scon ::= integer | word | real | string | char  (* decimal and hexadecimal integers and words; reals; strings; characters *)
  class vid     : VId                             (* Figure 1: value identifiers; long *)
  class tyvar   : TyVar                           (* type variables: alphanumeric, starting with a prime *)
  class etyvar  : EtyVar      subset TyVar        (* the equality type variables: two or more primes *)
  class tycon   : TyCon                           (* type constructors; long; * is excluded *)
  class lab     : Lab                             (* record labels; also the numeric labels 1 2 3 ... (no leading 0) *)
  class strid   : StrId                           (* structure identifiers; long; alphanumeric *)
  class longvid   : LongVId   = strid.* vid       (* 2.4: longx ::= x | strid1.....stridn.x  (n >= 1) *)
  class longtycon : LongTyCon = strid.* tycon
  class longstrid : LongStrId = strid.* strid
  (* 2.4: an identifier is alphanumeric (letters, digits, primes, underbars, starting with a letter or prime)
     or symbolic (a non-empty sequence of ! % & $ # + - / : < = > ? @ \ ~ ` ^ | * ); reserved words are excluded.
     The class of an occurrence is decided by position: before a dot or in open, a strid; at the start of a
     record component, a lab; elsewhere in types, a tycon; elsewhere, a vid.  2.5: the longest next item is taken.
     2.6: infix status (infix, infixr, nonfix) pertains to a vid within the directive's scope; op cancels it;
     the directives and op are omitted from the semantic rules.  2.7: derived forms are in `derived`. *)

grammar                                           (* 2.8, Figures 2-4: the phrase classes and the bare grammar *)
  (* Figure 3: patterns and type expressions *)
  atpat   ::= _                                   "wildcard"
            | scon                                "special constant"
            | <op> longvid                        "value identifier"
            | { <patrow> }                        "record"
            | ( pat )
  patrow  ::= ...                                 "wildcard"
            | lab = pat <, patrow>                "pattern row"
  pat     ::= atpat                               "atomic"
            | <op> longvid atpat                  "constructed pattern"
            | pat1 vid pat2                       "infixed value construction"
            | pat : ty                            "typed"
            | <op> vid <: ty> as pat              "layered"
  ty      ::= tyvar                               "type variable"
            | { <tyrow> }                         "record type expression"
            | tyseq longtycon                     "type construction"
            | ty -> ty'                           "function type expression (R)"
            | ( ty )
  tyrow   ::= lab : ty <, tyrow>                  "type-expression row"
  (* the Xseq convention of 2.8: a singleton sequence, the empty sequence, or (x1, ..., xn) with n >= 1 *)
  tyseq   ::= ty | | ( ty1 , ... , tyn )          "singleton sequence; empty sequence; sequence, n >= 1"
  tyvarseq ::= tyvar | | ( tyvar1 , ... , tyvarn )
  (* Figure 4: expressions, matches, declarations and bindings *)
  atexp   ::= scon                                "special constant"
            | <op> longvid                        "value identifier"
            | { <exprow> }                        "record"
            | let dec in exp end                  "local declaration"
            | ( exp )
  exprow  ::= lab = exp <, exprow>                "expression row"
  exp     ::= atexp                               "atomic"
            | exp atexp                           "application (L)"
            | exp1 vid exp2                       "infixed application"
            | exp : ty                            "typed (L)"
            | exp handle match                    "handle exception"
            | raise exp                           "raise exception"
            | fn match                            "function"
  match   ::= mrule < | match>
  mrule   ::= pat => exp
  dec     ::= val tyvarseq valbind                "value declaration"
            | type typbind                        "type declaration"
            | datatype datbind                    "datatype declaration"
            | datatype tycon = datatype longtycon "datatype replication"
            | abstype datbind with dec end        "abstype declaration"
            | exception exbind                    "exception declaration"
            | local dec1 in dec2 end              "local declaration"
            | open longstrid1 ... longstridn      "open declaration (n >= 1)"
            |                                     "empty declaration"
            | dec1 <;> dec2                       "sequential declaration"
            | infix <d> vid1 ... vidn             "infix (L) directive"
            | infixr <d> vid1 ... vidn            "infix (R) directive"
            | nonfix vid1 ... vidn                "nonfix directive"
  valbind ::= pat = exp <and valbind>
            | rec valbind
  typbind ::= tyvarseq tycon = ty <and typbind>
  datbind ::= tyvarseq tycon = conbind <and datbind>
  conbind ::= <op> vid <of ty> < | conbind>
  exbind  ::= <op> vid <of ty> <and exbind>
            | <op> vid = <op> longvid <and exbind>

(* --------------------------------------------------------------------- *)
(* 4.1-4.2  Semantic objects of the static semantics                       *)
(* --------------------------------------------------------------------- *)

semantics static

objects                                           (* Figure 9 (simple) and Figure 10 (compound) *)
  TyVar alpha                                     (* or tyvar; each alpha has a boolean equality attribute *)
  TyName t          with arity : nat, equality : bool
  IdStatus is   ::= #c | #e | #v                  (* identifier status descriptors *)
  Type tau      ::= alpha                         "type variable"
                  | rho                           "record type"
                  | tau -> tau'                   "function type"
                  | tau^(k) t                     "constructed type, t of arity k"
  Typevec   tau^(k)   = Type^k                    (* tau1 ... tauk *)
  TyVarvec  alpha^(k) = TyVar^k
  RowType rho     = Lab -fin-> Type
  FunType         = Type * Type
  ConsType        = Type^k * TyName^(k)           (* the union over k >= 0 *)
  TypeFcn theta   ::= Lambda alpha^(k). tau       (* arity k; the bound variables distinct; equal up to alpha-conversion *)
  TypeScheme sigma ::= forall alpha^(k). tau      (* equal up to renaming and reordering of the prefix; equality preserved *)
  TyStr           = TypeFcn * ValEnv              (* (theta, VE) *)
  StrEnv SE       = StrId -fin-> Env
  TyEnv TE        = TyCon -fin-> TyStr
  ValEnv VE       = VId -fin-> TypeScheme * IdStatus
  Env E           = SE, TE, VE
  TyNameSet T     = Fin TyName
  TyVarSet U      = Fin TyVar
  Context C       = T, U, E

(* --------------------------------------------------------------------- *)
(* 6.2-6.3  Semantic objects of the dynamic semantics                      *)
(* --------------------------------------------------------------------- *)

semantics dynamic

objects                                           (* Figure 12 (simple) and Figure 13 (compound) *)
  Addr a                                          (* addresses: an infinite set *)
  ExName en                                       (* exception names: an infinite set (the book writes e; e is ExVal here) *)
  BasVal b      ::= =                             (* 6.4: BasVal = {=}; a library may define a larger set *)
  SVal sv                                         (* the values denoted by the special constants *)
  FAIL                                            (* 6.2: the result of a failing match; neither a value nor an exception *)
  Val v         ::= :=                            "the assignment operator"
                  | sv | b | vid                  "special value; basic value; constructor"
                  | (vid, v')                     "constructed value"
                  | e                             "exception value"
                  | r | a                         "record; address"
                  | (match, E, VE)                "function closure"
  Record r        = Lab -fin-> Val
  ExVal e         = en | (en, v)                  (* ExName union (ExName * Val) *)
  Pack p        ::= [e]                           (* Pack = ExVal: an exception that has been raised *)
  FcnClosure      = Match * Env * ValEnv
  Mem mem         = Addr -fin-> Val
  ExNameSet ens   = Fin ExName
  State s         = mem, ens
  DEnv E          = SE, TE, VE                    (* Figure 13 reuses the static names for the dynamic environments *)
  DStrEnv SE      = StrId -fin-> Env
  DTyEnv TE       = TyCon -fin-> ValEnv
  DValEnv VE      = VId -fin-> Val * IdStatus

metavars                                          (* every metavariable, with its class *)
  C : Context   E : Env   SE : StrEnv   TE : TyEnv   VE : ValEnv   T : TyNameSet   U : TyVarSet
  tau : Type   sigma : TypeScheme   theta : TypeFcn   rho : RowType   alpha : TyVar   t : TyName
  is : IdStatus   k : nat   i : nat   n : nat   d : Digit
  s : State   mem : Mem   ens : ExNameSet   a : Addr   en : ExName   e : ExVal
  v : Val   sv : SVal   r : Record   b : BasVal   p : Pack
  f : FinMap   g : FinMap   A : Object            (* the book's letters for an arbitrary finite map and semantic object *)

(* --------------------------------------------------------------------- *)
(* Operations on objects (4.2-4.9, 6.2-6.7).  `where` gives the book's    *)
(* definition in the functional sublanguage; `builtin` marks an operation *)
(* the book defines in prose, left to the engine.                          *)
(* --------------------------------------------------------------------- *)

define type(scon) : Type                          builtin   (* 4.1: the type name of a special constant: int, real, word, char or string by 2.2 (Appendix E overloads it) *)
define val(scon) : Val                            builtin   (* 6.2: the value a special constant denotes *)
define Dom f, Ran f                               builtin   (* 4.2: domain and range of a finite map *)
define {x |-> e ; phi} : FinMap                               (* 4.2: the finite map with domain the x satisfying phi *)
  where Dom {x |-> e ; phi} = {x ; phi}
    and {x |-> e ; phi}(x) = e
define f + g : FinMap                                         (* 4.2: f modified by g *)
  where Dom (f + g) = Dom f union Dom g
    and (f + g)(a) = g(a)    if a in Dom g
        (f + g)(a) = f(a)    otherwise
define tynames A, tyvars A : TyNameSet, TyVarSet   builtin   (* 4.2: the type names and the type variables occurring free in A; Lambda and forall bind *)
define VE of E, TE of E, SE of E, T of C, U of C, E of C, mem of s, ens of s, is of (sigma, is)   builtin   (* 4.3 projection: the metavariable names the component *)
define C(tycon), C(vid), E(longvid), C(longvid), C(longtycon), C(longstrid), E(longtycon), E(longstrid), s(a)   (* 4.3: a tuple applied to an argument *)
  where C(tycon) = (TE of C)(tycon)
    and C(vid) = (VE of (E of C))(vid)
    and E(strid1.....stridk.vid) = (VE of (SE of ... (SE of (SE of E)(strid1)) ... (stridk)))(vid)
    and C(longvid) = (E of C)(longvid)                      (* and so for longtycon, longstrid *)
    and s(a) = (mem of s)(a)                                 (* 6.3: the conventions of 4.3 retain their meaning *)
define VE in Env, TE in Env, SE in Env, (VE, TE) in Env, rho in Type, r in Val   (* 4.3, 6.3 injection *)
  where VE in Env = ({}, {}, VE)
    and TE in Env = ({}, TE, {})
    and (VE, TE) in Env = ({}, TE, VE)
define E + VE, E + E', C + U, C + VE, C + (T, VE), C (+) TE, C (+) E, C (+) (VE, TE), s + {a |-> v}, s + {en}   (* 4.3 modification *)
  where E + VE = E + ({}, {}, VE)                            (* empty components are left implicit *)
    and C + (T, VE) = ((T of C) union T, U of C, (E of C) + VE)   (* set components: union *)
    and C (+) TE = C + (tynames TE, TE)
    and C (+) E = C + (tynames E, E)
    and C (+) (VE, TE) = C (+) ((VE, TE) in Env)
    and s + {a |-> v} = ((mem of s) + {a |-> v}, ens of s)
    and s + {en} = (mem of s, (ens of s) union {en})
define tau admits equality : bool                             (* 4.4: equality types *)
  where alpha admits equality                 iff  alpha has the equality attribute
    and {lab1 |-> tau1, ..., labn |-> taun} admits equality   iff  each taui admits equality
    and tau^(k) t admits equality             iff  t and all members of tau^(k) admit equality
    and (tau') ref admits equality
define arity t, t admits equality, alpha admits equality   builtin   (* 4.1: the attributes of the simple objects *)
define arity theta : nat                                      (* 4.4: Lambda alpha^(k). tau has arity k *)
  where arity (Lambda alpha^(k). tau) = k
define t : TypeFcn                                            (* 4.4: eta-conversion; TyName subset TypeFcn *)
  where t = Lambda alpha^(k). alpha^(k) t    if arity t = k
define theta admits equality : bool                           (* 4.4 *)
  where Lambda alpha^(k). tau admits equality  iff  tau admits equality when alpha^(k) are chosen to admit equality
define tau^(k) theta : Type                                   (* 4.4: application of a type function, beta-conversion *)
  where tau^(k) (Lambda alpha^(k). tau') = tau'{tau^(k)/alpha^(k)}
define tau{theta^(k)/t^(k)}, tau{tau^(k)/alpha^(k)} : Type   builtin   (* 4.4: substitution, beta-conversions carried out after it *)
define sigma > tau' : bool                                    (* 4.5: sigma generalises tau' *)
  where forall alpha^(k). tau > tau'  iff  tau' = tau{tau^(k)/alpha^(k)} for some tau^(k)
                                            where each taui admits equality if alphai does
define sigma > sigma' : bool                                  (* 4.5 *)
  where sigma > forall beta^(l). tau'  iff  sigma > tau' and beta^(l) contains no free type variable of sigma
define tau : TypeScheme                                       (* 4.5: a type is the type scheme forall (). tau *)
  where tau = forall (). tau
define scoped(val tyvarseq valbind) : TyVarSeq     builtin   (* 4.6: tyvarseq extended by the explicit type variables implicitly scoped at this val:
                                                                those occurring unguarded in valbind (not inside a smaller val) and unguarded in
                                                                no larger value declaration; assumed done before elaboration *)
define nonexpansive exp : bool                                (* 4.7: exp is non-expansive in C if, infixes and derived forms replaced, nexp generates it *)
  where nexp    ::= scon | <op> longvid | { <nexprow> } | ( nexp ) | conexp nexp | nexp : ty | fn match
    and nexprow ::= lab = nexp <, nexprow>
    and conexp  ::= ( conexp <: ty> ) | <op> longvid           where longvid <> ref and is of C(longvid) in {#c, #e}
define Clos_A tau, Clos tau, Clos_A VE, Clos_{C,valbind} VE : TypeScheme, ValEnv   (* 4.8 closure *)
  where Clos_A tau = forall alpha^(k). tau       where alpha^(k) = tyvars tau \ tyvars A
    and Clos tau = Clos_{} tau                                (* the total closure *)
    and Clos_A VE = {vid |-> (Clos_A tau, is) ; VE(vid) = (tau, is)}
    and Clos_{C,valbind} VE = {vid |-> (forall alpha^(k). tau, is) ; VE(vid) = (tau, is)}
          where alpha^(k) = tyvars tau \ tyvars C    if the exp binding vid in valbind is non-expansive in C
                alpha^(k) = ()                        if it is expansive in C
define (theta, VE) well-formed : bool                         (* 4.9 *)
  where (theta, VE) well-formed  iff  VE = {} or theta is a type name t
define (t, VE) respects equality, TE respects equality : bool   (* 4.9 *)
  where (t, VE) respects equality  iff  t admits equality implies t = ref or, for each VE(vid) = (forall alpha^(k). (tau -> alpha^(k) t), is),
                                        Lambda alpha^(k). tau admits equality
    and TE respects equality       iff  every type structure of TE does
define TE maximises equality : bool                           (* 4.9: T the type names t with (t, VE) in TE, VE <> {} *)
  where TE maximises equality  iff  TE respects equality
                                     and no larger subset of T admitting equality (the other attributes unchanged) leaves TE respecting it
define Abs(TE, E) : Env                           builtin   (* 4.9: Abs(TE) replaces every VE of TE = {tyconi |-> (ti, VEi)} by {}; then t1' ... tk' new,
                                                                not admitting equality, replace t1 ... tk throughout Abs(TE) + E *)
define APPLY(b, v) : Val | Pack                   builtin   (* 6.4: the meaning of the basic values; APPLY(=, {1 |-> v1, 2 |-> v2}) is true iff v1 and v2 are identical *)
define Match, Bind : ExName                       builtin   (* 6.5: the basic exceptions, BasExc subset ExName; bound in the initial basis *)
define exn : Type                                 builtin   (* Appendix C: the type name exn of rules 10, 11, 30; arity 0, no equality *)
define Rec VE : ValEnv                                        (* 6.6: unroll the function closures of VE once *)
  where Dom (Rec VE) = Dom VE
    and (Rec VE)(vid) = VE(vid)                     if VE(vid) notin FcnClosure x {#v}
    and (Rec VE)(vid) = ((match', E', VE), #v)      if VE(vid) = ((match', E', VE'), #v)
define VE + FAIL : DValEnv | FAIL                             (* 6.7: modification extended to failure *)
  where VE + FAIL = FAIL
define v/p, v'/p/FAIL, VE/FAIL, r/p, E'/p : union             (* 6.7: compound variables range over unions; x/FAIL over X union {FAIL} *)
define reduced(phrase) : Phrase                   builtin   (* 6.1: the reduced syntax: ": ty" and "of ty" omitted, Ty and TyRow omitted *)

(* --------------------------------------------------------------------- *)
(* 4.10  Inference rules of the static semantics                           *)
(* A sentence C |- phrase => A' reads "phrase elaborates to A' in C".     *)
(* --------------------------------------------------------------------- *)

semantics static

judgement C |- atexp => tau          "Atomic Expressions"
judgement C |- exprow => rho         "Expression Rows"
judgement C |- exp => tau            "Expressions"
judgement C |- match => tau          "Matches"
judgement C |- mrule => tau          "Match Rules"
judgement C |- dec => E              "Declarations"
judgement C |- valbind => VE         "Value Bindings"
judgement C |- typbind => TE         "Type Bindings"
judgement C |- datbind => VE, TE     "Datatype Bindings"
judgement C, tau |- conbind => VE    "Constructor Bindings"
judgement C |- exbind => VE          "Exception Bindings"
judgement C |- atpat => (VE, tau)    "Atomic Patterns"
judgement C |- patrow => (VE, rho)   "Pattern Rows"
judgement C |- pat => (VE, tau)      "Patterns"
judgement C |- ty => tau             "Type Expressions"
judgement C |- tyrow => rho          "Type-expression Rows"

rule 1 "special constant"
  --------------------------------
  C |- scon => type(scon)
  comment "4.10 Atomic Expressions. The type of a special constant is fixed by its form (Appendix E overloads it)."

rule 2 "value identifier"
  C(longvid) = (sigma, is)      sigma > tau
  ----------------------------------------------
  C |- longvid => tau
  comment "The scheme found for longvid is instantiated; the status is not consulted. Reading 2.instantiate says when."

rule 3 "record" : atexp
  <C |- exprow => rho>
  ------------------------------------------
  C |- { <exprow> } => {} <+ rho> in Type
  comment "The record type is the row, injected into Type. Rule 45 reads the same for type expressions; the class disambiguates."

rule 4 "local declaration"
  C |- dec => E      C (+) E |- exp => tau      tynames tau subset T of C
  ------------------------------------------------------------------------
  C |- let dec in exp end => tau
  comment "(+) keeps the names generated by dec apart from those of exp; the side condition stops them escaping."

rule 5 "parenthesised expression"
  C |- exp => tau
  ------------------------
  C |- ( exp ) => tau

rule 6 "expression row"
  C |- exp => tau      <C |- exprow => rho>
  --------------------------------------------------------
  C |- lab = exp <, exprow> => {lab |-> tau} <+ rho>
  comment "4.10 Expression Rows."

rule 7 "atomic expression"
  C |- atexp => tau
  -----------------------
  C |- atexp => tau
  comment "4.10 Expressions. The turnstile is overloaded for every phrase class; this is the coercion from AtExp."

rule 8 "application"
  C |- exp => tau' -> tau      C |- atexp => tau'
  ---------------------------------------------------
  C |- exp atexp => tau

rule 9 "typed expression"
  C |- exp => tau      C |- ty => tau
  ------------------------------------------
  C |- exp : ty => tau
  comment "tau is the one ty denotes (rule 44 maps a tyvar to itself), so the ascription fixes the polymorphism exactly."

rule 10 "handle exception"
  C |- exp => tau      C |- match => exn -> tau
  -------------------------------------------------
  C |- exp handle match => tau

rule 11 "raise exception"
  C |- exp => exn
  ----------------------------
  C |- raise exp => tau
  comment "tau is free: a raise has any type. The engine makes it a fresh variable (reading 2.instantiate)."

rule 12 "function"
  C |- match => tau
  ---------------------------
  C |- fn match => tau

rule 13 "match"
  C |- mrule => tau      <C |- match => tau>
  ----------------------------------------------
  C |- mrule < | match> => tau
  comment "4.10 Matches."

rule 14 "match rule"
  C |- pat => (VE, tau)      C + VE |- exp => tau'      tynames VE subset T of C
  ----------------------------------------------------------------------------------
  C |- pat => exp => tau -> tau'
  comment "4.10 Match Rules. The pattern's variables are in scope in exp; the type variables it introduces are free in C."

rule 15 "value declaration"
  U = tyvars(tyvarseq)
  C + U |- valbind => VE      VE' = Clos_{C,valbind} VE      U inter tyvars VE' = {}
  -----------------------------------------------------------------------------------
  C |- val tyvarseq valbind => VE' in Env
  comment "4.10 Declarations. The closure is where polymorphism enters (4.8, with the value restriction); the explicit tyvars must end up bound. Reading 15.close."

rule 16 "type declaration"
  C |- typbind => TE
  ------------------------------------
  C |- type typbind => TE in Env

rule 17 "datatype declaration"
  C (+) TE |- datbind => VE, TE      forall (t, VE') in Ran TE, t notin (T of C)
  TE maximises equality
  --------------------------------------------------------------------------------
  C |- datatype datbind => (VE, TE) in Env
  comment "TE is both input and output: the binding is recursive. The names are new; as many as possible admit equality (4.9). Execution: recursive TE, reading 17.fresh."

rule 18 "datatype replication"
  C(longtycon) = (theta, VE)      TE = {tycon |-> (theta, VE)}
  ----------------------------------------------------------------
  C |- datatype tycon = datatype longtycon => (VE, TE) in Env
  comment "Not generative: the type structure is copied, constructors included."

rule 19 "abstype declaration"
  C (+) TE |- datbind => VE, TE      forall (t, VE') in Ran TE, t notin (T of C)
  C (+) (VE, TE) |- dec => E      TE maximises equality
  --------------------------------------------------------------------------------
  C |- abstype datbind with dec end => Abs(TE, E)
  comment "As rule 17, then dec sees the constructors; Abs (4.9) hides them and renames the types to ones without equality."

rule 20 "exception declaration"
  C |- exbind => VE
  ------------------------------------------
  C |- exception exbind => VE in Env
  comment "No closure: exception types stay monomorphic, or the type system would be unsound."

rule 21 "local declaration"
  C |- dec1 => E1      C (+) E1 |- dec2 => E2
  --------------------------------------------------
  C |- local dec1 in dec2 end => E2

rule 22 "open declaration"
  C(longstrid1) = E1      ...      C(longstridn) = En
  --------------------------------------------------------
  C |- open longstrid1 ... longstridn => E1 + ... + En
  comment "Each structure's environment is looked up in C; later ones shadow earlier ones."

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
  comment "4.10 Value Bindings. The domains of VE and VE' are disjoint by restriction 2.9.bindings."

rule 26 "recursive value binding"
  C + VE |- valbind => VE      tynames VE subset T of C
  ---------------------------------------------------------
  C |- rec valbind => VE
  comment "VE is both input and output; by rule 25 its range holds types, not schemes, so a recursive use is monomorphic. C + VE may change a status. Execution: recursive VE."

rule 27 "type binding"
  tyvarseq = alpha^(k)      C |- ty => tau      <C |- typbind => TE>
  ---------------------------------------------------------------------
  C |- tyvarseq tycon = ty <and typbind> => {tycon |-> (Lambda alpha^(k). tau, {})} <+ TE>
  comment "4.10 Type Bindings. Restriction 2.9.tyvarseq makes the type function well-formed."

rule 28 "datatype binding"
  tyvarseq = alpha^(k)      C, alpha^(k) t |- conbind => VE      arity t = k
  <C |- datbind' => VE', TE'      forall (t', VE'') in Ran TE', t <> t'>
  -----------------------------------------------------------------------------
  C |- tyvarseq tycon = conbind <and datbind'> =>
        (Clos VE <+ VE'>, {tycon |-> (t, Clos VE)} <+ TE'>)
  comment "4.10 Datatype Bindings. t is free here: rule 17's recursion fixes it; the bindings of one datbind get distinct names."

rule 29 "constructor binding"
  <C |- ty => tau'>      <<C, tau |- conbind => VE>>
  --------------------------------------------------------------------------
  C, tau |- vid <of ty> << | conbind>> =>
        {vid |-> (tau, #c)} <+ {vid |-> (tau' -> tau, #c)}> <<+ VE>>
  comment "4.10 Constructor Bindings. A constant constructor has the datatype's type; one with an argument, a function type."

rule 30 "exception binding"
  <C |- ty => tau>      <<C |- exbind => VE>>
  --------------------------------------------------------------------------
  C |- vid <of ty> <<and exbind>> =>
        {vid |-> (exn, #e)} <+ {vid |-> (tau -> exn, #e)}> <<+ VE>>
  comment "4.10 Exception Bindings. tau may contain type variables; they are scoped by 4.6."

rule 31 "exception replication"
  C(longvid) = (tau, #e)      <C |- exbind => VE>
  -----------------------------------------------------------------
  C |- vid = longvid <and exbind> => {vid |-> (tau, #e)} <+ VE>
  comment "The new name shares longvid's type and status; its exception name is shared by rule 131."

rule 32 "wildcard pattern"
  ---------------------------
  C |- _ => ({}, tau)
  comment "4.10 Atomic Patterns. tau is free; the engine makes it a fresh variable."

rule 33 "special constant pattern"
  -------------------------------------
  C |- scon => ({}, type(scon))

rule 34 "variable pattern"
  vid notin Dom(C) or is of C(vid) = #v
  ---------------------------------------------
  C |- vid => ({vid |-> (tau, #v)}, tau)
  comment "A vid not bound as a constructor binds a variable of a type (not a scheme). C decides between rules 34 and 35."

rule 35 "constant pattern"
  C(longvid) = (sigma, is)      is <> #v      sigma > tau^(k) t
  ----------------------------------------------------------------
  C |- longvid => ({}, tau^(k) t)
  comment "A constructor or exception constructor without argument; its scheme instantiates to a constructed type."

rule 36 "record pattern"
  <C |- patrow => (VE, rho)>
  --------------------------------------------------------------
  C |- { <patrow> } => ({} <+ VE>, {} <+ rho> in Type)

rule 37 "parenthesised pattern"
  C |- pat => (VE, tau)
  -------------------------------
  C |- ( pat ) => (VE, tau)

rule 38 "wildcard pattern row"
  -------------------------------
  C |- ... => ({}, rho)
  comment "4.10 Pattern Rows. rho is free: the remaining fields are whatever the context says (restriction 4.11.flexible, reading 4.11.records)."

rule 39 "pattern row"
  C |- pat => (VE, tau)
  <C |- patrow => (VE', rho)      Dom VE inter Dom VE' = {}>
  --------------------------------------------------------------------------------------
  C |- lab = pat <, patrow> => (VE <+ VE'>, {lab |-> tau} <+ rho>)
  comment "A variable may not be bound twice across the row; lab notin Dom rho by restriction 2.9.rows."

rule 40 "atomic pattern"
  C |- atpat => (VE, tau)
  ------------------------------
  C |- atpat => (VE, tau)
  comment "4.10 Patterns."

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
  comment "vid binds the whole value; it must be a variable and not also bound inside pat."

rule 44 "type variable"
  tyvar = alpha
  --------------------
  C |- tyvar => alpha
  comment "4.10 Type Expressions. An explicit type variable denotes itself; it is never instantiated here."

rule 45 "record type expression" : ty
  <C |- tyrow => rho>
  --------------------------------------------
  C |- { <tyrow> } => {} <+ rho> in Type
  comment "Reads as rule 3; the class ty names the judgement."

rule 46 "type construction"
  tyseq = ty1 ... tyk      C |- tyi => taui  (1 <= i <= k)
  C(longtycon) = (theta, VE)
  --------------------------------------------------------------
  C |- tyseq longtycon => tau^(k) theta
  comment "An indexed family of premises over the sequence; theta must have arity k for the application to be defined (4.4)."

rule 47 "function type expression"
  C |- ty => tau      C |- ty' => tau'
  ------------------------------------------
  C |- ty -> ty' => tau -> tau'

rule 48 "parenthesised type expression"
  C |- ty => tau
  -----------------------
  C |- ( ty ) => tau

rule 49 "type-expression row"
  C |- ty => tau      <C |- tyrow => rho>
  --------------------------------------------------------
  C |- lab : ty <, tyrow> => {lab |-> tau} <+ rho>
  comment "4.10 Type-expression Rows. lab notin Dom rho by restriction 2.9.rows."

(* --------------------------------------------------------------------- *)
(* 6.7  Inference rules of the dynamic semantics                           *)
(* A sentence s, A |- phrase => A', s' reads "phrase evaluates to A' in A, *)
(* taking the state from s to s'".  The rules are written without s and p *)
(* as the book writes them; the two conventions restore them.             *)
(* --------------------------------------------------------------------- *)

semantics dynamic

convention state s : State                        (* 6.7 the state convention: s0, A1 |- phrase1 => A1', s1 ... sn-1, An |- phrasen => An', sn
                                                     threads the state left to right through the premises of a rule written without it;
                                                     with no premises, s' = s *)
convention packets p : Pack  except rule 104      (* 6.7 the exception convention: for each premise whose result is not a packet, a rule is
                                                     added whose conclusion is that premise's packet p' with its state; rule 104 is exempt *)

judgement E |- atexp => v/p          under state, packets   "Atomic Expressions"
judgement E |- exprow => r/p         under state, packets   "Expression Rows"
judgement E |- exp => v/p            under state, packets   "Expressions"
judgement E, v |- match => v'/p/FAIL     under state, packets   "Matches"
judgement E, v |- mrule => v'/p/FAIL     under state, packets   "Match Rules"
judgement E |- dec => E'/p           under state, packets   "Declarations"
judgement E |- valbind => VE/p       under state, packets   "Value Bindings"
judgement |- typbind => TE                                  "Type Bindings"
judgement |- datbind => VE, TE                              "Datatype Bindings"
judgement |- conbind => VE                                  "Constructor Bindings"
judgement E |- exbind => VE          under state            "Exception Bindings"
judgement E, v |- atpat => VE/FAIL       under state            "Atomic Patterns"
judgement E, r |- patrow => VE/FAIL      under state            "Pattern Rows"
judgement E, v |- pat => VE/FAIL         under state            "Patterns"

rule 90 "special constant"
  ------------------------------
  E |- scon => val(scon)
  comment "6.7 Atomic Expressions."

rule 91 "value identifier"
  E(longvid) = (v, is)
  ---------------------------
  E |- longvid => v
  comment "Looked up in E; the status is not used, as in rule 2."

rule 92 "record"
  <E |- exprow => r>
  ------------------------------------------
  E |- { <exprow> } => {} <+ r> in Val

rule 93 "local declaration"
  E |- dec => E'      E + E' |- exp => v
  ----------------------------------------------
  E |- let dec in exp end => v

rule 94 "parenthesised expression"
  E |- exp => v
  ---------------------
  E |- ( exp ) => v

rule 95 "expression row"
  E |- exp => v      <E |- exprow => r>
  --------------------------------------------------------
  E |- lab = exp <, exprow> => {lab |-> v} <+ r>
  comment "6.7 Expression Rows. The conventions evaluate the components left to right."

rule 96 "atomic expression"
  E |- atexp => v
  ---------------------
  E |- atexp => v
  comment "6.7 Expressions."

rule 97 "constructor application"
  E |- exp => vid      vid <> ref      E |- atexp => v
  --------------------------------------------------------
  E |- exp atexp => (vid, v)
  comment "Rules 97-103 are the cases of application by the operator's value; the sorts of the metavariables tell them apart. A well-typed operator is never a constructed value, record or address."

rule 98 "exception constructor application"
  E |- exp => en      E |- atexp => v
  ------------------------------------------
  E |- exp atexp => (en, v)

rule 99 "reference application"
  s, E |- exp => ref, s'      s', E |- atexp => v, s''      a notin Dom(mem of s'')
  ------------------------------------------------------------------------------------
  s, E |- exp atexp => a, s'' + {a |-> v}
  comment "Written with the state: a new address is chosen and the store extended. No rule disposes of addresses. Execution: fresh a; reading 99.fresh."

rule 100 "assignment application"
  s, E |- exp => :=, s'      s', E |- atexp => {1 |-> a, 2 |-> v}, s''
  ------------------------------------------------------------------------
  s, E |- exp atexp => {} in Val, s'' + {a |-> v}
  comment "The argument is the pair of an address and a value; the result is the unit record."

rule 101 "basic value application"
  E |- exp => b      E |- atexp => v      APPLY(b, v) = v'/p
  ---------------------------------------------------------------
  E |- exp atexp => v'/p
  comment "The meaning of a basic value is APPLY (6.4); it may return a packet."

rule 102 "closure application"
  E |- exp => (match, E', VE)      E |- atexp => v      E' + Rec VE, v |- match => v'
  ---------------------------------------------------------------------------------------
  E |- exp atexp => v'
  comment "The match is evaluated against v in the closure's environment, its recursive bindings unrolled once by Rec (6.6)."

rule 103 "closure application, no match"
  E |- exp => (match, E', VE)      E |- atexp => v      E' + Rec VE, v |- match => FAIL
  ------------------------------------------------------------------------------------------
  E |- exp atexp => [Match]
  comment "A match that fails raises Match; such a match was flagged by restriction 4.11.match."

rule 104 "handle exception, no packet"
  E |- exp => v
  ---------------------------------
  E |- exp handle match => v
  comment "The one rule outside the exception convention: a packet from exp goes to rule 105 or 106, not through."

rule 105 "handle exception, handled"
  E |- exp => [e]      E, e |- match => v
  ------------------------------------------
  E |- exp handle match => v

rule 106 "handle exception, not handled"
  E |- exp => [e]      E, e |- match => FAIL
  ---------------------------------------------
  E |- exp handle match => [e]
  comment "A packet the match does not handle propagates."

rule 107 "raise exception"
  E |- exp => e
  --------------------------
  E |- raise exp => [e]

rule 108 "function"
  -----------------------------------
  E |- fn match => (match, E, {})
  comment "A closure over the current environment; the third component is empty since a match introduces no recursive values."

rule 109 "match, first rule succeeds"
  E, v |- mrule => v'
  ------------------------------------
  E, v |- mrule < | match> => v'
  comment "6.7 Matches. A match is evaluated against a value; the rules are tried left to right."

rule 110 "match, last rule fails"
  E, v |- mrule => FAIL
  ----------------------------
  E, v |- mrule => FAIL

rule 111 "match, next rule"
  E, v |- mrule => FAIL      E, v |- match => v'/FAIL
  --------------------------------------------------------
  E, v |- mrule | match => v'/FAIL

rule 112 "match rule"
  E, v |- pat => VE      E + VE |- exp => v'
  ------------------------------------------------
  E, v |- pat => exp => v'
  comment "6.7 Match Rules."

rule 113 "match rule, pattern fails"
  E, v |- pat => FAIL
  --------------------------------
  E, v |- pat => exp => FAIL

rule 114 "value declaration"
  E |- valbind => VE
  ----------------------------------------------
  E |- val tyvarseq valbind => VE in Env
  comment "6.7 Declarations."

rule 115 "type declaration"
  |- typbind => TE
  ----------------------------------------------
  E |- type typbind => TE in Env

rule 116 "datatype declaration"
  |- datbind => VE, TE
  ----------------------------------------------
  E |- datatype datbind => (VE, TE) in Env

rule 117 "datatype replication"
  E(longtycon) = VE
  ----------------------------------------------------------------------------
  E |- datatype tycon = datatype longtycon => (VE, {tycon |-> VE}) in Env
  comment "The dynamic TE maps a tycon to its constructors' VE, which replication copies."

rule 118 "abstype declaration"
  |- datbind => VE, TE      E + VE |- dec => E'
  ----------------------------------------------------
  E |- abstype datbind with dec end => E'
  comment "Dynamically abstype is a datatype whose constructors are visible only in dec."

rule 119 "exception declaration"
  E |- exbind => VE
  ------------------------------------------
  E |- exception exbind => VE in Env

rule 120 "local declaration"
  E |- dec1 => E1      E + E1 |- dec2 => E2
  ------------------------------------------------
  E |- local dec1 in dec2 end => E2

rule 121 "open declaration"
  E(longstrid1) = E1      ...      E(longstridn) = En
  --------------------------------------------------------
  E |- open longstrid1 ... longstridn => E1 + ... + En

rule 122 "empty declaration"
  --------------------------
  E |-  => {} in Env

rule 123 "sequential declaration"
  E |- dec1 => E1      E + E1 |- dec2 => E2
  ------------------------------------------------
  E |- dec1 <;> dec2 => E1 + E2

rule 124 "value binding"
  E |- exp => v      E, v |- pat => VE      <E |- valbind => VE'>
  -------------------------------------------------------------------
  E |- pat = exp <and valbind> => VE <+ VE'>
  comment "6.7 Value Bindings. The expression is evaluated before the pattern is matched."

rule 125 "value binding, pattern fails"
  E |- exp => v      E, v |- pat => FAIL
  ---------------------------------------------
  E |- pat = exp <and valbind> => [Bind]
  comment "A failing binding raises Bind; restriction 4.11.valbind flagged it unless at top level."

rule 126 "recursive value binding"
  E |- valbind => VE
  -------------------------------
  E |- rec valbind => Rec VE
  comment "The closures of VE are tied back to VE by Rec (6.6); every exp is a fn by restriction 2.9.rec, so nothing is evaluated here."

rule 127 "type binding"
  <|- typbind => TE>
  -----------------------------------------------------
  |- tyvarseq tycon = ty <and typbind> => {tycon |-> {}} <+ TE>
  comment "6.7 Type Bindings. A type abbreviation has no constructors."

rule 128 "datatype binding"
  |- conbind => VE      <|- datbind' => VE', TE'>
  ------------------------------------------------------------------------------------
  |- tyvarseq tycon = conbind <and datbind'> => VE <+ VE'>, {tycon |-> VE} <+ TE'>
  comment "6.7 Datatype Bindings."

rule 129 "constructor binding"
  <|- conbind => VE>
  -----------------------------------------------------
  |- vid < | conbind> => {vid |-> (vid, #c)} <+ VE>
  comment "6.7 Constructor Bindings. A constructor denotes itself; the reduced syntax has dropped `of ty`."

rule 130 "exception binding"
  en notin ens of s      s' = s + {en}      <s', E |- exbind => VE, s''>
  --------------------------------------------------------------------------
  s, E |- vid <and exbind> => {vid |-> (en, #e)} <+ VE>, s' <'>
  comment "6.7 Exception Bindings. Written with the state: a new exception name is generated and recorded as used. Execution: fresh en; reading 130.fresh."

rule 131 "exception replication"
  E(longvid) = (en, #e)      <E |- exbind => VE>
  -----------------------------------------------------------------
  E |- vid = longvid <and exbind> => {vid |-> (en, #e)} <+ VE>
  comment "The same exception name under a new vid."

rule 132 "wildcard pattern"
  ----------------------
  E, v |- _ => {}
  comment "6.7 Atomic Patterns. A pattern is evaluated against a value and gives the bindings it makes, or FAIL."

rule 133 "special constant pattern"
  v = val(scon)
  ------------------------
  E, v |- scon => {}

rule 134 "special constant pattern, no match"
  v <> val(scon)
  ---------------------------
  E, v |- scon => FAIL

rule 135 "variable pattern"
  vid notin Dom(E) or is of E(vid) = #v
  --------------------------------------------
  E, v |- vid => {vid |-> (v, #v)}
  comment "As rule 34: a vid that is not a constructor in E binds the value."

rule 136 "constant pattern"
  E(longvid) = (v, is)      is <> #v
  ------------------------------------
  E, v |- longvid => {}
  comment "A constructor (a vid or an exception name) matches itself."

rule 137 "constant pattern, no match"
  E(longvid) = (v', is)      is <> #v      v <> v'
  -------------------------------------------------
  E, v |- longvid => FAIL
  comment "FAIL arises only here and in rules 134, 145 and 147; every other FAIL is inherited."

rule 138 "record pattern"
  v = {} <+ r> in Val      <E, r |- patrow => VE/FAIL>
  ----------------------------------------------------------
  E, v |- { <patrow> } => {} <+ VE/FAIL>
  comment "The value is a record; the row is matched against it, and {} + FAIL = FAIL (6.7)."

rule 139 "parenthesised pattern"
  E, v |- pat => VE/FAIL
  ------------------------------
  E, v |- ( pat ) => VE/FAIL

rule 140 "wildcard pattern row"
  ------------------------------
  E, r |- ... => {}
  comment "6.7 Pattern Rows. The remaining fields match without binding."

rule 141 "pattern row, component fails"
  E, r(lab) |- pat => FAIL
  ---------------------------------------------
  E, r |- lab = pat <, patrow> => FAIL
  comment "lab is in Dom r for a well-typed program; the rest of the row is not tried."

rule 142 "pattern row"
  E, r(lab) |- pat => VE      <E, r |- patrow => VE'/FAIL>
  ---------------------------------------------------------------
  E, r |- lab = pat <, patrow> => VE <+ VE'/FAIL>

rule 143 "atomic pattern"
  E, v |- atpat => VE/FAIL
  ------------------------------
  E, v |- atpat => VE/FAIL
  comment "6.7 Patterns."

rule 144 "constructed pattern"
  E(longvid) = (vid, #c)      vid <> ref      v = (vid, v')      E, v' |- atpat => VE/FAIL
  --------------------------------------------------------------------------------------------
  E, v |- longvid atpat => VE/FAIL
  comment "The constructor is looked up in E (as rule 41); ref is rule 148's."

rule 145 "constructed pattern, no match"
  E(longvid) = (vid, #c)      vid <> ref      v notin {vid} x Val
  -----------------------------------------------------------------
  E, v |- longvid atpat => FAIL

rule 146 "exception constructor pattern"
  E(longvid) = (en, #e)      v = (en, v')      E, v' |- atpat => VE/FAIL
  --------------------------------------------------------------------------
  E, v |- longvid atpat => VE/FAIL

rule 147 "exception constructor pattern, no match"
  E(longvid) = (en, #e)      v notin {en} x Val
  -----------------------------------------------
  E, v |- longvid atpat => FAIL

rule 148 "reference pattern"
  s(a) = v      s, E, v |- atpat => VE/FAIL, s
  --------------------------------------------------
  s, E, a |- ref atpat => VE/FAIL, s
  comment "Written with the state: the address is dereferenced; the state is unchanged."

rule 149 "layered pattern"
  E, v |- pat => VE/FAIL
  ------------------------------------------------------
  E, v |- vid as pat => {vid |-> (v, #v)} + VE/FAIL
  comment "vid binds the whole value as well; the reduced syntax has dropped `: ty`."

(* --------------------------------------------------------------------- *)
(* Appendix A  Derived forms of the Core (Figures 15-17)                   *)
(* Each line is a rewriting rule, derived form ==> equivalent form, applied *)
(* repeatedly until a phrase is in the bare language.  n is the numeral n. *)
(* --------------------------------------------------------------------- *)

derived atexp  ( )                                ==> { }
derived atexp  ( exp1 , ... , expn )              ==> { 1 = exp1 , ... , n = expn }                "n >= 2"
derived atexp  # lab                              ==> fn { lab = vid , ... } => vid                  "vid new"
derived exp    case exp of match                  ==> ( fn match ) ( exp )
derived exp    if exp1 then exp2 else exp3        ==> case exp1 of true => exp2 | false => exp3
derived exp    exp1 orelse exp2                   ==> if exp1 then true else exp2
derived exp    exp1 andalso exp2                  ==> if exp1 then exp2 else false
(* Figure 15 heads every row "Expressions exp"; the sequence, the local declaration with a sequence and the list are
   atomic expressions in the full grammar (Appendix B, Figure 20), the class the reference parser needs *)
derived atexp  ( exp1 ; ... ; expn ; exp )        ==> case exp1 of ( _ ) => ... case expn of ( _ ) => exp   "n >= 1"
derived atexp  let dec in exp1 ; ... ; expn end   ==> let dec in ( exp1 ; ... ; expn ) end           "n >= 2"
derived exp    while exp1 do exp2                 ==> let val rec vid = fn ( ) => if exp1 then ( exp2 ; vid ( ) ) else ( ) in vid ( ) end   "vid new"
derived atexp  [ exp1 , ... , expn ]              ==> exp1 :: ... :: expn :: nil                     "n >= 0"
derived atpat  ( )                                ==> { }
derived atpat  ( pat1 , ... , patn )              ==> { 1 = pat1 , ... , n = patn }                "n >= 2"
derived atpat  [ pat1 , ... , patn ]              ==> pat1 :: ... :: patn :: nil                     "n >= 0"
derived patrow vid <: ty> <as pat> <, patrow>     ==> vid = vid <: ty> <as pat> <, patrow>           "label as variable"
derived ty     ty1 * ... * tyn                    ==> { 1 : ty1 , ... , n : tyn }                  "n >= 2"
derived fvalbind                                                                                      "m, n >= 1; vid1 ... vidn distinct and new"
     <op> vid atpat11 ... atpat1n <: ty> = exp1
   | <op> vid atpat21 ... atpat2n <: ty> = exp2
   | ...
   | <op> vid atpatm1 ... atpatmn <: ty> = expm
     <and fvalbind>
   ==> <op> vid = fn vid1 => ... fn vidn => case ( vid1 , ... , vidn ) of
         ( atpat11 , ... , atpat1n ) => exp1 <: ty>
       | ( atpat21 , ... , atpat2n ) => exp2 <: ty>
       | ...
       | ( atpatm1 , ... , atpatmn ) => expm <: ty>
       <and fvalbind>
derived dec    fun tyvarseq fvalbind              ==> val tyvarseq rec fvalbind
derived dec    datatype datbind withtype typbind  ==> datatype datbind' ; type typbind               "datbind' has typbind's definitions expanded"
derived dec    abstype datbind withtype typbind with dec end ==> abstype datbind' with type typbind ; dec end
(* The note of Appendix A: with typbind = tyvarseq1 tycon1 = ty1 and ... and tyvarseqn tyconn = tyn, datbind' is datbind with every
   tyseqi tyconi replaced by tyi{tyseqi/tyvarseqi}; the identifiers bound by datbind and typbind are distinct.  The mixed forms
   val tyvarseq rec fvalbind, val tyvarseq fvalbind and fun tyvarseq valbind are not source forms (the first arises in translation).
   The fvalbind form with an infixed vid is in Appendix B.  The top-level form exp ==> val it = exp is Figure 18 (Programs). *)

(* --------------------------------------------------------------------- *)
(* 2.6 and Appendix C  Fixity                                              *)
(* --------------------------------------------------------------------- *)

fixity                                            (* the initial infix status, Appendix C (Figure 24); 2.6: a directive's scope is the
                                                     ensuing text, not beyond an enclosing let or local; the default precedence is 0 *)
  infixr 5 ::
  infix  4 =
  infix  3 :=
  (* the overloaded identifiers of Figure 27 carry theirs on their `basis overloading` lines (infix 7 * / div mod; infix 6 + -;
     infix 4 < > <= >=); the Basis Library's others, outside the book (infix 6 ^; infixr 5 @; infix 4 <>; infix 3 o;
     infix 0 before), are the directives at the head of prelude.sml.  The reference parser starts from these lines and the
     basis entries, then parses the prelude, whose directives are in scope for the program (Section 2.6). *)

(* --------------------------------------------------------------------- *)
(* Appendix B  How the grammar is parsed: the notes of app2.tex:40-84 as   *)
(* declarations the reference parser reads (docs/spec.md, `parsing`), and  *)
(* the readings beyond them that give every program one tree               *)
(* (spec/notes/M6-parser.md).  The Modules part is in modules.rs.          *)
(* --------------------------------------------------------------------- *)

parsing
  (* app2.tex:44-69: "alternative forms for each phrase class are in order of decreasing precedence", and L (R) is left
     (right) association (app2.tex:70); the subclasses AtExp, AppExp and InfExp of Exp (app2.tex:17-24): a form left of
     >> takes no form right of it as an operand, which is how "2 + while ... do ..." is disallowed; andalso and orelse
     carry no L or R in Figure 20 and are read left-associative, as Rune's parser reads them (HaMLet reads them to the
     right; their derived forms make the two readings equal in meaning).  The infixed application is one form here, its
     chain resolved after parsing by the precedences and associativities of Section 2.6. *)
  precedence exp   exp atexp (L) > exp vid exp (L) >> exp : ty (L) > exp andalso exp (L) > exp orelse exp (L)
                   > exp handle match > raise exp > if exp then exp else exp > while exp do exp > case exp of match > fn match
  (* Figure 22's order: a constructed pattern, the infixed construction, the typed pattern, the layered one *)
  precedence pat   longvid atpat > pat vid pat (L) > pat : ty (L) > vid <: ty> as pat
  (* Figure 23's order (app2.tex:265-275): a type construction binds tighter than the tuple type, which binds tighter
     than the function type (R); the singleton tyseq of a construction is its operand *)
  precedence ty    tyseq longtycon (L) > ty * ... * tyn > ty -> ty (R)
  (* app2.tex:80-83: "each iterated construct (e.g. match) extends as far right as possible": in mrule < | match> the
     rule's expression does not end in a match, so the bar is the inner match's *)
  longest match
  (* dec1 <;> dec2 is associative (rules 24 and 123): the canonical tree is a list nested to the right, as Rune's parser
     builds it, the empty declaration standing alone or beside a `;` *)
  sequence dec (R)
  (* the Xseq convention of 2.8 with n = 1, ( ty ), is the parenthesised type of Figure 23 *)
  prefer ty/( ty )  over tyseq/( ty , ... , tyn )

(* --------------------------------------------------------------------- *)
(* execution  What the engine needs that the rules do not say.  Nothing   *)
(* here changes what is typeset.  Modes: the objects left of |- are       *)
(* inputs, those right of => outputs; the engine reads them off the       *)
(* position, the lines below record them.  The premise kinds that carry   *)
(* information are generator, fresh, recursive and after (PROTO-report    *)
(* section 3); function, check and lookup follow from the dataflow and    *)
(* are listed for the reader.                                              *)
(* --------------------------------------------------------------------- *)

execution
  mode C |- atexp => tau          : in in out
  mode C |- exprow => rho         : in in out
  mode C |- exp => tau            : in in out
  mode C |- match => tau          : in in out
  mode C |- mrule => tau          : in in out
  mode C |- dec => E              : in in out
  mode C |- valbind => VE         : in in out
  mode C |- typbind => TE         : in in out
  mode C |- datbind => VE, TE     : in in out out
  mode C, tau |- conbind => VE    : in in in out
  mode C |- exbind => VE          : in in out
  mode C |- atpat => (VE, tau)    : in in out out
  mode C |- patrow => (VE, rho)   : in in out out
  mode C |- pat => (VE, tau)      : in in out out
  mode C |- ty => tau             : in in out
  mode C |- tyrow => rho          : in in out
  mode E |- atexp => v/p          : in in out      (* every dynamic judgement: the state is threaded, in before and out after *)
  mode E |- exprow => r/p         : in in out
  mode E |- exp => v/p            : in in out
  mode E, v |- match => v'/p/FAIL : in in in out
  mode E, v |- mrule => v'/p/FAIL : in in in out
  mode E |- dec => E'/p           : in in out
  mode E |- valbind => VE/p       : in in out
  mode |- typbind => TE           : in out
  mode |- datbind => VE, TE       : in out out
  mode |- conbind => VE           : in out
  mode E |- exbind => VE          : in in out
  mode E, v |- atpat => VE/FAIL   : in in in out
  mode E, r |- patrow => VE/FAIL  : in in in out
  mode E, v |- pat => VE/FAIL     : in in in out

  (* generators: instantiate the bound variables with fresh unification variables; later premises solve them (reading 2.instantiate) *)
  premise  sigma > tau              generator
  premise  sigma > tau^(k) t        generator
  premise  sigma > tau' -> tau      generator
  (* recursive premises: the output occurs among the inputs (rules 17, 19, 26); the input is a skeleton, the output must agree *)
  premise  C (+) TE |- datbind => VE, TE   recursive TE by tynames   (* the skeleton is {tycon |-> (t, {})}, t fresh of arity |tyvarseq|; agree on the t *)
  premise  C + VE |- valbind => VE          recursive VE               (* the skeleton is {vid |-> (tau, #v)}, tau fresh; the output is unified with it *)
  (* fresh names: the premise is satisfied by a new name of the class (readings 99.fresh, 130.fresh); written before the premise that uses the name *)
  premise  a notin Dom(mem of s'')  fresh a
  premise  en notin ens of s        fresh en
  (* after: evaluated once the judgement premises of the rule are solved (reading 15.close) *)
  premise  VE' = Clos_{C,valbind} VE       function, after
  premise  U inter tyvars VE' = {}         check, after
  premise  tynames tau subset T of C       check, after
  premise  tynames VE subset T of C        check, after
  premise  TE maximises equality           function, after
  premise  forall (t, VE') in Ran TE, t notin (T of C)   check, after   (* the t are new by the skeleton *)
  premise  forall (t', VE'') in Ran TE', t <> t'         check, after
  (* the rest follows from the dataflow *)
  premise  U = tyvars(tyvarseq)            function
  premise  tyvarseq = alpha^(k)            function
  premise  tyseq = ty1 ... tyk             function
  premise  tyvar = alpha                   function
  premise  arity t = k                     check       (* delayed until rule 17's agreement fixes t *)
  premise  TE = {tycon |-> (theta, VE)}    function
  premise  C(longvid) = (sigma, is)        lookup      (* fails when undefined *)
  premise  C(longvid) = (tau, #e)          lookup
  premise  C(longtycon) = (theta, VE)      lookup
  premise  C(longstrid1) = E1 ... C(longstridn) = En   lookup
  premise  vid notin Dom(C) or is of C(vid) = #v   check
  premise  is <> #v                        check
  premise  vid notin Dom VE                check
  premise  Dom VE inter Dom VE' = {}       check
  premise  E(longvid) = (v, is)            lookup
  premise  E(longvid) = (vid, #c)          lookup
  premise  E(longvid) = (en, #e)           lookup
  premise  E(longtycon) = VE               lookup
  premise  E(longstrid1) = E1 ... E(longstridn) = En   lookup
  premise  s(a) = v                        lookup
  premise  s' = s + {en}                   function
  premise  APPLY(b, v) = v'/p              function
  premise  vid <> ref                      check
  premise  v = val(scon)                   check
  premise  v <> val(scon)                  check
  premise  v = (vid, v')                   function    (* a pattern on the determined value *)
  premise  v = (en, v')                    function
  premise  v = {} in Val                   function
  premise  v = {} + r in Val               function
  premise  v notin {vid} x Val             check
  premise  v notin {en} x Val              check
  premise  vid notin Dom(E) or is of E(vid) = #v   check
  premise  v <> v'                         check

  (* equations between objects are solved by first-order unification; a record type with an
     unknown remainder is a row variable (4.11 item 1, reading 4.11.records) *)
  equality Type by unification
  equality RowType by row-unification

  (* the tail-call schema (D7): in these dynamic rules the last premise is a judgement whose result (and state) is the
     conclusion's, so the engine calls it in tail position and keeps no frame for the rule unless a sibling rule needs
     the result (rule 103 for 102's FAIL, 111 for 109's); a loop then runs in bounded space (engine.sml, runTail).
     --check-spec reports the rules of that shape against the ones declared here. *)
  tail rule 93      (* let dec in exp end: the body *)
  tail rule 94      (* ( exp ) *)
  tail rule 96      (* atexp as exp *)
  tail rule 102     (* closure application: the match's result; rule 103 takes its FAIL *)
  tail rule 104     (* exp handle match: exp's value (exempt from the packet convention: a packet goes to 105, 106) *)
  tail rule 105     (* exp handle match: the handler's result *)
  tail rule 109     (* match: the first rule's result; rule 111 takes its FAIL *)
  tail rule 110     (* match: the last rule's FAIL *)
  tail rule 111     (* match: the rest of the match, v' or FAIL *)
  tail rule 112     (* match rule: the body *)
  tail rule 113     (* match rule: the pattern's FAIL *)
  tail rule 118     (* abstype: the body *)
  tail rule 120     (* local dec1 in dec2 end: dec2 *)
  tail rule 124     (* pat = exp without `and`: the pattern's VE; rule 125 takes its FAIL *)
  tail rule 139     (* ( pat ) *)
  tail rule 141     (* lab = pat <, patrow>: the component's FAIL *)
  tail rule 142     (* lab = pat without `, patrow`: the component's VE *)
  tail rule 143     (* atpat as pat *)
  tail rule 144     (* longvid atpat: the argument's VE or FAIL *)
  tail rule 146     (* longvid atpat (exception): the argument's VE or FAIL *)
  tail rule 148     (* ref atpat *)

(* --------------------------------------------------------------------- *)
(* reading  The implementation-defined choices, each named and attached to *)
(* the rule or section it decides.  The document backend prints them as   *)
(* notes beside the rule; a later layer (spec SML97.Rune) may replace one. *)
(* --------------------------------------------------------------------- *)

reading 2.instantiate "instantiation is deferred"
  sigma > tau holds for the tau that the remaining premises of the enclosing
  derivation determine; the engine instantiates the bound variables of sigma
  with fresh unification variables and lets later premises solve them.  An
  output no premise determines (rules 11, 32, 34, 38) is a fresh variable.

reading 15.close "when the closure is taken"
  Clos_{C,valbind} VE is computed once every premise of rule 15 holds, over
  the solved form of VE.  Type variables of VE still undetermined at that
  point are generalised if the binding expression is non-expansive (4.7) and
  left free otherwise; overloaded variables are not generalised.

reading 17.fresh "type names are a counter"
  t notin T of C is satisfied by the least TyName not yet used in the
  derivation; two elaborations of one datatype declaration give two names
  (generativity).  The equality attribute is settled by the fixpoint of
  "TE maximises equality" (4.9).

reading 99.fresh, 130.fresh "addresses and exception names are counters"
  as 17.fresh, over the state.

reading 101.state "a basic value of the library that reads or writes the memory does so on the state of rule 101"
  engine state
  (6.4 leaves the basic values to the implementation; 6.7's state convention
  threads the state through rule 101, whose premise APPLY(b, v) = v'/p is
  written without it.)  The Basis Library's primitives that read or write
  the memory (the state class of spec/prims.txt: the contents of a
  reference, the elements of an array) take the state the convention has
  threaded to the premise and leave the state they make, which the
  conclusion's s'' then is: APPLY runs as s'', APPLY(b, v) = v'/p, s'''.
  An array is an address holding a vector value, a byte array an address
  holding a string, so that the memory stays Addr -fin-> Val and rules 99
  and 100 are as written; the address is chosen as reading 99.fresh chooses
  them.  A pure primitive sees no state; an OS-bound one the oracle does
  not route to its host ends the run (an oracle gap, tests/spec/README.md).

reading E.default "overloading is resolved at the end of the innermost value declaration"
  engine declaration
  (Appendix E: the surrounding text is no larger than the smallest enclosing
  structure-level declaration; an implementation may require less, and the
  book names no lower bound, which Rossberg's item asks for.)  HaMLet's
  bound, which this layer takes where the book is silent: an overloaded
  identifier or constant whose class is not determined by the end of the
  innermost value declaration it occurs in (a val, fun or val rec, at any
  depth) takes the default type of its class there: int for Int, WordInt,
  RealInt and Num; real for Real; word, string and char for Word, String
  and Char; / defaults to real.  So `fun double x = x + x` fixes + at int
  when its declaration ends, and `val y = double 2.0` after it is rejected
  inside a structure or a local as at top level (the corpus's
  minor_strdec_overload_context and minor_local_overload_context, which
  HaMLet rejects); what no value declaration encloses is defaulted at the
  end of the top-level declaration.  The engine defaults the variables of
  the identifiers and constants typed inside the declaration when its
  judgement has concluded (engine.sml, solve; the bindings are on the
  trail).  The other reading, Rune's: the whole top-level declaration is
  the context, and nothing is defaulted before its end; the Rune layer
  replaces this reading by E.topdec.

reading E.scon "special constants are overloaded within their basic class"
  (Appendix E.1.)  An integer constant has a type of the class Int, a word
  constant of Word, a real constant of Real, a string constant of String and a
  character constant of Char; the type is fixed as E.default fixes identifiers,
  with the class's default; the constant must then denote a value of the type.
  The classes are the `basis overloading` section's: type(scon) is the class's
  one type where the class has one member (Int is {int} without the Basis
  Library), and an overloaded variable over the class's members where a layer
  extends it (the Basis of M7: Int with Int64 and IntInf, Real with Real32,
  String and Char with the wide ones).  The constant is checked against the
  type it takes at the end of the top-level declaration: int and word hold 63
  bits (int.width), char and string the code points up to 255 (a string or
  character constant with a code point above 255 can only be of a wide type);
  the types a layer adds say what theirs hold (reading E.classes of the Rune
  layer).

reading int.width "int and word are 63 bits wide"
  engine 63
  (2.2 leaves the range of integer constants to the implementation; the Basis
  Library's Int.precision is an implementation's.)  The integers are those of
  Rune's VM: an int is in [~2^62, 2^62 - 1], an operation whose result is
  outside the range raises Overflow, and a word is in [0, 2^63 - 1] with
  arithmetic modulo 2^63.  runespec computes them as IntInf whatever the
  width of the host's int, so that every host build gives the same answer.

reading 4.11.records "flexible records are closed at the end of the top-level declaration"
  engine topdec
  (4.11 item 1 asks the program context to determine the domain; the book
  leaves the extent of the context open, and Rossberg asks that it reach at
  least the innermost value declaration.)  A row variable left by rule 38 is
  closed when the enclosing top-level declaration has elaborated; a row still
  open then is an error ("unresolved flexible record", restriction
  4.11.flexible), since rule 87's tyvars B'' = {} must see it closed, and an
  open row is never generalised by rule 15 (`fun getX r = #x r` is rejected
  at the end of its declaration, as HaMLet rejects it; HaMLet closes a row
  sooner, at an inner value declaration whose generalisation would quantify
  a type the row holds, which this layer does not: ty.record.flex_resolved
  is accepted here and rejected by HaMLet).  The other reading, Rune's: the
  context is the whole program, and a flexible record generalised by rule 15
  is resolved by the later uses of the binding (fun getX r = #x r may then
  be applied at two record types with one label set); the Rune layer
  replaces this reading by 4.11.program (ty.record.flex_program, the
  corpus's minor_flexrecord_context).

reading 4.11.warnings "irredundancy and exhaustiveness are warnings"
  (4.11 items 2 and 3.)  The checks of restrictions 4.11.match and 4.11.valbind
  are reported and the program is still compiled and run; a value binding at
  top level is not reported.

reading 4.11.exn-syntactic "exception constructor patterns are compared by their long identifiers"
  engine syntactic
  (4.11 item 2 asks that the rules of a match be irredundant; Rossberg's
  item, reason 2: the equality of exception constructors is not syntactic,
  since they may be aliased, and the book should say that only syntactic
  equivalence is required of the check.)  Two exception constructor
  patterns are the same rule-for-rule when they are the same long
  identifier, as HaMLet compares them: after `exception F = E` the match
  `E => 1 | F => 2 | _ => 0` has no redundant rule, although rule 21 gives F
  the exception name of E and the rule over F can never be taken (the
  corpus's minor_warnings_exception_alias).  The other reading, Rune's: the
  constructors are compared by the exception they denote, so the alias is
  reported redundant; the Rune layer replaces this reading by 4.11.exn-names.

reading 126.rebind "a val rec whose pattern is a constructor does not rebind it"
  engine constructor
  (Rule 126 as written: E |- valbind => VE evaluates the valbind in E, the
  environment before the binding.)  A value identifier that is a constructor
  in E keeps that status in the patterns of the valbind, so val rec A = fn ...
  and fun A ... with A a constructor in scope match the closure against rule
  136's constant pattern and raise Bind by rule 125; rule 26 has already given
  A status v statically, so the program elaborates and fails at run time.
  HaMLet does the same.  The other reading, Rune's: the patterns of a val rec
  bind their identifiers as variables, as C + VE does in rule 26, so A is
  rebound; the Rune layer (spec/rune/rune.rs) replaces this reading with that
  form (engine variable), which the two programs
  dec.fun.clauses_astra-function-clause-constructor-shadow and
  exp.fn_astra-constructor-scope need.

reading E.negation "~ is overloaded on realint"
  (Figure 27: ~ : realint -> realint.)  ~ at type word is rejected
  ("overloaded operator not defined at type word"), the book's Figure 27 as
  printed; HaMLet does not follow the figure here (its StaticLibrary gives ~
  the scheme num -> num, tests/spec/hamlet-differential.md, the row
  ty.overload.default_wordneg).  The other reading, Rune's, HaMLet's and the
  Basis Library's (Word.~): the class of ~ extends to word, two's-complement
  negation; the Rune layer replaces the basis overloading entry
  (ty.overload.default_wordneg, the corpus's pedantic_rule187_extension).

reading 4.4.closed "the type function of a typbind or datbind is closed over its tyvarseq"
  engine tyvarseq
  (The 1990 Definition's sentence; the 1997 revision deleted it, statcor.tex,
  so the book as printed leaves a type variable free in the ty of a typbind to
  Section 4.6's implicit scoping at the enclosing value declaration, or to be
  rejected by rule 87 at top level, and `datatype t = T of 'a` is unsound at
  top level, Rossberg's Section 2.9 item.)  Rossberg's restriction, which
  HaMLet implements and this layer takes: every type variable on the right
  of a typbind or datbind occurs in its tyvarseq (restriction 4.4.closed), so
  `type t = 'a list` is rejected ("unbound type variable 'a",
  err.tyvar_unbound_type) and so is `datatype box = Box of 'a` inside a
  function that scopes 'a (HaMLet: "free type variables in datatype
  binding").  The other reading, Rune's: a variable scoped by an enclosing
  value declaration (4.6) is admitted as well, as rule 20 admits it in an
  exception binding; the Rune layer replaces this reading by 4.4.scoped
  (dec.datatype_free-tyvar, ty.tyvar.explicit_scoping).

(* --------------------------------------------------------------------- *)
(* restriction  2.9 Syntactic restrictions and 4.11 Further restrictions:  *)
(* each is a named check the engine implements beside the rules; those    *)
(* marked warning are reported without rejecting the program.             *)
(* --------------------------------------------------------------------- *)

restriction 2.9.rows "No expression row, pattern row or type-expression row may bind the same lab twice."
restriction 2.9.bindings "No valbind, typbind, datbind or exbind may bind the same identifier twice; this applies also to the value identifiers within a datbind."
restriction 2.9.tyvarseq "No tyvarseq may contain the same tyvar twice."
restriction 2.9.rec "For each value binding pat = exp within rec, exp must be of the form fn match; the fvalbind derived form obeys this."
restriction 2.9.reserved "No datbind, valbind or exbind may bind true, false, nil, :: or ref; no datbind or exbind may bind it."
restriction 2.9.real "No real constant may occur in a pattern."
restriction 2.9.scoping "In val tyvarseq valbind, a val tyvarseq' valbind' inside valbind has tyvarseq' disjoint from tyvarseq, after both are extended by the implicitly scoped type variables of 4.6."
restriction 4.11.flexible "For each record pattern with a wildcard ..., the program context must determine uniquely the domain of its row type (an explicit type constraint may be needed)."
restriction 4.11.match warning "In a match the patterns must be irredundant (each matches a value no earlier one matches); in fn match the match must also be exhaustive; inherited by the derived forms, so each atpat of a one-clause fvalbind must be exhaustive by itself."
restriction 4.11.valbind warning "For each value binding pat = exp the compiler reports a pat that is not exhaustive, except as a component of a top-level val declaration."
restriction 4.4.closed "Any tyvar occurring on the right side of a typbind or datbind of the form tyvarseq tycon = ... must occur in tyvarseq."
  (* The 1990 Definition required type functions to be closed; the 1997 revision deleted the sentence (statcor.tex, Section 4.4,
     a \deletion), so by the book `type t = 'a list` elaborates with 'a free in the type function.  Rossberg's Section 2.9 item
     restores it in the form of 3.5 item 4, which HaMLet checks and this layer takes (reading 4.4.closed; fromast.sml and
     specparse.sml, checkClosed); the Rune layer's reading 4.4.scoped admits a type variable scoped by an enclosing value
     declaration (4.6) as well, Rune's form. *)

(* --------------------------------------------------------------------- *)
(* basis  The initial bases, Appendices C and D, and the overloading of   *)
(* Appendix E (Figure 27).  Type-constructor identifiers stand also for   *)
(* the type names bound to them; ty1 * ty2 abbreviates {1 |-> ty1,        *)
(* 2 |-> ty2}.  The engine builds B0, the state and the overloading       *)
(* classes from these lines at load time (src/spec/basis.sml, build); an   *)
(* entry it cannot build is a loader warning.  A layer adds entries.      *)
(* --------------------------------------------------------------------- *)

basis static                                      (* Appendix C: B0 = T0, F0, G0, E0; E0 = (SE0, TE0, VE0) *)
  tyname bool   : 0 equality
  tyname int    : 0 equality
  tyname real   : 0
  tyname string : 0 equality
  tyname char   : 0 equality
  tyname word   : 0 equality
  tyname list   : 1 equality
  tyname ref    : 1 equality
  tyname exn    : 0
  T0  = {bool, int, real, string, char, word, list, ref, exn}
  F0  = {}
  G0  = {}
  SE0 = {}
  TE0 unit   |-> (Lambda (). {}, {})                                          (* Figure 23 *)
  TE0 bool   |-> (bool, {true |-> (bool, #c), false |-> (bool, #c)})
  TE0 int    |-> (int, {})
  TE0 word   |-> (word, {})
  TE0 real   |-> (real, {})
  TE0 string |-> (string, {})
  TE0 char   |-> (char, {})
  TE0 list   |-> (list, {nil |-> (forall 'a. 'a list, #c), :: |-> (forall 'a. 'a * 'a list -> 'a list, #c)})
  TE0 ref    |-> (ref, {ref |-> (forall 'a. 'a -> 'a ref, #c)})
  TE0 exn    |-> (exn, {})
  VE0 ref    |-> (forall 'a. 'a -> 'a ref, #c)                               (* Figure 24, nonfix *)
  VE0 nil    |-> (forall 'a. 'a list, #c)
  VE0 true   |-> (bool, #c)
  VE0 false  |-> (bool, #c)
  VE0 Match  |-> (exn, #e)
  VE0 Bind   |-> (exn, #e)
  VE0 ::     |-> (forall 'a. 'a * 'a list -> 'a list, #c)      infixr 5       (* Figure 24, infix *)
  VE0 =      |-> (forall ''a. ''a * ''a -> bool, #v)           infix 4
  VE0 :=     |-> (forall 'a. 'a ref * 'a -> {}, #v)            infix 3

(* The part of the Basis Library's top-level environment that spec/sml97/prelude.sml assumes before it declares anything:
   the datatypes option and order and the exceptions of General, which the primitives of basis.sml return and raise
   (an exception name bound here is found by its vid).  Not the book's B0; M7 moves these to the Basis layer. *)
basis static
  tyname option : 1 equality
  tyname order  : 0 equality
  TE0 option |-> (option, {NONE |-> (forall 'a. 'a option, #c), SOME |-> (forall 'a. 'a -> 'a option, #c)})
  TE0 order  |-> (order, {LESS |-> (order, #c), EQUAL |-> (order, #c), GREATER |-> (order, #c)})
  VE0 NONE    |-> (forall 'a. 'a option, #c)
  VE0 SOME    |-> (forall 'a. 'a -> 'a option, #c)
  VE0 LESS    |-> (order, #c)
  VE0 EQUAL   |-> (order, #c)
  VE0 GREATER |-> (order, #c)
  VE0 Div       |-> (exn, #e)
  VE0 Overflow  |-> (exn, #e)
  VE0 Empty     |-> (exn, #e)
  VE0 Subscript |-> (exn, #e)
  VE0 Size      |-> (exn, #e)
  VE0 Chr       |-> (exn, #e)
  VE0 Domain    |-> (exn, #e)
  VE0 Option    |-> (exn, #e)
  VE0 Span      |-> (exn, #e)
  VE0 Fail      |-> (string -> exn, #e)

basis dynamic                                     (* Appendix D: B0 = F0, G0, E0; E0 = (SE0, TE0, VE0) *)
  F0  = {}
  G0  = {}
  SE0 = {}
  VE0 =      |-> (=, #v)
  VE0 :=     |-> (:=, #v)
  VE0 Match  |-> (Match, #e)
  VE0 Bind   |-> (Bind, #e)
  VE0 true   |-> (true, #c)
  VE0 false  |-> (false, #c)
  VE0 nil    |-> (nil, #c)
  VE0 ::     |-> (::, #c)
  VE0 ref    |-> (ref, #c)
  TE0 unit   |-> {}                                                           (* Figure 25 *)
  TE0 bool   |-> {true |-> (true, #c), false |-> (false, #c)}
  TE0 int    |-> {}
  TE0 word   |-> {}
  TE0 real   |-> {}
  TE0 string |-> {}
  TE0 char   |-> {}
  TE0 list   |-> {nil |-> (nil, #c), :: |-> (::, #c)}
  TE0 ref    |-> {ref |-> (ref, #c)}
  TE0 exn    |-> {}
  BasVal = {=}                                                                (* 6.4 *)
  BasExc = {Match, Bind}                                                      (* 6.5 *)
  s0 = ({}, {Match, Bind})                                                    (* the initial state: no addresses; the basic exception names used *)
  APPLY(=, {1 |-> v1, 2 |-> v2}) = true     if v1 and v2 are identical values
  APPLY(=, {1 |-> v1, 2 |-> v2}) = false    otherwise

(* The Basis Library's part, as above: option, order and General's exceptions, as the prelude assumes them. *)
basis dynamic
  VE0 NONE    |-> (NONE, #c)
  VE0 SOME    |-> (SOME, #c)
  VE0 LESS    |-> (LESS, #c)
  VE0 EQUAL   |-> (EQUAL, #c)
  VE0 GREATER |-> (GREATER, #c)
  VE0 Div       |-> (Div, #e)
  VE0 Overflow  |-> (Overflow, #e)
  VE0 Empty     |-> (Empty, #e)
  VE0 Subscript |-> (Subscript, #e)
  VE0 Size      |-> (Size, #e)
  VE0 Chr       |-> (Chr, #e)
  VE0 Domain    |-> (Domain, #e)
  VE0 Option    |-> (Option, #e)
  VE0 Span      |-> (Span, #e)
  VE0 Fail      |-> (Fail, #e)
  TE0 option |-> {NONE |-> (NONE, #c), SOME |-> (SOME, #c)}
  TE0 order  |-> {LESS |-> (LESS, #c), EQUAL |-> (EQUAL, #c), GREATER |-> (GREATER, #c)}

basis overloading                                 (* Appendix E: the overloading classes and Figure 27, the overloaded identifiers *)
  class Int     >= {int}                          (* basic classes; a library may add type names *)
  class Real    >= {real}
  class Word    >= {word}
  class String  >= {string}
  class Char    >= {char}
  class WordInt = Word union Int                  (* composite classes *)
  class RealInt = Real union Int
  class Num     = Word union Real union Int
  class NumTxt  = Word union Real union Int union String union Char
  default Int int   Real real   Word word   String string   Char char         (* E.1; E.2: / defaults to real, the others to the int member *)
  VE0 abs    |-> realint -> realint                                           (* Figure 27, nonfix; one type name throughout a type *)
  VE0 ~      |-> realint -> realint
  VE0 div    |-> wordint * wordint -> wordint    infix 7                      (* Figure 27, infix *)
  VE0 mod    |-> wordint * wordint -> wordint    infix 7
  VE0 *      |-> num * num -> num                infix 7
  VE0 /      |-> real * real -> real             infix 7
  VE0 +      |-> num * num -> num                infix 6
  VE0 -      |-> num * num -> num                infix 6
  VE0 <      |-> numtxt * numtxt -> bool         infix 4                      (* the figure prints the result as numtxt; it is bool *)
  VE0 >      |-> numtxt * numtxt -> bool         infix 4
  VE0 <=     |-> numtxt * numtxt -> bool         infix 4
  VE0 >=     |-> numtxt * numtxt -> bool         infix 4
  (* the APPLY cases of the overloaded identifiers; their dynamic semantics is the Basis Library's, not the book's *)
  APPLY(abs, v) = |v|
  APPLY(~, v) = -v
  APPLY(div, {1 |-> v1, 2 |-> v2}) = the quotient rounding towards negative infinity, or [Div] if v2 = 0
  APPLY(mod, {1 |-> v1, 2 |-> v2}) = the remainder with the sign of v2, or [Div] if v2 = 0
  APPLY( *, {1 |-> v1, 2 |-> v2}) = v1 * v2                                 (* the space keeps the asterisk from opening a comment *)
  APPLY(/, {1 |-> v1, 2 |-> v2}) = v1 / v2
  APPLY(+, {1 |-> v1, 2 |-> v2}) = v1 + v2
  APPLY(-, {1 |-> v1, 2 |-> v2}) = v1 - v2
  APPLY(<, {1 |-> v1, 2 |-> v2}) = true if v1 < v2, false otherwise
  APPLY(>, {1 |-> v1, 2 |-> v2}) = true if v1 > v2, false otherwise
  APPLY(<=, {1 |-> v1, 2 |-> v2}) = true if v1 <= v2, false otherwise
  APPLY(>=, {1 |-> v1, 2 |-> v2}) = true if v1 >= v2, false otherwise

(* ===================================================================== *)
(* Census (printed by `bin/runespec spec/sml97/core.rs --check-spec`)   *)
(*   rules: static 1-49 (49), dynamic 90-149 (60): 109 rule texts, each    *)
(*     number once; option expansion gives the instances the loader       *)
(*     reports (two per <...>, four per <...> with <<...>>).               *)
(*   judgements: 16 static (4.10), 14 dynamic (6.7).                      *)
(*   grammar: 11 + 5 phrase classes of Figures 3-4 plus tyseq, tyvarseq.  *)
(*   defines: 34, of which builtin 13: type(scon), val(scon), Dom/Ran,    *)
(*     tynames/tyvars, projections, the attributes of t and alpha,        *)
(*     substitution, scoped (4.6), Abs, APPLY, Match/Bind, exn, reduced   *)
(*     (6.1).                                                              *)
(*   conventions 2 (state, packets; rule 104 exempt); readings 11;        *)
(*   restrictions 11 (2 warnings); 21 tail rules; derived forms 20;      *)
(*   fixity 3.                                                            *)
(*   basis: 93 entries of the book: static 9 type names, T0 F0 G0 SE0,     *)
(*     10 TE0, 9 VE0; dynamic F0 G0 SE0, 9 VE0, 10 TE0, BasVal, BasExc,  *)
(*     s0, 2 APPLY cases; overloading 9 classes, the defaults, 12 VE0,    *)
(*     12 APPLY cases; and 36 of the Basis Library's part the prelude     *)
(*     assumes (option, order, General's exceptions): 129 in all.          *)
(*   premises over the 142 instances: 225 (149 judgement, 3 recursive,    *)
(*     1 family, 3 generator, 3 fresh, 10 after, 2 iterated families).    *)
(* ===================================================================== *)
