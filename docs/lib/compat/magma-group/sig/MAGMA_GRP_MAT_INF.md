# signature MAGMA_GRP_MAT_INF

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_MAT_INF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_mat\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_MAT_INF
structure MagmaGrpMatInf :> MAGMA_GRP_MAT_INF where type 'a grp = 'a MatGroupInf.t and type gpc_grp = GpcGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpMatInf`](../str/MagmaGrpMatInf.md) | Magma V2.30 matrix groups over infinite fields (`H68`). | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../../lib/compat/magma/group/magma_grp_mat.sml) |

Magma V2.30 matrix groups over infinite fields (`H68`).

**Equivalents** Magma V2.30 `H68` (`Matrix Groups over Infinite Fields`),
[`CongruenceImage`](#val-congruenceimage), [`IsFinite`](#val-isfinite), [`IsSoluble`](#val-issoluble), [`IsNilpotent`](#val-isnilpotent),
[`IsCompletelyReducible`](#val-iscompletelyreducible), [`PolycyclicGroup`](#val-polycyclicgroup).

## Interface

<pre>
signature MAGMA_GRP_MAT_INF =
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
  type 'a <a href="#type-grp">grp</a>
  type <a href="#type-gpc_grp">gpc_grp</a>
  val <a href="#val-matrixgrouprat">MatrixGroupRat</a> : int * RatMat.t list -&gt; Rational.t grp
  val <a href="#val-congruenceimage">CongruenceImage</a> : budget -&gt; Rational.t grp -&gt; {<a href="#fld-congruenceimage.prime">prime</a> : IntInf.int, <a href="#fld-congruenceimage.imageorder">imageOrder</a> : IntInf.int, <a href="#fld-congruenceimage.isisomorphism">isIsomorphism</a> : bool}
  val <a href="#val-isfinite">IsFinite</a> : budget -&gt; Rational.t grp -&gt; (bool, int) MathError.decision
  val <a href="#val-issoluble">IsSoluble</a> : budget -&gt; Rational.t grp -&gt; (bool, string) MathError.decision
  val <a href="#val-isnilpotent">IsNilpotent</a> : budget -&gt; Rational.t grp -&gt; (bool, string) MathError.decision
  val <a href="#val-iscompletelyreducible">IsCompletelyReducible</a> : budget -&gt; Rational.t grp -&gt; (bool, string) MathError.decision
  val <a href="#val-polycyclicgroup">PolycyclicGroup</a> :
      budget -&gt; Rational.t grp
      -&gt; ({<a href="#fld-polycyclicgroup.group">group</a> : gpc_grp, <a href="#fld-polycyclicgroup.hom">hom</a> : (RatMat.t, IntInf.int vector) MathMap.hom} option, string) MathError.decision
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

### <a name="type-grp"></a>`grp`

```sml
type 'a grp
```

Infinite-field matrix group handle ([`MAT_GROUP_INF.t`](../../../math/group/sig/MAT_GROUP_INF.md#type-t), refined via `where type`).

### <a name="type-gpc_grp"></a>`gpc_grp`

```sml
type gpc_grp
```

Polycyclic group handle ([`GPC_GROUP.t`](../../../math/group/sig/GPC_GROUP.md#type-t), refined via `where type`).

### <a name="val-matrixgrouprat"></a>`MatrixGroupRat`

```sml
val MatrixGroupRat : int * RatMat.t list -> Rational.t grp
```

`MatrixGroupRat (d, gens)` constructs a rational matrix group in `GL(d, Q)`.

### <a name="val-congruenceimage"></a>`CongruenceImage`

```sml
val CongruenceImage : budget -> Rational.t grp -> {prime : IntInf.int, imageOrder : IntInf.int, isIsomorphism : bool}
```

`CongruenceImage bdg g` constructs a Minkowski congruence reduction mod a good odd prime.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-congruenceimage.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-congruenceimage.imageorder"></a>`imageOrder` | `IntInf.int` |  |
| <a name="fld-congruenceimage.isisomorphism"></a>`isIsomorphism` | `bool` |  |

### <a name="val-isfinite"></a>`IsFinite`

```sml
val IsFinite : budget -> Rational.t grp -> (bool, int) MathError.decision
```

`IsFinite bdg g` decides whether `g <= GL(d, Q)` is finite within `bdg`.

### <a name="val-issoluble"></a>`IsSoluble`

```sml
val IsSoluble : budget -> Rational.t grp -> (bool, string) MathError.decision
```

`IsSoluble bdg g` decides solubility of `g <= GL(d, Q)` via Polenta.

### <a name="val-isnilpotent"></a>`IsNilpotent`

```sml
val IsNilpotent : budget -> Rational.t grp -> (bool, string) MathError.decision
```

`IsNilpotent bdg g` decides nilpotency of `g <= GL(d, Q)` via Polenta.

### <a name="val-iscompletelyreducible"></a>`IsCompletelyReducible`

```sml
val IsCompletelyReducible : budget -> Rational.t grp -> (bool, string) MathError.decision
```

`IsCompletelyReducible bdg g` tests complete reducibility of `g <= GL(d, Q)`.

### <a name="val-polycyclicgroup"></a>`PolycyclicGroup`

```sml
val PolycyclicGroup :
    budget -> Rational.t grp
    -> ({group : gpc_grp, hom : (RatMat.t, IntInf.int vector) MathMap.hom} option, string) MathError.decision
```

`PolycyclicGroup bdg g` computes a polycyclic presentation of soluble `g <= GL(d, Q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polycyclicgroup.group"></a>`group` | `gpc_grp` |  |
| <a name="fld-polycyclicgroup.hom"></a>`hom` | `(RatMat.t, IntInf.int vector) MathMap.hom` |  |

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_mat\_sig.sml; do not edit.</sub>
