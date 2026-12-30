# structure GroupOfLieType

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GroupOfLieType**

|  |  |
| --- | --- |
| Signature | [`GROUP_OF_LIE_TYPE`](../sig/GROUP_OF_LIE_TYPE.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/math/lie/group\_of\_lie\_type.sml](../../../../../lib/math/lie/group_of_lie_type.sml) |

## Synopsis

```sml
structure GroupOfLieType :> GROUP_OF_LIE_TYPE where type root_datum = RootDatum.t and type coxeter_grp = CoxeterGroup.t and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t
```

Chevalley and twisted Steinberg, Suzuki, and Ree groups of Lie type `G(K)`
(`H113`) over arbitrary exact fields `'k RingCtx.field_ctx`.

Implements canonical Bruhat normal form `u1 * h * n_w * u2`, exact Chevalley
commutator formulas directly from [`RootSys.lieConstantN`](../sig/ROOT_SYS.md#val-lieconstantn), Cohen-Murray-Taylor
collection multiplication and inversion, twisted Steinberg (`2A_n`, `2D_n`,
`3D_4`, `2E_6`) and Suzuki/Ree (`2B_2`, `2G_2`, `2F_4`) fixed-point
subgroups, exact Steinberg finite-field orders and prime factorizations,
Kostant Z-admissible lattice standard, adjoint, and highest-weight matrix
representations ([`GrpRep.t`](../../rep/sig/GRP_REP.md#type-t)), and algebraic, Frobenius, and diagram
automorphisms ([`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom)).

Pure SML '97 with zero primitives, zero FFI, zero top-level open, and zero
module-level mutable state.

## Members

What each means is on [`GROUP_OF_LIE_TYPE`](../sig/GROUP_OF_LIE_TYPE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bruhat_form`](../sig/GROUP_OF_LIE_TYPE.md#type-bruhat_form) | `{h : 'a vector, u1 : 'a root_factor list, u2 : 'a root_factor list, w : int vector}` |
| type | [`budget`](../sig/GROUP_OF_LIE_TYPE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`coxeter_grp`](../sig/GROUP_OF_LIE_TYPE.md#type-coxeter_grp) | `CoxeterGroup.t` |
| type | [`elt`](../sig/GROUP_OF_LIE_TYPE.md#type-elt) | *a type of its own* |
| type | [`grp_rep`](../sig/GROUP_OF_LIE_TYPE.md#type-grp_rep) | `('a, 'b) GrpRep.t` |
| type | [`root_datum`](../sig/GROUP_OF_LIE_TYPE.md#type-root_datum) | `RootDatum.t` |
| type | [`root_factor`](../sig/GROUP_OF_LIE_TYPE.md#type-root_factor) | `{param : 'a, rootIdx : int}` |
| type | [`t`](../sig/GROUP_OF_LIE_TYPE.md#type-t) | *a type of its own* |
| type | [`torus_factor`](../sig/GROUP_OF_LIE_TYPE.md#type-torus_factor) | `'a vector` |
| val | [`adjointRepresentation`](../sig/GROUP_OF_LIE_TYPE.md#val-adjointrepresentation) | `budget -> 'a t -> ('a elt, 'a) GrpRep.t` |
| val | [`algebraicHom`](../sig/GROUP_OF_LIE_TYPE.md#val-algebraichom) | `'a t * 'b t * ('a -> 'b) -> {imageGensOpt : 'b elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a elt -> 'b elt option, codomainName : string, domainName : string, preimageOpt : ('b elt -> 'a elt option) option}}` |
| val | [`bruhatForm`](../sig/GROUP_OF_LIE_TYPE.md#val-bruhatform) | `'a t * 'a elt -> 'a bruhat_form` |
| val | [`chevalleyCommutator`](../sig/GROUP_OF_LIE_TYPE.md#val-chevalleycommutator) | `'a t * int * 'a * int * 'a -> 'a root_factor list` |
| val | [`commutator`](../sig/GROUP_OF_LIE_TYPE.md#val-commutator) | `budget -> 'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`conjugate`](../sig/GROUP_OF_LIE_TYPE.md#val-conjugate) | `budget -> 'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`equal`](../sig/GROUP_OF_LIE_TYPE.md#val-equal) | `'a t * 'a elt * 'a elt -> bool` |
| val | [`factoredOrderFinite`](../sig/GROUP_OF_LIE_TYPE.md#val-factoredorderfinite) | `'a t * IntInf.int -> (IntInf.int * int) list` |
| val | [`field`](../sig/GROUP_OF_LIE_TYPE.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`frobeniusMap`](../sig/GROUP_OF_LIE_TYPE.md#val-frobeniusmap) | `'a t * ('a -> 'a) -> {imageGensOpt : 'a elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a elt -> 'a elt option, codomainName : string, domainName : string, preimageOpt : ('a elt -> 'a elt option) option}}` |
| val | [`fromBruhat`](../sig/GROUP_OF_LIE_TYPE.md#val-frombruhat) | `'a t * 'a bruhat_form -> 'a elt` |
| val | [`fromName`](../sig/GROUP_OF_LIE_TYPE.md#val-fromname) | `budget -> string * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a t` |
| val | [`generators`](../sig/GROUP_OF_LIE_TYPE.md#val-generators) | `'a t -> 'a elt list` |
| val | [`graphAutomorphism`](../sig/GROUP_OF_LIE_TYPE.md#val-graphautomorphism) | `'a t * Perm.t -> {imageGensOpt : 'a elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a elt -> 'a elt option, codomainName : string, domainName : string, preimageOpt : ('a elt -> 'a elt option) option}}` |
| val | [`groupCtx`](../sig/GROUP_OF_LIE_TYPE.md#val-groupctx) | `budget -> 'a t -> {compare : 'a elt * 'a elt -> order, equal : 'a elt * 'a elt -> bool, identity : 'a elt, inv : 'a elt -> 'a elt, isAbelian : bool, isIdentity : 'a elt -> bool, mul : 'a elt * 'a elt -> 'a elt, name : string, orderOpt : IntInf.int option, pow : 'a elt * IntInf.int -> 'a elt, randomOpt : (Random.gen -> 'a elt * Random.gen) option, toString : 'a elt -> string}` |
| val | [`highestWeightRepresentation`](../sig/GROUP_OF_LIE_TYPE.md#val-highestweightrepresentation) | `budget -> 'a t * IntInf.int vector -> (('a elt, 'a) GrpRep.t, int) MathError.decision` |
| val | [`identity`](../sig/GROUP_OF_LIE_TYPE.md#val-identity) | `'a t -> 'a elt` |
| val | [`inv`](../sig/GROUP_OF_LIE_TYPE.md#val-inv) | `budget -> 'a t * 'a elt -> 'a elt` |
| val | [`isIdentity`](../sig/GROUP_OF_LIE_TYPE.md#val-isidentity) | `'a t * 'a elt -> bool` |
| val | [`isTwisted`](../sig/GROUP_OF_LIE_TYPE.md#val-istwisted) | `'a t -> bool` |
| val | [`make`](../sig/GROUP_OF_LIE_TYPE.md#val-make) | `budget -> RootDatum.t * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a t` |
| val | [`mul`](../sig/GROUP_OF_LIE_TYPE.md#val-mul) | `budget -> 'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`orderFinite`](../sig/GROUP_OF_LIE_TYPE.md#val-orderfinite) | `'a t * IntInf.int -> IntInf.int` |
| val | [`overFiniteField`](../sig/GROUP_OF_LIE_TYPE.md#val-overfinitefield) | `budget -> RootDatum.t * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a t` |
| val | [`pow`](../sig/GROUP_OF_LIE_TYPE.md#val-pow) | `budget -> 'a t * 'a elt * IntInf.int -> 'a elt` |
| val | [`random`](../sig/GROUP_OF_LIE_TYPE.md#val-random) | `budget -> Random.gen * (Random.gen -> 'a * Random.gen) * 'a t -> 'a elt * Random.gen` |
| val | [`rank`](../sig/GROUP_OF_LIE_TYPE.md#val-rank) | `'a t -> int` |
| val | [`rootDatum`](../sig/GROUP_OF_LIE_TYPE.md#val-rootdatum) | `'a t -> RootDatum.t` |
| val | [`rootSubgroupElt`](../sig/GROUP_OF_LIE_TYPE.md#val-rootsubgroupelt) | `'a t * int * 'a -> 'a elt` |
| val | [`standardRepresentation`](../sig/GROUP_OF_LIE_TYPE.md#val-standardrepresentation) | `budget -> 'a t -> ('a elt, 'a) GrpRep.t` |
| val | [`toString`](../sig/GROUP_OF_LIE_TYPE.md#val-tostring) | `'a t * 'a elt -> string` |
| val | [`torusElt`](../sig/GROUP_OF_LIE_TYPE.md#val-toruselt) | `'a t * 'a vector -> 'a elt` |
| val | [`twisted`](../sig/GROUP_OF_LIE_TYPE.md#val-twisted) | `budget -> {autoOrder : int, datum : RootDatum.t, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, fieldAuto : 'a -> 'a} -> 'a t` |
| val | [`weylElt`](../sig/GROUP_OF_LIE_TYPE.md#val-weylelt) | `'a t * int vector -> 'a elt` |
| val | [`weylGroup`](../sig/GROUP_OF_LIE_TYPE.md#val-weylgroup) | `'a t -> CoxeterGroup.t` |

---

<sub>Generated by runedoc from lib/math/lie/group\_of\_lie\_type.sml; do not edit.</sub>
