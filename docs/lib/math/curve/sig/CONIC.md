# signature CONIC

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **CONIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/conic\_sig.sml](../../../../../lib/math/curve/conic_sig.sml) |

## Synopsis

```sml
signature CONIC
structure Conic :> CONIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Conic`](../str/Conic.md) |  | [lib/math/curve/conic.sml](../../../../../lib/math/curve/conic.sml) |

Smooth projective plane conics `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`
over `Q`, finite fields `F_q` (including char `2`), number fields `K`, and
rational function fields `K(t)`.

Provides exact discriminants, Legendre diagonalization, Hasse-Minkowski
local-global solubility, rational points, stereographic parametrizations
`P^1 -> C` with verified inverses, and quaternion algebra correspondence.

**Equivalents** Magma V2.30 H130 [`Conic`](../str/Conic.md), `LegendrePolynomial`, `Discriminant`,
`IsNonsingular`, `HasRationalPoint`, `RationalPoint`, `Parametrization`,
`BadPrimes`, `QuaternionAlgebra`.

## Contents

[Types](#types) &middot;
[Construction, evaluation, and universal invariants](#construction-evaluation-and-universal-invariants) &middot;
[Stereographic parametrization \`P^1 -\> C\`](#stereographic-parametrization-p1---c) &middot;
[Conics over \`Q\`](#conics-over-q) &middot;
[Conics over finite fields \`F\_q\` (all characteristics including \`2\`)](#conics-over-finite-fields-fq-all-characteristics-including-2) &middot;
[Conics over number fields \`K\`](#conics-over-number-fields-k) &middot;
[Conics over rational function fields \`K(t)\`](#conics-over-rational-function-fields-kt)

## Interface

<pre>
signature CONIC =
sig
  type 'a <a href="#type-conic">conic</a> = {
    <a href="#fld-conic.a">a</a> : 'a,
    <a href="#fld-conic.b">b</a> : 'a,
    <a href="#fld-conic.c">c</a> : 'a,
    <a href="#fld-conic.d">d</a> : 'a,
    <a href="#fld-conic.e">e</a> : 'a,
    <a href="#fld-conic.f">f</a> : 'a
  }
  type 'a <a href="#type-point">point</a> = 'a * 'a * 'a
  type 'a <a href="#type-legendre_model">legendre_model</a> = {
    <a href="#fld-legendre_model.a">a</a> : 'a,
    <a href="#fld-legendre_model.b">b</a> : 'a,
    <a href="#fld-legendre_model.c">c</a> : 'a,
    <a href="#fld-legendre_model.toconic">toConic</a> : 'a MatCtx.mat,
    <a href="#fld-legendre_model.fromconic">fromConic</a> : 'a MatCtx.mat
  }
  type 'a <a href="#type-parametrization">parametrization</a> = {
    <a href="#fld-parametrization.basepoint">basePoint</a> : 'a point,
    <a href="#fld-parametrization.xpoly">xPoly</a> : 'a * 'a * 'a,
    <a href="#fld-parametrization.ypoly">yPoly</a> : 'a * 'a * 'a,
    <a href="#fld-parametrization.zpoly">zPoly</a> : 'a * 'a * 'a,
    <a href="#fld-parametrization.invs">invS</a> : 'a * 'a * 'a,
    <a href="#fld-parametrization.invt">invT</a> : 'a * 'a * 'a,
    <a href="#fld-parametrization.baseparam">baseParam</a> : 'a * 'a
  }
  type 'a <a href="#type-quat_algebra">quat_algebra</a> = {
    <a href="#fld-quat_algebra.a">a</a> : 'a,
    <a href="#fld-quat_algebra.b">b</a> : 'a
  }
  type <a href="#type-bad_primes_q">bad_primes_q</a> = {
    <a href="#fld-bad_primes_q.finiteprimes">finitePrimes</a> : IntInf.int list,
    <a href="#fld-bad_primes_q.atinfinity">atInfinity</a> : bool
  }
  type <a href="#type-bad_primes_nf">bad_primes_nf</a> = {
    <a href="#fld-bad_primes_nf.finiteprimes">finitePrimes</a> : Nf.prime_ideal list,
    <a href="#fld-bad_primes_nf.realplaces">realPlaces</a> : int list
  }
  val <a href="#val-make">make</a> : 'a * 'a * 'a * 'a * 'a * 'a -&gt; 'a conic
  val <a href="#val-fromdiagonal">fromDiagonal</a> : 'a * 'a * 'a * 'a -&gt; 'a conic
  val <a href="#val-eval">eval</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a point -&gt; 'a
  val <a href="#val-isonconic">isOnConic</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a point -&gt; bool
  val <a href="#val-pointsequal">pointsEqual</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a point -&gt; bool
  val <a href="#val-discriminant">discriminant</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; 'a
  val <a href="#val-isnonsingular">isNonsingular</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; bool
  val <a href="#val-transform">transform</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a MatCtx.mat -&gt; 'a conic
  val <a href="#val-legendremodel">legendreModel</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; 'a legendre_model
  val <a href="#val-quaternionalgebra">quaternionAlgebra</a> : 'a RingCtx.field_ctx -&gt; 'a conic -&gt; 'a quat_algebra
  val <a href="#val-parametrization">parametrization</a> : 'a RingCtx.field_ctx -&gt; 'a conic * 'a point -&gt; 'a parametrization
  val <a href="#val-applyparam">applyParam</a> : 'a RingCtx.field_ctx -&gt; 'a parametrization * ('a * 'a) -&gt; 'a point
  val <a href="#val-invertparam">invertParam</a> : 'a RingCtx.field_ctx -&gt; 'a parametrization * 'a point -&gt; 'a * 'a
  val <a href="#val-badprimesq">badPrimesQ</a> : Rational.t conic -&gt; bad_primes_q
  val <a href="#val-hasrationalpointq">hasRationalPointQ</a> : Rational.t conic -&gt; bool
  val <a href="#val-rationalpointq">rationalPointQ</a> : Rational.t conic -&gt; Rational.t point option
  val <a href="#val-hasrationalpointff">hasRationalPointFf</a> : FiniteField.field * FiniteField.elt conic -&gt; bool
  val <a href="#val-rationalpointff">rationalPointFf</a> : FiniteField.field * FiniteField.elt conic -&gt; FiniteField.elt point
  val <a href="#val-badprimesnf">badPrimesNf</a> : Nf.t * Nf.elt conic -&gt; bad_primes_nf
  val <a href="#val-hasrationalpointnf">hasRationalPointNf</a> : Nf.t * Nf.elt conic -&gt; bool
  val <a href="#val-rationalpointnf">rationalPointNf</a> : Nf.t * Nf.elt conic -&gt; Nf.elt point option
  val <a href="#val-hasrationalpointfunff">hasRationalPointFunFf</a> :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -&gt; bool
  val <a href="#val-rationalpointfunff">rationalPointFunFf</a> :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic
      -&gt; FiniteField.elt RatFunField.uni_elt point option
  val <a href="#val-rationalpointfunq">rationalPointFunQ</a> :
      Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic
      -&gt; Rational.t RatFunField.uni_elt point option
end
</pre>

## Types

### <a name="type-conic"></a>`conic`

```sml
type 'a conic = {
  a : 'a,
  b : 'a,
  c : 'a,
  d : 'a,
  e : 'a,
  f : 'a
}
```

Homogeneous plane conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conic.a"></a>`a` | `'a` | Coefficient of `X^2`. |
| <a name="fld-conic.b"></a>`b` | `'a` | Coefficient of `Y^2`. |
| <a name="fld-conic.c"></a>`c` | `'a` | Coefficient of `Z^2`. |
| <a name="fld-conic.d"></a>`d` | `'a` | Coefficient of `X*Y`. |
| <a name="fld-conic.e"></a>`e` | `'a` | Coefficient of `X*Z`. |
| <a name="fld-conic.f"></a>`f` | `'a` | Coefficient of `Y*Z`. |

### <a name="type-point"></a>`point`

```sml
type 'a point = 'a * 'a * 'a
```

Projective point `(X : Y : Z)` in `P^2` with at least one nonzero coordinate.

### <a name="type-legendre_model"></a>`legendre_model`

```sml
type 'a legendre_model = {
  a : 'a,
  b : 'a,
  c : 'a,
  toConic : 'a MatCtx.mat,
  fromConic : 'a MatCtx.mat
}
```

Diagonal Legendre model `a*u^2 + b*v^2 + c*w^2 = 0` with coordinate matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-legendre_model.a"></a>`a` | `'a` | Diagonal coefficient of `u^2`. |
| <a name="fld-legendre_model.b"></a>`b` | `'a` | Diagonal coefficient of `v^2`. |
| <a name="fld-legendre_model.c"></a>`c` | `'a` | Diagonal coefficient of `w^2`. |
| <a name="fld-legendre_model.toconic"></a>`toConic` | `'a MatCtx.mat` | `3x3` matrix mapping Legendre `(u, v, w)` to conic `(X, Y, Z)`. |
| <a name="fld-legendre_model.fromconic"></a>`fromConic` | `'a MatCtx.mat` | Inverse `3x3` matrix mapping conic `(X, Y, Z)` to `(u, v, w)`. |

### <a name="type-parametrization"></a>`parametrization`

```sml
type 'a parametrization = {
  basePoint : 'a point,
  xPoly : 'a * 'a * 'a,
  yPoly : 'a * 'a * 'a,
  zPoly : 'a * 'a * 'a,
  invS : 'a * 'a * 'a,
  invT : 'a * 'a * 'a,
  baseParam : 'a * 'a
}
```

Stereographic isomorphism `P^1 -> C` given by binary quadratic forms `(X, Y, Z)` in `(s, t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parametrization.basepoint"></a>`basePoint` | `'a point` | Base point `P_0` on `C` used for projection. |
| <a name="fld-parametrization.xpoly"></a>`xPoly` | `'a * 'a * 'a` | Quadratic `(c2, c1, c0)` for `X(s, t) = c2*s^2 + c1*s*t + c0*t^2`. |
| <a name="fld-parametrization.ypoly"></a>`yPoly` | `'a * 'a * 'a` | Quadratic `(c2, c1, c0)` for `Y(s, t) = c2*s^2 + c1*s*t + c0*t^2`. |
| <a name="fld-parametrization.zpoly"></a>`zPoly` | `'a * 'a * 'a` | Quadratic `(c2, c1, c0)` for `Z(s, t) = c2*s^2 + c1*s*t + c0*t^2`. |
| <a name="fld-parametrization.invs"></a>`invS` | `'a * 'a * 'a` | Linear form `(l0, l1, l2)` giving `s` for points distinct from `P_0`. |
| <a name="fld-parametrization.invt"></a>`invT` | `'a * 'a * 'a` | Linear form `(m0, m1, m2)` giving `t` for points distinct from `P_0`. |
| <a name="fld-parametrization.baseparam"></a>`baseParam` | `'a * 'a` | Parameter `(s_0, t_0)` in `P^1` mapping to `P_0`. |

### <a name="type-quat_algebra"></a>`quat_algebra`

```sml
type 'a quat_algebra = {
  a : 'a,
  b : 'a
}
```

Quaternion algebra `(a, b)_K` corresponding to a smooth conic in characteristic not `2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quat_algebra.a"></a>`a` | `'a` | First Hilbert symbol parameter `a` with `i^2 = a`. |
| <a name="fld-quat_algebra.b"></a>`b` | `'a` | Second Hilbert symbol parameter `b` with `j^2 = b`. |

### <a name="type-bad_primes_q"></a>`bad_primes_q`

```sml
type bad_primes_q = {
  finitePrimes : IntInf.int list,
  atInfinity : bool
}
```

Ramified places of a conic over `Q`: finite primes and infinite real place flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bad_primes_q.finiteprimes"></a>`finitePrimes` | `IntInf.int list` | Ascending primes `p` where the conic is locally anisotropic. |
| <a name="fld-bad_primes_q.atinfinity"></a>`atInfinity` | `bool` | True iff the conic has no real points over `R`. |

### <a name="type-bad_primes_nf"></a>`bad_primes_nf`

```sml
type bad_primes_nf = {
  finitePrimes : Nf.prime_ideal list,
  realPlaces : int list
}
```

Ramified places of a conic over a number field `K`: finite prime ideals and real place indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bad_primes_nf.finiteprimes"></a>`finitePrimes` | `Nf.prime_ideal list` | Prime ideals `pr` where the conic is locally anisotropic. |
| <a name="fld-bad_primes_nf.realplaces"></a>`realPlaces` | `int list` | 0-based real embedding indices where the conic is anisotropic. |

## Construction, evaluation, and universal invariants

### <a name="val-make"></a>`make`

```sml
val make : 'a * 'a * 'a * 'a * 'a * 'a -> 'a conic
```

`make (a, b, c, d, e, f)` builds the conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`.

**Equivalents** Magma V2.30 H130 [`Conic`](../str/Conic.md).

### <a name="val-fromdiagonal"></a>`fromDiagonal`

```sml
val fromDiagonal : 'a * 'a * 'a * 'a -> 'a conic
```

`fromDiagonal (zero, a, b, c)` builds the diagonal conic `a*X^2 + b*Y^2 + c*Z^2 = 0`.

### <a name="val-eval"></a>`eval`

```sml
val eval : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a
```

`eval ctx (c, pt)` evaluates the quadratic form of `c` at projective coordinates `pt`.

### <a name="val-isonconic"></a>`isOnConic`

```sml
val isOnConic : 'a RingCtx.field_ctx -> 'a conic * 'a point -> bool
```

`isOnConic ctx (c, pt)` returns `true` iff `pt` is nonzero and satisfies `c`.

### <a name="val-pointsequal"></a>`pointsEqual`

```sml
val pointsEqual : 'a RingCtx.field_ctx -> 'a point * 'a point -> bool
```

`pointsEqual ctx (p, q)` tests projective equality of points `p` and `q` in `P^2`.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : 'a RingCtx.field_ctx -> 'a conic -> 'a
```

`discriminant ctx c` computes `4*a*b*c + d*e*f - a*f^2 - b*e^2 - c*d^2`, valid in every characteristic including `2`.

**Equivalents** Magma V2.30 H130 `Discriminant`.

### <a name="val-isnonsingular"></a>`isNonsingular`

```sml
val isNonsingular : 'a RingCtx.field_ctx -> 'a conic -> bool
```

`isNonsingular ctx c` returns `true` iff `c` is smooth (`discriminant ctx c <> 0`).

**Equivalents** Magma V2.30 H130 `IsNonsingular`.

### <a name="val-transform"></a>`transform`

```sml
val transform : 'a RingCtx.field_ctx -> 'a conic * 'a MatCtx.mat -> 'a conic
```

`transform ctx (c, m)` returns the pullback conic `Q'(u) = Q(m * u)` for `3x3` matrix `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `m` is not `3x3`.

### <a name="val-legendremodel"></a>`legendreModel`

```sml
val legendreModel : 'a RingCtx.field_ctx -> 'a conic -> 'a legendre_model
```

`legendreModel ctx c` diagonalizes smooth conic `c` into `a*u^2 + b*v^2 + c*w^2 = 0` in characteristic not `2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` in char `2`, or `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `LegendrePolynomial`.

### <a name="val-quaternionalgebra"></a>`quaternionAlgebra`

```sml
val quaternionAlgebra : 'a RingCtx.field_ctx -> 'a conic -> 'a quat_algebra
```

`quaternionAlgebra ctx c` returns the Hilbert quaternion algebra `(a, b)_K` split iff `c` has a `K`\-point.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` in char `2`, or `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `QuaternionAlgebra`.

## Stereographic parametrization \`P^1 -\> C\`

### <a name="val-parametrization"></a>`parametrization`

```sml
val parametrization : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a parametrization
```

`parametrization ctx (c, pt)` constructs a birational isomorphism `P^1 -> C` from base point `pt` in any characteristic.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` does not lie on `c`.

**Equivalents** Magma V2.30 H130 `Parametrization`.

### <a name="val-applyparam"></a>`applyParam`

```sml
val applyParam : 'a RingCtx.field_ctx -> 'a parametrization * ('a * 'a) -> 'a point
```

`applyParam ctx (par, (s, t))` evaluates parametrization `par` at `(s : t)` in `P^1`.

### <a name="val-invertparam"></a>`invertParam`

```sml
val invertParam : 'a RingCtx.field_ctx -> 'a parametrization * 'a point -> 'a * 'a
```

`invertParam ctx (par, pt)` computes the exact preimage `(s : t)` in `P^1` of point `pt` on `C`.

## Conics over \`Q\`

### <a name="val-badprimesq"></a>`badPrimesQ`

```sml
val badPrimesQ : Rational.t conic -> bad_primes_q
```

`badPrimesQ c` returns all finite primes and real place where smooth conic `c / Q` is locally anisotropic.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `BadPrimes`.

### <a name="val-hasrationalpointq"></a>`hasRationalPointQ`

```sml
val hasRationalPointQ : Rational.t conic -> bool
```

`hasRationalPointQ c` decides whether smooth conic `c / Q` has a rational point via exact Hasse-Minkowski.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `HasRationalPoint`.

### <a name="val-rationalpointq"></a>`rationalPointQ`

```sml
val rationalPointQ : Rational.t conic -> Rational.t point option
```

`rationalPointQ c` finds a rational point on `c / Q` via Simon's solver, or `NONE` if locally obstructed.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `RationalPoint`.

## Conics over finite fields \`F\_q\` (all characteristics including \`2\`)

### <a name="val-hasrationalpointff"></a>`hasRationalPointFf`

```sml
val hasRationalPointFf : FiniteField.field * FiniteField.elt conic -> bool
```

`hasRationalPointFf (ff, c)` tests whether smooth conic `c / F_q` has a rational point (always `true` by Chevalley-Warning).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `HasRationalPoint`.

### <a name="val-rationalpointff"></a>`rationalPointFf`

```sml
val rationalPointFf : FiniteField.field * FiniteField.elt conic -> FiniteField.elt point
```

`rationalPointFf (ff, c)` finds an `F_q`\-rational point on smooth conic `c` in any characteristic including `2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `RationalPoint`.

## Conics over number fields \`K\`

### <a name="val-badprimesnf"></a>`badPrimesNf`

```sml
val badPrimesNf : Nf.t * Nf.elt conic -> bad_primes_nf
```

`badPrimesNf (k, c)` returns all finite prime ideals and real places where smooth conic `c / K` is locally anisotropic.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `BadPrimes`.

### <a name="val-hasrationalpointnf"></a>`hasRationalPointNf`

```sml
val hasRationalPointNf : Nf.t * Nf.elt conic -> bool
```

`hasRationalPointNf (k, c)` decides whether smooth conic `c / K` has a `K`\-point via Hasse-Minkowski local Hilbert symbols.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `HasRationalPoint`.

### <a name="val-rationalpointnf"></a>`rationalPointNf`

```sml
val rationalPointNf : Nf.t * Nf.elt conic -> Nf.elt point option
```

`rationalPointNf (k, c)` finds a `K`\-rational point on smooth conic `c / K` via Cremona-Rusin lattice descent, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `RationalPoint`.

## Conics over rational function fields \`K(t)\`

### <a name="val-hasrationalpointfunff"></a>`hasRationalPointFunFf`

```sml
val hasRationalPointFunFf :
    FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> bool
```

`hasRationalPointFunFf (ff, kt, c)` decides solubility of smooth conic `c` over `F_q(t)` via exact local Hilbert symbols.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `HasRationalPoint`.

### <a name="val-rationalpointfunff"></a>`rationalPointFunFf`

```sml
val rationalPointFunFf :
    FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic
    -> FiniteField.elt RatFunField.uni_elt point option
```

`rationalPointFunFf (ff, kt, c)` finds a rational point on smooth conic `c` over `F_q(t)` via Cremona-van Hoeij `F_q[t]` lattice reduction.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `RationalPoint`.

### <a name="val-rationalpointfunq"></a>`rationalPointFunQ`

```sml
val rationalPointFunQ :
    Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic
    -> Rational.t RatFunField.uni_elt point option
```

`rationalPointFunQ (qt, c)` finds a rational point on smooth conic `c` over `Q(t)` via Cremona-van Hoeij `Q[t]` lattice reduction, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `c` is singular.

**Equivalents** Magma V2.30 H130 `RationalPoint`.

---

<sub>Generated by runedoc from lib/math/curve/conic\_sig.sml; do not edit.</sub>
