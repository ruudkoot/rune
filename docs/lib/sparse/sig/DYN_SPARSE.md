# signature DYN_SPARSE

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **DYN_SPARSE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/sparse/dyn\_sparse\_sig.sml](../../../../lib/sparse/dyn_sparse_sig.sml) |

## Synopsis

```sml
signature DYN_SPARSE
structure DynSparse :> DYN_SPARSE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DynSparse`](../str/DynSparse.md) | Dynamically-typed existential 2-D sparse matrix wrapper with NEP-50 dtype promotion for heterogeneous scientific I/O and pipelines. | [lib/sparse/dyn\_sparse.sml](../../../../lib/sparse/dyn_sparse.sml) |

Dynamically-typed existential 2-D sparse matrix wrapper with NEP-50 dtype
promotion for heterogeneous scientific I/O and pipelines.

**Equivalents** SciPy `scipy.sparse.sparray`; [`DynTensor`](../../tensor/str/DynTensor.md).

## Interface

<pre>
signature DYN_SPARSE =
sig
  type <a href="#type-boxed_dyn">boxed_dyn</a>
  datatype <a href="#type-t">t</a> =
      <a href="#con-f64">F64</a> of SparseMat.f64
    | <a href="#con-f32">F32</a> of SparseMat.f32
    | <a href="#con-f16">F16</a> of TensorDtype.Float16.t SparseMat.t
    | <a href="#con-bf16">BF16</a> of TensorDtype.BFloat16.t SparseMat.t
    | <a href="#con-c128">C128</a> of SparseMat.c128
    | <a href="#con-c64">C64</a> of SparseMat.c64
    | <a href="#con-i64">I64</a> of SparseMat.i64
    | <a href="#con-i32">I32</a> of Int32.int SparseMat.t
    | <a href="#con-i16">I16</a> of Int16.int SparseMat.t
    | <a href="#con-i8">I8</a> of Int8.int SparseMat.t
    | <a href="#con-u64">U64</a> of Word64.word SparseMat.t
    | <a href="#con-u32">U32</a> of Word32.word SparseMat.t
    | <a href="#con-u16">U16</a> of Word16.word SparseMat.t
    | <a href="#con-u8">U8</a> of Word8.word SparseMat.t
    | <a href="#con-bool">Bool</a> of SparseMat.bool_t
    | <a href="#con-intinf">IntInf</a> of SparseMat.z_t
    | <a href="#con-rational">Rational</a> of SparseMat.q_t
    | <a href="#con-boxed">Boxed</a> of boxed_dyn
  val <a href="#val-pack">pack</a> : 'a SparseMat.t -&gt; t
  val <a href="#val-unpack">unpack</a> : 'a TensorDtype.dtype -&gt; t -&gt; 'a SparseMat.t option
  val <a href="#val-unpackexn">unpackExn</a> : 'a TensorDtype.dtype -&gt; t -&gt; 'a SparseMat.t
  val <a href="#val-dtypeid">dtypeId</a> : t -&gt; TensorDtype.dtype_id
  val <a href="#val-shape">shape</a> : t -&gt; int * int
  val <a href="#val-rows">rows</a> : t -&gt; int
  val <a href="#val-cols">cols</a> : t -&gt; int
  val <a href="#val-nnz">nnz</a> : t -&gt; int
  val <a href="#val-format">format</a> : t -&gt; SparseMat.format
  val <a href="#val-cast">cast</a> : TensorDtype.dtype_id -&gt; t -&gt; t
  val <a href="#val-promotepair">promotePair</a> : t * t -&gt; t * t
  val <a href="#val-tocsr">toCsr</a> : t -&gt; t
  val <a href="#val-tocsc">toCsc</a> : t -&gt; t
  val <a href="#val-tocoo">toCoo</a> : t -&gt; t
  val <a href="#val-tobsr">toBsr</a> : int * int -&gt; t -&gt; t
  val <a href="#val-tobsc">toBsc</a> : int * int -&gt; t -&gt; t
  val <a href="#val-todia">toDia</a> : t -&gt; t
  val <a href="#val-eliminatezeros">eliminateZeros</a> : t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-matmul">matMul</a> : t * t -&gt; t
  val <a href="#val-matvec">matVec</a> : t * DynTensor.t -&gt; DynTensor.t
