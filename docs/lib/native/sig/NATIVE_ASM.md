# signature NATIVE_ASM

[Native](../README.md) &rsaquo; **NATIVE_ASM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 2 |
| Documentation | 83 of 83 entries documented |
| Tests | not listed |
| Source | [lib/native/native\_asm\_sig.sml](../../../../lib/native/native_asm_sig.sml) |

## Synopsis

```sml
signature NATIVE_ASM
structure NativeAsm :> NATIVE_ASM where type t = X64Buffer.t where type instr = X64.instr
structure NativeAsmA64 :> NATIVE_ASM where type t = A64Buffer.t where type instr = A64.instr
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NativeAsm`](../str/NativeAsm.md) | The neutral level on x86-64 (NATIVE\_ASM): each operation one or two instructions of lib/x64, as runtime/register/jit/asm\_x64.c makes them, into an X64Buffer, whose jumps to labels it relaxes. Those that code is mostly made of go to it as numbers, an opcode and its fields, and no X64.instr is made of them (tests/lib/native/asm\_x64.sml holds them to lib/x64's own). | [lib/native/native\_asm.sml](../../../../lib/native/native_asm.sml) |
| [`NativeAsmA64`](../str/NativeAsmA64.md) | The neutral level on AArch64 (NATIVE\_ASM): each operation the instructions runtime/register/jit/asm\_a64.c makes for it, or fewer where the machine has an immediate the JIT does not look for, into an A64Buffer; and two instructions made one where x86-64's need two (source, jcc). x17 is this level's own, and x16 holds what an instruction has no field for -- a large immediate, a far offset: what is written over this level keeps nothing in either across an operation. | [lib/native/native\_asm\_a64.sml](../../../../lib/native/native_asm_a64.sml) |

The neutral level of the native back end: the operations of the JIT's
portable assembler (runtime/register/jit/asm.h), in SML, over a code
buffer, which the generated sequences ([`NativeSequences`](../str/NativeSequences.md)) and the items
of the back end are written in (docs/plans/performance/ir-and-optimization.md,
M13, D24). What an operation promises is asm.h's: add, sub, cmp, test and
neg set the flags a following [`jcc`](#val-jcc) or [`setcc`](#val-setcc) reads, the others leave
them undefined; after an addition [`Below`](#con-below), [`AboveEq`](#con-aboveeq), [`BelowEq`](#con-beloweq) and
[`Above`](#con-above) are not to be read, since x86-64 says [`Below`](#con-below) where the sum is
past 64 bits and AArch64 where it is not; a displacement is 32 bits; an immediate of the
arithmetic is 32 bits, signed, and of [`movRI`](#val-movri) 64\. Registers are the
target's numbers; [`vm`](#val-vm), [`heap`](#val-heap) and [`base`](#val-base) are those the code keeps.
Area: Compiler and languages

## Interface

<pre>
signature NATIVE_ASM =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-instr">instr</a>
  type <a href="#type-reg">reg</a> = int
  type <a href="#type-freg">freg</a> = int
  type <a href="#type-label">label</a> = int
  datatype <a href="#type-cond">cond</a> = <a href="#con-ov">Ov</a> | <a href="#con-noov">NoOv</a> | <a href="#con-below">Below</a> | <a href="#con-aboveeq">AboveEq</a> | <a href="#con-equal">Equal</a> | <a href="#con-notequal">NotEqual</a> | <a href="#con-beloweq">BelowEq</a> | <a href="#con-above">Above</a>
                | <a href="#con-sign">Sign</a> | <a href="#con-nosign">NoSign</a> | <a href="#con-parity">Parity</a> | <a href="#con-noparity">NoParity</a> | <a href="#con-less">Less</a> | <a href="#con-greatereq">GreaterEq</a> | <a href="#con-lesseq">LessEq</a> | <a href="#con-greater">Greater</a>
  val <a href="#val-vm">vm</a> : reg
  val <a href="#val-heap">heap</a> : reg
  val <a href="#val-base">base</a> : reg
  val <a href="#val-new">new</a> : unit -&gt; t
  val <a href="#val-clear">clear</a> : t -&gt; unit
  val <a href="#val-emit">emit</a> : t * instr -&gt; unit
  val <a href="#val-label">label</a> : t -&gt; label
  val <a href="#val-bind">bind</a> : t * label -&gt; unit
  val <a href="#val-movrr">movRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-movri">movRI</a> : t * reg * IntInf.int -&gt; unit
  val <a href="#val-ld64">ld64</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-ld32">ld32</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-ld32s">ld32s</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-ld16">ld16</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-ld8">ld8</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-ld64x">ld64x</a> : t * reg * reg * reg * int * int -&gt; unit
  val <a href="#val-st64">st64</a> : t * reg * int * reg -&gt; unit
  val <a href="#val-st32">st32</a> : t * reg * int * reg -&gt; unit
  val <a href="#val-st8">st8</a> : t * reg * int * reg -&gt; unit
  val <a href="#val-st64i">st64i</a> : t * reg * int * int -&gt; unit
  val <a href="#val-st32i">st32i</a> : t * reg * int * int -&gt; unit
  val <a href="#val-st32h">st32h</a> : t * reg * int * int * int -&gt; unit
  val <a href="#val-st8i">st8i</a> : t * reg * int * int -&gt; unit
  val <a href="#val-lea">lea</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-leax">leax</a> : t * reg * reg * reg * int * int -&gt; unit
  val <a href="#val-lealabel">leaLabel</a> : t * reg * label -&gt; unit
  val <a href="#val-addrr">addRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-subrr">subRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-andrr">andRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-orrr">orRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-xorrr">xorRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-cmprr">cmpRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-testrr">testRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-mulrr">mulRR</a> : t * reg * reg -&gt; unit
  val <a href="#val-muljo">mulJo</a> : t * reg * reg * label -&gt; unit
  val <a href="#val-addri">addRI</a> : t * reg * int -&gt; unit
  val <a href="#val-subri">subRI</a> : t * reg * int -&gt; unit
  val <a href="#val-cmpri">cmpRI</a> : t * reg * int -&gt; unit
  val <a href="#val-andri">andRI</a> : t * reg * int -&gt; unit
  val <a href="#val-orri">orRI</a> : t * reg * int -&gt; unit
  val <a href="#val-testri">testRI</a> : t * reg * int -&gt; unit
  val <a href="#val-test8mi">test8MI</a> : t * reg * int * int -&gt; unit
  val <a href="#val-rorri">rorRI</a> : t * reg * int -&gt; unit
  val <a href="#val-mulri">mulRI</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-neg">neg</a> : t * reg -&gt; unit
  val <a href="#val-notr">notR</a> : t * reg -&gt; unit
  val <a href="#val-shlri">shlRI</a> : t * reg * int -&gt; unit
  val <a href="#val-shrri">shrRI</a> : t * reg * int -&gt; unit
  val <a href="#val-sarri">sarRI</a> : t * reg * int -&gt; unit
  val <a href="#val-addmi">addMI</a> : t * reg * int * int -&gt; unit
  val <a href="#val-addrm">addRM</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-addmr">addMR</a> : t * reg * int * reg -&gt; unit
  val <a href="#val-subrm">subRM</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-cmprm">cmpRM</a> : t * reg * reg * int -&gt; unit
  val <a href="#val-xchgmr">xchgMR</a> : t * reg * int * reg -&gt; unit
  val <a href="#val-casmr">casMR</a> : t * reg * int * reg * reg -&gt; unit
  val <a href="#val-cmpmi">cmpMI</a> : t * reg * int * int -&gt; unit
  val <a href="#val-cmp8mi">cmp8MI</a> : t * reg * int * int -&gt; unit
  val <a href="#val-cmp32mi">cmp32MI</a> : t * reg * int * int -&gt; unit
  val <a href="#val-jmp">jmp</a> : t * label -&gt; unit
  val <a href="#val-jcc">jcc</a> : t * cond * label -&gt; unit
  val <a href="#val-jmpr">jmpR</a> : t * reg -&gt; unit
  val <a href="#val-jmpm">jmpM</a> : t * reg * int -&gt; unit
  val <a href="#val-trap">trap</a> : t -&gt; unit
  val <a href="#val-setcc">setcc</a> : t * reg * cond -&gt; unit
  val <a href="#val-fld">fld</a> : t * freg * reg * int -&gt; unit
  val <a href="#val-fst">fst</a> : t * reg * int * freg -&gt; unit
  val <a href="#val-fmov">fmov</a> : t * freg * freg -&gt; unit
  val <a href="#val-fadd">fadd</a> : t * freg * freg -&gt; unit
  val <a href="#val-fsub">fsub</a> : t * freg * freg -&gt; unit
  val <a href="#val-fmul">fmul</a> : t * freg * freg -&gt; unit
  val <a href="#val-fdiv">fdiv</a> : t * freg * freg -&gt; unit
  val <a href="#val-fsqrt">fsqrt</a> : t * freg * freg -&gt; unit
  val <a href="#val-fcmp">fcmp</a> : t * freg * freg -&gt; unit
  val <a href="#val-fzero">fzero</a> : t * freg -&gt; unit
  val <a href="#val-fmovrf">fmovRF</a> : t * reg * freg -&gt; unit
  val <a href="#val-fmovfr">fmovFR</a> : t * freg * reg -&gt; unit
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

A code buffer: [`X64Buffer`](../../x64/str/X64Buffer.md)'s on x86-64, [`A64Buffer`](../../aarch64/str/A64Buffer.md)'s on AArch64.

### <a name="type-instr"></a>`instr`

```sml
type instr
```

The target's instructions.

### <a name="type-reg"></a>`reg`

```sml
type reg = int
```

A general register, by the target's number.

### <a name="type-freg"></a>`freg`

```sml
type freg = int
```

A floating-point register, by the target's number.

### <a name="type-label"></a>`label`

```sml
type label = int
```

A label of the buffer.

### <a name="type-cond"></a>`cond`

```sml
datatype cond = Ov | NoOv | Below | AboveEq | Equal | NotEqual | BelowEq | Above
              | Sign | NoSign | Parity | NoParity | Less | GreaterEq | LessEq | Greater
```

The conditions a jump or a [`setcc`](#val-setcc) tests, as asm.h's: overflow, unsigned below ..., signed greater.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ov"></a>`Ov` |  |  |
| <a name="con-noov"></a>`NoOv` |  |  |
| <a name="con-below"></a>`Below` |  |  |
| <a name="con-aboveeq"></a>`AboveEq` |  |  |
| <a name="con-equal"></a>`Equal` |  |  |
| <a name="con-notequal"></a>`NotEqual` |  |  |
| <a name="con-beloweq"></a>`BelowEq` |  |  |
| <a name="con-above"></a>`Above` |  |  |
| <a name="con-sign"></a>`Sign` |  |  |
| <a name="con-nosign"></a>`NoSign` |  |  |
| <a name="con-parity"></a>`Parity` |  |  |
| <a name="con-noparity"></a>`NoParity` |  |  |
| <a name="con-less"></a>`Less` |  |  |
| <a name="con-greatereq"></a>`GreaterEq` |  |  |
| <a name="con-lesseq"></a>`LessEq` |  |  |
| <a name="con-greater"></a>`Greater` |  |  |

### <a name="val-vm"></a>`vm`

```sml
val vm : reg
```

[`vm`](#val-vm) is the register that holds the VM.

### <a name="val-heap"></a>`heap`

```sml
val heap : reg
```

[`heap`](#val-heap) is the register that holds the allocation pointer.

### <a name="val-base"></a>`base`

```sml
val base : reg
```

[`base`](#val-base) is the register that holds the frame's base.

### <a name="val-new"></a>`new`

```sml
val new : unit -> t
```

`new ()` returns an empty buffer.

### <a name="val-clear"></a>`clear`

```sml
val clear : t -> unit
```

`clear a` empties `a` for the code of another function, made in the room it has.

### <a name="val-emit"></a>`emit`

```sml
val emit : t * instr -> unit
```

`emit (a, i)` appends the target's instruction `i`; a jump to a label is better made by [`jmp`](#val-jmp) and [`jcc`](#val-jcc).

### <a name="val-label"></a>`label`

```sml
val label : t -> label
```

`label a` returns a new label of `a`, not yet bound.

### <a name="val-bind"></a>`bind`

```sml
val bind : t * label -> unit
```

`bind (a, l)` binds `l` to where the code is now.

### <a name="val-movrr"></a>`movRR`

```sml
val movRR : t * reg * reg -> unit
```

`movRR (a, d, s)` copies `s` into `d`.

### <a name="val-movri"></a>`movRI`

```sml
val movRI : t * reg * IntInf.int -> unit
```

`movRI (a, d, n)` sets `d` to the 64 bits of `n`, which is below 2^64 and not below \~2^63.

### <a name="val-ld64"></a>`ld64`

```sml
val ld64 : t * reg * reg * int -> unit
```

`ld64 (a, d, b, k)` loads the 64 bits at `b + k` into `d`.

### <a name="val-ld32"></a>`ld32`

```sml
val ld32 : t * reg * reg * int -> unit
```

`ld32 (a, d, b, k)` loads the 32 bits at `b + k` into `d`, zero-extended.

### <a name="val-ld32s"></a>`ld32s`

```sml
val ld32s : t * reg * reg * int -> unit
```

`ld32s (a, d, b, k)` loads the 32 bits at `b + k` into `d`, sign-extended.

### <a name="val-ld16"></a>`ld16`

```sml
val ld16 : t * reg * reg * int -> unit
```

`ld16 (a, d, b, k)` loads the 16 bits at `b + k` into `d`, zero-extended.

### <a name="val-ld8"></a>`ld8`

```sml
val ld8 : t * reg * reg * int -> unit
```

`ld8 (a, d, b, k)` loads the byte at `b + k` into `d`, zero-extended.

### <a name="val-ld64x"></a>`ld64x`

```sml
val ld64x : t * reg * reg * reg * int * int -> unit
```

`ld64x (a, d, b, x, s, k)` loads the 64 bits at `b + x * s + k` into `d`; `s` is 1, 2, 4 or 8.

### <a name="val-st64"></a>`st64`

```sml
val st64 : t * reg * int * reg -> unit
```

`st64 (a, b, k, r)` stores `r` at `b + k`.

### <a name="val-st32"></a>`st32`

```sml
val st32 : t * reg * int * reg -> unit
```

`st32 (a, b, k, r)` stores the low 32 bits of `r` at `b + k`.

### <a name="val-st8"></a>`st8`

```sml
val st8 : t * reg * int * reg -> unit
```

`st8 (a, b, k, r)` stores the low byte of `r` at `b + k`.

### <a name="val-st64i"></a>`st64i`

```sml
val st64i : t * reg * int * int -> unit
```

`st64i (a, b, k, n)` stores `n`, sign-extended to 64 bits, at `b + k`.

### <a name="val-st32i"></a>`st32i`

```sml
val st32i : t * reg * int * int -> unit
```

`st32i (a, b, k, n)` stores the 32 bits of `n` at `b + k`.

### <a name="val-st32h"></a>`st32h`

```sml
val st32h : t * reg * int * int * int -> unit
```

`st32h (a, b, k, lo, hi)` stores the 32 bits of `lo + 65536 * hi` at `b + k`.

### <a name="val-st8i"></a>`st8i`

```sml
val st8i : t * reg * int * int -> unit
```

`st8i (a, b, k, n)` stores the byte `n` at `b + k`.

### <a name="val-lea"></a>`lea`

```sml
val lea : t * reg * reg * int -> unit
```

`lea (a, d, b, k)` sets `d` to `b + k`.

### <a name="val-leax"></a>`leax`

```sml
val leax : t * reg * reg * reg * int * int -> unit
```

`leax (a, d, b, x, s, k)` sets `d` to `b + x * s + k`; `s` is 1, 2, 4 or 8.

### <a name="val-lealabel"></a>`leaLabel`

```sml
val leaLabel : t * reg * label -> unit
```

`leaLabel (a, d, l)` sets `d` to the address of `l`.

### <a name="val-addrr"></a>`addRR`

```sml
val addRR : t * reg * reg -> unit
```

`addRR (a, d, s)` adds `s` to `d`.

### <a name="val-subrr"></a>`subRR`

```sml
val subRR : t * reg * reg -> unit
```

`subRR (a, d, s)` subtracts `s` from `d`.

### <a name="val-andrr"></a>`andRR`

```sml
val andRR : t * reg * reg -> unit
```

`andRR (a, d, s)` makes `d` the bits of `d` and `s`.

### <a name="val-orrr"></a>`orRR`

```sml
val orRR : t * reg * reg -> unit
```

`orRR (a, d, s)` makes `d` the bits of `d` or `s`.

### <a name="val-xorrr"></a>`xorRR`

```sml
val xorRR : t * reg * reg -> unit
```

`xorRR (a, d, s)` makes `d` the bits in which `d` and `s` differ.

### <a name="val-cmprr"></a>`cmpRR`

```sml
val cmpRR : t * reg * reg -> unit
```

`cmpRR (a, x, y)` sets the flags of `x - y`.

### <a name="val-testrr"></a>`testRR`

```sml
val testRR : t * reg * reg -> unit
```

`testRR (a, x, y)` sets the flags of the bits of `x` and `y`.

### <a name="val-mulrr"></a>`mulRR`

```sml
val mulRR : t * reg * reg -> unit
```

`mulRR (a, d, s)` multiplies `d` by `s`; the flags are undefined.

### <a name="val-muljo"></a>`mulJo`

```sml
val mulJo : t * reg * reg * label -> unit
```

`mulJo (a, d, s, l)` multiplies `d` by `s`, signed, and jumps to `l` where the product is past 64 bits.

### <a name="val-addri"></a>`addRI`

```sml
val addRI : t * reg * int -> unit
```

`addRI (a, d, n)` adds `n` to `d`.

### <a name="val-subri"></a>`subRI`

```sml
val subRI : t * reg * int -> unit
```

`subRI (a, d, n)` subtracts `n` from `d`.

### <a name="val-cmpri"></a>`cmpRI`

```sml
val cmpRI : t * reg * int -> unit
```

`cmpRI (a, x, n)` sets the flags of `x - n`.

### <a name="val-andri"></a>`andRI`

```sml
val andRI : t * reg * int -> unit
```

`andRI (a, d, n)` makes `d` the bits of `d` and `n`.

### <a name="val-orri"></a>`orRI`

```sml
val orRI : t * reg * int -> unit
```

`orRI (a, d, n)` makes `d` the bits of `d` or `n`.

### <a name="val-testri"></a>`testRI`

```sml
val testRI : t * reg * int -> unit
```

`testRI (a, x, n)` sets the flags [`Equal`](#con-equal) and [`NotEqual`](#con-notequal) read of the bits of `x` and `n`.

### <a name="val-test8mi"></a>`test8MI`

```sml
val test8MI : t * reg * int * int -> unit
```

`test8MI (a, b, k, n)` sets the flags [`Equal`](#con-equal) and [`NotEqual`](#con-notequal) read of the byte at `b + k` and `n`.

### <a name="val-rorri"></a>`rorRI`

```sml
val rorRI : t * reg * int -> unit
```

`rorRI (a, r, n)` rotates `r` right by `n`, 1 to 63.

### <a name="val-mulri"></a>`mulRI`

```sml
val mulRI : t * reg * reg * int -> unit
```

`mulRI (a, d, s, n)` sets `d` to `s * n`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t * reg -> unit
```

`neg (a, r)` negates `r`.

### <a name="val-notr"></a>`notR`

```sml
val notR : t * reg -> unit
```

`notR (a, r)` complements the bits of `r`.

### <a name="val-shlri"></a>`shlRI`

```sml
val shlRI : t * reg * int -> unit
```

`shlRI (a, r, n)` shifts `r` left by `n`.

### <a name="val-shrri"></a>`shrRI`

```sml
val shrRI : t * reg * int -> unit
```

`shrRI (a, r, n)` shifts `r` right by `n`, unsigned.

### <a name="val-sarri"></a>`sarRI`

```sml
val sarRI : t * reg * int -> unit
```

`sarRI (a, r, n)` shifts `r` right by `n`, signed.

### <a name="val-addmi"></a>`addMI`

```sml
val addMI : t * reg * int * int -> unit
```

`addMI (a, b, k, n)` adds `n` to the 64 bits at `b + k`.

### <a name="val-addrm"></a>`addRM`

```sml
val addRM : t * reg * reg * int -> unit
```

`addRM (a, d, b, k)` adds the 64 bits at `b + k` to `d`.

### <a name="val-addmr"></a>`addMR`

```sml
val addMR : t * reg * int * reg -> unit
```

`addMR (a, b, k, s)` adds `s` to the 64 bits at `b + k`.

### <a name="val-subrm"></a>`subRM`

```sml
val subRM : t * reg * reg * int -> unit
```

`subRM (a, d, b, k)` subtracts the 64 bits at `b + k` from `d`.

### <a name="val-cmprm"></a>`cmpRM`

```sml
val cmpRM : t * reg * reg * int -> unit
```

`cmpRM (a, x, b, k)` sets the flags of `x` less the 64 bits at `b + k`.

### <a name="val-xchgmr"></a>`xchgMR`

```sml
val xchgMR : t * reg * int * reg -> unit
```

`xchgMR (a, b, k, r)` exchanges `r` and the 64 bits at `b + k`, in one step for every thread.

### <a name="val-casmr"></a>`casMR`

```sml
val casMR : t * reg * int * reg * reg -> unit
```

`casMR (a, b, k, c, r)` stores `r` at `b + k` where the 64 bits there are `c`'s, and else loads them into `c`, in one step for every thread.

The flags say [`Equal`](#con-equal) where it stored. `c` is the target's first
scratch register, %rax on x86-64, whose instruction has no other.

### <a name="val-cmpmi"></a>`cmpMI`

```sml
val cmpMI : t * reg * int * int -> unit
```

`cmpMI (a, b, k, n)` sets the flags of the 64 bits at `b + k` less `n`.

### <a name="val-cmp8mi"></a>`cmp8MI`

```sml
val cmp8MI : t * reg * int * int -> unit
```

`cmp8MI (a, b, k, n)` sets the flags [`Equal`](#con-equal), [`NotEqual`](#con-notequal) and the unsigned conditions read of the byte at `b + k` less `n`, which is 0 to 127.

### <a name="val-cmp32mi"></a>`cmp32MI`

```sml
val cmp32MI : t * reg * int * int -> unit
```

`cmp32MI (a, b, k, n)` sets the flags of the 32 bits at `b + k` less `n`.

### <a name="val-jmp"></a>`jmp`

```sml
val jmp : t * label -> unit
```

`jmp (a, l)` jumps to `l`, in the shortest form that reaches.

### <a name="val-jcc"></a>`jcc`

```sml
val jcc : t * cond * label -> unit
```

`jcc (a, c, l)` jumps to `l` where the flags say `c`.

### <a name="val-jmpr"></a>`jmpR`

```sml
val jmpR : t * reg -> unit
```

`jmpR (a, r)` jumps to the address in `r`.

### <a name="val-jmpm"></a>`jmpM`

```sml
val jmpM : t * reg * int -> unit
```

`jmpM (a, b, k)` jumps to the address at `b + k`.

### <a name="val-trap"></a>`trap`

```sml
val trap : t -> unit
```

`trap a` stops the program: an instruction that faults.

### <a name="val-setcc"></a>`setcc`

```sml
val setcc : t * reg * cond -> unit
```

`setcc (a, d, c)` sets `d` to 1 where the flags say `c`, else 0.

### <a name="val-fld"></a>`fld`

```sml
val fld : t * freg * reg * int -> unit
```

`fld (a, f, b, k)` loads the double at `b + k` into `f`.

### <a name="val-fst"></a>`fst`

```sml
val fst : t * reg * int * freg -> unit
```

`fst (a, b, k, f)` stores the double in `f` at `b + k`.

### <a name="val-fmov"></a>`fmov`

```sml
val fmov : t * freg * freg -> unit
```

`fmov (a, d, s)` copies the double in `s` into `d`.

### <a name="val-fadd"></a>`fadd`

```sml
val fadd : t * freg * freg -> unit
```

`fadd (a, d, s)` adds `s` to `d`.

### <a name="val-fsub"></a>`fsub`

```sml
val fsub : t * freg * freg -> unit
```

`fsub (a, d, s)` subtracts `s` from `d`.

### <a name="val-fmul"></a>`fmul`

```sml
val fmul : t * freg * freg -> unit
```

`fmul (a, d, s)` multiplies `d` by `s`.

### <a name="val-fdiv"></a>`fdiv`

```sml
val fdiv : t * freg * freg -> unit
```

`fdiv (a, d, s)` divides `d` by `s`.

### <a name="val-fsqrt"></a>`fsqrt`

```sml
val fsqrt : t * freg * freg -> unit
```

`fsqrt (a, d, s)` sets `d` to the square root of `s`.

### <a name="val-fcmp"></a>`fcmp`

```sml
val fcmp : t * freg * freg -> unit
```

`fcmp (a, x, y)` sets the flags of `x` against `y`, which are the target's own to read.

On a NaN x86-64's say [`Parity`](#con-parity) with [`Below`](#con-below) and [`Equal`](#con-equal), and AArch64's
no condition of these alone.

### <a name="val-fzero"></a>`fzero`

```sml
val fzero : t * freg -> unit
```

`fzero (a, f)` sets `f` to +0.0.

### <a name="val-fmovrf"></a>`fmovRF`

```sml
val fmovRF : t * reg * freg -> unit
```

`fmovRF (a, r, f)` copies the 64 bits of the double in `f` into `r`.

### <a name="val-fmovfr"></a>`fmovFR`

```sml
val fmovFR : t * freg * reg -> unit
```

`fmovFR (a, f, r)` copies the 64 bits in `r` into `f`, as a double.

---

<sub>Generated by runedoc from lib/native/native\_asm\_sig.sml; do not edit.</sub>
