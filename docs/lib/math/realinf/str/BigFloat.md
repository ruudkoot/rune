# structure BigFloat

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **BigFloat**

|  |  |
| --- | --- |
| Signature | [`BIG_FLOAT`](../sig/BIG_FLOAT.md) |
| Status | required |
| Members | 59 |
| Tests | not listed |
| Source | [lib/math/realinf/big\_float.sml](../../../../../lib/math/realinf/big_float.sml) |

## Synopsis

```sml
structure BigFloat :> BIG_FLOAT
```

## Members

What each means is on [`BIG_FLOAT`](../sig/BIG_FLOAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`class`](../sig/BIG_FLOAT.md#type-class) | `ClassZero` &#124; `ClassFinite` &#124; `ClassPosInf` &#124; `ClassNegInf` &#124; `ClassNan` |
| datatype | [`rounding`](../sig/BIG_FLOAT.md#type-rounding) | `ToNearestEven` &#124; `ToPosInf` &#124; `ToNegInf` &#124; `ToZero` &#124; `AwayFromZero` |
| type | [`t`](../sig/BIG_FLOAT.md#type-t) | *a type of its own* |
| exception | [`BudgetError`](../sig/BIG_FLOAT.md#exn-budgeterror) | `of string` |
| val | [`abs`](../sig/BIG_FLOAT.md#val-abs) | `t -> t` |
| val | [`add`](../sig/BIG_FLOAT.md#val-add) | `int * rounding * t * t -> t` |
| val | [`bitLength`](../sig/BIG_FLOAT.md#val-bitlength) | `t -> int` |
| val | [`ceil`](../sig/BIG_FLOAT.md#val-ceil) | `t -> IntInf.int` |
| val | [`classOf`](../sig/BIG_FLOAT.md#val-classof) | `t -> class` |
| val | [`compare`](../sig/BIG_FLOAT.md#val-compare) | `t * t -> order` |
| val | [`divide`](../sig/BIG_FLOAT.md#val-divide) | `int * rounding * t * t -> t` |
| val | [`equal`](../sig/BIG_FLOAT.md#val-equal) | `t * t -> bool` |
| val | [`floor`](../sig/BIG_FLOAT.md#val-floor) | `t -> IntInf.int` |
| val | [`fma`](../sig/BIG_FLOAT.md#val-fma) | `int * rounding * t * t * t -> t` |
| val | [`from2Exp`](../sig/BIG_FLOAT.md#val-from2exp) | `IntInf.int -> t` |
| val | [`fromInt`](../sig/BIG_FLOAT.md#val-fromint) | `int -> t` |
| val | [`fromIntInf`](../sig/BIG_FLOAT.md#val-fromintinf) | `IntInf.int -> t` |
| val | [`fromManExp`](../sig/BIG_FLOAT.md#val-frommanexp) | `IntInf.int * IntInf.int -> t` |
| val | [`fromRational`](../sig/BIG_FLOAT.md#val-fromrational) | `int * rounding * Rational.t -> t` |
| val | [`fromRealExact`](../sig/BIG_FLOAT.md#val-fromrealexact) | `real -> t` |
| val | [`fromString`](../sig/BIG_FLOAT.md#val-fromstring) | `int * rounding * string -> t option` |
| val | [`ge`](../sig/BIG_FLOAT.md#val-ge) | `t * t -> bool` |
| val | [`gt`](../sig/BIG_FLOAT.md#val-gt) | `t * t -> bool` |
| val | [`inv`](../sig/BIG_FLOAT.md#val-inv) | `int * rounding * t -> t` |
| val | [`isFinite`](../sig/BIG_FLOAT.md#val-isfinite) | `t -> bool` |
| val | [`isInf`](../sig/BIG_FLOAT.md#val-isinf) | `t -> bool` |
| val | [`isNan`](../sig/BIG_FLOAT.md#val-isnan) | `t -> bool` |
| val | [`isZero`](../sig/BIG_FLOAT.md#val-iszero) | `t -> bool` |
| val | [`le`](../sig/BIG_FLOAT.md#val-le) | `t * t -> bool` |
| val | [`lt`](../sig/BIG_FLOAT.md#val-lt) | `t * t -> bool` |
| val | [`magLower`](../sig/BIG_FLOAT.md#val-maglower) | `t -> Mag.t` |
| val | [`magUpper`](../sig/BIG_FLOAT.md#val-magupper) | `t -> Mag.t` |
| val | [`max`](../sig/BIG_FLOAT.md#val-max) | `t * t -> t` |
| val | [`maxExpBits`](../sig/BIG_FLOAT.md#val-maxexpbits) | `IntInf.int` |
| val | [`maxPrecBits`](../sig/BIG_FLOAT.md#val-maxprecbits) | `int` |
| val | [`min`](../sig/BIG_FLOAT.md#val-min) | `t * t -> t` |
| val | [`mul`](../sig/BIG_FLOAT.md#val-mul) | `int * rounding * t * t -> t` |
| val | [`mul2Exp`](../sig/BIG_FLOAT.md#val-mul2exp) | `t * IntInf.int -> t` |
| val | [`nan`](../sig/BIG_FLOAT.md#val-nan) | `t` |
| val | [`neg`](../sig/BIG_FLOAT.md#val-neg) | `t -> t` |
| val | [`negInf`](../sig/BIG_FLOAT.md#val-neginf) | `t` |
| val | [`negOne`](../sig/BIG_FLOAT.md#val-negone) | `t` |
| val | [`one`](../sig/BIG_FLOAT.md#val-one) | `t` |
| val | [`posInf`](../sig/BIG_FLOAT.md#val-posinf) | `t` |
| val | [`pretty`](../sig/BIG_FLOAT.md#val-pretty) | `int * t -> Compiler.pretty` |
| val | [`round`](../sig/BIG_FLOAT.md#val-round) | `int * rounding * t -> t` |
| val | [`roundInt`](../sig/BIG_FLOAT.md#val-roundint) | `t -> IntInf.int` |
| val | [`same`](../sig/BIG_FLOAT.md#val-same) | `t * t -> bool` |
| val | [`sign`](../sig/BIG_FLOAT.md#val-sign) | `t -> int` |
| val | [`sqr`](../sig/BIG_FLOAT.md#val-sqr) | `int * rounding * t -> t` |
| val | [`sqrt`](../sig/BIG_FLOAT.md#val-sqrt) | `int * rounding * t -> t` |
| val | [`sub`](../sig/BIG_FLOAT.md#val-sub) | `int * rounding * t * t -> t` |
| val | [`toDecimalString`](../sig/BIG_FLOAT.md#val-todecimalstring) | `int * rounding * t -> string` |
| val | [`toHexString`](../sig/BIG_FLOAT.md#val-tohexstring) | `t -> string` |
| val | [`toManExp`](../sig/BIG_FLOAT.md#val-tomanexp) | `t -> {exp : IntInf.int, man : IntInf.int} option` |
| val | [`toRational`](../sig/BIG_FLOAT.md#val-torational) | `t -> Rational.t option` |
| val | [`toReal`](../sig/BIG_FLOAT.md#val-toreal) | `rounding * t -> real` |
| val | [`trunc`](../sig/BIG_FLOAT.md#val-trunc) | `t -> IntInf.int` |
| val | [`zero`](../sig/BIG_FLOAT.md#val-zero) | `t` |

---

<sub>Generated by runedoc from lib/math/realinf/big\_float.sml; do not edit.</sub>
