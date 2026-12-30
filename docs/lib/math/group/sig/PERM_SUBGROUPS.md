# signature PERM_SUBGROUPS

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **PERM_SUBGROUPS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/group/perm\_subgroups\_sig.sml](../../../../../lib/math/group/perm_subgroups_sig.sml) |

## Synopsis

```sml
signature PERM_SUBGROUPS
structure PermSubgroups :> PERM_SUBGROUPS where type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PermSubgroups`](../str/PermSubgroups.md) | Structural series, solvable radical, Fitting and Frattini subgroups, socle, chief and composition series with simple group naming, Cannon-Holt-Slattery conjugacy classes, Cannon-Cox-Holt normal subgroups, maximal subgroups, cyclic-extension subgroup lattice, and exact group isomorphism (`H65`). | [lib/math/group/perm\_subgroups.sml](../../../../../lib/math/group/perm_subgroups.sml) |

Structural series, radical, socle, conjugacy classes, normal/maximal
subgroups, and subgroup lattices for permutation groups (`H65`).

Implements derived, central, chief, and composition series, solvable
radical, Cannon-Holt-Slattery conjugacy classes, Cannon-Cox-Holt normal
subgroups, O'Nan-Scott maximal subgroups, cyclic-extension lattices, and isomorphism.

**Equivalents** Magma V2.30 `DerivedSeries`, `LowerCentralSeries`,
`UpperCentralSeries`, `SolvableRadical`, `FittingSubgroup`,
`FrattiniSubgroup`, `Socle`, `ChiefSeries`, `CompositionFactors`,
`ConjugacyClasses`, `NormalSubgroups`, `MaximalSubgroups`, `Subgroups`,
`SubgroupLattice`, `IsIsomorphic`.

## Contents

