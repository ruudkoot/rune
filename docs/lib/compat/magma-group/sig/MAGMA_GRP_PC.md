# signature MAGMA_GRP_PC

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_PC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_pc\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_pc_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_PC
structure MagmaGrpPC :> MAGMA_GRP_PC where type grp = PcGroup.t and type elt = PcGroup.elt and type perm_grp = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpPC`](../str/MagmaGrpPC.md) | Magma V2.30 finite soluble PC group compatibility facade (`H70`). | [lib/compat/magma/group/magma\_grp\_pc.sml](../../../../../lib/compat/magma/group/magma_grp_pc.sml) |

Magma V2.30 finite soluble PC group compatibility facade (`H70`).

**Equivalents** Magma V2.30 `H70` (`Finite Soluble Groups`), [`PolycyclicGroup`](#val-polycyclicgroup),
[`PCGroup`](#val-pcgroup), [`SpecialPresentation`](#val-specialpresentation), [`HallSubgroup`](#val-hallsubgroup), [`SylowBasis`](#val-sylowbasis),
[`CarterSubgroup`](#val-cartersubgroup), [`Complements`](#val-complements), [`ConjugacyClasses`](#val-conjugacyclasses), [`IsIsomorphic`](#val-isisomorphic),
[`Descendants`](#val-descendants).

## Interface

<pre>
signature MAGMA_GRP_PC =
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
  type <a href="#type-grp">grp</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-perm_grp">perm_grp</a>
  val <a href="#val-polycyclicgroup">PolycyclicGroup</a> : budget -&gt; presentation -&gt; grp
  val <a href="#val-pcgroup">PCGroup</a> : budget -&gt; perm_grp -&gt; grp * (Perm.t, elt) MathMap.iso
  val <a href="#val-order">Order</a> : grp -&gt; IntInf.int
  val <a href="#val-pcgenerators">PCGenerators</a> : grp -&gt; elt list
  val <a href="#val-elementtosequence">ElementToSequence</a> : elt -&gt; int vector
  val <a href="#val-specialpresentation">SpecialPresentation</a> : budget -&gt; grp -&gt; grp * (elt, elt) MathMap.iso
  val <a href="#val-sylowsubgroup">SylowSubgroup</a> : budget -&gt; grp * IntInf.int -&gt; grp
  val <a href="#val-hallsubgroup">HallSubgroup</a> : budget -&gt; grp * IntInf.int list -&gt; grp
  val <a href="#val-sylowbasis">SylowBasis</a> : budget -&gt; grp -&gt; (IntInf.int * grp) list
  val <a href="#val-cartersubgroup">CarterSubgroup</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-fittingsubgroup">FittingSubgroup</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-frattinisubgroup">FrattiniSubgroup</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-complements">Complements</a> : budget -&gt; grp * grp -&gt; grp list
  val <a href="#val-conjugacyclasses">ConjugacyClasses</a> : budget -&gt; grp -&gt; {<a href="#fld-conjugacyclasses.rep">rep</a> : elt, <a href="#fld-conjugacyclasses.order">order</a> : IntInf.int, <a href="#fld-conjugacyclasses.length">length</a> : IntInf.int, <a href="#fld-conjugacyclasses.centralizer">centralizer</a> : grp} list
  val <a href="#val-normalsubgroups">NormalSubgroups</a> : budget -&gt; grp -&gt; {<a href="#fld-normalsubgroups.subgroup">subgroup</a> : grp, <a href="#fld-normalsubgroups.order">order</a> : IntInf.int, <a href="#fld-normalsubgroups.length">length</a> : IntInf.int} list
  val <a href="#val-maximalsubgroups">MaximalSubgroups</a> : budget -&gt; grp -&gt; {<a href="#fld-maximalsubgroups.subgroup">subgroup</a> : grp, <a href="#fld-maximalsubgroups.order">order</a> : IntInf.int, <a href="#fld-maximalsubgroups.length">length</a> : IntInf.int} list
  val <a href="#val-subgroups">Subgroups</a> : budget -&gt; {<a href="#fld-subgroups.orderequal">OrderEqual</a> : IntInf.int option, <a href="#fld-subgroups.orderdividing">OrderDividing</a> : IntInf.int option} -&gt; grp -&gt; {subgroup : grp, order : IntInf.int, length : IntInf.int} list
  val <a href="#val-isisomorphic">IsIsomorphic</a> : budget -&gt; grp * grp -&gt; bool * (elt, elt) MathMap.iso option
  val <a href="#val-descendants">Descendants</a> : budget -&gt; {<a href="#fld-descendants.group">Group</a> : grp, <a href="#fld-descendants.stepsize">StepSize</a> : int option, <a href="#fld-descendants.class">Class</a> : int option} -&gt; grp list
end
</pre>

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

### <a name="type-presentation"></a>`presentation`

```sml
type presentation = {
  relOrders : int vector,
  powers : (int * int) list vector,
  conjugates : (int * int * (int * int) list) list
}
```

PC presentation matching [`PC_COLLECTOR.presentation`](../../../math/group/sig/PC_COLLECTOR.md#type-presentation).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-presentation.relorders"></a>`relOrders` | `int vector` |  |
| <a name="fld-presentation.powers"></a>`powers` | `(int * int) list vector` |  |
| <a name="fld-presentation.conjugates"></a>`conjugates` | `(int * int * (int * int) list) list` |  |

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Finite soluble PC group handle ([`PC_GROUP.t`](../../../math/group/sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Canonical PC group element ([`PC_GROUP.elt`](../../../math/group/sig/PC_GROUP.md#type-elt), refined via `where type`).

### <a name="type-perm_grp"></a>`perm_grp`

```sml
type perm_grp
```

Permutation group handle ([`PERM_GROUP.t`](../../../math/group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="val-polycyclicgroup"></a>`PolycyclicGroup`

```sml
val PolycyclicGroup : budget -> presentation -> grp
```

`PolycyclicGroup bdg pres` constructs a validated finite PC group from `pres`.

### <a name="val-pcgroup"></a>`PCGroup`

```sml
val PCGroup : budget -> perm_grp -> grp * (Perm.t, elt) MathMap.iso
```

`PCGroup bdg g` converts solvable permutation group `g` to `(pcGroup, iso)`.

### <a name="val-order"></a>`Order`

```sml
val Order : grp -> IntInf.int
```

`Order g` returns `|g|`.

### <a name="val-pcgenerators"></a>`PCGenerators`

```sml
val PCGenerators : grp -> elt list
```

`PCGenerators g` returns the PC generating sequence of `g`.

### <a name="val-elementtosequence"></a>`ElementToSequence`

```sml
val ElementToSequence : elt -> int vector
```

`ElementToSequence x` returns the canonical exponent vector of `x`.

### <a name="val-specialpresentation"></a>`SpecialPresentation`

```sml
val SpecialPresentation : budget -> grp -> grp * (elt, elt) MathMap.iso
```

`SpecialPresentation bdg g` returns `(specialGrp, iso)` for Leedham-Green special ag-system.

### <a name="val-sylowsubgroup"></a>`SylowSubgroup`

```sml
val SylowSubgroup : budget -> grp * IntInf.int -> grp
```

`SylowSubgroup bdg (g, p)` computes a Sylow `p`\-subgroup of `g`.

### <a name="val-hallsubgroup"></a>`HallSubgroup`

```sml
val HallSubgroup : budget -> grp * IntInf.int list -> grp
```

`HallSubgroup bdg (g, primes)` computes a Hall `pi`\-subgroup of `g`.

### <a name="val-sylowbasis"></a>`SylowBasis`

```sml
val SylowBasis : budget -> grp -> (IntInf.int * grp) list
```

`SylowBasis bdg g` returns a pairwise-permuting Sylow basis of `g`.

### <a name="val-cartersubgroup"></a>`CarterSubgroup`

```sml
val CarterSubgroup : budget -> grp -> grp
```

`CarterSubgroup bdg g` computes a Carter subgroup of `g`.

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

### <a name="val-complements"></a>`Complements`

```sml
val Complements : budget -> grp * grp -> grp list
```

`Complements bdg (g, n)` returns conjugacy class reps of complements of `n` in `g`.

### <a name="val-conjugacyclasses"></a>`ConjugacyClasses`

```sml
val ConjugacyClasses : budget -> grp -> {rep : elt, order : IntInf.int, length : IntInf.int, centralizer : grp} list
```

`ConjugacyClasses bdg g` computes conjugacy classes of `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conjugacyclasses.rep"></a>`rep` | `elt` |  |
| <a name="fld-conjugacyclasses.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-conjugacyclasses.length"></a>`length` | `IntInf.int` |  |
| <a name="fld-conjugacyclasses.centralizer"></a>`centralizer` | `grp` |  |

