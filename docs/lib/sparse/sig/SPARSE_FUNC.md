# signature SPARSE_FUNC

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_FUNC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_func\_sig.sml](../../../../lib/sparse/sparse_func_sig.sml) |

## Synopsis

```sml
signature SPARSE_FUNC
structure SparseFunc :> SPARSE_FUNC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseFunc`](../str/SparseFunc.md) | Sparse matrix exponential action ([`expmv`](#val-expmv) via Al-Mohy and Higham 2011) and Krylov matrix-function action `f(t A) v` ([`Exp`](#con-exp), [`Phi`](#con-phi), [`Sqrt`](#con-sqrt), [`CosSqrt`](#con-cossqrt), [`SincSqrt`](#con-sincsqrt), and [`Custom`](#con-custom)). | [lib/sparse/sparse\_func.sml](../../../../lib/sparse/sparse_func.sml) |

Sparse matrix exponential action ([`expmv`](#val-expmv) via Al-Mohy and Higham 2011)
and Krylov matrix-function action `f(t A) v` ([`Exp`](#con-exp), [`Phi`](#con-phi), [`Sqrt`](#con-sqrt),
[`CosSqrt`](#con-cossqrt), [`SincSqrt`](#con-sincsqrt), and [`Custom`](#con-custom)) across `F64`, `F32`, `C128`, and `C64`.

External equivalents: SciPy scipy.sparse.linalg.expm\_multiply, Expokit,
SLEPc MFN, Julia ExponentialUtilities.jl and KrylovKit.expintegrator.

## Interface

<pre>
signature SPARSE_FUNC =
sig
  datatype <a href="#type-mat_fn">mat_fn</a> =
      <a href="#con-exp">Exp</a>
    | <a href="#con-phi">Phi</a> of int
    | <a href="#con-sqrt">Sqrt</a>
    | <a href="#con-cossqrt">CosSqrt</a>
    | <a href="#con-sincsqrt">SincSqrt</a>
    | <a href="#con-custom">Custom</a> of Tensor.c128 -&gt; Tensor.c128
  type <a href="#type-expmv_options">expmv_options</a> = {
    <a href="#fld-expmv_options.tol">tol</a> : real,
    <a href="#fld-expmv_options.traceshift">traceShift</a> : bool,
    <a href="#fld-expmv_options.seed">seed</a> : Word64.word
  }
  type <a href="#type-action_options">action_options</a> = {
    <a href="#fld-action_options.tol">tol</a> : real,
    <a href="#fld-action_options.krylovdim">krylovDim</a> : int,
    <a href="#fld-action_options.maxrestarts">maxRestarts</a> : int,
    <a href="#fld-action_options.seed">seed</a> : Word64.word
  }
  val <a href="#val-defaultexpmvoptions">defaultExpmvOptions</a> : expmv_options
  val <a href="#val-defaultactionoptions">defaultActionOptions</a> : action_options
  val <a href="#val-expmv">expmv</a> : expmv_options -&gt; {<a href="#fld-expmv.a">a</a> : 'a SparseMat.t, <a href="#fld-expmv.t">t</a> : real, <a href="#fld-expmv.v">v</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-expmvop">expmvOp</a> : expmv_options -&gt; {<a href="#fld-expmvop.a">a</a> : 'a LinearOp.t, <a href="#fld-expmvop.trace">trace</a> : 'a option, <a href="#fld-expmvop.t">t</a> : real, <a href="#fld-expmvop.v">v</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-expmvmulti">expmvMulti</a> : expmv_options -&gt; {<a href="#fld-expmvmulti.a">a</a> : 'a SparseMat.t, <a href="#fld-expmvmulti.t">t</a> : real, <a href="#fld-expmvmulti.b">b</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-expmvgrid">expmvGrid</a> : expmv_options -&gt; {<a href="#fld-expmvgrid.a">a</a> : 'a SparseMat.t, <a href="#fld-expmvgrid.t0">t0</a> : real, <a href="#fld-expmvgrid.t1">t1</a> : real, <a href="#fld-expmvgrid.numsteps">numSteps</a> : int, <a href="#fld-expmvgrid.v">v</a> : 'a Tensor.t} -&gt; 'a Tensor.t list
  val <a href="#val-action">action</a> : action_options -&gt; {<a href="#fld-action.a">a</a> : 'a LinearOp.t, <a href="#fld-action.func">func</a> : mat_fn, <a href="#fld-action.t">t</a> : real, <a href="#fld-action.v">v</a> : 'a Tensor.t} -&gt; {
    result : 'a Tensor.t,
    errorEst : real,
    matvecs : int,
    converged : bool
  }
end
</pre>

### <a name="type-mat_fn"></a>`mat_fn`

```sml
datatype mat_fn =
    Exp
  | Phi of int
  | Sqrt
  | CosSqrt
  | SincSqrt
  | Custom of Tensor.c128 -> Tensor.c128
```

Matrix function selector for Krylov action `f(t A) v`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exp"></a>`Exp` |  | Matrix exponential `exp(t A) v`. |
| <a name="con-phi"></a>`Phi` | `int` | Exponential integrator `phi_k(t A) v` for `k >= 0`. |
| <a name="con-sqrt"></a>`Sqrt` |  | Principal matrix square root `sqrt(t A) v`. |
| <a name="con-cossqrt"></a>`CosSqrt` |  | Cosine of square root `cos(t sqrt(A)) v`. |
| <a name="con-sincsqrt"></a>`SincSqrt` |  | Unnormalized sinc of square root `sinc(t sqrt(A)) v`. |
| <a name="con-custom"></a>`Custom` | `Tensor.c128 -> Tensor.c128` | User-supplied dense function applied to `[m, m]` projected `t H_m`. |

### <a name="type-expmv_options"></a>`expmv_options`

```sml
type expmv_options = {
  tol : real,
  traceShift : bool,
  seed : Word64.word
}
```

Configuration options for Al-Mohy-Higham [`expmv`](#val-expmv) routines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expmv_options.tol"></a>`tol` | `real` | Backward error and series truncation tolerance (`>= 0.0`). |
| <a name="fld-expmv_options.traceshift"></a>`traceShift` | `bool` | Shift `A` by `(tr(A) / n) * I` to reduce 1-norm before scaling. |
| <a name="fld-expmv_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed passed to [`LinearOp.onenormest`](../sig/LINEAR_OP.md#val-onenormest). |

### <a name="type-action_options"></a>`action_options`

```sml
type action_options = {
  tol : real,
  krylovDim : int,
  maxRestarts : int,
  seed : Word64.word
}
```

Configuration options for Krylov `f(t A) v` action.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-action_options.tol"></a>`tol` | `real` | Relative error estimate target (`>= 0.0`). |
| <a name="fld-action_options.krylovdim"></a>`krylovDim` | `int` | Maximum Arnoldi basis dimension per cycle (`>= 1`). |
| <a name="fld-action_options.maxrestarts"></a>`maxRestarts` | `int` | Maximum adaptive restarts or substeps (`>= 1`). |
| <a name="fld-action_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed. |

### <a name="val-defaultexpmvoptions"></a>`defaultExpmvOptions`

```sml
val defaultExpmvOptions : expmv_options
```

Default [`expmv`](#val-expmv) options (`tol = 1e-12`, `traceShift = true`).

### <a name="val-defaultactionoptions"></a>`defaultActionOptions`

```sml
val defaultActionOptions : action_options
```

Default [`action`](#val-action) options (`tol = 1e-10`, `krylovDim = 30`, `maxRestarts = 20`).

### <a name="val-expmv"></a>`expmv`

```sml
val expmv : expmv_options -> {a : 'a SparseMat.t, t : real, v : 'a Tensor.t} -> 'a Tensor.t
```

`expmv opts {a, t, v}` computes `exp(t A) v` without forming dense `exp(t A)`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expmv.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-expmv.t"></a>`t` | `real` |  |
| <a name="fld-expmv.v"></a>`v` | `'a Tensor.t` |  |

### <a name="val-expmvop"></a>`expmvOp`

```sml
val expmvOp : expmv_options -> {a : 'a LinearOp.t, trace : 'a option, t : real, v : 'a Tensor.t} -> 'a Tensor.t
```

`expmvOp opts {a, trace, t, v}` computes `exp(t a) v` for matrix-free `'a LinearOp.t`.

When `trace = SOME tr`, shifts `a` by `(tr / n) * I` before estimating norms.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expmvop.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-expmvop.trace"></a>`trace` | `'a option` |  |
| <a name="fld-expmvop.t"></a>`t` | `real` |  |
| <a name="fld-expmvop.v"></a>`v` | `'a Tensor.t` |  |

### <a name="val-expmvmulti"></a>`expmvMulti`

```sml
val expmvMulti : expmv_options -> {a : 'a SparseMat.t, t : real, b : 'a Tensor.t} -> 'a Tensor.t
```

`expmvMulti opts {a, t, b}` computes `exp(t A) B` for rank-2 `[n, k]` dense matrix `B`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expmvmulti.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-expmvmulti.t"></a>`t` | `real` |  |
| <a name="fld-expmvmulti.b"></a>`b` | `'a Tensor.t` |  |

### <a name="val-expmvgrid"></a>`expmvGrid`

```sml
val expmvGrid : expmv_options -> {a : 'a SparseMat.t, t0 : real, t1 : real, numSteps : int, v : 'a Tensor.t} -> 'a Tensor.t list
```

`expmvGrid opts {a, t0, t1, numSteps, v}` evaluates `exp(t_j A) v` on `numSteps` equispaced times `t0 .. t1`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expmvgrid.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-expmvgrid.t0"></a>`t0` | `real` |  |
| <a name="fld-expmvgrid.t1"></a>`t1` | `real` |  |
| <a name="fld-expmvgrid.numsteps"></a>`numSteps` | `int` |  |
| <a name="fld-expmvgrid.v"></a>`v` | `'a Tensor.t` |  |

### <a name="val-action"></a>`action`

```sml
val action : action_options -> {a : 'a LinearOp.t, func : mat_fn, t : real, v : 'a Tensor.t} -> {
  result : 'a Tensor.t,
  errorEst : real,
  matvecs : int,
  converged : bool
}
```

`action opts {a, func, t, v}` approximates `f(t A) v` via Arnoldi Krylov projection.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-action.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-action.func"></a>`func` | `mat_fn` |  |
| <a name="fld-action.t"></a>`t` | `real` |  |
| <a name="fld-action.v"></a>`v` | `'a Tensor.t` |  |

---

<sub>Generated by runedoc from lib/sparse/sparse\_func\_sig.sml; do not edit.</sub>
