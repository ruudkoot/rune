# signature MAT_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **MAT_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/math/group/mat\_group\_sig.sml](../../../../../lib/math/group/mat_group_sig.sml) |

## Synopsis

```sml
signature MAT_GROUP
structure MatGroup :> MAT_GROUP where type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MatGroup`](../str/MatGroup.md) | Matrix groups over arbitrary rings (`H66`) following Rune's global Magma/GAP row-vector right-action convention (`v \|-> v * g`, 0-based matrix indexing). | [lib/math/group/mat\_group.sml](../../../../../lib/math/group/mat_group.sml) |

Matrix groups over arbitrary rings (`H66`) following Rune's global Magma/GAP
row-vector right-action convention (`v |-> v * g`, 0-based matrix indexing).

Provides validated invertible generator storage over any [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx),
classical matrix group constructors (`GL`, `SL`, `Sp`, `GO`, `SO`, `Omega`,
`GU`, `SU`) over finite fields, row-vector orbit actions, and faithful
permutation representations for small finite matrix groups.

**Equivalents** Magma V2.30 `H66` (`Matrix Groups over General Rings`),
`MatrixGroup`, `GeneralLinearGroup`, `SpecialLinearGroup`,
`SymplecticGroup`, `GeneralOrthogonalGroup`, `SpecialOrthogonalGroup`,
`Omega`, `GeneralUnitaryGroup`, `SpecialUnitaryGroup`, `DirectProduct`,
`TensorProduct`, `PermutationGroup`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Row-vector actions and small permutation representation](#row-vector-actions-and-small-permutation-representation) &middot;
[Classical group constructors over finite fields](#classical-group-constructors-over-finite-fields) &middot;
[Composite constructions and homomorphisms](#composite-constructions-and-homomorphisms)

## Interface

<pre>
signature MAT_GROUP =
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
  type 'a <a href="#type-t">t</a>
  val <a href="#val-fromgens">fromGens</a> : 'a RingCtx.ring_ctx * int * 'a MatCtx.mat list -&gt; 'a t
  val <a href="#val-ringctx">ringCtx</a> : 'a t -&gt; 'a RingCtx.ring_ctx
  val <a href="#val-degree">degree</a> : 'a t -&gt; int
  val <a href="#val-generators">generators</a> : 'a t -&gt; 'a MatCtx.mat list
  val <a href="#val-identity">identity</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-groupctx">groupCtx</a> : 'a t -&gt; 'a MatCtx.mat RingCtx.group_ctx
  val <a href="#val-istrivial">isTrivial</a> : 'a t -&gt; bool
  val <a href="#val-isabelian">isAbelian</a> : 'a t -&gt; bool
  val <a href="#val-actrow">actRow</a> : 'a RingCtx.ring_ctx -&gt; 'a vector * 'a MatCtx.mat -&gt; 'a vector
  val <a href="#val-orbitrow">orbitRow</a> : budget -&gt; 'a t * 'a vector -&gt; ('a vector list, 'a vector list) MathError.decision
  val <a href="#val-permrep">permRep</a> : budget -&gt; 'a t -&gt; ({<a href="#fld-permrep.permgroup">permGroup</a> : perm_group, <a href="#fld-permrep.hom">hom</a> : ('a MatCtx.mat, Perm.t) MathMap.hom}, int) MathError.decision
  val <a href="#val-gl">gl</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a t
  val <a href="#val-sl">sl</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a t
  val <a href="#val-sp">sp</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a t
  val <a href="#val-go">go</a> : 'a RingCtx.finite_field_ctx * int * int -&gt; 'a t
  val <a href="#val-so">so</a> : 'a RingCtx.finite_field_ctx * int * int -&gt; 'a t
  val <a href="#val-omega">omega</a> : 'a RingCtx.finite_field_ctx * int * int -&gt; 'a t
  val <a href="#val-gu">gu</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a t
  val <a href="#val-su">su</a> : 'a RingCtx.finite_field_ctx * int -&gt; 'a t
  val <a href="#val-monomialgroup">monomialGroup</a> : 'a RingCtx.ring_ctx * int * 'a list * Perm.t list -&gt; 'a t
  val <a href="#val-directproduct">directProduct</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-tensorproduct">tensorProduct</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-inducedactiononsubspace">inducedActionOnSubspace</a> : 'a RingCtx.field_ctx -&gt; 'a t * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-homfromimages">homFromImages</a> : 'a t * 'b RingCtx.group_ctx * 'b list -&gt; ('a MatCtx.mat, 'b) MathMap.hom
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

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable matrix group of degree `d` over `'a RingCtx.ring_ctx`.

