(* The abstract syntax of Haskell 98, the Report's chapter 10, before
   names and fixity are resolved (the haskell98 roadmap's D28).

   It keeps what the source says: a span on every node, parentheses as
   nodes, operators in flat sequences with negation as an item (fixity is
   resolved after names, D29), literals and contexts as written. Every
   node also has an annotation that holds its own tokens, those of the
   source that are not in a node below it, each with the trivia before
   it: comments, pragmas, white space, and the braces and semicolons of
   layout, written or not. From the annotations `HsPrint.exact` prints a
   module as its file, byte for byte. A node that a tool makes has
   `noAnn`, and is printed as `HsPrint.explicit` prints it.

   Patterns are read relaxed and checked after, so a sequence of patterns
   with operators, `PSeq`, holds constructor operators only, and `PJux`
   never leaves the parser but as the patterns of a `\cases` alternative.
   The forms of the extensions a module asks for (the haskell2010
   roadmap's M19) are nodes of their own, which the renamer rewrites to
   the Report's forms (HsRename): no stage after it sees them. Those
   that carry a type for the checker (M24's `forall`, a pattern's
   signature, a type argument) stay, and every stage reads them.

   Area: Compiler and languages *)
signature HS_AST =
sig
  (* A token of the source as a node owns it: the bytes it covers, none
     for one of layout's, and the trivia before it. *)
  type tok = {trivia : HsToken.trivium list, start : int, stop : int}

  (* A node's annotation: its span, and its own tokens in the order of the
     source. *)
  type ann = {span : HsSource.span, toks : tok list}

  (* The annotation of a node that no source gave, and of every node of a
     tree read with annotations off. *)
  val noAnn : ann

  (* A name as written: its qualifier, `""` for none, and the name. The
     special constructors are names too: `()`, `[]`, `(,)`, `(,,)` and on,
     `(->)`, and `:`. *)
  type qname = {qual : string, name : string}

  (* An identifier or an operator of the source, with its annotation,
     whose tokens are the parentheses or backquotes around it, if any,
     and the name. *)
  datatype name = Name of ann * qname

  (* A literal: its value, and its text as written. *)
  datatype lit_ =
      LInt of IntInf.int * string    (* an integer *)
    | LFloat of string               (* a floating-point literal, whose value is a rational *)
    | LChar of int * string          (* a character, by its code point *)
    | LString of int list * string   (* a string, by its code points *)
  (* A literal of the source. *)
  datatype lit = Lit of ann * lit_

  (* An operator where an operator goes: a variable's, `+` or `` `div` ``,
     or a constructor's, `:+` or `` `Cons` ``. *)
  datatype qop = VarOp of name | ConOp of name

  (* A kind, written in a binder's signature or a type's under
     KindSignatures, or a type's own under StandaloneKindSignatures. *)
  datatype kind = K of ann * kind_
  (* The forms of a kind: `*` under StarIsType, `k1 -> k2`, `(k)`, and a
     name.

     The renamer makes a name `KStar` where it is Data.Kind's `Type` and
     refuses it otherwise: no stage after it sees one. *)
  and kind_ =
      KStar
    | KFun of kind * kind
    | KParen of kind
    | KCon of name

  (* A type, a context among them, as written. *)
  datatype ty = T of ann * ty_
  (* The forms of a type. *)
  and ty_ =
      TVar of name                   (* a type variable *)
    | TCon of name                   (* a type constructor, `()`, `[]`, `(->)` and the tuples' among them *)
    | TApp of ty * ty                (* an application *)
    | TFun of ty * ty                (* `t1 -> t2` *)
    | TList of ty                    (* `[t]` *)
    | TTuple of ty list              (* `(t1, ..., tn)` *)
    | TParen of ty                   (* `(t)` *)
    | TSig of ty * kind              (* `(t :: k)` under KindSignatures: `t`, of the kind `k` *)
    | TForall of name list * ty option * ty
                                     (* `forall a b. context => t`, heading a signature's type (ExplicitForAll); a
                                        signature that has one is `DSig (vs, NONE, T (_, TForall _))` *)
    | TSeq of tyitem list            (* operands and operators before fixity (TypeOperators), which HsFixity makes
                                        applications of the operators: no stage after it sees one *)
  (* An item of a sequence of types: an operand, or an operator, a
     constructor's (`ConOp`: a symbol, `+` or `:+:`, or `` `T` ``) or a type
     variable's (`VarOp`: `` `a` ``). *)
  and tyitem = TA of ty | TO of qop

  (* A type variable a declaration's head binds: `a`, or under
     KindSignatures `(a :: k)`, its parentheses and `::` the annotation's
     tokens. *)
  datatype binder =
      Bare of name
    | Kinded of ann * name * kind

  (* A pattern. *)
  datatype pat = P of ann * pat_
  (* The forms of a pattern. *)
  and pat_ =
      PVar of name                   (* a variable *)
    | PWild                          (* `_` *)
    | PLit of lit                    (* a literal *)
    | PNegLit of lit                 (* `-` and a numeric literal *)
    | PCon of name * pat list        (* a constructor and its arguments *)
    | PRec of name * (name * pat) list (* `C {f1 = p1, ...}` *)
    | PTuple of pat list             (* `(p1, ..., pn)` *)
    | PList of pat list              (* `[p1, ..., pn]` *)
    | PParen of pat                  (* `(p)` *)
    | PAs of name * pat              (* `x@p` *)
    | PLazy of pat                   (* `~p` *)
    | PBang of pat                   (* `!p`, which forces its value before matching `p` (BangPatterns) *)
    | PNPlusK of name * lit          (* `n+k` *)
    | PSeq of patitem list           (* operands and constructor operators, before fixity *)
    | PJux of pat list               (* juxtaposed patterns: the parser's, and a `\cases` alternative's *)
    | PPun                           (* a punned field's pattern, `f` of `C {f}`: the variable `f` (NamedFieldPuns) *)
    | PRecWild                       (* the last field of `C {f1 = p1, ..}`, named `..`: each field not named the
                                        variable of its name (RecordWildCards) *)
    | PSig of pat * ty               (* `p :: t`, in parentheses or before `<-` (ScopedTypeVariables) *)
    | PView of exp * pat             (* `e -> p`, in parentheses, a tuple's, a list's or a field's: e applied to
                                        the value, its result matched against p (ViewPatterns) *)
    | POr of pat list                (* `(p1; ...; pn)`, its parentheses its own: the first that matches, none
                                        binding a variable (OrPatterns) *)
  (* An item of a sequence of patterns. *)
  and patitem = PA of pat | PO of qop

  (* An expression. *)
  and exp = E of ann * exp_
  (* The forms of an expression. *)
  and exp_ =
      EVar of name                   (* a variable, `(+)` among them *)
    | ECon of name                   (* a constructor, `()` and `[]` among them *)
    | ELit of lit                    (* a literal *)
    | EApp of exp * exp              (* an application *)
    | ESeq of expitem list           (* operands, operators and negations, before fixity *)
    | ELam of pat list * exp         (* `\p1 ... pn -> e` *)
    | ELet of decl list * exp        (* `let ds in e` *)
    | EIf of exp * exp * exp         (* `if e1 then e2 else e3` *)
    | ECase of exp * alt list        (* `case e of alts` *)
    | EDo of stmt list               (* `do stmts` *)
    | ETuple of exp list             (* `(e1, ..., en)` *)
    | EParen of exp                  (* `(e)` *)
    | EList of exp list              (* `[e1, ..., en]` *)
    | EEnum of exp * exp option * exp option (* `[e1, e2 .. e3]` and its shorter forms *)
    | EComp of exp * stmt list       (* `[e | quals]` *)
    | ELeftSec of exp * qop          (* `(e op)` *)
    | ERightSec of qop * exp         (* `(op e)` *)
    | ERecCon of name * (name * exp) list (* `C {f1 = e1, ...}` *)
    | ERecUpd of exp * (name * exp) list (* `e {f1 = e1, ...}` *)
    | ESig of exp * ty option * ty   (* `e :: context => t` *)
    | ELamCase of alt list           (* `\case alts` (LambdaCase) *)
    | ELamCases of alt list          (* `\cases alts`, each alternative's patterns a `PJux` (LambdaCase) *)
    | ETupleSec of exp option list   (* `(e1, , e3)`, a missing component `NONE` (TupleSections) *)
    | EParComp of exp * stmt list list (* `[e | quals1 | quals2 ...]` (ParallelListComp) *)
    | EPostfixSec of exp * qop       (* `(e op)` that means `op e` (PostfixOperators) *)
    | EPrefixNeg of exp              (* `-e` of an `aexp`, tighter than any operator (LexicalNegation) *)
    | EPun                           (* a punned field's value, `f` of `C {f}`: the variable `f` (NamedFieldPuns) *)
    | ERecWild                       (* the last field of `C {f1 = e1, ..}`, named `..`: each field not named the
                                        variable of its name bound there (RecordWildCards) *)
    | ETyApp of exp * ty option      (* `e @t`, a type argument, `NONE` for `@_` (TypeApplications) *)
    | EMultiIf of guard list         (* `if | g1 -> e1 | g2 -> e2`, each guard's arrow `->` (MultiWayIf) *)
    | EQualDo of string * stmt list  (* `M.do stmts`, the qualifier as written (QualifiedDo) *)
  (* An item of a sequence: an operand, an operator, or `-` as negation. *)
  and expitem = EA of exp | EO of qop | ENeg
  (* A statement of `do`, or a qualifier of a comprehension. *)
  and stmt = S of ann * stmt_
  (* The forms of a statement. *)
  and stmt_ =
      SBind of pat * exp             (* `p <- e` *)
    | SLet of decl list              (* `let ds` *)
    | SExp of exp                    (* `e` *)
  (* An alternative of `case`: `p rhs`, where the right-hand side's
     arrow is `->`. *)
  and alt = Alt of ann * pat * rhs
  (* A right-hand side: an expression or guards, with a `where`. *)
  and rhs = Rhs of ann * rhs_
  (* The forms of a right-hand side. *)
  and rhs_ =
      Plain of exp * decl list option (* `= e where ds` *)
    | Guarded of guard list * decl list option (* `| g1 = e1 ... where ds` *)
  (* A guard and its expression: `| g = e`, the guard its qualifiers,
     Haskell 2010's pattern guards (3.13): a boolean guard, Haskell 98's
     only one, is a single `SExp`. *)
  and guard = Guard of ann * stmt list * exp
  (* The left-hand side of a function's equation. *)
  and funlhs = F of ann * funlhs_
  (* The forms of a left-hand side. *)
  and funlhs_ =
      FPrefix of name * pat list     (* `f p1 ... pn` *)
    | FInfix of pat * qop * pat      (* `p1 op p2` *)
    | FParen of funlhs * pat list    (* `(lhs) p1 ... pn` *)
  (* A declaration. *)
  and decl = D of ann * decl_
  (* The forms of a declaration. *)
  and decl_ =
      DSig of name list * ty option * ty (* `v1, ..., vn :: context => t` *)
    | DDefaultSig of name list * ty option * ty (* `default v :: context => t` in a class (DefaultSignatures) *)
    | DFixity of fixity * lit option * qop list (* `infixl 6 +, -` *)
    | DFun of funlhs * rhs           (* an equation of a function *)
    | DPat of pat * rhs              (* a pattern binding, a variable's among them *)
    | DType of name * binder list * ty (* `type T a = t` *)
    | DKindSig of name list * kind   (* `type T1, ..., Tn :: k`, the kinds of types of the module
                                        (StandaloneKindSignatures) *)
    | DData of ty option * name * binder list * constr list * deriv list (* `data`, with its deriving clauses *)
    | DNewtype of ty option * name * binder list * constr * deriv list (* `newtype`, with its deriving clauses *)
    | DClass of ty option * name * (binder list * fundep list) * decl list option
                                     (* `class context => C a where ds`; `C a b` under MultiParamTypeClasses,
                                        and `C a b | a -> b` under FunctionalDependencies *)
    | DInstance of overlap option * ty option * name * ty list * decl list option
                                     (* `instance context => C t where ds`; `C t u` under MultiParamTypeClasses,
                                        and a pragma of overlap after `instance` *)
    | DDefault of ty list            (* `default (t1, ..., tn)` *)
    | DForeign of {export : bool, callconv : name, safety : name option, entity : lit option, var : name, ty : ty}
                                     (* Haskell 2010's `foreign import callconv [safety] [entity] var :: ftype` and
                                        `foreign export callconv [entity] var :: ftype` (8.4): the calling convention
                                        and the safety as written, the entity a string *)
    | DDeriving of strategy option * ty option * name * ty list * ty
                                     (* `deriving [strategy] instance context => C t` (StandaloneDeriving); `C u t`
                                        under MultiParamTypeClasses, the class's arguments before the type's *)

  (* The associativity of a fixity declaration. *)
  and fixity = Infix | Infixl | Infixr
  (* The pragma of an instance that may overlap another: `{-# OVERLAPPABLE #-}`
     and the rest, GHC's. *)
  and overlap = Overlappable | Overlapping | Overlaps | Incoherent
  (* A functional dependency of a class: `a1 ... ak -> b1 ... bm`, the
     parameters that determine and those they determine. *)
  and fundep = FunDep of name list * name list
  (* A constructor of `data` or `newtype`. *)
  and constr = C of ann * constr_
  (* The forms of a constructor. *)
  and constr_ =
      CPlain of name * (strictness * ty) list (* `K t1 ... tn`, each argument with its mark *)
    | CInfix of (strictness * ty) * name * (strictness * ty) (* `t1 :+ t2` *)
    | CRec of name * field list      (* `K {f1, f2 :: t, ...}` *)
    | CEx of name list * ty option * constr (* M25: `forall a ... . context => K t ...`, existential *)
  (* The fields of a record constructor that one type has. *)
  and field = Field of ann * name list * strictness * ty
  (* How a constructor's field is marked: `!t`, strict; `~t`, lazy; or
     neither.

     Only StrictData allows `~t`. A field marked neither is lazy, and strict
     under StrictData, as the renamer makes it (HsRename). *)
  and strictness = Strict | Lazy | Unmarked
  (* How a `deriving` clause or declaration derives (DerivingStrategies).

     By the Report's scheme and DeriveFunctor's (`stock`), as an instance
     of no method of its own (`anyclass`), through the newtype's
     representation (`newtype`), or as another type's instance of the same
     representation (`via t`, DerivingVia). *)
  and strategy = Stock | Newtype | Anyclass | Via of ty
  (* A `deriving` clause: its strategy, if it names one, whether its
     classes are in parentheses, and them.

     Each class comes with the arguments it is given before the type's
     (`deriving (C u)`, MultiParamTypeClasses). *)
  and deriv = Deriv of ann * strategy option * bool * (name * ty list) list

  (* What an export or an import names. *)
  datatype entity = Ent of ann * entity_
  (* The forms of an entity. *)
  and entity_ =
      EntVar of name                 (* a variable *)
    | EntType of name * sub option   (* a type or a class, with its constructors, fields or methods *)
    | EntModule of name              (* `module M`, in an export list *)
  (* The constructors or methods an entity names: `(..)`, or a list. *)
  and sub = SubAll | SubList of name list

  (* An import declaration. *)
  datatype import = Import of ann * {qualified : bool, module : name, as_ : name option, hiding : bool,
                                     spec : entity list option}

  (* A module: its header, if any, its imports and its declarations. The
     annotation's last token covers no byte and holds the trivia at the end
     of the file. *)
  datatype module = Module of ann * {name : name option, exports : entity list option,
                                     imports : import list, decls : decl list}

  (* `qname (qual, name)` is the name `name` qualified by `qual`, `""` for
     none. *)
  val qname : string * string -> qname

  (* `nameText q` is the name as the source writes it in a variable's
     place, qualified: M.x for `x` of `M`, or `+`. *)
  val nameText : qname -> string

  (* `isSymbolic q` is whether the name of `q` is an operator's rather
     than an identifier's: its first character is a symbol or `:`.

     The special constructors but `:` are not. *)
  val isSymbolic : qname -> bool

  (* `isSpecial q` is whether `q` is one of the special constructors that
     are written with brackets: `()`, `[]`, the tuples', `(->)`. *)
  val isSpecial : qname -> bool

  (* `spanOfExp e`, `spanOfPat p`, `spanOfTy t` and `spanOfDecl d` are the
     spans of the nodes. *)
  val spanOfExp : exp -> HsSource.span
  val spanOfPat : pat -> HsSource.span
  val spanOfTy : ty -> HsSource.span
  val spanOfDecl : decl -> HsSource.span

  (* `binderName b` is the type variable the binder `b` binds, bare or
     with its kind. *)
  val binderName : binder -> name

  (* `binderKind b` is the kind the binder `b` writes, `SOME k` for
     `(a :: k)`, and `NONE` for a bare `a`. *)
  val binderKind : binder -> kind option
end
