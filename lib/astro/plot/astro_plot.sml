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
  val ln2 = 0.69314718055994530942
  val maxHistEqBins : int = 1048576
  val maxVisibilitySamples : int = 100000

  fun fail (code, ctx, msg) =
    raise AstroError.Error {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)
  fun limitErr (ctx, msg) = fail (AstroError.LimitExceeded, ctx, msg)

  fun ensureFinite (ctx, name, x) =
    if Real.isFinite x then x
    else invalidArg (ctx, name ^ " must be finite")

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun isFinitePt (p : G2.point) : bool =
    Real.isFinite (#x p) andalso Real.isFinite (#y p)

  fun hasAtLeastTwo (_ :: _ :: _) = true
    | hasAtLeastTwo _ = false

  fun sanitizeSizePt ((w0, h0) : real * real, (defW, defH) : real * real, minDim : real) : real * real =
    (if Real.isFinite w0 andalso w0 > minDim then w0 else defW,
     if Real.isFinite h0 andalso h0 > minDim then h0 else defH)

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

  fun drawTextAt (book : FontBook.t, x : real, y : real, sizePt : real,
                  align : FontLayout.align, col : Color.t, text : string) : Draw.node =
    let
      val ax =
        case align of
          FontLayout.AlignLeft => 0.0
        | FontLayout.AlignCenter => 0.5
        | FontLayout.AlignRight => 1.0
        | FontLayout.AlignJustify => 0.0
    in
      VizText.drawText {
        book = book,
        theme = VizTheme.publication,
        sizePt = sizePt,
        color = col,
        origin = G2.pt (x, y),
        anchorX = ax,
        anchorY = 0.0,
        maxWidthPt = NONE,
        align = align,
        tabularNums = true
      } text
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
    let
      fun flush (curRev, acc) =
        let val seg = List.rev curRev
        in if hasAtLeastTwo seg then seg :: acc else acc end
      fun loop ([], curRev, acc) = List.rev (flush (curRev, acc))
        | loop (p :: ps, curRev, acc) =
            if not (isFinitePt p) then
              loop (ps, [], flush (curRev, acc))
            else
              case curRev of
                [] => loop (ps, [p], acc)
              | prev :: _ =>
                  let val d = G2.dist (prev, p) in
                    if not (Real.isFinite d) orelse d > maxJumpPt then
                      loop (ps, [p], flush (curRev, acc))
                    else
                      loop (ps, p :: curRev, acc)
                  end
    in
      loop (pts, [], [])
    end

  fun strokePolylines (segs : G2.point list list, style : P.stroke_style, col : Color.t) : Draw.node =
    let
      val contours =
        List.foldl (fn (pts, acc) =>
          if not (hasAtLeastTwo pts) then acc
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
    if not (Real.isFinite lo) orelse not (Real.isFinite hi) orelse not (Real.isFinite step)
       orelse step <= 0.0 orelse hi < lo then []
    else
      let
        val qLo = lo / step
        val qHi = hi / step
      in
        if not (Real.isFinite qLo) orelse not (Real.isFinite qHi)
           orelse Real.abs qLo > 1.0e12 orelse Real.abs qHi > 1.0e12 then []
        else
          let
            val k0 = Real.ceil (qLo - 1.0e~9)
            val k1 = Real.floor (qHi + 1.0e~9)
            val count = Int.min (32, k1 - k0 + 1)
          in
            if count <= 0 then []
            else List.tabulate (count, fn i => Real.fromInt (k0 + i) * step)
          end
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
      val nominalSize = sanitizeSizePt (#sizePt cfg, (420.0, 360.0), 40.0)
      val (pixScaleXArcsec, pixScaleYArcsec) =
        let
          val (sx, sy) = Wcs.pixelScaleArcsec wcs handle AstroError.Error _ => (0.0, 0.0)
        in
          if Real.isFinite sx andalso Real.isFinite sy andalso sx > 0.0 andalso sy > 0.0 then (sx, sy)
          else (0.0, 0.0)
        end
    in
      VizFigure.makePanel {
        sizePt = nominalSize,
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (panelW, panelH) =
              sanitizeSizePt (Option.getOpt (overrideSizePt, nominalSize), (420.0, 360.0), 40.0)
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
              if not (Real.isFinite px) orelse not (Real.isFinite py) then NONE
              else
                (let
                   val c = Wcs.pixToSky Wcs.ZeroBased wcs (px, py)
                   val c' = AstroFrame.transform obsCtx gridFrame c
                 in
                   if Real.isFinite (AstroConst.toRad (#lon c'))
                      andalso Real.isFinite (AstroConst.toRad (#lat c')) then SOME c'
                   else NONE
                 end
                 handle AstroError.Error _ => NONE)

            fun trySkyGridToPix (lonDeg : real, latDeg : real) : (real * real) option =
              if not (Real.isFinite lonDeg) orelse not (Real.isFinite latDeg) then NONE
              else
                (let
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
                 handle AstroError.Error _ => NONE)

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
                    let val segs' = if hasAtLeastTwo curPts then List.rev curPts :: segs else segs
                    in List.rev segs' end
                  else
                    let
                      val t = Real.fromInt i / Real.fromInt nSteps
                      val latD = latMinDeg + t * (latMaxDeg - latMinDeg)
                    in
                      case trySkyGridToPix (lonDeg, latD) of
                        NONE =>
                          let val segs' = if hasAtLeastTwo curPts then List.rev curPts :: segs else segs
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
                    let val segs' = if hasAtLeastTwo curPts then List.rev curPts :: segs else segs
                    in List.rev segs' end
                  else
                    let
                      val t = Real.fromInt i / Real.fromInt nSteps
                      val lonD = lonMinDeg + t * (lonMaxDeg - lonMinDeg)
                    in
                      case trySkyGridToPix (lonD, latDeg) of
                        NONE =>
                          let val segs' = if hasAtLeastTwo curPts then List.rev curPts :: segs else segs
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
                                           andalso Real.abs offP <= Real.abs dDiff + 1.0e~9
                                           andalso Real.abs offC <= Real.abs dDiff + 1.0e~9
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
              if not (#showCompass cfg) orelse pixScaleXArcsec <= 0.0 orelse pixScaleYArcsec <= 0.0 then Draw.Empty
              else
                let
                  val cx = 0.5 * Real.fromInt (w - 1)
                  val cy = 0.5 * Real.fromInt (h - 1)
                  val fovDeg = Real.max (1.0e~4, 0.05 * Real.max (fw * pixScaleXArcsec, fh * pixScaleYArcsec) / 3600.0)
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
                              val vN = G2.subPt (sN, s0)
                              val vE = G2.subPt (sE, s0)
                              val lenN = G2.norm vN
                              val lenE = G2.norm vE
                            in
                              if not (Real.isFinite lenN) orelse not (Real.isFinite lenE)
                                 orelse lenN <= 1.0e~9 orelse lenE <= 1.0e~9 then Draw.Empty
                              else
                                let
                                  val dN = G2.scaleVec (1.0 / lenN, vN)
                                  val dE = G2.scaleVec (1.0 / lenE, vE)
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
                            end
                        | _ => Draw.Empty
                      end
                end

            (* Angular scale bar *)
            val scaleBarNode =
              case #scaleBarArcsec cfg of
                NONE => Draw.Empty
              | SOME arcsecLen =>
                  if not (Real.isFinite arcsecLen) orelse arcsecLen <= 0.0
                     orelse pixScaleXArcsec <= 0.0 orelse pixScaleYArcsec <= 0.0 then Draw.Empty
                  else
                    let
                      val avgScale = 0.5 * (pixScaleXArcsec + pixScaleYArcsec)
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
              if not (Real.isFinite cx andalso Real.isFinite cy andalso Real.isFinite a
                      andalso Real.isFinite b andalso Real.isFinite thetaRad
                      andalso a > 0.0 andalso b > 0.0) then Draw.Empty
              else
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
                  if Real.isFinite x andalso Real.isFinite y andalso Real.isFinite r andalso r > 0.0 then
                    Draw.Stroke {
                      contours = P.circle (pixToScreen (x, y), r * pxScale),
                      style = apStyle,
                      paint = Draw.Solid apCol
                    }
                  else Draw.Empty
              | AstroPhot.CircularAnnulus {x, y, rIn, rOut} =>
                  if Real.isFinite x andalso Real.isFinite y andalso Real.isFinite rIn andalso Real.isFinite rOut then
                    let
                      val c = pixToScreen (x, y)
                      val cIn = if rIn > 0.0 then P.circle (c, rIn * pxScale) else []
                      val cOut = if rOut > 0.0 then P.circle (c, rOut * pxScale) else []
                      val cs = cIn @ cOut
                    in
                      if List.null cs then Draw.Empty
                      else Draw.Stroke {contours = cs, style = apStyle, paint = Draw.Solid apCol}
                    end
                  else Draw.Empty
              | AstroPhot.EllipseAp {x, y, a, b, thetaRad} =>
                  drawEllipseScreen (x, y, a, b, thetaRad, apStyle, apCol)
              | AstroPhot.EllipticalAnnulus {x, y, aIn, aOut, bOut, thetaRad} =>
                  if Real.isFinite aIn andalso Real.isFinite aOut andalso Real.isFinite bOut then
                    let val bIn = if aOut > 0.0 then aIn * (bOut / aOut) else aIn
                    in
                      Draw.Group [
                        drawEllipseScreen (x, y, aIn, bIn, thetaRad, apStyle, apCol),
                        drawEllipseScreen (x, y, aOut, bOut, thetaRad, apStyle, apCol)
                      ]
                    end
                  else Draw.Empty) (#apertures cfg))

            (* Regions *)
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
                  if not (Real.isFinite xVal) orelse not (Real.isFinite yVal) then NONE
                  else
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
                         handle AstroError.Error _ => NONE)
                fun radToPt rVal =
                  if not (Real.isFinite rVal) orelse rVal <= 0.0 then 0.0
                  else
                    case #coordSys reg of
                      AstroVo.RegionPixel => rVal * pxScale
                    | AstroVo.RegionSky _ =>
                        if pixScaleXArcsec <= 0.0 orelse pixScaleYArcsec <= 0.0 then 0.0
                        else (rVal / degPerPixAvg) * pxScale
              in
                case #shape reg of
                  AstroVo.RegCircle {cx, cy, radius} =>
                    let val rPt = radToPt radius in
                      if rPt <= 0.0 then Draw.Empty
                      else
                        case toScreenPt (cx, cy) of
                          SOME c => Draw.Stroke {contours = P.circle (c, rPt), style = st, paint = Draw.Solid col}
                        | NONE => Draw.Empty
                    end
                | AstroVo.RegAnnulus {cx, cy, innerRadius, outerRadius} =>
                    (case toScreenPt (cx, cy) of
                       SOME c =>
                         let
                           val rIn = radToPt innerRadius
                           val rOut = radToPt outerRadius
                           val cIn = if rIn > 0.0 then P.circle (c, rIn) else []
                           val cOut = if rOut > 0.0 then P.circle (c, rOut) else []
                           val cs = cIn @ cOut
                         in
                           if List.null cs then Draw.Empty
                           else Draw.Stroke {contours = cs, style = st, paint = Draw.Solid col}
                         end
                     | NONE => Draw.Empty)
                | AstroVo.RegEllipse {cx, cy, semiMajor, semiMinor, angleDeg} =>
                    let
                      val aPt = radToPt semiMajor
                      val bPt = radToPt semiMinor
                    in
                      if aPt <= 0.0 orelse bPt <= 0.0 orelse not (Real.isFinite angleDeg) then Draw.Empty
                      else
                        case toScreenPt (cx, cy) of
                          SOME c =>
                            let
                              val degS = if flipY then ~angleDeg else angleDeg
                              val m = G2.mul (G2.translate (#x c, #y c), G2.rotateDeg degS)
                            in
                              Draw.Transform (m, Draw.Stroke {
                                contours = P.ellipse (G2.origin, aPt, bPt),
                                style = st,
                                paint = Draw.Solid col
                              })
                            end
                        | NONE => Draw.Empty
                    end
                | AstroVo.RegBox {cx, cy, width, height, angleDeg} =>
                    let
                      val hw = 0.5 * radToPt width
                      val hh = 0.5 * radToPt height
                    in
                      if hw <= 0.0 orelse hh <= 0.0 orelse not (Real.isFinite angleDeg) then Draw.Empty
                      else
                        case toScreenPt (cx, cy) of
                          SOME c =>
                            let
                              val degS = if flipY then ~angleDeg else angleDeg
                              val m = G2.mul (G2.translate (#x c, #y c), G2.rotateDeg degS)
                            in
                              Draw.Transform (m, Draw.Stroke {
                                contours = P.rect {minX = ~hw, minY = ~hh, maxX = hw, maxY = hh},
                                style = st,
                                paint = Draw.Solid col
                              })
                            end
                        | NONE => Draw.Empty
                    end
                | AstroVo.RegPolygon pts =>
                    let val sPts = List.mapPartial toScreenPt pts
                    in
                      if not (hasAtLeastTwo sPts) then Draw.Empty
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
            val matchedNode = Draw.Group (List.mapPartial (fn (m : AstroSolve.star_match) =>
              if not (Real.isFinite (#predictedX m) andalso Real.isFinite (#predictedY m)) then NONE
              else
                let val c = pixToScreen (#predictedX m, #predictedY m)
                in
                  SOME (Draw.Stroke {
                    contours =
                      P.circle (c, 5.0)
                      @ P.polyline (Vector.fromList [G2.pt (#x c - 7.5, #y c), G2.pt (#x c - 3.0, #y c)])
                      @ P.polyline (Vector.fromList [G2.pt (#x c + 3.0, #y c), G2.pt (#x c + 7.5, #y c)])
                      @ P.polyline (Vector.fromList [G2.pt (#x c, #y c - 7.5), G2.pt (#x c, #y c - 3.0)])
                      @ P.polyline (Vector.fromList [G2.pt (#x c, #y c + 3.0), G2.pt (#x c, #y c + 7.5)]),
                    style = matchStyle,
                    paint = Draw.Solid matchCol
                  })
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
    hasAntimeridianCut : bool,
    fwd : real * real -> (real * real) option, (* (lonRad, latRad) -> (u, v) in [-1, 1]^2 *)
    inv : real * real -> (real * real) option  (* (u, v) in [-1, 1]^2 -> (lonRad, latRad) *)
  }

  (* Solve 2*theta + sin(2*theta) = pi * sin(latRad) accurately everywhere,
     including near the poles where d/dtheta = 2 + 2*cos(2*theta) vanishes. *)
  fun solveMollweideTheta (latRad : real) : real =
    let
      val sign = if latRad < 0.0 then ~1.0 else 1.0
      val alat = Real.min (halfPi, Real.abs latRad)
      val delta = halfPi - alat
    in
      if delta <= 0.0 then sign * halfPi
      else if alat > 1.0 then
        (* Polar form: eps = pi/2 - |theta| in [0, pi/2],
           2*eps - sin(2*eps) = 2*pi*sin^2(delta/2) *)
        let
          val s = Math.sin (0.5 * delta)
          val c = twoPi * s * s
          val eps0 = Math.pow (0.75 * c, 1.0 / 3.0)
          fun newtonEps (iter, eps) =
            if iter >= 12 orelse eps <= 0.0 then eps
            else
              let
                val g =
                  if eps < 1.0e~2 then
                    let val e2 = eps * eps in
                      (4.0 / 3.0) * eps * e2 *
                        (1.0 - e2 * (0.2 - e2 * ((2.0 / 105.0) - e2 * (1.0 / 945.0)))) - c
                    end
                  else
                    2.0 * eps - Math.sin (2.0 * eps) - c
                val se = Math.sin eps
                val dg = 4.0 * se * se
              in
                if dg <= 0.0 then eps
                else
                  let
                    val step = g / dg
                    val epsNew = clamp (0.0, halfPi, eps - step)
                  in
                    if Real.abs (epsNew - eps) <= 1.0e~15 * Real.max (1.0e~30, eps) then epsNew
                    else newtonEps (iter + 1, epsNew)
                  end
              end
          val epsFin = newtonEps (0, eps0)
        in
          sign * (halfPi - epsFin)
        end
      else
        let
          val rhs = pi * Math.sin alat
          fun newton (iter, th) =
            if iter >= 12 then th
            else
              let
                val f = 2.0 * th + Math.sin (2.0 * th) - rhs
                val df = 2.0 + 2.0 * Math.cos (2.0 * th)
              in
                if df <= 0.0 then th
                else
                  let val thNew = clamp (0.0, halfPi, th - f / df) in
                    if Real.abs (thNew - th) <= 1.0e~15 then thNew
                    else newton (iter + 1, thNew)
                  end
              end
        in
          sign * newton (0, alat)
        end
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
          hasAntimeridianCut = true,
          fwd = fn (lonRad, latRad) =>
            if not (Real.isFinite lonRad) orelse not (Real.isFinite latRad) then NONE
            else
              let
                val lonW = wrapPiRad lonRad
                val latC = clamp (~halfPi, halfPi, latRad)
                val th = solveMollweideTheta latC
                (* Astronomical East-left convention: u = -(lon / pi) * cos(theta) *)
                val u = ~(lonW / pi) * Math.cos th
                val v = Math.sin th
              in
                if Real.isFinite u andalso Real.isFinite v then SOME (u, v) else NONE
              end,
          inv = fn (u, v) =>
            if not (Real.isFinite u) orelse not (Real.isFinite v) orelse u * u + v * v > 1.0 then NONE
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
                    if not (Real.isFinite lon) orelse Real.abs lon > pi then NONE
                    else
                      let
                        val sLat = clamp (~1.0, 1.0, (2.0 * th + Math.sin (2.0 * th)) / pi)
                        val lat = Math.asin sLat
                      in
                        if Real.isFinite lat then SOME (wrap2PiRad lon, lat) else NONE
                      end
                  end
              end
        }
    | SkyHammer =>
        {
          aspect = 2.0,
          isOval = true,
          hasAntimeridianCut = true,
          fwd = fn (lonRad, latRad) =>
            if not (Real.isFinite lonRad) orelse not (Real.isFinite latRad) then NONE
            else
              let
                val lonW = ~(wrapPiRad lonRad) (* East-left *)
                val latC = clamp (~halfPi, halfPi, latRad)
                val halfLon = 0.5 * lonW
                val cLat = Math.cos latC
                val denom = Math.sqrt (Real.max (1.0e~15, 1.0 + cLat * Math.cos halfLon))
                val u = (cLat * Math.sin halfLon) / denom
                val v = Math.sin latC / denom
              in
                if Real.isFinite u andalso Real.isFinite v then SOME (u, v) else NONE
              end,
          inv = fn (u, v) =>
            if not (Real.isFinite u) orelse not (Real.isFinite v) orelse u * u + v * v > 1.0 then NONE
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
                    if Real.isFinite lonNeg andalso Real.isFinite lat then
                      SOME (wrap2PiRad (~lonNeg), lat)
                    else NONE
                  end
              end
        }
    | SkyAitoff =>
        {
          aspect = 2.0,
          isOval = true,
          hasAntimeridianCut = true,
          fwd = fn (lonRad, latRad) =>
            if not (Real.isFinite lonRad) orelse not (Real.isFinite latRad) then NONE
            else
              let
                val lonNeg = ~(wrapPiRad lonRad)
                val latC = clamp (~halfPi, halfPi, latRad)
                val (u, v) = aitoffFwdRaw (lonNeg, latC)
              in
                if Real.isFinite u andalso Real.isFinite v then SOME (u, v) else NONE
              end,
          inv = fn (u, v) =>
            if not (Real.isFinite u) orelse not (Real.isFinite v) orelse u * u + v * v > 1.0 then NONE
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
                          val hL = if lam + eps > pi then ~eps else eps
                          val hP = if phi + eps > halfPi then ~eps else eps
                          val (uL, vL) = aitoffFwdRaw (lam + hL, phi)
                          val (uP, vP) = aitoffFwdRaw (lam, phi + hP)
                          val j11 = (uL - fu) / hL
                          val j21 = (vL - fv) / hL
                          val j12 = (uP - fu) / hP
                          val j22 = (vP - fv) / hP
                          val det = j11 * j22 - j12 * j21
                        in
                          if not (Real.isFinite det) orelse Real.abs det < 1.0e~14 then (lam, phi)
                          else
                            let
                              val dLam = (du * j22 - dv * j12) / det
                              val dPhi = (j11 * dv - j21 * du) / det
                            in
                              if not (Real.isFinite dLam) orelse not (Real.isFinite dPhi) then (lam, phi)
                              else
                                solve (iter + 1,
                                       clamp (~pi, pi, lam - dLam),
                                       clamp (~halfPi, halfPi, phi - dPhi))
                            end
                        end
                    end
                val (lam, phi) = solve (0, clamp (~pi, pi, u * pi), clamp (~halfPi, halfPi, v * halfPi))
                val (cu, cv) = aitoffFwdRaw (lam, phi)
              in
                if not (Real.isFinite cu) orelse not (Real.isFinite cv)
                   orelse Real.abs (cu - u) > 1.0e~4 orelse Real.abs (cv - v) > 1.0e~4 then NONE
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
            hasAntimeridianCut = false,
            fwd = fn (lonRad, latRad) =>
              if not (Real.isFinite lonRad) orelse not (Real.isFinite latRad) then NONE
              else
                let
                  val latC = clamp (~halfPi, halfPi, latRad)
                  val dLon = lonRad - lon0
                  val s = Math.sin latC
                  val c = Math.cos latC
                  val cosC = s0 * s + c0 * c * Math.cos dLon
                in
                  if not (Real.isFinite cosC) orelse cosC < ~1.0e~9 then NONE
                  else
                    let
                      val u = ~(c * Math.sin dLon)
                      val v = c0 * s - s0 * c * Math.cos dLon
                    in
                      if Real.isFinite u andalso Real.isFinite v then SOME (u, v) else NONE
                    end
                end,
            inv = fn (u, v) =>
              if not (Real.isFinite u) orelse not (Real.isFinite v) then NONE
              else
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
                      if Real.isFinite lon andalso Real.isFinite lat then SOME (wrap2PiRad lon, lat) else NONE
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
            hasAntimeridianCut = false,
            fwd = fn (lonRad, latRad) =>
              if not (Real.isFinite lonRad) orelse not (Real.isFinite latRad) then NONE
              else
                let
                  val latC = clamp (~halfPi, halfPi, latRad)
                  val dLon = lonRad - lon0
                  val s = Math.sin latC
                  val c = Math.cos latC
                  val cosC = s0 * s + c0 * c * Math.cos dLon
                in
                  if not (Real.isFinite cosC) orelse cosC <= 0.05 then NONE
                  else
                    let
                      val x = ~(c * Math.sin dLon) / cosC
                      val y = (c0 * s - s0 * c * Math.cos dLon) / cosC
                      val u = x / halfR
                      val v = y / halfR
                    in
                      if not (Real.isFinite u) orelse not (Real.isFinite v)
                         orelse Real.abs u > 1.5 orelse Real.abs v > 1.5 then NONE
                      else SOME (u, v)
                    end
                end,
            inv = fn (u, v) =>
              if not (Real.isFinite u) orelse not (Real.isFinite v) then NONE
              else
                let
                  val x = u * halfR
                  val y = v * halfR
                  val rho = Math.sqrt (x * x + y * y)
                in
                  if not (Real.isFinite rho) then NONE
                  else if rho < 1.0e~14 then SOME (wrap2PiRad lon0, lat0)
                  else
                    let
                      val c = Math.atan rho
                      val sinC = Math.sin c
                      val cosC = Math.cos c
                      val lat = Math.asin (clamp (~1.0, 1.0, cosC * s0 + (y * sinC * c0) / rho))
                      val lon = lon0 + Math.atan2 (~x * sinC, rho * c0 * cosC - y * s0 * sinC)
                    in
                      if Real.isFinite lon andalso Real.isFinite lat then SOME (wrap2PiRad lon, lat) else NONE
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
      val hasCut = #hasAntimeridianCut ops
      val gratStyle : P.stroke_style = {
        widthPt = 0.55, cap = P.CapRound, join = P.JoinRound, dash = [2.0, 2.0], dashOffset = 0.0
      }
      val borderStyle : P.stroke_style = {
        widthPt = 1.0, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0
      }
      val (lonDegs, latDegs, merLatLo, merLatHi, parLonLo, parLonHi) =
        case proj of
          SkyGnomonic {centerLonDeg, centerLatDeg, fovDeg} =>
            let
              val step = chooseNiceStepDeg (fovDeg, 4)
              val loLat = clamp (~89.9, 89.9, centerLatDeg - 0.6 * fovDeg)
              val hiLat = clamp (~89.9, 89.9, centerLatDeg + 0.6 * fovDeg)
              val cLatCos = Real.max (0.15, Math.cos (centerLatDeg * degToRad))
              val lonSpan = Real.min (360.0, fovDeg / cLatCos)
              val loLon = centerLonDeg - 0.6 * lonSpan
              val hiLon = centerLonDeg + 0.6 * lonSpan
              val lons = generateGridValues (loLon, hiLon, step)
              val lats = generateGridValues (loLat, hiLat, step)
            in
              (lons, lats, loLat, hiLat, loLon, hiLon)
            end
        | _ =>
            ([~150.0, ~120.0, ~90.0, ~60.0, ~30.0, 0.0, 30.0, 60.0, 90.0, 120.0, 150.0],
             [~60.0, ~30.0, 0.0, 30.0, 60.0],
             ~88.0, 88.0, ~179.99, 179.99)

      fun sampleCurve (pts : (real * real) list) : G2.point list list =
        let
          fun flush (curRev, acc) =
            let val seg = List.rev curRev
            in if hasAtLeastTwo seg then seg :: acc else acc end
          fun loop ([], _, curRev, acc) = List.rev (flush (curRev, acc))
            | loop ((lonD, latD) :: rest, prevLonWOpt, curRev, acc) =
                let
                  val lonR = lonD * degToRad
                  val latR = latD * degToRad
                in
                  case #fwd ops (lonR, latR) of
                    NONE => loop (rest, NONE, [], flush (curRev, acc))
                  | SOME (u, v) =>
                      let
                        val lonW = wrapPiRad lonR
                        val pt = uvToScreen (u, v)
                        val cutJump =
                          case prevLonWOpt of
                            SOME prevW => hasCut andalso Real.abs (lonW - prevW) > pi
                          | NONE => false
                      in
                        if cutJump then
                          loop (rest, SOME lonW, [pt], flush (curRev, acc))
                        else
                          loop (rest, SOME lonW, pt :: curRev, acc)
                      end
                end
          val raw = loop (pts, NONE, [], [])
        in
          List.concat (List.map (fn s => splitJumpPolyline (maxJumpPt, s)) raw)
        end

      val merLatStep = (merLatHi - merLatLo) / 48.0
      val parLonStep = (parLonHi - parLonLo) / 72.0
      val merSegs = List.concat (List.map (fn lonD =>
        sampleCurve (List.tabulate (49, fn i => (lonD, merLatLo + Real.fromInt i * merLatStep)))) lonDegs)
      val parSegs = List.concat (List.map (fn latD =>
        sampleCurve (List.tabulate (73, fn i => (parLonLo + Real.fromInt i * parLonStep, latD)))) latDegs)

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
      val hasCut = #hasAntimeridianCut ops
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
          fun flushSeg (curRev, acc) =
            let val seg = List.rev curRev
            in if hasAtLeastTwo seg then seg :: acc else acc end
          fun buildCell (i, acc) =
            if i >= nU then acc
            else
              let
                val (ord, pix) = Healpix.fromUniq (Vector.sub (uniqs, i))
                val nside = Healpix.orderToNside ord
                val bVecs = Healpix.boundaries (Healpix.Nested, nside) {pix = pix, step = 2}
                val nB = Vector.length bVecs
              in
                if nB < 2 then buildCell (i + 1, acc)
                else
                  let
                    (* Trace k = 0..nB wrapping k = nB -> 0 to close the cell ring,
                       splitting on invisible vertices and antimeridian seam crossings. *)
                    fun loop (k, prevLonWOpt, curRev, segAcc) =
                      if k > nB then flushSeg (curRev, segAcc)
                      else
                        let
                          val v = Vector.sub (bVecs, if k = nB then 0 else k)
                          val {lon, lat} = AstroConst.unitToSpherical v
                          val lonR = AstroConst.toRad lon
                          val latR = AstroConst.toRad lat
                        in
                          case #fwd ops (lonR, latR) of
                            NONE => loop (k + 1, NONE, [], flushSeg (curRev, segAcc))
                          | SOME (pu, pv) =>
                              let
                                val lonW = wrapPiRad lonR
                                val pt = uvToScreen (pu, pv)
                                val cutJump =
                                  case prevLonWOpt of
                                    SOME prevW => hasCut andalso Real.abs (lonW - prevW) > pi
                                  | NONE => false
                              in
                                if cutJump then
                                  loop (k + 1, SOME lonW, [pt], flushSeg (curRev, segAcc))
                                else
                                  loop (k + 1, SOME lonW, pt :: curRev, segAcc)
                              end
                        end
                    val rawSegs = loop (0, NONE, [], [])
                    val segs = List.concat (List.map (fn s => splitJumpPolyline (maxJumpPt, s)) rawSegs)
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

  fun asinhReal (x : real) : real =
    if not (Real.isFinite x) then x
    else
      let val ax = Real.abs x in
        if ax >= 1.0e8 then
          let val r = Math.ln ax + ln2
          in if x < 0.0 then ~r else r end
        else if ax < 1.0e~4 then
          let
            val x2 = ax * ax
            val r = ax * (1.0 - x2 * (1.0 / 6.0 - x2 * (3.0 / 40.0)))
          in
            if x < 0.0 then ~r else r
          end
        else
          let val r = Math.ln (ax + Math.sqrt (ax * ax + 1.0))
          in if x < 0.0 then ~r else r end
      end

  fun sinhReal (x : real) : real =
    if not (Real.isFinite x) then x
    else
      let val ax = Real.abs x in
        if ax < 1.0e~4 then
          let
            val x2 = ax * ax
            val r = ax * (1.0 + x2 * (1.0 / 6.0 + x2 / 120.0))
          in
            if x < 0.0 then ~r else r
          end
        else
          0.5 * (Math.exp x - Math.exp (~x))
      end

  fun log1pReal (x : real) : real =
    if Real.abs x < 1.0e~4 then
      x * (1.0 - x * (0.5 - x * (1.0 / 3.0 - 0.25 * x)))
    else
      Math.ln (x + 1.0)

  fun validateStretch (ctx : string, st : AstroImage.stretch) : unit =
    case st of
      AstroImage.Linear => ()
    | AstroImage.Sqrt => ()
    | AstroImage.Squared => ()
    | AstroImage.Log {a} =>
        let val v = ensureFinite (ctx, "Log a", a)
        in if v <= 0.0 then invalidArg (ctx, "Log stretch parameter a must be > 0") else () end
    | AstroImage.Asinh {a} =>
        let val v = ensureFinite (ctx, "Asinh a", a)
        in if v <= 0.0 then invalidArg (ctx, "Asinh stretch parameter a must be > 0") else () end
    | AstroImage.Sinh {a} =>
        let val v = ensureFinite (ctx, "Sinh a", a)
        in if v <= 0.0 then invalidArg (ctx, "Sinh stretch parameter a must be > 0") else () end
    | AstroImage.Power {exponent} =>
        let val v = ensureFinite (ctx, "Power exponent", exponent)
        in if v <= 0.0 then invalidArg (ctx, "Power exponent must be > 0") else () end
    | AstroImage.HistEq {bins} =>
        if bins < 2 then invalidArg (ctx, "HistEq bins must be >= 2")
        else if bins > maxHistEqBins then limitErr (ctx, "HistEq bins exceeds limit (1048576)")
        else ()

  fun isValidHealpixVal (v : real) : bool =
    Real.isFinite v andalso Real.abs (v - Healpix.unseen) > 1.0e24

  fun makeStretchScalarFn (st : AstroImage.stretch, vmin : real, vmax : real, values : real vector) : real -> real =
    let
      val span = vmax - vmin
      val norm =
        if not (Real.isFinite span) then
          let
            val halfMin = 0.5 * vmin
            val halfSpan = 0.5 * vmax - halfMin
          in
            if not (Real.isFinite halfSpan) orelse halfSpan <= 0.0 then (fn _ => 0.5)
            else (fn v => clamp01 ((0.5 * v - halfMin) / halfSpan))
          end
        else if span <= 0.0 then
          (fn _ => 0.5)
        else
          (fn v => clamp01 ((v - vmin) / span))
    in
      case st of
        AstroImage.Linear => norm
      | AstroImage.Sqrt => (fn v => Math.sqrt (norm v))
      | AstroImage.Squared => (fn v => let val x = norm v in x * x end)
      | AstroImage.Log {a} =>
          if a < 1.0e~12 then norm
          else
            let val denom = log1pReal a
            in fn v => clamp01 (log1pReal (a * norm v) / denom) end
      | AstroImage.Asinh {a} =>
          if a >= 1.0e8 then norm
          else if a <= 1.0e~150 then
            let
              val lnA = Math.ln a
              val denom = ~lnA + ln2
            in
              fn v =>
                let val x = norm v in
                  if x <= 0.0 then 0.0
                  else if x >= a * 1.0e8 then clamp01 ((Math.ln x - lnA + ln2) / denom)
                  else clamp01 (asinhReal (x / a) / denom)
                end
            end
          else
            let val denom = asinhReal (1.0 / a)
            in fn v => clamp01 (asinhReal (norm v / a) / denom) end
      | AstroImage.Sinh {a} =>
          if a >= 1.0e8 then norm
          else if a <= 1.0 / 700.0 then fn v => clamp01 (Math.exp ((norm v - 1.0) / a))
          else
            let val denom = sinhReal (1.0 / a)
            in fn v => clamp01 (sinhReal (norm v / a) / denom) end
      | AstroImage.Power {exponent} =>
          (fn v => clamp01 (Math.pow (norm v, exponent)))
      | AstroImage.HistEq {bins} =>
          let
            val counts = Array.array (bins, 0)
            val nPix = Vector.length values
            val binsR = Real.fromInt bins
            fun fillCounts (i, tot) =
              if i >= nPix then tot
              else
                let val v = Vector.sub (values, i) in
                  if isValidHealpixVal v then
                    let
                      val x = norm v
                      val b = Int.min (bins - 1, Int.max (0, Real.floor (x * binsR)))
                    in
                      Array.update (counts, b, Array.sub (counts, b) + 1);
                      fillCounts (i + 1, tot + 1)
                    end
                  else fillCounts (i + 1, tot)
                end
            val total = fillCounts (0, 0)
          in
            if total = 0 then (fn _ => 0.0)
            else
              let
                val cdf = Array.array (bins + 1, 0.0)
                val totR = Real.fromInt total
                fun buildCdf (b, acc) =
                  if b >= bins then ()
                  else
                    let val acc' = acc + Array.sub (counts, b) in
                      Array.update (cdf, b + 1, Real.fromInt acc' / totR);
                      buildCdf (b + 1, acc')
                    end
                val () = buildCdf (0, 0)
              in
                fn v =>
                  let
                    val x = norm v
                    val pos = x * binsR
                    val b = Int.min (bins - 1, Int.max (0, Real.floor pos))
                    val frac = pos - Real.fromInt b
                    val c0 = Array.sub (cdf, b)
                    val c1 = Array.sub (cdf, b + 1)
                  in
                    clamp01 (c0 + frac * (c1 - c0))
                  end
              end
          end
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
      val () =
        if IntInf.> (Word64.toLargeInt npixW, #maxElements AstroLimits.default) then
          limitErr (ctx, "HEALPix map 12 * nside^2 exceeds AstroLimits.default.maxElements")
        else ()
      val () =
        if Word64.fromInt (Vector.length values) <> npixW then
          invalidArg (ctx, "values length does not match 12 * nside^2")
        else ()
      val npix = Vector.length values
      val () = validateStretch (ctx, #stretch cfg)
      val ops = makeProjOps (ctx, #projection cfg)
      val (vmin, vmax) =
        case (#vminOpt cfg, #vmaxOpt cfg) of
          (SOME lo0, SOME hi0) =>
            let
              val lo = ensureFinite (ctx, "vminOpt", lo0)
              val hi = ensureFinite (ctx, "vmaxOpt", hi0)
            in
              if lo > hi then invalidArg (ctx, "vminOpt must be <= vmaxOpt")
              else (lo, hi)
            end
        | (loOpt, hiOpt) =>
            let
              val (autoMin, autoMax) =
                let
                  fun loop (i, mn, mx, any) =
                    if i >= npix then (if any then (mn, mx) else (0.0, 1.0))
                    else
                      let val v = Vector.sub (values, i) in
                        if isValidHealpixVal v then
                          if any then loop (i + 1, Real.min (mn, v), Real.max (mx, v), true)
                          else loop (i + 1, v, v, true)
                        else
                          loop (i + 1, mn, mx, any)
                      end
                in
                  loop (0, 0.0, 0.0, false)
                end
              val lo =
                case loOpt of
                  SOME v => ensureFinite (ctx, "vminOpt", v)
                | NONE => autoMin
              val hi =
                case hiOpt of
                  SOME v => ensureFinite (ctx, "vmaxOpt", v)
                | NONE => autoMax
            in
              if lo <= hi then (lo, hi)
              else
                case (loOpt, hiOpt) of
                  (SOME _, NONE) => (lo, lo)
                | (NONE, SOME _) => (hi, hi)
                | _ => (lo, hi)
            end
      val stretchFn = makeStretchScalarFn (#stretch cfg, vmin, vmax, values)
      val stops = if List.null (#palette cfg) then AstroImage.grayscalePalette else #palette cfg
      val lutSize = 512
      val lut = Vector.fromList (List.map Color.toSrgb8 (ColorPalette.sample ColorPalette.InterpOklab stops (lutSize + 1)))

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
                             if not (isValidHealpixVal valR) then
                               Image.Buffer.setRgba8 (buf, ix, iy, (0w180, 0w180, 0w185, 0w255))
                             else
                               let
                                 val t = clamp01 (stretchFn valR)
                                 val idx = Int.min (lutSize, Int.max (0, Real.round (t * Real.fromInt lutSize)))
                                 val {r, g, b, ...} = Vector.sub (lut, idx)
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
      val nominalSize = sanitizeSizePt (#sizePt cfg, (480.0, 260.0), 60.0)
    in
      VizFigure.makePanel {
        sizePt = nominalSize,
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (panelW, panelH) =
              sanitizeSizePt (Option.getOpt (overrideSizePt, nominalSize), (480.0, 260.0), 60.0)
            val hasTitle = case #title cfg of SOME s => String.size s > 0 | NONE => false
            val hasUnit = case #unitLabel cfg of SOME s => String.size s > 0 | NONE => false
            val topPad = if hasTitle then 26.0 else 10.0
            val bottomPad =
              if #showColorbar cfg then (if hasUnit then 46.0 else 38.0)
              else 12.0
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
                  val cbTop = #maxY mapBox + (if hasUnit then 18.0 else 8.0)
                  val cbBox : G2.box = {
                    minX = cbX0,
                    minY = cbTop,
                    maxX = cbX0 + cbW,
                    maxY = cbTop + 10.0
                  }
                  val effStops = if List.null stops then AstroImage.grayscalePalette else stops
                in
                  VizLegend.buildColorbar {
                    book = book,
                    theme = th,
                    rect = cbBox,
                    fontSizePt = 7.5,
                    spec = {
                      colorScale = VizScale.Sequential effStops,
                      minVal = vmin,
                      maxVal = vmax,
                      label = #unitLabel cfg,
                      orientation = VizLegend.Horizontal
                    }
                  }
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
      val nominalSize = sanitizeSizePt (#sizePt cfg, (480.0, 260.0), 60.0)
      val overlays = List.map (fn (_, smoc, col) => (smoc, col)) mocs
    in
      VizFigure.makePanel {
        sizePt = nominalSize,
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (panelW, panelH) =
              sanitizeSizePt (Option.getOpt (overrideSizePt, nominalSize), (480.0, 260.0), 60.0)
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
                  val (_, itemsRev) =
                    List.foldl (fn ((nm, _, col), (i, acc)) =>
                      let
                        val sx = startX + Real.fromInt i * slotW
                        val item = Draw.Group [
                          Draw.Fill {
                            contours = P.rect {minX = sx, minY = yLeg + 1.0, maxX = sx + 10.0, maxY = yLeg + 9.0},
                            rule = Draw.NonZero,
                            paint = Draw.Solid col
                          },
                          drawTextAt (book, sx + 14.0, yLeg, 8.0, FontLayout.AlignLeft, #foreground th, nm)
                        ]
                      in
                        (i + 1, item :: acc)
                      end) (0, []) mocs
                  val items = List.rev itemsRev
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
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            val x = Vector.sub (colorIndex, i)
            val y = Vector.sub (absMag, i)
          in
            if Real.isFinite x andalso Real.isFinite y then collect (i + 1, (x, y) :: acc)
            else collect (i + 1, acc)
          end
      val pts = collect (0, [])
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
                  val yHi0 = f + ePos
                  val yHi = if Real.isFinite yHi0 then yHi0 else Real.maxFinite
                in
                  {x = w, y = f, yLo = yLo, yHi = yHi}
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
      val valid = List.filter (fn (t, m, _) => Real.isFinite t andalso Real.isFinite m) paired
      val sorted = ListSort.sort (fn ((t1, _, _), (t2, _, _)) => Real.compare (t1, t2)) valid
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
                let
                  val ePos = if Real.isFinite e andalso e >= 0.0 then e else 0.0
                  val yLo0 = m - ePos
                  val yHi0 = m + ePos
                  val yLo = if Real.isFinite yLo0 then yLo0 else ~(Real.maxFinite)
                  val yHi = if Real.isFinite yHi0 then yHi0 else Real.maxFinite
                in
                  {x = t, y = m, yLo = yLo, yHi = yHi}
                end) sorted)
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
                in (lf * (lf + 1.0) / twoPi) * c end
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
        else if samples > maxVisibilitySamples then
          limitErr (ctx, "samples exceeds limit (100000)")
        else ()
      val () = List.app (fn (_, coord) =>
        if not (Real.isFinite (AstroConst.toRad (#lon coord)))
           orelse not (Real.isFinite (AstroConst.toRad (#lat coord))) then
          invalidArg (ctx, "target coordinates must be finite")
        else ()) targets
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
      val nanRow = {x = nan, yLo = nan, yHi = nan}

      fun makeTwilightBand (loSun : real, hiSun : real, col : Color.t, lblOpt : string option) =
        let
          (* Extract contiguous [a, b] time intervals where linearly interpolated
             solar altitude lies in [loSun, hiSun], so bands meet seamlessly without gaps. *)
          fun collectIntervals (i, acc) =
            if i >= samples - 1 then List.rev acc
            else
              let
                val (x0, _) = Vector.sub (times, i)
                val (x1, _) = Vector.sub (times, i + 1)
                val y0 = Vector.sub (sunAltDegs, i)
                val y1 = Vector.sub (sunAltDegs, i + 1)
                val segOpt =
                  if not (Real.isFinite y0) orelse not (Real.isFinite y1) then NONE
                  else if Real.== (y0, y1) then
                    if y0 >= loSun andalso y0 < hiSun then SOME (x0, x1) else NONE
                  else
                    let
                      val dy = y1 - y0
                      val tLo = (loSun - y0) / dy
                      val tHi = (hiSun - y0) / dy
                      val tStart = Real.max (0.0, Real.min (tLo, tHi))
                      val tEnd = Real.min (1.0, Real.max (tLo, tHi))
                    in
                      if tEnd > tStart + 1.0e~12 then
                        SOME (x0 + tStart * (x1 - x0), x0 + tEnd * (x1 - x0))
                      else NONE
                    end
              in
                case (segOpt, acc) of
                  (NONE, _) => collectIntervals (i + 1, acc)
                | (SOME (a, b), (pa, pb) :: rest) =>
                    if Real.abs (a - pb) <= 1.0e~9 then
                      collectIntervals (i + 1, (pa, b) :: rest)
                    else
                      collectIntervals (i + 1, (a, b) :: acc)
                | (SOME (a, b), []) => collectIntervals (i + 1, [(a, b)])
              end
          val intervals = collectIntervals (0, [])
          fun toRows ([], acc) = Vector.fromList (List.rev acc)
            | toRows ((a, b) :: rest, acc) =
                let
                  val acc0 = if List.null acc then acc else nanRow :: acc
                  val acc1 = {x = b, yLo = ~10.0, yHi = 90.0} :: {x = a, yLo = ~10.0, yHi = 90.0} :: acc0
                in
                  toRows (rest, acc1)
                end
          val rows = toRows (intervals, [])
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
        makeTwilightBand (~91.0, ~18.0, Color.fromRgb8 (35, 50, 95), SOME "Night")
      ]

      val horizonLayer =
        Plot.withDash [4.0, 3.0]
          (Plot.withColor (Color.fromRgb8 (120, 125, 135))
            (Plot.withLabel "Horizon (0 deg)" (Plot.hline 0.0)))

      val pal = #palette (#base PlotTheme.publication)
      val palLen = Vector.length pal
      val (_, targetLayersRev) =
        List.foldl (fn ((name, coord), (idx, acc)) =>
          let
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
            val col = if palLen > 0 then Vector.sub (pal, idx mod palLen) else Color.black
            val layer = Plot.withLabel name (Plot.withColor col (Plot.withLineWidth 1.7 (Plot.line pts)))
          in
            (idx + 1, layer :: acc)
          end) (0, []) targets
      val targetLayers = List.rev targetLayersRev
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
