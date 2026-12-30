# structure MagmaAlgLie

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgLie**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_LIE`](../sig/MAGMA_ALG_LIE.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_alg\_lie.sml](../../../../../lib/compat/magma/lie/magma_alg_lie.sml) |

## Synopsis

```sml
structure MagmaAlgLie :> MAGMA_ALG_LIE where type root_dtm = RootDatum.t and type 'k alg = 'k LieAlg.t and type 'k ideal = 'k LieAlg.ideal and type cartan_type_kind = LieAlg.cartan_type_kind and type 'k fp_lie = 'k LieAlg.fp_lie and type 'k fp_truncation = 'k LieAlg.fp_truncation and type 'k chevalley_basis = 'k LieStruct.chevalley_basis and type 'k nilpotent_orbit = 'k LieStruct.nilpotent_orbit and type 'k uea = 'k Uea.t and type 'k uea_elt = 'k Uea.elt
```

Typed Magma V2.30 Lie algebra and universal enveloping algebra facade
(`H110`: [`MagmaAlgLie`](MagmaAlgLie.md)), dispatching directly to [`LieAlg`](../../../math/lie/str/LieAlg.md), [`LieStruct`](../../../math/lie/str/LieStruct.md),
[`Uea`](../../../math/lie/str/Uea.md), and [`Cartan`](../../../math/lie/str/Cartan.md).

## Members

What each means is on [`MAGMA_ALG_LIE`](../sig/MAGMA_ALG_LIE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg`](../sig/MAGMA_ALG_LIE.md#type-alg) | `'a LieAlg.t` |
| type | [`budget`](../sig/MAGMA_ALG_LIE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_type_kind`](../sig/MAGMA_ALG_LIE.md#type-cartan_type_kind) | `LieAlg.cartan_type_kind` |
| type | [`chevalley_basis`](../sig/MAGMA_ALG_LIE.md#type-chevalley_basis) | `{cartanVecs : 'a vector vector, negRootVecs : 'a vector vector, posRootVecs : 'a vector vector, rootDatum : RootDatum.t}` |
| type | [`fp_lie`](../sig/MAGMA_ALG_LIE.md#type-fp_lie) | `'a LieAlg.fp_lie` |
| type | [`fp_truncation`](../sig/MAGMA_ALG_LIE.md#type-fp_truncation) | `{basis : LieAlg.hall_tree vector, gradedDims : int vector, lieAlgOpt : 'a LieAlg.t option, maxDegree : int}` |
| type | [`ideal`](../sig/MAGMA_ALG_LIE.md#type-ideal) | `'a LieAlg.ideal` |
| type | [`nilpotent_orbit`](../sig/MAGMA_ALG_LIE.md#type-nilpotent_orbit) | `{balaCarterLabel : string, orbitDim : int, partitionOpt : int list option, triple : {e : 'a vector, f : 'a vector, h : 'a vector}, weightedDynkin : int vector}` |
| type | [`root_dtm`](../sig/MAGMA_ALG_LIE.md#type-root_dtm) | `RootDatum.t` |
| type | [`uea`](../sig/MAGMA_ALG_LIE.md#type-uea) | `'a Uea.t` |
| type | [`uea_elt`](../sig/MAGMA_ALG_LIE.md#type-uea_elt) | `'a Uea.elt` |
| val | [`AbelianLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-abelianliealgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a LieAlg.t` |
| val | [`Bracket`](../sig/MAGMA_ALG_LIE.md#val-bracket) | `'a LieAlg.t * 'a vector * 'a vector -> 'a vector` |
| val | [`CartanSubalgebra`](../sig/MAGMA_ALG_LIE.md#val-cartansubalgebra) | `budget -> Random.gen * 'a LieAlg.t -> 'a VecSpace.t * Random.gen` |
| val | [`CartanTypeLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-cartantypeliealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * LieAlg.cartan_type_kind * int vector -> 'a LieAlg.t` |
| val | [`CasimirElement`](../sig/MAGMA_ALG_LIE.md#val-casimirelement) | `budget -> 'a Uea.t -> 'a Uea.elt` |
| val | [`ChevalleyBasis`](../sig/MAGMA_ALG_LIE.md#val-chevalleybasis) | `budget -> 'a LieAlg.t * 'a VecSpace.t -> 'a chevalley_basis` |
| val | [`DefaultBudget`](../sig/MAGMA_ALG_LIE.md#val-defaultbudget) | `budget` |
| val | [`DerivedSeries`](../sig/MAGMA_ALG_LIE.md#val-derivedseries) | `'a LieAlg.t -> 'a VecSpace.t list` |
| val | [`Dimension`](../sig/MAGMA_ALG_LIE.md#val-dimension) | `'a LieAlg.t -> int` |
| val | [`FreeLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-freeliealgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a LieAlg.fp_lie` |
| val | [`GeneralLinearLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-generallinearliealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a LieAlg.t` |
| val | [`Ideal`](../sig/MAGMA_ALG_LIE.md#val-ideal) | `budget -> 'a LieAlg.t * 'a vector list -> 'a LieAlg.ideal` |
| val | [`IsLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-isliealgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> bool` |
| val | [`IsNilpotent`](../sig/MAGMA_ALG_LIE.md#val-isnilpotent) | `'a LieAlg.t -> bool` |
| val | [`IsReductive`](../sig/MAGMA_ALG_LIE.md#val-isreductive) | `'a LieAlg.t -> bool` |
| val | [`IsSemisimple`](../sig/MAGMA_ALG_LIE.md#val-issemisimple) | `'a LieAlg.t -> bool` |
| val | [`IsSolvable`](../sig/MAGMA_ALG_LIE.md#val-issolvable) | `'a LieAlg.t -> bool` |
| val | [`KillingMatrix`](../sig/MAGMA_ALG_LIE.md#val-killingmatrix) | `'a LieAlg.t -> 'a vector vector` |
| val | [`LeviDecomposition`](../sig/MAGMA_ALG_LIE.md#val-levidecomposition) | `budget -> 'a LieAlg.t -> 'a LieAlg.t * 'a LieAlg.t` |
| val | [`LieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-liealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a LieAlg.t` |
| val | [`LieAlgebraFromRootDatum`](../sig/MAGMA_ALG_LIE.md#val-liealgebrafromrootdatum) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a LieAlg.t` |
| val | [`LowerCentralSeries`](../sig/MAGMA_ALG_LIE.md#val-lowercentralseries) | `'a LieAlg.t -> 'a VecSpace.t list` |
| val | [`MatrixLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-matrixliealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a LieAlg.t` |
| val | [`NilpotentOrbits`](../sig/MAGMA_ALG_LIE.md#val-nilpotentorbits) | `budget -> 'a LieAlg.t -> 'a nilpotent_orbit list` |
| val | [`Nilradical`](../sig/MAGMA_ALG_LIE.md#val-nilradical) | `'a LieAlg.t -> 'a VecSpace.t` |
| val | [`OrthogonalLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-orthogonalliealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a LieAlg.t` |
| val | [`Quotient`](../sig/MAGMA_ALG_LIE.md#val-quotient) | `'a LieAlg.t * 'a LieAlg.ideal -> 'a LieAlg.t * {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`ReductiveType`](../sig/MAGMA_ALG_LIE.md#val-reductivetype) | `budget -> 'a LieAlg.t -> string * int` |
| val | [`RootSpaceDecomposition`](../sig/MAGMA_ALG_LIE.md#val-rootspacedecomposition) | `budget -> 'a LieAlg.t * 'a VecSpace.t -> 'a vector list * 'a vector list list` |
| val | [`SemisimpleType`](../sig/MAGMA_ALG_LIE.md#val-semisimpletype) | `budget -> 'a LieAlg.t -> string` |
| val | [`SimpleLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-simpleliealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string -> 'a LieAlg.t` |
| val | [`SolvableRadical`](../sig/MAGMA_ALG_LIE.md#val-solvableradical) | `'a LieAlg.t -> 'a VecSpace.t` |
| val | [`SpecialLinearLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-speciallinearliealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a LieAlg.t` |
| val | [`Subalgebra`](../sig/MAGMA_ALG_LIE.md#val-subalgebra) | `budget -> 'a LieAlg.t * 'a vector list -> 'a LieAlg.t * {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`SymplecticLieAlgebra`](../sig/MAGMA_ALG_LIE.md#val-symplecticliealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a LieAlg.t` |
| val | [`TruncateFPLie`](../sig/MAGMA_ALG_LIE.md#val-truncatefplie) | `budget -> 'a LieAlg.fp_lie * int -> ('a fp_truncation, 'a fp_truncation) MathError.decision` |
| val | [`UniversalEnvelopingAlgebra`](../sig/MAGMA_ALG_LIE.md#val-universalenvelopingalgebra) | `budget -> 'a LieAlg.t -> 'a Uea.t` |
| val | [`UpperCentralSeries`](../sig/MAGMA_ALG_LIE.md#val-uppercentralseries) | `'a LieAlg.t -> 'a VecSpace.t list` |

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_alg\_lie.sml; do not edit.</sub>
