# signature SPARSE_MAT

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_MAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 110 of 110 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_mat\_sig.sml](../../../../lib/sparse/sparse_mat_sig.sml) |

## Synopsis

```sml
signature SPARSE_MAT
structure SparseMat :> SPARSE_MAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseMat`](../str/SparseMat.md) | Witness-typed multi-format 2-D sparse matrices (`CSR`, `CSC`, `COO`, `BSR`, `BSC`, `DIA`), explicit structural zero preservation, Gustavson SpGEMM, SpADD, SpMV/SpMM, Kronecker products, slicing, and matrix norms. | [lib/sparse/sparse\_mat.sml](../../../../lib/sparse/sparse_mat.sml) |

Witness-typed multi-format 2-D sparse matrices (`CSR`, `CSC`, `COO`, `BSR`,
`BSC`, `DIA`) supporting all 17 built-in and open boxed [`TensorDtype`](../../tensor/str/TensorDtype.md)s,
explicit structural zero preservation, Gustavson SpGEMM, SpADD, SpMV/SpMM,
Kronecker products, slicing, and matrix norms.

External equivalents: SciPy scipy.sparse (`csr_array`, `csc_array`,
`coo_array`, `bsr_array`, `dia_array`), Eigen `SparseMatrix`, Julia
SparseArrays.SparseMatrixCSC.

## Contents

