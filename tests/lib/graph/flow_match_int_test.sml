(* libraries: test/unit collections graph *)
(* Comprehensive tests for Pillar 0 P0.M3:
   - GraphFlowInt: highest-label push-relabel vs Dinic agreement, > 2^100 IntInf
     capacities, exact minStCut strong duality, cost-scaling minCostFlow with
     negative costs, negative-cost cycles, SolveMaxFlowWithMinCost, exact
     complementary slackness, and infeasible/unbalanced checks.
   - GraphMatchInt: sparse exact linearSumAssignment with dual optimality checks,
     and general non-bipartite minCostPerfectMatching (nested blossoms, odd
     cycles, Petersen graph, brute-force oracle).
   - GraphPath OR-Tools extensions: boundedDijkstra, bidirDijkstra,
     multiDijkstra, dagConstrainedShortestPath, dagConnectivity, eulerianPath,
     and eulerianTour. *)
structure GraphFlowMatchIntTests =
struct
  val check = Expect.that
  val lim = GraphLimits.defaultLimits

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  val z0 = z 0

  fun approx (eps : real, a : real, b : real) : bool =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  (* Simple deterministic LCG so tests require only test/unit collections graph *)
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

  (* ---- 1. GraphFlowInt: MaxFlow Push-Relabel vs Dinic, Huge IntInf, MinCut ---- *)

  fun verifyCutPartition (n : int, arcs : GraphFlowInt.flow_arc vector,
                          ct : GraphFlowInt.st_cut_result, expectedMax : IntInf.int) : bool =
    let
      val inS = Array.array (n, false)
      val inT = Array.array (n, false)
      val () = List.app (fn u => if u >= 0 andalso u < n then Array.update (inS, u, true) else ()) (#sourceSide ct)
      val () = List.app (fn u => if u >= 0 andalso u < n then Array.update (inT, u, true) else ()) (#sinkSide ct)
      fun partOk u =
        if u >= n then true
        else (Array.sub (inS, u) <> Array.sub (inT, u)) andalso partOk (u + 1)
      val m = Vector.length arcs
      fun scanArcs (e, expRev, capSum) =
        if e >= m then (List.rev expRev, capSum)
        else
          let val {src, dst, capacity} = Vector.sub (arcs, e)
          in
            if Array.sub (inS, src) andalso not (Array.sub (inS, dst)) then
              scanArcs (e + 1, e :: expRev, IntInf.+ (capSum, capacity))
            else
              scanArcs (e + 1, expRev, capSum)
          end
      val (expArcs, expCap) = scanArcs (0, [], z0)
    in
      Array.sub (inS, #source ct)
      andalso not (Array.sub (inS, #sink ct))
      andalso partOk 0
      andalso #cutArcs ct = expArcs
      andalso #cutCapacity ct = expCap
      andalso #cutCapacity ct = expectedMax
    end

  fun testMaxFlowAndMinCut () =
    let
      (* CLRS 6-vertex classic network *)
      val clrsArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = z 16},
        {src = 0, dst = 2, capacity = z 13},
        {src = 1, dst = 2, capacity = z 10},
        {src = 2, dst = 1, capacity = z 4},
        {src = 1, dst = 3, capacity = z 12},
        {src = 3, dst = 2, capacity = z 9},
        {src = 2, dst = 4, capacity = z 14},
        {src = 4, dst = 3, capacity = z 7},
        {src = 3, dst = 5, capacity = z 20},
        {src = 4, dst = 5, capacity = z 4}
      ]
      val clrsSpec = {nodeCount = 6, arcs = clrsArcs, source = 0, sink = 5}
      val prClrs = GraphFlowInt.maxFlowPushRelabel lim clrsSpec
      val dnClrs = GraphFlowInt.maxFlowDinic lim clrsSpec
      val ctClrs = GraphFlowInt.minStCut lim clrsSpec

      (* Huge > 2^100 exact IntInf capacities (binary64 loses > 60 bits!) *)
      val big120 = IntInf.pow (z 2, 120)
      val c1 = IntInf.+ (big120, z 17)
      val c2 = IntInf.+ (big120, z 43)
      val c3 = IntInf.+ (IntInf.* (z 3, big120), z 999)
      val bigArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = c1},
        {src = 0, dst = 2, capacity = c2},
        {src = 1, dst = 2, capacity = z 11},
        {src = 1, dst = 3, capacity = c3},
        {src = 2, dst = 3, capacity = c3},
        {src = 1, dst = 1, capacity = big120} (* self-loop ignored cleanly *)
      ]
      val bigSpec = {nodeCount = 4, arcs = bigArcs, source = 0, sink = 3}
      val prBig = GraphFlowInt.maxFlowPushRelabel lim bigSpec
      val dnBig = GraphFlowInt.maxFlowDinic lim bigSpec
      val ctBig = GraphFlowInt.minStCut lim bigSpec
      val expBig = IntInf.+ (c1, c2)

      (* Phase-2 stress: huge excess trapped in cycle & dead-end before bottleneck *)
      val trapArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = z 1000},
        {src = 1, dst = 2, capacity = z 500},
        {src = 2, dst = 3, capacity = z 500},
        {src = 3, dst = 1, capacity = z 500}, (* cycle *)
        {src = 2, dst = 4, capacity = z 300}, (* dead end *)
        {src = 1, dst = 5, capacity = z 7}    (* small bottleneck to sink *)
      ]
      val trapSpec = {nodeCount = 6, arcs = trapArcs, source = 0, sink = 5}
      val prTrap = GraphFlowInt.maxFlowPushRelabel lim trapSpec
      val dnTrap = GraphFlowInt.maxFlowDinic lim trapSpec
      val ctTrap = GraphFlowInt.minStCut lim trapSpec

      (* 20 random directed graphs testing push-relabel vs Dinic vs minStCut *)
      fun runRandom (0, _) = true
        | runRandom (k, s0) =
            let
              val (s1, n) = rngRange (s0, 3, 12)
              val (s2, m) = rngRange (s1, 0, 35)
              fun mkArcs (0, s, acc) = (s, Vector.fromList (List.rev acc))
                | mkArcs (r, s, acc) =
                    let
                      val (sa, u) = rngRange (s, 0, n - 1)
                      val (sb, v) = rngRange (sa, 0, n - 1)
                      val (sc, c) = rngRange (sb, 0, 40)
                    in
                      mkArcs (r - 1, sc, {src = u, dst = v, capacity = z c} :: acc)
                    end
              val (s3, arcsV) = mkArcs (m, s2, [])
              val (s4, src) = rngRange (s3, 0, n - 1)
              val (s5, dstOff) = rngRange (s4, 1, n - 1)
              val dst = (src + dstOff) mod n
              val spec = {nodeCount = n, arcs = arcsV, source = src, sink = dst}
              val rPr = GraphFlowInt.maxFlowPushRelabel lim spec
              val rDn = GraphFlowInt.maxFlowDinic lim spec
              val rCt = GraphFlowInt.minStCut lim spec
              val ok =
                #maxFlow rPr = #maxFlow rDn
                andalso GraphFlowInt.isFeasibleFlow {
                  nodeCount = n, arcs = arcsV, source = src, sink = dst, arcFlows = #arcFlows rPr
                }
                andalso GraphFlowInt.isFeasibleFlow {
                  nodeCount = n, arcs = arcsV, source = src, sink = dst, arcFlows = #arcFlows rDn
                }
                andalso verifyCutPartition (n, arcsV, rCt, #maxFlow rPr)
            in
              ok andalso runRandom (k - 1, s5)
            end

      val tinyLim = {
        maxNodes = 2, maxEdges = 10, maxCrossings = 10, maxIsoStates = 10,
        exactBudget = {maxNodes = 10, maxSteps = 10, maxPivots = 10}
      }
    in
      check ("CLRS push-relabel = Dinic = 23",
        #maxFlow prClrs = z 23 andalso #maxFlow dnClrs = z 23);
      check ("CLRS push-relabel & Dinic flows are feasible",
        GraphFlowInt.isFeasibleFlow {
          nodeCount = 6, arcs = clrsArcs, source = 0, sink = 5, arcFlows = #arcFlows prClrs
        } andalso GraphFlowInt.isFeasibleFlow {
          nodeCount = 6, arcs = clrsArcs, source = 0, sink = 5, arcFlows = #arcFlows dnClrs
        });
      check ("CLRS minStCut exact partition and strong duality",
        verifyCutPartition (6, clrsArcs, ctClrs, z 23)
        andalso #sourceSide ctClrs = [0, 1, 2, 4]
        andalso #sinkSide ctClrs = [3, 5]);
      check ("2^120 exact IntInf max-flow & min-cut agreement",
        #maxFlow prBig = expBig andalso #maxFlow dnBig = expBig
        andalso verifyCutPartition (4, bigArcs, ctBig, expBig)
        andalso GraphFlowInt.isFeasibleFlow {
          nodeCount = 4, arcs = bigArcs, source = 0, sink = 3, arcFlows = #arcFlows prBig
        });
      check ("Phase-2 preflow cycle/dead-end return produces exact feasible flow = 7",
        #maxFlow prTrap = z 7 andalso #maxFlow dnTrap = z 7
        andalso verifyCutPartition (6, trapArcs, ctTrap, z 7)
        andalso GraphFlowInt.isFeasibleFlow {
          nodeCount = 6, arcs = trapArcs, source = 0, sink = 5, arcFlows = #arcFlows prTrap
        });
      check ("20 random graphs: push-relabel = Dinic = minStCut & exact feasibility",
        runRandom (20, 0w123456));
      check ("isFeasibleFlow rejects over-capacity flow",
        not (GraphFlowInt.isFeasibleFlow {
          nodeCount = 6, arcs = clrsArcs, source = 0, sink = 5,
          arcFlows = Vector.tabulate (10, fn i => if i = 0 then z 17 else z 0)
        }));
      check ("isFeasibleFlow rejects conservation violation",
        not (GraphFlowInt.isFeasibleFlow {
          nodeCount = 6, arcs = clrsArcs, source = 0, sink = 5,
          arcFlows = Vector.tabulate (10, fn i => if i = 0 then z 5 else z 0)
        }));
      check ("maxFlow rejects equal source and sink",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphFlowInt.maxFlowPushRelabel lim {nodeCount = 2, arcs = Vector.fromList [], source = 0, sink = 0}));
      check ("maxFlow rejects negative capacity",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphFlowInt.maxFlowDinic lim {
            nodeCount = 2,
            arcs = Vector.fromList [{src = 0, dst = 1, capacity = z ~1}],
            source = 0, sink = 1
          }));
      check ("maxFlow enforces maxNodes limit",
        raisesCode GraphError.LimitExceeded (fn () =>
          GraphFlowInt.maxFlowPushRelabel tinyLim clrsSpec))
    end

  (* ---- 2. GraphFlowInt: Cost-Scaling Push-Relabel Min-Cost Flow ---- *)

  fun verifyMcfOptimal (n : int, arcs : GraphFlowInt.mcf_arc vector,
                        supply : IntInf.int vector, allowMaxFlow : bool,
                        res : GraphFlowInt.mcf_result) : bool =
    let
      val m = Vector.length arcs
      val flows = #arcFlows res
      val pi = #potentials res
      val net = Array.array (n, z0)
      val costAcc = ref z0
      val capAndCsOk = ref true

      fun scanE e =
        if e >= m then ()
        else
          let
            val {src, dst, capacity, unitCost} = Vector.sub (arcs, e)
            val f = Vector.sub (flows, e)
            val rc = IntInf.- (IntInf.+ (unitCost, Vector.sub (pi, src)), Vector.sub (pi, dst))
          in
            if IntInf.< (f, z0) orelse IntInf.> (f, capacity) then
              capAndCsOk := false
            else ();
            (* Complementary slackness: residual arcs must have reducedCost >= 0 *)
            if IntInf.< (f, capacity) andalso IntInf.< (rc, z0) then
              capAndCsOk := false
            else ();
            if IntInf.> (f, z0) andalso IntInf.> (rc, z0) then
              capAndCsOk := false
            else ();
            costAcc := IntInf.+ (!costAcc, IntInf.* (unitCost, f));
            Array.update (net, src, IntInf.+ (Array.sub (net, src), f));
            Array.update (net, dst, IntInf.- (Array.sub (net, dst), f));
            scanE (e + 1)
          end
      val () = scanE 0

      fun checkBalance u =
        if u >= n then true
        else
          let
            val nu = Array.sub (net, u)
            val su = Vector.sub (supply, u)
            val okU =
              if not allowMaxFlow then nu = su
              else if IntInf.> (su, z0) then IntInf.>= (nu, z0) andalso IntInf.<= (nu, su)
              else if IntInf.< (su, z0) then IntInf.<= (nu, z0) andalso IntInf.>= (nu, su)
              else nu = z0
          in
            okU andalso checkBalance (u + 1)
          end
    in
      #status res = GraphFlowInt.Optimal
      andalso Vector.length flows = m
      andalso Vector.length pi = n
      andalso !capAndCsOk
      andalso !costAcc = #totalCost res
      andalso checkBalance 0
    end

  fun testMinCostFlow () =
    let
      (* Classic OR-Tools SimpleMinCostFlow 5-node example (optimal cost = 150) *)
      val ortArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = z 15, unitCost = z 4},
        {src = 0, dst = 2, capacity = z 8,  unitCost = z 4},
        {src = 1, dst = 2, capacity = z 20, unitCost = z 2},
        {src = 1, dst = 3, capacity = z 4,  unitCost = z 2},
        {src = 1, dst = 4, capacity = z 10, unitCost = z 6},
        {src = 2, dst = 3, capacity = z 15, unitCost = z 1},
        {src = 2, dst = 4, capacity = z 4,  unitCost = z 3},
        {src = 3, dst = 4, capacity = z 20, unitCost = z 2},
        {src = 4, dst = 2, capacity = z 5,  unitCost = z 3}
      ]
      val ortSupply = Vector.fromList [z 20, z 0, z 0, z ~5, z ~15]
      val rOrt = GraphFlowInt.minCostFlow lim {
        nodeCount = 5, arcs = ortArcs, supply = ortSupply, allowMaxFlow = false
      }

      (* Negative unit costs + finite-capacity negative-cost cycle with zero supplies:
         cycle 0->1->2->0 with costs -4, 1, 1 (net -2/unit) and bottleneck cap 2 => cost = -4,
         plus self-loop 0->0 cap 3 cost -5 => extra -15, total = -19 *)
      val negCycArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = z 3, unitCost = z ~4},
        {src = 1, dst = 2, capacity = z 2, unitCost = z 1},
        {src = 2, dst = 0, capacity = z 4, unitCost = z 1},
        {src = 0, dst = 0, capacity = z 3, unitCost = z ~5}
      ]
      val negCycSup = Vector.fromList [z 0, z 0, z 0]
      val rNegCyc = GraphFlowInt.minCostFlow lim {
        nodeCount = 3, arcs = negCycArcs, supply = negCycSup, allowMaxFlow = false
      }

      (* Huge > 2^100 IntInf capacities and > 2^80 signed costs *)
      val bigCap = IntInf.pow (z 2, 105)
      val bigCost = IntInf.pow (z 2, 85)
      val hugeArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = bigCap, unitCost = bigCost},
        {src = 0, dst = 2, capacity = bigCap, unitCost = IntInf.~ bigCost},
        {src = 1, dst = 3, capacity = bigCap, unitCost = z 3},
        {src = 2, dst = 3, capacity = bigCap, unitCost = z 7}
      ]
      val hugeSup = Vector.fromList [bigCap, z 0, z 0, IntInf.~ bigCap]
      val rHuge = GraphFlowInt.minCostFlow lim {
        nodeCount = 4, arcs = hugeArcs, supply = hugeSup, allowMaxFlow = false
      }
      val expHugeCost = IntInf.* (bigCap, IntInf.+ (IntInf.~ bigCost, z 7))

      (* allowMaxFlow = true (SolveMaxFlowWithMinCost):
         two sources with supply 10 each, one sink with demand -5, cheaper source 1 (cost 2 vs 9) *)
      val amfArcs = Vector.fromList [
        {src = 0, dst = 2, capacity = z 10, unitCost = z 9},
        {src = 1, dst = 2, capacity = z 10, unitCost = z 2}
      ]
      val amfSup = Vector.fromList [z 10, z 10, z ~5]
      val rAmf = GraphFlowInt.minCostFlow lim {
        nodeCount = 3, arcs = amfArcs, supply = amfSup, allowMaxFlow = true
      }

      (* allowMaxFlow = true with bottleneck capacity < total supply *)
      val bnArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = z 3, unitCost = z 10},
        {src = 0, dst = 2, capacity = z 4, unitCost = z 50},
        {src = 1, dst = 3, capacity = z 3, unitCost = z 5},
        {src = 2, dst = 3, capacity = z 4, unitCost = z 5}
      ]
      val bnSup = Vector.fromList [z 20, z 0, z 0, z ~20]
      val rBn = GraphFlowInt.minCostFlow lim {
        nodeCount = 4, arcs = bnArcs, supply = bnSup, allowMaxFlow = true
      }

      (* Unbalanced and Infeasible detection *)
      val rUnbal = GraphFlowInt.minCostFlow lim {
        nodeCount = 3, arcs = amfArcs, supply = amfSup, allowMaxFlow = false
      }
      val rInfeas = GraphFlowInt.minCostFlow lim {
        nodeCount = 2,
        arcs = Vector.fromList [{src = 0, dst = 1, capacity = z 3, unitCost = z 1}],
        supply = Vector.fromList [z 5, z ~5],
        allowMaxFlow = false
      }

      (* 12 random balanced instances with mixed signed costs verifying complementary slackness *)
      fun runRandMcf (0, _) = true
        | runRandMcf (k, s0) =
            let
              val (s1, n) = rngRange (s0, 4, 9)
              val (s2, m) = rngRange (s1, n, 24)
              (* Guarantee feasibility by adding a spanning directed cycle with large cap *)
              fun mkRand (0, s, acc) = (s, acc)
                | mkRand (r, s, acc) =
                    let
                      val (sa, u) = rngRange (s, 0, n - 1)
                      val (sb, v) = rngRange (sa, 0, n - 1)
                      val (sc, c) = rngRange (sb, 1, 15)
                      val (sd, cost) = rngRange (sc, ~20, 20)
                    in
                      mkRand (r - 1, sd, {src = u, dst = v, capacity = z c, unitCost = z cost} :: acc)
                    end
              val cycArcs = List.tabulate (n, fn i =>
                {src = i, dst = (i + 1) mod n, capacity = z 50, unitCost = z 10})
              val (s3, extra) = mkRand (m, s2, cycArcs)
              val arcsV = Vector.fromList extra
              val (s4, d1) = rngRange (s3, 1, 12)
              val (s5, d2) = rngRange (s4, 1, 12)
              val supArr = Array.array (n, z0)
              val () =
                (Array.update (supArr, 0, z (d1 + d2));
                 Array.update (supArr, n div 2, z (~d1));
                 Array.update (supArr, n - 1, z (~d2)))
              val supV = Array.vector supArr
              val res = GraphFlowInt.minCostFlow lim {
                nodeCount = n, arcs = arcsV, supply = supV, allowMaxFlow = false
              }
            in
              verifyMcfOptimal (n, arcsV, supV, false, res)
              andalso runRandMcf (k - 1, s5)
            end
    in
      check ("OR-Tools classic 5-node MCF optimal cost = 150 + complementary slackness",
        #totalCost rOrt = z 150 andalso verifyMcfOptimal (5, ortArcs, ortSupply, false, rOrt));
      check ("Negative-cost cycle + negative self-loop MCF cost = -19 + complementary slackness",
        #totalCost rNegCyc = z ~19 andalso verifyMcfOptimal (3, negCycArcs, negCycSup, false, rNegCyc));
      check ("Huge 2^105 cap & 2^85 signed cost MCF exact + complementary slackness",
        #totalCost rHuge = expHugeCost andalso verifyMcfOptimal (4, hugeArcs, hugeSup, false, rHuge));
      check ("allowMaxFlow picks cheaper source (cost = 10) + complementary slackness",
        #totalCost rAmf = z 10 andalso verifyMcfOptimal (3, amfArcs, amfSup, true, rAmf));
      check ("allowMaxFlow routes max flow 7 at min cost 265 + complementary slackness",
        #totalCost rBn = z 265 andalso verifyMcfOptimal (4, bnArcs, bnSup, true, rBn));
      check ("Unbalanced supply detected when allowMaxFlow = false",
        #status rUnbal = GraphFlowInt.Unbalanced);
      check ("Infeasible balanced MCF detected cleanly",
        #status rInfeas = GraphFlowInt.Infeasible);
      check ("12 random mixed-cost MCF instances satisfy exact complementary slackness",
        runRandMcf (12, 0w98765))
    end

  (* ---- 3. GraphMatchInt: Sparse Exact Linear Sum Assignment ---- *)

  fun verifyAssignOptimal (n : int, arcs : GraphMatchInt.assign_arc vector,
                           res : GraphMatchInt.assign_result) : bool =
    let
      val rol = #rightOfLeft res
      val ld = #leftDuals res
      val rd = #rightDuals res
      val usedR = Array.array (n, false)
      val mArcs = Vector.fromList (#matchedArcs res)
      val bijOk =
        Vector.length rol = n andalso Vector.length mArcs = n
        andalso Vector.length ld = n andalso Vector.length rd = n
        andalso
        let
          fun chkL l =
            if l >= n then true
            else
              case Vector.sub (rol, l) of
                NONE => false
              | SOME r =>
                  if r < 0 orelse r >= n orelse Array.sub (usedR, r) then false
                  else
                    let
                      val aid = Vector.sub (mArcs, l)
                      val {left, right, cost} = Vector.sub (arcs, aid)
                    in
                      Array.update (usedR, r, true);
                      left = l andalso right = r
                      andalso IntInf.+ (Vector.sub (ld, l), Vector.sub (rd, r)) = cost
                      andalso chkL (l + 1)
                    end
        in chkL 0 end
      val dualFeas =
        let
          val m = Vector.length arcs
          fun chkE e =
            if e >= m then true
            else
              let val {left, right, cost} = Vector.sub (arcs, e)
              in
                IntInf.<= (IntInf.+ (Vector.sub (ld, left), Vector.sub (rd, right)), cost)
                andalso chkE (e + 1)
              end
        in chkE 0 end
      val dualSum =
        IntInf.+ (Vector.foldl IntInf.+ z0 ld, Vector.foldl IntInf.+ z0 rd)
      val primalSum =
        List.foldl (fn (aid, acc) => IntInf.+ (acc, #cost (Vector.sub (arcs, aid)))) z0 (#matchedArcs res)
    in
      #status res = GraphMatchInt.Optimal
      andalso bijOk
      andalso dualFeas
      andalso primalSum = #totalCost res
      andalso dualSum = #totalCost res
    end

  fun testLinearSumAssignment () =
    let
      (* Classic 4x4 assignment (OR-Tools tutorial: optimal cost = 265) *)
      val costRows = [
        [90, 76, 75, 70],
        [35, 85, 55, 65],
        [125, 95, 90, 105],
        [45, 110, 95, 115]
      ]
      val arcs4 =
        let
          val acc = ref []
          val () =
            List.app (fn (i, row) =>
              List.app (fn (j, c) =>
                acc := {left = i, right = j, cost = z c} :: !acc)
                (ListPair.zip (List.tabulate (4, fn x => x), row)))
              (ListPair.zip (List.tabulate (4, fn x => x), costRows))
        in Vector.fromList (List.rev (!acc)) end
      val r4 = GraphMatchInt.linearSumAssignment lim {nodeCount = 4, arcs = arcs4}

      (* Sparse graph with negative costs, huge > 2^100 costs, and parallel arcs *)
      val big = IntInf.pow (z 2, 110)
      val sparseArcs = Vector.fromList [
        {left = 0, right = 1, cost = IntInf.+ (big, z 10)},
        {left = 0, right = 1, cost = IntInf.+ (big, z 3)}, (* cheaper parallel arc! *)
        {left = 0, right = 2, cost = IntInf.+ (big, z 50)},
        {left = 1, right = 0, cost = z ~100},
        {left = 1, right = 2, cost = z ~20},
        {left = 2, right = 2, cost = z ~5},
        {left = 2, right = 0, cost = z 7}
      ]
      val rSparse = GraphMatchInt.linearSumAssignment lim {nodeCount = 3, arcs = sparseArcs}
      (* Optimal: 0->1 (big+3), 1->0 (-100), 2->2 (-5) => big - 102 *)
      val expSparse = IntInf.- (big, z 102)

      (* Infeasible sparse bipartite graph (Hall violation: 0 and 1 only connect to right 0) *)
      val infeasArcs = Vector.fromList [
        {left = 0, right = 0, cost = z 1},
        {left = 1, right = 0, cost = z 2},
        {left = 2, right = 1, cost = z 3},
        {left = 2, right = 2, cost = z 4}
      ]
      val rInfeas = GraphMatchInt.linearSumAssignment lim {nodeCount = 3, arcs = infeasArcs}

      val rEmpty = GraphMatchInt.linearSumAssignment lim {nodeCount = 0, arcs = Vector.fromList []}
    in
      check ("4x4 assignment optimal cost = 265 + exact dual certificate",
        #totalCost r4 = z 265 andalso verifyAssignOptimal (4, arcs4, r4));
      check ("Sparse huge-IntInf + negative + parallel assignment exact + duals",
        #totalCost rSparse = expSparse andalso verifyAssignOptimal (3, sparseArcs, rSparse));
      check ("Hall-violating sparse assignment returns Infeasible",
        #status rInfeas = GraphMatchInt.Infeasible);
      check ("Empty 0-node assignment returns Optimal with cost 0",
        #status rEmpty = GraphMatchInt.Optimal andalso #totalCost rEmpty = z0);
      check ("Assignment rejects out-of-range left node",
        raisesCode GraphError.InvalidNode (fn () =>
          GraphMatchInt.linearSumAssignment lim {
            nodeCount = 2,
            arcs = Vector.fromList [{left = 2, right = 0, cost = z 1}]
          }))
    end

  (* ---- 4. GraphMatchInt: General Min-Cost Perfect Matching (Edmonds' Blossom) ---- *)

  fun verifyPmValid (n : int, edges : GraphMatchInt.pm_edge vector,
                     res : GraphMatchInt.pm_result) : bool =
    let
      val mate = #mate res
      val me = #matchedEdges res
      val mateOk =
        Vector.length mate = n
        andalso
        let
          fun chk u =
            if u >= n then true
            else
              case Vector.sub (mate, u) of
                NONE => false
              | SOME v =>
                  v >= 0 andalso v < n andalso v <> u
                  andalso Vector.sub (mate, v) = SOME u
                  andalso chk (u + 1)
        in chk 0 end
      val costAcc = ref z0
      val edgeOk =
        length me = n div 2
        andalso
        let
          fun chk ([], _) = true
            | chk (e :: rest, prevE) =
                if e <= prevE orelse e < 0 orelse e >= Vector.length edges then false
                else
                  let val {u, v, cost} = Vector.sub (edges, e)
                  in
                    costAcc := IntInf.+ (!costAcc, cost);
                    Vector.sub (mate, u) = SOME v andalso Vector.sub (mate, v) = SOME u
                    andalso chk (rest, e)
                  end
        in chk (me, ~1) end
    in
      #status res = GraphMatchInt.Optimal
      andalso mateOk andalso edgeOk
      andalso !costAcc = #totalCost res
    end

  (* Exact brute-force min-cost perfect matching oracle for small even n <= 8 *)
  fun bruteMinPm (n : int, edges : GraphMatchInt.pm_edge vector) : IntInf.int option =
    let
      val adj = Array.tabulate (n, fn _ => Array.array (n, NONE : IntInf.int option))
      val () = Vector.app (fn {u, v, cost} =>
        let
          fun upd (a, b) =
            case Array.sub (Array.sub (adj, a), b) of
              NONE => Array.update (Array.sub (adj, a), b, SOME cost)
            | SOME cur => if IntInf.< (cost, cur) then Array.update (Array.sub (adj, a), b, SOME cost) else ()
        in upd (u, v); upd (v, u) end) edges
      val used = Array.array (n, false)
      fun search () : IntInf.int option =
        let
          fun firstFree u =
            if u >= n then ~1
            else if Array.sub (used, u) then firstFree (u + 1)
            else u
          val u = firstFree 0
        in
          if u < 0 then SOME z0
          else
            let
              val () = Array.update (used, u, true)
              fun tryV (v, bestOpt) =
                if v >= n then bestOpt
                else if Array.sub (used, v) then tryV (v + 1, bestOpt)
                else
                  case Array.sub (Array.sub (adj, u), v) of
                    NONE => tryV (v + 1, bestOpt)
                  | SOME c =>
                      let
                        val () = Array.update (used, v, true)
                        val subOpt = search ()
                        val () = Array.update (used, v, false)
                        val nextBest =
                          case subOpt of
                            NONE => bestOpt
                          | SOME subC =>
                              let val tot = IntInf.+ (c, subC)
                              in
                                case bestOpt of
                                  NONE => SOME tot
                                | SOME b => SOME (IntInf.min (b, tot))
                              end
                      in
                        tryV (v + 1, nextBest)
                      end
              val ans = tryV (u + 1, NONE)
              val () = Array.update (used, u, false)
            in
              ans
            end
        end
    in
      if n mod 2 = 1 then NONE else search ()
    end

  fun testMinCostPerfectMatching () =
    let
      (* Non-bipartite 6-vertex graph with two triangles bridged + negative/positive weights *)
      val g6Edges = Vector.fromList [
        {u = 0, v = 1, cost = z 1},
        {u = 1, v = 2, cost = z 1},
        {u = 2, v = 0, cost = z 1},
        {u = 3, v = 4, cost = z 1},
        {u = 4, v = 5, cost = z 1},
        {u = 5, v = 3, cost = z 1},
        {u = 2, v = 3, cost = z 10},
        {u = 0, v = 4, cost = z 20},
        {u = 1, v = 5, cost = z 5}
      ]
      val r6 = GraphMatchInt.minCostPerfectMatching lim {nodeCount = 6, edges = g6Edges}
      val bf6 = bruteMinPm (6, g6Edges)

      (* Nested-blossom 10-vertex non-bipartite weighted Petersen graph *)
      val petEdges = Vector.fromList [
        {u = 0, v = 1, cost = z 3},  {u = 1, v = 2, cost = z 12},
        {u = 2, v = 3, cost = z 4},  {u = 3, v = 4, cost = z 15},
        {u = 4, v = 0, cost = z 2},
        {u = 5, v = 7, cost = z 8},  {u = 7, v = 9, cost = z 1},
        {u = 9, v = 6, cost = z 6},  {u = 6, v = 8, cost = z 5},
        {u = 8, v = 5, cost = z 9},
        {u = 0, v = 5, cost = z 7},  {u = 1, v = 6, cost = z 2},
        {u = 2, v = 7, cost = z 11}, {u = 3, v = 8, cost = z 3},
        {u = 4, v = 9, cost = z 10}
      ]
      val rPet = GraphMatchInt.minCostPerfectMatching lim {nodeCount = 10, edges = petEdges}
      val bfPet = bruteMinPm (10, petEdges)

      (* Huge > 2^100 negative and positive weights on non-bipartite K_4 *)
      val big = IntInf.pow (z 2, 108)
      val k4Big = Vector.fromList [
        {u = 0, v = 1, cost = IntInf.+ (big, z 5)},
        {u = 2, v = 3, cost = IntInf.+ (big, z 7)},
        {u = 0, v = 2, cost = IntInf.~ big},
        {u = 1, v = 3, cost = z 19},
        {u = 0, v = 3, cost = z 100},
        {u = 1, v = 2, cost = z 200}
      ]
      val rK4Big = GraphMatchInt.minCostPerfectMatching lim {nodeCount = 4, edges = k4Big}
      val expK4Big = IntInf.+ (IntInf.~ big, z 19)

      (* Infeasible cases: odd n, star K_{1,3}, disconnected K_3 + K_3 *)
      val rOdd = GraphMatchInt.minCostPerfectMatching lim {
        nodeCount = 3,
        edges = Vector.fromList [{u = 0, v = 1, cost = z 1}, {u = 1, v = 2, cost = z 1}, {u = 2, v = 0, cost = z 1}]
      }
      val rStar = GraphMatchInt.minCostPerfectMatching lim {
        nodeCount = 4,
        edges = Vector.fromList [{u = 0, v = 1, cost = z 1}, {u = 0, v = 2, cost = z 1}, {u = 0, v = 3, cost = z 1}]
      }
      val rTwoTri = GraphMatchInt.minCostPerfectMatching lim {
        nodeCount = 6,
        edges = Vector.fromList [
          {u = 0, v = 1, cost = z 1}, {u = 1, v = 2, cost = z 1}, {u = 2, v = 0, cost = z 1},
          {u = 3, v = 4, cost = z 1}, {u = 4, v = 5, cost = z 1}, {u = 5, v = 3, cost = z 1}
        ]
      }

      (* 15 random 8-vertex non-bipartite graphs verified against brute-force oracle *)
      fun runRandPm (0, _) = true
        | runRandPm (k, s0) =
            let
              val n = 8
              val (s1, m) = rngRange (s0, 10, 24)
              fun mk (0, s, acc) = (s, Vector.fromList acc)
                | mk (r, s, acc) =
                    let
                      val (sa, u) = rngRange (s, 0, n - 1)
                      val (sb, off) = rngRange (sa, 1, n - 1)
                      val v = (u + off) mod n
                      val (sc, c) = rngRange (sb, ~30, 30)
                    in
                      mk (r - 1, sc, {u = u, v = v, cost = z c} :: acc)
                    end
              val (s2, es) = mk (m, s1, [])
              val res = GraphMatchInt.minCostPerfectMatching lim {nodeCount = n, edges = es}
              val ok =
                case bruteMinPm (n, es) of
                  NONE => #status res = GraphMatchInt.Infeasible
                | SOME optC =>
                    verifyPmValid (n, es, res) andalso #totalCost res = optC
            in
              ok andalso runRandPm (k - 1, s2)
            end
    in
      check ("Two-triangle bridged non-bipartite graph matches brute-force oracle",
        verifyPmValid (6, g6Edges, r6) andalso SOME (#totalCost r6) = bf6);
      check ("Weighted Petersen graph (nested odd cycles) matches brute-force oracle",
        verifyPmValid (10, petEdges, rPet) andalso SOME (#totalCost rPet) = bfPet);
      check ("Huge 2^108 signed-cost K_4 perfect matching exact",
        verifyPmValid (4, k4Big, rK4Big) andalso #totalCost rK4Big = expK4Big);
      check ("Odd vertex count returns Infeasible",
        #status rOdd = GraphMatchInt.Infeasible);
      check ("Even star K_{1,3} without perfect matching returns Infeasible",
        #status rStar = GraphMatchInt.Infeasible);
      check ("Disconnected K_3 + K_3 returns Infeasible",
        #status rTwoTri = GraphMatchInt.Infeasible);
      check ("15 random 8-vertex non-bipartite graphs match brute-force oracle",
        runRandPm (15, 0w314159));
      check ("minCostPerfectMatching rejects self-loop",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphMatchInt.minCostPerfectMatching lim {
            nodeCount = 2,
            edges = Vector.fromList [{u = 0, v = 0, cost = z 1}]
          }))
    end

  (* ---- 5. GraphPath OR-Tools Extensions ---- *)

  fun testGraphPathExtensions () =
    let
      (* Weighted directed graph for bounded/bidir/multi Dijkstra *)
      val gDir = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = true},
          {src = 0, dst = 2, weight = 5.0, directed = true},
          {src = 1, dst = 2, weight = 1.0, directed = true},
          {src = 1, dst = 3, weight = 4.0, directed = true},
          {src = 2, dst = 3, weight = 1.0, directed = true},
          {src = 3, dst = 4, weight = 3.0, directed = true},
          {src = 4, dst = 5, weight = 2.0, directed = true},
          {src = 2, dst = 5, weight = 10.0, directed = true}
        ]
      }
      val vwDir = GraphCsr.fullView gDir
      val fullD = GraphPath.dijkstra (vwDir, 0)
      val bndD = GraphPath.boundedDijkstra (vwDir, 0, 4.5)
      val bndOk =
        let
          fun chk u =
            if u >= 6 then true
            else
              let
                val df = Vector.sub (#dist fullD, u)
                val db = Vector.sub (#dist bndD, u)
              in
                (if df <= 4.5 then approx (1.0e~12, db, df) else not (Real.isFinite db))
                andalso chk (u + 1)
              end
        in chk 0 end

      (* bidirDijkstra vs dijkstraPath across 15 random directed & undirected graphs *)
      fun checkBidirRandom (0, _) = true
        | checkBidirRandom (k, s0) =
            let
              val (s1, n) = rngRange (s0, 4, 12)
              val (s2, m) = rngRange (s1, 3, 30)
              val (s3, isUndir) = rngRange (s2, 0, 1)
              val dir = if isUndir = 0 then GraphCsr.Directed else GraphCsr.Undirected
              fun mk (0, s, acc) = (s, GraphCsr.fromEdges {direction = dir, nodeCount = n, edges = acc})
                | mk (r, s, acc) =
                    let
                      val (sa, u) = rngRange (s, 0, n - 1)
                      val (sb, v) = rngRange (sa, 0, n - 1)
                      val (sc, w) = rngRange (sb, 0, 25)
                    in
                      mk (r - 1, sc, {src = u, dst = v, weight = Real.fromInt w, directed = isUndir = 0} :: acc)
                    end
              val (s4, g) = mk (m, s3, [])
              val vw = GraphCsr.fullView g
              val (s5, src) = rngRange (s4, 0, n - 1)
              val (s6, dst) = rngRange (s5, 0, n - 1)
              val p1 = GraphPath.dijkstraPath (vw, src, dst)
              val p2 = GraphPath.bidirDijkstra (vw, src, dst)
              val ok =
                case (p1, p2) of
                  (NONE, NONE) => true
                | (SOME a, SOME b) =>
                    approx (1.0e~9, #cost a, #cost b)
                    andalso hd (#nodes b) = src
                    andalso List.last (#nodes b) = dst
                    andalso length (#nodes b) = length (#edges b) + 1
                | _ => false
            in
              ok andalso checkBidirRandom (k - 1, s6)
            end

      (* multiDijkstra vs min of individual dijkstras *)
      val mRes = GraphPath.multiDijkstra (vwDir, [(0, 1.5), (3, 0.5)])
      val d0 = #dist (GraphPath.dijkstra (vwDir, 0))
      val d3 = #dist (GraphPath.dijkstra (vwDir, 3))
      val multiOk =
        let
          fun chk u =
            if u >= 6 then true
            else
              let val exp = Real.min (1.5 + Vector.sub (d0, u), 0.5 + Vector.sub (d3, u))
              in approx (1.0e~12, Vector.sub (#dist mRes, u), exp) andalso chk (u + 1) end
        in chk 0 end

      (* dagConstrainedShortestPath:
         Path 0->1->3 has cost 2, resource 10 (too expensive in resource!)
         Path 0->2->3 has cost 5, resource 4 (feasible!)
         Path 0->1->2->3 has cost 4, resource 6 (feasible and optimal for maxResource = 6!) *)
      val rcDag = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true}, (* e0: res 3 *)
          {src = 1, dst = 3, weight = 1.0, directed = true}, (* e1: res 7 *)
          {src = 0, dst = 2, weight = 3.0, directed = true}, (* e2: res 2 *)
          {src = 2, dst = 3, weight = 2.0, directed = true}, (* e3: res 2 *)
          {src = 1, dst = 2, weight = 1.0, directed = true}  (* e4: res 1 *)
        ]
      }
      val rcResVec = Vector.fromList [3.0, 7.0, 2.0, 2.0, 1.0]
      val rc6 = GraphPath.dagConstrainedShortestPath {
        graph = GraphCsr.fullView rcDag, source = 0, sink = 3,
        resourceCost = rcResVec, maxResource = 6.0
      }
      val rc5 = GraphPath.dagConstrainedShortestPath {
        graph = GraphCsr.fullView rcDag, source = 0, sink = 3,
        resourceCost = rcResVec, maxResource = 5.0
      }
      val rc3 = GraphPath.dagConstrainedShortestPath {
        graph = GraphCsr.fullView rcDag, source = 0, sink = 3,
        resourceCost = rcResVec, maxResource = 3.0
      }

      (* dagConnectivity on 40-node DAG (tests multi-word bitset OR propagation!) *)
      val nBigDag = 40
      val bigDagEdges =
        List.tabulate (nBigDag - 1, fn i => (i, i + 1))
        @ [(0, 10), (5, 25), (12, 35)]
      val bigDag = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = nBigDag,
        edges = bigDagEdges
      }
      val conn = GraphPath.dagConnectivity (GraphCsr.fullView bigDag)
      val connOk =
        #reachable conn (0, 39)
        andalso #reachable conn (15, 15)
        andalso not (#reachable conn (20, 19))
        andalso #reachableCount conn 0 = 40
        andalso #reachableCount conn 39 = 1
        andalso #reachableCount conn 30 = 10

      (* Cyclic graph rejected by dagConstrainedShortestPath and dagConnectivity *)
      val cycG = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]
      })

      (* eulerianPath and eulerianTour (directed & undirected) *)
      val eDirTrailG = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed, nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 1), (1, 3)]
      })
      val eUndirTourG = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (2, 0)]
      })
      val k4Undir = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4,
        edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
      })
      val epDir = GraphPath.eulerianPath eDirTrailG
      val etDir = GraphPath.eulerianTour eDirTrailG
      val etUndir = GraphPath.eulerianTour eUndirTourG
      val epK4 = GraphPath.eulerianPath k4Undir
    in
      check ("boundedDijkstra settles exactly dist <= 4.5", bndOk);
      check ("boundedDijkstra rejects negative limit",
        raisesCode GraphError.InvalidArgument (fn () => GraphPath.boundedDijkstra (vwDir, 0, ~1.0)));
      check ("bidirDijkstra agrees with dijkstraPath on 15 random graphs",
        checkBidirRandom (15, 0w77777));
      check ("multiDijkstra matches exact min over weighted sources", multiOk);
      check ("dagConstrainedShortestPath maxResource=6 chooses 0->1->2->3 (cost 4)",
        case rc6 of SOME p => #nodes p = [0, 1, 2, 3] andalso approx (1.0e~12, #cost p, 4.0) | NONE => false);
      check ("dagConstrainedShortestPath maxResource=5 chooses 0->2->3 (cost 5)",
        case rc5 of SOME p => #nodes p = [0, 2, 3] andalso approx (1.0e~12, #cost p, 5.0) | NONE => false);
      check ("dagConstrainedShortestPath maxResource=3 returns NONE",
        not (Option.isSome rc3));
      check ("dagConnectivity 40-node multi-word bitset reachability & counts exact", connOk);
      check ("dagConstrainedShortestPath rejects cyclic graph with NotDag",
        raisesCode GraphError.NotDag (fn () =>
          GraphPath.dagConstrainedShortestPath {
            graph = cycG, source = 0, sink = 2,
            resourceCost = Vector.fromList [1.0, 1.0, 1.0], maxResource = 5.0
          }));
      check ("dagConnectivity rejects cyclic graph with NotDag",
        raisesCode GraphError.NotDag (fn () => GraphPath.dagConnectivity cycG));
      check ("eulerianPath finds open directed trail of 4 edges",
        case epDir of SOME {nodes, edges} => length edges = 4 andalso hd nodes = 0 andalso List.last nodes = 3 | NONE => false);
      check ("eulerianTour returns NONE on open-only directed trail",
        not (Option.isSome etDir));
      check ("eulerianTour finds closed undirected multigraph tour of 6 edges",
        case etUndir of SOME {nodes, edges} => length edges = 6 andalso hd nodes = List.last nodes | NONE => false);
      check ("eulerianPath returns NONE on K_4 (4 odd-degree vertices)",
        not (Option.isSome epK4))
    end

  val tests =
    Test.describe "graph/flow-match-int-and-path-ext"
      [Test.it "max-flow-and-min-cut-int" testMaxFlowAndMinCut,
       Test.it "min-cost-flow-int" testMinCostFlow,
       Test.it "linear-sum-assignment-int" testLinearSumAssignment,
       Test.it "min-cost-perfect-matching-int" testMinCostPerfectMatching,
       Test.it "graph-path-ortools-extensions" testGraphPathExtensions]
end

structure GraphFlowMatchIntTestsMain =
  Main (struct val name = "graph/flow-match-int-and-path-ext" val tests = GraphFlowMatchIntTests.tests end)
val () = GraphFlowMatchIntTestsMain.main ()
