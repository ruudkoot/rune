# signature MAGMA_ROOT_DTM

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ROOT_DTM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_root\_dtm\_sig.sml](../../../../../lib/compat/magma/lie/magma_root_dtm_sig.sml) |

## Synopsis

```sml
signature MAGMA_ROOT_DTM
structure MagmaRootDtm :> MAGMA_ROOT_DTM where type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type datum_hom = RootDatum.datum_hom
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRootDtm`](../str/MagmaRootDtm.md) | Typed Magma V2.30 root datum compatibility facade (`H107`: [`MagmaRootDtm`](../str/MagmaRootDtm.md)), dispatching directly to [`RootDatum`](#val-rootdatum). | [lib/compat/magma/lie/magma\_root\_dtm.sml](../../../../../lib/compat/magma/lie/magma_root_dtm.sml) |

Typed Magma V2.30 root datum compatibility facade (`H107`: [`MagmaRootDtm`](../str/MagmaRootDtm.md)),
wrapping [`ROOT_DATUM`](../../../math/lie/sig/ROOT_DATUM.md) for split, twisted, extended, and non-reduced root
data, isogenies, duality, fundamental groups, and morphisms.

**Equivalents** Magma V2.30 `H107` (`Root Data`), [`RootDatum`](#val-rootdatum),
[`TwistedRootDatum`](#val-twistedrootdatum), [`ToralRootDatum`](#val-toralrootdatum), [`ExtendedRootDatum`](#val-extendedrootdatum),
[`IrreducibleRootDatum`](#val-irreduciblerootdatum), [`IsogenyType`](#val-isogenytype), [`IsAdjoint`](#val-isadjoint), [`IsSimplyConnected`](#val-issimplyconnected),
[`IsSemisimple`](#val-issemisimple), [`IsTwisted`](#val-istwisted), [`IsReduced`](#val-isreduced), [`FundamentalGroup`](#val-fundamentalgroup),
[`IsogenyGroup`](#val-isogenygroup), [`CoisogenyGroup`](#val-coisogenygroup), [`Dual`](#val-dual), [`DirectSum`](#val-directsum), [`IsIsomorphic`](#val-isisomorphic),
[`IsIsogenous`](#val-isisogenous).

## Contents

[Types](#types) &middot;
[Construction and transforms](#construction-and-transforms) &middot;
[Inspection, invariants, and morphisms](#inspection-invariants-and-morphisms)

## Interface

<pre>
signature MAGMA_ROOT_DTM =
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
  type <a href="#type-isogeny_type">isogeny_type</a>
  type <a href="#type-datum_hom">datum_hom</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-rootdatum">RootDatum</a> : budget -&gt; string * isogeny_type -&gt; root_dtm
  val <a href="#val-rootdatumfrommatrices">RootDatumFromMatrices</a> : budget -&gt; IntMat.t * IntMat.t -&gt; root_dtm
  val <a href="#val-irreduciblerootdatum">IrreducibleRootDatum</a> : budget -&gt; string * int * isogeny_type -&gt; root_dtm
  val <a href="#val-twistedrootdatum">TwistedRootDatum</a> : budget -&gt; string * isogeny_type * int * Perm.t -&gt; root_dtm
  val <a href="#val-toralrootdatum">ToralRootDatum</a> : int -&gt; root_dtm
  val <a href="#val-extendedrootdatum">ExtendedRootDatum</a> : budget -&gt; root_dtm * int -&gt; root_dtm
  val <a href="#val-nonreducedbc">NonReducedBC</a> : budget -&gt; int * isogeny_type -&gt; root_dtm
  val <a href="#val-dual">Dual</a> : root_dtm -&gt; root_dtm
  val <a href="#val-directsum">DirectSum</a> : root_dtm * root_dtm -&gt; root_dtm
  val <a href="#val-rank">Rank</a> : root_dtm -&gt; int
  val <a href="#val-dimension">Dimension</a> : root_dtm -&gt; int
  val <a href="#val-cartanmatrix">CartanMatrix</a> : root_dtm -&gt; IntMat.t
  val <a href="#val-isogenytype">IsogenyType</a> : root_dtm -&gt; isogeny_type
  val <a href="#val-isadjoint">IsAdjoint</a> : root_dtm -&gt; bool
  val <a href="#val-issimplyconnected">IsSimplyConnected</a> : root_dtm -&gt; bool
  val <a href="#val-issemisimple">IsSemisimple</a> : root_dtm -&gt; bool
  val <a href="#val-istwisted">IsTwisted</a> : root_dtm -&gt; bool
  val <a href="#val-isreduced">IsReduced</a> : root_dtm -&gt; bool
  val <a href="#val-fundamentalgroup">FundamentalGroup</a> : root_dtm -&gt; AbelianGroup.t
  val <a href="#val-isogenygroup">IsogenyGroup</a> : root_dtm -&gt; AbelianGroup.t
  val <a href="#val-coisogenygroup">CoisogenyGroup</a> : root_dtm -&gt; AbelianGroup.t
  val <a href="#val-simpleroots">SimpleRoots</a> : root_dtm -&gt; IntMat.t
  val <a href="#val-simplecoroots">SimpleCoroots</a> : root_dtm -&gt; IntMat.t
  val <a href="#val-isisomorphic">IsIsomorphic</a> : root_dtm * root_dtm -&gt; bool * datum_hom option
  val <a href="#val-isisogenous">IsIsogenous</a> : root_dtm * root_dtm -&gt; bool * datum_hom option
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

### <a name="type-isogeny_type"></a>`isogeny_type`

```sml
type isogeny_type
```

Isogeny specification handle ([`ROOT_DATUM.isogeny_type`](../../../math/lie/sig/ROOT_DATUM.md#type-isogeny_type), refined via `where type`).

### <a name="type-datum_hom"></a>`datum_hom`

```sml
type datum_hom
```

Root datum morphism handle ([`ROOT_DATUM.datum_hom`](../../../math/lie/sig/ROOT_DATUM.md#type-datum_hom), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction and transforms

### <a name="val-rootdatum"></a>`RootDatum`

```sml
val RootDatum : budget -> string * isogeny_type -> root_dtm
```

`RootDatum bdg (name, isog)` builds a root datum for Cartan name `name` and isogeny `isog`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 [`RootDatum`](#val-rootdatum).

### <a name="val-rootdatumfrommatrices"></a>`RootDatumFromMatrices`

```sml
val RootDatumFromMatrices : budget -> IntMat.t * IntMat.t -> root_dtm
```

`RootDatumFromMatrices bdg (simpleRoots, simpleCoroots)` builds a root datum from integral matrices `A, B`.

### <a name="val-irreduciblerootdatum"></a>`IrreducibleRootDatum`

```sml
val IrreducibleRootDatum : budget -> string * int * isogeny_type -> root_dtm
```

`IrreducibleRootDatum bdg (family, rank, isog)` builds irreducible root datum `family_rank` with isogeny `isog`.

**Equivalents** Magma V2.30 [`IrreducibleRootDatum`](#val-irreduciblerootdatum).

### <a name="val-twistedrootdatum"></a>`TwistedRootDatum`

```sml
val TwistedRootDatum : budget -> string * isogeny_type * int * Perm.t -> root_dtm
```

`TwistedRootDatum bdg (name, isog, order, perm)` constructs a twisted root datum with diagram automorphism `perm`.

**Equivalents** Magma V2.30 [`TwistedRootDatum`](#val-twistedrootdatum).

### <a name="val-toralrootdatum"></a>`ToralRootDatum`

```sml
val ToralRootDatum : int -> root_dtm
```

`ToralRootDatum d` constructs the `d`\-dimensional pure toral root datum.

**Equivalents** Magma V2.30 [`ToralRootDatum`](#val-toralrootdatum).

### <a name="val-extendedrootdatum"></a>`ExtendedRootDatum`

```sml
val ExtendedRootDatum : budget -> root_dtm * int -> root_dtm
```

`ExtendedRootDatum bdg (rd, toralDim)` extends `rd` by a `toralDim`\-dimensional central torus.

**Equivalents** Magma V2.30 [`ExtendedRootDatum`](#val-extendedrootdatum).

### <a name="val-nonreducedbc"></a>`NonReducedBC`

```sml
val NonReducedBC : budget -> int * isogeny_type -> root_dtm
```

`NonReducedBC bdg (n, isog)` builds the non-reduced `BC_n` root datum.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : root_dtm -> root_dtm
```

`Dual rd` returns the dual root datum of `rd`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : root_dtm * root_dtm -> root_dtm
```

`DirectSum (rd1, rd2)` returns the orthogonal direct sum `rd1 (+) rd2`.

## Inspection, invariants, and morphisms

### <a name="val-rank"></a>`Rank`

```sml
val Rank : root_dtm -> int
```

`Rank rd` returns the semisimple rank of `rd`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : root_dtm -> int
```

`Dimension rd` returns the lattice dimension of `rd`.

### <a name="val-cartanmatrix"></a>`CartanMatrix`

```sml
val CartanMatrix : root_dtm -> IntMat.t
```

`CartanMatrix rd` returns the Cartan matrix of `rd`.

### <a name="val-isogenytype"></a>`IsogenyType`

```sml
val IsogenyType : root_dtm -> isogeny_type
```

`IsogenyType rd` returns the [`ROOT_DATUM.isogeny_type`](../../../math/lie/sig/ROOT_DATUM.md#type-isogeny_type) of `rd`.

### <a name="val-isadjoint"></a>`IsAdjoint`

```sml
val IsAdjoint : root_dtm -> bool
```

`IsAdjoint rd` tests whether `rd` is adjoint.

### <a name="val-issimplyconnected"></a>`IsSimplyConnected`

```sml
val IsSimplyConnected : root_dtm -> bool
```

`IsSimplyConnected rd` tests whether `rd` is simply connected.

### <a name="val-issemisimple"></a>`IsSemisimple`

```sml
val IsSemisimple : root_dtm -> bool
```

`IsSemisimple rd` tests whether `Rank rd = Dimension rd`.

### <a name="val-istwisted"></a>`IsTwisted`

```sml
val IsTwisted : root_dtm -> bool
```

`IsTwisted rd` tests whether `rd` carries a non-trivial twist.

### <a name="val-isreduced"></a>`IsReduced`

```sml
val IsReduced : root_dtm -> bool
```

`IsReduced rd` tests whether `rd` is reduced.

### <a name="val-fundamentalgroup"></a>`FundamentalGroup`

```sml
val FundamentalGroup : root_dtm -> AbelianGroup.t
```

`FundamentalGroup rd` computes the algebraic fundamental group `P(Phi) / X` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-isogenygroup"></a>`IsogenyGroup`

```sml
val IsogenyGroup : root_dtm -> AbelianGroup.t
```

`IsogenyGroup rd` computes `X / Z*Phi` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-coisogenygroup"></a>`CoisogenyGroup`

```sml
val CoisogenyGroup : root_dtm -> AbelianGroup.t
```

`CoisogenyGroup rd` computes `Y / Z*Phi^v` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-simpleroots"></a>`SimpleRoots`

```sml
val SimpleRoots : root_dtm -> IntMat.t
```

`SimpleRoots rd` returns the integral simple roots matrix of `rd`.

### <a name="val-simplecoroots"></a>`SimpleCoroots`

```sml
val SimpleCoroots : root_dtm -> IntMat.t
```

`SimpleCoroots rd` returns the integral simple coroots matrix of `rd`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : root_dtm * root_dtm -> bool * datum_hom option
```

`IsIsomorphic (rd1, rd2)` returns `(true, SOME hom)` iff `rd1` and `rd2` are isomorphic root data.

### <a name="val-isisogenous"></a>`IsIsogenous`

```sml
val IsIsogenous : root_dtm * root_dtm -> bool * datum_hom option
```

`IsIsogenous (rd1, rd2)` returns `(true, SOME hom)` iff `rd1` and `rd2` are isogenous root data.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_root\_dtm\_sig.sml; do not edit.</sub>
