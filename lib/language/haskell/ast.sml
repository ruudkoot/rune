(* Implements: HS_AST *)
structure HsAst :> HS_AST =
struct
  type tok = {trivia : HsToken.trivium list, start : int, stop : int}
  type ann = {span : HsSource.span, toks : tok list}
  val noAnn : ann = {span = HsSource.noSpan, toks = []}

  type qname = {qual : string, name : string}
  datatype name = Name of ann * qname

  datatype lit_ =
      LInt of IntInf.int * string
    | LFloat of string
    | LChar of int * string
    | LString of int list * string
  datatype lit = Lit of ann * lit_

  datatype qop = VarOp of name | ConOp of name

  datatype kind = K of ann * kind_
  and kind_ =
      KStar
    | KFun of kind * kind
    | KParen of kind
    | KCon of name

  datatype ty = T of ann * ty_
  and ty_ =
      TVar of name
    | TCon of name
    | TApp of ty * ty
    | TFun of ty * ty
    | TList of ty
    | TTuple of ty list
    | TParen of ty
    | TSig of ty * kind
    | TForall of name list * ty option * ty
    | TSeq of tyitem list
  and tyitem = TA of ty | TO of qop

  datatype binder =
      Bare of name
    | Kinded of ann * name * kind

  datatype pat = P of ann * pat_
  and pat_ =
      PVar of name
    | PWild
    | PLit of lit
    | PNegLit of lit
    | PCon of name * pat list
    | PRec of name * (name * pat) list
    | PTuple of pat list
    | PList of pat list
    | PParen of pat
    | PAs of name * pat
    | PLazy of pat
    | PBang of pat
    | PNPlusK of name * lit
    | PSeq of patitem list
    | PJux of pat list
    | PPun
    | PRecWild
    | PSig of pat * ty
    | PView of exp * pat
    | POr of pat list
  and patitem = PA of pat | PO of qop

  and exp = E of ann * exp_
  and exp_ =
      EVar of name
    | ECon of name
    | ELit of lit
    | EApp of exp * exp
    | ESeq of expitem list
    | ELam of pat list * exp
    | ELet of decl list * exp
    | EIf of exp * exp * exp
    | ECase of exp * alt list
    | EDo of stmt list
    | ETuple of exp list
    | EParen of exp
    | EList of exp list
    | EEnum of exp * exp option * exp option
    | EComp of exp * stmt list
    | ELeftSec of exp * qop
    | ERightSec of qop * exp
    | ERecCon of name * (name * exp) list
    | ERecUpd of exp * (name * exp) list
    | ESig of exp * ty option * ty
    | ELamCase of alt list
    | ELamCases of alt list
    | ETupleSec of exp option list
    | EParComp of exp * stmt list list
    | EPostfixSec of exp * qop
    | EPrefixNeg of exp
    | EPun
    | ERecWild
    | ETyApp of exp * ty option
    | EMultiIf of guard list
    | EQualDo of string * stmt list
  and expitem = EA of exp | EO of qop | ENeg
  and stmt = S of ann * stmt_
  and stmt_ =
      SBind of pat * exp
    | SLet of decl list
    | SExp of exp
  and alt = Alt of ann * pat * rhs
  and rhs = Rhs of ann * rhs_
  and rhs_ =
      Plain of exp * decl list option
    | Guarded of guard list * decl list option
  and guard = Guard of ann * stmt list * exp
  and funlhs = F of ann * funlhs_
  and funlhs_ =
      FPrefix of name * pat list
    | FInfix of pat * qop * pat
    | FParen of funlhs * pat list
  and decl = D of ann * decl_
  and decl_ =
      DSig of name list * ty option * ty
    | DDefaultSig of name list * ty option * ty
    | DFixity of fixity * lit option * qop list
    | DFun of funlhs * rhs
    | DPat of pat * rhs
    | DType of name * binder list * ty
    | DKindSig of name list * kind
    | DData of ty option * name * binder list * constr list * deriv list
    | DNewtype of ty option * name * binder list * constr * deriv list
    | DClass of ty option * name * (binder list * fundep list) * decl list option
    | DInstance of overlap option * ty option * name * ty list * decl list option
    | DDefault of ty list
    | DForeign of {export : bool, callconv : name, safety : name option, entity : lit option, var : name, ty : ty}
    | DDeriving of strategy option * ty option * name * ty list * ty
  and fixity = Infix | Infixl | Infixr
  and overlap = Overlappable | Overlapping | Overlaps | Incoherent
  and fundep = FunDep of name list * name list
  and constr = C of ann * constr_
  and constr_ =
      CPlain of name * (strictness * ty) list
    | CInfix of (strictness * ty) * name * (strictness * ty)
    | CRec of name * field list
    | CEx of name list * ty option * constr
  and field = Field of ann * name list * strictness * ty
  and strictness = Strict | Lazy | Unmarked
  and strategy = Stock | Newtype | Anyclass | Via of ty
  and deriv = Deriv of ann * strategy option * bool * (name * ty list) list

  datatype entity = Ent of ann * entity_
  and entity_ =
      EntVar of name
    | EntType of name * sub option
    | EntModule of name
  and sub = SubAll | SubList of name list

  datatype import = Import of ann * {qualified : bool, module : name, as_ : name option, hiding : bool,
                                     spec : entity list option}

  datatype module = Module of ann * {name : name option, exports : entity list option,
                                     imports : import list, decls : decl list}

  fun qname (qual, name) = {qual = qual, name = name}

  fun nameText ({qual, name} : qname) = if qual = "" then name else qual ^ "." ^ name

  fun isSpecial ({name, ...} : qname) =
    name = "()" orelse name = "[]" orelse name = "(->)" orelse String.isPrefix "(," name

  fun isSymbolic (q as {name, ...} : qname) =
    size name > 0 andalso not (isSpecial q) andalso
    (let val c = String.sub (name, 0)
     in
       if Char.ord c < 128 then not (Char.isAlpha c orelse c = #"_")
       else
         case Utf8.decode (name, 0) of
           SOME (cp, _) => HsChar.isSymbol cp
         | NONE => false
     end)

  fun spanOfExp (E ({span, ...}, _)) = span
  fun spanOfPat (P ({span, ...}, _)) = span
  fun spanOfTy (T ({span, ...}, _)) = span
  fun spanOfDecl (D ({span, ...}, _)) = span

  fun binderName (Bare n) = n
    | binderName (Kinded (_, n, _)) = n
  fun binderKind (Bare _) = NONE
    | binderKind (Kinded (_, _, k)) = SOME k
end
