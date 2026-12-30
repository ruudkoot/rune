# signature MAGMA_GRP_COH

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_COH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_struct\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_struct_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_COH
structure MagmaGrpCoh :> MAGMA_GRP_COH where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type fp_grp = FpGroup.t and type 'r cohom_mod = 'r GroupCohom.cohom_mod
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpCoh`](../str/MagmaGrpCoh.md) | Magma V2.30 group cohomology and extension compatibility facade (`H75`). | [lib/compat/magma/group/magma\_grp\_struct.sml](../../../../../lib/compat/magma/group/magma_grp_struct.sml) |

Magma V2.30 group cohomology and extension compatibility facade (`H75`).

**Equivalents** Magma V2.30 `H75` (`Cohomology and Extensions`),
`CohomologyModule`, `CohomologyGroup`, [`CohomologyDimension`](#val-cohomologydimension), [`Extension`](#val-extension),
[`SplitExtension`](#val-splitextension), [`Extensions`](#val-extensions), [`DistinctExtensions`](#val-distinctextensions), [`Inflation`](#val-inflation),
[`Restriction`](#val-restriction), [`Corestriction`](#val-corestriction).

## Interface

<pre>
signature MAGMA_GRP_COH =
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
  type <a href="#type-fp_grp">fp_grp</a>
  type 'r <a href="#type-cohom_mod">cohom_mod</a>
  val <a href="#val-cohomologymodulepermff">CohomologyModulePermFF</a> : 'a RingCtx.finite_field_ctx -&gt; perm_grp * int * 'a MatCtx.mat list -&gt; 'a cohom_mod
  val <a href="#val-cohomologymodulepermint">CohomologyModulePermInt</a> : perm_grp * int * IntMat.t list -&gt; IntInf.int cohom_mod
  val <a href="#val-cohomologymodulepermmod">CohomologyModulePermMod</a> : perm_grp * int * IntInf.int * IntMat.t list -&gt; IntInf.int cohom_mod
  val <a href="#val-cohomologymodulepcff">CohomologyModulePcFF</a> : 'a RingCtx.finite_field_ctx -&gt; pc_grp * int * 'a MatCtx.mat list -&gt; 'a cohom_mod
  val <a href="#val-cohomologydimension">CohomologyDimension</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * int -&gt; int
  val <a href="#val-cohomologygroupff">CohomologyGroupFF</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * int -&gt; {<a href="#fld-cohomologygroupff.dim">dim</a> : int, <a href="#fld-cohomologygroupff.basis">basis</a> : 'a vector list}
  val <a href="#val-cohomologygroupint">CohomologyGroupInt</a> : budget -&gt; IntInf.int cohom_mod * int -&gt; AbelianGroup.t * IntInf.int vector list
  val <a href="#val-splitextension">SplitExtension</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; fp_grp
  val <a href="#val-extension">Extension</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * 'a vector -&gt; fp_grp
  val <a href="#val-extensions">Extensions</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; fp_grp list
  val <a href="#val-distinctextensions">DistinctExtensions</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; fp_grp list
  val <a href="#val-inflation">Inflation</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * 'a cohom_mod * int -&gt; 'a MatCtx.mat
  val <a href="#val-restriction">Restriction</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * 'a cohom_mod * int -&gt; 'a MatCtx.mat
  val <a href="#val-corestriction">Corestriction</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * 'a cohom_mod * int -&gt; 'a MatCtx.mat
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

### <a name="type-fp_grp"></a>`fp_grp`

```sml
type fp_grp
```

Finitely presented group handle ([`FP_GROUP.t`](../../../math/group/sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-cohom_mod"></a>`cohom_mod`

```sml
type 'r cohom_mod
```

Holt cohomology module ([`GROUP_COHOM.cohom_mod`](../../../math/group/sig/GROUP_COHOM.md#type-cohom_mod), refined via `where type`).

### <a name="val-cohomologymodulepermff"></a>`CohomologyModulePermFF`

```sml
val CohomologyModulePermFF : 'a RingCtx.finite_field_ctx -> perm_grp * int * 'a MatCtx.mat list -> 'a cohom_mod
```

`CohomologyModulePermFF ctx (g, dim, mats)` builds an `F_q` cohomology module for `g`.

### <a name="val-cohomologymodulepermint"></a>`CohomologyModulePermInt`

```sml
val CohomologyModulePermInt : perm_grp * int * IntMat.t list -> IntInf.int cohom_mod
```

`CohomologyModulePermInt (g, dim, mats)` builds a `Z` cohomology module for `g`.

### <a name="val-cohomologymodulepermmod"></a>`CohomologyModulePermMod`

```sml
val CohomologyModulePermMod : perm_grp * int * IntInf.int * IntMat.t list -> IntInf.int cohom_mod
```

`CohomologyModulePermMod (g, dim, m, mats)` builds a `Z/mZ` cohomology module for `g`.

### <a name="val-cohomologymodulepcff"></a>`CohomologyModulePcFF`

```sml
val CohomologyModulePcFF : 'a RingCtx.finite_field_ctx -> pc_grp * int * 'a MatCtx.mat list -> 'a cohom_mod
```

`CohomologyModulePcFF ctx (g, dim, mats)` builds an `F_q` cohomology module for PC group `g`.

### <a name="val-cohomologydimension"></a>`CohomologyDimension`

```sml
val CohomologyDimension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * int -> int
```

`CohomologyDimension bdg ctx (cm, deg)` returns `dim_{F_q} H^deg(G, M)` (`deg in {0, 1, 2}`).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg` is not `0`, `1`, or `2`.

