# structure OpenTypeMath

[OpenType and TrueType Fonts](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **OpenTypeMath**

|  |  |
| --- | --- |
| Signature | [`OPENTYPE_MATH`](../sig/OPENTYPE_MATH.md) |
| Status | required |
| Members | 20 |
| Tests | not listed |
| Source | [lib/opentype/opentype\_math.sml](../../../../lib/opentype/opentype_math.sml) |

## Synopsis

```sml
structure OpenTypeMath :> OPENTYPE_MATH
```

ISO/IEC 14496-22 section 6.3.6 OpenType MATH table reader and binary
encoder, shared by lib/font and lib/mathml (docs/plans/lib/mathml.md, M1).

## Members

What each means is on [`OPENTYPE_MATH`](../sig/OPENTYPE_MATH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`glyph_assembly`](../sig/OPENTYPE_MATH.md#type-glyph_assembly) | `{italicsCorrection : int, parts : glyph_part list}` |
| type | [`glyph_construction`](../sig/OPENTYPE_MATH.md#type-glyph_construction) | `{assembly : glyph_assembly option, variants : glyph_variant list}` |
| type | [`glyph_part`](../sig/OPENTYPE_MATH.md#type-glyph_part) | `{endConnectorLength : int, fullAdvance : int, glyph : int, isExtender : bool, startConnectorLength : int}` |
| type | [`glyph_variant`](../sig/OPENTYPE_MATH.md#type-glyph_variant) | `{advanceMeasurement : int, variantGlyph : int}` |
| type | [`math_constants`](../sig/OPENTYPE_MATH.md#type-math_constants) | `{accentBaseHeight : int, axisHeight : int, delimitedSubFormulaMinHeight : int, displayOperatorMinHeight : int, flattenedAccentBaseHeight : int, fractionDenomDisplayStyleGapMin : int, fractionDenominatorDisplayStyleShiftDown : int, fractionDenominatorGapMin : int, fractionDenominatorShiftDown : int, fractionNumDisplayStyleGapMin : int, fractionNumeratorDisplayStyleShiftUp : int, fractionNumeratorGapMin : int, fractionNumeratorShiftUp : int, fractionRuleThickness : int, lowerLimitBaselineDropMin : int, lowerLimitGapMin : int, mathLeading : int, overbarExtraAscender : int, overbarRuleThickness : int, overbarVerticalGap : int, radicalDegreeBottomRaisePercent : int, radicalDisplayStyleVerticalGap : int, radicalExtraAscender : int, radicalKernAfterDegree : int, radicalKernBeforeDegree : int, radicalRuleThickness : int, radicalVerticalGap : int, scriptPercentScaleDown : int, scriptScriptPercentScaleDown : int, skewedFractionHorizontalGap : int, skewedFractionVerticalGap : int, spaceAfterScript : int, stackBottomDisplayStyleShiftDown : int, stackBottomShiftDown : int, stackDisplayStyleGapMin : int, stackGapMin : int, stackTopDisplayStyleShiftUp : int, stackTopShiftUp : int, stretchStackBottomShiftDown : int, stretchStackGapAboveMin : int, stretchStackGapBelowMin : int, stretchStackTopShiftUp : int, subSuperscriptGapMin : int, subscriptBaselineDropMin : int, subscriptShiftDown : int, subscriptTopMax : int, superscriptBaselineDropMax : int, superscriptBottomMaxWithSubscript : int, superscriptBottomMin : int, superscriptShiftUp : int, superscriptShiftUpCramped : int, underbarExtraDescender : int, underbarRuleThickness : int, underbarVerticalGap : int, upperLimitBaselineRiseMin : int, upperLimitGapMin : int}` |
| datatype | [`math_kern_corner`](../sig/OPENTYPE_MATH.md#type-math_kern_corner) | `KernTopRight` &#124; `KernTopLeft` &#124; `KernBottomRight` &#124; `KernBottomLeft` |
| type | [`math_table`](../sig/OPENTYPE_MATH.md#type-math_table) | `{constants : math_constants, glyphInfoOff : int, minConnectorOverlap : int, raw : Word8Vector.vector option, variantsOff : int}` |
| val | [`buildMathTable`](../sig/OPENTYPE_MATH.md#val-buildmathtable) | `{constants : math_constants, italicsCorrections : (int * int) list, minConnectorOverlap : int, topAccents : (int * int) list, vertVariants : (int * (int * int) list * (int * int * int * int * bool) list) list} -> Word8Vector.vector` |
| val | [`constants`](../sig/OPENTYPE_MATH.md#val-constants) | `math_table -> math_constants` |
| val | [`construction`](../sig/OPENTYPE_MATH.md#val-construction) | `math_table * bool * int -> glyph_construction option` |
| val | [`fallbackConstants`](../sig/OPENTYPE_MATH.md#val-fallbackconstants) | `int -> math_constants` |
| val | [`hasMathTable`](../sig/OPENTYPE_MATH.md#val-hasmathtable) | `OpenType.font -> bool` |
| val | [`horizontalConstruction`](../sig/OPENTYPE_MATH.md#val-horizontalconstruction) | `math_table * int -> glyph_construction option` |
| val | [`isExtendedShape`](../sig/OPENTYPE_MATH.md#val-isextendedshape) | `math_table * int -> bool` |
| val | [`italicCorrection`](../sig/OPENTYPE_MATH.md#val-italiccorrection) | `math_table * int -> int option` |
| val | [`kern`](../sig/OPENTYPE_MATH.md#val-kern) | `math_table * int * math_kern_corner * int -> int` |
| val | [`minConnectorOverlap`](../sig/OPENTYPE_MATH.md#val-minconnectoroverlap) | `math_table -> int` |
| val | [`readMathTable`](../sig/OPENTYPE_MATH.md#val-readmathtable) | `OpenType.font -> math_table` |
| val | [`topAccentAttachment`](../sig/OPENTYPE_MATH.md#val-topaccentattachment) | `math_table * int -> int option` |
| val | [`verticalConstruction`](../sig/OPENTYPE_MATH.md#val-verticalconstruction) | `math_table * int -> glyph_construction option` |

---

<sub>Generated by runedoc from lib/opentype/opentype\_math.sml; do not edit.</sub>
