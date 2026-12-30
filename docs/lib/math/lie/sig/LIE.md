# signature LIE

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **LIE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/lie\_sig.sml](../../../../../lib/math/lie/lie_sig.sml) |

## Synopsis

```sml
signature LIE
structure Lie :> LIE where type cartan = Cartan.t and type cartan_name = Cartan.cartan_name and type root_sys = RootSys.t and type root_datum = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type coxeter_grp = CoxeterGroup.t and type reflection_grp = ReflectionGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k reductive_grp = 'k ReductiveGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lie`](../str/Lie.md) | Unified Lie theory architecture and cross-conversions (`H104`) linking [`CARTAN`](../sig/CARTAN.md), [`ROOT_SYS`](../sig/ROOT_SYS.md), [`ROOT_DATUM`](../sig/ROOT_DATUM.md), [`COXETER_GROUP`](../sig/COXETER_GROUP.md), [`REFLECTION_GROUP`](../sig/REFLECTION_GROUP.md), [`LIE_ALG`](../sig/LIE_ALG.md), [`GROUP_OF_LIE_TYPE`](../sig/GROUP_OF_LIE_TYPE.md), and [`REDUCTIVE_GROUP`](../sig/REDUCTIVE_GROUP.md). | [lib/math/lie/lie.sml](../../../../../lib/math/lie/lie.sml) |

Unified Lie theory architecture and cross-conversions (`H104`) linking
[`CARTAN`](../sig/CARTAN.md), [`ROOT_SYS`](../sig/ROOT_SYS.md), [`ROOT_DATUM`](../sig/ROOT_DATUM.md), [`COXETER_GROUP`](../sig/COXETER_GROUP.md), [`REFLECTION_GROUP`](../sig/REFLECTION_GROUP.md),
[`LIE_ALG`](../sig/LIE_ALG.md), [`GROUP_OF_LIE_TYPE`](../sig/GROUP_OF_LIE_TYPE.md), and [`REDUCTIVE_GROUP`](../sig/REDUCTIVE_GROUP.md).

Provides single-step bundle construction from a Cartan name or root datum
and canonical conversions across all eight Lie-theoretic structures.

**Equivalents** Magma V2.30 `H104` (`Introduction to Lie Theory`),
`CartanName`, `RootSystem`, [`RootDatum`](../str/RootDatum.md), [`CoxeterGroup`](../str/CoxeterGroup.md), `WeylGroup`,
[`ReflectionGroup`](../str/ReflectionGroup.md), `LieAlgebra`, [`GroupOfLieType`](../str/GroupOfLieType.md), [`ReductiveGroup`](../str/ReductiveGroup.md); GAP
4\.12.1 `SimpleLieAlgebra`.

## Contents

