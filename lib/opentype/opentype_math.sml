(* ISO/IEC 14496-22 section 6.3.6 OpenType MATH table reader and binary
   encoder, shared by lib/font and lib/mathml (docs/plans/lib/mathml.md, M1).

   Implements: OPENTYPE_MATH *)
structure OpenTypeMath :> OPENTYPE_MATH =
struct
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

  type glyph_variant = {variantGlyph : int, advanceMeasurement : int}

  type glyph_part = {
    glyph : int,
    startConnectorLength : int,
    endConnectorLength : int,
    fullAdvance : int,
    isExtender : bool
  }

  type glyph_assembly = {
    italicsCorrection : int,
    parts : glyph_part list
  }

  type glyph_construction = {
    assembly : glyph_assembly option,
    variants : glyph_variant list
  }

  datatype math_kern_corner = KernTopRight | KernTopLeft | KernBottomRight | KernBottomLeft

  type math_table = {
    raw : Word8Vector.vector option,
    constants : math_constants,
    glyphInfoOff : int,
    variantsOff : int,
    minConnectorOverlap : int
  }

  fun inBounds (v : Word8Vector.vector, off : int, n : int) : bool =
    let val len = Word8Vector.length v
    in off >= 0 andalso n >= 0 andalso off <= len andalso n <= len - off end

  fun u16 (v : Word8Vector.vector, off : int) : int =
    if inBounds (v, off, 2) then
      Word8.toInt (Word8Vector.sub (v, off)) * 256 + Word8.toInt (Word8Vector.sub (v, off + 1))
    else 0

  fun i16 (v : Word8Vector.vector, off : int) : int =
    let val x = u16 (v, off)
    in if x >= 32768 then x - 65536 else x end

  fun putU16 (x : int) : Word8.word list =
    let val u = Word.andb (Word.fromInt x, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (u, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (u, 0wxFF)))] end

  fun putI16 (x : int) : Word8.word list =
    putU16 (if x < 0 then x + 65536 else x)

  fun putU32 (x : int) : Word8.word list =
    let val u = Word32.fromInt x
    in
      [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w24), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w16), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w8), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (u, 0wxFF)))]
    end

  fun lookupCoverage (v : Word8Vector.vector, covOff : int, gid : int) : int option =
    let val len = Word8Vector.length v
    in
      if covOff <= 0 orelse covOff + 4 > len then NONE
      else
        let val fmt = u16 (v, covOff)
        in
          if fmt = 1 then
            let val cnt = u16 (v, covOff + 2)
            in
              if covOff + 4 + cnt * 2 > len then NONE
              else
                let val idx = BinarySearch.partitionPoint (fn i => u16 (v, covOff + 4 + i * 2) < gid) (0, cnt)
                in if idx < cnt andalso u16 (v, covOff + 4 + idx * 2) = gid then SOME idx else NONE end
            end
          else if fmt = 2 then
            let val cnt = u16 (v, covOff + 2)
            in
              if covOff + 4 + cnt * 6 > len then NONE
              else
                let val idx = BinarySearch.partitionPoint (fn i => u16 (v, covOff + 4 + i * 6 + 2) < gid) (0, cnt)
                in
                  if idx < cnt then
                    let val rOff = covOff + 4 + idx * 6
                        val sg = u16 (v, rOff)
                    in if gid >= sg then SOME (u16 (v, rOff + 4) + (gid - sg)) else NONE end
                  else NONE
                end
            end
          else NONE
        end
    end

  fun fallbackConstants (upm : int) : math_constants =
    let fun s (pct : int) = (upm * pct) div 1000
    in
      {
        scriptPercentScaleDown = 70,
        scriptScriptPercentScaleDown = 50,
        delimitedSubFormulaMinHeight = s 1500,
        displayOperatorMinHeight = s 1300,
        mathLeading = s 150,
        axisHeight = s 250,
        accentBaseHeight = s 450,
        flattenedAccentBaseHeight = s 660,
        subscriptShiftDown = s 247,
        subscriptTopMax = s 344,
        subscriptBaselineDropMin = s 50,
        superscriptShiftUp = s 363,
        superscriptShiftUpCramped = s 289,
        superscriptBottomMin = s 108,
        superscriptBaselineDropMax = s 386,
        subSuperscriptGapMin = s 160,
        superscriptBottomMaxWithSubscript = s 344,
        spaceAfterScript = s 42,
        upperLimitGapMin = s 200,
        upperLimitBaselineRiseMin = s 111,
        lowerLimitGapMin = s 167,
        lowerLimitBaselineDropMin = s 600,
        stackTopShiftUp = s 444,
        stackTopDisplayStyleShiftUp = s 677,
        stackBottomShiftDown = s 345,
        stackBottomDisplayStyleShiftDown = s 686,
        stackGapMin = s 120,
        stackDisplayStyleGapMin = s 280,
        stretchStackTopShiftUp = s 111,
        stretchStackBottomShiftDown = s 600,
        stretchStackGapAboveMin = s 200,
        stretchStackGapBelowMin = s 167,
        fractionNumeratorShiftUp = s 394,
        fractionNumeratorDisplayStyleShiftUp = s 677,
        fractionDenominatorShiftDown = s 345,
        fractionDenominatorDisplayStyleShiftDown = s 686,
        fractionNumeratorGapMin = s 40,
        fractionNumDisplayStyleGapMin = s 120,
        fractionRuleThickness = s 40,
        fractionDenominatorGapMin = s 40,
        fractionDenomDisplayStyleGapMin = s 120,
        skewedFractionHorizontalGap = s 350,
        skewedFractionVerticalGap = s 100,
        overbarVerticalGap = s 120,
        overbarRuleThickness = s 40,
        overbarExtraAscender = s 40,
        underbarVerticalGap = s 120,
        underbarRuleThickness = s 40,
        underbarExtraDescender = s 40,
        radicalVerticalGap = s 50,
        radicalDisplayStyleVerticalGap = s 148,
        radicalRuleThickness = s 40,
        radicalExtraAscender = s 40,
        radicalKernBeforeDegree = s 278,
        radicalKernAfterDegree = ~(s 556),
        radicalDegreeBottomRaisePercent = 60
      }
    end

  fun readMathConstants (v : Word8Vector.vector, mcOff : int, upm : int) : math_constants =
    if mcOff <= 0 orelse not (inBounds (v, mcOff, 214)) then
      fallbackConstants upm
    else
      let fun mvr k = i16 (v, mcOff + 8 + k * 4)
      in
        {
          scriptPercentScaleDown = i16 (v, mcOff + 0),
          scriptScriptPercentScaleDown = i16 (v, mcOff + 2),
          delimitedSubFormulaMinHeight = u16 (v, mcOff + 4),
          displayOperatorMinHeight = u16 (v, mcOff + 6),
          mathLeading = mvr 0,
          axisHeight = mvr 1,
          accentBaseHeight = mvr 2,
          flattenedAccentBaseHeight = mvr 3,
          subscriptShiftDown = mvr 4,
          subscriptTopMax = mvr 5,
          subscriptBaselineDropMin = mvr 6,
          superscriptShiftUp = mvr 7,
          superscriptShiftUpCramped = mvr 8,
          superscriptBottomMin = mvr 9,
          superscriptBaselineDropMax = mvr 10,
          subSuperscriptGapMin = mvr 11,
          superscriptBottomMaxWithSubscript = mvr 12,
          spaceAfterScript = mvr 13,
          upperLimitGapMin = mvr 14,
          upperLimitBaselineRiseMin = mvr 15,
          lowerLimitGapMin = mvr 16,
          lowerLimitBaselineDropMin = mvr 17,
          stackTopShiftUp = mvr 18,
          stackTopDisplayStyleShiftUp = mvr 19,
          stackBottomShiftDown = mvr 20,
          stackBottomDisplayStyleShiftDown = mvr 21,
          stackGapMin = mvr 22,
          stackDisplayStyleGapMin = mvr 23,
          stretchStackTopShiftUp = mvr 24,
          stretchStackBottomShiftDown = mvr 25,
          stretchStackGapAboveMin = mvr 26,
          stretchStackGapBelowMin = mvr 27,
          fractionNumeratorShiftUp = mvr 28,
          fractionNumeratorDisplayStyleShiftUp = mvr 29,
          fractionDenominatorShiftDown = mvr 30,
          fractionDenominatorDisplayStyleShiftDown = mvr 31,
          fractionNumeratorGapMin = mvr 32,
          fractionNumDisplayStyleGapMin = mvr 33,
          fractionRuleThickness = mvr 34,
          fractionDenominatorGapMin = mvr 35,
          fractionDenomDisplayStyleGapMin = mvr 36,
          skewedFractionHorizontalGap = mvr 37,
          skewedFractionVerticalGap = mvr 38,
          overbarVerticalGap = mvr 39,
          overbarRuleThickness = mvr 40,
          overbarExtraAscender = mvr 41,
          underbarVerticalGap = mvr 42,
          underbarRuleThickness = mvr 43,
          underbarExtraDescender = mvr 44,
          radicalVerticalGap = mvr 45,
          radicalDisplayStyleVerticalGap = mvr 46,
          radicalRuleThickness = mvr 47,
          radicalExtraAscender = mvr 48,
          radicalKernBeforeDegree = mvr 49,
          radicalKernAfterDegree = mvr 50,
          radicalDegreeBottomRaisePercent = i16 (v, mcOff + 212)
        }
      end

  fun hasMathTable (font : OpenType.font) : bool =
    Option.isSome (OpenType.rawTable (font, "MATH"))

  fun readMathTable (font : OpenType.font) : math_table =
    let val upm = #unitsPerEm (OpenType.metrics font)
    in
      case OpenType.rawTable (font, "MATH") of
        NONE =>
          {raw = NONE, constants = fallbackConstants upm, glyphInfoOff = 0, variantsOff = 0, minConnectorOverlap = (upm * 20) div 1000}
      | SOME v =>
          if not (inBounds (v, 0, 10)) then
            {raw = NONE, constants = fallbackConstants upm, glyphInfoOff = 0, variantsOff = 0, minConnectorOverlap = (upm * 20) div 1000}
          else
            let
              val mcOff = u16 (v, 4)
              val giOff = u16 (v, 6)
              val mvOff = u16 (v, 8)
              val mco = if mvOff > 0 andalso inBounds (v, mvOff, 2) then u16 (v, mvOff) else (upm * 20) div 1000
            in
              {raw = SOME v, constants = readMathConstants (v, mcOff, upm), glyphInfoOff = giOff, variantsOff = mvOff, minConnectorOverlap = mco}
            end
    end

  fun constants (mt : math_table) = #constants mt
  fun minConnectorOverlap (mt : math_table) = #minConnectorOverlap mt

  fun italicCorrection (mt : math_table, gid : int) : int option =
    case #raw mt of
      NONE => NONE
    | SOME v =>
        let val giOff = #glyphInfoOff mt
        in
          if giOff <= 0 orelse not (inBounds (v, giOff, 8)) then NONE
          else
            let val icRel = u16 (v, giOff)
            in
              if icRel = 0 then NONE
              else
                let val icOff = giOff + icRel
                in
                  if not (inBounds (v, icOff, 4)) then NONE
                  else
                    let val covRel = u16 (v, icOff) val cnt = u16 (v, icOff + 2)
                    in
                      case lookupCoverage (v, icOff + covRel, gid) of
                        NONE => NONE
                      | SOME idx =>
                          if idx < cnt andalso inBounds (v, icOff + 4 + idx * 4, 4) then SOME (i16 (v, icOff + 4 + idx * 4))
                          else NONE
                    end
                end
            end
        end

  fun topAccentAttachment (mt : math_table, gid : int) : int option =
    case #raw mt of
      NONE => NONE
    | SOME v =>
        let val giOff = #glyphInfoOff mt
        in
          if giOff <= 0 orelse not (inBounds (v, giOff, 8)) then NONE
          else
            let val taRel = u16 (v, giOff + 2)
            in
              if taRel = 0 then NONE
              else
                let val taOff = giOff + taRel
                in
                  if not (inBounds (v, taOff, 4)) then NONE
                  else
                    let val covRel = u16 (v, taOff) val cnt = u16 (v, taOff + 2)
                    in
                      case lookupCoverage (v, taOff + covRel, gid) of
                        NONE => NONE
                      | SOME idx =>
                          if idx < cnt andalso inBounds (v, taOff + 4 + idx * 4, 4) then SOME (i16 (v, taOff + 4 + idx * 4))
                          else NONE
                    end
                end
            end
        end

  fun isExtendedShape (mt : math_table, gid : int) : bool =
    case #raw mt of
      NONE => false
    | SOME v =>
        let val giOff = #glyphInfoOff mt
        in
          if giOff <= 0 orelse not (inBounds (v, giOff, 8)) then false
          else
            let val extRel = u16 (v, giOff + 4)
            in if extRel = 0 then false else Option.isSome (lookupCoverage (v, giOff + extRel, gid)) end
        end

  fun evalMathKernSubtable (v : Word8Vector.vector, mkOff : int, height : int) : int =
    if mkOff <= 0 orelse not (inBounds (v, mkOff, 2)) then 0
    else
      let
        val hCnt = u16 (v, mkOff)
        val kernsOff = mkOff + 2 + hCnt * 4
      in
        if not (inBounds (v, kernsOff, (hCnt + 1) * 4)) then 0
        else
          let
            fun scan i =
              if i >= hCnt then i16 (v, kernsOff + hCnt * 4)
              else
                let val ch = i16 (v, mkOff + 2 + i * 4)
                in if height < ch then i16 (v, kernsOff + i * 4) else scan (i + 1) end
          in scan 0 end
      end

  fun kern (mt : math_table, gid : int, corner : math_kern_corner, height : int) : int =
    case #raw mt of
      NONE => 0
    | SOME v =>
        let val giOff = #glyphInfoOff mt
        in
          if giOff <= 0 orelse not (inBounds (v, giOff, 8)) then 0
          else
            let val kiRel = u16 (v, giOff + 6)
            in
              if kiRel = 0 then 0
              else
                let val kiOff = giOff + kiRel
                in
                  if not (inBounds (v, kiOff, 4)) then 0
                  else
                    let val covRel = u16 (v, kiOff) val cnt = u16 (v, kiOff + 2)
                    in
                      case lookupCoverage (v, kiOff + covRel, gid) of
                        NONE => 0
                      | SOME idx =>
                          if idx >= cnt orelse not (inBounds (v, kiOff + 4 + idx * 8, 8)) then 0
                          else
                            let
                              val recOff = kiOff + 4 + idx * 8
                              val fieldOff =
                                case corner of
                                  KernTopRight => 0
                                | KernTopLeft => 2
                                | KernBottomRight => 4
                                | KernBottomLeft => 6
                              val mkRel = u16 (v, recOff + fieldOff)
                            in if mkRel = 0 then 0 else evalMathKernSubtable (v, kiOff + mkRel, height) end
                    end
                end
            end
        end

  fun readConstruction (v : Word8Vector.vector, cOff : int) : glyph_construction option =
    if cOff <= 0 orelse not (inBounds (v, cOff, 4)) then NONE
    else
      let
        val asmRel = u16 (v, cOff)
        val varCnt = u16 (v, cOff + 2)
        val variants =
          if inBounds (v, cOff + 4, varCnt * 4) then
            List.tabulate (varCnt, fn i => {variantGlyph = u16 (v, cOff + 4 + i * 4), advanceMeasurement = u16 (v, cOff + 4 + i * 4 + 2)})
          else []
        val assembly =
          if asmRel = 0 then NONE
          else
            let val aOff = cOff + asmRel
            in
              if not (inBounds (v, aOff, 6)) then NONE
              else
                let
                  val ic = i16 (v, aOff)
                  val pCnt = u16 (v, aOff + 4)
                  val parts =
                    if inBounds (v, aOff + 6, pCnt * 10) then
                      List.tabulate (pCnt, fn i =>
                        let val pOff = aOff + 6 + i * 10
                        in
                          {
                            glyph = u16 (v, pOff),
                            startConnectorLength = u16 (v, pOff + 2),
                            endConnectorLength = u16 (v, pOff + 4),
                            fullAdvance = u16 (v, pOff + 6),
                            isExtender = Word.andb (Word.fromInt (u16 (v, pOff + 8)), 0w1) <> 0w0
                          }
                        end)
                    else []
                in SOME {italicsCorrection = ic, parts = parts} end
            end
      in SOME {assembly = assembly, variants = variants} end

  fun construction (mt : math_table, isVertical : bool, gid : int) : glyph_construction option =
    case #raw mt of
      NONE => NONE
    | SOME v =>
        let val mvOff = #variantsOff mt
        in
          if mvOff <= 0 orelse not (inBounds (v, mvOff, 10)) then NONE
          else
            let
              val vCovRel = u16 (v, mvOff + 2)
              val hCovRel = u16 (v, mvOff + 4)
              val vCnt = u16 (v, mvOff + 6)
              val hCnt = u16 (v, mvOff + 8)
              val covRel = if isVertical then vCovRel else hCovRel
              val cnt = if isVertical then vCnt else hCnt
              val listBase = mvOff + 10 + (if isVertical then 0 else vCnt * 2)
            in
              if covRel = 0 then NONE
              else
                case lookupCoverage (v, mvOff + covRel, gid) of
                  NONE => NONE
                | SOME idx =>
                    if idx < cnt andalso inBounds (v, listBase + idx * 2, 2) then
                      let val cRel = u16 (v, listBase + idx * 2)
                      in if cRel = 0 then NONE else readConstruction (v, mvOff + cRel) end
                    else NONE
            end
        end

  fun verticalConstruction (mt, gid) = construction (mt, true, gid)
  fun horizontalConstruction (mt, gid) = construction (mt, false, gid)

  fun buildMathTable {constants = mc, italicsCorrections, topAccents, vertVariants, minConnectorOverlap} : Word8Vector.vector =
    let
      fun sortByGid xs = ListSort.sortUnique (fn ((g1, _), (g2, _)) => Int.compare (g1, g2)) (List.rev xs)
      fun sortConstructions xs = ListSort.sortUnique (fn ((g1, _, _), (g2, _, _)) => Int.compare (g1, g2)) (List.rev xs)
      fun mvrBytes v = putI16 v @ putU16 0
      val mcBytes =
        putI16 (#scriptPercentScaleDown mc)
        @ putI16 (#scriptScriptPercentScaleDown mc)
        @ putU16 (#delimitedSubFormulaMinHeight mc)
        @ putU16 (#displayOperatorMinHeight mc)
        @ mvrBytes (#mathLeading mc) @ mvrBytes (#axisHeight mc)
        @ mvrBytes (#accentBaseHeight mc) @ mvrBytes (#flattenedAccentBaseHeight mc)
        @ mvrBytes (#subscriptShiftDown mc) @ mvrBytes (#subscriptTopMax mc)
        @ mvrBytes (#subscriptBaselineDropMin mc) @ mvrBytes (#superscriptShiftUp mc)
        @ mvrBytes (#superscriptShiftUpCramped mc) @ mvrBytes (#superscriptBottomMin mc)
        @ mvrBytes (#superscriptBaselineDropMax mc) @ mvrBytes (#subSuperscriptGapMin mc)
        @ mvrBytes (#superscriptBottomMaxWithSubscript mc) @ mvrBytes (#spaceAfterScript mc)
        @ mvrBytes (#upperLimitGapMin mc) @ mvrBytes (#upperLimitBaselineRiseMin mc)
        @ mvrBytes (#lowerLimitGapMin mc) @ mvrBytes (#lowerLimitBaselineDropMin mc)
        @ mvrBytes (#stackTopShiftUp mc) @ mvrBytes (#stackTopDisplayStyleShiftUp mc)
        @ mvrBytes (#stackBottomShiftDown mc) @ mvrBytes (#stackBottomDisplayStyleShiftDown mc)
        @ mvrBytes (#stackGapMin mc) @ mvrBytes (#stackDisplayStyleGapMin mc)
        @ mvrBytes (#stretchStackTopShiftUp mc) @ mvrBytes (#stretchStackBottomShiftDown mc)
        @ mvrBytes (#stretchStackGapAboveMin mc) @ mvrBytes (#stretchStackGapBelowMin mc)
        @ mvrBytes (#fractionNumeratorShiftUp mc) @ mvrBytes (#fractionNumeratorDisplayStyleShiftUp mc)
        @ mvrBytes (#fractionDenominatorShiftDown mc) @ mvrBytes (#fractionDenominatorDisplayStyleShiftDown mc)
        @ mvrBytes (#fractionNumeratorGapMin mc) @ mvrBytes (#fractionNumDisplayStyleGapMin mc)
        @ mvrBytes (#fractionRuleThickness mc) @ mvrBytes (#fractionDenominatorGapMin mc)
        @ mvrBytes (#fractionDenomDisplayStyleGapMin mc) @ mvrBytes (#skewedFractionHorizontalGap mc)
        @ mvrBytes (#skewedFractionVerticalGap mc) @ mvrBytes (#overbarVerticalGap mc)
        @ mvrBytes (#overbarRuleThickness mc) @ mvrBytes (#overbarExtraAscender mc)
        @ mvrBytes (#underbarVerticalGap mc) @ mvrBytes (#underbarRuleThickness mc)
        @ mvrBytes (#underbarExtraDescender mc) @ mvrBytes (#radicalVerticalGap mc)
        @ mvrBytes (#radicalDisplayStyleVerticalGap mc) @ mvrBytes (#radicalRuleThickness mc)
        @ mvrBytes (#radicalExtraAscender mc) @ mvrBytes (#radicalKernBeforeDegree mc)
        @ mvrBytes (#radicalKernAfterDegree mc) @ putI16 (#radicalDegreeBottomRaisePercent mc)
      fun covFmt1 (gids : int list) : Word8.word list =
        putU16 1 @ putU16 (List.length gids) @ List.concat (List.map putU16 gids)
      val icSorted = sortByGid italicsCorrections
      val taSorted = sortByGid topAccents
      fun buildMvrMap pairs =
        let val n = List.length pairs
        in putU16 (4 + n * 4) @ putU16 n @ List.concat (List.map (fn (_, v) => mvrBytes v) pairs) @ covFmt1 (List.map #1 pairs) end
      val icBytes = if List.null icSorted then [] else buildMvrMap icSorted
      val taBytes = if List.null taSorted then [] else buildMvrMap taSorted
      val icOffInGi = if List.null icBytes then 0 else 8
      val taOffInGi = if List.null taBytes then 0 else 8 + List.length icBytes
      val giBytes = putU16 icOffInGi @ putU16 taOffInGi @ putU16 0 @ putU16 0 @ icBytes @ taBytes
      val vvSorted = sortConstructions vertVariants
      val vCnt = List.length vvSorted
      val vCovBytes = if vCnt = 0 then [] else covFmt1 (List.map #1 vvSorted)
      fun buildOneConstruction (_, vars, parts) =
        let
          val varsBytes = List.concat (List.map (fn (g, adv) => putU16 g @ putU16 adv) vars)
          val asmBytes =
            if List.null parts then []
            else mvrBytes 0 @ putU16 (List.length parts)
                 @ List.concat (List.map (fn (g, sc, ec, fa, ext) =>
                     putU16 g @ putU16 sc @ putU16 ec @ putU16 fa @ putU16 (if ext then 1 else 0)) parts)
          val asmRel = if List.null asmBytes then 0 else 4 + List.length varsBytes
        in putU16 asmRel @ putU16 (List.length vars) @ varsBytes @ asmBytes end
      val constrBlobs = List.map buildOneConstruction vvSorted
      val mvHeaderLen = 10 + vCnt * 2
      val vCovOffInMv = if vCnt = 0 then 0 else mvHeaderLen
      fun calcOffs ([], _, acc) = List.rev acc
        | calcOffs (b :: br, cur, acc) = calcOffs (br, cur + List.length b, cur :: acc)
      val constrOffs = calcOffs (constrBlobs, mvHeaderLen + List.length vCovBytes, [])
      val mvBytes =
        putU16 minConnectorOverlap @ putU16 vCovOffInMv @ putU16 0 @ putU16 vCnt @ putU16 0
        @ List.concat (List.map putU16 constrOffs) @ vCovBytes @ List.concat constrBlobs
      val mcOff = 10
      val giOff = mcOff + List.length mcBytes
      val mvOff = giOff + List.length giBytes
    in
      Word8Vector.fromList (putU32 0x00010000 @ putU16 mcOff @ putU16 giOff @ putU16 mvOff @ mcBytes @ giBytes @ mvBytes)
    end
end
