# signature SCM_BYTEVEC

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_BYTEVEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_bytevec\_sig.sml](../../../../../lib/language/scheme/runtime/scm_bytevec_sig.sml) |

## Synopsis

```sml
signature SCM_BYTEVEC
structure ScmBytevec :> SCM_BYTEVEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmBytevec`](../str/ScmBytevec.md) |  | [lib/language/scheme/runtime/scm\_bytevec.sml](../../../../../lib/language/scheme/runtime/scm_bytevec.sml) |

R6RS `(rnrs bytevectors)` and R7RS bytevector operations: explicit and native
endianness, u8..u64/s8..s64, arbitrary-width uint/sint, IEEE-754
single/double floats, and UTF-8/UTF-16/UTF-32 string transcoding
(docs/plans/language/scheme.md, M7).

## Interface

<pre>
signature SCM_BYTEVEC =
sig
  datatype <a href="#type-endian">endian</a> = <a href="#con-endianbig">EndianBig</a> | <a href="#con-endianlittle">EndianLittle</a>
  datatype 'a <a href="#type-bv_res">bv_res</a> =
      <a href="#con-bvok">BvOk</a> of 'a
    | <a href="#con-bverr">BvErr</a> of string
  val <a href="#val-nativeendianness">nativeEndianness</a> : unit -&gt; endian
  val <a href="#val-makebytevector">makeBytevector</a> : int * int -&gt; ScmVal.scm_val bv_res
  val <a href="#val-length">length</a> : ScmVal.scm_val -&gt; int bv_res
  val <a href="#val-equal">equal</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; bool bv_res
  val <a href="#val-fill">fill</a> : ScmVal.scm_val * int * int * int -&gt; unit bv_res
  val <a href="#val-copy">copy</a> : ScmVal.scm_val * int * int -&gt; ScmVal.scm_val bv_res
  val <a href="#val-copyrange">copyRange</a> : ScmVal.scm_val * int * ScmVal.scm_val * int * int -&gt; unit bv_res
  val <a href="#val-u8ref">u8Ref</a> : ScmVal.scm_val * int -&gt; int bv_res
  val <a href="#val-s8ref">s8Ref</a> : ScmVal.scm_val * int -&gt; int bv_res
  val <a href="#val-u8set">u8Set</a> : ScmVal.scm_val * int * int -&gt; unit bv_res
  val <a href="#val-s8set">s8Set</a> : ScmVal.scm_val * int * int -&gt; unit bv_res
  val <a href="#val-u16ref">u16Ref</a> : ScmVal.scm_val * int * endian -&gt; int bv_res
  val <a href="#val-s16ref">s16Ref</a> : ScmVal.scm_val * int * endian -&gt; int bv_res
  val <a href="#val-u16set">u16Set</a> : ScmVal.scm_val * int * int * endian -&gt; unit bv_res
  val <a href="#val-s16set">s16Set</a> : ScmVal.scm_val * int * int * endian -&gt; unit bv_res
  val <a href="#val-u32ref">u32Ref</a> : ScmVal.scm_val * int * endian -&gt; IntInf.int bv_res
  val <a href="#val-s32ref">s32Ref</a> : ScmVal.scm_val * int * endian -&gt; IntInf.int bv_res
  val <a href="#val-u32set">u32Set</a> : ScmVal.scm_val * int * IntInf.int * endian -&gt; unit bv_res
  val <a href="#val-s32set">s32Set</a> : ScmVal.scm_val * int * IntInf.int * endian -&gt; unit bv_res
  val <a href="#val-u64ref">u64Ref</a> : ScmVal.scm_val * int * endian -&gt; IntInf.int bv_res
  val <a href="#val-s64ref">s64Ref</a> : ScmVal.scm_val * int * endian -&gt; IntInf.int bv_res
  val <a href="#val-u64set">u64Set</a> : ScmVal.scm_val * int * IntInf.int * endian -&gt; unit bv_res
  val <a href="#val-s64set">s64Set</a> : ScmVal.scm_val * int * IntInf.int * endian -&gt; unit bv_res
  val <a href="#val-uintref">uintRef</a> : ScmVal.scm_val * int * endian * int -&gt; IntInf.int bv_res
  val <a href="#val-sintref">sintRef</a> : ScmVal.scm_val * int * endian * int -&gt; IntInf.int bv_res
  val <a href="#val-uintset">uintSet</a> : ScmVal.scm_val * int * IntInf.int * endian * int -&gt; unit bv_res
  val <a href="#val-sintset">sintSet</a> : ScmVal.scm_val * int * IntInf.int * endian * int -&gt; unit bv_res
  val <a href="#val-ieeesingleref">ieeeSingleRef</a> : ScmVal.scm_val * int * endian -&gt; real bv_res
  val <a href="#val-ieeesingleset">ieeeSingleSet</a> : ScmVal.scm_val * int * real * endian -&gt; unit bv_res
  val <a href="#val-ieeedoubleref">ieeeDoubleRef</a> : ScmVal.scm_val * int * endian -&gt; real bv_res
  val <a href="#val-ieeedoubleset">ieeeDoubleSet</a> : ScmVal.scm_val * int * real * endian -&gt; unit bv_res
  val <a href="#val-stringtoutf8">stringToUtf8</a> : int array -&gt; ScmVal.scm_val
  val <a href="#val-utf8tostring">utf8ToString</a> : ScmVal.scm_val * int * int -&gt; ScmVal.scm_val bv_res
  val <a href="#val-stringtoutf16">stringToUtf16</a> : int array * endian -&gt; ScmVal.scm_val
  val <a href="#val-utf16tostring">utf16ToString</a> : ScmVal.scm_val * endian option * bool -&gt; ScmVal.scm_val bv_res
  val <a href="#val-stringtoutf32">stringToUtf32</a> : int array * endian -&gt; ScmVal.scm_val
  val <a href="#val-utf32tostring">utf32ToString</a> : ScmVal.scm_val * endian option * bool -&gt; ScmVal.scm_val bv_res
  val <a href="#val-bytevectortouintlist">bytevectorToUintList</a> : ScmVal.scm_val * endian * int -&gt; ScmVal.scm_val bv_res
  val <a href="#val-bytevectortosintlist">bytevectorToSintList</a> : ScmVal.scm_val * endian * int -&gt; ScmVal.scm_val bv_res
  val <a href="#val-uintlisttobytevector">uintListToBytevector</a> : IntInf.int list * endian * int -&gt; ScmVal.scm_val bv_res
  val <a href="#val-sintlisttobytevector">sintListToBytevector</a> : IntInf.int list * endian * int -&gt; ScmVal.scm_val bv_res
