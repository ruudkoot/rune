# structure Hyperell

[Elliptic &amp; Hyperelliptic Curves](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Hyperell**

|  |  |
| --- | --- |
| Signature | [`HYPERELL`](../sig/HYPERELL.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/math/curve/hyperell.sml](../../../../../lib/math/curve/hyperell.sml) |

## Synopsis

```sml
structure Hyperell :> HYPERELL
```

## Members

What each means is on [`HYPERELL`](../sig/HYPERELL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`change`](../sig/HYPERELL.md#type-change) | `{e : 'a, h : 'a vector, m00 : 'a, m01 : 'a, m10 : 'a, m11 : 'a}` |
| type | [`curve`](../sig/HYPERELL.md#type-curve) | `{p : 'a vector, q : 'a vector}` |
| type | [`genus2_red`](../sig/HYPERELL.md#type-genus2_red) | `{conductor : IntInf.int, conductorFactor : {factors : (IntInf.int * int) list, provenance : MathError.provenance, sign : int}, localTypes : (IntInf.int * string * string) list, minimalModel : Rational.t curve}` |
| type | [`igusa_invs`](../sig/HYPERELL.md#type-igusa_invs) | `{j10 : Rational.t, j2 : Rational.t, j4 : Rational.t, j6 : Rational.t, j8 : Rational.t}` |
| datatype | [`point`](../sig/HYPERELL.md#type-point) | `InfPlus` &#124; `InfMinus` &#124; `Affine` |
| val | [`auto`](../sig/HYPERELL.md#val-auto) | `Rational.t curve -> Rational.t change list` |
| val | [`changeComposeCtx`](../sig/HYPERELL.md#val-changecomposectx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change * 'a change -> 'a change` |
| val | [`changeCurveCtx`](../sig/HYPERELL.md#val-changecurvectx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a change -> 'a curve` |
| val | [`changeInvertCtx`](../sig/HYPERELL.md#val-changeinvertctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change -> 'a change` |
| val | [`changePointCtx`](../sig/HYPERELL.md#val-changepointctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a point * 'a change -> 'a point` |
| val | [`changePointInvCtx`](../sig/HYPERELL.md#val-changepointinvctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a point * 'a change -> 'a point` |
| val | [`charPoly`](../sig/HYPERELL.md#val-charpoly) | `Rational.t curve * IntInf.int -> IntPoly.t` |
| val | [`discQ`](../sig/HYPERELL.md#val-discq) | `Rational.t curve -> Rational.t` |
| val | [`extremalModels`](../sig/HYPERELL.md#val-extremalmodels) | `Rational.t curve * IntInf.int -> (Rational.t curve * Rational.t change) list` |
| val | [`genus`](../sig/HYPERELL.md#val-genus) | `'a curve -> int` |
| val | [`genus2CharPoly`](../sig/HYPERELL.md#val-genus2charpoly) | `Rational.t curve * IntInf.int -> IntPoly.t` |
| val | [`genus2Igusa`](../sig/HYPERELL.md#val-genus2igusa) | `Rational.t curve -> igusa_invs` |
| val | [`genus2Red`](../sig/HYPERELL.md#val-genus2red) | `Rational.t curve * IntInf.int option -> genus2_red` |
| val | [`isIsom`](../sig/HYPERELL.md#val-isisom) | `Rational.t curve * Rational.t curve -> Rational.t change list` |
| val | [`isOnCurveCtx`](../sig/HYPERELL.md#val-isoncurvectx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a point -> bool` |
| val | [`minimalDisc`](../sig/HYPERELL.md#val-minimaldisc) | `Rational.t curve -> IntInf.int` |
| val | [`minimalModel`](../sig/HYPERELL.md#val-minimalmodel) | `Rational.t curve -> Rational.t curve * Rational.t change` |
| val | [`ordinateQ`](../sig/HYPERELL.md#val-ordinateq) | `Rational.t curve * Rational.t -> Rational.t list` |
| val | [`padicFrobenius`](../sig/HYPERELL.md#val-padicfrobenius) | `Rational.t curve * IntInf.int * int -> Padic.t vector vector` |
| val | [`periods`](../sig/HYPERELL.md#val-periods) | `int -> ComplexBall.t curve -> BallLinAlg.complex_mat` |
| val | [`ratPoints`](../sig/HYPERELL.md#val-ratpoints) | `Rational.t curve * IntInf.int -> Rational.t point list` |
| val | [`red`](../sig/HYPERELL.md#val-red) | `Rational.t curve -> Rational.t curve * Rational.t change` |

---

<sub>Generated by runedoc from lib/math/curve/hyperell.sml; do not edit.</sub>
