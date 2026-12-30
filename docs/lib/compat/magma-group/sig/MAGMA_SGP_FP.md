# signature MAGMA_SGP_FP

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_SGP_FP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_sgp\_sig.sml](../../../../../lib/compat/magma/group/magma_sgp_sig.sml) |

## Synopsis

```sml
signature MAGMA_SGP_FP
structure MagmaSgpFP :> MAGMA_SGP_FP where type perm_grp = PermGroup.t and type sgp = FpSemigroup.t and type trans_sgp = FpSemigroup.trans_semigroup
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaSgpFP`](../str/MagmaSgpFP.md) | Magma V2.30 finitely presented semigroup and Green's relations facade (`H86`). | [lib/compat/magma/group/magma\_sgp.sml](../../../../../lib/compat/magma/group/magma_sgp.sml) |

Magma V2.30 finitely presented semigroup and Green's relations facade (`H86`).

**Equivalents** Magma V2.30 `H86` (`Finitely Presented Semigroups`),
[`ToddCoxeter`](#val-toddcoxeter), [`TransformationSemigroup`](#val-transformationsemigroup), [`Idempotents`](#val-idempotents), [`IsRegular`](#val-isregular),
[`LClasses`](#val-lclasses), [`RClasses`](#val-rclasses), [`HClasses`](#val-hclasses), [`DClasses`](#val-dclasses), [`JClasses`](#val-jclasses),
[`SchutzenbergerGroup`](#val-schutzenbergergroup).

## Interface

<pre>
signature MAGMA_SGP_FP =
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
  type <a href="#type-sgp">sgp</a>
  type <a href="#type-trans_sgp">trans_sgp</a>
  type <a href="#type-word">word</a> = int vector
  type <a href="#type-trans_elt">trans_elt</a> = int vector
  type <a href="#type-green_class">green_class</a> = {
    <a href="#fld-green_class.rep">rep</a> : trans_elt,
    <a href="#fld-green_class.elements">elements</a> : trans_elt list,
    <a href="#fld-green_class.isregular">isRegular</a> : bool
  }
  type <a href="#type-green_d_class">green_d_class</a> = {
    <a href="#fld-green_d_class.rep">rep</a> : trans_elt,
    <a href="#fld-green_d_class.lclasses">lClasses</a> : green_class list,
    <a href="#fld-green_d_class.rclasses">rClasses</a> : green_class list,
    <a href="#fld-green_d_class.hclasssize">hClassSize</a> : int,
    <a href="#fld-green_d_class.isregular">isRegular</a> : bool,
    <a href="#fld-green_d_class.schutzenberger">schutzenberger</a> : perm_grp
  }
  val <a href="#val-fpsemigroup">FPSemigroup</a> : int * (word * word) list -&gt; sgp
  val <a href="#val-fpmonoid">FPMonoid</a> : int * (word * word) list -&gt; sgp
  val <a href="#val-toddcoxeter">ToddCoxeter</a> : budget -&gt; sgp -&gt; (trans_sgp, int) MathError.decision
  val <a href="#val-transformationsemigroup">TransformationSemigroup</a> : budget -&gt; int * trans_elt list -&gt; (trans_sgp, int) MathError.decision
  val <a href="#val-order">Order</a> : trans_sgp -&gt; int
  val <a href="#val-idempotents">Idempotents</a> : trans_sgp -&gt; trans_elt list
  val <a href="#val-isregular">IsRegular</a> : trans_sgp -&gt; bool
  val <a href="#val-isinverse">IsInverse</a> : trans_sgp -&gt; bool
  val <a href="#val-lclasses">LClasses</a> : budget -&gt; trans_sgp -&gt; green_class list
  val <a href="#val-rclasses">RClasses</a> : budget -&gt; trans_sgp -&gt; green_class list
  val <a href="#val-hclasses">HClasses</a> : budget -&gt; trans_sgp -&gt; green_class list
  val <a href="#val-dclasses">DClasses</a> : budget -&gt; trans_sgp -&gt; green_d_class list
  val <a href="#val-jclasses">JClasses</a> : budget -&gt; trans_sgp -&gt; green_class list
  val <a href="#val-schutzenbergergroup">SchutzenbergerGroup</a> : budget -&gt; trans_sgp * trans_elt -&gt; perm_grp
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

### <a name="type-sgp"></a>`sgp`

```sml
type sgp
```

Finitely presented semigroup/monoid handle ([`FP_SEMIGROUP.t`](../../../math/group/sig/FP_SEMIGROUP.md#type-t), refined via `where type`).

### <a name="type-trans_sgp"></a>`trans_sgp`

```sml
type trans_sgp
```

Finite transformation semigroup handle ([`FP_SEMIGROUP.trans_semigroup`](../../../math/group/sig/FP_SEMIGROUP.md#type-trans_semigroup), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Positive generator word.

### <a name="type-trans_elt"></a>`trans_elt`

```sml
type trans_elt = int vector
```

0-based full transformation image vector.

### <a name="type-green_class"></a>`green_class`

```sml
type green_class = {
  rep : trans_elt,
  elements : trans_elt list,
  isRegular : bool
}
```

Single Green equivalence class matching [`FP_SEMIGROUP.green_class`](../../../math/group/sig/FP_SEMIGROUP.md#type-green_class).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-green_class.rep"></a>`rep` | `trans_elt` |  |
| <a name="fld-green_class.elements"></a>`elements` | `trans_elt list` |  |
| <a name="fld-green_class.isregular"></a>`isRegular` | `bool` |  |

### <a name="type-green_d_class"></a>`green_d_class`

```sml
type green_d_class = {
  rep : trans_elt,
  lClasses : green_class list,
  rClasses : green_class list,
  hClassSize : int,
  isRegular : bool,
  schutzenberger : perm_grp
}
```

Green `D`\-class record matching [`FP_SEMIGROUP.green_d_class`](../../../math/group/sig/FP_SEMIGROUP.md#type-green_d_class).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-green_d_class.rep"></a>`rep` | `trans_elt` |  |
| <a name="fld-green_d_class.lclasses"></a>`lClasses` | `green_class list` |  |
| <a name="fld-green_d_class.rclasses"></a>`rClasses` | `green_class list` |  |
| <a name="fld-green_d_class.hclasssize"></a>`hClassSize` | `int` |  |
| <a name="fld-green_d_class.isregular"></a>`isRegular` | `bool` |  |
| <a name="fld-green_d_class.schutzenberger"></a>`schutzenberger` | `perm_grp` |  |

### <a name="val-fpsemigroup"></a>`FPSemigroup`

```sml
val FPSemigroup : int * (word * word) list -> sgp
```

`FPSemigroup (n, rels)` builds `<x_1, ..., x_n | rels>` as a semigroup.

### <a name="val-fpmonoid"></a>`FPMonoid`

```sml
val FPMonoid : int * (word * word) list -> sgp
```

`FPMonoid (n, rels)` builds `<x_1, ..., x_n | rels>` as a monoid.

### <a name="val-toddcoxeter"></a>`ToddCoxeter`

```sml
val ToddCoxeter : budget -> sgp -> (trans_sgp, int) MathError.decision
```

`ToddCoxeter bdg s` enumerates `s` into a finite transformation semigroup.

### <a name="val-transformationsemigroup"></a>`TransformationSemigroup`

```sml
val TransformationSemigroup : budget -> int * trans_elt list -> (trans_sgp, int) MathError.decision
```

`TransformationSemigroup bdg (deg, gens)` closes `<gens>` on `{0, ..., deg - 1}`.

### <a name="val-order"></a>`Order`

```sml
val Order : trans_sgp -> int
```

`Order s` returns `|s|`.

### <a name="val-idempotents"></a>`Idempotents`

```sml
val Idempotents : trans_sgp -> trans_elt list
```

`Idempotents s` returns all idempotents of `s`.

### <a name="val-isregular"></a>`IsRegular`

```sml
val IsRegular : trans_sgp -> bool
```

`IsRegular s` tests whether `s` is a regular semigroup.

### <a name="val-isinverse"></a>`IsInverse`

```sml
val IsInverse : trans_sgp -> bool
```

`IsInverse s` tests whether `s` is an inverse semigroup.

### <a name="val-lclasses"></a>`LClasses`

```sml
val LClasses : budget -> trans_sgp -> green_class list
```

`LClasses bdg s` returns all Green `L`\-classes of `s`.

### <a name="val-rclasses"></a>`RClasses`

```sml
val RClasses : budget -> trans_sgp -> green_class list
```

`RClasses bdg s` returns all Green `R`\-classes of `s`.

### <a name="val-hclasses"></a>`HClasses`

```sml
val HClasses : budget -> trans_sgp -> green_class list
```

`HClasses bdg s` returns all Green `H`\-classes of `s`.

### <a name="val-dclasses"></a>`DClasses`

```sml
val DClasses : budget -> trans_sgp -> green_d_class list
```

`DClasses bdg s` returns all Green `D`\-classes with Schutzenberger groups.

### <a name="val-jclasses"></a>`JClasses`

```sml
val JClasses : budget -> trans_sgp -> green_class list
```

`JClasses bdg s` returns all Green `J`\-classes of `s`.

### <a name="val-schutzenbergergroup"></a>`SchutzenbergerGroup`

```sml
val SchutzenbergerGroup : budget -> trans_sgp * trans_elt -> perm_grp
```

`SchutzenbergerGroup bdg (s, x)` returns the Schutzenberger group of `H(x)`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_sgp\_sig.sml; do not edit.</sub>
