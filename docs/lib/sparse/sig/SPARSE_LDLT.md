# signature SPARSE_LDLT

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_LDLT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_ldlt\_sig.sml](../../../../lib/sparse/sparse_ldlt_sig.sml) |

## Synopsis

```sml
signature SPARSE_LDLT
structure SparseLdlt :> SPARSE_LDLT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseLdlt`](../str/SparseLdlt.md) | Sparse symmetric and Hermitian indefinite LDL^T / LDL^H factorization (`P A P^H = L D L^H`) with Davis 1x1 and Sparse Bunch-Kaufman / Duff-Reid 1x1 and 2x2 pivoting, exact Sylvester inertia, overflow-safe [`slogdet`](#val-slogdet), symbolic/numeric split, and optional iterative refinement. | [lib/sparse/sparse\_ldlt.sml](../../../../lib/sparse/sparse_ldlt.sml) |

Sparse symmetric and Hermitian indefinite LDL^T / LDL^H factorization
(`P A P^H = L D L^H`) with Davis 1x1 and Sparse Bunch-Kaufman / Duff-Reid
1x1 and 2x2 pivoting, exact Sylvester inertia, overflow-safe [`slogdet`](#val-slogdet),
symbolic/numeric split, and optional iterative refinement.

External equivalents: SuiteSparse `LDL`, HSL `MA57`, `QDLDL`, `SPRAL`,
SciPy linalg.ldl, R Matrix BunchKaufman, Julia LDLFactorizations.

## Interface

<pre>
signature SPARSE_LDLT =
sig
  datatype <a href="#type-mode">mode</a> =
      <a href="#con-ldltsimple">LdltSimple</a>
    | <a href="#con-ldltindefinite">LdltIndefinite</a>
  type <a href="#type-inertia">inertia</a> = {
    <a href="#fld-inertia.pos">pos</a> : int,
    <a href="#fld-inertia.zero">zero</a> : int,
    <a href="#fld-inertia.neg">neg</a> : int
  }
  type 'a <a href="#type-symbolic">symbolic</a>
  type 'a <a href="#type-factor">factor</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.mode">mode</a> : mode,
    <a href="#fld-options.ordering">ordering</a> : SparseOrder.ordering,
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
  val <a href="#val-nnzfactor">nnzFactor</a> : 'a factor -&gt; int
  val <a href="#val-perm">perm</a> : 'a factor -&gt; int vector
  val <a href="#val-inertia">inertia</a> : 'a factor -&gt; inertia
  val <a href="#val-slogdet">slogdet</a> : 'a factor -&gt; {<a href="#fld-slogdet.sign">sign</a> : 'a, <a href="#fld-slogdet.logabsdet">logabsdet</a> : real}
end
</pre>

### <a name="type-mode"></a>`mode`

```sml
datatype mode =
    LdltSimple
  | LdltIndefinite
```

Pivoting mode for sparse symmetric/Hermitian LDL^T / LDL^H factorization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ldltsimple"></a>`LdltSimple` |  | Davis 1x1 simplicial LDL^H without dynamic 2x2 pivoting. |
| <a name="con-ldltindefinite"></a>`LdltIndefinite` |  | Sparse Bunch-Kaufman 1x1 and 2x2 pivoting for indefinite systems. |

### <a name="type-inertia"></a>`inertia`

```sml
type inertia = {
  pos : int,
  zero : int,
  neg : int
}
```

Exact Sylvester inertia counts of the block-diagonal factor `D`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inertia.pos"></a>`pos` | `int` | Number of positive eigenvalues of `A`. |
| <a name="fld-inertia.zero"></a>`zero` | `int` | Number of zero eigenvalues of `A`. |
| <a name="fld-inertia.neg"></a>`neg` | `int` | Number of negative eigenvalues of `A`. |

### <a name="type-symbolic"></a>`symbolic`

```sml
type 'a symbolic
```

Opaque symbolic analysis handle reusable across numeric factorizations with identical pattern.

### <a name="type-factor"></a>`factor`

```sml
type 'a factor
```

Opaque numeric `L D L^H` factorization handle for `'a SparseMat.t`.

### <a name="type-options"></a>`options`

```sml
type options = {
  mode : mode,
  ordering : SparseOrder.ordering,
  pivTol : real,
  refineSteps : int,
  limits : SparseError.limits
}
```

Configuration options for sparse `L D L^H` analysis, factorization, and refinement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.mode"></a>`mode` | `mode` | Pivoting strategy ([`LdltSimple`](#con-ldltsimple) or [`LdltIndefinite`](#con-ldltindefinite)). |
| <a name="fld-options.ordering"></a>`ordering` | `SparseOrder.ordering` | Fill-reducing permutation ordering (`Amd` recommended). |
| <a name="fld-options.pivtol"></a>`pivTol` | `real` | Bunch-Kaufman pivot threshold in `[0.0, 1.0]`. |
| <a name="fld-options.refinesteps"></a>`refineSteps` | `int` | Number of iterative refinement sweeps after solve (`>= 0`). |
| <a name="fld-options.limits"></a>`limits` | `SparseError.limits` | Resource and fill-in limits (`maxFactorNnz`, etc.). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default options using [`LdltIndefinite`](#con-ldltindefinite), `Amd` ordering, and threshold `(1 + sqrt 17) / 8`.

### <a name="val-analyze"></a>`analyze`

```sml
val analyze : options -> 'a SparseMat.t -> 'a symbolic
```

`analyze opts a` performs symbolic ordering, elimination-tree, and fill analysis for `a`.

Validates dtype (`F64`, `F32`, `C128`, `C64`), squareness, finiteness,
symmetry/Hermiticity, and `maxFactorNnz` in `limits`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, `NotSquare`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, or `FillLimitExceeded`).

### <a name="val-factorize"></a>`factorize`

```sml
val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor
```

`factorize (sym, a)` computes the numeric `L D L^H` factorization reusing `sym`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, `SingularMatrix`, or `FillLimitExceeded`).

