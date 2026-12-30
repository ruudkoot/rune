(* Discrete differential geometry over `lib/sparse`: cotangent Laplace-Beltrami
   operator, discrete Gaussian/mean/principal curvatures, Crane et al. Heat Method
   geodesics, graph Dijkstra geodesics, Laplace-Beltrami spectral eigenmodes, and
   Dirichlet harmonic scalar fields. *)

(* Implements: MESH_DIFF_GEOM *)
structure MeshDiffGeom :> MESH_DIFF_GEOM =
struct
  type laplacian_system = {
    stiffness : SparseMat.f64,
    massDiag : RealVector.vector
  }

  type curvature_result = {
    gaussian : RealVector.vector,
    mean : RealVector.vector,
    kMin : RealVector.vector,
    kMax : RealVector.vector,
    dirMin : Geom3d.vec3 vector,
    dirMax : Geom3d.vec3 vector,
    vertexArea : RealVector.vector
  }

  type heat_solver = {
    vertexCount : int,
    mesh : Mesh.t,
    heatFac : real SparseDirect.factor option,
    poissonFac : real SparseDirect.factor option,
    compId : int vector,
    compRep : int vector,
    numComps : int,
    meanArea : real
  }

  type geodesic_path = {
    vertices : int vector,
    length : real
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

  fun cornerAngle (u : Geom3d.vec3, v : Geom3d.vec3) : real =
    let
      val un = Geom3d.normalize3 u
      val vn = Geom3d.normalize3 v
    in
      if Real.== (Geom3d.normSq3 un, 0.0) orelse Real.== (Geom3d.normSq3 vn, 0.0) then 0.0
      else
        Math.atan2 (Geom3d.norm3 (Geom3d.cross3 (un, vn)), Geom3d.dot3 (un, vn))
    end

  fun orthoTangentFrame (n : Geom3d.vec3) : Geom3d.vec3 * Geom3d.vec3 =
    let
      val nn = Geom3d.normalize3 n
    in
      if Real.== (Geom3d.normSq3 nn, 0.0) then (Geom3d.unitX, Geom3d.unitY)
      else
        let
          val hint =
            if Real.abs (#dx nn) < 0.9 then Geom3d.unitX
            else Geom3d.unitY
          val t1 = Geom3d.normalize3 (Geom3d.cross3 (nn, hint))
          val t2 = Geom3d.normalize3 (Geom3d.cross3 (nn, t1))
        in
          (t1, t2)
        end
    end

  (* Connected components via union-find over triangle edges *)
  fun computeComponents (m : Mesh.t) : int vector * int vector * int =
    let
      val vc = Mesh.vertexCount m
      val tc = Mesh.triangleCount m
      val idxs = Mesh.indices m
      val parent = Array.tabulate (vc, fn i => i)
      fun findRoot x =
        let val p = Array.sub (parent, x)
        in
          if p = x then x
          else
            let val r = findRoot p
            in Array.update (parent, x, r); r end
        end
      fun union (a, b) =
        let
          val ra = findRoot a
          val rb = findRoot b
        in
          if ra = rb then ()
          else if ra < rb then Array.update (parent, rb, ra)
          else Array.update (parent, ra, rb)
        end
      fun loopT f =
        if f >= tc then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
          in
            union (i0, i1);
            union (i1, i2);
            loopT (f + 1)
          end
      val () = loopT 0
      val rootToComp = Array.array (vc, ~1)
      val compIds = Array.array (vc, 0)
      val reps = DynArray.new (16, 0)
      fun assignV v =
        if v >= vc then ()
        else
          let
            val r = findRoot v
            val c = Array.sub (rootToComp, r)
          in
            if c >= 0 then Array.update (compIds, v, c)
            else
              let val cid = DynArray.length reps
              in
                Array.update (rootToComp, r, cid);
                Array.update (compIds, v, cid);
                DynArray.push (reps, v)
              end;
            assignV (v + 1)
          end
      val () = assignV 0
    in
      (Array.vector compIds, DynArray.toVector reps, DynArray.length reps)
    end

  (* Shared mesh differential geometry assembly *)
  fun assembleGeometry (m : Mesh.t) =
    let
      val vc = Mesh.vertexCount m
      val tc = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      val areaArr = RealArray.array (vc, 0.0)
      val edgeWeights : real ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tc))
      val edgeHalfCounts : int ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tc))
      val edgeKeys = DynArray.new (Int.max (16, 3 * tc), (0, 0))
      val minCotWeight = 1.0e~12

      fun recordEdge (u, v, w) =
        if u = v then ()
        else
          let val key = orderedPair (u, v)
          in
            (case IntPairTable.find (edgeWeights, key) of
               NONE =>
                 let
                   val wr = ref w
                   val cr = ref 1
                 in
                   IntPairTable.insert (edgeWeights, key, wr);
                   IntPairTable.insert (edgeHalfCounts, key, cr);
                   DynArray.push (edgeKeys, key)
                 end
             | SOME wr =>
                 let val cr = IntPairTable.lookup (edgeHalfCounts, key)
                 in
                   wr := !wr + w;
                   cr := !cr + 1
                 end)
          end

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
            val e0 = Geom3d.diff3 (p2, p1)
            val e1 = Geom3d.diff3 (p0, p2)
            val e2 = Geom3d.diff3 (p1, p0)
            val l0sq = Geom3d.normSq3 e0
            val l1sq = Geom3d.normSq3 e1
            val l2sq = Geom3d.normSq3 e2
            val scaleSq = Real.max (l0sq, Real.max (l1sq, l2sq))
            val crossN = Geom3d.cross3 (Geom3d.diff3 (p1, p0), Geom3d.diff3 (p2, p0))
            val dblArea = Geom3d.norm3 crossN
          in
            if scaleSq <= 0.0 orelse dblArea <= 1.0e~15 * scaleSq then
              (recordEdge (i0, i1, 0.0);
               recordEdge (i1, i2, 0.0);
               recordEdge (i2, i0, 0.0);
               scanTris (f + 1))
            else
              let
                val area = 0.5 * dblArea
                val d0 = Geom3d.dot3 (Geom3d.diff3 (p1, p0), Geom3d.diff3 (p2, p0))
                val d1 = Geom3d.dot3 (Geom3d.diff3 (p0, p1), Geom3d.diff3 (p2, p1))
                val d2 = Geom3d.dot3 (Geom3d.diff3 (p0, p2), Geom3d.diff3 (p1, p2))
                val cot0 = clamp (~1.0e8, 1.0e8, d0 / dblArea)
                val cot1 = clamp (~1.0e8, 1.0e8, d1 / dblArea)
                val cot2 = clamp (~1.0e8, 1.0e8, d2 / dblArea)
                val (a0, a1, a2) =
                  if d0 >= 0.0 andalso d1 >= 0.0 andalso d2 >= 0.0 then
                    (Real.max (0.0, 0.125 * (l2sq * cot2 + l1sq * cot1)),
                     Real.max (0.0, 0.125 * (l2sq * cot2 + l0sq * cot0)),
                     Real.max (0.0, 0.125 * (l1sq * cot1 + l0sq * cot0)))
                  else if d0 < 0.0 then
                    (0.5 * area, 0.25 * area, 0.25 * area)
                  else if d1 < 0.0 then
                    (0.25 * area, 0.5 * area, 0.25 * area)
                  else
                    (0.25 * area, 0.25 * area, 0.5 * area)
              in
                RealArray.update (areaArr, i0, RealArray.sub (areaArr, i0) + a0);
                RealArray.update (areaArr, i1, RealArray.sub (areaArr, i1) + a1);
                RealArray.update (areaArr, i2, RealArray.sub (areaArr, i2) + a2);
                recordEdge (i1, i2, 0.5 * cot0);
                recordEdge (i2, i0, 0.5 * cot1);
                recordEdge (i0, i1, 0.5 * cot2);
                scanTris (f + 1)
              end
          end
      val () = scanTris 0

      val diagArr = RealArray.array (vc, 0.0)
      val nEdges = DynArray.length edgeKeys
      val entries = ref ([] : (int * int * real) list)
      fun addEdgeEntries k =
        if k >= nEdges then ()
        else
          let
            val key as (u, v) = DynArray.sub (edgeKeys, k)
            val rawW = !(IntPairTable.lookup (edgeWeights, key))
            val w = Real.max (minCotWeight, rawW)
          in
            RealArray.update (diagArr, u, RealArray.sub (diagArr, u) + w);
            RealArray.update (diagArr, v, RealArray.sub (diagArr, v) + w);
            entries := (u, v, ~w) :: (v, u, ~w) :: (!entries);
            addEdgeEntries (k + 1)
          end
      val () = addEdgeEntries 0
      fun addDiagEntries i =
        if i >= vc then ()
        else
          (entries := (i, i, RealArray.sub (diagArr, i)) :: (!entries);
           addDiagEntries (i + 1))
      val () = addDiagEntries 0
      val stiffness = SparseMat.fromTriplets TensorDtype.f64 {
        rows = vc,
        cols = vc,
        entries = !entries
      }
    in
      {
        stiffness = stiffness,
        massDiag = RealArray.vector areaArr,
        edgeKeys = edgeKeys,
        edgeWeights = edgeWeights,
        edgeHalfCounts = edgeHalfCounts
      }
    end

  fun cotangentLaplacian (m : Mesh.t) : laplacian_system =
    let
      val {stiffness, massDiag, ...} = assembleGeometry m
    in
      {stiffness = stiffness, massDiag = massDiag}
    end

  fun curvature (m : Mesh.t) : curvature_result =
    let
      val vc = Mesh.vertexCount m
      val tc = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
    in
      if vc = 0 then
        {
          gaussian = RealVector.fromList [],
          mean = RealVector.fromList [],
          kMin = RealVector.fromList [],
          kMax = RealVector.fromList [],
          dirMin = Vector.fromList [],
          dirMax = Vector.fromList [],
          vertexArea = RealVector.fromList []
        }
      else
        let
          val {stiffness = _, massDiag, edgeKeys, edgeHalfCounts, ...} = assembleGeometry m
          val isBndVert = Array.array (vc, false)
          val hasIncidentFace = Array.array (vc, false)
          val nEdges = DynArray.length edgeKeys
          fun markBnd k =
            if k >= nEdges then ()
            else
              let
                val key as (u, v) = DynArray.sub (edgeKeys, k)
                val cnt = !(IntPairTable.lookup (edgeHalfCounts, key))
              in
                if cnt = 1 then
                  (Array.update (isBndVert, u, true);
                   Array.update (isBndVert, v, true))
                else ();
                markBnd (k + 1)
              end
          val () = markBnd 0

          val angleSum = RealArray.array (vc, 0.0)
          val normX = RealArray.array (vc, 0.0)
          val normY = RealArray.array (vc, 0.0)
          val normZ = RealArray.array (vc, 0.0)
          val lapX = RealArray.array (vc, 0.0)
          val lapY = RealArray.array (vc, 0.0)
          val lapZ = RealArray.array (vc, 0.0)
          val adjVerts = Array.array (vc, [] : int list)

          fun addLap (i : int, p : Geom3d.point3, q : Geom3d.point3, w : real) =
            (RealArray.update (lapX, i, RealArray.sub (lapX, i) + w * (#x p - #x q));
             RealArray.update (lapY, i, RealArray.sub (lapY, i) + w * (#y p - #y q));
             RealArray.update (lapZ, i, RealArray.sub (lapZ, i) + w * (#z p - #z q)))

          fun scanTris f =
            if f >= tc then ()
            else
              let
                val i0 = Vector.sub (idxs, 3 * f)
                val i1 = Vector.sub (idxs, 3 * f + 1)
                val i2 = Vector.sub (idxs, 3 * f + 2)
                val () = Array.update (hasIncidentFace, i0, true)
                val () = Array.update (hasIncidentFace, i1, true)
                val () = Array.update (hasIncidentFace, i2, true)
                val () = Array.update (adjVerts, i0, i1 :: i2 :: Array.sub (adjVerts, i0))
                val () = Array.update (adjVerts, i1, i2 :: i0 :: Array.sub (adjVerts, i1))
                val () = Array.update (adjVerts, i2, i0 :: i1 :: Array.sub (adjVerts, i2))
                val p0 = ptAt (pos, i0)
                val p1 = ptAt (pos, i1)
                val p2 = ptAt (pos, i2)
                val u01 = Geom3d.diff3 (p1, p0)
                val u02 = Geom3d.diff3 (p2, p0)
                val u10 = Geom3d.negVec3 u01
                val u12 = Geom3d.diff3 (p2, p1)
                val u20 = Geom3d.negVec3 u02
                val u21 = Geom3d.negVec3 u12
                val a0 = cornerAngle (u01, u02)
                val a1 = cornerAngle (u10, u12)
                val a2 = cornerAngle (u20, u21)
                val crossN = Geom3d.cross3 (u01, u02)
                val dblArea = Geom3d.norm3 crossN
                val scaleSq = Real.max (Geom3d.normSq3 u01, Real.max (Geom3d.normSq3 u02, Geom3d.normSq3 u12))
              in
                RealArray.update (angleSum, i0, RealArray.sub (angleSum, i0) + a0);
                RealArray.update (angleSum, i1, RealArray.sub (angleSum, i1) + a1);
                RealArray.update (angleSum, i2, RealArray.sub (angleSum, i2) + a2);
                if scaleSq > 0.0 andalso dblArea > 1.0e~15 * scaleSq then
                  let
                    val fnrm = Geom3d.scale3 (1.0 / dblArea, crossN)
                    val d0 = Geom3d.dot3 (u01, u02)
                    val d1 = Geom3d.dot3 (u10, u12)
                    val d2 = Geom3d.dot3 (u20, u21)
                    val cot0 = 0.5 * clamp (~1.0e8, 1.0e8, d0 / dblArea)
                    val cot1 = 0.5 * clamp (~1.0e8, 1.0e8, d1 / dblArea)
                    val cot2 = 0.5 * clamp (~1.0e8, 1.0e8, d2 / dblArea)
                    fun addN (v, ang) =
                      (RealArray.update (normX, v, RealArray.sub (normX, v) + ang * #dx fnrm);
                       RealArray.update (normY, v, RealArray.sub (normY, v) + ang * #dy fnrm);
                       RealArray.update (normZ, v, RealArray.sub (normZ, v) + ang * #dz fnrm))
                  in
                    addN (i0, a0);
                    addN (i1, a1);
                    addN (i2, a2);
                    addLap (i1, p1, p2, cot0);
                    addLap (i2, p2, p1, cot0);
                    addLap (i2, p2, p0, cot1);
                    addLap (i0, p0, p2, cot1);
                    addLap (i0, p0, p1, cot2);
                    addLap (i1, p1, p0, cot2)
                  end
                else ();
                scanTris (f + 1)
              end
          val () = scanTris 0

          val gaussArr = RealArray.array (vc, 0.0)
          val meanArr = RealArray.array (vc, 0.0)
          val kMinArr = RealArray.array (vc, 0.0)
          val kMaxArr = RealArray.array (vc, 0.0)
          val dirMinArr = Array.array (vc, Geom3d.unitX)
          val dirMaxArr = Array.array (vc, Geom3d.unitY)
          val nbrStamp = Array.array (vc, ~1)

          fun computeVert v =
            if v >= vc then ()
            else
              let
                val area = RealVector.sub (massDiag, v)
              in
                if not (Array.sub (hasIncidentFace, v)) orelse area <= 0.0 then
                  computeVert (v + 1)
                else
                  let
                    val targetAngle =
                      if Array.sub (isBndVert, v) then Math.pi else 2.0 * Math.pi
                    val defect = targetAngle - RealArray.sub (angleSum, v)
                    val kG = defect / area
                    val nRaw : Geom3d.vec3 = {
                      dx = RealArray.sub (normX, v),
                      dy = RealArray.sub (normY, v),
                      dz = RealArray.sub (normZ, v)
                    }
                    val nUnit =
                      let val u = Geom3d.normalize3 nRaw
                      in if Real.== (Geom3d.normSq3 u, 0.0) then Geom3d.unitZ else u end
                    val lVec : Geom3d.vec3 = {
                      dx = RealArray.sub (lapX, v),
                      dy = RealArray.sub (lapY, v),
                      dz = RealArray.sub (lapZ, v)
                    }
                    val hMag = 0.5 * Geom3d.norm3 lVec / area
                    val hVal =
                      if Geom3d.dot3 (lVec, nUnit) >= 0.0 then hMag else ~hMag
                    val d2 = hVal * hVal - kG
                    val disc = if Real.isNan d2 then d2 else Math.sqrt (Real.max (0.0, d2))
                    val k1 = hVal + disc
                    val k2 = hVal - disc
                    val (t1, t2) = orthoTangentFrame nUnit
                    val pv = ptAt (pos, v)
                    (* Fit 2x2 symmetric shape operator S = [[a, b], [b, c]] in (t1, t2) *)
                    val () = Array.update (nbrStamp, v, v)
                    fun dedup ([], acc) = acc
                      | dedup (x :: xs, acc) =
                          if Array.sub (nbrStamp, x) = v then dedup (xs, acc)
                          else (Array.update (nbrStamp, x, v); dedup (xs, x :: acc))
                    val nbrs = dedup (Array.sub (adjVerts, v), [])
                    val (sumLen, cntLen) =
                      List.foldl (fn (nb, (s, c)) =>
                        let val d = Geom3d.dist3 (ptAt (pos, nb), pv)
                        in if d > 0.0 then (s + d, c + 1) else (s, c) end) (0.0, 0) nbrs
                    val eRef = if cntLen > 0 then sumLen / Real.fromInt cntLen else 1.0
                    val ata = Array.array (9, 0.0)
                    val atb = Array.array (3, 0.0)
                    fun addSample nb =
                      let
                        val pq = ptAt (pos, nb)
                        val e = Geom3d.diff3 (pq, pv)
                        val eLen = Geom3d.norm3 e
                      in
                        if eLen <= 0.0 then ()
                        else
                          let
                            val en = Geom3d.scale3 (1.0 / eLen, e)
                            val u = Geom3d.dot3 (en, t1)
                            val w = Geom3d.dot3 (en, t2)
                            val r2 = u * u + w * w
                          in
                            if r2 <= 1.0e~14 then ()
                            else
                              let
                                val r = Math.sqrt r2
                                val c = u / r
                                val s = w / r
                                (* Dimensionless scaled normal curvature kappaN * eRef *)
                                val kappaScaled = ~2.0 * Geom3d.dot3 (en, nUnit) * (eRef / eLen)
                                val b0 = c * c
                                val b1 = 2.0 * c * s
                                val b2 = s * s
                                val wt = eRef / eLen
                                val bs = [b0, b1, b2]
                                fun updRow (rIdx, []) = ()
                                  | updRow (rIdx, br :: rRest) =
                                      let
                                        fun updCol (cIdx, []) = ()
                                          | updCol (cIdx, bc :: cRest) =
                                              (Array.update (ata, 3 * rIdx + cIdx,
                                                 Array.sub (ata, 3 * rIdx + cIdx) + wt * br * bc);
                                               updCol (cIdx + 1, cRest))
                                      in
                                        updCol (0, bs);
                                        Array.update (atb, rIdx,
                                          Array.sub (atb, rIdx) + wt * br * kappaScaled);
                                        updRow (rIdx + 1, rRest)
                                      end
                              in
                                updRow (0, bs)
                              end
                          end
                      end
                    val () = List.app addSample nbrs
                    val (dMax, dMin) =
                      if List.length nbrs < 3 then (t1, t2)
                      else
                        let
                          val mat3 = Tensor.tabulate TensorDtype.f64 ([3, 3], fn [r, c] =>
                            Array.sub (ata, 3 * r + c) | _ => 0.0)
                          val rhs3 = Tensor.fromList TensorDtype.f64 ([3], List.tabulate (3, fn i => Array.sub (atb, i)))
                          val sol = Lapack.solve (mat3, rhs3)
                          val a = Tensor.get (sol, [0])
                          val b = Tensor.get (sol, [1])
                          val c = Tensor.get (sol, [2])
                          val diff = 0.5 * (a - c)
                          val rad = Math.sqrt (diff * diff + b * b)
                          val scaleS = Real.abs a + Real.abs c + 1.0e~14
                        in
                          if rad <= 1.0e~14 * scaleS then (t1, t2)
                          else
                            let
                              val (vx, vy) =
                                if diff >= 0.0 then (diff + rad, b)
                                else (b, rad - diff)
                              val vMax = Geom3d.normalize3 (
                                Geom3d.addVec3 (Geom3d.scale3 (vx, t1), Geom3d.scale3 (vy, t2)))
                              val vMin = Geom3d.normalize3 (Geom3d.cross3 (nUnit, vMax))
                            in
                              (vMax, vMin)
                            end
                        end
                        handle TensorError.TensorError _ => (t1, t2)
                  in
                    RealArray.update (gaussArr, v, kG);
                    RealArray.update (meanArr, v, hVal);
                    RealArray.update (kMaxArr, v, k1);
                    RealArray.update (kMinArr, v, k2);
                    Array.update (dirMaxArr, v, dMax);
                    Array.update (dirMinArr, v, dMin);
                    computeVert (v + 1)
                  end
              end
          val () = computeVert 0
        in
          {
            gaussian = RealArray.vector gaussArr,
            mean = RealArray.vector meanArr,
            kMin = RealArray.vector kMinArr,
            kMax = RealArray.vector kMaxArr,
            dirMin = Array.vector dirMinArr,
            dirMax = Array.vector dirMaxArr,
            vertexArea = massDiag
          }
        end
    end

  fun totalGaussianCurvature (m : Mesh.t) : real =
    let
      val {gaussian, vertexArea, ...} = curvature m
      val n = RealVector.length gaussian
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (gaussian, i) * RealVector.sub (vertexArea, i))
    in
      loop (0, 0.0)
    end

  (* ---- Crane et al. (2013) Heat Method geodesics ---- *)

  fun prepareHeatSolver {timeFactor : real} (m : Mesh.t) : heat_solver =
    if not (Real.isFinite timeFactor) orelse timeFactor <= 0.0 then
      MeshError.fail (MeshError.Degenerate, "DIFFGEOM_BAD_TIMEFACTOR",
        "prepareHeatSolver timeFactor must be finite and > 0")
    else
      let
        val vc = Mesh.vertexCount m
        val pos = Mesh.positions m
        val (compId, compRep, numComps) = computeComponents m
        val {stiffness, massDiag, edgeKeys, ...} = assembleGeometry m
        val nEdges = DynArray.length edgeKeys
        fun sumLengths (k, acc) =
          if k >= nEdges then acc
          else
            let val (u, v) = DynArray.sub (edgeKeys, k)
            in sumLengths (k + 1, acc + Geom3d.dist3 (ptAt (pos, u), ptAt (pos, v))) end
        val meanEdgeLen =
          if nEdges = 0 then 1.0
          else
            let val avg = sumLengths (0, 0.0) / Real.fromInt nEdges
            in if avg > 0.0 then avg else 1.0 end
        val meanArea =
          let
            fun sumPos (i, acc, cnt) =
              if i >= vc then
                if cnt > 0 then acc / Real.fromInt cnt
                else if meanEdgeLen > 0.0 then meanEdgeLen * meanEdgeLen
                else 1.0
              else
                let val a = RealVector.sub (massDiag, i)
                in if a > 0.0 then sumPos (i + 1, acc + a, cnt + 1) else sumPos (i + 1, acc, cnt) end
          in sumPos (0, 0.0, 0) end
        val t = timeFactor * meanEdgeLen * meanEdgeLen

        val rp = SparseMat.rowPtr stiffness
        val ci = SparseMat.colIdx stiffness
        val vs = SparseMat.valuesReal stiffness

        (* Build heatMat = M + t * L *)
        val heatEntries = ref ([] : (int * int * real) list)
        fun buildHeatRow r =
          if r >= vc then ()
          else
            let
              val mr =
                let val a = RealVector.sub (massDiag, r)
                in if a > 0.0 then a else meanArea end
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun loop p =
                if p >= e then ()
                else
                  let
                    val c = Vector.sub (ci, p)
                    val lVal = RealVector.sub (vs, p)
                    val hVal = if c = r then mr + t * lVal else t * lVal
                  in
                    heatEntries := (r, c, hVal) :: (!heatEntries);
                    loop (p + 1)
                  end
            in
              loop s;
              buildHeatRow (r + 1)
            end
        val () = buildHeatRow 0
        val heatMat = SparseMat.fromTriplets TensorDtype.f64 {
          rows = vc,
          cols = vc,
          entries = !heatEntries
        }

        (* Build poissonMat = L with one pinned vertex per connected component *)
        val isPinned = Array.array (vc, false)
        val () = Vector.app (fn v => Array.update (isPinned, v, true)) compRep
        val poisEntries = ref ([] : (int * int * real) list)
        fun buildPoisRow r =
          if r >= vc then ()
          else if Array.sub (isPinned, r) then
            (poisEntries := (r, r, 1.0) :: (!poisEntries);
             buildPoisRow (r + 1))
          else
            let
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              val diagEmpty = ref true
              fun loop p =
                if p >= e then ()
                else
                  let
                    val c = Vector.sub (ci, p)
                    val v = RealVector.sub (vs, p)
                  in
                    if c = r then
                      let val dv = if v > 0.0 then v else 1.0
                      in
                        diagEmpty := false;
                        poisEntries := (r, r, dv) :: (!poisEntries)
                      end
                    else if not (Array.sub (isPinned, c)) then
                      poisEntries := (r, c, v) :: (!poisEntries)
                    else ();
                    loop (p + 1)
                  end
            in
              loop s;
              if !diagEmpty then poisEntries := (r, r, 1.0) :: (!poisEntries) else ();
              buildPoisRow (r + 1)
            end
        val () = buildPoisRow 0
        val poissonMat = SparseMat.fromTriplets TensorDtype.f64 {
          rows = vc,
          cols = vc,
          entries = !poisEntries
        }
        val (heatFac, poissonFac) =
          if vc = 0 then (NONE, NONE)
          else
            (SOME (SparseDirect.factorize SparseDirect.defaultOptions heatMat),
             SOME (SparseDirect.factorize SparseDirect.defaultOptions poissonMat))
      in
        {
          vertexCount = vc,
          mesh = m,
          heatFac = heatFac,
          poissonFac = poissonFac,
          compId = compId,
          compRep = compRep,
          numComps = numComps,
          meanArea = meanArea
        }
      end

  fun checkVertIndex (vc : int, v : int) =
    if v < 0 orelse v >= vc then
      MeshError.fail (MeshError.InvalidIndex, "DIFFGEOM_VERT_OOB",
        "vertex index " ^ Int.toString v ^ " out of bounds [0, " ^ Int.toString vc ^ ")")
    else ()

  fun heatDistances (solver : heat_solver, sourceVertices : int list) : RealVector.vector =
    let
      val vc = #vertexCount solver
      val () = List.app (fn v => checkVertIndex (vc, v)) sourceVertices
    in
      if vc = 0 then RealVector.fromList []
      else if null sourceVertices then
        RealVector.tabulate (vc, fn _ => Real.posInf)
      else
        let
          val m = #mesh solver
          val tc = Mesh.triangleCount m
          val pos = Mesh.positions m
          val idxs = Mesh.indices m
          val compId = #compId solver
          val compRep = #compRep solver
          val numComps = #numComps solver
          val compHasSrc = Array.array (numComps, false)
          val deltaScale = #meanArea solver
          val deltaArr = Array.array (vc, 0.0)
          val () = List.app (fn v =>
            (Array.update (deltaArr, v, deltaScale);
             Array.update (compHasSrc, Vector.sub (compId, v), true))) sourceVertices
          val deltaRv = RealVector.tabulate (vc, fn i => Array.sub (deltaArr, i))
          val u = Tensor.toRealVector (SparseDirect.solveWith (valOf (#heatFac solver), Tensor.fromRealVector ([vc], deltaRv)))

          val divArr = Array.array (vc, 0.0)
          fun accumDiv f =
            if f >= tc then ()
            else
              let
                val i0 = Vector.sub (idxs, 3 * f)
                val i1 = Vector.sub (idxs, 3 * f + 1)
                val i2 = Vector.sub (idxs, 3 * f + 2)
                val p0 = ptAt (pos, i0)
                val p1 = ptAt (pos, i1)
                val p2 = ptAt (pos, i2)
                val e0 = Geom3d.diff3 (p2, p1)
                val e1 = Geom3d.diff3 (p0, p2)
                val e2 = Geom3d.diff3 (p1, p0)
                val scaleSq = Real.max (Geom3d.normSq3 e0, Real.max (Geom3d.normSq3 e1, Geom3d.normSq3 e2))
                val crossN = Geom3d.cross3 (Geom3d.diff3 (p1, p0), Geom3d.diff3 (p2, p0))
                val dblArea = Geom3d.norm3 crossN
              in
                if scaleSq <= 0.0 orelse dblArea <= 1.0e~15 * scaleSq then accumDiv (f + 1)
                else
                  let
                    val nVec = Geom3d.scale3 (1.0 / dblArea, crossN)
                    val u0 = RealVector.sub (u, i0)
                    val u1 = RealVector.sub (u, i1)
                    val u2 = RealVector.sub (u, i2)
                    val nx0 = Geom3d.cross3 (nVec, e0)
                    val nx1 = Geom3d.cross3 (nVec, e1)
                    val nx2 = Geom3d.cross3 (nVec, e2)
                    val gradU = Geom3d.scale3 (1.0 / dblArea,
                      Geom3d.addVec3 (Geom3d.scale3 (u0, nx0),
                        Geom3d.addVec3 (Geom3d.scale3 (u1, nx1), Geom3d.scale3 (u2, nx2))))
                    val gUnit = Geom3d.normalize3 gradU
                  in
                    if Real.== (Geom3d.normSq3 gUnit, 0.0) then accumDiv (f + 1)
                    else
                      let
                        val xVec = Geom3d.negVec3 gUnit
                        val d0 = 0.5 * Geom3d.dot3 (xVec, nx0)
                        val d1 = 0.5 * Geom3d.dot3 (xVec, nx1)
                        val d2 = 0.5 * Geom3d.dot3 (xVec, nx2)
                      in
                        Array.update (divArr, i0, Array.sub (divArr, i0) + d0);
                        Array.update (divArr, i1, Array.sub (divArr, i1) + d1);
                        Array.update (divArr, i2, Array.sub (divArr, i2) + d2);
                        accumDiv (f + 1)
                      end
                  end
              end
          val () = accumDiv 0
          val () = Vector.app (fn r => Array.update (divArr, r, 0.0)) compRep
          val divRv = RealVector.tabulate (vc, fn i => Array.sub (divArr, i))
          val phi = Tensor.toRealVector (SparseDirect.solveWith (valOf (#poissonFac solver), Tensor.fromRealVector ([vc], divRv)))

          val compMin = Array.array (numComps, Real.posInf)
          val () = List.app (fn s =>
            let
              val c = Vector.sub (compId, s)
              val ps = RealVector.sub (phi, s)
            in
              if ps < Array.sub (compMin, c) then Array.update (compMin, c, ps) else ()
            end) sourceVertices
        in
          RealVector.tabulate (vc, fn i =>
            let val c = Vector.sub (compId, i)
            in
              if not (Array.sub (compHasSrc, c)) then Real.posInf
              else Real.max (0.0, RealVector.sub (phi, i) - Array.sub (compMin, c))
            end)
        end
    end

  (* ---- Graph Dijkstra geodesics via lib/graph ---- *)

  fun buildMeshGraph (m : Mesh.t, extraSources : int list) : GraphCsr.t =
    let
      val vc = Mesh.vertexCount m
      val tc = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      val seen : unit IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tc))
      val edges = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
      fun addUndir (u, v) =
        if u = v then ()
        else
          let val key = orderedPair (u, v)
          in
            case IntPairTable.find (seen, key) of
              SOME () => ()
            | NONE =>
                let val w = Geom3d.dist3 (ptAt (pos, u), ptAt (pos, v))
                in
                  IntPairTable.insert (seen, key, ());
                  edges := {src = u, dst = v, weight = w, directed = true}
                        :: {src = v, dst = u, weight = w, directed = true}
                        :: (!edges)
                end
          end
      fun loopT f =
        if f >= tc then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
          in
            addUndir (i0, i1);
            addUndir (i1, i2);
            addUndir (i2, i0);
            loopT (f + 1)
          end
      val () = loopT 0
    in
      case extraSources of
        [] =>
          GraphCsr.fromEdges {
            direction = GraphCsr.Directed,
            nodeCount = vc,
            edges = !edges
          }
      | srcs =>
          let
            val super = vc
            val () = List.app (fn s =>
              edges := {src = super, dst = s, weight = 0.0, directed = true} :: (!edges)) srcs
          in
            GraphCsr.fromEdges {
              direction = GraphCsr.Directed,
              nodeCount = vc + 1,
              edges = !edges
            }
          end
    end

  fun dijkstraDistances (m : Mesh.t, sourceVertices : int list) : RealVector.vector =
    let
      val vc = Mesh.vertexCount m
      val () = List.app (fn v => checkVertIndex (vc, v)) sourceVertices
    in
      if vc = 0 then RealVector.fromList []
      else if null sourceVertices then
        RealVector.tabulate (vc, fn _ => Real.posInf)
      else
        let
          val g = buildMeshGraph (m, sourceVertices)
          val res = GraphPath.dijkstra (GraphCsr.fullView g, vc)
          val d = #dist res
        in
          RealVector.tabulate (vc, fn i => Vector.sub (d, i))
        end
    end

  fun dijkstraPath (m : Mesh.t, src : int, dst : int) : geodesic_path option =
    let
      val vc = Mesh.vertexCount m
      val () = checkVertIndex (vc, src)
      val () = checkVertIndex (vc, dst)
      val g = buildMeshGraph (m, [])
    in
      case GraphPath.dijkstraPath (GraphCsr.fullView g, src, dst) of
        NONE => NONE
      | SOME {nodes, cost, ...} =>
          SOME {vertices = Vector.fromList nodes, length = cost}
    end

  (* ---- Spectral modes and harmonic fields ---- *)

  fun spectralModes {k, tol, maxIter, seed} (m : Mesh.t) =
    if k < 0 orelse maxIter < 0 orelse not (Real.isFinite tol) orelse tol <= 0.0 then
      MeshError.fail (MeshError.InvalidAttribute, "DIFFGEOM_BAD_EIGEN_OPTS",
        "spectralModes requires k >= 0, maxIter >= 0, and finite tol > 0")
    else
      let
        val vc = Mesh.vertexCount m
      in
        if vc = 0 orelse k = 0 then
          {
            eigenvalues = Vector.fromList [],
            eigenfunctions = Vector.fromList [],
            converged = true
          }
        else
          let
            val (_, _, numComps) = computeComponents m
            val {stiffness, massDiag} = cotangentLaplacian m
            val avail = Int.max (0, vc - numComps)
            val want = Int.min (k, avail)
          in
            if want = 0 then
              {
                eigenvalues = Vector.fromList [],
                eigenfunctions = Vector.fromList [],
                converged = true
              }
            else
              let
                (* Solve generalized Laplace-Beltrami L u = lambda M u via symmetric reduction
                   A_sym y = (meanArea * lambda) y, where A_sym = (M / meanArea)^(-1/2) L (M / meanArea)^(-1/2). *)
                val rp = SparseMat.rowPtr stiffness
                val ci = SparseMat.colIdx stiffness
                val vs = SparseMat.valuesReal stiffness
                val meanArea =
                  let
                    fun lp (i, acc, cnt) =
                      if i >= vc then if cnt > 0 then acc / Real.fromInt cnt else 1.0
                      else
                        let val a = RealVector.sub (massDiag, i)
                        in if a > 0.0 then lp (i + 1, acc + a, cnt + 1) else lp (i + 1, acc, cnt) end
                  in lp (0, 0.0, 0) end
                val invSqrtRel = Array.tabulate (vc, fn r =>
                  let
                    val a = RealVector.sub (massDiag, r)
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun hasPosDiag p =
                      if p >= e then false
                      else if Vector.sub (ci, p) = r then RealVector.sub (vs, p) > 0.0
                      else hasPosDiag (p + 1)
                  in
                    if a > 0.0 then 1.0 / Math.sqrt (a / meanArea)
                    else if hasPosDiag s then 1.0
                    else 0.0
                  end)
                val symEntries = ref ([] : (int * int * real) list)
                fun buildSym r =
                  if r >= vc then ()
                  else
                    let
                      val sr = Array.sub (invSqrtRel, r)
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun loop p =
                        if p >= e then ()
                        else
                          let
                            val c = Vector.sub (ci, p)
                            val v = RealVector.sub (vs, p) * sr * Array.sub (invSqrtRel, c)
                          in
                            symEntries := (r, c, v) :: (!symEntries);
                            loop (p + 1)
                          end
                    in
                      loop s;
                      buildSym (r + 1)
                    end
                val () = buildSym 0
                val symOp = SparseMat.fromTriplets TensorDtype.f64 {
                  rows = vc,
                  cols = vc,
                  entries = !symEntries
                }
                val kReq = Int.min (vc, want + numComps)
                val symLinOp = LinearOp.fromSparse symOp
                (* Use block LOBPCG so symmetric meshes with repeated eigenvalues
                   (e.g., spherical harmonics of multiplicity 2l + 1) recover full eigenspaces. *)
                val {values, vectors, converged, ...} =
                  SparseEigen.lobpcg
                    {
                      k = kReq,
                      largest = false,
                      tol = tol,
                      maxIter = Int.max (1, maxIter),
                      seed = seed
                    }
                    {a = symLinOp, b = NONE, precond = NONE, x0 = NONE}
                val valsRv = Tensor.toRealVector values
                val nFound = RealVector.length valsRv
                val drop = Int.min (numComps, nFound)
                val takeCount = Int.min (want, nFound - drop)
                val sqrtMeanArea = Math.sqrt meanArea
              in
                {
                  eigenvalues = Vector.tabulate (takeCount, fn i =>
                    Real.max (0.0, RealVector.sub (valsRv, drop + i) / meanArea)),
                  eigenfunctions = Vector.tabulate (takeCount, fn i =>
                    RealVector.tabulate (vc, fn j =>
                      (Tensor.get (vectors, [j, drop + i]) * Array.sub (invSqrtRel, j)) / sqrtMeanArea)),
                  converged = converged
                }
              end
          end
      end

  fun harmonicField {constraints : (int * real) list} (m : Mesh.t) : RealVector.vector =
    let
      val vc = Mesh.vertexCount m
      val () = List.app (fn (v, x) =>
        (checkVertIndex (vc, v);
         if Real.isFinite x then ()
         else MeshError.fail (MeshError.Degenerate, "DIFFGEOM_NONFINITE_CONSTRAINT",
                "harmonicField constraint value must be finite"))) constraints
    in
      if vc = 0 then RealVector.fromList []
      else if null constraints then RealVector.tabulate (vc, fn _ => 0.0)
      else
        let
          val {stiffness, ...} = cotangentLaplacian m
          val (compId, compRep, numComps) = computeComponents m
          val isConstrained = Array.array (vc, false)
          val fixedVal = Array.array (vc, 0.0)
          val compHasConstraint = Array.array (numComps, false)
          val () = List.app (fn (v, x) =>
            (Array.update (isConstrained, v, true);
             Array.update (fixedVal, v, x);
             Array.update (compHasConstraint, Vector.sub (compId, v), true))) constraints
          (* Pin one representative in any unconstrained component so system is SPD *)
          fun pinUnconstrained c =
            if c >= numComps then ()
            else
              (if not (Array.sub (compHasConstraint, c)) then
                 let val rep = Vector.sub (compRep, c)
                 in
                   Array.update (isConstrained, rep, true);
                   Array.update (fixedVal, rep, 0.0)
                 end
               else ();
               pinUnconstrained (c + 1))
          val () = pinUnconstrained 0

          val rp = SparseMat.rowPtr stiffness
          val ci = SparseMat.colIdx stiffness
          val vs = SparseMat.valuesReal stiffness
          val entries = ref ([] : (int * int * real) list)
          val rhs = Array.array (vc, 0.0)

          fun buildRow r =
            if r >= vc then ()
            else if Array.sub (isConstrained, r) then
              (entries := (r, r, 1.0) :: (!entries);
               Array.update (rhs, r, Array.sub (fixedVal, r));
               buildRow (r + 1))
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                val diagEmpty = ref true
                fun loop (p, bAcc) =
                  if p >= e then bAcc
                  else
                    let
                      val c = Vector.sub (ci, p)
                      val v = RealVector.sub (vs, p)
                    in
                      if c = r then
                        let val dv = if v > 0.0 then v else 1.0
                        in
                          diagEmpty := false;
                          entries := (r, r, dv) :: (!entries);
                          loop (p + 1, bAcc)
                        end
                      else if Array.sub (isConstrained, c) then
                        loop (p + 1, bAcc - v * Array.sub (fixedVal, c))
                      else
                        (entries := (r, c, v) :: (!entries);
                         loop (p + 1, bAcc))
                    end
                val bVal = loop (s, 0.0)
              in
                if !diagEmpty then entries := (r, r, 1.0) :: (!entries) else ();
                Array.update (rhs, r, bVal);
                buildRow (r + 1)
              end
          val () = buildRow 0
          val sysMat = SparseMat.fromTriplets TensorDtype.f64 {
            rows = vc,
            cols = vc,
            entries = !entries
          }
          val rhsRv = RealVector.tabulate (vc, fn i => Array.sub (rhs, i))
          val sol = Tensor.toRealVector (SparseDirect.solve SparseDirect.defaultOptions (sysMat, Tensor.fromRealVector ([vc], rhsRv)))
        in
          sol
        end
    end
end
