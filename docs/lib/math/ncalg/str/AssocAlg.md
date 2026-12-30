# structure AssocAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AssocAlg**

|  |  |
| --- | --- |
| Signature | [`ASSOC_ALG`](../sig/ASSOC_ALG.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/math/ncalg/assoc\_alg.sml](../../../../../lib/math/ncalg/assoc_alg.sml) |

## Synopsis

```sml
structure AssocAlg :> ASSOC_ALG
```

## Members

What each means is on [`ASSOC_ALG`](../sig/ASSOC_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alg_kind`](../sig/ASSOC_ALG.md#type-alg_kind) | `TableAlg` &#124; `CyclicAlg` &#124; `QuatAlg` |
| type | [`elt`](../sig/ASSOC_ALG.md#type-elt) | *a type of its own* |
| type | [`gen_alg`](../sig/ASSOC_ALG.md#type-gen_alg) | `{dim : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, mulTables : 'a vector vector vector, oneOpt : 'a vector option}` |
| type | [`rel_quat_hook`](../sig/ASSOC_ALG.md#type-rel_quat_hook) | `{isDivision : t -> bool option, isIsom : t * t -> RatMat.t option}` |
| type | [`t`](../sig/ASSOC_ALG.md#type-t) | *a type of its own* |
| val | [`add`](../sig/ASSOC_ALG.md#val-add) | `t * elt * elt -> elt` |
| val | [`algType`](../sig/ASSOC_ALG.md#val-algtype) | `t -> alg_kind` |
| val | [`center`](../sig/ASSOC_ALG.md#val-center) | `t -> t * RatMat.t` |
| val | [`centralProj`](../sig/ASSOC_ALG.md#val-centralproj) | `t * elt list -> (t * RatMat.t) list` |
| val | [`char`](../sig/ASSOC_ALG.md#val-char) | `t -> IntInf.int` |
| val | [`charPoly`](../sig/ASSOC_ALG.md#val-charpoly) | `t * elt -> RatPoly.t` |
| val | [`dim`](../sig/ASSOC_ALG.md#val-dim) | `t -> int` |
| val | [`divR`](../sig/ASSOC_ALG.md#val-divr) | `t * elt * elt -> elt option` |
| val | [`fromCoords`](../sig/ASSOC_ALG.md#val-fromcoords) | `Rational.t vector -> elt` |
| val | [`genAlgebraCtx`](../sig/ASSOC_ALG.md#val-genalgebractx) | `'a gen_alg -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}, mul : 'a vector * 'a vector -> 'a vector, oneOpt : 'a vector option}` |
| val | [`genInit`](../sig/ASSOC_ALG.md#val-geninit) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a gen_alg` |
| val | [`genMul`](../sig/ASSOC_ALG.md#val-genmul) | `'a gen_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`groupAlg`](../sig/ASSOC_ALG.md#val-groupalg) | `Perm.t list * IntInf.int option -> t` |
| val | [`groupCenter`](../sig/ASSOC_ALG.md#val-groupcenter) | `Perm.t list * IntInf.int option -> t` |
| val | [`invol`](../sig/ASSOC_ALG.md#val-invol) | `t * elt -> elt` |
| val | [`isAssociative`](../sig/ASSOC_ALG.md#val-isassociative) | `RatMat.t vector * IntInf.int option -> bool` |
| val | [`isCommutative`](../sig/ASSOC_ALG.md#val-iscommutative) | `t -> bool` |
| val | [`isDivL`](../sig/ASSOC_ALG.md#val-isdivl) | `t * elt * elt -> elt option` |
| val | [`isDivision`](../sig/ASSOC_ALG.md#val-isdivision) | `t -> bool` |
| val | [`isDivisionWithHook`](../sig/ASSOC_ALG.md#val-isdivisionwithhook) | `rel_quat_hook -> t -> bool` |
| val | [`isInv`](../sig/ASSOC_ALG.md#val-isinv) | `t * elt -> elt option` |
| val | [`isIsom`](../sig/ASSOC_ALG.md#val-isisom) | `t * t -> RatMat.t option` |
| val | [`isIsomWithHook`](../sig/ASSOC_ALG.md#val-isisomwithhook) | `rel_quat_hook -> t * t -> RatMat.t option` |
| val | [`isSemisimple`](../sig/ASSOC_ALG.md#val-issemisimple) | `t -> bool` |
| val | [`isSimple`](../sig/ASSOC_ALG.md#val-issimple) | `t -> bool` |
| val | [`mul`](../sig/ASSOC_ALG.md#val-mul) | `t * elt * elt -> elt` |
| val | [`mulTable`](../sig/ASSOC_ALG.md#val-multable) | `t -> RatMat.t vector` |
| val | [`neg`](../sig/ASSOC_ALG.md#val-neg) | `t * elt -> elt` |
| val | [`norm`](../sig/ASSOC_ALG.md#val-norm) | `t * elt -> Rational.t` |
| val | [`polEval`](../sig/ASSOC_ALG.md#val-poleval) | `t * RatPoly.t * elt -> elt` |
| val | [`pow`](../sig/ASSOC_ALG.md#val-pow) | `t * elt * IntInf.int -> elt` |
| val | [`primeSubAlg`](../sig/ASSOC_ALG.md#val-primesubalg) | `t -> t * RatMat.t` |
| val | [`quotient`](../sig/ASSOC_ALG.md#val-quotient) | `t * RatMat.t -> t * RatMat.t` |
| val | [`radical`](../sig/ASSOC_ALG.md#val-radical) | `t -> RatMat.t` |
| val | [`random`](../sig/ASSOC_ALG.md#val-random) | `Random.gen * t * IntInf.int -> elt * Random.gen` |
| val | [`ringCtx`](../sig/ASSOC_ALG.md#val-ringctx) | `t -> {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}` |
| val | [`simpleDec`](../sig/ASSOC_ALG.md#val-simpledec) | `t -> RatMat.t * (t * RatMat.t) list` |
| val | [`sqr`](../sig/ASSOC_ALG.md#val-sqr) | `t * elt -> elt` |
| val | [`sub`](../sig/ASSOC_ALG.md#val-sub) | `t * elt * elt -> elt` |
| val | [`subAlg`](../sig/ASSOC_ALG.md#val-subalg) | `t * RatMat.t -> t * RatMat.t` |
| val | [`tableInit`](../sig/ASSOC_ALG.md#val-tableinit) | `RatMat.t vector * IntInf.int option -> t` |
| val | [`tensor`](../sig/ASSOC_ALG.md#val-tensor) | `t * t -> t` |
| val | [`toCoords`](../sig/ASSOC_ALG.md#val-tocoords) | `elt -> Rational.t vector` |
| val | [`toMatrix`](../sig/ASSOC_ALG.md#val-tomatrix) | `t * elt * bool -> RatMat.t` |
| val | [`trace`](../sig/ASSOC_ALG.md#val-trace) | `t * elt -> Rational.t` |

---

<sub>Generated by runedoc from lib/math/ncalg/assoc\_alg.sml; do not edit.</sub>
