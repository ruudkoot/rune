# signature DYN_TENSOR

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **DYN_TENSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/tensor/dyn\_tensor\_sig.sml](../../../../lib/tensor/dyn_tensor_sig.sml) |

## Synopsis

```sml
signature DYN_TENSOR
structure DynTensor :> DYN_TENSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DynTensor`](../str/DynTensor.md) | Dynamically-typed existential tensor wrapper with NEP-50 dtype promotion, for `.npy`/`.npz`/`.safetensors` codecs and heterogeneous pipelines. | [lib/tensor/dyn\_tensor.sml](../../../../lib/tensor/dyn_tensor.sml) |

Dynamically-typed existential tensor wrapper with NEP-50 dtype promotion,
for `.npy`/`.npz`/`.safetensors` codecs and heterogeneous pipelines.

**Equivalents** NumPy heterogeneous `ndarray` (`dtype`); PyTorch
type-erased `at::Tensor`; ONNX Runtime `OrtValue`.

## Interface

<pre>
signature DYN_TENSOR =
sig
  type <a href="#type-boxed_dyn">boxed_dyn</a>
  datatype <a href="#type-t">t</a> =
      <a href="#con-f64">F64</a> of Tensor.f64
    | <a href="#con-f32">F32</a> of Tensor.f32
    | <a href="#con-f16">F16</a> of Tensor.f16
    | <a href="#con-bf16">BF16</a> of Tensor.bf16
    | <a href="#con-c128">C128</a> of Tensor.c128
    | <a href="#con-c64">C64</a> of Tensor.c64
    | <a href="#con-i64">I64</a> of Tensor.i64
    | <a href="#con-i32">I32</a> of Tensor.i32
    | <a href="#con-i16">I16</a> of Int16.int Tensor.t
    | <a href="#con-i8">I8</a> of Int8.int Tensor.t
    | <a href="#con-u64">U64</a> of Word64.word Tensor.t
    | <a href="#con-u32">U32</a> of Word32.word Tensor.t
    | <a href="#con-u16">U16</a> of Word16.word Tensor.t
    | <a href="#con-u8">U8</a> of Tensor.u8
    | <a href="#con-bool">Bool</a> of Tensor.mask
    | <a href="#con-intinf">IntInf</a> of Tensor.z_t
    | <a href="#con-rational">Rational</a> of Tensor.q_t
    | <a href="#con-boxed">Boxed</a> of boxed_dyn
  val <a href="#val-pack">pack</a> : 'a Tensor.t -&gt; t
  val <a href="#val-unpack">unpack</a> : 'a TensorDtype.dtype -&gt; t -&gt; 'a Tensor.t option
  val <a href="#val-unpackexn">unpackExn</a> : 'a TensorDtype.dtype -&gt; t -&gt; 'a Tensor.t
  val <a href="#val-dtypeid">dtypeId</a> : t -&gt; TensorDtype.dtype_id
  val <a href="#val-shape">shape</a> : t -&gt; int list
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-size">size</a> : t -&gt; int
  val <a href="#val-cast">cast</a> : TensorDtype.dtype_id -&gt; t -&gt; t
  val <a href="#val-promotepair">promotePair</a> : t * t -&gt; t * t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-div">div</a> : t * t -&gt; t
  val <a href="#val-matmul">matmul</a> : t * t -&gt; t
  val <a href="#val-reshape">reshape</a> : t * int list -&gt; t
  val <a href="#val-transpose">transpose</a> : t -&gt; t
  val <a href="#val-slice">slice</a> : t * Tensor.slice_item list -&gt; t
  val <a href="#val-contiguous">contiguous</a> : t -&gt; t
end
</pre>

### <a name="type-boxed_dyn"></a>`boxed_dyn`

```sml
type boxed_dyn
```

