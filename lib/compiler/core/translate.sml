(* Translation from the elaborated AST to the Lambda IR. *)
structure Translate =
struct
  open Ast Lambda

  fun bug (sp, msg) = Error.bug (msg ^ " at " ^ Source.describe sp)

  fun sconConst sc = MatchComp.sconConst sc

  (* Domain type constructor of an operator: that of the first component for
     binary operators. *)
  fun operandTycon (t : Types.ty) : Types.tycon =
    let
      val opnd =
        case Types.resolve t of
          Types.TArrow (Types.TRecord ((_, a) :: _), _) => a
        | Types.TArrow (a, _) => a
        | _ => Error.bug "builtin operator without arrow type"
    in
      case Types.resolve opnd of
        (* concat: the operand is a list of strings *)
        Types.TCon (c, [a]) =>
          if #stamp c = #stamp Types.listTycon
          then (case Types.resolve a of Types.TCon (c', _) => c' | _ => Types.stringTycon)
          else c
      | Types.TCon (c, _) => c
      | _ => Types.intTycon    (* unconstrained: defaulted *)
    end

  (* Resolve a builtin operator at its instantiated type to a primitive. *)
  fun builtinPrim (name : string, ty : Types.ty) : string =
    case name of
      "=" => "poly_eq"
    | "<>" => "poly_eq"
    | ":=" => "ref_set"
    | "!" => "ref_get"
    | _ =>
        let val tc = operandTycon ty
        in
          case Overload.implOf (tc, name) of
            SOME (Overload.Prim prim) => prim
          | _ => Error.bug ("operator " ^ name ^ " at type " ^ #name tc)
        end

  (* The top-level variable that implements an overloaded operator at a type
     registered with _overload, if that is where the operator resolved to. *)
  fun builtinGlobal (name : string, ty : Types.ty) : int option =
    case name of
      "=" => NONE | "<>" => NONE | ":=" => NONE | "!" => NONE
    | _ => (case Overload.implOf (operandTycon ty, name) of
              SOME (Overload.Global g) => SOME g
            | _ => NONE)

  (* Variables bound to a primitive, `val op + = _prim "int_add" : int * int -> int`,
     or to such a variable, `val size = String.size`, by stamp. An application
     of one is translated like an application of the primitive itself; the
     variable still gets its closure, for the uses that are not applications. *)
  val primAliases : string IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Translate.primAliases", primAliases)

  (* Compiler.addPrettyPrinter (docs/repl.md, Printers of one's own): where
     the REPL compiles, the global of RuneShow.addPrinterAt, which an
     application of it becomes, given the name of the type its printer
     prints; and that name of a type name's stamp, the same from session to
     session (UnitBasis.stableName). Elsewhere it does nothing. *)
  val printerTarget : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Translate.printerTarget", printerTarget)
  val printerKey : (int -> string option) ref = ref (fn _ => NONE)
  val () = CompilerState.cellRoot ("Translate.printerKey", printerKey)

  (* the stamp of the type a printer of addPrettyPrinter's type prints *)
  fun printedTycon (t : Types.ty) : int option =
    let
      fun arrow t = case Types.prune t of Types.TArrow (a, b) => SOME (a, b) | _ => NONE
    in
      case arrow t of
        SOME (pp, _) =>
          (case Option.mapPartial (arrow o #2) (arrow pp) of
             SOME (_, rest) =>
               (case arrow rest of
                  SOME (b, _) => (case Types.prune b of Types.TCon (c, _) => SOME (#stamp c) | _ => NONE)
                | NONE => NONE)
           | NONE => NONE)
      | NONE => NONE
    end

  (* The name a function was given in the source, by the stamp of its
     parameter, which belongs to that function alone. The code generator puts
     it in the bytecode, where it is what a disassembly and a stack trace show
     (docs/bytecode.md, the function table); a function that no binding names
     keeps `fn`.
     `structPath` is the structures being translated, innermost first, so that
     the name is the one a reader would write. *)
  val funNames : string IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Translate.funNames", funNames)
  val structPath : string list ref = ref []
  val () = CompilerState.cellRoot ("Translate.structPath", structPath)

  (* whether what is translated is a functor's body,
     whose declarations are its function's, no rest of the program in them *)
  val inBody = ref false
  val () = CompilerState.cellRoot ("Translate.inBody", inBody)
  (* the local variables read so far: a record's slot a body sets is one of
     them (bindUsed), the rest of the body having been made first *)
  val read : unit IntTable.table ref = ref (IntTable.table 16)
  val () = CompilerState.refRoot ("Translate.read", read, IntTable.copy)
  fun noteRead (x : int) = IntTable.insert (!read, x, ())
  val () = MatchComp.noteLocal := noteRead
  fun wasRead (x : int) = isSome (IntTable.find (!read, x))

  fun qualified name = String.concatWith "." (List.rev (name :: !structPath))

  (* Name e and, where it is curried, the functions inside it: they are all
     the one function of the source. *)
  fun nameFun (name : string, e : lexp) : unit =
    let
      val q = qualified name
      fun go e =
        case unmark e of
          Fn (x, _, b) => (funNames := IntMap.insert (!funNames, x, q); go b)
        | _ => ()
    in go e end

  (* ---- types (docs/ir.md) ---- *)

  fun ty (slot : Types.ty option ref, sp) : Ty.ty =
    case !slot of
      SOME t => Ty.fromTypes t
    | NONE => bug (sp, "expression without a type")

  fun codomain t = case Ty.view t of Ty.Arrow (_, b) => b | _ => Error.bug "a function type that is no arrow"

  (* Each variable's scheme, by its stamp, where it has a generic variable:
     a use of one says at which instance (Inst), unless it is the scheme
     itself, as a recursive call's is. *)
  datatype scheme = Mono | Poly of Ty.ty | Unknown
  val schemes : scheme IntTable.table ref = ref (IntTable.table 16)
  val () = CompilerState.refRoot ("Translate.schemes", schemes, IntTable.copy)

  datatype ev_slot =
      EvGet of int * string * int * Ty.ty
    | EvSet of int * string * int * Ty.ty
    | EvExt of int * string * int * Ty.ty
    | EvRestrict of int * string list * int * Ty.ty
    | EvMerge of int * int * Ty.ty
    | EvMergeRight of int * int * Ty.ty
    | EvOrdHash of int * int * Ty.ty

  type ev_env = {ids : int list, slots : (int * ev_slot list) list}
  val enclosingEv : ev_env ref = ref {ids = [], slots = []}
  val () = CompilerState.cellRoot ("Translate.enclosingEv", enclosingEv)

  val valConstraints : Ty.rec_constraint list IntTable.table ref = ref (IntTable.table 16)
  val () = CompilerState.refRoot ("Translate.valConstraints", valConstraints, IntTable.copy)

  fun constraintIds (cs : Ty.rec_constraint list) : int list =
    let
      fun add (i, acc) = if List.exists (fn x => x = i) acc then acc else i :: acc
    in
      List.foldl (fn (Ty.COpGetSet (i, _, _), acc) => add (i, acc)
                   | (Ty.COpExt (i, _, _, _), acc) => add (i, acc)
                   | (Ty.COpRestrict (i, _, _), acc) => add (i, acc)
                   | (Ty.COpMerge (i, _, _), acc) => add (i, acc)
                   | (Ty.COpMergeRight (i, _, _), acc) => add (i, acc)
                   | (Ty.COpOrdHash i, acc) => add (i, acc)) [] cs
    end

  fun slotsOfConstraints (cs : Ty.rec_constraint list) : ev_slot list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (c :: rest, i, acc) =
            case c of
              Ty.COpOrdHash id =>
                let val ts = Ty.evItemTys c
                in go (rest, i + 1, EvOrdHash (id, i, List.hd ts) :: acc) end
            | Ty.COpGetSet (id, lab, _) =>
                let val ts = Ty.evItemTys c
                in go (rest, i + 2, EvSet (id, lab, i + 1, List.nth (ts, 1)) :: EvGet (id, lab, i, List.hd ts) :: acc) end
            | Ty.COpExt (id, lab, _, _) =>
                let val ts = Ty.evItemTys c
                in go (rest, i + 1, EvExt (id, lab, i, List.hd ts) :: acc) end
            | Ty.COpRestrict (id, labs, _) =>
                let val ts = Ty.evItemTys c
                in go (rest, i + 1, EvRestrict (id, labs, i, List.hd ts) :: acc) end
            | Ty.COpMerge (id, _, _) =>
                let val ts = Ty.evItemTys c
                in go (rest, i + 1, EvMerge (id, i, List.hd ts) :: acc) end
            | Ty.COpMergeRight (id, _, _) =>
                let val ts = Ty.evItemTys c
                in go (rest, i + 1, EvMergeRight (id, i, List.hd ts) :: acc) end
    in go (cs, 0, []) end

  fun withEvScope (evParam : int, cs : Ty.rec_constraint list, f : unit -> 'a) : 'a =
    if List.null cs then f ()
    else
      let
        val old = !enclosingEv
        val sl = slotsOfConstraints cs
        val ids' = constraintIds cs @ #ids old
        val () = enclosingEv := {ids = ids', slots = (evParam, sl) :: #slots old}
        val res = f () handle ex => (enclosingEv := old; raise ex)
        val () = enclosingEv := old
      in res end

  fun findEvSlot (pred : ev_slot -> bool) : (int * ev_slot) option =
    let
      fun search [] = NONE
        | search ((evParam, sl) :: rest) =
            case List.find pred sl of
              SOME s => SOME (evParam, s)
            | NONE => search rest
    in search (#slots (!enclosingEv)) end

  fun registerValScheme (stamp : int, t : Types.ty) : Ty.rec_constraint list * Ty.ty =
    let
      val cs = Ty.constraintsExcluding (#ids (!enclosingEv)) t
      val fty = Ty.schemeFromTypes (#ids (!enclosingEv)) t
      val has = not (List.null (Ty.gens fty))
    in
      IntTable.insert (!valConstraints, stamp, cs);
      IntTable.insert (!schemes, stamp, if has then Poly fty else Mono);
      (cs, fty)
    end

  fun constraintsOf (stamp : int) : Ty.rec_constraint list =
    case IntTable.find (!valConstraints, stamp) of
      SOME cs => cs
    | NONE =>
        if !Types.experimentalRecords andalso Ty.isScheme stamp then
          case IntTable.find (Ty.binders, stamp) of
            SOME t => Ty.constraintsExcluding [] t
          | NONE => []
        else []

  fun schemeOf (stamp : int) : scheme =
    case IntTable.find (!schemes, stamp) of
      SOME s => s
    | NONE =>
        let
          fun has t = not (List.null (Ty.gens t))
          val s = case IntTable.find (Ty.binders, stamp) of
                    SOME t => let val t = Ty.schemeTypeOf (stamp, t) in if has t then Poly t else Mono end
                  | NONE => Unknown
        in IntTable.insert (!schemes, stamp, s); s end

  (* A use of a variable at the type elaboration found for this use. *)
  (* a type with its generic variables made unit: an instance of a scheme
     that changes nothing of a value of it (a dynamic module's slots) *)
  fun resolveRealized (t : Types.ty) : Types.ty =
    case Types.prune t of
      t' as Types.TCon (c, args) =>
        (case IntTable.find (Ty.realizations, #stamp c) of
           SOME (Types.TName c') => resolveRealized (Types.TCon (c', args))
         | SOME (Types.TAbbrev (params, body)) => resolveRealized (Types.substitute (params, args, body))
         | NONE => t')
    | t' => t'

  fun monoOf (t : Types.ty) : Types.ty =
    let
      val seen : Types.tvar ref list ref = ref []
      fun go t =
        case Types.prune t of
          t' as Types.TVar (r as ref (Types.Unbound {level, kind, ...})) =>
            if level = Types.genericLevel then
              if List.exists (fn r' => r' = r) (!seen) then Types.unitTy
              else
                (seen := r :: !seen;
                 case kind of
                   Types.KPolyRec {fields, ...} => Types.TRecord (List.map (fn (l, a) => (l, go a)) fields)
                 | _ => Types.unitTy)
            else t'
        | Types.TCon (c, args) => Types.TCon (c, List.map go args)
        | Types.TRecord fs => Types.TRecord (List.map (fn (l, a) => (l, go a)) fs)
        | Types.TRelation {fields, fds} => Types.TRelation {fields = List.map (fn (l, a) => (l, go a)) fields, fds = fds}
        | Types.TArrow (a, b) => Types.TArrow (go a, go b)
        | t' => t'
    in go t end

  fun substTypes (map : (int * Types.ty) list, t : Types.ty) : Types.ty =
    let
      fun go t =
        case Types.prune t of
          t' as Types.TVar (ref (Types.Unbound {id, level, ...})) =>
            if level = Types.genericLevel then
              (case List.find (fn (i, _) => i = id) map of
                 SOME (_, rep) => Types.prune rep
               | NONE => t')
            else t'
        | Types.TCon (c, args) => Types.TCon (c, List.map go args)
        | Types.TRecord fs => Types.TRecord (List.map (fn (l, a) => (l, go a)) fs)
        | Types.TRelation {fields, fds} => Types.TRelation {fields = List.map (fn (l, a) => (l, go a)) fields, fds = fds}
        | Types.TArrow (a, b) => Types.TArrow (go a, go b)
        | t' => t'
    in go t end

  fun genVar (id : int) : Types.ty =
    Types.TVar (ref (Types.Unbound {id = id, level = Types.genericLevel, kind = Types.KPlain, eq = false, ordHash = false}))

  fun sigmaFromMap (map : (int * Types.ty) list) : Ty.ty IntMap.map =
    List.foldl (fn ((gid, ty), m) => IntMap.insert (m, gid, Ty.fromTypes ty)) IntMap.empty map

  fun typesFromIr (ir : Ty.ty) : Types.ty =
    case Ty.view ir of
      Ty.Gen id => genVar id
    | Ty.Var id => Types.TVar (ref (Types.Unbound {id = id, level = 0, kind = Types.KPlain, eq = false, ordHash = false}))
    | Ty.Con (stamp, name, args) =>
        let
          fun findBuilt [] = {name = name, stamp = stamp, arity = List.length args, eq = false}
            | findBuilt (b :: rest) = if #stamp b = stamp then b else findBuilt rest
          val tc = findBuilt Types.builtinTycons
        in Types.TCon (tc, List.map typesFromIr args) end
    | Ty.Tuple ts => Types.tupleTy (List.map typesFromIr ts)
    | Ty.Arrow (a, b) => Types.TArrow (typesFromIr a, typesFromIr b)
    | Ty.ExnCon => Types.exnTy
    | _ => Types.unitTy

  fun ordIrTy sp : Ty.ty =
    case !Types.orderTy of
      SOME ot => Ty.fromTypes ot
    | NONE => bug (sp, "order type not in scope for _ordHash")

  fun cWord (n : int) : lexp = Const (CWord (IntInf.fromInt n), Ty.word)
  fun cInt (n : int) : lexp = Const (CInt (IntInf.fromInt n), Ty.int)

  fun stringHashFn () : lexp =
    let
      val s = MatchComp.freshVar ()
      val loop = MatchComp.freshVar ()
      val p = MatchComp.freshVar ()
      val i = MatchComp.freshVar ()
      val h = MatchComp.freshVar ()
      val len = MatchComp.freshVar ()
      val ch = MatchComp.freshVar ()
      val h' = MatchComp.freshVar ()
      val pairT = Ty.tuple [Ty.int, Ty.word]
      val loopTy = Ty.arrow (pairT, Ty.word)
      val cT = Ty.con (#stamp Types.charTycon, "char", [])
      val body =
        Let (i, Select (0, Var p),
          Let (h, Select (1, Var p),
            If (Prim ("int_lt", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)), [Var i, Var len]),
              Let (ch, Prim ("word_from_int", SOME (Ty.arrow (Ty.int, Ty.word)),
                         [Prim ("char_ord", SOME (Ty.arrow (cT, Ty.int)),
                            [Prim ("string_sub", SOME (Ty.arrow (Ty.tuple [Ty.string, Ty.int], cT)), [Var s, Var i])])]),
                Let (h', Prim ("word_mul", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                           [Prim ("word_xorb", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)), [Var h, Var ch]),
                            cWord 16777619]),
                  App (Var loop, Tuple [Prim ("int_add", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.int)),
                                              [Var i, cInt 1]),
                                        Var h']))),
              Var h)))
    in
      Fn (s, Ty.arrow (Ty.string, Ty.word),
        Let (len, Prim ("string_size", SOME (Ty.arrow (Ty.string, Ty.int)), [Var s]),
          LetRec ([(loop, loopTy, Fn (p, loopTy, body))],
            App (Var loop, Tuple [cInt 0, cWord 216613626]))))
    end

  and buildOrdHashDict (seen : (int * (int * int * int)) list, t : Types.ty, sp : Source.span) : lexp =
    let
      val ordIr = ordIrTy sp
      fun lessE () = Con0 (0, ordIr)
      fun eqE () = Con0 (1, ordIr)
      fun gtE () = Con0 (2, ordIr)
      fun mkDict (cmpFn, hashFn, showFn) = Tuple [cmpFn, hashFn, showFn]
      fun mkPrimCmp (prim, argIr) =
        let val p = MatchComp.freshVar ()
        in Fn (p, Ty.arrow (Ty.tuple [argIr, argIr], ordIr),
               Prim (prim, SOME (Ty.arrow (Ty.tuple [argIr, argIr], ordIr)),
                     [Select (0, Var p), Select (1, Var p)])) end
      fun strCat (a, b) = Prim ("string_concat", SOME (Ty.arrow (Ty.tuple [Ty.string, Ty.string], Ty.string)), [a, b])
      val t = Types.prune t
    in
      case t of
        Types.TVar (ref (Types.Unbound {id, level, ...})) =>
          if level = Types.genericLevel then
            (case findEvSlot (fn EvOrdHash (vid, _, _) => vid = id | _ => false) of
               SOME (evP, EvOrdHash (_, idx, _)) => Select (idx, Var evP)
             | _ => buildOrdHashDict (seen, Types.unitTy, sp))
          else buildOrdHashDict (seen, Types.unitTy, sp)
      | Types.TVar _ => buildOrdHashDict (seen, Types.unitTy, sp)
      | Types.TRecord [] =>
          let
            val p = MatchComp.freshVar () val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
          in
            mkDict (
              Fn (p, Ty.arrow (Ty.tuple [Ty.unit, Ty.unit], ordIr), eqE ()),
              Fn (x, Ty.arrow (Ty.unit, Ty.word), cWord 1),
              Fn (y, Ty.arrow (Ty.unit, Ty.string), Const (CString "()", Ty.string)))
          end
      | Types.TRecord fs =>
          let
            val rIr = Ty.fromTypes t
            val ds = List.map (fn (l, ft) => (l, ft, buildOrdHashDict (seen, ft, sp))) fs
            val dVars = List.map (fn (l, _, d) => (l, MatchComp.freshVar (), d)) ds
            val p = MatchComp.freshVar ()
            val a = MatchComp.freshVar ()
            val b = MatchComp.freshVar ()
            fun cmpLoop ([], _) = eqE ()
              | cmpLoop ((_, dv, _) :: rest, i) =
                  let
                    val c = MatchComp.freshVar ()
                    val cmpE = App (Select (0, Var dv), Tuple [Select (i, Var a), Select (i, Var b)])
                  in
                    case rest of
                      [] => cmpE
                    | _ => Let (c, cmpE, Switch (ConTag (Var c), [(1, cmpLoop (rest, i + 1))], Var c))
                  end
            val cmpFn =
              Fn (p, Ty.arrow (Ty.tuple [rIr, rIr], ordIr),
                Let (a, Select (0, Var p), Let (b, Select (1, Var p), cmpLoop (dVars, 0))))
            val x = MatchComp.freshVar ()
            fun hashLoop ([], _, acc) = acc
              | hashLoop ((_, dv, _) :: rest, i, acc) =
                  let
                    val hi = App (Select (1, Var dv), Select (i, Var x))
                    val mul = Prim ("word_mul", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                                    [acc, cWord 31])
                    val comb = Prim ("word_add", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)), [mul, hi])
                  in hashLoop (rest, i + 1, comb) end
            val hashFn = Fn (x, Ty.arrow (rIr, Ty.word), hashLoop (dVars, 0, cWord 17))
            val y = MatchComp.freshVar ()
            val isTup = Types.isTuple fs
            fun showParts ([], _) = []
              | showParts ((l, dv, _) :: rest, i) =
                  let
                    val s = App (Select (2, Var dv), Select (i, Var y))
                    val part = if isTup then s else strCat (Const (CString (l ^ " = "), Ty.string), s)
                    val tail = showParts (rest, i + 1)
                  in
                    case rest of
                      [] => [part]
                    | _ => part :: Const (CString ", ", Ty.string) :: tail
                  end
            val openS = Const (CString (if isTup then "(" else "{"), Ty.string)
            val closeS = Const (CString (if isTup then ")" else "}"), Ty.string)
            val strList = openS :: showParts (dVars, 0) @ [closeS]
            val listStrTy = Ty.fromTypes (Types.listTy Types.stringTy)
            val listExp = List.foldr (fn (s, acc) => Con (Types.consTag (), listStrTy, Tuple [s, acc]))
                                     (Con0 (Types.nilTag (), listStrTy)) strList
            val showFn = Fn (y, Ty.arrow (rIr, Ty.string),
                            Prim ("string_concat_list", SOME (Ty.arrow (listStrTy, Ty.string)), [listExp]))
            val body = Tuple [cmpFn, hashFn, showFn]
          in
            List.foldr (fn ((_, dv, de), acc) => Let (dv, de, acc)) body dVars
          end
      | Types.TRelation {fields, ...} => buildOrdHashDict (seen, Types.TRecord fields, sp)
      | Types.TCon (c, args) =>
          (case IntMap.find (!Types.orderTypes, #stamp c) of
             SOME {cmp, hash, global} =>
               let
                 val tIr = Ty.fromTypes t
                 val u = MatchComp.freshVar ()
                 val cmpRef = if global then Global cmp else Var cmp
                 val hashRef = if global then Global hash else Var hash
                 val showFn = Fn (u, Ty.arrow (tIr, Ty.string), Const (CString ("<" ^ #name c ^ ">"), Ty.string))
               in mkDict (cmpRef, hashRef, showFn) end
           | NONE =>
             (case IntTable.find (Ty.realizations, #stamp c) of
                SOME (Types.TName c') => buildOrdHashDict (seen, Types.TCon (c', args), sp)
              | SOME (Types.TAbbrev (params, body)) => buildOrdHashDict (seen, Types.substitute (params, args, body), sp)
              | NONE =>
             if Types.sameTycon (c, Types.intTycon) then
               let val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
               in mkDict (mkPrimCmp ("int_order", Ty.int),
                    Fn (x, Ty.arrow (Ty.int, Ty.word), Prim ("word_from_int", SOME (Ty.arrow (Ty.int, Ty.word)), [Var x])),
                    Fn (y, Ty.arrow (Ty.int, Ty.string), Prim ("int_to_string", SOME (Ty.arrow (Ty.int, Ty.string)), [Var y]))) end
             else if Types.sameTycon (c, Types.wordTycon) then
               let val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
               in mkDict (mkPrimCmp ("word_order", Ty.word),
                    Fn (x, Ty.arrow (Ty.word, Ty.word), Var x),
                    Fn (y, Ty.arrow (Ty.word, Ty.string),
                        strCat (Const (CString "0wx", Ty.string),
                                Prim ("word_to_string", SOME (Ty.arrow (Ty.word, Ty.string)), [Var y])))) end
             else if Types.sameTycon (c, Types.charTycon) then
               let
                 val cIr = Ty.con (#stamp Types.charTycon, "char", [])
                 val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
               in
                 mkDict (mkPrimCmp ("char_order", cIr),
                   Fn (x, Ty.arrow (cIr, Ty.word),
                       Prim ("word_from_int", SOME (Ty.arrow (Ty.int, Ty.word)),
                             [Prim ("char_ord", SOME (Ty.arrow (cIr, Ty.int)), [Var x])])),
                   Fn (y, Ty.arrow (cIr, Ty.string),
                       strCat (Const (CString "#\"", Ty.string),
                         strCat (Prim ("string_from_char", SOME (Ty.arrow (cIr, Ty.string)), [Var y]),
                                 Const (CString "\"", Ty.string)))))
               end
             else if Types.sameTycon (c, Types.stringTycon) then
               let val y = MatchComp.freshVar ()
               in mkDict (mkPrimCmp ("string_order", Ty.string), stringHashFn (),
                    Fn (y, Ty.arrow (Ty.string, Ty.string), Var y)) end
             else if Types.sameTycon (c, Types.boolTycon) then
               let
                 val p = MatchComp.freshVar () val a = MatchComp.freshVar () val b = MatchComp.freshVar ()
                 val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
               in
                 mkDict (
                   Fn (p, Ty.arrow (Ty.tuple [Ty.bool, Ty.bool], ordIr),
                     Let (a, Select (0, Var p), Let (b, Select (1, Var p),
                       If (Var a, If (Var b, eqE (), gtE ()), If (Var b, lessE (), eqE ()))))),
                   Fn (x, Ty.arrow (Ty.bool, Ty.word),
                     If (Var x, cWord 1231, cWord 1237)),
                   Fn (y, Ty.arrow (Ty.bool, Ty.string),
                     If (Var y, Const (CString "true", Ty.string), Const (CString "false", Ty.string))))
               end
             else if Types.sameTycon (c, Types.realTycon) then
               let
                 val rIr = Ty.real
                 val w64Ir = Ty.con (#stamp Types.word64Tycon, "Word64.word", [])
                 val p = MatchComp.freshVar () val a = MatchComp.freshVar () val b = MatchComp.freshVar ()
                 val x = MatchComp.freshVar () val bits = MatchComp.freshVar () val y = MatchComp.freshVar ()
                 val cmpFn =
                   Fn (p, Ty.arrow (Ty.tuple [rIr, rIr], ordIr),
                     Let (a, Select (0, Var p), Let (b, Select (1, Var p),
                       If (Prim ("real_is_nan", SOME (Ty.arrow (rIr, Ty.bool)), [Var a]),
                         If (Prim ("real_is_nan", SOME (Ty.arrow (rIr, Ty.bool)), [Var b]), eqE (), gtE ()),
                         If (Prim ("real_is_nan", SOME (Ty.arrow (rIr, Ty.bool)), [Var b]), lessE (),
                           If (Prim ("real_eq", SOME (Ty.arrow (Ty.tuple [rIr, rIr], Ty.bool)), [Var a, Var b]), eqE (),
                             If (Prim ("real_lt", SOME (Ty.arrow (Ty.tuple [rIr, rIr], Ty.bool)), [Var a, Var b]), lessE (), gtE ())))))))
                 val hashFn =
                   Fn (x, Ty.arrow (rIr, Ty.word),
                     If (Prim ("real_is_nan", SOME (Ty.arrow (rIr, Ty.bool)), [Var x]),
                       cWord 536838144,
                       If (Prim ("real_eq", SOME (Ty.arrow (Ty.tuple [rIr, rIr], Ty.bool)),
                                 [Var x, Const (CReal "0.0", rIr)]),
                         cWord 0,
                         Let (bits, Prim ("real_to_bits", SOME (Ty.arrow (rIr, w64Ir)), [Var x]),
                           Prim ("word_xorb", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                             [Prim ("word64_to_word", SOME (Ty.arrow (w64Ir, Ty.word)), [Var bits]),
                              Prim ("word64_to_word", SOME (Ty.arrow (w64Ir, Ty.word)),
                                [Prim ("word64_lsr", SOME (Ty.arrow (Ty.tuple [w64Ir, Ty.word], w64Ir)),
                                   [Var bits, cWord 32])])])))))
                 val showFn = Fn (y, Ty.arrow (rIr, Ty.string), Prim ("real_to_string", SOME (Ty.arrow (rIr, Ty.string)), [Var y]))
               in mkDict (cmpFn, hashFn, showFn) end
             else if Types.sameTycon (c, Types.int64Tycon) then
               let
                 val i64 = Ty.con (#stamp Types.int64Tycon, "Int64.int", [])
                 val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
                 val m = MatchComp.freshVar () val lo = MatchComp.freshVar () val hi = MatchComp.freshVar ()
                 fun i64Of n = Prim ("int64_from_int", SOME (Ty.arrow (Ty.int, i64)), [cInt n])
                 fun wFromI64 e =
                   Prim ("word_from_int", SOME (Ty.arrow (Ty.int, Ty.word)),
                     [Prim ("int64_to_int", SOME (Ty.arrow (i64, Ty.int)), [e])])
                 val hashFn =
                   Fn (x, Ty.arrow (i64, Ty.word),
                     Let (m, i64Of 1000000007,
                       Let (lo, wFromI64 (Prim ("int64_mod", SOME (Ty.arrow (Ty.tuple [i64, i64], i64)), [Var x, Var m])),
                         Let (hi, wFromI64 (Prim ("int64_mod", SOME (Ty.arrow (Ty.tuple [i64, i64], i64)),
                                                 [Prim ("int64_div", SOME (Ty.arrow (Ty.tuple [i64, i64], i64)), [Var x, Var m]), Var m])),
                           Prim ("word_xorb", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                             [Var lo, Prim ("word_mul", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)), [Var hi, cWord 31])])))))
               in
                 mkDict (mkPrimCmp ("int64_order", i64), hashFn,
                   Fn (y, Ty.arrow (i64, Ty.string), Prim ("int64_to_string", SOME (Ty.arrow (i64, Ty.string)), [Var y])))
               end
             else if Types.sameTycon (c, Types.word64Tycon) then
               let
                 val w64 = Ty.con (#stamp Types.word64Tycon, "Word64.word", [])
                 val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
                 val hashFn =
                   Fn (x, Ty.arrow (w64, Ty.word),
                     Prim ("word_xorb", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                       [Prim ("word64_to_word", SOME (Ty.arrow (w64, Ty.word)), [Var x]),
                        Prim ("word64_to_word", SOME (Ty.arrow (w64, Ty.word)),
                          [Prim ("word64_lsr", SOME (Ty.arrow (Ty.tuple [w64, Ty.word], w64)), [Var x, cWord 31])])]))
                 val showFn =
                   Fn (y, Ty.arrow (w64, Ty.string),
                     strCat (Const (CString "0wx", Ty.string),
                       Prim ("word_to_string", SOME (Ty.arrow (Ty.word, Ty.string)),
                         [Prim ("word64_to_word", SOME (Ty.arrow (w64, Ty.word)), [Var y])])))
               in mkDict (mkPrimCmp ("word64_order", w64), hashFn, showFn) end
             else if Types.sameTycon (c, Types.intinfTycon) then
               let
                 val ii = Ty.con (#stamp Types.intinfTycon, "IntInf.int", [])
                 val x = MatchComp.freshVar () val p = MatchComp.freshVar () val y = MatchComp.freshVar ()
                 val hashFn =
                   Fn (x, Ty.arrow (ii, Ty.word),
                     Let (p, Prim ("intinf_parts", SOME (Ty.arrow (ii, Ty.tuple [Ty.bool, Ty.string])), [Var x]),
                       Prim ("word_xorb", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                         [If (Select (0, Var p), cWord 1, cWord 0),
                          App (stringHashFn (), Select (1, Var p))])))
                 val showFn =
                   Fn (y, Ty.arrow (ii, Ty.string),
                     If (Prim ("intinf_is_small", SOME (Ty.arrow (ii, Ty.bool)), [Var y]),
                       Prim ("int_to_string", SOME (Ty.arrow (Ty.int, Ty.string)),
                         [Prim ("intinf_to_int", SOME (Ty.arrow (ii, Ty.int)), [Var y])]),
                       Const (CString "<intinf>", Ty.string)))
               in mkDict (mkPrimCmp ("intinf_order", ii), hashFn, showFn) end
             else if Types.sameTycon (c, Types.listTycon) then
               let
                 val elemT = List.hd args
                 val listIr = Ty.fromTypes t
                 val dv = MatchComp.freshVar ()
                 val dExp = buildOrdHashDict (seen, elemT, sp)
                 val cmpLoop = MatchComp.freshVar () val hLoop = MatchComp.freshVar () val sLoop = MatchComp.freshVar ()
                 val p = MatchComp.freshVar () val xs = MatchComp.freshVar () val ys = MatchComp.freshVar ()
                 val c1 = MatchComp.freshVar () val c2 = MatchComp.freshVar () val cr = MatchComp.freshVar ()
                 val hp = MatchComp.freshVar () val l = MatchComp.freshVar () val acc = MatchComp.freshVar ()
                 val ch = MatchComp.freshVar () val sl = MatchComp.freshVar () val sAcc = MatchComp.freshVar ()
                 val sc = MatchComp.freshVar () val sc1 = MatchComp.freshVar ()
                 val nilT = Types.nilTag () val consT = Types.consTag ()
                 val cmpTy = Ty.arrow (Ty.tuple [listIr, listIr], ordIr)
                 val hTy = Ty.arrow (Ty.tuple [listIr, Ty.word], Ty.word)
                 val sTy = Ty.arrow (Ty.tuple [listIr, Ty.string], Ty.string)
                 val cmpBody =
                   Let (xs, Select (0, Var p), Let (ys, Select (1, Var p),
                     Switch (ConTag (Var xs),
                       [(nilT, Switch (ConTag (Var ys), [(nilT, eqE ())], lessE ()))],
                       Switch (ConTag (Var ys),
                         [(nilT, gtE ())],
                         Let (c1, Decon (consT, Var xs), Let (c2, Decon (consT, Var ys),
                           Let (cr, App (Select (0, Var dv), Tuple [Select (0, Var c1), Select (0, Var c2)]),
                             Switch (ConTag (Var cr),
                               [(1, App (Var cmpLoop, Tuple [Select (1, Var c1), Select (1, Var c2)]))],
                               Var cr))))))))
                 val hBody =
                   Let (l, Select (0, Var hp), Let (acc, Select (1, Var hp),
                     Switch (ConTag (Var l), [(nilT, Var acc)],
                       Let (ch, Decon (consT, Var l),
                         App (Var hLoop, Tuple [Select (1, Var ch),
                           Prim ("word_add", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                             [Prim ("word_mul", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)), [Var acc, cWord 31]),
                              App (Select (1, Var dv), Select (0, Var ch))])])))))
                 val sBody =
                   Let (sl, Select (0, Var sc), Let (sAcc, Select (1, Var sc),
                     Switch (ConTag (Var sl), [(nilT, strCat (Var sAcc, Const (CString "]", Ty.string)))],
                       Let (sc1, Decon (consT, Var sl),
                         let
                           val sep = If (Prim ("poly_eq", NONE, [Var sAcc, Const (CString "[", Ty.string)]),
                                         Const (CString "", Ty.string), Const (CString ", ", Ty.string))
                           val nxt = strCat (Var sAcc, strCat (sep, App (Select (2, Var dv), Select (0, Var sc1))))
                         in App (Var sLoop, Tuple [Select (1, Var sc1), nxt]) end))))
                 val x = MatchComp.freshVar () val y = MatchComp.freshVar ()
               in
                 Let (dv, dExp,
                   LetRec ([(cmpLoop, cmpTy, Fn (p, cmpTy, cmpBody)),
                            (hLoop, hTy, Fn (hp, hTy, hBody)),
                            (sLoop, sTy, Fn (sc, sTy, sBody))],
                     Tuple [Var cmpLoop,
                            Fn (x, Ty.arrow (listIr, Ty.word), App (Var hLoop, Tuple [Var x, cWord 19])),
                            Fn (y, Ty.arrow (listIr, Ty.string), App (Var sLoop, Tuple [Var y, Const (CString "[", Ty.string)]))]))
               end
             else if Types.sameTycon (c, Types.vectorTycon) then
               let
                 val elemT = List.hd args
                 val vecIr = Ty.fromTypes t
                 val elemIr = Ty.fromTypes elemT
                 val dv = MatchComp.freshVar ()
                 val dExp = buildOrdHashDict (seen, elemT, sp)
                 val cmpLoop = MatchComp.freshVar () val hLoop = MatchComp.freshVar ()
                 val p = MatchComp.freshVar () val v1 = MatchComp.freshVar () val v2 = MatchComp.freshVar ()
                 val n1 = MatchComp.freshVar () val n2 = MatchComp.freshVar ()
                 val idx = MatchComp.freshVar () val cr = MatchComp.freshVar ()
                 val cmpL = Ty.arrow (Ty.int, ordIr)
                 val cmpFn =
                   Fn (p, Ty.arrow (Ty.tuple [vecIr, vecIr], ordIr),
                     Let (v1, Select (0, Var p), Let (v2, Select (1, Var p),
                       Let (n1, Prim ("vector_length", SOME (Ty.arrow (vecIr, Ty.int)), [Var v1]),
                         Let (n2, Prim ("vector_length", SOME (Ty.arrow (vecIr, Ty.int)), [Var v2]),
                           LetRec ([(cmpLoop, cmpL, Fn (idx, cmpL,
                             If (Prim ("int_lt", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)), [Var idx, Var n1]),
                               If (Prim ("int_lt", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)), [Var idx, Var n2]),
                                 Let (cr, App (Select (0, Var dv), Tuple [
                                        Prim ("vector_sub", SOME (Ty.arrow (Ty.tuple [vecIr, Ty.int], elemIr)), [Var v1, Var idx]),
                                        Prim ("vector_sub", SOME (Ty.arrow (Ty.tuple [vecIr, Ty.int], elemIr)), [Var v2, Var idx])]),
                                   Switch (ConTag (Var cr), [(1, App (Var cmpLoop, Prim ("int_add", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.int)), [Var idx, cInt 1])))], Var cr)),
                                 gtE ()),
                               If (Prim ("int_lt", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)), [Var idx, Var n2]), lessE (), eqE ()))))],
                             App (Var cmpLoop, cInt 0)))))))
                 val vx = MatchComp.freshVar () val vn = MatchComp.freshVar ()
                 val hp = MatchComp.freshVar () val hi = MatchComp.freshVar () val ha = MatchComp.freshVar ()
                 val hLT = Ty.arrow (Ty.tuple [Ty.int, Ty.word], Ty.word)
                 val hashFn =
                   Fn (vx, Ty.arrow (vecIr, Ty.word),
                     Let (vn, Prim ("vector_length", SOME (Ty.arrow (vecIr, Ty.int)), [Var vx]),
                       LetRec ([(hLoop, hLT, Fn (hp, hLT,
                         Let (hi, Select (0, Var hp), Let (ha, Select (1, Var hp),
                           If (Prim ("int_lt", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)), [Var hi, Var vn]),
                             App (Var hLoop, Tuple [
                               Prim ("int_add", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.int)), [Var hi, cInt 1]),
                               Prim ("word_add", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                                 [Prim ("word_mul", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)), [Var ha, cWord 31]),
                                  App (Select (1, Var dv), Prim ("vector_sub", SOME (Ty.arrow (Ty.tuple [vecIr, Ty.int], elemIr)), [Var vx, Var hi]))])]),
                             Var ha)))))],
                         App (Var hLoop, Tuple [cInt 0, cWord 23]))))
                 val sy = MatchComp.freshVar ()
                 val showFn = Fn (sy, Ty.arrow (vecIr, Ty.string), Const (CString "<vector>", Ty.string))
               in Let (dv, dExp, Tuple [cmpFn, hashFn, showFn]) end
             else
               let
                 val tIr = Ty.fromTypes t
                 val tId = Ty.id tIr
               in
                 case List.find (fn (tid, _) => tid = tId) seen of
                   SOME (_, (cv, hv, sv)) => Tuple [Var cv, Var hv, Var sv]
                 | NONE =>
                   (case IntMap.find (!Ty.datatypes, #stamp c) of
                      NONE => bug (sp, "cannot build _ordHash for opaque type " ^ Types.toString t)
                    | SOME {params, cons, ...} =>
                        let
                          val cmpV = MatchComp.freshVar () val hashV = MatchComp.freshVar () val showV = MatchComp.freshVar ()
                          val seen' = (tId, (cmpV, hashV, showV)) :: seen
                          val ncons = Vector.length cons
                          val conArgTys =
                            List.tabulate (ncons, fn tag =>
                              let val (cname, argOpt) = Vector.sub (cons, tag)
                              in
                                case argOpt of
                                  NONE => (tag, cname, NONE)
                                | SOME (Ty.FromElab aTy) =>
                                    let val sub = if List.null params then aTy else Types.substitute (params, args, aTy)
                                    in (tag, cname, SOME sub) end
                                | SOME (Ty.Direct irTy) =>
                                    let
                                      val s = ListPair.foldl (fn (p, a, m) => IntMap.insert (m, p, Ty.fromTypes a)) IntMap.empty (params, args)
                                      val subIr = Ty.subst s irTy
                                    in (tag, cname, SOME (typesFromIr subIr)) end
                              end)
                          val p = MatchComp.freshVar () val a = MatchComp.freshVar () val b = MatchComp.freshVar ()
                          val cmpBody =
                            Let (a, Select (0, Var p), Let (b, Select (1, Var p),
                              If (Prim ("imm_eq", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)),
                                        [ConTag (Var a), ConTag (Var b)]),
                                let
                                  fun mkCmp (tag, _, NONE) = eqE ()
                                    | mkCmp (tag, _, SOME subTy) =
                                        App (Select (0, buildOrdHashDict (seen', subTy, sp)), Tuple [Decon (tag, Var a), Decon (tag, Var b)])
                                  val revArms = List.rev (List.tabulate (ncons, fn i => (i, mkCmp (List.nth (conArgTys, i)))))
                                in case revArms of (_, d) :: rs => Switch (ConTag (Var a), List.rev rs, d) | [] => eqE () end,
                                If (Prim ("int_lt", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)),
                                          [ConTag (Var a), ConTag (Var b)]),
                                  lessE (), gtE ()))))
                          val hx = MatchComp.freshVar ()
                          fun mkHash (tag, _, NONE) = cWord (tag + 1)
                            | mkHash (tag, _, SOME subTy) =
                                Prim ("word_add", SOME (Ty.arrow (Ty.tuple [Ty.word, Ty.word], Ty.word)),
                                  [cWord (tag * 31 + 1),
                                   App (Select (1, buildOrdHashDict (seen', subTy, sp)), Decon (tag, Var hx))])
                          val hashBody =
                            case List.rev (List.tabulate (ncons, fn i => (i, mkHash (List.nth (conArgTys, i))))) of
                              (_, d) :: rs => Switch (ConTag (Var hx), List.rev rs, d)
                            | [] => cWord 1
                          val sx = MatchComp.freshVar ()
                          fun mkShow (tag, cname, NONE) = Const (CString cname, Ty.string)
                            | mkShow (tag, cname, SOME subTy) =
                                strCat (Const (CString (cname ^ " ("), Ty.string),
                                  strCat (App (Select (2, buildOrdHashDict (seen', subTy, sp)), Decon (tag, Var sx)), Const (CString ")", Ty.string)))
                          val showBody =
                            case List.rev (List.tabulate (ncons, fn i => (i, mkShow (List.nth (conArgTys, i))))) of
                              (_, d) :: rs => Switch (ConTag (Var sx), List.rev rs, d)
                            | [] => Const (CString "", Ty.string)
                          val cmpTy = Ty.arrow (Ty.tuple [tIr, tIr], ordIr)
                          val hashTy = Ty.arrow (tIr, Ty.word)
                          val showTy = Ty.arrow (tIr, Ty.string)
                        in
                          LetRec ([(cmpV, cmpTy, Fn (p, cmpTy, cmpBody)),
                                   (hashV, hashTy, Fn (hx, hashTy, hashBody)),
                                   (showV, showTy, Fn (sx, showTy, showBody))],
                            Tuple [Var cmpV, Var hashV, Var showV])
                        end)
               end))
      | Types.TArrow _ => bug (sp, "function types do not support _ordHash")
    end

  and recTuple [] = Unit
    | recTuple es = Tuple es

  and buildEvItem (c : Ty.rec_constraint, map : (int * Types.ty) list, sp : Source.span) : lexp list =
    let
      fun sub t = substTypes (map, t)
      fun subRec t = resolveRealized (sub t)
      fun idxOf (fs, l) =
        case Types.labelIndex (fs, l) of
          SOME i => i
        | NONE => bug (sp, "missing label '" ^ l ^ "' in evidence synthesis")
    in
      case c of
        Ty.COpOrdHash id =>
          let val t = sub (genVar id)
          in
            case t of
              Types.TVar (ref (Types.Unbound {id = tid, ...})) =>
                (case findEvSlot (fn EvOrdHash (vid, _, _) => vid = tid | _ => false) of
                   SOME (evP, EvOrdHash (_, idx, _)) => [Select (idx, Var evP)]
                 | _ => [buildOrdHashDict ([], t, sp)])
            | _ => [buildOrdHashDict ([], t, sp)]
          end
      | Ty.COpGetSet (id, lab, ft) =>
          let val rT = subRec (genVar id) val fT = sub ft
          in
            case rT of
              Types.TRecord fs =>
                let
                  val idx = idxOf (fs, lab)
                  val rIr = Ty.fromTypes rT val fIr = Ty.fromTypes fT
                  val gV = MatchComp.freshVar ()
                  val getFn = Fn (gV, Ty.arrow (rIr, fIr), Select (idx, Var gV))
                  val p = MatchComp.freshVar () val recV = MatchComp.freshVar () val valV = MatchComp.freshVar ()
                  val n = List.length fs
                  val setFn = Fn (p, Ty.arrow (Ty.tuple [rIr, fIr], rIr),
                                Let (recV, Select (0, Var p),
                                  Let (valV, Select (1, Var p),
                                    Tuple (List.tabulate (n, fn i => if i = idx then Var valV else Select (i, Var recV))))))
                in [getFn, setFn] end
            | Types.TVar (ref (Types.Unbound {id = tid, ...})) =>
                (case (findEvSlot (fn EvGet (vid, l, _, _) => vid = tid andalso l = lab | _ => false),
                       findEvSlot (fn EvSet (vid, l, _, _) => vid = tid andalso l = lab | _ => false)) of
                   (SOME (ev1, EvGet (_, _, i1, _)), SOME (ev2, EvSet (_, _, i2, _))) =>
                     [Select (i1, Var ev1), Select (i2, Var ev2)]
                 | _ => bug (sp, "missing enclosing get/set evidence for '" ^ lab ^ "'"))
            | _ => bug (sp, "non-record in COpGetSet evidence")
          end
      | Ty.COpExt (id, lab, ft, _) =>
          let val rT = subRec (genVar id) val fT = sub ft
          in
            case rT of
              Types.TRecord fs =>
                let
                  val outFs = Types.sortFields ((lab, fT) :: fs)
                  val rIr = Ty.fromTypes rT val fIr = Ty.fromTypes fT val oIr = Ty.fromTypes (Types.TRecord outFs)
                  val p = MatchComp.freshVar () val recV = MatchComp.freshVar () val valV = MatchComp.freshVar ()
                  val tup = Tuple (List.map (fn (l, _) => if l = lab then Var valV else Select (idxOf (fs, l), Var recV)) outFs)
                in
                  [Fn (p, Ty.arrow (Ty.tuple [rIr, fIr], oIr),
                     Let (recV, Select (0, Var p), Let (valV, Select (1, Var p), tup)))]
                end
            | Types.TVar (ref (Types.Unbound {id = tid, ...})) =>
                (case findEvSlot (fn EvExt (vid, l, _, _) => vid = tid andalso l = lab | _ => false) of
                   SOME (evP, EvExt (_, _, i, _)) => [Select (i, Var evP)]
                 | _ => bug (sp, "missing enclosing ext evidence for '" ^ lab ^ "'"))
            | _ => bug (sp, "non-record in COpExt evidence")
          end
      | Ty.COpRestrict (id, labs, _) =>
          let val rT = subRec (genVar id)
          in
            case rT of
              Types.TRecord fs =>
                let
                  val outFs = List.filter (fn (l, _) => not (List.exists (fn d => d = l) labs)) fs
                  val rIr = Ty.fromTypes rT val oIr = Ty.fromTypes (Types.TRecord outFs)
                  val p = MatchComp.freshVar ()
                  val tup = recTuple (List.map (fn (l, _) => Select (idxOf (fs, l), Var p)) outFs)
                in [Fn (p, Ty.arrow (rIr, oIr), tup)] end
            | Types.TVar (ref (Types.Unbound {id = tid, ...})) =>
                (case findEvSlot (fn EvRestrict (vid, ls, _, _) => vid = tid andalso ls = labs | _ => false) of
                   SOME (evP, EvRestrict (_, _, i, _)) => [Select (i, Var evP)]
                 | _ => bug (sp, "missing enclosing restrict evidence"))
            | _ => bug (sp, "non-record in COpRestrict evidence")
          end
      | Ty.COpMerge (leftId, rightT, _) =>
          let val lT = subRec (genVar leftId) val rT = subRec rightT
          in
            case (lT, rT) of
              (Types.TRecord fs1, Types.TRecord fs2) =>
                let
                  val outFs = Types.sortFields (fs1 @ fs2)
                  val lIr = Ty.fromTypes lT val rIr = Ty.fromTypes rT val oIr = Ty.fromTypes (Types.TRecord outFs)
                  val p = MatchComp.freshVar () val v1 = MatchComp.freshVar () val v2 = MatchComp.freshVar ()
                  val tup = recTuple (List.map (fn (l, _) =>
                              case Types.labelIndex (fs1, l) of
                                SOME i => Select (i, Var v1)
                              | NONE => Select (idxOf (fs2, l), Var v2)) outFs)
                in [Fn (p, Ty.arrow (Ty.tuple [lIr, rIr], oIr), Let (v1, Select (0, Var p), Let (v2, Select (1, Var p), tup)))] end
            | (Types.TVar (ref (Types.Unbound {id = tid, ...})), _) =>
                (case findEvSlot (fn EvMerge (vid, _, _) => vid = tid | _ => false) of
                   SOME (evP, EvMerge (_, i, _)) => [Select (i, Var evP)]
                 | _ => bug (sp, "missing enclosing merge evidence"))
            | (Types.TRecord _, Types.TVar (ref (Types.Unbound {id = tid, ...}))) =>
                (case findEvSlot (fn EvMergeRight (vid, _, _) => vid = tid | _ => false) of
                   SOME (evP, EvMergeRight (_, i, _)) => [Select (i, Var evP)]
                 | _ => bug (sp, "missing enclosing mergeRight evidence for merge"))
            | _ => bug (sp, "non-record in COpMerge evidence")
          end
      | Ty.COpMergeRight (rightId, leftT, _) =>
          let val lT = subRec leftT val rT = subRec (genVar rightId)
          in
            case (lT, rT) of
              (Types.TRecord fs1, Types.TRecord fs2) =>
                let
                  val outFs = Types.sortFields (fs1 @ fs2)
                  val lIr = Ty.fromTypes lT val rIr = Ty.fromTypes rT val oIr = Ty.fromTypes (Types.TRecord outFs)
                  val p = MatchComp.freshVar () val v1 = MatchComp.freshVar () val v2 = MatchComp.freshVar ()
                  val tup = recTuple (List.map (fn (l, _) =>
                              case Types.labelIndex (fs1, l) of
                                SOME i => Select (i, Var v1)
                              | NONE => Select (idxOf (fs2, l), Var v2)) outFs)
                in [Fn (p, Ty.arrow (Ty.tuple [lIr, rIr], oIr), Let (v1, Select (0, Var p), Let (v2, Select (1, Var p), tup)))] end
            | (_, Types.TVar (ref (Types.Unbound {id = tid, ...}))) =>
                (case findEvSlot (fn EvMergeRight (vid, _, _) => vid = tid | _ => false) of
                   SOME (evP, EvMergeRight (_, i, _)) => [Select (i, Var evP)]
                 | _ => bug (sp, "missing enclosing mergeRight evidence"))
            | (Types.TVar (ref (Types.Unbound {id = tid, ...})), Types.TRecord _) =>
                (case findEvSlot (fn EvMerge (vid, _, _) => vid = tid | _ => false) of
                   SOME (evP, EvMerge (_, i, _)) => [Select (i, Var evP)]
                 | _ => bug (sp, "missing enclosing merge evidence for mergeRight"))
            | _ => bug (sp, "non-record in COpMergeRight evidence")
          end
    end

  and buildEvTuple (cs : Ty.rec_constraint list, map : (int * Types.ty) list, sp : Source.span) : lexp =
    Tuple (List.concat (List.map (fn c => buildEvItem (c, map, sp)) cs))

  fun matchIrMap (s : Ty.ty, t : Ty.ty, m : Ty.ty IntMap.map) : Ty.ty IntMap.map =
    case (Ty.view s, Ty.view t) of
      (Ty.Gen id, _) =>
        (case IntMap.find (m, id) of SOME _ => m | NONE => IntMap.insert (m, id, t))
    | (Ty.Con (st1, _, a1), Ty.Con (st2, _, a2)) =>
        if st1 = st2 andalso List.length a1 = List.length a2 then
          ListPair.foldl (fn (x, y, acc) => matchIrMap (x, y, acc)) m (a1, a2)
        else m
    | (Ty.Tuple ts1, Ty.Tuple ts2) =>
        if List.length ts1 = List.length ts2 then
          ListPair.foldl (fn (x, y, acc) => matchIrMap (x, y, acc)) m (ts1, ts2)
        else m
    | (Ty.Arrow (a1, b1), Ty.Arrow (a2, b2)) =>
        matchIrMap (b1, b2, matchIrMap (a1, a2, m))
    | _ => m

  fun useOfWithMap (map : (int * Types.ty) list, sp : Source.span, e : lexp, stamp : int, t : Types.ty) : lexp =
    let
      val cs = constraintsOf stamp
    in
      if List.null cs then
        (case schemeOf stamp of
           Mono => e
         | Poly s => let val i = Ty.fromTypes t in if Ty.equal (s, i) then e else Inst (e, i) end
         | Unknown => Inst (e, Ty.fromTypes t))
      else
        let
          val instExp =
            case schemeOf stamp of
              Poly s =>
                let
                  val sigma0 = sigmaFromMap map
                  val sigma =
                    case Ty.view s of
                      Ty.Arrow (_, sBase) => matchIrMap (sBase, Ty.fromTypes t, sigma0)
                    | _ => sigma0
                  val instTy = Ty.subst sigma s
                in
                  if Ty.equal (s, instTy) then e else Inst (e, instTy)
                end
            | _ => e
          val ev = buildEvTuple (cs, map, sp)
        in
          App (instExp, ev)
        end
    end

  fun useOfAt (nodeId : int, sp : Source.span, e : lexp, stamp : int, t : Types.ty) : lexp =
    useOfWithMap (Elaborate.instMapAt nodeId, sp, e, stamp, t)

  fun useOf (e : lexp, stamp : int, t : Types.ty) : lexp =
    useOfWithMap ([], Source.noSpan, e, stamp, t)

  (* A primitive an expression names, with its type at this use. *)
  fun primAliasOf (e : exp) : (string * Ty.ty) option =
    case e of
      ETyped (e, _, _, _) => primAliasOf e
    | EPrim (name, _, slot, sp, _) => SOME (name, ty (slot, sp))
    | EVar (_, ref (SOME (VGlobal (s, t))), _, _) => Option.map (fn p => (p, Ty.fromTypes t)) (IntMap.find (!primAliases, s))
    | EVar (_, ref (SOME (VLocal (s, t))), _, _) => Option.map (fn p => (p, Ty.fromTypes t)) (IntMap.find (!primAliases, s))
    (* `val size = size`, and the like, of an operation of the top level on
       strings (`^`, `size`, `concat`, `substring`) that resolved to a
       primitive, the 8-bit one's *)
    | EVar (_, ref (SOME (VBuiltin (name, t))), _, _) =>
        if List.exists (fn n => n = name) ["^", "size", "concat", "substring"]
           andalso not (isSome (builtinGlobal (name, t)))
        then SOME (builtinPrim (name, t), Ty.fromTypes t)
        else NONE
    | _ => NONE

  fun primArity name =
    case Prims.find name of
      SOME (_, a) => a
    | NONE => Error.bug ("unknown primitive " ^ name)

  (* Apply a primitive, of type pty at this use, to an (already translated)
     argument expression. *)
  fun applyPrim (prim : string, pty : Ty.ty, arg : exp) : lexp =
    let
      val arity = primArity prim
    in
      case (arity, arg) of
        (1, _) => Prim (prim, SOME pty, [transExp arg])
      | (n, ETuple (es, _, _)) =>
          if List.length es = n then Prim (prim, SOME pty, List.map transExp es)
          else Error.bug "primitive applied to tuple of wrong size"
      | (n, _) =>
          let val t = MatchComp.freshVar ()
          in Let (t, transExp arg, Prim (prim, SOME pty, List.tabulate (n, fn i => Select (i, Var t)))) end
    end

  (* Eta-expand a primitive of the given arity. *)
  and etaPrim (prim : string, pty : Ty.ty) : lexp =
    let
      val arity = primArity prim
      val x = MatchComp.freshVar ()
    in
      if arity = 1 then Fn (x, pty, Prim (prim, SOME pty, [Var x]))
      else Fn (x, pty, Prim (prim, SOME pty, List.tabulate (arity, fn i => Select (i, Var x))))
    end

  and notExp e = If (e, falseExp, trueExp)

  (* A constructor as a value, of type t at this use: a closure for
     constructors with arguments. *)
  and conExp (info : coninfo, t : Ty.ty) : lexp =
    if #hasArg info then
      let val x = MatchComp.freshVar ()
      in
        if #isRef info then Fn (x, t, Prim ("ref_new", SOME t, [Var x]))
        else Fn (x, t, Con (#tag info, codomain t, Var x))
      end
    else Con0 (#tag info, t)

  and exnExp (info : exninfo, t : Ty.ty) : lexp =
    if #hasArg info then
      let val x = MatchComp.freshVar () in Fn (x, t, MkExn (exnConExp info, Var x)) end
    else MkExn (exnConExp info, Unit)

  and exnConExp info = MatchComp.exnConExp info

  and varinfo (slot : varinfo option ref, sp) =
    case !slot of
      SOME i => i
    | NONE => bug (sp, "variable not annotated")

  and recordIndex (slot : Types.ty option ref, lab, sp) : int =
    case !slot of
      SOME t =>
        (case Types.resolve t of
           Types.TRecord fields =>
             (case Types.labelIndex (fields, lab) of
                SOME i => i
              | NONE => bug (sp, "record selector label missing"))
         | _ => bug (sp, "record selector did not resolve to a record type"))
    | NONE => bug (sp, "record selector not annotated")

  (* An expression is translated under its own position, so that the code
     generator can say where each instruction came from. A mark that repeats
     the position already in force costs nothing in the bytecode.

     A variable, a constant, a selector and a `_prim` are left unmarked: none
     of them can fail or call, so the position of whatever contains them is
     the one worth having, and they are much the commonest expressions there
     are -- marking them cost 4% of the time it takes to compile. A type
     annotation covers the same ground as what it annotates. *)
  and transExp (e : exp) : lexp =
    case e of
      EScon _ => transExp' e
    | EVar _ => transExp' e
    | ESelect _ => transExp' e
    | EPrim _ => transExp' e
    | ETyped _ => transExp' e
    | _ => Mark (spanOfExp e, transExp' e)

  and transExp' (e : exp) : lexp =
    case e of
      EScon (sc, slot, _, _) => MatchComp.sconExp (sc, slot)
    | EVar (_, slot, sp, n) =>
        (case varinfo (slot, sp) of
           VLocal (s, t) => (noteRead s; useOfAt (n, sp, Var s, s, t))
         | VGlobal (s, t) => useOfAt (n, sp, Global s, s, t)
         | VCon (info, t) => conExp (info, Ty.fromTypes t)
         | VConVal (info, t) => conExp (info, Ty.fromTypes t)
         | VExn (info, t) => exnExp (info, Ty.fromTypes t)
         | VExnVal (info, t) => exnExp (info, Ty.fromTypes t)
         | VBuiltin (name, ty) => builtinValue (name, ty))
    | ERecord (fields, _, _) =>
        let
          val fields = unlabel fields
          val sorted = Types.sortFields fields
          val inOrder = ListPair.all (fn ((l1, _), (l2, _)) => l1 = l2) (fields, sorted)
        in
          if inOrder then Tuple (List.map (fn (_, e) => transExp e) fields)
          else
            (* fields are evaluated in source order but stored in label order *)
            let
              val temps = List.map (fn (l, e) => (l, MatchComp.freshVar (), transExp e)) fields
              val tuple = Tuple (List.map (fn (l, _) =>
                                              case List.find (fn (l2, _, _) => l2 = l) temps of
                                                SOME (_, v, _) => Var v
                                              | NONE => Error.bug "record label") sorted)
            in List.foldr (fn ((_, v, e), body) => Let (v, e, body)) tuple temps end
        end
    | ETuple ([], _, _) => Unit
    | ETuple (es, _, _) => Tuple (List.map transExp es)
    | ESelect (lab, slot, sp, _) =>
        (case !slot of
           NONE => bug (sp, "record selector not annotated")
         | SOME t =>
             (case resolveRealized t of
                Types.TRecord fields =>
                  let
                    val x = MatchComp.freshVar ()
                    val i = case Types.labelIndex (fields, lab) of SOME i => i | NONE => bug (sp, "record selector label missing")
                    val r = Ty.fromTypes (Types.TRecord fields)
                    val field = case Ty.view r of Ty.Tuple ts => List.nth (ts, i) | _ => bug (sp, "record selector of no record")
                  in Fn (x, Ty.arrow (r, field), Select (i, Var x)) end
              | Types.TVar (ref (Types.Unbound {id, ...})) =>
                  (case findEvSlot (fn EvGet (vid, l, _, _) => vid = id andalso l = lab | _ => false) of
                     SOME (evP, EvGet (_, _, idx, _)) => Select (idx, Var evP)
                   | _ => bug (sp, "missing polymorphic selector evidence for '" ^ lab ^ "'"))
              | _ => bug (sp, "record selector did not resolve to a record type")))
    | EList (es, slot, sp, _) =>
        let val t = ty (slot, sp)
        in List.foldr (fn (e, acc) => Con (Types.consTag (), t, Tuple [transExp e, acc])) (Con0 (Types.nilTag (), t)) es end
    | ESeq (es, _, _) =>
        let
          fun go [] = Unit
            | go [e] = transExp e
            | go (e :: rest) = Seq (transExp e, go rest)
        in go es end
    | ELet (decs, body, _, _) => transDecs (decs, fn () => transExp body)
    | EApp (f, a, sp, _) => transApp (f, a, sp)
    | ETyped (e, _, _, _) => transExp e
    | EAndalso (a, b, _, _) => If (transExp a, transExp b, falseExp)
    | EOrelse (a, b, _, _) => If (transExp a, trueExp, transExp b)
    | EHandle (e, rules, sp, _) =>
        (* an exception no rule matches is raised again from the handler,
           at the handle: without a position of its own, it would take the
           last rule's, inlined code's too (docs/bugreport/rune/handler-reraise-position) *)
        let val x = MatchComp.freshVar ()
        in Handle (transExp e, x, MatchComp.compileMatch (x, transRules rules, Mark (sp, Raise (Var x)))) end
    | ERaise (e, _, _) => Raise (transExp e)
    | EIf (c, t, e, _, _) => If (transExp c, transExp t, transExp e)
    | EWhile (c, b, _, _) =>
        let
          val loop = MatchComp.freshVar ()
          val u = MatchComp.freshVar ()
          (* the loop is a function of the translation, not of the source, so
             a trace calls it `while` rather than giving it a stamp *)
          val () = funNames := IntMap.insert (!funNames, u, "while")
          val t = Ty.arrow (Ty.unit, Ty.unit)
        in
          LetRec ([(loop, t, Fn (u, t, If (transExp c, Seq (transExp b, App (Var loop, Unit)), Unit)))],
                  App (Var loop, Unit))
        end
    | ECase (e, rules, sp, _) =>
        let val x = MatchComp.freshVar ()
        in Let (x, transExp e, MatchComp.compileMatch (x, transRules rules, Mark (sp, raiseBuiltin exnMatch))) end
    | EFn (rules, slot, sp, _) =>
        let val x = MatchComp.freshVar ()
        in Fn (x, ty (slot, sp), MatchComp.compileMatch (x, transRules rules, Mark (sp, raiseBuiltin exnMatch))) end
    | EPrim (name, _, slot, sp, _) => etaPrim (name, ty (slot, sp))
    | ERelation _ => transRelExp e
    | ERelSelect _ => transRelExp e
    | ERelProject _ => transRelExp e
    | ERelExtend _ => transRelExp e
    | ERelRename _ => transRelExp e
    | ERelJoin _ => transRelExp e
    | ERelSetOp _ => transRelExp e
    | ERelDivide _ => transRelExp e
    | ERelGroupBy _ => transRelExp e
    | ERecUpdate (r, lab, v, slot, sp, _) =>
        let
          val recV = MatchComp.freshVar () val valV = MatchComp.freshVar ()
          val rExp = transExp r val vExp = transExp v
          val body =
            case !slot of
              NONE => bug (sp, "record update not annotated")
            | SOME t =>
                (case resolveRealized t of
                   Types.TRecord fs =>
                     let
                       val idx = case Types.labelIndex (fs, lab) of SOME i => i | NONE => bug (sp, "record update missing label")
                       val n = List.length fs
                     in Tuple (List.tabulate (n, fn i => if i = idx then Var valV else Select (i, Var recV))) end
                 | Types.TVar (ref (Types.Unbound {id, ...})) =>
                     (case findEvSlot (fn EvSet (vid, l, _, _) => vid = id andalso l = lab | _ => false) of
                        SOME (evP, EvSet (_, _, idx, _)) => App (Select (idx, Var evP), Tuple [Var recV, Var valV])
                      | _ => bug (sp, "missing record update evidence for '" ^ lab ^ "'"))
                 | _ => bug (sp, "record update did not resolve to a record"))
        in Let (recV, rExp, Let (valV, vExp, body)) end
    | ERecExtend (r, lab, v, slot, sp, _) =>
        let
          val recV = MatchComp.freshVar () val valV = MatchComp.freshVar ()
          val rExp = transExp r val vExp = transExp v
          val body =
            case !slot of
              NONE => bug (sp, "record extension not annotated")
            | SOME (rT, _) =>
                (case resolveRealized rT of
                   Types.TRecord fs =>
                     let
                       val outFs = Types.sortFields ((lab, Types.unitTy) :: fs)
                       fun idxIn l = case Types.labelIndex (fs, l) of SOME i => i | NONE => bug (sp, "missing base label")
                     in Tuple (List.map (fn (l, _) => if l = lab then Var valV else Select (idxIn l, Var recV)) outFs) end
                 | Types.TVar (ref (Types.Unbound {id, ...})) =>
                     (case findEvSlot (fn EvExt (vid, l, _, _) => vid = id andalso l = lab | _ => false) of
                        SOME (evP, EvExt (_, _, idx, _)) => App (Select (idx, Var evP), Tuple [Var recV, Var valV])
                      | _ => bug (sp, "missing record extension evidence for '" ^ lab ^ "'"))
                 | _ => bug (sp, "record extension did not resolve to a record"))
        in Let (recV, rExp, Let (valV, vExp, body)) end
    | ERecRestrict (r, labels, slot, sp, _) =>
        let
          val sorted = Types.sortLabels labels
          val rExp = transExp r
        in
          case !slot of
            NONE => bug (sp, "record restriction not annotated")
          | SOME (rT, _) =>
              (case resolveRealized rT of
                 Types.TRecord fs =>
                   let
                     val recV = MatchComp.freshVar ()
                     val outFs = List.filter (fn (l, _) => not (List.exists (fn d => d = l) sorted)) fs
                     fun idxIn l = case Types.labelIndex (fs, l) of SOME i => i | NONE => bug (sp, "missing label in restriction")
                   in Let (recV, rExp, recTuple (List.map (fn (l, _) => Select (idxIn l, Var recV)) outFs)) end
               | Types.TVar (ref (Types.Unbound {id, ...})) =>
                   (case findEvSlot (fn EvRestrict (vid, ls, _, _) => vid = id andalso ls = sorted | _ => false) of
                      SOME (evP, EvRestrict (_, _, idx, _)) => App (Select (idx, Var evP), rExp)
                    | _ => bug (sp, "missing record restriction evidence"))
               | _ => bug (sp, "record restriction did not resolve to a record"))
        end
    | ERecMerge (e1, e2, slot, sp, _) =>
        let
          val v1 = MatchComp.freshVar () val v2 = MatchComp.freshVar ()
          val e1' = transExp e1 val e2' = transExp e2
          val body =
            case !slot of
              NONE => bug (sp, "record merge not annotated")
            | SOME (r1T, r2T, _) =>
                (case (resolveRealized r1T, resolveRealized r2T) of
                   (Types.TRecord fs1, Types.TRecord fs2) =>
                     let
                       val outFs = Types.sortFields (fs1 @ fs2)
                       fun idxIn fs l = case Types.labelIndex (fs, l) of SOME i => i | NONE => bug (sp, "missing label in merge")
                     in
                       recTuple (List.map (fn (l, _) =>
                         case Types.labelIndex (fs1, l) of
                           SOME i => Select (i, Var v1)
                         | NONE => Select (idxIn fs2 l, Var v2)) outFs)
                     end
                 | (Types.TVar (ref (Types.Unbound {id = id1, ...})), _) =>
                     (case findEvSlot (fn EvMerge (vid, _, _) => vid = id1 | _ => false) of
                        SOME (evP, EvMerge (_, idx, _)) => App (Select (idx, Var evP), Tuple [Var v1, Var v2])
                      | _ => bug (sp, "missing record merge evidence"))
                 | (_, Types.TVar (ref (Types.Unbound {id = id2, ...}))) =>
                     (case findEvSlot (fn EvMergeRight (vid, _, _) => vid = id2 | _ => false) of
                        SOME (evP, EvMergeRight (_, idx, _)) => App (Select (idx, Var evP), Tuple [Var v1, Var v2])
                      | _ => bug (sp, "missing record mergeRight evidence"))
                 | _ => bug (sp, "record merge did not resolve to records"))
        in Let (v1, e1', Let (v2, e2', body)) end
    | EOrdHash (slot, sp, _) =>
        (case !slot of
           NONE => bug (sp, "_ordHash not annotated")
         | SOME t => buildOrdHashDict ([], t, sp))

  (* a built-in operator, at its type here, as a value *)
  and builtinValue (name : string, ty : Types.ty) : lexp =
    case builtinGlobal (name, ty) of
      SOME g => useOf (Global g, g, ty)
    | NONE =>
        let
          val prim = builtinPrim (name, ty)
          val t = Ty.fromTypes ty
        in
          if name = "<>" then
            let val x = MatchComp.freshVar ()
            in Fn (x, t, notExp (Prim (prim, SOME t, [Select (0, Var x), Select (1, Var x)]))) end
          else etaPrim (prim, t)
        end

  and transRules rules = List.map (fn (p, e) => (p, transExp e)) rules

  and stripTyped (ETyped (e, _, _, _)) = stripTyped e
    | stripTyped e = e

  (* an application of a variable: of a primitive it names, or of a function *)
  and varApp (f, t : Types.ty, a) =
    case primAliasOf f of
      SOME ("repl_printer_add", _) => printerAdd (t, a)
    | SOME (prim, pt) => applyPrim (prim, pt, a)
    | NONE => App (transExp f, transExp a)

  (* Compiler.addPrettyPrinter, of type t here, applied to a: where the REPL
     compiles and the type printed is known and named, RuneShow.addPrinterAt
     (name, a); otherwise a, for its effects, and nothing installed *)
  and printerAdd (t : Types.ty, a) =
    case (!printerTarget, Option.mapPartial (fn s => !printerKey s) (printedTycon t)) of
      (SOME g, SOME key) =>
        let
          val pp = case Types.prune t of Types.TArrow (pp, _) => pp | _ => Error.bug "addPrettyPrinter's type"
          val targetTy = Types.TArrow (Types.TRecord [("1", Types.stringTy), ("2", pp)], Types.unitTy)
        in
          App (useOf (Global g, g, targetTy),
               Tuple [Const (CString key, Ty.fromTypes Types.stringTy), transExp a])
        end
    | _ => Seq (transExp a, Unit)

  and transApp (f, a, sp) =
    case stripTyped f of
      EVar (_, slot, vsp, _) =>
        (case varinfo (slot, vsp) of
           VCon (info, t) => conApp (info, Ty.fromTypes t, f, a)
         | VConVal (info, t) => conApp (info, Ty.fromTypes t, f, a)
         | VExn (info, _) => exnApp (info, f, a)
         | VExnVal (info, _) => exnApp (info, f, a)
         | VBuiltin (name, ty) =>
             (case builtinGlobal (name, ty) of
                SOME g =>
                  (case IntMap.find (!primAliases, g) of
                     SOME prim => applyPrim (prim, Ty.fromTypes ty, a)
                   | NONE => App (useOf (Global g, g, ty), transExp a))
              | NONE =>
                  let
                    val prim = builtinPrim (name, ty)
                    val call = applyPrim (prim, Ty.fromTypes ty, a)
                  in if name = "<>" then notExp call else call end)
         | VGlobal (_, t) => varApp (f, t, a)
         | VLocal (_, t) => varApp (f, t, a))
    | EPrim ("repl_printer_add", _, slot, psp, _) =>
        (case !slot of SOME t => printerAdd (t, a) | NONE => bug (psp, "expression without a type"))
    | EPrim (name, _, slot, psp, _) => applyPrim (name, ty (slot, psp), a)
    | ESelect (lab, slot, ssp, _) =>
        (case !slot of
           NONE => bug (ssp, "record selector not annotated")
         | SOME t =>
             (case resolveRealized t of
                Types.TRecord fields =>
                  let val i = case Types.labelIndex (fields, lab) of SOME i => i | NONE => bug (ssp, "record selector label missing")
                  in Select (i, transExp a) end
              | Types.TVar (ref (Types.Unbound {id, ...})) =>
                  (case findEvSlot (fn EvGet (vid, l, _, _) => vid = id andalso l = lab | _ => false) of
                     SOME (evP, EvGet (_, _, idx, _)) => App (Select (idx, Var evP), transExp a)
                   | _ => bug (ssp, "missing polymorphic selector evidence for '" ^ lab ^ "'"))
              | _ => bug (ssp, "record selector did not resolve to a record type")))
    | _ => App (transExp f, transExp a)

  and conApp (info : coninfo, t : Ty.ty, f, a) =
    if #hasArg info then
      (if #isRef info then Prim ("ref_new", SOME t, [transExp a]) else Con (#tag info, codomain t, transExp a))
    else App (transExp f, transExp a)

  and exnApp (info : exninfo, f, a) =
    if #hasArg info then MkExn (exnConExp info, transExp a) else App (transExp f, transExp a)

  (* ------------------------------------------------------------------ *)
  (* Declarations: k builds the continuation (the rest of the scope).     *)
  and transDecs (decs : dec list, k : unit -> lexp) : lexp =
    case decs of
      [] => k ()
    | d :: rest => transDec (d, fn () => transDecs (rest, k))

  (* The same at the top level of the program and of its structures, where
     the continuation of each declaration is marked as the rest of the
     program: that is where Mid's top level splits it into definitions
     (ToMid), rather than nest the whole program once per declaration. *)
  and transTopDecs (decs : dec list, k : unit -> lexp) : lexp =
    if !inBody then transDecs (decs, k) else
    case decs of
      [] => k ()
    | d :: rest =>
        (Types.startWorkOn ("type translation", spanOfDec d);
         transTopDec (d, fn () => Rest (transTopDecs (rest, k))))

  and transTopDec (d : dec, k : unit -> lexp) : lexp =
    case d of
      DLocal (d1, d2, _, _) => transTopDecs (d1, fn () => transTopDecs (d2, k))
    | DAbstype (_, _, decs, _, _) => transTopDecs (decs, k)
    | _ => transDec (d, k)

  and patInfo (slot : patinfo option ref, sp) =
    case !slot of
      SOME i => i
    | NONE => bug (sp, "binding not annotated")

  and transDec (d : dec, k : unit -> lexp) : lexp =
    case d of
      DVal (_, binds, _, _) =>
        let
          fun irrefutPat p =
            case p of
              PVar _ => true
            | PWild _ => true
            | PTyped (q, _, _, _) => irrefutPat q
            | PTuple (qs, _, _) => List.all irrefutPat qs
            | PRecord (fs, _, _, _, _) => List.all (fn (_, q, _) => irrefutPat q) fs
            | PLayered (_, _, q, _, _, _) => irrefutPat q
            | _ => false
          fun collectPatVars (p, acc) =
            case p of
              PVar ((_, vname), slot, sp, _) =>
                (case patInfo (slot, sp) of
                   PIVar (stamp, g) =>
                     if List.exists (fn (_, s, _) => s = stamp) acc then acc else (vname, stamp, g) :: acc
                 | _ => acc)
            | PLayered (vname, _, sub, slot, sp, _) =>
                let
                  val acc' =
                    case patInfo (slot, sp) of
                      PIVar (stamp, g) =>
                        if List.exists (fn (_, s, _) => s = stamp) acc then acc else (vname, stamp, g) :: acc
                    | _ => acc
                in collectPatVars (sub, acc') end
            | PTyped (q, _, _, _) => collectPatVars (q, acc)
            | PTuple (ps, _, _) => List.foldl collectPatVars acc ps
            | PRecord (fs, _, _, _, _) => List.foldl (fn ((_, q, _), a) => collectPatVars (q, a)) acc fs
            | PList (ps, _, _) => List.foldl collectPatVars acc ps
            | PApp (_, _, q, _, _) => collectPatVars (q, acc)
            | POr (ps, _, _) => List.foldl collectPatVars acc ps
            | _ => acc
          fun hasPolyConstraints p =
            List.exists (fn (_, stamp, _) =>
              case IntTable.find (Ty.binders, stamp) of
                SOME t => not (List.null (Ty.constraintsExcluding (#ids (!enclosingEv)) t))
              | NONE => false) (collectPatVars (p, []))
          fun sameCtor (pSlot, conE) =
            case (!pSlot, stripTyped conE) of
              (SOME (PICon c1), EVar (_, eSlot, _, _)) =>
                (case !eSlot of
                   SOME (VCon (c2, _)) => #tag c1 = #tag c2 andalso #name c1 = #name c2
                 | _ => false)
            | (SOME (PIExn e1), EVar (_, eSlot, _, _)) =>
                (case !eSlot of
                   SOME (VExn (e2, _)) => #stamp e1 = #stamp e2 andalso #builtin e1 = #builtin e2
                 | _ => false)
            | _ => false
          fun wildPat p =
            case p of
              PVar (_, _, sp, _) => PWild (sp, noId)
            | PLayered (_, _, sub, _, _, _) => wildPat sub
            | PTyped (q, t, sp, n) => PTyped (wildPat q, t, sp, n)
            | PTuple (ps, sp, n) => PTuple (List.map wildPat ps, sp, n)
            | PRecord (fs, flex, sp, slots, n) =>
                PRecord (List.map (fn (l, q, qsp) => (l, wildPat q, qsp)) fs, flex, sp, slots, n)
            | PList (ps, sp, n) => PList (List.map wildPat ps, sp, n)
            | PApp (id, slot, q, sp, n) => PApp (id, slot, wildPat q, sp, n)
            | POr (ps, sp, n) => POr (List.map wildPat ps, sp, n)
            | _ => p
          fun projectOnePat (p, keepStamp, tmpStamp) =
            let
              val tmpSlot = ref (SOME (PIVar (tmpStamp, false)))
              fun go q =
                case q of
                  PVar ((m, v), slot, sp, n) =>
                    (case !slot of
                       SOME (PIVar (s, _)) => if s = keepStamp then PVar ((m, v), tmpSlot, sp, n) else PWild (sp, noId)
                     | _ => PWild (sp, noId))
                | PLayered (v, ty, sub, slot, sp, n) =>
                    (case !slot of
                       SOME (PIVar (s, _)) =>
                         if s = keepStamp then PLayered (v, ty, wildPat sub, tmpSlot, sp, n)
                         else go sub
                     | _ => wildPat q)
                | PTyped (q', t, sp, n) => PTyped (go q', t, sp, n)
                | PTuple (ps, sp, n) => PTuple (List.map go ps, sp, n)
                | PRecord (fs, flex, sp, slots, n) =>
                    PRecord (List.map (fn (l, q', qsp) => (l, go q', qsp)) fs, flex, sp, slots, n)
                | PList (ps, sp, n) => PList (List.map go ps, sp, n)
                | PApp (id, slot, q', sp, n) => PApp (id, slot, go q', sp, n)
                | POr (ps, sp, n) => POr (List.map go ps, sp, n)
                | _ => q
            in go p end
          fun dummyEvOf (mono : bool) (cs : Ty.rec_constraint list) : lexp =
            let
              fun adj t =
                if mono then
                  let val m = List.foldl (fn (gg, acc) => IntMap.insert (acc, gg, Ty.unit)) IntMap.empty (Ty.gens t)
                  in Ty.subst m t end
                else t
              fun dummyFn ty =
                let
                  val p = MatchComp.freshVar ()
                in Fn (p, ty, Mark (Source.noSpan, raiseBuiltin exnBind)) end
              fun item c =
                case c of
                  Ty.COpOrdHash _ =>
                    (case Ty.evItemTys c of
                       [tupTy] =>
                         (case Ty.view (adj tupTy) of
                            Ty.Tuple [t1, t2, t3] => [Tuple [dummyFn t1, dummyFn t2, dummyFn t3]]
                          | _ => [Unit])
                     | _ => [Unit])
                | _ => List.map (fn t => dummyFn (adj t)) (Ty.evItemTys c)
            in
              Tuple (List.concat (List.map item cs))
            end
          fun bindSingleVar (vname, stamp, g, e, k) =
            ((case primAliasOf e of
                SOME (prim, _) => primAliases := IntMap.insert (!primAliases, stamp, prim)
              | NONE => ());
             let
               val (cs, fty) =
                 case IntTable.find (Ty.binders, stamp) of
                   SOME t => registerValScheme (stamp, t)
                 | NONE => ([], Ty.unit)
             in
               if List.null cs then
                 let val e' = transExp e
                 in nameFun (vname, e'); MatchComp.bindVar (stamp, g, e', k ()) end
               else
                 let
                   val evP = MatchComp.freshVar ()
                   val e' = withEvScope (evP, cs, fn () => transExp e)
                   val fn' = Fn (evP, fty, e')
                 in nameFun (vname, fn'); MatchComp.bindVar (stamp, g, fn', k ()) end
             end)
          fun bindAllVarsFrom (p, allStamp, allGlobal, allTy, k) =
            let
              val vars = List.rev (collectPatVars (p, []))
              val varSchemes =
                List.map (fn (vname, stamp, g) =>
                  let
                    val (cs, fty) =
                      case IntTable.find (Ty.binders, stamp) of
                        SOME t => registerValScheme (stamp, t)
                      | NONE => ([], Ty.unit)
                  in (vname, stamp, g, cs, fty) end) vars
              val allCs = Ty.constraintsExcluding (#ids (!enclosingEv)) allTy
              val anyGlobal = List.exists (fn (_, _, g, _, _) => g) varSchemes
              fun srcExp () = useOf (if allGlobal then Global allStamp else Var allStamp, allStamp, allTy)
              val anyGlobal = List.exists (fn (_, _, g, _, _) => g) varSchemes
              fun bindAll [] = k ()
                | bindAll ((vname, stamp, g, cs, fty) :: rest) =
                    let
                      val tmp = MatchComp.freshVar ()
                      val p' = projectOnePat (p, stamp, tmp)
                      val t = MatchComp.freshVar ()
                      fun matchExpr () =
                        Let (t, srcExp (),
                          MatchComp.compileMatch (t, [(p', Var tmp)], Mark (spanOfPat p, raiseBuiltin exnBind)))
                      val rhs =
                        if List.null cs then
                          if List.null allCs then matchExpr ()
                          else if anyGlobal then
                            let val evDummy = MatchComp.freshVar ()
                            in Let (evDummy, dummyEvOf false allCs, withEvScope (evDummy, allCs, matchExpr)) end
                          else
                            let
                              val chk = MatchComp.freshVar ()
                              val evDummy = MatchComp.freshVar ()
                              val chkBody = withEvScope (evDummy, allCs, matchExpr)
                              val resTy = case IntTable.find (Ty.binders, stamp) of SOME bt => Ty.fromTypes bt | NONE => Ty.unit
                              val evTy = Ty.evTupleTy allCs
                              fun monoEv t =
                                let val m = List.foldl (fn (gg, acc) => IntMap.insert (acc, gg, Ty.unit)) IntMap.empty (Ty.gens t)
                                in Ty.subst m t end
                            in
                              Let (chk, Fn (evDummy, Ty.arrow (evTy, resTy), chkBody),
                                App (Inst (Var chk, Ty.arrow (monoEv evTy, resTy)), dummyEvOf true allCs))
                            end
                        else
                          let
                            val evP = MatchComp.freshVar ()
                            val otherCs = List.filter (fn c =>
                              not (List.exists (fn c2 =>
                                case (c, c2) of
                                  (Ty.COpOrdHash i1, Ty.COpOrdHash i2) => i1 = i2
                                | (Ty.COpGetSet (i1, l1, _), Ty.COpGetSet (i2, l2, _)) => i1 = i2 andalso l1 = l2
                                | (Ty.COpExt (i1, l1, _, _), Ty.COpExt (i2, l2, _, _)) => i1 = i2 andalso l1 = l2
                                | (Ty.COpRestrict (i1, ls1, _), Ty.COpRestrict (i2, ls2, _)) => i1 = i2 andalso ls1 = ls2
                                | (Ty.COpMerge (i1, _, _), Ty.COpMerge (i2, _, _)) => i1 = i2
                                | (Ty.COpMergeRight (i1, _, _), Ty.COpMergeRight (i2, _, _)) => i1 = i2
                                | _ => false) cs)) allCs
                            fun body () =
                              if List.null otherCs then matchExpr ()
                              else
                                let
                                  val evOther = MatchComp.freshVar ()
                                in
                                  Let (evOther, dummyEvOf (not anyGlobal) otherCs,
                                    withEvScope (evOther, otherCs, matchExpr))
                                end
                          in Fn (evP, fty, withEvScope (evP, cs, body)) end
                    in
                      nameFun (vname, rhs);
                      MatchComp.bindVar (stamp, g, rhs, bindAll rest)
                    end
              val restExpr = bindAll varSchemes
            in
              if irrefutPat p then restExpr
              else
                let
                  val tCheck = MatchComp.freshVar ()
                  fun checkBody () =
                    Let (tCheck, srcExp (),
                      MatchComp.compileMatch (tCheck, [(wildPat p, Unit)], Mark (spanOfPat p, raiseBuiltin exnBind)))
                in
                  if List.null allCs then Seq (checkBody (), restExpr)
                  else if anyGlobal then
                    let val evDummy = MatchComp.freshVar ()
                    in Seq (Let (evDummy, dummyEvOf false allCs, withEvScope (evDummy, allCs, checkBody)), restExpr) end
                  else
                    let
                      val chk = MatchComp.freshVar ()
                      val evDummy = MatchComp.freshVar ()
                      val evTy = Ty.evTupleTy allCs
                      fun monoEv t =
                        let val m = List.foldl (fn (gg, acc) => IntMap.insert (acc, gg, Ty.unit)) IntMap.empty (Ty.gens t)
                        in Ty.subst m t end
                    in
                      Seq (Let (chk, Fn (evDummy, Ty.arrow (evTy, Ty.unit),
                                      withEvScope (evDummy, allCs, checkBody)),
                             App (Inst (Var chk, Ty.arrow (monoEv evTy, Ty.unit)), dummyEvOf true allCs)),
                           restExpr)
                    end
                end
            end
          fun one ((p, e), k) =
            case p of
              PVar ((_, vname), slot, sp, _) =>
                (case patInfo (slot, sp) of
                   PIVar (stamp, g) => bindSingleVar (vname, stamp, g, e, k)
                 | _ => general (p, e, k))
            | PWild (_, _) => Seq (transExp e, k ())
            | PTyped (q, _, _, _) => one ((q, e), k)
            | PTuple (ps, _, _) =>
                (case stripTyped e of
                   ETuple (es, _, _) =>
                     if hasPolyConstraints p andalso List.length ps = List.length es andalso Elaborate.nonexpansive e then
                       ListPair.foldr (fn (p', e', acc) => one ((p', e'), fn () => acc)) (k ()) (ps, es)
                     else if hasPolyConstraints p then generalPoly (p, e, k)
                     else general (p, e, k)
                 | _ => if hasPolyConstraints p then generalPoly (p, e, k) else general (p, e, k))
            | PRecord (pfs, _, _, _, _) =>
                (case stripTyped e of
                   ERecord (efs, _, _) =>
                     if hasPolyConstraints p andalso Elaborate.nonexpansive e then
                       let
                         val pairs = List.map (fn (l, q, _) =>
                           case List.find (fn (l2, _, _) => l2 = l) efs of
                             SOME (_, ex, _) => (q, ex)
                           | NONE => bug (spanOfPat p, "missing record field in val binding")) pfs
                         val extras = List.filter (fn (l2, _, _) =>
                           not (List.exists (fn (l, _, _) => l = l2) pfs)) efs
                         fun bindRest () =
                           List.foldr (fn ((_, ex, _), acc) => Seq (transExp ex, acc)) (k ()) extras
                       in
                         List.foldr (fn (pair, acc) => one (pair, fn () => acc)) (bindRest ()) pairs
                       end
                     else if hasPolyConstraints p then generalPoly (p, e, k)
                     else general (p, e, k)
                 | _ => if hasPolyConstraints p then generalPoly (p, e, k) else general (p, e, k))
            | PApp (_, pSlot, subP, _, _) =>
                (case stripTyped e of
                   EApp (conE, argE, _, _) =>
                     if hasPolyConstraints p andalso sameCtor (pSlot, conE) andalso Elaborate.nonexpansive argE then
                       one ((subP, argE), k)
                     else if hasPolyConstraints p then generalPoly (p, e, k)
                     else general (p, e, k)
                 | _ => if hasPolyConstraints p then generalPoly (p, e, k) else general (p, e, k))
            | PList (ps, _, _) =>
                (case stripTyped e of
                   EList (es, _, _, _) =>
                     if hasPolyConstraints p andalso List.length ps = List.length es andalso Elaborate.nonexpansive e then
                       ListPair.foldr (fn (p', e', acc) => one ((p', e'), fn () => acc)) (k ()) (ps, es)
                     else if hasPolyConstraints p then generalPoly (p, e, k)
                     else general (p, e, k)
                 | _ => if hasPolyConstraints p then generalPoly (p, e, k) else general (p, e, k))
            | PLayered (vname, _, subP, slot, sp, _) =>
                if Elaborate.nonexpansive e andalso hasPolyConstraints p then
                  (case patInfo (slot, sp) of
                     PIVar (stamp, g) =>
                       let
                         val allTy = case IntTable.find (Ty.binders, stamp) of SOME t => t | NONE => Types.unitTy
                       in
                         bindSingleVar (vname, stamp, g, e, fn () => bindAllVarsFrom (subP, stamp, g, allTy, k))
                       end
                   | _ => generalPoly (p, e, k))
                else if hasPolyConstraints p then generalPoly (p, e, k)
                else general (p, e, k)
            | _ => if hasPolyConstraints p then generalPoly (p, e, k) else general (p, e, k)
          and generalPoly (p, e, k) =
            let
              val vars = List.rev (collectPatVars (p, []))
              val varSchemes =
                List.map (fn (vname, stamp, g) =>
                  let
                    val (cs, fty) =
                      case IntTable.find (Ty.binders, stamp) of
                        SOME t => registerValScheme (stamp, t)
                      | NONE => ([], Ty.unit)
                  in (vname, stamp, g, cs, fty) end) vars
              val allTys =
                List.mapPartial (fn (_, stamp, _, _, _) => IntTable.find (Ty.binders, stamp)) varSchemes
              val allCs =
                case allTys of
                  [] => []
                | ts => Ty.constraintsExcluding (#ids (!enclosingEv)) (Types.tupleTy ts)
              val anyGlobal = List.exists (fn (_, _, g, _, _) => g) varSchemes
              fun bindAll [] = k ()
                | bindAll ((vname, stamp, g, cs, fty) :: rest) =
                    let
                      val tmp = MatchComp.freshVar ()
                      val p' = projectOnePat (p, stamp, tmp)
                      val t = MatchComp.freshVar ()
                      fun matchExpr () =
                        Let (t, transExp e,
                          MatchComp.compileMatch (t, [(p', Var tmp)], Mark (spanOfPat p, raiseBuiltin exnBind)))
                      val rhs =
                        if List.null cs then
                          if List.null allCs then matchExpr ()
                          else if anyGlobal then
                            let val evDummy = MatchComp.freshVar ()
                            in Let (evDummy, dummyEvOf false allCs, withEvScope (evDummy, allCs, matchExpr)) end
                          else
                            let
                              val chk = MatchComp.freshVar ()
                              val evDummy = MatchComp.freshVar ()
                              val chkBody = withEvScope (evDummy, allCs, matchExpr)
                              val resTy = case IntTable.find (Ty.binders, stamp) of SOME bt => Ty.fromTypes bt | NONE => Ty.unit
                              val evTy = Ty.evTupleTy allCs
                              fun monoEv t =
                                let val m = List.foldl (fn (gg, acc) => IntMap.insert (acc, gg, Ty.unit)) IntMap.empty (Ty.gens t)
                                in Ty.subst m t end
                            in
                              Let (chk, Fn (evDummy, Ty.arrow (evTy, resTy), chkBody),
                                App (Inst (Var chk, Ty.arrow (monoEv evTy, resTy)), dummyEvOf true allCs))
                            end
                        else
                          let
                            val evP = MatchComp.freshVar ()
                            val otherCs = List.filter (fn c =>
                              not (List.exists (fn c2 =>
                                case (c, c2) of
                                  (Ty.COpOrdHash i1, Ty.COpOrdHash i2) => i1 = i2
                                | (Ty.COpGetSet (i1, l1, _), Ty.COpGetSet (i2, l2, _)) => i1 = i2 andalso l1 = l2
                                | (Ty.COpExt (i1, l1, _, _), Ty.COpExt (i2, l2, _, _)) => i1 = i2 andalso l1 = l2
                                | (Ty.COpRestrict (i1, ls1, _), Ty.COpRestrict (i2, ls2, _)) => i1 = i2 andalso ls1 = ls2
                                | (Ty.COpMerge (i1, _, _), Ty.COpMerge (i2, _, _)) => i1 = i2
                                | (Ty.COpMergeRight (i1, _, _), Ty.COpMergeRight (i2, _, _)) => i1 = i2
                                | _ => false) cs)) allCs
                            fun body () =
                              if List.null otherCs then matchExpr ()
                              else
                                let
                                  val evOther = MatchComp.freshVar ()
                                in
                                  Let (evOther, dummyEvOf (not anyGlobal) otherCs,
                                    withEvScope (evOther, otherCs, matchExpr))
                                end
                          in Fn (evP, fty, withEvScope (evP, cs, body)) end
                    in
                      nameFun (vname, rhs);
                      MatchComp.bindVar (stamp, g, rhs, bindAll rest)
                    end
              val restExpr = bindAll varSchemes
            in
              if irrefutPat p then restExpr
              else
                let
                  val tCheck = MatchComp.freshVar ()
                  fun checkBody () =
                    Let (tCheck, transExp e,
                      MatchComp.compileMatch (tCheck, [(wildPat p, Unit)], Mark (spanOfPat p, raiseBuiltin exnBind)))
                in
                  if List.null allCs then Seq (checkBody (), restExpr)
                  else if anyGlobal then
                    let val evDummy = MatchComp.freshVar ()
                    in Seq (Let (evDummy, dummyEvOf false allCs, withEvScope (evDummy, allCs, checkBody)), restExpr) end
                  else
                    let
                      val chk = MatchComp.freshVar ()
                      val evDummy = MatchComp.freshVar ()
                      val evTy = Ty.evTupleTy allCs
                      fun monoEv t =
                        let val m = List.foldl (fn (gg, acc) => IntMap.insert (acc, gg, Ty.unit)) IntMap.empty (Ty.gens t)
                        in Ty.subst m t end
                    in
                      Seq (Let (chk, Fn (evDummy, Ty.arrow (evTy, Ty.unit),
                                      withEvScope (evDummy, allCs, checkBody)),
                             App (Inst (Var chk, Ty.arrow (monoEv evTy, Ty.unit)), dummyEvOf true allCs)),
                           restExpr)
                    end
                end
            end
          and general (p, e, k) =
            let val t = MatchComp.freshVar ()
            in Let (t, transExp e, MatchComp.compileMatch (t, [(p, k ())], Mark (spanOfPat p, raiseBuiltin exnBind))) end
          fun go [] = k ()
            | go (b :: rest) = one (b, fn () => go rest)
        in go binds end
    | DValRec (_, binds, _, _) =>
        let
          fun vars p =
            case recBindVars p of
              SOME (vs, _) => List.map (fn (_, slot, sp) => patInfo (slot, sp)) vs
            | NONE => bug (spanOfPat p, "val rec pattern")
          fun nameOf p = case recBindVars p of SOME ((n, _, _) :: _, _) => SOME n | _ => NONE
          val infos =
            List.map (fn (p, e) =>
                        let val vs = vars p
                        in
                          List.app (fn PIVar (s, _) =>
                                         (case IntTable.find (Ty.binders, s) of
                                            SOME t => ignore (registerValScheme (s, t))
                                          | NONE => ())
                                     | _ => ()) vs;
                          (vs, nameOf p, e)
                        end) binds
          val groups =
            List.map (fn (vs, nOpt, e) =>
                        let
                          val e' =
                            case vs of
                              PIVar (s0, _) :: _ =>
                                (case IntTable.find (Ty.binders, s0) of
                                   SOME t =>
                                     let val (cs, fty) = registerValScheme (s0, t)
                                     in
                                       if List.null cs then transExp e
                                       else
                                         let val evP = MatchComp.freshVar ()
                                         in Fn (evP, fty, withEvScope (evP, cs, fn () => transExp e)) end
                                     end
                                 | NONE => transExp e)
                            | [] => transExp e
                            | _ => transExp e
                        in case nOpt of SOME n => nameFun (n, e') | NONE => (); (vs, e') end) infos
          val primaries =
            List.map (fn ([], e) => (PIVar (MatchComp.freshVar (), false), e)
                       | (v :: _, e) => (v, e)) groups
          fun aliases [] = k ()
            | aliases ((PIVar (s0, g0) :: rest, _) :: more) =
                List.foldr (fn (PIVar (s, g), body) =>
                                MatchComp.bindVar (s, g, if g0 then Global s0 else Var s0, body)
                             | (_, body) => body)
                           (aliases more) rest
            | aliases (_ :: more) = aliases more
        in transRecBindings (primaries, fn () => aliases groups) end
    | DFun (_, fundefs, _, _) =>
        let
          val registered =
            List.map (fn (f : fundef) =>
                        case patInfo (#info f, #span f) of
                          pinfo as PIVar (stamp, _) =>
                            (case IntTable.find (Ty.binders, stamp) of
                               SOME t => (f, pinfo, registerValScheme (stamp, t))
                             | NONE => bug (#span f, "function without a type"))
                        | _ => bug (#span f, "function declared as no variable")) fundefs
          fun transFundef (f : fundef, pinfo, (cs, fty)) =
            let
              val arity = case #clauses f of c :: _ => List.length (#pats c) | [] => 0
              val params = List.tabulate (arity, fn _ => MatchComp.freshVar ())
              val fn' =
                if List.null cs then
                  let
                    val clauses = List.map (fn {pats, body, ...} => (pats, transExp body)) (#clauses f)
                    val body = MatchComp.compileClauses (params, clauses, Mark (#span f, raiseBuiltin exnMatch))
                    fun fns ([], _) = body
                      | fns (x :: xs, t) = Fn (x, t, fns (xs, codomain t))
                  in Mark (#span f, fns (params, fty)) end
                else
                  let
                    val evP = MatchComp.freshVar ()
                    val body = withEvScope (evP, cs, fn () =>
                      let val clauses = List.map (fn {pats, body, ...} => (pats, transExp body)) (#clauses f)
                      in MatchComp.compileClauses (params, clauses, Mark (#span f, raiseBuiltin exnMatch)) end)
                    fun fns ([], _) = body
                      | fns (x :: xs, t) = Fn (x, t, fns (xs, codomain t))
                  in Mark (#span f, Fn (evP, fty, fns (params, codomain fty))) end
              val () = nameFun (#name f, fn')
            in
              (pinfo, fn')
            end
        in transRecBindings (List.map transFundef registered, k) end
    | DType _ => k ()
    | DDatatype _ => k ()
    | DDatatypeRepl _ => k ()
    | DAbstype (_, _, decs, _, _) => transDecs (decs, k)     (* dynamically local datatype ... in decs end *)
    | DException (exbinds, _, _) =>
        let
          fun go [] = k ()
            | go (ExnDecl (name, _, slot, sp, _) :: rest) =
              (case patInfo (slot, sp) of
                 PIExn info => MatchComp.bindVar (#stamp info, #isGlobal info, NewExn name, go rest)
               | _ => bug (sp, "exception declaration"))
            | go (ExnRepl _ :: rest) = go rest
        in go exbinds end
    | DLocal (d1, d2, _, _) => transDecs (d1, fn () => transDecs (d2, k))
    | DOpen _ => k ()
    | DInfix _ => k ()
    | DInfixr _ => k ()
    | DNonfix _ => k ()
    | DOverload _ => k ()
    | DOrderType (_, slot, cmpExp, hashOpt, sp, _) =>
        (case !slot of
           NONE => bug (sp, "order type not elaborated")
         | SOME tc =>
             (case IntMap.find (!Elaborate.orderTypes, #stamp tc) of
                NONE => bug (sp, "order type missing in registry")
              | SOME {cmp, hash, global} =>
                  (case hashOpt of
                     SOME hExp =>
                       MatchComp.bindVar (cmp, global, transExp cmpExp,
                         MatchComp.bindVar (hash, global, transExp hExp, k ()))
                   | NONE =>
                       let val tmp = MatchComp.freshVar ()
                       in
                         Let (tmp, transExp cmpExp,
                           MatchComp.bindVar (cmp, global, Select (0, Var tmp),
                             MatchComp.bindVar (hash, global, Select (1, Var tmp), k ())))
                       end)))
    | DStructure (binds, _, _) =>
        let
          fun go [] = k ()
            | go ((b : strbind) :: rest) =
                let
                  val saved = !structPath
                  val () = structPath := #name b :: saved
                in
                  transStrexp (#strexp b, fn () => (structPath := saved; go rest))
                end
        in go binds end
    | DSignature _ => k ()
    | DFunctor (binds, _, _) =>
        let fun go [] = k () | go (b :: rest) = functorFun (b, go rest)
        in go binds end

  (* ---- Experimental relation expression lowering (V6) ---- *)

  and relRtEnv sp =
    case !Elaborate.relRtEnv of
      SOME e => e
    | NONE => bug (sp, "RelRt structure not in scope for relational operation")

  and orderInfo sp =
    case !Elaborate.orderTypeInfo of
      SOME i => i
    | NONE => bug (sp, "order/option metadata not initialized for relational operation")

  and relVal (sp, name : string) : int * Ty.ty =
    case Env.findVal (relRtEnv sp, ([], name)) of
      SOME (Env.Val {stamp, scheme, global = true}) => (stamp, Ty.fromTypes scheme)
    | SOME (Env.Val {stamp, scheme, global = false}) => (stamp, Ty.fromTypes scheme)
    | _ => bug (sp, "RelRt." ^ name ^ " not found")

  and relConInfo (sp, name : string) : coninfo * Ty.ty =
    case Env.findVal (relRtEnv sp, ([], name)) of
      SOME (Env.Con {info, scheme}) => (info, Ty.fromTypes scheme)
    | SOME (Env.ConAsVal {info, scheme}) => (info, Ty.fromTypes scheme)
    | _ => bug (sp, "RelRt constructor " ^ name ^ " not found")

  and instVal (sp, name : string, wantTy : Ty.ty) : lexp =
    let val (stamp, schemeTy) = relVal (sp, name)
    in if Ty.equal (schemeTy, wantTy) then Global stamp else Inst (Global stamp, wantTy) end

  and relCall (sp, name : string, wantTy : Ty.ty, args : lexp list) : lexp =
    List.foldl (fn (a, f) => App (f, a)) (instVal (sp, name, wantTy)) args

  and relStrConst (s : string) : lexp =
    Const (CString s, Ty.fromTypes Types.stringTy)

  and relListExp (elemTy : Ty.ty, elems : lexp list) : lexp =
    let val lt = Ty.con (#stamp Types.listTycon, "list", [elemTy])
    in List.foldr (fn (x, acc) => Con (Types.consTag (), lt, Tuple [x, acc])) (Con0 (Types.nilTag (), lt)) elems end

  and relTyOf (rTy : Ty.ty) : Ty.ty =
    case !Types.relRtStamp of
      SOME s => Ty.con (s, "t", [rTy])
    | NONE => rTy

  and relDictTyOf (a : Ty.ty) : Ty.ty =
    let val oi = orderInfo Source.noSpan
        val ordT = Ty.fromTypes (#orderTy oi)
    in
      Ty.tuple [Ty.arrow (Ty.tuple [a, a], ordT),
                Ty.arrow (a, Ty.fromTypes Types.wordTy),
                Ty.arrow (a, Ty.fromTypes Types.stringTy)]
    end

  and relSpecTyOf (r : Ty.ty) : Ty.ty =
    let
      val strT = Ty.fromTypes Types.stringTy
      val strListT = Ty.con (#stamp Types.listTycon, "list", [strT])
      val fdListT = Ty.con (#stamp Types.listTycon, "list", [Ty.tuple [strListT, strListT]])
      val dT = relDictTyOf r
    in
      Ty.tuple [fdListT, dT, strListT, dT, strListT]
    end

  and makeDictExp (sp, a : Ty.ty, cmpExp : lexp, hashExp : lexp) : lexp =
    let
      val oi = orderInfo sp
      val ordT = Ty.fromTypes (#orderTy oi)
      val argRecT = Ty.tuple [Ty.arrow (Ty.tuple [a, a], ordT), Ty.arrow (a, Ty.fromTypes Types.wordTy)]
      val wantT = Ty.arrow (argRecT, relDictTyOf a)
    in
      relCall (sp, "makeDict", wantT, [Tuple [cmpExp, hashExp]])
    end

  and dictOfTy (visited : (int * int * int) list, sp, t : Ty.ty, allowNonComp : bool) : lexp =
    let
      val oi = orderInfo sp
      val ordT = Ty.fromTypes (#orderTy oi)
      val wordT = Ty.fromTypes Types.wordTy
      fun ord0 tag = Con0 (tag, ordT)
      fun trivialDict () =
        let
          val px = MatchComp.freshVar ()
          val hx = MatchComp.freshVar ()
          val cmpFn = Fn (px, Ty.arrow (Ty.tuple [t, t], ordT), ord0 (#equalTag oi))
          val hashFn = Fn (hx, Ty.arrow (t, wordT), Const (CWord (IntInf.fromInt 0), wordT))
        in makeDictExp (sp, t, cmpFn, hashFn) end
      fun cmpPair (d, xExp, yExp) =
        App (Select (0, d), Tuple [xExp, yExp])
      fun hashOne (d, xExp) =
        App (Select (1, d), xExp)
      fun hashCombExp (h1, h2) =
        relCall (sp, "hashCombine", Ty.arrow (Ty.tuple [wordT, wordT], wordT), [Tuple [h1, h2]])
      fun hashTagExp tag =
        relCall (sp, "hashTag", Ty.arrow (Ty.int, wordT), [Const (CInt (IntInf.fromInt tag), Ty.int)])
      fun contramapExp (bTy, aTy, projFn, dExp) =
        let val want = Ty.arrow (Ty.arrow (bTy, aTy), Ty.arrow (relDictTyOf aTy, relDictTyOf bTy))
        in relCall (sp, "contramapDict", want, [projFn, dExp]) end
      fun checkIntCmp () = Select (0, instVal (sp, "intDict", relDictTyOf Ty.int))
      val ordStamp =
        case Ty.view ordT of Ty.Con (s, _, _) => s | _ => ~1
      val optStamp =
        case #optFcn oi of
          SOME (Types.TName c) => #stamp c
        | SOME (Types.TAbbrev ([p], body)) =>
            (case Ty.view (Ty.fromTypes body) of Ty.Con (s, _, _) => s | _ => ~1)
        | _ => ~1
    in
      case List.find (fn (tid, _, _) => tid = Ty.id t) visited of
        SOME (_, cmpId, hashId) => makeDictExp (sp, t, Var cmpId, Var hashId)
      | NONE =>
          case Ty.view t of
            Ty.Tuple [] => instVal (sp, "unitDict", relDictTyOf Ty.unit)
          | Ty.Tuple [a] =>
              let val x = MatchComp.freshVar ()
              in contramapExp (t, a, Fn (x, Ty.arrow (t, a), Select (0, Var x)),
                               dictOfTy (visited, sp, a, allowNonComp)) end
          | Ty.Tuple ts =>
              let
                val dicts = List.map (fn a => (MatchComp.freshVar (), dictOfTy (visited, sp, a, allowNonComp))) ts
                val dVars = List.map (Var o #1) dicts
                val p = MatchComp.freshVar ()
                val x = MatchComp.freshVar ()
                val y = MatchComp.freshVar ()
                fun cmpFields (_, []) = ord0 (#equalTag oi)
                  | cmpFields (i, [d]) = cmpPair (d, Select (i, Var x), Select (i, Var y))
                  | cmpFields (i, d :: rest) =
                      let
                        val ovar = MatchComp.freshVar ()
                        val ce = cmpPair (d, Select (i, Var x), Select (i, Var y))
                      in
                        Let (ovar, ce,
                          Switch (ConTag (Var ovar),
                            [(#equalTag oi, cmpFields (i + 1, rest))],
                            Var ovar))
                      end
                val cmpFn = Fn (p, Ty.arrow (Ty.tuple [t, t], ordT),
                  Let (x, Select (0, Var p),
                    Let (y, Select (1, Var p), cmpFields (0, dVars))))
                val hx = MatchComp.freshVar ()
                val hBody =
                  let
                    fun go (i, [], acc) = acc
                      | go (i, d :: rest, acc) =
                          let val h = hashOne (d, Select (i, Var hx))
                          in go (i + 1, rest, if i = 0 then h else hashCombExp (acc, h)) end
                  in go (0, dVars, Const (CWord (IntInf.fromInt 1), wordT)) end
                val hashFn = Fn (hx, Ty.arrow (t, wordT), hBody)
                val dictBody = makeDictExp (sp, t, cmpFn, hashFn)
              in
                List.foldr (fn ((dv, dExp), body) => Let (dv, dExp, body)) dictBody dicts
              end
          | Ty.Con (stamp, _, args) =>
              (case IntMap.find (!Elaborate.orderTypes, stamp) of
                 SOME {cmp, hash, global} =>
                   let val cRef = if global then Global cmp else Var cmp
                       val hRef = if global then Global hash else Var hash
                   in makeDictExp (sp, t, cRef, hRef) end
               | NONE =>
                   if stamp = #stamp Types.intTycon then instVal (sp, "intDict", relDictTyOf t)
                   else if stamp = #stamp Types.wordTycon then instVal (sp, "wordDict", relDictTyOf t)
                   else if stamp = #stamp Types.realTycon then instVal (sp, "realDict", relDictTyOf t)
                   else if stamp = #stamp Types.charTycon then instVal (sp, "charDict", relDictTyOf t)
                   else if stamp = #stamp Types.stringTycon then instVal (sp, "stringDict", relDictTyOf t)
                   else if stamp = #stamp Types.boolTycon then instVal (sp, "boolDict", relDictTyOf t)
                   else if stamp = #stamp Types.int64Tycon then instVal (sp, "int64Dict", relDictTyOf t)
                   else if stamp = #stamp Types.word64Tycon then instVal (sp, "word64Dict", relDictTyOf t)
                   else if stamp = #stamp Types.intinfTycon then instVal (sp, "intinfDict", relDictTyOf t)
                   else if stamp = ordStamp andalso List.null args then instVal (sp, "orderDict", relDictTyOf t)
                   else if stamp = #stamp Types.listTycon andalso List.length args = 1 then
                     let val a = List.hd args
                         val want = Ty.arrow (relDictTyOf a, relDictTyOf t)
                     in relCall (sp, "listDict", want, [dictOfTy (visited, sp, a, allowNonComp)]) end
                   else if stamp = #stamp Types.vectorTycon andalso List.length args = 1 then
                     let val a = List.hd args
                         val want = Ty.arrow (relDictTyOf a, relDictTyOf t)
                     in relCall (sp, "vectorDict", want, [dictOfTy (visited, sp, a, allowNonComp)]) end
                   else if stamp = optStamp andalso List.length args = 1 then
                     let val a = List.hd args
                         val want = Ty.arrow (relDictTyOf a, relDictTyOf t)
                     in relCall (sp, "optionDict", want, [dictOfTy (visited, sp, a, allowNonComp)]) end
                   else if (case !Types.relRtStamp of SOME rs => stamp = rs | NONE => false) andalso List.length args = 1 then
                     let val a = List.hd args
                         val want = Ty.arrow (relDictTyOf a, relDictTyOf t)
                     in relCall (sp, "relDict", want, [dictOfTy (visited, sp, a, allowNonComp)]) end
                   else
                     case Ty.datatypeOf stamp of
                       SOME info =>
                         let
                           val cmpId = MatchComp.freshVar ()
                           val hashId = MatchComp.freshVar ()
                           val cmpTy = Ty.arrow (Ty.tuple [t, t], ordT)
                           val hashTy = Ty.arrow (t, wordT)
                           val visited' = (Ty.id t, cmpId, hashId) :: visited
                           val ncons = Vector.length (#cons info)
                           val p = MatchComp.freshVar ()
                           val x = MatchComp.freshVar ()
                           val y = MatchComp.freshVar ()
                           val tx = MatchComp.freshVar ()
                           val tyV = MatchComp.freshVar ()
                           val ordV = MatchComp.freshVar ()
                           fun argDict tag =
                             case Ty.conArg (stamp, args, tag) of
                               SOME (SOME argT) => SOME (argT, dictOfTy (visited', sp, argT, allowNonComp))
                             | _ => NONE
                           fun cmpArm tag =
                             case argDict tag of
                               NONE => ord0 (#equalTag oi)
                             | SOME (_, d) =>
                                 let val body = cmpPair (d, Decon (tag, Var x), Decon (tag, Var y))
                                 in
                                   if ncons <= 1 then body
                                   else
                                     Switch (Var tyV,
                                       List.tabulate (ncons - 1, fn j => (j, if j = tag then body else ord0 (#equalTag oi))),
                                       if tag = ncons - 1 then body else ord0 (#equalTag oi))
                                 end
                           val sameTagExp =
                             if ncons <= 1 then cmpArm 0
                             else Switch (Var tx, List.tabulate (ncons - 1, fn i => (i, cmpArm i)), cmpArm (ncons - 1))
                           val cmpBody =
                             Let (x, Select (0, Var p),
                               Let (y, Select (1, Var p),
                                 if ncons <= 1 then sameTagExp
                                 else
                                   Let (tx, ConTag (Var x),
                                     Let (tyV, ConTag (Var y),
                                       Let (ordV, App (checkIntCmp (), Tuple [Var tx, Var tyV]),
                                         Switch (ConTag (Var ordV),
                                           [(#equalTag oi, sameTagExp)],
                                           Var ordV))))))
                           val hx = MatchComp.freshVar ()
                           fun hashArm tag =
                             case argDict tag of
                               NONE => hashTagExp tag
                             | SOME (_, d) => hashCombExp (hashTagExp tag, hashOne (d, Decon (tag, Var hx)))
                           val hashBody =
                             if ncons <= 1 then hashArm 0
                             else Switch (ConTag (Var hx), List.tabulate (ncons - 1, fn i => (i, hashArm i)), hashArm (ncons - 1))
                         in
                           LetRec ([(cmpId, cmpTy, Fn (p, cmpTy, cmpBody)),
                                    (hashId, hashTy, Fn (hx, hashTy, hashBody))],
                             makeDictExp (sp, t, Var cmpId, Var hashId))
                         end
                     | NONE =>
                         if allowNonComp then trivialDict ()
                         else bug (sp, "non-comparable type in relation key: " ^ Ty.toString t))
          | _ =>
              if allowNonComp then trivialDict ()
              else bug (sp, "non-comparable polymorphic/function key type: " ^ Ty.toString t)
    end

  and dictOf (sp, t : Types.ty, allowNonComp : bool) : lexp =
    dictOfTy ([], sp, Ty.fromTypes t, allowNonComp)

  and dictForAttrs (sp, allFields : (string * Types.ty) list, attrNames : string list) : lexp =
    let
      val rowT = Ty.fromTypes (Types.TRecord allFields)
      fun idxOf a =
        case Types.labelIndex (allFields, a) of
          SOME i => (i, #2 (List.nth (allFields, i)))
        | NONE => bug (sp, "key attribute missing: " ^ a)
    in
      case attrNames of
        [] =>
          let
            val r = MatchComp.freshVar ()
            val proj = Fn (r, Ty.arrow (rowT, Ty.unit), Unit)
            val want = Ty.arrow (Ty.arrow (rowT, Ty.unit), Ty.arrow (relDictTyOf Ty.unit, relDictTyOf rowT))
          in
            relCall (sp, "contramapDict", want, [proj, instVal (sp, "unitDict", relDictTyOf Ty.unit)])
          end
      | [a] =>
          let
            val (i, colTypesTy) = idxOf a
            val colT = Ty.fromTypes colTypesTy
            val r = MatchComp.freshVar ()
            val proj = Fn (r, Ty.arrow (rowT, colT), Select (i, Var r))
            val want = Ty.arrow (Ty.arrow (rowT, colT), Ty.arrow (relDictTyOf colT, relDictTyOf rowT))
          in
            relCall (sp, "contramapDict", want, [proj, dictOfTy ([], sp, colT, false)])
          end
      | _ =>
          let
            val idxs = List.map idxOf attrNames
            val subT = Ty.tuple (List.map (Ty.fromTypes o #2) idxs)
            val r = MatchComp.freshVar ()
            val proj = Fn (r, Ty.arrow (rowT, subT), Tuple (List.map (fn (i, _) => Select (i, Var r)) idxs))
            val want = Ty.arrow (Ty.arrow (rowT, subT), Ty.arrow (relDictTyOf subT, relDictTyOf rowT))
          in
            relCall (sp, "contramapDict", want, [proj, dictOfTy ([], sp, subT, false)])
          end
    end

  and relSpecExp (sp, fields : (string * Types.ty) list, fdsOpt : (string list * string list) list option) : lexp =
    let
      val universe = List.map #1 fields
      val keyNames =
        case fdsOpt of
          NONE => universe
        | SOME fs => (case FdSet.candidateKeys {universe = universe, fds = fs} of k :: _ => k | [] => universe)
      val keyDict = dictForAttrs (sp, fields, keyNames)
      val rowDict = dictOf (sp, Types.TRecord fields, true)
      val strT = Ty.fromTypes Types.stringTy
      val strListT = Ty.con (#stamp Types.listTycon, "list", [strT])
      val schemaExp = relListExp (strT, List.map relStrConst universe)
      val keyNamesExp = relListExp (strT, List.map relStrConst keyNames)
      val fdsExp =
        relListExp (Ty.tuple [strListT, strListT],
          List.map (fn (ls, rs) =>
            Tuple [relListExp (strT, List.map relStrConst ls),
                   relListExp (strT, List.map relStrConst rs)])
            (getOpt (fdsOpt, [])))
    in
      Tuple [fdsExp, keyDict, keyNamesExp, rowDict, schemaExp]
    end

  and wrapRelCols (cols : (string * int * Types.ty) list, rowVar : lexp, fields : (string * Types.ty) list, body : lexp) : lexp =
    List.foldr (fn ((l, stamp, _), acc) =>
      case Types.labelIndex (fields, l) of
        SOME idx => Let (stamp, Select (idx, rowVar), acc)
      | NONE => acc) body cols

  and recordConstructExp (targetFields : (string * Types.ty) list,
                          getField : string * Types.ty -> lexp) : lexp =
    case targetFields of
      [] => Unit
    | _ => Tuple (List.map getField targetFields)

  and transRelExp (e : exp) : lexp =
    case e of
      ERelation (rows, _, slot, sp, _) =>
        let
          val relT = case !slot of SOME t => Types.resolve t | NONE => bug (sp, "relation literal without type")
          val (fields, fds) =
            case relT of
              Types.TRelation {fields, fds} => (fields, fds)
            | _ => bug (sp, "relation literal slot is not TRelation")
          val rowTypesTy = Types.TRecord fields
          val rowT = Ty.fromTypes rowTypesTy
          val listT = Ty.con (#stamp Types.listTycon, "list", [rowT])
          val want = Ty.arrow (relSpecTyOf rowT, Ty.arrow (listT, relTyOf rowT))
        in
          relCall (sp, "fromRows", want, [relSpecExp (sp, fields, fds), relListExp (rowT, List.map transExp rows)])
        end
    | ERelSelect (e1, pred, colsSlot, tySlot, sp, n) =>
        let
          val (fields, _) = case IntTable.find (Elaborate.relInputs, n) of SOME x => x | NONE => bug (sp, "select missing input fields")
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "select missing output slot")
          val (outFields, outFds) = case outT of Types.TRelation {fields, fds} => (fields, fds) | _ => (fields, NONE)
          val rowT = Ty.fromTypes (Types.TRecord outFields)
          val r = MatchComp.freshVar ()
          val predBody = wrapRelCols (!colsSlot, Var r, outFields, transExp pred)
          val predFn = Fn (r, Ty.arrow (rowT, Ty.bool), predBody)
          val colNames = List.map #1 outFields
          fun isPureConst x =
            case x of
              EScon _ => true
            | EVar (([], v), _, _, _) => not (List.exists (fn c => c = v) colNames)
            | EVar _ => true
            | ERecord (fs, _, _) => List.all (isPureConst o #2) fs
            | ETuple es_sp => List.all isPureConst (#1 es_sp)
            | EList (es, _, _, _) => List.all isPureConst es
            | ETyped (x', _, _, _) => isPureConst x'
            | _ => false
          fun isPureArg x =
            case x of
              EScon _ => true
            | EVar _ => true
            | ERecord (fs, _, _) => List.all (isPureArg o #2) fs
            | ETuple es_sp => List.all isPureArg (#1 es_sp)
            | EList (es, _, _, _) => List.all isPureArg es
            | ETyped (x', _, _, _) => isPureArg x'
            | _ => false
          fun isPureGuard x =
            case x of
              EVar (([], "false"), _, _, _) => false
            | EVar _ => true
            | ETyped (x', _, _, _) => isPureGuard x'
            | EAndalso (a, b, _, _) => isPureGuard a andalso isPureGuard b
            | EOrelse (a, b, _, _) => isPureGuard a andalso isPureGuard b
            | EApp (EVar (([], opName), _, _, _), arg, _, _) =>
                (case opName of
                   "=" => isPureArg arg
                 | "<>" => isPureArg arg
                 | "<" => isPureArg arg
                 | "<=" => isPureArg arg
                 | ">" => isPureArg arg
                 | ">=" => isPureArg arg
                 | "not" => isPureGuard arg
                 | _ => false)
            | _ => false
          fun conjuncts (EAndalso (a, b, _, _)) =
                if isPureGuard a then conjuncts a @ conjuncts b else conjuncts a
            | conjuncts x = [x]
          fun bareCol (EVar (([], v), _, _, _)) = if List.exists (fn c => c = v) colNames then SOME v else NONE
            | bareCol (ETyped (x, _, _, _)) = bareCol x
            | bareCol _ = NONE
          fun hasFreeCol x = not (isPureConst x)
          val (constInfo, constScheme) = relConInfo (sp, "ConstEq")
          val (attrInfo, _) = relConInfo (sp, "AttrEq")
          val hintT =
            case Types.prune (case !tySlot of SOME _ =>
                (case Env.findVal (relRtEnv sp, ([], "ConstEq")) of
                   SOME (Env.Con {scheme, ...}) => scheme
                 | SOME (Env.ConAsVal {scheme, ...}) => scheme
                 | _ => bug (sp, "ConstEq")) | NONE => bug (sp, "slot")) of
              _ =>
                let
                  val rawHint = case constScheme of _ => Ty.arrow (Ty.unit, Ty.unit)
                  val _ = rawHint
                in
                  case Env.findVal (relRtEnv sp, ([], "selectIndexed")) of
                    SOME (Env.Val {scheme, ...}) =>
                      (case Ty.view (Ty.fromTypes scheme) of
                         Ty.Arrow (hintListS, _) =>
                           let
                             val hintElemS = case Ty.view hintListS of Ty.Con (_, _, [h]) => h | _ => bug (sp, "hintElem")
                             val m = case Ty.match (hintListS, Ty.con (#stamp Types.listTycon, "list", [hintElemS])) of SOME m => m | NONE => IntMap.empty
                             val _ = m
                           in
                             case Ty.match (Ty.arrow (Ty.fromTypes (Types.TRecord outFields), Ty.bool), Ty.arrow (rowT, Ty.bool)) of
                               _ =>
                                 let
                                   val gens = Ty.gens hintElemS
                                   val instMap = case gens of [g] => IntMap.insert (IntMap.empty, g, rowT) | _ => IntMap.empty
                                 in Ty.subst instMap hintElemS end
                           end
                       | _ => bug (sp, "selectIndexed type"))
                  | _ => bug (sp, "selectIndexed not found")
                end
          val wordT = Ty.fromTypes Types.wordTy
          fun colHashFn (idx, cTy) =
            let
              val hr = MatchComp.freshVar ()
              val d = dictOf (sp, cTy, false)
            in
              Fn (hr, Ty.arrow (rowT, wordT), App (Select (1, d), Select (idx, Var hr)))
            end
          fun eqPred cTy (eA, eB) =
            let val cT = Ty.fromTypes cTy
            in Prim ("poly_eq", SOME (Ty.arrow (Ty.tuple [cT, cT], Ty.bool)), [eA, eB]) end
          val bindings : (int * lexp) list ref = ref []
          fun extractHint c =
            case c of
              EApp (EVar (([], "="), _, _, _), ETuple ([l, rhs], _, _), _, _) =>
                (case (bareCol l, bareCol rhs) of
                   (SOME c1, SOME c2) =>
                     let
                       val i1 = valOf (Types.labelIndex (outFields, c1))
                       val i2 = valOf (Types.labelIndex (outFields, c2))
                       val cTy = #2 (List.nth (outFields, i1))
                       val hr = MatchComp.freshVar ()
                     in
                       SOME (Con (#tag attrInfo, hintT,
                         Tuple [relStrConst c1, relStrConst c2,
                                Fn (hr, Ty.arrow (rowT, Ty.bool), eqPred cTy (Select (i1, Var hr), Select (i2, Var hr)))]))
                     end
                 | (SOME c1, NONE) =>
                     if hasFreeCol rhs then NONE
                     else
                       let
                         val i1 = valOf (Types.labelIndex (outFields, c1))
                         val cTy = #2 (List.nth (outFields, i1))
                         val tmp = MatchComp.freshVar ()
                         val () = bindings := (tmp, transExp rhs) :: !bindings
                         val d = dictOf (sp, cTy, false)
                         val tHash = App (Select (1, d), Var tmp)
                         val hr = MatchComp.freshVar ()
                       in
                         SOME (Con (#tag constInfo, hintT,
                           Tuple [relStrConst c1, colHashFn (i1, cTy), tHash,
                                  Fn (hr, Ty.arrow (rowT, Ty.bool), eqPred cTy (Select (i1, Var hr), Var tmp))]))
                       end
                 | (NONE, SOME c2) =>
                     if hasFreeCol l then NONE
                     else
                       let
                         val i2 = valOf (Types.labelIndex (outFields, c2))
                         val cTy = #2 (List.nth (outFields, i2))
                         val tmp = MatchComp.freshVar ()
                         val () = bindings := (tmp, transExp l) :: !bindings
                         val d = dictOf (sp, cTy, false)
                         val tHash = App (Select (1, d), Var tmp)
                         val hr = MatchComp.freshVar ()
                       in
                         SOME (Con (#tag constInfo, hintT,
                           Tuple [relStrConst c2, colHashFn (i2, cTy), tHash,
                                  Fn (hr, Ty.arrow (rowT, Ty.bool), eqPred cTy (Var tmp, Select (i2, Var hr)))]))
                       end
                 | _ => NONE)
            | _ => NONE
          val hints = List.mapPartial extractHint (conjuncts pred)
          val relV = MatchComp.freshVar ()
          val relT = relTyOf rowT
          val relIn = transExp e1
          val core =
            if List.null hints then
              relCall (sp, "select", Ty.arrow (Ty.arrow (rowT, Ty.bool), Ty.arrow (relT, relT)),
                [predFn, Var relV])
            else
              let
                val hintListT = Ty.con (#stamp Types.listTycon, "list", [hintT])
                val want = Ty.arrow (hintListT, Ty.arrow (Ty.arrow (rowT, Ty.bool), Ty.arrow (relT, relT)))
              in
                relCall (sp, "selectIndexed", want, [relListExp (hintT, hints), predFn, Var relV])
              end
          val _ = outFds
        in
          Let (relV, relIn,
            List.foldr (fn ((v, rhsE), body) => Let (v, rhsE, body)) core (List.rev (!bindings)))
        end
    | ERelProject (e1, _, _, tySlot, sp, n) =>
        let
          val (inFields, _) = case IntTable.find (Elaborate.relInputs, n) of SOME x => x | NONE => bug (sp, "project input")
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "project output")
          val (outFields, outFds) = case outT of Types.TRelation r => (#fields r, #fds r) | _ => bug (sp, "project type")
          val r1T = Ty.fromTypes (Types.TRecord inFields)
          val r2T = Ty.fromTypes (Types.TRecord outFields)
          val r = MatchComp.freshVar ()
          val mapper = Fn (r, Ty.arrow (r1T, r2T),
            recordConstructExp (outFields, fn (l, _) => Select (valOf (Types.labelIndex (inFields, l)), Var r)))
          val want = Ty.arrow (relSpecTyOf r2T, Ty.arrow (Ty.arrow (r1T, r2T), Ty.arrow (relTyOf r1T, relTyOf r2T)))
        in
          relCall (sp, "project", want, [relSpecExp (sp, outFields, outFds), mapper, transExp e1])
        end
    | ERelExtend (e1, extFields, colsSlot, tySlot, sp, n) =>
        let
          val (inFields, _) = case IntTable.find (Elaborate.relInputs, n) of SOME x => x | NONE => bug (sp, "extend input")
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "extend output")
          val (outFields, outFds) = case outT of Types.TRelation r => (#fields r, #fds r) | _ => bug (sp, "extend type")
          val r1T = Ty.fromTypes (Types.TRecord inFields)
          val r2T = Ty.fromTypes (Types.TRecord outFields)
          val nBase = List.length (!colsSlot) - List.length extFields
          val baseCols = List.take (!colsSlot, Int.max (0, nBase))
          val newCols = List.drop (!colsSlot, Int.max (0, nBase))
          val r = MatchComp.freshVar ()
          val recBody =
            recordConstructExp (outFields, fn (l, _) =>
              case List.find (fn (l', _, _) => l' = l) (!colsSlot) of
                SOME (_, s, _) => Var s
              | NONE => Select (valOf (Types.labelIndex (inFields, l)), Var r))
          val withNew =
            ListPair.foldr (fn ((_, ex, _), (_, s, _), acc) => Let (s, transExp ex, acc)) recBody (extFields, newCols)
          val fullBody = wrapRelCols (baseCols, Var r, inFields, withNew)
          val mapper = Fn (r, Ty.arrow (r1T, r2T), fullBody)
          val want = Ty.arrow (relSpecTyOf r2T, Ty.arrow (Ty.arrow (r1T, r2T), Ty.arrow (relTyOf r1T, relTyOf r2T)))
        in
          relCall (sp, "extend", want, [relSpecExp (sp, outFields, outFds), mapper, transExp e1])
        end
    | ERelRename (e1, pairs, tySlot, sp, n) =>
        let
          val (inFields, _) = case IntTable.find (Elaborate.relInputs, n) of SOME x => x | NONE => bug (sp, "rename input")
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "rename output")
          val (outFields, outFds) = case outT of Types.TRelation r => (#fields r, #fds r) | _ => bug (sp, "rename type")
          val r1T = Ty.fromTypes (Types.TRecord inFields)
          val r2T = Ty.fromTypes (Types.TRecord outFields)
          fun oldName nw =
            case List.find (fn (_, b, _) => b = nw) pairs of SOME (old, _, _) => old | NONE => nw
          val r = MatchComp.freshVar ()
          val mapper = Fn (r, Ty.arrow (r1T, r2T),
            recordConstructExp (outFields, fn (l, _) => Select (valOf (Types.labelIndex (inFields, oldName l)), Var r)))
          val want = Ty.arrow (relSpecTyOf r2T, Ty.arrow (Ty.arrow (r1T, r2T), Ty.arrow (relTyOf r1T, relTyOf r2T)))
        in
          relCall (sp, "rename", want, [relSpecExp (sp, outFields, outFds), mapper, transExp e1])
        end
    | ERelSetOp (opk, e1, e2, tySlot, sp, _) =>
        let
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "setop output")
          val fields = case outT of Types.TRelation {fields, ...} => fields | _ => bug (sp, "setop type")
          val rT = Ty.fromTypes (Types.TRecord fields)
          val relT = relTyOf rT
          val want = Ty.arrow (Ty.tuple [relT, relT], relT)
          val fnName = case opk of RelUnion => "union" | RelDifference => "difference" | RelIntersect => "intersect"
        in
          relCall (sp, fnName, want, [Tuple [transExp e1, transExp e2]])
        end
    | ERelDivide (e1, e2, tySlot, sp, n) =>
        let
          val (f1, f2Opt) = case IntTable.find (Elaborate.relInputs, n) of SOME x => x | NONE => bug (sp, "divide inputs")
          val f2 = valOf f2Opt
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "divide output")
          val (remFields, remFds) = case outT of Types.TRelation r => (#fields r, #fds r) | _ => bug (sp, "divide type")
          val r1T = Ty.fromTypes (Types.TRecord f1)
          val r2T = Ty.fromTypes (Types.TRecord f2)
          val kT = Ty.fromTypes (Types.TRecord remFields)
          val bT = r2T
          val kDict = dictOf (sp, Types.TRecord remFields, false)
          val bDict = dictOf (sp, Types.TRecord f2, false)
          val kSpec = relSpecExp (sp, remFields, remFds)
          val pK = MatchComp.freshVar ()
          val projK = Fn (pK, Ty.arrow (r1T, kT),
            recordConstructExp (remFields, fn (l, _) => Select (valOf (Types.labelIndex (f1, l)), Var pK)))
          val pB1 = MatchComp.freshVar ()
          val projB1 = Fn (pB1, Ty.arrow (r1T, bT),
            recordConstructExp (f2, fn (l, _) => Select (valOf (Types.labelIndex (f1, l)), Var pB1)))
          val pB2 = MatchComp.freshVar ()
          val projB2 = Fn (pB2, Ty.arrow (r2T, bT), Var pB2)
          val want =
            Ty.arrow (relDictTyOf kT,
              Ty.arrow (relDictTyOf bT,
                Ty.arrow (relSpecTyOf kT,
                  Ty.arrow (Ty.arrow (r1T, kT),
                    Ty.arrow (Ty.arrow (r1T, bT),
                      Ty.arrow (Ty.arrow (r2T, bT),
                        Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf kT)))))))
        in
          relCall (sp, "divide", want, [kDict, bDict, kSpec, projK, projB1, projB2, Tuple [transExp e1, transExp e2]])
        end
    | ERelJoin (kind, e1, e2, colsSlot, tySlot, sp, n) =>
        let
          val (f1, f2Opt) = case IntTable.find (Elaborate.relInputs, n) of SOME x => x | NONE => bug (sp, "join inputs")
          val f2 = valOf f2Opt
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "join output")
          val (outFields, outFds) = case outT of Types.TRelation r => (#fields r, #fds r) | _ => bug (sp, "join type")
          val r1T = Ty.fromTypes (Types.TRecord f1)
          val r2T = Ty.fromTypes (Types.TRecord f2)
          val r3T = Ty.fromTypes (Types.TRecord outFields)
          val oi = orderInfo sp
          fun mkOpt (t, inner) =
            case #optFcn oi of
              SOME fcn => Con (#someTag oi, Ty.fromTypes (Types.applyFcn (fcn, [t])), inner)
            | NONE => bug (sp, "option type missing")
          fun mkNone t =
            case #optFcn oi of
              SOME fcn => Con0 (#noneTag oi, Ty.fromTypes (Types.applyFcn (fcn, [t])))
            | NONE => bug (sp, "option type missing")
          fun keyHelpers (pairs : (string * string) list) =
            let
              val keyTypes = List.map (fn (l, _) => #2 (List.nth (f1, valOf (Types.labelIndex (f1, l))))) pairs
              val kT =
                case keyTypes of
                  [kt] => Ty.fromTypes kt
                | _ => Ty.tuple (List.map Ty.fromTypes keyTypes)
              val kDict =
                case keyTypes of
                  [kt] => dictOf (sp, kt, false)
                | _ => dictOfTy ([], sp, kT, false)
              val a = MatchComp.freshVar ()
              val b = MatchComp.freshVar ()
              fun extract (fs, v, sel) =
                case pairs of
                  [p] => Select (valOf (Types.labelIndex (fs, sel p)), Var v)
                | _ => Tuple (List.map (fn p => Select (valOf (Types.labelIndex (fs, sel p)), Var v)) pairs)
              val k1 = Fn (a, Ty.arrow (r1T, kT), extract (f1, a, #1))
              val k2 = Fn (b, Ty.arrow (r2T, kT), extract (f2, b, #2))
            in (kT, kDict, k1, k2) end
          fun combPlain () =
            let
              val p = MatchComp.freshVar ()
              val a = MatchComp.freshVar ()
              val b = MatchComp.freshVar ()
              val body =
                Let (a, Select (0, Var p),
                  Let (b, Select (1, Var p),
                    recordConstructExp (outFields, fn (l, _) =>
                      case Types.labelIndex (f1, l) of
                        SOME i => Select (i, Var a)
                      | NONE => Select (valOf (Types.labelIndex (f2, l)), Var b))))
            in Fn (p, Ty.arrow (Ty.tuple [r1T, r2T], r3T), body) end
          val common = List.map #1 (List.filter (fn (l, _) => isSome (Types.labelIndex (f2, l))) f1)
        in
          case kind of
            JoinProduct =>
              let val want = Ty.arrow (relSpecTyOf r3T, Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                               Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T)))
              in relCall (sp, "product", want, [relSpecExp (sp, outFields, outFds), combPlain (), Tuple [transExp e1, transExp e2]]) end
          | JoinNatural =>
              if List.null common then
                let val want = Ty.arrow (relSpecTyOf r3T, Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                                 Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T)))
                in relCall (sp, "product", want, [relSpecExp (sp, outFields, outFds), combPlain (), Tuple [transExp e1, transExp e2]]) end
              else
                let
                  val pairs = List.map (fn l => (l, l)) common
                  val (kT, kDict, k1, k2) = keyHelpers pairs
                  val want =
                    Ty.arrow (relDictTyOf kT,
                      Ty.arrow (relSpecTyOf r3T,
                        Ty.arrow (Ty.arrow (r1T, kT),
                          Ty.arrow (Ty.arrow (r2T, kT),
                            Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                              Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T))))))
                in
                  relCall (sp, "equijoin", want,
                    [kDict, relSpecExp (sp, outFields, outFds), k1, k2, combPlain (), Tuple [transExp e1, transExp e2]])
                end
          | JoinEqui pairs =>
              let
                val (kT, kDict, k1, k2) = keyHelpers pairs
                val want =
                  Ty.arrow (relDictTyOf kT,
                    Ty.arrow (relSpecTyOf r3T,
                      Ty.arrow (Ty.arrow (r1T, kT),
                        Ty.arrow (Ty.arrow (r2T, kT),
                          Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                            Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T))))))
              in
                relCall (sp, "equijoin", want,
                  [kDict, relSpecExp (sp, outFields, outFds), k1, k2, combPlain (), Tuple [transExp e1, transExp e2]])
              end
          | JoinTheta pred =>
              let
                val p = MatchComp.freshVar ()
                val a = MatchComp.freshVar ()
                val b = MatchComp.freshVar ()
                val pBody =
                  Let (a, Select (0, Var p),
                    Let (b, Select (1, Var p),
                      List.foldr (fn ((l, s, _), acc) =>
                        case Types.labelIndex (f1, l) of
                          SOME i => Let (s, Select (i, Var a), acc)
                        | NONE => Let (s, Select (valOf (Types.labelIndex (f2, l)), Var b), acc))
                        (transExp pred) (!colsSlot)))
                val predFn = Fn (p, Ty.arrow (Ty.tuple [r1T, r2T], Ty.bool), pBody)
                val want =
                  Ty.arrow (relSpecTyOf r3T,
                    Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], Ty.bool),
                      Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                        Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T))))
              in
                relCall (sp, "thetaJoin", want,
                  [relSpecExp (sp, outFields, outFds), predFn, combPlain (), Tuple [transExp e1, transExp e2]])
              end
          | JoinSemi optPairs =>
              let
                val pairs = case optPairs of SOME ps => ps | NONE => List.map (fn l => (l, l)) common
                val (kT, kDict, k1, k2) = keyHelpers pairs
                val want =
                  Ty.arrow (relDictTyOf kT,
                    Ty.arrow (Ty.arrow (r1T, kT),
                      Ty.arrow (Ty.arrow (r2T, kT),
                        Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r1T))))
              in
                relCall (sp, "semijoin", want, [kDict, k1, k2, Tuple [transExp e1, transExp e2]])
              end
          | JoinAnti optPairs =>
              let
                val pairs = case optPairs of SOME ps => ps | NONE => List.map (fn l => (l, l)) common
                val (kT, kDict, k1, k2) = keyHelpers pairs
                val want =
                  Ty.arrow (relDictTyOf kT,
                    Ty.arrow (Ty.arrow (r1T, kT),
                      Ty.arrow (Ty.arrow (r2T, kT),
                        Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r1T))))
              in
                relCall (sp, "antijoin", want, [kDict, k1, k2, Tuple [transExp e1, transExp e2]])
              end
          | JoinLeft optPairs =>
              let
                val pairs = case optPairs of SOME ps => ps | NONE => List.map (fn l => (l, l)) common
                val (kT, kDict, k1, k2) = keyHelpers pairs
                val mergedR = List.mapPartial (fn (l, r) => if l = r then SOME r else NONE) pairs
                val pm = MatchComp.freshVar () and am = MatchComp.freshVar () and bm = MatchComp.freshVar ()
                val onMatch = Fn (pm, Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                  Let (am, Select (0, Var pm), Let (bm, Select (1, Var pm),
                    recordConstructExp (outFields, fn (l, _) =>
                      case Types.labelIndex (f1, l) of
                        SOME i => Select (i, Var am)
                      | NONE =>
                          let val j = valOf (Types.labelIndex (f2, l))
                              val t2 = #2 (List.nth (f2, j))
                          in mkOpt (t2, Select (j, Var bm)) end))))
                val al = MatchComp.freshVar ()
                val onLeft = Fn (al, Ty.arrow (r1T, r3T),
                  recordConstructExp (outFields, fn (l, _) =>
                    case Types.labelIndex (f1, l) of
                      SOME i => Select (i, Var al)
                    | NONE =>
                        let val j = valOf (Types.labelIndex (f2, l))
                            val t2 = #2 (List.nth (f2, j))
                        in mkNone t2 end))
                val _ = mergedR
                val want =
                  Ty.arrow (relDictTyOf kT,
                    Ty.arrow (relSpecTyOf r3T,
                      Ty.arrow (Ty.arrow (r1T, kT),
                        Ty.arrow (Ty.arrow (r2T, kT),
                          Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                            Ty.arrow (Ty.arrow (r1T, r3T),
                              Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T)))))))
              in
                relCall (sp, "leftJoin", want,
                  [kDict, relSpecExp (sp, outFields, outFds), k1, k2, onMatch, onLeft, Tuple [transExp e1, transExp e2]])
              end
          | JoinRight optPairs =>
              let
                val pairs = case optPairs of SOME ps => ps | NONE => List.map (fn l => (l, l)) common
                val (kT, kDict, k1, k2) = keyHelpers pairs
                val pm = MatchComp.freshVar () and am = MatchComp.freshVar () and bm = MatchComp.freshVar ()
                val onMatch = Fn (pm, Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                  Let (am, Select (0, Var pm), Let (bm, Select (1, Var pm),
                    recordConstructExp (outFields, fn (l, _) =>
                      case Types.labelIndex (f2, l) of
                        SOME j => Select (j, Var bm)
                      | NONE =>
                          let val i = valOf (Types.labelIndex (f1, l))
                              val t1 = #2 (List.nth (f1, i))
                          in mkOpt (t1, Select (i, Var am)) end))))
                val br = MatchComp.freshVar ()
                val onRight = Fn (br, Ty.arrow (r2T, r3T),
                  recordConstructExp (outFields, fn (l, _) =>
                    case Types.labelIndex (f2, l) of
                      SOME j => Select (j, Var br)
                    | NONE =>
                        let val i = valOf (Types.labelIndex (f1, l))
                            val t1 = #2 (List.nth (f1, i))
                        in mkNone t1 end))
                val want =
                  Ty.arrow (relDictTyOf kT,
                    Ty.arrow (relSpecTyOf r3T,
                      Ty.arrow (Ty.arrow (r1T, kT),
                        Ty.arrow (Ty.arrow (r2T, kT),
                          Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                            Ty.arrow (Ty.arrow (r2T, r3T),
                              Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T)))))))
              in
                relCall (sp, "rightJoin", want,
                  [kDict, relSpecExp (sp, outFields, outFds), k1, k2, onMatch, onRight, Tuple [transExp e1, transExp e2]])
              end
          | JoinFull optPairs =>
              let
                val pairs = case optPairs of SOME ps => ps | NONE => List.map (fn l => (l, l)) common
                val (kT, kDict, k1, k2) = keyHelpers pairs
                val merged = List.mapPartial (fn (l, r) => if l = r then SOME l else NONE) pairs
                fun isMerged l = List.exists (fn m => m = l) merged
                val pm = MatchComp.freshVar () and am = MatchComp.freshVar () and bm = MatchComp.freshVar ()
                val onMatch = Fn (pm, Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                  Let (am, Select (0, Var pm), Let (bm, Select (1, Var pm),
                    recordConstructExp (outFields, fn (l, _) =>
                      case Types.labelIndex (f1, l) of
                        SOME i =>
                          let val t1 = #2 (List.nth (f1, i))
                          in if isMerged l then Select (i, Var am) else mkOpt (t1, Select (i, Var am)) end
                      | NONE =>
                          let val j = valOf (Types.labelIndex (f2, l))
                              val t2 = #2 (List.nth (f2, j))
                          in mkOpt (t2, Select (j, Var bm)) end))))
                val al = MatchComp.freshVar ()
                val onLeft = Fn (al, Ty.arrow (r1T, r3T),
                  recordConstructExp (outFields, fn (l, _) =>
                    case Types.labelIndex (f1, l) of
                      SOME i =>
                        let val t1 = #2 (List.nth (f1, i))
                        in if isMerged l then Select (i, Var al) else mkOpt (t1, Select (i, Var al)) end
                    | NONE =>
                        let val j = valOf (Types.labelIndex (f2, l))
                            val t2 = #2 (List.nth (f2, j))
                        in mkNone t2 end))
                val br = MatchComp.freshVar ()
                val onRight = Fn (br, Ty.arrow (r2T, r3T),
                  recordConstructExp (outFields, fn (l, _) =>
                    if isMerged l then Select (valOf (Types.labelIndex (f2, l)), Var br)
                    else
                      case Types.labelIndex (f2, l) of
                        SOME j => mkOpt (#2 (List.nth (f2, j)), Select (j, Var br))
                      | NONE => mkNone (#2 (List.nth (f1, valOf (Types.labelIndex (f1, l)))))))
                val want =
                  Ty.arrow (relDictTyOf kT,
                    Ty.arrow (relSpecTyOf r3T,
                      Ty.arrow (Ty.arrow (r1T, kT),
                        Ty.arrow (Ty.arrow (r2T, kT),
                          Ty.arrow (Ty.arrow (Ty.tuple [r1T, r2T], r3T),
                            Ty.arrow (Ty.arrow (r1T, r3T),
                              Ty.arrow (Ty.arrow (r2T, r3T),
                                Ty.arrow (Ty.tuple [relTyOf r1T, relTyOf r2T], relTyOf r3T))))))))
              in
                relCall (sp, "fullJoin", want,
                  [kDict, relSpecExp (sp, outFields, outFds), k1, k2, onMatch, onLeft, onRight, Tuple [transExp e1, transExp e2]])
              end
        end
    | ERelGroupBy (e1, keys, aggs, colsSlot, tySlot, sp, n) =>
        let
          val (inFields, _) = case IntTable.find (Elaborate.relInputs, n) of SOME x => x | NONE => bug (sp, "groupby input")
          val outT = case !tySlot of SOME t => Types.resolve t | NONE => bug (sp, "groupby output")
          val (outFields, outFds) = case outT of Types.TRelation r => (#fields r, #fds r) | _ => bug (sp, "groupby type")
          val r1T = Ty.fromTypes (Types.TRecord inFields)
          val r2T = Ty.fromTypes (Types.TRecord outFields)
          val keyList = List.map #1 keys
          val keyTypes = List.map (fn k => #2 (List.nth (inFields, valOf (Types.labelIndex (inFields, k))))) keyList
          val kT =
            case keyTypes of
              [] => Ty.unit
            | [kt] => Ty.fromTypes kt
            | _ => Ty.tuple (List.map Ty.fromTypes keyTypes)
          val kDict =
            case keyTypes of
              [] => instVal (sp, "unitDict", relDictTyOf Ty.unit)
            | [kt] => dictOf (sp, kt, false)
            | _ => dictOfTy ([], sp, kT, false)
          val pk = MatchComp.freshVar ()
          val projK =
            Fn (pk, Ty.arrow (r1T, kT),
              case keyList of
                [] => Unit
              | [k] => Select (valOf (Types.labelIndex (inFields, k)), Var pk)
              | _ => Tuple (List.map (fn k => Select (valOf (Types.labelIndex (inFields, k)), Var pk)) keyList))
          val r1ListT = Ty.con (#stamp Types.listTycon, "list", [r1T])
          val pairV = MatchComp.freshVar ()
          val kV = MatchComp.freshVar ()
          val grpV = MatchComp.freshVar ()
          fun colExtractor (c, cTy) =
            let val v = MatchComp.freshVar ()
                val cT = Ty.fromTypes cTy
            in (cT, Fn (v, Ty.arrow (r1T, cT), Select (valOf (Types.labelIndex (inFields, c)), Var v))) end
          fun isIntTy t = case Types.prune t of Types.TCon (c, []) => #stamp c = #stamp Types.intTycon | _ => false
          fun evalAgg agg =
            case agg of
              AggCount => relCall (sp, "aggCount", Ty.arrow (r1ListT, Ty.int), [Var grpV])
            | AggCountDistinct (c, slot) =>
                let val cTy = Types.resolve (valOf (!slot))
                    val (cT, ext) = colExtractor (c, cTy)
                    val want = Ty.arrow (relDictTyOf cT, Ty.arrow (Ty.arrow (r1T, cT), Ty.arrow (r1ListT, Ty.int)))
                in relCall (sp, "aggCountDistinct", want, [dictOf (sp, cTy, false), ext, Var grpV]) end
            | AggSum (c, slot) =>
                let val cTy = Types.resolve (valOf (!slot))
                    val (cT, ext) = colExtractor (c, cTy)
                    val fnName = if isIntTy cTy then "aggSumInt" else "aggSumReal"
                    val want = Ty.arrow (Ty.arrow (r1T, cT), Ty.arrow (r1ListT, cT))
                in relCall (sp, fnName, want, [ext, Var grpV]) end
            | AggAvg (c, slot) =>
                let val cTy = Types.resolve (valOf (!slot))
                    val (cT, ext) = colExtractor (c, cTy)
                    val realT = Ty.fromTypes Types.realTy
                    val fnName = if isIntTy cTy then "aggAvgInt" else "aggAvgReal"
                    val want = Ty.arrow (Ty.arrow (r1T, cT), Ty.arrow (r1ListT, realT))
                in relCall (sp, fnName, want, [ext, Var grpV]) end
            | AggMin (c, slot) =>
                let val cTy = Types.resolve (valOf (!slot))
                    val (cT, ext) = colExtractor (c, cTy)
                    val want = Ty.arrow (relDictTyOf cT, Ty.arrow (Ty.arrow (r1T, cT), Ty.arrow (r1ListT, cT)))
                in relCall (sp, "aggMin", want, [dictOf (sp, cTy, false), ext, Var grpV]) end
            | AggMax (c, slot) =>
                let val cTy = Types.resolve (valOf (!slot))
                    val (cT, ext) = colExtractor (c, cTy)
                    val want = Ty.arrow (relDictTyOf cT, Ty.arrow (Ty.arrow (r1T, cT), Ty.arrow (r1ListT, cT)))
                in relCall (sp, "aggMax", want, [dictOf (sp, cTy, false), ext, Var grpV]) end
            | AggExpr ex => transExp ex
          fun findIdx (k, [], _) = NONE
            | findIdx (k, x :: xs, i) = if k = x then SOME i else findIdx (k, xs, i + 1)
          val rowOutBody =
            recordConstructExp (outFields, fn (l, _) =>
              case List.find (fn (a, _, _) => a = l) aggs of
                SOME (_, agg, _) => evalAgg agg
              | NONE =>
                  (case List.find (fn (l', _, _) => l' = l) (!colsSlot) of
                     SOME (_, s, _) => Var s
                   | NONE => bug (sp, "groupby output column missing: " ^ l)))
          val boundBody =
            List.foldr (fn ((l, s, _), acc) =>
              if l = "rows" andalso not (List.exists (fn k => k = "rows") keyList) then
                Let (s, Var grpV, acc)
              else
                case keyList of
                  [_] => Let (s, Var kV, acc)
                | _ => Let (s, Select (valOf (findIdx (l, keyList, 0)), Var kV), acc))
              rowOutBody (!colsSlot)
          val aggFn =
            Fn (pairV, Ty.arrow (Ty.tuple [kT, r1ListT], r2T),
              Let (kV, Select (0, Var pairV), Let (grpV, Select (1, Var pairV), boundBody)))
          val want =
            Ty.arrow (relDictTyOf kT,
              Ty.arrow (relSpecTyOf r2T,
                Ty.arrow (Ty.arrow (r1T, kT),
                  Ty.arrow (Ty.arrow (Ty.tuple [kT, r1ListT], r2T),
                    Ty.arrow (relTyOf r1T, relTyOf r2T)))))
        in
          relCall (sp, "groupBy", want, [kDict, relSpecExp (sp, outFields, outFds), projK, aggFn, transExp e1])
        end
    | _ => bug (spanOfExp e, "transRelExp on non-relation expression")

  (* Structure expressions have no runtime representation of their own: a
     functor application evaluates its argument's declarations and then
     calls the functor's function (callExp). *)
  and transStrexp (se : strexp, k : unit -> lexp) : lexp =
    let
      fun matchTypeMap (t1 : Types.ty, t2 : Types.ty, acc : (int * Types.ty) list ref) : unit =
        let
          val seen : int list ref = ref []
          fun go (a, b) =
            let val a = resolveRealized a val b = resolveRealized b
            in
              case a of
                Types.TVar (ref (Types.Unbound {id, level, kind, ...})) =>
                  if level = Types.genericLevel then
                    (case List.find (fn (i, _) => i = id) (!acc) of
                       SOME _ => ()
                     | NONE => acc := (id, b) :: !acc;
                     if List.exists (fn i => i = id) (!seen) then ()
                     else
                       (seen := id :: !seen;
                        case (kind, b) of
                          (Types.KPolyRec {fields, ...}, Types.TRecord fs2) =>
                            List.app (fn (l, ft) =>
                              case List.find (fn (l2, _) => l2 = l) fs2 of
                                SOME (_, ft2) => go (ft, ft2)
                              | NONE => ()) fields
                        | (Types.KPolyRec {fields, ...}, Types.TVar (ref (Types.Unbound {kind = Types.KPolyRec {fields = fs2, ...}, ...}))) =>
                            List.app (fn (l, ft) =>
                              case List.find (fn (l2, _) => l2 = l) fs2 of
                                SOME (_, ft2) => go (ft, ft2)
                              | NONE => ()) fields
                        | _ => ()))
                  else ()
              | Types.TCon (_, a1) =>
                  (case b of Types.TCon (_, a2) => if List.length a1 = List.length a2 then ListPair.app go (a1, a2) else () | _ => ())
              | Types.TRecord f1 =>
                  (case b of Types.TRecord f2 => if List.length f1 = List.length f2 then ListPair.app (fn ((_, x), (_, y)) => go (x, y)) (f1, f2) else () | _ => ())
              | Types.TRelation {fields = f1, ...} =>
                  (case b of Types.TRelation {fields = f2, ...} => if List.length f1 = List.length f2 then ListPair.app (fn ((_, x), (_, y)) => go (x, y)) (f1, f2) else () | _ => ())
              | Types.TArrow (a1, b1) =>
                  (case b of Types.TArrow (a2, b2) => (go (a1, a2); go (b1, b2)) | _ => ())
              | _ => ()
            end
        in go (t1, t2) end
      fun solveDerived (cs : Ty.rec_constraint list, map : (int * Types.ty) list) : (int * Types.ty) list =
        let
          fun sub m t = resolveRealized (substTypes (m, t))
          fun has (m, oid) = List.exists (fn (i, _) => i = oid) m
          fun round (m, changed) =
            List.foldl (fn (c, (m, ch)) =>
              case c of
                Ty.COpExt (id, lab, ft, outT) =>
                  (case (sub m (genVar id), Types.prune outT) of
                     (Types.TRecord fs, Types.TVar (ref (Types.Unbound {id = oid, ...}))) =>
                       if has (m, oid) then (m, ch)
                       else ((oid, Types.TRecord (Types.sortFields ((lab, sub m ft) :: fs))) :: m, true)
                   | _ => (m, ch))
              | Ty.COpRestrict (id, labs, outT) =>
                  (case (sub m (genVar id), Types.prune outT) of
                     (Types.TRecord fs, Types.TVar (ref (Types.Unbound {id = oid, ...}))) =>
                       if has (m, oid) then (m, ch)
                       else ((oid, Types.TRecord (List.filter (fn (l, _) => not (List.exists (fn d => d = l) labs)) fs)) :: m, true)
                   | _ => (m, ch))
              | Ty.COpMerge (lid, rT, outT) =>
                  (case (sub m (genVar lid), sub m rT, Types.prune outT) of
                     (Types.TRecord f1, Types.TRecord f2, Types.TVar (ref (Types.Unbound {id = oid, ...}))) =>
                       if has (m, oid) then (m, ch)
                       else ((oid, Types.TRecord (Types.sortFields (f1 @ f2))) :: m, true)
                   | _ => (m, ch))
              | Ty.COpMergeRight (rid, lT, outT) =>
                  (case (sub m lT, sub m (genVar rid), Types.prune outT) of
                     (Types.TRecord f1, Types.TRecord f2, Types.TVar (ref (Types.Unbound {id = oid, ...}))) =>
                       if has (m, oid) then (m, ch)
                       else ((oid, Types.TRecord (Types.sortFields (f1 @ f2))) :: m, true)
                   | _ => (m, ch))
              | _ => (m, ch)) (m, changed) cs
          fun loop m =
            let val (m', ch) = round (m, false)
            in if ch then loop m' else m' end
        in loop map end
      fun emitCoercions (_, [], k) = k ()
        | emitCoercions (sp, {newStamp, oldStamp, actualScheme, specScheme, isGlobal, oldGlobal} :: rest, k) =
            let
              val () = Ty.bindVar (newStamp, specScheme)
              val () = Ty.markScheme newStamp
              val oldCs = Ty.constraintsExcluding [] actualScheme
              val rawMap = ref []
              val () = matchTypeMap (actualScheme, specScheme, rawMap)
              val solvedMap = solveDerived (oldCs, List.rev (!rawMap))
              val (specCs, specFty) = registerValScheme (newStamp, specScheme)
              val oldRef = if oldGlobal then Global oldStamp else Var oldStamp
              val wrapper =
                if List.null specCs then useOfWithMap (solvedMap, sp, oldRef, oldStamp, specScheme)
                else
                  let val evP = MatchComp.freshVar ()
                  in Fn (evP, specFty, withEvScope (evP, specCs, fn () => useOfWithMap (solvedMap, sp, oldRef, oldStamp, specScheme))) end
            in
              MatchComp.bindVar (newStamp, isGlobal, wrapper, emitCoercions (sp, rest, k))
            end
    in
    case se of
      StrStruct (decs, _, _) => transTopDecs (decs, k)
    | StrId _ => k ()
    | StrAscribe (e, _, _, sp, id) =>
        transStrexp (e, fn () => emitCoercions (sp, Elaborate.coercionsAt id, k))
    | StrApp (_, arg, sp, id) =>
        transStrexp (arg, fn () =>
          emitCoercions (sp, Elaborate.coercionsAt id, fn () =>
            case Elaborate.callAt sp of
              SOME call => callExp (call, sp, k)
            | NONE => bug (sp, "functor application not elaborated")))
    | StrLet (decs, e, _, _) => transTopDecs (decs, fn () => transStrexp (e, k))
    (* a dynamic module (D17, D18): what RuneDynamic.load gives -- or
       RuneDynamic.take, for a virtual module -- a tuple of the slots as
       units, and each slot's global set from it *)
    | StrDynamic (DynamicVirtual name, _, slot, sp, _) => dynamicCode (name, DynamicVirtual name, slot, sp, k)
    | StrDynamic (from, _, slot, sp, _) => dynamicCode ("", from, slot, sp, k)
    | StrExport (name, _, body, slot, sp, _) => transStrexp (body, fn () => exportCode (name, slot, sp, k))
    end

  (* the code of a dynamic or virtual module's declaration (StrDynamic), and
     of a dynamic or virtual functor's, whose one slot is its function (D22):
     the slots taken, by name, from what the program exported, or loaded
     from the unit at the path *)
  and dynamicCode (name : string, from : dynamicFrom, slot, sp, k : unit -> lexp) : lexp =
        (case !slot of
           NONE => bug (sp, "a dynamic structure not elaborated")
         | SOME {fingerprint, slots, via, temp, reloadable} =>
             let
               val tupleTy = dynamicTuple slots
               val str = Ty.fromTypes Types.stringTy
               fun slotTy (t, isExn) = if isExn then Ty.exnCon else Ty.fromTypes t
               (* a record's slots set from it, then its substructures' from
                  theirs, each a record of its own in a slot (D3) *)
               fun set (from, DynRecord (vals, subs), k) =
                 let
                   fun vs ([], i) = ss (subs, i)
                     | vs ((s, t, isExn) :: rest, i) =
                         Seq (SetGlobal (s, Prim ("dynamic_cast", SOME (Ty.arrow (Ty.unit, slotTy (t, isExn))),
                                                  [Select (i, from)])),
                              vs (rest, i + 1))
                   and ss ([], _) = k ()
                     | ss (r :: rest, i) =
                         let val x = MatchComp.freshVar ()
                         in Let (x, Prim ("dynamic_cast", SOME (Ty.arrow (Ty.unit, Ty.fromTypes (dynamicTuple r))), [Select (i, from)]),
                                 set (Var x, r, fn () => ss (rest, i + 1)))
                         end
                 in vs (vals, 0) end
             in
               case from of
                 DynamicVirtual _ =>
                   let
                     val takeTy = Types.TArrow (Types.tupleTy [Types.stringTy, Types.stringTy], tupleTy)
                     val call = App (useOf (Global via, via, takeTy),
                                     Tuple [Const (CString name, str), Const (CString fingerprint, str)])
                   in Mark (sp, Seq (SetGlobal (temp, call), set (Global temp, slots, k))) end
               | DynamicFile path =>
                   (* the slots set by a function of the tuple, which load
                      calls, and calls again for each Dynamic.reload of the
                      file: what calls through the structure reach is the
                      new module's, what a closure holds stays the old *)
                   let
                     val setterTy = Types.TArrow (tupleTy, Types.unitTy)
                     val loadTy = Types.TArrow (Types.tupleTy [Types.stringTy, Types.stringTy, Types.boolTy, setterTy],
                                                Types.unitTy)
                     val x = MatchComp.freshVar ()
                     val setter = Fn (x, Ty.fromTypes setterTy, set (Var x, slots, fn () => Unit))
                     val call = App (useOf (Global via, via, loadTy),
                                     Tuple [Const (CString path, str), Const (CString fingerprint, str),
                                            if reloadable then trueExp else falseExp,
                                            setter])
                   in Mark (sp, Seq (call, k ())) end
               | DynamicFunctor _ => bug (sp, "a dynamic functor's from as a structure's")
             end)

  (* an implementation's (StrExport), after its body, or an exported
     functor's, after its function: its slots, each cast to unit -- a
     polymorphic one at unit, which changes nothing of its value -- given to
     RuneDynamic.export with the fingerprint, under the name *)
  and exportCode (name : string, slot, sp, k : unit -> lexp) : lexp =
          case !slot of
            NONE => bug (sp, "an exported structure not elaborated")
          | SOME {fingerprint, slots, via, ...} =>
              let
                val tupleTy = dynamicTuple slots
                val exportTy = Types.TArrow (Types.tupleTy [Types.stringTy, Types.stringTy, tupleTy], Types.unitTy)
                fun cast (s, t, isExn) =
                  if isExn then Prim ("dynamic_cast", SOME (Ty.arrow (Ty.exnCon, Ty.unit)), [Global s])
                  else
                    let val m = monoOf t
                    in Prim ("dynamic_cast", SOME (Ty.arrow (Ty.fromTypes m, Ty.unit)), [useOf (Global s, s, m)]) end
                (* a record of its slots, then its substructures' records,
                   each cast to unit (D3) *)
                fun record (r as DynRecord (vals, subs)) =
                  let
                    val n = Int.max (length vals + length subs, 2)
                    val elems = List.map cast vals
                                @ List.map (fn s => Prim ("dynamic_cast", SOME (Ty.arrow (Ty.fromTypes (dynamicTuple s), Ty.unit)),
                                                          [record s])) subs
                  in Tuple (elems @ List.tabulate (n - length elems, fn _ => Unit)) end
                val elems = case record slots of Tuple es => es | _ => bug (sp, "a dynamic record not a tuple")
              in
                Seq (App (useOf (Global via, via, exportTy),
                          Tuple [Const (CString name, Ty.fromTypes Types.stringTy),
                                 Const (CString fingerprint, Ty.fromTypes Types.stringTy), Tuple elems]),
                     k ())
              end

  (* ---- functors compiled once (docs/ir.md, Functors compiled once) ---- *)

  (* the tuple type of a dynamic module's record (D3): a unit a slot, its
     values' and its substructures', at least two *)
  and dynamicTuple (DynRecord (vals, subs)) : Types.ty =
    Types.tupleTy (List.tabulate (Int.max (length vals + length subs, 2), fn _ => Types.unitTy))

  (* a record of n slots, as Elaborate.recordTy *)
  and recordTyN (n : int) : Ty.ty = Ty.tuple (List.tabulate (Int.max (n, 2), fn _ => Ty.unit))
  (* a record's slot cast to and from unit: functor_cast, an unsafe_cast
     (Lower) that only these make, which the expansion folds and MidLint
     checks (D3) *)
  and toUnit (e : lexp, t : Ty.ty) : lexp = Prim ("functor_cast", SOME (Ty.arrow (t, Ty.unit)), [e])
  and fromUnit (e : lexp, t : Ty.ty) : lexp = Prim ("functor_cast", SOME (Ty.arrow (Ty.unit, t)), [e])

  (* the record a reach reaches *)
  and reachExp ({var, global, path} : Elaborate.reach, n : int) : lexp =
    #1 (List.foldl (fn ((i, k), (e, _)) => (fromUnit (Select (i, e), recordTyN k), k))
                   (if global then Global var else Var var, n) path)

  (* what a slot of a record holds, cast to unit: a polymorphic value at
     unit for its type variables, which changes nothing of it *)
  and slotValue (v : Env.valstatus) : lexp =
    case v of
      Env.Val {stamp, global, scheme} =>
        (if global then () else noteRead stamp;
         if not (List.null (constraintsOf stamp)) then
           let
             val sTy = Ty.schemeTypeOf (stamp, scheme)
             val monoM = List.foldl (fn (g, acc) => IntMap.insert (acc, g, Ty.unit)) IntMap.empty (Ty.gens sTy)
             val monoS = Ty.subst monoM sTy
             val refExp = if global then Global stamp else Var stamp
             val instExp = if List.null (Ty.gens sTy) then refExp else Inst (refExp, monoS)
           in
             toUnit (instExp, monoS)
           end
         else
           let val m = monoOf scheme
           in toUnit (useOf (if global then Global stamp else Var stamp, stamp, m), Ty.fromTypes m) end)
    | Env.Exn {info, ...} => toUnit (exnConExp info, Ty.exnCon)
    | Env.ExnAsVal {ty, info} => let val t = Ty.fromTypes (monoOf ty) in toUnit (exnExp (info, t), t) end
    | Env.ConAsVal {scheme, info} => let val t = Ty.fromTypes (monoOf scheme) in toUnit (conExp (info, t), t) end
    | Env.Prim {scheme, name} => let val m = monoOf scheme in toUnit (builtinValue (name, m), Ty.fromTypes m) end
    | Env.Con _ => Error.bug "a constructor as a slot of a record"

  (* a record made, or the one in reach *)
  and recordExp (r as Elaborate.Record {vals, descs, strs, shared, ...}) : lexp =
    case shared of
      SOME h => reachExp (h, Elaborate.slotsOf r)
    | NONE =>
        let
          fun desc (Elaborate.DescLayout {stamp, name, arity, tag}) =
                let val dt = Ty.con (stamp, name, List.tabulate (arity, fn _ => Ty.unit))
                in toUnit (Prim ("open_layout", SOME (Ty.arrow (dt, Ty.int)), [Const (CInt (IntInf.fromInt tag), dt)]), Ty.int) end
            | desc (Elaborate.DescVar d) = (noteRead d; toUnit (Var d, Ty.int))
          val elems = List.map (fn (_, v) => slotValue v) vals @ List.map desc descs
                      @ List.map (fn (_, s) => toUnit (recordExp s, recordTyN (Elaborate.slotsOf s))) strs
        in Tuple (elems @ List.tabulate (Int.max (2 - List.length elems, 0), fn _ => Unit)) end

  (* the variables of a record's values and exceptions set from what src
     holds, then k: globals where they are, a temporary local for each
     substructure's record where they are not *)
  and bindRecord (Elaborate.Record {vals, descs, strs, ...}, src : lexp, k : unit -> lexp) : lexp =
    let
      fun go ([], i) = ds (descs, i)
        | go ((_, v) :: rest, i) =
            case v of
              Env.Val {stamp, global, scheme} =>
                MatchComp.bindVar (stamp, global, fromUnit (Select (i, src), Ty.schemeTypeOf (stamp, scheme)), go (rest, i + 1))
            | Env.Exn {info, ...} =>
                if isSome (#builtin info) then go (rest, i + 1)
                else MatchComp.bindVar (#stamp info, #isGlobal info, fromUnit (Select (i, src), Ty.exnCon), go (rest, i + 1))
            | _ => go (rest, i + 1)
      and ds ([], i) = subs (strs, i)
        | ds (Elaborate.DescVar d :: rest, i) = Let (d, fromUnit (Select (i, src), Ty.int), ds (rest, i + 1))
        | ds (Elaborate.DescLayout _ :: rest, i) = ds (rest, i + 1)
      and subs ([], _) = k ()
        | subs ((_, s) :: rest, i) =
            let
              val n = Elaborate.slotsOf s
              val e = fromUnit (Select (i, src), recordTyN n)
              fun global (Elaborate.Record {vals, strs, ...}) =
                List.exists (fn (_, Env.Val {global, ...}) => global | (_, Env.Exn {info, ...}) => #isGlobal info | _ => false) vals
                orelse List.exists (fn (_, s) => global s) strs
              val t = MatchComp.freshVar ()
            in
              (* a global of its own for a substructure's record of globals,
                 which the top level's definitions read and a whole
                 program's shake takes away with them where none is read *)
              if global s then (Ty.bindVar (t, Elaborate.recordTyOf n);
                                MatchComp.bindVar (t, true, e, bindRecord (s, Global t, fn () => subs (rest, i + 1))))
              else Let (t, e, bindRecord (s, Var t, fn () => subs (rest, i + 1)))
            end
    in go (vals, 0) end

  (* What bindRecord binds, of a record of local variables, that the code
     made (rest) reads, around it: a body's parameter and the results of its
     applications, most of whose slots the body reads none of *)
  and bindUsed (r : Elaborate.record, src : lexp, rest : lexp) : lexp =
    let
      fun used (Elaborate.Record {vals, descs, strs, ...}) =
        List.exists (fn (_, Env.Val {stamp, ...}) => wasRead stamp
                      | (_, Env.Exn {info, ...}) => wasRead (#stamp info)
                      | _ => false) vals
        orelse List.exists (fn Elaborate.DescVar d => wasRead d | _ => false) descs
        orelse List.exists (fn (_, s) => used s) strs
      fun go (Elaborate.Record {vals, descs, strs, ...}, src, rest) =
        let
          fun slots ([], i, rest) = (i, rest)
            | slots ((_, v) :: more, i, rest) =
                let
                  val rest =
                    case v of
                      Env.Val {stamp, scheme, ...} =>
                        if wasRead stamp then Let (stamp, fromUnit (Select (i, src), Ty.fromTypes scheme), rest) else rest
                    | Env.Exn {info, ...} =>
                        if isSome (#builtin info) orelse not (wasRead (#stamp info)) then rest
                        else Let (#stamp info, fromUnit (Select (i, src), Ty.exnCon), rest)
                    | _ => rest
                in slots (more, i + 1, rest) end
          val (i, rest) = slots (vals, 0, rest)
          val (i, rest) =
            List.foldl (fn (d, (i, rest)) =>
                          (i + 1, case d of
                                    Elaborate.DescVar d => if wasRead d then Let (d, fromUnit (Select (i, src), Ty.int), rest) else rest
                                  | Elaborate.DescLayout _ => rest))
                       (i, rest) descs
          val (_, rest) =
            List.foldl (fn ((_, s), (i, rest)) =>
                          (i + 1,
                           if not (used s) then rest
                           else
                             let val t = MatchComp.freshVar ()
                             in Let (t, fromUnit (Select (i, src), recordTyN (Elaborate.slotsOf s)), go (s, Var t, rest)) end))
                       (i, rest) strs
        in rest end
    in go (r, src, rest) end

  (* a functor's declaration: its function, of its argument's record to its
     result's *)
  and functorFun (b : funbind, rest : lexp) : lexp =
    case #body b of
      (* a virtual or dynamic functor (D22): its function's global set from
         the function the program exported under its name, or the unit at
         the path, which every application calls *)
      StrDynamic (DynamicFunctor from, _, slot, sp, _) => dynamicCode ("functor " ^ #name b, from, slot, sp, fn () => rest)
    | _ =>
    case Elaborate.bodyAt (#span b) of
      NONE => bug (#span b, "a functor without its code")
    | SOME {func, param, paramRecord, result, opens} =>
        let
          val saved = (!structPath, !inBody)
          val () = (structPath := [#name b]; inBody := true)
          val () = read := IntTable.table 1024
          (* an exported functor's body is its implementation's: what it
             exports is the function, after it *)
          val (bodyExp, export) = case #body b of
                                    StrExport (_, _, inner, slot, sp, _) => (inner, SOME (slot, sp))
                                  | e => (e, NONE)
          val body = bindUsed (paramRecord, Var param, openFuns (opens, fn () => transStrexp (bodyExp, fn () => recordExp result)))
                     handle x => (structPath := #1 saved; inBody := #2 saved; raise x)
          val () = (structPath := #1 saved; inBody := #2 saved)
          val fty = Ty.arrow (recordTyN (Elaborate.slotsOf paramRecord), recordTyN (Elaborate.slotsOf result))
          val f = Mark (#span b, Fn (param, fty, body))
          val rest = case export of
                       SOME (slot, sp) => exportCode ("functor " ^ #name b, slot, sp, fn () => rest)
                     | NONE => rest
        in nameFun ("functor " ^ #name b, f); Seq (SetGlobal (func, f), rest) end

  (* The functions that make and take apart each constructor whose layout
     the parameter leaves open, by its descriptor d (D4): a constructor
     object of one field holding the argument where d is 0, as the
     specification reads it, or of the d fields of the argument, a tuple
     (Ty.flat); what the body's code does with such a constructor, which
     ToMid makes a call of one of them where d is not 0 *)
  and openFuns (opens : Elaborate.openCon list, k : unit -> lexp) : lexp =
    case opens of
      [] => k ()
    | {used = ref false, ...} :: rest => openFuns (rest, k)
    | {desc, con, decon, tag, dataTy, argTy, ...} :: rest =>
        let
          val t = Ty.fromTypes dataTy
          val a = Ty.fromTypes argTy
          (* a cast of its own, open_cast, which Lower makes unsafe_cast:
             MidLint holds it to a flat side (IrRules.cast) *)
          fun cast (e, from, to) = Prim ("open_cast", SOME (Ty.arrow (from, to)), [e])
          val () = noteRead desc
          fun isD n = Prim ("poly_eq", SOME (Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)),
                            [Var desc, Const (CInt (IntInf.fromInt n), Ty.int)])
          fun chain f = List.foldr (fn (n, rest) => If (isD n, f n, rest)) (raiseBuiltin exnMatch)
                                   (0 :: List.tabulate (Ty.maxFlat - 1, fn i => i + 2))
          val x = MatchComp.freshVar ()
          val y = MatchComp.freshVar ()
          fun units n = Ty.flatArg n
          fun make n =
            if n = 0 then cast (Con (tag, Ty.flat 1, cast (Var x, a, Ty.unit)), Ty.flat 1, t)
            else
              let val p = MatchComp.freshVar ()
              in Let (p, cast (Var x, a, units n),
                      cast (Con (tag, Ty.flat n, Tuple (List.tabulate (n, fn i => Select (i, Var p)))), Ty.flat n, t))
              end
          fun take n =
            if n = 0 then cast (Decon (tag, cast (Var y, t, Ty.flat 1)), Ty.unit, a)
            else cast (Decon (tag, cast (Var y, t, Ty.flat n)), units n, a)
          val () = funNames := IntMap.insert (!funNames, x, qualified "con")
          val () = funNames := IntMap.insert (!funNames, y, qualified "decon")
        in
          LetRec ([(con, Ty.arrow (a, t), Fn (x, Ty.arrow (a, t), chain make)),
                   (decon, Ty.arrow (t, a), Fn (y, Ty.arrow (t, a), chain take))],
                  openFuns (rest, k))
        end

  (* What the expansion (Expand, M6) substitutes in a copy of a functor's
     body for an application, as a type: a pair of tuples, the parameter's
     type names realised and the body's datatypes made the application's
     instances, each an arrow from the name applied to variables (Ty.Var)
     to what it becomes at them *)
  and functorTypes ({bound, made, ...} : Elaborate.callCode) : Ty.ty =
    let
      fun entry (c : Types.tycon, f : Types.tyfcn) =
        let
          val vs = List.tabulate (#arity c, fn _ => Types.fresh 0)
          val from = Ty.con (#stamp c, #name c, List.map Ty.fromTypes vs)
        in Ty.arrow (from, Ty.fromTypes (Types.applyFcn (f, vs))) end
    in
      Ty.tuple [Ty.tuple (List.map entry bound), Ty.tuple (List.map (fn (c, c') => entry (c, Types.TName c')) made)]
    end

  (* an application: the call, and the variables of its result set from
     what it returns *)
  and callExp (code as {func, arg, argVar, result, global, record, ...} : Elaborate.callCode, sp, k : unit -> lexp) : lexp =
    let
      (* the call under the application's place, after its marker -- a cast
         of () to what the expansion substitutes, which nothing reads; at the
         top level each variable a definition of its own (ToMid), which a
         mark around them would make one *)
      fun call a = MatchComp.bindVar (result, global,
                                      Mark (sp, Let (MatchComp.freshVar (),
                                                     Prim ("functor_marker", SOME (Ty.arrow (Ty.unit, functorTypes code)), [Unit]),
                                                     App (Global func, a))),
                                      if global then bindRecord (record, Global result, k)
                                      else bindUsed (record, Var result, k ()))
    in
      case argVar of
        SOME v => Let (v, recordExp arg, call (Var v))
      | NONE => call (recordExp arg)
    end

  (* Recursive bindings: globals are assigned in sequence (closures refer to
     them through the global table); locals use LetRec. *)
  and transRecBindings (bs : (patinfo * lexp) list, k : unit -> lexp) : lexp =
    let
      fun isGlobal (PIVar (_, g), _) = g
        | isGlobal _ = Error.bug "recursive binding is not a variable"
      fun stampOf (PIVar (s, _), _) = s
        | stampOf _ = Error.bug "recursive binding is not a variable"
      fun fnType e =
        case unmark e of
          Fn (_, t, _) => t
        | _ => Error.bug "recursive binding of what is no function"
    in
      case bs of
        [] => k ()
      | _ =>
        if List.all isGlobal bs then
          List.foldr (fn ((pi, e), rest) => Seq (SetGlobal (stampOf (pi, e), e), rest)) (k ()) bs
        else LetRec (List.map (fn (pi, e) => (stampOf (pi, e), fnType e, e)) bs, k ())
    end

  (* The program's top-level declarations, as transTopDecs makes them, each
     with the wide constants it makes set first (MatchComp.hoisted): those
     made before its continuation is asked for, and those after *)
  fun transTopLevel (decs : dec list) : lexp =
    case decs of
      [] => Unit
    | d :: rest =>
        let
          val () = Types.startWorkOn ("type translation", spanOfDec d)
          val () = MatchComp.hoisted := []
          val first = ref []
          val code = transTopDec (d, fn () => (first := !MatchComp.hoisted; MatchComp.hoisted := [];
                                                 Rest (transTopLevel rest)))
          val made = !MatchComp.hoisted @ !first
        in
          MatchComp.hoisted := [];
          List.foldl (fn ((g, e), acc) => Seq (SetGlobal (g, e), acc)) code made
        end

  fun transProgram (decs : dec list) : lexp =
    (funNames := IntMap.empty; structPath := []; schemes := IntTable.table 4096; MatchComp.hoisted := [];
     let val e = transTopLevel decs handle x => (Types.stopWork (); raise x)
     in Types.stopWork (); e end)
end
