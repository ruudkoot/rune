(* Exact 3D convex hull, 3D Bowyer-Watson Delaunay tetrahedralization, 3D alpha
   shapes, minimum bounding spheres, oriented bounding boxes (OBB), and
   GJK/EPA/SAT convex collision queries powered by adaptive-exact `orient3d`
   and `insphere`. *)

(* Implements: MESH_HULL *)
structure MeshHull :> MESH_HULL =
struct
  type convex_hull = {
    mesh : Mesh.t,
    inputVertexIndices : int vector,
    volume : real,
    surfaceArea : real
  }

  type tet_mesh = {
    points : Geom3d.point3 vector,
    tetrahedra : (int * int * int * int) vector,
    boundaryTriangles : (int * int * int) vector
  }

  type bounding_sphere = {
    center : Geom3d.point3,
    radius : real
  }

  type obb = {
    center : Geom3d.point3,
    axisX : Geom3d.vec3,
    axisY : Geom3d.vec3,
    axisZ : Geom3d.vec3,
    halfExtents : Geom3d.vec3
  }

  type gjk_result = {
    intersecting : bool,
    distance : real,
    pointA : Geom3d.point3,
    pointB : Geom3d.point3
  }

  type epa_result = {
    penetrationDepth : real,
    normal : Geom3d.vec3,
    contactA : Geom3d.point3,
    contactB : Geom3d.point3
  }

  (* ---- Shared hash tables and vector helpers ---- *)

  structure EdgeKey =
  struct
    type hash_key = int * int
    fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
    fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
  end

  structure EdgeTable = HashTableFn (EdgeKey)

  structure FaceKey =
  struct
    type hash_key = int * int * int
    fun hash (a, b, c) = Hash.triple (Hash.int, Hash.int, Hash.int) (a, b, c)
    fun same ((a1, b1, c1), (a2, b2, c2)) =
      a1 = a2 andalso b1 = b2 andalso c1 = c2
  end

  structure FaceTable = HashTableFn (FaceKey)

  fun normZero r = if Real.== (r, 0.0) then 0.0 else r

  fun isFinitePt ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteVec ({dx, dy, dz} : Geom3d.vec3) : bool =
    Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz

  fun isZeroVec ({dx, dy, dz} : Geom3d.vec3) : bool =
    Real.== (dx, 0.0) andalso Real.== (dy, 0.0) andalso Real.== (dz, 0.0)

  fun safeUnitTriNormal (a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3) : Geom3d.vec3 =
    let
      val e1 = Geom3d.normalize3 (Geom3d.diff3 (b, a))
      val e2 = Geom3d.normalize3 (Geom3d.diff3 (c, a))
    in
      Geom3d.normalize3 (Geom3d.cross3 (e1, e2))
    end

  fun maxAbsVec ({dx, dy, dz} : Geom3d.vec3) : real =
    Real.max (Real.abs dx, Real.max (Real.abs dy, Real.abs dz))

  fun checkFinitePts (code, label, pts : Geom3d.point3 vector) : unit =
    let
      val n = Vector.length pts
      fun loop i =
        if i >= n then ()
        else if isFinitePt (Vector.sub (pts, i)) then loop (i + 1)
        else
          MeshError.fail (MeshError.Degenerate, code,
            label ^ " contains non-finite coordinates at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkFiniteMat4 (code, m : Geom3d.mat4) : unit =
    let
      val cols = Geom3d.toCols4 m
      fun loop i =
        if i >= 16 then ()
        else if Real.isFinite (Vector.sub (cols, i)) then loop (i + 1)
        else
          MeshError.fail (MeshError.Degenerate, code,
            "transform matrix contains non-finite entries")
    in
      loop 0
    end

  fun midpoint3 (a : Geom3d.point3, b : Geom3d.point3) : Geom3d.point3 =
    {x = 0.5 * (#x a + #x b), y = 0.5 * (#y a + #y b), z = 0.5 * (#z a + #z b)}

  fun pointToVec ({x, y, z} : Geom3d.point3) : Geom3d.vec3 =
    {dx = x, dy = y, dz = z}

  fun vecToPoint ({dx, dy, dz} : Geom3d.vec3) : Geom3d.point3 =
    {x = dx, y = dy, z = dz}

  fun samePtExact (a : Geom3d.point3, b : Geom3d.point3) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b) andalso Real.== (#z a, #z b)

  fun cmpPtIdx ((pa : Geom3d.point3, ia : int), (pb : Geom3d.point3, ib : int)) : order =
    case Real.compare (normZero (#x pa), normZero (#x pb)) of
      EQUAL =>
        (case Real.compare (normZero (#y pa), normZero (#y pb)) of
           EQUAL =>
             (case Real.compare (normZero (#z pa), normZero (#z pb)) of
                EQUAL => Int.compare (ia, ib)
              | ord => ord)
         | ord => ord)
    | ord => ord

  (* Deduplicate exact identical coordinates while keeping first original index
     and preserving input order. *)
  fun dedupPoints (pts : Geom3d.point3 vector) : Geom3d.point3 array * int array =
    let
      val n = Vector.length pts
    in
      if n = 0 then (Array.fromList [], Array.fromList [])
      else
        let
          val tagged = Array.tabulate (n, fn i => (Vector.sub (pts, i), i))
          val () = ArraySort.sort cmpPtIdx tagged
          val uniq = DynArray.new (n, (Geom3d.origin3, 0))
          val first as (p0, i0) = Array.sub (tagged, 0)
          val () = DynArray.push (uniq, first)
          fun collect (k, prevPt) =
            if k >= n then ()
            else
              let
                val cur as (pt, _) = Array.sub (tagged, k)
              in
                if samePtExact (prevPt, pt) then collect (k + 1, prevPt)
                else (DynArray.push (uniq, cur); collect (k + 1, pt))
              end
          val () = collect (1, p0)
          val m = DynArray.length uniq
          val uniqArr = Array.tabulate (m, fn k => DynArray.sub (uniq, k))
          val () = ArraySort.sort (fn ((_, ia), (_, ib)) => Int.compare (ia, ib)) uniqArr
          val uPts = Array.tabulate (m, fn k => #1 (Array.sub (uniqArr, k)))
          val origIdx = Array.tabulate (m, fn k => #2 (Array.sub (uniqArr, k)))
          val _ = i0
        in
          (uPts, origIdx)
        end
    end

  (* Find 4 non-coplanar point indices (i0, i1, i2, i3) with positive
     orient3d (uPts[i0], uPts[i1], uPts[i2], uPts[i3]) > 0.0, or NONE. *)
  fun findInitialSimplex (uPts : Geom3d.point3 array) : (int * int * int * int) option =
    let
      val n = Array.length uPts
    in
      if n < 4 then NONE
      else
        let
          val p0 = Array.sub (uPts, 0)
          fun findExtremals (i, minX, maxX, minY, maxY, minZ, maxZ) =
            if i >= n then [minX, maxX, minY, maxY, minZ, maxZ]
            else
              let
                val p = Array.sub (uPts, i)
                val minX' = if #x p < #x (Array.sub (uPts, minX)) then i else minX
                val maxX' = if #x p > #x (Array.sub (uPts, maxX)) then i else maxX
                val minY' = if #y p < #y (Array.sub (uPts, minY)) then i else minY
                val maxY' = if #y p > #y (Array.sub (uPts, maxY)) then i else maxY
                val minZ' = if #z p < #z (Array.sub (uPts, minZ)) then i else minZ
                val maxZ' = if #z p > #z (Array.sub (uPts, maxZ)) then i else maxZ
              in
                findExtremals (i + 1, minX', maxX', minY', maxY', minZ', maxZ')
              end
          val _ = p0
          val ext = findExtremals (1, 0, 0, 0, 0, 0, 0)
          fun bestPair ([], bestA, bestB, bestD) = (bestA, bestB, bestD)
            | bestPair (a :: rest, bestA, bestB, bestD) =
                let
                  fun inner ([], bA, bB, bD) = (bA, bB, bD)
                    | inner (b :: bs, bA, bB, bD) =
                        let val d = Geom3d.dist3 (Array.sub (uPts, a), Array.sub (uPts, b))
                        in
                          if d > bD then inner (bs, a, b, d)
                          else inner (bs, bA, bB, bD)
                        end
                  val (bA', bB', bD') = inner (rest, bestA, bestB, bestD)
                in
                  bestPair (rest, bA', bB', bD')
                end
          val (i0, i1, maxD) = bestPair (ext, 0, 0, ~1.0)
        in
          if maxD <= 0.0 then NONE
          else
            let
              val a = Array.sub (uPts, i0)
              val b = Array.sub (uPts, i1)
              val abUnit = Geom3d.normalize3 (Geom3d.diff3 (b, a))
              fun bestThird (k, bestK, bestPerp) =
                if k >= n then (bestK, bestPerp)
                else if k = i0 orelse k = i1 then bestThird (k + 1, bestK, bestPerp)
                else
                  let
                    val c = Array.sub (uPts, k)
                    val perp = Geom3d.norm3 (Geom3d.cross3 (abUnit, Geom3d.diff3 (c, a)))
                  in
                    if perp > bestPerp then bestThird (k + 1, k, perp)
                    else bestThird (k + 1, bestK, bestPerp)
                  end
              val (i2, bestPerp) = bestThird (0, ~1, 0.0)
            in
              if i2 < 0 orelse bestPerp <= 0.0 then NONE
              else
                let
                  val c = Array.sub (uPts, i2)
                  fun bestFourth (k, bestK, bestAbsO, bestO) =
                    if k >= n then (bestK, bestO)
                    else if k = i0 orelse k = i1 orelse k = i2 then
                      bestFourth (k + 1, bestK, bestAbsO, bestO)
                    else
                      let
                        val d = Array.sub (uPts, k)
                        val oVal = Geom3d.orient3d (a, b, c, d)
                        val absO = Real.abs oVal
                      in
                        if absO > bestAbsO then bestFourth (k + 1, k, absO, oVal)
                        else bestFourth (k + 1, bestK, bestAbsO, bestO)
                      end
                  val (i3, oVal) = bestFourth (0, ~1, 0.0, 0.0)
                in
                  if i3 < 0 orelse Real.== (oVal, 0.0) then NONE
                  else if oVal > 0.0 then SOME (i0, i1, i2, i3)
                  else SOME (i0, i2, i1, i3)
                end
            end
        end
    end

  (* ---- 3D Convex Hull (QuickHull with exact Geom3d.orient3d) ---- *)

  type qh_face = {
    v0 : int,
    v1 : int,
    v2 : int,
    n0 : int ref,
    n1 : int ref,
    n2 : int ref,
    unitNormal : Geom3d.vec3,
    alive : bool ref,
    outside : int list ref
  }

  fun faceVert (f : qh_face, slot : int) : int =
    case slot of
      0 => #v0 f
    | 1 => #v1 f
    | _ => #v2 f

  fun faceEdge (f : qh_face, slot : int) : int * int =
    case slot of
      0 => (#v0 f, #v1 f)
    | 1 => (#v1 f, #v2 f)
    | _ => (#v2 f, #v0 f)

  fun faceNbr (f : qh_face, slot : int) : int =
    case slot of
      0 => !(#n0 f)
    | 1 => !(#n1 f)
    | _ => !(#n2 f)

  fun setFaceNbr (f : qh_face, slot : int, nbr : int) : unit =
    case slot of
      0 => #n0 f := nbr
    | 1 => #n1 f := nbr
    | _ => #n2 f := nbr

  fun findEdgeSlot (f : qh_face, u : int, v : int) : int =
    if #v0 f = u andalso #v1 f = v then 0
    else if #v1 f = u andalso #v2 f = v then 1
    else if #v2 f = u andalso #v0 f = v then 2
    else
      MeshError.fail (MeshError.Topology, "HULL_TOPOLOGY",
        "broken half-edge twin link in QuickHull")

  fun convexHull (pts : Geom3d.point3 vector) : convex_hull =
    let
      val () = checkFinitePts ("HULL_NONFINITE", "convexHull input", pts)
      val (uPts, origIdx) = dedupPoints pts
      val nu = Array.length uPts
    in
      case findInitialSimplex uPts of
        NONE =>
          MeshError.fail (MeshError.Degenerate, "HULL_DEGENERATE",
            "convexHull requires at least 4 non-coplanar points")
      | SOME (i0, i1, i2, i3) =>
          let
            val faces : qh_face DynArray.t = DynArray.new (64, {
              v0 = 0, v1 = 0, v2 = 0,
              n0 = ref 0, n1 = ref 0, n2 = ref 0,
              unitNormal = Geom3d.zeroVec3,
              alive = ref false,
              outside = ref []
            })

            fun makeFace (a, b, c, na, nb, nc) : int =
              let
                val id = DynArray.length faces
                val pa = Array.sub (uPts, a)
                val pb = Array.sub (uPts, b)
                val pc = Array.sub (uPts, c)
                val uNorm = safeUnitTriNormal (pa, pb, pc)
                val f : qh_face = {
                  v0 = a, v1 = b, v2 = c,
                  n0 = ref na, n1 = ref nb, n2 = ref nc,
                  unitNormal = uNorm,
                  alive = ref true,
                  outside = ref []
                }
              in
                DynArray.push (faces, f);
                id
              end

            (* Initial tetrahedron faces, all outward-CCW:
               orient3d (i0, i1, i2, i3) > 0.0 *)
            val _ = makeFace (i0, i1, i2, 1, 2, 3)
            val _ = makeFace (i0, i3, i1, 3, 2, 0)
            val _ = makeFace (i1, i3, i2, 1, 3, 0)
            val _ = makeFace (i2, i3, i0, 2, 1, 0)

            (* Signed outward distance metric: positive iff point is strictly
               outside outward-CCW face (v0, v1, v2), i.e. orient3d < 0. *)
            fun outwardScore (fid : int, pIdx : int) : real =
              let
                val f = DynArray.sub (faces, fid)
                val pa = Array.sub (uPts, #v0 f)
                val pb = Array.sub (uPts, #v1 f)
                val pc = Array.sub (uPts, #v2 f)
                val pp = Array.sub (uPts, pIdx)
                val oVal = Geom3d.orient3d (pa, pb, pc, pp)
              in
                if oVal < 0.0 then
                  let val d = Geom3d.dot3 (Geom3d.diff3 (pp, pa), #unitNormal f)
                  in
                    if Real.isFinite d andalso d > 0.0 then d
                    else Real.minNormalPos
                  end
                else ~1.0
              end

            fun isVisible (fid : int, pIdx : int) : bool =
              let
                val f = DynArray.sub (faces, fid)
              in
                !(#alive f)
                andalso Geom3d.orient3d (
                  Array.sub (uPts, #v0 f),
                  Array.sub (uPts, #v1 f),
                  Array.sub (uPts, #v2 f),
                  Array.sub (uPts, pIdx)) < 0.0
              end

            val worklist = DynArray.new (32, 0)

            fun assignToFaces (pIdx : int, candFaces : int list) : unit =
              let
                fun best ([], bestF, _) = bestF
                  | best (fid :: rest, bestF, bestScore) =
                      let val sc = outwardScore (fid, pIdx)
                      in
                        if sc > bestScore then best (rest, fid, sc)
                        else best (rest, bestF, bestScore)
                      end
                val bf = best (candFaces, ~1, 0.0)
              in
                if bf >= 0 then
                  let
                    val f = DynArray.sub (faces, bf)
                    val wasEmpty = List.null (!(#outside f))
                  in
                    #outside f := pIdx :: !(#outside f);
                    if wasEmpty then DynArray.push (worklist, bf) else ()
                  end
                else ()
              end

            fun assignInitial k =
              if k >= nu then ()
              else if k = i0 orelse k = i1 orelse k = i2 orelse k = i3 then
                assignInitial (k + 1)
              else
                (assignToFaces (k, [0, 1, 2, 3]); assignInitial (k + 1))

            val () = assignInitial 0

            val visStamp = DynArray.new (64, 0)
            fun ensureStamps targetLen =
              if DynArray.length visStamp >= targetLen then ()
              else (DynArray.push (visStamp, 0); ensureStamps targetLen)
            val stampCounter = ref 0

            fun stepWork () =
              case DynArray.pop worklist of
                NONE => ()
              | SOME fSeed =>
                  let
                    val seedFace = DynArray.sub (faces, fSeed)
                  in
                    if not (!(#alive seedFace)) orelse List.null (!(#outside seedFace)) then
                      stepWork ()
                    else
                      let
                        (* Pick furthest outside point from seedFace *)
                        fun pickFurthest ([], bestP, _) = bestP
                          | pickFurthest (p :: ps, bestP, bestSc) =
                              let val sc = outwardScore (fSeed, p)
                              in
                                if sc > bestSc then pickFurthest (ps, p, sc)
                                else pickFurthest (ps, bestP, bestSc)
                              end
                        val ptsList = !(#outside seedFace)
                        val pEye = pickFurthest (ptsList, hd ptsList, ~1.0)

                        (* BFS visible faces *)
                        val () = stampCounter := !stampCounter + 1
                        val stamp = !stampCounter
                        val () = ensureStamps (DynArray.length faces)
                        val () = DynArray.update (visStamp, fSeed, stamp)

                        val q0 = Queue.enqueue (Queue.empty, fSeed)
                        val visFaces = ref ([] : int list)
                        val startHorizon = ref (NONE : (int * int) option)

                        fun bfs q =
                          case Queue.dequeue q of
                            NONE => ()
                          | SOME (fid, qRest) =>
                              let
                                val f = DynArray.sub (faces, fid)
                                val () = visFaces := fid :: !visFaces
                                fun checkSlot (s, qAcc) =
                                  let
                                    val nbr = faceNbr (f, s)
                                  in
                                    if DynArray.sub (visStamp, nbr) = stamp then qAcc
                                    else if isVisible (nbr, pEye) then
                                      (DynArray.update (visStamp, nbr, stamp);
                                       Queue.enqueue (qAcc, nbr))
                                    else
                                      (case !startHorizon of
                                         NONE => startHorizon := SOME (fid, s)
                                       | SOME _ => ();
                                       qAcc)
                                  end
                                val q1 = checkSlot (0, qRest)
                                val q2 = checkSlot (1, q1)
                                val q3 = checkSlot (2, q2)
                              in
                                bfs q3
                              end
                        val () = bfs q0

                        (* Walk horizon loop in CCW order around visible region *)
                        val (sFace, sSlot) =
                          case !startHorizon of
                            SOME x => x
                          | NONE =>
                              MeshError.fail (MeshError.Topology, "HULL_TOPOLOGY",
                                "QuickHull visible set has no horizon")

                        fun walkHorizon (curF, curS, acc) =
                          let
                            val f = DynArray.sub (faces, curF)
                            val (u, v) = faceEdge (f, curS)
                            val keptF = faceNbr (f, curS)
                            val acc' = (u, v, keptF, curF) :: acc

                            (* Advance around v until hitting next non-visible neighbor *)
                            fun findNext (cF, cS) =
                              let
                                val cfRec = DynArray.sub (faces, cF)
                                val (_, w) = faceEdge (cfRec, cS)
                                val nbr = faceNbr (cfRec, cS)
                              in
                                if DynArray.sub (visStamp, nbr) <> stamp then
                                  (cF, cS)
                                else
                                  let
                                    val nbrRec = DynArray.sub (faces, nbr)
                                    (* In nbr, twin of (v, w) is (w, v) *)
                                    val tSlot = findEdgeSlot (nbrRec, w, v)
                                    val nSlot = (tSlot + 1) mod 3
                                  in
                                    findNext (nbr, nSlot)
                                  end
                              end
                            val candS = (curS + 1) mod 3
                            val (nextF, nextS) = findNext (curF, candS)
                          in
                            if nextF = sFace andalso nextS = sSlot then List.rev acc'
                            else walkHorizon (nextF, nextS, acc')
                          end

                        val horizon = walkHorizon (sFace, sSlot, [])
                        val k = List.length horizon
                        val newIds = Array.array (k, 0)

                        (* Collect orphan points from visible faces and deactivate visible faces *)
                        val orphans =
                          List.foldl (fn (fid, acc) =>
                            let
                              val f = DynArray.sub (faces, fid)
                              val pts = !(#outside f)
                            in
                              #alive f := false;
                              #outside f := [];
                              List.foldl (fn (p, a) =>
                                if p = pEye then a else p :: a) acc pts
                            end) [] (!visFaces)

                        (* Create cone faces *)
                        val _ =
                          ListPair.app (fn (idx, (u, v, keptF, visF)) =>
                            let
                              val nid = makeFace (u, v, pEye, keptF, ~1, ~1)
                              val keptRec = DynArray.sub (faces, keptF)
                              val kSlot = findEdgeSlot (keptRec, v, u)
                            in
                              Array.update (newIds, idx, nid);
                              setFaceNbr (keptRec, kSlot, nid);
                              let val _ = visF in () end
                            end) (List.tabulate (k, fn i => i), horizon)

                        (* Link consecutive cone faces *)
                        fun linkCone i =
                          if i >= k then ()
                          else
                            let
                              val curId = Array.sub (newIds, i)
                              val nextId = Array.sub (newIds, (i + 1) mod k)
                              val prevId = Array.sub (newIds, (i + k - 1) mod k)
                              val fCur = DynArray.sub (faces, curId)
                            in
                              setFaceNbr (fCur, 1, nextId);
                              setFaceNbr (fCur, 2, prevId);
                              linkCone (i + 1)
                            end
                        val () = linkCone 0

                        val newList = List.tabulate (k, fn i => Array.sub (newIds, i))
                      in
                        List.app (fn q => assignToFaces (q, newList)) orphans;
                        stepWork ()
                      end
                  end

            val () = stepWork ()

            (* Compact referenced vertices and build Mesh.t *)
            val vertRemap = Array.array (nu, ~1)
            val hullPts = DynArray.new (32, Geom3d.origin3)
            val hullOrig = DynArray.new (32, 0)
            val triList = DynArray.new (64, 0)

            fun mapVert v =
              let val m = Array.sub (vertRemap, v)
              in
                if m >= 0 then m
                else
                  let val id = DynArray.length hullPts
                  in
                    Array.update (vertRemap, v, id);
                    DynArray.push (hullPts, Array.sub (uPts, v));
                    DynArray.push (hullOrig, Array.sub (origIdx, v));
                    id
                  end
              end

            val nFaces = DynArray.length faces
            fun collectFaces fid =
              if fid >= nFaces then ()
              else
                let val f = DynArray.sub (faces, fid)
                in
                  if !(#alive f) then (
                    DynArray.push (triList, mapVert (#v0 f));
                    DynArray.push (triList, mapVert (#v1 f));
                    DynArray.push (triList, mapVert (#v2 f))
                  ) else ();
                  collectFaces (fid + 1)
                end
            val () = collectFaces 0

            val vCount = DynArray.length hullPts
            val posArr = Array.array (3 * vCount, 0.0)
            fun fillPos i =
              if i >= vCount then ()
              else
                let val p = DynArray.sub (hullPts, i)
                in
                  Array.update (posArr, 3 * i, #x p);
                  Array.update (posArr, 3 * i + 1, #y p);
                  Array.update (posArr, 3 * i + 2, #z p);
                  fillPos (i + 1)
                end
            val () = fillPos 0
            val posVec = RealVector.tabulate (3 * vCount, fn i => Array.sub (posArr, i))
            val idxVec = DynArray.toVector triList
            val mesh = Mesh.fromRaw {
              name = NONE,
              positions = posVec,
              indices = idxVec,
              normals = NONE,
              tangents = NONE,
              texcoords0 = NONE,
              texcoords1 = NONE,
              colors = NONE,
              joints = NONE,
              weights = NONE,
              materialIds = NONE,
              morphTargets = Vector.fromList [],
              customVertexAttrs = [],
              customFaceAttrs = []
            }

            (* Compute exact surface area and translation-invariant volume *)
            val pRef = if vCount > 0 then DynArray.sub (hullPts, 0) else Geom3d.origin3
            val tCount = Vector.length idxVec div 3
            fun accumMetrics (t, areaAcc, vol6Acc) =
              if t >= tCount then (areaAcc, Real.abs vol6Acc / 6.0)
              else
                let
                  val a = DynArray.sub (hullPts, Vector.sub (idxVec, 3 * t))
                  val b = DynArray.sub (hullPts, Vector.sub (idxVec, 3 * t + 1))
                  val c = DynArray.sub (hullPts, Vector.sub (idxVec, 3 * t + 2))
                  val area = Geom3d.triangleArea3 (a, b, c)
                  val ra = Geom3d.diff3 (a, pRef)
                  val rb = Geom3d.diff3 (b, pRef)
                  val rc = Geom3d.diff3 (c, pRef)
                  val v6 = Geom3d.dot3 (ra, Geom3d.cross3 (rb, rc))
                in
                  accumMetrics (t + 1, areaAcc + area, vol6Acc + v6)
                end
            val (surfaceArea, volume) = accumMetrics (0, 0.0, 0.0)
          in
            {
              mesh = mesh,
              inputVertexIndices = DynArray.toVector hullOrig,
              volume = volume,
              surfaceArea = surfaceArea
            }
          end
    end

  fun convexHullMesh (m : Mesh.t) : convex_hull =
    let
      val nv = Mesh.vertexCount m
      val pts = Vector.tabulate (nv, fn i => Mesh.vertexPos (m, i))
    in
      convexHull pts
    end

  (* ---- 3D Bowyer-Watson Delaunay Tetrahedralization with SoS ---- *)

  (* Simulation-of-Simplicity lifting perturbation:
     w_i(eps) = ||p_i||^2 + eps^(2^i), so smaller index dominates.
     Returns true iff pIdx is strictly inside the perturbed circumsphere of
     positively oriented (a, b, c, d) (orient3d(a, b, c, d) > 0.0). *)
  fun insphereSos (uPts : Geom3d.point3 array, a : int, b : int, c : int, d : int, p : int) : bool =
    let
      val pa = Array.sub (uPts, a)
      val pb = Array.sub (uPts, b)
      val pc = Array.sub (uPts, c)
      val pd = Array.sub (uPts, d)
      val pp = Array.sub (uPts, p)
      val det = Geom3d.insphere (pa, pb, pc, pd, pp)
    in
      if det > 0.0 then true
      else if det < 0.0 then false
      else
        let
          (* Exact cofactors of w_i in M_5(a, b, c, d, p):
             -w_p * orient3d(a,b,c,d) + w_d * orient3d(a,b,c,p)
             -w_c * orient3d(a,b,d,p) + w_b * orient3d(a,c,d,p)
             -w_a * orient3d(b,c,d,p) *)
          val terms = Array.fromList [
            (a, fn () => ~(Geom3d.orient3d (pb, pc, pd, pp))),
            (b, fn () => Geom3d.orient3d (pa, pc, pd, pp)),
            (c, fn () => ~(Geom3d.orient3d (pa, pb, pd, pp))),
            (d, fn () => Geom3d.orient3d (pa, pb, pc, pp)),
            (p, fn () => ~(Geom3d.orient3d (pa, pb, pc, pd)))
          ]
          val () = ArraySort.sort (fn ((ia, _), (ib, _)) => Int.compare (ia, ib)) terms
          fun eval k =
            if k >= 5 then false
            else
              let val v = (#2 (Array.sub (terms, k))) ()
              in
                if v > 0.0 then true
                else if v < 0.0 then false
                else eval (k + 1)
              end
        in
          eval 0
        end
    end

  type bw_tet = {
    v0 : int, v1 : int, v2 : int, v3 : int,
    n0 : int ref, n1 : int ref, n2 : int ref, n3 : int ref,
    alive : bool ref
  }

  fun tetVert (t : bw_tet, slot : int) : int =
    case slot of
      0 => #v0 t
    | 1 => #v1 t
    | 2 => #v2 t
    | _ => #v3 t

  fun tetNbr (t : bw_tet, slot : int) : int =
    case slot of
      0 => !(#n0 t)
    | 1 => !(#n1 t)
    | 2 => !(#n2 t)
    | _ => !(#n3 t)

  fun setTetNbr (t : bw_tet, slot : int, nbr : int) : unit =
    case slot of
      0 => #n0 t := nbr
    | 1 => #n1 t := nbr
    | 2 => #n2 t := nbr
    | _ => #n3 t := nbr

  (* Outward-CCW vertex triple of face `slot` opposite `tetVert(t, slot)`:
     face 0: (v1, v3, v2), face 1: (v2, v3, v0),
     face 2: (v0, v3, v1), face 3: (v0, v1, v2) *)
  fun tetFaceVerts (t : bw_tet, slot : int) : int * int * int =
    case slot of
      0 => (#v1 t, #v3 t, #v2 t)
    | 1 => (#v2 t, #v3 t, #v0 t)
    | 2 => (#v0 t, #v3 t, #v1 t)
    | _ => (#v0 t, #v1 t, #v2 t)

  fun findOppSlot (t : bw_tet, a : int, b : int, c : int) : int =
    let
      fun notIn v = v <> a andalso v <> b andalso v <> c
    in
      if notIn (#v0 t) then 0
      else if notIn (#v1 t) then 1
      else if notIn (#v2 t) then 2
      else if notIn (#v3 t) then 3
      else
        MeshError.fail (MeshError.Topology, "DELAUNAY_TOPOLOGY",
          "broken tetrahedron face adjacency in delaunay3d")
    end

  fun sortPair (a, b) = if a <= b then (a, b) else (b, a)

  fun sortTriple (a, b, c) =
    let
      val (x, y) = if a <= b then (a, b) else (b, a)
    in
      if c <= x then (c, x, y)
      else if c <= y then (x, c, y)
      else (x, y, c)
    end

  fun delaunay3d (pts : Geom3d.point3 vector) : tet_mesh =
    let
      val () = checkFinitePts ("DELAUNAY_NONFINITE", "delaunay3d input", pts)
      val (uPts, origIdx) = dedupPoints pts
      val nu = Array.length uPts
    in
      case findInitialSimplex uPts of
        NONE =>
          {
            points = pts,
            tetrahedra = Vector.fromList [],
            boundaryTriangles = Vector.fromList []
          }
      | SOME (i0, i1, i2, i3) =>
          let
            val infV = ~1
            val tets : bw_tet DynArray.t = DynArray.new (nu * 6, {
              v0 = 0, v1 = 0, v2 = 0, v3 = 0,
              n0 = ref 0, n1 = ref 0, n2 = ref 0, n3 = ref 0,
              alive = ref false
            })

            fun makeTet (a, b, c, d, na, nb, nc, nd) : int =
              let
                val id = DynArray.length tets
                val t : bw_tet = {
                  v0 = a, v1 = b, v2 = c, v3 = d,
                  n0 = ref na, n1 = ref nb, n2 = ref nc, n3 = ref nd,
                  alive = ref true
                }
              in
                DynArray.push (tets, t);
                id
              end

            (* Tet 0: finite positive (i0, i1, i2, i3) *)
            val _ = makeTet (i0, i1, i2, i3,   3, 4, 2, 1)
            (* Infinite tets 1..4 *)
            val _ = makeTet (i0, i2, i1, infV, 3, 2, 4, 0)
            val _ = makeTet (i0, i1, i3, infV, 3, 4, 1, 0)
            val _ = makeTet (i1, i2, i3, infV, 4, 2, 1, 0)
            val _ = makeTet (i2, i0, i3, infV, 2, 3, 1, 0)

            fun inConflict (tid : int, pIdx : int) : bool =
              let
                val t = DynArray.sub (tets, tid)
              in
                if #v3 t >= 0 then
                  insphereSos (uPts, #v0 t, #v1 t, #v2 t, #v3 t, pIdx)
                else
                  let
                    val tFinId = !(#n3 t)
                    val s = Geom3d.orient3d (
                      Array.sub (uPts, #v0 t),
                      Array.sub (uPts, #v2 t),
                      Array.sub (uPts, #v1 t),
                      Array.sub (uPts, pIdx))
                  in
                    if s < 0.0 then true
                    else if s > 0.0 then false
                    else inConflict (tFinId, pIdx)
                  end
              end

            val lastFinite = ref 0

            fun findStartConflict (pIdx : int) : int =
              let
                val p = Array.sub (uPts, pIdx)
                val maxWalk = DynArray.length tets + 8
                fun scanAll i =
                  if i >= DynArray.length tets then
                    MeshError.fail (MeshError.Topology, "DELAUNAY_NO_CONFLICT",
                      "internal error: no conflict tetrahedron found")
                  else
                    let val t = DynArray.sub (tets, i)
                    in
                      if !(#alive t) andalso inConflict (i, pIdx) then i
                      else scanAll (i + 1)
                    end
                fun walk (cur, steps) =
                  if steps > maxWalk then scanAll 0
                  else
                    let val t = DynArray.sub (tets, cur)
                    in
                      if not (!(#alive t)) then scanAll 0
                      else if inConflict (cur, pIdx) then cur
                      else if #v3 t < 0 then scanAll 0
                      else
                        let
                          fun pickFace s =
                            if s >= 4 then scanAll 0
                            else
                              let
                                val (a, b, c) = tetFaceVerts (t, s)
                                val oVal = Geom3d.orient3d (
                                  Array.sub (uPts, a),
                                  Array.sub (uPts, b),
                                  Array.sub (uPts, c),
                                  p)
                              in
                                if oVal < 0.0 then walk (tetNbr (t, s), steps + 1)
                                else pickFace (s + 1)
                              end
                        in
                          pickFace 0
                        end
                    end
              in
                walk (!lastFinite, 0)
              end

            val stampArr = DynArray.new (nu * 6, 0)
            fun ensureStamp n =
              if DynArray.length stampArr >= n then ()
              else (DynArray.push (stampArr, 0); ensureStamp n)
            val stampCtr = ref 0

            (* Collect remaining points and shuffle deterministically *)
            val remList = DynArray.new (nu, 0)
            fun gatherRem k =
              if k >= nu then ()
              else (
                if k <> i0 andalso k <> i1 andalso k <> i2 andalso k <> i3 then
                  DynArray.push (remList, k)
                else ();
                gatherRem (k + 1)
              )
            val () = gatherRem 0
            val nRem = DynArray.length remList
            val remArr = Array.tabulate (nRem, fn i => DynArray.sub (remList, i))
            fun shuffle (i, rng) =
              if i <= 0 then ()
              else
                let
                  val (w, rng') = Random.below (Word64.fromInt (i + 1)) rng
                  val j = Word64.toInt w
                  val tmp = Array.sub (remArr, i)
                in
                  Array.update (remArr, i, Array.sub (remArr, j));
                  Array.update (remArr, j, tmp);
                  shuffle (i - 1, rng')
                end
            val () = shuffle (nRem - 1, Random.fromSeed 0wx5EED3D01)

            val facePairTable : (int * int) EdgeTable.table = EdgeTable.new 64

            fun insertPoint (pIdx : int) : unit =
              let
                val startTid = findStartConflict pIdx
                val () = stampCtr := !stampCtr + 1
                val stamp = !stampCtr
                val () = ensureStamp (DynArray.length tets)
                val () = DynArray.update (stampArr, startTid, stamp)

                val q0 = Queue.enqueue (Queue.empty, startTid)
                val cavTets = ref ([] : int list)
                val boundary = ref ([] : (int * int * int * int * int) list)

                fun bfs q =
                  case Queue.dequeue q of
                    NONE => ()
                  | SOME (tid, qRest) =>
                      let
                        val t = DynArray.sub (tets, tid)
                        val () = cavTets := tid :: !cavTets
                        fun checkSlot (s, qAcc) =
                          let
                            val nbr = tetNbr (t, s)
                          in
                            if DynArray.sub (stampArr, nbr) = stamp then qAcc
                            else if inConflict (nbr, pIdx) then
                              (DynArray.update (stampArr, nbr, stamp);
                               Queue.enqueue (qAcc, nbr))
                            else
                              let
                                val (f0, f1, f2) = tetFaceVerts (t, s)
                                val nRec = DynArray.sub (tets, nbr)
                                val nSlot = findOppSlot (nRec, f0, f1, f2)
                              in
                                boundary := (nbr, nSlot, f0, f1, f2) :: !boundary;
                                qAcc
                              end
                          end
                        val q1 = checkSlot (0, qRest)
                        val q2 = checkSlot (1, q1)
                        val q3 = checkSlot (2, q2)
                        val q4 = checkSlot (3, q3)
                      in
                        bfs q4
                      end
                val () = bfs q0

                (* Deactivate cavity tets *)
                val () = List.app (fn tid =>
                  #alive (DynArray.sub (tets, tid)) := false) (!cavTets)

                val () = EdgeTable.clear facePairTable

                fun registerFace (newId, newSlot, u, v) =
                  let val key = sortPair (u, v)
                  in
                    case EdgeTable.find (facePairTable, key) of
                      NONE => EdgeTable.insert (facePairTable, key, (newId, newSlot))
                    | SOME (otherId, otherSlot) =>
                        (setTetNbr (DynArray.sub (tets, newId), newSlot, otherId);
                         setTetNbr (DynArray.sub (tets, otherId), otherSlot, newId);
                         ignore (EdgeTable.remove (facePairTable, key)))
                  end

                val () = List.app (fn (tOut, outSlot, f0, f1, f2) =>
                  let
                    (* Normalize (f0, f1, f2, pIdx) with even parity so infV is in slot 3 if present *)
                    val (a, b, c, d, outSlotInNew) =
                      if f0 = infV then (f1, pIdx, f2, infV, 1)
                      else if f1 = infV then (f0, f2, pIdx, infV, 2)
                      else if f2 = infV then (f1, f0, pIdx, infV, 2)
                      else (f0, f1, f2, pIdx, 3)

                    val newId = makeTet (a, b, c, d, ~1, ~1, ~1, ~1)
                    val newRec = DynArray.sub (tets, newId)
                    val outRec = DynArray.sub (tets, tOut)
                  in
                    if d >= 0 then lastFinite := newId else ();
                    setTetNbr (newRec, outSlotInNew, tOut);
                    setTetNbr (outRec, outSlot, newId);
                    (* Register the 3 internal faces sharing pIdx *)
                    if outSlotInNew = 3 then (
                      registerFace (newId, 0, b, c);
                      registerFace (newId, 1, c, a);
                      registerFace (newId, 2, a, b)
                    ) else if outSlotInNew = 1 then (
                      registerFace (newId, 0, c, infV);
                      registerFace (newId, 2, a, infV);
                      registerFace (newId, 3, a, c)
                    ) else (
                      (* outSlotInNew = 2 *)
                      registerFace (newId, 0, b, infV);
                      registerFace (newId, 1, a, infV);
                      registerFace (newId, 3, a, b)
                    )
                  end) (!boundary)
              in
                ()
              end

            fun insertAll idx =
              if idx >= nRem then ()
              else (insertPoint (Array.sub (remArr, idx)); insertAll (idx + 1))
            val () = insertAll 0

            val nTets = DynArray.length tets
            val outTets = DynArray.new (nTets, (0, 0, 0, 0))
            val outBnd = DynArray.new (64, (0, 0, 0))

            fun collectTets i =
              if i >= nTets then ()
              else
                let val t = DynArray.sub (tets, i)
                in
                  if !(#alive t) andalso #v3 t >= 0 then
                    let
                      val oi0 = Array.sub (origIdx, #v0 t)
                      val oi1 = Array.sub (origIdx, #v1 t)
                      val oi2 = Array.sub (origIdx, #v2 t)
                      val oi3 = Array.sub (origIdx, #v3 t)
                      fun checkBnd s =
                        let
                          val nbr = tetNbr (t, s)
                          val nRec = DynArray.sub (tets, nbr)
                        in
                          if #v3 nRec < 0 then
                            let val (fa, fb, fc) = tetFaceVerts (t, s)
                            in
                              DynArray.push (outBnd, (
                                Array.sub (origIdx, fa),
                                Array.sub (origIdx, fb),
                                Array.sub (origIdx, fc)))
                            end
                          else ()
                        end
                    in
                      DynArray.push (outTets, (oi0, oi1, oi2, oi3));
                      checkBnd 0;
                      checkBnd 1;
                      checkBnd 2;
                      checkBnd 3
                    end
                  else ();
                  collectTets (i + 1)
                end
            val () = collectTets 0
          in
            {
              points = pts,
              tetrahedra = DynArray.toVector outTets,
              boundaryTriangles = DynArray.toVector outBnd
            }
          end
    end

  (* ---- 3D Alpha Shapes ---- *)

  fun tetCircumradiusTest (alpha : real)
      (a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3, d : Geom3d.point3) : bool =
    let
      val uRaw = Geom3d.diff3 (a, d)
      val vRaw = Geom3d.diff3 (b, d)
      val wRaw = Geom3d.diff3 (c, d)
      val s = Real.max (maxAbsVec uRaw, Real.max (maxAbsVec vRaw, maxAbsVec wRaw))
    in
      if s <= 0.0 orelse not (Real.isFinite s) then false
      else
        let
          val invS = 1.0 / s
          val useInv = Real.isFinite invS andalso invS > 0.0
          fun scaleV ({dx, dy, dz} : Geom3d.vec3) : Geom3d.vec3 =
            if useInv then {dx = dx * invS, dy = dy * invS, dz = dz * invS}
            else {dx = dx / s, dy = dy / s, dz = dz / s}
          val u = scaleV uRaw
          val v = scaleV vRaw
          val w = scaleV wRaw
          val vw = Geom3d.cross3 (v, w)
          val wu = Geom3d.cross3 (w, u)
          val uv = Geom3d.cross3 (u, v)
          val denom = 2.0 * Geom3d.dot3 (u, vw)
        in
          if Real.abs denom <= 1.0e~300 orelse not (Real.isFinite denom) then false
          else
            let
              val num =
                Geom3d.addVec3 (
                  Geom3d.scale3 (Geom3d.normSq3 u, vw),
                  Geom3d.addVec3 (
                    Geom3d.scale3 (Geom3d.normSq3 v, wu),
                    Geom3d.scale3 (Geom3d.normSq3 w, uv)))
              val radNorm = Geom3d.norm3 num / Real.abs denom
              val alphaNorm = alpha / s
            in
              if Real.isFinite alphaNorm then radNorm <= alphaNorm
              else s * radNorm <= alpha
            end
        end
    end

  fun alphaShapeFromTets ({alpha} : {alpha : real}) (tets : tet_mesh) : Mesh.t =
    if not (Real.isFinite alpha) then
      MeshError.fail (MeshError.Degenerate, "ALPHA_NONFINITE",
        "alphaShape requires a finite alpha radius")
    else if alpha < 0.0 then Mesh.empty
    else
      let
        val pts = #points tets
        val tetVec = #tetrahedra tets
        val nt = Vector.length tetVec
        val nv = Vector.length pts
        val faceMap : (int * int * int) FaceTable.table = FaceTable.new (nt * 2 + 16)
        val bndFaces = DynArray.new (nt, (0, 0, 0))

        fun addFace (a, b, c) =
          let val key = sortTriple (a, b, c)
          in
            case FaceTable.find (faceMap, key) of
              NONE => FaceTable.insert (faceMap, key, (a, b, c))
            | SOME _ => ignore (FaceTable.remove (faceMap, key))
          end

        fun processTet tIdx =
          if tIdx >= nt then ()
          else
            let
              val (i, j, k, l) = Vector.sub (tetVec, tIdx)
              val pa = Vector.sub (pts, i)
              val pb = Vector.sub (pts, j)
              val pc = Vector.sub (pts, k)
              val pd = Vector.sub (pts, l)
              val kept =
                if Geom3d.orient3d (pa, pb, pc, pd) > 0.0 andalso tetCircumradiusTest alpha (pa, pb, pc, pd) then
                  true
                else false
            in
              if kept then (
                addFace (i, j, k);
                addFace (i, l, j);
                addFace (j, l, k);
                addFace (k, l, i)
              ) else ();
              processTet (tIdx + 1)
            end
        val () = processTet 0

        (* Iterate deterministically over kept tets to collect surviving faces *)
        fun collectSurviving tIdx =
          if tIdx >= nt then ()
          else
            let
              val (i, j, k, l) = Vector.sub (tetVec, tIdx)
              fun checkF (a, b, c) =
                let val key = sortTriple (a, b, c)
                in
                  case FaceTable.remove (faceMap, key) of
                    SOME f => DynArray.push (bndFaces, f)
                  | NONE => ()
                end
            in
              checkF (i, j, k);
              checkF (i, l, j);
              checkF (j, l, k);
              checkF (k, l, i);
              collectSurviving (tIdx + 1)
            end
        val () = collectSurviving 0

        val nf = DynArray.length bndFaces
      in
        if nf = 0 then Mesh.empty
        else
          let
            val remap = Array.array (nv, ~1)
            val compactPts = DynArray.new (nf, Geom3d.origin3)
            val idxArr = DynArray.new (nf * 3, 0)
            fun mapV v =
              let val m = Array.sub (remap, v)
              in
                if m >= 0 then m
                else
                  let val id = DynArray.length compactPts
                  in
                    Array.update (remap, v, id);
                    DynArray.push (compactPts, Vector.sub (pts, v));
                    id
                  end
              end
            fun emitF fIdx =
              if fIdx >= nf then ()
              else
                let val (a, b, c) = DynArray.sub (bndFaces, fIdx)
                in
                  DynArray.push (idxArr, mapV a);
                  DynArray.push (idxArr, mapV b);
                  DynArray.push (idxArr, mapV c);
                  emitF (fIdx + 1)
                end
            val () = emitF 0
            val outV = DynArray.length compactPts
            val posVec = RealVector.tabulate (3 * outV, fn k =>
              let val p = DynArray.sub (compactPts, k div 3)
              in
                case k mod 3 of
                  0 => #x p
                | 1 => #y p
                | _ => #z p
              end)
          in
            Mesh.fromRaw {
              name = NONE,
              positions = posVec,
              indices = DynArray.toVector idxArr,
              normals = NONE,
              tangents = NONE,
              texcoords0 = NONE,
              texcoords1 = NONE,
              colors = NONE,
              joints = NONE,
              weights = NONE,
              materialIds = NONE,
              morphTargets = Vector.fromList [],
              customVertexAttrs = [],
              customFaceAttrs = []
            }
          end
      end

  fun alphaShape cfg pts = alphaShapeFromTets cfg (delaunay3d pts)

  (* ---- Welzl Minimum Bounding Sphere ---- *)

  fun sphereContains (s : bounding_sphere, p : Geom3d.point3) : bool =
    let
      val r = #radius s
      val tol = 1.0e~12 * r
      val d = Geom3d.dist3 (#center s, p)
    in
      d <= r + tol
    end

  fun sphereFrom1 (a : Geom3d.point3) : bounding_sphere =
    {center = a, radius = 0.0}

  fun sphereFrom2 (a : Geom3d.point3, b : Geom3d.point3) : bounding_sphere =
    {center = midpoint3 (a, b), radius = 0.5 * Geom3d.dist3 (a, b)}

  fun sphereFrom3 (a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3) : bounding_sphere =
    let
      val abRaw = Geom3d.diff3 (b, a)
      val acRaw = Geom3d.diff3 (c, a)
      val s = Real.max (maxAbsVec abRaw, maxAbsVec acRaw)
      val fallback =
        let
          val s1 = sphereFrom2 (a, b)
          val s2 = sphereFrom2 (b, c)
          val s3 = sphereFrom2 (c, a)
          val cands = List.filter (fn (sp, pt) => sphereContains (sp, pt)) [(s1, c), (s2, a), (s3, b)]
        in
          case cands of
            [] => s1
          | (best, _) :: rest =>
              #1 (List.foldl (fn (x as (sx, _), acc as (sa, _)) =>
                if #radius sx < #radius sa then x else acc) (best, a) rest)
        end
    in
      if s <= 0.0 orelse not (Real.isFinite s) then fallback
      else
        let
          val invS = 1.0 / s
          val useInv = Real.isFinite invS andalso invS > 0.0
          fun scaleV ({dx, dy, dz} : Geom3d.vec3) : Geom3d.vec3 =
            if useInv then {dx = dx * invS, dy = dy * invS, dz = dz * invS}
            else {dx = dx / s, dy = dy / s, dz = dz / s}
          val ab = scaleV abRaw
          val ac = scaleV acRaw
          val n = Geom3d.cross3 (ab, ac)
          val denom = 2.0 * Geom3d.normSq3 n
        in
          if denom <= 1.0e~300 orelse not (Real.isFinite denom) then fallback
          else
            let
              val offsetNorm = Geom3d.scale3 (1.0 / denom,
                Geom3d.addVec3 (
                  Geom3d.scale3 (Geom3d.normSq3 ac, Geom3d.cross3 (n, ab)),
                  Geom3d.scale3 (Geom3d.normSq3 ab, Geom3d.cross3 (ac, n))))
              val center = Geom3d.add3 (a, Geom3d.scale3 (s, offsetNorm))
              val rad = Real.max (Geom3d.dist3 (center, a),
                          Real.max (Geom3d.dist3 (center, b), Geom3d.dist3 (center, c)))
            in
              if Real.isFinite rad andalso rad < #radius fallback then
                {center = center, radius = rad}
              else fallback
            end
        end
    end

  fun sphereFrom4 (a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3, d : Geom3d.point3)
      : bounding_sphere =
    let
      val uRaw = Geom3d.diff3 (a, d)
      val vRaw = Geom3d.diff3 (b, d)
      val wRaw = Geom3d.diff3 (c, d)
      val s = Real.max (maxAbsVec uRaw, Real.max (maxAbsVec vRaw, maxAbsVec wRaw))
      fun fallback () =
        let
          val s3s = [
            (sphereFrom3 (a, b, c), d),
            (sphereFrom3 (a, b, d), c),
            (sphereFrom3 (a, c, d), b),
            (sphereFrom3 (b, c, d), a)
          ]
          val valid = List.filter (fn (sp, pt) => sphereContains (sp, pt)) s3s
        in
          case valid of
            [] => #1 (hd s3s)
          | (best, _) :: rest =>
              #1 (List.foldl (fn (x as (sx, _), acc as (sa, _)) =>
                if #radius sx < #radius sa then x else acc) (best, d) rest)
        end
    in
      if s <= 0.0 orelse not (Real.isFinite s) then fallback ()
      else
        let
          val invS = 1.0 / s
          val useInv = Real.isFinite invS andalso invS > 0.0
          fun scaleV ({dx, dy, dz} : Geom3d.vec3) : Geom3d.vec3 =
            if useInv then {dx = dx * invS, dy = dy * invS, dz = dz * invS}
            else {dx = dx / s, dy = dy / s, dz = dz / s}
          val u = scaleV uRaw
          val v = scaleV vRaw
          val w = scaleV wRaw
          val vw = Geom3d.cross3 (v, w)
          val wu = Geom3d.cross3 (w, u)
          val uv = Geom3d.cross3 (u, v)
          val denom = 2.0 * Geom3d.dot3 (u, vw)
        in
          if Real.abs denom <= 1.0e~300 orelse not (Real.isFinite denom) then fallback ()
          else
            let
              val num = Geom3d.addVec3 (
                Geom3d.scale3 (Geom3d.normSq3 u, vw),
                Geom3d.addVec3 (
                  Geom3d.scale3 (Geom3d.normSq3 v, wu),
                  Geom3d.scale3 (Geom3d.normSq3 w, uv)))
              val cRel = Geom3d.scale3 (s, Geom3d.scale3 (1.0 / denom, num))
              val center = Geom3d.add3 (d, cRel)
              val rad = Real.max (
                Real.max (Geom3d.dist3 (center, a), Geom3d.dist3 (center, b)),
                Real.max (Geom3d.dist3 (center, c), Geom3d.dist3 (center, d)))
            in
              if Real.isFinite rad then
                let val fb = fallback ()
                in if #radius fb < rad then fb else {center = center, radius = rad} end
              else fallback ()
            end
        end
    end

  fun minBoundingSphere (seed : Word64.word) (pts : Geom3d.point3 vector) : bounding_sphere option =
    let
      val () = checkFinitePts ("SPHERE_NONFINITE", "minBoundingSphere input", pts)
      val n = Vector.length pts
    in
      if n = 0 then NONE
      else
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (pts, i))
          fun shuffle (i, rng) =
            if i <= 0 then ()
            else
              let
                val (w, rng') = Random.below (Word64.fromInt (i + 1)) rng
                val j = Word64.toInt w
                val tmp = Array.sub (arr, i)
              in
                Array.update (arr, i, Array.sub (arr, j));
                Array.update (arr, j, tmp);
                shuffle (i - 1, rng')
              end
          val () = shuffle (n - 1, Random.fromSeed seed)

          fun welzl3 (end3, q1, q2, q3) =
            let
              fun loop (m, s) =
                if m >= end3 then s
                else
                  let val p = Array.sub (arr, m)
                  in
                    if sphereContains (s, p) then loop (m + 1, s)
                    else loop (m + 1, sphereFrom4 (q1, q2, q3, p))
                  end
            in
              loop (0, sphereFrom3 (q1, q2, q3))
            end

          fun welzl2 (end2, q1, q2) =
            let
              fun loop (k, s) =
                if k >= end2 then s
                else
                  let val p = Array.sub (arr, k)
                  in
                    if sphereContains (s, p) then loop (k + 1, s)
                    else loop (k + 1, welzl3 (k, q1, q2, p))
                  end
            in
              loop (0, sphereFrom2 (q1, q2))
            end

          fun welzl1 (end1, q1) =
            let
              fun loop (j, s) =
                if j >= end1 then s
                else
                  let val p = Array.sub (arr, j)
                  in
                    if sphereContains (s, p) then loop (j + 1, s)
                    else loop (j + 1, welzl2 (j, q1, p))
                  end
            in
              loop (0, sphereFrom1 q1)
            end

          fun welzl0 (i, s) =
            if i >= n then s
            else
              let val p = Array.sub (arr, i)
              in
                if sphereContains (s, p) then welzl0 (i + 1, s)
                else welzl0 (i + 1, welzl1 (i, p))
              end

          val s0 = welzl0 (1, sphereFrom1 (Array.sub (arr, 0)))

          (* Guarantee every input point is enclosed within machine precision *)
          val c = #center s0
          fun maxDist (i, rMax) =
            if i >= n then rMax
            else maxDist (i + 1, Real.max (rMax, Geom3d.dist3 (c, Vector.sub (pts, i))))
          val rFinal = maxDist (0, #radius s0)
        in
          SOME {center = c, radius = rFinal}
        end
    end

  (* ---- Oriented Bounding Box (Convex Hull + DiTO-14 / PCA + 2D Calipers) ---- *)

  fun makeOrthonormalBasis (uRaw : Geom3d.vec3, vRaw : Geom3d.vec3)
      : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3 =
    let
      val u0 = Geom3d.normalize3 uRaw
      val u = if Geom3d.normSq3 u0 > 0.0 then u0 else Geom3d.unitX
      val vProj = Geom3d.subVec3 (vRaw, Geom3d.scale3 (Geom3d.dot3 (vRaw, u), u))
      val v0 = Geom3d.normalize3 vProj
      val v =
        if Geom3d.normSq3 v0 > 1.0e~12 then v0
        else
          let
            val cand = if Real.abs (#dx u) < 0.9 then Geom3d.unitX else Geom3d.unitY
          in
            Geom3d.normalize3 (Geom3d.cross3 (u, cand))
          end
      val w = Geom3d.normalize3 (Geom3d.cross3 (u, v))
      val vClean = Geom3d.normalize3 (Geom3d.cross3 (w, u))
    in
      (u, vClean, w)
    end

  fun fitObbToFrame (pts : Geom3d.point3 vector)
      (ax : Geom3d.vec3, ay : Geom3d.vec3, az : Geom3d.vec3) : obb * real * real =
    let
      val n = Vector.length pts
      val p0 = pointToVec (Vector.sub (pts, 0))
      val x0 = Geom3d.dot3 (p0, ax)
      val y0 = Geom3d.dot3 (p0, ay)
      val z0 = Geom3d.dot3 (p0, az)
      fun loop (i, minX, maxX, minY, maxY, minZ, maxZ) =
        if i >= n then (minX, maxX, minY, maxY, minZ, maxZ)
        else
          let
            val p = pointToVec (Vector.sub (pts, i))
            val px = Geom3d.dot3 (p, ax)
            val py = Geom3d.dot3 (p, ay)
            val pz = Geom3d.dot3 (p, az)
          in
            loop (i + 1,
              Real.min (minX, px), Real.max (maxX, px),
              Real.min (minY, py), Real.max (maxY, py),
              Real.min (minZ, pz), Real.max (maxZ, pz))
          end
      val (minX, maxX, minY, maxY, minZ, maxZ) =
        loop (1, x0, x0, y0, y0, z0, z0)
      val hx = Real.max (0.0, 0.5 * (maxX - minX))
      val hy = Real.max (0.0, 0.5 * (maxY - minY))
      val hz = Real.max (0.0, 0.5 * (maxZ - minZ))
      val cx = 0.5 * minX + 0.5 * maxX
      val cy = 0.5 * minY + 0.5 * maxY
      val cz = 0.5 * minZ + 0.5 * maxZ
      val centerVec = Geom3d.addVec3 (
        Geom3d.scale3 (cx, ax),
        Geom3d.addVec3 (Geom3d.scale3 (cy, ay), Geom3d.scale3 (cz, az)))
      val vol = 8.0 * hx * hy * hz
      val area = 8.0 * (hx * hy + hy * hz + hz * hx)
      val box : obb = {
        center = vecToPoint centerVec,
        axisX = ax,
        axisY = ay,
        axisZ = az,
        halfExtents = {dx = hx, dy = hy, dz = hz}
      }
    in
      (box, vol, area)
    end

  fun betterObb (cand as (_, volC : real, areaC : real), best as (_, volB : real, areaB : real)) =
    if Real.isFinite volC andalso Real.isFinite volB then
      if volC < volB * (1.0 - 1.0e~12) then cand
      else if volB < volC * (1.0 - 1.0e~12) then best
      else if areaC < areaB then cand
      else best
    else if Real.isFinite volC then cand
    else if Real.isFinite volB then best
    else if areaC < areaB then cand
    else best

  fun refineObbWithCalipers (samplePts : Geom3d.point3 vector, allPts : Geom3d.point3 vector)
      (initBest : obb * real * real) : obb =
    let
      val n = Vector.length samplePts
      fun rotateAroundAxis (box : obb, axisIdx : int) =
        let
          val (keepAxis, uAxis, vAxis) =
            case axisIdx of
              0 => (#axisX box, #axisY box, #axisZ box)
            | 1 => (#axisY box, #axisZ box, #axisX box)
            | _ => (#axisZ box, #axisX box, #axisY box)
          val proj = Vector.tabulate (n, fn i =>
            let val p = pointToVec (Vector.sub (samplePts, i))
            in Geom2d.pt (Geom3d.dot3 (p, uAxis), Geom3d.dot3 (p, vAxis)) end)
        in
          case Geom2dMesh.minOrientedBox proj of
            NONE => NONE
          | SOME mob =>
              let
                val ang = #angleRad mob
                val c = Math.cos ang
                val s = Math.sin ang
                val uNew = Geom3d.addVec3 (Geom3d.scale3 (c, uAxis), Geom3d.scale3 (s, vAxis))
                val vNew = Geom3d.subVec3 (Geom3d.scale3 (c, vAxis), Geom3d.scale3 (s, uAxis))
                val frame =
                  case axisIdx of
                    0 => makeOrthonormalBasis (keepAxis, uNew)
                  | 1 =>
                      let val (_, _, _) = (vNew, keepAxis, uNew)
                      in makeOrthonormalBasis (vNew, keepAxis) end
                  | _ => makeOrthonormalBasis (uNew, vNew)
              in
                SOME (fitObbToFrame allPts frame)
              end
        end

      fun pass (iter, curBest) =
        if iter >= 3 then #1 curBest
        else
          let
            val b0 =
              case rotateAroundAxis (#1 curBest, 0) of
                NONE => curBest
              | SOME c => betterObb (c, curBest)
            val b1 =
              case rotateAroundAxis (#1 b0, 1) of
                NONE => b0
              | SOME c => betterObb (c, b0)
            val b2 =
              case rotateAroundAxis (#1 b1, 2) of
                NONE => b1
              | SOME c => betterObb (c, b1)
          in
            pass (iter + 1, b2)
          end
    in
      pass (0, initBest)
    end

  fun orientedBoundingBox (pts : Geom3d.point3 vector) : obb option =
    let
      val () = checkFinitePts ("OBB_NONFINITE", "orientedBoundingBox input", pts)
      val n = Vector.length pts
    in
      if n = 0 then NONE
      else
        let
          (* Extract hull vertices if non-degenerate, else use pts *)
          val samplePts =
            let
              val h = convexHull pts
              val hm = #mesh h
              val nv = Mesh.vertexCount hm
            in
              Vector.tabulate (nv, fn i => Mesh.vertexPos (hm, i))
            end
            handle MeshError.MeshError _ => pts

          val ns = Vector.length samplePts

          (* Candidate 1: world axes *)
          val best0 = fitObbToFrame pts (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ)

          (* Candidate 2: PCA via Geom3d.symEigen3x3 with scale normalization *)
          val cMean = Geom3d.centroid3 samplePts
          fun maxCovDelta (i, m) =
            if i >= ns then m
            else
              let
                val p = Vector.sub (samplePts, i)
                val m1 = Real.max (m, Real.abs (#x p - #x cMean))
                val m2 = Real.max (m1, Real.abs (#y p - #y cMean))
                val m3 = Real.max (m2, Real.abs (#z p - #z cMean))
              in
                maxCovDelta (i + 1, m3)
              end
          val covScale = maxCovDelta (0, 0.0)
          val best1 =
            if covScale <= 0.0 orelse not (Real.isFinite covScale) then best0
            else
              let
                val invS = 1.0 / covScale
                val useInv = Real.isFinite invS andalso invS > 0.0
                fun accumCov (i, cxx, cxy, cxz, cyy, cyz, czz) =
                  if i >= ns then (cxx, cxy, cxz, cyy, cyz, czz)
                  else
                    let
                      val p = Vector.sub (samplePts, i)
                      val dx0 = #x p - #x cMean
                      val dy0 = #y p - #y cMean
                      val dz0 = #z p - #z cMean
                      val (dx, dy, dz) =
                        if useInv then (dx0 * invS, dy0 * invS, dz0 * invS)
                        else (dx0 / covScale, dy0 / covScale, dz0 / covScale)
                    in
                      accumCov (i + 1,
                        cxx + dx * dx, cxy + dx * dy, cxz + dx * dz,
                        cyy + dy * dy, cyz + dy * dz, czz + dz * dz)
                    end
                val (cxx, cxy, cxz, cyy, cyz, czz) = accumCov (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                val invN = 1.0 / Real.fromInt (Int.max (1, ns))
                val covMat : Geom3d.mat3 = (
                  (cxx * invN, cxy * invN, cxz * invN),
                  (cxy * invN, cyy * invN, cyz * invN),
                  (cxz * invN, cyz * invN, czz * invN)
                )
                val {vectors = ((_, v01, v02), (_, v11, v12), (_, v21, v22)), ...} =
                  Geom3d.symEigen3x3 covMat
                val e0 = {dx = v02, dy = v12, dz = v22}
                val e1 = {dx = v01, dy = v11, dz = v21}
                val pcaFrame = makeOrthonormalBasis (e0, e1)
              in
                betterObb (fitObbToFrame pts pcaFrame, best0)
              end

          (* Candidate 3: DiTO-14 extremal slab vertices & base triangle frames *)
          val ditoDirs = [
            Geom3d.vec3 (1.0, 0.0, 0.0),
            Geom3d.vec3 (0.0, 1.0, 0.0),
            Geom3d.vec3 (0.0, 0.0, 1.0),
            Geom3d.vec3 (1.0, 1.0, 1.0),
            Geom3d.vec3 (1.0, 1.0, ~1.0),
            Geom3d.vec3 (1.0, ~1.0, 1.0),
            Geom3d.vec3 (1.0, ~1.0, ~1.0)
          ]
          val extPts =
            List.foldl (fn (dir, acc) =>
              let
                fun scan (i, minP, minV, maxP, maxV) =
                  if i >= ns then (minP, maxP)
                  else
                    let
                      val pt = Vector.sub (samplePts, i)
                      val d = Geom3d.dot3 (pointToVec pt, dir)
                    in
                      scan (i + 1,
                        if d < minV then pt else minP,
                        if d < minV then d else minV,
                        if d > maxV then pt else maxP,
                        if d > maxV then d else maxV)
                    end
                val p0 = Vector.sub (samplePts, 0)
                val d0 = Geom3d.dot3 (pointToVec p0, dir)
                val (pMin, pMax) = scan (1, p0, d0, p0, d0)
              in
                pMin :: pMax :: acc
              end) [] ditoDirs
          val extArr = Array.fromList extPts
          val ne = Array.length extArr
          fun findMaxPair (i, j, bA, bB, bD) =
            if i >= ne then (bA, bB)
            else if j >= ne then findMaxPair (i + 1, i + 2, bA, bB, bD)
            else
              let val d = Geom3d.dist3 (Array.sub (extArr, i), Array.sub (extArr, j))
              in
                if d > bD then findMaxPair (i, j + 1, i, j, d)
                else findMaxPair (i, j + 1, bA, bB, bD)
              end
          val (ea, eb) = findMaxPair (0, 1, 0, 0, ~1.0)
          val pA = Array.sub (extArr, ea)
          val pB = Array.sub (extArr, eb)
          val eAB = Geom3d.diff3 (pB, pA)
          val eABUnit = Geom3d.normalize3 eAB
          fun findBestThird (i, bC, bPerp) =
            if i >= ne then bC
            else
              let
                val pC = Array.sub (extArr, i)
                val perp = Geom3d.norm3 (Geom3d.cross3 (eABUnit, Geom3d.diff3 (pC, pA)))
              in
                if perp > bPerp then findBestThird (i + 1, pC, perp)
                else findBestThird (i + 1, bC, bPerp)
              end
          val pC = findBestThird (0, pA, ~1.0)
          val nUnit = safeUnitTriNormal (pA, pB, pC)
          val best2 =
            if isZeroVec nUnit then
              if isZeroVec eABUnit then best1
              else betterObb (fitObbToFrame pts (makeOrthonormalBasis (eABUnit, Geom3d.unitY)), best1)
            else
              let
                val candEdges = [
                  Geom3d.diff3 (pB, pA),
                  Geom3d.diff3 (pC, pB),
                  Geom3d.diff3 (pA, pC)
                ]
                val bTri =
                  List.foldl (fn (edge, acc) =>
                    let val frame = makeOrthonormalBasis (edge, nUnit)
                    in betterObb (fitObbToFrame pts frame, acc) end) best1 candEdges

                (* Also test faces formed with extremal apex along +/- nUnit *)
                fun findApex (i, minP, minV, maxP, maxV) =
                  if i >= ne then [minP, maxP]
                  else
                    let
                      val pt = Array.sub (extArr, i)
                      val d = Geom3d.dot3 (Geom3d.diff3 (pt, pA), nUnit)
                    in
                      findApex (i + 1,
                        if d < minV then pt else minP,
                        if d < minV then d else minV,
                        if d > maxV then pt else maxP,
                        if d > maxV then d else maxV)
                    end
                val apices = findApex (0, pA, 0.0, pA, 0.0)
              in
                List.foldl (fn (q, acc) =>
                  List.foldl (fn ((u, v), acc2) =>
                    let
                      val fN = safeUnitTriNormal (u, v, q)
                    in
                      if isZeroVec fN then acc2
                      else
                        let val frame = makeOrthonormalBasis (Geom3d.diff3 (v, u), fN)
                        in betterObb (fitObbToFrame pts frame, acc2) end
                    end) acc [(pA, pB), (pB, pC), (pC, pA)]) bTri apices
              end

          val finalObb = refineObbWithCalipers (samplePts, pts) best2
        in
          SOME finalObb
        end
    end

  fun obbCorners ({center, axisX, axisY, axisZ, halfExtents} : obb) : Geom3d.point3 vector =
    let
      val sx = Geom3d.scale3 (#dx halfExtents, axisX)
      val sy = Geom3d.scale3 (#dy halfExtents, axisY)
      val sz = Geom3d.scale3 (#dz halfExtents, axisZ)
      fun corner (kx, ky, kz) =
        Geom3d.add3 (center,
          Geom3d.addVec3 (
            Geom3d.scale3 (kx, sx),
            Geom3d.addVec3 (Geom3d.scale3 (ky, sy), Geom3d.scale3 (kz, sz))))
    in
      Vector.fromList [
        corner (~1.0, ~1.0, ~1.0),
        corner ( 1.0, ~1.0, ~1.0),
        corner ( 1.0,  1.0, ~1.0),
        corner (~1.0,  1.0, ~1.0),
        corner (~1.0, ~1.0,  1.0),
        corner ( 1.0, ~1.0,  1.0),
        corner ( 1.0,  1.0,  1.0),
        corner (~1.0,  1.0,  1.0)
      ]
    end

  fun obbToMesh (box : obb) : Mesh.t =
    let
      val corners = obbCorners box
      val rightHanded =
        Geom3d.dot3 (Geom3d.cross3 (#axisX box, #axisY box), #axisZ box) >= 0.0
      val tris =
        if rightHanded then
          Vector.fromList [
            (0, 3, 2), (0, 2, 1),
            (4, 5, 6), (4, 6, 7),
            (0, 1, 5), (0, 5, 4),
            (3, 7, 6), (3, 6, 2),
            (0, 4, 7), (0, 7, 3),
            (1, 2, 6), (1, 6, 5)
          ]
        else
          Vector.fromList [
            (0, 2, 3), (0, 1, 2),
            (4, 6, 5), (4, 7, 6),
            (0, 5, 1), (0, 4, 5),
            (3, 6, 7), (3, 2, 6),
            (0, 7, 4), (0, 3, 7),
            (1, 6, 2), (1, 5, 6)
          ]
    in
      Mesh.fromPointsAndTriangles {positions = corners, triangles = tris}
    end

  (* ---- GJK Distance and EPA Penetration Manifold ---- *)

  type sup_vert = {
    w : Geom3d.point3,
    a : Geom3d.point3,
    b : Geom3d.point3
  }

  fun supportIdx (pts : Geom3d.point3 vector, dir : Geom3d.vec3) : int =
    let
      val n = Vector.length pts
      fun loop (i, bestI, bestD) =
        if i >= n then bestI
        else
          let
            val p = Vector.sub (pts, i)
            val d = Geom3d.dot3 (pointToVec p, dir)
          in
            if d > bestD then loop (i + 1, i, d)
            else loop (i + 1, bestI, bestD)
          end
      val p0 = Vector.sub (pts, 0)
    in
      loop (1, 0, Geom3d.dot3 (pointToVec p0, dir))
    end

  fun supportDiff (ptsA : Geom3d.point3 vector, ptsB : Geom3d.point3 vector, dir : Geom3d.vec3) : sup_vert =
    let
      val a = Vector.sub (ptsA, supportIdx (ptsA, dir))
      val b = Vector.sub (ptsB, supportIdx (ptsB, Geom3d.negVec3 dir))
    in
      {w = vecToPoint (Geom3d.diff3 (a, b)), a = a, b = b}
    end

  fun blendPt (ws : (real * Geom3d.point3) list) : Geom3d.point3 =
    let
      fun loop ([], sx, sy, sz) = {x = sx, y = sy, z = sz}
        | loop ((lam, p) :: rest, sx, sy, sz) =
            loop (rest, sx + lam * #x p, sy + lam * #y p, sz + lam * #z p)
    in
      loop (ws, 0.0, 0.0, 0.0)
    end

  fun sameSupVert (u : sup_vert, v : sup_vert) : bool =
    samePtExact (#w u, #w v)

  fun solveSimplexClosest (simplex : sup_vert list)
      : {verts : sup_vert list, bary : real list, closest : Geom3d.point3, inside : bool} =
    case simplex of
      [v0] =>
        {verts = [v0], bary = [1.0], closest = #w v0, inside = false}
    | [v0, v1] =>
        let
          val a = #w v0
          val b = #w v1
          val ab = Geom3d.diff3 (b, a)
          val len = Geom3d.norm3 ab
        in
          if len <= 0.0 orelse not (Real.isFinite len) then
            {verts = [v0], bary = [1.0], closest = a, inside = false}
          else
            let
              val u = Geom3d.normalize3 ab
              val tRaw = ~(Geom3d.dot3 (pointToVec a, u)) / len
            in
              if tRaw <= 0.0 then
                {verts = [v0], bary = [1.0], closest = a, inside = false}
              else if tRaw >= 1.0 then
                {verts = [v1], bary = [1.0], closest = b, inside = false}
              else
                let val p = Geom3d.lerp3 (a, b, tRaw)
                in
                  {verts = [v0, v1], bary = [1.0 - tRaw, tRaw], closest = p, inside = false}
                end
            end
        end
    | [v0, v1, v2] =>
        let
          val {point, bary = (b0, b1, b2), ...} =
            Geom3d.closestPointTriangle3 ((#w v0, #w v1, #w v2), Geom3d.origin3)
          val pos0 = b0 > 0.0
          val pos1 = b1 > 0.0
          val pos2 = b2 > 0.0
          val (vs, bs) =
            case (pos0, pos1, pos2) of
              (true, true, true) => ([v0, v1, v2], [b0, b1, b2])
            | (true, true, false) => ([v0, v1], [b0, b1])
            | (true, false, true) => ([v0, v2], [b0, b2])
            | (false, true, true) => ([v1, v2], [b1, b2])
            | (true, false, false) => ([v0], [1.0])
            | (false, true, false) => ([v1], [1.0])
            | (false, false, true) => ([v2], [1.0])
            | (false, false, false) => ([v0], [1.0])
        in
          {verts = vs, bary = bs, closest = point, inside = false}
        end
    | [v0, v1, v2, v3] =>
        let
          val oVal = Geom3d.orient3d (#w v0, #w v1, #w v2, #w v3)
          val (a, b, c, d) =
            if oVal >= 0.0 then (v0, v1, v2, v3)
            else (v0, v2, v1, v3)
          val pa = #w a val pb = #w b val pc = #w c val pd = #w d
          val oAbs = Real.abs oVal
          val o3 = Geom3d.orient3d (pa, pb, pc, Geom3d.origin3)
          val o2 = Geom3d.orient3d (pa, pd, pb, Geom3d.origin3)
          val o0 = Geom3d.orient3d (pb, pd, pc, Geom3d.origin3)
          val o1 = Geom3d.orient3d (pc, pd, pa, Geom3d.origin3)
        in
          if oAbs > 0.0 andalso o3 >= 0.0 andalso o2 >= 0.0 andalso o0 >= 0.0 andalso o1 >= 0.0 then
            let
              val sumO = o0 + o1 + o2 + o3
              val inv = if sumO > 0.0 then 1.0 / sumO else 0.25
            in
              {
                verts = [a, b, c, d],
                bary = [o0 * inv, o1 * inv, o2 * inv, o3 * inv],
                closest = Geom3d.origin3,
                inside = true
              }
            end
          else
            let
              val faces = [
                (o3, a, b, c),
                (o2, a, d, b),
                (o0, b, d, c),
                (o1, c, d, a)
              ]
              fun bestFace ([], bestOpt) = bestOpt
                | bestFace ((ov, fa, fb, fc) :: rest, bestOpt) =
                    if ov > 0.0 then bestFace (rest, bestOpt)
                    else
                      let
                        val res = Geom3d.closestPointTriangle3 ((#w fa, #w fb, #w fc), Geom3d.origin3)
                        val cand = (res, fa, fb, fc)
                      in
                        case bestOpt of
                          NONE => bestFace (rest, SOME cand)
                        | SOME (bRes, _, _, _) =>
                            if #distSq res < #distSq bRes then bestFace (rest, SOME cand)
                            else bestFace (rest, bestOpt)
                      end
              val picked =
                case bestFace (faces, NONE) of
                  SOME x => x
                | NONE =>
                    let val res = Geom3d.closestPointTriangle3 ((pa, pb, pc), Geom3d.origin3)
                    in (res, a, b, c) end
              val ({point, bary = (b0, b1, b2), ...}, fa, fb, fc) = picked
              val pos0 = b0 > 0.0
              val pos1 = b1 > 0.0
              val pos2 = b2 > 0.0
              val (vs, bs) =
                case (pos0, pos1, pos2) of
                  (true, true, true) => ([fa, fb, fc], [b0, b1, b2])
                | (true, true, false) => ([fa, fb], [b0, b1])
                | (true, false, true) => ([fa, fc], [b0, b2])
                | (false, true, true) => ([fb, fc], [b1, b2])
                | (true, false, false) => ([fa], [1.0])
                | (false, true, false) => ([fb], [1.0])
                | (false, false, true) => ([fc], [1.0])
                | (false, false, false) => ([fa], [1.0])
            in
              {verts = vs, bary = bs, closest = point, inside = false}
            end
        end
    | _ =>
        MeshError.fail (MeshError.Topology, "GJK_SIMPLEX",
          "invalid GJK simplex size")

  fun transformVerts (code : string, pts : Geom3d.point3 vector, xform : Geom3d.mat4) : Geom3d.point3 vector =
    if Vector.length pts = 0 then
      MeshError.fail (MeshError.Degenerate, code,
        "GJK/EPA requires non-empty convex point sets")
    else
      let
        val () = checkFinitePts (code, "GJK/EPA vertex set", pts)
        val () = checkFiniteMat4 (code, xform)
      in
        Vector.map (fn p => Geom3d.transformPoint4 (xform, p)) pts
      end

  fun shapesScale (ptsA : Geom3d.point3 vector, ptsB : Geom3d.point3 vector) : real =
    let
      fun spanOf pts =
        let
          val p0 = Vector.sub (pts, 0)
          val n = Vector.length pts
          fun loop (i, m) =
            if i >= n then m
            else loop (i + 1, Real.max (m, Geom3d.dist3 (p0, Vector.sub (pts, i))))
        in
          loop (1, 0.0)
        end
      val s = spanOf ptsA + spanOf ptsB + Geom3d.dist3 (Vector.sub (ptsA, 0), Vector.sub (ptsB, 0))
    in
      if Real.isFinite s andalso s > 0.0 then s else Real.minNormalPos
    end

  fun gjkRun (ptsA : Geom3d.point3 vector, ptsB : Geom3d.point3 vector)
      : gjk_result * sup_vert list * real =
    let
      val scale = shapesScale (ptsA, ptsB)
      val d0Raw = Geom3d.diff3 (Vector.sub (ptsA, 0), Vector.sub (ptsB, 0))
      val d0Unit = Geom3d.normalize3 d0Raw
      val d0 = if isZeroVec d0Unit then Geom3d.unitX else d0Unit
      val v0 = supportDiff (ptsA, ptsB, d0)

      fun finish (verts : sup_vert list, bary : real list, closest : Geom3d.point3, intersecting : bool) =
        let
          val pairsA = ListPair.zip (bary, List.map #a verts)
          val pairsB = ListPair.zip (bary, List.map #b verts)
          val pA = blendPt pairsA
          val pB = blendPt pairsB
          val dist = if intersecting then 0.0 else Geom3d.norm3 (pointToVec closest)
        in
          ({intersecting = intersecting, distance = dist, pointA = pA, pointB = pB}, verts, scale)
        end

      fun iter (k, simplex : sup_vert list) =
        let
          val {verts, bary, closest, inside} = solveSimplexClosest simplex
          val dist = Geom3d.norm3 (pointToVec closest)
        in
          if inside orelse dist <= 1.0e~12 * scale then
            finish (verts, bary, closest, true)
          else if k >= 64 then
            finish (verts, bary, closest, false)
          else
            let
              val dir = Geom3d.negVec3 (Geom3d.normalize3 (pointToVec closest))
              val vNew = supportDiff (ptsA, ptsB, dir)
              val progress = Geom3d.dot3 (dir, Geom3d.diff3 (#w vNew, closest))
              val dup = List.exists (fn sv => sameSupVert (sv, vNew)) verts
            in
              if dup orelse progress <= 1.0e~12 * dist then
                finish (verts, bary, closest, false)
              else
                iter (k + 1, vNew :: verts)
            end
        end
    in
      iter (0, [v0])
    end

  fun gjkDistance {vertsA, xformA, vertsB, xformB} : gjk_result =
    let
      val ptsA = transformVerts ("GJK_INVALID", vertsA, xformA)
      val ptsB = transformVerts ("GJK_INVALID", vertsB, xformB)
      val (res, _, _) = gjkRun (ptsA, ptsB)
    in
      res
    end

  type epa_face = {
    v0 : int,
    v1 : int,
    v2 : int,
    n0 : int ref,
    n1 : int ref,
    n2 : int ref,
    normal : Geom3d.vec3,
    dist : real,
    alive : bool ref
  }

  fun epaEdge (f : epa_face, slot : int) : int * int =
    case slot of
      0 => (#v0 f, #v1 f)
    | 1 => (#v1 f, #v2 f)
    | _ => (#v2 f, #v0 f)

  fun epaNbr (f : epa_face, slot : int) : int =
    case slot of
      0 => !(#n0 f)
    | 1 => !(#n1 f)
    | _ => !(#n2 f)

  fun setEpaNbr (f : epa_face, slot : int, nbr : int) : unit =
    case slot of
      0 => #n0 f := nbr
    | 1 => #n1 f := nbr
    | _ => #n2 f := nbr

  fun findEpaEdgeSlot (f : epa_face, u : int, v : int) : int =
    if #v0 f = u andalso #v1 f = v then 0
    else if #v1 f = u andalso #v2 f = v then 1
    else if #v2 f = u andalso #v0 f = v then 2
    else
      MeshError.fail (MeshError.Topology, "EPA_TOPOLOGY",
        "broken half-edge twin link in EPA polytope")

  fun gjkEpa {vertsA, xformA, vertsB, xformB} : epa_result option =
    let
      val ptsA = transformVerts ("EPA_INVALID", vertsA, xformA)
      val ptsB = transformVerts ("EPA_INVALID", vertsB, xformB)
      val (gjk, simplex, scale) = gjkRun (ptsA, ptsB)
    in
      if not (#intersecting gjk) then NONE
      else
        let
          val epsLen = 1.0e~12 * scale
          fun zeroDepth (nRaw : Geom3d.vec3) : epa_result option =
            let
              val n0 = Geom3d.normalize3 nRaw
              val n = if isZeroVec n0 then Geom3d.unitY else n0
            in
              SOME {
                penetrationDepth = 0.0,
                normal = n,
                contactA = #pointA gjk,
                contactB = #pointB gjk
              }
            end

          (* Expand <4 simplex to a 4-simplex containing origin, or return zeroDepth *)
          val searchDirs6 = [
            Geom3d.unitX, Geom3d.negVec3 Geom3d.unitX,
            Geom3d.unitY, Geom3d.negVec3 Geom3d.unitY,
            Geom3d.unitZ, Geom3d.negVec3 Geom3d.unitZ
          ]

          fun expandTo3 (sv0 : sup_vert, sv1 : sup_vert) : (sup_vert * sup_vert * sup_vert) option =
            let
              val eUnit = Geom3d.normalize3 (Geom3d.diff3 (#w sv1, #w sv0))
              val up = if Real.abs (#dx eUnit) < 0.9 then Geom3d.unitX else Geom3d.unitY
              val u = Geom3d.normalize3 (Geom3d.cross3 (eUnit, up))
              val v = Geom3d.normalize3 (Geom3d.cross3 (eUnit, u))
              val dirs = [
                u, Geom3d.negVec3 u,
                v, Geom3d.negVec3 v,
                Geom3d.addVec3 (u, v), Geom3d.subVec3 (u, v)
              ]
              fun tryDirs [] = NONE
                | tryDirs (d :: ds) =
                    let
                      val cand = supportDiff (ptsA, ptsB, d)
                      val perp = Geom3d.norm3 (Geom3d.cross3 (eUnit, Geom3d.diff3 (#w cand, #w sv0)))
                    in
                      if perp > epsLen then SOME (sv0, sv1, cand)
                      else tryDirs ds
                    end
            in
              if isZeroVec eUnit then NONE else tryDirs dirs
            end

          fun expandFrom1 (sv0 : sup_vert) : (sup_vert * sup_vert * sup_vert) option =
            let
              fun tryDirs [] = NONE
                | tryDirs (d :: ds) =
                    let val cand = supportDiff (ptsA, ptsB, d)
                    in
                      if Geom3d.dist3 (#w cand, #w sv0) > epsLen then expandTo3 (sv0, cand)
                      else tryDirs ds
                    end
            in
              tryDirs searchDirs6
            end

          datatype init_poly =
              PolyDegenerate of Geom3d.vec3
            | PolyTet of sup_vert * sup_vert * sup_vert * sup_vert
            | PolyBipyramid of sup_vert * sup_vert * sup_vert * sup_vert * sup_vert

          fun liftTriToPoly (a : sup_vert, b : sup_vert, c : sup_vert) : init_poly =
            let
              val n = safeUnitTriNormal (#w a, #w b, #w c)
            in
              if isZeroVec n then PolyDegenerate Geom3d.unitY
              else
                let
                  val dPos = supportDiff (ptsA, ptsB, n)
                  val dNeg = supportDiff (ptsA, ptsB, Geom3d.negVec3 n)
                  val oPos = Geom3d.orient3d (#w a, #w b, #w c, #w dPos)
                  val oNeg = Geom3d.orient3d (#w a, #w b, #w c, #w dNeg)
                in
                  if oPos < 0.0 andalso oNeg > 0.0 then
                    PolyBipyramid (a, b, c, dPos, dNeg)
                  else if oPos > 0.0 andalso oNeg < 0.0 then
                    PolyBipyramid (a, b, c, dNeg, dPos)
                  else if not (Real.== (oPos, 0.0)) then
                    PolyTet (a, b, c, dPos)
                  else if not (Real.== (oNeg, 0.0)) then
                    PolyTet (a, b, c, dNeg)
                  else
                    PolyDegenerate n
                end
            end

          fun buildInitPoly () : init_poly =
            case simplex of
              [s0, s1, s2, s3] => PolyTet (s0, s1, s2, s3)
            | [s0, s1, s2] => liftTriToPoly (s0, s1, s2)
            | [s0, s1] =>
                (case expandTo3 (s0, s1) of
                   NONE => PolyDegenerate Geom3d.unitY
                 | SOME (a, b, c) => liftTriToPoly (a, b, c))
            | [s0] =>
                (case expandFrom1 s0 of
                   NONE => PolyDegenerate Geom3d.unitY
                 | SOME (a, b, c) => liftTriToPoly (a, b, c))
            | _ => PolyDegenerate Geom3d.unitY

          fun runEpaPoly (vertsInit : sup_vert list, facesInit : (int * int * int * int * int * int) list) =
            let
              val eVerts = DynArray.fromList vertsInit
              val eFaces : epa_face DynArray.t = DynArray.new (64, {
                v0 = 0, v1 = 0, v2 = 0,
                n0 = ref 0, n1 = ref 0, n2 = ref 0,
                normal = Geom3d.unitY,
                dist = 0.0,
                alive = ref false
              })

              fun addEpaFace (a, b, c, na, nb, nc) =
                let
                  val id = DynArray.length eFaces
                  val wa = #w (DynArray.sub (eVerts, a))
                  val wb = #w (DynArray.sub (eVerts, b))
                  val wc = #w (DynArray.sub (eVerts, c))
                  val u = safeUnitTriNormal (wa, wb, wc)
                  val n = if isZeroVec u then Geom3d.unitY else u
                  val d = Geom3d.dot3 (n, pointToVec wa)
                  val f : epa_face = {
                    v0 = a, v1 = b, v2 = c,
                    n0 = ref na, n1 = ref nb, n2 = ref nc,
                    normal = n,
                    dist = d,
                    alive = ref true
                  }
                in
                  DynArray.push (eFaces, f);
                  id
                end

              val () = List.app (fn (a, b, c, na, nb, nc) =>
                ignore (addEpaFace (a, b, c, na, nb, nc))) facesInit

              val visStamp = DynArray.new (64, 0)
              fun ensureStamps targetLen =
                if DynArray.length visStamp >= targetLen then ()
                else (DynArray.push (visStamp, 0); ensureStamps targetLen)
              val stampCtr = ref 0

              fun findClosestFace () =
                let
                  val nf = DynArray.length eFaces
                  fun loop (i, bestId, bestD) =
                    if i >= nf then bestId
                    else
                      let val f = DynArray.sub (eFaces, i)
                      in
                        if !(#alive f) andalso #dist f < bestD then
                          loop (i + 1, i, #dist f)
                        else
                          loop (i + 1, bestId, bestD)
                      end
                in
                  loop (0, ~1, Real.posInf)
                end

              fun extractResult fid =
                let
                  val f = DynArray.sub (eFaces, fid)
                  val s0 = DynArray.sub (eVerts, #v0 f)
                  val s1 = DynArray.sub (eVerts, #v1 f)
                  val s2 = DynArray.sub (eVerts, #v2 f)
                  val depth = Real.max (0.0, #dist f)
                  val proj = vecToPoint (Geom3d.scale3 (#dist f, #normal f))
                  val {bary = (u, v, w), ...} =
                    Geom3d.closestPointTriangle3 ((#w s0, #w s1, #w s2), proj)
                  val cA = blendPt [(u, #a s0), (v, #a s1), (w, #a s2)]
                  val cB = blendPt [(u, #b s0), (v, #b s1), (w, #b s2)]
                in
                  SOME {
                    penetrationDepth = depth,
                    normal = #normal f,
                    contactA = cA,
                    contactB = cB
                  }
                end

              fun isVis (fid, pNew : Geom3d.point3) =
                let
                  val f = DynArray.sub (eFaces, fid)
                  val wa = #w (DynArray.sub (eVerts, #v0 f))
                  val wb = #w (DynArray.sub (eVerts, #v1 f))
                  val wc = #w (DynArray.sub (eVerts, #v2 f))
                in
                  !(#alive f) andalso Geom3d.orient3d (wa, wb, wc, pNew) < 0.0
                end

              fun epaLoop iter =
                let val bestId = findClosestFace ()
                in
                  if bestId < 0 then NONE
                  else if iter >= 128 then extractResult bestId
                  else
                    let
                      val bestF = DynArray.sub (eFaces, bestId)
                      val n = #normal bestF
                      val vNew = supportDiff (ptsA, ptsB, n)
                      val wNew = #w vNew
                      val dNew = Geom3d.dot3 (n, pointToVec wNew)
                      val tol = 1.0e~9 * Real.max (scale, Real.abs dNew)
                      val dup =
                        let
                          val nv = DynArray.length eVerts
                          fun chk i =
                            if i >= nv then false
                            else if Geom3d.dist3 (#w (DynArray.sub (eVerts, i)), wNew) <= epsLen then true
                            else chk (i + 1)
                        in chk 0 end
                    in
                      if dNew - #dist bestF <= tol orelse dup orelse not (isVis (bestId, wNew)) then
                        extractResult bestId
                      else
                        let
                          val newVIdx = DynArray.length eVerts
                          val () = DynArray.push (eVerts, vNew)
                          val () = stampCtr := !stampCtr + 1
                          val stamp = !stampCtr
                          val () = ensureStamps (DynArray.length eFaces)
                          val () = DynArray.update (visStamp, bestId, stamp)
                          val q0 = Queue.enqueue (Queue.empty, bestId)
                          val visList = ref ([] : int list)
                          val startH = ref (NONE : (int * int) option)

                          fun bfs q =
                            case Queue.dequeue q of
                              NONE => ()
                            | SOME (fid, qRest) =>
                                let
                                  val f = DynArray.sub (eFaces, fid)
                                  val () = visList := fid :: !visList
                                  fun checkSlot (s, qAcc) =
                                    let val nbr = epaNbr (f, s)
                                    in
                                      if DynArray.sub (visStamp, nbr) = stamp then qAcc
                                      else if isVis (nbr, wNew) then
                                        (DynArray.update (visStamp, nbr, stamp);
                                         Queue.enqueue (qAcc, nbr))
                                      else
                                        (case !startH of
                                           NONE => startH := SOME (fid, s)
                                         | SOME _ => ();
                                         qAcc)
                                    end
                                  val q1 = checkSlot (0, qRest)
                                  val q2 = checkSlot (1, q1)
                                  val q3 = checkSlot (2, q2)
                                in
                                  bfs q3
                                end
                          val () = bfs q0
                        in
                          case !startH of
                            NONE => extractResult bestId
                          | SOME (sF, sS) =>
                              let
                                fun walkH (cF, cS, acc) =
                                  let
                                    val f = DynArray.sub (eFaces, cF)
                                    val (u, v) = epaEdge (f, cS)
                                    val keptF = epaNbr (f, cS)
                                    val acc' = (u, v, keptF) :: acc
                                    fun findNext (cf2, cs2) =
                                      let
                                        val r2 = DynArray.sub (eFaces, cf2)
                                        val (_, w) = epaEdge (r2, cs2)
                                        val nbr = epaNbr (r2, cs2)
                                      in
                                        if DynArray.sub (visStamp, nbr) <> stamp then (cf2, cs2)
                                        else
                                          let
                                            val nr = DynArray.sub (eFaces, nbr)
                                            val ts = findEpaEdgeSlot (nr, w, v)
                                          in
                                            findNext (nbr, (ts + 1) mod 3)
                                          end
                                      end
                                    val (nf2, ns2) = findNext (cF, (cS + 1) mod 3)
                                  in
                                    if nf2 = sF andalso ns2 = sS then List.rev acc'
                                    else walkH (nf2, ns2, acc')
                                  end
                                val horizon = walkH (sF, sS, [])
                                val k = List.length horizon
                                val newIds = Array.array (k, 0)
                                val () = List.app (fn fid =>
                                  #alive (DynArray.sub (eFaces, fid)) := false) (!visList)
                                val () = ListPair.app (fn (idx, (u, v, keptF)) =>
                                  let
                                    val nid = addEpaFace (u, v, newVIdx, keptF, ~1, ~1)
                                    val kr = DynArray.sub (eFaces, keptF)
                                    val ks = findEpaEdgeSlot (kr, v, u)
                                  in
                                    Array.update (newIds, idx, nid);
                                    setEpaNbr (kr, ks, nid)
                                  end) (List.tabulate (k, fn i => i), horizon)
                                fun link i =
                                  if i >= k then ()
                                  else
                                    let
                                      val cid = Array.sub (newIds, i)
                                      val nid = Array.sub (newIds, (i + 1) mod k)
                                      val pid = Array.sub (newIds, (i + k - 1) mod k)
                                      val fc = DynArray.sub (eFaces, cid)
                                    in
                                      setEpaNbr (fc, 1, nid);
                                      setEpaNbr (fc, 2, pid);
                                      link (i + 1)
                                    end
                              in
                                link 0;
                                epaLoop (iter + 1)
                              end
                        end
                    end
                end
            in
              epaLoop 0
            end
        in
          case buildInitPoly () of
            PolyDegenerate n => zeroDepth n
          | PolyTet (s0, s1, s2, s3) =>
              let
                val oVal = Geom3d.orient3d (#w s0, #w s1, #w s2, #w s3)
                val (a, b, c, d) =
                  if oVal >= 0.0 then (s0, s1, s2, s3)
                  else (s0, s2, s1, s3)
              in
                if Real.== (oVal, 0.0) then zeroDepth Geom3d.unitY
                else
                  runEpaPoly ([a, b, c, d], [
                    (0, 1, 2, 1, 2, 3),
                    (0, 3, 1, 3, 2, 0),
                    (1, 3, 2, 1, 3, 0),
                    (2, 3, 0, 2, 1, 0)
                  ])
              end
          | PolyBipyramid (a, b, c, top, bot) =>
              (* orient3d(a, b, c, top) < 0 so top is on +n side of outward-CCW (a, b, c) *)
              runEpaPoly ([a, b, c, top, bot], [
                (0, 1, 3, 3, 1, 2), (* 0: (a, b, top) *)
                (1, 2, 3, 4, 2, 0), (* 1: (b, c, top) *)
                (2, 0, 3, 5, 0, 1), (* 2: (c, a, top) *)
                (1, 0, 4, 0, 5, 4), (* 3: (b, a, bot) *)
                (2, 1, 4, 1, 3, 5), (* 4: (c, b, bot) *)
                (0, 2, 4, 2, 4, 3)  (* 5: (a, c, bot) *)
              ])
        end
    end

  (* ---- Separating Axis Theorem (SAT) ---- *)

  fun isValidBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    Real.isFinite minX andalso Real.isFinite minY andalso Real.isFinite minZ
    andalso Real.isFinite maxX andalso Real.isFinite maxY andalso Real.isFinite maxZ
    andalso minX <= maxX andalso minY <= maxY andalso minZ <= maxZ

  fun isValidObb (oBox : obb) : bool =
    let
      val h = #halfExtents oBox
    in
      isFinitePt (#center oBox)
      andalso isFiniteVec (#axisX oBox)
      andalso isFiniteVec (#axisY oBox)
      andalso isFiniteVec (#axisZ oBox)
      andalso isFiniteVec h
      andalso #dx h >= 0.0 andalso #dy h >= 0.0 andalso #dz h >= 0.0
    end

  fun satBoxTriangle (box : Geom3d.box3, (a, b, c) : Geom3d.point3 * Geom3d.point3 * Geom3d.point3) : bool =
    if not (isValidBox3 box andalso isFinitePt a andalso isFinitePt b andalso isFinitePt c) then
      false
    else
      let
        val center = Geom3d.boxCenter3 box
        val e0 = 0.5 * (#maxX box - #minX box)
        val e1 = 0.5 * (#maxY box - #minY box)
        val e2 = 0.5 * (#maxZ box - #minZ box)
        val v0 = Geom3d.diff3 (a, center)
        val v1 = Geom3d.diff3 (b, center)
        val v2 = Geom3d.diff3 (c, center)
        val f0 = Geom3d.subVec3 (v1, v0)
        val f1 = Geom3d.subVec3 (v2, v1)
        val f2 = Geom3d.subVec3 (v0, v2)

        fun testAxis (axRaw : Geom3d.vec3) : bool =
          let val ax = Geom3d.normalize3 axRaw
          in
            if isZeroVec ax then true
            else
              let
                val p0 = Geom3d.dot3 (v0, ax)
                val p1 = Geom3d.dot3 (v1, ax)
                val p2 = Geom3d.dot3 (v2, ax)
                val r = e0 * Real.abs (#dx ax) + e1 * Real.abs (#dy ax) + e2 * Real.abs (#dz ax)
                val minP = Real.min (p0, Real.min (p1, p2))
                val maxP = Real.max (p0, Real.max (p1, p2))
              in
                minP <= r andalso maxP >= ~r
              end
          end

        fun testBoxAxes () =
          Real.min (#dx v0, Real.min (#dx v1, #dx v2)) <= e0
          andalso Real.max (#dx v0, Real.max (#dx v1, #dx v2)) >= ~e0
          andalso Real.min (#dy v0, Real.min (#dy v1, #dy v2)) <= e1
          andalso Real.max (#dy v0, Real.max (#dy v1, #dy v2)) >= ~e1
          andalso Real.min (#dz v0, Real.min (#dz v1, #dz v2)) <= e2
          andalso Real.max (#dz v0, Real.max (#dz v1, #dz v2)) >= ~e2

        fun testCrossAxes () =
          testAxis {dx = 0.0, dy = ~(#dz f0), dz = #dy f0}
          andalso testAxis {dx = 0.0, dy = ~(#dz f1), dz = #dy f1}
          andalso testAxis {dx = 0.0, dy = ~(#dz f2), dz = #dy f2}
          andalso testAxis {dx = #dz f0, dy = 0.0, dz = ~(#dx f0)}
          andalso testAxis {dx = #dz f1, dy = 0.0, dz = ~(#dx f1)}
          andalso testAxis {dx = #dz f2, dy = 0.0, dz = ~(#dx f2)}
          andalso testAxis {dx = ~(#dy f0), dy = #dx f0, dz = 0.0}
          andalso testAxis {dx = ~(#dy f1), dy = #dx f1, dz = 0.0}
          andalso testAxis {dx = ~(#dy f2), dy = #dx f2, dz = 0.0}

        fun testTriNormal () =
          testAxis (safeUnitTriNormal (a, b, c))
      in
        testCrossAxes () andalso testBoxAxes () andalso testTriNormal ()
      end

  fun satObbObb (a : obb, b : obb) : bool =
    if not (isValidObb a andalso isValidObb b) then false
    else
      let
        val a0 = #axisX a val a1 = #axisY a val a2 = #axisZ a
        val b0 = #axisX b val b1 = #axisY b val b2 = #axisZ b
        val ae0 = #dx (#halfExtents a) val ae1 = #dy (#halfExtents a) val ae2 = #dz (#halfExtents a)
        val be0 = #dx (#halfExtents b) val be1 = #dy (#halfExtents b) val be2 = #dz (#halfExtents b)

        val tWorld = Geom3d.diff3 (#center b, #center a)
        val t0 = Geom3d.dot3 (tWorld, a0)
        val t1 = Geom3d.dot3 (tWorld, a1)
        val t2 = Geom3d.dot3 (tWorld, a2)

        val r00 = Geom3d.dot3 (a0, b0) val r01 = Geom3d.dot3 (a0, b1) val r02 = Geom3d.dot3 (a0, b2)
        val r10 = Geom3d.dot3 (a1, b0) val r11 = Geom3d.dot3 (a1, b1) val r12 = Geom3d.dot3 (a1, b2)
        val r20 = Geom3d.dot3 (a2, b0) val r21 = Geom3d.dot3 (a2, b1) val r22 = Geom3d.dot3 (a2, b2)

        val ar00 = Real.abs r00 val ar01 = Real.abs r01 val ar02 = Real.abs r02
        val ar10 = Real.abs r10 val ar11 = Real.abs r11 val ar12 = Real.abs r12
        val ar20 = Real.abs r20 val ar21 = Real.abs r21 val ar22 = Real.abs r22

        val eps = 1.0e~12
        val xr00 = ar00 + eps val xr01 = ar01 + eps val xr02 = ar02 + eps
        val xr10 = ar10 + eps val xr11 = ar11 + eps val xr12 = ar12 + eps
        val xr20 = ar20 + eps val xr21 = ar21 + eps val xr22 = ar22 + eps
      in
        (* A's 3 local axes *)
        Real.abs t0 <= ae0 + be0 * ar00 + be1 * ar01 + be2 * ar02
        andalso Real.abs t1 <= ae1 + be0 * ar10 + be1 * ar11 + be2 * ar12
        andalso Real.abs t2 <= ae2 + be0 * ar20 + be1 * ar21 + be2 * ar22
        (* B's 3 local axes *)
        andalso Real.abs (t0 * r00 + t1 * r10 + t2 * r20) <= ae0 * ar00 + ae1 * ar10 + ae2 * ar20 + be0
        andalso Real.abs (t0 * r01 + t1 * r11 + t2 * r21) <= ae0 * ar01 + ae1 * ar11 + ae2 * ar21 + be1
        andalso Real.abs (t0 * r02 + t1 * r12 + t2 * r22) <= ae0 * ar02 + ae1 * ar12 + ae2 * ar22 + be2
        (* 9 cross-product axes A_i x B_j *)
        andalso Real.abs (t2 * r10 - t1 * r20) <= ae1 * xr20 + ae2 * xr10 + be1 * xr02 + be2 * xr01
        andalso Real.abs (t2 * r11 - t1 * r21) <= ae1 * xr21 + ae2 * xr11 + be0 * xr02 + be2 * xr00
        andalso Real.abs (t2 * r12 - t1 * r22) <= ae1 * xr22 + ae2 * xr12 + be0 * xr01 + be1 * xr00
        andalso Real.abs (t0 * r20 - t2 * r00) <= ae0 * xr20 + ae2 * xr00 + be1 * xr12 + be2 * xr11
        andalso Real.abs (t0 * r21 - t2 * r01) <= ae0 * xr21 + ae2 * xr01 + be0 * xr12 + be2 * xr10
        andalso Real.abs (t0 * r22 - t2 * r02) <= ae0 * xr22 + ae2 * xr02 + be0 * xr11 + be1 * xr10
        andalso Real.abs (t1 * r00 - t0 * r10) <= ae0 * xr10 + ae1 * xr00 + be1 * xr22 + be2 * xr21
        andalso Real.abs (t1 * r01 - t0 * r11) <= ae0 * xr11 + ae1 * xr01 + be0 * xr22 + be2 * xr20
        andalso Real.abs (t1 * r02 - t0 * r12) <= ae0 * xr12 + ae1 * xr02 + be0 * xr21 + be1 * xr20
      end
end
