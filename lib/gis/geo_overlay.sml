(* Snap-rounded planar boolean overlays, noding, polygonization, line merging,
   splitting, snapping, and RFC 7946 antimeridian operations
   (docs/plans/lib/gis.md, M4).

   Implements: GEO_OVERLAY *)
structure GeoOverlay :> GEO_OVERLAY =
struct
  structure G = GeoGeom
  structure E = GisError
  structure L = GisLimits
  structure M = Geom2dMesh
  structure S = Geom2dSpatial
  structure T = GeoTopo

  fun checkSrid (a : G.t, b : G.t) : int option =
    case (#srid a, #srid b) of
      (NONE, s) => s
    | (s, NONE) => s
    | (SOME s1, SOME s2) =>
        if s1 = s2 then SOME s1
        else
          E.failDetail (E.InvalidCrs, "SRID mismatch",
            Int.toString s1 ^ " vs " ^ Int.toString s2)

  fun checkSridVec (gs : G.t vector) : int option =
    Vector.foldl (fn (g, acc) =>
      case (acc, #srid g) of
        (NONE, s) => s
      | (s, NONE) => s
      | (SOME s1, SOME s2) =>
          if s1 = s2 then SOME s1
          else E.failDetail (E.InvalidCrs, "SRID mismatch",
                 Int.toString s1 ^ " vs " ^ Int.toString s2)) NONE gs

  fun samePt (a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

  fun cmpPtLex (a : Geom2d.point, b : Geom2d.point) : order =
    case Real.compare (#x a, #x b) of
      EQUAL => Real.compare (#y a, #y b)
    | ord => ord

  fun checkLimits (lim : L.limits, g : G.t) : unit =
    (L.validate lim;
     L.checkCoords (lim, G.coordCount g);
     L.checkRings (lim, G.ringCount g);
     L.checkParts (lim, G.partCount g))

  fun ringToOpenPts (ring : G.coord vector) : Geom2d.point vector =
    let
      val n = Vector.length ring
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = Vector.sub (ring, i)
          in
            if G.isFiniteCoord c then
              let val p = G.toGeom2dPoint c
              in
                case acc of
                  [] => collect (i + 1, [p])
                | prev :: _ => if samePt (prev, p) then collect (i + 1, acc) else collect (i + 1, p :: acc)
              end
            else collect (i + 1, acc)
          end
      val pts = collect (0, [])
      val trimmed =
        case pts of
          first :: _ :: _ =>
            let
              fun dropLast [] = []
                | dropLast [x] = if samePt (x, first) then [] else [x]
                | dropLast (x :: xs) = x :: dropLast xs
            in
              dropLast pts
            end
        | _ => pts
    in
      Vector.fromList trimmed
    end

  fun cleanLinePts (cs : G.coord vector) : Geom2d.point vector =
    let
      val n = Vector.length cs
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = Vector.sub (cs, i)
          in
            if G.isFiniteCoord c then
              let val p = G.toGeom2dPoint c
              in
                case acc of
                  [] => collect (i + 1, [p])
                | prev :: _ => if samePt (prev, p) then collect (i + 1, acc) else collect (i + 1, p :: acc)
              end
            else collect (i + 1, acc)
          end
    in
      Vector.fromList (collect (0, []))
    end

  type decomp = {
    polys : M.polygon_with_holes list,
    lines : Geom2d.point vector list,
    pts : Geom2d.point list,
    kind : int (* 0=pt, 1=line, 2=poly, 3=gc *)
  }

  fun decompose (g : G.t) : decomp =
    let
      val polys = ref ([] : M.polygon_with_holes list)
      val lines = ref ([] : Geom2d.point vector list)
      val pts = ref ([] : Geom2d.point list)
      val k =
        case #geom g of
          G.Point _ => 0
        | G.MultiPoint _ => 0
        | G.LineString _ => 1
        | G.MultiLineString _ => 1
        | G.Polygon _ => 2
        | G.MultiPolygon _ => 2
        | G.GeometryCollection _ => 3

      fun walk gm =
        case gm of
          G.Point NONE => ()
        | G.Point (SOME c) => if G.isFiniteCoord c then pts := G.toGeom2dPoint c :: !pts else ()
        | G.LineString cs =>
            let val v = cleanLinePts cs
            in
              if Vector.length v >= 2 then lines := v :: !lines
              else if Vector.length v = 1 then pts := Vector.sub (v, 0) :: !pts
              else ()
            end
        | G.Polygon NONE => ()
        | G.Polygon (SOME {exterior, holes}) =>
            let
              val ext = ringToOpenPts exterior
              val hs = Vector.fromList (List.filter (fn h => Vector.length h >= 3)
                (Vector.foldr (fn (r, a) => ringToOpenPts r :: a) [] holes))
            in
              if Vector.length ext >= 3 then polys := {exterior = ext, holes = hs} :: !polys else ()
            end
        | G.MultiPoint cs =>
            Vector.app (fn c => if G.isFiniteCoord c then pts := G.toGeom2dPoint c :: !pts else ()) cs
        | G.MultiLineString ls => Vector.app (fn cs => walk (G.LineString cs)) ls
        | G.MultiPolygon ps => Vector.app (fn p => walk (G.Polygon (SOME p))) ps
        | G.GeometryCollection gs => Vector.app walk gs
    in
      walk (#geom g);
      {polys = List.rev (!polys), lines = List.rev (!lines), pts = List.rev (!pts), kind = k}
    end

  fun closeRing2D (pts : Geom2d.point vector) : G.coord vector =
    let val n = Vector.length pts
    in
      if n = 0 then Vector.fromList []
      else Vector.tabulate (n + 1, fn i => G.fromGeom2dPoint (Vector.sub (pts, i mod n)))
    end

  fun polyToGeomPayload ({exterior, holes} : M.polygon_with_holes) =
    {exterior = closeRing2D exterior, holes = Vector.map closeRing2D holes}

  fun shiftPt (dx : real, dy : real) (p : Geom2d.point) : Geom2d.point =
    {x = #x p + dx, y = #y p + dy}

  fun shiftPoly (dx : real, dy : real) ({exterior, holes} : M.polygon_with_holes) : M.polygon_with_holes =
    {exterior = Vector.map (shiftPt (dx, dy)) exterior,
     holes = Vector.map (Vector.map (shiftPt (dx, dy))) holes}

  fun emptyForKind (srid : int option, k : int) : G.t =
    case k of
      0 => G.make srid G.XY (G.Point NONE)
    | 1 => G.make srid G.XY (G.LineString (Vector.fromList []))
    | 2 => G.make srid G.XY (G.Polygon NONE)
    | _ => G.make srid G.XY (G.GeometryCollection (Vector.fromList []))

  fun dedupPts (pts : Geom2d.point list) : Geom2d.point list =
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

  (* ---- Line merging ---- *)

  fun mergePolylines (lines : Geom2d.point vector list) : Geom2d.point vector list =
    let
      val cleanLines = List.filter (fn v => Vector.length v >= 2) lines
    in
      case cleanLines of
        [] => []
      | _ =>
          let
            val allEnds = List.foldl (fn (v, acc) =>
              Vector.sub (v, 0) :: Vector.sub (v, Vector.length v - 1) :: acc) [] cleanLines
            val uniqVerts = Vector.fromList (dedupPts allEnds)
            val nv = Vector.length uniqVerts
            fun vidOf (p : Geom2d.point) : int =
              let
                fun bs (lo, hi) =
                  let
                    val mid = lo + (hi - lo) div 2
                    val mp = Vector.sub (uniqVerts, mid)
                  in
                    case cmpPtLex (p, mp) of
                      EQUAL => mid
                    | LESS => bs (lo, mid - 1)
                    | GREATER => bs (mid + 1, hi)
                  end
              in
                bs (0, nv - 1)
              end

            val edgeVec = Vector.fromList cleanLines
            val ne = Vector.length edgeVec
            val edgeU = Array.array (ne, 0)
            val edgeV = Array.array (ne, 0)
            val used = Array.array (ne, false)
            val adj = Array.array (nv, [] : (int * int) list) (* (eid, otherV) *)
            val deg = Array.array (nv, 0)

            val () = Vector.appi (fn (eid, v) =>
              let
                val uId = vidOf (Vector.sub (v, 0))
                val vId = vidOf (Vector.sub (v, Vector.length v - 1))
              in
                Array.update (edgeU, eid, uId);
                Array.update (edgeV, eid, vId);
                Array.update (adj, uId, (eid, vId) :: Array.sub (adj, uId));
                Array.update (adj, vId, (eid, uId) :: Array.sub (adj, vId));
                Array.update (deg, uId, Array.sub (deg, uId) + 1);
                Array.update (deg, vId, Array.sub (deg, vId) + 1)
              end) edgeVec

            fun revVec (v : 'a vector) : 'a vector =
              let val n = Vector.length v
              in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end

            val out = ref ([] : Geom2d.point vector list)

            fun tracePath (startV, startEid, nextV) =
              let
                val () = Array.update (used, startEid, true)
                fun segCoords (eid, fromV) =
                  let val v = Vector.sub (edgeVec, eid)
                  in if Array.sub (edgeU, eid) = fromV then v else revVec v end
                val accParts = ref [segCoords (startEid, startV)]
                fun walk curV =
                  if curV = startV orelse Array.sub (deg, curV) <> 2 then ()
                  else
                    case List.find (fn (eid, _) => not (Array.sub (used, eid))) (Array.sub (adj, curV)) of
                      NONE => ()
                    | SOME (eid, nxt) =>
                        (Array.update (used, eid, true);
                         accParts := segCoords (eid, curV) :: !accParts;
                         walk nxt)
                val () = walk nextV
                val parts = List.rev (!accParts)
                val mergedPts =
                  case parts of
                    [] => Vector.fromList []
                  | p0 :: ps =>
                      let
                        val init = List.rev (Vector.foldr (fn (x, a) => x :: a) [] p0)
                        val ptsRev =
                          List.foldl (fn (pv, acc) =>
                            let val m = Vector.length pv
                                fun add i a = if i >= m then a else add (i + 1) (Vector.sub (pv, i) :: a)
                            in add 1 acc end) init ps
                      in
                        Vector.fromList (List.rev ptsRev)
                      end
              in
                if Vector.length mergedPts >= 2 then out := mergedPts :: !out else ()
              end

            (* First pass: start from vertices with deg <> 2. *)
            fun passNonDeg2 v =
              if v >= nv then ()
              else
                (if Array.sub (deg, v) <> 2 then
                   List.app (fn (eid, nxt) =>
                     if not (Array.sub (used, eid)) then tracePath (v, eid, nxt) else ())
                     (Array.sub (adj, v))
                 else ();
                 passNonDeg2 (v + 1))
            val () = passNonDeg2 0

            (* Second pass: remaining closed loops of degree 2. *)
            fun passLoops eid =
              if eid >= ne then ()
              else
                (if not (Array.sub (used, eid)) then
                   tracePath (Array.sub (edgeU, eid), eid, Array.sub (edgeV, eid))
                 else ();
                 passLoops (eid + 1))
            val () = passLoops 0
          in
            List.rev (!out)
          end
    end

  fun lineMerge (g : G.t) : G.t =
    let
      val d = decompose g
      val merged = mergePolylines (#lines d)
      val gm =
        case merged of
          [] => G.LineString (Vector.fromList [])
        | [single] => G.LineString (Vector.map G.fromGeom2dPoint single)
        | many => G.MultiLineString (Vector.fromList (List.map (Vector.map G.fromGeom2dPoint) many))
    in
      G.make (#srid g) G.XY gm
    end

  (* ---- Noding ---- *)

  fun extractAllSegs (d : decomp) : (Geom2d.point * Geom2d.point) list =
    let
      val acc = ref ([] : (Geom2d.point * Geom2d.point) list)
      fun addRing r =
        let val n = Vector.length r
            fun go i = if i >= n then () else (acc := (Vector.sub (r, i), Vector.sub (r, (i + 1) mod n)) :: !acc; go (i + 1))
        in go 0 end
      val () = List.app (fn {exterior, holes} => (addRing exterior; Vector.app addRing holes)) (#polys d)
      val () = List.app (fn v =>
        let val n = Vector.length v
            fun go i = if i >= n - 1 then () else (acc := (Vector.sub (v, i), Vector.sub (v, i + 1)) :: !acc; go (i + 1))
        in go 0 end) (#lines d)
    in
      List.filter (fn (a, b) => not (samePt (a, b))) (List.rev (!acc))
    end

  fun cmpSegCanon ((a1, b1), (a2, b2)) : order =
    case cmpPtLex (a1, a2) of
      EQUAL => cmpPtLex (b1, b2)
    | ord => ord

  fun canonSeg (u : Geom2d.point, v : Geom2d.point) : Geom2d.point * Geom2d.point =
    if cmpPtLex (u, v) = LESS then (u, v) else (v, u)

  fun segInSortedVec (sv : (Geom2d.point * Geom2d.point) vector, s : Geom2d.point * Geom2d.point) : bool =
    let
      val target = canonSeg s
      fun bs (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            case cmpSegCanon (Vector.sub (sv, mid), target) of
              EQUAL => true
            | LESS => bs (mid + 1, hi)
            | GREATER => bs (lo, mid - 1)
          end
    in
      bs (0, Vector.length sv - 1)
    end

  fun nodeSegmentsWith (lim : L.limits, rawSegs : (Geom2d.point * Geom2d.point) list) : (Geom2d.point * Geom2d.point) list =
    case rawSegs of
      [] => []
    | _ =>
        let
          val nSeg = List.length rawSegs
          val _ = L.checkCoords (lim, nSeg * 2)
          val segVec = Vector.fromList rawSegs
          val ixs = M.segmentIntersections (segVec, segVec)
          val _ =
            if List.length ixs > #maxOverlayNodes lim then
              E.failDetail (E.LimitExceeded, "maxOverlayNodes exceeded",
                Int.toString (List.length ixs) ^ " > " ^ Int.toString (#maxOverlayNodes lim))
            else ()
          val perSeg = Array.array (nSeg, [] : Geom2d.point list)
          val () = List.app (fn {point, segA, segB, ...} =>
            if segA = segB then ()
            else
              (Array.update (perSeg, segA, point :: Array.sub (perSeg, segA));
               Array.update (perSeg, segB, point :: Array.sub (perSeg, segB)))) ixs
          val rawSubs = ref ([] : (Geom2d.point * Geom2d.point) list)
          val () = Vector.appi (fn (sid, (a, b)) =>
            let
              val dx = #x b - #x a
              val dy = #y b - #y a
              val sc = Real.max (Real.abs dx, Real.abs dy)
              val ux = if sc > 0.0 then dx / sc else 0.0
              val uy = if sc > 0.0 then dy / sc else 0.0
              fun projT (p : Geom2d.point) = (#x p - #x a) * ux + (#y p - #y a) * uy
              val sorted = ListSort.sort (fn (u, v) => Real.compare (projT u, projT v))
                             (a :: b :: Array.sub (perSeg, sid))
              fun emit [] = ()
                | emit [_] = ()
                | emit (u :: (rest as (v :: _))) =
                    (if not (samePt (u, v)) then
                       rawSubs := canonSeg (u, v) :: !rawSubs
                     else ();
                     emit rest)
            in
              emit sorted
            end) segVec
          val sortedSubs = ListSort.sort cmpSegCanon (!rawSubs)
          fun dedup ([], acc) = List.rev acc
            | dedup ((u, v) :: rest, acc) =
                case acc of
                  [] => dedup (rest, [(u, v)])
                | (pu, pv) :: _ =>
                    if samePt (pu, u) andalso samePt (pv, v) then dedup (rest, acc)
                    else dedup (rest, (u, v) :: acc)
        in
          dedup (sortedSubs, [])
        end

  fun nodeWith (lim : L.limits) (g : G.t) : G.t =
    let
      val () = checkLimits (lim, g)
      val d = decompose g
      val noded = nodeSegmentsWith (lim, extractAllSegs d)
      val gm =
        case noded of
          [] => G.LineString (Vector.fromList [])
        | [(a, b)] => G.LineString (Vector.fromList [G.fromGeom2dPoint a, G.fromGeom2dPoint b])
        | many =>
            G.MultiLineString (Vector.fromList (List.map (fn (a, b) =>
              Vector.fromList [G.fromGeom2dPoint a, G.fromGeom2dPoint b]) many))
    in
      G.make (#srid g) G.XY gm
    end

  fun node (g : G.t) : G.t = nodeWith L.defaults g

  (* ---- Polygonize ---- *)

  fun ringSignedArea2D (pts : Geom2d.point vector) : real =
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

  fun ringBox (pts : Geom2d.point vector) : Geom2d.box =
    let
      val p0 = Vector.sub (pts, 0)
      fun loop (i, lx, ly, hx, hy) =
        if i >= Vector.length pts then {minX = lx, minY = ly, maxX = hx, maxY = hy}
        else
          let val p = Vector.sub (pts, i)
          in loop (i + 1, Real.min (lx, #x p), Real.min (ly, #y p), Real.max (hx, #x p), Real.max (hy, #y p)) end
    in
      loop (1, #x p0, #y p0, #x p0, #y p0)
    end

  fun polygonizeSegs (lim : L.limits, rawSegs : (Geom2d.point * Geom2d.point) list) : M.polygon_with_holes list =
    let
      val noded = nodeSegmentsWith (lim, rawSegs)
    in
      case noded of
        [] => []
      | _ =>
          let
            val allPts = List.foldl (fn ((a, b), acc) => a :: b :: acc) [] noded
            val verts = Vector.fromList (dedupPts allPts)
            val nv = Vector.length verts
            fun vidOf p =
              let
                fun bs (lo, hi) =
                  let val mid = lo + (hi - lo) div 2
                      val mp = Vector.sub (verts, mid)
                  in
                    case cmpPtLex (p, mp) of EQUAL => mid | LESS => bs (lo, mid - 1) | GREATER => bs (mid + 1, hi)
                  end
              in bs (0, nv - 1) end

            val edges = Vector.fromList (List.map (fn (a, b) => (vidOf a, vidOf b)) noded)
            val ne = Vector.length edges
            val alive = Array.array (ne, true)
            val adj = Array.array (nv, [] : (int * int) list)
            val deg = Array.array (nv, 0)
            val () = Vector.appi (fn (eid, (u, v)) =>
              (Array.update (adj, u, (eid, v) :: Array.sub (adj, u));
               Array.update (adj, v, (eid, u) :: Array.sub (adj, v));
               Array.update (deg, u, Array.sub (deg, u) + 1);
               Array.update (deg, v, Array.sub (deg, v) + 1))) edges

            (* Iteratively prune degree-1 dangling edges. *)
            val q = ref ([] : int list)
            val () = Array.appi (fn (v, d) => if d = 1 then q := v :: !q else ()) deg
            fun pruneLoop () =
              case !q of
                [] => ()
              | v :: rest =>
                  (q := rest;
                   if Array.sub (deg, v) = 1 then
                     case List.find (fn (eid, _) => Array.sub (alive, eid)) (Array.sub (adj, v)) of
                       NONE => ()
                     | SOME (eid, u) =>
                         (Array.update (alive, eid, false);
                          Array.update (deg, v, Array.sub (deg, v) - 1);
                          Array.update (deg, u, Array.sub (deg, u) - 1);
                          if Array.sub (deg, u) = 1 then q := u :: !q else ();
                          pruneLoop ())
                   else pruneLoop ())
            val () = pruneLoop ()

            (* Build directed half-edges (u -> v) for surviving edges. *)
            val dirList = ref ([] : (int * int) list)
            val () = Vector.appi (fn (eid, (u, v)) =>
              if Array.sub (alive, eid) then dirList := (u, v) :: (v, u) :: !dirList else ()) edges
            val dirVec = Vector.fromList (!dirList)
            val nDir = Vector.length dirVec
          in
            if nDir = 0 then []
            else
              let
                val outArr = Array.array (nv, [] : (int * int) list)
                val used = Array.array (nDir, false)
                val () = Vector.appi (fn (did, (u, v)) =>
                  Array.update (outArr, u, (v, did) :: Array.sub (outArr, u))) dirVec

                fun cwAngleFromBack (pPrev : Geom2d.point, pCur : Geom2d.point, pNext : Geom2d.point) : real =
                  let
                    val bx = #x pPrev - #x pCur
                    val by = #y pPrev - #y pCur
                    val fx = #x pNext - #x pCur
                    val fy = #y pNext - #y pCur
                    val ang = Math.atan2 (bx * fy - by * fx, bx * fx + by * fy)
                    val ccw = if ang <= 0.0 then ang + 2.0 * Math.pi else ang
                  in
                    2.0 * Math.pi - ccw
                  end

                val rawCycles = ref ([] : int list list)
                fun traceFrom (startDid, startU, startV) =
                  let
                    val () = Array.update (used, startDid, true)
                    fun step (prevU, curV, acc, steps) =
                      if curV = startU then List.rev acc
                      else if steps > nDir then []
                      else
                        let
                          val cands = List.filter (fn (w, did) =>
                            w <> prevU andalso not (Array.sub (used, did)))
                            (Array.sub (outArr, curV))
                        in
                          case cands of
                            [] => []
                          | (w0, did0) :: tail =>
                              let
                                val pPrev = Vector.sub (verts, prevU)
                                val pCur = Vector.sub (verts, curV)
                                val ang0 = cwAngleFromBack (pPrev, pCur, Vector.sub (verts, w0))
                                val (bestW, bestDid, _) =
                                  List.foldl (fn ((w, did), best as (_, _, bAng)) =>
                                    let val a = cwAngleFromBack (pPrev, pCur, Vector.sub (verts, w))
                                    in if a < bAng then (w, did, a) else best end)
                                  (w0, did0, ang0) tail
                              in
                                Array.update (used, bestDid, true);
                                step (curV, bestW, curV :: acc, steps + 1)
                              end
                        end
                    val cyc = step (startU, startV, [startU], 0)
                  in
                    if List.length cyc >= 3 then rawCycles := cyc :: !rawCycles else ()
                  end
                val () = Vector.appi (fn (did, (u, v)) =>
                  if not (Array.sub (used, did)) then traceFrom (did, u, v) else ()) dirVec

                (* Split pinched cycles and classify CCW exteriors vs CW holes. *)
                val stackPos = Array.array (nv, ~1)
                val simpleCycles = ref ([] : int list list)
                fun splitPinched cyc =
                  let
                    val stk = ref ([] : int list)
                    val depth = ref 0
                    fun clear [] = () | clear (v :: vs) = (Array.update (stackPos, v, ~1); clear vs)
                    fun popUntil (tPos, acc) =
                      if !depth <= tPos then acc
                      else
                        let val top = hd (!stk)
                        in stk := tl (!stk); depth := !depth - 1; Array.update (stackPos, top, ~1); popUntil (tPos, top :: acc) end
                    fun walk [] =
                          let val rem = List.rev (!stk)
                          in clear rem; if List.length rem >= 3 then simpleCycles := rem :: !simpleCycles else () end
                      | walk (v :: vs) =
                          let val p = Array.sub (stackPos, v)
                          in
                            if p >= 0 then
                              let val subCyc = v :: popUntil (p + 1, [])
                              in if List.length subCyc >= 3 then simpleCycles := subCyc :: !simpleCycles else (); walk vs end
                            else (Array.update (stackPos, v, !depth); stk := v :: !stk; depth := !depth + 1; walk vs)
                          end
                  in walk cyc end
                val () = List.app splitPinched (!rawCycles)

                val exts = ref ([] : (Geom2d.point vector * real * Geom2d.box) list)
                val holes = ref ([] : (Geom2d.point vector * real * Geom2d.box) list)
                val () = List.app (fn idCyc =>
                  let
                    val pts = Vector.fromList (List.map (fn id => Vector.sub (verts, id)) idCyc)
                    val area = ringSignedArea2D pts
                    val bx = ringBox pts
                  in
                    if area > 1.0e~15 then exts := (pts, area, bx) :: !exts
                    else if area < ~1.0e~15 then holes := (pts, Real.abs area, bx) :: !holes
                    else ()
                  end) (!simpleCycles)

                val extVec = Vector.fromList (!exts)
                val nExt = Vector.length extVec
              in
                if nExt = 0 then []
                else
                  let
                    val holesForExt = Array.array (nExt, [] : Geom2d.point vector list)
                    val () = List.app (fn (hVec, hArea, _) =>
                      let
                        val a = Vector.sub (hVec, 0)
                        val b = Vector.sub (hVec, 1)
                        val testPt = Geom2d.pt (0.5 * (#x a + #x b), 0.5 * (#y a + #y b))
                        fun findBest (ei, bestOpt) =
                          if ei >= nExt then bestOpt
                          else
                            let val (eVec, eArea, eBox) = Vector.sub (extVec, ei)
                            in
                              if eArea <= hArea orelse not (Geom2d.containsPoint (eBox, testPt)) then
                                findBest (ei + 1, bestOpt)
                              else
                                case M.pointInPolygonWithHoles ({exterior = eVec, holes = Vector.fromList []}, testPt) of
                                  M.Outside => findBest (ei + 1, bestOpt)
                                | _ =>
                                    (case bestOpt of
                                       NONE => findBest (ei + 1, SOME (ei, eArea))
                                     | SOME (_, bArea) =>
                                         if eArea < bArea then findBest (ei + 1, SOME (ei, eArea))
                                         else findBest (ei + 1, bestOpt))
                            end
                      in
                        case findBest (0, NONE) of
                          SOME (ei, _) => Array.update (holesForExt, ei, hVec :: Array.sub (holesForExt, ei))
                        | NONE => ()
                      end) (!holes)
                  in
                    List.tabulate (nExt, fn i => {
                      exterior = #1 (Vector.sub (extVec, i)),
                      holes = Vector.fromList (List.rev (Array.sub (holesForExt, i)))
                    })
                  end
              end
          end
    end

  fun polygonizeWith (lim : L.limits) (gs : G.t vector) : G.t =
    let
      val srid = checkSridVec gs
      val segs = ref ([] : (Geom2d.point * Geom2d.point) list)
      val () = Vector.app (fn g =>
        (checkLimits (lim, g);
         segs := extractAllSegs (decompose g) @ !segs)) gs
      val polys = polygonizeSegs (lim, !segs)
      val gm =
        case polys of
          [] => G.MultiPolygon (Vector.fromList [])
        | [p] => G.Polygon (SOME (polyToGeomPayload p))
        | ps => G.MultiPolygon (Vector.fromList (List.map polyToGeomPayload ps))
    in
      G.make srid G.XY gm
    end

  fun polygonize (gs : G.t vector) : G.t = polygonizeWith L.defaults gs

  (* ---- General Planar Boolean Overlays ---- *)

  fun pointOnSegExact (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (M.orient2d (a, b, p), 0.0)
    andalso #x p >= Real.min (#x a, #x b)
    andalso #x p <= Real.max (#x a, #x b)
    andalso #y p >= Real.min (#y a, #y b)
    andalso #y p <= Real.max (#y a, #y b)

  fun pointInPolys (polys : M.polygon_with_holes list, p : Geom2d.point) : M.pip_result =
    let
      fun go ([], best) = best
        | go (poly :: rest, best) =
            case M.pointInPolygonWithHoles (poly, p) of
              M.Inside => M.Inside
            | M.Boundary => go (rest, M.Boundary)
            | M.Outside => go (rest, best)
    in
      go (polys, M.Outside)
    end

  fun pointOnLines (lines : Geom2d.point vector list, p : Geom2d.point) : bool =
    List.exists (fn v =>
      let val n = Vector.length v
          fun go i = i < n - 1 andalso (pointOnSegExact (p, Vector.sub (v, i), Vector.sub (v, i + 1)) orelse go (i + 1))
      in go 0 end) lines

  fun splitSegsAgainstSegs (lim : L.limits, targetSegs : (Geom2d.point * Geom2d.point) list,
                            otherSegs : (Geom2d.point * Geom2d.point) list)
      : (Geom2d.point * Geom2d.point) list =
    let
      val tNonZero = List.filter (fn (a, b) => not (samePt (a, b))) targetSegs
    in
      case tNonZero of
        [] => []
      | _ =>
          let
            val nT = List.length tNonZero
            val tVec = Vector.fromList tNonZero
            val oVec = Vector.fromList otherSegs
            val selfIxs = M.segmentIntersections (tVec, tVec)
            val crossIxs = if Vector.length oVec > 0 then M.segmentIntersections (tVec, oVec) else []
            val _ =
              if List.length selfIxs + List.length crossIxs > #maxOverlayNodes lim then
                E.fail (E.LimitExceeded, "maxOverlayNodes exceeded")
              else ()
            val perSeg = Array.array (nT, [] : Geom2d.point list)
            val () = List.app (fn {point, segA, segB, ...} =>
              if segA = segB then ()
              else
                (Array.update (perSeg, segA, point :: Array.sub (perSeg, segA));
                 Array.update (perSeg, segB, point :: Array.sub (perSeg, segB)))) selfIxs
            val () = List.app (fn {point, segA, ...} =>
              Array.update (perSeg, segA, point :: Array.sub (perSeg, segA))) crossIxs
            val subs = ref ([] : (Geom2d.point * Geom2d.point) list)
            val () = Vector.appi (fn (sid, (a, b)) =>
              let
                val dx = #x b - #x a
                val dy = #y b - #y a
                val sc = Real.max (Real.abs dx, Real.abs dy)
                val ux = if sc > 0.0 then dx / sc else 0.0
                val uy = if sc > 0.0 then dy / sc else 0.0
                fun projT (p : Geom2d.point) = (#x p - #x a) * ux + (#y p - #y a) * uy
                val sorted = ListSort.sort (fn (u, v) => Real.compare (projT u, projT v))
                               (a :: b :: Array.sub (perSeg, sid))
                fun emit [] = ()
                  | emit [_] = ()
                  | emit (u :: (rest as (v :: _))) =
                      (if not (samePt (u, v)) then
                         subs := canonSeg (u, v) :: !subs
                       else ();
                       emit rest)
              in
                emit sorted
              end) tVec
            val sorted = ListSort.sort cmpSegCanon (!subs)
            fun dedup ([], acc) = List.rev acc
              | dedup ((u, v) :: rest, acc) =
                  case acc of
                    [] => dedup (rest, [(u, v)])
                  | (pu, pv) :: _ => if samePt (pu, u) andalso samePt (pv, v) then dedup (rest, acc)
                                     else dedup (rest, (u, v) :: acc)
          in
            dedup (sorted, [])
          end
    end

  fun segsToPolylines (segs : (Geom2d.point * Geom2d.point) list) : Geom2d.point vector list =
    mergePolylines (List.map (fn (a, b) => Vector.fromList [a, b]) segs)

  fun segsOfPolys (polys : M.polygon_with_holes list) : (Geom2d.point * Geom2d.point) list =
    let
      val acc = ref ([] : (Geom2d.point * Geom2d.point) list)
      fun addR r =
        let val n = Vector.length r
            fun go i = if i >= n then () else (acc := (Vector.sub (r, i), Vector.sub (r, (i + 1) mod n)) :: !acc; go (i + 1))
        in go 0 end
      val () = List.app (fn {exterior, holes} => (addR exterior; Vector.app addR holes)) polys
    in
      List.filter (fn (a, b) => not (samePt (a, b))) (!acc)
    end

  fun segsOfLines (lines : Geom2d.point vector list) : (Geom2d.point * Geom2d.point) list =
    let
      val acc = ref ([] : (Geom2d.point * Geom2d.point) list)
      val () = List.app (fn v =>
        let val n = Vector.length v
            fun go i = if i >= n - 1 then () else (acc := (Vector.sub (v, i), Vector.sub (v, i + 1)) :: !acc; go (i + 1))
        in go 0 end) lines
    in
      List.filter (fn (a, b) => not (samePt (a, b))) (!acc)
    end

  fun assembleOverlay (srid : int option, emptyKind : int,
                       polys : M.polygon_with_holes list,
                       lines : Geom2d.point vector list,
                       pts : Geom2d.point list) : G.t =
    let
      val nP = List.length polys
      val nL = List.length lines
      val nPt = List.length pts
    in
      if nP = 0 andalso nL = 0 andalso nPt = 0 then emptyForKind (srid, emptyKind)
      else if nL = 0 andalso nPt = 0 then
        (case polys of
           [p] => G.make srid G.XY (G.Polygon (SOME (polyToGeomPayload p)))
         | ps => G.make srid G.XY (G.MultiPolygon (Vector.fromList (List.map polyToGeomPayload ps))))
      else if nP = 0 andalso nPt = 0 then
        (case lines of
           [l] => G.make srid G.XY (G.LineString (Vector.map G.fromGeom2dPoint l))
         | ls => G.make srid G.XY (G.MultiLineString (Vector.fromList (List.map (Vector.map G.fromGeom2dPoint) ls))))
      else if nP = 0 andalso nL = 0 then
        (case pts of
           [p] => G.make srid G.XY (G.Point (SOME (G.fromGeom2dPoint p)))
         | ps => G.make srid G.XY (G.MultiPoint (Vector.fromList (List.map G.fromGeom2dPoint ps))))
      else
        let
          val gPolys = List.map (fn p => G.Polygon (SOME (polyToGeomPayload p))) polys
          val gLines = List.map (fn l => G.LineString (Vector.map G.fromGeom2dPoint l)) lines
          val gPts = List.map (fn p => G.Point (SOME (G.fromGeom2dPoint p))) pts
        in
          G.make srid G.XY (G.GeometryCollection (Vector.fromList (gPolys @ gLines @ gPts)))
        end
    end

  fun unionWith (lim : L.limits) (a : G.t, b : G.t) : G.t =
    let
      val srid = checkSrid (a, b)
      val () = (checkLimits (lim, a); checkLimits (lim, b))
      val da = decompose a
      val db = decompose b
      val emptyKind = if #kind da = #kind db then #kind da else 3
      val pOut =
        case (#polys da, #polys db) of
          ([], []) => []
        | (pa, pb) => M.polygonUnion (pa, pb)
      val allLines = #lines da @ #lines db
      val pSegs = segsOfPolys pOut
      val lOut =
        if List.null allLines then []
        else
          let
            val lAllSegs = segsOfLines allLines
            val subs = splitSegsAgainstSegs (lim, lAllSegs, pSegs)
            val pOutSubsVec =
              if List.null pSegs then Vector.fromList []
              else Vector.fromList (splitSegsAgainstSegs (lim, pSegs, lAllSegs))
            val kept = List.filter (fn s as (u, v) =>
              not (segInSortedVec (pOutSubsVec, s))
              andalso
              let val mid = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
              in case pointInPolys (pOut, mid) of M.Outside => true | _ => false end) subs
          in
            segsToPolylines kept
          end
      val ptOut =
        List.filter (fn p =>
          (case pointInPolys (pOut, p) of M.Outside => true | _ => false)
          andalso not (pointOnLines (lOut, p))) (dedupPts (#pts da @ #pts db))
    in
      assembleOverlay (srid, emptyKind, pOut, lOut, ptOut)
    end

  fun union (a, b) = unionWith L.defaults (a, b)

  fun intersectionWith (lim : L.limits) (a : G.t, b : G.t) : G.t =
    let
      val srid = checkSrid (a, b)
      val () = (checkLimits (lim, a); checkLimits (lim, b))
      val da = decompose a
      val db = decompose b
      val emptyKind = Int.min (#kind da, #kind db)
    in
      case (G.envelope a, G.envelope b) of
        (SOME ea, SOME eb) =>
          if not (G.bboxIntersects (ea, eb)) then emptyForKind (srid, emptyKind)
          else
            let
              val pOut =
                case (#polys da, #polys db) of
                  ([], _) => []
                | (_, []) => []
                | (pa, pb) => M.polygonIntersect (pa, pb)
              val pOutSegs = segsOfPolys pOut
              val lSegsA = segsOfLines (#lines da)
              val lSegsB = segsOfLines (#lines db)
              val pSegsA = segsOfPolys (#polys da)
              val pSegsB = segsOfPolys (#polys db)
              val segsA = lSegsA @ pSegsA
              val segsB = lSegsB @ pSegsB
              val lineSegs =
                let
                  val lSubsA = splitSegsAgainstSegs (lim, lSegsA, segsB)
                  val lSubsB = splitSegsAgainstSegs (lim, lSegsB, segsA)
                  val pSubsA =
                    if List.null pSegsA orelse List.null segsB then []
                    else splitSegsAgainstSegs (lim, pSegsA, segsB)
                  val pSubsB =
                    if List.null pSegsB orelse List.null segsA then []
                    else splitSegsAgainstSegs (lim, pSegsB, segsA)
                  val lSubsAVec = Vector.fromList lSubsA
                  val lSubsBVec = Vector.fromList lSubsB
                  val pSubsAVec = Vector.fromList pSubsA
                  val pSubsBVec = Vector.fromList pSubsB
                  val pOutSubsVec =
                    if List.null pOutSegs then Vector.fromList []
                    else Vector.fromList (splitSegsAgainstSegs (lim, pOutSegs, segsA @ segsB))
                  val keptLA = List.filter (fn s as (u, v) =>
                    segInSortedVec (lSubsBVec, s)
                    orelse segInSortedVec (pSubsBVec, s)
                    orelse
                    let val m = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
                    in case pointInPolys (#polys db, m) of M.Outside => false | _ => true end) lSubsA
                  val keptLB = List.filter (fn s as (u, v) =>
                    segInSortedVec (lSubsAVec, s)
                    orelse segInSortedVec (pSubsAVec, s)
                    orelse
                    let val m = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
                    in case pointInPolys (#polys da, m) of M.Outside => false | _ => true end) lSubsB
                  val keptPB = List.filter (fn s =>
                    segInSortedVec (pSubsBVec, s)
                    andalso not (segInSortedVec (pOutSubsVec, s))) pSubsA
                  val raw = keptLA @ keptLB @ keptPB
                  val dedupRaw =
                    let
                      val canon = List.map canonSeg raw
                      val sorted = ListSort.sort cmpSegCanon canon
                      fun go ([], acc) = List.rev acc
                        | go ((u, v) :: rest, acc) =
                            case acc of
                              [] => go (rest, [(u, v)])
                            | (pu, pv) :: _ =>
                                if samePt (pu, u) andalso samePt (pv, v) then go (rest, acc)
                                else go (rest, (u, v) :: acc)
                    in
                      go (sorted, [])
                    end
                  val filtered = List.filter (fn s as (u, v) =>
                    not (segInSortedVec (pOutSubsVec, s))
                    andalso
                    let val m = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
                    in
                      case pointInPolys (pOut, m) of M.Outside => true | _ => false
                    end) dedupRaw
                in
                  segsToPolylines filtered
                end

              val candPts = ref ([] : Geom2d.point list)
              val () = List.app (fn p =>
                if (case pointInPolys (#polys db, p) of M.Outside => false | _ => true)
                   orelse pointOnLines (#lines db, p)
                   orelse List.exists (fn q => samePt (p, q)) (#pts db)
                then candPts := p :: !candPts else ()) (#pts da)
              val () = List.app (fn p =>
                if (case pointInPolys (#polys da, p) of M.Outside => false | _ => true)
                   orelse pointOnLines (#lines da, p)
                then candPts := p :: !candPts else ()) (#pts db)
              val () =
                if not (List.null segsA) andalso not (List.null segsB) then
                  let val ixs = M.segmentIntersections (Vector.fromList segsA, Vector.fromList segsB)
                  in List.app (fn ix => candPts := #point ix :: !candPts) ixs end
                else ()
              val ptOut =
                List.filter (fn p =>
                  (case pointInPolys (pOut, p) of M.Outside => true | _ => false)
                  andalso not (pointOnLines (lineSegs, p))) (dedupPts (!candPts))
            in
              assembleOverlay (srid, emptyKind, pOut, lineSegs, ptOut)
            end
      | _ => emptyForKind (srid, emptyKind)
    end

  fun intersection (a, b) = intersectionWith L.defaults (a, b)

  fun differenceWith (lim : L.limits) (a : G.t, b : G.t) : G.t =
    let
      val srid = checkSrid (a, b)
      val () = (checkLimits (lim, a); checkLimits (lim, b))
      val da = decompose a
      val db = decompose b
      val emptyKind = #kind da
      val pOut =
        case (#polys da, #polys db) of
          ([], _) => []
        | (pa, []) => pa
        | (pa, pb) => M.polygonDiff (pa, pb)
      val lSegsA = segsOfLines (#lines da)
      val lSegsB = segsOfLines (#lines db)
      val pSegsB = segsOfPolys (#polys db)
      val segsB = lSegsB @ pSegsB
      val lOut =
        if List.null lSegsA then []
        else
          let
            val subs = splitSegsAgainstSegs (lim, lSegsA, segsB)
            val bSubsVec =
              if List.null segsB then Vector.fromList []
              else Vector.fromList (splitSegsAgainstSegs (lim, segsB, lSegsA))
            val kept = List.filter (fn s as (u, v) =>
              not (segInSortedVec (bSubsVec, s))
              andalso
              let val m = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
              in
                case pointInPolys (#polys db, m) of M.Outside => true | _ => false
              end) subs
          in
            segsToPolylines kept
          end
      val ptOut =
        List.filter (fn p =>
          (case pointInPolys (#polys db, p) of M.Outside => true | _ => false)
          andalso not (pointOnLines (#lines db, p))
          andalso not (List.exists (fn q => samePt (p, q)) (#pts db))) (dedupPts (#pts da))
    in
      assembleOverlay (srid, emptyKind, pOut, lOut, ptOut)
    end

  fun difference (a, b) = differenceWith L.defaults (a, b)

  fun symDifferenceWith (lim : L.limits) (a : G.t, b : G.t) : G.t =
    let
      val srid = checkSrid (a, b)
      val () = (checkLimits (lim, a); checkLimits (lim, b))
      val da = decompose a
      val db = decompose b
      val emptyKind = if #kind da = #kind db then #kind da else 3
      val pOut =
        case (#polys da, #polys db) of
          ([], []) => []
        | (pa, []) => pa
        | ([], pb) => pb
        | (pa, pb) => M.polygonXor (pa, pb)
      val lSegsA = segsOfLines (#lines da)
      val lSegsB = segsOfLines (#lines db)
      val pSegsA = segsOfPolys (#polys da)
      val pSegsB = segsOfPolys (#polys db)
      val segsA = lSegsA @ pSegsA
      val segsB = lSegsB @ pSegsB
      val lOut =
        if List.null lSegsA andalso List.null lSegsB then []
        else
          let
            val lSubsA = splitSegsAgainstSegs (lim, lSegsA, segsB)
            val lSubsB = splitSegsAgainstSegs (lim, lSegsB, segsA)
            val aAllSubsVec =
              if List.null segsA orelse List.null lSegsB then Vector.fromList []
              else Vector.fromList (splitSegsAgainstSegs (lim, segsA, lSegsB))
            val bAllSubsVec =
              if List.null segsB orelse List.null lSegsA then Vector.fromList []
              else Vector.fromList (splitSegsAgainstSegs (lim, segsB, lSegsA))
            val subsA = List.filter (fn s as (u, v) =>
              not (segInSortedVec (bAllSubsVec, s))
              andalso
              let val m = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
              in case pointInPolys (#polys db, m) of M.Outside => true | _ => false end) lSubsA
            val subsB = List.filter (fn s as (u, v) =>
              not (segInSortedVec (aAllSubsVec, s))
              andalso
              let val m = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
              in case pointInPolys (#polys da, m) of M.Outside => true | _ => false end) lSubsB
          in
            segsToPolylines (subsA @ subsB)
          end
      val ptOut =
        let
          val inA = List.filter (fn p =>
            (case pointInPolys (#polys db, p) of M.Outside => true | _ => false)
            andalso not (pointOnLines (#lines db, p))
            andalso not (List.exists (fn q => samePt (p, q)) (#pts db))) (#pts da)
          val inB = List.filter (fn p =>
            (case pointInPolys (#polys da, p) of M.Outside => true | _ => false)
            andalso not (pointOnLines (#lines da, p))
            andalso not (List.exists (fn q => samePt (p, q)) (#pts da))) (#pts db)
        in
          List.filter (fn p =>
            (case pointInPolys (pOut, p) of M.Outside => true | _ => false)
            andalso not (pointOnLines (lOut, p))) (dedupPts (inA @ inB))
        end
    in
      assembleOverlay (srid, emptyKind, pOut, lOut, ptOut)
    end

  fun symDifference (a, b) = symDifferenceWith L.defaults (a, b)

  fun dissolveSingle (lim : L.limits) (g : G.t) : G.t =
    case #geom g of
      G.MultiPolygon _ => unionWith lim (g, G.make (#srid g) G.XY (G.Polygon NONE))
    | G.MultiLineString _ => unionWith lim (g, G.make (#srid g) G.XY (G.LineString (Vector.fromList [])))
    | G.GeometryCollection _ => unionWith lim (g, G.make (#srid g) G.XY (G.GeometryCollection (Vector.fromList [])))
    | _ => g

  fun cascadedUnionWith (lim : L.limits) (gs : G.t vector) : G.t =
    let
      val srid = checkSridVec gs
      val nonEmpty = ref ([] : (real * real * G.t) list)
      val () = Vector.app (fn g =>
        (checkLimits (lim, g);
         if not (G.isEmpty g) then
           case G.envelope g of
             SOME b => nonEmpty := (0.5 * (#minX b + #maxX b), 0.5 * (#minY b + #maxY b), g) :: !nonEmpty
           | NONE => ()
         else ())) gs
      val sorted = Vector.fromList (List.map #3 (ListSort.sort (fn ((x1, y1, _), (x2, y2, _)) =>
        case Real.compare (x1, x2) of EQUAL => Real.compare (y1, y2) | ord => ord) (!nonEmpty)))
      val n = Vector.length sorted
      fun mergeRange (lo, hi) =
        if lo + 1 = hi then Vector.sub (sorted, lo)
        else
          let val mid = lo + (hi - lo) div 2
          in unionWith lim (mergeRange (lo, mid), mergeRange (mid, hi)) end
    in
      if n = 0 then G.make srid G.XY (G.Polygon NONE)
      else if n = 1 then dissolveSingle lim (Vector.sub (sorted, 0))
      else mergeRange (0, n)
    end

  fun cascadedUnion gs = cascadedUnionWith L.defaults gs

  fun unaryUnionWith (lim : L.limits) (gs : G.t vector) : G.t =
    cascadedUnionWith lim gs

  fun unaryUnion gs = unaryUnionWith L.defaults gs

  (* ---- Clip by rectangle ---- *)

  fun clipSegRect (rect : G.bbox, a : Geom2d.point, b : Geom2d.point) : (Geom2d.point * Geom2d.point) option =
    let
      val dx = #x b - #x a
      val dy = #y b - #y a
      fun clipTest (p, q, t0, t1) =
        if Real.== (p, 0.0) then
          if q < 0.0 then NONE else SOME (t0, t1)
        else
          let val r = q / p
          in
            if p < 0.0 then
              if r > t1 then NONE else SOME (Real.max (t0, r), t1)
            else
              if r < t0 then NONE else SOME (t0, Real.min (t1, r))
          end
    in
      case clipTest (~dx, #x a - #minX rect, 0.0, 1.0) of
        NONE => NONE
      | SOME (t0, t1) =>
          (case clipTest (dx, #maxX rect - #x a, t0, t1) of
             NONE => NONE
           | SOME (t0', t1') =>
               (case clipTest (~dy, #y a - #minY rect, t0', t1') of
                  NONE => NONE
                | SOME (t0'', t1'') =>
                    (case clipTest (dy, #maxY rect - #y a, t0'', t1'') of
                       NONE => NONE
                     | SOME (u0, u1) =>
                         if u0 > u1 then NONE
                         else SOME (Geom2d.pt (#x a + u0 * dx, #y a + u0 * dy),
                                    Geom2d.pt (#x a + u1 * dx, #y a + u1 * dy)))))
    end

  fun clipByRect (rect : G.bbox, g : G.t) : G.t =
    if not (Real.isFinite (#minX rect) andalso Real.isFinite (#minY rect)
            andalso Real.isFinite (#maxX rect) andalso Real.isFinite (#maxY rect))
       orelse #minX rect > #maxX rect orelse #minY rect > #maxY rect then
      E.fail (E.InvalidGeometry, "Invalid clip rectangle")
    else
      let
        val d = decompose g
        val srid = #srid g
      in
        case G.envelope g of
          NONE => emptyForKind (srid, #kind d)
        | SOME eb =>
            if not (G.bboxIntersects (rect, eb)) then emptyForKind (srid, #kind d)
            else if G.bboxContains (rect, eb) then g
            else
              let
                val rectPoly = {
                  exterior = Vector.fromList [
                    Geom2d.pt (#minX rect, #minY rect),
                    Geom2d.pt (#maxX rect, #minY rect),
                    Geom2d.pt (#maxX rect, #maxY rect),
                    Geom2d.pt (#minX rect, #maxY rect)
                  ],
                  holes = Vector.fromList []
                }
                val pOut =
                  if List.null (#polys d) then []
                  else M.polygonIntersect (#polys d, [rectPoly])
                val lSegs =
                  List.foldr (fn (v, acc) =>
                    let val n = Vector.length v
                        fun go (i, a) =
                          if i >= n - 1 then a
                          else
                            case clipSegRect (rect, Vector.sub (v, i), Vector.sub (v, i + 1)) of
                              NONE => go (i + 1, a)
                            | SOME s => if samePt (#1 s, #2 s) then go (i + 1, a) else go (i + 1, s :: a)
                    in go (0, acc) end) [] (#lines d)
                val lOut = segsToPolylines lSegs
                val ptOut = List.filter (fn p => G.bboxContainsCoord (rect, G.fromGeom2dPoint p)) (#pts d)
              in
                assembleOverlay (srid, #kind d, pOut, lOut, ptOut)
              end
      end

  (* ---- Snap ---- *)

  fun snap (tol : real, g : G.t, target : G.t) : G.t =
    let
      val _ = checkSrid (g, target)
      val _ =
        if not (Real.isFinite tol) orelse tol < 0.0 then
          E.fail (E.InvalidGeometry, "snap tolerance must be non-negative")
        else ()
    in
      if Real.== (tol, 0.0) orelse G.isEmpty target then g
      else
        let
          val targetPts = Vector.fromList (List.map G.toGeom2dPoint
            (List.filter G.isFiniteCoord (Vector.foldr (op ::) [] (G.toPoints target))))
          val nTarget = Vector.length targetPts
          val tolSq = tol * tol
          val rtreeOpt =
            if nTarget > 64 then
              SOME (S.bulkLoadRtree (Vector.tabulate (nTarget, fn i =>
                let val tp = Vector.sub (targetPts, i)
                in (i, {minX = #x tp, minY = #y tp, maxX = #x tp, maxY = #y tp}) end)))
            else NONE

          fun snapCoord (c : G.coord) : G.coord =
            if not (G.isFiniteCoord c) then c
            else
              let
                val p = G.toGeom2dPoint c
                val best = ref (NONE : (Geom2d.point * real) option)
                fun tryTp (tp : Geom2d.point) =
                  let val d2 = (#x tp - #x p) * (#x tp - #x p) + (#y tp - #y p) * (#y tp - #y p)
                  in
                    if d2 <= tolSq then
                      case !best of
                        NONE => best := SOME (tp, d2)
                      | SOME (_, bd) => if d2 < bd then best := SOME (tp, d2) else ()
                    else ()
                  end
                val () =
                  case rtreeOpt of
                    SOME rt =>
                      List.app (fn idx => tryTp (Vector.sub (targetPts, idx)))
                        (S.queryRtreePoint (rt, p, tol))
                  | NONE => Vector.app tryTp targetPts
              in
                case !best of
                  NONE => c
                | SOME (tp, _) => {x = #x tp, y = #y tp, z = #z c, m = #m c}
              end

          fun snapSeq (isRing : bool) (cs : G.coord vector) : G.coord vector =
            let
              val n = Vector.length cs
            in
              if n = 0 then cs
              else
                let
                  val snappedVerts = Vector.map snapCoord cs
                  (* Insert target vertices within tol of segment interiors. *)
                  val out = ref ([] : G.coord list)
                  fun pushC (c, acc) =
                    case acc of
                      [] => [c]
                    | prev :: _ => if Real.== (#x prev, #x c) andalso Real.== (#y prev, #y c) then acc else c :: acc
                  fun processSegs i =
                    if i >= n - 1 then ()
                    else
                      let
                        val a = Vector.sub (snappedVerts, i)
                        val b = Vector.sub (snappedVerts, i + 1)
                        val pa = G.toGeom2dPoint a
                        val pb = G.toGeom2dPoint b
                        val dx = #x pb - #x pa
                        val dy = #y pb - #y pa
                        val sc = Real.max (Real.abs dx, Real.abs dy)
                        val mids = ref ([] : (real * G.coord) list)
                        fun tryMidTp (tp : Geom2d.point) =
                          let
                            val sdx = dx / sc
                            val sdy = dy / sc
                            val sl2 = sdx * sdx + sdy * sdy
                            val d2 = Geom2d.pointToSegDistSq (tp, pa, pb)
                            val t = (((#x tp - #x pa) / sc) * sdx + ((#y tp - #y pa) / sc) * sdy) / sl2
                          in
                            if d2 <= tolSq andalso t > 1.0e~9 andalso t < 1.0 - 1.0e~9 then
                              mids := (t, G.fromGeom2dPoint tp) :: !mids
                            else ()
                          end
                        val () =
                          if G.isFiniteCoord a andalso G.isFiniteCoord b
                             andalso Real.isFinite sc andalso sc > 1.0e~30 then
                            case rtreeOpt of
                              SOME rt =>
                                let
                                  val sb = Geom2d.padBox tol {
                                    minX = Real.min (#x pa, #x pb), minY = Real.min (#y pa, #y pb),
                                    maxX = Real.max (#x pa, #x pb), maxY = Real.max (#y pa, #y pb)
                                  }
                                in
                                  List.app (fn idx => tryMidTp (Vector.sub (targetPts, idx)))
                                    (S.queryRtreeBox (rt, sb))
                                end
                            | NONE => Vector.app tryMidTp targetPts
                          else ()
                        val sortedMids = ListSort.sort (fn ((t1, _), (t2, _)) => Real.compare (t1, t2)) (!mids)
                      in
                        out := pushC (a, !out);
                        List.app (fn (_, mc) => out := pushC (mc, !out)) sortedMids;
                        processSegs (i + 1)
                      end
                  val () = processSegs 0
                  val () = if n >= 1 then out := pushC (Vector.sub (snappedVerts, n - 1), !out) else ()
                  val res = List.rev (!out)
                in
                  if isRing andalso List.length res >= 2 then
                    let val first = hd res val last = List.last res
                    in
                      if Real.== (#x first, #x last) andalso Real.== (#y first, #y last) then
                        Vector.fromList res
                      else Vector.fromList (res @ [first])
                    end
                  else Vector.fromList res
                end
            end

          fun walk gm =
            case gm of
              G.Point NONE => G.Point NONE
            | G.Point (SOME c) => G.Point (SOME (snapCoord c))
            | G.LineString cs => G.LineString (snapSeq false cs)
            | G.Polygon NONE => G.Polygon NONE
            | G.Polygon (SOME {exterior, holes}) =>
                G.Polygon (SOME {exterior = snapSeq true exterior, holes = Vector.map (snapSeq true) holes})
            | G.MultiPoint cs => G.MultiPoint (Vector.map snapCoord cs)
            | G.MultiLineString ls => G.MultiLineString (Vector.map (snapSeq false) ls)
            | G.MultiPolygon ps =>
                G.MultiPolygon (Vector.map (fn {exterior, holes} =>
                  {exterior = snapSeq true exterior, holes = Vector.map (snapSeq true) holes}) ps)
            | G.GeometryCollection gs => G.GeometryCollection (Vector.map walk gs)
        in
          G.make (#srid g) (#dim g) (walk (#geom g))
        end
    end

  (* ---- Split by line ---- *)

  fun splitByLine (g : G.t, blade : G.t) : G.t =
    let
      val srid = checkSrid (g, blade)
      val dg = decompose g
      val db = decompose blade
      val bladeSegs = segsOfLines (#lines db) @ segsOfPolys (#polys db)
    in
      if List.null bladeSegs then g
      else
        let
          val polysOut =
            List.foldr (fn (poly, acc) =>
              let
                val polySegs = segsOfPolys [poly]
                val faces = polygonizeSegs (L.defaults, polySegs @ bladeSegs)
                val kept = List.filter (fn f =>
                  let val fg = G.polygon (polyToGeomPayload f)
                  in
                    case T.pointOnSurface fg of
                      NONE => false
                    | SOME c =>
                        (case M.pointInPolygonWithHoles (poly, G.toGeom2dPoint c) of
                           M.Inside => true
                         | _ => false)
                  end) faces
              in
                kept @ acc
              end) [] (#polys dg)

          val linesOut =
            if List.null (#lines dg) then []
            else
              let
                val oVec = Vector.fromList bladeSegs
                val splitLines = ref ([] : Geom2d.point vector list)
                val () = List.app (fn v =>
                  let
                    val n = Vector.length v
                    val cur = ref [Vector.sub (v, 0)]
                    fun flush () =
                      let val pts = List.rev (!cur)
                      in if List.length pts >= 2 then splitLines := Vector.fromList pts :: !splitLines else () end
                    fun step i =
                      if i >= n - 1 then flush ()
                      else
                        let
                          val a = Vector.sub (v, i)
                          val b = Vector.sub (v, i + 1)
                          val ixs = M.segmentIntersections (Vector.fromList [(a, b)], oVec)
                          val dx = #x b - #x a
                          val dy = #y b - #y a
                          val sc = Real.max (Real.abs dx, Real.abs dy)
                          val ux = if sc > 0.0 then dx / sc else 0.0
                          val uy = if sc > 0.0 then dy / sc else 0.0
                          fun projT p = (#x p - #x a) * ux + (#y p - #y a) * uy
                          val rawSplitPts = ListSort.sort (fn (u, w) => Real.compare (projT u, projT w))
                                              (List.map #point ixs)
                          fun dedupSplits ([], acc) = List.rev acc
                            | dedupSplits (p :: ps, acc) =
                                case acc of
                                  [] => dedupSplits (ps, [p])
                                | prev :: _ => if samePt (prev, p) then dedupSplits (ps, acc) else dedupSplits (ps, p :: acc)
                          val splitPts = dedupSplits (rawSplitPts, [])
                          fun processSplits [] = cur := b :: !cur
                            | processSplits (sp :: rest) =
                                if samePt (sp, a) then processSplits rest
                                else if samePt (sp, b) then (cur := b :: !cur; flush (); cur := [b])
                                else (cur := sp :: !cur; flush (); cur := [sp]; processSplits rest)
                        in
                          processSplits splitPts;
                          step (i + 1)
                        end
                  in
                    step 0
                  end) (#lines dg)
              in
                List.rev (!splitLines)
              end

          val ptOut = #pts dg
        in
          if List.length polysOut > 1 then
            let
              val gPolys = List.map (fn p => G.Polygon (SOME (polyToGeomPayload p))) polysOut
              val gLines = List.map (fn l => G.LineString (Vector.map G.fromGeom2dPoint l)) linesOut
              val gPts = List.map (fn p => G.Point (SOME (G.fromGeom2dPoint p))) ptOut
            in
              G.make srid G.XY (G.GeometryCollection (Vector.fromList (gPolys @ gLines @ gPts)))
            end
          else
            assembleOverlay (srid, #kind dg, polysOut, linesOut, ptOut)
        end
    end

  (* ---- RFC 7946 Antimeridian cutting and wrapping ---- *)

  fun wrapLon (x : real) : real =
    if not (Real.isFinite x) then x
    else if x >= ~180.0 andalso x <= 180.0 then x
    else
      let
        val m = Real.rem (x + 180.0, 360.0)
        val r = if m < 0.0 then m + 360.0 else m
        val v = r - 180.0
      in
        if Real.== (v, ~180.0) andalso x > 0.0 then 180.0 else v
      end

  fun cutLineAntimeridian (cs : G.coord vector) : G.coord vector list =
    let
      val n = Vector.length cs
    in
      if n < 2 then [cs]
      else
        let
          val parts = ref ([] : G.coord list list)
          val cur = ref [Vector.sub (cs, 0)]
          fun pushC c =
            case !cur of
              prev :: _ => if G.coordEqual (prev, c) then () else cur := c :: !cur
            | [] => cur := [c]
          fun flush () =
            let val ps = List.rev (!cur)
            in if List.length ps >= 2 then parts := ps :: !parts else () end
          fun interpOpt (NONE, NONE, _ : real) = NONE
            | interpOpt (SOME u, SOME v, t) = SOME (u + t * (v - u))
            | interpOpt (SOME u, NONE, _) = SOME u
            | interpOpt (NONE, SOME v, _) = SOME v
          fun step i =
            if i >= n - 1 then flush ()
            else
              let
                val a = Vector.sub (cs, i)
                val b = Vector.sub (cs, i + 1)
                val x1 = wrapLon (#x a)
                val x2 = wrapLon (#x b)
                val dx = x2 - x1
              in
                if Real.abs dx > 180.0 then
                  let
                    val (exitX, enterX, adjX2) =
                      if dx > 180.0 then (~180.0, 180.0, x2 - 360.0)
                      else (180.0, ~180.0, x2 + 360.0)
                    val span = adjX2 - x1
                    val t = if Real.abs span <= 1.0e~12 then 0.5 else (exitX - x1) / span
                    val yCut = #y a + t * (#y b - #y a)
                    val zCut = interpOpt (#z a, #z b, t)
                    val mCut = interpOpt (#m a, #m b, t)
                    val cExit = {x = exitX, y = yCut, z = zCut, m = mCut}
                    val cEnter = {x = enterX, y = yCut, z = zCut, m = mCut}
                    val cNext = {x = x2, y = #y b, z = #z b, m = #m b}
                  in
                    pushC cExit;
                    flush ();
                    cur := (if G.coordEqual (cEnter, cNext) then [cEnter] else [cNext, cEnter])
                  end
                else pushC b;
                step (i + 1)
              end
          val () = step 0
        in
          List.map Vector.fromList (List.rev (!parts))
        end
    end

  fun unwrapRingOpen (ring : G.coord vector) : Geom2d.point vector * real =
    let
      val openPts = ringToOpenPts ring
      val n = Vector.length openPts
    in
      if n = 0 then (openPts, 0.0)
      else
        let
          val arr = Array.array (n, Geom2d.origin)
          val p0 = Vector.sub (openPts, 0)
          val x0 = wrapLon (#x p0)
          val () = Array.update (arr, 0, Geom2d.pt (x0, #y p0))
          fun go i =
            if i >= n then ()
            else
              let
                val prev = Array.sub (arr, i - 1)
                val p = Vector.sub (openPts, i)
                val rawX = wrapLon (#x p)
                val k = Real.round ((#x prev - rawX) / 360.0)
                val ux = rawX + 360.0 * Real.fromInt k
                val _ =
                  if not (Real.isFinite ux) orelse Real.abs (ux - x0) > 64.0 * 360.0 then
                    E.fail (E.LimitExceeded, "antimeridian unwrapped ring span exceeds limit")
                  else ()
              in
                Array.update (arr, i, Geom2d.pt (ux, #y p));
                go (i + 1)
              end
          val () = go 1
          val lastPt = Array.sub (arr, n - 1)
          val kClose = Real.round ((#x lastPt - x0) / 360.0)
          val closeX = x0 + 360.0 * Real.fromInt kClose
          val totalDx = closeX - x0
        in
          (Vector.tabulate (n, fn i => Array.sub (arr, i)), totalDx)
        end
    end

  fun subdivideLongRingEdges (pts : Geom2d.point vector) : Geom2d.point vector =
    let
      val n = Vector.length pts
    in
      if n < 2 then pts
      else
        let
          fun emitEdge (a : Geom2d.point, b : Geom2d.point, acc) =
            let val dx = #x b - #x a
            in
              if Real.abs dx > 180.0 then
                let
                  val ratio = Real.abs dx / 180.0
                  val _ =
                    if not (Real.isFinite ratio) orelse ratio > 1024.0 then
                      E.fail (E.LimitExceeded, "antimeridian longitude span exceeds limit")
                    else ()
                  val k = Int.max (2, Real.ceil ratio)
                  fun addSub (j, a0) =
                    if j >= k then a0
                    else
                      let
                        val t = Real.fromInt j / Real.fromInt k
                        val p = Geom2d.pt (#x a + t * dx, #y a + t * (#y b - #y a))
                      in
                        addSub (j + 1, p :: a0)
                      end
                in
                  addSub (1, a :: acc)
                end
              else a :: acc
            end
          fun loop (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, (i + 1) mod n)
              in
                loop (i + 1, emitEdge (a, b, acc))
              end
        in
          Vector.fromList (loop (0, []))
        end
    end

  fun subdivideLongPolyEdges ({exterior, holes} : M.polygon_with_holes) : M.polygon_with_holes =
    {exterior = subdivideLongRingEdges exterior,
     holes = Vector.map subdivideLongRingEdges holes}

  fun sliceUnwrappedPolys (uPoly : M.polygon_with_holes) : M.polygon_with_holes list =
    let
      val uExt = #exterior uPoly
      val minX = Vector.foldl (fn (p, m) => Real.min (m, #x p)) Real.posInf uExt
      val maxX = Vector.foldl (fn (p, m) => Real.max (m, #x p)) Real.negInf uExt
      val minY = Vector.foldl (fn (p, m) => Real.min (m, #y p)) Real.posInf uExt - 1.0
      val maxY = Vector.foldl (fn (p, m) => Real.max (m, #y p)) Real.negInf uExt + 1.0
    in
      if minX >= ~180.0 andalso maxX <= 180.0 then [subdivideLongPolyEdges uPoly]
      else
        let
          val spanK = (maxX - minX) / 360.0
          val _ =
            if not (Real.isFinite minX) orelse not (Real.isFinite maxX)
               orelse not (Real.isFinite spanK) orelse spanK > 64.0
               orelse Real.abs minX > 1.0e8 orelse Real.abs maxX > 1.0e8 then
              E.fail (E.LimitExceeded, "antimeridian unwrapped polygon span exceeds limit")
            else ()
          val kMin = Real.floor ((minX + 180.0) / 360.0)
          val kMax = Real.floor ((maxX + 180.0) / 360.0)
          val pieces = ref ([] : M.polygon_with_holes list)
          fun sliceK k =
            if k > kMax then ()
            else
              let
                val offset = 360.0 * Real.fromInt k
                val rectPoly = {
                  exterior = Vector.fromList [
                    Geom2d.pt (~180.0 + offset, minY),
                    Geom2d.pt (180.0 + offset, minY),
                    Geom2d.pt (180.0 + offset, maxY),
                    Geom2d.pt (~180.0 + offset, maxY)
                  ],
                  holes = Vector.fromList []
                }
                val clipped = M.polygonIntersect ([uPoly], [rectPoly])
                val shifted = List.map (shiftPoly (~offset, 0.0)) clipped
              in
                pieces := shifted @ !pieces;
                sliceK (k + 1)
              end
          val () = sliceK kMin
          val merged =
            case !pieces of
              [] => []
            | [p] => [p]
            | ps => M.polygonUnion (ps, [])
        in
          List.map subdivideLongPolyEdges merged
        end
    end

  fun isAlreadyPlanarFullSpanRing (openPts : Geom2d.point vector) : bool =
    let
      val n = Vector.length openPts
    in
      if n < 3 then false
      else
        let
          val allInRange = Vector.all (fn p => #x p >= ~180.0 andalso #x p <= 180.0) openPts
          val hasInteriorLon = Vector.exists (fn p => #x p > ~170.0 andalso #x p < 170.0) openPts
          val minY = Vector.foldl (fn (p, m) => Real.min (m, #y p)) Real.posInf openPts
          val maxY = Vector.foldl (fn (p, m) => Real.max (m, #y p)) Real.negInf openPts
          fun isFull360Boundary (a : Geom2d.point, b : Geom2d.point) =
            Real.abs (#x a) >= 180.0 - 1.0e~6 andalso Real.abs (#x b) >= 180.0 - 1.0e~6
          fun isPolarSkirt (a : Geom2d.point, b : Geom2d.point) =
            let
              val lx = Real.min (#x a, #x b)
              val hx = Real.max (#x a, #x b)
              val bridges = lx <= ~179.5 andalso hx >= 179.5
              val atSouth = minY <= ~84.5 andalso maxY > minY + 1.0 andalso Real.max (#y a, #y b) <= minY + 1.0
              val atNorth = maxY >= 84.5 andalso maxY > minY + 1.0 andalso Real.min (#y a, #y b) >= maxY - 1.0
            in
              bridges andalso hasInteriorLon andalso (atSouth orelse atNorth)
            end
          fun checkEdges (i, skirtCount) =
            if i >= n then true
            else
              let
                val a = Vector.sub (openPts, i)
                val b = Vector.sub (openPts, (i + 1) mod n)
              in
                if Real.abs (#x b - #x a) > 180.0 then
                  if isFull360Boundary (a, b) then checkEdges (i + 1, skirtCount)
                  else if skirtCount = 0 andalso isPolarSkirt (a, b) then checkEdges (i + 1, 1)
                  else false
                else checkEdges (i + 1, skirtCount)
              end
        in
          allInRange andalso checkEdges (0, 0)
        end
    end

  fun closePolarRingViaPole (openPts : Geom2d.point vector, totalDx : real) : Geom2d.point vector =
    let
      val n = Vector.length openPts
      val meanY =
        if n = 0 then 0.0
        else Vector.foldl (fn (p, s) => s + #y p) 0.0 openPts / Real.fromInt n
      val yPole = if meanY < 0.0 then ~90.0 else 90.0
      val p0 = Vector.sub (openPts, 0)
      val pLast = Vector.sub (openPts, n - 1)
      val xStart = #x p0
      val xEnd = xStart + totalDx
      val closePt = Geom2d.pt (xEnd, #y p0)
      val poleEnd = Geom2d.pt (xEnd, yPole)
      val poleStart = Geom2d.pt (xStart, yPole)
      val baseList = Vector.foldr (op ::) [] openPts
      val withClose =
        if samePt (pLast, closePt) then baseList @ [poleEnd, poleStart]
        else baseList @ [closePt, poleEnd, poleStart]
    in
      Vector.fromList withClose
    end

  fun cutPolyAntimeridian ({exterior, holes} : M.polygon_with_holes) : M.polygon_with_holes list =
    if isAlreadyPlanarFullSpanRing exterior then
      [subdivideLongPolyEdges {exterior = exterior, holes = holes}]
    else
      let
        val extCoords = closeRing2D exterior
        val (uExt0, totalDx) = unwrapRingOpen extCoords
        val uHoles = Vector.map (fn h => #1 (unwrapRingOpen (closeRing2D h))) holes
      in
        if Real.abs totalDx > 180.0 then
          let
            val polarExt = closePolarRingViaPole (uExt0, totalDx)
          in
            sliceUnwrappedPolys {exterior = polarExt, holes = uHoles}
          end
        else
          sliceUnwrappedPolys {exterior = uExt0, holes = uHoles}
      end

  fun cutAntimeridian (g : G.t) : G.t =
    let
      val srid = #srid g
      fun cutGeom gm =
        case gm of
          G.Point p => G.Point p
        | G.LineString cs =>
            (case cutLineAntimeridian cs of
               [single] => G.LineString single
             | many => G.MultiLineString (Vector.fromList many))
        | G.Polygon NONE => G.Polygon NONE
        | G.Polygon (SOME {exterior, holes}) =>
            let
              val ext = ringToOpenPts exterior
              val hs = Vector.fromList (List.filter (fn h => Vector.length h >= 3)
                (Vector.foldr (fn (r, a) => ringToOpenPts r :: a) [] holes))
              val res = cutPolyAntimeridian {exterior = ext, holes = hs}
            in
              case res of
                [] => G.Polygon NONE
              | [p] => G.Polygon (SOME (polyToGeomPayload p))
              | ps => G.MultiPolygon (Vector.fromList (List.map polyToGeomPayload ps))
            end
        | G.MultiPoint cs => G.MultiPoint cs
        | G.MultiLineString ls =>
            let val allParts = Vector.foldr (fn (cs, acc) => cutLineAntimeridian cs @ acc) [] ls
            in G.MultiLineString (Vector.fromList allParts) end
        | G.MultiPolygon ps =>
            let
              val allPolys =
                Vector.foldr (fn ({exterior, holes}, acc) =>
                  let
                    val ext = ringToOpenPts exterior
                    val hs = Vector.fromList (List.filter (fn h => Vector.length h >= 3)
                      (Vector.foldr (fn (r, a) => ringToOpenPts r :: a) [] holes))
                  in
                    cutPolyAntimeridian {exterior = ext, holes = hs} @ acc
                  end) [] ps
            in
              G.MultiPolygon (Vector.fromList (List.map polyToGeomPayload allPolys))
            end
        | G.GeometryCollection gs => G.GeometryCollection (Vector.map cutGeom gs)
    in
      G.make srid (#dim g) (cutGeom (#geom g))
    end

  fun wrapAntimeridian (g : G.t) : G.t =
    let
      val cut = cutAntimeridian g
    in
      G.transformCoords (fn c => {x = wrapLon (#x c), y = #y c, z = #z c, m = #m c}) cut
    end
end
