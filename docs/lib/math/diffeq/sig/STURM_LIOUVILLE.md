# signature STURM_LIOUVILLE

[Differential and Integral Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STURM_LIOUVILLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/diffeq/sturm\_liouville\_sig.sml](../../../../../lib/math/diffeq/sturm_liouville_sig.sml) |

## Synopsis

```sml
signature STURM_LIOUVILLE
structure SturmLiouville :> STURM_LIOUVILLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SturmLiouville`](../str/SturmLiouville.md) | Regular and singular Sturm-Liouville eigenvalue problems `-(p(x) y')' + q(x) y = lambda * w(x) * y` via Pryce scaled Prufer angle shooting, interior split-point matching, asymptotic singular-endpoint truncation, and L2-normalized eigenfunctions. | [lib/math/diffeq/sturm\_liouville.sml](../../../../../lib/math/diffeq/sturm_liouville.sml) |

Regular and singular Sturm-Liouville eigenvalue problems
`-(p(x) y')' + q(x) y = lambda * w(x) * y` via Pryce scaled Prufer angle
shooting.

Tracks exact eigenvalue index `k = 0, 1, 2, ...` via the Sturm oscillation
theorem, supports interior matching, asymptotic truncation of finite and
infinite singular endpoints, and returns L2-normalized eigenfunctions.

**Equivalents** NAG Mark 31.1 `D02` (`d02ka`, `d02kd`, `d02ke`); Pryce
`SL02F`/`SLEIGN2`.

## Contents

