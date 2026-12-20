(* Standalone Rune-only example: Combinatorial optimization, planarity, and
   exact NP-hard solvers using lib/graph:
     - GraphFlow (Network Simplex min-cost flow + SSP cross-check & complementary slackness)
     - GraphMatch (Edmonds' Blossom max-weight matching & dual odd-set blossoms)
     - GraphPlanar & GraphEmbed (Boyer-Myrvold O(V) planarity, K5/K3,3 Kuratowski witness, planarization)
     - GraphExact (budget-guarded exact TSP, chromatic coloring, max clique, min feedback arc set) *)
structure GraphFlowsPlanarityExactExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("flows_planarity_and_exact failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun main () : unit =
    let
      (* 1. Network Simplex min-cost transshipment flow *)
      val mcfG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [
          (0, 1), (0, 2), (1, 2), (1, 3), (2, 3), (2, 4), (3, 4), (1, 4)
        ]
      }
      val mcfSpec : GraphFlow.mcf_spec = {
        graph = GraphCsr.fullView mcfG,
        supply = Vector.fromList [10.0, 2.0, 0.0, ~4.0, ~8.0],
        lower = SOME (Vector.fromList [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
        capacity = Vector.fromList [8.0, 7.0, 4.0, 6.0, 5.0, 4.0, 9.0, 5.0],
        cost = Vector.fromList [2.0, 4.0, 1.0, 3.0, 1.0, 5.0, 2.0, 6.0]
      }
      val simplexRes = GraphFlow.networkSimplex mcfSpec
      val sspRes = GraphFlow.minCostFlowSsp mcfSpec
      val () = need (#status simplexRes = GraphFlow.McfOptimal,
                     "Network Simplex did not reach optimal status")
      val () = need (#status sspRes = GraphFlow.McfOptimal,
                     "SSP did not reach optimal status")
      val () = need (approx (1.0e~9, #totalCost simplexRes, #totalCost sspRes),
                     "Network Simplex and SSP optimal costs disagree")

      (* Check flow bounds and complementary slackness on Network Simplex result *)
      val loVec = case #lower mcfSpec of SOME v => v | NONE => Vector.tabulate (8, fn _ => 0.0)
      val () =
        List.app (fn e =>
          let
            val (u, v) = GraphCsr.edgeEndpoints (mcfG, e)
            val f = Vector.sub (#edgeFlows simplexRes, e)
            val lo = Vector.sub (loVec, e)
            val cap = Vector.sub (#capacity mcfSpec, e)
            val c = Vector.sub (#cost mcfSpec, e)
            val piU = Vector.sub (#potentials simplexRes, u)
            val piV = Vector.sub (#potentials simplexRes, v)
            val rc = c + piU - piV
          in
            need (f >= lo - 1.0e~9 andalso f <= cap + 1.0e~9, "flow out of bounds");
            if f > lo + 1.0e~7 then
              need (rc <= 1.0e~7, "positive slack violated complementary slackness")
            else ();
            if f < cap - 1.0e~7 then
              need (rc >= ~1.0e~7, "non-saturated arc violated complementary slackness")
            else ()
          end) [0, 1, 2, 3, 4, 5, 6, 7]

      (* 2. Edmonds' Blossom maximum-weight matching on a non-bipartite graph *)
      val blossomG = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 8.0, directed = false},
          {src = 1, dst = 2, weight = 9.0, directed = false},
          {src = 2, dst = 0, weight = 7.0, directed = false},
          {src = 2, dst = 3, weight = 10.0, directed = false},
          {src = 3, dst = 4, weight = 6.0, directed = false},
          {src = 4, dst = 5, weight = 8.0, directed = false},
          {src = 5, dst = 3, weight = 5.0, directed = false}
        ]
      }
      val bmRes = GraphMatch.blossomMaxWeight (GraphCsr.fullView blossomG)
      val bmMatch = #matching bmRes
      (* Optimal matching: (0,1)=8, (2,3)=10, (4,5)=8 -> total 26.0 *)
      val () = need (#size bmMatch = 3 andalso approx (1.0e~9, #totalWeight bmMatch, 26.0),
                     "Blossom max-weight matching failed to achieve optimal weight 26.0")
      val dualSum =
        Vector.foldl op+ 0.0 (#nodeDuals bmRes)
        + List.foldl (fn ({nodes, dual}, acc) =>
            acc + Real.fromInt ((List.length nodes - 1) div 2) * dual)
            0.0 (#blossoms bmRes)
      val () = need (approx (1.0e~7, dualSum, #totalWeight bmMatch),
                     "Blossom primal-dual strong duality mismatch")

      (* 3. Boyer-Myrvold planarity, Kuratowski witness, and crossing planarization *)
      val octG = GraphGen.platonic (GraphCsr.Undirected, GraphGen.Octahedron)
      val octPlanar = GraphPlanar.testPlanarity (GraphCsr.fullView octG)
      val octFaces =
        case octPlanar of
          GraphPlanar.Planar emb =>
            (need (GraphEmbed.verifyEuler emb, "Octahedron embedding failed Euler check");
             GraphEmbed.faceCount emb)
        | GraphPlanar.NonPlanar _ => raise Fail "Octahedron should be planar"
      val () = need (octFaces = 8, "Octahedron should have 8 planar faces")

      val k5G = GraphGen.complete (GraphCsr.Undirected, 5)
      val k5Vw = GraphCsr.fullView k5G
      val k5Kind =
        case GraphPlanar.testPlanarity k5Vw of
          GraphPlanar.Planar _ => raise Fail "K5 should not be planar"
        | GraphPlanar.NonPlanar w =>
            (need (GraphPlanar.verifyKuratowski (k5Vw, w),
                   "K5 Kuratowski witness failed verification");
             #kuratowskiKind w)
      val () = need (k5Kind = GraphPlanar.K5, "expected K5 obstruction kind")

      val k33G = GraphGen.completeBipartite (GraphCsr.Undirected, 3, 3)
      val k33Vw = GraphCsr.fullView k33G
      val k33Kind =
        case GraphPlanar.testPlanarity k33Vw of
          GraphPlanar.Planar _ => raise Fail "K3,3 should not be planar"
        | GraphPlanar.NonPlanar w =>
            (need (GraphPlanar.verifyKuratowski (k33Vw, w),
                   "K3,3 Kuratowski witness failed verification");
             #kuratowskiKind w)
      val () = need (k33Kind = GraphPlanar.K33, "expected K3,3 obstruction kind")

      val k5Planarized = GraphPlanar.planarize k5Vw
      val () = need (List.length (#crossings k5Planarized) = 1
                     andalso GraphEmbed.verifyEuler (#embedding k5Planarized),
                     "K5 planarization expected 1 crossing dummy node and valid Euler DCEL")

      (* 4. Exact NP-hard solvers via GraphExact *)
      val lim = GraphLimits.defaultLimits

      (* Exact TSP on a 5-city weighted graph *)
      val tspG = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 5,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = false},
          {src = 1, dst = 2, weight = 2.0, directed = false},
          {src = 2, dst = 3, weight = 2.0, directed = false},
          {src = 3, dst = 4, weight = 2.0, directed = false},
          {src = 4, dst = 0, weight = 2.0, directed = false},
          {src = 0, dst = 2, weight = 7.0, directed = false},
          {src = 1, dst = 3, weight = 7.0, directed = false},
          {src = 2, dst = 4, weight = 7.0, directed = false}
        ]
      }
      val tspRes =
        case GraphExact.exactTsp lim (GraphCsr.fullView tspG) of
          SOME r => r
        | NONE => raise Fail "expected Hamiltonian tour on tspG"
      val () = need (approx (1.0e~9, #cost tspRes, 10.0) andalso List.length (#tour tspRes) = 5,
                     "exactTsp optimal tour cost should be 10.0")

      (* Exact chromatic coloring on Petersen graph (chi = 3) *)
      val petG = GraphGen.petersen GraphCsr.Undirected
      val colRes = GraphExact.exactColoring lim (GraphCsr.fullView petG)
      val () = need (#numColors colRes = 3, "Petersen chromatic number should be 3")

      (* Exact max clique on K5 minus one edge (omega = 4) *)
      val k5Minus1 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 5,
        edges = [
          (0, 1), (0, 2), (0, 3), (0, 4),
          (1, 2), (1, 3), (1, 4),
          (2, 3), (2, 4)
        ]
      }
      val clqRes = GraphExact.maxClique lim (GraphCsr.fullView k5Minus1)
      val () = need (#size clqRes = 4, "maxClique on K5-e should be 4")

      (* Exact minimum feedback arc set on two coupled directed 3-cycles sharing edge 0->1 *)
      val fasG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 0), (1, 3), (3, 0)]
      }
      val fasRes = GraphExact.exactMinFas lim (GraphCsr.fullView fasG)
      val () = need (List.length (#removedEdges fasRes) = 1
                     andalso #removedEdges fasRes = [0],
                     "exactMinFas should remove single shared edge 0->1")
    in
      print "Flows, Planarity & Exact Solvers Example (lib/graph)\n";
      print ("  NetworkSimplex: cost=" ^ fmt2 (#totalCost simplexRes) ^
             " sspMatch=" ^ Bool.toString (approx (1.0e~9, #totalCost simplexRes, #totalCost sspRes)) ^ "\n");
      print ("  BlossomMaxWeight: matchedEdges=" ^ Int.toString (#size bmMatch) ^
             " totalWeight=" ^ fmt2 (#totalWeight bmMatch) ^
             " dualSum=" ^ fmt2 dualSum ^
             " blossoms=" ^ Int.toString (List.length (#blossoms bmRes)) ^ "\n");
      print ("  BoyerMyrvold: OctahedronFaces=" ^ Int.toString octFaces ^
             " K5=NonPlanar(K5)" ^
             " K3,3=NonPlanar(K33)" ^
             " planarizeCrossings=" ^ Int.toString (List.length (#crossings k5Planarized)) ^ "\n");
      print ("  GraphExact: exactTsp=" ^ fmt2 (#cost tspRes) ^
             " chi(Petersen)=" ^ Int.toString (#numColors colRes) ^
             " omega(K5-e)=" ^ Int.toString (#size clqRes) ^
             " minFasEdges=" ^ Int.toString (List.length (#removedEdges fasRes)) ^ "\n")
    end
end

val () = GraphFlowsPlanarityExactExample.main ()
