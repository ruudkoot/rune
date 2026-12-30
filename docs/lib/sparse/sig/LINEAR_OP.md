# signature LINEAR_OP

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **LINEAR_OP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/sparse/linear\_op\_sig.sml](../../../../lib/sparse/linear_op_sig.sml) |

## Synopsis

```sml
signature LINEAR_OP
structure LinearOp :> LINEAR_OP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LinearOp`](../str/LinearOp.md) | Matrix-free algebraic linear operators (`'a LinearOp.t`) unifying sparse matrices, dense matrices, diagonal operators, function callbacks, and Higham-Tisseur block 1-norm estimation ([`onenormest`](#val-onenormest)). | [lib/sparse/linear\_op.sml](../../../../lib/sparse/linear_op.sml) |

Matrix-free algebraic linear operators (`'a LinearOp.t`) unifying sparse
matrices, dense matrices, diagonal operators, function callbacks, and
Higham-Tisseur block 1-norm estimation ([`onenormest`](#val-onenormest)).

**Equivalents** SciPy `scipy.sparse.linalg.LinearOperator` / [`onenormest`](#val-onenormest),
Julia `LinearMaps.LinearMap`, Eigen matrix-free wrappers.

## Interface

<pre>
signature LINEAR_OP =
sig
  type 'a <a href="#type-t">t</a>
  val <a href="#val-shape">shape</a> : 'a t -&gt; int * int
  val <a href="#val-rows">rows</a> : 'a t -&gt; int
  val <a href="#val-cols">cols</a> : 'a t -&gt; int
  val <a href="#val-dtype">dtype</a> : 'a t -&gt; 'a TensorDtype.dtype
  val <a href="#val-matvec">matvec</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-rmatvec">rmatvec</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-matmat">matmat</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-rmatmat">rmatmat</a> : 'a t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-fromfn">fromFn</a> : 'a TensorDtype.dtype -&gt; {
    <a href="#fld-fromfn.shape">shape</a> : int * int,
    <a href="#fld-fromfn.matvec">matvec</a> : 'a Tensor.t -&gt; 'a Tensor.t,
    <a href="#fld-fromfn.rmatvec">rmatvec</a> : ('a Tensor.t -&gt; 'a Tensor.t) option,
    <a href="#fld-fromfn.matmat">matmat</a> : ('a Tensor.t -&gt; 'a Tensor.t) option,
    <a href="#fld-fromfn.rmatmat">rmatmat</a> : ('a Tensor.t -&gt; 'a Tensor.t) option
  } -&gt; 'a t
  val <a href="#val-fromsparse">fromSparse</a> : 'a SparseMat.t -&gt; 'a t
  val <a href="#val-fromdense">fromDense</a> : 'a Tensor.t -&gt; 'a t
  val <a href="#val-fromdiag">fromDiag</a> : 'a Tensor.t -&gt; 'a t
  val <a href="#val-identity">identity</a> : 'a TensorDtype.dtype -&gt; int -&gt; 'a t
  val <a href="#val-zero">zero</a> : 'a TensorDtype.dtype -&gt; int * int -&gt; 'a t
  val <a href="#val-add">add</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-sub">sub</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-scale">scale</a> : 'a * 'a t -&gt; 'a t
  val <a href="#val-neg">neg</a> : 'a t -&gt; 'a t
  val <a href="#val-compose">compose</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-transpose">transpose</a> : 'a t -&gt; 'a t
  val <a href="#val-adjoint">adjoint</a> : 'a t -&gt; 'a t
  val <a href="#val-pow">pow</a> : 'a t * int -&gt; 'a t
  val <a href="#val-shift">shift</a> : 'a t * 'a -&gt; 'a t
  val <a href="#val-normaleq">normalEq</a> : 'a t -&gt; 'a t
  val <a href="#val-onenormest">onenormest</a> : {<a href="#fld-onenormest.t">t</a> : int, <a href="#fld-onenormest.maxiter">maxIter</a> : int, <a href="#fld-onenormest.seed">seed</a> : Word64.word} -&gt; 'a t -&gt; real
end
</pre>

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Matrix-free linear operator acting on `'a Tensor.t` vectors and dense blocks.

### <a name="val-shape"></a>`shape`

```sml
val shape : 'a t -> int * int
```

`shape m` returns `(rows m, cols m)`.

### <a name="val-rows"></a>`rows`

```sml
val rows : 'a t -> int
```

`rows m` returns the number of output rows of `m`.

### <a name="val-cols"></a>`cols`

```sml
val cols : 'a t -> int
```

`cols m` returns the number of input columns of `m`.

### <a name="val-dtype"></a>`dtype`

```sml
val dtype : 'a t -> 'a TensorDtype.dtype
```

`dtype m` returns the scalar [`TensorDtype.dtype`](../../tensor/sig/TENSOR_DTYPE.md#type-dtype) witness of `m`.

### <a name="val-matvec"></a>`matvec`

```sml
val matvec : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matvec (m, x)` applies `m` to 1-D vector `x` of length `cols m`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-rmatvec"></a>`rmatvec`

```sml
val rmatvec : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`rmatvec (m, y)` applies the adjoint `m^H` (`m^T` for real) to 1-D `y` of length `rows m`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch`, `InvalidDtype`, or `UnsupportedOperation`).

### <a name="val-matmat"></a>`matmat`

```sml
val matmat : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`matmat (m, x)` applies `m` to 2-D `[cols m, k]` matrix `x`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-rmatmat"></a>`rmatmat`

```sml
val rmatmat : 'a t * 'a Tensor.t -> 'a Tensor.t
```

`rmatmat (m, y)` applies the adjoint `m^H` to 2-D `[rows m, k]` matrix `y`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch`, `InvalidDtype`, or `UnsupportedOperation`).

### <a name="val-fromfn"></a>`fromFn`

```sml
val fromFn : 'a TensorDtype.dtype -> {
  shape : int * int,
  matvec : 'a Tensor.t -> 'a Tensor.t,
  rmatvec : ('a Tensor.t -> 'a Tensor.t) option,
  matmat : ('a Tensor.t -> 'a Tensor.t) option,
  rmatmat : ('a Tensor.t -> 'a Tensor.t) option
} -> 'a t
```

`fromFn dt spec` constructs a matrix-free linear operator from callback functions.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) if [`shape`](#val-shape) dimensions are negative or exceed limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfn.shape"></a>`shape` | `int * int` |  |
| <a name="fld-fromfn.matvec"></a>`matvec` | `'a Tensor.t -> 'a Tensor.t` |  |
| <a name="fld-fromfn.rmatvec"></a>`rmatvec` | `('a Tensor.t -> 'a Tensor.t) option` |  |
| <a name="fld-fromfn.matmat"></a>`matmat` | `('a Tensor.t -> 'a Tensor.t) option` |  |
| <a name="fld-fromfn.rmatmat"></a>`rmatmat` | `('a Tensor.t -> 'a Tensor.t) option` |  |

### <a name="val-fromsparse"></a>`fromSparse`

```sml
val fromSparse : 'a SparseMat.t -> 'a t
```

`fromSparse a` wraps sparse matrix `a` as a `'a LinearOp.t`.

### <a name="val-fromdense"></a>`fromDense`

```sml
val fromDense : 'a Tensor.t -> 'a t
```

`fromDense a` wraps rank-2 dense tensor `a` as a `'a LinearOp.t`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch`) if `a` is not rank-2.

### <a name="val-fromdiag"></a>`fromDiag`

```sml
val fromDiag : 'a Tensor.t -> 'a t
```

`fromDiag d` constructs a square diagonal operator from 1-D tensor `d`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch`) if `d` is not rank-1.

### <a name="val-identity"></a>`identity`

```sml
val identity : 'a TensorDtype.dtype -> int -> 'a t
```

`identity dt n` constructs the `n x n` identity linear operator of dtype `dt`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`).

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a TensorDtype.dtype -> int * int -> 'a t
```

`zero dt (rows, cols)` constructs the `rows x cols` zero linear operator of dtype `dt`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `LimitExceeded`).

### <a name="val-add"></a>`add`

```sml
val add : 'a t * 'a t -> 'a t
```

`add (a, b)` constructs the operator sum `a + b`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a t * 'a t -> 'a t
```

`sub (a, b)` constructs the operator difference `a - b`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a * 'a t -> 'a t
```

`scale (alpha, m)` constructs the scalar-multiplied operator `alpha * m`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`NonFiniteInput`) if `alpha` is non-finite.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a t -> 'a t
```

`neg m` constructs the negated operator `-m`.

### <a name="val-compose"></a>`compose`

```sml
val compose : 'a t * 'a t -> 'a t
```

`compose (a, b)` constructs the composition `a o b` (`x |-> a (b x)`).

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`DimensionMismatch` or `InvalidDtype`).

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a t -> 'a t
```

