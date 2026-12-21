# signature HYPERELL

[Elliptic &amp; Hyperelliptic Curves](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **HYPERELL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/hyperell\_sig.sml](../../../../../lib/math/curve/hyperell_sig.sml) |

## Synopsis

```sml
signature HYPERELL
structure Hyperell :> HYPERELL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Hyperell`](../str/Hyperell.md) |  | [lib/math/curve/hyperell.sml](../../../../../lib/math/curve/hyperell.sml) |

Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)` over `Q`, `C`, and
generic `FieldCtx` domains.

Supports Liu's genus-2 local/global reduction, Igusa invariants, minimal and
extremal integral models, Stoll-Cremona reduction, Kedlaya-Harvey p-adic
Frobenius and zeta characteristic polynomials, Molin-Neurohr complex period
matrices, Stoll's rational-point sieve, automorphisms, and isomorphisms.

**Equivalents** PARI/GP `genus2red`, `genus2igusa`, `genus2charpoly`,
`hyperellred`, `hyperellminimalmodel`, `hyperellminimaldisc`,
`hyperellextremalmodels`, `hyperellcharpoly`, `hyperelldisc`,
`hyperellisoncurve`, `hyperellordinate`, `hyperellchangecurve`,
`hyperellchangepoint`, `hyperellchangepointinv`, `hyperellchangecompose`,
`hyperellchangeinvert`, `hyperellpadicfrobenius`, `hyperellperiods`,
`hyperellratpoints`, `hyperellauto`, `hyperellisisom`; SageMath
`HyperellipticCurve`.

## Contents

[Types](#types) &middot;
[Models, invariants, points, and coordinate changes](#models-invariants-points-and-coordinate-changes) &middot;
[Reduction, minimal models, and genus-2 invariants](#reduction-minimal-models-and-genus-2-invariants) &middot;
[Point counting, Kedlaya-Harvey p-adic Frobenius, periods, rational points, isomorphisms](#point-counting-kedlaya-harvey-p-adic-frobenius-periods-rational-points-isomorphisms)

## Interface

<pre>
signature HYPERELL =
sig
  type 'a <a href="#type-curve">curve</a> = {<a href="#fld-curve.p">p</a> : 'a PolyCtx.poly, <a href="#fld-curve.q">q</a> : 'a PolyCtx.poly}
  datatype 'a <a href="#type-point">point</a> =
      <a href="#con-infplus">InfPlus</a>
    | <a href="#con-infminus">InfMinus</a>
    | <a href="#con-affine">Affine</a> of 'a * 'a
  type 'a <a href="#type-change">change</a> = {
    <a href="#fld-change.m00">m00</a> : 'a, <a href="#fld-change.m01">m01</a> : 'a, <a href="#fld-change.m10">m10</a> : 'a, <a href="#fld-change.m11">m11</a> : 'a,
    <a href="#fld-change.e">e</a> : 'a,
    <a href="#fld-change.h">h</a> : 'a PolyCtx.poly
  }
  type <a href="#type-igusa_invs">igusa_invs</a> = {
    <a href="#fld-igusa_invs.j2">j2</a> : Rational.t,
    <a href="#fld-igusa_invs.j4">j4</a> : Rational.t,
    <a href="#fld-igusa_invs.j6">j6</a> : Rational.t,
    <a href="#fld-igusa_invs.j8">j8</a> : Rational.t,
    <a href="#fld-igusa_invs.j10">j10</a> : Rational.t
  }
  type <a href="#type-genus2_red">genus2_red</a> = {
    <a href="#fld-genus2_red.conductor">conductor</a> : IntInf.int,
    <a href="#fld-genus2_red.conductorfactor">conductorFactor</a> : FactorInt.factorization,
    <a href="#fld-genus2_red.minimalmodel">minimalModel</a> : Rational.t curve,
    <a href="#fld-genus2_red.localtypes">localTypes</a> : (IntInf.int * string * string) list
  }
  val <a href="#val-discq">discQ</a> : Rational.t curve -&gt; Rational.t
  val <a href="#val-genus">genus</a> : 'a curve -&gt; int
  val <a href="#val-isoncurvectx">isOnCurveCtx</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a point -&gt; bool
  val <a href="#val-ordinateq">ordinateQ</a> : Rational.t curve * Rational.t -&gt; Rational.t list
  val <a href="#val-changecurvectx">changeCurveCtx</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a change -&gt; 'a curve
  val <a href="#val-changepointctx">changePointCtx</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-changepointinvctx">changePointInvCtx</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-changecomposectx">changeComposeCtx</a> : 'a RingCtx.field_ctx -&gt; 'a change * 'a change -&gt; 'a change
  val <a href="#val-changeinvertctx">changeInvertCtx</a> : 'a RingCtx.field_ctx -&gt; 'a change -&gt; 'a change
  val <a href="#val-genus2igusa">genus2Igusa</a> : Rational.t curve -&gt; igusa_invs
  val <a href="#val-genus2red">genus2Red</a> : Rational.t curve * IntInf.int option -&gt; genus2_red
  val <a href="#val-red">red</a> : Rational.t curve -&gt; Rational.t curve * Rational.t change
  val <a href="#val-minimalmodel">minimalModel</a> : Rational.t curve -&gt; Rational.t curve * Rational.t change
  val <a href="#val-minimaldisc">minimalDisc</a> : Rational.t curve -&gt; IntInf.int
  val <a href="#val-extremalmodels">extremalModels</a> : Rational.t curve * IntInf.int -&gt; (Rational.t curve * Rational.t change) list
  val <a href="#val-padicfrobenius">padicFrobenius</a> : Rational.t curve * IntInf.int * int -&gt; Padic.t vector vector
  val <a href="#val-charpoly">charPoly</a> : Rational.t curve * IntInf.int -&gt; IntPoly.t
  val <a href="#val-genus2charpoly">genus2CharPoly</a> : Rational.t curve * IntInf.int -&gt; IntPoly.t
  val <a href="#val-periods">periods</a> : int -&gt; ComplexBall.t curve -&gt; BallLinAlg.complex_mat
  val <a href="#val-ratpoints">ratPoints</a> : Rational.t curve * IntInf.int -&gt; Rational.t point list
  val <a href="#val-auto">auto</a> : Rational.t curve -&gt; Rational.t change list
  val <a href="#val-isisom">isIsom</a> : Rational.t curve * Rational.t curve -&gt; Rational.t change list
end
</pre>

## Types

### <a name="type-curve"></a>`curve`

```sml
type 'a curve = {p : 'a PolyCtx.poly, q : 'a PolyCtx.poly}
```

Hyperelliptic curve model `y^2 + q(x)*y = p(x)` over coefficient type `'a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-curve.p"></a>`p` | `'a PolyCtx.poly` |  |
| <a name="fld-curve.q"></a>`q` | `'a PolyCtx.poly` |  |

