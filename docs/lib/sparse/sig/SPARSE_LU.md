# signature SPARSE_LU

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_LU**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_lu\_sig.sml](../../../../lib/sparse/sparse_lu_sig.sml) |

## Synopsis

```sml
signature SPARSE_LU
structure SparseLu :> SPARSE_LU
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseLu`](../str/SparseLu.md) | Unsymmetric sparse LU factorization (Gilbert-Peierls left-looking PAQ = LU with partial threshold pivoting and KLU-style BTF block-triangular LU). | [lib/sparse/sparse\_lu.sml](../../../../lib/sparse/sparse_lu.sml) |

Unsymmetric sparse LU factorization combining Gilbert-Peierls left-looking
sparse LU with partial threshold pivoting and KLU-style BTF block-triangular
decomposition, optional MC64/Ruiz equilibration, symbolic/numeric reuse,
iterative refinement, and Hager-Higham 1-norm condition estimation.

External equivalents: SciPy scipy.sparse.linalg.splu (SuperLU), SuiteSparse
UMFPACK and KLU, R Matrix::lu, Julia SuiteSparse.UMFPACK.lu and KLU.jl,
Eigen SparseLU.

## Interface

<pre>
signature SPARSE_LU =
sig
  type 'a <a href="#type-symbolic">symbolic</a>
  type 'a <a href="#type-factor">factor</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.ordering">ordering</a> : SparseOrder.ordering,
    <a href="#fld-options.btf">btf</a> : bool,
    <a href="#fld-options.equilibrate">equilibrate</a> : bool,
    <a href="#fld-options.pivtol">pivTol</a> : real,
    <a href="#fld-options.refinesteps">refineSteps</a> : int,
    <a href="#fld-options.limits">limits</a> : SparseError.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-analyze">analyze</a> : options -&gt; 'a SparseMat.t -&gt; 'a symbolic
  val <a href="#val-factorize">factorize</a> : 'a symbolic * 'a SparseMat.t -&gt; 'a factor
  val <a href="#val-refactor">refactor</a> : 'a factor * 'a SparseMat.t -&gt; 'a factor
  val <a href="#val-solvevec">solveVec</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solvedense">solveDense</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solve">solve</a> : options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solvet">solveT</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solveh">solveH</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nnzfactor">nnzFactor</a> : 'a factor -&gt; {<a href="#fld-nnzfactor.l">l</a> : int, <a href="#fld-nnzfactor.u">u</a> : int}
  val <a href="#val-btfblocks">btfBlocks</a> : 'a factor -&gt; int
  val <a href="#val-slogdet">slogdet</a> : 'a factor -&gt; {<a href="#fld-slogdet.sign">sign</a> : 'a, <a href="#fld-slogdet.logabsdet">logabsdet</a> : real}
  val <a href="#val-condest">condest</a> : 'a factor * 'a SparseMat.t -&gt; real
end
</pre>

### <a name="type-symbolic"></a>`symbolic`

```sml
type 'a symbolic
```

Symbolic LU analysis preserving sparsity pattern, BTF blocks, and column orderings.

### <a name="type-factor"></a>`factor`

```sml
type 'a factor
```

Numeric sparse LU factorization supporting forward, transpose, and adjoint solves.

### <a name="type-options"></a>`options`

```sml
type options = {
  ordering : SparseOrder.ordering,
  btf : bool,
  equilibrate : bool,
  pivTol : real,
  refineSteps : int,
  limits : SparseError.limits
}
```

