# signature MAGMA_ALG_LIE_KM

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_LIE_KM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_alg\_lie\_km\_sig.sml](../../../../../lib/compat/magma/lie/magma_alg_lie_km_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_LIE_KM
structure MagmaAlgLieKM :> MAGMA_ALG_LIE_KM where type km_alg = KacMoody.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgLieKM`](../str/MagmaAlgLieKM.md) | Typed Magma V2.30 Kac-Moody Lie algebra compatibility facade (`H111`: [`MagmaAlgLieKM`](../str/MagmaAlgLieKM.md)), dispatching directly to `KacMoody`. | [lib/compat/magma/lie/magma\_alg\_lie\_km.sml](../../../../../lib/compat/magma/lie/magma_alg_lie_km.sml) |

Typed Magma V2.30 Kac-Moody Lie algebra compatibility facade (`H111`:
[`MagmaAlgLieKM`](../str/MagmaAlgLieKM.md)), wrapping [`KAC_MOODY`](../../../math/lie/sig/KAC_MOODY.md) for generalized Cartan matrices,
Peterson/Berman-Moody root multiplicities, affine algebras, and Weyl-Kac
characters.

**Equivalents** Magma V2.30 `H111` (`Kac-Moody Lie Algebras`),
[`KacMoodyLieAlgebra`](#val-kacmoodyliealgebra), [`AffineLieAlgebra`](#val-affineliealgebra), [`CartanMatrix`](#val-cartanmatrix), [`IsRealRoot`](#val-isrealroot),
[`IsImaginaryRoot`](#val-isimaginaryroot), [`RootMultiplicity`](#val-rootmultiplicity), [`NullRoot`](#val-nullroot), [`WeylKacCharacter`](#val-weylkaccharacter).

## Contents

[Types](#types) &middot;
[Construction, roots, multiplicities, affine brackets, and characters](#construction-roots-multiplicities-affine-brackets-and-characters)

## Interface

<pre>
signature MAGMA_ALG_LIE_KM =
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
  type <a href="#type-km_alg">km_alg</a>
  type <a href="#type-km_root">km_root</a> = {
    <a href="#fld-km_root.coords">coords</a> : IntInf.int vector,
    <a href="#fld-km_root.height">height</a> : IntInf.int,
    <a href="#fld-km_root.isreal">isReal</a> : bool,
    <a href="#fld-km_root.normsquared">normSquared</a> : Rational.t,
    <a href="#fld-km_root.multiplicity">multiplicity</a> : IntInf.int
  }
  type <a href="#type-weight_mult">weight_mult</a> = {
    <a href="#fld-weight_mult.weight">weight</a> : IntInf.int vector,
    <a href="#fld-weight_mult.mult">mult</a> : IntInf.int
  }
  type <a href="#type-affine_elt">affine_elt</a> = {
    <a href="#fld-affine_elt.finitepart">finitePart</a> : (int * Rational.t vector) list,
    <a href="#fld-affine_elt.centralcoeff">centralCoeff</a> : Rational.t,
    <a href="#fld-affine_elt.derivationcoeff">derivationCoeff</a> : Rational.t
  }
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-kacmoodyliealgebra">KacMoodyLieAlgebra</a> : budget -&gt; IntMat.t -&gt; km_alg
  val <a href="#val-affineliealgebra">AffineLieAlgebra</a> : budget -&gt; string -&gt; km_alg
  val <a href="#val-twistedaffineliealgebra">TwistedAffineLieAlgebra</a> : budget -&gt; string * int -&gt; km_alg
  val <a href="#val-cartanmatrix">CartanMatrix</a> : km_alg -&gt; IntMat.t
  val <a href="#val-rank">Rank</a> : km_alg -&gt; int
  val <a href="#val-isfinitetype">IsFiniteType</a> : km_alg -&gt; bool
  val <a href="#val-isaffinetype">IsAffineType</a> : km_alg -&gt; bool
  val <a href="#val-isindefinitetype">IsIndefiniteType</a> : km_alg -&gt; bool
  val <a href="#val-issymmetrizable">IsSymmetrizable</a> : km_alg -&gt; bool
  val <a href="#val-isrealroot">IsRealRoot</a> : budget -&gt; km_alg * IntInf.int vector -&gt; bool
  val <a href="#val-isimaginaryroot">IsImaginaryRoot</a> : budget -&gt; km_alg * IntInf.int vector -&gt; bool
  val <a href="#val-rootmultiplicity">RootMultiplicity</a> : budget -&gt; km_alg * IntInf.int vector -&gt; (IntInf.int, int) MathError.decision
  val <a href="#val-positiverootsuptoheight">PositiveRootsUpToHeight</a> : budget -&gt; km_alg * int -&gt; (km_root list, km_root list) MathError.decision
  val <a href="#val-nullroot">NullRoot</a> : km_alg -&gt; IntInf.int vector option
  val <a href="#val-canonicalcentralelement">CanonicalCentralElement</a> : km_alg -&gt; IntInf.int vector option
  val <a href="#val-affinebracket">AffineBracket</a> : budget -&gt; km_alg * affine_elt * affine_elt -&gt; affine_elt
  val <a href="#val-weylkaccharacter">WeylKacCharacter</a> :
      budget -&gt; km_alg * IntInf.int vector * int -&gt; (weight_mult list, weight_mult list) MathError.decision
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

### <a name="type-km_alg"></a>`km_alg`

```sml
type km_alg
```

Kac-Moody Lie algebra handle ([`KAC_MOODY.t`](../../../math/lie/sig/KAC_MOODY.md#type-t), refined via `where type`).

### <a name="type-km_root"></a>`km_root`

```sml
type km_root = {
  coords : IntInf.int vector,
  height : IntInf.int,
  isReal : bool,
  normSquared : Rational.t,
  multiplicity : IntInf.int
}
```

Root record matching [`KAC_MOODY.km_root`](../../../math/lie/sig/KAC_MOODY.md#type-km_root).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-km_root.coords"></a>`coords` | `IntInf.int vector` |  |
| <a name="fld-km_root.height"></a>`height` | `IntInf.int` |  |
| <a name="fld-km_root.isreal"></a>`isReal` | `bool` |  |
| <a name="fld-km_root.normsquared"></a>`normSquared` | `Rational.t` |  |
| <a name="fld-km_root.multiplicity"></a>`multiplicity` | `IntInf.int` |  |

### <a name="type-weight_mult"></a>`weight_mult`

```sml
type weight_mult = {
  weight : IntInf.int vector,
  mult : IntInf.int
}
```

Weight multiplicity pair matching [`KAC_MOODY.weight_mult`](../../../math/lie/sig/KAC_MOODY.md#type-weight_mult).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weight_mult.weight"></a>`weight` | `IntInf.int vector` |  |
| <a name="fld-weight_mult.mult"></a>`mult` | `IntInf.int` |  |

### <a name="type-affine_elt"></a>`affine_elt`

```sml
type affine_elt = {
  finitePart : (int * Rational.t vector) list,
  centralCoeff : Rational.t,
  derivationCoeff : Rational.t
}
```

Affine algebra element matching [`KAC_MOODY.affine_elt`](../../../math/lie/sig/KAC_MOODY.md#type-affine_elt).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affine_elt.finitepart"></a>`finitePart` | `(int * Rational.t vector) list` |  |
| <a name="fld-affine_elt.centralcoeff"></a>`centralCoeff` | `Rational.t` |  |
| <a name="fld-affine_elt.derivationcoeff"></a>`derivationCoeff` | `Rational.t` |  |

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction, roots, multiplicities, affine brackets, and characters

### <a name="val-kacmoodyliealgebra"></a>`KacMoodyLieAlgebra`

```sml
val KacMoodyLieAlgebra : budget -> IntMat.t -> km_alg
```

`KacMoodyLieAlgebra bdg mat` constructs the Kac-Moody algebra for generalized Cartan matrix `mat`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 [`KacMoodyLieAlgebra`](#val-kacmoodyliealgebra).

### <a name="val-affineliealgebra"></a>`AffineLieAlgebra`

```sml
val AffineLieAlgebra : budget -> string -> km_alg
```

`AffineLieAlgebra bdg name` constructs the untwisted affine Kac-Moody algebra `g~` for finite `name`.

**Equivalents** Magma V2.30 [`AffineLieAlgebra`](#val-affineliealgebra).

### <a name="val-twistedaffineliealgebra"></a>`TwistedAffineLieAlgebra`

```sml
val TwistedAffineLieAlgebra : budget -> string * int -> km_alg
```

`TwistedAffineLieAlgebra bdg (name, order)` constructs twisted affine Kac-Moody algebra `X_n^(order)`.

### <a name="val-cartanmatrix"></a>`CartanMatrix`

```sml
val CartanMatrix : km_alg -> IntMat.t
```

`CartanMatrix km` returns the generalized Cartan matrix of `km`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : km_alg -> int
```

`Rank km` returns the simple-root rank of `km`.

### <a name="val-isfinitetype"></a>`IsFiniteType`

```sml
val IsFiniteType : km_alg -> bool
```

`IsFiniteType km` tests whether `km` is of finite type.

### <a name="val-isaffinetype"></a>`IsAffineType`

```sml
val IsAffineType : km_alg -> bool
```

`IsAffineType km` tests whether `km` is of affine type.

### <a name="val-isindefinitetype"></a>`IsIndefiniteType`

```sml
val IsIndefiniteType : km_alg -> bool
```

`IsIndefiniteType km` tests whether `km` is of indefinite type.

### <a name="val-issymmetrizable"></a>`IsSymmetrizable`

```sml
val IsSymmetrizable : km_alg -> bool
```

`IsSymmetrizable km` tests whether the GCM of `km` is symmetrizable.

### <a name="val-isrealroot"></a>`IsRealRoot`

```sml
val IsRealRoot : budget -> km_alg * IntInf.int vector -> bool
```

`IsRealRoot bdg (km, alpha)` tests whether `alpha` is a real root of `km`.

### <a name="val-isimaginaryroot"></a>`IsImaginaryRoot`

```sml
val IsImaginaryRoot : budget -> km_alg * IntInf.int vector -> bool
```

`IsImaginaryRoot bdg (km, alpha)` tests whether `alpha` is an imaginary root of `km`.

### <a name="val-rootmultiplicity"></a>`RootMultiplicity`

```sml
val RootMultiplicity : budget -> km_alg * IntInf.int vector -> (IntInf.int, int) MathError.decision
```

`RootMultiplicity bdg (km, alpha)` computes exact `dim g_alpha` via Peterson / Berman-Moody recursion.

### <a name="val-positiverootsuptoheight"></a>`PositiveRootsUpToHeight`

```sml
val PositiveRootsUpToHeight : budget -> km_alg * int -> (km_root list, km_root list) MathError.decision
```

`PositiveRootsUpToHeight bdg (km, maxHeight)` enumerates all positive roots of height `<= maxHeight`.

### <a name="val-nullroot"></a>`NullRoot`

```sml
val NullRoot : km_alg -> IntInf.int vector option
```

`NullRoot km` returns `SOME delta` for affine `km`, else `NONE`.

### <a name="val-canonicalcentralelement"></a>`CanonicalCentralElement`

```sml
val CanonicalCentralElement : km_alg -> IntInf.int vector option
```

`CanonicalCentralElement km` returns `SOME c` for affine `km`, else `NONE`.

### <a name="val-affinebracket"></a>`AffineBracket`

```sml
val AffineBracket : budget -> km_alg * affine_elt * affine_elt -> affine_elt
```

`AffineBracket bdg (km, x, y)` evaluates the bracket `[x, y]` in untwisted affine `km`.

### <a name="val-weylkaccharacter"></a>`WeylKacCharacter`

```sml
val WeylKacCharacter :
    budget -> km_alg * IntInf.int vector * int -> (weight_mult list, weight_mult list) MathError.decision
```

`WeylKacCharacter bdg (km, highestWeight, maxDepth)` computes truncated integrable character weights up to `maxDepth`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_alg\_lie\_km\_sig.sml; do not edit.</sub>
