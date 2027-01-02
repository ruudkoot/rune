# structure NativeAsm

[Native](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **NativeAsm**

|  |  |
| --- | --- |
| Signature | [`NATIVE_ASM`](../sig/NATIVE_ASM.md) |
| Status | required |
| Members | 83 |
| Tests | not listed |
| Source | [lib/native/native\_asm.sml](../../../../lib/native/native_asm.sml) |

## Synopsis

```sml
structure NativeAsm :> NATIVE_ASM where type t = X64Buffer.t where type instr = X64.instr
```

The neutral level on x86-64 (NATIVE\_ASM): each operation one or two
instructions of lib/x64, as runtime/register/jit/asm\_x64.c makes them,
into an X64Buffer, whose jumps to labels it relaxes. Those that code is
mostly made of go to it as numbers, an opcode and its fields, and no
X64.instr is made of them (tests/lib/native/asm\_x64.sml holds them to
lib/x64's own).

## Members

What each means is on [`NATIVE_ASM`](../sig/NATIVE_ASM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cond`](../sig/NATIVE_ASM.md#type-cond) | `Ov` &#124; `NoOv` &#124; `Below` &#124; `AboveEq` &#124; `Equal` &#124; `NotEqual` &#124; `BelowEq` &#124; `Above` &#124; `Sign` &#124; `NoSign` &#124; `Parity` &#124; `NoParity` &#124; `Less` &#124; `GreaterEq` &#124; `LessEq` &#124; `Greater` |
| type | [`freg`](../sig/NATIVE_ASM.md#type-freg) | `int` |
| type | [`instr`](../sig/NATIVE_ASM.md#type-instr) | `X64.instr` |
| type | [`label`](../sig/NATIVE_ASM.md#type-label) | `int` |
| type | [`reg`](../sig/NATIVE_ASM.md#type-reg) | `int` |
| type | [`t`](../sig/NATIVE_ASM.md#type-t) | `X64Buffer.t` |
| val | [`addMI`](../sig/NATIVE_ASM.md#val-addmi) | `X64Buffer.t * int * int * int -> unit` |
| val | [`addMR`](../sig/NATIVE_ASM.md#val-addmr) | `X64Buffer.t * int * int * int -> unit` |
| val | [`addRI`](../sig/NATIVE_ASM.md#val-addri) | `X64Buffer.t * int * int -> unit` |
| val | [`addRM`](../sig/NATIVE_ASM.md#val-addrm) | `X64Buffer.t * int * int * int -> unit` |
| val | [`addRR`](../sig/NATIVE_ASM.md#val-addrr) | `X64Buffer.t * int * int -> unit` |
| val | [`andRI`](../sig/NATIVE_ASM.md#val-andri) | `X64Buffer.t * int * int -> unit` |
| val | [`andRR`](../sig/NATIVE_ASM.md#val-andrr) | `X64Buffer.t * int * int -> unit` |
| val | [`base`](../sig/NATIVE_ASM.md#val-base) | `int` |
| val | [`bind`](../sig/NATIVE_ASM.md#val-bind) | `X64Buffer.t * int -> unit` |
| val | [`casMR`](../sig/NATIVE_ASM.md#val-casmr) | `X64Buffer.t * int * int * int * int -> unit` |
| val | [`clear`](../sig/NATIVE_ASM.md#val-clear) | `X64Buffer.t -> unit` |
| val | [`cmp32MI`](../sig/NATIVE_ASM.md#val-cmp32mi) | `X64Buffer.t * int * int * int -> unit` |
| val | [`cmp8MI`](../sig/NATIVE_ASM.md#val-cmp8mi) | `X64Buffer.t * int * int * int -> unit` |
| val | [`cmpMI`](../sig/NATIVE_ASM.md#val-cmpmi) | `X64Buffer.t * int * int * int -> unit` |
| val | [`cmpRI`](../sig/NATIVE_ASM.md#val-cmpri) | `X64Buffer.t * int * int -> unit` |
| val | [`cmpRM`](../sig/NATIVE_ASM.md#val-cmprm) | `X64Buffer.t * int * int * int -> unit` |
| val | [`cmpRR`](../sig/NATIVE_ASM.md#val-cmprr) | `X64Buffer.t * int * int -> unit` |
| val | [`emit`](../sig/NATIVE_ASM.md#val-emit) | `X64Buffer.t * X64.instr -> unit` |
| val | [`fadd`](../sig/NATIVE_ASM.md#val-fadd) | `X64Buffer.t * int * int -> unit` |
| val | [`fcmp`](../sig/NATIVE_ASM.md#val-fcmp) | `X64Buffer.t * int * int -> unit` |
| val | [`fdiv`](../sig/NATIVE_ASM.md#val-fdiv) | `X64Buffer.t * int * int -> unit` |
| val | [`fld`](../sig/NATIVE_ASM.md#val-fld) | `X64Buffer.t * int * int * int -> unit` |
| val | [`fmov`](../sig/NATIVE_ASM.md#val-fmov) | `X64Buffer.t * int * int -> unit` |
| val | [`fmovFR`](../sig/NATIVE_ASM.md#val-fmovfr) | `X64Buffer.t * int * int -> unit` |
| val | [`fmovRF`](../sig/NATIVE_ASM.md#val-fmovrf) | `X64Buffer.t * int * int -> unit` |
| val | [`fmul`](../sig/NATIVE_ASM.md#val-fmul) | `X64Buffer.t * int * int -> unit` |
| val | [`fsqrt`](../sig/NATIVE_ASM.md#val-fsqrt) | `X64Buffer.t * int * int -> unit` |
| val | [`fst`](../sig/NATIVE_ASM.md#val-fst) | `X64Buffer.t * int * int * int -> unit` |
| val | [`fsub`](../sig/NATIVE_ASM.md#val-fsub) | `X64Buffer.t * int * int -> unit` |
| val | [`fzero`](../sig/NATIVE_ASM.md#val-fzero) | `X64Buffer.t * int -> unit` |
| val | [`heap`](../sig/NATIVE_ASM.md#val-heap) | `int` |
| val | [`jcc`](../sig/NATIVE_ASM.md#val-jcc) | `X64Buffer.t * cond * int -> unit` |
| val | [`jmp`](../sig/NATIVE_ASM.md#val-jmp) | `X64Buffer.t * int -> unit` |
| val | [`jmpM`](../sig/NATIVE_ASM.md#val-jmpm) | `X64Buffer.t * int * int -> unit` |
| val | [`jmpR`](../sig/NATIVE_ASM.md#val-jmpr) | `X64Buffer.t * int -> unit` |
| val | [`label`](../sig/NATIVE_ASM.md#val-label) | `X64Buffer.t -> int` |
| val | [`ld16`](../sig/NATIVE_ASM.md#val-ld16) | `X64Buffer.t * int * int * int -> unit` |
| val | [`ld32`](../sig/NATIVE_ASM.md#val-ld32) | `X64Buffer.t * int * int * int -> unit` |
| val | [`ld32s`](../sig/NATIVE_ASM.md#val-ld32s) | `X64Buffer.t * int * int * int -> unit` |
| val | [`ld64`](../sig/NATIVE_ASM.md#val-ld64) | `X64Buffer.t * int * int * int -> unit` |
| val | [`ld64x`](../sig/NATIVE_ASM.md#val-ld64x) | `X64Buffer.t * int * int * int * int * int -> unit` |
| val | [`ld8`](../sig/NATIVE_ASM.md#val-ld8) | `X64Buffer.t * int * int * int -> unit` |
| val | [`lea`](../sig/NATIVE_ASM.md#val-lea) | `X64Buffer.t * int * int * int -> unit` |
| val | [`leaLabel`](../sig/NATIVE_ASM.md#val-lealabel) | `X64Buffer.t * int * int -> unit` |
| val | [`leax`](../sig/NATIVE_ASM.md#val-leax) | `X64Buffer.t * int * int * int * int * int -> unit` |
| val | [`movRI`](../sig/NATIVE_ASM.md#val-movri) | `X64Buffer.t * int * IntInf.int -> unit` |
| val | [`movRR`](../sig/NATIVE_ASM.md#val-movrr) | `X64Buffer.t * int * int -> unit` |
| val | [`mulJo`](../sig/NATIVE_ASM.md#val-muljo) | `X64Buffer.t * int * int * int -> unit` |
| val | [`mulRI`](../sig/NATIVE_ASM.md#val-mulri) | `X64Buffer.t * int * int * int -> unit` |
| val | [`mulRR`](../sig/NATIVE_ASM.md#val-mulrr) | `X64Buffer.t * int * int -> unit` |
| val | [`neg`](../sig/NATIVE_ASM.md#val-neg) | `X64Buffer.t * int -> unit` |
| val | [`new`](../sig/NATIVE_ASM.md#val-new) | `unit -> X64Buffer.t` |
| val | [`notR`](../sig/NATIVE_ASM.md#val-notr) | `X64Buffer.t * int -> unit` |
| val | [`orRI`](../sig/NATIVE_ASM.md#val-orri) | `X64Buffer.t * int * int -> unit` |
| val | [`orRR`](../sig/NATIVE_ASM.md#val-orrr) | `X64Buffer.t * int * int -> unit` |
| val | [`rorRI`](../sig/NATIVE_ASM.md#val-rorri) | `X64Buffer.t * int * int -> unit` |
| val | [`sarRI`](../sig/NATIVE_ASM.md#val-sarri) | `X64Buffer.t * int * int -> unit` |
| val | [`setcc`](../sig/NATIVE_ASM.md#val-setcc) | `X64Buffer.t * int * cond -> unit` |
| val | [`shlRI`](../sig/NATIVE_ASM.md#val-shlri) | `X64Buffer.t * int * int -> unit` |
| val | [`shrRI`](../sig/NATIVE_ASM.md#val-shrri) | `X64Buffer.t * int * int -> unit` |
| val | [`st32`](../sig/NATIVE_ASM.md#val-st32) | `X64Buffer.t * int * int * int -> unit` |
| val | [`st32h`](../sig/NATIVE_ASM.md#val-st32h) | `X64Buffer.t * int * int * int * int -> unit` |
| val | [`st32i`](../sig/NATIVE_ASM.md#val-st32i) | `X64Buffer.t * int * int * int -> unit` |
| val | [`st64`](../sig/NATIVE_ASM.md#val-st64) | `X64Buffer.t * int * int * int -> unit` |
| val | [`st64i`](../sig/NATIVE_ASM.md#val-st64i) | `X64Buffer.t * int * int * int -> unit` |
| val | [`st8`](../sig/NATIVE_ASM.md#val-st8) | `X64Buffer.t * int * int * int -> unit` |
| val | [`st8i`](../sig/NATIVE_ASM.md#val-st8i) | `X64Buffer.t * int * int * int -> unit` |
| val | [`subRI`](../sig/NATIVE_ASM.md#val-subri) | `X64Buffer.t * int * int -> unit` |
| val | [`subRM`](../sig/NATIVE_ASM.md#val-subrm) | `X64Buffer.t * int * int * int -> unit` |
| val | [`subRR`](../sig/NATIVE_ASM.md#val-subrr) | `X64Buffer.t * int * int -> unit` |
| val | [`test8MI`](../sig/NATIVE_ASM.md#val-test8mi) | `X64Buffer.t * int * int * int -> unit` |
| val | [`testRI`](../sig/NATIVE_ASM.md#val-testri) | `X64Buffer.t * int * int -> unit` |
| val | [`testRR`](../sig/NATIVE_ASM.md#val-testrr) | `X64Buffer.t * int * int -> unit` |
| val | [`trap`](../sig/NATIVE_ASM.md#val-trap) | `X64Buffer.t -> unit` |
| val | [`vm`](../sig/NATIVE_ASM.md#val-vm) | `int` |
| val | [`xchgMR`](../sig/NATIVE_ASM.md#val-xchgmr) | `X64Buffer.t * int * int * int -> unit` |
| val | [`xorRR`](../sig/NATIVE_ASM.md#val-xorrr) | `X64Buffer.t * int * int -> unit` |

---

<sub>Generated by runedoc from lib/native/native\_asm.sml; do not edit.</sub>
