(* A term is turned into SML functions once, when its declaration is first used,
   and they are run. A term that calls something takes what is to be done with its
   value as an argument (`Full`), so that no recursion of the program is one of this
   module; a term that calls nothing gives its value at once (`Direct`), which is
   most of the speed.

   A function's variables are places in an array that each call makes anew, and its
   closure is a copy of those it uses from outside.

   Implements: BOX_EVAL *)
structure BoxEval :> BOX_EVAL =
struct
  structure B = Box

  (* ---- Values ---- *)

  datatype value =
      Cell of {con : string, index : int, data : string, fields : value vector}
    | Number of {ty : string, value : IntInf.int}
    | Real of {ty : string, value : real}
    | Text of {ty : string, value : string}
    | Vector of {ty : string, elements : value vector, default : value option}
    | Box
    | Function of function
    | Instance of int * value
    | Late of suspension
    | Lazy of suspension
    | Opaque of {ty : string, value : exn}

  and answer =
      Return of value
    | Call of value * value list * (value -> answer)
    | Refuse of string

  and function =
      (* a function of the program: `given` is the arguments so far, the last first *)
      Closure of {proto : proto, values : value array, types : B.ty array, given : argument list, have : int}
    | External of {name : string, arity : int, run : value list -> answer, given : value list, have : int}

  and argument = Value' of value | Type' of B.ty

  (* What is known of a function before it runs: where its parameters and what it
     uses from outside go in a frame. *)
  and proto =
    Proto of
      {place : string, params : place vector, size : int, typeSize : int, captures : int vector,
       typeCaptures : int vector, body : code,
       (* the type of a function of a Cofix, whose calls are not made yet *)
       late : string option}

  and place = ValueAt of int | TypeAt of int

  and code =
      Direct of frame -> value
    | Full of frame * wait -> value

  and frame = Frame of value array * B.ty array

  (* What waits for a value. *)
  and wait =
      Halt
    | Then of {resume : value -> value, up : wait, depth : int, place : string}

  and state =
      Waiting of wait -> value
    | Running
    | Done of value

  withtype suspension = {state : state ref, data : string}

  type external = {arity : int, run : value list -> answer}

  datatype outcome =
      Value of value
    | Stop of {reason : string, place : string, trace : string list}

  (* The program stops, for a reason. *)
  exception Stopped of string

  fun stop reason = raise Stopped reason

  (* ---- Text ---- *)

  (* The last field is written in the same loop, with how many brackets close after
     it, so that a long list needs no stack. *)
  fun show v =
    let
      val buf = CharBuf.new 64
      fun push s = CharBuf.pushString (buf, s)
      fun number n = Sexpr.pushIntInf (buf, n)
      fun closing n = if n = 0 then () else (push ")"; closing (n - 1))
      fun go (v, after) =
        case v of
          Cell {con, fields, ...} =>
            let val n = Vector.length fields
            in
              if n = 0 then (push con; closing after)
              else
                (push "(" ; push con;
                 VectorSlice.app (fn v => (push " "; go (v, 0))) (VectorSlice.slice (fields, 0, SOME (n - 1)));
                 push " ";
                 go (Vector.sub (fields, n - 1), after + 1))
            end
        | Number {value, ...} => (number value; closing after)
        | Real {value, ...} => (Sexpr.pushReal (buf, value); closing after)
        | Text {value, ...} => (Sexpr.pushEscapedString (buf, value); closing after)
        | Vector {elements, ...} =>
            (push "[";
             Vector.appi (fn (i, v) => (if i > 0 then push " " else (); go (v, 0))) elements;
             push "]";
             closing after)
        | Box => (push "box"; closing after)
        | Function _ => (push "<function>"; closing after)
        | Instance (_, v) => go (v, after)
        | Late s => later (s, after)
        | Lazy s => later (s, after)
        | Opaque {ty, ...} => (push ("<" ^ ty ^ ">"); closing after)
      and later ({state, ...}, after) =
        case !state of
          Done v => go (v, after)
        | _ => (push "<later>"; closing after)
    in go (v, 0); CharBuf.toString buf
    end

  (* A value in a message. *)
  fun brief v =
    let val s = show v
    in if String.size s <= 60 then s else String.substring (s, 0, 57) ^ "..."
    end

  (* ---- Machines ---- *)

  (* A constructor, and how the values of its type are held. `inner` is the name of
     the type of its field, where it has one. *)
  type con =
    {con : string, index : int, data : string, view : B.view option, inner : string, arity : int, coinductive : bool}

  datatype known = Unknown | Computing | Known of value

  datatype machine =
    Machine of
      {program : B.program, env : BoxTypes.env, constants : known ref StringTable.table,
       externs : machine -> {symbol : string, ty : B.ty} -> external option,
       bounded : bool, left : int ref, depth : int,
       (* the place that runs, and what waits for it *)
       here : string ref, waits : wait ref}

  fun machine {program, externs, steps, depth} =
    Machine
      {program = program, env = BoxTypes.env program, constants = StringTable.new 256, externs = externs,
       bounded = Option.isSome steps, left = ref (Option.getOpt (steps, 0)),
       depth = Option.getOpt (depth, Option.getOpt (Int.maxInt, 0x3FFFFFFF)), here = ref "", waits = ref Halt}

  fun types (Machine {env, ...}) = env

  fun findCon env con : con option =
    case BoxTypes.constructor (env, con) of
      NONE => NONE
    | SOME {data = {name, view, coinductive, ...}, index, constructor = {fields, ...}} =>
        SOME {con = con, index = index, data = name, view = view, arity = List.length fields, coinductive = coinductive,
              inner = (case fields of
                         [t] => Option.getOpt (#1 (BoxTypes.declared env t), "")
                       | _ => "")}

  fun wrongNumber (con, v) = stop ("the field of " ^ con ^ " is " ^ brief v ^ ", which is no number")

  (* The value of a constructor, where its type is held as a number. *)
  fun number ({con, index, data, ...} : con, view, fields) =
    let
      fun give n = Number {ty = data, value = n}
      fun field () =
        case fields of
          [Number {value, ...}] => value
        | [v] => wrongNumber (con, v)
        | _ => stop ("the constructor " ^ con ^ " has no field")
    in
      case (view, index) of
        (B.Natural, 0) => give 0
      | (B.Natural, _) => give (field () + 1)
      | (B.Integer, 0) => give (field ())
      | (B.Integer, _) => give (~ (field ()) - 1)
      | (B.Positive, 0) => give (2 * field () + 1)
      | (B.Positive, 1) => give (2 * field ())
      | (B.Positive, _) => give 1
      | (B.BinaryNatural, 0) => give 0
      | (B.BinaryNatural, _) => give (field ())
      | (B.BinaryInteger, 0) => give 0
      | (B.BinaryInteger, 1) => give (field ())
      | (B.BinaryInteger, _) => give (~ (field ()))
      | _ => stop ("the type " ^ data ^ " has no constructors that make a number")
    end

  (* The constructor that a number is of, and its field. *)
  fun parts (view, n : IntInf.int) =
    case view of
      B.Natural => if n = 0 then (0, NONE) else (1, SOME (n - 1))
    | B.Integer => if n >= 0 then (0, SOME n) else (1, SOME (~n - 1))
    | B.Positive => if n = 1 then (2, NONE) else (if IntInf.andb (n, 1) = 1 then 0 else 1, SOME (IntInf.~>> (n, 0w1)))
    | B.BinaryNatural => if n = 0 then (0, NONE) else (1, SOME n)
    | B.BinaryInteger => if n = 0 then (0, NONE) else if n > 0 then (1, SOME n) else (2, SOME (~n))
    | _ => stop "a number is matched whose type is not held as one"

  fun numeric view =
    case view of
      SOME (B.Truth _) => NONE
    | _ => view

  fun build (c as {con, index, data, view, ...} : con) fields =
    case numeric view of
      SOME view => number (c, view, fields)
    | NONE => Cell {con = con, index = index, data = data, fields = Vector.fromList fields}

  fun construct (Machine {env, ...}) (con, vs) =
    case findCon env con of
      SOME (c as {arity, ...}) =>
        if List.length vs = arity then build c vs
        else raise Fail ("BoxEval.construct: " ^ con ^ " takes " ^ Int.toString arity ^ " fields")
    | NONE => raise Fail ("BoxEval.construct: no constructor " ^ con)

  (* ---- Waiting and going on ---- *)

  fun return (Machine {here, waits, ...}, k, v) =
    case k of
      Halt => v
    | Then {resume, up, place, ...} => (here := place; waits := up; resume v)

  fun wait (Machine {depth = most, ...}, k, place, resume) =
    let val depth = case k of Halt => 1 | Then {depth, ...} => depth + 1
    in
      if depth > most then stop ("more than " ^ Int.toString most ^ " terms wait for a value")
      else Then {resume = resume, up = k, depth = depth, place = place}
    end

  fun go (m, code, frame, k) =
    case code of
      Direct f => return (m, k, f frame)
    | Full f => f (frame, k)

  (* `code`, and `next` with its value. *)
  fun after (m, code, frame, k, place, next) =
    case code of
      Direct f => next (f frame)
    | Full f => f (frame, wait (m, k, place, next))

  (* The values of `codes`, from left to right. *)
  fun all (m, codes, frame, k, place, next) =
    let
      fun loop (codes, vs) =
        case codes of
          [] => next (List.rev vs)
        | code :: codes => after (m, code, frame, k, place, fn v => loop (codes, v :: vs))
    in loop (codes, [])
    end

  (* ---- Calls ---- *)

  val noTypes : B.ty array = Array.fromList []

  fun tick (Machine {bounded, left, ...}) =
    if bounded then (if !left <= 0 then stop "the steps that it was given are over" else left := !left - 1) else ()

  fun enter (m as Machine {here, waits, ...}, Proto {place, params, size, typeSize, captures, typeCaptures, body, ...},
             values, types, given, k) =
    let
      val () = tick m
      val vs = Array.array (size, Box)
      val ts = if typeSize = 0 then noTypes else Array.array (typeSize, B.TAny)
      fun capture i =
        if i = Vector.length captures then ()
        else (Array.update (vs, Vector.sub (captures, i), Array.sub (values, i)); capture (i + 1))
      fun captureType i =
        if i = Vector.length typeCaptures then ()
        else (Array.update (ts, Vector.sub (typeCaptures, i), Array.sub (types, i)); captureType (i + 1))
      fun param (_, []) = ()
        | param (i, a :: given) =
            (case (Vector.sub (params, i), a) of
               (ValueAt at, Value' v) => Array.update (vs, at, v)
             | (TypeAt at, Type' t) => Array.update (ts, at, t)
             | (ValueAt _, _) => stop (place ^ " is given a type where it takes a value")
             | (TypeAt _, _) => stop (place ^ " is given a value where it takes a type");
             param (i - 1, given))
    in
      capture 0;
      captureType 0;
      param (Vector.length params - 1, given);
      here := place;
      waits := k;
      go (m, body, Frame (vs, ts), k)
    end

  (* Some arguments put before `given`, which has the last first, and what is left
     where `n` are enough. *)
  fun fill (0, args, given) = (0, given, args)
    | fill (n, [], given) = (n, given, [])
    | fill (n, a :: args, given) = fill (n - 1, args, a :: given)

  fun apply (m, f, args, k) =
    case args of
      [] => return (m, k, f)
    | a :: rest =>
        (case f of
           Function (Closure {proto = proto as Proto {params, late, place, ...}, values, types, given, have}) =>
             let val (short, given, args) = fill (Vector.length params - have, args, given)
             in
               if short > 0 then
                 return (m, k, Function (Closure {proto = proto, values = values, types = types, given = given,
                                                  have = Vector.length params - short}))
               else
                 case (late, args) of
                   (NONE, []) => enter (m, proto, values, types, given, k)
                 | (NONE, _) => enter (m, proto, values, types, given, wait (m, k, place, fn f => apply (m, f, args, k)))
                 | (SOME data, _) =>
                     apply (m, Late {data = data, state = ref (Waiting (fn k => enter (m, proto, values, types, given, k)))}, args, k)
             end
         | Function (External {name, arity, run, given, have}) =>
             (case a of
                Type' _ => apply (m, f, rest, k)
              | Value' v =>
                  if have + 1 < arity then
                    apply (m, Function (External {name = name, arity = arity, run = run, given = v :: given, have = have + 1}), rest, k)
                  else
                    (tick m;
                     answer (m, name, run (List.rev (v :: given)),
                             if List.null rest then k else wait (m, k, name, fn f => apply (m, f, rest, k)))))
         | Box => return (m, k, Box)
         | Instance (n, v) =>
             (case a of
                Type' _ => apply (m, if n = 1 then v else Instance (n - 1, v), rest, k)
              | Value' _ => stop (brief v ^ " is given a value before the types that it takes"))
         | v => stop (brief v ^ " is called, which is no function"))

  and answer (m, name, a, k) =
    case a of
      Return v => return (m, k, v)
    | Call (f, vs, next) => apply (m, f, map Value' vs, wait (m, k, name, fn v => answer (m, name, next v, k)))
    | Refuse reason => stop (name ^ ": " ^ reason)

  (* ---- What is computed when it is asked for ---- *)

  (* `whole` is whether the value may not be late itself. *)
  fun ask (m as Machine {here, ...}, {state, data} : suspension, whole, k) =
    case !state of
      Done v => return (m, k, v)
    | Running => stop ("a value of the type " ^ data ^ " is asked for while it is computed")
    | Waiting run =>
        let
          fun done v = (state := Done v; return (m, k, v))
        in
          state := Running;
          run (wait (m, k, !here, fn v =>
                 case (whole, v) of
                   (true, Late s) => ask (m, s, true, wait (m, k, !here, done))
                 | _ => done v))
        end

  (* ---- Casts ---- *)

  val seen = 100

  (* Whether `v` may be of the type `t`, as far as `left` values say. *)
  fun has env left (v, t) =
    if !left <= 0 then true
    else
      let
        val () = left := !left - 1
        fun declared f = case BoxTypes.declared env t of (SOME c, ts) => f (c, ts) | _ => false
        fun abstract c = case BoxTypes.typeDecl (env, c) of SOME (B.Abstract {view = NONE, ...}) => true | _ => false
        fun every (vs, ts) = ListPair.allEq (has env left) (Vector.foldr (op ::) [] vs, ts)
        fun asked {state, data} t =
          case !state of Done v => has env left (v, t) | _ => true
      in
        case (BoxTypes.head env t, v) of
          (B.TAny, _) => true
        | (B.TVar _, _) => true
        | (_, Box) => true
        | (B.TBox, _) => false
        | (B.TArrow _, Function (Closure {proto = Proto {params, ...}, have, ...})) =>
            (case Vector.sub (params, have) of ValueAt _ => true | TypeAt _ => false)
        | (B.TArrow _, Function _) => true
        | (B.TForall _, Function (Closure {proto = Proto {params, ...}, have, ...})) =>
            (case Vector.sub (params, have) of ValueAt _ => false | TypeAt _ => true)
        | (B.TForall _, Function _) => true
        | (B.TForall _, Instance _) => true
        | (B.TLazy t, Lazy s) => asked s t
        | (_, Cell {data, con, fields, ...}) =>
            declared (fn (c, ts) => c = data andalso every (fields, BoxTypes.fields env (con, ts)) orelse abstract c)
        | (_, Number {ty, ...}) => declared (fn (c, _) => c = ty orelse abstract c)
        | (_, Real {ty, ...}) => declared (fn (c, _) => c = ty orelse abstract c)
        | (_, Text {ty, ...}) => declared (fn (c, _) => c = ty orelse abstract c)
        | (_, Opaque {ty, ...}) => declared (fn (c, _) => c = ty)
        | (_, Vector {ty, elements, ...}) =>
            declared (fn (c, ts) =>
              c = ty andalso (case ts of [t] => Vector.all (fn v => !left <= 0 orelse has env left (v, t)) elements | _ => false)
              orelse abstract c)
        | (t, Late (s as {data, ...})) => declared (fn (c, _) => c = data andalso asked s t)
        | (_, _) => declared (fn (c, _) => abstract c)
      end

  (* ---- Terms made into code ---- *)

  (* Where the variables of a function are. A variable of outside gets a place when
     it is first used, and the pair of its place there and here. *)
  datatype scope =
    Scope of
      {m : machine, place : string, decl : string, casts : int ref, up : scope option,
       values : int IntMap.map ref, size : int ref, captures : (int * int) list ref,
       types : int IntMap.map ref, typeSize : int ref, typeCaptures : (int * int) list ref}

  fun scope (m, place, decl, casts, up) =
    Scope
      {m = m, place = place, decl = decl, casts = casts, up = up, values = ref IntMap.empty, size = ref 0, captures = ref [],
       types = ref IntMap.empty, typeSize = ref 0, typeCaptures = ref []}

  fun new (places, size, v) =
    let val at = !size
    in places := IntMap.insert (!places, v, at); size := at + 1; at
    end

  fun bind (Scope {values, size, ...}, v) = new (values, size, v)
  fun bindType (Scope {types, typeSize, ...}, v) = new (types, typeSize, v)

  fun find (Scope {values, size, captures, up, ...}, v) =
    case (IntMap.find (!values, v), up) of
      (SOME at, _) => at
    | (NONE, SOME up) =>
        let
          val outside = find (up, v)
          val at = new (values, size, v)
        in captures := (outside, at) :: !captures; at
        end
    | (NONE, NONE) => stop ("the variable " ^ Int.toString v ^ " is not bound")

  fun findType (Scope {types, typeSize, typeCaptures, up, ...}, v) =
    case (IntMap.find (!types, v), up) of
      (SOME at, _) => at
    | (NONE, SOME up) =>
        let
          val outside = findType (up, v)
          val at = new (types, typeSize, v)
        in typeCaptures := (outside, at) :: !typeCaptures; at
        end
    | (NONE, NONE) => stop ("the type variable " ^ Int.toString v ^ " is not bound")

  (* The type `t` as a call has it. *)
  fun typeCode s t : frame -> B.ty =
    case (t, IntSet.toList (BoxTypes.freeVars t)) of
      (_, []) => (fn _ => t)
    | (B.TVar v, _) => let val at = findType (s, v) in fn Frame (_, ts) => Array.sub (ts, at) end
    | (_, vs) =>
        let val places = map (fn v => (v, findType (s, v))) vs
        in
          fn Frame (_, ts) =>
            BoxTypes.substitute (IntMap.fromList (map (fn (v, at) => (v, Array.sub (ts, at))) places), t)
        end

  (* A term that is a function once it has its types, so that waiting for them
     changes nothing but what the casts in it know. *)
  fun isFunction e =
    case e of
      B.Fn {params, body, ...} =>
        List.exists (fn B.ValueParam _ => true | B.TypeParam _ => false) params orelse isFunction body
    | B.Fix {body = B.Var _, ...} => true
    | B.Fix {body, ...} => isFunction body
    | _ => false

  fun isDirect (Direct _) = true
    | isDirect (Full _) = false

  fun direct (Direct f) = f
    | direct (Full _) = raise Fail "BoxEval.direct"

  (* A function as code: where a frame of outside has what it uses. *)
  type made = {proto : proto, from : int vector, typeFrom : int vector}

  fun captured ({from, ...} : made, Frame (vs, _)) =
    Array.tabulate (Vector.length from, fn i => Array.sub (vs, Vector.sub (from, i)))

  fun capturedTypes ({typeFrom, ...} : made, Frame (_, ts)) =
    if Vector.length typeFrom = 0 then noTypes
    else Array.tabulate (Vector.length typeFrom, fn i => Array.sub (ts, Vector.sub (typeFrom, i)))

  (* An argument as code. *)
  datatype give = GiveValue of code | GiveType of frame -> B.ty

  fun arrows env t =
    case BoxTypes.head env t of
      B.TArrow _ => true
    | B.TForall (_, t) => arrows env t
    | _ => false

  fun foralls env t =
    case BoxTypes.head env t of
      B.TForall (_, t) => 1 + foralls env t
    | _ => 0

  fun instance (0, v) = v
    | instance (n, v) = Instance (n, v)

  fun code (s as Scope {m = m as Machine {env, ...}, place, decl, casts, ...}) e =
    case e of
      B.Var v => let val at = find (s, v) in Direct (fn Frame (vs, _) => Array.sub (vs, at)) end
    | B.Const c => constant (m, c)
    | B.Literal (l, t) =>
        let
          val ty = case BoxTypes.declared env t of (SOME c, _) => c | _ => stop "a literal of a type without a name"
          val v =
            case l of
              B.Number n => Number {ty = ty, value = n}
            | B.Real w => Real {ty = ty, value = B.realOfBits w}
            | B.Text text => Text {ty = ty, value = text}
        in Direct (fn _ => v)
        end
    | B.Box => Direct (fn _ => Box)
    | B.Fn {params, body, ...} =>
        if isFunction e then
          let val f as {proto, ...} = closure (s, place, params, body, NONE)
          in
            Direct (fn frame =>
              Function (Closure {proto = proto, values = captured (f, frame), types = capturedTypes (f, frame), given = [], have = 0}))
          end
        else
          (* a value for every type: it is computed here, its types unknown *)
          let
            val n = List.length params
            val () = List.app (fn B.TypeParam {var, ...} => ignore (bindType (s, var)) | B.ValueParam _ => ()) params
          in
            case code s body of
              Direct f => Direct (fn frame => Instance (n, f frame))
            | Full f => Full (fn (frame, k) => f (frame, wait (m, k, place, fn v => return (m, k, Instance (n, v)))))
          end
    | B.App (f, args) =>
        let
          val f = code s f
          val args = map (fn B.ValueArg e => GiveValue (code s e) | B.TypeArg t => GiveType (typeCode s t)) args
          fun atOnce (GiveValue (Direct f)) = SOME (Value' o f)
            | atOnce (GiveType f) = SOME (Type' o f)
            | atOnce _ = NONE
          val gives = List.mapPartial atOnce args
          fun loop (args, given, frame, k, next) =
            case args of
              [] => next (List.rev given)
            | GiveType t :: args => loop (args, Type' (t frame) :: given, frame, k, next)
            | GiveValue e :: args => after (m, e, frame, k, place, fn v => loop (args, Value' v :: given, frame, k, next))
        in
          case (f, List.length gives = List.length args) of
            (Direct f, true) => Full (fn (frame, k) => apply (m, f frame, map (fn give => give frame) gives, k))
          | _ =>
              Full (fn (frame, k) => after (m, f, frame, k, place, fn f =>
                loop (args, [], frame, k, fn args => apply (m, f, args, k))))
        end
    | B.Let {binder = {var, ...}, value, body} =>
        let
          val value = code s value
          val at = bind (s, var)
          val body = code s body
          fun set (Frame (vs, _), v) = Array.update (vs, at, v)
        in
          case (value, body) of
            (Direct f, Direct g) => Direct (fn frame => (set (frame, f frame); g frame))
          | (Direct f, Full g) => Full (fn (frame, k) => (set (frame, f frame); g (frame, k)))
          | (Full f, _) => Full (fn (frame, k) => f (frame, wait (m, k, place, fn v => (set (frame, v); go (m, body, frame, k)))))
        end
    | B.Con {con, fields, ...} =>
        (case findCon env con of
           NONE => stop ("the constructor " ^ con ^ " is not declared")
         | SOME c =>
             let
               val fields = map (code s) fields
               val build = build c
             in
               if List.null fields then let val v = build [] in Direct (fn _ => v) end
               else if List.all isDirect fields then
                 let val fields = map direct fields in Direct (fn frame => build (map (fn f => f frame) fields)) end
               else Full (fn (frame, k) => all (m, fields, frame, k, place, fn vs => return (m, k, build vs)))
             end)
    | B.Match {subject, branches, default, ...} => match (s, code s subject, branches, default)
    | B.Field {con, index, subject} =>
        (case findCon env con of
           NONE => stop ("the constructor " ^ con ^ " is not declared")
         | SOME {coinductive, data, ...} =>
             let
               val subject = code s subject
               fun field v =
                 case v of
                   Cell {con = c, fields, ...} =>
                     if c = con then Vector.sub (fields, index)
                     else stop ("a field of " ^ con ^ " is asked of " ^ brief v)
                 | _ => stop ("a field of " ^ con ^ " is asked of " ^ brief v)
             in
               case (subject, coinductive) of
                 (Direct f, false) => Direct (field o f)
               | _ =>
                   Full (fn (frame, k) => after (m, subject, frame, k, place, fn v =>
                     head (m, v, k, place, fn v => return (m, k, field v))))
             end)
    | B.Fix {functions, body} => recursive (s, functions, body, fn _ => NONE)
    | B.Cofix {functions, body} =>
        recursive (s, functions, body, fn t =>
          case BoxTypes.declared env t of
            (SOME c, _) => SOME c
          | _ => stop "a corecursive value of a type without a name")
    | B.Array {ty, elements, default} =>
        let
          val ty = case BoxTypes.declared env ty of (SOME c, _) => c | _ => stop "an array of a type without a name"
          val n = List.length elements
          val codes = map (code s) (elements @ (case default of SOME e => [e] | NONE => []))
          fun make vs =
            Vector {ty = ty, elements = Vector.fromList (List.take (vs, n)),
                    default = (case List.drop (vs, n) of v :: _ => SOME v | [] => NONE)}
        in
          if List.all isDirect codes then
            let val codes = map direct codes in Direct (fn frame => make (map (fn f => f frame) codes)) end
          else Full (fn (frame, k) => all (m, codes, frame, k, place, fn vs => return (m, k, make vs)))
        end
    | B.Delay e =>
        let val f as {proto, ...} = closure (s, place, [], e, NONE)
        in
          Direct (fn frame =>
            let
              val values = captured (f, frame)
              val types = capturedTypes (f, frame)
            in Lazy {data = "lazy", state = ref (Waiting (fn k => enter (m, proto, values, types, [], k)))}
            end)
        end
    | B.Force e =>
        let val e = code s e
        in
          Full (fn (frame, k) => after (m, e, frame, k, place,
            fn Lazy s => ask (m, s, false, k)
             | v => stop (brief v ^ " is forced, which is not lazy")))
        end
    | B.Cast {to, subject, ...} =>
        let
          val subject = code s subject
          val () = casts := !casts + 1
          val which = " (cast " ^ Int.toString (!casts) ^ " of " ^ decl ^ ")"
        in
          case BoxTypes.head env to of
            B.TAny => subject
          | _ =>
              let
                val to = typeCode s to
                fun check frame v =
                  let val t = to frame
                  in
                    if has env (ref seen) (v, t) then v
                    else stop (brief v ^ " is cast to " ^ BoxText.showType t ^ ", and is not of that type" ^ which)
                  end
              in
                case subject of
                  Direct f => Direct (fn frame => check frame (f frame))
                | Full f => Full (fn (frame, k) => f (frame, wait (m, k, place, fn v => return (m, k, check frame v))))
              end
        end
    | B.Unreachable _ => Direct (fn _ => stop "it comes to a place that no run comes to")

  (* `v` with nothing late at its head, and `next` with it. *)
  and head (m, v, k, place, next) =
    case v of
      Late {state = ref (Done v), ...} => next v
    | Late s => ask (m, s, true, wait (m, k, place, next))
    | v => next v

  (* A function made into code, with where what it uses from outside is. *)
  and closure (s as Scope {m, decl, casts, ...}, place, params, body, late) =
    let
      val inner as Scope {size, typeSize, captures, typeCaptures, ...} = scope (m, place, decl, casts, SOME s)
      val params =
        Vector.fromList
          (map (fn B.ValueParam {var, ...} => ValueAt (bind (inner, var)) | B.TypeParam {var, ...} => TypeAt (bindType (inner, var))) params)
      val body = code inner body
      val proto =
        Proto {place = place, params = params, size = !size, typeSize = !typeSize, body = body, late = late,
               captures = Vector.fromList (map #2 (!captures)), typeCaptures = Vector.fromList (map #2 (!typeCaptures))}
    in {proto = proto, from = Vector.fromList (map #1 (!captures)), typeFrom = Vector.fromList (map #1 (!typeCaptures))}
    end

  (* Functions that name each other: each closure is made first, and gets what it uses
     when all of them are in the frame. *)
  and recursive (s as Scope {m, decl, ...}, functions : B.exp B.function list, body, late) =
    let
      val places = map (fn {var, ...} => bind (s, var)) functions
      val made =
        map (fn {name, var, params, result, body, ...} =>
               closure (s, decl ^ ", at " ^ name ^ "." ^ Int.toString var, params, body, late result))
          functions
      fun value (proto as Proto {params, late, ...}, values, types) =
        case (late, Vector.length params) of
          (SOME data, 0) => Late {data = data, state = ref (Waiting (fn k => enter (m, proto, values, types, [], k)))}
        | _ => Function (Closure {proto = proto, values = values, types = types, given = [], have = 0})
      fun define (frame as Frame (vs, _)) =
        let
          val values =
            ListPair.map
              (fn (at, f as {proto, from, ...}) =>
                 let val values = Array.array (Vector.length from, Box)
                 in Array.update (vs, at, value (proto, values, capturedTypes (f, frame))); values
                 end)
              (places, made)
        in
          ListPair.app
            (fn ({from, ...}, values) => Vector.appi (fn (i, at) => Array.update (values, i, Array.sub (vs, at))) from)
            (made, values)
        end
    in
      case code s body of
        Direct f => Direct (fn frame => (define frame; f frame))
      | Full f => Full (fn (frame, k) => (define frame; f (frame, k)))
    end

  and match (s as Scope {m = m as Machine {env, ...}, place, ...}, subject, branches : B.exp B.branch list, default) =
    let
      val default = Option.map (code s) default
      val infos =
        map (fn {con, binders, body} =>
               case findCon env con of
                 NONE => stop ("the constructor " ^ con ^ " is not declared")
               | SOME c => (c, (map (fn {var, ...} => bind (s, var)) binders, code s body)))
          branches
      val view = case infos of ({view, ...}, _) :: _ => numeric view | [] => NONE
      val data = case infos of ({data, ...}, _) :: _ => data | [] => ""
      val coinductive = List.exists (fn ({coinductive, ...}, _) => coinductive) infos orelse List.null infos
      val table =
        let val a = Array.array (List.foldl (fn (({index, ...}, _), n) => Int.max (n, index + 1)) 0 infos, NONE)
        in List.app (fn ({index, ...}, b) => Array.update (a, index, SOME b)) infos; Array.vector a
        end
      fun wrong v =
        if List.null infos then stop ("a match without branches is on " ^ brief v)
        else stop ("a match of " ^ data ^ " is on " ^ brief v)
      fun other v = case default of SOME code => code | NONE => wrong v
      fun branch (index, v) = if index < Vector.length table then Vector.sub (table, index) else NONE
      (* what to go on with, once the binders are set *)
      fun choose (Frame (vs, _), v) =
        case v of
          Cell {index, data = d, fields, ...} =>
            if d <> data andalso data <> "" then wrong v
            else
              (case branch (index, v) of
                 SOME (ats, code) =>
                   (List.foldl (fn (at, i) => (Array.update (vs, at, Vector.sub (fields, i)); i + 1)) 0 ats; code)
               | NONE => other v)
        | Number {ty, value} =>
            (case (ty = data, view) of
               (true, SOME view) =>
                 let val (index, field) = parts (view, value)
                 in
                   case (branch (index, v), field) of
                     (SOME (([at], code)), SOME n) => (Array.update (vs, at, Number {ty = innerOf index, value = n}); code)
                   | (SOME (_, code), _) => code
                   | (NONE, _) => other v
                 end
             | _ => if data = "" then other v else wrong v)
        | Box => stop "a match is on what is left of a proof or of a type"
        | _ => if data = "" then other v else wrong v
      and innerOf index =
        case List.find (fn ({index = i, ...} : con, _) => i = index) infos of
          SOME ({inner, ...}, _) => inner
        | NONE => ""
      val codes = Option.getOpt (Option.map (fn c => [c]) default, []) @ map (#2 o #2) infos
    in
      case (subject, coinductive, List.all isDirect codes) of
        (Direct f, false, true) => Direct (fn frame => direct (choose (frame, f frame)) frame)
      | (Direct f, false, false) => Full (fn (frame, k) => go (m, choose (frame, f frame), frame, k))
      | _ =>
          Full (fn (frame, k) => after (m, subject, frame, k, place, fn v =>
            head (m, v, k, place, fn v => go (m, choose (frame, v), frame, k))))
    end

  and constant (m as Machine {env, constants, externs, ...}, c) =
    let
      val state =
        case StringTable.find (constants, c) of
          SOME state => state
        | NONE => let val state = ref Unknown in StringTable.insert (constants, c, state); state end
      (* a value that calls nothing, made when it is first used *)
      fun once make =
        Direct (fn _ =>
          case !state of
            Known v => v
          | _ => let val v = make () in state := Known v; v end)
      fun missing (what, t) =
        let val why = what ^ c ^ ", which nothing makes"
        in
          once (fn () =>
            if arrows env t then
              Function (External {name = c, arity = 1, given = [], have = 0, run = fn _ => raise Stopped ("it calls the " ^ why)})
            else stop ("it uses the " ^ why))
        end
    in
      case BoxTypes.constant (env, c) of
        SOME (B.Define {body, ...}) =>
          let
            fun compiled () =
              let
                val s as Scope {size, typeSize, ...} = scope (m, c, c, ref 0, NONE)
                val body = code s body
              in (body, Frame (Array.array (!size, Box), Array.array (!typeSize, B.TAny)))
              end
          in
            if isFunction body then once (fn () => let val (f, frame) = compiled () in direct f frame end)
            else
              Full (fn (_, k) =>
                case !state of
                  Known v => return (m, k, v)
                | Computing => stop ("the constant " ^ c ^ " is needed for its own value")
                | Unknown =>
                    let
                      val Machine {here, waits, ...} = m
                      val k' = wait (m, k, !here, fn v => (state := Known v; return (m, k, v)))
                      val () = state := Computing
                      val () = (here := c; waits := k')
                      val (body, frame) = compiled ()
                    in go (m, body, frame, k')
                    end)
          end
      | SOME (B.Extern {ty, symbol, ...}) =>
          (case externs m {symbol = symbol, ty = ty} of
             NONE => missing ("extern ", ty)
           | SOME {arity = 0, run} =>
               Full (fn (_, k) =>
                 case !state of
                   Known v => return (m, k, v)
                 | _ =>
                     answer (m, c, run [], wait (m, k, c, fn v =>
                       let val v = instance (foralls env ty, v) in state := Known v; return (m, k, v) end)))
           | SOME {arity, run} =>
               once (fn () => Function (External {name = c, arity = arity, run = run, given = [], have = 0})))
      | SOME (B.Axiom {ty, ...}) => missing ("axiom ", ty)
      | _ => stop ("the constant " ^ c ^ " is not declared")
    end

  (* ---- Runs ---- *)

  fun outcome (Machine {here, waits, ...}, place, f) =
    let
      val () = (here := place; waits := Halt)
      fun trace (n, k) =
        case k of
          Then {up, place, ...} => if n = 0 then [] else place :: trace (n - 1, up)
        | Halt => []
    in Value (f ()) handle Stopped reason => Stop {reason = reason, place = !here, trace = trace (100, !waits)}
    end

  fun evaluate m e =
    outcome (m, "main", fn () =>
      let
        val s as Scope {size, typeSize, ...} = scope (m, "main", "main", ref 0, NONE)
        val e = code s e
      in go (m, e, Frame (Array.array (!size, Box), Array.array (!typeSize, B.TAny)), Halt)
      end)

  fun run (m as Machine {program = {main, ...}, ...}) =
    case main of
      SOME e => evaluate m e
    | NONE => raise Fail "BoxEval.run: the program has no term of its own"

  fun force m n v =
    let
      val left = ref n
      fun go v =
        if !left <= 0 then ()
        else
          (left := !left - 1;
           case v of
             Late s => go' (ask (m, s, true, Halt))
           | Lazy s => go' (ask (m, s, false, Halt))
           | _ => go' v)
      and go' v =
        case v of
          Cell {fields, ...} => Vector.app go fields
        | Vector {elements, ...} => Vector.app go elements
        | Instance (_, v) => go v
        | Late _ => go v
        | Lazy _ => go v
        | _ => ()
    in outcome (m, "main", fn () => (go v; v))
    end
end
