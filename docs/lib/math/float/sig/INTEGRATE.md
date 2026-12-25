# signature INTEGRATE

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **INTEGRATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/math/float/integrate\_sig.sml](../../../../../lib/math/float/integrate_sig.sml) |

## Synopsis

```sml
signature INTEGRATE
structure Integrate :> INTEGRATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Integrate`](../str/Integrate.md) | Adaptive QUADPACK QAGS/QAGI 21-point Gauss-Kronrod quadrature with Wynn epsilon-algorithm extrapolation, plus Golub-Welsch Gaussian quadrature. | [lib/math/float/integrate.sml](../../../../../lib/math/float/integrate.sml) |

Adaptive QUADPACK-style numerical integration (QAGS/QAGI) and Golub-Welsch
Gaussian quadrature rules (Legendre, Hermite, generalized Laguerre).

## Interface

<pre>
signature INTEGRATE =
sig
  datatype <a href="#type-bound">bound</a> =
      <a href="#con-finite">Finite</a> of real
    | <a href="#con-neginf">NegInf</a>
    | <a href="#con-posinf">PosInf</a>
  type <a href="#type-quad_opts">quad_opts</a> = {
    <a href="#fld-quad_opts.abstol">absTol</a> : real,
    <a href="#fld-quad_opts.reltol">relTol</a> : real,
    <a href="#fld-quad_opts.maxsubdivisions">maxSubdivisions</a> : int
  }
  type <a href="#type-quad_result">quad_result</a> = {
    <a href="#fld-quad_result.value">value</a> : real,
    <a href="#fld-quad_result.abserror">absError</a> : real,
    <a href="#fld-quad_result.evaluations">evaluations</a> : int,
    <a href="#fld-quad_result.converged">converged</a> : bool
  }
  val <a href="#val-defaultquadopts">defaultQuadOpts</a> : quad_opts
  val <a href="#val-quad">quad</a> : quad_opts -&gt; (real -&gt; real) * bound * bound -&gt; quad_result
  val <a href="#val-gausslegendre">gaussLegendre</a> : int -&gt; {<a href="#fld-gausslegendre.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausslegendre.weights">weights</a> : RealVector.vector}
  val <a href="#val-gausshermite">gaussHermite</a> : int -&gt; {<a href="#fld-gausshermite.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausshermite.weights">weights</a> : RealVector.vector}
  val <a href="#val-gausslaguerre">gaussLaguerre</a> : int * real -&gt; {<a href="#fld-gausslaguerre.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausslaguerre.weights">weights</a> : RealVector.vector}
end
</pre>

### <a name="type-bound"></a>`bound`

```sml
datatype bound =
    Finite of real
  | NegInf
  | PosInf
```

Endpoint specification for definite integrals over finite, semi-infinite, or infinite domains.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finite"></a>`Finite` | `real` | Finite integration endpoint. |
| <a name="con-neginf"></a>`NegInf` |  | Negative infinity `-inf`. |
| <a name="con-posinf"></a>`PosInf` |  | Positive infinity `+inf`. |

### <a name="type-quad_opts"></a>`quad_opts`

```sml
type quad_opts = {
  absTol : real,
  relTol : real,
  maxSubdivisions : int
}
```

Configuration for adaptive Gauss-Kronrod quadrature ([`quad`](#val-quad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_opts.abstol"></a>`absTol` | `real` |  |
| <a name="fld-quad_opts.reltol"></a>`relTol` | `real` |  |
| <a name="fld-quad_opts.maxsubdivisions"></a>`maxSubdivisions` | `int` |  |

### <a name="type-quad_result"></a>`quad_result`

```sml
type quad_result = {
  value : real,
  absError : real,
  evaluations : int,
  converged : bool
}
```

Result returned by [`quad`](#val-quad), including estimated error and function-evaluation count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_result.value"></a>`value` | `real` |  |
| <a name="fld-quad_result.abserror"></a>`absError` | `real` |  |
| <a name="fld-quad_result.evaluations"></a>`evaluations` | `int` |  |
| <a name="fld-quad_result.converged"></a>`converged` | `bool` |  |

### <a name="val-defaultquadopts"></a>`defaultQuadOpts`

```sml
val defaultQuadOpts : quad_opts
```

Default quadrature options (`absTol = 1.0e~10`, `relTol = 1.0e~10`, `maxSubdivisions = 100`).

### <a name="val-quad"></a>`quad`

```sml
val quad : quad_opts -> (real -> real) * bound * bound -> quad_result
```

`quad opts (f, a, b)` integrates `f` from `a` to `b` via adaptive 21-point Gauss-Kronrod with Wynn epsilon extrapolation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if tolerances are negative, `maxSubdivisions <= 0`, a finite bound is non-finite, or `f` returns a non-finite value.

**Example** `let val r = quad defaultQuadOpts (fn x => x * x, Finite 0.0, Finite 1.0) in #converged r andalso Real.abs (#value r - 1.0 / 3.0) < 1.0e~12 end`

### <a name="val-gausslegendre"></a>`gaussLegendre`

```sml
val gaussLegendre : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussLegendre n` returns ascending `n`\-point Gauss-Legendre nodes and weights on `[-1, 1]` for weight `w(x) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`.

**Example** `let val {nodes, weights} = gaussLegendre 2 in RealVector.length nodes = 2 andalso Real.abs (RealVector.sub (weights, 0) - 1.0) < 1.0e~14 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gausslegendre.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gausslegendre.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-gausshermite"></a>`gaussHermite`

```sml
val gaussHermite : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussHermite n` returns ascending `n`\-point physicists' Gauss-Hermite nodes and weights on `(-inf, inf)` for `w(x) = exp(-x^2)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`.

**Example** `let val {weights, ...} = gaussHermite 2 in Real.abs (RealVector.sub (weights, 0) + RealVector.sub (weights, 1) - Math.sqrt Math.pi) < 1.0e~14 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gausshermite.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gausshermite.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-gausslaguerre"></a>`gaussLaguerre`

```sml
val gaussLaguerre : int * real -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussLaguerre (n, alpha)` returns ascending `n`\-point generalized Gauss-Laguerre nodes and weights on `[0, inf)` for `x^alpha * exp(-x)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`, `alpha <= ~1.0`, or `alpha` is non-finite.

**Example** `let val {nodes, weights} = gaussLaguerre (1, 0.0) in Real.abs (RealVector.sub (nodes, 0) - 1.0) < 1.0e~14 andalso Real.abs (RealVector.sub (weights, 0) - 1.0) < 1.0e~14 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gausslaguerre.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gausslaguerre.weights"></a>`weights` | `RealVector.vector` |  |

---

<sub>Generated by runedoc from lib/math/float/integrate\_sig.sml; do not edit.</sub>