end
</pre>

### <a name="type-boxed_dyn"></a>`boxed_dyn`

```sml
type boxed_dyn
```

Opaque existential payload for user-defined [`TensorDtype.Boxed`](../../tensor/sig/TENSOR_DTYPE.md#con-boxed) sparse matrices.

### <a name="type-t"></a>`t`

```sml
datatype t =
    F64 of SparseMat.f64
  | F32 of SparseMat.f32
  | F16 of TensorDtype.Float16.t SparseMat.t
  | BF16 of TensorDtype.BFloat16.t SparseMat.t
  | C128 of SparseMat.c128
  | C64 of SparseMat.c64
  | I64 of SparseMat.i64
  | I32 of Int32.int SparseMat.t
  | I16 of Int16.int SparseMat.t
  | I8 of Int8.int SparseMat.t
  | U64 of Word64.word SparseMat.t
  | U32 of Word32.word SparseMat.t
  | U16 of Word16.word SparseMat.t
  | U8 of Word8.word SparseMat.t
  | Bool of SparseMat.bool_t
  | IntInf of SparseMat.z_t
  | Rational of SparseMat.q_t
  | Boxed of boxed_dyn
```

Existentially tagged 2-D sparse matrix covering all 17 built-in dtypes and open boxed dtypes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-f64"></a>`F64` | `SparseMat.f64` | 64-bit IEEE binary64 sparse matrix. |
| <a name="con-f32"></a>`F32` | `SparseMat.f32` | 32-bit IEEE binary32 sparse matrix. |
| <a name="con-f16"></a>`F16` | `TensorDtype.Float16.t SparseMat.t` | 16-bit IEEE binary16 sparse matrix. |
| <a name="con-bf16"></a>`BF16` | `TensorDtype.BFloat16.t SparseMat.t` | 16-bit bfloat16 sparse matrix. |
| <a name="con-c128"></a>`C128` | `SparseMat.c128` | 128-bit double-precision complex sparse matrix. |
| <a name="con-c64"></a>`C64` | `SparseMat.c64` | 64-bit single-precision complex sparse matrix. |
| <a name="con-i64"></a>`I64` | `SparseMat.i64` | 64-bit signed integer sparse matrix. |
| <a name="con-i32"></a>`I32` | `Int32.int SparseMat.t` | 32-bit signed integer sparse matrix. |
| <a name="con-i16"></a>`I16` | `Int16.int SparseMat.t` | 16-bit signed integer sparse matrix. |
| <a name="con-i8"></a>`I8` | `Int8.int SparseMat.t` | 8-bit signed integer sparse matrix. |
| <a name="con-u64"></a>`U64` | `Word64.word SparseMat.t` | 64-bit unsigned integer sparse matrix. |
| <a name="con-u32"></a>`U32` | `Word32.word SparseMat.t` | 32-bit unsigned integer sparse matrix. |
| <a name="con-u16"></a>`U16` | `Word16.word SparseMat.t` | 16-bit unsigned integer sparse matrix. |
| <a name="con-u8"></a>`U8` | `Word8.word SparseMat.t` | 8-bit unsigned byte sparse matrix. |
| <a name="con-bool"></a>`Bool` | `SparseMat.bool_t` | Boolean pattern sparse matrix. |
| <a name="con-intinf"></a>`IntInf` | `SparseMat.z_t` | Exact arbitrary-precision `IntInf.int` sparse matrix. |
| <a name="con-rational"></a>`Rational` | `SparseMat.q_t` | Canonical exact `Rational.t` sparse matrix. |
| <a name="con-boxed"></a>`Boxed` | `boxed_dyn` | Open custom boxed sparse matrix. |

### <a name="val-pack"></a>`pack`

```sml
val pack : 'a SparseMat.t -> t
```

`pack a` wraps statically-typed sparse matrix `a` into a [`DynSparse.t`](#type-t).

### <a name="val-unpack"></a>`unpack`

```sml
val unpack : 'a TensorDtype.dtype -> t -> 'a SparseMat.t option
```

`unpack dt d` extracts `SOME typed` when `d`'s dtype matches `dt`, else `NONE`.

### <a name="val-unpackexn"></a>`unpackExn`

```sml
val unpackExn : 'a TensorDtype.dtype -> t -> 'a SparseMat.t
```

`unpackExn dt d` extracts the statically-typed sparse matrix matching `dt`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`) on dtype mismatch.

### <a name="val-dtypeid"></a>`dtypeId`

```sml
val dtypeId : t -> TensorDtype.dtype_id
```

`dtypeId d` returns the runtime [`TensorDtype.dtype_id`](../../tensor/sig/TENSOR_DTYPE.md#type-dtype_id) of `d`.

### <a name="val-shape"></a>`shape`

```sml
val shape : t -> int * int
```

`shape d` returns `(rows d, cols d)`.

### <a name="val-rows"></a>`rows`

```sml
val rows : t -> int
```

`rows d` returns the number of rows of `d`.

### <a name="val-cols"></a>`cols`

```sml
val cols : t -> int
```

`cols d` returns the number of columns of `d`.

### <a name="val-nnz"></a>`nnz`

```sml
val nnz : t -> int
```

`nnz d` returns the number of stored entries in `d`.

### <a name="val-format"></a>`format`

```sml
val format : t -> SparseMat.format
```

`format d` returns the current [`SparseMat.format`](../sig/SPARSE_MAT.md#val-format) of `d`.

### <a name="val-cast"></a>`cast`

```sml
val cast : TensorDtype.dtype_id -> t -> t
```

`cast dtId d` converts `d` to target runtime dtype `dtId`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`) if `dtId` is incompatible or an unmapped [`Boxed`](#con-boxed) ID.

### <a name="val-promotepair"></a>`promotePair`

```sml
val promotePair : t * t -> t * t
```

`promotePair (a, b)` casts `a` and `b` to their NEP-50 common dtype.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`) if `a` and `b` have no common dtype.

### <a name="val-tocsr"></a>`toCsr`

```sml
val toCsr : t -> t
```

`toCsr d` converts `d` to canonical CSR format.

### <a name="val-tocsc"></a>`toCsc`

```sml
val toCsc : t -> t
```

`toCsc d` converts `d` to canonical CSC format.

### <a name="val-tocoo"></a>`toCoo`

```sml
val toCoo : t -> t
```

`toCoo d` converts `d` to COO format.

### <a name="val-tobsr"></a>`toBsr`

```sml
val toBsr : int * int -> t -> t
```

`toBsr blockShape d` converts `d` to BSR format with tile `blockShape`.

### <a name="val-tobsc"></a>`toBsc`

```sml
val toBsc : int * int -> t -> t
```

`toBsc blockShape d` converts `d` to BSC format with tile `blockShape`.

### <a name="val-todia"></a>`toDia`

```sml
val toDia : t -> t
```

`toDia d` converts `d` to DIA format.

### <a name="val-eliminatezeros"></a>`eliminateZeros`

```sml
val eliminateZeros : t -> t
```

`eliminateZeros d` strips explicit stored zeros from `d`.

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` promotes `a` and `b` via NEP-50 and computes sparse `a + b`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-matmul"></a>`matMul`

```sml
val matMul : t * t -> t
```

`matMul (a, b)` promotes `a` and `b` via NEP-50 and computes sparse `a * b`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`).

### <a name="val-matvec"></a>`matVec`

```sml
val matVec : t * DynTensor.t -> DynTensor.t
```

`matVec (a, x)` promotes `a` and 1-D `x` via NEP-50 and computes `a * x`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `InvalidDtype`).

---

<sub>Generated by runedoc from lib/sparse/dyn\_sparse\_sig.sml; do not edit.</sub>
