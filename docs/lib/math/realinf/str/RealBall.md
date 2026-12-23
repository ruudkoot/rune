# structure RealBall

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **RealBall**

|  |  |
| --- | --- |
| Signature | [`REAL_BALL`](../sig/REAL_BALL.md) |
| Status | required |
| Members | 81 |
| Tests | not listed |
| Source | [lib/math/realinf/real\_ball.sml](../../../../../lib/math/realinf/real_ball.sml) |

## Synopsis

```sml
structure RealBall :> REAL_BALL
```

## Members

What each means is on [`REAL_BALL`](../sig/REAL_BALL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`fmt_mode`](../sig/REAL_BALL.md#type-fmt_mode) | `FmtBall` &#124; `FmtMidpoint` &#124; `FmtInterval` |
| type | [`t`](../sig/REAL_BALL.md#type-t) | *a type of its own* |
| datatype | [`tri`](../sig/REAL_BALL.md#type-tri) | `SurelyTrue` &#124; `SurelyFalse` &#124; `Unknown` |
| val | [`abs`](../sig/REAL_BALL.md#val-abs) | `t -> t` |
| val | [`absAccuracyBits`](../sig/REAL_BALL.md#val-absaccuracybits) | `t -> int option` |
| val | [`add`](../sig/REAL_BALL.md#val-add) | `int -> t * t -> t` |
| val | [`addError`](../sig/REAL_BALL.md#val-adderror) | `t * Mag.t -> t` |
| val | [`addError2Exp`](../sig/REAL_BALL.md#val-adderror2exp) | `t * IntInf.int -> t` |
| val | [`cbrt`](../sig/REAL_BALL.md#val-cbrt) | `int -> t -> t` |
| val | [`ceil`](../sig/REAL_BALL.md#val-ceil) | `t -> IntInf.int option` |
| val | [`compare`](../sig/REAL_BALL.md#val-compare) | `t * t -> order option` |
| val | [`contains`](../sig/REAL_BALL.md#val-contains) | `t * t -> bool` |
| val | [`containsBigFloat`](../sig/REAL_BALL.md#val-containsbigfloat) | `t * BigFloat.t -> bool` |
| val | [`containsInt`](../sig/REAL_BALL.md#val-containsint) | `t * IntInf.int -> bool` |
| val | [`containsZero`](../sig/REAL_BALL.md#val-containszero) | `t -> bool` |
| val | [`divide`](../sig/REAL_BALL.md#val-divide) | `int -> t * t -> t` |
| val | [`eq`](../sig/REAL_BALL.md#val-eq) | `t * t -> tri` |
| val | [`floor`](../sig/REAL_BALL.md#val-floor) | `t -> IntInf.int option` |
| val | [`fma`](../sig/REAL_BALL.md#val-fma) | `int -> t * t * t -> t` |
| val | [`fromBigFloat`](../sig/REAL_BALL.md#val-frombigfloat) | `BigFloat.t -> t` |
| val | [`fromInt`](../sig/REAL_BALL.md#val-fromint) | `int -> t` |
| val | [`fromIntInf`](../sig/REAL_BALL.md#val-fromintinf) | `IntInf.int -> t` |
| val | [`fromInterval`](../sig/REAL_BALL.md#val-frominterval) | `int -> BigFloat.t * BigFloat.t -> t` |
| val | [`fromMidRad`](../sig/REAL_BALL.md#val-frommidrad) | `BigFloat.t * Mag.t -> t` |
| val | [`fromRational`](../sig/REAL_BALL.md#val-fromrational) | `int -> Rational.t -> t` |
| val | [`fromRealExact`](../sig/REAL_BALL.md#val-fromrealexact) | `real -> t` |
| val | [`fromString`](../sig/REAL_BALL.md#val-fromstring) | `int -> string -> t option` |
| val | [`ge`](../sig/REAL_BALL.md#val-ge) | `t * t -> tri` |
| val | [`gt`](../sig/REAL_BALL.md#val-gt) | `t * t -> tri` |
| val | [`hypot`](../sig/REAL_BALL.md#val-hypot) | `int -> t * t -> t` |
| val | [`indeterminate`](../sig/REAL_BALL.md#val-indeterminate) | `t` |
| val | [`intersect`](../sig/REAL_BALL.md#val-intersect) | `int -> t * t -> t option` |
| val | [`inv`](../sig/REAL_BALL.md#val-inv) | `int -> t -> t` |
| val | [`isExact`](../sig/REAL_BALL.md#val-isexact) | `t -> bool` |
| val | [`isFinite`](../sig/REAL_BALL.md#val-isfinite) | `t -> bool` |
| val | [`isNegative`](../sig/REAL_BALL.md#val-isnegative) | `t -> bool` |
| val | [`isNonNegative`](../sig/REAL_BALL.md#val-isnonnegative) | `t -> bool` |
| val | [`isNonPositive`](../sig/REAL_BALL.md#val-isnonpositive) | `t -> bool` |
| val | [`isNonzero`](../sig/REAL_BALL.md#val-isnonzero) | `t -> bool` |
| val | [`isPositive`](../sig/REAL_BALL.md#val-ispositive) | `t -> bool` |
| val | [`isZero`](../sig/REAL_BALL.md#val-iszero) | `t -> bool` |
| val | [`le`](../sig/REAL_BALL.md#val-le) | `t * t -> tri` |
| val | [`lower`](../sig/REAL_BALL.md#val-lower) | `int -> t -> BigFloat.t` |
| val | [`lt`](../sig/REAL_BALL.md#val-lt) | `t * t -> tri` |
| val | [`max`](../sig/REAL_BALL.md#val-max) | `int -> t * t -> t` |
| val | [`mid`](../sig/REAL_BALL.md#val-mid) | `t -> BigFloat.t` |
| val | [`min`](../sig/REAL_BALL.md#val-min) | `int -> t * t -> t` |
| val | [`mul`](../sig/REAL_BALL.md#val-mul) | `int -> t * t -> t` |
| val | [`mul2Exp`](../sig/REAL_BALL.md#val-mul2exp) | `t * IntInf.int -> t` |
| val | [`ne`](../sig/REAL_BALL.md#val-ne) | `t * t -> tri` |
| val | [`neg`](../sig/REAL_BALL.md#val-neg) | `t -> t` |
| val | [`negInf`](../sig/REAL_BALL.md#val-neginf) | `t` |
| val | [`negOne`](../sig/REAL_BALL.md#val-negone) | `t` |
| val | [`one`](../sig/REAL_BALL.md#val-one) | `t` |
| val | [`overlaps`](../sig/REAL_BALL.md#val-overlaps) | `t * t -> bool` |
| val | [`posInf`](../sig/REAL_BALL.md#val-posinf) | `t` |
| val | [`powInt`](../sig/REAL_BALL.md#val-powint) | `int -> t * IntInf.int -> t` |
| val | [`pretty`](../sig/REAL_BALL.md#val-pretty) | `int * t -> Compiler.pretty` |
| val | [`provablyGe`](../sig/REAL_BALL.md#val-provablyge) | `t * t -> bool` |
| val | [`provablyGt`](../sig/REAL_BALL.md#val-provablygt) | `t * t -> bool` |
| val | [`provablyLe`](../sig/REAL_BALL.md#val-provablyle) | `t * t -> bool` |
| val | [`provablyLt`](../sig/REAL_BALL.md#val-provablylt) | `t * t -> bool` |
| val | [`provablyNe`](../sig/REAL_BALL.md#val-provablyne) | `t * t -> bool` |
| val | [`rad`](../sig/REAL_BALL.md#val-rad) | `t -> Mag.t` |
| val | [`refine`](../sig/REAL_BALL.md#val-refine) | `{initPrec : int, maxPrec : int} -> (int -> t) -> (t -> bool) -> t option` |
| val | [`relAccuracyBits`](../sig/REAL_BALL.md#val-relaccuracybits) | `t -> int` |
| val | [`rootN`](../sig/REAL_BALL.md#val-rootn) | `int -> int * t -> t` |
| val | [`roundInt`](../sig/REAL_BALL.md#val-roundint) | `t -> IntInf.int option` |
| val | [`rsqrt`](../sig/REAL_BALL.md#val-rsqrt) | `int -> t -> t` |
| val | [`sqr`](../sig/REAL_BALL.md#val-sqr) | `int -> t -> t` |
| val | [`sqrt`](../sig/REAL_BALL.md#val-sqrt) | `int -> t -> t` |
| val | [`sub`](../sig/REAL_BALL.md#val-sub) | `int -> t * t -> t` |
| val | [`toBallString`](../sig/REAL_BALL.md#val-toballstring) | `int * t -> string` |
| val | [`toIntervalString`](../sig/REAL_BALL.md#val-tointervalstring) | `int * t -> string` |
| val | [`toReal`](../sig/REAL_BALL.md#val-toreal) | `t -> real` |
| val | [`toString`](../sig/REAL_BALL.md#val-tostring) | `{digits : int, mode : fmt_mode} -> t -> string` |
| val | [`trim`](../sig/REAL_BALL.md#val-trim) | `t -> t` |
| val | [`trunc`](../sig/REAL_BALL.md#val-trunc) | `t -> IntInf.int option` |
| val | [`union`](../sig/REAL_BALL.md#val-union) | `int -> t * t -> t` |
| val | [`upper`](../sig/REAL_BALL.md#val-upper) | `int -> t -> BigFloat.t` |
| val | [`zero`](../sig/REAL_BALL.md#val-zero) | `t` |

---

<sub>Generated by runedoc from lib/math/realinf/real\_ball.sml; do not edit.</sub>
