# signature TORIC_VAR

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **TORIC_VAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 72 of 72 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/toric\_var\_sig.sml](../../../../../lib/math/scheme/toric_var_sig.sml) |

## Synopsis

```sml
signature TORIC_VAR
structure ToricVar :> TORIC_VAR where type 'a scheme = 'a Scheme.scheme
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ToricVar`](../str/ToricVar.md) |  | [lib/math/scheme/toric\_var.sml](../../../../../lib/math/scheme/toric_var.sml) |

Brown-Kasprzyk toric varieties over [`Cone`](../../polytope/str/Cone.md) and [`Polytope`](../../polytope/str/Polytope.md): fans, dual
lattices, Cox rings, Weil/Cartier divisors, Mori/Nef cones, and resolutions.

Computes divisor class and Picard groups as [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t), Riemann-Roch
section bases via lattice points `P_D cap M` of section polytopes, Mori and
Nef cones, smooth resolutions via star subdivisions, and toric morphisms.

**Equivalents** Magma V2.30 H129 `ToricVariety`, `Fan`, `CoxRing`, [`Divisor`](../../funfield/str/Divisor.md),
`IsCartier`, `IsQCartier`, `IsNef`, `IsAmple`, [`Polyhedron`](../../polytope/str/Polyhedron.md),
`RiemannRochBasis`, `DivisorClassGroup`, `PicardGroup`, `IsNonsingular`,
`IsSimplicial`, `IsComplete`, `IsProjective`, `IsFano`, `MoriCone`,
`NefCone`, `Resolution`, `ToricMap`.

## Contents