## Construction and inspection

### <a name="val-fromgens"></a>`fromGens`

```sml
val fromGens : 'a RingCtx.ring_ctx * int * 'a MatCtx.mat list -> 'a t
```

`fromGens (ctx, deg, gens)` builds a matrix group of degree `deg` from invertible generators `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if any matrix is non-square, wrong size, or non-invertible.

**Equivalents** Magma V2.30 `MatrixGroup`.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : 'a t -> 'a RingCtx.ring_ctx
```

`ringCtx g` returns the entry [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx) of `g`.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a t -> int
```

`degree g` returns the matrix dimension `d`.

### <a name="val-generators"></a>`generators`

```sml
val generators : 'a t -> 'a MatCtx.mat list
```

`generators g` returns the generating matrices of `g`.

### <a name="val-identity"></a>`identity`

```sml
val identity : 'a t -> 'a MatCtx.mat
```

`identity g` returns the `d`\-by-`d` identity matrix over `ringCtx g`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : 'a t -> 'a MatCtx.mat RingCtx.group_ctx
```

`groupCtx g` exposes the ambient matrix multiplication group as a [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

### <a name="val-istrivial"></a>`isTrivial`

```sml
val isTrivial : 'a t -> bool
```

`isTrivial g` returns `true` iff every generator of `g` is the identity matrix.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : 'a t -> bool
```

`isAbelian g` returns `true` iff all generators of `g` commute pairwise.

## Row-vector actions and small permutation representation

### <a name="val-actrow"></a>`actRow`

```sml
val actRow : 'a RingCtx.ring_ctx -> 'a vector * 'a MatCtx.mat -> 'a vector
```

`actRow ctx (v, m)` computes the right row-vector image `v * m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if dimensions disagree.

### <a name="val-orbitrow"></a>`orbitRow`

```sml
val orbitRow : budget -> 'a t * 'a vector -> ('a vector list, 'a vector list) MathError.decision
```

`orbitRow bdg (g, v)` computes the row-vector orbit `{v * x : x in g}` bounded by `#maxCosets bdg`.

### <a name="val-permrep"></a>`permRep`

```sml
val permRep : budget -> 'a t -> ({permGroup : perm_group, hom : ('a MatCtx.mat, Perm.t) MathMap.hom}, int) MathError.decision
```

`permRep bdg g` constructs a faithful permutation rep of small finite `g` via row-vector orbits.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) cleanly if orbit closure exceeds `#maxCosets bdg`.

**Equivalents** Magma V2.30 `PermutationGroup` on `GrpMat`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-permrep.permgroup"></a>`permGroup` | `perm_group` |  |
| <a name="fld-permrep.hom"></a>`hom` | `('a MatCtx.mat, Perm.t) MathMap.hom` |  |

## Classical group constructors over finite fields

### <a name="val-gl"></a>`gl`

```sml
val gl : 'a RingCtx.finite_field_ctx * int -> 'a t
```

