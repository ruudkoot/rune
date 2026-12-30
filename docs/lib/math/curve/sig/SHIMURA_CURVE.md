# signature SHIMURA_CURVE

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **SHIMURA_CURVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/shimura\_curve\_sig.sml](../../../../../lib/math/curve/shimura_curve_sig.sml) |

## Synopsis

```sml
signature SHIMURA_CURVE
structure ShimuraCurve :> SHIMURA_CURVE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ShimuraCurve`](../str/ShimuraCurve.md) |  | [lib/math/curve/shimura\_curve.sml](../../../../../lib/math/curve/shimura_curve.sml) |

Arithmetic Fuchsian groups and Shimura curves `X_0^D(N)` from indefinite
rational quaternion orders via John Voight's algorithm: Eichler hyperbolic
area, elliptic cycle counts, genus, certified [`RealBall`](../../realinf/str/RealBall.md) embeddings into
`SL_2(R)` and `SU(1, 1)`, Dirichlet fundamental domains, side-pairing
generators, and finite presentations in [`FpGroup.t`](../../group/sig/FP_GROUP.md#type-t) (Magma V2.30 H143).

**Equivalents** Magma V2.30 H143 `FuchsianGroup`, [`ShimuraCurve`](../str/ShimuraCurve.md),
`ArithmeticVolume`, `Genus`, `Signature`, `FundamentalDomain`,
`SidePairing`, `Group`, `ReduceToFundamentalDomain`, `QuaternionOrder`.

## Contents

[Types](#types) &middot;
[Construction and exact arithmetic invariants](#construction-and-exact-arithmetic-invariants) &middot;
[Certified hyperbolic embeddings, Voight fundamental domains, and presentations](#certified-hyperbolic-embeddings-voight-fundamental-domains-and-presentations)

## Interface

<pre>
signature SHIMURA_CURVE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-sl2_ball">sl2_ball</a> = {
    <a href="#fld-sl2_ball.a">a</a> : RealBall.t,
    <a href="#fld-sl2_ball.b">b</a> : RealBall.t,
    <a href="#fld-sl2_ball.c">c</a> : RealBall.t,
    <a href="#fld-sl2_ball.d">d</a> : RealBall.t
  }
  type <a href="#type-su11_ball">su11_ball</a> = {
    <a href="#fld-su11_ball.alpha">alpha</a> : ComplexBall.t,
    <a href="#fld-su11_ball.beta">beta</a> : ComplexBall.t
  }
  type <a href="#type-side_pairing">side_pairing</a> = {
    <a href="#fld-side_pairing.index">index</a> : int,
    <a href="#fld-side_pairing.quat">quat</a> : QuatAlg.elt_q,
    <a href="#fld-side_pairing.matrix">matrix</a> : sl2_ball,
    <a href="#fld-side_pairing.su11">su11</a> : su11_ball,
    <a href="#fld-side_pairing.startdisc">startDisc</a> : ComplexBall.t,
    <a href="#fld-side_pairing.enddisc">endDisc</a> : ComplexBall.t,
    <a href="#fld-side_pairing.starth">startH</a> : ComplexBall.t,
    <a href="#fld-side_pairing.endh">endH</a> : ComplexBall.t,
    <a href="#fld-side_pairing.pairedindex">pairedIndex</a> : int,
    <a href="#fld-side_pairing.isordertwo">isOrderTwo</a> : bool
  }
  type <a href="#type-vertex_cycle">vertex_cycle</a> = {
    <a href="#fld-vertex_cycle.vertices">vertices</a> : int list,
    <a href="#fld-vertex_cycle.anglesum">angleSum</a> : RealBall.t,
    <a href="#fld-vertex_cycle.ellipticorder">ellipticOrder</a> : int,
    <a href="#fld-vertex_cycle.relator">relator</a> : int vector
  }
  type <a href="#type-signature_data">signature_data</a> = {
    <a href="#fld-signature_data.genus">genus</a> : int,
    <a href="#fld-signature_data.e2">e2</a> : int,
    <a href="#fld-signature_data.e3">e3</a> : int,
    <a href="#fld-signature_data.ellipticorders">ellipticOrders</a> : int list,
    <a href="#fld-signature_data.areaoverpi">areaOverPi</a> : Rational.t,
    <a href="#fld-signature_data.areaball">areaBall</a> : RealBall.t
  }
  type <a href="#type-fundamental_domain">fundamental_domain</a> = {
    <a href="#fld-fundamental_domain.curve">curve</a> : t,
    <a href="#fld-fundamental_domain.prec">prec</a> : int,
    <a href="#fld-fundamental_domain.basepoint">basepoint</a> : ComplexBall.t,
    <a href="#fld-fundamental_domain.verticesdisc">verticesDisc</a> : ComplexBall.t vector,
    <a href="#fld-fundamental_domain.verticesh">verticesH</a> : ComplexBall.t vector,
    <a href="#fld-fundamental_domain.sides">sides</a> : side_pairing vector,
    <a href="#fld-fundamental_domain.angles">angles</a> : RealBall.t vector,
    <a href="#fld-fundamental_domain.vertexcycles">vertexCycles</a> : vertex_cycle list,
    <a href="#fld-fundamental_domain.gaussbonnetarea">gaussBonnetArea</a> : RealBall.t,
    <a href="#fld-fundamental_domain.expectedarea">expectedArea</a> : RealBall.t,
    <a href="#fld-fundamental_domain.areacertified">areaCertified</a> : bool,
    <a href="#fld-fundamental_domain.presentation">presentation</a> : FpGroup.t
  }
  val <a href="#val-init">init</a> : QuatAlg.quat_q * QuatAlg.order_q -&gt; t
  val <a href="#val-fromdisclevel">fromDiscLevel</a> : IntInf.int * IntInf.int -&gt; t
  val <a href="#val-algebra">algebra</a> : t -&gt; QuatAlg.quat_q
  val <a href="#val-order">order</a> : t -&gt; QuatAlg.order_q
  val <a href="#val-discriminant">discriminant</a> : t -&gt; IntInf.int
  val <a href="#val-level">level</a> : t -&gt; IntInf.int
  val <a href="#val-eichlerareaoverpi">eichlerAreaOverPi</a> : t -&gt; Rational.t
  val <a href="#val-eichlerarea">eichlerArea</a> : int * t -&gt; RealBall.t
  val <a href="#val-ellipticcounts">ellipticCounts</a> : t -&gt; {<a href="#fld-ellipticcounts.e2">e2</a> : int, <a href="#fld-ellipticcounts.e3">e3</a> : int}
  val <a href="#val-genus">genus</a> : t -&gt; int
  val <a href="#val-curvesignature">curveSignature</a> : int * t -&gt; signature_data
  val <a href="#val-embedsl2">embedSL2</a> : int * t * QuatAlg.elt_q -&gt; sl2_ball
  val <a href="#val-acth">actH</a> : int * sl2_ball * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-tounitdisc">toUnitDisc</a> : int * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-fromunitdisc">fromUnitDisc</a> : int * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-fundamentaldomain">fundamentalDomain</a> : int * t -&gt; fundamental_domain
  val <a href="#val-reducepoint">reducePoint</a> : fundamental_domain * ComplexBall.t -&gt; {
    <a href="#fld-reducepoint.reduced">reduced</a> : ComplexBall.t,
    <a href="#fld-reducepoint.element">element</a> : QuatAlg.elt_q,
    <a href="#fld-reducepoint.word">word</a> : int vector
  }
  val <a href="#val-presentation">presentation</a> : fundamental_domain -&gt; FpGroup.t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Handle for Shimura curve `X_0^D(N) = Gamma_0^D(N) \ H` attached to indefinite Eichler order `O_{D,N}`.

### <a name="type-sl2_ball"></a>`sl2_ball`

```sml
type sl2_ball = {
  a : RealBall.t,
  b : RealBall.t,
  c : RealBall.t,
  d : RealBall.t
}
```

Certified `2`\-by-`2` matrix `[[a, b], [c, d]]` in `SL_2(R)` over [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sl2_ball.a"></a>`a` | `RealBall.t` |  |
| <a name="fld-sl2_ball.b"></a>`b` | `RealBall.t` |  |
| <a name="fld-sl2_ball.c"></a>`c` | `RealBall.t` |  |
| <a name="fld-sl2_ball.d"></a>`d` | `RealBall.t` |  |

### <a name="type-su11_ball"></a>`su11_ball`

```sml
type su11_ball = {
  alpha : ComplexBall.t,
  beta : ComplexBall.t
}
```

Certified matrix `[[alpha, beta], [conj beta, conj alpha]]` in `SU(1, 1)` over [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-su11_ball.alpha"></a>`alpha` | `ComplexBall.t` |  |
| <a name="fld-su11_ball.beta"></a>`beta` | `ComplexBall.t` |  |

### <a name="type-side_pairing"></a>`side_pairing`

```sml
type side_pairing = {
  index : int,
  quat : QuatAlg.elt_q,
  matrix : sl2_ball,
  su11 : su11_ball,
  startDisc : ComplexBall.t,
  endDisc : ComplexBall.t,
  startH : ComplexBall.t,
  endH : ComplexBall.t,
  pairedIndex : int,
  isOrderTwo : bool
}
```

One geodesic boundary side of a normalized Dirichlet fundamental domain with side-pairing element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-side_pairing.index"></a>`index` | `int` | 0-based counterclockwise side index. |
| <a name="fld-side_pairing.quat"></a>`quat` | `QuatAlg.elt_q` | Exact norm-1 quaternion `gamma in O^1` pairing this side. |
| <a name="fld-side_pairing.matrix"></a>`matrix` | `sl2_ball` | Certified `SL_2(R)` image of `quat`. |
| <a name="fld-side_pairing.su11"></a>`su11` | `su11_ball` | Certified `SU(1, 1)` image acting on the unit disc `D`. |
| <a name="fld-side_pairing.startdisc"></a>`startDisc` | `ComplexBall.t` | Starting vertex of the side in the Poincare unit disc `D`. |
| <a name="fld-side_pairing.enddisc"></a>`endDisc` | `ComplexBall.t` | Ending vertex of the side in `D`. |
| <a name="fld-side_pairing.starth"></a>`startH` | `ComplexBall.t` | Starting vertex mapped to the upper half-plane `H`. |
| <a name="fld-side_pairing.endh"></a>`endH` | `ComplexBall.t` | Ending vertex mapped to `H`. |
| <a name="fld-side_pairing.pairedindex"></a>`pairedIndex` | `int` | Side index paired by `quat^-1` (equals `index` for order-2 involutions). |
| <a name="fld-side_pairing.isordertwo"></a>`isOrderTwo` | `bool` | `true` when `quat^2 = -1` (an elliptic order-2 side involution). |

### <a name="type-vertex_cycle"></a>`vertex_cycle`

```sml
type vertex_cycle = {
  vertices : int list,
  angleSum : RealBall.t,
  ellipticOrder : int,
  relator : int vector
}
```

One Poincare polygon vertex cycle yielding a defining relator `W^m = 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vertex_cycle.vertices"></a>`vertices` | `int list` | 0-based vertex indices visited around the cycle. |
| <a name="fld-vertex_cycle.anglesum"></a>`angleSum` | `RealBall.t` | Certified sum of interior hyperbolic angles along the cycle. |
| <a name="fld-vertex_cycle.ellipticorder"></a>`ellipticOrder` | `int` | Order `m in {1, 2, 3}` satisfying `angleSum = 2*pi / m`. |
| <a name="fld-vertex_cycle.relator"></a>`relator` | `int vector` | Signed generator word `W^m` for `FpGroup.fromRelators`. |

### <a name="type-signature_data"></a>`signature_data`

```sml
type signature_data = {
  genus : int,
  e2 : int,
  e3 : int,
  ellipticOrders : int list,
  areaOverPi : Rational.t,
  areaBall : RealBall.t
}
```

Topological and hyperbolic signature `(g; e_1, ..., e_r)` of `Gamma_0^D(N)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signature_data.genus"></a>`genus` | `int` | Exact genus `g(X_0^D(N))`. |
| <a name="fld-signature_data.e2"></a>`e2` | `int` | Number of elliptic cycles of order 2. |
| <a name="fld-signature_data.e3"></a>`e3` | `int` | Number of elliptic cycles of order 3. |
| <a name="fld-signature_data.ellipticorders"></a>`ellipticOrders` | `int list` | Sorted list of `e2` twos followed by `e3` threes. |
| <a name="fld-signature_data.areaoverpi"></a>`areaOverPi` | `Rational.t` | Exact Eichler area divided by `pi`. |
| <a name="fld-signature_data.areaball"></a>`areaBall` | `RealBall.t` | Certified `RealBall.t` enclosure of `Area(Gamma \ H)`. |

### <a name="type-fundamental_domain"></a>`fundamental_domain`

```sml
type fundamental_domain = {
  curve : t,
  prec : int,
  basepoint : ComplexBall.t,
  verticesDisc : ComplexBall.t vector,
  verticesH : ComplexBall.t vector,
  sides : side_pairing vector,
  angles : RealBall.t vector,
  vertexCycles : vertex_cycle list,
  gaussBonnetArea : RealBall.t,
  expectedArea : RealBall.t,
  areaCertified : bool,
  presentation : FpGroup.t
}
```

Normalized Dirichlet fundamental domain in `D` and `H` with Poincare finite presentation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fundamental_domain.curve"></a>`curve` | `t` | Underlying Shimura curve handle. |
| <a name="fld-fundamental_domain.prec"></a>`prec` | `int` | Working `RealBall` precision in bits. |
| <a name="fld-fundamental_domain.basepoint"></a>`basepoint` | `ComplexBall.t` | Basepoint `p_0 in H` mapped to `0 in D`. |
| <a name="fld-fundamental_domain.verticesdisc"></a>`verticesDisc` | `ComplexBall.t vector` | Counterclockwise vertices in the Poincare unit disc `D`. |
| <a name="fld-fundamental_domain.verticesh"></a>`verticesH` | `ComplexBall.t vector` | Counterclockwise vertices in the upper half-plane `H`. |
| <a name="fld-fundamental_domain.sides"></a>`sides` | `side_pairing vector` | Geodesic sides with exact quaternion side-pairings. |
| <a name="fld-fundamental_domain.angles"></a>`angles` | `RealBall.t vector` | Interior hyperbolic angles at each vertex. |
| <a name="fld-fundamental_domain.vertexcycles"></a>`vertexCycles` | `vertex_cycle list` | Complete partition of vertices into Poincare cycles. |
| <a name="fld-fundamental_domain.gaussbonnetarea"></a>`gaussBonnetArea` | `RealBall.t` | Certified Gauss-Bonnet area `(k - 2)*pi - sum angles`. |
| <a name="fld-fundamental_domain.expectedarea"></a>`expectedArea` | `RealBall.t` | Certified Eichler hyperbolic area `Area(Gamma \ H)`. |
| <a name="fld-fundamental_domain.areacertified"></a>`areaCertified` | `bool` | `true` when `gaussBonnetArea` certifies exact equality with `expectedArea`. |
| <a name="fld-fundamental_domain.presentation"></a>`presentation` | `FpGroup.t` | Finite presentation `<g_1, ..., g_m \| R>` of `Gamma / {+/- 1}`. |

## Construction and exact arithmetic invariants

### <a name="val-init"></a>`init`

```sml
val init : QuatAlg.quat_q * QuatAlg.order_q -> t
```

`init (alg, ord)` constructs the Shimura curve handle for indefinite rational quaternion algebra `alg` and Eichler order `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if `alg` is definite, split (`D = 1`), or `ord` is not an Eichler order in `alg`.

**Equivalents** Magma V2.30 H143 `FuchsianGroup(O)`.

### <a name="val-fromdisclevel"></a>`fromDiscLevel`

```sml
val fromDiscLevel : IntInf.int * IntInf.int -> t
```

`fromDiscLevel (disc, level)` builds `X_0^D(N)` for indefinite squarefree discriminant `disc > 1` (even prime count) and coprime `level >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `disc <= 1`, not squarefree with an even number of primes, `level < 1`, or `gcd (disc, level) <> 1`.

**Equivalents** Magma V2.30 H143 `FuchsianGroup(QuaternionOrder(D, N))`.

### <a name="val-algebra"></a>`algebra`

```sml
val algebra : t -> QuatAlg.quat_q
```

`algebra sc` returns the ambient indefinite quaternion algebra `B_D`.

### <a name="val-order"></a>`order`

```sml
val order : t -> QuatAlg.order_q
```

`order sc` returns the Eichler order `O_{D,N}`.

**Equivalents** Magma V2.30 H143 `QuaternionOrder`.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : t -> IntInf.int
```

`discriminant sc` returns the quaternion algebra reduced discriminant `D`.

### <a name="val-level"></a>`level`

```sml
val level : t -> IntInf.int
```

`level sc` returns the Eichler order level `N`.

### <a name="val-eichlerareaoverpi"></a>`eichlerAreaOverPi`

```sml
val eichlerAreaOverPi : t -> Rational.t
```

`eichlerAreaOverPi sc` returns the exact rational multiple `Area(Gamma \ H) / pi = (1/3) * Phi(D) * Psi(N)`.

**Equivalents** Magma V2.30 H143 `ArithmeticVolume`.

### <a name="val-eichlerarea"></a>`eichlerArea`

```sml
val eichlerArea : int * t -> RealBall.t
```

`eichlerArea (prec, sc)` returns a certified [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) enclosure of `Area(Gamma \ H)` at `prec` bits.

**Equivalents** Magma V2.30 H143 `ArithmeticVolume`.

### <a name="val-ellipticcounts"></a>`ellipticCounts`

```sml
val ellipticCounts : t -> {e2 : int, e3 : int}
```

`ellipticCounts sc` computes the exact numbers `(e2, e3)` of elliptic cycles of orders 2 and 3 via optimal embeddings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticcounts.e2"></a>`e2` | `int` |  |
| <a name="fld-ellipticcounts.e3"></a>`e3` | `int` |  |

### <a name="val-genus"></a>`genus`

```sml
val genus : t -> int
```

`genus sc` computes the exact genus `g(X_0^D(N)) = 1 + Area/(4*pi) - e2/4 - e3/3`.

**Equivalents** Magma V2.30 H143 `Genus`.

### <a name="val-curvesignature"></a>`curveSignature`

```sml
val curveSignature : int * t -> signature_data
```

`curveSignature (prec, sc)` returns the complete Fuchsian signature `(g; e_1, ..., e_r)` and hyperbolic area at `prec` bits.

**Equivalents** Magma V2.30 H143 `Signature`.

## Certified hyperbolic embeddings, Voight fundamental domains, and presentations

### <a name="val-embedsl2"></a>`embedSL2`

```sml
val embedSL2 : int * t * QuatAlg.elt_q -> sl2_ball
```

`embedSL2 (prec, sc, q)` embeds quaternion `q in B_D` into `M_2(R)` (in `SL_2(R)` when `nrd(q) = 1`) at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 16`.

### <a name="val-acth"></a>`actH`

```sml
val actH : int * sl2_ball * ComplexBall.t -> ComplexBall.t
```

`actH (prec, m, z)` evaluates the Mobius action `(a*z + b) / (c*z + d)` in the upper half-plane `H`.

### <a name="val-tounitdisc"></a>`toUnitDisc`

```sml
val toUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`toUnitDisc (prec, p0, z)` applies the Cayley transform `(z - p0) / (z - conj p0)` sending `p0 in H` to `0 in D`.

### <a name="val-fromunitdisc"></a>`fromUnitDisc`

```sml
val fromUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`fromUnitDisc (prec, p0, w)` applies the inverse Cayley transform sending `w in D` back to `H`.

### <a name="val-fundamentaldomain"></a>`fundamentalDomain`

```sml
val fundamentalDomain : int * t -> fundamental_domain
```

`fundamentalDomain (prec, sc)` computes Voight's normalized Dirichlet fundamental domain, side-pairings, and [`FpGroup.t`](../../group/sig/FP_GROUP.md#type-t) presentation at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 32` or `Budget` if domain closure fails within bounds.

**Equivalents** Magma V2.30 H143 `FundamentalDomain`, `SidePairing`, `Group`.

### <a name="val-reducepoint"></a>`reducePoint`

```sml
val reducePoint : fundamental_domain * ComplexBall.t -> {
  reduced : ComplexBall.t,
  element : QuatAlg.elt_q,
  word : int vector
}
```

`reducePoint (fd, z)` reduces `z in H` into fundamental domain `fd` via Ford reduction, returning the reduced point, quaternion, and side-pairing word.

**Equivalents** Magma V2.30 H143 `ReduceToFundamentalDomain`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reducepoint.reduced"></a>`reduced` | `ComplexBall.t` |  |
| <a name="fld-reducepoint.element"></a>`element` | `QuatAlg.elt_q` |  |
| <a name="fld-reducepoint.word"></a>`word` | `int vector` |  |

### <a name="val-presentation"></a>`presentation`

```sml
val presentation : fundamental_domain -> FpGroup.t
```

`presentation fd` extracts the certified finite presentation [`FpGroup.t`](../../group/sig/FP_GROUP.md#type-t) of `Gamma_0^D(N) / {+/- 1}` from `fd`.

**Equivalents** Magma V2.30 H143 `Group`.

---

<sub>Generated by runedoc from lib/math/curve/shimura\_curve\_sig.sml; do not edit.</sub>
