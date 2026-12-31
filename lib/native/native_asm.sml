(* The neutral level on x86-64 (NATIVE_ASM): each operation one or two
   instructions of lib/x64, as runtime/register/jit/asm_x64.c makes them,
   into an X64Buffer, whose jumps to labels it relaxes. *)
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

  val vm = 13
  val heap = 5
  val base = 14

  fun new () = B.new ()
  fun emit (a, i) = B.emit (a, i)
  fun label a = B.newLabel a
  fun bind (a, l) = B.bind (a, l)

  fun i n = X.I (X.Int (IntInf.fromInt n))
  fun m (b, k) = X.M (X.Base {base = SOME b, index = NONE, disp = X.Int (IntInf.fromInt k)})
  fun R r = X.R r

  fun movRR (a, d, s) = if d = s then () else emit (a, X.Mov (X.Q, R s, R d))
  val two31 : IntInf.int = IntInf.pow (2, 31)
  val two32 : IntInf.int = IntInf.pow (2, 32)
  fun movRI (a, d, n : IntInf.int) =
    if IntInf.>= (n, 0) andalso IntInf.< (n, two32) then emit (a, X.Mov (X.L, X.I (X.Int n), R d))
    else if IntInf.>= (n, IntInf.~ two31) andalso IntInf.< (n, two31) then emit (a, X.Mov (X.Q, X.I (X.Int n), R d))
    else emit (a, X.MovAbs (n, d))
  fun ld64 (a, d, b, k) = emit (a, X.Mov (X.Q, m (b, k), R d))
  fun ld32 (a, d, b, k) = emit (a, X.Mov (X.L, m (b, k), R d))
  fun ld32s (a, d, b, k) = emit (a, X.Movsx (X.L, X.Q, m (b, k), d))
  fun ld16 (a, d, b, k) = emit (a, X.Movzx (X.W, X.L, m (b, k), d))
  fun ld8 (a, d, b, k) = emit (a, X.Movzx (X.B, X.L, m (b, k), d))
  fun ld64x (a, d, b, x, s, k) =
    emit (a, X.Mov (X.Q, X.M (X.Base {base = SOME b, index = SOME (x, s), disp = X.Int (IntInf.fromInt k)}), R d))
  fun st64 (a, b, k, r) = emit (a, X.Mov (X.Q, R r, m (b, k)))
  fun st32 (a, b, k, r) = emit (a, X.Mov (X.L, R r, m (b, k)))
  fun st8 (a, b, k, r) = emit (a, X.Mov (X.B, R r, m (b, k)))
  fun st64i (a, b, k, n) = emit (a, X.Mov (X.Q, i n, m (b, k)))
  fun st32i (a, b, k, n) = emit (a, X.Mov (X.L, i n, m (b, k)))
  fun halves (lo, hi) = IntInf.+ (IntInf.fromInt lo, IntInf.* (65536, IntInf.fromInt hi))
  fun st32h (a, b, k, lo, hi) = emit (a, X.Mov (X.L, X.I (X.Int (halves (lo, hi))), m (b, k)))
  fun st8i (a, b, k, n) = emit (a, X.Mov (X.B, i n, m (b, k)))
  fun lea (a, d, b, k) = emit (a, X.Lea (X.Q, X.Base {base = SOME b, index = NONE, disp = X.Int (IntInf.fromInt k)}, d))
  fun leax (a, d, b, x, s, k) = emit (a, X.Lea (X.Q, X.Base {base = SOME b, index = SOME (x, s), disp = X.Int (IntInf.fromInt k)}, d))
  fun leaLabel (a, d, l) = emit (a, X.Lea (X.Q, X.Rip (X.Lab {label = l, add = 0}), d))

  fun alu (a, oper, d, s) = emit (a, X.Alu (oper, X.Q, R s, R d))
  fun addRR (a, d, s) = alu (a, X.ADD, d, s)
  fun subRR (a, d, s) = alu (a, X.SUB, d, s)
  fun andRR (a, d, s) = alu (a, X.AND, d, s)
  fun orRR (a, d, s) = alu (a, X.OR, d, s)
  fun xorRR (a, d, s) = alu (a, X.XOR, d, s)
  fun cmpRR (a, x, y) = alu (a, X.CMP, x, y)
  fun testRR (a, x, y) = emit (a, X.Test (X.Q, R y, R x))
  fun mulRR (a, d, s) = emit (a, X.Imul2 (X.Q, R s, d))
  fun alui (a, oper, d, n) = emit (a, X.Alu (oper, X.Q, i n, R d))
  fun addRI (a, d, n) = alui (a, X.ADD, d, n)
  fun subRI (a, d, n) = alui (a, X.SUB, d, n)
  fun cmpRI (a, x, n) = alui (a, X.CMP, x, n)
  fun andRI (a, d, n) = alui (a, X.AND, d, n)
  fun orRI (a, d, n) = alui (a, X.OR, d, n)
  (* a byte's test where the mask is one: the flags asm.h promises are its *)
  fun testRI (a, x, n) =
    if n >= 0 andalso n < 256 then emit (a, X.Test (X.B, i n, R x)) else emit (a, X.Test (X.Q, i n, R x))
  fun test8MI (a, b, k, n) = emit (a, X.Test (X.B, i n, m (b, k)))
  fun rorRI (a, r, n) = emit (a, X.Shift (X.ROR, X.Q, X.Count n, R r))
  fun mulRI (a, d, s, n) = emit (a, X.Imul3 (X.Q, X.Int (IntInf.fromInt n), R s, d))
  fun neg (a, r) = emit (a, X.Un (X.NEG, X.Q, R r))
  fun notR (a, r) = emit (a, X.Un (X.NOT, X.Q, R r))
  fun shift (a, s, r, n) = emit (a, X.Shift (s, X.Q, if n = 1 then X.One else X.Count n, R r))
  fun shlRI (a, r, n) = shift (a, X.SHL, r, n)
  fun shrRI (a, r, n) = shift (a, X.SHR, r, n)
  fun sarRI (a, r, n) = shift (a, X.SAR, r, n)
  fun addMI (a, b, k, n) = emit (a, X.Alu (X.ADD, X.Q, i n, m (b, k)))
  fun addRM (a, d, b, k) = emit (a, X.Alu (X.ADD, X.Q, m (b, k), R d))
  fun addMR (a, b, k, s) = emit (a, X.Alu (X.ADD, X.Q, R s, m (b, k)))
  fun subRM (a, d, b, k) = emit (a, X.Alu (X.SUB, X.Q, m (b, k), R d))
  fun cmpRM (a, x, b, k) = emit (a, X.Alu (X.CMP, X.Q, m (b, k), R x))
  fun xchgMR (a, b, k, r) = emit (a, X.Xchg (X.Q, R r, m (b, k)))
  fun casMR (a, b, k, c, r) =
    if c = 0 then emit (a, X.Cmpxchg (X.Q, r, X.Base {base = SOME b, index = NONE, disp = X.Int (IntInf.fromInt k)}))
    else raise X.Encode "a compare-and-swap with a register other than %rax"
  fun cmpMI (a, b, k, n) = emit (a, X.Alu (X.CMP, X.Q, i n, m (b, k)))
  fun cmp8MI (a, b, k, n) = emit (a, X.Alu (X.CMP, X.B, i n, m (b, k)))
  fun cmp32MI (a, b, k, n) = emit (a, X.Alu (X.CMP, X.L, i n, m (b, k)))

  fun jmp (a, l) = B.jump (a, NONE, X.Lab {label = l, add = 0})
  fun jcc (a, c, l) = B.jump (a, SOME (cc c), X.Lab {label = l, add = 0})
  fun mulJo (a, d, s, l) = (mulRR (a, d, s); jcc (a, Ov, l))
  fun jmpR (a, r) = emit (a, X.Jmp (X.Ind (R r)))
  fun jmpM (a, b, k) = emit (a, X.Jmp (X.Ind (m (b, k))))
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