Opaque existential payload for user-defined [`TensorDtype.Boxed`](../sig/TENSOR_DTYPE.md#con-boxed) tensors.

### <a name="type-t"></a>`t`

```sml
datatype t =
    F64 of Tensor.f64
  | F32 of Tensor.f32
  | F16 of Tensor.f16
  | BF16 of Tensor.bf16
  | C128 of Tensor.c128
  | C64 of Tensor.c64
  | I64 of Tensor.i64
  | I32 of Tensor.i32
  | I16 of Int16.int Tensor.t
  | I8 of Int8.int Tensor.t
  | U64 of Word64.word Tensor.t
  | U32 of Word32.word Tensor.t
  | U16 of Word16.word Tensor.t
  | U8 of Tensor.u8
  | Bool of Tensor.mask
  | IntInf of Tensor.z_t
  | Rational of Tensor.q_t
  | Boxed of boxed_dyn
```

Existentially tagged tensor covering all 17 built-in dtypes and open boxed dtypes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-f64"></a>`F64` | `Tensor.f64` | 64-bit IEEE binary64 tensor. |
| <a name="con-f32"></a>`F32` | `Tensor.f32` | 32-bit IEEE binary32 tensor. |
| <a name="con-f16"></a>`F16` | `Tensor.f16` | 16-bit IEEE binary16 tensor. |
| <a name="con-bf16"></a>`BF16` | `Tensor.bf16` | 16-bit bfloat16 tensor. |
| <a name="con-c128"></a>`C128` | `Tensor.c128` | 128-bit double-precision complex tensor. |
| <a name="con-c64"></a>`C64` | `Tensor.c64` | 64-bit single-precision complex tensor. |
| <a name="con-i64"></a>`I64` | `Tensor.i64` | 64-bit signed integer tensor. |
| <a name="con-i32"></a>`I32` | `Tensor.i32` | 32-bit signed integer tensor. |
| <a name="con-i16"></a>`I16` | `Int16.int Tensor.t` | 16-bit signed integer tensor. |
| <a name="con-i8"></a>`I8` | `Int8.int Tensor.t` | 8-bit signed integer tensor. |
| <a name="con-u64"></a>`U64` | `Word64.word Tensor.t` | 64-bit unsigned integer tensor. |
| <a name="con-u32"></a>`U32` | `Word32.word Tensor.t` | 32-bit unsigned integer tensor. |
| <a name="con-u16"></a>`U16` | `Word16.word Tensor.t` | 16-bit unsigned integer tensor. |
| <a name="con-u8"></a>`U8` | `Tensor.u8` | 8-bit unsigned byte tensor. |
| <a name="con-bool"></a>`Bool` | `Tensor.mask` | Boolean mask tensor. |
| <a name="con-intinf"></a>`IntInf` | `Tensor.z_t` | Exact arbitrary-precision `IntInf.int` tensor. |
| <a name="con-rational"></a>`Rational` | `Tensor.q_t` | Canonical exact `Rational.t` tensor. |
| <a name="con-boxed"></a>`Boxed` | `boxed_dyn` | Open custom boxed tensor. |

### <a name="val-pack"></a>`pack`

```sml
val pack : 'a Tensor.t -> t
```

`pack x` wraps statically-typed tensor `x` into a [`DynTensor.t`](#type-t).

### <a name="val-unpack"></a>`unpack`

```sml
val unpack : 'a TensorDtype.dtype -> t -> 'a Tensor.t option
```

`unpack dt x` extracts `SOME typed` when `x`'s dtype matches `dt`, else `NONE`.

### <a name="val-unpackexn"></a>`unpackExn`

```sml
val unpackExn : 'a TensorDtype.dtype -> t -> 'a Tensor.t
```

`unpackExn dt x` extracts the statically-typed tensor matching `dt`, raising [`TensorError`](../str/TensorError.md) on mismatch.

### <a name="val-dtypeid"></a>`dtypeId`

```sml
val dtypeId : t -> TensorDtype.dtype_id
```

`dtypeId x` returns the runtime [`TensorDtype.dtype_id`](../sig/TENSOR_DTYPE.md#type-dtype_id) of `x`.

### <a name="val-shape"></a>`shape`

```sml
val shape : t -> int list
```

`shape x` returns the dimension sizes of `x`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank x` returns the number of dimensions of `x`.

### <a name="val-size"></a>`size`

```sml
val size : t -> int
```

`size x` returns the total element count of `x`.

### <a name="val-cast"></a>`cast`

```sml
val cast : TensorDtype.dtype_id -> t -> t
```

`cast dtId x` converts `x` to target runtime dtype `dtId`.

### <a name="val-promotepair"></a>`promotePair`

```sml
val promotePair : t * t -> t * t
```

`promotePair (a, b)` casts `a` and `b` to their NEP-50 common dtype.

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` promotes `a` and `b` via NEP-50 and adds elementwise with broadcasting.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` promotes `a` and `b` via NEP-50 and subtracts elementwise with broadcasting.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` promotes `a` and `b` via NEP-50 and multiplies elementwise with broadcasting.

### <a name="val-div"></a>`div`

```sml
val div : t * t -> t
```

`a div b` promotes `a` and `b` via NEP-50 and divides elementwise with broadcasting.

### <a name="val-matmul"></a>`matmul`

```sml
val matmul : t * t -> t
```

`matmul (a, b)` promotes `a` and `b` via NEP-50 and performs NumPy matrix multiplication.

### <a name="val-reshape"></a>`reshape`

```sml
val reshape : t * int list -> t
```

`reshape (x, shape)` reshapes `x`, zero-copy when layout permits.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : t -> t
```

`transpose x` reverses all axes of `x` in O(1) zero-copy.

### <a name="val-slice"></a>`slice`

```sml
val slice : t * Tensor.slice_item list -> t
```

`slice (x, items)` returns an O(1) zero-copy strided slice of `x`.

### <a name="val-contiguous"></a>`contiguous`

```sml
val contiguous : t -> t
```

`contiguous x` ensures `x` is compact C-contiguous.

---

<sub>Generated by runedoc from lib/tensor/dyn\_tensor\_sig.sml; do not edit.</sub>
