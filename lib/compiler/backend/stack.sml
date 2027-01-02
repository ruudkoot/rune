(* The stack target (docs/ir.md; docs/plans/middle-end.md, M4): runevm-stack's
   bytecode from Low, in the instruction lists of Code, which Emit writes.

   * Constants, globals, captured values and the running closure are pushed
     where they are used, and never kept in a local.
   * A value used once, by an instruction of its own block that takes it in
     the order the stack gives it, stays on the stack: it is computed where
     that instruction's operands are pushed (a tree), with nothing between
     them that has an effect, so the order of effects is Low's. Every other
     value has a local, stored where it is made and read where it is used.
   * Locals are shared: every edge of Low goes forward in the order of its
     blocks -- but the jump back to the head of a loop, past which nothing
     lives that is read last before it but the head's parameters, as Regs
     says and LowLint checks -- so a value lives from where it is made to
     its last use in that order, and a local freed there is given again
     (linear scan). The parameters are locals 0 to n-1, as the VM wants.
   * A call of a known function is its arguments pushed and CALLK, which
     passes no closure (TAILCALLK in tail position).
   * A Switch is SWITCH and its table, a JUMP for each tag below the
     highest it tests.
   * The arguments of a jump are pushed and stored into the block's
     parameters from the last, so they move in parallel; a jump to the next
     block falls through, and one to a block that only returns its
     parameter is a return.
   * A position is noted where it changes. *)