Configuration options controlling ordering, BTF, scaling, pivoting, refinement, and limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.ordering"></a>`ordering` | `SparseOrder.ordering` | Fill-reducing column ordering applied to blocks. |
| <a name="fld-options.btf"></a>`btf` | `bool` | Enable Dulmage-Mendelsohn KLU block-triangular decomposition. |
| <a name="fld-options.equilibrate"></a>`equilibrate` | `bool` | Enable MC64/Ruiz row and column equilibration before factoring. |
| <a name="fld-options.pivtol"></a>`pivTol` | `real` | Partial threshold pivoting factor in `[0.0, 1.0]`. |
| <a name="fld-options.refinesteps"></a>`refineSteps` | `int` | Number of iterative refinement steps per solve. |
| <a name="fld-options.limits"></a>`limits` | `SparseError.limits` | Resource and factor fill-in limits. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default options: `Colamd`, `btf = true`, `equilibrate = true`, `pivTol = 0.1`, `refineSteps = 1`.

### <a name="val-analyze"></a>`analyze`

```sml
val analyze : options -> 'a SparseMat.t -> 'a symbolic
```

`analyze opts a` performs symbolic LU analysis of square matrix `a`.

Validates finite values and computes BTF blocks and fill-reducing orderings
for `F64`, `F32`, `C128`, and `C64` matrices.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `InvalidOption`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-factorize"></a>`factorize`

```sml
val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor
```

`factorize (sym, a)` computes the numeric sparse LU factorization using symbolic analysis `sym`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `PatternMismatch`, `NonFiniteInput`, `SingularMatrix`, or `FillLimitExceeded`).

### <a name="val-refactor"></a>`refactor`

```sml
val refactor : 'a factor * 'a SparseMat.t -> 'a factor
```

`refactor (fac, a)` updates the numeric LU factorization for a matrix `a` sharing `fac`'s pattern.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `PatternMismatch`, `NonFiniteInput`, `SingularMatrix`, or `FillLimitExceeded`).

### <a name="val-solvevec"></a>`solveVec`

```sml
val solveVec : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveVec (fac, b)` solves `A x = b` for 1-D right-hand side vector `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-solvedense"></a>`solveDense`

```sml
val solveDense : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveDense (fac, b)` solves `A X = B` for 2-D multi-RHS dense matrix `B`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`solve opts (a, b)` analyzes, factorizes, and solves `A x = b` for 1-D or 2-D `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) on invalid options, pattern, singularity, fill limit, or dimensions.

### <a name="val-solvet"></a>`solveT`

```sml
val solveT : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveT (fac, b)` solves transposed system `A^T x = b` for 1-D or 2-D `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-solveh"></a>`solveH`

```sml
val solveH : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveH (fac, b)` solves conjugate-transposed system `A^H x = b` for 1-D or 2-D `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-nnzfactor"></a>`nnzFactor`

```sml
val nnzFactor : 'a factor -> {l : int, u : int}
```

`nnzFactor fac` returns `{l, u}` nonzeros across all factored `L` and `U` blocks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nnzfactor.l"></a>`l` | `int` |  |
| <a name="fld-nnzfactor.u"></a>`u` | `int` |  |

### <a name="val-btfblocks"></a>`btfBlocks`

```sml
val btfBlocks : 'a factor -> int
```

`btfBlocks fac` returns the number of Dulmage-Mendelsohn BTF diagonal blocks (`1` if `btf = false`).

### <a name="val-slogdet"></a>`slogdet`

```sml
val slogdet : 'a factor -> {sign : 'a, logabsdet : real}
```

`slogdet fac` returns overflow-safe `{sign, logabsdet}` of `det(A)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slogdet.sign"></a>`sign` | `'a` |  |
| <a name="fld-slogdet.logabsdet"></a>`logabsdet` | `real` |  |

### <a name="val-condest"></a>`condest`

```sml
val condest : 'a factor * 'a SparseMat.t -> real
```

`condest (fac, a)` estimates the 1-norm condition number `kappa_1(A)` via [`LinearOp.onenormest`](../sig/LINEAR_OP.md#val-onenormest).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`, or `NonFiniteInput`).

---

<sub>Generated by runedoc from lib/sparse/sparse\_lu\_sig.sml; do not edit.</sub>
