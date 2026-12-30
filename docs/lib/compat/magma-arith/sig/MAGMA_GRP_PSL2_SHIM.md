# signature MAGMA_GRP_PSL2_SHIM

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_PSL2_SHIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_PSL2_SHIM
structure MagmaGrpPSL2Shim :> MAGMA_GRP_PSL2_SHIM where type shimura = ShimuraCurve.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpPSL2Shim`](../str/MagmaGrpPSL2Shim.md) | Magma V2.30 typed Arithmetic Fuchsian Groups and Shimura Curves compatibility facade (`H143`). | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |

Magma V2.30 Arithmetic Fuchsian Groups and Shimura Curves compatibility facade (`H143`).

**Equivalents** Magma V2.30 `H143` ([`FuchsianGroup`](#val-fuchsiangroup), [`ShimuraCurve`](#val-shimuracurve),
[`ArithmeticVolume`](#val-arithmeticvolume), [`Genus`](#val-genus), [`Signature`](#val-signature), [`FundamentalDomain`](#val-fundamentaldomain),
`SidePairing`, [`Group`](#val-group), [`ReduceToFundamentalDomain`](#val-reducetofundamentaldomain), [`QuaternionOrder`](#val-quaternionorder)).

## Interface

<pre>
signature MAGMA_GRP_PSL2_SHIM =
sig
  type <a href="#type-shimura">shimura</a>
  type <a href="#type-sl2_ball">sl2_ball</a> = ShimuraCurve.sl2_ball
  type <a href="#type-su11_ball">su11_ball</a> = ShimuraCurve.su11_ball
  type <a href="#type-side_pairing">side_pairing</a> = ShimuraCurve.side_pairing
  type <a href="#type-vertex_cycle">vertex_cycle</a> = ShimuraCurve.vertex_cycle
  type <a href="#type-signature_data">signature_data</a> = ShimuraCurve.signature_data
  type <a href="#type-fundamental_domain">fundamental_domain</a> = ShimuraCurve.fundamental_domain
  val <a href="#val-fuchsiangroup">FuchsianGroup</a> : QuatAlg.quat_q * QuatAlg.order_q -&gt; shimura
  val <a href="#val-shimuracurve">ShimuraCurve</a> : IntInf.int * IntInf.int -&gt; shimura
  val <a href="#val-quaternionalgebra">QuaternionAlgebra</a> : shimura -&gt; QuatAlg.quat_q
  val <a href="#val-quaternionorder">QuaternionOrder</a> : shimura -&gt; QuatAlg.order_q
  val <a href="#val-discriminant">Discriminant</a> : shimura -&gt; IntInf.int
  val <a href="#val-level">Level</a> : shimura -&gt; IntInf.int
  val <a href="#val-arithmeticvolumeoverpi">ArithmeticVolumeOverPi</a> : shimura -&gt; Rational.t
  val <a href="#val-arithmeticvolume">ArithmeticVolume</a> : int * shimura -&gt; RealBall.t
  val <a href="#val-ellipticcounts">EllipticCounts</a> : shimura -&gt; {<a href="#fld-ellipticcounts.e2">e2</a> : int, <a href="#fld-ellipticcounts.e3">e3</a> : int}
  val <a href="#val-genus">Genus</a> : shimura -&gt; int
  val <a href="#val-signature">Signature</a> : int * shimura -&gt; signature_data
  val <a href="#val-embedsl2">EmbedSL2</a> : int * shimura * QuatAlg.elt_q -&gt; sl2_ball
  val <a href="#val-actupperhalfplane">ActUpperHalfPlane</a> : int * sl2_ball * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-tounitdisc">ToUnitDisc</a> : int * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-fromunitdisc">FromUnitDisc</a> : int * ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-fundamentaldomain">FundamentalDomain</a> : int * shimura -&gt; fundamental_domain
  val <a href="#val-reducetofundamentaldomain">ReduceToFundamentalDomain</a> : fundamental_domain * ComplexBall.t -&gt; {
    <a href="#fld-reducetofundamentaldomain.reduced">reduced</a> : ComplexBall.t,
    <a href="#fld-reducetofundamentaldomain.element">element</a> : QuatAlg.elt_q,
    <a href="#fld-reducetofundamentaldomain.word">word</a> : int vector
  }
  val <a href="#val-group">Group</a> : fundamental_domain -&gt; FpGroup.t
end
</pre>

### <a name="type-shimura"></a>`shimura`

```sml
type shimura
```

Shimura curve / arithmetic Fuchsian group handle ([`ShimuraCurve.t`](../../../math/curve/sig/SHIMURA_CURVE.md#type-t), refined via `where type`).

### <a name="type-sl2_ball"></a>`sl2_ball`

```sml
type sl2_ball = ShimuraCurve.sl2_ball
```

Certified `SL_2(R)` matrix over [`RealBall.t`](../../../math/realinf/sig/REAL_BALL.md#type-t) ([`ShimuraCurve.sl2_ball`](../../../math/curve/sig/SHIMURA_CURVE.md#type-sl2_ball)).

### <a name="type-su11_ball"></a>`su11_ball`

```sml
type su11_ball = ShimuraCurve.su11_ball
```

Certified `SU(1, 1)` matrix over [`ComplexBall.t`](../../../math/realinf/sig/COMPLEX_BALL.md#type-t) ([`ShimuraCurve.su11_ball`](../../../math/curve/sig/SHIMURA_CURVE.md#type-su11_ball)).

### <a name="type-side_pairing"></a>`side_pairing`

```sml
type side_pairing = ShimuraCurve.side_pairing
```

Fundamental-domain side pairing ([`ShimuraCurve.side_pairing`](../../../math/curve/sig/SHIMURA_CURVE.md#type-side_pairing)).

### <a name="type-vertex_cycle"></a>`vertex_cycle`

```sml
type vertex_cycle = ShimuraCurve.vertex_cycle
```

Poincare polygon vertex cycle ([`ShimuraCurve.vertex_cycle`](../../../math/curve/sig/SHIMURA_CURVE.md#type-vertex_cycle)).

### <a name="type-signature_data"></a>`signature_data`

```sml
type signature_data = ShimuraCurve.signature_data
```

Fuchsian signature `(g; e_1, ..., e_r)` and volume ([`ShimuraCurve.signature_data`](../../../math/curve/sig/SHIMURA_CURVE.md#type-signature_data)).

### <a name="type-fundamental_domain"></a>`fundamental_domain`

```sml
type fundamental_domain = ShimuraCurve.fundamental_domain
```

Normalized Voight Dirichlet fundamental domain ([`ShimuraCurve.fundamental_domain`](../../../math/curve/sig/SHIMURA_CURVE.md#type-fundamental_domain)).

### <a name="val-fuchsiangroup"></a>`FuchsianGroup`

```sml
val FuchsianGroup : QuatAlg.quat_q * QuatAlg.order_q -> shimura
```

`FuchsianGroup (alg, ord)` constructs the Shimura curve handle from indefinite `(alg, ord)`.

### <a name="val-shimuracurve"></a>`ShimuraCurve`

```sml
val ShimuraCurve : IntInf.int * IntInf.int -> shimura
```

`ShimuraCurve (disc, level)` builds `X_0^D(N)` from indefinite discriminant `disc` and level `level`.

### <a name="val-quaternionalgebra"></a>`QuaternionAlgebra`

```sml
val QuaternionAlgebra : shimura -> QuatAlg.quat_q
```

`QuaternionAlgebra sc` returns the ambient indefinite quaternion algebra `B_D`.

### <a name="val-quaternionorder"></a>`QuaternionOrder`

```sml
val QuaternionOrder : shimura -> QuatAlg.order_q
```

`QuaternionOrder sc` returns the Eichler order `O_{D,N}`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : shimura -> IntInf.int
```

