# signature MAGMA_GRP_MAT_QZ

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_MAT_QZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_mat\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_MAT_QZ
structure MagmaGrpMatQZ :> MAGMA_GRP_MAT_QZ where type int_grp = MatGroupQZ.int_mat_group and type rat_grp = MatGroupQZ.rat_mat_group
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpMatQZ`](../str/MagmaGrpMatQZ.md) | Magma V2.30 matrix groups over `Q` and `Z` (`H69`). | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../../lib/compat/magma/group/magma_grp_mat.sml) |

Magma V2.30 matrix groups over `Q` and `Z` (`H69`).

**Equivalents** Magma V2.30 `H69` (`Matrix Groups over Q and Z`),
[`PositiveDefiniteForm`](#val-positivedefiniteform), [`IntegralGroup`](#val-integralgroup), [`BravaisGroup`](#val-bravaisgroup), [`IsGLZConjugate`](#val-isglzconjugate),
[`IsGLQConjugate`](#val-isglqconjugate), [`NormalizerGLZ`](#val-normalizerglz), [`CentralizerGLZ`](#val-centralizerglz).

## Interface

<pre>
signature MAGMA_GRP_MAT_QZ =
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
  type <a href="#type-int_grp">int_grp</a>
  type <a href="#type-rat_grp">rat_grp</a>
  val <a href="#val-matrixgroupz">MatrixGroupZ</a> : int * IntMat.t list -&gt; int_grp
  val <a href="#val-matrixgroupq">MatrixGroupQ</a> : int * RatMat.t list -&gt; rat_grp
  val <a href="#val-positivedefiniteform">PositiveDefiniteForm</a> : budget -&gt; int_grp -&gt; IntMat.t option
  val <a href="#val-integralgroup">IntegralGroup</a> : budget -&gt; rat_grp -&gt; (int_grp * RatMat.t) option
  val <a href="#val-orderz">OrderZ</a> : budget -&gt; int_grp -&gt; IntInf.int option
  val <a href="#val-bravaisgroup">BravaisGroup</a> : budget -&gt; int_grp -&gt; int_grp
  val <a href="#val-isglzconjugate">IsGLZConjugate</a> : budget -&gt; int_grp * int_grp -&gt; bool * IntMat.t option
  val <a href="#val-isglqconjugate">IsGLQConjugate</a> : budget -&gt; rat_grp * rat_grp -&gt; bool * RatMat.t option
  val <a href="#val-normalizerglz">NormalizerGLZ</a> : budget -&gt; int_grp -&gt; int_grp
  val <a href="#val-centralizerglz">CentralizerGLZ</a> : budget -&gt; int_grp -&gt; int_grp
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

### <a name="type-int_grp"></a>`int_grp`

```sml
type int_grp
```

Integer matrix group handle ([`MAT_GROUP_QZ.int_mat_group`](../../../math/group/sig/MAT_GROUP_QZ.md#type-int_mat_group), refined via `where type`).

### <a name="type-rat_grp"></a>`rat_grp`

```sml
type rat_grp
```

Rational matrix group handle ([`MAT_GROUP_QZ.rat_mat_group`](../../../math/group/sig/MAT_GROUP_QZ.md#type-rat_mat_group), refined via `where type`).

### <a name="val-matrixgroupz"></a>`MatrixGroupZ`

```sml
val MatrixGroupZ : int * IntMat.t list -> int_grp
```

`MatrixGroupZ (d, gens)` constructs a unimodular subgroup of `GL(d, Z)`.

### <a name="val-matrixgroupq"></a>`MatrixGroupQ`

```sml
val MatrixGroupQ : int * RatMat.t list -> rat_grp
```

`MatrixGroupQ (d, gens)` constructs a subgroup of `GL(d, Q)`.

### <a name="val-positivedefiniteform"></a>`PositiveDefiniteForm`

```sml
val PositiveDefiniteForm : budget -> int_grp -> IntMat.t option
```

`PositiveDefiniteForm bdg g` returns a positive-definite `g`\-invariant Gram matrix, or `NONE`.

### <a name="val-integralgroup"></a>`IntegralGroup`

```sml
val IntegralGroup : budget -> rat_grp -> (int_grp * RatMat.t) option
```

`IntegralGroup bdg g` conjugates finite `g <= GL(d, Q)` into `GL(d, Z)`.

### <a name="val-orderz"></a>`OrderZ`

```sml
val OrderZ : budget -> int_grp -> IntInf.int option
```

`OrderZ bdg g` returns `SOME |g|` if finite, or `NONE` if infinite.

### <a name="val-bravaisgroup"></a>`BravaisGroup`

```sml
val BravaisGroup : budget -> int_grp -> int_grp
```

`BravaisGroup bdg g` computes the Bravais group of finite `g <= GL(d, Z)`.

### <a name="val-isglzconjugate"></a>`IsGLZConjugate`

```sml
val IsGLZConjugate : budget -> int_grp * int_grp -> bool * IntMat.t option
```

`IsGLZConjugate bdg (g1, g2)` returns `(true, SOME U)` iff `g1` and `g2` are conjugate in `GL(d, Z)`.

### <a name="val-isglqconjugate"></a>`IsGLQConjugate`

```sml
val IsGLQConjugate : budget -> rat_grp * rat_grp -> bool * RatMat.t option
```

`IsGLQConjugate bdg (g1, g2)` returns `(true, SOME P)` iff `g1` and `g2` are conjugate in `GL(d, Q)`.

### <a name="val-normalizerglz"></a>`NormalizerGLZ`

```sml
val NormalizerGLZ : budget -> int_grp -> int_grp
```

`NormalizerGLZ bdg g` computes `N_{GL(d, Z)}(g)`.

### <a name="val-centralizerglz"></a>`CentralizerGLZ`

```sml
val CentralizerGLZ : budget -> int_grp -> int_grp
```

`CentralizerGLZ bdg g` computes `C_{GL(d, Z)}(g)`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_mat\_sig.sml; do not edit.</sub>