[Types](#types) &middot;
[Characteristic series, radical, socle, and structural predicates](#characteristic-series-radical-socle-and-structural-predicates) &middot;
[Conjugacy classes, subgroups, lattice, and isomorphism](#conjugacy-classes-subgroups-lattice-and-isomorphism)

## Interface

<pre>
signature PERM_SUBGROUPS =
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
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-conj_class">conj_class</a> = {
    <a href="#fld-conj_class.rep">rep</a> : Perm.t,
    <a href="#fld-conj_class.order">order</a> : IntInf.int,
    <a href="#fld-conj_class.length">length</a> : IntInf.int,
    <a href="#fld-conj_class.centralizer">centralizer</a> : perm_group
  }
  type <a href="#type-subgroup_class">subgroup_class</a> = {
    <a href="#fld-subgroup_class.subgroup">subgroup</a> : perm_group,
    <a href="#fld-subgroup_class.order">order</a> : IntInf.int,
    <a href="#fld-subgroup_class.length">length</a> : IntInf.int
  }
  type <a href="#type-comp_factor">comp_factor</a> = {
    <a href="#fld-comp_factor.order">order</a> : IntInf.int,
    <a href="#fld-comp_factor.name">name</a> : string,
    <a href="#fld-comp_factor.degree">degree</a> : int
  }
  type <a href="#type-subgroup_filter">subgroup_filter</a> = {
    <a href="#fld-subgroup_filter.orderequal">orderEqual</a> : IntInf.int option,
    <a href="#fld-subgroup_filter.orderdividing">orderDividing</a> : IntInf.int option,
    <a href="#fld-subgroup_filter.ordermultipleof">orderMultipleOf</a> : IntInf.int option,
    <a href="#fld-subgroup_filter.indexlimit">indexLimit</a> : IntInf.int option
  }
  type <a href="#type-lattice_node">lattice_node</a> = {
    <a href="#fld-lattice_node.id">id</a> : int,
    <a href="#fld-lattice_node.subgroup">subgroup</a> : perm_group,
    <a href="#fld-lattice_node.order">order</a> : IntInf.int,
    <a href="#fld-lattice_node.classlength">classLength</a> : IntInf.int,
    <a href="#fld-lattice_node.parents">parents</a> : int list,
    <a href="#fld-lattice_node.children">children</a> : int list
  }
  val <a href="#val-derivedsubgroup">derivedSubgroup</a> : budget -&gt; perm_group -&gt; perm_group
  val <a href="#val-derivedseries">derivedSeries</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-lowercentralseries">lowerCentralSeries</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-uppercentralseries">upperCentralSeries</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-issolvable">isSolvable</a> : budget -&gt; perm_group -&gt; bool
  val <a href="#val-isnilpotent">isNilpotent</a> : budget -&gt; perm_group -&gt; bool
  val <a href="#val-isperfect">isPerfect</a> : budget -&gt; perm_group -&gt; bool
  val <a href="#val-issimple">isSimple</a> : budget -&gt; perm_group -&gt; bool
  val <a href="#val-isalmostsimple">isAlmostSimple</a> : budget -&gt; perm_group -&gt; bool
  val <a href="#val-iselementaryabelian">isElementaryAbelian</a> : budget -&gt; perm_group -&gt; bool
  val <a href="#val-exponent">exponent</a> : budget -&gt; perm_group -&gt; IntInf.int
  val <a href="#val-abelianquotient">abelianQuotient</a> : budget -&gt; perm_group -&gt; {<a href="#fld-abelianquotient.quot">quot</a> : AbelianGroup.t, <a href="#fld-abelianquotient.hom">hom</a> : (Perm.t, AbelianGroup.elt) MathMap.hom}
  val <a href="#val-solvableradical">solvableRadical</a> : budget -&gt; perm_group -&gt; perm_group
  val <a href="#val-fittingsubgroup">fittingSubgroup</a> : budget -&gt; perm_group -&gt; perm_group
  val <a href="#val-frattinisubgroup">frattiniSubgroup</a> : budget -&gt; perm_group -&gt; perm_group
  val <a href="#val-socle">socle</a> : budget -&gt; perm_group -&gt; perm_group
  val <a href="#val-soclefactors">socleFactors</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-pcore">pCore</a> : budget -&gt; perm_group * IntInf.int -&gt; perm_group
  val <a href="#val-core">core</a> : budget -&gt; perm_group * perm_group -&gt; perm_group
  val <a href="#val-chiefseries">chiefSeries</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-chieffactors">chiefFactors</a> : budget -&gt; perm_group -&gt; comp_factor list
  val <a href="#val-compositionseries">compositionSeries</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-compositionfactors">compositionFactors</a> : budget -&gt; perm_group -&gt; comp_factor list
  val <a href="#val-conjugacyclasses">conjugacyClasses</a> : budget -&gt; perm_group -&gt; conj_class list
  val <a href="#val-classmap">classMap</a> : budget -&gt; perm_group * conj_class list -&gt; Perm.t -&gt; int
  val <a href="#val-normalsubgroups">normalSubgroups</a> : budget -&gt; perm_group -&gt; subgroup_class list
  val <a href="#val-minimalnormalsubgroups">minimalNormalSubgroups</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-maximalnormalsubgroups">maximalNormalSubgroups</a> : budget -&gt; perm_group -&gt; perm_group list
  val <a href="#val-maximalsubgroups">maximalSubgroups</a> : budget -&gt; perm_group -&gt; subgroup_class list
  val <a href="#val-subgroups">subgroups</a> : budget -&gt; subgroup_filter -&gt; perm_group -&gt; subgroup_class list
  val <a href="#val-subgrouplattice">subgroupLattice</a> : budget -&gt; perm_group -&gt; lattice_node vector
  val <a href="#val-isisomorphic">isIsomorphic</a> : budget -&gt; perm_group * perm_group -&gt; (Perm.t, Perm.t) MathMap.iso option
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

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-conj_class"></a>`conj_class`

```sml
type conj_class = {
  rep : Perm.t,
  order : IntInf.int,
  length : IntInf.int,
  centralizer : perm_group
}
```

Conjugacy class record with representative, element order, class size, and centralizer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conj_class.rep"></a>`rep` | `Perm.t` |  |
| <a name="fld-conj_class.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-conj_class.length"></a>`length` | `IntInf.int` |  |
| <a name="fld-conj_class.centralizer"></a>`centralizer` | `perm_group` |  |

### <a name="type-subgroup_class"></a>`subgroup_class`

```sml
type subgroup_class = {
  subgroup : perm_group,
  order : IntInf.int,
  length : IntInf.int
}
```

Conjugacy class of subgroups with representative, subgroup order, and class length.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup_class.subgroup"></a>`subgroup` | `perm_group` |  |
| <a name="fld-subgroup_class.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-subgroup_class.length"></a>`length` | `IntInf.int` |  |

### <a name="type-comp_factor"></a>`comp_factor`

```sml
type comp_factor = {
  order : IntInf.int,
  name : string,
  degree : int
}
```

Composition or chief factor summary naming the simple isomorphism type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-comp_factor.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-comp_factor.name"></a>`name` | `string` |  |
| <a name="fld-comp_factor.degree"></a>`degree` | `int` |  |

### <a name="type-subgroup_filter"></a>`subgroup_filter`

```sml
type subgroup_filter = {
  orderEqual : IntInf.int option,
  orderDividing : IntInf.int option,
  orderMultipleOf : IntInf.int option,
  indexLimit : IntInf.int option
}
```

Filter criteria for bounded subgroup enumeration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup_filter.orderequal"></a>`orderEqual` | `IntInf.int option` |  |
| <a name="fld-subgroup_filter.orderdividing"></a>`orderDividing` | `IntInf.int option` |  |
| <a name="fld-subgroup_filter.ordermultipleof"></a>`orderMultipleOf` | `IntInf.int option` |  |
| <a name="fld-subgroup_filter.indexlimit"></a>`indexLimit` | `IntInf.int option` |  |

### <a name="type-lattice_node"></a>`lattice_node`

```sml
type lattice_node = {
  id : int,
  subgroup : perm_group,
  order : IntInf.int,
  classLength : IntInf.int,
  parents : int list,
  children : int list
}
```

Node in the Hasse diagram of the subgroup lattice of `g` (up to conjugacy).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lattice_node.id"></a>`id` | `int` |  |
| <a name="fld-lattice_node.subgroup"></a>`subgroup` | `perm_group` |  |
| <a name="fld-lattice_node.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-lattice_node.classlength"></a>`classLength` | `IntInf.int` |  |
| <a name="fld-lattice_node.parents"></a>`parents` | `int list` |  |
| <a name="fld-lattice_node.children"></a>`children` | `int list` |  |

## Characteristic series, radical, socle, and structural predicates

### <a name="val-derivedsubgroup"></a>`derivedSubgroup`

```sml
val derivedSubgroup : budget -> perm_group -> perm_group
```

`derivedSubgroup bdg g` computes the commutator subgroup `g' = [g, g]`.

**Equivalents** Magma V2.30 `DerivedSubgroup`.

### <a name="val-derivedseries"></a>`derivedSeries`

```sml
val derivedSeries : budget -> perm_group -> perm_group list
```

`derivedSeries bdg g` returns the descending derived series `[g, g', g'', ...]`.

**Equivalents** Magma V2.30 `DerivedSeries`.

### <a name="val-lowercentralseries"></a>`lowerCentralSeries`

```sml
val lowerCentralSeries : budget -> perm_group -> perm_group list
```

`lowerCentralSeries bdg g` returns `[g, [g, g], [[g, g], g], ...]`.

**Equivalents** Magma V2.30 `LowerCentralSeries`.

### <a name="val-uppercentralseries"></a>`upperCentralSeries`

```sml
val upperCentralSeries : budget -> perm_group -> perm_group list
```

`upperCentralSeries bdg g` returns `[1, Z(g), Z_2(g), ...]`.

**Equivalents** Magma V2.30 `UpperCentralSeries`.

### <a name="val-issolvable"></a>`isSolvable`

```sml
val isSolvable : budget -> perm_group -> bool
```

`isSolvable bdg g` returns `true` iff `g` is solvable.

**Equivalents** Magma V2.30 `IsSoluble`, `IsSolvable`.

### <a name="val-isnilpotent"></a>`isNilpotent`

```sml
val isNilpotent : budget -> perm_group -> bool
```

`isNilpotent bdg g` returns `true` iff `g` is nilpotent.

**Equivalents** Magma V2.30 `IsNilpotent`.

### <a name="val-isperfect"></a>`isPerfect`

```sml
val isPerfect : budget -> perm_group -> bool
```

`isPerfect bdg g` returns `true` iff `g = [g, g]`.

**Equivalents** Magma V2.30 `IsPerfect`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : budget -> perm_group -> bool
```

`isSimple bdg g` returns `true` iff `g` is nontrivial and has no proper nontrivial normal subgroup.

**Equivalents** Magma V2.30 `IsSimple`.

### <a name="val-isalmostsimple"></a>`isAlmostSimple`

```sml
val isAlmostSimple : budget -> perm_group -> bool
```

`isAlmostSimple bdg g` returns `true` iff `Soc(g)` is non-abelian simple and `C_g(Soc(g)) = 1`.

**Equivalents** Magma V2.30 `IsAlmostSimple`.

### <a name="val-iselementaryabelian"></a>`isElementaryAbelian`

```sml
val isElementaryAbelian : budget -> perm_group -> bool
```

`isElementaryAbelian bdg g` returns `true` iff `g` is an elementary abelian `p`\-group.

### <a name="val-exponent"></a>`exponent`

```sml
val exponent : budget -> perm_group -> IntInf.int
```

`exponent bdg g` computes the exact exponent `lcm_{x in g} order(x)`.

**Equivalents** Magma V2.30 `Exponent`.

### <a name="val-abelianquotient"></a>`abelianQuotient`

```sml
val abelianQuotient : budget -> perm_group -> {quot : AbelianGroup.t, hom : (Perm.t, AbelianGroup.elt) MathMap.hom}
```

`abelianQuotient bdg g` returns `g / g'` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) with quotient homomorphism.

**Equivalents** Magma V2.30 `AbelianQuotient`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abelianquotient.quot"></a>`quot` | `AbelianGroup.t` |  |
| <a name="fld-abelianquotient.hom"></a>`hom` | `(Perm.t, AbelianGroup.elt) MathMap.hom` |  |

### <a name="val-solvableradical"></a>`solvableRadical`

```sml
val solvableRadical : budget -> perm_group -> perm_group
```

`solvableRadical bdg g` computes the largest normal solvable subgroup `O_infinity(g)`.

**Equivalents** Magma V2.30 `Radical`, `SolvableRadical`.

### <a name="val-fittingsubgroup"></a>`fittingSubgroup`

```sml
val fittingSubgroup : budget -> perm_group -> perm_group
```

`fittingSubgroup bdg g` computes the largest normal nilpotent subgroup `F(g)`.

**Equivalents** Magma V2.30 `FittingSubgroup`.

### <a name="val-frattinisubgroup"></a>`frattiniSubgroup`

```sml
val frattiniSubgroup : budget -> perm_group -> perm_group
```

`frattiniSubgroup bdg g` computes the intersection `Phi(g)` of all maximal subgroups of `g`.

**Equivalents** Magma V2.30 `FrattiniSubgroup`.

### <a name="val-socle"></a>`socle`

```sml
val socle : budget -> perm_group -> perm_group
```

`socle bdg g` computes the subgroup generated by all minimal normal subgroups of `g`.

**Equivalents** Magma V2.30 `Socle`.

### <a name="val-soclefactors"></a>`socleFactors`

```sml
val socleFactors : budget -> perm_group -> perm_group list
```

`socleFactors bdg g` returns the simple direct factors of `socle bdg g`.

**Equivalents** Magma V2.30 `SocleFactors`.

### <a name="val-pcore"></a>`pCore`

```sml
val pCore : budget -> perm_group * IntInf.int -> perm_group
```

`pCore bdg (g, p)` computes the largest normal `p`\-subgroup `O_p(g)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 [`pCore`](#val-pcore).

### <a name="val-core"></a>`core`

```sml
val core : budget -> perm_group * perm_group -> perm_group
```

`core bdg (g, h)` computes the largest normal subgroup of `g` contained in `h`.

**Equivalents** Magma V2.30 `Core`.

### <a name="val-chiefseries"></a>`chiefSeries`

```sml
val chiefSeries : budget -> perm_group -> perm_group list
```

`chiefSeries bdg g` computes a chief series descending from `g` to `1`.

**Equivalents** Magma V2.30 `ChiefSeries`.

### <a name="val-chieffactors"></a>`chiefFactors`

```sml
val chiefFactors : budget -> perm_group -> comp_factor list
```

`chiefFactors bdg g` returns the isomorphism-type summaries of the chief factors of `g`.

**Equivalents** Magma V2.30 `ChiefFactors`.

### <a name="val-compositionseries"></a>`compositionSeries`

```sml
val compositionSeries : budget -> perm_group -> perm_group list
```

`compositionSeries bdg g` computes a composition series descending from `g` to `1`.

**Equivalents** Magma V2.30 `CompositionSeries`.

### <a name="val-compositionfactors"></a>`compositionFactors`

```sml
val compositionFactors : budget -> perm_group -> comp_factor list
```

`compositionFactors bdg g` returns the simple composition factors of `g`.

**Equivalents** Magma V2.30 `CompositionFactors`.

## Conjugacy classes, subgroups, lattice, and isomorphism

### <a name="val-conjugacyclasses"></a>`conjugacyClasses`

```sml
val conjugacyClasses : budget -> perm_group -> conj_class list
```

`conjugacyClasses bdg g` computes all conjugacy classes of `g` via Cannon-Holt-Slattery lifting.

**Equivalents** Magma V2.30 `ConjugacyClasses`, `Classes`.

### <a name="val-classmap"></a>`classMap`

```sml
val classMap : budget -> perm_group * conj_class list -> Perm.t -> int
```

`classMap bdg (g, classes)` returns a function mapping any `x in g` to its 0-based index in `classes`.

**Equivalents** Magma V2.30 `ClassMap`.

### <a name="val-normalsubgroups"></a>`normalSubgroups`

```sml
val normalSubgroups : budget -> perm_group -> subgroup_class list
```

`normalSubgroups bdg g` computes all normal subgroups of `g` via Cannon-Cox-Holt lifting.

**Equivalents** Magma V2.30 `NormalSubgroups`.

### <a name="val-minimalnormalsubgroups"></a>`minimalNormalSubgroups`

```sml
val minimalNormalSubgroups : budget -> perm_group -> perm_group list
```

`minimalNormalSubgroups bdg g` returns all minimal nontrivial normal subgroups of `g`.

**Equivalents** Magma V2.30 `MinimalNormalSubgroups`.

### <a name="val-maximalnormalsubgroups"></a>`maximalNormalSubgroups`

```sml
val maximalNormalSubgroups : budget -> perm_group -> perm_group list
```

`maximalNormalSubgroups bdg g` returns all maximal proper normal subgroups of `g`.

**Equivalents** Magma V2.30 `MaximalNormalSubgroups`.

### <a name="val-maximalsubgroups"></a>`maximalSubgroups`

```sml
val maximalSubgroups : budget -> perm_group -> subgroup_class list
```

`maximalSubgroups bdg g` computes conjugacy class reps of maximal subgroups via O'Nan-Scott reduction.

**Equivalents** Magma V2.30 `MaximalSubgroups`.

### <a name="val-subgroups"></a>`subgroups`

```sml
val subgroups : budget -> subgroup_filter -> perm_group -> subgroup_class list
```

`subgroups bdg filter g` enumerates conjugacy classes of subgroups matching `filter` via cyclic extension.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the count exceeds `#maxSubgroups bdg`.

**Equivalents** Magma V2.30 `Subgroups`.

### <a name="val-subgrouplattice"></a>`subgroupLattice`

```sml
val subgroupLattice : budget -> perm_group -> lattice_node vector
```

`subgroupLattice bdg g` builds the full Hasse diagram of subgroup conjugacy classes of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the subgroup count exceeds `#maxSubgroups bdg`.

**Equivalents** Magma V2.30 `SubgroupLattice`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : budget -> perm_group * perm_group -> (Perm.t, Perm.t) MathMap.iso option
```

`isIsomorphic bdg (g1, g2)` searches for an exact isomorphism `g1 -> g2`, returning `SOME iso` or `NONE`.

**Equivalents** Magma V2.30 `IsIsomorphic`.

---

<sub>Generated by runedoc from lib/math/group/perm\_subgroups\_sig.sml; do not edit.</sub>