[Construction &amp; Conversion](#construction--conversion) &middot;
[Queries, Structural Inspection &amp; Explicit Zeros](#queries-structural-inspection--explicit-zeros) &middot;
[Structural &amp; Indexing Operations](#structural--indexing-operations) &middot;
[Sparse Arithmetic, SpMV, SpMM, SpGEMM &amp; Norms](#sparse-arithmetic-spmv-spmm-spgemm--norms)

## Interface

<pre>
signature SPARSE_MAT =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-csr">Csr</a>
    | <a href="#con-csc">Csc</a>
    | <a href="#con-coo">Coo</a>
    | <a href="#con-bsr">Bsr</a> of int * int
    | <a href="#con-bsc">Bsc</a> of int * int
    | <a href="#con-dia">Dia</a>
  type 'a <a href="#type-t">t</a>
  type <a href="#type-f64">f64</a> = real t
  type <a href="#type-f32">f32</a> = Real32.real t
  type <a href="#type-c128">c128</a> = TensorDtype.complex128 t
  type <a href="#type-c64">c64</a> = TensorDtype.complex64 t
  type <a href="#type-i64">i64</a> = Int64.int t
  type <a href="#type-bool_t">bool_t</a> = bool t
  type <a href="#type-z_t">z_t</a> = IntInf.int t
  type <a href="#type-q_t">q_t</a> = Rational.t t
  val <a href="#val-empty">empty</a> : 'a TensorDtype.dtype -&gt; int * int -&gt; 'a t
  val <a href="#val-eye">eye</a> : 'a TensorDtype.dtype -&gt; int -&gt; 'a t
  val <a href="#val-diags">diags</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-diags.shape">shape</a> : int * int, <a href="#fld-diags.offsets">offsets</a> : int vector, <a href="#fld-diags.diags">diags</a> : 'a Tensor.t list} -&gt; 'a t
  val <a href="#val-fromtriplets">fromTriplets</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-fromtriplets.rows">rows</a> : int, <a href="#fld-fromtriplets.cols">cols</a> : int, <a href="#fld-fromtriplets.entries">entries</a> : (int * int * 'a) list} -&gt; 'a t
  val <a href="#val-fromtripletswithlimits">fromTripletsWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-fromtripletswithlimits.rows">rows</a> : int, <a href="#fld-fromtripletswithlimits.cols">cols</a> : int, <a href="#fld-fromtripletswithlimits.entries">entries</a> : (int * int * 'a) list} -&gt; 'a t
  val <a href="#val-fromcoo">fromCoo</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcoo.rows">rows</a> : int, <a href="#fld-fromcoo.cols">cols</a> : int, <a href="#fld-fromcoo.rowidx">rowIdx</a> : int vector, <a href="#fld-fromcoo.colidx">colIdx</a> : int vector, <a href="#fld-fromcoo.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromcoowithlimits">fromCooWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcoowithlimits.rows">rows</a> : int, <a href="#fld-fromcoowithlimits.cols">cols</a> : int, <a href="#fld-fromcoowithlimits.rowidx">rowIdx</a> : int vector, <a href="#fld-fromcoowithlimits.colidx">colIdx</a> : int vector, <a href="#fld-fromcoowithlimits.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromcsr">fromCsr</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcsr.rows">rows</a> : int, <a href="#fld-fromcsr.cols">cols</a> : int, <a href="#fld-fromcsr.rowptr">rowPtr</a> : int vector, <a href="#fld-fromcsr.colidx">colIdx</a> : int vector, <a href="#fld-fromcsr.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromcsrwithlimits">fromCsrWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcsrwithlimits.rows">rows</a> : int, <a href="#fld-fromcsrwithlimits.cols">cols</a> : int, <a href="#fld-fromcsrwithlimits.rowptr">rowPtr</a> : int vector, <a href="#fld-fromcsrwithlimits.colidx">colIdx</a> : int vector, <a href="#fld-fromcsrwithlimits.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromcsrreal">fromCsrReal</a> : {<a href="#fld-fromcsrreal.rows">rows</a> : int, <a href="#fld-fromcsrreal.cols">cols</a> : int, <a href="#fld-fromcsrreal.rowptr">rowPtr</a> : int vector, <a href="#fld-fromcsrreal.colidx">colIdx</a> : int vector, <a href="#fld-fromcsrreal.values">values</a> : RealVector.vector} -&gt; f64
  val <a href="#val-fromcsc">fromCsc</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcsc.rows">rows</a> : int, <a href="#fld-fromcsc.cols">cols</a> : int, <a href="#fld-fromcsc.colptr">colPtr</a> : int vector, <a href="#fld-fromcsc.rowidx">rowIdx</a> : int vector, <a href="#fld-fromcsc.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromcscwithlimits">fromCscWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-fromcscwithlimits.rows">rows</a> : int, <a href="#fld-fromcscwithlimits.cols">cols</a> : int, <a href="#fld-fromcscwithlimits.colptr">colPtr</a> : int vector, <a href="#fld-fromcscwithlimits.rowidx">rowIdx</a> : int vector, <a href="#fld-fromcscwithlimits.values">values</a> : 'a vector} -&gt; 'a t
  val <a href="#val-fromcscreal">fromCscReal</a> : {<a href="#fld-fromcscreal.rows">rows</a> : int, <a href="#fld-fromcscreal.cols">cols</a> : int, <a href="#fld-fromcscreal.colptr">colPtr</a> : int vector, <a href="#fld-fromcscreal.rowidx">rowIdx</a> : int vector, <a href="#fld-fromcscreal.values">values</a> : RealVector.vector} -&gt; f64
  val <a href="#val-frombsr">fromBsr</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-frombsr.rows">rows</a> : int, <a href="#fld-frombsr.cols">cols</a> : int, <a href="#fld-frombsr.blockshape">blockShape</a> : int * int, <a href="#fld-frombsr.blockptr">blockPtr</a> : int vector, <a href="#fld-frombsr.blockidx">blockIdx</a> : int vector, <a href="#fld-frombsr.blocks">blocks</a> : 'a Tensor.t} -&gt; 'a t
  val <a href="#val-frombsrwithlimits">fromBsrWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-frombsrwithlimits.rows">rows</a> : int, <a href="#fld-frombsrwithlimits.cols">cols</a> : int, <a href="#fld-frombsrwithlimits.blockshape">blockShape</a> : int * int, <a href="#fld-frombsrwithlimits.blockptr">blockPtr</a> : int vector, <a href="#fld-frombsrwithlimits.blockidx">blockIdx</a> : int vector, <a href="#fld-frombsrwithlimits.blocks">blocks</a> : 'a Tensor.t} -&gt; 'a t
  val <a href="#val-frombsc">fromBsc</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-frombsc.rows">rows</a> : int, <a href="#fld-frombsc.cols">cols</a> : int, <a href="#fld-frombsc.blockshape">blockShape</a> : int * int, <a href="#fld-frombsc.blockptr">blockPtr</a> : int vector, <a href="#fld-frombsc.blockidx">blockIdx</a> : int vector, <a href="#fld-frombsc.blocks">blocks</a> : 'a Tensor.t} -&gt; 'a t
  val <a href="#val-fromdia">fromDia</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-fromdia.rows">rows</a> : int, <a href="#fld-fromdia.cols">cols</a> : int, <a href="#fld-fromdia.offsets">offsets</a> : int vector, <a href="#fld-fromdia.diags">diags</a> : 'a Tensor.t} -&gt; 'a t
  val <a href="#val-fromtensor">fromTensor</a> : {<a href="#fld-fromtensor.tol">tol</a> : real} -&gt; 'a Tensor.t -&gt; 'a t
  val <a href="#val-totensor">toTensor</a> : 'a t -&gt; 'a Tensor.t
  val <a href="#val-totensorwithlimits">toTensorWithLimits</a> : SparseLimits.t -&gt; 'a t -&gt; 'a Tensor.t
  val <a href="#val-tocsr">toCsr</a> : 'a t -&gt; 'a t
  val <a href="#val-tocsc">toCsc</a> : 'a t -&gt; 'a t
  val <a href="#val-tocoo">toCoo</a> : 'a t -&gt; 'a t
  val <a href="#val-tobsr">toBsr</a> : int * int -&gt; 'a t -&gt; 'a t
  val <a href="#val-tobsc">toBsc</a> : int * int -&gt; 'a t -&gt; 'a t
  val <a href="#val-todia">toDia</a> : 'a t -&gt; 'a t
  val <a href="#val-convert">convert</a> : format -&gt; 'a t -&gt; 'a t
  val <a href="#val-cast">cast</a> : 'b TensorDtype.dtype -&gt; 'a t -&gt; 'b t
  val <a href="#val-dtype">dtype</a> : 'a t -&gt; 'a TensorDtype.dtype
  val <a href="#val-format">format</a> : 'a t -&gt; format
  val <a href="#val-rows">rows</a> : 'a t -&gt; int
  val <a href="#val-cols">cols</a> : 'a t -&gt; int
  val <a href="#val-shape">shape</a> : 'a t -&gt; int * int
  val <a href="#val-nnz">nnz</a> : 'a t -&gt; int
  val <a href="#val-density">density</a> : 'a t -&gt; real
  val <a href="#val-iscanonical">isCanonical</a> : 'a t -&gt; bool
  val <a href="#val-isstructurallysymmetric">isStructurallySymmetric</a> : 'a t -&gt; bool
  val <a href="#val-issymmetric">isSymmetric</a> : {<a href="#fld-issymmetric.tol">tol</a> : real} -&gt; 'a t -&gt; bool
  val <a href="#val-ishermitian">isHermitian</a> : {<a href="#fld-ishermitian.tol">tol</a> : real} -&gt; 'a t -&gt; bool
  val <a href="#val-rowptr">rowPtr</a> : 'a t -&gt; int vector
  val <a href="#val-colidx">colIdx</a> : 'a t -&gt; int vector
  val <a href="#val-colptr">colPtr</a> : 'a t -&gt; int vector
  val <a href="#val-rowidx">rowIdx</a> : 'a t -&gt; int vector
  val <a href="#val-coorows">cooRows</a> : 'a t -&gt; int vector
  val <a href="#val-coocols">cooCols</a> : 'a t -&gt; int vector
  val <a href="#val-blockptr">blockPtr</a> : 'a t -&gt; int vector
  val <a href="#val-blockidx">blockIdx</a> : 'a t -&gt; int vector
  val <a href="#val-blocks">blocks</a> : 'a t -&gt; 'a Tensor.t
  val <a href="#val-blockshape">blockShape</a> : 'a t -&gt; (int * int) option
  val <a href="#val-diaoffsets">diaOffsets</a> : 'a t -&gt; int vector
  val <a href="#val-diadata">diaData</a> : 'a t -&gt; 'a Tensor.t
  val <a href="#val-valuesreal">valuesReal</a> : f64 -&gt; RealVector.vector
  val <a href="#val-values">values</a> : 'a t -&gt; 'a vector
  val <a href="#val-sub">sub</a> : 'a t * int * int -&gt; 'a
  val <a href="#val-rowentries">rowEntries</a> : 'a t * int -&gt; (int * 'a) list
  val <a href="#val-colentries">colEntries</a> : 'a t * int -&gt; (int * 'a) list
  val <a href="#val-diag">diag</a> : int -&gt; 'a t -&gt; 'a Tensor.t
  val <a href="#val-canonicalize">canonicalize</a> : 'a t -&gt; 'a t
  val <a href="#val-sumduplicates">sumDuplicates</a> : 'a t -&gt; 'a t
  val <a href="#val-eliminatezeros">eliminateZeros</a> : 'a t -&gt; 'a t
  val <a href="#val-prune">prune</a> : {<a href="#fld-prune.tol">tol</a> : real} -&gt; 'a t -&gt; 'a t
  val <a href="#val-transpose">transpose</a> : 'a t -&gt; 'a t
  val <a href="#val-conj">conj</a> : 'a t -&gt; 'a t
  val <a href="#val-adjoint">adjoint</a> : 'a t -&gt; 'a t
  val <a href="#val-tril">tril</a> : int -&gt; 'a t -&gt; 'a t
  val <a href="#val-triu">triu</a> : int -&gt; 'a t -&gt; 'a t
  val <a href="#val-slicerows">sliceRows</a> : 'a t * int vector -&gt; 'a t
  val <a href="#val-slicecols">sliceCols</a> : 'a t * int vector -&gt; 'a t
  val <a href="#val-permute">permute</a> : {<a href="#fld-permute.rowperm">rowPerm</a> : int vector option, <a href="#fld-permute.colperm">colPerm</a> : int vector option} -&gt; 'a t -&gt; 'a t
  val <a href="#val-scalerows">scaleRows</a> : 'a t * 'a Tensor.t -&gt; 'a t
  val <a href="#val-scalecols">scaleCols</a> : 'a t * 'a Tensor.t -&gt; 'a t
  val <a href="#val-colnormssq">colNormsSq</a> : f64 -&gt; Tensor.f64
  val <a href="#val-rownormssq">rowNormsSq</a> : f64 -&gt; Tensor.f64
  val <a href="#val-hstack">hstack</a> : 'a t list -&gt; 'a t
  val <a href="#val-vstack">vstack</a> : 'a t list -&gt; 'a t
  val <a href="#val-blockdiag">blockDiag</a> : 'a t list -&gt; 'a t
  val <a href="#val-bmat">bmat</a> : 'a t option list list -&gt; 'a t
  val <a href="#val-kron">kron</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-kronsum">kronsum</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-scale">scale</a> : 'a * 'a t -&gt; 'a t
  val <a href="#val-neg">neg</a> : 'a t -&gt; 'a t
  val <a href="#val-add">add</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-submat">subMat</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-axpby">axpby</a> : {<a href="#fld-axpby.alpha">alpha</a> : 'a, <a href="#fld-axpby.a">a</a> : 'a t, <a href="#fld-axpby.beta">beta</a> : 'a, <a href="#fld-axpby.b">b</a> : 'a t} -&gt; 'a t
  val <a href="#val-hadamard">hadamard</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-matmul">matMul</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-matmulwithlimits">matMulWithLimits</a> : SparseLimits.t -&gt; 'a t * 'a t -&gt; 'a t
  val <a href="#val-matvec">matVec</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-matvect">matVecT</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-matvech">matVecH</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-matvecreal">matVecReal</a> : f64 * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-matvectreal">matVecTReal</a> : f64 * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-matmuldense">matMulDense</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-matmuldenset">matMulDenseT</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-matmuldenseh">matMulDenseH</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-normfro">normFro</a> : 'a t -&gt; real
  val <a href="#val-norm1">norm1</a> : 'a t -&gt; real
  val <a href="#val-norminf">normInf</a> : 'a t -&gt; real
  val <a href="#val-normmax">normMax</a> : 'a t -&gt; real
  val <a href="#val-trace">trace</a> : 'a t -&gt; 'a
end
</pre>

### <a name="type-format"></a>`format`

```sml
datatype format =
    Csr
  | Csc
  | Coo
  | Bsr of int * int
  | Bsc of int * int
  | Dia
```

Immutable 2-D sparse storage format tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-csr"></a>`Csr` |  | Compressed Sparse Row layout ([`rowPtr`](#val-rowptr), [`colIdx`](#val-colidx)). |
| <a name="con-csc"></a>`Csc` |  | Compressed Sparse Column layout ([`colPtr`](#val-colptr), [`rowIdx`](#val-rowidx)). |
| <a name="con-coo"></a>`Coo` |  | Coordinate triplet layout ([`cooRows`](#val-coorows), [`cooCols`](#val-coocols)). |
| <a name="con-bsr"></a>`Bsr` | `int * int` | Block Sparse Row layout with `(blockRows, blockCols)` tiles. |
| <a name="con-bsc"></a>`Bsc` | `int * int` | Block Sparse Column layout with `(blockRows, blockCols)` tiles. |
| <a name="con-dia"></a>`Dia` |  | Diagonal storage layout ([`diaOffsets`](#val-diaoffsets), [`diaData`](#val-diadata)). |

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable witness-typed 2-D sparse matrix of element type `'a`.

### <a name="type-f64"></a>`f64`

```sml
type f64 = real t
```

64-bit IEEE binary64 sparse matrix backed by unboxed [`RealVector`](../../basis/str/RealVector.md).

### <a name="type-f32"></a>`f32`

```sml
type f32 = Real32.real t
```

32-bit IEEE binary32 sparse matrix backed by packed little-endian bytes.

### <a name="type-c128"></a>`c128`

```sml
type c128 = TensorDtype.complex128 t
```

128-bit double-precision complex sparse matrix backed by interleaved [`RealVector`](../../basis/str/RealVector.md).

### <a name="type-c64"></a>`c64`

```sml
type c64 = TensorDtype.complex64 t
```

64-bit single-precision complex sparse matrix backed by packed little-endian bytes.

### <a name="type-i64"></a>`i64`

```sml
type i64 = Int64.int t
```

64-bit signed integer sparse matrix.

### <a name="type-bool_t"></a>`bool_t`

```sml
type bool_t = bool t
```

Boolean pattern sparse matrix.

### <a name="type-z_t"></a>`z_t`

```sml
type z_t = IntInf.int t
```

Exact arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) sparse matrix.

### <a name="type-q_t"></a>`q_t`

```sml
type q_t = Rational.t t
```

Canonical exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) sparse matrix.

## Construction &amp; Conversion

### <a name="val-empty"></a>`empty`

```sml
val empty : 'a TensorDtype.dtype -> int * int -> 'a t
```

`empty dt (rows, cols)` constructs an empty `rows x cols` CSR sparse matrix of dtype `dt`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if `rows < 0`, `cols < 0`, or dimensions exceed [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default).

### <a name="val-eye"></a>`eye`

```sml
val eye : 'a TensorDtype.dtype -> int -> 'a t
```

`eye dt n` constructs an `n x n` sparse identity matrix in CSR format.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if `n < 0`, exceeds [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default), or `dt` has no identity `1`.

### <a name="val-diags"></a>`diags`

```sml
val diags : 'a TensorDtype.dtype -> {shape : int * int, offsets : int vector, diags : 'a Tensor.t list} -> 'a t
```

`diags dt {shape, offsets, diags}` constructs a sparse DIA matrix from 1-D diagonal tensors.

Positive offsets select superdiagonals (`c - r > 0`) and negative offsets select subdiagonals.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if shapes, offsets, or diagonal lengths are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diags.shape"></a>`shape` | `int * int` |  |
| <a name="fld-diags.offsets"></a>`offsets` | `int vector` |  |
| <a name="fld-diags.diags"></a>`diags` | `'a Tensor.t list` |  |

### <a name="val-fromtriplets"></a>`fromTriplets`

```sml
val fromTriplets : 'a TensorDtype.dtype -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a t
```

`fromTriplets dt {rows, cols, entries}` builds a canonical CSR matrix summing duplicate coordinates.

Explicit structural zeros in `entries` are preserved.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if dimensions or indices are out of bounds or exceed [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtriplets.rows"></a>`rows` | `int` |  |
| <a name="fld-fromtriplets.cols"></a>`cols` | `int` |  |
| <a name="fld-fromtriplets.entries"></a>`entries` | `(int * int * 'a) list` |  |

### <a name="val-fromtripletswithlimits"></a>`fromTripletsWithLimits`

```sml
val fromTripletsWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a t
```

`fromTripletsWithLimits lim dt spec` builds a canonical CSR matrix enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if limits, dimensions, or indices are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtripletswithlimits.rows"></a>`rows` | `int` |  |
| <a name="fld-fromtripletswithlimits.cols"></a>`cols` | `int` |  |
| <a name="fld-fromtripletswithlimits.entries"></a>`entries` | `(int * int * 'a) list` |  |

### <a name="val-fromcoo"></a>`fromCoo`

```sml
val fromCoo : 'a TensorDtype.dtype -> {rows : int, cols : int, rowIdx : int vector, colIdx : int vector, values : 'a vector} -> 'a t
```

`fromCoo dt {rows, cols, rowIdx, colIdx, values}` builds an immutable COO matrix preserving entries.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if vector lengths disagree or indices are out of bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcoo.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcoo.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcoo.rowidx"></a>`rowIdx` | `int vector` |  |
| <a name="fld-fromcoo.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-fromcoo.values"></a>`values` | `'a vector` |  |

### <a name="val-fromcoowithlimits"></a>`fromCooWithLimits`

```sml
val fromCooWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, rowIdx : int vector, colIdx : int vector, values : 'a vector} -> 'a t
```

`fromCooWithLimits lim dt spec` builds a COO matrix enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if limits, lengths, or indices are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcoowithlimits.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcoowithlimits.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcoowithlimits.rowidx"></a>`rowIdx` | `int vector` |  |
| <a name="fld-fromcoowithlimits.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-fromcoowithlimits.values"></a>`values` | `'a vector` |  |

### <a name="val-fromcsr"></a>`fromCsr`

```sml
val fromCsr : 'a TensorDtype.dtype -> {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : 'a vector} -> 'a t
```

`fromCsr dt {rows, cols, rowPtr, colIdx, values}` validates raw CSR arrays and wraps them.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if pointers are non-monotonic, indices are out of bounds, or lengths disagree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsr.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcsr.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcsr.rowptr"></a>`rowPtr` | `int vector` |  |
| <a name="fld-fromcsr.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-fromcsr.values"></a>`values` | `'a vector` |  |

### <a name="val-fromcsrwithlimits"></a>`fromCsrWithLimits`

```sml
val fromCsrWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : 'a vector} -> 'a t
```

`fromCsrWithLimits lim dt spec` builds a validated CSR matrix enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if limits or CSR invariants are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsrwithlimits.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcsrwithlimits.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcsrwithlimits.rowptr"></a>`rowPtr` | `int vector` |  |
| <a name="fld-fromcsrwithlimits.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-fromcsrwithlimits.values"></a>`values` | `'a vector` |  |

### <a name="val-fromcsrreal"></a>`fromCsrReal`

```sml
val fromCsrReal : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : RealVector.vector} -> f64
```

`fromCsrReal {rows, cols, rowPtr, colIdx, values}` builds an [`f64`](#type-f64) CSR matrix in O(1) over unboxed [`RealVector`](../../basis/str/RealVector.md).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if CSR invariants or [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default) are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsrreal.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcsrreal.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcsrreal.rowptr"></a>`rowPtr` | `int vector` |  |
| <a name="fld-fromcsrreal.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-fromcsrreal.values"></a>`values` | `RealVector.vector` |  |

### <a name="val-fromcsc"></a>`fromCsc`

```sml
val fromCsc : 'a TensorDtype.dtype -> {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : 'a vector} -> 'a t
```

`fromCsc dt {rows, cols, colPtr, rowIdx, values}` validates raw CSC arrays and wraps them.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if pointers are non-monotonic, indices are out of bounds, or lengths disagree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsc.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcsc.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcsc.colptr"></a>`colPtr` | `int vector` |  |
| <a name="fld-fromcsc.rowidx"></a>`rowIdx` | `int vector` |  |
| <a name="fld-fromcsc.values"></a>`values` | `'a vector` |  |

### <a name="val-fromcscwithlimits"></a>`fromCscWithLimits`

```sml
val fromCscWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : 'a vector} -> 'a t
```

`fromCscWithLimits lim dt spec` builds a validated CSC matrix enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if limits or CSC invariants are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcscwithlimits.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcscwithlimits.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcscwithlimits.colptr"></a>`colPtr` | `int vector` |  |
| <a name="fld-fromcscwithlimits.rowidx"></a>`rowIdx` | `int vector` |  |
| <a name="fld-fromcscwithlimits.values"></a>`values` | `'a vector` |  |

### <a name="val-fromcscreal"></a>`fromCscReal`

```sml
val fromCscReal : {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : RealVector.vector} -> f64
```

`fromCscReal {rows, cols, colPtr, rowIdx, values}` builds an [`f64`](#type-f64) CSC matrix in O(1) over unboxed [`RealVector`](../../basis/str/RealVector.md).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if CSC invariants or [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default) are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcscreal.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcscreal.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcscreal.colptr"></a>`colPtr` | `int vector` |  |
| <a name="fld-fromcscreal.rowidx"></a>`rowIdx` | `int vector` |  |
| <a name="fld-fromcscreal.values"></a>`values` | `RealVector.vector` |  |

### <a name="val-frombsr"></a>`fromBsr`

```sml
val fromBsr : 'a TensorDtype.dtype -> {rows : int, cols : int, blockShape : int * int, blockPtr : int vector, blockIdx : int vector, blocks : 'a Tensor.t} -> 'a t
```

`fromBsr dt {rows, cols, blockShape, blockPtr, blockIdx, blocks}` builds a validated BSR matrix.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if block dimensions do not divide `(rows, cols)` or pointers/blocks are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombsr.rows"></a>`rows` | `int` |  |
| <a name="fld-frombsr.cols"></a>`cols` | `int` |  |
| <a name="fld-frombsr.blockshape"></a>`blockShape` | `int * int` |  |
| <a name="fld-frombsr.blockptr"></a>`blockPtr` | `int vector` |  |
| <a name="fld-frombsr.blockidx"></a>`blockIdx` | `int vector` |  |
| <a name="fld-frombsr.blocks"></a>`blocks` | `'a Tensor.t` |  |

### <a name="val-frombsrwithlimits"></a>`fromBsrWithLimits`

```sml
val fromBsrWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, blockShape : int * int, blockPtr : int vector, blockIdx : int vector, blocks : 'a Tensor.t} -> 'a t
```

`fromBsrWithLimits lim dt spec` builds a validated BSR matrix enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if limits or BSR invariants are violated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombsrwithlimits.rows"></a>`rows` | `int` |  |
| <a name="fld-frombsrwithlimits.cols"></a>`cols` | `int` |  |
| <a name="fld-frombsrwithlimits.blockshape"></a>`blockShape` | `int * int` |  |
| <a name="fld-frombsrwithlimits.blockptr"></a>`blockPtr` | `int vector` |  |
| <a name="fld-frombsrwithlimits.blockidx"></a>`blockIdx` | `int vector` |  |
| <a name="fld-frombsrwithlimits.blocks"></a>`blocks` | `'a Tensor.t` |  |

### <a name="val-frombsc"></a>`fromBsc`

```sml
val fromBsc : 'a TensorDtype.dtype -> {rows : int, cols : int, blockShape : int * int, blockPtr : int vector, blockIdx : int vector, blocks : 'a Tensor.t} -> 'a t
```

`fromBsc dt {rows, cols, blockShape, blockPtr, blockIdx, blocks}` builds a validated BSC matrix.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if block dimensions do not divide `(rows, cols)` or pointers/blocks are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombsc.rows"></a>`rows` | `int` |  |
| <a name="fld-frombsc.cols"></a>`cols` | `int` |  |
| <a name="fld-frombsc.blockshape"></a>`blockShape` | `int * int` |  |
| <a name="fld-frombsc.blockptr"></a>`blockPtr` | `int vector` |  |
| <a name="fld-frombsc.blockidx"></a>`blockIdx` | `int vector` |  |
| <a name="fld-frombsc.blocks"></a>`blocks` | `'a Tensor.t` |  |

### <a name="val-fromdia"></a>`fromDia`

```sml
val fromDia : 'a TensorDtype.dtype -> {rows : int, cols : int, offsets : int vector, diags : 'a Tensor.t} -> 'a t
```

`fromDia dt {rows, cols, offsets, diags}` constructs a validated DIA matrix from raw diagonal arrays.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if `diags` is not rank-2 `[numDiags, L]` or offsets are invalid or duplicated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdia.rows"></a>`rows` | `int` |  |
| <a name="fld-fromdia.cols"></a>`cols` | `int` |  |
| <a name="fld-fromdia.offsets"></a>`offsets` | `int vector` |  |
| <a name="fld-fromdia.diags"></a>`diags` | `'a Tensor.t` |  |

### <a name="val-fromtensor"></a>`fromTensor`

```sml
val fromTensor : {tol : real} -> 'a Tensor.t -> 'a t
```

`fromTensor {tol} t` builds a CSR matrix from rank-2 dense `t`, keeping entries with `|v| > tol` (or `<> 0` for exact/int/bool).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtensor.tol"></a>`tol` | `real` |  |

### <a name="val-totensor"></a>`toTensor`

```sml
val toTensor : 'a t -> 'a Tensor.t
```

`toTensor a` materializes sparse `a` as a dense `[rows a, cols a]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`) if dense size exceeds `#maxDenseBytes SparseLimits.default`.

### <a name="val-totensorwithlimits"></a>`toTensorWithLimits`

```sml
val toTensorWithLimits : SparseLimits.t -> 'a t -> 'a Tensor.t
```

`toTensorWithLimits lim a` materializes sparse `a` as a dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) enforcing limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`) if dense size exceeds `maxDenseBytes`.

### <a name="val-tocsr"></a>`toCsr`

```sml
val toCsr : 'a t -> 'a t
```

`toCsr a` converts `a` to canonical CSR format (O(1) if already canonical CSR).

### <a name="val-tocsc"></a>`toCsc`

```sml
val toCsc : 'a t -> 'a t
```

`toCsc a` converts `a` to canonical CSC format (O(1) if already canonical CSC).

### <a name="val-tocoo"></a>`toCoo`

```sml
val toCoo : 'a t -> 'a t
```

`toCoo a` converts `a` to COO format (O(1) if already COO).

### <a name="val-tobsr"></a>`toBsr`

```sml
val toBsr : int * int -> 'a t -> 'a t
```

`toBsr blockShape a` converts `a` to BSR format with tile size `blockShape`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if `blockShape` is invalid or does not divide `shape a`.

### <a name="val-tobsc"></a>`toBsc`

```sml
val toBsc : int * int -> 'a t -> 'a t
```

`toBsc blockShape a` converts `a` to BSC format with tile size `blockShape`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if `blockShape` is invalid or does not divide `shape a`.

### <a name="val-todia"></a>`toDia`

```sml
val toDia : 'a t -> 'a t
```

`toDia a` converts `a` to DIA format storing distinct populated diagonals.

### <a name="val-convert"></a>`convert`

```sml
val convert : format -> 'a t -> 'a t
```

`convert fmt a` converts `a` to target format `fmt`.

### <a name="val-cast"></a>`cast`

```sml
val cast : 'b TensorDtype.dtype -> 'a t -> 'b t
```

`cast dt a` converts all stored entries of `a` to dtype `dt` while preserving format and sparsity pattern.

## Queries, Structural Inspection &amp; Explicit Zeros

### <a name="val-dtype"></a>`dtype`

```sml
val dtype : 'a t -> 'a TensorDtype.dtype
```

`dtype a` returns the [`TensorDtype.dtype`](../../tensor/sig/TENSOR_DTYPE.md#type-dtype) witness of `a`.

### <a name="val-format"></a>`format`

```sml
val format : 'a t -> format
```

`format a` returns the current storage format of `a`.

### <a name="val-rows"></a>`rows`

```sml
val rows : 'a t -> int
```

`rows a` returns the number of rows of `a`.

### <a name="val-cols"></a>`cols`

```sml
val cols : 'a t -> int
```

`cols a` returns the number of columns of `a`.

### <a name="val-shape"></a>`shape`

```sml
val shape : 'a t -> int * int
```

`shape a` returns `(rows a, cols a)`.

### <a name="val-nnz"></a>`nnz`

```sml
val nnz : 'a t -> int
```

`nnz a` returns the number of stored entries in `a` (including explicit zeros).

### <a name="val-density"></a>`density`

```sml
val density : 'a t -> real
```

`density a` returns `real (nnz a) / real (rows a * cols a)`, or `0.0` for empty shapes.

### <a name="val-iscanonical"></a>`isCanonical`

```sml
val isCanonical : 'a t -> bool
```

`isCanonical a` returns `true` iff `a` has sorted indices without duplicate coordinates.

### <a name="val-isstructurallysymmetric"></a>`isStructurallySymmetric`

```sml
val isStructurallySymmetric : 'a t -> bool
```

`isStructurallySymmetric a` returns `true` iff `a` is square and `A` and `A^T` share identical positions.

### <a name="val-issymmetric"></a>`isSymmetric`

```sml
val isSymmetric : {tol : real} -> 'a t -> bool
```

`isSymmetric {tol} a` returns `true` iff `a` is square and `|A[i, j] - A[j, i]| <= tol` everywhere.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issymmetric.tol"></a>`tol` | `real` |  |

### <a name="val-ishermitian"></a>`isHermitian`

```sml
val isHermitian : {tol : real} -> 'a t -> bool
```

`isHermitian {tol} a` returns `true` iff `a` is square and `|A[i, j] - conj(A[j, i])| <= tol` everywhere.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ishermitian.tol"></a>`tol` | `real` |  |

### <a name="val-rowptr"></a>`rowPtr`

```sml
val rowPtr : 'a t -> int vector
```

`rowPtr a` returns the CSR row pointer vector of length `rows a + 1`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Csr`](#con-csr) format.

### <a name="val-colidx"></a>`colIdx`

```sml
val colIdx : 'a t -> int vector
```

`colIdx a` returns the CSR column index vector of length `nnz a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Csr`](#con-csr) format.

### <a name="val-colptr"></a>`colPtr`

```sml
val colPtr : 'a t -> int vector
```

`colPtr a` returns the CSC column pointer vector of length `cols a + 1`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Csc`](#con-csc) format.

### <a name="val-rowidx"></a>`rowIdx`

```sml
val rowIdx : 'a t -> int vector
```

`rowIdx a` returns the CSC row index vector of length `nnz a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Csc`](#con-csc) format.

### <a name="val-coorows"></a>`cooRows`

```sml
val cooRows : 'a t -> int vector
```

`cooRows a` returns the COO row index vector of length `nnz a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Coo`](#con-coo) format.

### <a name="val-coocols"></a>`cooCols`

```sml
val cooCols : 'a t -> int vector
```

`cooCols a` returns the COO column index vector of length `nnz a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Coo`](#con-coo) format.

### <a name="val-blockptr"></a>`blockPtr`

```sml
val blockPtr : 'a t -> int vector
```

`blockPtr a` returns the BSR/BSC block pointer vector.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Bsr`](#con-bsr) or [`Bsc`](#con-bsc) format.

### <a name="val-blockidx"></a>`blockIdx`

```sml
val blockIdx : 'a t -> int vector
```

`blockIdx a` returns the BSR/BSC minor block index vector.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Bsr`](#con-bsr) or [`Bsc`](#con-bsc) format.

### <a name="val-blocks"></a>`blocks`

```sml
val blocks : 'a t -> 'a Tensor.t
```

`blocks a` returns the rank-3 `[nblocks, br, bc]` block data tensor of a BSR/BSC matrix.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Bsr`](#con-bsr) or [`Bsc`](#con-bsc) format.

### <a name="val-blockshape"></a>`blockShape`

```sml
val blockShape : 'a t -> (int * int) option
```

`blockShape a` returns `SOME (br, bc)` for BSR/BSC matrices, else `NONE`.

### <a name="val-diaoffsets"></a>`diaOffsets`

```sml
val diaOffsets : 'a t -> int vector
```

`diaOffsets a` returns the DIA diagonal offset vector.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Dia`](#con-dia) format.

### <a name="val-diadata"></a>`diaData`

```sml
val diaData : 'a t -> 'a Tensor.t
```

`diaData a` returns the rank-2 `[numDiags, L]` diagonal values tensor of a DIA matrix.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `a` is not in [`Dia`](#con-dia) format.

### <a name="val-valuesreal"></a>`valuesReal`

```sml
val valuesReal : f64 -> RealVector.vector
```

`valuesReal a` returns raw stored values in `a`'s current format as an unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`) if `a` is not `F64`.

### <a name="val-values"></a>`values`

```sml
val values : 'a t -> 'a vector
```

`values a` returns raw stored values in `a`'s current format as an `'a vector`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a t * int * int -> 'a
```

`sub (a, r, c)` returns the logical entry `A[r, c]` across any format (or zero if absent).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `r` or `c` is out of range.

### <a name="val-rowentries"></a>`rowEntries`

```sml
val rowEntries : 'a t * int -> (int * 'a) list
```

`rowEntries (a, r)` returns the stored `(col, val)` pairs of row `r` in ascending column order.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `r` is out of range.

### <a name="val-colentries"></a>`colEntries`

```sml
val colEntries : 'a t * int -> (int * 'a) list
```

`colEntries (a, c)` returns the stored `(row, val)` pairs of column `c` in ascending row order.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `c` is out of range.

### <a name="val-diag"></a>`diag`

```sml
val diag : int -> 'a t -> 'a Tensor.t
```

`diag k a` extracts the `k`\-th diagonal of `a` as a 1-D `'a Tensor.t`.

### <a name="val-canonicalize"></a>`canonicalize`

```sml
val canonicalize : 'a t -> 'a t
```

`canonicalize a` sorts indices and sums duplicate coordinates while preserving explicit zeros.

### <a name="val-sumduplicates"></a>`sumDuplicates`

```sml
val sumDuplicates : 'a t -> 'a t
```

`sumDuplicates a` sums duplicate entries in `a` while preserving explicit zeros.

### <a name="val-eliminatezeros"></a>`eliminateZeros`

```sml
val eliminateZeros : 'a t -> 'a t
```

`eliminateZeros a` strips stored entries equal to `zero` in `a`'s current format.

### <a name="val-prune"></a>`prune`

```sml
val prune : {tol : real} -> 'a t -> 'a t
```

`prune {tol} a` strips stored entries with `|v| <= tol`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`) if `tol` is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prune.tol"></a>`tol` | `real` |  |

## Structural &amp; Indexing Operations

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a t -> 'a t
```

`transpose a` returns `a^T` (zero-copy O(1) swap between CSR and CSC).

### <a name="val-conj"></a>`conj`

```sml
val conj : 'a t -> 'a t
```

`conj a` returns the elementwise complex conjugate of `a` (no-op on real/int/bool dtypes).

### <a name="val-adjoint"></a>`adjoint`

```sml
val adjoint : 'a t -> 'a t
```

`adjoint a` returns the conjugate transpose `a^H`.

### <a name="val-tril"></a>`tril`

```sml
val tril : int -> 'a t -> 'a t
```

`tril k a` keeps entries with `col - row <= k` (inclusive).

### <a name="val-triu"></a>`triu`

```sml
val triu : int -> 'a t -> 'a t
```

`triu k a` keeps entries with `col - row >= k` (inclusive).

### <a name="val-slicerows"></a>`sliceRows`

```sml
val sliceRows : 'a t * int vector -> 'a t
```

`sliceRows (a, idxs)` constructs a matrix whose rows are rows `idxs` of `a` in order.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if any index is outside `[0, rows a)`.

### <a name="val-slicecols"></a>`sliceCols`

```sml
val sliceCols : 'a t * int vector -> 'a t
```

`sliceCols (a, idxs)` constructs a matrix whose columns are columns `idxs` of `a` in order.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if any index is outside `[0, cols a)`.

### <a name="val-permute"></a>`permute`

```sml
val permute : {rowPerm : int vector option, colPerm : int vector option} -> 'a t -> 'a t
```

`permute {rowPerm, colPerm} a` reorders rows and/or columns as `A[p, q]`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`, `DimensionMismatch`, or `InvalidOption`) on invalid permutations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-permute.rowperm"></a>`rowPerm` | `int vector option` |  |
| <a name="fld-permute.colperm"></a>`colPerm` | `int vector option` |  |

### <a name="val-scalerows"></a>`scaleRows`

```sml
val scaleRows : 'a t * 'a Tensor.t -> 'a t
```

`scaleRows (a, w)` scales row `r` of `a` by `w[r]` for 1-D [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `w` of length `rows a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidDtype`, or `NonFiniteInput`).

### <a name="val-scalecols"></a>`scaleCols`

```sml
val scaleCols : 'a t * 'a Tensor.t -> 'a t
```

`scaleCols (a, w)` scales column `c` of `a` by `w[c]` for 1-D [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `w` of length `cols a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidDtype`, or `NonFiniteInput`).

### <a name="val-colnormssq"></a>`colNormsSq`

```sml
val colNormsSq : f64 -> Tensor.f64
```

`colNormsSq a` returns a 1-D `[cols a]` [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) of squared L2 column norms.

### <a name="val-rownormssq"></a>`rowNormsSq`

```sml
val rowNormsSq : f64 -> Tensor.f64
```

`rowNormsSq a` returns a 1-D `[rows a]` [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) of squared L2 row norms.

### <a name="val-hstack"></a>`hstack`

```sml
val hstack : 'a t list -> 'a t
```

`hstack ms` horizontally concatenates matrices with equal row counts.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`, `DimensionMismatch`, or `InvalidDtype`).

### <a name="val-vstack"></a>`vstack`

```sml
val vstack : 'a t list -> 'a t
```

`vstack ms` vertically concatenates matrices with equal column counts.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`, `DimensionMismatch`, or `InvalidDtype`).

### <a name="val-blockdiag"></a>`blockDiag`

```sml
val blockDiag : 'a t list -> 'a t
```

`blockDiag ms` constructs the block-diagonal sparse matrix from `ms`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption` or `InvalidDtype`).

### <a name="val-bmat"></a>`bmat`

```sml
val bmat : 'a t option list list -> 'a t
```

`bmat grid` constructs a block sparse matrix from a 2-D grid of optional blocks.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`, `DimensionMismatch`, or `InvalidDtype`).

### <a name="val-kron"></a>`kron`

```sml
val kron : 'a t * 'a t -> 'a t
```

`kron (a, b)` computes the Kronecker product `A (x) B` of shape `(ma*mb, na*nb)`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `LimitExceeded`).

### <a name="val-kronsum"></a>`kronsum`

```sml
val kronsum : 'a t * 'a t -> 'a t
```

`kronsum (a, b)` computes the Kronecker sum `A (+) B = A (x) I_nb + I_na (x) B` for square `a` and `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `InvalidDtype`, or `LimitExceeded`).

## Sparse Arithmetic, SpMV, SpMM, SpGEMM &amp; Norms

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a * 'a t -> 'a t
```

`scale (alpha, a)` multiplies all stored entries of `a` by scalar `alpha` (preserving pattern).

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a t -> 'a t
```

`neg a` negates all stored entries of `a`.

### <a name="val-add"></a>`add`

```sml
val add : 'a t * 'a t -> 'a t
```

`add (a, b)` computes sparse `A + B` preserving explicit zeros at the union of patterns.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-submat"></a>`subMat`

```sml
val subMat : 'a t * 'a t -> 'a t
```

`subMat (a, b)` computes sparse `A - B`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-axpby"></a>`axpby`

```sml
val axpby : {alpha : 'a, a : 'a t, beta : 'a, b : 'a t} -> 'a t
```

`axpby {alpha, a, beta, b}` computes `alpha * A + beta * B` via single-pass sparse merge.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axpby.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-axpby.a"></a>`a` | `'a t` |  |
| <a name="fld-axpby.beta"></a>`beta` | `'a` |  |
| <a name="fld-axpby.b"></a>`b` | `'a t` |  |

### <a name="val-hadamard"></a>`hadamard`

```sml
val hadamard : 'a t * 'a t -> 'a t
```

`hadamard (a, b)` computes the elementwise product `A .* B` over the intersection of patterns.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-matmul"></a>`matMul`

```sml
val matMul : 'a t * 'a t -> 'a t
```

`matMul (a, b)` computes sparse `A * B` via Gustavson O(flops) SpGEMM.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`).

### <a name="val-matmulwithlimits"></a>`matMulWithLimits`

```sml
val matMulWithLimits : SparseLimits.t -> 'a t * 'a t -> 'a t
```

`matMulWithLimits lim (a, b)` computes sparse `A * B` enforcing pre-allocation limit `#maxNnz lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`).

### <a name="val-matvec"></a>`matVec`

```sml
val matVec : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matVec (a, x)` computes `A * x` for 1-D `[cols a]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `x`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-matvect"></a>`matVecT`

```sml
val matVecT : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matVecT (a, y)` computes `A^T * y` for 1-D `[rows a]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `y`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-matvech"></a>`matVecH`

```sml
val matVecH : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matVecH (a, y)` computes conjugate-transposed `A^H * y` for 1-D `[rows a]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `y`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-matvecreal"></a>`matVecReal`

```sml
val matVecReal : f64 * RealVector.vector -> RealVector.vector
```

`matVecReal (a, x)` computes `A * x` directly over unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`).

### <a name="val-matvectreal"></a>`matVecTReal`

```sml
val matVecTReal : f64 * RealVector.vector -> RealVector.vector
```

`matVecTReal (a, y)` computes `A^T * y` directly over unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`).

### <a name="val-matmuldense"></a>`matMulDense`

```sml
val matMulDense : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matMulDense (a, x)` computes `A * X` for 2-D `[cols a, k]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `X`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-matmuldenset"></a>`matMulDenseT`

```sml
val matMulDenseT : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matMulDenseT (a, x)` computes `A^T * X` for 2-D `[rows a, k]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `X`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-matmuldenseh"></a>`matMulDenseH`

```sml
val matMulDenseH : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matMulDenseH (a, x)` computes `A^H * X` for 2-D `[rows a, k]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `X`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-normfro"></a>`normFro`

```sml
val normFro : 'a t -> real
```

`normFro a` computes the overflow-safe Frobenius norm `||A||_F`.

### <a name="val-norm1"></a>`norm1`

```sml
val norm1 : 'a t -> real
```

`norm1 a` computes the maximum absolute column sum `||A||_1`.

### <a name="val-norminf"></a>`normInf`

```sml
val normInf : 'a t -> real
```

`normInf a` computes the maximum absolute row sum `||A||_inf`.

### <a name="val-normmax"></a>`normMax`

```sml
val normMax : 'a t -> real
```

`normMax a` computes the maximum element modulus `max |A[i, j]|`.

### <a name="val-trace"></a>`trace`

```sml
val trace : 'a t -> 'a
```

`trace a` returns the sum of diagonal entries `sum_i A[i, i]`.

---

<sub>Generated by runedoc from lib/sparse/sparse\_mat\_sig.sml; do not edit.</sub>
