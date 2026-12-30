# structure ReductiveGroup

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ReductiveGroup**

|  |  |
| --- | --- |
| Signature | [`REDUCTIVE_GROUP`](../sig/REDUCTIVE_GROUP.md) |
| Status | required |
| Members | 51 |
| Tests | not listed |
| Source | [lib/math/lie/reductive\_group.sml](../../../../../lib/math/lie/reductive_group.sml) |

## Synopsis

```sml
structure ReductiveGroup :> REDUCTIVE_GROUP where type cartan_name = Cartan.cartan_name and type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t
```

Linear algebraic reductive groups over arbitrary exact fields (`H76`, new in
Magma V2.29).

Covers general/special linear (`GL_n`, `SL_n`), symplectic (`Sp_{2n}`),
orthogonal and special orthogonal (`O(V, Q)`, `SO(V, Q)` with exact Witt
index, signed discriminant / Arf invariant, inner vs outer forms, and
connected component `G^0`), unitary and special unitary (`U(V, H)`,
`SU(V, H)` outer forms `2A_{n-1}`), quaternion inner forms `SL_n(D)` of
type `1A_{2n-1}` (with exact rational Hilbert symbol and Wedderburn
finite-field splitting tests), tori, general root-datum reductive groups,
and algebraic direct products.

Pure SML '97 with zero primitives, zero mutable refs, zero top-level `open`, zero
non-ASCII bytes, and zero `io`.

## Members

