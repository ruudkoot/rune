# signature KAC_MOODY

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **KAC_MOODY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/kac\_moody\_sig.sml](../../../../../lib/math/lie/kac_moody_sig.sml) |

## Synopsis

```sml
signature KAC_MOODY
structure KacMoody :> KAC_MOODY where type cartan_t = Cartan.t and type 'k lie_alg = 'k LieAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`KacMoody`](../str/KacMoody.md) | Kac-Moody Lie algebras (`H111`) over generalized Cartan matrices: finite, affine, and indefinite classification via exact symmetrizer and Sylvester signature, Kac marks and dual Kac marks, real vs imaginary roots via Weyl orbit descent to the fundamental chamber `K`, Peterson and Serre/Berman-Moody exact root multiplicities with pure functional memoization (zero `ref`), untwisted affine loop-central-derivation Lie algebras with invariant form, and Weyl-Kac character truncation. | [lib/math/lie/kac\_moody.sml](../../../../../lib/math/lie/kac_moody.sml) |

Kac-Moody Lie algebras (`H111`) over generalized Cartan matrices: finite,
affine, and indefinite types, real vs imaginary roots, Peterson and
Berman-Moody root multiplicities, affine loop-central-derivation algebras,
and Weyl-Kac character truncation.

All root enumerations, Peterson recursions, and Weyl-Kac character expansions
enforce `#maxKmHeight` and `#maxRoots` from [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

**Equivalents** Magma V2.30 `H111` (`Kac-Moody Lie Algebras`),
`KacMoodyLieAlgebra`, `AffineLieAlgebra`, `CartanMatrix`, `IsRealRoot`,
`IsImaginaryRoot`, `RootMultiplicity`, `NullRoot`, `WeylKacCharacter`.

## Contents

