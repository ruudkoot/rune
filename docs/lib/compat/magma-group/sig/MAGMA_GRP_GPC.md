# signature MAGMA_GRP_GPC

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_GPC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_pc\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_pc_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_GPC
structure MagmaGrpGPC :> MAGMA_GRP_GPC where type grp = GpcGroup.t and type elt = GpcGroup.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpGPC`](../str/MagmaGrpGPC.md) | Magma V2.30 infinite polycyclic group compatibility facade (`H81`). | [lib/compat/magma/group/magma\_grp\_pc.sml](../../../../../lib/compat/magma/group/magma_grp_pc.sml) |

Magma V2.30 infinite polycyclic group compatibility facade (`H81`).

**Equivalents** Magma V2.30 `H81` (`Polycyclic Groups`), [`PolycyclicGroup`](#val-polycyclicgroup),
[`HirschNumber`](#val-hirschnumber), [`IsConsistent`](#val-isconsistent), [`FittingSubgroup`](#val-fittingsubgroup), [`TorsionSubgroup`](#val-torsionsubgroup),
[`NilpotentQuotient`](#val-nilpotentquotient).

## Interface

<pre>
signature MAGMA_GRP_GPC =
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
    <a href="#fld-presentation.relorders">relOrders</a> : IntInf.int option vector,
    <a href="#fld-presentation.powers">powers</a> : (int * (int * IntInf.int) list) list,
    <a href="#fld-presentation.conjugates">conjugates</a> : (int * int * (int * IntInf.int) list) list,
    <a href="#fld-presentation.invconjugates">invConjugates</a> : (int * int * (int * IntInf.int) list) list
  }
  type <a href="#type-grp">grp</a>
  eqtype <a href="#type-elt">elt</a>
  val <a href="#val-polycyclicgroup">PolycyclicGroup</a> : budget -&gt; presentation -&gt; grp
  val <a href="#val-isconsistent">IsConsistent</a> : budget -&gt; grp -&gt; bool
  val <a href="#val-hirschnumber">HirschNumber</a> : grp -&gt; int
  val <a href="#val-isfinite">IsFinite</a> : grp -&gt; bool
  val <a href="#val-orderopt">OrderOpt</a> : grp -&gt; IntInf.int option
  val <a href="#val-generators">Generators</a> : grp -&gt; elt list
  val <a href="#val-elementtosequence">ElementToSequence</a> : elt -&gt; IntInf.int vector
  val <a href="#val-ismember">IsMember</a> : budget -&gt; elt * grp -&gt; bool
  val <a href="#val-indexopt">IndexOpt</a> : budget -&gt; grp * grp -&gt; IntInf.int option
  val <a href="#val-fittingsubgroup">FittingSubgroup</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-torsionsubgroup">TorsionSubgroup</a> : budget -&gt; grp -&gt; grp option
  val <a href="#val-centre">Centre</a> : budget -&gt; grp -&gt; grp
  val <a href="#val-normalizer">Normalizer</a> : budget -&gt; grp * grp -&gt; grp
  val <a href="#val-centralizer">Centralizer</a> : budget -&gt; grp * elt -&gt; grp
  val <a href="#val-nilpotentquotient">NilpotentQuotient</a> : budget -&gt; grp * int -&gt; grp * (elt, elt) MathMap.hom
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
  relOrders : IntInf.int option vector,
  powers : (int * (int * IntInf.int) list) list,
  conjugates : (int * int * (int * IntInf.int) list) list,
  invConjugates : (int * int * (int * IntInf.int) list) list
}
```

Polycyclic presentation matching [`GPC_GROUP.presentation`](../../../math/group/sig/GPC_GROUP.md#type-presentation).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-presentation.relorders"></a>`relOrders` | `IntInf.int option vector` |  |
| <a name="fld-presentation.powers"></a>`powers` | `(int * (int * IntInf.int) list) list` |  |
| <a name="fld-presentation.conjugates"></a>`conjugates` | `(int * int * (int * IntInf.int) list) list` |  |
| <a name="fld-presentation.invconjugates"></a>`invConjugates` | `(int * int * (int * IntInf.int) list) list` |  |

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Infinite polycyclic group handle ([`GPC_GROUP.t`](../../../math/group/sig/GPC_GROUP.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Canonical polycyclic group element ([`GPC_GROUP.elt`](../../../math/group/sig/GPC_GROUP.md#type-elt), refined via `where type`).

### <a name="val-polycyclicgroup"></a>`PolycyclicGroup`

```sml
val PolycyclicGroup : budget -> presentation -> grp
```

`PolycyclicGroup bdg pres` builds a validated polycyclic group from `pres`.

### <a name="val-isconsistent"></a>`IsConsistent`

```sml
val IsConsistent : budget -> grp -> bool
```

`IsConsistent bdg g` verifies polycyclic consistency of `g`.

### <a name="val-hirschnumber"></a>`HirschNumber`

```sml
val HirschNumber : grp -> int
```

`HirschNumber g` returns the Hirsch length (number of infinite cyclic factors) of `g`.

### <a name="val-isfinite"></a>`IsFinite`

```sml
val IsFinite : grp -> bool
```

`IsFinite g` tests whether `g` is finite.

### <a name="val-orderopt"></a>`OrderOpt`

```sml
val OrderOpt : grp -> IntInf.int option
```

`OrderOpt g` returns `SOME |g|` if finite, else `NONE`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : grp -> elt list
```

`Generators g` returns the polycyclic generators of `g`.

### <a name="val-elementtosequence"></a>`ElementToSequence`

```sml
val ElementToSequence : elt -> IntInf.int vector
```

`ElementToSequence x` returns the canonical `IntInf.int vector` exponent coordinates of `x`.

### <a name="val-ismember"></a>`IsMember`

```sml
val IsMember : budget -> elt * grp -> bool
```

`IsMember bdg (x, g)` tests membership `x in g`.

### <a name="val-indexopt"></a>`IndexOpt`

```sml
val IndexOpt : budget -> grp * grp -> IntInf.int option
```

`IndexOpt bdg (g, h)` returns `SOME [g : h]` if finite index, else `NONE`.

### <a name="val-fittingsubgroup"></a>`FittingSubgroup`

```sml
val FittingSubgroup : budget -> grp -> grp
```

`FittingSubgroup bdg g` computes `F(g)`.

### <a name="val-torsionsubgroup"></a>`TorsionSubgroup`

```sml
val TorsionSubgroup : budget -> grp -> grp option
```

`TorsionSubgroup bdg g` returns `SOME T` when torsion elements form a finite subgroup, else `NONE`.

### <a name="val-centre"></a>`Centre`

```sml
val Centre : budget -> grp -> grp
```

`Centre bdg g` computes `Z(g)`.

### <a name="val-normalizer"></a>`Normalizer`

```sml
val Normalizer : budget -> grp * grp -> grp
```

`Normalizer bdg (g, h)` computes `N_g(h)`.

### <a name="val-centralizer"></a>`Centralizer`

```sml
val Centralizer : budget -> grp * elt -> grp
```

`Centralizer bdg (g, x)` computes `C_g(x)`.

### <a name="val-nilpotentquotient"></a>`NilpotentQuotient`

```sml
val NilpotentQuotient : budget -> grp * int -> grp * (elt, elt) MathMap.hom
```

`NilpotentQuotient bdg (g, c)` returns `(quot, hom)` for the largest class-`c` nilpotent quotient.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_pc\_sig.sml; do not edit.</sub>
