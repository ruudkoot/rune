# signature OPENTYPE_MATH

[OpenType and TrueType Fonts](../README.md) &rsaquo; Graphics &rsaquo; **OPENTYPE_MATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/opentype/opentype\_math\_sig.sml](../../../../lib/opentype/opentype_math_sig.sml) |

## Synopsis

```sml
signature OPENTYPE_MATH
structure OpenTypeMath :> OPENTYPE_MATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpenTypeMath`](../str/OpenTypeMath.md) | ISO/IEC 14496-22 section 6.3.6 OpenType MATH table reader and binary encoder, shared by lib/font and lib/mathml (docs/plans/lib/mathml.md, M1). | [lib/opentype/opentype\_math.sml](../../../../lib/opentype/opentype_math.sml) |

ISO/IEC 14496-22 section 6.3.6 OpenType [`MATH`](../../basis/sig/MATH.md) table reader and binary
builder: all 56 `MathConstants`, `MathItalicsCorrectionInfo`,
`MathTopAccentAttachment`, `ExtendedShapeCoverage`, 4-corner `MathKernInfo`,
and vertical/horizontal `MathVariants` glyph variants &amp; multi-part
assemblies.

## Interface

<pre>
signature OPENTYPE_MATH =
sig
  type <a href="#type-math_constants">math_constants</a> = {
    <a href="#fld-math_constants.scriptpercentscaledown">scriptPercentScaleDown</a> : int,
    <a href="#fld-math_constants.scriptscriptpercentscaledown">scriptScriptPercentScaleDown</a> : int,
    <a href="#fld-math_constants.delimitedsubformulaminheight">delimitedSubFormulaMinHeight</a> : int,
    <a href="#fld-math_constants.displayoperatorminheight">displayOperatorMinHeight</a> : int,
    <a href="#fld-math_constants.mathleading">mathLeading</a> : int,
    <a href="#fld-math_constants.axisheight">axisHeight</a> : int,
    <a href="#fld-math_constants.accentbaseheight">accentBaseHeight</a> : int,
    <a href="#fld-math_constants.flattenedaccentbaseheight">flattenedAccentBaseHeight</a> : int,
    <a href="#fld-math_constants.subscriptshiftdown">subscriptShiftDown</a> : int,
    <a href="#fld-math_constants.subscripttopmax">subscriptTopMax</a> : int,
    <a href="#fld-math_constants.subscriptbaselinedropmin">subscriptBaselineDropMin</a> : int,
    <a href="#fld-math_constants.superscriptshiftup">superscriptShiftUp</a> : int,
    <a href="#fld-math_constants.superscriptshiftupcramped">superscriptShiftUpCramped</a> : int,
    <a href="#fld-math_constants.superscriptbottommin">superscriptBottomMin</a> : int,
    <a href="#fld-math_constants.superscriptbaselinedropmax">superscriptBaselineDropMax</a> : int,
    <a href="#fld-math_constants.subsuperscriptgapmin">subSuperscriptGapMin</a> : int,
    <a href="#fld-math_constants.superscriptbottommaxwithsubscript">superscriptBottomMaxWithSubscript</a> : int,
    <a href="#fld-math_constants.spaceafterscript">spaceAfterScript</a> : int,
    <a href="#fld-math_constants.upperlimitgapmin">upperLimitGapMin</a> : int,
    <a href="#fld-math_constants.upperlimitbaselinerisemin">upperLimitBaselineRiseMin</a> : int,
    <a href="#fld-math_constants.lowerlimitgapmin">lowerLimitGapMin</a> : int,
    <a href="#fld-math_constants.lowerlimitbaselinedropmin">lowerLimitBaselineDropMin</a> : int,
    <a href="#fld-math_constants.stacktopshiftup">stackTopShiftUp</a> : int,
    <a href="#fld-math_constants.stacktopdisplaystyleshiftup">stackTopDisplayStyleShiftUp</a> : int,
    <a href="#fld-math_constants.stackbottomshiftdown">stackBottomShiftDown</a> : int,
    <a href="#fld-math_constants.stackbottomdisplaystyleshiftdown">stackBottomDisplayStyleShiftDown</a> : int,
    <a href="#fld-math_constants.stackgapmin">stackGapMin</a> : int,
    <a href="#fld-math_constants.stackdisplaystylegapmin">stackDisplayStyleGapMin</a> : int,
    <a href="#fld-math_constants.stretchstacktopshiftup">stretchStackTopShiftUp</a> : int,
    <a href="#fld-math_constants.stretchstackbottomshiftdown">stretchStackBottomShiftDown</a> : int,
    <a href="#fld-math_constants.stretchstackgapabovemin">stretchStackGapAboveMin</a> : int,
    <a href="#fld-math_constants.stretchstackgapbelowmin">stretchStackGapBelowMin</a> : int,
    <a href="#fld-math_constants.fractionnumeratorshiftup">fractionNumeratorShiftUp</a> : int,
    <a href="#fld-math_constants.fractionnumeratordisplaystyleshiftup">fractionNumeratorDisplayStyleShiftUp</a> : int,
    <a href="#fld-math_constants.fractiondenominatorshiftdown">fractionDenominatorShiftDown</a> : int,
    <a href="#fld-math_constants.fractiondenominatordisplaystyleshiftdown">fractionDenominatorDisplayStyleShiftDown</a> : int,
    <a href="#fld-math_constants.fractionnumeratorgapmin">fractionNumeratorGapMin</a> : int,
    <a href="#fld-math_constants.fractionnumdisplaystylegapmin">fractionNumDisplayStyleGapMin</a> : int,
    <a href="#fld-math_constants.fractionrulethickness">fractionRuleThickness</a> : int,
    <a href="#fld-math_constants.fractiondenominatorgapmin">fractionDenominatorGapMin</a> : int,
    <a href="#fld-math_constants.fractiondenomdisplaystylegapmin">fractionDenomDisplayStyleGapMin</a> : int,
    <a href="#fld-math_constants.skewedfractionhorizontalgap">skewedFractionHorizontalGap</a> : int,
    <a href="#fld-math_constants.skewedfractionverticalgap">skewedFractionVerticalGap</a> : int,
    <a href="#fld-math_constants.overbarverticalgap">overbarVerticalGap</a> : int,
    <a href="#fld-math_constants.overbarrulethickness">overbarRuleThickness</a> : int,
    <a href="#fld-math_constants.overbarextraascender">overbarExtraAscender</a> : int,
    <a href="#fld-math_constants.underbarverticalgap">underbarVerticalGap</a> : int,
    <a href="#fld-math_constants.underbarrulethickness">underbarRuleThickness</a> : int,
    <a href="#fld-math_constants.underbarextradescender">underbarExtraDescender</a> : int,
    <a href="#fld-math_constants.radicalverticalgap">radicalVerticalGap</a> : int,
    <a href="#fld-math_constants.radicaldisplaystyleverticalgap">radicalDisplayStyleVerticalGap</a> : int,
    <a href="#fld-math_constants.radicalrulethickness">radicalRuleThickness</a> : int,
    <a href="#fld-math_constants.radicalextraascender">radicalExtraAscender</a> : int,
    <a href="#fld-math_constants.radicalkernbeforedegree">radicalKernBeforeDegree</a> : int,
    <a href="#fld-math_constants.radicalkernafterdegree">radicalKernAfterDegree</a> : int,
    <a href="#fld-math_constants.radicaldegreebottomraisepercent">radicalDegreeBottomRaisePercent</a> : int
  }
  type <a href="#type-glyph_variant">glyph_variant</a> = {<a href="#fld-glyph_variant.variantglyph">variantGlyph</a> : int, <a href="#fld-glyph_variant.advancemeasurement">advanceMeasurement</a> : int}
  type <a href="#type-glyph_part">glyph_part</a> = {
    <a href="#fld-glyph_part.glyph">glyph</a> : int,
    <a href="#fld-glyph_part.startconnectorlength">startConnectorLength</a> : int,
    <a href="#fld-glyph_part.endconnectorlength">endConnectorLength</a> : int,
    <a href="#fld-glyph_part.fulladvance">fullAdvance</a> : int,
    <a href="#fld-glyph_part.isextender">isExtender</a> : bool
  }
  type <a href="#type-glyph_assembly">glyph_assembly</a> = {
    <a href="#fld-glyph_assembly.italicscorrection">italicsCorrection</a> : int,
    <a href="#fld-glyph_assembly.parts">parts</a> : glyph_part list
  }
  type <a href="#type-glyph_construction">glyph_construction</a> = {
    <a href="#fld-glyph_construction.assembly">assembly</a> : glyph_assembly option,
    <a href="#fld-glyph_construction.variants">variants</a> : glyph_variant list
  }
  datatype <a href="#type-math_kern_corner">math_kern_corner</a> =
      <a href="#con-kerntopright">KernTopRight</a>
    | <a href="#con-kerntopleft">KernTopLeft</a>
    | <a href="#con-kernbottomright">KernBottomRight</a>
    | <a href="#con-kernbottomleft">KernBottomLeft</a>
  type <a href="#type-math_table">math_table</a> = {
    <a href="#fld-math_table.raw">raw</a> : Word8Vector.vector option,
    <a href="#fld-math_table.constants">constants</a> : math_constants,
    <a href="#fld-math_table.glyphinfooff">glyphInfoOff</a> : int,
    <a href="#fld-math_table.variantsoff">variantsOff</a> : int,
    <a href="#fld-math_table.minconnectoroverlap">minConnectorOverlap</a> : int
  }
  val <a href="#val-fallbackconstants">fallbackConstants</a> : int -&gt; math_constants
  val <a href="#val-readmathtable">readMathTable</a> : OpenType.font -&gt; math_table
  val <a href="#val-hasmathtable">hasMathTable</a> : OpenType.font -&gt; bool
  val <a href="#val-constants">constants</a> : math_table -&gt; math_constants
  val <a href="#val-minconnectoroverlap">minConnectorOverlap</a> : math_table -&gt; int
  val <a href="#val-italiccorrection">italicCorrection</a> : math_table * int -&gt; int option
  val <a href="#val-topaccentattachment">topAccentAttachment</a> : math_table * int -&gt; int option
  val <a href="#val-isextendedshape">isExtendedShape</a> : math_table * int -&gt; bool
  val <a href="#val-kern">kern</a> : math_table * int * math_kern_corner * int -&gt; int
  val <a href="#val-construction">construction</a> : math_table * bool * int -&gt; glyph_construction option
  val <a href="#val-verticalconstruction">verticalConstruction</a> : math_table * int -&gt; glyph_construction option
  val <a href="#val-horizontalconstruction">horizontalConstruction</a> : math_table * int -&gt; glyph_construction option
  val <a href="#val-buildmathtable">buildMathTable</a> : {
    <a href="#fld-buildmathtable.constants">constants</a> : math_constants,
    <a href="#fld-buildmathtable.italicscorrections">italicsCorrections</a> : (int * int) list,
    <a href="#fld-buildmathtable.topaccents">topAccents</a> : (int * int) list,
    <a href="#fld-buildmathtable.vertvariants">vertVariants</a> : (int * (int * int) list * (int * int * int * int * bool) list) list,
    <a href="#fld-buildmathtable.minconnectoroverlap">minConnectorOverlap</a> : int
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="type-math_constants"></a>`math_constants`

```sml
type math_constants = {
  scriptPercentScaleDown : int,
  scriptScriptPercentScaleDown : int,
  delimitedSubFormulaMinHeight : int,
  displayOperatorMinHeight : int,
  mathLeading : int,
  axisHeight : int,
  accentBaseHeight : int,
  flattenedAccentBaseHeight : int,
  subscriptShiftDown : int,
  subscriptTopMax : int,
  subscriptBaselineDropMin : int,
  superscriptShiftUp : int,
  superscriptShiftUpCramped : int,
  superscriptBottomMin : int,
  superscriptBaselineDropMax : int,
  subSuperscriptGapMin : int,
  superscriptBottomMaxWithSubscript : int,
  spaceAfterScript : int,
  upperLimitGapMin : int,
  upperLimitBaselineRiseMin : int,
  lowerLimitGapMin : int,
  lowerLimitBaselineDropMin : int,
  stackTopShiftUp : int,
  stackTopDisplayStyleShiftUp : int,
  stackBottomShiftDown : int,
  stackBottomDisplayStyleShiftDown : int,
  stackGapMin : int,
  stackDisplayStyleGapMin : int,
  stretchStackTopShiftUp : int,
  stretchStackBottomShiftDown : int,
  stretchStackGapAboveMin : int,
  stretchStackGapBelowMin : int,
  fractionNumeratorShiftUp : int,
  fractionNumeratorDisplayStyleShiftUp : int,
  fractionDenominatorShiftDown : int,
  fractionDenominatorDisplayStyleShiftDown : int,
  fractionNumeratorGapMin : int,
  fractionNumDisplayStyleGapMin : int,
  fractionRuleThickness : int,
  fractionDenominatorGapMin : int,
  fractionDenomDisplayStyleGapMin : int,
  skewedFractionHorizontalGap : int,
  skewedFractionVerticalGap : int,
  overbarVerticalGap : int,
  overbarRuleThickness : int,
  overbarExtraAscender : int,
  underbarVerticalGap : int,
  underbarRuleThickness : int,
  underbarExtraDescender : int,
  radicalVerticalGap : int,
  radicalDisplayStyleVerticalGap : int,
  radicalRuleThickness : int,
  radicalExtraAscender : int,
  radicalKernBeforeDegree : int,
  radicalKernAfterDegree : int,
  radicalDegreeBottomRaisePercent : int
}
```

All 56 ISO/IEC 14496-22 section 6.3.6 `MathConstants` design metrics in font units (or percentages).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-math_constants.scriptpercentscaledown"></a>`scriptPercentScaleDown` | `int` |  |
| <a name="fld-math_constants.scriptscriptpercentscaledown"></a>`scriptScriptPercentScaleDown` | `int` |  |
| <a name="fld-math_constants.delimitedsubformulaminheight"></a>`delimitedSubFormulaMinHeight` | `int` |  |
| <a name="fld-math_constants.displayoperatorminheight"></a>`displayOperatorMinHeight` | `int` |  |
| <a name="fld-math_constants.mathleading"></a>`mathLeading` | `int` |  |
| <a name="fld-math_constants.axisheight"></a>`axisHeight` | `int` |  |
| <a name="fld-math_constants.accentbaseheight"></a>`accentBaseHeight` | `int` |  |
| <a name="fld-math_constants.flattenedaccentbaseheight"></a>`flattenedAccentBaseHeight` | `int` |  |
| <a name="fld-math_constants.subscriptshiftdown"></a>`subscriptShiftDown` | `int` |  |
| <a name="fld-math_constants.subscripttopmax"></a>`subscriptTopMax` | `int` |  |
| <a name="fld-math_constants.subscriptbaselinedropmin"></a>`subscriptBaselineDropMin` | `int` |  |
| <a name="fld-math_constants.superscriptshiftup"></a>`superscriptShiftUp` | `int` |  |
| <a name="fld-math_constants.superscriptshiftupcramped"></a>`superscriptShiftUpCramped` | `int` |  |
| <a name="fld-math_constants.superscriptbottommin"></a>`superscriptBottomMin` | `int` |  |
| <a name="fld-math_constants.superscriptbaselinedropmax"></a>`superscriptBaselineDropMax` | `int` |  |
| <a name="fld-math_constants.subsuperscriptgapmin"></a>`subSuperscriptGapMin` | `int` |  |
| <a name="fld-math_constants.superscriptbottommaxwithsubscript"></a>`superscriptBottomMaxWithSubscript` | `int` |  |
| <a name="fld-math_constants.spaceafterscript"></a>`spaceAfterScript` | `int` |  |
| <a name="fld-math_constants.upperlimitgapmin"></a>`upperLimitGapMin` | `int` |  |
| <a name="fld-math_constants.upperlimitbaselinerisemin"></a>`upperLimitBaselineRiseMin` | `int` |  |
| <a name="fld-math_constants.lowerlimitgapmin"></a>`lowerLimitGapMin` | `int` |  |
| <a name="fld-math_constants.lowerlimitbaselinedropmin"></a>`lowerLimitBaselineDropMin` | `int` |  |
| <a name="fld-math_constants.stacktopshiftup"></a>`stackTopShiftUp` | `int` |  |
| <a name="fld-math_constants.stacktopdisplaystyleshiftup"></a>`stackTopDisplayStyleShiftUp` | `int` |  |
| <a name="fld-math_constants.stackbottomshiftdown"></a>`stackBottomShiftDown` | `int` |  |
| <a name="fld-math_constants.stackbottomdisplaystyleshiftdown"></a>`stackBottomDisplayStyleShiftDown` | `int` |  |
| <a name="fld-math_constants.stackgapmin"></a>`stackGapMin` | `int` |  |
| <a name="fld-math_constants.stackdisplaystylegapmin"></a>`stackDisplayStyleGapMin` | `int` |  |
| <a name="fld-math_constants.stretchstacktopshiftup"></a>`stretchStackTopShiftUp` | `int` |  |
| <a name="fld-math_constants.stretchstackbottomshiftdown"></a>`stretchStackBottomShiftDown` | `int` |  |
| <a name="fld-math_constants.stretchstackgapabovemin"></a>`stretchStackGapAboveMin` | `int` |  |
| <a name="fld-math_constants.stretchstackgapbelowmin"></a>`stretchStackGapBelowMin` | `int` |  |
| <a name="fld-math_constants.fractionnumeratorshiftup"></a>`fractionNumeratorShiftUp` | `int` |  |
| <a name="fld-math_constants.fractionnumeratordisplaystyleshiftup"></a>`fractionNumeratorDisplayStyleShiftUp` | `int` |  |
| <a name="fld-math_constants.fractiondenominatorshiftdown"></a>`fractionDenominatorShiftDown` | `int` |  |
| <a name="fld-math_constants.fractiondenominatordisplaystyleshiftdown"></a>`fractionDenominatorDisplayStyleShiftDown` | `int` |  |
| <a name="fld-math_constants.fractionnumeratorgapmin"></a>`fractionNumeratorGapMin` | `int` |  |
| <a name="fld-math_constants.fractionnumdisplaystylegapmin"></a>`fractionNumDisplayStyleGapMin` | `int` |  |
| <a name="fld-math_constants.fractionrulethickness"></a>`fractionRuleThickness` | `int` |  |
| <a name="fld-math_constants.fractiondenominatorgapmin"></a>`fractionDenominatorGapMin` | `int` |  |
| <a name="fld-math_constants.fractiondenomdisplaystylegapmin"></a>`fractionDenomDisplayStyleGapMin` | `int` |  |
| <a name="fld-math_constants.skewedfractionhorizontalgap"></a>`skewedFractionHorizontalGap` | `int` |  |
| <a name="fld-math_constants.skewedfractionverticalgap"></a>`skewedFractionVerticalGap` | `int` |  |
| <a name="fld-math_constants.overbarverticalgap"></a>`overbarVerticalGap` | `int` |  |
| <a name="fld-math_constants.overbarrulethickness"></a>`overbarRuleThickness` | `int` |  |
| <a name="fld-math_constants.overbarextraascender"></a>`overbarExtraAscender` | `int` |  |
| <a name="fld-math_constants.underbarverticalgap"></a>`underbarVerticalGap` | `int` |  |
| <a name="fld-math_constants.underbarrulethickness"></a>`underbarRuleThickness` | `int` |  |
| <a name="fld-math_constants.underbarextradescender"></a>`underbarExtraDescender` | `int` |  |
| <a name="fld-math_constants.radicalverticalgap"></a>`radicalVerticalGap` | `int` |  |
| <a name="fld-math_constants.radicaldisplaystyleverticalgap"></a>`radicalDisplayStyleVerticalGap` | `int` |  |
| <a name="fld-math_constants.radicalrulethickness"></a>`radicalRuleThickness` | `int` |  |
| <a name="fld-math_constants.radicalextraascender"></a>`radicalExtraAscender` | `int` |  |
| <a name="fld-math_constants.radicalkernbeforedegree"></a>`radicalKernBeforeDegree` | `int` |  |
| <a name="fld-math_constants.radicalkernafterdegree"></a>`radicalKernAfterDegree` | `int` |  |
| <a name="fld-math_constants.radicaldegreebottomraisepercent"></a>`radicalDegreeBottomRaisePercent` | `int` |  |

### <a name="type-glyph_variant"></a>`glyph_variant`

```sml
type glyph_variant = {variantGlyph : int, advanceMeasurement : int}
```

Single discrete size variant entry from `MathGlyphConstruction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyph_variant.variantglyph"></a>`variantGlyph` | `int` |  |
| <a name="fld-glyph_variant.advancemeasurement"></a>`advanceMeasurement` | `int` |  |

### <a name="type-glyph_part"></a>`glyph_part`

```sml
type glyph_part = {
  glyph : int,
  startConnectorLength : int,
  endConnectorLength : int,
  fullAdvance : int,
  isExtender : bool
}
```

Single component glyph inside a multi-part `GlyphAssembly`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyph_part.glyph"></a>`glyph` | `int` |  |
| <a name="fld-glyph_part.startconnectorlength"></a>`startConnectorLength` | `int` |  |
| <a name="fld-glyph_part.endconnectorlength"></a>`endConnectorLength` | `int` |  |
| <a name="fld-glyph_part.fulladvance"></a>`fullAdvance` | `int` |  |
| <a name="fld-glyph_part.isextender"></a>`isExtender` | `bool` |  |

### <a name="type-glyph_assembly"></a>`glyph_assembly`

```sml
type glyph_assembly = {
  italicsCorrection : int,
  parts : glyph_part list
}
```

Multi-part extensible glyph assembly recipe (`GlyphAssembly`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyph_assembly.italicscorrection"></a>`italicsCorrection` | `int` |  |
| <a name="fld-glyph_assembly.parts"></a>`parts` | `glyph_part list` |  |

### <a name="type-glyph_construction"></a>`glyph_construction`

```sml
type glyph_construction = {
  assembly : glyph_assembly option,
  variants : glyph_variant list
}
```

Combined discrete variants and optional multi-part assembly for a glyph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyph_construction.assembly"></a>`assembly` | `glyph_assembly option` |  |
| <a name="fld-glyph_construction.variants"></a>`variants` | `glyph_variant list` |  |

### <a name="type-math_kern_corner"></a>`math_kern_corner`

```sml
datatype math_kern_corner =
    KernTopRight
  | KernTopLeft
  | KernBottomRight
  | KernBottomLeft
```

Cut-in kerning corner selector for `MathKernInfo`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kerntopright"></a>`KernTopRight` |  |  |
| <a name="con-kerntopleft"></a>`KernTopLeft` |  |  |
| <a name="con-kernbottomright"></a>`KernBottomRight` |  |  |
| <a name="con-kernbottomleft"></a>`KernBottomLeft` |  |  |

### <a name="type-math_table"></a>`math_table`

```sml
type math_table = {
  raw : Word8Vector.vector option,
  constants : math_constants,
  glyphInfoOff : int,
  variantsOff : int,
  minConnectorOverlap : int
}
```

Parsed OpenType [`MATH`](../../basis/sig/MATH.md) table (with Knuth TeXbook Appendix G fallbacks when absent).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-math_table.raw"></a>`raw` | `Word8Vector.vector option` |  |
| <a name="fld-math_table.constants"></a>`constants` | `math_constants` |  |
| <a name="fld-math_table.glyphinfooff"></a>`glyphInfoOff` | `int` |  |
| <a name="fld-math_table.variantsoff"></a>`variantsOff` | `int` |  |
| <a name="fld-math_table.minconnectoroverlap"></a>`minConnectorOverlap` | `int` |  |

### <a name="val-fallbackconstants"></a>`fallbackConstants`

```sml
val fallbackConstants : int -> math_constants
```

`fallbackConstants unitsPerEm` synthesizes Knuth TeXbook Appendix G fallback [`math_constants`](#type-math_constants) scaled to `unitsPerEm`.

**Example** `#scriptPercentScaleDown (OpenTypeMath.fallbackConstants 1000) = 70`

### <a name="val-readmathtable"></a>`readMathTable`

```sml
val readMathTable : OpenType.font -> math_table
```

`readMathTable font` parses the OpenType [`MATH`](../../basis/sig/MATH.md) table of `font`, falling back cleanly to [`fallbackConstants`](#val-fallbackconstants) when absent.

### <a name="val-hasmathtable"></a>`hasMathTable`

```sml
val hasMathTable : OpenType.font -> bool
```

`hasMathTable font` returns `true` iff `font` contains an OpenType [`MATH`](../../basis/sig/MATH.md) table.

### <a name="val-constants"></a>`constants`

```sml
val constants : math_table -> math_constants
```

`constants mt` returns the 56 [`math_constants`](#type-math_constants) of `mt`.

### <a name="val-minconnectoroverlap"></a>`minConnectorOverlap`

```sml
val minConnectorOverlap : math_table -> int
```

`minConnectorOverlap mt` returns the [`minConnectorOverlap`](#val-minconnectoroverlap) value in font units from `MathVariants`.

### <a name="val-italiccorrection"></a>`italicCorrection`

```sml
val italicCorrection : math_table * int -> int option
```

`italicCorrection (mt, gid)` returns the `MathItalicsCorrectionInfo` value for glyph `gid`, if present.

### <a name="val-topaccentattachment"></a>`topAccentAttachment`

```sml
val topAccentAttachment : math_table * int -> int option
```

`topAccentAttachment (mt, gid)` returns the `MathTopAccentAttachment` horizontal anchor for `gid`, if present.

### <a name="val-isextendedshape"></a>`isExtendedShape`

```sml
val isExtendedShape : math_table * int -> bool
```

`isExtendedShape (mt, gid)` returns `true` iff `gid` appears in `ExtendedShapeCoverage`.

### <a name="val-kern"></a>`kern`

```sml
val kern : math_table * int * math_kern_corner * int -> int
```

`kern (mt, gid, corner, height)` evaluates the `MathKernInfo` cut-in staircase kerning for `gid` at `corner` and `height`.

### <a name="val-construction"></a>`construction`

```sml
val construction : math_table * bool * int -> glyph_construction option
```

`construction (mt, isVertical, gid)` returns the vertical (`true`) or horizontal (`false`) [`glyph_construction`](#type-glyph_construction) for `gid`.

### <a name="val-verticalconstruction"></a>`verticalConstruction`

```sml
val verticalConstruction : math_table * int -> glyph_construction option
```

`verticalConstruction (mt, gid)` returns the vertical [`glyph_construction`](#type-glyph_construction) for `gid`.

### <a name="val-horizontalconstruction"></a>`horizontalConstruction`

```sml
val horizontalConstruction : math_table * int -> glyph_construction option
```

`horizontalConstruction (mt, gid)` returns the horizontal [`glyph_construction`](#type-glyph_construction) for `gid`.

### <a name="val-buildmathtable"></a>`buildMathTable`

```sml
val buildMathTable : {
  constants : math_constants,
  italicsCorrections : (int * int) list,
  topAccents : (int * int) list,
  vertVariants : (int * (int * int) list * (int * int * int * int * bool) list) list,
  minConnectorOverlap : int
} -> Word8Vector.vector
```

`buildMathTable spec` encodes a valid ISO/IEC 14496-22 [`MATH`](../../basis/sig/MATH.md) binary table from constants, italics corrections, top accents, and vertical constructions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildmathtable.constants"></a>`constants` | `math_constants` |  |
| <a name="fld-buildmathtable.italicscorrections"></a>`italicsCorrections` | `(int * int) list` |  |
| <a name="fld-buildmathtable.topaccents"></a>`topAccents` | `(int * int) list` |  |
| <a name="fld-buildmathtable.vertvariants"></a>`vertVariants` | `(int * (int * int) list * (int * int * int * int * bool) list) list` |  |
| <a name="fld-buildmathtable.minconnectoroverlap"></a>`minConnectorOverlap` | `int` |  |

## See also

[`OPENTYPE`](../sig/OPENTYPE.md), [`OPENTYPE_LAYOUT`](../sig/OPENTYPE_LAYOUT.md)

---

<sub>Generated by runedoc from lib/opentype/opentype\_math\_sig.sml; do not edit.</sub>
