(* The neutral level on AArch64 (NATIVE_ASM): each operation the
   instructions runtime/register/jit/asm_a64.c makes for it, or fewer where
   the machine has an immediate the JIT does not look for, into an
   A64Buffer; and two instructions made one where x86-64's need two (source,
   jcc). x17 is this level's own, and x16 holds what an instruction
   has no field for -- a large immediate, a far offset: what is written
   over this level keeps nothing in either across an operation. *)
structure NativeAsmA64 :> NATIVE_ASM where type t = A64Buffer.t where type instr = A64.instr =
struct
  structure A = A64
  structure B = A64Buffer
  type t = B.t
  type instr = A.instr
  type reg = int
  type freg = int
  type label = int
  datatype cond = Ov | NoOv | Below | AboveEq | Equal | NotEqual | BelowEq | Above
                | Sign | NoSign | Parity | NoParity | Less | GreaterEq | LessEq | Greater
  fun cc c =
    case c of
      Ov => A.VS | NoOv => A.VC | Below => A.LO | AboveEq => A.HS | Equal => A.EQ | NotEqual => A.NE
    | BelowEq => A.LS | Above => A.HI | Sign => A.MI | NoSign => A.PL | Less => A.LT | GreaterEq => A.GE
    | LessEq => A.LE | Greater => A.GT
    | Parity => raise A.Encode "the condition of a comparison of reals"
    | NoParity => raise A.Encode "the condition of a comparison of reals"

  (* the JIT's roles (asm.h) *)
  val vm = 19
  val heap = 21
  val base = 22
  val own = 17
  val far = 16

  fun new () = B.new ()
  fun clear a = B.clear a
  fun emit (a, i) = B.emit (a, i)
  fun label a = B.newLabel a
  fun bind (a, l) = B.bind (a, l)

  fun movRR (a, d, s) = if d = s then () else emit (a, A.Logic (A.ORR, A.X, d, A.zr, A.Reg s))

  (* x86-64's operations write one of their operands, so what is written over
     this level copies the first and operates on the copy. Where the copy is
     the instruction just before, the operation reads what was copied and
     the copy goes: the register it wrote is written again. *)
  fun source (a, d) =
    if d = 31 then d
    else
      case B.last a of
        SOME w =>
          if Word32.andb (w, 0wxFFE0FFFF) = Word32.orb (0wxAA0003E0, Word32.fromInt d) then
            let val s = Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0w31))
            in if s = 31 then d else (B.drop a; s) end
          else d
      | NONE => d
  (* the two sources of d := d op s *)
  fun sources (a, d, s) = let val n = source (a, d) in (n, if s = d then n else s) end

  fun movRI (a, d, n : IntInf.int) = List.app (fn i => emit (a, i)) (A.load (d, n))
  fun movInt (a, d, n) =
    if n >= 0 andalso n < 65536 then emit (a, A.Wide (A.MOVZ, A.X, d, n, 0))
    else if n < 0 andalso n >= ~65536 then emit (a, A.Wide (A.MOVN, A.X, d, ~ n - 1, 0))
    else movRI (a, d, IntInf.fromInt n)

  (* a load or a store at b + k: k in the instruction where it has a form of it, else in x16 *)
  fun mem (a, access, r, b, k, width) =
    emit (a, A.Mem (access, r,
                    if (k >= 0 andalso k mod width = 0 andalso k div width < 4096) orelse (k >= ~256 andalso k < 256) then A.Off (b, k)
                    else (movInt (a, far, k); A.Index (b, far, A.UXTX, false))))
  fun ld64 (a, d, b, k) = mem (a, A.LDRX, d, b, k, 8)
  fun ld32 (a, d, b, k) = mem (a, A.LDRW, d, b, k, 4)
  fun ld32s (a, d, b, k) = mem (a, A.LDRSW, d, b, k, 4)
  fun ld16 (a, d, b, k) = mem (a, A.LDRH, d, b, k, 2)
  fun ld8 (a, d, b, k) = mem (a, A.LDRB, d, b, k, 1)
  fun st64 (a, b, k, r) = mem (a, A.STRX, r, b, k, 8)
  fun st32 (a, b, k, r) = mem (a, A.STRW, r, b, k, 4)
  fun st8 (a, b, k, r) = mem (a, A.STRB, r, b, k, 1)
  (* an immediate's register: zero's own, or x17 *)
  fun immediate (a, 0) = A.zr
    | immediate (a, n) = (movInt (a, own, n); own)
  fun st64i (a, b, k, n) = st64 (a, b, k, immediate (a, n))
  fun st32i (a, b, k, n) = st32 (a, b, k, immediate (a, n))
  fun st32h (a, b, k, lo, hi) =
    (movRI (a, own, IntInf.+ (IntInf.fromInt lo, IntInf.* (65536, IntInf.fromInt hi))); st32 (a, b, k, own))
  fun st8i (a, b, k, n) = st8 (a, b, k, immediate (a, n))

  fun shiftOf s = case s of 1 => 0 | 2 => 1 | 4 => 2 | 8 => 3 | _ => raise A.Encode ("a scale of " ^ Int.toString s)
  (* an addition or a subtraction of an immediate, the opposite one of its opposite where it is negative *)
  fun arithI (a, plus, minus, d, s, n) =
    if n >= 0 andalso n < 4096 then emit (a, A.Arith (plus, A.X, d, s, A.Imm n))
    else if n < 0 andalso n > ~4096 then emit (a, A.Arith (minus, A.X, d, s, A.Imm (~ n)))
    else if n >= 0 andalso n mod 4096 = 0 andalso n div 4096 < 4096 then emit (a, A.Arith (plus, A.X, d, s, A.ImmHi (n div 4096)))
    else if n < 0 andalso n > ~16777216 andalso (~ n) mod 4096 = 0 then emit (a, A.Arith (minus, A.X, d, s, A.ImmHi ((~ n) div 4096)))
    else (movInt (a, far, n); emit (a, A.Arith (plus, A.X, d, s, A.Reg far)))
  fun lea (a, d, b, k) =
    if k = 0 then movRR (a, d, b) else arithI (a, A.ADD, A.SUB, d, if b = d then source (a, d) else b, k)
  fun leax (a, d, b, x, s, k) =
    (emit (a, A.Arith (A.ADD, A.X, d, b, if s = 1 then A.Reg x else A.Shifted (x, A.LSL, shiftOf s)));
     if k = 0 then () else lea (a, d, d, k))
  fun ld64x (a, d, b, x, s, k) =
    if k = 0 andalso (s = 8 orelse s = 1) then emit (a, A.Mem (A.LDRX, d, A.Index (b, x, A.UXTX, s = 8)))
    else (leax (a, own, b, x, s, 0); ld64 (a, d, own, k))
  fun leaLabel (a, d, l) = emit (a, A.Adr (d, A.Lab {label = l, add = 0}))

  fun arith (a, oper, d, s) = let val (n, m) = sources (a, d, s) in emit (a, A.Arith (oper, A.X, d, n, A.Reg m)) end
  fun logic (a, oper, d, s) = let val (n, m) = sources (a, d, s) in emit (a, A.Logic (oper, A.X, d, n, A.Reg m)) end
  fun addRR (a, d, s) = arith (a, A.ADDS, d, s)
  fun subRR (a, d, s) = arith (a, A.SUBS, d, s)
  fun andRR (a, d, s) = logic (a, A.AND, d, s)
  fun orRR (a, d, s) = logic (a, A.ORR, d, s)
  fun xorRR (a, d, s) = logic (a, A.EOR, d, s)
  fun cmpRR (a, x, y) = emit (a, A.Arith (A.SUBS, A.X, A.zr, x, A.Reg y))
  fun testRR (a, x, y) = emit (a, A.Logic (A.ANDS, A.X, A.zr, x, A.Reg y))
  fun mulRR (a, d, s) = let val (n, m) = sources (a, d, s) in emit (a, A.Mul (A.MADD, A.X, d, n, m, A.zr)) end
  (* the high half of the product against the sign of the low: not the same, and it does not fit *)
  fun mulJo (a, d, s, l) =
    (let val (n, m) = sources (a, d, s)
     in emit (a, A.High (A.SMULH, own, n, m)); emit (a, A.Mul (A.MADD, A.X, d, n, m, A.zr)) end;
     emit (a, A.Arith (A.SUBS, A.X, A.zr, own, A.Shifted (d, A.ASR, 63)));
     emit (a, A.Bcond (A.NE, A.Lab {label = l, add = 0})))
  fun addRI (a, d, n) = arithI (a, A.ADDS, A.SUBS, d, source (a, d), n)
  fun subRI (a, d, n) = arithI (a, A.SUBS, A.ADDS, d, source (a, d), n)
  fun cmpRI (a, x, n) = arithI (a, A.SUBS, A.ADDS, A.zr, x, n)
  (* a logical operation with an immediate: the machine's form of it, else through x16 *)
  fun logicI (a, oper, d, s, n) =
    case if n = 1 then SOME 0x1000 else A.bitmask (A.X, Word64.fromInt n) of
      SOME k => emit (a, A.Logic (oper, A.X, d, s, A.Mask k))
    | NONE => (movInt (a, far, n); emit (a, A.Logic (oper, A.X, d, s, A.Reg far)))
  fun andRI (a, d, n) = logicI (a, A.AND, d, source (a, d), n)
  fun orRI (a, d, n) = logicI (a, A.ORR, d, source (a, d), n)
  fun testRI (a, x, n) = logicI (a, A.ANDS, A.zr, x, n)
  fun test8MI (a, b, k, n) = (ld8 (a, own, b, k); testRI (a, own, n))
  fun rorRI (a, r, n) = let val s = source (a, r) in emit (a, A.Extr (A.X, r, s, s, n)) end
  fun mulRI (a, d, s, n) = emit (a, A.Mul (A.MADD, A.X, d, s, immediate (a, n), A.zr))
  fun neg (a, r) = emit (a, A.Arith (A.SUBS, A.X, r, A.zr, A.Reg (source (a, r))))
  fun notR (a, r) = emit (a, A.Logic (A.ORN, A.X, r, A.zr, A.Reg (source (a, r))))
  fun shlRI (a, r, n) = emit (a, A.Field (A.UBFM, A.X, r, source (a, r), (64 - n) mod 64, 63 - n))
  fun shrRI (a, r, n) = emit (a, A.Field (A.UBFM, A.X, r, source (a, r), n, 63))
  fun sarRI (a, r, n) = emit (a, A.Field (A.SBFM, A.X, r, source (a, r), n, 63))
  fun addMI (a, b, k, n) = (ld64 (a, own, b, k); arithI (a, A.ADDS, A.SUBS, own, own, n); st64 (a, b, k, own))
  fun addRM (a, d, b, k) = (ld64 (a, own, b, k); arith (a, A.ADDS, d, own))
  fun addMR (a, b, k, s) = (ld64 (a, own, b, k); arith (a, A.ADDS, own, s); st64 (a, b, k, own))
  fun subRM (a, d, b, k) = (ld64 (a, own, b, k); arith (a, A.SUBS, d, own))
  fun cmpRM (a, x, b, k) = (ld64 (a, own, b, k); cmpRR (a, x, own))
  fun cmpMI (a, b, k, n) = (ld64 (a, own, b, k); cmpRI (a, own, n))
  fun cmp8MI (a, b, k, n) = (ld8 (a, own, b, k); cmpRI (a, own, n))
  fun cmp32MI (a, b, k, n) = (ld32s (a, own, b, k); cmpRI (a, own, n))

  fun jmp (a, l) = emit (a, A.B (A.Lab {label = l, add = 0}))
  (* A jump on a comparison with 0, a test of a register or of one bit of
     it, just before: one instruction in place of the two, which leaves the
     flags as they were. *)
  fun jcc (a, c, l) =
    let
      val to = A.Lab {label = l, add = 0}
      fun plain () = emit (a, A.Bcond (cc c, to))
      fun fused i = (B.drop a; emit (a, i))
      fun either (zero, other) = case c of Equal => fused zero | NotEqual => fused other | _ => plain ()
    in
      case B.last a of
        NONE => plain ()
      | SOME w =>
          let
            fun is (mask, bits) = Word32.andb (w, mask) = bits
            fun reg k = Word32.toInt (Word32.andb (Word32.>> (w, k), 0w31))
            val n = reg 0w5
          in
            if n <> 31 andalso is (0wxFFFFFC1F, 0wxF100001F) then either (A.Cbz (A.X, n, to), A.Cbnz (A.X, n, to))       (* cmp xn, #0 *)
            else if n <> 31 andalso is (0wxFFFFFC1F, 0wx7100001F) then either (A.Cbz (A.W, n, to), A.Cbnz (A.W, n, to))  (* cmp wn, #0 *)
            else if is (0wxFFE0FC1F, 0wxEA00001F) andalso reg 0w16 = n then                              (* tst xn, xn *)
              (case c of
                 Sign => fused (A.Tbnz (n, 63, to))
               | NoSign => fused (A.Tbz (n, 63, to))
               | _ => either (A.Cbz (A.X, n, to), A.Cbnz (A.X, n, to)))
            else if is (0wxFFC0FC1F, 0wxF240001F) then                                                   (* tst xn, #(1 << k) *)
              let val k = (64 - Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0w63))) mod 64
              in either (A.Tbz (n, k, to), A.Tbnz (n, k, to)) end
            else plain ()
          end
    end
  fun jmpR (a, r) = emit (a, A.Br r)
  fun jmpM (a, b, k) = (ld64 (a, own, b, k); jmpR (a, own))
  fun trap a = emit (a, A.Brk 0)
  (* one step each while a VM has one worker on this machine, as asm_a64.c's
     are; for several, the instructions swpal and casal *)
  fun xchgMR (a, b, k, r) = (ld64 (a, own, b, k); st64 (a, b, k, r); movRR (a, r, own))
  fun casMR (a, b, k, c, r) =
    let val other = label a
    in
      ld64 (a, own, b, k); cmpRR (a, c, own); jcc (a, NotEqual, other);
      st64 (a, b, k, r); bind (a, other); movRR (a, c, own)
    end
  fun setcc (a, d, c) = emit (a, A.Select (A.CSINC, A.X, d, A.zr, A.zr, A.negate (cc c)))

  fun fld (a, f, b, k) = mem (a, A.LDRD, f, b, k, 8)
  fun fst (a, b, k, f) = mem (a, A.STRD, f, b, k, 8)
  fun fmov (a, d, s) = if d = s then () else emit (a, A.Fp1 (A.FMOV, A.D, d, s))
  fun fp2 (a, oper, d, s) = emit (a, A.Fp2 (oper, A.D, d, d, s))
  fun fadd (a, d, s) = fp2 (a, A.FADD, d, s)
  fun fsub (a, d, s) = fp2 (a, A.FSUB, d, s)
  fun fmul (a, d, s) = fp2 (a, A.FMUL, d, s)
  fun fdiv (a, d, s) = fp2 (a, A.FDIV, d, s)
  fun fsqrt (a, d, s) = emit (a, A.Fp1 (A.FSQRT, A.D, d, s))
  fun fcmp (a, x, y) = emit (a, A.Fcmp (A.D, x, y))
  fun fzero (a, f) = emit (a, A.FmovToV (A.D, f, A.zr))
  fun fmovRF (a, r, f) = emit (a, A.FmovToG (A.D, r, f))
  fun fmovFR (a, f, r) = emit (a, A.FmovToV (A.D, f, r))
end
