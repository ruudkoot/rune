(* The language as it is, and the walks that everything over it uses.

   Implements: BOX *)
structure Box : BOX =
struct
  datatype kind = Star | Arrow of kind * kind

  datatype ty =
      TVar of int
    | TBound of int
    | TCon of string
    | TApp of ty * ty
    | TArrow of ty * ty
    | TForall of kind * ty
    | TLazy of ty
    | TBox
    | TAny

  type binder = {var : int, name : string, ty : ty}
  type ty_binder = {var : int, name : string, kind : kind}
  datatype param = TypeParam of ty_binder | ValueParam of binder

  datatype literal = Number of IntInf.int | Real of Word64.word | Text of string

  type 'exp branch = {con : string, binders : binder list, body : 'exp}
  type 'exp function = {var : int, name : string, params : param list, result : ty, body : 'exp}

  datatype exp =
      Var of int
    | Const of string
    | Literal of literal * ty
    | Box
    | Fn of {params : param list, result : ty, body : exp}
    | App of exp * arg list
    | Let of {binder : binder, value : exp, body : exp}
    | Con of {con : string, types : ty list, fields : exp list}
    | Match of {subject : exp, result : ty, branches : exp branch list, default : exp option}
    | Field of {con : string, index : int, subject : exp}
    | Fix of {functions : exp function list, body : exp}
    | Cofix of {functions : exp function list, body : exp}
    | Array of {ty : ty, elements : exp list, default : exp option}
    | Delay of exp
    | Force of exp
    | Cast of {from : ty, to : ty, deep : bool, subject : exp}
    | Unreachable of ty
  and arg = TypeArg of ty | ValueArg of exp

  datatype slot = Value | Type | Erased

  datatype view =
      Natural
    | Integer
    | Positive
    | BinaryNatural
    | BinaryInteger
    | Truth of int
    | Fixed of {bits : int, signed : bool}
    | Float
    | String
    | Vector

  type constructor = {name : string, mask : slot list, fields : ty list}

  datatype decl =
      Data of
        {name : string, params : kind list, mask : slot list, coinductive : bool, view : view option,
         constructors : constructor list}
    | Alias of {name : string, params : kind list, body : ty}
    | Abstract of {name : string, params : kind list, mask : slot list, view : view option}
    | Define of {name : string, mask : slot list, ty : ty, body : exp}
    | Extern of {name : string, mask : slot list, ty : ty, symbol : string}
    | Axiom of {name : string, mask : slot list, ty : ty}

  type program = {decls : decl list, main : exp option}

  (* ---- Making and taking apart ---- *)

  fun arrows (ts, t) = List.foldr TArrow t ts

  fun apply (t, ts) = List.foldl (fn (a, f) => TApp (f, a)) t ts

  fun spine t =
    let
      fun go (TApp (f, a), args) = go (f, a :: args)
        | go (head, args) = (head, args)
    in go (t, [])
    end

  fun call (e, []) = e
    | call (e, es) = App (e, map ValueArg es)

  fun instance (e, []) = e
    | instance (e, ts) = App (e, map TypeArg ts)

  fun declName d =
    case d of
      Data {name, ...} => name
    | Alias {name, ...} => name
    | Abstract {name, ...} => name
    | Define {name, ...} => name
    | Extern {name, ...} => name
    | Axiom {name, ...} => name

  fun realOfBits w =
    let val bytes = Word8Array.array (8, 0w0)
    in PackWord64Big.update (bytes, 0, Word64.toLarge w); PackReal64Big.subArr (bytes, 0)
    end

  fun bitsOfReal r = Word64.fromLarge (PackWord64Big.subVec (PackReal64Big.toBytes r, 0))

  (* ---- Walking ---- *)

  fun option NONE = []
    | option (SOME e) = [e]

  fun subterms e =
    case e of
      Var _ => []
    | Const _ => []
    | Literal _ => []
    | Box => []
    | Fn {body, ...} => [body]
    | App (f, args) => f :: List.mapPartial (fn ValueArg a => SOME a | TypeArg _ => NONE) args
    | Let {value, body, ...} => [value, body]
    | Con {fields, ...} => fields
    | Match {subject, branches, default, ...} => subject :: map #body branches @ option default
    | Field {subject, ...} => [subject]
    | Fix {functions, body} => map #body functions @ [body]
    | Cofix {functions, body} => map #body functions @ [body]
    | Array {elements, default, ...} => elements @ option default
    | Delay e => [e]
    | Force e => [e]
    | Cast {subject, ...} => [subject]
    | Unreachable _ => []

  fun mapSubterms f e =
    let
      fun function {var, name, params, result, body} =
        {var = var, name = name, params = params, result = result, body = f body}
      fun branch {con, binders, body} = {con = con, binders = binders, body = f body}
    in
      case e of
        Var _ => e
      | Const _ => e
      | Literal _ => e
      | Box => e
      | Fn {params, result, body} => Fn {params = params, result = result, body = f body}
      | App (g, args) => App (f g, map (fn ValueArg a => ValueArg (f a) | t => t) args)
      | Let {binder, value, body} => Let {binder = binder, value = f value, body = f body}
      | Con {con, types, fields} => Con {con = con, types = types, fields = map f fields}
      | Match {subject, result, branches, default} =>
          Match {subject = f subject, result = result, branches = map branch branches,
                 default = Option.map f default}
      | Field {con, index, subject} => Field {con = con, index = index, subject = f subject}
      | Fix {functions, body} => Fix {functions = map function functions, body = f body}
      | Cofix {functions, body} => Cofix {functions = map function functions, body = f body}
      | Array {ty, elements, default} =>
          Array {ty = ty, elements = map f elements, default = Option.map f default}
      | Delay e => Delay (f e)
      | Force e => Force (f e)
      | Cast {from, to, deep, subject} => Cast {from = from, to = to, deep = deep, subject = f subject}
      | Unreachable _ => e
    end

  fun fold f b e = List.foldl (fn (e, b) => fold f b e) (f (e, b)) (subterms e)

  fun size e = fold (fn (_, n) => n + 1) 0 e

  fun casts e =
    fold (fn (Cast {deep = false, ...}, {plain, deep}) => {plain = plain + 1, deep = deep}
           | (Cast {deep = true, ...}, {plain, deep}) => {plain = plain, deep = deep + 1}
           | (_, n) => n)
      {plain = 0, deep = 0} e
end
