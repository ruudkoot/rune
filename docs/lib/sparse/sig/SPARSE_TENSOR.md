# signature SPARSE_TENSOR

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_TENSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_tensor\_sig.sml](../../../../lib/sparse/sparse_tensor_sig.sml) |

## Synopsis

```sml
signature SPARSE_TENSOR
structure SparseTensor :> SPARSE_TENSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseTensor`](../str/SparseTensor.md) | Witness-typed arbitrary-rank N-D sparse tensors (`COO` and `CSF` formats) with canonical sorting, duplicate summation, explicit zero preservation, mode-n unfolding/folding, [`ttv`](#val-ttv), [`ttm`](#val-ttm), [`mttkrp`](#val-mttkrp) with CSF fiber-level product caching, and sparse/dense contractions. | [lib/sparse/sparse\_tensor.sml](../../../../lib/sparse/sparse_tensor.sml) |

Witness-typed arbitrary-rank N-D sparse tensors (`COO` and `CSF` formats)
with canonical sorting, duplicate summation, explicit zero preservation,
mode-n unfolding/folding, tensor-times-vector ([`ttv`](#val-ttv)), tensor-times-matrix
([`ttm`](#val-ttm)), [`mttkrp`](#val-mttkrp) with CSF fiber-level product caching, and contractions.

External equivalents: PyData sparse.COO, SPLATT / TACO Compressed
Sparse Fiber (CSF), TensorLy sparse tensors.

## Contents

[Construction &amp; Conversion](#construction--conversion) &middot;
[Queries, Structural Inspection &amp; Explicit Zeros](#queries-structural-inspection--explicit-zeros) &middot;
[Structural Transformations, Matricization &amp; Tensor Algebra](#structural-transformations-matricization--tensor-algebra)

## Interface

<pre>
signature SPARSE_TENSOR =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-coo">Coo</a>
    | <a href="#con-csf">Csf</a> of int list
  type 'a <a href="#type-t">t</a>
  type <a href="#type-f64">f64</a> = real t
  type <a href="#type-f32">f32</a> = Real32.real t
  type <a href="#type-c128">c128</a> = TensorDtype.complex128 t
  type <a href="#type-c64">c64</a> = TensorDtype.complex64 t
  type <a href="#type-i64">i64</a> = Int64.int t
  type <a href="#type-bool_t">bool_t</a> = bool t
  type <a href="#type-z_t">z_t</a> = IntInf.int t
  type <a href="#type-q_t">q_t</a> = Rational.t t
  val <a href="#val-empty">empty</a> : 'a TensorDtype.dtype -&gt; int list -&gt; 'a t
  val <a href="#val-fromentries">fromEntries</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-fromentries.shape">shape</a> : int list, <a href="#fld-fromentries.entries">entries</a> : (int list * 'a) list} -&gt; 'a t
  val <a href="#val-fromentrieswithlimits">fromEntriesWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-fromentrieswithlimits.shape">shape</a> : int list, <a href="#fld-fromentrieswithlimits.entries">entries</a> : (int list * 'a) list} -&gt; 'a t
  val <a href="#val-fromcoords">fromCoords</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcoords.shape">shape</a> : int list, <a href="#fld-fromcoords.coords">coords</a> : int vector list, <a href="#fld-fromcoords.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromcoordswithlimits">fromCoordsWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcoordswithlimits.shape">shape</a> : int list, <a href="#fld-fromcoordswithlimits.coords">coords</a> : int vector list, <a href="#fld-fromcoordswithlimits.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromtensor">fromTensor</a> : {<a href="#fld-fromtensor.tol">tol</a> : real} -&gt; 'a Tensor.t -&gt; 'a t
  val <a href="#val-totensor">toTensor</a> : 'a t -&gt; 'a Tensor.t
  val <a href="#val-totensorwithlimits">toTensorWithLimits</a> : SparseLimits.t -&gt; 'a t -&gt; 'a Tensor.t
  val <a href="#val-tocoo">toCoo</a> : 'a t -&gt; 'a t
  val <a href="#val-tocsf">toCsf</a> : int list -&gt; 'a t -&gt; 'a t
  val <a href="#val-rank">rank</a> : 'a t -&gt; int
  val <a href="#val-shape">shape</a> : 'a t -&gt; int list
  val <a href="#val-nnz">nnz</a> : 'a t -&gt; int
  val <a href="#val-dtype">dtype</a> : 'a t -&gt; 'a TensorDtype.dtype
  val <a href="#val-format">format</a> : 'a t -&gt; format
  val <a href="#val-coords">coords</a> : 'a t -&gt; int vector list
  val <a href="#val-values">values</a> : 'a t -&gt; 'a vector
  val <a href="#val-valuesreal">valuesReal</a> : f64 -&gt; RealVector.vector
  val <a href="#val-sub">sub</a> : 'a t * int list -&gt; 'a
  val <a href="#val-canonicalize">canonicalize</a> : 'a t -&gt; 'a t
  val <a href="#val-eliminatezeros">eliminateZeros</a> : 'a t -&gt; 'a t
  val <a href="#val-prune">prune</a> : {<a href="#fld-prune.tol">tol</a> : real} -&gt; 'a t -&gt; 'a t
  val <a href="#val-cast">cast</a> : 'b TensorDtype.dtype -&gt; 'a t -&gt; 'b t
  val <a href="#val-slice">slice</a> : 'a t * Tensor.slice_item list -&gt; 'a t
  val <a href="#val-permute">permute</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-unfold">unfold</a> : int -&gt; 'a t -&gt; 'a SparseMat.t
  val <a href="#val-fold">fold</a> : {<a href="#fld-fold.mode">mode</a> : int, <a href="#fld-fold.shape">shape</a> : int list} -&gt; 'a SparseMat.t -&gt; 'a t
  val <a href="#val-add">add</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-scale">scale</a> : 'a * 'a t -&gt; 'a t
  val <a href="#val-hadamard">hadamard</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-ttv">ttv</a> : {<a href="#fld-ttv.mode">mode</a> : int} -&gt; 'a t * 'a Tensor.t -&gt; 'a t
  val <a href="#val-ttm">ttm</a> : {<a href="#fld-ttm.mode">mode</a> : int} -&gt; 'a t * 'a Tensor.t -&gt; 'a t
  val <a href="#val-mttkrp">mttkrp</a> : {<a href="#fld-mttkrp.mode">mode</a> : int} -&gt; 'a t * 'a Tensor.t list -&gt; 'a Tensor.t
  val <a href="#val-contract">contract</a> : {<a href="#fld-contract.axesa">axesA</a> : int list, <a href="#fld-contract.axesb">axesB</a> : int list} -&gt; 'a t * 'a t -&gt; 'a t
  val <a href="#val-contractdense">contractDense</a> : {<a href="#fld-contractdense.axesa">axesA</a> : int list, <a href="#fld-contractdense.axesb">axesB</a> : int list} -&gt; 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-normfro">normFro</a> : 'a t -&gt; real
end
</pre>

### <a name="type-format"></a>`format`

```sml
datatype format =
    Coo
  | Csf of int list
```

Immutable N-D sparse tensor storage format tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coo"></a>`Coo` |  | Coordinate list layout ([`coords`](#val-coords), [`values`](#val-values)). |
| <a name="con-csf"></a>`Csf` | `int list` | Compressed Sparse Fiber tree forest ordered by `modeOrder`. |

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable witness-typed N-D sparse tensor of element type `'a`.

### <a name="type-f64"></a>`f64`

```sml
type f64 = real t
```

64-bit IEEE binary64 N-D sparse tensor backed by unboxed [`RealVector`](../../basis/str/RealVector.md).

### <a name="type-f32"></a>`f32`

```sml
type f32 = Real32.real t
```

32-bit IEEE binary32 N-D sparse tensor backed by packed little-endian bytes.

### <a name="type-c128"></a>`c128`

```sml
type c128 = TensorDtype.complex128 t
```

128-bit double-precision complex N-D sparse tensor backed by interleaved [`RealVector`](../../basis/str/RealVector.md).

### <a name="type-c64"></a>`c64`

```sml
type c64 = TensorDtype.complex64 t
```

64-bit single-precision complex N-D sparse tensor backed by packed little-endian bytes.

### <a name="type-i64"></a>`i64`

```sml
type i64 = Int64.int t
```

64-bit signed integer N-D sparse tensor.

### <a name="type-bool_t"></a>`bool_t`

```sml
type bool_t = bool t
```

Boolean pattern N-D sparse tensor.

### <a name="type-z_t"></a>`z_t`

```sml
type z_t = IntInf.int t
```

Exact arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) N-D sparse tensor.

### <a name="type-q_t"></a>`q_t`

```sml
type q_t = Rational.t t
```

Canonical exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) N-D sparse tensor.

## Construction &amp; Conversion

### <a name="val-empty"></a>`empty`

```sml
val empty : 'a TensorDtype.dtype -> int list -> 'a t
```

`empty dt shape` constructs an empty COO sparse tensor of dtype `dt` and shape `shape`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if any extent is negative or `shape` exceeds [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default).

### <a name="val-fromentries"></a>`fromEntries`

```sml
val fromEntries : 'a TensorDtype.dtype -> {shape : int list, entries : (int list * 'a) list} -> 'a t
```

`fromEntries dt {shape, entries}` builds a canonical COO tensor summing duplicate coordinates.

Explicit structural zeros in `entries` are preserved.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) on invalid shape, out-of-bounds coordinates, or limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromentries.shape"></a>`shape` | `int list` |  |
| <a name="fld-fromentries.entries"></a>`entries` | `(int list * 'a) list` |  |

### <a name="val-fromentrieswithlimits"></a>`fromEntriesWithLimits`

```sml
val fromEntriesWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {shape : int list, entries : (int list * 'a) list} -> 'a t
```

`fromEntriesWithLimits lim dt spec` builds a canonical COO tensor enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if `lim`, shape, or coordinate bounds are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromentrieswithlimits.shape"></a>`shape` | `int list` |  |
| <a name="fld-fromentrieswithlimits.entries"></a>`entries` | `(int list * 'a) list` |  |

### <a name="val-fromcoords"></a>`fromCoords`

```sml
val fromCoords : 'a TensorDtype.dtype -> {shape : int list, coords : int vector list, values : 'a vector} -> 'a t
```

`fromCoords dt {shape, coords, values}` constructs a COO tensor from per-axis coordinate vectors.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if vector lengths disagree, indices are out of bounds, or [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default) is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcoords.shape"></a>`shape` | `int list` |  |
| <a name="fld-fromcoords.coords"></a>`coords` | `int vector list` |  |
| <a name="fld-fromcoords.values"></a>`values` | `'a vector` |  |

### <a name="val-fromcoordswithlimits"></a>`fromCoordsWithLimits`

```sml
val fromCoordsWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {shape : int list, coords : int vector list, values : 'a vector} -> 'a t
```

`fromCoordsWithLimits lim dt spec` constructs a COO tensor enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if limits, lengths, or coordinate bounds are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcoordswithlimits.shape"></a>`shape` | `int list` |  |
| <a name="fld-fromcoordswithlimits.coords"></a>`coords` | `int vector list` |  |
| <a name="fld-fromcoordswithlimits.values"></a>`values` | `'a vector` |  |

### <a name="val-fromtensor"></a>`fromTensor`

```sml
val fromTensor : {tol : real} -> 'a Tensor.t -> 'a t
```

`fromTensor {tol} t` builds a canonical COO tensor from dense `t`, keeping `|v| > tol` (or `<> 0` for exact/int/bool).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtensor.tol"></a>`tol` | `real` |  |

### <a name="val-totensor"></a>`toTensor`

```sml
val toTensor : 'a t -> 'a Tensor.t
```

`toTensor t` materializes sparse `t` as a dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`) if dense size exceeds `#maxDenseBytes SparseLimits.default`.

### <a name="val-totensorwithlimits"></a>`toTensorWithLimits`

```sml
val toTensorWithLimits : SparseLimits.t -> 'a t -> 'a Tensor.t
```

`toTensorWithLimits lim t` materializes sparse `t` as a dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) enforcing limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`) if dense size exceeds `#maxDenseBytes lim`.

### <a name="val-tocoo"></a>`toCoo`

```sml
val toCoo : 'a t -> 'a t
```

`toCoo t` converts `t` to COO format (O(1) if already COO).

### <a name="val-tocsf"></a>`toCsf`

```sml
val toCsf : int list -> 'a t -> 'a t
```

`toCsf modeOrder t` converts `t` to canonical Compressed Sparse Fiber format ordered by `modeOrder`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`) if `modeOrder` is not a permutation of `0 .. rank t - 1`.

## Queries, Structural Inspection &amp; Explicit Zeros

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a t -> int
```

`rank t` returns the number of tensor modes (`List.length (shape t)`).

### <a name="val-shape"></a>`shape`

```sml
val shape : 'a t -> int list
```

`shape t` returns the dimension extents of `t` (`[]` for rank-0 scalars).

### <a name="val-nnz"></a>`nnz`

```sml
val nnz : 'a t -> int
```

`nnz t` returns the number of stored entries in `t` (including explicit structural zeros).

### <a name="val-dtype"></a>`dtype`

```sml
val dtype : 'a t -> 'a TensorDtype.dtype
```

`dtype t` returns the [`TensorDtype.dtype`](../../tensor/sig/TENSOR_DTYPE.md#type-dtype) witness of `t`.

### <a name="val-format"></a>`format`

```sml
val format : 'a t -> format
```

`format t` returns the current storage format ([`Coo`](#con-coo) or `Csf modeOrder`) of `t`.

### <a name="val-coords"></a>`coords`

```sml
val coords : 'a t -> int vector list
```

`coords t` returns per-axis coordinate vectors of length `nnz t`.

### <a name="val-values"></a>`values`

```sml
val values : 'a t -> 'a vector
```

`values t` returns the stored values of `t` as an `'a vector` aligned with `coords t`.

### <a name="val-valuesreal"></a>`valuesReal`

```sml
val valuesReal : f64 -> RealVector.vector
```

`valuesReal t` returns stored values of an [`f64`](#type-f64) tensor as an unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`) if `t` is not `F64`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a t * int list -> 'a
```

`sub (t, idx)` returns the logical entry `T[idx]` (summing duplicates or returning zero if absent).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `IndexOutOfBounds`) if `idx` is invalid.

### <a name="val-canonicalize"></a>`canonicalize`

```sml
val canonicalize : 'a t -> 'a t
```

`canonicalize t` sorts coordinates lexicographically and sums duplicates while preserving explicit zeros.

### <a name="val-eliminatezeros"></a>`eliminateZeros`

```sml
val eliminateZeros : 'a t -> 'a t
```

`eliminateZeros t` removes stored entries equal to `zero` while preserving tensor format.

### <a name="val-prune"></a>`prune`

```sml
val prune : {tol : real} -> 'a t -> 'a t
```

`prune {tol} t` removes stored entries with `|v| <= tol` while preserving tensor format.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`) if `tol` is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prune.tol"></a>`tol` | `real` |  |

### <a name="val-cast"></a>`cast`

```sml
val cast : 'b TensorDtype.dtype -> 'a t -> 'b t
```

`cast dt t` converts stored entries of `t` to dtype `dt` while preserving shape, format, and coordinates.

## Structural Transformations, Matricization &amp; Tensor Algebra

### <a name="val-slice"></a>`slice`

```sml
val slice : 'a t * Tensor.slice_item list -> 'a t
```

`slice (t, items)` slices `t` using NumPy-style [`Tensor.slice_item`](../../tensor/sig/TENSOR.md#type-slice_item) descriptors.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `IndexOutOfBounds`, `InvalidOption`, or `LimitExceeded`).

### <a name="val-permute"></a>`permute`

```sml
val permute : 'a t * int list -> 'a t
```

`permute (t, axes)` reorders the modes of `t` according to permutation `axes`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`) if `axes` is not a permutation of `0 .. rank t - 1`.

### <a name="val-unfold"></a>`unfold`

```sml
val unfold : int -> 'a t -> 'a SparseMat.t
```

`unfold mode t` matricizes `t` along `mode` into a canonical CSR [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, or `LimitExceeded`).

### <a name="val-fold"></a>`fold`

```sml
val fold : {mode : int, shape : int list} -> 'a SparseMat.t -> 'a t
```

`fold {mode, shape} mat` folds a mode-`mode` matricized sparse matrix back into a canonical COO tensor.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fold.mode"></a>`mode` | `int` |  |
| <a name="fld-fold.shape"></a>`shape` | `int list` |  |

### <a name="val-add"></a>`add`

```sml
val add : 'a t * 'a t -> 'a t
```

`add (a, b)` computes sparse `a + b` preserving explicit zeros at the union of coordinate patterns.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`).

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a * 'a t -> 'a t
```

`scale (alpha, t)` multiplies all stored entries of `t` by scalar `alpha` preserving format and pattern.

### <a name="val-hadamard"></a>`hadamard`

```sml
val hadamard : 'a t * 'a t -> 'a t
```

`hadamard (a, b)` computes the elementwise product `a .* b` over the intersection of coordinate patterns.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-ttv"></a>`ttv`

```sml
val ttv : {mode : int} -> 'a t * 'a Tensor.t -> 'a t
```

`ttv {mode} (t, v)` contracts `t` along `mode` with 1-D [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `v`, reducing rank by 1.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, or `InvalidDtype`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ttv.mode"></a>`mode` | `int` |  |

### <a name="val-ttm"></a>`ttm`

```sml
val ttm : {mode : int} -> 'a t * 'a Tensor.t -> 'a t
```

`ttm {mode} (t, u)` contracts `t` along `mode` with dense `[J, I_mode]` matrix `u`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, `InvalidDtype`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ttm.mode"></a>`mode` | `int` |  |

### <a name="val-mttkrp"></a>`mttkrp`

```sml
val mttkrp : {mode : int} -> 'a t * 'a Tensor.t list -> 'a Tensor.t
```

`mttkrp {mode} (t, factors)` computes the mode-`mode` MTTKRP using CSF fiber product caching when `format = Csf _`.

`factors` has length `rank t`, where entry `mode` is ignored and each `k <> mode` has shape `[dim_k, R]`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, or `InvalidDtype`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mttkrp.mode"></a>`mode` | `int` |  |

### <a name="val-contract"></a>`contract`

```sml
val contract : {axesA : int list, axesB : int list} -> 'a t * 'a t -> 'a t
```

`contract {axesA, axesB} (a, b)` contracts sparse `a` along `axesA` with sparse `b` along `axesB`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, `InvalidDtype`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contract.axesa"></a>`axesA` | `int list` |  |
| <a name="fld-contract.axesb"></a>`axesB` | `int list` |  |

### <a name="val-contractdense"></a>`contractDense`

```sml
val contractDense : {axesA : int list, axesB : int list} -> 'a t * 'a Tensor.t -> 'a Tensor.t
```

`contractDense {axesA, axesB} (a, b)` contracts sparse `a` along `axesA` with dense `b` along `axesB`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, `InvalidDtype`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contractdense.axesa"></a>`axesA` | `int list` |  |
| <a name="fld-contractdense.axesb"></a>`axesB` | `int list` |  |

### <a name="val-normfro"></a>`normFro`

```sml
val normFro : 'a t -> real
```

`normFro t` computes the overflow-safe Frobenius norm `||t||_F` (summing any duplicate coordinates first).

---

<sub>Generated by runedoc from lib/sparse/sparse\_tensor\_sig.sml; do not edit.</sub>
