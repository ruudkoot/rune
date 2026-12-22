(* The selection of the native back end (docs/plans/performance/
   ir-and-optimization.md, M13, D26 A): a Low function to items over
   virtual registers. The runtime's sequences -- tagging, overflow, the
   allocation, the barrier, an element, a real's word -- are
   NativeSequences', generated from the JIT's macro-assembler (R32); the
   rest is written here against the target: the comparisons fused onto
   their branches and the additions of a constant, the calls (D29 B: a
   known native callee's arguments in registers, the VM's protocol
   otherwise), the syncs, the handlers and the raise, the polls (D30 A),
   the primitives' general path, the globals, closures and switches, the
   reals' arithmetic, div and mod, Word64's operations and the equalities
   decided without a walk. *)
structure NativeSelect =
struct
  structure L = Low
  structure X = X64
  structure NL = NativeLayout
  structure NS = NativeSequences
  structure T = NativeTarget
  open NativeItems

  val rax = T.rax val rcx = T.rcx val rdx = T.rdx val r11 = T.r11
  val cArg = T.cArg
  val VMR = T.vm val BASE = T.base val HP = T.heap
  val imm = T.imm val mb = T.mb val mbi = T.mbi val memb = T.memb val slotOp = T.slotOp val vmf = T.vmf
  val maxRegArgs = T.maxRegArgs
  val argRegs = T.argRegs
  val header = NL.REG_HEADER
  val vsize = NL.VALUE_SIZE

  val items : item list ref = ref []
  (* where each item came from, as Regs places its code: the position of the
     last At before it, the blocks in order, from the function's own *)
  val here : L.pos option ref = ref NONE
  val positions : L.pos option list ref = ref []
  fun emitI it = (items := it :: !items; positions := !here :: !positions)

  fun isImmRep r = case r of L.RInt => true | L.RWord => true | L.RChar => true | L.RCon0 => true | L.RUnit => true
                           | _ => false

  fun intCmp p =
    case p of
      "int_lt" => SOME X.Less | "int_le" => SOME X.LessEq | "int_gt" => SOME X.Greater | "int_ge" => SOME X.GreaterEq
    | "imm_eq" => SOME X.Equal | "ptr_eq" => SOME X.Equal | "int_eq" => SOME X.Equal
    | "char_lt" => SOME X.Less | "char_le" => SOME X.LessEq | "char_gt" => SOME X.Greater | "char_ge" => SOME X.GreaterEq
    | "word_lt" => SOME X.Below | "word_le" => SOME X.BelowEq | "word_gt" => SOME X.Above | "word_ge" => SOME X.AboveEq
    | _ => NONE
  fun realCmp p = case p of "real_lt" => true | "real_le" => true | "real_gt" => true | "real_ge" => true
                          | "real_eq" => true | _ => false
  (* the primitives done in line on the bits of reals: those that make a
     real of them, and the arguments they read so *)
  val realOps = ["real_add", "real_sub", "real_mul", "real_div", "real_neg", "real_abs", "real_sqrt",
                 "real_exp", "real_ln", "real_sin", "real_cos", "real_tan", "real_atan", "real_sinh", "real_cosh",
                 "real_tanh", "real_atan2", "real_pow"]
  fun realMade p = List.exists (fn q => q = p) realOps orelse p = "int_to_real" orelse p = "reals_sub"
  fun realArgs (p, vs : int list) =
    if realCmp p orelse List.exists (fn q => q = p) realOps
       orelse p = "real_trunc" orelse p = "real_floor" orelse p = "real_ceil" then vs
    else case (p, vs) of ("reals_update", [_, _, v]) => [v] | _ => []
  fun negCond c =
    case c of
      X.Less => X.GreaterEq | X.GreaterEq => X.Less | X.LessEq => X.Greater | X.Greater => X.LessEq
    | X.Equal => X.NotEqual | X.NotEqual => X.Equal | X.Below => X.AboveEq | X.AboveEq => X.Below
    | X.BelowEq => X.Above | X.Above => X.BelowEq | _ => unsup "negCond"
  fun swapCond c =
    case c of
      X.Less => X.Greater | X.Greater => X.Less | X.LessEq => X.GreaterEq | X.GreaterEq => X.LessEq
    | X.Below => X.Above | X.Above => X.Below | X.BelowEq => X.AboveEq | X.AboveEq => X.BelowEq | c => c
  (* the flags of a real comparison: ucomisd of (x, y) and the condition that says it is true; eq is special *)
  fun realCmpOperands (p, a, b) =
    case p of
      "real_gt" => (a, b, X.Above) | "real_ge" => (a, b, X.AboveEq)
    | "real_lt" => (b, a, X.Above) | "real_le" => (b, a, X.AboveEq)
    | _ => (a, b, X.Equal)

  (* rdx, which a division takes, kept across it: pushed, or on Windows in
     the bytes of the frame that are C's to write in, no C running *)
  fun keepRdx ins = if !T.windows then ins (X.Mov (X.Q, X.R rdx, mb (T.rsp, 0))) else ins (X.Push (X.R rdx))
  fun giveRdx ins = if !T.windows then ins (X.Mov (X.Q, mb (T.rsp, 0), X.R rdx)) else ins (X.Pop (X.R rdx))
  (* the VM's fatal error code in C (aot.c, nat_h_fatal) *)
  fun fatalCode (Env e, code) =
    (#ins e (X.Mov (X.L, imm code, X.R (cArg 1))); #ins e (X.Mov (X.Q, X.R VMR, X.R (cArg 0)));
     #ins e (X.Call (X.Ind (#helperOp e "fatal"))))
  (* after a call into C that may have raised: on in the handler's native
     code (the count reloaded, D9 B), else the interpreter; fsz the bytes
     of xmm registers kept on the machine stack *)
  fun toHandler (Env e, fsz) =
    let val ins = #ins e val hand = #lab e ()
    in
      if fsz > 0 then ins (X.Alu (X.ADD, X.Q, imm fsz, X.R T.rsp)) else ();
      ins (X.Test (X.Q, X.R rax, X.R rax));
      #jcc e (X.Equal, hand);
      ins (X.Mov (X.Q, vmf NL.VM_INSTRUCTIONS, X.R T.count));
      ins (X.Jmp (X.Ind (X.R rax)));
      #bind e hand;
      ins (X.Mov (X.L, imm 1, X.R rax));
      ins (X.Jmp (X.Ind (#helperOp e "leave")))
    end
  (* what nat_h_poll (aot.c) said: 2 on, 1 the interpreter, else a
     handler's code -- those two in a block the function's polls share *)
  fun pollGone (env as Env e, fsz) =
    #shared e ("poll " ^ Int.toString fsz, fn () =>
      let val ins = #ins e val hand = #lab e ()
      in
        ins (X.Alu (X.CMP, X.Q, imm 1, X.R rax));
        #jcc e (X.NotEqual, hand);
        if fsz > 0 then ins (X.Alu (X.ADD, X.Q, imm fsz, X.R T.rsp)) else ();
        ins (X.Jmp (X.Ind (#helperOp e "leave")));
        #bind e hand;
        toHandler (env, fsz)
      end)
  fun afterPoll (env as Env e, fsz) =
    let val gone = pollGone (env, fsz)
    in #ins e (X.Alu (X.CMP, X.Q, imm 2, X.R rax)); #jcc e (X.NotEqual, gone) end
  (* the same of twice what it said, with the word's lowest bit besides,
     which nat_h_allocp and nat_h_applyp give in place of their answer *)
  fun pollGoneTwice (env as Env e, fsz) =
    #shared e ("poll twice " ^ Int.toString fsz, fn () =>
      let val gone = pollGone (env, fsz)
      in #ins e (X.Shift (X.SHR, X.Q, X.Count 1, X.R rax)); #jmp e gone end)
  (* a room check's slow path where a frame is made for the VM's protocol:
     the room claimed up to the address in register at, then the call's
     poll (nat_h_growp, aot.c); the code goes on past the check, the
     registers live across it and also's kept *)
  fun claimRoom (env as Env e, at, also) =
    #safe e {pre = fn _ => movRR (#ins e, at, cArg 1), pushed = 0, helper = "growp", sync = true, also = also,
             post = fn fsz => afterPoll (env, fsz)}

  fun selectFunc (info : progInfo, f : L.func)
      : {items : item vector, positions : L.pos option vector, handlers : int list, nblocks : int} =
    let
      val () = (items := []; positions := []; here := Option.map (fn sp => (sp, [])) (#pos f))
      val reps = #reps f
      fun repOf x = if x < Vector.length reps then Vector.sub (reps, x) else L.RAny
      val nvars = #nvars f
      val vmap = Array.array (nvars + 1, ~1)
      val consts : IntInf.int option array = Array.array (nvars + 1, NONE)
      val uses = Array.array (nvars + 1, 0)
      fun use v = Array.update (uses, v, Array.sub (uses, v) + 1)
      val blocks = #blocks f
      val () = List.app (fn ({instrs, transfer, ...} : L.block) =>
                            (List.app (fn L.Def (_, oper) => List.app use (L.uses oper) | _ => ()) instrs;
                             List.app use (L.transferUses transfer))) blocks
      val blockIx = #2 (List.foldl (fn (({label, ...} : L.block), (i, m)) => (i + 1, IntMap.insert (m, label, i)))
                                   (0, IntMap.empty) blocks)
      fun bix l = case IntMap.find (blockIx, l) of SOME i => i | NONE => unsup "label"
      val handlerBlocks =
        List.foldl (fn (({instrs, ...} : L.block), acc) =>
                      List.foldl (fn (L.Push l, a) => if List.exists (fn j => j = bix l) a then a else bix l :: a
                                   | (_, a) => a) acc instrs) [] blocks
      val paramsOf = List.foldl (fn (({label, params, ...} : L.block), m) => IntMap.insert (m, label, params))
                                IntMap.empty blocks
      (* D30 B: the blocks that poll where they run to their end -- they
         allocate in line, whose limit an interrupt makes 0, or call, whose
         room it makes 0 (at the callee's entry, or before the call where the
         VM's protocol makes its frame) -- found as the blocks are selected,
         read by the jumps back once they all are *)
      val nbk = Int.max (List.length blocks, 1)
      val pollsIn = Array.array (nbk, false)
      val selBlock = ref 0
      fun polled () = Array.update (pollsIn, !selBlock, true)
      (* A real's class: F (its bits in an xmm) where it is made by an
         operation on reals, or used by them often enough to be worth
         decoding once; else G, the value as it came (a box or an
         immediate), decoded at each use on reals. A real only passed on --
         from a call or a record to a call, a record or a return -- is never
         decoded, nor spilled as a box made again *)
      val fUses = Array.array (nvars + 1, 0)
      val fMade = Array.array (nvars + 1, false)
      val joined = Array.array (nvars + 1, false)
      val () =
        List.app (fn ({instrs, params, ...} : L.block) =>
                    (List.app (fn x => Array.update (joined, x, true)) params;
                     List.app (fn L.Def (x, L.Prim (p, vs)) =>
                                    (List.app (fn v => Array.update (fUses, v, Array.sub (fUses, v) + 1)) (realArgs (p, vs));
                                     if realMade p then Array.update (fMade, x, true) else ())
                                | _ => ()) instrs)) blocks
      val () = List.app (fn x => Array.update (joined, x, false)) (#params f)
      fun isF x =
        repOf x = L.RReal
        andalso (Array.sub (fMade, x) orelse Array.sub (fUses, x) >= (if Array.sub (joined, x) then 1 else 2))
      (* every variable's vreg, made where it is first needed *)
      fun var x =
        let val v = Array.sub (vmap, x)
        in if v >= 0 then v else let val v = newV (if isF x then F else G) in Array.update (vmap, x, v); v end end
      fun setVar (x, v) = Array.update (vmap, x, v)

      (* a value (G) of a real (F): an immediate, zero's box, or a box made (D27 A) *)
      fun encodeOp (fv, gv) =
        emitI (plain ("encode", [fv], [gv], false, fn Env e =>
          let
            val s = #r e fv val d = #d e gv
            val back = #lab e ()
            val sl = #slow e (fn () =>
                       (#safe e {pre = fn _ => #ins e (X.MovQ (X.X s, X.R (cArg 1))), pushed = 0, helper = "mkreal",
                                 sync = true, also = [], post = fn _ => ()};
                        movRR (#ins e, rax, d); #jmp e back))
          in NS.encodeReal (#seq e (), d, s, r11, sl); #bind e back end))
      (* in an item's slow path: the value of the real in xmm f into
         register d, its word or a box made *)
      (* a real encoded in a slow path: also, the item's uses read after it,
         which the box's helper must not lose (a use whose last read is the
         item is no register kept across a call otherwise) *)
      fun encodeIn (Env e, f, d, also) =
        let
          val back = #lab e ()
          val sl = #slow e (fn () =>
                     (#safe e {pre = fn _ => #ins e (X.MovQ (X.X f, X.R (cArg 1))), pushed = 0, helper = "mkreal",
                               sync = true, also = also, post = fn _ => ()};
                      movRR (#ins e, rax, d); #jmp e back))
        in NS.encodeReal (#seq e (), d, f, r11, sl); #bind e back end
      fun decodeOp (gv, fv) =
        emitI (plain ("decode", [gv], [fv], false, fn Env e =>
          (movRR (#ins e, #r e gv, rax); NS.decodeReal (#seq e (), #d e fv, rax, r11))))
      (* constants: made again at each use (no register held for them, none
         spilled), or an immediate where an instruction takes one *)
      val constVal : IntInf.int option array = Array.array (nvars + 1, NONE)   (* a tagged immediate's word *)
      val realConst : int option array = Array.array (nvars + 1, NONE)       (* a real's, by its constant *)
      (* the value a real was decoded from -- its box, or its immediate --
         given again where the real is wanted as a value, rather than a box
         made of the same bits (tier 2 keeps a real's box where its bits did
         not change too: compile.c, jit_h_box_real) *)
      val realSrc : int option array = Array.array (nvars + 1, NONE)
      fun tableLoad (Env e, ix, d) =
        (#ins e (X.Mov (X.Q, vmf NL.VM_CONSTS, X.R rax)); #ins e (X.Mov (X.Q, mb (rax, vsize * ix), X.R d)))
      fun valueOf x =
        case Array.sub (constVal, x) of
          SOME k => let val d = newV G in emitI (plain ("const", [], [d], false, fn Env e => loadImm (#ins e, k, #d e d))); d end
        | NONE =>
        case Array.sub (realConst, x) of
          SOME ix =>
            let val d = newV G
            in emitI (plain ("const", [], [d], false, fn env as Env e => tableLoad (env, ix, #d e d))); d end
        | NONE =>
            let val v = var x
            in if clsOf v = G then v
               else case Array.sub (realSrc, x) of
                      SOME g => g
                    | NONE => let val g = newV G in encodeOp (v, g); g end
            end
      fun realOf x =
        case Array.sub (realConst, x) of
          SOME ix =>
            let val d = newV F
            in emitI (plain ("rconst", [], [d], false, fn Env e => #real e (ix, #d e d))); d end
        | NONE =>
            let val v = var x
            in if clsOf v = F then v else let val r = newV F in decodeOp (v, r); r end end
      (* a constant's word as an immediate operand: where it fits a 31-bit
         int, not 32 bits, so that every host the compiler is built with
         makes the same code (R41) *)
      fun immOf x =
        case Array.sub (constVal, x) of
          SOME k => if IntInf.>= (k, ~1073741824) andalso IntInf.<= (k, 1073741823) then SOME (IntInf.toInt k) else NONE
        | NONE => NONE
      datatype field = FV of int | FI of int
      fun fieldOf x = case immOf x of SOME k => FI k | NONE => FV (valueOf x)
      fun fvs fields = List.mapPartial (fn FV v => SOME v | FI _ => NONE) fields
      (* x defined by a value g: x is g, or g decoded *)
      fun defValue (x, g) =
        if isF x then let val v = var x in decodeOp (g, v); Array.update (realSrc, x, SOME g) end
        else setVar (x, g)
      (* x defined by a real f: x is f, or f's value where x is not of class F *)
      fun defReal (x, f) =
        if isF x then setVar (x, f) else let val g = newV G in encodeOp (f, g); setVar (x, g) end
      fun newG () = newV G

      (* ---- the primitives' general path: the C of the VM's table
         (prim_table), its arguments pushed above the frame's slots and what
         is saved, the VM exact; after a raise, the handler's code or the
         interpreter ---- *)
      fun primCall (env as Env e, p, args : field list, d : int option, also : int list) =
        let
          val ins = #ins e val fr = #frame e
          val kr = ref 0
        in
          #safe e {pre = fn k => (kr := k;
                                  ignore (List.foldl (fn (FV a, j) => (ins (X.Mov (X.Q, X.R (#r e a), slotOp (fr + k + j))); j + 1)
                                                       | (FI c, j) => (ins (X.Mov (X.Q, imm c, slotOp (fr + k + j))); j + 1)) 0 args)),
                   pushed = List.length args, helper = "P" ^ Int.toString (#primIx info p), sync = true, also = also,
                   post = fn fsz =>
                     let
                       (* a raise or a result neither value nor raise: in a
                          block the function's primitives share; and in one of
                          its own Runtime.restore's third (PRIM_NEW_WORLD): the
                          VM is the other world, whose frames the interpreter
                          takes up *)
                       val world = p = "rt_restore"
                       val gone = #shared e ((if world then "world " else "prim ") ^ Int.toString fsz, fn () =>
                                    let val raised = #lab e ()
                                    in
                                      ins (X.Alu (X.CMP, X.L, imm 1, X.R rax));
                                      #jcc e (X.Equal, raised);
                                      if world then
                                        let val neither = #lab e ()
                                        in
                                          ins (X.Alu (X.CMP, X.L, imm 2, X.R rax));
                                          #jcc e (X.NotEqual, neither);
                                          if fsz > 0 then ins (X.Alu (X.ADD, X.Q, imm fsz, X.R T.rsp)) else ();
                                          ins (X.Mov (X.L, imm 1, X.R rax));
                                          ins (X.Jmp (X.Ind (#helperOp e "leave")));
                                          #bind e neither
                                        end
                                      else ();
                                      fatalCode (env, 5);
                                      #bind e raised;
                                      (* the handler vm_raise popped: its entry is still there *)
                                      ins (X.Mov (X.Q, vmf NL.VM_HP, X.R rax));
                                      ins (X.Imul3 (X.Q, int NL.HANDLER_SIZE, X.R rax, rax));
                                      ins (X.Alu (X.ADD, X.Q, vmf NL.VM_HANDLERS, X.R rax));
                                      ins (X.Mov (X.Q, mb (rax, NL.HANDLER_NATIVE), X.R rax));
                                      toHandler (env, fsz)
                                    end)
                     in
                       ins (X.Test (X.L, X.R rax, X.R rax));
                       #jcc e (X.NotEqual, gone);
                       (* a callback's instructions, as tier 2 takes them (emit.c, emit_PRIM) *)
                       if p = "foreign" orelse p = "address_call" then ins (X.Mov (X.Q, vmf NL.VM_INSTRUCTIONS, X.R T.count)) else ();
                       (* the result where the first argument was *)
                       ins (X.Mov (X.Q, slotOp (fr + !kr), X.R r11))
                     end};
          case d of SOME d => movRR (ins, r11, #d e d) | NONE => ()
        end
      fun generic (x, p, vs) =
        let val args = List.map fieldOf vs val g = newG ()
        in emitI (plain ("prim " ^ p, fvs args, [g], true, fn env => primCall (env, p, args, SOME g, [])));
           defValue (x, g)
        end
      (* an inline fast path with the general path as its slow one: fast
         (env, slowLabel); undo, what the slow path does first, to make the
         operands again where the result has overwritten one (an operation
         not early: its result may share an operand's register) *)
      fun withSlowU (name, p, args : field list, d, early, fast, undo) =
        emitI (plain (name, fvs args, [d], early, fn env as Env e =>
          let
            val back = #lab e ()
            val sl = #slow e (fn () => (undo env; primCall (env, p, args, SOME d, fvs args); #jmp e back))
          in fast (env, sl); #bind e back end))
      fun withSlow (name, p, args, d, early, fast) = withSlowU (name, p, args, d, early, fast, fn _ => ())
      fun constArg v = Array.sub (consts, v)
      (* a constant shift's count, any past 64 as 64, which every shift
         below takes as shifting every bit out (and which an int holds) *)
      fun shiftBy k = if IntInf.> (k, 64) then 64 else IntInf.toInt k

      (* ---- allocation: an object of kind, contag and fields (each a G
         vreg, or an immediate) ---- *)
      fun alloc (x, kind, contag, fields : field list) =
        let
          val n = List.length fields
          val fvs = fvs fields
          val d = newG ()
          val () = polled ()
        in
          emitI (memOk (plain ("alloc", fvs, [d], true, fn env as Env e =>
            let
              val ins = #ins e val dr = #d e d
              val back = #lab e ()
              val sl = #slow e (fn () =>
                         (NS.allocUndo (#seq e (), kind, n);
                          (* the allocation's limit is a poll (D30 B):
                             nat_h_allocp takes an interrupt that made it 0
                             before it makes the object, as a jump back
                             takes it, and then says where to go on, an odd
                             word, in the object's place *)
                          #safe e {pre = fn _ => (ins (X.Mov (X.L, imm kind, X.R (cArg 1))); ins (X.Mov (X.L, imm contag, X.R (cArg 2)));
                                                  ins (X.Mov (X.L, imm n, X.R (cArg 3)))),
                                   pushed = 0, helper = "allocp", sync = true, also = fvs,
                                   post = fn fsz => let val gone = pollGoneTwice (env, fsz)
                                                    in ins (X.Test (X.B, imm 1, X.R rax)); #jcc e (X.NotEqual, gone) end};
                          movRR (ins, rax, dr);
                          (* the header written as the fast path writes it *)
                          #jmp e back))
              val a = #seq e ()
            in
              NS.alloc (a, kind, contag, n, dr, sl);
              #bind e back;
              ignore (List.foldl (fn (FV v, i) =>
                                       ((case #opnd e v of
                                           X.R r => NS.storeField (#seq e (), dr, i, r)
                                         | m => (ins (X.Mov (X.Q, m, X.R rax)); NS.storeField (#seq e (), dr, i, rax)));
                                        i + 1)
                                   | (FI k, i) => (NativeAsm.st64i (#seq e (), dr, NL.OBJ_FIELDS + vsize * i, k); i + 1))
                                 0 fields)
            end), fvs));
          defValue (x, d)
        end

      (* a store into field i of an object: while the low-pause collector
         marks, the store in C (nat_h_store); else the store and the
         generational barrier where v may be a pointer *)
      fun storeField (oG, i, vG, vImm) =
        let val t = newG ()
        in
          emitI (op' {name = "store", uses = [oG, vG], defs = [], temps = if vImm then [] else [t], early = false,
                      clobAll = false, targets = [], exit = false, emit = fn Env e =>
            let
              val ins = #ins e val ob = #r e oG val v = #r e vG
              val back = #lab e ()
              val sl = #slow e (fn () =>
                         (#safe e {pre = fn _ => (parMoves ([(cArg 1, ob), (cArg 3, v)], fn (s, d) => movRR (ins, s, d), rax);
                                                  ins (X.Mov (X.Q, imm i, X.R (cArg 2)))),
                                   pushed = 0, helper = "store", sync = false, also = [], post = fn _ => ()};
                          #jmp e back))
            in
              NS.needUnmarked (#seq e (), sl);
              if vImm then NS.storeField (#seq e (), ob, i, v)
              else NS.setField (#seq e (), ob, i, v, rax, r11, #d e t);
              #bind e back
            end})
        end

      (* ---- the comparisons ---- *)
      (* an int comparison's operands: a register and a register or an immediate, and its condition *)
      fun cmpOps (c, a0, b0) =
        case (immOf b0, immOf a0) of
          (SOME k, _) => (valueOf a0, FI k, c)
        | (NONE, SOME k) => (valueOf b0, FI k, swapCond c)
        | _ => let val a = valueOf a0 in (a, FV (valueOf b0), c) end
      fun cmpCode (Env e, a, bf) =
        case bf of
          FI k => #ins e (X.Alu (X.CMP, X.Q, imm k, X.R (#r e a)))
        | FV b => #ins e (X.Alu (X.CMP, X.Q, X.R (#r e b), X.R (#r e a)))
      fun boolOf (ins, c, dr) =
        (ins (X.Setcc (c, X.R rax)); ins (X.Movzx (X.B, X.Q, X.R rax, rax)); retag (ins, rax, dr))
      fun cmpValue (x, c0, a0, b0) =
        let val (a, bf, c) = cmpOps (c0, a0, b0) val d = newG ()
        in
          emitI (plain ("cmp", a :: fvs [bf], [d], true, fn env as Env e => (cmpCode (env, a, bf); boolOf (#ins e, c, #d e d))));
          setVar (x, d)
        end
      fun realCmpValue (x, p, a, b) =
        let val d = newG () val (u, w, c) = realCmpOperands (p, a, b)
        in
          emitI (plain ("rcmp", [a, b], [d], true, fn Env e =>
            let val ins = #ins e val dr = #d e d
            in
              ins (X.Sse (X.UCOMISD, X.X (#r e w), #r e u));
              ins (X.Setcc (c, X.R rax));
              if p = "real_eq" then (ins (X.Setcc (X.NoParity, X.R r11)); ins (X.Alu (X.AND, X.B, X.R r11, X.R rax))) else ();
              ins (X.Movzx (X.B, X.Q, X.R rax, rax));
              retag (ins, rax, dr)
            end));
          setVar (x, d)
        end
      fun realArith (x, sse, a, b) =
        let val d = newV F
        in
          (* d may share a's register (the operation in place) or b's: then
             the commutative ones swap their operands, the others go through
             xmm0 *)
          emitI (plain ("rarith", [a, b], [d], false, fn Env e =>
            let
              val ins = #ins e val dr = #d e d val ra = #r e a val rb = #r e b
              val commutes = sse = X.ADDSD orelse sse = X.MULSD
            in
              if dr <> rb orelse ra = rb then (movFF (ins, ra, dr); ins (X.Sse (sse, X.X rb, dr)))
              else if commutes then ins (X.Sse (sse, X.X ra, dr))
              else (movFF (ins, ra, 0); ins (X.Sse (sse, X.X rb, 0)); movFF (ins, 0, dr))
            end));
          defReal (x, d)
        end
      fun realMask (x, a, bits : IntInf.int, sse) =
        let val d = newV F
        in
          emitI (plain ("rmask", [a], [d], true, fn Env e =>
            let val ins = #ins e val dr = #d e d
            in movFF (ins, #r e a, dr); ins (X.MovAbs (bits, rax)); ins (X.MovQ (X.R rax, X.X 0)); ins (X.Sse (sse, X.X 0, dr))
            end));
          defReal (x, d)
        end

      (* ---- an element, a length, a byte ---- *)
      (* the index's payload into rax, checked against the object's length *)
      fun indexCheck (Env e, ar, ir, sl) =
        let val a = #seq e ()
        in movRR (#ins e, ir, rax); NS.untagInt (a, rax); NS.checkIndex (a, ar, rax, r11, sl) end
      fun element (x, p, vs) =
        case vs of
          [a0, i0] =>
            let val a = valueOf a0 val i = valueOf i0 val d = newG ()
            in withSlow (p, p, [FV a, FV i], d, false, fn (env as Env e, sl) =>
                 (indexCheck (env, #r e a, #r e i, sl); NS.loadElement (#seq e (), #d e d, #r e a, rax)));
               defValue (x, d)
            end
        | _ => unsup "element"
      (* a length: a string's escape (a length past 32 bits) the primitive's *)
      fun len (x, p, vs) =
        case vs of
          [a0] =>
            let val a = valueOf a0 val d = newG ()
                val bytes = p = "string_size" orelse p = "bytes_length"
            in
              if bytes then
                withSlow (p, p, [FV a], d, false, fn (Env e, sl) =>
                  (NS.loadLen (#seq e (), rax, #r e a);
                   #ins e (X.Alu (X.CMP, X.L, imm ~1, X.R rax)); #jcc e (X.Equal, sl);
                   retag (#ins e, rax, #d e d)))
              else
                emitI (plain ("length", [a], [d], false, fn Env e =>
                  (NS.loadLen (#seq e (), rax, #r e a); retag (#ins e, rax, #d e d))));
              setVar (x, d)
            end
        | _ => unsup "length"
      fun byteAt (x, p, vs) =
        case vs of
          [a0, i0] =>
            let val a = valueOf a0 val i = valueOf i0 val d = newG ()
            in withSlow (p, p, [FV a, FV i], d, false, fn (env as Env e, sl) =>
                 (indexCheck (env, #r e a, #r e i, sl);
                  movRR (#ins e, #r e a, r11);
                  NS.stringByte (#seq e (), rax, r11, rax);
                  retag (#ins e, rax, #d e d)));
               setVar (x, d)
            end
        | _ => unsup "byteAt"

      fun prim (x, p, vs) =
        let
          fun g1 () = case vs of [a] => valueOf a | _ => unsup p
          fun g2 () = case vs of [a, b] => (valueOf a, valueOf b) | _ => unsup p
          fun f2 () = case vs of [a, b] => (realOf a, realOf b) | _ => unsup p
          fun same a = setVar (x, a)
          fun simple (name, early, args, code) =
            let val d = newG ()
            in emitI (plain (name, args, [d], early, fn env => code (env, d))); setVar (x, d) end
          (* a word operation of NativeSequences, in place: x the result's
             register, a copy of the first operand; a slow path no sequence
             of this build takes (an unbound label: the function is refused
             should one jump to it) *)
          fun wordOp (name, op2, commutes, clobbersY) =
            let val (a, b) = g2 ()
            in simple (name, clobbersY, [a, b], fn (Env e, d) =>
                 let val ins = #ins e val dr = #d e d val ra = #r e a val rb = #r e b val none = #lab e ()
                 in
                   if clobbersY then (movRR (ins, rb, r11); movRR (ins, ra, dr); op2 (#seq e (), dr, r11, none))
                   else if dr = rb andalso dr <> ra then
                     (if commutes then op2 (#seq e (), dr, ra, none)
                      else (movRR (ins, ra, r11); op2 (#seq e (), r11, rb, none); movRR (ins, r11, dr)))
                   else if ra = rb then (movRR (ins, ra, r11); movRR (ins, ra, dr); op2 (#seq e (), dr, r11, none))
                   else (movRR (ins, ra, dr); op2 (#seq e (), dr, rb, none))
                 end)
            end
          fun w64logic (aop, retagged) =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (Env e, sl) =>
                 let val ins = #ins e val dr = #d e d val ra = #r e a val rb = #r e b
                 in movRR (ins, ra, rax); ins (X.Alu (X.AND, X.Q, X.R rb, X.R rax));
                    ins (X.Test (X.B, imm 1, X.R rax)); #jcc e (X.Equal, sl);
                    movRR (ins, ra, dr); ins (X.Alu (aop, X.Q, X.R rb, X.R dr));
                    if retagged then ins (X.Alu (X.OR, X.Q, imm 1, X.R dr)) else ()
                 end);
               setVar (x, d)
            end
          (* a Word shift by a count in a register: the count into cl through
             rax (rcx kept in rax across the shift, so that any of the operands
             or the result may live in rcx), the value in r11; 63 and more give 0 *)
          fun wshiftVar left =
            let val (a, b) = g2 ()
            in simple (p, true, [a, b], fn (Env e, d) =>
                 let val ins = #ins e val dr = #d e d val big = #lab e () val done = #lab e ()
                 in movRR (ins, #r e b, rax); ins (X.Shift (X.SHR, X.Q, X.Count 1, X.R rax));
                    ins (X.Alu (X.CMP, X.Q, imm 63, X.R rax)); #jcc e (X.AboveEq, big);
                    movRR (ins, #r e a, r11);
                    if left then ins (X.Alu (X.SUB, X.Q, imm 1, X.R r11)) else ();
                    ins (X.Xchg (X.Q, X.R rcx, X.R rax));
                    ins (X.Shift (if left then X.SHL else X.SHR, X.Q, X.CL, X.R r11));
                    ins (X.Xchg (X.Q, X.R rcx, X.R rax));
                    ins (X.Alu (X.OR, X.Q, imm 1, X.R r11));
                    movRR (ins, r11, dr); #jmp e done;
                    #bind e big; ins (X.Mov (X.Q, imm 1, X.R dr));
                    #bind e done
                 end)
            end
          (* SML's div and mod (to minus infinity) by idiv: rdx kept
             (keepRdx) across it; a divisor of 0 (Div) or -1 (Overflow at
             the least int) the primitive's *)
          fun idivmod isDiv =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (Env e, sl) =>
                 let val ins = #ins e val dr = #d e d val ok = #lab e ()
                 in movRR (ins, #r e b, r11); ins (X.Shift (X.SAR, X.Q, X.Count 1, X.R r11));
                    ins (X.Alu (X.CMP, X.Q, imm 0, X.R r11)); #jcc e (X.Equal, sl);
                    ins (X.Alu (X.CMP, X.Q, imm ~1, X.R r11)); #jcc e (X.Equal, sl);
                    movRR (ins, #r e a, rax); ins (X.Shift (X.SAR, X.Q, X.Count 1, X.R rax));
                    keepRdx ins; ins X.Cqo; ins (X.Un (X.IDIV, X.Q, X.R r11));
                    ins (X.Test (X.Q, X.R rdx, X.R rdx)); #jcc e (X.Equal, ok);
                    if isDiv then
                      (ins (X.Alu (X.XOR, X.Q, X.R r11, X.R rdx)); #jcc e (X.NoSign, ok);
                       ins (X.Alu (X.SUB, X.Q, imm 1, X.R rax));
                       #bind e ok; giveRdx ins)
                    else
                      (ins (X.Mov (X.Q, X.R rdx, X.R rax)); ins (X.Alu (X.XOR, X.Q, X.R r11, X.R rax));
                       #jcc e (X.NoSign, ok); ins (X.Alu (X.ADD, X.Q, X.R r11, X.R rdx));
                       #bind e ok; ins (X.Mov (X.Q, X.R rdx, X.R rax)); giveRdx ins);
                    retag (ins, rax, dr)
                 end);
               setVar (x, d)
            end
          (* = in line where it is decided without a walk: the same word
             (equal); for poly_eq an immediate and another word (unequal: a
             value of an equality type is an immediate or a pointer by its value
             alone), for string_eq two lengths that differ (unequal), the same
             short of the escape's the bytes compared; else the primitive *)
          fun eqFast poly =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (Env e, sl) =>
                 let val ins = #ins e val dr = #d e d val ra = #r e a val rb = #r e b
                     val yes = #lab e () val done = #lab e ()
                 in ins (X.Alu (X.CMP, X.Q, X.R rb, X.R ra)); #jcc e (X.Equal, yes);
                    if poly then
                      (movRR (ins, ra, rax); ins (X.Alu (X.OR, X.Q, X.R rb, X.R rax));
                       ins (X.Test (X.B, imm 1, X.R rax)); #jcc e (X.Equal, sl))
                    else
                      let val lp = #lab e () val no = #lab e ()
                      in ins (X.Mov (X.L, mb (ra, NL.OBJ_LEN), X.R rax)); ins (X.Alu (X.CMP, X.L, mb (rb, NL.OBJ_LEN), X.R rax));
                         #jcc e (X.NotEqual, no);
                         ins (X.Alu (X.CMP, X.L, imm ~1, X.R rax)); #jcc e (X.Equal, sl);
                         ins (X.Alu (X.XOR, X.L, X.R r11, X.R r11));
                         #bind e lp; ins (X.Alu (X.CMP, X.Q, X.R rax, X.R r11)); #jcc e (X.AboveEq, yes);
                         ins (X.Movzx (X.B, X.L, mbi (ra, r11, 1, NL.OBJ_FIELDS), dr));
                         ins (X.Alu (X.CMP, X.B, mbi (rb, r11, 1, NL.OBJ_FIELDS), X.R dr)); #jcc e (X.NotEqual, no);
                         ins (X.Alu (X.ADD, X.Q, imm 1, X.R r11)); #jmp e lp;
                         #bind e no
                      end;
                    ins (X.Mov (X.Q, imm 1, X.R dr)); #jmp e done;
                    #bind e yes; ins (X.Mov (X.Q, imm 3, X.R dr));
                    #bind e done
                 end);
               setVar (x, d)
            end
          fun w64shift left =
            case (vs, case vs of [_, b0] => constArg b0 | _ => NONE) of
              ([a0, b0], SOME k) =>
                let val a = valueOf a0 val k = shiftBy k val d = newG ()
                in withSlow (p, p, [FV a, fieldOf b0], d, true, fn (Env e, sl) =>
                     let val ins = #ins e val dr = #d e d val ra = #r e a
                     in ins (X.Test (X.B, imm 1, X.R ra)); #jcc e (X.Equal, sl);
                        if left then
                          if k >= 64 then ins (X.Mov (X.Q, imm 1, X.R dr))
                          else (movRR (ins, ra, dr); ins (X.Shift (X.SHR, X.Q, X.Count 1, X.R dr));
                                if k > 0 then ins (X.Shift (X.SHL, X.Q, X.Count k, X.R dr)) else ();
                                ins (X.Test (X.Q, X.R dr, X.R dr)); #jcc e (X.Sign, sl); retag (ins, dr, dr))
                        else if k >= 63 then ins (X.Mov (X.Q, imm 1, X.R dr))
                        else (movRR (ins, ra, dr); ins (X.Shift (X.SHR, X.Q, X.Count (k + 1), X.R dr)); retag (ins, dr, dr))
                     end);
                   setVar (x, d)
                end
            | _ => generic (x, p, vs)
          fun wshiftConst left =
            case (vs, case vs of [_, b0] => constArg b0 | _ => NONE) of
              ([a0, _], SOME k) =>
                let val a = valueOf a0 val k = shiftBy k
                in simple (p, true, [a], fn (Env e, d) =>
                     let val ins = #ins e val dr = #d e d
                     in if k >= 63 then ins (X.Mov (X.Q, imm 1, X.R dr))
                        else (movRR (ins, #r e a, dr);
                              if left then ins (X.Alu (X.SUB, X.Q, imm 1, X.R dr)) else ();
                              if k > 0 then ins (X.Shift (if left then X.SHL else X.SHR, X.Q, X.Count k, X.R dr)) else ();
                              ins (X.Alu (X.OR, X.Q, imm 1, X.R dr)))
                     end)
                end
            | _ => wshiftVar left
          (* one operand, in place: a check of NativeSequences', the result the operand *)
          fun checked (name, chk) =
            let val a = g1 () val d = newG ()
            in withSlow (name, p, [FV a], d, false, fn (Env e, sl) => (chk (#seq e (), #r e a, sl); movRR (#ins e, #r e a, #d e d)));
               setVar (x, d)
            end
          (* the flags of a comparison as an order (LESS, EQUAL, GREATER: the
             words 1, 3, 5) from its conditions ge (EQUAL or GREATER) and gt *)
          fun orderOf (ins, ge, gt, dr) =
            (ins (X.Setcc (ge, X.R rax)); ins (X.Setcc (gt, X.R r11));
             ins (X.Movzx (X.B, X.Q, X.R rax, rax)); ins (X.Movzx (X.B, X.Q, X.R r11, r11));
             ins (X.Alu (X.ADD, X.Q, X.R r11, X.R rax)); retag (ins, rax, dr))
          (* the order of two ints, chars or words by their words, which the tag keeps *)
          fun order (ge, gt) =
            case vs of
              [a0, b0] =>
                let val a = valueOf a0 val bf = case immOf b0 of SOME k => FI k | NONE => FV (valueOf b0)
                in simple (p, false, a :: fvs [bf], fn (env as Env e, d) => (cmpCode (env, a, bf); orderOf (#ins e, ge, gt, #d e d)))
                end
            | _ => unsup p
          (* to sl unless both words in ra and rb are immediates (IntInf.int's small case) *)
          fun bothImm (Env e, ra, rb, sl) =
            (movRR (#ins e, ra, rax); #ins e (X.Alu (X.AND, X.Q, X.R rb, X.R rax));
             #ins e (X.Test (X.B, imm 1, X.R rax)); #jcc e (X.Equal, sl))
          (* IntInf.int's comparisons and order where both are immediates: an int's; else the primitive *)
          fun intinfCmp (c, isOrder) =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, false, fn (env as Env e, sl) =>
                 let val ins = #ins e val ra = #r e a val rb = #r e b val dr = #d e d
                 in bothImm (env, ra, rb, sl); ins (X.Alu (X.CMP, X.Q, X.R rb, X.R ra));
                    if isOrder then orderOf (ins, X.GreaterEq, X.Greater, dr) else boolOf (ins, c, dr)
                 end);
               setVar (x, d)
            end
          (* IntInf.int's arithmetic where both are immediates and the
             result one too, as an int's (tier 2's, emit.c); else the primitive *)
          fun intinfArith code =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                 (bothImm (env, #r e a, #r e b, sl); code (env, #r e a, #r e b, #d e d, sl)));
               setVar (x, d)
            end
          (* SML's quot and rem (to zero) by idiv, as idivmod; the divisors 0
             and -1 the primitive's *)
          fun iquotrem (isQuot, imms) =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                 let val ins = #ins e val dr = #d e d
                 in if imms then bothImm (env, #r e a, #r e b, sl) else ();
                    movRR (ins, #r e b, r11); ins (X.Shift (X.SAR, X.Q, X.Count 1, X.R r11));
                    ins (X.Alu (X.CMP, X.Q, imm 0, X.R r11)); #jcc e (X.Equal, sl);
                    ins (X.Alu (X.CMP, X.Q, imm ~1, X.R r11)); #jcc e (X.Equal, sl);
                    movRR (ins, #r e a, rax); ins (X.Shift (X.SAR, X.Q, X.Count 1, X.R rax));
                    keepRdx ins; ins X.Cqo; ins (X.Un (X.IDIV, X.Q, X.R r11));
                    if isQuot then () else ins (X.Mov (X.Q, X.R rdx, X.R rax));
                    giveRdx ins;
                    retag (ins, rax, dr)
                 end);
               setVar (x, d)
            end
          (* a word's div and mod, unsigned; a divisor of 0 the primitive's *)
          fun udivmod isDiv =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (Env e, sl) =>
                 let val ins = #ins e val dr = #d e d
                 in movRR (ins, #r e b, r11); ins (X.Shift (X.SHR, X.Q, X.Count 1, X.R r11)); #jcc e (X.Equal, sl);
                    movRR (ins, #r e a, rax); ins (X.Shift (X.SHR, X.Q, X.Count 1, X.R rax));
                    keepRdx ins; ins (X.Alu (X.XOR, X.L, X.R rdx, X.R rdx)); ins (X.Un (X.DIV, X.Q, X.R r11));
                    if isDiv then () else ins (X.Mov (X.Q, X.R rdx, X.R rax));
                    giveRdx ins;
                    retag (ins, rax, dr)
                 end);
               setVar (x, d)
            end
          (* ---- Int64.int and Word64.word: an immediate (the payload, 63
             bits), or a box of the 64 bits ---- *)
          (* d := the 64 bits of the number whose word is in r *)
          fun bits64 (Env e, signed, r, d) =
            let val ins = #ins e val box = #lab e () val done = #lab e ()
            in ins (X.Test (X.B, imm 1, X.R r)); #jcc e (X.Equal, box);
               movRR (ins, r, d); ins (X.Shift (if signed then X.SAR else X.SHR, X.Q, X.Count 1, X.R d)); #jmp e done;
               #bind e box; ins (X.Mov (X.Q, mb (r, NL.OBJ_FIELDS), X.R d));
               #bind e done
            end
          (* dr := the word of the 64 bits in rax, an immediate; to sl where they need a box (the primitive makes it) *)
          fun word64 (Env e, signed, dr, sl) =
            let val ins = #ins e
            in if signed then (movRR (ins, rax, r11); ins (X.Alu (X.ADD, X.Q, X.R rax, X.R r11)); #jcc e (X.Ov, sl);
                               ins (X.Lea (X.Q, memb (r11, 1), dr)))
               else (ins (X.Test (X.Q, X.R rax, X.R rax)); #jcc e (X.Sign, sl); retag (ins, rax, dr))
            end
          (* an operation on two such numbers: their bits in rax and r11,
             code on them (to sl where it overflows) leaving the result's in
             rax; or, with cond, a comparison, or an order where ord *)
          fun num64 (signed, code) =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                 (bits64 (env, signed, #r e b, r11); bits64 (env, signed, #r e a, rax);
                  code (env, sl); word64 (env, signed, #d e d, sl)));
               setVar (x, d)
            end
          fun num64Cmp (signed, c, isOrder) =
            let val (a, b) = g2 ()
            in simple (p, true, [a, b], fn (env as Env e, d) =>
                 let val ins = #ins e val t = #d e d
                 in (* the bits of b in d for the while: early, it is no operand's register *)
                    bits64 (env, signed, #r e b, t); bits64 (env, signed, #r e a, rax);
                    ins (X.Alu (X.CMP, X.Q, X.R t, X.R rax));
                    if isOrder then (if signed then orderOf (ins, X.GreaterEq, X.Greater, t) else orderOf (ins, X.AboveEq, X.Above, t))
                    else boolOf (ins, c, t)
                 end)
            end
          (* the same 64 bits, read as the other type *)
          fun reread (from, to) =
            let val a = g1 () val d = newG ()
            in withSlow (p, p, [FV a], d, true, fn (env as Env e, sl) =>
                 (bits64 (env, from, #r e a, rax); word64 (env, to, #d e d, sl)));
               setVar (x, d)
            end
          fun num64One (signed, code) =
            let val a = g1 () val d = newG ()
            in withSlow (p, p, [FV a], d, true, fn (env as Env e, sl) =>
                 (bits64 (env, signed, #r e a, rax); code (env, sl); word64 (env, signed, #d e d, sl)));
               setVar (x, d)
            end
          (* the order of two strings: their bytes, eight at a time while
             they agree, then one at a time, unsigned, as memcmp; where one
             is a prefix of the other the shorter first; a length of the
             escape (past 32 bits) the primitive's. The result a bool
             from cond, or an order *)
          fun strOrder (cond, isOrder) =
            let val (a, b) = g2 () val d = newG () val t1 = newG () val t2 = newG () val t3 = newG ()
            in
              emitI (op' {name = p, uses = [a, b], defs = [d], temps = [t1, t2, t3], early = false, clobAll = false,
                          targets = [], exit = false, emit = fn env as Env e =>
                let
                  val ins = #ins e val ra = #r e a val rb = #r e b val dr = #d e d
                  val n = #d e t1 val i = #d e t2 val c = #d e t3
                  val back = #lab e ()
                  val sl = #slow e (fn () => (primCall (env, p, [FV a, FV b], SOME d, [a, b]); #jmp e back))
                  val words = #lab e () val bytes = #lab e () val lengths = #lab e () val done = #lab e ()
                in
                  ins (X.Mov (X.L, mb (ra, NL.OBJ_LEN), X.R rax));
                  ins (X.Mov (X.L, mb (rb, NL.OBJ_LEN), X.R r11));
                  ins (X.Alu (X.CMP, X.L, imm ~1, X.R rax)); #jcc e (X.Equal, sl);
                  ins (X.Alu (X.CMP, X.L, imm ~1, X.R r11)); #jcc e (X.Equal, sl);
                  movRR (ins, rax, n);
                  ins (X.Alu (X.CMP, X.Q, X.R r11, X.R rax));
                  ins (X.Cmov (X.Above, X.Q, X.R r11, n));
                  ins (X.Alu (X.XOR, X.L, X.R i, X.R i));
                  #bind e words;
                  ins (X.Lea (X.Q, memb (i, 8), c)); ins (X.Alu (X.CMP, X.Q, X.R n, X.R c)); #jcc e (X.Above, bytes);
                  ins (X.Mov (X.Q, mbi (ra, i, 1, NL.OBJ_FIELDS), X.R c));
                  ins (X.Alu (X.CMP, X.Q, mbi (rb, i, 1, NL.OBJ_FIELDS), X.R c)); #jcc e (X.NotEqual, bytes);
                  ins (X.Alu (X.ADD, X.Q, imm 8, X.R i)); #jmp e words;
                  #bind e bytes;
                  ins (X.Alu (X.CMP, X.Q, X.R n, X.R i)); #jcc e (X.AboveEq, lengths);
                  ins (X.Movzx (X.B, X.L, mbi (ra, i, 1, NL.OBJ_FIELDS), c));
                  ins (X.Alu (X.CMP, X.B, mbi (rb, i, 1, NL.OBJ_FIELDS), X.R c)); #jcc e (X.NotEqual, done);
                  ins (X.Alu (X.ADD, X.Q, imm 1, X.R i)); #jmp e bytes;
                  #bind e lengths;
                  ins (X.Alu (X.CMP, X.Q, X.R r11, X.R rax));
                  #bind e done;
                  if isOrder then orderOf (ins, X.AboveEq, X.Above, dr) else boolOf (ins, cond, dr);
                  #bind e back
                end});
              setVar (x, d)
            end
          (* a function of the C library on reals, which is all the
             primitive does (prims.c), called with its arguments in xmm0 and
             xmm1, nothing synced (tier 2's ms_call_pure) *)
          fun libm name =
            let
              val args = List.map realOf vs
              val d = newV F
            in
              emitI (plain (p, args, [d], false, fn Env e =>
                #safe e {pre = fn _ => (case args of
                                          [a] => movFF (#ins e, #r e a, 0)
                                        | [a, b] => (movFF (#ins e, #r e a, 0); movFF (#ins e, #r e b, 1))
                                        | _ => unsup p),
                         pushed = 0, helper = name, sync = false, also = [], post = fn _ => movFF (#ins e, 0, #d e d)}));
              defReal (x, d)
            end
          (* a real truncated, or its floor or ceiling, as an int: the
             truncation is one conversion, the floor one less where it is
             above the real, the ceiling one more where it is below; what 63
             bits do not hold (a NaN and an infinity among it) the
             primitive's, which raises *)
          fun realToInt mode =
            case vs of
              [a0] =>
                let val a = realOf a0 val d = newG () val t = newG ()
                in
                  emitI (op' {name = p, uses = [a], defs = [d], temps = [t], early = true, clobAll = false, targets = [],
                              exit = false, emit = fn env as Env e =>
                    let
                      val ins = #ins e val fa = #r e a val dr = #d e d
                      val back = #lab e ()
                      val sl = #slow e (fn () => (encodeIn (env, fa, #d e t, []); primCall (env, p, [FV t], SOME d, []); #jmp e back))
                      val whole = #lab e ()
                    in
                      ins (X.Cvttsd2si (X.Q, X.X fa, rax));
                      if mode = 0 then ()
                      else (ins (X.Sse (X.XORPD, X.X 0, 0)); ins (X.Cvtsi2sd (X.Q, X.R rax, 0));
                            if mode < 0 then (ins (X.Sse (X.UCOMISD, X.X 0, fa)); #jcc e (X.AboveEq, whole);
                                              ins (X.Alu (X.SUB, X.Q, imm 1, X.R rax)))
                            else (ins (X.Sse (X.UCOMISD, X.X fa, 0)); #jcc e (X.AboveEq, whole);
                                  ins (X.Alu (X.ADD, X.Q, imm 1, X.R rax)));
                            #bind e whole);
                      movRR (ins, rax, r11); ins (X.Alu (X.ADD, X.Q, X.R rax, X.R r11)); #jcc e (X.Ov, sl);
                      ins (X.Lea (X.Q, memb (r11, 1), dr));
                      #bind e back
                    end});
                  setVar (x, d)
                end
            | _ => unsup p
        in
          case (p, intCmp p) of
            (_, SOME c) => (case vs of [a0, b0] => cmpValue (x, c, a0, b0) | _ => unsup p)
          | _ =>
          if realCmp p then let val (a, b) = f2 () in realCmpValue (x, p, a, b) end
          else
          case p of
            "int_add" =>
              (case List.map fieldOf vs of
                 [FV a, FV b] =>
                   let val d = newG ()
                   in (* NativeSequences.intAdd in place: the result's register is
                         an operand's, or a copy of the first; the slow path makes the
                         operand again *)
                      emitI (plain ("int_add", [a, b], [d], false, fn env as Env e =>
                        let
                          val ins = #ins e val ra = #r e a val rb = #r e b val dr = #d e d
                          val back = #lab e ()
                          val (y, undo) =
                            if ra = rb then (movRR (ins, ra, r11); movRR (ins, ra, dr); (r11, fn () => movRR (ins, r11, dr)))
                            else if dr = ra then (rb, fn () => (ins (X.Alu (X.SUB, X.Q, X.R rb, X.R dr)); ins (X.Lea (X.Q, memb (dr, 1), dr))))
                            else if dr = rb then (ra, fn () => (ins (X.Alu (X.SUB, X.Q, X.R ra, X.R dr)); ins (X.Lea (X.Q, memb (dr, 1), dr))))
                            else (movRR (ins, ra, dr); (rb, fn () => ()))
                          val sl = #slow e (fn () => (undo (); primCall (env, p, [FV a, FV b], SOME d, [a, b]); #jmp e back))
                        in NS.intAdd (#seq e (), dr, y, sl); #bind e back end));
                      setVar (x, d)
                   end
               | [fa, fb] =>
                   let
                     val d = newG ()
                     val (a, k) = case (fa, fb) of (FV a, FI k) => (a, k) | (FI k, FV a) => (a, k) | _ => unsup "int_add of constants"
                   in (* an addition of a constant in place, by hand: no sequence of
                         the macro-assembler takes an immediate *)
                      withSlowU ("int_add", p, [fa, fb], d, false, fn (Env e, sl) =>
                        let val ins = #ins e val dr = #d e d
                        in movRR (ins, #r e a, dr); ins (X.Alu (X.ADD, X.Q, imm (k - 1), X.R dr)); #jcc e (X.Ov, sl) end,
                        fn Env e => #ins e (X.Alu (X.SUB, X.Q, imm (k - 1), X.R (#d e d))));
                      setVar (x, d)
                   end
               | _ => unsup p)
          | "int_sub" =>
              (case (vs, List.map immOf vs) of
                 ([a0, _], [NONE, SOME k]) =>
                   let val a = valueOf a0 val d = newG ()
                   in withSlowU ("int_sub", p, [FV a, FI k], d, false, fn (Env e, sl) =>
                        let val ins = #ins e val dr = #d e d
                        in movRR (ins, #r e a, dr); ins (X.Alu (X.SUB, X.Q, imm (k - 1), X.R dr)); #jcc e (X.Ov, sl) end,
                        fn Env e => #ins e (X.Alu (X.ADD, X.Q, imm (k - 1), X.R (#d e d))));
                      setVar (x, d)
                   end
               | ([a0, b0], _) =>
                   let val a = valueOf a0 val b = valueOf b0 val d = newG ()
                   in emitI (plain ("int_sub", [a, b], [d], false, fn env as Env e =>
                        let
                          val ins = #ins e val ra = #r e a val rb = #r e b val dr = #d e d
                          val back = #lab e ()
                          val (xr, undo) =
                            if dr = rb then (movRR (ins, ra, r11); (r11, fn () => ()))
                            else if dr = ra then (dr, fn () => ins (X.Alu (X.ADD, X.Q, X.R rb, X.R dr)))
                            else (movRR (ins, ra, dr); (dr, fn () => ()))
                          val sl = #slow e (fn () => (undo (); primCall (env, p, [FV a, FV b], SOME d, [a, b]); #jmp e back))
                        in NS.intSub (#seq e (), xr, rb, sl); movRR (ins, xr, dr); #bind e back end));
                      setVar (x, d)
                   end
               | _ => unsup p)
          | "int_mul" =>
              let val (a, b) = g2 () val d = newG ()
              in withSlow ("int_mul", p, [FV a, FV b], d, true, fn (Env e, sl) =>
                   (movRR (#ins e, #r e b, r11); movRR (#ins e, #r e a, #d e d); NS.intMul (#seq e (), #d e d, r11, sl)));
                 setVar (x, d)
              end
          | "int_neg" =>
              let val a = g1 () val d = newG ()
              in withSlow ("int_neg", p, [FV a], d, false, fn (Env e, sl) =>
                   (movRR (#ins e, #r e a, #d e d); NS.intNeg (#seq e (), #d e d, r11, sl)));
                 setVar (x, d)
              end
          | "word_add" => wordOp (p, NS.wordAdd, true, false)
          | "word_sub" => wordOp (p, NS.wordSub, false, false)
          | "word_mul" => wordOp (p, NS.wordMul, true, true)
          | "word_andb" => wordOp (p, NS.wordAnd, true, false)
          | "word_orb" => wordOp (p, NS.wordOr, true, false)
          | "word_xorb" => wordOp (p, NS.wordXor, true, false)
          | "word_notb" =>
              let val a = g1 ()
              in simple (p, false, [a], fn (Env e, d) => (movRR (#ins e, #r e a, #d e d); NS.wordNot (#seq e (), #d e d, #lab e ())))
              end
          | "word_lsl" => wshiftConst true
          | "word_lsr" => wshiftConst false
          (* Word64 (LargeWord): an immediate below 2^63, a box past it; in line
             the immediates, the boxes and a result past 63 bits the primitive's *)
          | "poly_eq" => eqFast true
          | "string_eq" => eqFast false
          | "int_div" => idivmod true
          | "int_mod" => idivmod false
          | "word64_from_word" => same (g1 ())
          | "word64_to_word" =>
              let val a = g1 () val d = newG ()
              in withSlow (p, p, [FV a], d, true, fn (Env e, sl) =>
                   (#ins e (X.Test (X.B, imm 1, X.R (#r e a))); #jcc e (X.Equal, sl); movRR (#ins e, #r e a, #d e d)));
                 setVar (x, d)
              end
          | "word64_andb" => w64logic (X.AND, false)
          | "word64_orb" => w64logic (X.OR, false)
          | "word64_xorb" => w64logic (X.XOR, true)
          | "word64_lsl" => w64shift true
          | "word64_lsr" => w64shift false
          | "word_from_int" => checked (p, NS.intToWord)
          | "int_to_word" => checked (p, NS.intToWord)
          | "char_ord" => same (g1 ())
          | "char_to_int" => same (g1 ())
          | "word_to_int" => checked (p, NS.wordToInt)
          | "int_to_char" => checked (p, NS.intToChar)
          | "real_add" => let val (a, b) = f2 () in realArith (x, X.ADDSD, a, b) end
          | "real_sub" => let val (a, b) = f2 () in realArith (x, X.SUBSD, a, b) end
          | "real_mul" => let val (a, b) = f2 () in realArith (x, X.MULSD, a, b) end
          | "real_div" => let val (a, b) = f2 () in realArith (x, X.DIVSD, a, b) end
          | "real_neg" => (case vs of [a] => realMask (x, realOf a, IntInf.pow (2, 63), X.XORPD) | _ => unsup p)
          | "real_abs" => (case vs of [a] => realMask (x, realOf a, IntInf.- (IntInf.pow (2, 63), 1), X.ANDPD) | _ => unsup p)
          | "real_sqrt" =>
              (case vs of
                 [a0] => let val a = realOf a0 val d = newV F
                         in emitI (plain ("sqrt", [a], [d], false, fn Env e => #ins e (X.Sse (X.SQRTSD, X.X (#r e a), #d e d))));
                            defReal (x, d)
                         end
               | _ => unsup p)
          | "int_to_real" =>
              let val a = g1 () val d = newV F
              in emitI (plain ("int_to_real", [a], [d], false, fn Env e =>
                   let val ins = #ins e
                   in movRR (ins, #r e a, rax); NS.untagInt (#seq e (), rax);
                      ins (X.Sse (X.XORPD, X.X (#d e d), #d e d));
                      ins (X.Cvtsi2sd (X.Q, X.R rax, #d e d)) end));
                 defReal (x, d)
              end
          | "ref_get" => load (x, g1 (), 0)
          | "ref_set" =>
              (case vs of
                 [r0, v0] => (storeField (valueOf r0, 0, valueOf v0, isImmRep (repOf v0)); Array.update (constVal, x, SOME 1))
               | _ => unsup p)
          | "ref_new" => (case vs of [v0] => alloc (x, NL.K_REF, 0, [fieldOf v0]) | _ => unsup p)
          | "array_sub" => element (x, p, vs)
          | "vector_sub" => element (x, p, vs)
          | "array_length" => len (x, p, vs)
          | "vector_length" => len (x, p, vs)
          | "string_size" => len (x, p, vs)
          | "bytes_length" => len (x, p, vs)
          | "string_sub" => byteAt (x, p, vs)
          | "bytes_sub" => byteAt (x, p, vs)
          | "int_order" => order (X.GreaterEq, X.Greater)
          | "char_order" => order (X.GreaterEq, X.Greater)
          | "word_order" => order (X.AboveEq, X.Above)
          | "string_order" => strOrder (X.Equal, true)
          | "string_lt" => strOrder (X.Below, false)
          | "string_le" => strOrder (X.BelowEq, false)
          | "string_gt" => strOrder (X.Above, false)
          | "string_ge" => strOrder (X.AboveEq, false)
          | "int_quot" => iquotrem (true, false)
          | "int_rem" => iquotrem (false, false)
          | "word_div" => udivmod true
          | "word_mod" => udivmod false
          | "intinf_lt" => intinfCmp (X.Less, false)
          | "intinf_le" => intinfCmp (X.LessEq, false)
          | "intinf_gt" => intinfCmp (X.Greater, false)
          | "intinf_ge" => intinfCmp (X.GreaterEq, false)
          | "intinf_order" => intinfCmp (X.Equal, true)
          | "intinf_add" =>
              intinfArith (fn (Env e, ra, rb, dr, sl) =>
                (movRR (#ins e, ra, dr); #ins e (X.Alu (X.SUB, X.Q, imm 1, X.R dr));
                 #ins e (X.Alu (X.ADD, X.Q, X.R rb, X.R dr)); #jcc e (X.Ov, sl)))
          | "intinf_sub" =>
              intinfArith (fn (Env e, ra, rb, dr, sl) =>
                (movRR (#ins e, ra, dr); #ins e (X.Alu (X.SUB, X.Q, X.R rb, X.R dr)); #jcc e (X.Ov, sl);
                 #ins e (X.Alu (X.OR, X.Q, imm 1, X.R dr))))
          | "intinf_mul" =>
              intinfArith (fn (Env e, ra, rb, dr, sl) =>
                (movRR (#ins e, ra, rax); #ins e (X.Shift (X.SAR, X.Q, X.Count 1, X.R rax));
                 movRR (#ins e, rb, dr); #ins e (X.Alu (X.SUB, X.Q, imm 1, X.R dr));
                 #ins e (X.Imul2 (X.Q, X.R rax, dr)); #jcc e (X.Ov, sl);
                 #ins e (X.Alu (X.OR, X.Q, imm 1, X.R dr))))
          | "intinf_quot" => iquotrem (true, true)
          | "intinf_rem" => iquotrem (false, true)
          | "intinf_neg" =>
              let val a = g1 () val d = newG ()
              in withSlow (p, p, [FV a], d, true, fn (Env e, sl) =>
                   let val ins = #ins e val dr = #d e d
                   in ins (X.Test (X.B, imm 1, X.R (#r e a))); #jcc e (X.Equal, sl);
                      ins (X.Mov (X.Q, imm 2, X.R dr)); ins (X.Alu (X.SUB, X.Q, X.R (#r e a), X.R dr)); #jcc e (X.Ov, sl)
                   end);
                 setVar (x, d)
              end
          | "intinf_from_int" => same (g1 ())
          | "intinf_to_int" =>
              let val a = g1 () val d = newG ()
              in withSlow (p, p, [FV a], d, false, fn (Env e, sl) =>
                   (#ins e (X.Test (X.B, imm 1, X.R (#r e a))); #jcc e (X.Equal, sl); movRR (#ins e, #r e a, #d e d)));
                 setVar (x, d)
              end
          | "int64_add" => num64 (true, fn (Env e, sl) => (#ins e (X.Alu (X.ADD, X.Q, X.R r11, X.R rax)); #jcc e (X.Ov, sl)))
          | "int64_sub" => num64 (true, fn (Env e, sl) => (#ins e (X.Alu (X.SUB, X.Q, X.R r11, X.R rax)); #jcc e (X.Ov, sl)))
          | "int64_mul" => num64 (true, fn (Env e, sl) => (#ins e (X.Imul2 (X.Q, X.R r11, rax)); #jcc e (X.Ov, sl)))
          | "int64_neg" => num64One (true, fn (Env e, sl) => (#ins e (X.Un (X.NEG, X.Q, X.R rax)); #jcc e (X.Ov, sl)))
          | "int64_lt" => num64Cmp (true, X.Less, false)
          | "int64_le" => num64Cmp (true, X.LessEq, false)
          | "int64_gt" => num64Cmp (true, X.Greater, false)
          | "int64_ge" => num64Cmp (true, X.GreaterEq, false)
          | "int64_order" => num64Cmp (true, X.Equal, true)
          | "int64_from_int" => same (g1 ())   (* an int's word is the Int64.int's: an immediate of the same payload *)
          | "int64_to_int" =>
              (* an Int64.int an immediate is an int's word; a box is past an int *)
              let val a = g1 () val d = newG ()
              in withSlow (p, p, [FV a], d, false, fn (Env e, sl) =>
                   (#ins e (X.Test (X.B, imm 1, X.R (#r e a))); #jcc e (X.Equal, sl); movRR (#ins e, #r e a, #d e d)));
                 setVar (x, d)
              end
          | "word64_add" => num64 (false, fn (Env e, _) => #ins e (X.Alu (X.ADD, X.Q, X.R r11, X.R rax)))
          | "word64_sub" => num64 (false, fn (Env e, _) => #ins e (X.Alu (X.SUB, X.Q, X.R r11, X.R rax)))
          | "word64_mul" => num64 (false, fn (Env e, _) => #ins e (X.Imul2 (X.Q, X.R r11, rax)))
          | "word64_notb" => num64One (false, fn (Env e, _) => #ins e (X.Un (X.NOT, X.Q, X.R rax)))
          | "word64_lt" => num64Cmp (false, X.Below, false)
          | "word64_le" => num64Cmp (false, X.BelowEq, false)
          | "word64_gt" => num64Cmp (false, X.Above, false)
          | "word64_ge" => num64Cmp (false, X.AboveEq, false)
          | "word64_order" => num64Cmp (false, X.Equal, true)
          | "word64_to_int64" => reread (false, true)
          | "word64_from_int64" => reread (true, false)
          | "real_trunc" => realToInt 0
          | "real_floor" => realToInt ~1
          | "real_ceil" => realToInt 1
          | "real_exp" => libm "exp"
          | "real_ln" => libm "log"
          | "real_sin" => libm "sin"
          | "real_cos" => libm "cos"
          | "real_tan" => libm "tan"
          | "real_atan" => libm "atan"
          | "real_sinh" => libm "sinh"
          | "real_cosh" => libm "cosh"
          | "real_tanh" => libm "tanh"
          | "real_atan2" => libm "atan2"
          | "real_pow" => libm "pow"
          | "reals_length" => len (x, p, vs)
          | "reals_sub" =>
              (case vs of
                 [a0, i0] =>
                   let val a = valueOf a0 val i = valueOf i0 val d = newV F
                   in emitI (plain (p, [a, i], [d], false, fn env as Env e =>
                        let
                          val ins = #ins e val back = #lab e ()
                          (* an index out of range: the primitive raises *)
                          val sl = #slow e (fn () => (primCall (env, p, [FV a, FV i], NONE, [a, i]); #jmp e back))
                        in indexCheck (env, #r e a, #r e i, sl);
                           movRR (ins, #r e a, r11); NS.element (#seq e (), r11, rax);
                           ins (X.MovSd (mb (r11, NL.OBJ_FIELDS), X.X (#d e d)));
                           #bind e back
                        end));
                      defReal (x, d)
                   end
               | _ => unsup p)
          | "reals_update" =>
              (case vs of
                 [a0, i0, v0] =>
                   let val a = valueOf a0 val i = valueOf i0 val v = realOf v0 val t = newG ()
                   in emitI (op' {name = p, uses = [a, i, v], defs = [], temps = [t], early = false, clobAll = false,
                                  targets = [], exit = false, emit = fn env as Env e =>
                        let
                          val ins = #ins e val back = #lab e ()
                          val sl = #slow e (fn () => (encodeIn (env, #r e v, #d e t, [a, i]);
                                                      primCall (env, p, [FV a, FV i, FV t], NONE, [a, i]); #jmp e back))
                        in indexCheck (env, #r e a, #r e i, sl);
                           movRR (ins, #r e a, r11); NS.element (#seq e (), r11, rax);
                           ins (X.MovSd (X.X (#r e v), mb (r11, NL.OBJ_FIELDS)));
                           #bind e back
                        end});
                      Array.update (constVal, x, SOME 1)
                   end
               | _ => unsup p)
          | "bytes_update" =>
              (case vs of
                 [a0, i0, c0] =>
                   let val a = valueOf a0 val i = valueOf i0 val c = valueOf c0
                   in emitI (plain (p, [a, i, c], [], false, fn env as Env e =>
                        let
                          val ins = #ins e val back = #lab e ()
                          val sl = #slow e (fn () => (primCall (env, p, [FV a, FV i, FV c], NONE, [a, i, c]); #jmp e back))
                        in indexCheck (env, #r e a, #r e i, sl);
                           movRR (ins, #r e c, r11); ins (X.Shift (X.SHR, X.Q, X.Count 1, X.R r11));
                           ins (X.Mov (X.B, X.R r11, mbi (#r e a, rax, 1, NL.OBJ_FIELDS)));
                           #bind e back
                        end));
                      Array.update (constVal, x, SOME 1)
                   end
               | _ => unsup p)
          | "array_update" =>
              (case vs of
                 [a0, i0, v0] =>
                   let
                     val a = valueOf a0 val i = valueOf i0 val v = valueOf v0
                     val vImm = isImmRep (repOf v0)
                     val t1 = newG () val t2 = newG ()
                   in
                     emitI (op' {name = "array_update", uses = [a, i, v], defs = [], temps = if vImm then [] else [t1, t2],
                                 early = false, clobAll = false, targets = [], exit = false, emit = fn env as Env e =>
                       let
                         val ins = #ins e val ar = #r e a val ir = #r e i val vr = #r e v
                         val back = #lab e ()
                         val gen = #slow e (fn () => (primCall (env, p, [FV a, FV i, FV v], NONE, []); #jmp e back))
                         val bar = #slow e (fn () =>
                                     (#safe e {pre = fn _ => (parMoves ([(cArg 1, ar), (cArg 2, ir), (cArg 3, vr)], fn (s, d) => movRR (ins, s, d), rax);
                                                              ins (X.Shift (X.SAR, X.Q, X.Count 1, X.R (cArg 2)))),
                                               pushed = 0, helper = "store", sync = false, also = [], post = fn _ => ()};
                                      #jmp e back))
                       in
                         indexCheck (env, ar, ir, gen);
                         NS.needUnmarked (#seq e (), bar);
                         if vImm then NS.setElementImm (#seq e (), ar, rax, vr)
                         else NS.setElement (#seq e (), ar, rax, vr, r11, #d e t1, #d e t2);
                         #bind e back
                       end});
                     Array.update (constVal, x, SOME 1)
                   end
               | _ => unsup p)
          | _ => generic (x, p, vs)
        end
      and load (x, v, i) =
        let val d = newG ()
        in emitI (plain ("load", [v], [d], false, fn Env e => NS.loadField (#seq e (), #d e d, #r e v, i))); defValue (x, d) end

      (* the callee's registers past n made unit from what fill_from says (a
         function whose code reads one it has not written; jit_fill_from),
         its index in rax (clobbered) or known; at the callee's base cb *)
      fun fillUnit (Env e, cb, n, fidK : int option, t) =
        let
          val ins = #ins e val loop = #lab e () val done = #lab e () val ok = #lab e ()
        in
          ins (X.Mov (X.Q, #helperOp e "fillfrom", X.R t));
          ins (X.Mov (X.Q, mb (t, 0), X.R t));
          (case fidK of
             SOME g => ins (X.Mov (X.L, mb (t, 4 * g), X.R t))
           | NONE => ins (X.Mov (X.L, mbi (t, rax, 4, 0), X.R t)));
          ins (X.Alu (X.CMP, X.Q, imm n, X.R t)); #jcc e (X.AboveEq, ok);
          ins (X.Mov (X.L, imm n, X.R t));
          #bind e ok;
          (case fidK of
             SOME g => ins (X.Mov (X.L, imm (#bcLocals info g), X.R rax))
           | NONE => (ins (X.Imul3 (X.Q, int NL.FUNCTION_SIZE, X.R rax, rax));
                      ins (X.Alu (X.ADD, X.Q, vmf NL.VM_FUNCS, X.R rax));
                      ins (X.Mov (X.L, mb (rax, NL.FUNCTION_NLOCALS), X.R rax))));
          #bind e loop;
          ins (X.Alu (X.CMP, X.Q, X.R rax, X.R t)); #jcc e (X.AboveEq, done);
          ins (X.Mov (X.Q, imm 1, mbi (BASE, t, vsize, cb)));
          ins (X.Alu (X.ADD, X.Q, imm 1, X.R t)); #jmp e loop;
          #bind e done
        end

      (* ---- calls ---- *)
      (* arguments into registers in parallel: the vregs', then the immediates *)
      fun argsToRegs (Env e, args : field list) =
        let
          val regs = List.take (argRegs, List.length args)
          val pairs = ListPair.zip (regs, args)
        in
          parMoves (List.mapPartial (fn (r, FV v) => (case #opnd e v of X.R s => SOME (r, s) | _ => NONE) | _ => NONE) pairs,
                    fn (s, t) => movRR (#ins e, s, t), rax);
          List.app (fn (r, FV v) => (case #opnd e v of X.R _ => () | m => #ins e (X.Mov (X.Q, m, X.R r)))
                     | (r, FI k) => #ins e (X.Mov (X.Q, imm k, X.R r))) pairs
        end
      (* arguments into the slots from base (bytes) on, in parallel where
         they are the frame's own slots (a tail call's): a slot read before
         it is written *)
      fun argsToSlots (Env e, args : field list, baseOff) =
        let
          datatype loc = LR of int | LS of int | LI of int
          fun locOf (FV a) = (case #opnd e a of X.R r => LR r | X.M (X.Base {disp = X.Int k, ...}) => LS (IntInf.toInt k div vsize)
                                                | _ => unsup "an argument's place")
            | locOf (FI k) = LI k
          val dsts = List.tabulate (List.length args, fn i => baseOff div vsize + i)
          val moves = ListPair.zip (dsts, List.map locOf args)
          fun reads (s, LS k) = k = s | reads _ = false
          fun mv (d, LR r) = #ins e (X.Mov (X.Q, X.R r, slotOp d))
            | mv (d, LS k) = if k = d then () else (#ins e (X.Mov (X.Q, slotOp k, X.R rax)); #ins e (X.Mov (X.Q, X.R rax, slotOp d)))
            | mv (d, LI k) = #ins e (X.Mov (X.Q, imm k, slotOp d))
          fun go [] = ()
            | go ms =
                case List.find (fn (d, _) => not (List.exists (fn (_, l) => reads (d, l)) ms)) ms of
                  SOME (m as (d, _)) => (mv m; go (List.filter (fn (d', _) => d' <> d) ms))
                | NONE =>
                    (* a cycle among the frame's slots: one through r11 *)
                    let val (d, _) = hd ms
                    in #ins e (X.Mov (X.Q, slotOp d, X.R r11));
                       go (List.map (fn (d', LS k) => if k = d then (d', LR r11) else (d', LS k) | m => m) ms)
                    end
        in go (List.filter (fn (d, l) => not (reads (d, l))) moves) end
      (* the places of the return area the block's last known call filled
         in registers (D29 B), each a vreg the call defines, which the
         Extras right after it read and a return that passes them on gives
         its caller; and that call's variable *)
      val lastExtras : int list ref = ref []
      val lastCall : int option ref = ref NONE
      fun callK (x, g, vs) =
        let
          val args = List.map fieldOf vs
          val d = newG ()
          val extras = List.tabulate (#resultRegs info g, fn _ => newG ())
          val n = List.length args
          val () = polled ()
          val () = if n <= maxRegArgs
                   then ListPair.app (fn (FV v, r) => if clsOf v = G then hintReg (v, r) else () | _ => ()) (args, argRegs)
                   else ()
        in
          lastExtras := extras; lastCall := SOME x;
          emitI (memOk (op' {name = "callk", uses = fvs args, defs = d :: extras, temps = [], early = false, clobAll = true,
                      targets = [], exit = false, emit = fn env as Env e =>
            let
              val ins = #ins e val fr = #frame e val cb = vsize * (fr + header)
              val land = #lab e ()
            in
              if #native e g then
                (if n <= maxRegArgs then argsToRegs (env, args) else argsToSlots (env, args, cb);
                 ins (X.Lea (X.Q, X.Rip (X.Lab {label = land, add = 0}), r11));
                 ins (X.Mov (X.Q, X.R r11, mb (BASE, cb - vsize)));
                 ins (X.Alu (X.ADD, X.Q, imm cb, X.R BASE));
                 ins (X.Jmp (X.Near (#funcRef e g))))
              else if not (null extras) then unsup "a call by the VM's protocol of a function whose results go in registers"
              else
                let
                  val back = #lab e ()
                  val grow = #slow e (fn () => (claimRoom (env, r11, fvs args); #jmp e back))
                in
                  ins (X.Mov (X.Q, vmf NL.VM_JIT_CALLS, X.R rax));
                  ins (X.Mov (X.Q, mb (rax, 16 * g + 8), X.R r11));
                  ins (X.Lea (X.Q, X.Base {base = SOME BASE, index = SOME (r11, vsize), disp = int (cb - vsize * NL.ROOM_SLACK)}, r11));
                  ins (X.Alu (X.CMP, X.Q, vmf NL.VM_STACK_ROOM, X.R r11));
                  #jcc e (X.Above, grow);
                  #bind e back;
                  argsToSlots (env, args, cb);
                  fillUnit (env, cb, n, SOME g, r11);
                  ins (X.Mov (X.Q, imm 1, mb (BASE, cb - 2 * vsize)));
                  ins (X.Lea (X.Q, X.Rip (X.Lab {label = land, add = 0}), r11));
                  ins (X.Mov (X.Q, X.R r11, mb (BASE, cb - vsize)));
                  ins (X.Alu (X.ADD, X.Q, imm cb, X.R BASE));
                  ins (X.Mov (X.Q, vmf NL.VM_JIT_CALLS, X.R rax));
                  ins (X.Mov (X.Q, imm (2 * g + 1), X.R r11));
                  ins (X.Jmp (X.Ind (mb (rax, 16 * g))))
                end;
              #landing e land;
              ins (X.Alu (X.SUB, X.Q, imm cb, X.R BASE));
              (* the results out of their registers, in parallel (r11 free) *)
              parMoves (ListPair.zip (List.map (#d e) (d :: extras), T.resultRegs), fn (s, t) => movRR (ins, s, t), r11)
            end}, fvs args));
          defValue (x, d)
        end
      (* a call through a closure of n arguments (CALL, CALLN; in a tail call
         TAILCALL, TAILCALLN): the closure's function word into r11, checked as
         the loop checks it -- a closure of one has its function in field 0, one
         of more its arity in the contag and CLOSURE_NARY of its function in
         field 0; anything else takes the general path (nat_h_apply, aot.c, as
         reg_apply) -- the room, the frame, the entry *)
      fun closureCall (xo, f0, vs, tail) =
        let
          val fv = valueOf f0
          val args = List.map fieldOf vs
          val n = List.length vs
          val d = newG () val t = newG ()
          val () = polled ()
        in
          emitI (memOk (op' {name = if tail then "tail" else "call", uses = fv :: fvs args, defs = if tail then [] else [d],
                      temps = [t], early = false, clobAll = not tail, targets = [], exit = tail, emit = fn env as Env e =>
            let
              val ins = #ins e val fr = #frame e val cb = if tail then 0 else vsize * (fr + header)
              val cbG = vsize * (fr + header)
              val land = #lab e () val back = #lab e () val afterLand = #lab e () val papv = #lab e ()
              val tr = #d e t val cr = #r e fv
              (* the general path (a partial application, a closure of another
                 arity): the closure and the arguments above the frame, where a
                 call's callee has its frame, and nat_h_apply to sort them out;
                 it polls first, as a call's room check does (nat_h_applyp), then
                 gives the function's word to enter by, odd, or 0 with a partial
                 application made where the first argument was. In a tail call
                 it moves the callee's frame down onto this one, its return word
                 kept, once it has allocated what it allocates: a loop through it
                 runs in constant stack *)
              val bad =
                  #slow e (fn () =>
                    (ins (X.Mov (X.Q, X.R cr, mb (BASE, cbG - 2 * vsize)));
                     argsToSlots (env, args, cbG);
                     #safe e {pre = fn k => (if k > 0 then raise Unsupported "a register kept across a call's general path" else ();
                                             ins (X.Mov (X.L, imm (cbG div vsize), X.R (cArg 1)));
                                             ins (X.Mov (X.L, imm (2 * n + (if tail then 1 else 0)), X.R (cArg 2)))),
                              pushed = 0, helper = "applyp", sync = true, also = [],
                              post = fn fsz =>
                                let val gone = pollGoneTwice (env, fsz)
                                in
                                  if fsz > 0 then raise Unsupported "a real kept across a call's general path" else ();
                                  ins (X.Test (X.Q, X.R rax, X.R rax)); #jcc e (X.Equal, papv);
                                  ins (X.Test (X.B, imm 1, X.R rax)); #jcc e (X.Equal, gone)
                                end};
                     movRR (ins, rax, r11);
                     if tail then ()
                     else (ins (X.Lea (X.Q, X.Rip (X.Lab {label = land, add = 0}), tr));
                           ins (X.Mov (X.Q, X.R tr, mb (BASE, cbG - vsize))));
                     ins (X.Mov (X.Q, vmf NL.VM_JIT_CALLS, X.R rax));
                     ins (X.Mov (X.Q, mbi (rax, r11, 8, ~8), X.R rax));
                     if tail then () else ins (X.Alu (X.ADD, X.Q, imm cbG, X.R BASE));
                     ins (X.Jmp (X.Ind (X.R rax)));
                     #bind e papv;
                     ins (X.Mov (X.Q, mb (BASE, cbG), X.R rax));
                     if tail then ins (X.Jmp (X.Ind (mb (BASE, ~vsize)))) else #jmp e afterLand))
              (* the function's word into r11: field 0, where n is not 1 made of CLOSURE_NARY's *)
              fun field0 () = ins (X.Mov (X.Q, mb (cr, NL.OBJ_FIELDS), X.R r11))
              fun ofNary () = (ins (X.Shift (X.SAR, X.Q, X.Count 1, X.R r11));
                               ins (X.Un (X.NEG, X.Q, X.R r11));
                               ins (X.Alu (X.ADD, X.Q, imm NL.CLOSURE_NARY0, X.R r11)))
              val grow = #slow e (fn () =>
                           (claimRoom (env, tr, fv :: fvs args);
                            field0 (); if n = 1 then () else (ofNary (); retag (ins, r11, r11));
                            #jmp e back))
            in
              if n = 1 then
                (field0 ();
                 ins (X.Mov (X.L, vmf NL.VM_NFUNCS, X.R rax));
                 retag (ins, rax, rax);
                 ins (X.Alu (X.CMP, X.Q, X.R rax, X.R r11));
                 #jcc e (X.AboveEq, bad))
              else
                (ins (X.Alu (X.CMP, X.W, imm n, mb (cr, NL.OBJ_CONTAG)));
                 #jcc e (X.NotEqual, bad);
                 field0 ();
                 ins (X.Alu (X.CMP, X.Q, imm (2 * NL.CLOSURE_NARY0 + 1), X.R r11));
                 #jcc e (X.Greater, bad);
                 ofNary ();
                 ins (X.Mov (X.L, vmf NL.VM_NFUNCS, X.R rax));
                 ins (X.Alu (X.CMP, X.Q, X.R rax, X.R r11));
                 #jcc e (X.AboveEq, bad);
                 retag (ins, r11, r11));
              ins (X.Mov (X.Q, vmf NL.VM_JIT_CALLS, X.R rax));
              ins (X.Mov (X.Q, mbi (rax, r11, 8, 0), X.R tr));
              ins (X.Lea (X.Q, X.Base {base = SOME BASE, index = SOME (tr, vsize), disp = int (cb - vsize * NL.ROOM_SLACK)}, tr));
              ins (X.Alu (X.CMP, X.Q, vmf NL.VM_STACK_ROOM, X.R tr));
              #jcc e (X.Above, grow);
              #bind e back;
              argsToSlots (env, args, cb);
              ins (X.Mov (X.Q, X.R cr, mb (BASE, cb - 2 * vsize)));
              movRR (ins, r11, rax); ins (X.Shift (X.SHR, X.Q, X.Count 1, X.R rax));
              fillUnit (env, cb, n, NONE, tr);
              if tail then ()
              else (ins (X.Lea (X.Q, X.Rip (X.Lab {label = land, add = 0}), tr));
                    ins (X.Mov (X.Q, X.R tr, mb (BASE, cb - vsize))));
              ins (X.Mov (X.Q, vmf NL.VM_JIT_CALLS, X.R rax));
              ins (X.Mov (X.Q, mbi (rax, r11, 8, ~8), X.R rax));
              if tail then () else ins (X.Alu (X.ADD, X.Q, imm cb, X.R BASE));
              ins (X.Jmp (X.Ind (X.R rax)));
              if tail then ()
              else (#landing e land;
                    ins (X.Alu (X.SUB, X.Q, imm cb, X.R BASE));
                    #bind e afterLand;
                    movRR (ins, rax, #d e d))
            end}, List.filter (fn a => a <> fv) (fvs args)));
          case xo of SOME x => defValue (x, d) | NONE => ()
        end

      fun global (x, g) =
        let val ix = #globalIx info g val d = newG ()
        in
          emitI (plain ("global", [], [d], false, fn env as Env e =>
            let
              val ins = #ins e
              val bad = #slow e (fn () => fatalCode (env, 2))
            in
              ins (X.Mov (X.Q, vmf NL.VM_GLOBAL_SET, X.R rax));
              ins (X.Alu (X.CMP, X.B, imm 0, mb (rax, ix)));
              #jcc e (X.Equal, bad);
              ins (X.Mov (X.Q, vmf NL.VM_GLOBALS, X.R rax));
              ins (X.Mov (X.Q, mb (rax, vsize * ix), X.R (#d e d)))
            end));
          defValue (x, d)
        end

      (* the value the constants' table holds: a string, or a 64-bit number (an immediate or a box) *)
      fun tableConst (x, c) =
        let val ix = case #constIx info c of SOME i => i | NONE => unsup "string or 64-bit const" val d = newG ()
        in emitI (plain ("const", [], [d], false, fn env as Env e => tableLoad (env, ix, #d e d))); setVar (x, d) end
      fun operation (x, oper) =
        case oper of
          L.Const (Literal.CInt i) =>
            (Array.update (consts, x, SOME i);
             if repOf x = L.RReal then unsup "int real" else Array.update (constVal, x, SOME (tagged i)))
        | L.Const (Literal.CWord w) => (Array.update (consts, x, SOME w); Array.update (constVal, x, SOME (tagged w)))
        | L.Const (Literal.CChar c) => Array.update (constVal, x, SOME (tagged (IntInf.fromInt c)))
        | L.Const (c as Literal.CReal _) =>
            (case #constIx info c of SOME i => Array.update (realConst, x, SOME i) | NONE => unsup "real const")
        | L.Const (c as Literal.CInt64 _) => tableConst (x, c)
        | L.Const (c as Literal.CWord64 _) => tableConst (x, c)
        | L.Const (c as Literal.CString _) => tableConst (x, c)
        | L.Unit => Array.update (constVal, x, SOME 1)
        | L.Con0 t => Array.update (constVal, x, SOME (IntInf.fromInt (2 * t + 1)))
        | L.Global g => global (x, g)
        | L.Slot g => global (x, g)
        | L.SetGlobal (g, v0) =>
            let val ix = #globalIx info g val v = valueOf v0
            in
              emitI (plain ("setglobal", [v], [], false, fn Env e =>
                let val ins = #ins e
                in ins (X.Mov (X.Q, vmf NL.VM_GLOBALS, X.R rax)); ins (X.Mov (X.Q, X.R (#r e v), mb (rax, vsize * ix)));
                   ins (X.Mov (X.Q, vmf NL.VM_GLOBAL_SET, X.R rax)); ins (X.Mov (X.B, imm 1, mb (rax, ix))) end));
              Array.update (constVal, x, SOME 1)
            end
        | L.Env i => let val d = newG ()
                     in emitI (plain ("env", [], [d], false, fn Env e =>
                          (#ins e (X.Mov (X.Q, mb (BASE, ~2 * vsize), X.R rax)); NS.loadField (#seq e (), #d e d, rax, i + 1))));
                        defValue (x, d) end
        | L.Self => let val d = newG () in emitI (plain ("self", [], [d], false, fn Env e => #ins e (X.Mov (X.Q, mb (BASE, ~2 * vsize), X.R (#d e d))))); setVar (x, d) end
        | L.Call (f0, a0) => (lastExtras := []; lastCall := NONE; closureCall (SOME x, f0, [a0], false))
        | L.CallN (f0, vs) => (lastExtras := []; lastCall := NONE; closureCall (SOME x, f0, vs, false))
        | L.CallK (g, vs) => callK (x, g, vs)
        | L.Prim (p, vs) => if String.isPrefix "thunk_" p then unsup p else prim (x, p, vs)
        | L.Tuple [] => Array.update (constVal, x, SOME 1)
        | L.Tuple vs => alloc (x, NL.K_TUPLE, 0, List.map fieldOf vs)
        | L.Select (i, v0) => load (x, valueOf v0, i)
        | L.Con (t, vs) => alloc (x, NL.K_CON, t, List.map fieldOf vs)
        | L.Decon (_, v0) => load (x, valueOf v0, 0)
        | L.Field (_, i, v0) => load (x, valueOf v0, i)
        | L.ConTag v0 =>
            let val v = valueOf v0 val d = newG ()
            in emitI (plain ("contag", [v], [d], false, fn Env e =>
                 (movRR (#ins e, #r e v, #d e d); NS.tagOfCon (#seq e (), #d e d); retag (#ins e, #d e d, #d e d))));
               setVar (x, d)
            end
        | L.Closure (fid, vs) =>
            (case #arity info fid of
               SOME k =>
                 let val captured = List.map (fn SOME v => fieldOf v | NONE => FI 1) vs
                 in
                   if k >= 2 then (* CLOSUREN: its arity the contag, CLOSURE_NARY of its function in field 0 *)
                     alloc (x, NL.K_CLOSURE, k, FI (2 * (NL.CLOSURE_NARY0 - fid) + 1) :: captured)
                   else alloc (x, NL.K_CLOSURE, 0, FI (2 * fid + 1) :: captured)
                 end
             | NONE => unsup "closure of an unknown function")
        | L.Extra i =>
            if i <= List.length (!lastExtras) then defValue (x, List.nth (!lastExtras, i - 1))
            else
            let val d = newG ()
            in emitI (plain ("extra", [], [d], false, fn Env e => #ins e (X.Mov (X.Q, vmf (NL.VM_RETS + vsize * i), X.R (#d e d)))));
               defValue (x, d) end
        | L.BuiltinExn k =>
            let val d = newG ()
            in emitI (plain ("builtinexn", [], [d], false, fn Env e => #ins e (X.Mov (X.Q, vmf (NL.VM_BUILTIN_EXNS + vsize * k), X.R (#d e d)))));
               setVar (x, d) end
        | L.NewExn n =>
            (case #constIx info (Literal.CString n) of
               SOME ix =>
                 let val s = newG ()
                 in emitI (plain ("const", [], [s], false, fn env as Env e => tableLoad (env, ix, #d e s)));
                    alloc (x, NL.K_EXNCON, 0, [FV s]) end
             | NONE => unsup "an exception's name")
        | L.MkExn (c, p) => alloc (x, NL.K_EXN, 0, [fieldOf c, fieldOf p])
        | L.ExnCon v0 => load (x, valueOf v0, 0)
        | L.ExnArg v0 => load (x, valueOf v0, 1)
        | L.SetEnv (c0, i, v0) =>
            (storeField (valueOf c0, i + 1, valueOf v0, isImmRep (repOf v0)); Array.update (constVal, x, SOME 1))

      (* ---- the transfers ---- *)
      val nblocks = List.length blocks
      val bodyLab = nblocks
      (* a poll (D30 A): the flag tested; set, nat_h_poll (aot.c) raises the
         interrupt as the VM raises it, or says to go on *)
      fun pollCode (env as Env e) =
        let
          val back = #lab e ()
          val sl = #slow e (fn () =>
                     (#safe e {pre = fn _ => #ins e (X.Mov (X.L, imm 0, X.R (cArg 1))), pushed = 0, helper = "poll", sync = true,
                               also = [], post = fn fsz => afterPoll (env, fsz)};
                      #jmp e back))
        in #ins e (X.Alu (X.CMP, X.L, imm 0, vmf NL.VM_INTERRUPT)); #jcc e (X.NotEqual, sl); #bind e back end
      (* each block's successors, the handlers' blocks among them *)
      val succsA = Array.array (nbk, [] : int list)
      val _ = List.foldl (fn ({transfer, ...} : L.block, k) =>
                            (Array.update (succsA, k, List.map bix (L.succs transfer) @ handlerBlocks); k + 1)) 0 blocks
      (* whether a jump from block i to the targets polls: one back to block
         j that a run may take again and again without a poll (D30 B) -- one
         from a block that does not poll itself, which some way from j
         reaches through blocks that do not. A block that polls may raise
         before it does, and so be left for a handler; any may, and the
         handlers' blocks are among every block's successors *)
      fun pollsAt (i, targets) =
        let
          fun polls k = Array.sub (pollsIn, k)
          fun covered j =
            let
              val seen = Array.array (nbk, false)
              fun go [] = true
                | go (k :: rest) =
                    if k = i then false
                    else if Array.sub (seen, k) then go rest
                    else (Array.update (seen, k, true);
                          go ((if polls k then handlerBlocks else Array.sub (succsA, k)) @ rest))
            in go [j] end
        in List.exists (fn j => j <= i andalso not (polls i orelse covered j)) targets end
      (* moves in parallel into dsts from srcs (a dst the spill dropped: ~1),
         then to the label; a jump back polls *)
      fun moveItem (name, srcs, dsts, target, poll : unit -> bool) =
        emitI (withPairs (memOk (op' {name = name, uses = srcs, defs = dsts, temps = [], early = false, clobAll = false,
                    targets = [target], exit = true, emit = fn env as Env e =>
          let
            val ins = #ins e
            val all = ListPair.map (fn (d, s) => (clsOf d, #d e d, s)) (dsts, srcs)
            val gp = List.mapPartial (fn (G, d, s) => if d >= 0 then (case #opnd e s of X.R r => SOME (d, r) | _ => NONE) else NONE
                                       | _ => NONE) all
            val gm = List.mapPartial (fn (G, d, s) => if d >= 0 then (case #opnd e s of X.R _ => NONE | m => SOME (d, m)) else NONE
                                       | _ => NONE) all
            val fp = List.mapPartial (fn (F, d, s) => if d >= 0 then SOME (d, #r e s) else NONE | _ => NONE) all
          in
            if poll () then pollCode env else ();
            parMoves (gp, fn (s, d) => movRR (ins, s, d), rax);
            List.app (fn (d, m) => ins (X.Mov (X.Q, m, X.R d))) gm;
            parMoves (fp, fn (s, d) => movFF (ins, s, d), 15);
            #jmp e target
          end}, List.filter (fn s => clsOf s = G) srcs), ListPair.zip (dsts, srcs)))
      fun srcFor (dst, x) = if clsOf dst = F then realOf x else valueOf x
      (* a parameter given itself is no move *)
      fun moves (ps, vs) =
        ListPair.unzip (List.mapPartial (fn (p, v) => if p = v then NONE else let val d = var p in SOME (d, srcFor (d, v)) end)
                                        (ListPair.zip (ps, vs)))
      fun goto (i, l, vs) =
        let
          val j = bix l
          val (dsts, srcs) = moves (case IntMap.find (paramsOf, l) of SOME ps => ps | NONE => [], vs)
        in moveItem ("goto", srcs, dsts, j, fn () => pollsAt (i, [j])) end
      (* the block whose transfer is selected: a branch back to it or
         before it polls first, as a jump back does (D30 A) *)
      val curBlock = ref 0
      fun branchOp (name, uses, targets, code) =
        let val i = !curBlock
        in op' {name = name, uses = uses, defs = [], temps = [], early = false, clobAll = false,
                targets = targets, exit = true, emit = fn env => (if pollsAt (i, targets) then pollCode env else (); code env)}
        end
      fun branch (name, uses, targets, code) = emitI (branchOp (name, uses, targets, code))
      (* one whose uses may be read where they were spilled (the arguments
         of a tail call, the values of a return: no register for each) *)
      fun branchMem (name, uses, targets, code) = emitI (memOk (branchOp (name, uses, targets, code), uses))
      fun cmpBranch (p, a0, b0, t, f) =
        if realCmp p then
          let val a = realOf a0 val b = realOf b0 val (u, w, c) = realCmpOperands (p, a, b)
          in branch ("rcmpbr", [a, b], [t, f], fn Env e =>
               (#ins e (X.Sse (X.UCOMISD, X.X (#r e w), #r e u));
                if p = "real_eq" then (#jcc e (X.Parity, f); #jcc e (X.NotEqual, f)) else #jcc e (negCond c, f);
                #jmp e t))
          end
        else
          let val (a, bf, c) = cmpOps (valOf (intCmp p), a0, b0)
          in branch ("cmpbr", a :: fvs [bf], [t, f], fn env as Env e => (cmpCode (env, a, bf); #jcc e (negCond c, f); #jmp e t))
          end
      fun cmpImm (Env e, r, k : IntInf.int) =
        if fits32 k then #ins e (X.Alu (X.CMP, X.Q, X.I (X.Int k), X.R r))
        else (loadImm (#ins e, k, r11); #ins e (X.Alu (X.CMP, X.Q, X.R r11, X.R r)))
      fun tailK (g, vs) =
        let val args = List.map fieldOf vs val n = List.length args
        in branchMem ("tailk", fvs args, [], fn env as Env e =>
             let val ins = #ins e
             in
               (* a native callee: its arguments in registers, or past six in
                  its frame's slots, where its entry reads them; it claims
                  its room itself, and reads no register it has not written *)
               if #native e g then
                 (if n <= maxRegArgs then argsToRegs (env, args) else argsToSlots (env, args, 0);
                  ins (X.Jmp (X.Near (#funcRef e g))))
               else if #resultRegs info g > 0 then unsup "a tail call by the VM's protocol of a function whose results go in registers"
               else
                 let
                   val back = #lab e ()
                   val grow = #slow e (fn () => (claimRoom (env, r11, fvs args); #jmp e back))
                 in
                   ins (X.Mov (X.Q, vmf NL.VM_JIT_CALLS, X.R rax));
                   ins (X.Mov (X.Q, mb (rax, 16 * g + 8), X.R r11));
                   ins (X.Lea (X.Q, X.Base {base = SOME BASE, index = SOME (r11, vsize), disp = int (~vsize * NL.ROOM_SLACK)}, r11));
                   ins (X.Alu (X.CMP, X.Q, vmf NL.VM_STACK_ROOM, X.R r11));
                   #jcc e (X.Above, grow);
                   #bind e back;
                   argsToSlots (env, args, 0);
                   fillUnit (env, 0, n, SOME g, r11);
                   ins (X.Mov (X.Q, imm 1, mb (BASE, ~2 * vsize)));
                   ins (X.Mov (X.Q, vmf NL.VM_JIT_CALLS, X.R rax));
                   ins (X.Mov (X.Q, imm (2 * g + 1), X.R r11));
                   ins (X.Jmp (X.Ind (mb (rax, 16 * g))))
                 end
             end)
        end
      (* a return of results in registers (D29 B): the first in rax, the
         next in the other result registers, any past them in the area *)
      (* a return of results in registers (D29 B): the first in rax, the
         next in the other result registers, any past them in the area; a
         value spilled read from its slot (up to sixteen values, more than
         the registers): the area's first, then the registers' moves in
         parallel, then those from slots and the immediates *)
      fun returnRegs (first, regs, area : (int * field) list) =
        branchMem ("returnr", fvs (first :: regs @ List.map #2 area), [], fn Env e =>
          let
            val ins = #ins e
            val pairs = ListPair.zip (T.resultRegs, first :: regs)
            fun inReg w = case #opnd e w of X.R _ => true | _ => false
          in
            List.app (fn (i, FV w) => (case #opnd e w of
                                         X.R s => ins (X.Mov (X.Q, X.R s, vmf (NL.VM_RETS + vsize * i)))
                                       | m => (ins (X.Mov (X.Q, m, X.R r11)); ins (X.Mov (X.Q, X.R r11, vmf (NL.VM_RETS + vsize * i)))))
                       | (i, FI c) => ins (X.Mov (X.Q, imm c, vmf (NL.VM_RETS + vsize * i)))) area;
            parMoves (List.mapPartial (fn (r, FV w) => (case #opnd e w of X.R s => SOME (r, s) | _ => NONE) | _ => NONE) pairs,
                      fn (s, t) => movRR (ins, s, t), r11);
            List.app (fn (r, FI c) => ins (X.Mov (X.Q, imm c, X.R r))
                       | (r, FV w) => if inReg w then () else ins (X.Mov (X.Q, #opnd e w, X.R r))) pairs;
            ins (X.Jmp (X.Ind (mb (BASE, ~vsize))))
          end)
      fun transfer (i, t, fused) =
        case (curBlock := i; t) of
          L.Goto (l, vs) => goto (i, l, vs)
        | L.If (v, tl, el) =>
            (case fused of
               SOME (p, a, b) => cmpBranch (p, a, b, bix tl, bix el)
             | NONE =>
                 let val g = valueOf v val tj = bix tl val ej = bix el
                 in branch ("if", [g], [tj, ej], fn Env e =>
                      (#ins e (X.Alu (X.CMP, X.Q, imm 1, X.R (#r e g))); #jcc e (X.Equal, ej); #jmp e tj))
                 end)
        | L.IfTag (v, tag, tl, el) =>
            (case fused of
               (* a compare's boolean: true is tag 1 *)
               SOME (p, a, b) => if tag = 1 then cmpBranch (p, a, b, bix tl, bix el) else cmpBranch (p, a, b, bix el, bix tl)
             | NONE =>
                 let val g = valueOf v val tj = bix tl val ej = bix el
                 in
                   if repOf v = L.RCon0 then
                     branch ("iftag0", [g], [tj, ej], fn Env e =>
                       (#ins e (X.Alu (X.CMP, X.Q, imm (2 * tag + 1), X.R (#r e g))); #jcc e (X.NotEqual, ej); #jmp e tj))
                   else
                     branch ("iftag", [g], [tj, ej], fn Env e =>
                       let val ins = #ins e val r = #r e g val imm' = #lab e () val join = #lab e ()
                       in ins (X.Test (X.B, imm 1, X.R r)); #jcc e (X.NotEqual, imm');
                          ins (X.Alu (X.CMP, X.W, imm tag, mb (r, NL.OBJ_CONTAG))); #jmp e join;
                          #bind e imm'; ins (X.Alu (X.CMP, X.Q, imm (2 * tag + 1), X.R r));
                          #bind e join; #jcc e (X.NotEqual, ej); #jmp e tj
                       end)
                 end)
        | L.Switch (v, cases, d) =>
            let val g = valueOf v val cs = List.map (fn (k, l) => (k, bix l)) cases val dj = bix d
            in branch ("switch", [g], dj :: List.map #2 cs, fn Env e =>
                 if repOf v = L.RCon0 then
                   (List.app (fn (k, j) => (#ins e (X.Alu (X.CMP, X.Q, imm (2 * k + 1), X.R (#r e g))); #jcc e (X.Equal, j))) cs;
                    #jmp e dj)
                 else
                   (movRR (#ins e, #r e g, rax); NS.tagOfCon (#seq e (), rax);
                    List.app (fn (k, j) => (#ins e (X.Alu (X.CMP, X.Q, imm k, X.R rax)); #jcc e (X.Equal, j))) cs;
                    #jmp e dj))
            end
        | L.SwitchInt (v, cases, d) =>
            let val g = valueOf v val cs = List.map (fn (k, l) => (k, bix l)) cases val dj = bix d
            in branch ("switchint", [g], dj :: List.map #2 cs, fn env as Env e =>
                 (List.app (fn (k, j) => (cmpImm (env, #r e g, tagged (IntInf.fromInt k)); #jcc e (X.Equal, j))) cs;
                  #jmp e dj))
            end
        | L.SwitchWord (v, cases, d) =>
            let val g = valueOf v val cs = List.map (fn (k, l) => (k, bix l)) cases val dj = bix d
            in branch ("switchword", [g], dj :: List.map #2 cs, fn env as Env e =>
                 (List.app (fn (k, j) => (cmpImm (env, #r e g, tagged (IntInf.fromInt k)); #jcc e (X.Equal, j))) cs;
                  #jmp e dj))
            end
        | L.Return v =>
            if #resultRegs info (#id f) > 0 then
              (* the places in registers: those the block's last call
                 filled, where the return passes them on, else unit *)
              let
                val k = #resultRegs info (#id f)
                val passed = !lastCall = SOME v
                val () = if passed andalso List.length (!lastExtras) <> k then unsup "a return that passes on other places" else ()
              in returnRegs (fieldOf v, if passed then List.map FV (!lastExtras) else List.tabulate (k, fn _ => FI 1), []) end
            else
            (case immOf v of
               SOME k => branch ("return", [], [], fn Env e =>
                           (#ins e (X.Mov (X.Q, imm k, X.R rax)); #ins e (X.Jmp (X.Ind (mb (BASE, ~vsize))))))
             | NONE =>
                 let val g = valueOf v
                 in branch ("return", [g], [], fn Env e => (movRR (#ins e, #r e g, rax); #ins e (X.Jmp (X.Ind (mb (BASE, ~vsize))))))
                 end)
        | L.TailCallK (g, vs) =>
            if g = #id f then
              let val (dsts, srcs) = moves (#params f, vs)
              in moveItem ("selftail", srcs, dsts, bodyLab, fn () => pollsAt (i, [0])) end
            else tailK (g, vs)
        | L.TailCall (f0, a0) => closureCall (NONE, f0, [a0], true)
        | L.TailCallN (f0, vs) => closureCall (NONE, f0, vs, true)
        | L.Raise v =>
            let val g = valueOf v
            in branch ("raise", [g], [], fn env as Env e =>
                 let val ins = #ins e val kr = ref 0 val sl = #lab e () val rg = #r e g
                 in
                   (* in line, as tier 2's RAISE (emit.c): no debugger, a handler
                      that is not the REPL's, with native code, its frame at or
                      above the watermark: popped, its frame the VM's and the
                      code's, the exception at its stack pointer, on at its code
                      (the allocation pointer kept in its register); else the helper *)
                   ins (X.Mov (X.Q, vmf NL.VM_DBG, X.R r11)); ins (X.Test (X.Q, X.R r11, X.R r11)); #jcc e (X.NotEqual, sl);
                   ins (X.Mov (X.Q, vmf NL.VM_HP, X.R r11)); ins (X.Test (X.Q, X.R r11, X.R r11)); #jcc e (X.Equal, sl);
                   ins (X.Alu (X.CMP, X.Q, vmf NL.VM_RAISE_MARK, X.R r11)); #jcc e (X.Equal, sl);
                   ins (X.Lea (X.Q, memb (r11, ~1), rax));
                   ins (X.Imul3 (X.Q, int NL.HANDLER_SIZE, X.R rax, r11));
                   ins (X.Alu (X.ADD, X.Q, vmf NL.VM_HANDLERS, X.R r11));
                   ins (X.Alu (X.CMP, X.Q, imm 0, mb (r11, NL.HANDLER_NATIVE))); #jcc e (X.Equal, sl);
                   (* the frame's base untouched until nothing can send it to the helper *)
                   ins (X.Mov (X.Q, mb (r11, NL.HANDLER_FP), X.R rax));
                   ins (X.Alu (X.CMP, X.Q, vmf NL.VM_FP_LOW, X.R rax)); #jcc e (X.Below, sl);
                   ins (X.Alu (X.SUB, X.Q, imm 1, vmf NL.VM_HP));
                   ins (X.Mov (X.Q, X.R rax, vmf NL.VM_FP));
                   ins (X.Mov (X.Q, X.R rax, X.R BASE));
                   ins (X.Mov (X.L, mb (r11, NL.HANDLER_FUNC), X.R rax)); ins (X.Mov (X.L, X.R rax, vmf NL.VM_FUNC));
                   ins (X.Shift (X.SHL, X.Q, X.Count 3, X.R BASE)); ins (X.Alu (X.ADD, X.Q, vmf NL.VM_STACK, X.R BASE));
                   ins (X.Mov (X.Q, mb (r11, NL.HANDLER_SP), X.R rax));
                   ins (X.Shift (X.SHL, X.Q, X.Count 3, X.R rax)); ins (X.Alu (X.ADD, X.Q, vmf NL.VM_STACK, X.R rax));
                   ins (X.Mov (X.Q, X.R rg, mb (rax, 0)));
                   ins (X.Jmp (X.Ind (mb (r11, NL.HANDLER_NATIVE))));
                   #bind e sl;
                   #safe e {pre = fn k => (kr := k; ins (X.Mov (X.Q, X.R (#r e g), slotOp (#frame e + k)));
                                           ins (X.Mov (X.L, imm (#frame e + k), X.R (cArg 1)))),
                            pushed = 1, helper = "raise", sync = true, also = [], post = fn fsz => toHandler (env, fsz)}
                 end)
            end
        | L.ReturnN (v :: rest) =>
            if #resultRegs info (#id f) > 0 then
              (* the first places in registers, unit in those a constructor
                 of fewer fields leaves, the rest in the area *)
              let
                val k = #resultRegs info (#id f)
                val places = List.map fieldOf rest
                val m = List.length places
              in
                returnRegs (fieldOf v, List.take (places, Int.min (m, k)) @ List.tabulate (Int.max (0, k - m), fn _ => FI 1),
                            if m > k then ListPair.zip (List.tabulate (m - k, fn j => k + 1 + j), List.drop (places, k)) else [])
              end
            else
            let val g = valueOf v val more = List.map fieldOf rest
            in branch ("returnn", g :: fvs more, [], fn Env e =>
                 (ignore (List.foldl (fn (FV w, i) => (#ins e (X.Mov (X.Q, X.R (#r e w), vmf (NL.VM_RETS + vsize * i))); i + 1)
                                       | (FI k, i) => (#ins e (X.Mov (X.Q, imm k, vmf (NL.VM_RETS + vsize * i))); i + 1)) 1 more);
                  movRR (#ins e, #r e g, rax); #ins e (X.Jmp (X.Ind (mb (BASE, ~vsize))))))
            end
        | L.ReturnN [] => unsup "a return of no values"

      (* ---- the entry: from the VM's protocol (the arguments in the frame's
         first slots) into the registers', the room, then the parameters ---- *)
      val params = #params f
      val inRegs = List.length params <= maxRegArgs
      val entryGs = List.map (fn p => if clsOf (var p) = G then var p else newG ()) params
      val () =
        emitI (plain ("entry", [], if inRegs then entryGs else [], false, fn env as Env e =>
          let
            val ins = #ins e val n = List.length entryGs
            val regs = if inRegs then List.take (argRegs, n) else []
            val back = #lab e ()
            val grow = #slow e (fn () =>
                         (ignore (List.foldl (fn (r, k) => (ins (X.Mov (X.Q, X.R r, slotOp k)); k + 1)) 0 regs);
                          (* the room claimed: the base itself where the check compares the base; and a call's
                             poll: the room's limit is what the interrupt sets (D30 A) *)
                          ins (X.Lea (X.Q, memb (BASE, vsize * Int.max (0, #need e - NL.ROOM_SLACK)), cArg 1));
                          #sync e n;
                          ins (X.Mov (X.Q, X.R VMR, X.R (cArg 0)));
                          ins (X.Call (X.Ind (#helperOp e "growp")));
                          #reload e ();
                          afterPoll (env, 0);
                          ignore (List.foldl (fn (r, k) => (ins (X.Mov (X.Q, slotOp k, X.R r)); k + 1)) 0 regs);
                          #jmp e back))
          in
            (* the VM's entry, then the native one (of up to six parameters:
               more come in the frame's slots) *)
            ignore (List.foldl (fn (r, k) => (ins (X.Mov (X.Q, slotOp k, X.R r)); k + 1)) 0 regs);
            if inRegs then #bind e ~2 else ();
            (* the frame's base against the room's limit, where the frame wants
               no more than the slack *)
            if #need e <= NL.ROOM_SLACK then ins (X.Alu (X.CMP, X.Q, vmf NL.VM_STACK_ROOM, X.R BASE))
            else (ins (X.Lea (X.Q, memb (BASE, vsize * (#need e - NL.ROOM_SLACK)), r11));
                  ins (X.Alu (X.CMP, X.Q, vmf NL.VM_STACK_ROOM, X.R r11)));
            #jcc e (X.Above, grow);
            #bind e back;
            if inRegs then parMoves (ListPair.zip (List.map (#d e) entryGs, regs), fn (s, d) => movRR (ins, s, d), rax)
            else ()
          end))
      val () = if inRegs then ListPair.app hintReg (entryGs, List.take (argRegs, List.length entryGs)) else ()
      (* more than six: each parameter from its slot, an item of its own (spill slots begin past them) *)
      val () =
        if inRegs then ()
        else ignore (List.foldl (fn (g, k) =>
                                   (emitI (plain ("param", [], [g], false, fn Env e => #ins e (X.Mov (X.Q, slotOp k, X.R (#d e g)))));
                                    k + 1)) 0 entryGs)
      val () = ListPair.app (fn (p, g) => if clsOf (var p) = F then (decodeOp (g, var p); Array.update (realSrc, p, SOME g)) else ())
                            (params, entryGs)
      val () = emitI (Lab bodyLab)

      (* ---- the blocks ---- *)
      fun lastDef instrs =
        case List.rev (List.filter (fn L.At _ => false | _ => true) instrs) of
          L.Def (x, oper) :: _ => SOME (x, oper)
        | _ => NONE
      fun block (i, b as {instrs, transfer = t, ...} : L.block) =
        let
          val () = (lastExtras := []; lastCall := NONE; selBlock := i)
          val fused =
            case (t, lastDef instrs) of
              (L.If (v, _, _), SOME (x, L.Prim (p, [a, b]))) =>
                if x = v andalso Array.sub (uses, x) = 1 andalso (isSome (intCmp p) orelse realCmp p)
                then SOME (p, a, b) else NONE
            | (L.IfTag (v, tag, _, _), SOME (x, L.Prim (p, [a, b]))) =>
                if x = v andalso (tag = 0 orelse tag = 1) andalso Array.sub (uses, x) = 1
                   andalso (isSome (intCmp p) orelse realCmp p)
                then SOME (p, a, b) else NONE
            | _ => NONE
          val skip = case fused of SOME _ => (case lastDef instrs of SOME (x, _) => x | NONE => ~1) | NONE => ~1
          (* a handler's block: its frame's base the VM's, the exception
             where the raise put it, past the frame (as tier 2's CATCH) *)
          val () =
            if List.exists (fn j => j = i) handlerBlocks then
              case #params b of
                [p] =>
                  let val g = newG ()
                  in
                    emitI (Lab i);
                    emitI (plain ("catch", [], [g], false, fn Env e =>
                      let val ins = #ins e
                      in
                        ins (X.Mov (X.Q, vmf NL.VM_FP, X.R BASE)); ins (X.Shift (X.SHL, X.Q, X.Count 3, X.R BASE));
                        ins (X.Alu (X.ADD, X.Q, vmf NL.VM_STACK, X.R BASE));
                        ins (X.Mov (X.Q, slotOp (#frame e), X.R (#d e g)))
                      end));
                    defValue (p, g)
                  end
              | _ => unsup "a handler's block of other than one parameter"
            else emitI (Lab i)
          fun push l =
            let val h = bix l
            in emitI (plain ("push", [], [], false, fn Env e =>
                 let
                   val ins = #ins e val back = #lab e ()
                   fun hlab r = ins (X.Lea (X.Q, X.Rip (X.Lab {label = h, add = 0}), r))
                   (* the helper takes the VM's sp for the handler's top, which
                      the registers kept across it are above: the frame's top
                      put back, where the catch reads the exception *)
                   val full = #slow e (fn () =>
                                (#safe e {pre = fn _ => (ins (X.Mov (X.L, imm 0, X.R (cArg 1))); hlab (cArg 2)),
                                          pushed = 0, helper = "pushh", sync = true, also = [],
                                          post = fn _ =>
                                            (ins (X.Mov (X.Q, vmf NL.VM_HP, X.R rax)); ins (X.Alu (X.SUB, X.Q, imm 1, X.R rax));
                                             ins (X.Imul3 (X.Q, int NL.HANDLER_SIZE, X.R rax, r11));
                                             ins (X.Alu (X.ADD, X.Q, vmf NL.VM_HANDLERS, X.R r11));
                                             ins (X.Mov (X.Q, X.R BASE, X.R rax)); ins (X.Alu (X.SUB, X.Q, vmf NL.VM_STACK, X.R rax));
                                             ins (X.Shift (X.SAR, X.Q, X.Count 3, X.R rax));
                                             ins (X.Alu (X.ADD, X.Q, imm (#frame e), X.R rax));
                                             ins (X.Mov (X.Q, X.R rax, mb (r11, NL.HANDLER_SP))))};
                                 #jmp e back))
                 in
                   (* in line, as tier 2's PUSHHANDLER: the handler array's next
                      entry (its frame, the frame's top, the handler's code); the
                      helper where the array is full *)
                   ins (X.Mov (X.Q, vmf NL.VM_HP, X.R rax)); ins (X.Alu (X.CMP, X.Q, vmf NL.VM_HANDLERS_CAP, X.R rax));
                   #jcc e (X.AboveEq, full);
                   ins (X.Imul3 (X.Q, int NL.HANDLER_SIZE, X.R rax, r11)); ins (X.Alu (X.ADD, X.Q, vmf NL.VM_HANDLERS, X.R r11));
                   ins (X.Alu (X.ADD, X.Q, imm 1, X.R rax)); ins (X.Mov (X.Q, X.R rax, vmf NL.VM_HP));
                   ins (X.Mov (X.L, imm 0, mb (r11, NL.HANDLER_PC)));
                   ins (X.Mov (X.L, imm (#fid e), mb (r11, NL.HANDLER_FUNC)));
                   ins (X.Mov (X.Q, X.R BASE, X.R rax)); ins (X.Alu (X.SUB, X.Q, vmf NL.VM_STACK, X.R rax));
                   ins (X.Shift (X.SAR, X.Q, X.Count 3, X.R rax)); ins (X.Mov (X.Q, X.R rax, mb (r11, NL.HANDLER_FP)));
                   ins (X.Alu (X.ADD, X.Q, imm (#frame e), X.R rax)); ins (X.Mov (X.Q, X.R rax, mb (r11, NL.HANDLER_SP)));
                   hlab rax; ins (X.Mov (X.Q, X.R rax, mb (r11, NL.HANDLER_NATIVE)));
                   #bind e back
                 end))
            end
        in
          List.app (fn L.Def (x, oper) => if x = skip then () else operation (x, oper)
                     | L.Push l => push l
                     | L.Pop => emitI (plain ("pop", [], [], false, fn Env e => #ins e (X.Alu (X.SUB, X.Q, imm 1, vmf NL.VM_HP))))
                     | L.At p => here := SOME p) instrs;
          transfer (i, t, fused)
        end
      val _ = List.foldl (fn (b, i) => (block (i, b); i + 1)) 0 blocks
      val its = Vector.fromList (List.rev (!items))
      val ps = Vector.fromList (List.rev (!positions))
    in
      items := []; positions := [];
      {items = its, positions = ps, handlers = handlerBlocks, nblocks = nblocks}
    end
end
