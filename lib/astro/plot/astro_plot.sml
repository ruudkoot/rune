(* Publication-grade astronomical vector graphics and plotting bridge over
   `lib/astro`, `lib/draw`, `lib/viz`, and `lib/plot`.

   Implements: ASTRO_PLOT *)
structure AstroPlot :> ASTRO_PLOT =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  type wcs_panel_config = {
    sizePt : real * real,
    title : string option,
    imageConfig : AstroImage.render_config,
    gridFrameOpt : AstroFrame.frame option,
    showGraticule : bool,
    graticuleColor : Color.t,
    showCompass : bool,
    scaleBarArcsec : real option,
    apertures : AstroPhot.aperture list,
    regions : AstroVo.region list,
    matchedStars : AstroSolve.star_match list
  }

  datatype sky_projection =
      SkyMollweide
    | SkyAitoff
    | SkyHammer
    | SkyOrthographic of {centerLonDeg : real, centerLatDeg : real}
    | SkyGnomonic of {centerLonDeg : real, centerLatDeg : real, fovDeg : real}

  type allsky_config = {
    sizePt : real * real,
    title : string option,
    projection : sky_projection,
    palette : (real * Color.t) list,
    stretch : AstroImage.stretch,
    vminOpt : real option,
    vmaxOpt : real option,
    showGraticule : bool,
    showColorbar : bool,
    unitLabel : string option
  }

  val defaultWcsPanelConfig : wcs_panel_config = {
    sizePt = (420.0, 360.0),
    title = NONE,
    imageConfig = AstroImage.defaultRenderConfig,
    gridFrameOpt = NONE,
    showGraticule = true,
    graticuleColor = Color.fromRgba8 (130, 220, 255, 0.72),
    showCompass = true,
    scaleBarArcsec = NONE,
    apertures = [],
    regions = [],
    matchedStars = []
  }

  val defaultAllSkyConfig : allsky_config = {
    sizePt = (480.0, 260.0),
    title = NONE,
    projection = SkyMollweide,
    palette = ColorPalette.viridis,
    stretch = AstroImage.Linear,
    vminOpt = NONE,
    vmaxOpt = NONE,
    showGraticule = true,
    showColorbar = true,
    unitLabel = NONE
  }

  val pi = AstroConst.pi
  val halfPi = 0.5 * pi
  val twoPi = AstroConst.twoPi
  val degToRad = AstroConst.degToRad
  val radToDeg = AstroConst.radToDeg

  fun fail (code, ctx, msg) =
    raise AstroError.AstroError {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)

  fun ensureFinite (ctx, name, x) =
    if Real.isFinite x then x
    else invalidArg (ctx, name ^ " must be finite")

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun clamp01 (x : real) : real = clamp (0.0, 1.0, x)

  fun wrapPiRad (r : real) : real =
    let
      val w = Real.rem (r + pi, twoPi)
      val w' = if w < 0.0 then w + twoPi else w
      val res = w' - pi
    in
      if res >= pi then res - twoPi else res
    end

  fun wrap2PiRad (r : real) : real =
    let
      val w = Real.rem (r, twoPi)
    in
      if w < 0.0 then w + twoPi else w
    end

  fun fmtRealFixed (prec : int, x : real) : string =
    let
      val s = Real.fmt (StringCvt.FIX (SOME prec)) x
    in
      String.map (fn #"~" => #"-" | c => c) s
    end

  fun layoutText (book : FontBook.t, sizePt : real, align : FontLayout.align, text : string)
      : FontLayout.paragraph =
    let
      val opts : FontLayout.paragraph_options = {
        book = book,
        typeface = #typeface VizTheme.publication,
        sizePt = sizePt,
        maxWidthPt = NONE,
        lineHeightFactor = 1.15,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
        align = align,
        tabularNums = true
      }
    in
      FontLayout.layoutMixedMath opts text
      handle _ =>
        (FontLayout.layoutParagraph opts text
         handle _ => {lines = [], widthPt = 0.0, heightPt = sizePt, firstBaselineYPt = sizePt * 0.8})
    end

  fun drawTextAt (book : FontBook.t, x : real, y : real, sizePt : real,
                  align : FontLayout.align, col : Color.t, text : string) : Draw.node =
    let
      val para = layoutText (book, sizePt, align, text)
      val ox =
        case align of
          FontLayout.AlignLeft => x
        | FontLayout.AlignCenter => x - 0.5 * #widthPt para
        | FontLayout.AlignRight => x - #widthPt para
        | FontLayout.AlignJustify => x
    in
      Draw.Paragraph {
        origin = G2.pt (ox, y),
        paragraph = para,
        paint = Draw.Solid col
      }
    end

  fun isEquatorialFrame (f : AstroFrame.frame) : bool =
    case f of
      AstroFrame.ICRS => true
    | AstroFrame.GCRS => true
    | AstroFrame.CIRS => true
    | AstroFrame.HADec => true
    | AstroFrame.FK5 _ => true
    | AstroFrame.FK4 _ => true
    | _ => false

  fun frameLabelPair (f : AstroFrame.frame) : string * string =
    case f of
      AstroFrame.Galactic => ("Galactic Longitude l", "Galactic Latitude b")
    | AstroFrame.Supergalactic => ("Supergalactic Lon SGL", "Supergalactic Lat SGB")
    | AstroFrame.AltAz => ("Azimuth", "Altitude")
    | AstroFrame.GeocentricMeanEcliptic _ => ("Ecliptic Longitude", "Ecliptic Latitude")
    | AstroFrame.GeocentricTrueEcliptic _ => ("Ecliptic Longitude", "Ecliptic Latitude")
    | AstroFrame.HeliocentricMeanEcliptic _ => ("Heliocentric Lon", "Heliocentric Lat")
    | AstroFrame.BarycentricMeanEcliptic _ => ("Barycentric Lon", "Barycentric Lat")
    | AstroFrame.HADec => ("Hour Angle", "Declination")
    | _ => ("Right Ascension", "Declination")

  (* ---- Polyline Clipping / Splitting & Helpers ---- *)

  fun splitJumpPolyline (maxJumpPt : real, pts : G2.point list) : G2.point list list =
    case pts of
      [] => []
    | p0 :: rest =>
        let
          fun loop ([], curRev, acc) =
                let val seg = List.rev curRev
                in List.rev (if List.length seg >= 2 then seg :: acc else acc) end
            | loop (p :: ps, curRev, acc) =
                let
                  val prev = List.hd curRev
                  val d = G2.dist (prev, p)
                in
                  if d > maxJumpPt then
                    let
                      val seg = List.rev curRev
                      val acc' = if List.length seg >= 2 then seg :: acc else acc
                    in
                      loop (ps, [p], acc')
                    end
                  else
                    loop (ps, p :: curRev, acc)
                end
        in
          loop (rest, [p0], [])
        end

  fun strokePolylines (segs : G2.point list list, style : P.stroke_style, col : Color.t) : Draw.node =
    let
      val contours =
        List.foldl (fn (pts, acc) =>
          if List.length pts < 2 then acc
          else P.polyline (Vector.fromList pts) @ acc) [] segs
    in
      if List.null contours then Draw.Empty
      else
        Draw.Stroke {
          contours = contours,
          style = style,
          paint = Draw.Solid col
        }
    end

  val niceDegSteps : real list = [
    60.0, 30.0, 15.0, 10.0, 5.0, 2.0, 1.0,
    0.5, 0.25, 1.0 / 6.0, 1.0 / 12.0, 1.0 / 30.0, 1.0 / 60.0,
    0.5 / 60.0, 0.25 / 60.0, 1.0 / 360.0, 1.0 / 720.0, 1.0 / 1800.0, 1.0 / 3600.0
  ]

  fun chooseNiceStepDeg (spanDeg : real, targetLines : int) : real =
    let
      val ideal = Real.max (1.0 / 3600.0, spanDeg / Real.fromInt (Int.max (2, targetLines)))
      fun pick [] = 1.0 / 3600.0
        | pick [last] = last
        | pick (s :: rest) =
            if s <= ideal * 1.35 then s
            else pick rest
    in
      pick niceDegSteps
    end

  fun generateGridValues (lo : real, hi : real, step : real) : real list =
    if step <= 0.0 orelse hi < lo then []
    else
      let
        val k0 = Real.ceil (lo / step - 1.0e~9)
        val k1 = Real.floor (hi / step + 1.0e~9)
        val count = Int.min (32, k1 - k0 + 1)
      in
        if count <= 0 then []
        else List.tabulate (count, fn i => Real.fromInt (k0 + i) * step)
      end

  fun drawArrow (p0 : G2.point, p1 : G2.point, headLenPt : real, widthPt : real, col : Color.t) : Draw.node =
    let
      val dx = #x p1 - #x p0
      val dy = #y p1 - #y p0
      val len = Math.sqrt (dx * dx + dy * dy)
    in
      if len < 1.0e~6 then Draw.Empty
      else
        let
          val ux = dx / len
          val uy = dy / len
          val px = ~uy
          val py = ux
          val hw = 0.45 * headLenPt
          val basePt = G2.pt (#x p1 - headLenPt * ux, #y p1 - headLenPt * uy)
          val w1 = G2.pt (#x basePt + hw * px, #y basePt + hw * py)
          val w2 = G2.pt (#x basePt - hw * px, #y basePt - hw * py)
          val shaft = Draw.Stroke {
            contours = P.polyline (Vector.fromList [p0, basePt]),
            style = {widthPt = widthPt, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
            paint = Draw.Solid col
          }
          val head = Draw.Fill {
            contours = P.polygon (Vector.fromList [p1, w1, w2]),
            rule = Draw.NonZero,
            paint = Draw.Solid col
          }
        in
          Draw.Group [shaft, head]
        end
    end

  (* ---- WCS Sky Image Panel ---- *)

  fun wcsImagePanel (cfg : wcs_panel_config)
                    {image : FitsArray.t, wcs : Wcs.t, obsCtx : AstroFrame.obs_context} : VizFigure.panel =
    let
      val ctx = "AstroPlot.wcsImagePanel"
      val (w, h) =
        case FitsArray.shape image of
          [ww, hh] =>
            if ww <= 0 orelse hh <= 0 then
              invalidArg (ctx, "image dimensions must be positive")
            else (ww, hh)
        | _ => invalidArg (ctx, "image must be a 2D FitsArray.t")
      val nativeFrame =
        case Wcs.celestialFrame wcs of
          SOME f => f
        | NONE => invalidArg (ctx, "WCS has no celestial coordinate axes")
      val gridFrame = Option.getOpt (#gridFrameOpt cfg, nativeFrame)
      val flipY = #flipY (#imageConfig cfg)
      val renderedImg = AstroImage.toImage (#imageConfig cfg) image
      val th = VizTheme.publication
      val nominalSize = #sizePt cfg
    in
      VizFigure.makePanel {
        sizePt = nominalSize,
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (panelW0, panelH0) = Option.getOpt (overrideSizePt, nominalSize)
            val panelW = if Real.isFinite panelW0 andalso panelW0 > 40.0 then panelW0 else 420.0
            val panelH = if Real.isFinite panelH0 andalso panelH0 > 40.0 then panelH0 else 360.0
            val hasTitle = case #title cfg of SOME s => String.size s > 0 | NONE => false
            val topPad = if hasTitle then 26.0 else 12.0
            val leftPad = 68.0
            val rightPad = 16.0
            val bottomPad = 38.0
            val availW = Real.max (40.0, panelW - leftPad - rightPad)
            val availH = Real.max (40.0, panelH - topPad - bottomPad)
            val fw = Real.fromInt w
            val fh = Real.fromInt h
            val pxScale = Real.min (availW / fw, availH / fh)
            val imgW = fw * pxScale
            val imgH = fh * pxScale
            val plotX0 = leftPad + 0.5 * (availW - imgW)
            val plotY0 = topPad + 0.5 * (availH - imgH)
            val plotBox : G2.box = {
              minX = plotX0,
              minY = plotY0,
              maxX = plotX0 + imgW,
              maxY = plotY0 + imgH
            }

            fun pixToScreen (px : real, py : real) : G2.point =
              let
                val sx = plotX0 + ((px + 0.5) / fw) * imgW
                val sy =
                  if flipY then plotY0 + (1.0 - (py + 0.5) / fh) * imgH
                  else plotY0 + ((py + 0.5) / fh) * imgH
              in
                G2.pt (sx, sy)
              end

            fun tryPixToSkyGrid (px : real, py : real) : AstroFrame.sky_coord option =
              let
                val c = Wcs.pixToSky Wcs.ZeroBased wcs (px, py)
                val c' = AstroFrame.transform obsCtx gridFrame c
              in
                SOME c'
              end
              handle AstroError.AstroError _ => NONE

            fun trySkyGridToPix (lonDeg : real, latDeg : real) : (real * real) option =
              let
                val c : AstroFrame.sky_coord = {
                  frame = gridFrame,
                  lon = AstroConst.wrap2Pi (AstroConst.deg lonDeg),
                  lat = AstroConst.deg (clamp (~90.0, 90.0, latDeg)),
                  distancePc = NONE
                }
                val (px, py) = Wcs.skyToPix Wcs.ZeroBased obsCtx wcs c
              in
                if Real.isFinite px andalso Real.isFinite py then SOME (px, py) else NONE
              end
              handle AstroError.AstroError _ => NONE

            (* Estimate sky bounding box in gridFrame by sampling 9x9 points *)
            val skySamples =
              let
                val acc = ref []
                fun syLoop j =
                  if j > 8 then ()
                  else
                    let
                      val py = ~0.5 + (Real.fromInt j / 8.0) * fh
                      fun sxLoop i =
                        if i > 8 then ()
                        else
                          let val px = ~0.5 + (Real.fromInt i / 8.0) * fw
                          in
                            (case tryPixToSkyGrid (px, py) of
                               SOME c => acc := c :: !acc
                             | NONE => ());
                            sxLoop (i + 1)
                          end
                    in
                      sxLoop 0;
                      syLoop (j + 1)
                    end
              in
                syLoop 0;
                !acc
              end

            val (lonMinDeg, lonMaxDeg, latMinDeg, latMaxDeg) =
              case skySamples of
                [] => (0.0, 360.0, ~90.0, 90.0)
              | c0 :: _ =>
                  let
                    val (sc, cc, laMin, laMax) =
                      List.foldl (fn (c, (ss, ccAcc, mn, mx)) =>
                        let
                          val lr = AstroConst.toRad (#lon c)
                          val bd = AstroConst.toDeg (#lat c)
                        in
                          (ss + Math.sin lr, ccAcc + Math.cos lr, Real.min (mn, bd), Real.max (mx, bd))
                        end) (0.0, 0.0, 90.0, ~90.0) skySamples
                    val meanLonRad =
                      if Real.abs sc < 1.0e~9 andalso Real.abs cc < 1.0e~9 then AstroConst.toRad (#lon c0)
                      else Math.atan2 (sc, cc)
                    val (offMin, offMax) =
                      List.foldl (fn (c, (mn, mx)) =>
                        let val d = wrapPiRad (AstroConst.toRad (#lon c) - meanLonRad) * radToDeg
                        in (Real.min (mn, d), Real.max (mx, d)) end) (180.0, ~180.0) skySamples
                    val meanDeg = wrap2PiRad meanLonRad * radToDeg
                    val (loL, hiL) =
                      if offMax - offMin > 290.0 then (0.0, 360.0)
                      else (meanDeg + offMin, meanDeg + offMax)
                    val padLat = Real.max (1.0e~4, 0.08 * (laMax - laMin))
                    val padLon = Real.max (1.0e~4, 0.08 * (hiL - loL))
                  in
                    (loL - padLon, hiL + padLon,
                     clamp (~89.999, 89.999, laMin - padLat),
                     clamp (~89.999, 89.999, laMax + padLat))
                  end

            val lonSpan = Real.max (1.0e~4, lonMaxDeg - lonMinDeg)
            val latSpan = Real.max (1.0e~4, latMaxDeg - latMinDeg)
            val lonStep =
              if isEquatorialFrame gridFrame then
                chooseNiceStepDeg (lonSpan, 4)
              else
                chooseNiceStepDeg (lonSpan, 5)
            val latStep = chooseNiceStepDeg (latSpan, 4)
            val lonLines = generateGridValues (lonMinDeg, lonMaxDeg, lonStep)
            val latLines = generateGridValues (latMinDeg, latMaxDeg, latStep)

            val maxJumpPt = 0.45 * Real.max (imgW, imgH)
            val gratStyle : P.stroke_style = {
              widthPt = 0.65, cap = P.CapRound, join = P.JoinRound, dash = [2.5, 2.5], dashOffset = 0.0
            }

            fun sampleMeridian (lonDeg : real) : G2.point list list =
              let
                val nSteps = 48
                fun collect (i, curPts, segs) =
                  if i > nSteps then
                    let val segs' = if List.length curPts >= 2 then List.rev curPts :: segs else segs
                    in List.rev segs' end
                  else
                    let
                      val t = Real.fromInt i / Real.fromInt nSteps
                      val latD = latMinDeg + t * (latMaxDeg - latMinDeg)
                    in
                      case trySkyGridToPix (lonDeg, latD) of
                        NONE =>
                          let val segs' = if List.length curPts >= 2 then List.rev curPts :: segs else segs
                          in collect (i + 1, [], segs') end
                      | SOME (px, py) =>
                          let val pt = pixToScreen (px, py)
                          in collect (i + 1, pt :: curPts, segs) end
                    end
                val rawSegs = collect (0, [], [])
              in
                List.concat (List.map (fn s => splitJumpPolyline (maxJumpPt, s)) rawSegs)
              end

            fun sampleParallel (latDeg : real) : G2.point list list =
              let
                val nSteps = 48
                fun collect (i, curPts, segs) =
                  if i > nSteps then
                    let val segs' = if List.length curPts >= 2 then List.rev curPts :: segs else segs
                    in List.rev segs' end
                  else
                    let
                      val t = Real.fromInt i / Real.fromInt nSteps
                      val lonD = lonMinDeg + t * (lonMaxDeg - lonMinDeg)
                    in
                      case trySkyGridToPix (lonD, latDeg) of
                        NONE =>
                          let val segs' = if List.length curPts >= 2 then List.rev curPts :: segs else segs
                          in collect (i + 1, [], segs') end
                      | SOME (px, py) =>
                          let val pt = pixToScreen (px, py)
                          in collect (i + 1, pt :: curPts, segs) end
                    end
                val rawSegs = collect (0, [], [])
              in
                List.concat (List.map (fn s => splitJumpPolyline (maxJumpPt, s)) rawSegs)
              end

            val graticuleNode =
              if not (#showGraticule cfg) then Draw.Empty
              else
                let
                  val merSegs = List.concat (List.map sampleMeridian lonLines)
                  val parSegs = List.concat (List.map sampleParallel latLines)
                in
                  strokePolylines (merSegs @ parSegs, gratStyle, #graticuleColor cfg)
                end

            (* Border HMS / DMS ticks along bottom and left edges *)
            val ticksAndLabelsNode =
              let
                val nEdge = 120
                val bottomPy = if flipY then ~0.5 else fh - 0.5
                val leftPx = ~0.5
                val tickCol = #foreground th

                fun fmtLonDeg d =
                  let val a = AstroConst.wrap2Pi (AstroConst.deg d)
                  in
                    if isEquatorialFrame gridFrame then
                      AstroConst.formatHms {precision = 0, sep = ":"} a
                    else
                      AstroConst.formatDms {precision = 1, sep = ":", alwaysSign = false} a
                  end

                fun fmtLatDeg d =
                  AstroConst.formatDms {precision = 0, sep = ":", alwaysSign = true}
                    (AstroConst.deg (clamp (~90.0, 90.0, d)))

                (* Sample bottom edge for longitude crossings *)
                fun findBottomCrossings (i, prevOpt, lastLabelX, acc) =
                  if i > nEdge then List.rev acc
                  else
                    let
                      val px = ~0.5 + (Real.fromInt i / Real.fromInt nEdge) * fw
                    in
                      case tryPixToSkyGrid (px, bottomPy) of
                        NONE => findBottomCrossings (i + 1, NONE, lastLabelX, acc)
                      | SOME c =>
                          let
                            val lonD = AstroConst.toDeg (#lon c)
                            val sx = #x (pixToScreen (px, bottomPy))
                          in
                            case prevOpt of
                              NONE => findBottomCrossings (i + 1, SOME (sx, lonD), lastLabelX, acc)
                            | SOME (psx, pLon) =>
                                let
                                  val dDiff = wrapPiRad ((lonD - pLon) * degToRad) * radToDeg
                                  val hitOpt =
                                    List.foldl (fn (gDeg, best) =>
                                      let
                                        val gW = wrap2PiRad (gDeg * degToRad) * radToDeg
                                        val offP = wrapPiRad ((gW - pLon) * degToRad) * radToDeg
                                        val offC = wrapPiRad ((gW - lonD) * degToRad) * radToDeg
                                      in
                                        if Real.abs dDiff < 60.0 andalso offP * offC <= 0.0
                                           andalso Real.abs (offC - offP) > 1.0e~12 then
                                          let
                                            val frac = Real.abs offP / (Real.abs offP + Real.abs offC)
                                          in
                                            SOME (psx + frac * (sx - psx), gW)
                                          end
                                        else best
                                      end) NONE lonLines
                                in
                                  case hitOpt of
                                    SOME (tx, gDeg) =>
                                      if Real.abs (tx - lastLabelX) >= 52.0 then
                                        findBottomCrossings (i + 1, SOME (sx, lonD), tx, (tx, fmtLonDeg gDeg) :: acc)
                                      else
                                        findBottomCrossings (i + 1, SOME (sx, lonD), lastLabelX, acc)
                                  | NONE => findBottomCrossings (i + 1, SOME (sx, lonD), lastLabelX, acc)
                                end
                          end
                    end

                (* Sample left edge for latitude crossings *)
                fun findLeftCrossings (i, prevOpt, lastLabelY, acc) =
                  if i > nEdge then List.rev acc
                  else
                    let
                      val py = ~0.5 + (Real.fromInt i / Real.fromInt nEdge) * fh
                    in
                      case tryPixToSkyGrid (leftPx, py) of
                        NONE => findLeftCrossings (i + 1, NONE, lastLabelY, acc)
                      | SOME c =>
                          let
                            val latD = AstroConst.toDeg (#lat c)
                            val sy = #y (pixToScreen (leftPx, py))
                          in
                            case prevOpt of
                              NONE => findLeftCrossings (i + 1, SOME (sy, latD), lastLabelY, acc)
                            | SOME (psy, pLat) =>
                                let
                                  val hitOpt =
                                    List.foldl (fn (gDeg, best) =>
                                      if (pLat - gDeg) * (latD - gDeg) <= 0.0
                                         andalso Real.abs (latD - pLat) > 1.0e~12 then
                                        let
                                          val frac = Real.abs (gDeg - pLat) / Real.abs (latD - pLat)
                                        in
                                          SOME (psy + frac * (sy - psy), gDeg)
                                        end
                                      else best) NONE latLines
                                in
                                  case hitOpt of
                                    SOME (ty, gDeg) =>
                                      if Real.abs (ty - lastLabelY) >= 22.0 then
                                        findLeftCrossings (i + 1, SOME (sy, latD), ty, (ty, fmtLatDeg gDeg) :: acc)
                                      else
                                        findLeftCrossings (i + 1, SOME (sy, latD), lastLabelY, acc)
                                  | NONE => findLeftCrossings (i + 1, SOME (sy, latD), lastLabelY, acc)
                                end
                          end
                    end

                val xTicks = findBottomCrossings (0, NONE, ~1.0e9, [])
                val yTicks = findLeftCrossings (0, NONE, ~1.0e9, [])
                val tickStyle : P.stroke_style = {
                  widthPt = 0.8, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0
                }
                val xNodes = List.map (fn (tx, lbl) =>
                  Draw.Group [
                    Draw.Stroke {
                      contours = P.polyline (Vector.fromList [G2.pt (tx, #maxY plotBox), G2.pt (tx, #maxY plotBox + 4.0)]),
                      style = tickStyle,
                      paint = Draw.Solid tickCol
                    },
                    drawTextAt (book, tx, #maxY plotBox + 6.0, 7.5, FontLayout.AlignCenter, tickCol, lbl)
                  ]) xTicks
                val yNodes = List.map (fn (ty, lbl) =>
                  Draw.Group [
                    Draw.Stroke {
                      contours = P.polyline (Vector.fromList [G2.pt (#minX plotBox - 4.0, ty), G2.pt (#minX plotBox, ty)]),
                      style = tickStyle,
                      paint = Draw.Solid tickCol
                    },
                    drawTextAt (book, #minX plotBox - 6.0, ty - 4.5, 7.5, FontLayout.AlignRight, tickCol, lbl)
                  ]) yTicks
                val (xLbl, yLbl) = frameLabelPair gridFrame
                val xAxisLbl = drawTextAt (book, 0.5 * (#minX plotBox + #maxX plotBox), #maxY plotBox + 20.0,
                                           8.5, FontLayout.AlignCenter, tickCol, xLbl)
                val yAxisLbl = Draw.Transform (
                  G2.mul (G2.translate (12.0, 0.5 * (#minY plotBox + #maxY plotBox)), G2.rotateDeg ~90.0),
                  drawTextAt (book, 0.0, ~4.5, 8.5, FontLayout.AlignCenter, tickCol, yLbl))
              in
                Draw.Group (xNodes @ yNodes @ [xAxisLbl, yAxisLbl])
              end

            (* N/E Orientation Compass *)
            val compassNode =
              if not (#showCompass cfg) then Draw.Empty
              else
                let
                  val cx = 0.5 * Real.fromInt (w - 1)
                  val cy = 0.5 * Real.fromInt (h - 1)
                  val (sxA, syA) = Wcs.pixelScaleArcsec wcs
                  val fovDeg = Real.max (1.0e~4, 0.05 * Real.max (fw * sxA, fh * syA) / 3600.0)
                  val stepAng = AstroConst.deg (Real.min (3.0, fovDeg))
                in
                  case tryPixToSkyGrid (cx, cy) of
                    NONE => Draw.Empty
                  | SOME c0 =>
                      let
                        val cN = AstroFrame.offsetBy {origin = c0, posAngle = AstroConst.deg 0.0, separation = stepAng}
                        val cE = AstroFrame.offsetBy {origin = c0, posAngle = AstroConst.deg 90.0, separation = stepAng}
                      in
                        case (trySkyGridToPix (AstroConst.toDeg (#lon c0), AstroConst.toDeg (#lat c0)),
                              trySkyGridToPix (AstroConst.toDeg (#lon cN), AstroConst.toDeg (#lat cN)),
                              trySkyGridToPix (AstroConst.toDeg (#lon cE), AstroConst.toDeg (#lat cE))) of
                          (SOME p0, SOME pN, SOME pE) =>
                            let
                              val s0 = pixToScreen p0
                              val sN = pixToScreen pN
                              val sE = pixToScreen pE
                              val dN = G2.normalize (G2.subPt (sN, s0))
                              val dE = G2.normalize (G2.subPt (sE, s0))
                              val anchor = G2.pt (#maxX plotBox - 32.0, #minY plotBox + 32.0)
                              val armLen = 20.0
                              val tipN = G2.addVec (anchor, G2.scaleVec (armLen, dN))
                              val tipE = G2.addVec (anchor, G2.scaleVec (armLen, dE))
                              val lblN = G2.addVec (anchor, G2.scaleVec (armLen + 6.0, dN))
                              val lblE = G2.addVec (anchor, G2.scaleVec (armLen + 6.0, dE))
                              val compCol = Color.fromRgb8 (255, 225, 110)
                            in
                              Draw.Group [
                                drawArrow (anchor, tipN, 5.0, 1.3, compCol),
                                drawArrow (anchor, tipE, 5.0, 1.3, compCol),
                                Draw.labelHalo {
                                  haloColor = Color.withAlpha 0.7 Color.black,
                                  haloWidthPt = 1.0,
                                  node = drawTextAt (book, #x lblN, #y lblN - 4.5, 7.5, FontLayout.AlignCenter, compCol, "N")
                                },
                                Draw.labelHalo {
                                  haloColor = Color.withAlpha 0.7 Color.black,
                                  haloWidthPt = 1.0,
                                  node = drawTextAt (book, #x lblE, #y lblE - 4.5, 7.5, FontLayout.AlignCenter, compCol, "E")
                                }
                              ]
                            end
                        | _ => Draw.Empty
                      end
                end

            (* Angular scale bar *)
            val scaleBarNode =
              case #scaleBarArcsec cfg of
                NONE => Draw.Empty
              | SOME arcsecLen =>
                  if not (Real.isFinite arcsecLen) orelse arcsecLen <= 0.0 then Draw.Empty
                  else
                    let
                      val (sxA, syA) = Wcs.pixelScaleArcsec wcs
                      val avgScale = 0.5 * (sxA + syA)
                      val barPt = (arcsecLen / Real.max (1.0e~9, avgScale)) * pxScale
                      val barPtClamped = Real.min (0.45 * imgW, Real.max (8.0, barPt))
                      val x1 = #maxX plotBox - 14.0
                      val x0 = x1 - barPtClamped
                      val y = #maxY plotBox - 16.0
                      val barCol = Color.white
                      val lbl =
                        if arcsecLen >= 3600.0 then fmtRealFixed (2, arcsecLen / 3600.0) ^ " deg"
                        else if arcsecLen >= 60.0 then fmtRealFixed (1, arcsecLen / 60.0) ^ "'"
                        else fmtRealFixed (1, arcsecLen) ^ "\""
                      val st : P.stroke_style = {
                        widthPt = 1.6, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0
                      }
                    in
                      Draw.Group [
                        Draw.Stroke {
                          contours =
                            P.polyline (Vector.fromList [G2.pt (x0, y), G2.pt (x1, y)])
                            @ P.polyline (Vector.fromList [G2.pt (x0, y - 3.0), G2.pt (x0, y + 3.0)])
                            @ P.polyline (Vector.fromList [G2.pt (x1, y - 3.0), G2.pt (x1, y + 3.0)]),
                          style = st,
                          paint = Draw.Solid barCol
                        },
                        Draw.labelHalo {
                          haloColor = Color.withAlpha 0.7 Color.black,
                          haloWidthPt = 1.0,
                          node = drawTextAt (book, 0.5 * (x0 + x1), y - 12.0, 7.5, FontLayout.AlignCenter, barCol, lbl)
                        }
                      ]
                    end

            (* Apertures *)
            fun drawEllipseScreen (cx : real, cy : real, a : real, b : real, thetaRad : real,
                                   style : P.stroke_style, col : Color.t) : Draw.node =
              let
                val c = pixToScreen (cx, cy)
                val degScreen = (if flipY then ~thetaRad else thetaRad) * radToDeg
                val contours = P.ellipse (G2.origin, a * pxScale, b * pxScale)
                val m = G2.mul (G2.translate (#x c, #y c), G2.rotateDeg degScreen)
              in
                Draw.Transform (m, Draw.Stroke {contours = contours, style = style, paint = Draw.Solid col})
              end

            val apStyle : P.stroke_style = {
              widthPt = 1.2, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0
            }
            val apCol = Color.fromRgb8 (80, 240, 170)

            val aperturesNode = Draw.Group (List.map (fn ap =>
              case ap of
                AstroPhot.CircleAp {x, y, r} =>
                  Draw.Stroke {
                    contours = P.circle (pixToScreen (x, y), r * pxScale),
                    style = apStyle,
                    paint = Draw.Solid apCol
                  }
              | AstroPhot.CircularAnnulus {x, y, rIn, rOut} =>
                  let val c = pixToScreen (x, y)
                  in
                    Draw.Stroke {
                      contours = P.circle (c, rIn * pxScale) @ P.circle (c, rOut * pxScale),
                      style = apStyle,
                      paint = Draw.Solid apCol
                    }
                  end
              | AstroPhot.EllipseAp {x, y, a, b, thetaRad} =>
                  drawEllipseScreen (x, y, a, b, thetaRad, apStyle, apCol)
              | AstroPhot.EllipticalAnnulus {x, y, aIn, aOut, bOut, thetaRad} =>
                  let val bIn = if aOut > 0.0 then aIn * (bOut / aOut) else aIn
                  in
                    Draw.Group [
                      drawEllipseScreen (x, y, aIn, bIn, thetaRad, apStyle, apCol),
                      drawEllipseScreen (x, y, aOut, bOut, thetaRad, apStyle, apCol)
                    ]
                  end) (#apertures cfg))

            (* Regions *)
            val (pixScaleXArcsec, pixScaleYArcsec) = Wcs.pixelScaleArcsec wcs
            val degPerPixAvg = Real.max (1.0e~9, 0.5 * (pixScaleXArcsec + pixScaleYArcsec) / 3600.0)

            fun regionToNode (reg : AstroVo.region) : Draw.node =
              let
                val col =
                  case #color reg of
                    NONE => Color.fromRgb8 (255, 190, 60)
                  | SOME cStr => Option.getOpt (Color.parse cStr, Color.fromRgb8 (255, 190, 60))
                val dash = if #includeRegion reg then [] else [4.0, 3.0]
                val st : P.stroke_style = {
                  widthPt = 1.2, cap = P.CapRound, join = P.JoinRound, dash = dash, dashOffset = 0.0
                }
                fun toScreenPt (xVal, yVal) : G2.point option =
                  case #coordSys reg of
                    AstroVo.RegionPixel => SOME (pixToScreen (xVal, yVal))
                  | AstroVo.RegionSky rf =>
                      (let
                         val c : AstroFrame.sky_coord = {
                           frame = rf,
                           lon = AstroConst.wrap2Pi (AstroConst.deg xVal),
                           lat = AstroConst.deg (clamp (~90.0, 90.0, yVal)),
                           distancePc = NONE
                         }
                         val (px, py) = Wcs.skyToPix Wcs.ZeroBased obsCtx wcs c
                       in
                         if Real.isFinite px andalso Real.isFinite py then SOME (pixToScreen (px, py))
                         else NONE
                       end
                       handle AstroError.AstroError _ => NONE)
                fun radToPt rVal =
                  case #coordSys reg of
                    AstroVo.RegionPixel => rVal * pxScale
                  | AstroVo.RegionSky _ => (rVal / degPerPixAvg) * pxScale
              in
                case #shape reg of
                  AstroVo.RegCircle {cx, cy, radius} =>
                    (case toScreenPt (cx, cy) of
                       SOME c => Draw.Stroke {contours = P.circle (c, radToPt radius), style = st, paint = Draw.Solid col}
                     | NONE => Draw.Empty)
                | AstroVo.RegAnnulus {cx, cy, innerRadius, outerRadius} =>
                    (case toScreenPt (cx, cy) of
                       SOME c =>
                         Draw.Stroke {
                           contours = P.circle (c, radToPt innerRadius) @ P.circle (c, radToPt outerRadius),
                           style = st,
                           paint = Draw.Solid col
                         }
                     | NONE => Draw.Empty)
                | AstroVo.RegEllipse {cx, cy, semiMajor, semiMinor, angleDeg} =>
                    (case toScreenPt (cx, cy) of
                       SOME c =>
                         let
                           val degS = if flipY then ~angleDeg else angleDeg
                           val m = G2.mul (G2.translate (#x c, #y c), G2.rotateDeg degS)
                         in
                           Draw.Transform (m, Draw.Stroke {
                             contours = P.ellipse (G2.origin, radToPt semiMajor, radToPt semiMinor),
                             style = st,
                             paint = Draw.Solid col
                           })
                         end
                     | NONE => Draw.Empty)
                | AstroVo.RegBox {cx, cy, width, height, angleDeg} =>
                    (case toScreenPt (cx, cy) of
                       SOME c =>
                         let
                           val hw = 0.5 * radToPt width
                           val hh = 0.5 * radToPt height
                           val degS = if flipY then ~angleDeg else angleDeg
                           val m = G2.mul (G2.translate (#x c, #y c), G2.rotateDeg degS)
                         in
                           Draw.Transform (m, Draw.Stroke {
                             contours = P.rect {minX = ~hw, minY = ~hh, maxX = hw, maxY = hh},
                             style = st,
                             paint = Draw.Solid col
                           })
                         end
                     | NONE => Draw.Empty)
                | AstroVo.RegPolygon pts =>
                    let val sPts = List.mapPartial toScreenPt pts
                    in
                      if List.length sPts < 2 then Draw.Empty
                      else Draw.Stroke {contours = P.polygon (Vector.fromList sPts), style = st, paint = Draw.Solid col}
                    end
                | AstroVo.RegPoint {x, y} =>
                    (case toScreenPt (x, y) of
                       SOME c =>
                         Draw.Stroke {
                           contours =
                             P.polyline (Vector.fromList [G2.pt (#x c - 4.0, #y c), G2.pt (#x c + 4.0, #y c)])
                             @ P.polyline (Vector.fromList [G2.pt (#x c, #y c - 4.0), G2.pt (#x c, #y c + 4.0)]),
                           style = st,
                           paint = Draw.Solid col
                         }
                     | NONE => Draw.Empty)
                | AstroVo.RegLine {x1, y1, x2, y2} =>
                    (case (toScreenPt (x1, y1), toScreenPt (x2, y2)) of
                       (SOME p1, SOME p2) =>
                         Draw.Stroke {contours = P.polyline (Vector.fromList [p1, p2]), style = st, paint = Draw.Solid col}
                     | _ => Draw.Empty)
                | AstroVo.RegText {x, y, label} =>
                    (case toScreenPt (x, y) of
                       SOME c => drawTextAt (book, #x c, #y c - 4.5, 8.0, FontLayout.AlignLeft, col, label)
                     | NONE => Draw.Empty)
              end

            val regionsNode = Draw.Group (List.map regionToNode (#regions cfg))

            (* Matched stars *)
            val matchCol = Color.fromRgb8 (255, 95, 130)
            val matchStyle : P.stroke_style = {
              widthPt = 1.1, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0
            }
            val matchedNode = Draw.Group (List.map (fn (m : AstroSolve.star_match) =>
              let val c = pixToScreen (#predictedX m, #predictedY m)
              in
                Draw.Stroke {
                  contours =
                    P.circle (c, 5.0)
                    @ P.polyline (Vector.fromList [G2.pt (#x c - 7.5, #y c), G2.pt (#x c - 3.0, #y c)])
                    @ P.polyline (Vector.fromList [G2.pt (#x c + 3.0, #y c), G2.pt (#x c + 7.5, #y c)])
                    @ P.polyline (Vector.fromList [G2.pt (#x c, #y c - 7.5), G2.pt (#x c, #y c - 3.0)])
                    @ P.polyline (Vector.fromList [G2.pt (#x c, #y c + 3.0), G2.pt (#x c, #y c + 7.5)]),
                  style = matchStyle,
                  paint = Draw.Solid matchCol
                }
              end) (#matchedStars cfg))

            val clippedContent = Draw.Clip {
              contours = P.rect plotBox,
              rule = Draw.NonZero,
              child = Draw.Group [
                Draw.Raster {image = renderedImg, dest = plotBox, bilinear = false},
                graticuleNode,
                aperturesNode,
                regionsNode,
                matchedNode,
                compassNode,
                scaleBarNode
              ]
            }

            val borderNode = Draw.Stroke {
              contours = P.rect plotBox,
              style = {widthPt = 1.0, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
              paint = Draw.Solid (#borderColor th)
            }

            val titleNode =
              case #title cfg of
                NONE => Draw.Empty
              | SOME t =>
                  if String.size t = 0 then Draw.Empty
                  else drawTextAt (book, 0.5 * panelW, 5.0, #titleSizePt th, FontLayout.AlignCenter, #foreground th, t)
          in
            {
              scene = {
                widthPt = panelW,
                heightPt = panelH,
                background = SOME (#background th),
                root = Draw.Group [clippedContent, borderNode, ticksAndLabelsNode, titleNode]
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end

  (* ---- Spherical Projections (Mollweide, Aitoff, Hammer, Orthographic, Gnomonic) ---- *)

  type proj_ops = {
    aspect : real, (* width / height *)
    isOval : bool,
    fwd : real * real -> (real * real) option, (* (lonRad, latRad) -> (u, v) in [-1, 1]^2 *)
    inv : real * real -> (real * real) option  (* (u, v) in [-1, 1]^2 -> (lonRad, latRad) *)
  }

  fun solveMollweideTheta (latRad : real) : real =
    if Real.abs latRad >= halfPi - 1.0e~12 then
      if latRad >= 0.0 then halfPi else ~halfPi
    else
      let
        val rhs = pi * Math.sin latRad
        fun newton (iter, th) =
          if iter >= 12 then th
          else
            let
              val f = 2.0 * th + Math.sin (2.0 * th) - rhs
              val df = 2.0 + 2.0 * Math.cos (2.0 * th)
            in
              if Real.abs f < 1.0e~13 orelse Real.abs df < 1.0e~14 then th
              else newton (iter + 1, clamp (~halfPi, halfPi, th - f / df))
            end
      in
        newton (0, latRad)
      end

  fun aitoffFwdRaw (lonNegRad : real, latRad : real) : real * real =
    let
      val halfLon = 0.5 * lonNegRad
      val cLat = Math.cos latRad
      val cosA = clamp (~1.0, 1.0, cLat * Math.cos halfLon)
      val alpha = Math.acos cosA
      val sincA = if alpha < 1.0e~12 then 1.0 else Math.sin alpha / alpha
      val x = 2.0 * cLat * Math.sin halfLon / sincA
      val y = Math.sin latRad / sincA
    in
      (x / pi, y / halfPi)
    end

  fun makeProjOps (ctx : string, proj : sky_projection) : proj_ops =
    case proj of
      SkyMollweide =>
        {
          aspect = 2.0,
          isOval = true,
          fwd = fn (lonRad, latRad) =>
            let
              val lonW = wrapPiRad lonRad
              val th = solveMollweideTheta latRad
              (* Astronomical East-left convention: u = -(lon / pi) * cos(theta) *)
              val u = ~(lonW / pi) * Math.cos th
              val v = Math.sin th
            in
              SOME (u, v)
            end,
          inv = fn (u, v) =>
            if u * u + v * v > 1.0 then NONE
            else
              let
                val th = Math.asin (clamp (~1.0, 1.0, v))
                val cTh = Math.cos th
              in
                if cTh < 1.0e~12 then
                  SOME (0.0, if v >= 0.0 then halfPi else ~halfPi)
                else
                  let
                    val lon = ~(pi * u) / cTh
                  in
                    if Real.abs lon > pi then NONE
                    else
                      let
                        val sLat = clamp (~1.0, 1.0, (2.0 * th + Math.sin (2.0 * th)) / pi)
                      in
                        SOME (wrap2PiRad lon, Math.asin sLat)
                      end
                  end
              end
        }
    | SkyHammer =>
        {
          aspect = 2.0,
          isOval = true,
          fwd = fn (lonRad, latRad) =>
            let
              val lonW = ~(wrapPiRad lonRad) (* East-left *)
              val halfLon = 0.5 * lonW
              val cLat = Math.cos latRad
              val denom = Math.sqrt (Real.max (1.0e~15, 1.0 + cLat * Math.cos halfLon))
              val u = (cLat * Math.sin halfLon) / denom
              val v = Math.sin latRad / denom
            in
              SOME (u, v)
            end,
          inv = fn (u, v) =>
            if u * u + v * v > 1.0 then NONE
            else
              let
                val z2 = 1.0 - 0.5 * u * u - 0.5 * v * v
              in
                if z2 <= 0.0 then NONE
                else
                  let
                    val z = Math.sqrt z2
                    val xRaw = u * 2.0 * Math.sqrt 2.0
                    val yRaw = v * Math.sqrt 2.0
                    val lonNeg = 2.0 * Math.atan2 (z * xRaw, 2.0 * (2.0 * z2 - 1.0))
                    val lat = Math.asin (clamp (~1.0, 1.0, z * yRaw))
                  in
                    SOME (wrap2PiRad (~lonNeg), lat)
                  end
              end
        }
    | SkyAitoff =>
        {
          aspect = 2.0,
          isOval = true,
          fwd = fn (lonRad, latRad) =>
            let val lonNeg = ~(wrapPiRad lonRad)
            in SOME (aitoffFwdRaw (lonNeg, latRad)) end,
          inv = fn (u, v) =>
            if u * u + v * v > 1.0 then NONE
            else
              let
                (* 2D finite-difference Newton-Raphson from scaled initial guess *)
                val eps = 1.0e~6
                fun solve (iter, lam, phi) =
                  if iter >= 16 then (lam, phi)
                  else
                    let
                      val (fu, fv) = aitoffFwdRaw (lam, phi)
                      val du = fu - u
                      val dv = fv - v
                    in
                      if Real.abs du < 1.0e~11 andalso Real.abs dv < 1.0e~11 then (lam, phi)
                      else
                        let
                          val (uL, vL) = aitoffFwdRaw (lam + eps, phi)
                          val (uP, vP) = aitoffFwdRaw (lam, phi + eps)
                          val j11 = (uL - fu) / eps
                          val j21 = (vL - fv) / eps
                          val j12 = (uP - fu) / eps
                          val j22 = (vP - fv) / eps
                          val det = j11 * j22 - j12 * j21
                        in
                          if Real.abs det < 1.0e~14 then (lam, phi)
                          else
                            let
                              val dLam = (du * j22 - dv * j12) / det
                              val dPhi = (j11 * dv - j21 * du) / det
                            in
                              solve (iter + 1,
                                     clamp (~pi, pi, lam - dLam),
                                     clamp (~halfPi, halfPi, phi - dPhi))
                            end
                        end
                    end
                val (lam, phi) = solve (0, clamp (~pi, pi, u * pi), clamp (~halfPi, halfPi, v * halfPi))
                val (cu, cv) = aitoffFwdRaw (lam, phi)
              in
                if Real.abs (cu - u) > 1.0e~4 orelse Real.abs (cv - v) > 1.0e~4 then NONE
                else SOME (wrap2PiRad (~lam), phi)
              end
        }
    | SkyOrthographic {centerLonDeg, centerLatDeg} =>
        let
          val lon0 = ensureFinite (ctx, "centerLonDeg", centerLonDeg) * degToRad
          val lat0Deg = ensureFinite (ctx, "centerLatDeg", centerLatDeg)
          val _ = if lat0Deg < ~90.0 orelse lat0Deg > 90.0 then
                    invalidArg (ctx, "centerLatDeg must be in [-90, 90]")
                  else ()
          val lat0 = lat0Deg * degToRad
          val s0 = Math.sin lat0
          val c0 = Math.cos lat0
        in
          {
            aspect = 1.0,
            isOval = true,
            fwd = fn (lonRad, latRad) =>
              let
                val dLon = lonRad - lon0
                val s = Math.sin latRad
                val c = Math.cos latRad
                val cosC = s0 * s + c0 * c * Math.cos dLon
              in
                if cosC < ~1.0e~9 then NONE
                else
                  let
                    val u = ~(c * Math.sin dLon)
                    val v = c0 * s - s0 * c * Math.cos dLon
                  in
                    SOME (u, v)
                  end
              end,
            inv = fn (u, v) =>
              let
                val rho2 = u * u + v * v
              in
                if rho2 > 1.0 then NONE
                else if rho2 < 1.0e~24 then SOME (wrap2PiRad lon0, lat0)
                else
                  let
                    val rho = Math.sqrt rho2
                    val sinC = rho
                    val cosC = Math.sqrt (Real.max (0.0, 1.0 - rho2))
                    val lat = Math.asin (clamp (~1.0, 1.0, cosC * s0 + (v * sinC * c0) / rho))
                    val lon = lon0 + Math.atan2 (~u * sinC, rho * c0 * cosC - v * s0 * sinC)
                  in
                    SOME (wrap2PiRad lon, lat)
                  end
              end
          }
        end
    | SkyGnomonic {centerLonDeg, centerLatDeg, fovDeg} =>
        let
          val lon0 = ensureFinite (ctx, "centerLonDeg", centerLonDeg) * degToRad
          val lat0Deg = ensureFinite (ctx, "centerLatDeg", centerLatDeg)
          val fov = ensureFinite (ctx, "fovDeg", fovDeg)
          val _ =
            if lat0Deg < ~90.0 orelse lat0Deg > 90.0 then
              invalidArg (ctx, "centerLatDeg must be in [-90, 90]")
            else if fov <= 0.0 orelse fov >= 170.0 then
              invalidArg (ctx, "Gnomonic fovDeg must be in (0, 170)")
            else ()
          val lat0 = lat0Deg * degToRad
          val s0 = Math.sin lat0
          val c0 = Math.cos lat0
          val halfR = Math.tan (0.5 * fov * degToRad)
        in
          {
            aspect = 1.0,
            isOval = false,
            fwd = fn (lonRad, latRad) =>
              let
                val dLon = lonRad - lon0
                val s = Math.sin latRad
                val c = Math.cos latRad
                val cosC = s0 * s + c0 * c * Math.cos dLon
              in
                if cosC <= 0.05 then NONE
                else
                  let
                    val x = ~(c * Math.sin dLon) / cosC
                    val y = (c0 * s - s0 * c * Math.cos dLon) / cosC
                    val u = x / halfR
                    val v = y / halfR
                  in
                    if Real.abs u > 1.5 orelse Real.abs v > 1.5 then NONE
                    else SOME (u, v)
                  end
              end,
            inv = fn (u, v) =>
              let
                val x = u * halfR
                val y = v * halfR
                val rho = Math.sqrt (x * x + y * y)
              in
                if rho < 1.0e~14 then SOME (wrap2PiRad lon0, lat0)
                else
                  let
                    val c = Math.atan rho
                    val sinC = Math.sin c
                    val cosC = Math.cos c
                    val lat = Math.asin (clamp (~1.0, 1.0, cosC * s0 + (y * sinC * c0) / rho))
                    val lon = lon0 + Math.atan2 (~x * sinC, rho * c0 * cosC - y * s0 * sinC)
                  in
                    SOME (wrap2PiRad lon, lat)
                  end
              end
          }
        end

  fun renderAllSkyGraticule (ops : proj_ops, proj : sky_projection, mapBox : G2.box, col : Color.t) : Draw.node =
    let
      val mapW = #maxX mapBox - #minX mapBox
      val mapH = #maxY mapBox - #minY mapBox
      fun uvToScreen (u, v) =
        G2.pt (#minX mapBox + 0.5 * (u + 1.0) * mapW,
               #minY mapBox + 0.5 * (1.0 - v) * mapH)
      val maxJumpPt = 0.25 * Real.max (mapW, mapH)
      val gratStyle : P.stroke_style = {
        widthPt = 0.55, cap = P.CapRound, join = P.JoinRound, dash = [2.0, 2.0], dashOffset = 0.0
      }
      val borderStyle : P.stroke_style = {
        widthPt = 1.0, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0
      }
      val (lonDegs, latDegs) =
        case proj of
          SkyGnomonic {centerLonDeg, centerLatDeg, fovDeg} =>
            let
              val step = chooseNiceStepDeg (fovDeg, 4)
              val loLat = clamp (~85.0, 85.0, centerLatDeg - 0.6 * fovDeg)
              val hiLat = clamp (~85.0, 85.0, centerLatDeg + 0.6 * fovDeg)
              val cLatCos = Real.max (0.15, Math.cos (centerLatDeg * degToRad))
              val lonSpan = Real.min (360.0, fovDeg / cLatCos)
              val lons = generateGridValues (centerLonDeg - 0.6 * lonSpan, centerLonDeg + 0.6 * lonSpan, step)
              val lats = generateGridValues (loLat, hiLat, step)
            in
              (lons, lats)
            end
        | _ =>
            ([~150.0, ~120.0, ~90.0, ~60.0, ~30.0, 0.0, 30.0, 60.0, 90.0, 120.0, 150.0],
             [~60.0, ~30.0, 0.0, 30.0, 60.0])

      fun sampleCurve (pts : (real * real) list) : G2.point list list =
        let
          fun loop ([], curRev, acc) =
                let val seg = List.rev curRev
                in List.rev (if List.length seg >= 2 then seg :: acc else acc) end
            | loop ((lonD, latD) :: rest, curRev, acc) =
                case #fwd ops (lonD * degToRad, latD * degToRad) of
                  NONE =>
                    let val seg = List.rev curRev
                        val acc' = if List.length seg >= 2 then seg :: acc else acc
                    in loop (rest, [], acc') end
                | SOME (u, v) =>
                    loop (rest, uvToScreen (u, v) :: curRev, acc)
          val raw = loop (pts, [], [])
        in
          List.concat (List.map (fn s => splitJumpPolyline (maxJumpPt, s)) raw)
        end

      val merSegs = List.concat (List.map (fn lonD =>
        sampleCurve (List.tabulate (49, fn i => (lonD, ~88.0 + Real.fromInt i * (176.0 / 48.0))))) lonDegs)
      val parSegs = List.concat (List.map (fn latD =>
        sampleCurve (List.tabulate (73, fn i => (~179.99 + Real.fromInt i * (359.98 / 72.0), latD)))) latDegs)

      val borderNode =
        if #isOval ops then
          Draw.Stroke {
            contours = P.ellipse (G2.boxCenter mapBox, 0.5 * mapW, 0.5 * mapH),
            style = borderStyle,
            paint = Draw.Solid col
          }
        else
          Draw.Stroke {
            contours = P.rect mapBox,
            style = borderStyle,
            paint = Draw.Solid col
          }
    in
      Draw.Group [
        Draw.Clip {
          contours = if #isOval ops then P.ellipse (G2.boxCenter mapBox, 0.5 * mapW, 0.5 * mapH) else P.rect mapBox,
          rule = Draw.NonZero,
          child = strokePolylines (merSegs @ parSegs, gratStyle, col)
        },
        borderNode
      ]
    end

  fun renderMocOverlays (book : FontBook.t, ops : proj_ops, mapBox : G2.box,
                         overlays : (AstroMoc.smoc * Color.t) list) : Draw.node =
    let
      val _ = book
      val mapW = #maxX mapBox - #minX mapBox
      val mapH = #maxY mapBox - #minY mapBox
      fun uvToScreen (u, v) =
        G2.pt (#minX mapBox + 0.5 * (u + 1.0) * mapW,
               #minY mapBox + 0.5 * (1.0 - v) * mapH)
      val maxJumpPt = 0.25 * Real.max (mapW, mapH)
      val st : P.stroke_style = {
        widthPt = 1.1, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0
      }
      val clipNode =
        if #isOval ops then P.ellipse (G2.boxCenter mapBox, 0.5 * mapW, 0.5 * mapH)
        else P.rect mapBox
      val nodes = List.map (fn (smoc0, col) =>
        let
          val uniqs0 = AstroMoc.smocToUniqs smoc0
          val smoc =
            if Vector.length uniqs0 > 2000 then
              AstroMoc.smocDegrade (Int.min (5, AstroMoc.smocMaxOrder smoc0), smoc0)
            else smoc0
          val uniqs = AstroMoc.smocToUniqs smoc
          val nU = Vector.length uniqs
          fun buildCell (i, acc) =
            if i >= nU then acc
            else
              let
                val (ord, pix) = Healpix.fromUniq (Vector.sub (uniqs, i))
                val nside = Healpix.orderToNside ord
                val bVecs = Healpix.boundaries (Healpix.Nested, nside) {pix = pix, step = 2}
                val nB = Vector.length bVecs
                val ptsRev =
                  let
                    fun loop (k, pAcc) =
                      if k >= nB then pAcc
                      else
                        let
                          val v = Vector.sub (bVecs, k)
                          val {lon, lat} = AstroConst.unitToSpherical v
                        in
                          case #fwd ops (AstroConst.toRad lon, AstroConst.toRad lat) of
                            NONE => loop (k + 1, pAcc)
                          | SOME (pu, pv) => loop (k + 1, uvToScreen (pu, pv) :: pAcc)
                        end
                  in
                    loop (0, [])
                  end
              in
                case ptsRev of
                  [] => buildCell (i + 1, acc)
                | pLast :: _ =>
                    let
                      val closed = List.rev (pLast :: ptsRev)
                      val segs = splitJumpPolyline (maxJumpPt, closed)
                    in
                      buildCell (i + 1, segs @ acc)
                    end
              end
          val allSegs = buildCell (0, [])
        in
          strokePolylines (allSegs, st, col)
        end) overlays
    in
      Draw.Clip {
        contours = clipNode,
        rule = Draw.NonZero,
        child = Draw.Group nodes
      }
    end

  fun renderScatterPoints (ops : proj_ops, mapBox : G2.box,
                           pts : (AstroFrame.sky_coord * Color.t) list) : Draw.node =
    let
      val mapW = #maxX mapBox - #minX mapBox
      val mapH = #maxY mapBox - #minY mapBox
      fun uvToScreen (u, v) =
        G2.pt (#minX mapBox + 0.5 * (u + 1.0) * mapW,
               #minY mapBox + 0.5 * (1.0 - v) * mapH)
      val clipNode =
        if #isOval ops then P.ellipse (G2.boxCenter mapBox, 0.5 * mapW, 0.5 * mapH)
        else P.rect mapBox
      val nodes = List.mapPartial (fn (sc, col) =>
        case #fwd ops (AstroConst.toRad (#lon sc), AstroConst.toRad (#lat sc)) of
          NONE => NONE
        | SOME (u, v) =>
            let val p = uvToScreen (u, v)
            in
              SOME (Draw.FillAndStroke {
                contours = P.circle (p, 2.8),
                rule = Draw.NonZero,
                fill = Draw.Solid col,
                style = {widthPt = 0.6, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
                stroke = Draw.Solid Color.white
              })
            end) pts
    in
      Draw.Clip {
        contours = clipNode,
        rule = Draw.NonZero,
        child = Draw.Group nodes
      }
    end

  fun renderColorbar (book : FontBook.t, barBox : G2.box, stops : (real * Color.t) list,
                      vmin : real, vmax : real, unitOpt : string option, fgCol : Color.t) : Draw.node =
    let
      val effStops = if List.null stops then AstroImage.grayscalePalette else stops
      val barW = #maxX barBox - #minX barBox
      val barH = #maxY barBox - #minY barBox
      val nSteps = 64
      val stepW = barW / Real.fromInt nSteps
      val swatches = List.tabulate (nSteps, fn i =>
        let
          val t = (Real.fromInt i + 0.5) / Real.fromInt nSteps
          val col = ColorPalette.ramp ColorPalette.InterpOklab effStops t
          val x0 = #minX barBox + Real.fromInt i * stepW
        in
          Draw.Fill {
            contours = P.rect {minX = x0, minY = #minY barBox, maxX = x0 + stepW + 0.4, maxY = #maxY barBox},
            rule = Draw.NonZero,
            paint = Draw.Solid col
          }
        end)
      val border = Draw.Stroke {
        contours = P.rect barBox,
        style = {widthPt = 0.7, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
        paint = Draw.Solid fgCol
      }
      val ticks =
        if Real.<= (vmax, vmin) then
          [{value = vmin, label = fmtRealFixed (2, vmin), major = true}]
        else
          VizScale.ticks {
            scale = VizScale.Linear,
            minVal = vmin,
            maxVal = vmax,
            targetCount = 5,
            availablePt = barW,
            labelSizePt = 7.5
          }
      val span = if vmax > vmin then vmax - vmin else 1.0
      val tickNodes = List.mapPartial (fn (tk : VizScale.tick) =>
        if not (#major tk) then NONE
        else
          let
            val frac = clamp01 ((#value tk - vmin) / span)
            val tx = #minX barBox + frac * barW
          in
            SOME (Draw.Group [
              Draw.Stroke {
                contours = P.polyline (Vector.fromList [G2.pt (tx, #maxY barBox), G2.pt (tx, #maxY barBox + 3.0)]),
                style = {widthPt = 0.7, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                paint = Draw.Solid fgCol
              },
              drawTextAt (book, tx, #maxY barBox + 4.0, 7.5, FontLayout.AlignCenter, fgCol, #label tk)
            ])
          end) ticks
      val unitNode =
        case unitOpt of
          NONE => Draw.Empty
        | SOME u =>
            if String.size u = 0 then Draw.Empty
            else drawTextAt (book, #maxX barBox + 8.0, #minY barBox + 0.5 * barH - 4.0, 8.0, FontLayout.AlignLeft, fgCol, u)
    in
      Draw.Group (swatches @ [border, unitNode] @ tickNodes)
    end

  fun makeStretchScalarFn (st : AstroImage.stretch, vmin : real, vmax : real) : real -> real =
    let
      val span = vmax - vmin
      fun norm v = if span <= 0.0 then 0.5 else clamp01 ((v - vmin) / span)
    in
      case st of
        AstroImage.Linear => norm
      | AstroImage.Sqrt => (fn v => Math.sqrt (norm v))
      | AstroImage.Squared => (fn v => let val x = norm v in x * x end)
      | AstroImage.Log {a} =>
          let val denom = Math.ln (Real.max (1.0e~12, a) + 1.0)
          in fn v => clamp01 (Math.ln (Real.max (0.0, a) * norm v + 1.0) / denom) end
      | AstroImage.Asinh {a} =>
          let
            val a0 = Real.max (1.0e~12, a)
            fun asinh x = Math.ln (x + Math.sqrt (x * x + 1.0))
            val denom = asinh (1.0 / a0)
          in
            fn v => clamp01 (asinh (norm v / a0) / denom)
          end
      | AstroImage.Sinh {a} =>
          let
            val a0 = Real.max (1.0e~12, a)
          in
            if 1.0 / a0 > 700.0 then fn v => clamp01 (Math.exp ((norm v - 1.0) / a0))
            else
              let
                fun sinh x = 0.5 * (Math.exp x - Math.exp (~x))
                val denom = sinh (1.0 / a0)
              in
                fn v => clamp01 (sinh (norm v / a0) / denom)
              end
          end
      | AstroImage.Power {exponent} =>
          let val e = Real.max (1.0e~12, exponent)
          in fn v => clamp01 (Math.pow (norm v, e)) end
      | AstroImage.HistEq _ => norm
    end

  (* ---- HEALPix Panel ---- *)

  fun healpixPanel (cfg : allsky_config)
                   {ordering : Healpix.ordering,
                    nside : Int64.int,
                    values : real vector,
                    mocOverlays : (AstroMoc.smoc * Color.t) list,
                    scatterPoints : (AstroFrame.sky_coord * Color.t) list} : VizFigure.panel =
    let
      val ctx = "AstroPlot.healpixPanel"
      val npixW = Healpix.nsideToNpix nside
      val npix = Word64.toInt npixW
      val () =
        if Vector.length values <> npix then
          invalidArg (ctx, "values length does not match 12 * nside^2")
        else ()
      val ops = makeProjOps (ctx, #projection cfg)
      val (autoMin, autoMax) =
        let
          fun loop (i, mn, mx, any) =
            if i >= npix then (if any then (mn, mx) else (0.0, 1.0))
            else
              let val v = Vector.sub (values, i)
              in
                if Real.isFinite v andalso Real.abs (v - Healpix.unseen) > 1.0e24 then
                  loop (i + 1, Real.min (mn, v), Real.max (mx, v), true)
                else
                  loop (i + 1, mn, mx, any)
              end
        in
          loop (0, Real.posInf, Real.negInf, false)
        end
      val vmin =
        case #vminOpt cfg of
          SOME v => ensureFinite (ctx, "vminOpt", v)
        | NONE => autoMin
      val vmax =
        case #vmaxOpt cfg of
          SOME v => ensureFinite (ctx, "vmaxOpt", v)
        | NONE => autoMax
      val stretchFn = makeStretchScalarFn (#stretch cfg, vmin, vmax)
      val stops = if List.null (#palette cfg) then AstroImage.grayscalePalette else #palette cfg
      val lutSize = 512
      val lut = Array.tabulate (lutSize + 1, fn i =>
        let
          val t = Real.fromInt i / Real.fromInt lutSize
          val c = ColorPalette.ramp ColorPalette.InterpOklab stops t
        in
          Color.toSrgb8 c
        end)

      val rastH = 260
      val rastW = Real.round (Real.fromInt rastH * (#aspect ops))
      val rastImg = Image.Buffer.withBuffer {
        width = rastW,
        height = rastH,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated
      } (fn buf =>
        let
          val fw = Real.fromInt rastW
          val fh = Real.fromInt rastH
          fun loopY iy =
            if iy >= rastH then ()
            else
              let
                val v = 1.0 - 2.0 * ((Real.fromInt iy + 0.5) / fh)
                fun loopX ix =
                  if ix >= rastW then ()
                  else
                    let
                      val u = 2.0 * ((Real.fromInt ix + 0.5) / fw) - 1.0
                    in
                      (case #inv ops (u, v) of
                         NONE => Image.Buffer.setRgba8 (buf, ix, iy, (0w0, 0w0, 0w0, 0w0))
                       | SOME (lonR, latR) =>
                           let
                             val theta = clamp (0.0, pi, halfPi - latR)
                             val phi = wrap2PiRad lonR
                             val pix = Healpix.ang2pix (ordering, nside) {theta = theta, phi = phi}
                             val valR = Vector.sub (values, Word64.toInt pix)
                           in
                             if not (Real.isFinite valR) orelse Real.abs (valR - Healpix.unseen) <= 1.0e24 then
                               Image.Buffer.setRgba8 (buf, ix, iy, (0w180, 0w180, 0w185, 0w255))
                             else
                               let
                                 val t = stretchFn valR
                                 val idx = Int.min (lutSize, Int.max (0, Real.round (t * Real.fromInt lutSize)))
                                 val {r, g, b, ...} = Array.sub (lut, idx)
                               in
                                 Image.Buffer.setRgba8 (buf, ix, iy, (r, g, b, 0w255))
                               end
                           end);
                      loopX (ix + 1)
                    end
              in
                loopX 0;
                loopY (iy + 1)
              end
        in
          loopY 0
        end)

      val th = VizTheme.publication
      val nominalSize = #sizePt cfg
    in
      VizFigure.makePanel {
        sizePt = nominalSize,
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (panelW0, panelH0) = Option.getOpt (overrideSizePt, nominalSize)
            val panelW = if Real.isFinite panelW0 andalso panelW0 > 60.0 then panelW0 else 480.0
            val panelH = if Real.isFinite panelH0 andalso panelH0 > 60.0 then panelH0 else 260.0
            val hasTitle = case #title cfg of SOME s => String.size s > 0 | NONE => false
            val topPad = if hasTitle then 26.0 else 10.0
            val bottomPad = if #showColorbar cfg then 38.0 else 12.0
            val sidePad = 16.0
            val availW = Real.max (40.0, panelW - 2.0 * sidePad)
            val availH = Real.max (40.0, panelH - topPad - bottomPad)
            val asp = #aspect ops
            val (mapW, mapH) =
              if availW / availH > asp then (availH * asp, availH)
              else (availW, availW / asp)
            val mapX0 = sidePad + 0.5 * (availW - mapW)
            val mapY0 = topPad + 0.5 * (availH - mapH)
            val mapBox : G2.box = {minX = mapX0, minY = mapY0, maxX = mapX0 + mapW, maxY = mapY0 + mapH}
            val rasterNode = Draw.Raster {image = rastImg, dest = mapBox, bilinear = true}
            val gratNode =
              if #showGraticule cfg then
                renderAllSkyGraticule (ops, #projection cfg, mapBox, Color.withAlpha 0.45 (#foreground th))
              else Draw.Empty
            val mocNode = renderMocOverlays (book, ops, mapBox, mocOverlays)
            val ptsNode = renderScatterPoints (ops, mapBox, scatterPoints)
            val cbNode =
              if #showColorbar cfg then
                let
                  val cbW = Real.min (mapW, 0.72 * panelW)
                  val cbX0 = 0.5 * (panelW - cbW)
                  val cbBox : G2.box = {
                    minX = cbX0,
                    minY = #maxY mapBox + 8.0,
                    maxX = cbX0 + cbW,
                    maxY = #maxY mapBox + 18.0
                  }
                in
                  renderColorbar (book, cbBox, stops, vmin, vmax, #unitLabel cfg, #foreground th)
                end
              else Draw.Empty
            val titleNode =
              case #title cfg of
                NONE => Draw.Empty
              | SOME t =>
                  if String.size t = 0 then Draw.Empty
                  else drawTextAt (book, 0.5 * panelW, 5.0, #titleSizePt th, FontLayout.AlignCenter, #foreground th, t)
          in
            {
              scene = {
                widthPt = panelW,
                heightPt = panelH,
                background = SOME (#background th),
                root = Draw.Group [rasterNode, gratNode, mocNode, ptsNode, cbNode, titleNode]
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end

  (* ---- MOC Panel ---- *)

  fun mocPanel (cfg : allsky_config) (mocs : (string * AstroMoc.smoc * Color.t) list) : VizFigure.panel =
    let
      val ctx = "AstroPlot.mocPanel"
      val ops = makeProjOps (ctx, #projection cfg)
      val rastH = 240
      val rastW = Real.round (Real.fromInt rastH * (#aspect ops))
      val rastImg = Image.Buffer.withBuffer {
        width = rastW,
        height = rastH,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated
      } (fn buf =>
        let
          val fw = Real.fromInt rastW
          val fh = Real.fromInt rastH
          val mocInfos = List.map (fn (_, smoc, col) =>
            let val {r, g, b, ...} = Color.toSrgb8 col
            in (smoc, Real.fromInt (Word8.toInt r), Real.fromInt (Word8.toInt g), Real.fromInt (Word8.toInt b)) end) mocs
          fun loopY iy =
            if iy >= rastH then ()
            else
              let
                val v = 1.0 - 2.0 * ((Real.fromInt iy + 0.5) / fh)
                fun loopX ix =
                  if ix >= rastW then ()
                  else
                    let
                      val u = 2.0 * ((Real.fromInt ix + 0.5) / fw) - 1.0
                    in
                      (case #inv ops (u, v) of
                         NONE => Image.Buffer.setRgba8 (buf, ix, iy, (0w0, 0w0, 0w0, 0w0))
                       | SOME (lonR, latR) =>
                           let
                             val pt = {lon = AstroConst.rad (wrap2PiRad lonR), lat = AstroConst.rad latR}
                             val (sr, sg, sb, cnt) =
                               List.foldl (fn ((sm, r, g, b), (ar, ag, ab, c)) =>
                                 if AstroMoc.smocContains (sm, pt) then (ar + r, ag + g, ab + b, c + 1)
                                 else (ar, ag, ab, c)) (0.0, 0.0, 0.0, 0) mocInfos
                           in
                             if cnt = 0 then
                               Image.Buffer.setRgba8 (buf, ix, iy, (0w244, 0w245, 0w248, 0w255))
                             else
                               let
                                 val fc = Real.fromInt cnt
                                 val rb = Word8.fromInt (Int.min (255, Real.round (sr / fc)))
                                 val gb = Word8.fromInt (Int.min (255, Real.round (sg / fc)))
                                 val bb = Word8.fromInt (Int.min (255, Real.round (sb / fc)))
                               in
                                 Image.Buffer.setRgba8 (buf, ix, iy, (rb, gb, bb, 0w165))
                               end
                           end);
                      loopX (ix + 1)
                    end
              in
                loopX 0;
                loopY (iy + 1)
              end
        in
          loopY 0
        end)

      val th = VizTheme.publication
      val nominalSize = #sizePt cfg
      val overlays = List.map (fn (_, smoc, col) => (smoc, col)) mocs
    in
      VizFigure.makePanel {
        sizePt = nominalSize,
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (panelW0, panelH0) = Option.getOpt (overrideSizePt, nominalSize)
            val panelW = if Real.isFinite panelW0 andalso panelW0 > 60.0 then panelW0 else 480.0
            val panelH = if Real.isFinite panelH0 andalso panelH0 > 60.0 then panelH0 else 260.0
            val hasTitle = case #title cfg of SOME s => String.size s > 0 | NONE => false
            val hasLegend = not (List.null mocs)
            val topPad = if hasTitle then 26.0 else 10.0
            val bottomPad = if hasLegend then 28.0 else 12.0
            val sidePad = 16.0
            val availW = Real.max (40.0, panelW - 2.0 * sidePad)
            val availH = Real.max (40.0, panelH - topPad - bottomPad)
            val asp = #aspect ops
            val (mapW, mapH) =
              if availW / availH > asp then (availH * asp, availH)
              else (availW, availW / asp)
            val mapX0 = sidePad + 0.5 * (availW - mapW)
            val mapY0 = topPad + 0.5 * (availH - mapH)
            val mapBox : G2.box = {minX = mapX0, minY = mapY0, maxX = mapX0 + mapW, maxY = mapY0 + mapH}
            val rasterNode = Draw.Raster {image = rastImg, dest = mapBox, bilinear = true}
            val gratNode =
              if #showGraticule cfg then
                renderAllSkyGraticule (ops, #projection cfg, mapBox, Color.withAlpha 0.45 (#foreground th))
              else Draw.Empty
            val mocNode = renderMocOverlays (book, ops, mapBox, overlays)
            val legendNode =
              if not hasLegend then Draw.Empty
              else
                let
                  val yLeg = #maxY mapBox + 8.0
                  val nItems = List.length mocs
                  val slotW = Real.min (120.0, availW / Real.fromInt (Int.max (1, nItems)))
                  val startX = 0.5 * (panelW - slotW * Real.fromInt nItems)
                  val items = List.tabulate (nItems, fn i =>
                    let
                      val (nm, _, col) = List.nth (mocs, i)
                      val sx = startX + Real.fromInt i * slotW
                    in
                      Draw.Group [
                        Draw.Fill {
                          contours = P.rect {minX = sx, minY = yLeg + 1.0, maxX = sx + 10.0, maxY = yLeg + 9.0},
                          rule = Draw.NonZero,
                          paint = Draw.Solid col
                        },
                        drawTextAt (book, sx + 14.0, yLeg, 8.0, FontLayout.AlignLeft, #foreground th, nm)
                      ]
                    end)
                in
                  Draw.Group items
                end
            val titleNode =
              case #title cfg of
                NONE => Draw.Empty
              | SOME t =>
                  if String.size t = 0 then Draw.Empty
                  else drawTextAt (book, 0.5 * panelW, 5.0, #titleSizePt th, FontLayout.AlignCenter, #foreground th, t)
          in
            {
              scene = {
                widthPt = panelW,
                heightPt = panelH,
                background = SOME (#background th),
                root = Draw.Group [rasterNode, gratNode, mocNode, legendNode, titleNode]
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end

  (* ---- Astrophysical Scientific Charts (Plot.plot2d) ---- *)

  fun hrDiagram {colorIndex : real vector, absMag : real vector, title : string, xLabel : string, yLabel : string} : Plot.plot2d =
    let
      val ctx = "AstroPlot.hrDiagram"
      val n = Vector.length colorIndex
      val () =
        if Vector.length absMag <> n then
          invalidArg (ctx, "colorIndex and absMag vectors must have equal length")
        else ()
      val pts = Vector.tabulate (n, fn i => (Vector.sub (colorIndex, i), Vector.sub (absMag, i)))
      val layer = Plot.withMarker (Plot.MarkerCircle, 2.4) (Plot.scatter pts)
    in
      Plot.withYLabel yLabel
        (Plot.withXLabel xLabel
          (Plot.withTitle title
            (Plot.withYScale (VizScale.Reverse VizScale.Linear)
              (Plot.plot2d [layer]))))
    end

  fun sedPlot {wavelengthAngstrom : real vector, flux : real vector, fluxErrOpt : real vector option, title : string} : Plot.plot2d =
    let
      val ctx = "AstroPlot.sedPlot"
      val n = Vector.length wavelengthAngstrom
      val () =
        if Vector.length flux <> n then
          invalidArg (ctx, "wavelengthAngstrom and flux vectors must have equal length")
        else ()
      val () =
        case fluxErrOpt of
          NONE => ()
        | SOME errs =>
            if Vector.length errs <> n then
              invalidArg (ctx, "fluxErrOpt length must match wavelengthAngstrom")
            else ()
      val paired = List.tabulate (n, fn i =>
        let
          val w = Vector.sub (wavelengthAngstrom, i)
          val f = Vector.sub (flux, i)
          val e = case fluxErrOpt of NONE => 0.0 | SOME es => Vector.sub (es, i)
        in
          (w, f, e)
        end)
      val valid = List.filter (fn (w, f, _) => Real.isFinite w andalso w > 0.0 andalso Real.isFinite f andalso f > 0.0) paired
      val sorted = ListSort.sort (fn ((w1, _, _), (w2, _, _)) => Real.compare (w1, w2)) valid
      val pts = Vector.fromList (List.map (fn (w, f, _) => (w, f)) sorted)
      val baseLayers = [
        Plot.withMarker (Plot.MarkerCircle, 2.5) (Plot.line pts)
      ]
      val layers =
        case fluxErrOpt of
          NONE => baseLayers
        | SOME _ =>
            let
              val ebRows = Vector.fromList (List.map (fn (w, f, e) =>
                let
                  val ePos = if Real.isFinite e andalso e >= 0.0 then e else 0.0
                  val yLo = Real.max (0.1 * f, f - ePos)
                in
                  {x = w, y = f, yLo = yLo, yHi = f + ePos}
                end) sorted)
            in
              baseLayers @ [Plot.errorBars ebRows]
            end
    in
      Plot.withYLabel "Flux"
        (Plot.withXLabel "Wavelength (A)"
          (Plot.withTitle title
            (Plot.withYScale VizScale.Log10
              (Plot.withXScale VizScale.Log10
                (Plot.plot2d layers)))))
    end

  fun lightCurvePlot {mjd : real vector, mag : real vector, magErrOpt : real vector option, invertMag : bool, title : string} : Plot.plot2d =
    let
      val ctx = "AstroPlot.lightCurvePlot"
      val n = Vector.length mjd
      val () =
        if Vector.length mag <> n then
          invalidArg (ctx, "mjd and mag vectors must have equal length")
        else ()
      val () =
        case magErrOpt of
          NONE => ()
        | SOME errs =>
            if Vector.length errs <> n then
              invalidArg (ctx, "magErrOpt length must match mjd")
            else ()
      val paired = List.tabulate (n, fn i =>
        let
          val t = Vector.sub (mjd, i)
          val m = Vector.sub (mag, i)
          val e = case magErrOpt of NONE => 0.0 | SOME es => Vector.sub (es, i)
        in
          (t, m, e)
        end)
      val sorted = ListSort.sort (fn ((t1, _, _), (t2, _, _)) => Real.compare (t1, t2)) paired
      val pts = Vector.fromList (List.map (fn (t, m, _) => (t, m)) sorted)
      val baseLayers = [
        Plot.withMarker (Plot.MarkerCircle, 2.2) (Plot.line pts)
      ]
      val layers =
        case magErrOpt of
          NONE => baseLayers
        | SOME _ =>
            let
              val ebRows = Vector.fromList (List.map (fn (t, m, e) =>
                let val ePos = if Real.isFinite e andalso e >= 0.0 then e else 0.0
                in {x = t, y = m, yLo = m - ePos, yHi = m + ePos} end) sorted)
            in
              baseLayers @ [Plot.errorBars ebRows]
            end
      val p0 =
        Plot.withYLabel (if invertMag then "Magnitude" else "Flux")
          (Plot.withXLabel "MJD"
            (Plot.withTitle title
              (Plot.plot2d layers)))
    in
      if invertMag then Plot.withYScale (VizScale.Reverse VizScale.Linear) p0
      else p0
    end

  fun powerSpectrumPlot {cl : real vector, scaleDl : bool, title : string} : Plot.plot2d =
    let
      val n = Vector.length cl
      val ptsAll =
        List.tabulate (n, fn l =>
          let
            val c = Vector.sub (cl, l)
            val y =
              if scaleDl then
                let val lf = Real.fromInt l
                in lf * (lf + 1.0) * c / twoPi end
              else c
          in
            (l, y)
          end)
      val ptsPosL = List.filter (fn (l, y) => l >= 1 andalso Real.isFinite y) ptsAll
      val allPosY = not (List.null ptsPosL) andalso List.all (fn (_, y) => y > 0.0) ptsPosL
      val ptsVec =
        if allPosY then Vector.fromList (List.map (fn (l, y) => (Real.fromInt l, y)) ptsPosL)
        else Vector.fromList (List.map (fn (l, y) => (Real.fromInt l, y)) ptsAll)
      val layer = Plot.withLineWidth 1.5 (Plot.line ptsVec)
      val p0 =
        Plot.withYLabel (if scaleDl then "$D_\\ell$" else "$C_\\ell$")
          (Plot.withXLabel "$\\ell$"
            (Plot.withTitle title
              (Plot.plot2d [layer])))
    in
      if allPosY then
        Plot.withYScale VizScale.Log10 (Plot.withXScale VizScale.Log10 p0)
      else p0
    end

  fun skyVisibilityPlot {obsCtx : AstroFrame.obs_context,
                         targets : (string * AstroFrame.sky_coord) list,
                         start : AstroTime.t,
                         stop : AstroTime.t,
                         samples : int} : Plot.plot2d =
    let
      val ctx = "AstroPlot.skyVisibilityPlot"
      val () =
        case #location obsCtx of
          SOME _ => ()
        | NONE => missingErr (ctx, "obsCtx.location must be SOME for skyVisibilityPlot")
      val () =
        if samples < 2 then invalidArg (ctx, "samples must be >= 2")
        else ()
      val spanSec = AstroTime.diffSeconds (#timeCtx obsCtx) (stop, start)
      val () =
        if not (Real.isFinite spanSec) orelse spanSec <= 0.0 then
          invalidArg (ctx, "stop must be strictly after start")
        else ()
      val spanHours = spanSec / 3600.0
      val times = Vector.tabulate (samples, fn i =>
        let
          val frac = Real.fromInt i / Real.fromInt (samples - 1)
          val dtSec = frac * spanSec
        in
          (frac * spanHours, AstroTime.addSeconds (start, dtSec))
        end)

      val sunAltDegs = Vector.tabulate (samples, fn i =>
        let
          val (_, tm) = Vector.sub (times, i)
          val ctxI : AstroFrame.obs_context = {
            time = tm,
            timeCtx = #timeCtx obsCtx,
            location = #location obsCtx,
            weather = #weather obsCtx,
            nutation = #nutation obsCtx
          }
          val sunPos = AstroEphem.skyPosition AstroEphem.BuiltInEpv00 ctxI AstroEphem.Apparent AstroEphem.Sun
          val altAz = AstroFrame.transform ctxI AstroFrame.AltAz (#coord sunPos)
        in
          AstroConst.toDeg (#lat altAz)
        end)

      val nan = 0.0 / 0.0
      fun makeTwilightBand (loSun : real, hiSun : real, col : Color.t, lblOpt : string option) =
        let
          val rows = Vector.tabulate (samples, fn i =>
            let
              val (hr, _) = Vector.sub (times, i)
              val sAlt = Vector.sub (sunAltDegs, i)
            in
              if sAlt >= loSun andalso sAlt < hiSun then
                {x = hr, yLo = ~10.0, yHi = 90.0}
              else
                {x = hr, yLo = nan, yHi = nan}
            end)
          val l0 = Plot.withFillColor col (Plot.withColor col (Plot.withOpacity 0.25 (Plot.ribbon rows)))
        in
          case lblOpt of
            SOME lbl => Plot.withLabel lbl l0
          | NONE => l0
        end

      val twilightLayers = [
        makeTwilightBand (~6.0, 0.0, Color.fromRgb8 (190, 215, 245), SOME "Civil twilight"),
        makeTwilightBand (~12.0, ~6.0, Color.fromRgb8 (130, 165, 215), SOME "Nautical twilight"),
        makeTwilightBand (~18.0, ~12.0, Color.fromRgb8 (75, 110, 170), SOME "Astronomical twilight"),
        makeTwilightBand (~90.0, ~18.0, Color.fromRgb8 (35, 50, 95), SOME "Night")
      ]

      val horizonLayer =
        Plot.withDash [4.0, 3.0]
          (Plot.withColor (Color.fromRgb8 (120, 125, 135))
            (Plot.withLabel "Horizon (0 deg)" (Plot.hline 0.0)))

      val pal = #palette (#base PlotTheme.publication)
      val nTargets = List.length targets
      val targetLayers = List.tabulate (nTargets, fn idx =>
        let
          val (name, coord) = List.nth (targets, idx)
          val pts = Vector.tabulate (samples, fn i =>
            let
              val (hr, tm) = Vector.sub (times, i)
              val ctxI : AstroFrame.obs_context = {
                time = tm,
                timeCtx = #timeCtx obsCtx,
                location = #location obsCtx,
                weather = #weather obsCtx,
                nutation = #nutation obsCtx
              }
              val altAz = AstroFrame.transform ctxI AstroFrame.AltAz coord
            in
              (hr, AstroConst.toDeg (#lat altAz))
            end)
          val col = Vector.sub (pal, idx mod Vector.length pal)
        in
          Plot.withLabel name (Plot.withColor col (Plot.withLineWidth 1.7 (Plot.line pts)))
        end)
    in
      Plot.withLegend Plot.LegendTopRight
        (Plot.withYLim (~10.0, 90.0)
          (Plot.withXLim (0.0, spanHours)
            (Plot.withYLabel "Altitude (deg)"
              (Plot.withXLabel "Hours from start (UTC)"
                (Plot.withTitle "Sky Visibility"
                  (Plot.plot2d (twilightLayers @ [horizonLayer] @ targetLayers)))))))
    end
end
