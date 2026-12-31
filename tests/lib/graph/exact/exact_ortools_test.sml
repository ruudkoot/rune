(* libraries: test/unit collections graph graph/exact *)
(* Unit and oracle tests for Pillar 0 P0.M3 GraphExact OR-Tools extensions:
   - exactHamiltonianPath (Held-Karp open Hamiltonian path with optional start/end)
   - christofides (3/2 metric TSP approximation vs exactTsp, min-matching & greedy)
   - oneTreeLowerBound (Held-Karp Lagrangian 1-tree lower bound <= exactTsp)
   - exactMinVertexCover (kernelization + clique-cover LB + B&B vs MIS duality). *)
structure GraphExactOrToolsTests =
struct
  val check = Expect.that
  val lim = GraphLimits.defaultLimits

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun nextRng (seed : word) : word * int =
    let
      val s' = seed * 0w1664525 + 0w1013904223
      val v = Word.toInt (Word.andb (Word.>> (s', 0w8), 0wx7fff))
    in
      (s', v)
    end

  fun rngRange (seed : word, lo : int, hi : int) : word * int =
    let val (s', v) = nextRng seed
    in (s', lo + (v mod (hi - lo + 1))) end

  (* ---- 1. exactHamiltonianPath ---- *)

  fun bruteHamPath (n : int, wMat : real option vector vector,
                    sOpt : int option, tOpt : int option) : real option =
    let
      val used = Array.array (n, false)
      fun dfs (last : int, count : int, acc : real) : real option =
        if count = n then
          (case tOpt of
             NONE => SOME acc
           | SOME t => if last = t then SOME acc else NONE)
        else
          let
            fun tryNxt (v, bestOpt) =
              if v >= n then bestOpt
              else if Array.sub (used, v) then tryNxt (v + 1, bestOpt)
              else
                case Vector.sub (Vector.sub (wMat, last), v) of
                  NONE => tryNxt (v + 1, bestOpt)
                | SOME w =>
                    let
                      val () = Array.update (used, v, true)
                      val sub = dfs (v, count + 1, acc + w)
                      val () = Array.update (used, v, false)
                      val nb =
                        case (bestOpt, sub) of
                          (NONE, x) => x
                        | (x, NONE) => x
                        | (SOME a, SOME b) => SOME (Real.min (a, b))
                    in
                      tryNxt (v + 1, nb)
                    end
          in
            tryNxt (0, NONE)
          end
      fun startFrom u =
        (Array.update (used, u, true);
         let val r = dfs (u, 1, 0.0)
         in Array.update (used, u, false); r end)
    in
      case sOpt of
        SOME s => startFrom s
      | NONE =>
          let
            fun loop (u, bestOpt) =
              if u >= n then bestOpt
              else
                let
                  val r = startFrom u
                  val nb =
                    case (bestOpt, r) of
                      (NONE, x) => x
                    | (x, NONE) => x
                    | (SOME a, SOME b) => SOME (Real.min (a, b))
                in loop (u + 1, nb) end
          in loop (0, NONE) end
    end

  fun testExactHamiltonianPath () =
    let
      (* Weighted asymmetric 5-node digraph *)
      val wRows = [
        [NONE, SOME 4.0, SOME 9.0, SOME 2.0, SOME 7.0],
        [SOME 6.0, NONE, SOME 1.0, SOME 8.0, SOME 3.0],
        [SOME 5.0, SOME 7.0, NONE, SOME 2.0, SOME 4.0],
        [SOME 3.0, SOME 2.0, SOME 6.0, NONE, SOME 1.0],
        [SOME 8.0, SOME 5.0, SOME 3.0, SOME 4.0, NONE]
      ]
      val wMat = Vector.fromList (List.map Vector.fromList wRows)
      val edgeList =
        let
          val acc = ref []
          val () =
            Vector.appi (fn (u, row) =>
              Vector.appi (fn (v, wOpt) =>
                case wOpt of
                  NONE => ()
                | SOME w => acc := {src = u, dst = v, weight = w, directed = true} :: !acc) row) wMat
        in List.rev (!acc) end
      val g5 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 5, edges = edgeList
      })

      fun checkCase (sOpt, tOpt) =
        let
          val r = GraphExact.exactHamiltonianPath lim (g5, sOpt, tOpt)
          val exp = bruteHamPath (5, wMat, sOpt, tOpt)
        in
          case (r, exp) of
            (NONE, NONE) => true
          | (SOME res, SOME c) =>
              length (#path res) = 5
              andalso length (#edges res) = 4
              andalso approx (1.0e~9, #cost res, c)
              andalso (case sOpt of NONE => true | SOME s => hd (#path res) = s)
              andalso (case tOpt of NONE => true | SOME t => List.last (#path res) = t)
          | _ => false
        end

      (* Star K_{1,3} has no Hamiltonian path *)
      val star4 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3)]
      })
      val rStar = GraphExact.exactHamiltonianPath lim (star4, NONE, NONE)
      val rSame = GraphExact.exactHamiltonianPath lim (g5, SOME 1, SOME 1)
      val rEmpty = GraphExact.exactHamiltonianPath lim (GraphCsr.fullView (GraphCsr.empty GraphCsr.Directed), NONE, NONE)
      val tinyBud = {
        maxNodes = 100, maxEdges = 1000, maxCrossings = 100, maxIsoStates = 100,
        exactBudget = {maxNodes = 5, maxSteps = 5, maxPivots = 5}
      }
    in
      check ("exactHamiltonianPath unconstrained matches brute-force", checkCase (NONE, NONE));
      check ("exactHamiltonianPath fixed start=2 matches brute-force", checkCase (SOME 2, NONE));
      check ("exactHamiltonianPath fixed end=0 matches brute-force", checkCase (NONE, SOME 0));
      check ("exactHamiltonianPath fixed start=1 end=4 matches brute-force", checkCase (SOME 1, SOME 4));
      check ("exactHamiltonianPath returns NONE on star K_{1,3}", not (Option.isSome rStar));
      check ("exactHamiltonianPath returns NONE when start = end for k >= 2", not (Option.isSome rSame));
      check ("exactHamiltonianPath handles empty graph",
        case rEmpty of SOME r => null (#path r) andalso approx (1.0e~12, #cost r, 0.0) | NONE => false);
      check ("exactHamiltonianPath enforces exactBudget",
        raisesCode GraphError.BudgetExceeded (fn () =>
          GraphExact.exactHamiltonianPath tinyBud (g5, NONE, NONE)))
    end

  (* ---- 2. christofides & 3. oneTreeLowerBound vs exactTsp ---- *)

  fun euclidMetric (pts : (real * real) vector) (i : int, j : int) : real =
    let
      val (x1, y1) = Vector.sub (pts, i)
      val (x2, y2) = Vector.sub (pts, j)
      val dx = x1 - x2
      val dy = y1 - y2
    in
      Math.sqrt (dx * dx + dy * dy)
    end

  fun completeMetricCsr (n : int, dist : int * int -> real) : GraphCsr.view =
    let
      val es = ref []
      fun loopI i =
        if i >= n then ()
        else
          let
            fun loopJ j =
              if j >= n then ()
              else (es := {src = i, dst = j, weight = dist (i, j), directed = false} :: !es; loopJ (j + 1))
          in loopJ (i + 1); loopI (i + 1) end
      val () = loopI 0
    in
      GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Undirected, nodeCount = n, edges = !es
      })
    end

  fun isValidTour (n : int, tour : int list, cost : real, dist : int * int -> real) : bool =
    if length tour <> n then false
    else
      let
        val seen = Array.array (n, false)
        val okPerm =
          List.all (fn u =>
            if u < 0 orelse u >= n orelse Array.sub (seen, u) then false
            else (Array.update (seen, u, true); true)) tour
        val tv = Vector.fromList tour
        fun sumC (i, acc) =
          if i >= n then acc
          else sumC (i + 1, acc + dist (Vector.sub (tv, i), Vector.sub (tv, (i + 1) mod n)))
      in
        okPerm andalso approx (1.0e~9, sumC (0, 0.0), cost)
      end

  fun testChristofidesAndOneTree () =
    let
      (* 10-city 2D Euclidean metric instance *)
      val pts10 = Vector.fromList [
        (0.0, 0.0), (1.0, 5.0), (3.0, 2.0), (6.0, 1.0), (8.0, 4.0),
        (7.0, 8.0), (4.0, 7.0), (2.0, 9.0), (5.0, 5.0), (9.0, 0.0)
      ]
      val d10 = euclidMetric pts10
      val vw10 = completeMetricCsr (10, d10)
      val opt10 = #cost (valOf (GraphExact.exactTsp lim vw10))
      val chrMin10 = GraphExact.christofides lim {useMinMatching = true} (10, d10)
      val chrGrd10 = GraphExact.christofides lim {useMinMatching = false} (10, d10)
      val ot10 = GraphExact.oneTreeLowerBound lim {maxIter = 200} (10, d10)
      val ot10Zero = GraphExact.oneTreeLowerBound lim {maxIter = 0} (10, d10)

      (* 8-city clustered metric instance *)
      val pts8 = Vector.fromList [
        (0.0, 0.0), (0.5, 0.1), (10.0, 0.0), (10.2, 0.4),
        (10.0, 10.0), (9.7, 9.8), (0.0, 10.0), (0.3, 9.6)
      ]
      val d8 = euclidMetric pts8
      val vw8 = completeMetricCsr (8, d8)
      val opt8 = #cost (valOf (GraphExact.exactTsp lim vw8))
      val chrMin8 = GraphExact.christofides lim {useMinMatching = true} (8, d8)
      val ot8 = GraphExact.oneTreeLowerBound lim {maxIter = 150} (8, d8)

      (* Pure cycle with heavy chords: 1-tree bound hits exact TSP cost *)
      fun cycMetric (i, j) =
        if i = j then 0.0
        else if (i + 1) mod 6 = j orelse (j + 1) mod 6 = i then 2.0
        else 10.0
      val otCyc = GraphExact.oneTreeLowerBound lim {maxIter = 50} (6, cycMetric)

      val chr0 = GraphExact.christofides lim {useMinMatching = true} (0, fn _ => 0.0)
      val chr1 = GraphExact.christofides lim {useMinMatching = true} (1, fn _ => 0.0)
      val chr2 = GraphExact.christofides lim {useMinMatching = true} (2, fn _ => 3.5)
      val ot2 = GraphExact.oneTreeLowerBound lim {maxIter = 10} (2, fn _ => 3.5)
    in
      check ("Christofides (min-matching) 10-city tour valid & <= 1.5 * OPT",
        isValidTour (10, #tour chrMin10, #cost chrMin10, d10)
        andalso #cost chrMin10 >= opt10 - 1.0e~9
        andalso #cost chrMin10 <= 1.5 * opt10 + 1.0e~9);
      check ("Christofides (greedy) 10-city tour valid & >= OPT",
        isValidTour (10, #tour chrGrd10, #cost chrGrd10, d10)
        andalso #cost chrGrd10 >= opt10 - 1.0e~9);
      check ("Christofides (min-matching) 8-city clustered tour valid & <= 1.5 * OPT",
        isValidTour (8, #tour chrMin8, #cost chrMin8, d8)
        andalso #cost chrMin8 >= opt8 - 1.0e~9
        andalso #cost chrMin8 <= 1.5 * opt8 + 1.0e~9);
      check ("oneTreeLowerBound 10-city <= exactTsp and tight (>= 0.90 * OPT)",
        #lowerBound ot10 <= opt10 + 1.0e~7
        andalso #lowerBound ot10 >= 0.90 * opt10
        andalso #lowerBound ot10 >= #lowerBound ot10Zero - 1.0e~9
        andalso Vector.length (#potentials ot10) = 10);
      check ("oneTreeLowerBound 8-city <= exactTsp and tight (>= 0.95 * OPT)",
        #lowerBound ot8 <= opt8 + 1.0e~7
        andalso #lowerBound ot8 >= 0.95 * opt8);
      check ("oneTreeLowerBound on 6-cycle hits exact OPT = 12.0",
        approx (1.0e~7, #lowerBound otCyc, 12.0));
      check ("Christofides small n=0,1,2 edge cases",
        null (#tour chr0) andalso #tour chr1 = [0]
        andalso #tour chr2 = [0, 1] andalso approx (1.0e~12, #cost chr2, 7.0));
      check ("oneTreeLowerBound n=2 exact",
        approx (1.0e~12, #lowerBound ot2, 7.0));
      check ("Christofides rejects negative distance",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphExact.christofides lim {useMinMatching = true} (3, fn (i, j) => if i = j then 0.0 else ~1.0)));
      check ("oneTreeLowerBound rejects negative maxIter",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphExact.oneTreeLowerBound lim {maxIter = ~1} (3, fn _ => 1.0)))
    end

  (* ---- 4. exactMinVertexCover (complement MIS duality + self-loops + budget) ---- *)

  fun isValidCover (vw : GraphCsr.view, nodes : int list) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val inCov = Array.array (n, false)
      val () = List.app (fn u => Array.update (inCov, u, true)) nodes
      fun chkE e =
        if e >= m then true
        else if GraphCsr.viewHasEdge (vw, e) then
          let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
          in (Array.sub (inCov, u) orelse Array.sub (inCov, v)) andalso chkE (e + 1) end
        else chkE (e + 1)
    in
      chkE 0
    end

  fun complementSimpleCsr (vw : GraphCsr.view) : GraphCsr.view =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val adj = Array.tabulate (n, fn _ => Array.array (n, false))
      fun loadE e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
             in
               Array.update (Array.sub (adj, u), v, true);
               Array.update (Array.sub (adj, v), u, true)
             end
           else ();
           loadE (e + 1))
      val () = loadE 0
      val compEdges = ref []
      fun loopI i =
        if i >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, i) then
             let
               fun loopJ j =
                 if j >= n then ()
                 else
                   (if GraphCsr.viewHasNode (vw, j) andalso not (Array.sub (Array.sub (adj, i), j)) then
                      compEdges := (i, j) :: !compEdges
                    else ();
                    loopJ (j + 1))
             in loopJ (i + 1) end
           else ();
           loopI (i + 1))
      val () = loopI 0
      val gComp = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = n, edges = !compEdges
      }
    in
      GraphCsr.filterNodes (fn u => GraphCsr.viewHasNode (vw, u)) (GraphCsr.fullView gComp)
    end

  fun testExactMinVertexCover () =
    let
      (* Petersen graph: n = 10, alpha = 4 => MVC = 6 *)
      val pet = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 10,
        edges = [
          (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
          (5, 7), (7, 9), (9, 6), (6, 8), (8, 5),
          (0, 5), (1, 6), (2, 7), (3, 8), (4, 9)
        ]
      })
      val mvcPet = GraphExact.exactMinVertexCover lim pet

      (* C_5 => MVC = 3, K_5 => MVC = 4, K_{3,4} => MVC = 3 *)
      val c5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)]
      })
      val mvcC5 = GraphExact.exactMinVertexCover lim c5

      (* Self-loop forces vertex 0 into cover even without other incident edges *)
      val loopG = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4,
        edges = [(0, 0), (1, 2), (2, 3)]
      })
      val mvcLoop = GraphExact.exactMinVertexCover lim loopG

      (* 10 deterministic random graphs (n = 8..15) cross-checked against
         exact MIS = maxClique(complement(G)): MVC + MIS = n *)
      fun runRandMvc (0, _) = true
        | runRandMvc (k, s0) =
            let
              val (s1, n) = rngRange (s0, 8, 15)
              val edgesRef = ref []
              fun loopI (i, s) =
                if i >= n then s
                else
                  let
                    fun loopJ (j, sj) =
                      if j >= n then sj
                      else
                        let val (sj', r) = rngRange (sj, 0, 99)
                        in
                          if r < 45 then edgesRef := (i, j) :: !edgesRef else ();
                          loopJ (j + 1, sj')
                        end
                  in loopI (i + 1, loopJ (i + 1, s)) end
              val s2 = loopI (0, s1)
              val vw = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
                direction = GraphCsr.Undirected, nodeCount = n, edges = !edgesRef
              })
              val mvc = GraphExact.exactMinVertexCover lim vw
              val mis = GraphExact.maxClique lim (complementSimpleCsr vw)
            in
              isValidCover (vw, #nodes mvc)
              andalso #size mvc = length (#nodes mvc)
              andalso #size mvc + #size mis = n
              andalso runRandMvc (k - 1, s2)
            end

      val tinyBud = {
        maxNodes = 100, maxEdges = 1000, maxCrossings = 100, maxIsoStates = 100,
        exactBudget = {maxNodes = 1, maxSteps = 1, maxPivots = 1}
      }
    in
      check ("Petersen graph MVC size = 6 & valid cover",
        #size mvcPet = 6 andalso isValidCover (pet, #nodes mvcPet));
      check ("C_5 MVC size = 3 & valid cover",
        #size mvcC5 = 3 andalso isValidCover (c5, #nodes mvcC5));
      check ("Self-loop forces vertex 0 into cover (size = 2)",
        #size mvcLoop = 2 andalso isValidCover (loopG, #nodes mvcLoop)
        andalso List.exists (fn u => u = 0) (#nodes mvcLoop));
      check ("10 random graphs satisfy exact duality MVC(G) + maxClique(G^c) = n",
        runRandMvc (10, 0w246810));
      check ("exactMinVertexCover enforces exactBudget",
        raisesCode GraphError.BudgetExceeded (fn () =>
          GraphExact.exactMinVertexCover tinyBud pet))
    end

  val tests =
    Test.describe "graph/exact/ortools"
      [Test.it "exact-hamiltonian-path" testExactHamiltonianPath,
       Test.it "christofides-and-one-tree-lb" testChristofidesAndOneTree,
       Test.it "exact-min-vertex-cover" testExactMinVertexCover]
end

structure GraphExactOrToolsTestsMain =
  Main (struct val name = "graph/exact/ortools" val tests = GraphExactOrToolsTests.tests end)
val () = GraphExactOrToolsTestsMain.main ()
