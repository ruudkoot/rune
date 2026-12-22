(* Standalone Rune-only example: Network analytics on synthetic planted-community
   and scale-free graphs using lib/graph:
     - GraphGen (SBM with ground truth, Barabasi-Albert, Petersen, Cube)
     - GraphCommunity (Leiden community detection, modularity, NMI, ARI, k-core, triangles)
     - GraphCentrality (PageRank, adaptive Kadabra betweenness, degree)
     - GraphPath (BFS SSSP, weighted Dijkstra, iFub exact diameter)
     - GraphIso (McKay nauty canonical labeling & Schreier-Sims automorphism group) *)
structure GraphNetworkAnalyticsExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("network_analytics failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun vectorSumReal (v : real vector) : real =
    Vector.foldl (fn (x, acc) => x + acc) 0.0 v

  fun argMaxReal (v : real vector) : int * real =
    let
      val n = Vector.length v
      fun loop (i, bestIdx, bestVal) =
        if i >= n then (bestIdx, bestVal)
        else
          let val x = Vector.sub (v, i)
          in
            if x > bestVal then loop (i + 1, i, x)
            else loop (i + 1, bestIdx, bestVal)
          end
    in
      if n = 0 then (~1, 0.0)
      else loop (1, 0, Vector.sub (v, 0))
    end

  fun csrEqual (a : GraphCsr.t, b : GraphCsr.t) : bool =
    GraphCsr.nodeCount a = GraphCsr.nodeCount b
    andalso GraphCsr.edgeCount a = GraphCsr.edgeCount b
    andalso GraphCsr.outPtr a = GraphCsr.outPtr b
    andalso GraphCsr.outDst a = GraphCsr.outDst b

  fun main () : unit =
    let
      val rng0 = Random.fromSeed 0w20261220

      (* 1. Planted 3-community Stochastic Block Model + Leiden verification *)
      val probs = Vector.fromList [
        Vector.fromList [0.55, 0.03, 0.02],
        Vector.fromList [0.03, 0.55, 0.03],
        Vector.fromList [0.02, 0.03, 0.55]
      ]
      val ({graph = sbmG, communities = truth}, rng1) =
        GraphGen.sbmWithTruth {
          direction = GraphCsr.Undirected,
          sizes = [20, 20, 20],
          probs = probs
        } rng0
      val sbmVw = GraphCsr.fullView sbmG
      val leidenRes = GraphCommunity.leiden GraphCommunity.defaultLeiden sbmVw
      val nmiScore = GraphCommunity.nmi (truth, #communityOf leidenRes)
      val ariScore = GraphCommunity.ari (truth, #communityOf leidenRes)
      val () = need (#count leidenRes = 3, "expected 3 Leiden communities on SBM")
      val () = need (#modularity leidenRes > 0.35, "Leiden modularity too low on SBM")
      val () = need (nmiScore > 0.85 andalso ariScore > 0.85,
                     "Leiden recovery against SBM ground truth too low")

      (* 2. Scale-free Barabasi-Albert network analytics *)
      val (baG, _) =
        GraphGen.barabasiAlbert {
          direction = GraphCsr.Undirected,
          n = 120,
          m = 3
        } rng1
      val baVw = GraphCsr.fullView baG
      val prRes = GraphCentrality.pageRank GraphCentrality.defaultPagerank baVw
      val () = need (#converged prRes, "PageRank did not converge")
      val prSum = vectorSumReal (#scores prRes)
      val () = need (Real.abs (prSum - 1.0) < 1.0e~6, "PageRank scores do not sum to 1")
      val (topPrNode, topPrScore) = argMaxReal (#scores prRes)

      val kadOpts : GraphCentrality.kadabra_options = {
        epsilon = 0.05,
        delta = 0.05,
        seed = 0w42,
        normalized = true,
        weighted = false,
        maxSamples = SOME 300
      }
      val kadRes = GraphCentrality.betweennessKadabra kadOpts baVw
      val (topBetNode, topBetScore) = argMaxReal (#scores kadRes)
      val meanBet = vectorSumReal (#scores kadRes) / Real.fromInt (GraphCsr.nodeCount baG)
      val () = need (topBetNode >= 0 andalso topBetScore > meanBet,
                     "Kadabra betweenness failed to distinguish central hub")

      val coreRes = GraphCommunity.kCore baVw
      val () = need (#maxCore coreRes >= 3, "BA(m=3) expected max k-core >= 3")
      val triRes = GraphCommunity.triangles baVw
      val ccRes = GraphCommunity.clusteringCoeff baVw
      val () = need (#total triRes > 0 andalso #transitivity ccRes > 0.0,
                     "expected positive triangles and transitivity on BA graph")

      (* 3. Shortest paths and exact iFub diameter *)
      val diamRes = GraphPath.ifubDiameter baVw
      val () = need (Real.isFinite (#diameter diamRes) andalso #diameter diamRes >= 2.0,
                     "unexpected BA graph diameter")
      val (antA, antB) =
        case #pair diamRes of
          SOME p => p
        | NONE => raise Fail "expected antipodal pair from ifubDiameter"
      val sssp = GraphPath.bfsSssp (baVw, antA)
      val diamPath =
        case GraphPath.extractPath (sssp, antB) of
          SOME p => p
        | NONE => raise Fail "antipodal vertex unreachable in BFS"
      val () = need (Real.abs (#cost diamPath - #diameter diamRes) < 1.0e~9,
                     "BFS path length did not match iFub diameter")

      (* Weighted shortest path on a deterministic directed network *)
      val wG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = true},
          {src = 0, dst = 2, weight = 5.0, directed = true},
          {src = 1, dst = 2, weight = 1.5, directed = true},
          {src = 1, dst = 3, weight = 6.0, directed = true},
          {src = 2, dst = 3, weight = 1.0, directed = true},
          {src = 3, dst = 4, weight = 2.0, directed = true}
        ]
      }
      val wPath =
        case GraphPath.dijkstraPath (GraphCsr.fullView wG, 0, 4) of
          SOME p => p
        | NONE => raise Fail "expected weighted Dijkstra path"
      val () = need (#nodes wPath = [0, 1, 2, 3, 4] andalso Real.abs (#cost wPath - 6.5) < 1.0e~9,
                     "Dijkstra path or cost mismatch")

      (* 4. McKay nauty canonical labeling and Schreier-Sims automorphism groups *)
      val petG = GraphGen.petersen GraphCsr.Undirected
      val petVw = GraphCsr.fullView petG
      val petNauty = GraphIso.canonicalNauty {
        limits = GraphLimits.defaultLimits,
        nodeColors = NONE
      } petVw
      val () = need (#groupSize petNauty = IntInf.fromInt 120,
                     "Petersen automorphism group order should be 120")
      val petCanon = GraphIso.canonicalForm (petVw, #canonicalOrder petNauty)

      (* Relabel Petersen vertices with a fixed permutation and verify identical canonicalForm *)
      val perm = Vector.fromList [7, 2, 9, 0, 4, 8, 1, 5, 3, 6]
      val permEdges =
        List.tabulate (GraphCsr.edgeCount petG, fn e =>
          let val (u, v) = GraphCsr.edgeEndpoints (petG, e)
          in (Vector.sub (perm, u), Vector.sub (perm, v)) end)
      val petPermG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 10,
        edges = permEdges
      }
      val petPermVw = GraphCsr.fullView petPermG
      val petPermNauty = GraphIso.canonicalNauty {
        limits = GraphLimits.defaultLimits,
        nodeColors = NONE
      } petPermVw
      val petPermCanon = GraphIso.canonicalForm (petPermVw, #canonicalOrder petPermNauty)
      val () = need (csrEqual (petCanon, petPermCanon),
                     "nauty canonicalForm differed on permuted Petersen graph")

      val cubeG = GraphGen.platonic (GraphCsr.Undirected, GraphGen.Cube)
      val cubeNauty = GraphIso.canonicalNauty {
        limits = GraphLimits.defaultLimits,
        nodeColors = NONE
      } (GraphCsr.fullView cubeG)
      val () = need (#groupSize cubeNauty = IntInf.fromInt 48,
                     "Cube Q3 automorphism group order should be 48")
    in
      print "Network Analytics Example (lib/graph)\n";
      print ("  SBM(60): edges=" ^ Int.toString (GraphCsr.edgeCount sbmG) ^
             " leidenCommunities=" ^ Int.toString (#count leidenRes) ^
             " Q=" ^ fmt3 (#modularity leidenRes) ^
             " NMI=" ^ fmt3 nmiScore ^
             " ARI=" ^ fmt3 ariScore ^ "\n");
      print ("  BA(120,m=3): edges=" ^ Int.toString (GraphCsr.edgeCount baG) ^
             " maxCore=" ^ Int.toString (#maxCore coreRes) ^
             " triangles=" ^ Int.toString (#total triRes) ^
             " topPR=v" ^ Int.toString topPrNode ^ "(" ^ fmt3 topPrScore ^ ")" ^
             " topKadabra=v" ^ Int.toString topBetNode ^ "(" ^ fmt3 topBetScore ^ ")\n");
      print ("  Paths: BA diameter=" ^ fmt3 (#diameter diamRes) ^
             " (" ^ Int.toString antA ^ "->" ^ Int.toString antB ^ ")" ^
             " dijkstraCost=" ^ fmt3 (#cost wPath) ^ "\n");
      print ("  nauty: |Aut(Petersen)|=" ^ IntInf.toString (#groupSize petNauty) ^
             " generators=" ^ Int.toString (List.length (#generators petNauty)) ^
             " canonicalMatch=" ^ Bool.toString (csrEqual (petCanon, petPermCanon)) ^
             " |Aut(Cube)|=" ^ IntInf.toString (#groupSize cubeNauty) ^ "\n")
    end
end

val () = GraphNetworkAnalyticsExample.main ()