[Endpoint, problem, and result types](#endpoint-problem-and-result-types)

## Interface

<pre>
signature STURM_LIOUVILLE =
sig
  datatype <a href="#type-endpoint">endpoint</a> =
      <a href="#con-finite">Finite</a> of real
    | <a href="#con-neginf">NegInf</a>
    | <a href="#con-posinf">PosInf</a>
  datatype <a href="#type-endpoint_bc">endpoint_bc</a> =
      <a href="#con-regular">Regular</a> of {<a href="#fld-regular.alpha">alpha</a> : real, <a href="#fld-regular.beta">beta</a> : real}
    | <a href="#con-singularauto">SingularAuto</a>
    | <a href="#con-singulartruncated">SingularTruncated</a> of {<a href="#fld-singulartruncated.cutoff">cutoff</a> : real}
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.p">p</a> : real -&gt; real,
    <a href="#fld-problem.q">q</a> : real -&gt; real,
    <a href="#fld-problem.w">w</a> : real -&gt; real,
    <a href="#fld-problem.a">a</a> : endpoint,
    <a href="#fld-problem.b">b</a> : endpoint,
    <a href="#fld-problem.bca">bcA</a> : endpoint_bc,
    <a href="#fld-problem.bcb">bcB</a> : endpoint_bc
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.tol">tol</a> : real,
    <a href="#fld-options.splitpoint">splitPoint</a> : real option,
    <a href="#fld-options.initialbracket">initialBracket</a> : (real * real) option,
    <a href="#fld-options.outputnodes">outputNodes</a> : int,
    <a href="#fld-options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-eigenvalue_result">eigenvalue_result</a> = {
    <a href="#fld-eigenvalue_result.index">index</a> : int,
    <a href="#fld-eigenvalue_result.lambda">lambda</a> : real,
    <a href="#fld-eigenvalue_result.esterror">estError</a> : real,
    <a href="#fld-eigenvalue_result.matchpoint">matchPoint</a> : real,
    <a href="#fld-eigenvalue_result.trunca">truncA</a> : real,
    <a href="#fld-eigenvalue_result.truncb">truncB</a> : real,
    <a href="#fld-eigenvalue_result.iterations">iterations</a> : int,
    <a href="#fld-eigenvalue_result.converged">converged</a> : bool
  }
  type <a href="#type-eigenpair_result">eigenpair_result</a> = {
    <a href="#fld-eigenpair_result.index">index</a> : int,
    <a href="#fld-eigenpair_result.lambda">lambda</a> : real,
    <a href="#fld-eigenpair_result.esterror">estError</a> : real,
    <a href="#fld-eigenpair_result.matchpoint">matchPoint</a> : real,
    <a href="#fld-eigenpair_result.trunca">truncA</a> : real,
    <a href="#fld-eigenpair_result.truncb">truncB</a> : real,
    <a href="#fld-eigenpair_result.xs">xs</a> : RealVector.vector,
    <a href="#fld-eigenpair_result.ys">ys</a> : RealVector.vector,
    <a href="#fld-eigenpair_result.pyps">pyps</a> : RealVector.vector,
    <a href="#fld-eigenpair_result.eval">eval</a> : real -&gt; real,
    <a href="#fld-eigenpair_result.evalpyderiv">evalPyDeriv</a> : real -&gt; real,
    <a href="#fld-eigenpair_result.l2norm">l2Norm</a> : real,
    <a href="#fld-eigenpair_result.iterations">iterations</a> : int,
    <a href="#fld-eigenpair_result.converged">converged</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-eigenvalue">eigenvalue</a> : options -&gt; problem -&gt; int -&gt; eigenvalue_result
  val <a href="#val-eigenpair">eigenpair</a> : options -&gt; problem -&gt; int -&gt; eigenpair_result
  val <a href="#val-spectrum">spectrum</a> : options -&gt; problem -&gt; int list -&gt; eigenvalue_result list
end
</pre>

## Endpoint, problem, and result types

### <a name="type-endpoint"></a>`endpoint`

```sml
datatype endpoint =
    Finite of real
  | NegInf
  | PosInf
```

Domain endpoint coordinate (finite, negative infinity, or positive infinity).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finite"></a>`Finite` | `real` | Finite endpoint coordinate. |
| <a name="con-neginf"></a>`NegInf` |  | Left infinite endpoint `-inf`. |
| <a name="con-posinf"></a>`PosInf` |  | Right infinite endpoint `+inf`. |

### <a name="type-endpoint_bc"></a>`endpoint_bc`

```sml
datatype endpoint_bc =
    Regular of {alpha : real, beta : real}
  | SingularAuto
  | SingularTruncated of {cutoff : real}
```

Boundary condition at an endpoint `e` of the Sturm-Liouville interval.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-regular"></a>`Regular` | `{alpha : real, beta : real}` | Regular separated BC `alpha * y(e) + beta * p(e) * y'(e) = 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regular.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regular.beta"></a>`beta` | `real` |  |
| <a name="con-singularauto"></a>`SingularAuto` |  | Singular endpoint with automatic asymptotic truncation and refinement. |
| <a name="con-singulartruncated"></a>`SingularTruncated` | `{cutoff : real}` | Singular endpoint truncated at explicit interior coordinate `cutoff`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singulartruncated.cutoff"></a>`cutoff` | `real` |  |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  p : real -> real,
  q : real -> real,
  w : real -> real,
  a : endpoint,
  b : endpoint,
  bcA : endpoint_bc,
  bcB : endpoint_bc
}
```

Self-adjoint Sturm-Liouville problem `-(p(x) y')' + q(x) y = lambda * w(x) * y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.p"></a>`p` | `real -> real` |  |
| <a name="fld-problem.q"></a>`q` | `real -> real` |  |
| <a name="fld-problem.w"></a>`w` | `real -> real` |  |
| <a name="fld-problem.a"></a>`a` | `endpoint` |  |
| <a name="fld-problem.b"></a>`b` | `endpoint` |  |
| <a name="fld-problem.bca"></a>`bcA` | `endpoint_bc` |  |
| <a name="fld-problem.bcb"></a>`bcB` | `endpoint_bc` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  tol : real,
  splitPoint : real option,
  initialBracket : (real * real) option,
  outputNodes : int,
  limits : DiffEqLimits.t option
}
```

Configuration options for scaled Prufer shooting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.tol"></a>`tol` | `real` |  |
| <a name="fld-options.splitpoint"></a>`splitPoint` | `real option` |  |
| <a name="fld-options.initialbracket"></a>`initialBracket` | `(real * real) option` |  |
| <a name="fld-options.outputnodes"></a>`outputNodes` | `int` |  |
| <a name="fld-options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-eigenvalue_result"></a>`eigenvalue_result`

```sml
type eigenvalue_result = {
  index : int,
  lambda : real,
  estError : real,
  matchPoint : real,
  truncA : real,
  truncB : real,
  iterations : int,
  converged : bool
}
```

Eigenvalue diagnostic result returned by [`eigenvalue`](#val-eigenvalue).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigenvalue_result.index"></a>`index` | `int` |  |
| <a name="fld-eigenvalue_result.lambda"></a>`lambda` | `real` |  |
| <a name="fld-eigenvalue_result.esterror"></a>`estError` | `real` |  |
| <a name="fld-eigenvalue_result.matchpoint"></a>`matchPoint` | `real` |  |
| <a name="fld-eigenvalue_result.trunca"></a>`truncA` | `real` |  |
| <a name="fld-eigenvalue_result.truncb"></a>`truncB` | `real` |  |
| <a name="fld-eigenvalue_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-eigenvalue_result.converged"></a>`converged` | `bool` |  |

### <a name="type-eigenpair_result"></a>`eigenpair_result`

```sml
type eigenpair_result = {
  index : int,
  lambda : real,
  estError : real,
  matchPoint : real,
  truncA : real,
  truncB : real,
  xs : RealVector.vector,
  ys : RealVector.vector,
  pyps : RealVector.vector,
  eval : real -> real,
  evalPyDeriv : real -> real,
  l2Norm : real,
  iterations : int,
  converged : bool
}
```

Eigenvalue and L2-normalized eigenfunction returned by [`eigenpair`](#val-eigenpair).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigenpair_result.index"></a>`index` | `int` |  |
| <a name="fld-eigenpair_result.lambda"></a>`lambda` | `real` |  |
| <a name="fld-eigenpair_result.esterror"></a>`estError` | `real` |  |
| <a name="fld-eigenpair_result.matchpoint"></a>`matchPoint` | `real` |  |
| <a name="fld-eigenpair_result.trunca"></a>`truncA` | `real` |  |
| <a name="fld-eigenpair_result.truncb"></a>`truncB` | `real` |  |
| <a name="fld-eigenpair_result.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-eigenpair_result.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-eigenpair_result.pyps"></a>`pyps` | `RealVector.vector` |  |
| <a name="fld-eigenpair_result.eval"></a>`eval` | `real -> real` |  |
| <a name="fld-eigenpair_result.evalpyderiv"></a>`evalPyDeriv` | `real -> real` |  |
| <a name="fld-eigenpair_result.l2norm"></a>`l2Norm` | `real` |  |
| <a name="fld-eigenpair_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-eigenpair_result.converged"></a>`converged` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default Sturm-Liouville options (`tol = 1e-8`, `outputNodes = 201`).

### <a name="val-eigenvalue"></a>`eigenvalue`

```sml
val eigenvalue : options -> problem -> int -> eigenvalue_result
```

`eigenvalue opts prob k` computes the `k`\-th eigenvalue (`k >= 0`) of `prob` via scaled Prufer shooting.

Index `k` counts the exact number of strict interior zeros of the
corresponding eigenfunction in `(a, b)`.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) if `k < 0`, endpoints or BCs are invalid,
`p(x) <= 0` or `w(x) <= 0` on the interior, or limits are exceeded.

### <a name="val-eigenpair"></a>`eigenpair`

```sml
val eigenpair : options -> problem -> int -> eigenpair_result
```

`eigenpair opts prob k` computes the `k`\-th eigenvalue and w-weighted L2-normalized eigenfunction of `prob`.

Guarantees `integral_a^b w(x) y(x)^2 dx = 1` over the active interval and
provides C1 cubic Hermite continuous evaluators `eval` and `evalPyDeriv`.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid problem, negative `k`, non-finite
evaluations, or exceeded limits.

### <a name="val-spectrum"></a>`spectrum`

```sml
val spectrum : options -> problem -> int list -> eigenvalue_result list
```

`spectrum opts prob ks` computes eigenvalues for every index `k` in list `ks`.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) if any index or problem parameter is invalid.

---

<sub>Generated by runedoc from lib/math/diffeq/sturm\_liouville\_sig.sml; do not edit.</sub>
