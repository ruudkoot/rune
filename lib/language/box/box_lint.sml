(* The rules of box_lint_sig.sml. The declarations of types are checked first, so
   that an alias can be opened and a field's type instantiated without a doubt
   when the terms are.

   Implements: BOX_LINT *)
structure BoxLint :> BOX_LINT =
struct
  open Box

  type breach = {decl : string, rule : string, message : string}
  exception Error of string

  (* A breach on its way out of a declaration. *)
  exception Breach of string * string

  val rules =
    [("decl", "a name declared once among the types, once among the constants and once among the constructors"),
     ("alias", "no alias that stands for itself"),
     ("view", "a view of a type that has the shape it is for"),
     ("mask", "a mask that has a slot for each type and each value of what it is of"),
     ("unique", "a variable with a number from 0, bound once in its declaration"),
     ("scope", "a variable used where it is bound"),
     ("tyscope", "a type variable used where it is bound"),
     ("tycon", "a type that is declared"),
     ("kind", "a type of the kind that its place wants"),
     ("const", "a constant that is declared"),
     ("define", "a constant of the type that it is declared with"),
     ("fn", "a function that takes something and gives its result's type"),
     ("app", "a function given what its type takes"),
     ("let", "a value of its binder's type"),
     ("con", "a constructor with the parameters and the fields that it takes"),
     ("match", "a branch for each constructor, in order, with binders of the fields' types"),
     ("field", "a field of a type of one constructor"),
     ("fix", "functions that each take a value"),
     ("cofix", "functions or values of coinductive types"),
     ("literal", "a literal of a type with a view that holds it, in its range"),
     ("array", "elements of an array type's parameter"),
     ("force", "a force of a lazy value"),
     ("cast", "a cast from or to any, of a term of the type it says"),
     ("depth", "a cast that is marked so between types that agree but for any")]

  fun describe {decl, rule, message} = "[" ^ rule ^ "] in " ^ decl ^ message

  val ty = BoxText.showType
  val kind = BoxText.showKind

  (* Where a check is: the declarations, the variables in scope, and the variable
     whose value is looked at. `bound` is every number that the declaration has
     bound so far, of variables and of type variables. *)
  type scope =
    {env : BoxTypes.env, vars : Box.ty IntMap.map, tyvars : Box.kind IntMap.map, at : string,
     bound : IntSet.set ref * IntSet.set ref}

  fun breach (scope : scope, rule, what) =
    raise Breach (rule, (if #at scope = "" then "" else ", at " ^ #at scope) ^ ": " ^ what)

  fun scopeOf env : scope =
    {env = env, vars = IntMap.empty, tyvars = IntMap.empty, at = "", bound = (ref IntSet.empty, ref IntSet.empty)}

  fun at ({env, vars, tyvars, bound, ...} : scope, name, var) : scope =
    {env = env, vars = vars, tyvars = tyvars, bound = bound, at = name ^ "." ^ Int.toString var}

  (* ---- Types ---- *)

  fun arrows (ks, k) = List.foldr Arrow k ks

  (* The kind of `t`, where `params` are the kinds of the `TBound`s, the nearest
     first. *)
  fun kindOf (scope : scope) params t =
    let
      fun star t =
        case kindOf scope params t of
          Star => ()
        | k => breach (scope, "kind", ty t ^ " is of the kind " ^ kind k ^ ", and a type of values is wanted")
    in
      case t of
        TVar v =>
          (case IntMap.find (#tyvars scope, v) of
             SOME k => k
           | NONE => breach (scope, "tyscope", "the type variable " ^ ty t ^ " is not bound here"))
      | TBound i =>
          if 0 <= i andalso i < List.length params then List.nth (params, i)
          else breach (scope, "tyscope", "nothing binds the variable " ^ Int.toString i ^ " outwards")
      | TCon c =>
          (case BoxTypes.typeDecl (#env scope, c) of
             SOME (Data {params, ...}) => arrows (params, Star)
           | SOME (Alias {params, ...}) => arrows (params, Star)
           | SOME (Abstract {params, ...}) => arrows (params, Star)
           | _ => breach (scope, "tycon", "the type " ^ ty t ^ " is not declared"))
      | TApp (f, a) =>
          (case kindOf scope params f of
             Arrow (k, l) =>
               let val k' = kindOf scope params a
               in
                 if k = k' then l
                 else breach (scope, "kind", ty f ^ " takes a type of the kind " ^ kind k ^ ", and " ^ ty a ^ " is of the kind " ^ kind k')
               end
           | Star => breach (scope, "kind", ty f ^ " takes no argument, and is given " ^ ty a))
      | TArrow (a, b) => (star a; star b; Star)
      | TForall (k, b) =>
          (case kindOf scope (k :: params) b of
             Star => Star
           | k => breach (scope, "kind", "what " ^ ty t ^ " is for every type is of the kind " ^ kind k))
      | TLazy t => (star t; Star)
      | TBox => Star
      | TAny => Star
    end

  fun values scope params t =
    case kindOf scope params t of
      Star => ()
    | k => breach (scope, "kind", ty t ^ " is of the kind " ^ kind k ^ ", and a type of values is wanted")

  (* ---- Declarations of types ---- *)

  fun count slot mask = List.length (List.filter (fn s => s = slot) mask)

  fun plural (n, one, many) = Int.toString n ^ " " ^ (if n = 1 then one else many)

  fun checkMask scope (what, mask, types, fields) =
    if count Type mask <> types then
      breach (scope, "mask", "the mask of " ^ what ^ " has " ^ plural (count Type mask, "type", "types") ^ " for " ^ Int.toString types)
    else if count Value mask <> fields then
      breach (scope, "mask", "the mask of " ^ what ^ " has " ^ plural (count Value mask, "value", "values") ^ " for " ^ Int.toString fields)
    else ()

  fun checkView scope (data as {name, params, coinductive, constructors, ...} : BoxTypes.data, view) =
    let
      fun viewed (t, view) = BoxTypes.view (#env scope) t = SOME view
      val self = TCon name
      fun wrong what = breach (scope, "view", name ^ " is to be held as " ^ what)
      fun shape (what, test) =
        if List.null params andalso not coinductive andalso test (map #fields constructors) then () else wrong what
    in
      case view of
        Natural => shape ("a natural number, and is not of a zero and a successor", fn [[], [t]] => t = self | _ => false)
      | Integer =>
          shape ("an integer, and is not of two constructors on a natural number",
                 fn [[t], [u]] => viewed (t, Natural) andalso t = u | _ => false)
      | Positive =>
          shape ("a positive number, and is not of 2p + 1, 2p and 1", fn [[t], [u], []] => t = self andalso u = self | _ => false)
      | BinaryNatural =>
          shape ("a natural number in binary, and is not of zero and a positive number", fn [[], [t]] => viewed (t, Positive) | _ => false)
      | BinaryInteger =>
          shape ("an integer in binary, and is not of zero and a positive and a negative number",
                 fn [[], [t], [u]] => viewed (t, Positive) andalso t = u | _ => false)
      | Truth n =>
          shape ("a truth value, and is not of two constructors without fields", fn [[], []] => n = 0 orelse n = 1 | _ => false)
      | _ => wrong "what only an abstract type can be"
    end

  fun checkAbstractView scope (name, params, view) =
    let fun wrong what = breach (scope, "view", name ^ " is to be held as " ^ what)
    in
      case view of
        Vector => if params = [Star] then () else wrong "an array, and does not take one type of values"
      | Fixed {bits, ...} =>
          if not (List.null params) then wrong "a number, and takes types"
          else if bits < 1 then wrong ("a number of " ^ Int.toString bits ^ " bits")
          else ()
      | Float => if List.null params then () else wrong "a number, and takes types"
      | String => if List.null params then () else wrong "a string, and takes types"
      | _ => wrong "what only an inductive type can be"
    end

  (* That no alias leads to itself. `path` is the aliases that the type has been
     reached by, and `well` those that are known to lead nowhere wrong, so that each
     is looked into once. *)
  fun checkAliases well scope d =
    let
      fun go (path, t) =
        case t of
          TCon c =>
            if List.exists (fn p => p = c) path then
              breach (scope, "alias", "the alias stands for itself: " ^ String.concatWith ", " (List.rev (c :: path)))
            else if StringSet.member (!well, c) then ()
            else
              (case BoxTypes.typeDecl (#env scope, c) of
                 SOME (Alias {body, ...}) => inside (path, c, body)
               | _ => ())
        | TApp (f, a) => (go (path, f); go (path, a))
        | TArrow (a, b) => (go (path, a); go (path, b))
        | TForall (_, b) => go (path, b)
        | TLazy a => go (path, a)
        | _ => ()
      and inside (path, name, body) = (go (name :: path, body); well := StringSet.add (!well, name))
    in
      case d of
        Alias {name, body, ...} => if StringSet.member (!well, name) then () else inside ([], name, body)
      | _ => ()
    end

  fun checkType scope d =
    case d of
      Alias {params, body, ...} => values scope (List.rev params) body
    | Abstract {name, params, mask, view} =>
        (checkMask scope (name, mask, List.length params, 0);
         Option.app (fn v => checkAbstractView scope (name, params, v)) view)
    | Data (data as {name, params, mask, view, constructors, ...}) =>
        (checkMask scope (name, mask, List.length params, 0);
         List.app
           (fn {name, mask, fields} =>
              (List.app (values scope (List.rev params)) fields;
               checkMask scope (name, mask, List.length params, List.length fields)))
           constructors;
         Option.app (fn v => checkView scope (data, v)) view)
    | _ => ()

  (* ---- Terms ---- *)

  fun new (scope : scope, set, what, v) =
    if v < 0 then breach (scope, "unique", what ^ Int.toString v ^ " has a number below 0")
    else if IntSet.member (!set, v) then breach (scope, "unique", what ^ Int.toString v ^ " is bound twice")
    else set := IntSet.add (!set, v)

  fun bind (scope as {env, vars, tyvars, at, bound} : scope, v, t) : scope =
    (new (scope, #1 bound, "the variable ", v);
     {env = env, vars = IntMap.insert (vars, v, t), tyvars = tyvars, at = at, bound = bound})

  fun bindType (scope as {env, vars, tyvars, at, bound} : scope, {var, kind, ...} : ty_binder) : scope =
    (new (scope, #2 bound, "the type variable ", var);
     {env = env, vars = vars, tyvars = IntMap.insert (tyvars, var, kind), at = at, bound = bound})

  fun bindParam (ValueParam {var, ty, ...}, scope) = (values scope [] ty; bind (scope, var, ty))
    | bindParam (TypeParam b, scope) = bindType (scope, b)

  fun inRange view n =
    case view of
      Natural => n >= 0
    | Integer => true
    | Positive => n >= 1
    | BinaryNatural => n >= 0
    | BinaryInteger => true
    | Fixed {bits, signed = false} => n >= 0 andalso IntInf.~>> (n, Word.fromInt bits) = 0
    | Fixed {bits, signed = true} =>
        let val high = IntInf.~>> (n, Word.fromInt (bits - 1)) in high = 0 orelse high = ~1 end
    | _ => false

  (* Whether a literal is of a type that is held so. *)
  fun holds (view, l) =
    case (view, l) of
      (Float, Real _) => true
    | (String, Text _) => true
    | (_, Number n) => inRange view n
    | _ => false

  fun typeOf (scope : scope) e =
    let
      val env = #env scope
      fun wanted (rule, what, t, scope, e) =
        let val t' = typeOf scope e
        in
          if BoxTypes.equal env (t, t') then ()
          else breach (scope, rule, what ^ " is wanted of the type " ^ ty t ^ ", and is of the type " ^ ty t')
        end
    in
      case e of
        Var v =>
          (case IntMap.find (#vars scope, v) of
             SOME t => t
           | NONE => breach (scope, "scope", "the variable " ^ Int.toString v ^ " is not bound here"))
      | Const c =>
          (case BoxTypes.constant (env, c) of
             SOME d => BoxTypes.constantType d
           | NONE => breach (scope, "const", "the constant " ^ c ^ " is not declared"))
      | Box => TBox
      | Literal (l, t) =>
          (values scope [] t;
           case BoxTypes.view env t of
             SOME view =>
               if holds (view, l) then t
               else breach (scope, "literal", BoxText.showExp e ^ " is not a value of its type")
           | NONE => breach (scope, "literal", "a literal is of the type " ^ ty t ^ ", which has no view"))
      | Fn {params, result, body} =>
          if List.null params then breach (scope, "fn", "a function takes nothing")
          else checkFunction (scope, params, result, body)
      | App (f, args) => List.foldl (fn (a, t) => checkArg scope (t, a)) (typeOf scope f) args
      | Let {binder = {var, name, ty}, value, body} =>
          (values scope [] ty;
           wanted ("let", "the value of " ^ name ^ "." ^ Int.toString var, ty, at (scope, name, var), value);
           typeOf (bind (scope, var, ty)) body)
      | Con {con, types, fields} =>
          (case BoxTypes.constructor (env, con) of
             NONE => breach (scope, "con", "the constructor " ^ con ^ " is not declared")
           | SOME {data = {name, params, ...}, ...} =>
               let val () = checkTypeArgs (scope, "con", "the constructor " ^ con, params, types)
                   val wants = BoxTypes.fields env (con, types)
               in
                 if List.length fields <> List.length wants then
                   breach (scope, "con", "the constructor " ^ con ^ " takes " ^ plural (List.length wants, "field", "fields")
                                         ^ ", and is given " ^ Int.toString (List.length fields))
                 else ListPair.app (fn (t, e) => wanted ("con", "a field of " ^ con, t, scope, e)) (wants, fields);
                 apply (TCon name, types)
               end)
      | Match {subject, result, branches, default} =>
          let
            val () = values scope [] result
            val t = typeOf scope subject
            val (con, types) = BoxTypes.declared env t
            val constructors =
              case Option.mapPartial (fn c => BoxTypes.typeDecl (env, c)) con of
                SOME (Data {constructors, ...}) => constructors
              | _ => breach (scope, "match", "a value of the type " ^ ty t ^ " is matched, which has no constructors")
            fun binders (con, xs, scope) =
              let
                val wants = BoxTypes.fields env (con, types)
                fun one (({var, name, ty = u}, t), scope) =
                  (values scope [] u;
                   if BoxTypes.equal env (t, u) then bind (scope, var, u)
                   else breach (scope, "match", "the field " ^ name ^ "." ^ Int.toString var ^ " of " ^ con ^ " is of the type " ^ ty t
                                                ^ ", and its binder says " ^ ty u))
              in
                if List.length xs <> List.length wants then
                  breach (scope, "match", "the branch of " ^ con ^ " binds " ^ plural (List.length xs, "field", "fields") ^ " of "
                                          ^ Int.toString (List.length wants))
                else List.foldl one scope (ListPair.zip (xs, wants))
              end
            fun go (constructors : constructor list, branches : exp branch list) =
              case (constructors, branches) of
                ([], []) => 0
              | ([], {con, ...} :: _) =>
                  breach (scope, "match", "the branch of " ^ con ^ " is not of a constructor of " ^ ty t
                                          ^ ", or is there twice or out of order")
              | (c :: cs, branches) =>
                  (case branches of
                     {con, binders = xs, body} :: bs =>
                       if con = #name c then
                         (wanted ("match", "the branch of " ^ con, result, binders (con, xs, scope), body); go (cs, bs))
                       else left (c, cs, branches)
                   | [] => left (c, cs, branches))
            and left (c, cs, branches) =
              if Option.isSome default then 1 + go (cs, branches)
              else
                breach (scope, "match",
                        "there is no branch of " ^ #name c ^ " where it would be" ^ (case branches of {con, ...} :: _ => ", but one of " ^ con | [] => ""))
          in
            case (default, go (constructors, branches)) of
              (SOME _, 0) => breach (scope, "match", "the default is for no constructor")
            | (SOME e, _) => wanted ("match", "the default", result, scope, e)
            | (NONE, _) => ();
            result
          end
      | Field {con, index, subject} =>
          let
            val t = typeOf scope subject
            fun wrong what = breach (scope, "field", "the field " ^ Int.toString index ^ " of " ^ con ^ what)
          in
            case (BoxTypes.constructor (env, con), BoxTypes.declared env t) of
              (NONE, _) => wrong " is asked, which is not declared"
            | (SOME {data = {name, constructors, ...}, constructor = {fields, ...}, ...}, (head, types)) =>
                if head <> SOME name then wrong (" is asked of a value of the type " ^ ty t)
                else if List.length constructors <> 1 then wrong ", whose type has other constructors, is asked"
                else if index < 0 orelse index >= List.length fields then wrong " is asked, which is not there"
                else List.nth (BoxTypes.fields env (con, types), index)
          end
      | Fix {functions, body} =>
          functionsOf (scope, "fix", functions, body, fn {params, name, var, ...} =>
            if List.exists (fn ValueParam _ => true | TypeParam _ => false) params then ()
            else breach (scope, "fix", "the function " ^ name ^ "." ^ Int.toString var ^ " takes no value"))
      | Cofix {functions, body} =>
          functionsOf (scope, "cofix", functions, body, fn {result, name, var, ...} =>
            case Option.mapPartial (fn c => BoxTypes.typeDecl (env, c)) (#1 (BoxTypes.declared env result)) of
              SOME (Data {coinductive = true, ...}) => ()
            | _ => breach (scope, "cofix", name ^ "." ^ Int.toString var ^ " gives a value of " ^ ty result ^ ", which is not coinductive"))
      | Array {ty = t, elements, default} =>
          (values scope [] t;
           case (BoxTypes.view env t, BoxTypes.declared env t) of
             (SOME Vector, (_, [u])) =>
               (List.app (fn e => wanted ("array", "an element", u, scope, e)) elements;
                Option.app (fn e => wanted ("array", "the default", u, scope, e)) default;
                t)
           | _ => breach (scope, "array", "an array is of the type " ^ ty t ^ ", which is not held as one"))
      | Delay e => TLazy (typeOf scope e)
      | Force e =>
          (case BoxTypes.head env (typeOf scope e) of
             TLazy t => t
           | t => breach (scope, "force", "a value of the type " ^ ty t ^ " is forced"))
      | Cast {from, to, deep, subject} =>
          let
            val () = (values scope [] from; values scope [] to)
            val rule = if deep then "depth" else "cast"
            fun isAny t = BoxTypes.head env t = TAny
          in
            wanted (rule, "what is cast", from, scope, subject);
            if deep then
              if BoxTypes.agree env (from, to) then ()
              else breach (scope, "depth", ty from ^ " and " ^ ty to ^ " differ in more than any")
            else if isAny from orelse isAny to then ()
            else if BoxTypes.agree env (from, to) then
              breach (scope, "cast", "the cast from " ^ ty from ^ " to " ^ ty to ^ " is at depth, and is not marked")
            else breach (scope, "cast", "the cast from " ^ ty from ^ " to " ^ ty to ^ " does not go through any");
            to
          end
      | Unreachable t => (values scope [] t; t)
    end

  and checkFunction (scope, params, result, body) =
    let
      val inner = List.foldl bindParam scope params
      val () = values inner [] result
      val t = typeOf inner body
    in
      if BoxTypes.equal (#env scope) (result, t) then BoxTypes.functionType (params, result)
      else breach (scope, "fn", "a function is to give " ^ ty result ^ ", and gives " ^ ty t)
    end

  and checkTypeArgs (scope, rule, what, params, types) =
    if List.length params <> List.length types then
      breach (scope, rule, what ^ " takes " ^ plural (List.length params, "type", "types") ^ ", and is given " ^ Int.toString (List.length types))
    else ListPair.app (fn (k, t) => checkTypeArg (scope, k, t)) (params, types)

  and checkTypeArg (scope, k, t) =
    let val k' = kindOf scope [] t
    in
      if k = k' then ()
      else breach (scope, "kind", "a type of the kind " ^ kind k ^ " is wanted, and " ^ ty t ^ " is of the kind " ^ kind k')
    end

  and checkArg scope (t, arg) =
    case (BoxTypes.head (#env scope) t, arg) of
      (TArrow (a, r), ValueArg e) =>
        let val a' = typeOf scope e
        in
          if BoxTypes.equal (#env scope) (a, a') then r
          else breach (scope, "app", "a function of " ^ ty a ^ " is given a value of the type " ^ ty a')
        end
    | (TForall (k, b), TypeArg u) => (checkTypeArg (scope, k, u); BoxTypes.instantiate (b, [u]))
    | (t, ValueArg _) => breach (scope, "app", "a value is given to what is of the type " ^ ty t)
    | (t, TypeArg u) => breach (scope, "app", "the type " ^ ty u ^ " is given to what is of the type " ^ ty t)

  and functionsOf (scope, rule, functions : exp function list, body, test) =
    let
      (* the parameters are bound where the body is checked, so the type is made
         without a look at them; it is checked there *)
      val inner =
        List.foldl (fn ({var, params, result, ...}, scope) => bind (scope, var, BoxTypes.functionType (params, result)))
          scope functions
    in
      if List.null functions then breach (scope, rule, "it defines nothing") else ();
      List.app
        (fn f as {var, name, params, result, body} =>
           (ignore (checkFunction (at (inner, name, var), params, result, body)); test f))
        functions;
      typeOf inner body
    end

  (* A constant's mask along its type: a forall for each type, an arrow for each
     value. *)
  fun checkConstantMask (scope : scope) (mask, t) =
    let
      fun go (slots, t') =
        case (slots, t') of
          ([], _) => ()
        | (Erased :: slots, t') => go (slots, t')
        | (slot :: slots, t') =>
            (case (slot, BoxTypes.head (#env scope) t') of
               (Type, TForall (_, b)) => go (slots, b)
             | (Value, TArrow (_, r)) => go (slots, r)
             | (Type, _) => breach (scope, "mask", "the mask keeps a type that " ^ ty t ^ " does not take there")
             | (_, _) => breach (scope, "mask", "the mask keeps a value that " ^ ty t ^ " does not take there"))
    in go (mask, t)
    end

  fun checkConstant scope d =
    let
      fun signature' (mask, t) = (values scope [] t; checkConstantMask scope (mask, t))
    in
      case d of
        Define {mask, ty = t, body, ...} =>
          let
            val () = signature' (mask, t)
            val t' = typeOf scope body
          in
            if BoxTypes.equal (#env scope) (t, t') then ()
            else breach (scope, "define", "it is declared of the type " ^ ty t ^ ", and is of the type " ^ ty t')
          end
      | Extern {mask, ty, ...} => signature' (mask, ty)
      | Axiom {mask, ty, ...} => signature' (mask, ty)
      | _ => ()
    end

  (* ---- Programs ---- *)

  (* The names that are declared twice, with what they name. *)
  fun twice decls =
    let
      fun add (what, name) (decl, (seen, found)) =
        let val key = what ^ " " ^ name
        in
          if StringSet.member (seen, key) then
            (seen, {decl = decl, rule = "decl", message = ": the " ^ key ^ " is declared twice"} :: found)
          else (StringSet.add (seen, key), found)
        end
      fun one (d, acc) =
        case d of
          Data {name, constructors, ...} =>
            List.foldl (fn ({name = c, ...}, acc) => add ("constructor", c) (name, acc)) (add ("type", name) (name, acc)) constructors
        | Alias {name, ...} => add ("type", name) (name, acc)
        | Abstract {name, ...} => add ("type", name) (name, acc)
        | _ => add ("constant", declName d) (declName d, acc)
    in List.rev (#2 (List.foldl one (StringSet.empty, []) decls))
    end

  fun breaches ({decls, main} : program) =
    let
      val env = BoxTypes.env {decls = decls, main = NONE}
      fun run (name, check) =
        (check (scopeOf env); NONE)
        handle Breach (rule, message) => SOME {decl = name, rule = rule, message = message}
      fun each check = List.mapPartial (fn d => run (declName d, fn scope => check scope d)) decls
      fun first [] = []
        | first (check :: checks) = (case check () of [] => first checks | found => found)
    in
      first
        [fn () => twice decls,
         fn () => each (checkAliases (ref StringSet.empty)),
         fn () => each checkType,
         fn () =>
           each checkConstant
           @ (case main of
                SOME e => Option.getOpt (Option.map (fn b => [b]) (run ("main", fn scope => ignore (typeOf scope e))), [])
              | NONE => [])]
    end

  fun check p =
    case breaches p of
      [] => ()
    | b :: _ => raise Error (describe b)
end