`gl (ctx, d)` constructs generating matrices for `GL(d, q)` over `ctx` (`d >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1`.

**Equivalents** Magma V2.30 `GL`, `GeneralLinearGroup`.

### <a name="val-sl"></a>`sl`

```sml
val sl : 'a RingCtx.finite_field_ctx * int -> 'a t
```

`sl (ctx, d)` constructs generating matrices for `SL(d, q)` over `ctx` (`d >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1`.

**Equivalents** Magma V2.30 `SL`, `SpecialLinearGroup`.

### <a name="val-sp"></a>`sp`

```sml
val sp : 'a RingCtx.finite_field_ctx * int -> 'a t
```

`sp (ctx, d)` constructs generating matrices for symplectic `Sp(d, q)` (even `d >= 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 2` or `d` is odd.

**Equivalents** Magma V2.30 `Sp`, `SymplecticGroup`.

### <a name="val-go"></a>`go`

```sml
val go : 'a RingCtx.finite_field_ctx * int * int -> 'a t
```

`go (ctx, d, sign)` constructs `GO(d, q)` (`sign = 0` for odd `d`, `sign in {1, ~1}` for even `d`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `(d, sign)`.

**Equivalents** Magma V2.30 `GO`, `GOPlus`, `GOMinus`.

### <a name="val-so"></a>`so`

```sml
val so : 'a RingCtx.finite_field_ctx * int * int -> 'a t
```

`so (ctx, d, sign)` constructs `SO(d, q)` (`sign in {0, 1, ~1}`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `(d, sign)`.

**Equivalents** Magma V2.30 `SO`, `SOPlus`, `SOMinus`.

### <a name="val-omega"></a>`omega`

```sml
val omega : 'a RingCtx.finite_field_ctx * int * int -> 'a t
```

`omega (ctx, d, sign)` constructs `Omega(d, q)` (`sign in {0, 1, ~1}`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `(d, sign)`.

**Equivalents** Magma V2.30 `Omega`, `OmegaPlus`, `OmegaMinus`.

### <a name="val-gu"></a>`gu`

```sml
val gu : 'a RingCtx.finite_field_ctx * int -> 'a t
```

`gu (ctx, d)` constructs `GU(d, q)` over `F_{q^2}` (requires even `#degree ctx`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1` or `#degree ctx` is odd.

**Equivalents** Magma V2.30 `GU`, `GeneralUnitaryGroup`.

### <a name="val-su"></a>`su`

```sml
val su : 'a RingCtx.finite_field_ctx * int -> 'a t
```

`su (ctx, d)` constructs `SU(d, q)` over `F_{q^2}` (requires even `#degree ctx`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1` or `#degree ctx` is odd.

**Equivalents** Magma V2.30 `SU`, `SpecialUnitaryGroup`.

## Composite constructions and homomorphisms

### <a name="val-monomialgroup"></a>`monomialGroup`

```sml
val monomialGroup : 'a RingCtx.ring_ctx * int * 'a list * Perm.t list -> 'a t
```

`monomialGroup (ctx, d, scalars, perms)` constructs the monomial matrix group generated by diagonals and permutations.

### <a name="val-directproduct"></a>`directProduct`

```sml
val directProduct : 'a t * 'a t -> 'a t
```

`directProduct (g1, g2)` builds the block-diagonal direct product of `g1` and `g2`.

**Equivalents** Magma V2.30 `DirectProduct`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : 'a t * 'a t -> 'a t
```

`tensorProduct (g1, g2)` builds the Kronecker tensor product matrix group `g1 (x) g2`.

**Equivalents** Magma V2.30 `TensorProduct`.

### <a name="val-inducedactiononsubspace"></a>`inducedActionOnSubspace`

```sml
val inducedActionOnSubspace : 'a RingCtx.field_ctx -> 'a t * 'a MatCtx.mat -> 'a t
```

`inducedActionOnSubspace ctx (g, subBasis)` restricts `g` to an invariant row subspace with basis `subBasis`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `subBasis` is not `g`\-invariant.

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : 'a t * 'b RingCtx.group_ctx * 'b list -> ('a MatCtx.mat, 'b) MathMap.hom
```

`homFromImages (g, dst, images)` constructs a homomorphism on generators of `g` into `dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `length images <> length (generators g)`.

---

<sub>Generated by runedoc from lib/math/group/mat\_group\_sig.sml; do not edit.</sub>