[Types](#types) &middot;
[Construction and classification](#construction-and-classification) &middot;
[Roots, Peterson / Berman-Moody multiplicities, affine bracket, and Weyl-Kac](#roots-peterson--berman-moody-multiplicities-affine-bracket-and-weyl-kac)

## Interface

<pre>
signature KAC_MOODY =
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
  type <a href="#type-cartan_t">cartan_t</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  datatype <a href="#type-km_kind">km_kind</a> =
      <a href="#con-finitetype">FiniteType</a>
    | <a href="#con-affinetype">AffineType</a>
    | <a href="#con-indefinitetype">IndefiniteType</a>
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
  type <a href="#type-t">t</a>
  val <a href="#val-fromgcm">fromGCM</a> : budget -&gt; IntMat.t -&gt; t
  val <a href="#val-fromcartan">fromCartan</a> : budget -&gt; cartan_t -&gt; t
  val <a href="#val-affinefromfinitename">affineFromFiniteName</a> : budget -&gt; string -&gt; t
  val <a href="#val-twistedaffine">twistedAffine</a> : budget -&gt; string * int -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-gcm">gcm</a> : t -&gt; IntMat.t
  val <a href="#val-kind">kind</a> : t -&gt; km_kind
  val <a href="#val-issymmetrizable">isSymmetrizable</a> : t -&gt; bool
  val <a href="#val-symmetrizeropt">symmetrizerOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-kaclabelsopt">kacLabelsOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-dualkaclabelsopt">dualKacLabelsOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-nullrootopt">nullRootOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-canonicalcentralopt">canonicalCentralOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-innerproduct">innerProduct</a> : t * IntInf.int vector * IntInf.int vector -&gt; Rational.t
  val <a href="#val-simplereflection">simpleReflection</a> : t * int * IntInf.int vector -&gt; IntInf.int vector
  val <a href="#val-isrealroot">isRealRoot</a> : budget -&gt; t * IntInf.int vector -&gt; bool
  val <a href="#val-isimaginaryroot">isImaginaryRoot</a> : budget -&gt; t * IntInf.int vector -&gt; bool
  val <a href="#val-rootmultiplicity">rootMultiplicity</a> : budget -&gt; t * IntInf.int vector -&gt; (IntInf.int, int) MathError.decision
  val <a href="#val-positiverootsuptoheight">positiveRootsUpToHeight</a> : budget -&gt; t * int -&gt; (km_root list, km_root list) MathError.decision
  val <a href="#val-realrootsuptoheight">realRootsUpToHeight</a> :
      budget -&gt; t * int -&gt; (IntInf.int vector list, IntInf.int vector list) MathError.decision
  val <a href="#val-imaginaryrootsuptoheight">imaginaryRootsUpToHeight</a> : budget -&gt; t * int -&gt; (km_root list, km_root list) MathError.decision
  val <a href="#val-finitesubalgebraopt">finiteSubalgebraOpt</a> : budget -&gt; t -&gt; Rational.t lie_alg option
  val <a href="#val-affinezero">affineZero</a> : t -&gt; affine_elt
  val <a href="#val-affinecentral">affineCentral</a> : t -&gt; affine_elt
  val <a href="#val-affinederivation">affineDerivation</a> : t -&gt; affine_elt
  val <a href="#val-affinebracket">affineBracket</a> : budget -&gt; t * affine_elt * affine_elt -&gt; affine_elt
  val <a href="#val-weylkaccharacter">weylKacCharacter</a> :
      budget -&gt; t * IntInf.int vector * int -&gt; (weight_mult list, weight_mult list) MathError.decision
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

### <a name="type-cartan_t"></a>`cartan_t`

```sml
type cartan_t
```

Coxeter/Cartan system handle ([`CARTAN.t`](../sig/CARTAN.md#type-t), refined via `where type`).

### <a name="type-lie_alg"></a>`lie_alg`

```sml
type 'k lie_alg
```

Lie algebra handle ([`LIE_ALG.t`](../sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-km_kind"></a>`km_kind`

```sml
datatype km_kind =
    FiniteType
  | AffineType
  | IndefiniteType
```

Kac classification of an indecomposable generalized Cartan matrix.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finitetype"></a>`FiniteType` |  | Positive-definite finite Cartan matrix (`det > 0`). |
| <a name="con-affinetype"></a>`AffineType` |  | Positive-semidefinite corank-1 affine Cartan matrix. |
| <a name="con-indefinitetype"></a>`IndefiniteType` |  | Hyperbolic or general indefinite generalized Cartan matrix. |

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

Single positive Kac-Moody root with height, real/imaginary classification, norm, and exact multiplicity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-km_root.coords"></a>`coords` | `IntInf.int vector` | Simple-root coordinate vector `[c_1, ..., c_r]` (`c_i >= 0`). |
| <a name="fld-km_root.height"></a>`height` | `IntInf.int` | Root height `sum c_i > 0`. |
| <a name="fld-km_root.isreal"></a>`isReal` | `bool` | `true` iff root lies in the Weyl orbit of a simple root (`(alpha\|alpha) > 0`). |
| <a name="fld-km_root.normsquared"></a>`normSquared` | `Rational.t` | Invariant bilinear norm `(alpha \| alpha)` (for symmetrizable GCMs). |
| <a name="fld-km_root.multiplicity"></a>`multiplicity` | `IntInf.int` | Exact dimension `dim g_alpha` (`1` for real roots; Peterson/Berman-Moody for imaginary). |

### <a name="type-weight_mult"></a>`weight_mult`

```sml
type weight_mult = {
  weight : IntInf.int vector,
  mult : IntInf.int
}
```

Weight paired with its exact multiplicity in a truncated integrable highest-weight representation.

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

Element of untwisted affine Kac-Moody algebra `g_hat = (g (x) Q[t, t^-1]) (+) Q*c (+) Q*d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affine_elt.finitepart"></a>`finitePart` | `(int * Rational.t vector) list` | Sorted `(loopDeg, gVec)` pairs for `sum x_n t^n`. |
| <a name="fld-affine_elt.centralcoeff"></a>`centralCoeff` | `Rational.t` | Coefficient of canonical central element `c`. |
| <a name="fld-affine_elt.derivationcoeff"></a>`derivationCoeff` | `Rational.t` | Coefficient of degree derivation `d = t * d/dt`. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable Kac-Moody Lie algebra descriptor determined by a generalized Cartan matrix `A`.

## Construction and classification

### <a name="val-fromgcm"></a>`fromGCM`

```sml
val fromGCM : budget -> IntMat.t -> t
```

`fromGCM bdg mat` validates generalized Cartan matrix `mat` and builds its Kac-Moody Lie algebra.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` if `mat` is not a valid GCM.

**Equivalents** Magma V2.30 `KacMoodyLieAlgebra`.

### <a name="val-fromcartan"></a>`fromCartan`

```sml
val fromCartan : budget -> cartan_t -> t
```

`fromCartan bdg c` constructs the Kac-Moody Lie algebra for crystallographic [`CARTAN.t`](../sig/CARTAN.md#type-t) system `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `c` is non-crystallographic.

### <a name="val-affinefromfinitename"></a>`affineFromFiniteName`

```sml
val affineFromFiniteName : budget -> string -> t
```

`affineFromFiniteName bdg name` constructs the untwisted affine Kac-Moody algebra `g~` for irreducible finite `name`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `name` is not irreducible finite crystallographic.

**Equivalents** Magma V2.30 `AffineLieAlgebra`.

### <a name="val-twistedaffine"></a>`twistedAffine`

```sml
val twistedAffine : budget -> string * int -> t
```

`twistedAffine bdg (name, order)` builds twisted affine algebra `X_n^(order)` (`order in {2, 3}`, e.g. `("A2", 2)`, `("D4", 3)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on unsupported twist parameters.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank km` returns the number of simple roots (rows/columns of the GCM).

### <a name="val-gcm"></a>`gcm`

```sml
val gcm : t -> IntMat.t
```

`gcm km` returns the generalized Cartan matrix `A` of `km`.

**Equivalents** Magma V2.30 `CartanMatrix`.

### <a name="val-kind"></a>`kind`

```sml
val kind : t -> km_kind
```

`kind km` classifies `km` as [`FiniteType`](#con-finitetype), [`AffineType`](#con-affinetype), or [`IndefiniteType`](#con-indefinitetype).

### <a name="val-issymmetrizable"></a>`isSymmetrizable`

```sml
val isSymmetrizable : t -> bool
```

`isSymmetrizable km` returns `true` iff there exists a positive diagonal matrix `D` making `D * A` symmetric.

### <a name="val-symmetrizeropt"></a>`symmetrizerOpt`

```sml
val symmetrizerOpt : t -> IntInf.int vector option
```

`symmetrizerOpt km` returns minimal positive integer diagonal entries `D` with `D * A` symmetric, else `NONE`.

### <a name="val-kaclabelsopt"></a>`kacLabelsOpt`

```sml
val kacLabelsOpt : t -> IntInf.int vector option
```

`kacLabelsOpt km` returns the minimal positive integer marks `[a_0, ..., a_l]` with `A * a = 0` for affine `km`, else `NONE`.

### <a name="val-dualkaclabelsopt"></a>`dualKacLabelsOpt`

```sml
val dualKacLabelsOpt : t -> IntInf.int vector option
```

`dualKacLabelsOpt km` returns the dual Kac marks `[a_0^v, ..., a_l^v]` with `a^v * A = 0` for affine `km`, else `NONE`.

### <a name="val-nullrootopt"></a>`nullRootOpt`

```sml
val nullRootOpt : t -> IntInf.int vector option
```

`nullRootOpt km` returns the primitive positive imaginary null root `delta = sum a_i alpha_i` for affine `km`.

**Equivalents** Magma V2.30 `NullRoot`.

### <a name="val-canonicalcentralopt"></a>`canonicalCentralOpt`

```sml
val canonicalCentralOpt : t -> IntInf.int vector option
```

`canonicalCentralOpt km` returns the coroot coordinates of canonical central element `c = sum a_i^v alpha_i^v` for affine `km`.

## Roots, Peterson / Berman-Moody multiplicities, affine bracket, and Weyl-Kac

### <a name="val-innerproduct"></a>`innerProduct`

```sml
val innerProduct : t * IntInf.int vector * IntInf.int vector -> Rational.t
```

`innerProduct (km, u, v)` evaluates the symmetric invariant form `(u | v)` on simple-root vectors for symmetrizable `km`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `km` is non-symmetrizable or lengths mismatch.

### <a name="val-simplereflection"></a>`simpleReflection`

```sml
val simpleReflection : t * int * IntInf.int vector -> IntInf.int vector
```

`simpleReflection (km, i, alpha)` applies Weyl reflection `s_i` (`1 <= i <= rank km`) to simple-root vector `alpha`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch`.

### <a name="val-isrealroot"></a>`isRealRoot`

```sml
val isRealRoot : budget -> t * IntInf.int vector -> bool
```

`isRealRoot bdg (km, alpha)` tests whether `alpha` is a real root (Weyl-conjugate to a simple root).

**Equivalents** Magma V2.30 `IsRealRoot`.

### <a name="val-isimaginaryroot"></a>`isImaginaryRoot`

```sml
val isImaginaryRoot : budget -> t * IntInf.int vector -> bool
```

`isImaginaryRoot bdg (km, alpha)` tests whether `alpha` is an imaginary root (in the Weyl orbit of the Tits cone interior `K`).

**Equivalents** Magma V2.30 `IsImaginaryRoot`.

### <a name="val-rootmultiplicity"></a>`rootMultiplicity`

```sml
val rootMultiplicity : budget -> t * IntInf.int vector -> (IntInf.int, int) MathError.decision
```

`rootMultiplicity bdg (km, alpha)` computes exact `dim g_alpha` via Peterson's (or Berman-Moody's) recursive formula.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with height reached if `height alpha` exceeds `#maxKmHeight bdg`.

**Equivalents** Magma V2.30 `RootMultiplicity`.

### <a name="val-positiverootsuptoheight"></a>`positiveRootsUpToHeight`

```sml
val positiveRootsUpToHeight : budget -> t * int -> (km_root list, km_root list) MathError.decision
```

`positiveRootsUpToHeight bdg (km, maxHeight)` enumerates all positive real and imaginary roots of height `<= maxHeight`.

### <a name="val-realrootsuptoheight"></a>`realRootsUpToHeight`

```sml
val realRootsUpToHeight :
    budget -> t * int -> (IntInf.int vector list, IntInf.int vector list) MathError.decision
```

`realRootsUpToHeight bdg (km, maxHeight)` enumerates all positive real roots of height `<= maxHeight`.

### <a name="val-imaginaryrootsuptoheight"></a>`imaginaryRootsUpToHeight`

```sml
val imaginaryRootsUpToHeight : budget -> t * int -> (km_root list, km_root list) MathError.decision
```

`imaginaryRootsUpToHeight bdg (km, maxHeight)` enumerates all positive imaginary roots of height `<= maxHeight` with multiplicities.

### <a name="val-finitesubalgebraopt"></a>`finiteSubalgebraOpt`

```sml
val finiteSubalgebraOpt : budget -> t -> Rational.t lie_alg option
```

`finiteSubalgebraOpt bdg km` returns `SOME g` for untwisted affine `km = g_hat`, or `NONE` otherwise.

### <a name="val-affinezero"></a>`affineZero`

```sml
val affineZero : t -> affine_elt
```

`affineZero km` returns the zero element of untwisted affine `km`.

### <a name="val-affinecentral"></a>`affineCentral`

```sml
val affineCentral : t -> affine_elt
```

`affineCentral km` returns the canonical central element `c` of untwisted affine `km`.

### <a name="val-affinederivation"></a>`affineDerivation`

```sml
val affineDerivation : t -> affine_elt
```

`affineDerivation km` returns the scaling derivation `d` of untwisted affine `km`.

### <a name="val-affinebracket"></a>`affineBracket`

```sml
val affineBracket : budget -> t * affine_elt * affine_elt -> affine_elt
```

`affineBracket bdg (km, x, y)` evaluates the affine Lie bracket `[x, y]` in `g_hat = (g (x) Q[t, t^-1]) (+) Q*c (+) Q*d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `km` is not an untwisted affine Lie algebra.

### <a name="val-weylkaccharacter"></a>`weylKacCharacter`

```sml
val weylKacCharacter :
    budget -> t * IntInf.int vector * int -> (weight_mult list, weight_mult list) MathError.decision
```

`weylKacCharacter bdg (km, highestWeight, maxDepth)` computes truncated weight multiplicities of `L(highestWeight)` to depth `maxDepth`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `highestWeight` is not dominant integral.

**Equivalents** Magma V2.30 `WeylKacCharacter`.

---

<sub>Generated by runedoc from lib/math/lie/kac\_moody\_sig.sml; do not edit.</sub>
