# signature REDUCTIVE_GROUP

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **REDUCTIVE_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 51 of 51 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/reductive\_group\_sig.sml](../../../../../lib/math/lie/reductive_group_sig.sml) |

## Synopsis

```sml
signature REDUCTIVE_GROUP
structure ReductiveGroup :> REDUCTIVE_GROUP where type cartan_name = Cartan.cartan_name and type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ReductiveGroup`](../str/ReductiveGroup.md) | Linear algebraic reductive groups over arbitrary exact fields (`H76`, new in Magma V2.29). | [lib/math/lie/reductive\_group.sml](../../../../../lib/math/lie/reductive_group.sml) |

Linear algebraic reductive groups over arbitrary exact fields (`H76`, new in
Magma V2.29).

Covers classical symplectic, orthogonal, special orthogonal, unitary, special
unitary, general/special linear, toral, and inner/outer forms over arbitrary
`'k RingCtx.field_ctx`, including connected component `G^0`, root datum and
Cartan name, splitting field, maximal and maximal split tori, Tits index, and
inner-form classification via Galois cohomology and quaternion algebras.

**Equivalents** Magma V2.30 `H76` (`Reductive Groups`), [`ReductiveGroup`](../str/ReductiveGroup.md),
[`RootDatum`](../str/RootDatum.md), `CartanName`, `ConnectedComponent`, `ComponentGroup`,
`SplittingField`, `MaximalTorus`, `IsSplit`, `IsQuasiSplit`, `IsReductive`,
`IsSemisimple`, `LieAlgebra`, [`GroupOfLieType`](../str/GroupOfLieType.md).

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Structural invariants, connected component, tori, and Galois forms](#structural-invariants-connected-component-tori-and-galois-forms)

## Interface

<pre>
signature REDUCTIVE_GROUP =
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
  type <a href="#type-cartan_name">cartan_name</a>
  type <a href="#type-root_datum">root_datum</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type 'k <a href="#type-grp_lie">grp_lie</a>
  datatype <a href="#type-form_family">form_family</a> =
      <a href="#con-generallinear">GeneralLinear</a>
    | <a href="#con-speciallinear">SpecialLinear</a>
    | <a href="#con-symplectic">Symplectic</a>
    | <a href="#con-orthogonal">Orthogonal</a>
    | <a href="#con-specialorthogonal">SpecialOrthogonal</a>
    | <a href="#con-unitary">Unitary</a>
    | <a href="#con-specialunitary">SpecialUnitary</a>
    | <a href="#con-torus">Torus</a>
    | <a href="#con-exceptionalform">ExceptionalForm</a> of string
    | <a href="#con-customreductive">CustomReductive</a>
  datatype <a href="#type-form_twist">form_twist</a> =
      <a href="#con-splitform">SplitForm</a>
    | <a href="#con-innerform">InnerForm</a>
    | <a href="#con-outerform">OuterForm</a>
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
  type <a href="#type-tits_index">tits_index</a> = {
    <a href="#fld-tits_index.anisotropicrank">anisotropicRank</a> : int,
    <a href="#fld-tits_index.relativerank">relativeRank</a> : int,
    <a href="#fld-tits_index.distinguishedorbits">distinguishedOrbits</a> : int list list
  }
  type 'k <a href="#type-inner_form_class">inner_form_class</a> = {
    <a href="#fld-inner_form_class.twist">twist</a> : form_twist,
    <a href="#fld-inner_form_class.quaternioninvariants">quaternionInvariants</a> : ('k * 'k) list,
    <a href="#fld-inner_form_class.titsindex">titsIndex</a> : tits_index,
    <a href="#fld-inner_form_class.brauerorder">brauerOrder</a> : int
  }
  type 'k <a href="#type-t">t</a>
  val <a href="#val-generallinear">generalLinear</a> : 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-speciallinear">specialLinear</a> : 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-symplectic">symplectic</a> : 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-orthogonal">orthogonal</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k t
  val <a href="#val-specialorthogonal">specialOrthogonal</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k t
  val <a href="#val-unitary">unitary</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k t
  val <a href="#val-specialunitary">specialUnitary</a> : 'k RingCtx.field_ctx * 'k PolarSpace.t -&gt; 'k t
  val <a href="#val-frompolarform">fromPolarForm</a> : 'k PolarSpace.t * {<a href="#fld-frompolarform.special">special</a> : bool} -&gt; 'k t
  val <a href="#val-fromrootdatum">fromRootDatum</a> : budget -&gt; 'k RingCtx.field_ctx * root_datum -&gt; 'k t
  val <a href="#val-fromquaternioninnerform">fromQuaternionInnerForm</a> : budget -&gt; 'k RingCtx.field_ctx * ('k * 'k) * int -&gt; 'k t
  val <a href="#val-torus">torus</a> : 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-directproduct">directProduct</a> : 'k t * 'k t -&gt; 'k t
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-family">family</a> : 'k t -&gt; form_family
  val <a href="#val-degree">degree</a> : 'k t -&gt; int
  val <a href="#val-dimension">dimension</a> : 'k t -&gt; int
  val <a href="#val-rank">rank</a> : 'k t -&gt; int
  val <a href="#val-semisimplerank">semisimpleRank</a> : 'k t -&gt; int
  val <a href="#val-relativerank">relativeRank</a> : 'k t -&gt; int
  val <a href="#val-isconnected">isConnected</a> : 'k t -&gt; bool
  val <a href="#val-componentgroup">componentGroup</a> : 'k t -&gt; AbelianGroup.t
  val <a href="#val-connectedcomponent">connectedComponent</a> : 'k t -&gt; 'k t
  val <a href="#val-isreductive">isReductive</a> : 'k t -&gt; bool
  val <a href="#val-issemisimple">isSemisimple</a> : 'k t -&gt; bool
  val <a href="#val-issimple">isSimple</a> : 'k t -&gt; bool
  val <a href="#val-issplit">isSplit</a> : 'k t -&gt; bool
  val <a href="#val-isquasisplit">isQuasiSplit</a> : 'k t -&gt; bool
  val <a href="#val-formtwist">formTwist</a> : 'k t -&gt; form_twist
  val <a href="#val-rootdatum">rootDatum</a> : budget -&gt; 'k t -&gt; root_datum
  val <a href="#val-cartanname">cartanName</a> : budget -&gt; 'k t -&gt; cartan_name
  val <a href="#val-splittingfield">splittingField</a> : budget -&gt; 'k t -&gt; 'k splitting_field_info
  val <a href="#val-maximaltorus">maximalTorus</a> : budget -&gt; 'k t -&gt; 'k torus
  val <a href="#val-maximalsplittorus">maximalSplitTorus</a> : budget -&gt; 'k t -&gt; 'k torus
  val <a href="#val-innerformclass">innerFormClass</a> : budget -&gt; 'k t -&gt; 'k inner_form_class
  val <a href="#val-radicaltorus">radicalTorus</a> : 'k t -&gt; 'k t
  val <a href="#val-derivedsubgroup">derivedSubgroup</a> : budget -&gt; 'k t -&gt; 'k t
  val <a href="#val-liealgebra">lieAlgebra</a> : budget -&gt; 'k t -&gt; 'k lie_alg
  val <a href="#val-togroupoflietypeopt">toGroupOfLieTypeOpt</a> : budget -&gt; 'k t -&gt; 'k grp_lie option
  val <a href="#val-iselement">isElement</a> : 'k t * 'k MatCtx.mat -&gt; bool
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

