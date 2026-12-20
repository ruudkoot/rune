(* Curved text and math placement along Geom2d segment paths with arc-length
   parameterization, normal offsets, alignment, and upright reading orientation. *)

(* Implements: DRAW_TEXT_PATH *)
structure DrawTextPath :> DRAW_TEXT_PATH =
struct
  structure G = Geom2d

  type arc_seg = {
    seg : G.segment,
    len : real,
    startS : real,
    endS : real
  }

  fun reverseSeg (seg : G.segment) : G.segment =
    case seg of
      G.SegLine (p0, p1) => G.SegLine (p1, p0)
    | G.SegQuad (p0, p1, p2) => G.SegQuad (p2, p1, p0)
    | G.SegCubic (p0, p1, p2, p3) => G.SegCubic (p3, p2, p1, p0)
    | G.SegArc a =>
        G.SegArc {
          from = #to a,
          rx = #rx a,
          ry = #ry a,
          xAxisRotationDeg = #xAxisRotationDeg a,
          largeArc = #largeArc a,
          sweep = not (#sweep a),
          to = #from a
        }

  fun buildArcTable (segs : G.segment list) : arc_seg list * real =
    let
      fun step ([], cum, acc) = (List.rev acc, cum)
        | step (s :: rest, cum, acc) =
            if not (G.isFiniteSegment s) then step (rest, cum, acc)
            else
              let val l = G.segmentLength s
              in
                if not (Real.isFinite l) orelse l <= 1.0e~9 then step (rest, cum, acc)
                else
                  let
                    val nextCum = cum + l
                    val entry : arc_seg = {seg = s, len = l, startS = cum, endS = nextCum}
                  in
                    step (rest, nextCum, entry :: acc)
                  end
              end
    in
      step (segs, 0.0, [])
    end

  fun findSplitT (seg : G.segment, segLen : real, target : real) : real =
    if target <= 0.0 then 0.0
    else if target >= segLen then 1.0
    else
      case seg of
        G.SegLine _ => target / segLen
      | _ =>
          let
            fun bisect (lo, hi, iter) =
              if iter >= 24 orelse hi - lo <= 1.0e~9 then 0.5 * (lo + hi)
              else
                let
                  val mid = 0.5 * (lo + hi)
                  val (left, _) = G.splitSegment (seg, mid)
                  val lLen = G.segmentLength left
                in
                  if Real.abs (lLen - target) <= 1.0e~5 then mid
                  else if lLen < target then bisect (mid, hi, iter + 1)
                  else bisect (lo, mid, iter + 1)
                end
          in
            bisect (0.0, 1.0, 0)
          end

  fun sampleArc (table : arc_seg list, totalLen : real, s : real) : (G.point * G.vec) option =
    if List.null table orelse totalLen <= 1.0e~9 then NONE
    else
      let
        val sc = Real.max (0.0, Real.min (totalLen, s))
        fun find [] = NONE
          | find [last] = SOME last
          | find ((a : arc_seg) :: rest) =
              if sc <= #endS a + 1.0e~9 then SOME a else find rest
      in
        case find table of
          NONE => NONE
        | SOME a =>
            let
              val localS = Real.max (0.0, Real.min (#len a, sc - #startS a))
              val t = findSplitT (#seg a, #len a, localS)
              val pos = G.evalSegment (#seg a, t)
              val tan0 = G.tangentAt (#seg a, t)
              val n = G.norm tan0
              val tan =
                if Real.isFinite n andalso n > 1.0e~12 then G.scaleVec (1.0 / n, tan0)
                else
                  let
                    val angOpt =
                      if t <= 0.5 then G.startAngleRad (#seg a) else G.endAngleRad (#seg a)
                  in
                    case angOpt of
                      SOME ang => G.vec (Math.cos ang, Math.sin ang)
                    | NONE => G.vec (1.0, 0.0)
                  end
            in
              if G.isFinitePoint pos andalso Real.isFinite (#dx tan) andalso Real.isFinite (#dy tan) then
                SOME (pos, tan)
              else NONE
            end
      end

  fun orientTable (upright : bool, path : G.segment list, sStart : real, spanLen : real)
      : arc_seg list * real =
    let
      val (fwdTable, totalLen) = buildArcTable path
    in
      if not upright orelse List.null fwdTable orelse totalLen <= 1.0e~9 then
        (fwdTable, totalLen)
      else
        let
          val s0 = Real.max (0.0, Real.min (totalLen, sStart))
          val s1 = Real.max (0.0, Real.min (totalLen, sStart + Real.max (0.0, spanLen)))
          val shouldFlip =
            case (sampleArc (fwdTable, totalLen, s0), sampleArc (fwdTable, totalLen, s1)) of
              (SOME (p0, _), SOME (p1, _)) =>
                let val dx = #x p1 - #x p0
                in
                  if Real.abs dx > 1.0e~4 then dx < 0.0
                  else
                    let
                      val firstPt = G.segmentStart (#seg (List.hd fwdTable))
                      val lastPt = G.segmentEnd (#seg (List.last fwdTable))
                    in
                      #x lastPt < #x firstPt - 1.0e~4
                    end
                end
            | _ => false
        in
          if shouldFlip then
            let
              val revSegs = List.rev (List.map (fn (a : arc_seg) => reverseSeg (#seg a)) fwdTable)
            in
              buildArcTable revSegs
            end
          else
            (fwdTable, totalLen)
        end
    end

  fun tangentMatrix (pos : G.point, tan : G.vec, normalOffsetPt : real) : G.matrix =
    let
      val nUp = G.vec (#dy tan, ~(#dx tan))
      val basePt = G.addVec (pos, G.scaleVec (normalOffsetPt, nUp))
      val ang = Math.atan2 (#dy tan, #dx tan)
    in
      G.mul (G.translate (#x basePt, #y basePt), G.rotateRad ang)
    end

  fun placeGlyphsAlongPath {path, glyphs, paint, startOffsetPt, normalOffsetPt, upright} =
    if List.null glyphs orelse not (Real.isFinite startOffsetPt) orelse not (Real.isFinite normalOffsetPt) then
      Draw.Empty
    else
      let
        val totalAdv =
          List.foldl (fn (g : FontShape.shaped_glyph, s) => s + #xAdvancePt g) 0.0 glyphs
        val (table, totalLen) = orientTable (upright, path, startOffsetPt, totalAdv)
      in
        if List.null table orelse totalLen <= 1.0e~9 then Draw.Empty
        else
          let
            fun step ([], _, acc) = List.rev acc
              | step ((g : FontShape.shaped_glyph) :: rest, penS, acc) =
                  let
                    val adv = #xAdvancePt g
                    val midS = penS + #xOffsetPt g + 0.5 * adv
                    val acc' =
                      if midS < ~1.0e~6 orelse midS > totalLen + 1.0e~6 then acc
                      else
                        case sampleArc (table, totalLen, midS) of
                          NONE => acc
                        | SOME (pos, tan) =>
                            let
                              val m = tangentMatrix (pos, tan, normalOffsetPt)
                              val localX = ~0.5 * adv
                              val localY = ~(#yOffsetPt g)
                              val g0 : FontShape.shaped_glyph = {
                                font = #font g,
                                glyphId = #glyphId g,
                                codepoint = #codepoint g,
                                cluster = #cluster g,
                                sizePt = #sizePt g,
                                xAdvancePt = adv,
                                yAdvancePt = 0.0,
                                xOffsetPt = 0.0,
                                yOffsetPt = 0.0
                              }
                              val nd =
                                Draw.Transform (m,
                                  Draw.GlyphRun {
                                    origin = G.pt (localX, localY),
                                    glyphs = [g0],
                                    paint = paint
                                  })
                            in
                              nd :: acc
                            end
                  in
                    step (rest, penS + adv, acc')
                  end
            val nodes = step (glyphs, startOffsetPt, [])
          in
            case nodes of
              [] => Draw.Empty
            | [single] => single
            | many => Draw.Group many
          end
      end

  fun glyphAdvancePt (g : FontLayout.positioned_glyph) : real =
    let
      val fm = OpenType.metrics (#font g)
      val hm = OpenType.horizontalMetric (#font g, #glyphId g)
      val upm = Real.fromInt (Int.max (1, #unitsPerEm fm))
    in
      Real.fromInt (#advanceWidth hm) * #sizePt g / upm
    end
    handle OpenType.OpenTypeError _ => 0.0

  fun placeParagraphAlongPath {path, paragraph, paint, align, normalOffsetPt, upright} =
    if List.null (#lines paragraph) orelse not (Real.isFinite normalOffsetPt) then
      Draw.Empty
    else
      let
        val (rawTable, totalLen) = buildArcTable path
      in
        if List.null rawTable orelse totalLen <= 1.0e~9 then Draw.Empty
        else
          let
            val maxW = #widthPt paragraph
            val firstStart =
              case align of
                FontLayout.AlignLeft => 0.0
              | FontLayout.AlignJustify => 0.0
              | FontLayout.AlignCenter => 0.5 * (totalLen - maxW)
              | FontLayout.AlignRight => totalLen - maxW
            val (table, len) = orientTable (upright, path, firstStart, maxW)
            val base0 = #firstBaselineYPt paragraph

            fun placeLine (ln : FontLayout.line, accNodes) =
              let
                val lineW = #widthPt ln
                val lineStart =
                  case align of
                    FontLayout.AlignLeft => 0.0
                  | FontLayout.AlignJustify => 0.0
                  | FontLayout.AlignCenter => 0.5 * (len - lineW)
                  | FontLayout.AlignRight => len - lineW
                val lineNormalOff = normalOffsetPt - (#baselineYPt ln - base0)

                val acc1 =
                  List.foldl (fn (g : FontLayout.positioned_glyph, a) =>
                    let
                      val adv = glyphAdvancePt g
                      val midS = lineStart + #xPt g + 0.5 * adv
                    in
                      if midS < ~1.0e~6 orelse midS > len + 1.0e~6 then a
                      else
                        case sampleArc (table, len, midS) of
                          NONE => a
                        | SOME (pos, tan) =>
                            let
                              val m = tangentMatrix (pos, tan, lineNormalOff)
                              val g0 : FontShape.shaped_glyph = {
                                font = #font g,
                                glyphId = #glyphId g,
                                codepoint = #codepoint g,
                                cluster = #cluster g,
                                sizePt = #sizePt g,
                                xAdvancePt = adv,
                                yAdvancePt = 0.0,
                                xOffsetPt = 0.0,
                                yOffsetPt = 0.0
                              }
                              val nd =
                                Draw.Transform (m,
                                  Draw.GlyphRun {
                                    origin = G.pt (~0.5 * adv, ~(#yPt g)),
                                    glyphs = [g0],
                                    paint = paint
                                  })
                            in
                              nd :: a
                            end
                    end) accNodes (#glyphs ln)

                val acc2 =
                  List.foldl (fn (r : FontLayout.rule_box, a) =>
                    if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then a
                    else
                      let
                        val rw = #widthPt r
                        val rh = #heightPt r
                        val midS = lineStart + #xPt r + 0.5 * rw
                      in
                        if midS < ~1.0e~6 orelse midS > len + 1.0e~6 then a
                        else
                          case sampleArc (table, len, midS) of
                            NONE => a
                          | SOME (pos, tan) =>
                              let
                                val m = tangentMatrix (pos, tan, lineNormalOff)
                                val yBot = ~(#yPt r)
                                val yTop = yBot - rh
                                val rectCs = DrawPath.rect {
                                  minX = ~0.5 * rw, minY = yTop,
                                  maxX = 0.5 * rw, maxY = yBot
                                }
                                val nd =
                                  Draw.Transform (m,
                                    Draw.Fill {
                                      contours = rectCs,
                                      rule = Draw.NonZero,
                                      paint = paint
                                    })
                              in
                                nd :: a
                              end
                      end) acc1 (#rules ln)
              in
                acc2
              end

            val allNodes = List.rev (List.foldl placeLine [] (#lines paragraph))
          in
            case allNodes of
              [] => Draw.Empty
            | [single] => single
            | many => Draw.Group many
          end
      end
end