`transpose m` returns the transpose operator `m^T`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`UnsupportedOperation`) if `m` has no adjoint.

### <a name="val-adjoint"></a>`adjoint`

```sml
val adjoint : 'a t -> 'a t
```

`adjoint m` returns the conjugate-transpose operator `m^H` (`m^T` on real operators).

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`UnsupportedOperation`) if `m` has no adjoint.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a t * int -> 'a t
```

`pow (m, k)` constructs the `k`\-th power `m^k` for square `m` and `k >= 0`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`NotSquare` or `InvalidOption`).

### <a name="val-shift"></a>`shift`

```sml
val shift : 'a t * 'a -> 'a t
```

`shift (m, sigma)` constructs the shifted square operator `m - sigma * I`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`NotSquare`, `InvalidDtype`, or `NonFiniteInput`).

### <a name="val-normaleq"></a>`normalEq`

```sml
val normalEq : 'a t -> 'a t
```

`normalEq m` constructs the Hermitian normal-equations operator `m^H * m`.

### <a name="val-onenormest"></a>`onenormest`

```sml
val onenormest : {t : int, maxIter : int, seed : Word64.word} -> 'a t -> real
```

`onenormest {t, maxIter, seed} m` estimates `||m||_1` via the Higham-Tisseur block algorithm.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidOption`, `InvalidDtype`, `NonFiniteInput`, or `UnsupportedOperation`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onenormest.t"></a>`t` | `int` |  |
| <a name="fld-onenormest.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-onenormest.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/sparse/linear\_op\_sig.sml; do not edit.</sub>