### <a name="type-point"></a>`point`

```sml
datatype 'a point =
    InfPlus
  | InfMinus
  | Affine of 'a * 'a
```

Affine or infinity point on a hyperelliptic curve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-infplus"></a>`InfPlus` |  | Positive / unique point at infinity. |
| <a name="con-infminus"></a>`InfMinus` |  | Negative point at infinity (even-degree models). |
| <a name="con-affine"></a>`Affine` | `'a * 'a` | Affine point `(x, y)` on the curve. |

### <a name="type-change"></a>`change`

```sml
type 'a change = {
  m00 : 'a, m01 : 'a, m10 : 'a, m11 : 'a,
  e : 'a,
  h : 'a PolyCtx.poly
}
```

Projective coordinate change `(M in GL_2, e in K^*, H(x))` on `y^2 + Q*y = P`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-change.m00"></a>`m00` | `'a` |  |
| <a name="fld-change.m01"></a>`m01` | `'a` |  |
| <a name="fld-change.m10"></a>`m10` | `'a` |  |
| <a name="fld-change.m11"></a>`m11` | `'a` |  |
| <a name="fld-change.e"></a>`e` | `'a` |  |
| <a name="fld-change.h"></a>`h` | `'a PolyCtx.poly` |  |

### <a name="type-igusa_invs"></a>`igusa_invs`

```sml
type igusa_invs = {
  j2 : Rational.t,
  j4 : Rational.t,
  j6 : Rational.t,
  j8 : Rational.t,
  j10 : Rational.t
}
```