end
</pre>

### <a name="type-endian"></a>`endian`

```sml
datatype endian = EndianBig | EndianLittle
```

Byte order for multi-byte bytevector access.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-endianbig"></a>`EndianBig` |  |  |
| <a name="con-endianlittle"></a>`EndianLittle` |  |  |

### <a name="type-bv_res"></a>`bv_res`

```sml
datatype 'a bv_res =
    BvOk of 'a
  | BvErr of string
```

Result of a bytevector operation: either a value or an error message.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bvok"></a>`BvOk` | `'a` |  |
| <a name="con-bverr"></a>`BvErr` | `string` |  |

### <a name="val-nativeendianness"></a>`nativeEndianness`

```sml
val nativeEndianness : unit -> endian
```

`nativeEndianness ()` returns the host platform byte order.

### <a name="val-makebytevector"></a>`makeBytevector`

```sml
val makeBytevector : int * int -> ScmVal.scm_val bv_res
```

`makeBytevector (len, fillByte)` allocates a mutable bytevector of `len` bytes.

### <a name="val-length"></a>`length`

```sml
val length : ScmVal.scm_val -> int bv_res
```

`length bv` returns the byte length of `bv`.

### <a name="val-equal"></a>`equal`

```sml
val equal : ScmVal.scm_val * ScmVal.scm_val -> bool bv_res
```

`equal (a, b)` tests whether bytevectors `a` and `b` have equal contents.

### <a name="val-fill"></a>`fill`

```sml
val fill : ScmVal.scm_val * int * int * int -> unit bv_res
```

`fill (bv, start, count, b)` fills a slice of `bv` with octet `b`.

### <a name="val-copy"></a>`copy`

```sml
val copy : ScmVal.scm_val * int * int -> ScmVal.scm_val bv_res
```

`copy (bv, start, count)` returns a fresh copy of `bv` from `start` for `count` bytes.

