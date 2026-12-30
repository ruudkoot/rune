# structure Unit

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **Unit**

|  |  |
| --- | --- |
| Signature | [`UNIT`](../sig/UNIT.md) |
| Status | required |
| Members | 56 |
| Tests | not listed |
| Source | [lib/units/unit.sml](../../../../lib/units/unit.sml) |

## Synopsis

```sml
structure Unit :> UNIT
```

Physical unit values with exact symbolic and empirical conversion factors.

Supports `(Rational.t * pi^p)` and measured conversion factors, SI/IEC
prefixes, compound unit terms, affine offset scales, logarithmic scales,
and UCUM special non-linear scale transforms.

## Members

What each means is on [`UNIT`](../sig/UNIT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`factor`](../sig/UNIT.md#type-factor) | `ExactFactor` &#124; `MeasuredFactor` |
| type | [`prefix`](../sig/UNIT.md#type-prefix) | `{base : int, exponent : int, name : string, symbol : string, ucumCode : string, unicodeSymbol : string}` |
| datatype | [`scale`](../sig/UNIT.md#type-scale) | `ScaleLinear` &#124; `ScaleAffine` &#124; `ScaleLog` &#124; `ScaleSpecial` |
| type | [`t`](../sig/UNIT.md#type-t) | *a type of its own* |
| type | [`term`](../sig/UNIT.md#type-term) | `{exp : Rational.t, prefix : prefix option, symbol : string}` |
| val | [`baseUnit`](../sig/UNIT.md#val-baseunit) | `{dim : Dimension.t, name : string, symbol : string} -> t` |
| val | [`compare`](../sig/UNIT.md#val-compare) | `t * t -> order` |
| val | [`deltaOf`](../sig/UNIT.md#val-deltaof) | `t -> t` |
| val | [`derived`](../sig/UNIT.md#val-derived) | `{dim : Dimension.t, factor : factor, name : string, symbol : string} -> t` |
| val | [`dimension`](../sig/UNIT.md#val-dimension) | `t -> Dimension.t` |
| val | [`dimensionless`](../sig/UNIT.md#val-dimensionless) | `t` |
| val | [`divOp`](../sig/UNIT.md#val-divop) | `t * t -> t` |
| val | [`factor`](../sig/UNIT.md#val-factor) | `t -> factor` |
| val | [`factorDiv`](../sig/UNIT.md#val-factordiv) | `factor * factor -> factor` |
| val | [`factorFromInt`](../sig/UNIT.md#val-factorfromint) | `int -> factor` |
| val | [`factorFromPi`](../sig/UNIT.md#val-factorfrompi) | `Rational.t * Rational.t -> factor` |
| val | [`factorFromRational`](../sig/UNIT.md#val-factorfromrational) | `Rational.t -> factor` |
| val | [`factorInv`](../sig/UNIT.md#val-factorinv) | `factor -> factor` |
| val | [`factorIsExact`](../sig/UNIT.md#val-factorisexact) | `factor -> bool` |
| val | [`factorMeasured`](../sig/UNIT.md#val-factormeasured) | `real * real -> factor` |
| val | [`factorMul`](../sig/UNIT.md#val-factormul) | `factor * factor -> factor` |
| val | [`factorOne`](../sig/UNIT.md#val-factorone) | `factor` |
| val | [`factorPow`](../sig/UNIT.md#val-factorpow) | `factor * int -> factor` |
| val | [`factorPowRat`](../sig/UNIT.md#val-factorpowrat) | `factor * Rational.t -> factor` |
| val | [`factorStdUnc`](../sig/UNIT.md#val-factorstdunc) | `factor -> real` |
| val | [`factorToRationalOpt`](../sig/UNIT.md#val-factortorationalopt) | `factor -> Rational.t option` |
| val | [`factorToReal`](../sig/UNIT.md#val-factortoreal) | `factor -> real` |
| val | [`iecPrefixes`](../sig/UNIT.md#val-iecprefixes) | `prefix list` |
| val | [`inv`](../sig/UNIT.md#val-inv) | `t -> t` |
| val | [`isAffine`](../sig/UNIT.md#val-isaffine) | `t -> bool` |
| val | [`isCompatible`](../sig/UNIT.md#val-iscompatible) | `t * t -> bool` |
| val | [`isCompatibleWith`](../sig/UNIT.md#val-iscompatiblewith) | `Dimension.kind_policy -> t * t -> bool` |
| val | [`isDimensionless`](../sig/UNIT.md#val-isdimensionless) | `t -> bool` |
| val | [`isLinear`](../sig/UNIT.md#val-islinear) | `t -> bool` |
| val | [`isLog`](../sig/UNIT.md#val-islog) | `t -> bool` |
| val | [`isSpecial`](../sig/UNIT.md#val-isspecial) | `t -> bool` |
| val | [`kind`](../sig/UNIT.md#val-kind) | `t -> Dimension.quantity_kind` |
| val | [`lookupPrefix`](../sig/UNIT.md#val-lookupprefix) | `string -> prefix option` |
| val | [`mul`](../sig/UNIT.md#val-mul) | `t * t -> t` |
| val | [`name`](../sig/UNIT.md#val-name) | `t -> string` |
| val | [`pow`](../sig/UNIT.md#val-pow) | `t * int -> t` |
| val | [`powRat`](../sig/UNIT.md#val-powrat) | `t * Rational.t -> t` |
| val | [`powRatWith`](../sig/UNIT.md#val-powratwith) | `{maxDefinitionLines : int, maxDepth : int, maxExponentDen : int, maxExponentNum : int, maxFactorBits : int, maxInputBytes : int, maxPiVars : int, maxRegistryUnits : int, maxTerms : int, maxTokens : int, maxVecLen : int} -> t * Rational.t -> t` |
| val | [`prefixFactor`](../sig/UNIT.md#val-prefixfactor) | `prefix -> Rational.t` |
| val | [`sameMagnitude`](../sig/UNIT.md#val-samemagnitude) | `t * t -> bool` |
| val | [`sameUnit`](../sig/UNIT.md#val-sameunit) | `t * t -> bool` |
| val | [`scale`](../sig/UNIT.md#val-scale) | `t -> scale` |
| val | [`siPrefixes`](../sig/UNIT.md#val-siprefixes) | `prefix list` |
| val | [`stripKind`](../sig/UNIT.md#val-stripkind) | `t -> t` |
| val | [`symbol`](../sig/UNIT.md#val-symbol) | `t -> string` |
| val | [`terms`](../sig/UNIT.md#val-terms) | `t -> term list` |
| val | [`withAffine`](../sig/UNIT.md#val-withaffine) | `{dim : Dimension.t, factor : factor, name : string, offset : factor, symbol : string} -> t` |
| val | [`withKind`](../sig/UNIT.md#val-withkind) | `Dimension.quantity_kind * t -> t` |
| val | [`withLog`](../sig/UNIT.md#val-withlog) | `{base : real, dim : Dimension.t, multiplier : real, name : string, refFactor : factor, symbol : string} -> t` |
| val | [`withPrefix`](../sig/UNIT.md#val-withprefix) | `prefix * t -> t` |
| val | [`withSpecial`](../sig/UNIT.md#val-withspecial) | `{dim : Dimension.t, fromLinear : real -> real, id : string, name : string, symbol : string, toLinear : real -> real} -> t` |

---

<sub>Generated by runedoc from lib/units/unit.sml; do not edit.</sub>
