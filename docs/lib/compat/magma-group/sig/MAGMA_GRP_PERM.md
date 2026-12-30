# signature MAGMA_GRP_PERM

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_PERM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 64 of 64 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_perm\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_perm_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_PERM
structure MagmaGrpPerm :> MAGMA_GRP_PERM where type grp = PermGroup.t and type bsgs = Bsgs.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpPerm`](../str/MagmaGrpPerm.md) | Magma V2.30 typed permutation group compatibility facade (`H65`), dispatching directly to `Bsgs`, `PermGroup`, `PermBacktrack`, and `PermSubgroups`. | [lib/compat/magma/group/magma\_grp\_perm.sml](../../../../../lib/compat/magma/group/magma_grp_perm.sml) |

Magma V2.30 typed permutation group compatibility facade (`H65`).

Wraps [`BSGS`](#val-bsgs), [`PERM_GROUP`](../../../math/group/sig/PERM_GROUP.md), [`PERM_BACKTRACK`](../../../math/group/sig/PERM_BACKTRACK.md), and [`PERM_SUBGROUPS`](../../../math/group/sig/PERM_SUBGROUPS.md) with
Magma V2.30 intrinsic names, tuple returns, and explicit option records.

**Equivalents** Magma V2.30 `H65` (`Permutation Groups`), [`PermutationGroup`](#val-permutationgroup),
[`SymmetricGroup`](#val-symmetricgroup), [`AlternatingGroup`](#val-alternatinggroup), [`CyclicGroup`](#val-cyclicgroup), [`DihedralGroup`](#val-dihedralgroup),
[`Order`](#val-order), [`Base`](#val-base), [`StrongGenerators`](#val-stronggenerators), [`Orbit`](#val-orbit), [`Orbits`](#val-orbits), [`IsTransitive`](#val-istransitive),
[`IsPrimitive`](#val-isprimitive), [`MinimalPartitions`](#val-minimalpartitions), `Stabilizer`, `Centralizer`,
[`Normalizer`](#val-normalizer), [`SylowSubgroup`](#val-sylowsubgroup), [`DerivedSeries`](#val-derivedseries), [`ConjugacyClasses`](#val-conjugacyclasses),
[`NormalSubgroups`](#val-normalsubgroups), [`MaximalSubgroups`](#val-maximalsubgroups), [`Subgroups`](#val-subgroups), [`SubgroupLattice`](#val-subgrouplattice),
[`IsIsomorphic`](#val-isisomorphic).

## Contents

[Types](#types) &middot;
[Constructors and BSGS](#constructors-and-bsgs) &middot;
[Inspection, orbits, blocks, and actions](#inspection-orbits-blocks-and-actions) &middot;
[Backtrack, series, conjugacy, subgroups, and products](#backtrack-series-conjugacy-subgroups-and-products)

## Interface

<pre>
signature MAGMA_GRP_PERM =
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
  type <a href="#type-grp">grp</a>
  type <a href="#type-bsgs">bsgs</a>
  type <a href="#type-block_system">block_system</a> = {
    <a href="#fld-block_system.blocks">blocks</a> : int list list,
    <a href="#fld-block_system.blockof">blockOf</a> : int vector
  }
  type <a href="#type-conj_class">conj_class</a> = {
    <a href="#fld-conj_class.rep">rep</a> : Perm.t,
    <a href="#fld-conj_class.order">order</a> : IntInf.int,
    <a href="#fld-conj_class.length">length</a> : IntInf.int,
    <a href="#fld-conj_class.centralizer">centralizer</a> : grp
  }
  type <a href="#type-subgroup_class">subgroup_class</a> = {
    <a href="#fld-subgroup_class.subgroup">subgroup</a> : grp,
    <a href="#fld-subgroup_class.order">order</a> : IntInf.int,
    <a href="#fld-subgroup_class.length">length</a> : IntInf.int
  }
  type <a href="#type-lattice_node">lattice_node</a> = {
    <a href="#fld-lattice_node.id">id</a> : int,
    <a href="#fld-lattice_node.subgroup">subgroup</a> : grp,
    <a href="#fld-lattice_node.order">order</a> : IntInf.int,
    <a href="#fld-lattice_node.classlength">classLength</a> : IntInf.int,
    <a href="#fld-lattice_node.parents">parents</a> : int list,
    <a href="#fld-lattice_node.children">children</a> : int list
  }
  val <a href="#val-permutationgroup">PermutationGroup</a> : budget -&gt; int * Perm.t list -&gt; grp
  val <a href="#val-randomschreier">RandomSchreier</a> : budget -&gt; int * Perm.t list * Random.gen -&gt; grp * Random.gen
  val <a href="#val-verify">Verify</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-symmetricgroup">SymmetricGroup</a> : int -&gt; grp
  val <a href="#val-alternatinggroup">AlternatingGroup</a> : int -&gt; grp
  val <a href="#val-cyclicgroup">CyclicGroup</a> : int -&gt; grp
  val <a href="#val-dihedralgroup">DihedralGroup</a> : int -&gt; grp
  val <a href="#val-elementaryabeliangroup">ElementaryAbelianGroup</a> : int * int -&gt; grp
  val <a href="#val-degree">Degree</a> : grp -&gt; int
  val <a href="#val-order">Order</a> : grp -&gt; IntInf.int
  val <a href="#val-generators">Generators</a> : grp -&gt; Perm.t list
  val <a href="#val-bsgs">BSGS</a> : grp -&gt; bsgs
  val <a href="#val-base">Base</a> : grp -&gt; int list
  val <a href="#val-stronggenerators">StrongGenerators</a> : grp -&gt; Perm.t list
  val <a href="#val-ismember">IsMember</a> : Perm.t * grp -&gt; bool
  val <a href="#val-index">Index</a> : grp * grp -&gt; IntInf.int
  val <a href="#val-random">Random</a> : grp * Random.gen -&gt; Perm.t * Random.gen
  val <a href="#val-orbit">Orbit</a> : grp * int -&gt; int list
  val <a href="#val-orbits">Orbits</a> : grp -&gt; int list list
  val <a href="#val-istransitive">IsTransitive</a> : grp -&gt; bool
  val <a href="#val-transitivity">Transitivity</a> : grp -&gt; int
  val <a href="#val-isprimitive">IsPrimitive</a> : grp -&gt; bool
  val <a href="#val-minimalpartitions">MinimalPartitions</a> : grp -&gt; block_system list
  val <a href="#val-orbitaction">OrbitAction</a> : budget -&gt; grp * int list -&gt; (Perm.t, Perm.t) MathMap.hom * grp * grp
  val <a href="#val-blocksaction">BlocksAction</a> : budget -&gt; grp * block_system -&gt; (Perm.t, Perm.t) MathMap.hom * grp * grp
  val <a href="#val-cosetaction">CosetAction</a> : budget -&gt; grp * grp -&gt; (Perm.t, Perm.t) MathMap.hom * grp * grp
  val <a href="#val-stabilizerpoint">StabilizerPoint</a> : budget -&gt; grp * int -&gt; grp
  val <a href="#val-stabilizerset">StabilizerSet</a> : budget -&gt; grp * int list -&gt; grp
  val <a href="#val-centralizerelt">CentralizerElt</a> : budget -&gt; grp * Perm.t -&gt; grp
  val <a href="#val-centralizersub">CentralizerSub</a> : budget -&gt; grp * grp -&gt; grp
  val <a href="#val-centre">Centre</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-normalizer">Normalizer</a> : budget -&gt; grp * grp -&gt; grp
  val <a href="#val-meet">Meet</a> : budget -&gt; grp * grp -&gt; grp
  val <a href="#val-isconjugate">IsConjugate</a> : budget -&gt; grp * Perm.t * Perm.t -&gt; bool * Perm.t option
  val <a href="#val-sylowsubgroup">SylowSubgroup</a> : budget -&gt; grp * IntInf.int -&gt; grp
  val <a href="#val-derivedsubgroup">DerivedSubgroup</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-derivedseries">DerivedSeries</a> : budget -&gt; grp -&gt; grp list
  val <a href="#val-lowercentralseries">LowerCentralSeries</a> : budget -&gt; grp -&gt; grp list
  val <a href="#val-uppercentralseries">UpperCentralSeries</a> : budget -&gt; grp -&gt; grp list
  val <a href="#val-solvableradical">SolvableRadical</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-fittingsubgroup">FittingSubgroup</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-frattinisubgroup">FrattiniSubgroup</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-socle">Socle</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-chiefseries">ChiefSeries</a> : budget -&gt; grp -&gt; grp list
  val <a href="#val-compositionfactors">CompositionFactors</a> : budget -&gt; grp -&gt; {<a href="#fld-compositionfactors.order">order</a> : IntInf.int, <a href="#fld-compositionfactors.name">name</a> : string, <a href="#fld-compositionfactors.degree">degree</a> : int} list
  val <a href="#val-conjugacyclasses">ConjugacyClasses</a> : budget -&gt; grp -&gt; conj_class list
  val <a href="#val-normalsubgroups">NormalSubgroups</a> : budget -&gt; grp -&gt; subgroup_class list
  val <a href="#val-maximalsubgroups">MaximalSubgroups</a> : budget -&gt; grp -&gt; subgroup_class list
  val <a href="#val-subgroups">Subgroups</a> :
      budget -&gt; {<a href="#fld-subgroups.orderequal">OrderEqual</a> : IntInf.int option, <a href="#fld-subgroups.orderdividing">OrderDividing</a> : IntInf.int option, <a href="#fld-subgroups.indexlimit">IndexLimit</a> : IntInf.int option}
      -&gt; grp -&gt; subgroup_class list
  val <a href="#val-subgrouplattice">SubgroupLattice</a> : budget -&gt; grp -&gt; lattice_node vector
  val <a href="#val-quotient">Quotient</a> : budget -&gt; grp * grp -&gt; grp * (Perm.t, Perm.t) MathMap.hom
  val <a href="#val-directproduct">DirectProduct</a> : budget -&gt; grp list -&gt; grp
  val <a href="#val-wreathproduct">WreathProduct</a> : budget -&gt; grp * grp -&gt; grp
  val <a href="#val-issoluble">IsSoluble</a> : budget -&gt; grp -&gt; bool
  val <a href="#val-isnilpotent">IsNilpotent</a> : budget -&gt; grp -&gt; bool
  val <a href="#val-issimple">IsSimple</a> : budget -&gt; grp -&gt; bool
  val <a href="#val-isisomorphic">IsIsomorphic</a> : budget -&gt; grp * grp -&gt; bool * (Perm.t, Perm.t) MathMap.iso option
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

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../../../math/group/sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Permutation group handle ([`PERM_GROUP.t`](../../../math/group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-bsgs"></a>`bsgs`

```sml
type bsgs
```

Base and strong generating set ([`BSGS.t`](../../../math/group/sig/BSGS.md#type-t), refined via `where type`).

### <a name="type-block_system"></a>`block_system`

```sml
type block_system = {
  blocks : int list list,
  blockOf : int vector
}
```

Block system matching [`PERM_GROUP.block_system`](../../../math/group/sig/PERM_GROUP.md#type-block_system).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-block_system.blocks"></a>`blocks` | `int list list` |  |
| <a name="fld-block_system.blockof"></a>`blockOf` | `int vector` |  |

### <a name="type-conj_class"></a>`conj_class`

```sml
type conj_class = {
  rep : Perm.t,
  order : IntInf.int,
  length : IntInf.int,
  centralizer : grp
}
```

Conjugacy class entry matching [`PERM_SUBGROUPS.conj_class`](../../../math/group/sig/PERM_SUBGROUPS.md#type-conj_class).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conj_class.rep"></a>`rep` | `Perm.t` |  |
| <a name="fld-conj_class.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-conj_class.length"></a>`length` | `IntInf.int` |  |
| <a name="fld-conj_class.centralizer"></a>`centralizer` | `grp` |  |

### <a name="type-subgroup_class"></a>`subgroup_class`

```sml
type subgroup_class = {
  subgroup : grp,
  order : IntInf.int,
  length : IntInf.int
}
```

Subgroup class entry matching [`PERM_SUBGROUPS.subgroup_class`](../../../math/group/sig/PERM_SUBGROUPS.md#type-subgroup_class).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup_class.subgroup"></a>`subgroup` | `grp` |  |
| <a name="fld-subgroup_class.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-subgroup_class.length"></a>`length` | `IntInf.int` |  |

### <a name="type-lattice_node"></a>`lattice_node`

```sml
type lattice_node = {
  id : int,
  subgroup : grp,
  order : IntInf.int,
  classLength : IntInf.int,
  parents : int list,
  children : int list
}
```

Subgroup lattice node matching [`PERM_SUBGROUPS.lattice_node`](../../../math/group/sig/PERM_SUBGROUPS.md#type-lattice_node).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lattice_node.id"></a>`id` | `int` |  |
| <a name="fld-lattice_node.subgroup"></a>`subgroup` | `grp` |  |
| <a name="fld-lattice_node.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-lattice_node.classlength"></a>`classLength` | `IntInf.int` |  |
| <a name="fld-lattice_node.parents"></a>`parents` | `int list` |  |
| <a name="fld-lattice_node.children"></a>`children` | `int list` |  |

## Constructors and BSGS

### <a name="val-permutationgroup"></a>`PermutationGroup`

```sml
val PermutationGroup : budget -> int * Perm.t list -> grp
```

`PermutationGroup bdg (deg, gens)` constructs a verified permutation group on `{1, ..., deg}`.

### <a name="val-randomschreier"></a>`RandomSchreier`

```sml
val RandomSchreier : budget -> int * Perm.t list * Random.gen -> grp * Random.gen
```

`RandomSchreier bdg (deg, gens, rng)` builds an unverified `Probable` permutation group.

### <a name="val-verify"></a>`Verify`

```sml
val Verify : budget -> grp -> grp
```

`Verify bdg g` upgrades `g` to [`MathError.Proven`](../../../math/algebra/sig/MATH_ERROR.md#con-proven) via exact Sims verification.

### <a name="val-symmetricgroup"></a>`SymmetricGroup`

```sml
val SymmetricGroup : int -> grp
```

`SymmetricGroup n` constructs `S_n`.

### <a name="val-alternatinggroup"></a>`AlternatingGroup`

```sml
val AlternatingGroup : int -> grp
```

`AlternatingGroup n` constructs `A_n`.

### <a name="val-cyclicgroup"></a>`CyclicGroup`

```sml
val CyclicGroup : int -> grp
```

`CyclicGroup n` constructs `C_n`.

### <a name="val-dihedralgroup"></a>`DihedralGroup`

```sml
val DihedralGroup : int -> grp
```

`DihedralGroup n` constructs `D_n` of order `2*n`.

### <a name="val-elementaryabeliangroup"></a>`ElementaryAbelianGroup`

```sml
val ElementaryAbelianGroup : int * int -> grp
```

`ElementaryAbelianGroup (p, k)` constructs `(C_p)^k`.

## Inspection, orbits, blocks, and actions

### <a name="val-degree"></a>`Degree`

```sml
val Degree : grp -> int
```

`Degree g` returns the degree `n`.

### <a name="val-order"></a>`Order`

```sml
val Order : grp -> IntInf.int
```

`Order g` returns `|g|`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : grp -> Perm.t list
```

