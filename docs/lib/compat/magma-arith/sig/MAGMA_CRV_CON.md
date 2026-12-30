# signature MAGMA_CRV_CON

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_CON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_quat\_conic\_sig.sml](../../../../../lib/compat/magma/arith/magma_quat_conic_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_CON
structure MagmaCrvCon :> MAGMA_CRV_CON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvCon`](../str/MagmaCrvCon.md) | Magma V2.30 typed Rational Curves and Conics compatibility facade (`H130`). | [lib/compat/magma/arith/magma\_quat\_conic.sml](../../../../../lib/compat/magma/arith/magma_quat_conic.sml) |

Magma V2.30 Rational Curves and Conics compatibility facade (`H130`).

**Equivalents** Magma V2.30 `H130` ([`Conic`](#val-conic), [`LegendrePolynomial`](#val-legendrepolynomial),
[`Discriminant`](#val-discriminant), [`IsNonsingular`](#val-isnonsingular), [`HasRationalPoint`](#val-hasrationalpoint), [`RationalPoint`](#val-rationalpoint),
[`Parametrization`](#val-parametrization), [`BadPrimes`](#val-badprimes), [`QuaternionAlgebra`](#val-quaternionalgebra)).

## Interface

<pre>
signature MAGMA_CRV_CON =
sig
  type 'a <a href="#type-conic">conic</a> = 'a Conic.conic
  type 'a <a href="#type-point">point</a> = 'a Conic.point
  type 'a <a href="#type-legendre_model">legendre_model</a> = 'a Conic.legendre_model
  type 'a <a href="#type-parametrization">parametrization</a> = 'a Conic.parametrization
  type 'a <a href="#type-quat_algebra">quat_algebra</a> = 'a Conic.quat_algebra
  type <a href="#type-bad_primes_q">bad_primes_q</a> = Conic.bad_primes_q
  type <a href="#type-bad_primes_nf">bad_primes_nf</a> = Conic.bad_primes_nf
  val <a href="#val-conic">Conic</a> : 'a * 'a * 'a * 'a * 'a * 'a -&gt; 'a conic
  val <a href="#val-diagonalconic">DiagonalConic</a> : 'a * 'a * 'a * 'a -&gt; 'a conic
  val <a href="#val-eval">Eval</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a point -&gt; 'a
  val <a href="#val-isonconic">IsOnConic</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a point -&gt; bool
  val <a href="#val-pointsequal">PointsEqual</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a point -&gt; bool
  val <a href="#val-discriminant">Discriminant</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; 'a
  val <a href="#val-isnonsingular">IsNonsingular</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; bool
  val <a href="#val-transform">Transform</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a MatCtx.mat -&gt; 'a conic
  val <a href="#val-legendrepolynomial">LegendrePolynomial</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; 'a legendre_model
  val <a href="#val-quaternionalgebra">QuaternionAlgebra</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; 'a quat_algebra
  val <a href="#val-parametrization">Parametrization</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a point -&gt; 'a parametrization
  val <a href="#val-applyparametrization">ApplyParametrization</a> : 'a RingCtx.field_ctx -&gt; 'a parametrization * ('a * 'a) -&gt; 'a point
  val <a href="#val-invertparametrization">InvertParametrization</a> : 'a RingCtx.field_ctx -&gt; 'a parametrization * 'a point -&gt; 'a * 'a
  val <a href="#val-badprimes">BadPrimes</a> : Rational.t conic -&gt; bad_primes_q
  val <a href="#val-hasrationalpoint">HasRationalPoint</a> : Rational.t conic -&gt; bool
  val <a href="#val-rationalpoint">RationalPoint</a> : Rational.t conic -&gt; Rational.t point option
  val <a href="#val-hasrationalpointff">HasRationalPointFF</a> : FiniteField.field * FiniteField.elt conic -&gt; bool
  val <a href="#val-rationalpointff">RationalPointFF</a> : FiniteField.field * FiniteField.elt conic -&gt; FiniteField.elt point
  val <a href="#val-badprimesnf">BadPrimesNf</a> : Nf.t * Nf.elt conic -&gt; bad_primes_nf
  val <a href="#val-hasrationalpointnf">HasRationalPointNf</a> : Nf.t * Nf.elt conic -&gt; bool
  val <a href="#val-rationalpointnf">RationalPointNf</a> : Nf.t * Nf.elt conic -&gt; Nf.elt point option
  val <a href="#val-hasrationalpointfunff">HasRationalPointFunFF</a> :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -&gt; bool
  val <a href="#val-rationalpointfunff">RationalPointFunFF</a> :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic
      -&gt; FiniteField.elt RatFunField.uni_elt point option
  val <a href="#val-rationalpointfunq">RationalPointFunQ</a> :
      Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic
      -&gt; Rational.t RatFunField.uni_elt point option
end
</pre>

### <a name="type-conic"></a>`conic`

```sml
type 'a conic = 'a Conic.conic
```

Homogeneous plane conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0` (`'a Conic.conic`).

### <a name="type-point"></a>`point`

```sml
type 'a point = 'a Conic.point
```

Projective point `(X : Y : Z)` in `P^2` (`'a Conic.point`).

### <a name="type-legendre_model"></a>`legendre_model`

```sml
type 'a legendre_model = 'a Conic.legendre_model
```

Diagonal Legendre model with coordinate matrices (`'a Conic.legendre_model`).

### <a name="type-parametrization"></a>`parametrization`

```sml
type 'a parametrization = 'a Conic.parametrization
```

Stereographic isomorphism `P^1 -> C` (`'a Conic.parametrization`).

### <a name="type-quat_algebra"></a>`quat_algebra`

```sml
type 'a quat_algebra = 'a Conic.quat_algebra
```

Hilbert quaternion algebra parameters `(a, b)_K` (`'a Conic.quat_algebra`).

### <a name="type-bad_primes_q"></a>`bad_primes_q`

```sml
type bad_primes_q = Conic.bad_primes_q
```

Ramified places of a conic over `Q` ([`Conic.bad_primes_q`](../../../math/curve/sig/CONIC.md#type-bad_primes_q)).

### <a name="type-bad_primes_nf"></a>`bad_primes_nf`

```sml
type bad_primes_nf = Conic.bad_primes_nf
```

Ramified places of a conic over a number field `K` ([`Conic.bad_primes_nf`](../../../math/curve/sig/CONIC.md#type-bad_primes_nf)).

### <a name="val-conic"></a>`Conic`

```sml
val Conic : 'a * 'a * 'a * 'a * 'a * 'a -> 'a conic
```

`Conic (a, b, c, d, e, f)` builds the plane conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`.

### <a name="val-diagonalconic"></a>`DiagonalConic`

```sml
val DiagonalConic : 'a * 'a * 'a * 'a -> 'a conic
```

`DiagonalConic (zero, a, b, c)` builds the diagonal conic `a*X^2 + b*Y^2 + c*Z^2 = 0`.

### <a name="val-eval"></a>`Eval`

```sml
val Eval : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a
```

`Eval ctx (c, pt)` evaluates the conic quadratic form at `pt`.

### <a name="val-isonconic"></a>`IsOnConic`

```sml
val IsOnConic : 'a RingCtx.field_ctx -> 'a conic * 'a point -> bool
```

`IsOnConic ctx (c, pt)` tests whether projective point `pt` lies on `c`.

### <a name="val-pointsequal"></a>`PointsEqual`

```sml
val PointsEqual : 'a RingCtx.field_ctx -> 'a point * 'a point -> bool
```

`PointsEqual ctx (p, q)` tests projective equality in `P^2`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : 'a RingCtx.field_ctx -> 'a conic -> 'a
```

`Discriminant ctx c` computes the exact conic discriminant in any characteristic.

### <a name="val-isnonsingular"></a>`IsNonsingular`

```sml
val IsNonsingular : 'a RingCtx.field_ctx -> 'a conic -> bool
```

`IsNonsingular ctx c` tests smoothness of conic `c`.

### <a name="val-transform"></a>`Transform`

```sml
val Transform : 'a RingCtx.field_ctx -> 'a conic * 'a MatCtx.mat -> 'a conic
```

`Transform ctx (c, m)` pulls back conic `c` by `3x3` matrix `m`.

### <a name="val-legendrepolynomial"></a>`LegendrePolynomial`

```sml
val LegendrePolynomial : 'a RingCtx.field_ctx -> 'a conic -> 'a legendre_model
```

`LegendrePolynomial ctx c` diagonalizes smooth conic `c` in char `<> 2`.

### <a name="val-quaternionalgebra"></a>`QuaternionAlgebra`

```sml
val QuaternionAlgebra : 'a RingCtx.field_ctx -> 'a conic -> 'a quat_algebra
```

`QuaternionAlgebra ctx c` returns the associated quaternion algebra `(a, b)_K`.

### <a name="val-parametrization"></a>`Parametrization`

```sml
val Parametrization : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a parametrization
```

`Parametrization ctx (c, pt)` builds the stereographic isomorphism `P^1 -> C` from `pt`.

### <a name="val-applyparametrization"></a>`ApplyParametrization`

```sml
val ApplyParametrization : 'a RingCtx.field_ctx -> 'a parametrization * ('a * 'a) -> 'a point
```

`ApplyParametrization ctx (par, st)` evaluates `par` at `(s : t)` in `P^1`.

### <a name="val-invertparametrization"></a>`InvertParametrization`

```sml
val InvertParametrization : 'a RingCtx.field_ctx -> 'a parametrization * 'a point -> 'a * 'a
```

`InvertParametrization ctx (par, pt)` computes the preimage `(s : t)` in `P^1` of `pt`.

### <a name="val-badprimes"></a>`BadPrimes`

```sml
val BadPrimes : Rational.t conic -> bad_primes_q
```

`BadPrimes c` returns all finite primes and real place where `c / Q` is anisotropic.

### <a name="val-hasrationalpoint"></a>`HasRationalPoint`

```sml
val HasRationalPoint : Rational.t conic -> bool
```

`HasRationalPoint c` decides solubility of `c / Q` via Hasse-Minkowski.

### <a name="val-rationalpoint"></a>`RationalPoint`

```sml
val RationalPoint : Rational.t conic -> Rational.t point option
```

`RationalPoint c` finds a rational point on `c / Q`, or `NONE` if anisotropic.

### <a name="val-hasrationalpointff"></a>`HasRationalPointFF`

```sml
val HasRationalPointFF : FiniteField.field * FiniteField.elt conic -> bool
```

`HasRationalPointFF (ff, c)` decides solubility of smooth `c / F_q`.

### <a name="val-rationalpointff"></a>`RationalPointFF`

```sml
val RationalPointFF : FiniteField.field * FiniteField.elt conic -> FiniteField.elt point
```

`RationalPointFF (ff, c)` finds an `F_q`\-rational point on smooth `c`.

### <a name="val-badprimesnf"></a>`BadPrimesNf`

```sml
val BadPrimesNf : Nf.t * Nf.elt conic -> bad_primes_nf
```

`BadPrimesNf (k, c)` returns all finite and real anisotropic places of `c / K`.

### <a name="val-hasrationalpointnf"></a>`HasRationalPointNf`

```sml
val HasRationalPointNf : Nf.t * Nf.elt conic -> bool
```

`HasRationalPointNf (k, c)` decides solubility of smooth `c / K`.

### <a name="val-rationalpointnf"></a>`RationalPointNf`

```sml
val RationalPointNf : Nf.t * Nf.elt conic -> Nf.elt point option
```

`RationalPointNf (k, c)` finds a `K`\-rational point on smooth `c / K`, or `NONE`.

### <a name="val-hasrationalpointfunff"></a>`HasRationalPointFunFF`

```sml
val HasRationalPointFunFF :
    FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> bool
```

`HasRationalPointFunFF (ff, kt, c)` decides solubility of `c` over `F_q(t)`.

### <a name="val-rationalpointfunff"></a>`RationalPointFunFF`

```sml
val RationalPointFunFF :
    FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic
    -> FiniteField.elt RatFunField.uni_elt point option
```

`RationalPointFunFF (ff, kt, c)` finds an `F_q(t)`\-point on `c`, or `NONE`.

### <a name="val-rationalpointfunq"></a>`RationalPointFunQ`

```sml
val RationalPointFunQ :
    Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic
    -> Rational.t RatFunField.uni_elt point option
```

`RationalPointFunQ (qt, c)` finds a `Q(t)`\-point on `c`, or `NONE`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_quat\_conic\_sig.sml; do not edit.</sub>
