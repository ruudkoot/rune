# signature SPARSE_DIRECT

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_DIRECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_direct\_sig.sml](../../../../lib/sparse/sparse_direct_sig.sml) |

## Synopsis

```sml
signature SPARSE_DIRECT
structure SparseDirect :> SPARSE_DIRECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseDirect`](../str/SparseDirect.md) | Unified direct sparse solver dispatcher selecting among SparseChol, SparseLdlt, SparseLu, and SparseQr with SparseBackend F64 solve hooks. | [lib/sparse/sparse\_direct.sml](../../../../lib/sparse/sparse_direct.sml) |

Unified direct sparse solver dispatcher selecting among Supernodal Cholesky
([`SparseChol`](../str/SparseChol.md)), indefinite Bunch-Kaufman LDL^H ([`SparseLdlt`](../str/SparseLdlt.md)), Gilbert-Peierls
and KLU BTF-LU ([`SparseLu`](../str/SparseLu.md)), and sparse Householder QR ([`SparseQr`](../str/SparseQr.md)), with
optional [`SparseBackend`](../str/SparseBackend.md) F64 solve hooks and 1-norm condition estimation.

External equivalents: SciPy scipy.sparse.linalg.spsolve, MATLAB mldivide,
Julia LinearAlgebra backslash on SparseMatrixCSC.

## Interface

<pre>
signature SPARSE_DIRECT =
sig
  datatype <a href="#type-method">method</a> =
      <a href="#con-auto">Auto</a>
    | <a href="#con-chol">Chol</a>
    | <a href="#con-ldlt">Ldlt</a>
    | <a href="#con-lu">Lu</a>
    | <a href="#con-qr">Qr</a>
  type 'a <a href="#type-factor">factor</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.ordering">ordering</a> : SparseOrder.ordering,
    <a href="#fld-options.btf">btf</a> : bool,
    <a href="#fld-options.equilibrate">equilibrate</a> : bool,
    <a href="#fld-options.pivtol">pivTol</a> : real,
    <a href="#fld-options.refinesteps">refineSteps</a> : int,
    <a href="#fld-options.limits">limits</a> : SparseError.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-factorize">factorize</a> : options -&gt; 'a SparseMat.t -&gt; 'a factor
  val <a href="#val-solvewith">solveWith</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solve">solve</a> : options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-condest">condest</a> : 'a SparseMat.t -&gt; real
end
</pre>

### <a name="type-method"></a>`method`

```sml
datatype method =
    Auto
  | Chol
  | Ldlt
  | Lu
  | Qr
```

Direct factorization method selection strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-auto"></a>`Auto` |  | Automatically choose QR (rectangular), Chol with LDL^H fallback (HPD), or LU. |
| <a name="con-chol"></a>`Chol` |  | Symmetric/Hermitian positive-definite sparse Cholesky ([`SparseChol`](../str/SparseChol.md)). |
| <a name="con-ldlt"></a>`Ldlt` |  | Symmetric/Hermitian indefinite Bunch-Kaufman LDL^H ([`SparseLdlt`](../str/SparseLdlt.md)). |
| <a name="con-lu"></a>`Lu` |  | Unsymmetric Gilbert-Peierls / KLU BTF-LU ([`SparseLu`](../str/SparseLu.md)). |
| <a name="con-qr"></a>`Qr` |  | Left-looking sparse Householder QR ([`SparseQr`](../str/SparseQr.md)). |

### <a name="type-factor"></a>`factor`

```sml
type 'a factor
```

Opaque direct factorization handle wrapping the selected solver's factor.

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  ordering : SparseOrder.ordering,
  btf : bool,
  equilibrate : bool,
  pivTol : real,
  refineSteps : int,
  limits : SparseError.limits
}
```

Configuration options controlling method dispatch, ordering, BTF, scaling, pivoting, and limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Factorization method ([`Auto`](#con-auto), [`Chol`](#con-chol), [`Ldlt`](#con-ldlt), [`Lu`](#con-lu), or [`Qr`](#con-qr)). |
| <a name="fld-options.ordering"></a>`ordering` | `SparseOrder.ordering` | Fill-reducing permutation ordering ([`SparseOrder.Amd`](../sig/SPARSE_ORDER.md#con-amd) default). |
| <a name="fld-options.btf"></a>`btf` | `bool` | Enable Dulmage-Mendelsohn BTF blocks when using [`SparseLu`](../str/SparseLu.md). |
| <a name="fld-options.equilibrate"></a>`equilibrate` | `bool` | Enable MC64/Ruiz scaling when using [`SparseLu`](../str/SparseLu.md). |
| <a name="fld-options.pivtol"></a>`pivTol` | `real` | Pivoting threshold in `[0.0, 1.0]` for [`SparseLdlt`](../str/SparseLdlt.md) and [`SparseLu`](../str/SparseLu.md). |
| <a name="fld-options.refinesteps"></a>`refineSteps` | `int` | Number of iterative refinement sweeps (`>= 0`). |
| <a name="fld-options.limits"></a>`limits` | `SparseError.limits` | Resource and factor fill-in limits (`maxFactorNnz`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default direct solver options ([`Auto`](#con-auto), `Amd`, `btf = true`, `equilibrate = true`, `pivTol = 0.1`, `refineSteps = 1`).

### <a name="val-factorize"></a>`factorize`

```sml
val factorize : options -> 'a SparseMat.t -> 'a factor
```

`factorize opts a` chooses or applies the configured direct factorization to `a`.

In [`Auto`](#con-auto) mode, rectangular matrices (`rows <> cols`) use [`Qr`](#con-qr), square
symmetric/Hermitian matrices with strictly positive diagonal try [`Chol`](#con-chol)
and fall back to [`Ldlt`](#con-ldlt) on `NotPositiveDefinite`, and remaining square
matrices use [`Lu`](#con-lu).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) on invalid options, unsupported dtype,
non-finite inputs, resource limits, structural mismatches, or singularity.

### <a name="val-solvewith"></a>`solveWith`

```sml
val solveWith : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveWith (fac, b)` solves `A x = b` or least-squares using existing factor `fac`.

Accepts 1-D `[m]` or 2-D `[m, nrhs]` dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) right-hand side `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`,
`NonFiniteInput`, or `SingularMatrix`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`solve opts (a, b)` solves `A x = b` directly, consulting [`SparseBackend`](../str/SparseBackend.md) F64 hooks first.

Checks `cholSolveF64`, `luSolveF64`, or `qrSolveF64` from
`SparseBackend.currentBackend ()` for 1-D `F64` systems meeting `minNnz`
and `minFlops`, falling back to `solveWith (factorize opts a, b)`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) on invalid inputs, limits, or singularity.

### <a name="val-condest"></a>`condest`

```sml
val condest : 'a SparseMat.t -> real
```

`condest a` estimates the 1-norm condition number `kappa_1(A)` via [`SparseLu`](../str/SparseLu.md) and [`LinearOp.onenormest`](../sig/LINEAR_OP.md#val-onenormest).

Returns `0.0` for `0 x 0` matrices and [`Real.posInf`](../../basis/sig/REAL.md#val-posinf) for singular or zero matrices.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, or `NonFiniteInput`).

---

<sub>Generated by runedoc from lib/sparse/sparse\_direct\_sig.sml; do not edit.</sub>
