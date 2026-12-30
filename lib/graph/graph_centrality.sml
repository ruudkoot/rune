(* Degree, PageRank, HITS, eigenvector, Katz, exact Brandes, adaptive Kadabra
   betweenness, closeness, harmonic, eccentricity, and coreness centralities.

   Implements: GRAPH_CENTRALITY *)
structure GraphCentrality :> GRAPH_CENTRALITY =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  datatype degree_mode =
      InDegree
    | OutDegree
    | TotalDegree

  type pagerank_options = {
    damping : real,
    tol : real,
    maxIter : int,
    teleport : real vector option,
    weighted : bool
  }

  type eigen_options = {
    tol : real,
    maxIter : int,
    seed : Word64.word
  }

  type katz_options = {
    alpha : real,
    beta : real vector option,
    tol : real,
    maxIter : int,
    normalized : bool
  }

  type kadabra_options = {
    epsilon : real,
    delta : real,
    seed : Word64.word,
    normalized : bool,
    weighted : bool,
    maxSamples : int option
  }

  type hits_result = {
    hubs : real vector,
    authorities : real vector,
    iterations : int,
    converged : bool
  }

  type iterative_result = {
    scores : real vector,
    iterations : int,
    residual : real,
    converged : bool
  }

  type betweenness_result = {
    nodes : real vector,
    edges : real vector
  }

  type kadabra_result = {
    scores : real vector,
    samples : int,
    epsilon : real,
    delta : real
  }

  val defaultPagerank : pagerank_options = {
    damping = 0.85,
    tol = 1.0e~10,
    maxIter = 200,
    teleport = NONE,
    weighted = true
  }

  val defaultEigen : eigen_options = {
    tol = 1.0e~10,
    maxIter = 500,
    seed = 0w1
  }

  val defaultKatz : katz_options = {
    alpha = 0.1,
    beta = NONE,
    tol = 1.0e~10,
    maxIter = 500,
    normalized = false
  }

  val defaultKadabra : kadabra_options = {
    epsilon = 0.05,
    delta = 0.05,
    seed = 0w1,
    normalized = true,
    weighted = false,
    maxSamples = NONE
  }

  (* ---- Internal Helpers ---- *)

  fun activeInfo (vw : GraphCsr.view) : bool array * int array * int =
    let
      val n = GraphCsr.viewNodeCount vw
      val active = Array.array (n, false)
      val listRev = ref ([] : int list)
      fun scan u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (Array.update (active, u, true); listRev := u :: !listRev)
           else ();
           scan (u + 1))
      val () = scan 0
      val actArr = Array.fromList (List.rev (!listRev))
    in
      (active, actArr, Array.length actArr)
    end

  fun checkNonNegWeight (w : real) : unit =
    if not (Real.isFinite w) orelse w < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "edge weight must be finite and non-negative")
    else ()

  fun checkPosWeight (w : real) : unit =
    if not (Real.isFinite w) orelse w <= 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "edge weight must be finite and strictly positive")
    else ()

  (* 4-ary min-heap indexed by node_id *)
  type heap4 = {
    n : int,
    pos : int array,
    keys : real array,
    heap : int array,
    size : int ref
  }

  fun newHeap4 (n : int) : heap4 =
    {
      n = n,
      pos = Array.array (n, ~1),
      keys = Array.array (n, Real.posInf),
      heap = Array.array (n, 0),
      size = ref 0
    }

  fun resetHeap4 (hp : heap4) : unit =
    let
      val sz = !(#size hp)
      val h = #heap hp
      val pos = #pos hp
      fun clr i =
        if i >= sz then ()
        else (Array.update (pos, Array.sub (h, i), ~1); clr (i + 1))
    in
      clr 0;
      #size hp := 0
    end

  fun heap4Swap (hp : heap4, i : int, j : int) : unit =
    let
      val h = #heap hp
      val pos = #pos hp
      val u = Array.sub (h, i)
      val v = Array.sub (h, j)
    in
      Array.update (h, i, v);
      Array.update (h, j, u);
      Array.update (pos, v, i);
      Array.update (pos, u, j)
    end

  fun heap4SiftUp (hp : heap4, i0 : int) : unit =
    let
      val h = #heap hp
      val keys = #keys hp
      val pos = #pos hp
      val v = Array.sub (h, i0)
      val kv = Array.sub (keys, v)
      fun loop i =
        if i = 0 then (Array.update (h, 0, v); Array.update (pos, v, 0))
        else
          let
            val p = (i - 1) div 4
            val u = Array.sub (h, p)
          in
            if kv < Array.sub (keys, u) then
              (Array.update (h, i, u); Array.update (pos, u, i); loop p)
            else
              (Array.update (h, i, v); Array.update (pos, v, i))
          end
    in
      loop i0
    end

  fun heap4SiftDown (hp : heap4, i0 : int) : unit =
    let
      val sz = !(#size hp)
      val h = #heap hp
      val keys = #keys hp
      val pos = #pos hp
      val v = Array.sub (h, i0)
      val kv = Array.sub (keys, v)
      fun loop i =
        let val c0 = 4 * i + 1
        in
          if c0 >= sz then (Array.update (h, i, v); Array.update (pos, v, i))
          else
            let
              val cEnd = Int.min (sz, c0 + 4)
              fun bestChild (c, bestC, bestK) =
                if c >= cEnd then (bestC, bestK)
                else
                  let val kc = Array.sub (keys, Array.sub (h, c))
                  in if kc < bestK then bestChild (c + 1, c, kc) else bestChild (c + 1, bestC, bestK) end
              val (bc, bk) = bestChild (c0 + 1, c0, Array.sub (keys, Array.sub (h, c0)))
            in
              if bk < kv then
                let val u = Array.sub (h, bc)
                in Array.update (h, i, u); Array.update (pos, u, i); loop bc end
              else
                (Array.update (h, i, v); Array.update (pos, v, i))
            end
        end
    in
      if i0 < sz then loop i0 else ()
    end

  fun heap4PushOrDecrease (hp : heap4, v : int, k : real) : unit =
    let
      val p = Array.sub (#pos hp, v)
    in
      if p >= 0 then
        if k < Array.sub (#keys hp, v) then
          (Array.update (#keys hp, v, k); heap4SiftUp (hp, p))
        else ()
      else
        let val sz = !(#size hp)
        in
          Array.update (#keys hp, v, k);
          Array.update (#heap hp, sz, v);
          Array.update (#pos hp, v, sz);
          #size hp := sz + 1;
          heap4SiftUp (hp, sz)
        end
    end

  fun heap4PeekMin (hp : heap4) : (int * real) option =
    if !(#size hp) = 0 then NONE
    else
      let val u = Array.sub (#heap hp, 0)
      in SOME (u, Array.sub (#keys hp, u)) end

  fun heap4PopMin (hp : heap4) : (int * real) option =
    let val sz = !(#size hp)
    in
      if sz = 0 then NONE
      else
        let
          val h = #heap hp
          val pos = #pos hp
          val minV = Array.sub (h, 0)
          val minK = Array.sub (#keys hp, minV)
          val sz' = sz - 1
        in
          Array.update (pos, minV, ~1);
          #size hp := sz';
          if sz' > 0 then
            let val last = Array.sub (h, sz')
            in
              Array.update (h, 0, last);
              Array.update (pos, last, 0);
              heap4SiftDown (hp, 0)
            end
          else ();
          SOME (minV, minK)
        end
    end

  (* ---- Degree & Weighted Strength ---- *)

  fun degree (mode : degree_mode) (vw : GraphCsr.view) : int vector =
    let
      val n = GraphCsr.viewNodeCount vw
      val dir = GraphCsr.viewDirection vw
    in
      case (mode, dir) of
        (OutDegree, _) => Vector.tabulate (n, fn u => GraphCsr.viewOutDegree (vw, u))
      | (InDegree, _) => Vector.tabulate (n, fn u => GraphCsr.viewInDegree (vw, u))
      | (TotalDegree, GraphCsr.Undirected) =>
          Vector.tabulate (n, fn u => GraphCsr.viewOutDegree (vw, u))
      | (TotalDegree, GraphCsr.Directed) =>
          Vector.tabulate (n, fn u =>
            GraphCsr.viewOutDegree (vw, u) + GraphCsr.viewInDegree (vw, u))
      | (TotalDegree, GraphCsr.Mixed) =>
          let
            val deg = Array.array (n, 0)
            val m = GraphCsr.viewEdgeCount vw
            fun loop e =
              if e >= m then ()
              else
                (if GraphCsr.viewHasEdge (vw, e) then
                   let
                     val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                     val isD = GraphCsr.viewEdgeDirected (vw, e)
                   in
                     Array.update (deg, u, Array.sub (deg, u) + 1);
                     if isD orelse u <> v then
                       Array.update (deg, v, Array.sub (deg, v) + 1)
                     else ()
                   end
                 else ();
                 loop (e + 1))
          in
            loop 0;
            Array.vector deg
          end
    end

  fun weightedStrength (mode : degree_mode) (vw : GraphCsr.view) : real vector =
    let
      val n = GraphCsr.viewNodeCount vw
      val dir = GraphCsr.viewDirection vw
    in
      case (mode, dir) of
        (OutDegree, _) =>
          Vector.tabulate (n, fn u =>
            if not (GraphCsr.viewHasNode (vw, u)) then 0.0
            else GraphCsr.viewFoldOut (fn (_, e, acc) =>
              acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 (vw, u))
      | (InDegree, _) =>
          Vector.tabulate (n, fn u =>
            if not (GraphCsr.viewHasNode (vw, u)) then 0.0
            else GraphCsr.viewFoldIn (fn (_, e, acc) =>
              acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 (vw, u))
      | (TotalDegree, GraphCsr.Undirected) =>
          Vector.tabulate (n, fn u =>
            if not (GraphCsr.viewHasNode (vw, u)) then 0.0
            else GraphCsr.viewFoldOut (fn (_, e, acc) =>
              acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 (vw, u))
      | (TotalDegree, GraphCsr.Directed) =>
          Vector.tabulate (n, fn u =>
            if not (GraphCsr.viewHasNode (vw, u)) then 0.0
            else
              let
                val outS = GraphCsr.viewFoldOut (fn (_, e, acc) =>
                  acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 (vw, u)
                val inS = GraphCsr.viewFoldIn (fn (_, e, acc) =>
                  acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 (vw, u)
              in outS + inS end)
      | (TotalDegree, GraphCsr.Mixed) =>
          let
            val str = Array.array (n, 0.0)
            val m = GraphCsr.viewEdgeCount vw
            fun loop e =
              if e >= m then ()
              else
                (if GraphCsr.viewHasEdge (vw, e) then
                   let
                     val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                     val isD = GraphCsr.viewEdgeDirected (vw, e)
                     val w = GraphCsr.viewEdgeWeight (vw, e)
                   in
                     Array.update (str, u, Array.sub (str, u) + w);
                     if isD orelse u <> v then
                       Array.update (str, v, Array.sub (str, v) + w)
                     else ()
                   end
                 else ();
                 loop (e + 1))
          in
            loop 0;
            Array.vector str
          end
    end

  (* ---- PageRank ---- *)

  fun pageRank (opts : pagerank_options) (vw : GraphCsr.view) : iterative_result =
    let
      val d = #damping opts
      val tol = #tol opts
      val maxIter = #maxIter opts
      val weighted = #weighted opts
      val () =
        if not (Real.isFinite d) orelse d <= 0.0 orelse d >= 1.0 then
          GraphError.fail (GraphError.InvalidArgument, "pageRank: damping must be in (0, 1)")
        else if not (Real.isFinite tol) orelse tol <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "pageRank: tol must be positive and finite")
        else if maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "pageRank: maxIter must be non-negative")
        else ()
      val n = GraphCsr.viewNodeCount vw
      val (active, actArr, nAct) = activeInfo vw
    in
      if nAct = 0 then
        {scores = Vector.tabulate (n, fn _ => 0.0), iterations = 0, residual = 0.0, converged = true}
      else
        let
          val pers = Array.array (n, 0.0)
          val () =
            case #teleport opts of
              NONE =>
                let val p0 = 1.0 / Real.fromInt nAct
                in
                  let fun set i = if i >= nAct then () else (Array.update (pers, Array.sub (actArr, i), p0); set (i + 1))
                  in set 0 end
                end
            | SOME tv =>
                if Vector.length tv <> n then
                  GraphError.fail (GraphError.InvalidArgument, "pageRank: teleport length mismatch")
                else
                  let
                    val sumRef = ref 0.0
                    fun scan i =
                      if i >= nAct then ()
                      else
                        let
                          val u = Array.sub (actArr, i)
                          val v = Vector.sub (tv, u)
                        in
                          if not (Real.isFinite v) orelse v < 0.0 then
                            GraphError.fail (GraphError.InvalidArgument, "pageRank: invalid teleport weight")
                          else
                            (Array.update (pers, u, v);
                             sumRef := !sumRef + v;
                             scan (i + 1))
                        end
                    val () = scan 0
                    val s = !sumRef
                  in
                    if not (Real.isFinite s) orelse s <= 0.0 then
                      GraphError.fail (GraphError.InvalidArgument, "pageRank: teleport vector has invalid sum")
                    else
                      let fun norm i = if i >= nAct then () else
                            let val u = Array.sub (actArr, i)
                            in Array.update (pers, u, Array.sub (pers, u) / s); norm (i + 1) end
                      in norm 0 end
                  end

          (* Build flat transition CSR over active nodes *)
          val outW = Array.array (n, 0.0)
          val outPtr = Array.array (n + 1, 0)
          val totalOut = ref 0
          fun countLoop i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (actArr, i)
                val cnt = ref 0
                val wSum = ref 0.0
              in
                GraphCsr.viewFoldOut (fn (_, e, ()) =>
                  let val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                  in
                    checkNonNegWeight w;
                    cnt := !cnt + 1;
                    wSum := !wSum + w
                  end) () (vw, u);
                if not (Real.isFinite (!wSum)) then
                  GraphError.fail (GraphError.InvalidArgument, "pageRank: outgoing edge weight sum overflow")
                else ();
                Array.update (outW, u, !wSum);
                Array.update (outPtr, u, !cnt);
                totalOut := !totalOut + !cnt;
                countLoop (i + 1)
              end
          val () = countLoop 0
          fun prefix (u, acc) =
            if u >= n then Array.update (outPtr, n, acc)
            else
              let val c = Array.sub (outPtr, u)
              in Array.update (outPtr, u, acc); prefix (u + 1, acc + c) end
          val () = prefix (0, 0)
          val nnzOut = !totalOut
          val outDst = Array.array (nnzOut, 0)
          val outProb = Array.array (nnzOut, 0.0)
          fun fillLoop i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (actArr, i)
                val wu = Array.sub (outW, u)
                val cur = ref (Array.sub (outPtr, u))
              in
                if wu > 0.0 then
                  GraphCsr.viewFoldOut (fn (v, e, ()) =>
                    let
                      val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                      val idx = !cur
                    in
                      Array.update (outDst, idx, v);
                      Array.update (outProb, idx, w / wu);
                      cur := idx + 1
                    end) () (vw, u)
                else ();
                fillLoop (i + 1)
              end
          val () = fillLoop 0

          val danglingNodesRev = ref ([] : int list)
          val () =
            let fun findD i = if i >= nAct then () else
                  let val u = Array.sub (actArr, i)
                  in if Array.sub (outW, u) <= 0.0 then danglingNodesRev := u :: !danglingNodesRev else ();
                     findD (i + 1) end
            in findD 0 end
          val danglingArr = Array.fromList (List.rev (!danglingNodesRev))
          val nDang = Array.length danglingArr

          val rCur = Array.tabulate (n, fn u => Array.sub (pers, u))
          val rNext = Array.array (n, 0.0)

          fun step (iter, prevRes) =
            if iter >= maxIter then
              {scores = Array.vector rCur, iterations = iter, residual = prevRes, converged = prevRes < tol}
            else
              let
                val dSum =
                  let
                    fun sumD (i, acc) =
                      if i >= nDang then acc
                      else sumD (i + 1, acc + Array.sub (rCur, Array.sub (danglingArr, i)))
                  in sumD (0, 0.0) end
                val baseFactor = (1.0 - d) + d * dSum
                fun initNext i =
                  if i >= nAct then ()
                  else
                    let val u = Array.sub (actArr, i)
                    in Array.update (rNext, u, baseFactor * Array.sub (pers, u)); initNext (i + 1) end
                val () = initNext 0
                fun pushOut i =
                  if i >= nAct then ()
                  else
                    let
                      val u = Array.sub (actArr, i)
                      val ru = d * Array.sub (rCur, u)
                    in
                      if ru > 0.0 andalso Array.sub (outW, u) > 0.0 then
                        let
                          val lo = Array.sub (outPtr, u)
                          val hi = Array.sub (outPtr, u + 1)
                          fun inner k =
                            if k >= hi then ()
                            else
                              let
                                val v = Array.sub (outDst, k)
                                val p = Array.sub (outProb, k)
                              in
                                Array.update (rNext, v, Array.sub (rNext, v) + ru * p);
                                inner (k + 1)
                              end
                        in inner lo end
                      else ();
                      pushOut (i + 1)
                    end
                val () = pushOut 0
                val res =
                  let
                    fun diff (i, acc) =
                      if i >= nAct then acc
                      else
                        let
                          val u = Array.sub (actArr, i)
                          val nxt = Array.sub (rNext, u)
                          val cur = Array.sub (rCur, u)
                        in
                          Array.update (rCur, u, nxt);
                          diff (i + 1, acc + Real.abs (nxt - cur))
                        end
                  in diff (0, 0.0) end
              in
                if res < tol then
                  {scores = Array.vector rCur, iterations = iter + 1, residual = res, converged = true}
                else
                  step (iter + 1, res)
              end
        in
          step (0, Real.posInf)
        end
    end

  (* ---- Direct CSR Adjacency Helpers ---- *)

  fun validateWeightedEdgesAndCheck (vw : GraphCsr.view, weighted : bool) : bool =
    let
      val m = GraphCsr.viewEdgeCount vw
      val hasAny = ref false
      fun lp e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             (hasAny := true;
              checkNonNegWeight (if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0))
           else ();
           lp (e + 1))
    in
      lp 0;
      !hasAny
    end

  fun maxInRowSum (vw : GraphCsr.view, actArr : int array, nAct : int, weighted : bool) : real =
    let
      fun lp (i, mx) =
        if i >= nAct then mx
        else
          let
            val u = Array.sub (actArr, i)
            val s =
              GraphCsr.viewFoldIn (fn (_, e, acc) =>
                acc + (if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0)) 0.0 (vw, u)
          in
            lp (i + 1, Real.max (mx, s))
          end
    in
      lp (0, 0.0)
    end

  fun matVecOutInto (vw : GraphCsr.view, actArr : int array, nAct : int, weighted : bool,
                     src : real array, dst : real array) : unit =
    let
      fun lp i =
        if i >= nAct then ()
        else
          let
            val u = Array.sub (actArr, i)
            val s =
              GraphCsr.viewFoldOut (fn (v, e, acc) =>
                let val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                in acc + w * Array.sub (src, v) end) 0.0 (vw, u)
          in
            Array.update (dst, u, s);
            lp (i + 1)
          end
    in
      lp 0
    end

  fun matVecInInto (vw : GraphCsr.view, actArr : int array, nAct : int, weighted : bool,
                    src : real array, dst : real array) : unit =
    let
      fun lp i =
        if i >= nAct then ()
        else
          let
            val u = Array.sub (actArr, i)
            val s =
              GraphCsr.viewFoldIn (fn (v, e, acc) =>
                let val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                in acc + w * Array.sub (src, v) end) 0.0 (vw, u)
          in
            Array.update (dst, u, s);
            lp (i + 1)
          end
    in
      lp 0
    end

  fun l2NormVec (v : real vector) : real =
    let
      val mx = Vector.foldl (fn (x, m) => Real.max (m, Real.abs x)) 0.0 v
    in
      if not (Real.isFinite mx) then mx
      else if mx <= 0.0 then 0.0
      else
        mx * Math.sqrt (Vector.foldl (fn (x, acc) =>
          let val r = x / mx in acc + r * r end) 0.0 v)
    end

  fun normalizeL2 (v : real vector) : real vector =
    let val nm = l2NormVec v
    in
      if not (Real.isFinite nm) orelse nm <= 0.0 then v
      else Vector.map (fn x => x / nm) v
    end

  fun l2NormArr (a : real array, actArr : int array, nAct : int) : real =
    let
      fun findMax (i, mx) =
        if i >= nAct then mx
        else findMax (i + 1, Real.max (mx, Real.abs (Array.sub (a, Array.sub (actArr, i)))))
      val mx = findMax (0, 0.0)
    in
      if not (Real.isFinite mx) then mx
      else if mx <= 0.0 then 0.0
      else
        let
          fun lp (i, acc) =
            if i >= nAct then mx * Math.sqrt acc
            else
              let val r = Array.sub (a, Array.sub (actArr, i)) / mx
              in lp (i + 1, acc + r * r) end
        in
          lp (0, 0.0)
        end
    end

  fun normalizeL2ArrInPlace (a : real array, actArr : int array, nAct : int) : unit =
    let val nm = l2NormArr (a, actArr, nAct)
    in
      if not (Real.isFinite nm) orelse nm <= 0.0 then ()
      else
        let
          fun lp i =
            if i >= nAct then ()
            else
              let val u = Array.sub (actArr, i)
              in Array.update (a, u, Array.sub (a, u) / nm); lp (i + 1) end
        in
          lp 0
        end
    end

  fun l2DiffArr (a : real array, b : real array, actArr : int array, nAct : int) : real =
    let
      fun findMax (i, mx) =
        if i >= nAct then mx
        else
          let val u = Array.sub (actArr, i)
          in findMax (i + 1, Real.max (mx, Real.abs (Array.sub (a, u) - Array.sub (b, u)))) end
      val mx = findMax (0, 0.0)
    in
      if not (Real.isFinite mx) then mx
      else if mx <= 0.0 then 0.0
      else
        let
          fun lp (i, acc) =
            if i >= nAct then mx * Math.sqrt acc
            else
              let
                val u = Array.sub (actArr, i)
                val r = (Array.sub (a, u) - Array.sub (b, u)) / mx
              in
                lp (i + 1, acc + r * r)
              end
        in
          lp (0, 0.0)
        end
    end

  fun dotArr (a : real array, b : real array, actArr : int array, nAct : int) : real =
    let
      fun lp (i, acc) =
        if i >= nAct then acc
        else
          let val u = Array.sub (actArr, i)
          in lp (i + 1, acc + Array.sub (a, u) * Array.sub (b, u)) end
    in
      lp (0, 0.0)
    end

  (* ---- HITS ---- *)

  fun hits (opts : eigen_options) (vw : GraphCsr.view) : hits_result =
    let
      val tol = #tol opts
      val maxIter = #maxIter opts
      val () =
        if not (Real.isFinite tol) orelse tol <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "hits: tol must be positive and finite")
        else if maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "hits: maxIter must be non-negative")
        else ()
      val n = GraphCsr.viewNodeCount vw
      val (active, actArr, nAct) = activeInfo vw
      val hasEdge = validateWeightedEdgesAndCheck (vw, true)
    in
      if nAct = 0 orelse not hasEdge then
        let val zeros = Vector.tabulate (n, fn _ => 0.0)
        in {hubs = zeros, authorities = zeros, iterations = 0, converged = true} end
      else
        let
          val initVal = 1.0 / Math.sqrt (Real.fromInt nAct)
          val aCur = Array.tabulate (n, fn u => if Array.sub (active, u) then initVal else 0.0)
          val hCur = Array.array (n, 0.0)
          val hNext = Array.array (n, 0.0)
          val aNext = Array.array (n, 0.0)
          fun loop (iter, hC, aC, hN, aN) =
            if iter >= maxIter then
              {hubs = Array.vector hC, authorities = Array.vector aC, iterations = iter, converged = false}
            else
              let
                val () = matVecOutInto (vw, actArr, nAct, true, aC, hN)
                val () = normalizeL2ArrInPlace (hN, actArr, nAct)
                val () = matVecInInto (vw, actArr, nAct, true, hN, aN)
                val () = normalizeL2ArrInPlace (aN, actArr, nAct)
                val dh = l2DiffArr (hN, hC, actArr, nAct)
                val da = l2DiffArr (aN, aC, actArr, nAct)
              in
                if dh < tol andalso da < tol then
                  {hubs = Array.vector hN, authorities = Array.vector aN, iterations = iter + 1, converged = true}
                else
                  loop (iter + 1, hN, aN, hC, aC)
              end
        in
          loop (0, hCur, aCur, hNext, aNext)
        end
    end

  (* ---- Eigenvector Centrality ---- *)

  fun eigenvectorCentrality (opts : eigen_options) (vw : GraphCsr.view) : iterative_result =
    let
      val tol = #tol opts
      val maxIter = #maxIter opts
      val seed = #seed opts
      val () =
        if not (Real.isFinite tol) orelse tol <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "eigenvectorCentrality: tol must be positive and finite")
        else if maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "eigenvectorCentrality: maxIter must be non-negative")
        else ()
      val n = GraphCsr.viewNodeCount vw
      val (active, actArr, nAct) = activeInfo vw
      val hasEdge = validateWeightedEdgesAndCheck (vw, true)
      val maxRow = maxInRowSum (vw, actArr, nAct, true)
    in
      if nAct = 0 orelse not hasEdge orelse maxRow <= 0.0 then
        {scores = Vector.tabulate (n, fn _ => 0.0), iterations = 0, residual = 0.0, converged = true}
      else
        let
          (* Strictly positive starting vector preserves Perron-Frobenius sign across components;
             diagonal shift handles bipartite / periodic spectra cleanly. *)
          val shift = 0.25 * maxRow + 0.5
          val rng0 = ref (Random.fromSeed seed)
          val x0 = Array.tabulate (n, fn u =>
            if not (Array.sub (active, u)) then 0.0
            else
              let val (r, g') = Random.real (!rng0)
              in rng0 := g'; 1.0 + 0.05 * r end)
          val () = normalizeL2ArrInPlace (x0, actArr, nAct)
          val xBuf = Array.array (n, 0.0)
          val mx = Array.array (n, 0.0)
          fun loop (iter, xCur, xNext) =
            let
              val () = matVecInInto (vw, actArr, nAct, true, xCur, mx)
              val rayleigh = dotArr (xCur, mx, actArr, nAct)
              val res =
                let
                  fun sq (i, acc) =
                    if i >= nAct then Math.sqrt acc
                    else
                      let
                        val u = Array.sub (actArr, i)
                        val d = Array.sub (mx, u) - rayleigh * Array.sub (xCur, u)
                      in
                        sq (i + 1, acc + d * d)
                      end
                in sq (0, 0.0) end
            in
              if res < tol then
                {scores = Array.vector xCur, iterations = iter, residual = res, converged = true}
              else if iter >= maxIter then
                {scores = Array.vector xCur, iterations = iter, residual = res, converged = false}
              else
                let
                  fun stepFill i =
                    if i >= nAct then ()
                    else
                      let val u = Array.sub (actArr, i)
                      in
                        Array.update (xNext, u, Array.sub (mx, u) + shift * Array.sub (xCur, u));
                        stepFill (i + 1)
                      end
                  val () = stepFill 0
                  val () = normalizeL2ArrInPlace (xNext, actArr, nAct)
                in
                  loop (iter + 1, xNext, xCur)
                end
            end
        in
          loop (0, x0, xBuf)
        end
    end

  (* ---- Katz Centrality ---- *)

  fun katzCentrality (opts : katz_options) (vw : GraphCsr.view) : iterative_result =
    let
      val alpha = #alpha opts
      val tol = #tol opts
      val maxIter = #maxIter opts
      val normalized = #normalized opts
      val () =
        if not (Real.isFinite alpha) orelse alpha < 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "katzCentrality: alpha must be finite and non-negative")
        else if not (Real.isFinite tol) orelse tol <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "katzCentrality: tol must be positive and finite")
        else if maxIter < 0 then
          GraphError.fail (GraphError.InvalidArgument, "katzCentrality: maxIter must be non-negative")
        else ()
      val n = GraphCsr.viewNodeCount vw
      val (active, actArr, nAct) = activeInfo vw
      val betaVec =
        case #beta opts of
          NONE => Vector.tabulate (n, fn u => if Array.sub (active, u) then 1.0 else 0.0)
        | SOME bv =>
            if Vector.length bv <> n then
              GraphError.fail (GraphError.InvalidArgument, "katzCentrality: beta length mismatch")
            else
              Vector.tabulate (n, fn u =>
                let val v = Vector.sub (bv, u)
                in
                  if not (Real.isFinite v) then
                    GraphError.fail (GraphError.InvalidArgument, "katzCentrality: non-finite beta entry")
                  else if Array.sub (active, u) then v
                  else 0.0
                end)
      val _ = validateWeightedEdgesAndCheck (vw, true)
      val maxRow = maxInRowSum (vw, actArr, nAct, true)
      val dir = GraphCsr.viewDirection vw
      fun finalize (x, iters, res, conv) =
        let val s = if normalized then normalizeL2 x else x
        in {scores = s, iterations = iters, residual = res, converged = conv} end
    in
      if nAct = 0 then
        finalize (Vector.tabulate (n, fn _ => 0.0), 0, 0.0, true)
      else if dir = GraphCsr.Undirected andalso alpha * maxRow < 0.99 then
        (* Symmetric strictly diagonally dominant -> SPD: solve (I - alpha * A) x = beta via Jacobi-PCG over CSR *)
        let
          val bNorm = l2NormVec betaVec
          val stopTol = Real.min (tol, tol * bNorm)
          val x = Array.array (n, 0.0)
        in
          if bNorm <= 0.0 then
            finalize (Array.vector x, 0, 0.0, true)
          else if maxIter = 0 then
            finalize (Array.vector x, 0, bNorm, false)
          else
            let
              val diagInv = Array.array (n, 1.0)
              val () =
                let
                  fun initDiag i =
                    if i >= nAct then ()
                    else
                      let
                        val u = Array.sub (actArr, i)
                        val selfW =
                          GraphCsr.viewFoldOut (fn (v, e, acc) =>
                            if v = u then acc + GraphCsr.viewEdgeWeight (vw, e) else acc) 0.0 (vw, u)
                        val d = 1.0 - alpha * selfW
                      in
                        Array.update (diagInv, u, if d > 0.0 then 1.0 / d else 1.0);
                        initDiag (i + 1)
                      end
                in
                  initDiag 0
                end
              val r = Array.tabulate (n, fn u => Vector.sub (betaVec, u))
              val z = Array.tabulate (n, fn u =>
                if Array.sub (active, u) then Array.sub (r, u) * Array.sub (diagInv, u) else 0.0)
              val p = Array.tabulate (n, fn u => Array.sub (z, u))
              val ap = Array.array (n, 0.0)
              val q = Array.array (n, 0.0)

              fun applySys (src : real array, dst : real array) : unit =
                let
                  val () = matVecOutInto (vw, actArr, nAct, true, src, ap)
                  fun subLoop i =
                    if i >= nAct then ()
                    else
                      let val u = Array.sub (actArr, i)
                      in
                        Array.update (dst, u, Array.sub (src, u) - alpha * Array.sub (ap, u));
                        subLoop (i + 1)
                      end
                in
                  subLoop 0
                end

              fun computeTrueResidual () : real =
                let
                  val () = applySys (x, ap)
                  fun resLoop (i, acc) =
                    if i >= nAct then Math.sqrt acc
                    else
                      let
                        val u = Array.sub (actArr, i)
                        val ri = Vector.sub (betaVec, u) - Array.sub (ap, u)
                      in
                        Array.update (r, u, ri);
                        resLoop (i + 1, acc + ri * ri)
                      end
                in
                  resLoop (0, 0.0)
                end

              fun applyPrecond () : unit =
                let
                  fun lp i =
                    if i >= nAct then ()
                    else
                      let val u = Array.sub (actArr, i)
                      in
                        Array.update (z, u, Array.sub (r, u) * Array.sub (diagInv, u));
                        lp (i + 1)
                      end
                in
                  lp 0
                end

              val rho0 = dotArr (r, z, actArr, nAct)

              fun cgLoop (iter : int, rho : real, rNorm : real) =
                if not (Real.isFinite rho) orelse rho <= 0.0 then
                  finalize (Array.vector x, iter, rNorm, false)
                else if iter >= maxIter then
                  finalize (Array.vector x, iter, rNorm, false)
                else
                  let
                    val () = applySys (p, q)
                    val pq = dotArr (p, q, actArr, nAct)
                  in
                    if not (Real.isFinite pq) orelse pq <= 0.0 then
                      finalize (Array.vector x, iter, rNorm, false)
                    else
                      let
                        val stepAlpha = rho / pq
                        fun updX i =
                          if i >= nAct then ()
                          else
                            let val u = Array.sub (actArr, i)
                            in
                              Array.update (x, u, Array.sub (x, u) + stepAlpha * Array.sub (p, u));
                              updX (i + 1)
                            end
                        val () = updX 0
                        val nextIt = iter + 1
                        val rn =
                          if nextIt mod 50 = 0 then
                            computeTrueResidual ()
                          else
                            let
                              fun updR (i, acc) =
                                if i >= nAct then Math.sqrt acc
                                else
                                  let
                                    val u = Array.sub (actArr, i)
                                    val ri = Array.sub (r, u) - stepAlpha * Array.sub (q, u)
                                  in
                                    Array.update (r, u, ri);
                                    updR (i + 1, acc + ri * ri)
                                  end
                            in
                              updR (0, 0.0)
                            end
                        fun advanceDir rnCur =
                          let
                            val () = applyPrecond ()
                            val rhoNew = dotArr (r, z, actArr, nAct)
                            val stepBeta = rhoNew / rho
                            fun updP i =
                              if i >= nAct then ()
                              else
                                let val u = Array.sub (actArr, i)
                                in
                                  Array.update (p, u, Array.sub (z, u) + stepBeta * Array.sub (p, u));
                                  updP (i + 1)
                                end
                            val () = updP 0
                          in
                            cgLoop (nextIt, rhoNew, rnCur)
                          end
                      in
                        if not (Real.isFinite rn) then
                          finalize (Array.vector x, nextIt, rn, false)
                        else if rn <= stopTol then
                          let val rTrue = computeTrueResidual ()
                          in
                            if rTrue <= stopTol then
                              finalize (Array.vector x, nextIt, rTrue, true)
                            else
                              advanceDir rTrue
                          end
                        else
                          advanceDir rn
                      end
                  end
            in
              cgLoop (0, rho0, bNorm)
            end
        end
      else
        let
          val x0 = Array.tabulate (n, fn u => Vector.sub (betaVec, u))
          val xBuf = Array.array (n, 0.0)
          val mx = Array.array (n, 0.0)
          fun loop (iter, xCur, xNext) =
            let
              val () = matVecInInto (vw, actArr, nAct, true, xCur, mx)
              val res =
                let
                  fun sq (i, acc) =
                    if i >= nAct then Math.sqrt acc
                    else
                      let
                        val u = Array.sub (actArr, i)
                        val d = Array.sub (xCur, u) - alpha * Array.sub (mx, u) - Vector.sub (betaVec, u)
                      in
                        sq (i + 1, acc + d * d)
                      end
                in sq (0, 0.0) end
            in
              if res < tol then finalize (Array.vector xCur, iter, res, true)
              else if iter >= maxIter then finalize (Array.vector xCur, iter, res, false)
              else
                let
                  fun fillNext i =
                    if i >= nAct then ()
                    else
                      let val u = Array.sub (actArr, i)
                      in
                        Array.update (xNext, u, alpha * Array.sub (mx, u) + Vector.sub (betaVec, u));
                        fillNext (i + 1)
                      end
                  val () = fillNext 0
                  val nm = l2NormArr (xNext, actArr, nAct)
                in
                  if not (Real.isFinite nm) orelse nm > 1.0e100 then
                    GraphError.fail (GraphError.InvalidArgument, "katzCentrality: alpha exceeds spectral radius bound")
                  else
                    loop (iter + 1, xNext, xCur)
                end
            end
        in
          loop (0, x0, xBuf)
        end
    end

  (* ---- Exact Brandes Betweenness ---- *)

  fun betweennessExact {normalized : bool, weighted : bool} (vw : GraphCsr.view) : betweenness_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val dir = GraphCsr.viewDirection vw
      val (_, actArr, nAct) = activeInfo vw
      val nodeBtw = Array.array (n, 0.0)
      val edgeBtw = Array.array (m, 0.0)
      val () =
        if weighted then
          let
            fun chk e =
              if e >= m then ()
              else
                (if GraphCsr.viewHasEdge (vw, e) then
                   checkPosWeight (GraphCsr.viewEdgeWeight (vw, e))
                 else ();
                 chk (e + 1))
          in chk 0 end
        else ()
    in
      if nAct <= 1 then
        {nodes = Array.vector nodeBtw, edges = Array.vector edgeBtw}
      else
        let
          val stackArr = Array.array (n, 0)
          val preds = Array.array (n, [] : (int * int) list)
          val sigma = Array.array (n, 0.0)
          val delta = Array.array (n, 0.0)
          val distInt = Array.array (n, ~1)
          val distReal = Array.array (n, Real.posInf)
          val qArr = Array.array (n, 0)
          val hp = newHeap4 n
          val settledArr = Array.array (n, false)

          fun runSourceUnweighted s =
            let
              val top = ref 0
              val head = ref 0
              val tail = ref 1
              val () =
                (Array.update (distInt, s, 0);
                 Array.update (sigma, s, 1.0);
                 Array.update (qArr, 0, s))
              fun bfs () =
                if !head >= !tail then ()
                else
                  let
                    val v = Array.sub (qArr, !head)
                    val () = head := !head + 1
                    val () = (Array.update (stackArr, !top, v); top := !top + 1)
                    val dv = Array.sub (distInt, v)
                    val sv = Array.sub (sigma, v)
                  in
                    GraphCsr.viewFoldOut (fn (w, e, ()) =>
                      if w = v then ()
                      else
                        let val dw = Array.sub (distInt, w)
                        in
                          if dw < 0 then
                            (Array.update (distInt, w, dv + 1);
                             Array.update (sigma, w, sv);
                             Array.update (preds, w, [(v, e)]);
                             Array.update (qArr, !tail, w);
                             tail := !tail + 1)
                          else if dw = dv + 1 then
                            (Array.update (sigma, w, Array.sub (sigma, w) + sv);
                             Array.update (preds, w, (v, e) :: Array.sub (preds, w)))
                          else ()
                        end) () (vw, v);
                    bfs ()
                  end
              val () = bfs ()
              fun backProp k =
                if k < 0 then ()
                else
                  let
                    val w = Array.sub (stackArr, k)
                    val sw = Array.sub (sigma, w)
                    val dw = Array.sub (delta, w)
                  in
                    List.app (fn (v, e) =>
                      let val c = (Array.sub (sigma, v) / sw) * (1.0 + dw)
                      in
                        Array.update (delta, v, Array.sub (delta, v) + c);
                        Array.update (edgeBtw, e, Array.sub (edgeBtw, e) + c)
                      end) (Array.sub (preds, w));
                    if w <> s then
                      Array.update (nodeBtw, w, Array.sub (nodeBtw, w) + dw)
                    else ();
                    backProp (k - 1)
                  end
              val () = backProp (!top - 1)
              fun cleanup k =
                if k < 0 then ()
                else
                  let val w = Array.sub (stackArr, k)
                  in
                    Array.update (distInt, w, ~1);
                    Array.update (sigma, w, 0.0);
                    Array.update (delta, w, 0.0);
                    Array.update (preds, w, []);
                    cleanup (k - 1)
                  end
            in
              cleanup (!top - 1)
            end

          fun runSourceWeighted s =
            let
              val top = ref 0
              val () = resetHeap4 hp
              val () =
                (Array.update (distReal, s, 0.0);
                 Array.update (sigma, s, 1.0);
                 heap4PushOrDecrease (hp, s, 0.0))
              fun dijk () =
                case heap4PopMin hp of
                  NONE => ()
                | SOME (v, dv) =>
                    if Array.sub (settledArr, v) orelse dv > Array.sub (distReal, v) then dijk ()
                    else
                      let
                        val () = Array.update (settledArr, v, true)
                        val () = (Array.update (stackArr, !top, v); top := !top + 1)
                        val sv = Array.sub (sigma, v)
                      in
                        GraphCsr.viewFoldOut (fn (w, e, ()) =>
                          if w = v orelse Array.sub (settledArr, w) then ()
                          else
                            let
                              val ew = GraphCsr.viewEdgeWeight (vw, e)
                              val nd = dv + ew
                              val dw = Array.sub (distReal, w)
                              val tolEq = if Real.isFinite dw then 1.0e~12 * Real.min (nd, dw) else 0.0
                            in
                              if not (Real.isFinite dw) orelse nd < dw - tolEq then
                                (Array.update (distReal, w, nd);
                                 Array.update (sigma, w, sv);
                                 Array.update (preds, w, [(v, e)]);
                                 heap4PushOrDecrease (hp, w, nd))
                              else if Real.abs (nd - dw) <= tolEq then
                                (Array.update (sigma, w, Array.sub (sigma, w) + sv);
                                 Array.update (preds, w, (v, e) :: Array.sub (preds, w)))
                              else ()
                            end) () (vw, v);
                        dijk ()
                      end
              val () = dijk ()
              fun backProp k =
                if k < 0 then ()
                else
                  let
                    val w = Array.sub (stackArr, k)
                    val sw = Array.sub (sigma, w)
                    val dw = Array.sub (delta, w)
                  in
                    List.app (fn (v, e) =>
                      let val c = (Array.sub (sigma, v) / sw) * (1.0 + dw)
                      in
                        Array.update (delta, v, Array.sub (delta, v) + c);
                        Array.update (edgeBtw, e, Array.sub (edgeBtw, e) + c)
                      end) (Array.sub (preds, w));
                    if w <> s then
                      Array.update (nodeBtw, w, Array.sub (nodeBtw, w) + dw)
                    else ();
                    backProp (k - 1)
                  end
              val () = backProp (!top - 1)
              fun cleanup k =
                if k < 0 then ()
                else
                  let val w = Array.sub (stackArr, k)
                  in
                    Array.update (settledArr, w, false);
                    Array.update (distReal, w, Real.posInf);
                    Array.update (sigma, w, 0.0);
                    Array.update (delta, w, 0.0);
                    Array.update (preds, w, []);
                    cleanup (k - 1)
                  end
            in
              cleanup (!top - 1)
            end

          fun runAll i =
            if i >= nAct then ()
            else
              let val s = Array.sub (actArr, i)
              in
                if weighted then runSourceWeighted s else runSourceUnweighted s;
                runAll (i + 1)
              end
          val () = runAll 0

          val isUndir = (dir = GraphCsr.Undirected)
          val nodeScale =
            if not normalized then (if isUndir then 0.5 else 1.0)
            else if nAct <= 2 then 0.0
            else
              let val denom = Real.fromInt (nAct - 1) * Real.fromInt (nAct - 2)
              in if isUndir then 1.0 / denom else 1.0 / denom end
          val edgeScale =
            if not normalized then (if isUndir then 0.5 else 1.0)
            else if nAct <= 1 then 0.0
            else
              let val denom = Real.fromInt nAct * Real.fromInt (nAct - 1)
              in 1.0 / denom end
          fun scaleArr (arr, len, factor) =
            let fun lp i = if i >= len then () else (Array.update (arr, i, Array.sub (arr, i) * factor); lp (i + 1))
            in lp 0 end
          val () = scaleArr (nodeBtw, n, nodeScale)
          val () = scaleArr (edgeBtw, m, edgeScale)
        in
          {nodes = Array.vector nodeBtw, edges = Array.vector edgeBtw}
        end
    end

  (* ---- Adaptive Kadabra Betweenness ---- *)

  fun betweennessKadabra (opts : kadabra_options) (vw : GraphCsr.view) : kadabra_result =
    let
      val eps = #epsilon opts
      val delta = #delta opts
      val seed = #seed opts
      val normalized = #normalized opts
      val weighted = #weighted opts
      val maxSampOpt = #maxSamples opts
      val () =
        if not (Real.isFinite eps) orelse eps <= 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "betweennessKadabra: epsilon must be > 0.0")
        else if not (Real.isFinite delta) orelse delta <= 0.0 orelse delta >= 1.0 then
          GraphError.fail (GraphError.InvalidArgument, "betweennessKadabra: delta must be in (0, 1)")
        else
          case maxSampOpt of
            SOME ms =>
              if ms < 0 then GraphError.fail (GraphError.InvalidArgument, "betweennessKadabra: negative maxSamples")
              else ()
          | NONE => ()
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val dir = GraphCsr.viewDirection vw
      val () =
        if weighted then
          let
            fun chk e =
              if e >= m then ()
              else
                (if GraphCsr.viewHasEdge (vw, e) then
                   checkPosWeight (GraphCsr.viewEdgeWeight (vw, e))
                 else ();
                 chk (e + 1))
          in chk 0 end
        else ()
      val (_, actArr, nAct) = activeInfo vw
    in
      if nAct <= 2 then
        {scores = Vector.tabulate (n, fn _ => 0.0), samples = 0, epsilon = eps, delta = delta}
      else
        let
          (* Estimate vertex diameter upper bound via quick BFS 2-sweep *)
          val seenTmp = Array.array (n, false)
          val distTmp = Array.array (n, 0)
          val qTmp = Array.array (n, 0)
          fun bfsEcc root =
            let
              val head = ref 0
              val tail = ref 1
              val () =
                (Array.update (seenTmp, root, true);
                 Array.update (distTmp, root, 0);
                 Array.update (qTmp, 0, root))
              val farNode = ref root
              val maxD = ref 0
              fun lp () =
                if !head >= !tail then ()
                else
                  let
                    val u = Array.sub (qTmp, !head)
                    val () = head := !head + 1
                    val du = Array.sub (distTmp, u)
                  in
                    if du > !maxD then (maxD := du; farNode := u) else ();
                    GraphCsr.viewFoldOut (fn (v, _, ()) =>
                      if not (Array.sub (seenTmp, v)) then
                        (Array.update (seenTmp, v, true);
                         Array.update (distTmp, v, du + 1);
                         Array.update (qTmp, !tail, v);
                         tail := !tail + 1)
                      else ()) () (vw, u);
                    lp ()
                  end
              val () = lp ()
              fun clr i = if i >= !tail then () else (Array.update (seenTmp, Array.sub (qTmp, i), false); clr (i + 1))
              val () = clr 0
            in
              (!maxD, !farNode)
            end
          val startN =
            let
              fun pickMax (i, best, bestDeg) =
                if i >= nAct then best
                else
                  let
                    val u = Array.sub (actArr, i)
                    val d = GraphCsr.viewOutDegree (vw, u)
                  in if d > bestDeg then pickMax (i + 1, u, d) else pickMax (i + 1, best, bestDeg) end
            in pickMax (1, Array.sub (actArr, 0), GraphCsr.viewOutDegree (vw, Array.sub (actArr, 0))) end
          val (_, farA) = bfsEcc startN
          val (dSweep, _) = bfsEcc farA
          val vd =
            if dir = GraphCsr.Undirected then Int.min (nAct, Int.max (4, 2 * dSweep))
            else nAct
          fun floorLog2 x =
            if x <= 1 then 0 else 1 + floorLog2 (x div 2)
          val epsEff = eps * (Real.fromInt (nAct - 2) / Real.fromInt nAct)
          val rkReal =
            (0.5 / (epsEff * epsEff)) *
            (Real.fromInt (floorLog2 (Int.max (2, vd - 1))) + 1.0 + Math.ln (2.0 / delta))
          val maxSafeSamples = 1000000000
          val omega =
            case maxSampOpt of
              SOME ms =>
                if ms = 0 then 0
                else if not (Real.isFinite rkReal) orelse rkReal >= Real.fromInt ms then ms
                else Int.min (ms, Int.max (1, Real.ceil rkReal))
            | NONE =>
                if not (Real.isFinite rkReal) orelse rkReal >= Real.fromInt maxSafeSamples then maxSafeSamples
                else Int.max (1, Real.ceil rkReal)
          val minSamples = Int.min (omega, 64)
          val logDeltaW = Math.ln (2.0 * Real.fromInt nAct / delta)

          (* Timestamped arrays for O(visited) per bidirectional sample *)
          val seenF = Array.array (n, 0)
          val seenB = Array.array (n, 0)
          val settledF = Array.array (n, 0)
          val settledB = Array.array (n, 0)
          val distF = Array.array (n, 0.0)
          val distB = Array.array (n, 0.0)
          val sigmaF = Array.array (n, 0.0)
          val sigmaB = Array.array (n, 0.0)
          val predsF = Array.array (n, [] : int list)
          val predsB = Array.array (n, [] : int list)
          val dpF = Array.array (n, 0.0)
          val dpB = Array.array (n, 0.0)
          val dpMarkF = Array.array (n, 0)
          val dpMarkB = Array.array (n, 0)

          val orderF = DynArray.new (64, 0)
          val orderB = DynArray.new (64, 0)
          val hpF = newHeap4 n
          val hpB = newHeap4 n
          val qF1 = DynArray.new (64, 0)
          val qF2 = DynArray.new (64, 0)
          val qB1 = DynArray.new (64, 0)
          val qB2 = DynArray.new (64, 0)

          val sumMean = Array.array (n, 0.0)
          val sumSq = Array.array (n, 0.0)
          val contribMark = Array.array (n, 0)
          val contribVal = Array.array (n, 0.0)
          val touched = DynArray.new (64, 0)

          fun addContrib (stamp, w, c) =
            if Array.sub (contribMark, w) = stamp then
              Array.update (contribVal, w, Array.sub (contribVal, w) + c)
            else
              (Array.update (contribMark, w, stamp);
               Array.update (contribVal, w, c);
               DynArray.push (touched, w))

          fun sampleUnweighted (stamp, u, v) =
            let
              val () =
                (DynArray.clear orderF; DynArray.clear orderB;
                 DynArray.clear qF1; DynArray.clear qF2;
                 DynArray.clear qB1; DynArray.clear qB2;
                 DynArray.clear touched)
              val () =
                (Array.update (seenF, u, stamp);
                 Array.update (distF, u, 0.0);
                 Array.update (sigmaF, u, 1.0);
                 Array.update (predsF, u, []);
                 DynArray.push (qF1, u))
              val () =
                (Array.update (seenB, v, stamp);
                 Array.update (distB, v, 0.0);
                 Array.update (sigmaB, v, 1.0);
                 Array.update (predsB, v, []);
                 DynArray.push (qB1, v))
              val bestDist = ref ~1
              val dF = ref 0
              val dB = ref 0

              fun expandLevelF (curQ, nextQ) =
                let
                  val len = DynArray.length curQ
                  val d = !dF
                  fun lp i =
                    if i >= len then ()
                    else
                      let
                        val x = DynArray.sub (curQ, i)
                        val sx = Array.sub (sigmaF, x)
                      in
                        Array.update (settledF, x, stamp);
                        DynArray.push (orderF, x);
                        GraphCsr.viewFoldOut (fn (y, _, ()) =>
                          if y = x then ()
                          else
                            let
                              val () =
                                if Array.sub (seenF, y) <> stamp then
                                  (Array.update (seenF, y, stamp);
                                   Array.update (distF, y, Real.fromInt (d + 1));
                                   Array.update (sigmaF, y, sx);
                                   Array.update (predsF, y, [x]);
                                   DynArray.push (nextQ, y))
                                else if Real.round (Array.sub (distF, y)) = d + 1 then
                                  (Array.update (sigmaF, y, Array.sub (sigmaF, y) + sx);
                                   Array.update (predsF, y, x :: Array.sub (predsF, y)))
                                else ()
                            in
                              if Array.sub (seenB, y) = stamp then
                                let val cand = d + 1 + Real.round (Array.sub (distB, y))
                                in
                                  if !bestDist < 0 orelse cand < !bestDist then bestDist := cand
                                  else ()
                                end
                              else ()
                            end) () (vw, x);
                        lp (i + 1)
                      end
                in
                  DynArray.clear nextQ;
                  lp 0;
                  dF := d + 1
                end

              fun expandLevelB (curQ, nextQ) =
                let
                  val len = DynArray.length curQ
                  val d = !dB
                  fun lp i =
                    if i >= len then ()
                    else
                      let
                        val y = DynArray.sub (curQ, i)
                        val sy = Array.sub (sigmaB, y)
                      in
                        Array.update (settledB, y, stamp);
                        DynArray.push (orderB, y);
                        GraphCsr.viewFoldIn (fn (x, _, ()) =>
                          if x = y then ()
                          else
                            let
                              val () =
                                if Array.sub (seenB, x) <> stamp then
                                  (Array.update (seenB, x, stamp);
                                   Array.update (distB, x, Real.fromInt (d + 1));
                                   Array.update (sigmaB, x, sy);
                                   Array.update (predsB, x, [y]);
                                   DynArray.push (nextQ, x))
                                else if Real.round (Array.sub (distB, x)) = d + 1 then
                                  (Array.update (sigmaB, x, Array.sub (sigmaB, x) + sy);
                                   Array.update (predsB, x, y :: Array.sub (predsB, x)))
                                else ()
                            in
                              if Array.sub (seenF, x) = stamp then
                                let val cand = Real.round (Array.sub (distF, x)) + 1 + d
                                in
                                  if !bestDist < 0 orelse cand < !bestDist then bestDist := cand
                                  else ()
                                end
                              else ()
                            end) () (vw, y);
                        lp (i + 1)
                      end
                in
                  DynArray.clear nextQ;
                  lp 0;
                  dB := d + 1
                end

              fun search (curF, nxtF, curB, nxtB) =
                if !bestDist >= 0 then
                  let
                    val needF = 2 * !dF < !bestDist andalso DynArray.length curF > 0
                    val needB = 2 * !dB <= !bestDist andalso DynArray.length curB > 0
                  in
                    if not needF andalso not needB then ()
                    else if needF then
                      (expandLevelF (curF, nxtF); search (nxtF, curF, curB, nxtB))
                    else
                      (expandLevelB (curB, nxtB); search (curF, nxtF, nxtB, curB))
                  end
                else if DynArray.length curF = 0 orelse DynArray.length curB = 0 then ()
                else if DynArray.length curF <= DynArray.length curB then
                  (expandLevelF (curF, nxtF); search (nxtF, curF, curB, nxtB))
                else
                  (expandLevelB (curB, nxtB); search (curF, nxtF, nxtB, curB))

              val () = search (qF1, qF2, qB1, qB2)
              val lBest = !bestDist
            in
              if lBest < 2 then ()
              else
                let
                  val sigmaTotal = ref 0.0
                  val nOrdF = DynArray.length orderF
                  fun collectCut i =
                    if i >= nOrdF then ()
                    else
                      let
                        val x = DynArray.sub (orderF, i)
                        val dx = Real.round (Array.sub (distF, x))
                      in
                        if 2 * dx < lBest andalso 2 * (dx + 1) >= lBest then
                          let val sx = Array.sub (sigmaF, x)
                          in
                            GraphCsr.viewFoldOut (fn (y, _, ()) =>
                              if y <> x andalso Array.sub (settledB, y) = stamp
                                 andalso dx + 1 + Real.round (Array.sub (distB, y)) = lBest
                              then
                                let
                                  val sy = Array.sub (sigmaB, y)
                                in
                                  sigmaTotal := !sigmaTotal + sx * sy;
                                  if Array.sub (dpMarkF, x) = stamp then
                                    Array.update (dpF, x, Array.sub (dpF, x) + sy)
                                  else
                                    (Array.update (dpMarkF, x, stamp);
                                     Array.update (dpF, x, sy));
                                  if Array.sub (dpMarkB, y) = stamp then
                                    Array.update (dpB, y, Array.sub (dpB, y) + sx)
                                  else
                                    (Array.update (dpMarkB, y, stamp);
                                     Array.update (dpB, y, sx))
                                end
                              else ()) () (vw, x)
                          end
                        else ();
                        collectCut (i + 1)
                      end
                  val () = collectCut 0
                  val st = !sigmaTotal
                in
                  if st <= 0.0 then ()
                  else
                    let
                      fun propF k =
                        if k < 0 then ()
                        else
                          let val w = DynArray.sub (orderF, k)
                          in
                            if Array.sub (dpMarkF, w) = stamp then
                              let val dpw = Array.sub (dpF, w)
                              in
                                if w <> u andalso w <> v then
                                  addContrib (stamp, w, (Array.sub (sigmaF, w) * dpw) / st)
                                else ();
                                List.app (fn p =>
                                  if Array.sub (dpMarkF, p) = stamp then
                                    Array.update (dpF, p, Array.sub (dpF, p) + dpw)
                                  else
                                    (Array.update (dpMarkF, p, stamp);
                                     Array.update (dpF, p, dpw))) (Array.sub (predsF, w))
                              end
                            else ();
                            propF (k - 1)
                          end
                      val () = propF (nOrdF - 1)
                      val nOrdB = DynArray.length orderB
                      fun propB k =
                        if k < 0 then ()
                        else
                          let val w = DynArray.sub (orderB, k)
                          in
                            if Array.sub (dpMarkB, w) = stamp then
                              let val dpw = Array.sub (dpB, w)
                              in
                                if w <> u andalso w <> v then
                                  addContrib (stamp, w, (dpw * Array.sub (sigmaB, w)) / st)
                                else ();
                                List.app (fn s =>
                                  if Array.sub (dpMarkB, s) = stamp then
                                    Array.update (dpB, s, Array.sub (dpB, s) + dpw)
                                  else
                                    (Array.update (dpMarkB, s, stamp);
                                     Array.update (dpB, s, dpw))) (Array.sub (predsB, w))
                              end
                            else ();
                            propB (k - 1)
                          end
                      val () = propB (nOrdB - 1)
                    in
                      ()
                    end
                end
            end

          fun sampleWeighted (stamp, u, v) =
            let
              val () =
                (DynArray.clear orderF; DynArray.clear orderB;
                 DynArray.clear touched;
                 resetHeap4 hpF; resetHeap4 hpB)
              val () =
                (Array.update (seenF, u, stamp);
                 Array.update (distF, u, 0.0);
                 Array.update (sigmaF, u, 1.0);
                 Array.update (predsF, u, []);
                 heap4PushOrDecrease (hpF, u, 0.0))
              val () =
                (Array.update (seenB, v, stamp);
                 Array.update (distB, v, 0.0);
                 Array.update (sigmaB, v, 1.0);
                 Array.update (predsB, v, []);
                 heap4PushOrDecrease (hpB, v, 0.0))
              val bestDist = ref Real.posInf

              fun stepF () =
                case heap4PopMin hpF of
                  NONE => ()
                | SOME (x, dx) =>
                    if Array.sub (settledF, x) = stamp orelse dx > Array.sub (distF, x) then stepF ()
                    else
                      let val sx = Array.sub (sigmaF, x)
                      in
                        Array.update (settledF, x, stamp);
                        DynArray.push (orderF, x);
                        GraphCsr.viewFoldOut (fn (y, e, ()) =>
                          if y = x then ()
                          else
                            let
                              val ew = GraphCsr.viewEdgeWeight (vw, e)
                              val nd = dx + ew
                              val () =
                                if Array.sub (settledF, y) = stamp then ()
                                else
                                  let
                                    val ySeen = Array.sub (seenF, y) = stamp
                                    val dyPrev = Array.sub (distF, y)
                                    val tolEq = if ySeen then 1.0e~12 * Real.min (nd, dyPrev) else 0.0
                                  in
                                    if not ySeen orelse nd < dyPrev - tolEq then
                                      (Array.update (seenF, y, stamp);
                                       Array.update (distF, y, nd);
                                       Array.update (sigmaF, y, sx);
                                       Array.update (predsF, y, [x]);
                                       heap4PushOrDecrease (hpF, y, nd))
                                    else if Real.abs (nd - dyPrev) <= tolEq then
                                      (Array.update (sigmaF, y, Array.sub (sigmaF, y) + sx);
                                       Array.update (predsF, y, x :: Array.sub (predsF, y)))
                                    else ()
                                  end
                            in
                              if Array.sub (settledB, y) = stamp then
                                let val cand = dx + ew + Array.sub (distB, y)
                                in if cand < !bestDist then bestDist := cand else () end
                              else ()
                            end) () (vw, x)
                      end

              fun stepB () =
                case heap4PopMin hpB of
                  NONE => ()
                | SOME (y, dy) =>
                    if Array.sub (settledB, y) = stamp orelse dy > Array.sub (distB, y) then stepB ()
                    else
                      let val sy = Array.sub (sigmaB, y)
                      in
                        Array.update (settledB, y, stamp);
                        DynArray.push (orderB, y);
                        GraphCsr.viewFoldIn (fn (x, e, ()) =>
                          if x = y then ()
                          else
                            let
                              val ew = GraphCsr.viewEdgeWeight (vw, e)
                              val nd = dy + ew
                              val () =
                                if Array.sub (settledB, x) = stamp then ()
                                else
                                  let
                                    val xSeen = Array.sub (seenB, x) = stamp
                                    val dxPrev = Array.sub (distB, x)
                                    val tolEq = if xSeen then 1.0e~12 * Real.min (nd, dxPrev) else 0.0
                                  in
                                    if not xSeen orelse nd < dxPrev - tolEq then
                                      (Array.update (seenB, x, stamp);
                                       Array.update (distB, x, nd);
                                       Array.update (sigmaB, x, sy);
                                       Array.update (predsB, x, [y]);
                                       heap4PushOrDecrease (hpB, x, nd))
                                    else if Real.abs (nd - dxPrev) <= tolEq then
                                      (Array.update (sigmaB, x, Array.sub (sigmaB, x) + sy);
                                       Array.update (predsB, x, y :: Array.sub (predsB, x)))
                                    else ()
                                  end
                            in
                              if Array.sub (settledF, x) = stamp then
                                let val cand = Array.sub (distF, x) + ew + dy
                                in if cand < !bestDist then bestDist := cand else () end
                              else ()
                            end) () (vw, y)
                      end

              fun search () =
                let
                  val bd = !bestDist
                  val half = bd * 0.5
                  val tolStop = if Real.isFinite bd then 1.0e~10 * bd else 0.0
                in
                  case (heap4PeekMin hpF, heap4PeekMin hpB) of
                    (NONE, NONE) => ()
                  | (NONE, SOME (_, kb)) =>
                      if Real.isFinite bd andalso kb <= half + 2.0 * tolStop then (stepB (); search ())
                      else ()
                  | (SOME (_, kf), NONE) =>
                      if Real.isFinite bd andalso kf < half - 0.5 * tolStop then (stepF (); search ())
                      else ()
                  | (SOME (_, kf), SOME (_, kb)) =>
                      if Real.isFinite bd andalso kf >= half - 0.5 * tolStop andalso kb > half + 2.0 * tolStop then ()
                      else if kf <= kb then (stepF (); search ())
                      else (stepB (); search ())
                end

              val () = search ()
              val bd = !bestDist
            in
              if not (Real.isFinite bd) then ()
              else
                let
                  val half = bd * 0.5
                  val tolBd = 1.0e~10 * bd
                  val sigmaTotal = ref 0.0
                  val nOrdF = DynArray.length orderF
                  fun collectCut i =
                    if i >= nOrdF then ()
                    else
                      let
                        val x = DynArray.sub (orderF, i)
                        val dx = Array.sub (distF, x)
                      in
                        if dx < half - tolBd * 0.5 then
                          let val sx = Array.sub (sigmaF, x)
                          in
                            GraphCsr.viewFoldOut (fn (y, e, ()) =>
                              if y <> x andalso Array.sub (settledB, y) = stamp then
                                let
                                  val ew = GraphCsr.viewEdgeWeight (vw, e)
                                  val dy = Array.sub (distB, y)
                                in
                                  if dx + ew >= half - tolBd * 0.5
                                     andalso dy <= half + 2.0 * tolBd
                                     andalso Real.abs (dx + ew + dy - bd) <= tolBd
                                  then
                                    let val sy = Array.sub (sigmaB, y)
                                    in
                                      sigmaTotal := !sigmaTotal + sx * sy;
                                      if Array.sub (dpMarkF, x) = stamp then
                                        Array.update (dpF, x, Array.sub (dpF, x) + sy)
                                      else
                                        (Array.update (dpMarkF, x, stamp);
                                         Array.update (dpF, x, sy));
                                      if Array.sub (dpMarkB, y) = stamp then
                                        Array.update (dpB, y, Array.sub (dpB, y) + sx)
                                      else
                                        (Array.update (dpMarkB, y, stamp);
                                         Array.update (dpB, y, sx))
                                    end
                                  else ()
                                end
                              else ()) () (vw, x)
                          end
                        else ();
                        collectCut (i + 1)
                      end
                  val () = collectCut 0
                  val st = !sigmaTotal
                in
                  if st <= 0.0 then ()
                  else
                    let
                      fun propF k =
                        if k < 0 then ()
                        else
                          let val w = DynArray.sub (orderF, k)
                          in
                            if Array.sub (dpMarkF, w) = stamp then
                              let val dpw = Array.sub (dpF, w)
                              in
                                if w <> u andalso w <> v then
                                  addContrib (stamp, w, (Array.sub (sigmaF, w) * dpw) / st)
                                else ();
                                List.app (fn p =>
                                  if Array.sub (dpMarkF, p) = stamp then
                                    Array.update (dpF, p, Array.sub (dpF, p) + dpw)
                                  else
                                    (Array.update (dpMarkF, p, stamp);
                                     Array.update (dpF, p, dpw))) (Array.sub (predsF, w))
                              end
                            else ();
                            propF (k - 1)
                          end
                      val () = propF (nOrdF - 1)
                      val nOrdB = DynArray.length orderB
                      fun propB k =
                        if k < 0 then ()
                        else
                          let val w = DynArray.sub (orderB, k)
                          in
                            if Array.sub (dpMarkB, w) = stamp then
                              let val dpw = Array.sub (dpB, w)
                              in
                                if w <> u andalso w <> v then
                                  addContrib (stamp, w, (dpw * Array.sub (sigmaB, w)) / st)
                                else ();
                                List.app (fn s =>
                                  if Array.sub (dpMarkB, s) = stamp then
                                    Array.update (dpB, s, Array.sub (dpB, s) + dpw)
                                  else
                                    (Array.update (dpMarkB, s, stamp);
                                     Array.update (dpB, s, dpw))) (Array.sub (predsB, w))
                              end
                            else ();
                            propB (k - 1)
                          end
                      val () = propB (nOrdB - 1)
                    in
                      ()
                    end
                end
            end

          fun canStopEarly (t : int) : bool =
            if t < minSamples orelse t < 2 then false
            else
              let
                val rt = Real.fromInt t
                val rt1 = Real.fromInt (t - 1)
                val linearTerm = (7.0 * logDeltaW) / (3.0 * rt1)
                fun chk i =
                  if i >= nAct then true
                  else
                    let
                      val w = Array.sub (actArr, i)
                      val s1 = Array.sub (sumMean, w)
                      val s2 = Array.sub (sumSq, w)
                      val mean = s1 / rt
                      val empVar = Real.max (0.0, (s2 - s1 * mean) / rt1)
                      val rad = Math.sqrt ((2.0 * empVar * logDeltaW) / rt) + linearTerm
                    in
                      if rad > epsEff then false else chk (i + 1)
                    end
              in
                chk 0
              end

          fun runSamples (t, rng) =
            if t >= omega then t
            else
              let
                val (iu, rng1) = Random.int (0, nAct - 1) rng
                val (iv0, rng2) = Random.int (0, nAct - 2) rng1
                val iv = if iv0 >= iu then iv0 + 1 else iv0
                val u = Array.sub (actArr, iu)
                val v = Array.sub (actArr, iv)
                val stamp = t + 1
                val () = if weighted then sampleWeighted (stamp, u, v) else sampleUnweighted (stamp, u, v)
                val nt = DynArray.length touched
                fun accum k =
                  if k >= nt then ()
                  else
                    let
                      val w = DynArray.sub (touched, k)
                      val c = Array.sub (contribVal, w)
                    in
                      Array.update (sumMean, w, Array.sub (sumMean, w) + c);
                      Array.update (sumSq, w, Array.sub (sumSq, w) + c * c);
                      accum (k + 1)
                    end
                val () = accum 0
                val t' = t + 1
              in
                if t' mod 32 = 0 andalso canStopEarly t' then t'
                else runSamples (t', rng2)
              end

          val totalSamples = runSamples (0, Random.fromSeed seed)
          val isUndir = (dir = GraphCsr.Undirected)
          val scale =
            if totalSamples = 0 then 0.0
            else if normalized then
              (Real.fromInt nAct / Real.fromInt (nAct - 2)) / Real.fromInt totalSamples
            else
              let
                val pairs = Real.fromInt nAct * Real.fromInt (nAct - 1)
                val factor = if isUndir then 0.5 * pairs else pairs
              in
                factor / Real.fromInt totalSamples
              end
          val scores = Vector.tabulate (n, fn w => Array.sub (sumMean, w) * scale)
        in
          {scores = scores, samples = totalSamples, epsilon = eps, delta = delta}
        end
    end

  (* ---- Closeness, Harmonic, Eccentricity ---- *)

  fun validateWeightsForSssp (vw : GraphCsr.view, weighted : bool) : unit =
    if not weighted then ()
    else
      let val m = GraphCsr.viewEdgeCount vw
      in
        let
          fun lp e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 checkNonNegWeight (GraphCsr.viewEdgeWeight (vw, e))
               else ();
               lp (e + 1))
        in lp 0 end
      end

  fun ssspReuse (vw : GraphCsr.view, weighted : bool, src : node_id,
                 dist : real array, qArr : int array, hp : heap4) : unit =
    let
      val n = Array.length dist
      fun clear i = if i >= n then () else (Array.update (dist, i, Real.posInf); clear (i + 1))
      val () = clear 0
    in
      if not weighted then
        let
          val head = ref 0
          val tail = ref 1
          val () = (Array.update (dist, src, 0.0); Array.update (qArr, 0, src))
          fun lp () =
            if !head >= !tail then ()
            else
              let
                val u = Array.sub (qArr, !head)
                val () = head := !head + 1
                val nd = Array.sub (dist, u) + 1.0
              in
                GraphCsr.viewFoldOut (fn (v, _, ()) =>
                  if not (Real.isFinite (Array.sub (dist, v))) then
                    (Array.update (dist, v, nd);
                     Array.update (qArr, !tail, v);
                     tail := !tail + 1)
                  else ()) () (vw, u);
                lp ()
              end
        in
          lp ()
        end
      else
        let
          val () = resetHeap4 hp
          val () = (Array.update (dist, src, 0.0); heap4PushOrDecrease (hp, src, 0.0))
          fun lp () =
            case heap4PopMin hp of
              NONE => ()
            | SOME (u, du) =>
                if du > Array.sub (dist, u) then lp ()
                else
                  (GraphCsr.viewFoldOut (fn (v, e, ()) =>
                    let
                      val nd = du + GraphCsr.viewEdgeWeight (vw, e)
                    in
                      if nd < Array.sub (dist, v) then
                        (Array.update (dist, v, nd);
                         heap4PushOrDecrease (hp, v, nd))
                      else ()
                    end) () (vw, u);
                   lp ())
        in
          lp ()
        end
    end

  fun closenessExact {harmonic : bool, normalized : bool, weighted : bool}
      (vw : GraphCsr.view) : real vector =
    let
      val () = validateWeightsForSssp (vw, weighted)
      val n = GraphCsr.viewNodeCount vw
      val (_, actArr, nAct) = activeInfo vw
      val out = Array.array (n, 0.0)
    in
      if nAct <= 1 then Array.vector out
      else
        let
          val dist = Array.array (n, Real.posInf)
          val qArr = Array.array (n, 0)
          val hp = newHeap4 n
          fun run i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (actArr, i)
                val () = ssspReuse (vw, weighted, u, dist, qArr, hp)
                val reach = ref 0
                val sumD = ref 0.0
                val sumInv = ref 0.0
                fun scan j =
                  if j >= nAct then ()
                  else
                    let val v = Array.sub (actArr, j)
                    in
                      if v <> u then
                        let val d = Array.sub (dist, v)
                        in
                          if Real.isFinite d then
                            (reach := !reach + 1;
                             sumD := !sumD + d;
                             if d > 0.0 then sumInv := !sumInv + 1.0 / d else ())
                          else ()
                        end
                      else ();
                      scan (j + 1)
                    end
                val () = scan 0
                val r = !reach
                val score =
                  if harmonic then
                    if normalized then !sumInv / Real.fromInt (nAct - 1)
                    else !sumInv
                  else if r = 0 orelse !sumD <= 0.0 then 0.0
                  else if normalized then
                    let val rr = Real.fromInt r
                    in (rr * rr) / (Real.fromInt (nAct - 1) * !sumD) end
                  else
                    1.0 / !sumD
              in
                Array.update (out, u, score);
                run (i + 1)
              end
        in
          run 0;
          Array.vector out
        end
    end

  fun harmonicCentrality {normalized : bool, weighted : bool} (vw : GraphCsr.view) : real vector =
    closenessExact {harmonic = true, normalized = normalized, weighted = weighted} vw

  fun closenessPivot {pivots : int, seed : Word64.word, normalized : bool, weighted : bool}
      (vw : GraphCsr.view) : real vector =
    let
      val () =
        if pivots <= 0 then
          GraphError.fail (GraphError.InvalidArgument, "closenessPivot: pivots must be positive")
        else ()
      val () = validateWeightsForSssp (vw, weighted)
      val n = GraphCsr.viewNodeCount vw
      val (_, actArr, nAct) = activeInfo vw
    in
      if nAct <= 1 then Array.vector (Array.array (n, 0.0))
      else if pivots >= nAct then
        closenessExact {harmonic = false, normalized = normalized, weighted = weighted} vw
      else
        let
          (* Sample `pivots` distinct vertices via partial Fisher-Yates *)
          val perm = Array.tabulate (nAct, fn i => Array.sub (actArr, i))
          fun shuffle (i, rng) =
            if i >= pivots then ()
            else
              let
                val (j, rng') = Random.int (i, nAct - 1) rng
                val tmp = Array.sub (perm, i)
              in
                Array.update (perm, i, Array.sub (perm, j));
                Array.update (perm, j, tmp);
                shuffle (i + 1, rng')
              end
          val () = shuffle (0, Random.fromSeed seed)
          val revVw = GraphCsr.reverseView vw
          val sumD = Array.array (n, 0.0)
          val reachP = Array.array (n, 0)
          val isPivot = Array.array (n, false)
          val () =
            let fun mark i = if i >= pivots then () else (Array.update (isPivot, Array.sub (perm, i), true); mark (i + 1))
            in mark 0 end
          val dist = Array.array (n, Real.posInf)
          val qArr = Array.array (n, 0)
          val hp = newHeap4 n
          fun runPivots i =
            if i >= pivots then ()
            else
              let
                val p = Array.sub (perm, i)
                val () = ssspReuse (revVw, weighted, p, dist, qArr, hp)
                fun acc j =
                  if j >= nAct then ()
                  else
                    let
                      val u = Array.sub (actArr, j)
                      val d = Array.sub (dist, u)
                    in
                      if u <> p andalso Real.isFinite d then
                        (Array.update (sumD, u, Array.sub (sumD, u) + d);
                         Array.update (reachP, u, Array.sub (reachP, u) + 1))
                      else ();
                      acc (j + 1)
                    end
              in
                acc 0;
                runPivots (i + 1)
              end
          val () = runPivots 0
          val out = Array.array (n, 0.0)
          fun finalize i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (actArr, i)
                val kEff = if Array.sub (isPivot, u) then pivots - 1 else pivots
                val r = Array.sub (reachP, u)
                val sd = Array.sub (sumD, u)
                val score =
                  if kEff <= 0 then
                    (* pivots = 1 and u is the sole pivot: compute u's exact closeness directly *)
                    let
                      val () = ssspReuse (vw, weighted, u, dist, qArr, hp)
                      val reachU = ref 0
                      val sumDU = ref 0.0
                      fun scanU j =
                        if j >= nAct then ()
                        else
                          let val v = Array.sub (actArr, j)
                          in
                            if v <> u then
                              let val d = Array.sub (dist, v)
                              in
                                if Real.isFinite d then
                                  (reachU := !reachU + 1; sumDU := !sumDU + d)
                                else ()
                              end
                            else ();
                            scanU (j + 1)
                          end
                      val () = scanU 0
                      val ru = !reachU
                    in
                      if ru = 0 orelse !sumDU <= 0.0 then 0.0
                      else if normalized then
                        let val rru = Real.fromInt ru
                        in (rru * rru) / (Real.fromInt (nAct - 1) * !sumDU) end
                      else 1.0 / !sumDU
                    end
                  else if r = 0 orelse sd <= 0.0 then 0.0
                  else
                    let
                      val estSum = sd * (Real.fromInt (nAct - 1) / Real.fromInt kEff)
                      val estReach = Real.fromInt r * (Real.fromInt (nAct - 1) / Real.fromInt kEff)
                    in
                      if normalized then (estReach * estReach) / (Real.fromInt (nAct - 1) * estSum)
                      else 1.0 / estSum
                    end
              in
                Array.update (out, u, score);
                finalize (i + 1)
              end
        in
          finalize 0;
          Array.vector out
        end
    end

  fun eccentricity {weighted : bool} (vw : GraphCsr.view) : real vector =
    let
      val () = validateWeightsForSssp (vw, weighted)
      val n = GraphCsr.viewNodeCount vw
      val (_, actArr, nAct) = activeInfo vw
      val out = Array.array (n, 0.0)
    in
      if nAct <= 1 then Array.vector out
      else
        let
          val dist = Array.array (n, Real.posInf)
          val qArr = Array.array (n, 0)
          val hp = newHeap4 n
          fun run i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (actArr, i)
                val () = ssspReuse (vw, weighted, u, dist, qArr, hp)
                val maxD = ref 0.0
                val conn = ref true
                fun scan j =
                  if j >= nAct then ()
                  else
                    let
                      val v = Array.sub (actArr, j)
                      val d = Array.sub (dist, v)
                    in
                      if not (Real.isFinite d) then conn := false
                      else if d > !maxD then maxD := d
                      else ();
                      scan (j + 1)
                    end
                val () = scan 0
              in
                Array.update (out, u, if !conn then !maxD else Real.posInf);
                run (i + 1)
              end
        in
          run 0;
          Array.vector out
        end
    end

  (* ---- O(V + E) Batagelj-Zaversnik Coreness ---- *)

  fun coreness (vw : GraphCsr.view) : int vector =
    let
      val n = GraphCsr.viewNodeCount vw
      val (active, actArr, nAct) = activeInfo vw
      val core = Array.array (n, ~1)
    in
      if nAct = 0 then Array.vector core
      else
        let
          (* Build deduplicated simple undirected adjacency over active vertices *)
          val uvw = GraphCsr.undirectedView vw
          val seen = Array.array (n, ~1)
          val adj = Array.array (n, [] : int list)
          val deg = Array.array (n, 0)
          val maxDeg = ref 0
          fun buildAdj i =
            if i >= nAct then ()
            else
              let
                val u = Array.sub (actArr, i)
                val nbrs = ref ([] : int list)
                val d = ref 0
              in
                GraphCsr.viewFoldOut (fn (v, _, ()) =>
                  if v <> u andalso Array.sub (active, v) andalso Array.sub (seen, v) <> u then
                    (Array.update (seen, v, u);
                     nbrs := v :: !nbrs;
                     d := !d + 1)
                  else ()) () (uvw, u);
                Array.update (adj, u, !nbrs);
                Array.update (deg, u, !d);
                if !d > !maxDeg then maxDeg := !d else ();
                buildAdj (i + 1)
              end
          val () = buildAdj 0
          val md = !maxDeg
          val bin = Array.array (md + 1, 0)
          val () =
            let fun cnt i = if i >= nAct then () else
                  let val d = Array.sub (deg, Array.sub (actArr, i))
                  in Array.update (bin, d, Array.sub (bin, d) + 1); cnt (i + 1) end
            in cnt 0 end
          val () =
            let
              fun pref (d, start) =
                if d > md then ()
                else
                  let val num = Array.sub (bin, d)
                  in Array.update (bin, d, start); pref (d + 1, start + num) end
            in pref (0, 0) end
          val vert = Array.array (nAct, 0)
          val pos = Array.array (n, 0)
          val () =
            let
              fun place i =
                if i >= nAct then ()
                else
                  let
                    val v = Array.sub (actArr, i)
                    val dv = Array.sub (deg, v)
                    val pv = Array.sub (bin, dv)
                  in
                    Array.update (pos, v, pv);
                    Array.update (vert, pv, v);
                    Array.update (bin, dv, pv + 1);
                    place (i + 1)
                  end
            in place 0 end
          val () =
            let
              fun restore d =
                if d <= 0 then Array.update (bin, 0, 0)
                else (Array.update (bin, d, Array.sub (bin, d - 1)); restore (d - 1))
            in restore md end
          fun peel i =
            if i >= nAct then ()
            else
              let
                val v = Array.sub (vert, i)
                val dv = Array.sub (deg, v)
              in
                Array.update (core, v, dv);
                List.app (fn u =>
                  let val du = Array.sub (deg, u)
                  in
                    if du > dv then
                      let
                        val pu = Array.sub (pos, u)
                        val pw = Array.sub (bin, du)
                        val w = Array.sub (vert, pw)
                      in
                        if u <> w then
                          (Array.update (pos, u, pw);
                           Array.update (pos, w, pu);
                           Array.update (vert, pu, w);
                           Array.update (vert, pw, u))
                        else ();
                        Array.update (bin, du, pw + 1);
                        Array.update (deg, u, du - 1)
                      end
                    else ()
                  end) (Array.sub (adj, v));
                peel (i + 1)
              end
        in
          peel 0;
          Array.vector core
        end
    end
end