### <a name="val-normalsubgroups"></a>`NormalSubgroups`

```sml
val NormalSubgroups : budget -> grp -> {subgroup : grp, order : IntInf.int, length : IntInf.int} list
```

`NormalSubgroups bdg g` returns all normal subgroups of `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalsubgroups.subgroup"></a>`subgroup` | `grp` |  |
| <a name="fld-normalsubgroups.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-normalsubgroups.length"></a>`length` | `IntInf.int` |  |

### <a name="val-maximalsubgroups"></a>`MaximalSubgroups`

```sml
val MaximalSubgroups : budget -> grp -> {subgroup : grp, order : IntInf.int, length : IntInf.int} list
```

`MaximalSubgroups bdg g` returns maximal subgroup classes of `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maximalsubgroups.subgroup"></a>`subgroup` | `grp` |  |
| <a name="fld-maximalsubgroups.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-maximalsubgroups.length"></a>`length` | `IntInf.int` |  |

### <a name="val-subgroups"></a>`Subgroups`

```sml
val Subgroups : budget -> {OrderEqual : IntInf.int option, OrderDividing : IntInf.int option} -> grp -> {subgroup : grp, order : IntInf.int, length : IntInf.int} list
```

`Subgroups bdg opts g` enumerates subgroup classes of `g` matching `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroups.orderequal"></a>`OrderEqual` | `IntInf.int option` |  |
| <a name="fld-subgroups.orderdividing"></a>`OrderDividing` | `IntInf.int option` |  |

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : budget -> grp * grp -> bool * (elt, elt) MathMap.iso option
```

`IsIsomorphic bdg (g1, g2)` returns `(true, SOME iso)` iff `g1` and `g2` are isomorphic.

### <a name="val-descendants"></a>`Descendants`

```sml
val Descendants : budget -> {Group : grp, StepSize : int option, Class : int option} -> grp list
```

`Descendants bdg opts` generates immediate `p`\-group descendants via Newman-O'Brien `p`\-group generation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-descendants.group"></a>`Group` | `grp` |  |
| <a name="fld-descendants.stepsize"></a>`StepSize` | `int option` |  |
| <a name="fld-descendants.class"></a>`Class` | `int option` |  |

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_pc\_sig.sml; do not edit.</sub>
