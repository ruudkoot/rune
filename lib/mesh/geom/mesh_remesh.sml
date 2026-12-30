(* Mesh decimation (Garland-Heckbert QEM with boundary and attribute preservation),
   subdivision surfaces (Loop, Catmull-Clark, Sqrt(3), Midpoint), Botsch-Kobbelt
   isotropic remeshing, and Laplacian / Taubin / implicit / bilateral smoothing. *)

(* Implements: MESH_REMESH *)
structure MeshRemesh :> MESH_REMESH =
struct
  (* ---- Public types ---- *)

  type decimate_options = {
    targetTriangles : int option,
    maxError : real option,
    preserveBoundary : bool,
    boundaryWeight : real,
    preserveAttributes : bool,
    attributeWeight : real,
    checkFoldover : bool
  }

  type decimate_result = {
    mesh : Mesh.t,
    collapses : int,
    maxCollapseError : real
  }

  type isotropic_options = {
    targetEdgeLength : real,
    iterations : int,
    preserveBoundary : bool,
    featureAngleRad : real option,
    reproject : bool
  }

  datatype smooth_mode =
      LaplacianUniform of {lambda : real, iterations : int, preserveBoundary : bool}
    | LaplacianCotangent of {lambda : real, iterations : int, preserveBoundary : bool}
    | Taubin of {lambda : real, mu : real, iterations : int, preserveBoundary : bool}
    | ImplicitMeanCurvature of {timeStep : real, iterations : int}
    | Bilateral of {sigmaC : real, sigmaS : real, iterations : int}

  val defaultDecimateOptions : decimate_options = {
    targetTriangles = NONE,
    maxError = SOME 1.0e~4,
    preserveBoundary = true,
    boundaryWeight = 100.0,
    preserveAttributes = true,
    attributeWeight = 1.0,
    checkFoldover = true
  }

  (* ---- Hash tables and geometry helpers ---- *)

  structure IntPairTable = HashTableFn (
    struct
      type hash_key = int * int
      fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
      fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
    end
  )

  fun orderedPair (a : int, b : int) : int * int =
    if a < b then (a, b) else (b, a)

  fun clampReal (lo : real, hi : real, x : real) : real =
    Real.max (lo, Real.min (hi, x))

  fun checkNonNegInt (code, label, n : int) =
    if n < 0 then
      MeshError.fail (MeshError.InvalidIndex, code,
        label ^ " must be >= 0 (got " ^ Int.toString n ^ ")")
    else ()

  fun checkPosReal (code, label, x : real) =
    if not (Real.isFinite x) orelse x <= 0.0 then
      MeshError.fail (MeshError.Degenerate, code,
        label ^ " must be finite and > 0")
    else ()

  fun checkNonNegReal (code, label, x : real) =
    if not (Real.isFinite x) orelse x < 0.0 then
      MeshError.fail (MeshError.Degenerate, code,
        label ^ " must be finite and >= 0")
    else ()

  fun checkFiniteReal (code, label, x : real) =
    if not (Real.isFinite x) then
      MeshError.fail (MeshError.Degenerate, code,
        label ^ " must be finite")
    else ()

  fun ptFromArr (arr : RealArray.array, i : int) : Geom3d.point3 = {
    x = RealArray.sub (arr, 3 * i),
    y = RealArray.sub (arr, 3 * i + 1),
    z = RealArray.sub (arr, 3 * i + 2)
  }

  fun setPtInArr (arr : RealArray.array, i : int, p : Geom3d.point3) : unit = (
    RealArray.update (arr, 3 * i, #x p);
    RealArray.update (arr, 3 * i + 1, #y p);
    RealArray.update (arr, 3 * i + 2, #z p)
  )

  fun ptFromVec (vec : RealVector.vector, i : int) : Geom3d.point3 = {
    x = RealVector.sub (vec, 3 * i),
    y = RealVector.sub (vec, 3 * i + 1),
    z = RealVector.sub (vec, 3 * i + 2)
  }

  (* Scale-invariant triangle unit-edge cross product: normSq = sin^2(theta) in [0, 1]
     across all scales without overflow or underflow. *)
  fun triUnitCross (a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3) : Geom3d.vec3 * real =
    let
      val u1 = Geom3d.normalize3 (Geom3d.diff3 (b, a))
      val u2 = Geom3d.normalize3 (Geom3d.diff3 (c, a))
      val cr = Geom3d.cross3 (u1, u2)
    in
      (cr, Geom3d.normSq3 cr)
    end

  (* Overflow-safe exponential growth guard for subdivision levels against `MeshLimits.default`. *)
  fun checkMulGrowth (code : string, what : string, initCount : int, factor : int, levels : int, cap : int) : unit =
    if initCount <= 0 orelse levels <= 0 then ()
    else
      let
        val capInf = IntInf.fromInt cap
        val facInf = IntInf.fromInt factor
        fun step (k, cur) =
          if cur > capInf then
            MeshError.fail (MeshError.LimitExceeded, code,
              what ^ " after subdivision exceeds MeshLimits.default (" ^ Int.toString cap ^ ")")
          else if k >= levels then ()
          else step (k + 1, IntInf.* (cur, facInf))
      in
        step (0, IntInf.fromInt initCount)
      end

  fun maybeRecomputeNormals (origMesh : Mesh.t, newMesh : Mesh.t) : Mesh.t =
    case Mesh.normals origMesh of
      NONE => newMesh
    | SOME _ =>
        if Mesh.isEmpty newMesh then newMesh
        else Mesh.computeVertexNormals Mesh.AngleWeighted newMesh

  (* ======================================================================== *)
  (* 1. Garland-Heckbert QEM Simplification (`decimate`)                       *)
  (* ======================================================================== *)

  (* Solves symmetric 3x3 system `A x = b` via Gaussian elimination with partial pivoting. *)
  fun solveSym3 (a00, a01, a02, a11, a12, a22, b0, b1, b2)
      : (real * real * real) option =
    let
      val maxDiag = Real.max (Real.abs a00, Real.max (Real.abs a11, Real.abs a22))
    in
      if maxDiag <= 1.0e~24 then NONE
      else
        let
          val m = Array.fromList [
            a00, a01, a02, b0,
            a01, a11, a12, b1,
            a02, a12, a22, b2
          ]
          fun get (r, c) = Array.sub (m, 4 * r + c)
          fun set (r, c, v) = Array.update (m, 4 * r + c, v)
          fun swapRows (r1, r2) =
            if r1 = r2 then ()
            else
              let
                fun sw c =
                  if c >= 4 then ()
                  else
                    let val tmp = get (r1, c)
                    in set (r1, c, get (r2, c)); set (r2, c, tmp); sw (c + 1) end
              in
                sw 0
              end
          val eps = 1.0e~12 * maxDiag
          fun elim k =
            if k >= 3 then true
            else
              let
                fun findPiv (r, bestR, bestV) =
                  if r >= 3 then (bestR, bestV)
                  else
                    let val av = Real.abs (get (r, k))
                    in
                      if av > bestV then findPiv (r + 1, r, av)
                      else findPiv (r + 1, bestR, bestV)
                    end
                val (pivR, pivV) = findPiv (k, k, 0.0)
              in
                if pivV <= eps orelse not (Real.isFinite pivV) then false
                else
                  (swapRows (k, pivR);
                   let
                     val diag = get (k, k)
                     fun doRow r =
                       if r >= 3 then ()
                       else
                         let
                           val fac = get (r, k) / diag
                           fun doCol c =
                             if c >= 4 then ()
                             else (set (r, c, get (r, c) - fac * get (k, c)); doCol (c + 1))
                         in
                           doCol (k + 1);
                           set (r, k, 0.0);
                           doRow (r + 1)
                         end
                   in
                     doRow (k + 1);
                     elim (k + 1)
                   end)
              end
        in
          if not (elim 0) then NONE
          else
            let
              val x2 = get (2, 3) / get (2, 2)
              val x1 = (get (1, 3) - get (1, 2) * x2) / get (1, 1)
              val x0 = (get (0, 3) - get (0, 1) * x1 - get (0, 2) * x2) / get (0, 0)
            in
              if Real.isFinite x0 andalso Real.isFinite x1 andalso Real.isFinite x2 then
                SOME (x0, x1, x2)
              else NONE
            end
        end
    end

  fun decimate (opts : decimate_options) (m : Mesh.t) : decimate_result =
    let
      val () = Mesh.validate m
      val () = checkNonNegReal ("REMESH_BAD_BOUNDARY_WEIGHT", "boundaryWeight", #boundaryWeight opts)
      val () = checkNonNegReal ("REMESH_BAD_ATTR_WEIGHT", "attributeWeight", #attributeWeight opts)
      val () =
        case #targetTriangles opts of
          NONE => ()
        | SOME t => checkNonNegInt ("REMESH_NEG_TARGET", "targetTriangles", t)
      val () =
        case #maxError opts of
          NONE => ()
        | SOME e => checkNonNegReal ("REMESH_BAD_MAX_ERROR", "maxError", e)

      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val stopEarly =
        tCount = 0
        orelse (case #targetTriangles opts of SOME tgt => tCount <= tgt | NONE => false)
        orelse (not (isSome (#targetTriangles opts)) andalso not (isSome (#maxError opts)))
    in
      if stopEarly then
        {mesh = m, collapses = 0, maxCollapseError = 0.0}
      else
        let
          val raw = Mesh.toRaw m
          (* Center vertex coordinates around the bounding-box midpoint to eliminate
             catastrophic cancellation in QEM quadrics on far-from-origin meshes. *)
          val (centX, centY, centZ) =
            case Mesh.bounds m of
              Geom3d.EmptyBox3 => (0.0, 0.0, 0.0)
            | Geom3d.Box3 b =>
                (0.5 * (#minX b + #maxX b),
                 0.5 * (#minY b + #maxY b),
                 0.5 * (#minZ b + #maxZ b))
          val posArr = RealArray.tabulate (3 * vCount, fn i =>
            let
              val c = i mod 3
              val off = if c = 0 then centX else if c = 1 then centY else centZ
            in
              RealVector.sub (#positions raw, i) - off
            end)
          val normArrOpt =
            if #preserveAttributes opts then
              Option.map (fn rv => RealArray.tabulate (3 * vCount, fn i => RealVector.sub (rv, i))) (#normals raw)
            else NONE
          val uv0ArrOpt =
            if #preserveAttributes opts then
              Option.map (fn rv => RealArray.tabulate (2 * vCount, fn i => RealVector.sub (rv, i))) (#texcoords0 raw)
            else NONE
          val uv1ArrOpt =
            if #preserveAttributes opts then
              Option.map (fn rv => RealArray.tabulate (2 * vCount, fn i => RealVector.sub (rv, i))) (#texcoords1 raw)
            else NONE
          val colArrOpt =
            if #preserveAttributes opts then
              Option.map (fn rv => RealArray.tabulate (4 * vCount, fn i => RealVector.sub (rv, i))) (#colors raw)
            else NONE

          val useAttrQ = #preserveAttributes opts andalso #attributeWeight opts > 0.0
          val qNorm = useAttrQ andalso isSome normArrOpt
          val qUv0 = useAttrQ andalso isSome uv0ArrOpt
          val qCol = useAttrQ andalso isSome colArrOpt
          val dim =
            3 + (if qNorm then 3 else 0) + (if qUv0 then 2 else 0) + (if qCol then 4 else 0)
          val attrScale = if useAttrQ then Math.sqrt (#attributeWeight opts) else 0.0

          val vAlive = Array.array (vCount, true)
          val vVersion = Array.array (vCount, 0)
          val vTris = Array.array (vCount, [] : int list)
          val tAlive = Array.array (tCount, true)
          val tVerts = Array.tabulate (3 * tCount, fn i => Vector.sub (#indices raw, i))

          (* Build vertex->triangle adjacency and edge map *)
          val edgeMap : int list ref IntPairTable.table =
            IntPairTable.new (Int.max (16, 3 * tCount))
          val edgeKeys = DynArray.new (Int.max (16, 3 * tCount), (0, 0))
          fun addEdgeTri (a, b, f) =
            if a = b then ()
            else
              let val key = orderedPair (a, b)
              in
                case IntPairTable.find (edgeMap, key) of
                  NONE =>
                    (IntPairTable.insert (edgeMap, key, ref [f]);
                     DynArray.push (edgeKeys, key))
                | SOME r => r := f :: !r
              end

          fun initTri f =
            if f >= tCount then ()
            else
              let
                val a = Array.sub (tVerts, 3 * f)
                val b = Array.sub (tVerts, 3 * f + 1)
                val c = Array.sub (tVerts, 3 * f + 2)
              in
                Array.update (vTris, a, f :: Array.sub (vTris, a));
                if b <> a then Array.update (vTris, b, f :: Array.sub (vTris, b)) else ();
                if c <> a andalso c <> b then Array.update (vTris, c, f :: Array.sub (vTris, c)) else ();
                addEdgeTri (a, b, f);
                addEdgeTri (b, c, f);
                addEdgeTri (c, a, f);
                initTri (f + 1)
              end
          val () = initTri 0

          (* Quadric storage:
             For dim = 3: 10 reals per vertex [q00, q01, q02, q03, q11, q12, q13, q22, q23, q33].
             For dim > 3: symSize + dim + 1 reals per vertex. *)
          val symSize = dim * (dim + 1) div 2
          val qStride = symSize + dim + 1
          val qArr = RealArray.array (vCount * qStride, 0.0)

          fun symIdx (i, j) =
            let val (r, c) = if i <= j then (i, j) else (j, i)
            in r * dim - (r * (r - 1)) div 2 + (c - r) end

          fun readVertexVec (v : int) : RealVector.vector =
            let
              val arr = RealArray.array (dim, 0.0)
              val () = (
                RealArray.update (arr, 0, RealArray.sub (posArr, 3 * v));
                RealArray.update (arr, 1, RealArray.sub (posArr, 3 * v + 1));
                RealArray.update (arr, 2, RealArray.sub (posArr, 3 * v + 2))
              )
              val off = ref 3
              val () =
                if qNorm then
                  let val na = valOf normArrOpt
                  in
                    RealArray.update (arr, !off, attrScale * RealArray.sub (na, 3 * v));
                    RealArray.update (arr, !off + 1, attrScale * RealArray.sub (na, 3 * v + 1));
                    RealArray.update (arr, !off + 2, attrScale * RealArray.sub (na, 3 * v + 2));
                    off := !off + 3
                  end
                else ()
              val () =
                if qUv0 then
                  let val ua = valOf uv0ArrOpt
                  in
                    RealArray.update (arr, !off, attrScale * RealArray.sub (ua, 2 * v));
                    RealArray.update (arr, !off + 1, attrScale * RealArray.sub (ua, 2 * v + 1));
                    off := !off + 2
                  end
                else ()
              val () =
                if qCol then
                  let val ca = valOf colArrOpt
                  in
                    RealArray.update (arr, !off, attrScale * RealArray.sub (ca, 4 * v));
                    RealArray.update (arr, !off + 1, attrScale * RealArray.sub (ca, 4 * v + 1));
                    RealArray.update (arr, !off + 2, attrScale * RealArray.sub (ca, 4 * v + 2));
                    RealArray.update (arr, !off + 3, attrScale * RealArray.sub (ca, 4 * v + 3));
                    off := !off + 4
                  end
                else ()
            in
              RealArray.vector arr
            end

          fun writeVertexVec (u : int, target : RealVector.vector) : unit =
            let
              val newP = {
                x = RealVector.sub (target, 0),
                y = RealVector.sub (target, 1),
                z = RealVector.sub (target, 2)
              }
              val () = setPtInArr (posArr, u, newP)
              val invS = if attrScale > 0.0 then 1.0 / attrScale else 0.0
              val off = ref 3
              val () =
                if qNorm then
                  let
                    val na = valOf normArrOpt
                    val nx = RealVector.sub (target, !off) * invS
                    val ny = RealVector.sub (target, !off + 1) * invS
                    val nz = RealVector.sub (target, !off + 2) * invS
                    val nv = Geom3d.normalize3 {dx = nx, dy = ny, dz = nz}
                  in
                    RealArray.update (na, 3 * u, #dx nv);
                    RealArray.update (na, 3 * u + 1, #dy nv);
                    RealArray.update (na, 3 * u + 2, #dz nv);
                    off := !off + 3
                  end
                else ()
              val () =
                if qUv0 then
                  let val ua = valOf uv0ArrOpt
                  in
                    RealArray.update (ua, 2 * u, RealVector.sub (target, !off) * invS);
                    RealArray.update (ua, 2 * u + 1, RealVector.sub (target, !off + 1) * invS);
                    off := !off + 2
                  end
                else ()
              val () =
                if qCol then
                  let val ca = valOf colArrOpt
                  in
                    RealArray.update (ca, 4 * u, clampReal (0.0, 1.0, RealVector.sub (target, !off) * invS));
                    RealArray.update (ca, 4 * u + 1, clampReal (0.0, 1.0, RealVector.sub (target, !off + 1) * invS));
                    RealArray.update (ca, 4 * u + 2, clampReal (0.0, 1.0, RealVector.sub (target, !off + 2) * invS));
                    RealArray.update (ca, 4 * u + 3, clampReal (0.0, 1.0, RealVector.sub (target, !off + 3) * invS));
                    off := !off + 4
                  end
                else ()
            in
              ()
            end

          fun addPlaneQuadric3 (v : int, w : real, nx : real, ny : real, nz : real, d : real) : unit =
            let val base = v * 10
            in
              RealArray.update (qArr, base + 0, RealArray.sub (qArr, base + 0) + w * nx * nx);
              RealArray.update (qArr, base + 1, RealArray.sub (qArr, base + 1) + w * nx * ny);
              RealArray.update (qArr, base + 2, RealArray.sub (qArr, base + 2) + w * nx * nz);
              RealArray.update (qArr, base + 3, RealArray.sub (qArr, base + 3) + w * nx * d);
              RealArray.update (qArr, base + 4, RealArray.sub (qArr, base + 4) + w * ny * ny);
              RealArray.update (qArr, base + 5, RealArray.sub (qArr, base + 5) + w * ny * nz);
              RealArray.update (qArr, base + 6, RealArray.sub (qArr, base + 6) + w * ny * d);
              RealArray.update (qArr, base + 7, RealArray.sub (qArr, base + 7) + w * nz * nz);
              RealArray.update (qArr, base + 8, RealArray.sub (qArr, base + 8) + w * nz * d);
              RealArray.update (qArr, base + 9, RealArray.sub (qArr, base + 9) + w * d * d)
            end

          fun addPlaneQuadricGen (v : int, w : real, nx : real, ny : real, nz : real, d : real) : unit =
            let
              val base = v * qStride
              val n = [nx, ny, nz]
              fun addSym (i, j, vAdd) =
                let val idx = base + symIdx (i, j)
                in RealArray.update (qArr, idx, RealArray.sub (qArr, idx) + vAdd) end
              fun addB (i, vAdd) =
                let val idx = base + symSize + i
                in RealArray.update (qArr, idx, RealArray.sub (qArr, idx) + vAdd) end
            in
              List.app (fn (i, ni) =>
                (List.app (fn (j, nj) =>
                   if i <= j then addSym (i, j, w * ni * nj) else ())
                   [(0, nx), (1, ny), (2, nz)];
                 addB (i, w * ni * d)))
                [(0, nx), (1, ny), (2, nz)];
              RealArray.update (qArr, base + symSize + dim,
                RealArray.sub (qArr, base + symSize + dim) + w * d * d)
            end

          fun addTriQuadric (f : int) : unit =
            let
              val i0 = Array.sub (tVerts, 3 * f)
              val i1 = Array.sub (tVerts, 3 * f + 1)
              val i2 = Array.sub (tVerts, 3 * f + 2)
            in
              if i0 = i1 orelse i1 = i2 orelse i2 = i0 then ()
              else if dim = 3 then
                let
                  val p0 = ptFromArr (posArr, i0)
                  val p1 = ptFromArr (posArr, i1)
                  val p2 = ptFromArr (posArr, i2)
                  val (cr, sinSq) = triUnitCross (p0, p1, p2)
                in
                  if sinSq <= 1.0e~24 then ()
                  else
                    let
                      val nUnit = Geom3d.normalize3 cr
                      val nx = #dx nUnit
                      val ny = #dy nUnit
                      val nz = #dz nUnit
                      val d = ~(nx * #x p0 + ny * #y p0 + nz * #z p0)
                    in
                      addPlaneQuadric3 (i0, 1.0, nx, ny, nz, d);
                      addPlaneQuadric3 (i1, 1.0, nx, ny, nz, d);
                      addPlaneQuadric3 (i2, 1.0, nx, ny, nz, d)
                    end
                end
              else
                let
                  val p = readVertexVec i0
                  val q = readVertexVec i1
                  val r = readVertexVec i2
                  val d1 = Array.tabulate (dim, fn k => RealVector.sub (q, k) - RealVector.sub (p, k))
                  fun normSqArr a =
                    let
                      fun loop (k, s) =
                        if k >= dim then s else loop (k + 1, s + Array.sub (a, k) * Array.sub (a, k))
                    in loop (0, 0.0) end
                  val n1Sq = normSqArr d1
                in
                  if n1Sq <= 0.0 then ()
                  else
                    let
                      val inv1 = 1.0 / Math.sqrt n1Sq
                      val e1 = Array.tabulate (dim, fn k => Array.sub (d1, k) * inv1)
                      val d2 = Array.tabulate (dim, fn k => RealVector.sub (r, k) - RealVector.sub (p, k))
                      val origN2Sq = normSqArr d2
                      val proj =
                        let
                          fun loop (k, s) =
                            if k >= dim then s else loop (k + 1, s + Array.sub (d2, k) * Array.sub (e1, k))
                        in loop (0, 0.0) end
                      val () =
                        let
                          fun loop k =
                            if k >= dim then ()
                            else (Array.update (d2, k, Array.sub (d2, k) - proj * Array.sub (e1, k));
                                  loop (k + 1))
                        in loop 0 end
                      val n2Sq = normSqArr d2
                    in
                      if origN2Sq <= 0.0 orelse n2Sq <= 1.0e~24 * origN2Sq then ()
                      else
                        let
                          val inv2 = 1.0 / Math.sqrt n2Sq
                          val e2 = Array.tabulate (dim, fn k => Array.sub (d2, k) * inv2)
                          fun dotP e =
                            let
                              fun loop (k, s) =
                                if k >= dim then s else loop (k + 1, s + RealVector.sub (p, k) * Array.sub (e, k))
                            in loop (0, 0.0) end
                          val pe1 = dotP e1
                          val pe2 = dotP e2
                          val pp =
                            let
                              fun loop (k, s) =
                                if k >= dim then s else loop (k + 1, s + RealVector.sub (p, k) * RealVector.sub (p, k))
                            in loop (0, 0.0) end
                          val cVal = pp - pe1 * pe1 - pe2 * pe2
                          fun addToVert v =
                            let
                              val base = v * qStride
                              fun loopI i =
                                if i >= dim then ()
                                else
                                  let
                                    val e1i = Array.sub (e1, i)
                                    val e2i = Array.sub (e2, i)
                                    fun loopJ j =
                                      if j >= dim then ()
                                      else
                                        let
                                          val aij = (if i = j then 1.0 else 0.0)
                                                    - e1i * Array.sub (e1, j)
                                                    - e2i * Array.sub (e2, j)
                                          val idx = base + symIdx (i, j)
                                        in
                                          RealArray.update (qArr, idx, RealArray.sub (qArr, idx) + aij);
                                          loopJ (j + 1)
                                        end
                                    val bi = pe1 * e1i + pe2 * e2i - RealVector.sub (p, i)
                                    val bIdx = base + symSize + i
                                  in
                                    loopJ i;
                                    RealArray.update (qArr, bIdx, RealArray.sub (qArr, bIdx) + bi);
                                    loopI (i + 1)
                                  end
                            in
                              loopI 0;
                              RealArray.update (qArr, base + symSize + dim,
                                RealArray.sub (qArr, base + symSize + dim) + cVal)
                            end
                        in
                          addToVert i0;
                          addToVert i1;
                          addToVert i2
                        end
                    end
                end
            end

          val () =
            let fun loop f = if f >= tCount then () else (addTriQuadric f; loop (f + 1))
            in loop 0 end

          (* Boundary constraint planes *)
          val numInitialEdges = DynArray.length edgeKeys
          val () =
            if #preserveBoundary opts andalso #boundaryWeight opts > 0.0 then
              let
                val bw = #boundaryWeight opts
                fun addBnd k =
                  if k >= numInitialEdges then ()
                  else
                    let
                      val (u, v) = DynArray.sub (edgeKeys, k)
                      val tris = !(IntPairTable.lookup (edgeMap, (u, v)))
                    in
                      (case tris of
                         [f] =>
                           let
                             val a = Array.sub (tVerts, 3 * f)
                             val b = Array.sub (tVerts, 3 * f + 1)
                             val c = Array.sub (tVerts, 3 * f + 2)
                             val pa = ptFromArr (posArr, a)
                             val pb = ptFromArr (posArr, b)
                             val pc = ptFromArr (posArr, c)
                             val fnrm = Geom3d.normalize3 (Geom3d.triangleNormal3 (pa, pb, pc))
                           in
                             if Real.== (Geom3d.normSq3 fnrm, 0.0) then ()
                             else
                               let
                                 val pu = ptFromArr (posArr, u)
                                 val pv = ptFromArr (posArr, v)
                                 val nb = Geom3d.normalize3 (Geom3d.cross3 (Geom3d.diff3 (pv, pu), fnrm))
                               in
                                 if Real.== (Geom3d.normSq3 nb, 0.0) then ()
                                 else
                                   let
                                     val db = ~(#dx nb * #x pu + #dy nb * #y pu + #dz nb * #z pu)
                                   in
                                     if dim = 3 then
                                       (addPlaneQuadric3 (u, bw, #dx nb, #dy nb, #dz nb, db);
                                        addPlaneQuadric3 (v, bw, #dx nb, #dy nb, #dz nb, db))
                                     else
                                       (addPlaneQuadricGen (u, bw, #dx nb, #dy nb, #dz nb, db);
                                        addPlaneQuadricGen (v, bw, #dx nb, #dy nb, #dz nb, db))
                                   end
                               end
                           end
                       | _ => ());
                      addBnd (k + 1)
                    end
              in
                addBnd 0
              end
            else ()

          fun addQuadrics (u : int, v : int) : unit =
            let
              val bu = u * qStride
              val bv = v * qStride
              fun loop k =
                if k >= qStride then ()
                else
                  (RealArray.update (qArr, bu + k, RealArray.sub (qArr, bu + k) + RealArray.sub (qArr, bv + k));
                   loop (k + 1))
            in
              loop 0
            end

          (* Evaluates quadric Q_u + Q_v at vector `x` *)
          fun evalSumQuadric (u : int, v : int, x : RealVector.vector) : real =
            let
              val bu = u * qStride
              val bv = v * qStride
              fun qAt k = RealArray.sub (qArr, bu + k) + RealArray.sub (qArr, bv + k)
            in
              if dim = 3 then
                let
                  val x0 = RealVector.sub (x, 0)
                  val x1 = RealVector.sub (x, 1)
                  val x2 = RealVector.sub (x, 2)
                  val e =
                    qAt 0 * x0 * x0 + 2.0 * qAt 1 * x0 * x1 + 2.0 * qAt 2 * x0 * x2 + 2.0 * qAt 3 * x0
                    + qAt 4 * x1 * x1 + 2.0 * qAt 5 * x1 * x2 + 2.0 * qAt 6 * x1
                    + qAt 7 * x2 * x2 + 2.0 * qAt 8 * x2
                    + qAt 9
                in
                  Real.max (0.0, e)
                end
              else
                let
                  fun sumI (i, acc) =
                    if i >= dim then acc
                    else
                      let
                        val xi = RealVector.sub (x, i)
                        val diag = qAt (symIdx (i, i)) * xi * xi
                        val lin = 2.0 * qAt (symSize + i) * xi
                        fun sumJ (j, accJ) =
                          if j >= dim then accJ
                          else sumJ (j + 1, accJ + 2.0 * qAt (symIdx (i, j)) * xi * RealVector.sub (x, j))
                      in
                        sumI (i + 1, acc + diag + lin + sumJ (i + 1, 0.0))
                      end
                  val e = sumI (0, qAt (symSize + dim))
                in
                  Real.max (0.0, e)
                end
            end

          (* Solves optimal target for Q_u + Q_v *)
          fun solveSumQuadric (u : int, v : int) : RealVector.vector option =
            let
              val bu = u * qStride
              val bv = v * qStride
              fun qAt k = RealArray.sub (qArr, bu + k) + RealArray.sub (qArr, bv + k)
            in
              if dim = 3 then
                case solveSym3 (qAt 0, qAt 1, qAt 2, qAt 4, qAt 5, qAt 7,
                                ~(qAt 3), ~(qAt 6), ~(qAt 8)) of
                  NONE => NONE
                | SOME (x0, x1, x2) => SOME (RealVector.fromList [x0, x1, x2])
              else
                let
                  val mat = Tensor.tabulate TensorDtype.f64 ([dim, dim], fn [i, j] => qAt (symIdx (i, j)) | _ => 0.0)
                  val rhs = Tensor.fromList TensorDtype.f64 ([dim], List.tabulate (dim, fn i => ~(qAt (symSize + i))))
                  val sol = SOME (Tensor.toVector (Lapack.solve (mat, rhs)))
                            handle TensorError.TensorError _ => NONE
                in
                  case sol of
                    NONE => NONE
                  | SOME vec =>
                      let
                        fun allFinite i =
                          if i >= dim then true
                          else Real.isFinite (Vector.sub (vec, i)) andalso allFinite (i + 1)
                      in
                        if allFinite 0 then SOME (RealVector.tabulate (dim, fn i => Vector.sub (vec, i)))
                        else NONE
                      end
                end
            end

          (* Topology adjacency queries on alive triangles *)
          fun filterAliveTris (w : int) : int list =
            let
              val kept = List.filter (fn f => Array.sub (tAlive, f)) (Array.sub (vTris, w))
              val () = Array.update (vTris, w, kept)
            in
              kept
            end

          (* Returns (uniqueNeighborsWithEdgeCount, incidentTris, isBoundaryVertex) *)
          fun vertexRingInfo (w : int) : (int * int) list * int list * bool =
            let
              val tris = filterAliveTris w
              fun addNb (nb, counts) =
                if nb = w then counts
                else
                  let
                    fun upd [] = [(nb, 1)]
                      | upd ((x, c) :: rest) =
                          if x = nb then (x, c + 1) :: rest
                          else (x, c) :: upd rest
                  in
                    upd counts
                  end
              val counts =
                List.foldl (fn (f, acc) =>
                  let
                    val a = Array.sub (tVerts, 3 * f)
                    val b = Array.sub (tVerts, 3 * f + 1)
                    val c = Array.sub (tVerts, 3 * f + 2)
                    val acc1 = addNb (a, acc)
                    val acc2 = addNb (b, acc1)
                  in
                    addNb (c, acc2)
                  end) [] tris
              val isBnd = List.exists (fn (_, c) => c = 1) counts
            in
              (counts, tris, isBnd)
            end

          fun hasTriangle3 (a : int, b : int, c : int) : bool =
            let
              val tris = filterAliveTris a
            in
              List.exists (fn f =>
                let
                  val x0 = Array.sub (tVerts, 3 * f)
                  val x1 = Array.sub (tVerts, 3 * f + 1)
                  val x2 = Array.sub (tVerts, 3 * f + 2)
                  fun has x = (x = x0 orelse x = x1 orelse x = x2)
                in
                  has b andalso has c
                end) tris
            end

          fun canCollapse (u : int, v : int) : bool =
            if not (Array.sub (vAlive, u)) orelse not (Array.sub (vAlive, v)) orelse u = v then false
            else
              let
                val (nU, trisU, isBndU) = vertexRingInfo u
                val (nV, trisV, isBndV) = vertexRingInfo v
                val incUV =
                  List.filter (fn f =>
                    let
                      val x0 = Array.sub (tVerts, 3 * f)
                      val x1 = Array.sub (tVerts, 3 * f + 1)
                      val x2 = Array.sub (tVerts, 3 * f + 2)
                    in
                      (x0 = v orelse x1 = v orelse x2 = v)
                    end) trisU
                val nInc = List.length incUV
              in
                if nInc = 0 orelse nInc > 2 then false
                else if List.null trisV then false
                else
                  let
                    val common =
                      List.mapPartial (fn (x, _) =>
                        if List.exists (fn (y, _) => x = y) nV then SOME x else NONE) nU
                    fun thirdVert f =
                      let
                        val x0 = Array.sub (tVerts, 3 * f)
                        val x1 = Array.sub (tVerts, 3 * f + 1)
                        val x2 = Array.sub (tVerts, 3 * f + 2)
                      in
                        if x0 <> u andalso x0 <> v then x0
                        else if x1 <> u andalso x1 <> v then x1
                        else x2
                      end
                    fun edgeCount (counts, nb) =
                      case List.find (fn (x, _) => x = nb) counts of
                        SOME (_, c) => c
                      | NONE => 0
                  in
                    if nInc = 2 then
                      case incUV of
                        [f0, f1] =>
                          let
                            val w0 = thirdVert f0
                            val w1 = thirdVert f1
                          in
                            w0 <> w1
                            andalso not (isBndU andalso isBndV)
                            andalso List.length common = 2
                            andalso not (hasTriangle3 (u, w0, w1) andalso hasTriangle3 (v, w0, w1))
                          end
                      | _ => false
                    else
                      case incUV of
                        [f0] =>
                          let val w0 = thirdVert f0
                          in
                            List.length common = 1
                            andalso not (edgeCount (nU, w0) = 1 andalso edgeCount (nV, w0) = 1)
                          end
                      | _ => false
                  end
              end

          fun foldoverOk (u : int, v : int, newPos : Geom3d.point3) : bool =
            if not (#checkFoldover opts) then true
            else
              let
                fun checkVertexTris (w : int, other : int) =
                  List.all (fn f =>
                    if not (Array.sub (tAlive, f)) then true
                    else
                      let
                        val a = Array.sub (tVerts, 3 * f)
                        val b = Array.sub (tVerts, 3 * f + 1)
                        val c = Array.sub (tVerts, 3 * f + 2)
                      in
                        if a = other orelse b = other orelse c = other then true
                        else
                          let
                            val pa = ptFromArr (posArr, a)
                            val pb = ptFromArr (posArr, b)
                            val pc = ptFromArr (posArr, c)
                            val (nOld, oldSinSq) = triUnitCross (pa, pb, pc)
                            val pa' = if a = w then newPos else pa
                            val pb' = if b = w then newPos else pb
                            val pc' = if c = w then newPos else pc
                            val (nNew, newSinSq) = triUnitCross (pa', pb', pc')
                          in
                            if oldSinSq <= 1.0e~24 then true
                            else newSinSq > 1.0e~24 andalso Geom3d.dot3 (nOld, nNew) > 0.0
                          end
                      end) (Array.sub (vTris, w))
              in
                checkVertexTris (u, v) andalso checkVertexTris (v, u)
              end

          fun evalEdgeCandidate (u : int, v : int) : (real * RealVector.vector) option =
            if not (canCollapse (u, v)) then NONE
            else
              let
                val pu = ptFromArr (posArr, u)
                val pv = ptFromArr (posArr, v)
                val edgeLen = Geom3d.dist3 (pu, pv)
                val midP = Geom3d.lerp3 (pu, pv, 0.5)
                val vu = readVertexVec u
                val vv = readVertexVec v
                val vMid = RealVector.tabulate (dim, fn k =>
                  0.5 * (RealVector.sub (vu, k) + RealVector.sub (vv, k)))
                val fallbacks =
                  ListSort.sort (fn ((e1, _), (e2, _)) => Real.compare (e1, e2)) [
                    (evalSumQuadric (u, v, vMid), vMid),
                    (evalSumQuadric (u, v, vu), vu),
                    (evalSumQuadric (u, v, vv), vv)
                  ]
                val candidates =
                  case solveSumQuadric (u, v) of
                    NONE => fallbacks
                  | SOME xStar =>
                      let
                        val xp = {
                          x = RealVector.sub (xStar, 0),
                          y = RealVector.sub (xStar, 1),
                          z = RealVector.sub (xStar, 2)
                        }
                        val jumpDist = Geom3d.dist3 (xp, midP)
                      in
                        if edgeLen > 0.0 andalso jumpDist <= 2.5 * edgeLen then
                          ListSort.sort (fn ((e1, _), (e2, _)) => Real.compare (e1, e2))
                            ((evalSumQuadric (u, v, xStar), xStar) :: fallbacks)
                        else fallbacks
                      end
                fun pickFirst [] = NONE
                  | pickFirst ((err, vec) :: rest) =
                      let
                        val xp = {
                          x = RealVector.sub (vec, 0),
                          y = RealVector.sub (vec, 1),
                          z = RealVector.sub (vec, 2)
                        }
                      in
                        if foldoverOk (u, v, xp) then SOME (err, vec)
                        else pickFirst rest
                      end
              in
                pickFirst candidates
              end

          type heap_item = {
            err : real,
            u : int,
            v : int,
            verU : int,
            verV : int,
            target : RealVector.vector
          }

          fun cmpItem (a : heap_item, b : heap_item) : order =
            case Real.compare (#err a, #err b) of
              EQUAL =>
                (case Int.compare (#u a, #u b) of
                   EQUAL => Int.compare (#v a, #v b)
                 | ord => ord)
            | ord => ord

          val pq : heap_item PriorityQueue.t = PriorityQueue.new cmpItem

          fun pushEdge (a : int, b : int) : unit =
            let val (u, v) = orderedPair (a, b)
            in
              case evalEdgeCandidate (u, v) of
                NONE => ()
              | SOME (err, target) =>
                  PriorityQueue.push (pq, {
                    err = err,
                    u = u,
                    v = v,
                    verU = Array.sub (vVersion, u),
                    verV = Array.sub (vVersion, v),
                    target = target
                  })
            end

          val () =
            let
              fun loop i =
                if i >= numInitialEdges then ()
                else (pushEdge (DynArray.sub (edgeKeys, i)); loop (i + 1))
            in
              loop 0
            end

          fun performCollapse (u : int, v : int, target : RealVector.vector) : int =
            let
              val pu = ptFromArr (posArr, u)
              val pv = ptFromArr (posArr, v)
              val newP = {
                x = RealVector.sub (target, 0),
                y = RealVector.sub (target, 1),
                z = RealVector.sub (target, 2)
              }
              (* Blend UV1 before v is retired *)
              val () =
                case uv1ArrOpt of
                  NONE => ()
                | SOME u1a =>
                    let
                      val d = Geom3d.diff3 (pv, pu)
                      val d2 = Geom3d.normSq3 d
                      val t =
                        if d2 <= 0.0 then 0.5
                        else clampReal (0.0, 1.0, Geom3d.dot3 (Geom3d.diff3 (newP, pu), d) / d2)
                      val a0 = RealArray.sub (u1a, 2 * u)
                      val a1 = RealArray.sub (u1a, 2 * u + 1)
                      val b0 = RealArray.sub (u1a, 2 * v)
                      val b1 = RealArray.sub (u1a, 2 * v + 1)
                    in
                      RealArray.update (u1a, 2 * u, a0 + t * (b0 - a0));
                      RealArray.update (u1a, 2 * u + 1, a1 + t * (b1 - a1))
                    end
              val () = writeVertexVec (u, target)
              val () = addQuadrics (u, v)

              val trisV = filterAliveTris v
              val deletedTris = ref 0
              val survivedV = ref ([] : int list)
              val () =
                List.app (fn f =>
                  let
                    val a = Array.sub (tVerts, 3 * f)
                    val b = Array.sub (tVerts, 3 * f + 1)
                    val c = Array.sub (tVerts, 3 * f + 2)
                  in
                    if a = u orelse b = u orelse c = u then
                      (Array.update (tAlive, f, false);
                       deletedTris := !deletedTris + 1)
                    else
                      (if a = v then Array.update (tVerts, 3 * f, u) else ();
                       if b = v then Array.update (tVerts, 3 * f + 1, u) else ();
                       if c = v then Array.update (tVerts, 3 * f + 2, u) else ();
                       survivedV := f :: !survivedV)
                  end) trisV
              val keptU = filterAliveTris u
              val () = Array.update (vTris, u, !survivedV @ keptU)
              val () = Array.update (vTris, v, [])
              val () = Array.update (vAlive, v, false)
              val () = Array.update (vVersion, u, Array.sub (vVersion, u) + 1)
              val () = Array.update (vVersion, v, Array.sub (vVersion, v) + 1)

              (* Re-evaluate all incident edges of u *)
              val (nbsU, _, _) = vertexRingInfo u
              val () = List.app (fn (w, _) => pushEdge (u, w)) nbsU
            in
              !deletedTris
            end

          fun loopCollapse (liveTris, collapses, maxErr) =
            let
              val hitTarget =
                case #targetTriangles opts of
                  NONE => false
                | SOME tgt => liveTris <= tgt
            in
              if hitTarget then (collapses, maxErr)
              else
                case PriorityQueue.pop pq of
                  NONE => (collapses, maxErr)
                | SOME item =>
                    let
                      val u = #u item
                      val v = #v item
                    in
                      if not (Array.sub (vAlive, u))
                         orelse not (Array.sub (vAlive, v))
                         orelse #verU item <> Array.sub (vVersion, u)
                         orelse #verV item <> Array.sub (vVersion, v)
                      then loopCollapse (liveTris, collapses, maxErr)
                      else
                        let
                          val exceedErr =
                            case #maxError opts of
                              NONE => false
                            | SOME maxE => #err item > maxE
                        in
                          if exceedErr then (collapses, maxErr)
                          else if not (canCollapse (u, v)) then
                            loopCollapse (liveTris, collapses, maxErr)
                          else
                            let
                              val xp = {
                                x = RealVector.sub (#target item, 0),
                                y = RealVector.sub (#target item, 1),
                                z = RealVector.sub (#target item, 2)
                              }
                            in
                              if not (foldoverOk (u, v, xp)) then
                                loopCollapse (liveTris, collapses, maxErr)
                              else
                                let
                                  val del = performCollapse (u, v, #target item)
                                in
                                  loopCollapse (
                                    liveTris - del,
                                    collapses + 1,
                                    Real.max (maxErr, #err item)
                                  )
                                end
                            end
                        end
                    end
            end

          val (numCollapses, maxCollapseErr) = loopCollapse (tCount, 0, 0.0)

          (* Compact surviving vertices and triangles *)
          val vMap = Array.array (vCount, ~1)
          val newVCount = ref 0
          val () =
            let
              fun markF f =
                if f >= tCount then ()
                else
                  (if Array.sub (tAlive, f) then
                     let
                       val a = Array.sub (tVerts, 3 * f)
                       val b = Array.sub (tVerts, 3 * f + 1)
                       val c = Array.sub (tVerts, 3 * f + 2)
                     in
                       if Array.sub (vMap, a) < 0 then
                         (Array.update (vMap, a, !newVCount); newVCount := !newVCount + 1)
                       else ();
                       if Array.sub (vMap, b) < 0 then
                         (Array.update (vMap, b, !newVCount); newVCount := !newVCount + 1)
                       else ();
                       if Array.sub (vMap, c) < 0 then
                         (Array.update (vMap, c, !newVCount); newVCount := !newVCount + 1)
                       else ()
                     end
                   else ();
                   markF (f + 1))
            in
              markF 0
            end
          val outV = !newVCount
          val oldOfNew = Array.array (outV, 0)
          val () =
            let
              fun fill v =
                if v >= vCount then ()
                else
                  let val nv = Array.sub (vMap, v)
                  in
                    if nv >= 0 then Array.update (oldOfNew, nv, v) else ();
                    fill (v + 1)
                  end
            in
              fill 0
            end

          fun gatherChannel (arrOpt : RealArray.array option, stride : int) : RealVector.vector option =
            Option.map (fn arr =>
              RealVector.tabulate (outV * stride, fn i =>
                let
                  val nv = i div stride
                  val c = i mod stride
                  val ov = Array.sub (oldOfNew, nv)
                in
                  RealArray.sub (arr, ov * stride + c)
                end)) arrOpt

          val outPositions =
            RealVector.tabulate (outV * 3, fn i =>
              let
                val nv = i div 3
                val c = i mod 3
                val ov = Array.sub (oldOfNew, nv)
                val off = if c = 0 then centX else if c = 1 then centY else centZ
              in
                RealArray.sub (posArr, ov * 3 + c) + off
              end)
          val outNorms = gatherChannel (normArrOpt, 3)
          val outUv0 = gatherChannel (uv0ArrOpt, 2)
          val outUv1 = gatherChannel (uv1ArrOpt, 2)
          val outCols = gatherChannel (colArrOpt, 4)

          val liveFaces =
            let
              fun loop (f, acc) =
                if f >= tCount then Vector.fromList (List.rev acc)
                else if Array.sub (tAlive, f) then loop (f + 1, f :: acc)
                else loop (f + 1, acc)
            in
              loop (0, [])
            end
          val outT = Vector.length liveFaces
          val outIndices =
            Vector.tabulate (3 * outT, fn k =>
              let
                val f = Vector.sub (liveFaces, k div 3)
                val ov = Array.sub (tVerts, 3 * f + (k mod 3))
              in
                Array.sub (vMap, ov)
              end)
          val outMatIds =
            Option.map (fn mids =>
              Vector.tabulate (outT, fn i => Vector.sub (mids, Vector.sub (liveFaces, i))))
              (#materialIds raw)
          val outMesh =
            Mesh.fromRaw {
              name = #name raw,
              positions = outPositions,
              indices = outIndices,
              normals = outNorms,
              tangents = NONE,
              texcoords0 = outUv0,
              texcoords1 = outUv1,
              colors = outCols,
              joints = NONE,
              weights = NONE,
              materialIds = outMatIds,
              morphTargets = Vector.fromList [],
              customVertexAttrs = [],
              customFaceAttrs = []
            }
        in
          {
            mesh = outMesh,
            collapses = numCollapses,
            maxCollapseError = maxCollapseErr
          }
        end
    end

  (* ======================================================================== *)
  (* 2. Subdivision Surfaces                                                  *)
  (* ======================================================================== *)

  (* 1-to-4 midpoint triangle split without vertex smoothing *)
  fun midpointStep (m : Mesh.t) : Mesh.t =
    let
      val raw = Mesh.toRaw m
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val () = MeshLimits.checkTriangles (MeshLimits.default, 4 * tCount)
      val maxVerts = #maxVertices MeshLimits.default
      val pos = #positions raw
      val idxs = #indices raw
      val edgeMap : int IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tCount))

      val posDyn = DynArray.new (Int.max (64, 9 * vCount), 0.0)
      val () =
        let fun cp i = if i >= 3 * vCount then () else (DynArray.push (posDyn, RealVector.sub (pos, i)); cp (i + 1))
        in cp 0 end
      val uv0Dyn = Option.map (fn rv =>
        let val d = DynArray.new (Int.max (64, 6 * vCount), 0.0)
            fun cp i = if i >= 2 * vCount then () else (DynArray.push (d, RealVector.sub (rv, i)); cp (i + 1))
        in cp 0; d end) (#texcoords0 raw)
      val uv1Dyn = Option.map (fn rv =>
        let val d = DynArray.new (Int.max (64, 6 * vCount), 0.0)
            fun cp i = if i >= 2 * vCount then () else (DynArray.push (d, RealVector.sub (rv, i)); cp (i + 1))
        in cp 0; d end) (#texcoords1 raw)
      val colDyn = Option.map (fn rv =>
        let val d = DynArray.new (Int.max (64, 12 * vCount), 0.0)
            fun cp i = if i >= 4 * vCount then () else (DynArray.push (d, RealVector.sub (rv, i)); cp (i + 1))
        in cp 0; d end) (#colors raw)
      val normDyn = Option.map (fn rv =>
        let val d = DynArray.new (Int.max (64, 9 * vCount), 0.0)
            fun cp i = if i >= 3 * vCount then () else (DynArray.push (d, RealVector.sub (rv, i)); cp (i + 1))
        in cp 0; d end) (#normals raw)

      val nextV = ref vCount
      fun getMidpoint (a : int, b : int) : int =
        let val key = orderedPair (a, b)
        in
          case IntPairTable.find (edgeMap, key) of
            SOME v => v
          | NONE =>
              let
                val v = !nextV
                val () =
                  if v >= maxVerts then
                    MeshError.fail (MeshError.LimitExceeded, "REMESH_SUBDIV_LIMIT",
                      "midpoint subdivision vertex count exceeds MeshLimits.default ("
                      ^ Int.toString maxVerts ^ ")")
                  else ()
                val () = nextV := v + 1
                val () = IntPairTable.insert (edgeMap, key, v)
                fun pushAvg (d, stride) =
                  let
                    fun loop k =
                      if k >= stride then ()
                      else
                        (DynArray.push (d, 0.5 * (DynArray.sub (d, a * stride + k) + DynArray.sub (d, b * stride + k)));
                         loop (k + 1))
                  in
                    loop 0
                  end
              in
                pushAvg (posDyn, 3);
                (case uv0Dyn of SOME d => pushAvg (d, 2) | NONE => ());
                (case uv1Dyn of SOME d => pushAvg (d, 2) | NONE => ());
                (case colDyn of SOME d => pushAvg (d, 4) | NONE => ());
                (case normDyn of
                   SOME d =>
                     let
                       val nx = 0.5 * (DynArray.sub (d, 3 * a) + DynArray.sub (d, 3 * b))
                       val ny = 0.5 * (DynArray.sub (d, 3 * a + 1) + DynArray.sub (d, 3 * b + 1))
                       val nz = 0.5 * (DynArray.sub (d, 3 * a + 2) + DynArray.sub (d, 3 * b + 2))
                       val nrm = Geom3d.normalize3 {dx = nx, dy = ny, dz = nz}
                     in
                       DynArray.push (d, #dx nrm);
                       DynArray.push (d, #dy nrm);
                       DynArray.push (d, #dz nrm)
                     end
                 | NONE => ());
                v
              end
        end

      val outIdx = Array.array (12 * tCount, 0)
      val outMatOpt = Option.map (fn _ => Array.array (4 * tCount, 0)) (#materialIds raw)
      fun splitF f =
        if f >= tCount then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
            val m01 = getMidpoint (i0, i1)
            val m12 = getMidpoint (i1, i2)
            val m20 = getMidpoint (i2, i0)
            val base = 12 * f
            fun setT (slot, a, b, c) = (
              Array.update (outIdx, base + 3 * slot, a);
              Array.update (outIdx, base + 3 * slot + 1, b);
              Array.update (outIdx, base + 3 * slot + 2, c)
            )
          in
            setT (0, i0, m01, m20);
            setT (1, m01, i1, m12);
            setT (2, m20, m12, i2);
            setT (3, m01, m12, m20);
            (case (outMatOpt, #materialIds raw) of
               (SOME dst, SOME src) =>
                 let val mid = Vector.sub (src, f)
                 in
                   Array.update (dst, 4 * f, mid);
                   Array.update (dst, 4 * f + 1, mid);
                   Array.update (dst, 4 * f + 2, mid);
                   Array.update (dst, 4 * f + 3, mid)
                 end
             | _ => ());
            splitF (f + 1)
          end
      val () = splitF 0
      fun toRV d = RealVector.tabulate (DynArray.length d, fn i => DynArray.sub (d, i))
    in
      Mesh.fromRaw {
        name = #name raw,
        positions = toRV posDyn,
        indices = Array.vector outIdx,
        normals = Option.map toRV normDyn,
        tangents = NONE,
        texcoords0 = Option.map toRV uv0Dyn,
        texcoords1 = Option.map toRV uv1Dyn,
        colors = Option.map toRV colDyn,
        joints = NONE,
        weights = NONE,
        materialIds = Option.map Array.vector outMatOpt,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [],
        customFaceAttrs = []
      }
    end

  fun subdivideMidpoint {levels : int} (m : Mesh.t) : Mesh.t =
    let
      val () = checkNonNegInt ("REMESH_NEG_LEVELS", "levels", levels)
      val () = Mesh.validate m
      val () = checkMulGrowth ("REMESH_SUBDIV_LIMIT", "triangle count",
                 Mesh.triangleCount m, 4, levels, #maxTriangles MeshLimits.default)
      fun loop (k, cur) =
        if k >= levels orelse Mesh.isEmpty cur then cur
        else loop (k + 1, midpointStep cur)
    in
      loop (0, m)
    end

  (* Loop subdivision step *)
  fun loopStep (preserveBoundary : bool) (m : Mesh.t) : Mesh.t =
    let
      val he = HalfEdge.fromMesh m
      val vCount = HalfEdge.vertexCount he
      val eCount = HalfEdge.edgeCount he
      val fCount = HalfEdge.faceCount he
      val outV = vCount + eCount
      val () = MeshLimits.checkVertices (MeshLimits.default, outV)
      val () = MeshLimits.checkTriangles (MeshLimits.default, 4 * fCount)
      val posArr = RealArray.array (3 * outV, 0.0)

      val raw = Mesh.toRaw m
      val uv0Opt = #texcoords0 raw
      val uv0OutOpt = Option.map (fn _ => RealArray.array (2 * outV, 0.0)) uv0Opt

      (* 1. Reposition original vertices *)
      fun updateOrigVerts v =
        if v >= vCount then ()
        else
          let
            val pv = HalfEdge.position (he, v)
            val newP =
              if HalfEdge.isBoundaryVertex (he, v) then
                if preserveBoundary then pv
                else
                  let
                    val outs = HalfEdge.vertexOutgoing (he, v)
                  in
                    case List.find (fn h => HalfEdge.isBoundaryHalfEdge (he, h)) outs of
                      NONE => pv
                    | SOME hBndOut =>
                        let
                          val hBndIn = HalfEdge.prev (he, hBndOut)
                          val qNext = HalfEdge.position (he, HalfEdge.target (he, hBndOut))
                          val qPrev = HalfEdge.position (he, HalfEdge.origin (he, hBndIn))
                        in
                          {
                            x = 0.75 * #x pv + 0.125 * (#x qPrev + #x qNext),
                            y = 0.75 * #y pv + 0.125 * (#y qPrev + #y qNext),
                            z = 0.75 * #z pv + 0.125 * (#z qPrev + #z qNext)
                          }
                        end
                  end
              else
                let
                  val nbs = HalfEdge.vertexNeighbors (he, v)
                  val n = List.length nbs
                in
                  if n < 3 then pv
                  else
                    let
                      val nf = Real.fromInt n
                      val c = 0.375 + 0.25 * Math.cos (2.0 * Math.pi / nf)
                      val beta = (0.625 - c * c) / nf
                      val selfW = 1.0 - nf * beta
                      val (sx, sy, sz) =
                        List.foldl (fn (nb, (ax, ay, az)) =>
                          let val pn = HalfEdge.position (he, nb)
                          in (ax + #x pn, ay + #y pn, az + #z pn) end) (0.0, 0.0, 0.0) nbs
                    in
                      {
                        x = selfW * #x pv + beta * sx,
                        y = selfW * #y pv + beta * sy,
                        z = selfW * #z pv + beta * sz
                      }
                    end
                end
          in
            setPtInArr (posArr, v, newP);
            (case (uv0Opt, uv0OutOpt) of
               (SOME src, SOME dst) =>
                 (RealArray.update (dst, 2 * v, RealVector.sub (src, 2 * v));
                  RealArray.update (dst, 2 * v + 1, RealVector.sub (src, 2 * v + 1)))
             | _ => ());
            updateOrigVerts (v + 1)
          end
      val () = updateOrigVerts 0

      (* 2. Compute edge vertices *)
      fun createEdgeVerts e =
        if e >= eCount then ()
        else
          let
            val (h0, h1) = HalfEdge.edgeHalfEdges (he, e)
            val u = HalfEdge.origin (he, h0)
            val v = HalfEdge.origin (he, h1)
            val pu = HalfEdge.position (he, u)
            val pv = HalfEdge.position (he, v)
            val ev = vCount + e
            val newP =
              if HalfEdge.isBoundaryHalfEdge (he, h0) orelse HalfEdge.isBoundaryHalfEdge (he, h1) then
                Geom3d.lerp3 (pu, pv, 0.5)
              else
                let
                  val w0 = HalfEdge.origin (he, HalfEdge.prev (he, h0))
                  val w1 = HalfEdge.origin (he, HalfEdge.prev (he, h1))
                  val pw0 = HalfEdge.position (he, w0)
                  val pw1 = HalfEdge.position (he, w1)
                in
                  {
                    x = 0.375 * (#x pu + #x pv) + 0.125 * (#x pw0 + #x pw1),
                    y = 0.375 * (#y pu + #y pv) + 0.125 * (#y pw0 + #y pw1),
                    z = 0.375 * (#z pu + #z pv) + 0.125 * (#z pw0 + #z pw1)
                  }
                end
          in
            setPtInArr (posArr, ev, newP);
            (case (uv0Opt, uv0OutOpt) of
               (SOME src, SOME dst) =>
                 (RealArray.update (dst, 2 * ev, 0.5 * (RealVector.sub (src, 2 * u) + RealVector.sub (src, 2 * v)));
                  RealArray.update (dst, 2 * ev + 1, 0.5 * (RealVector.sub (src, 2 * u + 1) + RealVector.sub (src, 2 * v + 1))))
             | _ => ());
            createEdgeVerts (e + 1)
          end
      val () = createEdgeVerts 0

      (* 3. Emit 4 sub-triangles per face *)
      val outIdx = Array.array (12 * fCount, 0)
      val outMatOpt = Option.map (fn _ => Array.array (4 * fCount, 0)) (#materialIds raw)
      fun emitFaces f =
        if f >= fCount then ()
        else
          let
            val h0 = HalfEdge.faceHalfEdge (he, f)
            val h1 = HalfEdge.next (he, h0)
            val h2 = HalfEdge.next (he, h1)
            val v0 = HalfEdge.origin (he, h0)
            val v1 = HalfEdge.origin (he, h1)
            val v2 = HalfEdge.origin (he, h2)
            val m01 = vCount + HalfEdge.edge (he, h0)
            val m12 = vCount + HalfEdge.edge (he, h1)
            val m20 = vCount + HalfEdge.edge (he, h2)
            val base = 12 * f
            fun setT (slot, a, b, c) = (
              Array.update (outIdx, base + 3 * slot, a);
              Array.update (outIdx, base + 3 * slot + 1, b);
              Array.update (outIdx, base + 3 * slot + 2, c)
            )
          in
            setT (0, v0, m01, m20);
            setT (1, m01, v1, m12);
            setT (2, m20, m12, v2);
            setT (3, m01, m12, m20);
            (case (outMatOpt, #materialIds raw) of
               (SOME dst, SOME src) =>
                 let val mid = Vector.sub (src, f)
                 in
                   Array.update (dst, 4 * f, mid);
                   Array.update (dst, 4 * f + 1, mid);
                   Array.update (dst, 4 * f + 2, mid);
                   Array.update (dst, 4 * f + 3, mid)
                 end
             | _ => ());
            emitFaces (f + 1)
          end
      val () = emitFaces 0
      val outMesh =
        Mesh.fromRaw {
          name = #name raw,
          positions = RealArray.vector posArr,
          indices = Array.vector outIdx,
          normals = NONE,
          tangents = NONE,
          texcoords0 = Option.map RealArray.vector uv0OutOpt,
          texcoords1 = NONE,
          colors = NONE,
          joints = NONE,
          weights = NONE,
          materialIds = Option.map Array.vector outMatOpt,
          morphTargets = Vector.fromList [],
          customVertexAttrs = [],
          customFaceAttrs = []
        }
    in
      maybeRecomputeNormals (m, outMesh)
    end

  fun subdivideLoop {levels : int, preserveBoundary : bool} (m : Mesh.t) : Mesh.t =
    let
      val () = checkNonNegInt ("REMESH_NEG_LEVELS", "levels", levels)
      val () = Mesh.validate m
      val () = checkMulGrowth ("REMESH_SUBDIV_LIMIT", "triangle count",
                 Mesh.triangleCount m, 4, levels, #maxTriangles MeshLimits.default)
      fun loop (k, cur) =
        if k >= levels orelse Mesh.isEmpty cur then cur
        else loop (k + 1, loopStep preserveBoundary cur)
    in
      loop (0, m)
    end

  (* Catmull-Clark subdivision step on general PolyMesh.t *)
  fun catmullClarkStep (preserveBoundary : bool) (pm : PolyMesh.t) : PolyMesh.t =
    let
      val he = HalfEdge.fromPolyMesh pm
      val raw = PolyMesh.toRaw pm
      val vCount = HalfEdge.vertexCount he
      val eCount = HalfEdge.edgeCount he
      val fCount = HalfEdge.faceCount he
      val outV = vCount + eCount + fCount
      val cornerTotal = PolyMesh.cornerCount pm
      val () = MeshLimits.checkVertices (MeshLimits.default, outV)
      val () = MeshLimits.checkPolygons (MeshLimits.default, cornerTotal)
      val posArr = RealArray.array (3 * outV, 0.0)

      (* 1. Face points F_f at indices vCount + eCount + f *)
      fun computeFacePts f =
        if f >= fCount then ()
        else
          let
            val fvs = HalfEdge.faceVertices (he, f)
            val k = Real.fromInt (List.length fvs)
            val (sx, sy, sz) =
              List.foldl (fn (v, (ax, ay, az)) =>
                let val p = HalfEdge.position (he, v)
                in (ax + #x p, ay + #y p, az + #z p) end) (0.0, 0.0, 0.0) fvs
            val fvIdx = vCount + eCount + f
          in
            setPtInArr (posArr, fvIdx, {x = sx / k, y = sy / k, z = sz / k});
            computeFacePts (f + 1)
          end
      val () = computeFacePts 0

      (* 2. Edge points E_e at indices vCount + e *)
      fun computeEdgePts e =
        if e >= eCount then ()
        else
          let
            val (h0, h1) = HalfEdge.edgeHalfEdges (he, e)
            val pu = HalfEdge.position (he, HalfEdge.origin (he, h0))
            val pv = HalfEdge.position (he, HalfEdge.origin (he, h1))
            val evIdx = vCount + e
            val ep =
              case (HalfEdge.face (he, h0), HalfEdge.face (he, h1)) of
                (SOME f0, SOME f1) =>
                  let
                    val pf0 = ptFromArr (posArr, vCount + eCount + f0)
                    val pf1 = ptFromArr (posArr, vCount + eCount + f1)
                  in
                    {
                      x = 0.25 * (#x pu + #x pv + #x pf0 + #x pf1),
                      y = 0.25 * (#y pu + #y pv + #y pf0 + #y pf1),
                      z = 0.25 * (#z pu + #z pv + #z pf0 + #z pf1)
                    }
                  end
              | _ => Geom3d.lerp3 (pu, pv, 0.5)
          in
            setPtInArr (posArr, evIdx, ep);
            computeEdgePts (e + 1)
          end
      val () = computeEdgePts 0

      (* 3. Update original vertices 0 .. vCount - 1 *)
      fun updateOrigVerts v =
        if v >= vCount then ()
        else
          let
            val pv = HalfEdge.position (he, v)
            val newP =
              if HalfEdge.isBoundaryVertex (he, v) then
                if preserveBoundary then pv
                else
                  let val outs = HalfEdge.vertexOutgoing (he, v)
                  in
                    case List.find (fn h => HalfEdge.isBoundaryHalfEdge (he, h)) outs of
                      NONE => pv
                    | SOME hBndOut =>
                        let
                          val hBndIn = HalfEdge.prev (he, hBndOut)
                          val qNext = HalfEdge.position (he, HalfEdge.target (he, hBndOut))
                          val qPrev = HalfEdge.position (he, HalfEdge.origin (he, hBndIn))
                        in
                          {
                            x = 0.75 * #x pv + 0.125 * (#x qPrev + #x qNext),
                            y = 0.75 * #y pv + 0.125 * (#y qPrev + #y qNext),
                            z = 0.75 * #z pv + 0.125 * (#z qPrev + #z qNext)
                          }
                        end
                  end
              else
                let
                  val outs = HalfEdge.vertexOutgoing (he, v)
                  val n = List.length outs
                in
                  if n < 3 then pv
                  else
                    let
                      val nf = Real.fromInt n
                      val (rx, ry, rz) =
                        List.foldl (fn (h, (ax, ay, az)) =>
                          let
                            val pn = HalfEdge.position (he, HalfEdge.target (he, h))
                          in
                            (ax + 0.5 * (#x pv + #x pn),
                             ay + 0.5 * (#y pv + #y pn),
                             az + 0.5 * (#z pv + #z pn))
                          end) (0.0, 0.0, 0.0) outs
                      val faces = HalfEdge.vertexFaces (he, v)
                      val (qx, qy, qz) =
                        List.foldl (fn (f, (ax, ay, az)) =>
                          let val pf = ptFromArr (posArr, vCount + eCount + f)
                          in (ax + #x pf, ay + #y pf, az + #z pf) end) (0.0, 0.0, 0.0) faces
                      val invN = 1.0 / nf
                      val qx' = qx * invN
                      val qy' = qy * invN
                      val qz' = qz * invN
                      val rx' = rx * invN
                      val ry' = ry * invN
                      val rz' = rz * invN
                    in
                      {
                        x = (qx' + 2.0 * rx' + (nf - 3.0) * #x pv) * invN,
                        y = (qy' + 2.0 * ry' + (nf - 3.0) * #y pv) * invN,
                        z = (qz' + 2.0 * rz' + (nf - 3.0) * #z pv) * invN
                      }
                    end
                end
          in
            setPtInArr (posArr, v, newP);
            updateOrigVerts (v + 1)
          end
      val () = updateOrigVerts 0

      (* 4. Build subdivided pure-quad faces and optional corner UVs *)
      val outFaceOffs = Array.array (cornerTotal + 1, 0)
      val outFacePos = Array.array (4 * cornerTotal, 0)
      val outMatOpt = Option.map (fn _ => Array.array (cornerTotal, 0)) (#faceMaterialIds raw)
      val outSgOpt = Option.map (fn _ => Array.array (cornerTotal, 0)) (#faceSmoothingGroups raw)

      (* Preserve UV coordinates per corner cleanly when present *)
      val uvInfo =
        case (#texcoords raw, #faceTexcoords raw) of
          (SOME uvVec, SOME ftVec) =>
            let
              val uvDyn = DynArray.new (RealVector.length uvVec + 4 * cornerTotal, 0.0)
              val nUv = RealVector.length uvVec
              val () =
                let fun cp i = if i >= nUv then () else (DynArray.push (uvDyn, RealVector.sub (uvVec, i)); cp (i + 1))
                in cp 0 end
              fun pushUv (u, v) =
                let val idx = DynArray.length uvDyn div 2
                in DynArray.push (uvDyn, u); DynArray.push (uvDyn, v); idx end
              val outFaceUv = Array.array (4 * cornerTotal, 0)
            in
              SOME (uvVec, ftVec, uvDyn, pushUv, outFaceUv)
            end
        | _ => NONE

      val outFIdx = ref 0
      val origOffs = #faceOffsets raw
      fun emitQuads f =
        if f >= fCount then ()
        else
          let
            val hes = HalfEdge.faceHalfEdges (he, f)
            val k = List.length hes
            val heVec = Vector.fromList hes
            val fvIdx = vCount + eCount + f
            val cBase = Vector.sub (origOffs, f)
            val matIdOpt = Option.map (fn fm => Vector.sub (fm, f)) (#faceMaterialIds raw)
            val sgIdOpt = Option.map (fn sg => Vector.sub (sg, f)) (#faceSmoothingGroups raw)
            val fCenterUvIdx =
              case uvInfo of
                NONE => ~1
              | SOME (uvVec, ftVec, _, pushUv, _) =>
                  let
                    fun sumC (i, su, sv) =
                      if i >= k then (su / Real.fromInt k, sv / Real.fromInt k)
                      else
                        let val ui = Vector.sub (ftVec, cBase + i)
                        in
                          sumC (i + 1,
                            su + RealVector.sub (uvVec, 2 * ui),
                            sv + RealVector.sub (uvVec, 2 * ui + 1))
                        end
                  in
                    pushUv (sumC (0, 0.0, 0.0))
                  end
            val edgeUvIdxs =
              case uvInfo of
                NONE => Vector.fromList []
              | SOME (uvVec, ftVec, _, pushUv, _) =>
                  Vector.tabulate (k, fn i =>
                    let
                      val u0 = Vector.sub (ftVec, cBase + i)
                      val u1 = Vector.sub (ftVec, cBase + ((i + 1) mod k))
                    in
                      pushUv (
                        0.5 * (RealVector.sub (uvVec, 2 * u0) + RealVector.sub (uvVec, 2 * u1)),
                        0.5 * (RealVector.sub (uvVec, 2 * u0 + 1) + RealVector.sub (uvVec, 2 * u1 + 1))
                      )
                    end)
            fun emitCorner i =
              if i >= k then ()
              else
                let
                  val hCur = Vector.sub (heVec, i)
                  val hPrv = Vector.sub (heVec, (i + k - 1) mod k)
                  val vCur = HalfEdge.origin (he, hCur)
                  val eCur = vCount + HalfEdge.edge (he, hCur)
                  val ePrv = vCount + HalfEdge.edge (he, hPrv)
                  val qIdx = !outFIdx
                  val qBase = 4 * qIdx
                in
                  outFIdx := qIdx + 1;
                  Array.update (outFaceOffs, qIdx, qBase);
                  Array.update (outFacePos, qBase, vCur);
                  Array.update (outFacePos, qBase + 1, eCur);
                  Array.update (outFacePos, qBase + 2, fvIdx);
                  Array.update (outFacePos, qBase + 3, ePrv);
                  (case (outMatOpt, matIdOpt) of
                     (SOME dst, SOME mid) => Array.update (dst, qIdx, mid)
                   | _ => ());
                  (case (outSgOpt, sgIdOpt) of
                     (SOME dst, SOME sg) => Array.update (dst, qIdx, sg)
                   | _ => ());
                  (case uvInfo of
                     NONE => ()
                   | SOME (_, ftVec, _, _, outFaceUv) =>
                       let
                         val uvCur = Vector.sub (ftVec, cBase + i)
                         val uvECur = Vector.sub (edgeUvIdxs, i)
                         val uvEPrv = Vector.sub (edgeUvIdxs, (i + k - 1) mod k)
                       in
                         Array.update (outFaceUv, qBase, uvCur);
                         Array.update (outFaceUv, qBase + 1, uvECur);
                         Array.update (outFaceUv, qBase + 2, fCenterUvIdx);
                         Array.update (outFaceUv, qBase + 3, uvEPrv)
                       end);
                  emitCorner (i + 1)
                end
          in
            emitCorner 0;
            emitQuads (f + 1)
          end
      val () = emitQuads 0
      val () = Array.update (outFaceOffs, cornerTotal, 4 * cornerTotal)

      val (outTexcoords, outFaceTexcoords) =
        case uvInfo of
          NONE => (NONE, NONE)
        | SOME (_, _, uvDyn, _, outFaceUv) =>
            (SOME (RealVector.tabulate (DynArray.length uvDyn, fn i => DynArray.sub (uvDyn, i))),
             SOME (Array.vector outFaceUv))
    in
      PolyMesh.fromRaw {
        name = #name raw,
        positions = RealArray.vector posArr,
        normals = NONE,
        texcoords = outTexcoords,
        colors = NONE,
        faceOffsets = Array.vector outFaceOffs,
        facePositions = Array.vector outFacePos,
        faceNormals = NONE,
        faceTexcoords = outFaceTexcoords,
        faceColors = NONE,
        faceMaterialIds = Option.map Array.vector outMatOpt,
        faceSmoothingGroups = Option.map Array.vector outSgOpt
      }
    end

  fun subdivideCatmullClark {levels : int, preserveBoundary : bool} (pm : PolyMesh.t) : PolyMesh.t =
    let
      val () = checkNonNegInt ("REMESH_NEG_LEVELS", "levels", levels)
      val () =
        if levels >= 1 andalso PolyMesh.faceCount pm > 0 then
          checkMulGrowth ("REMESH_SUBDIV_LIMIT", "polygon count",
            PolyMesh.cornerCount pm, 4, levels - 1, #maxPolygons MeshLimits.default)
        else ()
      fun loop (k, cur) =
        if k >= levels orelse PolyMesh.faceCount cur = 0 then cur
        else loop (k + 1, catmullClarkStep preserveBoundary cur)
    in
      loop (0, pm)
    end

  (* Kobbelt Sqrt(3) subdivision step on triangle Mesh.t *)
  fun sqrt3Step (m : Mesh.t) : Mesh.t =
    let
      val he = HalfEdge.fromMesh m
      val raw = Mesh.toRaw m
      val vCount = HalfEdge.vertexCount he
      val eCount = HalfEdge.edgeCount he
      val fCount = HalfEdge.faceCount he
      val outV = vCount + fCount
      val () = MeshLimits.checkVertices (MeshLimits.default, outV)
      val () = MeshLimits.checkTriangles (MeshLimits.default, 3 * fCount)
      val posArr = RealArray.array (3 * outV, 0.0)
      val uv0Opt = #texcoords0 raw
      val uv0OutOpt = Option.map (fn _ => RealArray.array (2 * outV, 0.0)) uv0Opt

      (* 1. Relax original vertices *)
      fun relaxOrig v =
        if v >= vCount then ()
        else
          let
            val pv = HalfEdge.position (he, v)
            val newP =
              if HalfEdge.isBoundaryVertex (he, v) then pv
              else
                let
                  val nbs = HalfEdge.vertexNeighbors (he, v)
                  val n = List.length nbs
                in
                  if n < 3 then pv
                  else
                    let
                      val nf = Real.fromInt n
                      val alpha = (4.0 - 2.0 * Math.cos (2.0 * Math.pi / nf)) / 9.0
                      val wNb = alpha / nf
                      val wSelf = 1.0 - alpha
                      val (sx, sy, sz) =
                        List.foldl (fn (nb, (ax, ay, az)) =>
                          let val pn = HalfEdge.position (he, nb)
                          in (ax + #x pn, ay + #y pn, az + #z pn) end) (0.0, 0.0, 0.0) nbs
                    in
                      {
                        x = wSelf * #x pv + wNb * sx,
                        y = wSelf * #y pv + wNb * sy,
                        z = wSelf * #z pv + wNb * sz
                      }
                    end
                end
          in
            setPtInArr (posArr, v, newP);
            (case (uv0Opt, uv0OutOpt) of
               (SOME src, SOME dst) =>
                 (RealArray.update (dst, 2 * v, RealVector.sub (src, 2 * v));
                  RealArray.update (dst, 2 * v + 1, RealVector.sub (src, 2 * v + 1)))
             | _ => ());
            relaxOrig (v + 1)
          end
      val () = relaxOrig 0

      (* 2. Face center vertices vCount + f *)
      fun faceCenters f =
        if f >= fCount then ()
        else
          let
            val h0 = HalfEdge.faceHalfEdge (he, f)
            val h1 = HalfEdge.next (he, h0)
            val h2 = HalfEdge.next (he, h1)
            val v0 = HalfEdge.origin (he, h0)
            val v1 = HalfEdge.origin (he, h1)
            val v2 = HalfEdge.origin (he, h2)
            val p0 = HalfEdge.position (he, v0)
            val p1 = HalfEdge.position (he, v1)
            val p2 = HalfEdge.position (he, v2)
            val cf = vCount + f
            val third = 1.0 / 3.0
          in
            setPtInArr (posArr, cf, {
              x = third * (#x p0 + #x p1 + #x p2),
              y = third * (#y p0 + #y p1 + #y p2),
              z = third * (#z p0 + #z p1 + #z p2)
            });
            (case (uv0Opt, uv0OutOpt) of
               (SOME src, SOME dst) =>
                 (RealArray.update (dst, 2 * cf,
                    third * (RealVector.sub (src, 2 * v0) + RealVector.sub (src, 2 * v1) + RealVector.sub (src, 2 * v2)));
                  RealArray.update (dst, 2 * cf + 1,
                    third * (RealVector.sub (src, 2 * v0 + 1) + RealVector.sub (src, 2 * v1 + 1) + RealVector.sub (src, 2 * v2 + 1))))
             | _ => ());
            faceCenters (f + 1)
          end
      val () = faceCenters 0

      (* 3. Emit flipped triangles per interior edge and unflipped triangles per boundary edge *)
      val triDyn = DynArray.new (9 * fCount, 0)
      fun emitEdges e =
        if e >= eCount then ()
        else
          let
            val (h0, h1) = HalfEdge.edgeHalfEdges (he, e)
            val u = HalfEdge.origin (he, h0)
            val v = HalfEdge.origin (he, h1)
          in
            case (HalfEdge.face (he, h0), HalfEdge.face (he, h1)) of
              (SOME f0, SOME f1) =>
                let
                  val cf0 = vCount + f0
                  val cf1 = vCount + f1
                in
                  DynArray.push (triDyn, u); DynArray.push (triDyn, cf1); DynArray.push (triDyn, cf0);
                  DynArray.push (triDyn, v); DynArray.push (triDyn, cf0); DynArray.push (triDyn, cf1);
                  emitEdges (e + 1)
                end
            | (SOME f0, NONE) =>
                (DynArray.push (triDyn, u); DynArray.push (triDyn, v); DynArray.push (triDyn, vCount + f0);
                 emitEdges (e + 1))
            | (NONE, SOME f1) =>
                (DynArray.push (triDyn, v); DynArray.push (triDyn, u); DynArray.push (triDyn, vCount + f1);
                 emitEdges (e + 1))
            | (NONE, NONE) => emitEdges (e + 1)
          end
      val () = emitEdges 0

      val outMesh =
        Mesh.fromRaw {
          name = #name raw,
          positions = RealArray.vector posArr,
          indices = DynArray.toVector triDyn,
          normals = NONE,
          tangents = NONE,
          texcoords0 = Option.map RealArray.vector uv0OutOpt,
          texcoords1 = NONE,
          colors = NONE,
          joints = NONE,
          weights = NONE,
          materialIds = NONE,
          morphTargets = Vector.fromList [],
          customVertexAttrs = [],
          customFaceAttrs = []
        }
    in
      maybeRecomputeNormals (m, outMesh)
    end

  fun subdivideSqrt3 {levels : int} (m : Mesh.t) : Mesh.t =
    let
      val () = checkNonNegInt ("REMESH_NEG_LEVELS", "levels", levels)
      val () = Mesh.validate m
      val () = checkMulGrowth ("REMESH_SUBDIV_LIMIT", "triangle count",
                 Mesh.triangleCount m, 3, levels, #maxTriangles MeshLimits.default)
      fun loop (k, cur) =
        if k >= levels orelse Mesh.isEmpty cur then cur
        else loop (k + 1, sqrt3Step cur)
    in
      loop (0, m)
    end

  (* ======================================================================== *)
  (* 3. Botsch-Kobbelt Incremental Isotropic Remeshing (`remeshIsotropic`)    *)
  (* ======================================================================== *)

  fun remeshIsotropic (opts : isotropic_options) (m : Mesh.t) : Mesh.t =
    let
      val () = Mesh.validate m
      val () = checkPosReal ("REMESH_BAD_TARGET_LEN", "targetEdgeLength", #targetEdgeLength opts)
      val () = checkNonNegInt ("REMESH_NEG_ITERS", "iterations", #iterations opts)
      val () =
        case #featureAngleRad opts of
          NONE => ()
        | SOME ang => checkNonNegReal ("REMESH_BAD_FEATURE_ANGLE", "featureAngleRad", ang)
    in
      if #iterations opts = 0 orelse Mesh.isEmpty m then m
      else
        let
          (* Pre-allocation DoS guard: reject tiny targetEdgeLength that would explode
             vertex/triangle counts beyond `MeshLimits.default` before building MutHE. *)
          val lTargetInit = #targetEdgeLength opts
          val lHighInit = (4.0 / 3.0) * lTargetInit
          val () =
            let
              val tcInit = Mesh.triangleCount m
              fun scan (f, areaAcc, maxE) =
                if f >= tcInit then (areaAcc, maxE)
                else
                  let
                    val (p0, p1, p2) = Mesh.trianglePositions (m, f)
                    val a = Geom3d.triangleArea3 (p0, p1, p2)
                    val e01 = Geom3d.dist3 (p0, p1)
                    val e12 = Geom3d.dist3 (p1, p2)
                    val e20 = Geom3d.dist3 (p2, p0)
                    val mE = Real.max (maxE, Real.max (e01, Real.max (e12, e20)))
                  in
                    scan (f + 1, areaAcc + a, mE)
                  end
              val (totalArea, maxEdgeLen) = scan (0, 0.0, 0.0)
              val estTris =
                if totalArea <= 0.0 then 0.0
                else
                  let val r = Math.sqrt totalArea / lTargetInit
                  in (r * r) / 0.4330127018922193 end
              val estSplits = maxEdgeLen / lHighInit
              val maxTrisF = Real.fromInt (#maxTriangles MeshLimits.default)
              val maxVertsF = Real.fromInt (#maxVertices MeshLimits.default)
            in
              if not (Real.isFinite estTris) orelse estTris > maxTrisF
                 orelse not (Real.isFinite estSplits) orelse estSplits > maxVertsF
              then
                MeshError.fail (MeshError.LimitExceeded, "REMESH_TARGET_TOO_SMALL",
                  "remeshIsotropic targetEdgeLength would exceed MeshLimits.default")
              else ()
            end
          val heInit = HalfEdge.fromMesh m
          val bvhOpt =
            if #reproject opts then SOME (MeshBvh.build MeshBvh.defaultMode m)
            else NONE

          val vc0 = HalfEdge.vertexCount heInit
          val ec0 = HalfEdge.edgeCount heInit
          val hc0 = HalfEdge.halfEdgeCount heInit
          val fc0 = HalfEdge.faceCount heInit

          val vAlive = DynArray.new (Int.max (64, vc0 * 2), true)
          val vPos = DynArray.new (Int.max (64, vc0 * 6), 0.0)
          val vOut = DynArray.new (Int.max (64, vc0 * 2), ~1)
          val eAlive = DynArray.new (Int.max (64, ec0 * 2), true)
          val eFeature = DynArray.new (Int.max (64, ec0 * 2), false)
          val hOrig = DynArray.new (Int.max (64, hc0 * 2), 0)
          val hNext = DynArray.new (Int.max (64, hc0 * 2), 0)
          val hPrev = DynArray.new (Int.max (64, hc0 * 2), 0)
          val hFace = DynArray.new (Int.max (64, hc0 * 2), ~1)
          val fAlive = DynArray.new (Int.max (64, fc0 * 2), true)
          val fEdge = DynArray.new (Int.max (64, fc0 * 2), 0)

          val () =
            let
              fun initV v =
                if v >= vc0 then ()
                else
                  let
                    val p = HalfEdge.position (heInit, v)
                  in
                    DynArray.push (vAlive, true);
                    DynArray.push (vPos, #x p);
                    DynArray.push (vPos, #y p);
                    DynArray.push (vPos, #z p);
                    DynArray.push (vOut, case HalfEdge.vertexHalfEdge (heInit, v) of SOME h => h | NONE => ~1);
                    initV (v + 1)
                  end
              fun initH h =
                if h >= hc0 then ()
                else
                  (DynArray.push (hOrig, HalfEdge.origin (heInit, h));
                   DynArray.push (hNext, HalfEdge.next (heInit, h));
                   DynArray.push (hPrev, HalfEdge.prev (heInit, h));
                   DynArray.push (hFace, case HalfEdge.face (heInit, h) of SOME f => f | NONE => ~1);
                   initH (h + 1))
              fun initE e =
                if e >= ec0 then ()
                else (DynArray.push (eAlive, true); DynArray.push (eFeature, false); initE (e + 1))
              fun initF f =
                if f >= fc0 then ()
                else
                  (DynArray.push (fAlive, true);
                   DynArray.push (fEdge, HalfEdge.faceHalfEdge (heInit, f));
                   initF (f + 1))
            in
              initV 0; initH 0; initE 0; initF 0
            end

          fun twinId h = if h mod 2 = 0 then h + 1 else h - 1
          fun edgeId h = h div 2

          fun getPos v = {
            x = DynArray.sub (vPos, 3 * v),
            y = DynArray.sub (vPos, 3 * v + 1),
            z = DynArray.sub (vPos, 3 * v + 2)
          }
          fun setPos (v, p : Geom3d.point3) = (
            DynArray.update (vPos, 3 * v, #x p);
            DynArray.update (vPos, 3 * v + 1, #y p);
            DynArray.update (vPos, 3 * v + 2, #z p)
          )

          fun faceNormalRaw f =
            let
              val h0 = DynArray.sub (fEdge, f)
              val h1 = DynArray.sub (hNext, h0)
              val h2 = DynArray.sub (hNext, h1)
              val p0 = getPos (DynArray.sub (hOrig, h0))
              val p1 = getPos (DynArray.sub (hOrig, h1))
              val p2 = getPos (DynArray.sub (hOrig, h2))
            in
              Geom3d.triangleNormal3 (p0, p1, p2)
            end

          (* Detect initial sharp feature edges *)
          val () =
            case #featureAngleRad opts of
              NONE => ()
            | SOME theta =>
                let
                  val cosThresh = Math.cos theta
                  fun scanE e =
                    if e >= ec0 then ()
                    else
                      let
                        val f0 = DynArray.sub (hFace, 2 * e)
                        val f1 = DynArray.sub (hFace, 2 * e + 1)
                      in
                        if f0 >= 0 andalso f1 >= 0 then
                          let
                            val n0 = Geom3d.normalize3 (faceNormalRaw f0)
                            val n1 = Geom3d.normalize3 (faceNormalRaw f1)
                          in
                            if not (Real.== (Geom3d.normSq3 n0, 0.0))
                               andalso not (Real.== (Geom3d.normSq3 n1, 0.0))
                               andalso Geom3d.dot3 (n0, n1) < cosThresh
                            then DynArray.update (eFeature, e, true)
                            else ()
                          end
                        else ();
                        scanE (e + 1)
                      end
                in
                  scanE 0
                end

          fun vertOutgoing (v : int) : int list =
            let val h0 = DynArray.sub (vOut, v)
            in
              if h0 < 0 then []
              else
                let
                  val limit = DynArray.length hOrig + 2
                  fun walk (cur, steps, acc) =
                    if steps > limit then List.rev acc
                    else
                      let
                        val acc' = cur :: acc
                        val nxt = twinId (DynArray.sub (hPrev, cur))
                      in
                        if nxt = h0 then List.rev acc'
                        else walk (nxt, steps + 1, acc')
                      end
                in
                  walk (h0, 0, [])
                end
            end

          fun vertValence (v : int) : int = List.length (vertOutgoing v)

          fun isBoundaryEdge (e : int) : bool =
            DynArray.sub (eAlive, e)
            andalso (DynArray.sub (hFace, 2 * e) < 0 orelse DynArray.sub (hFace, 2 * e + 1) < 0)

          fun vertFeatureStats (v : int) : bool * int * int list =
            let
              val outs = vertOutgoing v
              val isBnd = List.exists (fn h =>
                let val e = edgeId h
                in DynArray.sub (hFace, 2 * e) < 0 orelse DynArray.sub (hFace, 2 * e + 1) < 0 end) outs
              val featNbs =
                List.mapPartial (fn h =>
                  let val e = edgeId h
                  in
                    if DynArray.sub (eFeature, e)
                       orelse DynArray.sub (hFace, 2 * e) < 0
                       orelse DynArray.sub (hFace, 2 * e + 1) < 0
                    then SOME (DynArray.sub (hOrig, twinId h))
                    else NONE
                  end) outs
            in
              (isBnd, List.length featNbs, featNbs)
            end

          fun isBoundaryVert (v : int) : bool = #1 (vertFeatureStats v)

          fun edgeLength (e : int) : real =
            let
              val u = DynArray.sub (hOrig, 2 * e)
              val v = DynArray.sub (hOrig, 2 * e + 1)
            in
              Geom3d.dist3 (getPos u, getPos v)
            end

          fun hasEdgeBetween (u : int, v : int) : bool =
            List.exists (fn h => DynArray.sub (hOrig, twinId h) = v) (vertOutgoing u)

          fun hasTriangle (vA : int, vB : int, vC : int) : bool =
            List.exists (fn h =>
              let val f = DynArray.sub (hFace, h)
              in
                if f < 0 then false
                else
                  let
                    val h1 = DynArray.sub (hNext, h)
                    val h2 = DynArray.sub (hNext, h1)
                    val x0 = DynArray.sub (hOrig, h)
                    val x1 = DynArray.sub (hOrig, h1)
                    val x2 = DynArray.sub (hOrig, h2)
                    fun has x = (x = x0 orelse x = x1 orelse x = x2)
                  in
                    has vA andalso has vB andalso has vC
                  end
              end) (vertOutgoing vA)

          fun allocVert (p : Geom3d.point3) : int =
            let val v = DynArray.length vAlive
            in
              DynArray.push (vAlive, true);
              DynArray.push (vPos, #x p);
              DynArray.push (vPos, #y p);
              DynArray.push (vPos, #z p);
              DynArray.push (vOut, ~1);
              v
            end

          fun allocEdge (isFeat : bool) : int =
            let val e = DynArray.length eAlive
            in
              DynArray.push (eAlive, true);
              DynArray.push (eFeature, isFeat);
              DynArray.push (hOrig, 0); DynArray.push (hOrig, 0);
              DynArray.push (hNext, 0); DynArray.push (hNext, 0);
              DynArray.push (hPrev, 0); DynArray.push (hPrev, 0);
              DynArray.push (hFace, ~1); DynArray.push (hFace, ~1);
              e
            end

          fun allocFace () : int =
            let val f = DynArray.length fAlive
            in
              DynArray.push (fAlive, true);
              DynArray.push (fEdge, 0);
              f
            end

          fun setTri (f, a, b, c) = (
            DynArray.update (hNext, a, b); DynArray.update (hPrev, a, c); DynArray.update (hFace, a, f);
            DynArray.update (hNext, b, c); DynArray.update (hPrev, b, a); DynArray.update (hFace, b, f);
            DynArray.update (hNext, c, a); DynArray.update (hPrev, c, b); DynArray.update (hFace, c, f);
            DynArray.update (fEdge, f, a)
          )

          fun mutSplitEdge (e : int) : unit =
            let
              val h0Raw = 2 * e
              val h1Raw = 2 * e + 1
              val f0Raw = DynArray.sub (hFace, h0Raw)
              val f1Raw = DynArray.sub (hFace, h1Raw)
              val isFeat = DynArray.sub (eFeature, e)
            in
              if f0Raw < 0 andalso f1Raw < 0 then ()
              else if f0Raw >= 0 andalso f1Raw >= 0 then
                let
                  val u = DynArray.sub (hOrig, h0Raw)
                  val v = DynArray.sub (hOrig, h1Raw)
                  val midP = Geom3d.lerp3 (getPos u, getPos v, 0.5)
                  val newV = allocVert midP
                  val ea = allocEdge isFeat
                  val eb = allocEdge false
                  val ec = allocEdge false
                  val f2 = allocFace ()
                  val f3 = allocFace ()
                  val h0n = DynArray.sub (hNext, h0Raw)
                  val h0p = DynArray.sub (hPrev, h0Raw)
                  val h1n = DynArray.sub (hNext, h1Raw)
                  val h1p = DynArray.sub (hPrev, h1Raw)
                  val w0 = DynArray.sub (hOrig, h0p)
                  val w1 = DynArray.sub (hOrig, h1p)
                  val ha = 2 * ea
                  val hb = 2 * ea + 1
                  val hcs = 2 * eb
                  val hd = 2 * eb + 1
                  val hes = 2 * ec
                  val hf = 2 * ec + 1
                in
                  DynArray.update (hOrig, h0Raw, u);
                  DynArray.update (hOrig, h1Raw, newV);
                  DynArray.update (hOrig, ha, newV);
                  DynArray.update (hOrig, hb, v);
                  DynArray.update (hOrig, hcs, newV);
                  DynArray.update (hOrig, hd, w0);
                  DynArray.update (hOrig, hes, newV);
                  DynArray.update (hOrig, hf, w1);
                  setTri (f0Raw, h0Raw, hcs, h0p);
                  setTri (f2, ha, h0n, hd);
                  setTri (f1Raw, h1Raw, h1n, hf);
                  setTri (f3, hb, hes, h1p);
                  DynArray.update (vOut, newV, ha);
                  if DynArray.sub (vOut, v) = h1Raw then DynArray.update (vOut, v, hb) else ()
                end
              else
                let
                  val (h0, h1, f0) =
                    if f0Raw >= 0 then (h0Raw, h1Raw, f0Raw) else (h1Raw, h0Raw, f1Raw)
                  val u = DynArray.sub (hOrig, h0)
                  val v = DynArray.sub (hOrig, h1)
                  val midP = Geom3d.lerp3 (getPos u, getPos v, 0.5)
                  val newV = allocVert midP
                  val ea = allocEdge isFeat
                  val eb = allocEdge false
                  val f2 = allocFace ()
                  val h0n = DynArray.sub (hNext, h0)
                  val h0p = DynArray.sub (hPrev, h0)
                  val w0 = DynArray.sub (hOrig, h0p)
                  val bNext = DynArray.sub (hNext, h1)
                  val bPrev = DynArray.sub (hPrev, h1)
                  val ha = 2 * ea
                  val hb = 2 * ea + 1
                  val hcs = 2 * eb
                  val hd = 2 * eb + 1
                in
                  DynArray.update (hOrig, h0, u);
                  DynArray.update (hOrig, h1, newV);
                  DynArray.update (hOrig, ha, newV);
                  DynArray.update (hOrig, hb, v);
                  DynArray.update (hOrig, hcs, newV);
                  DynArray.update (hOrig, hd, w0);
                  setTri (f0, h0, hcs, h0p);
                  setTri (f2, ha, h0n, hd);
                  DynArray.update (hNext, bPrev, hb);
                  DynArray.update (hPrev, hb, bPrev);
                  DynArray.update (hNext, hb, h1);
                  DynArray.update (hPrev, h1, hb);
                  DynArray.update (hNext, h1, bNext);
                  DynArray.update (hPrev, bNext, h1);
                  DynArray.update (hFace, hb, ~1);
                  DynArray.update (hFace, h1, ~1);
                  DynArray.update (vOut, newV, h1);
                  if DynArray.sub (vOut, v) = h1 then DynArray.update (vOut, v, hb) else ()
                end
            end

          fun canMutCollapse (e : int) : (int * int * Geom3d.point3) option =
            if not (DynArray.sub (eAlive, e)) then NONE
            else
              let
                val h0Raw = 2 * e
                val h1Raw = 2 * e + 1
                val f0Raw = DynArray.sub (hFace, h0Raw)
                val f1Raw = DynArray.sub (hFace, h1Raw)
              in
                if f0Raw < 0 andalso f1Raw < 0 then NONE
                else
                  let
                    val (h0, h1, isInt) =
                      if f0Raw >= 0 andalso f1Raw >= 0 then (h0Raw, h1Raw, true)
                      else if f0Raw >= 0 then (h0Raw, h1Raw, false)
                      else (h1Raw, h0Raw, false)
                    val u = DynArray.sub (hOrig, h0)
                    val v = DynArray.sub (hOrig, h1)
                    val (isBndU, fCntU, _) = vertFeatureStats u
                    val (isBndV, fCntV, _) = vertFeatureStats v
                    val isFeatE = DynArray.sub (eFeature, e)
                    val isBndE = isBoundaryEdge e
                  in
                    if not isInt andalso #preserveBoundary opts then
                      (* Preserve boundary shape when preserveBoundary = true: skip boundary edge collapses *)
                      NONE
                    else if isInt andalso isBndU andalso isBndV then NONE
                    else if isFeatE andalso (fCntU <> 2 orelse fCntV <> 2) then NONE
                    else if (not isFeatE) andalso fCntU > 0 andalso fCntV > 0 then NONE
                    else
                      let
                        val nU = List.map (fn h => DynArray.sub (hOrig, twinId h)) (vertOutgoing u)
                        val nV = List.map (fn h => DynArray.sub (hOrig, twinId h)) (vertOutgoing v)
                        val common = List.filter (fn x => List.exists (fn y => x = y) nV) nU
                        val linkOk =
                          if isInt then
                            let
                              val w0 = DynArray.sub (hOrig, DynArray.sub (hPrev, h0))
                              val w1 = DynArray.sub (hOrig, DynArray.sub (hPrev, h1))
                            in
                              w0 <> w1
                              andalso List.length common = 2
                              andalso not (hasTriangle (u, w0, w1) andalso hasTriangle (v, w0, w1))
                            end
                          else
                            let
                              val h0n = DynArray.sub (hNext, h0)
                              val h0p = DynArray.sub (hPrev, h0)
                            in
                              List.length common = 1
                              andalso not (isBoundaryEdge (edgeId h0p) andalso isBoundaryEdge (edgeId h0n))
                            end
                      in
                        if not linkOk then NONE
                        else
                          let
                            val pu = getPos u
                            val pv = getPos v
                            (* Keep boundary/feature vertex fixed if collapsing interior vertex into it *)
                            val (keepIsU, newP) =
                              if isBndU orelse fCntU > 0 then
                                if isBndV orelse fCntV > 0 then
                                  (true, Geom3d.lerp3 (pu, pv, 0.5))
                                else (true, pu)
                              else if isBndV orelse fCntV > 0 then
                                (false, pv)
                              else
                                (true, Geom3d.lerp3 (pu, pv, 0.5))
                          in
                            if isBndE andalso #preserveBoundary opts then NONE
                            else SOME (if keepIsU then u else v, if keepIsU then v else u, newP)
                          end
                      end
                  end
              end

          fun mutCollapseEdge (e : int, uKeep : int, vDel : int, newP : Geom3d.point3, maxLen : real) : unit =
            let
              val h0Raw = 2 * e
              val h1Raw = 2 * e + 1
              val f0Raw = DynArray.sub (hFace, h0Raw)
              val f1Raw = DynArray.sub (hFace, h1Raw)

              (* Orient so h0 has orig = uKeep and h1 has orig = vDel *)
              val (h0, h1, f0, f1) =
                if DynArray.sub (hOrig, h0Raw) = uKeep then (h0Raw, h1Raw, f0Raw, f1Raw)
                else (h1Raw, h0Raw, f1Raw, f0Raw)

              (* Check foldover & max edge length bound on surviving incident triangles *)
              fun checkAdj (w : int, other : int) =
                List.all (fn h =>
                  let val f = DynArray.sub (hFace, h)
                  in
                    if f < 0 then true
                    else
                      let
                        val hn = DynArray.sub (hNext, h)
                        val hp = DynArray.sub (hPrev, h)
                        val a = DynArray.sub (hOrig, h)
                        val b = DynArray.sub (hOrig, hn)
                        val c = DynArray.sub (hOrig, hp)
                      in
                        if a = other orelse b = other orelse c = other then true
                        else
                          let
                            val pa = getPos a
                            val pb = getPos b
                            val pc = getPos c
                            val (nOld, oldSinSq) = triUnitCross (pa, pb, pc)
                            val pa' = if a = w then newP else pa
                            val pb' = if b = w then newP else pb
                            val pc' = if c = w then newP else pc
                            val (nNew, newSinSq) = triUnitCross (pa', pb', pc')
                            val d1 = Geom3d.dist3 (newP, getPos b)
                            val d2 = Geom3d.dist3 (newP, getPos c)
                          in
                            d1 <= maxLen andalso d2 <= maxLen
                            andalso (if oldSinSq <= 1.0e~24 then true
                                     else newSinSq > 1.0e~24 andalso Geom3d.dot3 (nOld, nNew) > 0.0)
                          end
                      end
                  end) (vertOutgoing w)
            in
              if not (checkAdj (uKeep, vDel) andalso checkAdj (vDel, uKeep)) then ()
              else
                let
                  val vDelOut = vertOutgoing vDel
                  fun moveHalfEdge (srcH, dstSlot) =
                    let
                      val sOrig = DynArray.sub (hOrig, srcH)
                      val sNext = DynArray.sub (hNext, srcH)
                      val sPrev = DynArray.sub (hPrev, srcH)
                      val sFace = DynArray.sub (hFace, srcH)
                    in
                      if DynArray.sub (eFeature, edgeId srcH) then
                        DynArray.update (eFeature, edgeId dstSlot, true)
                      else ();
                      DynArray.update (hOrig, dstSlot, sOrig);
                      DynArray.update (hNext, dstSlot, sNext);
                      DynArray.update (hPrev, dstSlot, sPrev);
                      DynArray.update (hFace, dstSlot, sFace);
                      DynArray.update (hNext, sPrev, dstSlot);
                      DynArray.update (hPrev, sNext, dstSlot);
                      if sFace >= 0 andalso DynArray.sub (fEdge, sFace) = srcH then
                        DynArray.update (fEdge, sFace, dstSlot)
                      else ()
                    end
                in
                  if f0 >= 0 andalso f1 >= 0 then
                    let
                      val h0n = DynArray.sub (hNext, h0)
                      val h0p = DynArray.sub (hPrev, h0)
                      val h1n = DynArray.sub (hNext, h1)
                      val h1p = DynArray.sub (hPrev, h1)
                      val w0 = DynArray.sub (hOrig, h0p)
                      val w1 = DynArray.sub (hOrig, h1p)
                      val t_vw0 = twinId h0n
                      val t_vw1 = twinId h1p
                    in
                      moveHalfEdge (t_vw0, h0p);
                      moveHalfEdge (t_vw1, h1n);
                      DynArray.update (eAlive, e, false);
                      DynArray.update (eAlive, edgeId h0n, false);
                      DynArray.update (eAlive, edgeId h1p, false);
                      DynArray.update (fAlive, f0, false);
                      DynArray.update (fAlive, f1, false);
                      DynArray.update (vAlive, vDel, false);
                      setPos (uKeep, newP);
                      List.app (fn h =>
                        if DynArray.sub (eAlive, edgeId h) then DynArray.update (hOrig, h, uKeep) else ())
                        vDelOut;
                      if DynArray.sub (hOrig, h1n) = vDel then DynArray.update (hOrig, h1n, uKeep) else ();
                      DynArray.update (vOut, uKeep, h1n);
                      DynArray.update (vOut, w0, h0p);
                      DynArray.update (vOut, w1, twinId h1n);
                      DynArray.update (vOut, vDel, ~1)
                    end
                  else
                    let
                      (* One side is boundary *)
                      val (hbKeep, hBnd, fInt, isH0Int) =
                        if f0 >= 0 then (h0, h1, f0, true) else (h1, h0, f1, false)
                      val hn = DynArray.sub (hNext, hbKeep)
                      val hp = DynArray.sub (hPrev, hbKeep)
                      val w0 = DynArray.sub (hOrig, hp)
                      val t_other = twinId (if isH0Int then hn else hp)
                      val slot = if isH0Int then hp else hn
                      val bPrev = DynArray.sub (hPrev, hBnd)
                      val bNext = DynArray.sub (hNext, hBnd)
                    in
                      DynArray.update (hNext, bPrev, bNext);
                      DynArray.update (hPrev, bNext, bPrev);
                      moveHalfEdge (t_other, slot);
                      DynArray.update (eAlive, e, false);
                      DynArray.update (eAlive, edgeId (if isH0Int then hn else hp), false);
                      DynArray.update (fAlive, fInt, false);
                      DynArray.update (vAlive, vDel, false);
                      setPos (uKeep, newP);
                      List.app (fn h =>
                        if DynArray.sub (eAlive, edgeId h) then DynArray.update (hOrig, h, uKeep) else ())
                        vDelOut;
                      if DynArray.sub (hOrig, slot) = vDel then DynArray.update (hOrig, slot, uKeep) else ();
                      DynArray.update (vOut, uKeep, if DynArray.sub (hOrig, slot) = uKeep then slot else twinId slot);
                      DynArray.update (vOut, w0, if DynArray.sub (hOrig, slot) = w0 then slot else twinId slot);
                      DynArray.update (vOut, vDel, ~1)
                    end
                end
            end

          fun canMutFlip (e : int) : bool =
            if not (DynArray.sub (eAlive, e)) orelse DynArray.sub (eFeature, e) then false
            else
              let
                val h0 = 2 * e
                val h1 = 2 * e + 1
                val f0 = DynArray.sub (hFace, h0)
                val f1 = DynArray.sub (hFace, h1)
              in
                if f0 < 0 orelse f1 < 0 orelse f0 = f1 then false
                else
                  let
                    val u = DynArray.sub (hOrig, h0)
                    val v = DynArray.sub (hOrig, h1)
                    val w0 = DynArray.sub (hOrig, DynArray.sub (hPrev, h0))
                    val w1 = DynArray.sub (hOrig, DynArray.sub (hPrev, h1))
                  in
                    if w0 = w1 orelse hasEdgeBetween (w0, w1) then false
                    else
                      let
                        val targetU = if isBoundaryVert u then 4 else 6
                        val targetV = if isBoundaryVert v then 4 else 6
                        val targetW0 = if isBoundaryVert w0 then 4 else 6
                        val targetW1 = if isBoundaryVert w1 then 4 else 6
                        val dU = vertValence u
                        val dV = vertValence v
                        val dW0 = vertValence w0
                        val dW1 = vertValence w1
                        val devBefore =
                          Int.abs (dU - targetU) + Int.abs (dV - targetV)
                          + Int.abs (dW0 - targetW0) + Int.abs (dW1 - targetW1)
                        val devAfter =
                          Int.abs (dU - 1 - targetU) + Int.abs (dV - 1 - targetV)
                          + Int.abs (dW0 + 1 - targetW0) + Int.abs (dW1 + 1 - targetW1)
                      in
                        if devAfter >= devBefore then false
                        else
                          let
                            val pu = getPos u
                            val pv = getPos v
                            val pw0 = getPos w0
                            val pw1 = getPos w1
                            val (nOld0, _) = triUnitCross (pu, pv, pw0)
                            val (nOld1, _) = triUnitCross (pv, pu, pw1)
                            val (nNew0, sinNew0) = triUnitCross (pw0, pw1, pv)
                            val (nNew1, sinNew1) = triUnitCross (pw1, pw0, pu)
                          in
                            sinNew0 > 1.0e~24
                            andalso sinNew1 > 1.0e~24
                            andalso Geom3d.dot3 (nOld0, nNew0) > 0.0
                            andalso Geom3d.dot3 (nOld1, nNew0) > 0.0
                            andalso Geom3d.dot3 (nOld0, nNew1) > 0.0
                            andalso Geom3d.dot3 (nOld1, nNew1) > 0.0
                          end
                      end
                  end
              end

          fun mutFlipEdge (e : int) : unit =
            let
              val h0 = 2 * e
              val h1 = 2 * e + 1
              val f0 = DynArray.sub (hFace, h0)
              val f1 = DynArray.sub (hFace, h1)
              val u = DynArray.sub (hOrig, h0)
              val v = DynArray.sub (hOrig, h1)
              val h0n = DynArray.sub (hNext, h0)
              val h0p = DynArray.sub (hPrev, h0)
              val h1n = DynArray.sub (hNext, h1)
              val h1p = DynArray.sub (hPrev, h1)
              val w0 = DynArray.sub (hOrig, h0p)
              val w1 = DynArray.sub (hOrig, h1p)
            in
              DynArray.update (hOrig, h0, w0);
              setTri (f0, h0, h1p, h0n);
              DynArray.update (hOrig, h1, w1);
              setTri (f1, h1, h0p, h1n);
              if DynArray.sub (vOut, u) = h0 then DynArray.update (vOut, u, h1n) else ();
              if DynArray.sub (vOut, v) = h1 then DynArray.update (vOut, v, h0n) else ()
            end

          val lTarget = #targetEdgeLength opts
          val lHigh = (4.0 / 3.0) * lTarget
          val lLow = (4.0 / 5.0) * lTarget

          fun passSplit () =
            let
              val nInit = DynArray.length eAlive
              val maxVerts = #maxVertices MeshLimits.default
              val maxTris = #maxTriangles MeshLimits.default
              val maxNew = Int.min (nInit * 8 + 1024, 500000)
              fun loop (e, splits) =
                if e >= DynArray.length eAlive orelse splits >= maxNew then ()
                else
                  if DynArray.sub (eAlive, e) andalso edgeLength e > lHigh then
                    (if DynArray.length vAlive + 1 > maxVerts
                        orelse DynArray.length fAlive + 2 > maxTris
                     then
                       MeshError.fail (MeshError.LimitExceeded, "REMESH_LIMIT_EXCEEDED",
                         "remeshIsotropic exceeded MeshLimits.default during edge splitting")
                     else ();
                     mutSplitEdge e;
                     loop (e + 1, splits + 1))
                  else
                    loop (e + 1, splits)
            in
              loop (0, 0)
            end

          fun passCollapse () =
            let
              val nE = DynArray.length eAlive
              fun loop e =
                if e >= nE then ()
                else
                  (if DynArray.sub (eAlive, e) andalso edgeLength e < lLow then
                     case canMutCollapse e of
                       NONE => ()
                     | SOME (uKeep, vDel, newP) => mutCollapseEdge (e, uKeep, vDel, newP, lHigh)
                   else ();
                   loop (e + 1))
            in
              loop 0
            end

          fun passFlip () =
            let
              val nE = DynArray.length eAlive
              fun loop e =
                if e >= nE then ()
                else
                  (if canMutFlip e then mutFlipEdge e else ();
                   loop (e + 1))
            in
              loop 0
            end

          fun passRelax () =
            let
              val nV = DynArray.length vAlive
              val newPs = Array.tabulate (nV, fn v =>
                if DynArray.sub (vAlive, v) then getPos v else Geom3d.origin3)
              fun relaxV v =
                if v >= nV then ()
                else if not (DynArray.sub (vAlive, v)) then relaxV (v + 1)
                else
                  let
                    val (isBnd, fCnt, featNbs) = vertFeatureStats v
                  in
                    if isBnd andalso #preserveBoundary opts then relaxV (v + 1)
                    else if fCnt = 1 orelse fCnt >= 3 then relaxV (v + 1)
                    else if fCnt = 2 then
                      (case featNbs of
                         [a, b] =>
                           let
                             val pv = getPos v
                             val pa = getPos a
                             val pb = getPos b
                             val tang = Geom3d.normalize3 (Geom3d.diff3 (pb, pa))
                             val mid = Geom3d.lerp3 (pa, pb, 0.5)
                             val disp = Geom3d.diff3 (mid, pv)
                             val proj = Geom3d.scale3 (0.5 * Geom3d.dot3 (disp, tang), tang)
                           in
                             Array.update (newPs, v, Geom3d.add3 (pv, proj))
                           end
                       | _ => ();
                       relaxV (v + 1))
                    else
                      let
                        val outs = vertOutgoing v
                      in
                        case outs of
                          [] => relaxV (v + 1)
                        | _ =>
                            let
                              val pv = getPos v
                              val areaFloor = 1.0e~12 * lTarget * lTarget
                              val (nx, ny, nz, qx, qy, qz, wSum) =
                                List.foldl (fn (h, (ax, ay, az, bx, by, bz, ws)) =>
                                  let
                                    val nb = DynArray.sub (hOrig, twinId h)
                                    val pnb = getPos nb
                                    val f = DynArray.sub (hFace, h)
                                    val (fnx, fny, fnz, w) =
                                      if f >= 0 then
                                        let
                                          val fnrm = faceNormalRaw f
                                          val area = 0.5 * Geom3d.norm3 fnrm
                                        in
                                          (#dx fnrm, #dy fnrm, #dz fnrm, Real.max (area, areaFloor))
                                        end
                                      else (0.0, 0.0, 0.0, areaFloor)
                                  in
                                    (ax + fnx, ay + fny, az + fnz,
                                     bx + w * #x pnb, by + w * #y pnb, bz + w * #z pnb,
                                     ws + w)
                                  end) (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0) outs
                              val nrm = Geom3d.normalize3 {dx = nx, dy = ny, dz = nz}
                              val qAvg = {x = qx / wSum, y = qy / wSum, z = qz / wSum}
                              val disp = Geom3d.diff3 (qAvg, pv)
                              val tangDisp = Geom3d.subVec3 (disp, Geom3d.scale3 (Geom3d.dot3 (disp, nrm), nrm))
                              val cand = Geom3d.add3 (pv, Geom3d.scale3 (0.5, tangDisp))
                              val ok =
                                List.all (fn h =>
                                  let val f = DynArray.sub (hFace, h)
                                  in
                                    if f < 0 then true
                                    else
                                      let
                                        val h1 = DynArray.sub (hNext, h)
                                        val h2 = DynArray.sub (hNext, h1)
                                        val p1 = getPos (DynArray.sub (hOrig, h1))
                                        val p2 = getPos (DynArray.sub (hOrig, h2))
                                        val (nOld, oldSinSq) = triUnitCross (pv, p1, p2)
                                        val (nNew, newSinSq) = triUnitCross (cand, p1, p2)
                                      in
                                        if oldSinSq <= 1.0e~24 then true
                                        else newSinSq > 1.0e~24 andalso Geom3d.dot3 (nOld, nNew) > 0.0
                                      end
                                  end) outs
                            in
                              if ok then Array.update (newPs, v, cand) else ();
                              relaxV (v + 1)
                            end
                      end
                  end
              val () = relaxV 0
              fun applyV v =
                if v >= nV then ()
                else (if DynArray.sub (vAlive, v) then setPos (v, Array.sub (newPs, v)) else ();
                      applyV (v + 1))
            in
              applyV 0
            end

          fun passReproject () =
            case bvhOpt of
              NONE => ()
            | SOME bvh =>
                let
                  val nV = DynArray.length vAlive
                  fun projV v =
                    if v >= nV then ()
                    else if not (DynArray.sub (vAlive, v)) then projV (v + 1)
                    else
                      let
                        val (isBnd, fCnt, _) = vertFeatureStats v
                      in
                        if (isBnd andalso #preserveBoundary opts) orelse fCnt > 0 then projV (v + 1)
                        else
                          (case MeshBvh.closestPoint (bvh, getPos v) of
                             SOME hit => setPos (v, #point hit)
                           | NONE => ();
                           projV (v + 1))
                      end
                in
                  projV 0
                end

          fun iterate k =
            if k >= #iterations opts then ()
            else (
              passSplit ();
              passCollapse ();
              passFlip ();
              passRelax ();
              passReproject ();
              iterate (k + 1)
            )
          val () = iterate 0

          (* Compact MutHE to Mesh.t *)
          val nV = DynArray.length vAlive
          val nF = DynArray.length fAlive
          val vMap = Array.array (nV, ~1)
          val outV = ref 0
          val () =
            let
              fun scanF f =
                if f >= nF then ()
                else
                  (if DynArray.sub (fAlive, f) then
                     let
                       val h0 = DynArray.sub (fEdge, f)
                       val h1 = DynArray.sub (hNext, h0)
                       val h2 = DynArray.sub (hNext, h1)
                       fun mark h =
                         let val v = DynArray.sub (hOrig, h)
                         in
                           if Array.sub (vMap, v) < 0 then
                             (Array.update (vMap, v, !outV); outV := !outV + 1)
                           else ()
                         end
                     in
                       mark h0; mark h1; mark h2
                     end
                   else ();
                   scanF (f + 1))
            in
              scanF 0
            end

          val outPosArr = RealArray.array (3 * (!outV), 0.0)
          val () =
            let
              fun fillV v =
                if v >= nV then ()
                else
                  let val nv = Array.sub (vMap, v)
                  in
                    if nv >= 0 then setPtInArr (outPosArr, nv, getPos v) else ();
                    fillV (v + 1)
                  end
            in
              fillV 0
            end

          val outTriDyn = DynArray.new (3 * nF, 0)
          val () =
            let
              fun fillF f =
                if f >= nF then ()
                else
                  (if DynArray.sub (fAlive, f) then
                     let
                       val h0 = DynArray.sub (fEdge, f)
                       val h1 = DynArray.sub (hNext, h0)
                       val h2 = DynArray.sub (hNext, h1)
                     in
                       DynArray.push (outTriDyn, Array.sub (vMap, DynArray.sub (hOrig, h0)));
                       DynArray.push (outTriDyn, Array.sub (vMap, DynArray.sub (hOrig, h1)));
                       DynArray.push (outTriDyn, Array.sub (vMap, DynArray.sub (hOrig, h2)))
                     end
                   else ();
                   fillF (f + 1))
            in
              fillF 0
            end

          val outMesh =
            Mesh.fromRaw {
              name = Mesh.name m,
              positions = RealArray.vector outPosArr,
              indices = DynArray.toVector outTriDyn,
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
        in
          maybeRecomputeNormals (m, outMesh)
        end
    end

  (* ======================================================================== *)
  (* 4. Surface Smoothing (`smooth`)                                          *)
  (* ======================================================================== *)

  fun buildGraphAdjacency (m : Mesh.t) =
    let
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val idxs = Mesh.indices m
      val edgeCounts : int ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tCount))
      val edgeList = DynArray.new (Int.max (16, 3 * tCount), (0, 0))
      val vTris = Array.array (vCount, [] : int list)
      fun addE (a, b) =
        if a = b then ()
        else
          let val key = orderedPair (a, b)
          in
            case IntPairTable.find (edgeCounts, key) of
              NONE => (IntPairTable.insert (edgeCounts, key, ref 1); DynArray.push (edgeList, key))
            | SOME r => r := !r + 1
          end
      fun scanT f =
        if f >= tCount then ()
        else
          let
            val a = Vector.sub (idxs, 3 * f)
            val b = Vector.sub (idxs, 3 * f + 1)
            val c = Vector.sub (idxs, 3 * f + 2)
          in
            Array.update (vTris, a, f :: Array.sub (vTris, a));
            if b <> a then Array.update (vTris, b, f :: Array.sub (vTris, b)) else ();
            if c <> a andalso c <> b then Array.update (vTris, c, f :: Array.sub (vTris, c)) else ();
            addE (a, b); addE (b, c); addE (c, a);
            scanT (f + 1)
          end
      val () = scanT 0

      val nbs = Array.array (vCount, [] : int list)
      val bndNbs = Array.array (vCount, [] : int list)
      val isBnd = Array.array (vCount, false)
      val nEdges = DynArray.length edgeList
      fun collectE i =
        if i >= nEdges then ()
        else
          let
            val (u, v) = DynArray.sub (edgeList, i)
            val cnt = !(IntPairTable.lookup (edgeCounts, (u, v)))
          in
            Array.update (nbs, u, v :: Array.sub (nbs, u));
            Array.update (nbs, v, u :: Array.sub (nbs, v));
            if cnt = 1 then
              (Array.update (isBnd, u, true);
               Array.update (isBnd, v, true);
               Array.update (bndNbs, u, v :: Array.sub (bndNbs, u));
               Array.update (bndNbs, v, u :: Array.sub (bndNbs, v)))
            else ();
            collectE (i + 1)
          end
      val () = collectE 0
    in
      {nbs = nbs, bndNbs = bndNbs, isBnd = isBnd, vTris = vTris}
    end

  fun uniformStep (posArr : RealArray.array, vCount : int, nbs : int list array,
                   bndNbs : int list array, isBnd : bool array,
                   lambda : real, preserveBoundary : bool) : unit =
    let
      val nextPos = RealArray.array (3 * vCount, 0.0)
      fun step v =
        if v >= vCount then ()
        else
          let
            val pv = ptFromArr (posArr, v)
            val useNbs =
              if Array.sub (isBnd, v) then
                if preserveBoundary then [] else Array.sub (bndNbs, v)
              else Array.sub (nbs, v)
          in
            (case useNbs of
               [] => setPtInArr (nextPos, v, pv)
             | ns =>
                 let
                   val deg = Real.fromInt (List.length ns)
                   val (sx, sy, sz) =
                     List.foldl (fn (nb, (ax, ay, az)) =>
                       let val pn = ptFromArr (posArr, nb)
                       in (ax + #x pn, ay + #y pn, az + #z pn) end) (0.0, 0.0, 0.0) ns
                   val lx = sx / deg - #x pv
                   val ly = sy / deg - #y pv
                   val lz = sz / deg - #z pv
                 in
                   setPtInArr (nextPos, v, {
                     x = #x pv + lambda * lx,
                     y = #y pv + lambda * ly,
                     z = #z pv + lambda * lz
                   })
                 end);
            step (v + 1)
          end
      val () = step 0
      fun copyBack i =
        if i >= 3 * vCount then ()
        else (RealArray.update (posArr, i, RealArray.sub (nextPos, i)); copyBack (i + 1))
    in
      copyBack 0
    end

  (* Computes clamped half-cotangent weights per undirected edge `(u, v)` and vertex areas *)
  fun assembleCotangentWeights (posArr : RealArray.array, idxs : int vector, vCount : int, tCount : int) =
    let
      val edgeWeights : real ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tCount))
      val edgeList = DynArray.new (Int.max (16, 3 * tCount), (0, 0))
      val areas = RealArray.array (vCount, 0.0)

      fun addWeight (a, b, w) =
        if a = b then ()
        else
          let val key = orderedPair (a, b)
          in
            case IntPairTable.find (edgeWeights, key) of
              NONE => (IntPairTable.insert (edgeWeights, key, ref w); DynArray.push (edgeList, key))
            | SOME r => r := !r + w
          end

      fun triCot (pOpp : Geom3d.point3, pA : Geom3d.point3, pB : Geom3d.point3) : real =
        let
          val u = Geom3d.diff3 (pA, pOpp)
          val v = Geom3d.diff3 (pB, pOpp)
          val scaleSq = Real.max (Geom3d.normSq3 u, Geom3d.normSq3 v)
          val crossLen = Geom3d.norm3 (Geom3d.cross3 (u, v))
        in
          if scaleSq <= 0.0 orelse crossLen <= 1.0e~15 * scaleSq then 0.0
          else clampReal (0.0, 1.0e8, Geom3d.dot3 (u, v) / crossLen)
        end

      fun scanT f =
        if f >= tCount then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
          in
            if i0 = i1 orelse i1 = i2 orelse i2 = i0 then scanT (f + 1)
            else
              let
                val p0 = ptFromArr (posArr, i0)
                val p1 = ptFromArr (posArr, i1)
                val p2 = ptFromArr (posArr, i2)
                val area = Geom3d.triangleArea3 (p0, p1, p2)
                val thirdA = area / 3.0
                val c01 = 0.5 * triCot (p2, p0, p1)
                val c12 = 0.5 * triCot (p0, p1, p2)
                val c20 = 0.5 * triCot (p1, p2, p0)
              in
                RealArray.update (areas, i0, RealArray.sub (areas, i0) + thirdA);
                RealArray.update (areas, i1, RealArray.sub (areas, i1) + thirdA);
                RealArray.update (areas, i2, RealArray.sub (areas, i2) + thirdA);
                addWeight (i0, i1, c01);
                addWeight (i1, i2, c12);
                addWeight (i2, i0, c20);
                scanT (f + 1)
              end
          end
      val () = scanT 0
    in
      (edgeWeights, edgeList, areas)
    end

  fun cotangentStep (posArr : RealArray.array, idxs : int vector, vCount : int, tCount : int,
                     isBnd : bool array, lambda : real, preserveBoundary : bool) : unit =
    let
      val (edgeWeights, edgeList, _) = assembleCotangentWeights (posArr, idxs, vCount, tCount)
      val wSum = RealArray.array (vCount, 0.0)
      val dispX = RealArray.array (vCount, 0.0)
      val dispY = RealArray.array (vCount, 0.0)
      val dispZ = RealArray.array (vCount, 0.0)
      val nEdges = DynArray.length edgeList
      fun accum i =
        if i >= nEdges then ()
        else
          let
            val (u, v) = DynArray.sub (edgeList, i)
            val w = !(IntPairTable.lookup (edgeWeights, (u, v)))
          in
            if w > 0.0 then
              let
                val pu = ptFromArr (posArr, u)
                val pv = ptFromArr (posArr, v)
                val dx = #x pv - #x pu
                val dy = #y pv - #y pu
                val dz = #z pv - #z pu
              in
                RealArray.update (wSum, u, RealArray.sub (wSum, u) + w);
                RealArray.update (dispX, u, RealArray.sub (dispX, u) + w * dx);
                RealArray.update (dispY, u, RealArray.sub (dispY, u) + w * dy);
                RealArray.update (dispZ, u, RealArray.sub (dispZ, u) + w * dz);
                RealArray.update (wSum, v, RealArray.sub (wSum, v) + w);
                RealArray.update (dispX, v, RealArray.sub (dispX, v) - w * dx);
                RealArray.update (dispY, v, RealArray.sub (dispY, v) - w * dy);
                RealArray.update (dispZ, v, RealArray.sub (dispZ, v) - w * dz)
              end
            else ();
            accum (i + 1)
          end
      val () = accum 0

      fun applyV v =
        if v >= vCount then ()
        else if preserveBoundary andalso Array.sub (isBnd, v) then applyV (v + 1)
        else
          let val ws = RealArray.sub (wSum, v)
          in
            if ws > 1.0e~15 then
              let val pv = ptFromArr (posArr, v)
              in
                setPtInArr (posArr, v, {
                  x = #x pv + lambda * (RealArray.sub (dispX, v) / ws),
                  y = #y pv + lambda * (RealArray.sub (dispY, v) / ws),
                  z = #z pv + lambda * (RealArray.sub (dispZ, v) / ws)
                })
              end
            else ();
            applyV (v + 1)
          end
    in
      applyV 0
    end

  fun implicitStep (posArr : RealArray.array, idxs : int vector, vCount : int, tCount : int,
                    dt : real) : unit =
    let
      val (edgeWeights, edgeList, areas) = assembleCotangentWeights (posArr, idxs, vCount, tCount)
      val diagL = RealArray.array (vCount, 0.0)
      val nEdges = DynArray.length edgeList
      val entries = ref ([] : (int * int * real) list)
      fun collectOff i =
        if i >= nEdges then ()
        else
          let
            val (u, v) = DynArray.sub (edgeList, i)
            val w = !(IntPairTable.lookup (edgeWeights, (u, v)))
          in
            if w > 0.0 then
              (RealArray.update (diagL, u, RealArray.sub (diagL, u) + w);
               RealArray.update (diagL, v, RealArray.sub (diagL, v) + w);
               entries := (u, v, ~(dt * w)) :: (v, u, ~(dt * w)) :: !entries)
            else ();
            collectOff (i + 1)
          end
      val () = collectOff 0
      val fallbackArea =
        let
          fun lp (v, acc, cnt) =
            if v >= vCount then
              if cnt > 0 then 1.0e~12 * (acc / Real.fromInt cnt) else 1.0
            else
              let val a = RealArray.sub (areas, v)
              in if a > 0.0 then lp (v + 1, acc + a, cnt + 1) else lp (v + 1, acc, cnt) end
        in lp (0, 0.0, 0) end
      val mDiag = Vector.tabulate (vCount, fn v => Real.max (fallbackArea, RealArray.sub (areas, v)))
      fun addDiags v =
        if v >= vCount then ()
        else
          (entries := (v, v, Vector.sub (mDiag, v) + dt * RealArray.sub (diagL, v)) :: !entries;
           addDiags (v + 1))
      val () = addDiags 0
      val sysMat = SparseMat.fromTriplets TensorDtype.f64 {
        rows = vCount,
        cols = vCount,
        entries = !entries
      }
      val rhsX = Tensor.fromRealVector ([vCount], RealVector.tabulate (vCount, fn v => Vector.sub (mDiag, v) * RealArray.sub (posArr, 3 * v)))
      val rhsY = Tensor.fromRealVector ([vCount], RealVector.tabulate (vCount, fn v => Vector.sub (mDiag, v) * RealArray.sub (posArr, 3 * v + 1)))
      val rhsZ = Tensor.fromRealVector ([vCount], RealVector.tabulate (vCount, fn v => Vector.sub (mDiag, v) * RealArray.sub (posArr, 3 * v + 2)))
      val fac = SparseDirect.factorize SparseDirect.defaultOptions sysMat
                handle SparseError.SparseError {message, ...} =>
                  MeshError.fail (MeshError.Convergence, "REMESH_IMPLICIT_SINGULAR", message)
      val solX = Tensor.toRealVector (SparseDirect.solveWith (fac, rhsX))
                 handle SparseError.SparseError {message, ...} =>
                   MeshError.fail (MeshError.Convergence, "REMESH_IMPLICIT_SINGULAR", message)
      val solY = Tensor.toRealVector (SparseDirect.solveWith (fac, rhsY))
                 handle SparseError.SparseError {message, ...} =>
                   MeshError.fail (MeshError.Convergence, "REMESH_IMPLICIT_SINGULAR", message)
      val solZ = Tensor.toRealVector (SparseDirect.solveWith (fac, rhsZ))
                 handle SparseError.SparseError {message, ...} =>
                   MeshError.fail (MeshError.Convergence, "REMESH_IMPLICIT_SINGULAR", message)
      fun writeBack v =
        if v >= vCount then ()
        else
          (RealArray.update (posArr, 3 * v, RealVector.sub (solX, v));
           RealArray.update (posArr, 3 * v + 1, RealVector.sub (solY, v));
           RealArray.update (posArr, 3 * v + 2, RealVector.sub (solZ, v));
           writeBack (v + 1))
    in
      writeBack 0
    end

  fun bilateralStep (posArr : RealArray.array, idxs : int vector, vCount : int, tCount : int,
                     nbs : int list array, sigmaC : real, sigmaS : real) : unit =
    let
      (* Compute area-weighted unit vertex normals *)
      val nxArr = RealArray.array (vCount, 0.0)
      val nyArr = RealArray.array (vCount, 0.0)
      val nzArr = RealArray.array (vCount, 0.0)
      fun accumNorms f =
        if f >= tCount then ()
        else
          let
            val a = Vector.sub (idxs, 3 * f)
            val b = Vector.sub (idxs, 3 * f + 1)
            val c = Vector.sub (idxs, 3 * f + 2)
            val fnrm = Geom3d.triangleNormal3 (ptFromArr (posArr, a), ptFromArr (posArr, b), ptFromArr (posArr, c))
            fun addV v = (
              RealArray.update (nxArr, v, RealArray.sub (nxArr, v) + #dx fnrm);
              RealArray.update (nyArr, v, RealArray.sub (nyArr, v) + #dy fnrm);
              RealArray.update (nzArr, v, RealArray.sub (nzArr, v) + #dz fnrm)
            )
          in
            addV a; addV b; addV c;
            accumNorms (f + 1)
          end
      val () = accumNorms 0

      val rad = 2.0 * sigmaC

      val seen = Array.array (vCount, ~1)
      val bfsQ = DynArray.new (64, 0)
      val nextPos = RealArray.array (3 * vCount, 0.0)

      fun filterVert v =
        if v >= vCount then ()
        else
          let
            val pv = ptFromArr (posArr, v)
            val nv = Geom3d.normalize3 {
              dx = RealArray.sub (nxArr, v),
              dy = RealArray.sub (nyArr, v),
              dz = RealArray.sub (nzArr, v)
            }
          in
            if Real.== (Geom3d.normSq3 nv, 0.0) then
              setPtInArr (nextPos, v, pv)
            else
              let
                val () = DynArray.clear bfsQ
                val () = Array.update (seen, v, v)
                val () = List.app (fn nb =>
                  if Array.sub (seen, nb) <> v then
                    (Array.update (seen, nb, v); DynArray.push (bfsQ, nb))
                  else ()) (Array.sub (nbs, v))
                val maxNeighbors = 128
                fun expand head =
                  if head >= DynArray.length bfsQ orelse DynArray.length bfsQ >= maxNeighbors then ()
                  else
                    let
                      val cur = DynArray.sub (bfsQ, head)
                      val d = Geom3d.diff3 (ptFromArr (posArr, cur), pv)
                    in
                      if Geom3d.norm3 d <= rad then
                        List.app (fn nb =>
                          if Array.sub (seen, nb) <> v andalso DynArray.length bfsQ < maxNeighbors then
                            let val dn = Geom3d.diff3 (ptFromArr (posArr, nb), pv)
                            in
                              if Geom3d.norm3 dn <= rad then
                                (Array.update (seen, nb, v); DynArray.push (bfsQ, nb))
                              else ()
                            end
                          else ()) (Array.sub (nbs, cur))
                      else ();
                      expand (head + 1)
                    end
                val () = expand 0
                val nFound = DynArray.length bfsQ
                fun accum (i, sum, normW) =
                  if i >= nFound then (sum, normW)
                  else
                    let
                      val q = DynArray.sub (bfsQ, i)
                      val diff = Geom3d.diff3 (ptFromArr (posArr, q), pv)
                      val rc = Geom3d.norm3 diff / sigmaC
                      val h = Geom3d.dot3 (nv, diff)
                      val rs = h / sigmaS
                      val wc = Math.exp (~0.5 * rc * rc)
                      val ws = Math.exp (~0.5 * rs * rs)
                      val w = wc * ws
                    in
                      accum (i + 1, sum + w * h, normW + w)
                    end
                val (sumVal, normVal) = accum (0, 0.0, 0.0)
              in
                if normVal > 0.0 then
                  setPtInArr (nextPos, v, Geom3d.add3 (pv, Geom3d.scale3 (sumVal / normVal, nv)))
                else
                  setPtInArr (nextPos, v, pv)
              end;
            filterVert (v + 1)
          end
      val () = filterVert 0
      fun copyBack i =
        if i >= 3 * vCount then ()
        else (RealArray.update (posArr, i, RealArray.sub (nextPos, i)); copyBack (i + 1))
    in
      copyBack 0
    end

  fun smooth (mode : smooth_mode) (m : Mesh.t) : Mesh.t =
    let
      val () = Mesh.validate m
      val iters =
        case mode of
          LaplacianUniform {lambda, iterations, ...} =>
            (checkFiniteReal ("REMESH_BAD_LAMBDA", "lambda", lambda);
             checkNonNegInt ("REMESH_NEG_ITERS", "iterations", iterations);
             iterations)
        | LaplacianCotangent {lambda, iterations, ...} =>
            (checkFiniteReal ("REMESH_BAD_LAMBDA", "lambda", lambda);
             checkNonNegInt ("REMESH_NEG_ITERS", "iterations", iterations);
             iterations)
        | Taubin {lambda, mu, iterations, ...} =>
            (checkFiniteReal ("REMESH_BAD_LAMBDA", "lambda", lambda);
             checkFiniteReal ("REMESH_BAD_MU", "mu", mu);
             checkNonNegInt ("REMESH_NEG_ITERS", "iterations", iterations);
             iterations)
        | ImplicitMeanCurvature {timeStep, iterations} =>
            (checkNonNegReal ("REMESH_BAD_TIMESTEP", "timeStep", timeStep);
             checkNonNegInt ("REMESH_NEG_ITERS", "iterations", iterations);
             iterations)
        | Bilateral {sigmaC, sigmaS, iterations} =>
            (checkPosReal ("REMESH_BAD_SIGMAC", "sigmaC", sigmaC);
             checkPosReal ("REMESH_BAD_SIGMAS", "sigmaS", sigmaS);
             checkNonNegInt ("REMESH_NEG_ITERS", "iterations", iterations);
             iterations)
    in
      if iters = 0 orelse Mesh.isEmpty m then m
      else
        let
          val raw = Mesh.toRaw m
          val vCount = Mesh.vertexCount m
          val tCount = Mesh.triangleCount m
          val idxs = #indices raw
          val posArr = RealArray.tabulate (3 * vCount, fn i => RealVector.sub (#positions raw, i))
          val adj = buildGraphAdjacency m
          fun run k =
            if k >= iters then ()
            else
              (case mode of
                 LaplacianUniform {lambda, preserveBoundary, ...} =>
                   uniformStep (posArr, vCount, #nbs adj, #bndNbs adj, #isBnd adj, lambda, preserveBoundary)
               | LaplacianCotangent {lambda, preserveBoundary, ...} =>
                   cotangentStep (posArr, idxs, vCount, tCount, #isBnd adj, lambda, preserveBoundary)
               | Taubin {lambda, mu, preserveBoundary, ...} =>
                   (uniformStep (posArr, vCount, #nbs adj, #bndNbs adj, #isBnd adj, lambda, preserveBoundary);
                    uniformStep (posArr, vCount, #nbs adj, #bndNbs adj, #isBnd adj, mu, preserveBoundary))
               | ImplicitMeanCurvature {timeStep, ...} =>
                   if timeStep > 0.0 then implicitStep (posArr, idxs, vCount, tCount, timeStep) else ()
               | Bilateral {sigmaC, sigmaS, ...} =>
                   bilateralStep (posArr, idxs, vCount, tCount, #nbs adj, sigmaC, sigmaS);
               run (k + 1))
          val () = run 0
          val outMesh =
            Mesh.fromRaw {
              name = #name raw,
              positions = RealArray.vector posArr,
              indices = #indices raw,
              normals = NONE,
              tangents = NONE,
              texcoords0 = #texcoords0 raw,
              texcoords1 = #texcoords1 raw,
              colors = #colors raw,
              joints = #joints raw,
              weights = #weights raw,
              materialIds = #materialIds raw,
              morphTargets = #morphTargets raw,
              customVertexAttrs = #customVertexAttrs raw,
              customFaceAttrs = #customFaceAttrs raw
            }
        in
          maybeRecomputeNormals (m, outMesh)
        end
    end
end
