(* Spectral community detection algorithms (`spectralBipartition`, `spectralKWay`)
   over `GraphSparse.laplacian` and `SparseEigen.eigsh`.

   Implements: GRAPH_COMMUNITY_SPECTRAL *)
structure GraphCommunitySpectral :> GRAPH_COMMUNITY_SPECTRAL =
struct
  type node_id = GraphCsr.node_id
  type partition_result = GraphCommunity.partition_result

  fun checkNonNegWeight (w : real) : unit =
    if not (Real.isFinite w) orelse w < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "edge weight must be finite and non-negative")
    else ()

  fun activeInfoAndValidate (vw : GraphCsr.view, weighted : bool)
      : int array * int * int =
    let
      val nOrig = GraphCsr.viewNodeCount vw
      val mOrig = GraphCsr.viewEdgeCount vw
      val listRev = ref ([] : int list)
      val cnt = ref 0
      fun scanN u =
        if u >= nOrig then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (cnt := !cnt + 1; listRev := u :: !listRev)
           else ();
           scanN (u + 1))
      val () = scanN 0
      fun checkE e =
        if e >= mOrig then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             checkNonNegWeight (if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0)
           else ();
           checkE (e + 1))
      val () = checkE 0
      val denseToOrig = Array.fromList (List.rev (!listRev))
    in
      (denseToOrig, !cnt, nOrig)
    end

  fun buildPartitionResult (vw : GraphCsr.view, weighted : bool,
                            origCommRaw : int array, hierarchy : GraphHierarchy.t) : partition_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val groups = IntTable.new 16
      val lists = DynArray.new (16, [] : int list)
      fun scan u =
        if u >= n then ()
        else
          let val cRaw = Array.sub (origCommRaw, u)
          in
            if GraphCsr.viewHasNode (vw, u) andalso cRaw >= 0 then
              case IntTable.find (groups, cRaw) of
                SOME idx =>
                  DynArray.update (lists, idx, u :: DynArray.sub (lists, idx))
              | NONE =>
                  let val idx = DynArray.length lists
                  in
                    IntTable.insert (groups, cRaw, idx);
                    DynArray.push (lists, [u])
                  end
            else ();
            scan (u + 1)
          end
      val () = scan 0
      val k = DynArray.length lists
      val orderedLists = Vector.tabulate (k, fn i => List.rev (DynArray.sub (lists, i)))
      val commVec = Array.array (n, ~1)
      fun assign i =
        if i >= k then ()
        else
          (List.app (fn u => Array.update (commVec, u, i)) (Vector.sub (orderedLists, i));
           assign (i + 1))
      val () = assign 0
      val commOut = Array.vector commVec
      val q = GraphCommunity.modularity {resolution = 1.0, weighted = weighted} (vw, commOut)
    in
      {
        communityOf = commOut,
        communities = orderedLists,
        count = k,
        modularity = q,
        hierarchy = hierarchy
      }
    end

  fun denseUndirectedView (vw : GraphCsr.view, n0 : int, nOrig : int) : GraphCsr.view =
    let val uvw = GraphCsr.undirectedView vw
    in
      if n0 = nOrig then uvw
      else GraphCsr.fullView (GraphCsr.materialize uvw)
    end

  fun spectralBipartition {normalized : bool, tol : real, maxIter : int, seed : Word64.word, weighted : bool}
      (vw : GraphCsr.view) : partition_result =
    let
      val () =
        if not (Real.isFinite tol) orelse tol <= 0.0 orelse maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "spectralBipartition: invalid tol or maxIter")
        else ()
      val (denseToOrig, n0, nOrig) = activeInfoAndValidate (vw, weighted)
    in
      if n0 = 0 then
        {
          communityOf = Vector.tabulate (nOrig, fn _ => ~1),
          communities = Vector.fromList [],
          count = 0,
          modularity = 0.0,
          hierarchy = GraphHierarchy.empty ()
        }
      else if n0 = 1 then
        let
          val commArr = Array.array (nOrig, ~1)
          val () = Array.update (commArr, Array.sub (denseToOrig, 0), 0)
        in
          buildPartitionResult (vw, weighted, commArr, GraphHierarchy.flat 1)
        end
      else
        let
          val denseVw = denseUndirectedView (vw, n0, nOrig)
          val lap = GraphSparse.laplacian {normalized = normalized, weighted = weighted} denseVw
          val eig = SparseEigen.eigsh {
            k = 2, which = SparseEigen.SmallestAlg, tol = tol,
            maxIter = Int.max (1, maxIter), ncv = NONE,
            mode = SparseEigen.ModeRegular, seed = seed
          } {a = lap, b = NONE}
          val vecs = #vectors eig
          val evals = Tensor.toRealVector (#values eig)
          val dCols = case Tensor.shape vecs of [_, c] => c | _ => 0
          val adjDeg = Vector.tabulate (n0, fn u =>
            GraphCsr.viewFoldOut (fn (v, e, acc) =>
              if v <> u then
                let val w = if weighted then GraphCsr.viewEdgeWeight (denseVw, e) else 1.0
                in acc + w end
              else acc) 0.0 (denseVw, u))
          val totalVol = Vector.foldl op+ 0.0 adjDeg

          fun isBetterCut (scA : real, balA : real, szA : int,
                           scB : real, balB : real, szB : int) : bool =
            if not (Real.isFinite scB) then true
            else if scA < scB - 1.0e~14 then true
            else if scB < scA - 1.0e~14 then false
            else if balA > balB then true
            else if balB > balA then false
            else szA > szB

          fun sweepColumn (colIdx : int) : real * real * int * int array * int =
            let
              val rawVec =
                Tensor.toVector (Tensor.contiguous (Tensor.slice (vecs, [Tensor.All, Tensor.Idx colIdx])))
              (* For normalized Laplacian L_sym = I - D^(-1/2) A D^(-1/2), the generalized
                 Fiedler vector for conductance sweep is u = D^(-1/2) v (keep isolated entries). *)
              val sweepVec =
                if normalized then
                  Vector.tabulate (n0, fn i =>
                    let val d = Vector.sub (adjDeg, i)
                    in
                      if d > 0.0 then Vector.sub (rawVec, i) / Math.sqrt d
                      else Vector.sub (rawVec, i)
                    end)
                else rawVec
              val sorted = Array.tabulate (n0, fn i => i)
              val () = ArraySort.sort (fn (a, b) =>
                case Real.compare (Vector.sub (sweepVec, a), Vector.sub (sweepVec, b)) of
                  EQUAL => Int.compare (a, b)
                | ord => ord) sorted
              val posOf = Array.array (n0, 0)
              val () =
                let fun set i = if i >= n0 then () else (Array.update (posOf, Array.sub (sorted, i), i); set (i + 1))
                in set 0 end
              val cutVal = ref 0.0
              val volA = ref 0.0
              val bestSplit = ref 1
              val bestScore = ref Real.posInf
              val bestBal = ref ~1.0
              val bestMinSz = ref 0
              fun sweep idx =
                if idx >= n0 - 1 then ()
                else
                  let
                    val u = Array.sub (sorted, idx)
                    val () = volA := !volA + Vector.sub (adjDeg, u)
                    val () =
                      GraphCsr.viewFoldOut (fn (v, e, ()) =>
                        if v <> u then
                          let val w = if weighted then GraphCsr.viewEdgeWeight (denseVw, e) else 1.0
                          in
                            if Array.sub (posOf, v) <= idx then cutVal := !cutVal - w
                            else cutVal := !cutVal + w
                          end
                        else ()) () (denseVw, u)
                    val cut = Real.max (0.0, !cutVal)
                    val va = !volA
                    val vb = Real.max (0.0, totalVol - va)
                    val minSz = Int.min (idx + 1, n0 - idx - 1)
                    val (score, bal) =
                      if normalized then
                        let val denom = Real.min (va, vb)
                        in
                          if denom > 0.0 then (cut / denom, denom)
                          else (cut, 0.0)
                        end
                      else
                        let val sz = Real.fromInt minSz
                        in (cut / sz, sz) end
                  in
                    if idx = 0 orelse isBetterCut (score, bal, minSz, !bestScore, !bestBal, !bestMinSz) then
                      (bestScore := score; bestBal := bal; bestMinSz := minSz; bestSplit := idx + 1)
                    else ();
                    sweep (idx + 1)
                  end
              val () = sweep 0
            in
              (!bestScore, !bestBal, !bestMinSz, sorted, !bestSplit)
            end

          val (sorted, split) =
            if dCols >= 2 then
              let
                val (s1, b1, z1, arr1, sp1) = sweepColumn 1
                val degNullspace =
                  RealVector.length evals >= 2 andalso RealVector.sub (evals, 1) <= 1.0e~8
              in
                if degNullspace then
                  let val (s0, b0, z0, arr0, sp0) = sweepColumn 0
                  in
                    if isBetterCut (s0, b0, z0, s1, b1, z1) then (arr0, sp0)
                    else (arr1, sp1)
                  end
                else
                  (arr1, sp1)
              end
            else
              let val (_, _, _, arr0, sp0) = sweepColumn 0
              in (arr0, sp0) end

          val commArr = Array.array (nOrig, ~1)
          fun assign idx =
            if idx >= n0 then ()
            else
              let
                val u = Array.sub (sorted, idx)
                val c = if idx < split then 0 else 1
              in
                Array.update (commArr, Array.sub (denseToOrig, u), c);
                assign (idx + 1)
              end
          val () = assign 0
        in
          buildPartitionResult (vw, weighted, commArr, GraphHierarchy.flat n0)
        end
    end

  fun spectralKWay {k : int, normalized : bool, tol : real, maxIter : int, seed : Word64.word, weighted : bool}
      (vw : GraphCsr.view) : partition_result =
    let
      val () =
        if k <= 0 orelse not (Real.isFinite tol) orelse tol <= 0.0 orelse maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "spectralKWay: invalid k, tol, or maxIter")
        else ()
      val (denseToOrig, n0, nOrig) = activeInfoAndValidate (vw, weighted)
    in
      if n0 = 0 then
        {
          communityOf = Vector.tabulate (nOrig, fn _ => ~1),
          communities = Vector.fromList [],
          count = 0,
          modularity = 0.0,
          hierarchy = GraphHierarchy.empty ()
        }
      else if k = 1 orelse n0 = 1 then
        let
          val commArr = Array.array (nOrig, ~1)
          fun set i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), 0); set (i + 1))
          val () = set 0
        in
          buildPartitionResult (vw, weighted, commArr, GraphHierarchy.flat n0)
        end
      else if k >= n0 then
        let
          val commArr = Array.array (nOrig, ~1)
          fun set i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), i); set (i + 1))
          val () = set 0
        in
          buildPartitionResult (vw, weighted, commArr, GraphHierarchy.flat n0)
        end
      else
        let
          val denseVw = denseUndirectedView (vw, n0, nOrig)
          val lap = GraphSparse.laplacian {normalized = normalized, weighted = weighted} denseVw
          val eig = SparseEigen.eigsh {
            k = k, which = SparseEigen.SmallestAlg, tol = tol,
            maxIter = Int.max (1, maxIter), ncv = NONE,
            mode = SparseEigen.ModeRegular, seed = seed
          } {a = lap, b = NONE}
          val vecs = #vectors eig
          val d = case Tensor.shape vecs of [_, c] => c | _ => 0
          val vecsRv = Tensor.toRealVector (Tensor.contiguous vecs)
          val pts = Array.tabulate (n0, fn i =>
            let
              val row = Array.tabulate (d, fn j => RealVector.sub (vecsRv, i * d + j))
            in
              if normalized then
                let
                  val sq = Array.foldl (fn (x, acc) => acc + x * x) 0.0 row
                  val nm = Math.sqrt sq
                in
                  if nm > 1.0e~12 then
                    let fun sc j = if j >= d then () else (Array.update (row, j, Array.sub (row, j) / nm); sc (j + 1))
                    in sc 0 end
                  else ()
                end
              else ();
              row
            end)
          fun sqDist (a : real array, b : real array) : real =
            let
              fun lp (j, acc) =
                if j >= d then acc
                else let val diff = Array.sub (a, j) - Array.sub (b, j) in lp (j + 1, acc + diff * diff) end
            in lp (0, 0.0) end
          val rng = ref (Random.fromSeed seed)

          fun runKMeansOnce () : int array * real =
            let
              val centers = Array.tabulate (k, fn _ => Array.array (d, 0.0))
              val () =
                let
                  val (c0, g') = Random.int (0, n0 - 1) (!rng)
                  val () = rng := g'
                  val p0 = Array.sub (pts, c0)
                  fun cp j = if j >= d then () else (Array.update (Array.sub (centers, 0), j, Array.sub (p0, j)); cp (j + 1))
                in cp 0 end
              val minD2 = Array.tabulate (n0, fn i => sqDist (Array.sub (pts, i), Array.sub (centers, 0)))
              fun initKMeans c =
                if c >= k then ()
                else
                  let
                    val sumD = Array.foldl op+ 0.0 minD2
                    val chosen =
                      if sumD <= 1.0e~30 then c mod n0
                      else
                        let
                          val (u, g') = Random.real (!rng)
                          val () = rng := g'
                          val target = u * sumD
                          fun scan (i, acc) =
                            if i >= n0 - 1 then i
                            else
                              let val acc' = acc + Array.sub (minD2, i)
                              in if acc' >= target then i else scan (i + 1, acc') end
                        in scan (0, 0.0) end
                    val pc = Array.sub (pts, chosen)
                    val cc = Array.sub (centers, c)
                    fun cp j = if j >= d then () else (Array.update (cc, j, Array.sub (pc, j)); cp (j + 1))
                    val () = cp 0
                    fun upd i =
                      if i >= n0 then ()
                      else
                        let val ds = sqDist (Array.sub (pts, i), cc)
                        in if ds < Array.sub (minD2, i) then Array.update (minD2, i, ds) else (); upd (i + 1) end
                  in
                    upd 0;
                    initKMeans (c + 1)
                  end
              val () = initKMeans 1

              val assign = Array.array (n0, 0)
              val ptD2 = Array.array (n0, 0.0)
              val counts = Array.array (k, 0)
              val sums = Array.tabulate (k, fn _ => Array.array (d, 0.0))
              fun lloyd iter =
                if iter >= 100 then ()
                else
                  let
                    val changed = ref false
                    fun clr c =
                      if c >= k then ()
                      else
                        (Array.update (counts, c, 0);
                         let val sc = Array.sub (sums, c)
                             fun z j = if j >= d then () else (Array.update (sc, j, 0.0); z (j + 1))
                         in z 0 end;
                         clr (c + 1))
                    val () = clr 0
                    fun assignPts i =
                      if i >= n0 then ()
                      else
                        let
                          val pi = Array.sub (pts, i)
                          fun best (c, bc, bd) =
                            if c >= k then (bc, bd)
                            else
                              let val ds = sqDist (pi, Array.sub (centers, c))
                              in if ds < bd then best (c + 1, c, ds) else best (c + 1, bc, bd) end
                          val (cNew, dNew) = best (1, 0, sqDist (pi, Array.sub (centers, 0)))
                          val sc = Array.sub (sums, cNew)
                          fun add j = if j >= d then () else (Array.update (sc, j, Array.sub (sc, j) + Array.sub (pi, j)); add (j + 1))
                        in
                          if cNew <> Array.sub (assign, i) then
                            (Array.update (assign, i, cNew); changed := true)
                          else ();
                          Array.update (ptD2, i, dNew);
                          Array.update (counts, cNew, Array.sub (counts, cNew) + 1);
                          add 0;
                          assignPts (i + 1)
                        end
                    val () = assignPts 0
                    fun findFarthest () =
                      let
                        fun lp (i, bestI, bestD) =
                          if i >= n0 then (bestI, bestD)
                          else
                            let val di = Array.sub (ptD2, i)
                            in if di > bestD then lp (i + 1, i, di) else lp (i + 1, bestI, bestD) end
                      in lp (0, 0, ~1.0) end
                    fun updCenters c =
                      if c >= k then ()
                      else
                        let val cnt = Array.sub (counts, c)
                        in
                          if cnt > 0 then
                            let
                              val rCnt = Real.fromInt cnt
                              val cc = Array.sub (centers, c)
                              val sc = Array.sub (sums, c)
                              fun dv j = if j >= d then () else (Array.update (cc, j, Array.sub (sc, j) / rCnt); dv (j + 1))
                            in dv 0 end
                          else
                            let
                              val (farI, farD) = findFarthest ()
                            in
                              if farD > 0.0 then
                                let
                                  val pf = Array.sub (pts, farI)
                                  val cc = Array.sub (centers, c)
                                  fun cp j = if j >= d then () else (Array.update (cc, j, Array.sub (pf, j)); cp (j + 1))
                                in
                                  cp 0;
                                  Array.update (ptD2, farI, 0.0);
                                  changed := true
                                end
                              else ()
                            end;
                          updCenters (c + 1)
                        end
                    val () = updCenters 0
                  in
                    if !changed then lloyd (iter + 1) else ()
                  end
              val () = lloyd 0
              val sse =
                let
                  fun sumSse (i, acc) =
                    if i >= n0 then acc
                    else sumSse (i + 1, acc + sqDist (Array.sub (pts, i), Array.sub (centers, Array.sub (assign, i))))
                in sumSse (0, 0.0) end
            in
              (assign, sse)
            end

          val bestAssign =
            if d = 0 then Array.tabulate (n0, fn i => i mod k)
            else
              let
                val (a0, s0) = runKMeansOnce ()
                fun trials (t, bestA, bestS) =
                  if t >= 5 then bestA
                  else
                    let val (a, s) = runKMeansOnce ()
                    in if s < bestS then trials (t + 1, a, s) else trials (t + 1, bestA, bestS) end
              in
                trials (1, a0, s0)
              end

          val commArr = Array.array (nOrig, ~1)
          val () =
            let fun wr i = if i >= n0 then () else (Array.update (commArr, Array.sub (denseToOrig, i), Array.sub (bestAssign, i)); wr (i + 1))
            in wr 0 end
        in
          buildPartitionResult (vw, weighted, commArr, GraphHierarchy.flat n0)
        end
    end
end