`Discriminant sc` returns the quaternion discriminant `D`.

### <a name="val-level"></a>`Level`

```sml
val Level : shimura -> IntInf.int
```

`Level sc` returns the Eichler level `N`.

### <a name="val-arithmeticvolumeoverpi"></a>`ArithmeticVolumeOverPi`

```sml
val ArithmeticVolumeOverPi : shimura -> Rational.t
```

`ArithmeticVolumeOverPi sc` returns exact `Area(Gamma \ H) / pi`.

### <a name="val-arithmeticvolume"></a>`ArithmeticVolume`

```sml
val ArithmeticVolume : int * shimura -> RealBall.t
```

`ArithmeticVolume (prec, sc)` returns a certified [`RealBall.t`](../../../math/realinf/sig/REAL_BALL.md#type-t) enclosure of `Area(Gamma \ H)`.

### <a name="val-ellipticcounts"></a>`EllipticCounts`

```sml
val EllipticCounts : shimura -> {e2 : int, e3 : int}
```

`EllipticCounts sc` returns `{e2, e3}` counting elliptic cycles of orders 2 and 3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticcounts.e2"></a>`e2` | `int` |  |
| <a name="fld-ellipticcounts.e3"></a>`e3` | `int` |  |

### <a name="val-genus"></a>`Genus`

```sml
val Genus : shimura -> int
```

`Genus sc` computes the exact genus `g(X_0^D(N))`.

### <a name="val-signature"></a>`Signature`

```sml
val Signature : int * shimura -> signature_data
```

`Signature (prec, sc)` computes the Fuchsian signature and hyperbolic volume at `prec` bits.

### <a name="val-embedsl2"></a>`EmbedSL2`

```sml
val EmbedSL2 : int * shimura * QuatAlg.elt_q -> sl2_ball
```

`EmbedSL2 (prec, sc, q)` embeds quaternion `q` into `M_2(R)` at `prec` bits.

### <a name="val-actupperhalfplane"></a>`ActUpperHalfPlane`

```sml
val ActUpperHalfPlane : int * sl2_ball * ComplexBall.t -> ComplexBall.t
```

`ActUpperHalfPlane (prec, m, z)` applies Mobius action `(a*z + b)/(c*z + d)` in `H`.

### <a name="val-tounitdisc"></a>`ToUnitDisc`

```sml
val ToUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`ToUnitDisc (prec, p0, z)` applies the Cayley transform sending `p0 in H` to `0 in D`.

### <a name="val-fromunitdisc"></a>`FromUnitDisc`

```sml
val FromUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`FromUnitDisc (prec, p0, w)` applies the inverse Cayley transform from `D` to `H`.

### <a name="val-fundamentaldomain"></a>`FundamentalDomain`

```sml
val FundamentalDomain : int * shimura -> fundamental_domain
```

`FundamentalDomain (prec, sc)` computes Voight's Dirichlet fundamental domain and presentation.

### <a name="val-reducetofundamentaldomain"></a>`ReduceToFundamentalDomain`

```sml
val ReduceToFundamentalDomain : fundamental_domain * ComplexBall.t -> {
  reduced : ComplexBall.t,
  element : QuatAlg.elt_q,
  word : int vector
}
```

`ReduceToFundamentalDomain (fd, z)` reduces `z in H` into `fd` via Ford reduction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reducetofundamentaldomain.reduced"></a>`reduced` | `ComplexBall.t` |  |
| <a name="fld-reducetofundamentaldomain.element"></a>`element` | `QuatAlg.elt_q` |  |
| <a name="fld-reducetofundamentaldomain.word"></a>`word` | `int vector` |  |

### <a name="val-group"></a>`Group`

```sml
val Group : fundamental_domain -> FpGroup.t
```

`Group fd` extracts the certified finite presentation [`FpGroup.t`](../../../math/group/sig/FP_GROUP.md#type-t) from `fd`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml; do not edit.</sub>
