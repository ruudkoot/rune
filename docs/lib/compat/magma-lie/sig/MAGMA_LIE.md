# signature MAGMA_LIE

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_LIE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_lie\_sig.sml](../../../../../lib/compat/magma/lie/magma_lie_sig.sml) |

## Synopsis

```sml
signature MAGMA_LIE
structure MagmaLie :> MAGMA_LIE where type cartan = Cartan.t and type root_sys = RootSys.t and type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type coxeter_grp = CoxeterGroup.t and type reflection_grp = ReflectionGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k reductive_grp = 'k ReductiveGroup.t and type 'k lie_bundle = 'k Lie.lie_bundle
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaLie`](../str/MagmaLie.md) | Typed Magma V2.30 unified Lie-theory facade (`H104`: [`MagmaLie`](../str/MagmaLie.md)), dispatching directly to `Lie`. | [lib/compat/magma/lie/magma\_lie.sml](../../../../../lib/compat/magma/lie/magma_lie.sml) |

Typed Magma V2.30 unified Lie-theory facade (`H104`: [`MagmaLie`](../str/MagmaLie.md)), wrapping
[`LIE`](../../../math/lie/sig/LIE.md) for cross-conversions across Cartan systems, root systems, root data,
Coxeter/reflection groups, Lie algebras, groups of Lie type, and reductive
groups.

**Equivalents** Magma V2.30 `H104` (`Introduction to Lie Theory`),
`CartanName`, `RootSystem`, [`RootDatum`](../../../math/lie/str/RootDatum.md), [`CoxeterGroup`](../../../math/lie/str/CoxeterGroup.md), `WeylGroup`,
[`ReflectionGroup`](../../../math/lie/str/ReflectionGroup.md), `LieAlgebra`, [`GroupOfLieType`](../../../math/lie/str/GroupOfLieType.md), [`ReductiveGroup`](../../../math/lie/str/ReductiveGroup.md), `Dual`.

## Contents

