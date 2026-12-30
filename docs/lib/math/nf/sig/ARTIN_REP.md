# signature ARTIN_REP

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **ARTIN_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/artin\_rep\_sig.sml](../../../../../lib/math/nf/artin_rep_sig.sml) |

## Synopsis

```sml
signature ARTIN_REP
structure ArtinRep :> ARTIN_REP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArtinRep`](../str/ArtinRep.md) | Tim Dokchitser's Artin representations (`H48`) over `Q` with exact Dixon-Schneider character tables, [`GaloisFk`](../str/GaloisFk.md) Galois groups, `LocalField` higher ramification filtrations, exact Artin and Swan conductors, Dokchitser Frobenius identification, local Euler factors at unramified and ramified primes, complex conjugation eigenvalues, global Artin root numbers, and `LSeries` bridges. | [lib/math/nf/artin\_rep.sml](../../../../../lib/math/nf/artin_rep.sml) |

Tim Dokchitser's Artin representations (`H48`) over `Q` with exact
Dixon-Schneider character tables, [`GaloisFk`](../str/GaloisFk.md) Galois groups, [`LocalField`](../../padic/str/LocalField.md)
higher ramification filtrations, exact Artin and Swan conductors (satisfying
the Conductor-Discriminant formula), Dokchitser Frobenius identification,
local Euler factors at all unramified and ramified primes, complex
conjugation eigenvalues, global Artin root numbers, and [`LSeries`](../../realinf/str/LSeries.md) bridges.