`Generators g` returns the defining generators of `g`.

### <a name="val-bsgs"></a>`BSGS`

```sml
val BSGS : grp -> bsgs
```

`BSGS g` returns the underlying [`bsgs`](#type-bsgs) of `g`.

### <a name="val-base"></a>`Base`

```sml
val Base : grp -> int list
```

`Base g` returns the base points of `g`.

### <a name="val-stronggenerators"></a>`StrongGenerators`

```sml
val StrongGenerators : grp -> Perm.t list
```

`StrongGenerators g` returns the strong generating set of `g`.

### <a name="val-ismember"></a>`IsMember`

```sml
val IsMember : Perm.t * grp -> bool
```

`IsMember (p, g)` tests `p in g`.

### <a name="val-index"></a>`Index`

```sml
val Index : grp * grp -> IntInf.int
```

`Index (g, h)` returns `[g : h]`.

### <a name="val-random"></a>`Random`

```sml
val Random : grp * Random.gen -> Perm.t * Random.gen
```

`Random (g, rng)` samples a uniform random element of `g`.

### <a name="val-orbit"></a>`Orbit`

```sml
val Orbit : grp * int -> int list
```

`Orbit (g, pt)` returns the orbit `pt^g`.

### <a name="val-orbits"></a>`Orbits`

```sml
val Orbits : grp -> int list list
```

`Orbits g` partitions `{1, ..., n}` into orbits of `g`.

### <a name="val-istransitive"></a>`IsTransitive`

```sml
val IsTransitive : grp -> bool
```

`IsTransitive g` tests transitivity of `g`.

### <a name="val-transitivity"></a>`Transitivity`

```sml
val Transitivity : grp -> int
```

`Transitivity g` returns the exact transitivity degree of `g`.

### <a name="val-isprimitive"></a>`IsPrimitive`

```sml
val IsPrimitive : grp -> bool
```

`IsPrimitive g` tests primitivity of `g`.

### <a name="val-minimalpartitions"></a>`MinimalPartitions`

```sml
val MinimalPartitions : grp -> block_system list
```

`MinimalPartitions g` returns minimal nontrivial block systems of transitive `g`.

### <a name="val-orbitaction"></a>`OrbitAction`

```sml
val OrbitAction : budget -> grp * int list -> (Perm.t, Perm.t) MathMap.hom * grp * grp
```

`OrbitAction bdg (g, orb)` returns `(hom, image, kernel)` for action on `orb`.

### <a name="val-blocksaction"></a>`BlocksAction`

```sml
val BlocksAction : budget -> grp * block_system -> (Perm.t, Perm.t) MathMap.hom * grp * grp
```

`BlocksAction bdg (g, bs)` returns `(hom, image, kernel)` for action on blocks `bs`.

### <a name="val-cosetaction"></a>`CosetAction`

```sml
val CosetAction : budget -> grp * grp -> (Perm.t, Perm.t) MathMap.hom * grp * grp
```

`CosetAction bdg (g, h)` returns `(hom, image, kernel)` for right coset action on `h\g`.

## Backtrack, series, conjugacy, subgroups, and products

### <a name="val-stabilizerpoint"></a>`StabilizerPoint`

```sml
val StabilizerPoint : budget -> grp * int -> grp
```

`StabilizerPoint bdg (g, pt)` returns the point stabilizer `g_pt`.

### <a name="val-stabilizerset"></a>`StabilizerSet`

```sml
val StabilizerSet : budget -> grp * int list -> grp
```

`StabilizerSet bdg (g, pts)` returns the setwise stabilizer of `pts` in `g`.

### <a name="val-centralizerelt"></a>`CentralizerElt`

```sml
val CentralizerElt : budget -> grp * Perm.t -> grp
```

`CentralizerElt bdg (g, x)` returns `C_g(x)`.

### <a name="val-centralizersub"></a>`CentralizerSub`

```sml
val CentralizerSub : budget -> grp * grp -> grp
```

`CentralizerSub bdg (g, h)` returns `C_g(h)`.

### <a name="val-centre"></a>`Centre`

```sml
val Centre : budget -> grp -> grp
```

`Centre bdg g` returns `Z(g)`.

### <a name="val-normalizer"></a>`Normalizer`

```sml
val Normalizer : budget -> grp * grp -> grp
```

`Normalizer bdg (g, h)` returns `N_g(h)`.

### <a name="val-meet"></a>`Meet`

```sml
val Meet : budget -> grp * grp -> grp
```

`Meet bdg (g, h)` returns `g cap h`.

### <a name="val-isconjugate"></a>`IsConjugate`

```sml
val IsConjugate : budget -> grp * Perm.t * Perm.t -> bool * Perm.t option
```

`IsConjugate bdg (g, x, y)` returns `(true, SOME c)` with `c^-1 * x * c = y`, else `(false, NONE)`.

### <a name="val-sylowsubgroup"></a>`SylowSubgroup`

```sml
val SylowSubgroup : budget -> grp * IntInf.int -> grp
```

`SylowSubgroup bdg (g, p)` computes a Sylow `p`\-subgroup of `g`.

### <a name="val-derivedsubgroup"></a>`DerivedSubgroup`

```sml
val DerivedSubgroup : budget -> grp -> grp
```

`DerivedSubgroup bdg g` returns `[g, g]`.

### <a name="val-derivedseries"></a>`DerivedSeries`

```sml
val DerivedSeries : budget -> grp -> grp list
```

`DerivedSeries bdg g` returns `[g, g', ...]`.

### <a name="val-lowercentralseries"></a>`LowerCentralSeries`

```sml
val LowerCentralSeries : budget -> grp -> grp list
```

`LowerCentralSeries bdg g` returns the lower central series of `g`.

### <a name="val-uppercentralseries"></a>`UpperCentralSeries`

```sml
val UpperCentralSeries : budget -> grp -> grp list
```

`UpperCentralSeries bdg g` returns the upper central series of `g`.

### <a name="val-solvableradical"></a>`SolvableRadical`

```sml
val SolvableRadical : budget -> grp -> grp
```

`SolvableRadical bdg g` returns `O_infinity(g)`.

### <a name="val-fittingsubgroup"></a>`FittingSubgroup`

```sml
val FittingSubgroup : budget -> grp -> grp
```

`FittingSubgroup bdg g` returns `F(g)`.

### <a name="val-frattinisubgroup"></a>`FrattiniSubgroup`

```sml
val FrattiniSubgroup : budget -> grp -> grp
```

`FrattiniSubgroup bdg g` returns `Phi(g)`.

### <a name="val-socle"></a>`Socle`

```sml
val Socle : budget -> grp -> grp
```

`Socle bdg g` returns `Soc(g)`.

### <a name="val-chiefseries"></a>`ChiefSeries`

```sml
val ChiefSeries : budget -> grp -> grp list
```

`ChiefSeries bdg g` returns a chief series of `g`.

### <a name="val-compositionfactors"></a>`CompositionFactors`

```sml
val CompositionFactors : budget -> grp -> {order : IntInf.int, name : string, degree : int} list
```

`CompositionFactors bdg g` returns `(order, name, degree)` composition factor descriptors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositionfactors.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-compositionfactors.name"></a>`name` | `string` |  |
| <a name="fld-compositionfactors.degree"></a>`degree` | `int` |  |

### <a name="val-conjugacyclasses"></a>`ConjugacyClasses`

```sml
val ConjugacyClasses : budget -> grp -> conj_class list
```

`ConjugacyClasses bdg g` computes all conjugacy classes of `g`.

### <a name="val-normalsubgroups"></a>`NormalSubgroups`

```sml
val NormalSubgroups : budget -> grp -> subgroup_class list
```

`NormalSubgroups bdg g` returns all normal subgroups of `g`.

### <a name="val-maximalsubgroups"></a>`MaximalSubgroups`

```sml
val MaximalSubgroups : budget -> grp -> subgroup_class list
```

`MaximalSubgroups bdg g` returns conjugacy classes of maximal subgroups of `g`.

### <a name="val-subgroups"></a>`Subgroups`

```sml
val Subgroups :
    budget -> {OrderEqual : IntInf.int option, OrderDividing : IntInf.int option, IndexLimit : IntInf.int option}
    -> grp -> subgroup_class list
```

`Subgroups bdg opts g` enumerates conjugacy classes of subgroups matching `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroups.orderequal"></a>`OrderEqual` | `IntInf.int option` |  |
| <a name="fld-subgroups.orderdividing"></a>`OrderDividing` | `IntInf.int option` |  |
| <a name="fld-subgroups.indexlimit"></a>`IndexLimit` | `IntInf.int option` |  |

### <a name="val-subgrouplattice"></a>`SubgroupLattice`

```sml
val SubgroupLattice : budget -> grp -> lattice_node vector
```

`SubgroupLattice bdg g` returns the subgroup lattice Hasse diagram of `g`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : budget -> grp * grp -> grp * (Perm.t, Perm.t) MathMap.hom
```

`Quotient bdg (g, n)` returns `(quot, hom)` for `g / n`.

### <a name="val-directproduct"></a>`DirectProduct`

```sml
val DirectProduct : budget -> grp list -> grp
```

`DirectProduct bdg gs` builds the direct product of `gs`.

### <a name="val-wreathproduct"></a>`WreathProduct`

```sml
val WreathProduct : budget -> grp * grp -> grp
```

`WreathProduct bdg (g, h)` builds the imprimitive wreath product `g wr h`.

### <a name="val-issoluble"></a>`IsSoluble`

```sml
val IsSoluble : budget -> grp -> bool
```

`IsSoluble bdg g` tests whether `g` is soluble.

### <a name="val-isnilpotent"></a>`IsNilpotent`

```sml
val IsNilpotent : budget -> grp -> bool
```

`IsNilpotent bdg g` tests whether `g` is nilpotent.

### <a name="val-issimple"></a>`IsSimple`

```sml
val IsSimple : budget -> grp -> bool
```

`IsSimple bdg g` tests whether `g` is simple.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : budget -> grp * grp -> bool * (Perm.t, Perm.t) MathMap.iso option
```

`IsIsomorphic bdg (g1, g2)` returns `(true, SOME iso)` iff `g1` and `g2` are isomorphic.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_perm\_sig.sml; do not edit.</sub>
