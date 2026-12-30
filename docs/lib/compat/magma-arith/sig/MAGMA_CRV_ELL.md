# signature MAGMA_CRV_ELL

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_ELL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_ell_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_ELL
structure MagmaCrvEll :> MAGMA_CRV_ELL where type curve_c = Ell.curve_c and type curve_padic = Ell.curve_padic
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvEll`](../str/MagmaCrvEll.md) | Magma V2.30 typed compatibility facades for Elliptic Curves (`H131`), Elliptic Curves over Finite Fields (`H132`), Elliptic Curves over `Q` and Number Fields (`H133`), Elliptic Curves over Function Fields (`H134`), Models of Genus One Curves (`H135`), and Plane Quartics (`H136`). | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

Magma V2.30 Elliptic Curves compatibility facade (`H131`).

**Equivalents** Magma V2.30 `H131` ([`EllipticCurve`](#val-ellipticcurve),
[`EllipticCurveFromjInvariant`](#val-ellipticcurvefromjinvariant), [`DivisionPolynomial`](#val-divisionpolynomial), [`IsogenyFromKernel`](#val-isogenyfromkernel),
[`WeilPairing`](#val-weilpairing), [`Periods`](#val-periods), `WeierstrassSeries`).

## Contents

[Generic curve arithmetic over any \`FieldCtx\`](#generic-curve-arithmetic-over-any-fieldctx) &middot;
[Complex analytic and p-adic elliptic curves](#complex-analytic-and-p-adic-elliptic-curves)

## Interface

<pre>
signature MAGMA_CRV_ELL =
sig
  type 'a <a href="#type-weierstrass">weierstrass</a> = 'a Ell.weierstrass
  type 'a <a href="#type-point">point</a> = 'a Ell.point
  type 'a <a href="#type-change">change</a> = 'a Ell.change
  type 'a <a href="#type-isogeny_map">isogeny_map</a> = 'a Ell.isogeny_map
  type <a href="#type-curve_c">curve_c</a>
  type <a href="#type-curve_padic">curve_padic</a>
  val <a href="#val-ellipticcurve">EllipticCurve</a> : 'a * 'a * 'a * 'a * 'a -&gt; 'a weierstrass
  val <a href="#val-shortweierstrass">ShortWeierstrass</a> : 'a * 'a * 'a -&gt; 'a weierstrass
  val <a href="#val-ellipticcurvefromjinvariant">EllipticCurveFromjInvariant</a> : 'a RingCtx.field_ctx -&gt; 'a -&gt; 'a weierstrass
  val <a href="#val-invariants">Invariants</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass -&gt; {
    <a href="#fld-invariants.b2">b2</a> : 'a, <a href="#fld-invariants.b4">b4</a> : 'a, <a href="#fld-invariants.b6">b6</a> : 'a, <a href="#fld-invariants.b8">b8</a> : 'a, <a href="#fld-invariants.c4">c4</a> : 'a, <a href="#fld-invariants.c6">c6</a> : 'a, <a href="#fld-invariants.disc">disc</a> : 'a, <a href="#fld-invariants.j">j</a> : 'a
  }
  val <a href="#val-isoncurve">IsOnCurve</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point -&gt; bool
  val <a href="#val-add">Add</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * 'a point -&gt; 'a point
  val <a href="#val-neg">Neg</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point -&gt; 'a point
  val <a href="#val-sub">Sub</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * 'a point -&gt; 'a point
  val <a href="#val-scalarmul">ScalarMul</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * IntInf.int -&gt; 'a point
  val <a href="#val-weierstrasschange">WeierstrassChange</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a change -&gt; 'a weierstrass
  val <a href="#val-transformpoint">TransformPoint</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-transformpointinv">TransformPointInv</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-composechange">ComposeChange</a> : 'a RingCtx.field_ctx -&gt; 'a change * 'a change -&gt; 'a change
  val <a href="#val-invertchange">InvertChange</a> : 'a RingCtx.field_ctx -&gt; 'a change -&gt; 'a change
  val <a href="#val-divisionpolynomial">DivisionPolynomial</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * int -&gt; 'a PolyCtx.poly
  val <a href="#val-multiplicationbymmap">MultiplicationByMMap</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * int -&gt; 'a PolyCtx.poly * 'a PolyCtx.poly
  val <a href="#val-isogenyfromkernel">IsogenyFromKernel</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a PolyCtx.poly -&gt; 'a isogeny_map
  val <a href="#val-evaluateisogeny">EvaluateIsogeny</a> : 'a RingCtx.field_ctx -&gt; 'a isogeny_map * 'a point -&gt; 'a point
  val <a href="#val-weilpairing">WeilPairing</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * 'a point * IntInf.int -&gt; 'a
  val <a href="#val-ellipticcurvec">EllipticCurveC</a> : int -&gt; ComplexBall.t weierstrass -&gt; curve_c
  val <a href="#val-periods">Periods</a> : int -&gt; curve_c -&gt; {<a href="#fld-periods.omega1">omega1</a> : ComplexBall.t, <a href="#fld-periods.omega2">omega2</a> : ComplexBall.t, <a href="#fld-periods.area">area</a> : RealBall.t}
  val <a href="#val-quasiperiods">QuasiPeriods</a> : int -&gt; curve_c -&gt; ComplexBall.t * ComplexBall.t
  val <a href="#val-eisensteinnumber">EisensteinNumber</a> : int -&gt; curve_c * int * bool -&gt; ComplexBall.t
  val <a href="#val-weierstrassp">WeierstrassP</a> : int -&gt; curve_c * ComplexBall.t -&gt; ComplexBall.t * ComplexBall.t
  val <a href="#val-weierstrasszeta">WeierstrassZeta</a> : int -&gt; curve_c * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-weierstrasssigma">WeierstrassSigma</a> : int -&gt; curve_c * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-jinvariantc">jInvariantC</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-ellipticlogarithmc">EllipticLogarithmC</a> : int -&gt; curve_c * ComplexBall.t point -&gt; ComplexBall.t
  val <a href="#val-ellipticexponentialc">EllipticExponentialC</a> : int -&gt; curve_c * ComplexBall.t -&gt; ComplexBall.t point
  val <a href="#val-ellipticcurvepadic">EllipticCurvePadic</a> : Padic.field * Padic.t weierstrass * int -&gt; curve_padic
end
</pre>

### <a name="type-weierstrass"></a>`weierstrass`

```sml
type 'a weierstrass = 'a Ell.weierstrass
```

General Weierstrass coefficients `[a1, a2, a3, a4, a6]` (`'a Ell.weierstrass`).

