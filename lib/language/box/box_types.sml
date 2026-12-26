(* Types are small, so each question walks them as they are and nothing is kept
   between questions.

   Implements: BOX_TYPES *)
structure BoxTypes :> BOX_TYPES =
struct
  open Box

  (* ---- The declarations ---- *)

  type data =
    {name : string, params : kind list, mask : slot list, coinductive : bool, view : view option,
     constructors : constructor list}

  type con = {data : data, index : int, constructor : constructor}

  type env = {types : decl StringMap.map, constants : decl StringMap.map, constructors : con StringMap.map}

  fun env ({decls, ...} : program) : env =
    let
      fun add (d, {types, constants, constructors}) =
        let
          fun ty constructors = {types = StringMap.insert (types, declName d, d), constants = constants, constructors = constructors}
          fun constant () =
            {types = types, constants = StringMap.insert (constants, declName d, d), constructors = constructors}
        in
          case d of
            Data data =>
              ty (#2 (List.foldl
                        (fn (c, (i, m)) =>
                           (i + 1, StringMap.insert (m, #name c, {data = data, index = i, constructor = c})))
                        (0, constructors) (#constructors data)))
          | Alias _ => ty constructors
          | Abstract _ => ty constructors
          | Define _ => constant ()
          | Extern _ => constant ()
          | Axiom _ => constant ()
        end
    in
      List.foldl add {types = StringMap.empty, constants = StringMap.empty, constructors = StringMap.empty} decls
    end

  fun typeDecl ({types, ...} : env, name) = StringMap.find (types, name)
  fun constant ({constants, ...} : env, name) = StringMap.find (constants, name)
  fun constructor ({constructors, ...} : env, name) = StringMap.find (constructors, name)

  fun constantType d =
    case d of
      Define {ty, ...} => ty
    | Extern {ty, ...} => ty
    | Axiom {ty, ...} => ty
    | _ => raise Fail ("BoxTypes.constantType: " ^ declName d ^ " is a type")

  (* ---- Variables in types ---- *)

  (* `leaves (var, bound) t` is `t` with `var (d, v)` for each `TVar v` and `bound (d, i)`
     for each `TBound i`, under `d` binders of `t`. *)
  fun leaves (var, bound) t =
    let
      fun go d t =
        case t of
          TVar v => var (d, v)
        | TBound i => bound (d, i)
        | TCon _ => t
        | TApp (f, a) => TApp (go d f, go d a)
        | TArrow (a, b) => TArrow (go d a, go d b)
        | TForall (k, b) => TForall (k, go (d + 1) b)
        | TLazy a => TLazy (go d a)
        | TBox => t
        | TAny => t
    in go 0 t
    end

  (* `t` moved under `n` binders. *)
  fun shift (0, t) = t
    | shift (n, t) = leaves (TVar o #2, fn (d, i) => TBound (if i < d then i else i + n)) t

  fun instantiate (t, []) = t
    | instantiate (t, ts) =
        let
          val ts = Vector.fromList (List.rev ts)
          val n = Vector.length ts
          fun bound (d, i) =
            if i < d then TBound i
            else if i - d < n then shift (d, Vector.sub (ts, i - d))
            else TBound (i - n)
        in leaves (TVar o #2, bound) t
        end

  fun abstract ([], t) = t
    | abstract (vs, t) =
        let
          val n = List.length vs
          val places =
            #2 (List.foldl (fn (v, (i, m)) => (i - 1, IntMap.insert (m, v, i))) (n - 1, IntMap.empty) vs)
          fun var (d, v) =
            case IntMap.find (places, v) of
              SOME i => TBound (d + i)
            | NONE => TVar v
        in leaves (var, fn (d, i) => TBound (if i < d then i else i + n)) t
        end

  fun substitute (s, t) =
    if IntMap.isEmpty s then t
    else
      leaves (fn (d, v) => (case IntMap.find (s, v) of SOME u => shift (d, u) | NONE => TVar v), TBound o #2) t

  fun freeVars t =
    let
      fun go (t, vs) =
        case t of
          TVar v => IntSet.add (vs, v)
        | TApp (f, a) => go (a, go (f, vs))
        | TArrow (a, b) => go (b, go (a, vs))
        | TForall (_, b) => go (b, vs)
        | TLazy a => go (a, vs)
        | _ => vs
    in go (t, IntSet.empty)
    end

  (* ---- Types compared ---- *)

  (* The alias at the head of `t` with its arguments, and how many it lacks. *)
  fun alias env t =
    case spine t of
      (TCon c, args) =>
        (case typeDecl (env, c) of
           SOME (Alias {params, body, ...}) =>
             SOME {body = body, args = args, params = List.length params,
                   missing = List.length params - List.length args}
         | _ => NONE)
    | _ => NONE

  fun head env t =
    case alias env t of
      SOME {body, args, params, missing} =>
        if missing > 0 then t
        else head env (apply (instantiate (body, List.take (args, params)), List.drop (args, params)))
    | NONE => t

  fun declared env t =
    case spine (head env t) of
      (TCon c, args) => (SOME c, args)
    | (_, args) => (NONE, args)

  (* The two walks, which differ in whether `any` is equal to everything. A type
     that lacks arguments and starts with an alias is compared with another by
     giving both the arguments, new variables below 0. *)
  fun same env wild =
    let
      fun missing t = case alias env t of SOME {missing, ...} => Int.max (missing, 0) | NONE => 0
      fun go next (t, u) =
        let
          val t = head env t
          val u = head env u
          val n = Int.max (missing t, missing u)
        in
          if n > 0 then
            let val vs = List.tabulate (n, fn i => TVar (next - i))
            in go (next - n) (apply (t, vs), apply (u, vs))
            end
          else
            case (t, u) of
              (TAny, TAny) => true
            | (TAny, _) => wild
            | (_, TAny) => wild
            | (TVar a, TVar b) => a = b
            | (TBound a, TBound b) => a = b
            | (TCon a, TCon b) => a = b
            | (TApp (f, a), TApp (g, b)) => go next (f, g) andalso go next (a, b)
            | (TArrow (a, b), TArrow (c, d)) => go next (a, c) andalso go next (b, d)
            | (TForall (k, a), TForall (l, b)) => k = l andalso go next (a, b)
            | (TLazy a, TLazy b) => go next (a, b)
            | (TBox, TBox) => true
            | _ => false
        end
    in fn (t, u) => t = u orelse go ~1 (t, u)
    end

  fun equal env = same env false
  fun agree env = same env true

  fun view env t =
    case Option.mapPartial (fn c => typeDecl (env, c)) (#1 (declared env t)) of
      SOME (Data {view, ...}) => view
    | SOME (Abstract {view, ...}) => view
    | _ => NONE

  fun fields env (con, types) =
    case constructor (env, con) of
      SOME {constructor = {fields, ...}, ...} => map (fn t => instantiate (t, types)) fields
    | NONE => raise Fail ("BoxTypes.fields: no constructor " ^ con)

  (* ---- Terms ---- *)

  fun functionType (params, result) =
    List.foldr
      (fn (ValueParam {ty, ...}, t) => TArrow (ty, t)
        | (TypeParam {var, kind, ...}, t) => TForall (kind, abstract ([var], t)))
      result params

  fun bind (b : binder, vars) = IntMap.insert (vars, #var b, #ty b)

  fun bindFunctions (functions : exp function list, vars) =
    List.foldl (fn ({var, params, result, ...}, vars) => IntMap.insert (vars, var, functionType (params, result)))
      vars functions

  fun typeOf env vars e =
    let
      fun wrong what = raise Fail ("BoxTypes.typeOf: " ^ what)
      fun applied (t, arg) =
        case (head env t, arg) of
          (TArrow (_, r), ValueArg _) => r
        | (TForall (_, b), TypeArg u) => instantiate (b, [u])
        | _ => wrong "an application of what is no function"
    in
      case e of
        Var v => (case IntMap.find (vars, v) of SOME t => t | NONE => wrong ("the variable " ^ Int.toString v))
      | Const c =>
          (case constant (env, c) of SOME d => constantType d | NONE => wrong ("the constant " ^ c))
      | Literal (_, t) => t
      | Box => TBox
      | Fn {params, result, ...} => functionType (params, result)
      | App (f, args) => List.foldl (fn (a, t) => applied (t, a)) (typeOf env vars f) args
      | Let {binder, body, ...} => typeOf env (bind (binder, vars)) body
      | Con {con, types, ...} =>
          (case constructor (env, con) of
             SOME {data, ...} => apply (TCon (#name data), types)
           | NONE => wrong ("the constructor " ^ con))
      | Match {result, ...} => result
      | Field {con, index, subject} =>
          List.nth (fields env (con, #2 (spine (head env (typeOf env vars subject)))), index)
      | Fix {functions, body} => typeOf env (bindFunctions (functions, vars)) body
      | Cofix {functions, body} => typeOf env (bindFunctions (functions, vars)) body
      | Array {ty, ...} => ty
      | Delay e => TLazy (typeOf env vars e)
      | Force e => (case head env (typeOf env vars e) of TLazy t => t | _ => wrong "a force of what is not lazy")
      | Cast {to, ...} => to
      | Unreachable t => t
    end

  fun isAny env t = case head env t of TAny => true | _ => false

  fun cast env (from, to, e) =
    let
      fun one (from, to, deep, e) = Cast {from = from, to = to, deep = deep, subject = e}
    in
      if equal env (from, to) then e
      else if isAny env from orelse isAny env to then one (from, to, false, e)
      else if agree env (from, to) then one (from, to, true, e)
      else one (TAny, to, false, one (from, TAny, false, e))
    end

  fun mapTypes f e =
    let
      fun binder {var, name, ty} : binder = {var = var, name = name, ty = f ty}
      fun param (ValueParam b) = ValueParam (binder b)
        | param (TypeParam b) = TypeParam b
      fun function {var, name, params, result, body} =
        {var = var, name = name, params = map param params, result = f result, body = body}
      fun branch {con, binders, body} = {con = con, binders = map binder binders, body = body}
      val e =
        case e of
          Literal (l, t) => Literal (l, f t)
        | Fn {params, result, body} => Fn {params = map param params, result = f result, body = body}
        | App (g, args) => App (g, map (fn TypeArg t => TypeArg (f t) | a => a) args)
        | Let {binder = b, value, body} => Let {binder = binder b, value = value, body = body}
        | Con {con, types, fields} => Con {con = con, types = map f types, fields = fields}
        | Match {subject, result, branches, default} =>
            Match {subject = subject, result = f result, branches = map branch branches, default = default}
        | Fix {functions, body} => Fix {functions = map function functions, body = body}
        | Cofix {functions, body} => Cofix {functions = map function functions, body = body}
        | Array {ty, elements, default} => Array {ty = f ty, elements = elements, default = default}
        | Cast {from, to, deep, subject} => Cast {from = f from, to = f to, deep = deep, subject = subject}
        | Unreachable t => Unreachable (f t)
        | _ => e
    in mapSubterms (mapTypes f) e
    end

  (* First the numbers, in one walk; since a number is bound once, the scope of a
     binder does not matter. *)
  fun refresh next e =
    let
      fun new (v, m) = IntMap.insert (m, v, next ())
      fun binder (b : binder, (vs, ts)) = (new (#var b, vs), ts)
      fun param (ValueParam b, m) = binder (b, m)
        | param (TypeParam b, (vs, ts)) = (vs, new (#var b, ts))
      fun function ({var, params, ...} : exp function, (vs, ts)) = List.foldl param (new (var, vs), ts) params
      fun bound (e, m) =
        case e of
          Fn {params, ...} => List.foldl param m params
        | Let {binder = b, ...} => binder (b, m)
        | Match {branches, ...} => List.foldl (fn (b, m) => List.foldl binder m (#binders b)) m branches
        | Fix {functions, ...} => List.foldl function m functions
        | Cofix {functions, ...} => List.foldl function m functions
        | _ => m
      val (vs, ts) = fold bound (IntMap.empty, IntMap.empty) e
      fun number (m, v) = Option.getOpt (IntMap.find (m, v), v)
      val types = IntMap.map TVar ts
      fun ty t = substitute (types, t)
      fun binder {var, name, ty} : binder = {var = number (vs, var), name = name, ty = ty}
      fun param (ValueParam b) = ValueParam (binder b)
        | param (TypeParam {var, name, kind}) = TypeParam {var = number (ts, var), name = name, kind = kind}
      fun function {var, name, params, result, body} =
        {var = number (vs, var), name = name, params = map param params, result = result, body = body}
      fun branch {con, binders, body} = {con = con, binders = map binder binders, body = body}
      fun go e =
        mapSubterms go
          (case e of
             Var v => Var (number (vs, v))
           | Fn {params, result, body} => Fn {params = map param params, result = result, body = body}
           | Let {binder = b, value, body} => Let {binder = binder b, value = value, body = body}
           | Match {subject, result, branches, default} =>
               Match {subject = subject, result = result, branches = map branch branches, default = default}
           | Fix {functions, body} => Fix {functions = map function functions, body = body}
           | Cofix {functions, body} => Cofix {functions = map function functions, body = body}
           | _ => e)
    in go (mapTypes ty e)
    end
end
