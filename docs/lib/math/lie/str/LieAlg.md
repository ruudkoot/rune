# structure LieAlg

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LieAlg**

|  |  |
| --- | --- |
| Signature | [`LIE_ALG`](../sig/LIE_ALG.md) |
| Status | required |
| Members | 61 |
| Tests | not listed |
| Source | [lib/math/lie/lie\_alg.sml](../../../../../lib/math/lie/lie_alg.sml) |

## Synopsis

```sml
structure LieAlg :> LIE_ALG where type root_datum = RootDatum.t and type 'k gen_alg = 'k GenAlg.t
```

Lie algebras (`H110`) over arbitrary runtime fields `'k RingCtx.field_ctx`:
structure-constant, matrix, classical, Chevalley, Cartan-type modular
(`W`, `S`, `H`, `K`), and degree-bounded Hall/Shirshov finitely presented
Lie algebras.

## Members

What each means is on [`LIE_ALG`](../sig/LIE_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/LIE_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| datatype | [`cartan_type_kind`](../sig/LIE_ALG.md#type-cartan_type_kind) | `WittW` &#124; `SpecialS` &#124; `HamiltonianH` &#124; `ContactK` |
| type | [`elt`](../sig/LIE_ALG.md#type-elt) | `'a vector` |
| type | [`fp_lie`](../sig/LIE_ALG.md#type-fp_lie) | *a type of its own* |
| type | [`fp_lie_elt`](../sig/LIE_ALG.md#type-fp_lie_elt) | `('a * hall_tree) list` |
| type | [`fp_truncation`](../sig/LIE_ALG.md#type-fp_truncation) | `{basis : hall_tree vector, gradedDims : int vector, lieAlgOpt : 'a t option, maxDegree : int}` |
| type | [`gen_alg`](../sig/LIE_ALG.md#type-gen_alg) | `'a GenAlg.t` |
| datatype | [`hall_tree`](../sig/LIE_ALG.md#type-hall_tree) | `Gen` &#124; `Bracket` |
| type | [`ideal`](../sig/LIE_ALG.md#type-ideal) | *a type of its own* |
| type | [`quotient_result`](../sig/LIE_ALG.md#type-quotient_result) | `{lift : 'a vector -> 'a vector, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, quot : 'a t}` |
| type | [`root_datum`](../sig/LIE_ALG.md#type-root_datum) | `RootDatum.t` |
| type | [`subalg_result`](../sig/LIE_ALG.md#type-subalg_result) | `{basis : 'a vector vector, inclusion : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, subalg : 'a t}` |
| type | [`t`](../sig/LIE_ALG.md#type-t) | *a type of its own* |
| val | [`abelian`](../sig/LIE_ALG.md#val-abelian) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`add`](../sig/LIE_ALG.md#val-add) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`adjointMatrix`](../sig/LIE_ALG.md#val-adjointmatrix) | `'a t * 'a vector -> 'a vector vector` |
| val | [`algebraCtx`](../sig/LIE_ALG.md#val-algebractx) | `'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}, mul : 'a vector * 'a vector -> 'a vector, oneOpt : 'a vector option}` |
| val | [`basis`](../sig/LIE_ALG.md#val-basis) | `'a t -> 'a vector vector` |
| val | [`bracket`](../sig/LIE_ALG.md#val-bracket) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`cartanTypeModular`](../sig/LIE_ALG.md#val-cartantypemodular) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * cartan_type_kind * int vector -> 'a t` |
| val | [`center`](../sig/LIE_ALG.md#val-center) | `'a t -> 'a ideal` |
| val | [`centralizer`](../sig/LIE_ALG.md#val-centralizer) | `'a t * 'a VecSpace.t -> 'a subalg_result` |
| val | [`chevalley`](../sig/LIE_ALG.md#val-chevalley) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a t` |
| val | [`derivations`](../sig/LIE_ALG.md#val-derivations) | `'a t -> 'a vector vector list` |
| val | [`dim`](../sig/LIE_ALG.md#val-dim) | `'a t -> int` |
| val | [`directSum`](../sig/LIE_ALG.md#val-directsum) | `'a t * 'a t -> 'a t` |
| val | [`equal`](../sig/LIE_ALG.md#val-equal) | `'a t * 'a vector * 'a vector -> bool` |
| val | [`field`](../sig/LIE_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fpLie`](../sig/LIE_ALG.md#val-fplie) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * 'a fp_lie_elt list -> 'a fp_lie` |
| val | [`fpTruncate`](../sig/LIE_ALG.md#val-fptruncate) | `budget -> 'a fp_lie * int -> ('a fp_truncation, 'a fp_truncation) MathError.decision` |
| val | [`freeLie`](../sig/LIE_ALG.md#val-freelie) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a fp_lie` |
| val | [`fromBasisBracket`](../sig/LIE_ALG.md#val-frombasisbracket) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * (int * int -> 'a vector) -> 'a t` |
| val | [`fromGenAlgOpt`](../sig/LIE_ALG.md#val-fromgenalgopt) | `'a GenAlg.t -> 'a t option` |
| val | [`fromMatrixGenerators`](../sig/LIE_ALG.md#val-frommatrixgenerators) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a t` |
| val | [`fromStructureConstants`](../sig/LIE_ALG.md#val-fromstructureconstants) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a t` |
| val | [`gl`](../sig/LIE_ALG.md#val-gl) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`hallBasis`](../sig/LIE_ALG.md#val-hallbasis) | `budget -> int * int -> hall_tree list` |
| val | [`heisenberg`](../sig/LIE_ALG.md#val-heisenberg) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`ideal`](../sig/LIE_ALG.md#val-ideal) | `budget -> 'a t * 'a vector list -> 'a ideal` |
| val | [`idealBasis`](../sig/LIE_ALG.md#val-idealbasis) | `'a ideal -> 'a vector vector` |
| val | [`idealBracket`](../sig/LIE_ALG.md#val-idealbracket) | `budget -> 'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealDim`](../sig/LIE_ALG.md#val-idealdim) | `'a ideal -> int` |
| val | [`idealMeet`](../sig/LIE_ALG.md#val-idealmeet) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealMember`](../sig/LIE_ALG.md#val-idealmember) | `'a ideal * 'a vector -> bool` |
| val | [`idealSpace`](../sig/LIE_ALG.md#val-idealspace) | `'a ideal -> 'a VecSpace.t` |
| val | [`idealSum`](../sig/LIE_ALG.md#val-idealsum) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`neg`](../sig/LIE_ALG.md#val-neg) | `'a t * 'a vector -> 'a vector` |
| val | [`normalizer`](../sig/LIE_ALG.md#val-normalizer) | `'a t * 'a VecSpace.t -> 'a subalg_result` |
| val | [`quotient`](../sig/LIE_ALG.md#val-quotient) | `'a t * 'a ideal -> 'a quotient_result` |
| val | [`rootDatumOpt`](../sig/LIE_ALG.md#val-rootdatumopt) | `'a t -> RootDatum.t option` |
| val | [`scale`](../sig/LIE_ALG.md#val-scale) | `'a t * 'a * 'a vector -> 'a vector` |
| val | [`simpleByName`](../sig/LIE_ALG.md#val-simplebyname) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string -> 'a t` |
| val | [`sl`](../sig/LIE_ALG.md#val-sl) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`so`](../sig/LIE_ALG.md#val-so) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`sp`](../sig/LIE_ALG.md#val-sp) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`structureConstants`](../sig/LIE_ALG.md#val-structureconstants) | `'a t -> 'a vector vector vector` |
| val | [`sub`](../sig/LIE_ALG.md#val-sub) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`subalgebra`](../sig/LIE_ALG.md#val-subalgebra) | `budget -> 'a t * 'a vector list -> 'a subalg_result` |
| val | [`toGenAlg`](../sig/LIE_ALG.md#val-togenalg) | `'a t -> 'a GenAlg.t` |
| val | [`toString`](../sig/LIE_ALG.md#val-tostring) | `'a t * 'a vector -> string` |
| val | [`zero`](../sig/LIE_ALG.md#val-zero) | `'a t -> 'a vector` |

---

<sub>Generated by runedoc from lib/math/lie/lie\_alg.sml; do not edit.</sub>
