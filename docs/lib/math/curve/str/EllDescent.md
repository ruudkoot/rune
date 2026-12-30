# structure EllDescent

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **EllDescent**

|  |  |
| --- | --- |
| Signature | [`ELL_DESCENT`](../sig/ELL_DESCENT.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/math/curve/ell\_descent.sml](../../../../../lib/math/curve/ell_descent.sml) |

## Synopsis

```sml
structure EllDescent :> ELL_DESCENT
```

## Members

What each means is on [`ELL_DESCENT`](../sig/ELL_DESCENT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`binary_quartic`](../sig/ELL_DESCENT.md#type-binary_quartic) | `{a : Rational.t, b : Rational.t, c : Rational.t, d : Rational.t, e : Rational.t}` |
| type | [`cassels_tate_result`](../sig/ELL_DESCENT.md#type-cassels_tate_result) | `{adjustedRankUpper : int, generators : IntInf.int list, matrix : IntMat.t, pairingRank : int, sha2LowerDim : int}` |
| type | [`eight_descent_result`](../sig/ELL_DESCENT.md#type-eight_descent_result) | `{proven : bool, rankUpper : int, selmer8Bound : int, sha4LowerDim : int}` |
| type | [`four_descent_result`](../sig/ELL_DESCENT.md#type-four_descent_result) | `{coverings : quadric_intersection list, obstructedCount : int, pointsFound : Rational.t Ell.point list, rankUpper : int, selmer4Dim : int}` |
| type | [`group_ff_result`](../sig/ELL_DESCENT.md#type-group_ff_result) | `{gens : FiniteField.elt Ell.point list, group : {freeRank : int, invariants : IntInf.int list}, order : IntInf.int}` |
| type | [`integral_points_result`](../sig/ELL_DESCENT.md#type-integral_points_result) | `{coeffBound : IntInf.int, generators : Rational.t Ell.point list, points : Rational.t Ell.point list, proven : bool}` |
| type | [`isogeny_graph_result`](../sig/ELL_DESCENT.md#type-isogeny_graph_result) | `{craterSize : int, curves : {a1 : FiniteField.elt, a2 : FiniteField.elt, a3 : FiniteField.elt, a4 : FiniteField.elt, a6 : FiniteField.elt} vector, edges : (int * int * int) list, ell : int, isOrdinary : bool, jInvariants : FiniteField.elt vector, volcanoDepth : int}` |
| type | [`lmfdb_entry`](../sig/ELL_DESCENT.md#type-lmfdb_entry) | `{conductor : IntInf.int, generators : Rational.t Ell.point list, label : string, model : {a1 : Rational.t, a2 : Rational.t, a3 : Rational.t, a4 : Rational.t, a6 : Rational.t}, rank : int, shaOrder : int}` |
| type | [`lmfdb_hook`](../sig/ELL_DESCENT.md#type-lmfdb_hook) | `string -> lmfdb_entry option` |
| type | [`quadric_intersection`](../sig/ELL_DESCENT.md#type-quadric_intersection) | `{q1 : RatMat.t, q2 : RatMat.t}` |
| type | [`saturation_result`](../sig/ELL_DESCENT.md#type-saturation_result) | `{boundUsed : int, generators : Rational.t Ell.point list, index : IntInf.int, regulator : RealBall.t}` |
| type | [`small_char_result`](../sig/ELL_DESCENT.md#type-small_char_result) | `{isOrdinary : bool, method : string, order : IntInf.int, trace : IntInf.int}` |
| type | [`ternary_cubic`](../sig/ELL_DESCENT.md#type-ternary_cubic) | `{a : Rational.t, a2 : Rational.t, a3 : Rational.t, b : Rational.t, b1 : Rational.t, b3 : Rational.t, c : Rational.t, c1 : Rational.t, c2 : Rational.t, m : Rational.t}` |
| type | [`three_descent_result`](../sig/ELL_DESCENT.md#type-three_descent_result) | `{coverings : ternary_cubic list, hasThreeIsogeny : bool, pointsFound : Rational.t Ell.point list, rankUpper : int, selmer3Dim : int, threeTorsionDim : int}` |
| type | [`two_descent_result`](../sig/ELL_DESCENT.md#type-two_descent_result) | `{coverings : binary_quartic list, hasTwoTorsion : bool, pointsFound : Rational.t Ell.point list, rankUpper : int, selmer2Dim : int, selmerElements : IntInf.int list, twoTorsionDim : int}` |
| type | [`two_isogeny_result`](../sig/ELL_DESCENT.md#type-two_isogeny_result) | `{coveringsPhi : binary_quartic list, coveringsPhiHat : binary_quartic list, dualCurve : Ell.curve_q, pointsFound : Rational.t Ell.point list, rankUpper : int, selmerPhi : IntInf.int list, selmerPhiHat : IntInf.int list}` |
| val | [`abelianGroupFF`](../sig/ELL_DESCENT.md#val-abeliangroupff) | `FiniteField.field * {a1 : FiniteField.elt, a2 : FiniteField.elt, a3 : FiniteField.elt, a4 : FiniteField.elt, a6 : FiniteField.elt} -> group_ff_result` |
| val | [`casselsTateMatrix`](../sig/ELL_DESCENT.md#val-casselstatematrix) | `Ell.curve_q -> cassels_tate_result` |
| val | [`casselsTatePairing`](../sig/ELL_DESCENT.md#val-casselstatepairing) | `Ell.curve_q * IntInf.int * IntInf.int -> int` |
| val | [`eightDescent`](../sig/ELL_DESCENT.md#val-eightdescent) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * Ell.curve_q -> (eight_descent_result, int) MathError.decision` |
| val | [`evalBinaryQuartic`](../sig/ELL_DESCENT.md#val-evalbinaryquartic) | `binary_quartic * Rational.t * Rational.t -> Rational.t` |
| val | [`evalTernaryCubic`](../sig/ELL_DESCENT.md#val-evalternarycubic) | `ternary_cubic * Rational.t * Rational.t * Rational.t -> Rational.t` |
| val | [`fourDescent`](../sig/ELL_DESCENT.md#val-fourdescent) | `Ell.curve_q -> four_descent_result` |
| val | [`heegnerPoint`](../sig/ELL_DESCENT.md#val-heegnerpoint) | `int * Ell.curve_q -> Rational.t Ell.point option` |
| val | [`integralPoints`](../sig/ELL_DESCENT.md#val-integralpoints) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * Ell.curve_q * Rational.t Ell.point list option -> (integral_points_result, Rational.t Ell.point list) MathError.decision` |
| val | [`isLocallySolubleQuartic`](../sig/ELL_DESCENT.md#val-islocallysolublequartic) | `binary_quartic -> bool` |
| val | [`isogenyGraph`](../sig/ELL_DESCENT.md#val-isogenygraph) | `FiniteField.field * {a1 : FiniteField.elt, a2 : FiniteField.elt, a3 : FiniteField.elt, a4 : FiniteField.elt, a6 : FiniteField.elt} * int * int -> isogeny_graph_result` |
| val | [`lookupCurve`](../sig/ELL_DESCENT.md#val-lookupcurve) | `lmfdb_hook option * string -> lmfdb_entry option` |
| val | [`sIntegralPoints`](../sig/ELL_DESCENT.md#val-sintegralpoints) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * Ell.curve_q * IntInf.int list * Rational.t Ell.point list option -> (integral_points_result, Rational.t Ell.point list) MathError.decision` |
| val | [`satohAgmOrder`](../sig/ELL_DESCENT.md#val-satohagmorder) | `FiniteField.field * {a1 : FiniteField.elt, a2 : FiniteField.elt, a3 : FiniteField.elt, a4 : FiniteField.elt, a6 : FiniteField.elt} -> small_char_result` |
| val | [`saturate`](../sig/ELL_DESCENT.md#val-saturate) | `Ell.curve_q * Rational.t Ell.point list * int -> saturation_result` |
| val | [`threeDescent`](../sig/ELL_DESCENT.md#val-threedescent) | `Ell.curve_q -> three_descent_result` |
| val | [`twoDescent`](../sig/ELL_DESCENT.md#val-twodescent) | `Ell.curve_q -> two_descent_result` |
| val | [`twoIsogenyDescent`](../sig/ELL_DESCENT.md#val-twoisogenydescent) | `Ell.curve_q -> two_isogeny_result option` |

---

<sub>Generated by runedoc from lib/math/curve/ell\_descent.sml; do not edit.</sub>