### <a name="type-point"></a>`point`

```sml
type 'a point = 'a Ell.point
```

Point on an elliptic curve (`'a Ell.point`).

### <a name="type-change"></a>`change`

```sml
type 'a change = 'a Ell.change
```

Admissible Weierstrass coordinate change `[u, r, s, t]` (`'a Ell.change`).

### <a name="type-isogeny_map"></a>`isogeny_map`

```sml
type 'a isogeny_map = 'a Ell.isogeny_map
```

Velu isogeny map (`'a Ell.isogeny_map`).

### <a name="type-curve_c"></a>`curve_c`

```sml
type curve_c
```

Precomputed elliptic curve over `C` ([`Ell.curve_c`](../../../math/curve/sig/ELL.md#type-curve_c), refined via `where type`).

### <a name="type-curve_padic"></a>`curve_padic`

```sml
type curve_padic
```

Precomputed elliptic curve over `Q_p` ([`Ell.curve_padic`](../../../math/curve/sig/ELL.md#type-curve_padic), refined via `where type`).

## Generic curve arithmetic over any \`FieldCtx\`

### <a name="val-ellipticcurve"></a>`EllipticCurve`

```sml
val EllipticCurve : 'a * 'a * 'a * 'a * 'a -> 'a weierstrass
```

`EllipticCurve (a1, a2, a3, a4, a6)` builds the Weierstrass model `[a1, a2, a3, a4, a6]`.

### <a name="val-shortweierstrass"></a>`ShortWeierstrass`

```sml
val ShortWeierstrass : 'a * 'a * 'a -> 'a weierstrass
```

`ShortWeierstrass (zero, a4, a6)` builds the short Weierstrass model `y^2 = x^3 + a4*x + a6`.

### <a name="val-ellipticcurvefromjinvariant"></a>`EllipticCurveFromjInvariant`

```sml
val EllipticCurveFromjInvariant : 'a RingCtx.field_ctx -> 'a -> 'a weierstrass
```

`EllipticCurveFromjInvariant ctx j` constructs a Weierstrass model over `ctx` with `j`\-invariant `j`.

### <a name="val-invariants"></a>`Invariants`

```sml
val Invariants : 'a RingCtx.field_ctx -> 'a weierstrass -> {
  b2 : 'a, b4 : 'a, b6 : 'a, b8 : 'a, c4 : 'a, c6 : 'a, disc : 'a, j : 'a
}
```

`Invariants ctx w` computes `{b2, b4, b6, b8, c4, c6, disc, j}` for Weierstrass model `w`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invariants.b2"></a>`b2` | `'a` |  |
| <a name="fld-invariants.b4"></a>`b4` | `'a` |  |
| <a name="fld-invariants.b6"></a>`b6` | `'a` |  |
| <a name="fld-invariants.b8"></a>`b8` | `'a` |  |
| <a name="fld-invariants.c4"></a>`c4` | `'a` |  |
| <a name="fld-invariants.c6"></a>`c6` | `'a` |  |
| <a name="fld-invariants.disc"></a>`disc` | `'a` |  |
| <a name="fld-invariants.j"></a>`j` | `'a` |  |

### <a name="val-isoncurve"></a>`IsOnCurve`

```sml
val IsOnCurve : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> bool
```

`IsOnCurve ctx (w, p)` tests whether point `p` lies on `w`.

### <a name="val-add"></a>`Add`

```sml
val Add : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point
```

`Add ctx (w, p, q)` computes `p + q` on `w`.

### <a name="val-neg"></a>`Neg`

```sml
val Neg : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> 'a point
```

`Neg ctx (w, p)` computes `-p` on `w`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point
```

`Sub ctx (w, p, q)` computes `p - q` on `w`.

### <a name="val-scalarmul"></a>`ScalarMul`

```sml
val ScalarMul : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * IntInf.int -> 'a point
```

`ScalarMul ctx (w, p, n)` computes `[n]p` on `w`.

### <a name="val-weierstrasschange"></a>`WeierstrassChange`

```sml
val WeierstrassChange : 'a RingCtx.field_ctx -> 'a weierstrass * 'a change -> 'a weierstrass
```

`WeierstrassChange ctx (w, ch)` applies coordinate change `ch` to model `w`.

### <a name="val-transformpoint"></a>`TransformPoint`

```sml
val TransformPoint : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`TransformPoint ctx (p, ch)` transforms point `p` under `ch`.

### <a name="val-transformpointinv"></a>`TransformPointInv`

```sml
val TransformPointInv : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`TransformPointInv ctx (p, ch)` applies inverse transform of `ch` to `p`.

### <a name="val-composechange"></a>`ComposeChange`

```sml
val ComposeChange : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change
```

`ComposeChange ctx (c1, c2)` composes two Weierstrass coordinate changes.

### <a name="val-invertchange"></a>`InvertChange`

```sml
val InvertChange : 'a RingCtx.field_ctx -> 'a change -> 'a change
```

`InvertChange ctx ch` inverts Weierstrass coordinate change `ch`.

### <a name="val-divisionpolynomial"></a>`DivisionPolynomial`

```sml
val DivisionPolynomial : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly
```

`DivisionPolynomial ctx (w, n)` computes the `n`\-th division polynomial `psi_n(x)`.

### <a name="val-multiplicationbymmap"></a>`MultiplicationByMMap`

```sml
val MultiplicationByMMap : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly * 'a PolyCtx.poly
```

`MultiplicationByMMap ctx (w, n)` computes `(phi_n(x), psi_n^2(x))` for `[n]P`.

### <a name="val-isogenyfromkernel"></a>`IsogenyFromKernel`

```sml
val IsogenyFromKernel : 'a RingCtx.field_ctx -> 'a weierstrass * 'a PolyCtx.poly -> 'a isogeny_map
```

`IsogenyFromKernel ctx (w, kernelPoly)` computes the Velu isogeny with kernel `kernelPoly`.

### <a name="val-evaluateisogeny"></a>`EvaluateIsogeny`

```sml
val EvaluateIsogeny : 'a RingCtx.field_ctx -> 'a isogeny_map * 'a point -> 'a point
```

`EvaluateIsogeny ctx (iso, p)` evaluates isogeny `iso` at point `p`.

### <a name="val-weilpairing"></a>`WeilPairing`

```sml
val WeilPairing : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point * IntInf.int -> 'a
```

`WeilPairing ctx (w, p, q, m)` computes the `m`\-th Weil pairing `e_m(p, q)`.

## Complex analytic and p-adic elliptic curves

### <a name="val-ellipticcurvec"></a>`EllipticCurveC`

```sml
val EllipticCurveC : int -> ComplexBall.t weierstrass -> curve_c
```

`EllipticCurveC prec w` initializes a complex elliptic curve at `prec` bits.

### <a name="val-periods"></a>`Periods`

```sml
val Periods : int -> curve_c -> {omega1 : ComplexBall.t, omega2 : ComplexBall.t, area : RealBall.t}
```

`Periods prec e` computes complex lattice periods `{omega1, omega2, area}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-periods.omega1"></a>`omega1` | `ComplexBall.t` |  |
| <a name="fld-periods.omega2"></a>`omega2` | `ComplexBall.t` |  |
| <a name="fld-periods.area"></a>`area` | `RealBall.t` |  |

### <a name="val-quasiperiods"></a>`QuasiPeriods`

```sml
val QuasiPeriods : int -> curve_c -> ComplexBall.t * ComplexBall.t
```

`QuasiPeriods prec e` computes the quasi-periods `(eta1, eta2)`.

### <a name="val-eisensteinnumber"></a>`EisensteinNumber`

```sml
val EisensteinNumber : int -> curve_c * int * bool -> ComplexBall.t
```

`EisensteinNumber prec (e, weight, normalized)` computes the lattice Eisenstein number.

### <a name="val-weierstrassp"></a>`WeierstrassP`

```sml
val WeierstrassP : int -> curve_c * ComplexBall.t -> ComplexBall.t * ComplexBall.t
```

`WeierstrassP prec (e, z)` computes `(wp(z), wp'(z))`.

### <a name="val-weierstrasszeta"></a>`WeierstrassZeta`

```sml
val WeierstrassZeta : int -> curve_c * ComplexBall.t -> ComplexBall.t
```

`WeierstrassZeta prec (e, z)` computes the Weierstrass zeta value `zeta(z)`.

### <a name="val-weierstrasssigma"></a>`WeierstrassSigma`

```sml
val WeierstrassSigma : int -> curve_c * ComplexBall.t -> ComplexBall.t
```

`WeierstrassSigma prec (e, z)` computes the Weierstrass sigma value `sigma(z)`.

### <a name="val-jinvariantc"></a>`jInvariantC`

```sml
val jInvariantC : int -> ComplexBall.t -> ComplexBall.t
```

`jInvariantC prec tau` evaluates the modular `j`\-function `j(tau)`.

### <a name="val-ellipticlogarithmc"></a>`EllipticLogarithmC`

```sml
val EllipticLogarithmC : int -> curve_c * ComplexBall.t point -> ComplexBall.t
```

`EllipticLogarithmC prec (e, pt)` maps `pt` into the complex torus `C / Lambda`.

### <a name="val-ellipticexponentialc"></a>`EllipticExponentialC`

```sml
val EllipticExponentialC : int -> curve_c * ComplexBall.t -> ComplexBall.t point
```

`EllipticExponentialC prec (e, z)` maps `z in C / Lambda` back to a point on `e`.

### <a name="val-ellipticcurvepadic"></a>`EllipticCurvePadic`

```sml
val EllipticCurvePadic : Padic.field * Padic.t weierstrass * int -> curve_padic
```

`EllipticCurvePadic (f, w, relPrec)` initializes a `p`\-adic elliptic curve over `Q_p`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell\_sig.sml; do not edit.</sub>
