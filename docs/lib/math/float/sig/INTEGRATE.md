# signature INTEGRATE

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **INTEGRATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/math/float/integrate\_sig.sml](../../../../../lib/math/float/integrate_sig.sml) |

## Synopsis

```sml
signature INTEGRATE
structure Integrate :> INTEGRATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Integrate`](../str/Integrate.md) | 1D QUADPACK adaptive quadrature (QAGS, QAGI, QAGP, QAWO, QAWF, QAWC, QAWS), Golub-Welsch Gaussian/Clenshaw-Curtis/tanh-sinh and tabular rules (trapz, simpson, Gill-Miller d01ga), iterated 2D/3D quadrature, Genz-Malik degree-7 adaptive cubature (d01fc), Smolyak sparse grids (d01es), and explicit-RNG Monte Carlo / QMC integration (d01gb, d01xb). | [lib/math/float/integrate.sml](../../../../../lib/math/float/integrate.sml) |

1D QUADPACK adaptive quadrature, Gaussian/Clenshaw-Curtis/tanh-sinh and
tabular rules, iterated 2D/3D quadrature, Genz-Malik cubature, Smolyak
sparse grids, and Monte Carlo / QMC integration.

Preserves all original [`INTEGRATE`](INTEGRATE.md) exports and extends them to full NAG
Mark 31.1 Chapter `D01` coverage over unboxed [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector) with zero
`lib/tensor` dependencies.

**Equivalents** NAG Mark 31.1 `D01` (`d01aj`, `d01ak`, `d01am`, `d01an`,
`d01ap`, `d01aq`, `d01da`, `d01es`, `d01fc`, `d01ga`, `d01gb`, `d01rj`,
`d01tb`, `d01xb`); QUADPACK (`QAGS`, `QAGI`, `QAGP`, `QAWO`, `QAWF`,
`QAWC`, `QAWS`); SciPy `scipy.integrate`.

## Contents

