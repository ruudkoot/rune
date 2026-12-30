(* Graph isomorphism (VF2), Weisfeiler-Leman color refinement, and McKay
   nauty/Traces canonical labeling with Schreier-Sims automorphism groups.

   Implements: GRAPH_ISO *)
structure GraphIso :> GRAPH_ISO =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  datatype subgraph_mode =
      Induced
    | Monomorphic

  type match_predicates = {
    nodeMatch : (node_id * node_id -> bool) option,
    edgeMatch : (edge_id * edge_id -> bool) option
  }

  type vf2_options = {
    limits : GraphLimits.limits,
    predicates : match_predicates,
    maxMatches : int option
  }

  type wl_result = {
    hash : Word64.word,
    colors : int vector,
    canonicalCounts : (Word64.word * int) list,
    rounds : int
  }

  type nauty_result = {
    canonicalOrder : node_id vector,
    generators : int vector list,
    groupSize : IntInf.int,
    orbits : int vector
  }

  val defaultMatchPredicates : match_predicates = {
    nodeMatch = NONE,
    edgeMatch = NONE
  }

  val defaultVf2Options : vf2_options = {
    limits = GraphLimits.defaultLimits,
    predicates = defaultMatchPredicates,
    maxMatches = NONE
  }

  (* ---- 64-bit mixing helpers (SplitMix64) ---- *)

  fun mix64 (x0 : Word64.word) : Word64.word =
    let
      val x1 = Word64.xorb (x0, Word64.>> (x0, 0w30))
      val x2 = Word64.* (x1, 0wxbf58476d1ce4e5b9)
      val x3 = Word64.xorb (x2, Word64.>> (x2, 0w27))
      val x4 = Word64.* (x3, 0wx94d049bb133111eb)
    in
      Word64.xorb (x4, Word64.>> (x4, 0w31))
    end

  fun hashCombine (h : Word64.word, v : Word64.word) : Word64.word =
    mix64 (Word64.xorb (Word64.* (h, 0wx9e3779b97f4a7c15), v))

  fun hashInt (h : Word64.word, x : int) : Word64.word =
    hashCombine (h, Word64.fromLargeInt (Int.toLarge x))

  (* ---- Compact active-subgraph extraction for isomorphism / nauty ---- *)

  type edge_rec = {
    u : int,
    v : int,
    directed : bool,
    origEdge : edge_id
  }

  type compact_graph = {
    origNodeCount : int,
    k : int,
    denseToOrig : node_id vector,
    origToDense : int vector,
    edges : edge_rec vector,
    (* Per dense vertex sorted neighbor lists for fast lookup:
       each entry is (otherDense, origEdge) sorted by otherDense *)
    dirOut : (int * edge_id) vector vector,
    dirIn : (int * edge_id) vector vector,
    undirAdj : (int * edge_id) vector vector,
    selfDir : edge_id vector vector,
    selfUndir : edge_id vector vector,
    dirOutDeg : int vector,
    dirInDeg : int vector,
    undirDeg : int vector
  }

  fun cmpPair (a : int * edge_id, b : int * edge_id) : order =
    case Int.compare (#1 a, #1 b) of
      EQUAL => Int.compare (#2 a, #2 b)
    | ord => ord

  fun extractCompact (vw : GraphCsr.view) : compact_graph =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val origToDenseArr = Array.array (n, ~1)
      val denseDyn = DynArray.new (Int.max (4, n), 0)
      fun scanNodes u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             let val idx = DynArray.length denseDyn
             in
               Array.update (origToDenseArr, u, idx);
               DynArray.push (denseDyn, u)
             end
           else ();
           scanNodes (u + 1))
      val () = scanNodes 0
      val k = DynArray.length denseDyn
      val denseToOrig = DynArray.toVector denseDyn
      val origToDense = Array.vector origToDenseArr

      val edgesDyn = DynArray.new (Int.max (8, m), {u = 0, v = 0, directed = false, origEdge = 0})
      val outLists = Array.array (k, [])
      val inLists = Array.array (k, [])
      val undirLists = Array.array (k, [])
      val selfDirLists = Array.array (k, [])
      val selfUndirLists = Array.array (k, [])
      val outDegArr = Array.array (k, 0)
      val inDegArr = Array.array (k, 0)
      val undirDegArr = Array.array (k, 0)

      fun scanEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (ou, ov) = GraphCsr.viewEdgeEndpoints (vw, e)
               val du = Array.sub (origToDenseArr, ou)
               val dv = Array.sub (origToDenseArr, ov)
               val isD = GraphCsr.viewEdgeDirected (vw, e)
             in
               DynArray.push (edgesDyn, {u = du, v = dv, directed = isD, origEdge = e});
               if du = dv then
                 (if isD then
                    (Array.update (selfDirLists, du, e :: Array.sub (selfDirLists, du));
                     Array.update (outDegArr, du, Array.sub (outDegArr, du) + 1);
                     Array.update (inDegArr, du, Array.sub (inDegArr, du) + 1))
                  else
                    (Array.update (selfUndirLists, du, e :: Array.sub (selfUndirLists, du));
                     Array.update (undirDegArr, du, Array.sub (undirDegArr, du) + 1)))
               else if isD then
                 (Array.update (outLists, du, (dv, e) :: Array.sub (outLists, du));
                  Array.update (inLists, dv, (du, e) :: Array.sub (inLists, dv));
                  Array.update (outDegArr, du, Array.sub (outDegArr, du) + 1);
                  Array.update (inDegArr, dv, Array.sub (inDegArr, dv) + 1))
               else
                 (Array.update (undirLists, du, (dv, e) :: Array.sub (undirLists, du));
                  Array.update (undirLists, dv, (du, e) :: Array.sub (undirLists, dv));
                  Array.update (undirDegArr, du, Array.sub (undirDegArr, du) + 1);
                  Array.update (undirDegArr, dv, Array.sub (undirDegArr, dv) + 1))
             end
           else ();
           scanEdges (e + 1))
      val () = scanEdges 0

      fun sortVec arr =
        Vector.tabulate (k, fn i => Vector.fromList (ListSort.sort cmpPair (Array.sub (arr, i))))
      fun sortEdgeVec arr =
        Vector.tabulate (k, fn i => Vector.fromList (ListSort.sort Int.compare (Array.sub (arr, i))))
    in
      {
        origNodeCount = n,
        k = k,
        denseToOrig = denseToOrig,
        origToDense = origToDense,
        edges = DynArray.toVector edgesDyn,
        dirOut = sortVec outLists,
        dirIn = sortVec inLists,
        undirAdj = sortVec undirLists,
        selfDir = sortEdgeVec selfDirLists,
        selfUndir = sortEdgeVec selfUndirLists,
        dirOutDeg = Array.vector outDegArr,
        dirInDeg = Array.vector inDegArr,
        undirDeg = Array.vector undirDegArr
      }
    end

  (* Binary search range of edges to target `v` inside sorted `(int * edge_id) vector` *)
  fun findEdgeSlice (vec : (int * edge_id) vector, target : int) : int * int =
    let
      val len = Vector.length vec
      fun lowerBound (lo, hi) =
        if lo >= hi then lo
        else
          let
            val mid = lo + (hi - lo) div 2
            val key = #1 (Vector.sub (vec, mid))
          in
            if key < target then lowerBound (mid + 1, hi)
            else lowerBound (lo, mid)
          end
      val start = lowerBound (0, len)
      fun upperBound i =
        if i >= len then i
        else if #1 (Vector.sub (vec, i)) = target then upperBound (i + 1)
        else i
    in
      (start, upperBound start)
    end

  (* ---- Bipartite matching on small parallel-edge slices for edgeMatch ---- *)

  fun edgesCompatible (edgePredOpt : (edge_id * edge_id -> bool) option,
                       induced : bool,
                       pVec : (int * edge_id) vector, pLo : int, pHi : int,
                       tVec : (int * edge_id) vector, tLo : int, tHi : int) : bool =
    let
      val cp = pHi - pLo
      val ct = tHi - tLo
    in
      if induced andalso cp <> ct then false
      else if not induced andalso cp > ct then false
      else if cp = 0 then true
      else
        case edgePredOpt of
          NONE => true
        | SOME pred =>
            if cp = 1 andalso ct = 1 then
              pred (#2 (Vector.sub (pVec, pLo)), #2 (Vector.sub (tVec, tLo)))
            else if cp = 1 then
              let
                val pe = #2 (Vector.sub (pVec, pLo))
                fun any j =
                  if j >= tHi then false
                  else if pred (pe, #2 (Vector.sub (tVec, j))) then true
                  else any (j + 1)
              in
                any tLo
              end
            else
              (* Augmenting path matching for parallel edges (rare) *)
              let
                val matchT = Array.array (ct, ~1)
                val seen = Array.array (ct, ~1)
                fun tryAug (i, stamp) =
                  let
                    val pe = #2 (Vector.sub (pVec, pLo + i))
                    fun loop j =
                      if j >= ct then false
                      else if Array.sub (seen, j) <> stamp
                              andalso pred (pe, #2 (Vector.sub (tVec, tLo + j)))
                      then
                        (Array.update (seen, j, stamp);
                         let val prev = Array.sub (matchT, j)
                         in
                           if prev < 0 orelse tryAug (prev, stamp) then
                             (Array.update (matchT, j, i); true)
                           else loop (j + 1)
                         end)
                      else loop (j + 1)
                  in
                    loop 0
                  end
                fun matchAll i =
                  if i >= cp then true
                  else if tryAug (i, i) then matchAll (i + 1)
                  else false
              in
                matchAll 0
              end
    end

  fun selfEdgesCompatible (edgePredOpt : (edge_id * edge_id -> bool) option,
                           induced : bool,
                           pSelf : edge_id vector,
                           tSelf : edge_id vector) : bool =
    let
      val cp = Vector.length pSelf
      val ct = Vector.length tSelf
    in
      if induced andalso cp <> ct then false
      else if not induced andalso cp > ct then false
      else if cp = 0 then true
      else
        case edgePredOpt of
          NONE => true
        | SOME pred =>
            if cp = 1 andalso ct = 1 then
              pred (Vector.sub (pSelf, 0), Vector.sub (tSelf, 0))
            else
              let
                val matchT = Array.array (ct, ~1)
                val seen = Array.array (ct, ~1)
                fun tryAug (i, stamp) =
                  let
                    val pe = Vector.sub (pSelf, i)
                    fun loop j =
                      if j >= ct then false
                      else if Array.sub (seen, j) <> stamp
                              andalso pred (pe, Vector.sub (tSelf, j))
                      then
                        (Array.update (seen, j, stamp);
                         let val prev = Array.sub (matchT, j)
                         in
                           if prev < 0 orelse tryAug (prev, stamp) then
                             (Array.update (matchT, j, i); true)
                           else loop (j + 1)
                         end)
                      else loop (j + 1)
                  in
                    loop 0
                  end
                fun matchAll i =
                  if i >= cp then true
                  else if tryAug (i, i) then matchAll (i + 1)
                  else false
              in
                matchAll 0
              end
    end

  (* ---- VF2 / VF2++ Isomorphism and Subgraph Isomorphism ---- *)

  fun vf2Order (g : compact_graph) : int vector =
    let
      val k = #k g
      val deg = Array.tabulate (k, fn u =>
        Vector.sub (#dirOutDeg g, u) + Vector.sub (#dirInDeg g, u) + Vector.sub (#undirDeg g, u))
      val placed = Array.array (k, false)
      val conn = Array.array (k, 0)
      val order = DynArray.new (Int.max (4, k), 0)

      fun addNbrConn vec =
        Vector.app (fn (v, _) =>
          if not (Array.sub (placed, v)) then
            Array.update (conn, v, Array.sub (conn, v) + 1)
          else ()) vec

      fun pickNext () =
        let
          fun loop (u, bestU, bestConn, bestDeg) =
            if u >= k then bestU
            else if Array.sub (placed, u) then loop (u + 1, bestU, bestConn, bestDeg)
            else
              let
                val c = Array.sub (conn, u)
                val d = Array.sub (deg, u)
              in
                if bestU < 0 orelse c > bestConn orelse (c = bestConn andalso d > bestDeg) then
                  loop (u + 1, u, c, d)
                else
                  loop (u + 1, bestU, bestConn, bestDeg)
              end
        in
          loop (0, ~1, ~1, ~1)
        end

      fun step count =
        if count >= k then ()
        else
          let val u = pickNext ()
          in
            Array.update (placed, u, true);
            DynArray.push (order, u);
            addNbrConn (Vector.sub (#dirOut g, u));
            addNbrConn (Vector.sub (#dirIn g, u));
            addNbrConn (Vector.sub (#undirAdj g, u));
            step (count + 1)
          end
      val () = step 0
    in
      DynArray.toVector order
    end

  datatype vf2_frame =
      Vf2Frame of {
        depth : int,
        u : int,
        cands : int list,
        mappedV : int option
      }

  fun runVf2 (fullIso : bool,
              induced : bool,
              opts : vf2_options,
              patVw : GraphCsr.view,
              tgtVw : GraphCsr.view) : node_id vector list =
    let
      val () = GraphLimits.validate (#limits opts)
      val maxMatchesOpt = #maxMatches opts
      val () =
        case maxMatchesOpt of
          SOME m =>
            if m < 0 then
              GraphError.fail (GraphError.InvalidArgument, "maxMatches must be non-negative")
            else ()
        | NONE => ()
      val maxStates = #maxIsoStates (#limits opts)
      val p = extractCompact patVw
      val t = extractCompact tgtVw
      val kp = #k p
      val kt = #k t
      val ep = Vector.length (#edges p)
      val et = Vector.length (#edges t)
      val np = #origNodeCount p
      val nodePred = #nodeMatch (#predicates opts)
      val edgePred = #edgeMatch (#predicates opts)
      val wantZero = case maxMatchesOpt of SOME 0 => true | _ => false
    in
      if wantZero then []
      else if fullIso andalso (kp <> kt orelse ep <> et) then []
      else if kp > kt orelse ep > et then []
      else if kp = 0 then [Vector.tabulate (np, fn _ => ~1)]
      else
        let
          val order = vf2Order p
          val core1 = Array.array (kp, ~1)
          val core2 = Array.array (kt, ~1)
          (* T-set membership depths (0 = not in set, >0 = depth added) *)
          val in1 = Array.array (kp, 0)
          val out1 = Array.array (kp, 0)
          val und1 = Array.array (kp, 0)
          val in2 = Array.array (kt, 0)
          val out2 = Array.array (kt, 0)
          val und2 = Array.array (kt, 0)

          val t1InCnt = ref 0
          val t1OutCnt = ref 0
          val t1UndCnt = ref 0
          val t2InCnt = ref 0
          val t2OutCnt = ref 0
          val t2UndCnt = ref 0

          fun degLess (u, v) =
            Vector.sub (#dirOutDeg p, u) <= Vector.sub (#dirOutDeg t, v)
            andalso Vector.sub (#dirInDeg p, u) <= Vector.sub (#dirInDeg t, v)
            andalso Vector.sub (#undirDeg p, u) <= Vector.sub (#undirDeg t, v)

          fun degExact (u, v) =
            Vector.sub (#dirOutDeg p, u) = Vector.sub (#dirOutDeg t, v)
            andalso Vector.sub (#dirInDeg p, u) = Vector.sub (#dirInDeg t, v)
            andalso Vector.sub (#undirDeg p, u) = Vector.sub (#undirDeg t, v)

          fun nodeCompat (u, v) =
            (if fullIso then degExact (u, v) else degLess (u, v))
            andalso selfEdgesCompatible (edgePred, induced,
                      Vector.sub (#selfDir p, u), Vector.sub (#selfDir t, v))
            andalso selfEdgesCompatible (edgePred, induced,
                      Vector.sub (#selfUndir p, u), Vector.sub (#selfUndir t, v))
            andalso (case nodePred of
                       NONE => true
                     | SOME pred => pred (Vector.sub (#denseToOrig p, u), Vector.sub (#denseToOrig t, v)))

          (* Check syntactic and semantic feasibility of pairing u -> v *)
          fun feasible (u, v) =
            if Array.sub (core2, v) >= 0 then false
            else if not (nodeCompat (u, v)) then false
            else
              let
                (* 1. Every neighbor u' of u already in core1 must match edge structure to core1[u'] in t *)
                val pOut = Vector.sub (#dirOut p, u)
                val pIn = Vector.sub (#dirIn p, u)
                val pUnd = Vector.sub (#undirAdj p, u)
                val tOut = Vector.sub (#dirOut t, v)
                val tIn = Vector.sub (#dirIn t, v)
                val tUnd = Vector.sub (#undirAdj t, v)

                val c1In = ref 0
                val c1Out = ref 0
                val c1Und = ref 0
                val c1New = ref 0

                fun checkPatNeighbors (vec, tVec, isInFlag, isOutFlag, isUndFlag) =
                  let
                    val len = Vector.length vec
                    fun loop i =
                      if i >= len then true
                      else
                        let
                          val (u', _) = Vector.sub (vec, i)
                          (* skip duplicate parallel neighbor checks by advancing to run end *)
                          fun runEnd j =
                            if j >= len then j
                            else if #1 (Vector.sub (vec, j)) = u' then runEnd (j + 1)
                            else j
                          val jEnd = runEnd (i + 1)
                        in
                          if u' = u then loop jEnd
                          else
                            let val v' = Array.sub (core1, u')
                            in
                              if v' >= 0 then
                                let
                                  val (tLo, tHi) = findEdgeSlice (tVec, v')
                                in
                                  if edgesCompatible (edgePred, induced, vec, i, jEnd, tVec, tLo, tHi) then
                                    loop jEnd
                                  else false
                                end
                              else
                                (if isInFlag then
                                   (if Array.sub (in1, u') > 0 then c1In := !c1In + 1 else c1New := !c1New + 1)
                                 else if isOutFlag then
                                   (if Array.sub (out1, u') > 0 then c1Out := !c1Out + 1 else c1New := !c1New + 1)
                                 else if isUndFlag then
                                   (if Array.sub (und1, u') > 0 then c1Und := !c1Und + 1 else c1New := !c1New + 1)
                                 else ();
                                 loop jEnd)
                            end
                        end
                  in
                    loop 0
                  end

                val okP =
                  checkPatNeighbors (pOut, tOut, false, true, false)
                  andalso checkPatNeighbors (pIn, tIn, true, false, false)
                  andalso checkPatNeighbors (pUnd, tUnd, false, false, true)
              in
                if not okP then false
                else
                  let
                    val c2In = ref 0
                    val c2Out = ref 0
                    val c2Und = ref 0
                    val c2New = ref 0

                    fun checkTgtNeighbors (tVec, pVec, isInFlag, isOutFlag, isUndFlag) =
                      let
                        val len = Vector.length tVec
                        fun loop i =
                          if i >= len then true
                          else
                            let
                              val (v', _) = Vector.sub (tVec, i)
                              fun runEnd j =
                                if j >= len then j
                                else if #1 (Vector.sub (tVec, j)) = v' then runEnd (j + 1)
                                else j
                              val jEnd = runEnd (i + 1)
                            in
                              if v' = v then loop jEnd
                              else
                                let val u' = Array.sub (core2, v')
                                in
                                  if u' >= 0 then
                                    if induced then
                                      let val (pLo, pHi) = findEdgeSlice (pVec, u')
                                      in
                                        if pHi - pLo = jEnd - i then loop jEnd else false
                                      end
                                    else loop jEnd
                                  else
                                    (if isInFlag then
                                       (if Array.sub (in2, v') > 0 then c2In := !c2In + 1 else c2New := !c2New + 1)
                                     else if isOutFlag then
                                       (if Array.sub (out2, v') > 0 then c2Out := !c2Out + 1 else c2New := !c2New + 1)
                                     else if isUndFlag then
                                       (if Array.sub (und2, v') > 0 then c2Und := !c2Und + 1 else c2New := !c2New + 1)
                                     else ();
                                     loop jEnd)
                                end
                            end
                      in
                        loop 0
                      end

                    val okT =
                      checkTgtNeighbors (tOut, pOut, false, true, false)
                      andalso checkTgtNeighbors (tIn, pIn, true, false, false)
                      andalso checkTgtNeighbors (tUnd, pUnd, false, false, true)
                  in
                    if not okT then false
                    else if fullIso then
                      !c1In = !c2In andalso !c1Out = !c2Out andalso !c1Und = !c2Und andalso !c1New = !c2New
                    else if induced then
                      !c1In <= !c2In andalso !c1Out <= !c2Out andalso !c1Und <= !c2Und andalso !c1New <= !c2New
                    else
                      (* Monomorphic: target only needs enough unmatched vertices in neighborhood/total *)
                      true
                  end
              end

          fun updateTermOnAdd (u, v, d1) =
            let
              val () = Array.update (core1, u, v)
              val () = Array.update (core2, v, u)
              fun mark (vec, arr, cntRef) =
                Vector.app (fn (w, _) =>
                  if Array.sub (arr, w) = 0 then
                    (Array.update (arr, w, d1); cntRef := !cntRef + 1)
                  else ()) vec
            in
              mark (Vector.sub (#dirIn p, u), in1, t1InCnt);
              mark (Vector.sub (#dirOut p, u), out1, t1OutCnt);
              mark (Vector.sub (#undirAdj p, u), und1, t1UndCnt);
              mark (Vector.sub (#dirIn t, v), in2, t2InCnt);
              mark (Vector.sub (#dirOut t, v), out2, t2OutCnt);
              mark (Vector.sub (#undirAdj t, v), und2, t2UndCnt)
            end

          fun restoreTermOnDel (u, v, d1) =
            let
              val () = Array.update (core1, u, ~1)
              val () = Array.update (core2, v, ~1)
              fun unmark (vec, arr, cntRef) =
                Vector.app (fn (w, _) =>
                  if Array.sub (arr, w) = d1 then
                    (Array.update (arr, w, 0); cntRef := !cntRef - 1)
                  else ()) vec
            in
              unmark (Vector.sub (#dirIn p, u), in1, t1InCnt);
              unmark (Vector.sub (#dirOut p, u), out1, t1OutCnt);
              unmark (Vector.sub (#undirAdj p, u), und1, t1UndCnt);
              unmark (Vector.sub (#dirIn t, v), in2, t2InCnt);
              unmark (Vector.sub (#dirOut t, v), out2, t2OutCnt);
              unmark (Vector.sub (#undirAdj t, v), und2, t2UndCnt)
            end

          fun buildCandidates (u : int) : int list =
            let
              (* Restrict target candidates using an already-matched neighbor of u when available *)
              fun findMappedNbr (vec, tgtLookup) =
                let
                  val len = Vector.length vec
                  fun loop i =
                    if i >= len then NONE
                    else
                      let val u' = #1 (Vector.sub (vec, i))
                      in
                        if u' <> u andalso Array.sub (core1, u') >= 0 then
                          SOME (tgtLookup (Array.sub (core1, u')))
                        else loop (i + 1)
                      end
                in
                  loop 0
                end
              val candVecOpt =
                case findMappedNbr (Vector.sub (#dirOut p, u), fn v' => Vector.sub (#dirIn t, v')) of
                  SOME cv => SOME cv
                | NONE =>
                    (case findMappedNbr (Vector.sub (#dirIn p, u), fn v' => Vector.sub (#dirOut t, v')) of
                       SOME cv => SOME cv
                     | NONE => findMappedNbr (Vector.sub (#undirAdj p, u), fn v' => Vector.sub (#undirAdj t, v')))
            in
              case candVecOpt of
                SOME cv =>
                  let
                    val len = Vector.length cv
                    fun collect (i, prev, acc) =
                      if i >= len then List.rev acc
                      else
                        let val v = #1 (Vector.sub (cv, i))
                        in
                          if v = prev then collect (i + 1, prev, acc)
                          else if feasible (u, v) then collect (i + 1, v, v :: acc)
                          else collect (i + 1, v, acc)
                        end
                  in
                    collect (0, ~1, [])
                  end
              | NONE =>
                  let
                    fun collect (v, acc) =
                      if v < 0 then acc
                      else if feasible (u, v) then collect (v - 1, v :: acc)
                      else collect (v - 1, acc)
                  in
                    collect (kt - 1, [])
                  end
            end

          fun snapshotMapping () : node_id vector =
            Vector.tabulate (np, fn origU =>
              let val du = Vector.sub (#origToDense p, origU)
              in
                if du < 0 then ~1
                else Vector.sub (#denseToOrig t, Array.sub (core1, du))
              end)

          val states = ref 0
          val results = ref []
          val numResults = ref 0

          fun reachedLimit () =
            case maxMatchesOpt of
              SOME lim => !numResults >= lim
            | NONE => false

          val u0 = Vector.sub (order, 0)
          val initStack = [Vf2Frame {depth = 0, u = u0, cands = buildCandidates u0, mappedV = NONE}]

          fun search [] = ()
            | search (Vf2Frame {depth, u, cands, mappedV} :: rest) =
                if reachedLimit () then ()
                else
                  let
                    val () =
                      case mappedV of
                        SOME v => restoreTermOnDel (u, v, depth + 1)
                      | NONE => ()
                  in
                    case cands of
                      [] => search rest
                    | v :: more =>
                        let
                          val () = states := !states + 1
                          val () =
                            if !states > maxStates then
                              GraphError.fail (GraphError.LimitExceeded,
                                "VF2 isomorphism search exceeded maxIsoStates " ^ Int.toString maxStates)
                            else ()
                          val () = updateTermOnAdd (u, v, depth + 1)
                          val parentFrame = Vf2Frame {depth = depth, u = u, cands = more, mappedV = SOME v}
                        in
                          if depth + 1 >= kp then
                            (results := snapshotMapping () :: !results;
                             numResults := !numResults + 1;
                             search (parentFrame :: rest))
                          else
                            let
                              val nextU = Vector.sub (order, depth + 1)
                              val nextCands = buildCandidates nextU
                              val childFrame = Vf2Frame {depth = depth + 1, u = nextU, cands = nextCands, mappedV = NONE}
                            in
                              search (childFrame :: parentFrame :: rest)
                            end
                        end
                  end
          val () = search initStack
        in
          List.rev (!results)
        end
    end

  fun vf2Iso (opts : vf2_options) (pat : GraphCsr.view, tgt : GraphCsr.view) : node_id vector option =
    let
      val opts1 = {limits = #limits opts, predicates = #predicates opts, maxMatches = SOME 1}
    in
      case runVf2 (true, true, opts1, pat, tgt) of
        [] => NONE
      | m :: _ => SOME m
    end

  fun vf2AllIso (opts : vf2_options) (pat : GraphCsr.view, tgt : GraphCsr.view) : node_id vector list =
    runVf2 (true, true, opts, pat, tgt)

  fun vf2SubgraphIso (mode : subgraph_mode) (opts : vf2_options)
                     (pat : GraphCsr.view, tgt : GraphCsr.view) : node_id vector list =
    let val induced = case mode of Induced => true | Monomorphic => false
    in runVf2 (false, induced, opts, pat, tgt) end

  (* ---- 1-WL Weisfeiler-Leman Color Refinement ---- *)

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun cmpTaggedNbr ((t1, c1), (t2, c2)) =
    case Int.compare (t1, t2) of
      EQUAL => Int.compare (c1, c2)
    | ord => ord

  fun cmpWlSig ((c1, l1 : (int * int) list), (c2, l2 : (int * int) list)) =
    case Int.compare (c1, c2) of
      EQUAL =>
        let
          fun cmpL ([], []) = EQUAL
            | cmpL ([], _) = LESS
            | cmpL (_, []) = GREATER
            | cmpL (a :: xs, b :: ys) =
                case cmpTaggedNbr (a, b) of
                  EQUAL => cmpL (xs, ys)
                | ord => ord
        in
          cmpL (l1, l2)
        end
    | ord => ord

  fun wl1Hash {rounds : int, nodeColors : int vector option} (vw : GraphCsr.view) : wl_result =
    let
      val () =
        if rounds < 0 then
          GraphError.fail (GraphError.InvalidArgument, "wl1Hash rounds must be non-negative")
        else ()
      val g = extractCompact vw
      val n = #origNodeCount g
      val k = #k g
      val () =
        case nodeColors of
          SOME vc =>
            if Vector.length vc <> n then
              GraphError.fail (GraphError.InvalidArgument, "wl1Hash nodeColors length mismatch")
            else ()
        | NONE => ()
    in
      if k = 0 then
        {
          hash = 0wx9e3779b97f4a7c15,
          colors = Vector.tabulate (n, fn _ => ~1),
          canonicalCounts = [],
          rounds = 0
        }
      else
        let
          (* Initial colors *)
          val rawInit = Array.tabulate (k, fn u =>
            let
              val origU = Vector.sub (#denseToOrig g, u)
              val baseC = case nodeColors of SOME vc => Vector.sub (vc, origU) | NONE => 0
              val sDir = Vector.length (Vector.sub (#selfDir g, u))
              val sUnd = Vector.length (Vector.sub (#selfUndir g, u))
            in
              (baseC, [(0, sDir), (1, sUnd)])
            end)
          val curColors = Array.array (k, 0)
          val numClasses = ref 0
          val classSigRef : Word64.word vector ref = ref (Vector.fromList [])

          fun hashInitSig (baseC : int, sDir : int, sUnd : int) : Word64.word =
            mix64 (hashInt (hashInt (hashInt (0wx123456789abcdef1, baseC), sDir), sUnd))

          fun hashStepSig (prevHashes : Word64.word vector, cU : int, sortedNbrs : (int * int) list) : Word64.word =
            let
              val h0 = hashCombine (0wx243f6a8885a308d3, Vector.sub (prevHashes, cU))
              val h1 = List.foldl (fn ((tg, nc), h) =>
                if tg <= 2 then
                  hashCombine (hashInt (h, tg), Vector.sub (prevHashes, nc))
                else
                  hashInt (hashInt (h, tg), nc)) h0 sortedNbrs
            in
              mix64 h1
            end

          fun compressSignatures (sigs : (int * (int * int) list) array,
                                  hashOfSig : (int * (int * int) list) -> Word64.word) : int * Word64.word vector =
            let
              val idxs = Array.tabulate (k, fn i => i)
              val () = ArraySort.sort (fn (i, j) => cmpWlSig (Array.sub (sigs, i), Array.sub (sigs, j))) idxs
              val hashesRev = ref ([] : Word64.word list)
              val cid = ref ~1
              fun assign i =
                if i >= k then ()
                else
                  let
                    val u = Array.sub (idxs, i)
                    val isNew =
                      if i = 0 then true
                      else
                        let val prevU = Array.sub (idxs, i - 1)
                        in cmpWlSig (Array.sub (sigs, prevU), Array.sub (sigs, u)) <> EQUAL end
                    val c =
                      if isNew then
                        (cid := !cid + 1;
                         hashesRev := hashOfSig (Array.sub (sigs, u)) :: !hashesRev;
                         !cid)
                      else !cid
                  in
                    Array.update (curColors, u, c);
                    assign (i + 1)
                  end
              val () = assign 0
            in
              (!cid + 1, Vector.fromList (List.rev (!hashesRev)))
            end

          val (initClasses, initHashes) =
            compressSignatures (rawInit, fn (baseC, ls) =>
              case ls of
                [(_, sDir), (_, sUnd)] => hashInitSig (baseC, sDir, sUnd)
              | _ => hashInitSig (baseC, 0, 0))
          val () = (numClasses := initClasses; classSigRef := initHashes)

          fun runRound (r, prevClasses, prevHashes) =
            if r >= rounds then r
            else
              let
                val sigs = Array.tabulate (k, fn u =>
                  let
                    val cU = Array.sub (curColors, u)
                    fun addVec (tag, vec, acc) =
                      Vector.foldl (fn ((v, _), a) => (tag, Array.sub (curColors, v)) :: a) acc vec
                    val acc0 = []
                    val acc1 = addVec (0, Vector.sub (#dirOut g, u), acc0)
                    val acc2 = addVec (1, Vector.sub (#dirIn g, u), acc1)
                    val acc3 = addVec (2, Vector.sub (#undirAdj g, u), acc2)
                    val sDir = Vector.length (Vector.sub (#selfDir g, u))
                    val sUnd = Vector.length (Vector.sub (#selfUndir g, u))
                    val acc4 = if sDir > 0 then (3, sDir) :: acc3 else acc3
                    val acc5 = if sUnd > 0 then (4, sUnd) :: acc4 else acc4
                    val sorted = ListSort.sort cmpTaggedNbr acc5
                  in
                    (cU, sorted)
                  end)
                val (newClasses, newHashes) =
                  compressSignatures (sigs, fn (cU, sorted) => hashStepSig (prevHashes, cU, sorted))
              in
                numClasses := newClasses;
                classSigRef := newHashes;
                if newClasses = prevClasses andalso r > 0 then r
                else runRound (r + 1, newClasses, newHashes)
              end
          val roundsDone = runRound (0, initClasses, initHashes)

          (* Compute canonical color histogram from permutation-invariant class hashes *)
          val nc = !numClasses
          val classCounts = Array.array (nc, 0)
          val () = Array.app (fn c => Array.update (classCounts, c, Array.sub (classCounts, c) + 1)) curColors
          val classSig = !classSigRef

          val countsList =
            ListSort.sort (fn ((s1, n1), (s2, n2)) =>
              case Word64.compare (s1, s2) of
                EQUAL => Int.compare (n1, n2)
              | ord => ord)
              (List.tabulate (nc, fn c => (Vector.sub (classSig, c), Array.sub (classCounts, c))))

          (* Final graph hash combines vertex color histogram + canonical edge color pairs *)
          val edgeTokens =
            ListSort.sort (fn ((u1, v1, d1), (u2, v2, d2)) =>
              case Int.compare (u1, u2) of
                EQUAL => (case Int.compare (v1, v2) of EQUAL => Int.compare (d1, d2) | o2 => o2)
              | o1 => o1)
              (Vector.foldr (fn ({u, v, directed, ...}, acc) =>
                let
                  val cu = Array.sub (curColors, u)
                  val cv = Array.sub (curColors, v)
                  val tok =
                    if directed then (cu, cv, 1)
                    else if cu <= cv then (cu, cv, 0)
                    else (cv, cu, 0)
                in
                  tok :: acc
                end) [] (#edges g))

          val hGraph0 = hashInt (hashInt (0wxcafebabe01234567, k), Vector.length (#edges g))
          val hGraph1 =
            List.foldl (fn ((sigW, cnt), h) => hashInt (hashCombine (h, sigW), cnt)) hGraph0 countsList
          val hGraph2 =
            List.foldl (fn ((cu, cv, d), h) => hashInt (hashInt (hashInt (h, cu), cv), d)) hGraph1 edgeTokens

          val outColors = Vector.tabulate (n, fn origU =>
            let val du = Vector.sub (#origToDense g, origU)
            in if du < 0 then ~1 else Array.sub (curColors, du) end)
        in
          {
            hash = mix64 hGraph2,
            colors = outColors,
            canonicalCounts = countsList,
            rounds = roundsDone
          }
        end
    end

  (* ---- Schreier-Sims BSGS for exact |Aut(G)|, orbits, and sifting ---- *)

  fun permIdentity (k : int) : int vector = Vector.tabulate (k, fn i => i)

  fun permIsIdentity (p : int vector) : bool =
    let
      val k = Vector.length p
      fun loop i = if i >= k then true else if Vector.sub (p, i) = i then loop (i + 1) else false
    in
      loop 0
    end

  (* (p o q)[i] = p[q[i]] *)
  fun permCompose (p : int vector, q : int vector) : int vector =
    Vector.tabulate (Vector.length p, fn i => Vector.sub (p, Vector.sub (q, i)))

  fun permInverse (p : int vector) : int vector =
    let
      val k = Vector.length p
      val arr = Array.array (k, 0)
      fun fill i =
        if i >= k then ()
        else (Array.update (arr, Vector.sub (p, i), i); fill (i + 1))
      val () = fill 0
    in
      Array.vector arr
    end

  type bsgs_level = {
    basePt : int,
    gens : int vector list ref,
    orbit : int list ref,
    inOrbit : bool array,
    transversal : int vector option array
  }

  type bsgs = {
    k : int,
    levels : bsgs_level DynArray.t,
    strongGens : int vector DynArray.t
  }

  fun newBsgs (k : int) : bsgs = {
    k = k,
    levels = DynArray.new (8, {
      basePt = 0,
      gens = ref [],
      orbit = ref [],
      inOrbit = Array.array (0, false),
      transversal = Array.array (0, NONE)
    }),
    strongGens = DynArray.new (16, permIdentity 0)
  }

  fun makeLevel (k : int, b : int) : bsgs_level =
    let
      val inOrb = Array.array (k, false)
      val trans = Array.array (k, NONE)
      val () = Array.update (inOrb, b, true)
      val () = Array.update (trans, b, SOME (permIdentity k))
    in
      {
        basePt = b,
        gens = ref [],
        orbit = ref [b],
        inOrbit = inOrb,
        transversal = trans
      }
    end

  fun bsgsSiftAndAdd (bs : bsgs, g0 : int vector) : bool =
    if permIsIdentity g0 then false
    else
      let
        val k = #k bs
        val levels = #levels bs
        val pending : (int * int vector) DynArray.t = DynArray.new (16, (0, g0))
        val () = DynArray.push (pending, (0, g0))
        val addedTop = ref false

        fun insertGenAt (lvlIdx : int, gen : int vector) : unit =
          let
            val lv = DynArray.sub (levels, lvlIdx)
            val gensRef = #gens lv
            val orbRef = #orbit lv
            val inOrb = #inOrbit lv
            val trans = #transversal lv
            val oldPts = !orbRef
            val oldGens = !gensRef
            val () = gensRef := gen :: oldGens
            val newPts = ref []
            val bfsQ = ref (Queue.empty : int Queue.t)

            (* Check new generator against all existing orbit points *)
            val () = List.app (fn p =>
              let
                val uP = valOf (Array.sub (trans, p))
                val q = Vector.sub (gen, p)
              in
                if not (Array.sub (inOrb, q)) then
                  (Array.update (inOrb, q, true);
                   Array.update (trans, q, SOME (permCompose (gen, uP)));
                   orbRef := q :: !orbRef;
                   newPts := q :: !newPts;
                   bfsQ := Queue.enqueue (!bfsQ, q))
                else
                  let
                    val uQ = valOf (Array.sub (trans, q))
                    val sch = permCompose (permInverse uQ, permCompose (gen, uP))
                  in
                    if not (permIsIdentity sch) then
                      DynArray.push (pending, (lvlIdx + 1, sch))
                    else ()
                  end
              end) oldPts

            (* Expand BFS from newly added orbit points using ALL generators at this level *)
            fun bfs () =
              case Queue.dequeue (!bfsQ) of
                NONE => ()
              | SOME (p, qRest) =>
                  let
                    val () = bfsQ := qRest
                    val uP = valOf (Array.sub (trans, p))
                  in
                    List.app (fn s =>
                      let val q = Vector.sub (s, p)
                      in
                        if not (Array.sub (inOrb, q)) then
                          (Array.update (inOrb, q, true);
                           Array.update (trans, q, SOME (permCompose (s, uP)));
                           orbRef := q :: !orbRef;
                           newPts := q :: !newPts;
                           bfsQ := Queue.enqueue (!bfsQ, q))
                        else
                          let
                            val uQ = valOf (Array.sub (trans, q))
                            val sch = permCompose (permInverse uQ, permCompose (s, uP))
                          in
                            if not (permIsIdentity sch) then
                              DynArray.push (pending, (lvlIdx + 1, sch))
                            else ()
                          end
                      end) (!gensRef);
                    bfs ()
                  end
            val () = bfs ()
          in
            ()
          end

        fun insertGenUpTo (targetLvl : int, gen : int vector) : unit =
          let
            fun lp j =
              if j > targetLvl then ()
              else (insertGenAt (j, gen); lp (j + 1))
          in
            lp 0
          end

        fun siftOne (startLvl : int, perm0 : int vector) : bool =
          let
            val numLvls = DynArray.length levels
            fun loop (lvl, perm) =
              if permIsIdentity perm then false
              else if lvl >= numLvls then
                let
                  fun firstMoved i =
                    if i >= k then ~1
                    else if Vector.sub (perm, i) <> i then i
                    else firstMoved (i + 1)
                  val bNew = firstMoved 0
                in
                  if bNew < 0 then false
                  else
                    (DynArray.push (levels, makeLevel (k, bNew));
                     insertGenUpTo (numLvls, perm);
                     true)
                end
              else
                let
                  val lv = DynArray.sub (levels, lvl)
                  val b = #basePt lv
                  val p = Vector.sub (perm, b)
                in
                  if Array.sub (#inOrbit lv, p) then
                    let
                      val uP = valOf (Array.sub (#transversal lv, p))
                      val perm' = permCompose (permInverse uP, perm)
                    in
                      loop (lvl + 1, perm')
                    end
                  else
                    (insertGenUpTo (lvl, perm);
                     true)
                end
          in
            loop (startLvl, perm0)
          end

        fun processQueue idx =
          if idx >= DynArray.length pending then ()
          else
            let
              val (lvl, h) = DynArray.sub (pending, idx)
              val res = siftOne (lvl, h)
            in
              if idx = 0 andalso res then
                (addedTop := true; DynArray.push (#strongGens bs, g0))
              else ();
              processQueue (idx + 1)
            end
        val () = processQueue 0
      in
        !addedTop
      end

  fun bsgsOrder (bs : bsgs) : IntInf.int =
    let
      val levels = #levels bs
      val n = DynArray.length levels
      fun loop (i, acc) =
        if i >= n then acc
        else
          let val orbLen = IntInf.fromInt (List.length (!(#orbit (DynArray.sub (levels, i)))))
          in loop (i + 1, IntInf.* (acc, orbLen)) end
    in
      loop (0, 1)
    end

  fun computeGlobalOrbits (k : int, gens : int vector list) : int vector =
    let
      val parent = Array.tabulate (k, fn i => i)
      fun find x =
        let val p = Array.sub (parent, x)
        in
          if p = x then x
          else let val r = find p in Array.update (parent, x, r); r end
        end
      fun union (a, b) =
        let
          val ra = find a
          val rb = find b
        in
          if ra = rb then ()
          else if ra < rb then Array.update (parent, rb, ra)
          else Array.update (parent, ra, rb)
        end
      val () = List.app (fn g =>
        let
          fun loop i = if i >= k then () else (union (i, Vector.sub (g, i)); loop (i + 1))
        in loop 0 end) gens
    in
      Vector.tabulate (k, fn i => find i)
    end

  (* ---- McKay nauty/Traces Canonical Labeling ---- *)

  datatype canon_edge =
      CanonEdge of int * int * int * int (* (i, j, undirCount, dirCount) *)

  fun cmpCanonEdge (CanonEdge (i1, j1, u1, d1), CanonEdge (i2, j2, u2, d2)) =
    case Int.compare (i1, i2) of
      EQUAL =>
        (case Int.compare (j1, j2) of
           EQUAL =>
             (case Int.compare (u1, u2) of
                EQUAL => Int.compare (d1, d2)
              | o3 => o3)
         | o2 => o2)
    | o1 => o1

  (* Compare two canonical sorted edge lists in exact dense adjacency-matrix order:
     smaller (i, j) entry present means LARGER matrix entry (`1 > 0`). *)
  fun cmpCanonAdj (a : canon_edge vector, b : canon_edge vector) : order =
    let
      val la = Vector.length a
      val lb = Vector.length b
      fun loop (ia, ib) =
        if ia >= la andalso ib >= lb then EQUAL
        else if ia >= la then LESS
        else if ib >= lb then GREATER
        else
          let
            val CanonEdge (i1, j1, u1, d1) = Vector.sub (a, ia)
            val CanonEdge (i2, j2, u2, d2) = Vector.sub (b, ib)
          in
            case Int.compare (i1, i2) of
              LESS => GREATER
            | GREATER => LESS
            | EQUAL =>
                (case Int.compare (j1, j2) of
                   LESS => GREATER
                 | GREATER => LESS
                 | EQUAL =>
                     (case Int.compare (u1, u2) of
                        LESS => LESS
                      | GREATER => GREATER
                      | EQUAL =>
                          (case Int.compare (d1, d2) of
                             LESS => LESS
                           | GREATER => GREATER
                           | EQUAL => loop (ia + 1, ib + 1))))
          end
    in
      loop (0, 0)
    end

  fun canonicalNauty {limits : GraphLimits.limits, nodeColors : int vector option}
                     (vw : GraphCsr.view) : nauty_result =
    let
      val () = GraphLimits.validate limits
      val maxStates = #maxIsoStates limits
      val g = extractCompact vw
      val n = #origNodeCount g
      val k = #k g
      val () =
        case nodeColors of
          SOME vc =>
            if Vector.length vc <> n then
              GraphError.fail (GraphError.InvalidArgument, "canonicalNauty nodeColors length mismatch")
            else ()
        | NONE => ()
    in
      if k = 0 then
        {
          canonicalOrder = Vector.fromList [],
          generators = [],
          groupSize = 1,
          orbits = Vector.tabulate (n, fn _ => ~1)
        }
      else if k = 1 then
        let val u0 = Vector.sub (#denseToOrig g, 0)
        in
          {
            canonicalOrder = Vector.fromList [u0],
            generators = [],
            groupSize = 1,
            orbits = Vector.tabulate (n, fn u => if u = u0 then u0 else ~1)
          }
        end
      else
        let
          (* Precompute per-vertex unique neighbor lists with multiplicities for fast equitable refinement *)
          fun compressNbrs (vec : (int * edge_id) vector) : (int * int) vector =
            let
              val len = Vector.length vec
              val dyn = DynArray.new (4, (0, 0))
              fun loop i =
                if i >= len then ()
                else
                  let
                    val v = #1 (Vector.sub (vec, i))
                    fun run j = if j < len andalso #1 (Vector.sub (vec, j)) = v then run (j + 1) else j
                    val jEnd = run (i + 1)
                  in
                    DynArray.push (dyn, (v, jEnd - i));
                    loop jEnd
                  end
              val () = loop 0
            in
              DynArray.toVector dyn
            end

          val outNbrs = Vector.tabulate (k, fn u => compressNbrs (Vector.sub (#dirOut g, u)))
          val inNbrs = Vector.tabulate (k, fn u => compressNbrs (Vector.sub (#dirIn g, u)))
          val undirNbrs = Vector.tabulate (k, fn u => compressNbrs (Vector.sub (#undirAdj g, u)))

          (* Partition representation: lab[0..k-1], ptn[0..k-1] where ptn[i] >= level means connected to i+1 *)
          val lab = Array.tabulate (k, fn i => i)
          val invLab = Array.tabulate (k, fn i => i)
          val ptn = Array.array (k, k + 2)
          val () = Array.update (ptn, k - 1, 0)

          (* Initial cell coloring from nodeColors + self-loop + degrees *)
          fun initSig u =
            let
              val origU = Vector.sub (#denseToOrig g, u)
              val c0 = case nodeColors of SOME vc => Vector.sub (vc, origU) | NONE => 0
              val sD = Vector.length (Vector.sub (#selfDir g, u))
              val sU = Vector.length (Vector.sub (#selfUndir g, u))
              val dO = Vector.sub (#dirOutDeg g, u)
              val dI = Vector.sub (#dirInDeg g, u)
              val dU = Vector.sub (#undirDeg g, u)
            in
              (c0, sD, sU, dO, dI, dU)
            end

          fun cmpInitSig (a, b) =
            let
              val (a0, a1, a2, a3, a4, a5) = initSig a
              val (b0, b1, b2, b3, b4, b5) = initSig b
            in
              case Int.compare (a0, b0) of
                EQUAL => (case Int.compare (a1, b1) of
                  EQUAL => (case Int.compare (a2, b2) of
                    EQUAL => (case Int.compare (a3, b3) of
                      EQUAL => (case Int.compare (a4, b4) of
                        EQUAL => Int.compare (a5, b5)
                      | o5 => o5)
                    | o4 => o4)
                  | o3 => o3)
                | o2 => o2)
              | o1 => o1
            end

          val () = ArraySort.sort cmpInitSig lab
          val () =
            let
              fun setBounds i =
                if i >= k then ()
                else
                  (Array.update (invLab, Array.sub (lab, i), i);
                   if i + 1 < k andalso cmpInitSig (Array.sub (lab, i), Array.sub (lab, i + 1)) <> EQUAL then
                     Array.update (ptn, i, 0)
                   else ();
                   setBounds (i + 1))
            in
              setBounds 0
            end

          (* Equitable partition refinement at `level` starting with active cells `initActiveStarts` *)
          val cntOut = Array.array (k, 0)
          val cntIn = Array.array (k, 0)
          val cntUnd = Array.array (k, 0)
          val touchedV = DynArray.new (32, 0)
          val touchedFlag = Array.array (k, false)
          val cellStartOf = Array.array (k, 0)
          val cellEndOf = Array.array (k, 0)
          val touchedCells = DynArray.new (16, 0)
          val cellAddedStamp = Array.array (k, ~1)
          val stampCtr = ref 0

          val activeQueue = ref (Queue.empty : int Queue.t)
          val inActiveQ = Array.array (k, false)

          fun buildCellBounds (level : int) : int =
            let
              fun loop (i, start, numCells) =
                if i >= k then numCells
                else if Array.sub (ptn, i) <= level then
                  let
                    fun mark j =
                      if j > i then ()
                      else
                        (Array.update (cellStartOf, j, start);
                         Array.update (cellEndOf, j, i);
                         mark (j + 1))
                  in
                    mark start;
                    loop (i + 1, i + 1, numCells + 1)
                  end
                else
                  loop (i + 1, start, numCells)
            in
              loop (0, 0, 0)
            end

          fun refine (level : int, initStarts : int list) : int * Word64.word =
            let
              val numCells = ref (buildCellBounds level)
              val trace = ref (hashInt (0wxa5a5a5a5a5a5a5a5, !numCells))
              val () = activeQueue := Queue.empty
              val () = Array.modify (fn _ => false) inActiveQ
              val () = List.app (fn s =>
                if not (Array.sub (inActiveQ, s)) then
                  (Array.update (inActiveQ, s, true); activeQueue := Queue.enqueue (!activeQueue, s))
                else ()) initStarts

              fun countTouch (u : int) =
                if not (Array.sub (touchedFlag, u)) then
                  (Array.update (touchedFlag, u, true); DynArray.push (touchedV, u))
                else ()

              fun cmpCount (u1, u2) =
                case Int.compare (Array.sub (cntOut, u1), Array.sub (cntOut, u2)) of
                  EQUAL =>
                    (case Int.compare (Array.sub (cntIn, u1), Array.sub (cntIn, u2)) of
                       EQUAL => Int.compare (Array.sub (cntUnd, u1), Array.sub (cntUnd, u2))
                     | o2 => o2)
                | o1 => o1

              fun sameCount (u1, u2) =
                Array.sub (cntOut, u1) = Array.sub (cntOut, u2)
                andalso Array.sub (cntIn, u1) = Array.sub (cntIn, u2)
                andalso Array.sub (cntUnd, u1) = Array.sub (cntUnd, u2)

              fun loop () =
                if !numCells >= k then ()
                else
                  case Queue.dequeue (!activeQueue) of
                    NONE => ()
                  | SOME (wStart, qRest) =>
                      let
                        val () = activeQueue := qRest
                        val () = Array.update (inActiveQ, wStart, false)
                        val wEnd = Array.sub (cellEndOf, wStart)
                        val () = DynArray.clear touchedV
                        val () = DynArray.clear touchedCells
                        val () = stampCtr := !stampCtr + 1
                        val sid = !stampCtr

                        fun scanW i =
                          if i > wEnd then ()
                          else
                            let
                              val w = Array.sub (lab, i)
                              (* Edges from w -> u (counted as in-edge of u from W) *)
                              val () = Vector.app (fn (u, mult) =>
                                (countTouch u; Array.update (cntIn, u, Array.sub (cntIn, u) + mult)))
                                (Vector.sub (outNbrs, w))
                              (* Edges from u -> w (counted as out-edge of u to W) *)
                              val () = Vector.app (fn (u, mult) =>
                                (countTouch u; Array.update (cntOut, u, Array.sub (cntOut, u) + mult)))
                                (Vector.sub (inNbrs, w))
                              (* Undirected edges w -- u *)
                              val () = Vector.app (fn (u, mult) =>
                                (countTouch u; Array.update (cntUnd, u, Array.sub (cntUnd, u) + mult)))
                                (Vector.sub (undirNbrs, w))
                            in
                              scanW (i + 1)
                            end
                        val () = scanW wStart

                        (* Collect touched non-singleton cells *)
                        val tvLen = DynArray.length touchedV
                        fun collectCells i =
                          if i >= tvLen then ()
                          else
                            let
                              val u = DynArray.sub (touchedV, i)
                              val pos = Array.sub (invLab, u)
                              val cStart = Array.sub (cellStartOf, pos)
                              val cEnd = Array.sub (cellEndOf, pos)
                            in
                              if cEnd > cStart andalso Array.sub (cellAddedStamp, cStart) <> sid then
                                (Array.update (cellAddedStamp, cStart, sid);
                                 DynArray.push (touchedCells, cStart))
                              else ();
                              collectCells (i + 1)
                            end
                        val () = collectCells 0

                        (* Process touched cells in deterministic cellStart order *)
                        val tcLen = DynArray.length touchedCells
                        val tcArr = Array.tabulate (tcLen, fn i => DynArray.sub (touchedCells, i))
                        val () = ArraySort.sort Int.compare tcArr

                        fun processCell ci =
                          if ci >= tcLen then ()
                          else
                            let
                              val cStart = Array.sub (tcArr, ci)
                              val cEnd = Array.sub (cellEndOf, cStart)
                              val cLen = cEnd - cStart + 1
                              (* Sort slice lab[cStart..cEnd] by (cntOut, cntIn, cntUnd) *)
                              val slice = Array.tabulate (cLen, fn i => Array.sub (lab, cStart + i))
                              val () = ArraySort.sort cmpCount slice
                              fun writeBack i =
                                if i >= cLen then ()
                                else
                                  let val u = Array.sub (slice, i)
                                  in
                                    Array.update (lab, cStart + i, u);
                                    Array.update (invLab, u, cStart + i);
                                    writeBack (i + 1)
                                  end
                              val () = writeBack 0

                              (* Detect subcell boundaries *)
                              val subCells = ref []
                              fun findSubs (i, subStart) =
                                if i >= cLen then
                                  subCells := List.rev ((cStart + subStart, cStart + cLen - 1) :: !subCells)
                                else if sameCount (Array.sub (slice, i - 1), Array.sub (slice, i)) then
                                  findSubs (i + 1, subStart)
                                else
                                  (subCells := (cStart + subStart, cStart + i - 1) :: !subCells;
                                   findSubs (i + 1, i))
                              val () =
                                if cLen > 1 then findSubs (1, 0)
                                else subCells := [(cStart, cEnd)]

                              val subs = !subCells
                            in
                              if length subs > 1 then
                                let
                                  val cWasActive = Array.sub (inActiveQ, cStart)
                                  val () = Array.update (inActiveQ, cStart, false)
                                  (* Find largest subcell to skip under Hopcroft rule unless cWasActive *)
                                  val (maxStart, _) =
                                    List.foldl (fn ((s, e), (bs, bl)) =>
                                      let val l = e - s + 1
                                      in if l > bl then (s, l) else (bs, bl) end) (~1, ~1) subs
                                  val () = numCells := !numCells + (length subs - 1)
                                  val () = trace := hashInt (hashInt (!trace, cStart), cLen)
                                in
                                  List.app (fn (s, e) =>
                                    let
                                      val uRep = Array.sub (lab, s)
                                      val subLen = e - s + 1
                                    in
                                      trace := hashInt (hashInt (hashInt (hashInt (!trace, subLen),
                                        Array.sub (cntOut, uRep)), Array.sub (cntIn, uRep)), Array.sub (cntUnd, uRep));
                                      if e < cEnd then Array.update (ptn, e, level) else ();
                                      let
                                        fun updBounds j =
                                          if j > e then ()
                                          else (Array.update (cellStartOf, j, s);
                                                Array.update (cellEndOf, j, e);
                                                updBounds (j + 1))
                                      in updBounds s end;
                                      if cWasActive then
                                        if s = cStart then
                                          Array.update (inActiveQ, s, true)
                                        else
                                          (Array.update (inActiveQ, s, true);
                                           activeQueue := Queue.enqueue (!activeQueue, s))
                                      else if s <> maxStart then
                                        (Array.update (inActiveQ, s, true);
                                         activeQueue := Queue.enqueue (!activeQueue, s))
                                      else ()
                                    end) subs
                                end
                              else ();
                              processCell (ci + 1)
                            end
                        val () = processCell 0

                        (* Clear touched counters *)
                        fun clearTouched i =
                          if i >= tvLen then ()
                          else
                            let val u = DynArray.sub (touchedV, i)
                            in
                              Array.update (cntOut, u, 0);
                              Array.update (cntIn, u, 0);
                              Array.update (cntUnd, u, 0);
                              Array.update (touchedFlag, u, false);
                              clearTouched (i + 1)
                            end
                        val () = clearTouched 0
                      in
                        loop ()
                      end
              val () = loop ()
            in
              (!numCells, mix64 (!trace))
            end

          (* Initial equitable refinement at level 0 *)
          val initCells =
            let
              fun collect (i, start, acc) =
                if i >= k then List.rev acc
                else if Array.sub (ptn, i) <= 0 then collect (i + 1, i + 1, start :: acc)
                else collect (i + 1, start, acc)
            in
              collect (0, 0, [])
            end
          val (initNumCells, _) = refine (0, initCells)
        in
          if initNumCells = k then
            {
              canonicalOrder = Vector.tabulate (k, fn i => Vector.sub (#denseToOrig g, Array.sub (lab, i))),
              generators = [],
              groupSize = 1,
              orbits = Vector.tabulate (n, fn u => if Vector.sub (#origToDense g, u) >= 0 then u else ~1)
            }
          else
            let
              fun pickTargetCell (level : int) : int * int * int vector =
                let
                  fun scan (i, start, bestS, bestE, bestLen) =
                    if i >= k then (bestS, bestE)
                    else if Array.sub (ptn, i) <= level then
                      let val len = i - start + 1
                      in
                        if len > 1 andalso (bestS < 0 orelse len < bestLen) then
                          scan (i + 1, i + 1, start, i, len)
                        else
                          scan (i + 1, i + 1, bestS, bestE, bestLen)
                      end
                    else
                      scan (i + 1, start, bestS, bestE, bestLen)
                  val (s, e) = scan (0, 0, ~1, ~1, k + 1)
                  val elems = Vector.tabulate (e - s + 1, fn j => Array.sub (lab, s + j))
                in
                  (s, e, elems)
                end

              fun makeCanonAdj (curLab : int vector) : canon_edge vector =
                let
                  val inv = Array.array (k, 0)
                  val () = Vector.appi (fn (pos, u) => Array.update (inv, u, pos)) curLab
                  val es = #edges g
                  val m = Vector.length es
                  val pairs = Array.tabulate (m, fn idx =>
                    let
                      val {u, v, directed, ...} = Vector.sub (es, idx)
                      val pu = Array.sub (inv, u)
                      val pv = Array.sub (inv, v)
                    in
                      if directed then (pu, pv, 1)
                      else if pu <= pv then (pu, pv, 0)
                      else (pv, pu, 0)
                    end)
                  val () = ArraySort.sort (fn ((a1, b1, d1), (a2, b2, d2)) =>
                    case Int.compare (a1, a2) of
                      EQUAL => (case Int.compare (b1, b2) of EQUAL => Int.compare (d1, d2) | o2 => o2)
                    | o1 => o1) pairs
                  val out = DynArray.new (Int.max (4, m), CanonEdge (0, 0, 0, 0))
                  fun group idx =
                    if idx >= m then ()
                    else
                      let
                        val (pi, pj, _) = Array.sub (pairs, idx)
                        fun scan (j, uc, dc) =
                          if j >= m then (j, uc, dc)
                          else
                            let val (qi, qj, qd) = Array.sub (pairs, j)
                            in
                              if qi = pi andalso qj = pj then
                                if qd = 0 then scan (j + 1, uc + 1, dc)
                                else scan (j + 1, uc, dc + 1)
                              else (j, uc, dc)
                            end
                        val (nextIdx, uc, dc) = scan (idx, 0, 0)
                      in
                        DynArray.push (out, CanonEdge (pi, pj, uc, dc));
                        group nextIdx
                      end
                  val () = group 0
                in
                  DynArray.toVector out
                end

              (* Extract automorphism perm[a] = b mapping baseLab -> curLab *)
              fun extractAut (baseLab : int vector, curLab : int vector) : int vector =
                let
                  val perm = Array.array (k, 0)
                  fun fill i =
                    if i >= k then ()
                    else
                      (Array.update (perm, Vector.sub (baseLab, i), Vector.sub (curLab, i));
                       fill (i + 1))
                  val () = fill 0
                in
                  Array.vector perm
                end

              val origAdj = makeCanonAdj (permIdentity k)
              fun verifyAut (perm : int vector) : bool =
                let
                  val colorsOk =
                    case nodeColors of
                      NONE => true
                    | SOME vc =>
                        let
                          val d2o = #denseToOrig g
                          fun chk i =
                            if i >= k then true
                            else
                              let
                                val oi = Vector.sub (d2o, i)
                                val opi = Vector.sub (d2o, Vector.sub (perm, i))
                              in
                                Vector.sub (vc, oi) = Vector.sub (vc, opi) andalso chk (i + 1)
                              end
                        in chk 0 end
                in
                  colorsOk andalso cmpCanonAdj (origAdj, makeCanonAdj (permInverse perm)) = EQUAL
                end

              val bs = newBsgs k
              val firstLabOpt : int vector option ref = ref NONE
              val firstAdjOpt : canon_edge vector option ref = ref NONE
              val firstTraces : Word64.word vector ref = ref (Vector.fromList [])
              val bestLabOpt : int vector option ref = ref NONE
              val bestAdjOpt : canon_edge vector option ref = ref NONE
              val bestTraces : Word64.word vector ref = ref (Vector.fromList [])

              (* Local Union-Find per depth for stabilizer orbit pruning *)
              val frameOrbits : int array vector = Vector.tabulate (k + 1, fn _ => Array.tabulate (k, fn i => i))
              fun ufFind (arr : int array, x : int) : int =
                let val p = Array.sub (arr, x)
                in if p = x then x else let val r = ufFind (arr, p) in Array.update (arr, x, r); r end end
              fun ufUnion (arr : int array, a : int, b : int) =
                let val ra = ufFind (arr, a) val rb = ufFind (arr, b)
                in if ra <> rb then (if ra < rb then Array.update (arr, rb, ra) else Array.update (arr, ra, rb)) else () end
              fun resetFrameOrbit (depth : int) =
                let val arr = Vector.sub (frameOrbits, depth)
                in Array.modifyi (fn (i, _) => i) arr end
              fun mergePermIntoFrames (prefix : int list, perm : int vector) =
                let
                  (* Find longest prefix fixed by perm *)
                  fun prefixFixLen ([], d) = d
                    | prefixFixLen (v :: vs, d) =
                        if Vector.sub (perm, v) = v then prefixFixLen (vs, d + 1)
                        else d
                  val maxD = prefixFixLen (List.rev prefix, 0)
                  fun upd d =
                    if d > maxD then ()
                    else
                      let val arr = Vector.sub (frameOrbits, d)
                      in
                        let fun loop i = if i >= k then () else (ufUnion (arr, i, Vector.sub (perm, i)); loop (i + 1))
                        in loop 0 end;
                        upd (d + 1)
                      end
                in
                  upd 0
                end

              (* Individualize vertex v inside cell [cStart..cEnd] at `level` (depth + 1) *)
              fun individualizeAndRefine (level : int, cStart : int, cEnd : int, v : int) : int * Word64.word =
                let
                  val posV = Array.sub (invLab, v)
                  val front = Array.sub (lab, cStart)
                  val () = Array.update (lab, cStart, v)
                  val () = Array.update (lab, posV, front)
                  val () = Array.update (invLab, v, cStart)
                  val () = Array.update (invLab, front, posV)
                  val () = Array.update (ptn, cStart, level)
                in
                  refine (level, [cStart])
                end

              fun restorePtn (level : int) =
                let
                  fun loop i =
                    if i >= k - 1 then ()
                    else
                      (if Array.sub (ptn, i) = level then Array.update (ptn, i, k + 2) else ();
                       loop (i + 1))
                in
                  loop 0
                end

              datatype nauty_frame =
                  NautyFrame of {
                    depth : int,
                    cStart : int,
                    cEnd : int,
                    elems : int vector,
                    idx : int,
                    prefix : int list,
                    traces : Word64.word list,
                    subFirstMatch : int vector option ref,
                    subBestMatch : int vector option ref
                  }

              fun cmpPrefixWith (revPrefix : Word64.word list, target : Word64.word vector) : order =
                let
                  val tLen = Vector.length target
                  fun loop ([], _) = EQUAL
                    | loop (x :: xs, i) =
                        if i >= tLen then GREATER
                        else
                          case Word64.compare (x, Vector.sub (target, i)) of
                            EQUAL => loop (xs, i + 1)
                          | ord => ord
                in
                  loop (revPrefix, 0)
                end

              val (s0, e0, el0) = pickTargetCell 0
              val () = resetFrameOrbit 0
              val initStack = [NautyFrame {
                depth = 0,
                cStart = s0,
                cEnd = e0,
                elems = el0,
                idx = 0,
                prefix = [],
                traces = [],
                subFirstMatch = ref NONE,
                subBestMatch = ref NONE
              }]

              val states = ref 0

              fun search [] = ()
                | search (NautyFrame {depth, cStart, cEnd, elems, idx, prefix, traces, subFirstMatch, subBestMatch} :: rest) =
                    if idx >= Vector.length elems then
                      (* Backtrack: restore ptn from `depth` (if depth > 0) *)
                      (if depth > 0 then restorePtn depth else ();
                       search rest)
                    else
                      let
                        val v = Vector.sub (elems, idx)
                        val orbArr = Vector.sub (frameOrbits, depth)
                        (* Check if v's orbit rep already appeared at an earlier index in `elems` *)
                        val vRep = ufFind (orbArr, v)
                        fun alreadyTried i =
                          if i >= idx then false
                          else if ufFind (orbArr, Vector.sub (elems, i)) = vRep then true
                          else alreadyTried (i + 1)
                        val parentNext = NautyFrame {
                          depth = depth, cStart = cStart, cEnd = cEnd,
                          elems = elems, idx = idx + 1, prefix = prefix, traces = traces,
                          subFirstMatch = subFirstMatch, subBestMatch = subBestMatch
                        }
                      in
                        if alreadyTried 0 then
                          search (parentNext :: rest)
                        else
                          let
                            val () = states := !states + 1
                            val () =
                              if !states > maxStates then
                                GraphError.fail (GraphError.LimitExceeded,
                                  "canonicalNauty exceeded maxIsoStates " ^ Int.toString maxStates)
                              else ()
                            val level = depth + 1
                            val (numCells, tr) = individualizeAndRefine (level, cStart, cEnd, v)
                            val newPrefix = v :: prefix
                            val newTraces = tr :: traces
                            val revPrefixTraces = List.rev newTraces

                            val cmpFirst =
                              case !firstLabOpt of
                                NONE => GREATER
                              | SOME _ => cmpPrefixWith (revPrefixTraces, !firstTraces)

                            val cmpBest =
                              case !bestLabOpt of
                                NONE => GREATER
                              | SOME _ => cmpPrefixWith (revPrefixTraces, !bestTraces)

                            val keepBranch =
                              case !bestLabOpt of
                                NONE => true
                              | SOME _ => (cmpFirst = EQUAL) orelse (cmpBest <> LESS)
                          in
                            if not keepBranch then
                              (restorePtn level; search (parentNext :: rest))
                            else if numCells = k then
                              (* Reached a discrete leaf! *)
                              let
                                val curLab = Array.vector lab
                                val curAdj = makeCanonAdj curLab
                                val revTraces = Vector.fromList revPrefixTraces
                                val () =
                                  case !firstLabOpt of
                                    NONE =>
                                      (firstLabOpt := SOME curLab;
                                       firstAdjOpt := SOME curAdj;
                                       firstTraces := revTraces;
                                       bestLabOpt := SOME curLab;
                                       bestAdjOpt := SOME curAdj;
                                       bestTraces := revTraces;
                                       List.app (fn NautyFrame fr =>
                                         (#subFirstMatch fr := SOME curLab;
                                          #subBestMatch fr := SOME curLab)) (parentNext :: rest))
                                  | SOME fLab =>
                                      let
                                        fun addAut perm =
                                          (ignore (bsgsSiftAndAdd (bs, perm));
                                           mergePermIntoFrames (newPrefix, perm))
                                        (* Check match with firstLeaf *)
                                        val matchedFirst =
                                          if cmpFirst = EQUAL andalso cmpCanonAdj (curAdj, valOf (!firstAdjOpt)) = EQUAL then
                                            let val aut = extractAut (fLab, curLab)
                                            in
                                              if not (permIsIdentity aut) then addAut aut else ();
                                              true
                                            end
                                          else false
                                        val bLab = valOf (!bestLabOpt)
                                        val bAdj = valOf (!bestAdjOpt)
                                        (* Compare (revTraces, curAdj) vs (bestTraces, bAdj) *)
                                        fun cmpTraceVec (a, b) =
                                          let
                                            val la = Vector.length a
                                            val lb = Vector.length b
                                            fun l i =
                                              if i >= la andalso i >= lb then EQUAL
                                              else if i >= la then LESS
                                              else if i >= lb then GREATER
                                              else case Word64.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                                                     EQUAL => l (i + 1)
                                                   | ord => ord
                                          in l 0 end
                                        val cmpB =
                                          case cmpTraceVec (revTraces, !bestTraces) of
                                            EQUAL => cmpCanonAdj (curAdj, bAdj)
                                          | ord => ord
                                      in
                                        case cmpB of
                                          EQUAL =>
                                            let val aut = extractAut (bLab, curLab)
                                            in if not (permIsIdentity aut) then addAut aut else () end
                                        | GREATER =>
                                            (bestLabOpt := SOME curLab;
                                             bestAdjOpt := SOME curAdj;
                                             bestTraces := revTraces;
                                             List.app (fn NautyFrame fr => #subBestMatch fr := NONE) (parentNext :: rest))
                                        | LESS => ();
                                        if matchedFirst then
                                          List.app (fn NautyFrame fr =>
                                            case !(#subFirstMatch fr) of
                                              NONE => #subFirstMatch fr := SOME curLab
                                            | SOME prevL =>
                                                let val aut2 = extractAut (prevL, curLab)
                                                in
                                                  if not (permIsIdentity aut2) andalso verifyAut aut2 then
                                                    (ignore (bsgsSiftAndAdd (bs, aut2));
                                                     mergePermIntoFrames (#prefix fr, aut2))
                                                  else ()
                                                end) (parentNext :: rest)
                                        else ();
                                        if cmpB = EQUAL orelse cmpB = GREATER then
                                          List.app (fn NautyFrame fr =>
                                            case !(#subBestMatch fr) of
                                              NONE => #subBestMatch fr := SOME curLab
                                            | SOME prevL =>
                                                let val aut2 = extractAut (prevL, curLab)
                                                in
                                                  if not (permIsIdentity aut2) andalso verifyAut aut2 then
                                                    (ignore (bsgsSiftAndAdd (bs, aut2));
                                                     mergePermIntoFrames (#prefix fr, aut2))
                                                  else ()
                                                end) (parentNext :: rest)
                                        else ()
                                      end
                              in
                                restorePtn level;
                                search (parentNext :: rest)
                              end
                            else
                              let
                                val (cs, ce, childElems) = pickTargetCell level
                                val () = resetFrameOrbit level
                                (* Apply all currently known strong generators fixing newPrefix *)
                                val revPref = List.rev newPrefix
                                val sgLen = DynArray.length (#strongGens bs)
                                fun seedOrbits si =
                                  if si >= sgLen then ()
                                  else
                                    let
                                      val sg = DynArray.sub (#strongGens bs, si)
                                      val fixes = List.all (fn pv => Vector.sub (sg, pv) = pv) revPref
                                    in
                                      if fixes then
                                        let val arr = Vector.sub (frameOrbits, level)
                                        in
                                          let fun lp i = if i >= k then () else (ufUnion (arr, i, Vector.sub (sg, i)); lp (i + 1))
                                          in lp 0 end
                                        end
                                      else ();
                                      seedOrbits (si + 1)
                                    end
                                val () = seedOrbits 0
                                val childFrame = NautyFrame {
                                  depth = level,
                                  cStart = cs,
                                  cEnd = ce,
                                  elems = childElems,
                                  idx = 0,
                                  prefix = newPrefix,
                                  traces = newTraces,
                                  subFirstMatch = ref NONE,
                                  subBestMatch = ref NONE
                                }
                              in
                                search (childFrame :: parentNext :: rest)
                              end
                          end
                      end
              val () = search initStack

              val bestLab = valOf (!bestLabOpt)
              val canonOrder = Vector.tabulate (k, fn i => Vector.sub (#denseToOrig g, Vector.sub (bestLab, i)))
              val sgList =
                List.tabulate (DynArray.length (#strongGens bs), fn i => DynArray.sub (#strongGens bs, i))
              val denseOrbs = computeGlobalOrbits (k, sgList)
              val fullOrbits = Vector.tabulate (n, fn u =>
                let val du = Vector.sub (#origToDense g, u)
                in if du < 0 then ~1 else Vector.sub (#denseToOrig g, Vector.sub (denseOrbs, du)) end)
              val fullGens = List.map (fn p =>
                Vector.tabulate (n, fn u =>
                  let val du = Vector.sub (#origToDense g, u)
                  in if du < 0 then u else Vector.sub (#denseToOrig g, Vector.sub (p, du)) end)) sgList
            in
              {
                canonicalOrder = canonOrder,
                generators = fullGens,
                groupSize = bsgsOrder bs,
                orbits = fullOrbits
              }
            end
        end
    end

  fun canonicalForm (vw : GraphCsr.view, order : node_id vector) : GraphCsr.t =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val k = Vector.length order
      val origToNew = Array.array (n, ~1)
      val activeCount =
        let
          fun count (u, acc) =
            if u >= n then acc
            else if GraphCsr.viewHasNode (vw, u) then count (u + 1, acc + 1)
            else count (u + 1, acc)
        in count (0, 0) end
      val () =
        if k <> activeCount then
          GraphError.fail (GraphError.InvalidArgument, "canonicalForm order length does not match active nodes")
        else ()
      val () = Vector.appi (fn (pos, u) =>
        if u < 0 orelse u >= n orelse not (GraphCsr.viewHasNode (vw, u)) then
          GraphError.fail (GraphError.InvalidArgument, "canonicalForm order contains invalid or filtered node")
        else if Array.sub (origToNew, u) >= 0 then
          GraphError.fail (GraphError.InvalidArgument, "canonicalForm order contains duplicate node")
        else
          Array.update (origToNew, u, pos)) order

      val edgesDyn = DynArray.new (Int.max (8, m), {src = 0, dst = 0, weight = 1.0, directed = false})
      fun collectEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val nu = Array.sub (origToNew, u)
               val nv = Array.sub (origToNew, v)
               val d = GraphCsr.viewEdgeDirected (vw, e)
               val w = GraphCsr.viewEdgeWeight (vw, e)
               val (s, t) = if d orelse nu <= nv then (nu, nv) else (nv, nu)
             in
               DynArray.push (edgesDyn, {src = s, dst = t, weight = w, directed = d})
             end
           else ();
           collectEdges (e + 1))
      val () = collectEdges 0

      val edgeArr = Array.tabulate (DynArray.length edgesDyn, fn i => DynArray.sub (edgesDyn, i))
      val () = ArraySort.sort (fn (a, b) =>
        case Int.compare (#src a, #src b) of
          EQUAL =>
            (case Int.compare (#dst a, #dst b) of
               EQUAL =>
                 (case (#directed a, #directed b) of
                    (false, true) => LESS
                  | (true, false) => GREATER
                  | _ => Real.compare (#weight a, #weight b))
             | o2 => o2)
        | o1 => o1) edgeArr
      val sortedList = Array.foldr (op ::) [] edgeArr
    in
      GraphCsr.fromEdges {
        direction = GraphCsr.viewDirection vw,
        nodeCount = k,
        edges = sortedList
      }
    end
end