### <a name="type-cartan_name"></a>`cartan_name`

```sml
type cartan_name
```

Canonical Cartan name handle ([`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name), refined via `where type`).

### <a name="type-root_datum"></a>`root_datum`

```sml
type root_datum
```

Root datum handle ([`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t), refined via `where type`).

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

### <a name="type-form_family"></a>`form_family`

```sml
datatype form_family =
    GeneralLinear
  | SpecialLinear
  | Symplectic
  | Orthogonal
  | SpecialOrthogonal
  | Unitary
  | SpecialUnitary
  | Torus
  | ExceptionalForm of string
  | CustomReductive
```

Classical or exceptional algebraic family of a linear reductive group.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-generallinear"></a>`GeneralLinear` |  | General linear group `GL_n`. |
| <a name="con-speciallinear"></a>`SpecialLinear` |  | Special linear group `SL_n` (or inner form `SL_n(D)`). |
| <a name="con-symplectic"></a>`Symplectic` |  | Symplectic group `Sp_{2n}`. |
| <a name="con-orthogonal"></a>`Orthogonal` |  | Full orthogonal group `O(V, Q)` (disconnected, `G/G^0 = Z/2Z`). |
| <a name="con-specialorthogonal"></a>`SpecialOrthogonal` |  | Special orthogonal group `SO(V, Q)`. |
| <a name="con-unitary"></a>`Unitary` |  | Unitary group `U(V, H)`. |
| <a name="con-specialunitary"></a>`SpecialUnitary` |  | Special unitary group `SU(V, H)`. |
| <a name="con-torus"></a>`Torus` |  | Algebraic torus `G_m^r` or non-split torus. |
| <a name="con-exceptionalform"></a>`ExceptionalForm` | `string` | Exceptional algebraic group form named by Cartan type (`G2`, `F4`, `E6..E8`). |
| <a name="con-customreductive"></a>`CustomReductive` |  | General linear reductive group from root datum or direct product. |

