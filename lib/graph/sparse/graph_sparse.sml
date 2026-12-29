(* Bridges between `GraphCsr.view` graph projections and `SparseMat.f64` matrices.

   Implements: GRAPH_SPARSE *)
structure GraphSparse :> GRAPH_SPARSE =
struct
  fun checkFiniteWeight (who : string, w : real) : unit =
    if Real.isFinite w then ()
    else GraphError.fail (GraphError.InvalidArgument, who ^ ": non-finite edge weight")

  fun checkNonNegWeight (who : string, w : real) : unit =
    if Real.isFinite w andalso w >= 0.0 then ()
    else GraphError.fail (GraphError.InvalidArgument, who ^ ": edge weight must be finite and non-negative")

  fun checkFiniteMat (who : string, mat : SparseMat.f64) : SparseMat.f64 =
    let
      val vs = SparseMat.valuesReal mat
      val () =
        RealVector.app (fn v =>
          if Real.isFinite v then ()
          else GraphError.fail (GraphError.InvalidArgument, who ^ ": accumulated entry overflowed to non-finite")) vs
    in
      mat
    end

  fun adjacencyMatrix {weighted : bool, transpose : bool} (vw : GraphCsr.view) : SparseMat.f64 =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val cb = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun loop e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val isD = GraphCsr.viewEdgeDirected (vw, e)
               val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
             in
               checkFiniteWeight ("GraphSparse.adjacencyMatrix", w);
               if not isD then
                 (SparseBuild.CooBuilder.push (cb, u, v, w);
                  if u <> v then SparseBuild.CooBuilder.push (cb, v, u, w) else ())
               else if transpose then
                 SparseBuild.CooBuilder.push (cb, v, u, w)
               else
                 SparseBuild.CooBuilder.push (cb, u, v, w)
             end
           else ();
           loop (e + 1))
    in
      loop 0;
      checkFiniteMat ("GraphSparse.adjacencyMatrix", SparseBuild.CooBuilder.toCsr SparseBuild.Sum cb)
    end

  (* Scan visible weights, validate non-negativity, and compute a safe divisor
     for scale-invariant operators (`normalizedLaplacian`, `randomWalkLaplacian`, `transitionMatrix`).
     Dividing by `denom` avoids overflow even on subnormal weights (< 2.2e-308). *)
  fun weightDivisor (who : string, weighted : bool, includeLoops : bool, vw : GraphCsr.view) : real =
    let
      val m = GraphCsr.viewEdgeCount vw
      fun scan (e, mx) =
        if e >= m then mx
        else if GraphCsr.viewHasEdge (vw, e) then
          let
            val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
            val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
            val () = checkNonNegWeight (who, w)
          in
            if (includeLoops orelse u <> v) andalso w > mx then scan (e + 1, w)
            else scan (e + 1, mx)
          end
        else scan (e + 1, mx)
      val maxW = scan (0, 0.0)
    in
      if maxW > 1.0e150 orelse (maxW > 0.0 andalso maxW < 1.0e~150) then maxW
      else 1.0
    end

  fun offDiagOutInDegrees (who : string, weighted : bool, denom : real, vw : GraphCsr.view)
      : real array * real array =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val outDeg = Array.array (n, 0.0)
      val inDeg = Array.array (n, 0.0)
      fun loop e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val isD = GraphCsr.viewEdgeDirected (vw, e)
               val rawW = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
               val () = checkNonNegWeight (who, rawW)
               val w = rawW / denom
             in
               if u <> v andalso w > 0.0 then
                 (Array.update (outDeg, u, Array.sub (outDeg, u) + w);
                  Array.update (inDeg, v, Array.sub (inDeg, v) + w);
                  if not isD then
                    (Array.update (outDeg, v, Array.sub (outDeg, v) + w);
                     Array.update (inDeg, u, Array.sub (inDeg, u) + w))
                  else ())
               else ()
             end
           else ();
           loop (e + 1))
      fun checkFin (arr, u) =
        if u >= n then ()
        else if Real.isFinite (Array.sub (arr, u)) then checkFin (arr, u + 1)
        else GraphError.fail (GraphError.InvalidArgument, who ^ ": accumulated vertex degree overflowed")
    in
      loop 0;
      checkFin (outDeg, 0);
      checkFin (inDeg, 0);
      (outDeg, inDeg)
    end

  fun normalizedLaplacian {weighted : bool} (vw : GraphCsr.view) : SparseMat.f64 =
    let
      val who = "GraphSparse.normalizedLaplacian"
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val denom = weightDivisor (who, weighted, false, vw)
      val (outDeg, inDeg) = offDiagOutInDegrees (who, weighted, denom, vw)
      val invSqrtOut = Array.tabulate (n, fn u =>
        let val d = Array.sub (outDeg, u)
        in if d > 0.0 then 1.0 / Math.sqrt d else 0.0 end)
      val invSqrtIn = Array.tabulate (n, fn v =>
        let val d = Array.sub (inDeg, v)
        in if d > 0.0 then 1.0 / Math.sqrt d else 0.0 end)
      val cb = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun addDiag u =
        if u >= n then ()
        else
          (if Array.sub (outDeg, u) > 0.0 then
             SparseBuild.CooBuilder.push (cb, u, u, 1.0)
           else ();
           addDiag (u + 1))
      fun addEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val isD = GraphCsr.viewEdgeDirected (vw, e)
               val rawW = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
               val w = rawW / denom
             in
               if u <> v andalso w > 0.0 then
                 let
                   val offUV = ~(w * Array.sub (invSqrtOut, u) * Array.sub (invSqrtIn, v))
                 in
                   SparseBuild.CooBuilder.push (cb, u, v, offUV);
                   if not isD then
                     let val offVU = ~(w * Array.sub (invSqrtOut, v) * Array.sub (invSqrtIn, u))
                     in SparseBuild.CooBuilder.push (cb, v, u, offVU) end
                   else ()
                 end
               else ()
             end
           else ();
           addEdges (e + 1))
    in
      addDiag 0;
      addEdges 0;
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum cb
    end

  fun laplacian {normalized : bool, weighted : bool} (vw : GraphCsr.view) : SparseMat.f64 =
    if normalized then normalizedLaplacian {weighted = weighted} vw
    else
      let
        val who = "GraphSparse.laplacian"
        val n = GraphCsr.viewNodeCount vw
        val m = GraphCsr.viewEdgeCount vw
        val (deg, _) = offDiagOutInDegrees (who, weighted, 1.0, vw)
        val cb = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
        fun addDiag u =
          if u >= n then ()
          else
            let val d = Array.sub (deg, u)
            in
              if d > 0.0 then SparseBuild.CooBuilder.push (cb, u, u, d) else ();
              addDiag (u + 1)
            end
        fun addEdges e =
          if e >= m then ()
          else
            (if GraphCsr.viewHasEdge (vw, e) then
               let
                 val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                 val isD = GraphCsr.viewEdgeDirected (vw, e)
                 val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
               in
                 if u <> v andalso w > 0.0 then
                   (SparseBuild.CooBuilder.push (cb, u, v, ~w);
                    if not isD then SparseBuild.CooBuilder.push (cb, v, u, ~w) else ())
                 else ()
               end
             else ();
             addEdges (e + 1))
      in
        addDiag 0;
        addEdges 0;
        checkFiniteMat (who, SparseBuild.CooBuilder.toCsr SparseBuild.Sum cb)
      end

  fun randomWalkLaplacian {weighted : bool} (vw : GraphCsr.view) : SparseMat.f64 =
    let
      val who = "GraphSparse.randomWalkLaplacian"
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val denom = weightDivisor (who, weighted, false, vw)
      val (deg, _) = offDiagOutInDegrees (who, weighted, denom, vw)
      val cb = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun addDiag u =
        if u >= n then ()
        else
          (if Array.sub (deg, u) > 0.0 then
             SparseBuild.CooBuilder.push (cb, u, u, 1.0)
           else ();
           addDiag (u + 1))
      fun addEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val isD = GraphCsr.viewEdgeDirected (vw, e)
               val rawW = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
               val w = rawW / denom
             in
               if u <> v andalso w > 0.0 then
                 let val du = Array.sub (deg, u)
                 in
                   if du > 0.0 then SparseBuild.CooBuilder.push (cb, u, v, ~(w / du)) else ();
                   if not isD then
                     let val dv = Array.sub (deg, v)
                     in if dv > 0.0 then SparseBuild.CooBuilder.push (cb, v, u, ~(w / dv)) else () end
                   else ()
                 end
               else ()
             end
           else ();
           addEdges (e + 1))
    in
      addDiag 0;
      addEdges 0;
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum cb
    end

  fun incidenceMatrix {weighted : bool} (vw : GraphCsr.view) : SparseMat.f64 =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val cb = SparseBuild.CooBuilder.create TensorDtype.f64 (n, m)
      fun loop e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
             in
               checkNonNegWeight ("GraphSparse.incidenceMatrix", w);
               if u <> v andalso w > 0.0 then
                 let val s = if weighted then Math.sqrt w else 1.0
                 in
                   SparseBuild.CooBuilder.push (cb, u, e, ~s);
                   SparseBuild.CooBuilder.push (cb, v, e, s)
                 end
               else ()
             end
           else ();
           loop (e + 1))
    in
      loop 0;
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum cb
    end

  fun transitionMatrix {weighted : bool} (vw : GraphCsr.view) : SparseMat.f64 =
    let
      val who = "GraphSparse.transitionMatrix"
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val denom = weightDivisor (who, weighted, true, vw)
      val deg = Array.array (n, 0.0)
      fun sumDeg e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val isD = GraphCsr.viewEdgeDirected (vw, e)
               val rawW = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
               val w = rawW / denom
             in
               if w > 0.0 then
                 (Array.update (deg, u, Array.sub (deg, u) + w);
                  if not isD andalso u <> v then
                    Array.update (deg, v, Array.sub (deg, v) + w)
                  else ())
               else ()
             end
           else ();
           sumDeg (e + 1))
      val () = sumDeg 0
      val () =
        let
          fun chk u =
            if u >= n then ()
            else if Real.isFinite (Array.sub (deg, u)) then chk (u + 1)
            else GraphError.fail (GraphError.InvalidArgument, who ^ ": accumulated vertex degree overflowed")
        in chk 0 end
      val cb = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun addEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val isD = GraphCsr.viewEdgeDirected (vw, e)
               val rawW = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
               val w = rawW / denom
             in
               if w > 0.0 then
                 let val du = Array.sub (deg, u)
                 in
                   if du > 0.0 then SparseBuild.CooBuilder.push (cb, u, v, w / du) else ();
                   if not isD andalso u <> v then
                     let val dv = Array.sub (deg, v)
                     in if dv > 0.0 then SparseBuild.CooBuilder.push (cb, v, u, w / dv) else () end
                   else ()
                 end
               else ()
             end
           else ();
           addEdges (e + 1))
    in
      addEdges 0;
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum cb
    end

  fun fromSparseAdjacency {direction : GraphCsr.direction, tol : real} (mat : SparseMat.f64) : GraphCsr.t =
    let
      val () =
        if not (Real.isFinite tol) orelse tol < 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "GraphSparse.fromSparseAdjacency: tol must be finite and >= 0")
        else ()
      val nr = SparseMat.rows mat
      val nc = SparseMat.cols mat
      val () =
        if nr <> nc then
          GraphError.fail (GraphError.InvalidArgument, "GraphSparse.fromSparseAdjacency: matrix must be square")
        else ()
      val csr = SparseMat.toCsr mat
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vs = SparseMat.valuesReal csr
      val () =
        RealVector.app (fn v =>
          if Real.isFinite v then ()
          else GraphError.fail (GraphError.InvalidArgument, "GraphSparse.fromSparseAdjacency: non-finite entry")) vs

      fun hasActiveCol (r : int, target : int) : bool =
        let
          val lo = Vector.sub (rp, r)
          val hi = Vector.sub (rp, r + 1)
          fun bs (l, h) =
            if l > h then false
            else
              let
                val mid = l + (h - l) div 2
                val c = Vector.sub (ci, mid)
              in
                if c = target then Real.abs (RealVector.sub (vs, mid)) > tol
                else if c < target then bs (mid + 1, h)
                else bs (l, mid - 1)
              end
        in
          bs (lo, hi - 1)
        end

      val acc = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
      fun scanRow r =
        if r >= nr then ()
        else
          let
            val lo = Vector.sub (rp, r)
            val hi = Vector.sub (rp, r + 1)
            fun scanIdx k =
              if k >= hi then ()
              else
                let
                  val c = Vector.sub (ci, k)
                  val v = RealVector.sub (vs, k)
                in
                  if Real.abs v > tol then
                    (case direction of
                       GraphCsr.Directed =>
                         acc := {src = r, dst = c, weight = v, directed = true} :: !acc
                     | GraphCsr.Mixed =>
                         acc := {src = r, dst = c, weight = v, directed = true} :: !acc
                     | GraphCsr.Undirected =>
                         if r <= c then
                           acc := {src = r, dst = c, weight = v, directed = false} :: !acc
                         else if not (hasActiveCol (c, r)) then
                           acc := {src = c, dst = r, weight = v, directed = false} :: !acc
                         else ())
                  else ();
                  scanIdx (k + 1)
                end
          in
            scanIdx lo;
            scanRow (r + 1)
          end
    in
      scanRow 0;
      GraphCsr.fromEdges {direction = direction, nodeCount = nr, edges = List.rev (!acc)}
    end
end