### <a name="val-cohomologygroupff"></a>`CohomologyGroupFF`

```sml
val CohomologyGroupFF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * int -> {dim : int, basis : 'a vector list}
```

`CohomologyGroupFF bdg ctx (cm, deg)` returns `{dim, basis}` of `H^deg(G, M)` over `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cohomologygroupff.dim"></a>`dim` | `int` |  |
| <a name="fld-cohomologygroupff.basis"></a>`basis` | `'a vector list` |  |

### <a name="val-cohomologygroupint"></a>`CohomologyGroupInt`

```sml
val CohomologyGroupInt : budget -> IntInf.int cohom_mod * int -> AbelianGroup.t * IntInf.int vector list
```

`CohomologyGroupInt bdg (cm, deg)` returns `H^deg(G, M)` over `Z` or `Z/mZ` as [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-splitextension"></a>`SplitExtension`

```sml
val SplitExtension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_grp
```

`SplitExtension bdg ctx cm` builds the split extension `M :| G`.

### <a name="val-extension"></a>`Extension`

```sml
val Extension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a vector -> fp_grp
```

`Extension bdg ctx (cm, cocycle)` builds the extension defined by 2-cocycle `cocycle`.

### <a name="val-extensions"></a>`Extensions`

```sml
val Extensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_grp list
```

`Extensions bdg ctx cm` enumerates extensions for all classes of `H^2(G, M)`.

### <a name="val-distinctextensions"></a>`DistinctExtensions`

```sml
val DistinctExtensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_grp list
```

`DistinctExtensions bdg ctx cm` enumerates isomorphism-distinct extensions under `Aut(G) x Aut(M)`.

### <a name="val-inflation"></a>`Inflation`

```sml
val Inflation : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cohom_mod * int -> 'a MatCtx.mat
```

`Inflation bdg ctx (quotMod, fullMod, deg)` returns the inflation matrix in degree `deg`.

### <a name="val-restriction"></a>`Restriction`

```sml
val Restriction : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cohom_mod * int -> 'a MatCtx.mat
```

`Restriction bdg ctx (fullMod, subMod, deg)` returns the restriction matrix in degree `deg`.

### <a name="val-corestriction"></a>`Corestriction`

```sml
val Corestriction : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cohom_mod * int -> 'a MatCtx.mat
```

`Corestriction bdg ctx (subMod, fullMod, deg)` returns the corestriction matrix in degree `deg`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_struct\_sig.sml; do not edit.</sub>
