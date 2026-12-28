(* Internal cartographic furniture for `lib/gis/viz`: projected graticules
   with degree labels, Tissot's indicatrices, Karney-geodesic scale bars, and
   convergence-aware north arrows / compass roses (docs/plans/lib/gis.md, M17).

   Not exported from `lib/gis/viz/library.build`; called by `GeoMap` (M18). *)
structure GisVizFurniture =
struct
  structure E = GisError
  structure G = GeoGeom
  structure D = Geodesy
  structure C = Crs
  structure P = Proj
  structure G2 = Geom2d
  structure DP = DrawPath
  structure Clip = GisVizClip

  val pi = Math.pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi

  datatype scale_units = Metric | Imperial
  datatype north_style = SimpleArrow | ClassicSplit | CompassRose

  type graticule_spec = {
    lonStepDeg : real,
    latStepDeg : real,
    lonRangeDeg : real * real,
    latRangeDeg : real * real,
    minorDivisions : int,
    clipExtent : G2.box option,
    majorStroke : DP.stroke_style,
    majorColor : Color.t,
    minorStroke : DP.stroke_style option,
    minorColor : Color.t option,
    showLabels : bool,
    labelColor : Color.t,
    labelSizePt : real,
    haloColor : Color.t option
  }

  type tissot_spec = {
    lonStepDeg : real,
    latStepDeg : real,
    lonRangeDeg : real * real,
    latRangeDeg : real * real,
    radiusMeters : real,
    fillColor : Color.t,
    strokeColor : Color.t,
    strokeWidthPt : real,
    useAnalytical : bool
  }

  type scale_bar_spec = {
    units : scale_units,
    origin : G2.point,
    maxWidthPt : real,
    barHeightPt : real,
    segments : int,
    fontSizePt : real,
    color : Color.t,
    secondaryColor : Color.t,
    haloColor : Color.t option
  }

  type north_arrow_spec = {
    style : north_style,
    center : G2.point,
    sizePt : real,
    anchorLonLat : (real * real) option,
    primaryColor : Color.t,
    secondaryColor : Color.t,
    labelColor : Color.t,
    fontSizePt : real,
    haloColor : Color.t option
  }

  fun clamp (lo : real, hi : real, x : real) : real =
    if not (Real.isFinite x) then lo
    else if x < lo then lo else if x > hi then hi else x

  (* ---- Degree label formatting (7-bit ASCII) ---- *)

  fun fmtNum (x : real) : string =
    if not (Real.isFinite x) then "0"
    else
      let
        val ax = Real.abs x
      in
        if ax >= 1.0e8 then Real.fmt (StringCvt.FIX (SOME 0)) ax
        else
          let
            val r = Real.round ax
            val diff = Real.abs (ax - Real.fromInt r)
          in
            if diff < 1.0e~6 then Int.toString r
            else
              let
                val tenths = Real.round (ax * 10.0)
                val whole = tenths div 10
                val frac = tenths mod 10
              in
                if frac = 0 then Int.toString whole
                else Int.toString whole ^ "." ^ Int.toString frac
              end
          end
      end

  fun formatLonDeg (lonDeg : real) : string =
    if not (Real.isFinite lonDeg) then "0 deg"
    else
      let
        val w = Clip.wrapLonDeg lonDeg
      in
        if Real.abs w < 1.0e~6 then "0 deg"
        else if Real.abs (Real.abs w - 180.0) < 1.0e~6 then "180 deg"
        else if w < 0.0 then fmtNum (~w) ^ " deg W"
        else fmtNum w ^ " deg E"
      end

  fun formatLatDeg (latDeg : real) : string =
    if not (Real.isFinite latDeg) orelse Real.abs latDeg < 1.0e~6 then "0 deg"
    else if latDeg < 0.0 then fmtNum (~latDeg) ^ " deg S"
    else fmtNum latDeg ^ " deg N"

  (* ---- Text layout and optional halo helpers ---- *)

  fun layoutLabel (book : FontBook.t, theme : VizTheme.t, sizePt : real, text : string) : FontLayout.paragraph =
    let
      val sz = Real.max (4.0, Real.min (72.0, if Real.isFinite sizePt then sizePt else 8.0))
      val opts : FontLayout.paragraph_options = {
        book = book,
        typeface = #typeface theme,
        sizePt = sz,
        maxWidthPt = NONE,
        lineHeightFactor = 1.15,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
        align = FontLayout.AlignLeft,
        tabularNums = true
      }
    in
      FontLayout.layoutParagraph opts text
      handle _ => {lines = [], widthPt = 0.0, heightPt = sz, firstBaselineYPt = sz * 0.8}
    end

  fun wrapHalo (haloOpt : Color.t option, haloW : real, nd : Draw.node) : Draw.node =
    case haloOpt of
      NONE => nd
    | SOME hc => Draw.labelHalo {haloColor = hc, haloWidthPt = haloW, node = nd}

  (* ---- Projected graticules & sphere boundary ---- *)

  fun seqSteps (lo : real, hi : real, step : real) : real list =
    if not (Real.isFinite lo andalso Real.isFinite hi andalso Real.isFinite step)
       orelse step <= 0.0 orelse hi < lo
    then []
    else
      let
        val rawCount = (hi - lo) / step + 1.0e~9
        val nMax =
          if not (Real.isFinite rawCount) orelse rawCount >= 719.0 then 720
          else Int.max (1, Real.floor rawCount + 1)
        fun build (i, acc) =
          if i >= nMax then List.rev acc
          else
            let val v = lo + Real.fromInt i * step
            in
              if not (Real.isFinite v) orelse v > hi + 1.0e~9 then List.rev acc
              else build (i + 1, clamp (lo, hi, v) :: acc)
            end
      in
        build (0, [])
      end

  fun makeScreenProj (crs : C.t, toScreen : real * real -> G2.point) : real * real -> G2.point option =
    let
      val raw = Clip.makeProjector crs
    in
      fn pt =>
        case raw pt of
          NONE => NONE
        | SOME (mx, my) =>
            let val sp = toScreen (mx, my)
            in if G2.isFinitePoint sp then SOME sp else NONE end
    end

  fun sampleRange (lo : real, hi : real, maxStep : real) : real list =
    if not (Real.isFinite lo andalso Real.isFinite hi andalso Real.isFinite maxStep)
       orelse maxStep <= 0.0 orelse hi < lo
    then []
    else
      let
        val span = hi - lo
        val rawN = span / maxStep
        val n =
          if not (Real.isFinite rawN) orelse rawN >= 720.0 then 720
          else Int.max (1, Real.ceil rawN)
      in
        List.tabulate (n + 1, fn i => lo + span * (Real.fromInt i / Real.fromInt n))
      end

  fun clipGeoLineForCrs (crs : C.t) (pts : (real * real) vector) : (real * real) vector list =
    let
      val g = G.lineString (Vector.map G.xy pts)
      val clipped =
        case Clip.clipKindForCrs crs of
          Clip.ClipNone => g
        | Clip.ClipAntimeridian lon0 => Clip.clipAntimeridian lon0 g
        | Clip.ClipSmallCircle cap => Clip.clipSmallCircle cap g
      fun extractLines (G.LineString cs) =
            if Vector.length cs >= 2 then [Vector.map (fn c => (#x c, #y c)) cs] else []
        | extractLines (G.MultiLineString ls) =
            Vector.foldr (fn (cs, acc) =>
              if Vector.length cs >= 2 then Vector.map (fn c => (#x c, #y c)) cs :: acc else acc) [] ls
        | extractLines _ = []
    in
      extractLines (#geom clipped)
    end

  fun graticuleLines {crs : C.t,
                      toScreen : real * real -> G2.point,
                      tolerancePt : real,
                      lonStepDeg : real,
                      latStepDeg : real,
                      lonRangeDeg : real * real,
                      latRangeDeg : real * real}
      : {meridians : (real * G2.point vector) list,
         parallels : (real * G2.point vector) list} =
    let
      val (lonMin0, lonMax0) = lonRangeDeg
      val (latMin0, latMax0) = latRangeDeg
    in
      if not (Real.isFinite lonMin0 andalso Real.isFinite lonMax0
              andalso Real.isFinite latMin0 andalso Real.isFinite latMax0)
         orelse lonMax0 < lonMin0 orelse latMax0 < latMin0
      then {meridians = [], parallels = []}
      else
        let
          val proj = makeScreenProj (crs, toScreen)
          val lonMin = clamp (~180.0, 180.0, lonMin0)
          val lonMax = clamp (~180.0, 180.0, lonMax0)
          val latMin = clamp (~89.9, 89.9, latMin0)
          val latMax = clamp (~89.9, 89.9, latMax0)
          val lons = seqSteps (lonMin, lonMax, lonStepDeg)
          val lats = seqSteps (latMin, latMax, latStepDeg)
          val tol = if Real.isFinite tolerancePt andalso tolerancePt > 0.0 then tolerancePt else 0.5
          val cfg = {project = proj, tolerancePt = tol, maxDepth = 7}

          val merSampleLats = sampleRange (latMin, latMax, 5.0)
          val parSampleLons =
            case Clip.clipKindForCrs crs of
              Clip.ClipAntimeridian lon0 =>
                let
                  (* Avoid landing directly on the antimeridian seam *)
                  val sLons = sampleRange (lonMin, lonMax, 5.0)
                in
                  List.map (fn lo =>
                    let val d = Clip.wrapLonDeg (lo - lon0)
                    in
                      if d >= 180.0 - 1.0e~4 then Clip.wrapLonDeg (lon0 + 180.0 - 1.0e~4)
                      else if d <= ~180.0 + 1.0e~4 then Clip.wrapLonDeg (lon0 - 180.0 + 1.0e~4)
                      else lo
                    end) sLons
                end
            | _ => sampleRange (lonMin, lonMax, 5.0)

          val meridians = List.concat (List.map (fn lon =>
            let
              val lonAdj =
                case Clip.clipKindForCrs crs of
                  Clip.ClipAntimeridian lon0 =>
                    let val d = Clip.wrapLonDeg (lon - lon0)
                    in
                      if Real.abs (Real.abs d - 180.0) < 1.0e~4 then
                        if lon >= 0.0 then Clip.wrapLonDeg (lon0 + 180.0 - 1.0e~4)
                        else Clip.wrapLonDeg (lon0 - 180.0 + 1.0e~4)
                      else lon
                    end
                | _ => lon
              val raw = Vector.fromList (List.map (fn la => (lonAdj, la)) merSampleLats)
              val segs = clipGeoLineForCrs crs raw
              val resampled = List.concat (List.map (Clip.resampleLineWithMode Clip.GeographicMidpoint cfg) segs)
            in
              List.map (fn pts => (lon, pts)) resampled
            end) lons)

          val parallels = List.concat (List.map (fn lat =>
            let
              (* For antimeridian-clipped projections, order longitudes continuously in [lon0 - 180, lon0 + 180] *)
              val parPts =
                case Clip.clipKindForCrs crs of
                  Clip.ClipAntimeridian lon0 =>
                    if Real.abs (lonMax - lonMin - 360.0) < 1.0e~4 then
                      let
                        val xs = sampleRange (~180.0 + 1.0e~4, 180.0 - 1.0e~4, 5.0)
                      in
                        Vector.fromList (List.map (fn d => (Clip.wrapLonDeg (lon0 + d), lat)) xs)
                      end
                    else Vector.fromList (List.map (fn lo => (lo, lat)) parSampleLons)
                | _ => Vector.fromList (List.map (fn lo => (lo, lat)) parSampleLons)
              val segs = clipGeoLineForCrs crs parPts
              val resampled = List.concat (List.map (Clip.resampleLineWithMode Clip.GeographicMidpoint cfg) segs)
            in
              List.map (fn pts => (lat, pts)) resampled
            end) lats)
        in
          {meridians = meridians, parallels = parallels}
        end
    end

  fun sphereBoundaryContours {crs : C.t,
                              toScreen : real * real -> G2.point,
                              tolerancePt : real} : G2.segment list list =
    let
      val proj = makeScreenProj (crs, toScreen)
      val tol = if Real.isFinite tolerancePt andalso tolerancePt > 0.0 then tolerancePt else 0.5
      val cfg = {project = proj, tolerancePt = tol, maxDepth = 7}
      fun ringToContours pts =
        case Clip.resampleRingWithMode Clip.GeographicMidpoint cfg pts of
          NONE => []
        | SOME scr => DP.polygon scr
    in
      case Clip.clipKindForCrs crs of
        Clip.ClipSmallCircle {lon0Deg, lat0Deg, radiusDeg} =>
          let
            val axis = GeoSphere.fromLonLatDeg (lon0Deg, lat0Deg)
            val rRad = clamp (0.01, 179.9, radiusDeg) * degToRad
            val cosR = Math.cos rRad
            val sinR = Math.sin rRad
            val refV = if Real.abs (#z axis) < 0.9 then {x = 0.0, y = 0.0, z = 1.0} else {x = 1.0, y = 0.0, z = 0.0}
            val u = GeoSphere.normalize (GeoSphere.cross (refV, axis))
            val v = GeoSphere.normalize (GeoSphere.cross (axis, u))
            val n = 120
            val pts = Vector.tabulate (n, fn i =>
              let
                val th = 2.0 * pi * Real.fromInt i / Real.fromInt n
                val ct = Math.cos th
                val st = Math.sin th
                val p = GeoSphere.normalize {
                  x = cosR * #x axis + sinR * (ct * #x u + st * #x v),
                  y = cosR * #y axis + sinR * (ct * #y u + st * #y v),
                  z = cosR * #z axis + sinR * (ct * #z u + st * #z v)
                }
              in
                GeoSphere.toLonLatDeg p
              end)
          in
            ringToContours pts
          end
      | Clip.ClipAntimeridian lon0 =>
          let
            val latLim =
              case C.kind (Clip.extractHoriz crs) of
                C.Projected {method = C.WebMercator, ...} => 85.0
              | C.Projected {method = C.Mercator, ...} => 85.0
              | _ => 89.9
            val eps = 1.0e~4
            val west = Clip.wrapLonDeg (lon0 - 180.0 + eps)
            val east = Clip.wrapLonDeg (lon0 + 180.0 - eps)
            val btm = List.map (fn d => (Clip.wrapLonDeg (lon0 + d), ~latLim)) (sampleRange (~180.0 + eps, 180.0 - eps, 10.0))
            val rgt = List.map (fn la => (east, la)) (sampleRange (~latLim, latLim, 5.0))
            val top = List.rev (List.map (fn d => (Clip.wrapLonDeg (lon0 + d), latLim)) (sampleRange (~180.0 + eps, 180.0 - eps, 10.0)))
            val lft = List.rev (List.map (fn la => (west, la)) (sampleRange (~latLim, latLim, 5.0)))
          in
            ringToContours (Vector.fromList (btm @ rgt @ top @ lft))
          end
      | Clip.ClipNone => []
    end

  fun graticuleNode {book : FontBook.t,
                     theme : VizTheme.t,
                     crs : C.t,
                     toScreen : real * real -> G2.point,
                     viewport : G2.box,
                     tolerancePt : real}
                    (spec : graticule_spec) : Draw.node =
    let
      val major = graticuleLines {
        crs = crs, toScreen = toScreen, tolerancePt = tolerancePt,
        lonStepDeg = #lonStepDeg spec, latStepDeg = #latStepDeg spec,
        lonRangeDeg = #lonRangeDeg spec, latRangeDeg = #latRangeDeg spec
      }
      val majorContours =
        List.concat (List.map (fn (_, pts) => DP.polyline pts) (#meridians major @ #parallels major))
      val majorNode =
        if List.null majorContours then Draw.Empty
        else Draw.Stroke {
          contours = majorContours,
          style = #majorStroke spec,
          paint = Draw.Solid (#majorColor spec)
        }
      val minDivs = Int.min (10, #minorDivisions spec)
      val minorNode =
        if minDivs <= 1 then Draw.Empty
        else
          let
            val divs = Real.fromInt minDivs
            val minor = graticuleLines {
              crs = crs, toScreen = toScreen, tolerancePt = tolerancePt,
              lonStepDeg = #lonStepDeg spec / divs, latStepDeg = #latStepDeg spec / divs,
              lonRangeDeg = #lonRangeDeg spec, latRangeDeg = #latRangeDeg spec
            }
            val cs = List.concat (List.map (fn (_, pts) => DP.polyline pts) (#meridians minor @ #parallels minor))
            val st = Option.getOpt (#minorStroke spec, #majorStroke spec)
            val col = Option.getOpt (#minorColor spec, Color.withAlpha 0.45 (#majorColor spec))
          in
            if List.null cs then Draw.Empty
            else Draw.Stroke {contours = cs, style = st, paint = Draw.Solid col}
          end

      val validClipOpt =
        case #clipExtent spec of
          NONE => NONE
        | SOME cb =>
            if Real.isFinite (#minX cb) andalso Real.isFinite (#minY cb)
               andalso Real.isFinite (#maxX cb) andalso Real.isFinite (#maxY cb)
               andalso #maxX cb > #minX cb andalso #maxY cb > #minY cb
            then SOME cb
            else NONE

      val labelNodes =
        if not (#showLabels spec) then []
        else
          let
            val clipBox = Option.getOpt (validClipOpt, viewport)
            fun inClip p = G2.containsPoint (G2.padBox 4.0 clipBox, p)
            fun placeAt (p : G2.point, txt : string, dx : real, dy : real) : Draw.node option =
              if not (inClip p) then NONE
              else
                let
                  val para = layoutLabel (book, theme, #labelSizePt spec, txt)
                  val org = G2.pt (#x p + dx - 0.5 * #widthPt para, #y p + dy - 0.5 * #heightPt para)
                  val nd = Draw.Paragraph {origin = org, paragraph = para, paint = Draw.Solid (#labelColor spec)}
                in
                  SOME (wrapHalo (#haloColor spec, 1.3, nd))
                end
            (* Label parallels at their start or end; meridians at bottom/equator *)
            val parLabels = List.mapPartial (fn (lat, pts) =>
              if Vector.length pts < 2 orelse Real.abs lat > 85.0 then NONE
              else
                let val p = Vector.sub (pts, 0)
                in placeAt (p, formatLatDeg lat, 16.0, ~2.0) end) (#parallels major)
            val merLabels = List.mapPartial (fn (lon, pts) =>
              if Vector.length pts < 2 then NONE
              else
                let val p = Vector.sub (pts, 0)
                in placeAt (p, formatLonDeg lon, 0.0, ~6.0) end) (#meridians major)
          in
            parLabels @ merLabels
          end

      val content = Draw.Group (minorNode :: majorNode :: labelNodes)
    in
      case validClipOpt of
        NONE => content
      | SOME cb => Draw.Clip {contours = DP.rect cb, rule = Draw.NonZero, child = content}
    end

  (* ---- Tissot's indicatrices ---- *)

  fun tissotGeoms {crs : C.t,
                   toScreen : real * real -> G2.point,
                   tolerancePt : real}
                  (spec : tissot_spec) : G2.point vector list =
    let
      val (lonMin, lonMax) = #lonRangeDeg spec
      val (latMin, latMax) = #latRangeDeg spec
      val rangeValid =
        Real.isFinite lonMin andalso Real.isFinite lonMax
        andalso Real.isFinite latMin andalso Real.isFinite latMax
        andalso lonMax >= lonMin andalso latMax >= latMin
    in
      if not rangeValid then []
      else
        let
          val lons = seqSteps (clamp (~180.0, 180.0, lonMin), clamp (~180.0, 180.0, lonMax), #lonStepDeg spec)
          val lats = seqSteps (clamp (~85.0, 85.0, latMin), clamp (~85.0, 85.0, latMax), #latStepDeg spec)
          val proj = makeScreenProj (crs, toScreen)
          val rawProj = Clip.makeProjector crs
          val tol = if Real.isFinite tolerancePt andalso tolerancePt > 0.0 then tolerancePt else 0.5
          val rMeters =
            if Real.isFinite (#radiusMeters spec) then Real.max (1000.0, #radiusMeters spec)
            else 500000.0

          fun geodesicCircle (lon, lat) =
            let
              val n = 36
              val ringPts = List.mapPartial (fn i =>
                let
                  val az = 360.0 * Real.fromInt i / Real.fromInt n
                  val res = D.direct D.wgs84 {latDeg = lat, lonDeg = lon, aziDeg = az, sMeters = rMeters}
                in
                  if Real.isFinite (#lonDeg res) andalso Real.isFinite (#latDeg res) then
                    SOME (G.xy (Clip.wrapLonDeg (#lonDeg res), clamp (~89.9, 89.9, #latDeg res)))
                  else NONE
                end) (List.tabulate (n, fn i => i))
            in
              if List.length ringPts < 3 then []
              else
                let
                  val closed = Vector.fromList (ringPts @ [List.hd ringPts])
                  val polyG = G.make (SOME 4326) G.XY (G.Polygon (SOME {exterior = closed, holes = Vector.fromList []}))
                  val clipped =
                    case Clip.clipKindForCrs crs of
                      Clip.ClipNone => polyG
                    | Clip.ClipAntimeridian lon0 => Clip.clipAntimeridian lon0 polyG
                    | Clip.ClipSmallCircle cap => Clip.clipSmallCircle cap polyG
                  val cfg = {project = proj, tolerancePt = tol, maxDepth = 4}
                  fun extract (G.Polygon (SOME {exterior, ...})) =
                        (case Clip.resampleRing cfg (Vector.map (fn c => (#x c, #y c)) exterior) of
                           SOME sr => [sr]
                         | NONE => [])
                    | extract (G.MultiPolygon ps) =
                        Vector.foldr (fn ({exterior, ...}, acc) =>
                          case Clip.resampleRing cfg (Vector.map (fn c => (#x c, #y c)) exterior) of
                            SOME sr => sr :: acc
                          | NONE => acc) [] ps
                    | extract _ = []
                in
                  extract (#geom clipped)
                end
            end
            handle E.GisError _ => []

          fun analyticalEllipse (lon, lat) =
            (case (proj (lon, lat), rawProj (lon, lat)) of
               (SOME cScr, SOME (mx0, my0)) =>
                 let
                   val ti = P.tissotIndicatrix crs (lon, lat)
                   (* Measure local screen points per projected meter *)
                   val p0 = toScreen (mx0, my0)
                   val pDx = toScreen (mx0 + 1000.0, my0)
                   val pDy = toScreen (mx0, my0 + 1000.0)
                   val az = #azimuthRad ti
                 in
                   if not (G2.isFinitePoint p0 andalso G2.isFinitePoint pDx
                           andalso G2.isFinitePoint pDy andalso Real.isFinite az)
                   then []
                   else
                     let
                       val sx = G2.dist (p0, pDx) / 1000.0
                       val sy = G2.dist (p0, pDy) / 1000.0
                       val sScale = 0.5 * (sx + sy)
                       val aPt = #semiMajor ti * rMeters * sScale
                       val bPt = #semiMinor ti * rMeters * sScale
                     in
                       if not (Real.isFinite aPt andalso Real.isFinite bPt
                               andalso aPt > 0.2 andalso bPt > 0.2)
                       then []
                       else
                         let
                           val ca = Math.cos az
                           val sa = Math.sin az
                           val n = 36
                           val ring = Vector.tabulate (n + 1, fn i =>
                             let
                               val th = 2.0 * pi * Real.fromInt (i mod n) / Real.fromInt n
                               val lx = aPt * Math.cos th
                               val ly = bPt * Math.sin th
                               val rx = lx * ca - ly * sa
                               val ry = ~(lx * sa + ly * ca)
                             in
                               G2.pt (#x cScr + rx, #y cScr + ry)
                             end)
                         in
                           if Vector.all G2.isFinitePoint ring then [ring] else []
                         end
                     end
                 end
             | _ => [])
            handle E.GisError _ => []

          fun insideClip (lon, lat) =
            case Clip.clipKindForCrs crs of
              Clip.ClipSmallCircle {lon0Deg, lat0Deg, radiusDeg} =>
                let
                  val p = GeoSphere.fromLonLatDeg (lon, lat)
                  val ax = GeoSphere.fromLonLatDeg (lon0Deg, lat0Deg)
                in
                  GeoSphere.angleRad (p, ax) <= (radiusDeg - 2.0) * degToRad
                end
            | _ => true
        in
          List.concat (List.map (fn lat =>
            List.concat (List.map (fn lon =>
              if not (insideClip (lon, lat)) then []
              else if #useAnalytical spec then analyticalEllipse (lon, lat)
              else geodesicCircle (lon, lat)) lons)) lats)
        end
    end

  fun tissotIndicatrices cfg (spec : tissot_spec) : Draw.node =
    let
      val rings = tissotGeoms cfg spec
      val contours = List.concat (List.map DP.polygon rings)
      val sw = if Real.isFinite (#strokeWidthPt spec) then Real.max (0.2, #strokeWidthPt spec) else 0.75
    in
      if List.null contours then Draw.Empty
      else
        Draw.FillAndStroke {
          contours = contours,
          rule = Draw.NonZero,
          fill = Draw.Solid (#fillColor spec),
          style = {
            widthPt = sw,
            cap = DP.CapRound,
            join = DP.JoinRound,
            dash = [],
            dashOffset = 0.0
          },
          stroke = Draw.Solid (#strokeColor spec)
        }
    end

  (* ---- Automatic geodesic scale bar ---- *)

  fun snapNice (maxVal : real) : real =
    if not (Real.isFinite maxVal) orelse maxVal <= 0.0 then 1.0
    else
      let
        val l10 = Math.log10 maxVal
      in
        if not (Real.isFinite l10) then 1.0
        else
          let
            val exp10 = Real.floor l10 handle Overflow => 0
            val pow10 = Math.pow (10.0, Real.fromInt exp10)
          in
            if not (Real.isFinite pow10) orelse pow10 <= 0.0 then 1.0
            else
              let
                val norm = maxVal / pow10
                val factor =
                  if norm >= 5.0 then 5.0
                  else if norm >= 2.0 then 2.0
                  else 1.0
              in
                factor * pow10
              end
          end
      end

  fun computeScaleBar {centerLonDeg : real,
                       centerLatDeg : real,
                       centerScreen : G2.point,
                       screenToLonLat : G2.point -> (real * real) option,
                       maxWidthPt : real,
                       units : scale_units}
      : {distanceMeters : real,
         displayValue : real,
         unitLabel : string,
         widthPt : real} =
    let
      val wMax = if Real.isFinite maxWidthPt then clamp (10.0, 10000.0, maxWidthPt) else 90.0
      fun geodesicSpan (lo1, la1, lo2, la2) : real option =
        if not (Real.isFinite lo1 andalso Real.isFinite la1
                andalso Real.isFinite lo2 andalso Real.isFinite la2)
        then NONE
        else
          (let
             val inv = D.inverse D.wgs84 {
               lat1Deg = clamp (~90.0, 90.0, la1),
               lon1Deg = Clip.wrapLonDeg lo1,
               lat2Deg = clamp (~90.0, 90.0, la2),
               lon2Deg = Clip.wrapLonDeg lo2
             }
           in
             if Real.isFinite (#sMeters inv) then SOME (Real.max (1.0, #sMeters inv))
             else NONE
           end
           handle E.GisError _ => NONE)
      val spanMeters =
        if not (G2.isFinitePoint centerScreen) then 100000.0
        else
          let
            val halfW = 0.5 * wMax
            val pLeft = G2.pt (#x centerScreen - halfW, #y centerScreen)
            val pRight = G2.pt (#x centerScreen + halfW, #y centerScreen)
          in
            case (screenToLonLat pLeft, screenToLonLat pRight) of
              (SOME (lo1, la1), SOME (lo2, la2)) =>
                (case geodesicSpan (lo1, la1, lo2, la2) of
                   SOME s => s
                 | NONE => 100000.0)
            | _ =>
                (* Fallback using a small horizontal offset around centerScreen *)
                let
                  val epsPt = 4.0
                  val pA = G2.pt (#x centerScreen - epsPt, #y centerScreen)
                  val pB = G2.pt (#x centerScreen + epsPt, #y centerScreen)
                in
                  case (screenToLonLat pA, screenToLonLat pB) of
                    (SOME (lo1, la1), SOME (lo2, la2)) =>
                      (case geodesicSpan (lo1, la1, lo2, la2) of
                         SOME s =>
                           let val scaled = s * (wMax / (2.0 * epsPt))
                           in if Real.isFinite scaled then Real.max (1.0, scaled) else 100000.0 end
                       | NONE => 100000.0)
                  | _ =>
                      let
                        val _ = (centerLonDeg, centerLatDeg)
                      in
                        100000.0
                      end
                end
          end
      val metersPerPt = spanMeters / wMax
      val (unitLabel, unitMeters) =
        case units of
          Metric => if spanMeters >= 1500.0 then ("km", 1000.0) else ("m", 1.0)
        | Imperial => if spanMeters >= 804.672 then ("mi", 1609.344) else ("ft", 0.3048)
      val niceVal = snapNice (spanMeters / unitMeters)
      val distMeters = niceVal * unitMeters
      val rawWidthPt =
        if Real.isFinite metersPerPt andalso metersPerPt > 0.0 then distMeters / metersPerPt
        else wMax
      val widthPt = clamp (8.0, wMax, rawWidthPt)
    in
      {
        distanceMeters = distMeters,
        displayValue = niceVal,
        unitLabel = unitLabel,
        widthPt = widthPt
      }
    end

  fun scaleBarNode {book : FontBook.t,
                    theme : VizTheme.t,
                    centerLonDeg : real,
                    centerLatDeg : real,
                    centerScreen : G2.point,
                    screenToLonLat : G2.point -> (real * real) option}
                   (spec : scale_bar_spec) : Draw.node =
    if not (G2.isFinitePoint (#origin spec)) then Draw.Empty
    else
      let
        val info = computeScaleBar {
          centerLonDeg = centerLonDeg,
          centerLatDeg = centerLatDeg,
          centerScreen = centerScreen,
          screenToLonLat = screenToLonLat,
          maxWidthPt = #maxWidthPt spec,
          units = #units spec
        }
        val nSeg = Int.max (1, Int.min (10, #segments spec))
        val barW = #widthPt info
        val barH = if Real.isFinite (#barHeightPt spec) then Real.max (2.0, #barHeightPt spec) else 4.5
        val x0 = #x (#origin spec)
        val y0 = #y (#origin spec)
        val segW = barW / Real.fromInt nSeg

        val segNodes = List.tabulate (nSeg, fn i =>
          let
            val sx0 = x0 + Real.fromInt i * segW
            val sx1 = sx0 + segW
            val fillCol = if i mod 2 = 0 then #color spec else #secondaryColor spec
          in
            Draw.FillAndStroke {
              contours = DP.rect {minX = sx0, minY = y0, maxX = sx1, maxY = y0 + barH},
              rule = Draw.NonZero,
              fill = Draw.Solid fillCol,
              style = {widthPt = 0.7, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
              stroke = Draw.Solid (#color spec)
            }
          end)

        val zeroPara = layoutLabel (book, theme, #fontSizePt spec, "0")
        val maxText = fmtNum (#displayValue info) ^ " " ^ #unitLabel info
        val maxPara = layoutLabel (book, theme, #fontSizePt spec, maxText)
        val labelY = y0 - #heightPt zeroPara - 2.5
        val lbl0 = wrapHalo (#haloColor spec, 1.2,
          Draw.Paragraph {
            origin = G2.pt (x0 - 0.5 * #widthPt zeroPara, labelY),
            paragraph = zeroPara,
            paint = Draw.Solid (#color spec)
          })
        val lbl1 = wrapHalo (#haloColor spec, 1.2,
          Draw.Paragraph {
            origin = G2.pt (x0 + barW - 0.5 * #widthPt maxPara, labelY),
            paragraph = maxPara,
            paint = Draw.Solid (#color spec)
          })
      in
        Draw.Group (segNodes @ [lbl0, lbl1])
      end

  (* ---- North arrow / compass rose with meridian convergence ---- *)

  fun trueNorthAngleRad {crs : C.t,
                         toScreen : real * real -> G2.point,
                         lonLat : real * real} : real =
    let
      val (lon, lat) = lonLat
    in
      if not (Real.isFinite lon andalso Real.isFinite lat) then 0.0
      else
        let
          val raw = Clip.makeProjector crs
          val delta = 1.0e~3
          val latA = clamp (~89.9, 89.9, lat - delta)
          val latB = clamp (~89.9, 89.9, lat + delta)
          fun fallbackConv () =
            let
              val sf = P.scaleFactors crs (lon, clamp (~89.9, 89.9, lat))
              val a = ~(#meridianConvergenceRad sf)
            in
              if Real.isFinite a then a else 0.0
            end
            handle E.GisError _ => 0.0
        in
          case (raw (lon, latA), raw (lon, latB)) of
            (SOME mA, SOME mB) =>
              let
                val sA = toScreen mA
                val sB = toScreen mB
                val dx = #x sB - #x sA
                val dy = #y sB - #y sA
              in
                if G2.isFinitePoint sA andalso G2.isFinitePoint sB
                   andalso Real.isFinite dx andalso Real.isFinite dy
                   andalso (dx * dx + dy * dy) > 1.0e~12 then
                  (* Screen-up is (0, -1). Clockwise angle from screen-up is atan2(dx, -dy) *)
                  let val a = Math.atan2 (dx, ~dy)
                  in if Real.isFinite a then a else 0.0 end
                else fallbackConv ()
              end
          | _ => fallbackConv ()
        end
    end

  fun northArrowNode {book : FontBook.t,
                      theme : VizTheme.t,
                      crs : C.t,
                      toScreen : real * real -> G2.point,
                      centerLonLat : real * real}
                     (spec : north_arrow_spec) : Draw.node =
    if not (G2.isFinitePoint (#center spec)) then Draw.Empty
    else
      let
        val lonLat = Option.getOpt (#anchorLonLat spec, centerLonLat)
        val angRaw = trueNorthAngleRad {crs = crs, toScreen = toScreen, lonLat = lonLat}
        val angRad = if Real.isFinite angRaw then angRaw else 0.0
        val sz = if Real.isFinite (#sizePt spec) then Real.max (6.0, #sizePt spec) else 13.0
        val fs = if Real.isFinite (#fontSizePt spec) then Real.max (4.0, Real.min (72.0, #fontSizePt spec)) else 7.5
        val cx = #x (#center spec)
        val cy = #y (#center spec)
        val st = {widthPt = 0.85, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0}

        val glyphNode =
          case #style spec of
            SimpleArrow =>
              let
                val shaft = DP.polyline (Vector.fromList [G2.pt (0.0, sz), G2.pt (0.0, ~sz)])
                val head = DP.polygon (Vector.fromList [
                  G2.pt (0.0, ~sz),
                  G2.pt (~0.28 * sz, ~0.42 * sz),
                  G2.pt (0.0, ~0.55 * sz),
                  G2.pt (0.28 * sz, ~0.42 * sz)
                ])
              in
                Draw.Group [
                  Draw.Stroke {contours = shaft, style = {widthPt = 1.6, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0}, paint = Draw.Solid (#primaryColor spec)},
                  Draw.Fill {contours = head, rule = Draw.NonZero, paint = Draw.Solid (#primaryColor spec)}
                ]
              end
          | ClassicSplit =>
              let
                val leftHalf = DP.polygon (Vector.fromList [
                  G2.pt (0.0, ~sz), G2.pt (~0.45 * sz, 0.75 * sz), G2.pt (0.0, 0.42 * sz)
                ])
                val rightHalf = DP.polygon (Vector.fromList [
                  G2.pt (0.0, ~sz), G2.pt (0.0, 0.42 * sz), G2.pt (0.45 * sz, 0.75 * sz)
                ])
              in
                Draw.Group [
                  Draw.FillAndStroke {contours = leftHalf, rule = Draw.NonZero, fill = Draw.Solid (#primaryColor spec), style = st, stroke = Draw.Solid (#primaryColor spec)},
                  Draw.FillAndStroke {contours = rightHalf, rule = Draw.NonZero, fill = Draw.Solid (#secondaryColor spec), style = st, stroke = Draw.Solid (#primaryColor spec)}
                ]
              end
          | CompassRose =>
              let
                val rOuter = sz
                val rInner = 0.24 * sz
                fun armPts (ang0, side) =
                  let
                    val ca = Math.cos ang0
                    val sa = Math.sin ang0
                    val ca1 = Math.cos (ang0 + side * 0.25 * pi)
                    val sa1 = Math.sin (ang0 + side * 0.25 * pi)
                  in
                    DP.polygon (Vector.fromList [
                      G2.origin,
                      G2.pt (rOuter * ca, rOuter * sa),
                      G2.pt (rInner * ca1, rInner * sa1)
                    ])
                  end
                val dirs = [~0.5 * pi, 0.0, 0.5 * pi, pi]
                val wedges = List.concat (List.map (fn a => [
                  Draw.FillAndStroke {contours = armPts (a, 1.0), rule = Draw.NonZero, fill = Draw.Solid (#primaryColor spec), style = st, stroke = Draw.Solid (#primaryColor spec)},
                  Draw.FillAndStroke {contours = armPts (a, ~1.0), rule = Draw.NonZero, fill = Draw.Solid (#secondaryColor spec), style = st, stroke = Draw.Solid (#primaryColor spec)}
                ]) dirs)
                val ring = Draw.Stroke {
                  contours = DP.circle (G2.origin, 0.52 * sz),
                  style = {widthPt = 0.65, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
                  paint = Draw.Solid (#primaryColor spec)
                }
              in
                Draw.Group (ring :: wedges)
              end

        val xf = G2.mul (G2.translate (cx, cy), G2.rotateRad angRad)
        val arrowRot = Draw.Transform (xf, glyphNode)

        (* Place "N" label slightly beyond the north tip *)
        val tipLocal = G2.pt (0.0, ~(sz + 0.45 * fs + 2.0))
        val tipScreen = G2.applyPoint (xf, tipLocal)
        val nPara = layoutLabel (book, theme, fs, "N")
        val nNode = wrapHalo (#haloColor spec, 1.2,
          Draw.Paragraph {
            origin = G2.pt (#x tipScreen - 0.5 * #widthPt nPara, #y tipScreen - 0.5 * #heightPt nPara),
            paragraph = nPara,
            paint = Draw.Solid (#labelColor spec)
          })
      in
        Draw.Group [arrowRot, nNode]
      end
end
