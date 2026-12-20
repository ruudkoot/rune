(* libraries: test/unit graph collections random *)
(* Unit, differential, optimality-certificate, brute-force, and stack-safety tests
   for GraphPath MST (Kruskal/Prim/Boruvka), Edmonds arborescence, and Steiner 2-approx. *)
structure GraphTreeTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun verifyMstValidAndOptimal (vw : GraphCsr.view, res : GraphPath.mst_result) : bool =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val active = List.filter (fn u => GraphCsr.viewHasNode (uvw, u)) (List.tabulate (n, fn i => i))
      val activeCnt = length active
      val edges = #edges res
      val inMst = Array.array (m, false)
      val sumW = ref 0.0
      val adj = Array.array (n, ([] : (int * int) list))
      val validEdges =
        List.all (fn e =>
          if not (GraphCsr.viewHasEdge (uvw, e)) orelse Array.sub (inMst, e) then false
          else
            let
              val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
            in
              if u = v then false
              else
                (Array.update (inMst, e, true);
                 sumW := !sumW + GraphCsr.viewEdgeWeight (uvw, e);
                 Array.update (adj, u, (v, e) :: Array.sub (adj, u));
                 Array.update (adj, v, (u, e) :: Array.sub (adj, v));
                 true)
            end) edges
    in
      if not validEdges orelse not (approx (1.0e~9, !sumW, #totalWeight res)) then false
      else if length edges <> activeCnt - #components res then false
      else
        (* Verify no cycles and component count matches WCC *)
        let
          val wcc = GraphTraverse.wcc uvw
          val wccCnt =
            let
              val seen = Array.array (n, false)
              val c = ref 0
              val () = List.app (fn u =>
                let val cid = Vector.sub (#componentOf wcc, u)
                in if cid >= 0 andalso not (Array.sub (seen, cid)) then (Array.update (seen, cid, true); c := !c + 1) else () end) active
            in !c end
        in
          if wccCnt <> #components res then false
          else
            (* Cut property: deleting each MST edge e splits its component into S and T,
               and no graph edge crossing S-T has weight < weight(e) *)
            List.all (fn eDel =>
              let
                val (u0, v0) = GraphCsr.viewEdgeEndpoints (uvw, eDel)
                val wDel = GraphCsr.viewEdgeWeight (uvw, eDel)
                val sideU = Array.array (n, false)
                val q = DynArray.new (n, 0)
                val () = (Array.update (sideU, u0, true); DynArray.push (q, u0))
                fun bfs i =
                  if i >= DynArray.length q then ()
                  else
                    let val u = DynArray.sub (q, i)
                    in
                      List.app (fn (v, e) =>
                        if e <> eDel andalso not (Array.sub (sideU, v)) then
                          (Array.update (sideU, v, true); DynArray.push (q, v))
                        else ()) (Array.sub (adj, u));
                      bfs (i + 1)
                    end
                val () = bfs 0
              in
                if Array.sub (sideU, v0) then false (* cycle! *)
                else
                  let
                    fun chkAll e =
                      if e >= m then true
                      else if GraphCsr.viewHasEdge (uvw, e) then
                        let val (a, b) = GraphCsr.viewEdgeEndpoints (uvw, e)
                        in
                          if Array.sub (sideU, a) <> Array.sub (sideU, b)
                             andalso (Array.sub (sideU, a) orelse Array.sub (sideU, b))
                          then
                            (* Check if a and b are in the same MST component as u0/v0 *)
                            let val ca = Vector.sub (#componentOf wcc, a)
                                val cu = Vector.sub (#componentOf wcc, u0)
                            in
                              if ca = cu andalso GraphCsr.viewEdgeWeight (uvw, e) < wDel - 1.0e~9 then false
                              else chkAll (e + 1)
                            end
                          else chkAll (e + 1)
                        end
                      else chkAll (e + 1)
                  in chkAll 0 end
              end) edges
        end
    end

  fun testMstAlgorithms () =
    let
      fun runBatch (0, _) = true
        | runBatch (k, g0) =
            let
              val (n, g1) = Random.int (1, 16) g0
              val (m, g2) = Random.int (0, 45) g1
              fun mk (g, 0, acc) =
                    (GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = n, edges = acc}, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (w, gc) = Random.int (~5, 15) gb
                    in
                      mk (gc, r - 1, {src = u, dst = v, weight = Real.fromInt w, directed = false} :: acc)
                    end
              val (csr, g3) = mk (g2, m, [])
              val (filterFlag, g4) = Random.bool g3
              val vw =
                if filterFlag andalso n >= 3 then
                  GraphCsr.filterNodes (fn u => u <> 0) (GraphCsr.fullView csr)
                else GraphCsr.fullView csr
              val rK = GraphPath.mstKruskal vw
              val rP = GraphPath.mstPrim vw
              val rB = GraphPath.mstBoruvka vw
              val okEq =
                #components rK = #components rP andalso #components rP = #components rB andalso
                approx (1.0e~9, #totalWeight rK, #totalWeight rP) andalso
                approx (1.0e~9, #totalWeight rP, #totalWeight rB)
              val okCert =
                verifyMstValidAndOptimal (vw, rK) andalso
                verifyMstValidAndOptimal (vw, rP) andalso
                verifyMstValidAndOptimal (vw, rB)
            in
              okEq andalso okCert andalso runBatch (k - 1, g4)
            end

      val bigN = 20000
      val bigG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = bigN,
        edges = List.tabulate (bigN - 1, fn i => (i, i + 1))
      }
      val bvw = GraphCsr.fullView bigG
      val bK = GraphPath.mstKruskal bvw
      val bP = GraphPath.mstPrim bvw
      val bB = GraphPath.mstBoruvka bvw
    in
      check ("Kruskal/Prim/Boruvka match & satisfy cut property on 40 random graphs",
        runBatch (40, Random.fromSeed 0w2026));
      check ("20k path MST stack-safety (Kruskal/Prim/Boruvka)",
        approx (1.0e~9, #totalWeight bK, 19999.0) andalso
        approx (1.0e~9, #totalWeight bP, 19999.0) andalso
        approx (1.0e~9, #totalWeight bB, 19999.0))
    end

  fun verifyArborescence (vw : GraphCsr.view, root : int, res : GraphPath.arborescence_result) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val active = List.filter (fn u => GraphCsr.viewHasNode (vw, u)) (List.tabulate (n, fn i => i))
      val activeCnt = length active
      val edges = #edges res
      val inDeg = Array.array (n, 0)
      val adj = Array.array (n, [])
      val sumW = ref 0.0
      val okEdges =
        List.all (fn e =>
          if not (GraphCsr.viewHasEdge (vw, e)) then false
          else
            let
              val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
              val w = GraphCsr.viewEdgeWeight (vw, e)
            in
              sumW := !sumW + w;
              (* Note: undirected edges could go either direction; determine direction from parentEdge *)
              if Vector.sub (#parentEdge res, v) = SOME e then
                (Array.update (inDeg, v, Array.sub (inDeg, v) + 1);
                 Array.update (adj, u, v :: Array.sub (adj, u));
                 true)
              else if not (GraphCsr.viewEdgeDirected (vw, e))
                      andalso Vector.sub (#parentEdge res, u) = SOME e then
                (Array.update (inDeg, u, Array.sub (inDeg, u) + 1);
                 Array.update (adj, v, u :: Array.sub (adj, v));
                 true)
              else false
            end) edges
    in
      if not okEdges orelse not (approx (1.0e~9, !sumW, #totalWeight res)) then false
      else if length edges <> activeCnt - 1 then false
      else if Array.sub (inDeg, root) <> 0 then false
      else
        let
          val vis = Array.array (n, false)
          val q = DynArray.new (n, 0)
          val () = (Array.update (vis, root, true); DynArray.push (q, root))
          fun bfs i =
            if i >= DynArray.length q then ()
            else
              let val u = DynArray.sub (q, i)
              in
                List.app (fn v =>
                  if not (Array.sub (vis, v)) then
                    (Array.update (vis, v, true); DynArray.push (q, v))
                  else ()) (Array.sub (adj, u));
                bfs (i + 1)
              end
          val () = bfs 0
        in
          DynArray.length q = activeCnt andalso
          List.all (fn u => u = root orelse Array.sub (inDeg, u) = 1) active
        end
    end

  fun bruteMinArborescence (vw : GraphCsr.view, root : int) : real option =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      (* For each non-root node v, collect incoming directed options (u, w) *)
      val inOpts = Array.tabulate (n, fn v =>
        if v = root then []
        else
          let
            val acc = ref []
            val () =
              let
                fun scan e =
                  if e >= m then ()
                  else
                    (if GraphCsr.viewHasEdge (vw, e) then
                       let
                         val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
                         val w = GraphCsr.viewEdgeWeight (vw, e)
                         val isD = GraphCsr.viewEdgeDirected (vw, e)
                       in
                         if b = v andalso a <> v then acc := (a, w) :: !acc
                         else if not isD andalso a = v andalso b <> v then acc := (b, w) :: !acc
                         else ()
                       end
                     else ();
                     scan (e + 1))
              in scan 0 end
          in !acc end)
      val chosenParent = Array.array (n, ~1)
      val bestRef = ref NONE

      fun isAcyclicReach () =
        let
          val adj = Array.array (n, [])
          val () =
            let
              fun add v =
                if v >= n then ()
                else (if v <> root then
                        let val p = Array.sub (chosenParent, v)
                        in Array.update (adj, p, v :: Array.sub (adj, p)) end
                      else ();
                      add (v + 1))
            in add 0 end
          val vis = Array.array (n, false)
          val q = DynArray.new (n, 0)
          val () = (Array.update (vis, root, true); DynArray.push (q, root))
          fun bfs i =
            if i >= DynArray.length q then ()
            else
              let val u = DynArray.sub (q, i)
              in
                List.app (fn v =>
                  if not (Array.sub (vis, v)) then
                    (Array.update (vis, v, true); DynArray.push (q, v))
                  else ()) (Array.sub (adj, u));
                bfs (i + 1)
              end
          val () = bfs 0
        in
          DynArray.length q = n
        end

      fun search (v, accW) =
        if v >= n then
          if isAcyclicReach () then
            (case !bestRef of
               NONE => bestRef := SOME accW
             | SOME bw => if accW < bw then bestRef := SOME accW else ())
          else ()
        else if v = root then search (v + 1, accW)
        else
          List.app (fn (u, w) =>
            (Array.update (chosenParent, v, u);
             search (v + 1, accW + w))) (Array.sub (inOpts, v))
    in
      search (0, 0.0);
      !bestRef
    end

  fun testEdmondsArborescence () =
    let
      (* Classic nested-cycle contraction case:
         Cycle 1-2-3 (cost 1 each) inside super-cycle {1,2,3}-{4,5} *)
      val nestedG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 10.0, directed = true},
          {src = 0, dst = 4, weight = 9.0, directed = true},
          {src = 1, dst = 2, weight = 1.0, directed = true},
          {src = 2, dst = 3, weight = 1.0, directed = true},
          {src = 3, dst = 1, weight = 1.0, directed = true},
          {src = 3, dst = 4, weight = 2.0, directed = true},
          {src = 4, dst = 5, weight = 1.0, directed = true},
          {src = 5, dst = 1, weight = 2.0, directed = true},
          {src = 5, dst = 2, weight = 8.0, directed = true}
        ]
      }
      val nvw = GraphCsr.fullView nestedG
      val resNested = GraphPath.edmondsArborescence (nvw, 0)
      val bruteNested = bruteMinArborescence (nvw, 0)

      fun checkRandomDigraphs (0, _) = true
        | checkRandomDigraphs (k, g0) =
            let
              val (n, g1) = Random.int (2, 5) g0
              val (m, g2) = Random.int (1, 11) g1
              fun mk (g, 0, acc) =
                    (GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = n, edges = acc}, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (w, gc) = Random.int (~2, 9) gb
                    in
                      mk (gc, r - 1, {src = u, dst = v, weight = Real.fromInt w, directed = true} :: acc)
                    end
              val (csr, g3) = mk (g2, m, [])
              val vw = GraphCsr.fullView csr
              val (rt, g4) = Random.int (0, n - 1) g3
              val rEd = GraphPath.edmondsArborescence (vw, rt)
              val rBr = bruteMinArborescence (vw, rt)
              val ok =
                case (rEd, rBr) of
                  (NONE, NONE) => true
                | (SOME re, SOME wb) =>
                    verifyArborescence (vw, rt, re) andalso approx (1.0e~9, #totalWeight re, wb)
                | _ => false
            in
              ok andalso checkRandomDigraphs (k - 1, g4)
            end

      (* 10k-node path+cycle stack-safety for Edmonds arborescence *)
      val bigN = 10000
      val bigEs =
        List.tabulate (bigN - 1, fn i => {src = i, dst = i + 1, weight = 1.0, directed = true}) @
        [{src = bigN - 1, dst = 1, weight = 0.0, directed = true}]
      val bigArb = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = bigN, edges = bigEs}
      val rBig = GraphPath.edmondsArborescence (GraphCsr.fullView bigArb, 0)
    in
      check ("nested-cycle arborescence matches brute-force exact optimum",
        case (resNested, bruteNested) of
          (SOME r, SOME w) => verifyArborescence (nvw, 0, r) andalso approx (1.0e~9, #totalWeight r, w)
        | _ => false);
      check ("edmondsArborescence matches brute-force on 40 random digraphs",
        checkRandomDigraphs (40, Random.fromSeed 0w314));
      check ("10k-node cycle arborescence iterative stack-safety",
        case rBig of
          SOME r => verifyArborescence (GraphCsr.fullView bigArb, 0, r)
                    andalso approx (1.0e~9, #totalWeight r, 9999.0)
        | NONE => false)
    end

  fun bruteSteinerOpt (vw : GraphCsr.view, terminals : int list) : real option =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val best = ref NONE
      val isTerm = Array.array (n, false)
      val () = List.app (fn t => Array.update (isTerm, t, true)) terminals
      val chosen = Array.array (m, false)
      fun checkSol () =
        let
          val adj = Array.array (n, [])
          val sumW = ref 0.0
          val () =
            let
              fun addE e =
                if e >= m then ()
                else (if Array.sub (chosen, e) then
                        let val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                        in
                          sumW := !sumW + GraphCsr.viewEdgeWeight (uvw, e);
                          Array.update (adj, u, v :: Array.sub (adj, u));
                          Array.update (adj, v, u :: Array.sub (adj, v))
                        end
                      else ();
                      addE (e + 1))
            in addE 0 end
          val vis = Array.array (n, false)
          val q = DynArray.new (n, 0)
          val () = (Array.update (vis, hd terminals, true); DynArray.push (q, hd terminals))
          fun bfs i =
            if i >= DynArray.length q then ()
            else
              let val u = DynArray.sub (q, i)
              in
                List.app (fn v =>
                  if not (Array.sub (vis, v)) then
                    (Array.update (vis, v, true); DynArray.push (q, v))
                  else ()) (Array.sub (adj, u));
                bfs (i + 1)
              end
          val () = bfs 0
          val ok = List.all (fn t => Array.sub (vis, t)) terminals
        in
          if ok then
            case !best of
              NONE => best := SOME (!sumW)
            | SOME bw => if !sumW < bw then best := SOME (!sumW) else ()
          else ()
        end
      fun dfs e =
        if e >= m then checkSol ()
        else
          (dfs (e + 1);
           if GraphCsr.viewHasEdge (uvw, e) then
             (Array.update (chosen, e, true); dfs (e + 1); Array.update (chosen, e, false))
           else ())
    in
      dfs 0;
      !best
    end

  fun testSteinerTree () =
    let
      (* Classic 2-approx example: cycle 0-1-2-3 with weights, plus Steiner hub 4 *)
      val g = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 5,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = false},
          {src = 1, dst = 2, weight = 2.0, directed = false},
          {src = 2, dst = 3, weight = 2.0, directed = false},
          {src = 3, dst = 0, weight = 2.0, directed = false},
          {src = 0, dst = 4, weight = 1.0, directed = false},
          {src = 1, dst = 4, weight = 1.0, directed = false},
          {src = 2, dst = 4, weight = 1.0, directed = false},
          {src = 3, dst = 4, weight = 1.0, directed = false}
        ]
      }
      val vw = GraphCsr.fullView g
      val terms = [0, 1, 2, 3]
      val res = GraphPath.steinerTree2Approx (vw, terms)
      val opt = bruteSteinerOpt (vw, terms)

      (* Disconnected graph test *)
      val disc = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (2, 3)]
      }

      fun checkRandSteiner (0, _) = true
        | checkRandSteiner (k, g0) =
            let
              val (n, g1) = Random.int (4, 6) g0
              val (m, g2) = Random.int (4, 9) g1
              fun mk (g, 0, acc) =
                    (GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = n, edges = acc}, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (w, gc) = Random.int (1, 10) gb
                    in mk (gc, r - 1, {src = u, dst = v, weight = Real.fromInt w, directed = false} :: acc) end
              val (csr, g3) = mk (g2, m, [])
              val rvw = GraphCsr.fullView csr
              val ts = [0, 1, n - 1]
              val rSt = GraphPath.steinerTree2Approx (rvw, ts)
              val rOp = bruteSteinerOpt (rvw, ts)
            in
              (case (rSt, rOp) of
                 (NONE, NONE) => true
               | (SOME s, SOME oW) =>
                   length (#edges s) = length (#nodes s) - 1 andalso
                   #totalWeight s <= 2.0 * oW + 1.0e~9 andalso
                   #totalWeight s >= oW - 1.0e~9
               | _ => false) andalso checkRandSteiner (k - 1, g3)
            end
    in
      check ("steinerTree2Approx on hub graph <= 2*OPT",
        case (res, opt) of
          (SOME s, SOME oW) =>
            #totalWeight s >= oW - 1.0e~9 andalso #totalWeight s <= 2.0 * oW + 1.0e~9
            andalso length (#edges s) = length (#nodes s) - 1
        | _ => false);
      check ("steinerTree2Approx returns NONE when terminals disconnected",
        not (Option.isSome (GraphPath.steinerTree2Approx (GraphCsr.fullView disc, [0, 3]))));
      check ("steinerTree2Approx satisfies 2-approx bound vs brute-force on 20 graphs",
        checkRandSteiner (20, Random.fromSeed 0w888))
    end

  val tests =
    Test.describe "graph/trees"
      [Test.it "mst-kruskal-prim-boruvka" testMstAlgorithms,
       Test.it "edmonds-arborescence" testEdmondsArborescence,
       Test.it "steiner-tree-2approx" testSteinerTree]
end

structure GraphTreeTestsMain =
  Main (struct val name = "graph/trees" val tests = GraphTreeTests.tests end)
val () = GraphTreeTestsMain.main ()