[Types](#types) &middot;
[Unified construction and cross-conversions](#unified-construction-and-cross-conversions)

## Interface

<pre>
signature MAGMA_LIE =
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
  type <a href="#type-cartan">cartan</a>
  type <a href="#type-root_sys">root_sys</a>
  type <a href="#type-root_dtm">root_dtm</a>
  type <a href="#type-isogeny_type">isogeny_type</a>
  type <a href="#type-coxeter_grp">coxeter_grp</a>
  type <a href="#type-reflection_grp">reflection_grp</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type 'k <a href="#type-grp_lie">grp_lie</a>
  type 'k <a href="#type-reductive_grp">reductive_grp</a>
  type 'k <a href="#type-lie_bundle">lie_bundle</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-liebundle">LieBundle</a> : budget -&gt; 'k RingCtx.field_ctx * string * isogeny_type -&gt; 'k lie_bundle
  val <a href="#val-rootsystemofcartan">RootSystemOfCartan</a> : budget -&gt; cartan -&gt; root_sys
  val <a href="#val-rootdatumofcartan">RootDatumOfCartan</a> : budget -&gt; cartan * isogeny_type -&gt; root_dtm
  val <a href="#val-rootdatumofrootsystem">RootDatumOfRootSystem</a> : budget -&gt; root_sys * isogeny_type -&gt; root_dtm
  val <a href="#val-rootsystemofrootdatum">RootSystemOfRootDatum</a> : root_dtm -&gt; root_sys
  val <a href="#val-weylgroupofrootsystem">WeylGroupOfRootSystem</a> : budget -&gt; root_sys -&gt; coxeter_grp
  val <a href="#val-weylgroupofrootdatum">WeylGroupOfRootDatum</a> : budget -&gt; root_dtm -&gt; coxeter_grp
  val <a href="#val-reflectiongroupofrootsystem">ReflectionGroupOfRootSystem</a> : budget -&gt; root_sys -&gt; reflection_grp
  val <a href="#val-liealgebraofrootdatum">LieAlgebraOfRootDatum</a> : budget -&gt; 'k RingCtx.field_ctx * root_dtm -&gt; 'k lie_alg
  val <a href="#val-groupoflietypeofrootdatum">GroupOfLieTypeOfRootDatum</a> : budget -&gt; 'k RingCtx.field_ctx * root_dtm -&gt; 'k grp_lie
  val <a href="#val-reductivegroupofrootdatum">ReductiveGroupOfRootDatum</a> : budget -&gt; 'k RingCtx.field_ctx * root_dtm -&gt; 'k reductive_grp
  val <a href="#val-rootdatumofliealgebra">RootDatumOfLieAlgebra</a> : budget -&gt; 'k lie_alg -&gt; root_dtm option
  val <a href="#val-rootdatumofgroupoflietype">RootDatumOfGroupOfLieType</a> : 'k grp_lie -&gt; root_dtm
  val <a href="#val-rootdatumofreductivegroup">RootDatumOfReductiveGroup</a> : budget -&gt; 'k reductive_grp -&gt; root_dtm
  val <a href="#val-liealgebraofgroupoflietype">LieAlgebraOfGroupOfLieType</a> : budget -&gt; 'k grp_lie -&gt; 'k lie_alg
  val <a href="#val-liealgebraofreductivegroup">LieAlgebraOfReductiveGroup</a> : budget -&gt; 'k reductive_grp -&gt; 'k lie_alg
  val <a href="#val-dualrootsystem">DualRootSystem</a> : root_sys -&gt; root_sys
  val <a href="#val-dualrootdatum">DualRootDatum</a> : root_dtm -&gt; root_dtm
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

### <a name="type-cartan"></a>`cartan`

```sml
type cartan
```

Coxeter/Cartan system handle ([`CARTAN.t`](../../../math/lie/sig/CARTAN.md#type-t), refined via `where type`).

### <a name="type-root_sys"></a>`root_sys`

```sml
type root_sys
```

Root system handle ([`ROOT_SYS.t`](../../../math/lie/sig/ROOT_SYS.md#type-t), refined via `where type`).

### <a name="type-root_dtm"></a>`root_dtm`

```sml
type root_dtm
```

Root datum handle ([`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-isogeny_type"></a>`isogeny_type`

```sml
type isogeny_type
```

Isogeny specification handle ([`ROOT_DATUM.isogeny_type`](../../../math/lie/sig/ROOT_DATUM.md#type-isogeny_type), refined via `where type`).

### <a name="type-coxeter_grp"></a>`coxeter_grp`

```sml
type coxeter_grp
```

Coxeter/Weyl group handle ([`COXETER_GROUP.t`](../../../math/lie/sig/COXETER_GROUP.md#type-t), refined via `where type`).

### <a name="type-reflection_grp"></a>`reflection_grp`

```sml
type reflection_grp
```

Reflection group handle ([`REFLECTION_GROUP.t`](../../../math/lie/sig/REFLECTION_GROUP.md#type-t), refined via `where type`).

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

### <a name="type-reductive_grp"></a>`reductive_grp`

```sml
type 'k reductive_grp
```

Reductive algebraic group handle ([`REDUCTIVE_GROUP.t`](../../../math/lie/sig/REDUCTIVE_GROUP.md#type-t), refined via `where type`).

### <a name="type-lie_bundle"></a>`lie_bundle`

```sml
type 'k lie_bundle
```

Unified Lie bundle handle ([`LIE.lie_bundle`](../../../math/lie/sig/LIE.md#type-lie_bundle), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Unified construction and cross-conversions

### <a name="val-liebundle"></a>`LieBundle`

```sml
val LieBundle : budget -> 'k RingCtx.field_ctx * string * isogeny_type -> 'k lie_bundle
```

`LieBundle bdg (ctx, name, isog)` builds a coherent bundle of all Lie structures for `name` over `ctx`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-rootsystemofcartan"></a>`RootSystemOfCartan`

```sml
val RootSystemOfCartan : budget -> cartan -> root_sys
```

`RootSystemOfCartan bdg c` converts finite `c` to its [`ROOT_SYS.t`](../../../math/lie/sig/ROOT_SYS.md#type-t).

### <a name="val-rootdatumofcartan"></a>`RootDatumOfCartan`

```sml
val RootDatumOfCartan : budget -> cartan * isogeny_type -> root_dtm
```

`RootDatumOfCartan bdg (c, isog)` converts finite crystallographic `c` to a [`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t).

### <a name="val-rootdatumofrootsystem"></a>`RootDatumOfRootSystem`

```sml
val RootDatumOfRootSystem : budget -> root_sys * isogeny_type -> root_dtm
```

`RootDatumOfRootSystem bdg (rs, isog)` upgrades crystallographic `rs` to a [`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t).

### <a name="val-rootsystemofrootdatum"></a>`RootSystemOfRootDatum`

```sml
val RootSystemOfRootDatum : root_dtm -> root_sys
```

`RootSystemOfRootDatum rd` extracts the [`ROOT_SYS.t`](../../../math/lie/sig/ROOT_SYS.md#type-t) of `rd`.

### <a name="val-weylgroupofrootsystem"></a>`WeylGroupOfRootSystem`

```sml
val WeylGroupOfRootSystem : budget -> root_sys -> coxeter_grp
```

`WeylGroupOfRootSystem bdg rs` builds the Weyl/Coxeter group of `rs`.

### <a name="val-weylgroupofrootdatum"></a>`WeylGroupOfRootDatum`

```sml
val WeylGroupOfRootDatum : budget -> root_dtm -> coxeter_grp
```

`WeylGroupOfRootDatum bdg rd` builds the Weyl group of `rd`.

### <a name="val-reflectiongroupofrootsystem"></a>`ReflectionGroupOfRootSystem`

```sml
val ReflectionGroupOfRootSystem : budget -> root_sys -> reflection_grp
```

`ReflectionGroupOfRootSystem bdg rs` builds the real reflection group of `rs`.

### <a name="val-liealgebraofrootdatum"></a>`LieAlgebraOfRootDatum`

```sml
val LieAlgebraOfRootDatum : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k lie_alg
```

`LieAlgebraOfRootDatum bdg (ctx, rd)` builds the split Chevalley Lie algebra of `rd` over `ctx`.

### <a name="val-groupoflietypeofrootdatum"></a>`GroupOfLieTypeOfRootDatum`

```sml
val GroupOfLieTypeOfRootDatum : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k grp_lie
```

`GroupOfLieTypeOfRootDatum bdg (ctx, rd)` builds the split Chevalley group of Lie type `G(rd, ctx)`.

### <a name="val-reductivegroupofrootdatum"></a>`ReductiveGroupOfRootDatum`

```sml
val ReductiveGroupOfRootDatum : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k reductive_grp
```

`ReductiveGroupOfRootDatum bdg (ctx, rd)` builds the reductive algebraic group of `rd` over `ctx`.

### <a name="val-rootdatumofliealgebra"></a>`RootDatumOfLieAlgebra`

```sml
val RootDatumOfLieAlgebra : budget -> 'k lie_alg -> root_dtm option
```

`RootDatumOfLieAlgebra bdg l` extracts or classifies the root datum of split reductive `l`, else `NONE`.

### <a name="val-rootdatumofgroupoflietype"></a>`RootDatumOfGroupOfLieType`

```sml
val RootDatumOfGroupOfLieType : 'k grp_lie -> root_dtm
```

`RootDatumOfGroupOfLieType g` extracts the root datum of `g`.

### <a name="val-rootdatumofreductivegroup"></a>`RootDatumOfReductiveGroup`

```sml
val RootDatumOfReductiveGroup : budget -> 'k reductive_grp -> root_dtm
```

`RootDatumOfReductiveGroup bdg g` extracts the root datum of reductive group `g`.

### <a name="val-liealgebraofgroupoflietype"></a>`LieAlgebraOfGroupOfLieType`

```sml
val LieAlgebraOfGroupOfLieType : budget -> 'k grp_lie -> 'k lie_alg
```

`LieAlgebraOfGroupOfLieType bdg g` constructs the Chevalley Lie algebra of `g`.

### <a name="val-liealgebraofreductivegroup"></a>`LieAlgebraOfReductiveGroup`

```sml
val LieAlgebraOfReductiveGroup : budget -> 'k reductive_grp -> 'k lie_alg
```

`LieAlgebraOfReductiveGroup bdg g` constructs the tangent Lie algebra of reductive group `g`.

### <a name="val-dualrootsystem"></a>`DualRootSystem`

```sml
val DualRootSystem : root_sys -> root_sys
```

`DualRootSystem rs` returns the dual root system of `rs`.

### <a name="val-dualrootdatum"></a>`DualRootDatum`

```sml
val DualRootDatum : root_dtm -> root_dtm
```

`DualRootDatum rd` returns the Langlands dual root datum of `rd`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_lie\_sig.sml; do not edit.</sub>
