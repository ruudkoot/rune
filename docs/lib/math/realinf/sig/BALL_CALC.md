# signature BALL_CALC

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **BALL_CALC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/ball\_calc\_sig.sml](../../../../../lib/math/realinf/ball_calc_sig.sml) |

## Synopsis

```sml
signature BALL_CALC
structure BallCalc :> BALL_CALC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BallCalc`](../str/BallCalc.md) |  | [lib/math/realinf/ball\_calc.sml](../../../../../lib/math/realinf/ball_calc.sml) |

Certified arbitrary-precision numerical calculus: adaptive Gauss-Legendre
and tanh-sinh quadrature, Euler-Maclaurin summation, interval Newton /
Krawczyk root finding, and exact-polynomial root isolation and polishing.

## Contents

[Configuration types](#configuration-types) &middot;
[Certified quadrature and summation](#certified-quadrature-and-summation) &middot;
[Certified root finding and exact-polynomial root isolation](#certified-root-finding-and-exact-polynomial-root-isolation)

## Interface

<pre>
signature BALL_CALC =
sig
  type <a href="#type-quad_opts">quad_opts</a> = {
    <a href="#fld-quad_opts.prec">prec</a> : int,
    <a href="#fld-quad_opts.reltolbits">relTolBits</a> : int,
    <a href="#fld-quad_opts.abstolbits">absTolBits</a> : int,
    <a href="#fld-quad_opts.maxevals">maxEvals</a> : int,
    <a href="#fld-quad_opts.maxdepth">maxDepth</a> : int
  }
  type <a href="#type-root_opts">root_opts</a> = {
    <a href="#fld-root_opts.prec">prec</a> : int,
    <a href="#fld-root_opts.tolbits">tolBits</a> : int,
    <a href="#fld-root_opts.maxiters">maxIters</a> : int
  }
  datatype 'a <a href="#type-root_result">root_result</a> =
      <a href="#con-uniqueroot">UniqueRoot</a> of 'a
    | <a href="#con-uncertified">Uncertified</a> of 'a
    | <a href="#con-noroot">NoRoot</a>
  val <a href="#val-defaultquadopts">defaultQuadOpts</a> : quad_opts
  val <a href="#val-defaultrootopts">defaultRootOpts</a> : root_opts
  val <a href="#val-integratereal">integrateReal</a> : quad_opts -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-integraterealtanhsinh">integrateRealTanhSinh</a> : quad_opts -&gt; (int -&gt; RealBall.t -&gt; RealBall.t) * RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-integratecomplex">integrateComplex</a> : quad_opts -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sumeulermaclaurin">sumEulerMaclaurin</a> : {<a href="#fld-sumeulermaclaurin.prec">prec</a> : int, <a href="#fld-sumeulermaclaurin.maxterms">maxTerms</a> : int} -&gt;
                          {term : int -&gt; BallSeries.real_series -&gt; BallSeries.real_series,
                           tailBound : int -&gt; int -&gt; RealBall.t,
                           start : int,
                           order : int} -&gt; RealBall.t
  val <a href="#val-findrootreal">findRootReal</a> : root_opts -&gt; (int -&gt; RealBall.t -&gt; RealBall.t * RealBall.t) * RealBall.t -&gt; RealBall.t root_result
  val <a href="#val-findrootcomplex">findRootComplex</a> : root_opts -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t * ComplexBall.t) * ComplexBall.t -&gt;
                        ComplexBall.t root_result
  val <a href="#val-refinepolyrootreal">refinePolyRootReal</a> : root_opts -&gt; Rational.t list * RealBall.t -&gt; RealBall.t root_result
  val <a href="#val-refinepolyrootcomplex">refinePolyRootComplex</a> : root_opts -&gt; Rational.t list * ComplexBall.t -&gt; ComplexBall.t root_result
  val <a href="#val-isolaterealpolyroots">isolateRealPolyRoots</a> : int -&gt; Rational.t list -&gt; RealBall.t list
end
</pre>

## Configuration types

### <a name="type-quad_opts"></a>`quad_opts`

```sml
type quad_opts = {
  prec : int,
  relTolBits : int,
  absTolBits : int,
  maxEvals : int,
  maxDepth : int
}
```

Resource and accuracy options for certified numerical quadrature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_opts.prec"></a>`prec` | `int` |  |
| <a name="fld-quad_opts.reltolbits"></a>`relTolBits` | `int` |  |
| <a name="fld-quad_opts.abstolbits"></a>`absTolBits` | `int` |  |
| <a name="fld-quad_opts.maxevals"></a>`maxEvals` | `int` |  |
| <a name="fld-quad_opts.maxdepth"></a>`maxDepth` | `int` |  |

### <a name="type-root_opts"></a>`root_opts`

```sml
type root_opts = {
  prec : int,
  tolBits : int,
  maxIters : int
}
```

Resource and accuracy options for certified root finding and polishing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_opts.prec"></a>`prec` | `int` |  |
| <a name="fld-root_opts.tolbits"></a>`tolBits` | `int` |  |
| <a name="fld-root_opts.maxiters"></a>`maxIters` | `int` |  |

### <a name="type-root_result"></a>`root_result`

```sml
datatype 'a root_result =
    UniqueRoot of 'a
  | Uncertified of 'a
  | NoRoot
```

Outcome of certified root isolation / polishing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uniqueroot"></a>`UniqueRoot` | `'a` | Certified existence and uniqueness of a simple root inside the ball. |
| <a name="con-uncertified"></a>`Uncertified` | `'a` | Enclosing ball narrowed to budget without a uniqueness proof. |
| <a name="con-noroot"></a>`NoRoot` |  | Proven that no root lies in the initial search region. |

### <a name="val-defaultquadopts"></a>`defaultQuadOpts`

```sml
val defaultQuadOpts : quad_opts
```

Default quadrature options (`prec = 128`, `relTolBits = 100`, `absTolBits = 100`, `maxEvals = 16384`, `maxDepth = 16`).

### <a name="val-defaultrootopts"></a>`defaultRootOpts`

```sml
val defaultRootOpts : root_opts
```

Default root-finding options (`prec = 128`, `tolBits = 100`, `maxIters = 128`).

## Certified quadrature and summation

### <a name="val-integratereal"></a>`integrateReal`

```sml
val integrateReal : quad_opts -> (int -> ComplexBall.t -> ComplexBall.t) * RealBall.t * RealBall.t -> RealBall.t
```

`integrateReal opts (f, a, b)` computes a certified enclosure of `integral_a^b f(t) dt` via Gauss-Legendre.

The integrand `f` accepts a [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t) so Cauchy holomorphic bounds on Bernstein ellipses certify error.

### <a name="val-integraterealtanhsinh"></a>`integrateRealTanhSinh`

```sml
val integrateRealTanhSinh : quad_opts -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t
```

`integrateRealTanhSinh opts (f, a, b)` integrates `f` on `[a, b]` using tanh-sinh quadrature for endpoint singularities.

### <a name="val-integratecomplex"></a>`integrateComplex`

```sml
val integrateComplex : quad_opts -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`integrateComplex opts (f, a, b)` computes a certified complex line integral along segment `[a, b]`.

### <a name="val-sumeulermaclaurin"></a>`sumEulerMaclaurin`

```sml
val sumEulerMaclaurin : {prec : int, maxTerms : int} ->
                        {term : int -> BallSeries.real_series -> BallSeries.real_series,
                         tailBound : int -> int -> RealBall.t,
                         start : int,
                         order : int} -> RealBall.t
```

`sumEulerMaclaurin opts {term, tailBound, start, order}` certifies `sum_{k >= start} term(k)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sumeulermaclaurin.prec"></a>`prec` | `int` |  |
| <a name="fld-sumeulermaclaurin.maxterms"></a>`maxTerms` | `int` |  |

## Certified root finding and exact-polynomial root isolation

### <a name="val-findrootreal"></a>`findRootReal`

```sml
val findRootReal : root_opts -> (int -> RealBall.t -> RealBall.t * RealBall.t) * RealBall.t -> RealBall.t root_result
```

`findRootReal opts (fJet, bracket)` certifies a simple real root inside `bracket` via interval Newton.

### <a name="val-findrootcomplex"></a>`findRootComplex`

```sml
val findRootComplex : root_opts -> (int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t) * ComplexBall.t ->
                      ComplexBall.t root_result
```

`findRootComplex opts (fJet, box)` certifies a simple complex root inside `box` via Krawczyk iteration.

### <a name="val-refinepolyrootreal"></a>`refinePolyRootReal`

```sml
val refinePolyRootReal : root_opts -> Rational.t list * RealBall.t -> RealBall.t root_result
```

`refinePolyRootReal opts (coeffs, bracket)` polishes a real root of exact polynomial `sum c_k x^k`.

### <a name="val-refinepolyrootcomplex"></a>`refinePolyRootComplex`

```sml
val refinePolyRootComplex : root_opts -> Rational.t list * ComplexBall.t -> ComplexBall.t root_result
```

`refinePolyRootComplex opts (coeffs, box)` polishes a complex root of exact polynomial `sum c_k z^k`.

### <a name="val-isolaterealpolyroots"></a>`isolateRealPolyRoots`

```sml
val isolateRealPolyRoots : int -> Rational.t list -> RealBall.t list
```

`isolateRealPolyRoots prec coeffs` isolates all distinct real roots of exact polynomial `sum c_k x^k` in ascending order.

**Example** `List.length (isolateRealPolyRoots 64 [Rational.fromInt ~2, Rational.zero, Rational.one]) = 2`

---

<sub>Generated by runedoc from lib/math/realinf/ball\_calc\_sig.sml; do not edit.</sub>
