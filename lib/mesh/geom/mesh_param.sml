(* UV parameterization and atlas generation: Tutte barycentric/cotangent disk
   embedding, Levy et al. Least-Squares Conformal Maps (LSCM), automatic chart
   segmentation and seam cutting, skyline rectangle atlas packing, and conformal
   and area stretch distortion diagnostics. *)

(* Implements: MESH_PARAM *)
structure MeshParam :> MESH_PARAM =
struct
  datatype tutte_weight =
      TutteUniform
    | TutteCotangent

  type uv_chart = {
    chartId : int,
    triIndices : int vector,
    mesh : Mesh.t
  }

  type unwrap_options = {
    angleThresholdRad : real,
    maxCharts : int option,
    paddingPx : int,
    resolutionPx : int,
    allowRotate90 : bool
  }

  type distortion_report = {
    flippedTriangles : int,
    zeroAreaUvTriangles : int,
    meanConformalError : real,
    maxConformalError : real,
    meanAreaStretch : real,
    atlasEfficiency : real
  }

  structure IntPairTable = HashTableFn (
    struct
      type hash_key = int * int
      fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
      fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
    end
  )

  fun orderedPair (a : int, b : int) : int * int =
    if a < b then (a, b) else (b, a)

  fun ptAt (pos : RealVector.vector, i : int) : Geom3d.point3 = {
    x = RealVector.sub (pos, 3 * i),
    y = RealVector.sub (pos, 3 * i + 1),
    z = RealVector.sub (pos, 3 * i + 2)
  }

  fun clamp (lo : real, hi : real, x : real) : real =
    Real.max (lo, Real.min (hi, x))

  fun checkVertIndex (vc : int, v : int) =
    if v < 0 orelse v >= vc then
      MeshError.fail (MeshError.InvalidIndex, "PARAM_VERT_OOB",
        "vertex index " ^ Int.toString v ^ " out of bounds [0, " ^ Int.toString vc ^ ")")
    else ()

  fun isSingleConnectedComponent (he : HalfEdge.t) : bool =
    let
      val vc = HalfEdge.vertexCount he
      val fc = HalfEdge.faceCount he
    in
      if vc = 0 orelse fc = 0 then false
      else
        let
          fun allVertsRef v =
            if v >= vc then true
            else isSome (HalfEdge.vertexHalfEdge (he, v)) andalso allVertsRef (v + 1)
        in
          if not (allVertsRef 0) then false
          else
            let
              val visited = Array.array (fc, false)
              val q = Array.array (fc, 0)
              val () = Array.update (visited, 0, true)
              val () = Array.update (q, 0, 0)
              fun bfs (head, tail) =
                if head >= tail then tail
                else
                  let
                    val f = Array.sub (q, head)
                    val tail' = List.foldl (fn (h, t) =>
                      case HalfEdge.face (he, HalfEdge.twin (he, h)) of
                        NONE => t
                      | SOME f2 =>
                          if not (Array.sub (visited, f2)) then
                            (Array.update (visited, f2, true);
                             Array.update (q, t, f2);
                             t + 1)
                          else t) tail (HalfEdge.faceHalfEdges (he, f))
                  in
                    bfs (head + 1, tail')
                  end
            in
              bfs (0, 1) = fc
            end
        end
    end

  (* ---- Tutte barycentric/cotangent disk embedding ---- *)

  fun tutteEmbed {weight : tutte_weight, circleBoundary : bool} (diskMesh : Mesh.t) : Mesh.t =
    let
      val vc = Mesh.vertexCount diskMesh
      val tc = Mesh.triangleCount diskMesh
    in
      if vc = 0 orelse tc = 0 then
        MeshError.fail (MeshError.Degenerate, "PARAM_EMPTY_MESH",
          "tutteEmbed requires a non-empty disk mesh")
      else
        let
          val he = HalfEdge.fromMesh diskMesh
          val loops = HalfEdge.boundaryLoops he
          val chi = HalfEdge.eulerCharacteristic he
        in
          if not (isSingleConnectedComponent he) orelse List.length loops <> 1 orelse chi <> 1 then
            MeshError.fail (MeshError.Topology, "PARAM_NOT_DISK",
              "tutteEmbed requires a single topological disk (1 boundary loop, Euler characteristic 1)")
          else
            let
              (* Reverse boundary half-edge loop so boundary runs CCW around interior *)
              val bndLoop = hd loops
              val rawBndVerts = List.rev (List.map (fn h => HalfEdge.origin (he, h)) bndLoop)
              val nBnd = List.length rawBndVerts
              val rawVec = Vector.fromList rawBndVerts
              val pos = Mesh.positions diskMesh

              fun turnSharpness (vec, k) =
                let
                  val pPrev = ptAt (pos, Vector.sub (vec, (k + nBnd - 1) mod nBnd))
                  val pCurr = ptAt (pos, Vector.sub (vec, k))
                  val pNext = ptAt (pos, Vector.sub (vec, (k + 1) mod nBnd))
                  val d1 = Geom3d.normalize3 (Geom3d.diff3 (pCurr, pPrev))
                  val d2 = Geom3d.normalize3 (Geom3d.diff3 (pNext, pCurr))
                in
                  1.0 - Geom3d.dot3 (d1, d2)
                end

              (* Rotate boundary loop to start at the sharpest corner for square boundaries *)
              val startIdx =
                if circleBoundary orelse nBnd < 4 then 0
                else
                  let
                    fun findMax (k, bestK, bestS) =
                      if k >= nBnd then bestK
                      else
                        let val s = turnSharpness (rawVec, k)
                        in if s > bestS then findMax (k + 1, k, s) else findMax (k + 1, bestK, bestS) end
                  in
                    findMax (1, 0, turnSharpness (rawVec, 0))
                  end
              val bndVec = Vector.tabulate (nBnd, fn k => Vector.sub (rawVec, (startIdx + k) mod nBnd))

              val cumLens = Array.array (nBnd + 1, 0.0)
              fun accumLen (k, acc) =
                if k >= nBnd then (Array.update (cumLens, nBnd, acc); acc)
                else
                  let
                    val u = Vector.sub (bndVec, k)
                    val v = Vector.sub (bndVec, (k + 1) mod nBnd)
                    val d = Geom3d.dist3 (ptAt (pos, u), ptAt (pos, v))
                  in
                    Array.update (cumLens, k, acc);
                    accumLen (k + 1, acc + d)
                  end
              val totalPerim = accumLen (0, 0.0)
              val safePerim = if totalPerim > 0.0 then totalPerim else Real.fromInt nBnd

              (* Identify 4 corners for squareBoundary = false *)
              val squareCorners =
                if circleBoundary orelse nBnd < 4 then (0, 0, 0, 0)
                else
                  let
                    val sharp =
                      let
                        fun collect (k, acc) =
                          if k >= nBnd then List.rev acc
                          else if turnSharpness (bndVec, k) > 0.3 then collect (k + 1, k :: acc)
                          else collect (k + 1, acc)
                      in collect (1, []) end
                  in
                    if List.length sharp = 3 then
                      (0, List.nth (sharp, 0), List.nth (sharp, 1), List.nth (sharp, 2))
                    else
                      let
                        fun nearestAt (targetS, lo, hi) =
                          let
                            fun lp (k, bestK, bestDiff) =
                              if k > hi then bestK
                              else
                                let val d = Real.abs (Array.sub (cumLens, k) - targetS)
                                in if d < bestDiff then lp (k + 1, k, d) else lp (k + 1, bestK, bestDiff) end
                          in lp (lo, lo, Real.posInf) end
                        val c1 = nearestAt (0.25 * totalPerim, 1, nBnd - 3)
                        val c2 = nearestAt (0.50 * totalPerim, c1 + 1, nBnd - 2)
                        val c3 = nearestAt (0.75 * totalPerim, c2 + 1, nBnd - 1)
                      in (0, c1, c2, c3) end
                  end

              val isBnd = Array.array (vc, false)
              val bndU = Array.array (vc, 0.0)
              val bndV = Array.array (vc, 0.0)
              fun placeBnd k =
                if k >= nBnd then ()
                else
                  let
                    val v = Vector.sub (bndVec, k)
                    val frac =
                      if totalPerim > 0.0 then Array.sub (cumLens, k) / safePerim
                      else Real.fromInt k / Real.fromInt nBnd
                    val (uCoord, vCoord) =
                      if circleBoundary then
                        let val theta = 2.0 * Math.pi * frac
                        in (0.5 + 0.5 * Math.cos theta, 0.5 + 0.5 * Math.sin theta) end
                      else if nBnd = 3 then
                        if k = 0 then (0.0, 0.0)
                        else if k = 1 then (1.0, 0.0)
                        else (0.5, 1.0)
                      else
                        let
                          val (_, c1, c2, c3) = squareCorners
                          fun segFrac (a, b) =
                            let
                              val sa = Array.sub (cumLens, a)
                              val sb = Array.sub (cumLens, b)
                              val sk = Array.sub (cumLens, k)
                            in
                              if sb - sa > 1.0e~15 * safePerim then (sk - sa) / (sb - sa)
                              else Real.fromInt (k - a) / Real.fromInt (b - a)
                            end
                        in
                          if k < c1 then (segFrac (0, c1), 0.0)
                          else if k < c2 then (1.0, segFrac (c1, c2))
                          else if k < c3 then (1.0 - segFrac (c2, c3), 1.0)
                          else (0.0, 1.0 - segFrac (c3, nBnd))
                        end
                  in
                    Array.update (isBnd, v, true);
                    Array.update (bndU, v, uCoord);
                    Array.update (bndV, v, vCoord);
                    placeBnd (k + 1)
                  end
              val () = placeBnd 0

              val stiffness =
                case weight of
                  TutteCotangent => #stiffness (MeshDiffGeom.cotangentLaplacian diskMesh)
                | TutteUniform =>
                    let
                      val ec = HalfEdge.edgeCount he
                      val deg = Array.array (vc, 0.0)
                      val entries = ref ([] : (int * int * real) list)
                      fun addE e =
                        if e >= ec then ()
                        else
                          let
                            val (h0, _) = HalfEdge.edgeHalfEdges (he, e)
                            val u = HalfEdge.origin (he, h0)
                            val v = HalfEdge.target (he, h0)
                          in
                            Array.update (deg, u, Array.sub (deg, u) + 1.0);
                            Array.update (deg, v, Array.sub (deg, v) + 1.0);
                            entries := (u, v, ~1.0) :: (v, u, ~1.0) :: (!entries);
                            addE (e + 1)
                          end
                      val () = addE 0
                      fun addD i =
                        if i >= vc then ()
                        else
                          (entries := (i, i, Array.sub (deg, i)) :: (!entries);
                           addD (i + 1))
                      val () = addD 0
                    in
                      SparseMat.fromTriplets TensorDtype.f64 {rows = vc, cols = vc, entries = !entries}
                    end

              val rp = SparseMat.rowPtr stiffness
              val ci = SparseMat.colIdx stiffness
              val vs = SparseMat.valuesReal stiffness
              val entries = ref ([] : (int * int * real) list)
              val rhsU = Array.array (vc, 0.0)
              val rhsV = Array.array (vc, 0.0)

              fun buildRow r =
                if r >= vc then ()
                else if Array.sub (isBnd, r) then
                  (entries := (r, r, 1.0) :: (!entries);
                   Array.update (rhsU, r, Array.sub (bndU, r));
                   Array.update (rhsV, r, Array.sub (bndV, r));
                   buildRow (r + 1))
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    val diagEmpty = ref true
                    fun loop (p, bu, bv) =
                      if p >= e then (bu, bv)
                      else
                        let
                          val c = Vector.sub (ci, p)
                          val w = RealVector.sub (vs, p)
                        in
                          if c = r then
                            let val dw = if w > 0.0 then w else 1.0
                            in
                              diagEmpty := false;
                              entries := (r, r, dw) :: (!entries);
                              loop (p + 1, bu, bv)
                            end
                          else if Array.sub (isBnd, c) then
                            loop (p + 1, bu - w * Array.sub (bndU, c), bv - w * Array.sub (bndV, c))
                          else
                            (entries := (r, c, w) :: (!entries);
                             loop (p + 1, bu, bv))
                        end
                    val (bu, bv) = loop (s, 0.0, 0.0)
                  in
                    if !diagEmpty then entries := (r, r, 1.0) :: (!entries) else ();
                    Array.update (rhsU, r, bu);
                    Array.update (rhsV, r, bv);
                    buildRow (r + 1)
                  end
              val () = buildRow 0
              val sysMat = SparseMat.fromTriplets TensorDtype.f64 {
                rows = vc,
                cols = vc,
                entries = !entries
              }
              val fac = SparseDirect.factorize SparseDirect.defaultOptions sysMat
              val solU = Tensor.toRealVector (SparseDirect.solveWith (fac, Tensor.fromRealVector ([vc], RealVector.tabulate (vc, fn i => Array.sub (rhsU, i)))))
              val solV = Tensor.toRealVector (SparseDirect.solveWith (fac, Tensor.fromRealVector ([vc], RealVector.tabulate (vc, fn i => Array.sub (rhsV, i)))))
              val uvArr = RealArray.array (2 * vc, 0.0)
              fun packV i =
                if i >= vc then ()
                else
                  (RealArray.update (uvArr, 2 * i, RealVector.sub (solU, i));
                   RealArray.update (uvArr, 2 * i + 1, RealVector.sub (solV, i));
                   packV (i + 1))
              val () = packV 0
            in
              Mesh.withTexcoords0 (diskMesh, SOME (RealArray.vector uvArr))
            end
        end
    end

  (* ---- Levy et al. (2002) Least-Squares Conformal Maps (LSCM) ---- *)

  fun lscm {pinA, pinB} (diskMesh : Mesh.t) : Mesh.t =
    let
      val vc = Mesh.vertexCount diskMesh
      val tc = Mesh.triangleCount diskMesh
    in
      if vc < 3 orelse tc = 0 then
        MeshError.fail (MeshError.Degenerate, "PARAM_LSCM_DEGEN",
          "lscm requires at least 3 vertices and 1 triangle")
      else
        let
          val pos = Mesh.positions diskMesh
          val idxs = Mesh.indices diskMesh

          fun validatePin (v, uv : Geom2d.point) =
            (checkVertIndex (vc, v);
             if Geom2d.isFinitePoint uv then ()
             else MeshError.fail (MeshError.Degenerate, "PARAM_NONFINITE_PIN",
                    "lscm pin UV coordinate must be finite"))
          val () = Option.app validatePin pinA
          val () = Option.app validatePin pinB

          (* Find boundary vertices if any, else all referenced vertices *)
          val edgeCounts : int ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tc))
          val edgeKeys = DynArray.new (Int.max (16, 3 * tc), (0, 0))
          val isRef = Array.array (vc, false)
          fun addE (u, v) =
            if u = v then ()
            else
              let val k = orderedPair (u, v)
              in
                case IntPairTable.find (edgeCounts, k) of
                  NONE =>
                    (IntPairTable.insert (edgeCounts, k, ref 1);
                     DynArray.push (edgeKeys, k))
                | SOME r => r := !r + 1
              end
          fun scanT f =
            if f >= tc then ()
            else
              let
                val i0 = Vector.sub (idxs, 3 * f)
                val i1 = Vector.sub (idxs, 3 * f + 1)
                val i2 = Vector.sub (idxs, 3 * f + 2)
              in
                Array.update (isRef, i0, true);
                Array.update (isRef, i1, true);
                Array.update (isRef, i2, true);
                addE (i0, i1);
                addE (i1, i2);
                addE (i2, i0);
                scanT (f + 1)
              end
          val () = scanT 0

          val isBndVert = Array.array (vc, false)
          val hasBnd = ref false
          val () = DynArray.app (fn k as (u, v) =>
            if !(IntPairTable.lookup (edgeCounts, k)) = 1 then
              (hasBnd := true;
               Array.update (isBndVert, u, true);
               Array.update (isBndVert, v, true))
            else ()) edgeKeys

          val candidates =
            let
              fun collect (v, acc) =
                if v >= vc then List.rev acc
                else if (if !hasBnd then Array.sub (isBndVert, v) else Array.sub (isRef, v)) then
                  collect (v + 1, v :: acc)
                else collect (v + 1, acc)
            in
              collect (0, [])
            end

          fun farthestFrom (seedPt : Geom3d.point3, exclude : int) : int =
            let
              fun loop ([], bestV, _) = bestV
                | loop (v :: rest, bestV, bestD) =
                    if v = exclude then loop (rest, bestV, bestD)
                    else
                      let val d = Geom3d.normSq3 (Geom3d.diff3 (ptAt (pos, v), seedPt))
                      in
                        if d > bestD then loop (rest, v, d)
                        else loop (rest, bestV, bestD)
                      end
              val candList = if List.length candidates >= 2 then candidates else List.tabulate (vc, fn i => i)
              val fallback =
                case List.find (fn v => v <> exclude) candList of
                  SOME v => v
                | NONE => if exclude = 0 then 1 else 0
            in
              loop (candList, fallback, ~1.0)
            end

          val ((vA, uvA), (vB, uvB)) =
            case (pinA, pinB) of
              (SOME a, SOME b) =>
                if #1 a = #1 b then
                  MeshError.fail (MeshError.InvalidAttribute, "PARAM_DUP_PINS",
                    "lscm pinA and pinB must refer to distinct vertices")
                else if Real.== (#x (#2 a), #x (#2 b)) andalso Real.== (#y (#2 a), #y (#2 b)) then
                  MeshError.fail (MeshError.Degenerate, "PARAM_COINCIDENT_PINS",
                    "lscm pinA and pinB must have distinct UV coordinates")
                else (a, b)
            | (SOME (a, uva), NONE) =>
                let val b = farthestFrom (ptAt (pos, a), a)
                in ((a, uva), (b, Geom2d.pt (#x uva + 1.0, #y uva))) end
            | (NONE, SOME (b, uvb)) =>
                let val a = farthestFrom (ptAt (pos, b), b)
                in ((a, Geom2d.pt (#x uvb - 1.0, #y uvb)), (b, uvb)) end
            | (NONE, NONE) =>
                let
                  val firstCand = case candidates of x :: _ => x | [] => 0
                  val a = farthestFrom (ptAt (pos, firstCand), ~1)
                  val b = farthestFrom (ptAt (pos, a), a)
                in
                  ((a, Geom2d.pt (0.0, 0.0)), (b, Geom2d.pt (1.0, 0.0)))
                end

          val varMap = Array.array (vc, ~1)
          val revMap = DynArray.new (vc, 0)
          fun assignFree v =
            if v >= vc then ()
            else
              (if v <> vA andalso v <> vB then
                 (Array.update (varMap, v, DynArray.length revMap);
                  DynArray.push (revMap, v))
               else ();
               assignFree (v + 1))
          val () = assignFree 0
          val nFree = DynArray.length revMap
          val nVars = 2 * nFree

          val solVec =
            if nVars = 0 then RealVector.fromList []
            else
              let
                val hTable : real ref IntPairTable.table = IntPairTable.new (Int.max (32, 16 * vc))
                val hKeys = DynArray.new (Int.max (32, 16 * vc), (0, 0))
                val rhsArr = Array.array (nVars, 0.0)

                fun addMat (r, c, v) =
                  let val key = (r, c)
                  in
                    case IntPairTable.find (hTable, key) of
                      NONE =>
                        (IntPairTable.insert (hTable, key, ref v);
                         DynArray.push (hKeys, key))
                    | SOME rRef => rRef := !rRef + v
                  end

                fun processRow (terms : (int * real) list, rhsScalar : real) =
                  let
                    fun outer [] = ()
                      | outer ((vi, ci) :: rest) =
                          let
                            fun inner [] = ()
                              | inner ((vj, cj) :: restJ) =
                                  (addMat (vi, vj, ci * cj);
                                   inner restJ)
                          in
                            Array.update (rhsArr, vi, Array.sub (rhsArr, vi) + ci * rhsScalar);
                            inner terms;
                            outer rest
                          end
                  in
                    outer terms
                  end

                fun addTerm (vert, isV, coeff, freeAcc, fixedAcc) =
                  if vert = vA then
                    let val pv = if isV then #y uvA else #x uvA
                    in (freeAcc, fixedAcc - coeff * pv) end
                  else if vert = vB then
                    let val pv = if isV then #y uvB else #x uvB
                    in (freeAcc, fixedAcc - coeff * pv) end
                  else
                    let val fid = Array.sub (varMap, vert)
                    in ((2 * fid + (if isV then 1 else 0), coeff) :: freeAcc, fixedAcc) end

                fun accumTri f =
                  if f >= tc then ()
                  else
                    let
                      val i0 = Vector.sub (idxs, 3 * f)
                      val i1 = Vector.sub (idxs, 3 * f + 1)
                      val i2 = Vector.sub (idxs, 3 * f + 2)
                      val p0 = ptAt (pos, i0)
                      val p1 = ptAt (pos, i1)
                      val p2 = ptAt (pos, i2)
                      val d1 = Geom3d.diff3 (p1, p0)
                      val d2 = Geom3d.diff3 (p2, p0)
                      val len1 = Geom3d.norm3 d1
                      val scaleSq = Real.max (Geom3d.normSq3 d1, Geom3d.normSq3 d2)
                      val crossN = Geom3d.cross3 (d1, d2)
                      val dblArea = Geom3d.norm3 crossN
                    in
                      if scaleSq <= 0.0 orelse len1 <= 0.0 orelse dblArea <= 1.0e~15 * scaleSq then
                        accumTri (f + 1)
                      else
                        let
                          val e1 = Geom3d.scale3 (1.0 / len1, d1)
                          val n = Geom3d.scale3 (1.0 / dblArea, crossN)
                          val e2 = Geom3d.cross3 (n, e1)
                          val x1 = len1
                          val x2 = Geom3d.dot3 (d2, e1)
                          val y2 = Geom3d.dot3 (d2, e2)
                          val invDen = 1.0 / Math.sqrt dblArea
                          val a0 = (~y2) * invDen
                          val b0 = (x2 - x1) * invDen
                          val a1 = y2 * invDen
                          val b1 = (~x2) * invDen
                          val a2 = 0.0
                          val b2 = x1 * invDen
                          (* Row 1: sum_k (a_k * u_k - b_k * v_k) = 0 *)
                          val (t1, r1) = addTerm (i0, false, a0, [], 0.0)
                          val (t1, r1) = addTerm (i0, true, ~b0, t1, r1)
                          val (t1, r1) = addTerm (i1, false, a1, t1, r1)
                          val (t1, r1) = addTerm (i1, true, ~b1, t1, r1)
                          val (t1, r1) = addTerm (i2, false, a2, t1, r1)
                          val (t1, r1) = addTerm (i2, true, ~b2, t1, r1)
                          (* Row 2: sum_k (b_k * u_k + a_k * v_k) = 0 *)
                          val (t2, r2) = addTerm (i0, false, b0, [], 0.0)
                          val (t2, r2) = addTerm (i0, true, a0, t2, r2)
                          val (t2, r2) = addTerm (i1, false, b1, t2, r2)
                          val (t2, r2) = addTerm (i1, true, a1, t2, r2)
                          val (t2, r2) = addTerm (i2, false, b2, t2, r2)
                          val (t2, r2) = addTerm (i2, true, a2, t2, r2)
                        in
                          processRow (t1, r1);
                          processRow (t2, r2);
                          accumTri (f + 1)
                        end
                    end
                val () = accumTri 0

                (* Tiny diagonal regularization for isolated/degenerate vertices *)
                fun addDiag i =
                  if i >= nVars then ()
                  else (addMat (i, i, 1.0e~12); addDiag (i + 1))
                val () = addDiag 0

                val nKeys = DynArray.length hKeys
                val entries =
                  let
                    fun collect (k, acc) =
                      if k >= nKeys then acc
                      else
                        let
                          val key as (r, c) = DynArray.sub (hKeys, k)
                          val v = !(IntPairTable.lookup (hTable, key))
                        in
                          collect (k + 1, (r, c, v) :: acc)
                        end
                  in
                    collect (0, [])
                  end
                val hMat = SparseMat.fromTriplets TensorDtype.f64 {
                  rows = nVars,
                  cols = nVars,
                  entries = entries
                }
                val rhsRv = RealVector.tabulate (nVars, fn i => Array.sub (rhsArr, i))
              in
                Tensor.toRealVector (SparseDirect.solve SparseDirect.defaultOptions (hMat, Tensor.fromRealVector ([nVars], rhsRv)))
                handle SparseError.Error {message, ...} =>
                  MeshError.fail (MeshError.Convergence, "PARAM_LSCM_SINGULAR", message)
              end

          val uArr = RealArray.array (vc, 0.0)
          val vArr = RealArray.array (vc, 0.0)
          fun fillUV i =
            if i >= vc then ()
            else
              let
                val (u, v) =
                  if i = vA then (#x uvA, #y uvA)
                  else if i = vB then (#x uvB, #y uvB)
                  else
                    let val fid = Array.sub (varMap, i)
                    in (RealVector.sub (solVec, 2 * fid), RealVector.sub (solVec, 2 * fid + 1)) end
              in
                RealArray.update (uArr, i, u);
                RealArray.update (vArr, i, v);
                fillUV (i + 1)
              end
          val () = fillUV 0

          val normalizeIntoUnit = not (isSome pinA andalso isSome pinB)
          val uvFinal = RealArray.array (2 * vc, 0.0)
        in
          if normalizeIntoUnit then
            let
              fun scanMinMax (i, hasAny, minU, maxU, minV, maxV) =
                if i >= vc then
                  if hasAny then (minU, maxU, minV, maxV)
                  else (RealArray.sub (uArr, 0), RealArray.sub (uArr, 0),
                        RealArray.sub (vArr, 0), RealArray.sub (vArr, 0))
                else if not (Array.sub (isRef, i)) then
                  scanMinMax (i + 1, hasAny, minU, maxU, minV, maxV)
                else
                  let
                    val u = RealArray.sub (uArr, i)
                    val v = RealArray.sub (vArr, i)
                  in
                    if not hasAny then scanMinMax (i + 1, true, u, u, v, v)
                    else
                      scanMinMax (i + 1, true, Real.min (minU, u), Real.max (maxU, u),
                        Real.min (minV, v), Real.max (maxV, v))
                  end
              val (minU, maxU, minV, maxV) = scanMinMax (0, false, 0.0, 0.0, 0.0, 0.0)
              val span = Real.max (maxU - minU, maxV - minV)
              val scale = if span > 0.0 then 1.0 / span else 1.0
              val midU = 0.5 * (minU + maxU)
              val midV = 0.5 * (minV + maxV)
              fun writeNorm i =
                if i >= vc then ()
                else
                  let
                    val nu = clamp (0.0, 1.0, 0.5 + (RealArray.sub (uArr, i) - midU) * scale)
                    val nv = clamp (0.0, 1.0, 0.5 + (RealArray.sub (vArr, i) - midV) * scale)
                  in
                    RealArray.update (uvFinal, 2 * i, nu);
                    RealArray.update (uvFinal, 2 * i + 1, nv);
                    writeNorm (i + 1)
                  end
              val () = writeNorm 0
            in
              Mesh.withTexcoords0 (diskMesh, SOME (RealArray.vector uvFinal))
            end
          else
            let
              fun writeRaw i =
                if i >= vc then ()
                else
                  (RealArray.update (uvFinal, 2 * i, RealArray.sub (uArr, i));
                   RealArray.update (uvFinal, 2 * i + 1, RealArray.sub (vArr, i));
                   writeRaw (i + 1))
              val () = writeRaw 0
            in
              Mesh.withTexcoords0 (diskMesh, SOME (RealArray.vector uvFinal))
            end
        end
    end

  (* ---- Automatic seam cutting and disk partitioning ---- *)

  fun isTopologicalDisk (m : Mesh.t) : bool =
    if Mesh.triangleCount m = 0 then false
    else
      (let
         val he = HalfEdge.fromMesh m
         val loops = HalfEdge.boundaryLoops he
       in
         isSingleConnectedComponent he
         andalso HalfEdge.eulerCharacteristic he = 1
         andalso List.length loops = 1
       end
       handle MeshError.MeshError _ => false)

  (* Split a non-disk manifold mesh along a minimal pruned cut graph `E \ T_dual`,
     duplicating vertices across cut sectors so the result is a topological disk. *)
  fun cutGraphToDisk (subM : Mesh.t) : Mesh.t =
    let
      val he = HalfEdge.fromMesh subM
      val vc = HalfEdge.vertexCount he
      val fc = HalfEdge.faceCount he
      val ec = HalfEdge.edgeCount he
      val pos = Mesh.positions subM
    in
      if fc = 0 then subM
      else
        let
          (* Dual BFS spanning forest over faces (handles any disconnected face components safely) *)
          val faceVisited = Array.array (fc, false)
          val treeEdge = Array.array (ec, false)
          val queue = Array.array (fc, 0)
          fun bfs (head, tail) =
            if head >= tail then ()
            else
              let
                val f = Array.sub (queue, head)
                val hes = HalfEdge.faceHalfEdges (he, f)
                val tail' = List.foldl (fn (h, t) =>
                  let
                    val tw = HalfEdge.twin (he, h)
                    val e = HalfEdge.edge (he, h)
                  in
                    case HalfEdge.face (he, tw) of
                      NONE => t
                    | SOME f2 =>
                        if not (Array.sub (faceVisited, f2)) then
                          (Array.update (faceVisited, f2, true);
                           Array.update (treeEdge, e, true);
                           Array.update (queue, t, f2);
                           t + 1)
                        else t
                  end) tail hes
              in
                bfs (head + 1, tail')
              end
          fun runAllSeeds f0 =
            if f0 >= fc then ()
            else
              (if not (Array.sub (faceVisited, f0)) then
                 (Array.update (faceVisited, f0, true);
                  Array.update (queue, 0, f0);
                  bfs (0, 1))
               else ();
               runAllSeeds (f0 + 1))
          val () = runAllSeeds 0

          (* Cut graph = interior edges not in dual spanning tree *)
          val isCutEdge = Array.array (ec, false)
          val cutDeg = Array.array (vc, 0)
          val vertCutEdges = Array.array (vc, [] : int list)
          fun initCut e =
            if e >= ec then ()
            else
              (if not (HalfEdge.isBoundaryEdge (he, e)) andalso not (Array.sub (treeEdge, e)) then
                 let
                   val (h0, _) = HalfEdge.edgeHalfEdges (he, e)
                   val u = HalfEdge.origin (he, h0)
                   val v = HalfEdge.target (he, h0)
                 in
                   Array.update (isCutEdge, e, true);
                   Array.update (cutDeg, u, Array.sub (cutDeg, u) + 1);
                   Array.update (cutDeg, v, Array.sub (cutDeg, v) + 1);
                   Array.update (vertCutEdges, u, e :: Array.sub (vertCutEdges, u));
                   Array.update (vertCutEdges, v, e :: Array.sub (vertCutEdges, v))
                 end
               else ();
               initCut (e + 1))
          val () = initCut 0

          val isClosed = HalfEdge.isClosed he

          (* Prune degree-1 interior vertices of the cut graph *)
          val pruneQ = DynArray.new (vc, 0)
          fun seedPrune v =
            if v >= vc then ()
            else
              (if not (HalfEdge.isBoundaryVertex (he, v))
                  andalso Array.sub (cutDeg, v) = 1
               then DynArray.push (pruneQ, v)
               else ();
               seedPrune (v + 1))
          val () = seedPrune 0

          fun runPrune idx =
            if idx >= DynArray.length pruneQ then ()
            else
              let
                val v = DynArray.sub (pruneQ, idx)
              in
                if Array.sub (cutDeg, v) = 1 then
                  case List.find (fn e => Array.sub (isCutEdge, e)) (Array.sub (vertCutEdges, v)) of
                    NONE => ()
                  | SOME e =>
                      let
                        val (h0, _) = HalfEdge.edgeHalfEdges (he, e)
                        val a = HalfEdge.origin (he, h0)
                        val b = HalfEdge.target (he, h0)
                        val other = if a = v then b else a
                      in
                        Array.update (isCutEdge, e, false);
                        Array.update (cutDeg, v, 0);
                        Array.update (cutDeg, other, Array.sub (cutDeg, other) - 1);
                        if not (HalfEdge.isBoundaryVertex (he, other))
                           andalso Array.sub (cutDeg, other) = 1
                        then DynArray.push (pruneQ, other)
                        else ()
                      end
                else ();
                runPrune (idx + 1)
              end
          val () = runPrune 0

          (* If closed genus-0 (no cycles remain after pruning), open a single 2-edge slit *)
          val () =
            if isClosed then
              let
                fun hasAnyCut e =
                  if e >= ec then false
                  else if Array.sub (isCutEdge, e) then true
                  else hasAnyCut (e + 1)
              in
                if not (hasAnyCut 0) andalso vc > 0 then
                  case HalfEdge.vertexOutgoing (he, 0) of
                    h1 :: h2 :: _ =>
                      (Array.update (isCutEdge, HalfEdge.edge (he, h1), true);
                       Array.update (isCutEdge, HalfEdge.edge (he, h2), true))
                  | _ => ()
                else ()
              end
            else ()

          (* Sector-split vertices across cut edges and boundary edges *)
          val hc = HalfEdge.halfEdgeCount he
          val cornerVert = Array.array (hc, ~1)
          val newPosList = DynArray.new (3 * vc, 0.0)
          val newVertCount = ref 0

          fun allocVert (origV : int) : int =
            let val nv = !newVertCount
            in
              newVertCount := nv + 1;
              DynArray.push (newPosList, RealVector.sub (pos, 3 * origV));
              DynArray.push (newPosList, RealVector.sub (pos, 3 * origV + 1));
              DynArray.push (newPosList, RealVector.sub (pos, 3 * origV + 2));
              nv
            end

          fun splitVerts v =
            if v >= vc then ()
            else
              let
                val outHs = HalfEdge.vertexOutgoing (he, v)
                (* Filter to interior outgoing half-edges in CCW order around v *)
                val intHs = List.filter (fn h => not (HalfEdge.isBoundaryHalfEdge (he, h))) outHs
              in
                case intHs of
                  [] => splitVerts (v + 1)
                | _ =>
                    let
                      val orderedHs =
                        if HalfEdge.isBoundaryVertex (he, v) then intHs
                        else
                          let
                            fun rotate ([], acc) = List.rev acc
                              | rotate (xs as (h :: rest), acc) =
                                  if Array.sub (isCutEdge, HalfEdge.edge (he, h)) then
                                    xs @ List.rev acc
                                  else rotate (rest, h :: acc)
                          in
                            rotate (intHs, [])
                          end
                      val curId = ref (allocVert v)
                      fun assignList ([], _) = ()
                        | assignList (h :: rest, isFirst) =
                            (if not isFirst andalso Array.sub (isCutEdge, HalfEdge.edge (he, h)) then
                               curId := allocVert v
                             else ();
                             Array.update (cornerVert, h, !curId);
                             assignList (rest, false))
                    in
                      assignList (orderedHs, true);
                      splitVerts (v + 1)
                    end
              end
          val () = splitVerts 0

          val triIdxArr = Array.array (3 * fc, 0)
          fun buildTris f =
            if f >= fc then ()
            else
              let
                val hes = HalfEdge.faceHalfEdges (he, f)
              in
                case hes of
                  [h0, h1, h2] =>
                    (Array.update (triIdxArr, 3 * f, Array.sub (cornerVert, h0));
                     Array.update (triIdxArr, 3 * f + 1, Array.sub (cornerVert, h1));
                     Array.update (triIdxArr, 3 * f + 2, Array.sub (cornerVert, h2));
                     buildTris (f + 1))
                | _ => buildTris (f + 1)
              end
          val () = buildTris 0

          val nv = !newVertCount
          val newPos = RealVector.tabulate (3 * nv, fn i => DynArray.sub (newPosList, i))
        in
          Mesh.fromRaw {
            name = Mesh.name subM,
            positions = newPos,
            indices = Array.vector triIdxArr,
            normals = NONE,
            tangents = NONE,
            texcoords0 = NONE,
            texcoords1 = NONE,
            colors = NONE,
            joints = NONE,
            weights = NONE,
            materialIds = Mesh.materialIds subM,
            morphTargets = Vector.fromList [],
            customVertexAttrs = [],
            customFaceAttrs = []
          }
        end
    end

  (* Split a multi-face patch into two balanced connected sub-charts via dual BFS from antipodal faces *)
  fun bisectFacePatch (m : Mesh.t, adj : int list array, faces : int vector) : int vector * int vector =
    let
      val n = Vector.length faces
      val tc = Mesh.triangleCount m
      val inPatch = Array.array (tc, false)
      val () = Vector.app (fn f => Array.update (inPatch, f, true)) faces
      fun faceCenter f =
        let val (p0, p1, p2) = Mesh.trianglePositions (m, f)
        in
          Geom3d.pt3 ((#x p0 + #x p1 + #x p2) / 3.0,
                      (#y p0 + #y p1 + #y p2) / 3.0,
                      (#z p0 + #z p1 + #z p2) / 3.0)
        end
      val f0 = Vector.sub (faces, 0)
      val c0 = faceCenter f0
      fun findFarthest (fromPt, exclude) =
        let
          fun lp (i, bestF, bestD) =
            if i >= n then bestF
            else
              let
                val f = Vector.sub (faces, i)
                val d = Geom3d.normSq3 (Geom3d.diff3 (faceCenter f, fromPt))
              in
                if f <> exclude andalso d > bestD then lp (i + 1, f, d)
                else lp (i + 1, bestF, bestD)
              end
        in
          lp (0, f0, ~1.0)
        end
      val sA = findFarthest (c0, ~1)
      val sB = findFarthest (faceCenter sA, sA)

      val owner = Array.array (tc, ~1)
      val qA = DynArray.new (n, 0)
      val qB = DynArray.new (n, 0)
      val () = (Array.update (owner, sA, 0); DynArray.push (qA, sA))
      val () = (Array.update (owner, sB, 1); DynArray.push (qB, sB))
      val hA = ref 0
      val hB = ref 0

      fun stepQ (q, hRef, tag) =
        if !hRef >= DynArray.length q then false
        else
          let
            val f = DynArray.sub (q, !hRef)
          in
            hRef := !hRef + 1;
            List.app (fn nb =>
              if Array.sub (inPatch, nb) andalso Array.sub (owner, nb) = ~1 then
                (Array.update (owner, nb, tag);
                 DynArray.push (q, nb))
              else ()) (Array.sub (adj, f));
            true
          end

      fun alternate () =
        let
          val aMoved = stepQ (qA, hA, 0)
          val bMoved = stepQ (qB, hB, 1)
        in
          if aMoved orelse bMoved then alternate () else ()
        end
      val () = alternate ()

      val partA = DynArray.new (n, 0)
      val partB = DynArray.new (n, 0)
      val () = Vector.app (fn f =>
        if Array.sub (owner, f) = 1 then DynArray.push (partB, f)
        else DynArray.push (partA, f)) faces
    in
      (DynArray.toVector partA, DynArray.toVector partB)
    end

  fun autoSeamCut {angleThresholdRad : real, maxCharts : int option} (m : Mesh.t) : uv_chart vector =
    if not (Real.isFinite angleThresholdRad) orelse angleThresholdRad < 0.0 then
      MeshError.fail (MeshError.InvalidAttribute, "PARAM_BAD_ANGLE",
        "autoSeamCut angleThresholdRad must be finite and >= 0")
    else
      let
        val () =
          case maxCharts of
            NONE => ()
          | SOME k =>
              if k < 1 then
                MeshError.fail (MeshError.InvalidAttribute, "PARAM_BAD_MAXCHARTS",
                  "autoSeamCut maxCharts must be >= 1")
              else ()
        val tc = Mesh.triangleCount m
      in
        if tc = 0 then Vector.fromList []
        else
          let
            val idxs = Mesh.indices m
            val faceNormals = Mesh.computeFaceNormals m
            val edgeFaces : (int * int) list ref IntPairTable.table =
              IntPairTable.new (Int.max (16, 3 * tc))
            val edgeKeys = DynArray.new (Int.max (16, 3 * tc), (0, 0))

            fun addEdgeFace (u, v, f) =
              if u = v then ()
              else
                let
                  val (key, dir) = if u < v then ((u, v), 1) else ((v, u), ~1)
                in
                  case IntPairTable.find (edgeFaces, key) of
                    NONE =>
                      (IntPairTable.insert (edgeFaces, key, ref [(f, dir)]);
                       DynArray.push (edgeKeys, key))
                  | SOME r => r := (f, dir) :: (!r)
                end

            fun scanT f =
              if f >= tc then ()
              else
                let
                  val i0 = Vector.sub (idxs, 3 * f)
                  val i1 = Vector.sub (idxs, 3 * f + 1)
                  val i2 = Vector.sub (idxs, 3 * f + 2)
                in
                  addEdgeFace (i0, i1, f);
                  addEdgeFace (i1, i2, f);
                  addEdgeFace (i2, i0, f);
                  scanT (f + 1)
                end
            val () = scanT 0

            val nonSeamAdj = Array.array (tc, [] : int list)
            val allManifoldAdj = Array.array (tc, [] : int list)
            val seamBridges = DynArray.new (tc, (0, 0, 0.0))

            val nKeys = DynArray.length edgeKeys
            fun buildAdj k =
              if k >= nKeys then ()
              else
                let
                  val key = DynArray.sub (edgeKeys, k)
                  val flist = !(IntPairTable.lookup (edgeFaces, key))
                in
                  case flist of
                    [(f1, d1), (f2, d2)] =>
                      if d1 <> d2 then
                        let
                          val n1 = Vector.sub (faceNormals, f1)
                          val n2 = Vector.sub (faceNormals, f2)
                          val dotVal = clamp (~1.0, 1.0, Geom3d.dot3 (n1, n2))
                          val angle = Math.acos dotVal
                        in
                          Array.update (allManifoldAdj, f1, f2 :: Array.sub (allManifoldAdj, f1));
                          Array.update (allManifoldAdj, f2, f1 :: Array.sub (allManifoldAdj, f2));
                          if angle < angleThresholdRad then
                            (Array.update (nonSeamAdj, f1, f2 :: Array.sub (nonSeamAdj, f1));
                             Array.update (nonSeamAdj, f2, f1 :: Array.sub (nonSeamAdj, f2)))
                          else
                            DynArray.push (seamBridges, (f1, f2, angle))
                        end
                      else ()
                  | _ => ();
                  buildAdj (k + 1)
                end
            val () = buildAdj 0

            (* Initial flood-fill charts along non-seam manifold edges *)
            val faceChart = Array.array (tc, ~1)
            val chartLists = DynArray.new (16, [] : int list)
            val bfsQ = Array.array (tc, 0)

            fun floodChart f0 =
              let
                val cid = DynArray.length chartLists
                val () = Array.update (faceChart, f0, cid)
                val () = Array.update (bfsQ, 0, f0)
                fun bfs (head, tail, acc) =
                  if head >= tail then List.rev acc
                  else
                    let
                      val f = Array.sub (bfsQ, head)
                      val acc' = f :: acc
                      val tail' = List.foldl (fn (nb, t) =>
                        if Array.sub (faceChart, nb) < 0 then
                          (Array.update (faceChart, nb, cid);
                           Array.update (bfsQ, t, nb);
                           t + 1)
                        else t) tail (Array.sub (nonSeamAdj, f))
                    in
                      bfs (head + 1, tail', acc')
                    end
                val faces = bfs (0, 1, [])
              in
                DynArray.push (chartLists, faces)
              end

            fun initCharts f =
              if f >= tc then ()
              else
                (if Array.sub (faceChart, f) < 0 then floodChart f else ();
                 initCharts (f + 1))
            val () = initCharts 0

            (* Merge adjacent charts across smallest dihedral seams if exceeding maxCharts *)
            val rawCount = DynArray.length chartLists
            val mergedTris : int vector list =
              case maxCharts of
                NONE =>
                  List.tabulate (rawCount, fn i => Vector.fromList (DynArray.sub (chartLists, i)))
              | SOME maxC =>
                  if rawCount <= maxC then
                    List.tabulate (rawCount, fn i => Vector.fromList (DynArray.sub (chartLists, i)))
                  else
                    let
                      val uf = Array.tabulate (rawCount, fn i => i)
                      fun findU x =
                        let val p = Array.sub (uf, x)
                        in if p = x then x else let val r = findU p in Array.update (uf, x, r); r end end
                      val sortedSeams = ListSort.sort (fn ((_, _, a1), (_, _, a2)) => Real.compare (a1, a2))
                        (DynArray.toList seamBridges)
                      val activeCount = ref rawCount
                      fun mergeLoop [] = ()
                        | mergeLoop ((f1, f2, _) :: rest) =
                            if !activeCount <= maxC then ()
                            else
                              let
                                val c1 = findU (Array.sub (faceChart, f1))
                                val c2 = findU (Array.sub (faceChart, f2))
                              in
                                if c1 <> c2 then
                                  (if c1 < c2 then Array.update (uf, c2, c1)
                                   else Array.update (uf, c1, c2);
                                   activeCount := !activeCount - 1)
                                else ();
                                mergeLoop rest
                              end
                      val () = mergeLoop sortedSeams
                      val buckets = Array.array (rawCount, [] : int list)
                      fun collectF f =
                        if f >= tc then ()
                        else
                          let val r = findU (Array.sub (faceChart, f))
                          in
                            Array.update (buckets, r, f :: Array.sub (buckets, r));
                            collectF (f + 1)
                          end
                      val () = collectF 0
                      fun gather (c, acc) =
                        if c >= rawCount then List.rev acc
                        else
                          case Array.sub (buckets, c) of
                            [] => gather (c + 1, acc)
                          | xs => gather (c + 1, Vector.fromList (List.rev xs) :: acc)
                    in
                      gather (0, [])
                    end

            (* Ensure every chart is a valid topological disk *)
            fun canSplitMore currentTotal =
              case maxCharts of
                NONE => true
              | SOME k => currentTotal < k

            fun cutGraphToDiskMesh subM =
              let
                val he = HalfEdge.fromMesh subM
                val loops = HalfEdge.boundaryLoops he
                val chi = HalfEdge.eulerCharacteristic he
              in
                if chi = 1 andalso List.length loops = 1 then subM
                else cutGraphToDisk subM
              end
              handle MeshError.MeshError _ =>
                let
                  val rep = HalfEdge.fromMeshRepair subM
                  val mRep = HalfEdge.toMesh (#mesh rep)
                in
                  if isTopologicalDisk mRep then mRep
                  else cutGraphToDisk mRep
                end

            val diskPairs =
              let
                fun loop ([], _, acc) = List.rev acc
                  | loop (triVec :: rest, curTotal, acc) =
                      let val subM = Mesh.extractSubmesh (m, triVec)
                      in
                        if isTopologicalDisk subM then
                          loop (rest, curTotal, (triVec, subM) :: acc)
                        else if Vector.length triVec >= 2 andalso canSplitMore curTotal then
                          let val (pA, pB) = bisectFacePatch (m, allManifoldAdj, triVec)
                          in
                            if Vector.length pA > 0 andalso Vector.length pB > 0 then
                              loop (pA :: pB :: rest, curTotal + 1, acc)
                            else
                              loop (rest, curTotal, (triVec, cutGraphToDiskMesh subM) :: acc)
                          end
                        else
                          loop (rest, curTotal, (triVec, cutGraphToDiskMesh subM) :: acc)
                      end
              in
                loop (mergedTris, List.length mergedTris, [])
              end
            fun mapi (_, [], _) = []
              | mapi (i, x :: xs, f) = f (i, x) :: mapi (i + 1, xs, f)
          in
            Vector.fromList (mapi (0, diskPairs, fn (idx, (triIndices, chartMesh)) => {
              chartId = idx,
              triIndices = triIndices,
              mesh = chartMesh
            }))
          end
      end

  (* ---- Skyline rectangle bin packing and atlas assembly ---- *)

  type skyline_node = {x : int, y : int, w : int}

  fun skylineMinY (nodes : skyline_node list, needW : int) : int option =
    let
      fun scan ([], rem, bestY) = if rem <= 0 then SOME bestY else NONE
        | scan ({x = _, y, w} :: rest, rem, bestY) =
            if rem <= 0 then SOME bestY
            else scan (rest, rem - w, Int.max (bestY, y))
    in
      case nodes of
        [] => NONE
      | xs => scan (xs, needW, 0)
    end

  fun mergeSkyline [] = []
    | mergeSkyline [n] = [n]
    | mergeSkyline ((n1 as {x = x1, y = y1, w = w1}) :: (n2 as {x = x2, y = y2, w = w2}) :: rest) =
        if y1 = y2 then mergeSkyline ({x = x1, y = y1, w = w1 + w2} :: rest)
        else n1 :: mergeSkyline (n2 :: rest)

  fun addSkylineLevel (nodes : skyline_node list, bestX : int, bestY : int, rw : int, rh : int)
      : skyline_node list =
    let
      val endX = bestX + rw
      val newTopY = bestY + rh
      fun rebuild ([], acc) = List.rev acc
        | rebuild ({x, y, w} :: rest, acc) =
            let val rEnd = x + w
            in
              if rEnd <= bestX orelse x >= endX then
                rebuild (rest, {x = x, y = y, w = w} :: acc)
              else
                let
                  val acc1 =
                    if x < bestX then {x = x, y = y, w = bestX - x} :: acc
                    else acc
                  val acc2 =
                    if x <= bestX andalso bestX < rEnd then
                      {x = bestX, y = newTopY, w = rw} :: acc1
                    else acc1
                  val acc3 =
                    if rEnd > endX then {x = endX, y = y, w = rEnd - endX} :: acc2
                    else acc2
                in
                  rebuild (rest, acc3)
                end
            end
    in
      mergeSkyline (rebuild (nodes, []))
    end

  fun tryPackSkyline (rects : {idx : int, uw : real, vh : real} list,
                      scale : real, pad : int, binW : int, binH : int, allowRotate90 : bool)
      : {idx : int, px : int, py : int, rotated : bool} list option =
    let
      val maxBinF = Real.fromInt (Int.max (binW, binH))
      val binWF = Real.fromInt binW
      val binHF = Real.fromInt binH
      fun sizeAll ([], acc) = SOME (List.rev acc)
        | sizeAll ({idx, uw, vh} :: rest, acc) =
            let
              val ws = uw * scale
              val hs = vh * scale
              val fits =
                Real.isFinite ws andalso Real.isFinite hs
                andalso (if allowRotate90 then
                           (ws <= maxBinF andalso hs <= maxBinF)
                         else (ws <= binWF andalso hs <= binHF))
            in
              if not fits then NONE
              else
                let
                  val pw = Int.max (1, Real.ceil ws)
                  val ph = Int.max (1, Real.ceil hs)
                in
                  sizeAll (rest, {idx = idx, pw = pw, ph = ph} :: acc)
                end
            end
    in
      case sizeAll (rects, []) of
        NONE => NONE
      | SOME sized =>
          let
            val sorted = ListSort.sort (fn (a, b) =>
              case Int.compare (Int.max (#pw b, #ph b), Int.max (#pw a, #ph a)) of
                EQUAL => Int.compare (Int.min (#pw b, #ph b), Int.min (#pw a, #ph a))
              | ord => ord) sized

            fun placeAll ([], _, acc) = SOME (List.rev acc)
              | placeAll ({idx, pw, ph} :: rest, sky, acc) =
                  let
                    val best = ref (NONE : {x : int, y : int, rw : int, rh : int, rot : bool} option)
                    fun consider (rw, rh, rot) =
                      if rw > binW orelse rh > binH then ()
                      else
                        let
                          fun scanNodes [] = ()
                            | scanNodes (cur as ({x, ...} :: nRest)) =
                                if x + rw > binW then ()
                                else
                                  (case skylineMinY (cur, rw) of
                                     SOME y =>
                                       if y + rh <= binH then
                                         case !best of
                                           NONE => best := SOME {x = x, y = y, rw = rw, rh = rh, rot = rot}
                                         | SOME b =>
                                             if y + rh < #y b + #rh b
                                                orelse (y + rh = #y b + #rh b andalso x < #x b)
                                             then best := SOME {x = x, y = y, rw = rw, rh = rh, rot = rot}
                                             else ()
                                       else ()
                                   | NONE => ();
                                   scanNodes nRest)
                        in
                          scanNodes sky
                        end
                    val () = consider (pw + pad, ph + pad, false)
                    val () = if allowRotate90 then consider (ph + pad, pw + pad, true) else ()
                  in
                    case !best of
                      NONE => NONE
                    | SOME {x, y, rw, rh, rot} =>
                        let val sky' = addSkylineLevel (sky, x, y, rw, rh)
                        in
                          placeAll (rest, sky', {idx = idx, px = pad + x, py = pad + y, rotated = rot} :: acc)
                        end
                  end
          in
            placeAll (sorted, [{x = 0, y = 0, w = binW}], [])
          end
    end

  (* ---- UV distortion metrics ---- *)

  fun uvDistortion (m : Mesh.t) : distortion_report =
    let
      val vc = Mesh.vertexCount m
      val tc = Mesh.triangleCount m
    in
      if tc = 0 then
        {
          flippedTriangles = 0,
          zeroAreaUvTriangles = 0,
          meanConformalError = 0.0,
          maxConformalError = 0.0,
          meanAreaStretch = 0.0,
          atlasEfficiency = 0.0
        }
      else
        case Mesh.texcoords0 m of
          NONE =>
            MeshError.fail (MeshError.InvalidAttribute, "PARAM_NO_UV",
              "uvDistortion requires texcoords0 to be present")
        | SOME uvs =>
            let
              val pos = Mesh.positions m
              val idxs = Mesh.indices m
              val flipped = ref 0
              val zeroArea = ref 0
              val sumConf = ref 0.0
              val maxConf = ref 0.0
              val sumA3ForConf = ref 0.0
              val totalA3 = ref 0.0
              val totalA2 = ref 0.0
              val totalPosA2 = ref 0.0
              val a3Arr = RealArray.array (tc, 0.0)
              val a2AbsArr = RealArray.array (tc, 0.0)

              fun scanMinMaxUv (i, minU, maxU, minV, maxV) =
                if i >= vc then (minU, maxU, minV, maxV)
                else
                  let
                    val u = RealVector.sub (uvs, 2 * i)
                    val v = RealVector.sub (uvs, 2 * i + 1)
                  in
                    scanMinMaxUv (i + 1, Real.min (minU, u), Real.max (maxU, u),
                      Real.min (minV, v), Real.max (maxV, v))
                  end
              val (minU, maxU, minV, maxV) =
                if vc = 0 then (0.0, 1.0, 0.0, 1.0)
                else scanMinMaxUv (1, RealVector.sub (uvs, 0), RealVector.sub (uvs, 0),
                       RealVector.sub (uvs, 1), RealVector.sub (uvs, 1))
              val chartSpan = (maxU - minU) * (maxV - minV)
              val uvSpanArea = Real.max (1.0, chartSpan)
              val uvAreaEps = if chartSpan > 0.0 then 1.0e~15 * chartSpan else 0.0

              fun scanTris f =
                if f >= tc then ()
                else
                  let
                    val i0 = Vector.sub (idxs, 3 * f)
                    val i1 = Vector.sub (idxs, 3 * f + 1)
                    val i2 = Vector.sub (idxs, 3 * f + 2)
                    val p0 = ptAt (pos, i0)
                    val p1 = ptAt (pos, i1)
                    val p2 = ptAt (pos, i2)
                    val d1 = Geom3d.diff3 (p1, p0)
                    val d2 = Geom3d.diff3 (p2, p0)
                    val len1 = Geom3d.norm3 d1
                    val scaleSq3 = Real.max (Geom3d.normSq3 d1, Geom3d.normSq3 d2)
                    val crossN = Geom3d.cross3 (d1, d2)
                    val dblArea3 = Geom3d.norm3 crossN
                    val a3 = 0.5 * dblArea3

                    val u0 = RealVector.sub (uvs, 2 * i0)
                    val v0 = RealVector.sub (uvs, 2 * i0 + 1)
                    val u1 = RealVector.sub (uvs, 2 * i1)
                    val v1 = RealVector.sub (uvs, 2 * i1 + 1)
                    val u2 = RealVector.sub (uvs, 2 * i2)
                    val v2 = RealVector.sub (uvs, 2 * i2 + 1)
                    val a2Signed = 0.5 * ((u1 - u0) * (v2 - v0) - (u2 - u0) * (v1 - v0))
                    val a2Abs = Real.abs a2Signed
                  in
                    RealArray.update (a3Arr, f, a3);
                    RealArray.update (a2AbsArr, f, a2Abs);
                    totalA3 := !totalA3 + a3;
                    totalA2 := !totalA2 + a2Abs;
                    if a2Signed > 0.0 then totalPosA2 := !totalPosA2 + a2Signed else ();
                    if a2Signed < ~uvAreaEps then flipped := !flipped + 1 else ();
                    if a2Abs <= uvAreaEps then zeroArea := !zeroArea + 1 else ();
                    if len1 > 0.0 andalso scaleSq3 > 0.0 andalso dblArea3 > 1.0e~15 * scaleSq3 andalso a2Abs > 0.0 then
                      let
                        val e1 = Geom3d.scale3 (1.0 / len1, d1)
                        val n = Geom3d.scale3 (1.0 / dblArea3, crossN)
                        val e2 = Geom3d.cross3 (n, e1)
                        val x1 = len1
                        val x2 = Geom3d.dot3 (d2, e1)
                        val y2 = Geom3d.dot3 (d2, e2)
                        val duDx = (u1 - u0) / x1
                        val duDy = ((u2 - u0) - duDx * x2) / y2
                        val dvDx = (v1 - v0) / x1
                        val dvDy = ((v2 - v0) - dvDx * x2) / y2
                        val {s1, s2, ...} = Geom3d.svd2x2 (duDx, duDy, dvDx, dvDy)
                        val conf =
                          if s1 > 0.0 andalso s2 > 1.0e~15 * s1 then (s1 / s2) - 1.0
                          else 1.0e12
                      in
                        sumConf := !sumConf + a3 * conf;
                        sumA3ForConf := !sumA3ForConf + a3;
                        if conf > !maxConf then maxConf := conf else ()
                      end
                    else ();
                    scanTris (f + 1)
                  end
              val () = scanTris 0

              val meanConf = if !sumA3ForConf > 0.0 then !sumConf / !sumA3ForConf else 0.0
              val meanStretch =
                if !totalA3 <= 0.0 orelse !totalA2 <= 0.0 then 0.0
                else
                  let
                    fun sumS (f, acc) =
                      if f >= tc then acc
                      else
                        let
                          val a3 = RealArray.sub (a3Arr, f)
                          val a2 = RealArray.sub (a2AbsArr, f)
                        in
                          if a3 <= 0.0 then sumS (f + 1, acc)
                          else
                            let val ratio = (a2 / !totalA2) / (a3 / !totalA3)
                            in sumS (f + 1, acc + a3 * Real.abs (ratio - 1.0)) end
                        end
                  in
                    sumS (0, 0.0) / !totalA3
                  end
              val eff = Real.min (1.0, !totalPosA2 / uvSpanArea)
            in
              {
                flippedTriangles = !flipped,
                zeroAreaUvTriangles = !zeroArea,
                meanConformalError = meanConf,
                maxConformalError = !maxConf,
                meanAreaStretch = meanStretch,
                atlasEfficiency = eff
              }
            end
    end

  (* ---- Atlas packing ---- *)

  fun packAtlas {paddingPx : int, resolutionPx : int, allowRotate90 : bool}
                (charts : Mesh.t vector) : {mesh : Mesh.t, efficiency : real} =
    if paddingPx < 0 orelse resolutionPx <= 0 orelse 2 * paddingPx >= resolutionPx then
      MeshError.fail (MeshError.InvalidAttribute, "PARAM_BAD_ATLAS_CFG",
        "packAtlas requires paddingPx >= 0, resolutionPx > 0, and 2 * paddingPx < resolutionPx")
    else
      let
        val nCharts = Vector.length charts
      in
        if nCharts = 0 then {mesh = Mesh.empty, efficiency = 0.0}
        else
          let
            val binW = resolutionPx - paddingPx
            val binH = resolutionPx - paddingPx
            val usable = Real.fromInt (resolutionPx - 2 * paddingPx)

            val chartInfos = Vector.tabulate (nCharts, fn idx =>
              let
                val c = Vector.sub (charts, idx)
                val vc = Mesh.vertexCount c
                val tc = Mesh.triangleCount c
              in
                if tc = 0 then
                  {idx = idx, mesh = c, minU = 0.0, maxU = 0.0, minV = 0.0, maxV = 0.0, uw = 0.0, vh = 0.0}
                else
                  case Mesh.texcoords0 c of
                    NONE =>
                      MeshError.fail (MeshError.InvalidAttribute, "PARAM_CHART_NO_UV",
                        "packAtlas requires texcoords0 on every non-empty chart")
                  | SOME uvs =>
                      let
                        val () =
                          RealVector.app (fn x =>
                            if Real.isFinite x then ()
                            else MeshError.fail (MeshError.Degenerate, "PARAM_NONFINITE_UV",
                                   "packAtlas chart has non-finite texcoord")) uvs
                        fun scan (i, loU, hiU, loV, hiV) =
                          if i >= vc then (loU, hiU, loV, hiV)
                          else
                            let
                              val u = RealVector.sub (uvs, 2 * i)
                              val v = RealVector.sub (uvs, 2 * i + 1)
                            in
                              scan (i + 1, Real.min (loU, u), Real.max (hiU, u),
                                Real.min (loV, v), Real.max (hiV, v))
                            end
                        val (loU, hiU, loV, hiV) =
                          scan (1, RealVector.sub (uvs, 0), RealVector.sub (uvs, 0),
                            RealVector.sub (uvs, 1), RealVector.sub (uvs, 1))
                      in
                        {idx = idx, mesh = c, minU = loU, maxU = hiU, minV = loV, maxV = hiV,
                         uw = Real.max (1.0e~6, hiU - loU), vh = Real.max (1.0e~6, hiV - loV)}
                      end
              end)

            val nonEmptyRects =
              List.mapPartial (fn info =>
                if Mesh.triangleCount (#mesh info) = 0 then NONE
                else SOME {idx = #idx info, uw = #uw info, vh = #vh info})
                (List.tabulate (nCharts, fn i => Vector.sub (chartInfos, i)))
          in
            if null nonEmptyRects then {mesh = Mesh.empty, efficiency = 0.0}
            else
              let
                val areaSum = List.foldl (fn ({uw, vh, ...}, acc) => acc + uw * vh) 0.0 nonEmptyRects
                val maxSide = List.foldl (fn ({uw, vh, ...}, acc) =>
                  Real.max (acc, Real.min (uw, vh))) 1.0e~6 nonEmptyRects
                val initHi = Real.min (usable / maxSide, Math.sqrt ((usable * usable) / areaSum) * 1.5)
                fun findLo (s, tries) =
                  if tries >= 40 then s
                  else
                    case tryPackSkyline (nonEmptyRects, s, paddingPx, binW, binH, allowRotate90) of
                      SOME _ => s
                    | NONE => findLo (s * 0.5, tries + 1)
                val lo0 = findLo (initHi * 0.5, 0)
                val hi0 = initHi

                fun bsearch (lo, hi, iters) =
                  if iters >= 20 then lo
                  else
                    let val mid = 0.5 * (lo + hi)
                    in
                      case tryPackSkyline (nonEmptyRects, mid, paddingPx, binW, binH, allowRotate90) of
                        SOME _ => bsearch (mid, hi, iters + 1)
                      | NONE => bsearch (lo, mid, iters + 1)
                    end
                val bestScale = bsearch (lo0, hi0, 0)
                val placements =
                  case tryPackSkyline (nonEmptyRects, bestScale, paddingPx, binW, binH, allowRotate90) of
                    SOME ps => ListSort.sort (fn (a, b) => Int.compare (#idx a, #idx b)) ps
                  | NONE =>
                      MeshError.fail (MeshError.LimitExceeded, "PARAM_ATLAS_OVERFLOW",
                        "packAtlas cannot fit charts into resolutionPx with paddingPx")

                val resF = Real.fromInt resolutionPx
                val packedMeshes =
                  List.map (fn {idx, px, py, rotated} =>
                    let
                      val info = Vector.sub (chartInfos, idx)
                      val c = #mesh info
                      val vc = Mesh.vertexCount c
                      val uvs = valOf (Mesh.texcoords0 c)
                      val minU = #minU info
                      val minV = #minV info
                      val maxV = #maxV info
                      val pxF = Real.fromInt px
                      val pyF = Real.fromInt py
                      val newUv = RealArray.array (2 * vc, 0.0)
                      fun upd i =
                        if i >= vc then ()
                        else
                          let
                            val u = RealVector.sub (uvs, 2 * i)
                            val v = RealVector.sub (uvs, 2 * i + 1)
                            val (u', v') =
                              if rotated then
                                ((pxF + (maxV - v) * bestScale) / resF,
                                 (pyF + (u - minU) * bestScale) / resF)
                              else
                                ((pxF + (u - minU) * bestScale) / resF,
                                 (pyF + (v - minV) * bestScale) / resF)
                          in
                            RealArray.update (newUv, 2 * i, clamp (0.0, 1.0, u'));
                            RealArray.update (newUv, 2 * i + 1, clamp (0.0, 1.0, v'));
                            upd (i + 1)
                          end
                      val () = upd 0
                    in
                      Mesh.withTexcoords0 (c, SOME (RealArray.vector newUv))
                    end) placements

                val merged = Mesh.merge packedMeshes
                val dist = uvDistortion merged
              in
                {mesh = merged, efficiency = #atlasEfficiency dist}
              end
          end
      end

  (* ---- End-to-end unwrap ---- *)

  fun unwrap (opts : unwrap_options) (m : Mesh.t) =
    let
      val charts = autoSeamCut {
        angleThresholdRad = #angleThresholdRad opts,
        maxCharts = #maxCharts opts
      } m
      val nCharts = Vector.length charts
      val paramCharts = Vector.map (fn {mesh = cm, ...} =>
        let
          val mLscm =
            lscm {pinA = NONE, pinB = NONE} cm
            handle MeshError.MeshError _ =>
              tutteEmbed {weight = TutteUniform, circleBoundary = true} cm
            | SparseError.SparseError _ =>
              tutteEmbed {weight = TutteUniform, circleBoundary = true} cm
            | TensorError.TensorError _ =>
              tutteEmbed {weight = TutteUniform, circleBoundary = true} cm
          val rep = uvDistortion mLscm
        in
          if #flippedTriangles rep > 0 then
            (tutteEmbed {weight = TutteUniform, circleBoundary = true} cm
             handle MeshError.MeshError _ => mLscm
             | SparseError.SparseError _ => mLscm
             | TensorError.TensorError _ => mLscm)
          else mLscm
        end) charts
      val {mesh = packed, efficiency = _} = packAtlas {
        paddingPx = #paddingPx opts,
        resolutionPx = #resolutionPx opts,
        allowRotate90 = #allowRotate90 opts
      } paramCharts
      val distortion = uvDistortion packed
    in
      {
        mesh = packed,
        chartCount = nCharts,
        distortion = distortion
      }
    end
end
