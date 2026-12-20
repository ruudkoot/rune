# signature PADIC_POLY

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PADIC_POLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/math/padic/padic\_poly\_sig.sml](../../../../../lib/math/padic/padic_poly_sig.sml) |

## Synopsis

```sml
signature PADIC_POLY
structure PadicPoly :> PADIC_POLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PadicPoly`](../str/PadicPoly.md) |  | [lib/math/padic/padic\_poly.sml](../../../../../lib/math/padic/padic_poly.sml) |

p-adic polynomial operations: Newton polygons, Hensel root lifting,
p-adic root finding, and Round-4 / Montes factorization over `Q_p[x]`.

Also provides Teichmuller polynomials and local field enumeration
(`padicfields`).

**Equivalents** PARI/GP `newtonpoly`, `padicappr`, `polrootspadic`,
`factorpadic`, `polteichmuller`, `padicfields`.

## Interface

<pre>
signature PADIC_POLY =
sig
  type <a href="#type-local_ext">local_ext</a> = {
    <a href="#fld-local_ext.definingpoly">definingPoly</a> : IntPoly.t,
    <a href="#fld-local_ext.ramindex">ramIndex</a> : int,
    <a href="#fld-local_ext.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-local_ext.discval">discVal</a> : int,
    <a href="#fld-local_ext.numauto">numAuto</a> : int
  }
  val <a href="#val-newtonpoly">newtonPoly</a> : IntPoly.t * IntInf.int -&gt; Rational.t list
  val <a href="#val-rootspadic">rootsPadic</a> : Padic.field * IntPoly.t * int -&gt; Padic.t list
  val <a href="#val-padicappr">padicAppr</a> : Padic.field * IntPoly.t * Padic.t * int -&gt; Padic.t list
  val <a href="#val-factorpadic">factorPadic</a> : Padic.field * IntPoly.t * int -&gt; (Padic.t PolyCtx.poly * int) list
  val <a href="#val-polteichmuller">polTeichmuller</a> : IntInf.int * int * int -&gt; IntPoly.t
  val <a href="#val-padicfields">padicFields</a> : IntInf.int * int * bool -&gt; local_ext list
end
</pre>

### <a name="type-local_ext"></a>`local_ext`

```sml
type local_ext = {
  definingPoly : IntPoly.t,
  ramIndex : int,
  inertiaDeg : int,
  discVal : int,
  numAuto : int
}
```

Local field extension descriptor returned by [`padicFields`](#val-padicfields).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_ext.definingpoly"></a>`definingPoly` | `IntPoly.t` | Monic irreducible integer polynomial defining the extension over `Q_p`. |
| <a name="fld-local_ext.ramindex"></a>`ramIndex` | `int` | Ramification index `e = [L : K]`. |
| <a name="fld-local_ext.inertiadeg"></a>`inertiaDeg` | `int` | Residue field inertia degree `f = [K : Q_p]`. |
| <a name="fld-local_ext.discval"></a>`discVal` | `int` | `p`\-adic valuation `v_p(Disc(L / Q_p))` of the field discriminant. |
| <a name="fld-local_ext.numauto"></a>`numAuto` | `int` | Number of `Q_p`\-automorphisms `\|Aut(L / Q_p)\|`. |

### <a name="val-newtonpoly"></a>`newtonPoly`

```sml
val newtonPoly : IntPoly.t * IntInf.int -> Rational.t list
```

`newtonPoly (poly, p)` computes the lower convex hull slopes `[s_1, ..., s_d]` of the `p`\-adic Newton polygon of `poly`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** PARI/GP `newtonpoly`.

### <a name="val-rootspadic"></a>`rootsPadic`

```sml
val rootsPadic : Padic.field * IntPoly.t * int -> Padic.t list
```

`rootsPadic (f, poly, relPrec)` computes all roots of `poly` in `Q_p` to `relPrec` digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `poly` is zero, or `Precision` if `relPrec < 1`.

**Equivalents** PARI/GP `polrootspadic`.

### <a name="val-padicappr"></a>`padicAppr`

```sml
val padicAppr : Padic.field * IntPoly.t * Padic.t * int -> Padic.t list
```

`padicAppr (f, poly, approxRoot, relPrec)` refines an approximate root `approxRoot` of `poly` in `Q_p` to `relPrec` digits via Hensel lifting.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `poly` is zero, or `Precision` if `relPrec < 1`.

**Equivalents** PARI/GP `padicappr`.

### <a name="val-factorpadic"></a>`factorPadic`

```sml
val factorPadic : Padic.field * IntPoly.t * int -> (Padic.t PolyCtx.poly * int) list
```

`factorPadic (f, poly, relPrec)` factors `poly` over `Q_p[x]` to `relPrec` p-adic digits via Round-4 / Montes algorithm.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `poly` is zero, or `Precision` if `relPrec < 1`.

**Equivalents** PARI/GP `factorpadic`.

### <a name="val-polteichmuller"></a>`polTeichmuller`

```sml
val polTeichmuller : IntInf.int * int * int -> IntPoly.t
```

`polTeichmuller (p, deg, relPrec)` computes the monic Teichmuller polynomial of degree `deg` over `Q_p`.

The roots of the returned polynomial are `(p^deg - 1)`\-st roots of unity
lifted modulo `p^relPrec`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 1`, or `Precision` if `relPrec < 1`.

**Equivalents** PARI/GP `polteichmuller`.

### <a name="val-padicfields"></a>`padicFields`

```sml
val padicFields : IntInf.int * int * bool -> local_ext list
```

`padicFields (p, deg, onlyPols)` enumerates defining polynomials (and invariants) of all isomorphism classes of degree-`deg` extensions of `Q_p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 1`.

**Equivalents** PARI/GP `padicfields`.

---

<sub>Generated by runedoc from lib/math/padic/padic\_poly\_sig.sml; do not edit.</sub>
