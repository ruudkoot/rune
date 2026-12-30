(* Polymorphic planar R-tree spatial index (filter-and-refine queries, kNN,
   within-distance, dual-tree spatial join), 2D Hilbert and Morton Z-order
   curves, and S2-cell-backed spherical spatial index for `lib/gis`
   (docs/plans/lib/gis.md, M8).

   Implements: GEO_INDEX *)
structure GeoIndex :> GEO_INDEX =
struct
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure GP = GeoPrepared
  structure GS = GeoSphere
  structure S2 = S2Cell
  structure S2D = Geom2dSpatial
  structure BS = BinarySearch
  structure VS = VectorSort
  structure LS = ListSort

  fun failCell msg = E.fail (E.InvalidGridCell, msg)
  fun failGeom msg = E.fail (E.InvalidGeometry, msg)

  (* ---- Planar polymorphic R-tree spatial index ---- *)

  type 'a entry = {
    value : 'a,
    geom : G.t,
    bbox : G.bbox option
  }

  datatype 'a t = Index of {
    tree : S2D.rtree,
    entries : 'a entry IntMap.map,
    nextId : int
  }

  val empty : 'a t = Index {
    tree = S2D.emptyRtree,
    entries = IntMap.empty,
    nextId = 0
  }

  fun finiteBbox (g : G.t) : G.bbox option =
    case G.envelope g of
      NONE => NONE
    | SOME b =>
        if Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
           andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
        then SOME b
        else NONE

  fun bulkLoad (items : ('a * G.t) vector) : 'a t =
    let
      val n = Vector.length items
      fun loop (i, emap, rEntries) =
        if i >= n then
          Index {
            tree = S2D.bulkLoadRtree (Vector.fromList (List.rev rEntries)),
            entries = emap,
            nextId = n
          }
        else
          let
            val (v, g) = Vector.sub (items, i)
            val bOpt = finiteBbox g
            val ent = {value = v, geom = g, bbox = bOpt}
            val emap' = IntMap.insert (emap, i, ent)
            val rEntries' =
              case bOpt of
                SOME b => (i, G.bboxToGeom2d b) :: rEntries
              | NONE => rEntries
          in
            loop (i + 1, emap', rEntries')
          end
    in
      loop (0, IntMap.empty, [])
    end

  fun insert (Index {tree, entries, nextId}, v, g) =
    let
      val bOpt = finiteBbox g
      val ent = {value = v, geom = g, bbox = bOpt}
      val entries' = IntMap.insert (entries, nextId, ent)
      val tree' =
        case bOpt of
          SOME b => S2D.insertRtree (tree, nextId, G.bboxToGeom2d b)
        | NONE => tree
    in
      Index {tree = tree', entries = entries', nextId = nextId + 1}
    end

  fun deleteInBox (idx as Index {tree, entries, nextId}, qbox : G.bbox, pred : 'a -> bool) : 'a t =
    if not (Real.isFinite (#minX qbox) andalso Real.isFinite (#minY qbox)
            andalso Real.isFinite (#maxX qbox) andalso Real.isFinite (#maxY qbox))
       orelse #minX qbox > #maxX qbox orelse #minY qbox > #maxY qbox
    then idx
    else
      let
        val gbox = G.bboxToGeom2d qbox
        val candIds = S2D.queryRtreeBox (tree, gbox)
        fun findMatch [] = NONE
          | findMatch (id :: ids) =
              case IntMap.find (entries, id) of
                SOME ent => if pred (#value ent) then SOME (id, ent) else findMatch ids
              | NONE => findMatch ids
      in
        case findMatch candIds of
          NONE => idx
        | SOME (id, ent) =>
            let
              val entries' = IntMap.remove (entries, id)
              val tree' =
                case #bbox ent of
                  SOME b => S2D.deleteRtree (tree, id, G.bboxToGeom2d b)
                | NONE => tree
            in
              Index {tree = tree', entries = entries', nextId = nextId}
            end
      end

  fun delete (idx, g, pred) =
    case finiteBbox g of
      SOME b => deleteInBox (idx, b, pred)
    | NONE => idx

  fun size (Index {entries, ...}) = IntMap.size entries

  fun bounds (Index {tree, ...}) =
    case S2D.rtreeBounds tree of
      Geom2d.EmptyBox => NONE
    | Geom2d.Box b => SOME (G.bboxFromGeom2d b)

  fun boxToGeom (srid : int option) (b : G.bbox) : G.t =
    if Real.== (#minX b, #maxX b) andalso Real.== (#minY b, #maxY b) then
      G.withSrid srid (G.point (G.xy (#minX b, #minY b)))
    else if Real.== (#minX b, #maxX b) orelse Real.== (#minY b, #maxY b) then
      G.withSrid srid (G.lineString (Vector.fromList [
        G.xy (#minX b, #minY b),
        G.xy (#maxX b, #maxY b)
      ]))
    else
      let
        val ring = Vector.fromList [
          G.xy (#minX b, #minY b),
          G.xy (#maxX b, #minY b),
          G.xy (#maxX b, #maxY b),
          G.xy (#minX b, #maxY b),
          G.xy (#minX b, #minY b)
        ]
      in
        G.withSrid srid (G.polygon {exterior = ring, holes = Vector.fromList []})
      end

  fun queryBox (Index {tree, entries, ...}, b : G.bbox) : ('a * G.t) list =
    if not (Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
            andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b))
       orelse #minX b > #maxX b orelse #minY b > #maxY b
    then []
    else
      let
        val ids = S2D.queryRtreeBox (tree, G.bboxToGeom2d b)
        val prepRect = GP.prepare (boxToGeom NONE b)
        fun refine (id, acc) =
          case IntMap.find (entries, id) of
            NONE => acc
          | SOME ent =>
              if GP.intersects (prepRect, G.withSrid NONE (#geom ent)) then
                (#value ent, #geom ent) :: acc
              else acc
      in
        List.rev (List.foldl refine [] ids)
      end

  fun queryGeom (Index {tree, entries, ...}, q : G.t) : ('a * G.t) list =
    case finiteBbox q of
      NONE => []
    | SOME qb =>
        let
          val ids = S2D.queryRtreeBox (tree, G.bboxToGeom2d qb)
          val prep = GP.prepare q
          fun refine (id, acc) =
            case IntMap.find (entries, id) of
              NONE => acc
            | SOME ent =>
                if GP.intersects (prep, #geom ent) then
                  (#value ent, #geom ent) :: acc
                else acc
        in
          List.rev (List.foldl refine [] ids)
        end

  fun takeK (0, _) = []
    | takeK (_, []) = []
    | takeK (k, x :: xs) = x :: takeK (k - 1, xs)

  fun nearestK (Index {tree, entries, ...}, q : G.t, k : int) : ('a * G.t * real) list =
    if k <= 0 then []
    else
      case finiteBbox q of
        NONE => []
      | SOME qb =>
          let
            val cx = 0.5 * #minX qb + 0.5 * #maxX qb
            val cy = 0.5 * #minY qb + 0.5 * #maxY qb
            val center = Geom2d.pt (cx, cy)
            val qRadius = Geom2d.dist (center, Geom2d.pt (#maxX qb, #maxY qb))
            val initCandIds = List.map #1 (S2D.nearestKRtree (tree, center, Int.max (k, 16)))
            fun evalId id =
              case IntMap.find (entries, id) of
                NONE => NONE
              | SOME ent =>
                  let val d = GT.distance (q, #geom ent)
                  in if Real.isFinite d then SOME (id, #value ent, #geom ent, d) else NONE end
            val initEval = List.mapPartial evalId initCandIds
            val initSorted = LS.sort (fn ((_, _, _, d1), (_, _, _, d2)) => Real.compare (d1, d2)) initEval
          in
            case initSorted of
              [] => []
            | _ =>
                let
                  val topInit = takeK (k, initSorted)
                  val kthDist =
                    if List.length topInit < k then
                      (* If fewer than k finite items in tree, check all tree entries *)
                      Real.posInf
                    else
                      #4 (List.last topInit)
                  val searchR = kthDist + qRadius + 1.0e~12
                  val finalIds =
                    if Real.isFinite searchR then
                      S2D.queryRtreePoint (tree, center, searchR)
                    else
                      S2D.queryRtreeBox (tree,
                        case S2D.rtreeBounds tree of
                          Geom2d.EmptyBox => G.bboxToGeom2d qb
                        | Geom2d.Box tb => tb)
                  val allEval = List.mapPartial evalId finalIds
                  val allSorted = LS.sort (fn ((_, _, _, d1), (_, _, _, d2)) => Real.compare (d1, d2)) allEval
                in
                  List.map (fn (_, v, g, d) => (v, g, d)) (takeK (k, allSorted))
                end
          end

  fun withinDistance (Index {tree, entries, ...}, q : G.t, maxDist : real) : ('a * G.t * real) list =
    if not (Real.isFinite maxDist) orelse maxDist < 0.0 then []
    else
      case finiteBbox q of
        NONE => []
      | SOME qb =>
          let
            val expanded = {
              minX = #minX qb - maxDist,
              minY = #minY qb - maxDist,
              maxX = #maxX qb + maxDist,
              maxY = #maxY qb + maxDist
            }
            val ids = S2D.queryRtreeBox (tree, G.bboxToGeom2d expanded)
            fun refine (id, acc) =
              case IntMap.find (entries, id) of
                NONE => acc
              | SOME ent =>
                  let val d = GT.distance (q, #geom ent)
                  in if Real.isFinite d andalso d <= maxDist then (#value ent, #geom ent, d) :: acc else acc end
          in
            List.rev (List.foldl refine [] ids)
          end

  fun spatialJoin (Index {tree = tA, entries = eA, ...}, Index {tree = tB, entries = eB, ...}) =
    if IntMap.size eA <= IntMap.size eB then
      let
        fun stepEntry (_, entA : 'a entry, acc) =
          case #bbox entA of
            NONE => acc
          | SOME bA =>
              let
                val candIds = S2D.queryRtreeBox (tB, G.bboxToGeom2d bA)
              in
                case candIds of
                  [] => acc
                | _ =>
                    let
                      val prepA = GP.prepare (#geom entA)
                      fun checkB (idB, a) =
                        case IntMap.find (eB, idB) of
                          NONE => a
                        | SOME entB =>
                            if GP.intersects (prepA, #geom entB) then
                              ((#value entA, #geom entA), (#value entB, #geom entB)) :: a
                            else a
                    in
                      List.foldl checkB acc candIds
                    end
              end
      in
        List.rev (IntMap.foldli stepEntry [] eA)
      end
    else
      let
        fun stepEntry (_, entB : 'b entry, acc) =
          case #bbox entB of
            NONE => acc
          | SOME bB =>
              let
                val candIds = S2D.queryRtreeBox (tA, G.bboxToGeom2d bB)
              in
                case candIds of
                  [] => acc
                | _ =>
                    let
                      val prepB = GP.prepare (#geom entB)
                      fun checkA (idA, a) =
                        case IntMap.find (eA, idA) of
                          NONE => a
                        | SOME entA =>
                            if GP.intersects (prepB, #geom entA) then
                              ((#value entA, #geom entA), (#value entB, #geom entB)) :: a
                            else a
                    in
                      List.foldl checkA acc candIds
                    end
              end
      in
        List.rev (IntMap.foldli stepEntry [] eB)
      end

  (* ---- 2D Hilbert and Morton Z-order space-filling curves ---- *)

  fun checkCurveBits bits =
    if bits < 1 orelse bits > 30 then
      failCell ("curve bit order must be in 1..30, got " ^ Int.toString bits)
    else ()

  fun checkCurveCoord (bits, x, y) =
    let
      val maxVal = Word64.<< (0w1, Word.fromInt bits)
      val wx = Word64.fromInt x
      val wy = Word64.fromInt y
    in
      if x < 0 orelse y < 0 orelse wx >= maxVal orelse wy >= maxVal then
        failCell "curve coordinates out of [0, 2^bits - 1]"
      else (wx, wy)
    end

  fun hilbertEncode bits (x, y) =
    let
      val _ = checkCurveBits bits
      val (wx0, wy0) = checkCurveCoord (bits, x, y)
      fun rot (s : Word64.word, wx : Word64.word, wy : Word64.word, rx : Word64.word, ry : Word64.word) =
        if ry = 0w0 then
          let
            val (wx1, wy1) =
              if rx = 0w1 then (s - 0w1 - wx, s - 0w1 - wy)
              else (wx, wy)
          in
            (wy1, wx1)
          end
        else (wx, wy)
      fun loop (k, wx, wy, d : Word64.word) =
        if k < 0 then d
        else
          let
            val s = Word64.<< (0w1, Word.fromInt k)
            val rx = if Word64.andb (wx, s) <> 0w0 then 0w1 else 0w0
            val ry = if Word64.andb (wy, s) <> 0w0 then 0w1 else 0w0
            val q = Word64.xorb (0w3 * rx, ry)
            val d' = d + s * s * q
            val (wx', wy') = rot (s, wx, wy, rx, ry)
          in
            loop (k - 1, wx', wy', d')
          end
    in
      loop (bits - 1, wx0, wy0, 0w0)
    end

  fun hilbertDecode bits (d : Word64.word) : int * int =
    let
      val _ = checkCurveBits bits
      val n = Word64.<< (0w1, Word.fromInt bits)
      fun rot (s : Word64.word, wx : Word64.word, wy : Word64.word, rx : Word64.word, ry : Word64.word) =
        if ry = 0w0 then
          let
            val (wx1, wy1) =
              if rx = 0w1 then (s - 0w1 - wx, s - 0w1 - wy)
              else (wx, wy)
          in
            (wy1, wx1)
          end
        else (wx, wy)
      fun loop (s : Word64.word, t : Word64.word, wx : Word64.word, wy : Word64.word) =
        if s >= n then (Word64.toInt wx, Word64.toInt wy)
        else
          let
            val rx = Word64.andb (0w1, Word64.>> (t, 0w1))
            val ry = Word64.andb (0w1, Word64.xorb (t, rx))
            val (wx1, wy1) = rot (s, wx, wy, rx, ry)
            val wx2 = wx1 + s * rx
            val wy2 = wy1 + s * ry
          in
            loop (Word64.<< (s, 0w1), Word64.>> (t, 0w2), wx2, wy2)
          end
    in
      loop (0w1, d, 0w0, 0w0)
    end

  fun hilbertEncodePoint (b : G.bbox) (x : real, y : real) : Word64.word =
    if not (Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
            andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
            andalso Real.isFinite x andalso Real.isFinite y)
       orelse #minX b > #maxX b orelse #minY b > #maxY b
    then failGeom "invalid bounds or point in GeoIndex.hilbertEncodePoint"
    else
      let
        val maxCoord = 1073741823.0  (* 2^30 - 1, 31-bit safe *)
        val dx = #maxX b - #minX b
        val dy = #maxY b - #minY b
        val fx =
          if dx <= 0.0 then 0.0
          else if Real.isFinite dx then (x - #minX b) / dx
          else (0.5 * x - 0.5 * #minX b) / (0.5 * #maxX b - 0.5 * #minX b)
        val fy =
          if dy <= 0.0 then 0.0
          else if Real.isFinite dy then (y - #minY b) / dy
          else (0.5 * y - 0.5 * #minY b) / (0.5 * #maxY b - 0.5 * #minY b)
        val cx = Real.max (0.0, Real.min (1.0, fx))
        val cy = Real.max (0.0, Real.min (1.0, fy))
        val ix = Int.min (1073741823, Real.floor (cx * maxCoord))
        val iy = Int.min (1073741823, Real.floor (cy * maxCoord))
      in
        hilbertEncode 30 (ix, iy)
      end

  fun mortonEncode bits (x, y) =
    let
      val _ = checkCurveBits bits
      val (wx, wy) = checkCurveCoord (bits, x, y)
      fun loop (k, acc : Word64.word) =
        if k >= bits then acc
        else
          let
            val sh = Word.fromInt k
            val bx = Word64.andb (Word64.>> (wx, sh), 0w1)
            val by = Word64.andb (Word64.>> (wy, sh), 0w1)
            val pair = Word64.orb (bx, Word64.<< (by, 0w1))
          in
            loop (k + 1, Word64.orb (acc, Word64.<< (pair, Word.fromInt (2 * k))))
          end
    in
      loop (0, 0w0)
    end

  fun mortonDecode bits (code : Word64.word) : int * int =
    let
      val _ = checkCurveBits bits
      fun loop (k, wx : Word64.word, wy : Word64.word) =
        if k >= bits then (Word64.toInt wx, Word64.toInt wy)
        else
          let
            val sh = Word.fromInt (2 * k)
            val bx = Word64.andb (Word64.>> (code, sh), 0w1)
            val by = Word64.andb (Word64.>> (code, Word.fromInt (2 * k + 1)), 0w1)
            val kSh = Word.fromInt k
          in
            loop (k + 1, Word64.orb (wx, Word64.<< (bx, kSh)), Word64.orb (wy, Word64.<< (by, kSh)))
          end
    in
      loop (0, 0w0, 0w0)
    end

  (* ---- S2-cell-backed spherical spatial index ---- *)

  structure IdSet = OrdSetFn (struct
    type ord_key = int
    val compare = Int.compare
  end)

  type 'a sphere_entry = {
    value : 'a,
    poly : GS.s2_polygon
  }

  datatype 'a sphere_index = SphereIndex of {
    entries : 'a sphere_entry IntMap.map,
    sortedCells : (Word64.word * int) vector option,
    deltaCells : (Word64.word * int) list,
    nextId : int
  }

  val sphereCoverOpts : S2.coverer_options = {
    minLevel = 0,
    maxLevel = 14,
    levelMod = 1,
    maxCells = 8
  }

  val emptySphere : 'a sphere_index = SphereIndex {
    entries = IntMap.empty,
    sortedCells = NONE,
    deltaCells = [],
    nextId = 0
  }

  fun getSortedVec (NONE) : (Word64.word * int) vector = Vector.fromList []
    | getSortedVec (SOME v) = v

  fun cmpCellPair ((c1 : Word64.word, id1 : int), (c2 : Word64.word, id2 : int)) : order =
    case Word64.compare (c1, c2) of
      EQUAL => Int.compare (id1, id2)
    | ord => ord

  fun cmpCellKey ((c1 : Word64.word, _ : int), key : Word64.word) : order =
    Word64.compare (c1, key)

  fun coverPolyCells (poly : GS.s2_polygon) : S2.t vector =
    if GS.polygonIsEmpty poly then Vector.fromList []
    else S2.coverPolygon sphereCoverOpts poly

  fun bulkLoadSphere (items : ('a * GS.s2_polygon) vector) : 'a sphere_index =
    let
      val n = Vector.length items
      fun loop (i, emap, pairs) =
        if i >= n then
          let
            val sorted = VS.sort cmpCellPair (Vector.fromList pairs)
          in
            SphereIndex {
              entries = emap,
              sortedCells = SOME sorted,
              deltaCells = [],
              nextId = n
            }
          end
        else
          let
            val (v, poly) = Vector.sub (items, i)
            val emap' = IntMap.insert (emap, i, {value = v, poly = poly})
            val cs = coverPolyCells poly
            val pairs' = Vector.foldl (fn (c, acc) => (S2.id c, i) :: acc) pairs cs
          in
            loop (i + 1, emap', pairs')
          end
    in
      loop (0, IntMap.empty, [])
    end

  fun insertSphere (SphereIndex {entries, sortedCells, deltaCells, nextId}, v, poly) =
    let
      val entries' = IntMap.insert (entries, nextId, {value = v, poly = poly})
      val cs = coverPolyCells poly
      val delta' = Vector.foldl (fn (c, acc) => (S2.id c, nextId) :: acc) deltaCells cs
    in
      if List.length delta' >= 256 then
        let
          val sv = getSortedVec sortedCells
          val all = List.revAppend (delta', Vector.foldr (op ::) [] sv)
          val sorted' = VS.sort cmpCellPair (Vector.fromList all)
        in
          SphereIndex {
            entries = entries',
            sortedCells = SOME sorted',
            deltaCells = [],
            nextId = nextId + 1
          }
        end
      else
        SphereIndex {
          entries = entries',
          sortedCells = sortedCells,
          deltaCells = delta',
          nextId = nextId + 1
        }
    end

  fun sphereSize (SphereIndex {entries, ...}) = IntMap.size entries

  fun collectCandidates (sortedCellsOpt : (Word64.word * int) vector option,
                         deltaCells : (Word64.word * int) list,
                         qCells : S2.t vector) : IdSet.set =
    let
      val sortedCells = getSortedVec sortedCellsOpt
      val sLen = Vector.length sortedCells
      fun addCellRange (qc : S2.t, acc : IdSet.set) : IdSet.set =
        let
          val qLvl = S2.level qc
          (* 1. Ancestor cells at levels 0..qLvl *)
          fun checkAnc (l, a) =
            if l > qLvl then a
            else
              let
                val ancId = S2.id (S2.parentAt (l, qc))
                val lo = BS.lowerBound cmpCellKey (sortedCells, ancId)
                fun scanAnc (i, s) =
                  if i >= sLen then s
                  else
                    let val (cid, eid) = Vector.sub (sortedCells, i)
                    in
                      if cid = ancId then scanAnc (i + 1, IdSet.add (s, eid))
                      else s
                    end
              in
                checkAnc (l + 1, scanAnc (lo, a))
              end
          val acc1 = checkAnc (0, acc)
          (* 2. Descendant cells strictly inside qc: [rangeMin, rangeMax] *)
          val rangeMin = S2.id (S2.childBegin qc)
          val rangeMax =
            let
              val e = S2.id (S2.childEnd qc)
            in
              if e > 0w0 then e - 0w1 else e
            end
          val startIdx = BS.lowerBound cmpCellKey (sortedCells, rangeMin)
          fun scanDesc (i, s) =
            if i >= sLen then s
            else
              let val (cid, eid) = Vector.sub (sortedCells, i)
              in
                if cid > rangeMax then s
                else scanDesc (i + 1, IdSet.add (s, eid))
              end
        in
          scanDesc (startIdx, acc1)
        end
      val cand0 = Vector.foldl addCellRange IdSet.empty qCells
      val cand1 = List.foldl (fn ((cid, eid), s) =>
        if S2.isValidId cid andalso Vector.exists (fn qc => S2.intersects (S2.fromId cid, qc)) qCells then
          IdSet.add (s, eid)
        else s) cand0 deltaCells
    in
      cand1
    end

  fun querySphereCap (SphereIndex {entries, sortedCells, deltaCells, ...}, cap : GS.s2_cap) =
    if GS.capIsEmpty cap then []
    else
      let
        val qCells = S2.coverCap sphereCoverOpts cap
        val cands = collectCandidates (sortedCells, deltaCells, qCells)
        fun refine (eid, acc) =
          case IntMap.find (entries, eid) of
            NONE => acc
          | SOME ent =>
              if GS.capIsFull cap then (#value ent, #poly ent) :: acc
              else
                let
                  val rad = GS.capRadiusRad cap
                  val ax = GS.capAxis cap
                  val poly = #poly ent
                  val hit =
                    GS.containsPoint (poly, ax)
                    orelse
                    let
                      val ls = GS.loops poly
                      fun loopHits i =
                        if i >= Vector.length ls then false
                        else
                          let
                            val vs = GS.loopVertices (Vector.sub (ls, i))
                            val vn = Vector.length vs
                            fun edgeHits j =
                              if j >= vn then false
                              else
                                let
                                  val a = Vector.sub (vs, j)
                                  val b = Vector.sub (vs, (j + 1) mod vn)
                                in
                                  GS.pointToEdgeDistanceRad (ax, (a, b)) <= rad + 1.0e~12
                                  orelse edgeHits (j + 1)
                                end
                          in
                            edgeHits 0 orelse loopHits (i + 1)
                          end
                    in
                      loopHits 0
                    end
                in
                  if hit then (#value ent, poly) :: acc else acc
                end
      in
        List.rev (IdSet.foldl refine [] cands)
      end

  fun edgeIntersectsLatLngRect (loLat : real, hiLat : real, loLon : real, hiLon : real,
                                isFullLon : bool, a : GS.s2_point, b : GS.s2_point) : bool =
    let
      val twoPi = 2.0 * Math.pi
      val halfPi = 0.5 * Math.pi
      fun dot3 (u : GS.s2_point, v : GS.s2_point) = #x u * #x v + #y u * #y v + #z u * #z v
      fun cross3 (u : GS.s2_point, v : GS.s2_point) : GS.s2_point = {
        x = #y u * #z v - #z u * #y v,
        y = #z u * #x v - #x u * #z v,
        z = #x u * #y v - #y u * #x v
      }
      fun norm3 (u : GS.s2_point) = Math.sqrt (dot3 (u, u))
      fun lonIn (lon : real) : bool =
        if isFullLon then true
        else if loLon <= hiLon then
          (lon >= loLon - 1.0e~11 andalso lon <= hiLon + 1.0e~11)
          orelse (lon + twoPi >= loLon - 1.0e~11 andalso lon + twoPi <= hiLon + 1.0e~11)
          orelse (lon - twoPi >= loLon - 1.0e~11 andalso lon - twoPi <= hiLon + 1.0e~11)
        else
          lon >= loLon - 1.0e~11 orelse lon <= hiLon + 1.0e~11
      fun ptInRect (p : GS.s2_point) : bool =
        let
          val zc = Real.max (~1.0, Real.min (1.0, #z p))
          val lat = Math.asin zc
        in
          if lat < loLat - 1.0e~11 orelse lat > hiLat + 1.0e~11 then false
          else if Real.abs lat >= halfPi - 1.0e~11 then true
          else lonIn (Math.atan2 (#y p, #x p))
        end
    in
      if ptInRect a orelse ptInRect b then true
      else
        let
          val ab = dot3 (a, b)
          val nRaw = cross3 (a, b)
          val nLen = norm3 nRaw
        in
          if nLen <= 1.0e~15 then false
          else
            let
              val n : GS.s2_point = {x = #x nRaw / nLen, y = #y nRaw / nLen, z = #z nRaw / nLen}
              val theta = Math.atan2 (nLen, ab)
              val u = cross3 (n, a)
              val bn = cross3 (b, n)
              fun onArc (p : GS.s2_point) : bool =
                dot3 (p, u) >= ~1.0e~11 andalso dot3 (p, bn) >= ~1.0e~11
              fun wrap2Pi x =
                let val r = Real.rem (x, twoPi)
                in if r < 0.0 then r + twoPi else r end
              (* 1. Intersections with north and south parallels. *)
              val rZ = Math.sqrt (#z a * #z a + #z u * #z u)
              fun checkParallel (phi : real) : bool =
                if rZ <= 1.0e~15 then false
                else
                  let
                    val s = Math.sin phi
                  in
                    if Real.abs s > rZ + 1.0e~12 then false
                    else
                      let
                        val alpha = Math.atan2 (#z u, #z a)
                        val delta = Math.acos (Real.max (~1.0, Real.min (1.0, s / rZ)))
                        fun testT rawT =
                          let val t = wrap2Pi rawT
                          in
                            if t <= theta + 1.0e~11 orelse t >= twoPi - 1.0e~11 then
                              let
                                val tt = Real.max (0.0, Real.min (theta, if t >= twoPi - 1.0e~11 then 0.0 else t))
                                val ct = Math.cos tt
                                val st = Math.sin tt
                                val p : GS.s2_point = {
                                  x = #x a * ct + #x u * st,
                                  y = #y a * ct + #y u * st,
                                  z = #z a * ct + #z u * st
                                }
                              in
                                ptInRect p
                              end
                            else false
                          end
                      in
                        testT (alpha + delta) orelse testT (alpha - delta)
                      end
                  end
              (* 2. Intersections with west and east meridians when not full-lon. *)
              fun checkMeridian (lam : real) : bool =
                let
                  val m : GS.s2_point = {x = ~(Math.sin lam), y = Math.cos lam, z = 0.0}
                  val qRaw = cross3 (n, m)
                  val qLen = norm3 qRaw
                in
                  if qLen <= 1.0e~15 then
                    onArc (GS.fromLonLatRad (lam, loLat)) orelse onArc (GS.fromLonLatRad (lam, hiLat))
                  else
                    let
                      val q : GS.s2_point = {x = #x qRaw / qLen, y = #y qRaw / qLen, z = #z qRaw / qLen}
                      val nq : GS.s2_point = {x = ~(#x q), y = ~(#y q), z = ~(#z q)}
                    in
                      (onArc q andalso ptInRect q) orelse (onArc nq andalso ptInRect nq)
                    end
                end
            in
              checkParallel loLat orelse checkParallel hiLat
              orelse (not isFullLon andalso (checkMeridian loLon orelse checkMeridian hiLon))
            end
        end
    end

  fun querySphereRect (SphereIndex {entries, sortedCells, deltaCells, ...}, rect : GS.s2_lat_lng_rect) =
    if GS.rectIsEmpty rect then []
    else
      let
        val degToRad = Math.pi / 180.0
        val halfPi = 0.5 * Math.pi
        val qCells = S2.coverRect sphereCoverOpts rect
        val cands = collectCandidates (sortedCells, deltaCells, qCells)
        val b = GS.rectBoundsDeg rect
        val loLat = #loLat b * degToRad
        val hiLat = #hiLat b * degToRad
        val loLon = #loLon b * degToRad
        val hiLon = #hiLon b * degToRad
        val isFullLon = GS.rectIsFull rect orelse (#hiLon b - #loLon b >= 360.0 - 1.0e~9)
        val c0 = GS.fromLonLatRad (loLon, loLat)
        val c1 = GS.fromLonLatRad (hiLon, loLat)
        val c2 = GS.fromLonLatRad (hiLon, hiLat)
        val c3 = GS.fromLonLatRad (loLon, hiLat)
        val midLon =
          if isFullLon then 0.0
          else if loLon <= hiLon then 0.5 * (loLon + hiLon)
          else
            let val m = 0.5 * (loLon + hiLon + 2.0 * Math.pi)
            in if m > Math.pi then m - 2.0 * Math.pi else m end
        val midPt = GS.fromLonLatRad (midLon, 0.5 * (loLat + hiLat))
        val northPole : GS.s2_point = {x = 0.0, y = 0.0, z = 1.0}
        val southPole : GS.s2_point = {x = 0.0, y = 0.0, z = ~1.0}
        val hasNorth = hiLat >= halfPi - 1.0e~11
        val hasSouth = loLat <= ~halfPi + 1.0e~11
        fun refine (eid, acc) =
          case IntMap.find (entries, eid) of
            NONE => acc
          | SOME ent =>
              let
                val poly = #poly ent
              in
                if GS.polygonIsEmpty poly then acc
                else if GS.polygonIsFull poly then (#value ent, poly) :: acc
                else
                  let
                    val ls = GS.loops poly
                    val polyRect = Vector.foldl (fn (lp, r) => GS.rectUnion (r, GS.loopGetRectBound lp)) GS.emptyRect ls
                    val rectHit =
                      if not (GS.rectIntersects (rect, polyRect)) then false
                      else
                        GS.containsPoint (poly, c0)
                        orelse GS.containsPoint (poly, c1)
                        orelse GS.containsPoint (poly, c2)
                        orelse GS.containsPoint (poly, c3)
                        orelse GS.containsPoint (poly, midPt)
                        orelse (hasNorth andalso GS.containsPoint (poly, northPole))
                        orelse (hasSouth andalso GS.containsPoint (poly, southPole))
                        orelse Vector.exists (fn lp =>
                          let
                            val vs = GS.loopVertices lp
                            val vn = Vector.length vs
                            fun scan i =
                              if i >= vn then false
                              else
                                let
                                  val u = Vector.sub (vs, i)
                                  val v = Vector.sub (vs, (i + 1) mod vn)
                                in
                                  GS.rectContains (rect, u)
                                  orelse edgeIntersectsLatLngRect (loLat, hiLat, loLon, hiLon, isFullLon, u, v)
                                  orelse scan (i + 1)
                                end
                          in
                            scan 0
                          end) ls
                  in
                    if rectHit then (#value ent, poly) :: acc else acc
                  end
              end
      in
        List.rev (IdSet.foldl refine [] cands)
      end

  fun querySpherePolygon (SphereIndex {entries, sortedCells, deltaCells, ...}, qPoly : GS.s2_polygon) =
    if GS.polygonIsEmpty qPoly then []
    else
      let
        val qCells = S2.coverPolygon sphereCoverOpts qPoly
        val cands = collectCandidates (sortedCells, deltaCells, qCells)
        fun refine (eid, acc) =
          case IntMap.find (entries, eid) of
            NONE => acc
          | SOME ent =>
              if GS.intersects (qPoly, #poly ent) then (#value ent, #poly ent) :: acc
              else acc
      in
        List.rev (IdSet.foldl refine [] cands)
      end

  fun pointToPolyDistanceRad (pt : GS.s2_point, poly : GS.s2_polygon) : real =
    if GS.polygonIsEmpty poly then Real.posInf
    else if GS.containsPoint (poly, pt) then 0.0
    else
      let
        val ls = GS.loops poly
        fun scanLoop (i, best) =
          if i >= Vector.length ls then best
          else
            let
              val vs = GS.loopVertices (Vector.sub (ls, i))
              val vn = Vector.length vs
              fun scanEdge (j, b) =
                if j >= vn then b
                else
                  let
                    val u = Vector.sub (vs, j)
                    val v = Vector.sub (vs, (j + 1) mod vn)
                    val d = GS.pointToEdgeDistanceRad (pt, (u, v))
                  in
                    scanEdge (j + 1, Real.min (b, d))
                  end
            in
              scanLoop (i + 1, scanEdge (0, best))
            end
      in
        scanLoop (0, 4.0)
      end

  fun nearestKSphere (idx as SphereIndex {entries, ...}, pt : GS.s2_point, k : int) =
    if k <= 0 orelse IntMap.size entries = 0 then []
    else
      let
        (* Expanding spherical cap search, falling back to full scan if fewer than k found *)
        fun tryRadii [] =
              let
                val all = IntMap.foldli (fn (_, ent, acc) =>
                  let val d = pointToPolyDistanceRad (pt, #poly ent)
                  in if Real.isFinite d then (#value ent, #poly ent, d) :: acc else acc end) [] entries
                val sorted = LS.sort (fn ((_, _, d1), (_, _, d2)) => Real.compare (d1, d2)) all
              in
                takeK (k, sorted)
              end
          | tryRadii (r :: rs) =
              let
                val cap = GS.capFromAxisAngle (pt, r)
                val hits = querySphereCap (idx, cap)
                val scored = List.map (fn (v, p) => (v, p, pointToPolyDistanceRad (pt, p))) hits
                val strictCount = List.foldl (fn ((_, _, d), c) => if d <= r then c + 1 else c) 0 scored
              in
                if strictCount >= k then
                  let
                    val sorted = LS.sort (fn ((_, _, d1), (_, _, d2)) => Real.compare (d1, d2)) scored
                  in
                    takeK (k, sorted)
                  end
                else
                  tryRadii rs
              end
      in
        tryRadii [0.01, 0.1, 0.5, 1.5]
      end
end
