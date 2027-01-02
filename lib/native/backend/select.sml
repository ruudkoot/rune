(* The selection of the native back end (docs/plans/performance/
   ir-and-optimization.md, M13, D26 A), for the machine it is given (M21):
   a Low function to items over virtual registers. The runtime's sequences
   -- tagging, overflow, the allocation, the barrier, an element, a real's
   word -- are the machine's NATIVE_SEQUENCES, generated from the JIT's
   macro-assembler (R32); the rest is written here over the neutral level
   (NATIVE_ASM) and the operations of the machine that level lacks
   (NATIVE_MACHINE): the comparisons fused onto their branches and the
   additions of a constant, the calls (D29 B: a known native callee's
   arguments in registers, the VM's protocol otherwise), the syncs, the
   handlers and the raise, the polls (D30 A), the primitives' general path,
   the globals, closures and switches, the reals' arithmetic, div and mod,
   Word64's operations and the equalities decided without a walk.

   An item's code writes its result in place where it can, as x86-64's
   instructions do: a copy of the first operand, then the operation; the
   neutral level of a machine of three operands makes one instruction of
   the two (NativeAsmA64). *)
functor NativeSelectFn (M : NATIVE_MACHINE) =
struct
  structure L = Low
  structure N = M.N
  structure NL = NativeLayout
  structure NS = M.S
  structure ND = NativeDivide
  open NativeItems

  (* what an item's code is given on this machine *)
  type env = (N.t, N.instr, M.place, M.symbol, N.cond) NativeItems.env
  type item = env NativeItems.item

  val s0 = M.s0 val s1 = M.s1
  val VMR = N.vm val BASE = N.base val HP = N.heap
  val argRegs = M.argRegs
  val maxRegArgs = List.length argRegs
  val header = NL.REG_HEADER
  val vsize = NL.VALUE_SIZE
  fun slotAt s = vsize * s

  val items : item list ref = ref []
  (* where each item came from, as Regs places its code: the position of the
     last At before it, the blocks in order, from the function's own; the
     places, the last first, the number of the last, and each item's
     (NativeItems.places) *)
  val places : L.pos option list ref = ref []
  val here = ref ~1
  val positions : int list ref = ref []
  fun setHere p = (places := p :: !places; here := !here + 1)
  fun emitI it = (items := it :: !items; positions := !here :: !positions)
  fun forget () = (items := []; positions := []; places := [])

  (* a copy, and an int's payload tagged (rd := 2 rs + 1), a source before its destination *)
  fun movRR (Env e, s, d) = N.movRR (#seq e (), d, s)
  fun movFF (Env e, s, d) = N.fmov (#seq e (), d, s)
  fun retag (Env e, s, d) = N.leax (#seq e (), d, s, s, 1, 1)
  (* the value at a place into register d, or as it is where it is in one *)
  fun loadSlot (Env e, s, d) = N.ld64 (#seq e (), d, BASE, slotAt s)
  fun storeSlot (Env e, r, s) = N.st64 (#seq e (), BASE, slotAt s, r)

  (* ---- the allocation's target: its registers, and the spills: a value
     in its slot, a real's bits in its raw one (D27 B) ---- *)
  val spills : env NativeAlloc.target =
    {gPool = M.gPool, fPool = M.fPool,
     load = fn {slot, into} => fn env as Env e =>
       if isRaw slot then (#raws e (); M.loadRaw (#seq e (), #d e into, s1, rawIndex slot))
       else loadSlot (env, slot, #d e into),
     store = fn {from, slot} => fn env as Env e =>
       if isRaw slot then (#raws e (); M.storeRaw (#seq e (), s1, rawIndex slot, #r e from))
       else storeSlot (env, #r e from, slot)}

  (* A switch goes through a table (switchCode), as it does in the
     bytecode and in tier 2's code of it: Lower makes one only where the
     table's holes are worth it (caseFrom, valueCaseOf), and nothing is
     judged here again. But one of fewer than tableMin cases, two to four,
     is told apart by comparisons, as tier 2 tells it (switch_few,
     runtime/register/jit/emit.c): the one jump through a table is
     mispredicted more often than they are (by tables from three cases on
     logic takes 5% more cycles, from four on raytrace 2 to 6%).
     The table's first entry is number 0's where the first case's is at most
     tableLead (no number to take off). *)
  val tableMin = 5
  val tableLead = 8

  (* what a store into a cell that fibers share does (prim, shared) *)
  datatype sharedStore = Put | Exchange | Swap

  fun isImmRep r = case r of L.RInt => true | L.RWord => true | L.RChar => true | L.RCon0 => true | L.RUnit => true
                           | _ => false

  fun intCmp p =
    case p of
      "int_lt" => SOME N.Less | "int_le" => SOME N.LessEq | "int_gt" => SOME N.Greater | "int_ge" => SOME N.GreaterEq
    | "imm_eq" => SOME N.Equal | "ptr_eq" => SOME N.Equal | "int_eq" => SOME N.Equal
    | "char_lt" => SOME N.Less | "char_le" => SOME N.LessEq | "char_gt" => SOME N.Greater | "char_ge" => SOME N.GreaterEq
    | "word_lt" => SOME N.Below | "word_le" => SOME N.BelowEq | "word_gt" => SOME N.Above | "word_ge" => SOME N.AboveEq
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
  (* the same of 64-bit numbers, Int64.int and Word64.word: the primitives
     whose result is one, worked out on their bits, and the arguments read so *)
  fun is64 r = r = L.RInt64 orelse r = L.RWord64
  fun signed r = r = L.RInt64
  (* whether the primitive reads its arguments, and makes its result, signed:
     told by it, since an argument's representation may be unknown *)
  fun readsSigned p = String.isPrefix "int64_" p orelse p = "word64_from_int64"
  fun makesSigned p = String.isPrefix "int64_" p orelse p = "word64_to_int64"
  (* what a primitive does with them: works on its arguments' bits, its
     result's bits too; shifts the first argument's; compares them; gives a
     number of other bits than its argument, an int or a word, has; widens
     one, whose value is the number's too; narrows one, to its value where
     that is an immediate; or takes and gives values, as the others do *)
  datatype use64 = Works | Shifts | Compares | Extends | Widens | Narrows | Passes
  fun use64 p =
    if not (String.isPrefix "int64_" p orelse String.isPrefix "word64_" p) then Passes
    else
      case p of
        "int64_add" => Works | "int64_sub" => Works | "int64_mul" => Works | "int64_neg" => Works
      | "word64_add" => Works | "word64_sub" => Works | "word64_mul" => Works | "word64_neg" => Works
      | "word64_andb" => Works | "word64_orb" => Works | "word64_xorb" => Works | "word64_notb" => Works
      | "word64_to_int64" => Works | "word64_from_int64" => Works
      | "word64_lsl" => Shifts | "word64_lsr" => Shifts | "word64_asr" => Shifts
      | "int64_lt" => Compares | "int64_le" => Compares | "int64_gt" => Compares | "int64_ge" => Compares | "int64_order" => Compares
      | "word64_lt" => Compares | "word64_le" => Compares | "word64_gt" => Compares | "word64_ge" => Compares
      | "word64_order" => Compares
      | "word64_from_int" => Extends | "word64_from_word_x" => Extends
      | "int64_from_int" => Widens | "word64_from_word" => Widens
      | "int64_to_int" => Narrows | "word64_to_word" => Narrows | "word64_to_int" => Narrows | "word64_to_int_x" => Narrows
      | _ => Passes
  (* the divisions: the operation, whether signed, and the bits of their numbers *)
  fun division p =
    case p of
      "int_div" => SOME (ND.Div, true, 63) | "int_mod" => SOME (ND.Mod, true, 63)
    | "int_quot" => SOME (ND.Quot, true, 63) | "int_rem" => SOME (ND.Rem, true, 63)
    | "intinf_quot" => SOME (ND.Quot, true, 63) | "intinf_rem" => SOME (ND.Rem, true, 63)
    | "word_div" => SOME (ND.Div, false, 63) | "word_mod" => SOME (ND.Mod, false, 63)
    | "int64_div" => SOME (ND.Div, true, 64) | "int64_mod" => SOME (ND.Mod, true, 64)
    | "int64_quot" => SOME (ND.Quot, true, 64) | "int64_rem" => SOME (ND.Rem, true, 64)
    | "word64_div" => SOME (ND.Div, false, 64) | "word64_mod" => SOME (ND.Mod, false, 64)
    | _ => NONE
  (* The code of a division's steps, on the 64 bits in s0: Y and Z in the
     item's temporaries, those the steps want (divideTemps); a step alone
     wants X as little as them, whose register is then its scratch. *)
  fun divideTemps steps =
    case steps of
      _ :: _ :: _ => newV G :: (if List.exists (fn ND.Copy (ND.Z, _) => true | ND.Times (ND.Z, _, _) => true | _ => false) steps then [newV G] else [])
    | _ => []
  (* a number as an instruction's operand (as immOf's), else in a scratch register *)
  fun small k = IntInf.>= (k, ~1073741824) andalso IntInf.<= (k, 1073741823)
  fun andNumber (a, d, k, scratch) = if small k then N.andRI (a, d, IntInf.toInt k) else (N.movRI (a, scratch, k); N.andRR (a, d, scratch))
  fun divide (Env e, steps, temps) =
    let
      val a = #seq e
      val y = case temps of t :: _ => #d e t | [] => s1
      fun reg r = case r of ND.N => s0 | ND.X => s1 | ND.Y => y | ND.Z => #d e (List.last temps)
      fun step s =
        case s of
          ND.Copy (d, r) => N.movRR (a (), reg d, reg r)
        | ND.Set (d, k) => N.movRI (a (), reg d, k)
        | ND.Add (d, r) => N.addRR (a (), reg d, reg r)
        | ND.Sub (d, r) => N.subRR (a (), reg d, reg r)
        | ND.Xor (d, r) => N.xorRR (a (), reg d, reg r)
        | ND.Neg d => N.neg (a (), reg d)
        | ND.Shl (d, k) => N.shlRI (a (), reg d, k)
        | ND.Shr (d, k) => N.shrRI (a (), reg d, k)
        | ND.Sar (d, k) => N.sarRI (a (), reg d, k)
        | ND.And (d, k) => andNumber (a (), reg d, k, y)
        | ND.Times (d, r, k) =>
            if small k then N.mulRI (a (), reg d, reg r, IntInf.toInt k)
            else (N.movRI (a (), y, k); N.movRR (a (), reg d, reg r); N.mulRR (a (), reg d, y))
        | ND.High signed => M.mulHigh (a (), signed, reg ND.Y)
    in List.app step steps end
  fun negCond c =
    case c of
      N.Less => N.GreaterEq | N.GreaterEq => N.Less | N.LessEq => N.Greater | N.Greater => N.LessEq
    | N.Equal => N.NotEqual | N.NotEqual => N.Equal | N.Below => N.AboveEq | N.AboveEq => N.Below
    | N.BelowEq => N.Above | N.Above => N.BelowEq | _ => unsup "negCond"
  fun swapCond c =
    case c of
      N.Less => N.Greater | N.Greater => N.Less | N.LessEq => N.GreaterEq | N.GreaterEq => N.LessEq
    | N.Below => N.Above | N.Above => N.Below | N.BelowEq => N.AboveEq | N.AboveEq => N.BelowEq | c => c
  (* a real comparison as a relation of the first of its operands, as it wants them, to the second *)
  fun realCmpOperands (p, a, b) =
    case p of
      "real_gt" => (a, b, M.Greater) | "real_ge" => (a, b, M.GreaterEq)
    | "real_lt" => (b, a, M.Greater) | "real_le" => (b, a, M.GreaterEq)
    | _ => (a, b, M.Equal)

  (* the VM's fatal error code in C (aot.c, nat_h_fatal) *)
  fun fatalCode (Env e, code) =
    (N.movRI (#seq e (), M.cArg 1, IntInf.fromInt code); M.callC (#ins e, #helperOp e "fatal"))
  (* the VM's stub that leaves native code (jit->leave_at), s0 what the driver is to do: 1 the interpreter *)
  fun leave (Env e) = M.jumpPlace (#ins e, #helperOp e "leave")
  (* after a call into C that may have raised: on in the handler's native
     code (the count reloaded, D9 B), else the interpreter; fsz the bytes
     of reals kept on the machine stack *)
  fun toHandler (env as Env e, fsz) =
    let val a = #seq e val hand = #lab e ()
    in
      M.dropStack (#ins e, fsz);
      N.testRR (a (), s0, s0);
      #jcc e (N.Equal, hand);
      N.ld64 (a (), M.count, VMR, NL.VM_INSTRUCTIONS);
      M.jumpReg (#ins e, s0);
      #bind e hand;
      N.movRI (a (), s0, 1);
      leave env
    end
  (* what nat_h_poll (aot.c) said: 2 on, 1 the interpreter, else a
     handler's code -- those two in a block the function's polls share *)
  fun pollGone (env as Env e, fsz) =
    #shared e ("poll " ^ Int.toString fsz, fn () =>
      let val hand = #lab e ()
      in
        N.cmpRI (#seq e (), s0, 1);
        #jcc e (N.NotEqual, hand);
        M.dropStack (#ins e, fsz);
        leave env;
        #bind e hand;
        toHandler (env, fsz)
      end)
  fun afterPoll (env as Env e, fsz) =
    let val gone = pollGone (env, fsz)
    in N.cmpRI (#seq e (), s0, 2); #jcc e (N.NotEqual, gone) end
  (* the same of twice what it said, with the word's lowest bit besides,
     which nat_h_allocp and nat_h_applyp give in place of their answer *)
  fun pollGoneTwice (env as Env e, fsz) =
    #shared e ("poll twice " ^ Int.toString fsz, fn () =>
      let val gone = pollGone (env, fsz)
      in N.shrRI (#seq e (), s0, 1); #jmp e gone end)
  (* a room check's slow path where a frame is made for the VM's protocol:
     the room claimed up to the address in register at, then the call's
     poll (nat_h_growp, aot.c); the code goes on past the check, the
     registers live across it and also's kept *)
  fun claimRoom (env as Env e, at, also) =
    case #leaves e of
      NONE => #safe e {pre = fn _ => movRR (env, at, M.cArg 1), pushed = 0, helper = "growp", sync = true, also = also,
                       post = fn fsz => afterPoll (env, fsz)}
    | SOME leaves => leaves {pre = fn _ => movRR (env, at, M.cArg 1), pushed = 0, helper = "growf", arg = 2, also = also,
                             post = fn () => afterPoll (env, 0), after = fn _ => ()}
  (* a poll (D30 A): the flag tested; set, nat_h_poll (aot.c) raises the
     interrupt as the VM raises it, or says to go on -- or, in code made for
     fibers, nat_h_pollf gives another its turn. uses: what the item that
     polls reads after it, which where it is the last to read them no
     register is live with across it *)
  fun pollCode (env as Env e, uses) =
    let
      val back = #lab e ()
      fun looks _ = N.movRI (#seq e (), M.cArg 1, 0)
      val sl = #slow e (fn () =>
                 (case #leaves e of
                    NONE => #safe e {pre = looks, pushed = 0, helper = "poll", sync = true,
                                     also = uses, post = fn fsz => afterPoll (env, fsz)}
                  | SOME leaves => leaves {pre = looks, pushed = 0, helper = "pollf", arg = 2, also = uses,
                                           post = fn () => afterPoll (env, 0), after = fn _ => ()};
                  #jmp e back))
    in N.cmp32MI (#seq e (), VMR, NL.VM_INTERRUPT, 0); #jcc e (N.NotEqual, sl); #bind e back end

  fun selectFunc (info : progInfo, f : L.func)
      : {items : item vector, positions : places, handlers : int list, nblocks : int} =
    let
      val () = (items := []; positions := []; places := []; here := ~1; setHere (Option.map (fn sp => (sp, [])) (#pos f)))
      val fibers = #fibers info
      (* what a room check promises of the stack past the address it compares (vm_slack, vm.h) *)
      val slack = if fibers then NL.NATIVE_FIBER_SLACK else NL.NATIVE_SLACK
      val reps = #reps f
      fun repOf x = if x < Vector.length reps then Vector.sub (reps, x) else L.RAny
      val nvars = #nvars f
      val vmap = Array.array (nvars + 1, ~1)
      val consts : IntInf.int option array = Array.array (nvars + 1, NONE)
      val const64 : IntInf.int option array = Array.array (nvars + 1, NONE)  (* a 64-bit number's *)
      val uses = Array.array (nvars + 1, 0)
      fun use v = Array.update (uses, v, Array.sub (uses, v) + 1)
      val blocks = #blocks f
      val () = List.app (fn ({instrs, transfer, ...} : L.block) =>
                            (List.app (fn L.Def (x, oper) =>
                                            (List.app use (L.uses oper);
                                             case oper of
                                               L.Const (Literal.CInt64 n) => Array.update (const64, x, SOME n)
                                             | L.Const (Literal.CWord64 n) => Array.update (const64, x, SOME n)
                                             | _ => ())
                                        | _ => ()) instrs;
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
         read by the jumps back once they all are. In code made for fibers an
         allocation is none, of an interrupt nor of a turn (it may lie
         between a function's return and the reads of its results, and the
         libraries count on nothing coming between a step that takes a lock
         and the one that says so), and a loop that allocates and calls
         nothing polls at its jump back *)
      val nbk = Int.max (List.length blocks, 1)
      val pollsIn = Array.array (nbk, false)
      val selBlock = ref 0
      fun polled () = Array.update (pollsIn, !selBlock, true)
      (* a division by a constant that has steps: they, and its numbers' kind *)
      fun divided (p, vs) =
        case (division p, vs) of
          (SOME (oper, signed, bits), [_, b]) =>
            (case Array.sub (if bits = 64 then const64 else consts, b) of
               SOME c => Option.map (fn steps => {steps = steps, signed = signed, bits = bits})
                                    (ND.steps {oper = oper, signed = signed, bits = bits, divisor = c})
             | NONE => NONE)
        | _ => NONE
      (* such a one of 64-bit numbers works on their bits, any other is the primitive's *)
      fun use64Of (p, vs) =
        case use64 p of
          Passes => (case divided (p, vs) of SOME {bits = 64, ...} => Works | _ => Passes)
        | u => u
      (* A real's class: F (its bits in an xmm) where it is made by an
         operation on reals, or used by them often enough to be worth decoding
         once; else G, the value as it came (a box or an immediate), decoded at
         each use on reals. A real only passed on -- from a call or a record to
         a call, a record or a return -- is never decoded, nor spilled as a box
         made again. But a block's parameter only passed on in jumps to
         parameters that are F, and given in every jump to it what is F
         already, is F (fPassed), or each of those jumps would decode it: what
         a loop keeps for one within it. A 64-bit number as well, but that one
         made by an operation is F only where another reads it, or a block's
         parameter that is F takes it: else its value is made where it is,
         which is an immediate below 63 bits; and one widened from an int or a
         word, whose value it has, where its bits are read: not where it is but
         narrowed again (fNarrowed). *)
      val fUses = Array.array (nvars + 1, 0)
      val fNarrowed = Array.array (nvars + 1, false)
      val fMade = Array.array (nvars + 1, false)
      val fWidened = Array.array (nvars + 1, false)
      val fConst = Array.array (nvars + 1, false)
      val fPassed = Array.array (nvars + 1, false)
      val joined = Array.array (nvars + 1, false)
      fun read v = Array.update (fUses, v, Array.sub (fUses, v) + 1)
      val () =
        List.app (fn ({instrs, params, ...} : L.block) =>
                    (List.app (fn x => Array.update (joined, x, true)) params;
                     List.app (fn L.Def (x, L.Prim (p, vs)) =>
                                    (List.app read (realArgs (p, vs));
                                     if realMade p then Array.update (fMade, x, true) else ();
                                     case use64Of (p, vs) of
                                       Passes => if p = "poly_eq" andalso List.all (fn v => is64 (repOf v)) vs then List.app read vs else ()
                                     | Compares => List.app read vs
                                     | Narrows => List.app (fn v => Array.update (fNarrowed, v, true)) vs
                                     | Widens => Array.update (fWidened, x, true)
                                     | u => ((case (u, vs) of
                                                (Works, _) => List.app read vs
                                              | (Shifts, v :: _) => read v
                                              | _ => ());
                                             Array.update (fMade, x, true)))
                                | L.Def (x, L.Const (Literal.CReal _)) => Array.update (fConst, x, true)
                                | L.Def (x, L.Const (Literal.CInt64 _)) => Array.update (fConst, x, true)
                                | L.Def (x, L.Const (Literal.CWord64 _)) => Array.update (fConst, x, true)
                                | _ => ()) instrs)) blocks
      val () = List.app (fn x => Array.update (joined, x, false)) (#params f)
      fun isF x =
        Array.sub (fPassed, x)
        orelse (case repOf x of
                  L.RReal => Array.sub (fMade, x) orelse Array.sub (fUses, x) >= (if Array.sub (joined, x) then 1 else 2)
                | r =>
                    is64 r
                    andalso (if Array.sub (joined, x) orelse Array.sub (fMade, x) then Array.sub (fUses, x) > 0 orelse Array.sub (fNarrowed, x)
                             else Array.sub (fUses, x) >= (if Array.sub (fWidened, x) then 1 else 2)))
      (* fPassed: of all the parameters that may be so, those are left that
         neither a use nor a value given them rules out, whatever the others
         become, until none is *)
      fun hasBits r = r = L.RReal orelse is64 r
      fun mayPass x = hasBits (repOf x) andalso Array.sub (joined, x) andalso Array.sub (uses, x) > 0 andalso not (isF x)
      val passing = List.foldl (fn ({params, ...} : L.block, acc) => List.foldl (fn (x, acc) => if mayPass x then x :: acc else acc) acc params)
                               [] blocks
      val () =
        if null passing then ()
        else
          let
            val () = List.app (fn x => Array.update (fPassed, x, true)) passing
            (* a parameter and what a jump gives it *)
            val given =
              List.foldl (fn ({transfer, ...} : L.block, acc) =>
                            case transfer of
                              L.Goto (l, vs) =>
                                ListPair.foldl (fn (q, v, acc) => if hasBits (repOf q) orelse hasBits (repOf v) then (q, v) :: acc else acc) acc
                                               (case IntMap.find (paramsOf, l) of SOME ps => ps | NONE => [], vs)
                            | _ => acc) [] blocks
            fun bits v = isF v orelse Array.sub (fConst, v) orelse is64 (repOf v) andalso (Array.sub (fMade, v) orelse Array.sub (fWidened, v))
            (* the uses that are such jumps *)
            val jumps = Array.array (nvars + 1, 0)
            fun drop x = Array.update (fPassed, x, false)
            fun settle xs =
              let
                val () = List.app (fn x => Array.update (jumps, x, 0)) xs
                val () = List.app (fn (q, v) => if repOf q = repOf v andalso isF q then Array.update (jumps, v, Array.sub (jumps, v) + 1) else ()) given
                val () = List.app (fn (q, v) => if Array.sub (fPassed, q) andalso not (repOf q = repOf v andalso bits v) then drop q else ()) given
                val () = List.app (fn x => if Array.sub (jumps, x) < Array.sub (uses, x) then drop x else ()) xs
                val left = List.filter (fn x => Array.sub (fPassed, x)) xs
              in if List.length left = List.length xs then () else settle left end
          in settle passing end
      val () =
        List.app (fn ({transfer, ...} : L.block) =>
                    case transfer of
                      L.Goto (l, vs) =>
                        ListPair.app (fn (q, v) => if is64 (repOf v) andalso (Array.sub (fMade, v) orelse Array.sub (fWidened, v))
                                                      andalso Array.sub (fUses, v) = 0
                                                      andalso is64 (repOf q) andalso isF q
                                                   then Array.update (fUses, v, 1) else ())
                                     (case IntMap.find (paramsOf, l) of SOME ps => ps | NONE => [], vs)
                    | _ => ()) blocks
      (* every variable's vreg, made where it is first needed *)
      fun var x =
        let val v = Array.sub (vmap, x)
        in if v >= 0 then v else let val v = newV (if isF x then F else G) in Array.update (vmap, x, v); v end end
      fun setVar (x, v) = Array.update (vmap, x, v)

      (* a value (G) of a real (F): an immediate, zero's box, or a box made *)
      fun encodeOp (fv, gv) =
        emitI (plain ("encode", [fv], [gv], false, fn env as Env e =>
          let
            val s = #r e fv val d = #d e gv
            val back = #lab e ()
            val sl = #slow e (fn () =>
                       (#safe e {pre = fn _ => N.fmovRF (#seq e (), M.cArg 1, s), pushed = 0, helper = "mkreal",
                                 sync = true, also = [], post = fn _ => ()};
                        movRR (env, s0, d); #jmp e back))
          in NS.encodeReal (#seq e (), d, s, s1, sl); #bind e back end))
      (* the bits in s0 of a 64-bit number as its value in d: an immediate,
         or a box made *)
      fun value64 (env as Env e, signed, d) =
        let
          val a = #seq e val back = #lab e ()
          val sl = #slow e (fn () =>
                     (#safe e {pre = fn _ => movRR (env, s0, M.cArg 1), pushed = 0, helper = if signed then "mkint64" else "mkword64",
                               sync = true, also = [], post = fn _ => ()};
                      movRR (env, s0, d); #jmp e back))
        in
          if signed then (movRR (env, s0, s1); N.addRR (a (), s1, s0); #jcc e (N.Ov, sl); N.lea (a (), d, s1, 1))
          else (N.testRR (a (), s0, s0); #jcc e (N.Sign, sl); retag (env, s0, d));
          #bind e back
        end
      fun encode64 (fv, gv, signed) =
        emitI (plain ("encode64", [fv], [gv], false, fn env as Env e => (N.fmovRF (#seq e (), s0, #r e fv); value64 (env, signed, #d e gv))))
      (* the 64 bits of the number whose value is in r into d *)
      fun bits64 (env as Env e, signed, r, d) =
        let val seq = #seq e val box = #lab e () val done = #lab e ()
        in N.testRI (seq (), r, 1); #jcc e (N.Equal, box);
           movRR (env, r, d); (if signed then N.sarRI else N.shrRI) (seq (), d, 1); #jmp e done;
           #bind e box; N.ld64 (seq (), d, r, NL.OBJ_FIELDS);
           #bind e done
        end
      (* in an item's slow path: the value of the real in f into
         register d, its word or a box made *)
      (* a real encoded in a slow path: also, the item's uses read after it,
         which the box's helper must not lose (a use whose last read is the
         item is no register kept across a call otherwise) *)
      fun encodeIn (env as Env e, f, d, also) =
        let
          val back = #lab e ()
          val sl = #slow e (fn () =>
                     (#safe e {pre = fn _ => N.fmovRF (#seq e (), M.cArg 1, f), pushed = 0, helper = "mkreal",
                               sync = true, also = also, post = fn _ => ()};
                      movRR (env, s0, d); #jmp e back))
        in NS.encodeReal (#seq e (), d, f, s1, sl); #bind e back end
      (* of a variable of representation r *)
      fun decodeOp (r, gv, fv) =
        emitI (plain ("decode", [gv], [fv], false, fn env as Env e =>
          if is64 r then (bits64 (env, signed r, #r e gv, s0); N.fmovFR (#seq e (), #d e fv, s0))
          else (movRR (env, #r e gv, s0); NS.decodeReal (#seq e (), #d e fv, s0, s1))))
      (* constants: made again at each use (no register held for them, none
         spilled), or an immediate where an instruction takes one *)
      val constVal : IntInf.int option array = Array.array (nvars + 1, NONE)   (* a tagged immediate's word *)
      val realConst : int option array = Array.array (nvars + 1, NONE)       (* a real's, by its constant *)
      val boxConst : int option array = Array.array (nvars + 1, NONE)        (* and its box's, by its constant *)
      (* the value a real was decoded from -- its box, or its immediate --
         given again where the real is wanted as a value, rather than a box
         made of the same bits (tier 2 keeps a real's box where its bits did
         not change too: compile.c, jit_h_box_real) *)
      val realSrc : int option array = Array.array (nvars + 1, NONE)
      fun tableLoad (Env e, ix, d) =
        (N.ld64 (#seq e (), s0, VMR, NL.VM_CONSTS); N.ld64 (#seq e (), d, s0, vsize * ix))
      fun valueOf x =
        case Array.sub (constVal, x) of
          SOME k => let val d = newV G in emitI (plain ("const", [], [d], false, fn Env e => N.movRI (#seq e (), #d e d, k))); d end
        | NONE =>
        case (case Array.sub (realConst, x) of NONE => Array.sub (boxConst, x) | c => c) of
          SOME ix =>
            let val d = newV G
            in emitI (plain ("const", [], [d], false, fn env as Env e => tableLoad (env, ix, #d e d))); d end
        | NONE =>
            let val v = var x
            in if clsOf v = G then v
               else case Array.sub (realSrc, x) of
                      SOME g => g
                    | NONE => let val g = newV G val r = repOf x
                              in if is64 r then encode64 (v, g, signed r) else encodeOp (v, g); g end
            end
      (* the bits of a real, or of a 64-bit number: of representation r where
         they are read, which x's own need not say (a value out of a datatype
         whose arguments the compiler does not know) *)
      fun bitsFor (r, x) =
        case Array.sub (realConst, x) of
          SOME ix =>
            let val d = newV F
            in emitI (plain ("rconst", [], [d], false, fn Env e => #real e (ix, #d e d))); d end
        | NONE =>
        case Array.sub (const64, x) of
          SOME k =>
            let val d = newV F
            in emitI (plain ("const64", [], [d], false, fn Env e => (N.movRI (#seq e (), s0, k); N.fmovFR (#seq e (), #d e d, s0)))); d end
        | NONE =>
            let val v = var x
            in if clsOf v = F then v else let val d = newV F in decodeOp (r, v, d); d end end
      fun realOf x = bitsFor (L.RReal, x)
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
        if isF x then let val v = var x in decodeOp (repOf x, g, v); Array.update (realSrc, x, SOME g) end
        else setVar (x, g)
      (* x defined by the bits f: x is f, or f's value where x is not of class F *)
      fun defReal (x, f) =
        if isF x then setVar (x, f)
        else let val g = newV G val r = repOf x in if is64 r then encode64 (f, g, signed r) else encodeOp (f, g); setVar (x, g) end
      (* a 64-bit number as an operation reads it: its bits, its value, or a constant *)
      datatype number = Bits of int | Value of int | Number of IntInf.int
      fun numberOf x =
        case Array.sub (const64, x) of
          SOME k => Number k
        | NONE => let val v = var x in if clsOf v = F then Bits v else Value v end
      fun numbers ns = List.mapPartial (fn Bits v => SOME v | Value v => SOME v | Number _ => NONE) ns
      fun bitsOf (env as Env e, signed, n, d) =
        case n of
          Bits v => N.fmovRF (#seq e (), d, #r e v)
        | Value v => bits64 (env, signed, #r e v, d)
        | Number k => N.movRI (#seq e (), d, k)
      fun newG () = newV G

      (* ---- the primitives' general path: the C of the VM's table
         (prim_table), its arguments pushed above the frame's slots and what
         is saved, the VM exact; after a raise, the handler's code or the
         interpreter ---- *)
      fun primCall (env as Env e, p, args : field list, d : int option, also : int list) =
        case (#leaves e, Prims.switches p) of
          (SOME leaves, true) =>
            (* one that may give the worker to another fiber (nat_h_switch,
               aot.c): its result is where the first argument was once the
               fiber is back, whoever put it there *)
            let val fr = #frame e
            in
              leaves {pre = fn k => (pushArgs (env, fr + k, args); N.movRI (#seq e (), M.cArg 1, IntInf.fromInt (#primIx info p))),
                      pushed = List.length args, helper = "switch", arg = 2, also = also,
                      post = fn () => afterPoll (env, 0), after = fn k => loadSlot (env, fr + k, s1)};
              case d of SOME d => movRR (env, s1, #d e d) | NONE => ()
            end
        | _ => helperCall (env, p, "P" ^ Int.toString (#primIx info p), args, d, also)
      and pushArgs (env as Env e, at, args : field list) =
        ignore (List.foldl (fn (FV v, j) => (storeSlot (env, #r e v, j); j + 1)
                             | (FI c, j) => (N.st64i (#seq e (), BASE, slotAt j, c); j + 1)) at args)
      (* and a helper's of the same protocol *)
      and helperCall (env as Env e, p, helper, args : field list, d : int option, also : int list) =
        let
          val a = #seq e val fr = #frame e
          val kr = ref 0
        in
          #safe e {pre = fn k => (kr := k; pushArgs (env, fr + k, args)),
                   pushed = List.length args, helper = helper, sync = true, also = also,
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
                                      M.cmpInt (a (), s0, 1);
                                      #jcc e (N.Equal, raised);
                                      if world then
                                        let val neither = #lab e ()
                                        in
                                          M.cmpInt (a (), s0, 2);
                                          #jcc e (N.NotEqual, neither);
                                          M.dropStack (#ins e, fsz);
                                          N.movRI (a (), s0, 1);
                                          leave env;
                                          #bind e neither
                                        end
                                      else ();
                                      fatalCode (env, 5);
                                      #bind e raised;
                                      (* the handler vm_raise popped: its entry is still there *)
                                      N.ld64 (a (), s0, VMR, NL.VM_HP);
                                      N.mulRI (a (), s0, s0, NL.HANDLER_SIZE);
                                      N.addRM (a (), s0, VMR, NL.VM_HANDLERS);
                                      N.ld64 (a (), s0, s0, NL.HANDLER_NATIVE);
                                      toHandler (env, fsz)
                                    end)
                     in
                       M.cmpInt (a (), s0, 0);
                       #jcc e (N.NotEqual, gone);
                       (* a callback's instructions, as tier 2 takes them (emit.c, emit_PRIM) *)
                       if p = "foreign" orelse p = "address_call" then N.ld64 (a (), M.count, VMR, NL.VM_INSTRUCTIONS) else ();
                       (* the result where the first argument was *)
                       loadSlot (env, fr + !kr, s1)
                     end};
          case d of SOME d => movRR (env, s1, #d e d) | NONE => ()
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
      (* An array of a length known here, just made: its variable and its
         length, for as long as nothing has been selected since that may
         collect (newArrayAfter). It is then in the nursery, or there is
         none -- an object as short is in no old chunk, for a nursery has
         4 KB or more and the large objects begin at a quarter of it
         (runtime/gc/nursery.c, nursery_start) --, so that a store into it at
         a known place is the fill of a new object, as an allocation's of
         its fields: no index to check and no barrier. A front end's vectors
         are made so (MidBuilder.emitVector). *)
      val newArray : (int * int) option ref = ref NONE
      val newArrayMost = 64
      fun initialises [a, i, v] =
            (case (!newArray, constArg i) of
               (SOME (made, n), SOME k) =>
                 (* (a real's box would be made first, which may collect) *)
                 a = made andalso IntInf.>= (k, 0) andalso IntInf.< (k, IntInf.fromInt n) andalso not (isF v)
             | _ => false)
        | initialises _ = false
      fun newArrayAfter (x, oper) =
        case oper of
          L.Prim ("array_new", [n, _]) =>
            (case constArg n of
               SOME k => if IntInf.> (k, 0) andalso IntInf.<= (k, IntInf.fromInt newArrayMost) then SOME (x, IntInf.toInt k) else NONE
             | NONE => NONE)
        | L.Prim ("array_update", vs) => if initialises vs then !newArray else NONE
        | L.Const _ => !newArray
        | L.Unit => !newArray
        | L.Con0 _ => !newArray
        | L.Global _ => !newArray
        | L.Slot _ => !newArray
        | L.Env _ => !newArray
        | L.Self => !newArray
        | L.Select _ => !newArray
        | L.Decon _ => !newArray
        | L.Field _ => !newArray
        | _ => NONE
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
          val () = if fibers then () else polled ()
        in
          emitI (memOk (plain ("alloc", fvs, [d], true, fn env as Env e =>
            let
              val a = #seq e val dr = #d e d
              val back = #lab e ()
              val sl = #slow e (fn () =>
                         (NS.allocUndo (a (), kind, n);
                          (* the allocation's limit is a poll (D30 B):
                             nat_h_allocp takes an interrupt that made it 0
                             before it makes the object, as a jump back
                             takes it, and then says where to go on, an odd
                             word, in the object's place. In code made for
                             fibers it is none *)
                          #safe e {pre = fn _ => (N.movRI (a (), M.cArg 1, IntInf.fromInt kind); N.movRI (a (), M.cArg 2, IntInf.fromInt contag);
                                                  N.movRI (a (), M.cArg 3, IntInf.fromInt n)),
                                   pushed = 0, helper = if fibers then "alloc" else "allocp", sync = true, also = fvs,
                                   post = fn fsz =>
                                            if fibers then ()
                                            else let val gone = pollGoneTwice (env, fsz)
                                                 in N.testRI (a (), s0, 1); #jcc e (N.NotEqual, gone) end};
                          movRR (env, s0, dr);
                          (* the header written as the fast path writes it *)
                          #jmp e back))
            in
              NS.alloc (a (), kind, contag, n, dr, sl);
              #bind e back;
              ignore (List.foldl (fn (FV v, i) =>
                                       ((case #opnd e v of
                                           InReg r => NS.storeField (a (), dr, i, r)
                                         | InSlot s => (loadSlot (env, s, s0); NS.storeField (a (), dr, i, s0)));
                                        i + 1)
                                   | (FI k, i) => (N.st64i (a (), dr, NL.OBJ_FIELDS + vsize * i, k); i + 1))
                                 0 fields)
            end), fvs));
          defValue (x, d)
        end

      (* a store into field i of an object, with the generational barrier
         where v may be a pointer. What it overwrites goes to the log first
         where there are several workers, out of line; and while a cycle of
         the low-pause collector marks the store is C's (nat_h_store) *)
      fun storeField (oG, i, vG, vImm) =
        let val t = newG ()
        in
          emitI (op' {name = "store", uses = [oG, vG], defs = [], temps = if vImm then [] else [t], early = false,
                      clobAll = false, targets = [], exit = false, emit = fn env as Env e =>
            let
              val a = #seq e val ob = #r e oG val v = #r e vG
              val back = #lab e () val stores = #lab e ()
              val sl = #slow e (fn () =>
                         let val c = #lab e ()
                         in
                           NS.log (a (), ob, ob, i, s0, s1, c);
                           #jmp e stores;
                           #bind e c;
                           #safe e {pre = fn _ => (parMoves ([(M.cArg 1, ob), (M.cArg 3, v)], fn (s, d) => movRR (env, s, d), s0);
                                                   N.movRI (a (), M.cArg 2, IntInf.fromInt i)),
                                    pushed = 0, helper = "store", sync = false, also = [], post = fn _ => ()};
                           #jmp e back
                         end)
            in
              NS.needUnmarked (a (), sl);
              #bind e stores;
              if vImm then NS.storeField (a (), ob, i, v)
              else NS.setField (a (), ob, i, v, s0, s1, #d e t);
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
          FI k => N.cmpRI (#seq e (), #r e a, k)
        | FV b => N.cmpRR (#seq e (), #r e a, #r e b)
      fun boolOf (Env e, c, dr) = M.bool (#seq e (), c, dr)
      fun cmpValue (x, c0, a0, b0) =
        let val (a, bf, c) = cmpOps (c0, a0, b0) val d = newG ()
        in
          emitI (plain ("cmp", a :: fvs [bf], [d], true, fn env as Env e => (cmpCode (env, a, bf); boolOf (env, c, #d e d))));
          setVar (x, d)
        end
      fun realCmpValue (x, p, a, b) =
        let val d = newG () val (u, w, r) = realCmpOperands (p, a, b)
        in
          emitI (plain ("rcmp", [a, b], [d], true, fn Env e => M.realBool (#seq e (), r, #r e u, #r e w, #d e d)));
          setVar (x, d)
        end
      (* d may share a's register or b's *)
      fun realArith (x, oper, a, b) =
        let val d = newV F
        in
          emitI (plain ("rarith", [a, b], [d], false, fn Env e => M.arithmetic (#seq e (), oper, #d e d, #r e a, #r e b)));
          defReal (x, d)
        end
      fun realMask (x, a, oper) =
        let val d = newV F
        in
          emitI (plain ("rmask", [a], [d], true, fn Env e => oper (#seq e (), #d e d, #r e a)));
          defReal (x, d)
        end

      (* ---- an element, a length, a byte ---- *)
      (* the index's payload into s0, checked against the object's length *)
      fun indexCheck (env as Env e, ar, ir, sl) =
        (movRR (env, ir, s0); NS.untagInt (#seq e (), s0); NS.checkIndex (#seq e (), ar, s0, s1, sl))
      fun element (x, p, vs) =
        case vs of
          [a0, i0] =>
            let val a = valueOf a0 val i = valueOf i0 val d = newG ()
            in withSlow (p, p, [FV a, FV i], d, false, fn (env as Env e, sl) =>
                 (indexCheck (env, #r e a, #r e i, sl); NS.loadElement (#seq e (), #d e d, #r e a, s0)));
               defValue (x, d)
            end
        | _ => unsup "element"
      (* a length: one that the object's header does not say the primitive's *)
      fun len (x, p, vs) =
        case vs of
          [a0] =>
            let val a = valueOf a0 val d = newG ()
            in
              withSlow (p, p, [FV a], d, false, fn (env as Env e, sl) =>
                (NS.loadLength (#seq e (), s0, #r e a, sl); retag (env, s0, #d e d)));
              setVar (x, d)
            end
        | _ => unsup "length"
      fun byteAt (x, p, vs) =
        case vs of
          [a0, i0] =>
            let val a = valueOf a0 val i = valueOf i0 val d = newG ()
            in withSlow (p, p, [FV a, FV i], d, false, fn (env as Env e, sl) =>
                 (indexCheck (env, #r e a, #r e i, sl);
                  movRR (env, #r e a, s1);
                  NS.stringByte (#seq e (), s0, s1, s0);
                  retag (env, s0, #d e d)));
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
          (* a word operation of the sequences, in place: x the result's
             register, a copy of the first operand; a slow path no sequence
             of this build takes (an unbound label: the function is refused
             should one jump to it) *)
          fun wordOp (name, op2, commutes, clobbersY) =
            let val (a, b) = g2 ()
            in simple (name, clobbersY, [a, b], fn (env as Env e, d) =>
                 let val seq = #seq e val dr = #d e d val ra = #r e a val rb = #r e b val none = #lab e ()
                 in
                   if clobbersY then (movRR (env, rb, s1); movRR (env, ra, dr); op2 (seq (), dr, s1, none))
                   else if dr = rb andalso dr <> ra then
                     (if commutes then op2 (seq (), dr, ra, none)
                      else (movRR (env, ra, s1); op2 (seq (), s1, rb, none); movRR (env, s1, dr)))
                   else if ra = rb then (movRR (env, ra, s1); movRR (env, ra, dr); op2 (seq (), dr, s1, none))
                   else (movRR (env, ra, dr); op2 (seq (), dr, rb, none))
                 end)
            end
          (* to sl unless both words in ra and rb are immediates; s0 clobbered *)
          fun bothImm (env as Env e, ra, rb, sl) =
            (movRR (env, ra, s0); N.andRR (#seq e (), s0, rb); N.testRI (#seq e (), s0, 1); #jcc e (N.Equal, sl))
          (* a Word shift by a count in a register, the count in s0 and the
             value in s1; 63 and more give 0 *)
          fun wshiftVar left =
            let val (a, b) = g2 ()
            in simple (p, true, [a, b], fn (env as Env e, d) =>
                 let val seq = #seq e val dr = #d e d val big = #lab e () val done = #lab e ()
                 in movRR (env, #r e b, s0); N.shrRI (seq (), s0, 1);
                    N.cmpRI (seq (), s0, 63); #jcc e (N.AboveEq, big);
                    movRR (env, #r e a, s1);
                    if left then N.subRI (seq (), s1, 1) else ();
                    M.shift (seq (), left);
                    N.orRI (seq (), s1, 1);
                    movRR (env, s1, dr); #jmp e done;
                    #bind e big; N.movRI (seq (), dr, 1);
                    #bind e done
                 end)
            end
          (* the payloads of ra and rb, signed, into s0 and s1, to sl for a
             divisor of 0 (Div) or ~1 (Overflow at the least int), the primitive's *)
          fun divisors (env as Env e, ra, rb, sl) =
            let val seq = #seq e
            in movRR (env, rb, s1); N.sarRI (seq (), s1, 1);
               N.cmpRI (seq (), s1, 0); #jcc e (N.Equal, sl);
               N.cmpRI (seq (), s1, ~1); #jcc e (N.Equal, sl);
               movRR (env, ra, s0); N.sarRI (seq (), s0, 1)
            end
          (* SML's div and mod (to minus infinity). The remainder by a power
             of two, which the size of a hash table often is, is the
             dividend's low bits, a negative one's too, and needs no
             division, as at tier 2 (emit.c); no negative divisor passes for
             one, a payload being 63 bits. *)
          fun idivmod isDiv =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                 (divisors (env, #r e a, #r e b, sl);
                  if isDiv then M.divFloor (#seq e (), #ins e, true)
                  else
                    let val seq = #seq e val low = #d e d val general = #lab e () val done = #lab e ()
                    in
                      N.lea (seq (), low, s1, ~1); N.testRR (seq (), low, s1); #jcc e (N.NotEqual, general);
                      N.andRR (seq (), s0, low); #jmp e done;
                      #bind e general; M.divFloor (seq (), #ins e, false);
                      #bind e done
                    end;
                  retag (env, s0, #d e d)));
               setVar (x, d)
            end
          (* A store into a cell that fibers share (Atomic; docs/ir.md,
             What fibers share), a ref or an element of an array, which
             gives nothing, what the cell held or whether it stored: one
             instruction of the machine's, the barrier before it, and the
             slow path, which does all of it in C, before both. The word
             stored goes into a register of its own, which an exchange
             leaves the old one in; a swap compares with s0. *)
          fun shared (isArray, what) =
            let
              val gs = List.map valueOf vs
              val (cell, ix, given) =
                case (isArray, gs) of
                  (false, r :: given) => (r, NONE, given)
                | (true, r :: i :: given) => (r, SOME i, given)
                | _ => unsup p
              val (old, v) = case (what, given) of (Swap, [c, v]) => (SOME c, v) | (_, [v]) => (NONE, v) | _ => unsup p
              val imm = isImmRep (repOf (List.last vs))
              val d = newG () val at = newG () val t1 = newG () val t2 = newG ()
              val unit = what = Put
            in
              emitI (op' {name = p, uses = gs, defs = if unit then [] else [d],
                          temps = (if unit then [d] else []) @ (if isArray then [at] else []) @ (if imm then [] else [t1, t2]),
                          early = true, clobAll = false, targets = [], exit = false, emit = fn env as Env e =>
                let
                  val seq = #seq e val r = #r e cell val vr = #r e v val dr = #d e d
                  val back = #lab e () val stores = #lab e ()
                  val sl = #slow e (fn () =>
                             (primCall (env, p, List.map FV gs, if unit then NONE else SOME d, gs); #jmp e back))
                  val to = case ix of
                             SOME i => (indexCheck (env, r, #r e i, sl); NS.elementAddress (seq (), #d e at, r, s0); #d e at)
                           | NONE => r
                  val logs = #slow e (fn () => (NS.log (seq (), r, to, 0, s0, s1, sl); #jmp e stores))
                in
                  NS.needUnmarked (seq (), logs);
                  #bind e stores;
                  case old of
                    SOME c =>
                      (movRR (env, #r e c, s0);
                       if imm then NS.swapImm (seq (), to, s0, vr)
                       else NS.swap (seq (), r, to, s0, vr, s1, #d e t1, #d e t2);
                       boolOf (env, N.Equal, dr))
                  | NONE =>
                      (movRR (env, vr, dr);
                       if imm then NS.exchangeImm (seq (), to, dr)
                       else NS.exchange (seq (), r, to, dr, s1, #d e t1, #d e t2));
                  #bind e back
                end});
              if unit then Array.update (constVal, x, SOME 1)
              else if isSome old then setVar (x, d)
              else defValue (x, d)
            end
          (* = in line where it is decided without a walk: the same word
             (equal); for poly_eq an immediate and another word (unequal: a
             value of an equality type is an immediate or a pointer by its value
             alone), for string_eq two lengths that differ (unequal), the same
             short of the escape's the bytes compared; else the primitive *)
          fun eqFast poly =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                 let val seq = #seq e val dr = #d e d val ra = #r e a val rb = #r e b
                     val yes = #lab e () val done = #lab e ()
                 in N.cmpRR (seq (), ra, rb); #jcc e (N.Equal, yes);
                    if poly then
                      (movRR (env, ra, s0); N.orRR (seq (), s0, rb);
                       N.testRI (seq (), s0, 1); #jcc e (N.Equal, sl))
                    else
                      let val lp = #lab e () val no = #lab e ()
                      in NS.loadLength (seq (), s0, ra, sl); M.cmpIntM (seq (), s0, rb, NL.OBJ_LEN);
                         #jcc e (N.NotEqual, no);
                         M.zero (seq (), s1);
                         #bind e lp; N.cmpRR (seq (), s1, s0); #jcc e (N.AboveEq, yes);
                         M.ld8x (seq (), dr, ra, s1, NL.OBJ_FIELDS);
                         M.cmpByteAt (seq (), dr, rb, s1, NL.OBJ_FIELDS); #jcc e (N.NotEqual, no);
                         N.addRI (seq (), s1, 1); #jmp e lp;
                         #bind e no
                      end;
                    N.movRI (seq (), dr, 1); #jmp e done;
                    #bind e yes; N.movRI (seq (), dr, 3);
                    #bind e done
                 end);
               setVar (x, d)
            end
          fun wshiftConst left =
            case (vs, case vs of [_, b0] => constArg b0 | _ => NONE) of
              ([a0, _], SOME k) =>
                let val a = valueOf a0 val k = shiftBy k
                in simple (p, true, [a], fn (env as Env e, d) =>
                     let val seq = #seq e val dr = #d e d
                     in if k >= 63 then N.movRI (seq (), dr, 1)
                        else (movRR (env, #r e a, dr);
                              if left then N.subRI (seq (), dr, 1) else ();
                              if k > 0 then (if left then N.shlRI else N.shrRI) (seq (), dr, k) else ();
                              N.orRI (seq (), dr, 1))
                     end)
                end
            | _ => wshiftVar left
          (* one operand, in place: a check of the sequences', the result the operand *)
          fun checked (name, chk) =
            let val a = g1 () val d = newG ()
            in withSlow (name, p, [FV a], d, false, fn (env as Env e, sl) => (chk (#seq e (), #r e a, sl); movRR (env, #r e a, #d e d)));
               setVar (x, d)
            end
          (* an immediate as it is, to the primitive what is a box *)
          fun immediate early =
            let val a = g1 () val d = newG ()
            in withSlow (p, p, [FV a], d, early, fn (env as Env e, sl) =>
                 (N.testRI (#seq e (), #r e a, 1); #jcc e (N.Equal, sl); movRR (env, #r e a, #d e d)));
               setVar (x, d)
            end
          (* the order of two ints, chars or words by their words, which the tag keeps *)
          fun orderOf (Env e, ge, gt, dr) = M.order (#seq e (), ge, gt, dr)
          fun order (ge, gt) =
            case vs of
              [a0, b0] =>
                let val a = valueOf a0 val bf = case immOf b0 of SOME k => FI k | NONE => FV (valueOf b0)
                in simple (p, false, a :: fvs [bf], fn (env as Env e, d) => (cmpCode (env, a, bf); orderOf (env, ge, gt, #d e d)))
                end
            | _ => unsup p
          (* IntInf.int's comparisons and order where both are immediates: an int's; else the primitive *)
          fun intinfCmp (c, isOrder) =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, false, fn (env as Env e, sl) =>
                 let val ra = #r e a val rb = #r e b val dr = #d e d
                 in bothImm (env, ra, rb, sl); N.cmpRR (#seq e (), ra, rb);
                    if isOrder then orderOf (env, N.GreaterEq, N.Greater, dr) else boolOf (env, c, dr)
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
          (* SML's quot and rem (to zero), as idivmod *)
          fun iquotrem (isQuot, imms) =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                 (if imms then bothImm (env, #r e a, #r e b, sl) else ();
                  divisors (env, #r e a, #r e b, sl);
                  M.divTrunc (#seq e (), #ins e, isQuot);
                  retag (env, s0, #d e d)));
               setVar (x, d)
            end
          (* a word's div and mod, unsigned; a divisor of 0 the primitive's *)
          fun udivmod isDiv =
            let val (a, b) = g2 () val d = newG ()
            in withSlow (p, p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                 (M.halve (#seq e (), s1, #r e b); #jcc e (N.Equal, sl);
                  movRR (env, #r e a, s0); N.shrRI (#seq e (), s0, 1);
                  M.divUnsigned (#seq e (), #ins e, isDiv);
                  retag (env, s0, #d e d)));
               setVar (x, d)
            end
          (* by a constant whose steps are known: of an IntInf.int (imms) the immediates alone *)
          fun byConstant (imms, signed, steps) =
            let
              val (a, b) = case vs of [a0, b0] => (valueOf a0, if imms then [fieldOf b0] else []) | _ => unsup p
              val d = newG () val temps = divideTemps steps
            in
              emitI (op' {name = p, uses = a :: fvs b, defs = [d], temps = temps, early = false, clobAll = false, targets = [], exit = false,
                          emit = fn env as Env e =>
                let
                  val back = #lab e ()
                  fun shifted shift = (movRR (env, #r e a, #d e d); shift (#seq e (), #d e d); N.orRI (#seq e (), #d e d, 1))
                in
                  if imms then
                    let val sl = #slow e (fn () => (primCall (env, p, FV a :: b, SOME d, a :: fvs b); #jmp e back))
                    in N.testRI (#seq e (), #r e a, 1); #jcc e (N.Equal, sl) end
                  else ();
                  case steps of
                    (* (a power of two's, done on the word, whose tag is its lowest bit) *)
                    [ND.And (_, k)] => (movRR (env, #r e a, #d e d); andNumber (#seq e (), #d e d, tagged k, s1))
                  | [ND.Sar (_, k)] => shifted (fn (a, r) => N.sarRI (a, r, k))
                  | [ND.Shr (_, k)] => shifted (fn (a, r) => N.shrRI (a, r, k))
                  | _ =>
                      (movRR (env, #r e a, s0); (if signed then N.sarRI else N.shrRI) (#seq e (), s0, 1);
                       divide (env, steps, temps);
                       retag (env, s0, #d e d));
                  #bind e back
                end});
              setVar (x, d)
            end
          (* ---- Int64.int and Word64.word, on their 64 bits ---- *)
          (* an operation of one or two: their bits in s0 and s1, code on
             them, which leaves the result's in s0 (ov () the label it goes
             to where that overflows), its temporaries temps; the result its
             bits, or its value *)
          fun op64 (args, code) = op64With (args, [], code)
          and op64With (args, temps, code) =
            let
              val sg = readsSigned p
              val ns = List.map numberOf args
              val toF = isF x
              val d = if toF then newV F else newG ()
            in
              emitI (op' {name = p, uses = numbers ns, defs = [d], temps = temps, early = false, clobAll = false, targets = [],
                          exit = false, emit = fn env as Env e =>
                let
                  fun ov () = #slow e (fn () => helperCall (env, p, "overflow", [], NONE, []))
                in
                  (case ns of
                     [a, b] => (bitsOf (env, sg, b, s1); bitsOf (env, sg, a, s0))
                   | [a] => bitsOf (env, sg, a, s0)
                   | _ => unsup p);
                  code (env, ov);
                  if toF then N.fmovFR (#seq e (), #d e d, s0) else value64 (env, makesSigned p, #d e d)
                end});
              setVar (x, d)
            end
          (* a comparison of two, or their order; the bits of the second in d
             for the while: early, it is no operand's register *)
          fun cmp64 (c, isOrder) =
            case vs of
              [a0, b0] =>
                let val a = numberOf a0 val b = numberOf b0 val sg = readsSigned p orelse signed (repOf a0)   (* (or poly_eq's) *)
                in simple (p, true, numbers [a, b], fn (env as Env e, d) =>
                     let val t = #d e d
                     in bitsOf (env, sg, b, t); bitsOf (env, sg, a, s0);
                        N.cmpRR (#seq e (), s0, t);
                        if isOrder then (if sg then orderOf (env, N.GreaterEq, N.Greater, t) else orderOf (env, N.AboveEq, N.Above, t))
                        else boolOf (env, c, t)
                     end)
                end
            | _ => unsup p
          (* a shift, of zeros from 64 on: by a constant, or by the word's value *)
          fun shift64 left =
            case vs of
              [a0, b0] =>
                (case constArg b0 of
                   SOME k =>
                     let val k = shiftBy k
                     in op64 ([a0], fn (Env e, _) => if k >= 64 then N.movRI (#seq e (), s0, 0)
                                                     else if k = 0 then () else (if left then N.shlRI else N.shrRI) (#seq e (), s0, k))
                     end
                 | NONE =>
                     let val a = numberOf a0 val b = valueOf b0 val toF = isF x val d = if toF then newV F else newG ()
                     in
                       emitI (plain (p, b :: numbers [a], [d], false, fn env as Env e =>
                         let val seq = #seq e val big = #lab e () val done = #lab e ()
                         in bitsOf (env, false, a, s1);
                            movRR (env, #r e b, s0); N.shrRI (seq (), s0, 1);
                            N.cmpRI (seq (), s0, 64); #jcc e (N.AboveEq, big);
                            M.shift (seq (), left); movRR (env, s1, s0); #jmp e done;
                            #bind e big; N.movRI (seq (), s0, 0);
                            #bind e done;
                            if toF then N.fmovFR (seq (), #d e d, s0) else value64 (env, false, #d e d)
                         end));
                       setVar (x, d)
                     end)
            | _ => unsup p
          (* the same 64 bits, read as the other type *)
          fun reread () =
            case vs of
              [a0] => (case (numberOf a0, isF x) of
                         (Bits v, true) => setVar (x, v)
                       | _ => op64 ([a0], fn _ => ()))
            | _ => unsup p
          (* an int's or a word's value as a 64-bit number, whose value it is too *)
          fun widened () =
            let val a = g1 ()
            in
              if isF x then
                let val v = var x val sg = makesSigned p
                in emitI (plain (p, [a], [v], false, fn env as Env e =>
                     (movRR (env, #r e a, s0); (if sg then N.sarRI else N.shrRI) (#seq e (), s0, 1); N.fmovFR (#seq e (), #d e v, s0))));
                   Array.update (realSrc, x, SOME a)
                end
              else same a
            end
          (* an int, or a word read as one, as a Word64.word: its sign in the bits above *)
          fun extended () =
            let val a = g1 () val toF = isF x val d = if toF then newV F else newG ()
            in
              emitI (plain (p, [a], [d], false, fn env as Env e =>
                (movRR (env, #r e a, s0); N.sarRI (#seq e (), s0, 1);
                 if toF then N.fmovFR (#seq e (), #d e d, s0) else value64 (env, false, #d e d))));
              setVar (x, d)
            end
          (* and one as a word, its low 63 bits *)
          fun lowWord () =
            case vs of
              [a0] => (case numberOf a0 of
                         Value _ => immediate true
                       | a => simple (p, false, numbers [a], fn (env as Env e, d) => (bitsOf (env, false, a, s0); retag (env, s0, #d e d))))
            | _ => unsup p
          (* or as an int, of its bits signed or not; Overflow past an int *)
          fun toInt sg =
            case vs of
              [a0] =>
                let val a = numberOf a0
                in simple (p, false, numbers [a], fn (env as Env e, d) =>
                     let val seq = #seq e fun ov () = #slow e (fn () => helperCall (env, p, "overflow", [], NONE, []))
                     in
                       bitsOf (env, readsSigned p, a, s0); movRR (env, s0, s1);
                       if sg then (N.addRR (seq (), s1, s0); #jcc e (N.Ov, ov ()); N.lea (seq (), #d e d, s1, 1))
                       else (N.shrRI (seq (), s1, 62); N.testRR (seq (), s1, s1); #jcc e (N.NotEqual, ov ()); retag (env, s0, #d e d))
                     end)
                end
            | _ => unsup p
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
                  val seq = #seq e val ra = #r e a val rb = #r e b val dr = #d e d
                  val n = #d e t1 val i = #d e t2 val c = #d e t3
                  val back = #lab e ()
                  val sl = #slow e (fn () => (primCall (env, p, [FV a, FV b], SOME d, [a, b]); #jmp e back))
                  val words = #lab e () val bytes = #lab e () val lengths = #lab e () val done = #lab e ()
                in
                  NS.loadLength (seq (), s0, ra, sl);
                  NS.loadLength (seq (), s1, rb, sl);
                  M.minimum (seq (), n, s0, s1);
                  M.zero (seq (), i);
                  #bind e words;
                  N.lea (seq (), c, i, 8); N.cmpRR (seq (), c, n); #jcc e (N.Above, bytes);
                  N.ld64x (seq (), c, ra, i, 1, NL.OBJ_FIELDS);
                  M.cmp64At (seq (), c, rb, i, NL.OBJ_FIELDS); #jcc e (N.NotEqual, bytes);
                  N.addRI (seq (), i, 8); #jmp e words;
                  #bind e bytes;
                  N.cmpRR (seq (), i, n); #jcc e (N.AboveEq, lengths);
                  M.ld8x (seq (), c, ra, i, NL.OBJ_FIELDS);
                  M.cmpByteAt (seq (), c, rb, i, NL.OBJ_FIELDS); #jcc e (N.NotEqual, done);
                  N.addRI (seq (), i, 1); #jmp e bytes;
                  #bind e lengths;
                  N.cmpRR (seq (), s0, s1);
                  #bind e done;
                  if isOrder then orderOf (env, N.AboveEq, N.Above, dr) else boolOf (env, cond, dr);
                  #bind e back
                end});
              setVar (x, d)
            end
          (* a function of the C library on reals, which is all the
             primitive does (prims.c), called with its arguments in f0 and
             f1, nothing synced (tier 2's ms_call_pure) *)
          fun libm name =
            let
              val args = List.map realOf vs
              val d = newV F
            in
              emitI (plain (p, args, [d], false, fn env as Env e =>
                #safe e {pre = fn _ => (case args of
                                          [a] => movFF (env, #r e a, M.f0)
                                        | [a, b] => (movFF (env, #r e a, M.f0); movFF (env, #r e b, M.f1))
                                        | _ => unsup p),
                         pushed = 0, helper = name, sync = false, also = [], post = fn _ => movFF (env, M.f0, #d e d)}));
              defReal (x, d)
            end
          (* a real truncated, or its floor or ceiling, as an int; what 63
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
                      val seq = #seq e val fa = #r e a
                      val back = #lab e ()
                      val sl = #slow e (fn () => (encodeIn (env, fa, #d e t, []); primCall (env, p, [FV t], SOME d, []); #jmp e back))
                    in
                      M.toInt (seq (), mode, fa, sl);
                      movRR (env, s0, s1); N.addRR (seq (), s1, s0); #jcc e (N.Ov, sl);
                      N.lea (seq (), #d e d, s1, 1);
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
          case divided (p, vs) of
            SOME {steps, bits = 64, ...} =>
              let val temps = divideTemps steps in op64With ([hd vs], temps, fn (env, _) => divide (env, steps, temps)) end
          | SOME {steps, signed, ...} => byConstant (String.isPrefix "intinf_" p, signed, steps)
          | NONE =>
          case p of
            "int_add" =>
              (case (vs, List.map immOf vs) of
                 ([a0, _], [_, SOME k]) =>
                   let val a = valueOf a0 val d = newG ()
                   in (* an addition of a constant in place, by hand: no sequence of
                         the macro-assembler takes an immediate *)
                      withSlowU ("int_add", p, [FV a, FI k], d, false, fn (env as Env e, sl) =>
                        (movRR (env, #r e a, #d e d); N.addRI (#seq e (), #d e d, k - 1); #jcc e (N.Ov, sl)),
                        fn Env e => N.subRI (#seq e (), #d e d, k - 1));
                      setVar (x, d)
                   end
               | ([_, b0], [SOME k, _]) =>
                   let val b = valueOf b0 val d = newG ()
                   in withSlowU ("int_add", p, [FI k, FV b], d, false, fn (env as Env e, sl) =>
                        (movRR (env, #r e b, #d e d); N.addRI (#seq e (), #d e d, k - 1); #jcc e (N.Ov, sl)),
                        fn Env e => N.subRI (#seq e (), #d e d, k - 1));
                      setVar (x, d)
                   end
               | ([a0, b0], _) =>
                   let val a = valueOf a0 val b = valueOf b0 val d = newG ()
                   in (* NativeSequences.intAdd in place: the result's register is
                         an operand's, or a copy of the first; the slow path makes the
                         operand again *)
                      emitI (plain ("int_add", [a, b], [d], false, fn env as Env e =>
                        let
                          val seq = #seq e val ra = #r e a val rb = #r e b val dr = #d e d
                          val back = #lab e ()
                          fun less y () = (N.subRR (seq (), dr, y); N.lea (seq (), dr, dr, 1))
                          val (y, undo) =
                            if ra = rb then (movRR (env, ra, s1); movRR (env, ra, dr); (s1, fn () => movRR (env, s1, dr)))
                            else if dr = ra then (rb, less rb)
                            else if dr = rb then (ra, less ra)
                            else (movRR (env, ra, dr); (rb, fn () => ()))
                          val sl = #slow e (fn () => (undo (); primCall (env, p, [FV a, FV b], SOME d, [a, b]); #jmp e back))
                        in NS.intAdd (#seq e (), dr, y, sl); #bind e back end));
                      setVar (x, d)
                   end
               | _ => unsup p)
          | "int_sub" =>
              (case (vs, List.map immOf vs) of
                 ([a0, _], [NONE, SOME k]) =>
                   let val a = valueOf a0 val d = newG ()
                   in withSlowU ("int_sub", p, [FV a, FI k], d, false, fn (env as Env e, sl) =>
                        (movRR (env, #r e a, #d e d); N.subRI (#seq e (), #d e d, k - 1); #jcc e (N.Ov, sl)),
                        fn Env e => N.addRI (#seq e (), #d e d, k - 1));
                      setVar (x, d)
                   end
               | ([a0, b0], _) =>
                   let val a = valueOf a0 val b = valueOf b0 val d = newG ()
                   in emitI (plain ("int_sub", [a, b], [d], false, fn env as Env e =>
                        let
                          val seq = #seq e val ra = #r e a val rb = #r e b val dr = #d e d
                          val back = #lab e ()
                          val (xr, undo) =
                            if dr = rb then (movRR (env, ra, s1); (s1, fn () => ()))
                            else if dr = ra then (dr, fn () => N.addRR (seq (), dr, rb))
                            else (movRR (env, ra, dr); (dr, fn () => ()))
                          val sl = #slow e (fn () => (undo (); primCall (env, p, [FV a, FV b], SOME d, [a, b]); #jmp e back))
                        in NS.intSub (seq (), xr, rb, sl); movRR (env, xr, dr); #bind e back end));
                      setVar (x, d)
                   end
               | _ => unsup p)
          | "int_mul" =>
              let val (a, b) = g2 () val d = newG ()
              in withSlow ("int_mul", p, [FV a, FV b], d, true, fn (env as Env e, sl) =>
                   (movRR (env, #r e b, s1); movRR (env, #r e a, #d e d); NS.intMul (#seq e (), #d e d, s1, sl)));
                 setVar (x, d)
              end
          | "int_neg" =>
              let val a = g1 () val d = newG ()
              in withSlow ("int_neg", p, [FV a], d, false, fn (env as Env e, sl) =>
                   (movRR (env, #r e a, #d e d); NS.intNeg (#seq e (), #d e d, s1, sl)));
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
              in simple (p, false, [a], fn (env as Env e, d) => (movRR (env, #r e a, #d e d); NS.wordNot (#seq e (), #d e d, #lab e ())))
              end
          | "word_lsl" => wshiftConst true
          | "word_lsr" => wshiftConst false
          | "poly_eq" => if List.all (fn v => is64 (repOf v)) vs then cmp64 (N.Equal, false) else eqFast true
          | "string_eq" => eqFast false
          | "int_div" => idivmod true
          | "int_mod" => idivmod false
          | "word64_from_word" => widened ()
          | "word64_from_word_x" => extended ()
          | "word64_from_int" => extended ()
          | "word64_to_word" => lowWord ()
          | "word64_to_int" => toInt false
          | "word64_to_int_x" => toInt true
          | "word64_andb" => op64 (vs, fn (Env e, _) => N.andRR (#seq e (), s0, s1))
          | "word64_orb" => op64 (vs, fn (Env e, _) => N.orRR (#seq e (), s0, s1))
          | "word64_xorb" => op64 (vs, fn (Env e, _) => N.xorRR (#seq e (), s0, s1))
          | "word64_lsl" => shift64 true
          | "word64_lsr" => shift64 false
          | "word64_asr" =>
              (case vs of
                 [a0, b0] => (case constArg b0 of
                                SOME k => op64 ([a0], fn (Env e, _) => if IntInf.<= (k, 0) then () else N.sarRI (#seq e (), s0, Int.min (shiftBy k, 63)))
                              | NONE => generic (x, p, vs))
               | _ => unsup p)
          | "word_from_int" => checked (p, NS.intToWord)
          | "int_to_word" => checked (p, NS.intToWord)
          | "char_ord" => same (g1 ())
          | "char_to_int" => same (g1 ())
          | "word_to_int" => checked (p, NS.wordToInt)
          | "int_to_char" => checked (p, NS.intToChar)
          | "real_add" => let val (a, b) = f2 () in realArith (x, M.Add, a, b) end
          | "real_sub" => let val (a, b) = f2 () in realArith (x, M.Sub, a, b) end
          | "real_mul" => let val (a, b) = f2 () in realArith (x, M.Mul, a, b) end
          | "real_div" => let val (a, b) = f2 () in realArith (x, M.Div, a, b) end
          | "real_neg" => (case vs of [a] => realMask (x, realOf a, M.negate) | _ => unsup p)
          | "real_abs" => (case vs of [a] => realMask (x, realOf a, M.absolute) | _ => unsup p)
          | "real_sqrt" =>
              (case vs of
                 [a0] => let val a = realOf a0 val d = newV F
                         in emitI (plain ("sqrt", [a], [d], false, fn Env e => N.fsqrt (#seq e (), #d e d, #r e a)));
                            defReal (x, d)
                         end
               | _ => unsup p)
          | "int_to_real" =>
              let val a = g1 () val d = newV F
              in emitI (plain ("int_to_real", [a], [d], false, fn env as Env e =>
                   (movRR (env, #r e a, s0); NS.untagInt (#seq e (), s0); M.ofInt (#seq e (), #d e d, s0))));
                 defReal (x, d)
              end
          | "ref_get" => load (x, g1 (), 0)
          | "ref_set" =>
              (case vs of
                 [r0, v0] => (storeField (valueOf r0, 0, valueOf v0, isImmRep (repOf v0)); Array.update (constVal, x, SOME 1))
               | _ => unsup p)
          | "ref_new" => (case vs of [v0] => alloc (x, NL.K_REF, 0, [fieldOf v0]) | _ => unsup p)
          (* cells that fibers share (Atomic); a ticket is the word it was taken of *)
          | "atomic_get" => load (x, g1 (), 0)
          | "atomic_ticket" => load (x, g1 (), 0)
          | "ticket_value" => defValue (x, g1 ())
          | "atomic_set" => shared (false, Put)
          | "atomic_exchange" => shared (false, Exchange)
          | "atomic_swap" => shared (false, Swap)
          | "atomic_array_get" => element (x, p, vs)
          | "atomic_array_ticket" => element (x, p, vs)
          | "atomic_array_set" => shared (true, Put)
          | "atomic_array_exchange" => shared (true, Exchange)
          | "atomic_array_swap" => shared (true, Swap)
          | "atomic_add" =>
              let val (r, n) = g2 () val d = newG ()
              in withSlow (p, p, [FV r, FV n], d, false, fn (env as Env e, sl) =>
                   (NS.fetchAdd (#seq e (), #r e r, #r e n, s0, s1, sl); movRR (env, s0, #d e d)));
                 setVar (x, d)
              end
          (* the interrupt's mask, where no interrupt and no limit's
             exception waits: the primitive takes those *)
          | "rt_interrupt_mask" =>
              let val b = g1 () val d = newG ()
              in withSlow (p, p, [FV b], d, false, fn (env as Env e, sl) =>
                   let val seq = #seq e
                   in N.cmp32MI (seq (), VMR, NL.VM_INTERRUPT, 0); #jcc e (N.NotEqual, sl);
                      N.ld64 (seq (), s0, VMR, NL.VM_FIBER);
                      N.cmp32MI (seq (), s0, NL.FIBER_PENDING, 0); #jcc e (N.NotEqual, sl);
                      movRR (env, #r e b, s1); N.shrRI (seq (), s1, 1);
                      N.ld32 (seq (), #d e d, s0, NL.FIBER_INTERRUPT_MASK);
                      N.st32 (seq (), s0, NL.FIBER_INTERRUPT_MASK, s1);
                      N.testRR (seq (), #d e d, #d e d); boolOf (env, N.NotEqual, #d e d)
                   end);
                 setVar (x, d)
              end
          | "array_sub" => element (x, p, vs)
          | "vector_sub" => element (x, p, vs)
          | "array_length" => len (x, p, vs)
          | "vector_length" => len (x, p, vs)
          | "string_size" => len (x, p, vs)
          | "bytes_length" => len (x, p, vs)
          | "string_sub" => byteAt (x, p, vs)
          | "bytes_sub" => byteAt (x, p, vs)
          | "int_order" => order (N.GreaterEq, N.Greater)
          | "char_order" => order (N.GreaterEq, N.Greater)
          | "word_order" => order (N.AboveEq, N.Above)
          | "string_order" => strOrder (N.Equal, true)
          | "string_lt" => strOrder (N.Below, false)
          | "string_le" => strOrder (N.BelowEq, false)
          | "string_gt" => strOrder (N.Above, false)
          | "string_ge" => strOrder (N.AboveEq, false)
          | "int_quot" => iquotrem (true, false)
          | "int_rem" => iquotrem (false, false)
          | "word_div" => udivmod true
          | "word_mod" => udivmod false
          | "intinf_lt" => intinfCmp (N.Less, false)
          | "intinf_le" => intinfCmp (N.LessEq, false)
          | "intinf_gt" => intinfCmp (N.Greater, false)
          | "intinf_ge" => intinfCmp (N.GreaterEq, false)
          | "intinf_order" => intinfCmp (N.Equal, true)
          | "intinf_add" =>
              intinfArith (fn (env as Env e, ra, rb, dr, sl) =>
                (movRR (env, ra, dr); N.subRI (#seq e (), dr, 1); N.addRR (#seq e (), dr, rb); #jcc e (N.Ov, sl)))
          | "intinf_sub" =>
              intinfArith (fn (env as Env e, ra, rb, dr, sl) =>
                (movRR (env, ra, dr); N.subRR (#seq e (), dr, rb); #jcc e (N.Ov, sl); N.orRI (#seq e (), dr, 1)))
          | "intinf_mul" =>
              intinfArith (fn (env as Env e, ra, rb, dr, sl) =>
                (movRR (env, ra, s0); N.sarRI (#seq e (), s0, 1);
                 movRR (env, rb, dr); N.subRI (#seq e (), dr, 1);
                 N.mulJo (#seq e (), dr, s0, sl);
                 N.orRI (#seq e (), dr, 1)))
          | "intinf_quot" => iquotrem (true, true)
          | "intinf_rem" => iquotrem (false, true)
          | "intinf_neg" =>
              let val a = g1 () val d = newG ()
              in withSlow (p, p, [FV a], d, true, fn (Env e, sl) =>
                   (N.testRI (#seq e (), #r e a, 1); #jcc e (N.Equal, sl);
                    N.movRI (#seq e (), #d e d, 2); N.subRR (#seq e (), #d e d, #r e a); #jcc e (N.Ov, sl)));
                 setVar (x, d)
              end
          | "intinf_from_int" =>
              (case List.map constArg vs of
                 (* (the constant's word is the int's: small numbers are immediates) *)
                 [SOME k] => (Array.update (consts, x, SOME k); Array.update (constVal, x, SOME (tagged k)))
               | _ => same (g1 ()))
          | "intinf_to_int" => immediate false
          | "int64_add" => op64 (vs, fn (Env e, ov) => (N.addRR (#seq e (), s0, s1); #jcc e (N.Ov, ov ())))
          | "int64_sub" => op64 (vs, fn (Env e, ov) => (N.subRR (#seq e (), s0, s1); #jcc e (N.Ov, ov ())))
          | "int64_mul" => op64 (vs, fn (Env e, ov) => N.mulJo (#seq e (), s0, s1, ov ()))
          | "int64_neg" => op64 (vs, fn (Env e, ov) => (N.neg (#seq e (), s0); #jcc e (N.Ov, ov ())))
          | "int64_lt" => cmp64 (N.Less, false)
          | "int64_le" => cmp64 (N.LessEq, false)
          | "int64_gt" => cmp64 (N.Greater, false)
          | "int64_ge" => cmp64 (N.GreaterEq, false)
          | "int64_order" => cmp64 (N.Equal, true)
          | "int64_from_int" => widened ()
          | "int64_to_int" => (case List.map numberOf vs of [Value _] => immediate false | _ => toInt true)   (* (an immediate is an int's) *)
          | "word64_add" => op64 (vs, fn (Env e, _) => N.addRR (#seq e (), s0, s1))
          | "word64_sub" => op64 (vs, fn (Env e, _) => N.subRR (#seq e (), s0, s1))
          | "word64_mul" => op64 (vs, fn (Env e, _) => N.mulRR (#seq e (), s0, s1))
          | "word64_neg" => op64 (vs, fn (Env e, _) => N.neg (#seq e (), s0))
          | "word64_notb" => op64 (vs, fn (Env e, _) => N.notR (#seq e (), s0))
          | "word64_lt" => cmp64 (N.Below, false)
          | "word64_le" => cmp64 (N.BelowEq, false)
          | "word64_gt" => cmp64 (N.Above, false)
          | "word64_ge" => cmp64 (N.AboveEq, false)
          | "word64_order" => cmp64 (N.Equal, true)
          | "word64_to_int64" => reread ()
          | "word64_from_int64" => reread ()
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
                          val back = #lab e ()
                          (* an index out of range, for which the primitive raises, or one of an array whose
                             header does not say its length: the element's word in s1 *)
                          val sl = #slow e (fn () => (primCall (env, p, [FV a, FV i], NONE, [a, i]);
                                                      NS.decodeReal (#seq e (), #d e d, s1, s0); #jmp e back))
                        in indexCheck (env, #r e a, #r e i, sl);
                           movRR (env, #r e a, s1); NS.element (#seq e (), s1, s0);
                           N.fld (#seq e (), #d e d, s1, NL.OBJ_FIELDS);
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
                          val back = #lab e ()
                          val sl = #slow e (fn () => (encodeIn (env, #r e v, #d e t, [a, i]);
                                                      primCall (env, p, [FV a, FV i, FV t], NONE, [a, i]); #jmp e back))
                        in indexCheck (env, #r e a, #r e i, sl);
                           movRR (env, #r e a, s1); NS.element (#seq e (), s1, s0);
                           N.fst (#seq e (), s1, NL.OBJ_FIELDS, #r e v);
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
                          val back = #lab e ()
                          val sl = #slow e (fn () => (primCall (env, p, [FV a, FV i, FV c], NONE, [a, i, c]); #jmp e back))
                        in indexCheck (env, #r e a, #r e i, sl);
                           movRR (env, #r e c, s1); N.shrRI (#seq e (), s1, 1);
                           M.st8x (#seq e (), #r e a, s0, NL.OBJ_FIELDS, s1);
                           #bind e back
                        end));
                      Array.update (constVal, x, SOME 1)
                   end
               | _ => unsup p)
          | "array_update" =>
              (case (initialises vs, vs) of
                 (true, [a0, i0, v0]) =>
                   let val a = valueOf a0 val i = IntInf.toInt (valOf (constArg i0)) val fv = fieldOf v0
                   in
                     emitI (plain ("array_init", a :: fvs [fv], [], false, fn Env e =>
                       case fv of
                         FV v => NS.storeField (#seq e (), #r e a, i, #r e v)
                       | FI k => N.st64i (#seq e (), #r e a, NL.OBJ_FIELDS + vsize * i, k)));
                     Array.update (constVal, x, SOME 1)
                   end
               | (false, [a0, i0, v0]) =>
                   let
                     val a = valueOf a0 val i = valueOf i0 val v = valueOf v0
                     val vImm = isImmRep (repOf v0)
                     val t1 = newG () val t2 = newG ()
                   in
                     emitI (op' {name = "array_update", uses = [a, i, v], defs = [], temps = if vImm then [] else [t1, t2],
                                 early = false, clobAll = false, targets = [], exit = false, emit = fn env as Env e =>
                       let
                         val seq = #seq e val ar = #r e a val ir = #r e i val vr = #r e v
                         val back = #lab e () val stores = #lab e ()
                         val gen = #slow e (fn () => (primCall (env, p, [FV a, FV i, FV v], NONE, []); #jmp e back))
                         val bar = #slow e (fn () =>
                                     let val c = #lab e ()
                                     in
                                       NS.elementAddress (seq (), s0, ar, s0);
                                       NS.log (seq (), ar, s0, 0, s1, s0, c);
                                       movRR (env, ir, s0);
                                       NS.untagInt (seq (), s0);
                                       #jmp e stores;
                                       #bind e c;
                                       #safe e {pre = fn _ => (parMoves ([(M.cArg 1, ar), (M.cArg 2, ir), (M.cArg 3, vr)],
                                                                         fn (s, d) => movRR (env, s, d), s0);
                                                               N.sarRI (seq (), M.cArg 2, 1)),
                                                pushed = 0, helper = "store", sync = false, also = [], post = fn _ => ()};
                                       #jmp e back
                                     end)
                       in
                         indexCheck (env, ar, ir, gen);
                         NS.needUnmarked (seq (), bar);
                         #bind e stores;
                         if vImm then NS.setElementImm (seq (), ar, s0, vr)
                         else NS.setElement (seq (), ar, s0, vr, s1, #d e t1, #d e t2);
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

      (* ---- calls ----
         No caller fills a callee's registers past its arguments, as tier 2's
         do not (make_registers, register/jit/emit.c): they lie in the
         stack's clean part (VM.stack_clean, vm.h), whose slots hold values,
         every one, for the collector to find, and the code of a function
         whose arity the representations section gives reads none that it has
         not written. Every function of the program has its arity there
         (NativeBackend.imageOf); one of a unit loaded since that has not is
         reached through a closure alone, by the general path, which fills
         them (nat_h_apply). *)
      (* arguments into registers in parallel: the vregs', then the immediates *)
      fun argsToRegs (env as Env e, args : field list) =
        let
          val regs = List.take (argRegs, List.length args)
          val pairs = ListPair.zip (regs, args)
        in
          parMoves (List.mapPartial (fn (r, FV v) => (case #opnd e v of InReg s => SOME (r, s) | _ => NONE) | _ => NONE) pairs,
                    fn (s, t) => movRR (env, s, t), s0);
          List.app (fn (r, FV v) => (case #opnd e v of InReg _ => () | InSlot s => loadSlot (env, s, r))
                     | (r, FI k) => N.movRI (#seq e (), r, IntInf.fromInt k)) pairs
        end
      (* arguments into the slots from base (bytes) on, in parallel where
         they are the frame's own slots (a tail call's): a slot read before
         it is written *)
      fun argsToSlots (env as Env e, args : field list, baseOff) =
        let
          datatype loc = LR of int | LS of int | LI of int
          fun locOf (FV a) = (case #opnd e a of InReg r => LR r | InSlot k => LS k)
            | locOf (FI k) = LI k
          val dsts = List.tabulate (List.length args, fn i => baseOff div vsize + i)
          val moves = ListPair.zip (dsts, List.map locOf args)
          fun reads (s, LS k) = k = s | reads _ = false
          fun mv (d, LR r) = storeSlot (env, r, d)
            | mv (d, LS k) = if k = d then () else (loadSlot (env, k, s0); storeSlot (env, s0, d))
            | mv (d, LI k) = N.st64i (#seq e (), BASE, slotAt d, k)
          fun go [] = ()
            | go ms =
                case List.find (fn (d, _) => not (List.exists (fn (_, l) => reads (d, l)) ms)) ms of
                  SOME (m as (d, _)) => (mv m; go (List.filter (fn (d', _) => d' <> d) ms))
                | NONE =>
                    (* a cycle among the frame's slots: one through s1 *)
                    let val (d, _) = hd ms
                    in loadSlot (env, d, s1);
                       go (List.map (fn (d', LS k) => if k = d then (d', LR s1) else (d', LS k) | m => m) ms)
                    end
        in go (List.filter (fn (d, l) => not (reads (d, l))) moves) end
      (* the places of the return area the block's last known call filled
         in registers (D29 B), each a vreg the call defines, which the
         Extras right after it read and a return that passes them on gives
         its caller; and that call's variable *)
      val lastExtras : int list ref = ref []
      val lastCall : int option ref = ref NONE
      (* a call by the VM's protocol of the known function g, whose frame is
         to begin at cb (from this one's base): its room from the table of
         calls, the address up to which it wants it in s1, to grow where the
         stack ends before; and into its entry there, its word in the
         register the interpreter's reads. (In every call the base becomes the
         callee's in the instruction before the jump, and the caller's in the
         first after the landing: by these two a debugger tells how large the
         frame is, NativeObject's walk.) *)
      fun roomFor (Env e, g, cb, grow) =
        (N.ld64 (#seq e (), s0, VMR, NL.VM_JIT_CALLS);
         N.ld64 (#seq e (), s1, s0, 16 * g + 8);
         N.leax (#seq e (), s1, BASE, s1, vsize, cb - vsize * slack);
         N.cmpRM (#seq e (), s1, VMR, NL.VM_STACK_ROOM);
         #jcc e (N.Above, grow))
      fun enter (Env e, g, cb) =
        (N.ld64 (#seq e (), s0, VMR, NL.VM_JIT_CALLS);
         N.movRI (#seq e (), M.callee, IntInf.fromInt (2 * g + 1));
         if cb = 0 then () else N.addRI (#seq e (), BASE, cb);   (* (a tail call's frame is this one) *)
         M.jumpMem (#ins e, s0, 16 * g))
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
              val seq = #seq e val fr = #frame e val cb = vsize * (fr + header)
              val land = #lab e ()
            in
              if #native e g then
                (if n <= maxRegArgs then argsToRegs (env, args) else argsToSlots (env, args, cb);
                 M.returnWord (seq (), s1, land);
                 N.st64 (seq (), BASE, cb - vsize, s1);
                 N.addRI (seq (), BASE, cb);
                 M.jumpFunction (#ins e, #funcRef e g))
              else if not (null extras) then unsup "a call by the VM's protocol of a function whose results go in registers"
              else
                let
                  val back = #lab e ()
                  val grow = #slow e (fn () => (claimRoom (env, s1, fvs args); #jmp e back))
                in
                  roomFor (env, g, cb, grow);
                  #bind e back;
                  argsToSlots (env, args, cb);
                  N.st64i (seq (), BASE, cb - 2 * vsize, 1);
                  M.returnWord (seq (), s1, land);
                  N.st64 (seq (), BASE, cb - vsize, s1);
                  enter (env, g, cb)
                end;
              #landing e land;
              N.subRI (seq (), BASE, cb);
              (* the results out of their registers, in parallel (s1 free) *)
              parMoves (ListPair.zip (List.map (#d e) (d :: extras), M.resultRegs), fn (s, t) => movRR (env, s, t), s1)
            end}, fvs args));
          defValue (x, d)
        end
      (* a call through a closure of n arguments (CALL, CALLN; in a tail call
         TAILCALL, TAILCALLN): the closure's function word into s1, checked as
         the loop checks it -- a closure of one has its function in field 0, one
         of more its arity in the contag and CLOSURE_NARY of its function in
         field 0, of a function of the program; anything else takes the
         general path (nat_h_apply, aot.c, as reg_apply) -- the room, the
         frame, the entry *)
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
              val seq = #seq e val fr = #frame e val cb = if tail then 0 else vsize * (fr + header)
              val cbG = vsize * (fr + header)
              val land = #lab e () val back = #lab e () val afterLand = #lab e () val papv = #lab e ()
              val tr = #d e t val cr = #r e fv
              (* into the function whose word is in s1, by its entry in the
                 table of calls, its callee's base (from this frame's) added *)
              fun enterWord base =
                (N.ld64 (seq (), s0, VMR, NL.VM_JIT_CALLS);
                 N.ld64x (seq (), s0, s0, s1, 8, ~8);
                 movRR (env, s1, M.callee);
                 if tail then () else N.addRI (seq (), BASE, base);
                 M.jumpReg (#ins e, s0))
              fun returnTo base = if tail then () else (M.returnWord (seq (), tr, land); N.st64 (seq (), BASE, base - vsize, tr))
              (* the general path (a partial application, a closure of another
                 arity): the closure and the arguments above the frame, where a
                 call's callee has its frame, and nat_h_apply to sort them out;
                 it polls first, as a call's room check does (nat_h_applyp), then
                 gives the function's word to enter by, odd, or 0 with a partial
                 application made where the first argument was. In a tail call
                 it moves the callee's frame down onto this one, its return word
                 kept, once it has allocated what it allocates: a loop through it
                 runs in constant stack *)
              (* (in code made for fibers the helper gives no turn: its poll,
                 before anything is made of the call, does) *)
              val bad =
                  #slow e (fn () =>
                    (if fibers then pollCode (env, fv :: fvs args) else ();
                     N.st64 (seq (), BASE, cbG - 2 * vsize, cr);
                     argsToSlots (env, args, cbG);
                     #safe e {pre = fn k => (if k > 0 then raise Unsupported "a register kept across a call's general path" else ();
                                             N.movRI (seq (), M.cArg 1, IntInf.fromInt (cbG div vsize));
                                             N.movRI (seq (), M.cArg 2, IntInf.fromInt (2 * n + (if tail then 1 else 0)))),
                              pushed = 0, helper = "applyp", sync = true, also = [],
                              post = fn fsz =>
                                let val gone = pollGoneTwice (env, fsz)
                                in
                                  if fsz > 0 then raise Unsupported "a real kept across a call's general path" else ();
                                  N.testRR (seq (), s0, s0); #jcc e (N.Equal, papv);
                                  N.testRI (seq (), s0, 1); #jcc e (N.Equal, gone)
                                end};
                     movRR (env, s0, s1);
                     returnTo cbG;
                     enterWord cbG;
                     #bind e papv;
                     N.ld64 (seq (), s0, BASE, cbG);
                     if tail then M.return (#ins e, BASE, ~vsize) else #jmp e afterLand))
              (* the function's word into s1: field 0, where n is not 1 that of
                 f for CLOSURE_NARY(f)'s, whose words add up to the same *)
              fun functionWord () =
                (N.ld64 (seq (), s1, cr, NL.OBJ_FIELDS);
                 if n = 1 then () else (N.neg (seq (), s1); N.addRI (seq (), s1, 2 * NL.CLOSURE_NARY0 + 2)))
              val grow = #slow e (fn () =>
                           (claimRoom (env, tr, fv :: fvs args);
                            functionWord ();
                            #jmp e back))
            in
              if n = 1 then () else (M.cmp16MI (seq (), cr, NL.OBJ_CONTAG, n); #jcc e (N.NotEqual, bad));
              functionWord ();
              (* unsigned: what no function has for a word is negative *)
              N.cmpRI (seq (), s1, 2 * #nprog info + 1);
              #jcc e (N.AboveEq, bad);
              N.ld64 (seq (), s0, VMR, NL.VM_JIT_CALLS);
              N.ld64x (seq (), tr, s0, s1, 8, 0);
              N.leax (seq (), tr, BASE, tr, vsize, cb - vsize * slack);
              N.cmpRM (seq (), tr, VMR, NL.VM_STACK_ROOM);
              #jcc e (N.Above, grow);
              #bind e back;
              argsToSlots (env, args, cb);
              N.st64 (seq (), BASE, cb - 2 * vsize, cr);
              returnTo cb;
              enterWord cb;
              if tail then ()
              else (#landing e land;
                    N.subRI (seq (), BASE, cb);
                    #bind e afterLand;
                    movRR (env, s0, #d e d))
            end}, List.filter (fn a => a <> fv) (fvs args)));
          case xo of SOME x => defValue (x, d) | NONE => ()
        end

      fun global (x, g) =
        let val ix = #globalIx info g val d = newG ()
        in
          emitI (plain ("global", [], [d], false, fn env as Env e =>
            let
              val seq = #seq e
              val bad = #slow e (fn () => fatalCode (env, 2))
            in
              N.ld64 (seq (), s0, VMR, NL.VM_GLOBAL_SET);
              N.cmp8MI (seq (), s0, ix, 0);
              #jcc e (N.Equal, bad);
              N.ld64 (seq (), s0, VMR, NL.VM_GLOBALS);
              N.ld64 (seq (), #d e d, s0, vsize * ix)
            end));
          defValue (x, d)
        end

      (* a 64-bit number: its bits where they are read, its value an
         immediate, or the box the constants' table holds *)
      fun number64 (x, c, n, small) =
        if small then Array.update (constVal, x, SOME (tagged n))
        else case #constIx info c of SOME i => Array.update (boxConst, x, SOME i) | NONE => unsup "64-bit const"
      (* the value the constants' table holds: a string *)
      fun tableConst (x, c) =
        let val ix = case #constIx info c of SOME i => i | NONE => unsup "string const" val d = newG ()
        in emitI (plain ("const", [], [d], false, fn env as Env e => tableLoad (env, ix, #d e d))); setVar (x, d) end
      fun operation (x, oper) = (operation' (x, oper); newArray := newArrayAfter (x, oper))
      and operation' (x, oper) =
        case oper of
          L.Const (Literal.CInt i) =>
            (Array.update (consts, x, SOME i);
             if repOf x = L.RReal then unsup "int real" else Array.update (constVal, x, SOME (tagged i)))
        | L.Const (Literal.CWord w) => (Array.update (consts, x, SOME w); Array.update (constVal, x, SOME (tagged w)))
        | L.Const (Literal.CChar c) => Array.update (constVal, x, SOME (tagged (IntInf.fromInt c)))
        | L.Const (c as Literal.CReal _) =>
            (case #constIx info c of SOME i => Array.update (realConst, x, SOME i) | NONE => unsup "real const")
        | L.Const (c as Literal.CInt64 n) => number64 (x, c, n, IntInf.>= (n, IntInf.~ (IntInf.pow (2, 62))) andalso IntInf.< (n, IntInf.pow (2, 62)))
        | L.Const (c as Literal.CWord64 n) => number64 (x, c, n, IntInf.< (n, IntInf.pow (2, 63)))
        | L.Const (c as Literal.CString _) => tableConst (x, c)
        | L.Unit => Array.update (constVal, x, SOME 1)
        | L.Con0 t => Array.update (constVal, x, SOME (IntInf.fromInt (2 * t + 1)))
        | L.Global g => global (x, g)
        | L.Slot g => global (x, g)
        | L.SetGlobal (g, v0) =>
            let val ix = #globalIx info g val v = valueOf v0
            in
              emitI (plain ("setglobal", [v], [], false, fn Env e =>
                let val seq = #seq e
                in N.ld64 (seq (), s0, VMR, NL.VM_GLOBALS); N.st64 (seq (), s0, vsize * ix, #r e v);
                   N.ld64 (seq (), s0, VMR, NL.VM_GLOBAL_SET); N.st8i (seq (), s0, ix, 1) end));
              Array.update (constVal, x, SOME 1)
            end
        | L.Env i => let val d = newG ()
                     in emitI (plain ("env", [], [d], false, fn Env e =>
                          (N.ld64 (#seq e (), s0, BASE, ~2 * vsize); NS.loadField (#seq e (), #d e d, s0, i + 1))));
                        defValue (x, d) end
        | L.Self => let val d = newG () in emitI (plain ("self", [], [d], false, fn Env e => N.ld64 (#seq e (), #d e d, BASE, ~2 * vsize))); setVar (x, d) end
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
            in emitI (plain ("contag", [v], [d], false, fn env as Env e =>
                 (movRR (env, #r e v, #d e d); NS.tagOfCon (#seq e (), #d e d); retag (env, #d e d, #d e d))));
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
            in emitI (plain ("extra", [], [d], false, fn Env e => N.ld64 (#seq e (), #d e d, VMR, NL.VM_RETS + vsize * i)));
               defValue (x, d) end
        | L.BuiltinExn k =>
            let val d = newG ()
            in emitI (plain ("builtinexn", [], [d], false, fn Env e =>
                 (N.ld64 (#seq e (), #d e d, VMR, NL.VM_SHARED);
                  N.ld64 (#seq e (), #d e d, #d e d, NL.SHARED_BUILTIN_EXNS + vsize * k))));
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
      (* moves in parallel into dsts from srcs, as many as there are, each a
         register or a slot; then to the label; a jump back polls *)
      fun moveItem (name, srcs, dsts, target, poll : unit -> bool) =
        emitI (withPairs (memOk (op' {name = name, uses = srcs, defs = dsts, temps = [], early = false, clobAll = false,
                    targets = [target], exit = true, emit = fn env as Env e =>
          let
            (* the places numbered: a register by its number, below 64, a slot by what it is past that *)
            fun place (InReg r) = r
              | place (InSlot s) = 64 + s
            fun those c = List.mapPartial (fn x => x)
                          (ListPair.map (fn (d, s) => if clsOf d = c then SOME (place (#into e d), place (#opnd e s)) else NONE) (dsts, srcs))
            val reals = those F
            val polls = poll ()
            fun moveG (s, d) =
              case (s < 64, d < 64) of
                (true, true) => movRR (env, s, d)
              | (false, true) => loadSlot (env, s - 64, d)
              | (true, false) => storeSlot (env, s, d - 64)
              | (false, false) => (loadSlot (env, s - 64, s0); storeSlot (env, s0, d - 64))
            fun loadF (s, f) = M.loadRaw (#seq e (), f, s1, rawIndex (s - 64))
            fun storeF (f, d) = M.storeRaw (#seq e (), s1, rawIndex (d - 64), f)
            fun moveF (s, d) =
              case (s < 64, d < 64) of
                (true, true) => movFF (env, s, d)
              | (false, true) => loadF (s, d)
              | (true, false) => storeF (s, d)
              | (false, false) => (loadF (s, M.f0); storeF (M.f0, d))
          in
            if polls then pollCode (env, srcs) else ();
            (* the reals first, whose slots are taken by what the item before may have left in s1; the poll leaves nothing there *)
            if List.exists (fn (d, s) => d <> s andalso (d >= 64 orelse s >= 64)) reals
            then if polls then M.rawBase (#seq e (), s1) else #raws e () else ();
            parPlaces (reals, moveF, M.f2);
            parPlaces (those G, moveG, s1);
            #jmp e target
          end}, srcs), ListPair.zip (dsts, srcs)))
      (* a parameter given itself is no move *)
      fun moves (ps, vs) =
        ListPair.unzip (List.mapPartial (fn (p, v) => if p = v then NONE else let val d = var p in SOME (d, if clsOf d = F then bitsFor (repOf p, v) else valueOf v) end)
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
                targets = targets, exit = true, emit = fn env => (if pollsAt (i, targets) then pollCode (env, uses) else (); code env)}
        end
      fun branch (name, uses, targets, code) = emitI (branchOp (name, uses, targets, code))
      (* one whose uses may be read where they were spilled (the arguments
         of a tail call, the values of a return: no register for each) *)
      fun branchMem (name, uses, targets, code) = emitI (memOk (branchOp (name, uses, targets, code), uses))
      fun cmpBranch (p, a0, b0, t, f) =
        if realCmp p then
          let val a = realOf a0 val b = realOf b0 val (u, w, c) = realCmpOperands (p, a, b)
          in branch ("rcmpbr", [a, b], [t, f], fn Env e => (M.realUnless (#seq e (), c, #r e u, #r e w, f); #jmp e t))
          end
        else
          let val (a, bf, c) = cmpOps (valOf (intCmp p), a0, b0)
          in branch ("cmpbr", a :: fvs [bf], [t, f], fn env as Env e => (cmpCode (env, a, bf); #jcc e (negCond c, f); #jmp e t))
          end
      fun cmpImm (Env e, r, k : IntInf.int) = M.cmpImm (#seq e (), r, k)
      fun tailK (g, vs) =
        let val args = List.map fieldOf vs val n = List.length args
        in branchMem ("tailk", fvs args, [], fn env as Env e =>
             let val seq = #seq e
             in
               (* a native callee: its arguments in registers, or past six in
                  its frame's slots, where its entry reads them; it claims
                  its room itself, and reads no register it has not written *)
               if #native e g then
                 (if n <= maxRegArgs then argsToRegs (env, args) else argsToSlots (env, args, 0);
                  M.jumpFunction (#ins e, #funcRef e g))
               else if #resultRegs info g > 0 then unsup "a tail call by the VM's protocol of a function whose results go in registers"
               else
                 let
                   val back = #lab e ()
                   val grow = #slow e (fn () => (claimRoom (env, s1, fvs args); #jmp e back))
                 in
                   roomFor (env, g, 0, grow);
                   #bind e back;
                   argsToSlots (env, args, 0);
                   N.st64i (seq (), BASE, ~2 * vsize, 1);
                   enter (env, g, 0)
                 end
             end)
        end
      (* a return of results in registers (D29 B): the first in s0, the
         next in the other result registers, any past them in the area; a
         value spilled read from its slot (up to sixteen values, more than
         the registers): the area's first, then the registers' moves in
         parallel, then those from slots and the immediates *)
      fun returnRegs (first, regs, area : (int * field) list) =
        branchMem ("returnr", fvs (first :: regs @ List.map #2 area), [], fn env as Env e =>
          let
            val seq = #seq e
            val pairs = ListPair.zip (M.resultRegs, first :: regs)
            fun toArea (i, r) = N.st64 (seq (), VMR, NL.VM_RETS + vsize * i, r)
          in
            List.app (fn (i, FV w) => (case #opnd e w of
                                         InReg r => toArea (i, r)
                                       | InSlot k => (loadSlot (env, k, s1); toArea (i, s1)))
                       | (i, FI c) => N.st64i (seq (), VMR, NL.VM_RETS + vsize * i, c)) area;
            parMoves (List.mapPartial (fn (r, FV w) => (case #opnd e w of InReg s => SOME (r, s) | _ => NONE) | _ => NONE) pairs,
                      fn (s, t) => movRR (env, s, t), s1);
            List.app (fn (r, FI c) => N.movRI (seq (), r, IntInf.fromInt c)
                       | (r, FV w) => (case #opnd e w of InReg _ => () | InSlot k => loadSlot (env, k, r))) pairs;
            returns env
          end)
      (* to where the frame's return word says, the value in s0 *)
      and returns (Env e) = M.return (#ins e, BASE, ~vsize)
      (* A switch's code: x, kept, its value's word (tagged) or a
         constructor's tag, to the block of its case, or to dj; none is below
         least, where given, and where all, each that may be is a case.
         tableMin cases or more go through a table of the code (Env's table):
         the number less the least case's, one comparison, unsigned, for both
         ends, and the entry's distance from the table's start added to it.
         Fewer are told apart one after the other, two at a time where they
         are the least the number may be, and the last of all not asked for.
         s0 and s1 are its own (s0 may be x). *)
      fun switchCode (env as Env e, x, isTagged, least : int option, all, cases : (int * int) list, dj) =
        let
          val seq = #seq e
          val sorted = Vector.fromList (msort (fn ((j, _), (k, _)) => j < k) cases)
          val last = Vector.length sorted - 1
          val inTable = last + 1 >= tableMin
          val (cs, dj) = if all andalso not inTable andalso last >= 0
                         then (Vector.tabulate (last, fn i => Vector.sub (sorted, i)), #2 (Vector.sub (sorted, last)))
                         else (sorted, dj)
          val n = Vector.length cs
          fun key i = #1 (Vector.sub (cs, i))
          fun block i = #2 (Vector.sub (cs, i))
          fun word k = if isTagged then tagged (IntInf.fromInt k) else IntInf.fromInt k
          (* unsigned where nothing is below least *)
          val below = if isSome least then N.Below else N.Less
          fun compare k = M.cmpImm (seq (), x, word k)
          (* the cases from i on, for a number not below low, where known:
             where case i is the least the number may be, one comparison with
             the next number tells the two apart (31-bit safe for R41) *)
          fun nextKey k = if k < 1073741823 then SOME (k + 1) else NONE
          fun inTurn (i, low : int option) =
            if i = n then #jmp e dj
            else
              let val lowest = low = SOME (key i)
              in
                if lowest andalso i + 1 < n andalso nextKey (key i) = SOME (key (i + 1)) then
                  (compare (key (i + 1));
                   #jcc e (below, block i);
                   #jcc e (N.Equal, block (i + 1));
                   inTurn (i + 2, nextKey (key (i + 1))))
                else (compare (key i); #jcc e (N.Equal, block i); inTurn (i + 1, if lowest then nextKey (key i) else low))
              end
        in
          if not inTable then inTurn (0, least)
          else
            let
              (* from 0 where the least is little more *)
              val first = if key 0 > 0 andalso key 0 <= tableLead then 0 else key 0
              val size = key (n - 1) - first + 1
              val entries = Array.array (size, dj)
              val () = Vector.app (fn (k, l) => Array.update (entries, k - first, l)) cs
              val table = #table e (Array.vector entries)
              val step = if isTagged then 2 else 1
              (* (what a 31-bit int holds in the instruction, the same on every host the compiler is built with: R41) *)
              val from =
                if first = 0 then x
                else if first > ~536870912 andalso first < 536870912 then (N.lea (seq (), s0, x, ~ (IntInf.toInt (word first))); s0)
                else (movRR (env, x, s0); N.movRI (seq (), s1, word first); N.subRR (seq (), s0, s1); s0)
              (* (the word of 0 is 1) *)
              val odd = if first = 0 andalso isTagged then 1 else 0
            in
              if all then () else (N.cmpRI (seq (), from, step * size + odd); #jcc e (N.AboveEq, dj));
              N.leaLabel (seq (), s1, table);
              M.ld32sx (seq (), s0, s1, from, 4 div step, ~2 * odd);
              N.addRR (seq (), s0, s1);
              M.jumpReg (#ins e, s0)
            end
        end
      (* A switch on the constructor of a value whose datatype is known
         (L.constructors): the constants told apart by the value's word, the
         objects by their headers' tags, and the two by a test for a pointer
         where the datatype has both. Those of a kind that all go to one
         block (together) are not told apart. *)
      fun switchKnown (env as Env e, g, known as {constant, constants, objects, ...} : L.constructors, cases, dj) =
        let
          val (ofConstants, ofObjects) = List.partition (fn (t, _) => L.isConstant (known, t)) cases
          fun together ([], _) = SOME dj
            | together ([(_, l)], n) = if n = 1 then SOME l else NONE
            | together _ = NONE
          fun side (x, c, n, mine) =
            case together (mine, n) of
              SOME l => #jmp e l
            | NONE => (if c then () else NS.loadContag (#seq e (), x, g);
                       switchCode (env, x, c, Option.map #1 (Vector.findi (fn (_, c') => c' = c) constant), List.length mine = n, mine, dj))
          fun constantsSide () = side (g, true, constants, ofConstants)
          fun objectsSide () = side (s0, false, objects, ofObjects)
        in
          if constants = 0 then objectsSide ()
          else if objects = 0 then constantsSide ()
          else
            (N.testRI (#seq e (), g, 1);
             case (together (ofObjects, objects), together (ofConstants, constants)) of
               (SOME l, _) => (#jcc e (N.Equal, l); constantsSide ())
             | (NONE, SOME l) => (#jcc e (N.NotEqual, l); objectsSide ())
             | (NONE, NONE) =>
                 let val imm = #lab e () in #jcc e (N.NotEqual, imm); objectsSide (); #bind e imm; constantsSide () end)
        end
      fun switch (name, v, cases, d, code) =
        let val g = valueOf v val cs = List.map (fn (k, l) => (k, bix l)) cases val dj = bix d
        in branch (name, [g], dj :: List.map #2 cs, fn env as Env e => code (env, #r e g, cs, dj)) end
      fun transfer (i, t, fused) =
        case (curBlock := i; t) of
          L.Goto (l, vs) => goto (i, l, vs)
        | L.If (v, tl, el) =>
            (case fused of
               SOME (p, a, b) => cmpBranch (p, a, b, bix tl, bix el)
             | NONE =>
                 let val g = valueOf v val tj = bix tl val ej = bix el
                 in branch ("if", [g], [tj, ej], fn Env e =>
                      (N.cmpRI (#seq e (), #r e g, 1); #jcc e (N.Equal, ej); #jmp e tj))
                 end)
        | L.IfTag (v, tag, known, tl, el) =>
            (case fused of
               (* a compare's boolean: true is tag 1 *)
               SOME (p, a, b) => if tag = 1 then cmpBranch (p, a, b, bix tl, bix el) else cmpBranch (p, a, b, bix el, bix tl)
             | NONE =>
                 let val g = valueOf v val tj = bix tl val ej = bix el
                   fun constant () =
                     branch ("iftag0", [g], [tj, ej], fn Env e =>
                       (N.cmpRI (#seq e (), #r e g, 2 * tag + 1); #jcc e (N.NotEqual, ej); #jmp e tj))
                 in
                   (* (a tag past 16 bits is a nullary constructor's alone) *)
                   if repOf v = L.RCon0 orelse tag > Types.maxBoxedTag then constant ()
                   else
                   case known of
                     SOME (cs as {constants, objects, ...}) =>
                       if L.isConstant (cs, tag) then constant ()
                       else
                         (* an object: by the test for a pointer where the datatype has constants,
                            and by its header's tag where it has other objects *)
                         branch ("iftagb", [g], [tj, ej], fn Env e =>
                           (if constants = 0 then () else (N.testRI (#seq e (), #r e g, 1); #jcc e (N.NotEqual, ej));
                            if objects = 1 then () else (M.cmp16MI (#seq e (), #r e g, NL.OBJ_CONTAG, tag); #jcc e (N.NotEqual, ej));
                            #jmp e tj))
                   | NONE =>
                     branch ("iftag", [g], [tj, ej], fn Env e =>
                       let val seq = #seq e val r = #r e g val imm' = #lab e () val join = #lab e ()
                       in N.testRI (seq (), r, 1); #jcc e (N.NotEqual, imm');
                          M.cmp16MI (seq (), r, NL.OBJ_CONTAG, tag); #jmp e join;
                          #bind e imm'; N.cmpRI (seq (), r, 2 * tag + 1);
                          #bind e join; #jcc e (N.NotEqual, ej); #jmp e tj
                       end)
                 end)
        | L.Switch (v, known, cases, d) =>
            switch ("switch", v, cases, d, fn (env as Env e, g, cs, dj) =>
              if repOf v = L.RCon0 then switchCode (env, g, true, SOME 0, false, cs, dj)
              else
                case known of
                  SOME k => switchKnown (env, g, k, cs, dj)
                | NONE => (movRR (env, g, s0); NS.tagOfCon (#seq e (), s0); switchCode (env, s0, false, SOME 0, false, cs, dj)))
        | L.SwitchInt (v, cases, d) => switch ("switchint", v, cases, d, fn (env, g, cs, dj) => switchCode (env, g, true, NONE, false, cs, dj))
        | L.SwitchWord (v, cases, d) => switch ("switchword", v, cases, d, fn (env, g, cs, dj) => switchCode (env, g, true, SOME 0, false, cs, dj))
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
               SOME k => branch ("return", [], [], fn env as Env e => (N.movRI (#seq e (), s0, IntInf.fromInt k); returns env))
             | NONE =>
                 let val g = valueOf v
                 in branch ("return", [g], [], fn env as Env e => (movRR (env, #r e g, s0); returns env))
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
                 let val seq = #seq e val sl = #lab e () val rg = #r e g
                 in
                   (* in line, as tier 2's RAISE (emit.c): no debugger, a handler
                      that is not the REPL's, with native code, its frame at or
                      above the watermark: popped, its frame the VM's and the
                      code's, the exception at its stack pointer, on at its code
                      (the allocation pointer kept in its register); else the
                      helper, and where fibers own the suspensions they evaluate,
                      of which it lets go those whose code the raise leaves *)
                   N.ld64 (seq (), s1, VMR, NL.VM_DBG); N.testRR (seq (), s1, s1); #jcc e (N.NotEqual, sl);
                   if fibers then (N.cmp32MI (seq (), VMR, NL.VM_THUNKS, NL.THUNKS_OWNED); #jcc e (N.AboveEq, sl)) else ();
                   N.ld64 (seq (), s1, VMR, NL.VM_HP); N.testRR (seq (), s1, s1); #jcc e (N.Equal, sl);
                   N.cmpRM (seq (), s1, VMR, NL.VM_RAISE_MARK); #jcc e (N.Equal, sl);
                   N.lea (seq (), s0, s1, ~1);
                   N.mulRI (seq (), s1, s0, NL.HANDLER_SIZE);
                   N.addRM (seq (), s1, VMR, NL.VM_HANDLERS);
                   N.cmpMI (seq (), s1, NL.HANDLER_NATIVE, 0); #jcc e (N.Equal, sl);
                   (* the frame's base untouched until nothing can send it to the helper *)
                   N.ld64 (seq (), s0, s1, NL.HANDLER_FP);
                   N.cmpRM (seq (), s0, VMR, NL.VM_FP_LOW); #jcc e (N.Below, sl);
                   M.decrement (seq (), VMR, NL.VM_HP);
                   N.st64 (seq (), VMR, NL.VM_FP, s0);
                   (* (the base set by one instruction, for a debugger's walk of the frames) *)
                   N.shlRI (seq (), s0, 3); N.addRM (seq (), s0, VMR, NL.VM_STACK);
                   movRR (env, s0, BASE);
                   N.ld32 (seq (), s0, s1, NL.HANDLER_FUNC); N.st32 (seq (), VMR, NL.VM_FUNC, s0);
                   N.ld64 (seq (), s0, s1, NL.HANDLER_SP);
                   N.shlRI (seq (), s0, 3); N.addRM (seq (), s0, VMR, NL.VM_STACK);
                   N.st64 (seq (), s0, 0, rg);
                   M.jumpMem (#ins e, s1, NL.HANDLER_NATIVE);
                   #bind e sl;
                   #safe e {pre = fn k => (storeSlot (env, #r e g, #frame e + k);
                                           N.movRI (seq (), M.cArg 1, IntInf.fromInt (#frame e + k))),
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
            in branchMem ("returnn", g :: fvs more, [], fn env as Env e =>
                 let
                   fun place (x, i) =
                     (case x of
                        FI k => N.st64i (#seq e (), VMR, NL.VM_RETS + vsize * i, k)
                      | FV w =>
                          let val r = case #opnd e w of InReg r => r | InSlot k => (loadSlot (env, k, s1); s1)
                          in N.st64 (#seq e (), VMR, NL.VM_RETS + vsize * i, r) end;
                      i + 1)
                 in
                   ignore (List.foldl place 1 more);
                   case #opnd e g of InReg r => movRR (env, r, s0) | InSlot k => loadSlot (env, k, s0);
                   returns env
                 end)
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
            val seq = #seq e val n = List.length entryGs
            val regs = if inRegs then List.take (argRegs, n) else []
            val back = #lab e ()
            fun keepArgs () = ignore (List.foldl (fn (r, k) => (storeSlot (env, r, k); k + 1)) 0 regs)
            fun takeArgs () = ignore (List.foldl (fn (r, k) => (loadSlot (env, k, r); k + 1)) 0 regs)
            val grow = #slow e (fn () =>
                         (keepArgs ();
                          (* the room claimed: the base itself where the check compares the base; and a call's
                             poll: the room's limit is what the interrupt sets (D30 A) *)
                          N.lea (seq (), M.cArg 1, BASE, vsize * Int.max (0, #need e - slack));
                          if fibers then #entered e {nargs = n, helper = "growf", arg = 2, post = fn () => afterPoll (env, 0)}
                          else (#sync e n;
                                M.callC (#ins e, #helperOp e "growp");
                                #reload e ();
                                afterPoll (env, 0));
                          takeArgs ();
                          #jmp e back))
            (* the fiber's raw area, made as it first enters a function that
               keeps reals there (VM.raw; the first's as the code is loaded) *)
            fun ownArea () =
              let
                val made = #lab e ()
                val make = #slow e (fn () => (keepArgs (); M.callC (#ins e, #helperOp e "raws"); takeArgs (); #jmp e made))
              in N.cmpMI (seq (), VMR, NL.VM_RAW, 0); #jcc e (N.Equal, make); #bind e made end
          in
            (* the VM's entry, then the native one (of up to six parameters:
               more come in the frame's slots) *)
            takeArgs ();
            if inRegs then #bind e ~2 else ();
            (* the frame's base against the room's limit, where the frame wants
               no more than the slack *)
            if #need e <= slack then N.cmpRM (seq (), BASE, VMR, NL.VM_STACK_ROOM)
            else (N.lea (seq (), s1, BASE, vsize * (#need e - slack));
                  N.cmpRM (seq (), s1, VMR, NL.VM_STACK_ROOM));
            #jcc e (N.Above, grow);
            #bind e back;
            if fibers andalso #raw e then ownArea () else ();
            if inRegs then parMoves (ListPair.zip (List.map (#d e) entryGs, regs), fn (s, d) => movRR (env, s, d), s0)
            else ()
          end))
      val () = if inRegs then ListPair.app hintReg (entryGs, List.take (argRegs, List.length entryGs)) else ()
      (* more than six: each parameter from its slot, an item of its own (spill slots begin past them) *)
      val () =
        if inRegs then ()
        else ignore (List.foldl (fn (g, k) =>
                                   (emitI (plain ("param", [], [g], false, fn env as Env e => loadSlot (env, k, #d e g)));
                                    k + 1)) 0 entryGs)
      val () = ListPair.app (fn (p, g) => if clsOf (var p) = F then (decodeOp (repOf p, g, var p); Array.update (realSrc, p, SOME g)) else ())
                            (params, entryGs)
      val () = emitI (Lab bodyLab)

      (* ---- the blocks ---- *)
      fun lastDef instrs =
        case List.rev (List.filter (fn L.At _ => false | _ => true) instrs) of
          L.Def (x, oper) :: _ => SOME (x, oper)
        | _ => NONE
      fun block (i, b as {instrs, transfer = t, ...} : L.block) =
        let
          val () = (lastExtras := []; lastCall := NONE; newArray := NONE; selBlock := i)
          val fused =
            case (t, lastDef instrs) of
              (L.If (v, _, _), SOME (x, L.Prim (p, [a, b]))) =>
                if x = v andalso Array.sub (uses, x) = 1 andalso (isSome (intCmp p) orelse realCmp p)
                then SOME (p, a, b) else NONE
            | (L.IfTag (v, tag, _, _, _), SOME (x, L.Prim (p, [a, b]))) =>
                if x = v andalso (tag = 0 orelse tag = 1) andalso Array.sub (uses, x) = 1
                   andalso (isSome (intCmp p) orelse realCmp p)
                then SOME (p, a, b) else NONE
            | _ => NONE
          val skip = case fused of SOME _ => (case lastDef instrs of SOME (x, _) => x | NONE => ~1) | NONE => ~1
          (* a handler's block: its frame's base the VM's, set by one
             instruction, for a debugger's walk of the frames; the exception
             where the raise put it, past the frame (as tier 2's CATCH) *)
          val () =
            if List.exists (fn j => j = i) handlerBlocks then
              case #params b of
                [p] =>
                  let val g = newG ()
                  in
                    emitI (Lab i);
                    emitI (plain ("catch", [], [g], false, fn env as Env e =>
                      (N.ld64 (#seq e (), s0, VMR, NL.VM_FP); N.shlRI (#seq e (), s0, 3);
                       N.addRM (#seq e (), s0, VMR, NL.VM_STACK); movRR (env, s0, BASE);
                       loadSlot (env, #frame e, #d e g))));
                    defValue (p, g)
                  end
              | _ => unsup "a handler's block of other than one parameter"
            else emitI (Lab i)
          fun push l =
            let val h = bix l
            in emitI (withKind (plain ("push", [], [], false, fn env as Env e =>
                 let
                   val seq = #seq e val back = #lab e ()
                   (* the entry of the handler array whose index is in s0, into s1 *)
                   fun entry () = (N.mulRI (seq (), s1, s0, NL.HANDLER_SIZE); N.addRM (seq (), s1, VMR, NL.VM_HANDLERS))
                   (* the frame's index in the stack, and its top's *)
                   fun frameIx () = (movRR (env, BASE, s0); N.subRM (seq (), s0, VMR, NL.VM_STACK); N.sarRI (seq (), s0, 3))
                   fun topIx () = (N.addRI (seq (), s0, #frame e); N.st64 (seq (), s1, NL.HANDLER_SP, s0))
                   (* the helper takes the VM's sp for the handler's top, which
                      the registers kept across it are above: the frame's top
                      put back, where the catch reads the exception *)
                   val full = #slow e (fn () =>
                                (#safe e {pre = fn _ => (N.movRI (seq (), M.cArg 1, 0); N.leaLabel (seq (), M.cArg 2, h)),
                                          pushed = 0, helper = "pushh", sync = true, also = [],
                                          post = fn _ =>
                                            (N.ld64 (seq (), s0, VMR, NL.VM_HP); N.subRI (seq (), s0, 1);
                                             entry (); frameIx (); topIx ())};
                                 #jmp e back))
                 in
                   (* in line, as tier 2's PUSHHANDLER: the handler array's next
                      entry (its frame, the frame's top, the handler's code); the
                      helper where the array is full *)
                   N.ld64 (seq (), s0, VMR, NL.VM_HP); N.cmpRM (seq (), s0, VMR, NL.VM_HANDLERS_CAP);
                   #jcc e (N.AboveEq, full);
                   entry ();
                   N.addRI (seq (), s0, 1); N.st64 (seq (), VMR, NL.VM_HP, s0);
                   N.st32i (seq (), s1, NL.HANDLER_PC, 0);
                   N.st32i (seq (), s1, NL.HANDLER_FUNC, #fid e);
                   frameIx (); N.st64 (seq (), s1, NL.HANDLER_FP, s0);
                   topIx ();
                   N.leaLabel (seq (), s0, h); N.st64 (seq (), s1, NL.HANDLER_NATIVE, s0);
                   #bind e back
                 end), Push h))
            end
        in
          List.app (fn L.Def (x, oper) => if x = skip then () else operation (x, oper)
                     | L.Push l => (newArray := NONE; push l)
                     | L.Pop => emitI (withKind (plain ("pop", [], [], false, fn Env e => M.decrement (#seq e (), VMR, NL.VM_HP)), Pop))
                     | L.At p => setHere (SOME p)) instrs;
          transfer (i, t, fused)
        end
      val _ = List.foldl (fn (b, i) => (block (i, b); i + 1)) 0 blocks
      val its = Vector.fromList (List.rev (!items))
      val ps = {number = Vector.fromList (List.rev (!positions)), position = Vector.fromList (List.rev (!places))}
    in
      forget ();
      {items = its, positions = ps, handlers = handlerBlocks, nblocks = nblocks}
    end
end
