# signature MAGMA_GRP_MAT

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_MAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_mat\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_MAT
structure MagmaGrpMat :> MAGMA_GRP_MAT where type 'a grp = 'a MatGroup.t and type perm_grp = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpMat`](../str/MagmaGrpMat.md) | Magma V2.30 matrix groups over general rings (`H66`). | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../../lib/compat/magma/group/magma_grp_mat.sml) |

Magma V2.30 matrix groups over general rings (`H66`).

**Equivalents** Magma V2.30 `H66` (`Matrix Groups over General Rings`),
[`MatrixGroup`](#val-matrixgroup), [`GL`](#val-gl), [`SL`](#val-sl), [`Sp`](#val-sp), [`GO`](#val-go), [`SO`](#val-so), [`Omega`](#val-omega), [`GU`](#val-gu), [`SU`](#val-su).

## Interface

<pre>
signature MAGMA_GRP_MAT =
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
  type <a href="#type-perm_grp">perm_grp</a>
  val <a href="#val-matrixgroup">MatrixGroup</a> : 'a RingCtx.ring_ctx * int * 'a MatCtx.mat list -&gt; 'a grp
  val <a href="#val-gl">GL</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a grp
  val <a href="#val-sl">SL</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a grp
  val <a href="#val-sp">Sp</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a grp
  val <a href="#val-go">GO</a> : 'a RingCtx.finite_field_ctx * int * int -&gt; 'a grp
  val <a href="#val-so">SO</a> : 'a RingCtx.finite_field_ctx * int * int -&gt; 'a grp
  val <a href="#val-omega">Omega</a> : 'a RingCtx.finite_field_ctx * int * int -&gt; 'a grp
  val <a href="#val-gu">GU</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a grp
  val <a href="#val-su">SU</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a grp
  val <a href="#val-degree">Degree</a> : 'a grp -&gt; int
  val <a href="#val-generators">Generators</a> : 'a grp -&gt; 'a MatCtx.mat list
  val <a href="#val-directproduct">DirectProduct</a> : 'a grp * 'a grp -&gt; 'a grp
  val <a href="#val-tensorproduct">TensorProduct</a> : 'a grp * 'a grp -&gt; 'a grp
  val <a href="#val-permutationgroup">PermutationGroup</a> : budget -&gt; 'a grp -&gt; (perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom, int) MathError.decision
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

General matrix group handle ([`MAT_GROUP.t`](../../../math/group/sig/MAT_GROUP.md#type-t), refined via `where type`).

### <a name="type-perm_grp"></a>`perm_grp`

```sml
type perm_grp
```

Permutation group handle ([`PERM_GROUP.t`](../../../math/group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="val-matrixgroup"></a>`MatrixGroup`

```sml
val MatrixGroup : 'a RingCtx.ring_ctx * int * 'a MatCtx.mat list -> 'a grp
```

`MatrixGroup (ctx, d, gens)` constructs a degree-`d` matrix group over `ctx`.

### <a name="val-gl"></a>`GL`

```sml
val GL : 'a RingCtx.finite_field_ctx * int -> 'a grp
```

`GL (ctx, d)` constructs `GL(d, q)` over `ctx`.

### <a name="val-sl"></a>`SL`

```sml
val SL : 'a RingCtx.finite_field_ctx * int -> 'a grp
```

`SL (ctx, d)` constructs `SL(d, q)` over `ctx`.

### <a name="val-sp"></a>`Sp`

```sml
val Sp : 'a RingCtx.finite_field_ctx * int -> 'a grp
```

`Sp (ctx, d)` constructs `Sp(d, q)` for even `d >= 2`.

### <a name="val-go"></a>`GO`

```sml
val GO : 'a RingCtx.finite_field_ctx * int * int -> 'a grp
```

`GO (ctx, d, sign)` constructs `GO(d, q)` (`sign in {0, 1, ~1}`).

### <a name="val-so"></a>`SO`

```sml
val SO : 'a RingCtx.finite_field_ctx * int * int -> 'a grp
```

`SO (ctx, d, sign)` constructs `SO(d, q)`.

### <a name="val-omega"></a>`Omega`

```sml
val Omega : 'a RingCtx.finite_field_ctx * int * int -> 'a grp
```

`Omega (ctx, d, sign)` constructs `Omega(d, q)`.

### <a name="val-gu"></a>`GU`

```sml
val GU : 'a RingCtx.finite_field_ctx * int -> 'a grp
```

`GU (ctx, d)` constructs `GU(d, q)` over `F_{q^2}`.

### <a name="val-su"></a>`SU`

```sml
val SU : 'a RingCtx.finite_field_ctx * int -> 'a grp
```

`SU (ctx, d)` constructs `SU(d, q)` over `F_{q^2}`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a grp -> int
```

`Degree g` returns matrix dimension `d`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : 'a grp -> 'a MatCtx.mat list
```

`Generators g` returns the generating matrices of `g`.

### <a name="val-directproduct"></a>`DirectProduct`

```sml
val DirectProduct : 'a grp * 'a grp -> 'a grp
```

`DirectProduct (g1, g2)` builds the block-diagonal direct product.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : 'a grp * 'a grp -> 'a grp
```

`TensorProduct (g1, g2)` builds the Kronecker tensor product group.

### <a name="val-permutationgroup"></a>`PermutationGroup`

```sml
val PermutationGroup : budget -> 'a grp -> (perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom, int) MathError.decision
```

`PermutationGroup bdg g` constructs a faithful permutation rep for small finite `g`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_mat\_sig.sml; do not edit.</sub>