[Types](#types) &middot;
[Construction and standard toric varieties](#construction-and-standard-toric-varieties) &middot;
[Fan, Cox ring, and structural predicates](#fan-cox-ring-and-structural-predicates) &middot;
[Toric Weil/Cartier divisors, class and Picard groups, and Riemann-Roch](#toric-weilcartier-divisors-class-and-picard-groups-and-riemann-roch) &middot;
[Mori/Nef cones, toric resolutions, and toric morphisms](#morinef-cones-toric-resolutions-and-toric-morphisms)

## Interface

<pre>
signature TORIC_VAR =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxambientdim">maxAmbientDim</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxblowupsteps">maxBlowupSteps</a> : int,
    <a href="#fld-budget.maxtwistrange">maxTwistRange</a> : int,
    <a href="#fld-budget.maxpoints">maxPoints</a> : int,
    <a href="#fld-budget.maxprecisionbits">maxPrecisionBits</a> : int,
    <a href="#fld-budget.maxquadraturenodes">maxQuadratureNodes</a> : int,
    <a href="#fld-budget.maxfancones">maxFanCones</a> : int
  }
  type 'a <a href="#type-scheme">scheme</a>
  type <a href="#type-toric_var">toric_var</a>
  type <a href="#type-toric_divisor">toric_divisor</a>
  type <a href="#type-toric_map">toric_map</a>
  type <a href="#type-lattice_pair">lattice_pair</a> = {
    <a href="#fld-lattice_pair.dim">dim</a> : int,
    <a href="#fld-lattice_pair.nname">nName</a> : string,
    <a href="#fld-lattice_pair.mname">mName</a> : string
  }
  type <a href="#type-cox_ring_data">cox_ring_data</a> = {
    <a href="#fld-cox_ring_data.ringspec">ringSpec</a> : MPoly.ring_spec,
    <a href="#fld-cox_ring_data.gradingmatrix">gradingMatrix</a> : IntMat.t,
    <a href="#fld-cox_ring_data.irrelevantidealgens">irrelevantIdealGens</a> : int list list,
    <a href="#fld-cox_ring_data.divisorclassgroup">divisorClassGroup</a> : AbelianGroup.t
  }
  type <a href="#type-picard_info">picard_info</a> = {
    <a href="#fld-picard_info.classgroup">classGroup</a> : AbelianGroup.t,
    <a href="#fld-picard_info.picardgroup">picardGroup</a> : AbelianGroup.t,
    <a href="#fld-picard_info.picardrank">picardRank</a> : int,
    <a href="#fld-picard_info.classrank">classRank</a> : int
  }
  val <a href="#val-fromfan">fromFan</a> : Cone.fan * string vector -&gt; toric_var
  val <a href="#val-frompolytope">fromPolytope</a> : Polytope.t * string vector -&gt; toric_var
  val <a href="#val-fromfanopolytope">fromFanoPolytope</a> : Polytope.t * string vector -&gt; toric_var
  val <a href="#val-fromcone">fromCone</a> : Cone.t * string vector -&gt; toric_var
  val <a href="#val-projectivespace">projectiveSpace</a> : int -&gt; toric_var
  val <a href="#val-weightedprojectivespace">weightedProjectiveSpace</a> : int vector -&gt; toric_var
  val <a href="#val-hirzebruchsurface">hirzebruchSurface</a> : int -&gt; toric_var
  val <a href="#val-product">product</a> : toric_var * toric_var -&gt; toric_var
  val <a href="#val-frompolytopehook">fromPolytopeHook</a> : Polytope.polytope_hook -&gt; int * int -&gt; toric_var option
  val <a href="#val-dimension">dimension</a> : toric_var -&gt; int
  val <a href="#val-fan">fan</a> : toric_var -&gt; Cone.fan
  val <a href="#val-rays">rays</a> : toric_var -&gt; IntInf.int vector list
  val <a href="#val-maximalcones">maximalCones</a> : toric_var -&gt; Cone.t list
  val <a href="#val-duallattices">dualLattices</a> : toric_var -&gt; lattice_pair
  val <a href="#val-coxring">coxRing</a> : toric_var -&gt; cox_ring_data
  val <a href="#val-coxvarnames">coxVarNames</a> : toric_var -&gt; string vector
  val <a href="#val-issmooth">isSmooth</a> : toric_var -&gt; bool
  val <a href="#val-issimplicial">isSimplicial</a> : toric_var -&gt; bool
  val <a href="#val-iscomplete">isComplete</a> : toric_var -&gt; bool
  val <a href="#val-isprojective">isProjective</a> : budget -&gt; toric_var -&gt; bool
  val <a href="#val-isfano">isFano</a> : budget -&gt; toric_var -&gt; bool
  val <a href="#val-isweakfano">isWeakFano</a> : budget -&gt; toric_var -&gt; bool
  val <a href="#val-isgorenstein">isGorenstein</a> : toric_var -&gt; bool
  val <a href="#val-isaffine">isAffine</a> : toric_var -&gt; bool
  val <a href="#val-eulercharacteristic">eulerCharacteristic</a> : toric_var -&gt; int
  val <a href="#val-bettinumbers">bettiNumbers</a> : toric_var -&gt; int list
  val <a href="#val-zerodivisor">zeroDivisor</a> : toric_var -&gt; toric_divisor
  val <a href="#val-raydivisor">rayDivisor</a> : toric_var * int -&gt; toric_divisor
  val <a href="#val-divisorfromcoeffs">divisorFromCoeffs</a> : toric_var * IntInf.int vector -&gt; toric_divisor
  val <a href="#val-canonicaldivisor">canonicalDivisor</a> : toric_var -&gt; toric_divisor
  val <a href="#val-anticanonicaldivisor">anticanonicalDivisor</a> : toric_var -&gt; toric_divisor
  val <a href="#val-divisorcoeffs">divisorCoeffs</a> : toric_divisor -&gt; IntInf.int vector
  val <a href="#val-varietyofdivisor">varietyOfDivisor</a> : toric_divisor -&gt; toric_var
  val <a href="#val-adddivisor">addDivisor</a> : toric_divisor * toric_divisor -&gt; toric_divisor
  val <a href="#val-subdivisor">subDivisor</a> : toric_divisor * toric_divisor -&gt; toric_divisor
  val <a href="#val-scaledivisor">scaleDivisor</a> : IntInf.int * toric_divisor -&gt; toric_divisor
  val <a href="#val-iscartier">isCartier</a> : toric_divisor -&gt; bool
  val <a href="#val-isqcartier">isQCartier</a> : toric_divisor -&gt; bool
  val <a href="#val-cartierindex">cartierIndex</a> : toric_divisor -&gt; IntInf.int option
  val <a href="#val-isnef">isNef</a> : budget -&gt; toric_divisor -&gt; bool
  val <a href="#val-isample">isAmple</a> : budget -&gt; toric_divisor -&gt; bool
  val <a href="#val-iseffective">isEffective</a> : toric_divisor -&gt; bool
  val <a href="#val-islinearlyequivalent">isLinearlyEquivalent</a> : toric_divisor * toric_divisor -&gt; IntInf.int vector option
  val <a href="#val-sectionpolytope">sectionPolytope</a> : budget -&gt; toric_divisor -&gt; Polytope.t
  val <a href="#val-riemannrochbasis">riemannRochBasis</a> : budget -&gt; toric_divisor -&gt; IntInf.int vector list
  val <a href="#val-riemannrochdim">riemannRochDim</a> : budget -&gt; toric_divisor -&gt; int
  val <a href="#val-divisorclassgroup">divisorClassGroup</a> : toric_var -&gt; AbelianGroup.t
  val <a href="#val-picardgroup">picardGroup</a> : toric_var -&gt; AbelianGroup.t
  val <a href="#val-picardinfo">picardInfo</a> : toric_var -&gt; picard_info
  val <a href="#val-selfintersection">selfIntersection</a> : budget -&gt; toric_divisor -&gt; Rational.t
  val <a href="#val-effectivecone">effectiveCone</a> : budget -&gt; toric_var -&gt; Cone.t
  val <a href="#val-nefcone">nefCone</a> : budget -&gt; toric_var -&gt; Cone.t
  val <a href="#val-moricone">moriCone</a> : budget -&gt; toric_var -&gt; Cone.t
  val <a href="#val-resolution">resolution</a> : budget -&gt; toric_var -&gt; toric_var * toric_map
  val <a href="#val-blowupray">blowupRay</a> : budget -&gt; toric_var * IntInf.int vector -&gt; toric_var * toric_map
  val <a href="#val-toricmap">toricMap</a> : toric_var * toric_var * IntMat.t -&gt; toric_map
  val <a href="#val-mapsource">mapSource</a> : toric_map -&gt; toric_var
  val <a href="#val-maptarget">mapTarget</a> : toric_map -&gt; toric_var
  val <a href="#val-mapmatrix">mapMatrix</a> : toric_map -&gt; IntMat.t
  val <a href="#val-composetoricmap">composeToricMap</a> : toric_map * toric_map -&gt; toric_map
  val <a href="#val-isbirationalmap">isBirationalMap</a> : toric_map -&gt; bool
  val <a href="#val-ispropermap">isProperMap</a> : toric_map -&gt; bool
  val <a href="#val-pullbackdivisor">pullbackDivisor</a> : toric_map * toric_divisor -&gt; toric_divisor
  val <a href="#val-toprojectivescheme">toProjectiveScheme</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; toric_divisor
      -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAmbientDim : int,
  maxDegree : int,
  maxBasisSize : int,
  maxBlowupSteps : int,
  maxTwistRange : int,
  maxPoints : int,
  maxPrecisionBits : int,
  maxQuadratureNodes : int,
  maxFanCones : int
}
```

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../sig/SCHEME_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxambientdim"></a>`maxAmbientDim` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxblowupsteps"></a>`maxBlowupSteps` | `int` |  |
| <a name="fld-budget.maxtwistrange"></a>`maxTwistRange` | `int` |  |
| <a name="fld-budget.maxpoints"></a>`maxPoints` | `int` |  |
| <a name="fld-budget.maxprecisionbits"></a>`maxPrecisionBits` | `int` |  |
| <a name="fld-budget.maxquadraturenodes"></a>`maxQuadratureNodes` | `int` |  |
| <a name="fld-budget.maxfancones"></a>`maxFanCones` | `int` |  |

### <a name="type-scheme"></a>`scheme`

```sml
type 'a scheme
```

Algebraic scheme handle matching [`SCHEME.scheme`](../sig/SCHEME.md#type-scheme) (refined via `where type`).

### <a name="type-toric_var"></a>`toric_var`

```sml
type toric_var
```

Immutable toric variety `X_Sigma` defined by a [`Cone.fan`](../../polytope/sig/CONE.md#val-fan) in lattice `N = Z^d`.

### <a name="type-toric_divisor"></a>`toric_divisor`

```sml
type toric_divisor
```

Torus-invariant Weil divisor `D = sum a_rho * D_rho` on a toric variety.

### <a name="type-toric_map"></a>`toric_map`

```sml
type toric_map
```

Toric morphism `phi : X_1 -> X_2` induced by a fan-compatible lattice homomorphism `N_1 -> N_2`.

### <a name="type-lattice_pair"></a>`lattice_pair`

```sml
type lattice_pair = {
  dim : int,
  nName : string,
  mName : string
}
```

Dual lattice pair `(N, M = Hom(N, Z))` of a toric variety.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lattice_pair.dim"></a>`dim` | `int` | Lattice rank `d = dim X`. |
| <a name="fld-lattice_pair.nname"></a>`nName` | `string` | Display name of the fan lattice `N`. |
| <a name="fld-lattice_pair.mname"></a>`mName` | `string` | Display name of the character lattice `M`. |

### <a name="type-cox_ring_data"></a>`cox_ring_data`

```sml
type cox_ring_data = {
  ringSpec : MPoly.ring_spec,
  gradingMatrix : IntMat.t,
  irrelevantIdealGens : int list list,
  divisorClassGroup : AbelianGroup.t
}
```

Cox homogeneous coordinate ring presentation of a toric variety.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cox_ring_data.ringspec"></a>`ringSpec` | `MPoly.ring_spec` | Cox polynomial ring variable specification `K[x_1, ..., x_r]`. |
| <a name="fld-cox_ring_data.gradingmatrix"></a>`gradingMatrix` | `IntMat.t` | Divisor-class grading matrix of Cox variables. |
| <a name="fld-cox_ring_data.irrelevantidealgens"></a>`irrelevantIdealGens` | `int list list` | Squarefree monomial generators of the irrelevant ideal `B(Sigma)` as ray index sets. |
| <a name="fld-cox_ring_data.divisorclassgroup"></a>`divisorClassGroup` | `AbelianGroup.t` | Divisor class group `Cl(X)` grading the Cox ring. |

### <a name="type-picard_info"></a>`picard_info`

```sml
type picard_info = {
  classGroup : AbelianGroup.t,
  picardGroup : AbelianGroup.t,
  picardRank : int,
  classRank : int
}
```

Combined Weil divisor class group and Cartier Picard group invariants.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-picard_info.classgroup"></a>`classGroup` | `AbelianGroup.t` | Weil divisor class group `Cl(X)`. |
| <a name="fld-picard_info.picardgroup"></a>`picardGroup` | `AbelianGroup.t` | Cartier Picard group `Pic(X) <= Cl(X)`. |
| <a name="fld-picard_info.picardrank"></a>`picardRank` | `int` | Free rank `rho(X) = rank Pic(X)`. |
| <a name="fld-picard_info.classrank"></a>`classRank` | `int` | Free rank of `Cl(X)`. |

## Construction and standard toric varieties

### <a name="val-fromfan"></a>`fromFan`

```sml
val fromFan : Cone.fan * string vector -> toric_var
```

`fromFan (f, varNames)` builds the toric variety `X_f` with Cox variable names `varNames` (one per ray of `f`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length varNames <> length (Cone.fanRays f)`.

**Equivalents** Magma V2.30 H129 `ToricVariety(F)`.

### <a name="val-frompolytope"></a>`fromPolytope`

```sml
val fromPolytope : Polytope.t * string vector -> toric_var
```

`fromPolytope (p, varNames)` builds the projective toric variety of the inner normal fan of lattice polytope `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not full-dimensional or `DimensionMismatch`.

**Equivalents** Magma V2.30 H129 `ToricVariety(P)`.

### <a name="val-fromfanopolytope"></a>`fromFanoPolytope`

```sml
val fromFanoPolytope : Polytope.t * string vector -> toric_var
```

`fromFanoPolytope (p, varNames)` builds the Fano toric variety of the face-spanning fan of Fano polytope `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the origin is not strictly interior to `p`, or `DimensionMismatch`.

**Equivalents** Magma V2.30 H129 `ToricVariety(Dual(P))`.

### <a name="val-fromcone"></a>`fromCone`

```sml
val fromCone : Cone.t * string vector -> toric_var
```

`fromCone (c, varNames)` builds the affine toric variety `Spec K[c^v cap M]` of pointed cone `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not pointed, or `DimensionMismatch`.

**Equivalents** Magma V2.30 H129 `ToricVariety(C)`.

### <a name="val-projectivespace"></a>`projectiveSpace`

```sml
val projectiveSpace : int -> toric_var
```

`projectiveSpace n` constructs `P^n` (`n >= 1`) as a smooth complete toric variety.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 H129 `ProjectiveSpace`.

### <a name="val-weightedprojectivespace"></a>`weightedProjectiveSpace`

```sml
val weightedProjectiveSpace : int vector -> toric_var
```

`weightedProjectiveSpace weights` constructs `P(w_0, ..., w_n)` as a complete simplicial toric variety.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if fewer than 2 weights or any weight is `<= 0`.

**Equivalents** Magma V2.30 H129 `WeightedProjectiveSpace`.

### <a name="val-hirzebruchsurface"></a>`hirzebruchSurface`

```sml
val hirzebruchSurface : int -> toric_var
```

`hirzebruchSurface r` constructs the Hirzebruch surface `F_r` (`r >= 0`) as a smooth projective toric surface.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0`.

**Equivalents** Magma V2.30 H129 `HirzebruchSurface`.

### <a name="val-product"></a>`product`

```sml
val product : toric_var * toric_var -> toric_var
```

`product (x1, x2)` constructs the product toric variety `x1 x x2` from the product fan.

**Equivalents** Magma V2.30 H129 `DirectProduct`.

### <a name="val-frompolytopehook"></a>`fromPolytopeHook`

```sml
val fromPolytopeHook : Polytope.polytope_hook -> int * int -> toric_var option
```

`fromPolytopeHook hook (dim, id)` queries external polytope table `hook (dim, id)` and builds its Fano toric variety.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

## Fan, Cox ring, and structural predicates

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : toric_var -> int
```

`dimension x` returns the algebraic dimension `d = Cone.fanAmbientDim (fan x)`.

**Equivalents** Magma V2.30 H129 `Dimension`.

### <a name="val-fan"></a>`fan`

```sml
val fan : toric_var -> Cone.fan
```

`fan x` returns the defining [`Cone.fan`](../../polytope/sig/CONE.md#val-fan) of toric variety `x`.

**Equivalents** Magma V2.30 H129 `Fan`.

### <a name="val-rays"></a>`rays`

```sml
val rays : toric_var -> IntInf.int vector list
```

`rays x` returns the ordered primitive ray generators of `fan x` in `N = Z^d`.

**Equivalents** Magma V2.30 H129 `Rays`.

### <a name="val-maximalcones"></a>`maximalCones`

```sml
val maximalCones : toric_var -> Cone.t list
```

`maximalCones x` returns the maximal cones of `fan x`.

**Equivalents** Magma V2.30 H129 `Cones`.

### <a name="val-duallattices"></a>`dualLattices`

```sml
val dualLattices : toric_var -> lattice_pair
```

`dualLattices x` returns the dual lattice pair `(N, M)` metadata of `x`.

### <a name="val-coxring"></a>`coxRing`

```sml
val coxRing : toric_var -> cox_ring_data
```

`coxRing x` computes the Cox homogeneous coordinate ring presentation of `x`.

**Equivalents** Magma V2.30 H129 `CoxRing`.

### <a name="val-coxvarnames"></a>`coxVarNames`

```sml
val coxVarNames : toric_var -> string vector
```

`coxVarNames x` returns the vector of Cox coordinate variable names of `x`.

### <a name="val-issmooth"></a>`isSmooth`

```sml
val isSmooth : toric_var -> bool
```

`isSmooth x` returns `true` iff every cone of `fan x` is smooth (unimodular).

**Equivalents** Magma V2.30 H129 `IsNonsingular`, `IsSmooth`.

### <a name="val-issimplicial"></a>`isSimplicial`

```sml
val isSimplicial : toric_var -> bool
```

`isSimplicial x` returns `true` iff every cone of `fan x` is simplicial (i.e. `x` is Q-factorial).

**Equivalents** Magma V2.30 H129 `IsSimplicial`, `IsQFactorial`.

### <a name="val-iscomplete"></a>`isComplete`

```sml
val isComplete : toric_var -> bool
```

`isComplete x` returns `true` iff `fan x` covers all of `N_Q`.

**Equivalents** Magma V2.30 H129 `IsComplete`.

### <a name="val-isprojective"></a>`isProjective`

```sml
val isProjective : budget -> toric_var -> bool
```

`isProjective bdg x` tests whether `x` admits a strictly convex piecewise-linear support function (nonempty ample cone).

**Equivalents** Magma V2.30 H129 `IsProjective`.

### <a name="val-isfano"></a>`isFano`

```sml
val isFano : budget -> toric_var -> bool
```

`isFano bdg x` tests whether the anticanonical divisor `-K_x` is ample.

**Equivalents** Magma V2.30 H129 `IsFano`.

### <a name="val-isweakfano"></a>`isWeakFano`

```sml
val isWeakFano : budget -> toric_var -> bool
```

`isWeakFano bdg x` tests whether `-K_x` is nef and big.

**Equivalents** Magma V2.30 H129 `IsWeakFano`.

### <a name="val-isgorenstein"></a>`isGorenstein`

```sml
val isGorenstein : toric_var -> bool
```

`isGorenstein x` returns `true` iff `K_x` is a Cartier divisor.

**Equivalents** Magma V2.30 H129 `IsGorenstein`.

### <a name="val-isaffine"></a>`isAffine`

```sml
val isAffine : toric_var -> bool
```

`isAffine x` returns `true` iff `fan x` consists of the faces of a single pointed cone.

**Equivalents** Magma V2.30 H129 `IsAffine`.

### <a name="val-eulercharacteristic"></a>`eulerCharacteristic`

```sml
val eulerCharacteristic : toric_var -> int
```

`eulerCharacteristic x` returns the topological Euler characteristic of complete simplicial toric variety `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not complete.

### <a name="val-bettinumbers"></a>`bettiNumbers`

```sml
val bettiNumbers : toric_var -> int list
```

`bettiNumbers x` returns `[b_0, b_2, ..., b_{2d}]` from the `h`\-vector of smooth projective `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not complete and simplicial.

## Toric Weil/Cartier divisors, class and Picard groups, and Riemann-Roch

### <a name="val-zerodivisor"></a>`zeroDivisor`

```sml
val zeroDivisor : toric_var -> toric_divisor
```

`zeroDivisor x` returns the zero torus-invariant divisor on `x`.

### <a name="val-raydivisor"></a>`rayDivisor`

```sml
val rayDivisor : toric_var * int -> toric_divisor
```

`rayDivisor (x, idx)` returns the prime torus-invariant divisor `D_idx` for 0-based ray `idx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of range.

**Equivalents** Magma V2.30 H129 `Divisor(X, i)`.

### <a name="val-divisorfromcoeffs"></a>`divisorFromCoeffs`

```sml
val divisorFromCoeffs : toric_var * IntInf.int vector -> toric_divisor
```

`divisorFromCoeffs (x, cs)` constructs `sum cs[i] * D_i` on `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length cs <> length (rays x)`.

**Equivalents** Magma V2.30 H129 `Divisor(X, cs)`.

### <a name="val-canonicaldivisor"></a>`canonicalDivisor`

```sml
val canonicalDivisor : toric_var -> toric_divisor
```

`canonicalDivisor x` returns the canonical divisor `K_x = -sum D_rho`.

**Equivalents** Magma V2.30 H129 `CanonicalDivisor`.

### <a name="val-anticanonicaldivisor"></a>`anticanonicalDivisor`

```sml
val anticanonicalDivisor : toric_var -> toric_divisor
```

`anticanonicalDivisor x` returns the anticanonical divisor `-K_x = sum D_rho`.

### <a name="val-divisorcoeffs"></a>`divisorCoeffs`

```sml
val divisorCoeffs : toric_divisor -> IntInf.int vector
```

`divisorCoeffs d` returns the integer ray multiplicity vector of `d`.

### <a name="val-varietyofdivisor"></a>`varietyOfDivisor`

```sml
val varietyOfDivisor : toric_divisor -> toric_var
```

`varietyOfDivisor d` returns the parent toric variety of `d`.

### <a name="val-adddivisor"></a>`addDivisor`

```sml
val addDivisor : toric_divisor * toric_divisor -> toric_divisor
```

`addDivisor (d1, d2)` returns `d1 + d2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if varieties differ.

### <a name="val-subdivisor"></a>`subDivisor`

```sml
val subDivisor : toric_divisor * toric_divisor -> toric_divisor
```

`subDivisor (d1, d2)` returns `d1 - d2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if varieties differ.

### <a name="val-scaledivisor"></a>`scaleDivisor`

```sml
val scaleDivisor : IntInf.int * toric_divisor -> toric_divisor
```

`scaleDivisor (k, d)` returns `k * d`.

### <a name="val-iscartier"></a>`isCartier`

```sml
val isCartier : toric_divisor -> bool
```

`isCartier d` tests whether `d` is a Cartier divisor (integral support function on every maximal cone).

**Equivalents** Magma V2.30 H129 `IsCartier`.

### <a name="val-isqcartier"></a>`isQCartier`

```sml
val isQCartier : toric_divisor -> bool
```

`isQCartier d` tests whether some positive integer multiple of `d` is Cartier.

**Equivalents** Magma V2.30 H129 `IsQCartier`.

### <a name="val-cartierindex"></a>`cartierIndex`

```sml
val cartierIndex : toric_divisor -> IntInf.int option
```

`cartierIndex d` returns `SOME r` for the minimal `r >= 1` with `r * d` Cartier, or `NONE` if not Q-Cartier.

**Equivalents** Magma V2.30 H129 `CartierIndex`.

### <a name="val-isnef"></a>`isNef`

```sml
val isNef : budget -> toric_divisor -> bool
```

`isNef bdg d` tests whether Q-Cartier divisor `d` is nef (convex piecewise-linear support function).

**Equivalents** Magma V2.30 H129 `IsNef`.

### <a name="val-isample"></a>`isAmple`

```sml
val isAmple : budget -> toric_divisor -> bool
```

`isAmple bdg d` tests whether Q-Cartier divisor `d` is ample (strictly convex support function).

**Equivalents** Magma V2.30 H129 `IsAmple`.

### <a name="val-iseffective"></a>`isEffective`

```sml
val isEffective : toric_divisor -> bool
```

`isEffective d` returns `true` iff every ray coefficient of `d` is non-negative.

**Equivalents** Magma V2.30 H129 `IsEffective`.

### <a name="val-islinearlyequivalent"></a>`isLinearlyEquivalent`

```sml
val isLinearlyEquivalent : toric_divisor * toric_divisor -> IntInf.int vector option
```

`isLinearlyEquivalent (d1, d2)` returns `SOME m` in `M` with `d1 - d2 = div(chi^m)`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if varieties differ.

**Equivalents** Magma V2.30 H129 `IsLinearlyEquivalent`.

### <a name="val-sectionpolytope"></a>`sectionPolytope`

```sml
val sectionPolytope : budget -> toric_divisor -> Polytope.t
```

`sectionPolytope bdg d` computes the section polytope `P_d = {m in M_Q : <m, u_rho> >= -a_rho}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `P_d` is unbounded (non-complete variety) or `Budget`.

**Equivalents** Magma V2.30 H129 `Polyhedron(D)`.

### <a name="val-riemannrochbasis"></a>`riemannRochBasis`

```sml
val riemannRochBasis : budget -> toric_divisor -> IntInf.int vector list
```

`riemannRochBasis bdg d` returns the lattice points `P_d cap M` indexing the global section basis `H^0(X, O(d))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 H129 `RiemannRochBasis`.

### <a name="val-riemannrochdim"></a>`riemannRochDim`

```sml
val riemannRochDim : budget -> toric_divisor -> int
```

`riemannRochDim bdg d` computes `h^0(X, O(d)) = |P_d cap M|`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-divisorclassgroup"></a>`divisorClassGroup`

```sml
val divisorClassGroup : toric_var -> AbelianGroup.t
```

`divisorClassGroup x` computes the Weil divisor class group `Cl(x)` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 H129 `DivisorClassGroup`.

### <a name="val-picardgroup"></a>`picardGroup`

```sml
val picardGroup : toric_var -> AbelianGroup.t
```

`picardGroup x` computes the Cartier Picard group `Pic(x)` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 H129 `PicardGroup`.

### <a name="val-picardinfo"></a>`picardInfo`

```sml
val picardInfo : toric_var -> picard_info
```

`picardInfo x` returns `Cl(x)`, `Pic(x)`, and their free ranks together.

### <a name="val-selfintersection"></a>`selfIntersection`

```sml
val selfIntersection : budget -> toric_divisor -> Rational.t
```

`selfIntersection bdg d` computes the top self-intersection `D^d` of nef Q-Cartier divisor `d` via normalized volume of `P_d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not nef on a complete variety, or `Budget`.

**Equivalents** Magma V2.30 H129 `SelfIntersection`.

## Mori/Nef cones, toric resolutions, and toric morphisms

### <a name="val-effectivecone"></a>`effectiveCone`

```sml
val effectiveCone : budget -> toric_var -> Cone.t
```

`effectiveCone bdg x` computes the effective divisor cone in `Cl(x) (x) Q`.

**Equivalents** Magma V2.30 H129 `EffectiveCone`.

### <a name="val-nefcone"></a>`nefCone`

```sml
val nefCone : budget -> toric_var -> Cone.t
```

`nefCone bdg x` computes the nef cone `Nef(x)` inside `Pic(x) (x) Q`.

**Equivalents** Magma V2.30 H129 `NefCone`.

### <a name="val-moricone"></a>`moriCone`

```sml
val moriCone : budget -> toric_var -> Cone.t
```

`moriCone bdg x` computes the Mori cone `NE(x)` of effective 1-cycles as the polar dual of `Nef(x)`.

**Equivalents** Magma V2.30 H129 `MoriCone`.

### <a name="val-resolution"></a>`resolution`

```sml
val resolution : budget -> toric_var -> toric_var * toric_map
```

`resolution bdg x` computes a smooth toric resolution `(x', pi : x' -> x)` via iterated star subdivisions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if cone count exceeds `#maxFanCones bdg`.

**Equivalents** Magma V2.30 H129 `Resolution`, `Resolve`.

### <a name="val-blowupray"></a>`blowupRay`

```sml
val blowupRay : budget -> toric_var * IntInf.int vector -> toric_var * toric_map
```

`blowupRay bdg (x, ray)` performs toric blowup along primitive lattice vector `ray` via [`Cone.starSubdivision`](../../polytope/sig/CONE.md#val-starsubdivision).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 H129 `Blowup`.

### <a name="val-toricmap"></a>`toricMap`

```sml
val toricMap : toric_var * toric_var * IntMat.t -> toric_map
```

`toricMap (src, dst, latMat)` validates that row-acting integer matrix `latMat : N_src -> N_dst` respects fans and builds a [`toric_map`](#type-toric_map).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `latMat` fails fan compatibility.

**Equivalents** Magma V2.30 H129 `ToricMap`.

### <a name="val-mapsource"></a>`mapSource`

```sml
val mapSource : toric_map -> toric_var
```

`mapSource phi` returns the source toric variety of `phi`.

### <a name="val-maptarget"></a>`mapTarget`

```sml
val mapTarget : toric_map -> toric_var
```

`mapTarget phi` returns the target toric variety of `phi`.

### <a name="val-mapmatrix"></a>`mapMatrix`

```sml
val mapMatrix : toric_map -> IntMat.t
```

`mapMatrix phi` returns the lattice homomorphism matrix `N_src -> N_dst` of `phi`.

### <a name="val-composetoricmap"></a>`composeToricMap`

```sml
val composeToricMap : toric_map * toric_map -> toric_map
```

`composeToricMap (phi, psi)` composes `phi : X -> Y` followed by `psi : Y -> Z`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mapTarget phi` and `mapSource psi` disagree.

### <a name="val-isbirationalmap"></a>`isBirationalMap`

```sml
val isBirationalMap : toric_map -> bool
```

`isBirationalMap phi` returns `true` iff `mapMatrix phi` is unimodular (`det = +/- 1`).

### <a name="val-ispropermap"></a>`isProperMap`

```sml
val isProperMap : toric_map -> bool
```

`isProperMap phi` returns `true` iff the preimage of the support of `mapTarget phi` equals the support of `mapSource phi`.

### <a name="val-pullbackdivisor"></a>`pullbackDivisor`

```sml
val pullbackDivisor : toric_map * toric_divisor -> toric_divisor
```

`pullbackDivisor (phi, d)` pulls back Cartier divisor `d` on `mapTarget phi` to `mapSource phi`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not Cartier or does not lie on `mapTarget phi`.

**Equivalents** Magma V2.30 H129 `Pullback`.

### <a name="val-toprojectivescheme"></a>`toProjectiveScheme`

```sml
val toProjectiveScheme :
    budget -> 'a RingCtx.field_ctx -> toric_divisor
    -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`toProjectiveScheme bdg fctx d` embeds `varietyOfDivisor d` into `P^{|P_d cap M| - 1}` over `fctx` via ample divisor `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not very ample or `Budget`.

---

<sub>Generated by runedoc from lib/math/scheme/toric\_var\_sig.sml; do not edit.</sub>