### <a name="type-form_twist"></a>`form_twist`

```sml
datatype form_twist =
    SplitForm
  | InnerForm
  | OuterForm
```

Galois descent form classification relative to the split Chevalley form.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-splitform"></a>`SplitForm` |  | Split algebraic group over the base field `K`. |
| <a name="con-innerform"></a>`InnerForm` |  | Inner `K`\-form (trivial `*`\-action on Dynkin diagram, classified by `H^1(K, G_ad)`). |
| <a name="con-outerform"></a>`OuterForm` |  | Outer `K`\-form (non-trivial Galois `*`\-action on the Dynkin diagram). |

### <a name="type-torus"></a>`torus`

```sml
type 'k torus = {
  rank : int,
  isSplit : bool,
  basisMatrices : 'k MatCtx.mat list,
  splittingPolyOpt : 'k PolyCtx.poly option
}
```

Algebraic torus `T <= G` given by rank, splitting status, and commuting basis matrices.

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

Minimal splitting field descriptor `L / K` over which `G_L` becomes split.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitting_field_info.degree"></a>`degree` | `int` |  |
| <a name="fld-splitting_field_info.definingpoly"></a>`definingPoly` | `'k PolyCtx.poly` |  |
| <a name="fld-splitting_field_info.isalreadysplit"></a>`isAlreadySplit` | `bool` |  |
| <a name="fld-splitting_field_info.galoisorder"></a>`galoisOrder` | `int` |  |

### <a name="type-tits_index"></a>`tits_index`

```sml
type tits_index = {
  anisotropicRank : int,
  relativeRank : int,
  distinguishedOrbits : int list list
}
```

Tits index describing the `K`\-anisotropic kernel and distinguished simple-root orbits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tits_index.anisotropicrank"></a>`anisotropicRank` | `int` |  |
| <a name="fld-tits_index.relativerank"></a>`relativeRank` | `int` |  |
| <a name="fld-tits_index.distinguishedorbits"></a>`distinguishedOrbits` | `int list list` |  |

### <a name="type-inner_form_class"></a>`inner_form_class`

```sml
type 'k inner_form_class = {
  twist : form_twist,
  quaternionInvariants : ('k * 'k) list,
  titsIndex : tits_index,
  brauerOrder : int
}
```

Galois cohomology and quaternion-algebra invariants classifying an inner or outer form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inner_form_class.twist"></a>`twist` | `form_twist` |  |
| <a name="fld-inner_form_class.quaternioninvariants"></a>`quaternionInvariants` | `('k * 'k) list` |  |
| <a name="fld-inner_form_class.titsindex"></a>`titsIndex` | `tits_index` |  |
| <a name="fld-inner_form_class.brauerorder"></a>`brauerOrder` | `int` |  |

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Immutable linear algebraic reductive group `G <= GL_n` over `'k RingCtx.field_ctx`.

## Construction

### <a name="val-generallinear"></a>`generalLinear`

```sml
val generalLinear : 'k RingCtx.field_ctx * int -> 'k t
```

`generalLinear (ctx, n)` constructs `GL_n` over field `ctx` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

### <a name="val-speciallinear"></a>`specialLinear`

```sml
val specialLinear : 'k RingCtx.field_ctx * int -> 'k t
```

