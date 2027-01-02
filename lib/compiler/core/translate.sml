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
  val read : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Translate.read", read, StampTable.copy)
  fun noteRead (x : int) = StampTable.insert (!read, x, ())
  val () = MatchComp.noteLocal := noteRead
  fun wasRead (x : int) = isSome (StampTable.find (!read, x))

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
  val schemes : scheme StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Translate.schemes", schemes, StampTable.copy)
  fun schemeOf (stamp : int) : scheme =
    case StampTable.find (!schemes, stamp) of
      SOME s => s
    | NONE =>
        let
          fun has t = not (List.null (Ty.gens t))
          val s = case StampTable.find (Ty.binders, stamp) of
                    SOME t => let val t = Ty.fromTypes t in if has t then Poly t else Mono end
                  | NONE => Unknown
        in StampTable.insert (!schemes, stamp, s); s end

  (* A use of a variable at the type elaboration found for this use. *)
  fun useOf (e : lexp, stamp : int, t : Types.ty) : lexp =
    case schemeOf stamp of
      Mono => e
    | Poly s => let val i = Ty.fromTypes t in if Ty.equal (s, i) then e else Inst (e, i) end
    | Unknown => Inst (e, Ty.fromTypes t)

  (* ---- the records of structures (docs/ir.md, Functors compiled once) ---- *)

  (* A structure's record is a tuple of its slots, each of the slot's own
     type (D3; audit1's M8): a value's scheme, a forall where it is
     polymorphic, an exception's constructor, an int, a constructor's
     descriptor, and for a substructure its record's type; with units to
     make two. *)
  fun padded (unit : 'a, xs : 'a list) : 'a list = xs @ List.tabulate (Int.max (2 - List.length xs, 0), fn _ => unit)
  (* A scheme as a slot's type: a forall of the variables kept for it
     (Types.slotTvars; new ones past them), whatever the scheme names its
     own, so that two records of the same slots are of one type (Ty.id) and
     none binds a scheme's variable again where that is in scope, as in the
     declaration that sets a dynamic module's slots *)
  fun polyTy (scheme : Types.ty) : Ty.ty =
    let
      val t = Ty.fromTypes scheme
      fun name i =
        if i < Types.slotTvars then i
        else let val v = !Types.tvarCounter in Types.tvarCounter := v + 1; v end
    in
      case Ty.gens t of
        [] => t
      | vs =>
          let val ws = List.tabulate (List.length vs, name)
          in Ty.forall (ws, Ty.subst (ListPair.foldl (fn (v, w, m) => IntMap.insert (m, v, Ty.gen w)) IntMap.empty (vs, ws)) t) end
    end
  (* a variable as a slot of type t: itself, or the instance of it that the
     slot is of, as a value more general than its specification is *)
  fun variableAt (e : lexp, stamp : int, t : Ty.ty) : lexp =
    case (schemeOf stamp, Ty.view t) of
      (Mono, Ty.Forall _) => Inst (e, t)
    | (Mono, _) => e
    | _ => Inst (e, t)

  (* the type of a variable that holds a record, or a functor's function *)
  fun recordTyOf (x : int) : Ty.ty =
    case StampTable.find (Ty.records, x) of
      SOME t => t
    | NONE => Error.bug ("v" ^ Int.toString x ^ " holds no record")
  fun field (t : Ty.ty, i : int) : Ty.ty =
    case Ty.view t of
      Ty.Tuple ts => List.nth (ts, i)
    | _ => Error.bug ("a slot of a record of type " ^ Ty.toString t)

  (* a dynamic module's *)
  fun dynamicSlotTy (s : int, d : dynamicSlot) : Ty.ty =
    case d of
      DynValue t => polyTy t
    | DynExn => Ty.exnCon
    | DynFunctor => recordTyOf s
  fun dynamicTy (DynRecord (vals, subs)) : Ty.ty =
    Ty.tuple (padded (Ty.unit, List.map dynamicSlotTy vals @ List.map dynamicTy subs))

  fun slotTy (v : Env.valstatus) : Ty.ty =
    case v of
      Env.Val {scheme, ...} => polyTy scheme
    | Env.Exn _ => Ty.exnCon
    | Env.ExnAsVal {ty, ...} => polyTy ty
    | Env.ConAsVal {scheme, ...} => polyTy scheme
    | Env.Prim {scheme, ...} => polyTy scheme
    | Env.Con _ => Error.bug "a constructor as a slot of a record"
  (* a record's type as its slots are: the one in reach's *)
  fun recordTy (Elaborate.Record {vals, descs, strs, shared, ...}) : Ty.ty =
    case shared of
      SOME {var, path, ...} => List.foldl (fn (i, t) => field (t, i)) (recordTyOf var) path
    | NONE => Ty.tuple (padded (Ty.unit, List.map (slotTy o #2) vals @ List.map (fn _ => Ty.int) descs
                                         @ List.map (recordTy o #2) strs))

  (* a record of type t as one of the type wanted: functor_view, which each
     slot is an instance for (MidLint), and which Lower makes nothing *)
  fun viewed (e : lexp, t : Ty.ty, want : Ty.ty) : lexp =
    if Ty.equal (t, want) then e else Prim ("functor_view", SOME (Ty.arrow (t, want)), [e])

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
    | EVar (_, slot, sp, _) =>
        (case varinfo (slot, sp) of
           VLocal (s, t) => (noteRead s; useOf (Var s, s, t))
         | VGlobal (s, t) => useOf (Global s, s, t)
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
        let
          val x = MatchComp.freshVar ()
          val i = recordIndex (slot, lab, sp)
          val r = ty (slot, sp)
          val field = case Ty.view r of Ty.Tuple ts => List.nth (ts, i) | _ => bug (sp, "record selector of no record")
        in Fn (x, Ty.arrow (r, field), Select (i, Var x)) end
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
    | ESelect (lab, slot, ssp, _) => Select (recordIndex (slot, lab, ssp), transExp a)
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
         withConstants (d, fn () => Rest (transTopDecs (rest, k))))

  (* The code of a declaration of the top level or of a structure at it,
     with the wide constants it makes set first (MatchComp.hoisted): those
     made before its continuation is asked for, and those after. What it
     declares inside, a structure's declarations, has set its own, each
     after those before it, which make the constants (_overload ... via). *)
  and withConstants (d : dec, k : unit -> lexp) : lexp =
    let
      val outer = !MatchComp.hoisted
      val () = MatchComp.hoisted := []
      val first = ref []
      val code = transTopDec (d, fn () => (first := !MatchComp.hoisted; MatchComp.hoisted := []; k ()))
      val made = !MatchComp.hoisted @ !first
    in
      MatchComp.hoisted := outer;
      List.foldl (fn ((g, e), acc) => Seq (SetGlobal (g, e), acc)) code made
    end

  and transTopDec (d : dec, k : unit -> lexp) : lexp =
    case d of
      DLocal (d1, d2, _, _) => transTopDecs (d1, fn () => transTopDecs (d2, k))
    | DAbstype (_, _, decs, _, _) => transTopDecs (decs, k)
    | _ => transDec (d, k)

  and patInfo (slot : patinfo option ref, sp) =
    case !slot of
      SOME i => i
    | NONE => bug (sp, "binding not annotated")

  (* the bindings pat = exp of a value declaration, in their order *)
  and transPlain (binds, k : unit -> lexp) : lexp =
    let
      fun one ((p, e), k) =
        case p of
          PVar ((_, vname), slot, sp, _) =>
            (case patInfo (slot, sp) of
               PIVar (stamp, g) =>
                 (case primAliasOf e of
                    SOME (prim, _) => primAliases := IntMap.insert (!primAliases, stamp, prim)
                  | NONE => ();
                  (* a primitive given a name is a function declared
                     here, though transExp leaves it unmarked *)
                  let val e' = case transExp e of f as Fn _ => Mark (spanOfExp e, f) | e' => e'
                  in nameFun (vname, e'); MatchComp.bindVar (stamp, g, e', k ()) end)
             | _ => general (p, e, k))
        | PWild (_, _) => Seq (transExp e, k ())
        (* a typed pattern binds as its pattern does: a variable is
           bound to the value itself, not to a variable bound to it,
           whose type would name the variables of its scheme where
           nothing binds them (Mid is System F: the linting roadmap's
           M5; MLton's IntSize.memoize) *)
        | PTyped (q, _, _, _) => one ((q, e), k)
        | _ => general (p, e, k)
      and general (p, e, k) =
        let val t = MatchComp.freshVar ()
        in Let (t, transExp e, MatchComp.compileMatch (t, [(p, k ())], Mark (spanOfPat p, raiseBuiltin exnBind))) end
      fun go [] = k ()
        | go (b :: rest) = one (b, fn () => go rest)
    in go binds end

  (* the type of a function a declaration binds *)
  and typeOfVar (info : patinfo, sp) : Ty.ty =
    case info of
      PIVar (stamp, _) =>
        (case StampTable.find (Ty.binders, stamp) of
           SOME t => Ty.fromTypes t
         | NONE => bug (sp, "function without a type"))
    | _ => bug (sp, "function declared as no variable")

  (* the recursive bindings of one *)
  and transRecs (binds, k : unit -> lexp) : lexp =
    let
      (* the first variable of each pattern is the function; each
         other one is a function of the group too, which calls it,
         since the group's functions may name any of them; and the
         function of a pattern with none is not made, for nothing
         names it *)
      fun bound (p, e) =
        let val e' = transExp e
        in
          case recBindVars p of
            NONE => bug (spanOfPat p, "val rec pattern")
          | SOME ([], _) => []
          | SOME ((n, slot, sp) :: others, _) =>
              let
                val first = patInfo (slot, sp)
                fun other (n, slot, sp) =
                  let
                    val info = patInfo (slot, sp)
                    val t = typeOfVar (info, sp)
                    val x = MatchComp.freshVar ()
                    val f = case first of
                              PIVar (s, isGlobal) => if isGlobal then Global s else Var s
                            | _ => bug (sp, "val rec pattern")
                    val e = Mark (sp, Fn (x, t, App (Inst (f, t), Var x)))
                  in nameFun (n, e); (info, e) end
              in nameFun (n, e'); (first, e') :: List.map other others end
        end
    in transRecBindings (List.concat (List.map bound binds), k) end

  and transDec (d : dec, k : unit -> lexp) : lexp =
    case d of
      DVal (_, binds, _, _) => transPlain (binds, k)
    | DValRec (_, plain, recs, _, _) => transPlain (plain, fn () => transRecs (recs, k))
    | DFun (_, fundefs, _, _) =>
        let
          fun transFundef (f : fundef) =
            let
              val arity = case #clauses f of c :: _ => List.length (#pats c) | [] => 0
              val params = List.tabulate (arity, fn _ => MatchComp.freshVar ())
              val clauses = List.map (fn {pats, body, ...} => (pats, transExp body)) (#clauses f)
              val body = MatchComp.compileClauses (params, clauses, Mark (#span f, raiseBuiltin exnMatch))
              (* under the position of the declaration, so that the closure
                 is made where the function is written *)
              val fty = typeOfVar (patInfo (#info f, #span f), #span f)
              fun fns ([], _) = body
                | fns (x :: xs, t) = Fn (x, t, fns (xs, codomain t))
              val fn' = Mark (#span f, fns (params, fty))
              val () = nameFun (#name f, fn')
            in
              (patInfo (#info f, #span f), fn')
            end
        in transRecBindings (List.map transFundef fundefs, k) end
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
        let fun go [] = k () | go (b :: rest) = functorFun (b, fn () => go rest)
        in go binds end

  (* Structure expressions have no runtime representation of their own: a
     functor application evaluates its argument's declarations and then
     calls the functor's function (callExp). *)
  and transStrexp (se : strexp, k : unit -> lexp) : lexp =
    case se of
      StrStruct (decs, _, _) => transTopDecs (decs, k)
    | StrId _ => k ()
    | StrAscribe (e, _, _, _, _) => transStrexp (e, k)
    | StrApp (_, arg, sp, _) =>
        transStrexp (arg, fn () =>
          case Elaborate.callAt sp of
            SOME call => callExp (call, sp, k)
          | NONE => bug (sp, "functor application not elaborated"))
    | StrLet (decs, e, _, _) => transTopDecs (decs, fn () => transStrexp (e, k))
    (* a dynamic module (D17, D18): what RuneDynamic.load gives -- or
       RuneDynamic.take, for a virtual module -- its record, and each slot's
       global set from it *)
    | StrDynamic (DynamicVirtual name, _, slot, sp, _) => dynamicCode (name, DynamicVirtual name, slot, sp, k)
    | StrDynamic (from, _, slot, sp, _) => dynamicCode ("", from, slot, sp, k)
    | StrExport (name, _, body, slot, sp, _) => transStrexp (body, fn () => exportCode (name, slot, sp, k))

  (* the code of a dynamic or virtual module's declaration (StrDynamic), and
     of a dynamic or virtual functor's, whose one slot is its function (D22):
     the slots taken, by name, from what the program exported, or loaded
     from the unit at the path *)
  and dynamicCode (name : string, from : dynamicFrom, slot, sp, k : unit -> lexp) : lexp =
        (case !slot of
           NONE => bug (sp, "a dynamic structure not elaborated")
         | SOME {fingerprint, slots, via, temp, reloadable} =>
             let
               val t = dynamicTy slots
               (* a record's slots set from it, then its substructures' from
                  theirs, each a record of its own in a slot (D3) *)
               fun set (from, DynRecord (vals, subs), k) =
                 let
                   fun vs ([], i) = ss (subs, i)
                     | vs ((s, _) :: rest, i) = Seq (SetGlobal (s, Select (i, from)), vs (rest, i + 1))
                   and ss ([], _) = k ()
                     | ss (r :: rest, i) =
                         let val x = MatchComp.freshVar ()
                         in Let (x, Select (i, from), set (Var x, r, fn () => ss (rest, i + 1))) end
                 in vs (vals, 0) end
             in
               case from of
                 DynamicVirtual _ =>
                   let
                     val call = App (Inst (Global via, Ty.arrow (Ty.tuple [Ty.string, Ty.string], t)),
                                     Tuple [Const (CString name, Ty.string), Const (CString fingerprint, Ty.string)])
                     val () = StampTable.insert (Ty.records, temp, t)
                   in Mark (sp, Seq (SetGlobal (temp, call), set (Global temp, slots, k))) end
               | DynamicFile path =>
                   (* the slots set by a function of the tuple, which load
                      calls, and calls again for each Dynamic.reload of the
                      file: what calls through the structure reach is the
                      new module's, what a closure holds stays the old *)
                   let
                     val setterTy = Ty.arrow (t, Ty.unit)
                     val x = MatchComp.freshVar ()
                     val setter = Fn (x, setterTy, set (Var x, slots, fn () => Unit))
                     val call = App (Inst (Global via, Ty.arrow (Ty.tuple [Ty.string, Ty.string, Ty.bool, setterTy], Ty.unit)),
                                     Tuple [Const (CString path, Ty.string), Const (CString fingerprint, Ty.string),
                                            if reloadable then trueExp else falseExp,
                                            setter])
                   in Mark (sp, Seq (call, k ())) end
               | DynamicFunctor _ => bug (sp, "a dynamic functor's from as a structure's")
             end)

  (* an implementation's (StrExport), after its body, or an exported
     functor's, after its function: its record given to RuneDynamic.export
     with the fingerprint, under the name *)
  and exportCode (name : string, slot, sp, k : unit -> lexp) : lexp =
          case !slot of
            NONE => bug (sp, "an exported structure not elaborated")
          | SOME {fingerprint, slots, via, ...} =>
              let
                fun value (s, d as DynValue _) = variableAt (Global s, s, dynamicSlotTy (s, d))
                  | value (s, _) = Global s
                fun record (DynRecord (vals, subs)) = Tuple (padded (Unit, List.map value vals @ List.map record subs))
              in
                Seq (App (Inst (Global via, Ty.arrow (Ty.tuple [Ty.string, Ty.string, dynamicTy slots], Ty.unit)),
                          Tuple [Const (CString name, Ty.string), Const (CString fingerprint, Ty.string), record slots]),
                     k ())
              end

  (* ---- functors compiled once (docs/ir.md, Functors compiled once) ---- *)

  (* the value of a slot of the type wanted: its own, or an instance of it *)
  and slotValue (v : Env.valstatus, want : Ty.ty) : lexp =
    let
      val isForall = case Ty.view want of Ty.Forall _ => true | _ => false
      (* one made here, at its own type where a polymorphic one is wanted *)
      fun made (make : Ty.ty -> lexp, scheme) =
        if not isForall then make want
        else let val x = MatchComp.freshVar () in Let (x, make (Ty.fromTypes scheme), Inst (Var x, want)) end
    in
      case v of
        Env.Val {stamp, global, ...} => (if global then () else noteRead stamp; variableAt (if global then Global stamp else Var stamp, stamp, want))
      | Env.Exn {info, ...} => exnConExp info
      | Env.ExnAsVal {ty, info} => made (fn t => exnExp (info, t), ty)
      | Env.ConAsVal {scheme, info} => made (fn t => conExp (info, t), scheme)
      | Env.Prim {scheme, name} =>
          if not isForall andalso List.null (Ty.gens (Ty.fromTypes scheme)) then builtinValue (name, scheme)
          else let val x = MatchComp.freshVar () in Let (x, builtinValue (name, scheme), Inst (Var x, want)) end
      | Env.Con _ => Error.bug "a constructor as a slot of a record"
    end

  (* a record of the type wanted, made, or the one in reach *)
  and recordExp (r as Elaborate.Record {vals, descs, strs, shared, ...}, want : Ty.ty) : lexp =
    case shared of
      SOME {var, global, path} =>
        viewed (List.foldl (fn (i, e) => Select (i, e)) (if global then Global var else Var var) path, recordTy r, want)
    | NONE =>
        let
          fun desc (Elaborate.DescLayout {stamp, name, arity, tag}) =
                let val dt = Ty.con (stamp, name, List.tabulate (arity, fn _ => Ty.unit))
                in Prim ("open_layout", SOME (Ty.arrow (dt, Ty.int)), [Const (CInt (IntInf.fromInt tag), dt)]) end
            | desc (Elaborate.DescVar d) = (noteRead d; Var d)
          val nvals = List.length vals
          val nslots = nvals + List.length descs
          fun each (f, xs, from) = #1 (List.foldl (fn (x, (es, i)) => (f (x, field (want, i)) :: es, i + 1)) ([], from) xs)
        in
          Tuple (padded (Unit, List.rev (each (fn ((_, v), t) => slotValue (v, t), vals, 0)) @ List.map desc descs
                               @ List.rev (each (fn ((_, s), t) => recordExp (s, t), strs, nslots))))
        end

  (* the variables of a record's values and exceptions set from what src, of
     type t, holds, then k: globals where they are, a temporary local for
     each substructure's record where they are not *)
  and bindRecord (Elaborate.Record {vals, descs, strs, ...}, src : lexp, t : Ty.ty, k : unit -> lexp) : lexp =
    let
      fun go ([], i) = ds (descs, i)
        | go ((_, v) :: rest, i) =
            case v of
              Env.Val {stamp, global, ...} => MatchComp.bindVar (stamp, global, Select (i, src), go (rest, i + 1))
            | Env.Exn {info, ...} =>
                if isSome (#builtin info) then go (rest, i + 1)
                else MatchComp.bindVar (#stamp info, #isGlobal info, Select (i, src), go (rest, i + 1))
            | _ => go (rest, i + 1)
      and ds ([], i) = subs (strs, i)
        | ds (Elaborate.DescVar d :: rest, i) = Let (d, Select (i, src), ds (rest, i + 1))
        | ds (Elaborate.DescLayout _ :: rest, i) = ds (rest, i + 1)
      and subs ([], _) = k ()
        | subs ((_, s) :: rest, i) =
            let
              fun global (Elaborate.Record {vals, strs, ...}) =
                List.exists (fn (_, Env.Val {global, ...}) => global | (_, Env.Exn {info, ...}) => #isGlobal info | _ => false) vals
                orelse List.exists (fn (_, s) => global s) strs
              val x = MatchComp.freshVar ()
              val u = field (t, i)
              val () = StampTable.insert (Ty.records, x, u)
              val isGlobal = global s
            in
              (* a global of its own for a substructure's record of globals,
                 which the top level's definitions read and a whole
                 program's shake takes away with them where none is read *)
              MatchComp.bindVar (x, isGlobal, Select (i, src),
                                 bindRecord (s, if isGlobal then Global x else Var x, u, fn () => subs (rest, i + 1)))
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
                      Env.Val {stamp, ...} => if wasRead stamp then Let (stamp, Select (i, src), rest) else rest
                    | Env.Exn {info, ...} =>
                        if isSome (#builtin info) orelse not (wasRead (#stamp info)) then rest
                        else Let (#stamp info, Select (i, src), rest)
                    | _ => rest
                in slots (more, i + 1, rest) end
          val (i, rest) = slots (vals, 0, rest)
          val (i, rest) =
            List.foldl (fn (d, (i, rest)) =>
                          (i + 1, case d of
                                    Elaborate.DescVar d => if wasRead d then Let (d, Select (i, src), rest) else rest
                                  | Elaborate.DescLayout _ => rest))
                       (i, rest) descs
          val (_, rest) =
            List.foldl (fn ((_, s), (i, rest)) =>
                          (i + 1,
                           if not (used s) then rest
                           else let val t = MatchComp.freshVar () in Let (t, Select (i, src), go (s, Var t, rest)) end))
                       (i, rest) strs
        in rest end
    in go (r, src, rest) end

  (* a functor's declaration: its function, of its argument's record to its
     result's, whose type is each's as the code makes it (Ty.records) *)
  and functorFun (b : funbind, rest : unit -> lexp) : lexp =
    case (#body b, Elaborate.bodyAt (#span b)) of
      (_, NONE) => bug (#span b, "a functor without its code")
      (* a virtual or dynamic functor (D22): its function's global set from
         the function the program exported under its name, or the unit at
         the path, which every application calls *)
    | (StrDynamic (DynamicFunctor from, _, slot, sp, _), SOME {func, paramRecord, result, ...}) =>
        (StampTable.insert (Ty.records, func, Ty.arrow (recordTy paramRecord, recordTy result));
         dynamicCode ("functor " ^ #name b, from, slot, sp, rest))
    | (_, SOME {func, param, paramRecord, result, opens}) =>
        let
          val saved = (!structPath, !inBody)
          val () = (structPath := [#name b]; inBody := true)
          val () = read := StampTable.table 1024
          val paramTy = recordTy paramRecord
          val () = StampTable.insert (Ty.records, param, paramTy)
          val resultTy = ref Ty.unit
          fun made () = (resultTy := recordTy result; recordExp (result, !resultTy))
          (* an exported functor's body is its implementation's: what it
             exports is the function, after it *)
          val (bodyExp, export) = case #body b of
                                    StrExport (_, _, inner, slot, sp, _) => (inner, SOME (slot, sp))
                                  | e => (e, NONE)
          val body = bindUsed (paramRecord, Var param, openFuns (opens, fn () => transStrexp (bodyExp, made)))
                     handle x => (structPath := #1 saved; inBody := #2 saved; raise x)
          val () = (structPath := #1 saved; inBody := #2 saved)
          val fty = Ty.arrow (paramTy, !resultTy)
          val () = StampTable.insert (Ty.records, func, fty)
          val f = Mark (#span b, Fn (param, fty, body))
          val rest = case export of
                       SOME (slot, sp) => exportCode ("functor " ^ #name b, slot, sp, rest)
                     | NONE => rest ()
        in nameFun ("functor " ^ #name b, f); Seq (SetGlobal (func, f), rest) end

  (* The functions that make and take apart each constructor whose layout
     the parameter leaves open, where the argument lays it out otherwise
     than the specification reads it (D4), which is where ToMid calls them:
     one read boxed is an object of the d fields of its argument, a tuple,
     by its descriptor d; one read flat is an object of one field that
     holds its argument. They see the object through Ty.flat, a datatype
     whose constructors have so many fields, each of the erased type *)
  and openFuns (opens : Elaborate.openCon list, k : unit -> lexp) : lexp =
    case opens of
      [] => k ()
    | {used = ref false, ...} :: rest => openFuns (rest, k)
    | {desc, con, decon, tag, fields, dataTy, argTy, ...} :: rest =>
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
                                   (List.tabulate (Ty.maxFlat - 1, fn i => i + 2))
          val x = MatchComp.freshVar ()
          val y = MatchComp.freshVar ()
          fun make n =
            let val p = MatchComp.freshVar ()
            in Let (p, cast (Var x, a, Ty.flatArg n),
                    cast (Con (tag, Ty.flat n, Tuple (List.tabulate (n, fn i => Select (i, Var p)))), Ty.flat n, t))
            end
          fun take n = cast (Decon (tag, cast (Var y, t, Ty.flat n)), Ty.flatArg n, a)
          val (making, taking) =
            if fields = 0 then (chain make, chain take)
            else (cast (Con (tag, Ty.flat 1, cast (Var x, a, Ty.flatArg 1)), Ty.flat 1, t), take 1)
          val () = funNames := IntMap.insert (!funNames, x, qualified "con")
          val () = funNames := IntMap.insert (!funNames, y, qualified "decon")
        in
          LetRec ([(con, Ty.arrow (a, t), Fn (x, Ty.arrow (a, t), making)),
                   (decon, Ty.arrow (t, a), Fn (y, Ty.arrow (t, a), taking))],
                  openFuns (rest, k))
        end

  (* What an application makes of the names of the functor's function, as a
     type (Ty.namesOf), which the use of the function there is given: a pair
     of tuples, the parameter's type names realised and the body's made the
     application's instances, each an arrow from the name applied to
     variables (Ty.Var) to what it becomes at them. The function's type is
     read under it (Ty.realise), and the expansion (Expand, M6) substitutes
     it in a copy of the body *)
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

  (* an application: the call, of the function at the application's names,
     and the variables of its result set from what it returns *)
  and callExp (code as {func, arg, argVar, result, global, record, ...} : Elaborate.callCode, sp, k : unit -> lexp) : lexp =
    let
      val names = functorTypes code
      val (want, resultTy) = case Ty.view (Ty.realise names (recordTyOf func)) of
                               Ty.Arrow p => p
                             | _ => bug (sp, "a functor's function of no arrow's type")
      val () = StampTable.insert (Ty.records, result, resultTy)
      (* the call under the application's place; at the top level each
         variable a definition of its own (ToMid), which a mark around them
         would make one *)
      fun call a = MatchComp.bindVar (result, global, Mark (sp, App (Inst (Global func, names), a)),
                                      if global then bindRecord (record, Global result, resultTy, k)
                                      else bindUsed (record, Var result, k ()))
    in
      case argVar of
        SOME v =>
          let
            val t = recordTy arg
            val () = StampTable.insert (Ty.records, v, t)
          in Let (v, recordExp (arg, t), call (viewed (Var v, t, want))) end
      | NONE => call (recordExp (arg, want))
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

  (* the program's top-level declarations *)
  fun transProgram (decs : dec list) : lexp =
    (funNames := IntMap.empty; structPath := []; schemes := StampTable.table 4096; MatchComp.hoisted := [];
     let val e = transTopDecs (decs, fn () => Unit) handle x => (Types.stopWork (); raise x)
     in Types.stopWork (); e end)
end