structure Stack : TARGET where type code = Code.program =
struct
  type code = Code.program
  val info = Target.stack

  structure L = Low
  structure C = Code

  fun bug msg = Error.bug ("Stack: " ^ msg)

  val int32Max : IntInf.int = IntInf.fromInt 1073741823
  val int32Min : IntInf.int = IntInf.fromInt ~1073741824

  (* each function's number of parameters, by its id: a closure of one of
     2 or more is made with them in it (ARITY, D15 C) *)
  val funcArity : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Stack.funcArity", funcArity)

  (* Whether an operation is made again where its value is used, rather
     than kept, a global's where nothing may have set it since (func,
     stale): but a captured value in a suspension's code, which reads
     them at its entry, before it goes under evaluation (Lower.function) *)
  fun remat (suspension : bool) (oper : L.operation) : bool =
    case oper of
      L.Const _ => true | L.Unit => true | L.Con0 _ => true | L.Global _ => true | L.Env _ => not suspension | L.Self => true
    | _ => false

  (* Whether a global may hold another value after it. *)
  fun sets (oper : L.operation) : bool =
    case oper of
      L.SetGlobal _ => true
    | L.Call _ => true
    | L.CallN _ => true
    | L.CallK _ => true
    | L.Prim (p, _) => Effects.has (#vm (Effects.primFacts p), Effects.orb (Effects.writes, Effects.system))
    | _ => false

  (* Whether an operation leaves a value on the stack. *)
  fun pushes (oper : L.operation) : bool =
    case oper of
      L.SetGlobal _ => false
    | L.SetEnv _ => false
    | L.Prim ("thunk_blackhole", _) => false
    | L.Prim ("thunk_self_update", _) => false
    | _ => true

  fun func (f : L.func) : C.func =
    let
      val remat = remat (L.suspensionCode f)
      val blocks = Vector.fromList (#blocks f)
      val nblocks = Vector.length blocks
      val nv = Int.max (#nvars f, 1)
      (* what is known of each variable and label, in arrays: they are
         numbered from 0 in a function (Low.func) *)
      val index =
        let
          val top = Vector.foldl (fn ({label, ...} : L.block, m) => Int.max (label, m)) 0 blocks
          val a = Array.array (top + 1, ~1)
        in Vector.appi (fn (i, {label, ...} : L.block) => Array.update (a, label, i)) blocks; a end
      fun blockIndex l =
        if l >= 0 andalso l < Array.length index andalso Array.sub (index, l) >= 0 then Array.sub (index, l)
        else bug "a jump to no block"

      (* the definitions, and how often each variable is used *)
      val defs : L.operation option array = Array.array (nv, NONE)
      val uses : int array = Array.array (nv, 0)
      fun use x = Array.update (uses, x, Array.sub (uses, x) + 1)
      fun usesOf x = Array.sub (uses, x)
      val () =
        Vector.app (fn ({instrs, transfer, ...} : L.block) =>
                      (List.app (fn L.Def (x, oper) => (Array.update (defs, x, SOME oper); List.app use (L.uses oper))
                                  | _ => ()) instrs;
                       List.app use (L.transferUses transfer)))
                   blocks
      (* the globals' values read in another block than they were taken in,
         or after a step that may have set the global: kept. madeAt: which
         stretch of a block without such a step each was taken in. *)
      val stale : bool array = Array.array (nv, false)
      val () =
        let
          val stretch = ref 0
          val madeAt : int array = Array.array (nv, 0)
          fun read x = case Array.sub (defs, x) of
                         SOME (L.Global _) => if Array.sub (madeAt, x) = !stretch then () else Array.update (stale, x, true)
                       | _ => ()
          fun instr (L.Def (x, oper)) =
                (List.app read (L.uses oper);
                 if sets oper then stretch := !stretch + 1 else ();
                 Array.update (madeAt, x, !stretch))
            | instr _ = ()
        in
          Vector.app (fn ({instrs, transfer, ...} : L.block) =>
                        (stretch := !stretch + 1; List.app instr instrs; List.app read (L.transferUses transfer))) blocks
        end
      fun isRemat x = case Array.sub (defs, x) of SOME oper => remat oper andalso not (Array.sub (stale, x)) | NONE => false

      (* where each block's jump goes when it only returns its parameter *)
      fun returnsParam i =
        case Vector.sub (blocks, i) of
          {params = [p], instrs, transfer = L.Return r, ...} =>
            r = p andalso List.all (fn L.At _ => true | _ => false) instrs
        | _ => false
      (* a block that only jumps on, with nothing to move *)
      fun forward i =
        case Vector.sub (blocks, i) of
          {params = [], instrs, transfer = L.Goto (l, []), ...} =>
            if List.all (fn L.At _ => true | _ => false) instrs then SOME (blockIndex l) else NONE
        | _ => NONE
      fun target i = case forward i of SOME j => if j > i then target j else i | NONE => i

      (* ---- the trees: which values stay on the stack ---- *)

      (* tree x: x is computed where its one use pushes its operands *)
      val tree : bool array = Array.array (nv, false)
      fun isTree x = Array.sub (tree, x)
      (* pending: the definitions not yet used, which could stay on the
         stack, latest first; and which those are, by the number of the list
         each was put in, a new one where the last was given up *)
      val pendingIn : int array = Array.array (nv, 0)
      val list = ref 1
      fun none () = (list := !list + 1; [])
      val () =
        Vector.app
          (fn ({instrs, transfer, ...} : L.block) =>
             let
               fun operands (vs, pending) =
                 let
                   fun go ([], pending) = pending
                     | go (v :: rest, pending) =
                         if Array.sub (pendingIn, v) <> !list then
                           go (rest, pending)       (* pushed where it is used *)
                         else
                           case pending of
                             p :: more => if p = v then (Array.update (tree, v, true); Array.update (pendingIn, v, 0); go (rest, more))
                                          else none ()
                           | [] => none ()
                 in go (List.rev vs, pending) end
               fun step (i, pending) =
                 case i of
                   L.Def (x, oper) =>
                     if isRemat x then pending
                     else
                       let val pending = operands (L.uses oper, pending)
                       in if pushes oper andalso usesOf x = 1 then (Array.update (pendingIn, x, !list); x :: pending) else none () end
                 | L.At _ => pending
                 | _ => none ()
               val pending = List.foldl step (none ()) instrs
             in
               ignore (operands (L.transferUses transfer, pending))
             end)
          blocks

      (* ---- the locals ---- *)

      (* positions in the order of the blocks: where each variable is made,
         and where it is last used *)
      val first : int array = Array.array (nv, ~1)
      val last : int array = Array.array (nv, ~1)
      val pos = ref 0
      fun born x = if Array.sub (first, x) >= 0 then () else Array.update (first, x, !pos)
      fun seen x = Array.update (last, x, !pos)
      fun needsLocal x = not (isTree x) andalso not (isRemat x)
      val () = List.app (fn x => (born x; seen x)) (#params f)
      val () =
        Vector.app (fn ({params, instrs, transfer, ...} : L.block) =>
                      (pos := !pos + 1;
                       List.app born params;
                       List.app (fn L.Def (x, oper) => (pos := !pos + 1; List.app seen (L.uses oper); born x)
                                  | _ => ()) instrs;
                       pos := !pos + 1;
                       List.app seen (L.transferUses transfer)))
                   blocks
      val slots : int array = Array.array (nv, ~1)
      val nslots = ref (Int.max (List.length (#params f), 1))
      val _ = List.foldl (fn (x, k) => (Array.update (slots, x, k); k + 1)) 0 (#params f)
      val () =
        let
          (* the variables that want a local, in the order they are made *)
          val buckets : int list array = Array.array (!pos + 1, [])
          val () =
            Array.appi (fn (x, s) =>
                          if s < 0 orelse Array.sub (slots, x) >= 0 orelse not (needsLocal x) then ()
                          else Array.update (buckets, s, x :: Array.sub (buckets, s)))
                       first
          val byStart = Array.foldr (fn (xs, acc) => List.revAppend (xs, acc)) [] buckets
          (* The locals in use, by the place each is last read at, all up to
             `freed` given back; and the free ones, given again the lowest
             first. Neither is walked, as in Regs. A local may be given to
             what the instruction that last reads it makes. *)
          val ends : int list array = Array.array (!pos + 1, [])
          val freed = ref 0
          val free = ref IntSet.empty
          fun give k = free := IntSet.add (!free, k)
          fun freeTo s =
            if !freed > s then ()
            else (List.app give (Array.sub (ends, !freed)); freed := !freed + 1; freeTo s)
          fun hold (e, k) = if e < !freed then give k else Array.update (ends, e, k :: Array.sub (ends, e))
          (* the parameters, each in its local until its last use *)
          val _ = List.foldl (fn (x, k) => (hold (Int.max (Array.sub (last, x), 0), k); k + 1)) 0 (#params f)
          fun alloc x =
            let
              val s = Array.sub (first, x)
              val () = freeTo s
              val slot = case IntSet.minView (!free) of
                           SOME (k, rest) => (free := rest; k)
                         | NONE => !nslots before nslots := !nslots + 1
              val e = Array.sub (last, x)
            in Array.update (slots, x, slot); hold (if e < 0 then s else e, slot) end
        in List.app alloc byStart end
      fun slotOf x = let val k = Array.sub (slots, x) in if k < 0 then bug ("no local for v" ^ Int.toString x) else k end

      (* ---- the code ---- *)

      (* The code, its last item first, in which a tree's stands as one
         part but for its last item: a tree inside another is not walked
         again for each it is inside. first: its first item. *)
      datatype part = One of C.item | Tree of part list
      val code : part list ref = ref []
      val first : C.item option ref = ref NONE
      fun put (it, rest) = ((case rest of [] => first := SOME it | _ => ()); code := One it :: rest)
      fun flat ([], acc) = acc
        | flat (One it :: rest, acc) = flat (rest, it :: acc)
        | flat (Tree ps :: rest, acc) = flat (rest, flat (ps, acc))
      (* a position noted where another was, with nothing between, replaces
         it; a local stored and read at once is TEELOCAL *)
      fun emit it =
        case (it, !code) of
          (C.Pos _, One (C.Pos _) :: rest) => put (it, rest)
        | (C.Op (opc, [k]), One (C.Op (opc', [k'])) :: rest) =>
            if opc = Opcodes.LOCAL andalso opc' = Opcodes.SETLOCAL andalso k = k' then
              put (C.Op (Opcodes.TEELOCAL, [k]), rest)
            else put (it, !code)
        | _ => put (it, !code)
      (* a tree's code, its first item where emit would make it one with the
         last *)
      fun joins (C.Pos _, C.Pos _) = true
        | joins (C.Op (opc, _), C.Op (opc', _)) = opc = Opcodes.LOCAL andalso opc' = Opcodes.SETLOCAL
        | joins _ = false
      fun emitTree (start, tree) =
        case (start, tree, !code) of
          (_, _, []) => (first := start; code := tree)
        | (SOME it, last :: more, One it' :: _) =>
            if joins (it, it') then List.app emit (flat (tree, [])) else code := last :: Tree more :: !code
        | _ => bug "a tree of no code"
      val here : (int * int * int * int) ref = ref (~1, ~1, ~1, ~1)
      fun at ((sp, frames) : L.pos) =
        case Source.lineColOf sp of
          NONE => ()
        | SOME (file, line, col) =>
            let val p = (C.fileIdx file, line, col, C.inlineIdx frames)
            in if p = !here then () else (here := p; emit (C.Pos p)) end
      val () = case #pos f of SOME sp => at (sp, []) | NONE => ()
      val labels = Vector.tabulate (nblocks, fn _ => C.newLabel ())
      fun labelOf i = Vector.sub (labels, i)
      fun op' (opc, args) = emit (C.Op (opc, args))

      (* the code of each tree, kept until its use pushes it, with the
         positions in force where it begins and ends *)
      val trees : (C.item option * part list * (int * int * int * int) * (int * int * int * int)) option array = Array.array (nv, NONE)
      val pendingTrees = ref 0
      fun restore p = if p = !here orelse p = (~1, ~1, ~1, ~1) then () else (here := p; emit (C.Pos p))

      fun load x =
        case Array.sub (trees, x) of
          SOME (begun, items, start, stop) =>
            (restore start; emitTree (begun, items); here := stop; Array.update (trees, x, NONE);
             pendingTrees := !pendingTrees - 1)
        | NONE =>
            (case Array.sub (defs, x) of
               SOME oper => if isRemat x then operation oper else op' (Opcodes.LOCAL, [slotOf x])
             | NONE => op' (Opcodes.LOCAL, [slotOf x]))
      (* An operation: its operands pushed, and then it, where it was. *)
      and operation oper =
        let
          val p = !here
          fun op' (opc, args) = (restore p; emit (C.Op (opc, args)))
        in
        case oper of
          L.Const (Literal.CInt i) =>
            if IntInf.>= (i, int32Min) andalso IntInf.<= (i, int32Max) then op' (Opcodes.INT, [IntInf.toInt i])
            else op' (Opcodes.CONST, [C.constIdx (Literal.CInt i)])
        | L.Const c => op' (Opcodes.CONST, [C.constIdx c])
        | L.Unit => op' (Opcodes.UNIT, [])
        | L.Con0 t => op' (Opcodes.CON0, [t])
        | L.Global g => op' (Opcodes.GLOBAL, [C.globalIdx g])
        | L.Slot g => op' (Opcodes.GLOBAL, [C.globalIdx g])
        | L.Extra _ => bug "a place of the return area, which the stack target has not: results keep their globals here"
        | L.SetGlobal (g, v) => (load v; op' (Opcodes.SETGLOBAL, [C.globalIdx g]))
        | L.Env i => op' (Opcodes.ENV, [i])
        | L.Self => op' (Opcodes.SELF, [])
        | L.Call (f, a) => (load f; load a; op' (Opcodes.CALL, []))
        | L.CallN (f, xs) => (load f; List.app load xs; op' (Opcodes.CALLN, [1 + List.length xs]))
        | L.CallK (fid, vs) => (List.app load vs; op' (Opcodes.CALLK, [fid, List.length vs]))
        (* a suspension's (docs/ir.md, Suspensions): a force is FORCE, and
           where the value is an unevaluated suspension UNIT and ENTER; the
           code of one says BLACKHOLE, of no operand (Lower), and UPDATE *)
        | L.Prim ("thunk_force", [v]) =>
            let val l = C.newLabel ()
            in
              load v; restore p; emit (C.OpLab (Opcodes.FORCE, l)); op' (Opcodes.UNIT, []); op' (Opcodes.ENTER, []);
              emit (C.Lab l)
            end
        | L.Prim ("thunk_blackhole", _) => op' (Opcodes.BLACKHOLE, [])
        | L.Prim ("thunk_self_update", [v]) => (load v; op' (Opcodes.UPDATE, []))
        | L.Prim (p, vs) => (List.app load vs; op' (Opcodes.PRIM, [C.primIdx p]))
        | L.Tuple vs => (List.app load vs; op' (Opcodes.TUPLE, [List.length vs]))
        | L.Select (i, v) => (load v; op' (Opcodes.SELECT, [i]))
        | L.Con (t, [v]) => (load v; op' (Opcodes.CON, [t]))
        | L.Con (t, vs) => (List.app load vs; op' (Opcodes.CONN, [t, List.length vs]))
        | L.Decon (t, v) => (load v; op' (Opcodes.DECON, [t]))
        | L.Field (t, i, v) => (load v; op' (Opcodes.FIELD, [t, i]))
        | L.ConTag v => (load v; op' (Opcodes.CONTAG, []))
        | L.NewExn n => op' (Opcodes.NEWEXN, [C.constIdx (Literal.CString n)])
        | L.BuiltinExn k => op' (Opcodes.BUILTINEXN, [k])
        | L.MkExn (c, p) => (load c; load p; op' (Opcodes.MKEXN, []))
        | L.ExnCon v => (load v; op' (Opcodes.EXNCON, []))
        | L.ExnArg v => (load v; op' (Opcodes.EXNARG, []))
        | L.Closure (fid, vs) =>
            (List.app (fn SOME v => load v | NONE => op' (Opcodes.UNIT, [])) vs;
             op' (Opcodes.CLOSURE, [fid, List.length vs]);
             case IntMap.find (!funcArity, fid) of
               SOME k => if k >= 2 then op' (Opcodes.ARITY, [k]) else ()
             | NONE => ())
        | L.SetEnv (c, i, v) => (load c; load v; op' (Opcodes.SETENV, [i]))
        end

      (* The code of a definition: a tree is kept for its use; a value
         stored, or dropped where nothing uses it. *)
      fun definition (x, oper) =
        if isRemat x then ()
        else if isTree x then
          let
            val saved = (!first, !code)
            val start = !here
            val () = code := []
            val () = operation oper
            val (begun, items) = (!first, !code)
            val stop = !here
          in
            first := #1 saved; code := #2 saved; here := start; Array.update (trees, x, SOME (begun, items, start, stop));
            pendingTrees := !pendingTrees + 1
          end
        else
          (operation oper;
           if usesOf x = 0 then (if pushes oper then op' (Opcodes.POP, []) else ())
           else
             (* SetGlobal and SetEnv leave nothing; what uses them wants () *)
             ((if pushes oper then () else op' (Opcodes.UNIT, []));
              op' (Opcodes.SETLOCAL, [slotOf x])))

      (* a jump to block i with arguments vs, from block `from` *)
      fun jump (from, l, vs) =
        let val i = target (blockIndex l)
        in
          if returnsParam i then (List.app load vs; op' (Opcodes.RET, []))
          else
            let
              val {params, ...} = Vector.sub (blocks, i)
              (* a parameter nothing reads is given nothing, where giving it
                 has no effect *)
              val moves = List.filter (fn (v, p) => not (usesOf p = 0 andalso isRemat v)) (ListPair.zip (vs, params))
              (* and one already in the parameter's local stays there *)
              val moves = List.filter (fn (v, p) => not (needsLocal v andalso slotOf v = slotOf p)) moves
            in
              List.app (load o #1) moves;
              List.app (fn (_, p) => if usesOf p = 0 then op' (Opcodes.POP, []) else op' (Opcodes.SETLOCAL, [slotOf p]))
                       (List.rev moves);
              if i = from + 1 then () else emit (C.OpLab (Opcodes.JUMP, labelOf i))
            end
        end

      fun branch (from, t, e, test) =
        let val ti = target (blockIndex t) val ei = target (blockIndex e)
        in
          if ei = from + 1 then emit (C.OpLab (if test = Opcodes.JUMPIFNOT then Opcodes.JUMPIF else test, labelOf ti))
          else (emit (C.OpLab (test, labelOf ei)); if ti = from + 1 then () else emit (C.OpLab (Opcodes.JUMP, labelOf ti)))
        end

      (* the blocks that are handlers *)
      val handlers : bool array = Array.array (Int.max (nblocks, 1), false)
      val () =
        Vector.app (fn ({instrs, ...} : L.block) =>
                      List.app (fn L.Push l => Array.update (handlers, blockIndex l, true) | _ => ()) instrs)
                   blocks
      (* SWITCHINT or SWITCHWORD from the lowest value, and its table, a
         JUMP for each value up to the highest, to its block or to the
         rest's (big-adts M9, F3); the lowest an immediate, below 0 for an
         int's run that starts there *)
      fun valueSwitch (i, opc, v, cases, d) =
        let
          val lo = List.foldl (fn ((k, _), m) => Int.min (k, m)) (#1 (hd cases)) cases
          val n = List.foldl (fn ((k, _), m) => Int.max (k, m)) lo cases - lo + 1   (* (the highest may be the largest int) *)
          val table = Array.array (n, d)
          val () = List.app (fn (k, l) => Array.update (table, k - lo, l)) (List.rev cases)
          val di = target (blockIndex d)
        in
          load v;
          op' (opc, [n, lo]);
          Array.app (fn l => emit (C.OpLab (Opcodes.JUMP, labelOf (target (blockIndex l))))) table;
          if di = i + 1 then () else emit (C.OpLab (Opcodes.JUMP, labelOf di))
        end
      fun block (i, {params, instrs, transfer, ...} : L.block) =
        let
          val handler = Array.sub (handlers, i)
        in
          emit (C.Lab (labelOf i));
          (* a handler's block begins with the exception on the stack *)
          if handler then
            (case params of
               [x] => if usesOf x = 0 then op' (Opcodes.POP, []) else op' (Opcodes.SETLOCAL, [slotOf x])
             | _ => bug "a handler's block of other than one parameter")
          else ();
          List.app (fn L.Def (x, oper) => definition (x, oper)
                     | L.Push l => emit (C.OpLab (Opcodes.PUSHHANDLER, labelOf (blockIndex l)))
                     | L.Pop => op' (Opcodes.POPHANDLER, [])
                     | L.At sp => at sp) instrs;
          case transfer of
            L.Goto (l, vs) => jump (i, l, vs)
          | L.If (v, t, e) => (load v; branch (i, t, e, Opcodes.JUMPIFNOT))
          | L.IfTag (v, tag, _, t, e) =>
              let val ti = target (blockIndex t) val ei = target (blockIndex e)
              in
                load v;
                emit (C.OpLabImm (Opcodes.JUMPIFNOTTAG, labelOf ei, tag));
                if ti = i + 1 then () else emit (C.OpLab (Opcodes.JUMP, labelOf ti))
              end
          | L.Switch (v, _, cases, d) =>
              (* SWITCH and its table, a JUMP for each tag below the highest
                 tested, to its block or to the rest's; then the rest *)
              let
                val n = 1 + List.foldl (fn ((t, _), m) => Int.max (t, m)) 0 cases
                (* each tag's block: its first case's, or the rest's *)
                val table = Array.array (n, d)
                val () = List.app (fn (t, l) => Array.update (table, t, l)) (List.rev cases)
                val di = target (blockIndex d)
              in
                load v;
                op' (Opcodes.SWITCH, [n]);
                Array.app (fn l => emit (C.OpLab (Opcodes.JUMP, labelOf (target (blockIndex l))))) table;
                if di = i + 1 then () else emit (C.OpLab (Opcodes.JUMP, labelOf di))
              end
          | L.SwitchInt (v, cases, d) => valueSwitch (i, Opcodes.SWITCHINT, v, cases, d)
          | L.SwitchWord (v, cases, d) => valueSwitch (i, Opcodes.SWITCHWORD, v, cases, d)
          | L.Return v => (load v; op' (Opcodes.RET, []))
          | L.ReturnN _ => bug "several values returned, which the stack target does not: results keep their globals here"
          | L.TailCall (fv, a) => (load fv; load a; op' (Opcodes.TAILCALL, []))
          | L.TailCallN (fv, xs) => (load fv; List.app load xs; op' (Opcodes.TAILCALLN, [1 + List.length xs]))
          | L.TailCallK (fid, vs) => (List.app load vs; op' (Opcodes.TAILCALLK, [fid, List.length vs]))
          | L.Raise v => (load v; op' (Opcodes.RAISE, []))
        end
      val () = Vector.appi block blocks
      val () = if !pendingTrees = 0 then () else bug "a tree never used"
    in
      {id = #id f, nlocals = !nslots, code = flat (!code, []), name = #name f, meta = NONE}
    end

  fun program (p : L.program) : C.program =
    let
      val () = C.reset ()
      val () = funcArity := List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, List.length (#params f))) IntMap.empty p
      val funcs = List.map func p
      val () = funcArity := IntMap.empty
      val sorted = IntMap.values (List.foldl (fn (f : C.func, m) => IntMap.insert (m, #id f, f)) IntMap.empty funcs)
    in
      {consts = List.rev (!C.consts), nglobals = !C.nglobals, funcs = sorted, files = List.rev (!C.files),
       inlines = List.rev (!C.inlines),
       nlabels = !C.nextLabel, globalReps = [], expects = C.expectsNothing}
    end
end
