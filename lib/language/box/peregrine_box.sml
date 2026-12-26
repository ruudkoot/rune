(* Reading goes over a term once. It puts the flow of its values into a graph
   (PeregrineFlow), and gives a function that makes the term of Box when the graph
   is whole: that term with its own type, which whoever wants another casts.

   Implements: PEREGRINE_BOX *)
structure PeregrineBox :> PEREGRINE_BOX =
struct
  structure A = PeregrineAst
  structure B = Box
  structure T = BoxTypes
  structure F = PeregrineFlow

  exception Error of string

  (* ---- Names ---- *)

  fun components m =
    case m of
      A.File d => List.rev d
    | A.Bound (d, id, _) => List.rev d @ [id]
    | A.Dot (m, id) => components m @ [id]

  fun join (m, id) = String.concatWith "." (m @ [id])
  fun nameOf (m, id) = join (components m, id)

  (* A kername as a key: two that differ have the same name where a module of the one
     is a parameter in the other. *)
  fun key (m, id) =
    let
      fun parts m =
        case m of
          A.File d => "F" :: d
        | A.Bound (d, id, n) => "B" :: Int.toString n :: id :: d
        | A.Dot (m, id) => "D" :: id :: parts m
    in String.concatWith "\000" (id :: parts m)
    end

  (* The name of a constructor: with the module of its type before it, unless it has
     the type's name there already, as Lean's have. *)
  fun constructorName (m, typeName, id) = if String.isPrefix (typeName ^ ".") id then id else join (m, id)

  (* A name that is not in `used` yet. *)
  fun fresh used name =
    let
      fun go n =
        let val s = if n = 1 then name else name ^ "'" ^ Int.toString n
        in if StringSet.member (!used, s) then go (n + 1) else s
        end
      val s = go 1
    in used := StringSet.add (!used, s); s
    end

  (* ---- Reading ---- *)

  (* A type that the file declares. `params` is the number of the arguments of a
     constructor that are parameters, and `vars` that of the type's parameters
     in Box. The fields are types of a declaration, or places where the file does
     not say them. *)
  datatype fields = Declared of B.ty list | Places of F.node list
  type data =
    {name : string, propositional : bool, coinductive : bool, params : int, vars : int,
     constructors : (string * fields) vector}

  (* A constant of the file: one that stands for a type, one with a type of so many
     parameters, or one whose type is a place. *)
  datatype constant =
      Erased
    | Scheme of string * int * B.ty
    | Constant of string * F.node

  (* A variable of a term: one that is `Box`, or one of Box with its place and, once
     its binder is made, its type. *)
  datatype variable = Boxed | Variable of int * F.node * B.ty ref

  (* A term: the place of its value, and the term of Box with its type. *)
  type term = F.node * (unit -> B.exp * B.ty)

  (* So many parameters a type may have, and so many fields a constructor. *)
  val mostArguments = 10000

  fun read program =
    let
      val g = F.graph ()
      val flow = F.flow g
      fun place () = F.place g
      fun places n = List.tabulate (n, fn _ => place ())
      val anything = F.declared g (B.TAny, [])
      val nothing = F.declared g (B.TBox, [])

      (* the declaration that is read, for an error *)
      val here = ref ""
      fun wrong what = raise Error ((if !here = "" then "" else !here ^ ": ") ^ what)

      val typeNames = ref StringSet.empty
      val constructorNames = ref StringSet.empty
      val constantNames = ref StringSet.empty

      (* ---- The declarations ---- *)

      val datas : data vector StringMap.map ref = ref StringMap.empty
      val aliases : (int * A.box_type) option StringMap.map ref = ref StringMap.empty
      val constants : constant StringMap.map ref = ref StringMap.empty

      fun dataOf {block, index} : data =
        case StringMap.find (!datas, key block) of
          SOME bodies =>
            if index < Vector.length bodies then Vector.sub (bodies, index)
            else wrong ("the block of " ^ nameOf block ^ " has no type of the number " ^ Int.toString index)
        | NONE => wrong ("the inductive type " ^ nameOf block ^ " is not declared")

      (* A type of the file, in which the variable i is `var i`: a type of values, and
         `any` for what is none here. That a file does not declare a type is no fault
         of it: Agda's leaves out one that no term uses. `opened` is the aliases that
         led to the type. *)
      fun typeIn opened var t =
        let
          val inside = typeIn opened var
          fun spine (A.TApp (f, a), args) = spine (f, a :: args)
            | spine (t, args) = (t, args)
        in
          case spine (t, []) of
            (A.TBox, _) => B.TBox
          | (A.TArr (a, b), []) => B.TArrow (inside a, inside b)
          | (A.TVar i, []) => var i
          | (A.TInd i, args) =>
              if not (StringMap.member (!datas, key (#block i))) then B.TAny
              else
                let val {name, vars, ...} = dataOf i
                in
                  if List.length args < vars then B.TAny
                  else B.apply (B.TCon name, map inside (List.take (args, vars)))
                end
          | (A.TConst k, args) =>
              (case StringMap.find (!aliases, key k) of
                 SOME (SOME (n, body)) =>
                   if List.length args <> n orelse List.exists (fn k' => k' = key k) opened then B.TAny
                   else
                     let val args = Vector.fromList (map inside args)
                     in typeIn (key k :: opened) (fn i => if i < n then Vector.sub (args, i) else B.TAny) body
                     end
               | _ => B.TAny)
          | _ => B.TAny
        end

      (* The same in a declaration of `n` parameters. *)
      fun declaredType n = typeIn [] (fn i => if i < n then B.TBound (n - 1 - i) else B.TAny)

      (* The primitive types that the program uses. *)
      val primitives : (string * B.decl) list ref = ref []
      fun primitive (what, params, view) =
        case List.find (fn (w, _) => w = what) (!primitives) of
          SOME (_, d) => B.declName d
        | NONE =>
            let
              val name = fresh typeNames what
              val d = B.Abstract {name = name, params = params, mask = map (fn _ => B.Type) params, view = SOME view}
            in primitives := (what, d) :: !primitives; name
            end

      (* A block of types is put in twice: without its constructors before anything
         else is read, since a file of types need not have each after those it names,
         and with them once the types of their fields can be read. *)
      fun put (kn, bodies : data list) = datas := StringMap.insert (!datas, key kn, Vector.fromList bodies)

      fun once (declared, kn) = if StringMap.member (declared, key kn) then wrong (nameOf kn ^ " is declared twice") else ()

      (* A place is made for each argument that the file says a constructor has. *)
      fun bounded (what, n) =
        if n <= mostArguments then ()
        else wrong (what ^ " has " ^ Int.toString n ^ " arguments, and at most " ^ Int.toString mostArguments ^ " are read")

      fun announce (kn as (m, _), finite : A.recursivity, params, bodies) =
        (once (!datas, kn);
         bounded (nameOf kn, params);
         put (kn, map (fn (id, propositional, vars) =>
                        {name = fresh typeNames (join (components m, id)), propositional = propositional, coinductive = finite = A.CoFinite,
                         params = params, vars = vars, constructors = Vector.fromList []}) bodies))

      (* Two types of a module may have constructors of one name; the later one has its
         type's name before it. *)
      fun unique (typeName, id, name) =
        fresh constructorNames (if StringSet.member (!constructorNames, name) then typeName ^ "." ^ id else name)

      fun declareBlock (kn as (m, _), constructors) =
        let
          val m = components m
          fun body ({name, propositional, coinductive, params, vars, ...} : data, constructors) =
            {name = name, propositional = propositional, coinductive = coinductive, params = params, vars = vars,
             constructors =
               Vector.fromList (map (fn (id, fields) => (unique (name, id, constructorName (m, name, id)), fields)) constructors)}
        in put (kn, ListPair.map body (Vector.foldr (op ::) [] (valOf (StringMap.find (!datas, key kn))), constructors))
        end

      fun dataDecls kn =
        let
          fun decl ({name, coinductive, vars, constructors, ...} : data) =
            let
              fun constructor (name, fields) =
                let val ts = case fields of Declared ts => ts | Places ns => map (F.typeOf g) ns
                in
                  {name = name, fields = ts,
                   mask = List.tabulate (vars, fn _ => B.Type) @ map (fn _ => B.Value) ts}
                end
            in
              B.Data {name = name, params = List.tabulate (vars, fn _ => B.Star), mask = List.tabulate (vars, fn _ => B.Type),
                      coinductive = coinductive, view = NONE, constructors = map constructor (Vector.foldr (op ::) [] constructors)}
            end
        in map decl (Vector.foldr (op ::) [] (valOf (StringMap.find (!datas, key kn))))
        end

      (* ---- Making terms ---- *)

      val env = ref (T.env {decls = [], main = NONE})
      fun cast ((e, t), want) = T.cast (!env) (t, want, e)

      val vars = ref 0
      fun number () = !vars before vars := !vars + 1
      fun variable node = (number (), node, ref B.TAny)

      (* The binder of a variable, whose type is known from now on. *)
      fun binderOf ((var, _, ty), name, t) = (ty := t; {var = var, name = name, ty = t} : B.binder)
      fun binder (v as (_, node, _), name) = binderOf (v, name, F.typeOf g node)
      fun text name = Option.getOpt (name, "_")

      (* A call with one more value. *)
      fun call (B.App (f, args), e) = B.App (f, args @ [B.ValueArg e])
        | call (f, e) = B.App (f, [B.ValueArg e])

      (* Whether `e` is a value as it stands, which nothing has to compute. *)
      fun still e =
        case e of
          B.Box => true
        | B.Var _ => true
        | B.Literal _ => true
        | B.Fn _ => true
        | B.Con {fields, ...} => List.all still fields
        | _ => false

      (* `body` once `value` has been computed. *)
      fun after ((value, t), body) =
        if still value then body
        else B.Let {binder = {var = number (), name = "_", ty = t}, value = value, body = body}

      fun arrows (nodes, result) = List.foldr (fn (n, r) => F.made (g, F.Arrow, [n, r])) result nodes

      fun boxed () = (B.Box, B.TBox)

      (* The lambdas at the start of a term, and what is below them. *)
      fun lambdas (A.Lambda (x, t)) = let val (xs, body) = lambdas t in (x :: xs, body) end
        | lambdas t = ([], t)

      fun gen (scope : variable list) (t : A.term) : term =
        case t of
          A.Box => (nothing, boxed)
        | A.Rel i =>
            (case List.nth (scope, i) handle Subscript => wrong ("nothing binds the variable " ^ Int.toString i) of
               Boxed => (nothing, boxed)
             | Variable (var, node, ty) => (node, fn () => (B.Var var, !ty)))
        | A.Lambda _ =>
            let
              val (names, body) = lambdas t
              val (params, scope) = parameters (names, scope)
              val (result, build) = gen scope body
            in
              (arrows (map (#2 o #1) params, result),
               fn () =>
                 let
                   val params = map binder params
                   val (body, t) = build ()
                 in
                   (B.Fn {params = map B.ValueParam params, result = t, body = body}, B.arrows (map #ty params, t))
                 end)
            end
        | A.LetIn (_, A.Box, body) => gen (Boxed :: scope) body
        | A.LetIn (x, value, body) =>
            let
              val (node, value) = gen scope value
              val v = variable node
              val (result, body) = gen (Variable v :: scope) body
            in
              (result,
               fn () =>
                 let
                   val (e, t) = value ()
                   val b = binderOf (v, text x, t)
                   val (body, result) = body ()
                 in (B.Let {binder = b, value = e, body = body}, result)
                 end)
            end
        | A.App _ =>
            let
              fun spine (A.App (f, a), args) = spine (f, a :: args)
                | spine (f, args) = (f, args)
            in
              case spine (t, []) of
                (A.Construct (i, n, own), args) => construct (scope, i, n, own @ args)
              | (f, args) => apply (gen scope f, map (gen scope) args)
            end
        | A.Const k =>
            (case StringMap.find (!constants, key k) of
               NONE => wrong ("the constant " ^ nameOf k ^ " is not declared before it is used")
             | SOME Erased => (nothing, boxed)
             | SOME (Constant (name, node)) => (node, fn () => (B.Const name, F.typeOf g node))
             | SOME (Scheme (name, n, t)) =>
                 let val types = places n
                 in
                   (F.declared g (t, types),
                    fn () =>
                      let val types = map (F.typeOf g) types
                      in (B.instance (B.Const name, types), T.instantiate (t, types))
                      end)
                 end)
        | A.Construct (i, n, args) => construct (scope, i, n, args)
        | A.Case {inductive, subject, branches, ...} => match (scope, dataOf inductive, subject, branches)
        | A.Proj {inductive, field, subject, ...} =>
            let val data as {name, propositional, constructors, ...} = dataOf inductive
            in
              if propositional then
                let val (_, subject) = gen scope subject in (nothing, fn () => (after (subject (), B.Box), B.TBox)) end
              else if Vector.length constructors <> 1 then
                wrong ("a field of " ^ name ^ " is asked, which has " ^ Int.toString (Vector.length constructors) ^ " constructors")
              else
                let
                  val (node, subject) = gen scope subject
                  val types = places (#vars data)
                  val (con, fields) = fieldsOf (data, 0, types)
                  val () = if field < List.length fields then () else wrong (con ^ " has no field of the number " ^ Int.toString field)
                in
                  flow (node, F.wanted (g, F.Con name, types));
                  (List.nth (fields, field),
                   fn () =>
                     let val (subject, types) = ofData (subject (), name, types)
                     in (B.Field {con = con, index = field, subject = subject}, List.nth (T.fields (!env) (con, types), field))
                     end)
                end
            end
        | A.Fix (functions, i) => recursive (scope, functions, i, true)
        | A.CoFix (functions, i) => recursive (scope, functions, i, false)
        | A.Int n => literal ("int63", B.Fixed {bits = 63, signed = true}, B.Number n)
        | A.Float w => literal ("float64", B.Float, B.Real w)
        | A.String s => literal ("string", B.String, B.Text s)
        | A.Array {default, elements} =>
            let
              val name = primitive ("array", [B.Star], B.Vector)
              val inside = place ()
              fun element t = let val (node, build) = gen scope t in flow (node, inside); build end
              val elements = map element elements
              val default = element default
            in
              (F.made (g, F.Con name, [inside]),
               fn () =>
                 let
                   val t = F.typeOf g inside
                   val array = B.TApp (B.TCon name, t)
                   val elements = map (fn build => cast (build (), t)) elements
                 in (B.Array {ty = array, elements = elements, default = SOME (cast (default (), t))}, array)
                 end)
            end
        | A.Lazy t =>
            let val (node, build) = gen scope t
            in (F.made (g, F.Lazy, [node]), fn () => let val (e, t) = build () in (B.Delay e, B.TLazy t) end)
            end
        | A.Force t =>
            let
              val (node, build) = gen scope t
              val inside = place ()
            in
              flow (node, F.wanted (g, F.Lazy, [inside]));
              (inside,
               fn () =>
                 let val (e, t) = build ()
                 in
                   case T.head (!env) t of
                     B.TLazy t => (B.Force e, t)
                   | _ => let val want = F.typeOf g inside in (B.Force (cast ((e, t), B.TLazy want)), want) end
                 end)
            end
        | A.Named id => wrong ("the term has the free variable " ^ id)
        | A.Evar _ => wrong "the term has a hole"

      (* Variables for the names of a function's parameters, and the scope with them. *)
      and parameters (names, scope) =
        List.foldl (fn (x, (params, scope)) =>
                      let val v = variable (place ()) in (params @ [(v, text x)], Variable v :: scope) end)
          ([], scope) names

      and literal (what, view, l) =
        let val t = B.TCon (primitive (what, [], view))
        in (F.declared g (t, []), fn () => (B.Literal (l, t), t))
        end

      (* `f` called with the values of `args`. *)
      and apply ((f, build) : term, args : term list) =
        let
          fun link (f, []) = (f, [])
            | link (f, (a, _) :: args) =
                let
                  val takes = place ()
                  val gives = place ()
                  val () = (flow (f, F.wanted (g, F.Arrow, [takes, gives])); flow (a, takes))
                  val (last, results) = link (gives, args)
                in (last, gives :: results)
                end
          val (result, results) = link (f, args)
          fun go ((e, t), []) = (e, t)
            | go ((e, t), ((_, arg), gives) :: rest) =
                let val a as (_, u) = arg ()
                in
                  case T.head (!env) t of
                    B.TArrow (takes, t) => go ((call (e, cast (a, takes)), t), rest)
                  | _ =>
                      let val t' = F.typeOf g gives
                      in go ((call (cast ((e, t), B.TArrow (u, t')), #1 a), t'), rest)
                      end
                end
        in
          (result,
           fn () =>
             case build () of
               (* what is left of a proof takes everything and stays *)
               (B.Box, t) =>
                 let val args = map (fn (_, arg) => arg ()) args
                 in (List.foldr after B.Box args, t)
                 end
             | e => go (e, ListPair.zip (args, results)))
        end

      (* A constructor of a type with the places of its parameters: its name and the
         places of its fields. *)
      and fieldsOf ({constructors, ...} : data, n, types) =
        let val (con, fields) = Vector.sub (constructors, n)
        in (con, case fields of Declared ts => map (fn t => F.declared g (t, types)) ts | Places ns => ns)
        end

      (* A value of the type `name`, whose parameters are `types` where its own type does
         not say them. *)
      and ofData ((e, t), name, types) =
        case T.declared (!env) t of
          (SOME c, ts) => if c = name then (e, ts) else outside ((e, t), name, types)
        | _ => outside ((e, t), name, types)
      and outside (e, name, types) =
        let val types = map (F.typeOf g) types in (cast (e, B.apply (B.TCon name, types)), types) end

      (* A constructor with some of its arguments, all or more. The parameters are left
         out; where arguments are missing it is a function of them. *)
      and construct (scope, i, n, args) =
        let
          val data as {name, params, vars, constructors, ...} = dataOf i
          val () = if n < Vector.length constructors then () else wrong (name ^ " has no constructor of the number " ^ Int.toString n)
          val types = places vars
          val (con, fields) = fieldsOf (data, n, types)
          val total = params + List.length fields
          val (own, more) = if List.length args <= total then (args, []) else (List.take (args, total), List.drop (args, total))
          val given = map (gen scope) (if List.length own <= params then [] else List.drop (own, params))
          val () = ListPair.app (fn ((a, _), field) => flow (a, field)) (given, fields)
          val absent = List.tabulate (Int.max (0, params - List.length own), fn _ => variable (place ()))
          val missing = map (fn field => variable field) (List.drop (fields, List.length given))
          val params = absent @ missing
          val whole = F.made (g, F.Con name, types)
          fun build () =
            let
              val types = map (F.typeOf g) types
              val t = B.apply (B.TCon name, types)
              val wants = T.fields (!env) (con, types)
              val values = ListPair.map (fn ((_, build), want) => cast (build (), want)) (given, wants)
              fun con' fields = B.Con {con = con, types = types, fields = fields}
            in
              if List.null params then (con' values, t)
              else
                let
                  val kept =
                    ListPair.map (fn (e, want) => if still e then (NONE, e) else let val v = number () in (SOME (v, e, want), B.Var v) end)
                      (values, wants)
                  val absent = map (fn v => binder (v, "_")) absent
                  val missing = ListPair.map (fn (v, want) => binderOf (v, "_", want)) (missing, List.drop (wants, List.length values))
                  val binders = absent @ missing
                  val function =
                    B.Fn {params = map B.ValueParam binders, result = t, body = con' (map #2 kept @ map (B.Var o #var) missing)}
                in
                  (List.foldr (fn ((SOME (v, e, want), _), body) => B.Let {binder = {var = v, name = "_", ty = want}, value = e, body = body}
                                | ((NONE, _), body) => body) function kept,
                   B.arrows (map #ty binders, t))
                end
            end
          val term = (arrows (map #2 params, whole), build)
        in
          if List.null more then term else apply (term, map (gen scope) more)
        end

      and match (scope, data as {name, propositional, constructors, vars, ...}, subject, branches) =
        let
          val (node, subject) = gen scope subject
          val n = Vector.length constructors
        in
          case (propositional, branches) of
            (true, []) => (place (), fn () => (after (subject (), B.Unreachable B.TAny), B.TAny))
          | (true, [(names, body)]) =>
              let val (result, body) = gen (map (fn _ => Boxed) names @ scope) body
              in
                (result,
                 fn () =>
                   let
                     val subject = subject ()
                     val (body, t) = body ()
                   in (after (subject, body), t)
                   end)
              end
          | _ =>
              let
                val () =
                  if List.length branches = n then ()
                  else wrong ("a match on " ^ name ^ " has " ^ Int.toString (List.length branches) ^ " branches, and the type "
                              ^ Int.toString n ^ " constructors")
                val types = places vars
                val result = place ()
                fun branch (i, []) = []
                  | branch (i, (names, body) :: rest) =
                      let
                        val (con, fields) = fieldsOf (data, i, types)
                        val () =
                          if List.length names = List.length fields then ()
                          else wrong ("the branch of " ^ con ^ " binds " ^ Int.toString (List.length names) ^ " fields of "
                                      ^ Int.toString (List.length fields))
                        val fields = map variable fields
                        val (node, body) = gen (List.revAppend (map Variable fields, scope)) body
                      in
                        flow (node, result);
                        {con = con, binders = ListPair.zip (fields, List.rev (map text names)), body = body} :: branch (i + 1, rest)
                      end
                val branches = branch (0, branches)
              in
                flow (node, F.wanted (g, F.Con name, types));
                (result,
                 fn () =>
                   let
                     val (subject, types) = ofData (subject (), name, types)
                     val result = F.typeOf g result
                     fun make {con, binders, body} =
                       let val binders = ListPair.map (fn ((v, x), t) => binderOf (v, x, t)) (binders, T.fields (!env) (con, types))
                       in {con = con, binders = binders, body = cast (body (), result)}
                       end
                   in (B.Match {subject = subject, result = result, branches = map make branches, default = NONE}, result)
                   end)
              end
        end

      (* Functions that name each other, the last of them the nearest. *)
      and recursive (scope, functions, i, inductive) =
        let
          fun head {name, body, ...} =
            let
              val (names, body) = lambdas body
              val () =
                if inductive andalso List.null names then wrong (text name ^ " in a fixpoint is no function") else ()
              val params = map (fn x => (variable (place ()), text x)) names
              val result = place ()
            in {self = variable (arrows (map (#2 o #1) params, result)), name = text name, params = params, result = result, body = body}
            end
          val heads = map head functions
          val scope = List.revAppend (map (Variable o #self) heads, scope)
          fun one {self, name, params, result, body} =
            let val (node, body) = gen (List.revAppend (map (Variable o #1) params, scope)) body
            in flow (node, result); {self = self, name = name, params = params, result = result, body = body}
            end
          val functions = map one heads
          val self as (var, node, ty) =
            #self (List.nth (functions, i)) handle Subscript => wrong ("a fixpoint has no function of the number " ^ Int.toString i)
        in
          (node,
           fn () =>
             let
               fun signature' {self = (var, _, ty), name, params, result, body} =
                 let
                   val params = map binder params
                   val result = F.typeOf g result
                   val () = ty := B.arrows (map #ty params, result)
                   val () =
                     if inductive then ()
                     else
                       case Option.mapPartial (fn c => T.typeDecl (!env, c)) (#1 (T.declared (!env) result)) of
                         SOME (B.Data {coinductive = true, ...}) => ()
                       | _ => wrong (name ^ " in a cofixpoint gives a value of which nothing says that it is coinductive")
                 in
                   fn () => {var = var, name = name, params = map B.ValueParam params, result = result, body = cast (body (), result)}
                 end
               val functions = map (fn f => f ()) (map signature' functions)
               val body = B.Var var
             in (if inductive then B.Fix {functions = functions, body = body} else B.Cofix {functions = functions, body = body}, !ty)
             end)
        end

      (* ---- Declarations ---- *)

      fun at (what, f) = (here := what; f () before here := "")

      (* The term of a declaration, whose variables have numbers of its own from 0. *)
      fun whole (name, t) =
        let
          val () = vars := 0
          val (node, build) = at (name, fn () => gen [] t)
          val n = !vars
        in (node, fn () => (vars := n; at (name, build)))
        end

      fun foralls (n, t) = List.foldr (fn (_, t) => B.TForall (B.Star, t)) t (List.tabulate (n, fn i => i))

      (* A constant with the names of its type parameters and its type, where the file
         says them, is put in, and gives what makes its declaration. *)
      fun constant (kn, scheme, body) =
        let
          val () = once (!constants, kn)
          val name = fresh constantNames (nameOf kn)
          fun known c = constants := StringMap.insert (!constants, key kn, c)
        in
          case (scheme, body) of
            (SOME (names, t), NONE) =>
              let val n = List.length names
              in known (Scheme (name, n, t)); fn () => B.Axiom {name = name, mask = [], ty = foralls (n, t)}
              end
          | (NONE, NONE) => (known (Constant (name, anything)); fn () => B.Axiom {name = name, mask = [], ty = B.TAny})
          | (NONE, SOME body) =>
              let
                val (node, build) = whole (name, body)
                val result = place ()
              in
                flow (node, result);
                known (Constant (name, result));
                fn () =>
                  let val t = F.typeOf g result
                  in B.Define {name = name, mask = [], ty = t, body = cast (build (), t)}
                  end
              end
          | (SOME (names, t), SOME body) =>
              let
                val n = List.length names
                val inside = T.instantiate (t, List.tabulate (n, B.TVar))
                val (node, build) = whole (name, body)
                fun param (i, x) = B.TypeParam {var = i, name = Option.getOpt (x, "_"), kind = B.Star}
              in
                flow (node, F.declared g (inside, []));
                known (Scheme (name, n, t));
                fn () =>
                  let val body = cast (build (), inside)
                  in
                    B.Define
                      {name = name, mask = [], ty = foralls (n, t),
                       body =
                         if n = 0 then body
                         else B.Fn {params = ListPair.map param (List.tabulate (n, fn i => i), names), result = inside, body = body}}
                  end
              end
        end

      (* What is made of a declaration once the graph is whole: types first, since the
         terms are made with them. *)
      datatype maker = Types of unit -> B.decl list | Term of unit -> B.decl

      fun untyped (kn, d) =
        case d of
          A.Constant body => Term (constant (kn, NONE, body))
        | A.Inductive {bodies, ...} =>
            let fun constructor (id, n) = (bounded (id, n); (id, Places (places n)))
            in
              at (nameOf kn, fn () => declareBlock (kn, map (map constructor o #constructors) bodies)); Types (fn () => dataDecls kn)
            end

      fun typed {name = kn, deps = _, decl} =
        case decl of
          A.TypedConstant {params, ty, body} =>
            Term (constant (kn, SOME (params, at (nameOf kn, fn () => declaredType (List.length params) ty)), body))
        | A.TypedInductive {bodies, ...} =>
            let
              fun constructors {params, constructors, name = _, propositional = _, elimination = _, projections = _} =
                map (fn {name, fields, arity} =>
                       (bounded (name, arity);
                        (name, Declared (if List.length fields = arity then map (declaredType (List.length params) o #2) fields
                                         else List.tabulate (arity, fn _ => B.TAny))))) constructors
            in
              at (nameOf kn, fn () => declareBlock (kn, map constructors bodies)); Types (fn () => dataDecls kn)
            end
        | A.Alias _ => (once (!constants, kn); constants := StringMap.insert (!constants, key kn, Erased); Types (fn () => []))

      fun announceUntyped (kn, d) =
        case d of
          A.Inductive {finite, params, bodies} =>
            announce (kn, finite, params, map (fn {name, propositional, ...} => (name, propositional, 0)) bodies)
        | A.Constant _ => ()

      fun announceTyped {name = kn, deps = _, decl} =
        case decl of
          A.TypedInductive {finite, params, bodies} =>
            announce (kn, finite, params, map (fn {name, propositional, params, ...} => (name, propositional, List.length params)) bodies)
        | A.Alias body =>
            aliases := StringMap.insert (!aliases, key kn, Option.map (fn (vars, t) => (List.length vars, t)) body)
        | A.TypedConstant _ => ()

      (* the oldest declaration of a file is the last *)
      val (makers, main) =
        case program of
          A.Untyped (env, main) => let val env = List.rev env in List.app announceUntyped env; (map untyped env, main) end
        | A.Typed (env, main) => let val env = List.rev env in List.app announceTyped env; (map typed env, main) end
      val main = Option.map (fn t => whole ("main", t)) main

      val made = map (fn Types make => (make (), NONE) | Term make => ([], SOME make)) makers
      val primitives = map #2 (List.rev (!primitives))
      val () = env := T.env {decls = primitives @ List.concat (map #1 made), main = NONE}
      val decls = List.concat (map (fn (types, NONE) => types | (_, SOME make) => [make ()]) made)
    in
      {decls = primitives @ decls, main = Option.map (fn (_, build) => #1 (build ())) main}
    end

  (* ---- Writing ---- *)

  datatype kind = Untyped | Typed

  (* A number has at most so many constructors. *)
  val largest = 10000

  (* What a variable of the file stands for: one of Box, a constant of the fixpoint
     that is written, or nothing that is named. *)
  datatype scoped = Local of int | Global of string | Unnamed

  (* The kername that `nameOf` makes `s` of. *)
  fun kernameOf s =
    case List.rev (String.fields (fn c => c = #".") s) of
      id :: m => (A.File m, id)
    | [] => (A.File [], s)

  fun write kind ({decls, main} : B.program) =
    let
      val env = T.env {decls = decls, main = NONE}
      val here = ref ""
      fun wrong what = raise Error (!here ^ ": " ^ what)

      fun components s = List.rev (case kernameOf s of (A.File m, _) => m | _ => [])

      fun isType d = case d of B.Data _ => true | B.Alias _ => true | B.Abstract _ => true | _ => false

      (* The declarations in groups that name each other, each after those that it
         names. *)
      fun groups (nodes, names) =
        let
          val nodes = Vector.fromList nodes
          val numbers = Vector.foldli (fn (i, (name, _), m) => StringMap.insert (m, name, i)) StringMap.empty nodes
          fun next i = List.mapPartial (fn s => StringMap.find (numbers, s)) (names (#2 (Vector.sub (nodes, i))))
        in
          map (map (fn i => Vector.sub (nodes, i)))
            (DigraphOrder.sccs Int.compare (List.tabulate (Vector.length nodes, fn i => i), next))
        end

      (* ---- Types ---- *)

      fun typeNames t =
        let
          fun go (t, names) =
            case T.head env t of
              B.TCon c => c :: names
            | B.TApp (f, a) => go (f, go (a, names))
            | B.TArrow (a, b) => go (a, go (b, names))
            | _ => names
        in go (t, [])
        end

      val blocks =
        groups (List.mapPartial (fn B.Data d => SOME (#name d, d) | _ => NONE) decls,
                fn {constructors, ...} => List.concat (map (List.concat o map typeNames o #fields) constructors))
      val inductives =
        List.foldl (fn (block, m) =>
                      #2 (List.foldl (fn ((name, _), (i, m)) =>
                                        (i + 1, StringMap.insert (m, name, {block = kernameOf (#1 (hd block)), index = i}))) (0, m) block))
          StringMap.empty blocks
      fun inductive name = valOf (StringMap.find (inductives, name))

      (* The name of a constant, which no type may have in a file. *)
      val constantOf =
        let
          val used = ref (List.foldl (fn (d, used) => if isType d then StringSet.add (used, B.declName d) else used) StringSet.empty decls)
          val names =
            List.foldl (fn (d, m) => if isType d then m else StringMap.insert (m, B.declName d, kernameOf (fresh used (B.declName d))))
              StringMap.empty decls
        in fn name => valOf (StringMap.find (names, name))
        end

      (* A type of a declaration with `n` parameters. *)
      fun ty n t =
        case B.spine (T.head env t) of
          (B.TArrow (a, b), _) => A.TArr (ty n a, ty n b)
        | (B.TBox, _) => A.TBox
        | (B.TBound i, args) => applied n (A.TVar (n - 1 - i), args)
        | (B.TCon c, args) =>
            applied n (case StringMap.find (inductives, c) of SOME i => A.TInd i | NONE => A.TConst (kernameOf c), args)
        | _ => A.TAny
      and applied n (t, args) = List.foldl (fn (a, t) => A.TApp (t, ty n a)) t args

      fun binderName s = if s = "" orelse s = "_" then NONE else SOME s

      (* The names of the parameters of a type, which has none here. *)
      fun typeVar k = {name = NONE, logical = false, arity = true, sort = k = B.Star} : A.type_var

      (* What the reader makes the same name of again. *)
      fun constructorId (typeName, name) =
        let
          val m = components typeName
          val before' = join (m, "")
          val short = if String.isPrefix before' name then String.extract (name, String.size before', NONE) else name
        in if constructorName (m, typeName, short) = name then short else name
        end

      fun blockOf bodies block =
        {finite = if List.exists (#coinductive o #2) block then A.CoFinite else A.Finite, params = 0, bodies = map (bodies o #2) block}

      fun body ({name, constructors, ...} : T.data) : A.body =
        {name = #2 (kernameOf name), propositional = false, elimination = A.IntoAny, projections = [],
         constructors = map (fn {name = c, fields, ...} : B.constructor => (constructorId (name, c), List.length fields)) constructors}
      fun typedBody ({name, params, constructors, ...} : T.data) : A.typed_body =
        {name = #2 (kernameOf name), propositional = false, elimination = A.IntoAny, projections = [], params = map typeVar params,
         constructors =
           map (fn {name = c, fields, ...} : B.constructor =>
                  {name = constructorId (name, c), arity = List.length fields,
                   fields = map (fn t => (NONE, ty (List.length params) t)) fields}) constructors}

      (* ---- Terms ---- *)

      fun apps (f, args) = List.foldl (fn (a, f) => A.App (f, a)) f args

      fun constructor name =
        case T.constructor (env, name) of
          SOME {data, index, constructor} => (inductive (#name data), index, constructor)
        | NONE => wrong ("the constructor " ^ name ^ " is not declared")

      (* A number of the type `name` as its constructors. *)
      fun numeral (name, view, n : IntInf.int) =
        let
          val constructors =
            case T.typeDecl (env, name) of
              SOME (B.Data {constructors, ...}) => constructors
            | _ => wrong ("the type " ^ name ^ " has no constructors")
          fun con (i, args) = apps (A.Construct (inductive name, i, []), args)
          (* the number inside the constructor i *)
          fun inside (i, n) =
            case T.declared env (hd (#fields (List.nth (constructors, i)))) of
              (SOME name, _) =>
                (case T.typeDecl (env, name) of
                   SOME (B.Data {view = SOME view, ...}) => numeral (name, view, n)
                 | _ => wrong ("the type " ^ name ^ " has no view"))
            | _ => wrong ("a field of " ^ name ^ " is no number")
          fun unary (0, t) = t
            | unary (n, t) = unary (n - 1, con (1, [t]))
        in
          case view of
            B.Natural =>
              if n > IntInf.fromInt largest then wrong ("the number " ^ IntInf.toString n ^ " has too many constructors")
              else unary (IntInf.toInt n, con (0, []))
          | B.Integer => if n >= 0 then con (0, [inside (0, n)]) else con (1, [inside (1, ~n - 1)])
          | B.Positive =>
              if n = 1 then con (2, [])
              else con (if n mod 2 = 1 then 0 else 1, [numeral (name, view, n div 2)])
          | B.BinaryNatural => if n = 0 then con (0, []) else con (1, [inside (1, n)])
          | B.BinaryInteger =>
              if n = 0 then con (0, []) else if n > 0 then con (1, [inside (1, n)]) else con (2, [inside (2, ~n)])
          | _ => wrong ("a number of the type " ^ name ^ " is no number of its constructors")
        end

      fun literal (l, t) =
        case (l, T.view env t, T.declared env t) of
          (B.Real w, _, _) => A.Float w
        | (B.Text s, _, _) => A.String s
        | (B.Number n, SOME (B.Fixed _), _) =>
            if n >= ~4611686018427387904 andalso n < 4611686018427387904 then A.Int n
            else wrong ("the number " ^ IntInf.toString n ^ " is none of 63 bits")
        | (B.Number n, SOME view, (SOME name, _)) => numeral (name, view, n)
        | _ => wrong "a literal is of a type without a view"

      fun position (same, scope) =
        let
          fun go (_, []) = NONE
            | go (i, s :: scope) = if s = same then SOME i else go (i + 1, scope)
        in go (0, scope)
        end

      fun values params = List.mapPartial (fn B.ValueParam b => SOME b | B.TypeParam _ => NONE) params

      (* The types of the variables of a declaration. *)
      val types = ref IntMap.empty
      fun local' (var, t) = (types := IntMap.insert (!types, var, t); Local var)
      fun under (binders : B.binder list, scope) =
        List.revAppend (map (fn {var, ty, ...} => local' (var, ty)) binders, scope)
      fun functions' (functions : B.exp B.function list, scope) =
        List.revAppend (map (fn {var, params, result, ...} => local' (var, T.functionType (params, result))) functions, scope)
      fun lambdas (binders : B.binder list, body) = List.foldr (fn ({name, ...}, t) => A.Lambda (binderName name, t)) body binders

      fun term scope e =
        case e of
          B.Var v =>
            (case position (Local v, scope) of
               SOME i => A.Rel i
             | NONE => wrong ("the variable " ^ Int.toString v ^ " is not bound"))
        | B.Const c => (case position (Global c, scope) of SOME i => A.Rel i | NONE => A.Const (constantOf c))
        | B.Literal l => literal l
        | B.Box => A.Box
        | B.Fn {params, body, ...} => let val xs = values params in lambdas (xs, term (under (xs, scope)) body) end
        | B.App (f, args) =>
            apps (term scope f, List.mapPartial (fn B.ValueArg e => SOME (term scope e) | B.TypeArg _ => NONE) args)
        | B.Let {binder, value, body} => A.LetIn (binderName (#name binder), term scope value, term (under ([binder], scope)) body)
        | B.Con {con, fields, ...} =>
            let val (i, n, _) = constructor con in apps (A.Construct (i, n, []), map (term scope) fields) end
        | B.Match {subject, branches, default, ...} =>
            let
              val subject' = term scope subject
              val {name, constructors, ...} =
                case Option.mapPartial (fn c => T.typeDecl (env, c)) (#1 (T.declared env (T.typeOf env (!types) subject))) of
                  SOME (B.Data data) => data
                | _ => wrong "a match is on a value of a type without constructors"
              fun branch ({name, fields, ...} : B.constructor) =
                case (List.find (fn b => #con b = name) branches, default) of
                  (SOME {binders, body, ...}, _) =>
                    (List.rev (map (binderName o #name) binders), term (under (binders, scope)) body)
                | (NONE, SOME e) => (map (fn _ => NONE) fields, term (map (fn _ => Unnamed) fields @ scope) e)
                | (NONE, NONE) => wrong ("a match has no branch of " ^ name)
            in A.Case {inductive = inductive name, params = 0, subject = subject', branches = map branch constructors}
            end
        | B.Field {con, index, subject} =>
            let
              val (i, _, {fields, ...}) = constructor con
              val n = List.length fields
            in
              A.Case {inductive = i, params = 0, subject = term scope subject,
                      branches = [(List.tabulate (n, fn _ => NONE), A.Rel (n - 1 - index))]}
            end
        | B.Fix {functions, body} =>
            let
              fun function scope ({name, params, body, ...} : B.exp B.function) =
                let val xs = values params
                in {name = binderName name, body = lambdas (xs, term (under (xs, scope)) body), principal = 0}
                end
              fun fixpoint (i, scope) = A.Fix (map (function (functions' (functions, scope))) functions, i)
              (* each function under its name for the body, where that is not one of them *)
              fun lets (_, [], scope) = term scope body
                | lets (i, {var, name, params, result, ...} :: rest, scope) =
                    A.LetIn (binderName name, fixpoint (i, scope),
                             lets (i + 1, rest, local' (var, T.functionType (params, result)) :: scope))
            in
              case body of
                B.Var v =>
                  (case position (v, map #var functions) of
                     SOME i => fixpoint (i, scope)
                   | NONE => term scope body)
              | _ => lets (0, functions, scope)
            end
        | B.Cofix _ => wrong "it is made with cofix, which Peregrine has not"
        | B.Array {elements, default, ...} =>
            A.Array {default = case default of SOME e => term scope e | NONE => A.Box, elements = map (term scope) elements}
        | B.Delay e => A.Lazy (term scope e)
        | B.Force e => A.Force (term scope e)
        | B.Cast {subject, ...} => term scope subject
        | B.Unreachable _ => A.Box

      (* ---- Constants ---- *)

      fun within (name, f) = (here := name; types := IntMap.empty; f ())

      (* What a constant names. *)
      fun constantNames (_, SOME e) = B.fold (fn (B.Const c, names) => c :: names | (_, names) => names) [] e
        | constantNames (_, NONE) = []

      (* A type without the `forall`s before it, and their number. *)
      fun open' (B.TForall (_, t)) = let val (n, t) = open' t in (n + 1, t) end
        | open' t = (0, t)

      (* A constant as one of the functions of a fixpoint of `scope`. *)
      fun member scope (name, (t, body)) =
        within (name, fn () =>
          let
            val e = valOf body
            val body =
              case term scope e of
                t as A.Lambda _ => t
              | _ =>
                  (case T.head env (#2 (open' t)) of
                     B.TArrow _ => A.Lambda (NONE, A.App (term (Unnamed :: scope) e, A.Rel 0))
                   | _ => wrong "it is no function, and needs itself")
          in {name = SOME (#2 (constantOf name)), body = body, principal = 0}
          end)

      (* The constants of a group with their terms: fixpoints where they name each
         other. *)
      fun terms group =
        let
          val recursive =
            case group of
              [(name, constant)] => List.exists (fn c => c = name) (constantNames constant)
            | _ => true
        in
          if recursive then
            let val functions = map (member (List.rev (map (Global o #1) group))) group
            in ListPair.map (fn ((name, (t, e)), i) => (name, t, e, SOME (A.Fix (functions, i))))
                 (group, List.tabulate (List.length group, fn i => i))
            end
          else
            map (fn (name, (t, e)) => (name, t, e, Option.map (fn e => within (name, fn () => term [] e)) e)) group
        end

      fun typedConstant (name, t, e, body) =
        let
          val (n, inside) = open' t
          val names =
            case e of
              SOME (B.Fn {params, ...}) => List.mapPartial (fn B.TypeParam {name, ...} => SOME (binderName name) | B.ValueParam _ => NONE) params
            | _ => []
        in
          {name = constantOf name, deps = true,
           decl =
             A.TypedConstant
               {params = List.tabulate (n, fn i => List.nth (names, i) handle Subscript => NONE), ty = ty n inside, body = body}}
        end

      val constants =
        List.concat
          (map terms
             (groups (List.mapPartial
                        (fn d => case d of
                                   B.Define {name, ty, body, ...} => SOME (name, (ty, SOME body))
                                 | B.Extern {name, ty, ...} => SOME (name, (ty, NONE))
                                 | B.Axiom {name, ty, ...} => SOME (name, (ty, NONE))
                                 | _ => NONE) decls,
                      constantNames)))
      val main = Option.map (fn e => within ("main", fn () => term [] e)) main
      fun blockName block = kernameOf (#1 (hd block))
    in
      case kind of
        Untyped =>
          A.Untyped
            (List.revAppend (map (fn (name, _, _, body) => (constantOf name, A.Constant body)) constants,
                             List.rev (map (fn block => (blockName block, A.Inductive (blockOf body block))) blocks)),
             main)
      | Typed =>
          let
            fun abstract (B.Abstract {name, ...}) = SOME {name = kernameOf name, deps = true, decl = A.Alias NONE}
              | abstract _ = NONE
            fun block' block = {name = blockName block, deps = true, decl = A.TypedInductive (blockOf typedBody block)}
          in
            A.Typed (List.rev (List.mapPartial abstract decls @ map block' blocks @ map typedConstant constants), main)
          end
    end
end
