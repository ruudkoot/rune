# signature MAGMA_ALG_LIE

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_LIE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_alg\_lie\_sig.sml](../../../../../lib/compat/magma/lie/magma_alg_lie_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_LIE
structure MagmaAlgLie :> MAGMA_ALG_LIE where type root_dtm = RootDatum.t and type 'k alg = 'k LieAlg.t and type 'k ideal = 'k LieAlg.ideal and type cartan_type_kind = LieAlg.cartan_type_kind and type 'k fp_lie = 'k LieAlg.fp_lie and type 'k fp_truncation = 'k LieAlg.fp_truncation and type 'k chevalley_basis = 'k LieStruct.chevalley_basis and type 'k nilpotent_orbit = 'k LieStruct.nilpotent_orbit and type 'k uea = 'k Uea.t and type 'k uea_elt = 'k Uea.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgLie`](../str/MagmaAlgLie.md) | Typed Magma V2.30 Lie algebra and universal enveloping algebra facade (`H110`: [`MagmaAlgLie`](../str/MagmaAlgLie.md)), dispatching directly to `LieAlg`, `LieStruct`, `Uea`, and `Cartan`. | [lib/compat/magma/lie/magma\_alg\_lie.sml](../../../../../lib/compat/magma/lie/magma_alg_lie.sml) |

Typed Magma V2.30 Lie algebra and universal enveloping algebra facade
(`H110`: [`MagmaAlgLie`](../str/MagmaAlgLie.md)), wrapping [`LIE_ALG`](../../../math/lie/sig/LIE_ALG.md), [`LIE_STRUCT`](../../../math/lie/sig/LIE_STRUCT.md), and [`UEA`](../../../math/lie/sig/UEA.md).

**Equivalents** Magma V2.30 `H110` (`Lie Algebras`), [`LieAlgebra`](#val-liealgebra),
[`MatrixLieAlgebra`](#val-matrixliealgebra), [`SimpleLieAlgebra`](#val-simpleliealgebra), [`AbelianLieAlgebra`](#val-abelianliealgebra),
`WittLieAlgebra`, `FPLieAlgebra`, [`IsLieAlgebra`](#val-isliealgebra), [`DerivedSeries`](#val-derivedseries),
[`LowerCentralSeries`](#val-lowercentralseries), [`UpperCentralSeries`](#val-uppercentralseries), [`SolvableRadical`](#val-solvableradical), [`Nilradical`](#val-nilradical),
[`KillingMatrix`](#val-killingmatrix), [`IsSemisimple`](#val-issemisimple), [`IsReductive`](#val-isreductive), [`IsSolvable`](#val-issolvable), [`IsNilpotent`](#val-isnilpotent),
[`CartanSubalgebra`](#val-cartansubalgebra), [`RootSpaceDecomposition`](#val-rootspacedecomposition), [`ChevalleyBasis`](#val-chevalleybasis),
[`LeviDecomposition`](#val-levidecomposition), [`SemisimpleType`](#val-semisimpletype), [`ReductiveType`](#val-reductivetype), [`NilpotentOrbits`](#val-nilpotentorbits),
[`UniversalEnvelopingAlgebra`](#val-universalenvelopingalgebra), [`CasimirElement`](#val-casimirelement).

## Contents

[Types](#types) &middot;
[Construction and basic operations](#construction-and-basic-operations) &middot;
[de Graaf structure theory, nilpotent orbits, and UEA](#de-graaf-structure-theory-nilpotent-orbits-and-uea)

## Interface

<pre>
signature MAGMA_ALG_LIE =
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
  type 'k <a href="#type-alg">alg</a>
  type 'k <a href="#type-ideal">ideal</a>
  type <a href="#type-cartan_type_kind">cartan_type_kind</a>
  type 'k <a href="#type-fp_lie">fp_lie</a>
  type 'k <a href="#type-fp_truncation">fp_truncation</a>
  type 'k <a href="#type-chevalley_basis">chevalley_basis</a>
  type 'k <a href="#type-nilpotent_orbit">nilpotent_orbit</a>
  type 'k <a href="#type-uea">uea</a>
  type 'k <a href="#type-uea_elt">uea_elt</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-liealgebra">LieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k alg
  val <a href="#val-liealgebrafromrootdatum">LieAlgebraFromRootDatum</a> : budget -&gt; 'k RingCtx.field_ctx * root_dtm -&gt; 'k alg
  val <a href="#val-matrixliealgebra">MatrixLieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -&gt; 'k alg
  val <a href="#val-simpleliealgebra">SimpleLieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * string -&gt; 'k alg
  val <a href="#val-generallinearliealgebra">GeneralLinearLieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k alg
  val <a href="#val-speciallinearliealgebra">SpecialLinearLieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k alg
  val <a href="#val-orthogonalliealgebra">OrthogonalLieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k alg
  val <a href="#val-symplecticliealgebra">SymplecticLieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k alg
  val <a href="#val-abelianliealgebra">AbelianLieAlgebra</a> : 'k RingCtx.field_ctx * int -&gt; 'k alg
  val <a href="#val-cartantypeliealgebra">CartanTypeLieAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * cartan_type_kind * int vector -&gt; 'k alg
  val <a href="#val-freeliealgebra">FreeLieAlgebra</a> : 'k RingCtx.field_ctx * string vector -&gt; 'k fp_lie
  val <a href="#val-truncatefplie">TruncateFPLie</a> : budget -&gt; 'k fp_lie * int -&gt; ('k fp_truncation, 'k fp_truncation) MathError.decision
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-bracket">Bracket</a> : 'k alg * 'k vector * 'k vector -&gt; 'k vector
  val <a href="#val-subalgebra">Subalgebra</a> : budget -&gt; 'k alg * 'k vector list -&gt; 'k alg * ('k vector, 'k vector) MathMap.hom
  val <a href="#val-ideal">Ideal</a> : budget -&gt; 'k alg * 'k vector list -&gt; 'k ideal
  val <a href="#val-quotient">Quotient</a> : 'k alg * 'k ideal -&gt; 'k alg * ('k vector, 'k vector) MathMap.hom
  val <a href="#val-isliealgebra">IsLieAlgebra</a> : 'k RingCtx.field_ctx * 'k vector vector vector -&gt; bool
  val <a href="#val-derivedseries">DerivedSeries</a> : 'k alg -&gt; 'k VecSpace.t list
  val <a href="#val-lowercentralseries">LowerCentralSeries</a> : 'k alg -&gt; 'k VecSpace.t list
  val <a href="#val-uppercentralseries">UpperCentralSeries</a> : 'k alg -&gt; 'k VecSpace.t list
  val <a href="#val-solvableradical">SolvableRadical</a> : 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-nilradical">Nilradical</a> : 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-killingmatrix">KillingMatrix</a> : 'k alg -&gt; 'k MatCtx.mat
  val <a href="#val-issemisimple">IsSemisimple</a> : 'k alg -&gt; bool
  val <a href="#val-isreductive">IsReductive</a> : 'k alg -&gt; bool
  val <a href="#val-issolvable">IsSolvable</a> : 'k alg -&gt; bool
  val <a href="#val-isnilpotent">IsNilpotent</a> : 'k alg -&gt; bool
  val <a href="#val-cartansubalgebra">CartanSubalgebra</a> : budget -&gt; Random.gen * 'k alg -&gt; 'k VecSpace.t * Random.gen
  val <a href="#val-rootspacedecomposition">RootSpaceDecomposition</a> : budget -&gt; 'k alg * 'k VecSpace.t -&gt; 'k vector list * 'k vector list list
  val <a href="#val-chevalleybasis">ChevalleyBasis</a> : budget -&gt; 'k alg * 'k VecSpace.t -&gt; 'k chevalley_basis
  val <a href="#val-levidecomposition">LeviDecomposition</a> : budget -&gt; 'k alg -&gt; 'k alg * 'k alg
  val <a href="#val-semisimpletype">SemisimpleType</a> : budget -&gt; 'k alg -&gt; string
  val <a href="#val-reductivetype">ReductiveType</a> : budget -&gt; 'k alg -&gt; string * int
  val <a href="#val-nilpotentorbits">NilpotentOrbits</a> : budget -&gt; 'k alg -&gt; 'k nilpotent_orbit list
  val <a href="#val-universalenvelopingalgebra">UniversalEnvelopingAlgebra</a> : budget -&gt; 'k alg -&gt; 'k uea
  val <a href="#val-casimirelement">CasimirElement</a> : budget -&gt; 'k uea -&gt; 'k uea_elt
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

### <a name="type-alg"></a>`alg`

```sml
type 'k alg
```

Lie algebra handle ([`LIE_ALG.t`](../../../math/lie/sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-ideal"></a>`ideal`

```sml
type 'k ideal
```

Lie ideal handle ([`LIE_ALG.ideal`](../../../math/lie/sig/LIE_ALG.md#val-ideal), refined via `where type`).

### <a name="type-cartan_type_kind"></a>`cartan_type_kind`

```sml
type cartan_type_kind
```

Cartan-type modular family handle ([`LIE_ALG.cartan_type_kind`](../../../math/lie/sig/LIE_ALG.md#type-cartan_type_kind), refined via `where type`).

### <a name="type-fp_lie"></a>`fp_lie`

```sml
type 'k fp_lie
```

Finitely presented Lie algebra handle ([`LIE_ALG.fp_lie`](../../../math/lie/sig/LIE_ALG.md#type-fp_lie), refined via `where type`).

### <a name="type-fp_truncation"></a>`fp_truncation`

```sml
type 'k fp_truncation
```

Degree-bounded FP Lie truncation handle ([`LIE_ALG.fp_truncation`](../../../math/lie/sig/LIE_ALG.md#type-fp_truncation), refined via `where type`).

### <a name="type-chevalley_basis"></a>`chevalley_basis`

```sml
type 'k chevalley_basis
```

Chevalley basis handle ([`LIE_STRUCT.chevalley_basis`](../../../math/lie/sig/LIE_STRUCT.md#type-chevalley_basis), refined via `where type`).

### <a name="type-nilpotent_orbit"></a>`nilpotent_orbit`

```sml
type 'k nilpotent_orbit
```

Nilpotent orbit descriptor handle ([`LIE_STRUCT.nilpotent_orbit`](../../../math/lie/sig/LIE_STRUCT.md#type-nilpotent_orbit), refined via `where type`).

### <a name="type-uea"></a>`uea`

```sml
type 'k uea
```

Universal enveloping algebra handle ([`UEA.t`](../../../math/lie/sig/UEA.md#type-t), refined via `where type`).

### <a name="type-uea_elt"></a>`uea_elt`

```sml
type 'k uea_elt
```

Universal enveloping algebra element handle ([`UEA.elt`](../../../math/lie/sig/UEA.md#type-elt), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction and basic operations

### <a name="val-liealgebra"></a>`LieAlgebra`

```sml
val LieAlgebra : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k alg
```

`LieAlgebra bdg (ctx, table)` builds a structure-constant Lie algebra over `ctx`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 [`LieAlgebra`](#val-liealgebra).

### <a name="val-liealgebrafromrootdatum"></a>`LieAlgebraFromRootDatum`

```sml
val LieAlgebraFromRootDatum : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k alg
```

`LieAlgebraFromRootDatum bdg (ctx, rd)` builds the split Chevalley Lie algebra of `rd` over `ctx`.

### <a name="val-matrixliealgebra"></a>`MatrixLieAlgebra`

```sml
val MatrixLieAlgebra : budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k alg
```

`MatrixLieAlgebra bdg (ctx, deg, mats)` builds the Lie subalgebra of `gl_deg(K)` generated by `mats`.

### <a name="val-simpleliealgebra"></a>`SimpleLieAlgebra`

```sml
val SimpleLieAlgebra : budget -> 'k RingCtx.field_ctx * string -> 'k alg
```

`SimpleLieAlgebra bdg (ctx, name)` builds the split simple Chevalley Lie algebra `name` over `ctx`.

### <a name="val-generallinearliealgebra"></a>`GeneralLinearLieAlgebra`

```sml
val GeneralLinearLieAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k alg
```

`GeneralLinearLieAlgebra bdg (ctx, n)` builds `gl_n(K)`.

### <a name="val-speciallinearliealgebra"></a>`SpecialLinearLieAlgebra`

```sml
val SpecialLinearLieAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k alg
```

`SpecialLinearLieAlgebra bdg (ctx, n)` builds `sl_n(K)`.

### <a name="val-orthogonalliealgebra"></a>`OrthogonalLieAlgebra`

```sml
val OrthogonalLieAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k alg
```

`OrthogonalLieAlgebra bdg (ctx, n)` builds `so_n(K)`.

### <a name="val-symplecticliealgebra"></a>`SymplecticLieAlgebra`

```sml
val SymplecticLieAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k alg
```

`SymplecticLieAlgebra bdg (ctx, twoN)` builds `sp_{2n}(K)`.

### <a name="val-abelianliealgebra"></a>`AbelianLieAlgebra`

```sml
val AbelianLieAlgebra : 'k RingCtx.field_ctx * int -> 'k alg
```

`AbelianLieAlgebra (ctx, d)` builds the `d`\-dimensional abelian Lie algebra.

### <a name="val-cartantypeliealgebra"></a>`CartanTypeLieAlgebra`

```sml
val CartanTypeLieAlgebra : budget -> 'k RingCtx.field_ctx * cartan_type_kind * int vector -> 'k alg
```

`CartanTypeLieAlgebra bdg (ctx, kind, heights)` builds a modular Cartan-type Lie algebra in char `p > 0`.

### <a name="val-freeliealgebra"></a>`FreeLieAlgebra`

```sml
val FreeLieAlgebra : 'k RingCtx.field_ctx * string vector -> 'k fp_lie
```

`FreeLieAlgebra (ctx, vars)` builds the free Lie algebra on `vars`.

### <a name="val-truncatefplie"></a>`TruncateFPLie`

```sml
val TruncateFPLie : budget -> 'k fp_lie * int -> ('k fp_truncation, 'k fp_truncation) MathError.decision
```

`TruncateFPLie bdg (fp, maxDeg)` computes the Hall/Shirshov basis truncation of `fp` up to `maxDeg`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension l` returns `dim l`.

### <a name="val-bracket"></a>`Bracket`

```sml
val Bracket : 'k alg * 'k vector * 'k vector -> 'k vector
```

`Bracket (l, x, y)` computes `[x, y]` in `l`.

### <a name="val-subalgebra"></a>`Subalgebra`

```sml
val Subalgebra : budget -> 'k alg * 'k vector list -> 'k alg * ('k vector, 'k vector) MathMap.hom
```

`Subalgebra bdg (l, gens)` returns `(subalg, inclusion)` for `<gens>`.

### <a name="val-ideal"></a>`Ideal`

```sml
val Ideal : budget -> 'k alg * 'k vector list -> 'k ideal
```

`Ideal bdg (l, gens)` returns the Lie ideal generated by `gens`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : 'k alg * 'k ideal -> 'k alg * ('k vector, 'k vector) MathMap.hom
```

`Quotient (l, id)` returns `(quot, projection)` for `l / id`.

## de Graaf structure theory, nilpotent orbits, and UEA

### <a name="val-isliealgebra"></a>`IsLieAlgebra`

```sml
val IsLieAlgebra : 'k RingCtx.field_ctx * 'k vector vector vector -> bool
```

`IsLieAlgebra (ctx, table)` checks skew-symmetry and the Jacobi identity on structure constants.

### <a name="val-derivedseries"></a>`DerivedSeries`

```sml
val DerivedSeries : 'k alg -> 'k VecSpace.t list
```

`DerivedSeries l` returns the derived series of `l`.

### <a name="val-lowercentralseries"></a>`LowerCentralSeries`

```sml
val LowerCentralSeries : 'k alg -> 'k VecSpace.t list
```

`LowerCentralSeries l` returns the lower central series of `l`.

### <a name="val-uppercentralseries"></a>`UpperCentralSeries`

```sml
val UpperCentralSeries : 'k alg -> 'k VecSpace.t list
```

`UpperCentralSeries l` returns the upper central series of `l`.

### <a name="val-solvableradical"></a>`SolvableRadical`

```sml
val SolvableRadical : 'k alg -> 'k VecSpace.t
```

`SolvableRadical l` returns `Rad(l)`.

### <a name="val-nilradical"></a>`Nilradical`

```sml
val Nilradical : 'k alg -> 'k VecSpace.t
```

`Nilradical l` returns `Nil(l)`.

### <a name="val-killingmatrix"></a>`KillingMatrix`

```sml
val KillingMatrix : 'k alg -> 'k MatCtx.mat
```

`KillingMatrix l` returns the Killing form Gram matrix of `l`.

### <a name="val-issemisimple"></a>`IsSemisimple`

```sml
val IsSemisimple : 'k alg -> bool
```

`IsSemisimple l` tests whether `l` is semisimple.

### <a name="val-isreductive"></a>`IsReductive`

```sml
val IsReductive : 'k alg -> bool
```

`IsReductive l` tests whether `l` is reductive.

### <a name="val-issolvable"></a>`IsSolvable`

```sml
val IsSolvable : 'k alg -> bool
```

`IsSolvable l` tests whether `l` is solvable.

### <a name="val-isnilpotent"></a>`IsNilpotent`

```sml
val IsNilpotent : 'k alg -> bool
```

`IsNilpotent l` tests whether `l` is nilpotent.

### <a name="val-cartansubalgebra"></a>`CartanSubalgebra`

```sml
val CartanSubalgebra : budget -> Random.gen * 'k alg -> 'k VecSpace.t * Random.gen
```

`CartanSubalgebra bdg (rng, l)` returns `(cartanSpace, rng')` for `l`.

### <a name="val-rootspacedecomposition"></a>`RootSpaceDecomposition`

```sml
val RootSpaceDecomposition : budget -> 'k alg * 'k VecSpace.t -> 'k vector list * 'k vector list list
```

`RootSpaceDecomposition bdg (l, h)` returns `(roots, rootBases)` relative to split Cartan `h`.

### <a name="val-chevalleybasis"></a>`ChevalleyBasis`

```sml
val ChevalleyBasis : budget -> 'k alg * 'k VecSpace.t -> 'k chevalley_basis
```

`ChevalleyBasis bdg (l, h)` computes a canonical Chevalley basis relative to split Cartan `h`.

### <a name="val-levidecomposition"></a>`LeviDecomposition`

```sml
val LeviDecomposition : budget -> 'k alg -> 'k alg * 'k alg
```

`LeviDecomposition bdg l` returns `(leviSubalg, radicalSubalg)` for `l`.

### <a name="val-semisimpletype"></a>`SemisimpleType`

```sml
val SemisimpleType : budget -> 'k alg -> string
```

`SemisimpleType bdg l` returns the canonical Cartan name string of split semisimple `l`.

### <a name="val-reductivetype"></a>`ReductiveType`

```sml
val ReductiveType : budget -> 'k alg -> string * int
```

`ReductiveType bdg l` returns `(semisimpleName, toralDim)` for reductive `l`.

### <a name="val-nilpotentorbits"></a>`NilpotentOrbits`

```sml
val NilpotentOrbits : budget -> 'k alg -> 'k nilpotent_orbit list
```

`NilpotentOrbits bdg l` returns the Bala-Carter / Dynkin-Kostant nilpotent orbits of split char-0 semisimple `l`.

### <a name="val-universalenvelopingalgebra"></a>`UniversalEnvelopingAlgebra`

```sml
val UniversalEnvelopingAlgebra : budget -> 'k alg -> 'k uea
```

`UniversalEnvelopingAlgebra bdg l` builds the PBW universal enveloping algebra `U(l)`.

### <a name="val-casimirelement"></a>`CasimirElement`

```sml
val CasimirElement : budget -> 'k uea -> 'k uea_elt
```

`CasimirElement bdg u` computes the quadratic Casimir element in `U(g)`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_alg\_lie\_sig.sml; do not edit.</sub>