### <a name="val-copyrange"></a>`copyRange`

```sml
val copyRange : ScmVal.scm_val * int * ScmVal.scm_val * int * int -> unit bv_res
```

`copyRange (src, sStart, dst, dStart, count)` copies `count` bytes between bytevectors.

### <a name="val-u8ref"></a>`u8Ref`

```sml
val u8Ref : ScmVal.scm_val * int -> int bv_res
```

`u8Ref (bv, k)` reads an unsigned 8-bit integer at index `k`.

### <a name="val-s8ref"></a>`s8Ref`

```sml
val s8Ref : ScmVal.scm_val * int -> int bv_res
```

`s8Ref (bv, k)` reads a signed 8-bit integer at index `k`.

### <a name="val-u8set"></a>`u8Set`

```sml
val u8Set : ScmVal.scm_val * int * int -> unit bv_res
```

`u8Set (bv, k, v)` writes unsigned octet `v` at index `k`.

### <a name="val-s8set"></a>`s8Set`

```sml
val s8Set : ScmVal.scm_val * int * int -> unit bv_res
```

`s8Set (bv, k, v)` writes signed 8-bit integer `v` at index `k`.

### <a name="val-u16ref"></a>`u16Ref`

```sml
val u16Ref : ScmVal.scm_val * int * endian -> int bv_res
```

`u16Ref (bv, k, en)` reads an unsigned 16-bit integer using endianness `en`.

### <a name="val-s16ref"></a>`s16Ref`

```sml
val s16Ref : ScmVal.scm_val * int * endian -> int bv_res
```

`s16Ref (bv, k, en)` reads a signed 16-bit integer using endianness `en`.

### <a name="val-u16set"></a>`u16Set`

```sml
val u16Set : ScmVal.scm_val * int * int * endian -> unit bv_res
```

`u16Set (bv, k, v, en)` writes an unsigned 16-bit integer using endianness `en`.

### <a name="val-s16set"></a>`s16Set`

```sml
val s16Set : ScmVal.scm_val * int * int * endian -> unit bv_res
```

`s16Set (bv, k, v, en)` writes a signed 16-bit integer using endianness `en`.

### <a name="val-u32ref"></a>`u32Ref`

```sml
val u32Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res
```

`u32Ref (bv, k, en)` reads an unsigned 32-bit integer using endianness `en`.

### <a name="val-s32ref"></a>`s32Ref`

```sml
val s32Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res
```

`s32Ref (bv, k, en)` reads a signed 32-bit integer using endianness `en`.

### <a name="val-u32set"></a>`u32Set`

```sml
val u32Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res
```

`u32Set (bv, k, v, en)` writes an unsigned 32-bit integer using endianness `en`.

### <a name="val-s32set"></a>`s32Set`

```sml
val s32Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res
```

`s32Set (bv, k, v, en)` writes a signed 32-bit integer using endianness `en`.

### <a name="val-u64ref"></a>`u64Ref`

```sml
val u64Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res
```

`u64Ref (bv, k, en)` reads an unsigned 64-bit integer using endianness `en`.

### <a name="val-s64ref"></a>`s64Ref`

```sml
val s64Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res
```

`s64Ref (bv, k, en)` reads a signed 64-bit integer using endianness `en`.

### <a name="val-u64set"></a>`u64Set`

```sml
val u64Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res
```

`u64Set (bv, k, v, en)` writes an unsigned 64-bit integer using endianness `en`.

### <a name="val-s64set"></a>`s64Set`

```sml
val s64Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res
```

`s64Set (bv, k, v, en)` writes a signed 64-bit integer using endianness `en`.

### <a name="val-uintref"></a>`uintRef`

```sml
val uintRef : ScmVal.scm_val * int * endian * int -> IntInf.int bv_res
```

`uintRef (bv, k, en, size)` reads an unsigned `size`\-byte integer.

### <a name="val-sintref"></a>`sintRef`

```sml
val sintRef : ScmVal.scm_val * int * endian * int -> IntInf.int bv_res
```

`sintRef (bv, k, en, size)` reads a signed `size`\-byte integer.

### <a name="val-uintset"></a>`uintSet`

```sml
val uintSet : ScmVal.scm_val * int * IntInf.int * endian * int -> unit bv_res
```

