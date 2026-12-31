# signature SPECIAL_BALL

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics &rsaquo; **SPECIAL_BALL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 122 of 122 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/special\_ball\_sig.sml](../../../../../lib/math/realinf/special_ball_sig.sml) |

## Synopsis

```sml
signature SPECIAL_BALL
structure SpecialBall :> SPECIAL_BALL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpecialBall`](../str/SpecialBall.md) |  | [lib/math/realinf/special\_ball.sml](../../../../../lib/math/realinf/special_ball.sml) |

Rigorous real and complex special mathematical functions on [`RealBall.t`](../sig/REAL_BALL.md#type-t) and
[`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t) with mathematically proven truncation and asymptotic bounds.

**Equivalents** FLINT `arb_hypgeom`, `acb_hypgeom`, `acb_modular`, `acb_elliptic`; mpmath.

## Contents

[Bernoulli, Gamma, Beta and combinatorial functions](#bernoulli-gamma-beta-and-combinatorial-functions) &middot;
[Error, Fresnel, exponential and trigonometric integrals](#error-fresnel-exponential-and-trigonometric-integrals) &middot;
[Zeta, Hurwitz zeta, Dirichlet eta and polylogarithms](#zeta-hurwitz-zeta-dirichlet-eta-and-polylogarithms) &middot;
[Bessel and Airy functions](#bessel-and-airy-functions) &middot;
[Orthogonal polynomials and hypergeometric functions](#orthogonal-polynomials-and-hypergeometric-functions) &middot;
[Elliptic integrals, Jacobi theta and Weierstrass elliptic functions](#elliptic-integrals-jacobi-theta-and-weierstrass-elliptic-functions) &middot;
[Lambert W function](#lambert-w-function) &middot;
[Gamma half-integers, Tricomi U, and Bessel/Hankel additions](#gamma-half-integers-tricomi-u-and-besselhankel-additions) &middot;
[Lerch transcendent, multiple polylogarithms, and multiple zeta values](#lerch-transcendent-multiple-polylogarithms-and-multiple-zeta-values) &middot;
[Inverse Mellin transforms of Gamma products (Dokchitser/Molin kernels)](#inverse-mellin-transforms-of-gamma-products-dokchitsermolin-kernels) &middot;
[Dedekind eta, Weber functions, theta nulls, Jacobi elliptic, and roots of unity](#dedekind-eta-weber-functions-theta-nulls-jacobi-elliptic-and-roots-of-unity) &middot;
[Mathieu characteristic values and periodic functions](#mathieu-characteristic-values-and-periodic-functions)

## Interface

<pre>
signature SPECIAL_BALL =
sig
  val <a href="#val-bernoullirat">bernoulliRat</a> : int -&gt; Rational.t
  val <a href="#val-bernoulli">bernoulli</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-gammareal">gammaReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-gammacomplex">gammaComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-rgammareal">rgammaReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-rgammacomplex">rgammaComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-lgammareal">lgammaReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-lgammacomplex">lgammaComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-digammareal">digammaReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-digammacomplex">digammaComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-polygammareal">polygammaReal</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-polygammacomplex">polygammaComplex</a> : int -&gt; int * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-betareal">betaReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-betacomplex">betaComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-lbetareal">lbetaReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-factorial">factorial</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-risingfactorialreal">risingFactorialReal</a> : int -&gt; RealBall.t * int -&gt; RealBall.t
  val <a href="#val-risingfactorialcomplex">risingFactorialComplex</a> : int -&gt; ComplexBall.t * int -&gt; ComplexBall.t
  val <a href="#val-binomialreal">binomialReal</a> : int -&gt; RealBall.t * int -&gt; RealBall.t
  val <a href="#val-lowergammareal">lowerGammaReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-lowergammacomplex">lowerGammaComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-uppergammareal">upperGammaReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-uppergammacomplex">upperGammaComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-reggammap">regGammaP</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-reggammaq">regGammaQ</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-regbetai">regBetaI</a> : int -&gt; RealBall.t * RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-erfreal">erfReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-erfcomplex">erfComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-erfcreal">erfcReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-erfccomplex">erfcComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-erfireal">erfiReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-erficomplex">erfiComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-erfinv">erfinv</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-erfcinv">erfcinv</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-fresnels">fresnelS</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-fresnelc">fresnelC</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-expintei">expIntEi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-expinte1">expIntE1</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-expinten">expIntEn</a> : int -&gt; int * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-logintli">logIntLi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sinintsi">sinIntSi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-cosintci">cosIntCi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sinhintshi">sinhIntShi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-coshintchi">coshIntChi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-zetareal">zetaReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-zetacomplex">zetaComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-hurwitzzetareal">hurwitzZetaReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-hurwitzzetacomplex">hurwitzZetaComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-dirichletetareal">dirichletEtaReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-dirichletetacomplex">dirichletEtaComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-polylogreal">polylogReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-polylogcomplex">polylogComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-clausen">clausen</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-besseljreal">besselJReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-besseljcomplex">besselJComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-besselyreal">besselYReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-besselycomplex">besselYComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-besselireal">besselIReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-besselicomplex">besselIComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-besselkreal">besselKReal</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-besselkcomplex">besselKComplex</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-airyaireal">airyAiReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-airyaicomplex">airyAiComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-airybireal">airyBiReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-airybicomplex">airyBiComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-airyaiprimereal">airyAiPrimeReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-airyaiprimecomplex">airyAiPrimeComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-airybiprimereal">airyBiPrimeReal</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-airybiprimecomplex">airyBiPrimeComplex</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-chebyshevt">chebyshevT</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-chebyshevu">chebyshevU</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-legendrep">legendreP</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-legendreq">legendreQ</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-hermiteh">hermiteH</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-laguerrel">laguerreL</a> : int -&gt; int * RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-jacobip">jacobiP</a> : int -&gt; int * RealBall.t * RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-gegenbauerc">gegenbauerC</a> : int -&gt; int * RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-hypergeom0f1">hypergeom0F1</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-hypergeom1f1">hypergeom1F1</a> : int -&gt; ComplexBall.t * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-hypergeom2f1">hypergeom2F1</a> : int -&gt; ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-hypergeompfq">hypergeomPFQ</a> : int -&gt; ComplexBall.t list * ComplexBall.t list * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-elliptick">ellipticK</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-elliptice">ellipticE</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-ellipticpi">ellipticPi</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-carlsonrf">carlsonRF</a> : int -&gt; ComplexBall.t * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-carlsonrd">carlsonRD</a> : int -&gt; ComplexBall.t * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-carlsonrj">carlsonRJ</a> : int -&gt; ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-jacobitheta">jacobiTheta</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt;
                    {<a href="#fld-jacobitheta.t1">t1</a> : ComplexBall.t, <a href="#fld-jacobitheta.t2">t2</a> : ComplexBall.t, <a href="#fld-jacobitheta.t3">t3</a> : ComplexBall.t, <a href="#fld-jacobitheta.t4">t4</a> : ComplexBall.t}
  val <a href="#val-weierstrassinvariants">weierstrassInvariants</a> : int -&gt; ComplexBall.t -&gt;
                              {<a href="#fld-weierstrassinvariants.g2">g2</a> : ComplexBall.t, <a href="#fld-weierstrassinvariants.g3">g3</a> : ComplexBall.t, <a href="#fld-weierstrassinvariants.delta">delta</a> : ComplexBall.t}
  val <a href="#val-weierstrassp">weierstrassP</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-weierstrasspprime">weierstrassPPrime</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-weierstrasszeta">weierstrassZeta</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-weierstrasssigma">weierstrassSigma</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-lambertwreal">lambertWReal</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-lambertwcomplex">lambertWComplex</a> : int -&gt; int * ComplexBall.t -&gt; ComplexBall.t
  type <a href="#type-gamma_mellin_data">gamma_mellin_data</a>
  val <a href="#val-gammahalf">gammaHalf</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-hyperu">hyperU</a> : int -&gt; ComplexBall.t * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-besselh1">besselH1</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-besselh2">besselH2</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-besseljh">besselJH</a> : int -&gt; int * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-besseljzero">besselJZero</a> : int -&gt; RealBall.t * int -&gt; RealBall.t
  val <a href="#val-besselyzero">besselYZero</a> : int -&gt; RealBall.t * int -&gt; RealBall.t
  val <a href="#val-lerchphi">lerchPhi</a> : int -&gt; ComplexBall.t * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-lerchzeta">lerchZeta</a> : int -&gt; RealBall.t * ComplexBall.t * RealBall.t -&gt; ComplexBall.t
  val <a href="#val-polylogmult">polylogMult</a> : int -&gt; int list * ComplexBall.t list -&gt; ComplexBall.t
  val <a href="#val-zetamult">zetaMult</a> : int -&gt; int list -&gt; RealBall.t
  val <a href="#val-zetamultall">zetaMultAll</a> : int -&gt; int -&gt; RealBall.t vector
  val <a href="#val-zetamultconvert">zetaMultConvert</a> : int list * int -&gt; int list
  val <a href="#val-zetamultdual">zetaMultDual</a> : int list -&gt; int list
  val <a href="#val-gammamellininvinit">gammaMellinInvInit</a> : int -&gt; {<a href="#fld-gammamellininvinit.gammashifts">gammaShifts</a> : ComplexBall.t list, <a href="#fld-gammamellininvinit.derivorder">derivOrder</a> : int} -&gt; gamma_mellin_data
  val <a href="#val-gammamellininv">gammaMellinInv</a> : int -&gt; gamma_mellin_data * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-gammamellininvasymp">gammaMellinInvAsymp</a> : int -&gt; ComplexBall.t list * ComplexBall.t * int -&gt; ComplexBall.t
  val <a href="#val-dedekindeta">dedekindEta</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-weber">weber</a> : int -&gt; int * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-thetanull">thetaNull</a> : int -&gt; ComplexBall.t * int -&gt; ComplexBall.t
  val <a href="#val-elljacobi">ellJacobi</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; {<a href="#fld-elljacobi.sn">sn</a> : ComplexBall.t, <a href="#fld-elljacobi.cn">cn</a> : ComplexBall.t, <a href="#fld-elljacobi.dn">dn</a> : ComplexBall.t}
  val <a href="#val-rootsof1">rootsOf1</a> : int -&gt; int -&gt; ComplexBall.t
  val <a href="#val-mathieua">mathieuA</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-mathieub">mathieuB</a> : int -&gt; int * RealBall.t -&gt; RealBall.t
  val <a href="#val-mathieuce">mathieuCe</a> : int -&gt; int * RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-mathieuse">mathieuSe</a> : int -&gt; int * RealBall.t * RealBall.t -&gt; RealBall.t
end
</pre>

## Bernoulli, Gamma, Beta and combinatorial functions

### <a name="val-bernoullirat"></a>`bernoulliRat`

```sml
val bernoulliRat : int -> Rational.t
```

`bernoulliRat n` computes the exact `n`\-th Bernoulli number `B_n` (`B_1 = -1/2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`, or `Budget` if `n` exceeds budget.

**Example** `Rational.toString (bernoulliRat 2) = "1/6"`

### <a name="val-bernoulli"></a>`bernoulli`

```sml
val bernoulli : int -> int -> RealBall.t
```

`bernoulli prec n` encloses `B_n` as a [`RealBall.t`](../sig/REAL_BALL.md#type-t) at `prec` bits.

### <a name="val-gammareal"></a>`gammaReal`

```sml
val gammaReal : int -> RealBall.t -> RealBall.t
```

`gammaReal prec x` computes real Euler `Gamma(x)` via Stirling + Spira/Johansson bound.

### <a name="val-gammacomplex"></a>`gammaComplex`

```sml
val gammaComplex : int -> ComplexBall.t -> ComplexBall.t
```

`gammaComplex prec z` computes complex `Gamma(z)` via recurrence, reflection, and Stirling.

### <a name="val-rgammareal"></a>`rgammaReal`

```sml
val rgammaReal : int -> RealBall.t -> RealBall.t
```

`rgammaReal prec x` computes the entire reciprocal gamma function `1 / Gamma(x)`.

### <a name="val-rgammacomplex"></a>`rgammaComplex`

```sml
val rgammaComplex : int -> ComplexBall.t -> ComplexBall.t
```

`rgammaComplex prec z` computes the entire complex reciprocal gamma function `1 / Gamma(z)`.

### <a name="val-lgammareal"></a>`lgammaReal`

```sml
val lgammaReal : int -> RealBall.t -> RealBall.t
```

`lgammaReal prec x` computes `ln (Gamma(x))` for positive real `x`.

### <a name="val-lgammacomplex"></a>`lgammaComplex`

```sml
val lgammaComplex : int -> ComplexBall.t -> ComplexBall.t
```

`lgammaComplex prec z` computes the principal branch of `ln Gamma(z)` (DLMF cut `(-inf, 0]`).

### <a name="val-digammareal"></a>`digammaReal`

```sml
val digammaReal : int -> RealBall.t -> RealBall.t
```

`digammaReal prec x` computes the logarithmic derivative `psi(x) = Gamma'(x) / Gamma(x)`.

### <a name="val-digammacomplex"></a>`digammaComplex`

```sml
val digammaComplex : int -> ComplexBall.t -> ComplexBall.t
```

`digammaComplex prec z` computes complex `psi(z) = Gamma'(z) / Gamma(z)`.

### <a name="val-polygammareal"></a>`polygammaReal`

```sml
val polygammaReal : int -> int * RealBall.t -> RealBall.t
```

`polygammaReal prec (n, x)` computes `psi^(n)(x)` for integer order `n >= 0`.

### <a name="val-polygammacomplex"></a>`polygammaComplex`

```sml
val polygammaComplex : int -> int * ComplexBall.t -> ComplexBall.t
```

`polygammaComplex prec (n, z)` computes complex `psi^(n)(z)` for integer order `n >= 0`.

### <a name="val-betareal"></a>`betaReal`

```sml
val betaReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`betaReal prec (a, b)` computes Euler's beta function `Gamma(a) * Gamma(b) / Gamma(a + b)`.

### <a name="val-betacomplex"></a>`betaComplex`

```sml
val betaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`betaComplex prec (a, b)` computes complex `B(a, b) = Gamma(a) * Gamma(b) / Gamma(a + b)`.

### <a name="val-lbetareal"></a>`lbetaReal`

```sml
val lbetaReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`lbetaReal prec (a, b)` computes `ln B(a, b)` for positive `a` and `b`.

### <a name="val-factorial"></a>`factorial`

```sml
val factorial : int -> int -> RealBall.t
```

`factorial prec n` computes `n!` as a [`RealBall.t`](../sig/REAL_BALL.md#type-t) (`n >= 0`).

### <a name="val-risingfactorialreal"></a>`risingFactorialReal`

```sml
val risingFactorialReal : int -> RealBall.t * int -> RealBall.t
```

`risingFactorialReal prec (x, n)` computes Pochhammer `(x)_n = Gamma(x + n) / Gamma(x)`.

### <a name="val-risingfactorialcomplex"></a>`risingFactorialComplex`

```sml
val risingFactorialComplex : int -> ComplexBall.t * int -> ComplexBall.t
```

`risingFactorialComplex prec (z, n)` computes complex Pochhammer `(z)_n`.

### <a name="val-binomialreal"></a>`binomialReal`

```sml
val binomialReal : int -> RealBall.t * int -> RealBall.t
```

`binomialReal prec (x, k)` computes generalized binomial coefficient `C(x, k)` (`k >= 0`).

### <a name="val-lowergammareal"></a>`lowerGammaReal`

```sml
val lowerGammaReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`lowerGammaReal prec (s, x)` computes the lower incomplete gamma `gamma(s, x)`.

### <a name="val-lowergammacomplex"></a>`lowerGammaComplex`

```sml
val lowerGammaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`lowerGammaComplex prec (s, z)` computes complex lower incomplete gamma `gamma(s, z)`.

### <a name="val-uppergammareal"></a>`upperGammaReal`

```sml
val upperGammaReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`upperGammaReal prec (s, x)` computes the upper incomplete gamma `Gamma(s, x)`.

### <a name="val-uppergammacomplex"></a>`upperGammaComplex`

```sml
val upperGammaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`upperGammaComplex prec (s, z)` computes complex upper incomplete gamma `Gamma(s, z)`.

### <a name="val-reggammap"></a>`regGammaP`

```sml
val regGammaP : int -> RealBall.t * RealBall.t -> RealBall.t
```

`regGammaP prec (a, x)` computes regularized lower incomplete gamma `P(a, x) = gamma(a, x) / Gamma(a)`.

### <a name="val-reggammaq"></a>`regGammaQ`

```sml
val regGammaQ : int -> RealBall.t * RealBall.t -> RealBall.t
```

`regGammaQ prec (a, x)` computes regularized upper incomplete gamma `Q(a, x) = Gamma(a, x) / Gamma(a)`.

### <a name="val-regbetai"></a>`regBetaI`

```sml
val regBetaI : int -> RealBall.t * RealBall.t * RealBall.t -> RealBall.t
```

`regBetaI prec (a, b, x)` computes regularized incomplete beta `I_x(a, b)` for `a, b > 0`, `x in [0, 1]`.

## Error, Fresnel, exponential and trigonometric integrals

### <a name="val-erfreal"></a>`erfReal`

```sml
val erfReal : int -> RealBall.t -> RealBall.t
```

`erfReal prec x` computes the real Gauss error function `erf x`.

### <a name="val-erfcomplex"></a>`erfComplex`

```sml
val erfComplex : int -> ComplexBall.t -> ComplexBall.t
```

`erfComplex prec z` computes the entire complex error function `erf z`.

### <a name="val-erfcreal"></a>`erfcReal`

```sml
val erfcReal : int -> RealBall.t -> RealBall.t
```

`erfcReal prec x` computes `1 - erf x` accurately in the tails.

### <a name="val-erfccomplex"></a>`erfcComplex`

```sml
val erfcComplex : int -> ComplexBall.t -> ComplexBall.t
```

`erfcComplex prec z` computes complex `erfc z = 1 - erf z`.

### <a name="val-erfireal"></a>`erfiReal`

```sml
val erfiReal : int -> RealBall.t -> RealBall.t
```

`erfiReal prec x` computes the real imaginary error function `-i * erf (i * x)`.

### <a name="val-erficomplex"></a>`erfiComplex`

```sml
val erfiComplex : int -> ComplexBall.t -> ComplexBall.t
```

`erfiComplex prec z` computes complex `erfi z = -i * erf (i * z)`.

### <a name="val-erfinv"></a>`erfinv`

```sml
val erfinv : int -> RealBall.t -> RealBall.t
```

`erfinv prec y` computes the inverse error function on `(-1, 1)` with certified bracketing.

### <a name="val-erfcinv"></a>`erfcinv`

```sml
val erfcinv : int -> RealBall.t -> RealBall.t
```

`erfcinv prec y` computes the inverse complementary error function on `(0, 2)`.

### <a name="val-fresnels"></a>`fresnelS`

```sml
val fresnelS : int -> RealBall.t -> RealBall.t
```

`fresnelS prec x` computes the normalized Fresnel sine integral `S(x)`.

### <a name="val-fresnelc"></a>`fresnelC`

```sml
val fresnelC : int -> RealBall.t -> RealBall.t
```

`fresnelC prec x` computes the normalized Fresnel cosine integral `C(x)`.

### <a name="val-expintei"></a>`expIntEi`

```sml
val expIntEi : int -> RealBall.t -> RealBall.t
```

`expIntEi prec x` computes the Cauchy principal value exponential integral `Ei(x)`.

### <a name="val-expinte1"></a>`expIntE1`

```sml
val expIntE1 : int -> ComplexBall.t -> ComplexBall.t
```

`expIntE1 prec z` computes the principal complex exponential integral `E_1(z)`.

### <a name="val-expinten"></a>`expIntEn`

```sml
val expIntEn : int -> int * ComplexBall.t -> ComplexBall.t
```

`expIntEn prec (n, z)` computes the generalized exponential integral `E_n(z)` (`n >= 0`).

### <a name="val-logintli"></a>`logIntLi`

```sml
val logIntLi : int -> RealBall.t -> RealBall.t
```

`logIntLi prec x` computes the logarithmic integral `li(x) = Ei(ln x)` for `x > 0`, `x <> 1`.

### <a name="val-sinintsi"></a>`sinIntSi`

```sml
val sinIntSi : int -> RealBall.t -> RealBall.t
```

`sinIntSi prec x` computes the sine integral `Si(x) = integral_0^x (sin t / t) dt`.

### <a name="val-cosintci"></a>`cosIntCi`

```sml
val cosIntCi : int -> RealBall.t -> RealBall.t
```

`cosIntCi prec x` computes the cosine integral `Ci(x)` for `x > 0`.

### <a name="val-sinhintshi"></a>`sinhIntShi`

```sml
val sinhIntShi : int -> RealBall.t -> RealBall.t
```

`sinhIntShi prec x` computes the hyperbolic sine integral `Shi(x)`.

### <a name="val-coshintchi"></a>`coshIntChi`

```sml
val coshIntChi : int -> RealBall.t -> RealBall.t
```

`coshIntChi prec x` computes the hyperbolic cosine integral `Chi(x)` for `x > 0`.

## Zeta, Hurwitz zeta, Dirichlet eta and polylogarithms

### <a name="val-zetareal"></a>`zetaReal`

```sml
val zetaReal : int -> RealBall.t -> RealBall.t
```

`zetaReal prec s` computes the real Riemann zeta function `zeta(s)` via Euler-Maclaurin.

### <a name="val-zetacomplex"></a>`zetaComplex`

```sml
val zetaComplex : int -> ComplexBall.t -> ComplexBall.t
```

`zetaComplex prec s` computes the complex Riemann zeta function `zeta(s)` across all of C.

### <a name="val-hurwitzzetareal"></a>`hurwitzZetaReal`

```sml
val hurwitzZetaReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`hurwitzZetaReal prec (s, a)` computes the real Hurwitz zeta function `zeta(s, a)`.

### <a name="val-hurwitzzetacomplex"></a>`hurwitzZetaComplex`

```sml
val hurwitzZetaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`hurwitzZetaComplex prec (s, a)` computes the complex Hurwitz zeta function `zeta(s, a)`.

### <a name="val-dirichletetareal"></a>`dirichletEtaReal`

```sml
val dirichletEtaReal : int -> RealBall.t -> RealBall.t
```

`dirichletEtaReal prec s` computes the entire Dirichlet eta function `(1 - 2^(1 - s)) * zeta(s)`.

### <a name="val-dirichletetacomplex"></a>`dirichletEtaComplex`

```sml
val dirichletEtaComplex : int -> ComplexBall.t -> ComplexBall.t
```

`dirichletEtaComplex prec s` computes the complex Dirichlet eta function `eta(s)`.

### <a name="val-polylogreal"></a>`polylogReal`

```sml
val polylogReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`polylogReal prec (s, x)` computes the real polylogarithm `Li_s(x)` for `x <= 1` (`Li_s(1) = zeta(s)` for `s > 1`).

### <a name="val-polylogcomplex"></a>`polylogComplex`

```sml
val polylogComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`polylogComplex prec (s, z)` computes the principal complex polylogarithm `Li_s(z)` (cut `[1, +inf)`).

### <a name="val-clausen"></a>`clausen`

```sml
val clausen : int -> RealBall.t -> RealBall.t
```

`clausen prec x` computes the Clausen function `Cl_2(x) = Im(Li_2(e^(i * x)))`.

## Bessel and Airy functions

### <a name="val-besseljreal"></a>`besselJReal`

```sml
val besselJReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`besselJReal prec (nu, x)` computes the real Bessel function of the first kind `J_nu(x)`.

### <a name="val-besseljcomplex"></a>`besselJComplex`

```sml
val besselJComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`besselJComplex prec (nu, z)` computes complex `J_nu(z)`.

### <a name="val-besselyreal"></a>`besselYReal`

```sml
val besselYReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`besselYReal prec (nu, x)` computes the real Bessel function of the second kind `Y_nu(x)`.

### <a name="val-besselycomplex"></a>`besselYComplex`

```sml
val besselYComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`besselYComplex prec (nu, z)` computes complex `Y_nu(z)`.

### <a name="val-besselireal"></a>`besselIReal`

```sml
val besselIReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`besselIReal prec (nu, x)` computes the modified Bessel function of the first kind `I_nu(x)`.

### <a name="val-besselicomplex"></a>`besselIComplex`

```sml
val besselIComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`besselIComplex prec (nu, z)` computes complex `I_nu(z)`.

### <a name="val-besselkreal"></a>`besselKReal`

```sml
val besselKReal : int -> RealBall.t * RealBall.t -> RealBall.t
```

`besselKReal prec (nu, x)` computes the modified Bessel function of the second kind `K_nu(x)`.

### <a name="val-besselkcomplex"></a>`besselKComplex`

```sml
val besselKComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`besselKComplex prec (nu, z)` computes complex `K_nu(z)`.

### <a name="val-airyaireal"></a>`airyAiReal`

```sml
val airyAiReal : int -> RealBall.t -> RealBall.t
```

`airyAiReal prec x` computes the real Airy function `Ai(x)`.

### <a name="val-airyaicomplex"></a>`airyAiComplex`

```sml
val airyAiComplex : int -> ComplexBall.t -> ComplexBall.t
```

`airyAiComplex prec z` computes the entire complex Airy function `Ai(z)`.

### <a name="val-airybireal"></a>`airyBiReal`

```sml
val airyBiReal : int -> RealBall.t -> RealBall.t
```

`airyBiReal prec x` computes the real Airy function `Bi(x)`.

### <a name="val-airybicomplex"></a>`airyBiComplex`

```sml
val airyBiComplex : int -> ComplexBall.t -> ComplexBall.t
```

`airyBiComplex prec z` computes the entire complex Airy function `Bi(z)`.

### <a name="val-airyaiprimereal"></a>`airyAiPrimeReal`

```sml
val airyAiPrimeReal : int -> RealBall.t -> RealBall.t
```

`airyAiPrimeReal prec x` computes the real derivative `Ai'(x)`.

### <a name="val-airyaiprimecomplex"></a>`airyAiPrimeComplex`

```sml
val airyAiPrimeComplex : int -> ComplexBall.t -> ComplexBall.t
```

`airyAiPrimeComplex prec z` computes complex `Ai'(z)`.

### <a name="val-airybiprimereal"></a>`airyBiPrimeReal`

```sml
val airyBiPrimeReal : int -> RealBall.t -> RealBall.t
```

`airyBiPrimeReal prec x` computes the real derivative `Bi'(x)`.

### <a name="val-airybiprimecomplex"></a>`airyBiPrimeComplex`

```sml
val airyBiPrimeComplex : int -> ComplexBall.t -> ComplexBall.t
```

`airyBiPrimeComplex prec z` computes complex `Bi'(z)`.

## Orthogonal polynomials and hypergeometric functions

### <a name="val-chebyshevt"></a>`chebyshevT`

```sml
val chebyshevT : int -> int * RealBall.t -> RealBall.t
```

`chebyshevT prec (n, x)` computes the Chebyshev polynomial of the first kind `T_n(x)`.

### <a name="val-chebyshevu"></a>`chebyshevU`

```sml
val chebyshevU : int -> int * RealBall.t -> RealBall.t
```

`chebyshevU prec (n, x)` computes the Chebyshev polynomial of the second kind `U_n(x)`.

### <a name="val-legendrep"></a>`legendreP`

```sml
val legendreP : int -> int * RealBall.t -> RealBall.t
```

`legendreP prec (n, x)` computes the Legendre polynomial `P_n(x)` (`n >= 0`).

### <a name="val-legendreq"></a>`legendreQ`

```sml
val legendreQ : int -> int * RealBall.t -> RealBall.t
```

`legendreQ prec (n, x)` computes the Legendre function of the second kind `Q_n(x)` on `(-1, 1)`.

### <a name="val-hermiteh"></a>`hermiteH`

```sml
val hermiteH : int -> int * RealBall.t -> RealBall.t
```

`hermiteH prec (n, x)` computes the physicist's Hermite polynomial `H_n(x)` (`n >= 0`).

### <a name="val-laguerrel"></a>`laguerreL`

```sml
val laguerreL : int -> int * RealBall.t * RealBall.t -> RealBall.t
```

`laguerreL prec (n, alpha, x)` computes the generalized Laguerre polynomial `L_n^(alpha)(x)`.

### <a name="val-jacobip"></a>`jacobiP`

```sml
val jacobiP : int -> int * RealBall.t * RealBall.t * RealBall.t -> RealBall.t
```

`jacobiP prec (n, alpha, beta, x)` computes the Jacobi polynomial `P_n^(alpha, beta)(x)`.

### <a name="val-gegenbauerc"></a>`gegenbauerC`

```sml
val gegenbauerC : int -> int * RealBall.t * RealBall.t -> RealBall.t
```

`gegenbauerC prec (n, lambda, x)` computes the Gegenbauer ultraspherical polynomial `C_n^(lambda)(x)`.

### <a name="val-hypergeom0f1"></a>`hypergeom0F1`

```sml
val hypergeom0F1 : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`hypergeom0F1 prec (b, z)` computes the confluent hypergeometric limit function `0F1(; b; z)`.

### <a name="val-hypergeom1f1"></a>`hypergeom1F1`

```sml
val hypergeom1F1 : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`hypergeom1F1 prec (a, b, z)` computes Kummer's confluent hypergeometric function `1F1(a; b; z)`.

### <a name="val-hypergeom2f1"></a>`hypergeom2F1`

```sml
val hypergeom2F1 : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`hypergeom2F1 prec (a, b, c, z)` computes Gauss's hypergeometric function `2F1(a, b; c; z)` with analytic continuation.

### <a name="val-hypergeompfq"></a>`hypergeomPFQ`

```sml
val hypergeomPFQ : int -> ComplexBall.t list * ComplexBall.t list * ComplexBall.t -> ComplexBall.t
```

`hypergeomPFQ prec (aList, bList, z)` computes generalized `pFq(a_1..a_p; b_1..b_q; z)` on its convergence disk.

## Elliptic integrals, Jacobi theta and Weierstrass elliptic functions

### <a name="val-elliptick"></a>`ellipticK`

```sml
val ellipticK : int -> ComplexBall.t -> ComplexBall.t
```

`ellipticK prec m` computes the complete elliptic integral of the first kind `K(m)` via AGM.

### <a name="val-elliptice"></a>`ellipticE`

```sml
val ellipticE : int -> ComplexBall.t -> ComplexBall.t
```

`ellipticE prec m` computes the complete elliptic integral of the second kind `E(m)` via AGM.

### <a name="val-ellipticpi"></a>`ellipticPi`

```sml
val ellipticPi : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`ellipticPi prec (n, m)` computes the complete elliptic integral of the third kind `Pi(n, m)`.

### <a name="val-carlsonrf"></a>`carlsonRF`

```sml
val carlsonRF : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`carlsonRF prec (x, y, z)` computes Carlson's symmetric elliptic integral `R_F(x, y, z)`.

### <a name="val-carlsonrd"></a>`carlsonRD`

```sml
val carlsonRD : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`carlsonRD prec (x, y, z)` computes Carlson's symmetric elliptic integral `R_D(x, y, z)`.

### <a name="val-carlsonrj"></a>`carlsonRJ`

```sml
val carlsonRJ : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`carlsonRJ prec (x, y, z, p)` computes Carlson's symmetric elliptic integral `R_J(x, y, z, p)`.

### <a name="val-jacobitheta"></a>`jacobiTheta`

```sml
val jacobiTheta : int -> ComplexBall.t * ComplexBall.t ->
                  {t1 : ComplexBall.t, t2 : ComplexBall.t, t3 : ComplexBall.t, t4 : ComplexBall.t}
```

`jacobiTheta prec (z, tau)` computes `(theta_1, theta_2, theta_3, theta_4)` at `(z, tau)` with `Im tau > 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jacobitheta.t1"></a>`t1` | `ComplexBall.t` |  |
| <a name="fld-jacobitheta.t2"></a>`t2` | `ComplexBall.t` |  |
| <a name="fld-jacobitheta.t3"></a>`t3` | `ComplexBall.t` |  |
| <a name="fld-jacobitheta.t4"></a>`t4` | `ComplexBall.t` |  |

### <a name="val-weierstrassinvariants"></a>`weierstrassInvariants`

```sml
val weierstrassInvariants : int -> ComplexBall.t ->
                            {g2 : ComplexBall.t, g3 : ComplexBall.t, delta : ComplexBall.t}
```

`weierstrassInvariants prec tau` computes lattice invariants `(g_2, g_3, Delta)` for `Z + tau * Z` (`Im tau > 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weierstrassinvariants.g2"></a>`g2` | `ComplexBall.t` |  |
| <a name="fld-weierstrassinvariants.g3"></a>`g3` | `ComplexBall.t` |  |
| <a name="fld-weierstrassinvariants.delta"></a>`delta` | `ComplexBall.t` |  |

### <a name="val-weierstrassp"></a>`weierstrassP`

```sml
val weierstrassP : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`weierstrassP prec (z, tau)` computes Weierstrass elliptic function `wp(z; 1, tau)` (`Im tau > 0`).

### <a name="val-weierstrasspprime"></a>`weierstrassPPrime`

```sml
val weierstrassPPrime : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`weierstrassPPrime prec (z, tau)` computes the derivative `wp'(z; 1, tau)` (`Im tau > 0`).

### <a name="val-weierstrasszeta"></a>`weierstrassZeta`

```sml
val weierstrassZeta : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`weierstrassZeta prec (z, tau)` computes the Weierstrass zeta function `zeta_W(z; 1, tau)` (`Im tau > 0`).

### <a name="val-weierstrasssigma"></a>`weierstrassSigma`

```sml
val weierstrassSigma : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`weierstrassSigma prec (z, tau)` computes the entire Weierstrass sigma function `sigma(z; 1, tau)` (`Im tau > 0`).

## Lambert W function

### <a name="val-lambertwreal"></a>`lambertWReal`

```sml
val lambertWReal : int -> int * RealBall.t -> RealBall.t
```

`lambertWReal prec (branch, x)` computes real Lambert `W_0(x)` (`branch = 0`) or `W_{-1}(x)` (`branch = ~1`).

### <a name="val-lambertwcomplex"></a>`lambertWComplex`

```sml
val lambertWComplex : int -> int * ComplexBall.t -> ComplexBall.t
```

`lambertWComplex prec (branch, z)` computes complex Lambert `W_k(z)` certified by Krawczyk iteration.

## Gamma half-integers, Tricomi U, and Bessel/Hankel additions

### <a name="type-gamma_mellin_data"></a>`gamma_mellin_data`

```sml
type gamma_mellin_data
```

Precomputed inverse Mellin transform data for Gamma products (`L`\-function kernels).

### <a name="val-gammahalf"></a>`gammaHalf`

```sml
val gammaHalf : int -> int -> RealBall.t
```

`gammaHalf prec n` computes `Gamma(n + 1/2)` as a certified [`RealBall.t`](../sig/REAL_BALL.md#type-t).

**Equivalents** PARI/GP `gammah`.

### <a name="val-hyperu"></a>`hyperU`

```sml
val hyperU : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`hyperU prec (a, b, z)` computes Tricomi's confluent hypergeometric function `U(a, b, z)`.

**Equivalents** PARI/GP `hyperu`; FLINT `acb_hypgeom_u`; Mathematica `HypergeometricU`; mpmath `hyperu`.

### <a name="val-besselh1"></a>`besselH1`

```sml
val besselH1 : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`besselH1 prec (nu, z)` computes the Hankel function of the first kind `H_nu^(1)(z)`.

**Equivalents** PARI/GP `besselh1`; Mathematica `HankelH1`; mpmath `hankel1`.

### <a name="val-besselh2"></a>`besselH2`

```sml
val besselH2 : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`besselH2 prec (nu, z)` computes the Hankel function of the second kind `H_nu^(2)(z)`.

**Equivalents** PARI/GP `besselh2`; Mathematica `HankelH2`; mpmath `hankel2`.

### <a name="val-besseljh"></a>`besselJH`

```sml
val besselJH : int -> int * ComplexBall.t -> ComplexBall.t
```

`besselJH prec (n, z)` computes `J_{n + 1/2}(z)` for integer `n`.

**Equivalents** PARI/GP `besseljh`.

### <a name="val-besseljzero"></a>`besselJZero`

```sml
val besselJZero : int -> RealBall.t * int -> RealBall.t
```

`besselJZero prec (nu, k)` computes the `k`\-th positive zero (`k >= 1`) of `J_nu(x)` (`nu > ~1`).

**Equivalents** PARI/GP `besseljzero`; Mathematica `BesselJZero`; mpmath `besseljzero`.

### <a name="val-besselyzero"></a>`besselYZero`

```sml
val besselYZero : int -> RealBall.t * int -> RealBall.t
```

`besselYZero prec (nu, k)` computes the `k`\-th positive zero (`k >= 1`) of `Y_nu(x)` (`nu > ~1`).

**Equivalents** PARI/GP `besselyzero`; Mathematica `BesselYZero`; mpmath `besselyzero`.

## Lerch transcendent, multiple polylogarithms, and multiple zeta values

### <a name="val-lerchphi"></a>`lerchPhi`

```sml
val lerchPhi : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`lerchPhi prec (lam, s, a)` computes the Lerch transcendent `Phi(lam, s, a) = sum_{n>=0} lam^n / (n + a)^s`.

**Equivalents** PARI/GP `lerchphi`; FLINT `acb_dirichlet_lerch_phi`; Mathematica `LerchPhi`; mpmath `lerchphi`.

### <a name="val-lerchzeta"></a>`lerchZeta`

```sml
val lerchZeta : int -> RealBall.t * ComplexBall.t * RealBall.t -> ComplexBall.t
```

`lerchZeta prec (lam, s, a)` computes the Lerch zeta function `L(lam, s, a) = sum_{n>=0} exp(2*pi*i*n*lam) / (n + a)^s`.

**Equivalents** PARI/GP `lerchzeta`.

### <a name="val-polylogmult"></a>`polylogMult`

```sml
val polylogMult : int -> int list * ComplexBall.t list -> ComplexBall.t
```

`polylogMult prec (sList, zList)` computes the multiple polylogarithm `Li_{s_1, ..., s_r}(z_1, ..., z_r)`.

**Equivalents** PARI/GP `polylogmult`.

### <a name="val-zetamult"></a>`zetaMult`

```sml
val zetaMult : int -> int list -> RealBall.t
```

`zetaMult prec sList` computes the multiple zeta value `zeta(s_1, ..., s_r)` (`s_1 >= 2`).

**Equivalents** PARI/GP `zetamult`.

### <a name="val-zetamultall"></a>`zetaMultAll`

```sml
val zetaMultAll : int -> int -> RealBall.t vector
```

`zetaMultAll prec weight` computes all multiple zeta values up to `weight` indexed by binary compositions.

**Equivalents** PARI/GP `zetamultall`.

### <a name="val-zetamultconvert"></a>`zetaMultConvert`

```sml
val zetaMultConvert : int list * int -> int list
```

`zetaMultConvert (sList, formatFlag)` converts between evec, avec, and index MZV representations.

**Equivalents** PARI/GP `zetamultconvert`.

### <a name="val-zetamultdual"></a>`zetaMultDual`

```sml
val zetaMultDual : int list -> int list
```

`zetaMultDual sList` computes the dual admissible MZV index tuple of `sList`.

**Equivalents** PARI/GP `zetamultdual`.

## Inverse Mellin transforms of Gamma products (Dokchitser/Molin kernels)

### <a name="val-gammamellininvinit"></a>`gammaMellinInvInit`

```sml
val gammaMellinInvInit : int -> {gammaShifts : ComplexBall.t list, derivOrder : int} -> gamma_mellin_data
```

`gammaMellinInvInit prec {gammaShifts, derivOrder}` precomputes inverse Mellin data for `prod Gamma((s + a_j)/2)`.

**Equivalents** PARI/GP `gammamellininvinit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gammamellininvinit.gammashifts"></a>`gammaShifts` | `ComplexBall.t list` |  |
| <a name="fld-gammamellininvinit.derivorder"></a>`derivOrder` | `int` |  |

### <a name="val-gammamellininv"></a>`gammaMellinInv`

```sml
val gammaMellinInv : int -> gamma_mellin_data * ComplexBall.t -> ComplexBall.t
```

`gammaMellinInv prec (data, t)` evaluates the inverse Mellin transform `K(t)` at `t`.

**Equivalents** PARI/GP `gammamellininv`.

### <a name="val-gammamellininvasymp"></a>`gammaMellinInvAsymp`

```sml
val gammaMellinInvAsymp : int -> ComplexBall.t list * ComplexBall.t * int -> ComplexBall.t
```

`gammaMellinInvAsymp prec (gammaShifts, t, derivOrder)` evaluates the asymptotic expansion of `K(t)` for large `t`.

**Equivalents** PARI/GP `gammamellininvasymp`.

## Dedekind eta, Weber functions, theta nulls, Jacobi elliptic, and roots of unity

### <a name="val-dedekindeta"></a>`dedekindEta`

```sml
val dedekindEta : int -> ComplexBall.t -> ComplexBall.t
```

`dedekindEta prec tau` computes Dedekind's eta function `eta(tau)` on the upper half-plane `Im(tau) > 0`.

**Equivalents** PARI/GP `eta`; FLINT `acb_modular_eta`; Mathematica `DedekindEta`; SageMath `dedekind_eta`.

### <a name="val-weber"></a>`weber`

```sml
val weber : int -> int * ComplexBall.t -> ComplexBall.t
```

`weber prec (kind, tau)` computes Weber's modular functions `f(tau)` (`kind=0`), `f_1(tau)` (`kind=1`), or `f_2(tau)` (`kind=2`).

**Equivalents** PARI/GP [`weber`](#val-weber).

### <a name="val-thetanull"></a>`thetaNull`

```sml
val thetaNull : int -> ComplexBall.t * int -> ComplexBall.t
```

`thetaNull prec (q, k)` evaluates `theta_1^(k)(0, q)` / theta nullwert derivatives.

**Equivalents** PARI/GP `thetanull`, `thetanullk`.

### <a name="val-elljacobi"></a>`ellJacobi`

```sml
val ellJacobi : int -> ComplexBall.t * ComplexBall.t -> {sn : ComplexBall.t, cn : ComplexBall.t, dn : ComplexBall.t}
```

`ellJacobi prec (z, tau)` computes the Jacobi elliptic triple `(sn, cn, dn)` at `(z, tau)`.

**Equivalents** PARI/GP `elljacobi`; FLINT `acb_elliptic_p`; Mathematica `JacobiSN`, `JacobiCN`, `JacobiDN`; mpmath `ellipfun`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elljacobi.sn"></a>`sn` | `ComplexBall.t` |  |
| <a name="fld-elljacobi.cn"></a>`cn` | `ComplexBall.t` |  |
| <a name="fld-elljacobi.dn"></a>`dn` | `ComplexBall.t` |  |

### <a name="val-rootsof1"></a>`rootsOf1`

```sml
val rootsOf1 : int -> int -> ComplexBall.t
```

`rootsOf1 prec n` computes the primitive `n`\-th root of unity `exp(2*pi*i/n)` (`n >= 1`).

**Equivalents** PARI/GP `rootsof1`.

## Mathieu characteristic values and periodic functions

### <a name="val-mathieua"></a>`mathieuA`

```sml
val mathieuA : int -> int * RealBall.t -> RealBall.t
```

`mathieuA prec (r, q)` computes the characteristic value `a_r(q)` of the even periodic Mathieu function (`r >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0`.

**Equivalents** NAG Mark 31.1 `S22` (`s22za`); SciPy `special.mathieu_a`; Mathematica `MathieuCharacteristicA`.

### <a name="val-mathieub"></a>`mathieuB`

```sml
val mathieuB : int -> int * RealBall.t -> RealBall.t
```

`mathieuB prec (r, q)` computes the characteristic value `b_r(q)` of the odd periodic Mathieu function (`r >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 1`.

**Equivalents** NAG Mark 31.1 `S22` (`s22za`); SciPy `special.mathieu_b`; Mathematica `MathieuCharacteristicB`.

### <a name="val-mathieuce"></a>`mathieuCe`

```sml
val mathieuCe : int -> int * RealBall.t * RealBall.t -> RealBall.t
```

`mathieuCe prec (r, q, x)` computes the even periodic Mathieu function `ce_r(x, q)` in radians (`r >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0`.

**Equivalents** NAG Mark 31.1 `S22`; SciPy `special.mathieu_cem`; Mathematica `MathieuC`.

### <a name="val-mathieuse"></a>`mathieuSe`

```sml
val mathieuSe : int -> int * RealBall.t * RealBall.t -> RealBall.t
```

`mathieuSe prec (r, q, x)` computes the odd periodic Mathieu function `se_r(x, q)` in radians (`r >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 1`.

**Equivalents** NAG Mark 31.1 `S22`; SciPy `special.mathieu_sem`; Mathematica `MathieuS`.

---

<sub>Generated by runedoc from lib/math/realinf/special\_ball\_sig.sml; do not edit.</sub>
