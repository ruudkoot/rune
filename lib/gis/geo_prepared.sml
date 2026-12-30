(* Indexed prepared geometry for fast O(log n) 1-to-many topological predicates
   and distance queries over GeoGeom.t (docs/plans/lib/gis.md, M4).

   Implements: GEO_PREPARED *)
structure GeoPrepared :> GEO_PREPARED =
struct
  structure G = GeoGeom
  structure E = GisError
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

  fun samePt (a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

  fun pointOnSegExact (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    if samePt (p, a) orelse samePt (p, b) then true
    else
      #x p >= Real.min (#x a, #x b) andalso #x p <= Real.max (#x a, #x b)
      andalso #y p >= Real.min (#y a, #y b) andalso #y p <= Real.max (#y a, #y b)
      andalso Real.== (M.orient2d (a, b, p), 0.0)

  fun boxOfSegs (segs : (Geom2d.point * Geom2d.point) vector) : Geom2d.box =
    let
      val (p0, _) = Vector.sub (segs, 0)
      fun loop (i, lx, ly, hx, hy) =
        if i >= Vector.length segs then {minX = lx, minY = ly, maxX = hx, maxY = hy}
        else
          let val (a, b) = Vector.sub (segs, i)
          in
            loop (i + 1,
              Real.min (lx, Real.min (#x a, #x b)),
              Real.min (ly, Real.min (#y a, #y b)),
              Real.max (hx, Real.max (#x a, #x b)),
              Real.max (hy, Real.max (#y a, #y b)))
          end
    in
      loop (0, #x p0, #y p0, #x p0, #y p0)
    end

  type mono_chain = {
    box : Geom2d.box,
    segs : (Geom2d.point * Geom2d.point) vector,
    isPoly : bool
  }

  (* Decompose a segment list into X/Y-monotone chains of at most 8 segments. *)
  fun buildMonotoneChains (segs : (Geom2d.point * Geom2d.point) list, isPoly : bool) : mono_chain list =
    case segs of
      [] => []
    | _ =>
        let
          fun dirSign d = if d > 0.0 then 1 else if d < 0.0 then ~1 else 0
          fun segDirs (a : Geom2d.point, b : Geom2d.point) =
            (dirSign (#x b - #x a), dirSign (#y b - #y a))
          fun compat (d1, d2) = d1 = 0 orelse d2 = 0 orelse d1 = d2
          fun split ([], cur, _, _, cnt, acc) =
                let val ch = List.rev cur
                in
                  if List.null ch then List.rev acc
                  else
                    let val sv = Vector.fromList ch
                    in List.rev ({box = boxOfSegs sv, segs = sv, isPoly = isPoly} :: acc) end
                end
            | split (s :: rest, cur, dx, dy, cnt, acc) =
                let val (sdx, sdy) = segDirs s
                in
                  if cnt = 0 then
                    split (rest, [s], sdx, sdy, 1, acc)
                  else if cnt < 8 andalso compat (dx, sdx) andalso compat (dy, sdy) then
                    let
                      val dx' = if dx = 0 then sdx else dx
                      val dy' = if dy = 0 then sdy else dy
                    in
                      split (rest, s :: cur, dx', dy', cnt + 1, acc)
                    end
                  else
                    let
                      val sv = Vector.fromList (List.rev cur)
                      val mc = {box = boxOfSegs sv, segs = sv, isPoly = isPoly}
                    in
                      split (rest, [s], sdx, sdy, 1, mc :: acc)
                    end
                end
        in
          split (segs, [], 0, 0, 0, [])
        end

  type ring_index = {
    box : Geom2d.box,
    chains : mono_chain vector,
    rtree : S.rtree,
    verts : Geom2d.point vector
  }

  fun buildRingIndex (pts : Geom2d.point vector) : ring_index option =
    let val n = Vector.length pts
    in
      if n < 3 then NONE
      else
        let
          val segs = List.tabulate (n, fn i => (Vector.sub (pts, i), Vector.sub (pts, (i + 1) mod n)))
          val nonZeroSegs = List.filter (fn (a, b) => not (samePt (a, b))) segs
        in
          case nonZeroSegs of
            [] => NONE
          | _ =>
              let
                val chs = Vector.fromList (buildMonotoneChains (nonZeroSegs, true))
                val rtree = S.bulkLoadRtree (Vector.tabulate (Vector.length chs, fn i =>
                  (i, #box (Vector.sub (chs, i)))))
                val bx = case S.rtreeBounds rtree of
                           Geom2d.Box b => b
                         | Geom2d.EmptyBox => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
              in
                SOME {box = bx, chains = chs, rtree = rtree, verts = pts}
              end
        end
    end

  fun ringPipFast (ri : ring_index, q : Geom2d.point) : M.pip_result =
    if not (Geom2d.isFinitePoint q) orelse not (Geom2d.containsPoint (#box ri, q)) then
      M.Outside
    else
      let
        val nearIds = S.queryRtreePoint (#rtree ri, q, 0.0)
        val onBnd =
          List.exists (fn cid =>
            let val sv = #segs (Vector.sub (#chains ri, cid))
            in
              Vector.exists (fn (a, b) => pointOnSegExact (q, a, b)) sv
            end) nearIds
      in
        if onBnd then M.Boundary
        else
          let
            val qy = #y q
            val rayBox = {
              minX = #x q, minY = qy,
              maxX = #maxX (#box ri) + 1.0, maxY = qy
            }
            val candIds = S.queryRtreeBox (#rtree ri, rayBox)
            val wn =
              List.foldl (fn (cid, acc) =>
                let val sv = #segs (Vector.sub (#chains ri, cid))
                in
                  Vector.foldl (fn ((a, b), w) =>
                    if #y a <= qy then
                      if #y b > qy andalso M.orient2d (a, b, q) > 0.0 then w + 1 else w
                    else
                      if #y b <= qy andalso M.orient2d (a, b, q) < 0.0 then w - 1 else w)
                  acc sv
                end) 0 candIds
          in
            if wn <> 0 then M.Inside else M.Outside
          end
      end

  type poly_index = {
    ext : ring_index,
    holes : ring_index vector
  }

  fun polyPipFast (pi : poly_index, q : Geom2d.point) : M.pip_result =
    case ringPipFast (#ext pi, q) of
      M.Outside => M.Outside
    | M.Boundary => M.Boundary
    | M.Inside =>
        let
          val nh = Vector.length (#holes pi)
          fun loop i =
            if i >= nh then M.Inside
            else
              case ringPipFast (Vector.sub (#holes pi, i), q) of
                M.Inside => M.Outside
              | M.Boundary => M.Boundary
              | M.Outside => loop (i + 1)
        in
          loop 0
        end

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

  type t = {
    geom : G.t,
    isEmpty : bool,
    isCollection : bool,
    env : G.bbox option,
    polys : poly_index vector,
    lines : Geom2d.point vector list,
    pts : Geom2d.point vector,
    ptsRtree : S.rtree,
    chains : mono_chain vector,
    chainRtree : S.rtree
  }

  fun prepare (g : G.t) : t =
    let
      val polysAcc = ref ([] : poly_index list)
      val linesAcc = ref ([] : Geom2d.point vector list)
      val ptsAcc = ref ([] : Geom2d.point list)
      val chainsAcc = ref ([] : mono_chain list)
      val hasGC = ref false

      fun addPoly {exterior, holes} =
        case buildRingIndex (ringToOpenPts exterior) of
          NONE => ()
        | SOME extIdx =>
            let
              val holeList =
                Vector.foldr (fn (r, acc) =>
                  case buildRingIndex (ringToOpenPts r) of
                    NONE => acc
                  | SOME hi => hi :: acc) [] holes
              val holeVec = Vector.fromList holeList
              val () = Vector.app (fn mc => chainsAcc := mc :: !chainsAcc) (#chains extIdx)
              val () = Vector.app (fn hi =>
                Vector.app (fn mc => chainsAcc := mc :: !chainsAcc) (#chains hi)) holeVec
            in
              polysAcc := {ext = extIdx, holes = holeVec} :: !polysAcc
            end

      fun addLine cs =
        let val v = cleanLinePts cs
            val n = Vector.length v
        in
          if n >= 2 then
            let
              val segs = List.tabulate (n - 1, fn i => (Vector.sub (v, i), Vector.sub (v, i + 1)))
              val chs = buildMonotoneChains (segs, false)
            in
              linesAcc := v :: !linesAcc;
              chainsAcc := chs @ !chainsAcc
            end
          else if n = 1 then
            ptsAcc := Vector.sub (v, 0) :: !ptsAcc
          else ()
        end

      fun walk gm =
        case gm of
          G.Point NONE => ()
        | G.Point (SOME c) => if G.isFiniteCoord c then ptsAcc := G.toGeom2dPoint c :: !ptsAcc else ()
        | G.LineString cs => addLine cs
        | G.Polygon NONE => ()
        | G.Polygon (SOME p) => addPoly p
        | G.MultiPoint cs =>
            Vector.app (fn c => if G.isFiniteCoord c then ptsAcc := G.toGeom2dPoint c :: !ptsAcc else ()) cs
        | G.MultiLineString ls => Vector.app addLine ls
        | G.MultiPolygon ps => Vector.app addPoly ps
        | G.GeometryCollection gs => (hasGC := true; Vector.app walk gs)

      val () = walk (#geom g)
      val ptsVec = Vector.fromList (List.rev (!ptsAcc))
      val ptsRtree = S.bulkLoadRtree (Vector.tabulate (Vector.length ptsVec, fn i =>
        let val p = Vector.sub (ptsVec, i)
        in (i, {minX = #x p, minY = #y p, maxX = #x p, maxY = #y p}) end))
      val chVec = Vector.fromList (List.rev (!chainsAcc))
      val chRtree = S.bulkLoadRtree (Vector.tabulate (Vector.length chVec, fn i =>
        (i, #box (Vector.sub (chVec, i)))))
    in
      {geom = g,
       isEmpty = G.isEmpty g,
       isCollection = !hasGC,
       env = G.envelope g,
       polys = Vector.fromList (List.rev (!polysAcc)),
       lines = List.rev (!linesAcc),
       pts = ptsVec,
       ptsRtree = ptsRtree,
       chains = chVec,
       chainRtree = chRtree}
    end

  fun geometry (p : t) : G.t = #geom p

  fun pointIntersects (p : t, q : Geom2d.point) : bool =
    let
      val hitPt =
        List.exists (fn idx => samePt (q, Vector.sub (#pts p, idx)))
          (S.queryRtreePoint (#ptsRtree p, q, 0.0))
      val hitChain =
        not hitPt andalso
        List.exists (fn cid =>
          let val sv = #segs (Vector.sub (#chains p, cid))
          in Vector.exists (fn (a, b) => pointOnSegExact (q, a, b)) sv end)
          (S.queryRtreePoint (#chainRtree p, q, 0.0))
      val hitPoly =
        not hitPt andalso not hitChain andalso
        Vector.exists (fn pi =>
          case polyPipFast (pi, q) of M.Outside => false | _ => true) (#polys p)
    in
      hitPt orelse hitChain orelse hitPoly
    end

  fun segIntersectsPrep (p : t, (a, b) : Geom2d.point * Geom2d.point) : bool =
    let
      val sb = {
        minX = Real.min (#x a, #x b), minY = Real.min (#y a, #y b),
        maxX = Real.max (#x a, #x b), maxY = Real.max (#y a, #y b)
      }
      val candChains = S.queryRtreeBox (#chainRtree p, sb)
      val crossSeg =
        List.exists (fn cid =>
          let
            val sv = #segs (Vector.sub (#chains p, cid))
            val ixs = M.segmentIntersections (Vector.fromList [(a, b)], sv)
          in
            not (List.null ixs)
          end) candChains
    in
      crossSeg orelse
      not (List.null (List.filter (fn idx =>
        pointOnSegExact (Vector.sub (#pts p, idx), a, b)) (S.queryRtreeBox (#ptsRtree p, sb))))
    end

  fun extractSegsAndReps (g : G.t) : (Geom2d.point * Geom2d.point) list * Geom2d.point list * M.polygon_with_holes list * bool =
    let
      val segs = ref ([] : (Geom2d.point * Geom2d.point) list)
      val reps = ref ([] : Geom2d.point list)
      val polys = ref ([] : M.polygon_with_holes list)
      val isGC = ref false
      fun walk gm =
        case gm of
          G.Point NONE => ()
        | G.Point (SOME c) => if G.isFiniteCoord c then reps := G.toGeom2dPoint c :: !reps else ()
        | G.LineString cs =>
            let val v = cleanLinePts cs
                val n = Vector.length v
            in
              if n >= 1 then reps := Vector.sub (v, 0) :: !reps else ();
              let fun go i = if i >= n - 1 then () else (segs := (Vector.sub (v, i), Vector.sub (v, i + 1)) :: !segs; go (i + 1))
              in go 0 end
            end
        | G.Polygon NONE => ()
        | G.Polygon (SOME {exterior, holes}) =>
            let
              val ext = ringToOpenPts exterior
              val hs = Vector.fromList (List.filter (fn h => Vector.length h >= 3)
                (Vector.foldr (fn (r, a) => ringToOpenPts r :: a) [] holes))
            in
              if Vector.length ext >= 3 then
                (polys := {exterior = ext, holes = hs} :: !polys;
                 reps := Vector.sub (ext, 0) :: !reps;
                 let val n = Vector.length ext
                     fun go i = if i >= n then () else (segs := (Vector.sub (ext, i), Vector.sub (ext, (i + 1) mod n)) :: !segs; go (i + 1))
                 in go 0 end;
                 Vector.app (fn h =>
                   let val m = Vector.length h
                       fun go i = if i >= m then () else (segs := (Vector.sub (h, i), Vector.sub (h, (i + 1) mod m)) :: !segs; go (i + 1))
                   in go 0 end) hs)
              else ()
            end
        | G.MultiPoint cs =>
            Vector.app (fn c => if G.isFiniteCoord c then reps := G.toGeom2dPoint c :: !reps else ()) cs
        | G.MultiLineString ls => Vector.app (fn cs => walk (G.LineString cs)) ls
        | G.MultiPolygon ps => Vector.app (fn p => walk (G.Polygon (SOME p))) ps
        | G.GeometryCollection gs => (isGC := true; Vector.app walk gs)
      val () = walk (#geom g)
    in
      (!segs, !reps, !polys, !isGC)
    end

  fun intersects (p : t, b : G.t) : bool =
    let
      val _ = checkSrid (#geom p, b)
    in
      if #isEmpty p orelse G.isEmpty b then false
      else
        case (#env p, G.envelope b) of
          (SOME ea, SOME eb) =>
            if not (G.bboxIntersects (ea, eb)) then false
            else
              (case #geom b of
                 G.Point (SOME c) =>
                   if G.isFiniteCoord c then pointIntersects (p, G.toGeom2dPoint c) else false
               | G.MultiPoint cs =>
                   Vector.exists (fn c => G.isFiniteCoord c andalso pointIntersects (p, G.toGeom2dPoint c)) cs
               | _ =>
                   let
                     val (segsB, repsB, polysB, _) = extractSegsAndReps b
                   in
                     if List.exists (fn s => segIntersectsPrep (p, s)) segsB then true
                     else if List.exists (fn q => pointIntersects (p, q)) repsB then true
                     else if not (List.null polysB) then
                       let
                         val repHit =
                           Vector.exists (fn pi =>
                             let val pt = Vector.sub (#verts (#ext pi), 0)
                             in List.exists (fn pb =>
                               case M.pointInPolygonWithHoles (pb, pt) of M.Outside => false | _ => true) polysB
                             end) (#polys p)
                           orelse List.exists (fn v =>
                             let val pt = Vector.sub (v, 0)
                             in List.exists (fn pb =>
                               case M.pointInPolygonWithHoles (pb, pt) of M.Outside => false | _ => true) polysB
                             end) (#lines p)
                           orelse Vector.exists (fn pt =>
                             List.exists (fn pb =>
                               case M.pointInPolygonWithHoles (pb, pt) of M.Outside => false | _ => true) polysB) (#pts p)
                       in
                         repHit
                       end
                     else false
                   end)
        | _ => false
    end

  fun disjoint (p : t, b : G.t) : bool = not (intersects (p, b))

  fun splitSegAgainstPrep (p : t, (a, b) : Geom2d.point * Geom2d.point)
      : (Geom2d.point * bool) list * (Geom2d.point * Geom2d.point) list =
    let
      val sb = {
        minX = Real.min (#x a, #x b), minY = Real.min (#y a, #y b),
        maxX = Real.max (#x a, #x b), maxY = Real.max (#y a, #y b)
      }
      val cands = S.queryRtreeBox (#chainRtree p, sb)
      val dx = #x b - #x a
      val dy = #y b - #y a
      val sc = Real.max (Real.abs dx, Real.abs dy)
      val ux = if sc > 0.0 then dx / sc else 0.0
      val uy = if sc > 0.0 then dy / sc else 0.0
      fun projT (pt : Geom2d.point) = (#x pt - #x a) * ux + (#y pt - #y a) * uy
      val splits = ref [(a, false), (b, false)]
      val colEdges = ref ([] : (Geom2d.point * Geom2d.point) list)
      val () = List.app (fn cid =>
        let
          val sv = #segs (Vector.sub (#chains p, cid))
          val () = Vector.app (fn (e0, e1) =>
            if Real.== (M.orient2d (e0, e1, a), 0.0)
               andalso Real.== (M.orient2d (e0, e1, b), 0.0) then
              colEdges := (e0, e1) :: !colEdges
            else ()) sv
          val ixs = M.segmentIntersections (Vector.fromList [(a, b)], sv)
        in
          List.app (fn ix => splits := (#point ix, true) :: !splits) ixs
        end) cands
      val sorted = ListSort.sort (fn ((u, _), (v, _)) => Real.compare (projT u, projT v)) (!splits)
      fun dedup ([], acc) = List.rev acc
        | dedup ((x, bx) :: xs, acc) =
            case acc of
              [] => dedup (xs, [(x, bx)])
            | (prev, bp) :: tail =>
                if samePt (prev, x) then dedup (xs, (prev, bp orelse bx) :: tail)
                else dedup (xs, (x, bx) :: acc)
    in
      (dedup (sorted, []), !colEdges)
    end

  fun segCoveredByPoly (p : t, pi : poly_index, (a, b) : Geom2d.point * Geom2d.point) : bool * bool =
    let
      val (pts, colEdges) = splitSegAgainstPrep (p, (a, b))
      fun onColEdge (mid : Geom2d.point) : bool =
        List.exists (fn (e0, e1) =>
          #x mid >= Real.min (#x e0, #x e1) andalso #x mid <= Real.max (#x e0, #x e1)
          andalso #y mid >= Real.min (#y e0, #y e1) andalso #y mid <= Real.max (#y e0, #y e1)) colEdges
      fun check ([], hasIn) = (true, hasIn)
        | check ([(pt, onBnd)], hasIn) =
            if onBnd then (true, hasIn)
            else
              (case polyPipFast (pi, pt) of
                 M.Outside => (false, hasIn)
               | M.Boundary => (true, hasIn)
               | M.Inside => (true, true))
        | check ((u, onBndU) :: (rest as ((v, _) :: _)), hasIn) =
            let
              val mid = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
              val okU =
                onBndU orelse
                (case polyPipFast (pi, u) of M.Outside => false | _ => true)
            in
              if not okU then (false, hasIn)
              else if onColEdge mid then check (rest, hasIn)
              else
                case polyPipFast (pi, mid) of
                  M.Outside => (false, hasIn)
                | M.Boundary => check (rest, hasIn)
                | M.Inside => check (rest, true)
            end
    in
      check (pts, false)
    end

  fun noHoleExposed (pi : poly_index, pb : M.polygon_with_holes) : bool =
    let
      val nh = Vector.length (#holes pi)
      fun checkHole i =
        if i >= nh then true
        else
          let
            val h = Vector.sub (#holes pi, i)
            val vs = #verts h
            val nv = Vector.length vs
          in
            if nv < 3 then checkHole (i + 1)
            else
              let
                val anyVertIn =
                  Vector.exists (fn hv =>
                    case M.pointInPolygonWithHoles (pb, hv) of
                      M.Inside => true
                    | _ => false) vs
              in
                if anyVertIn then false
                else
                  let
                    val closed = Vector.tabulate (nv + 1, fn k =>
                      G.fromGeom2dPoint (Vector.sub (vs, k mod nv)))
                    val hPoly = G.polygon {exterior = closed, holes = Vector.fromList []}
                    val interiorExposed =
                      case T.pointOnSurface hPoly of
                        NONE => false
                      | SOME c =>
                          (case M.pointInPolygonWithHoles (pb, G.toGeom2dPoint c) of
                             M.Inside => true
                           | _ => false)
                  in
                    not interiorExposed andalso checkHole (i + 1)
                  end
              end
          end
    in
      checkHole 0
    end

  fun polyInteriorInPi (pi : poly_index, pb : M.polygon_with_holes) : bool =
    let
      val ext = #exterior pb
      val n = Vector.length ext
    in
      if n < 3 then false
      else
        let
          val gPoly = G.polygon {
            exterior = Vector.map G.fromGeom2dPoint ext,
            holes = Vector.map (Vector.map G.fromGeom2dPoint) (#holes pb)
          }
        in
          case T.pointOnSurface gPoly of
            NONE => false
          | SOME c =>
              (case polyPipFast (pi, G.toGeom2dPoint c) of
                 M.Inside => true
               | _ => false)
        end
    end

  fun coversPolyFast (p : t, pi : poly_index, b : G.t) : bool * bool =
    case #geom b of
      G.Point (SOME c) =>
        if not (G.isFiniteCoord c) then (false, false)
        else
          (case polyPipFast (pi, G.toGeom2dPoint c) of
             M.Outside => (false, false)
           | M.Boundary => (true, false)
           | M.Inside => (true, true))
    | G.MultiPoint cs =>
        if Vector.length cs = 0 then (false, false)
        else
          let
            val hasIn = ref false
            val allOk = Vector.all (fn c =>
              G.isFiniteCoord c andalso
              (case polyPipFast (pi, G.toGeom2dPoint c) of
                 M.Outside => false
               | M.Boundary => true
               | M.Inside => (hasIn := true; true))) cs
          in
            (allOk, allOk andalso !hasIn)
          end
    | G.LineString _ =>
        let
          val (segsB, repsB, _, _) = extractSegsAndReps b
          val hasIn = ref false
          val ok =
            case segsB of
              [] =>
                not (List.null repsB) andalso
                List.all (fn q =>
                  case polyPipFast (pi, q) of
                    M.Outside => false
                  | M.Boundary => true
                  | M.Inside => (hasIn := true; true)) repsB
            | _ =>
                List.all (fn s =>
                  let val (c, hi) = segCoveredByPoly (p, pi, s)
                  in if hi then hasIn := true else (); c end) segsB
        in
          (ok, ok andalso !hasIn)
        end
    | G.MultiLineString _ =>
        let
          val (segsB, repsB, _, _) = extractSegsAndReps b
          val hasIn = ref false
          val ok =
            case segsB of
              [] =>
                not (List.null repsB) andalso
                List.all (fn q =>
                  case polyPipFast (pi, q) of
                    M.Outside => false
                  | M.Boundary => true
                  | M.Inside => (hasIn := true; true)) repsB
            | _ =>
                List.all (fn s =>
                  let val (c, hi) = segCoveredByPoly (p, pi, s)
                  in if hi then hasIn := true else (); c end) segsB
        in
          (ok, ok andalso !hasIn)
        end
    | G.Polygon _ =>
        let
          val (segsB, _, polysB, _) = extractSegsAndReps b
        in
          case polysB of
            [pb] =>
              let
                val segsOk = List.all (fn s => #1 (segCoveredByPoly (p, pi, s))) segsB
                val ok = segsOk andalso polyInteriorInPi (pi, pb) andalso noHoleExposed (pi, pb)
              in
                (ok, ok)
              end
          | _ => (T.covers (#geom p, b), T.contains (#geom p, b))
        end
    | G.MultiPolygon _ =>
        let
          val (segsB, _, polysB, _) = extractSegsAndReps b
        in
          if List.null polysB then (false, false)
          else
            let
              val segsOk = List.all (fn s => #1 (segCoveredByPoly (p, pi, s))) segsB
              val ok = segsOk
                andalso List.all (fn pb => polyInteriorInPi (pi, pb) andalso noHoleExposed (pi, pb)) polysB
            in
              (ok, ok)
            end
        end
    | _ => (T.covers (#geom p, b), T.contains (#geom p, b))

  fun covers (p : t, b : G.t) : bool =
    let
      val _ = checkSrid (#geom p, b)
    in
      if #isEmpty p orelse G.isEmpty b then false
      else
        case (#env p, G.envelope b) of
          (SOME ea, SOME eb) =>
            if not (G.bboxContains (ea, eb)) then false
            else if #isCollection p orelse Vector.length (#polys p) <> 1 then
              T.covers (#geom p, b)
            else #1 (coversPolyFast (p, Vector.sub (#polys p, 0), b))
        | _ => false
    end

  fun contains (p : t, b : G.t) : bool =
    let
      val _ = checkSrid (#geom p, b)
    in
      if #isEmpty p orelse G.isEmpty b then false
      else
        case (#env p, G.envelope b) of
          (SOME ea, SOME eb) =>
            if not (G.bboxContains (ea, eb)) then false
            else if #isCollection p orelse Vector.length (#polys p) <> 1 then
              T.contains (#geom p, b)
            else #2 (coversPolyFast (p, Vector.sub (#polys p, 0), b))
        | _ => false
    end

  fun within (p : t, b : G.t) : bool =
    let
      val _ = checkSrid (#geom p, b)
    in
      if #isEmpty p orelse G.isEmpty b then false
      else
        case (#env p, G.envelope b) of
          (SOME ea, SOME eb) =>
            if not (G.bboxContains (eb, ea)) then false
            else T.within (#geom p, b)
        | _ => false
    end

  fun closestPtOnSeg (q : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : Geom2d.point * real =
    let
      val dx = #x b - #x a
      val dy = #y b - #y a
      val sc = Real.max (Real.abs dx, Real.abs dy)
    in
      if not (Real.isFinite sc) orelse sc <= 1.0e~30 then (a, Geom2d.dist (q, a))
      else
        let
          val sdx = dx / sc
          val sdy = dy / sc
          val sl2 = sdx * sdx + sdy * sdy
          val t = Real.max (0.0, Real.min (1.0,
            (((#x q - #x a) / sc) * sdx + ((#y q - #y a) / sc) * sdy) / sl2))
          val proj = Geom2d.pt (#x a + t * dx, #y a + t * dy)
        in
          (proj, Geom2d.dist (q, proj))
        end
    end

  fun nearestToPoint (p : t, q : Geom2d.point) : (Geom2d.point * real) option =
    if pointIntersects (p, q) then SOME (q, 0.0)
    else
      let
        val best = ref (NONE : (Geom2d.point * real) option)
        fun consider (pt, d) =
          case !best of
            NONE => best := SOME (pt, d)
          | SOME (_, bd) => if d < bd then best := SOME (pt, d) else ()

        (* Check nearest point in ptsRtree. *)
        val () =
          case S.nearestKRtree (#ptsRtree p, q, 1) of
            (idx, _) :: _ =>
              let val pt = Vector.sub (#pts p, idx)
              in consider (pt, Geom2d.dist (q, pt)) end
          | [] => ()

        (* Check nearest chain in chainRtree, then refine within actual distance bound. *)
        val () =
          case S.nearestKRtree (#chainRtree p, q, 1) of
            (cid0, _) :: _ =>
              let
                val sv0 = #segs (Vector.sub (#chains p, cid0))
                val () = Vector.app (fn (a, b) => consider (closestPtOnSeg (q, a, b))) sv0
                val dBound = case !best of SOME (_, d) => d + 1.0e~12 | NONE => Real.posInf
                val cands =
                  if Real.isFinite dBound then S.queryRtreePoint (#chainRtree p, q, dBound)
                  else []
              in
                List.app (fn cid =>
                  let val sv = #segs (Vector.sub (#chains p, cid))
                  in Vector.app (fn (a, b) => consider (closestPtOnSeg (q, a, b))) sv end) cands
              end
          | [] => ()
      in
        !best
      end

  fun nearestPairDisjoint (p : t, b : G.t) : (G.coord * G.coord * real) option =
    let
      val (segsB, repsB, _, _) = extractSegsAndReps b
      val best = ref (NONE : (Geom2d.point * Geom2d.point * real) option)
      fun consider (pa, pb, d) =
        case !best of
          NONE => best := SOME (pa, pb, d)
        | SOME (_, _, bd) => if d < bd then best := SOME (pa, pb, d) else ()
      val allPtsB =
        List.foldl (fn ((u, v), acc) => u :: v :: acc) repsB segsB
      val () = List.app (fn qb =>
        case nearestToPoint (p, qb) of
          NONE => ()
        | SOME (pa, d) => consider (pa, qb, d)) allPtsB
      val () = List.app (fn (b0, b1) =>
        let
          val dBound = case !best of NONE => Real.posInf | SOME (_, _, bd) => bd
        in
          if not (Real.isFinite dBound) then ()
          else
            let
              val sb = Geom2d.padBox (dBound + 1.0e~9) {
                minX = Real.min (#x b0, #x b1), minY = Real.min (#y b0, #y b1),
                maxX = Real.max (#x b0, #x b1), maxY = Real.max (#y b0, #y b1)
              }
              val ptCands = S.queryRtreeBox (#ptsRtree p, sb)
              val () = List.app (fn idx =>
                let
                  val pa = Vector.sub (#pts p, idx)
                  val (pb, d) = closestPtOnSeg (pa, b0, b1)
                in
                  consider (pa, pb, d)
                end) ptCands
              val chCands = S.queryRtreeBox (#chainRtree p, sb)
              val () = List.app (fn cid =>
                let val sv = #segs (Vector.sub (#chains p, cid))
                in
                  Vector.app (fn (a0, a1) =>
                    let
                      val (pb0, d0) = closestPtOnSeg (a0, b0, b1)
                      val (pb1, d1) = closestPtOnSeg (a1, b0, b1)
                    in
                      consider (a0, pb0, d0);
                      consider (a1, pb1, d1)
                    end) sv
                end) chCands
            in
              ()
            end
        end) segsB
    in
      case !best of
        NONE => NONE
      | SOME (pa, pb, d) => SOME (G.fromGeom2dPoint pa, G.fromGeom2dPoint pb, d)
    end

  fun nearestPoints (p : t, b : G.t) : (G.coord * G.coord) option =
    let
      val _ = checkSrid (#geom p, b)
    in
      if #isEmpty p orelse G.isEmpty b then NONE
      else
        case #geom b of
          G.Point (SOME c) =>
            if not (G.isFiniteCoord c) then NONE
            else
              let val q = G.toGeom2dPoint c
              in
                case nearestToPoint (p, q) of
                  NONE => NONE
                | SOME (pa, _) => SOME (G.fromGeom2dPoint pa, c)
              end
        | _ =>
            if intersects (p, b) then T.nearestPoints (#geom p, b)
            else
              (case nearestPairDisjoint (p, b) of
                 NONE => NONE
               | SOME (pa, pb, _) => SOME (pa, pb))
    end

  fun distance (p : t, b : G.t) : real =
    let
      val _ = checkSrid (#geom p, b)
    in
      if #isEmpty p orelse G.isEmpty b then Real.posInf
      else
        case #geom b of
          G.Point (SOME c) =>
            if not (G.isFiniteCoord c) then Real.posInf
            else
              (case nearestToPoint (p, G.toGeom2dPoint c) of
                 NONE => Real.posInf
               | SOME (_, d) => d)
        | _ =>
            if intersects (p, b) then 0.0
            else
              (case nearestPairDisjoint (p, b) of
                 NONE => Real.posInf
               | SOME (_, _, d) => d)
    end
end
