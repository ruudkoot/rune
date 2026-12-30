# signature MAGMA_GRP_RED

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_RED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_grp\_red\_sig.sml](../../../../../lib/compat/magma/lie/magma_grp_red_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_RED
structure MagmaGrpRed :> MAGMA_GRP_RED where type root_dtm = RootDatum.t and type 'k grp = 'k ReductiveGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k inner_form_class = 'k ReductiveGroup.inner_form_class
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpRed`](../str/MagmaGrpRed.md) | Typed Magma V2.30 reductive algebraic group compatibility facade (`H76`: [`MagmaGrpRed`](../str/MagmaGrpRed.md), new in V2.29), dispatching directly to [`ReductiveGroup`](#val-reductivegroup) and `Cartan`. | [lib/compat/magma/lie/magma\_grp\_red.sml](../../../../../lib/compat/magma/lie/magma_grp_red.sml) |

Typed Magma V2.30 reductive algebraic group compatibility facade (`H76`:
[`MagmaGrpRed`](../str/MagmaGrpRed.md), new in V2.29), wrapping [`REDUCTIVE_GROUP`](../../../math/lie/sig/REDUCTIVE_GROUP.md).

**Equivalents** Magma V2.30 `H76` (`Reductive Groups`), [`ReductiveGroup`](#val-reductivegroup),
[`RootDatum`](#val-rootdatum), [`CartanName`](#val-cartanname), [`ConnectedComponent`](#val-connectedcomponent), [`ComponentGroup`](#val-componentgroup),
[`SplittingField`](#val-splittingfield), [`MaximalTorus`](#val-maximaltorus), [`IsSplit`](#val-issplit), [`IsQuasiSplit`](#val-isquasisplit), [`IsReductive`](#val-isreductive),
[`IsSemisimple`](#val-issemisimple), [`LieAlgebra`](#val-liealgebra), [`GroupOfLieType`](#val-groupoflietype).

## Contents

[Types](#types) &middot;
[Construction and structural queries](#construction-and-structural-queries)

## Interface

<pre>
signature MAGMA_GRP_RED =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type <a href="#type-root_dtm">root_dtm</a>
  type 'k <a href="#type-grp">grp</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type 'k <a href="#type-grp_lie">grp_lie</a>
  type 'k <a href="#type-torus">torus</a> = {
    <a href="#fld-torus.rank">rank</a> : int,
    <a href="#fld-torus.issplit">isSplit</a> : bool,
    <a href="#fld-torus.basismatrices">basisMatrices</a> : 'k MatCtx.mat list,
    <a href="#fld-torus.splittingpolyopt">splittingPolyOpt</a> : 'k PolyCtx.poly option
  }
  type 'k <a href="#type-splitting_field_info">splitting_field_info</a> = {
    <a href="#fld-splitting_field_info.degree">degree</a> : int,
    <a href="#fld-splitting_field_info.definingpoly">definingPoly</a> : 'k PolyCtx.poly,
    <a href="#fld-splitting_field_info.isalreadysplit">isAlreadySplit</a> : bool,
    <a href="#fld-splitting_field_info.galoisorder">galoisOrder</a> : int
  }
  type 'k <a href="#type-inner_form_class">inner_form_class</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-reductivegroup">ReductiveGroup</a> : budget -&gt; 'k RingCtx.field_ctx * root_dtm -&gt; 'k grp
  val <a href="#val-generallineargroup">GeneralLinearGroup</a> : 'k RingCtx.field_ctx * int -&gt; 'k grp
  val <a href="#val-speciallineargroup">SpecialLinearGroup</a> : 'k RingCtx.field_ctx * int -&gt; 'k grp
  val <a href="#val-symplecticgroup">SymplecticGroup</a> : 'k RingCtx.field_ctx * int -&gt; 'k grp
  val <a href="#val-orthogonalgroup">OrthogonalGroup</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k grp
  val <a href="#val-specialorthogonalgroup">SpecialOrthogonalGroup</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k grp
  val <a href="#val-unitarygroup">UnitaryGroup</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k grp
  val <a href="#val-specialunitarygroup">SpecialUnitaryGroup</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k grp
  val <a href="#val-innerformfromquaternion">InnerFormFromQuaternion</a> : budget -&gt; 'k RingCtx.field_ctx * ('k * 'k) * int -&gt; 'k grp
  val <a href="#val-dimension">Dimension</a> : 'k grp -&gt; int
  val <a href="#val-rank">Rank</a> : 'k grp -&gt; int
  val <a href="#val-semisimplerank">SemisimpleRank</a> : 'k grp -&gt; int
  val <a href="#val-relativerank">RelativeRank</a> : 'k grp -&gt; int
  val <a href="#val-isconnected">IsConnected</a> : 'k grp -&gt; bool
  val <a href="#val-componentgroup">ComponentGroup</a> : 'k grp -&gt; AbelianGroup.t
  val <a href="#val-connectedcomponent">ConnectedComponent</a> : 'k grp -&gt; 'k grp
  val <a href="#val-isreductive">IsReductive</a> : 'k grp -&gt; bool
  val <a href="#val-issemisimple">IsSemisimple</a> : 'k grp -&gt; bool
  val <a href="#val-issplit">IsSplit</a> : 'k grp -&gt; bool
  val <a href="#val-isquasisplit">IsQuasiSplit</a> : 'k grp -&gt; bool
  val <a href="#val-rootdatum">RootDatum</a> : budget -&gt; 'k grp -&gt; root_dtm
  val <a href="#val-cartanname">CartanName</a> : budget -&gt; 'k grp -&gt; string
  val <a href="#val-splittingfield">SplittingField</a> : budget -&gt; 'k grp -&gt; 'k splitting_field_info
  val <a href="#val-maximaltorus">MaximalTorus</a> : budget -&gt; 'k grp -&gt; 'k torus
  val <a href="#val-maximalsplittorus">MaximalSplitTorus</a> : budget -&gt; 'k grp -&gt; 'k torus
  val <a href="#val-innerforminvariants">InnerFormInvariants</a> : budget -&gt; 'k grp -&gt; 'k inner_form_class
  val <a href="#val-liealgebra">LieAlgebra</a> : budget -&gt; 'k grp -&gt; 'k lie_alg
  val <a href="#val-groupoflietype">GroupOfLieType</a> : budget -&gt; 'k grp -&gt; 'k grp_lie option
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../../../math/lie/sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-root_dtm"></a>`root_dtm`

```sml
type root_dtm
```

Root datum handle ([`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-grp"></a>`grp`

```sml
type 'k grp
```

Reductive group handle ([`REDUCTIVE_GROUP.t`](../../../math/lie/sig/REDUCTIVE_GROUP.md#type-t), refined via `where type`).

### <a name="type-lie_alg"></a>`lie_alg`

```sml
type 'k lie_alg
```

Lie algebra handle ([`LIE_ALG.t`](../../../math/lie/sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-grp_lie"></a>`grp_lie`

```sml
type 'k grp_lie
```

Group of Lie type handle ([`GROUP_OF_LIE_TYPE.t`](../../../math/lie/sig/GROUP_OF_LIE_TYPE.md#type-t), refined via `where type`).

### <a name="type-torus"></a>`torus`

```sml
type 'k torus = {
  rank : int,
  isSplit : bool,
  basisMatrices : 'k MatCtx.mat list,
  splittingPolyOpt : 'k PolyCtx.poly option
}
```

Algebraic torus descriptor matching [`REDUCTIVE_GROUP.torus`](../../../math/lie/sig/REDUCTIVE_GROUP.md#val-torus).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torus.rank"></a>`rank` | `int` |  |
| <a name="fld-torus.issplit"></a>`isSplit` | `bool` |  |
| <a name="fld-torus.basismatrices"></a>`basisMatrices` | `'k MatCtx.mat list` |  |
| <a name="fld-torus.splittingpolyopt"></a>`splittingPolyOpt` | `'k PolyCtx.poly option` |  |

### <a name="type-splitting_field_info"></a>`splitting_field_info`

```sml
type 'k splitting_field_info = {
  degree : int,
  definingPoly : 'k PolyCtx.poly,
  isAlreadySplit : bool,
  galoisOrder : int
}
```

Splitting field descriptor matching [`REDUCTIVE_GROUP.splitting_field_info`](../../../math/lie/sig/REDUCTIVE_GROUP.md#type-splitting_field_info).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitting_field_info.degree"></a>`degree` | `int` |  |
| <a name="fld-splitting_field_info.definingpoly"></a>`definingPoly` | `'k PolyCtx.poly` |  |
| <a name="fld-splitting_field_info.isalreadysplit"></a>`isAlreadySplit` | `bool` |  |
| <a name="fld-splitting_field_info.galoisorder"></a>`galoisOrder` | `int` |  |

### <a name="type-inner_form_class"></a>`inner_form_class`

```sml
type 'k inner_form_class
```

Galois inner-form classification handle ([`REDUCTIVE_GROUP.inner_form_class`](../../../math/lie/sig/REDUCTIVE_GROUP.md#type-inner_form_class), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction and structural queries

### <a name="val-reductivegroup"></a>`ReductiveGroup`

```sml
val ReductiveGroup : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k grp
```

`ReductiveGroup bdg (ctx, rd)` constructs the split or quasi-split reductive group for root datum `rd`.

**Equivalents** Magma V2.30 [`ReductiveGroup`](#val-reductivegroup).

### <a name="val-generallineargroup"></a>`GeneralLinearGroup`

```sml
val GeneralLinearGroup : 'k RingCtx.field_ctx * int -> 'k grp
```

`GeneralLinearGroup (ctx, n)` constructs `GL_n` over `ctx`.

### <a name="val-speciallineargroup"></a>`SpecialLinearGroup`

```sml
val SpecialLinearGroup : 'k RingCtx.field_ctx * int -> 'k grp
```

`SpecialLinearGroup (ctx, n)` constructs `SL_n` over `ctx`.

### <a name="val-symplecticgroup"></a>`SymplecticGroup`

```sml
val SymplecticGroup : 'k RingCtx.field_ctx * int -> 'k grp
```

`SymplecticGroup (ctx, twoN)` constructs `Sp_{2n}` over `ctx`.

### <a name="val-orthogonalgroup"></a>`OrthogonalGroup`

```sml
val OrthogonalGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp
```

`OrthogonalGroup (ctx, ps)` constructs `O(V, Q)` from orthogonal [`PolarSpace.t`](../../../math/linalg/sig/POLAR_SPACE.md#type-t).

### <a name="val-specialorthogonalgroup"></a>`SpecialOrthogonalGroup`

```sml
val SpecialOrthogonalGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp
```

`SpecialOrthogonalGroup (ctx, ps)` constructs `SO(V, Q)` from orthogonal [`PolarSpace.t`](../../../math/linalg/sig/POLAR_SPACE.md#type-t).

### <a name="val-unitarygroup"></a>`UnitaryGroup`

```sml
val UnitaryGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp
```

`UnitaryGroup (ctx, ps)` constructs `U(V, H)` from Hermitian [`PolarSpace.t`](../../../math/linalg/sig/POLAR_SPACE.md#type-t).

### <a name="val-specialunitarygroup"></a>`SpecialUnitaryGroup`

```sml
val SpecialUnitaryGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp
```

`SpecialUnitaryGroup (ctx, ps)` constructs `SU(V, H)` from Hermitian [`PolarSpace.t`](../../../math/linalg/sig/POLAR_SPACE.md#type-t).

### <a name="val-innerformfromquaternion"></a>`InnerFormFromQuaternion`

```sml
val InnerFormFromQuaternion : budget -> 'k RingCtx.field_ctx * ('k * 'k) * int -> 'k grp
```

`InnerFormFromQuaternion bdg (ctx, (a, b), n)` builds inner form `SL_n(D)` from quaternion algebra `(a, b)_K`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k grp -> int
```

`Dimension g` returns the algebraic group dimension `dim g`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : 'k grp -> int
```

`Rank g` returns the absolute reductive rank of `g`.

### <a name="val-semisimplerank"></a>`SemisimpleRank`

```sml
val SemisimpleRank : 'k grp -> int
```

`SemisimpleRank g` returns the semisimple rank of `[G^0, G^0]`.

### <a name="val-relativerank"></a>`RelativeRank`

```sml
val RelativeRank : 'k grp -> int
```

`RelativeRank g` returns the `K`\-split rank of `g`.

### <a name="val-isconnected"></a>`IsConnected`

```sml
val IsConnected : 'k grp -> bool
```

`IsConnected g` tests whether `g = G^0`.

### <a name="val-componentgroup"></a>`ComponentGroup`

```sml
val ComponentGroup : 'k grp -> AbelianGroup.t
```

`ComponentGroup g` returns `G / G^0` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-connectedcomponent"></a>`ConnectedComponent`

```sml
val ConnectedComponent : 'k grp -> 'k grp
```

`ConnectedComponent g` returns the identity component `G^0` of `g`.

### <a name="val-isreductive"></a>`IsReductive`

```sml
val IsReductive : 'k grp -> bool
```

`IsReductive g` tests whether `g` is reductive.

### <a name="val-issemisimple"></a>`IsSemisimple`

```sml
val IsSemisimple : 'k grp -> bool
```

`IsSemisimple g` tests whether `g` is semisimple.

### <a name="val-issplit"></a>`IsSplit`

```sml
val IsSplit : 'k grp -> bool
```

`IsSplit g` tests whether `g` is split over its base field.

### <a name="val-isquasisplit"></a>`IsQuasiSplit`

```sml
val IsQuasiSplit : 'k grp -> bool
```

`IsQuasiSplit g` tests whether `g` is quasi-split over its base field.

### <a name="val-rootdatum"></a>`RootDatum`

```sml
val RootDatum : budget -> 'k grp -> root_dtm
```

`RootDatum bdg g` returns the root datum of `G^0`.

### <a name="val-cartanname"></a>`CartanName`

```sml
val CartanName : budget -> 'k grp -> string
```

`CartanName bdg g` returns the canonical Cartan name string of `G^0`.

### <a name="val-splittingfield"></a>`SplittingField`

```sml
val SplittingField : budget -> 'k grp -> 'k splitting_field_info
```

`SplittingField bdg g` computes the minimal splitting field descriptor of `g`.

### <a name="val-maximaltorus"></a>`MaximalTorus`

```sml
val MaximalTorus : budget -> 'k grp -> 'k torus
```

`MaximalTorus bdg g` computes a maximal `K`\-torus of `g`.

### <a name="val-maximalsplittorus"></a>`MaximalSplitTorus`

```sml
val MaximalSplitTorus : budget -> 'k grp -> 'k torus
```

`MaximalSplitTorus bdg g` computes a maximal `K`\-split torus of `g`.

### <a name="val-innerforminvariants"></a>`InnerFormInvariants`

```sml
val InnerFormInvariants : budget -> 'k grp -> 'k inner_form_class
```

`InnerFormInvariants bdg g` returns the Galois cohomology / quaternion-algebra and Tits-index invariants of `g`.

### <a name="val-liealgebra"></a>`LieAlgebra`

```sml
val LieAlgebra : budget -> 'k grp -> 'k lie_alg
```

`LieAlgebra bdg g` returns the tangent Lie algebra `Lie(g)`.

### <a name="val-groupoflietype"></a>`GroupOfLieType`

```sml
val GroupOfLieType : budget -> 'k grp -> 'k grp_lie option
```

`GroupOfLieType bdg g` returns `SOME G_lie` when `g` is split or quasi-split connected, else `NONE`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_grp\_red\_sig.sml; do not edit.</sub>
