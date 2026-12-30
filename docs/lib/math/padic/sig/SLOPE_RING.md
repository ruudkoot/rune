# signature SLOPE_RING

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics &rsaquo; **SLOPE_RING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/math/padic/slope\_ring\_sig.sml](../../../../../lib/math/padic/slope_ring_sig.sml) |

## Synopsis

```sml
signature SLOPE_RING
structure SlopeRing :> SLOPE_RING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SlopeRing`](../str/SlopeRing.md) |  | [lib/math/padic/slope\_ring.sml](../../../../../lib/math/padic/slope_ring.sml) |

Caruso-Roe-Vaccon `p`\-adic slope rings `S^nu` of power series over `Q_p`
converging on the closed disc `v_p(x) >= nu`, with Gauss valuation `v_nu`,
slope-`nu` Newton polygons, Weierstrass preparation (`f = u * P`),
Weierstrass division (`g = q * f + r`), Hensel factorization, and [`RingCtx`](../../algebra/str/RingCtx.md)
adapters.

**Equivalents** Magma V2.30 H57 [`SlopeRing`](../str/SlopeRing.md), `Valuation`, `NewtonPolygon`,
`WeierstrassPreparation`, `WeierstrassDivision`, `Factorization`, `Roots`.

## Contents

[Types](#types) &middot;
[Ring construction and inspection](#ring-construction-and-inspection) &middot;
[Element construction and inspection](#element-construction-and-inspection) &middot;
[Arithmetic and evaluation](#arithmetic-and-evaluation) &middot;
[Newton polygons, Weierstrass theorems, roots, and Hensel factorization](#newton-polygons-weierstrass-theorems-roots-and-hensel-factorization) &middot;
[Formatting and RingCtx adapter](#formatting-and-ringctx-adapter)

## Interface

<pre>
signature SLOPE_RING =
sig
  type <a href="#type-ring">ring</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-weierstrass_prep">weierstrass_prep</a> = {
    <a href="#fld-weierstrass_prep.unit">unit</a> : elt,
    <a href="#fld-weierstrass_prep.distpoly">distPoly</a> : Padic.t PolyCtx.poly,
    <a href="#fld-weierstrass_prep.degree">degree</a> : int
  }
  type <a href="#type-weierstrass_div">weierstrass_div</a> = {
    <a href="#fld-weierstrass_div.quot">quot</a> : elt,
    <a href="#fld-weierstrass_div.rem">rem</a> : Padic.t PolyCtx.poly
  }
  type <a href="#type-slope_factor">slope_factor</a> = {
    <a href="#fld-slope_factor.unit">unit</a> : elt,
    <a href="#fld-slope_factor.factors">factors</a> : (Padic.t PolyCtx.poly * int) list
  }
  val <a href="#val-make">make</a> : IntInf.int * Rational.t * int -&gt; ring
  val <a href="#val-prime">prime</a> : ring -&gt; IntInf.int
  val <a href="#val-basefield">baseField</a> : ring -&gt; Padic.field
  val <a href="#val-slope">slope</a> : ring -&gt; Rational.t
  val <a href="#val-defaultprec">defaultPrec</a> : ring -&gt; int
  val <a href="#val-zero">zero</a> : ring * Rational.t -&gt; elt
  val <a href="#val-one">one</a> : ring -&gt; elt
  val <a href="#val-var">var</a> : ring -&gt; elt
  val <a href="#val-const">const</a> : ring * Padic.t -&gt; elt
  val <a href="#val-frompadicpoly">fromPadicPoly</a> : ring * Padic.t PolyCtx.poly * Rational.t -&gt; elt
  val <a href="#val-fromratpoly">fromRatPoly</a> : ring * RatPoly.t * int -&gt; elt
  val <a href="#val-fromintpoly">fromIntPoly</a> : ring * IntPoly.t * int -&gt; elt
  val <a href="#val-fromcoeffs">fromCoeffs</a> : ring * Padic.t vector * Rational.t -&gt; elt
  val <a href="#val-tocoeffs">toCoeffs</a> : elt -&gt; Padic.t vector
  val <a href="#val-coeff">coeff</a> : ring * elt * int -&gt; Padic.t
  val <a href="#val-absprec">absPrec</a> : elt -&gt; Rational.t
  val <a href="#val-iszero">isZero</a> : elt -&gt; bool
  val <a href="#val-gaussval">gaussVal</a> : ring * elt -&gt; Rational.t option
  val <a href="#val-weierstrassdegree">weierstrassDegree</a> : ring * elt -&gt; int
  val <a href="#val-isunit">isUnit</a> : ring * elt -&gt; bool
  val <a href="#val-changeprec">changePrec</a> : ring * elt * Rational.t -&gt; elt
  val <a href="#val-equaltoprec">equalToPrec</a> : ring * elt * elt * Rational.t -&gt; bool
  val <a href="#val-add">add</a> : ring * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : ring * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : ring * elt -&gt; elt
  val <a href="#val-scale">scale</a> : ring * Padic.t * elt -&gt; elt
  val <a href="#val-mul">mul</a> : ring * elt * elt -&gt; elt
  val <a href="#val-pow">pow</a> : ring * elt * int -&gt; elt
  val <a href="#val-inv">inv</a> : ring * elt -&gt; elt
  val <a href="#val-deriv">deriv</a> : ring * elt -&gt; elt
  val <a href="#val-eval">eval</a> : ring * elt * Padic.t -&gt; Padic.t
  val <a href="#val-newtonpolygon">newtonPolygon</a> : ring * elt -&gt; NewtonPoly.polygon
  val <a href="#val-slopesindisc">slopesInDisc</a> : ring * elt -&gt; (Rational.t * int) list
  val <a href="#val-weierstrassdiv">weierstrassDiv</a> : ring * elt * elt -&gt; weierstrass_div
  val <a href="#val-weierstrassprep">weierstrassPrep</a> : ring * elt -&gt; weierstrass_prep
  val <a href="#val-factor">factor</a> : ring * elt -&gt; slope_factor
  val <a href="#val-roots">roots</a> : ring * elt -&gt; Padic.t list
  val <a href="#val-tostring">toString</a> : ring * elt -&gt; string
  val <a href="#val-ringctx">ringCtx</a> : ring -&gt; elt RingCtx.ring_ctx
end
</pre>

## Types

### <a name="type-ring"></a>`ring`

```sml
type ring
```

Handle for the `p`\-adic slope ring `S^nu` at prime `p` and rational slope `nu`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Truncated series in `S^nu` known modulo `{g : v_nu(g) >= absPrec}`.

### <a name="type-weierstrass_prep"></a>`weierstrass_prep`

```sml
type weierstrass_prep = {
  unit : elt,
  distPoly : Padic.t PolyCtx.poly,
  degree : int
}
```

Result of Weierstrass preparation `f = unit * distPoly` in `S^nu`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weierstrass_prep.unit"></a>`unit` | `elt` | Invertible unit series `u in (S^nu)^*` (Weierstrass degree `0`). |
| <a name="fld-weierstrass_prep.distpoly"></a>`distPoly` | `Padic.t PolyCtx.poly` | Monic distinguished polynomial `P in Q_p[x]` of degree `degree`. |
| <a name="fld-weierstrass_prep.degree"></a>`degree` | `int` | Weierstrass degree `d = max {n : v_p(a_n) + n*nu = v_nu(f)}`. |

### <a name="type-weierstrass_div"></a>`weierstrass_div`

```sml
type weierstrass_div = {
  quot : elt,
  rem : Padic.t PolyCtx.poly
}
```

Result of Weierstrass division `g = quot * f + rem` with `deg rem < weierstrassDegree f`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weierstrass_div.quot"></a>`quot` | `elt` | Quotient series `q in S^nu`. |
| <a name="fld-weierstrass_div.rem"></a>`rem` | `Padic.t PolyCtx.poly` | Remainder polynomial `r in Q_p[x]` with `deg r < weierstrassDegree f`. |

### <a name="type-slope_factor"></a>`slope_factor`

```sml
type slope_factor = {
  unit : elt,
  factors : (Padic.t PolyCtx.poly * int) list
}
```

Result of Hensel factorization `f = unit * prod P_i^{e_i}` in `S^nu`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slope_factor.unit"></a>`unit` | `elt` | Unit series `u in (S^nu)^*`. |
| <a name="fld-slope_factor.factors"></a>`factors` | `(Padic.t PolyCtx.poly * int) list` | Monic irreducible distinguished factors `(P_i, mult)` with all roots in `v_p(x) >= nu`. |

## Ring construction and inspection

### <a name="val-make"></a>`make`

```sml
val make : IntInf.int * Rational.t * int -> ring
```

`make (p, slope, defaultPrec)` constructs the slope ring `S^slope` over `Q_p` with default `v_slope`\-precision `defaultPrec >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or `Precision` if `defaultPrec < 1`.

**Equivalents** Magma V2.30 H57 [`SlopeRing`](../str/SlopeRing.md).

### <a name="val-prime"></a>`prime`

```sml
val prime : ring -> IntInf.int
```

`prime r` returns the prime `p` of `r`.

### <a name="val-basefield"></a>`baseField`

```sml
val baseField : ring -> Padic.field
```

`baseField r` returns the underlying [`Padic.field`](../sig/PADIC.md#type-field) `Q_p` of `r`.

### <a name="val-slope"></a>`slope`

```sml
val slope : ring -> Rational.t
```

`slope r` returns the rational disc slope `nu` of `r`.

### <a name="val-defaultprec"></a>`defaultPrec`

```sml
val defaultPrec : ring -> int
```

`defaultPrec r` returns the default `v_nu`\-precision of `r`.

## Element construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : ring * Rational.t -> elt
```

`zero (r, absPrec)` constructs the zero series `O(I_{absPrec})` in `r`.

### <a name="val-one"></a>`one`

```sml
val one : ring -> elt
```

`one r` returns the multiplicative identity `1` at `defaultPrec r`.

### <a name="val-var"></a>`var`

```sml
val var : ring -> elt
```

`var r` returns the indeterminate `x` at `defaultPrec r`.

### <a name="val-const"></a>`const`

```sml
val const : ring * Padic.t -> elt
```

`const (r, c)` constructs constant series `c` in `r`.

### <a name="val-frompadicpoly"></a>`fromPadicPoly`

```sml
val fromPadicPoly : ring * Padic.t PolyCtx.poly * Rational.t -> elt
```

`fromPadicPoly (r, poly, absPrec)` embeds polynomial `poly in Q_p[x]` into `S^nu` modulo `v_nu >= absPrec`.

### <a name="val-fromratpoly"></a>`fromRatPoly`

```sml
val fromRatPoly : ring * RatPoly.t * int -> elt
```

`fromRatPoly (r, poly, relPrec)` embeds exact rational polynomial `poly in Q[x]` into `S^nu` with relative `v_nu`\-precision `relPrec >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `relPrec < 1`.

### <a name="val-fromintpoly"></a>`fromIntPoly`

```sml
val fromIntPoly : ring * IntPoly.t * int -> elt
```

`fromIntPoly (r, poly, relPrec)` embeds exact integer polynomial `poly in Z[x]` into `S^nu` with relative `v_nu`\-precision `relPrec >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `relPrec < 1`.

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : ring * Padic.t vector * Rational.t -> elt
```

`fromCoeffs (r, coeffs, absPrec)` constructs a canonical element of `S^nu` from ascending `Q_p` coefficients modulo `v_nu >= absPrec`.

### <a name="val-tocoeffs"></a>`toCoeffs`

```sml
val toCoeffs : elt -> Padic.t vector
```

`toCoeffs f` returns the truncated ascending `Q_p` coefficient vector of `f`.

### <a name="val-coeff"></a>`coeff`

```sml
val coeff : ring * elt * int -> Padic.t
```

`coeff (r, f, n)` returns the `n`\-th coefficient `a_n` of `f` (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-absprec"></a>`absPrec`

```sml
val absPrec : elt -> Rational.t
```

`absPrec f` returns the absolute Gauss-valuation precision cutoff `N` of `f`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : elt -> bool
```

`isZero f` returns `true` iff all terms of `f` vanish modulo `absPrec f`.

### <a name="val-gaussval"></a>`gaussVal`

```sml
val gaussVal : ring * elt -> Rational.t option
```

`gaussVal (r, f)` returns `SOME (v_nu(f))` for nonzero `f`, or `NONE` if `isZero f`.

**Equivalents** Magma V2.30 H57 `Valuation`.

### <a name="val-weierstrassdegree"></a>`weierstrassDegree`

```sml
val weierstrassDegree : ring * elt -> int
```

`weierstrassDegree (r, f)` returns `max {n : v_p(a_n) + n*nu = v_nu(f)}` (`~1` for zero).

**Equivalents** Magma V2.30 H57 `WeierstrassDegree`.

### <a name="val-isunit"></a>`isUnit`

```sml
val isUnit : ring * elt -> bool
```

`isUnit (r, f)` returns `true` iff `f` is invertible in `S^nu` (`weierstrassDegree (r, f) = 0`).

### <a name="val-changeprec"></a>`changePrec`

```sml
val changePrec : ring * elt * Rational.t -> elt
```

`changePrec (r, f, newAbsPrec)` truncates or zero-extends `f` to absolute Gauss precision `newAbsPrec`.

### <a name="val-equaltoprec"></a>`equalToPrec`

```sml
val equalToPrec : ring * elt * elt * Rational.t -> bool
```

`equalToPrec (r, a, b, targetAbs)` returns `true` iff `v_nu(a - b) >= targetAbs` (or `isZero (a - b)`).

## Arithmetic and evaluation

### <a name="val-add"></a>`add`

```sml
val add : ring * elt * elt -> elt
```

`add (r, a, b)` computes `a + b` in `S^nu`.

### <a name="val-sub"></a>`sub`

```sml
val sub : ring * elt * elt -> elt
```

`sub (r, a, b)` computes `a - b` in `S^nu`.

### <a name="val-neg"></a>`neg`

```sml
val neg : ring * elt -> elt
```

`neg (r, a)` computes `-a` in `S^nu`.

### <a name="val-scale"></a>`scale`

```sml
val scale : ring * Padic.t * elt -> elt
```

`scale (r, c, a)` computes `c * a` for scalar `c in Q_p`.

### <a name="val-mul"></a>`mul`

```sml
val mul : ring * elt * elt -> elt
```

`mul (r, a, b)` computes `a * b` in `S^nu`.

### <a name="val-pow"></a>`pow`

```sml
val pow : ring * elt * int -> elt
```

`pow (r, a, n)` computes `a^n` in `S^nu` (`n < 0` requires `isUnit (r, a)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `n < 0` and `a` is not a unit.

### <a name="val-inv"></a>`inv`

```sml
val inv : ring * elt -> elt
```

`inv (r, a)` computes `a^-1` in `S^nu` for a unit `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a` is not a unit in `S^nu`.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : ring * elt -> elt
```

`deriv (r, a)` computes the formal derivative `da/dx` in `S^nu`.

### <a name="val-eval"></a>`eval`

```sml
val eval : ring * elt * Padic.t -> Padic.t
```

`eval (r, f, x)` evaluates `f(x)` at `x in Q_p` inside the closed convergence disc `v_p(x) >= slope r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` lies outside `v_p(x) >= slope r`.

## Newton polygons, Weierstrass theorems, roots, and Hensel factorization

### <a name="val-newtonpolygon"></a>`newtonPolygon`

```sml
val newtonPolygon : ring * elt -> NewtonPoly.polygon
```

`newtonPolygon (r, f)` returns the `p`\-adic [`NewtonPoly.polygon`](../../poly/sig/NEWTON_POLY.md#type-polygon) plotting `(n, v_p(a_n))` of `f`.

**Equivalents** Magma V2.30 H57 `NewtonPolygon`.

### <a name="val-slopesindisc"></a>`slopesInDisc`

```sml
val slopesInDisc : ring * elt -> (Rational.t * int) list
```

`slopesInDisc (r, f)` returns all Newton-polygon `(slope, multiplicity)` pairs with `slope <= ~nu` (corresponding to roots in `v_p(x) >= nu`).

### <a name="val-weierstrassdiv"></a>`weierstrassDiv`

```sml
val weierstrassDiv : ring * elt * elt -> weierstrass_div
```

`weierstrassDiv (r, g, f)` computes unique `{quot, rem}` with `g = quot * f + rem` and `deg rem < weierstrassDegree (r, f)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero f`.

**Equivalents** Magma V2.30 H57 `WeierstrassDivision`.

### <a name="val-weierstrassprep"></a>`weierstrassPrep`

```sml
val weierstrassPrep : ring * elt -> weierstrass_prep
```

`weierstrassPrep (r, f)` factors nonzero `f = unit * distPoly` where `unit` is invertible in `S^nu` and `distPoly` is monic of degree `weierstrassDegree (r, f)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero f`.

**Equivalents** Magma V2.30 H57 `WeierstrassPreparation`.

### <a name="val-factor"></a>`factor`

```sml
val factor : ring * elt -> slope_factor
```

`factor (r, f)` computes the complete Hensel factorization `f = unit * prod P_i^{e_i}` in `S^nu`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero f`.

**Equivalents** Magma V2.30 H57 `Factorization`.

### <a name="val-roots"></a>`roots`

```sml
val roots : ring * elt -> Padic.t list
```

`roots (r, f)` computes all roots of `f` in `Q_p` lying in the closed convergence disc `v_p(x) >= slope r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero f`.

**Equivalents** Magma V2.30 H57 `Roots`.

## Formatting and RingCtx adapter

### <a name="val-tostring"></a>`toString`

```sml
val toString : ring * elt -> string
```

`toString (r, f)` formats `f` in ASCII power-series notation.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : ring -> elt RingCtx.ring_ctx
```

`ringCtx r` exposes `S^nu` as a first-class commutative [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

---

<sub>Generated by runedoc from lib/math/padic/slope\_ring\_sig.sml; do not edit.</sub>
