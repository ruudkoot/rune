# signature MAGMA_GRP_LIE

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_LIE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_grp\_lie\_sig.sml](../../../../../lib/compat/magma/lie/magma_grp_lie_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_LIE
structure MagmaGrpLie :> MAGMA_GRP_LIE where type root_dtm = RootDatum.t and type weyl_grp = CoxeterGroup.t and type 'k grp = 'k GroupOfLieType.t and type 'k elt = 'k GroupOfLieType.elt and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpLie`](../str/MagmaGrpLie.md) | Typed Magma V2.30 group of Lie type compatibility facade (`H113`: [`MagmaGrpLie`](../str/MagmaGrpLie.md)), dispatching directly to [`GroupOfLieType`](#val-groupoflietype). | [lib/compat/magma/lie/magma\_grp\_lie.sml](../../../../../lib/compat/magma/lie/magma_grp_lie.sml) |

Typed Magma V2.30 group of Lie type compatibility facade (`H113`:
[`MagmaGrpLie`](../str/MagmaGrpLie.md)), wrapping [`GROUP_OF_LIE_TYPE`](../../../math/lie/sig/GROUP_OF_LIE_TYPE.md) for Chevalley and twisted
Steinberg/Suzuki/Ree groups, Bruhat normal forms, orders, and representations.

**Equivalents** Magma V2.30 `H113` (`Groups of Lie Type`), [`GroupOfLieType`](#val-groupoflietype),
[`TwistedGroupOfLieType`](#val-twistedgroupoflietype), [`RootDatum`](#val-rootdatum), [`BaseRing`](#val-basering), [`WeylGroup`](#val-weylgroup), [`Order`](#val-order),
[`FactoredOrder`](#val-factoredorder), [`Bruhat`](#val-bruhat), [`StandardRepresentation`](#val-standardrepresentation),
[`AdjointRepresentation`](#val-adjointrepresentation), [`HighestWeightRepresentation`](#val-highestweightrepresentation), [`FrobeniusMap`](#val-frobeniusmap),
[`GraphAutomorphism`](#val-graphautomorphism).

## Contents

[Types](#types) &middot;
[Construction, Bruhat normal form, arithmetic, and representations](#construction-bruhat-normal-form-arithmetic-and-representations)

## Interface

<pre>
signature MAGMA_GRP_LIE =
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
  type <a href="#type-weyl_grp">weyl_grp</a>
  type 'k <a href="#type-grp">grp</a>
  type 'k <a href="#type-elt">elt</a>
  type 'k <a href="#type-bruhat_form">bruhat_form</a> = {
    <a href="#fld-bruhat_form.u1">u1</a> : {rootIdx : int, param : 'k} list,
    <a href="#fld-bruhat_form.h">h</a> : 'k vector,
    <a href="#fld-bruhat_form.w">w</a> : int vector,
    <a href="#fld-bruhat_form.u2">u2</a> : {rootIdx : int, param : 'k} list
  }
  type ('g, 'k) <a href="#type-grp_rep">grp_rep</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-groupoflietype">GroupOfLieType</a> : budget -&gt; root_dtm * 'k RingCtx.field_ctx -&gt; 'k grp
  val <a href="#val-groupoflietypebyname">GroupOfLieTypeByName</a> : budget -&gt; string * 'k RingCtx.field_ctx -&gt; 'k grp
  val <a href="#val-twistedgroupoflietype">TwistedGroupOfLieType</a> : budget -&gt; root_dtm * 'k RingCtx.field_ctx * ('k -&gt; 'k) * int -&gt; 'k grp
  val <a href="#val-groupoflietypefinite">GroupOfLieTypeFinite</a> : budget -&gt; root_dtm * 'k RingCtx.finite_field_ctx -&gt; 'k grp
  val <a href="#val-rootdatum">RootDatum</a> : 'k grp -&gt; root_dtm
  val <a href="#val-basering">BaseRing</a> : 'k grp -&gt; 'k RingCtx.field_ctx
  val <a href="#val-weylgroup">WeylGroup</a> : 'k grp -&gt; weyl_grp
  val <a href="#val-identity">Identity</a> : 'k grp -&gt; 'k elt
  val <a href="#val-rootsubgroupelement">RootSubgroupElement</a> : 'k grp * int * 'k -&gt; 'k elt
  val <a href="#val-toruselement">TorusElement</a> : 'k grp * 'k vector -&gt; 'k elt
  val <a href="#val-weylelement">WeylElement</a> : 'k grp * int vector -&gt; 'k elt
  val <a href="#val-bruhat">Bruhat</a> : 'k grp * 'k elt -&gt; 'k bruhat_form
  val <a href="#val-mul">Mul</a> : budget -&gt; 'k grp * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-inv">Inv</a> : budget -&gt; 'k grp * 'k elt -&gt; 'k elt
  val <a href="#val-order">Order</a> : 'k grp * IntInf.int -&gt; IntInf.int
  val <a href="#val-factoredorder">FactoredOrder</a> : 'k grp * IntInf.int -&gt; (IntInf.int * int) list
  val <a href="#val-standardrepresentation">StandardRepresentation</a> : budget -&gt; 'k grp -&gt; ('k elt, 'k) grp_rep
  val <a href="#val-adjointrepresentation">AdjointRepresentation</a> : budget -&gt; 'k grp -&gt; ('k elt, 'k) grp_rep
  val <a href="#val-highestweightrepresentation">HighestWeightRepresentation</a> :
      budget -&gt; 'k grp * IntInf.int vector -&gt; (('k elt, 'k) grp_rep, int) MathError.decision
  val <a href="#val-frobeniusmap">FrobeniusMap</a> : 'k grp * ('k -&gt; 'k) -&gt; ('k elt, 'k elt) MathMap.hom
  val <a href="#val-graphautomorphism">GraphAutomorphism</a> : 'k grp * Perm.t -&gt; ('k elt, 'k elt) MathMap.hom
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

### <a name="type-weyl_grp"></a>`weyl_grp`

```sml
type weyl_grp
```

Coxeter/Weyl group handle ([`COXETER_GROUP.t`](../../../math/lie/sig/COXETER_GROUP.md#type-t), refined via `where type`).

### <a name="type-grp"></a>`grp`

```sml
type 'k grp
```

Group of Lie type handle ([`GROUP_OF_LIE_TYPE.t`](../../../math/lie/sig/GROUP_OF_LIE_TYPE.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Group of Lie type element handle ([`GROUP_OF_LIE_TYPE.elt`](../../../math/lie/sig/GROUP_OF_LIE_TYPE.md#type-elt), refined via `where type`).

### <a name="type-bruhat_form"></a>`bruhat_form`

```sml
type 'k bruhat_form = {
  u1 : {rootIdx : int, param : 'k} list,
  h : 'k vector,
  w : int vector,
  u2 : {rootIdx : int, param : 'k} list
}
```

Bruhat normal form matching [`GROUP_OF_LIE_TYPE.bruhat_form`](../../../math/lie/sig/GROUP_OF_LIE_TYPE.md#type-bruhat_form).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bruhat_form.u1"></a>`u1` | `{rootIdx : int, param : 'k} list` |  |
| <a name="fld-bruhat_form.h"></a>`h` | `'k vector` |  |
| <a name="fld-bruhat_form.w"></a>`w` | `int vector` |  |
| <a name="fld-bruhat_form.u2"></a>`u2` | `{rootIdx : int, param : 'k} list` |  |

### <a name="type-grp_rep"></a>`grp_rep`

```sml
type ('g, 'k) grp_rep
```

Group representation handle ([`GROUP_OF_LIE_TYPE.grp_rep`](../../../math/lie/sig/GROUP_OF_LIE_TYPE.md#type-grp_rep), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction, Bruhat normal form, arithmetic, and representations

### <a name="val-groupoflietype"></a>`GroupOfLieType`

```sml
val GroupOfLieType : budget -> root_dtm * 'k RingCtx.field_ctx -> 'k grp
```

`GroupOfLieType bdg (rd, ctx)` builds the split Chevalley group `G(rd, ctx)`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 [`GroupOfLieType`](#val-groupoflietype).

### <a name="val-groupoflietypebyname"></a>`GroupOfLieTypeByName`

```sml
val GroupOfLieTypeByName : budget -> string * 'k RingCtx.field_ctx -> 'k grp
```

`GroupOfLieTypeByName bdg (name, ctx)` builds the adjoint split Chevalley group for Cartan name `name`.

### <a name="val-twistedgroupoflietype"></a>`TwistedGroupOfLieType`

```sml
val TwistedGroupOfLieType : budget -> root_dtm * 'k RingCtx.field_ctx * ('k -> 'k) * int -> 'k grp
```

`TwistedGroupOfLieType bdg (rd, ctx, fieldAuto, autoOrder)` builds a twisted Steinberg, Suzuki, or Ree group.

**Equivalents** Magma V2.30 [`TwistedGroupOfLieType`](#val-twistedgroupoflietype).

### <a name="val-groupoflietypefinite"></a>`GroupOfLieTypeFinite`

```sml
val GroupOfLieTypeFinite : budget -> root_dtm * 'k RingCtx.finite_field_ctx -> 'k grp
```

`GroupOfLieTypeFinite bdg (rd, ffCtx)` builds split or twisted `G(rd, F_q)` over finite field `ffCtx`.

### <a name="val-rootdatum"></a>`RootDatum`

```sml
val RootDatum : 'k grp -> root_dtm
```

`RootDatum g` returns the underlying [`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t) of `g`.

### <a name="val-basering"></a>`BaseRing`

```sml
val BaseRing : 'k grp -> 'k RingCtx.field_ctx
```

`BaseRing g` returns the base [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx) of `g`.

### <a name="val-weylgroup"></a>`WeylGroup`

```sml
val WeylGroup : 'k grp -> weyl_grp
```

`WeylGroup g` returns the Weyl group of `g`.

### <a name="val-identity"></a>`Identity`

```sml
val Identity : 'k grp -> 'k elt
```

`Identity g` returns the identity element `1` of `g`.

### <a name="val-rootsubgroupelement"></a>`RootSubgroupElement`

```sml
val RootSubgroupElement : 'k grp * int * 'k -> 'k elt
```

`RootSubgroupElement (g, rootIdx, tVal)` builds Steinberg generator `x_{rootIdx}(tVal)`.

### <a name="val-toruselement"></a>`TorusElement`

```sml
val TorusElement : 'k grp * 'k vector -> 'k elt
```

`TorusElement (g, coords)` builds torus element `h(coords)` in `g`.

### <a name="val-weylelement"></a>`WeylElement`

```sml
val WeylElement : 'k grp * int vector -> 'k elt
```

`WeylElement (g, word)` builds extended Weyl element `n_w` for 1-based Coxeter word `word`.

### <a name="val-bruhat"></a>`Bruhat`

```sml
val Bruhat : 'k grp * 'k elt -> 'k bruhat_form
```

`Bruhat (g, x)` returns `(u1, h, w, u2)` for the canonical Bruhat normal form of `x`.

**Equivalents** Magma V2.30 [`Bruhat`](#val-bruhat).

### <a name="val-mul"></a>`Mul`

```sml
val Mul : budget -> 'k grp * 'k elt * 'k elt -> 'k elt
```

`Mul bdg (g, x, y)` multiplies `x * y` in canonical Bruhat normal form.

### <a name="val-inv"></a>`Inv`

```sml
val Inv : budget -> 'k grp * 'k elt -> 'k elt
```

`Inv bdg (g, x)` computes `x^-1` in canonical Bruhat normal form.

### <a name="val-order"></a>`Order`

```sml
val Order : 'k grp * IntInf.int -> IntInf.int
```

`Order (g, q)` computes exact `|G(F_q)|`.

### <a name="val-factoredorder"></a>`FactoredOrder`

```sml
val FactoredOrder : 'k grp * IntInf.int -> (IntInf.int * int) list
```

`FactoredOrder (g, q)` computes the prime-power factorization of `|G(F_q)|`.

### <a name="val-standardrepresentation"></a>`StandardRepresentation`

```sml
val StandardRepresentation : budget -> 'k grp -> ('k elt, 'k) grp_rep
```

`StandardRepresentation bdg g` constructs the standard representation of `g`.

### <a name="val-adjointrepresentation"></a>`AdjointRepresentation`

```sml
val AdjointRepresentation : budget -> 'k grp -> ('k elt, 'k) grp_rep
```

`AdjointRepresentation bdg g` constructs the adjoint representation of `g`.

### <a name="val-highestweightrepresentation"></a>`HighestWeightRepresentation`

```sml
val HighestWeightRepresentation :
    budget -> 'k grp * IntInf.int vector -> (('k elt, 'k) grp_rep, int) MathError.decision
```

`HighestWeightRepresentation bdg (g, lambda)` constructs the highest-weight representation for dominant `lambda`.

### <a name="val-frobeniusmap"></a>`FrobeniusMap`

```sml
val FrobeniusMap : 'k grp * ('k -> 'k) -> ('k elt, 'k elt) MathMap.hom
```

`FrobeniusMap (g, fieldAuto)` constructs the Frobenius endomorphism induced by `fieldAuto`.

### <a name="val-graphautomorphism"></a>`GraphAutomorphism`

```sml
val GraphAutomorphism : 'k grp * Perm.t -> ('k elt, 'k elt) MathMap.hom
```

`GraphAutomorphism (g, perm)` constructs the diagram automorphism induced by `perm`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_grp\_lie\_sig.sml; do not edit.</sub>
