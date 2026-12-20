(* libraries: test/unit graph collections random *)
(* Unit, naive O(V^2)-oracle differential, and 100k-node iterative tests for
   Lengauer-Tarjan dominators, dominance frontiers, and dominator-tree LCA. *)
structure GraphDominatorsTests =
struct
  val check = Expect.that

  fun sortUnique xs = ListSort.sortUnique Int.compare xs

  (* Independent naive O(V^2) definition oracle:
     `u` dominates `v` iff `v` is reachable from `root`, and either `u = root` or
     deleting `u` makes `v` unreachable from `root`. *)
  fun naiveDominatorsOracle (vw : GraphCsr.view, root : int) =
    let
      val n = GraphCsr.viewNodeCount vw
      fun reachableWithout (banned : int) : bool array =
        let
          val vis = Array.array (n, false)
          val q = DynArray.new (n, 0)
          val () =
            if root <> banned andalso GraphCsr.viewHasNode (vw, root) then
              (Array.update (vis, root, true); DynArray.push (q, root))
            else ()
          fun bfs i =
            if i >= DynArray.length q then ()
            else
              let val u = DynArray.sub (q, i)
              in
                GraphCsr.viewFoldOut (fn (v, _, ()) =>
                  if v <> banned andalso not (Array.sub (vis, v)) then
                    (Array.update (vis, v, true); DynArray.push (q, v))
                  else ()) () (vw, u);
                bfs (i + 1)
              end
        in
          bfs 0;
          vis
        end

      val reach = reachableWithout ~1
      (* dom[u, v] = true iff u dominates v *)
      val domMatrix = Array.tabulate (n, fn u =>
        if not (Array.sub (reach, u)) then Array.array (n, false)
        else
          let val withoutU = reachableWithout u
          in
            Array.tabulate (n, fn v =>
              Array.sub (reach, v) andalso (u = v orelse not (Array.sub (withoutU, v))))
          end)

      fun doms (u, v) = Array.sub (Array.sub (domMatrix, u), v)

      val idom = Vector.tabulate (n, fn v =>
        if not (Array.sub (reach, v)) orelse v = root then NONE
        else
          let
            val strictDoms = List.filter (fn u => u <> v andalso doms (u, v))
              (List.tabulate (n, fn i => i))
            val best = List.find (fn u =>
              List.all (fn w => w = u orelse doms (w, u)) strictDoms) strictDoms
          in
            best
          end)

      val df = Vector.tabulate (uMax n, fn _ => [])
      val dfArr = Array.array (n, [])
      val () =
        let
          fun scanY y =
            if y >= n then ()
            else
              (if Array.sub (reach, y) then
                 GraphCsr.viewFoldIn (fn (p, _, ()) =>
                   if Array.sub (reach, p) then
                     let
                       fun checkX x =
                         if x >= n then ()
                         else
                           (if doms (x, p) andalso not (doms (x, y) andalso x <> y) then
                              Array.update (dfArr, x, y :: Array.sub (dfArr, x))
                            else ();
                            checkX (x + 1))
                     in
                       checkX 0
                     end
                   else ()) () (vw, y)
               else ();
               scanY (y + 1))
        in
          scanY 0
        end
      val dfVec = Vector.tabulate (n, fn u => sortUnique (Array.sub (dfArr, u)))
    in
      (reach, domMatrix, idom, dfVec)
    end
  and uMax n = n

  fun verifyAgainstOracle (vw : GraphCsr.view, root : int) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val dt = GraphTraverse.dominators (vw, root)
      val (reach, domMatrix, expIdom, expDf) = naiveDominatorsOracle (vw, root)
      fun checkAll u =
        if u >= n then true
        else
          Vector.sub (#reachable dt, u) = Array.sub (reach, u)
          andalso Vector.sub (#idom dt, u) = Vector.sub (expIdom, u)
          andalso Vector.sub (#frontier dt, u) = Vector.sub (expDf, u)
          andalso
          let
            fun checkV v =
              if v >= n then true
              else
                GraphTraverse.dominates (dt, u, v) = Array.sub (Array.sub (domMatrix, u), v)
                andalso checkV (v + 1)
          in
            checkV 0
          end
          andalso checkAll (u + 1)
    in
      checkAll 0
    end

  fun testTextbookAndIrreducibleCfgs () =
    let
      (* Lengauer-Tarjan 1979 classic CFG example (13 nodes, irreducible + loops) *)
      (* Nodes 0=R, 1=A, 2=B, 3=C, 4=D, 5=E, 6=F, 7=G, 8=H, 9=I, 10=J, 11=K, 12=L *)
      val ltCfg = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 13,
        edges = [
          (0, 1), (0, 2), (0, 3),
          (1, 4),
          (2, 1), (2, 4), (2, 5),
          (3, 6), (3, 7),
          (4, 12),
          (5, 8),
          (6, 9),
          (7, 9), (7, 10),
          (8, 5), (8, 11),
          (9, 11),
          (10, 9),
          (11, 0), (11, 9),
          (12, 8)
        ]
      }
      (* Irreducible 2-entry loop + unreachable node 4 + self-loop on root 0 *)
      val irred = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [(0, 0), (0, 1), (0, 2), (1, 2), (2, 1), (1, 3), (2, 3), (4, 3)]
      }
      val dtLt = GraphTraverse.dominators (GraphCsr.fullView ltCfg, 0)
      val domLca = GraphTraverse.lcaFromDomTree dtLt
    in
      check ("Lengauer-Tarjan 13-node CFG matches naive O(V^2) idom, dominates, and DF",
        verifyAgainstOracle (GraphCsr.fullView ltCfg, 0));
      check ("Irreducible CFG with root self-loop & unreachable matches naive oracle",
        verifyAgainstOracle (GraphCsr.fullView irred, 0));
      check ("lcaFromDomTree on LT CFG: LCA(8, 12) = 0, LCA(6, 7) = 3",
        GraphTraverse.lcaQuery (domLca, 8, 12) = SOME 0 andalso
        GraphTraverse.lcaQuery (domLca, 6, 7) = SOME 3)
    end

  fun testRandomDigraphsVsOracle () =
    let
      fun run (_, 0) = true
        | run (gen, k) =
            let
              val (n, g1) = Random.int (2, 22) gen
              val (m, g2) = Random.int (n - 1, n * 3) g1
              fun mk (0, g, acc) = (acc, g)
                | mk (i, g, acc) =
                    let val (u, ga) = Random.int (0, n - 1) g
                        val (v, gb) = Random.int (0, n - 1) ga
                    in mk (i - 1, gb, (u, v) :: acc) end
              val (es, g3) = mk (m, g2, [])
              val csr = GraphCsr.fromEdgesUnweighted {
                direction = GraphCsr.Directed,
                nodeCount = n,
                edges = es
              }
              val (drop, g4) = Random.int (1, n - 1) g3
              val (useFilter, g5) = Random.bool g4
              val vw =
                if useFilter then GraphCsr.filterNodes (fn u => u <> drop) (GraphCsr.fullView csr)
                else GraphCsr.fullView csr
            in
              verifyAgainstOracle (vw, 0) andalso run (g5, k - 1)
            end
    in
      check ("80 random digraphs (incl. filtered views) match O(V^2) oracle for idom & DF",
        run (Random.fromSeed 0w987654321, 80))
    end

  fun test100kPathDominators () =
    let
      val n = 100000
      val m = n - 1
      val csr = GraphCsr.fromCsr {
        direction = GraphCsr.Directed,
        nodeCount = n,
        outPtr = Vector.tabulate (n + 1, fn i => if i = n then m else i),
        outDst = Vector.tabulate (m, fn i => i + 1),
        outEdge = Vector.tabulate (m, fn i => i),
        edgeSrc = Vector.tabulate (m, fn i => i),
        edgeDst = Vector.tabulate (m, fn i => i + 1),
        edgeWeights = NONE,
        edgeDirected = NONE
      }
      val dt = GraphTraverse.dominators (GraphCsr.fullView csr, 0)
    in
      check ("100k path dominators iterative: idom[0] = NONE, idom[99999] = SOME 99998",
        Vector.sub (#idom dt, 0) = NONE
        andalso Vector.sub (#idom dt, n - 1) = SOME (n - 2)
        andalso null (Vector.sub (#frontier dt, n - 1))
        andalso GraphTraverse.dominates (dt, 42, 99999))
    end

  val tests =
    Test.describe "graph/dominators"
      [Test.it "textbook-and-irreducible-cfgs" testTextbookAndIrreducibleCfgs,
       Test.it "random-digraphs-80-vs-oracle" testRandomDigraphsVsOracle,
       Test.it "100k-path-dominators" test100kPathDominators]
end

structure GraphDominatorsTestsMain =
  Main (struct val name = "graph/dominators" val tests = GraphDominatorsTests.tests end)
val () = GraphDominatorsTestsMain.main ()
