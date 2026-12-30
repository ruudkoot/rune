(* 3D graph visualization supporting 3D Fruchterman-Reingold, 3D Stress
   Majorization, 3D Multilevel, and Spherical layouts lowered to Draw3d.scene3d
   with BspExactVector / DepthSortPainter / rasterizeZBuffer, Billboard3d
   labels, Tagged3d picking, and VizFigure.panel bridging (M19).

   Implements: GRAPH_VIZ_3D *)
structure GraphViz3d :> GRAPH_VIZ_3D =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d

  datatype algorithm =
      ForceFr3d
    | StressMajorization3d
    | Multilevel3d
    | Spherical3d

  type camera_config = {
    azimuthDeg : real,
    elevationDeg : real,
    distance : real,
    fovYDeg : real
  }

  datatype hit_target3d =
      HitNode3d of Graph.node_id
    | HitEdge3d of Graph.edge_id

  type compiled3d = {
    scene3d : Draw3d.scene3d,
    scene : Draw.scene,
    layout : GraphGeom.layout3d,
    viewBoxPt : G2.box,
    hits : (int * hit_target3d) vector
  }

  type ('n, 'e) diagram3d = {
    graph : ('n, 'e) Graph.t,
    algorithm : algorithm,
    hsr : Draw3d.hsr_mode,
    camera : camera_config,
    theme : GraphTheme.t,
    title : string,
    sizePt : real * real,
    nodeColor : (Graph.node_id * 'n -> Color.t) option,
    nodeRadius : (Graph.node_id * 'n -> real) option,
    nodeLabel : (Graph.node_id * 'n -> string option) option,
    edgeColor : (Graph.edge_id * 'e -> Color.t) option,
    edgeWidth : (Graph.edge_id * 'e -> real) option,
    seed : Word64.word,
    iterations : int,
    limits : GraphVizLimits.limits
  }

  val defaultCamera : camera_config = {
    azimuthDeg = 38.0,
    elevationDeg = 24.0,
    distance = 4.2,
    fovYDeg = 42.0
  }

  fun raiseInvalid (msg : string) : 'a =
    raise GraphError.GraphError {code = GraphError.InvalidArgument, message = msg}

  fun diagram3d (g : ('n, 'e) Graph.t) : ('n, 'e) diagram3d = {
    graph = g,
    algorithm = ForceFr3d,
    hsr = Draw3d.defaultHsr,
    camera = defaultCamera,
    theme = GraphTheme.publication,
    title = "",
    sizePt = (360.0, 260.0),
    nodeColor = NONE,
    nodeRadius = NONE,
    nodeLabel = NONE,
    edgeColor = NONE,
    edgeWidth = NONE,
    seed = 0w42,
    iterations = 120,
    limits = GraphVizLimits.defaultLimits
  }

  fun withAlgorithm alg (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = alg, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withHsr hsr (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = hsr, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withCamera cam (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = cam,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withTheme th (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = th, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withTitle t (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = t, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withSizePt sz (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = sz,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withNodeColor f (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = SOME f, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withNodeRadius f (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = SOME f, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withNodeLabel f (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = SOME f,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withEdgeColor f (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = SOME f, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withEdgeWidth f (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = SOME f, seed = #seed d,
    iterations = #iterations d, limits = #limits d
  }

  fun withSeed s (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = s,
    iterations = #iterations d, limits = #limits d
  }

  fun withIterations k (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = k, limits = #limits d
  }

  fun withLimits lim (d : ('n, 'e) diagram3d) : ('n, 'e) diagram3d = {
    graph = #graph d, algorithm = #algorithm d, hsr = #hsr d, camera = #camera d,
    theme = #theme d, title = #title d, sizePt = #sizePt d,
    nodeColor = #nodeColor d, nodeRadius = #nodeRadius d, nodeLabel = #nodeLabel d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, seed = #seed d,
    iterations = #iterations d, limits = lim
  }

  (* ---- 3D Layout Solvers ---- *)

  fun fibonacciSpherePoints (n : int) : G3.point3 array =
    if n <= 0 then Array.fromList []
    else if n = 1 then Array.fromList [G3.origin3]
    else
      let
        val goldenAngle = Math.pi * (3.0 - Math.sqrt 5.0)
      in
        Array.tabulate (n, fn i =>
          let
            val t = (Real.fromInt i + 0.5) / Real.fromInt n
            val y = 1.0 - 2.0 * t
            val r = Math.sqrt (Real.max (0.0, 1.0 - y * y))
            val th = goldenAngle * Real.fromInt i
          in
            G3.pt3 (r * Math.cos th, y, r * Math.sin th)
          end)
      end

  fun initSeededPositions (n : int, seed : Word64.word) : G3.point3 array =
    let
      val rngR = ref (Random.fromSeed seed)
      fun nextU () =
        let val (u, g') = Random.real (!rngR)
        in rngR := g'; u end
    in
      Array.tabulate (n, fn _ =>
        G3.pt3 ((nextU () - 0.5) * 2.0, (nextU () - 0.5) * 2.0, (nextU () - 0.5) * 2.0))
    end

  fun centerAndScale3d (pts : G3.point3 array, targetRadius : real) : unit =
    let
      val n = Array.length pts
    in
      if n = 0 then ()
      else
        let
          val (sx, sy, sz) = Array.foldl (fn (p : G3.point3, (ax, ay, az)) =>
            (ax + #x p, ay + #y p, az + #z p)) (0.0, 0.0, 0.0) pts
          val invN = 1.0 / Real.fromInt n
          val cx = sx * invN
          val cy = sy * invN
          val cz = sz * invN
          val maxR = Array.foldl (fn (p : G3.point3, m) =>
            let
              val dx = #x p - cx
              val dy = #y p - cy
              val dz = #z p - cz
              val r = Math.sqrt (dx * dx + dy * dy + dz * dz)
            in Real.max (m, r) end) 0.0 pts
          val s = if maxR <= 1.0e~9 then 1.0 else targetRadius / maxR
        in
          Array.modify (fn p : G3.point3 =>
            G3.pt3 ((#x p - cx) * s, (#y p - cy) * s, (#z p - cz) * s)) pts
        end
    end

  fun runFr3d (n : int, edges : (int * int) list, pts : G3.point3 array,
               iters : int, soft : real) : unit =
    if n <= 1 orelse iters <= 0 then ()
    else
      let
        val vol = 8.0
        val k = Math.pow (vol / Real.fromInt n, 1.0 / 3.0)
        val k2 = k * k
        val invK = 1.0 / Real.max (1.0e~6, k)
        val soft2 = soft * soft
        val dispX = Array.array (n, 0.0)
        val dispY = Array.array (n, 0.0)
        val dispZ = Array.array (n, 0.0)
        val maxI = Int.min (300, iters)

        fun stepIter it =
          if it >= maxI then ()
          else
            let
              val t = 0.45 * (1.0 - Real.fromInt it / Real.fromInt (Int.max (1, maxI))) + 0.01
              fun zero i =
                if i >= n then ()
                else (Array.update (dispX, i, 0.0);
                      Array.update (dispY, i, 0.0);
                      Array.update (dispZ, i, 0.0);
                      zero (i + 1))
              val () = zero 0

              (* Repulsion *)
              fun repI i =
                if i >= n then ()
                else
                  let
                    val pi = Array.sub (pts, i)
                    fun repJ j =
                      if j >= n then ()
                      else
                        let
                          val pj = Array.sub (pts, j)
                          val dx = #x pi - #x pj
                          val dy = #y pi - #y pj
                          val dz = #z pi - #z pj
                          val d2 = dx * dx + dy * dy + dz * dz + soft2
                          val scale = k2 / d2
                          val fx = dx * scale
                          val fy = dy * scale
                          val fz = dz * scale
                        in
                          Array.update (dispX, i, Array.sub (dispX, i) + fx);
                          Array.update (dispY, i, Array.sub (dispY, i) + fy);
                          Array.update (dispZ, i, Array.sub (dispZ, i) + fz);
                          Array.update (dispX, j, Array.sub (dispX, j) - fx);
                          Array.update (dispY, j, Array.sub (dispY, j) - fy);
                          Array.update (dispZ, j, Array.sub (dispZ, j) - fz);
                          repJ (j + 1)
                        end
                  in
                    repJ (i + 1);
                    repI (i + 1)
                  end
              val () = repI 0

              (* Attraction *)
              val () = List.app (fn (u, v) =>
                if u = v then ()
                else
                  let
                    val pu = Array.sub (pts, u)
                    val pv = Array.sub (pts, v)
                    val dx = #x pu - #x pv
                    val dy = #y pu - #y pv
                    val dz = #z pu - #z pv
                    val d = Math.sqrt (dx * dx + dy * dy + dz * dz + soft2)
                    val scale = d * invK
                    val fx = dx * scale
                    val fy = dy * scale
                    val fz = dz * scale
                  in
                    Array.update (dispX, u, Array.sub (dispX, u) - fx);
                    Array.update (dispY, u, Array.sub (dispY, u) - fy);
                    Array.update (dispZ, u, Array.sub (dispZ, u) - fz);
                    Array.update (dispX, v, Array.sub (dispX, v) + fx);
                    Array.update (dispY, v, Array.sub (dispY, v) + fy);
                    Array.update (dispZ, v, Array.sub (dispZ, v) + fz)
                  end) edges

              (* Weak central gravity + displacement integration *)
              fun updatePos i =
                if i >= n then ()
                else
                  let
                    val p = Array.sub (pts, i)
                    val dx = Array.sub (dispX, i) - 0.05 * (#x p)
                    val dy = Array.sub (dispY, i) - 0.05 * (#y p)
                    val dz = Array.sub (dispZ, i) - 0.05 * (#z p)
                    val m = Math.sqrt (dx * dx + dy * dy + dz * dz)
                    val s =
                      if not (Real.isFinite m) orelse m <= 1.0e~12 then 0.0
                      else Real.min (m, t) / m
                    val nx = #x p + dx * s
                    val ny = #y p + dy * s
                    val nz = #z p + dz * s
                  in
                    if Real.isFinite nx andalso Real.isFinite ny andalso Real.isFinite nz then
                      Array.update (pts, i, G3.pt3 (nx, ny, nz))
                    else ();
                    updatePos (i + 1)
                  end
              val () = updatePos 0
            in
              stepIter (it + 1)
            end
      in
        stepIter 0;
        centerAndScale3d (pts, 0.85)
      end

  fun bfsShortestDistances (csr : GraphCsr.t, n : int) : real array =
    let
      val vw = GraphCsr.undirectedView (GraphCsr.fullView csr)
      val dists = Array.array (n * n, 0.0)
      val q = Array.array (n, 0)
      val d = Array.array (n, ~1)
      val maxFinR = ref 1
      fun runFrom s =
        let
          fun clr i = if i >= n then () else (Array.update (d, i, ~1); clr (i + 1))
          val () = clr 0
          val () = Array.update (d, s, 0)
          val () = Array.update (q, 0, s)
          fun bfs (head, tail) =
            if head >= tail then ()
            else
              let
                val u = Array.sub (q, head)
                val du = Array.sub (d, u)
                val tailR = ref tail
                val () = GraphCsr.viewFoldOut (fn (v, _, _) =>
                  if Array.sub (d, v) < 0 then (
                    Array.update (d, v, du + 1);
                    if du + 1 > !maxFinR then maxFinR := du + 1 else ();
                    Array.update (q, !tailR, v);
                    tailR := !tailR + 1
                  ) else ()) () (vw, u)
              in
                bfs (head + 1, !tailR)
              end
          val () = bfs (0, 1)
          fun writeRow j =
            if j >= n then ()
            else
              let val dj = Array.sub (d, j)
              in
                Array.update (dists, s * n + j, if dj >= 0 then Real.fromInt dj else ~1.0);
                writeRow (j + 1)
              end
        in
          writeRow 0
        end
      fun loopS s = if s >= n then () else (runFrom s; loopS (s + 1))
      val () = loopS 0
      val disconn = Real.fromInt (!maxFinR + 2)
      val () = Array.modify (fn v => if v < 0.0 then disconn else v) dists
    in
      dists
    end

  fun runStress3d (csr : GraphCsr.t, n : int, pts : G3.point3 array,
                   iters : int, soft : real) : unit =
    if n <= 1 orelse iters <= 0 then ()
    else
      let
        val dists = bfsShortestDistances (csr, n)
        (* Build Laplacian matrix L_w with node 0 pinned via diag boost for SPD. *)
        val triplets = ref ([] : (int * int * real) list)
        fun addRows i =
          if i >= n then ()
          else
            let
              val rowSumR = ref 0.0
              fun addCols j =
                if j >= n then ()
                else
                  if i = j then addCols (j + 1)
                  else
                    let
                      val dij = Real.max (1.0, Array.sub (dists, i * n + j))
                      val wij = 1.0 / (dij * dij)
                    in
                      rowSumR := !rowSumR + wij;
                      triplets := (i, j, ~wij) :: !triplets;
                      addCols (j + 1)
                    end
              val () = addCols 0
              val diagVal = !rowSumR + (if i = 0 then 1.0e~2 else 1.0e~6)
            in
              triplets := (i, i, diagVal) :: !triplets;
              addRows (i + 1)
            end
        val () = addRows 0
        val mat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = !triplets}
        val dOpts = SparseKrylov.defaultOptions
        val cgOpts : SparseKrylov.options = {
          rtol = 1.0e~7, atol = 0.0, maxIter = Int.max (50, 2 * n),
          restart = #restart dOpts, outerK = #outerK dOpts,
          s = #s dOpts, ell = #ell dOpts, damp = #damp dOpts,
          btol = #btol dOpts, conlim = #conlim dOpts,
          precondSide = #precondSide dOpts, callback = NONE
        }
        val opMat = LinearOp.fromSparse mat
        val precond = SparsePrecond.build SparsePrecond.PrecondJacobi mat
        val maxSw = Int.min (40, iters)
        val soft2 = soft * soft

        fun sweep sw =
          if sw >= maxSw then ()
          else
            let
              val bx = Array.array (n, 0.0)
              val by = Array.array (n, 0.0)
              val bz = Array.array (n, 0.0)
              fun fillRhs i =
                if i >= n then ()
                else
                  let
                    val pi = Array.sub (pts, i)
                    val sx = ref 0.0
                    val sy = ref 0.0
                    val sz = ref 0.0
                    fun accJ j =
                      if j >= n then ()
                      else
                        if i = j then accJ (j + 1)
                        else
                          let
                            val pj = Array.sub (pts, j)
                            val dij = Real.max (1.0, Array.sub (dists, i * n + j))
                            val wij = 1.0 / (dij * dij)
                            val dx = #x pi - #x pj
                            val dy = #y pi - #y pj
                            val dz = #z pi - #z pj
                            val norm = Math.sqrt (dx * dx + dy * dy + dz * dz + soft2)
                            val coeff = wij * dij / norm
                          in
                            sx := !sx + coeff * dx;
                            sy := !sy + coeff * dy;
                            sz := !sz + coeff * dz;
                            accJ (j + 1)
                          end
                  in
                    accJ 0;
                    Array.update (bx, i, !sx);
                    Array.update (by, i, !sy);
                    Array.update (bz, i, !sz);
                    fillRhs (i + 1)
                  end
              val () = fillRhs 0
              val x0 = Tensor.fromVector TensorDtype.f64 ([n], Vector.tabulate (n, fn i => #x (Array.sub (pts, i))))
              val y0 = Tensor.fromVector TensorDtype.f64 ([n], Vector.tabulate (n, fn i => #y (Array.sub (pts, i))))
              val z0 = Tensor.fromVector TensorDtype.f64 ([n], Vector.tabulate (n, fn i => #z (Array.sub (pts, i))))
              val rx = Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
                a = opMat, b = Tensor.fromVector TensorDtype.f64 ([n], Array.vector bx),
                x0 = SOME x0, precond = SOME precond
              }))
              val ry = Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
                a = opMat, b = Tensor.fromVector TensorDtype.f64 ([n], Array.vector by),
                x0 = SOME y0, precond = SOME precond
              }))
              val rz = Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
                a = opMat, b = Tensor.fromVector TensorDtype.f64 ([n], Array.vector bz),
                x0 = SOME z0, precond = SOME precond
              }))
              fun upd i =
                if i >= n then ()
                else
                  let
                    val nx = Vector.sub (rx, i)
                    val ny = Vector.sub (ry, i)
                    val nz = Vector.sub (rz, i)
                  in
                    if Real.isFinite nx andalso Real.isFinite ny andalso Real.isFinite nz then
                      Array.update (pts, i, G3.pt3 (nx, ny, nz))
                    else ();
                    upd (i + 1)
                  end
            in
              upd 0;
              sweep (sw + 1)
            end
      in
        sweep 0;
        centerAndScale3d (pts, 0.85)
      end

  fun runMultilevel3d (csr : GraphCsr.t, n : int, edges : (int * int) list,
                       seed : Word64.word, iters : int, soft : real) : G3.point3 array =
    if n <= 32 then
      let val pts = initSeededPositions (n, seed)
      in runFr3d (n, edges, pts, iters, soft); pts end
    else
      let
        val vw = GraphCsr.undirectedView (GraphCsr.fullView csr)
        val cOpts : GraphCommunity.coarsen_options = {
          strategy = GraphCommunity.HeavyEdgeMatching,
          targetNodes = 16,
          maxLevels = 8,
          minRatio = 0.85,
          weighted = false
        }
        val (hier, csrs) = GraphCommunity.coarsen cOpts vw
        val levels = GraphHierarchy.coarseningLevels hier
        (* Coarsen returns [fine, ..., coarsest] or [coarsest]; build from coarsest. *)
        val chain = List.rev csrs
      in
        case chain of
          [] =>
            let val pts = initSeededPositions (n, seed)
            in runFr3d (n, edges, pts, iters, soft); pts end
        | coarsest :: _ =>
            let
              val nc = GraphCsr.nodeCount coarsest
              val cEdges = List.tabulate (GraphCsr.edgeCount coarsest, fn e =>
                GraphCsr.edgeEndpoints (coarsest, e))
              val cPts = initSeededPositions (nc, seed)
              val coarseIters = if iters <= 0 then 0 else Int.min (iters, Int.max (1, iters div 2))
              val () = runFr3d (nc, cEdges, cPts, coarseIters, soft)
              val pts = initSeededPositions (n, seed)
              fun mapToCoarsest u =
                List.foldl (fn (lvl, cur) =>
                  let val f2c = #fineToCoarse lvl
                  in
                    if cur >= 0 andalso cur < Vector.length f2c then Vector.sub (f2c, cur)
                    else cur
                  end) u levels
              (* Prolongate coarse positions via coarsening hierarchy with small perturbation and refine *)
              val () =
                if nc > 0 then
                  Array.modifyi (fn (i, p) =>
                    let
                      val ci0 = mapToCoarsest i
                      val ci = if ci0 >= 0 andalso ci0 < nc then ci0 else i mod nc
                      val cp = Array.sub (cPts, ci)
                    in G3.pt3 (#x cp + 0.08 * #x p, #y cp + 0.08 * #y p, #z cp + 0.08 * #z p) end) pts
                else ()
            in
              runFr3d (n, edges, pts, iters, soft);
              pts
            end
      end

  fun runSpherical3d (csr : GraphCsr.t, n : int, edges : (int * int) list,
                      iters : int, soft : real) : G3.point3 array =
    let
      val pts = fibonacciSpherePoints n
      val _ = csr
      val maxIt = Int.min (25, iters div 4)
      val tmp = Array.array (n, G3.origin3)
      fun smooth it =
        if it >= maxIt orelse n <= 2 then ()
        else
          let
            fun copy i = if i >= n then () else (Array.update (tmp, i, Array.sub (pts, i)); copy (i + 1))
            val () = copy 0
            val sumX = Array.array (n, 0.0)
            val sumY = Array.array (n, 0.0)
            val sumZ = Array.array (n, 0.0)
            val deg = Array.array (n, 0)
            val () = List.app (fn (u, v) =>
              if u = v then ()
              else
                let
                  val pu = Array.sub (tmp, u)
                  val pv = Array.sub (tmp, v)
                in
                  Array.update (sumX, u, Array.sub (sumX, u) + #x pv);
                  Array.update (sumY, u, Array.sub (sumY, u) + #y pv);
                  Array.update (sumZ, u, Array.sub (sumZ, u) + #z pv);
                  Array.update (deg, u, Array.sub (deg, u) + 1);
                  Array.update (sumX, v, Array.sub (sumX, v) + #x pu);
                  Array.update (sumY, v, Array.sub (sumY, v) + #y pu);
                  Array.update (sumZ, v, Array.sub (sumZ, v) + #z pu);
                  Array.update (deg, v, Array.sub (deg, v) + 1)
                end) edges
            fun project i =
              if i >= n then ()
              else
                let
                  val p = Array.sub (tmp, i)
                  val k = Array.sub (deg, i)
                in
                  if k = 0 then ()
                  else
                    let
                      val invK = 1.0 / Real.fromInt k
                      val tx = 0.72 * #x p + 0.28 * Array.sub (sumX, i) * invK
                      val ty = 0.72 * #y p + 0.28 * Array.sub (sumY, i) * invK
                      val tz = 0.72 * #z p + 0.28 * Array.sub (sumZ, i) * invK
                      val norm = Math.sqrt (tx * tx + ty * ty + tz * tz + soft * soft)
                      val s = 0.85 / norm
                    in
                      Array.update (pts, i, G3.pt3 (tx * s, ty * s, tz * s))
                    end;
                  project (i + 1)
                end
          in
            project 0;
            smooth (it + 1)
          end
    in
      smooth 0;
      centerAndScale3d (pts, 0.85);
      pts
    end

  fun validateDiagram3d (d : ('n, 'e) diagram3d) : unit =
    let
      val () = GraphVizLimits.validate (#limits d)
      val () = GraphVizLimits.checkNodes (#limits d, Graph.nodeCount (#graph d))
      val () = GraphVizLimits.checkEdges (#limits d, Graph.edgeCount (#graph d))
      val (w, h) = #sizePt d
      val () =
        if Real.isFinite w andalso w > 0.0 andalso Real.isFinite h andalso h > 0.0 then ()
        else raiseInvalid "GraphViz3d: sizePt must be positive and finite"
      val () =
        if #iterations d < 0 then
          raiseInvalid "GraphViz3d: iterations must be non-negative"
        else if #iterations d > #maxIterations (#limits d) then
          raise GraphError.GraphError {
            code = GraphError.LimitExceeded,
            message = "GraphViz3d: iterations out of limits"
          }
        else ()
    in
      ()
    end

  fun layout3d (d : ('n, 'e) diagram3d) : GraphGeom.layout3d =
    let
      val () = validateDiagram3d d
      val g = #graph d
      val n = Graph.nodeCount g
    in
      if n = 0 then GraphGeom.emptyLayout3d
      else
        let
          val {csr, nodeToDense, denseToNode} = Graph.toCsrWithMap (fn _ => 1.0) g
          val m = GraphCsr.edgeCount csr
          val denseEdges = List.tabulate (m, fn e => GraphCsr.edgeEndpoints (csr, e))
          val soft = #minSoftening (#limits d)
          val pts =
            case #algorithm d of
              ForceFr3d =>
                let val p = initSeededPositions (n, #seed d)
                in runFr3d (n, denseEdges, p, #iterations d, soft); p end
            | StressMajorization3d =>
                let
                  val p = initSeededPositions (n, #seed d)
                in
                  if n <= 350 then runStress3d (csr, n, p, #iterations d, soft)
                  else runFr3d (n, denseEdges, p, #iterations d, soft);
                  p
                end
            | Multilevel3d =>
                runMultilevel3d (csr, n, denseEdges, #seed d, #iterations d, soft)
            | Spherical3d =>
                runSpherical3d (csr, n, denseEdges, #iterations d, soft)

          val nodesVec = Vector.tabulate (n, fn di =>
            let
              val uid = Vector.sub (denseToNode, di)
              val nd = Graph.nodeLabel (g, uid)
              val rad =
                case #nodeRadius d of
                  SOME f =>
                    let val r = f (uid, nd)
                    in if Real.isFinite r then Real.max (1.0, r) else 5.0 end
                | NONE => 5.0
            in
              {
                node = uid,
                pos = Array.sub (pts, di),
                radius = rad,
                shape = #nodeShape (#theme d)
              }
            end)

          val edgesVec = Vector.fromList (List.map (fn (eid, info) =>
            let
              val ds = nodeToDense (#src info)
              val dt = nodeToDense (#dst info)
            in
              {
                edge = eid,
                points = [Array.sub (pts, ds), Array.sub (pts, dt)]
              }
            end) (Graph.edges g))

          val labelsVec = Vector.fromList (List.mapPartial (fn (uid, nd) =>
            case #nodeLabel d of
              NONE => NONE
            | SOME f =>
                (case f (uid, nd) of
                   NONE => NONE
                 | SOME txt =>
                     if txt = "" then NONE
                     else SOME {
                       owner = GraphGeom.LabelNode uid,
                       text = txt,
                       pos = Array.sub (pts, nodeToDense uid)
                     })) (Graph.nodes g))
        in
          GraphGeom.makeLayout3d {
            nodes = nodesVec,
            edges = edgesVec,
            labels = labelsVec
          }
        end
    end

  fun buildScene3dWithTags (book : FontBook.t, d : ('n, 'e) diagram3d,
                            lay : GraphGeom.layout3d,
                            vpW : real, vpH : real,
                            nextTagR : int ref,
                            hitsRevR : (int * hit_target3d) list ref) : Draw3d.scene3d =
    let
      val theme = #theme d
      val g = #graph d
      val camCfg = #camera d
      val dist =
        if Real.isFinite (#distance camCfg) andalso #distance camCfg > 0.5 then
          Real.min (1.0e6, #distance camCfg)
        else 4.2
      val fovDeg = if Real.isFinite (#fovYDeg camCfg) andalso #fovYDeg camCfg > 5.0 andalso #fovYDeg camCfg < 150.0 then #fovYDeg camCfg else 42.0
      val elevDeg =
        if Real.isFinite (#elevationDeg camCfg) then
          Real.max (~89.5, Real.min (89.5, #elevationDeg camCfg))
        else 24.0
      val aspect = Real.max (0.1, vpW / Real.max (1.0, vpH))
      val camera = G3.orbitCamera {
        target = G3.origin3,
        distance = dist,
        azimuthDeg = if Real.isFinite (#azimuthDeg camCfg) then #azimuthDeg camCfg else 38.0,
        elevationDeg = elevDeg,
        projection = G3.Perspective {
          fovYRad = fovDeg * Math.pi / 180.0,
          aspect = aspect,
          near = Real.max (0.2, dist * 1.0e~4),
          far = dist * 8.0 + 10.0
        }
      }

      fun allocHit (tgt : hit_target3d) : int =
        let val tid = !nextTagR
        in nextTagR := tid + 1; hitsRevR := (tid, tgt) :: !hitsRevR; tid end

      val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom3d, acc) =>
        let
          val eid = #edge eg
          val infoOpt = Graph.findEdge (g, eid)
          val col =
            case (#edgeColor d, infoOpt) of
              (SOME f, SOME info) => f (eid, #data info)
            | _ => #edgeStroke theme
          val w =
            case (#edgeWidth d, infoOpt) of
              (SOME f, SOME info) =>
                let val w0 = f (eid, #data info)
                in if Real.isFinite w0 then Real.max (0.3, w0) else #edgeWidthPt theme end
            | _ => #edgeWidthPt theme
          val tid = allocHit (HitEdge3d eid)
        in
          Draw3d.Tagged3d {
            id = tid,
            role = "edge3d",
            child = Draw3d.Polyline3d {
              points = Vector.fromList (#points eg),
              color = col,
              widthPt = w,
              dash = []
            }
          } :: acc
        end) [] (#edges lay)

      val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom3d, acc) =>
        let
          val uid = #node ng
          val infoOpt = Graph.findNode (g, uid)
          val col =
            case (#nodeColor d, infoOpt) of
              (SOME f, SOME nd) => f (uid, nd)
            | _ => #nodeStroke theme
          val rad = #radius ng
          val tid = allocHit (HitNode3d uid)
        in
          Draw3d.Tagged3d {
            id = tid,
            role = "node3d",
            child = Draw3d.Points3d {
              points = Vector.fromList [(#pos ng, col, rad)]
            }
          } :: acc
        end) [] (#nodes lay)

      val labelNodes = Vector.foldr (fn (lg : GraphGeom.label_geom3d, acc) =>
        let
          val para = VizText.layoutText {
            book = book,
            theme = #base theme,
            sizePt = #labelSizePt theme,
            maxWidthPt = NONE,
            align = FontLayout.AlignLeft,
            tabularNums = true
          } (#text lg)
          val pNode = Draw.Paragraph {
            origin = G2.pt (~0.5 * #widthPt para, ~0.5 * #heightPt para),
            paragraph = para,
            paint = Draw.Solid (#labelColor theme)
          }
          val lblNode =
            case #labelHaloColor theme of
              SOME hc => VizText.haloNode {haloColor = hc, haloWidthPt = 1.3, node = pNode}
            | NONE => pNode
        in
          Draw3d.Billboard3d {
            anchor = #pos lg,
            offsetPt = G2.vec (0.0, ~8.0),
            node = lblNode
          } :: acc
        end) [] (#labels lay)
    in
      {
        widthPt = vpW,
        heightPt = vpH,
        background = SOME (#background (#base theme)),
        camera = camera,
        lightDir = G3.normalize3 (G3.vec3 (0.45, 0.55, 0.72)),
        ambient = 0.35,
        root = Draw3d.Group3d (edgeNodes @ nodeNodes @ labelNodes)
      }
    end

  fun toScene3d (book : FontBook.t) (d : ('n, 'e) diagram3d) : Draw3d.scene3d =
    let
      val lay = layout3d d
      val (w, h) = #sizePt d
      val nextTagR = ref 1
      val hitsRevR = ref []
    in
      buildScene3dWithTags (book, d, lay, w, h, nextTagR, hitsRevR)
    end

  fun compileWithTags (book : FontBook.t, d : ('n, 'e) diagram3d,
                       nextTagR : int ref) : compiled3d =
    let
      val lay = layout3d d
      val theme = #theme d
      val (w, h) = #sizePt d
      val titlePara =
        if #title d = "" then NONE
        else
          SOME (VizText.layoutText {
            book = book,
            theme = #base theme,
            sizePt = #titleSizePt (#base theme),
            maxWidthPt = if w > 40.0 then SOME (w - 20.0) else NONE,
            align = FontLayout.AlignCenter,
            tabularNums = true
          } (#title d))
      val topOffset = case titlePara of SOME tp => #heightPt tp + 10.0 | NONE => 0.0
      val vpH = Real.max (40.0, h - topOffset)
      val hitsRevR = ref ([] : (int * hit_target3d) list)
      val sc3d = buildScene3dWithTags (book, d, lay, w, vpH, nextTagR, hitsRevR)
      val proj2d = Draw3d.projectTo2d (#hsr d) sc3d
      val titleNode =
        case titlePara of
          NONE => Draw.Empty
        | SOME tp =>
            Draw.Tagged {
              id = ~1, role = "title",
              child = Draw.Paragraph {
                origin = G2.pt (0.5 * (w - #widthPt tp), 4.0),
                paragraph = tp,
                paint = Draw.Solid (#foreground (#base theme))
              }
            }
      val scene : Draw.scene = {
        widthPt = w,
        heightPt = h,
        background = SOME (#background (#base theme)),
        root = Draw.Group [Draw.translate (0.0, topOffset) (#root proj2d), titleNode]
      }
      val hitsSorted = VectorSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b))
        (Vector.fromList (List.rev (!hitsRevR)))
    in
      {
        scene3d = sc3d,
        scene = scene,
        layout = lay,
        viewBoxPt = {minX = 0.0, minY = topOffset, maxX = w, maxY = topOffset + vpH},
        hits = hitsSorted
      }
    end

  fun compile (book : FontBook.t) (d : ('n, 'e) diagram3d) : compiled3d =
    compileWithTags (book, d, ref 1)

  fun hitTest3d (comp : compiled3d, pt : G2.point, tolPt : real) : hit_target3d list =
    if not (G2.isFinitePoint pt) orelse not (Real.isFinite tolPt) orelse tolPt < 0.0 then []
    else
      let
        val ids = Draw.hitTest (#scene comp, pt, tolPt)
        val hitsVec = #hits comp
        fun lookup id =
          case BinarySearch.find (fn ((k, _), target) => Int.compare (k, target)) (hitsVec, id) of
            SOME i => SOME (#2 (Vector.sub (hitsVec, i)))
          | NONE => NONE
      in
        if Vector.length hitsVec = 0 then []
        else List.mapPartial lookup ids
      end

  exception Graph3dPanelPayload of compiled3d

  fun toPanel3d (d : ('n, 'e) diagram3d) : VizFigure.panel =
    VizFigure.makePanel {
      sizePt = #sizePt d,
      render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
        let
          val dUse = case overrideSizePt of SOME sz => withSizePt sz d | NONE => d
          val nextTagR = ref nextTag
          val comp = compileWithTags (book, dUse, nextTagR)
        in
          {
            scene = #scene comp,
            nextTag = !nextTagR,
            payload = SOME (Graph3dPanelPayload comp)
          }
        end
    }

  fun extractPanels3d (comp : VizFigure.compiled) : compiled3d list =
    Vector.foldr (fn (cp : VizFigure.compiled_panel, acc) =>
      case #payload cp of
        SOME (Graph3dPanelPayload c3) =>
          let
            val r = #screenRectPt cp
            val dx = #minX r
            val dy = #minY r
            val vb0 = #viewBoxPt c3
            val vb1 = {
              minX = #minX vb0 + dx, minY = #minY vb0 + dy,
              maxX = #maxX vb0 + dx, maxY = #maxY vb0 + dy
            }
          in
            {
              scene3d = #scene3d c3,
              scene = #scene comp,
              layout = #layout c3,
              viewBoxPt = vb1,
              hits = #hits c3
            } :: acc
          end
      | _ => acc) [] (#panels comp)

  fun toDraw (book : FontBook.t) (d : ('n, 'e) diagram3d) : Draw.scene =
    #scene (compile book d)

  fun toImage (book : FontBook.t, cfg : VizText.image_options) (d : ('n, 'e) diagram3d) : Image.t =
    Draw3d.rasterizeZBuffer cfg (toScene3d book d)
end
