# signature ROOT_FIND

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **ROOT_FIND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/float/root\_find\_sig.sml](../../../../../lib/math/float/root_find_sig.sml) |

## Synopsis

```sml
signature ROOT_FIND
structure RootFind :> ROOT_FIND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RootFind`](../str/RootFind.md) |  | [lib/math/float/root\_find.sml](../../../../../lib/math/float/root_find.sml) |

Scalar root-finding and dense multivariate nonlinear system solvers.

Provides bracketed 1D root solvers (automatic geometric bracketing, Brent,
Alefeld-Potra-Shi TOMS 748, safeguarded Newton, and safeguarded Halley) and
zero-tensor dense nD solvers over unboxed [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector) (MINPACK
Powell hybrid dogleg `hybrd`/`hybrj`, Armijo damped Newton, Good/Bad
Broyden, and Type-I/II Anderson acceleration).

**Equivalents** NAG Mark 31.1 `C05` (`c05ay`, `c05qb`, `c05qc`, `c05rb`,
`c05rc`); SciPy `scipy.optimize` (`brentq`, [`toms748`](#val-toms748), `root`).

## Contents

[Result types and algorithm selectors](#result-types-and-algorithm-selectors) &middot;
[1D scalar root finding (\`C05AY\`)](#1d-scalar-root-finding-c05ay) &middot;
[Dense nD nonlinear systems (\`C05QB\`, \`C05QC\`, \`C05RB\`, \`C05RC\`)](#dense-nd-nonlinear-systems-c05qb-c05qc-c05rb-c05rc)

## Interface

<pre>
signature ROOT_FIND =
sig
  type <a href="#type-root_result">root_result</a> = {
    <a href="#fld-root_result.root">root</a> : real,
    <a href="#fld-root_result.value">value</a> : real,
    <a href="#fld-root_result.iterations">iterations</a> : int,
    <a href="#fld-root_result.converged">converged</a> : bool
  }
  type <a href="#type-bracket_result">bracket_result</a> = {
    <a href="#fld-bracket_result.a">a</a> : real,
    <a href="#fld-bracket_result.b">b</a> : real,
    <a href="#fld-bracket_result.fa">fa</a> : real,
    <a href="#fld-bracket_result.fb">fb</a> : real
  }
  type <a href="#type-sys_result">sys_result</a> = {
    <a href="#fld-sys_result.x">x</a> : RealVector.vector,
    <a href="#fld-sys_result.residual">residual</a> : RealVector.vector,
    <a href="#fld-sys_result.residualnorm">residualNorm</a> : real,
    <a href="#fld-sys_result.iterations">iterations</a> : int,
    <a href="#fld-sys_result.evaluations">evaluations</a> : int,
    <a href="#fld-sys_result.converged">converged</a> : bool
  }
  datatype <a href="#type-broyden_kind">broyden_kind</a> =
      <a href="#con-goodbroyden">GoodBroyden</a>
    | <a href="#con-badbroyden">BadBroyden</a>
  datatype <a href="#type-anderson_kind">anderson_kind</a> =
      <a href="#con-typei">TypeI</a>
    | <a href="#con-typeii">TypeII</a>
  val <a href="#val-bracket">bracket</a> : {
    <a href="#fld-bracket.f">f</a> : real -&gt; real,
    <a href="#fld-bracket.a">a</a> : real,
    <a href="#fld-bracket.b">b</a> : real,
    <a href="#fld-bracket.factor">factor</a> : real,
    <a href="#fld-bracket.maxiter">maxIter</a> : int
  } -&gt; bracket_result option
  val <a href="#val-brent">brent</a> : {
    <a href="#fld-brent.f">f</a> : real -&gt; real,
    <a href="#fld-brent.a">a</a> : real,
    <a href="#fld-brent.b">b</a> : real,
    <a href="#fld-brent.tol">tol</a> : real,
    <a href="#fld-brent.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-toms748">toms748</a> : {
    <a href="#fld-toms748.f">f</a> : real -&gt; real,
    <a href="#fld-toms748.a">a</a> : real,
    <a href="#fld-toms748.b">b</a> : real,
    <a href="#fld-toms748.abstol">absTol</a> : real,
    <a href="#fld-toms748.reltol">relTol</a> : real,
    <a href="#fld-toms748.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-newton1d">newton1d</a> : {
    <a href="#fld-newton1d.f">f</a> : real -&gt; real,
    <a href="#fld-newton1d.df">df</a> : real -&gt; real,
    <a href="#fld-newton1d.x0">x0</a> : real,
    <a href="#fld-newton1d.bracket">bracket</a> : (real * real) option,
    <a href="#fld-newton1d.abstol">absTol</a> : real,
    <a href="#fld-newton1d.reltol">relTol</a> : real,
    <a href="#fld-newton1d.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-halley1d">halley1d</a> : {
    <a href="#fld-halley1d.f">f</a> : real -&gt; real,
    <a href="#fld-halley1d.df">df</a> : real -&gt; real,
    <a href="#fld-halley1d.d2f">d2f</a> : real -&gt; real,
    <a href="#fld-halley1d.x0">x0</a> : real,
    <a href="#fld-halley1d.bracket">bracket</a> : (real * real) option,
    <a href="#fld-halley1d.abstol">absTol</a> : real,
    <a href="#fld-halley1d.reltol">relTol</a> : real,
    <a href="#fld-halley1d.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-powellhybrid">powellHybrid</a> : {
    <a href="#fld-powellhybrid.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-powellhybrid.jac">jac</a> : (RealVector.vector -&gt; RealVector.vector vector) option,
    <a href="#fld-powellhybrid.x0">x0</a> : RealVector.vector,
    <a href="#fld-powellhybrid.tol">tol</a> : real,
    <a href="#fld-powellhybrid.maxeval">maxEval</a> : int
  } -&gt; sys_result
  val <a href="#val-dampednewton">dampedNewton</a> : {
    <a href="#fld-dampednewton.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-dampednewton.jac">jac</a> : (RealVector.vector -&gt; RealVector.vector vector) option,
    <a href="#fld-dampednewton.x0">x0</a> : RealVector.vector,
    <a href="#fld-dampednewton.tol">tol</a> : real,
    <a href="#fld-dampednewton.maxiter">maxIter</a> : int
  } -&gt; sys_result
  val <a href="#val-broyden">broyden</a> : {
    <a href="#fld-broyden.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-broyden.x0">x0</a> : RealVector.vector,
    <a href="#fld-broyden.kind">kind</a> : broyden_kind,
    <a href="#fld-broyden.tol">tol</a> : real,
    <a href="#fld-broyden.maxiter">maxIter</a> : int
  } -&gt; sys_result
  val <a href="#val-anderson">anderson</a> : {
    <a href="#fld-anderson.g">g</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-anderson.x0">x0</a> : RealVector.vector,
    <a href="#fld-anderson.kind">kind</a> : anderson_kind,
    <a href="#fld-anderson.m">m</a> : int,
    <a href="#fld-anderson.beta">beta</a> : real,
    <a href="#fld-anderson.tol">tol</a> : real,
    <a href="#fld-anderson.maxiter">maxIter</a> : int
  } -&gt; sys_result
end
</pre>

## Result types and algorithm selectors

### <a name="type-root_result"></a>`root_result`

```sml
type root_result = {
  root : real,
  value : real,
  iterations : int,
  converged : bool
}
```

Result of a scalar 1D root solve (matches [`Optimize.root_result`](../sig/OPTIMIZE.md#type-root_result)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_result.root"></a>`root` | `real` |  |
| <a name="fld-root_result.value"></a>`value` | `real` |  |
| <a name="fld-root_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-root_result.converged"></a>`converged` | `bool` |  |

### <a name="type-bracket_result"></a>`bracket_result`

```sml
type bracket_result = {
  a : real,
  b : real,
  fa : real,
  fb : real
}
```

Result of a sign-changing bracket search ([`bracket`](#val-bracket)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bracket_result.a"></a>`a` | `real` |  |
| <a name="fld-bracket_result.b"></a>`b` | `real` |  |
| <a name="fld-bracket_result.fa"></a>`fa` | `real` |  |
| <a name="fld-bracket_result.fb"></a>`fb` | `real` |  |

### <a name="type-sys_result"></a>`sys_result`

```sml
type sys_result = {
  x : RealVector.vector,
  residual : RealVector.vector,
  residualNorm : real,
  iterations : int,
  evaluations : int,
  converged : bool
}
```

Result of a dense multivariate nonlinear system or fixed-point solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sys_result.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-sys_result.residual"></a>`residual` | `RealVector.vector` |  |
| <a name="fld-sys_result.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-sys_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-sys_result.evaluations"></a>`evaluations` | `int` |  |
| <a name="fld-sys_result.converged"></a>`converged` | `bool` |  |

### <a name="type-broyden_kind"></a>`broyden_kind`

```sml
datatype broyden_kind =
    GoodBroyden
  | BadBroyden
```

Quasi-Newton update variant for [`broyden`](#val-broyden).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-goodbroyden"></a>`GoodBroyden` |  | Sherman-Morrison rank-1 update minimizing Frobenius change in the Jacobian approximation. |
| <a name="con-badbroyden"></a>`BadBroyden` |  | Rank-1 update directly minimizing Frobenius change in the inverse Jacobian approximation. |

### <a name="type-anderson_kind"></a>`anderson_kind`

```sml
datatype anderson_kind =
    TypeI
  | TypeII
```

Projection variant for [`anderson`](#val-anderson) fixed-point acceleration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typei"></a>`TypeI` |  | Multisecant Type-I projection solving `(dX^T dF) gamma = dX^T f`. |
| <a name="con-typeii"></a>`TypeII` |  | Walker-Ni Type-II least-squares minimization `min \|\|dF gamma - f\|\|_2`. |

## 1D scalar root finding (\`C05AY\`)

### <a name="val-bracket"></a>`bracket`

```sml
val bracket : {
  f : real -> real,
  a : real,
  b : real,
  factor : real,
  maxIter : int
} -> bracket_result option
```

`bracket spec` expands `[a, b]` geometrically by `factor > 1.0` until `f` changes sign or vanishes at an endpoint.

Returns `NONE` if no bracket is found within `maxIter` expansions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if bounds are non-finite or equal, `factor <= 1.0`, `maxIter < 0`, or `f` returns non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bracket.f"></a>`f` | `real -> real` |  |
| <a name="fld-bracket.a"></a>`a` | `real` |  |
| <a name="fld-bracket.b"></a>`b` | `real` |  |
| <a name="fld-bracket.factor"></a>`factor` | `real` |  |
| <a name="fld-bracket.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-brent"></a>`brent`

```sml
val brent : {
  f : real -> real,
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> root_result
```

`brent spec` finds a root of `f` inside sign-changing bracket `[a, b]` via safeguarded Brent-Dekker iteration.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `[a, b]` does not bracket a root, options are invalid, or `f` returns non-finite values.

**Equivalents** NAG `c05ay` (`nag_zero_cont_func_bd_1`); SciPy `scipy.optimize.brentq`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brent.f"></a>`f` | `real -> real` |  |
| <a name="fld-brent.a"></a>`a` | `real` |  |
| <a name="fld-brent.b"></a>`b` | `real` |  |
| <a name="fld-brent.tol"></a>`tol` | `real` |  |
| <a name="fld-brent.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-toms748"></a>`toms748`

```sml
val toms748 : {
  f : real -> real,
  a : real,
  b : real,
  absTol : real,
  relTol : real,
  maxIter : int
} -> root_result
```

`toms748 spec` finds a root inside sign-changing bracket `[a, b]` using Alefeld-Potra-Shi Algorithm 748 cubic and quadratic enclosures.

Stops when `|b - a| <= absTol + relTol * max(|a|, |b|)` or `f(x) = 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `[a, b]` does not bracket a root, tolerances or `maxIter` are invalid, or `f` returns non-finite values.

**Equivalents** ACM TOMS Algorithm 748; SciPy `scipy.optimize.toms748`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toms748.f"></a>`f` | `real -> real` |  |
| <a name="fld-toms748.a"></a>`a` | `real` |  |
| <a name="fld-toms748.b"></a>`b` | `real` |  |
| <a name="fld-toms748.abstol"></a>`absTol` | `real` |  |
| <a name="fld-toms748.reltol"></a>`relTol` | `real` |  |
| <a name="fld-toms748.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-newton1d"></a>`newton1d`

```sml
val newton1d : {
  f : real -> real,
  df : real -> real,
  x0 : real,
  bracket : (real * real) option,
  absTol : real,
  relTol : real,
  maxIter : int
} -> root_result
```

`newton1d spec` finds a root of `f` from `x0` using Newton-Raphson iteration, safeguarded by bisection when [`bracket`](#val-bracket) is provided.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid tolerances, `maxIter < 0`, non-bracketing [`bracket`](#val-bracket), or non-finite evaluations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newton1d.f"></a>`f` | `real -> real` |  |
| <a name="fld-newton1d.df"></a>`df` | `real -> real` |  |
| <a name="fld-newton1d.x0"></a>`x0` | `real` |  |
| <a name="fld-newton1d.bracket"></a>`bracket` | `(real * real) option` |  |
| <a name="fld-newton1d.abstol"></a>`absTol` | `real` |  |
| <a name="fld-newton1d.reltol"></a>`relTol` | `real` |  |
| <a name="fld-newton1d.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-halley1d"></a>`halley1d`

```sml
val halley1d : {
  f : real -> real,
  df : real -> real,
  d2f : real -> real,
  x0 : real,
  bracket : (real * real) option,
  absTol : real,
  relTol : real,
  maxIter : int
} -> root_result
```

`halley1d spec` finds a root of `f` from `x0` using cubic-order Halley iteration, safeguarded by bisection when [`bracket`](#val-bracket) is provided.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid tolerances, `maxIter < 0`, non-bracketing [`bracket`](#val-bracket), or non-finite evaluations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halley1d.f"></a>`f` | `real -> real` |  |
| <a name="fld-halley1d.df"></a>`df` | `real -> real` |  |
| <a name="fld-halley1d.d2f"></a>`d2f` | `real -> real` |  |
| <a name="fld-halley1d.x0"></a>`x0` | `real` |  |
| <a name="fld-halley1d.bracket"></a>`bracket` | `(real * real) option` |  |
| <a name="fld-halley1d.abstol"></a>`absTol` | `real` |  |
| <a name="fld-halley1d.reltol"></a>`relTol` | `real` |  |
| <a name="fld-halley1d.maxiter"></a>`maxIter` | `int` |  |

## Dense nD nonlinear systems (\`C05QB\`, \`C05QC\`, \`C05RB\`, \`C05RC\`)

### <a name="val-powellhybrid"></a>`powellHybrid`

```sml
val powellHybrid : {
  f : RealVector.vector -> RealVector.vector,
  jac : (RealVector.vector -> RealVector.vector vector) option,
  x0 : RealVector.vector,
  tol : real,
  maxEval : int
} -> sys_result
```

`powellHybrid spec` solves `f x = 0` via MINPACK Powell hybrid trust-region dogleg with QR Givens rank-1 Broyden updates and column scaling.

Uses analytic Jacobian rows `J[i][j] = dF_i/dx_j` when `jac = SOME j`, or forward finite differences when `jac = NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on empty `x0`, mismatched system/Jacobian dimensions, invalid options, or non-finite values.

**Equivalents** NAG `c05qb`, `c05qc`, `c05rb`, `c05rc`; MINPACK `hybrd`/`hybrj`; SciPy `scipy.optimize.root(method="hybr")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powellhybrid.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-powellhybrid.jac"></a>`jac` | `(RealVector.vector -> RealVector.vector vector) option` |  |
| <a name="fld-powellhybrid.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-powellhybrid.tol"></a>`tol` | `real` |  |
| <a name="fld-powellhybrid.maxeval"></a>`maxEval` | `int` |  |

### <a name="val-dampednewton"></a>`dampedNewton`

```sml
val dampedNewton : {
  f : RealVector.vector -> RealVector.vector,
  jac : (RealVector.vector -> RealVector.vector vector) option,
  x0 : RealVector.vector,
  tol : real,
  maxIter : int
} -> sys_result
```

`dampedNewton spec` solves `f x = 0` via Newton's method with Armijo backtracking line search on `0.5 * ||f x||_2^2`.

Uses analytic Jacobian rows when `jac = SOME j`, or central finite differences when `jac = NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on empty `x0`, mismatched dimensions, invalid options, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dampednewton.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-dampednewton.jac"></a>`jac` | `(RealVector.vector -> RealVector.vector vector) option` |  |
| <a name="fld-dampednewton.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-dampednewton.tol"></a>`tol` | `real` |  |
| <a name="fld-dampednewton.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-broyden"></a>`broyden`

```sml
val broyden : {
  f : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  kind : broyden_kind,
  tol : real,
  maxIter : int
} -> sys_result
```

`broyden spec` solves `f x = 0` via Good or Bad Broyden quasi-Newton inverse-Jacobian rank-1 updates with line search.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on empty `x0`, mismatched dimensions, invalid options, or non-finite values.

**Equivalents** SciPy `scipy.optimize.root(method="broyden1"|"broyden2")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-broyden.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-broyden.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-broyden.kind"></a>`kind` | `broyden_kind` |  |
| <a name="fld-broyden.tol"></a>`tol` | `real` |  |
| <a name="fld-broyden.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-anderson"></a>`anderson`

```sml
val anderson : {
  g : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  kind : anderson_kind,
  m : int,
  beta : real,
  tol : real,
  maxIter : int
} -> sys_result
```

`anderson spec` finds a fixed point `g x = x` using Type-I or Type-II Anderson acceleration with history depth `m` and mixing `beta`.

Reports residual `g x - x` and its Euclidean norm.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on empty `x0`, `m < 1`, non-positive `beta`, invalid `tol`/`maxIter`, mismatched lengths, or non-finite values.

**Equivalents** SciPy `scipy.optimize.root(method="anderson")`; Walker-Ni (2011).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anderson.g"></a>`g` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-anderson.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-anderson.kind"></a>`kind` | `anderson_kind` |  |
| <a name="fld-anderson.m"></a>`m` | `int` |  |
| <a name="fld-anderson.beta"></a>`beta` | `real` |  |
| <a name="fld-anderson.tol"></a>`tol` | `real` |  |
| <a name="fld-anderson.maxiter"></a>`maxIter` | `int` |  |

---

<sub>Generated by runedoc from lib/math/float/root\_find\_sig.sml; do not edit.</sub>
