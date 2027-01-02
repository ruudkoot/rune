(* The AArch64 machine of the native back end (NATIVE_MACHINE,
   docs/plans/performance/ir-and-optimization.md, M21), over lib/aarch64.
   The roles are those of the JIT (runtime/register/jit/asm.h) and of
   NativeAsmA64: the VM in x19, the allocation pointer in x21, the frame's
   base in x22, the count's register x23, and x14 the function's word of a
   call by the VM's protocol; x0 and x9, v0, v1 and v31 are any item's
   scratch, as x16 and x17 are NativeAsmA64's; x18 is the platform's, x29
   and x30 the C code's. The rest are allocated, and no register survives a
   call. *)
structure NativeA64 : NATIVE_MACHINE =
struct
  structure N = NativeAsmA64
  structure S = NativeSequencesA64
  structure A = A64
  structure B = A64Buffer
  structure NL = NativeLayout
  type place = A.value
  type symbol = A.value
  type fixup = A.fixup
  exception Encode = A.Encode

  val VM = N.vm val BASE = N.base val HP = N.heap
  val far = 16
  val own = 17
  fun e (a, i) = N.emit (a, i)
  fun sym s = A.Sym {sym = s, add = 0, md = A.Plain}

  (* first those a call into C keeps *)
  val gPool = [24, 25, 26, 20, 28, 27, 15, 13, 12, 11, 10, 8, 7, 6, 5, 4, 3, 2, 1]
  fun fPool () = [8, 9, 10, 11, 12, 13, 14, 15, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30]
  val s0 = 0
  val s1 = 9
  val f0 = 0
  val f1 = 1
  val f2 = 31
  val count = 23
  val callee = 14
  (* (eight, where x86-64 has six: 0.7% fewer of qemu's instructions, in the
     geometric mean, over the 18 programs of MLton's set whose code it changes) *)
  val argRegs = [1, 2, 3, 4, 5, 6, 7, 8]
  val resultRegs = [0, 1, 2, 3, 4]
  val maxResultRegs = 4
  fun cArg k = k

  (* a landing is at an instruction's address, and its frame's word that and 1 (JIT_RET_BIAS) *)
  fun landing _ = ()
  val oddLandings = false
  fun table (a, l, n) = (N.bind (a, l); B.bytes (a, Word8Vector.tabulate (4 * n, fn _ => 0w0)))
  fun finish a = let val {code, fixups, labelOffset, ...} = B.finish a in {code = code, fixups = fixups, labelOffset = labelOffset} end

  datatype effect = Nothing | Takes of int | Leaves
  fun effect i =
    case i of
      A.Arith (A.SUB, _, 31, 31, A.Imm k) => Takes k
    | A.Arith (A.ADD, _, 31, 31, A.Imm k) => Takes (~ k)
    | A.Br _ => Leaves
    | A.B _ => Leaves
    | _ => Nothing

  fun ld (ins, d, b, k) = ins (A.Mem (A.LDRX, d, A.Off (b, k)))
  fun st (ins, r, b, k) = ins (A.Mem (A.STRX, r, A.Off (b, k)))
  fun load (ins, d, n) = List.app ins (A.load (d, n))

  (* the stubs every function's syncs and reloads call (w0 the function
     and the top's slot, fid << 12 | sp; x9 the live mask; the pc written
     before the call); they clobber x0 (the sync alone), x9, x16 and x17.
     What does not fit in that word is put right behind the call, as
     x86-64's code does it (NativeX64) *)
  val syncTopBits = 12
  fun sync (a, {pc, func, top, live}) =
    let
      fun ins i = N.emit (a, i)
      val far' = top >= 4096 val late = func >= 1048576
      val word = IntInf.+ (IntInf.* (IntInf.fromInt (if late then 0 else func), 4096), IntInf.fromInt (if far' then 0 else top))
    in
      if pc < 65536 then ins (A.Wide (A.MOVZ, A.X, s0, pc, 0)) else load (ins, s0, IntInf.fromInt pc);
      ins (A.Mem (A.STRW, s0, A.Off (VM, NL.VM_PC)));
      load (ins, s0, word);
      load (ins, s1, live);
      ins (A.Bl (sym "Ssync"));
      if far' then (ld (ins, s0, VM, NL.VM_SP); load (ins, s1, IntInf.fromInt top);
                    ins (A.Arith (A.ADD, A.X, s0, s0, A.Reg s1)); st (ins, s0, VM, NL.VM_SP)) else ();
      if late then (load (ins, s0, IntInf.fromInt func); ins (A.Mem (A.STRW, s0, A.Off (VM, NL.VM_FUNC)))) else ()
    end
  fun reload ins = ins (A.Bl (sym "Sreload"))
  val stubs : (string * ((A.instr -> unit) -> unit)) list =
    let
      val x0 = s0 val x9 = s1 val x16 = far val x17 = own
      fun ld' (ins, d, k) = ld (ins, d, VM, k)
      fun st' (ins, r, k) = st (ins, r, VM, k)
      fun add (ins, d, a, b) = ins (A.Arith (A.ADD, A.X, d, a, A.Reg b))
      fun sub (ins, d, a, b) = ins (A.Arith (A.SUB, A.X, d, a, A.Reg b))
      fun low k = A.Mask (valOf (A.bitmask (A.W, Word64.- (Word64.<< (0w1, Word.fromInt k), 0w1))))
    in
      [("Ssync", fn ins =>
          (st' (ins, x9, NL.VM_TOP_LIVE);
           ins (A.Field (A.UBFM, A.W, x9, x0, syncTopBits, 31));
           ins (A.Mem (A.STRW, x9, A.Off (VM, NL.VM_FUNC)));
           ins (A.Logic (A.AND, A.W, x0, x0, low syncTopBits));
           ld' (ins, x17, NL.VM_STACK); sub (ins, x9, BASE, x17);
           ins (A.Field (A.SBFM, A.X, x9, x9, 3, 63));
           st' (ins, x9, NL.VM_FP);
           add (ins, x0, x0, x9); st' (ins, x0, NL.VM_SP);
           st' (ins, BASE, NL.VM_TOP_FRAME);
           (* the allocation pointer written back (native-frames.md, M8) *)
           ld' (ins, x17, NL.VM_HEAP_FROM); sub (ins, x0, HP, x17);
           ld' (ins, x17, NL.VM_HEAP_USED); st' (ins, x0, NL.VM_HEAP_USED);
           sub (ins, x0, x0, x17);
           ld' (ins, x17, NL.VM_BYTES_ALLOCATED); add (ins, x17, x17, x0); st' (ins, x17, NL.VM_BYTES_ALLOCATED);
           ins (A.Ret A.lr))),
       ("Sreload", fn ins =>
          (ld' (ins, x17, NL.VM_FP); ld' (ins, x16, NL.VM_STACK);
           ins (A.Arith (A.ADD, A.X, BASE, x16, A.Shifted (x17, A.LSL, 3)));
           ld' (ins, x17, NL.VM_HEAP_FROM); ld' (ins, x16, NL.VM_HEAP_USED); add (ins, HP, x17, x16);
           ins (A.Ret A.lr)))]
    end


  (* the 64 bits, or the double, at a place: its page's address, then the load *)
  fun place s = sym s
  fun function g = sym ("F" ^ Int.toString g)
  fun loadPlace (ins, p, r) = (ins (A.Adrp (far, p)); ins (A.Mem (A.LDRX, r, A.At (far, p))))
  fun loadReal (ins, p, f) = (ins (A.Adrp (far, p)); ins (A.Mem (A.LDRD, f, A.At (far, p))))
  fun jumpReg (ins, r) = ins (A.Br r)
  fun jumpPlace (ins, p) = (loadPlace (ins, p, far); jumpReg (ins, far))
  fun jumpFunction (ins, f) = ins (A.B f)
  (* (a load has an offset of 4,095 words, which the table of calls passes at the 2,048th function) *)
  fun jumpMem (ins, b, k) =
    (if k < 32768 then ld (ins, own, b, k)
     else (load (ins, own, IntInf.fromInt k); ins (A.Mem (A.LDRX, own, A.Index (b, own, A.UXTX, false))));
     jumpReg (ins, own))
  fun returnWord (a, d, l) = e (a, A.Adr (d, A.Lab {label = l, add = 1}))
  fun return (ins, b, k) = (ld (ins, own, b, k); ins (A.Arith (A.SUB, A.X, own, own, A.Imm 1)); jumpReg (ins, own))

  fun callC (ins, p) =
    (loadPlace (ins, p, far); ins (A.Logic (A.ORR, A.X, 0, A.zr, A.Reg VM)); ins (A.Blr far))
  (* C keeps x19 to x28, and the doubles of v8 to v15 (AAPCS64) *)
  fun callerSaved r = r < 19
  fun callerSavedReal f = f < 8 orelse f > 15
  fun dropStack (ins, size) = if size > 0 then ins (A.Arith (A.ADD, A.X, A.sp, A.sp, A.Imm size)) else ()
  (* two at a time *)
  fun pairs (one, two, fl) =
    let fun go (x :: y :: rest, k) = (two (x, y, k); go (rest, k + 16))
          | go ([x], k) = one (x, k)
          | go ([], _) = ()
    in go (fl, 0) end
  fun keepReals (ins, fl) =
    let val size = 16 * ((List.length fl + 1) div 2)
    in
      if size > 0 then ins (A.Arith (A.SUB, A.X, A.sp, A.sp, A.Imm size)) else ();
      pairs (fn (x, k) => ins (A.Mem (A.STRD, x, A.Off (A.sp, k))), fn (x, y, k) => ins (A.Pair (A.STPD, x, y, A.Off (A.sp, k))), fl);
      size
    end
  fun takeReals (ins, fl, size) =
    (pairs (fn (x, k) => ins (A.Mem (A.LDRD, x, A.Off (A.sp, k))), fn (x, y, k) => ins (A.Pair (A.LDPD, x, y, A.Off (A.sp, k))), fl);
     dropStack (ins, size))

  fun named ({offset, referent, addend, ...} : fixup) =
    case referent of
      A.ToSymbol s => SOME {offset = offset, symbol = s, add = addend}
    | A.ToLabel _ => NONE
  (* (the image's code is loaded at the beginning of a page, aot.c, so that
     an offset in it tells the page) *)
  fun fill (code, at, {kind, ...} : fixup, t) =
    Binary.setU32LE (code, at, A.fill (kind, Binary.getU32LEArr (code, at), at, t))
  fun relocation ({kind, ...} : fixup) = A.fixkindCode kind

  (* the flags of the low 32 bits of x against a number below 4096 either way, or against those of y *)
  fun cmpInt (a, x, n) = e (a, if n < 0 then A.Arith (A.ADDS, A.W, A.zr, x, A.Imm (~ n)) else A.Arith (A.SUBS, A.W, A.zr, x, A.Imm n))
  fun cmpW (a, x, y) = e (a, A.Arith (A.SUBS, A.W, A.zr, x, A.Reg y))
  fun cmpIntM (a, x, b, k) = (N.ld32 (a, own, b, k); cmpW (a, x, own))
  fun cmp16MI (a, b, k, n) = (N.ld16 (a, own, b, k); N.cmpRI (a, own, n))
  fun cmpImm (a, x, n : IntInf.int) =
    if IntInf.> (n, ~4096) andalso IntInf.< (n, 4096) then N.cmpRI (a, x, IntInf.toInt n)
    else (load (fn i => e (a, i), own, n); N.cmpRR (a, x, own))
  fun at (a, b, ix) = e (a, A.Arith (A.ADD, A.X, own, b, A.Reg ix))
  fun ld8x (a, d, b, ix, k) = (at (a, b, ix); N.ld8 (a, d, own, k))
  fun ld32sx (a, d, b, ix, s, k) =
    if s = 4 andalso k = 0 then e (a, A.Mem (A.LDRSW, d, A.Index (b, ix, A.UXTX, true)))
    else (N.leax (a, own, b, ix, s, 0); N.ld32s (a, d, own, k))
  fun cmpByteAt (a, x, b, ix, k) = (ld8x (a, own, b, ix, k); cmpW (a, x, own))
  fun cmp64At (a, x, b, ix, k) = (at (a, b, ix); N.ld64 (a, own, own, k); N.cmpRR (a, x, own))
  fun st8x (a, b, ix, k, r) = (at (a, b, ix); N.st8 (a, own, k, r))
  fun zero (a, x) = N.movRI (a, x, 0)
  fun minimum (a, x, u, v) = (N.cmpRR (a, u, v); e (a, A.Select (A.CSEL, A.X, x, u, v, A.LS)))
  fun decrement (a, b, k) = N.addMI (a, b, k, ~1)

  fun cc c =
    case c of
      N.Ov => A.VS | N.NoOv => A.VC | N.Below => A.LO | N.AboveEq => A.HS | N.Equal => A.EQ | N.NotEqual => A.NE
    | N.BelowEq => A.LS | N.Above => A.HI | N.Sign => A.MI | N.NoSign => A.PL | N.Less => A.LT | N.GreaterEq => A.GE
    | N.LessEq => A.LE | N.Greater => A.GT | N.Parity => raise Encode "parity" | N.NoParity => raise Encode "parity"
  (* the word 3 where the condition holds, else 0 and one *)
  fun holds (a, c, d) = (N.movRI (a, far, 3); e (a, A.Select (A.CSINC, A.X, d, far, A.zr, c)))
  fun bool (a, c, d) = holds (a, cc c, d)
  (* 5 where it is greater, else 3 or 1 *)
  fun order (a, ge, gt, d) =
    (holds (a, cc ge, far); N.movRI (a, own, 5); e (a, A.Select (A.CSEL, A.X, d, own, far, cc gt)))
  fun halve (a, d, x) = (e (a, A.Field (A.UBFM, A.X, d, x, 1, 63)); N.cmpRI (a, d, 0))
  fun shift (a, left) = e (a, A.Two (if left then A.LSLV else A.LSRV, A.X, s1, s1, s0))
  (* the quotient to zero in x17 and the remainder in x16; then, where
     that is not 0 and of the other sign than the divisor (N from the second
     comparison, none where the first says equal), one less, or the divisor
     more *)
  fun divFloor (a, _, quotient) =
    (e (a, A.Two (A.SDIV, A.X, own, s0, s1)); e (a, A.Mul (A.MSUB, A.X, far, own, s1, s0));
     e (a, A.Logic (A.EOR, A.X, s0, far, A.Reg s1));
     e (a, A.Arith (A.SUBS, A.X, A.zr, far, A.Imm 0));
     e (a, A.CondCompare (A.CCMP, A.X, s0, A.Imm 0, 0, A.NE));
     if quotient then (e (a, A.Select (A.CSINC, A.X, s0, A.zr, A.zr, A.PL)); e (a, A.Arith (A.SUB, A.X, s0, own, A.Reg s0)))
     else (e (a, A.Select (A.CSEL, A.X, s0, s1, A.zr, A.MI)); e (a, A.Arith (A.ADD, A.X, s0, far, A.Reg s0))))
  fun divide (a, oper, quotient) =
    if quotient then e (a, A.Two (oper, A.X, s0, s0, s1))
    else (e (a, A.Two (oper, A.X, own, s0, s1)); e (a, A.Mul (A.MSUB, A.X, s0, own, s1, s0)))
  fun divTrunc (a, _, quotient) = divide (a, A.SDIV, quotient)
  fun divUnsigned (a, _, quotient) = divide (a, A.UDIV, quotient)
  fun mulHigh (a, signed, _) = e (a, A.High (if signed then A.SMULH else A.UMULH, s0, s0, s1))

  (* the address of the frame's first *)
  fun rawBase (a, x) = (N.ld64 (a, x, VM, NL.VM_RAW_DELTA); e (a, A.Arith (A.ADD, A.X, x, x, A.Reg BASE)))
  fun loadRaw (a, f, x, r) = N.fld (a, f, x, NL.VALUE_SIZE * r)
  fun storeRaw (a, x, r, f) = N.fst (a, x, NL.VALUE_SIZE * r, f)

  datatype relation = Greater | GreaterEq | Equal
  (* (false of a NaN, their opposites true) *)
  fun relation r = case r of Greater => A.GT | GreaterEq => A.GE | Equal => A.EQ
  fun realBool (a, r, x, y, d) = (N.fcmp (a, x, y); holds (a, relation r, d))
  fun realUnless (a, r, x, y, l) =
    (N.fcmp (a, x, y); e (a, A.Bcond (A.negate (relation r), A.Lab {label = l, add = 0})))
  datatype arithmetic = Add | Sub | Mul | Div
  fun arithmetic (a, oper, d, x, y) =
    e (a, A.Fp2 (case oper of Add => A.FADD | Sub => A.FSUB | Mul => A.FMUL | Div => A.FDIV, A.D, d, x, y))
  fun negate (a, d, x) = e (a, A.Fp1 (A.FNEG, A.D, d, x))
  fun absolute (a, d, x) = e (a, A.Fp1 (A.FABS, A.D, d, x))
  fun ofInt (a, d, r) = e (a, A.Icvt (A.SCVTF, A.X, A.D, d, r))
  (* (a NaN gives 0, and what 64 bits do not hold the number nearest, past 63) *)
  fun toInt (a, mode, x, l) =
    (N.fcmp (a, x, x); e (a, A.Bcond (A.VS, A.Lab {label = l, add = 0}));
     e (a, A.Fcvt (if mode = 0 then A.FCVTZS else if mode < 0 then A.FCVTMS else A.FCVTPS, A.X, A.D, s0, x)))
end
