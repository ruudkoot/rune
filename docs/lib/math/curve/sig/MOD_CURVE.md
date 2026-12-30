# signature MOD_CURVE

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **MOD_CURVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/mod\_curve\_sig.sml](../../../../../lib/math/curve/mod_curve_sig.sml) |

## Synopsis

```sml
signature MOD_CURVE
structure ModCurve :> MOD_CURVE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModCurve`](../str/ModCurve.md) |  | [lib/math/curve/mod\_curve.sml](../../../../../lib/math/curve/mod_curve.sml) |

Modular curves `X_0(N)` and modular polynomials (classical, Atkin, and
canonical) computed from exact `q`\-expansions of `j(tau)` and Dedekind
eta-quotients, Atkin-Lehner involutions, `j`\-maps, and moduli-point
interpretation (Magma V2.30 H140-H141).

**Equivalents** Magma V2.30 H140-H141 `ClassicalModularPolynomial`,
`AtkinModularPolynomial`, `CanonicalModularPolynomial`, `ModularCurve`,
`SmallModularCurve`, `AtkinLehnerInvolution`, `jInvariant`,
`ModuliPoints`, `IsogenyFromKernel`; PARI/GP `polmodular`.

## Contents

[Types](#types) &middot;
[q-expansions and modular polynomials](#q-expansions-and-modular-polynomials) &middot;
[Topological invariants, Atkin-Lehner involutions, and moduli interpretation](#topological-invariants-atkin-lehner-involutions-and-moduli-interpretation)

## Interface

<pre>
signature MOD_CURVE =
sig
  datatype <a href="#type-poly_kind">poly_kind</a> =
      <a href="#con-classical">Classical</a>
    | <a href="#con-atkin">Atkin</a>
    | <a href="#con-canonical">Canonical</a>
  type <a href="#type-modular_poly">modular_poly</a> = {
    <a href="#fld-modular_poly.level">level</a> : int,
    <a href="#fld-modular_poly.kind">kind</a> : poly_kind,
    <a href="#fld-modular_poly.poly">poly</a> : IntInf.int MPoly.mpoly,
    <a href="#fld-modular_poly.degx">degX</a> : int,
    <a href="#fld-modular_poly.degy">degY</a> : int
  }
  datatype <a href="#type-curve_model">curve_model</a> =
      <a href="#con-genuszero">GenusZero</a> of {
        <a href="#fld-genuszero.jnum">jNum</a> : IntPoly.t,
        <a href="#fld-genuszero.jden">jDen</a> : IntPoly.t,
        <a href="#fld-genuszero.frickeconst">frickeConst</a> : IntInf.int
      }
    | <a href="#con-ellipticmodel">EllipticModel</a> of {
        <a href="#fld-ellipticmodel.weierstrass">weierstrass</a> : Rational.t Ell.weierstrass,
        <a href="#fld-ellipticmodel.label">label</a> : string
      }
    | <a href="#con-hyperellipticmodel">HyperellipticModel</a> of {
        <a href="#fld-hyperellipticmodel.curve">curve</a> : Rational.t Hyperell.curve,
        <a href="#fld-hyperellipticmodel.label">label</a> : string
      }
    | <a href="#con-generalmodel">GeneralModel</a> of {
        <a href="#fld-generalmodel.genus">genus</a> : int,
        <a href="#fld-generalmodel.level">level</a> : int
      }
  type <a href="#type-x0_curve">x0_curve</a> = {
    <a href="#fld-x0_curve.level">level</a> : int,
    <a href="#fld-x0_curve.genus">genus</a> : int,
    <a href="#fld-x0_curve.index">index</a> : IntInf.int,
    <a href="#fld-x0_curve.cusps">cusps</a> : int,
    <a href="#fld-x0_curve.nu2">nu2</a> : int,
    <a href="#fld-x0_curve.nu3">nu3</a> : int,
    <a href="#fld-x0_curve.model">model</a> : curve_model
  }
  type <a href="#type-lmfdb_hook">lmfdb_hook</a> = int -&gt; x0_curve option
  val <a href="#val-jseries">jSeries</a> : int -&gt; IntInf.int PowerSeries.ser
  val <a href="#val-etaquotient">etaQuotient</a> : (int * int) list * int -&gt; IntInf.int PowerSeries.ser
  val <a href="#val-modularpoly">modularPoly</a> : poly_kind * int -&gt; modular_poly
  val <a href="#val-evalmodularpolyctx">evalModularPolyCtx</a> : 'a RingCtx.ring_ctx -&gt; modular_poly * 'a * 'a -&gt; 'a
  val <a href="#val-evalmodularpolyq">evalModularPolyQ</a> : modular_poly * Rational.t * Rational.t -&gt; Rational.t
  val <a href="#val-specializex">specializeX</a> : modular_poly * Rational.t -&gt; RatPoly.t
  val <a href="#val-x0genus">x0Genus</a> : int -&gt; int
  val <a href="#val-x0invariants">x0Invariants</a> : int -&gt; {<a href="#fld-x0invariants.index">index</a> : IntInf.int, <a href="#fld-x0invariants.cusps">cusps</a> : int, <a href="#fld-x0invariants.nu2">nu2</a> : int, <a href="#fld-x0invariants.nu3">nu3</a> : int, <a href="#fld-x0invariants.genus">genus</a> : int}
  val <a href="#val-jmapgenus0">jMapGenus0</a> : x0_curve * Rational.t -&gt; Rational.t option
  val <a href="#val-atkinlehnergenus0">atkinLehnerGenus0</a> : x0_curve * int * Rational.t -&gt; Rational.t option
  val <a href="#val-atkinlehnerell">atkinLehnerEll</a> : x0_curve * int * Rational.t Ell.point -&gt; Rational.t Ell.point
  val <a href="#val-modulicurves">moduliCurves</a> : x0_curve * Rational.t -&gt; (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
end
</pre>

## Types

### <a name="type-poly_kind"></a>`poly_kind`

```sml
datatype poly_kind =
    Classical
  | Atkin
  | Canonical
```

Family of modular polynomial `Phi_N(X, Y)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classical"></a>`Classical` |  | Classical symmetric `j`\-invariant modular polynomial `Phi_N(j(tau), j(N*tau)) = 0`. |
| <a name="con-atkin"></a>`Atkin` |  | Fricke-invariant Atkin modular polynomial relating `f_N^*(tau)` and `j(tau)`. |
| <a name="con-canonical"></a>`Canonical` |  | Canonical Dedekind eta-quotient modular polynomial relating `f_N(tau)` and `j(tau)`. |

### <a name="type-modular_poly"></a>`modular_poly`

```sml
type modular_poly = {
  level : int,
  kind : poly_kind,
  poly : IntInf.int MPoly.mpoly,
  degX : int,
  degY : int
}
```

Exact bivariate integer modular polynomial `Phi_N(X, Y)` in variables `["X", "Y"]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modular_poly.level"></a>`level` | `int` | Modular level `N >= 2`. |
| <a name="fld-modular_poly.kind"></a>`kind` | `poly_kind` | Classical, Atkin, or Canonical family. |
| <a name="fld-modular_poly.poly"></a>`poly` | `IntInf.int MPoly.mpoly` | Exact bivariate polynomial over `Z`. |
| <a name="fld-modular_poly.degx"></a>`degX` | `int` | Degree in `X`. |
| <a name="fld-modular_poly.degy"></a>`degY` | `int` | Degree in `Y`. |

### <a name="type-curve_model"></a>`curve_model`

```sml
datatype curve_model =
    GenusZero of {
      jNum : IntPoly.t,
      jDen : IntPoly.t,
      frickeConst : IntInf.int
    }
  | EllipticModel of {
      weierstrass : Rational.t Ell.weierstrass,
      label : string
    }
  | HyperellipticModel of {
      curve : Rational.t Hyperell.curve,
      label : string
    }
  | GeneralModel of {
      genus : int,
      level : int
    }
```

Explicit geometric model of the modular curve `X_0(N)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-genuszero"></a>`GenusZero` | `{ jNum : IntPoly.t, jDen : IntPoly.t, frickeConst : IntInf.int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-genuszero.jnum"></a>`jNum` | `IntPoly.t` | Numerator `P(t)` of the Hauptmodul map `j(t) = P(t) / Q(t)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-genuszero.jden"></a>`jDen` | `IntPoly.t` | Denominator `Q(t)` of the Hauptmodul map `j(t)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-genuszero.frickeconst"></a>`frickeConst` | `IntInf.int` | Fricke involution constant `c_N` with `w_N(t) = c_N / t`. |
| <a name="con-ellipticmodel"></a>`EllipticModel` | `{ weierstrass : Rational.t Ell.weierstrass, label : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticmodel.weierstrass"></a>`weierstrass` | `Rational.t Ell.weierstrass` | Minimal Weierstrass model of `X_0(N)` (`g = 1`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticmodel.label"></a>`label` | `string` | Cremona label such as `"11a1"`. |
| <a name="con-hyperellipticmodel"></a>`HyperellipticModel` | `{ curve : Rational.t Hyperell.curve, label : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hyperellipticmodel.curve"></a>`curve` | `Rational.t Hyperell.curve` | Minimal hyperelliptic model `y^2 + h(x)*y = p(x)` (`g = 2`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hyperellipticmodel.label"></a>`label` | `string` | Descriptive label such as `"X0(23)"`. |
| <a name="con-generalmodel"></a>`GeneralModel` | `{ genus : int, level : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-generalmodel.genus"></a>`genus` | `int` | Arithmetic genus `g >= 3`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-generalmodel.level"></a>`level` | `int` | Modular level `N`. |

### <a name="type-x0_curve"></a>`x0_curve`

```sml
type x0_curve = {
  level : int,
  genus : int,
  index : IntInf.int,
  cusps : int,
  nu2 : int,
  nu3 : int,
  model : curve_model
}
```

Modular curve `X_0(N)` with topological invariants and explicit model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-x0_curve.level"></a>`level` | `int` | Level `N >= 1`. |
| <a name="fld-x0_curve.genus"></a>`genus` | `int` | Exact genus `g(X_0(N))`. |
| <a name="fld-x0_curve.index"></a>`index` | `IntInf.int` | Dedekind index `psi(N) = [SL_2(Z) : Gamma_0(N)]`. |
| <a name="fld-x0_curve.cusps"></a>`cusps` | `int` | Exact number of cusps `nu_inf(N)`. |
| <a name="fld-x0_curve.nu2"></a>`nu2` | `int` | Number of elliptic points of order 2. |
| <a name="fld-x0_curve.nu3"></a>`nu3` | `int` | Number of elliptic points of order 3. |
| <a name="fld-x0_curve.model"></a>`model` | `curve_model` | Explicit geometric model for `X_0(N)`. |

### <a name="type-lmfdb_hook"></a>`lmfdb_hook`

```sml
type lmfdb_hook = int -> x0_curve option
```

Pure external LMFDB lookup hook supplying explicit [`x0_curve`](#type-x0_curve) models by level `N`.

## q-expansions and modular polynomials

### <a name="val-jseries"></a>`jSeries`

```sml
val jSeries : int -> IntInf.int PowerSeries.ser
```

`jSeries numTerms` computes the exact `q`\-expansion `j(q) = q^(-1) + 744 + 196884*q + ...` to `numTerms` significant terms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numTerms < 1`.

### <a name="val-etaquotient"></a>`etaQuotient`

```sml
val etaQuotient : (int * int) list * int -> IntInf.int PowerSeries.ser
```

`etaQuotient (exponents, numTerms)` computes `prod_k (prod_{n>=1} (1 - q^{k*n}))^{e_k}` to `numTerms` terms (omitting fractional `q`\-shift).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any `k < 1` or `numTerms < 1`.

### <a name="val-modularpoly"></a>`modularPoly`

```sml
val modularPoly : poly_kind * int -> modular_poly
```

`modularPoly (kind, level)` computes the exact modular polynomial `Phi_level(X, Y)` of family `kind` from `q`\-expansions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `level < 2` or unsupported for `kind`.

**Equivalents** Magma V2.30 H140 `ClassicalModularPolynomial`, `AtkinModularPolynomial`, `CanonicalModularPolynomial`; PARI/GP `polmodular`.

### <a name="val-evalmodularpolyctx"></a>`evalModularPolyCtx`

```sml
val evalModularPolyCtx : 'a RingCtx.ring_ctx -> modular_poly * 'a * 'a -> 'a
```

`evalModularPolyCtx ctx (mp, xVal, yVal)` evaluates `mp` at `(xVal, yVal)` over any [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

### <a name="val-evalmodularpolyq"></a>`evalModularPolyQ`

```sml
val evalModularPolyQ : modular_poly * Rational.t * Rational.t -> Rational.t
```

`evalModularPolyQ (mp, xVal, yVal)` evaluates `mp` at rational point `(xVal, yVal)`.

### <a name="val-specializex"></a>`specializeX`

```sml
val specializeX : modular_poly * Rational.t -> RatPoly.t
```

`specializeX (mp, xVal)` returns the univariate polynomial `Phi_N(xVal, Y) in Q[Y]`.

## Topological invariants, Atkin-Lehner involutions, and moduli interpretation

### <a name="val-x0genus"></a>`x0Genus`

```sml
val x0Genus : int -> int
```

`x0Genus level` computes the exact genus `g(X_0(level))` for any `level >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1`.

### <a name="val-x0invariants"></a>`x0Invariants`

```sml
val x0Invariants : int -> {index : IntInf.int, cusps : int, nu2 : int, nu3 : int, genus : int}
```

`x0Invariants level` computes `{index, cusps, nu2, nu3, genus}` for `X_0(level)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-x0invariants.index"></a>`index` | `IntInf.int` |  |
| <a name="fld-x0invariants.cusps"></a>`cusps` | `int` |  |
| <a name="fld-x0invariants.nu2"></a>`nu2` | `int` |  |
| <a name="fld-x0invariants.nu3"></a>`nu3` | `int` |  |
| <a name="fld-x0invariants.genus"></a>`genus` | `int` |  |

### <a name="val-jmapgenus0"></a>`jMapGenus0`

```sml
val jMapGenus0 : x0_curve * Rational.t -> Rational.t option
```

`jMapGenus0 (crv, t)` evaluates the rational `j`\-map `j(t)` on a genus-0 modular curve (`NONE` at a cusp pole).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `crv` is not a genus-0 model.

**Equivalents** Magma V2.30 H141 `jInvariant`.

### <a name="val-atkinlehnergenus0"></a>`atkinLehnerGenus0`

```sml
val atkinLehnerGenus0 : x0_curve * int * Rational.t -> Rational.t option
```

`atkinLehnerGenus0 (crv, d, t)` applies the Atkin-Lehner involution `w_d` (`d || level`) at parameter `t` on genus-0 `crv`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not a Hall divisor of `#level crv` or `crv` is not genus 0.

**Equivalents** Magma V2.30 H140 `AtkinLehnerInvolution`.

### <a name="val-atkinlehnerell"></a>`atkinLehnerEll`

```sml
val atkinLehnerEll : x0_curve * int * Rational.t Ell.point -> Rational.t Ell.point
```

`atkinLehnerEll (crv, d, pt)` applies the Atkin-Lehner involution `w_d` on genus-1 elliptic curve `crv`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not a Hall divisor of `#level crv` or `crv` is not genus 1.

**Equivalents** Magma V2.30 H140 `AtkinLehnerInvolution`.

### <a name="val-modulicurves"></a>`moduliCurves`

```sml
val moduliCurves : x0_curve * Rational.t -> (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
```

`moduliCurves (crv, t)` constructs the `N`\-isogenous elliptic curve pair `(E, E')` corresponding to non-cuspidal `t` on genus-0 `X_0(N)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `crv` is not genus 0.

**Equivalents** Magma V2.30 H141 `IsogenousCurves`, `ModuliPoints`.

---

<sub>Generated by runedoc from lib/math/curve/mod\_curve\_sig.sml; do not edit.</sub>
