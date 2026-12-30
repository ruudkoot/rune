# signature JAC_HYP

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **JAC_HYP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/jac\_hyp\_sig.sml](../../../../../lib/math/curve/jac_hyp_sig.sml) |

## Synopsis

```sml
signature JAC_HYP
structure JacHyp :> JAC_HYP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JacHyp`](../str/JacHyp.md) |  | [lib/math/curve/jac\_hyp.sml](../../../../../lib/math/curve/jac_hyp.sml) |

Hyperelliptic Jacobians, Cantor arithmetic, Igusa-Clebsch and Shioda
invariants, Stoll's 2-Selmer group, Chabauty0 and Chabauty-Coleman p-adic
rational-point certification, Kummer surfaces, and Richelot (2,2)-isogenies
(Magma V2.30 H137).

**Equivalents** Magma V2.30 H137 `Jacobian`, `elt<J | u, v>`, `Order`,
[`AbelianGroup`](../../algebra/str/AbelianGroup.md), `IgusaClebschInvariants`, `IgusaInvariants`,
`ShiodaInvariants`, `TwoSelmerGroup`, `TorsionSubgroup`, `Chabauty0`,
`Chabauty`, `KummerSurface`, `HeightConstant`, `CanonicalHeight`,
`RichelotIsogenousSurfaces`.

## Contents