`specialLinear (ctx, n)` constructs `SL_n` over field `ctx` (`n >= 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 2`.

### <a name="val-symplectic"></a>`symplectic`

```sml
val symplectic : 'k RingCtx.field_ctx * int -> 'k t
```

`symplectic (ctx, twoN)` constructs `Sp_{2n}` over field `ctx` for even `twoN >= 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `twoN < 2` or odd.

### <a name="val-orthogonal"></a>`orthogonal`

```sml
val orthogonal : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t
```

`orthogonal (ctx, ps)` constructs full orthogonal group `O(V, Q)` from non-degenerate orthogonal [`PolarSpace.t`](../../linalg/sig/POLAR_SPACE.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ps` is degenerate or not orthogonal.

### <a name="val-specialorthogonal"></a>`specialOrthogonal`

```sml
val specialOrthogonal : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t
```

`specialOrthogonal (ctx, ps)` constructs connected `SO(V, Q)` from non-degenerate orthogonal [`PolarSpace.t`](../../linalg/sig/POLAR_SPACE.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ps` is degenerate or not orthogonal.

### <a name="val-unitary"></a>`unitary`

```sml
val unitary : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t
```

`unitary (ctx, ps)` constructs unitary group `U(V, H)` from non-degenerate Hermitian [`PolarSpace.t`](../../linalg/sig/POLAR_SPACE.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ps` is degenerate or not unitary.

### <a name="val-specialunitary"></a>`specialUnitary`

```sml
val specialUnitary : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t
```

`specialUnitary (ctx, ps)` constructs `SU(V, H)` from non-degenerate Hermitian [`PolarSpace.t`](../../linalg/sig/POLAR_SPACE.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ps` is degenerate or not unitary.

### <a name="val-frompolarform"></a>`fromPolarForm`

```sml
val fromPolarForm : 'k PolarSpace.t * {special : bool} -> 'k t
```

`fromPolarForm (ps, {special})` builds the isometry (or special isometry) reductive group preserving non-degenerate `ps`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ps` is degenerate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompolarform.special"></a>`special` | `bool` |  |

### <a name="val-fromrootdatum"></a>`fromRootDatum`

```sml
val fromRootDatum : budget -> 'k RingCtx.field_ctx * root_datum -> 'k t
```

`fromRootDatum bdg (ctx, rd)` constructs the split or quasi-split reductive algebraic group with root datum `rd`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 [`ReductiveGroup`](../str/ReductiveGroup.md).

### <a name="val-fromquaternioninnerform"></a>`fromQuaternionInnerForm`

```sml
val fromQuaternionInnerForm : budget -> 'k RingCtx.field_ctx * ('k * 'k) * int -> 'k t
```

`fromQuaternionInnerForm bdg (ctx, (a, b), n)` constructs the inner form `SL_n(D)` of type `1A_{2n-1}` from quaternion algebra `(a, b)_K`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `a = 0`, `b = 0`, or `n < 1`.

### <a name="val-torus"></a>`torus`

```sml
val torus : 'k RingCtx.field_ctx * int -> 'k t
```

`torus (ctx, r)` constructs the `r`\-dimensional split algebraic torus `G_m^r` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0`.

### <a name="val-directproduct"></a>`directProduct`

```sml
val directProduct : 'k t * 'k t -> 'k t
```

`directProduct (g1, g2)` constructs the algebraic direct product `g1 x g2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if fields differ.

## Structural invariants, connected component, tori, and Galois forms

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field g` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `g`.

### <a name="val-family"></a>`family`

```sml
val family : 'k t -> form_family
```

`family g` returns the [`form_family`](#type-form_family) classification of `g`.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'k t -> int
```

`degree g` returns the ambient matrix representation degree `n` (`G <= GL_n`).

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : 'k t -> int
```

`dimension g` returns the algebraic variety dimension `dim G`.

### <a name="val-rank"></a>`rank`

```sml
val rank : 'k t -> int
```

`rank g` returns the absolute reductive rank (dimension of a maximal torus).

### <a name="val-semisimplerank"></a>`semisimpleRank`

```sml
val semisimpleRank : 'k t -> int
```

`semisimpleRank g` returns the rank of the derived semisimple subgroup `[G^0, G^0]`.

### <a name="val-relativerank"></a>`relativeRank`

```sml
val relativeRank : 'k t -> int
```

`relativeRank g` returns the `K`\-split rank (dimension of a maximal `K`\-split torus).

### <a name="val-isconnected"></a>`isConnected`

```sml
val isConnected : 'k t -> bool
```

`isConnected g` returns `true` iff `G = G^0` (`false` for full orthogonal `O(V, Q)`).

### <a name="val-componentgroup"></a>`componentGroup`

```sml
val componentGroup : 'k t -> AbelianGroup.t
```

`componentGroup g` returns the finite component group `G / G^0` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 `ComponentGroup`.

### <a name="val-connectedcomponent"></a>`connectedComponent`

```sml
val connectedComponent : 'k t -> 'k t
```

`connectedComponent g` returns the identity connected component `G^0` of `g`.

**Equivalents** Magma V2.30 `ConnectedComponent`.

### <a name="val-isreductive"></a>`isReductive`

```sml
val isReductive : 'k t -> bool
```

`isReductive g` returns `true` iff the unipotent radical of `G^0` is trivial.

**Equivalents** Magma V2.30 `IsReductive`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : 'k t -> bool
```

`isSemisimple g` returns `true` iff `G^0` has zero-dimensional radical torus.

**Equivalents** Magma V2.30 `IsSemisimple`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : 'k t -> bool
```

`isSimple g` returns `true` iff `G^0` is almost simple (irreducible root datum and zero radical torus).

### <a name="val-issplit"></a>`isSplit`

```sml
val isSplit : 'k t -> bool
```

`isSplit g` returns `true` iff `g` contains a maximal torus that is split over `field g`.

**Equivalents** Magma V2.30 `IsSplit`.

### <a name="val-isquasisplit"></a>`isQuasiSplit`

```sml
val isQuasiSplit : 'k t -> bool
```

`isQuasiSplit g` returns `true` iff `g` possesses a Borel subgroup defined over `field g`.

**Equivalents** Magma V2.30 `IsQuasiSplit`.

### <a name="val-formtwist"></a>`formTwist`

```sml
val formTwist : 'k t -> form_twist
```

`formTwist g` classifies `g` as [`SplitForm`](#con-splitform), [`InnerForm`](#con-innerform), or [`OuterForm`](#con-outerform).

### <a name="val-rootdatum"></a>`rootDatum`

```sml
val rootDatum : budget -> 'k t -> root_datum
```

`rootDatum bdg g` computes the root datum of `G^0` (over its splitting field).

**Equivalents** Magma V2.30 [`RootDatum`](../str/RootDatum.md).

### <a name="val-cartanname"></a>`cartanName`

```sml
val cartanName : budget -> 'k t -> cartan_name
```

`cartanName bdg g` returns the canonical [`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name) of `G^0`.

**Equivalents** Magma V2.30 `CartanName`.

### <a name="val-splittingfield"></a>`splittingField`

```sml
val splittingField : budget -> 'k t -> 'k splitting_field_info
```

`splittingField bdg g` computes minimal splitting field metadata `L / K` for `g`.

**Equivalents** Magma V2.30 `SplittingField`.

### <a name="val-maximaltorus"></a>`maximalTorus`

```sml
val maximalTorus : budget -> 'k t -> 'k torus
```

`maximalTorus bdg g` computes a maximal `K`\-torus of `g`.

**Equivalents** Magma V2.30 `MaximalTorus`.

### <a name="val-maximalsplittorus"></a>`maximalSplitTorus`

```sml
val maximalSplitTorus : budget -> 'k t -> 'k torus
```

`maximalSplitTorus bdg g` computes a maximal `K`\-split torus of `g`.

### <a name="val-innerformclass"></a>`innerFormClass`

```sml
val innerFormClass : budget -> 'k t -> 'k inner_form_class
```

`innerFormClass bdg g` computes the Tits index, Brauer order, and quaternion-algebra invariants of `g`.

### <a name="val-radicaltorus"></a>`radicalTorus`

```sml
val radicalTorus : 'k t -> 'k t
```

`radicalTorus g` returns the connected central radical torus `Z(G^0)^0`.

### <a name="val-derivedsubgroup"></a>`derivedSubgroup`

```sml
val derivedSubgroup : budget -> 'k t -> 'k t
```

`derivedSubgroup bdg g` returns the semisimple derived subgroup `[G^0, G^0]`.

### <a name="val-liealgebra"></a>`lieAlgebra`

```sml
val lieAlgebra : budget -> 'k t -> 'k lie_alg
```

`lieAlgebra bdg g` constructs the tangent Lie algebra `Lie(G)` over `field g`.

**Equivalents** Magma V2.30 `LieAlgebra`.

### <a name="val-togroupoflietypeopt"></a>`toGroupOfLieTypeOpt`

```sml
val toGroupOfLieTypeOpt : budget -> 'k t -> 'k grp_lie option
```

`toGroupOfLieTypeOpt bdg g` converts split or quasi-split connected `g` to a [`GROUP_OF_LIE_TYPE.t`](../sig/GROUP_OF_LIE_TYPE.md#type-t), else `NONE`.

**Equivalents** Magma V2.30 [`GroupOfLieType`](../str/GroupOfLieType.md).

### <a name="val-iselement"></a>`isElement`

```sml
val isElement : 'k t * 'k MatCtx.mat -> bool
```

`isElement (g, mat)` checks whether matrix `mat` satisfies the defining polynomial equations of `g`.

---

<sub>Generated by runedoc from lib/math/lie/reductive\_group\_sig.sml; do not edit.</sub>
