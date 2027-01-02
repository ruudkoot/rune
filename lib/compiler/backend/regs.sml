(* The register target (docs/ir.md; docs/plans/middle-end.md, M5): the
   register bytecode of runtime/register (src/isa/regs.sml) from Low.

   * Every variable has a register, shared by linear scan as the stack
     target shares locals: it is the variable's from where it is made to its
     last use in the order of the blocks, and is then given again. That is
     as long as the variable lives where every edge of Low goes forward,
     and past a jump back to the head of a loop only if the loop reads
     nothing made before it but its head's parameters and what is read at
     that jump, or after it in that order, too. Lower makes loops so, no
     pass on Low may break it, and LowLint checks it (loops). The
     parameters are registers 0 to n-1. One more register, the scratch,
     takes what nothing reads (a call's result, a primitive's) and breaks a
     cycle of moves.
   * A call is CALL, or CALLK of a known function, and then RESULT, which
     takes what it returns; a primitive that saves or restores an image is
     PRIMPUSH and RESULT, so that an image resumes at RESULT; a handler's
     block begins with CATCH.
   * The arguments of a jump move into the block's parameters in parallel;
     a jump to the next block falls through, and one to a block that only
     returns its parameter returns.
   * Where the check of the code runs (Code.noting), notes among the
     instructions say which variable each register is read for and given,
     by which it holds what the registers are shared for to what the code
     does (RegVerify). *)
