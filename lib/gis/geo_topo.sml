(* Planar GEOS/JTS DE-9IM topological predicates, spatial metrics,
   linear referencing, hulls, Delaunay, Voronoi, and bounding shapes
   (docs/plans/lib/gis.md, M4).

   Implements: GEO_TOPO *)
structure GeoTopo :> GEO_TOPO =
struct
  structure G = GeoGeom
  structure E = GisError
  structure M = Geom2dMesh

  datatype dim_entry = DimF | Dim0 | Dim1 | Dim2

  type de9im = {
    ii : dim_entry, ib : dim_entry, ie : dim_entry,
    bi : dim_entry, bb : dim_entry, be : dim_entry,
    ei : dim_entry, eb : dim_entry, ee : dim_entry
  }

  (* ---- Internal helpers ---- *)

  fun checkSrid (a : G.t, b : G.t) : int option =
    case (#srid a, #srid b) of
      (NONE, s) => s
    | (s, NONE) => s
    | (SOME s1, SOME s2) =>
        if s1 = s2 then SOME s1
        else
          E.failDetail (E.InvalidCrs, "SRID mismatch",
            Int.toString s1 ^ " vs " ^ Int.toString s2)

  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    ListSort.sort cmp xs

  fun samePt (a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

  fun cmpPtLex (a : Geom2d.point, b : Geom2d.point) : order =
    case Real.compare (#x a, #x b) of
      EQUAL => Real.compare (#y a, #y b)
    | ord => ord

  fun ptDist (a : Geom2d.point, b : Geom2d.point) : real =
    Geom2d.dist (a, b)

  fun pointOnSegExact (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (M.orient2d (a, b, p), 0.0)
    andalso #x p >= Real.min (#x a, #x b)
    andalso #x p <= Real.max (#x a, #x b)
    andalso #y p >= Real.min (#y a, #y b)
    andalso #y p <= Real.max (#y a, #y b)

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

  fun cleanLineCoords (cs : G.coord vector) : Geom2d.point vector =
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

  fun ringSignedArea2D (pts : Geom2d.point vector) : real =
    let
      val n = Vector.length pts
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
                val ax = #x a - #x p0
                val ay = #y a - #y p0
                val bx = #x b - #x p0
                val by = #y b - #y p0
              in
                loop (i + 1, acc + (ax * by - bx * ay))
              end
        in
          loop (0, 0.0)
        end
    end

  fun polyArea2D ({exterior, holes} : M.polygon_with_holes) : real =
    let
      val extA = Real.abs (ringSignedArea2D exterior)
      val holeA = Vector.foldl (fn (h, acc) => acc + Real.abs (ringSignedArea2D h)) 0.0 holes
    in
      Real.max (0.0, extA - holeA)
    end

  type shape = {
    polys : M.polygon_with_holes list,
    lines : Geom2d.point vector list,
    pts : Geom2d.point list,
    topDim : int
  }

  fun extractShape (g : G.t) : shape =
    let
      val polys = ref ([] : M.polygon_with_holes list)
      val lines = ref ([] : Geom2d.point vector list)
      val pts = ref ([] : Geom2d.point list)
      val maxDim = ref ~1
      fun bump d = if d > !maxDim then maxDim := d else ()

      fun addPoly {exterior, holes} =
        let
          val ext = ringToOpenPts exterior
        in
          if Vector.length ext >= 3 andalso not (Real.== (ringSignedArea2D ext, 0.0)) then
            let
              val hs =
                Vector.fromList (List.filter (fn h => Vector.length h >= 3)
                  (Vector.foldr (fn (r, acc) => ringToOpenPts r :: acc) [] holes))
            in
              polys := {exterior = ext, holes = hs} :: !polys;
              bump 2
            end
          else ()
        end

      fun addLine cs =
        let
          val n = Vector.length cs
        in
          if n = 0 then ()
          else
            let val v = cleanLineCoords cs
            in
              if Vector.length v >= 2 then (lines := v :: !lines; bump 1)
              else if Vector.length v = 1 then (pts := Vector.sub (v, 0) :: !pts; bump 0)
              else ()
            end
        end

      fun walk gm =
        case gm of
          G.Point NONE => ()
        | G.Point (SOME c) =>
            if G.isFiniteCoord c then (pts := G.toGeom2dPoint c :: !pts; bump 0) else ()
        | G.LineString cs => addLine cs
        | G.Polygon NONE => ()
        | G.Polygon (SOME p) => addPoly p
        | G.MultiPoint cs =>
            Vector.app (fn c =>
              if G.isFiniteCoord c then (pts := G.toGeom2dPoint c :: !pts; bump 0) else ()) cs
        | G.MultiLineString ls => Vector.app addLine ls
        | G.MultiPolygon ps => Vector.app addPoly ps
        | G.GeometryCollection gs => Vector.app walk gs
    in
      walk (#geom g);
      {polys = List.rev (!polys),
       lines = List.rev (!lines),
       pts = List.rev (!pts),
       topDim = !maxDim}
    end

  fun memInt (_ : int, []) = false
    | memInt (x, y :: ys) = x = y orelse memInt (x, ys)

  fun addIntUniq (x : int, xs : int list) : int list =
    if x < 0 orelse memInt (x, xs) then xs else x :: xs

  fun mergeIntUniq (xs : int list, ys : int list) : int list =
    List.foldl addIntUniq ys xs

  fun shapeSegments (sh : shape) : ((Geom2d.point * Geom2d.point) * int) list =
    let
      val acc = ref ([] : ((Geom2d.point * Geom2d.point) * int) list)
      fun addRing (owner : int) ring =
        let val n = Vector.length ring
        in
          if n < 2 then ()
          else
            let
              fun go i =
                if i >= n then ()
                else
                  let
                    val p = Vector.sub (ring, i)
                    val q = Vector.sub (ring, (i + 1) mod n)
                  in
                    if not (samePt (p, q)) then acc := ((p, q), owner) :: !acc else ();
                    go (i + 1)
                  end
            in
              go 0
            end
        end
      val () =
        let
          fun walkPolys (_, []) = ()
            | walkPolys (idx, {exterior, holes} :: rest) =
                (addRing idx exterior;
                 Vector.app (addRing idx) holes;
                 walkPolys (idx + 1, rest))
        in
          walkPolys (0, #polys sh)
        end
      val () = List.app (fn v =>
        let val n = Vector.length v
        in
          let
            fun go i =
              if i >= n - 1 then ()
              else
                let
                  val p = Vector.sub (v, i)
                  val q = Vector.sub (v, i + 1)
                in
                  if not (samePt (p, q)) then acc := ((p, q), ~1) :: !acc else ();
                  go (i + 1)
                end
          in
            go 0
          end
        end) (#lines sh)
    in
      List.rev (!acc)
    end

  fun lineBoundaryPts (lines : Geom2d.point vector list) : Geom2d.point list =
    let
      val eps = ref ([] : Geom2d.point list)
      val () = List.app (fn v =>
        let val n = Vector.length v
        in
          if n >= 2 then
            let
              val p0 = Vector.sub (v, 0)
              val p1 = Vector.sub (v, n - 1)
            in
              if not (samePt (p0, p1)) then eps := p0 :: p1 :: !eps else ()
            end
          else ()
        end) lines
      val sorted = mergeSort cmpPtLex (!eps)
      fun keepOdd ([], acc) = List.rev acc
        | keepOdd (p :: rest, acc) =
            let
              fun countSame ([], c) = ([], c)
                | countSame (q :: qs, c) =
                    if samePt (p, q) then countSame (qs, c + 1) else (q :: qs, c)
              val (tail, cnt) = countSame (rest, 1)
            in
              if cnt mod 2 = 1 then keepOdd (tail, p :: acc)
              else keepOdd (tail, acc)
            end
    in
      keepOdd (sorted, [])
    end

  fun hasPtInSorted (sortedPts : Geom2d.point vector, p : Geom2d.point) : bool =
    let
      val n = Vector.length sortedPts
      fun bs (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val mp = Vector.sub (sortedPts, mid)
          in
            case cmpPtLex (mp, p) of
              EQUAL => true
            | LESS => bs (mid + 1, hi)
            | GREATER => bs (lo, mid - 1)
          end
    in
      bs (0, n - 1)
    end

  (* ---- DE-9IM ---- *)

  fun dimEntryToChar DimF = #"F"
    | dimEntryToChar Dim0 = #"0"
    | dimEntryToChar Dim1 = #"1"
    | dimEntryToChar Dim2 = #"2"

  fun dimRank DimF = ~1
    | dimRank Dim0 = 0
    | dimRank Dim1 = 1
    | dimRank Dim2 = 2

  fun maxDimEntry (a : dim_entry, b : dim_entry) : dim_entry =
    if dimRank a >= dimRank b then a else b

  fun relateToString (m : de9im) : string =
    String.implode [
      dimEntryToChar (#ii m), dimEntryToChar (#ib m), dimEntryToChar (#ie m),
      dimEntryToChar (#bi m), dimEntryToChar (#bb m), dimEntryToChar (#be m),
      dimEntryToChar (#ei m), dimEntryToChar (#eb m), dimEntryToChar (#ee m)
    ]

  fun matchCell (d : dim_entry, c : char) : bool =
    case c of
      #"*" => true
    | #"F" => d = DimF
    | #"f" => d = DimF
    | #"T" => d <> DimF
    | #"t" => d <> DimF
    | #"0" => d = Dim0
    | #"1" => d = Dim1
    | #"2" => d = Dim2
    | _ => E.failDetail (E.TopologyError, "Invalid DE-9IM pattern character", String.str c)

  fun relateMatch (m : de9im, pat : string) : bool =
    if String.size pat <> 9 then
      E.failDetail (E.TopologyError, "DE-9IM pattern must have length 9", pat)
    else
      matchCell (#ii m, String.sub (pat, 0))
      andalso matchCell (#ib m, String.sub (pat, 1))
      andalso matchCell (#ie m, String.sub (pat, 2))
      andalso matchCell (#bi m, String.sub (pat, 3))
      andalso matchCell (#bb m, String.sub (pat, 4))
      andalso matchCell (#be m, String.sub (pat, 5))
      andalso matchCell (#ei m, String.sub (pat, 6))
      andalso matchCell (#eb m, String.sub (pat, 7))
      andalso matchCell (#ee m, String.sub (pat, 8))

  datatype loc = LocI | LocB | LocE

  fun locIdx LocI = 0
    | locIdx LocB = 1
    | locIdx LocE = 2

  fun shapeEmptyDim (sh : shape) : dim_entry * dim_entry =
    let
      val iDim =
        if not (List.null (#polys sh)) then Dim2
        else if not (List.null (#lines sh)) then Dim1
        else if not (List.null (#pts sh)) then Dim0
        else DimF
      val bDim =
        if not (List.null (#polys sh)) then Dim1
        else if not (List.null (lineBoundaryPts (#lines sh))) then Dim0
        else DimF
    in
      (iDim, bDim)
    end

  fun relate (a : G.t, b : G.t) : de9im =
    let
      val _ = checkSrid (a, b)
      val shA = extractShape a
      val shB = extractShape b
      val envA = G.envelope a
      val envB = G.envelope b
      val disjointBox =
        case (envA, envB) of
          (SOME ba, SOME bb) => not (G.bboxIntersects (ba, bb))
        | _ => true
    in
      if disjointBox then
        let
          val (ia, ba) = shapeEmptyDim shA
          val (ib, bb) = shapeEmptyDim shB
        in
          {ii = DimF, ib = DimF, ie = ia,
           bi = DimF, bb = DimF, be = ba,
           ei = ib, eb = bb, ee = Dim2}
        end
      else
        let
          val mat = Array.array (9, DimF)
          fun bumpCell (la, lb, d) =
            let val idx = locIdx la * 3 + locIdx lb
            in Array.update (mat, idx, maxDimEntry (Array.sub (mat, idx), d)) end

          val () = bumpCell (LocE, LocE, Dim2)

          (* 1. Exact 2D intersections using Geom2dMesh polygon booleans. *)
          val () =
            case (#polys shA, #polys shB) of
              ([], []) => ()
            | (_ :: _, []) => bumpCell (LocI, LocE, Dim2)
            | ([], _ :: _) => bumpCell (LocE, LocI, Dim2)
            | (pa, pb) =>
                if List.null (M.polygonIntersect (pa, pb)) then
                  (bumpCell (LocI, LocE, Dim2); bumpCell (LocE, LocI, Dim2))
                else
                  (bumpCell (LocI, LocI, Dim2);
                   if not (List.null (M.polygonDiff (pa, pb))) then bumpCell (LocI, LocE, Dim2) else ();
                   if not (List.null (M.polygonDiff (pb, pa))) then bumpCell (LocE, LocI, Dim2) else ())

          (* 2. Collect segments of A and B and compute all segment intersections. *)
          val rawSegsA = shapeSegments shA
          val rawSegsB = shapeSegments shB
          val segInfo = Vector.fromList (
            List.map (fn (s, owner) => (s, true, owner)) rawSegsA
            @ List.map (fn (s, owner) => (s, false, owner)) rawSegsB)
          val nSeg = Vector.length segInfo
          val allSegs = Vector.map #1 segInfo

          val polysVecA = Vector.fromList (#polys shA)
          val polysVecB = Vector.fromList (#polys shB)
          val lineBndA = Vector.fromList (mergeSort cmpPtLex (lineBoundaryPts (#lines shA)))
          val lineBndB = Vector.fromList (mergeSort cmpPtLex (lineBoundaryPts (#lines shB)))
          val ptsVecA = Vector.fromList (mergeSort cmpPtLex (#pts shA))
          val ptsVecB = Vector.fromList (mergeSort cmpPtLex (#pts shB))

          fun locOfPoint (isA : bool, pt : Geom2d.point, ownPolys : int list, hitLine : bool) : loc =
            let
              val sh = if isA then shA else shB
              val polysVec = if isA then polysVecA else polysVecB
              val nPolys = Vector.length polysVec
              val lineBnd = if isA then lineBndA else lineBndB
              val ptsVec = if isA then ptsVecA else ptsVecB
              fun checkPolys (i, inP, onPB) =
                if i >= nPolys then (inP, onPB)
                else if memInt (i, ownPolys) then checkPolys (i + 1, inP, true)
                else
                  case M.pointInPolygonWithHoles (Vector.sub (polysVec, i), pt) of
                    M.Inside => (true, onPB)
                  | M.Boundary => checkPolys (i + 1, inP, true)
                  | M.Outside => checkPolys (i + 1, inP, onPB)
              val (inPoly, onPolyB0) = checkPolys (0, false, not (List.null ownPolys))
            in
              if inPoly then LocI
              else if hasPtInSorted (ptsVec, pt) then LocI
              else if hasPtInSorted (lineBnd, pt) then LocB
              else
                let
                  val onLine =
                    hitLine orelse
                    List.exists (fn v =>
                      let val n = Vector.length v
                          fun go i =
                            if i >= n - 1 then false
                            else pointOnSegExact (pt, Vector.sub (v, i), Vector.sub (v, i + 1))
                                 orelse go (i + 1)
                      in go 0 end) (#lines sh)
                in
                  if onLine then LocI
                  else if onPolyB0 then LocB
                  else LocE
                end
            end

          val ixs =
            if nSeg = 0 then []
            else M.segmentIntersections (allSegs, allSegs)

          val perSegSplits = Array.array (nSeg, [] : Geom2d.point list)
          (* Node tags: (pt, polyIdsA, hitLineA, polyIdsB, hitLineB). *)
          val rawNodes = ref ([] : (Geom2d.point * int list * bool * int list * bool) list)

          fun ownerTags (isA : bool, owner : int) =
            let
              val isPoly = owner >= 0
              val pA = if isA andalso isPoly then [owner] else []
              val lA = isA andalso not isPoly
              val pB = if not isA andalso isPoly then [owner] else []
              val lB = not isA andalso not isPoly
            in
              (pA, lA, pB, lB)
            end

          fun addNodeFlag (pt, sid) =
            let
              val (_, isA, owner) = Vector.sub (segInfo, sid)
              val (pA, lA, pB, lB) = ownerTags (isA, owner)
            in
              rawNodes := (pt, pA, lA, pB, lB) :: !rawNodes
            end

          val () = Vector.appi (fn (sid, ((p0, p1), _, _)) =>
            (addNodeFlag (p0, sid); addNodeFlag (p1, sid))) segInfo
          val () = List.app (fn p => rawNodes := (p, [], false, [], false) :: !rawNodes) (#pts shA)
          val () = List.app (fn p => rawNodes := (p, [], false, [], false) :: !rawNodes) (#pts shB)

          val () = List.app (fn {point, segA, segB, ...} =>
            if segA = segB then ()
            else
              (Array.update (perSegSplits, segA, point :: Array.sub (perSegSplits, segA));
               Array.update (perSegSplits, segB, point :: Array.sub (perSegSplits, segB));
               addNodeFlag (point, segA);
               addNodeFlag (point, segB))) ixs

          (* Also split any segment containing a 0D Point from ptsA or ptsB. *)
          val () =
            let
              fun splitByPt (pt : Geom2d.point) =
                Vector.appi (fn (sid, ((a, b), _, _)) =>
                  if not (samePt (pt, a)) andalso not (samePt (pt, b))
                     andalso pointOnSegExact (pt, a, b) then
                    (Array.update (perSegSplits, sid, pt :: Array.sub (perSegSplits, sid));
                     addNodeFlag (pt, sid))
                  else ()) segInfo
            in
              List.app splitByPt (#pts shA);
              List.app splitByPt (#pts shB)
            end

          (* Build sub-segments for Dim1 cells. *)
          val rawSubSegs = ref ([] : (Geom2d.point * Geom2d.point * int list * bool * int list * bool) list)
          val () = Vector.appi (fn (sid, ((p0, p1), isA, owner)) =>
            let
              val dx = #x p1 - #x p0
              val dy = #y p1 - #y p0
              val sc = Real.max (Real.abs dx, Real.abs dy)
              val ux = if sc > 0.0 then dx / sc else 0.0
              val uy = if sc > 0.0 then dy / sc else 0.0
              fun projT (p : Geom2d.point) = (#x p - #x p0) * ux + (#y p - #y p0) * uy
              val (pA, lA, pB, lB) = ownerTags (isA, owner)
              val allPts = p0 :: p1 :: Array.sub (perSegSplits, sid)
              val sorted = mergeSort (fn (a, b) => Real.compare (projT a, projT b)) allPts
              fun emit [] = ()
                | emit [_] = ()
                | emit (u :: (rest as (v :: _))) =
                    (if not (samePt (u, v)) then
                       let val (lo, hi) = if cmpPtLex (u, v) = LESS then (u, v) else (v, u)
                       in
                         rawSubSegs := (lo, hi, pA, lA, pB, lB) :: !rawSubSegs
                       end
                     else ();
                     emit rest)
            in
              emit sorted
            end) segInfo

          val sortedSubSegs = mergeSort (fn ((a1, b1, _, _, _, _), (a2, b2, _, _, _, _)) =>
            case cmpPtLex (a1, a2) of EQUAL => cmpPtLex (b1, b2) | ord => ord) (!rawSubSegs)

          fun processSubSegs [] = ()
            | processSubSegs ((u, v, pa, la, pb, lb) :: rest) =
                let
                  fun foldSame ([], paAcc, laAcc, pbAcc, lbAcc) =
                        ([], paAcc, laAcc, pbAcc, lbAcc)
                    | foldSame (all as ((u2, v2, pa2, la2, pb2, lb2) :: tail), paAcc, laAcc, pbAcc, lbAcc) =
                        if samePt (u, u2) andalso samePt (v, v2) then
                          foldSame (tail, mergeIntUniq (pa2, paAcc), laAcc orelse la2,
                                    mergeIntUniq (pb2, pbAcc), lbAcc orelse lb2)
                        else (all, paAcc, laAcc, pbAcc, lbAcc)
                  val (rem, hPA, hLA, hPB, hLB) = foldSame (rest, pa, la, pb, lb)
                  val mid = Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
                  val locA = locOfPoint (true, mid, hPA, hLA)
                  val locB = locOfPoint (false, mid, hPB, hLB)
                in
                  bumpCell (locA, locB, Dim1);
                  processSubSegs rem
                end
          val () = processSubSegs sortedSubSegs

          (* Process all 0D nodes for Dim0 cells. *)
          val sortedNodes = mergeSort (fn ((p1, _, _, _, _), (p2, _, _, _, _)) =>
            cmpPtLex (p1, p2)) (!rawNodes)

          fun processNodes [] = ()
            | processNodes ((p, pa, la, pb, lb) :: rest) =
                let
                  fun foldSame ([], paAcc, laAcc, pbAcc, lbAcc) =
                        ([], paAcc, laAcc, pbAcc, lbAcc)
                    | foldSame (all as ((p2, pa2, la2, pb2, lb2) :: tail), paAcc, laAcc, pbAcc, lbAcc) =
                        if samePt (p, p2) then
                          foldSame (tail, mergeIntUniq (pa2, paAcc), laAcc orelse la2,
                                    mergeIntUniq (pb2, pbAcc), lbAcc orelse lb2)
                        else (all, paAcc, laAcc, pbAcc, lbAcc)
                  val (rem, hPA, hLA, hPB, hLB) = foldSame (rest, pa, la, pb, lb)
                  val locA = locOfPoint (true, p, hPA, hLA)
                  val locB = locOfPoint (false, p, hPB, hLB)
                in
                  bumpCell (locA, locB, Dim0);
                  processNodes rem
                end
          val () = processNodes sortedNodes
        in
          {ii = Array.sub (mat, 0), ib = Array.sub (mat, 1), ie = Array.sub (mat, 2),
           bi = Array.sub (mat, 3), bb = Array.sub (mat, 4), be = Array.sub (mat, 5),
           ei = Array.sub (mat, 6), eb = Array.sub (mat, 7), ee = Array.sub (mat, 8)}
        end
    end

  (* ---- 11 OGC Named Predicates ---- *)

  fun equals (a, b) =
    let val _ = checkSrid (a, b)
    in
      if G.isEmpty a andalso G.isEmpty b then true
      else relateMatch (relate (a, b), "T*F**FFF*")
    end

  fun disjoint (a, b) = relateMatch (relate (a, b), "FF*FF****")
  fun intersects (a, b) = not (disjoint (a, b))

  fun touches (a, b) =
    let val m = relate (a, b)
    in
      relateMatch (m, "FT*******")
      orelse relateMatch (m, "F**T*****")
      orelse relateMatch (m, "F***T****")
    end

  fun topDimOf (g : G.t) : int = #topDim (extractShape g)

  fun crosses (a, b) =
    let
      val m = relate (a, b)
      val da = topDimOf a
      val db = topDimOf b
    in
      if da < 0 orelse db < 0 then false
      else if (da = 0 andalso db > 0) orelse (da = 1 andalso db = 2) then
        relateMatch (m, "T*T******")
      else if (da > 0 andalso db = 0) orelse (da = 2 andalso db = 1) then
        relateMatch (m, "T*****T**")
      else if da = 1 andalso db = 1 then
        relateMatch (m, "0********")
      else false
    end

  fun within (a, b) = relateMatch (relate (a, b), "T*F**F***")
  fun contains (a, b) = relateMatch (relate (a, b), "T*****FF*")

  fun overlaps (a, b) =
    let
      val m = relate (a, b)
      val da = topDimOf a
      val db = topDimOf b
    in
      if da < 0 orelse db < 0 orelse da <> db then false
      else if da = 0 orelse da = 2 then relateMatch (m, "T*T***T**")
      else if da = 1 then relateMatch (m, "1*T***T**")
      else false
    end

  fun covers (a, b) =
    let val m = relate (a, b)
    in
      relateMatch (m, "T*****FF*")
      orelse relateMatch (m, "*T****FF*")
      orelse relateMatch (m, "***T**FF*")
      orelse relateMatch (m, "****T*FF*")
    end

  fun coveredBy (a, b) =
    let val m = relate (a, b)
    in
      relateMatch (m, "T*F**F***")
      orelse relateMatch (m, "*TF**F***")
      orelse relateMatch (m, "**FT*F***")
      orelse relateMatch (m, "**F*TF***")
    end

  fun equalsExact eps (a, b) =
    let
      val _ = checkSrid (a, b)
      val a0 = G.withSrid NONE a
      val b0 = G.withSrid NONE b
    in
      G.equalsExact eps (a0, b0)
    end

  (* ---- Planar metrics ---- *)

  fun area (g : G.t) : real =
    let val sh = extractShape g
    in List.foldl (fn (p, acc) => acc + polyArea2D p) 0.0 (#polys sh) end

  fun ringPerimeter (ring : Geom2d.point vector) : real =
    let
      val n = Vector.length ring
    in
      if n < 2 then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then acc
            else
              let
                val a = Vector.sub (ring, i)
                val b = Vector.sub (ring, (i + 1) mod n)
              in
                loop (i + 1, acc + ptDist (a, b))
              end
        in
          loop (0, 0.0)
        end
    end

  fun polylineLength (v : Geom2d.point vector) : real =
    let
      val n = Vector.length v
      fun loop (i, acc) =
        if i >= n - 1 then acc
        else loop (i + 1, acc + ptDist (Vector.sub (v, i), Vector.sub (v, i + 1)))
    in
      if n < 2 then 0.0 else loop (0, 0.0)
    end

  fun perimeter (g : G.t) : real =
    let val sh = extractShape g
    in
      List.foldl (fn ({exterior, holes}, acc) =>
        acc + ringPerimeter exterior
        + Vector.foldl (fn (h, hAcc) => hAcc + ringPerimeter h) 0.0 holes)
      0.0 (#polys sh)
    end

  fun length (g : G.t) : real =
    let val sh = extractShape g
    in
      perimeter g + List.foldl (fn (v, acc) => acc + polylineLength v) 0.0 (#lines sh)
    end

  (* ---- Distance & nearestPoints ---- *)

  fun closestPtOnSeg (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : Geom2d.point * real =
    let
      val dx = #x b - #x a
      val dy = #y b - #y a
      val sc = Real.max (Real.abs dx, Real.abs dy)
    in
      if not (Real.isFinite sc) orelse sc <= 1.0e~30 then (a, ptDist (p, a))
      else
        let
          val sdx = dx / sc
          val sdy = dy / sc
          val sLenSq = sdx * sdx + sdy * sdy
          val t = (((#x p - #x a) / sc) * sdx + ((#y p - #y a) / sc) * sdy) / sLenSq
          val tc = Real.max (0.0, Real.min (1.0, t))
          val q = Geom2d.pt (#x a + tc * dx, #y a + tc * dy)
        in
          (q, ptDist (p, q))
        end
    end

  fun findIntersectionWitness (shA : shape, shB : shape) : Geom2d.point option =
    let
      val segsA = Vector.fromList (List.map #1 (shapeSegments shA))
      val segsB = Vector.fromList (List.map #1 (shapeSegments shB))
      val ixs =
        if Vector.length segsA > 0 andalso Vector.length segsB > 0 then
          M.segmentIntersections (segsA, segsB)
        else []
    in
      case ixs of
        {point, ...} :: _ => SOME point
      | [] =>
          let
            fun collectSamplePts (sh : shape) : Geom2d.point list =
              let
                val acc = ref (#pts sh)
                val () = List.app (fn v =>
                  if Vector.length v > 0 then acc := Vector.sub (v, 0) :: !acc else ()) (#lines sh)
                val () = List.app (fn {exterior, ...} =>
                  if Vector.length exterior > 0 then acc := Vector.sub (exterior, 0) :: !acc else ()) (#polys sh)
              in
                !acc
              end
            fun pointInSh (sh : shape, p : Geom2d.point) : bool =
              List.exists (fn q => samePt (p, q)) (#pts sh)
              orelse List.exists (fn poly =>
                case M.pointInPolygonWithHoles (poly, p) of M.Outside => false | _ => true) (#polys sh)
              orelse List.exists (fn v =>
                let val n = Vector.length v
                    fun go i = i < n - 1 andalso (pointOnSegExact (p, Vector.sub (v, i), Vector.sub (v, i + 1)) orelse go (i + 1))
                in go 0 end) (#lines sh)
            val sA = collectSamplePts shA
            val sB = collectSamplePts shB
          in
            case List.find (fn p => pointInSh (shB, p)) sA of
              SOME p => SOME p
            | NONE => List.find (fn p => pointInSh (shA, p)) sB
          end
    end

  fun shapeVertices (sh : shape) : Geom2d.point list =
    let
      val acc = ref (#pts sh)
      val () = List.app (fn v => Vector.app (fn p => acc := p :: !acc) v) (#lines sh)
      val () = List.app (fn {exterior, holes} =>
        (Vector.app (fn p => acc := p :: !acc) exterior;
         Vector.app (Vector.app (fn p => acc := p :: !acc)) holes)) (#polys sh)
    in
      !acc
    end

  fun nearestPairDisjoint (shA : shape, shB : shape,
                           vertsA : Geom2d.point list, vertsB : Geom2d.point list)
      : (real * Geom2d.point * Geom2d.point) option =
    let
      val segsA = List.map #1 (shapeSegments shA)
      val segsB = List.map #1 (shapeSegments shB)
      val best = ref (NONE : (real * Geom2d.point * Geom2d.point) option)
      fun consider (d, pa, pb) =
        case !best of
          NONE => best := SOME (d, pa, pb)
        | SOME (bd, _, _) => if d < bd then best := SOME (d, pa, pb) else ()
      val () = List.app (fn pa =>
        (List.app (fn pb => consider (ptDist (pa, pb), pa, pb)) vertsB;
         List.app (fn (b0, b1) =>
           let val (qb, d) = closestPtOnSeg (pa, b0, b1)
           in consider (d, pa, qb) end) segsB)) vertsA
      val () = List.app (fn pb =>
        List.app (fn (a0, a1) =>
          let val (qa, d) = closestPtOnSeg (pb, a0, a1)
          in consider (d, qa, pb) end) segsA) vertsB
    in
      !best
    end

  fun nearestPoints (a : G.t, b : G.t) : (G.coord * G.coord) option =
    let
      val _ = checkSrid (a, b)
      val shA = extractShape a
      val shB = extractShape b
      val vertsA = shapeVertices shA
      val vertsB = shapeVertices shB
    in
      if List.null vertsA orelse List.null vertsB then NONE
      else if intersects (a, b) then
        case findIntersectionWitness (shA, shB) of
          SOME p => SOME (G.fromGeom2dPoint p, G.fromGeom2dPoint p)
        | NONE =>
            let val p = hd vertsA
            in SOME (G.fromGeom2dPoint p, G.fromGeom2dPoint p) end
      else
        case nearestPairDisjoint (shA, shB, vertsA, vertsB) of
          NONE => NONE
        | SOME (_, pa, pb) => SOME (G.fromGeom2dPoint pa, G.fromGeom2dPoint pb)
    end

  fun distance (a : G.t, b : G.t) : real =
    let
      val _ = checkSrid (a, b)
      val shA = extractShape a
      val shB = extractShape b
      val vertsA = shapeVertices shA
      val vertsB = shapeVertices shB
    in
      if List.null vertsA orelse List.null vertsB then Real.posInf
      else if intersects (a, b) then 0.0
      else
        case nearestPairDisjoint (shA, shB, vertsA, vertsB) of
          NONE => Real.posInf
        | SOME (d, _, _) => d
    end

  (* ---- Hausdorff and discrete Frechet distance ---- *)

  fun pointToShapeDist (p : Geom2d.point, sh : shape, segs : (Geom2d.point * Geom2d.point) list) : real =
    let
      val inPoly = List.exists (fn poly =>
        case M.pointInPolygonWithHoles (poly, p) of M.Outside => false | _ => true) (#polys sh)
    in
      if inPoly then 0.0
      else
        let
          val best = ref Real.posInf
          val () = List.app (fn q =>
            let val d = ptDist (p, q)
            in if d < !best then best := d else () end) (#pts sh)
          val () = List.app (fn (a, b) =>
            let val (_, d) = closestPtOnSeg (p, a, b)
            in if d < !best then best := d else () end) segs
        in
          !best
        end
    end

  fun sampleShapePoints (sh : shape, densifyFracOpt : real option) : Geom2d.point list =
    let
      val acc = ref (#pts sh)
      fun sampleSeg (a : Geom2d.point, b : Geom2d.point) =
        case densifyFracOpt of
          NONE => acc := a :: b :: !acc
        | SOME frac =>
            let
              val k =
                if frac <= 1.0 / 1024.0 then 1024
                else Int.max (1, Int.min (1024, Real.ceil (1.0 / frac)))
              fun add i =
                if i > k then ()
                else (acc := Geom2d.lerpPt (Real.fromInt i / Real.fromInt k) (a, b) :: !acc; add (i + 1))
            in
              add 0
            end
      val () = List.app (fn (s, _) => sampleSeg s) (shapeSegments sh)
    in
      !acc
    end

  fun hausdorffDistanceDensify (a : G.t, b : G.t, densifyFrac : real) : real =
    let
      val _ = checkSrid (a, b)
      val _ =
        if not (Real.isFinite densifyFrac) orelse densifyFrac <= 0.0 orelse densifyFrac > 1.0 then
          E.fail (E.InvalidGeometry, "hausdorffDistanceDensify fraction must be in (0, 1]")
        else ()
      val shA = extractShape a
      val shB = extractShape b
      val segsA = List.map #1 (shapeSegments shA)
      val segsB = List.map #1 (shapeSegments shB)
      val fracOpt = if Real.== (densifyFrac, 1.0) then NONE else SOME densifyFrac
      val ptsA = sampleShapePoints (shA, fracOpt)
      val ptsB = sampleShapePoints (shB, fracOpt)
    in
      if List.null ptsA orelse List.null ptsB then
        E.fail (E.InvalidGeometry, "hausdorffDistance requires non-empty geometries")
      else
        let
          val dAB = List.foldl (fn (p, mx) => Real.max (mx, pointToShapeDist (p, shB, segsB))) 0.0 ptsA
          val dBA = List.foldl (fn (p, mx) => Real.max (mx, pointToShapeDist (p, shA, segsA))) 0.0 ptsB
        in
          Real.max (dAB, dBA)
        end
    end

  fun hausdorffDistance (a : G.t, b : G.t) : real =
    hausdorffDistanceDensify (a, b, 1.0)

  fun frechetDistance (a : G.t, b : G.t) : real =
    let
      val _ = checkSrid (a, b)
      fun finitePts2d g =
        Vector.fromList (List.map G.toGeom2dPoint
          (List.filter G.isFiniteCoord (Vector.foldr (op ::) [] (G.toPoints g))))
      val ca = finitePts2d a
      val cb = finitePts2d b
      val n = Vector.length ca
      val m = Vector.length cb
    in
      if n = 0 orelse m = 0 then
        E.fail (E.InvalidGeometry, "frechetDistance requires non-empty geometries")
      else
        let
          val prev = Array.array (m, 0.0)
          val curr = Array.array (m, 0.0)
          val p0 = Vector.sub (ca, 0)
          val () = Array.update (prev, 0, ptDist (p0, Vector.sub (cb, 0)))
          fun initRow j =
            if j >= m then ()
            else
              (Array.update (prev, j, Real.max (Array.sub (prev, j - 1), ptDist (p0, Vector.sub (cb, j))));
               initRow (j + 1))
          val () = initRow 1

          fun rowLoop i =
            if i >= n then ()
            else
              let
                val pi = Vector.sub (ca, i)
                val () = Array.update (curr, 0, Real.max (Array.sub (prev, 0), ptDist (pi, Vector.sub (cb, 0))))
                fun colLoop j =
                  if j >= m then ()
                  else
                    let
                      val d = ptDist (pi, Vector.sub (cb, j))
                      val mn = Real.min (Array.sub (prev, j),
                                 Real.min (Array.sub (prev, j - 1), Array.sub (curr, j - 1)))
                    in
                      Array.update (curr, j, Real.max (d, mn));
                      colLoop (j + 1)
                    end
                val () = colLoop 1
                fun copyBack j =
                  if j >= m then ()
                  else (Array.update (prev, j, Array.sub (curr, j)); copyBack (j + 1))
              in
                copyBack 0;
                rowLoop (i + 1)
              end
          val () = rowLoop 1
        in
          Array.sub (prev, m - 1)
        end
    end

  (* ---- Centroid, pointOnSurface, polylabel ---- *)

  fun ringAreaMoment (ring : Geom2d.point vector, ox : real, oy : real) : real * real * real =
    let
      val n = Vector.length ring
      fun loop (i, aAcc, xAcc, yAcc) =
        if i >= n then (0.5 * aAcc, xAcc / 6.0, yAcc / 6.0)
        else
          let
            val p = Vector.sub (ring, i)
            val q = Vector.sub (ring, (i + 1) mod n)
            val x1 = #x p - ox val y1 = #y p - oy
            val x2 = #x q - ox val y2 = #y q - oy
            val cr = x1 * y2 - x2 * y1
          in
            loop (i + 1, aAcc + cr, xAcc + (x1 + x2) * cr, yAcc + (y1 + y2) * cr)
          end
    in
      if n < 3 then (0.0, 0.0, 0.0) else loop (0, 0.0, 0.0, 0.0)
    end

  fun centroid (g : G.t) : G.coord option =
    let
      val sh = extractShape g
      val verts = shapeVertices sh
    in
      case verts of
        [] => NONE
      | v0 :: _ =>
          let
            val ox = #x v0
            val oy = #y v0
            (* 2D area-weighted centroid *)
            val (areaSum, mxSum, mySum) =
              List.foldl (fn ({exterior, holes}, (a0, x0, y0)) =>
                let
                  val (ae, xe, ye) = ringAreaMoment (exterior, ox, oy)
                  val sgn = if ae >= 0.0 then 1.0 else ~1.0
                  val (ah, xh, yh) =
                    Vector.foldl (fn (h, (ha, hx, hy)) =>
                      let
                        val (a1, x1, y1) = ringAreaMoment (h, ox, oy)
                        val hs = if a1 >= 0.0 then 1.0 else ~1.0
                      in
                        (ha + hs * a1, hx + hs * x1, hy + hs * y1)
                      end) (0.0, 0.0, 0.0) holes
                in
                  (a0 + sgn * ae - ah, x0 + sgn * xe - xh, y0 + sgn * ye - yh)
                end) (0.0, 0.0, 0.0) (#polys sh)
          in
            if Real.abs areaSum > 1.0e~18 then
              SOME (G.xy (ox + mxSum / areaSum, oy + mySum / areaSum))
            else
              let
                val (lenSum, lxSum, lySum) =
                  List.foldl (fn (v, acc) =>
                    let
                      val n = Vector.length v
                      fun loop (i, (la, lx, ly)) =
                        if i >= n - 1 then (la, lx, ly)
                        else
                          let
                            val p = Vector.sub (v, i)
                            val q = Vector.sub (v, i + 1)
                            val l = ptDist (p, q)
                          in
                            loop (i + 1,
                              (la + l,
                               lx + l * 0.5 * ((#x p - ox) + (#x q - ox)),
                               ly + l * 0.5 * ((#y p - oy) + (#y q - oy))))
                          end
                    in
                      loop (0, acc)
                    end) (0.0, 0.0, 0.0) (#lines sh)
              in
                if lenSum > 1.0e~18 then
                  SOME (G.xy (ox + lxSum / lenSum, oy + lySum / lenSum))
                else
                  let
                    val cnt = List.length verts
                    val (sx, sy) =
                      List.foldl (fn (p, (ax, ay)) => (ax + (#x p - ox), ay + (#y p - oy)))
                        (0.0, 0.0) verts
                  in
                    SOME (G.xy (ox + sx / Real.fromInt cnt, oy + sy / Real.fromInt cnt))
                  end
              end
          end
    end

  fun pointToPolySignedDist (poly : M.polygon_with_holes, p : Geom2d.point) : real =
    let
      val minDistSq = ref Real.posInf
      fun scanRing ring =
        let val n = Vector.length ring
            fun go i =
              if i >= n then ()
              else
                let val d2 = Geom2d.pointToSegDistSq (p, Vector.sub (ring, i), Vector.sub (ring, (i + 1) mod n))
                in if d2 < !minDistSq then minDistSq := d2 else (); go (i + 1) end
        in go 0 end
      val () = scanRing (#exterior poly)
      val () = Vector.app scanRing (#holes poly)
      val d = Math.sqrt (!minDistSq)
    in
      case M.pointInPolygonWithHoles (poly, p) of
        M.Inside => d
      | M.Boundary => 0.0
      | M.Outside => ~d
    end

  fun polylabelPoly (tol : real, poly : M.polygon_with_holes) : Geom2d.point option =
    let
      val ext = #exterior poly
      val n = Vector.length ext
    in
      if n < 3 then NONE
      else
        let
          val p0 = Vector.sub (ext, 0)
          fun bounds (i, lx, ly, hx, hy) =
            if i >= n then (lx, ly, hx, hy)
            else
              let val p = Vector.sub (ext, i)
              in
                bounds (i + 1, Real.min (lx, #x p), Real.min (ly, #y p),
                               Real.max (hx, #x p), Real.max (hy, #y p))
              end
          val (minX, minY, maxX, maxY) = bounds (1, #x p0, #y p0, #x p0, #y p0)
          val w = maxX - minX
          val h = maxY - minY
          val minSide = Real.min (w, h)
          val maxSide = Real.max (w, h)
          val cellSize = Real.max (minSide, maxSide / 32.0)
        in
          if minSide <= 0.0 orelse cellSize <= 0.0 then SOME p0
          else
            let
              val sqrt2 = Math.sqrt 2.0
              type cell = {x : real, y : real, h : real, d : real, maxD : real}
              fun mkCell (cx, cy, half) : cell =
                let val d = pointToPolySignedDist (poly, Geom2d.pt (cx, cy))
                in {x = cx, y = cy, h = half, d = d, maxD = d + half * sqrt2} end

              (* Max-heap by maxD *)
              val cap = ref 64
              val heap = ref (Array.array (64, {x = 0.0, y = 0.0, h = 0.0, d = 0.0, maxD = 0.0}))
              val sz = ref 0
              fun ensure () =
                if !sz < !cap then ()
                else
                  let
                    val oc = !cap
                    val nc = oc * 2
                    val na = Array.array (nc, Array.sub (!heap, 0))
                    fun cp i = if i >= oc then () else (Array.update (na, i, Array.sub (!heap, i)); cp (i + 1))
                  in cp 0; cap := nc; heap := na end
              fun swap (i, j) =
                let val t = Array.sub (!heap, i)
                in Array.update (!heap, i, Array.sub (!heap, j)); Array.update (!heap, j, t) end
              fun up i =
                if i <= 0 then ()
                else
                  let val p = (i - 1) div 2
                  in if #maxD (Array.sub (!heap, i)) > #maxD (Array.sub (!heap, p)) then (swap (i, p); up p) else () end
              fun down i =
                let
                  val n = !sz
                  val l = 2 * i + 1
                  val r = l + 1
                  val b1 = if l < n andalso #maxD (Array.sub (!heap, l)) > #maxD (Array.sub (!heap, i)) then l else i
                  val b = if r < n andalso #maxD (Array.sub (!heap, r)) > #maxD (Array.sub (!heap, b1)) then r else b1
                in
                  if b <> i then (swap (i, b); down b) else ()
                end
              fun push c =
                let val () = ensure () val pos = !sz
                in Array.update (!heap, pos, c); sz := pos + 1; up pos end
              fun pop () =
                let val top = Array.sub (!heap, 0) val last = !sz - 1
                in sz := last; if last > 0 then (Array.update (!heap, 0, Array.sub (!heap, last)); down 0) else (); top end

              val best = ref (mkCell (minX + 0.5 * w, minY + 0.5 * h, 0.0))
              fun tryBest (c : cell) = if #d c > #d (!best) then best := c else ()

              val () =
                case centroid (G.polygon {exterior = Vector.map G.fromGeom2dPoint ext,
                                          holes = Vector.map (Vector.map G.fromGeom2dPoint) (#holes poly)}) of
                  SOME c => tryBest (mkCell (#x c, #y c, 0.0))
                | NONE => ()

              val nx = Int.max (1, Int.min (32, Real.ceil (w / cellSize)))
              val ny = Int.max (1, Int.min (32, Real.ceil (h / cellSize)))
              val half0 = 0.5 * cellSize
              fun seedY iy =
                if iy >= ny then ()
                else
                  let
                    val cy = minY + (Real.fromInt iy + 0.5) * cellSize
                    fun seedX ix =
                      if ix >= nx then ()
                      else
                        let val cx = minX + (Real.fromInt ix + 0.5) * cellSize
                        in push (mkCell (cx, cy, half0)); seedX (ix + 1) end
                  in
                    seedX 0; seedY (iy + 1)
                  end
              val () = seedY 0

              fun loop iters =
                if !sz = 0 orelse iters >= 65536 then ()
                else
                  let val c = pop ()
                  in
                    tryBest c;
                    if #d (!best) > 0.0 andalso #maxD c - #d (!best) <= tol then loop (iters + 1)
                    else if #d (!best) <= 0.0 andalso #maxD c <= 0.0 then loop (iters + 1)
                    else
                      let val nh = 0.5 * #h c
                      in
                        if nh <= 0.0 then loop (iters + 1)
                        else
                          (push (mkCell (#x c - nh, #y c - nh, nh));
                           push (mkCell (#x c + nh, #y c - nh, nh));
                           push (mkCell (#x c - nh, #y c + nh, nh));
                           push (mkCell (#x c + nh, #y c + nh, nh));
                           loop (iters + 1))
                      end
                  end
              val () = loop 0
            in
              SOME (Geom2d.pt (#x (!best), #y (!best)))
            end
        end
    end

  fun interiorTrianglePoint (poly : M.polygon_with_holes) : Geom2d.point option =
    let
      val {points, triangles} = M.triangulatePolygon poly
      val nt = Vector.length triangles
      fun pick (i, bestOpt) =
        if i >= nt then bestOpt
        else
          let
            val (ia, ib, ic) = Vector.sub (triangles, i)
            val a = Vector.sub (points, ia)
            val b = Vector.sub (points, ib)
            val c = Vector.sub (points, ic)
            val area2 = Real.abs (M.orient2d (a, b, c))
            val cen = Geom2d.pt ((#x a + #x b + #x c) / 3.0, (#y a + #y b + #y c) / 3.0)
          in
            case bestOpt of
              NONE => pick (i + 1, SOME (area2, cen))
            | SOME (ba, _) => if area2 > ba then pick (i + 1, SOME (area2, cen)) else pick (i + 1, bestOpt)
          end
    in
      Option.map #2 (pick (0, NONE))
    end

  fun polylabel (tol : real, g : G.t) : G.coord option =
    if not (Real.isFinite tol) orelse tol <= 0.0 then
      E.fail (E.InvalidGeometry, "polylabel tolerance must be positive")
    else
      let
        val sh = extractShape g
        fun pickLargest ([], bestOpt) = bestOpt
          | pickLargest (p :: rest, bestOpt) =
              let val a = polyArea2D p
              in
                case bestOpt of
                  NONE => pickLargest (rest, SOME (a, p))
                | SOME (ba, _) => if a > ba then pickLargest (rest, SOME (a, p)) else pickLargest (rest, bestOpt)
              end
      in
        case pickLargest (#polys sh, NONE) of
          NONE => NONE
        | SOME (_, poly) => Option.map G.fromGeom2dPoint (polylabelPoly (tol, poly))
      end

  fun pointOnSurface (g : G.t) : G.coord option =
    let
      val sh = extractShape g
    in
      case #polys sh of
        _ :: _ =>
          let
            fun pickLargest ([], bestOpt) = bestOpt
              | pickLargest (p :: rest, bestOpt) =
                  let val a = polyArea2D p
                  in
                    case bestOpt of
                      NONE => pickLargest (rest, SOME (a, p))
                    | SOME (ba, _) => if a > ba then pickLargest (rest, SOME (a, p)) else pickLargest (rest, bestOpt)
                  end
          in
            case pickLargest (#polys sh, NONE) of
              NONE => NONE
            | SOME (a, poly) =>
                if a <= 0.0 then
                  if Vector.length (#exterior poly) > 0 then
                    SOME (G.fromGeom2dPoint (Vector.sub (#exterior poly, 0)))
                  else NONE
                else
                  let
                    val tol = Real.max (1.0e~9, 0.01 * Math.sqrt a)
                    val cand = polylabelPoly (tol, poly)
                    val verified =
                      case cand of
                        SOME pt =>
                          (case M.pointInPolygonWithHoles (poly, pt) of
                             M.Inside => SOME pt
                           | _ =>
                               (case interiorTrianglePoint poly of
                                  SOME tp => SOME tp
                                | NONE => SOME pt))
                      | NONE => interiorTrianglePoint poly
                  in
                    Option.map G.fromGeom2dPoint verified
                  end
          end
      | [] =>
          (case #lines sh of
             v :: _ =>
               let
                 val n = Vector.length v
                 val total = polylineLength v
               in
                 if n = 0 then NONE
                 else if total <= 0.0 then SOME (G.fromGeom2dPoint (Vector.sub (v, 0)))
                 else
                   let
                     val target = 0.5 * total
                     fun walk (i, acc) =
                       if i >= n - 1 then G.fromGeom2dPoint (Vector.sub (v, n - 1))
                       else
                         let
                           val p = Vector.sub (v, i)
                           val q = Vector.sub (v, i + 1)
                           val d = ptDist (p, q)
                         in
                           if acc + d >= target then
                             let val t = if d <= 0.0 then 0.0 else (target - acc) / d
                             in G.fromGeom2dPoint (Geom2d.lerpPt t (p, q)) end
                           else walk (i + 1, acc + d)
                         end
                   in
                     SOME (walk (0, 0.0))
                   end
               end
           | [] =>
               (case #pts sh of
                  p :: _ => SOME (G.fromGeom2dPoint p)
                | [] => NONE))
    end

  (* ---- Linear referencing ---- *)

  fun interpCoord (t : real, a : G.coord, b : G.coord) : G.coord =
    let
      fun iOpt (NONE, NONE) = NONE
        | iOpt (SOME u, SOME v) = SOME (u + t * (v - u))
        | iOpt (SOME u, NONE) = SOME u
        | iOpt (NONE, SOME v) = SOME v
    in
      {x = #x a + t * (#x b - #x a),
       y = #y a + t * (#y b - #y a),
       z = iOpt (#z a, #z b),
       m = iOpt (#m a, #m b)}
    end

  fun coordSegLen (a : G.coord, b : G.coord) : real =
    let val dx = #x b - #x a val dy = #y b - #y a
    in Math.sqrt (dx * dx + dy * dy) end

  fun extractLinesRaw (g : G.t) : G.coord vector list =
    case #geom g of
      G.LineString cs => [cs]
    | G.MultiLineString ls => Vector.foldr (op ::) [] ls
    | _ => E.fail (E.InvalidGeometry, "Expected LineString or MultiLineString")

  fun totalLinesLen (ls : G.coord vector list) : real =
    List.foldl (fn (cs, acc) =>
      let val n = Vector.length cs
          fun go (i, s) = if i >= n - 1 then s else go (i + 1, s + coordSegLen (Vector.sub (cs, i), Vector.sub (cs, i + 1)))
      in if n < 2 then acc else go (0, acc) end) 0.0 ls

  fun lineInterpolatePoint (line : G.t, frac : real) : G.t =
    let
      val _ =
        if not (Real.isFinite frac) then E.fail (E.InvalidGeometry, "Non-finite fraction")
        else ()
      val f = Real.max (0.0, Real.min (1.0, frac))
      val ls = extractLinesRaw line
      val nonEmpties = List.filter (fn v => Vector.length v > 0) ls
    in
      case nonEmpties of
        [] => G.make (#srid line) (#dim line) (G.Point NONE)
      | cs0 :: _ =>
          let
            val tot = totalLinesLen nonEmpties
          in
            if tot <= 0.0 then G.make (#srid line) (#dim line) (G.Point (SOME (Vector.sub (cs0, 0))))
            else
              let
                val target = f * tot
                fun findAt (dRem, []) = Vector.sub (cs0, 0)
                  | findAt (dRem, cs :: rest) =
                      let val n = Vector.length cs
                          fun segs (i, rem) =
                            if i >= n - 1 then findAt (rem, rest)
                            else
                              let
                                val a = Vector.sub (cs, i)
                                val b = Vector.sub (cs, i + 1)
                                val l = coordSegLen (a, b)
                              in
                                if rem <= l orelse (i = n - 2 andalso List.null rest) then
                                  let val t = if l <= 0.0 then 0.0 else Real.min (1.0, rem / l)
                                  in interpCoord (t, a, b) end
                                else segs (i + 1, rem - l)
                              end
                      in segs (0, dRem) end
                val pt = findAt (target, nonEmpties)
              in
                G.make (#srid line) (#dim line) (G.Point (SOME pt))
              end
          end
    end

  fun lineLocatePoint (line : G.t, ptGeom : G.t) : real =
    let
      val _ = checkSrid (line, ptGeom)
      val pt =
        case #geom ptGeom of
          G.Point (SOME c) =>
            if G.isFiniteCoord c then G.toGeom2dPoint c
            else E.fail (E.InvalidGeometry, "lineLocatePoint requires a finite Point")
        | _ => E.fail (E.InvalidGeometry, "lineLocatePoint requires a non-empty Point")
      val ls = extractLinesRaw line
      val tot = totalLinesLen ls
    in
      if tot <= 0.0 then 0.0
      else
        let
          fun scan ([], _, bPos, _) = bPos
            | scan (cs :: rest, accLen, bPos, bD) =
                let
                  val n = Vector.length cs
                  fun segs (i, curLen, bp, bd) =
                    if i >= n - 1 then scan (rest, curLen, bp, bd)
                    else
                      let
                        val a = G.toGeom2dPoint (Vector.sub (cs, i))
                        val b = G.toGeom2dPoint (Vector.sub (cs, i + 1))
                        val dx = #x b - #x a
                        val dy = #y b - #y a
                        val sc = Real.max (Real.abs dx, Real.abs dy)
                        val l = ptDist (a, b)
                        val t =
                          if not (Real.isFinite sc) orelse sc <= 1.0e~30 then 0.0
                          else
                            let
                              val sdx = dx / sc
                              val sdy = dy / sc
                              val sl2 = sdx * sdx + sdy * sdy
                            in
                              Real.max (0.0, Real.min (1.0,
                                (((#x pt - #x a) / sc) * sdx + ((#y pt - #y a) / sc) * sdy) / sl2))
                            end
                        val proj = Geom2d.pt (#x a + t * dx, #y a + t * dy)
                        val d = ptDist (pt, proj)
                        val pos = curLen + t * l
                      in
                        if d < bd then segs (i + 1, curLen + l, pos, d)
                        else segs (i + 1, curLen + l, bp, bd)
                      end
                in
                  segs (0, accLen, bPos, bD)
                end
          val bestPos = scan (ls, 0.0, 0.0, Real.posInf)
        in
          Real.max (0.0, Real.min (1.0, bestPos / tot))
        end
    end

  fun lineSubstring (line : G.t, startFrac : real, endFrac : real) : G.t =
    let
      val _ =
        if not (Real.isFinite startFrac andalso Real.isFinite endFrac) then
          E.fail (E.InvalidGeometry, "Non-finite substring fraction")
        else ()
      val f0 = Real.max (0.0, Real.min (1.0, startFrac))
      val f1 = Real.max (0.0, Real.min (1.0, endFrac))
      val ls = extractLinesRaw line
      val tot = totalLinesLen ls
    in
      if f0 > f1 orelse tot <= 0.0 then
        G.make (#srid line) (#dim line) (G.LineString (Vector.fromList []))
      else if Real.== (f0, f1) then
        let val pt = case #geom (lineInterpolatePoint (line, f0)) of G.Point (SOME c) => c | _ => G.xy (0.0, 0.0)
        in G.make (#srid line) (#dim line) (G.LineString (Vector.fromList [pt])) end
      else
        let
          val dStart = f0 * tot
          val dEnd = f1 * tot
          val parts = ref ([] : G.coord vector list)
          fun pushCoord (c, acc) =
            case acc of
              [] => [c]
            | prev :: _ => if G.coordEqual (prev, c) then acc else c :: acc
          fun scan ([], _) = ()
            | scan (cs :: rest, curLen) =
                let
                  val n = Vector.length cs
                  val curPart = ref ([] : G.coord list)
                  fun flush () =
                    case !curPart of
                      _ :: _ :: _ => (parts := Vector.fromList (List.rev (!curPart)) :: !parts; curPart := [])
                    | _ => curPart := []
                  fun segs (i, cLen) =
                    if i >= n - 1 then (flush (); scan (rest, cLen))
                    else
                      let
                        val a = Vector.sub (cs, i)
                        val b = Vector.sub (cs, i + 1)
                        val l = coordSegLen (a, b)
                        val nextLen = cLen + l
                      in
                        if l > 0.0 andalso nextLen >= dStart andalso cLen <= dEnd then
                          let
                            val t0 = if cLen < dStart then (dStart - cLen) / l else 0.0
                            val t1 = if nextLen > dEnd then (dEnd - cLen) / l else 1.0
                          in
                            if t0 <= t1 then
                              let
                                val c0 = if Real.== (t0, 0.0) then a else interpCoord (t0, a, b)
                                val c1 = if Real.== (t1, 1.0) then b else interpCoord (t1, a, b)
                              in
                                curPart := pushCoord (c1, pushCoord (c0, !curPart))
                              end
                            else ();
                            if nextLen >= dEnd then flush () else ()
                          end
                        else ();
                        segs (i + 1, nextLen)
                      end
                in
                  segs (0, curLen)
                end
          val () = scan (ls, 0.0)
          val resParts = List.rev (!parts)
        in
          case resParts of
            [] => G.make (#srid line) (#dim line) (G.LineString (Vector.fromList []))
          | [single] => G.make (#srid line) (#dim line) (G.LineString single)
          | many => G.make (#srid line) (#dim line) (G.MultiLineString (Vector.fromList many))
        end
    end

  (* ---- Hulls, Delaunay, Voronoi, MBR, MBC ---- *)

  fun closeRing2D (pts : Geom2d.point vector) : G.coord vector =
    let val n = Vector.length pts
    in
      if n = 0 then Vector.fromList []
      else Vector.tabulate (n + 1, fn i => G.fromGeom2dPoint (Vector.sub (pts, i mod n)))
    end

  fun convexHull (g : G.t) : G.t =
    let
      val pts = Vector.fromList (shapeVertices (extractShape g))
      val h = M.convexHull pts
      val m = Vector.length h
      val gm =
        if m = 0 then G.Polygon NONE
        else if m = 1 then G.Point (SOME (G.fromGeom2dPoint (Vector.sub (h, 0))))
        else if m = 2 then G.LineString (Vector.map G.fromGeom2dPoint h)
        else G.Polygon (SOME {exterior = closeRing2D h, holes = Vector.fromList []})
    in
      G.make (#srid g) G.XY gm
    end

  (* Duckham et al. (2008) chi-shape concave hull over Geom2dMesh.delaunay. *)
  fun concaveHull (ratio : real, g : G.t) : G.t =
    let
      val _ =
        if not (Real.isFinite ratio) then E.fail (E.InvalidGeometry, "concaveHull ratio must be finite")
        else ()
      val r = Real.max (0.0, Real.min (1.0, ratio))
      val sh = extractShape g
      val rawPts = Vector.fromList (shapeVertices sh)
      val del = M.delaunay rawPts
      val pts = #points del
      val tris = #triangles del
      val nt = Vector.length tris
    in
      if nt = 0 orelse r >= 1.0 then convexHull g
      else
        let
          val np = Vector.length pts
          val active = Array.array (nt, true)
          fun canon (u, v) = if u < v then (u, v) else (v, u)
          fun edgeLen (u, v) = ptDist (Vector.sub (pts, u), Vector.sub (pts, v))

          val allEdgesRef = ref ([] : (int * int * int) list)
          val minLen = ref Real.posInf
          val maxLen = ref 0.0
          val () = Vector.appi (fn (ti, (a, b, c)) =>
            let
              fun reg (u, v) =
                let
                  val (x, y) = canon (u, v)
                  val l = edgeLen (x, y)
                in
                  if l < !minLen then minLen := l else ();
                  if l > !maxLen then maxLen := l else ();
                  allEdgesRef := (x, y, ti) :: !allEdgesRef
                end
            in
              reg (a, b); reg (b, c); reg (c, a)
            end) tris

          val threshold = !minLen + r * (!maxLen - !minLen)
          val sortedERefs = mergeSort (fn ((a1, b1, _), (a2, b2, _)) =>
            case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) (!allEdgesRef)

          (* Build edge table: (u, v, t1, t2Opt) *)
          fun buildUniqueEdges ([], acc) = List.rev acc
            | buildUniqueEdges ((u, v, t1) :: rest, acc) =
                (case rest of
                   (u2, v2, t2) :: tail =>
                     if u = u2 andalso v = v2 then buildUniqueEdges (tail, (u, v, t1, SOME t2) :: acc)
                     else buildUniqueEdges (rest, (u, v, t1, NONE) :: acc)
                 | [] => buildUniqueEdges ([], (u, v, t1, NONE) :: acc))

          val uniqueEdges = Vector.fromList (buildUniqueEdges (sortedERefs, []))
          val ne = Vector.length uniqueEdges
          val edgeByVert = Array.array (np, [] : int list)
          val () = Vector.appi (fn (ei, (u, v, _, _)) =>
            (Array.update (edgeByVert, u, ei :: Array.sub (edgeByVert, u));
             Array.update (edgeByVert, v, ei :: Array.sub (edgeByVert, v)))) uniqueEdges

          fun findEdgeId (u, v) =
            let val (x, y) = canon (u, v)
            in
              List.find (fn ei =>
                let val (eu, ev, _, _) = Vector.sub (uniqueEdges, ei)
                in eu = x andalso ev = y end) (Array.sub (edgeByVert, x))
            end

          val edgeCount = Array.array (ne, 0)
          val () = Vector.appi (fn (ei, (_, _, _, t2Opt)) =>
            Array.update (edgeCount, ei, case t2Opt of SOME _ => 2 | NONE => 1)) uniqueEdges

          val onBoundary = Array.array (np, false)
          val () = Vector.appi (fn (ei, (u, v, _, t2Opt)) =>
            case t2Opt of
              NONE => (Array.update (onBoundary, u, true); Array.update (onBoundary, v, true))
            | SOME _ => ()) uniqueEdges

          fun activeTriOfEdge ei =
            let val (_, _, t1, t2Opt) = Vector.sub (uniqueEdges, ei)
            in
              if Array.sub (active, t1) then SOME t1
              else
                case t2Opt of
                  SOME t2 => if Array.sub (active, t2) then SOME t2 else NONE
                | NONE => NONE
            end

          fun thirdVertex ((a, b, c), u, v) =
            if (a = u andalso b = v) orelse (a = v andalso b = u) then c
            else if (b = u andalso c = v) orelse (b = v andalso c = u) then a
            else b

          (* Max-heap of boundary edge indices ordered by edge length. *)
          val hCap = ref (Int.max (32, ne))
          val heap = ref (Array.array (!hCap, (0.0, 0)))
          val hSz = ref 0
          fun hEnsure () =
            if !hSz < !hCap then ()
            else
              let
                val oc = !hCap val nc = oc * 2
                val na = Array.array (nc, (0.0, 0))
                fun cp i = if i >= oc then () else (Array.update (na, i, Array.sub (!heap, i)); cp (i + 1))
              in cp 0; hCap := nc; heap := na end
          fun hSwap (i, j) =
            let val t = Array.sub (!heap, i)
            in Array.update (!heap, i, Array.sub (!heap, j)); Array.update (!heap, j, t) end
          fun hUp i =
            if i <= 0 then ()
            else
              let val p = (i - 1) div 2
              in if #1 (Array.sub (!heap, i)) > #1 (Array.sub (!heap, p)) then (hSwap (i, p); hUp p) else () end
          fun hDown i =
            let
              val n = !hSz val l = 2 * i + 1 val r = l + 1
              val b1 = if l < n andalso #1 (Array.sub (!heap, l)) > #1 (Array.sub (!heap, i)) then l else i
              val b = if r < n andalso #1 (Array.sub (!heap, r)) > #1 (Array.sub (!heap, b1)) then r else b1
            in
              if b <> i then (hSwap (i, b); hDown b) else ()
            end
          fun hPush item =
            let val () = hEnsure () val pos = !hSz
            in Array.update (!heap, pos, item); hSz := pos + 1; hUp pos end
          fun hPop () =
            let val top = Array.sub (!heap, 0) val last = !hSz - 1
            in hSz := last; if last > 0 then (Array.update (!heap, 0, Array.sub (!heap, last)); hDown 0) else (); top end

          val () = Vector.appi (fn (ei, (u, v, _, _)) =>
            if Array.sub (edgeCount, ei) = 1 then hPush (edgeLen (u, v), ei) else ()) uniqueEdges

          val remainingTris = ref nt
          fun peelLoop () =
            if !hSz = 0 orelse !remainingTris <= 1 then ()
            else
              let val (l, ei) = hPop ()
              in
                if l <= threshold then ()
                else if Array.sub (edgeCount, ei) <> 1 then peelLoop ()
                else
                  case activeTriOfEdge ei of
                    NONE => peelLoop ()
                  | SOME ti =>
                      let
                        val (u, v, _, _) = Vector.sub (uniqueEdges, ei)
                        val tri = Vector.sub (tris, ti)
                        val w = thirdVertex (tri, u, v)
                      in
                        if Array.sub (onBoundary, w) then peelLoop ()
                        else
                          let
                            val e1 = Option.valOf (findEdgeId (u, w))
                            val e2 = Option.valOf (findEdgeId (v, w))
                          in
                            Array.update (active, ti, false);
                            remainingTris := !remainingTris - 1;
                            Array.update (edgeCount, ei, 0);
                            Array.update (edgeCount, e1, Array.sub (edgeCount, e1) - 1);
                            Array.update (edgeCount, e2, Array.sub (edgeCount, e2) - 1);
                            Array.update (onBoundary, w, true);
                            if Array.sub (edgeCount, e1) = 1 then hPush (edgeLen (u, w), e1) else ();
                            if Array.sub (edgeCount, e2) = 1 then hPush (edgeLen (v, w), e2) else ();
                            peelLoop ()
                          end
                      end
              end
          val () = peelLoop ()

          (* Trace boundary directed edges from remaining active triangles. *)
          val nextV = Array.array (np, ~1)
          val startV = ref ~1
          val () = Vector.appi (fn (ti, (a, b, c)) =>
            if Array.sub (active, ti) then
              let
                fun checkDir (u, v) =
                  case findEdgeId (u, v) of
                    SOME ei =>
                      if Array.sub (edgeCount, ei) = 1 then
                        (Array.update (nextV, u, v); if !startV < 0 then startV := u else ())
                      else ()
                  | NONE => ()
              in
                if M.orient2d (Vector.sub (pts, a), Vector.sub (pts, b), Vector.sub (pts, c)) >= 0.0 then
                  (checkDir (a, b); checkDir (b, c); checkDir (c, a))
                else
                  (checkDir (a, c); checkDir (c, b); checkDir (b, a))
              end
            else ()) tris

          fun trace (cur, acc, steps) =
            if cur < 0 orelse steps > np then []
            else if cur = !startV andalso not (List.null acc) then List.rev acc
            else trace (Array.sub (nextV, cur), Vector.sub (pts, cur) :: acc, steps + 1)
          val ringPts = Vector.fromList (trace (!startV, [], 0))
        in
          if Vector.length ringPts < 3 then convexHull g
          else G.make (#srid g) G.XY
                 (G.Polygon (SOME {exterior = closeRing2D ringPts, holes = Vector.fromList []}))
        end
    end

  fun delaunay (g : G.t) : G.t =
    let
      val pts = Vector.fromList (shapeVertices (extractShape g))
      val d = M.delaunay pts
      val dPts = #points d
      val tris = #triangles d
      val srid = #srid g
    in
      if Vector.length tris > 0 then
        let
          val polys = Vector.map (fn (a, b, c) =>
            let
              val pa = G.fromGeom2dPoint (Vector.sub (dPts, a))
              val pb = G.fromGeom2dPoint (Vector.sub (dPts, b))
              val pc = G.fromGeom2dPoint (Vector.sub (dPts, c))
            in
              G.Polygon (SOME {
                exterior = Vector.fromList [pa, pb, pc, pa],
                holes = Vector.fromList []
              })
            end) tris
        in
          G.make srid G.XY (G.GeometryCollection polys)
        end
      else if Vector.length (#edges d) > 0 then
        let
          val lines = Vector.map (fn (a, b) =>
            G.LineString (Vector.fromList [
              G.fromGeom2dPoint (Vector.sub (dPts, a)),
              G.fromGeom2dPoint (Vector.sub (dPts, b))
            ])) (#edges d)
        in
          G.make srid G.XY (G.GeometryCollection lines)
        end
      else
        G.make srid G.XY (G.GeometryCollection (Vector.fromList []))
    end

  fun voronoi (boundsOpt : G.bbox option, g : G.t) : G.t =
    let
      val pts = Vector.fromList (shapeVertices (extractShape g))
      val srid = #srid g
    in
      if Vector.length pts = 0 then
        G.make srid G.XY (G.GeometryCollection (Vector.fromList []))
      else
        let
          val box =
            case boundsOpt of
              SOME b => G.bboxToGeom2d b
            | NONE =>
                let
                  val p0 = Vector.sub (pts, 0)
                  val (minX, minY, maxX, maxY) =
                    Vector.foldl (fn (p, (lx, ly, hx, hy)) =>
                      (Real.min (lx, #x p), Real.min (ly, #y p),
                       Real.max (hx, #x p), Real.max (hy, #y p)))
                      (#x p0, #y p0, #x p0, #y p0) pts
                  val span = Real.max (1.0, Real.max (maxX - minX, maxY - minY))
                in
                  {minX = minX - span, minY = minY - span,
                   maxX = maxX + span, maxY = maxY + span}
                end
          val v = M.voronoi box pts
          val polys =
            List.map (fn cell =>
              G.Polygon (SOME {
                exterior = closeRing2D cell,
                holes = Vector.fromList []
              }))
              (List.filter (fn c => Vector.length c >= 3) (Vector.foldr (op ::) [] (#cells v)))
        in
          G.make srid G.XY (G.GeometryCollection (Vector.fromList polys))
        end
    end

  fun minimumRotatedRectangle (g : G.t) : G.t =
    let
      val pts = Vector.fromList (shapeVertices (extractShape g))
      val srid = #srid g
    in
      case M.minOrientedBox pts of
        NONE => G.make srid G.XY (G.Polygon NONE)
      | SOME b =>
          if #area b <= 0.0 then
            let val c = #corners b
            in
              if #width b <= 0.0 andalso #height b <= 0.0 then
                G.make srid G.XY (G.Point (SOME (G.fromGeom2dPoint (Vector.sub (c, 0)))))
              else if #width b > 0.0 then
                G.make srid G.XY (G.LineString (Vector.fromList [
                  G.fromGeom2dPoint (Vector.sub (c, 0)),
                  G.fromGeom2dPoint (Vector.sub (c, 1))
                ]))
              else
                G.make srid G.XY (G.LineString (Vector.fromList [
                  G.fromGeom2dPoint (Vector.sub (c, 0)),
                  G.fromGeom2dPoint (Vector.sub (c, 3))
                ]))
            end
          else
            G.make srid G.XY (G.Polygon (SOME {
              exterior = closeRing2D (#corners b),
              holes = Vector.fromList []
            }))
    end

  fun minimumBoundingRadius (g : G.t) : {center : G.coord, radius : real} option =
    let val pts = Vector.fromList (shapeVertices (extractShape g))
    in
      case M.minBoundingCircle pts of
        NONE => NONE
      | SOME {center, radius} => SOME {center = G.fromGeom2dPoint center, radius = radius}
    end

  fun minimumBoundingCircle (g : G.t) : G.t =
    let val srid = #srid g
    in
      case minimumBoundingRadius g of
        NONE => G.make srid G.XY (G.Polygon NONE)
      | SOME {center, radius} =>
          if radius <= 0.0 then G.make srid G.XY (G.Point (SOME center))
          else
            let
              (* Circumscribed 64-gon strictly encloses the true minimum bounding disk. *)
              val nSeg = 64
              val rOuter = radius / Math.cos (Math.pi / Real.fromInt nSeg) * (1.0 + 1.0e~12)
            in
              G.make srid G.XY (G.Polygon (SOME {
                exterior = G.linearizeCircle {center = center, radius = rOuter, segments = nSeg},
                holes = Vector.fromList []
              }))
            end
    end
end
