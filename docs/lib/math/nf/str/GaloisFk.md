# structure GaloisFk

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GaloisFk**

|  |  |
| --- | --- |
| Signature | [`GALOIS_FK`](../sig/GALOIS_FK.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/math/nf/galois\_fk.sml](../../../../../lib/math/nf/galois_fk.sml) |

## Synopsis

```sml
structure GaloisFk :> GALOIS_FK
```

Fieker-Kluners arbitrary-degree Stauduhar Galois group computation (`H40`)
over `Q`, algebraic number fields `K`, and rational function fields `Q(t)`
and `F_q(t)`, returning exact 1-based right-action [`PermGroup.t`](../../group/sig/PERM_GROUP.md#type-t) handles.

## Members

What each means is on [`GALOIS_FK`](../sig/GALOIS_FK.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/GALOIS_FK.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`funfield_galois_result`](../sig/GALOIS_FK.md#type-funfield_galois_result) | `{basePoint : IntInf.int, degree : int, group : PermGroup.t, name : string, order : IntInf.int, transitiveId : (int * int) option}` |
| type | [`nf_galois_result`](../sig/GALOIS_FK.md#type-nf_galois_result) | `{degree : int, frobenius : Perm.t, group : PermGroup.t, name : string, order : IntInf.int, transitiveId : (int * int) option}` |
| type | [`subfield_entry`](../sig/GALOIS_FK.md#type-subfield_entry) | `{blockSystem : int list list, degree : int, embedding : RatPoly.t, fixingSubgroup : PermGroup.t, poly : IntPoly.t}` |
| type | [`t`](../sig/GALOIS_FK.md#type-t) | *a type of its own* |
| val | [`blockSystems`](../sig/GALOIS_FK.md#val-blocksystems) | `budget -> t -> {blockOf : int vector, blocks : int list list} list` |
| val | [`conjugacyClassPolys`](../sig/GALOIS_FK.md#val-conjugacyclasspolys) | `budget -> t * IntPoly.t -> ({centralizer : PermGroup.t, length : IntInf.int, order : IntInf.int, rep : Perm.t} * IntPoly.t) list` |
| val | [`defaultBudget`](../sig/GALOIS_FK.md#val-defaultbudget) | `budget` |
| val | [`degree`](../sig/GALOIS_FK.md#val-degree) | `t -> int` |
| val | [`fixedSubfield`](../sig/GALOIS_FK.md#val-fixedsubfield) | `budget -> t * PermGroup.t -> subfield_entry` |
| val | [`frobenius`](../sig/GALOIS_FK.md#val-frobenius) | `t -> Perm.t` |
| val | [`galoisGroupFunField`](../sig/GALOIS_FK.md#val-galoisgroupfunfield) | `budget -> Rational.t RatFunc.rfrac vector -> funfield_galois_result` |
| val | [`galoisGroupFunFieldFF`](../sig/GALOIS_FK.md#val-galoisgroupfunfieldff) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunc.rfrac vector -> {degree : int, group : PermGroup.t, name : string, order : IntInf.int, transitiveId : (int * int) option}` |
| val | [`galoisGroupNf`](../sig/GALOIS_FK.md#val-galoisgroupnf) | `budget -> Nf.t * Nf.elt vector -> nf_galois_result` |
| val | [`galoisGroupQ`](../sig/GALOIS_FK.md#val-galoisgroupq) | `budget -> IntPoly.t -> t` |
| val | [`galoisGroupRatPoly`](../sig/GALOIS_FK.md#val-galoisgroupratpoly) | `budget -> RatPoly.t -> t` |
| val | [`galoisSubfields`](../sig/GALOIS_FK.md#val-galoissubfields) | `budget -> t -> subfield_entry list` |
| val | [`group`](../sig/GALOIS_FK.md#val-group) | `t -> PermGroup.t` |
| val | [`isAbelian`](../sig/GALOIS_FK.md#val-isabelian) | `t -> bool` |
| val | [`isEven`](../sig/GALOIS_FK.md#val-iseven) | `t -> bool` |
| val | [`isPrimitive`](../sig/GALOIS_FK.md#val-isprimitive) | `t -> bool` |
| val | [`isSolvable`](../sig/GALOIS_FK.md#val-issolvable) | `budget -> t -> bool` |
| val | [`localExt`](../sig/GALOIS_FK.md#val-localext) | `t -> PadicExt.ext` |
| val | [`name`](../sig/GALOIS_FK.md#val-name) | `t -> string` |
| val | [`order`](../sig/GALOIS_FK.md#val-order) | `t -> IntInf.int` |
| val | [`poly`](../sig/GALOIS_FK.md#val-poly) | `t -> IntPoly.t` |
| val | [`prime`](../sig/GALOIS_FK.md#val-prime) | `t -> IntInf.int` |
| val | [`provenance`](../sig/GALOIS_FK.md#val-provenance) | `t -> MathError.provenance` |
| val | [`roots`](../sig/GALOIS_FK.md#val-roots) | `t -> PadicExt.elt vector` |
| val | [`rootsAtPrec`](../sig/GALOIS_FK.md#val-rootsatprec) | `t * int -> PadicExt.elt vector` |
| val | [`strict16MiB`](../sig/GALOIS_FK.md#val-strict16mib) | `budget` |
| val | [`transitiveId`](../sig/GALOIS_FK.md#val-transitiveid) | `t -> (int * int) option` |
| val | [`unramDeg`](../sig/GALOIS_FK.md#val-unramdeg) | `t -> int` |

---

<sub>Generated by runedoc from lib/math/nf/galois\_fk.sml; do not edit.</sub>
