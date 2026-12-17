(* ISO/IEC 14496-22 section 6.3.6 OpenType `MATH` table reader and binary
   builder: all 56 `MathConstants`, `MathItalicsCorrectionInfo`,
   `MathTopAccentAttachment`, `ExtendedShapeCoverage`, 4-corner `MathKernInfo`,
   and vertical/horizontal `MathVariants` glyph variants & multi-part
   assemblies.

   Area: Graphics

   See also: `OPENTYPE`, `OPENTYPE_LAYOUT` *)
signature OPENTYPE_MATH =
sig
  (* All 56 ISO/IEC 14496-22 section 6.3.6 `MathConstants` design metrics in font units (or percentages). *)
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

  (* Single discrete size variant entry from `MathGlyphConstruction`. *)
  type glyph_variant = {variantGlyph : int, advanceMeasurement : int}

  (* Single component glyph inside a multi-part `GlyphAssembly`. *)
  type glyph_part = {
    glyph : int,
    startConnectorLength : int,
    endConnectorLength : int,
    fullAdvance : int,
    isExtender : bool
  }

  (* Multi-part extensible glyph assembly recipe (`GlyphAssembly`). *)
  type glyph_assembly = {
    italicsCorrection : int,
    parts : glyph_part list
  }

  (* Combined discrete variants and optional multi-part assembly for a glyph. *)
  type glyph_construction = {
    assembly : glyph_assembly option,
    variants : glyph_variant list
  }

  (* Cut-in kerning corner selector for `MathKernInfo`. *)
  datatype math_kern_corner =
      KernTopRight
    | KernTopLeft
    | KernBottomRight
    | KernBottomLeft

  (* Parsed OpenType `MATH` table (with Knuth TeXbook Appendix G fallbacks when absent). *)
  type math_table = {
    raw : Word8Vector.vector option,
    constants : math_constants,
    glyphInfoOff : int,
    variantsOff : int,
    minConnectorOverlap : int
  }

  (* `fallbackConstants unitsPerEm` synthesizes Knuth TeXbook Appendix G fallback `math_constants` scaled to `unitsPerEm`.

     Example: `#scriptPercentScaleDown (OpenTypeMath.fallbackConstants 1000) = 70` *)
  val fallbackConstants : int -> math_constants

  (* `readMathTable font` parses the OpenType `MATH` table of `font`, falling back cleanly to `fallbackConstants` when absent. *)
  val readMathTable : OpenType.font -> math_table

  (* `hasMathTable font` returns `true` iff `font` contains an OpenType `MATH` table. *)
  val hasMathTable : OpenType.font -> bool

  (* `constants mt` returns the 56 `math_constants` of `mt`. *)
  val constants : math_table -> math_constants

  (* `minConnectorOverlap mt` returns the `minConnectorOverlap` value in font units from `MathVariants`. *)
  val minConnectorOverlap : math_table -> int

  (* `italicCorrection (mt, gid)` returns the `MathItalicsCorrectionInfo` value for glyph `gid`, if present. *)
  val italicCorrection : math_table * int -> int option

  (* `topAccentAttachment (mt, gid)` returns the `MathTopAccentAttachment` horizontal anchor for `gid`, if present. *)
  val topAccentAttachment : math_table * int -> int option

  (* `isExtendedShape (mt, gid)` returns `true` iff `gid` appears in `ExtendedShapeCoverage`. *)
  val isExtendedShape : math_table * int -> bool

  (* `kern (mt, gid, corner, height)` evaluates the `MathKernInfo` cut-in staircase kerning for `gid` at `corner` and `height`. *)
  val kern : math_table * int * math_kern_corner * int -> int

  (* `construction (mt, isVertical, gid)` returns the vertical (`true`) or horizontal (`false`) `glyph_construction` for `gid`. *)
  val construction : math_table * bool * int -> glyph_construction option

  (* `verticalConstruction (mt, gid)` returns the vertical `glyph_construction` for `gid`. *)
  val verticalConstruction : math_table * int -> glyph_construction option

  (* `horizontalConstruction (mt, gid)` returns the horizontal `glyph_construction` for `gid`. *)
  val horizontalConstruction : math_table * int -> glyph_construction option

  (* `buildMathTable spec` encodes a valid ISO/IEC 14496-22 `MATH` binary table from constants, italics corrections, top accents, and vertical constructions. *)
  val buildMathTable : {
    constants : math_constants,
    italicsCorrections : (int * int) list,
    topAccents : (int * int) list,
    vertVariants : (int * (int * int) list * (int * int * int * int * bool) list) list,
    minConnectorOverlap : int
  } -> Word8Vector.vector
end