### <a name="val-refactor"></a>`refactor`

```sml
val refactor : 'a factor * 'a SparseMat.t -> 'a factor
```

`refactor (f, a)` re-factorizes `a` reusing the symbolic structure and options of `f`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, `SingularMatrix`, or `FillLimitExceeded`).

### <a name="val-solvevec"></a>`solveVec`

```sml
val solveVec : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveVec (f, b)` solves `A x = b` for a 1-D vector `b` using factor `f`.

Applies `refineSteps` sweeps of iterative refinement when configured.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-solvedense"></a>`solveDense`

```sml
val solveDense : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveDense (f, b)` solves `A X = B` for a 2-D matrix `B` using factor `f`.

Applies `refineSteps` sweeps of iterative refinement when configured.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`solve opts (a, b)` factorizes `a` and solves `A x = b` or `A X = B` in one call.

Accepts 1-D `[n]` or 2-D `[n, nrhs]` dense tensor `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) on invalid inputs, non-symmetry, singularity, or fill limits.

### <a name="val-nnzfactor"></a>`nnzFactor`

```sml
val nnzFactor : 'a factor -> int
```

`nnzFactor f` returns the total number of stored non-zeros in factors `L` and `D`.

### <a name="val-perm"></a>`perm`

```sml
val perm : 'a factor -> int vector
```

`perm f` returns the final fill-reducing and pivoting permutation `P` of `f`.

### <a name="val-inertia"></a>`inertia`

```sml
val inertia : 'a factor -> inertia
```

`inertia f` returns the exact Sylvester inertia `{pos, zero, neg}` of `A`.

### <a name="val-slogdet"></a>`slogdet`

```sml
val slogdet : 'a factor -> {sign : 'a, logabsdet : real}
```

`slogdet f` returns `{sign, logabsdet}` of `det A` without overflow or underflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slogdet.sign"></a>`sign` | `'a` |  |
| <a name="fld-slogdet.logabsdet"></a>`logabsdet` | `real` |  |

---

<sub>Generated by runedoc from lib/sparse/sparse\_ldlt\_sig.sml; do not edit.</sub>
