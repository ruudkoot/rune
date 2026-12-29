(* Internal D3-geo adaptive midpoint resampling and spherical S^2 antimeridian /
   horizon clipping for `lib/gis/viz` (docs/plans/lib/gis.md, M17).

   Not exported from `lib/gis/viz/library.build`; called by `GeoWorld`,
   `GisVizFurniture`, and `GeoMap` (M18). *)
structure GisVizClip =
struct
  structure E = GisError
  structure G = GeoGeom
  structure S2 = GeoSphere
  structure GO = GeoOverlay
  structure C = Crs
  structure P = Proj
  structure G2 = Geom2d

  val pi = Math.pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi
  val seamEps = 1.0e~6

  datatype resample_mode =
      GeographicMidpoint
    | GeographicMidpointLinear
    | GreatCircleMidpoint

  datatype clip_kind =
      ClipNone
    | ClipAntimeridian of real
    | ClipSmallCircle of {
        lon0Deg : real,
        lat0Deg : real,
        radiusDeg : real
      }

  val maxGeomDepth = 64

  fun clamp (lo : real, hi : real, x : real) : real =
    if not (Real.isFinite x) then lo
    else if x < lo then lo else if x > hi then hi else x

  fun wrapLonDeg (lon : real) : real =
    if not (Real.isFinite lon) then 0.0
    else
      let
        val d = Real.rem (lon, 360.0)
      in
        if not (Real.isFinite d) then 0.0
        else if d > 180.0 then d - 360.0
        else if d <= ~180.0 then d + 360.0
        else d
      end

  fun wrapTwoPi (a : real) : real =
    if not (Real.isFinite a) then 0.0
    else
      let
        val twoPi = 2.0 * pi
        val r = Real.rem (a, twoPi)
      in
        if not (Real.isFinite r) then 0.0
        else if r < 0.0 then r + twoPi else r
      end

  (* ---- Projection-aware clip-region inference ---- *)

  fun extractHoriz (crs : C.t) : C.t =
    case C.kind crs of
      C.Compound {horizontal, ...} => extractHoriz horizontal
    | _ => crs

  fun clipKindForCrs (crs : C.t) : clip_kind =
    let
      val hc = extractHoriz crs
    in
      case C.kind hc of
        C.Geographic2D _ => ClipAntimeridian 0.0
      | C.Geographic3D _ => ClipAntimeridian 0.0
      | C.Projected {method, params, ...} =>
          let
            val lon0 = if Real.isFinite (#lon0Deg params) then wrapLonDeg (#lon0Deg params) else 0.0
            val lat0 = if Real.isFinite (#lat0Deg params) then clamp (~90.0, 90.0, #lat0Deg params) else 0.0
          in
            case method of
              C.Orthographic =>
                ClipSmallCircle {lon0Deg = lon0, lat0Deg = lat0, radiusDeg = 89.8}
            | C.Gnomonic =>
                ClipSmallCircle {lon0Deg = lon0, lat0Deg = lat0, radiusDeg = 72.0}
            | C.VerticalPerspective =>
                let
                  val h =
                    if Real.isFinite (#heightMeters params) andalso #heightMeters params > 0.0
                    then #heightMeters params else 35785831.0
                  val p = 1.0 + h / 6378137.0
                  val rDeg = Math.acos (clamp (~1.0, 1.0, 1.0 / p)) * radToDeg - 0.15
                in
                  ClipSmallCircle {
                    lon0Deg = lon0,
                    lat0Deg = lat0,
                    radiusDeg = Real.max (5.0, rDeg)
                  }
                end
            | C.Geostationary =>
                let
                  val h =
                    if Real.isFinite (#heightMeters params) andalso #heightMeters params > 0.0
                    then #heightMeters params else 35785831.0
                  val rDeg = Math.acos (clamp (~1.0, 1.0, 6378137.0 / (6378137.0 + h))) * radToDeg - 0.3
                in
                  ClipSmallCircle {
                    lon0Deg = lon0,
                    lat0Deg = 0.0,
                    radiusDeg = Real.max (5.0, rDeg)
                  }
                end
            | C.PolarStereographic =>
                let
                  val pLat0 = if #south params orelse lat0 < 0.0 then ~90.0 else 90.0
                in
                  ClipSmallCircle {lon0Deg = lon0, lat0Deg = pLat0, radiusDeg = 135.0}
                end
            | C.Stereographic =>
                ClipSmallCircle {lon0Deg = lon0, lat0Deg = lat0, radiusDeg = 172.0}
            | C.ObliqueStereographic =>
                ClipSmallCircle {lon0Deg = lon0, lat0Deg = lat0, radiusDeg = 172.0}
            | C.LambertAzimuthalEqualArea =>
                ClipSmallCircle {lon0Deg = lon0, lat0Deg = lat0, radiusDeg = 172.0}
            | C.AzimuthalEquidistant =>
                ClipSmallCircle {lon0Deg = lon0, lat0Deg = lat0, radiusDeg = 172.0}
            | _ => ClipAntimeridian lon0
          end
      | _ => ClipNone
    end

  fun clampLatForCrs (crs : C.t) (latDeg : real) : real =
    case C.kind (extractHoriz crs) of
      C.Projected {method = C.WebMercator, ...} => clamp (~85.05112878, 85.05112878, latDeg)
    | C.Projected {method = C.Mercator, ...} => clamp (~85.0, 85.0, latDeg)
    | _ => clamp (~90.0, 90.0, latDeg)

  (* ---- Safe forward projection wrapper ---- *)

  fun makeProjector (crs : C.t) : real * real -> (real * real) option =
    let
      val hc = extractHoriz crs
    in
      case C.kind hc of
        C.Geographic2D _ =>
          (fn (lon, lat) =>
             if Real.isFinite lon andalso Real.isFinite lat then SOME (lon, lat) else NONE)
      | C.Geographic3D _ =>
          (fn (lon, lat) =>
             if Real.isFinite lon andalso Real.isFinite lat then SOME (lon, lat) else NONE)
      | C.Projected {baseCrs, method, params, ...} =>
          let
            val ell = #ellipsoid baseCrs
            val pmShift = #lonDeg (#primeMeridian baseCrs)
          in
            fn (lon, lat) =>
              if not (Real.isFinite lon andalso Real.isFinite lat) then NONE
              else
                let
                  val latC = clampLatForCrs hc lat
                  val (x, y) = P.forward (ell, method, params) (lon - pmShift, latC)
                in
                  if Real.isFinite x andalso Real.isFinite y then SOME (x, y) else NONE
                end
                handle E.GisError _ => NONE
          end
      | _ =>
          (fn (lon, lat) =>
             if Real.isFinite lon andalso Real.isFinite lat then SOME (lon, lat) else NONE)
    end

  (* ---- D3-geo adaptive midpoint resampling ---- *)

  fun geoMidpoint ((lon1, lat1) : real * real, (lon2, lat2) : real * real) : real * real =
    let
      val dlon = wrapLonDeg (lon2 - lon1)
      val lonM = wrapLonDeg (lon1 + 0.5 * dlon)
      val latM = 0.5 * (lat1 + lat2)
    in
      (lonM, latM)
    end

  fun geoMidpointLinear ((lon1, lat1) : real * real, (lon2, lat2) : real * real) : real * real =
    (0.5 * (lon1 + lon2), 0.5 * (lat1 + lat2))

  fun gcMidpoint (a : real * real, b : real * real) : real * real =
    let
      val p1 = S2.fromLonLatDeg a
      val p2 = S2.fromLonLatDeg b
      val dotVal = S2.dot (p1, p2)
    in
      if dotVal < ~0.999999999999 then geoMidpoint (a, b)
      else S2.toLonLatDeg (S2.interpolate 0.5 (p1, p2))
    end
    handle E.GisError _ => geoMidpoint (a, b)

  (* Resample a geographic segment (a -> b) into screen points ending at pb.
     Appends points in reverse onto `acc` (starting after pa). *)
  fun resampleSeg (mode : resample_mode,
                   project : real * real -> G2.point option,
                   tolSq : real,
                   maxDepth : int,
                   a : real * real, pa : G2.point,
                   b : real * real, pb : G2.point,
                   depth : int,
                   acc : G2.point list) : G2.point list =
    if depth >= maxDepth then pb :: acc
    else
      let
        val m =
          case mode of
            GeographicMidpoint => geoMidpoint (a, b)
          | GeographicMidpointLinear => geoMidpointLinear (a, b)
          | GreatCircleMidpoint => gcMidpoint (a, b)
      in
        case project m of
          NONE => pb :: acc
        | SOME pm =>
            let
              val dx = #x pb - #x pa
              val dy = #y pb - #y pa
              val d2 = dx * dx + dy * dy
              val longLinearSpan =
                case mode of
                  GeographicMidpointLinear =>
                    Real.abs (#1 b - #1 a) > 15.0 orelse Real.abs (#2 b - #2 a) > 15.0
                | _ => false
              val needSplit =
                if not (Real.isFinite d2) then false
                else if longLinearSpan then true
                else if d2 <= 1.0e~12 then
                  let
                    val dmx = #x pm - #x pa
                    val dmy = #y pm - #y pa
                  in
                    dmx * dmx + dmy * dmy > tolSq
                  end
                else
                  let
                    val dmx = #x pm - #x pa
                    val dmy = #y pm - #y pa
                    val crossVal = dy * dmx - dx * dmy
                    val perpSq = (crossVal * crossVal) / d2
                    val dotVal = dmx * dx + dmy * dy
                    val u = dotVal / d2
                    val dx2 = #x pb - #x pm
                    val dy2 = #y pb - #y pm
                    val angleFlip = dmx * dx2 + dmy * dy2 < 0.0
                  in
                    perpSq > tolSq orelse u < ~0.05 orelse u > 1.05 orelse angleFlip
                  end
            in
              if not needSplit then pb :: acc
              else
                let
                  val acc1 = resampleSeg (mode, project, tolSq, maxDepth, a, pa, m, pm, depth + 1, acc)
                in
                  resampleSeg (mode, project, tolSq, maxDepth, m, pm, b, pb, depth + 1, acc1)
                end
            end
      end

  fun resampleLineWithMode (mode : resample_mode)
                           {project : real * real -> G2.point option,
                            tolerancePt : real,
                            maxDepth : int}
                           (pts : (real * real) vector) : G2.point vector list =
    let
      val n = Vector.length pts
      val tol = if Real.isFinite tolerancePt andalso tolerancePt > 0.0 then tolerancePt else 0.5
      val tolSq = tol * tol
      val depthCap = Int.max (0, Int.min (10, maxDepth))
    in
      if n < 2 then []
      else
        let
          fun flushCur (cur : G2.point list, runs : G2.point vector list) =
            if List.length cur >= 2 then Vector.fromList (List.rev cur) :: runs
            else runs
          fun step (i, prevGeoOpt, curPts, runs) =
            if i >= n then List.rev (flushCur (curPts, runs))
            else
              let
                val g = Vector.sub (pts, i)
              in
                case project g of
                  NONE => step (i + 1, NONE, [], flushCur (curPts, runs))
                | SOME pg =>
                    (case prevGeoOpt of
                       NONE => step (i + 1, SOME (g, pg), [pg], runs)
                     | SOME (a, pa) =>
                         let
                           val cur' = resampleSeg (mode, project, tolSq, depthCap, a, pa, g, pg, 0, curPts)
                         in
                           step (i + 1, SOME (g, pg), cur', runs)
                         end)
              end
        in
          step (0, NONE, [], [])
        end
    end

  fun resampleLine cfg pts =
    resampleLineWithMode GeographicMidpoint cfg pts

  fun resampleRingWithMode (mode : resample_mode)
                           {project : real * real -> G2.point option,
                            tolerancePt : real,
                            maxDepth : int}
                           (ring : (real * real) vector) : G2.point vector option =
    let
      val n = Vector.length ring
      val tol = if Real.isFinite tolerancePt andalso tolerancePt > 0.0 then tolerancePt else 0.5
      val tolSq = tol * tol
      val depthCap = Int.max (0, Int.min (10, maxDepth))
    in
      if n < 3 then NONE
      else
        let
          (* Check whether ring is already closed *)
          val (fLon, fLat) = Vector.sub (ring, 0)
          val (lLon, lLat) = Vector.sub (ring, n - 1)
          val isClosed = Real.abs (fLon - lLon) < 1.0e~12 andalso Real.abs (fLat - lLat) < 1.0e~12
          val openCount = if isClosed then n - 1 else n
        in
          if openCount < 3 then NONE
          else
            let
              fun projVert i =
                let val g = Vector.sub (ring, i)
                in Option.map (fn p => (g, p)) (project g) end
              fun collectAll (i, acc) =
                if i >= openCount then SOME (List.rev acc)
                else
                  case projVert i of
                    NONE => NONE
                  | SOME gp => collectAll (i + 1, gp :: acc)
            in
              case collectAll (0, []) of
                NONE => NONE
              | SOME [] => NONE
              | SOME (first :: rest) =>
                  let
                    fun walk (prevGeo, prevScr, [], acc) =
                          let
                            val (g0, p0) = first
                            val accEnd = resampleSeg (mode, project, tolSq, depthCap, prevGeo, prevScr, g0, p0, 0, acc)
                          in
                            SOME (Vector.fromList (List.rev accEnd))
                          end
                      | walk (prevGeo, prevScr, (g, p) :: tl, acc) =
                          let
                            val acc' = resampleSeg (mode, project, tolSq, depthCap, prevGeo, prevScr, g, p, 0, acc)
                          in
                            walk (g, p, tl, acc')
                          end
                    val (g0, p0) = first
                  in
                    walk (g0, p0, rest, [p0])
                  end
            end
        end
    end

  fun resampleRing cfg ring =
    resampleRingWithMode GeographicMidpoint cfg ring

  (* ---- Spherical S^2 small-circle clipping ---- *)

  fun makeBasis (axis : S2.s2_point) : S2.s2_point * S2.s2_point =
    let
      val refV =
        if Real.abs (#z axis) < 0.9 then {x = 0.0, y = 0.0, z = 1.0}
        else {x = 1.0, y = 0.0, z = 0.0}
      val u = S2.normalize (S2.cross (refV, axis))
      val v = S2.normalize (S2.cross (axis, u))
    in
      (u, v)
    end

  fun capAzimuth (axis : S2.s2_point, u : S2.s2_point, v : S2.s2_point, p : S2.s2_point) : real =
    let
      val _ = axis
    in
      Math.atan2 (S2.dot (p, v), S2.dot (p, u))
    end

  fun capBoundaryPoint (axis : S2.s2_point, u : S2.s2_point, v : S2.s2_point,
                        cosR : real, sinR : real, theta : real) : S2.s2_point =
    let
      val ct = Math.cos theta
      val st = Math.sin theta
    in
      S2.normalize {
        x = cosR * #x axis + sinR * (ct * #x u + st * #x v),
        y = cosR * #y axis + sinR * (ct * #y u + st * #y v),
        z = cosR * #z axis + sinR * (ct * #z u + st * #z v)
      }
    end

  fun sampleCapArc (axis, u, v, cosR, sinR, thetaStart, thetaEnd, acc) : S2.s2_point list =
    let
      val delta = wrapTwoPi (thetaEnd - thetaStart)
      val stepRad = 3.0 * degToRad
      val nSteps = Int.max (1, Real.ceil (delta / stepRad))
      fun addStep (k, curAcc) =
        if k >= nSteps then curAcc
        else
          let
            val t = thetaStart + delta * (Real.fromInt k / Real.fromInt nSteps)
            val pt = capBoundaryPoint (axis, u, v, cosR, sinR, t)
          in
            addStep (k + 1, pt :: curAcc)
          end
    in
      addStep (1, acc)
    end

  (* Returns sorted intersection points along geodesic edge a -> b with circle dot(p, axis) = cosR *)
  fun segCapCrossings (axis : S2.s2_point, cosR : real, a : S2.s2_point, b : S2.s2_point) : S2.s2_point list =
    let
      val thetaAB = S2.angleRad (a, b)
    in
      if thetaAB < 1.0e~12 then []
      else
        let
          val dab = S2.dot (a, b)
          val wRaw = {
            x = #x b - dab * #x a,
            y = #y b - dab * #y a,
            z = #z b - dab * #z a
          }
          val wn2 = #x wRaw * #x wRaw + #y wRaw * #y wRaw + #z wRaw * #z wRaw
        in
          if wn2 < 1.0e~24 then []
          else
            let
              val w = S2.normalize wRaw
              val bigA = S2.dot (a, axis)
              val bigB = S2.dot (w, axis)
              val r = Math.sqrt (bigA * bigA + bigB * bigB)
            in
              if r <= 1.0e~12 orelse Real.abs (cosR / r) >= 1.0 - 1.0e~13 then []
              else
                let
                  val phi = Math.atan2 (bigB, bigA)
                  val delta = Math.acos (clamp (~1.0, 1.0, cosR / r))
                  val t1 = wrapTwoPi (phi - delta)
                  val t2 = wrapTwoPi (phi + delta)
                  val epsT = 1.0e~10
                  val valid1 = if t1 > epsT andalso t1 < thetaAB - epsT then [t1] else []
                  val valid2 = if t2 > epsT andalso t2 < thetaAB - epsT andalso Real.abs (t2 - t1) > epsT then [t2] else []
                  val ts =
                    case (valid1, valid2) of
                      ([x], [y]) => if x <= y then [x, y] else [y, x]
                    | (xs, ys) => xs @ ys
                in
                  List.map (fn t =>
                    let
                      val ct = Math.cos t
                      val st = Math.sin t
                    in
                      S2.normalize {
                        x = ct * #x a + st * #x w,
                        y = ct * #y a + st * #y w,
                        z = ct * #z a + st * #z w
                      }
                    end) ts
                end
            end
        end
    end

  fun isInsideCap (axis : S2.s2_point, cosR : real, p : S2.s2_point) : bool =
    let
      val d = S2.dot (p, axis)
    in
      if Real.abs (d - cosR) <= 1.0e~11 then true
      else d > cosR
    end

  fun clipS2LineToCap (axis : S2.s2_point, cosR : real) (pts : S2.s2_point vector) : S2.s2_point vector list =
    let
      val n = Vector.length pts
    in
      if n < 2 then []
      else
        let
          fun flush (cur, runs) =
            if List.length cur >= 2 then Vector.fromList (List.rev cur) :: runs
            else runs
          fun addSeg (a, b, cur, runs) =
            let
              val cuts = segCapCrossings (axis, cosR, a, b)
              val chain = [a] @ cuts @ [b]
              fun walk ([], c, r) = (c, r)
                | walk ([_], c, r) = (c, r)
                | walk (p1 :: (rest as (p2 :: _)), c, r) =
                    let
                      val mid =
                        if S2.dot (p1, p2) < ~0.999999 then p1
                        else S2.interpolate 0.5 (p1, p2)
                    in
                      if isInsideCap (axis, cosR, mid) then
                        let val c' = if List.null c then [p2, p1] else p2 :: c
                        in walk (rest, c', r) end
                      else
                        walk (rest, [], flush (c, r))
                    end
            in
              walk (chain, cur, runs)
            end
          fun loop (i, cur, runs) =
            if i >= n - 1 then List.rev (flush (cur, runs))
            else
              let
                val (cur', runs') = addSeg (Vector.sub (pts, i), Vector.sub (pts, i + 1), cur, runs)
              in
                loop (i + 1, cur', runs')
              end
        in
          loop (0, [], [])
        end
    end

  (* Clip a collection of oriented S^2 loops (shells CCW, holes CW) against a cap.
     Uses D3-geo circle-rejoin stitching along the horizon circle. *)
  fun clipS2LoopsToCap (axis : S2.s2_point, radiusRad : real) (loops : S2.s2_point vector list) : S2.s2_point vector list =
    let
      val cosR = Math.cos radiusRad
      val sinR = Math.sin radiusRad
      val (u, v) = makeBasis axis

      (* Split each closed loop into open inside-arcs and whole inside-loops *)
      val wholeInside = ref ([] : S2.s2_point vector list)
      val openArcs = ref ([] : {entryPt : S2.s2_point, exitPt : S2.s2_point, pts : S2.s2_point list} list)
      val enclosingShells = ref 0
      val enclosingHoles = ref 0

      fun processLoop (vs : S2.s2_point vector) =
        let
          val n = Vector.length vs
        in
          if n < 3 then ()
          else
            let
              (* Build list of subdivided boundary points and mark crossings *)
              val segments = ref ([] : (S2.s2_point * S2.s2_point) list)
              fun buildSegs i =
                if i >= n then ()
                else
                  let
                    val a = Vector.sub (vs, i)
                    val b = Vector.sub (vs, (i + 1) mod n)
                    val cuts = segCapCrossings (axis, cosR, a, b)
                    val chain = [a] @ cuts @ [b]
                    fun addSub [_] = ()
                      | addSub [] = ()
                      | addSub (p1 :: (rest as (p2 :: _))) =
                          (segments := (p1, p2) :: !segments; addSub rest)
                  in
                    addSub chain;
                    buildSegs (i + 1)
                  end
              val () = buildSegs 0
              val segList = List.rev (!segments)
              val segStatuses = List.map (fn (p1, p2) =>
                let
                  val mid =
                    if S2.dot (p1, p2) < ~0.999999 then p1
                    else S2.interpolate 0.5 (p1, p2)
                in
                  (p1, p2, isInsideCap (axis, cosR, mid))
                end) segList
              val anyInside = List.exists (fn (_, _, ins) => ins) segStatuses
              val anyOutside = List.exists (fn (_, _, ins) => not ins) segStatuses
            in
              if not anyOutside then
                wholeInside := vs :: !wholeInside
              else if not anyInside then
                (* Check if this loop encloses the cap center `axis` *)
                (let
                   val lp = S2.loopFromPoints vs
                   val area = S2.loopAreaSteradians lp
                 in
                   if area <= 2.0 * pi then
                     if S2.loopContainsPoint (lp, axis) then enclosingShells := !enclosingShells + 1 else ()
                   else
                     let val invLp = S2.loopInvert lp in
                       if S2.loopContainsPoint (invLp, axis) then enclosingHoles := !enclosingHoles + 1 else ()
                     end
                 end
                 handle E.GisError _ => ())
              else
                (* Rotate segStatuses so it starts at an Outside -> Inside transition *)
                let
                  val vec = Vector.fromList segStatuses
                  val m = Vector.length vec
                  fun findStart i =
                    if i >= m then 0
                    else
                      let
                        val prev = if i = 0 then m - 1 else i - 1
                        val (_, _, insPrev) = Vector.sub (vec, prev)
                        val (_, _, insCur) = Vector.sub (vec, i)
                      in
                        if (not insPrev) andalso insCur then i else findStart (i + 1)
                      end
                  val startIdx = findStart 0
                  fun walk (k, curPtsOpt) =
                    if k >= m then
                      (case curPtsOpt of
                         SOME ptsRev =>
                           let
                             val pts = List.rev ptsRev
                             val entryPt = List.hd pts
                             val exitPt = List.last pts
                           in
                             openArcs := {entryPt = entryPt, exitPt = exitPt, pts = pts} :: !openArcs
                           end
                       | NONE => ())
                    else
                      let
                        val idx = (startIdx + k) mod m
                        val (p1, p2, ins) = Vector.sub (vec, idx)
                      in
                        if ins then
                          let
                            val cur' =
                              case curPtsOpt of
                                NONE => SOME [p2, p1]
                              | SOME acc => SOME (p2 :: acc)
                          in
                            walk (k + 1, cur')
                          end
                        else
                          let
                            val () =
                              case curPtsOpt of
                                SOME ptsRev =>
                                  let
                                    val pts = List.rev ptsRev
                                    val entryPt = List.hd pts
                                    val exitPt = List.last pts
                                  in
                                    openArcs := {entryPt = entryPt, exitPt = exitPt, pts = pts} :: !openArcs
                                  end
                              | NONE => ()
                          in
                            walk (k + 1, NONE)
                          end
                      end
                in
                  walk (0, NONE)
                end
            end
        end

      val () = List.app processLoop loops
      val arcs = Vector.fromList (List.rev (!openArcs))
      val numArcs = Vector.length arcs
    in
      if numArcs = 0 then
        if !enclosingShells > !enclosingHoles then
          let
            val nCap = 72
            val capLoop = Vector.tabulate (nCap, fn i =>
              let val th = 2.0 * pi * Real.fromInt i / Real.fromInt nCap
              in capBoundaryPoint (axis, u, v, cosR, sinR, th) end)
          in
            capLoop :: List.rev (!wholeInside)
          end
        else List.rev (!wholeInside)
      else
        let
          (* Build circle events sorted by azimuth in [0, 2*pi) *)
          datatype ev_kind = EvEntry of int | EvExit of int
          val rawEvents = ref ([] : (real * int * ev_kind) list)
          val () =
            Vector.appi (fn (idx, a) =>
              let
                val thE = wrapTwoPi (capAzimuth (axis, u, v, #entryPt a))
                val thX = wrapTwoPi (capAzimuth (axis, u, v, #exitPt a))
              in
                rawEvents := (thE, idx, EvEntry idx) :: (thX, idx, EvExit idx) :: !rawEvents
              end) arcs
          fun cmpEv ((t1, _, k1), (t2, _, k2)) =
            if t1 < t2 then LESS
            else if t1 > t2 then GREATER
            else
              (case (k1, k2) of
                 (EvExit _, EvEntry _) => LESS
               | (EvEntry _, EvExit _) => GREATER
               | _ => EQUAL)
          val sorted = ListSort.sort cmpEv (!rawEvents)
          val evVec = Vector.fromList sorted
          val nEv = Vector.length evVec

          (* For each arc idx, record position of its EvExit in evVec *)
          val exitPos = Array.array (numArcs, 0)
          val () =
            Vector.appi (fn (pos, (_, _, k)) =>
              case k of EvExit idx => Array.update (exitPos, idx, pos) | _ => ()) evVec

          val visited = Array.array (numArcs, false)
          val stitched = ref ([] : S2.s2_point vector list)

          fun nextEntryAfter (evIdx : int) : (int * real) option =
            let
              fun scan step =
                if step > nEv then NONE
                else
                  let
                    val p = (evIdx + step) mod nEv
                    val (th, _, kind) = Vector.sub (evVec, p)
                  in
                    case kind of
                      EvEntry arcIdx => SOME (arcIdx, th)
                    | EvExit _ => scan (step + 1)
                  end
            in
              scan 1
            end

          fun traceFrom (startArc : int) =
            let
              fun walk (curArc : int, acc : S2.s2_point list, steps : int) =
                if steps > numArcs + 2 then List.rev acc
                else
                  let
                    val () = Array.update (visited, curArc, true)
                    val a = Vector.sub (arcs, curArc)
                    val acc1 = List.foldl (fn (p, xs) => p :: xs) acc (#pts a)
                    val exPos = Array.sub (exitPos, curArc)
                    val (thExit, _, _) = Vector.sub (evVec, exPos)
                  in
                    case nextEntryAfter exPos of
                      NONE => List.rev acc1
                    | SOME (nextArc, thEntry) =>
                        let
                          val acc2 = sampleCapArc (axis, u, v, cosR, sinR, thExit, thEntry, acc1)
                        in
                          if nextArc = startArc then List.rev acc2
                          else if Array.sub (visited, nextArc) then List.rev acc2
                          else walk (nextArc, acc2, steps + 1)
                        end
                  end
              val pts = walk (startArc, [], 0)
            in
              if List.length pts >= 3 then stitched := Vector.fromList pts :: !stitched
              else ()
            end

          fun runAll i =
            if i >= numArcs then ()
            else (if not (Array.sub (visited, i)) then traceFrom i else (); runAll (i + 1))
          val () = runAll 0
        in
          List.rev (!stitched) @ List.rev (!wholeInside)
        end
    end

  fun s2LoopsToPolyRecord (loops : S2.s2_point vector list)
      : {exterior : G.coord vector, holes : G.coord vector vector} list =
    let
      fun closeGeoLoop (vs : S2.s2_point vector) : G.coord vector =
        let
          val n = Vector.length vs
        in
          Vector.tabulate (n + 1, fn i =>
            let val (lon, lat) = S2.toLonLatDeg (Vector.sub (vs, if i = n then 0 else i))
            in G.xy (lon, lat) end)
        end
      val rings = List.map closeGeoLoop loops
    in
      List.map (fn ext => {exterior = ext, holes = Vector.fromList []}) rings
    end

  fun ringToOpenS2 (ring : G.coord vector) : S2.s2_point vector =
    let
      val n = Vector.length ring
    in
      if n < 3 then Vector.fromList []
      else
        let
          val c0 = Vector.sub (ring, 0)
          val cLast = Vector.sub (ring, n - 1)
          val closed = Real.abs (#x c0 - #x cLast) < 1.0e~12 andalso Real.abs (#y c0 - #y cLast) < 1.0e~12
          val m = if closed then n - 1 else n
          fun dedup (i, prevOpt, acc) =
            if i >= m then List.rev acc
            else
              let
                val c = Vector.sub (ring, i)
              in
                if not (G.isFiniteCoord c) then dedup (i + 1, prevOpt, acc)
                else
                  let
                    val p = S2.fromLonLatDeg (#x c, clamp (~90.0, 90.0, #y c))
                  in
                    case prevOpt of
                      NONE => dedup (i + 1, SOME p, [p])
                    | SOME q =>
                        if S2.angleRad (p, q) < 1.0e~11 then dedup (i + 1, prevOpt, acc)
                        else dedup (i + 1, SOME p, p :: acc)
                  end
              end
          val pts = dedup (0, NONE, [])
        in
          if List.length pts < 3 then Vector.fromList []
          else
            let
              val hdP = List.hd pts
              val tlP = List.last pts
              val cleanPts =
                if S2.angleRad (hdP, tlP) < 1.0e~11 then List.take (pts, List.length pts - 1)
                else pts
            in
              if List.length cleanPts < 3 then Vector.fromList []
              else Vector.fromList cleanPts
            end
        end
    end

  fun clipSmallCircle (cfg as {lon0Deg, lat0Deg, radiusDeg}) (g : G.t) : G.t =
    let
      val _ =
        if not (Real.isFinite lon0Deg andalso Real.isFinite lat0Deg andalso Real.isFinite radiusDeg)
           orelse Real.abs lat0Deg > 90.0 orelse radiusDeg <= 0.0
        then E.fail (E.InvalidGeometry, "GisVizClip.clipSmallCircle: invalid cap specification")
        else ()
      val axis = S2.fromLonLatDeg (lon0Deg, lat0Deg)
      val rRad = clamp (0.01, 179.9, radiusDeg) * degToRad
      val cosR = Math.cos rRad

      fun clipPts (cs : G.coord vector) : G.coord vector =
        let
          val kept = Vector.foldr (fn (c, acc) =>
            if G.isFiniteCoord c then
              let val p = S2.fromLonLatDeg (#x c, clamp (~90.0, 90.0, #y c))
              in if isInsideCap (axis, cosR, p) then c :: acc else acc end
            else acc) [] cs
        in
          Vector.fromList kept
        end

      fun clipLine (cs : G.coord vector) : G.coord vector list =
        let
          val n = Vector.length cs
          fun flushRun (curRev, acc) =
            if List.length curRev < 2 then acc
            else
              let
                val s2Pts = Vector.fromList (List.rev curRev)
                val runs = clipS2LineToCap (axis, cosR) s2Pts
                val geoRuns = List.map (Vector.map (fn p =>
                  let val (lon, lat) = S2.toLonLatDeg p in G.xy (lon, lat) end)) runs
              in
                List.revAppend (geoRuns, acc)
              end
          fun splitFinite (i, curRev, acc) =
            if i >= n then List.rev (flushRun (curRev, acc))
            else
              let val c = Vector.sub (cs, i)
              in
                if G.isFiniteCoord c then
                  splitFinite (i + 1, S2.fromLonLatDeg (#x c, clamp (~90.0, 90.0, #y c)) :: curRev, acc)
                else
                  splitFinite (i + 1, [], flushRun (curRev, acc))
              end
        in
          splitFinite (0, [], [])
        end

      fun clipPoly {exterior, holes} : {exterior : G.coord vector, holes : G.coord vector vector} list =
        let
          val extS2 = ringToOpenS2 exterior
        in
          if Vector.length extS2 < 3 then []
          else
            let
              (* Ensure shell is CCW on S^2 (< 2*pi) and holes are CW (> 2*pi) *)
              fun orientShell vs =
                let
                  val lp = S2.loopFromPoints vs
                in
                  if S2.loopAreaSteradians lp > 2.0 * pi then S2.loopVertices (S2.loopInvert lp)
                  else vs
                end
                handle E.GisError _ => vs
              fun orientHole vs =
                let
                  val lp = S2.loopFromPoints vs
                in
                  if S2.loopAreaSteradians lp < 2.0 * pi then S2.loopVertices (S2.loopInvert lp)
                  else vs
                end
                handle E.GisError _ => vs
              val extLoop = orientShell extS2
              val holeLoops = Vector.foldr (fn (h, acc) =>
                let val hs = ringToOpenS2 h
                in if Vector.length hs >= 3 then orientHole hs :: acc else acc end) [] holes
              val clippedLoops = clipS2LoopsToCap (axis, rRad) (extLoop :: holeLoops)
            in
              s2LoopsToPolyRecord clippedLoops
            end
        end

      fun clipGm (depth : int, gm : G.geom) : G.geom =
        if depth > maxGeomDepth then G.Point NONE
        else
          case gm of
            G.Point NONE => G.Point NONE
          | G.Point (SOME c) =>
              if not (G.isFiniteCoord c) then G.Point NONE
              else
                let
                  val p = S2.fromLonLatDeg (#x c, clamp (~90.0, 90.0, #y c))
                in
                  if isInsideCap (axis, cosR, p) then G.Point (SOME c) else G.Point NONE
                end
          | G.LineString cs =>
              (case clipLine cs of
                 [] => G.LineString (Vector.fromList [])
               | [single] => G.LineString single
               | many => G.MultiLineString (Vector.fromList many))
          | G.Polygon NONE => G.Polygon NONE
          | G.Polygon (SOME p) =>
              (case clipPoly p of
                 [] => G.Polygon NONE
               | [single] => G.Polygon (SOME single)
               | many => G.MultiPolygon (Vector.fromList many))
          | G.MultiPoint cs => G.MultiPoint (clipPts cs)
          | G.MultiLineString ls =>
              let val all = Vector.foldr (fn (l, acc) => clipLine l @ acc) [] ls
              in G.MultiLineString (Vector.fromList all) end
          | G.MultiPolygon ps =>
              let val all = Vector.foldr (fn (p, acc) => clipPoly p @ acc) [] ps
              in G.MultiPolygon (Vector.fromList all) end
          | G.GeometryCollection gs =>
              G.GeometryCollection (Vector.map (fn sub => clipGm (depth + 1, sub)) gs)
    in
      let val _ = cfg in
        G.make (#srid g) G.XY (clipGm (0, #geom g))
      end
    end

  fun clipSphereToCap (cfg as {lon0Deg, lat0Deg, radiusDeg}) (poly : S2.s2_polygon) : G.t =
    let
      val _ =
        if not (Real.isFinite lon0Deg andalso Real.isFinite lat0Deg andalso Real.isFinite radiusDeg)
           orelse Real.abs lat0Deg > 90.0 orelse radiusDeg <= 0.0
        then E.fail (E.InvalidGeometry, "GisVizClip.clipSphereToCap: invalid cap specification")
        else ()
      val axis = S2.fromLonLatDeg (lon0Deg, lat0Deg)
      val rRad = clamp (0.01, 179.9, radiusDeg) * degToRad
      val s2Loops = Vector.foldr (fn (lp, acc) => S2.loopVertices lp :: acc) [] (S2.loops poly)
      val clipped = clipS2LoopsToCap (axis, rRad) s2Loops
      val polys = s2LoopsToPolyRecord clipped
    in
      case polys of
        [] => G.make (SOME 4326) G.XY (G.Polygon NONE)
      | [p] => G.make (SOME 4326) G.XY (G.Polygon (SOME p))
      | ps => G.make (SOME 4326) G.XY (G.MultiPolygon (Vector.fromList ps))
    end

  (* ---- Spherical S^2 & planar antimeridian clipping ---- *)

  fun rotZ (lonDeg : real) (p : S2.s2_point) : S2.s2_point =
    let
      val th = lonDeg * degToRad
      val c = Math.cos th
      val s = Math.sin th
    in
      {
        x = c * #x p - s * #y p,
        y = s * #x p + c * #y p,
        z = #z p
      }
    end

  (* Intersect great circle (a, b) with rotated antimeridian plane y = 0, x < 0 *)
  fun antimeridianCrossLat (a : S2.s2_point, b : S2.s2_point) : real =
    let
      val n = S2.cross (a, b)
    in
      if Real.abs (#z n) < 1.0e~14 then
        let
          val (_, lat1) = S2.toLonLatDeg a
          val (_, lat2) = S2.toLonLatDeg b
        in
          0.5 * (lat1 + lat2)
        end
      else
        let
          val p = S2.normalize {x = ~1.0, y = 0.0, z = #x n / #z n}
          val (_, lat) = S2.toLonLatDeg p
        in
          lat
        end
    end

  fun shiftCoordLon (deltaLonDeg : real) (c : G.coord) : G.coord =
    {
      x = wrapLonDeg (#x c + deltaLonDeg),
      y = #y c,
      z = #z c,
      m = #m c
    }

  (* Nudge +/- 180 boundary coordinates inward by seamEps so Proj.wrapLonRad keeps left/right distinct *)
  fun nudgeSeam (c : G.coord) : G.coord =
    let
      val x = #x c
      val x' =
        if x >= 180.0 - seamEps then 180.0 - seamEps
        else if x <= ~180.0 + seamEps then ~180.0 + seamEps
        else x
    in
      {x = x', y = #y c, z = #z c, m = #m c}
    end

  fun clipAntimeridianLineShifted (lon0Deg : real) (cs : G.coord vector) : G.coord vector list =
    let
      val n = Vector.length cs
    in
      if n < 2 then []
      else
        let
          fun cutRun (runVec : G.coord vector) : G.coord vector list =
            let
              val shifted = Vector.map (shiftCoordLon (~lon0Deg)) runVec
              val cut = GO.cutAntimeridian (G.lineString shifted)
              fun extractLines (G.LineString l) = [l]
                | extractLines (G.MultiLineString ls) = Vector.foldr (op ::) [] ls
                | extractLines _ = []
              val rawLines = extractLines (#geom cut)
            in
              List.map (Vector.map nudgeSeam) rawLines
            end
            handle E.GisError _ => []
          fun flushRun (curRev, acc) =
            if List.length curRev < 2 then acc
            else List.revAppend (cutRun (Vector.fromList (List.rev curRev)), acc)
          fun splitFinite (i, curRev, acc) =
            if i >= n then List.rev (flushRun (curRev, acc))
            else
              let val c = Vector.sub (cs, i)
              in
                if G.isFiniteCoord c then splitFinite (i + 1, c :: curRev, acc)
                else splitFinite (i + 1, [], flushRun (curRev, acc))
              end
        in
          splitFinite (0, [], [])
        end
    end

  fun clipAntimeridianLine (lon0Deg : real) (cs : G.coord vector) : G.coord vector list =
    List.map (Vector.map (shiftCoordLon lon0Deg)) (clipAntimeridianLineShifted lon0Deg cs)

  (* Detect planar polar rings (e.g. Natural Earth Antarctica with artificial +/-180,-85 skirt) *)
  fun isPlanarPolarRing (ring : G.coord vector) : bool =
    let
      val n = Vector.length ring
    in
      if n < 4 orelse not (Vector.all G.isFiniteCoord ring) then false
      else
        let
          fun scan (i, minX, maxX, minY, maxY, hasPoleJump) =
            if i >= n then (maxX - minX >= 350.0 andalso (maxY < ~45.0 orelse minY > 45.0)) orelse hasPoleJump
            else
              let
                val c = Vector.sub (ring, i)
                val x = #x c
                val y = #y c
                val j = (i + 1) mod n
                val c2 = Vector.sub (ring, j)
                val jump =
                  Real.abs (#x c2 - x) > 300.0
                  andalso Real.abs y >= 70.0 andalso Real.abs (#y c2) >= 70.0
                  andalso y * #y c2 > 0.0
              in
                scan (i + 1, Real.min (minX, x), Real.max (maxX, x),
                      Real.min (minY, y), Real.max (maxY, y), hasPoleJump orelse jump)
              end
        in
          scan (0, Real.posInf, Real.negInf, Real.posInf, Real.negInf, false)
        end
    end

  fun polarRingToS2Poly (ring : G.coord vector) : S2.s2_polygon option =
    let
      val n = Vector.length ring
      val allCoords = List.filter G.isFiniteCoord (List.tabulate (n, fn i => Vector.sub (ring, i)))
      val nonSkirt = List.filter (fn c => Real.abs (#y c) < 84.5) allCoords
      val chosen = if List.length nonSkirt >= 3 then nonSkirt else allCoords
      val s2Pts = List.map (fn c => S2.fromLonLatDeg (#x c, clamp (~90.0, 90.0, #y c))) chosen
      fun clean ([], _, acc) = List.rev acc
        | clean (p :: rest, NONE, acc) = clean (rest, SOME p, p :: acc)
        | clean (p :: rest, SOME q, acc) =
            if S2.angleRad (p, q) < 1.0e~10 then clean (rest, SOME q, acc)
            else clean (rest, SOME p, p :: acc)
      val pts0 = clean (s2Pts, NONE, [])
      val pts1 =
        case pts0 of
          p0 :: _ :: _ =>
            if S2.angleRad (p0, List.last pts0) < 1.0e~10 then List.take (pts0, List.length pts0 - 1)
            else pts0
        | _ => pts0
    in
      if List.length pts1 < 3 then NONE
      else
        let
          val lp = S2.loopNormalize (S2.loopFromPoints (Vector.fromList pts1))
        in
          SOME (S2.fromLoops (Vector.fromList [lp]))
        end
        handle E.GisError _ => NONE
    end

  (* Clip an S^2 polygon against rotated antimeridian, returning shifted dlon in [-180+eps, 180-eps] *)
  fun clipSphereToAntimeridianShifted (lon0Deg : real) (poly : S2.s2_polygon) : G.t =
    let
      val _ =
        if Real.isFinite lon0Deg then ()
        else E.fail (E.InvalidGeometry, "GisVizClip.clipSphereToAntimeridian: non-finite lon0Deg")
      val loops = S2.loops poly
      fun handleLoop (lp : S2.s2_loop) : {exterior : G.coord vector, holes : G.coord vector vector} list =
        let
          val vs = S2.loopVertices lp
          val n = Vector.length vs
        in
          if n < 3 then []
          else
            let
              val rotPts = Vector.map (rotZ (~lon0Deg)) vs
              val lonLats = Vector.map S2.toLonLatDeg rotPts
              (* Count antimeridian crossings *)
              fun countCrossings (i, acc) =
                if i >= n then List.rev acc
                else
                  let
                    val j = (i + 1) mod n
                    val (lon1, _) = Vector.sub (lonLats, i)
                    val (lon2, _) = Vector.sub (lonLats, j)
                  in
                    if Real.abs (lon2 - lon1) > 180.0 then countCrossings (i + 1, i :: acc)
                    else countCrossings (i + 1, acc)
                  end
              val crossings = countCrossings (0, [])
            in
              if List.length crossings mod 2 = 1 then
                (* Polar loop! Cut at first crossing and stitch across the pole *)
                let
                  val cIdx = List.hd crossings
                  val nextIdx = (cIdx + 1) mod n
                  val pA = Vector.sub (rotPts, cIdx)
                  val pB = Vector.sub (rotPts, nextIdx)
                  val (lonA, _) = Vector.sub (lonLats, cIdx)
                  val (lonB, _) = Vector.sub (lonLats, nextIdx)
                  val latCross = antimeridianCrossLat (pA, pB)
                  val avgLat =
                    let val s = Vector.foldl (fn ((_, la), acc) => acc + la) 0.0 lonLats
                    in s / Real.fromInt n end
                  val poleLat = if avgLat < 0.0 then ~89.9 else 89.9
                  val (exitLon, enterLon) =
                    if lonA >= 0.0 andalso lonB < 0.0 then (180.0 - seamEps, ~180.0 + seamEps)
                    else (~180.0 + seamEps, 180.0 - seamEps)
                  val ordered = List.tabulate (n, fn k =>
                    let
                      val idx = (nextIdx + k) mod n
                      val (lo, la) = Vector.sub (lonLats, idx)
                    in
                      (wrapLonDeg lo, la)
                    end)
                  val poleSteps = 24
                  val poleBridge = List.tabulate (poleSteps + 1, fn k =>
                    let val frac = Real.fromInt k / Real.fromInt poleSteps
                    in (exitLon + frac * (enterLon - exitLon), poleLat) end)
                  val ringPts =
                    [(exitLon, latCross)] @ poleBridge @ [(enterLon, latCross)]
                    @ ordered @ [(exitLon, latCross)]
                  val coords = Vector.fromList (List.map (fn (lo, la) => nudgeSeam (G.xy (lo, la))) ringPts)
                in
                  [{exterior = coords, holes = Vector.fromList []}]
                end
              else
                (* Non-polar loop: unwrap & cut via GeoOverlay *)
                let
                  val closed = Vector.tabulate (n + 1, fn i =>
                    let val (lo, la) = Vector.sub (lonLats, if i = n then 0 else i)
                    in G.xy (lo, la) end)
                  val cut = GO.cutAntimeridian (G.polygon {exterior = closed, holes = Vector.fromList []})
                  fun xfPoly {exterior, holes} = {
                    exterior = Vector.map nudgeSeam exterior,
                    holes = Vector.map (Vector.map nudgeSeam) holes
                  }
                in
                  case #geom cut of
                    G.Polygon (SOME p) => [xfPoly p]
                  | G.MultiPolygon ps => Vector.foldr (fn (p, acc) => xfPoly p :: acc) [] ps
                  | _ => []
                end
            end
        end
      val allPolys = Vector.foldr (fn (lp, acc) => handleLoop lp @ acc) [] loops
    in
      case allPolys of
        [] => G.make (SOME 4326) G.XY (G.Polygon NONE)
      | [p] => G.make (SOME 4326) G.XY (G.Polygon (SOME p))
      | ps => G.make (SOME 4326) G.XY (G.MultiPolygon (Vector.fromList ps))
    end

  fun clipSphereToAntimeridian (lon0Deg : real) (poly : S2.s2_polygon) : G.t =
    G.transformCoords (shiftCoordLon lon0Deg) (clipSphereToAntimeridianShifted lon0Deg poly)

  fun clipAntimeridianShifted (lon0Deg : real) (g : G.t) : G.t =
    let
      val _ =
        if Real.isFinite lon0Deg then ()
        else E.fail (E.InvalidGeometry, "GisVizClip.clipAntimeridian: non-finite lon0Deg")

      fun clipGeom (depth : int, gm : G.geom) : G.geom =
        if depth > maxGeomDepth then G.Point NONE
        else
          case gm of
            G.Point NONE => G.Point NONE
          | G.Point (SOME c) =>
              if not (G.isFiniteCoord c) then G.Point NONE
              else G.Point (SOME (nudgeSeam (shiftCoordLon (~lon0Deg) c)))
          | G.LineString cs =>
              (case clipAntimeridianLineShifted lon0Deg cs of
                 [] => G.LineString (Vector.fromList [])
               | [l] => G.LineString l
               | ls => G.MultiLineString (Vector.fromList ls))
          | G.Polygon NONE => G.Polygon NONE
          | G.Polygon (SOME {exterior, holes}) =>
              if not (Vector.all G.isFiniteCoord exterior) then G.Polygon NONE
              else if isPlanarPolarRing exterior then
                (case polarRingToS2Poly exterior of
                   SOME s2p => #geom (clipSphereToAntimeridianShifted lon0Deg s2p)
                 | NONE => G.Polygon NONE)
              else
                let
                  val shExt = Vector.map (shiftCoordLon (~lon0Deg)) exterior
                  val validHoles =
                    Vector.fromList (Vector.foldr (fn (h, acc) =>
                      if Vector.length h >= 3 andalso Vector.all G.isFiniteCoord h then
                        Vector.map (shiftCoordLon (~lon0Deg)) h :: acc
                      else acc) [] holes)
                  val cutOpt =
                    SOME (GO.cutAntimeridian (G.polygon {exterior = shExt, holes = validHoles}))
                    handle E.GisError _ => NONE
                in
                  case cutOpt of
                    NONE => G.Polygon NONE
                  | SOME cut =>
                      (case #geom cut of
                         G.Polygon NONE => G.Polygon NONE
                       | G.Polygon (SOME p) =>
                           G.Polygon (SOME {
                             exterior = Vector.map nudgeSeam (#exterior p),
                             holes = Vector.map (Vector.map nudgeSeam) (#holes p)
                           })
                       | G.MultiPolygon ps =>
                           G.MultiPolygon (Vector.map (fn p => {
                             exterior = Vector.map nudgeSeam (#exterior p),
                             holes = Vector.map (Vector.map nudgeSeam) (#holes p)
                           }) ps)
                       | _ => G.Polygon NONE)
                end
          | G.MultiPoint cs =>
              let
                val kept = Vector.foldr (fn (c, acc) =>
                  if G.isFiniteCoord c then nudgeSeam (shiftCoordLon (~lon0Deg) c) :: acc
                  else acc) [] cs
              in
                G.MultiPoint (Vector.fromList kept)
              end
          | G.MultiLineString ls =>
              let val all = Vector.foldr (fn (l, acc) => clipAntimeridianLineShifted lon0Deg l @ acc) [] ls
              in G.MultiLineString (Vector.fromList all) end
          | G.MultiPolygon ps =>
              let
                val all = Vector.foldr (fn (p, acc) =>
                  case clipGeom (depth + 1, G.Polygon (SOME p)) of
                    G.Polygon (SOME q) => q :: acc
                  | G.MultiPolygon qs => Vector.foldr (op ::) acc qs
                  | _ => acc) [] ps
              in
                G.MultiPolygon (Vector.fromList all)
              end
          | G.GeometryCollection gs =>
              G.GeometryCollection (Vector.map (fn sub => clipGeom (depth + 1, sub)) gs)
    in
      G.make (#srid g) (#dim g) (clipGeom (0, #geom g))
    end

  fun clipAntimeridian (lon0Deg : real) (g : G.t) : G.t =
    G.transformCoords (shiftCoordLon lon0Deg) (clipAntimeridianShifted lon0Deg g)

  (* ---- Combined clip + project + resample pipelines ---- *)

  fun projectGeom {crs : C.t,
                   toScreen : real * real -> G2.point,
                   tolerancePt : real,
                   maxDepth : int}
                  (g : G.t) : {
                    points : G2.point list,
                    lines : G2.point vector list,
                    polygons : {exterior : G2.point vector, holes : G2.point vector vector} list
                  } =
    let
      val rawProj = makeProjector crs
      val (clipped, mode, coordOffsetLon) =
        case clipKindForCrs crs of
          ClipNone => (g, GeographicMidpoint, 0.0)
        | ClipAntimeridian lon0 => (clipAntimeridianShifted lon0 g, GeographicMidpointLinear, lon0)
        | ClipSmallCircle cap => (clipSmallCircle cap g, GeographicMidpoint, 0.0)

      fun projScreen (lon, lat) =
        case rawProj (lon + coordOffsetLon, lat) of
          NONE => NONE
        | SOME (mx, my) =>
            let val sp = toScreen (mx, my)
            in if G2.isFinitePoint sp then SOME sp else NONE end

      val cfg = {project = projScreen, tolerancePt = tolerancePt, maxDepth = maxDepth}

      val ptsAcc = ref ([] : G2.point list)
      val linesAcc = ref ([] : G2.point vector list)
      val polysAcc = ref ([] : {exterior : G2.point vector, holes : G2.point vector vector} list)

      fun coordToPair (c : G.coord) = (#x c, #y c)

      fun collectGm (depth : int, gm : G.geom) =
        if depth > maxGeomDepth then ()
        else
          case gm of
            G.Point NONE => ()
          | G.Point (SOME c) =>
              (case projScreen (coordToPair c) of
                 SOME sp => ptsAcc := sp :: !ptsAcc
               | NONE => ())
          | G.MultiPoint cs =>
              Vector.app (fn c =>
                case projScreen (coordToPair c) of
                  SOME sp => ptsAcc := sp :: !ptsAcc
                | NONE => ()) cs
          | G.LineString cs =>
              let
                val pairs = Vector.map coordToPair cs
                val runs = resampleLineWithMode mode cfg pairs
              in
                linesAcc := List.rev runs @ !linesAcc
              end
          | G.MultiLineString ls =>
              Vector.app (fn cs =>
                let
                  val pairs = Vector.map coordToPair cs
                  val runs = resampleLineWithMode mode cfg pairs
                in
                  linesAcc := List.rev runs @ !linesAcc
                end) ls
          | G.Polygon NONE => ()
          | G.Polygon (SOME {exterior, holes}) =>
              (case resampleRingWithMode mode cfg (Vector.map coordToPair exterior) of
                 NONE => ()
               | SOME extS =>
                   let
                     val hsS = Vector.fromList (Vector.foldr (fn (h, acc) =>
                       case resampleRingWithMode mode cfg (Vector.map coordToPair h) of
                         NONE => acc
                       | SOME hr => hr :: acc) [] holes)
                   in
                     polysAcc := {exterior = extS, holes = hsS} :: !polysAcc
                   end)
          | G.MultiPolygon ps =>
              Vector.app (fn p => collectGm (depth + 1, G.Polygon (SOME p))) ps
          | G.GeometryCollection gs =>
              Vector.app (fn sub => collectGm (depth + 1, sub)) gs

      val () = collectGm (0, #geom clipped)
    in
      {
        points = List.rev (!ptsAcc),
        lines = List.rev (!linesAcc),
        polygons = List.rev (!polysAcc)
      }
    end

  fun projectSphere {crs : C.t,
                     toScreen : real * real -> G2.point,
                     tolerancePt : real,
                     maxDepth : int}
                    (poly : S2.s2_polygon)
      : {exterior : G2.point vector, holes : G2.point vector vector} list =
    let
      val rawProj = makeProjector crs
      val (clipped, mode, coordOffsetLon) =
        case clipKindForCrs crs of
          ClipSmallCircle cap => (clipSphereToCap cap poly, GeographicMidpoint, 0.0)
        | ClipAntimeridian lon0 => (clipSphereToAntimeridianShifted lon0 poly, GeographicMidpointLinear, lon0)
        | ClipNone => (S2.toGeoGeom poly, GeographicMidpoint, 0.0)

      fun projScreen (lon, lat) =
        case rawProj (lon + coordOffsetLon, lat) of
          NONE => NONE
        | SOME (mx, my) =>
            let val sp = toScreen (mx, my)
            in if G2.isFinitePoint sp then SOME sp else NONE end

      val cfg = {project = projScreen, tolerancePt = tolerancePt, maxDepth = maxDepth}
      fun coordToPair (c : G.coord) = (#x c, #y c)
      val polysAcc = ref ([] : {exterior : G2.point vector, holes : G2.point vector vector} list)
      fun collectGm (gm : G.geom) =
        case gm of
          G.Polygon (SOME {exterior, holes}) =>
            (case resampleRingWithMode mode cfg (Vector.map coordToPair exterior) of
               NONE => ()
             | SOME extS =>
                 let
                   val hsS = Vector.fromList (Vector.foldr (fn (h, acc) =>
                     case resampleRingWithMode mode cfg (Vector.map coordToPair h) of
                       NONE => acc
                     | SOME hr => hr :: acc) [] holes)
                 in
                   polysAcc := {exterior = extS, holes = hsS} :: !polysAcc
                 end)
        | G.MultiPolygon ps => Vector.app (fn p => collectGm (G.Polygon (SOME p))) ps
        | _ => ()
      val () = collectGm (#geom clipped)
    in
      List.rev (!polysAcc)
    end
end
