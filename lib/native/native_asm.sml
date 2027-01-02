(* The neutral level on x86-64 (NATIVE_ASM): each operation one or two
   instructions of lib/x64, as runtime/register/jit/asm_x64.c makes them,
   into an X64Buffer, whose jumps to labels it relaxes. Those that code is
   mostly made of go to it as numbers, an opcode and its fields, and no
   X64.instr is made of them (tests/lib/native/asm_x64.sml holds them to
   lib/x64's own). *)
structure NativeAsm :> NATIVE_ASM where type t = X64Buffer.t where type instr = X64.instr =
struct
  structure X = X64
  structure B = X64Buffer
  type t = B.t
  type instr = X.instr
  type reg = int
  type freg = int
  type label = int
  datatype cond = Ov | NoOv | Below | AboveEq | Equal | NotEqual | BelowEq | Above
                | Sign | NoSign | Parity | NoParity | Less | GreaterEq | LessEq | Greater
  fun cc c =
    case c of
      Ov => X.Ov | NoOv => X.NoOv | Below => X.Below | AboveEq => X.AboveEq | Equal => X.Equal
    | NotEqual => X.NotEqual | BelowEq => X.BelowEq | Above => X.Above | Sign => X.Sign | NoSign => X.NoSign
    | Parity => X.Parity | NoParity => X.NoParity | Less => X.Less | GreaterEq => X.GreaterEq
    | LessEq => X.LessEq | Greater => X.Greater
  (* its code (X64.condCode) *)
  fun code c =
    case c of
      Ov => 0 | NoOv => 1 | Below => 2 | AboveEq => 3 | Equal => 4 | NotEqual => 5 | BelowEq => 6 | Above => 7
    | Sign => 8 | NoSign => 9 | Parity => 10 | NoParity => 11 | Less => 12 | GreaterEq => 13 | LessEq => 14
    | Greater => 15

  val vm = 13
  val heap = 5
  val base = 14

  fun new () = B.new ()
  fun clear a = B.clear a
  fun emit (a, i) = B.emit (a, i)
  fun label a = B.newLabel a
  fun bind (a, l) = B.bind (a, l)

  fun i n = X.I (X.Int (IntInf.fromInt n))
  fun m (b, k) = X.M (X.Base {base = SOME b, index = NONE, disp = X.Int (IntInf.fromInt k)})
  fun R r = X.R r

  fun movRR (a, d, s) = if d = s then () else B.rr (a, 0x89, s, d)
  val two31 : IntInf.int = IntInf.pow (2, 31)
  val two32 : IntInf.int = IntInf.pow (2, 32)
  val two30 : IntInf.int = IntInf.pow (2, 30)
  fun movRI (a, d, n : IntInf.int) =
    if IntInf.>= (n, 0) andalso IntInf.< (n, two30) then B.movi (a, d, IntInf.toInt n)
    else if IntInf.>= (n, 0) andalso IntInf.< (n, two32) then emit (a, X.Mov (X.L, X.I (X.Int n), R d))
    else if IntInf.>= (n, IntInf.~ two31) andalso IntInf.< (n, two31) then emit (a, X.Mov (X.Q, X.I (X.Int n), R d))
    else emit (a, X.MovAbs (n, d))
  fun ld64 (a, d, b, k) = B.rm (a, 8, 0x8B, d, b, k)
  fun ld32 (a, d, b, k) = B.rm (a, 0, 0x8B, d, b, k)
  fun ld32s (a, d, b, k) = emit (a, X.Movsx (X.L, X.Q, m (b, k), d))
  fun ld16 (a, d, b, k) = B.rm (a, 0, 0x0FB7, d, b, k)
  fun ld8 (a, d, b, k) = B.rm (a, 0, 0x0FB6, d, b, k)
  fun ld64x (a, d, b, x, s, k) =
    emit (a, X.Mov (X.Q, X.M (X.Base {base = SOME b, index = SOME (x, s), disp = X.Int (IntInf.fromInt k)}), R d))
  fun st64 (a, b, k, r) = B.rm (a, 8, 0x89, r, b, k)
  fun st32 (a, b, k, r) = B.rm (a, 0, 0x89, r, b, k)
  fun st8 (a, b, k, r) = emit (a, X.Mov (X.B, R r, m (b, k)))
  fun st64i (a, b, k, n) = B.mi32 (a, 8, 0xC7, 0, b, k, n)
  fun st32i (a, b, k, n) = B.mi32 (a, 0, 0xC7, 0, b, k, n)
  fun halves (lo, hi) = IntInf.+ (IntInf.fromInt lo, IntInf.* (65536, IntInf.fromInt hi))
  fun st32h (a, b, k, lo, hi) = emit (a, X.Mov (X.L, X.I (X.Int (halves (lo, hi))), m (b, k)))
  fun st8i (a, b, k, n) = B.mi8 (a, 0, 0xC6, 0, b, k, n)
  fun lea (a, d, b, k) = B.rm (a, 8, 0x8D, d, b, k)
  fun leax (a, d, b, x, s, k) = emit (a, X.Lea (X.Q, X.Base {base = SOME b, index = SOME (x, s), disp = X.Int (IntInf.fromInt k)}, d))
  fun leaLabel (a, d, l) = B.rip (a, 8, 0x8D, d, X.ToLabel l)

  fun addRR (a, d, s) = B.rr (a, 0x01, s, d)
  fun subRR (a, d, s) = B.rr (a, 0x29, s, d)
  fun andRR (a, d, s) = B.rr (a, 0x21, s, d)
  fun orRR (a, d, s) = B.rr (a, 0x09, s, d)
  fun xorRR (a, d, s) = B.rr (a, 0x31, s, d)
  fun cmpRR (a, x, y) = B.rr (a, 0x39, y, x)
  fun testRR (a, x, y) = B.rr (a, 0x85, y, x)
  fun mulRR (a, d, s) = emit (a, X.Imul2 (X.Q, R s, d))
  fun addRI (a, d, n) = B.ri (a, 0, d, n)
  fun subRI (a, d, n) = B.ri (a, 5, d, n)
  fun cmpRI (a, x, n) = B.ri (a, 7, x, n)
  fun andRI (a, d, n) = B.ri (a, 4, d, n)
  fun orRI (a, d, n) = B.ri (a, 1, d, n)
  (* a byte's test where the mask is one: the flags asm.h promises are its *)
  fun testRI (a, x, n) =
    if n >= 0 andalso n < 256 then emit (a, X.Test (X.B, i n, R x)) else emit (a, X.Test (X.Q, i n, R x))
  fun test8MI (a, b, k, n) = B.mi8 (a, 0, 0xF6, 0, b, k, n)
  fun rorRI (a, r, n) = emit (a, X.Shift (X.ROR, X.Q, X.Count n, R r))
  fun mulRI (a, d, s, n) = emit (a, X.Imul3 (X.Q, X.Int (IntInf.fromInt n), R s, d))
  fun neg (a, r) = emit (a, X.Un (X.NEG, X.Q, R r))
  fun notR (a, r) = emit (a, X.Un (X.NOT, X.Q, R r))
  fun shlRI (a, r, n) = B.shift (a, 4, r, n)
  fun shrRI (a, r, n) = B.shift (a, 5, r, n)
  fun sarRI (a, r, n) = B.shift (a, 7, r, n)
  (* an arithmetic operation of memory and a number, in a byte where that holds it *)
  fun aluMI (a, ext, b, k, n) =
    if n >= ~128 andalso n < 128 then B.mi8 (a, 8, 0x83, ext, b, k, n) else B.mi32 (a, 8, 0x81, ext, b, k, n)
  fun addMI (a, b, k, n) = aluMI (a, 0, b, k, n)
  fun addRM (a, d, b, k) = B.rm (a, 8, 0x03, d, b, k)
  fun addMR (a, b, k, s) = B.rm (a, 8, 0x01, s, b, k)
  fun subRM (a, d, b, k) = B.rm (a, 8, 0x2B, d, b, k)
  fun cmpRM (a, x, b, k) = B.rm (a, 8, 0x3B, x, b, k)
  fun xchgMR (a, b, k, r) = emit (a, X.Xchg (X.Q, R r, m (b, k)))
  fun casMR (a, b, k, c, r) =
    if c = 0 then emit (a, X.Cmpxchg (X.Q, r, X.Base {base = SOME b, index = NONE, disp = X.Int (IntInf.fromInt k)}))
    else raise X.Encode "a compare-and-swap with a register other than %rax"
  fun cmpMI (a, b, k, n) = aluMI (a, 7, b, k, n)
  fun cmp8MI (a, b, k, n) = B.mi8 (a, 0, 0x80, 7, b, k, n)
  fun cmp32MI (a, b, k, n) = emit (a, X.Alu (X.CMP, X.L, i n, m (b, k)))

  fun jmp (a, l) = B.branch (a, ~1, l)
  fun jcc (a, c, l) = B.branch (a, code c, l)
  fun mulJo (a, d, s, l) = (mulRR (a, d, s); jcc (a, Ov, l))
  fun jmpR (a, r) = emit (a, X.Jmp (X.Ind (R r)))
  fun jmpM (a, b, k) = B.rm (a, 0, 0xFF, 4, b, k)
  fun trap a = emit (a, X.Ud2)
  fun setcc (a, d, c) = (emit (a, X.Setcc (cc c, R d)); emit (a, X.Movzx (X.B, X.L, R d, d)))

  fun fld (a, f, b, k) = emit (a, X.MovSd (m (b, k), X.X f))
  fun fst (a, b, k, f) = emit (a, X.MovSd (X.X f, m (b, k)))
  fun fmov (a, d, s) = if d = s then () else emit (a, X.Sse (X.MOVAPD, X.X s, d))
  fun fadd (a, d, s) = emit (a, X.Sse (X.ADDSD, X.X s, d))
  fun fsub (a, d, s) = emit (a, X.Sse (X.SUBSD, X.X s, d))
  fun fmul (a, d, s) = emit (a, X.Sse (X.MULSD, X.X s, d))
  fun fdiv (a, d, s) = emit (a, X.Sse (X.DIVSD, X.X s, d))
  fun fsqrt (a, d, s) = emit (a, X.Sse (X.SQRTSD, X.X s, d))
  fun fcmp (a, x, y) = emit (a, X.Sse (X.UCOMISD, X.X y, x))
  fun fzero (a, f) = emit (a, X.Sse (X.XORPD, X.X f, f))
  fun fmovRF (a, r, f) = emit (a, X.MovQ (X.X f, R r))
  fun fmovFR (a, f, r) = emit (a, X.MovQ (R r, X.X f))
end