`uintSet (bv, k, v, en, size)` writes an unsigned `size`\-byte integer.

### <a name="val-sintset"></a>`sintSet`

```sml
val sintSet : ScmVal.scm_val * int * IntInf.int * endian * int -> unit bv_res
```

`sintSet (bv, k, v, en, size)` writes a signed `size`\-byte integer.

### <a name="val-ieeesingleref"></a>`ieeeSingleRef`

```sml
val ieeeSingleRef : ScmVal.scm_val * int * endian -> real bv_res
```

`ieeeSingleRef (bv, k, en)` reads an IEEE-754 single-precision float.

### <a name="val-ieeesingleset"></a>`ieeeSingleSet`

```sml
val ieeeSingleSet : ScmVal.scm_val * int * real * endian -> unit bv_res
```

`ieeeSingleSet (bv, k, r, en)` writes an IEEE-754 single-precision float.

### <a name="val-ieeedoubleref"></a>`ieeeDoubleRef`

```sml
val ieeeDoubleRef : ScmVal.scm_val * int * endian -> real bv_res
```

`ieeeDoubleRef (bv, k, en)` reads an IEEE-754 double-precision float.

### <a name="val-ieeedoubleset"></a>`ieeeDoubleSet`

```sml
val ieeeDoubleSet : ScmVal.scm_val * int * real * endian -> unit bv_res
```

`ieeeDoubleSet (bv, k, r, en)` writes an IEEE-754 double-precision float.

### <a name="val-stringtoutf8"></a>`stringToUtf8`

```sml
val stringToUtf8 : int array -> ScmVal.scm_val
```

`stringToUtf8 arr` encodes Unicode scalar array `arr` as a UTF-8 bytevector.

### <a name="val-utf8tostring"></a>`utf8ToString`

```sml
val utf8ToString : ScmVal.scm_val * int * int -> ScmVal.scm_val bv_res
```

`utf8ToString (bv, start, count)` decodes a slice of `bv` from UTF-8.

### <a name="val-stringtoutf16"></a>`stringToUtf16`

```sml
val stringToUtf16 : int array * endian -> ScmVal.scm_val
```

`stringToUtf16 (arr, en)` encodes Unicode scalar array `arr` as UTF-16.

### <a name="val-utf16tostring"></a>`utf16ToString`

```sml
val utf16ToString : ScmVal.scm_val * endian option * bool -> ScmVal.scm_val bv_res
```

`utf16ToString (bv, enOpt, forceEn)` decodes UTF-16 bytes with optional BOM handling.

### <a name="val-stringtoutf32"></a>`stringToUtf32`

```sml
val stringToUtf32 : int array * endian -> ScmVal.scm_val
```

`stringToUtf32 (arr, en)` encodes Unicode scalar array `arr` as UTF-32.

### <a name="val-utf32tostring"></a>`utf32ToString`

```sml
val utf32ToString : ScmVal.scm_val * endian option * bool -> ScmVal.scm_val bv_res
```

`utf32ToString (bv, enOpt, forceEn)` decodes UTF-32 bytes with optional BOM handling.

### <a name="val-bytevectortouintlist"></a>`bytevectorToUintList`

```sml
val bytevectorToUintList : ScmVal.scm_val * endian * int -> ScmVal.scm_val bv_res
```

`bytevectorToUintList (bv, en, size)` splits `bv` into a list of unsigned integers.

### <a name="val-bytevectortosintlist"></a>`bytevectorToSintList`

```sml
val bytevectorToSintList : ScmVal.scm_val * endian * int -> ScmVal.scm_val bv_res
```

`bytevectorToSintList (bv, en, size)` splits `bv` into a list of signed integers.

### <a name="val-uintlisttobytevector"></a>`uintListToBytevector`

```sml
val uintListToBytevector : IntInf.int list * endian * int -> ScmVal.scm_val bv_res
```

`uintListToBytevector (xs, en, size)` packs unsigned integers `xs` into a bytevector.

### <a name="val-sintlisttobytevector"></a>`sintListToBytevector`

```sml
val sintListToBytevector : IntInf.int list * endian * int -> ScmVal.scm_val bv_res
```

`sintListToBytevector (xs, en, size)` packs signed integers `xs` into a bytevector.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_bytevec\_sig.sml; do not edit.</sub>
