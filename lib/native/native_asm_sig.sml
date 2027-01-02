(* The neutral level of the native back end: the operations of the JIT's
   portable assembler (runtime/register/jit/asm.h), in SML, over a code
   buffer, which the generated sequences (`NativeSequences`) and the items
   of the back end are written in (docs/plans/performance/ir-and-optimization.md,
   M13, D24). What an operation promises is asm.h's: add, sub, cmp, test and
   neg set the flags a following `jcc` or `setcc` reads, the others leave
   them undefined; after an addition `Below`, `AboveEq`, `BelowEq` and
   `Above` are not to be read, since x86-64 says `Below` where the sum is
   past 64 bits and AArch64 where it is not; a displacement is 32 bits; an immediate of the
   arithmetic is 32 bits, signed, and of `movRI` 64. Registers are the
   target's numbers; `vm`, `heap` and `base` are those the code keeps.
   Area: Compiler and languages *)
signature NATIVE_ASM =
sig
  (* A code buffer: `X64Buffer`'s on x86-64, `A64Buffer`'s on AArch64. *)
  type t
  (* The target's instructions. *)
  type instr
  (* A general register, by the target's number. *)
  type reg = int
  (* A floating-point register, by the target's number. *)
  type freg = int
  (* A label of the buffer. *)
  type label = int

  (* The conditions a jump or a `setcc` tests, as asm.h's: overflow, unsigned below ..., signed greater. *)
  datatype cond = Ov | NoOv | Below | AboveEq | Equal | NotEqual | BelowEq | Above
                | Sign | NoSign | Parity | NoParity | Less | GreaterEq | LessEq | Greater

  (* `vm` is the register that holds the VM. *)
  val vm : reg
  (* `heap` is the register that holds the allocation pointer. *)
  val heap : reg
  (* `base` is the register that holds the frame's base. *)
  val base : reg

  (* `new ()` returns an empty buffer. *)
  val new : unit -> t
  (* `clear a` empties `a` for the code of another function, made in the room it has. *)
  val clear : t -> unit
  (* `emit (a, i)` appends the target's instruction `i`; a jump to a label is better made by `jmp` and `jcc`. *)
  val emit : t * instr -> unit
  (* `label a` returns a new label of `a`, not yet bound. *)
  val label : t -> label
  (* `bind (a, l)` binds `l` to where the code is now. *)
  val bind : t * label -> unit

  (* `movRR (a, d, s)` copies `s` into `d`. *)
  val movRR : t * reg * reg -> unit
  (* `movRI (a, d, n)` sets `d` to the 64 bits of `n`, which is below 2^64 and not below ~2^63. *)
  val movRI : t * reg * IntInf.int -> unit
  (* `ld64 (a, d, b, k)` loads the 64 bits at `b + k` into `d`. *)
  val ld64 : t * reg * reg * int -> unit
  (* `ld32 (a, d, b, k)` loads the 32 bits at `b + k` into `d`, zero-extended. *)
  val ld32 : t * reg * reg * int -> unit
  (* `ld32s (a, d, b, k)` loads the 32 bits at `b + k` into `d`, sign-extended. *)
  val ld32s : t * reg * reg * int -> unit
  (* `ld16 (a, d, b, k)` loads the 16 bits at `b + k` into `d`, zero-extended. *)
  val ld16 : t * reg * reg * int -> unit
  (* `ld8 (a, d, b, k)` loads the byte at `b + k` into `d`, zero-extended. *)
  val ld8 : t * reg * reg * int -> unit
  (* `ld64x (a, d, b, x, s, k)` loads the 64 bits at `b + x * s + k` into `d`; `s` is 1, 2, 4 or 8. *)
  val ld64x : t * reg * reg * reg * int * int -> unit
  (* `st64 (a, b, k, r)` stores `r` at `b + k`. *)
  val st64 : t * reg * int * reg -> unit
  (* `st32 (a, b, k, r)` stores the low 32 bits of `r` at `b + k`. *)
  val st32 : t * reg * int * reg -> unit
  (* `st8 (a, b, k, r)` stores the low byte of `r` at `b + k`. *)
  val st8 : t * reg * int * reg -> unit
  (* `st64i (a, b, k, n)` stores `n`, sign-extended to 64 bits, at `b + k`. *)
  val st64i : t * reg * int * int -> unit
  (* `st32i (a, b, k, n)` stores the 32 bits of `n` at `b + k`. *)
  val st32i : t * reg * int * int -> unit
  (* `st32h (a, b, k, lo, hi)` stores the 32 bits of `lo + 65536 * hi` at `b + k`. *)
  val st32h : t * reg * int * int * int -> unit
  (* `st8i (a, b, k, n)` stores the byte `n` at `b + k`. *)
  val st8i : t * reg * int * int -> unit
  (* `lea (a, d, b, k)` sets `d` to `b + k`. *)
  val lea : t * reg * reg * int -> unit
  (* `leax (a, d, b, x, s, k)` sets `d` to `b + x * s + k`; `s` is 1, 2, 4 or 8. *)
  val leax : t * reg * reg * reg * int * int -> unit
  (* `leaLabel (a, d, l)` sets `d` to the address of `l`. *)
  val leaLabel : t * reg * label -> unit

  (* `addRR (a, d, s)` adds `s` to `d`. *)
  val addRR : t * reg * reg -> unit
  (* `subRR (a, d, s)` subtracts `s` from `d`. *)
  val subRR : t * reg * reg -> unit
  (* `andRR (a, d, s)` makes `d` the bits of `d` and `s`. *)
  val andRR : t * reg * reg -> unit
  (* `orRR (a, d, s)` makes `d` the bits of `d` or `s`. *)
  val orRR : t * reg * reg -> unit
  (* `xorRR (a, d, s)` makes `d` the bits in which `d` and `s` differ. *)
  val xorRR : t * reg * reg -> unit
  (* `cmpRR (a, x, y)` sets the flags of `x - y`. *)
  val cmpRR : t * reg * reg -> unit
  (* `testRR (a, x, y)` sets the flags of the bits of `x` and `y`. *)
  val testRR : t * reg * reg -> unit
  (* `mulRR (a, d, s)` multiplies `d` by `s`; the flags are undefined. *)
  val mulRR : t * reg * reg -> unit
  (* `mulJo (a, d, s, l)` multiplies `d` by `s`, signed, and jumps to `l` where the product is past 64 bits. *)
  val mulJo : t * reg * reg * label -> unit
  (* `addRI (a, d, n)` adds `n` to `d`. *)
  val addRI : t * reg * int -> unit
  (* `subRI (a, d, n)` subtracts `n` from `d`. *)
  val subRI : t * reg * int -> unit
  (* `cmpRI (a, x, n)` sets the flags of `x - n`. *)
  val cmpRI : t * reg * int -> unit
  (* `andRI (a, d, n)` makes `d` the bits of `d` and `n`. *)
  val andRI : t * reg * int -> unit
  (* `orRI (a, d, n)` makes `d` the bits of `d` or `n`. *)
  val orRI : t * reg * int -> unit
  (* `testRI (a, x, n)` sets the flags `Equal` and `NotEqual` read of the bits of `x` and `n`. *)
  val testRI : t * reg * int -> unit
  (* `test8MI (a, b, k, n)` sets the flags `Equal` and `NotEqual` read of the byte at `b + k` and `n`. *)
  val test8MI : t * reg * int * int -> unit
  (* `rorRI (a, r, n)` rotates `r` right by `n`, 1 to 63. *)
  val rorRI : t * reg * int -> unit
  (* `mulRI (a, d, s, n)` sets `d` to `s * n`. *)
  val mulRI : t * reg * reg * int -> unit
  (* `neg (a, r)` negates `r`. *)
  val neg : t * reg -> unit
  (* `notR (a, r)` complements the bits of `r`. *)
  val notR : t * reg -> unit
  (* `shlRI (a, r, n)` shifts `r` left by `n`. *)
  val shlRI : t * reg * int -> unit
  (* `shrRI (a, r, n)` shifts `r` right by `n`, unsigned. *)
  val shrRI : t * reg * int -> unit
  (* `sarRI (a, r, n)` shifts `r` right by `n`, signed. *)
  val sarRI : t * reg * int -> unit
  (* `addMI (a, b, k, n)` adds `n` to the 64 bits at `b + k`. *)
  val addMI : t * reg * int * int -> unit
  (* `addRM (a, d, b, k)` adds the 64 bits at `b + k` to `d`. *)
  val addRM : t * reg * reg * int -> unit
  (* `addMR (a, b, k, s)` adds `s` to the 64 bits at `b + k`. *)
  val addMR : t * reg * int * reg -> unit
  (* `subRM (a, d, b, k)` subtracts the 64 bits at `b + k` from `d`. *)
  val subRM : t * reg * reg * int -> unit
  (* `cmpRM (a, x, b, k)` sets the flags of `x` less the 64 bits at `b + k`. *)
  val cmpRM : t * reg * reg * int -> unit
  (* `xchgMR (a, b, k, r)` exchanges `r` and the 64 bits at `b + k`, in one step for every thread. *)
  val xchgMR : t * reg * int * reg -> unit
  (* `casMR (a, b, k, c, r)` stores `r` at `b + k` where the 64 bits there are `c`'s, and else loads them into `c`, in one step for every thread.

     The flags say `Equal` where it stored. `c` is the target's first
     scratch register, %rax on x86-64, whose instruction has no other. *)
  val casMR : t * reg * int * reg * reg -> unit
  (* `cmpMI (a, b, k, n)` sets the flags of the 64 bits at `b + k` less `n`. *)
  val cmpMI : t * reg * int * int -> unit
  (* `cmp8MI (a, b, k, n)` sets the flags `Equal`, `NotEqual` and the unsigned conditions read of the byte at `b + k` less `n`, which is 0 to 127. *)
  val cmp8MI : t * reg * int * int -> unit
  (* `cmp32MI (a, b, k, n)` sets the flags of the 32 bits at `b + k` less `n`. *)
  val cmp32MI : t * reg * int * int -> unit

  (* `jmp (a, l)` jumps to `l`, in the shortest form that reaches. *)
  val jmp : t * label -> unit
  (* `jcc (a, c, l)` jumps to `l` where the flags say `c`. *)
  val jcc : t * cond * label -> unit
  (* `jmpR (a, r)` jumps to the address in `r`. *)
  val jmpR : t * reg -> unit
  (* `jmpM (a, b, k)` jumps to the address at `b + k`. *)
  val jmpM : t * reg * int -> unit
  (* `trap a` stops the program: an instruction that faults. *)
  val trap : t -> unit
  (* `setcc (a, d, c)` sets `d` to 1 where the flags say `c`, else 0. *)
  val setcc : t * reg * cond -> unit

  (* `fld (a, f, b, k)` loads the double at `b + k` into `f`. *)
  val fld : t * freg * reg * int -> unit
  (* `fst (a, b, k, f)` stores the double in `f` at `b + k`. *)
  val fst : t * reg * int * freg -> unit
  (* `fmov (a, d, s)` copies the double in `s` into `d`. *)
  val fmov : t * freg * freg -> unit
  (* `fadd (a, d, s)` adds `s` to `d`. *)
  val fadd : t * freg * freg -> unit
  (* `fsub (a, d, s)` subtracts `s` from `d`. *)
  val fsub : t * freg * freg -> unit
  (* `fmul (a, d, s)` multiplies `d` by `s`. *)
  val fmul : t * freg * freg -> unit
  (* `fdiv (a, d, s)` divides `d` by `s`. *)
  val fdiv : t * freg * freg -> unit
  (* `fsqrt (a, d, s)` sets `d` to the square root of `s`. *)
  val fsqrt : t * freg * freg -> unit
  (* `fcmp (a, x, y)` sets the flags of `x` against `y`, which are the target's own to read.

     On a NaN x86-64's say `Parity` with `Below` and `Equal`, and AArch64's
     no condition of these alone. *)
  val fcmp : t * freg * freg -> unit
  (* `fzero (a, f)` sets `f` to +0.0. *)
  val fzero : t * freg -> unit
  (* `fmovRF (a, r, f)` copies the 64 bits of the double in `f` into `r`. *)
  val fmovRF : t * reg * freg -> unit
  (* `fmovFR (a, f, r)` copies the 64 bits in `r` into `f`, as a double. *)
  val fmovFR : t * freg * reg -> unit
end
