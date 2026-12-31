(* Rules that LambdaLint and MidLint share (linting roadmap, M4; docs/ir.md,
   What a Lambda keeps, What a Mid keeps), each answering what is wrong,
   NONE where nothing is:
   * a constant's kind agrees with its type -- an int's CInt, a word's
     CWord, ... -- and its value is in the type's range (an int's 63 bits,
     an Int64.int's 64, a word's and a Word64.word's from 0, a char's 8);
     open_layout's descriptor, a CInt given its datatype, is the one
     exception, which the lints take as that primitive's argument;
   * a primitive's type at a use is an instance of its description's
     (PrimTys, which runeisa reads from src/isa): each type variable stands
     for one type throughout, a type name the compiler builds in is itself
     and unit the empty tuple, and a name it does not (option, order,
     Word32.word, the Basis's) stands for any type; the compiler's own
     primitives, which no VM has, are checked by their own rules;
   * an exception's payload (MkExn) has the type of its argument (Ty.exnArgOf:
     the elaborator's, or a copy's that the pass which made it registered
     at the copy's types, or one's a pass put where it was at other types);
   * a cast the compiler makes is of its origin's kind: functor_cast, a
     record slot's, to or from any (the erased type, Ty.any: D12 of the
     mid-proposals roadmap); dynamic_cast, a dynamic module's slot, to or
     from any; open_cast, an open constructor's, to or from unit, a tuple of
     units (Ty.flatArg) or a flat datatype (Ty.flat); the program's own
     unsafe_cast is anything but a cast of a suspension to what is none,
     which is a force forgotten (docs/ir.md, Suspensions; the haskell98
     roadmap's D4);
   * a value of the erased type is made only by a cast and used only by
     one (anyUse): a primitive that is no cast gives one only as what it
     takes out of what holds it (a ref, an array, a vector, a suspension:
     its description's result a variable that a parameter has inside a
     type), and is given one only as what it puts in such a holder, or in
     the suspension it updates (thunk_self_update) -- never one it compares
     or makes of its own, nor where its description names a type;
   * unreachable, the compiler's primitive of a branch that cannot happen,
     takes no argument and gives any type;
   * open_fits tests two ints, open_layout is given a datatype's constant
     and gives an int, and functor_marker gives the types of a call of a
     functor, a pair of tuples, of no argument; global_read gives a value
     of its argument's type. *)
structure IrRules =
struct
  fun pow2 n = IntInf.pow (IntInf.fromInt 2, n)
  val int63Min = IntInf.~ (pow2 62)
  val int63Max = IntInf.- (pow2 62, IntInf.fromInt 1)
  val int64Min = IntInf.~ (pow2 63)
  val int64Max = IntInf.- (pow2 63, IntInf.fromInt 1)
  val word64Max = IntInf.- (pow2 64, IntInf.fromInt 1)
  val zero = IntInf.fromInt 0

  (* a constant of type t: what is wrong with it *)
  fun const (c : Literal.const, t : Ty.ty) : string option =
    let
      val st = case Ty.view t of Ty.Con (s, _, []) => s | _ => ~1
      fun within (v, lo, hi) = IntInf.>= (v, lo) andalso IntInf.<= (v, hi)
      (* what is wrong, made only where something is: a char past 255 has
         no character to print *)
      fun shown () = case c of
                       Literal.CChar ch => if ch >= 0 andalso ch <= 255 then Literal.toString c else "char " ^ Int.toString ch
                     | _ => Literal.toString c
      fun kind (okStamp, ok) =
        if not (okStamp st) then SOME ("a constant " ^ shown () ^ " of type " ^ Ty.toString t)
        else if ok then NONE
        else SOME ("the constant " ^ shown () ^ " out of the range of " ^ Ty.toString t)
      fun exact (tc : Types.tycon) = fn s => s = #stamp tc
    in
      case c of
        (* (an int's and a word's bits are the target's: 63, or 64 with --int-bits=64) *)
        Literal.CInt i =>
          kind (exact Types.intTycon, if !Target.intBits = 64 then within (i, int64Min, int64Max) else within (i, int63Min, int63Max))
      | Literal.CWord w =>
          kind (exact Types.wordTycon, within (w, zero, if !Target.intBits = 64 then word64Max else int64Max))
      | Literal.CInt64 i => kind (Types.isInt64Stamp, within (i, int64Min, int64Max))
      | Literal.CWord64 w => kind (Types.isWord64Stamp, within (w, zero, word64Max))
      | Literal.CReal _ => kind (exact Types.realTycon, true)
      | Literal.CString _ => kind (exact Types.stringTycon, true)
      | Literal.CChar ch => kind (exact Types.charTycon, ch >= 0 andalso ch <= 255)
    end

  (* the compiler's own primitives, whose rules are their own *)
  val casts = ["functor_cast", "dynamic_cast", "open_cast"]
  fun own (name : string) =
    List.exists (fn p => p = name) ("functor_marker" :: "open_fits" :: "open_layout" :: "unreachable" :: "eq_walk" :: "global_read" :: casts)
  (* the primitive whose rules one of the compiler's own keeps: eq_walk,
     the runtime's walk that Simplify's equality gives a comparison to,
     is poly_eq (Lower makes it one), which Simplify does not make a call
     of an equality function again *)
  fun described (name : string) : string = if name = "eq_walk" then "poly_eq" else name

  (* the built-in type a description's name is, by its stamp: NONE for one
     that stands for any type *)
  val builtins : int StringMap.map =
    List.foldl (fn (c : Types.tycon, m) => StringMap.insert (m, #name c, #stamp c)) StringMap.empty Types.builtinTycons
  fun builtin (name : string) : int option = StringMap.find (builtins, name)

  (* a primitive's use at type t, against its description: what is wrong *)
  fun prim (name : string, t : Ty.ty) : string option =
    if described name <> name then prim (described name, t)
    else if own name then NONE
    else
          case PrimTys.find name of
            NONE => SOME ("primitive " ^ name ^ " has no description")
          | SOME (params, result) =>
              let
                val vars : (int * Ty.ty) list ref = ref []
                exception No
                fun go (d : PrimTys.ty, u : Ty.ty) : unit =
                  case d of
                    PrimTys.Var i =>
                      (case List.find (fn (j, _) => i = j) (!vars) of
                         SOME (_, u') => if Ty.equal (u, u') then () else raise No
                       | NONE => vars := (i, u) :: !vars)
                  | PrimTys.Con ("unit", []) => if Ty.equal (u, Ty.unit) then () else raise No
                  | PrimTys.Con (n, args) =>
                      (case builtin n of
                         NONE => ()
                       | SOME s =>
                           let
                             fun same s' =
                               s = s'
                               orelse (n = "Int64.int" andalso Types.isInt64Stamp s')
                               orelse (n = "Word64.word" andalso Types.isWord64Stamp s')
                               orelse (n = "IntInf.int" andalso Types.isIntInfStamp s')
                           in
                             case Ty.view u of
                               Ty.Con (s', _, us) =>
                                 if same s' andalso List.length args = List.length us then ListPair.app go (args, us) else raise No
                             | _ => raise No
                           end)
                  | PrimTys.Tuple ds =>
                      (case Ty.view u of
                         Ty.Tuple us => if List.length ds = List.length us then ListPair.app go (ds, us) else raise No
                       | _ => raise No)
                  | PrimTys.Arrow (a, b) =>
                      (case Ty.view u of
                         Ty.Arrow (a', b') => (go (a, a'); go (b, b'))
                       | _ => raise No)
                val whole = PrimTys.Arrow (case params of [p] => p | ps => PrimTys.Tuple ps, result)
              in
                (go (whole, t); NONE)
                handle No => SOME ("primitive " ^ name ^ " at " ^ Ty.toString t ^ ", which is no instance of its description")
              end

  (* an exception's payload of type got, the exception the stamp declares:
     what is wrong *)
  fun payload (stamp : int, got : Ty.ty) : string option =
    case Ty.exnArgOf stamp of
      NONE => NONE
    | SOME arg =>
        let val want = getOpt (arg, Ty.unit)
        in
          if Ty.equal (got, want) then NONE
          else SOME ("an exception's payload has type " ^ Ty.toString got ^ " where its argument is " ^ Ty.toString want)
        end

  (* a cast the compiler makes, by its primitive, from d to c: what is
     wrong *)
  fun isUnit t = Ty.equal (t, Ty.unit)
  val isAny = Ty.isAny
  fun isFlat t =
    case Ty.view t of
      Ty.Con (s, _, []) => isSome (Ty.flatOf s)
    | Ty.Tuple ts => List.all isUnit ts
    | _ => false
  fun cast (name : string, t : Ty.ty) : string option =
    if not (List.exists (fn c => c = name) casts) then NONE
    else
    case Ty.view t of
      Ty.Arrow (d, c) =>
        let
          fun need ok what = if ok then NONE else SOME ("a " ^ name ^ " from " ^ Ty.toString d ^ " to " ^ Ty.toString c ^ ", " ^ what)
        in
          case name of
            "functor_cast" => need (isAny d orelse isAny c) "neither any"
          | "dynamic_cast" => need (isAny d orelse isAny c) "neither any"
          | "open_cast" => need (isFlat d orelse isFlat c) "neither unit nor flat"
          | _ => NONE
        end
    | _ => SOME ("a " ^ name ^ " of type " ^ Ty.toString t)

  (* unreachable at type t: of no argument, so of unit, and of any result *)
  fun unreachable (name : string, t : Ty.ty) : string option =
    if name <> "unreachable" then NONE
    else
      case Ty.view t of
        Ty.Arrow (d, _) => if isUnit d then NONE else SOME ("an unreachable of type " ^ Ty.toString t ^ ", given an argument")
      | _ => SOME ("an unreachable of type " ^ Ty.toString t)

  (* the primitives of the functors' code, and global_read, at type t *)
  fun marker (name : string, t : Ty.ty) : string option =
    let
      fun need ok = if ok then NONE else SOME ("the primitive " ^ name ^ " of type " ^ Ty.toString t)
    in
      case (name, Ty.view t) of
        ("open_fits", _) => need (Ty.equal (t, Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)))
      | ("open_layout", Ty.Arrow (d, c)) =>
          need (Ty.equal (c, Ty.int) andalso (case Ty.view d of Ty.Con (s, _, _) => isSome (Ty.datatypeOf s) | _ => false))
      | ("open_layout", _) => need false
      | ("functor_marker", Ty.Arrow (d, c)) =>
          need (isUnit d
                andalso (case Ty.view c of
                           Ty.Tuple (ts as [_, _]) => List.all (fn t => case Ty.view t of Ty.Tuple _ => true | _ => false) ts
                         | _ => false))
      | ("functor_marker", _) => need false
      | ("global_read", Ty.Arrow (d, c)) => need (Ty.equal (d, c))
      | ("global_read", _) => need false
      | _ => NONE
    end

  (* a primitive's use at type t, where it gives or is given a value of
     the erased type: what is wrong (the header's rule). A cast and
     unreachable may; another, as its description says *)
  fun anyUse (name : string, t : Ty.ty) : string option =
    if described name <> name then anyUse (described name, t)
    else if name = "unsafe_cast" orelse name = "unreachable" orelse List.exists (fn c => c = name) casts then NONE
    else
      case Ty.view t of
        Ty.Arrow (d, c) =>
          let
            val (params, result) = case PrimTys.find name of SOME desc => desc | NONE => ([], PrimTys.Tuple [])
            val args = case (params, Ty.view d) of
                         ([_], _) => [d]
                       | (_, Ty.Tuple ds) => ds
                       | _ => [d]
            fun occurs (i, u) =
              case u of
                PrimTys.Var j => i = j
              | PrimTys.Con (_, us) => List.exists (fn u => occurs (i, u)) us
              | PrimTys.Tuple us => List.exists (fn u => occurs (i, u)) us
              | PrimTys.Arrow (a, b) => occurs (i, a) orelse occurs (i, b)
            (* variable i of the description inside a type of u: what u holds *)
            fun inside (i, u) = case u of PrimTys.Var _ => false | _ => occurs (i, u)
            (* its result, a variable a parameter holds: taken out *)
            val takesOut = case result of PrimTys.Var i => List.exists (fn p => inside (i, p)) params | _ => false
            (* its kth parameter, a variable its result or another parameter
               holds: put in *)
            fun putsIn k =
              name = "thunk_self_update"
              orelse k < List.length params
                     andalso (case List.nth (params, k) of
                                PrimTys.Var i =>
                                  inside (i, result)
                                  orelse List.exists (fn (j, p) => j <> k andalso inside (i, p))
                                                     (ListPair.zip (List.tabulate (List.length params, fn j => j), params))
                              | _ => false)
            fun given ([], _) = NONE
              | given (a :: rest, k) =
                  if isAny a andalso not (putsIn k)
                  then SOME ("primitive " ^ name ^ " at " ^ Ty.toString t ^ " is given a value of type any, which only a cast is")
                  else given (rest, k + 1)
          in
            if isAny c andalso not takesOut
            then SOME ("primitive " ^ name ^ " at " ^ Ty.toString t ^ " makes a value of type any, which only a cast does")
            else given (args, 0)
          end
      | _ => NONE

  (* the program's cast at type t, which gives no suspension what is none *)
  fun isSusp t = case Ty.view t of Ty.Con (s, _, _) => s = #stamp Types.suspTycon | _ => false
  fun leavesSusp (name : string, t : Ty.ty) : string option =
    if name <> "unsafe_cast" then NONE
    else
      case Ty.view t of
        Ty.Arrow (d, c) =>
          if isSusp d andalso not (isSusp c)
          then SOME ("a cast from " ^ Ty.toString d ^ " to " ^ Ty.toString c ^ ", which is no suspension: a force forgotten")
          else NONE
      | _ => NONE

  (* a primitive's use at type t: what is wrong with it, by its description
     (prim), for a cast the compiler makes by its origin's rule (cast), for
     the program's by leavesSusp, for unreachable by its own rule, for the
     functors' code by marker, and for every one by the erased type's
     (anyUse).
     What was found right once is not looked at again: a primitive is used
     at few types, again and again, and a type is one node (Ty is
     hash-consed), whose id keys the uses found right *)
  val checked : string list StampTable.table = StampTable.table 256
  val () = CompilerState.tableRoot ("IrRules.checked", checked)
  fun use (name : string, t : Ty.ty) : string option =
    let val seen = getOpt (StampTable.find (checked, Ty.id t), [])
    in
      if List.exists (fn n => n = name) seen then NONE
      else
        case List.foldl (fn (rule, NONE) => rule (name, t) | (_, wrong) => wrong) NONE [prim, cast, leavesSusp, unreachable, marker, anyUse] of
          NONE => (StampTable.insert (checked, Ty.id t, name :: seen); NONE)
        | wrong => wrong
    end
end