[Types](#types) &middot;
[Unified bundle construction](#unified-bundle-construction) &middot;
[Cross-conversions across Lie structures](#cross-conversions-across-lie-structures)

## Interface

<pre>
signature LIE =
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
  type <a href="#type-cartan_name">cartan_name</a>
  type <a href="#type-root_sys">root_sys</a>
  type <a href="#type-root_datum">root_datum</a>
  type <a href="#type-isogeny_type">isogeny_type</a>
  type <a href="#type-coxeter_grp">coxeter_grp</a>
  type <a href="#type-reflection_grp">reflection_grp</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type 'k <a href="#type-grp_lie">grp_lie</a>
  type 'k <a href="#type-reductive_grp">reductive_grp</a>
  type 'k <a href="#type-lie_bundle">lie_bundle</a> = {
    <a href="#fld-lie_bundle.name">name</a> : cartan_name,
    <a href="#fld-lie_bundle.cartan">cartan</a> : cartan,
    <a href="#fld-lie_bundle.rootsys">rootSys</a> : root_sys,
    <a href="#fld-lie_bundle.rootdatum">rootDatum</a> : root_datum,
    <a href="#fld-lie_bundle.weylgroup">weylGroup</a> : coxeter_grp,
    <a href="#fld-lie_bundle.liealg">lieAlg</a> : 'k lie_alg,
    <a href="#fld-lie_bundle.groupoflietype">groupOfLieType</a> : 'k grp_lie,
    <a href="#fld-lie_bundle.reductivegroup">reductiveGroup</a> : 'k reductive_grp
  }
  val <a href="#val-bundlefromname">bundleFromName</a> : budget -&gt; 'k RingCtx.field_ctx * string * isogeny_type -&gt; 'k lie_bundle
  val <a href="#val-bundlefromrootdatum">bundleFromRootDatum</a> : budget -&gt; 'k RingCtx.field_ctx * root_datum -&gt; 'k lie_bundle
  val <a href="#val-cartantorootsys">cartanToRootSys</a> : budget -&gt; cartan -&gt; root_sys
  val <a href="#val-cartantorootdatum">cartanToRootDatum</a> : budget -&gt; cartan * isogeny_type -&gt; root_datum
  val <a href="#val-cartantocoxeter">cartanToCoxeter</a> : budget -&gt; cartan -&gt; coxeter_grp
  val <a href="#val-rootsystocartan">rootSysToCartan</a> : root_sys -&gt; cartan
  val <a href="#val-rootsystorootdatum">rootSysToRootDatum</a> : budget -&gt; root_sys * isogeny_type -&gt; root_datum
  val <a href="#val-rootsystocoxeter">rootSysToCoxeter</a> : budget -&gt; root_sys -&gt; coxeter_grp
  val <a href="#val-rootsystoreflection">rootSysToReflection</a> : budget -&gt; root_sys -&gt; reflection_grp
  val <a href="#val-rootdatumtocartan">rootDatumToCartan</a> : root_datum -&gt; cartan
  val <a href="#val-rootdatumtorootsys">rootDatumToRootSys</a> : root_datum -&gt; root_sys
  val <a href="#val-rootdatumtocoxeter">rootDatumToCoxeter</a> : budget -&gt; root_datum -&gt; coxeter_grp
  val <a href="#val-rootdatumtoliealg">rootDatumToLieAlg</a> : budget -&gt; 'k RingCtx.field_ctx * root_datum -&gt; 'k lie_alg
  val <a href="#val-rootdatumtogroupoflietype">rootDatumToGroupOfLieType</a> : budget -&gt; 'k RingCtx.field_ctx * root_datum -&gt; 'k grp_lie
  val <a href="#val-rootdatumtoreductivegroup">rootDatumToReductiveGroup</a> : budget -&gt; 'k RingCtx.field_ctx * root_datum -&gt; 'k reductive_grp
  val <a href="#val-coxetertocartan">coxeterToCartan</a> : coxeter_grp -&gt; cartan
  val <a href="#val-coxetertorootsysopt">coxeterToRootSysOpt</a> : budget -&gt; coxeter_grp -&gt; root_sys option
  val <a href="#val-coxetertoreflectionopt">coxeterToReflectionOpt</a> : budget -&gt; coxeter_grp -&gt; reflection_grp option
  val <a href="#val-liealgtorootdatumopt">lieAlgToRootDatumOpt</a> : budget -&gt; 'k lie_alg -&gt; root_datum option
  val <a href="#val-groupoflietypetorootdatum">groupOfLieTypeToRootDatum</a> : 'k grp_lie -&gt; root_datum
  val <a href="#val-groupoflietypetoliealg">groupOfLieTypeToLieAlg</a> : budget -&gt; 'k grp_lie -&gt; 'k lie_alg
  val <a href="#val-reductivegrouptorootdatum">reductiveGroupToRootDatum</a> : budget -&gt; 'k reductive_grp -&gt; root_datum
  val <a href="#val-reductivegrouptoliealg">reductiveGroupToLieAlg</a> : budget -&gt; 'k reductive_grp -&gt; 'k lie_alg
  val <a href="#val-reductivegrouptogroupoflietypeopt">reductiveGroupToGroupOfLieTypeOpt</a> : budget -&gt; 'k reductive_grp -&gt; 'k grp_lie option
  val <a href="#val-dualrootsys">dualRootSys</a> : root_sys -&gt; root_sys
  val <a href="#val-dualrootdatum">dualRootDatum</a> : root_datum -&gt; root_datum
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

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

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

Coxeter/Cartan system handle ([`CARTAN.t`](../sig/CARTAN.md#type-t), refined via `where type`).

### <a name="type-cartan_name"></a>`cartan_name`

```sml
type cartan_name
```

Canonical Cartan name handle ([`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name), refined via `where type`).

### <a name="type-root_sys"></a>`root_sys`

```sml
type root_sys
```

Root system handle ([`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t), refined via `where type`).

### <a name="type-root_datum"></a>`root_datum`

```sml
type root_datum
```

Root datum handle ([`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-isogeny_type"></a>`isogeny_type`

```sml
type isogeny_type
```

Isogeny specification handle ([`ROOT_DATUM.isogeny_type`](../sig/ROOT_DATUM.md#type-isogeny_type), refined via `where type`).

### <a name="type-coxeter_grp"></a>`coxeter_grp`

```sml
type coxeter_grp
```

Coxeter/Weyl group handle ([`COXETER_GROUP.t`](../sig/COXETER_GROUP.md#type-t), refined via `where type`).

### <a name="type-reflection_grp"></a>`reflection_grp`

```sml
type reflection_grp
```

Reflection group handle ([`REFLECTION_GROUP.t`](../sig/REFLECTION_GROUP.md#type-t), refined via `where type`).

### <a name="type-lie_alg"></a>`lie_alg`

```sml
type 'k lie_alg
```

Lie algebra handle ([`LIE_ALG.t`](../sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-grp_lie"></a>`grp_lie`

```sml
type 'k grp_lie
```

Group of Lie type handle ([`GROUP_OF_LIE_TYPE.t`](../sig/GROUP_OF_LIE_TYPE.md#type-t), refined via `where type`).

### <a name="type-reductive_grp"></a>`reductive_grp`

```sml
type 'k reductive_grp
```

Reductive algebraic group handle ([`REDUCTIVE_GROUP.t`](../sig/REDUCTIVE_GROUP.md#type-t), refined via `where type`).

### <a name="type-lie_bundle"></a>`lie_bundle`

```sml
type 'k lie_bundle = {
  name : cartan_name,
  cartan : cartan,
  rootSys : root_sys,
  rootDatum : root_datum,
  weylGroup : coxeter_grp,
  lieAlg : 'k lie_alg,
  groupOfLieType : 'k grp_lie,
  reductiveGroup : 'k reductive_grp
}
```

Coherent bundle of all primary Lie-theoretic objects attached to one split root datum over `K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lie_bundle.name"></a>`name` | `cartan_name` |  |
| <a name="fld-lie_bundle.cartan"></a>`cartan` | `cartan` |  |
| <a name="fld-lie_bundle.rootsys"></a>`rootSys` | `root_sys` |  |
| <a name="fld-lie_bundle.rootdatum"></a>`rootDatum` | `root_datum` |  |
| <a name="fld-lie_bundle.weylgroup"></a>`weylGroup` | `coxeter_grp` |  |
| <a name="fld-lie_bundle.liealg"></a>`lieAlg` | `'k lie_alg` |  |
| <a name="fld-lie_bundle.groupoflietype"></a>`groupOfLieType` | `'k grp_lie` |  |
| <a name="fld-lie_bundle.reductivegroup"></a>`reductiveGroup` | `'k reductive_grp` |  |

## Unified bundle construction

### <a name="val-bundlefromname"></a>`bundleFromName`

```sml
val bundleFromName : budget -> 'k RingCtx.field_ctx * string * isogeny_type -> 'k lie_bundle
```

`bundleFromName bdg (ctx, name, isog)` builds a synchronized [`lie_bundle`](#type-lie_bundle) for split crystallographic `name` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-bundlefromrootdatum"></a>`bundleFromRootDatum`

```sml
val bundleFromRootDatum : budget -> 'k RingCtx.field_ctx * root_datum -> 'k lie_bundle
```

`bundleFromRootDatum bdg (ctx, rd)` builds a synchronized [`lie_bundle`](#type-lie_bundle) from split root datum `rd` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

## Cross-conversions across Lie structures

### <a name="val-cartantorootsys"></a>`cartanToRootSys`

```sml
val cartanToRootSys : budget -> cartan -> root_sys
```

`cartanToRootSys bdg c` converts finite Coxeter/Cartan system `c` to its [`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `c` is infinite.

### <a name="val-cartantorootdatum"></a>`cartanToRootDatum`

```sml
val cartanToRootDatum : budget -> cartan * isogeny_type -> root_datum
```

`cartanToRootDatum bdg (c, isog)` converts finite crystallographic `c` to a [`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t) with isogeny `isog`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-cartantocoxeter"></a>`cartanToCoxeter`

```sml
val cartanToCoxeter : budget -> cartan -> coxeter_grp
```

`cartanToCoxeter bdg c` converts Coxeter/Cartan system `c` to its [`COXETER_GROUP.t`](../sig/COXETER_GROUP.md#type-t).

### <a name="val-rootsystocartan"></a>`rootSysToCartan`

```sml
val rootSysToCartan : root_sys -> cartan
```

`rootSysToCartan rs` extracts the underlying [`CARTAN.t`](../sig/CARTAN.md#type-t) of root system `rs`.

### <a name="val-rootsystorootdatum"></a>`rootSysToRootDatum`

```sml
val rootSysToRootDatum : budget -> root_sys * isogeny_type -> root_datum
```

`rootSysToRootDatum bdg (rs, isog)` upgrades crystallographic root system `rs` to a [`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t) with isogeny `isog`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `rs` is non-crystallographic.

### <a name="val-rootsystocoxeter"></a>`rootSysToCoxeter`

```sml
val rootSysToCoxeter : budget -> root_sys -> coxeter_grp
```

`rootSysToCoxeter bdg rs` constructs the Coxeter/Weyl group of root system `rs`.

### <a name="val-rootsystoreflection"></a>`rootSysToReflection`

```sml
val rootSysToReflection : budget -> root_sys -> reflection_grp
```

`rootSysToReflection bdg rs` constructs the real finite reflection group of root system `rs`.

### <a name="val-rootdatumtocartan"></a>`rootDatumToCartan`

```sml
val rootDatumToCartan : root_datum -> cartan
```

`rootDatumToCartan rd` extracts the [`CARTAN.t`](../sig/CARTAN.md#type-t) system of root datum `rd`.

### <a name="val-rootdatumtorootsys"></a>`rootDatumToRootSys`

```sml
val rootDatumToRootSys : root_datum -> root_sys
```

`rootDatumToRootSys rd` extracts the underlying [`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t) of root datum `rd`.

### <a name="val-rootdatumtocoxeter"></a>`rootDatumToCoxeter`

```sml
val rootDatumToCoxeter : budget -> root_datum -> coxeter_grp
```

`rootDatumToCoxeter bdg rd` constructs the Weyl group of root datum `rd`.

### <a name="val-rootdatumtoliealg"></a>`rootDatumToLieAlg`

```sml
val rootDatumToLieAlg : budget -> 'k RingCtx.field_ctx * root_datum -> 'k lie_alg
```

`rootDatumToLieAlg bdg (ctx, rd)` builds the split Chevalley Lie algebra of `rd` over `ctx`.

### <a name="val-rootdatumtogroupoflietype"></a>`rootDatumToGroupOfLieType`

```sml
val rootDatumToGroupOfLieType : budget -> 'k RingCtx.field_ctx * root_datum -> 'k grp_lie
```

`rootDatumToGroupOfLieType bdg (ctx, rd)` builds the split Chevalley group of Lie type `G(rd, ctx)`.

### <a name="val-rootdatumtoreductivegroup"></a>`rootDatumToReductiveGroup`

```sml
val rootDatumToReductiveGroup : budget -> 'k RingCtx.field_ctx * root_datum -> 'k reductive_grp
```

`rootDatumToReductiveGroup bdg (ctx, rd)` builds the reductive algebraic group of `rd` over `ctx`.

### <a name="val-coxetertocartan"></a>`coxeterToCartan`

```sml
val coxeterToCartan : coxeter_grp -> cartan
```

`coxeterToCartan w` extracts the [`CARTAN.t`](../sig/CARTAN.md#type-t) system of Coxeter group `w`.

### <a name="val-coxetertorootsysopt"></a>`coxeterToRootSysOpt`

```sml
val coxeterToRootSysOpt : budget -> coxeter_grp -> root_sys option
```

`coxeterToRootSysOpt bdg w` converts finite Coxeter group `w` to its [`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t), or `NONE` if infinite.

### <a name="val-coxetertoreflectionopt"></a>`coxeterToReflectionOpt`

```sml
val coxeterToReflectionOpt : budget -> coxeter_grp -> reflection_grp option
```

`coxeterToReflectionOpt bdg w` converts finite Coxeter group `w` to its [`REFLECTION_GROUP.t`](../sig/REFLECTION_GROUP.md#type-t), or `NONE` if infinite.

### <a name="val-liealgtorootdatumopt"></a>`lieAlgToRootDatumOpt`

```sml
val lieAlgToRootDatumOpt : budget -> 'k lie_alg -> root_datum option
```

`lieAlgToRootDatumOpt bdg l` extracts or classifies the root datum of split reductive Lie algebra `l`, else `NONE`.

### <a name="val-groupoflietypetorootdatum"></a>`groupOfLieTypeToRootDatum`

```sml
val groupOfLieTypeToRootDatum : 'k grp_lie -> root_datum
```

`groupOfLieTypeToRootDatum g` extracts the [`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t) of group of Lie type `g`.

### <a name="val-groupoflietypetoliealg"></a>`groupOfLieTypeToLieAlg`

```sml
val groupOfLieTypeToLieAlg : budget -> 'k grp_lie -> 'k lie_alg
```

`groupOfLieTypeToLieAlg bdg g` builds the Chevalley Lie algebra associated with group of Lie type `g`.

### <a name="val-reductivegrouptorootdatum"></a>`reductiveGroupToRootDatum`

```sml
val reductiveGroupToRootDatum : budget -> 'k reductive_grp -> root_datum
```

`reductiveGroupToRootDatum bdg g` extracts the [`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t) of reductive group `g`.

### <a name="val-reductivegrouptoliealg"></a>`reductiveGroupToLieAlg`

```sml
val reductiveGroupToLieAlg : budget -> 'k reductive_grp -> 'k lie_alg
```

`reductiveGroupToLieAlg bdg g` constructs the tangent Lie algebra `Lie(g)` of reductive group `g`.

### <a name="val-reductivegrouptogroupoflietypeopt"></a>`reductiveGroupToGroupOfLieTypeOpt`

```sml
val reductiveGroupToGroupOfLieTypeOpt : budget -> 'k reductive_grp -> 'k grp_lie option
```

`reductiveGroupToGroupOfLieTypeOpt bdg g` converts split or quasi-split connected `g` to [`GROUP_OF_LIE_TYPE.t`](../sig/GROUP_OF_LIE_TYPE.md#type-t), else `NONE`.

### <a name="val-dualrootsys"></a>`dualRootSys`

```sml
val dualRootSys : root_sys -> root_sys
```

`dualRootSys rs` returns the dual root system of `rs`.

### <a name="val-dualrootdatum"></a>`dualRootDatum`

```sml
val dualRootDatum : root_datum -> root_datum
```

`dualRootDatum rd` returns the Langlands dual root datum of `rd`.

---

<sub>Generated by runedoc from lib/math/lie/lie\_sig.sml; do not edit.</sub>