Zero mutable `ref` caches: all character tables, ramification filtrations,
and Frobenius identification polynomials live inside immutable [`field_ctx`](#type-field_ctx)
handles.

**Equivalents** Magma V2.30 H48 `ArtinRepresentations`, `ArtinRepresentation`,
`Degree`, `Character`, `Conductor`, `EulerFactor`, `FrobeniusElement`,
`DirectSum`, `TensorProduct`, `Determinant`, `Induction`, `Restriction`,
`Decompose`, `RootNumber`, `Indicator`, [`LSeries`](../../realinf/str/LSeries.md); PARI/GP `lfunartin`.

## Contents

[Types](#types) &middot;
[Field context initialization and character table inspection](#field-context-initialization-and-character-table-inspection) &middot;
[Representation constructors](#representation-constructors) &middot;
[Representation algebra](#representation-algebra) &middot;
[Inspection, conductors, Euler factors, Gamma factors, root numbers, and L-series](#inspection-conductors-euler-factors-gamma-factors-root-numbers-and-l-series)

## Interface

<pre>
signature ARTIN_REP =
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
  type <a href="#type-field_ctx">field_ctx</a>
  type <a href="#type-t">t</a>
  type <a href="#type-ram_data">ram_data</a> = {
    <a href="#fld-ram_data.prime">prime</a> : IntInf.int,
    <a href="#fld-ram_data.decomporder">decompOrder</a> : int,
    <a href="#fld-ram_data.inertiaorder">inertiaOrder</a> : int,
    <a href="#fld-ram_data.wildinertiaorder">wildInertiaOrder</a> : int,
    <a href="#fld-ram_data.ramsteps">ramSteps</a> : (int * Perm.t list) list,
    <a href="#fld-ram_data.froblift">frobLift</a> : Perm.t
  }
  type <a href="#type-lseries_data">lseries_data</a> = {
    <a href="#fld-lseries_data.conductor">conductor</a> : IntInf.int,
    <a href="#fld-lseries_data.gammashifts">gammaShifts</a> : int list,
    <a href="#fld-lseries_data.eulerfactoratprime">eulerFactorAtPrime</a> : int -&gt; IntInf.int -&gt; ComplexBall.t PolyCtx.poly,
    <a href="#fld-lseries_data.degree">degree</a> : int,
    <a href="#fld-lseries_data.isselfdual">isSelfDual</a> : bool
  }
  val <a href="#val-initfield">initField</a> : budget -&gt; int -&gt; IntPoly.t -&gt; field_ctx
  val <a href="#val-fieldpoly">fieldPoly</a> : field_ctx -&gt; IntPoly.t
  val <a href="#val-galoisfk">galoisFk</a> : field_ctx -&gt; GaloisFk.t
  val <a href="#val-galoisgroup">galoisGroup</a> : field_ctx -&gt; PermGroup.t
  val <a href="#val-conjclasses">conjClasses</a> : field_ctx -&gt; PermSubgroups.conj_class list
  val <a href="#val-classindex">classIndex</a> : field_ctx * Perm.t -&gt; int
  val <a href="#val-irredreps">irredReps</a> : field_ctx -&gt; t list
  val <a href="#val-ramifiedprimes">ramifiedPrimes</a> : field_ctx -&gt; IntInf.int list
  val <a href="#val-ramificationdata">ramificationData</a> : field_ctx * IntInf.int -&gt; ram_data
  val <a href="#val-frobeniusclass">frobeniusClass</a> : field_ctx * IntInf.int -&gt; int
  val <a href="#val-fromgaloischar">fromGaloisChar</a> : field_ctx * ComplexBall.t vector -&gt; t
  val <a href="#val-trivial">trivial</a> : field_ctx -&gt; t
  val <a href="#val-fromquadraticfield">fromQuadraticField</a> : budget -&gt; int -&gt; IntInf.int -&gt; t
  val <a href="#val-fromdirichletchar">fromDirichletChar</a> : budget -&gt; int -&gt; ZnStar.group * ZnStar.dchar -&gt; t
  val <a href="#val-regularrep">regularRep</a> : field_ctx -&gt; t
  val <a href="#val-permrep">permRep</a> : field_ctx -&gt; t
  val <a href="#val-cosetpermrep">cosetPermRep</a> : field_ctx * PermGroup.t -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-tensorproduct">tensorProduct</a> : t * t -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-twist">twist</a> : t * t -&gt; t
  val <a href="#val-determinant">determinant</a> : int -&gt; t -&gt; t
  val <a href="#val-restriction">restriction</a> : budget -&gt; t * PermGroup.t -&gt; {<a href="#fld-restriction.subgroup">subgroup</a> : PermGroup.t, <a href="#fld-restriction.classes">classes</a> : PermSubgroups.conj_class list, <a href="#fld-restriction.values">values</a> : ComplexBall.t vector}
  val <a href="#val-induction">induction</a> : budget -&gt; field_ctx * PermGroup.t * (Perm.t -&gt; ComplexBall.t) -&gt; t
  val <a href="#val-decompose">decompose</a> : t -&gt; (t * int) list
  val <a href="#val-context">context</a> : t -&gt; field_ctx
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-character">character</a> : t -&gt; ComplexBall.t vector
  val <a href="#val-evalat">evalAt</a> : t * Perm.t -&gt; ComplexBall.t
  val <a href="#val-innerproduct">innerProduct</a> : int -&gt; t * t -&gt; ComplexBall.t
  val <a href="#val-isirreducible">isIrreducible</a> : t -&gt; bool
  val <a href="#val-isselfdual">isSelfDual</a> : t -&gt; bool
  val <a href="#val-frobeniusschurindicator">frobeniusSchurIndicator</a> : t -&gt; int
  val <a href="#val-conductorexponent">conductorExponent</a> : t * IntInf.int -&gt; int
  val <a href="#val-swanconductor">swanConductor</a> : t * IntInf.int -&gt; int
  val <a href="#val-conductor">conductor</a> : t -&gt; IntInf.int
  val <a href="#val-complexconjeigenvalues">complexConjEigenvalues</a> : t -&gt; {<a href="#fld-complexconjeigenvalues.dimplus">dimPlus</a> : int, <a href="#fld-complexconjeigenvalues.dimminus">dimMinus</a> : int}
  val <a href="#val-eulerfactor">eulerFactor</a> : int -&gt; t * IntInf.int -&gt; ComplexBall.t PolyCtx.poly
  val <a href="#val-eulerfactorratopt">eulerFactorRatOpt</a> : t * IntInf.int -&gt; RatPoly.t option
  val <a href="#val-dirichletcoeffs">dirichletCoeffs</a> : int -&gt; t * int -&gt; ComplexBall.t vector
  val <a href="#val-rootnumber">rootNumber</a> : int -&gt; t -&gt; ComplexBall.t
  val <a href="#val-lseriesdata">lSeriesData</a> : t -&gt; lseries_data
  val <a href="#val-tolseriesspec">toLSeriesSpec</a> : int -&gt; t -&gt; LSeries.spec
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

Explicit resource budget matching [`GroupBudget.t`](../../group/sig/GROUP_BUDGET.md#type-t) and [`GaloisFk.budget`](../sig/GALOIS_FK.md#type-budget).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-field_ctx"></a>`field_ctx`

```sml
type field_ctx
```

Immutable Galois field context carrying `Gal(f / Q)`, character table, and local ramification data.

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable Artin representation (genuine or virtual) attached to a [`field_ctx`](#type-field_ctx).

### <a name="type-ram_data"></a>`ram_data`

```sml
type ram_data = {
  prime : IntInf.int,
  decompOrder : int,
  inertiaOrder : int,
  wildInertiaOrder : int,
  ramSteps : (int * Perm.t list) list,
  frobLift : Perm.t
}
```

Local ramification filtration and Frobenius lift at a prime `p` embedded in `Gal(f / Q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ram_data.prime"></a>`prime` | `IntInf.int` | Rational prime `p`. |
| <a name="fld-ram_data.decomporder"></a>`decompOrder` | `int` | Decomposition group order `\|D_p\| = e * f`. |
| <a name="fld-ram_data.inertiaorder"></a>`inertiaOrder` | `int` | Inertia subgroup order `\|G_0\| = e`. |
| <a name="fld-ram_data.wildinertiaorder"></a>`wildInertiaOrder` | `int` | Wild inertia subgroup order `\|G_1\|`. |
| <a name="fld-ram_data.ramsteps"></a>`ramSteps` | `(int * Perm.t list) list` | Lower ramification chain `[(i, G_i)]` for `i >= 0` down to trivial group. |
| <a name="fld-ram_data.froblift"></a>`frobLift` | `Perm.t` | Frobenius lift `phi_p in D_p` inducing `x \|-> x^p` on residue field. |

### <a name="type-lseries_data"></a>`lseries_data`

```sml
type lseries_data = {
  conductor : IntInf.int,
  gammaShifts : int list,
  eulerFactorAtPrime : int -> IntInf.int -> ComplexBall.t PolyCtx.poly,
  degree : int,
  isSelfDual : bool
}
```

Bridge record exporting all analytic `L`\-series invariants directly to [`LSeries`](../../realinf/str/LSeries.md) and `LFun`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lseries_data.conductor"></a>`conductor` | `IntInf.int` | Exact Artin conductor `N(rho)`. |
| <a name="fld-lseries_data.gammashifts"></a>`gammaShifts` | `int list` | Gamma shifts `[0, ..., 0, 1, ..., 1]` (`dimPlus` zeros, `dimMinus` ones). |
| <a name="fld-lseries_data.eulerfactoratprime"></a>`eulerFactorAtPrime` | `int -> IntInf.int -> ComplexBall.t PolyCtx.poly` | `eulerFactorAtPrime prec p` returns `P_p(T)`. |
| <a name="fld-lseries_data.degree"></a>`degree` | `int` | Representation dimension `dim(rho)`. |
| <a name="fld-lseries_data.isselfdual"></a>`isSelfDual` | `bool` | `true` iff character values are real (`rho = rho^*`). |

## Field context initialization and character table inspection

### <a name="val-initfield"></a>`initField`

```sml
val initField : budget -> int -> IntPoly.t -> field_ctx
```

`initField bdg prec poly` initializes an Artin representation context for irreducible `poly in Z[x]` at `prec` bits.

Computes `Gal(poly / Q)` via [`GaloisFk`](../str/GaloisFk.md), exact Dixon-Schneider irreducible characters,
complex conjugation class, Dokchitser Frobenius identification polynomials, and
local ramification filtrations at every prime dividing `disc(poly)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, `Precision`, or `Budget`.

**Equivalents** Magma V2.30 H48 `ArtinRepresentations`.

### <a name="val-fieldpoly"></a>`fieldPoly`

```sml
val fieldPoly : field_ctx -> IntPoly.t
```

`fieldPoly ctx` returns the monic defining polynomial of `ctx`.

### <a name="val-galoisfk"></a>`galoisFk`

```sml
val galoisFk : field_ctx -> GaloisFk.t
```

`galoisFk ctx` returns the underlying [`GaloisFk.t`](../sig/GALOIS_FK.md#type-t) handle of `ctx`.

### <a name="val-galoisgroup"></a>`galoisGroup`

```sml
val galoisGroup : field_ctx -> PermGroup.t
```

`galoisGroup ctx` returns the exact Galois permutation group `Gal(f / Q)`.

### <a name="val-conjclasses"></a>`conjClasses`

```sml
val conjClasses : field_ctx -> PermSubgroups.conj_class list
```

`conjClasses ctx` returns the conjugacy classes `[C_0, ..., C_{r-1}]` of `galoisGroup ctx` (`C_0 = {id}`).

### <a name="val-classindex"></a>`classIndex`

```sml
val classIndex : field_ctx * Perm.t -> int
```

`classIndex (ctx, g)` maps permutation `g in galoisGroup ctx` to its 0-based conjugacy class index.

### <a name="val-irredreps"></a>`irredReps`

```sml
val irredReps : field_ctx -> t list
```

`irredReps ctx` returns all irreducible Artin representations of `ctx` in character-table order.

**Equivalents** Magma V2.30 H48 `ArtinRepresentations`.

### <a name="val-ramifiedprimes"></a>`ramifiedPrimes`

```sml
val ramifiedPrimes : field_ctx -> IntInf.int list
```

`ramifiedPrimes ctx` returns all primes `p` dividing `disc(fieldPoly ctx)` in ascending order.

### <a name="val-ramificationdata"></a>`ramificationData`

```sml
val ramificationData : field_ctx * IntInf.int -> ram_data
```

`ramificationData (ctx, p)` returns the exact local ramification filtration and Frobenius lift at prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-frobeniusclass"></a>`frobeniusClass`

```sml
val frobeniusClass : field_ctx * IntInf.int -> int
```

`frobeniusClass (ctx, p)` returns the 0-based conjugacy class index of `Frob_p` for unramified prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is ramified.

**Equivalents** Magma V2.30 H48 `FrobeniusElement`.

## Representation constructors

### <a name="val-fromgaloischar"></a>`fromGaloisChar`

```sml
val fromGaloisChar : field_ctx * ComplexBall.t vector -> t
```

`fromGaloisChar (ctx, charVals)` builds an Artin representation from class-function values aligned with `conjClasses ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length charVals <> List.length (conjClasses ctx)`.

**Equivalents** Magma V2.30 H48 `ArtinRepresentation`.

### <a name="val-trivial"></a>`trivial`

```sml
val trivial : field_ctx -> t
```

`trivial ctx` returns the 1-dimensional trivial Artin representation on `ctx`.

### <a name="val-fromquadraticfield"></a>`fromQuadraticField`

```sml
val fromQuadraticField : budget -> int -> IntInf.int -> t
```

`fromQuadraticField bdg prec disc` constructs the 1-dimensional quadratic Artin representation for fundamental discriminant `disc`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `disc` is not a non-trivial fundamental quadratic discriminant.

### <a name="val-fromdirichletchar"></a>`fromDirichletChar`

```sml
val fromDirichletChar : budget -> int -> ZnStar.group * ZnStar.dchar -> t
```

`fromDirichletChar bdg prec (znGroup, chi)` constructs the 1-dimensional Artin representation corresponding to Dirichlet character `chi`.

### <a name="val-regularrep"></a>`regularRep`

```sml
val regularRep : field_ctx -> t
```

`regularRep ctx` returns the regular Artin representation `C[G]` of dimension `|G|`.

### <a name="val-permrep"></a>`permRep`

```sml
val permRep : field_ctx -> t
```

`permRep ctx` returns the degree-`n` permutation representation `Ind_{Stab(1)}^G(1)` of `fieldPoly ctx`.

### <a name="val-cosetpermrep"></a>`cosetPermRep`

```sml
val cosetPermRep : field_ctx * PermGroup.t -> t
```

`cosetPermRep (ctx, sub)` returns the permutation representation `Ind_sub^G(1)` on right cosets `sub \ G`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not a subgroup of `galoisGroup ctx`.

## Representation algebra

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (r1, r2)` returns the direct sum `r1 (+) r2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `r1` and `r2` belong to incompatible fields.

**Equivalents** Magma V2.30 H48 `DirectSum`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : t * t -> t
```

`tensorProduct (r1, r2)` returns the tensor product `r1 (x) r2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `r1` and `r2` belong to incompatible fields.

**Equivalents** Magma V2.30 H48 `TensorProduct`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual r` returns the contragredient (complex-conjugate) representation `r^*`.

**Equivalents** Magma V2.30 H48 `Dual`.

### <a name="val-twist"></a>`twist`

```sml
val twist : t * t -> t
```

`twist (r, chi1d)` returns the twist `r (x) chi1d` by 1-dimensional representation `chi1d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if fields differ or `degree chi1d <> 1`.

### <a name="val-determinant"></a>`determinant`

```sml
val determinant : int -> t -> t
```

`determinant prec r` computes the 1-dimensional determinant representation `det(r)` at `prec` bits.

**Equivalents** Magma V2.30 H48 `Determinant`.

### <a name="val-restriction"></a>`restriction`

```sml
val restriction : budget -> t * PermGroup.t -> {subgroup : PermGroup.t, classes : PermSubgroups.conj_class list, values : ComplexBall.t vector}
```

`restriction bdg (r, sub)` restricts representation `r` to subgroup `sub <= G`, returning class values on `sub`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not a subgroup of `galoisGroup (context r)`.

**Equivalents** Magma V2.30 H48 `Restriction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-restriction.subgroup"></a>`subgroup` | `PermGroup.t` |  |
| <a name="fld-restriction.classes"></a>`classes` | `PermSubgroups.conj_class list` |  |
| <a name="fld-restriction.values"></a>`values` | `ComplexBall.t vector` |  |

### <a name="val-induction"></a>`induction`

```sml
val induction : budget -> field_ctx * PermGroup.t * (Perm.t -> ComplexBall.t) -> t
```

`induction bdg (ctx, sub, subChar)` induces a class function `subChar : Perm.t -> ComplexBall.t` on `sub <= G` up to `G`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not a subgroup of `galoisGroup ctx`.

**Equivalents** Magma V2.30 H48 `Induction`.

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : t -> (t * int) list
```

`decompose r` decomposes `r` into irreducible constituents `[(irredRep, multiplicity)]` with nonzero multiplicities.

**Equivalents** Magma V2.30 H48 `Decompose`.

## Inspection, conductors, Euler factors, Gamma factors, root numbers, and L-series

### <a name="val-context"></a>`context`

```sml
val context : t -> field_ctx
```

`context r` returns the underlying [`field_ctx`](#type-field_ctx) of `r`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree r` returns the dimension `dim(r) = chi(1)`.

**Equivalents** Magma V2.30 H48 `Degree`.

### <a name="val-character"></a>`character`

```sml
val character : t -> ComplexBall.t vector
```

`character r` returns the character values of `r` aligned with `conjClasses (context r)`.

**Equivalents** Magma V2.30 H48 `Character`.

### <a name="val-evalat"></a>`evalAt`

```sml
val evalAt : t * Perm.t -> ComplexBall.t
```

`evalAt (r, g)` evaluates the character of `r` at permutation `g in galoisGroup (context r)`.

### <a name="val-innerproduct"></a>`innerProduct`

```sml
val innerProduct : int -> t * t -> ComplexBall.t
```

`innerProduct prec (r1, r2)` computes the character inner product `<chi_1, chi_2>_G` at `prec` bits.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible : t -> bool
```

`isIrreducible r` returns `true` iff `r` is a genuine irreducible Artin representation (`<r, r> = 1`).

### <a name="val-isselfdual"></a>`isSelfDual`

```sml
val isSelfDual : t -> bool
```

`isSelfDual r` returns `true` iff all character values of `r` are real (`chi = chi^*`).

### <a name="val-frobeniusschurindicator"></a>`frobeniusSchurIndicator`

```sml
val frobeniusSchurIndicator : t -> int
```

`frobeniusSchurIndicator r` returns the Frobenius-Schur indicator `nu_2(r)` in `{~1, 0, 1}` for irreducible `r` (or sum over constituents).

**Equivalents** Magma V2.30 H48 `Indicator`.

### <a name="val-conductorexponent"></a>`conductorExponent`

```sml
val conductorExponent : t * IntInf.int -> int
```

`conductorExponent (r, p)` returns the exact local Artin conductor exponent `f_p(r)` at prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 H48 `Conductor`.

### <a name="val-swanconductor"></a>`swanConductor`

```sml
val swanConductor : t * IntInf.int -> int
```

`swanConductor (r, p)` returns the exact local Swan (wild) conductor exponent `sw_p(r)` at prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : t -> IntInf.int
```

`conductor r` returns the exact global Artin conductor `N(r) = prod_p p^{f_p(r)}`.

**Equivalents** Magma V2.30 H48 `Conductor`; PARI/GP `lfunconductor`.

### <a name="val-complexconjeigenvalues"></a>`complexConjEigenvalues`

```sml
val complexConjEigenvalues : t -> {dimPlus : int, dimMinus : int}
```

`complexConjEigenvalues r` returns `(dimPlus, dimMinus)` counting `+1` and `-1` eigenvalues of complex conjugation.

**Equivalents** Magma V2.30 H48 `GammaFactors`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexconjeigenvalues.dimplus"></a>`dimPlus` | `int` |  |
| <a name="fld-complexconjeigenvalues.dimminus"></a>`dimMinus` | `int` |  |

### <a name="val-eulerfactor"></a>`eulerFactor`

```sml
val eulerFactor : int -> t * IntInf.int -> ComplexBall.t PolyCtx.poly
```

`eulerFactor prec (r, p)` computes the exact local Euler polynomial `P_p(T) = det(1 - T * rho(Frob_p) | V^{I_p})` at any prime `p` (unramified or ramified).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or `Precision` if `prec < 1`.

**Equivalents** Magma V2.30 H48 `EulerFactor`; PARI/GP `lfunartin`.

### <a name="val-eulerfactorratopt"></a>`eulerFactorRatOpt`

```sml
val eulerFactorRatOpt : t * IntInf.int -> RatPoly.t option
```

`eulerFactorRatOpt (r, p)` returns `SOME P_p(T)` as an exact [`RatPoly.t`](../../poly/sig/RAT_POLY.md#type-t) when all coefficients of `P_p(T)` are rational, else `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-dirichletcoeffs"></a>`dirichletCoeffs`

```sml
val dirichletCoeffs : int -> t * int -> ComplexBall.t vector
```

`dirichletCoeffs prec (r, maxN)` computes the first `maxN` Dirichlet series coefficients `[a_1, ..., a_maxN]` of `L(r, s)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxN < 0` or `Precision` if `prec < 1`.

### <a name="val-rootnumber"></a>`rootNumber`

```sml
val rootNumber : int -> t -> ComplexBall.t
```

`rootNumber prec r` computes the global Artin root number `W(r)` (`|W(r)| = 1`) at `prec` bits.

Uses exact Frohlich-Queyrut sign `+1` for orthogonal representations, exact Dirichlet Gauss sums
for 1-dimensional characters, and Dokchitser functional-equation recovery ([`LSeries.rootRes`](../../realinf/sig/L_SERIES.md#val-rootres))
for symplectic and general non-real higher-dimensional representations.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 1`.

**Equivalents** Magma V2.30 H48 `RootNumber`; PARI/GP `lfunrootres`.

### <a name="val-lseriesdata"></a>`lSeriesData`

```sml
val lSeriesData : t -> lseries_data
```

`lSeriesData r` exports `{conductor, gammaShifts, eulerFactorAtPrime, degree, isSelfDual}` for direct `LFun` / [`LSeries`](../../realinf/str/LSeries.md) bridging.

**Equivalents** Magma V2.30 H48 [`LSeries`](../../realinf/str/LSeries.md).

### <a name="val-tolseriesspec"></a>`toLSeriesSpec`

```sml
val toLSeriesSpec : int -> t -> LSeries.spec
```

`toLSeriesSpec prec r` constructs a ready-to-evaluate [`LSeries.spec`](../../realinf/sig/L_SERIES.md#type-spec) for `L(r, s)`.

**Equivalents** Magma V2.30 H48 [`LSeries`](../../realinf/str/LSeries.md); PARI/GP `lfunartin`.

---

<sub>Generated by runedoc from lib/math/nf/artin\_rep\_sig.sml; do not edit.</sub>
