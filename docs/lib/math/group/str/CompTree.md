# structure CompTree

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **CompTree**

|  |  |
| --- | --- |
| Signature | [`COMP_TREE`](../sig/COMP_TREE.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/math/group/comp\_tree.sml](../../../../../lib/math/group/comp_tree.sml) |

## Synopsis

```sml
structure CompTree :> COMP_TREE where type slp = SlpGroup.slp and type perm_group = PermGroup.t
```

Aschbacher C1-C8 reductions, constructive classical recognition, and
immutable Composition Trees (`H67`) over finite fields.

All randomized geometric probes thread explicit [`Random.gen`](../../../random/sig/RANDOM.md#type-gen) and honour
[`MathError.rand_mode`](../../algebra/sig/MATH_ERROR.md#type-rand_mode), defaulting to verified [`MathError.LasVegas`](../../algebra/sig/MATH_ERROR.md#con-lasvegas) (`Proven`).
Zero hidden `ref` caches.

## Members

What each means is on [`COMP_TREE`](../sig/COMP_TREE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`aschbacher_class`](../sig/COMP_TREE.md#type-aschbacher_class) | `C1Reducible` &#124; `C2Imprimitive` &#124; `C3Semilinear` &#124; `C4TensorProduct` &#124; `C5Subfield` &#124; `C6ExtraspecialNorm` &#124; `C7TensorInduced` &#124; `C8Classical` &#124; `C9AlmostSimple` &#124; `SmallLeaf` &#124; `TrivialLeaf` |
| type | [`budget`](../sig/COMP_TREE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| datatype | [`classical_kind`](../sig/COMP_TREE.md#type-classical_kind) | `ClassicSL` &#124; `ClassicSp` &#124; `ClassicSU` &#124; `ClassicOmegaPlus` &#124; `ClassicOmegaMinus` &#124; `ClassicOmegaZero` |
| type | [`leaf_summary`](../sig/COMP_TREE.md#type-leaf_summary) | `{classKind : aschbacher_class, name : string, order : IntInf.int}` |
| type | [`node`](../sig/COMP_TREE.md#type-node) | *a type of its own* |
| type | [`perm_group`](../sig/COMP_TREE.md#type-perm_group) | `PermGroup.t` |
| type | [`recognition`](../sig/COMP_TREE.md#type-recognition) | `{degree : int, fieldOrder : IntInf.int, kind : classical_kind, order : IntInf.int, stdGens : 'a vector vector list, toSlp : 'a vector vector -> SlpGroup.slp option}` |
| type | [`slp`](../sig/COMP_TREE.md#type-slp) | `SlpGroup.slp` |
| val | [`build`](../sig/COMP_TREE.md#val-build) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> MathError.rand_mode -> int * 'a vector vector list * Random.gen -> {provenance : MathError.provenance, value : 'a node} * Random.gen` |
| val | [`depth`](../sig/COMP_TREE.md#val-depth) | `'a node -> int` |
| val | [`elementToSlp`](../sig/COMP_TREE.md#val-elementtoslp) | `'a node * 'a vector vector -> SlpGroup.slp option` |
| val | [`findC1Reduction`](../sig/COMP_TREE.md#val-findc1reduction) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> 'a vector vector option * Random.gen` |
| val | [`findC2Blocks`](../sig/COMP_TREE.md#val-findc2blocks) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> 'a vector vector list option * Random.gen` |
| val | [`findC3Semilinear`](../sig/COMP_TREE.md#val-findc3semilinear) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> {extDegree : int, fieldGen : 'a vector vector} option * Random.gen` |
| val | [`findC4Tensor`](../sig/COMP_TREE.md#val-findc4tensor) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> {basis : 'a vector vector, dimA : int, dimB : int} option * Random.gen` |
| val | [`findC5Subfield`](../sig/COMP_TREE.md#val-findc5subfield) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> {conjMat : 'a vector vector, subDegree : int} option * Random.gen` |
| val | [`findC8Form`](../sig/COMP_TREE.md#val-findc8form) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> {form : 'a vector vector, kind : classical_kind} option * Random.gen` |
| val | [`leafFactors`](../sig/COMP_TREE.md#val-leaffactors) | `'a node -> leaf_summary list` |
| val | [`member`](../sig/COMP_TREE.md#val-member) | `'a node * 'a vector vector -> bool` |
| val | [`order`](../sig/COMP_TREE.md#val-order) | `'a node -> IntInf.int` |
| val | [`randomElement`](../sig/COMP_TREE.md#val-randomelement) | `'a node * Random.gen -> 'a vector vector * Random.gen` |
| val | [`recogniseClassical`](../sig/COMP_TREE.md#val-recogniseclassical) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> 'a recognition option * Random.gen` |
| val | [`recogniseSL`](../sig/COMP_TREE.md#val-recognisesl) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * int * 'a vector vector list -> 'a recognition option * Random.gen` |
| val | [`recogniseSmallDegree`](../sig/COMP_TREE.md#val-recognisesmalldegree) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> int * 'a vector vector list -> {iso : {backward : {imageGensOpt : 'a vector vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> 'a vector vector option, codomainName : string, domainName : string, preimageOpt : ('a vector vector -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector vector -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> 'a vector vector option) option}}}, permGroup : PermGroup.t} option` |
| val | [`reductionClass`](../sig/COMP_TREE.md#val-reductionclass) | `'a node -> aschbacher_class` |
| val | [`verify`](../sig/COMP_TREE.md#val-verify) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a node -> bool` |

---

<sub>Generated by runedoc from lib/math/group/comp\_tree.sml; do not edit.</sub>