Igusa-Clebsch / Igusa invariants `[J2, J4, J6, J8, J10]` of a genus-2 curve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-igusa_invs.j2"></a>`j2` | `Rational.t` |  |
| <a name="fld-igusa_invs.j4"></a>`j4` | `Rational.t` |  |
| <a name="fld-igusa_invs.j6"></a>`j6` | `Rational.t` |  |
| <a name="fld-igusa_invs.j8"></a>`j8` | `Rational.t` |  |
| <a name="fld-igusa_invs.j10"></a>`j10` | `Rational.t` |  |

### <a name="type-genus2_red"></a>`genus2_red`

```sml
type genus2_red = {
  conductor : IntInf.int,
  conductorFactor : FactorInt.factorization,
  minimalModel : Rational.t curve,
  localTypes : (IntInf.int * string * string) list
}
```

Liu's genus-2 reduction report (`genus2red`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genus2_red.conductor"></a>`conductor` | `IntInf.int` |  |
| <a name="fld-genus2_red.conductorfactor"></a>`conductorFactor` | `FactorInt.factorization` |  |
| <a name="fld-genus2_red.minimalmodel"></a>`minimalModel` | `Rational.t curve` |  |
| <a name="fld-genus2_red.localtypes"></a>`localTypes` | `(IntInf.int * string * string) list` |  |

## Models, invariants, points, and coordinate changes

### <a name="val-discq"></a>`discQ`

```sml
val discQ : Rational.t curve -> Rational.t
```

`discQ c` computes the exact discriminant of hyperelliptic curve `c / Q`.

**Equivalents** PARI/GP `hyperelldisc`.

### <a name="val-genus"></a>`genus`

```sml
val genus : 'a curve -> int
```

`genus c` returns the arithmetic genus `g = floor((max(deg p, 2*deg q) - 1)/2)`.

### <a name="val-isoncurvectx"></a>`isOnCurveCtx`

```sml
val isOnCurveCtx : 'a RingCtx.field_ctx -> 'a curve * 'a point -> bool
```

`isOnCurveCtx ctx (c, pt)` tests whether `pt` lies on `c`.

**Equivalents** PARI/GP `hyperellisoncurve`.

### <a name="val-ordinateq"></a>`ordinateQ`

```sml
val ordinateQ : Rational.t curve * Rational.t -> Rational.t list
```

`ordinateQ (c, x)` computes all rational `y` with `(x, y)` on `c / Q`.

**Equivalents** PARI/GP `hyperellordinate`.

### <a name="val-changecurvectx"></a>`changeCurveCtx`

```sml
val changeCurveCtx : 'a RingCtx.field_ctx -> 'a curve * 'a change -> 'a curve
```

`changeCurveCtx ctx (c, ch)` transforms `c` under coordinate change `ch`.

**Equivalents** PARI/GP `hyperellchangecurve`.

### <a name="val-changepointctx"></a>`changePointCtx`

```sml
val changePointCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`changePointCtx ctx (pt, ch)` transforms point `pt` under `ch`.

**Equivalents** PARI/GP `hyperellchangepoint`.

### <a name="val-changepointinvctx"></a>`changePointInvCtx`

```sml
val changePointInvCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`changePointInvCtx ctx (pt, ch)` applies inverse transform of `ch` to `pt`.

**Equivalents** PARI/GP `hyperellchangepointinv`.

### <a name="val-changecomposectx"></a>`changeComposeCtx`

```sml
val changeComposeCtx : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change
```

`changeComposeCtx ctx (c1, c2)` composes two hyperelliptic coordinate changes.

**Equivalents** PARI/GP `hyperellchangecompose`.

### <a name="val-changeinvertctx"></a>`changeInvertCtx`

```sml
val changeInvertCtx : 'a RingCtx.field_ctx -> 'a change -> 'a change
```

`changeInvertCtx ctx ch` inverts coordinate change `ch`.

**Equivalents** PARI/GP `hyperellchangeinvert`.

## Reduction, minimal models, and genus-2 invariants

### <a name="val-genus2igusa"></a>`genus2Igusa`

```sml
val genus2Igusa : Rational.t curve -> igusa_invs
```

