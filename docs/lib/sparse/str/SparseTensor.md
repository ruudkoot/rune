# structure SparseTensor

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **SparseTensor**

|  |  |
| --- | --- |
| Signature | [`SPARSE_TENSOR`](../sig/SPARSE_TENSOR.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/sparse/sparse\_tensor.sml](../../../../lib/sparse/sparse_tensor.sml) |

## Synopsis

```sml
structure SparseTensor :> SPARSE_TENSOR
```

Witness-typed arbitrary-rank N-D sparse tensors (`COO` and `CSF` formats)
with canonical sorting, duplicate summation, explicit zero preservation,
mode-n unfolding/folding, [`ttv`](../sig/SPARSE_TENSOR.md#val-ttv), [`ttm`](../sig/SPARSE_TENSOR.md#val-ttm), [`mttkrp`](../sig/SPARSE_TENSOR.md#val-mttkrp) with CSF fiber-level
product caching, and sparse/dense contractions.

## Members

What each means is on [`SPARSE_TENSOR`](../sig/SPARSE_TENSOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bool_t`](../sig/SPARSE_TENSOR.md#type-bool_t) | `bool t` |
| type | [`c128`](../sig/SPARSE_TENSOR.md#type-c128) | `{im : real, re : real} t` |
| type | [`c64`](../sig/SPARSE_TENSOR.md#type-c64) | `{im : Real32.real, re : Real32.real} t` |
| type | [`f32`](../sig/SPARSE_TENSOR.md#type-f32) | `Real32.real t` |
| type | [`f64`](../sig/SPARSE_TENSOR.md#type-f64) | `real t` |
| datatype | [`format`](../sig/SPARSE_TENSOR.md#type-format) | `Coo` &#124; `Csf` |
| type | [`i64`](../sig/SPARSE_TENSOR.md#type-i64) | `Int64.int t` |
| type | [`q_t`](../sig/SPARSE_TENSOR.md#type-q_t) | `Rational.t t` |
| type | [`t`](../sig/SPARSE_TENSOR.md#type-t) | *a type of its own* |
| type | [`z_t`](../sig/SPARSE_TENSOR.md#type-z_t) | `IntInf.int t` |
| val | [`add`](../sig/SPARSE_TENSOR.md#val-add) | `'a t * 'a t -> 'a t` |
| val | [`canonicalize`](../sig/SPARSE_TENSOR.md#val-canonicalize) | `'a t -> 'a t` |
| val | [`cast`](../sig/SPARSE_TENSOR.md#val-cast) | `'a TensorDtype.dtype -> 'b t -> 'a t` |
| val | [`contract`](../sig/SPARSE_TENSOR.md#val-contract) | `{axesA : int list, axesB : int list} -> 'a t * 'a t -> 'a t` |
| val | [`contractDense`](../sig/SPARSE_TENSOR.md#val-contractdense) | `{axesA : int list, axesB : int list} -> 'a t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`coords`](../sig/SPARSE_TENSOR.md#val-coords) | `'a t -> int vector list` |
| val | [`dtype`](../sig/SPARSE_TENSOR.md#val-dtype) | `'a t -> 'a TensorDtype.dtype` |
| val | [`eliminateZeros`](../sig/SPARSE_TENSOR.md#val-eliminatezeros) | `'a t -> 'a t` |
| val | [`empty`](../sig/SPARSE_TENSOR.md#val-empty) | `'a TensorDtype.dtype -> int list -> 'a t` |
| val | [`fold`](../sig/SPARSE_TENSOR.md#val-fold) | `{mode : int, shape : int list} -> 'a SparseMat.t -> 'a t` |
| val | [`format`](../sig/SPARSE_TENSOR.md#val-format) | `'a t -> format` |
| val | [`fromCoords`](../sig/SPARSE_TENSOR.md#val-fromcoords) | `'a TensorDtype.dtype -> {coords : int vector list, shape : int list, values : 'a vector} -> 'a t` |
| val | [`fromCoordsWithLimits`](../sig/SPARSE_TENSOR.md#val-fromcoordswithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a TensorDtype.dtype -> {coords : int vector list, shape : int list, values : 'a vector} -> 'a t` |
| val | [`fromEntries`](../sig/SPARSE_TENSOR.md#val-fromentries) | `'a TensorDtype.dtype -> {entries : (int list * 'a) list, shape : int list} -> 'a t` |
| val | [`fromEntriesWithLimits`](../sig/SPARSE_TENSOR.md#val-fromentrieswithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a TensorDtype.dtype -> {entries : (int list * 'a) list, shape : int list} -> 'a t` |
| val | [`fromTensor`](../sig/SPARSE_TENSOR.md#val-fromtensor) | `{tol : real} -> 'a Tensor.t -> 'a t` |
| val | [`hadamard`](../sig/SPARSE_TENSOR.md#val-hadamard) | `'a t * 'a t -> 'a t` |
| val | [`mttkrp`](../sig/SPARSE_TENSOR.md#val-mttkrp) | `{mode : int} -> 'a t * 'a Tensor.t list -> 'a Tensor.t` |
| val | [`nnz`](../sig/SPARSE_TENSOR.md#val-nnz) | `'a t -> int` |
| val | [`normFro`](../sig/SPARSE_TENSOR.md#val-normfro) | `'a t -> real` |
| val | [`permute`](../sig/SPARSE_TENSOR.md#val-permute) | `'a t * int list -> 'a t` |
| val | [`prune`](../sig/SPARSE_TENSOR.md#val-prune) | `{tol : real} -> 'a t -> 'a t` |
| val | [`rank`](../sig/SPARSE_TENSOR.md#val-rank) | `'a t -> int` |
| val | [`scale`](../sig/SPARSE_TENSOR.md#val-scale) | `'a * 'a t -> 'a t` |
| val | [`shape`](../sig/SPARSE_TENSOR.md#val-shape) | `'a t -> int list` |
| val | [`slice`](../sig/SPARSE_TENSOR.md#val-slice) | `'a t * Tensor.slice_item list -> 'a t` |
| val | [`sub`](../sig/SPARSE_TENSOR.md#val-sub) | `'a t * int list -> 'a` |
| val | [`toCoo`](../sig/SPARSE_TENSOR.md#val-tocoo) | `'a t -> 'a t` |
| val | [`toCsf`](../sig/SPARSE_TENSOR.md#val-tocsf) | `int list -> 'a t -> 'a t` |
| val | [`toTensor`](../sig/SPARSE_TENSOR.md#val-totensor) | `'a t -> 'a Tensor.t` |
| val | [`toTensorWithLimits`](../sig/SPARSE_TENSOR.md#val-totensorwithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a t -> 'a Tensor.t` |
| val | [`ttm`](../sig/SPARSE_TENSOR.md#val-ttm) | `{mode : int} -> 'a t * 'a Tensor.t -> 'a t` |
| val | [`ttv`](../sig/SPARSE_TENSOR.md#val-ttv) | `{mode : int} -> 'a t * 'a Tensor.t -> 'a t` |
| val | [`unfold`](../sig/SPARSE_TENSOR.md#val-unfold) | `int -> 'a t -> 'a SparseMat.t` |
| val | [`values`](../sig/SPARSE_TENSOR.md#val-values) | `'a t -> 'a vector` |
| val | [`valuesReal`](../sig/SPARSE_TENSOR.md#val-valuesreal) | `f64 -> RealVector.vector` |

---

<sub>Generated by runedoc from lib/sparse/sparse\_tensor.sml; do not edit.</sub>
