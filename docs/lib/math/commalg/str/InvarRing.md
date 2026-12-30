# structure InvarRing

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **InvarRing**

|  |  |
| --- | --- |
| Signature | [`INVAR_RING`](../sig/INVAR_RING.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/math/commalg/invar\_ring.sml](../../../../../lib/math/commalg/invar_ring.sml) |

## Synopsis

```sml
structure InvarRing :> INVAR_RING
```

## Members

What each means is on [`INVAR_RING`](../sig/INVAR_RING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/INVAR_RING.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBasisSize : int, maxDegree : int, maxMatrixCols : int, maxMatrixRows : int, maxNnz : int, maxSPolys : int, maxTerms : int}` |
| datatype | [`group_action`](../sig/INVAR_RING.md#type-group_action) | `MatrixGroup` &#124; `PermGroup` &#124; `TorusAction` &#124; `SLAction` |
| type | [`hironaka`](../sig/INVAR_RING.md#type-hironaka) | `{irreducibleSecondary : 'a MPoly.mpoly list, isCohenMacaulay : bool, primary : 'a MPoly.mpoly list, secondary : 'a MPoly.mpoly list}` |
| type | [`invar_ring`](../sig/INVAR_RING.md#type-invar_ring) | *a type of its own* |
| val | [`algebraRelations`](../sig/INVAR_RING.md#val-algebrarelations) | `budget -> 'a invar_ring * 'a MPoly.mpoly list -> ({relations : 'a MPoly.mpoly list, spec : {vars : string vector}}, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`applyMatrix`](../sig/INVAR_RING.md#val-applymatrix) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a vector vector * 'a MPoly.mpoly -> 'a MPoly.mpoly` |
| val | [`applyPerm`](../sig/INVAR_RING.md#val-applyperm) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> Perm.t * 'a MPoly.mpoly -> 'a MPoly.mpoly` |
| val | [`derksenIdeal`](../sig/INVAR_RING.md#val-derksenideal) | `budget -> 'a invar_ring -> ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`fromGroupCtx`](../sig/INVAR_RING.md#val-fromgroupctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {vars : string vector} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b list * ('b -> 'a vector vector) -> 'a invar_ring` |
| val | [`fundamentalInvariants`](../sig/INVAR_RING.md#val-fundamentalinvariants) | `budget -> 'a invar_ring -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`groupOrderOpt`](../sig/INVAR_RING.md#val-grouporderopt) | `budget -> 'a invar_ring -> IntInf.int option` |
| val | [`init`](../sig/INVAR_RING.md#val-init) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {vars : string vector} * 'a group_action -> 'a invar_ring` |
| val | [`invariantsOfDegree`](../sig/INVAR_RING.md#val-invariantsofdegree) | `budget -> 'a invar_ring * int -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`isFiniteGroup`](../sig/INVAR_RING.md#val-isfinitegroup) | `'a invar_ring -> bool` |
| val | [`isInvariant`](../sig/INVAR_RING.md#val-isinvariant) | `'a invar_ring * 'a MPoly.mpoly -> bool` |
| val | [`isModular`](../sig/INVAR_RING.md#val-ismodular) | `budget -> 'a invar_ring -> bool` |
| val | [`molienSeries`](../sig/INVAR_RING.md#val-molienseries) | `budget -> 'a invar_ring -> (Rational.t RatFunc.rfrac, unit) MathError.decision` |
| val | [`primaryInvariants`](../sig/INVAR_RING.md#val-primaryinvariants) | `budget -> 'a invar_ring -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`reductiveInvariants`](../sig/INVAR_RING.md#val-reductiveinvariants) | `budget -> 'a invar_ring -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`reynoldsOperator`](../sig/INVAR_RING.md#val-reynoldsoperator) | `budget -> 'a invar_ring * 'a MPoly.mpoly -> ('a MPoly.mpoly, unit) MathError.decision` |
| val | [`secondaryInvariants`](../sig/INVAR_RING.md#val-secondaryinvariants) | `budget -> 'a invar_ring * 'a MPoly.mpoly list -> ('a hironaka, 'a MPoly.mpoly list) MathError.decision` |
| val | [`spec`](../sig/INVAR_RING.md#val-spec) | `'a invar_ring -> {vars : string vector}` |

---

<sub>Generated by runedoc from lib/math/commalg/invar\_ring.sml; do not edit.</sub>
