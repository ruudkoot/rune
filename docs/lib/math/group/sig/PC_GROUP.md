# signature PC_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **PC_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 76 of 76 entries documented |
| Tests | not listed |
| Source | [lib/math/group/pc\_group\_sig.sml](../../../../../lib/math/group/pc_group_sig.sml) |

## Synopsis

```sml
signature PC_GROUP
structure PcGroup :> PC_GROUP where type collector = PcCollector.t and type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PcGroup`](../str/PcGroup.md) | Finite soluble groups represented by consistent power-conjugate (PC) presentations (Magma V2.30 Chapter `H70`), canonical echelonized induced generating sequences (IGS/CGS), Leedham-Green special ag-systems, elementary-abelian lifting, 1-cocycle complements, Mecky-Neubuser conjugacy classes, Eick-Leedham-Green-O'Brien isomorphism testing, and Newman-O'Brien p-group generation. | [lib/math/group/pc\_group.sml](../../../../../lib/math/group/pc_group.sml) |

Finite soluble groups represented by consistent power-conjugate (PC)
presentations (`H70`), IGS, special ag-systems, and p-group generation.

Provides Hall, Sylow, Carter, Fitting, and Frattini subgroups, 1-cocycle
complements, Mecky-Neubuser conjugacy classes, normal/maximal/all subgroups,
Eick-Leedham-Green-O'Brien isomorphism testing, and Newman-O'Brien p-group generation.

**Equivalents** Magma V2.30 `H70` (`Finite Soluble Groups`), `PolycyclicGroup`,
`PCGroup`, `SpecialPresentation`, `HallSubgroup`, `SylowBasis`,
`CarterSubgroup`, `Complements`, `ConjugacyClasses`, `IsIsomorphic`,
`GeneratepGroups`; GAP 4.12.1 [`PcGroup`](../str/PcGroup.md), `SpecialPcgs`, `ANUPQ`.

## Contents

