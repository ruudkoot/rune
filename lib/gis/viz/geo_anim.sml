(* Pure geospatial animation helpers: Orthographic globe rotation frames,
   projection parameter morphing, interpolated temporal choropleths,
   frame samplers for APNG export, and dirty bounding boxes for partial
   rasterization (docs/plans/lib/gis.md, M18).

   Implements: GEO_ANIM *)
structure GeoAnim :> GEO_ANIM =
struct
  structure E = GisError
  structure G = GeoGeom
  structure G2 = Geom2d

  datatype easing =
      EaseLinear
    | EaseInOutQuad
    | EaseInOutCubic
    | EaseOutCubic
    | EaseInOutSine
    | EaseCustom of real -> real

  fun clamp (lo : real, hi : real, x : real) : real =
    if not (Real.isFinite x) then lo
    else if x < lo then lo
    else if x > hi then hi
    else x

  fun evalEasing (e : easing) (t0 : real) : real =
    let
      val t = clamp (0.0, 1.0, t0)
    in
      case e of
        EaseLinear => t
      | EaseInOutQuad =>
          if t < 0.5 then 2.0 * t * t
          else 1.0 - 2.0 * (1.0 - t) * (1.0 - t)
      | EaseInOutCubic =>
          if t < 0.5 then 4.0 * t * t * t
          else 1.0 - 4.0 * (1.0 - t) * (1.0 - t) * (1.0 - t)
      | EaseOutCubic =>
          let val u = 1.0 - t in 1.0 - u * u * u end
      | EaseInOutSine =>
          0.5 * (1.0 - Math.cos (Math.pi * t))
      | EaseCustom f =>
          clamp (0.0, 1.0, f t)
    end

  fun sampleFrames (n : int) (mkMap : real -> GeoMap.t) : Draw.scene vector =
    if n < 1 then
      E.fail (E.InvalidGeometry, "GeoAnim.sampleFrames: frame count must be >= 1")
    else if n = 1 then
      Vector.fromList [GeoMap.toDraw (mkMap 0.0)]
    else
      Vector.tabulate (n, fn i =>
        let val t = Real.fromInt i / Real.fromInt (n - 1)
        in GeoMap.toDraw (mkMap t) end)

  fun lerp (a : real, b : real, t : real) : real =
    if t <= 0.0 then a
    else if t >= 1.0 then b
    else (1.0 - t) * a + t * b

  fun rotateGlobeFrames cfg : Draw.scene vector =
    let
      val n = #frames cfg
      val _ =
        if n < 1 then E.fail (E.InvalidGeometry, "GeoAnim.rotateGlobeFrames: frames must be >= 1")
        else if not (Real.isFinite (#startLonDeg cfg) andalso Real.isFinite (#endLonDeg cfg)
                     andalso Real.isFinite (#startLatDeg cfg) andalso Real.isFinite (#endLatDeg cfg)
                     andalso Real.isFinite (#startRollDeg cfg) andalso Real.isFinite (#endRollDeg cfg))
                orelse Real.abs (#startLatDeg cfg) > 90.0
                orelse Real.abs (#endLatDeg cfg) > 90.0
        then E.fail (E.InvalidGeometry, "GeoAnim.rotateGlobeFrames: invalid rotation parameters")
        else ()
      val orthoCrs = Crs.fromProjString "+proj=ortho +lat_0=0 +lon_0=0 +datum=WGS84 +units=m +no_defs"
      val baseOrtho = GeoMap.withCrs orthoCrs (#baseMap cfg)
    in
      sampleFrames n (fn t =>
        let
          val u = evalEasing (#easing cfg) t
          val lon0 = lerp (#startLonDeg cfg, #endLonDeg cfg, u)
          val lat0 = clamp (~90.0, 90.0, lerp (#startLatDeg cfg, #endLatDeg cfg, u))
          val roll = lerp (#startRollDeg cfg, #endRollDeg cfg, u)
        in
          GeoMap.withGlobeRotation {lon0Deg = lon0, lat0Deg = lat0, rollDeg = roll} baseOrtho
        end)
    end

  fun validExtentOpt (NONE : G.bbox option) : bool = true
    | validExtentOpt (SOME b) =
        Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
        andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
        andalso #maxX b > #minX b andalso #maxY b > #minY b

  fun morphProjFrames cfg : Draw.scene vector =
    let
      val n = #frames cfg
      val fp = #fromParams cfg
      val tp = #toParams cfg
      val _ =
        if n < 1 then E.fail (E.InvalidGeometry, "GeoAnim.morphProjFrames: frames must be >= 1")
        else if not (Real.isFinite (#lon0Deg fp) andalso Real.isFinite (#lat0Deg fp) andalso Real.isFinite (#rollDeg fp)
                     andalso Real.isFinite (#lon0Deg tp) andalso Real.isFinite (#lat0Deg tp) andalso Real.isFinite (#rollDeg tp))
                orelse Real.abs (#lat0Deg fp) > 90.0 orelse Real.abs (#lat0Deg tp) > 90.0
                orelse not (validExtentOpt (#extent fp) andalso validExtentOpt (#extent tp))
        then E.fail (E.InvalidGeometry, "GeoAnim.morphProjFrames: invalid projection parameters")
        else ()
    in
      sampleFrames n (fn t =>
        let
          val u = evalEasing (#easing cfg) t
          val lon0 = lerp (#lon0Deg fp, #lon0Deg tp, u)
          val lat0 = clamp (~90.0, 90.0, lerp (#lat0Deg fp, #lat0Deg tp, u))
          val roll = lerp (#rollDeg fp, #rollDeg tp, u)
          val m1 = GeoMap.withGlobeRotation {lon0Deg = lon0, lat0Deg = lat0, rollDeg = roll} (#baseMap cfg)
        in
          case (#extent fp, #extent tp) of
            (SOME b0, SOME b1) =>
              GeoMap.withExtent {
                minX = lerp (#minX b0, #minX b1, u),
                minY = lerp (#minY b0, #minY b1, u),
                maxX = lerp (#maxX b0, #maxX b1, u),
                maxY = lerp (#maxY b0, #maxY b1, u)
              } m1
          | (SOME b0, NONE) => GeoMap.withExtent b0 m1
          | (NONE, SOME b1) => GeoMap.withExtent b1 m1
          | (NONE, NONE) => m1
        end)
    end

  fun prepareSeries (series0 : (real * real) list) : (real * real) list =
    let
      val finite = List.filter (fn (t, v) => Real.isFinite t andalso Real.isFinite v) series0
    in
      ListSort.sort (fn ((t1, _), (t2, _)) => Real.compare (t1, t2)) finite
    end

  fun interpSortedSeries (sorted : (real * real) list, tau : real) : real option =
    let
      fun walk [] = NONE
        | walk [(_, v)] = SOME v
        | walk ((t0, v0) :: (rest as ((t1, v1) :: _))) =
            if tau <= t0 then SOME v0
            else if tau <= t1 then
              let val dtHalf = 0.5 * t1 - 0.5 * t0
              in
                if dtHalf <= 0.5e~12 then SOME v1
                else
                  let val alpha = clamp (0.0, 1.0, (0.5 * tau - 0.5 * t0) / dtHalf)
                  in SOME (lerp (v0, v1, alpha)) end
              end
            else walk rest
    in
      walk sorted
    end

  fun temporalChoroplethFrames cfg : Draw.scene vector =
    let
      val n = #frames cfg
      val _ =
        if n < 1 then E.fail (E.InvalidGeometry, "GeoAnim.temporalChoroplethFrames: frames must be >= 1")
        else ()
      val prepared = List.map (fn f => {
        id = #id f,
        geometry = #geometry f,
        series = prepareSeries (#series f)
      }) (#features cfg)
      val allTimes = List.concat (List.map (fn f => List.map #1 (#series f)) prepared)
      val (tMin, tMax) =
        case allTimes of
          [] => (0.0, 1.0)
        | t0 :: rest =>
            List.foldl (fn (t, (lo, hi)) => (Real.min (lo, t), Real.max (hi, t))) (t0, t0) rest
    in
      sampleFrames n (fn t =>
        let
          val u = evalEasing (#easing cfg) t
          val tau = lerp (tMin, tMax, u)
          val feats = List.map (fn f => {
            id = #id f,
            geometry = #geometry f,
            value = interpSortedSeries (#series f, tau)
          }) prepared
          val m1 = GeoMap.addChoropleth {
            id = #layerId cfg,
            features = feats,
            colorScale = #colorScale cfg,
            domain = #domain cfg,
            noDataColor = #noDataColor cfg,
            noDataLabel = #noDataLabel cfg,
            legendTitle = Option.map (fn tf => tf tau) (#legendTitle cfg),
            precision = #precision cfg,
            stroke = #stroke cfg,
            strokeWidthPt = #strokeWidthPt cfg
          } (#baseMap cfg)
        in
          m1
        end)
    end

  (* ---- Dirty bounding box diffing ---- *)

  fun boxesTouchOrOverlap (pad : real, a : G2.box, b : G2.box) : bool =
    #minX a <= #maxX b + pad andalso #maxX a + pad >= #minX b
    andalso #minY a <= #maxY b + pad andalso #maxY a + pad >= #minY b

  fun mergeBoxes (boxes : G2.box list) : G2.box list =
    let
      fun addBox (bx, acc) =
        let
          val (overlapping, separate) =
            List.partition (fn other => boxesTouchOrOverlap (2.0, bx, other)) acc
        in
          case overlapping of
            [] => bx :: acc
          | _ =>
              let val merged = List.foldl G2.unionBox bx overlapping
              in addBox (merged, separate) end
        end
    in
      List.rev (List.foldl addBox [] boxes)
    end

  fun boxApproxEqual (a : G2.box, b : G2.box) : bool =
    Real.abs (#minX a - #minX b) < 1.0e~6
    andalso Real.abs (#minY a - #minY b) < 1.0e~6
    andalso Real.abs (#maxX a - #maxX b) < 1.0e~6
    andalso Real.abs (#maxY a - #maxY b) < 1.0e~6

  fun bgEqual (NONE, NONE) = true
    | bgEqual (SOME a, SOME b) = Color.approxEqual 1.0e~6 (a, b)
    | bgEqual _ = false

  fun isFiniteBox (b : G2.box) : bool =
    Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
    andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)

  fun mapDiff (cm0 : GeoMap.compiled_map, cm1 : GeoMap.compiled_map) : G2.box list =
    let
      val meta0 = GeoMap.mapViewMeta cm0
      val meta1 = GeoMap.mapViewMeta cm1
      val sc0 = GeoMap.scene cm0
      val sc1 = GeoMap.scene cm1
      val w = #widthPt meta1
      val h = #heightPt meta1
      val fullBox : G2.box = {minX = 0.0, minY = 0.0, maxX = w, maxY = h}
    in
      if Real.abs (#widthPt meta0 - w) > 1.0e~6
         orelse Real.abs (#heightPt meta0 - h) > 1.0e~6
         orelse #viewHash meta0 <> #viewHash meta1
         orelse not (bgEqual (#background sc0, #background sc1))
      then [fullBox]
      else
        let
          val snaps0 = GeoMap.featureSnapshots cm0
          val snaps1 = GeoMap.featureSnapshots cm1
          fun keyOf s =
            Int.toString (String.size (#layerId s)) ^ ":" ^ #layerId s ^ ":" ^ #featureId s
          val map0 = List.foldl (fn (s, m) => StringMap.insert (m, keyOf s, s)) StringMap.empty snaps0
          val map1 = List.foldl (fn (s, m) => StringMap.insert (m, keyOf s, s)) StringMap.empty snaps1
          val dirtyRev = ref ([] : G2.box list)
          fun pushBox bx =
            if isFiniteBox bx then dirtyRev := bx :: !dirtyRev else ()
          val () = List.app (fn s0 =>
            case StringMap.find (map1, keyOf s0) of
              NONE => pushBox (#bbox s0)
            | SOME s1 =>
                if #hash s0 <> #hash s1 orelse not (boxApproxEqual (#bbox s0, #bbox s1)) then
                  (if isFiniteBox (#bbox s0) andalso isFiniteBox (#bbox s1) then
                     pushBox (G2.unionBox (#bbox s0, #bbox s1))
                   else (pushBox (#bbox s0); pushBox (#bbox s1)))
                else ()) snaps0
          val () = List.app (fn s1 =>
            case StringMap.find (map0, keyOf s1) of
              NONE => pushBox (#bbox s1)
            | SOME _ => ()) snaps1
          val padded = List.map (fn bx =>
            {
              minX = Real.max (0.0, #minX bx - 2.0),
              minY = Real.max (0.0, #minY bx - 2.0),
              maxX = Real.min (w, #maxX bx + 2.0),
              maxY = Real.min (h, #maxY bx + 2.0)
            }) (!dirtyRev)
          val nonEmpty = List.filter (fn b => #maxX b > #minX b andalso #maxY b > #minY b) padded
        in
          mergeBoxes nonEmpty
        end
    end

  val maxDirtyDimPx = 1000000

  fun clampToIntFloor (lo : int, hi : int, x : real) : int =
    if Real.isNan x then lo
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else Real.floor x

  fun clampToIntCeil (lo : int, hi : int, x : real) : int =
    if Real.isNan x then hi
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else Real.ceil x

  fun dirtyRectsPx {dpi : real, padPt : real} (cm0, cm1) : DrawRaster.rect_px list =
    let
      val boxes = mapDiff (cm0, cm1)
      val sc = GeoMap.scene cm1
      val ptToPx = if Real.isFinite dpi andalso dpi > 0.0 then dpi / 72.0 else 1.0
      val fullW = clampToIntCeil (1, maxDirtyDimPx, #widthPt sc * ptToPx - 1.0e~9)
      val fullH = clampToIntCeil (1, maxDirtyDimPx, #heightPt sc * ptToPx - 1.0e~9)
      val pad = Real.max (0.0, if Real.isFinite padPt then padPt else 0.0)
    in
      List.mapPartial (fn b =>
        let
          val x0 = clampToIntFloor (0, fullW - 1, (#minX b - pad) * ptToPx)
          val y0 = clampToIntFloor (0, fullH - 1, (#minY b - pad) * ptToPx)
          val x1 = clampToIntCeil (x0 + 1, fullW, (#maxX b + pad) * ptToPx)
          val y1 = clampToIntCeil (y0 + 1, fullH, (#maxY b + pad) * ptToPx)
        in
          if x1 > x0 andalso y1 > y0 then
            SOME {x = x0, y = y0, width = x1 - x0, height = y1 - y0}
          else NONE
        end) boxes
    end
end
