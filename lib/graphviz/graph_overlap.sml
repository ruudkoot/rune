(* Node overlap removal and topology-preserving compaction: VPSC, FTA,
   Graphviz PRISM over Delaunay and `SparseKrylov.cg`, Gephi Noverlap, and Spore compaction.

   Implements: GRAPH_OVERLAP *)
structure GraphOverlap :> GRAPH_OVERLAP =
struct
  structure G = Geom2d

  datatype algorithm =
      OverlapVpsc
    | OverlapFta
    | OverlapPrism
    | OverlapNoverlap
    | CompactionSpore

  type options = {
    algorithm : algorithm,
    paddingPt : real,
    maxIterations : int,
    preserveOrder : bool,
    stepScale : real,
    limits : GraphVizLimits.limits
  }

  type result = {
    layout : GraphGeom.layout,
    iterations : int,
    initialOverlapArea : real,
    finalOverlapArea : real,
    areaRatio : real
  }

  val defaultOptions : options = {
    algorithm = OverlapVpsc,
    paddingPt = 6.0,
    maxIterations = 200,
    preserveOrder = true,
    stepScale = 1.0,
    limits = GraphVizLimits.defaultLimits
  }

  fun withAlgorithm (alg : algorithm) (opts : options) : options = {
    algorithm = alg,
    paddingPt = #paddingPt opts,
    maxIterations = #maxIterations opts,
    preserveOrder = #preserveOrder opts,
    stepScale = #stepScale opts,
    limits = #limits opts
  }

  fun raiseInvalid (msg : string) : 'a =
    raise GraphError.GraphError {code = GraphError.InvalidArgument, message = msg}

  fun validateOptions (opts : options) : unit =
    (GraphVizLimits.validate (#limits opts);
     if not (Real.isFinite (#paddingPt opts)) orelse #paddingPt opts < 0.0 then
       raiseInvalid "GraphOverlap: paddingPt must be finite and non-negative"
     else if #maxIterations opts < 0 then
       raiseInvalid "GraphOverlap: maxIterations must be non-negative"
     else if not (Real.isFinite (#stepScale opts)) orelse #stepScale opts <= 0.0 then
       raiseInvalid "GraphOverlap: stepScale must be finite and positive"
     else ())

  fun normBox (b : G.box) : G.box = {
    minX = Real.min (#minX b, #maxX b),
    minY = Real.min (#minY b, #maxY b),
    maxX = Real.max (#minX b, #maxX b),
    maxY = Real.max (#minY b, #maxY b)
  }

  fun bboxAreaOf (lay : GraphGeom.layout) : real =
    case #bounds lay of
      G.EmptyBox => 0.0
    | G.Box b => Real.max (1.0e~9, (#maxX b - #minX b) * (#maxY b - #minY b))

  (* ---- Mutable working node array ---- *)

  type node_state = {
    nodeId : Graph.node_id,
    shape : GraphShape.t,
    origCx : real,
    origCy : real,
    w : real,
    h : real,
    cx : real ref,
    cy : real ref
  }

  fun makeStates (lay : GraphGeom.layout) : node_state vector =
    Vector.map (fn ng : GraphGeom.node_geom =>
      let
        val b = normBox (#box ng)
        val w = Real.max (1.0e~4, #maxX b - #minX b)
        val h = Real.max (1.0e~4, #maxY b - #minY b)
        val c = G.boxCenter b
      in
        {
          nodeId = #node ng,
          shape = #shape ng,
          origCx = #x c,
          origCy = #y c,
          w = w,
          h = h,
          cx = ref (#x c),
          cy = ref (#y c)
        }
      end) (#nodes lay)

  fun boxOfState (st : node_state, pad : real) : G.box =
    let
      val hw = 0.5 * (#w st + pad)
      val hh = 0.5 * (#h st + pad)
      val x = !(#cx st)
      val y = !(#cy st)
    in
      {minX = x - hw, minY = y - hh, maxX = x + hw, maxY = y + hh}
    end

  fun overlappingPairs (sts : node_state vector, pad : real) : (int * int) list =
    let
      val n = Vector.length sts
    in
      if n < 2 then []
      else
        let
          val entries = Vector.tabulate (n, fn i => (i, boxOfState (Vector.sub (sts, i), pad)))
          val rt = Geom2dSpatial.bulkLoadRtree entries
          val pairs = ref ([] : (int * int) list)
          fun loop i =
            if i >= n then ()
            else
              let
                val bi = #2 (Vector.sub (entries, i))
                val hits = Geom2dSpatial.queryRtreeBox (rt, bi)
              in
                List.app (fn j =>
                  if j > i then
                    let val bj = #2 (Vector.sub (entries, j))
                    in
                      if #maxX bi > #minX bj + 1.0e~6 andalso #maxX bj > #minX bi + 1.0e~6
                         andalso #maxY bi > #minY bj + 1.0e~6 andalso #maxY bj > #minY bi + 1.0e~6
                      then pairs := (i, j) :: !pairs
                      else ()
                    end
                  else ()) hits;
                loop (i + 1)
              end
          val () = loop 0
        in
          List.rev (!pairs)
        end
    end

  fun totalOverlapAreaStates (sts : node_state vector, pad : real) : real =
    List.foldl (fn ((i, j), acc) =>
      let
        val bi = boxOfState (Vector.sub (sts, i), pad)
        val bj = boxOfState (Vector.sub (sts, j), pad)
        val ox = Real.max (0.0, Real.min (#maxX bi, #maxX bj) - Real.max (#minX bi, #minX bj))
        val oy = Real.max (0.0, Real.min (#maxY bi, #maxY bj) - Real.max (#minY bi, #minY bj))
      in
        acc + ox * oy
      end) 0.0 (overlappingPairs (sts, pad))

  (* ---- VPSC pass ---- *)

  fun sortByCoord (sts : node_state vector, useX : bool) : int list =
    let
      val n = Vector.length sts
      val idxs = List.tabulate (n, fn i => i)
    in
      ListSort.sort (fn (i, j) =>
        let
          val si = Vector.sub (sts, i)
          val sj = Vector.sub (sts, j)
          val c1 = if useX then !(#cx si) else !(#cy si)
          val c2 = if useX then !(#cx sj) else !(#cy sj)
        in
          case Real.compare (c1, c2) of
            EQUAL => Int.compare (i, j)
          | ord => ord
        end) idxs
    end

  fun vpscAxisPass (sts : node_state vector, pad : real, useX : bool,
                    onlyMinPenetrationAxis : bool, desiredOrigin : bool) : unit =
    let
      val n = Vector.length sts
    in
      if n < 2 then ()
      else
        let
          val ordered = sortByCoord (sts, useX)
          val ordArr = Vector.fromList ordered
          val rankArr = Array.array (n, 0)
          val () = Vector.appi (fn (r, i) => Array.update (rankArr, i, r)) ordArr
          val entries = Vector.tabulate (n, fn i => (i, boxOfState (Vector.sub (sts, i), pad)))
          val rt = Geom2dSpatial.bulkLoadRtree entries
          val cs = ref ([] : {left : int, right : int, gap : real} list)

          fun addConstraintsFor r =
            if r >= n then ()
            else
              let
                val i = Vector.sub (ordArr, r)
                val si = Vector.sub (sts, i)
                val bi = #2 (Vector.sub (entries, i))
                val wideBox =
                  if useX then {minX = #minX bi - 20.0 * (#w si + pad), minY = #minY bi + 1.0e~6,
                                maxX = #maxX bi + 20.0 * (#w si + pad), maxY = #maxY bi - 1.0e~6}
                  else {minX = #minX bi + 1.0e~6, minY = #minY bi - 20.0 * (#h si + pad),
                        maxX = #maxX bi - 1.0e~6, maxY = #maxY bi + 20.0 * (#h si + pad)}
                val hits = Geom2dSpatial.queryRtreeBox (rt, wideBox)
                val hitsAfter = ListSort.sort Int.compare
                  (List.filter (fn j => Array.sub (rankArr, j) > r) hits)
              in
                List.app (fn j =>
                  let
                    val sj = Vector.sub (sts, j)
                    val bj = #2 (Vector.sub (entries, j))
                    val crossOverlap =
                      if useX then
                        Real.min (#maxY bi, #maxY bj) - Real.max (#minY bi, #minY bj) > 1.0e~5
                      else
                        Real.min (#maxX bi, #maxX bj) - Real.max (#minX bi, #minX bj) > 1.0e~5
                  in
                    if crossOverlap then
                      let
                        val reqX = 0.5 * (#w si + #w sj) + pad
                        val reqY = 0.5 * (#h si + #h sj) + pad
                        val dx = Real.abs (!(#cx sj) - !(#cx si))
                        val dy = Real.abs (!(#cy sj) - !(#cy si))
                        val penX = reqX - dx
                        val penY = reqY - dy
                        val includeIt =
                          if not onlyMinPenetrationAxis then true
                          else if penX <= 0.0 orelse penY <= 0.0 then true
                          else if useX then penX <= penY * 1.05
                          else true
                      in
                        if includeIt then
                          let val gap = if useX then reqX else reqY
                          in cs := {left = i, right = j, gap = gap} :: !cs end
                        else ()
                      end
                    else ()
                  end) hitsAfter;
                addConstraintsFor (r + 1)
              end
          val () = addConstraintsFor 0

          (* Also chain direct neighbors if any exact overlap wasn't caught by wideBox. *)
          val ovPairs = overlappingPairs (sts, pad)
          val () = List.app (fn (a, b) =>
            let
              val (left, right) =
                if Array.sub (rankArr, a) < Array.sub (rankArr, b) then (a, b) else (b, a)
              val sl = Vector.sub (sts, left)
              val sr = Vector.sub (sts, right)
              val reqX = 0.5 * (#w sl + #w sr) + pad
              val reqY = 0.5 * (#h sl + #h sr) + pad
              val dx = Real.abs (!(#cx sr) - !(#cx sl))
              val dy = Real.abs (!(#cy sr) - !(#cy sl))
              val penX = reqX - dx
              val penY = reqY - dy
            in
              if not onlyMinPenetrationAxis orelse (useX andalso penX <= penY) orelse (not useX) then
                cs := {left = left, right = right, gap = if useX then reqX else reqY} :: !cs
              else ()
            end) ovPairs
        in
          if List.null (!cs) then ()
          else
            let
              val vars = Vector.tabulate (n, fn i =>
                let val st = Vector.sub (sts, i)
                in
                  {
                    desired =
                      if useX then (if desiredOrigin then #origCx st else !(#cx st))
                      else (if desiredOrigin then #origCy st else !(#cy st)),
                    weight = 1.0
                  }
                end)
              val sol = Geom2dMesh.vpscSolve {vars = vars, sepConstraints = !cs}
            in
              Vector.appi (fn (i, x) =>
                let val st = Vector.sub (sts, i)
                in if useX then #cx st := x else #cy st := x end) sol
            end
        end
    end

  fun runVpsc (sts : node_state vector, pad : real, maxIters : int) : int =
    let
      val n = Vector.length sts
      fun loop it =
        if it >= Int.max (1, maxIters) then it
        else if List.null (overlappingPairs (sts, pad)) then it
        else
          (vpscAxisPass (sts, pad, true, true, false);
           vpscAxisPass (sts, pad, false, false, false);
           loop (it + 1))
    in
      if n < 2 then 0
      else
        let
          val it = loop 0
          val () =
            if not (List.null (overlappingPairs (sts, pad))) then
              (vpscAxisPass (sts, pad, true, false, true);
               vpscAxisPass (sts, pad, false, false, true))
            else ()
        in
          it
        end
    end

  (* ---- Force-Transfer Algorithm (FTA) ---- *)

  fun runFta (sts : node_state vector, pad : real, maxIters : int, stepScale : real) : int =
    let
      val n = Vector.length sts
      fun ftaAxis (useX : bool) : bool =
        let
          val ordered = Vector.fromList (sortByCoord (sts, useX))
          val moved = ref false
          val disp = Array.array (n, 0.0)
          fun sweep i =
            if i >= n then ()
            else
              let
                val u = Vector.sub (ordered, i)
                val su = Vector.sub (sts, u)
                val bu = boxOfState (su, pad)
                fun inner j =
                  if j >= n then ()
                  else
                    let
                      val v = Vector.sub (ordered, j)
                      val sv = Vector.sub (sts, v)
                      val bv = boxOfState (sv, pad)
                      val ox = Real.min (#maxX bu, #maxX bv) - Real.max (#minX bu, #minX bv)
                      val oy = Real.min (#maxY bu, #maxY bv) - Real.max (#minY bu, #minY bv)
                    in
                      if ox > 1.0e~6 andalso oy > 1.0e~6 then
                        let
                          val pen = if useX then ox else oy
                          val minAxis = if useX then ox <= oy else oy <= ox
                        in
                          if minAxis then
                            let
                              val push = 0.5 * pen * stepScale
                            in
                              Array.update (disp, u, Array.sub (disp, u) - push);
                              Array.update (disp, v, Array.sub (disp, v) + push);
                              moved := true
                            end
                          else ()
                        end
                      else ();
                      inner (j + 1)
                    end
              in
                inner (i + 1);
                sweep (i + 1)
              end
          val () = sweep 0
          val () =
            if !moved then
              Vector.appi (fn (i, st) =>
                let val d = Array.sub (disp, i)
                in if useX then #cx st := !(#cx st) + d else #cy st := !(#cy st) + d end) sts
            else ()
        in
          !moved
        end

      fun loop it =
        if it >= maxIters then it
        else if List.null (overlappingPairs (sts, pad)) then it
        else
          let
            val mx = ftaAxis true
            val my = ftaAxis false
          in
            if not mx andalso not my then
              (ignore (runVpsc (sts, pad, 4)); it + 1)
            else loop (it + 1)
          end
    in
      if n < 2 then 0 else loop 0
    end

  (* ---- Graphviz PRISM (Proximity Stress Model) ---- *)

  fun jitterCoincident (sts : node_state vector) : unit =
    let
      val n = Vector.length sts
      fun outer i =
        if i >= n then ()
        else
          let
            val si = Vector.sub (sts, i)
            fun inner j =
              if j >= n then ()
              else
                let
                  val sj = Vector.sub (sts, j)
                  val dx = !(#cx sj) - !(#cx si)
                  val dy = !(#cy sj) - !(#cy si)
                in
                  if dx * dx + dy * dy <= 1.0e~8 then
                    let
                      val ang = 2.399963229728653 * Real.fromInt (j + 1)
                      val eps = 0.01 * Real.fromInt (1 + (j mod 5))
                    in
                      #cx sj := !(#cx sj) + eps * Math.cos ang;
                      #cy sj := !(#cy sj) + eps * Math.sin ang
                    end
                  else ();
                  inner (j + 1)
                end
          in
            inner (i + 1);
            outer (i + 1)
          end
    in
      outer 0
    end

  fun runPrism (sts : node_state vector, pad : real, maxIters : int) : int =
    let
      val n = Vector.length sts
    in
      if n < 2 then 0
      else
        let
          val () = jitterCoincident sts
          val rounds = Int.max (1, Int.min (maxIters, 40))

          fun oneRound () : bool =
            let
              val ov = overlappingPairs (sts, pad)
            in
              if List.null ov then false
              else
                let
                  val pts = Vector.tabulate (n, fn i =>
                    let val st = Vector.sub (sts, i)
                    in G.pt (!(#cx st), !(#cy st)) end)
                  val del = Geom2dMesh.delaunay pts
                  val rawEdges =
                    if Vector.length (#triangles del) > 0 then
                      List.tabulate (Vector.length (#edges del), fn i => Vector.sub (#edges del, i))
                    else
                      (* Handle n < 3 and collinear inputs cleanly via sorted 1D proximity chain. *)
                      let
                        val spanX =
                          let
                            val xs = Vector.foldl (fn (p, (mn, mx)) => (Real.min (mn, #x p), Real.max (mx, #x p))) (Real.posInf, Real.negInf) pts
                          in #2 xs - #1 xs end
                        val spanY =
                          let
                            val ys = Vector.foldl (fn (p, (mn, mx)) => (Real.min (mn, #y p), Real.max (mx, #y p))) (Real.posInf, Real.negInf) pts
                          in #2 ys - #1 ys end
                        val ord = sortByCoord (sts, spanX >= spanY)
                        fun chain (a :: (rest as (b :: _)), acc) = chain (rest, (a, b) :: acc)
                          | chain (_, acc) = List.rev acc
                      in
                        chain (ord, [])
                      end
                  val allPairs =
                    let
                      val combined = rawEdges @ ov
                      val canon = List.map (fn (a, b) => if a < b then (a, b) else (b, a)) combined
                      val sorted = ListSort.sort (fn ((a1, b1), (a2, b2)) =>
                        case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | o1 => o1) canon
                      fun dedup ([], acc) = List.rev acc
                        | dedup ([x], acc) = List.rev (x :: acc)
                        | dedup (x :: (rest as (y :: _)), acc) =
                            if x = y then dedup (rest, acc) else dedup (rest, x :: acc)
                    in
                      List.filter (fn (a, b) => a <> b andalso a >= 0 andalso b < n) (dedup (sorted, []))
                    end

                  val diagSum = Array.array (n, 0.0)
                  val rhsX = Array.array (n, 0.0)
                  val rhsY = Array.array (n, 0.0)
                  val triplets = ref ([] : (int * int * real) list)

                  val () = List.app (fn (i, j) =>
                    let
                      val si = Vector.sub (sts, i)
                      val sj = Vector.sub (sts, j)
                      val dx0 = !(#cx si) - !(#cx sj)
                      val dy0 = !(#cy si) - !(#cy sj)
                      val distSq = dx0 * dx0 + dy0 * dy0
                      val (dx, dy, dist) =
                        if distSq <= 1.0e~10 then
                          let val ang = 0.7 * Real.fromInt (i + j + 1)
                          in (0.01 * Math.cos ang, 0.01 * Math.sin ang, 0.01) end
                        else (dx0, dy0, Math.sqrt distSq)
                      val reqX = 0.5 * (#w si + #w sj) + pad
                      val reqY = 0.5 * (#h si + #h sj) + pad
                      val overlap = Real.abs dx < reqX andalso Real.abs dy < reqY
                      val tFactor =
                        if not overlap then 1.0
                        else
                          let
                            val sx = if Real.abs dx > 1.0e~6 then reqX / Real.abs dx else 1.0e4
                            val sy = if Real.abs dy > 1.0e~6 then reqY / Real.abs dy else 1.0e4
                            val sMin = Real.min (sx, sy)
                          in
                            Real.max (1.05, Real.min (1.6, sMin))
                          end
                      val w = 1.0 / Real.max (1.0, dist * dist)
                      val tx = w * tFactor * dx
                      val ty = w * tFactor * dy
                    in
                      Array.update (diagSum, i, Array.sub (diagSum, i) + w);
                      Array.update (diagSum, j, Array.sub (diagSum, j) + w);
                      triplets := (i, j, ~w) :: (j, i, ~w) :: (!triplets);
                      Array.update (rhsX, i, Array.sub (rhsX, i) + tx);
                      Array.update (rhsX, j, Array.sub (rhsX, j) - tx);
                      Array.update (rhsY, i, Array.sub (rhsY, i) + ty);
                      Array.update (rhsY, j, Array.sub (rhsY, j) - ty)
                    end) allPairs

                  (* Small Tikhonov anchoring term toward current positions keeps L strictly SPD. *)
                  val () =
                    let
                      fun addDiag i =
                        if i >= n then ()
                        else
                          let
                            val st = Vector.sub (sts, i)
                            val anchorW = 1.0e~4
                            val d = Array.sub (diagSum, i) + anchorW
                          in
                            triplets := (i, i, d) :: (!triplets);
                            Array.update (rhsX, i, Array.sub (rhsX, i) + anchorW * !(#cx st));
                            Array.update (rhsY, i, Array.sub (rhsY, i) + anchorW * !(#cy st));
                            addDiag (i + 1)
                          end
                    in
                      addDiag 0
                    end

                  val lMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = !triplets}
                  val bxVec = Tensor.fromVector TensorDtype.f64 ([n], Vector.tabulate (n, fn i => Array.sub (rhsX, i)))
                  val byVec = Tensor.fromVector TensorDtype.f64 ([n], Vector.tabulate (n, fn i => Array.sub (rhsY, i)))
                  val x0 = Tensor.fromVector TensorDtype.f64 ([n], Vector.tabulate (n, fn i => !(#cx (Vector.sub (sts, i)))))
                  val y0 = Tensor.fromVector TensorDtype.f64 ([n], Vector.tabulate (n, fn i => !(#cy (Vector.sub (sts, i)))))
                  val dOpts = SparseKrylov.defaultOptions
                  val cgOpts : SparseKrylov.options = {
                    rtol = 1.0e~7, atol = 0.0, maxIter = Int.max (60, 4 * n),
                    restart = #restart dOpts, outerK = #outerK dOpts,
                    s = #s dOpts, ell = #ell dOpts, damp = #damp dOpts,
                    btol = #btol dOpts, conlim = #conlim dOpts,
                    precondSide = #precondSide dOpts, callback = NONE
                  }
                  val opL = LinearOp.fromSparse lMat
                  val precond = SparsePrecond.build SparsePrecond.PrecondJacobi lMat
                  val solX = Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
                    a = opL, b = bxVec, x0 = SOME x0, precond = SOME precond
                  }))
                  val solY = Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
                    a = opL, b = byVec, x0 = SOME y0, precond = SOME precond
                  }))
                in
                  Vector.appi (fn (i, st) =>
                    (#cx st := Vector.sub (solX, i);
                     #cy st := Vector.sub (solY, i))) sts;
                  true
                end
            end

          fun loop it =
            if it >= rounds then it
            else if oneRound () then loop (it + 1)
            else it

          val iters = loop 0
          val extra =
            if List.null (overlappingPairs (sts, pad)) then 0
            else runVpsc (sts, pad, 6)
        in
          iters + extra
        end
    end

  (* ---- Gephi Noverlap ---- *)

  fun runNoverlap (sts : node_state vector, pad : real, maxIters : int, stepScale : real) : int =
    let
      val n = Vector.length sts
      fun loop it =
        if it >= maxIters then it
        else
          let
            val ov = overlappingPairs (sts, pad)
          in
            if List.null ov then it
            else
              let
                val fx = Array.array (n, 0.0)
                val fy = Array.array (n, 0.0)
                val () = List.app (fn (i, j) =>
                  let
                    val si = Vector.sub (sts, i)
                    val sj = Vector.sub (sts, j)
                    val dx0 = !(#cx sj) - !(#cx si)
                    val dy0 = !(#cy sj) - !(#cy si)
                    val reqX = 0.5 * (#w si + #w sj) + pad
                    val reqY = 0.5 * (#h si + #h sj) + pad
                    val penX = reqX - Real.abs dx0
                    val penY = reqY - Real.abs dy0
                    val (px, py) =
                      if Real.abs dx0 <= 1.0e~6 andalso Real.abs dy0 <= 1.0e~6 then
                        let val ang = 0.7 * Real.fromInt (i + j + 1)
                        in (0.5 * reqX * Math.cos ang, 0.5 * reqY * Math.sin ang) end
                      else if penX <= penY then
                        (if dx0 >= 0.0 then 0.55 * penX else ~0.55 * penX, 0.0)
                      else
                        (0.0, if dy0 >= 0.0 then 0.55 * penY else ~0.55 * penY)
                  in
                    Array.update (fx, i, Array.sub (fx, i) - px);
                    Array.update (fy, i, Array.sub (fy, i) - py);
                    Array.update (fx, j, Array.sub (fx, j) + px);
                    Array.update (fy, j, Array.sub (fy, j) + py)
                  end) ov
                val damp = Real.min (1.0, stepScale)
                val () = Vector.appi (fn (i, st) =>
                  (#cx st := !(#cx st) + damp * Array.sub (fx, i);
                   #cy st := !(#cy st) + damp * Array.sub (fy, i))) sts
              in
                loop (it + 1)
              end
          end
      val iters = if n < 2 then 0 else loop 0
    in
      iters
    end

  (* ---- ELK Spore Compaction ---- *)

  fun runSporeCompaction (sts : node_state vector, pad : real, maxIters : int) : int =
    let
      val n = Vector.length sts
    in
      if n < 2 then 0
      else
        let
          val ovIters = runVpsc (sts, pad, Int.max (4, maxIters))
          val (sx, sy) = Vector.foldl (fn (st, (ax, ay)) =>
            (ax + !(#cx st), ay + !(#cy st))) (0.0, 0.0) sts
          val mx = sx / Real.fromInt n
          val my = sy / Real.fromInt n

          fun compactAxis (useX : bool, targetC : real) : unit =
            let
              val ordered = sortByCoord (sts, useX)
              val ordVec = Vector.fromList ordered
              val entries = Vector.tabulate (n, fn i => (i, boxOfState (Vector.sub (sts, i), pad)))
              val rt = Geom2dSpatial.bulkLoadRtree entries
              val rankArr = Array.array (n, 0)
              val () = Vector.appi (fn (r, i) => Array.update (rankArr, i, r)) ordVec
              val cs = ref ([] : {left : int, right : int, gap : real} list)

              (* Build orthogonal visibility constraints preserving relative order. *)
              fun addVisibility r =
                if r >= n then ()
                else
                  let
                    val i = Vector.sub (ordVec, r)
                    val si = Vector.sub (sts, i)
                    val bi = #2 (Vector.sub (entries, i))
                    val sweepBox =
                      if useX then {minX = #maxX bi - 1.0, minY = #minY bi + 1.0e~5,
                                    maxX = #maxX bi + 1.0e6, maxY = #maxY bi - 1.0e~5}
                      else {minX = #minX bi + 1.0e~5, minY = #maxY bi - 1.0,
                            maxX = #maxX bi - 1.0e~5, maxY = #maxY bi + 1.0e6}
                    val hits = List.filter (fn j => Array.sub (rankArr, j) > r)
                      (Geom2dSpatial.queryRtreeBox (rt, sweepBox))
                  in
                    List.app (fn j =>
                      let
                        val sj = Vector.sub (sts, j)
                        val gap =
                          if useX then 0.5 * (#w si + #w sj) + pad
                          else 0.5 * (#h si + #h sj) + pad
                      in
                        cs := {left = i, right = j, gap = gap} :: !cs
                      end) hits;
                    addVisibility (r + 1)
                  end
              val () = addVisibility 0

              (* Also preserve relative order along consecutive nodes in Delaunay triangulation. *)
              val pts = Vector.tabulate (n, fn i =>
                let val st = Vector.sub (sts, i)
                in G.pt (!(#cx st), !(#cy st)) end)
              val del = Geom2dMesh.delaunay pts
              val () = Vector.app (fn (a, b) =>
                let
                  val ra = Array.sub (rankArr, a)
                  val rb = Array.sub (rankArr, b)
                  val (u, v) = if ra <= rb then (a, b) else (b, a)
                in
                  if u <> v then
                    let
                      val su = Vector.sub (sts, u)
                      val sv = Vector.sub (sts, v)
                      val gapX = 0.5 * (#w su + #w sv) + pad
                      val gapY = 0.5 * (#h su + #h sv) + pad
                      val crossOverlap =
                        if useX then Real.abs (!(#cy su) - !(#cy sv)) < gapY - 1.0e~5
                        else Real.abs (!(#cx su) - !(#cx sv)) < gapX - 1.0e~5
                    in
                      if crossOverlap then
                        cs := {left = u, right = v, gap = if useX then gapX else gapY} :: !cs
                      else ()
                    end
                  else ()
                end) (#edges del)

              val vars = Vector.tabulate (n, fn _ => {desired = targetC, weight = 1.0})
              val sol = Geom2dMesh.vpscSolve {vars = vars, sepConstraints = !cs}
            in
              Vector.appi (fn (i, v) =>
                let val st = Vector.sub (sts, i)
                in if useX then #cx st := v else #cy st := v end) sol
            end

          val rounds = Int.min (3, Int.max (1, maxIters))
          fun loop r =
            if r >= rounds then ()
            else
              (compactAxis (true, mx);
               compactAxis (false, my);
               loop (r + 1))
          val () = loop 0
        in
          ovIters + rounds
        end
    end

  (* ---- Layout reconstruction ---- *)

  fun rebuildLayout (lay : GraphGeom.layout, sts : node_state vector) : GraphGeom.layout =
    let
      val deltaMap = Vector.foldl (fn (st : node_state, m) =>
        IntMap.insert (m, #nodeId st, (!(#cx st) - #origCx st, !(#cy st) - #origCy st,
                                       !(#cx st), !(#cy st)))) IntMap.empty sts
      val nodeMap = Vector.foldl (fn (st : node_state, m) =>
        let
          val hw = 0.5 * #w st
          val hh = 0.5 * #h st
          val x = !(#cx st)
          val y = !(#cy st)
          val ng : GraphGeom.node_geom = {
            node = #nodeId st,
            box = {minX = x - hw, minY = y - hh, maxX = x + hw, maxY = y + hh},
            center = G.pt (x, y),
            shape = #shape st
          }
        in
          IntMap.insert (m, #nodeId st, ng)
        end) IntMap.empty sts

      val nodes' = Vector.map (fn ng : GraphGeom.node_geom =>
        getOpt (IntMap.find (nodeMap, #node ng), ng)) (#nodes lay)

      val ports' = Vector.map (fn pg : GraphGeom.port_geom =>
        case IntMap.find (deltaMap, #node pg) of
          NONE => pg
        | SOME (dx, dy, _, _) =>
            {node = #node pg, port = #port pg, side = #side pg,
             pos = G.pt (#x (#pos pg) + dx, #y (#pos pg) + dy)}) (#ports lay)

      (* Shift straight/polyline endpoints near moved node centers cleanly when edge endpoints match old nodes. *)
      val oldNodes = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes lay)
      fun nearestNodeId (p : G.point) : Graph.node_id option =
        let
          val best = Vector.foldl (fn (ng : GraphGeom.node_geom, acc) =>
            let
              val d = G.dist (p, #center ng)
              val b = normBox (#box ng)
              val rad = 0.5 * G.dist (G.pt (#minX b, #minY b), G.pt (#maxX b, #maxY b)) + 6.0
            in
              if d <= rad then
                case acc of
                  NONE => SOME (#node ng, d)
                | SOME (_, bd) => if d < bd then SOME (#node ng, d) else acc
              else acc
            end) NONE (#nodes lay)
        in
          Option.map #1 best
        end

      val edges' = Vector.map (fn eg : GraphGeom.edge_geom =>
        case #segments eg of
          [G.SegLine (p0, p1)] =>
            (case (nearestNodeId p0, nearestNodeId p1) of
               (SOME u, SOME v) =>
                 if u <> v then
                   case (IntMap.find (nodeMap, u), IntMap.find (nodeMap, v)) of
                     (SOME nu, SOME nv) =>
                       let
                         val d = G.subPt (#center nv, #center nu)
                         val a =
                           if G.norm d > 1.0e~9 then
                             getOpt (GraphShape.clipRay {shape = #shape nu, box = #box nu, origin = #center nu, dir = d}, #center nu)
                           else #center nu
                         val b =
                           if G.norm d > 1.0e~9 then
                             getOpt (GraphShape.clipRay {shape = #shape nv, box = #box nv, origin = #center nv, dir = G.negVec d}, #center nv)
                           else #center nv
                       in
                         {
                           edge = #edge eg,
                           segments = [G.SegLine (a, b)],
                           bendPoints = [],
                           junctionPoints = [],
                           srcPort = #srcPort eg,
                           dstPort = #dstPort eg
                         }
                       end
                   | _ => eg
                 else eg
             | _ => eg)
        | _ => eg) (#edges lay)

      val labels' = Vector.map (fn lg : GraphGeom.label_geom =>
        let
          val shiftOpt =
            case #owner lg of
              GraphGeom.LabelNode u => IntMap.find (deltaMap, u)
            | GraphGeom.LabelPort (u, _) => IntMap.find (deltaMap, u)
            | _ => NONE
        in
          case shiftOpt of
            NONE => lg
          | SOME (dx, dy, _, _) =>
              {
                owner = #owner lg,
                text = #text lg,
                box = G.applyBox (G.translate (dx, dy), #box lg),
                anchor = G.pt (#x (#anchor lg) + dx, #y (#anchor lg) + dy),
                angleRad = #angleRad lg,
                followPath = #followPath lg
              }
        end) (#labels lay)
    in
      GraphGeom.makeLayout {
        nodes = nodes',
        ports = ports',
        clusters = #clusters lay,
        edges = edges',
        labels = labels'
      }
    end

  fun removeOverlapsWithResult (opts : options) (lay : GraphGeom.layout) : result =
    let
      val () = validateOptions opts
      val () = GraphVizLimits.checkNodes (#limits opts, Vector.length (#nodes lay))
      val initOv = LayoutMetrics.nodeOverlapArea lay
      val initArea = bboxAreaOf lay
      val sts = makeStates lay
      val pad = #paddingPt opts
      val iters =
        case #algorithm opts of
          OverlapVpsc => runVpsc (sts, pad, #maxIterations opts)
        | OverlapFta => runFta (sts, pad, #maxIterations opts, #stepScale opts)
        | OverlapPrism => runPrism (sts, pad, #maxIterations opts)
        | OverlapNoverlap => runNoverlap (sts, pad, #maxIterations opts, #stepScale opts)
        | CompactionSpore => runSporeCompaction (sts, pad, #maxIterations opts)
      val lay' = rebuildLayout (lay, sts)
      val finOv = LayoutMetrics.nodeOverlapArea lay'
      val finArea = bboxAreaOf lay'
    in
      {
        layout = lay',
        iterations = iters,
        initialOverlapArea = initOv,
        finalOverlapArea = finOv,
        areaRatio = if initArea > 1.0e~9 then finArea / initArea else 1.0
      }
    end

  fun removeOverlaps (opts : options) (lay : GraphGeom.layout) : GraphGeom.layout =
    #layout (removeOverlapsWithResult opts lay)
end
