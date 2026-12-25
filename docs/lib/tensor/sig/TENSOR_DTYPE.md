# signature TENSOR_DTYPE

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **TENSOR_DTYPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 75 of 75 entries documented |
| Tests | not listed |
| Source | [lib/tensor/tensor\_dtype\_sig.sml](../../../../lib/tensor/tensor_dtype_sig.sml) |

## Synopsis

```sml
signature TENSOR_DTYPE
structure TensorDtype : TENSOR_DTYPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorDtype`](../str/TensorDtype.md) |  | [lib/tensor/tensor\_dtype.sml](../../../../lib/tensor/tensor_dtype.sml) |

Static dtype witnesses, IEEE binary16 ([`Float16`](#str-float16)) and bfloat16 ([`BFloat16`](#str-bfloat16))
scalars, complex scalar aliases ([`complex128`](#type-complex128) definitionally equal to
Complex.t), open boxed algebraic traits, and NEP-50 promotion rules.

External equivalents: NumPy numpy.dtype, PyTorch torch.dtype,
Julia element types (`Float64`, `Float32`, [`Float16`](#str-float16), `ComplexF64`, `BigInt`, [`Rational`](#con-rational)).

## Contents

[Built-In Hardware &amp; Exact Witnesses](#built-in-hardware--exact-witnesses) &middot;
[Open Boxed / Algebraic Witnesses (Generative Prism IDs)](#open-boxed--algebraic-witnesses-generative-prism-ids) &middot;
[Metadata, Queries &amp; NEP-50 Promotion](#metadata-queries--nep-50-promotion)

## Interface

<pre>
signature TENSOR_DTYPE =
sig
  structure <a href="#str-float16">Float16</a> :
  sig
    eqtype <a href="#type-float16.t">t</a>
    val <a href="#val-float16.zero">zero</a> : t
    val <a href="#val-float16.one">one</a> : t
    val <a href="#val-float16.frombits">fromBits</a> : Word16.word -&gt; t
    val <a href="#val-float16.tobits">toBits</a> : t -&gt; Word16.word
    val <a href="#val-float16.fromreal">fromReal</a> : real -&gt; t
    val <a href="#val-float16.toreal">toReal</a> : t -&gt; real
    val <a href="#val-float16.fromreal32">fromReal32</a> : Real32.real -&gt; t
    val <a href="#val-float16.toreal32">toReal32</a> : t -&gt; Real32.real
    val <a href="#val-float16.isnan">isNan</a> : t -&gt; bool
    val <a href="#val-float16.isfinite">isFinite</a> : t -&gt; bool
    val <a href="#val-float16.tostring">toString</a> : t -&gt; string
  end
  structure <a href="#str-bfloat16">BFloat16</a> :
  sig
    eqtype <a href="#type-bfloat16.t">t</a>
    val <a href="#val-bfloat16.zero">zero</a> : t
    val <a href="#val-bfloat16.one">one</a> : t
    val <a href="#val-bfloat16.frombits">fromBits</a> : Word16.word -&gt; t
    val <a href="#val-bfloat16.tobits">toBits</a> : t -&gt; Word16.word
    val <a href="#val-bfloat16.fromreal">fromReal</a> : real -&gt; t
    val <a href="#val-bfloat16.toreal">toReal</a> : t -&gt; real
    val <a href="#val-bfloat16.fromreal32">fromReal32</a> : Real32.real -&gt; t
    val <a href="#val-bfloat16.toreal32">toReal32</a> : t -&gt; Real32.real
    val <a href="#val-bfloat16.isnan">isNan</a> : t -&gt; bool
    val <a href="#val-bfloat16.isfinite">isFinite</a> : t -&gt; bool
    val <a href="#val-bfloat16.tostring">toString</a> : t -&gt; string
  end
  type <a href="#type-complex128">complex128</a> = {<a href="#fld-complex128.re">re</a> : real, <a href="#fld-complex128.im">im</a> : real}
  type <a href="#type-complex64">complex64</a> = {<a href="#fld-complex64.re">re</a> : Real32.real, <a href="#fld-complex64.im">im</a> : Real32.real}
  type 'a <a href="#type-ring_ops">ring_ops</a> = {
    <a href="#fld-ring_ops.zero">zero</a> : 'a,
    <a href="#fld-ring_ops.one">one</a> : 'a,
    <a href="#fld-ring_ops.add">add</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ops.sub">sub</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ops.mul">mul</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ops.neg">neg</a> : 'a -&gt; 'a,
    <a href="#fld-ring_ops.eq">eq</a> : 'a * 'a -&gt; bool,
    <a href="#fld-ring_ops.tostring">toString</a> : 'a -&gt; string
  }
  type 'a <a href="#type-field_ops">field_ops</a> = {
    <a href="#fld-field_ops.ring">ring</a> : 'a ring_ops,
    <a href="#fld-field_ops.div">div</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-field_ops.inv">inv</a> : 'a -&gt; 'a,
    <a href="#fld-field_ops.iszero">isZero</a> : 'a -&gt; bool,
    <a href="#fld-field_ops.abs">abs</a> : ('a -&gt; real) option
  }
  type 'a <a href="#type-ord_ops">ord_ops</a> = {
    <a href="#fld-ord_ops.compare">compare</a> : 'a * 'a -&gt; order,
    <a href="#fld-ord_ops.eq">eq</a> : 'a * 'a -&gt; bool,
    <a href="#fld-ord_ops.tostring">toString</a> : 'a -&gt; string
  }
  type 'a <a href="#type-custom_ops">custom_ops</a> = {
    <a href="#fld-custom_ops.name">name</a> : string,
    <a href="#fld-custom_ops.zero">zero</a> : 'a,
    <a href="#fld-custom_ops.exact">exact</a> : bool,
    <a href="#fld-custom_ops.ring">ring</a> : 'a ring_ops option,
    <a href="#fld-custom_ops.field">field</a> : 'a field_ops option,
    <a href="#fld-custom_ops.ord">ord</a> : 'a ord_ops option,
    <a href="#fld-custom_ops.tostring">toString</a> : 'a -&gt; string
  }
  datatype <a href="#type-dtype_id">dtype_id</a> =
      <a href="#con-f64">F64</a>
    | <a href="#con-f32">F32</a>
    | <a href="#con-f16">F16</a>
    | <a href="#con-bf16">BF16</a>
    | <a href="#con-c128">C128</a>
    | <a href="#con-c64">C64</a>
    | <a href="#con-i64">I64</a>
    | <a href="#con-i32">I32</a>
    | <a href="#con-i16">I16</a>
    | <a href="#con-i8">I8</a>
    | <a href="#con-u64">U64</a>
    | <a href="#con-u32">U32</a>
    | <a href="#con-u16">U16</a>
    | <a href="#con-u8">U8</a>
    | <a href="#con-bool">Bool</a>
    | <a href="#con-intinf">IntInf</a>
    | <a href="#con-rational">Rational</a>
    | <a href="#con-boxed">Boxed</a> of {<a href="#fld-boxed.id">id</a> : int, <a href="#fld-boxed.name">name</a> : string, <a href="#fld-boxed.exact">exact</a> : bool}
  type 'a <a href="#type-dtype">dtype</a>
  val <a href="#val-f64">f64</a> : real dtype
  val <a href="#val-f32">f32</a> : Real32.real dtype
  val <a href="#val-f16">f16</a> : Float16.t dtype
  val <a href="#val-bf16">bf16</a> : BFloat16.t dtype
  val <a href="#val-c128">c128</a> : complex128 dtype
  val <a href="#val-c64">c64</a> : complex64 dtype
  val <a href="#val-i64">i64</a> : Int64.int dtype
  val <a href="#val-i32">i32</a> : Int32.int dtype
  val <a href="#val-i16">i16</a> : Int16.int dtype
  val <a href="#val-i8">i8</a> : Int8.int dtype
  val <a href="#val-u64">u64</a> : Word64.word dtype
  val <a href="#val-u32">u32</a> : Word32.word dtype
  val <a href="#val-u16">u16</a> : Word16.word dtype
  val <a href="#val-u8">u8</a> : Word8.word dtype
  val <a href="#val-bool">bool</a> : bool dtype
  val <a href="#val-intinf">intInf</a> : IntInf.int dtype
  val <a href="#val-rational">rational</a> : Rational.t dtype
  val <a href="#val-boxed">boxed</a> : 'a custom_ops -&gt; 'a dtype
  val <a href="#val-ring">ring</a> : string * 'a ring_ops -&gt; 'a dtype
  val <a href="#val-field">field</a> : string * 'a field_ops -&gt; 'a dtype
  val <a href="#val-exactring">exactRing</a> : string * 'a ring_ops -&gt; 'a dtype
  val <a href="#val-exactfield">exactField</a> : string * 'a field_ops -&gt; 'a dtype
  val <a href="#val-id">id</a> : 'a dtype -&gt; dtype_id
  val <a href="#val-name">name</a> : 'a dtype -&gt; string
  val <a href="#val-idname">idName</a> : dtype_id -&gt; string
  val <a href="#val-itemsize">itemSize</a> : dtype_id -&gt; int option
  val <a href="#val-isfloat">isFloat</a> : dtype_id -&gt; bool
  val <a href="#val-iscomplex">isComplex</a> : dtype_id -&gt; bool
  val <a href="#val-issignedint">isSignedInt</a> : dtype_id -&gt; bool
  val <a href="#val-isunsignedint">isUnsignedInt</a> : dtype_id -&gt; bool
  val <a href="#val-isint">isInt</a> : dtype_id -&gt; bool
  val <a href="#val-isbool">isBool</a> : dtype_id -&gt; bool
  val <a href="#val-isexact">isExact</a> : dtype_id -&gt; bool
  val <a href="#val-isunboxed">isUnboxed</a> : dtype_id -&gt; bool
  val <a href="#val-ringops">ringOps</a> : 'a dtype -&gt; 'a ring_ops option
  val <a href="#val-fieldops">fieldOps</a> : 'a dtype -&gt; 'a field_ops option
  val <a href="#val-ordops">ordOps</a> : 'a dtype -&gt; 'a ord_ops option
  val <a href="#val-zeroof">zeroOf</a> : 'a dtype -&gt; 'a
  val <a href="#val-formatelem">formatElem</a> : 'a dtype -&gt; 'a -&gt; string
  val <a href="#val-promoteid">promoteId</a> : dtype_id * dtype_id -&gt; dtype_id option
  val <a href="#val-cansafecast">canSafeCast</a> : dtype_id * dtype_id -&gt; bool
end
</pre>

### <a name="str-float16"></a>`Float16`

Exact IEEE 754-2008 binary16 (1 sign, 5 exp, 10 frac) with RNE rounding.

#### <a name="type-float16.t"></a>`t`

```sml
eqtype t
```

Opaque 16-bit IEEE-754 binary16 scalar admitting bit-pattern equality.

#### <a name="val-float16.zero"></a>`zero`

```sml
val zero : t
```

Positive zero (`0x0000`).

#### <a name="val-float16.one"></a>`one`

```sml
val one : t
```

One (`1.0`, `0x3C00`).

#### <a name="val-float16.frombits"></a>`fromBits`

```sml
val fromBits : Word16.word -> t
```

`fromBits w` wraps raw IEEE-754 binary16 bits `w` as a [`Float16.t`](#type-float16.t).

#### <a name="val-float16.tobits"></a>`toBits`

```sml
val toBits : t -> Word16.word
```

`toBits x` returns the raw 16-bit IEEE-754 binary16 representation of `x`.

#### <a name="val-float16.fromreal"></a>`fromReal`

```sml
val fromReal : real -> t
```

`fromReal x` converts binary64 `x` directly to [`Float16.t`](#type-float16.t) in a single RNE step.

#### <a name="val-float16.toreal"></a>`toReal`

```sml
val toReal : t -> real
```

`toReal x` widens [`Float16.t`](#type-float16.t) `x` losslessly to binary64 [`real`](../../basis/sig/REAL.md#val-fromint).

#### <a name="val-float16.fromreal32"></a>`fromReal32`

```sml
val fromReal32 : Real32.real -> t
```

`fromReal32 x` converts binary32 `x` directly to [`Float16.t`](#type-float16.t) in a single RNE step.

#### <a name="val-float16.toreal32"></a>`toReal32`

```sml
val toReal32 : t -> Real32.real
```

`toReal32 x` widens [`Float16.t`](#type-float16.t) `x` losslessly to [`Real32.real`](../../basis/sig/REAL.md#type-real).

#### <a name="val-float16.isnan"></a>`isNan`

```sml
val isNan : t -> bool
```

`isNan x` returns `true` iff `x` is an IEEE-754 binary16 NaN.

#### <a name="val-float16.isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite x` returns `true` iff `x` is neither infinite nor NaN.

#### <a name="val-float16.tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString x` formats `x` as a decimal or non-finite string.

### <a name="str-bfloat16"></a>`BFloat16`

Brain floating point 16 (1 sign, 8 exp, 7 frac) with single-step RNE rounding.

#### <a name="type-bfloat16.t"></a>`t`

```sml
eqtype t
```

Opaque 16-bit bfloat16 scalar admitting bit-pattern equality.

#### <a name="val-bfloat16.zero"></a>`zero`

```sml
val zero : t
```

Positive zero (`0x0000`).

#### <a name="val-bfloat16.one"></a>`one`

```sml
val one : t
```

One (`1.0`, `0x3F80`).

#### <a name="val-bfloat16.frombits"></a>`fromBits`

```sml
val fromBits : Word16.word -> t
```

`fromBits w` wraps raw 16-bit bfloat16 bits `w` as a [`BFloat16.t`](#type-bfloat16.t).

#### <a name="val-bfloat16.tobits"></a>`toBits`

```sml
val toBits : t -> Word16.word
```

`toBits x` returns the raw 16-bit bfloat16 representation of `x`.

#### <a name="val-bfloat16.fromreal"></a>`fromReal`

```sml
val fromReal : real -> t
```

`fromReal x` converts binary64 `x` directly to [`BFloat16.t`](#type-bfloat16.t) in a single RNE step.

#### <a name="val-bfloat16.toreal"></a>`toReal`

```sml
val toReal : t -> real
```

`toReal x` widens [`BFloat16.t`](#type-bfloat16.t) `x` losslessly to binary64 [`real`](../../basis/sig/REAL.md#val-fromint).

#### <a name="val-bfloat16.fromreal32"></a>`fromReal32`

```sml
val fromReal32 : Real32.real -> t
```

`fromReal32 x` converts binary32 `x` to [`BFloat16.t`](#type-bfloat16.t) with RNE rounding.

#### <a name="val-bfloat16.toreal32"></a>`toReal32`

```sml
val toReal32 : t -> Real32.real
```

`toReal32 x` widens [`BFloat16.t`](#type-bfloat16.t) `x` losslessly to [`Real32.real`](../../basis/sig/REAL.md#type-real).

#### <a name="val-bfloat16.isnan"></a>`isNan`

```sml
val isNan : t -> bool
```

`isNan x` returns `true` iff `x` is a bfloat16 NaN.

#### <a name="val-bfloat16.isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite x` returns `true` iff `x` is neither infinite nor NaN.

#### <a name="val-bfloat16.tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString x` formats `x` as a decimal or non-finite string.

### <a name="type-complex128"></a>`complex128`

```sml
type complex128 = {re : real, im : real}
```

Double-precision complex scalar, definitionally identical to Complex.t in `lib/math`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complex128.re"></a>`re` | `real` |  |
| <a name="fld-complex128.im"></a>`im` | `real` |  |

### <a name="type-complex64"></a>`complex64`

```sml
type complex64 = {re : Real32.real, im : Real32.real}
```

Single-precision complex scalar (`2 x Real32.real`, matching BLAS `c*`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complex64.re"></a>`re` | `Real32.real` |  |
| <a name="fld-complex64.im"></a>`im` | `Real32.real` |  |

### <a name="type-ring_ops"></a>`ring_ops`

```sml
type 'a ring_ops = {
  zero : 'a,
  one : 'a,
  add : 'a * 'a -> 'a,
  sub : 'a * 'a -> 'a,
  mul : 'a * 'a -> 'a,
  neg : 'a -> 'a,
  eq : 'a * 'a -> bool,
  toString : 'a -> string
}
```

Commutative or non-commutative ring operations dictionary for open boxed dtypes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_ops.zero"></a>`zero` | `'a` |  |
| <a name="fld-ring_ops.one"></a>`one` | `'a` |  |
| <a name="fld-ring_ops.add"></a>`add` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ops.sub"></a>`sub` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ops.mul"></a>`mul` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ops.neg"></a>`neg` | `'a -> 'a` |  |
| <a name="fld-ring_ops.eq"></a>`eq` | `'a * 'a -> bool` |  |
| <a name="fld-ring_ops.tostring"></a>`toString` | `'a -> string` |  |

### <a name="type-field_ops"></a>`field_ops`

```sml
type 'a field_ops = {
  ring : 'a ring_ops,
  div : 'a * 'a -> 'a,
  inv : 'a -> 'a,
  isZero : 'a -> bool,
  abs : ('a -> real) option
}
```

Field operations dictionary extending `'a ring_ops` for exact/boxed division and norms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field_ops.ring"></a>`ring` | `'a ring_ops` |  |
| <a name="fld-field_ops.div"></a>`div` | `'a * 'a -> 'a` |  |
| <a name="fld-field_ops.inv"></a>`inv` | `'a -> 'a` |  |
| <a name="fld-field_ops.iszero"></a>`isZero` | `'a -> bool` |  |
| <a name="fld-field_ops.abs"></a>`abs` | `('a -> real) option` |  |

### <a name="type-ord_ops"></a>`ord_ops`

```sml
type 'a ord_ops = {
  compare : 'a * 'a -> order,
  eq : 'a * 'a -> bool,
  toString : 'a -> string
}
```

Total ordering operations dictionary for sorting, `min`, and `max` on boxed dtypes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ord_ops.compare"></a>`compare` | `'a * 'a -> order` |  |
| <a name="fld-ord_ops.eq"></a>`eq` | `'a * 'a -> bool` |  |
| <a name="fld-ord_ops.tostring"></a>`toString` | `'a -> string` |  |

### <a name="type-custom_ops"></a>`custom_ops`

```sml
type 'a custom_ops = {
  name : string,
  zero : 'a,
  exact : bool,
  ring : 'a ring_ops option,
  field : 'a field_ops option,
  ord : 'a ord_ops option,
  toString : 'a -> string
}
```

Descriptor record for constructing a custom boxed dtype witness via [`boxed`](#val-boxed).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-custom_ops.name"></a>`name` | `string` |  |
| <a name="fld-custom_ops.zero"></a>`zero` | `'a` |  |
| <a name="fld-custom_ops.exact"></a>`exact` | `bool` |  |
| <a name="fld-custom_ops.ring"></a>`ring` | `'a ring_ops option` |  |
| <a name="fld-custom_ops.field"></a>`field` | `'a field_ops option` |  |
| <a name="fld-custom_ops.ord"></a>`ord` | `'a ord_ops option` |  |
| <a name="fld-custom_ops.tostring"></a>`toString` | `'a -> string` |  |

### <a name="type-dtype_id"></a>`dtype_id`

```sml
datatype dtype_id =
    F64
  | F32
  | F16
  | BF16
  | C128
  | C64
  | I64
  | I32
  | I16
  | I8
  | U64
  | U32
  | U16
  | U8
  | Bool
  | IntInf
  | Rational
  | Boxed of {id : int, name : string, exact : bool}
```

Canonical runtime dtype identifier; custom boxed dtypes carry generative prism IDs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-f64"></a>`F64` |  | 64-bit IEEE binary64 `real`. |
| <a name="con-f32"></a>`F32` |  | 32-bit IEEE binary32 `Real32.real`. |
| <a name="con-f16"></a>`F16` |  | 16-bit IEEE binary16 [`Float16.t`](#type-float16.t). |
| <a name="con-bf16"></a>`BF16` |  | 16-bit brain float [`BFloat16.t`](#type-bfloat16.t). |
| <a name="con-c128"></a>`C128` |  | 128-bit double-precision complex [`complex128`](#type-complex128). |
| <a name="con-c64"></a>`C64` |  | 64-bit single-precision complex [`complex64`](#type-complex64). |
| <a name="con-i64"></a>`I64` |  | 64-bit signed integer `Int64.int`. |
| <a name="con-i32"></a>`I32` |  | 32-bit signed integer `Int32.int`. |
| <a name="con-i16"></a>`I16` |  | 16-bit signed integer `Int16.int`. |
| <a name="con-i8"></a>`I8` |  | 8-bit signed integer `Int8.int`. |
| <a name="con-u64"></a>`U64` |  | 64-bit unsigned word `Word64.word`. |
| <a name="con-u32"></a>`U32` |  | 32-bit unsigned word `Word32.word`. |
| <a name="con-u16"></a>`U16` |  | 16-bit unsigned word `Word16.word`. |
| <a name="con-u8"></a>`U8` |  | 8-bit unsigned byte `Word8.word`. |
| <a name="con-bool"></a>`Bool` |  | Boolean mask stored as 1 byte per element. |
| <a name="con-intinf"></a>`IntInf` |  | Arbitrary-precision integer `IntInf.int`. |
| <a name="con-rational"></a>`Rational` |  | Canonical exact rational `Rational.t`. |
| <a name="con-boxed"></a>`Boxed` | `{id : int, name : string, exact : bool}` | Open boxed type with generative prism ID and exactness flag. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-boxed.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-boxed.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-boxed.exact"></a>`exact` | `bool` |  |

### <a name="type-dtype"></a>`dtype`

```sml
type 'a dtype
```

Typed element witness linking static SML type `'a` to unboxed or boxed storage.

## Built-In Hardware &amp; Exact Witnesses

### <a name="val-f64"></a>`f64`

```sml
val f64 : real dtype
```

Witness for 64-bit IEEE binary64 [`real`](../../basis/sig/REAL.md#val-fromint) backed by [`RealVector`](../../basis/str/RealVector.md)/[`RealArray`](../../basis/str/RealArray.md).

### <a name="val-f32"></a>`f32`

```sml
val f32 : Real32.real dtype
```

Witness for 32-bit IEEE binary32 [`Real32.real`](../../basis/sig/REAL.md#type-real) packed in little-endian bytes.

### <a name="val-f16"></a>`f16`

```sml
val f16 : Float16.t dtype
```

Witness for 16-bit IEEE binary16 [`Float16.t`](#type-float16.t) packed in little-endian bytes.

### <a name="val-bf16"></a>`bf16`

```sml
val bf16 : BFloat16.t dtype
```

Witness for 16-bit bfloat16 [`BFloat16.t`](#type-bfloat16.t) packed in little-endian bytes.

### <a name="val-c128"></a>`c128`

```sml
val c128 : complex128 dtype
```

Witness for 128-bit complex [`complex128`](#type-complex128) stored as interleaved [`RealVector`](../../basis/str/RealVector.md)/[`RealArray`](../../basis/str/RealArray.md) pairs.

### <a name="val-c64"></a>`c64`

```sml
val c64 : complex64 dtype
```

Witness for 64-bit complex [`complex64`](#type-complex64) stored as interleaved little-endian binary32 pairs.

### <a name="val-i64"></a>`i64`

```sml
val i64 : Int64.int dtype
```

Witness for 64-bit signed integer [`Int64.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-i32"></a>`i32`

```sml
val i32 : Int32.int dtype
```

Witness for 32-bit signed integer [`Int32.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-i16"></a>`i16`

```sml
val i16 : Int16.int dtype
```

Witness for 16-bit signed integer [`Int16.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-i8"></a>`i8`

```sml
val i8 : Int8.int dtype
```

Witness for 8-bit signed integer [`Int8.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-u64"></a>`u64`

```sml
val u64 : Word64.word dtype
```

Witness for 64-bit unsigned word [`Word64.word`](../../basis/sig/WORD.md#type-word).

### <a name="val-u32"></a>`u32`

```sml
val u32 : Word32.word dtype
```

Witness for 32-bit unsigned word [`Word32.word`](../../basis/sig/WORD.md#type-word).

### <a name="val-u16"></a>`u16`

```sml
val u16 : Word16.word dtype
```

Witness for 16-bit unsigned word [`Word16.word`](../../basis/sig/WORD.md#type-word).

### <a name="val-u8"></a>`u8`

```sml
val u8 : Word8.word dtype
```

Witness for 8-bit unsigned byte [`Word8.word`](../../basis/sig/WORD.md#type-word).

### <a name="val-bool"></a>`bool`

```sml
val bool : bool dtype
```

Witness for [`bool`](#val-bool) stored as 1 byte per element (`0w0`/`0w1`) for O(1) strided views.

### <a name="val-intinf"></a>`intInf`

```sml
val intInf : IntInf.int dtype
```

Witness for exact arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) stored in boxed vectors.

### <a name="val-rational"></a>`rational`

```sml
val rational : Rational.t dtype
```

Witness for exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) stored in boxed vectors.

## Open Boxed / Algebraic Witnesses (Generative Prism IDs)

### <a name="val-boxed"></a>`boxed`

```sml
val boxed : 'a custom_ops -> 'a dtype
```

`boxed ops` creates a generative open boxed witness with custom traits `ops`.

### <a name="val-ring"></a>`ring`

```sml
val ring : string * 'a ring_ops -> 'a dtype
```

`ring (name, ops)` creates a generative non-exact ring-equipped boxed witness named `name`.

### <a name="val-field"></a>`field`

```sml
val field : string * 'a field_ops -> 'a dtype
```

`field (name, ops)` creates a generative non-exact field-equipped boxed witness named `name`.

### <a name="val-exactring"></a>`exactRing`

```sml
val exactRing : string * 'a ring_ops -> 'a dtype
```

`exactRing (name, ops)` creates a generative exact algebraic ring-equipped boxed witness named `name`.

### <a name="val-exactfield"></a>`exactField`

```sml
val exactField : string * 'a field_ops -> 'a dtype
```

`exactField (name, ops)` creates a generative exact algebraic field-equipped boxed witness named `name`.

## Metadata, Queries &amp; NEP-50 Promotion

### <a name="val-id"></a>`id`

```sml
val id : 'a dtype -> dtype_id
```

`id dt` returns the [`dtype_id`](#type-dtype_id) of witness `dt`.

### <a name="val-name"></a>`name`

```sml
val name : 'a dtype -> string
```

`name dt` returns the human-readable dtype name of witness `dt`.

### <a name="val-idname"></a>`idName`

```sml
val idName : dtype_id -> string
```

`idName d` returns the canonical string name of runtime identifier `d`.

### <a name="val-itemsize"></a>`itemSize`

```sml
val itemSize : dtype_id -> int option
```

`itemSize d` returns `SOME bytes` for unboxed hardware dtypes or `NONE` for boxed dtypes.

### <a name="val-isfloat"></a>`isFloat`

```sml
val isFloat : dtype_id -> bool
```

`isFloat d` returns `true` iff `d` is a real floating-point dtype ([`F64`](#con-f64), [`F32`](#con-f32), [`F16`](#con-f16), [`BF16`](#con-bf16)).

### <a name="val-iscomplex"></a>`isComplex`

```sml
val isComplex : dtype_id -> bool
```

`isComplex d` returns `true` iff `d` is a complex floating-point dtype ([`C128`](#con-c128), [`C64`](#con-c64)).

### <a name="val-issignedint"></a>`isSignedInt`

```sml
val isSignedInt : dtype_id -> bool
```

`isSignedInt d` returns `true` iff `d` is a signed integer dtype ([`I8`](#con-i8)..[`I64`](#con-i64) or [`IntInf`](#con-intinf)).

### <a name="val-isunsignedint"></a>`isUnsignedInt`

```sml
val isUnsignedInt : dtype_id -> bool
```

`isUnsignedInt d` returns `true` iff `d` is an unsigned integer dtype ([`U8`](#con-u8)..[`U64`](#con-u64)).

### <a name="val-isint"></a>`isInt`

```sml
val isInt : dtype_id -> bool
```

`isInt d` returns `true` iff `d` is any signed or unsigned integer dtype.

### <a name="val-isbool"></a>`isBool`

```sml
val isBool : dtype_id -> bool
```

`isBool d` returns `true` iff `d` is [`Bool`](#con-bool).

### <a name="val-isexact"></a>`isExact`

```sml
val isExact : dtype_id -> bool
```

`isExact d` returns `true` iff `d` is [`IntInf`](#con-intinf), [`Rational`](#con-rational), or a [`Boxed`](#con-boxed) witness with `exact = true`.

### <a name="val-isunboxed"></a>`isUnboxed`

```sml
val isUnboxed : dtype_id -> bool
```

`isUnboxed d` returns `true` iff `d` uses unboxed [`RealVector`](../../basis/str/RealVector.md) or [`Word8Vector`](../../basis/str/Word8Vector.md) storage.

### <a name="val-ringops"></a>`ringOps`

```sml
val ringOps : 'a dtype -> 'a ring_ops option
```

`ringOps dt` returns `SOME ops` if `dt` supports ring arithmetic, else `NONE`.

### <a name="val-fieldops"></a>`fieldOps`

```sml
val fieldOps : 'a dtype -> 'a field_ops option
```

`fieldOps dt` returns `SOME ops` if `dt` supports field division, else `NONE`.

### <a name="val-ordops"></a>`ordOps`

```sml
val ordOps : 'a dtype -> 'a ord_ops option
```

`ordOps dt` returns `SOME ops` if `dt` supports total ordering, else `NONE`.

### <a name="val-zeroof"></a>`zeroOf`

```sml
val zeroOf : 'a dtype -> 'a
```

`zeroOf dt` returns the zero (or default) element value of `dt`.

### <a name="val-formatelem"></a>`formatElem`

```sml
val formatElem : 'a dtype -> 'a -> string
```

`formatElem dt x` formats element `x` using `dt`'s formatter.

### <a name="val-promoteid"></a>`promoteId`

```sml
val promoteId : dtype_id * dtype_id -> dtype_id option
```

`promoteId (a, b)` computes the NEP-50 common dtype for `a` and `b`, or `NONE` if incompatible.

### <a name="val-cansafecast"></a>`canSafeCast`

```sml
val canSafeCast : dtype_id * dtype_id -> bool
```

`canSafeCast (src, dst)` returns `true` iff values of `src` embed losslessly into `dst`.

---

<sub>Generated by runedoc from lib/tensor/tensor\_dtype\_sig.sml; do not edit.</sub>