structure Regs : TARGET where type code = Code.program =
struct
  structure L = Low
  structure C = Code
  structure R = RegCodes

  type code = Code.program
  val info : Target.t = {name = "registers", machine = Target.Registers, maxArgs = 64}

  fun bug msg = Error.bug ("Regs: " ^ msg)

  val int32Max : IntInf.int = IntInf.fromInt 1073741823
  val int32Min : IntInf.int = IntInf.fromInt ~1073741824

  (* the primitives that save or restore an image, grow the program
     (rt_link, rt_debug_hook), or put the debugger's debug mode on
     (rt_debug_mode, rt_debug_step), as their effects say (Isa.imagePrimitive):
     a PRIMPUSH, so that the loop takes the program again after them, or
     gives it to the driver, and their result comes back through RESULT *)
  val imagePrims = R.imagePrims

  (* What the code expects of the units before it (Code.expects), gathered
     as it is made: the functions of the program being made, the calls of
     the others -- arity, the representations passed at each place and
     taken back, as masks -- and the representations each global is read
     as, by its index. *)
  val ownFuncs : unit IntMap.map ref = ref IntMap.empty
  (* each function's number of parameters, by its id: a closure of one of
     more than one is CLOSUREN (D15 C) *)
  val funcArity : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Regs.funcArity", funcArity)
  val () = CompilerState.cellRoot ("Regs.ownFuncs", ownFuncs)
  val importCalls : (int * int list * int) IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Regs.importCalls", importCalls)
  val globalReads : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Regs.globalReads", globalReads)
  val bits = Vector.tabulate (11, fn r => List.foldl (op * ) 1 (List.tabulate (r, fn _ => 2)))
  fun bit (r : L.rep) : int = Vector.sub (bits, L.repCode r)
  (* a mask with the bit b, one of bits', set too *)
  fun orMask (a : int, b : int) : int = if (a div b) mod 2 = 1 then a else a + b
  (* a call of fid, an import, passing values of reps and taking back r *)
  fun expectCall (fid : int, reps : L.rep list, r : L.rep) : unit =
    if IntMap.member (!ownFuncs, fid) then ()
    else
      let
        val n = List.length reps
        val e =
          case IntMap.find (!importCalls, fid) of
            NONE => (n, List.map bit reps, bit r)
          | SOME (m, masks, rm) =>
              (* calls of one function with two arities: the link refuses ~1 *)
              if m <> n then (~1, masks, rm)
              else (m, ListPair.map (fn (mask, r) => orMask (mask, bit r)) (masks, reps), orMask (rm, bit r))
      in importCalls := IntMap.insert (!importCalls, fid, e) end
  fun expectRead (ix : int, r : L.rep) : unit =
    globalReads := IntMap.insert (!globalReads, ix, orMask (case IntMap.find (!globalReads, ix) of SOME m => m | NONE => 0, bit r))

  fun func (f : L.func) : C.func =
    let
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

      val uses : int array = Array.array (nv, 0)
      fun use x = Array.update (uses, x, Array.sub (uses, x) + 1)
      fun usesOf x = Array.sub (uses, x)
      val () =
        Vector.app (fn ({instrs, transfer, ...} : L.block) =>
                      (List.app (fn L.Def (_, oper) => List.app use (L.uses oper) | _ => ()) instrs;
                       List.app use (L.transferUses transfer)))
                   blocks

      fun returnsParam i =
        case Vector.sub (blocks, i) of
          {params = [p], instrs, transfer = L.Return r, ...} =>
            r = p andalso List.all (fn L.At _ => true | _ => false) instrs
        | _ => false
      fun forward i =
        case Vector.sub (blocks, i) of
          {params = [], instrs, transfer = L.Goto (l, []), ...} =>
            if List.all (fn L.At _ => true | _ => false) instrs then SOME (blockIndex l) else NONE
        | _ => NONE
      fun target i = case forward i of SOME j => if j > i then target j else i | NONE => i

      (* ---- the registers ---- *)
      val first : int array = Array.array (nv, ~1)
      val last : int array = Array.array (nv, ~1)
      val pos = ref 0
      fun born x = if Array.sub (first, x) >= 0 then () else Array.update (first, x, !pos)
      fun seen x = Array.update (last, x, !pos)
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
      val regs : int array = Array.array (nv, ~1)
      val _ = List.foldl (fn (x, k) => (Array.update (regs, x, k); k + 1)) 0 (#params f)
      val nregs = ref (Int.max (List.length (#params f), 1))
      (* what each register holds: the representation of the variables it
         is shared among, which are of one representation (M8), so that a
         target can keep it out of its slot; the parameters' from theirs *)
      fun repOf x = Vector.sub (#reps f, x)
      val regReps : L.rep list ref = ref []   (* in reverse order of the registers *)
      val () = regReps := List.rev (List.map repOf (#params f))
      val () = if List.length (#params f) = 0 then regReps := [L.RAny] else ()
      val () =
        let
          val buckets : int list array = Array.array (!pos + 1, [])
          (* -g (Lower.debugInfo): a register for every variable, never given
             again, so that the debugger finds each where it was put *)
          val debugging = !Lower.debugInfo
          val () =
            Array.appi (fn (x, s) =>
                          if s < 0 orelse Array.sub (regs, x) >= 0 orelse (usesOf x = 0 andalso not debugging) then ()
                          else Array.update (buckets, s, x :: Array.sub (buckets, s)))
                       first
          val byStart = Array.foldr (fn (xs, acc) => List.revAppend (xs, acc)) [] buckets
          (* a register is given again only after the instruction that last
             reads it: a register instruction may write its destination
             before it has read every operand (PRIM, TUPLE read theirs first,
             but a list and a result must not share) *)
          (* the registers in use, by the place each is last read at, all
             before `freed` given back; and the free ones, by what each
             holds: one is given again only to a variable of the same
             representation, the lowest first. Neither is walked, since a
             function put together of many may have thousands in use at
             once *)
          val ends : (int * int) list array = Array.array (!pos + 1, [])
          val freed = ref 0
          val free : IntSet.set array = Array.array (Vector.length bits, IntSet.empty)
          fun give (k, r) = Array.update (free, r, IntSet.add (Array.sub (free, r), k))
          fun freeTo s =
            if !freed >= s then ()
            else (if debugging then () else List.app give (Array.sub (ends, !freed)); freed := !freed + 1; freeTo s)
          fun hold (x, k) =
            let val e = Int.max (Array.sub (last, x), Int.max (Array.sub (first, x), 0))
            in Array.update (ends, e, (k, L.repCode (repOf x)) :: Array.sub (ends, e)) end
          val () = List.app (fn x => hold (x, Array.sub (regs, x))) (#params f)
          fun alloc x =
            let
              val () = freeTo (Array.sub (first, x))
              val r = L.repCode (repOf x)
              val k = case IntSet.minView (Array.sub (free, r)) of
                        SOME (k, rest) => (Array.update (free, r, rest); k)
                      | NONE => !nregs before (nregs := !nregs + 1; regReps := repOf x :: !regReps)
            in Array.update (regs, x, k); hold (x, k) end
        in List.app alloc byStart end
      val scratch = !nregs
      val nlocals = scratch + 1
      fun reg x = let val r = Array.sub (regs, x) in if r < 0 then scratch else r end
      val debugging = !Lower.debugInfo

      (* ---- the code ---- *)
      val code : C.item list ref = ref []
      (* -g: how many items there are, and for each variable how many there
         were once it was set *)
      val items = ref 0
      val setAt : int array = Array.array (if debugging then nv else 0, ~1)
      fun set x = if debugging then Array.update (setAt, x, !items) else ()
      val () = if debugging then List.app (fn x => Array.update (setAt, x, 0)) (#params f) else ()
      fun emit it =
        case (it, !code) of
          (C.Pos _, C.Pos _ :: rest) => code := it :: rest
        | _ => (code := it :: !code; items := !items + 1)
      (* the notes: what the instructions after one read, which also ends
         what the last one makes, and what they make, where the variable has
         a register of its own *)
      val noting = !C.noting
      fun note n = if noting then emit (C.Note n) else ()
      fun homed x = Array.sub (regs, x) >= 0 andalso usesOf x > 0
      fun reads xs = if noting then note (C.Reads (List.map (fn x => (reg x, x)) (List.filter homed xs))) else ()
      fun makes x = if noting andalso homed x then note (C.Makes (reg x, x)) else ()
      val () = if noting then note (C.Takes (nv, List.map (fn x => (reg x, x)) (#params f))) else ()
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

      (* what the register of x holds: the scratch, where x has none, anything *)
      fun regRepOf x = if Array.sub (regs, x) < 0 then L.RAny else repOf x
      fun operation (x, oper) =
        let
          val d = reg x
          val () = if noting then (reads (L.uses oper); makes x) else ()
        in
          case oper of
            L.Const (Literal.CInt i) =>
              if IntInf.>= (i, int32Min) andalso IntInf.<= (i, int32Max) then op' (R.INT, [d, IntInf.toInt i])
              else op' (R.CONST, [d, C.constIdx (Literal.CInt i)])
          | L.Const c => op' (R.CONST, [d, C.constIdx c])
          | L.Unit => op' (R.UNIT, [d])
          | L.Con0 t => op' (R.CON0, [d, t])
          | L.Global g => (expectRead (C.globalIdx g, regRepOf x); op' (R.GLOBAL, [d, C.globalIdx g]))
          | L.Slot g => (expectRead (C.globalIdx g, regRepOf x); op' (R.GLOBAL, [d, C.globalIdx g]))
          (* a place of the return area, which the RETN of the known call
             just before wrote: LowLint has checked that only its RESULT and
             other RESULTXs come between (mid-proposals M6) *)
          | L.Extra i => op' (R.RESULTX, [d, i])
          | L.SetGlobal (g, v) => (op' (R.SETGLOBAL, [C.globalIdx g, reg v]); if usesOf x > 0 then op' (R.UNIT, [d]) else ())
          | L.Env i => op' (R.ENV, [d, i])
          | L.Self => op' (R.SELF, [d])
          | L.Call (fv, a) => (op' (R.CALL, [reg fv, reg a]); op' (R.RESULT, [d]))
          | L.CallN (fv, vs) => (op' (R.CALLN, reg fv :: List.length vs :: List.map reg vs); op' (R.RESULT, [d]))
          | L.CallK (fid, vs) =>
              (expectCall (fid, List.map repOf vs, regRepOf x);
               op' (R.CALLK, fid :: List.length vs :: List.map reg vs); op' (R.RESULT, [d]))
          (* a suspension's (docs/ir.md, Suspensions): a force is FORCE, and
             where the value is an unevaluated suspension ENTER, with unit,
             and RESULT; the code of one says BLACKHOLE and UPDATE *)
          | L.Prim ("thunk_force", [s]) =>
              let val l = C.newLabel ()
              in
                emit (C.Ops (R.FORCE, [C.I d, C.I (reg s), C.L l]));
                op' (R.UNIT, [scratch]);
                op' (R.ENTER, [reg s, scratch]);
                op' (R.RESULT, [d]);
                emit (C.Lab l)
              end
          | L.Prim ("thunk_blackhole", _) => (op' (R.BLACKHOLE, []); if usesOf x > 0 then op' (R.UNIT, [d]) else ())
          | L.Prim ("thunk_self_update", [v]) => (op' (R.UPDATE, [reg v]); if usesOf x > 0 then op' (R.UNIT, [d]) else ())
          | L.Prim (p, vs) =>
              if List.exists (fn q => q = p) imagePrims then
                (op' (R.PRIMPUSH, C.primIdx p :: List.map reg vs); op' (R.RESULT, [d]))
              else op' (R.PRIM, C.primIdx p :: d :: List.map reg vs)
          | L.Tuple vs => op' (R.TUPLE, d :: List.length vs :: List.map reg vs)
          | L.Select (i, v) => op' (R.SELECT, [d, i, reg v])
          | L.Con (t, [v]) => op' (R.CON, [d, t, reg v])
          | L.Con (t, vs) => op' (R.CONN, d :: t :: List.length vs :: List.map reg vs)
          | L.Decon (t, v) => op' (R.DECON, [d, reg v, t])
          | L.Field (t, i, v) => op' (R.FIELD, [d, reg v, t, i])
          | L.ConTag v => op' (R.CONTAG, [d, reg v])
          | L.NewExn n => op' (R.NEWEXN, [d, C.constIdx (Literal.CString n)])
          | L.BuiltinExn k => op' (R.BUILTINEXN, [d, k])
          | L.MkExn (c, p) => op' (R.MKEXN, [d, reg c, reg p])
          | L.ExnCon v => op' (R.EXNCON, [d, reg v])
          | L.ExnArg v => op' (R.EXNARG, [d, reg v])
          | L.Closure (fid, vs) =>
              (* a closure of the group not made yet is set after; the
                 scratch holds unit for it *)
              ((if List.exists (fn NONE => true | _ => false) vs then op' (R.UNIT, [scratch]) else ());
               (case IntMap.find (!funcArity, fid) of
                  SOME k => if k >= 2 then op' (R.CLOSUREN, d :: fid :: k :: List.length vs :: List.map (fn SOME v => reg v | NONE => scratch) vs)
                            else op' (R.CLOSURE, d :: fid :: List.length vs :: List.map (fn SOME v => reg v | NONE => scratch) vs)
                | NONE => op' (R.CLOSURE, d :: fid :: List.length vs :: List.map (fn SOME v => reg v | NONE => scratch) vs)))
          | L.SetEnv (c, i, v) => (op' (R.SETENV, [reg c, i, reg v]); if usesOf x > 0 then op' (R.UNIT, [d]) else ())
        end

      (* Moves in parallel: each destination from its source, none read
         after it is written, a cycle broken through the scratch. The first
         of the list that nothing left reads goes next; where every one is
         read, the first is put in the scratch, for those that read it.
         readers counts those left that read a register, writer is the place
         in the list of the one that writes it, both as they were between
         two jumps: a jump into a block of many parameters costs what they
         are, not their square. *)
      val readers : int array = Array.array (nlocals, 0)
      val writer : int array = Array.array (nlocals, ~1)
      fun moves (pairs : (int * int) list) =
        case List.filter (fn (d, s) => d <> s) pairs of
          [] => ()
        | [move] => op' (R.MOVE, [#1 move, #2 move])
        | pairs =>
            let
              val v = Vector.fromList pairs
              val n = Vector.length v
              fun read (s, by) = Array.update (readers, s, Array.sub (readers, s) + by)
              val () = Vector.appi (fn (i, (d, s)) => (read (s, 1); Array.update (writer, d, i))) v
              val ready = Vector.foldli (fn (i, (d, _), set) => if Array.sub (readers, d) = 0 then IntSet.add (set, i) else set) IntSet.empty v
              (* those left after i, i the first that may be left; and the
                 register the scratch holds the value of *)
              fun go (left, i, ready, saved) =
                if left = 0 then ()
                else
                  case IntSet.minView ready of
                    SOME (j, ready) =>
                      let
                        val (d, s) = Vector.sub (v, j)
                        val () = (op' (R.MOVE, [d, if s = saved then scratch else s]); Array.update (writer, d, ~1))
                        val ready =
                          if s = saved then ready
                          else (read (s, ~1);
                                if Array.sub (readers, s) = 0 andalso Array.sub (writer, s) >= 0
                                then IntSet.add (ready, Array.sub (writer, s)) else ready)
                      in go (left - 1, i, ready, saved) end
                  | NONE =>
                      let val (d, _) = Vector.sub (v, i)
                      in
                        if Array.sub (writer, d) < 0 then go (left, i + 1, ready, saved)
                        else (op' (R.MOVE, [scratch, d]); Array.update (readers, d, 0); go (left, i, IntSet.singleton i, d))
                      end
            in go (n, 0, ready, ~1) end

      fun jump (from, l, vs) =
        let val i = target (blockIndex l)
        in
          if returnsParam i then op' (R.RET, [reg (hd vs)])
          else
            let val {params, ...} = Vector.sub (blocks, i)
            in
              moves (List.filter (fn (d, _) => d <> scratch)
                                 (ListPair.map (fn (p, v) => (if usesOf p = 0 andalso not debugging then scratch else reg p, reg v))
                                               (params, vs)));
              if noting
              then note (C.Gives (List.map (fn (p, v) => (reg p, p, v)) (List.filter (fn (p, _) => homed p) (ListPair.zip (params, vs)))))
              else ();
              if i = from + 1 then () else emit (C.Ops (R.JUMP, [C.L (labelOf i)]))
            end
        end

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
          op' (opc, [reg v, n, lo]);
          Array.app (fn l => emit (C.Ops (R.JUMP, [C.L (labelOf (target (blockIndex l)))]))) table;
          if di = i + 1 then () else emit (C.Ops (R.JUMP, [C.L (labelOf di)]))
        end

      fun block (i, {params, instrs, transfer, ...} : L.block) =
        (emit (C.Lab (labelOf i));
         if Array.sub (handlers, i) then
           (case params of
              [x] => (reads []; makes x; op' (R.CATCH, [reg x]))
            | _ => bug "a handler's block of other than one parameter")
         else ();
         List.app set params;
         List.app (fn L.Def (x, oper) => (operation (x, oper); set x)
                    | L.Push l => emit (C.Ops (R.PUSHHANDLER, [C.L (labelOf (blockIndex l))]))
                    | L.Pop => op' (R.POPHANDLER, [])
                    | L.At sp => at sp) instrs;
         if noting then reads (L.transferUses transfer) else ();
         case transfer of
           L.Goto (l, vs) => jump (i, l, vs)
         | L.If (v, t, e) =>
             let val ti = target (blockIndex t) val ei = target (blockIndex e)
             in
               if ei = i + 1 then emit (C.Ops (R.JUMPIF, [C.I (reg v), C.L (labelOf ti)]))
               else (emit (C.Ops (R.JUMPIFNOT, [C.I (reg v), C.L (labelOf ei)]));
                     if ti = i + 1 then () else emit (C.Ops (R.JUMP, [C.L (labelOf ti)])))
             end
         | L.IfTag (v, tag, _, t, e) =>
             let val ti = target (blockIndex t) val ei = target (blockIndex e)
             in
               emit (C.Ops (R.JUMPIFNOTTAG, [C.I (reg v), C.L (labelOf ei), C.I tag]));
               if ti = i + 1 then () else emit (C.Ops (R.JUMP, [C.L (labelOf ti)]))
             end
         | L.Switch (v, _, cases, d) =>
             let
               val n = 1 + List.foldl (fn ((t, _), m) => Int.max (t, m)) 0 cases
               (* each tag's block: its first case's, or the rest's *)
               val table = Array.array (n, d)
               val () = List.app (fn (t, l) => Array.update (table, t, l)) (List.rev cases)
               val di = target (blockIndex d)
             in
               op' (R.SWITCH, [reg v, n]);
               Array.app (fn l => emit (C.Ops (R.JUMP, [C.L (labelOf (target (blockIndex l)))]))) table;
               if di = i + 1 then () else emit (C.Ops (R.JUMP, [C.L (labelOf di)]))
             end
         | L.SwitchInt (v, cases, d) => valueSwitch (i, R.SWITCHINT, v, cases, d)
         | L.SwitchWord (v, cases, d) => valueSwitch (i, R.SWITCHWORD, v, cases, d)
         | L.Return v => op' (R.RET, [reg v])
         | L.ReturnN vs => op' (R.RETN, List.length vs :: List.map reg vs)
         | L.TailCall (fv, a) => op' (R.TAILCALL, [reg fv, reg a])
         | L.TailCallN (fv, vs) => op' (R.TAILCALLN, reg fv :: List.length vs :: List.map reg vs)
         | L.TailCallK (fid, vs) =>
             (expectCall (fid, List.map repOf vs, #result f);
              op' (R.TAILCALLK, fid :: List.length vs :: List.map reg vs))
         | L.Raise v => op' (R.RAISE, [reg v]))
      val () = Vector.appi block blocks
      (* -g: each variable's register, and the byte where it has been set *)
      val () =
        if debugging then
          let
            val offsets = Array.array (!items + 1, 0)
            val _ = List.foldl (fn (it, (j, o')) => (Array.update (offsets, j + 1, o' + C.itemSize it); (j + 1, o' + C.itemSize it)))
                               (0, 0) (List.rev (!code))
          in
            Lower.debugRegs := (#id f, Array.vector regs,
                                Vector.tabulate (nv, fn x => let val k = Array.sub (setAt, x)
                                                             in if k < 0 then ~1 else Array.sub (offsets, k) end))
                               :: !Lower.debugRegs
          end
        else ()
    in
      {id = #id f, nlocals = nlocals, code = List.rev (!code), name = #name f,
       meta = SOME {arity = List.length (#params f),
                    (* the registers' representations, then the scratch, which holds anything *)
                    reps = List.map L.repCode (List.rev (!regReps)) @ [L.repCode L.RAny],
                    blocks = List.tabulate (nblocks, fn i => (labelOf i, List.map reg (#params (Vector.sub (blocks, i))))),
                    (* a loop head: a block some block at or after it jumps to,
                       marked in one walk over the jumps *)
                    loops =
                      let
                        val head = Array.array (nblocks, false)
                        val () = Vector.appi (fn (i, {transfer, ...} : L.block) =>
                                                List.app (fn l => let val j = blockIndex l
                                                                  in if j <= i then Array.update (head, j, true) else () end)
                                                         (L.succs transfer))
                                             blocks
                      in Array.foldri (fn (i, h, ls) => if h then labelOf i :: ls else ls) [] head end,
                    (* what Lower declares it returns and its closures capture *)
                    result = L.repCode (#result f),
                    captures = List.map L.repCode (#captures f)}}
    end

  fun program (p : L.program) : C.program =
    let
      val () = C.reset ()
      val () = Lower.debugRegs := []
      val () = (ownFuncs := List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, ())) IntMap.empty p;
                funcArity := List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, List.length (#params f))) IntMap.empty p;
                importCalls := IntMap.empty; globalReads := IntMap.empty)
      val funcs = List.map func p
      val () = (ownFuncs := IntMap.empty; funcArity := IntMap.empty)
      val sorted = IntMap.values (List.foldl (fn (f : C.func, m) => IntMap.insert (m, #id f, f)) IntMap.empty funcs)
      (* what each global holds, as Lower declares it, by its index here *)
      val greps = Array.array (!C.nglobals, L.repCode L.RAny)
      val () = IntMap.appi (fn (g, ix) => case IntMap.find (!Lower.globalReps, g) of
                                            SOME r => Array.update (greps, ix, L.repCode r)
                                          | NONE => ())
                           (!C.globals)
    in
      {consts = List.rev (!C.consts), nglobals = !C.nglobals, funcs = sorted, files = List.rev (!C.files),
       inlines = List.rev (!C.inlines),
       nlabels = !C.nextLabel, globalReps = Array.foldr (op ::) [] greps,
       expects = {calls = IntMap.foldri (fn (fid, (n, masks, rm), acc) => (fid, n, masks, rm) :: acc) [] (!importCalls),
                  reads = List.tabulate (!C.nglobals, fn ix => case IntMap.find (!globalReads, ix) of SOME m => m | NONE => 0)}}
    end
end
