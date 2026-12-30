(* OGC validity checking with witness diagnostics, geometry repair,
   polyline/polygon simplification, and segmentization
   (docs/plans/lib/gis.md, M4).

   Implements: GEO_VALID *)
structure GeoValid :> GEO_VALID =
struct
  structure G = GeoGeom
  structure E = GisError
  structure M = Geom2dMesh
  structure S = Geom2dSpatial
  structure T = GeoTopo
  structure O = GeoOverlay

  datatype invalid_reason =
      Valid
    | NonFiniteCoord
    | TooFewPoints
    | UnclosedRing
    | RepeatedPoint
    | RingSelfIntersection
    | SelfIntersection
    | HoleOutsideShell
    | NestedHoles
    | NestedShells
    | DisconnectedInterior

  type validity = {
    valid : bool,
    reason : invalid_reason,
    message : string,
    witness : G.coord option
  }

  fun reasonName r =
    case r of
      Valid => "Valid"
    | NonFiniteCoord => "NonFiniteCoord"
    | TooFewPoints => "TooFewPoints"
    | UnclosedRing => "UnclosedRing"
    | RepeatedPoint => "RepeatedPoint"
    | RingSelfIntersection => "RingSelfIntersection"
    | SelfIntersection => "SelfIntersection"
    | HoleOutsideShell => "HoleOutsideShell"
    | NestedHoles => "NestedHoles"
    | NestedShells => "NestedShells"
    | DisconnectedInterior => "DisconnectedInterior"

  val validResult : validity = {
    valid = true,
    reason = Valid,
    message = "Valid Geometry",
    witness = NONE
  }

  fun invalid (r, msg, wOpt) : validity = {
    valid = false,
    reason = r,
    message = msg,
    witness = wOpt
  }

  fun sameXY (a : G.coord, b : G.coord) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

  fun samePt (a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

  fun cmpPtLex (a : Geom2d.point, b : Geom2d.point) : order =
    case Real.compare (#x a, #x b) of
      EQUAL => Real.compare (#y a, #y b)
    | ord => ord

  fun dedupConsecutive2D (pts : Geom2d.point list) : Geom2d.point list =
    case pts of
      [] => []
    | p :: ps =>
        let
          fun go ([], prev, acc) = List.rev acc
            | go (q :: qs, prev, acc) =
                if samePt (q, prev) then go (qs, prev, acc)
                else go (qs, q, q :: acc)
        in
          go (ps, p, [p])
        end

  fun ringSignedArea (pts : Geom2d.point vector) : real =
    let val n = Vector.length pts
    in
      if n < 3 then 0.0
      else
        let
          val p0 = Vector.sub (pts, 0)
          fun loop (i, acc) =
            if i >= n then 0.5 * acc
            else
              let
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, (i + 1) mod n)
              in
                loop (i + 1, acc + ((#x a - #x p0) * (#y b - #y p0) - (#x b - #x p0) * (#y a - #y p0)))
              end
        in
          loop (0, 0.0)
        end
    end

  fun findNonFinite (gm : G.geom) : G.coord option =
    let
      fun findInVec v = Vector.find (fn c => not (G.isFiniteCoord c)) v
    in
      case gm of
        G.Point NONE => NONE
      | G.Point (SOME c) => if G.isFiniteCoord c then NONE else SOME c
      | G.LineString cs => findInVec cs
      | G.Polygon NONE => NONE
      | G.Polygon (SOME {exterior, holes}) =>
          (case findInVec exterior of
             SOME c => SOME c
           | NONE =>
               let val nh = Vector.length holes
                   fun go i =
                     if i >= nh then NONE
                     else case findInVec (Vector.sub (holes, i)) of SOME c => SOME c | NONE => go (i + 1)
               in go 0 end)
      | G.MultiPoint cs => findInVec cs
      | G.MultiLineString ls =>
          let val nl = Vector.length ls
              fun go i =
                if i >= nl then NONE
                else case findInVec (Vector.sub (ls, i)) of SOME c => SOME c | NONE => go (i + 1)
          in go 0 end
      | G.MultiPolygon ps =>
          let val np = Vector.length ps
              fun go i =
                if i >= np then NONE
                else case findNonFinite (G.Polygon (SOME (Vector.sub (ps, i)))) of
                       SOME c => SOME c | NONE => go (i + 1)
          in go 0 end
      | G.GeometryCollection gs =>
          let val ng = Vector.length gs
              fun go i =
                if i >= ng then NONE
                else case findNonFinite (Vector.sub (gs, i)) of
                       SOME c => SOME c | NONE => go (i + 1)
          in go 0 end
    end

  datatype ring_check = RingOk of Geom2d.point vector | RingBad of validity

  fun dropTrailingSame (f : Geom2d.point, pts : Geom2d.point list) : Geom2d.point list =
    let
      fun trimRev [] = []
        | trimRev (x :: xs) = if samePt (x, f) then trimRev xs else List.rev (x :: xs)
    in
      case pts of
        [] => []
      | h :: t => h :: trimRev (List.rev t)
    end

  fun checkRing (ring : G.coord vector) : ring_check =
    let val n = Vector.length ring
    in
      if n = 0 then RingBad (invalid (TooFewPoints, "Empty polygon ring", NONE))
      else if n < 4 then RingBad (invalid (TooFewPoints, "Polygon ring has fewer than 4 points", SOME (Vector.sub (ring, 0))))
      else
        let
          val first = Vector.sub (ring, 0)
          val last = Vector.sub (ring, n - 1)
        in
          if not (sameXY (first, last)) then
            RingBad (invalid (UnclosedRing, "Polygon ring is not closed", SOME last))
          else
            let
              val openRaw = List.tabulate (n - 1, fn i => G.toGeom2dPoint (Vector.sub (ring, i)))
              val clean = dropTrailingSame (G.toGeom2dPoint first, dedupConsecutive2D openRaw)
              val cleanVec = Vector.fromList clean
              val m = Vector.length cleanVec
            in
              if m < 3 then
                RingBad (invalid (RepeatedPoint, "Polygon ring has fewer than 3 distinct points", SOME first))
              else
                let
                  val segs = Vector.tabulate (m, fn i =>
                    (Vector.sub (cleanVec, i), Vector.sub (cleanVec, (i + 1) mod m)))
                  val ixs = M.segmentIntersections (segs, segs)
                  fun isAdj (i, j) = (i + 1) mod m = j orelse (j + 1) mod m = i
                  fun sharedVertex (i, j) =
                    if (i + 1) mod m = j then Vector.sub (cleanVec, j)
                    else Vector.sub (cleanVec, i)
                  val selfHit =
                    List.find (fn {point, segA, segB, proper} =>
                      if segA = segB then false
                      else if proper then true
                      else if isAdj (segA, segB) then
                        (* Adjacent segments may only touch at their single shared vertex. *)
                        not (samePt (point, sharedVertex (segA, segB)))
                      else true) ixs
                in
                  case selfHit of
                    SOME {point, ...} =>
                      RingBad (invalid (RingSelfIntersection, "Ring self-intersection",
                        SOME (G.fromGeom2dPoint point)))
                  | NONE =>
                      if Real.== (ringSignedArea cleanVec, 0.0) then
                        RingBad (invalid (RepeatedPoint, "Polygon ring has zero area", SOME first))
                      else RingOk cleanVec
                end
            end
        end
    end

  fun ringSegs (ring : Geom2d.point vector) : (Geom2d.point * Geom2d.point) vector =
    let val n = Vector.length ring
    in Vector.tabulate (n, fn i => (Vector.sub (ring, i), Vector.sub (ring, (i + 1) mod n))) end

  fun countDistinctPts (pts : Geom2d.point list) : Geom2d.point list =
    let
      val sorted = ListSort.sort cmpPtLex pts
      fun go ([], acc) = List.rev acc
        | go (p :: ps, acc) =
            case acc of
              [] => go (ps, [p])
            | q :: _ => if samePt (p, q) then go (ps, acc) else go (ps, p :: acc)
    in
      go (sorted, [])
    end

  fun ringsTouchSummary (r1 : Geom2d.point vector, r2 : Geom2d.point vector)
      : {crossing : Geom2d.point option, touchPts : Geom2d.point list} =
    let
      val s1 = ringSegs r1
      val s2 = ringSegs r2
      val ixs = M.segmentIntersections (s1, s2)
      val crossOpt = ref (NONE : Geom2d.point option)
      val touches = ref ([] : Geom2d.point list)
      val () = List.app (fn {point, segA, segB, proper} =>
        if proper then
          (case !crossOpt of NONE => crossOpt := SOME point | SOME _ => ())
        else
          let
            val (a0, a1) = Vector.sub (s1, segA)
            val (b0, b1) = Vector.sub (s2, segB)
            val isVertTouch =
              (samePt (point, a0) orelse samePt (point, a1))
              andalso (samePt (point, b0) orelse samePt (point, b1))
          in
            (* Collinear segment overlap or T-touch: check if segments overlap 1D or only meet at vertex. *)
            if isVertTouch then touches := point :: !touches
            else
              (* T-touch at a single point vs collinear overlap: check if two ixs share this seg pair *)
              touches := point :: !touches
          end) ixs
      (* Detect collinear overlap between any pair (segA, segB) producing >= 2 distinct points. *)
      val sortedIxs = ListSort.sort (fn (a, b) =>
        case Int.compare (#segA a, #segA b) of
          EQUAL => Int.compare (#segB a, #segB b)
        | ord => ord) ixs
      fun checkCollinear [] = ()
        | checkCollinear [_] = ()
        | checkCollinear (a :: (rest as (b :: _))) =
            if #segA a = #segA b andalso #segB a = #segB b andalso not (samePt (#point a, #point b)) then
              (case !crossOpt of NONE => crossOpt := SOME (#point a) | SOME _ => ())
            else checkCollinear rest
      val () = checkCollinear sortedIxs
    in
      {crossing = !crossOpt, touchPts = countDistinctPts (!touches)}
    end

  fun testPolyInteriorPoint (p : M.polygon_with_holes) : Geom2d.point =
    let
      val g = G.polygon {
        exterior = Vector.tabulate (Vector.length (#exterior p) + 1, fn i =>
          G.fromGeom2dPoint (Vector.sub (#exterior p, i mod Vector.length (#exterior p)))),
        holes = Vector.map (fn h =>
          Vector.tabulate (Vector.length h + 1, fn i =>
            G.fromGeom2dPoint (Vector.sub (h, i mod Vector.length h)))) (#holes p)
      }
    in
      case T.pointOnSurface g of
        SOME c => G.toGeom2dPoint c
      | NONE => Vector.sub (#exterior p, 0)
    end

  fun validatePolygon {exterior, holes} : (M.polygon_with_holes * validity) =
    case checkRing exterior of
      RingBad v => ({exterior = Vector.fromList [], holes = Vector.fromList []}, v)
    | RingOk extVec =>
        let
          val nh = Vector.length holes
          val holeList = ref ([] : Geom2d.point vector list)
          fun checkHoles i =
            if i >= nh then validResult
            else
              case checkRing (Vector.sub (holes, i)) of
                RingBad v => v
              | RingOk hv => (holeList := hv :: !holeList; checkHoles (i + 1))
          val hRes = checkHoles 0
        in
          if not (#valid hRes) then
            ({exterior = Vector.fromList [], holes = Vector.fromList []}, hRes)
          else
            let
              val holeVec = Vector.fromList (List.rev (!holeList))
              val extPoly = {exterior = extVec, holes = Vector.fromList []}
              val nRings = 1 + nh
              val touchPtCount = ref 0
              val touchPtMap = ref ([] : (int * Geom2d.point) list)
              val touchIncidence = ref ([] : (int * int) list)
              fun getTouchPtId (pt : Geom2d.point) : int =
                case List.find (fn (_, q) => samePt (q, pt)) (!touchPtMap) of
                  SOME (id, _) => id
                | NONE =>
                    let val id = !touchPtCount
                    in
                      touchPtCount := id + 1;
                      touchPtMap := (id, pt) :: !touchPtMap;
                      id
                    end
              fun addTouch (r1 : int, r2 : int, pt : Geom2d.point) : unit =
                let val pid = getTouchPtId pt
                in touchIncidence := (r1, pid) :: (r2, pid) :: !touchIncidence end

              (* Check each hole against exterior. *)
              fun checkHoleExt i =
                if i >= nh then validResult
                else
                  let
                    val hv = Vector.sub (holeVec, i)
                    val {crossing, touchPts} = ringsTouchSummary (extVec, hv)
                  in
                    case crossing of
                      SOME pt => invalid (SelfIntersection, "Hole crosses exterior ring", SOME (G.fromGeom2dPoint pt))
                    | NONE =>
                        if List.length touchPts >= 2 then
                          invalid (DisconnectedInterior, "Hole touches exterior at multiple points",
                            SOME (G.fromGeom2dPoint (hd touchPts)))
                        else
                          let
                            val testPt = testPolyInteriorPoint {exterior = hv, holes = Vector.fromList []}
                          in
                            case M.pointInPolygonWithHoles (extPoly, testPt) of
                              M.Inside =>
                                (case touchPts of
                                   [tp] => addTouch (0, i + 1, tp)
                                 | _ => ();
                                 checkHoleExt (i + 1))
                            | _ =>
                                invalid (HoleOutsideShell, "Hole lies outside exterior shell",
                                  SOME (G.fromGeom2dPoint (Vector.sub (hv, 0))))
                          end
                  end
              val heRes = checkHoleExt 0
            in
              if not (#valid heRes) then
                ({exterior = Vector.fromList [], holes = Vector.fromList []}, heRes)
              else
                let
                  (* Check pairs of holes for nesting, crossings, and multi-point touches. *)
                  fun checkHolePairs i =
                    if i >= nh then validResult
                    else
                      let
                        val hi = Vector.sub (holeVec, i)
                        val hiPoly = {exterior = hi, holes = Vector.fromList []}
                        fun inner j =
                          if j >= nh then checkHolePairs (i + 1)
                          else
                            let
                              val hj = Vector.sub (holeVec, j)
                              val hjPoly = {exterior = hj, holes = Vector.fromList []}
                              val {crossing, touchPts} = ringsTouchSummary (hi, hj)
                            in
                              case crossing of
                                SOME pt => invalid (SelfIntersection, "Holes cross or overlap",
                                             SOME (G.fromGeom2dPoint pt))
                              | NONE =>
                                  if List.length touchPts >= 2 then
                                    invalid (DisconnectedInterior, "Holes touch at multiple points",
                                      SOME (G.fromGeom2dPoint (hd touchPts)))
                                  else if (case M.pointInPolygonWithHoles (hiPoly, testPolyInteriorPoint {exterior = hj, holes = Vector.fromList []}) of
                                             M.Inside => true | _ => false)
                                       orelse (case M.pointInPolygonWithHoles (hjPoly, testPolyInteriorPoint {exterior = hi, holes = Vector.fromList []}) of
                                                 M.Inside => true | _ => false) then
                                    invalid (NestedHoles, "Hole nested inside another hole",
                                      SOME (G.fromGeom2dPoint (Vector.sub (hj, 0))))
                                  else
                                    (case touchPts of
                                       [tp] => addTouch (i + 1, j + 1, tp)
                                     | _ => ();
                                     inner (j + 1))
                            end
                      in
                        inner (i + 1)
                      end
                  val hhRes = checkHolePairs 0
                in
                  if not (#valid hhRes) then
                    ({exterior = Vector.fromList [], holes = Vector.fromList []}, hhRes)
                  else
                    let
                      (* Cycle detection in bipartite (ring <-> touch-point) incidence graph.
                         Multiple rings meeting at a single shared point form a star (no cycle);
                         only closed chains through >= 2 distinct touch points disconnect the interior. *)
                      val nNodes = nRings + !touchPtCount
                      val adj = Array.array (nNodes, [] : int list)
                      fun addBipEdge (rNode, pNode) =
                        if List.exists (fn x => x = pNode) (Array.sub (adj, rNode)) then ()
                        else
                          (Array.update (adj, rNode, pNode :: Array.sub (adj, rNode));
                           Array.update (adj, pNode, rNode :: Array.sub (adj, pNode)))
                      val () = List.app (fn (r, pid) => addBipEdge (r, nRings + pid)) (!touchIncidence)
                      val state = Array.array (nNodes, 0) (* 0=unvisited, 1=active, 2=done *)
                      fun dfs (u, parent) =
                        (Array.update (state, u, 1);
                         let
                           fun walk [] = (Array.update (state, u, 2); false)
                             | walk (v :: vs) =
                                 if v = parent then walk vs
                                 else if Array.sub (state, v) <> 0 then true
                                 else if dfs (v, u) then true
                                 else walk vs
                         in
                           walk (Array.sub (adj, u))
                         end)
                      fun hasCycle i =
                        if i >= nNodes then false
                        else if Array.sub (state, i) = 0 andalso dfs (i, ~1) then true
                        else hasCycle (i + 1)
                    in
                      if hasCycle 0 then
                        ({exterior = Vector.fromList [], holes = Vector.fromList []},
                         invalid (DisconnectedInterior, "Holes disconnect polygon interior",
                           SOME (G.fromGeom2dPoint (Vector.sub (extVec, 0)))))
                      else
                        ({exterior = extVec, holes = holeVec}, validResult)
                    end
                end
            end
        end

  fun validateGeom (gm : G.geom) : validity =
    case gm of
      G.Point _ => validResult
    | G.MultiPoint _ => validResult
    | G.LineString cs =>
        if Vector.length cs = 1 then
          invalid (TooFewPoints, "LineString has only 1 point", SOME (Vector.sub (cs, 0)))
        else validResult
    | G.MultiLineString ls =>
        let val n = Vector.length ls
            fun go i =
              if i >= n then validResult
              else
                let val res = validateGeom (G.LineString (Vector.sub (ls, i)))
                in if #valid res then go (i + 1) else res end
        in go 0 end
    | G.Polygon NONE => validResult
    | G.Polygon (SOME p) => #2 (validatePolygon p)
    | G.MultiPolygon ps =>
        let
          val np = Vector.length ps
          val parsed = Array.array (np, {exterior = Vector.fromList [], holes = Vector.fromList []})
          fun checkEach i =
            if i >= np then validResult
            else
              let val (p, res) = validatePolygon (Vector.sub (ps, i))
              in
                if not (#valid res) then res
                else (Array.update (parsed, i, p); checkEach (i + 1))
              end
          val eachRes = checkEach 0
        in
          if not (#valid eachRes) then eachRes
          else
            let
              fun allSegsOf (p : M.polygon_with_holes) =
                let
                  val acc = ref ([] : (Geom2d.point * Geom2d.point) list)
                  fun addR r =
                    let val m = Vector.length r
                        fun go k = if k >= m then () else (acc := (Vector.sub (r, k), Vector.sub (r, (k + 1) mod m)) :: !acc; go (k + 1))
                    in go 0 end
                in
                  addR (#exterior p);
                  Vector.app addR (#holes p);
                  Vector.fromList (!acc)
                end
              fun polyBox (p : M.polygon_with_holes) : Geom2d.box =
                let
                  val ext = #exterior p
                  val p0 = Vector.sub (ext, 0)
                  fun go (k, mnX, mnY, mxX, mxY) =
                    if k >= Vector.length ext then
                      {minX = mnX, minY = mnY, maxX = mxX, maxY = mxY}
                    else
                      let val q = Vector.sub (ext, k)
                      in
                        go (k + 1, Real.min (mnX, #x q), Real.min (mnY, #y q),
                            Real.max (mxX, #x q), Real.max (mxY, #y q))
                      end
                in
                  go (1, #x p0, #y p0, #x p0, #y p0)
                end
              fun projParam (a : Geom2d.point, b : Geom2d.point, p : Geom2d.point) : real =
                let
                  val dx = #x b - #x a
                  val dy = #y b - #y a
                  val scale = Real.max (Real.abs dx, Real.abs dy)
                in
                  if scale <= 0.0 then 0.0
                  else
                    let
                      val ux = dx / scale
                      val uy = dy / scale
                      val denom = ux * ux + uy * uy
                    in
                      if denom <= 0.0 then 0.0
                      else (((#x p - #x a) / scale) * ux + ((#y p - #y a) / scale) * uy) / denom
                    end
                end
              fun findSegMidInside (segs : (Geom2d.point * Geom2d.point) vector,
                                    ixPtsBySeg : Geom2d.point list array,
                                    poly : M.polygon_with_holes) : Geom2d.point option =
                let
                  val ns = Vector.length segs
                  fun scanSeg k =
                    if k >= ns then NONE
                    else
                      let
                        val (a, b) = Vector.sub (segs, k)
                        val extras = Array.sub (ixPtsBySeg, k)
                        val allPts = a :: b :: extras
                        val sorted =
                          ListSort.sort (fn (p, q) =>
                            Real.compare (projParam (a, b, p), projParam (a, b, q))) allPts
                        fun checkPairs [] = scanSeg (k + 1)
                          | checkPairs [_] = scanSeg (k + 1)
                          | checkPairs (u :: (rest as (v :: _))) =
                              if samePt (u, v) then checkPairs rest
                              else
                                let val mid = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
                                in
                                  case M.pointInPolygonWithHoles (poly, mid) of
                                    M.Inside => SOME mid
                                  | _ => checkPairs rest
                                end
                      in
                        checkPairs sorted
                      end
                in
                  scanSeg 0
                end
              val boxes = Vector.tabulate (np, fn i => polyBox (Array.sub (parsed, i)))
              fun checkPairs i =
                if i >= np then validResult
                else
                  let
                    val pi = Array.sub (parsed, i)
                    val boxI = Vector.sub (boxes, i)
                    val si = allSegsOf pi
                    val posI = testPolyInteriorPoint pi
                    fun inner j =
                      if j >= np then checkPairs (i + 1)
                      else if not (Option.isSome (Geom2d.intersectBox (boxI, Vector.sub (boxes, j)))) then
                        inner (j + 1)
                      else
                        let
                          val pj = Array.sub (parsed, j)
                          val sj = allSegsOf pj
                          val ixs = M.segmentIntersections (si, sj)
                          val crossOpt =
                            List.find (fn ix => #proper ix) ixs
                        in
                          case crossOpt of
                            SOME {point, ...} =>
                              invalid (SelfIntersection, "MultiPolygon shells cross",
                                SOME (G.fromGeom2dPoint point))
                          | NONE =>
                              let
                                (* Check 1D collinear edge sharing between polygons in MultiPolygon. *)
                                val sorted = ListSort.sort (fn (a, b) =>
                                  case Int.compare (#segA a, #segA b) of
                                    EQUAL => Int.compare (#segB a, #segB b)
                                  | ord => ord) ixs
                                fun findShared [] = NONE
                                  | findShared [_] = NONE
                                  | findShared (a :: (rest as (b :: _))) =
                                      if #segA a = #segA b andalso #segB a = #segB b
                                         andalso not (samePt (#point a, #point b)) then SOME (#point a)
                                      else findShared rest
                              in
                                case findShared sorted of
                                  SOME pt =>
                                    invalid (SelfIntersection, "MultiPolygon polygons share a boundary edge",
                                      SOME (G.fromGeom2dPoint pt))
                                | NONE =>
                                    let
                                      val posJ = testPolyInteriorPoint pj
                                      val ixA = Array.array (Vector.length si, [] : Geom2d.point list)
                                      val ixB = Array.array (Vector.length sj, [] : Geom2d.point list)
                                      val () = List.app (fn {point, segA, segB, ...} =>
                                        (Array.update (ixA, segA, point :: Array.sub (ixA, segA));
                                         Array.update (ixB, segB, point :: Array.sub (ixB, segB)))) ixs
                                    in
                                      case M.pointInPolygonWithHoles (pi, posJ) of
                                        M.Inside =>
                                          invalid (NestedShells, "MultiPolygon shell nested inside another polygon",
                                            SOME (G.fromGeom2dPoint posJ))
                                      | _ =>
                                          (case M.pointInPolygonWithHoles (pj, posI) of
                                             M.Inside =>
                                               invalid (NestedShells, "MultiPolygon shell nested inside another polygon",
                                                 SOME (G.fromGeom2dPoint posI))
                                           | _ =>
                                               (case findSegMidInside (sj, ixB, pi) of
                                                  SOME pt =>
                                                    invalid (SelfIntersection, "MultiPolygon shells overlap",
                                                      SOME (G.fromGeom2dPoint pt))
                                                | NONE =>
                                                    (case findSegMidInside (si, ixA, pj) of
                                                       SOME pt =>
                                                         invalid (SelfIntersection, "MultiPolygon shells overlap",
                                                           SOME (G.fromGeom2dPoint pt))
                                                     | NONE => inner (j + 1))))
                                    end
                              end
                        end
                  in
                    inner (i + 1)
                  end
            in
              checkPairs 0
            end
        end
    | G.GeometryCollection gs =>
        let val n = Vector.length gs
            fun go i =
              if i >= n then validResult
              else
                let val res = validateGeom (Vector.sub (gs, i))
                in if #valid res then go (i + 1) else res end
        in go 0 end

  fun isValidDetail (g : G.t) : validity =
    case findNonFinite (#geom g) of
      SOME c => invalid (NonFiniteCoord, "Non-finite coordinate", SOME c)
    | NONE => validateGeom (#geom g)

  fun isValid (g : G.t) : bool = #valid (isValidDetail g)

  (* ---- Repair (makeValid) ---- *)

  fun closeRing2D (pts : Geom2d.point vector) : G.coord vector =
    let val n = Vector.length pts
    in
      if n = 0 then Vector.fromList []
      else Vector.tabulate (n + 1, fn i => G.fromGeom2dPoint (Vector.sub (pts, i mod n)))
    end

  fun repairRing (ring : G.coord vector) : G.t list =
    let
      val finite = List.filter G.isFiniteCoord (Vector.foldr (op ::) [] ring)
      val pts2d = dedupConsecutive2D (List.map G.toGeom2dPoint finite)
      val openPts =
        case pts2d of
          first :: _ :: _ =>
            let
              fun dropLast [] = []
                | dropLast [x] = if samePt (x, first) then [] else [x]
                | dropLast (x :: xs) = x :: dropLast xs
            in
              dropLast pts2d
            end
        | _ => pts2d
      val n = List.length openPts
    in
      if n < 3 then []
      else
        let
          val arr = Vector.fromList openPts
          val segs = Vector.tabulate (n, fn i =>
            (Vector.sub (arr, i), Vector.sub (arr, (i + 1) mod n)))
          val ixs = M.segmentIntersections (segs, segs)
          fun isAdj (i, j) = (i + 1) mod n = j orelse (j + 1) mod n = i
          fun sharedVertex (i, j) =
            if (i + 1) mod n = j then Vector.sub (arr, j) else Vector.sub (arr, i)
          val hasSelf = List.exists (fn {point, segA, segB, proper} =>
            segA <> segB andalso
            (proper orelse not (isAdj (segA, segB)) orelse not (samePt (point, sharedVertex (segA, segB))))) ixs
        in
          if not hasSelf then
            if Real.== (ringSignedArea arr, 0.0) then []
            else [G.polygon {exterior = closeRing2D arr, holes = Vector.fromList []}]
          else
            (* Even-odd repair via polygonize + symmetric difference over planar cells. *)
            let
              val ringLine = G.lineString (closeRing2D arr)
              val facesGeom = O.polygonize (Vector.fromList [ringLine])
              val faces =
                case #geom facesGeom of
                  G.Polygon (SOME p) => [G.polygon p]
                | G.MultiPolygon ps => Vector.foldr (fn (p, acc) => G.polygon p :: acc) [] ps
                | _ => []
              val edges = List.tabulate (n, fn i => (Vector.sub (arr, i), Vector.sub (arr, (i + 1) mod n)))
              val kept = List.filter (fn fg =>
                case T.pointOnSurface fg of
                  NONE => false
                | SOME c =>
                    let val wn = Geom2d.windingNumber (G.toGeom2dPoint c, edges)
                    in Int.abs wn mod 2 = 1 end) faces
            in
              case kept of
                [] => []
              | _ => [O.cascadedUnion (Vector.fromList kept)]
            end
        end
    end

  fun makeValid (g : G.t) : G.t =
    let
      val srid = #srid g
      fun filterFiniteCoords cs = Vector.fromList (List.filter G.isFiniteCoord (Vector.foldr (op ::) [] cs))
      fun repairGm gm : G.t =
        case gm of
          G.Point NONE => G.empty G.XY (G.Point NONE)
        | G.Point (SOME c) =>
            if G.isFiniteCoord c then G.point c else G.empty G.XY (G.Point NONE)
        | G.MultiPoint cs =>
            let val f = filterFiniteCoords cs
            in if Vector.length f = 0 then G.empty G.XY (G.MultiPoint f) else G.multiPoint f end
        | G.LineString cs =>
            let val f = filterFiniteCoords cs
            in
              if Vector.length f = 0 then G.empty G.XY (G.LineString f)
              else if Vector.length f = 1 then G.point (Vector.sub (f, 0))
              else G.lineString f
            end
        | G.MultiLineString ls =>
            let
              val parts = Vector.foldr (fn (cs, acc) =>
                let val f = filterFiniteCoords cs
                in if Vector.length f >= 2 then f :: acc else acc end) [] ls
            in
              case parts of
                [] => G.empty G.XY (G.LineString (Vector.fromList []))
              | [single] => G.lineString single
              | many => G.multiLineString (Vector.fromList many)
            end
        | G.Polygon NONE => G.empty G.XY (G.Polygon NONE)
        | G.Polygon (SOME {exterior, holes}) =>
            let
              val shells = repairRing exterior
              val shellUnion = O.cascadedUnion (Vector.fromList shells)
              val holePolys = Vector.foldr (fn (h, acc) => repairRing h @ acc) [] holes
              val holeUnion = O.cascadedUnion (Vector.fromList holePolys)
            in
              if G.isEmpty shellUnion then G.empty G.XY (G.Polygon NONE)
              else if G.isEmpty holeUnion then shellUnion
              else O.difference (shellUnion, holeUnion)
            end
        | G.MultiPolygon ps =>
            let
              val repaired = Vector.foldr (fn (p, acc) =>
                let val r = repairGm (G.Polygon (SOME p))
                in if G.isEmpty r then acc else r :: acc end) [] ps
            in
              O.cascadedUnion (Vector.fromList repaired)
            end
        | G.GeometryCollection gs =>
            let
              val repaired = Vector.map (fn sub => #geom (repairGm sub)) gs
            in
              G.make NONE G.XY (G.GeometryCollection repaired)
            end
      val res = repairGm (#geom g)
    in
      if isValid res then G.withSrid srid res
      else G.withSrid srid (O.unaryUnion (Vector.fromList [res]))
    end

  (* ---- Simplification & segmentize ---- *)

  fun validateTol (name, tol : real) : unit =
    if not (Real.isFinite tol) orelse tol < 0.0 then
      E.fail (E.InvalidGeometry, name ^ " tolerance must be finite and non-negative")
    else ()

  fun simplifyCoordsDP (tol : real, cs : G.coord vector) : G.coord vector =
    let val n = Vector.length cs
    in
      if n <= 2 orelse Real.== (tol, 0.0) then cs
      else
        let
          val keep = Array.array (n, false)
          val () = Array.update (keep, 0, true)
          val () = Array.update (keep, n - 1, true)
          val tolSq = tol * tol
          fun dp (lo, hi) =
            if hi <= lo + 1 then ()
            else
              let
                val a = G.toGeom2dPoint (Vector.sub (cs, lo))
                val b = G.toGeom2dPoint (Vector.sub (cs, hi))
                fun findMax (i, bestIdx, bestD2) =
                  if i >= hi then (bestIdx, bestD2)
                  else
                    let
                      val p = G.toGeom2dPoint (Vector.sub (cs, i))
                      val d2 = Geom2d.pointToSegDistSq (p, a, b)
                    in
                      if d2 > bestD2 then findMax (i + 1, i, d2) else findMax (i + 1, bestIdx, bestD2)
                    end
                val (mid, maxD2) = findMax (lo + 1, lo, ~1.0)
              in
                if maxD2 > tolSq andalso mid > lo andalso mid < hi then
                  (Array.update (keep, mid, true); dp (lo, mid); dp (mid, hi))
                else ()
              end
          val () = dp (0, n - 1)
          fun collect (i, acc) =
            if i < 0 then Vector.fromList acc
            else if Array.sub (keep, i) then collect (i - 1, Vector.sub (cs, i) :: acc)
            else collect (i - 1, acc)
        in
          collect (n - 1, [])
        end
    end

  fun simplifyCoordsVW (minArea : real, cs : G.coord vector) : G.coord vector =
    let val n = Vector.length cs
    in
      if n <= 2 orelse Real.== (minArea, 0.0) then cs
      else
        let
          val pts2d = Vector.map G.toGeom2dPoint cs
          val simplified = M.simplifyVisvalingam (minArea, pts2d)
          (* Re-attach Z/M by matching surviving indices in order. *)
          val m = Vector.length simplified
          fun matchCoords (si, ci, acc) =
            if si >= m then Vector.fromList (List.rev acc)
            else if ci >= n then Vector.fromList (List.rev acc)
            else
              let
                val sp = Vector.sub (simplified, si)
                val cc = Vector.sub (cs, ci)
              in
                if samePt (sp, G.toGeom2dPoint cc) then
                  matchCoords (si + 1, ci + 1, cc :: acc)
                else matchCoords (si, ci + 1, acc)
              end
        in
          matchCoords (0, 0, [])
        end
    end

  fun simplifyRingFallback (simpFn : G.coord vector -> G.coord vector, ring : G.coord vector) : G.coord vector option =
    let val res = simpFn ring
    in
      if Vector.length res < 4 then NONE
      else
        let
          val openPts = Vector.tabulate (Vector.length res - 1, fn i => G.toGeom2dPoint (Vector.sub (res, i)))
        in
          if Real.== (ringSignedArea openPts, 0.0) then NONE
          else SOME res
        end
    end

  fun mapSimplify (tol : real, g : G.t, lineSimp : real * G.coord vector -> G.coord vector) : G.t =
    let
      fun walk gm =
        case gm of
          G.Point p => G.Point p
        | G.MultiPoint cs => G.MultiPoint cs
        | G.LineString cs => G.LineString (lineSimp (tol, cs))
        | G.MultiLineString ls => G.MultiLineString (Vector.map (fn cs => lineSimp (tol, cs)) ls)
        | G.Polygon NONE => G.Polygon NONE
        | G.Polygon (SOME {exterior, holes}) =>
            (case simplifyRingFallback (fn r => lineSimp (tol, r), exterior) of
               NONE => G.Polygon NONE
             | SOME ext' =>
                 let
                   val hs' =
                     Vector.fromList (List.foldr (fn (h, acc) =>
                       case simplifyRingFallback (fn r => lineSimp (tol, r), h) of
                         NONE => acc
                       | SOME h' => h' :: acc) [] (Vector.foldr (op ::) [] holes))
                 in
                   G.Polygon (SOME {exterior = ext', holes = hs'})
                 end)
        | G.MultiPolygon ps =>
            let
              val ps' = List.foldr (fn (p, acc) =>
                case walk (G.Polygon (SOME p)) of
                  G.Polygon (SOME p') => p' :: acc
                | _ => acc) [] (Vector.foldr (op ::) [] ps)
            in
              G.MultiPolygon (Vector.fromList ps')
            end
        | G.GeometryCollection gs => G.GeometryCollection (Vector.map walk gs)
    in
      G.make (#srid g) (#dim g) (walk (#geom g))
    end

  fun simplifyDouglasPeucker (tol : real, g : G.t) : G.t =
    (validateTol ("simplifyDouglasPeucker", tol);
     mapSimplify (tol, g, simplifyCoordsDP))

  fun simplifyVisvalingam (minArea : real, g : G.t) : G.t =
    (validateTol ("simplifyVisvalingam", minArea);
     mapSimplify (minArea, g, simplifyCoordsVW))

  (* ---- Topology-preserving simplification ---- *)

  fun pointInTriangle (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : bool =
    let
      val o1 = M.orient2d (a, b, p)
      val o2 = M.orient2d (b, c, p)
      val o3 = M.orient2d (c, a, p)
    in
      (o1 >= 0.0 andalso o2 >= 0.0 andalso o3 >= 0.0)
      orelse (o1 <= 0.0 andalso o2 <= 0.0 andalso o3 <= 0.0)
    end

  fun ptOnSegBox (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    #x p >= Real.min (#x a, #x b) andalso #x p <= Real.max (#x a, #x b)
    andalso #y p >= Real.min (#y a, #y b) andalso #y p <= Real.max (#y a, #y b)

  fun segsConflict (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point, d : Geom2d.point) : bool =
    let
      val o1 = M.orient2d (a, b, c)
      val o2 = M.orient2d (a, b, d)
      val o3 = M.orient2d (c, d, a)
      val o4 = M.orient2d (c, d, b)
      val opp12 = (o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0)
      val opp34 = (o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0)
      fun touchesBeyond (shared, other1, other2) =
        Real.== (M.orient2d (shared, other1, other2), 0.0)
        andalso ((#x other1 - #x shared) * (#x other2 - #x shared)
                 + (#y other1 - #y shared) * (#y other2 - #y shared) > 0.0)
    in
      if opp12 andalso opp34 then true
      else if samePt (a, c) then touchesBeyond (a, b, d)
      else if samePt (a, d) then touchesBeyond (a, b, c)
      else if samePt (b, c) then touchesBeyond (b, a, d)
      else if samePt (b, d) then touchesBeyond (b, a, c)
      else if Real.== (o1, 0.0) andalso ptOnSegBox (c, a, b) then true
      else if Real.== (o2, 0.0) andalso ptOnSegBox (d, a, b) then true
      else if Real.== (o3, 0.0) andalso ptOnSegBox (a, c, d) then true
      else if Real.== (o4, 0.0) andalso ptOnSegBox (b, c, d) then true
      else false
    end

  fun simplifyPreserveTopology (tol : real, g : G.t) : G.t =
    let
      val () = validateTol ("simplifyPreserveTopology", tol)
    in
      if Real.== (tol, 0.0) orelse G.isEmpty g then g
      else
        let
          (* Collect all editable vertex sequences (lines and rings). *)
          datatype seq_ref = SeqLine of G.coord vector | SeqRing of G.coord vector
          val seqsAcc = ref ([] : seq_ref list)

          fun collectGm gm =
            case gm of
              G.Point _ => ()
            | G.MultiPoint _ => ()
            | G.LineString cs => seqsAcc := SeqLine cs :: !seqsAcc
            | G.MultiLineString ls => Vector.app (fn cs => seqsAcc := SeqLine cs :: !seqsAcc) ls
            | G.Polygon NONE => ()
            | G.Polygon (SOME {exterior, holes}) =>
                (seqsAcc := SeqRing exterior :: !seqsAcc;
                 Vector.app (fn h => seqsAcc := SeqRing h :: !seqsAcc) holes)
            | G.MultiPolygon ps =>
                Vector.app (fn {exterior, holes} =>
                  (seqsAcc := SeqRing exterior :: !seqsAcc;
                   Vector.app (fn h => seqsAcc := SeqRing h :: !seqsAcc) holes)) ps
            | G.GeometryCollection gs => Vector.app collectGm gs

          val () = collectGm (#geom g)
          val seqList = List.rev (!seqsAcc)
        in
          if List.null seqList then g
          else
            let
              (* Flatten all vertices into global arrays with prev/next linked lists per sequence. *)
              val vertsList = ref ([] : (G.coord * bool * int) list) (* coord, isRing, seqId *)
              val seqStarts = ref ([] : (int * int * bool) list) (* startIdx, len, isRing *)
              val totalV = ref 0
              val seqIdRef = ref 0
              val () = List.app (fn sr =>
                let
                  val (cs, isRing) =
                    case sr of
                      SeqLine v => (v, false)
                    | SeqRing v =>
                        let val n = Vector.length v
                        in
                          if n >= 2 andalso sameXY (Vector.sub (v, 0), Vector.sub (v, n - 1)) then
                            (Vector.tabulate (n - 1, fn i => Vector.sub (v, i)), true)
                          else (v, true)
                        end
                  val len = Vector.length cs
                  val sid = !seqIdRef
                  val startIdx = !totalV
                in
                  seqIdRef := sid + 1;
                  seqStarts := (startIdx, len, isRing) :: !seqStarts;
                  Vector.app (fn c =>
                    (vertsList := (c, isRing, sid) :: !vertsList;
                     totalV := !totalV + 1)) cs
                end) seqList

              val nv = !totalV
              val seqInfo = Vector.fromList (List.rev (!seqStarts))
              val nSeq = Vector.length seqInfo
              val coords = Vector.fromList (List.map #1 (List.rev (!vertsList)))
              val pts2d = Vector.map G.toGeom2dPoint coords
              val alive = Array.array (nv, true)
              val prevV = Array.array (nv, ~1)
              val nextV = Array.array (nv, ~1)
              val seqAliveCount = Array.array (nSeq, 0)
              val vertSeq = Array.array (nv, 0)

              val () = Vector.appi (fn (sid, (st, len, isRing)) =>
                (Array.update (seqAliveCount, sid, len);
                 let
                   fun init i =
                     if i >= len then ()
                     else
                       let val vi = st + i
                       in
                         Array.update (vertSeq, vi, sid);
                         if isRing then
                           (Array.update (prevV, vi, st + (i + len - 1) mod len);
                            Array.update (nextV, vi, st + (i + 1) mod len))
                         else
                           (Array.update (prevV, vi, if i = 0 then ~1 else vi - 1);
                            Array.update (nextV, vi, if i = len - 1 then ~1 else vi + 1));
                         init (i + 1)
                       end
                 in
                   init 0
                 end)) seqInfo

              fun ptOf i = Vector.sub (pts2d, i)
              fun ptBox p = {minX = #x p, minY = #y p, maxX = #x p, maxY = #y p}
              fun segBox (a, b) = {
                minX = Real.min (#x a, #x b), minY = Real.min (#y a, #y b),
                maxX = Real.max (#x a, #x b), maxY = Real.max (#y a, #y b)
              }

              val vertRtree = S.bulkLoadRtree (Vector.tabulate (nv, fn i => (i, ptBox (ptOf i))))

              (* Build segment R-tree keyed by start vertex index u of segment (u -> nextV[u]). *)
              val segEntries = ref ([] : (int * Geom2d.box) list)
              val () =
                let
                  fun add i =
                    if i >= nv then ()
                    else
                      let val nx = Array.sub (nextV, i)
                      in
                        if nx >= 0 then segEntries := (i, segBox (ptOf i, ptOf nx)) :: !segEntries else ();
                        add (i + 1)
                      end
                in add 0 end
              val segRtree = ref (S.bulkLoadRtree (Vector.fromList (!segEntries)))

              fun perpDistSq vi =
                let
                  val p = Array.sub (prevV, vi)
                  val n = Array.sub (nextV, vi)
                in
                  if p < 0 orelse n < 0 then Real.posInf
                  else Geom2d.pointToSegDistSq (ptOf vi, ptOf p, ptOf n)
                end

              val tolSq = tol * tol
              val version = Array.array (nv, 0)
              val hCap = ref (Int.max (32, 2 * nv))
              val heap = ref (Array.array (!hCap, (0.0, 0, 0)))
              val hSz = ref 0

              fun hEnsure () =
                if !hSz < !hCap then ()
                else
                  let val oc = !hCap val nc = oc * 2
                      val na = Array.array (nc, (0.0, 0, 0))
                      fun cp i = if i >= oc then () else (Array.update (na, i, Array.sub (!heap, i)); cp (i + 1))
                  in cp 0; hCap := nc; heap := na end
              fun hSwap (i, j) =
                let val t = Array.sub (!heap, i)
                in Array.update (!heap, i, Array.sub (!heap, j)); Array.update (!heap, j, t) end
              fun hUp i =
                if i <= 0 then ()
                else
                  let val p = (i - 1) div 2
                  in if #1 (Array.sub (!heap, i)) < #1 (Array.sub (!heap, p)) then (hSwap (i, p); hUp p) else () end
              fun hDown i =
                let
                  val n = !hSz val l = 2 * i + 1 val r = l + 1
                  val s1 = if l < n andalso #1 (Array.sub (!heap, l)) < #1 (Array.sub (!heap, i)) then l else i
                  val sm = if r < n andalso #1 (Array.sub (!heap, r)) < #1 (Array.sub (!heap, s1)) then r else s1
                in if sm <> i then (hSwap (i, sm); hDown sm) else () end
              fun hPush vi =
                let
                  val d2 = perpDistSq vi
                in
                  if d2 <= tolSq then
                    let
                      val () = hEnsure ()
                      val v = Array.sub (version, vi) + 1
                      val pos = !hSz
                    in
                      Array.update (version, vi, v);
                      Array.update (!heap, pos, (d2, v, vi));
                      hSz := pos + 1;
                      hUp pos
                    end
                  else ()
                end
              fun hPop () =
                let val top = Array.sub (!heap, 0) val last = !hSz - 1
                in hSz := last; if last > 0 then (Array.update (!heap, 0, Array.sub (!heap, last)); hDown 0) else (); top end

              val () =
                let fun init i = if i >= nv then () else (hPush i; init (i + 1))
                in init 0 end

              fun canRemove vi =
                let
                  val sid = Array.sub (vertSeq, vi)
                  val (_, _, isRing) = Vector.sub (seqInfo, sid)
                  val p = Array.sub (prevV, vi)
                  val n = Array.sub (nextV, vi)
                in
                  if p < 0 orelse n < 0 orelse p = n then false
                  else if isRing andalso Array.sub (seqAliveCount, sid) <= 3 then false
                  else
                    let
                      val pa = ptOf p
                      val pb = ptOf vi
                      val pc = ptOf n
                      val triBox = {
                        minX = Real.min (#x pa, Real.min (#x pb, #x pc)),
                        minY = Real.min (#y pa, Real.min (#y pb, #y pc)),
                        maxX = Real.max (#x pa, Real.max (#x pb, #x pc)),
                        maxY = Real.max (#y pa, Real.max (#y pb, #y pc))
                      }
                      val candVerts = S.queryRtreeBox (vertRtree, triBox)
                      val vertConflict =
                        List.exists (fn u =>
                          u <> p andalso u <> vi andalso u <> n andalso Array.sub (alive, u)
                          andalso pointInTriangle (ptOf u, pa, pb, pc)) candVerts
                      val pp = Array.sub (prevV, p)
                      val nn = Array.sub (nextV, n)
                      val foldBack =
                        (pp >= 0 andalso pp <> n andalso Real.== (M.orient2d (pa, pc, ptOf pp), 0.0)
                         andalso (#x (ptOf pp) - #x pa) * (#x pc - #x pa) + (#y (ptOf pp) - #y pa) * (#y pc - #y pa) > 0.0)
                        orelse
                        (nn >= 0 andalso nn <> p andalso Real.== (M.orient2d (pa, pc, ptOf nn), 0.0)
                         andalso (#x (ptOf nn) - #x pc) * (#x pa - #x pc) + (#y (ptOf nn) - #y pc) * (#y pa - #y pc) > 0.0)
                    in
                      if vertConflict orelse foldBack then false
                      else
                        let
                          val sBox = segBox (pa, pc)
                          val candSegs = S.queryRtreeBox (!segRtree, sBox)
                          val segConflict =
                            List.exists (fn u =>
                              let val w = Array.sub (nextV, u)
                              in
                                if w < 0 orelse not (Array.sub (alive, u)) then false
                                else if u = p orelse u = vi orelse w = n orelse w = p orelse w = vi orelse u = n then false
                                else segsConflict (pa, pc, ptOf u, ptOf w)
                              end) candSegs
                        in
                          not segConflict
                        end
                    end
                end

              fun loop () =
                if !hSz = 0 then ()
                else
                  let val (_, v, vi) = hPop ()
                  in
                    if not (Array.sub (alive, vi)) orelse v <> Array.sub (version, vi) then loop ()
                    else
                      if canRemove vi then
                        let
                          val sid = Array.sub (vertSeq, vi)
                          val p = Array.sub (prevV, vi)
                          val n = Array.sub (nextV, vi)
                        in
                          segRtree := S.deleteRtree (!segRtree, p, segBox (ptOf p, ptOf vi));
                          segRtree := S.deleteRtree (!segRtree, vi, segBox (ptOf vi, ptOf n));
                          segRtree := S.insertRtree (!segRtree, p, segBox (ptOf p, ptOf n));
                          Array.update (alive, vi, false);
                          Array.update (seqAliveCount, sid, Array.sub (seqAliveCount, sid) - 1);
                          Array.update (nextV, p, n);
                          Array.update (prevV, n, p);
                          hPush p;
                          hPush n;
                          loop ()
                        end
                      else loop ()
                  end
              val () = loop ()

              fun extractSeq sid =
                let
                  val (st, len, isRing) = Vector.sub (seqInfo, sid)
                  fun collect (i, acc) =
                    if i >= len then List.rev acc
                    else
                      let val vi = st + i
                      in
                        if Array.sub (alive, vi) then collect (i + 1, Vector.sub (coords, vi) :: acc)
                        else collect (i + 1, acc)
                      end
                  val pts = collect (0, [])
                in
                  if isRing then
                    case pts of
                      p0 :: _ => Vector.fromList (pts @ [p0])
                    | [] => Vector.fromList []
                  else Vector.fromList pts
                end

              val nextSid = ref 0
              fun popSeq () =
                let val sid = !nextSid
                in nextSid := sid + 1; extractSeq sid end

              fun rebuildGm gm =
                case gm of
                  G.Point p => G.Point p
                | G.MultiPoint cs => G.MultiPoint cs
                | G.LineString _ => G.LineString (popSeq ())
                | G.MultiLineString ls => G.MultiLineString (Vector.map (fn _ => popSeq ()) ls)
                | G.Polygon NONE => G.Polygon NONE
                | G.Polygon (SOME {holes, ...}) =>
                    let
                      val ext' = popSeq ()
                      val hs' = Vector.map (fn _ => popSeq ()) holes
                    in
                      G.Polygon (SOME {exterior = ext', holes = hs'})
                    end
                | G.MultiPolygon ps =>
                    G.MultiPolygon (Vector.map (fn {holes, ...} =>
                      {exterior = popSeq (), holes = Vector.map (fn _ => popSeq ()) holes}) ps)
                | G.GeometryCollection gs => G.GeometryCollection (Vector.map rebuildGm gs)
            in
              G.make (#srid g) (#dim g) (rebuildGm (#geom g))
            end
        end
    end

  (* ---- Segmentize ---- *)

  fun interpOpt (NONE, NONE, _ : real) = NONE
    | interpOpt (SOME u, SOME v, t) = SOME (u + t * (v - u))
    | interpOpt (SOME u, NONE, _) = SOME u
    | interpOpt (NONE, SOME v, _) = SOME v

  fun interpCoord (t : real, a : G.coord, b : G.coord) : G.coord =
    {x = #x a + t * (#x b - #x a),
     y = #y a + t * (#y b - #y a),
     z = interpOpt (#z a, #z b, t),
     m = interpOpt (#m a, #m b, t)}

  fun segmentizeSeq (maxLen : real, cs : G.coord vector) : G.coord vector =
    let val n = Vector.length cs
    in
      if n < 2 then cs
      else
        let
          val acc = ref [Vector.sub (cs, 0)]
          fun step i =
            if i >= n - 1 then ()
            else
              let
                val a = Vector.sub (cs, i)
                val b = Vector.sub (cs, i + 1)
                val l = Geom2d.dist (G.toGeom2dPoint a, G.toGeom2dPoint b)
              in
                if Real.isFinite l andalso l > maxLen then
                  let
                    val ratio = l / maxLen
                    val k =
                      if not (Real.isFinite ratio) orelse ratio >= 65536.0 then 65536
                      else Int.max (1, Real.ceil ratio)
                    fun add j =
                      if j > k then ()
                      else
                        let val c = if j = k then b else interpCoord (Real.fromInt j / Real.fromInt k, a, b)
                        in acc := c :: !acc; add (j + 1) end
                  in
                    add 1
                  end
                else acc := b :: !acc;
                step (i + 1)
              end
          val () = step 0
        in
          Vector.fromList (List.rev (!acc))
        end
    end

  fun segmentize (maxSegLen : real, g : G.t) : G.t =
    let
      val () =
        if not (Real.isFinite maxSegLen) orelse maxSegLen <= 0.0 then
          E.fail (E.InvalidGeometry, "segmentize maxSegLen must be finite and positive")
        else ()
      fun walk gm =
        case gm of
          G.Point p => G.Point p
        | G.MultiPoint cs => G.MultiPoint cs
        | G.LineString cs => G.LineString (segmentizeSeq (maxSegLen, cs))
        | G.MultiLineString ls => G.MultiLineString (Vector.map (fn cs => segmentizeSeq (maxSegLen, cs)) ls)
        | G.Polygon NONE => G.Polygon NONE
        | G.Polygon (SOME {exterior, holes}) =>
            G.Polygon (SOME {
              exterior = segmentizeSeq (maxSegLen, exterior),
              holes = Vector.map (fn h => segmentizeSeq (maxSegLen, h)) holes
            })
        | G.MultiPolygon ps =>
            G.MultiPolygon (Vector.map (fn {exterior, holes} =>
              {exterior = segmentizeSeq (maxSegLen, exterior),
               holes = Vector.map (fn h => segmentizeSeq (maxSegLen, h)) holes}) ps)
        | G.GeometryCollection gs => G.GeometryCollection (Vector.map walk gs)
    in
      G.make (#srid g) (#dim g) (walk (#geom g))
    end
end