[Types](#types) &middot;
[Cantor arithmetic over any \`FieldCtx\`](#cantor-arithmetic-over-any-fieldctx) &middot;
[Finite-field Jacobian order and group structure](#finite-field-jacobian-order-and-group-structure) &middot;
[Invariants: Igusa-Clebsch, Igusa, and Shioda](#invariants-igusa-clebsch-igusa-and-shioda) &middot;
[Stoll's 2-Selmer group, torsion, Chabauty0, and Chabauty-Coleman](#stolls-2-selmer-group-torsion-chabauty0-and-chabauty-coleman) &middot;
[Kummer surface, canonical heights, and Richelot (2,2)-isogenies](#kummer-surface-canonical-heights-and-richelot-22-isogenies)

## Interface

<pre>
signature JAC_HYP =
sig
  type 'a <a href="#type-divisor">divisor</a>
  type <a href="#type-igusa_clebsch">igusa_clebsch</a> = {
    <a href="#fld-igusa_clebsch.i2">i2</a> : Rational.t,
    <a href="#fld-igusa_clebsch.i4">i4</a> : Rational.t,
    <a href="#fld-igusa_clebsch.i6">i6</a> : Rational.t,
    <a href="#fld-igusa_clebsch.i10">i10</a> : Rational.t
  }
  type <a href="#type-shioda_invs">shioda_invs</a> = {
    <a href="#fld-shioda_invs.j2">j2</a> : Rational.t,
    <a href="#fld-shioda_invs.j3">j3</a> : Rational.t,
    <a href="#fld-shioda_invs.j4">j4</a> : Rational.t,
    <a href="#fld-shioda_invs.j5">j5</a> : Rational.t,
    <a href="#fld-shioda_invs.j6">j6</a> : Rational.t,
    <a href="#fld-shioda_invs.j7">j7</a> : Rational.t,
    <a href="#fld-shioda_invs.j8">j8</a> : Rational.t,
    <a href="#fld-shioda_invs.j9">j9</a> : Rational.t,
    <a href="#fld-shioda_invs.j10">j10</a> : Rational.t
  }
  type <a href="#type-group_ff_result">group_ff_result</a> = {
    <a href="#fld-group_ff_result.order">order</a> : IntInf.int,
    <a href="#fld-group_ff_result.lpoly">lPoly</a> : IntPoly.t,
    <a href="#fld-group_ff_result.group">group</a> : AbelianGroup.t,
    <a href="#fld-group_ff_result.gens">gens</a> : FiniteField.elt divisor list
  }
  type <a href="#type-two_selmer_result">two_selmer_result</a> = {
    <a href="#fld-two_selmer_result.selmer2dim">selmer2Dim</a> : int,
    <a href="#fld-two_selmer_result.twotorsiondim">twoTorsionDim</a> : int,
    <a href="#fld-two_selmer_result.rankupper">rankUpper</a> : int,
    <a href="#fld-two_selmer_result.componentdegrees">componentDegrees</a> : int list,
    <a href="#fld-two_selmer_result.badprimes">badPrimes</a> : IntInf.int list,
    <a href="#fld-two_selmer_result.localdims">localDims</a> : (IntInf.int option * int) list,
    <a href="#fld-two_selmer_result.selmerbasis">selmerBasis</a> : Rational.t PolyCtx.poly list
  }
  type <a href="#type-torsion_result">torsion_result</a> = {
    <a href="#fld-torsion_result.order">order</a> : int,
    <a href="#fld-torsion_result.group">group</a> : AbelianGroup.t,
    <a href="#fld-torsion_result.divisors">divisors</a> : Rational.t divisor list
  }
  type <a href="#type-chabauty_result">chabauty_result</a> = {
    <a href="#fld-chabauty_result.points">points</a> : Rational.t Hyperell.point list,
    <a href="#fld-chabauty_result.bound">bound</a> : int,
    <a href="#fld-chabauty_result.primeused">primeUsed</a> : IntInf.int option,
    <a href="#fld-chabauty_result.annihilatingdiff">annihilatingDiff</a> : (Padic.t * Padic.t) option,
    <a href="#fld-chabauty_result.disczerocounts">discZeroCounts</a> : (int * int) list,
    <a href="#fld-chabauty_result.proven">proven</a> : bool
  }
  type <a href="#type-kummer_point">kummer_point</a> = {
    <a href="#fld-kummer_point.k1">k1</a> : Rational.t,
    <a href="#fld-kummer_point.k2">k2</a> : Rational.t,
    <a href="#fld-kummer_point.k3">k3</a> : Rational.t,
    <a href="#fld-kummer_point.k4">k4</a> : Rational.t
  }
  type <a href="#type-kummer_surface">kummer_surface</a> = {
    <a href="#fld-kummer_surface.curve">curve</a> : Rational.t Hyperell.curve,
    <a href="#fld-kummer_surface.quartic">quartic</a> : Rational.t MPoly.mpoly,
    <a href="#fld-kummer_surface.heightdiffbound">heightDiffBound</a> : RealBall.t
  }
  type <a href="#type-richelot_result">richelot_result</a> = {
    <a href="#fld-richelot_result.domain">domain</a> : Rational.t Hyperell.curve,
    <a href="#fld-richelot_result.codomain">codomain</a> : Rational.t Hyperell.curve,
    <a href="#fld-richelot_result.dualquads">dualQuads</a> : RatPoly.t * RatPoly.t * RatPoly.t,
    <a href="#fld-richelot_result.delta">delta</a> : Rational.t,
    <a href="#fld-richelot_result.mapdivisor">mapDivisor</a> : Rational.t divisor -&gt; Rational.t divisor,
    <a href="#fld-richelot_result.dualmapdivisor">dualMapDivisor</a> : Rational.t divisor -&gt; Rational.t divisor
  }
  val <a href="#val-zero">zero</a> : 'a RingCtx.field_ctx -&gt; 'a divisor
  val <a href="#val-iszero">isZero</a> : 'a RingCtx.field_ctx -&gt; 'a divisor -&gt; bool
  val <a href="#val-mumfordu">mumfordU</a> : 'a divisor -&gt; 'a PolyCtx.poly
  val <a href="#val-mumfordv">mumfordV</a> : 'a divisor -&gt; 'a PolyCtx.poly
  val <a href="#val-frommumford">fromMumford</a> : 'a RingCtx.field_ctx -&gt; 'a Hyperell.curve * 'a PolyCtx.poly * 'a PolyCtx.poly -&gt; 'a divisor
  val <a href="#val-frompoint">fromPoint</a> : 'a RingCtx.field_ctx -&gt; 'a Hyperell.curve * 'a Hyperell.point -&gt; 'a divisor
  val <a href="#val-frompointpair">fromPointPair</a> : 'a RingCtx.field_ctx -&gt; 'a Hyperell.curve * 'a Hyperell.point * 'a Hyperell.point -&gt; 'a divisor
  val <a href="#val-equal">equal</a> : 'a RingCtx.field_ctx -&gt; 'a divisor * 'a divisor -&gt; bool
  val <a href="#val-neg">neg</a> : 'a RingCtx.field_ctx -&gt; 'a Hyperell.curve * 'a divisor -&gt; 'a divisor
  val <a href="#val-add">add</a> : 'a RingCtx.field_ctx -&gt; 'a Hyperell.curve * 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-sub">sub</a> : 'a RingCtx.field_ctx -&gt; 'a Hyperell.curve * 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-mul">mul</a> : 'a RingCtx.field_ctx -&gt; 'a Hyperell.curve * 'a divisor * IntInf.int -&gt; 'a divisor
  val <a href="#val-orderff">orderFF</a> : FiniteField.field * FiniteField.elt Hyperell.curve -&gt; IntInf.int
  val <a href="#val-lpolyff">lPolyFF</a> : FiniteField.field * FiniteField.elt Hyperell.curve -&gt; IntPoly.t
  val <a href="#val-groupstructureff">groupStructureFF</a> : FiniteField.field * FiniteField.elt Hyperell.curve -&gt; group_ff_result
  val <a href="#val-igusaclebschinvariants">igusaClebschInvariants</a> : Rational.t Hyperell.curve -&gt; igusa_clebsch
  val <a href="#val-igusainvariants">igusaInvariants</a> : Rational.t Hyperell.curve -&gt; Hyperell.igusa_invs
  val <a href="#val-absoluteigusainvariants">absoluteIgusaInvariants</a> : Rational.t Hyperell.curve -&gt; Rational.t * Rational.t * Rational.t
  val <a href="#val-shiodainvariants">shiodaInvariants</a> : Rational.t Hyperell.curve -&gt; shioda_invs
  val <a href="#val-twoselmergroup">twoSelmerGroup</a> : Rational.t Hyperell.curve -&gt; two_selmer_result
  val <a href="#val-torsionsubgroup">torsionSubgroup</a> : Rational.t Hyperell.curve -&gt; torsion_result
  val <a href="#val-chabauty0">chabauty0</a> : Rational.t Hyperell.curve -&gt; chabauty_result
  val <a href="#val-chabautycoleman">chabautyColeman</a> : Rational.t Hyperell.curve * Rational.t divisor * IntInf.int option * int option -&gt; chabauty_result
  val <a href="#val-kummersurface">kummerSurface</a> : int * Rational.t Hyperell.curve -&gt; kummer_surface
  val <a href="#val-tokummer">toKummer</a> : Rational.t Hyperell.curve * Rational.t divisor -&gt; kummer_point
  val <a href="#val-isonkummer">isOnKummer</a> : kummer_surface * kummer_point -&gt; bool
  val <a href="#val-kummerdouble">kummerDouble</a> : kummer_surface * kummer_point -&gt; kummer_point
  val <a href="#val-naiveheight">naiveHeight</a> : kummer_point -&gt; RealBall.t
  val <a href="#val-canonicalheight">canonicalHeight</a> : int * Rational.t Hyperell.curve * Rational.t divisor -&gt; RealBall.t
  val <a href="#val-richelotisogeny">richelotIsogeny</a> : Rational.t Hyperell.curve * (RatPoly.t * RatPoly.t * RatPoly.t) -&gt; richelot_result
end
</pre>

## Types

### <a name="type-divisor"></a>`divisor`

```sml
type 'a divisor
```

Mumford divisor class `(u(x), v(x))` in `Jac(C)(K)` over coefficient type `'a`.

### <a name="type-igusa_clebsch"></a>`igusa_clebsch`

```sml
type igusa_clebsch = {
  i2 : Rational.t,
  i4 : Rational.t,
  i6 : Rational.t,
  i10 : Rational.t
}
```

Igusa-Clebsch invariants `[I2, I4, I6, I10]` of a genus-2 hyperelliptic curve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-igusa_clebsch.i2"></a>`i2` | `Rational.t` |  |
| <a name="fld-igusa_clebsch.i4"></a>`i4` | `Rational.t` |  |
| <a name="fld-igusa_clebsch.i6"></a>`i6` | `Rational.t` |  |
| <a name="fld-igusa_clebsch.i10"></a>`i10` | `Rational.t` |  |

### <a name="type-shioda_invs"></a>`shioda_invs`

```sml
type shioda_invs = {
  j2 : Rational.t,
  j3 : Rational.t,
  j4 : Rational.t,
  j5 : Rational.t,
  j6 : Rational.t,
  j7 : Rational.t,
  j8 : Rational.t,
  j9 : Rational.t,
  j10 : Rational.t
}
```

Shioda invariants `[J2, J3, J4, J5, J6, J7, J8, J9, J10]` of a genus-3 hyperelliptic curve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shioda_invs.j2"></a>`j2` | `Rational.t` |  |
| <a name="fld-shioda_invs.j3"></a>`j3` | `Rational.t` |  |
| <a name="fld-shioda_invs.j4"></a>`j4` | `Rational.t` |  |
| <a name="fld-shioda_invs.j5"></a>`j5` | `Rational.t` |  |
| <a name="fld-shioda_invs.j6"></a>`j6` | `Rational.t` |  |
| <a name="fld-shioda_invs.j7"></a>`j7` | `Rational.t` |  |
| <a name="fld-shioda_invs.j8"></a>`j8` | `Rational.t` |  |
| <a name="fld-shioda_invs.j9"></a>`j9` | `Rational.t` |  |
| <a name="fld-shioda_invs.j10"></a>`j10` | `Rational.t` |  |

### <a name="type-group_ff_result"></a>`group_ff_result`

```sml
type group_ff_result = {
  order : IntInf.int,
  lPoly : IntPoly.t,
  group : AbelianGroup.t,
  gens : FiniteField.elt divisor list
}
```

Exact finite-field Jacobian order, Weil L-polynomial, abelian group, and generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-group_ff_result.order"></a>`order` | `IntInf.int` | Exact cardinality `#Jac(C)(F_q)`. |
| <a name="fld-group_ff_result.lpoly"></a>`lPoly` | `IntPoly.t` | Weil numerator polynomial `L(T) = sum c_i T^i`. |
| <a name="fld-group_ff_result.group"></a>`group` | `AbelianGroup.t` | Canonical finite abelian group structure. |
| <a name="fld-group_ff_result.gens"></a>`gens` | `FiniteField.elt divisor list` | Generating Mumford divisors matching `group`. |

### <a name="type-two_selmer_result"></a>`two_selmer_result`

```sml
type two_selmer_result = {
  selmer2Dim : int,
  twoTorsionDim : int,
  rankUpper : int,
  componentDegrees : int list,
  badPrimes : IntInf.int list,
  localDims : (IntInf.int option * int) list,
  selmerBasis : Rational.t PolyCtx.poly list
}
```

Output of Stoll's 2-Selmer group computation on `Jac(C) / Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-two_selmer_result.selmer2dim"></a>`selmer2Dim` | `int` | `F_2`\-dimension of `Sel^(2)(Jac(C) / Q)`. |
| <a name="fld-two_selmer_result.twotorsiondim"></a>`twoTorsionDim` | `int` | `F_2`\-dimension of `Jac(C)(Q)[2]`. |
| <a name="fld-two_selmer_result.rankupper"></a>`rankUpper` | `int` | Proven Mordell-Weil rank upper bound `selmer2Dim - twoTorsionDim`. |
| <a name="fld-two_selmer_result.componentdegrees"></a>`componentDegrees` | `int list` | Degrees of irreducible factors of `f(x)` over `Q`. |
| <a name="fld-two_selmer_result.badprimes"></a>`badPrimes` | `IntInf.int list` | Finite bad primes `S` dividing `2 * disc(f) * lead(f)`. |
| <a name="fld-two_selmer_result.localdims"></a>`localDims` | `(IntInf.int option * int) list` | Exact local image dimensions `dim delta_v(J(Q_v)/2)` at `oo` (`NONE`) and each bad prime. |
| <a name="fld-two_selmer_result.selmerbasis"></a>`selmerBasis` | `Rational.t PolyCtx.poly list` | Representative elements of `L = Q[x]/(f)` spanning `Sel^(2)`. |

### <a name="type-torsion_result"></a>`torsion_result`

```sml
type torsion_result = {
  order : int,
  group : AbelianGroup.t,
  divisors : Rational.t divisor list
}
```

Rational torsion subgroup `Jac(C)(Q)_tors` of a genus-2 Jacobian.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torsion_result.order"></a>`order` | `int` | Exact cardinality `\|Jac(C)(Q)_tors\|`. |
| <a name="fld-torsion_result.group"></a>`group` | `AbelianGroup.t` | Canonical finite abelian group structure. |
| <a name="fld-torsion_result.divisors"></a>`divisors` | `Rational.t divisor list` | All distinct torsion Mumford divisors in `Jac(C)(Q)`. |

### <a name="type-chabauty_result"></a>`chabauty_result`

```sml
type chabauty_result = {
  points : Rational.t Hyperell.point list,
  bound : int,
  primeUsed : IntInf.int option,
  annihilatingDiff : (Padic.t * Padic.t) option,
  discZeroCounts : (int * int) list,
  proven : bool
}
```

Output of Chabauty0 or rank-1 Chabauty-Coleman rational-point certification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chabauty_result.points"></a>`points` | `Rational.t Hyperell.point list` | Rational points found on `C(Q)` (complete when `proven = true`). |
| <a name="fld-chabauty_result.bound"></a>`bound` | `int` | Upper bound on `#C(Q)` certified by Strassmann / torsion pullbacks. |
| <a name="fld-chabauty_result.primeused"></a>`primeUsed` | `IntInf.int option` | Good prime `p` used for Coleman integration (`NONE` for [`chabauty0`](#val-chabauty0)). |
| <a name="fld-chabauty_result.annihilatingdiff"></a>`annihilatingDiff` | `(Padic.t * Padic.t) option` | Annihilating differential `(alpha + beta*x) dx / (2*y)` mod `p^N`. |
| <a name="fld-chabauty_result.disczerocounts"></a>`discZeroCounts` | `(int * int) list` | Per-disc `(discIdx, maxZeros)` counts from `SlopeRing.weierstrassDegree`. |
| <a name="fld-chabauty_result.proven"></a>`proven` | `bool` | `true` when `#points = bound` unconditionally certifies completeness of `C(Q)`. |

### <a name="type-kummer_point"></a>`kummer_point`

```sml
type kummer_point = {
  k1 : Rational.t,
  k2 : Rational.t,
  k3 : Rational.t,
  k4 : Rational.t
}
```

Projective point `(k1 : k2 : k3 : k4)` on the Kummer surface in `P^3`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kummer_point.k1"></a>`k1` | `Rational.t` |  |
| <a name="fld-kummer_point.k2"></a>`k2` | `Rational.t` |  |
| <a name="fld-kummer_point.k3"></a>`k3` | `Rational.t` |  |
| <a name="fld-kummer_point.k4"></a>`k4` | `Rational.t` |  |

### <a name="type-kummer_surface"></a>`kummer_surface`

```sml
type kummer_surface = {
  curve : Rational.t Hyperell.curve,
  quartic : Rational.t MPoly.mpoly,
  heightDiffBound : RealBall.t
}
```

Cassels-Flynn Kummer quartic surface model in `P^3` with height-difference bound.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kummer_surface.curve"></a>`curve` | `Rational.t Hyperell.curve` | Underlying genus-2 curve `y^2 = f(x)`. |
| <a name="fld-kummer_surface.quartic"></a>`quartic` | `Rational.t MPoly.mpoly` | Exact homogeneous quartic `K(k1, k2, k3, k4) = 0`. |
| <a name="fld-kummer_surface.heightdiffbound"></a>`heightDiffBound` | `RealBall.t` | Upper bound on `\|h_K(P) - h_hat(P)\|`. |

### <a name="type-richelot_result"></a>`richelot_result`

```sml
type richelot_result = {
  domain : Rational.t Hyperell.curve,
  codomain : Rational.t Hyperell.curve,
  dualQuads : RatPoly.t * RatPoly.t * RatPoly.t,
  delta : Rational.t,
  mapDivisor : Rational.t divisor -> Rational.t divisor,
  dualMapDivisor : Rational.t divisor -> Rational.t divisor
}
```

Explicit Richelot `(2, 2)`\-isogeny between genus-2 Jacobians with dual map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-richelot_result.domain"></a>`domain` | `Rational.t Hyperell.curve` | Domain genus-2 curve `y^2 = c * G1 * G2 * G3`. |
| <a name="fld-richelot_result.codomain"></a>`codomain` | `Rational.t Hyperell.curve` | Isogenous codomain curve `y^2 = c' * H1 * H2 * H3`. |
| <a name="fld-richelot_result.dualquads"></a>`dualQuads` | `RatPoly.t * RatPoly.t * RatPoly.t` | Dual quadratic splitting `(H1, H2, H3)`. |
| <a name="fld-richelot_result.delta"></a>`delta` | `Rational.t` | Splitting determinant `det(G1, G2, G3)`. |
| <a name="fld-richelot_result.mapdivisor"></a>`mapDivisor` | `Rational.t divisor -> Rational.t divisor` | Forward `(2, 2)`\-isogeny `phi : Jac(C) -> Jac(C')`. |
| <a name="fld-richelot_result.dualmapdivisor"></a>`dualMapDivisor` | `Rational.t divisor -> Rational.t divisor` | Dual `(2, 2)`\-isogeny `phi_hat : Jac(C') -> Jac(C)` with `phi_hat o phi = [2]`. |

## Cantor arithmetic over any \`FieldCtx\`

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a RingCtx.field_ctx -> 'a divisor
```

`zero ctx` returns the identity divisor `(1, 0)` in `Jac(C)`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a RingCtx.field_ctx -> 'a divisor -> bool
```

`isZero ctx d` returns `true` iff `d` is the identity divisor.

### <a name="val-mumfordu"></a>`mumfordU`

```sml
val mumfordU : 'a divisor -> 'a PolyCtx.poly
```

`mumfordU d` returns the monic Mumford polynomial `u(x)` of `d`.

### <a name="val-mumfordv"></a>`mumfordV`

```sml
val mumfordV : 'a divisor -> 'a PolyCtx.poly
```

`mumfordV d` returns the Mumford polynomial `v(x)` of `d` (`deg v < deg u`).

### <a name="val-frommumford"></a>`fromMumford`

```sml
val fromMumford : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a divisor
```

`fromMumford ctx (c, u, v)` validates `u | (v^2 + h*v - f)` and reduces `(u, v)` to a canonical divisor on `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `u` is zero or fails the Mumford divisibility condition.

**Equivalents** Magma V2.30 H137 `elt<J | u, v>`.

### <a name="val-frompoint"></a>`fromPoint`

```sml
val fromPoint : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a Hyperell.point -> 'a divisor
```

`fromPoint ctx (c, pt)` embeds point `pt` as `[pt - oo]` (or [`zero`](#val-zero) for `InfPlus`) in `Jac(C)`.

### <a name="val-frompointpair"></a>`fromPointPair`

```sml
val fromPointPair : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a Hyperell.point * 'a Hyperell.point -> 'a divisor
```

`fromPointPair ctx (c, p1, p2)` constructs the divisor class `[p1 - p2]` in `Jac(C)`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a RingCtx.field_ctx -> 'a divisor * 'a divisor -> bool
```

`equal ctx (d1, d2)` tests exact equality of two canonical Mumford divisors.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor -> 'a divisor
```

`neg ctx (c, d)` computes the additive inverse `-d = (u, (-h - v) mod u)` in `Jac(C)`.

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor * 'a divisor -> 'a divisor
```

`add ctx (c, d1, d2)` computes `d1 + d2` via Cantor's composition and reduction algorithm (all characteristics).

**Equivalents** Magma V2.30 H137 `+` on `JacHypElt`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor * 'a divisor -> 'a divisor
```

`sub ctx (c, d1, d2)` computes `d1 - d2` in `Jac(C)`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor * IntInf.int -> 'a divisor
```

`mul ctx (c, d, n)` computes `[n]d` for signed integer `n` by binary double-and-add.

## Finite-field Jacobian order and group structure

### <a name="val-orderff"></a>`orderFF`

```sml
val orderFF : FiniteField.field * FiniteField.elt Hyperell.curve -> IntInf.int
```

`orderFF (f, c)` computes the exact cardinality `#Jac(C)(F_q)` via Weil point-count / Frobenius L-polynomial.

**Equivalents** Magma V2.30 H137 `Order` on [`JacHyp`](../str/JacHyp.md).

### <a name="val-lpolyff"></a>`lPolyFF`

```sml
val lPolyFF : FiniteField.field * FiniteField.elt Hyperell.curve -> IntPoly.t
```

`lPolyFF (f, c)` computes the numerator `L(T)` of the zeta function `Z(C / F_q, T)`.

**Equivalents** Magma V2.30 H137 `LPolynomial`.

### <a name="val-groupstructureff"></a>`groupStructureFF`

```sml
val groupStructureFF : FiniteField.field * FiniteField.elt Hyperell.curve -> group_ff_result
```

`groupStructureFF (f, c)` computes the exact finite abelian group structure and generators of `Jac(C)(F_q)`.

**Equivalents** Magma V2.30 H137 [`AbelianGroup`](../../algebra/str/AbelianGroup.md) on [`JacHyp`](../str/JacHyp.md).

## Invariants: Igusa-Clebsch, Igusa, and Shioda

### <a name="val-igusaclebschinvariants"></a>`igusaClebschInvariants`

```sml
val igusaClebschInvariants : Rational.t Hyperell.curve -> igusa_clebsch
```

`igusaClebschInvariants c` computes the exact Igusa-Clebsch invariants `[I2, I4, I6, I10]` of genus-2 curve `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` does not have genus 2.

**Equivalents** Magma V2.30 H137 `IgusaClebschInvariants`.

### <a name="val-igusainvariants"></a>`igusaInvariants`

```sml
val igusaInvariants : Rational.t Hyperell.curve -> Hyperell.igusa_invs
```

`igusaInvariants c` computes the exact Igusa invariants `[J2, J4, J6, J8, J10]` of genus-2 curve `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` does not have genus 2.

**Equivalents** Magma V2.30 H137 `IgusaInvariants`.

### <a name="val-absoluteigusainvariants"></a>`absoluteIgusaInvariants`

```sml
val absoluteIgusaInvariants : Rational.t Hyperell.curve -> Rational.t * Rational.t * Rational.t
```

`absoluteIgusaInvariants c` returns `GL_2`\-invariant absolute ratios `(I2^5/I10, I2^3*I4/I10, I2^2*I6/I10)` for genus-2 `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if `c` is not smooth genus 2.

**Equivalents** Magma V2.30 H137 `AbsoluteInvariants`.

### <a name="val-shiodainvariants"></a>`shiodaInvariants`

```sml
val shiodaInvariants : Rational.t Hyperell.curve -> shioda_invs
```

`shiodaInvariants c` computes the nine exact Shioda transvectant invariants `J2..J10` of a genus-3 hyperelliptic curve `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` does not have genus 3.

**Equivalents** Magma V2.30 H137 `ShiodaInvariants`.

## Stoll's 2-Selmer group, torsion, Chabauty0, and Chabauty-Coleman

### <a name="val-twoselmergroup"></a>`twoSelmerGroup`

```sml
val twoSelmerGroup : Rational.t Hyperell.curve -> two_selmer_result
```

`twoSelmerGroup c` computes Stoll's exact 2-Selmer group `Sel^(2)(Jac(C) / Q)` and rank upper bound for genus-2 curve `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if `c` is not a smooth genus-2 curve over `Q`.

**Equivalents** Magma V2.30 H137 `TwoSelmerGroup`.

### <a name="val-torsionsubgroup"></a>`torsionSubgroup`

```sml
val torsionSubgroup : Rational.t Hyperell.curve -> torsion_result
```

`torsionSubgroup c` computes the exact rational torsion subgroup `Jac(C)(Q)_tors` via good-prime injectivity bounds.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if `c` is not smooth genus 2.

**Equivalents** Magma V2.30 H137 `TorsionSubgroup`.

### <a name="val-chabauty0"></a>`chabauty0`

```sml
val chabauty0 : Rational.t Hyperell.curve -> chabauty_result
```

`chabauty0 c` certifies all rational points `C(Q)` when `rank Jac(C)(Q) = 0` via torsion Mumford pullbacks.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not smooth genus 2.

**Equivalents** Magma V2.30 H137 `Chabauty0`.

### <a name="val-chabautycoleman"></a>`chabautyColeman`

```sml
val chabautyColeman : Rational.t Hyperell.curve * Rational.t divisor * IntInf.int option * int option -> chabauty_result
```

`chabautyColeman (c, genDiv, primeOpt, precOpt)` runs rank-1 Chabauty-Coleman p-adic integration to certify `C(Q)`.

Computes the annihilating holomorphic differential on `Jac(C)_1(Q_p)` and counts zeros in every residue disc via [`SlopeRing`](../../padic/str/SlopeRing.md).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotPrime`, or `Precision` on invalid curve, bad prime, or torsion generator.

**Equivalents** Magma V2.30 H137 `Chabauty`.

## Kummer surface, canonical heights, and Richelot (2,2)-isogenies

### <a name="val-kummersurface"></a>`kummerSurface`

```sml
val kummerSurface : int * Rational.t Hyperell.curve -> kummer_surface
```

`kummerSurface (prec, c)` builds the Cassels-Flynn Kummer quartic in `P^3` and height-difference bound at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not genus 2.

**Equivalents** Magma V2.30 H137 `KummerSurface`, `HeightConstant`.

### <a name="val-tokummer"></a>`toKummer`

```sml
val toKummer : Rational.t Hyperell.curve * Rational.t divisor -> kummer_point
```

`toKummer (c, d)` maps Mumford divisor `d in Jac(C)(Q)` to its projective Kummer point `(k1 : k2 : k3 : k4)`.

### <a name="val-isonkummer"></a>`isOnKummer`

```sml
val isOnKummer : kummer_surface * kummer_point -> bool
```

`isOnKummer (ks, pt)` verifies exact vanishing of the Kummer quartic at `pt`.

### <a name="val-kummerdouble"></a>`kummerDouble`

```sml
val kummerDouble : kummer_surface * kummer_point -> kummer_point
```

`kummerDouble (ks, pt)` computes the duplication `[2]pt` on the Kummer surface `ks`.

### <a name="val-naiveheight"></a>`naiveHeight`

```sml
val naiveHeight : kummer_point -> RealBall.t
```

`naiveHeight pt` returns the naive logarithmic Kummer height `log max(|k1|, |k2|, |k3|, |k4|)` for primitive integer coordinates.

### <a name="val-canonicalheight"></a>`canonicalHeight`

```sml
val canonicalHeight : int * Rational.t Hyperell.curve * Rational.t divisor -> RealBall.t
```

`canonicalHeight (prec, c, d)` computes the canonical height `h_hat(d) = lim 4^(-n) h_K([2^n]d)` at `prec` bits.

**Equivalents** Magma V2.30 H137 `CanonicalHeight`.

### <a name="val-richelotisogeny"></a>`richelotIsogeny`

```sml
val richelotIsogeny : Rational.t Hyperell.curve * (RatPoly.t * RatPoly.t * RatPoly.t) -> richelot_result
```

`richelotIsogeny (c, quads)` constructs the explicit Richelot `(2, 2)`\-isogeny and dual isogeny from splitting `f = c0 * G1 * G2 * G3`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `quads` do not divide `f` or the splitting determinant `delta` vanishes.

**Equivalents** Magma V2.30 H137 `RichelotIsogenousSurfaces`.

---

<sub>Generated by runedoc from lib/math/curve/jac\_hyp\_sig.sml; do not edit.</sub>