[Types](#types) &middot;
[Construction and conversions](#construction-and-conversions) &middot;
[Inspection and element arithmetic](#inspection-and-element-arithmetic) &middot;
[IGS, subgroups, quotients, series, special presentation, and structure](#igs-subgroups-quotients-series-special-presentation-and-structure)

## Interface

<pre>
signature PC_GROUP =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  type <a href="#type-presentation">presentation</a> = {
    <a href="#fld-presentation.relorders">relOrders</a> : int vector,
    <a href="#fld-presentation.powers">powers</a> : (int * int) list vector,
    <a href="#fld-presentation.conjugates">conjugates</a> : (int * int * (int * int) list) list
  }
  type <a href="#type-collector">collector</a>
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-igs">igs</a> = elt list
  type <a href="#type-special_ag">special_ag</a> = {
    <a href="#fld-special_ag.weights">weights</a> : (int * int * int) vector,
    <a href="#fld-special_ag.sylowgens">sylowGens</a> : (IntInf.int * elt list) list
  }
  type <a href="#type-conj_class">conj_class</a> = {
    <a href="#fld-conj_class.rep">rep</a> : elt,
    <a href="#fld-conj_class.order">order</a> : IntInf.int,
    <a href="#fld-conj_class.length">length</a> : IntInf.int,
    <a href="#fld-conj_class.centralizer">centralizer</a> : t
  }
  type <a href="#type-subgroup_class">subgroup_class</a> = {
    <a href="#fld-subgroup_class.subgroup">subgroup</a> : t,
    <a href="#fld-subgroup_class.order">order</a> : IntInf.int,
    <a href="#fld-subgroup_class.length">length</a> : IntInf.int
  }
  val <a href="#val-fromcollector">fromCollector</a> : collector -&gt; t
  val <a href="#val-frompresentation">fromPresentation</a> : budget -&gt; presentation -&gt; t
  val <a href="#val-frompermgroup">fromPermGroup</a> : budget -&gt; perm_group -&gt; {<a href="#fld-frompermgroup.group">group</a> : t, <a href="#fld-frompermgroup.iso">iso</a> : (Perm.t, elt) MathMap.iso}
  val <a href="#val-topermgroup">toPermGroup</a> : budget -&gt; t -&gt; {<a href="#fld-topermgroup.group">group</a> : perm_group, <a href="#fld-topermgroup.iso">iso</a> : (elt, Perm.t) MathMap.iso}
  val <a href="#val-fromabeliangroup">fromAbelianGroup</a> : AbelianGroup.t -&gt; {<a href="#fld-fromabeliangroup.group">group</a> : t, <a href="#fld-fromabeliangroup.iso">iso</a> : (AbelianGroup.elt, elt) MathMap.iso}
  val <a href="#val-cyclic">cyclic</a> : int -&gt; t
  val <a href="#val-dihedral">dihedral</a> : int -&gt; t
  val <a href="#val-elementaryabelian">elementaryAbelian</a> : int * int -&gt; t
  val <a href="#val-extraspecial">extraspecial</a> : IntInf.int * int * int -&gt; t
  val <a href="#val-directproduct">directProduct</a> : t * t -&gt; t
  val <a href="#val-wreathproduct">wreathProduct</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-collector">collector</a> : t -&gt; collector
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-numpcgens">numPcGens</a> : t -&gt; int
  val <a href="#val-pcgens">pcGens</a> : t -&gt; elt list
  val <a href="#val-identity">identity</a> : t -&gt; elt
  val <a href="#val-mul">mul</a> : t * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : t * elt -&gt; elt
  val <a href="#val-pow">pow</a> : t * elt * IntInf.int -&gt; elt
  val <a href="#val-conjugate">conjugate</a> : t * elt * elt -&gt; elt
  val <a href="#val-commutator">commutator</a> : t * elt * elt -&gt; elt
  val <a href="#val-elemorder">elemOrder</a> : t * elt -&gt; IntInf.int
  val <a href="#val-exponents">exponents</a> : elt -&gt; int vector
  val <a href="#val-fromexponents">fromExponents</a> : t * int vector -&gt; elt
  val <a href="#val-random">random</a> : t * Random.gen -&gt; elt * Random.gen
  val <a href="#val-elements">elements</a> : budget -&gt; t -&gt; elt list
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; elt RingCtx.group_ctx
  val <a href="#val-igs">igs</a> : t * elt list -&gt; igs
  val <a href="#val-subgroup">subgroup</a> : t * elt list -&gt; t
  val <a href="#val-member">member</a> : t * elt -&gt; bool
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-issubgroup">isSubgroup</a> : t * t -&gt; bool
  val <a href="#val-isnormal">isNormal</a> : t * t -&gt; bool
  val <a href="#val-index">index</a> : t * t -&gt; IntInf.int
  val <a href="#val-quotient">quotient</a> : t * t -&gt; {<a href="#fld-quotient.quot">quot</a> : t, <a href="#fld-quotient.hom">hom</a> : (elt, elt) MathMap.hom}
  val <a href="#val-specialpresentation">specialPresentation</a> : budget -&gt; t -&gt; {<a href="#fld-specialpresentation.group">group</a> : t, <a href="#fld-specialpresentation.iso">iso</a> : (elt, elt) MathMap.iso, <a href="#fld-specialpresentation.ag">ag</a> : special_ag}
  val <a href="#val-derivedsubgroup">derivedSubgroup</a> : t -&gt; t
  val <a href="#val-derivedseries">derivedSeries</a> : t -&gt; t list
  val <a href="#val-lowercentralseries">lowerCentralSeries</a> : t -&gt; t list
  val <a href="#val-uppercentralseries">upperCentralSeries</a> : budget -&gt; t -&gt; t list
  val <a href="#val-isabelian">isAbelian</a> : t -&gt; bool
  val <a href="#val-isnilpotent">isNilpotent</a> : t -&gt; bool
  val <a href="#val-ispgroup">isPGroup</a> : t -&gt; (IntInf.int * int) option
  val <a href="#val-pcentralseries">pCentralSeries</a> : t * IntInf.int -&gt; t list
  val <a href="#val-abelianquotient">abelianQuotient</a> : t -&gt; {<a href="#fld-abelianquotient.quot">quot</a> : AbelianGroup.t, <a href="#fld-abelianquotient.hom">hom</a> : (elt, AbelianGroup.elt) MathMap.hom}
  val <a href="#val-center">center</a> : budget -&gt; t -&gt; t
  val <a href="#val-centralizerelem">centralizerElem</a> : budget -&gt; t * elt -&gt; t
  val <a href="#val-centralizersubgroup">centralizerSubgroup</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-normalizer">normalizer</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-intersection">intersection</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-normalclosure">normalClosure</a> : t * t -&gt; t
  val <a href="#val-sylowsubgroup">sylowSubgroup</a> : budget -&gt; t * IntInf.int -&gt; t
  val <a href="#val-hallsubgroup">hallSubgroup</a> : budget -&gt; t * IntInf.int list -&gt; t
  val <a href="#val-sylowbasis">sylowBasis</a> : budget -&gt; t -&gt; (IntInf.int * t) list
  val <a href="#val-cartersubgroup">carterSubgroup</a> : budget -&gt; t -&gt; t
  val <a href="#val-fittingsubgroup">fittingSubgroup</a> : budget -&gt; t -&gt; t
  val <a href="#val-frattinisubgroup">frattiniSubgroup</a> : budget -&gt; t -&gt; t
  val <a href="#val-complements">complements</a> : budget -&gt; t * t -&gt; t list
  val <a href="#val-conjugacyclasses">conjugacyClasses</a> : budget -&gt; t -&gt; conj_class list
  val <a href="#val-isconjugate">isConjugate</a> : budget -&gt; t * elt * elt -&gt; elt option
  val <a href="#val-normalsubgroups">normalSubgroups</a> : budget -&gt; t -&gt; subgroup_class list
  val <a href="#val-maximalsubgroups">maximalSubgroups</a> : budget -&gt; t -&gt; subgroup_class list
  val <a href="#val-subgroups">subgroups</a> : budget -&gt; {<a href="#fld-subgroups.orderequal">orderEqual</a> : IntInf.int option, <a href="#fld-subgroups.orderdividing">orderDividing</a> : IntInf.int option} -&gt; t -&gt; subgroup_class list
  val <a href="#val-homfromimages">homFromImages</a> : t * 'g RingCtx.group_ctx * 'g list -&gt; (elt, 'g) MathMap.hom
  val <a href="#val-isisomorphic">isIsomorphic</a> : budget -&gt; t * t -&gt; (elt, elt) MathMap.iso option
  val <a href="#val-pgroupdescendants">pGroupDescendants</a> : budget -&gt; {<a href="#fld-pgroupdescendants.group">group</a> : t, <a href="#fld-pgroupdescendants.stepsize">stepSize</a> : int option, <a href="#fld-pgroupdescendants.pclass">pClass</a> : int option} -&gt; t list
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-presentation"></a>`presentation`

```sml
type presentation = {
  relOrders : int vector,
  powers : (int * int) list vector,
  conjugates : (int * int * (int * int) list) list
}
```

Power-conjugate presentation record matching [`PC_COLLECTOR.presentation`](../sig/PC_COLLECTOR.md#type-presentation).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-presentation.relorders"></a>`relOrders` | `int vector` |  |
| <a name="fld-presentation.powers"></a>`powers` | `(int * int) list vector` |  |
| <a name="fld-presentation.conjugates"></a>`conjugates` | `(int * int * (int * int) list) list` |  |

### <a name="type-collector"></a>`collector`

```sml
type collector
```

Compiled CFTL collector ([`PC_COLLECTOR.t`](../sig/PC_COLLECTOR.md#type-t), refined via `where type`).

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable finite soluble group carrying its consistent PC presentation and IGS.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Canonical element of a PC group stored as its collected exponent vector.

### <a name="type-igs"></a>`igs`

```sml
type igs = elt list
```

Canonically echelonized induced generating sequence (IGS) of a subgroup.

### <a name="type-special_ag"></a>`special_ag`

```sml
type special_ag = {
  weights : (int * int * int) vector,
  sylowGens : (IntInf.int * elt list) list
}
```

Leedham-Green special ag-system metadata (LG weights and public Sylow generating sequences).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-special_ag.weights"></a>`weights` | `(int * int * int) vector` |  |
| <a name="fld-special_ag.sylowgens"></a>`sylowGens` | `(IntInf.int * elt list) list` |  |

### <a name="type-conj_class"></a>`conj_class`

```sml
type conj_class = {
  rep : elt,
  order : IntInf.int,
  length : IntInf.int,
  centralizer : t
}
```

Conjugacy class record in a finite soluble group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conj_class.rep"></a>`rep` | `elt` |  |
| <a name="fld-conj_class.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-conj_class.length"></a>`length` | `IntInf.int` |  |
| <a name="fld-conj_class.centralizer"></a>`centralizer` | `t` |  |

### <a name="type-subgroup_class"></a>`subgroup_class`

```sml
type subgroup_class = {
  subgroup : t,
  order : IntInf.int,
  length : IntInf.int
}
```

Conjugacy class of subgroups in a finite soluble group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup_class.subgroup"></a>`subgroup` | `t` |  |
| <a name="fld-subgroup_class.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-subgroup_class.length"></a>`length` | `IntInf.int` |  |

## Construction and conversions

### <a name="val-fromcollector"></a>`fromCollector`

```sml
val fromCollector : collector -> t
```

`fromCollector col` wraps a validated consistent [`collector`](#val-collector) as a finite soluble group.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `col` is inconsistent.

### <a name="val-frompresentation"></a>`fromPresentation`

```sml
val fromPresentation : budget -> presentation -> t
```

`fromPresentation bdg pres` validates consistency of `pres` and builds a PC group.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pres` is inconsistent or invalid.

**Equivalents** Magma V2.30 `PolycyclicGroup`.

### <a name="val-frompermgroup"></a>`fromPermGroup`

```sml
val fromPermGroup : budget -> perm_group -> {group : t, iso : (Perm.t, elt) MathMap.iso}
```

`fromPermGroup bdg g` converts solvable permutation group `g` into an isomorphic PC group.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not solvable.

**Equivalents** Magma V2.30 `PCGroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompermgroup.group"></a>`group` | `t` |  |
| <a name="fld-frompermgroup.iso"></a>`iso` | `(Perm.t, elt) MathMap.iso` |  |

### <a name="val-topermgroup"></a>`toPermGroup`

```sml
val toPermGroup : budget -> t -> {group : perm_group, iso : (elt, Perm.t) MathMap.iso}
```

`toPermGroup bdg g` constructs a faithful permutation representation of PC group `g`.

**Equivalents** Magma V2.30 `PermutationGroup` from `GrpPC`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topermgroup.group"></a>`group` | `perm_group` |  |
| <a name="fld-topermgroup.iso"></a>`iso` | `(elt, Perm.t) MathMap.iso` |  |

### <a name="val-fromabeliangroup"></a>`fromAbelianGroup`

```sml
val fromAbelianGroup : AbelianGroup.t -> {group : t, iso : (AbelianGroup.elt, elt) MathMap.iso}
```

`fromAbelianGroup a` converts finite [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) into an isomorphic PC group.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` is infinite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromabeliangroup.group"></a>`group` | `t` |  |
| <a name="fld-fromabeliangroup.iso"></a>`iso` | `(AbelianGroup.elt, elt) MathMap.iso` |  |

### <a name="val-cyclic"></a>`cyclic`

```sml
val cyclic : int -> t
```

`cyclic n` builds the cyclic PC group `C_n` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

### <a name="val-dihedral"></a>`dihedral`

```sml
val dihedral : int -> t
```

`dihedral n` builds the dihedral PC group `D_n` of order `2*n` (`n >= 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 2`.

### <a name="val-elementaryabelian"></a>`elementaryAbelian`

```sml
val elementaryAbelian : int * int -> t
```

`elementaryAbelian (p, k)` builds the elementary abelian PC group `(C_p)^k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

### <a name="val-extraspecial"></a>`extraspecial`

```sml
val extraspecial : IntInf.int * int * int -> t
```

`extraspecial (p, n, sign)` builds the extraspecial `p`\-group of order `p^(2n+1)` and type `sign in {1, ~1}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

**Equivalents** Magma V2.30 `ExtraSpecialGroup`.

### <a name="val-directproduct"></a>`directProduct`

```sml
val directProduct : t * t -> t
```

`directProduct (g, h)` builds the direct product `g x h` as a PC group.

### <a name="val-wreathproduct"></a>`wreathProduct`

```sml
val wreathProduct : budget -> t * t -> t
```

`wreathProduct (g, h)` builds the wreath product `g wr h` for finite soluble groups `g` and `h`.

## Inspection and element arithmetic

### <a name="val-collector"></a>`collector`

```sml
val collector : t -> collector
```

`collector g` extracts the underlying CFTL [`collector`](#val-collector) of `g`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order g` returns the exact order `|g|`.

### <a name="val-numpcgens"></a>`numPcGens`

```sml
val numPcGens : t -> int
```

`numPcGens g` returns the number of PC generators of `g`.

### <a name="val-pcgens"></a>`pcGens`

```sml
val pcGens : t -> elt list
```

`pcGens g` returns the PC generating sequence `[g_0, ..., g_{n-1}]` of `g`.

### <a name="val-identity"></a>`identity`

```sml
val identity : t -> elt
```

`identity g` returns the identity element of `g`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * elt * elt -> elt
```

`mul (g, a, b)` computes `a * b` in `g`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t * elt -> elt
```

`inv (g, a)` computes `a^-1` in `g`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * elt * IntInf.int -> elt
```

`pow (g, a, k)` computes `a^k` in `g`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : t * elt * elt -> elt
```

`conjugate (g, x, y)` computes `y^-1 * x * y` in `g`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : t * elt * elt -> elt
```

`commutator (g, x, y)` computes `[x, y] = x^-1 * y^-1 * x * y` in `g`.

### <a name="val-elemorder"></a>`elemOrder`

```sml
val elemOrder : t * elt -> IntInf.int
```

`elemOrder (g, x)` returns the exact multiplicative order of `x` in `g`.

### <a name="val-exponents"></a>`exponents`

```sml
val exponents : elt -> int vector
```

`exponents x` returns the canonical PC exponent vector of `x`.

### <a name="val-fromexponents"></a>`fromExponents`

```sml
val fromExponents : t * int vector -> elt
```

`fromExponents (g, v)` builds the element with canonical exponent vector `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `v` is out of range.

### <a name="val-random"></a>`random`

```sml
val random : t * Random.gen -> elt * Random.gen
```

`random (g, rng)` draws an exact uniformly distributed element of `g`.

### <a name="val-elements"></a>`elements`

```sml
val elements : budget -> t -> elt list
```

`elements bdg g` enumerates all elements of `g` within `bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `order g` exceeds `#maxCosets bdg`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> elt RingCtx.group_ctx
```

`groupCtx g` exposes `g` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

## IGS, subgroups, quotients, series, special presentation, and structure

### <a name="val-igs"></a>`igs`

```sml
val igs : t * elt list -> igs
```

`igs (g, gens)` computes the canonical induced generating sequence of `<gens> <= g`.

### <a name="val-subgroup"></a>`subgroup`

```sml
val subgroup : t * elt list -> t
```

`subgroup (g, gens)` constructs the subgroup `<gens> <= g`.

### <a name="val-member"></a>`member`

```sml
val member : t * elt -> bool
```

`member (g, x)` tests membership of `x` in `g` via IGS sifting.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (g, h)` returns `true` iff `g` and `h` define the same subgroup.

### <a name="val-issubgroup"></a>`isSubgroup`

```sml
val isSubgroup : t * t -> bool
```

`isSubgroup (h, g)` returns `true` iff `h <= g`.

### <a name="val-isnormal"></a>`isNormal`

```sml
val isNormal : t * t -> bool
```

`isNormal (n, g)` returns `true` iff `n` is normal in `g`.

### <a name="val-index"></a>`index`

```sml
val index : t * t -> IntInf.int
```

`index (g, h)` returns `[g : h]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `h` is not a subgroup of `g`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : t * t -> {quot : t, hom : (elt, elt) MathMap.hom}
```

`quotient (g, n)` builds the quotient PC group `g / n` with canonical projection homomorphism.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n` is not normal in `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `t` |  |
| <a name="fld-quotient.hom"></a>`hom` | `(elt, elt) MathMap.hom` |  |

### <a name="val-specialpresentation"></a>`specialPresentation`

```sml
val specialPresentation : budget -> t -> {group : t, iso : (elt, elt) MathMap.iso, ag : special_ag}
```

`specialPresentation bdg g` computes a Leedham-Green special ag-system presentation of `g`.

**Equivalents** Magma V2.30 `SpecialPresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-specialpresentation.group"></a>`group` | `t` |  |
| <a name="fld-specialpresentation.iso"></a>`iso` | `(elt, elt) MathMap.iso` |  |
| <a name="fld-specialpresentation.ag"></a>`ag` | `special_ag` |  |

### <a name="val-derivedsubgroup"></a>`derivedSubgroup`

```sml
val derivedSubgroup : t -> t
```

`derivedSubgroup g` computes `g' = [g, g]`.

### <a name="val-derivedseries"></a>`derivedSeries`

```sml
val derivedSeries : t -> t list
```

`derivedSeries g` returns the descending derived series `[g, g', ...]`.

### <a name="val-lowercentralseries"></a>`lowerCentralSeries`

```sml
val lowerCentralSeries : t -> t list
```

`lowerCentralSeries g` returns the descending lower central series of `g`.

### <a name="val-uppercentralseries"></a>`upperCentralSeries`

```sml
val upperCentralSeries : budget -> t -> t list
```

`upperCentralSeries bdg g` returns the ascending upper central series of `g`.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : t -> bool
```

`isAbelian g` returns `true` iff `g` is abelian.

### <a name="val-isnilpotent"></a>`isNilpotent`

```sml
val isNilpotent : t -> bool
```

`isNilpotent g` returns `true` iff `g` is nilpotent.

### <a name="val-ispgroup"></a>`isPGroup`

```sml
val isPGroup : t -> (IntInf.int * int) option
```

`isPGroup g` returns `SOME (p, k)` iff `|g| = p^k` for prime `p`, else `NONE`.

### <a name="val-pcentralseries"></a>`pCentralSeries`

```sml
val pCentralSeries : t * IntInf.int -> t list
```

`pCentralSeries (g, p)` returns the lower exponent-`p` central series of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 [`pCentralSeries`](#val-pcentralseries).

### <a name="val-abelianquotient"></a>`abelianQuotient`

```sml
val abelianQuotient : t -> {quot : AbelianGroup.t, hom : (elt, AbelianGroup.elt) MathMap.hom}
```

`abelianQuotient g` returns `g / g'` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) with quotient homomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abelianquotient.quot"></a>`quot` | `AbelianGroup.t` |  |
| <a name="fld-abelianquotient.hom"></a>`hom` | `(elt, AbelianGroup.elt) MathMap.hom` |  |

### <a name="val-center"></a>`center`

```sml
val center : budget -> t -> t
```

`center bdg g` computes the center `Z(g)`.

### <a name="val-centralizerelem"></a>`centralizerElem`

```sml
val centralizerElem : budget -> t * elt -> t
```

`centralizerElem bdg (g, x)` computes `C_g(x)` via soluble elementary-abelian lifting.

### <a name="val-centralizersubgroup"></a>`centralizerSubgroup`

```sml
val centralizerSubgroup : budget -> t * t -> t
```

`centralizerSubgroup bdg (g, h)` computes `C_g(h)`.

### <a name="val-normalizer"></a>`normalizer`

```sml
val normalizer : budget -> t * t -> t
```

`normalizer bdg (g, h)` computes `N_g(h)`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : budget -> t * t -> t
```

`intersection bdg (g, h)` computes `g cap h`.

### <a name="val-normalclosure"></a>`normalClosure`

```sml
val normalClosure : t * t -> t
```

`normalClosure (g, h)` computes the normal closure of `h` in `g`.

### <a name="val-sylowsubgroup"></a>`sylowSubgroup`

```sml
val sylowSubgroup : budget -> t * IntInf.int -> t
```

`sylowSubgroup bdg (g, p)` computes a Sylow `p`\-subgroup of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-hallsubgroup"></a>`hallSubgroup`

```sml
val hallSubgroup : budget -> t * IntInf.int list -> t
```

`hallSubgroup bdg (g, primes)` computes a Hall `pi`\-subgroup of soluble `g` for prime set `primes`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if any entry in `primes` is not prime.

**Equivalents** Magma V2.30 `HallSubgroup`.

### <a name="val-sylowbasis"></a>`sylowBasis`

```sml
val sylowBasis : budget -> t -> (IntInf.int * t) list
```

`sylowBasis bdg g` computes a pairwise-permuting Sylow basis of soluble `g`.

**Equivalents** Magma V2.30 `SylowBasis`.

### <a name="val-cartersubgroup"></a>`carterSubgroup`

```sml
val carterSubgroup : budget -> t -> t
```

`carterSubgroup bdg g` computes a self-normalizing nilpotent Carter subgroup of `g`.

**Equivalents** Magma V2.30 `CarterSubgroup`.

### <a name="val-fittingsubgroup"></a>`fittingSubgroup`

```sml
val fittingSubgroup : budget -> t -> t
```

`fittingSubgroup bdg g` computes the Fitting subgroup `F(g)`.

### <a name="val-frattinisubgroup"></a>`frattiniSubgroup`

```sml
val frattiniSubgroup : budget -> t -> t
```

`frattiniSubgroup bdg g` computes the Frattini subgroup `Phi(g)`.

### <a name="val-complements"></a>`complements`

```sml
val complements : budget -> t * t -> t list
```

`complements bdg (g, n)` computes conjugacy class reps of complements of normal `n` in `g` via `H^1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n` is not normal in `g`.

**Equivalents** Magma V2.30 `Complements`.

### <a name="val-conjugacyclasses"></a>`conjugacyClasses`

```sml
val conjugacyClasses : budget -> t -> conj_class list
```

`conjugacyClasses bdg g` computes all conjugacy classes of `g` via Mecky-Neubuser lifting.

**Equivalents** Magma V2.30 `ConjugacyClasses`.

### <a name="val-isconjugate"></a>`isConjugate`

```sml
val isConjugate : budget -> t * elt * elt -> elt option
```

`isConjugate bdg (g, x, y)` finds `c in g` with `c^-1 * x * c = y`, or `NONE`.

### <a name="val-normalsubgroups"></a>`normalSubgroups`

```sml
val normalSubgroups : budget -> t -> subgroup_class list
```

`normalSubgroups bdg g` enumerates all normal subgroups of `g`.

### <a name="val-maximalsubgroups"></a>`maximalSubgroups`

```sml
val maximalSubgroups : budget -> t -> subgroup_class list
```

`maximalSubgroups bdg g` enumerates conjugacy classes of maximal subgroups of `g`.

### <a name="val-subgroups"></a>`subgroups`

```sml
val subgroups : budget -> {orderEqual : IntInf.int option, orderDividing : IntInf.int option} -> t -> subgroup_class list
```

`subgroups bdg opts g` enumerates conjugacy classes of subgroups of `g` matching `opts`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if count exceeds `#maxSubgroups bdg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroups.orderequal"></a>`orderEqual` | `IntInf.int option` |  |
| <a name="fld-subgroups.orderdividing"></a>`orderDividing` | `IntInf.int option` |  |

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : t * 'g RingCtx.group_ctx * 'g list -> (elt, 'g) MathMap.hom
```

`homFromImages (g, dst, images)` validates PC relations and constructs a homomorphism `g -> dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if images fail PC relations or count mismatches.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : budget -> t * t -> (elt, elt) MathMap.iso option
```

`isIsomorphic bdg (g1, g2)` tests isomorphism of finite soluble / `p`\-groups (Eick-Leedham-Green-O'Brien).

**Equivalents** Magma V2.30 `IsIsomorphic` on `GrpPC`.

### <a name="val-pgroupdescendants"></a>`pGroupDescendants`

```sml
val pGroupDescendants : budget -> {group : t, stepSize : int option, pClass : int option} -> t list
```

`pGroupDescendants bdg opts` computes immediate `p`\-group descendants via Newman-O'Brien `p`\-group generation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `#group opts` is not a `p`\-group.

**Equivalents** Magma V2.30 `Descendants`, `GeneratepGroups`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pgroupdescendants.group"></a>`group` | `t` |  |
| <a name="fld-pgroupdescendants.stepsize"></a>`stepSize` | `int option` |  |
| <a name="fld-pgroupdescendants.pclass"></a>`pClass` | `int option` |  |

---

<sub>Generated by runedoc from lib/math/group/pc\_group\_sig.sml; do not edit.</sub>
