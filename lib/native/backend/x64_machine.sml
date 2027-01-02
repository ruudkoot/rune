(* The x86-64 machine of the native back end (NATIVE_MACHINE), over
   lib/x64. The roles are those of tier 2 (runtime/register/README.md) and
   of NativeAsm: the VM in r13, the frame's base in r14, the allocation
   pointer in rbp, the count's register r15; rax and r11, xmm0, xmm1 and
   xmm15 are any item's scratch; the rest are allocated, and no register
   survives a call. *)
structure NativeX64 : NATIVE_MACHINE =
struct
  structure N = NativeAsm
  structure S = NativeSequences
  structure X = X64
  structure B = X64Buffer
  structure NL = NativeLayout
  type place = X.operand
  type symbol = X.value
  type fixup = B.fixup
  exception Encode = X.Encode

  val rax = X.rax val rcx = X.rcx val rdx = X.rdx val rbx = X.rbx val rsp = X.rsp val rsi = X.rsi val rdi = X.rdi
  val r8 = X.r8 val r9 = X.r9 val r10 = X.r10 val r11 = X.r11 val r12 = X.r12
  val VM = N.vm val BASE = N.base val HP = N.heap
  fun memb (r, d) = X.Base {base = SOME r, index = NONE, disp = X.Int (IntInf.fromInt d)}
  fun mb (r, d) = X.M (memb (r, d))
  fun mbi (r, i, s, d) = X.M (X.Base {base = SOME r, index = SOME (i, s), disp = X.Int (IntInf.fromInt d)})
  fun imm n = X.I (X.Int (IntInf.fromInt n))
  fun vmf off = mb (VM, off)
  fun sym s = X.Sym {sym = s, add = 0, md = X.Plain}
  fun e (a, i) = N.emit (a, i)

  val gPool = [rbx, r12, rsi, rdi, r10, r9, r8, rcx, rdx]
  fun fPool () = if !NativeTarget.windows then [6, 7, 8, 9, 10, 11, 12, 13, 14, 2, 3, 4, 5]
                 else [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]
  val s0 = rax
  val s1 = r11
  val f0 = 0
  val f1 = 1
  val f2 = 15
  val count = X.r15
  val callee = r11
  val argRegs = [rdi, rsi, rdx, rcx, r8, r9]
  val resultRegs = [rax, rdx, rcx, r8, r9]
  val maxResultRegs = 4
  (* The calls into C are by Windows's convention or the System V one
     (NativeTarget.windows), as the JIT's code follows either
     (runtime/register/jit/asm_x64.c). By Windows's C keeps rsi, rdi and xmm6
     to xmm15, which the scan of the reals then prefers, and writes in the 32
     bytes above its return address: the frame that the code runs in
     (as_stub_enter) has those at its bottom and room for four more registers
     above them (keptAt), where a slow path keeps the reals live across a
     call, so that the code never moves rsp. By the other they are kept below
     rsp, which the slow path moves. *)
  fun cArg k = List.nth (if !NativeTarget.windows then [rcx, rdx, r8, r9] else [rdi, rsi, rdx, rcx], k)
               handle Subscript => raise Encode "an argument past C's fourth"
  val keptAt = 32

  fun landing a = (B.align (a, 2, B.Nops); e (a, X.Nop))
  val oddLandings = true
  fun table (a, l, n) = (B.align (a, 4, B.Zeros); N.bind (a, l); B.zeros (a, 4 * n))
  fun finish a = let val {code, fixups, labelOffset, ...} = B.finish (a, fn _ => true)
                 in {code = code, fixups = fixups, labelOffset = labelOffset} end

  datatype effect = Nothing | Takes of int | Leaves
  fun effect i =
    case i of
      X.Alu (oper, _, X.I (X.Int k), X.R 4 (* rsp *)) =>
        (case oper of
           X.SUB => Takes (IntInf.toInt k)
         | X.ADD => Takes (~ (IntInf.toInt k))
         | _ => raise Encode "the stack's pointer changed otherwise")
    | X.Push _ => Takes 8
    | X.Pop _ => Takes ~8
    | X.Jmp _ => Leaves
    | _ => Nothing

  (* the stubs every function's syncs and reloads call (eax the function
     and the top's slot, fid << 12 | sp; r11 the live mask; the pc written
     before the call); they clobber rax and r11 alone. A top of 4096 or
     more, which only a frame of some thousands of slots has, or a function
     past the first 2^20 is no part of that word: the stub is given 0 for
     it, and the code puts it right behind the call. *)
  val syncTopBits = 12
  fun sync (a, {pc, func, top, live}) =
    let
      val far = top >= 4096 val late = func >= 1048576
      val func' = if late then 0 else func val top' = if far then 0 else top
    in
      B.mi32 (a, 0, 0xC7, 0, VM, NL.VM_PC, pc);
      (* (the word and the mask in an int where one of 31 bits holds them) *)
      if func' < 262144 then B.movi (a, rax, 4096 * func' + top')
      else e (a, X.Mov (X.L, X.I (X.Int (IntInf.+ (IntInf.* (IntInf.fromInt func', 4096), IntInf.fromInt top'))), X.R rax));
      if IntInf.< (live, 1073741824) then B.movi (a, r11, IntInf.toInt live)
      else e (a, if IntInf.< (live, 4294967296) then X.Mov (X.L, X.I (X.Int live), X.R r11) else X.MovAbs (live, r11));
      B.near (a, 0xE8, "Ssync");
      if far then e (a, X.Alu (X.ADD, X.Q, imm top, vmf NL.VM_SP)) else ();
      if late then e (a, X.Mov (X.L, imm func, vmf NL.VM_FUNC)) else ()
    end
  fun reload ins = ins (X.Call (X.Near (sym "Sreload")))
  val stubs : (string * ((X.instr -> unit) -> unit)) list =
      [("Ssync", fn ins =>
          (ins (X.Mov (X.Q, X.R r11, vmf NL.VM_TOP_LIVE));
           ins (X.Mov (X.L, X.R rax, X.R r11)); ins (X.Shift (X.SHR, X.L, X.Count syncTopBits, X.R r11));
           ins (X.Mov (X.L, X.R r11, vmf NL.VM_FUNC));
           ins (X.Alu (X.AND, X.L, imm (IntInf.toInt (IntInf.pow (2, syncTopBits)) - 1), X.R rax));
           ins (X.Mov (X.Q, X.R BASE, X.R r11)); ins (X.Alu (X.SUB, X.Q, vmf NL.VM_STACK, X.R r11));
           ins (X.Shift (X.SAR, X.Q, X.Count 3, X.R r11));
           ins (X.Mov (X.Q, X.R r11, vmf NL.VM_FP));
           ins (X.Alu (X.ADD, X.Q, X.R r11, X.R rax)); ins (X.Mov (X.Q, X.R rax, vmf NL.VM_SP));
           ins (X.Mov (X.Q, X.R BASE, vmf NL.VM_TOP_FRAME));
           (* the allocation pointer written back (native-frames.md, M8) *)
           ins (X.Mov (X.Q, X.R HP, X.R rax)); ins (X.Alu (X.SUB, X.Q, vmf NL.VM_HEAP_FROM, X.R rax));
           ins (X.Alu (X.SUB, X.Q, vmf NL.VM_HEAP_USED, X.R rax));
           ins (X.Alu (X.ADD, X.Q, X.R rax, vmf NL.VM_BYTES_ALLOCATED)); ins (X.Alu (X.ADD, X.Q, X.R rax, vmf NL.VM_HEAP_USED));
           ins X.Ret)),
       ("Sreload", fn ins =>
          (ins (X.Mov (X.Q, vmf NL.VM_FP, X.R BASE)); ins (X.Shift (X.SHL, X.Q, X.Count 3, X.R BASE));
           ins (X.Alu (X.ADD, X.Q, vmf NL.VM_STACK, X.R BASE));
           ins (X.Mov (X.Q, vmf NL.VM_HEAP_FROM, X.R HP)); ins (X.Alu (X.ADD, X.Q, vmf NL.VM_HEAP_USED, X.R HP));
           ins X.Ret))]


  fun callC (ins, helper) = (ins (X.Mov (X.Q, X.R VM, X.R (cArg 0))); ins (X.Call (X.Ind helper)))
  fun callerSaved r = List.exists (fn c => c = r) [r10, r9, r8, rcx, rdx]
                      orelse (not (!NativeTarget.windows) andalso (r = rsi orelse r = rdi))
  fun callerSavedReal x = not (!NativeTarget.windows) orelse x < 6
  fun dropStack (ins, size) = if size > 0 then ins (X.Alu (X.ADD, X.Q, imm size, X.R rsp)) else ()
  fun kept (fl, one) = ignore (List.foldl (fn (x, j) => (one (x, mb (rsp, (if !NativeTarget.windows then keptAt else 0) + 8 * j)); j + 1)) 0 fl)
  fun keepReals (ins, fl) =
    let
      val () = if !NativeTarget.windows andalso List.length fl > 4
               then raise Encode "too many reals kept on Windows" else ()
      val size = if !NativeTarget.windows then 0 else 16 * ((List.length fl + 1) div 2)
    in
      if size > 0 then ins (X.Alu (X.SUB, X.Q, imm size, X.R rsp)) else ();
      kept (fl, fn (x, m) => ins (X.MovSd (X.X x, m)));
      size
    end
  fun takeReals (ins, fl, size) = (kept (fl, fn (x, m) => ins (X.MovSd (m, X.X x))); dropStack (ins, size))

  fun place s = X.M (X.Rip (sym s))
  fun function g = sym ("F" ^ Int.toString g)
  fun loadPlace (ins, m, r) = ins (X.Mov (X.Q, m, X.R r))
  fun loadReal (ins, m, f) = ins (X.MovSd (m, X.X f))
  fun jumpPlace (ins, m) = ins (X.Jmp (X.Ind m))
  fun jumpFunction (ins, f) = ins (X.Jmp (X.Near f))
  fun jumpReg (ins, r) = ins (X.Jmp (X.Ind (X.R r)))
  fun jumpMem (ins, b, k) = ins (X.Jmp (X.Ind (mb (b, k))))
  val returnWord = N.leaLabel
  val return = jumpMem
  fun named ({offset, referent, addend, ...} : fixup) =
    case referent of
      X.ToSymbol s => SOME {offset = offset, symbol = s, add = IntInf.toInt addend}
    | X.ToLabel _ => NONE
  fun fill (code, at, {kind, ...} : fixup, t) =
    if (case kind of X.PC32 => true | X.PLT32 => true | _ => false) then
      let val d = Word32.fromInt (t - at)
      in if Word32.toIntX d = t - at then Binary.setU32LE (code, at, d) else raise Encode ("a distance of " ^ Int.toString (t - at)) end
    else raise Encode "a fixup not relative to its place"
  fun relocation _ = X.fixkindCode X.PC32

  fun cmpInt (a, x, n) = e (a, if n = 0 then X.Test (X.L, X.R x, X.R x) else X.Alu (X.CMP, X.L, imm n, X.R x))
  fun cmpIntM (a, x, b, k) = e (a, X.Alu (X.CMP, X.L, mb (b, k), X.R x))
  fun cmp16MI (a, b, k, n) = e (a, X.Alu (X.CMP, X.W, imm n, mb (b, k)))
  fun cmpImm (a, x, n : IntInf.int) =
    if IntInf.>= (n, ~2147483648) andalso IntInf.<= (n, 2147483647) then e (a, X.Alu (X.CMP, X.Q, X.I (X.Int n), X.R x))
    else (N.movRI (a, s1, n); N.cmpRR (a, x, s1))
  fun cmpByteAt (a, x, b, ix, k) = e (a, X.Alu (X.CMP, X.B, mbi (b, ix, 1, k), X.R x))
  fun cmp64At (a, x, b, ix, k) = e (a, X.Alu (X.CMP, X.Q, mbi (b, ix, 1, k), X.R x))
  fun zero (a, x) = e (a, X.Alu (X.XOR, X.L, X.R x, X.R x))
  fun minimum (a, x, u, v) = (N.movRR (a, x, u); N.cmpRR (a, u, v); e (a, X.Cmov (X.Above, X.Q, X.R v, x)))
  fun ld8x (a, d, b, ix, k) = e (a, X.Movzx (X.B, X.L, mbi (b, ix, 1, k), d))
  fun ld32sx (a, d, b, ix, s, k) = e (a, X.Movsx (X.L, X.Q, mbi (b, ix, s, k), d))
  fun st8x (a, b, ix, k, r) = e (a, X.Mov (X.B, X.R r, mbi (b, ix, 1, k)))
  fun decrement (a, b, k) = e (a, X.Alu (X.SUB, X.Q, imm 1, mb (b, k)))

  (* the condition of the neutral level as the machine's *)
  fun cc c =
    case c of
      N.Ov => X.Ov | N.NoOv => X.NoOv | N.Below => X.Below | N.AboveEq => X.AboveEq | N.Equal => X.Equal
    | N.NotEqual => X.NotEqual | N.BelowEq => X.BelowEq | N.Above => X.Above | N.Sign => X.Sign | N.NoSign => X.NoSign
    | N.Parity => X.Parity | N.NoParity => X.NoParity | N.Less => X.Less | N.GreaterEq => X.GreaterEq
    | N.LessEq => X.LessEq | N.Greater => X.Greater
  fun setcc (a, c, r) = e (a, X.Setcc (cc c, X.R r))
  fun widen (a, r) = e (a, X.Movzx (X.B, X.Q, X.R r, r))
  fun retag (a, d, r) = N.leax (a, d, r, r, 1, 1)
  fun bool (a, c, d) = (setcc (a, c, rax); widen (a, rax); retag (a, d, rax))
  fun order (a, ge, gt, d) =
    (setcc (a, ge, rax); setcc (a, gt, r11); widen (a, rax); widen (a, r11); N.addRR (a, rax, r11); retag (a, d, rax))
  fun halve (a, d, x) = (N.movRR (a, d, x); N.shrRI (a, d, 1))
  (* the count into cl through rax (rcx kept in rax across the shift, so
     that any of the operands or the result may live in rcx) *)
  fun shift (a, left) =
    (e (a, X.Xchg (X.Q, X.R rcx, X.R rax));
     e (a, X.Shift (if left then X.SHL else X.SHR, X.Q, X.CL, X.R r11));
     e (a, X.Xchg (X.Q, X.R rcx, X.R rax)))
  (* by idiv, which takes rdx: kept across it, pushed, or on Windows in the
     bytes of the frame that are C's to write in, no C running *)
  fun keepRdx ins = ins (if !NativeTarget.windows then X.Mov (X.Q, X.R rdx, mb (rsp, 0)) else X.Push (X.R rdx))
  fun giveRdx ins = ins (if !NativeTarget.windows then X.Mov (X.Q, mb (rsp, 0), X.R rdx) else X.Pop (X.R rdx))
  fun divFloor (a, ins, quotient) =
    let val ok = N.label a
    in
      keepRdx ins; ins X.Cqo; ins (X.Un (X.IDIV, X.Q, X.R r11));
      N.testRR (a, rdx, rdx); N.jcc (a, N.Equal, ok);
      if quotient then
        (N.xorRR (a, rdx, r11); N.jcc (a, N.NoSign, ok); N.subRI (a, rax, 1);
         N.bind (a, ok); giveRdx ins)
      else
        (N.movRR (a, rax, rdx); N.xorRR (a, rax, r11); N.jcc (a, N.NoSign, ok); N.addRR (a, rdx, r11);
         N.bind (a, ok); N.movRR (a, rax, rdx); giveRdx ins)
    end
  fun divTrunc (a, ins, quotient) =
    (keepRdx ins; ins X.Cqo; ins (X.Un (X.IDIV, X.Q, X.R r11));
     if quotient then () else N.movRR (a, rax, rdx);
     giveRdx ins)
  fun divUnsigned (a, ins, quotient) =
    (keepRdx ins; zero (a, rdx); ins (X.Un (X.DIV, X.Q, X.R r11));
     if quotient then () else N.movRR (a, rax, rdx);
     giveRdx ins)

  (* by the multiplication of one operand, which takes rdx: kept in x *)
  fun mulHigh (a, signed, x) =
    (if x = rdx then () else N.movRR (a, x, rdx);
     e (a, X.Un (if signed then X.IMUL else X.MUL, X.Q, X.R r11)); N.movRR (a, rax, rdx);
     if x = rdx then () else N.movRR (a, rdx, x))

  (* the area's distance from the stack, an index beside the frame's base *)
  fun rawBase (a, x) = N.ld64 (a, x, VM, NL.VM_RAW_DELTA)
  fun raw (x, r) = mbi (BASE, x, 1, NL.VALUE_SIZE * r)
  fun loadRaw (a, f, x, r) = e (a, X.MovSd (raw (x, r), X.X f))
  fun storeRaw (a, x, r, f) = e (a, X.MovSd (X.X f, raw (x, r)))

  datatype relation = Greater | GreaterEq | Equal
  (* (ucomisd says of a NaN what it says of equal, and parity) *)
  fun compare (a, x, y) = N.fcmp (a, x, y)
  fun realBool (a, r, x, y, d) =
    (compare (a, x, y);
     setcc (a, case r of Greater => N.Above | GreaterEq => N.AboveEq | Equal => N.Equal, rax);
     case r of Equal => (setcc (a, N.NoParity, r11); e (a, X.Alu (X.AND, X.B, X.R r11, X.R rax))) | _ => ();
     widen (a, rax);
     retag (a, d, rax))
  fun realUnless (a, r, x, y, l) =
    (compare (a, x, y);
     case r of
       Greater => N.jcc (a, N.BelowEq, l)
     | GreaterEq => N.jcc (a, N.Below, l)
     | Equal => (N.jcc (a, N.Parity, l); N.jcc (a, N.NotEqual, l)))
  datatype arithmetic = Add | Sub | Mul | Div
  (* d may be x (the operation in place) or y: then the commutative ones
     swap their operands, the others go through xmm0 *)
  fun arithmetic (a, oper, d, x, y) =
    let
      val f = case oper of Add => N.fadd | Sub => N.fsub | Mul => N.fmul | Div => N.fdiv
      val commutes = case oper of Add => true | Mul => true | _ => false
    in
      if d <> y orelse x = y then (N.fmov (a, d, x); f (a, d, y))
      else if commutes then f (a, d, x)
      else (N.fmov (a, f0, x); f (a, f0, y); N.fmov (a, d, f0))
    end
  fun mask (a, d, x, bits, oper) =
    (N.fmov (a, d, x); e (a, X.MovAbs (bits, rax)); N.fmovFR (a, f0, rax); e (a, X.Sse (oper, X.X f0, d)))
  fun negate (a, d, x) = mask (a, d, x, IntInf.pow (2, 63), X.XORPD)
  fun absolute (a, d, x) = mask (a, d, x, IntInf.- (IntInf.pow (2, 63), 1), X.ANDPD)
  fun ofInt (a, d, r) = (N.fzero (a, d); e (a, X.Cvtsi2sd (X.Q, X.R r, d)))
  (* the truncation is one conversion, the floor one less where it is above
     the real, the ceiling one more where it is below; what 64 bits do not
     hold is the least number, past 63 bits *)
  fun toInt (a, mode, x, _) =
    let val whole = N.label a
    in
      e (a, X.Cvttsd2si (X.Q, X.X x, rax));
      if mode = 0 then ()
      else
        (ofInt (a, f0, rax);
         if mode < 0 then (N.fcmp (a, x, f0); N.jcc (a, N.AboveEq, whole); N.subRI (a, rax, 1))
         else (N.fcmp (a, f0, x); N.jcc (a, N.AboveEq, whole); N.addRI (a, rax, 1));
         N.bind (a, whole))
    end
end