What each means is on [`REDUCTIVE_GROUP`](../sig/REDUCTIVE_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/REDUCTIVE_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_name`](../sig/REDUCTIVE_GROUP.md#type-cartan_name) | `{dihedralOrder : int option, family : Cartan.family, isAffine : bool, rank : int, twist : int} list` |
| datatype | [`form_family`](../sig/REDUCTIVE_GROUP.md#type-form_family) | `GeneralLinear` &#124; `SpecialLinear` &#124; `Symplectic` &#124; `Orthogonal` &#124; `SpecialOrthogonal` &#124; `Unitary` &#124; `SpecialUnitary` &#124; `Torus` &#124; `ExceptionalForm` &#124; `CustomReductive` |
| datatype | [`form_twist`](../sig/REDUCTIVE_GROUP.md#type-form_twist) | `SplitForm` &#124; `InnerForm` &#124; `OuterForm` |
| type | [`grp_lie`](../sig/REDUCTIVE_GROUP.md#type-grp_lie) | `'a GroupOfLieType.t` |
| type | [`inner_form_class`](../sig/REDUCTIVE_GROUP.md#type-inner_form_class) | `{brauerOrder : int, quaternionInvariants : ('a * 'a) list, titsIndex : tits_index, twist : form_twist}` |
| type | [`lie_alg`](../sig/REDUCTIVE_GROUP.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`root_datum`](../sig/REDUCTIVE_GROUP.md#type-root_datum) | `RootDatum.t` |
| type | [`splitting_field_info`](../sig/REDUCTIVE_GROUP.md#type-splitting_field_info) | `{definingPoly : 'a vector, degree : int, galoisOrder : int, isAlreadySplit : bool}` |
| type | [`t`](../sig/REDUCTIVE_GROUP.md#type-t) | *a type of its own* |
| type | [`tits_index`](../sig/REDUCTIVE_GROUP.md#type-tits_index) | `{anisotropicRank : int, distinguishedOrbits : int list list, relativeRank : int}` |
| type | [`torus`](../sig/REDUCTIVE_GROUP.md#type-torus) | `{basisMatrices : 'a vector vector list, isSplit : bool, rank : int, splittingPolyOpt : 'a vector option}` |
| val | [`cartanName`](../sig/REDUCTIVE_GROUP.md#val-cartanname) | `budget -> 'a t -> cartan_name` |
| val | [`componentGroup`](../sig/REDUCTIVE_GROUP.md#val-componentgroup) | `'a t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`connectedComponent`](../sig/REDUCTIVE_GROUP.md#val-connectedcomponent) | `'a t -> 'a t` |
| val | [`degree`](../sig/REDUCTIVE_GROUP.md#val-degree) | `'a t -> int` |
| val | [`derivedSubgroup`](../sig/REDUCTIVE_GROUP.md#val-derivedsubgroup) | `budget -> 'a t -> 'a t` |
| val | [`dimension`](../sig/REDUCTIVE_GROUP.md#val-dimension) | `'a t -> int` |
| val | [`directProduct`](../sig/REDUCTIVE_GROUP.md#val-directproduct) | `'a t * 'a t -> 'a t` |
| val | [`family`](../sig/REDUCTIVE_GROUP.md#val-family) | `'a t -> form_family` |
| val | [`field`](../sig/REDUCTIVE_GROUP.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`formTwist`](../sig/REDUCTIVE_GROUP.md#val-formtwist) | `'a t -> form_twist` |
| val | [`fromPolarForm`](../sig/REDUCTIVE_GROUP.md#val-frompolarform) | `'a PolarSpace.t * {special : bool} -> 'a t` |
| val | [`fromQuaternionInnerForm`](../sig/REDUCTIVE_GROUP.md#val-fromquaternioninnerform) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a * 'a) * int -> 'a t` |
| val | [`fromRootDatum`](../sig/REDUCTIVE_GROUP.md#val-fromrootdatum) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a t` |
| val | [`generalLinear`](../sig/REDUCTIVE_GROUP.md#val-generallinear) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`innerFormClass`](../sig/REDUCTIVE_GROUP.md#val-innerformclass) | `budget -> 'a t -> 'a inner_form_class` |
| val | [`isConnected`](../sig/REDUCTIVE_GROUP.md#val-isconnected) | `'a t -> bool` |
| val | [`isElement`](../sig/REDUCTIVE_GROUP.md#val-iselement) | `'a t * 'a vector vector -> bool` |
| val | [`isQuasiSplit`](../sig/REDUCTIVE_GROUP.md#val-isquasisplit) | `'a t -> bool` |
| val | [`isReductive`](../sig/REDUCTIVE_GROUP.md#val-isreductive) | `'a t -> bool` |
| val | [`isSemisimple`](../sig/REDUCTIVE_GROUP.md#val-issemisimple) | `'a t -> bool` |
| val | [`isSimple`](../sig/REDUCTIVE_GROUP.md#val-issimple) | `'a t -> bool` |
| val | [`isSplit`](../sig/REDUCTIVE_GROUP.md#val-issplit) | `'a t -> bool` |
| val | [`lieAlgebra`](../sig/REDUCTIVE_GROUP.md#val-liealgebra) | `budget -> 'a t -> 'a LieAlg.t` |
| val | [`maximalSplitTorus`](../sig/REDUCTIVE_GROUP.md#val-maximalsplittorus) | `budget -> 'a t -> 'a torus` |
| val | [`maximalTorus`](../sig/REDUCTIVE_GROUP.md#val-maximaltorus) | `budget -> 'a t -> 'a torus` |
| val | [`orthogonal`](../sig/REDUCTIVE_GROUP.md#val-orthogonal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a t` |
| val | [`radicalTorus`](../sig/REDUCTIVE_GROUP.md#val-radicaltorus) | `'a t -> 'a t` |
| val | [`rank`](../sig/REDUCTIVE_GROUP.md#val-rank) | `'a t -> int` |
| val | [`relativeRank`](../sig/REDUCTIVE_GROUP.md#val-relativerank) | `'a t -> int` |
| val | [`rootDatum`](../sig/REDUCTIVE_GROUP.md#val-rootdatum) | `budget -> 'a t -> RootDatum.t` |
| val | [`semisimpleRank`](../sig/REDUCTIVE_GROUP.md#val-semisimplerank) | `'a t -> int` |
| val | [`specialLinear`](../sig/REDUCTIVE_GROUP.md#val-speciallinear) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`specialOrthogonal`](../sig/REDUCTIVE_GROUP.md#val-specialorthogonal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a t` |
| val | [`specialUnitary`](../sig/REDUCTIVE_GROUP.md#val-specialunitary) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a t` |
| val | [`splittingField`](../sig/REDUCTIVE_GROUP.md#val-splittingfield) | `budget -> 'a t -> 'a splitting_field_info` |
| val | [`symplectic`](../sig/REDUCTIVE_GROUP.md#val-symplectic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`toGroupOfLieTypeOpt`](../sig/REDUCTIVE_GROUP.md#val-togroupoflietypeopt) | `budget -> 'a t -> 'a GroupOfLieType.t option` |
| val | [`torus`](../sig/REDUCTIVE_GROUP.md#val-torus) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`unitary`](../sig/REDUCTIVE_GROUP.md#val-unitary) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a t` |

---

<sub>Generated by runedoc from lib/math/lie/reductive\_group.sml; do not edit.</sub>