[Types and defaults](#types-and-defaults) &middot;
[1D adaptive QUADPACK quadrature (\`QAGS\`, \`QAGI\`, \`QAGP\`, \`QAWO\`, \`QAWF\`, \`QAWC\`, \`QAWS\`)](#1d-adaptive-quadpack-quadrature-qags-qagi-qagp-qawo-qawf-qawc-qaws) &middot;
[Gaussian, Clenshaw-Curtis, double-exponential, and tabular rules (\`D01TB\`, \`D01GA\`)](#gaussian-clenshaw-curtis-double-exponential-and-tabular-rules-d01tb-d01ga) &middot;
[Multidimensional quadrature (\`D01DA\`, \`D01FC\`, \`D01ES\`, \`D01GB\`, \`D01XB\`)](#multidimensional-quadrature-d01da-d01fc-d01es-d01gb-d01xb)

## Interface

<pre>
signature INTEGRATE =
sig
  datatype <a href="#type-bound">bound</a> =
      <a href="#con-finite">Finite</a> of real
    | <a href="#con-neginf">NegInf</a>
    | <a href="#con-posinf">PosInf</a>
  datatype <a href="#type-osc_weight">osc_weight</a> =
      <a href="#con-cosweight">CosWeight</a>
    | <a href="#con-sinweight">SinWeight</a>
  datatype <a href="#type-sparse_rule">sparse_rule</a> =
      <a href="#con-nestedclenshawcurtis">NestedClenshawCurtis</a>
    | <a href="#con-kronrodpatterson">KronrodPatterson</a>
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
  type <a href="#type-cubature_opts">cubature_opts</a> = {
    <a href="#fld-cubature_opts.abstol">absTol</a> : real,
    <a href="#fld-cubature_opts.reltol">relTol</a> : real,
    <a href="#fld-cubature_opts.maxeval">maxEval</a> : int
  }
  type <a href="#type-mc_result">mc_result</a> = {
    <a href="#fld-mc_result.value">value</a> : real,
    <a href="#fld-mc_result.abserror">absError</a> : real,
    <a href="#fld-mc_result.evaluations">evaluations</a> : int,
    <a href="#fld-mc_result.rng">rng</a> : Random.gen
  }
  val <a href="#val-defaultquadopts">defaultQuadOpts</a> : quad_opts
  val <a href="#val-defaultcubatureopts">defaultCubatureOpts</a> : cubature_opts
  val <a href="#val-quad">quad</a> : quad_opts -&gt; (real -&gt; real) * bound * bound -&gt; quad_result
  val <a href="#val-quadpoints">quadPoints</a> : quad_opts -&gt; (real -&gt; real) * real * real * RealVector.vector -&gt; quad_result
  val <a href="#val-quadosc">quadOsc</a> : quad_opts -&gt; {
    <a href="#fld-quadosc.f">f</a> : real -&gt; real,
    <a href="#fld-quadosc.a">a</a> : real,
    <a href="#fld-quadosc.b">b</a> : real,
    <a href="#fld-quadosc.omega">omega</a> : real,
    <a href="#fld-quadosc.weight">weight</a> : osc_weight
  } -&gt; quad_result
  val <a href="#val-quadfourier">quadFourier</a> : quad_opts -&gt; {
    <a href="#fld-quadfourier.f">f</a> : real -&gt; real,
    <a href="#fld-quadfourier.a">a</a> : real,
    <a href="#fld-quadfourier.omega">omega</a> : real,
    <a href="#fld-quadfourier.weight">weight</a> : osc_weight
  } -&gt; quad_result
  val <a href="#val-quadcauchy">quadCauchy</a> : quad_opts -&gt; {
    <a href="#fld-quadcauchy.f">f</a> : real -&gt; real,
    <a href="#fld-quadcauchy.a">a</a> : real,
    <a href="#fld-quadcauchy.b">b</a> : real,
    <a href="#fld-quadcauchy.c">c</a> : real
  } -&gt; quad_result
  val <a href="#val-quadalglog">quadAlgLog</a> : quad_opts -&gt; {
    <a href="#fld-quadalglog.f">f</a> : real -&gt; real,
    <a href="#fld-quadalglog.a">a</a> : real,
    <a href="#fld-quadalglog.b">b</a> : real,
    <a href="#fld-quadalglog.alpha">alpha</a> : real,
    <a href="#fld-quadalglog.beta">beta</a> : real,
    <a href="#fld-quadalglog.mu">mu</a> : int,
    <a href="#fld-quadalglog.nu">nu</a> : int
  } -&gt; quad_result
  val <a href="#val-gausslegendre">gaussLegendre</a> : int -&gt; {<a href="#fld-gausslegendre.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausslegendre.weights">weights</a> : RealVector.vector}
  val <a href="#val-gausshermite">gaussHermite</a> : int -&gt; {<a href="#fld-gausshermite.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausshermite.weights">weights</a> : RealVector.vector}
  val <a href="#val-gausslaguerre">gaussLaguerre</a> : int * real -&gt; {<a href="#fld-gausslaguerre.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausslaguerre.weights">weights</a> : RealVector.vector}
  val <a href="#val-gaussjacobi">gaussJacobi</a> : int * real * real -&gt; {<a href="#fld-gaussjacobi.nodes">nodes</a> : RealVector.vector, <a href="#fld-gaussjacobi.weights">weights</a> : RealVector.vector}
  val <a href="#val-gausschebyshev1">gaussChebyshev1</a> : int -&gt; {<a href="#fld-gausschebyshev1.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausschebyshev1.weights">weights</a> : RealVector.vector}
  val <a href="#val-gausschebyshev2">gaussChebyshev2</a> : int -&gt; {<a href="#fld-gausschebyshev2.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausschebyshev2.weights">weights</a> : RealVector.vector}
  val <a href="#val-gausslobatto">gaussLobatto</a> : int -&gt; {<a href="#fld-gausslobatto.nodes">nodes</a> : RealVector.vector, <a href="#fld-gausslobatto.weights">weights</a> : RealVector.vector}
  val <a href="#val-gaussradau">gaussRadau</a> : int -&gt; {<a href="#fld-gaussradau.nodes">nodes</a> : RealVector.vector, <a href="#fld-gaussradau.weights">weights</a> : RealVector.vector}
  val <a href="#val-clenshawcurtis">clenshawCurtis</a> : int -&gt; {<a href="#fld-clenshawcurtis.nodes">nodes</a> : RealVector.vector, <a href="#fld-clenshawcurtis.weights">weights</a> : RealVector.vector}
  val <a href="#val-tanhsinh">tanhSinh</a> : quad_opts -&gt; (real -&gt; real) * real * real -&gt; quad_result
  val <a href="#val-trapz">trapz</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-simpson">simpson</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-gillmiller">gillMiller</a> : RealVector.vector * RealVector.vector -&gt; {<a href="#fld-gillmiller.value">value</a> : real, <a href="#fld-gillmiller.abserror">absError</a> : real}
  val <a href="#val-dblquad">dblQuad</a> : quad_opts -&gt; {
    <a href="#fld-dblquad.f">f</a> : real * real -&gt; real,
    <a href="#fld-dblquad.xmin">xMin</a> : real,
    <a href="#fld-dblquad.xmax">xMax</a> : real,
    <a href="#fld-dblquad.ymin">yMin</a> : real -&gt; real,
    <a href="#fld-dblquad.ymax">yMax</a> : real -&gt; real
  } -&gt; quad_result
  val <a href="#val-tplquad">tplQuad</a> : quad_opts -&gt; {
    <a href="#fld-tplquad.f">f</a> : real * real * real -&gt; real,
    <a href="#fld-tplquad.xmin">xMin</a> : real,
    <a href="#fld-tplquad.xmax">xMax</a> : real,
    <a href="#fld-tplquad.ymin">yMin</a> : real -&gt; real,
    <a href="#fld-tplquad.ymax">yMax</a> : real -&gt; real,
    <a href="#fld-tplquad.zmin">zMin</a> : real * real -&gt; real,
    <a href="#fld-tplquad.zmax">zMax</a> : real * real -&gt; real
  } -&gt; quad_result
  val <a href="#val-cubature">cubature</a> : cubature_opts -&gt; {
    <a href="#fld-cubature.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-cubature.lower">lower</a> : RealVector.vector,
    <a href="#fld-cubature.upper">upper</a> : RealVector.vector
  } -&gt; quad_result
  val <a href="#val-sparsegrid">sparseGrid</a> : {
    <a href="#fld-sparsegrid.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-sparsegrid.lower">lower</a> : RealVector.vector,
    <a href="#fld-sparsegrid.upper">upper</a> : RealVector.vector,
    <a href="#fld-sparsegrid.level">level</a> : int,
    <a href="#fld-sparsegrid.rule">rule</a> : sparse_rule,
    <a href="#fld-sparsegrid.maxeval">maxEval</a> : int
  } -&gt; quad_result
  val <a href="#val-quadmc">quadMc</a> : {
    <a href="#fld-quadmc.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-quadmc.lower">lower</a> : RealVector.vector,
    <a href="#fld-quadmc.upper">upper</a> : RealVector.vector,
    <a href="#fld-quadmc.samples">samples</a> : int,
    <a href="#fld-quadmc.antithetic">antithetic</a> : bool,
    <a href="#fld-quadmc.rng">rng</a> : Random.gen
  } -&gt; mc_result
  val <a href="#val-quadqmc">quadQmc</a> : {
    <a href="#fld-quadqmc.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-quadqmc.lower">lower</a> : RealVector.vector,
    <a href="#fld-quadqmc.upper">upper</a> : RealVector.vector,
    <a href="#fld-quadqmc.samples">samples</a> : int,
    <a href="#fld-quadqmc.shifts">shifts</a> : int,
    <a href="#fld-quadqmc.sequence">sequence</a> : Qmc.sequence,
    <a href="#fld-quadqmc.rng">rng</a> : Random.gen
  } -&gt; mc_result
end
</pre>

## Types and defaults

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

### <a name="type-osc_weight"></a>`osc_weight`

```sml
datatype osc_weight =
    CosWeight
  | SinWeight
```

Oscillatory kernel weight for [`quadOsc`](#val-quadosc) (`QAWO`) and [`quadFourier`](#val-quadfourier) (`QAWF`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cosweight"></a>`CosWeight` |  | Cosine oscillatory weight `cos(omega * x)`. |
| <a name="con-sinweight"></a>`SinWeight` |  | Sine oscillatory weight `sin(omega * x)`. |

### <a name="type-sparse_rule"></a>`sparse_rule`

```sml
datatype sparse_rule =
    NestedClenshawCurtis
  | KronrodPatterson
```

Nested 1D quadrature rule family for Smolyak [`sparseGrid`](#val-sparsegrid).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nestedclenshawcurtis"></a>`NestedClenshawCurtis` |  | Nested Clenshaw-Curtis rule (`1, 3, 5, 9, 17, 33, ...` nodes). |
| <a name="con-kronrodpatterson"></a>`KronrodPatterson` |  | Nested Gauss-Kronrod-Patterson rule (`1, 3, 7, 15, 31` nodes, exact up to degree 47). |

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

Result returned by deterministic quadrature routines, including estimated error and evaluation count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_result.value"></a>`value` | `real` |  |
| <a name="fld-quad_result.abserror"></a>`absError` | `real` |  |
| <a name="fld-quad_result.evaluations"></a>`evaluations` | `int` |  |
| <a name="fld-quad_result.converged"></a>`converged` | `bool` |  |

### <a name="type-cubature_opts"></a>`cubature_opts`

```sml
type cubature_opts = {
  absTol : real,
  relTol : real,
  maxEval : int
}
```

Configuration for multidimensional adaptive Genz-Malik [`cubature`](#val-cubature).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cubature_opts.abstol"></a>`absTol` | `real` |  |
| <a name="fld-cubature_opts.reltol"></a>`relTol` | `real` |  |
| <a name="fld-cubature_opts.maxeval"></a>`maxEval` | `int` |  |

### <a name="type-mc_result"></a>`mc_result`

```sml
type mc_result = {
  value : real,
  absError : real,
  evaluations : int,
  rng : Random.gen
}
```

Result returned by stochastic Monte Carlo ([`quadMc`](#val-quadmc)) and randomized QMC ([`quadQmc`](#val-quadqmc)) integration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mc_result.value"></a>`value` | `real` |  |
| <a name="fld-mc_result.abserror"></a>`absError` | `real` |  |
| <a name="fld-mc_result.evaluations"></a>`evaluations` | `int` |  |
| <a name="fld-mc_result.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-defaultquadopts"></a>`defaultQuadOpts`

```sml
val defaultQuadOpts : quad_opts
```

Default quadrature options (`absTol = 1.0e~10`, `relTol = 1.0e~10`, `maxSubdivisions = 100`).

### <a name="val-defaultcubatureopts"></a>`defaultCubatureOpts`

```sml
val defaultCubatureOpts : cubature_opts
```

Default multidimensional cubature options (`absTol = 1.0e~8`, `relTol = 1.0e~8`, `maxEval = 100000`).

## 1D adaptive QUADPACK quadrature (\`QAGS\`, \`QAGI\`, \`QAGP\`, \`QAWO\`, \`QAWF\`, \`QAWC\`, \`QAWS\`)

### <a name="val-quad"></a>`quad`

```sml
val quad : quad_opts -> (real -> real) * bound * bound -> quad_result
```

`quad opts (f, a, b)` integrates `f` from `a` to `b` via adaptive 21-point Gauss-Kronrod with Wynn epsilon extrapolation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if tolerances are negative, `maxSubdivisions <= 0`, a finite bound is non-finite, or `f` returns a non-finite value.

**Example** `let val r = quad defaultQuadOpts (fn x => x * x, Finite 0.0, Finite 1.0) in #converged r andalso Real.abs (#value r - 1.0 / 3.0) < 1.0e~12 end`

**Equivalents** NAG `d01aj`, `d01am`, `d01rj`; QUADPACK `QAGS`/`QAGI`; SciPy `scipy.integrate.quad`.

### <a name="val-quadpoints"></a>`quadPoints`

```sml
val quadPoints : quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result
```

`quadPoints opts (f, a, b, points)` integrates `f` over `[a, b]` splitting initially at user-supplied interior breakpoints `points`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, non-finite bounds or breakpoints, or non-finite integrand values.

**Equivalents** NAG `d01al`; QUADPACK `QAGP`; SciPy `scipy.integrate.quad(..., points=...)`.

### <a name="val-quadosc"></a>`quadOsc`

```sml
val quadOsc : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  omega : real,
  weight : osc_weight
} -> quad_result
```

`quadOsc opts spec` integrates `f(x) * cos(omega * x)` or `f(x) * sin(omega * x)` over `[a, b]` via Clenshaw-Curtis modified moments.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, non-finite `a`, `b`, or `omega`, or non-finite integrand values.

**Equivalents** NAG `d01an`; QUADPACK `QAWO`; SciPy `scipy.integrate.quad(..., weight="cos"|"sin")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadosc.f"></a>`f` | `real -> real` |  |
| <a name="fld-quadosc.a"></a>`a` | `real` |  |
| <a name="fld-quadosc.b"></a>`b` | `real` |  |
| <a name="fld-quadosc.omega"></a>`omega` | `real` |  |
| <a name="fld-quadosc.weight"></a>`weight` | `osc_weight` |  |

### <a name="val-quadfourier"></a>`quadFourier`

```sml
val quadFourier : quad_opts -> {
  f : real -> real,
  a : real,
  omega : real,
  weight : osc_weight
} -> quad_result
```

`quadFourier opts spec` integrates `f(x) * cos(omega * x)` or `f(x) * sin(omega * x)` over `[a, +inf)` via cycle-wise [`quadOsc`](#val-quadosc) accelerated by Wynn epsilon.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, non-finite `a` or `omega`, or non-finite integrand values.

**Equivalents** NAG `d01am`/`d01an` Fourier extension; QUADPACK `QAWF`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadfourier.f"></a>`f` | `real -> real` |  |
| <a name="fld-quadfourier.a"></a>`a` | `real` |  |
| <a name="fld-quadfourier.omega"></a>`omega` | `real` |  |
| <a name="fld-quadfourier.weight"></a>`weight` | `osc_weight` |  |

### <a name="val-quadcauchy"></a>`quadCauchy`

```sml
val quadCauchy : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  c : real
} -> quad_result
```

`quadCauchy opts spec` computes the Cauchy principal value `P.V. integral_a^b f(x) / (x - c) dx` via Chebyshev modified moments.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `c` equals `a` or `b`, options or bounds are invalid, or `f` returns non-finite values.

**Equivalents** NAG `d01aq`; QUADPACK `QAWC`; SciPy `scipy.integrate.quad(..., weight="cauchy")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadcauchy.f"></a>`f` | `real -> real` |  |
| <a name="fld-quadcauchy.a"></a>`a` | `real` |  |
| <a name="fld-quadcauchy.b"></a>`b` | `real` |  |
| <a name="fld-quadcauchy.c"></a>`c` | `real` |  |

### <a name="val-quadalglog"></a>`quadAlgLog`

```sml
val quadAlgLog : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  alpha : real,
  beta : real,
  mu : int,
  nu : int
} -> quad_result
```

`quadAlgLog opts spec` integrates `f(x) * (x - a)^alpha * (b - x)^beta * ln^mu(x - a) * ln^nu(b - x)` over `[a, b]`.

Requires `alpha > ~1.0`, `beta > ~1.0`, `mu in {0, 1}`, and `nu in {0, 1}` via Clenshaw-Curtis algebraic-logarithmic modified moments.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid exponents, `mu`/`nu`, options, bounds, or non-finite integrand values.

**Equivalents** NAG `d01ap`; QUADPACK `QAWS`; SciPy `scipy.integrate.quad(..., weight="alg"|"alg-loga"|"alg-logb"|"alg-log")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadalglog.f"></a>`f` | `real -> real` |  |
| <a name="fld-quadalglog.a"></a>`a` | `real` |  |
| <a name="fld-quadalglog.b"></a>`b` | `real` |  |
| <a name="fld-quadalglog.alpha"></a>`alpha` | `real` |  |
| <a name="fld-quadalglog.beta"></a>`beta` | `real` |  |
| <a name="fld-quadalglog.mu"></a>`mu` | `int` |  |
| <a name="fld-quadalglog.nu"></a>`nu` | `int` |  |

## Gaussian, Clenshaw-Curtis, double-exponential, and tabular rules (\`D01TB\`, \`D01GA\`)

### <a name="val-gausslegendre"></a>`gaussLegendre`

```sml
val gaussLegendre : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussLegendre n` returns ascending `n`\-point Gauss-Legendre nodes and weights on `[-1, 1]` for weight `w(x) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`.

**Example** `let val {nodes, weights} = gaussLegendre 2 in RealVector.length nodes = 2 andalso Real.abs (RealVector.sub (weights, 0) - 1.0) < 1.0e~14 end`

**Equivalents** NAG `d01tb` (`Gauss-Legendre`); SciPy `scipy.special.roots_legendre`.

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

**Equivalents** NAG `d01tb` (`Gauss-Hermite`); SciPy `scipy.special.roots_hermite`.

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

**Equivalents** NAG `d01tb` (`Gauss-Laguerre`); SciPy `scipy.special.roots_genlaguerre`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gausslaguerre.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gausslaguerre.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-gaussjacobi"></a>`gaussJacobi`

```sml
val gaussJacobi : int * real * real -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussJacobi (n, alpha, beta)` returns ascending `n`\-point Gauss-Jacobi nodes and weights on `[-1, 1]` for `(1 - x)^alpha * (1 + x)^beta`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`, `alpha <= ~1.0`, `beta <= ~1.0`, or either parameter is non-finite.

**Equivalents** NAG `d01tb` (`Gauss-Jacobi`); SciPy `scipy.special.roots_jacobi`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gaussjacobi.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gaussjacobi.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-gausschebyshev1"></a>`gaussChebyshev1`

```sml
val gaussChebyshev1 : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussChebyshev1 n` returns ascending `n`\-point Gauss-Chebyshev first-kind nodes and weights on `[-1, 1]` for `w(x) = 1 / sqrt(1 - x^2)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`.

**Equivalents** SciPy `scipy.special.roots_chebyt`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gausschebyshev1.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gausschebyshev1.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-gausschebyshev2"></a>`gaussChebyshev2`

```sml
val gaussChebyshev2 : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussChebyshev2 n` returns ascending `n`\-point Gauss-Chebyshev second-kind nodes and weights on `[-1, 1]` for `w(x) = sqrt(1 - x^2)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`.

**Equivalents** SciPy `scipy.special.roots_chebyu`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gausschebyshev2.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gausschebyshev2.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-gausslobatto"></a>`gaussLobatto`

```sml
val gaussLobatto : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussLobatto n` returns ascending `n`\-point Gauss-Lobatto-Legendre nodes and weights on `[-1, 1]` including both endpoints `~1.0` and `1.0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n < 2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gausslobatto.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gausslobatto.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-gaussradau"></a>`gaussRadau`

```sml
val gaussRadau : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`gaussRadau n` returns ascending `n`\-point left Gauss-Radau-Legendre nodes and weights on `[-1, 1]` including `~1.0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gaussradau.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-gaussradau.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-clenshawcurtis"></a>`clenshawCurtis`

```sml
val clenshawCurtis : int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`clenshawCurtis n` returns ascending `n`\-point Clenshaw-Curtis nodes and weights on `[-1, 1]` for weight `w(x) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clenshawcurtis.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-clenshawcurtis.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-tanhsinh"></a>`tanhSinh`

```sml
val tanhSinh : quad_opts -> (real -> real) * real * real -> quad_result
```

`tanhSinh opts (f, a, b)` integrates `f` over `[a, b]` using Takahasi-Mori double-exponential tanh-sinh quadrature.

Particularly accurate for algebraic or logarithmic endpoint singularities.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, non-finite bounds, or non-finite integrand values.

### <a name="val-trapz"></a>`trapz`

```sml
val trapz : RealVector.vector * RealVector.vector -> real
```

`trapz (xs, ys)` integrates tabulated values `ys` over abscissae `xs` via the composite trapezoidal rule.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ, `length xs < 2`, or entries are non-finite.

**Equivalents** NumPy `numpy.trapezoid`; SciPy `scipy.integrate.trapezoid`.

### <a name="val-simpson"></a>`simpson`

```sml
val simpson : RealVector.vector * RealVector.vector -> real
```

`simpson (xs, ys)` integrates tabulated values `ys` over strictly monotonic abscissae `xs` via composite Simpson's rule.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ, `length xs < 2`, `xs` is not strictly monotonic, or entries are non-finite.

**Equivalents** SciPy `scipy.integrate.simpson`.

### <a name="val-gillmiller"></a>`gillMiller`

```sml
val gillMiller : RealVector.vector * RealVector.vector -> {value : real, absError : real}
```

`gillMiller (xs, ys)` integrates tabulated values `ys` over strictly monotonic abscissae `xs` (`n >= 4`) via Gill-Miller 4th-order cubic finite-difference quadrature.

Returns both the integral estimate and the Gill-Miller truncation error estimate.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ, `length xs < 4`, `xs` is not strictly monotonic, or entries are non-finite.

**Equivalents** NAG `d01ga` (`nag_1d_quad_vals`); Gill &amp; Miller (1972).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gillmiller.value"></a>`value` | `real` |  |
| <a name="fld-gillmiller.abserror"></a>`absError` | `real` |  |

## Multidimensional quadrature (\`D01DA\`, \`D01FC\`, \`D01ES\`, \`D01GB\`, \`D01XB\`)

### <a name="val-dblquad"></a>`dblQuad`

```sml
val dblQuad : quad_opts -> {
  f : real * real -> real,
  xMin : real,
  xMax : real,
  yMin : real -> real,
  yMax : real -> real
} -> quad_result
```

`dblQuad opts spec` computes the iterated 2D integral over `x in [xMin, xMax]` and `y in [yMin x, yMax x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, non-finite bounds, or non-finite evaluations.

**Equivalents** NAG `d01da` (`nag_2d_quad`); SciPy `scipy.integrate.dblquad`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dblquad.f"></a>`f` | `real * real -> real` |  |
| <a name="fld-dblquad.xmin"></a>`xMin` | `real` |  |
| <a name="fld-dblquad.xmax"></a>`xMax` | `real` |  |
| <a name="fld-dblquad.ymin"></a>`yMin` | `real -> real` |  |
| <a name="fld-dblquad.ymax"></a>`yMax` | `real -> real` |  |

### <a name="val-tplquad"></a>`tplQuad`

```sml
val tplQuad : quad_opts -> {
  f : real * real * real -> real,
  xMin : real,
  xMax : real,
  yMin : real -> real,
  yMax : real -> real,
  zMin : real * real -> real,
  zMax : real * real -> real
} -> quad_result
```

`tplQuad opts spec` computes the iterated 3D integral over `x in [xMin, xMax]`, `y in [yMin x, yMax x]`, and `z in [zMin (x, y), zMax (x, y)]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, non-finite bounds, or non-finite evaluations.

**Equivalents** SciPy `scipy.integrate.tplquad`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tplquad.f"></a>`f` | `real * real * real -> real` |  |
| <a name="fld-tplquad.xmin"></a>`xMin` | `real` |  |
| <a name="fld-tplquad.xmax"></a>`xMax` | `real` |  |
| <a name="fld-tplquad.ymin"></a>`yMin` | `real -> real` |  |
| <a name="fld-tplquad.ymax"></a>`yMax` | `real -> real` |  |
| <a name="fld-tplquad.zmin"></a>`zMin` | `real * real -> real` |  |
| <a name="fld-tplquad.zmax"></a>`zMax` | `real * real -> real` |  |

### <a name="val-cubature"></a>`cubature`

```sml
val cubature : cubature_opts -> {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector
} -> quad_result
```

`cubature opts spec` integrates `f` over a hyper-rectangle `[lower, upper]` (`1 <= dim <= 15`) via Genz-Malik degree-7 adaptive cubature.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if dimensions mismatch, `dim < 1` or `dim > 15`, bounds or options are invalid, or `f` returns non-finite values.

**Equivalents** NAG `d01fc` (`nag_multid_quad_adapt`); Genz &amp; Malik (1980) `DCUHRE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cubature.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-cubature.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-cubature.upper"></a>`upper` | `RealVector.vector` |  |

### <a name="val-sparsegrid"></a>`sparseGrid`

```sml
val sparseGrid : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  level : int,
  rule : sparse_rule,
  maxEval : int
} -> quad_result
```

`sparseGrid spec` integrates `f` over a hyper-rectangle `[lower, upper]` via Smolyak sparse-grid quadrature over nested 1D rules.

Verifies the exact unique node count against `maxEval` before allocating or evaluating `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain), [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch), or [`MathError.Budget`](../../algebra/sig/MATH_ERROR.md#con-budget) on invalid bounds/level, unsupported level, or node budget overflow.

**Equivalents** NAG `d01es` (`nag_quad_md_sgq_multi_vec`); Smolyak (1963).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparsegrid.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-sparsegrid.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-sparsegrid.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-sparsegrid.level"></a>`level` | `int` |  |
| <a name="fld-sparsegrid.rule"></a>`rule` | `sparse_rule` |  |
| <a name="fld-sparsegrid.maxeval"></a>`maxEval` | `int` |  |

### <a name="val-quadmc"></a>`quadMc`

```sml
val quadMc : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  samples : int,
  antithetic : bool,
  rng : Random.gen
} -> mc_result
```

`quadMc spec` integrates `f` over `[lower, upper]` via explicit-RNG Monte Carlo sampling with optional antithetic variates.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on empty/mismatched bounds, `samples < 1`, or non-finite values.

**Equivalents** NAG `d01gb` (`nag_multid_quad_monte_carlo`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadmc.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-quadmc.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-quadmc.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-quadmc.samples"></a>`samples` | `int` |  |
| <a name="fld-quadmc.antithetic"></a>`antithetic` | `bool` |  |
| <a name="fld-quadmc.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-quadqmc"></a>`quadQmc`

```sml
val quadQmc : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  samples : int,
  shifts : int,
  sequence : Qmc.sequence,
  rng : Random.gen
} -> mc_result
```

`quadQmc spec` integrates `f` over `[lower, upper]` via randomized quasi-Monte Carlo over [`Qmc.sequence`](../../../random/sig/QMC.md#type-sequence) with `shifts` independent randomizations.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on empty/mismatched bounds, `samples < 1`, `shifts < 1`, or non-finite values.

**Equivalents** NAG `d01xb` (`nag_quad_md_qmc`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadqmc.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-quadqmc.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-quadqmc.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-quadqmc.samples"></a>`samples` | `int` |  |
| <a name="fld-quadqmc.shifts"></a>`shifts` | `int` |  |
| <a name="fld-quadqmc.sequence"></a>`sequence` | `Qmc.sequence` |  |
| <a name="fld-quadqmc.rng"></a>`rng` | `Random.gen` |  |

---

<sub>Generated by runedoc from lib/math/float/integrate\_sig.sml; do not edit.</sub>
