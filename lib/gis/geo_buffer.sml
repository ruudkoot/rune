(* Planar offset-curve buffering and erosion engine (docs/plans/lib/gis.md, M4).

   Implements: GEO_BUFFER *)
structure GeoBuffer :> GEO_BUFFER =
struct
  structure G = GeoGeom
  structure E = GisError
  structure L = GisLimits
  structure O = GeoOverlay

  datatype cap_style = CapRound | CapFlat | CapSquare
  datatype join_style = JoinRound | JoinMitre of real | JoinBevel

  type params = {
    quadrantSegments : int,
    cap : cap_style,
    join : join_style,
    singleSided : bool
  }

  val defaultParams : params = {
    quadrantSegments = 8,
    cap = CapRound,
    join = JoinRound,
    singleSided = false
  }

  fun samePt (a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

  fun validateParams (lim : L.limits, ps : params, dist : real) : unit =
    (L.validate lim;
     if not (Real.isFinite dist) then
       E.fail (E.InvalidGeometry, "buffer distance must be finite")
     else if #quadrantSegments ps <= 0 then
       E.fail (E.InvalidGeometry, "quadrantSegments must be positive")
     else
       case #join ps of
         JoinMitre m =>
           if not (Real.isFinite m) orelse m < 0.0 then
             E.fail (E.InvalidGeometry, "mitre limit must be non-negative and finite")
           else ()
       | _ => ();
     if #quadrantSegments ps > #maxBufferSegments lim div 4 then
       E.failDetail (E.LimitExceeded, "maxBufferSegments exceeded",
         IntInf.toString (IntInf.* (IntInf.fromInt (#quadrantSegments ps), IntInf.fromInt 4))
         ^ " > " ^ Int.toString (#maxBufferSegments lim))
     else ())

  fun polyFromOpenCCW (pts : Geom2d.point list) : G.t =
    case pts of
      p0 :: _ :: _ :: _ =>
        let
          val closed = Vector.fromList (List.map G.fromGeom2dPoint (pts @ [p0]))
        in
          G.polygon {exterior = closed, holes = Vector.fromList []}
        end
    | _ => G.empty G.XY (G.Polygon NONE)

  fun orientCCW (pts : Geom2d.point list) : Geom2d.point list =
    let
      val n = List.length pts
    in
      if n < 3 then pts
      else
        let
          val v = Vector.fromList pts
          val p0 = Vector.sub (v, 0)
          fun area2 i acc =
            if i >= n then acc
            else
              let
                val a = Vector.sub (v, i)
                val b = Vector.sub (v, (i + 1) mod n)
              in
                area2 (i + 1) (acc + ((#x a - #x p0) * (#y b - #y p0) - (#x b - #x p0) * (#y a - #y p0)))
              end
          val a2 = area2 0 0.0
        in
          if a2 < 0.0 then List.rev pts else pts
        end
    end

  fun makePointBuffer (lim : L.limits, ps : params, d : real, p : Geom2d.point) : G.t =
    if d <= 0.0 then G.empty G.XY (G.Polygon NONE)
    else
      case #cap ps of
        CapSquare =>
          polyFromOpenCCW [
            Geom2d.pt (#x p - d, #y p - d),
            Geom2d.pt (#x p + d, #y p - d),
            Geom2d.pt (#x p + d, #y p + d),
            Geom2d.pt (#x p - d, #y p + d)
          ]
      | _ =>
          let
            val nSeg = 4 * #quadrantSegments ps
            val _ =
              if nSeg > #maxBufferSegments lim then
                E.fail (E.LimitExceeded, "maxBufferSegments exceeded")
              else ()
            val pts = List.tabulate (nSeg, fn i =>
              let val ang = 2.0 * Math.pi * Real.fromInt i / Real.fromInt nSeg
              in Geom2d.pt (#x p + d * Math.cos ang, #y p + d * Math.sin ang) end)
          in
            polyFromOpenCCW pts
          end

  fun makeJoinSector (qSegs : int, join : join_style, d : real, v : Geom2d.point,
                      o1 : Geom2d.point, o2 : Geom2d.point) : Geom2d.point list =
    let
      val p1 = Geom2d.pt (#x v + d * #x o1, #y v + d * #y o1)
      val p2 = Geom2d.pt (#x v + d * #x o2, #y v + d * #y o2)
      val cross = #x o1 * #y o2 - #y o1 * #x o2
      val dot = #x o1 * #x o2 + #y o1 * #y o2
      val clampedDot = Real.max (~1.0, Real.min (1.0, dot))
      val ang = Math.acos clampedDot
    in
      if samePt (p1, p2) then []
      else if ang <= 1.0e~9 then orientCCW [v, p1, p2]
      else
        case join of
          JoinBevel => orientCCW [v, p1, p2]
        | JoinRound =>
            let
              val steps = Int.max (1, Real.ceil (ang / (0.5 * Math.pi) * Real.fromInt qSegs))
              val a0 = Math.atan2 (#y o1, #x o1)
              val sweep = if cross >= 0.0 then ang else ~ang
              val arcPts = List.tabulate (steps + 1, fn i =>
                if i = 0 then p1
                else if i = steps then p2
                else
                  let val a = a0 + sweep * (Real.fromInt i / Real.fromInt steps)
                  in Geom2d.pt (#x v + d * Math.cos a, #y v + d * Math.sin a) end)
            in
              orientCCW (v :: arcPts)
            end
        | JoinMitre limit =>
            let
              val cosHalfSq = Real.max (0.0, 0.5 * (1.0 + clampedDot))
              val cosHalf = Math.sqrt cosHalfSq
              val bx = #x o1 + #x o2
              val by = #y o1 + #y o2
              val bLen = Math.sqrt (bx * bx + by * by)
            in
              if bLen <= 1.0e~12 orelse cosHalf <= 1.0e~9 then
                orientCCW [v, p1, p2]
              else if 1.0 / cosHalf <= limit then
                let
                  val ux = bx / bLen val uy = by / bLen
                  val mDist = d / cosHalf
                  val mPt = Geom2d.pt (#x v + mDist * ux, #y v + mDist * uy)
                in
                  orientCCW [v, p1, mPt, p2]
                end
              else if limit > 1.0 then
                (* Limited mitre cut perpendicular to bisector at distance limit * d. *)
                let
                  val ux = bx / bLen val uy = by / bLen
                  val sinHalf = Math.sqrt (Real.max (0.0, 1.0 - cosHalfSq))
                  val cutDist = limit * d
                  val halfWidth =
                    if sinHalf <= 1.0e~9 then 0.0
                    else (d / cosHalf - cutDist) * (cosHalf / sinHalf)
                  val cx = #x v + cutDist * ux
                  val cy = #y v + cutDist * uy
                  val tx = ~uy val ty = ux
                  val q1 = Geom2d.pt (cx + halfWidth * tx, cy + halfWidth * ty)
                  val q2 = Geom2d.pt (cx - halfWidth * tx, cy - halfWidth * ty)
                  val (qa, qb) = if cross >= 0.0 then (q2, q1) else (q1, q2)
                in
                  orientCCW [v, p1, qa, qb, p2]
                end
              else orientCCW [v, p1, p2]
            end
    end

  fun makeHalfDisc (qSegs : int, d : real, v : Geom2d.point, dir : Geom2d.point) : Geom2d.point list =
    let
      val nSteps = Int.max (2, 2 * qSegs)
      val baseAng = Math.atan2 (#y dir, #x dir) - 0.5 * Math.pi
      val pStart = Geom2d.pt (#x v + d * #y dir, #y v - d * #x dir)
      val pEnd = Geom2d.pt (#x v - d * #y dir, #y v + d * #x dir)
      val pts = List.tabulate (nSteps + 1, fn i =>
        if i = 0 then pStart
        else if i = nSteps then pEnd
        else
          let val a = baseAng + Math.pi * (Real.fromInt i / Real.fromInt nSteps)
          in Geom2d.pt (#x v + d * Math.cos a, #y v + d * Math.sin a) end)
    in
      orientCCW (v :: pts)
    end

  fun cleanSeqEps (eps : real, pts : Geom2d.point vector) : Geom2d.point list =
    let
      val n = Vector.length pts
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let val p = Vector.sub (pts, i)
          in
            if not (Geom2d.isFinitePoint p) then go (i + 1, acc)
            else
              case acc of
                [] => go (i + 1, [p])
              | prev :: _ =>
                  if samePt (prev, p) orelse (eps > 0.0 andalso Geom2d.dist (prev, p) <= eps) then
                    go (i + 1, acc)
                  else go (i + 1, p :: acc)
          end
    in
      go (0, [])
    end

  fun bufferPolylinePieces (lim : L.limits, ps : params, d : real, isClosed : bool,
                            pts : Geom2d.point list) : G.t list =
    case pts of
      [] => []
    | [p] => if #singleSided ps then [] else [makePointBuffer (lim, ps, d, p)]
    | _ =>
        let
          val arr = Vector.fromList pts
          val n = Vector.length arr
          val nSegs = if isClosed then n else n - 1
          val qSegs = #quadrantSegments ps
          val estSegs =
            IntInf.* (IntInf.fromInt nSegs,
              IntInf.+ (IntInf.fromInt 4, IntInf.* (IntInf.fromInt 2, IntInf.fromInt qSegs)))
          val maxSegs = IntInf.fromInt (#maxBufferSegments lim)
          val _ =
            if IntInf.> (estSegs, maxSegs) then
              E.failDetail (E.LimitExceeded, "maxBufferSegments exceeded",
                IntInf.toString estSegs ^ " > " ^ Int.toString (#maxBufferSegments lim))
            else ()
          val pieces = ref ([] : G.t list)
          fun addPiece ringPts =
            case ringPts of
              _ :: _ :: _ :: _ => pieces := polyFromOpenCCW ringPts :: !pieces
            | _ => ()

          val segDirs = Vector.tabulate (nSegs, fn i =>
            let
              val a = Vector.sub (arr, i)
              val b = Vector.sub (arr, (i + 1) mod n)
              val dx = #x b - #x a
              val dy = #y b - #y a
              val l = Geom2d.dist (a, b)
            in
              if not (Real.isFinite l) orelse l <= 0.0 then (a, b, Geom2d.pt (1.0, 0.0), false)
              else (a, b, Geom2d.pt (dx / l, dy / l), true)
            end)

          val absD = Real.abs d
          val sideSign = if d >= 0.0 then 1.0 else ~1.0
        in
          if #singleSided ps then
            let
              val () = Vector.appi (fn (_, (a, b, u, ok)) =>
                if not ok then ()
                else
                  let
                    val nx = ~(#y u) * sideSign
                    val ny = (#x u) * sideSign
                    val a1 = Geom2d.pt (#x a + absD * nx, #y a + absD * ny)
                    val b1 = Geom2d.pt (#x b + absD * nx, #y b + absD * ny)
                  in
                    addPiece (orientCCW [a, b, b1, a1])
                  end) segDirs
              val joinEnd = if isClosed then nSegs else nSegs - 1
              fun addJoins i =
                if i >= joinEnd then ()
                else
                  let
                    val (_, v, u1, ok1) = Vector.sub (segDirs, i)
                    val (_, _, u2, ok2) = Vector.sub (segDirs, (i + 1) mod nSegs)
                  in
                    if ok1 andalso ok2 then
                      let
                        val c = #x u1 * #y u2 - #y u1 * #x u2
                        val o1 = Geom2d.pt (~(#y u1) * sideSign, #x u1 * sideSign)
                        val o2 = Geom2d.pt (~(#y u2) * sideSign, #x u2 * sideSign)
                      in
                        (* Outer turn on buffered side: for left (+1), turning right (c < 0) is outer;
                           for right (-1), turning left (c > 0) is outer. *)
                        if (sideSign > 0.0 andalso c < ~1.0e~12)
                           orelse (sideSign < 0.0 andalso c > 1.0e~12) then
                          addPiece (makeJoinSector (qSegs, #join ps, absD, v, o1, o2))
                        else ()
                      end
                    else ();
                    addJoins (i + 1)
                  end
              val () = addJoins 0
            in
              List.rev (!pieces)
            end
          else
            let
              val () = Vector.appi (fn (i, (a, b, u, ok)) =>
                if not ok then ()
                else
                  let
                    val nx = ~(#y u)
                    val ny = #x u
                    val extStart = if not isClosed andalso i = 0 andalso #cap ps = CapSquare then d else 0.0
                    val extEnd = if not isClosed andalso i = nSegs - 1 andalso #cap ps = CapSquare then d else 0.0
                    val sa = Geom2d.pt (#x a - extStart * #x u, #y a - extStart * #y u)
                    val sb = Geom2d.pt (#x b + extEnd * #x u, #y b + extEnd * #y u)
                    val p0 = Geom2d.pt (#x sa - d * nx, #y sa - d * ny)
                    val p1 = Geom2d.pt (#x sb - d * nx, #y sb - d * ny)
                    val p2 = Geom2d.pt (#x sb + d * nx, #y sb + d * ny)
                    val p3 = Geom2d.pt (#x sa + d * nx, #y sa + d * ny)
                    val ring =
                      if Real.== (extStart, 0.0) andalso Real.== (extEnd, 0.0) then
                        [p0, p1, sb, p2, p3, sa]
                      else if Real.== (extStart, 0.0) then
                        [p0, p1, p2, p3, sa]
                      else if Real.== (extEnd, 0.0) then
                        [p0, p1, sb, p2, p3]
                      else
                        [p0, p1, p2, p3]
                  in
                    addPiece ring
                  end) segDirs

              val () =
                if not isClosed andalso #cap ps = CapRound then
                  let
                    val (a0, _, u0, ok0) = Vector.sub (segDirs, 0)
                    val (_, bL, uL, okL) = Vector.sub (segDirs, nSegs - 1)
                  in
                    if ok0 then addPiece (makeHalfDisc (qSegs, d, a0, Geom2d.pt (~(#x u0), ~(#y u0)))) else ();
                    if okL then addPiece (makeHalfDisc (qSegs, d, bL, uL)) else ()
                  end
                else ()

              val joinEnd = if isClosed then nSegs else nSegs - 1
              fun addJoins i =
                if i >= joinEnd then ()
                else
                  let
                    val (_, v, u1, ok1) = Vector.sub (segDirs, i)
                    val (_, _, u2, ok2) = Vector.sub (segDirs, (i + 1) mod nSegs)
                  in
                    if ok1 andalso ok2 then
                      let
                        val c = #x u1 * #y u2 - #y u1 * #x u2
                        val dot = #x u1 * #x u2 + #y u1 * #y u2
                      in
                        if Real.abs c <= 1.0e~12 andalso dot < ~0.5 then
                          (* 180-degree reversal *)
                          (case #join ps of
                             JoinRound => addPiece (makeHalfDisc (qSegs, d, v, u1))
                           | JoinMitre lim =>
                               if lim >= 1.0 then
                                 let
                                   val n1 = Geom2d.pt (~(#y u1), #x u1)
                                   val m = Geom2d.pt (#x v + d * #x u1, #y v + d * #y u1)
                                 in
                                   addPiece (orientCCW [
                                     Geom2d.pt (#x v - d * #x n1, #y v - d * #y n1),
                                     Geom2d.pt (#x m - d * #x n1, #y m - d * #y n1),
                                     Geom2d.pt (#x m + d * #x n1, #y m + d * #y n1),
                                     Geom2d.pt (#x v + d * #x n1, #y v + d * #y n1)
                                   ])
                                 end
                               else ()
                           | JoinBevel => ())
                        else if c > 1.0e~12 then
                          let
                            val o1 = Geom2d.pt (#y u1, ~(#x u1))
                            val o2 = Geom2d.pt (#y u2, ~(#x u2))
                          in
                            addPiece (makeJoinSector (qSegs, #join ps, d, v, o1, o2))
                          end
                        else if c < ~1.0e~12 then
                          let
                            val o1 = Geom2d.pt (~(#y u1), #x u1)
                            val o2 = Geom2d.pt (~(#y u2), #x u2)
                          in
                            addPiece (makeJoinSector (qSegs, #join ps, d, v, o1, o2))
                          end
                        else ()
                      end
                    else ();
                    addJoins (i + 1)
                  end
              val () = addJoins 0
            in
              List.rev (!pieces)
            end
        end

  fun ringToClosedOpenEps (eps : real, r : G.coord vector) : Geom2d.point list =
    let
      val pts = cleanSeqEps (eps, Vector.map G.toGeom2dPoint r)
    in
      case pts of
        first :: _ :: _ =>
          let
            fun dropLast [] = []
              | dropLast [x] =
                  if samePt (x, first) orelse (eps > 0.0 andalso Geom2d.dist (x, first) <= eps) then []
                  else [x]
              | dropLast (x :: xs) = x :: dropLast xs
          in
            dropLast pts
          end
      | _ => pts
    end

  fun bufferShifted (lim : L.limits, ps : params, dist : real, g : G.t) : G.t =
    let
      val eps = 1.0e~15 * Real.abs dist
      fun bufAtomic gm : G.t =
        case gm of
          G.Point NONE => G.empty G.XY (G.Polygon NONE)
        | G.Point (SOME c) =>
            if not (G.isFiniteCoord c) orelse #singleSided ps then G.empty G.XY (G.Polygon NONE)
            else makePointBuffer (lim, ps, dist, G.toGeom2dPoint c)
        | G.MultiPoint cs =>
            if #singleSided ps orelse dist <= 0.0 then G.empty G.XY (G.Polygon NONE)
            else
              let
                val pcs = Vector.foldr (fn (c, acc) =>
                  if G.isFiniteCoord c then makePointBuffer (lim, ps, dist, G.toGeom2dPoint c) :: acc else acc) [] cs
              in
                O.cascadedUnionWith lim (Vector.fromList pcs)
              end
        | G.LineString cs =>
            if Real.== (dist, 0.0) orelse (not (#singleSided ps) andalso dist < 0.0) then
              G.empty G.XY (G.Polygon NONE)
            else
              let
                val pts = cleanSeqEps (eps, Vector.map G.toGeom2dPoint cs)
                val isClosed =
                  case pts of
                    p0 :: _ :: _ :: _ =>
                      let val lastP = List.last pts
                      in samePt (p0, lastP) orelse (eps > 0.0 andalso Geom2d.dist (p0, lastP) <= eps) end
                  | _ => false
                val clean = if isClosed then ringToClosedOpenEps (eps, cs) else pts
                val pcs = bufferPolylinePieces (lim, ps, dist, isClosed, clean)
              in
                O.cascadedUnionWith lim (Vector.fromList pcs)
              end
        | G.MultiLineString ls =>
            if Real.== (dist, 0.0) orelse (not (#singleSided ps) andalso dist < 0.0) then
              G.empty G.XY (G.Polygon NONE)
            else
              let
                val pcs = Vector.foldr (fn (cs, acc) =>
                  let
                    val pts = cleanSeqEps (eps, Vector.map G.toGeom2dPoint cs)
                    val isClosed =
                      case pts of
                        p0 :: _ :: _ :: _ =>
                          let val lastP = List.last pts
                          in samePt (p0, lastP) orelse (eps > 0.0 andalso Geom2d.dist (p0, lastP) <= eps) end
                      | _ => false
                    val clean = if isClosed then ringToClosedOpenEps (eps, cs) else pts
                  in
                    bufferPolylinePieces (lim, ps, dist, isClosed, clean) @ acc
                  end) [] ls
              in
                O.cascadedUnionWith lim (Vector.fromList pcs)
              end
        | G.Polygon NONE => G.empty G.XY (G.Polygon NONE)
        | G.Polygon (SOME poly) =>
            let
              val gPoly = G.normalize (G.polygon poly)
            in
              if Real.== (dist, 0.0) then
                if #singleSided ps then G.empty G.XY (G.Polygon NONE) else gPoly
              else
                let
                  val normPoly =
                    case #geom gPoly of
                      G.Polygon (SOME np) => np
                    | _ => poly
                  val ringPtsList =
                    ringToClosedOpenEps (eps, #exterior normPoly)
                    :: Vector.foldr (fn (h, acc) => ringToClosedOpenEps (eps, h) :: acc) [] (#holes normPoly)
                  val absD = Real.abs dist
                  val ringBufParams = {
                    quadrantSegments = #quadrantSegments ps,
                    cap = CapFlat,
                    join = #join ps,
                    singleSided = false
                  }
                  val outwardParams = {
                    quadrantSegments = #quadrantSegments ps,
                    cap = CapFlat,
                    join = #join ps,
                    singleSided = true
                  }
                in
                  if #singleSided ps then
                    let
                      val ringPieces =
                        List.foldr (fn (rPts, acc) =>
                          bufferPolylinePieces (lim, ps, dist, true, rPts) @ acc) [] ringPtsList
                    in
                      O.cascadedUnionWith lim (Vector.fromList ringPieces)
                    end
                  else if dist > 0.0 then
                    (* For normalized CCW exterior and CW holes, the right side (~dist) is
                       always outward into the exterior or inward into holes, tiling cleanly
                       along bit-identical opposite edges with gPoly and its outer join sectors. *)
                    let
                      val ringPieces =
                        List.foldr (fn (rPts, acc) =>
                          bufferPolylinePieces (lim, outwardParams, ~dist, true, rPts) @ acc) [] ringPtsList
                    in
                      O.cascadedUnionWith lim (Vector.fromList (gPoly :: ringPieces))
                    end
                  else
                    let
                      val ringPieces =
                        List.foldr (fn (rPts, acc) =>
                          bufferPolylinePieces (lim, ringBufParams, absD, true, rPts) @ acc) [] ringPtsList
                      val ringBuf = O.cascadedUnionWith lim (Vector.fromList ringPieces)
                    in
                      O.differenceWith lim (gPoly, ringBuf)
                    end
                end
            end
        | G.MultiPolygon polyVec =>
            let
              val parts = Vector.foldr (fn (p, acc) =>
                let val res = bufAtomic (G.Polygon (SOME p))
                in if G.isEmpty res then acc else res :: acc end) [] polyVec
            in
              O.cascadedUnionWith lim (Vector.fromList parts)
            end
        | G.GeometryCollection gs =>
            let
              val parts = Vector.foldr (fn (sub, acc) =>
                let val res = bufAtomic sub
                in if G.isEmpty res then acc else res :: acc end) [] gs
            in
              O.cascadedUnionWith lim (Vector.fromList parts)
            end
    in
      bufAtomic (#geom g)
    end

  fun bufferWithLimits (lim : L.limits) (ps : params, dist : real, g : G.t) : G.t =
    let
      val () = validateParams (lim, ps, dist)
      val () = L.checkCoords (lim, G.coordCount g)
      val () = L.checkRings (lim, G.ringCount g)
      val () = L.checkParts (lim, G.partCount g)
      val srid = #srid g
    in
      case G.envelope g of
        NONE => G.make srid G.XY (G.Polygon NONE)
      | SOME b =>
          let
            val ox = 0.5 * #minX b + 0.5 * #maxX b
            val oy = 0.5 * #minY b + 0.5 * #maxY b
          in
            if Real.abs ox > 1024.0 orelse Real.abs oy > 1024.0 then
              let
                val shifted = G.transformCoords (fn c =>
                  G.xy (#x c - ox, #y c - oy)) (G.withSrid NONE g)
                val res = bufferShifted (lim, ps, dist, shifted)
                val unshifted = G.transformCoords (fn c =>
                  G.xy (#x c + ox, #y c + oy)) res
              in
                G.withSrid srid unshifted
              end
            else
              G.withSrid srid (bufferShifted (lim, ps, dist, G.withSrid NONE g))
          end
    end

  fun bufferWith (ps, dist, g) = bufferWithLimits L.defaults (ps, dist, g)
  fun buffer (dist, g) = bufferWith (defaultParams, dist, g)
end
