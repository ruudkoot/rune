# signature MAGMA_ART_REP

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ART_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_art\_rep\_sig.sml](../../../../../lib/compat/magma/fields/magma_art_rep_sig.sml) |

## Synopsis

```sml
signature MAGMA_ART_REP
structure MagmaArtRep :> MAGMA_ART_REP where type field_ctx = ArtinRep.field_ctx and type rep = ArtinRep.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaArtRep`](../str/MagmaArtRep.md) | Magma V2.30 typed compatibility facades for Artin Representations (`H48`) and Modules over Dedekind Domains (`H61`). | [lib/compat/magma/fields/magma\_art\_rep.sml](../../../../../lib/compat/magma/fields/magma_art_rep.sml) |

Magma V2.30 Artin Representations compatibility facade (`H48`).

**Equivalents** Magma V2.30 H48 [`ArtinRepresentations`](#val-artinrepresentations), `ArtinRepresentation`,
[`Degree`](#val-degree), [`Character`](#val-character), [`Conductor`](#val-conductor), [`EulerFactor`](#val-eulerfactor), [`FrobeniusElement`](#val-frobeniuselement),
[`DirectSum`](#val-directsum), [`TensorProduct`](#val-tensorproduct), [`Dual`](#val-dual), [`Determinant`](#val-determinant), [`Induction`](#val-induction),
[`Restriction`](#val-restriction), [`Decompose`](#val-decompose), [`GammaFactors`](#val-gammafactors), [`RootNumber`](#val-rootnumber), [`Indicator`](#val-indicator),
[`LSeries`](#val-lseries).

## Interface

<pre>
signature MAGMA_ART_REP =
sig
  type <a href="#type-budget">budget</a> = ArtinRep.budget
  type <a href="#type-field_ctx">field_ctx</a>
  type <a href="#type-rep">rep</a>
  type <a href="#type-ram_data">ram_data</a> = ArtinRep.ram_data
  type <a href="#type-lseries_data">lseries_data</a> = ArtinRep.lseries_data
  val <a href="#val-artinrepresentations">ArtinRepresentations</a> : budget -&gt; int -&gt; IntPoly.t -&gt; field_ctx * rep list
  val <a href="#val-fromgaloischar">FromGaloisChar</a> : field_ctx * ComplexBall.t vector -&gt; rep
  val <a href="#val-trivialrepresentation">TrivialRepresentation</a> : field_ctx -&gt; rep
  val <a href="#val-quadraticrepresentation">QuadraticRepresentation</a> : budget -&gt; int -&gt; IntInf.int -&gt; rep
  val <a href="#val-dirichletrepresentation">DirichletRepresentation</a> : budget -&gt; int -&gt; ZnStar.group * ZnStar.dchar -&gt; rep
  val <a href="#val-regularrepresentation">RegularRepresentation</a> : field_ctx -&gt; rep
  val <a href="#val-permutationrepresentation">PermutationRepresentation</a> : field_ctx -&gt; rep
  val <a href="#val-degree">Degree</a> : rep -&gt; int
  val <a href="#val-character">Character</a> : rep -&gt; ComplexBall.t vector
  val <a href="#val-conductor">Conductor</a> : rep -&gt; IntInf.int
  val <a href="#val-conductorexponent">ConductorExponent</a> : rep * IntInf.int -&gt; int
  val <a href="#val-swanconductor">SwanConductor</a> : rep * IntInf.int -&gt; int
  val <a href="#val-directsum">DirectSum</a> : rep * rep -&gt; rep
  val <a href="#val-tensorproduct">TensorProduct</a> : rep * rep -&gt; rep
  val <a href="#val-dual">Dual</a> : rep -&gt; rep
  val <a href="#val-twist">Twist</a> : rep * rep -&gt; rep
  val <a href="#val-determinant">Determinant</a> : int -&gt; rep -&gt; rep
  val <a href="#val-induction">Induction</a> : budget -&gt; field_ctx * PermGroup.t * (Perm.t -&gt; ComplexBall.t) -&gt; rep
  val <a href="#val-restriction">Restriction</a> : budget -&gt; rep * PermGroup.t -&gt; {<a href="#fld-restriction.subgroup">subgroup</a> : PermGroup.t, <a href="#fld-restriction.classes">classes</a> : PermSubgroups.conj_class list, <a href="#fld-restriction.values">values</a> : ComplexBall.t vector}
  val <a href="#val-decompose">Decompose</a> : rep -&gt; (rep * int) list
  val <a href="#val-frobeniuselement">FrobeniusElement</a> : field_ctx * IntInf.int -&gt; int
  val <a href="#val-ramificationdata">RamificationData</a> : field_ctx * IntInf.int -&gt; ram_data
  val <a href="#val-eulerfactor">EulerFactor</a> : int -&gt; rep * IntInf.int -&gt; ComplexBall.t PolyCtx.poly
  val <a href="#val-eulerfactorrational">EulerFactorRational</a> : rep * IntInf.int -&gt; RatPoly.t option
  val <a href="#val-gammafactors">GammaFactors</a> : rep -&gt; {<a href="#fld-gammafactors.dimplus">dimPlus</a> : int, <a href="#fld-gammafactors.dimminus">dimMinus</a> : int}
  val <a href="#val-rootnumber">RootNumber</a> : int -&gt; rep -&gt; ComplexBall.t
  val <a href="#val-indicator">Indicator</a> : rep -&gt; int
  val <a href="#val-isselfdual">IsSelfDual</a> : rep -&gt; bool
  val <a href="#val-lseriesdata">LSeriesData</a> : rep -&gt; lseries_data
  val <a href="#val-lseries">LSeries</a> : int -&gt; rep -&gt; LSeries.spec
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = ArtinRep.budget
```

Resource budget matching [`ArtinRep.budget`](../../../math/nf/sig/ARTIN_REP.md#type-budget).

### <a name="type-field_ctx"></a>`field_ctx`

```sml
type field_ctx
```

Galois field context ([`ArtinRep.field_ctx`](../../../math/nf/sig/ARTIN_REP.md#type-field_ctx)).

### <a name="type-rep"></a>`rep`

```sml
type rep
```

Artin representation handle ([`ArtinRep.t`](../../../math/nf/sig/ARTIN_REP.md#type-t)).

### <a name="type-ram_data"></a>`ram_data`

```sml
type ram_data = ArtinRep.ram_data
```

Local ramification record ([`ArtinRep.ram_data`](../../../math/nf/sig/ARTIN_REP.md#type-ram_data)).

### <a name="type-lseries_data"></a>`lseries_data`

```sml
type lseries_data = ArtinRep.lseries_data
```

L-series bridge record ([`ArtinRep.lseries_data`](../../../math/nf/sig/ARTIN_REP.md#type-lseries_data)).

### <a name="val-artinrepresentations"></a>`ArtinRepresentations`

```sml
val ArtinRepresentations : budget -> int -> IntPoly.t -> field_ctx * rep list
```

`ArtinRepresentations bdg prec poly` initializes `ctx` and returns `(ctx, irredReps)` for `Q[x]/(poly)`.

### <a name="val-fromgaloischar"></a>`FromGaloisChar`

```sml
val FromGaloisChar : field_ctx * ComplexBall.t vector -> rep
```

`FromGaloisChar (ctx, vals)` constructs a representation from class-function values on `ctx`.

### <a name="val-trivialrepresentation"></a>`TrivialRepresentation`

```sml
val TrivialRepresentation : field_ctx -> rep
```

`TrivialRepresentation ctx` returns the 1-dimensional trivial representation on `ctx`.

### <a name="val-quadraticrepresentation"></a>`QuadraticRepresentation`

```sml
val QuadraticRepresentation : budget -> int -> IntInf.int -> rep
```

`QuadraticRepresentation bdg prec disc` builds the quadratic Artin representation of fundamental discriminant `disc`.

### <a name="val-dirichletrepresentation"></a>`DirichletRepresentation`

```sml
val DirichletRepresentation : budget -> int -> ZnStar.group * ZnStar.dchar -> rep
```

`DirichletRepresentation bdg prec (g, chi)` builds the 1-dimensional Artin representation of Dirichlet character `chi`.

### <a name="val-regularrepresentation"></a>`RegularRepresentation`

```sml
val RegularRepresentation : field_ctx -> rep
```

`RegularRepresentation ctx` returns the regular representation `C[G]`.

### <a name="val-permutationrepresentation"></a>`PermutationRepresentation`

```sml
val PermutationRepresentation : field_ctx -> rep
```

`PermutationRepresentation ctx` returns the degree-`n` permutation representation of `ctx`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : rep -> int
```

`Degree r` returns `dim(r)`.

### <a name="val-character"></a>`Character`

```sml
val Character : rep -> ComplexBall.t vector
```

`Character r` returns the character vector of `r` on conjugacy classes.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : rep -> IntInf.int
```

`Conductor r` returns the exact global Artin conductor `N(r)`.

### <a name="val-conductorexponent"></a>`ConductorExponent`

```sml
val ConductorExponent : rep * IntInf.int -> int
```

`ConductorExponent (r, p)` returns the local Artin conductor exponent `f_p(r)`.

### <a name="val-swanconductor"></a>`SwanConductor`

```sml
val SwanConductor : rep * IntInf.int -> int
```

`SwanConductor (r, p)` returns the local Swan conductor exponent `sw_p(r)`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : rep * rep -> rep
```

`DirectSum (r1, r2)` returns `r1 (+) r2`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : rep * rep -> rep
```

`TensorProduct (r1, r2)` returns `r1 (x) r2`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : rep -> rep
```

`Dual r` returns `r^*`.

### <a name="val-twist"></a>`Twist`

```sml
val Twist : rep * rep -> rep
```

`Twist (r, chi1d)` returns `r (x) chi1d`.

### <a name="val-determinant"></a>`Determinant`

```sml
val Determinant : int -> rep -> rep
```

`Determinant prec r` returns `det(r)`.

### <a name="val-induction"></a>`Induction`

```sml
val Induction : budget -> field_ctx * PermGroup.t * (Perm.t -> ComplexBall.t) -> rep
```

`Induction bdg (ctx, sub, subChar)` induces class function `subChar` on `sub <= G` to `G`.

### <a name="val-restriction"></a>`Restriction`

```sml
val Restriction : budget -> rep * PermGroup.t -> {subgroup : PermGroup.t, classes : PermSubgroups.conj_class list, values : ComplexBall.t vector}
```

`Restriction bdg (r, sub)` restricts `r` to subgroup `sub <= G`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-restriction.subgroup"></a>`subgroup` | `PermGroup.t` |  |
| <a name="fld-restriction.classes"></a>`classes` | `PermSubgroups.conj_class list` |  |
| <a name="fld-restriction.values"></a>`values` | `ComplexBall.t vector` |  |

### <a name="val-decompose"></a>`Decompose`

```sml
val Decompose : rep -> (rep * int) list
```

`Decompose r` decomposes `r` into irreducible constituents with multiplicities.

### <a name="val-frobeniuselement"></a>`FrobeniusElement`

```sml
val FrobeniusElement : field_ctx * IntInf.int -> int
```

`FrobeniusElement (ctx, p)` returns the conjugacy class index of `Frob_p` for unramified `p`.

### <a name="val-ramificationdata"></a>`RamificationData`

```sml
val RamificationData : field_ctx * IntInf.int -> ram_data
```

`RamificationData (ctx, p)` returns the local ramification filtration and Frobenius lift at `p`.

### <a name="val-eulerfactor"></a>`EulerFactor`

```sml
val EulerFactor : int -> rep * IntInf.int -> ComplexBall.t PolyCtx.poly
```

`EulerFactor prec (r, p)` computes `P_p(T)` at any prime `p` (unramified or ramified).

### <a name="val-eulerfactorrational"></a>`EulerFactorRational`

```sml
val EulerFactorRational : rep * IntInf.int -> RatPoly.t option
```

`EulerFactorRational (r, p)` returns `SOME P_p(T)` when rational, else `NONE`.

### <a name="val-gammafactors"></a>`GammaFactors`

```sml
val GammaFactors : rep -> {dimPlus : int, dimMinus : int}
```

`GammaFactors r` returns `{dimPlus, dimMinus}` for complex conjugation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gammafactors.dimplus"></a>`dimPlus` | `int` |  |
| <a name="fld-gammafactors.dimminus"></a>`dimMinus` | `int` |  |

### <a name="val-rootnumber"></a>`RootNumber`

```sml
val RootNumber : int -> rep -> ComplexBall.t
```

`RootNumber prec r` returns the global Artin root number `W(r)`.

### <a name="val-indicator"></a>`Indicator`

```sml
val Indicator : rep -> int
```

`Indicator r` returns the Frobenius-Schur indicator of `r`.

### <a name="val-isselfdual"></a>`IsSelfDual`

```sml
val IsSelfDual : rep -> bool
```

`IsSelfDual r` tests whether `r` has real character values.

### <a name="val-lseriesdata"></a>`LSeriesData`

```sml
val LSeriesData : rep -> lseries_data
```

`LSeriesData r` exports the [`ArtinRep.lseries_data`](../../../math/nf/sig/ARTIN_REP.md#type-lseries_data) bridge record.

### <a name="val-lseries"></a>`LSeries`

```sml
val LSeries : int -> rep -> LSeries.spec
```

`LSeries prec r` builds a ready-to-evaluate [`LSeries.spec`](../../../math/realinf/sig/L_SERIES.md#type-spec) for `L(r, s)`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_art\_rep\_sig.sml; do not edit.</sub>
