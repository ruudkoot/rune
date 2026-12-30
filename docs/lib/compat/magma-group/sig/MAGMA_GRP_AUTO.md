# signature MAGMA_GRP_AUTO

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_AUTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_struct\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_struct_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_AUTO
structure MagmaGrpAuto :> MAGMA_GRP_AUTO where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type pc_elt = PcGroup.elt and type 'g aut_grp = 'g AutoGroup.t and type 'g aut_elt = 'g AutoGroup.auto
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpAuto`](../str/MagmaGrpAuto.md) | Magma V2.30 automorphism group compatibility facade (`H74`). | [lib/compat/magma/group/magma\_grp\_struct.sml](../../../../../lib/compat/magma/group/magma_grp_struct.sml) |

Magma V2.30 automorphism group compatibility facade (`H74`).

**Equivalents** Magma V2.30 `H74` (`Automorphism Groups`), `AutomorphismGroup`,
[`InnerGenerators`](#val-innergenerators), [`IsInner`](#val-isinner), [`OuterOrder`](#val-outerorder), [`PermutationRepresentation`](#val-permutationrepresentation),
[`Holomorph`](#val-holomorph).

## Interface

<pre>
signature MAGMA_GRP_AUTO =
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
  type <a href="#type-perm_grp">perm_grp</a>
  type <a href="#type-pc_grp">pc_grp</a>
  eqtype <a href="#type-pc_elt">pc_elt</a>
  type 'g <a href="#type-aut_grp">aut_grp</a>
  type 'g <a href="#type-aut_elt">aut_elt</a>
  val <a href="#val-automorphismgroupperm">AutomorphismGroupPerm</a> : budget -&gt; perm_grp -&gt; Perm.t aut_grp
  val <a href="#val-automorphismgrouppc">AutomorphismGroupPC</a> : budget -&gt; pc_grp -&gt; pc_elt aut_grp
  val <a href="#val-automorphismgroupab">AutomorphismGroupAb</a> : budget -&gt; AbelianGroup.t -&gt; AbelianGroup.elt aut_grp
  val <a href="#val-order">Order</a> : 'g aut_grp -&gt; IntInf.int
  val <a href="#val-outerorder">OuterOrder</a> : 'g aut_grp -&gt; IntInf.int
  val <a href="#val-generators">Generators</a> : 'g aut_grp -&gt; 'g aut_elt list
  val <a href="#val-innergenerators">InnerGenerators</a> : 'g aut_grp -&gt; 'g aut_elt list
  val <a href="#val-isinner">IsInner</a> : 'g aut_grp * 'g aut_elt -&gt; bool * 'g option
  val <a href="#val-permutationrepresentation">PermutationRepresentation</a> : budget -&gt; 'g aut_grp -&gt; ('g aut_elt, Perm.t) MathMap.iso * perm_grp
  val <a href="#val-holomorph">Holomorph</a> : budget -&gt; perm_grp -&gt; perm_grp * (Perm.t, Perm.t) MathMap.hom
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

### <a name="type-perm_grp"></a>`perm_grp`

```sml
type perm_grp
```

Permutation group handle ([`PERM_GROUP.t`](../../../math/group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_grp"></a>`pc_grp`

```sml
type pc_grp
```

Finite soluble PC group handle ([`PC_GROUP.t`](../../../math/group/sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_elt"></a>`pc_elt`

```sml
eqtype pc_elt
```

PC group element ([`PC_GROUP.elt`](../../../math/group/sig/PC_GROUP.md#type-elt), refined via `where type`).

### <a name="type-aut_grp"></a>`aut_grp`

```sml
type 'g aut_grp
```

Automorphism group ([`AUTO_GROUP.t`](../../../math/group/sig/AUTO_GROUP.md#type-t), refined via `where type`).

### <a name="type-aut_elt"></a>`aut_elt`

```sml
type 'g aut_elt
```

Individual automorphism ([`AUTO_GROUP.auto`](../../../math/group/sig/AUTO_GROUP.md#type-auto), refined via `where type`).

### <a name="val-automorphismgroupperm"></a>`AutomorphismGroupPerm`

```sml
val AutomorphismGroupPerm : budget -> perm_grp -> Perm.t aut_grp
```

`AutomorphismGroupPerm bdg g` computes `Aut(g)` for permutation group `g`.

### <a name="val-automorphismgrouppc"></a>`AutomorphismGroupPC`

```sml
val AutomorphismGroupPC : budget -> pc_grp -> pc_elt aut_grp
```

`AutomorphismGroupPC bdg g` computes `Aut(g)` for finite soluble PC group `g`.

### <a name="val-automorphismgroupab"></a>`AutomorphismGroupAb`

```sml
val AutomorphismGroupAb : budget -> AbelianGroup.t -> AbelianGroup.elt aut_grp
```

`AutomorphismGroupAb bdg a` computes `Aut(a)` for finite abelian group `a`.

### <a name="val-order"></a>`Order`

```sml
val Order : 'g aut_grp -> IntInf.int
```

`Order aut` returns `|Aut(G)|`.

### <a name="val-outerorder"></a>`OuterOrder`

```sml
val OuterOrder : 'g aut_grp -> IntInf.int
```

`OuterOrder aut` returns `|Out(G)|`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : 'g aut_grp -> 'g aut_elt list
```

`Generators aut` returns generating automorphisms of `aut`.

### <a name="val-innergenerators"></a>`InnerGenerators`

```sml
val InnerGenerators : 'g aut_grp -> 'g aut_elt list
```

`InnerGenerators aut` returns generators of `Inn(G)`.

### <a name="val-isinner"></a>`IsInner`

```sml
val IsInner : 'g aut_grp * 'g aut_elt -> bool * 'g option
```

`IsInner (aut, f)` returns `(true, SOME g)` iff `f` is conjugation by `g`, else `(false, NONE)`.

### <a name="val-permutationrepresentation"></a>`PermutationRepresentation`

```sml
val PermutationRepresentation : budget -> 'g aut_grp -> ('g aut_elt, Perm.t) MathMap.iso * perm_grp
```

`PermutationRepresentation bdg aut` returns `(iso, permGroup)` for `Aut(G)`.

### <a name="val-holomorph"></a>`Holomorph`

```sml
val Holomorph : budget -> perm_grp -> perm_grp * (Perm.t, Perm.t) MathMap.hom
```

`Holomorph bdg g` returns `(holomorph, embedding)` for `g :| Aut(g)`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_struct\_sig.sml; do not edit.</sub>