`genus2Igusa c` computes Igusa invariants `[J2, J4, J6, J8, J10]` of genus-2 curve `c`.

**Equivalents** PARI/GP `genus2igusa`.

### <a name="val-genus2red"></a>`genus2Red`

```sml
val genus2Red : Rational.t curve * IntInf.int option -> genus2_red
```

`genus2Red (c, primeOpt)` runs Qing Liu's genus-2 reduction algorithm globally (`NONE`) or at `primeOpt`.

**Equivalents** PARI/GP `genus2red`.

### <a name="val-red"></a>`red`

```sml
val red : Rational.t curve -> Rational.t curve * Rational.t change
```

`red c` reduces the binary form and coefficients of `c / Q` via Stoll-Cremona reduction.

**Equivalents** PARI/GP `hyperellred`.

### <a name="val-minimalmodel"></a>`minimalModel`

```sml
val minimalModel : Rational.t curve -> Rational.t curve * Rational.t change
```

`minimalModel c` computes a global minimal integral model of `c / Q` and coordinate transform.

**Equivalents** PARI/GP `hyperellminimalmodel`.

### <a name="val-minimaldisc"></a>`minimalDisc`

```sml
val minimalDisc : Rational.t curve -> IntInf.int
```

`minimalDisc c` returns the minimal integral discriminant of `c / Q`.

**Equivalents** PARI/GP `hyperellminimaldisc`.

### <a name="val-extremalmodels"></a>`extremalModels`

```sml
val extremalModels : Rational.t curve * IntInf.int -> (Rational.t curve * Rational.t change) list
```

`extremalModels (c, prime)` computes all extremal integral models of `c` at `prime`.

**Equivalents** PARI/GP `hyperellextremalmodels`.

## Point counting, Kedlaya-Harvey p-adic Frobenius, periods, rational points, isomorphisms

### <a name="val-padicfrobenius"></a>`padicFrobenius`

```sml
val padicFrobenius : Rational.t curve * IntInf.int * int -> Padic.t vector vector
```

`padicFrobenius (c, p, relPrec)` computes the `2g`\-by-`2g` Frobenius matrix on Monsky-Washnitzer cohomology via Kedlaya-Harvey.

**Equivalents** PARI/GP `hyperellpadicfrobenius`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : Rational.t curve * IntInf.int -> IntPoly.t
```

`charPoly (c, p)` computes the Frobenius characteristic polynomial `L_p(T)` of `c` at good odd prime `p`.

**Equivalents** PARI/GP `hyperellcharpoly`.

### <a name="val-genus2charpoly"></a>`genus2CharPoly`

```sml
val genus2CharPoly : Rational.t curve * IntInf.int -> IntPoly.t
```

`genus2CharPoly (c, p)` computes the Frobenius characteristic polynomial of genus-2 curve `c` mod `p`.

**Equivalents** PARI/GP `genus2charpoly`.

### <a name="val-periods"></a>`periods`

```sml
val periods : int -> ComplexBall.t curve -> BallLinAlg.complex_mat
```

`periods prec c` computes the `g`\-by-`2g` big period matrix `(Omega_1 | Omega_2)` of `c / C` at `prec` bits.

**Equivalents** PARI/GP `hyperellperiods`.

### <a name="val-ratpoints"></a>`ratPoints`

```sml
val ratPoints : Rational.t curve * IntInf.int -> Rational.t point list
```

`ratPoints (c, heightBound)` finds all rational points on `c / Q` of naive x-height `<= heightBound`.

**Equivalents** PARI/GP `hyperellratpoints`.

### <a name="val-auto"></a>`auto`

```sml
val auto : Rational.t curve -> Rational.t change list
```

`auto c` computes the rational automorphism group of `c`.

**Equivalents** PARI/GP `hyperellauto`.

### <a name="val-isisom"></a>`isIsom`

```sml
val isIsom : Rational.t curve * Rational.t curve -> Rational.t change list
```

`isIsom (c1, c2)` tests isomorphism between `c1` and `c2`, returning all isomorphisms `c1 -> c2`.

**Equivalents** PARI/GP `hyperellisisom`.

---

<sub>Generated by runedoc from lib/math/curve/hyperell\_sig.sml; do not edit.</sub>
