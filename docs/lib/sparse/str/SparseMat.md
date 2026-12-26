# structure SparseMat

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **SparseMat**

|  |  |
| --- | --- |
| Signature | [`SPARSE_MAT`](../sig/SPARSE_MAT.md) |
| Status | required |
| Members | 110 |
| Tests | not listed |
| Source | [lib/sparse/sparse\_mat.sml](../../../../lib/sparse/sparse_mat.sml) |

## Synopsis

```sml
structure SparseMat :> SPARSE_MAT
```

Witness-typed multi-format 2-D sparse matrices (`CSR`, `CSC`, `COO`, `BSR`,
`BSC`, `DIA`), explicit structural zero preservation, Gustavson SpGEMM,
SpADD, SpMV/SpMM, Kronecker products, slicing, and matrix norms.

## Members

What each means is on [`SPARSE_MAT`](../sig/SPARSE_MAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bool_t`](../sig/SPARSE_MAT.md#type-bool_t) | `bool t` |
| type | [`c128`](../sig/SPARSE_MAT.md#type-c128) | `{im : real, re : real} t` |
| type | [`c64`](../sig/SPARSE_MAT.md#type-c64) | `{im : Real32.real, re : Real32.real} t` |
| type | [`f32`](../sig/SPARSE_MAT.md#type-f32) | `Real32.real t` |
| type | [`f64`](../sig/SPARSE_MAT.md#type-f64) | `real t` |
| datatype | [`format`](../sig/SPARSE_MAT.md#type-format) | `Csr` &#124; `Csc` &#124; `Coo` &#124; `Bsr` &#124; `Bsc` &#124; `Dia` |
| type | [`i64`](../sig/SPARSE_MAT.md#type-i64) | `Int64.int t` |
| type | [`q_t`](../sig/SPARSE_MAT.md#type-q_t) | `Rational.t t` |
| type | [`t`](../sig/SPARSE_MAT.md#type-t) | *a type of its own* |
| type | [`z_t`](../sig/SPARSE_MAT.md#type-z_t) | `IntInf.int t` |
| val | [`add`](../sig/SPARSE_MAT.md#val-add) | `'a t * 'a t -> 'a t` |
| val | [`adjoint`](../sig/SPARSE_MAT.md#val-adjoint) | `'a t -> 'a t` |
| val | [`axpby`](../sig/SPARSE_MAT.md#val-axpby) | `{a : 'a t, alpha : 'a, b : 'a t, beta : 'a} -> 'a t` |
| val | [`blockDiag`](../sig/SPARSE_MAT.md#val-blockdiag) | `'a t list -> 'a t` |
| val | [`blockIdx`](../sig/SPARSE_MAT.md#val-blockidx) | `'a t -> int vector` |
| val | [`blockPtr`](../sig/SPARSE_MAT.md#val-blockptr) | `'a t -> int vector` |
| val | [`blockShape`](../sig/SPARSE_MAT.md#val-blockshape) | `'a t -> (int * int) option` |
| val | [`blocks`](../sig/SPARSE_MAT.md#val-blocks) | `'a t -> 'a Tensor.t` |
| val | [`bmat`](../sig/SPARSE_MAT.md#val-bmat) | `'a t option list list -> 'a t` |
| val | [`canonicalize`](../sig/SPARSE_MAT.md#val-canonicalize) | `'a t -> 'a t` |
| val | [`cast`](../sig/SPARSE_MAT.md#val-cast) | `'a TensorDtype.dtype -> 'b t -> 'a t` |
| val | [`colEntries`](../sig/SPARSE_MAT.md#val-colentries) | `'a t * int -> (int * 'a) list` |
| val | [`colIdx`](../sig/SPARSE_MAT.md#val-colidx) | `'a t -> int vector` |
| val | [`colNormsSq`](../sig/SPARSE_MAT.md#val-colnormssq) | `f64 -> real Tensor.t` |
| val | [`colPtr`](../sig/SPARSE_MAT.md#val-colptr) | `'a t -> int vector` |
| val | [`cols`](../sig/SPARSE_MAT.md#val-cols) | `'a t -> int` |
| val | [`conj`](../sig/SPARSE_MAT.md#val-conj) | `'a t -> 'a t` |
| val | [`convert`](../sig/SPARSE_MAT.md#val-convert) | `format -> 'a t -> 'a t` |
| val | [`cooCols`](../sig/SPARSE_MAT.md#val-coocols) | `'a t -> int vector` |
| val | [`cooRows`](../sig/SPARSE_MAT.md#val-coorows) | `'a t -> int vector` |
| val | [`density`](../sig/SPARSE_MAT.md#val-density) | `'a t -> real` |
| val | [`diaData`](../sig/SPARSE_MAT.md#val-diadata) | `'a t -> 'a Tensor.t` |
| val | [`diaOffsets`](../sig/SPARSE_MAT.md#val-diaoffsets) | `'a t -> int vector` |
| val | [`diag`](../sig/SPARSE_MAT.md#val-diag) | `int -> 'a t -> 'a Tensor.t` |
| val | [`diags`](../sig/SPARSE_MAT.md#val-diags) | `'a TensorDtype.dtype -> {diags : 'a Tensor.t list, offsets : int vector, shape : int * int} -> 'a t` |
| val | [`dtype`](../sig/SPARSE_MAT.md#val-dtype) | `'a t -> 'a TensorDtype.dtype` |
| val | [`eliminateZeros`](../sig/SPARSE_MAT.md#val-eliminatezeros) | `'a t -> 'a t` |
| val | [`empty`](../sig/SPARSE_MAT.md#val-empty) | `'a TensorDtype.dtype -> int * int -> 'a t` |
| val | [`eye`](../sig/SPARSE_MAT.md#val-eye) | `'a TensorDtype.dtype -> int -> 'a t` |
| val | [`format`](../sig/SPARSE_MAT.md#val-format) | `'a t -> format` |
| val | [`fromBsc`](../sig/SPARSE_MAT.md#val-frombsc) | `'a TensorDtype.dtype -> {blockIdx : int vector, blockPtr : int vector, blockShape : int * int, blocks : 'a Tensor.t, cols : int, rows : int} -> 'a t` |
| val | [`fromBsr`](../sig/SPARSE_MAT.md#val-frombsr) | `'a TensorDtype.dtype -> {blockIdx : int vector, blockPtr : int vector, blockShape : int * int, blocks : 'a Tensor.t, cols : int, rows : int} -> 'a t` |
| val | [`fromBsrWithLimits`](../sig/SPARSE_MAT.md#val-frombsrwithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a TensorDtype.dtype -> {blockIdx : int vector, blockPtr : int vector, blockShape : int * int, blocks : 'a Tensor.t, cols : int, rows : int} -> 'a t` |
| val | [`fromCoo`](../sig/SPARSE_MAT.md#val-fromcoo) | `'a TensorDtype.dtype -> {colIdx : int vector, cols : int, rowIdx : int vector, rows : int, values : 'a vector} -> 'a t` |
| val | [`fromCooWithLimits`](../sig/SPARSE_MAT.md#val-fromcoowithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a TensorDtype.dtype -> {colIdx : int vector, cols : int, rowIdx : int vector, rows : int, values : 'a vector} -> 'a t` |
| val | [`fromCsc`](../sig/SPARSE_MAT.md#val-fromcsc) | `'a TensorDtype.dtype -> {colPtr : int vector, cols : int, rowIdx : int vector, rows : int, values : 'a vector} -> 'a t` |
| val | [`fromCscReal`](../sig/SPARSE_MAT.md#val-fromcscreal) | `{colPtr : int vector, cols : int, rowIdx : int vector, rows : int, values : RealVector.vector} -> f64` |
| val | [`fromCscWithLimits`](../sig/SPARSE_MAT.md#val-fromcscwithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a TensorDtype.dtype -> {colPtr : int vector, cols : int, rowIdx : int vector, rows : int, values : 'a vector} -> 'a t` |
| val | [`fromCsr`](../sig/SPARSE_MAT.md#val-fromcsr) | `'a TensorDtype.dtype -> {colIdx : int vector, cols : int, rowPtr : int vector, rows : int, values : 'a vector} -> 'a t` |
| val | [`fromCsrReal`](../sig/SPARSE_MAT.md#val-fromcsrreal) | `{colIdx : int vector, cols : int, rowPtr : int vector, rows : int, values : RealVector.vector} -> f64` |
| val | [`fromCsrWithLimits`](../sig/SPARSE_MAT.md#val-fromcsrwithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a TensorDtype.dtype -> {colIdx : int vector, cols : int, rowPtr : int vector, rows : int, values : 'a vector} -> 'a t` |
| val | [`fromDia`](../sig/SPARSE_MAT.md#val-fromdia) | `'a TensorDtype.dtype -> {cols : int, diags : 'a Tensor.t, offsets : int vector, rows : int} -> 'a t` |
| val | [`fromTensor`](../sig/SPARSE_MAT.md#val-fromtensor) | `{tol : real} -> 'a Tensor.t -> 'a t` |
| val | [`fromTriplets`](../sig/SPARSE_MAT.md#val-fromtriplets) | `'a TensorDtype.dtype -> {cols : int, entries : (int * int * 'a) list, rows : int} -> 'a t` |
| val | [`fromTripletsWithLimits`](../sig/SPARSE_MAT.md#val-fromtripletswithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a TensorDtype.dtype -> {cols : int, entries : (int * int * 'a) list, rows : int} -> 'a t` |
| val | [`hadamard`](../sig/SPARSE_MAT.md#val-hadamard) | `'a t * 'a t -> 'a t` |
| val | [`hstack`](../sig/SPARSE_MAT.md#val-hstack) | `'a t list -> 'a t` |
| val | [`isCanonical`](../sig/SPARSE_MAT.md#val-iscanonical) | `'a t -> bool` |
| val | [`isHermitian`](../sig/SPARSE_MAT.md#val-ishermitian) | `{tol : real} -> 'a t -> bool` |
| val | [`isStructurallySymmetric`](../sig/SPARSE_MAT.md#val-isstructurallysymmetric) | `'a t -> bool` |
| val | [`isSymmetric`](../sig/SPARSE_MAT.md#val-issymmetric) | `{tol : real} -> 'a t -> bool` |
| val | [`kron`](../sig/SPARSE_MAT.md#val-kron) | `'a t * 'a t -> 'a t` |
| val | [`kronsum`](../sig/SPARSE_MAT.md#val-kronsum) | `'a t * 'a t -> 'a t` |
| val | [`matMul`](../sig/SPARSE_MAT.md#val-matmul) | `'a t * 'a t -> 'a t` |
| val | [`matMulDense`](../sig/SPARSE_MAT.md#val-matmuldense) | `'a t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matMulDenseH`](../sig/SPARSE_MAT.md#val-matmuldenseh) | `'a t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matMulDenseT`](../sig/SPARSE_MAT.md#val-matmuldenset) | `'a t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matMulWithLimits`](../sig/SPARSE_MAT.md#val-matmulwithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a t * 'a t -> 'a t` |
| val | [`matVec`](../sig/SPARSE_MAT.md#val-matvec) | `'a t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matVecH`](../sig/SPARSE_MAT.md#val-matvech) | `'a t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matVecReal`](../sig/SPARSE_MAT.md#val-matvecreal) | `f64 * RealVector.vector -> RealVector.vector` |
| val | [`matVecT`](../sig/SPARSE_MAT.md#val-matvect) | `'a t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matVecTReal`](../sig/SPARSE_MAT.md#val-matvectreal) | `f64 * RealVector.vector -> RealVector.vector` |
| val | [`neg`](../sig/SPARSE_MAT.md#val-neg) | `'a t -> 'a t` |
| val | [`nnz`](../sig/SPARSE_MAT.md#val-nnz) | `'a t -> int` |
| val | [`norm1`](../sig/SPARSE_MAT.md#val-norm1) | `'a t -> real` |
| val | [`normFro`](../sig/SPARSE_MAT.md#val-normfro) | `'a t -> real` |
| val | [`normInf`](../sig/SPARSE_MAT.md#val-norminf) | `'a t -> real` |
| val | [`normMax`](../sig/SPARSE_MAT.md#val-normmax) | `'a t -> real` |
| val | [`permute`](../sig/SPARSE_MAT.md#val-permute) | `{colPerm : int vector option, rowPerm : int vector option} -> 'a t -> 'a t` |
| val | [`prune`](../sig/SPARSE_MAT.md#val-prune) | `{tol : real} -> 'a t -> 'a t` |
| val | [`rowEntries`](../sig/SPARSE_MAT.md#val-rowentries) | `'a t * int -> (int * 'a) list` |
| val | [`rowIdx`](../sig/SPARSE_MAT.md#val-rowidx) | `'a t -> int vector` |
| val | [`rowNormsSq`](../sig/SPARSE_MAT.md#val-rownormssq) | `f64 -> real Tensor.t` |
| val | [`rowPtr`](../sig/SPARSE_MAT.md#val-rowptr) | `'a t -> int vector` |
| val | [`rows`](../sig/SPARSE_MAT.md#val-rows) | `'a t -> int` |
| val | [`scale`](../sig/SPARSE_MAT.md#val-scale) | `'a * 'a t -> 'a t` |
| val | [`scaleCols`](../sig/SPARSE_MAT.md#val-scalecols) | `'a t * 'a Tensor.t -> 'a t` |
| val | [`scaleRows`](../sig/SPARSE_MAT.md#val-scalerows) | `'a t * 'a Tensor.t -> 'a t` |
| val | [`shape`](../sig/SPARSE_MAT.md#val-shape) | `'a t -> int * int` |
| val | [`sliceCols`](../sig/SPARSE_MAT.md#val-slicecols) | `'a t * int vector -> 'a t` |
| val | [`sliceRows`](../sig/SPARSE_MAT.md#val-slicerows) | `'a t * int vector -> 'a t` |
| val | [`sub`](../sig/SPARSE_MAT.md#val-sub) | `'a t * int * int -> 'a` |
| val | [`subMat`](../sig/SPARSE_MAT.md#val-submat) | `'a t * 'a t -> 'a t` |
| val | [`sumDuplicates`](../sig/SPARSE_MAT.md#val-sumduplicates) | `'a t -> 'a t` |
| val | [`toBsc`](../sig/SPARSE_MAT.md#val-tobsc) | `int * int -> 'a t -> 'a t` |
| val | [`toBsr`](../sig/SPARSE_MAT.md#val-tobsr) | `int * int -> 'a t -> 'a t` |
| val | [`toCoo`](../sig/SPARSE_MAT.md#val-tocoo) | `'a t -> 'a t` |
| val | [`toCsc`](../sig/SPARSE_MAT.md#val-tocsc) | `'a t -> 'a t` |
| val | [`toCsr`](../sig/SPARSE_MAT.md#val-tocsr) | `'a t -> 'a t` |
| val | [`toDia`](../sig/SPARSE_MAT.md#val-todia) | `'a t -> 'a t` |
| val | [`toTensor`](../sig/SPARSE_MAT.md#val-totensor) | `'a t -> 'a Tensor.t` |
| val | [`toTensorWithLimits`](../sig/SPARSE_MAT.md#val-totensorwithlimits) | `{maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int} -> 'a t -> 'a Tensor.t` |
| val | [`trace`](../sig/SPARSE_MAT.md#val-trace) | `'a t -> 'a` |
| val | [`transpose`](../sig/SPARSE_MAT.md#val-transpose) | `'a t -> 'a t` |
| val | [`tril`](../sig/SPARSE_MAT.md#val-tril) | `int -> 'a t -> 'a t` |
| val | [`triu`](../sig/SPARSE_MAT.md#val-triu) | `int -> 'a t -> 'a t` |
| val | [`values`](../sig/SPARSE_MAT.md#val-values) | `'a t -> 'a vector` |
| val | [`valuesReal`](../sig/SPARSE_MAT.md#val-valuesreal) | `f64 -> RealVector.vector` |
| val | [`vstack`](../sig/SPARSE_MAT.md#val-vstack) | `'a t list -> 'a t` |

---

<sub>Generated by runedoc from lib/sparse/sparse\_mat.sml; do not edit.</sub>
