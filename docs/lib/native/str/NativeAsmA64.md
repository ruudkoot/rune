# structure NativeAsmA64

[Native](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **NativeAsmA64**

|  |  |
| --- | --- |
| Signature | [`NATIVE_ASM`](../sig/NATIVE_ASM.md) |
| Status | required |
| Members | 83 |
| Tests | not listed |
| Source | [lib/native/native\_asm\_a64.sml](../../../../lib/native/native_asm_a64.sml) |

## Synopsis

```sml
structure NativeAsmA64 :> NATIVE_ASM where type t = A64Buffer.t where type instr = A64.instr
```

The neutral level on AArch64 (NATIVE\_ASM): each operation the
instructions runtime/register/jit/asm\_a64.c makes for it, or fewer where
the machine has an immediate the JIT does not look for, into an
A64Buffer; and two instructions made one where x86-64's need two (source,
jcc). x17 is this level's own, and x16 holds what an instruction
has no field for -- a large immediate, a far offset: what is written
over this level keeps nothing in either across an operation.

## Members

What each means is on [`NATIVE_ASM`](../sig/NATIVE_ASM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cond`](../sig/NATIVE_ASM.md#type-cond) | `Ov` &#124; `NoOv` &#124; `Below` &#124; `AboveEq` &#124; `Equal` &#124; `NotEqual` &#124; `BelowEq` &#124; `Above` &#124; `Sign` &#124; `NoSign` &#124; `Parity` &#124; `NoParity` &#124; `Less` &#124; `GreaterEq` &#124; `LessEq` &#124; `Greater` |
| type | [`freg`](../sig/NATIVE_ASM.md#type-freg) | `int` |
| type | [`instr`](../sig/NATIVE_ASM.md#type-instr) | `A64.instr` |
| type | [`label`](../sig/NATIVE_ASM.md#type-label) | `int` |
| type | [`reg`](../sig/NATIVE_ASM.md#type-reg) | `int` |
| type | [`t`](../sig/NATIVE_ASM.md#type-t) | `A64Buffer.t` |
| val | [`addMI`](../sig/NATIVE_ASM.md#val-addmi) | `A64Buffer.t * int * int * int -> unit` |
| val | [`addMR`](../sig/NATIVE_ASM.md#val-addmr) | `A64Buffer.t * int * int * int -> unit` |
| val | [`addRI`](../sig/NATIVE_ASM.md#val-addri) | `A64Buffer.t * int * int -> unit` |
| val | [`addRM`](../sig/NATIVE_ASM.md#val-addrm) | `A64Buffer.t * int * int * int -> unit` |
| val | [`addRR`](../sig/NATIVE_ASM.md#val-addrr) | `A64Buffer.t * int * int -> unit` |
| val | [`andRI`](../sig/NATIVE_ASM.md#val-andri) | `A64Buffer.t * int * int -> unit` |
| val | [`andRR`](../sig/NATIVE_ASM.md#val-andrr) | `A64Buffer.t * int * int -> unit` |
| val | [`base`](../sig/NATIVE_ASM.md#val-base) | `int` |
| val | [`bind`](../sig/NATIVE_ASM.md#val-bind) | `A64Buffer.t * int -> unit` |
| val | [`casMR`](../sig/NATIVE_ASM.md#val-casmr) | `A64Buffer.t * int * int * int * int -> unit` |
| val | [`clear`](../sig/NATIVE_ASM.md#val-clear) | `A64Buffer.t -> unit` |
| val | [`cmp32MI`](../sig/NATIVE_ASM.md#val-cmp32mi) | `A64Buffer.t * int * int * int -> unit` |
| val | [`cmp8MI`](../sig/NATIVE_ASM.md#val-cmp8mi) | `A64Buffer.t * int * int * int -> unit` |
| val | [`cmpMI`](../sig/NATIVE_ASM.md#val-cmpmi) | `A64Buffer.t * int * int * int -> unit` |
| val | [`cmpRI`](../sig/NATIVE_ASM.md#val-cmpri) | `A64Buffer.t * int * int -> unit` |
| val | [`cmpRM`](../sig/NATIVE_ASM.md#val-cmprm) | `A64Buffer.t * int * int * int -> unit` |
| val | [`cmpRR`](../sig/NATIVE_ASM.md#val-cmprr) | `A64Buffer.t * int * int -> unit` |
| val | [`emit`](../sig/NATIVE_ASM.md#val-emit) | `A64Buffer.t * A64.instr -> unit` |
| val | [`fadd`](../sig/NATIVE_ASM.md#val-fadd) | `A64Buffer.t * int * int -> unit` |
| val | [`fcmp`](../sig/NATIVE_ASM.md#val-fcmp) | `A64Buffer.t * int * int -> unit` |
| val | [`fdiv`](../sig/NATIVE_ASM.md#val-fdiv) | `A64Buffer.t * int * int -> unit` |
| val | [`fld`](../sig/NATIVE_ASM.md#val-fld) | `A64Buffer.t * int * int * int -> unit` |
| val | [`fmov`](../sig/NATIVE_ASM.md#val-fmov) | `A64Buffer.t * int * int -> unit` |
| val | [`fmovFR`](../sig/NATIVE_ASM.md#val-fmovfr) | `A64Buffer.t * int * int -> unit` |
| val | [`fmovRF`](../sig/NATIVE_ASM.md#val-fmovrf) | `A64Buffer.t * int * int -> unit` |
| val | [`fmul`](../sig/NATIVE_ASM.md#val-fmul) | `A64Buffer.t * int * int -> unit` |
| val | [`fsqrt`](../sig/NATIVE_ASM.md#val-fsqrt) | `A64Buffer.t * int * int -> unit` |
| val | [`fst`](../sig/NATIVE_ASM.md#val-fst) | `A64Buffer.t * int * int * int -> unit` |
| val | [`fsub`](../sig/NATIVE_ASM.md#val-fsub) | `A64Buffer.t * int * int -> unit` |
| val | [`fzero`](../sig/NATIVE_ASM.md#val-fzero) | `A64Buffer.t * int -> unit` |
| val | [`heap`](../sig/NATIVE_ASM.md#val-heap) | `int` |
| val | [`jcc`](../sig/NATIVE_ASM.md#val-jcc) | `A64Buffer.t * cond * int -> unit` |
| val | [`jmp`](../sig/NATIVE_ASM.md#val-jmp) | `A64Buffer.t * int -> unit` |
| val | [`jmpM`](../sig/NATIVE_ASM.md#val-jmpm) | `A64Buffer.t * int * int -> unit` |
| val | [`jmpR`](../sig/NATIVE_ASM.md#val-jmpr) | `A64Buffer.t * int -> unit` |
| val | [`label`](../sig/NATIVE_ASM.md#val-label) | `A64Buffer.t -> int` |
| val | [`ld16`](../sig/NATIVE_ASM.md#val-ld16) | `A64Buffer.t * int * int * int -> unit` |
| val | [`ld32`](../sig/NATIVE_ASM.md#val-ld32) | `A64Buffer.t * int * int * int -> unit` |
| val | [`ld32s`](../sig/NATIVE_ASM.md#val-ld32s) | `A64Buffer.t * int * int * int -> unit` |
| val | [`ld64`](../sig/NATIVE_ASM.md#val-ld64) | `A64Buffer.t * int * int * int -> unit` |
| val | [`ld64x`](../sig/NATIVE_ASM.md#val-ld64x) | `A64Buffer.t * int * int * int * int * int -> unit` |
| val | [`ld8`](../sig/NATIVE_ASM.md#val-ld8) | `A64Buffer.t * int * int * int -> unit` |
| val | [`lea`](../sig/NATIVE_ASM.md#val-lea) | `A64Buffer.t * int * int * int -> unit` |
| val | [`leaLabel`](../sig/NATIVE_ASM.md#val-lealabel) | `A64Buffer.t * int * int -> unit` |
| val | [`leax`](../sig/NATIVE_ASM.md#val-leax) | `A64Buffer.t * int * int * int * int * int -> unit` |
| val | [`movRI`](../sig/NATIVE_ASM.md#val-movri) | `A64Buffer.t * int * IntInf.int -> unit` |
| val | [`movRR`](../sig/NATIVE_ASM.md#val-movrr) | `A64Buffer.t * int * int -> unit` |
| val | [`mulJo`](../sig/NATIVE_ASM.md#val-muljo) | `A64Buffer.t * int * int * int -> unit` |
| val | [`mulRI`](../sig/NATIVE_ASM.md#val-mulri) | `A64Buffer.t * int * int * int -> unit` |
| val | [`mulRR`](../sig/NATIVE_ASM.md#val-mulrr) | `A64Buffer.t * int * int -> unit` |
| val | [`neg`](../sig/NATIVE_ASM.md#val-neg) | `A64Buffer.t * int -> unit` |
| val | [`new`](../sig/NATIVE_ASM.md#val-new) | `unit -> A64Buffer.t` |
| val | [`notR`](../sig/NATIVE_ASM.md#val-notr) | `A64Buffer.t * int -> unit` |
| val | [`orRI`](../sig/NATIVE_ASM.md#val-orri) | `A64Buffer.t * int * int -> unit` |
| val | [`orRR`](../sig/NATIVE_ASM.md#val-orrr) | `A64Buffer.t * int * int -> unit` |
| val | [`rorRI`](../sig/NATIVE_ASM.md#val-rorri) | `A64Buffer.t * int * int -> unit` |
| val | [`sarRI`](../sig/NATIVE_ASM.md#val-sarri) | `A64Buffer.t * int * int -> unit` |
| val | [`setcc`](../sig/NATIVE_ASM.md#val-setcc) | `A64Buffer.t * int * cond -> unit` |
| val | [`shlRI`](../sig/NATIVE_ASM.md#val-shlri) | `A64Buffer.t * int * int -> unit` |
| val | [`shrRI`](../sig/NATIVE_ASM.md#val-shrri) | `A64Buffer.t * int * int -> unit` |
| val | [`st32`](../sig/NATIVE_ASM.md#val-st32) | `A64Buffer.t * int * int * int -> unit` |
| val | [`st32h`](../sig/NATIVE_ASM.md#val-st32h) | `A64Buffer.t * int * int * int * int -> unit` |
| val | [`st32i`](../sig/NATIVE_ASM.md#val-st32i) | `A64Buffer.t * int * int * int -> unit` |
| val | [`st64`](../sig/NATIVE_ASM.md#val-st64) | `A64Buffer.t * int * int * int -> unit` |
| val | [`st64i`](../sig/NATIVE_ASM.md#val-st64i) | `A64Buffer.t * int * int * int -> unit` |
| val | [`st8`](../sig/NATIVE_ASM.md#val-st8) | `A64Buffer.t * int * int * int -> unit` |
| val | [`st8i`](../sig/NATIVE_ASM.md#val-st8i) | `A64Buffer.t * int * int * int -> unit` |
| val | [`subRI`](../sig/NATIVE_ASM.md#val-subri) | `A64Buffer.t * int * int -> unit` |
| val | [`subRM`](../sig/NATIVE_ASM.md#val-subrm) | `A64Buffer.t * int * int * int -> unit` |
| val | [`subRR`](../sig/NATIVE_ASM.md#val-subrr) | `A64Buffer.t * int * int -> unit` |
| val | [`test8MI`](../sig/NATIVE_ASM.md#val-test8mi) | `A64Buffer.t * int * int * int -> unit` |
| val | [`testRI`](../sig/NATIVE_ASM.md#val-testri) | `A64Buffer.t * int * int -> unit` |
| val | [`testRR`](../sig/NATIVE_ASM.md#val-testrr) | `A64Buffer.t * int * int -> unit` |
| val | [`trap`](../sig/NATIVE_ASM.md#val-trap) | `A64Buffer.t -> unit` |
| val | [`vm`](../sig/NATIVE_ASM.md#val-vm) | `int` |
| val | [`xchgMR`](../sig/NATIVE_ASM.md#val-xchgmr) | `A64Buffer.t * int * int * int -> unit` |
| val | [`xorRR`](../sig/NATIVE_ASM.md#val-xorrr) | `A64Buffer.t * int * int -> unit` |

---

<sub>Generated by runedoc from lib/native/native\_asm\_a64.sml; do not edit.</sub>
