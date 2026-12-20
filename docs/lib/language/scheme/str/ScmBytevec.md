# structure ScmBytevec

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmBytevec**

|  |  |
| --- | --- |
| Signature | [`SCM_BYTEVEC`](../sig/SCM_BYTEVEC.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_bytevec.sml](../../../../../lib/language/scheme/runtime/scm_bytevec.sml) |

## Synopsis

```sml
structure ScmBytevec :> SCM_BYTEVEC
```

## Members

What each means is on [`SCM_BYTEVEC`](../sig/SCM_BYTEVEC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`bv_res`](../sig/SCM_BYTEVEC.md#type-bv_res) | `BvOk` &#124; `BvErr` |
| datatype | [`endian`](../sig/SCM_BYTEVEC.md#type-endian) | `EndianBig` &#124; `EndianLittle` |
| val | [`bytevectorToSintList`](../sig/SCM_BYTEVEC.md#val-bytevectortosintlist) | `ScmVal.scm_val * endian * int -> ScmVal.scm_val bv_res` |
| val | [`bytevectorToUintList`](../sig/SCM_BYTEVEC.md#val-bytevectortouintlist) | `ScmVal.scm_val * endian * int -> ScmVal.scm_val bv_res` |
| val | [`copy`](../sig/SCM_BYTEVEC.md#val-copy) | `ScmVal.scm_val * int * int -> ScmVal.scm_val bv_res` |
| val | [`copyRange`](../sig/SCM_BYTEVEC.md#val-copyrange) | `ScmVal.scm_val * int * ScmVal.scm_val * int * int -> unit bv_res` |
| val | [`equal`](../sig/SCM_BYTEVEC.md#val-equal) | `ScmVal.scm_val * ScmVal.scm_val -> bool bv_res` |
| val | [`fill`](../sig/SCM_BYTEVEC.md#val-fill) | `ScmVal.scm_val * int * int * int -> unit bv_res` |
| val | [`ieeeDoubleRef`](../sig/SCM_BYTEVEC.md#val-ieeedoubleref) | `ScmVal.scm_val * int * endian -> real bv_res` |
| val | [`ieeeDoubleSet`](../sig/SCM_BYTEVEC.md#val-ieeedoubleset) | `ScmVal.scm_val * int * real * endian -> unit bv_res` |
| val | [`ieeeSingleRef`](../sig/SCM_BYTEVEC.md#val-ieeesingleref) | `ScmVal.scm_val * int * endian -> real bv_res` |
| val | [`ieeeSingleSet`](../sig/SCM_BYTEVEC.md#val-ieeesingleset) | `ScmVal.scm_val * int * real * endian -> unit bv_res` |
| val | [`length`](../sig/SCM_BYTEVEC.md#val-length) | `ScmVal.scm_val -> int bv_res` |
| val | [`makeBytevector`](../sig/SCM_BYTEVEC.md#val-makebytevector) | `int * int -> ScmVal.scm_val bv_res` |
| val | [`nativeEndianness`](../sig/SCM_BYTEVEC.md#val-nativeendianness) | `unit -> endian` |
| val | [`s16Ref`](../sig/SCM_BYTEVEC.md#val-s16ref) | `ScmVal.scm_val * int * endian -> int bv_res` |
| val | [`s16Set`](../sig/SCM_BYTEVEC.md#val-s16set) | `ScmVal.scm_val * int * int * endian -> unit bv_res` |
| val | [`s32Ref`](../sig/SCM_BYTEVEC.md#val-s32ref) | `ScmVal.scm_val * int * endian -> IntInf.int bv_res` |
| val | [`s32Set`](../sig/SCM_BYTEVEC.md#val-s32set) | `ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res` |
| val | [`s64Ref`](../sig/SCM_BYTEVEC.md#val-s64ref) | `ScmVal.scm_val * int * endian -> IntInf.int bv_res` |
| val | [`s64Set`](../sig/SCM_BYTEVEC.md#val-s64set) | `ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res` |
| val | [`s8Ref`](../sig/SCM_BYTEVEC.md#val-s8ref) | `ScmVal.scm_val * int -> int bv_res` |
| val | [`s8Set`](../sig/SCM_BYTEVEC.md#val-s8set) | `ScmVal.scm_val * int * int -> unit bv_res` |
| val | [`sintListToBytevector`](../sig/SCM_BYTEVEC.md#val-sintlisttobytevector) | `IntInf.int list * endian * int -> ScmVal.scm_val bv_res` |
| val | [`sintRef`](../sig/SCM_BYTEVEC.md#val-sintref) | `ScmVal.scm_val * int * endian * int -> IntInf.int bv_res` |
| val | [`sintSet`](../sig/SCM_BYTEVEC.md#val-sintset) | `ScmVal.scm_val * int * IntInf.int * endian * int -> unit bv_res` |
| val | [`stringToUtf16`](../sig/SCM_BYTEVEC.md#val-stringtoutf16) | `int array * endian -> ScmVal.scm_val` |
| val | [`stringToUtf32`](../sig/SCM_BYTEVEC.md#val-stringtoutf32) | `int array * endian -> ScmVal.scm_val` |
| val | [`stringToUtf8`](../sig/SCM_BYTEVEC.md#val-stringtoutf8) | `int array -> ScmVal.scm_val` |
| val | [`u16Ref`](../sig/SCM_BYTEVEC.md#val-u16ref) | `ScmVal.scm_val * int * endian -> int bv_res` |
| val | [`u16Set`](../sig/SCM_BYTEVEC.md#val-u16set) | `ScmVal.scm_val * int * int * endian -> unit bv_res` |
| val | [`u32Ref`](../sig/SCM_BYTEVEC.md#val-u32ref) | `ScmVal.scm_val * int * endian -> IntInf.int bv_res` |
| val | [`u32Set`](../sig/SCM_BYTEVEC.md#val-u32set) | `ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res` |
| val | [`u64Ref`](../sig/SCM_BYTEVEC.md#val-u64ref) | `ScmVal.scm_val * int * endian -> IntInf.int bv_res` |
| val | [`u64Set`](../sig/SCM_BYTEVEC.md#val-u64set) | `ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res` |
| val | [`u8Ref`](../sig/SCM_BYTEVEC.md#val-u8ref) | `ScmVal.scm_val * int -> int bv_res` |
| val | [`u8Set`](../sig/SCM_BYTEVEC.md#val-u8set) | `ScmVal.scm_val * int * int -> unit bv_res` |
| val | [`uintListToBytevector`](../sig/SCM_BYTEVEC.md#val-uintlisttobytevector) | `IntInf.int list * endian * int -> ScmVal.scm_val bv_res` |
| val | [`uintRef`](../sig/SCM_BYTEVEC.md#val-uintref) | `ScmVal.scm_val * int * endian * int -> IntInf.int bv_res` |
| val | [`uintSet`](../sig/SCM_BYTEVEC.md#val-uintset) | `ScmVal.scm_val * int * IntInf.int * endian * int -> unit bv_res` |
| val | [`utf16ToString`](../sig/SCM_BYTEVEC.md#val-utf16tostring) | `ScmVal.scm_val * endian option * bool -> ScmVal.scm_val bv_res` |
| val | [`utf32ToString`](../sig/SCM_BYTEVEC.md#val-utf32tostring) | `ScmVal.scm_val * endian option * bool -> ScmVal.scm_val bv_res` |
| val | [`utf8ToString`](../sig/SCM_BYTEVEC.md#val-utf8tostring) | `ScmVal.scm_val * int * int -> ScmVal.scm_val bv_res` |

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_bytevec.sml; do not edit.</sub>
