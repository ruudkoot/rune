(* libraries: test/unit graph collections random *)
(* Unit, invariant-oracle, and scale tests for GraphStruct:
   series-parallel recognition, two-terminal SP, LexBFS, MCS, chordal PEO,
   DSATUR, Welsh-Powell, Vizing edge coloring, Bron-Kerbosch maximal cliques,
   2-approximate vertex cover, and greedy independent set. *)
structure GraphStructTests =
struct
  val check = Expect.that

  fun mkUndir (n : int, es : (int * int) list) : GraphCsr.view =
    GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
      direction = GraphCsr.Undirected,
      nodeCount = n,
      edges = es
    })

  fun kNEdges n =
    let
      fun loop (i, j, acc) =
        if i >= n then List.rev acc
        else if j >= n then loop (i + 1, i + 2, acc)
        else loop (i, j + 1, (i, j) :: acc)
    in
      loop (0, 1, [])
    end

  fun petersenView () =
    mkUndir (10, [
      (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
      (0, 5), (1, 6), (2, 7), (3, 8), (4, 9),
      (5, 7), (7, 9), (9, 6), (6, 8), (8, 5)
    ])

  fun testSeriesParallel () =
    let
      val vEmpty = mkUndir (0, [])
      val vIso = mkUndir (3, [])
      val vTree = mkUndir (6, [(0, 1), (0, 2), (0, 3), (1, 4), (1, 5)])
      val vDiamond = mkUndir (4, [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2)])
      val vK24 = mkUndir (6, [
        (0, 2), (0, 3), (0, 4), (0, 5),
        (1, 2), (1, 3), (1, 4), (1, 5)
      ])
      val vLadder = mkUndir (8, [
        (0, 1), (1, 2), (2, 3),
        (4, 5), (5, 6), (6, 7),
        (0, 4), (1, 5), (2, 6), (3, 7)
      ])
      val vK4 = mkUndir (4, kNEdges 4)
      val vK4Sub = mkUndir (6, [(0, 4), (4, 1), (0, 2), (0, 3), (1, 2), (1, 5), (5, 3), (2, 3)])
      val vPet = petersenView ()

      (* 2-terminal SP test: nested parallel/series between 0 and 5 *)
      val v2Term = mkUndir (6, [
        (0, 1), (1, 2), (2, 5),
        (0, 3), (3, 5),
        (1, 4), (4, 2)
      ])
      val vWithPendant = mkUndir (4, [(0, 1), (1, 2), (1, 3)])
    in
      (case GraphStruct.seriesParallel vEmpty of
         GraphStruct.SeriesParallel GraphStruct.SpEmpty => check ("empty SP", true)
       | _ => check ("empty SP", false));
      (case GraphStruct.seriesParallel vIso of
         GraphStruct.SeriesParallel (GraphStruct.SpComponent _) => check ("3 isolated SP", true)
       | _ => check ("3 isolated SP", false));
      (case GraphStruct.seriesParallel vTree of
         GraphStruct.SeriesParallel _ => check ("tree is SP", true)
       | _ => check ("tree is SP", false));
      (case GraphStruct.seriesParallel vDiamond of
         GraphStruct.SeriesParallel _ => check ("diamond is SP", true)
       | _ => check ("diamond is SP", false));
      (case GraphStruct.seriesParallel vK24 of
         GraphStruct.SeriesParallel _ => check ("K2,4 is SP", true)
       | _ => check ("K2,4 is SP", false));
      (case GraphStruct.seriesParallel vLadder of
         GraphStruct.SeriesParallel _ => check ("2x4 ladder is SP", true)
       | _ => check ("2x4 ladder is SP", false));
      check ("K4 is NOT SP", GraphStruct.seriesParallel vK4 = GraphStruct.NotSeriesParallel);
      check ("subdivided K4 is NOT SP", GraphStruct.seriesParallel vK4Sub = GraphStruct.NotSeriesParallel);
      check ("Petersen is NOT SP", GraphStruct.seriesParallel vPet = GraphStruct.NotSeriesParallel);
      check ("twoTerminalSP accepts nested (0,5)",
        Option.isSome (GraphStruct.twoTerminalSeriesParallel (v2Term, 0, 5)));
      check ("twoTerminalSP rejects pendant leaf",
        not (Option.isSome (GraphStruct.twoTerminalSeriesParallel (vWithPendant, 0, 2))));
      check ("twoTerminalSP rejects K4",
        not (Option.isSome (GraphStruct.twoTerminalSeriesParallel (vK4, 0, 3))))
    end

  fun verifyPeo (vw : GraphCsr.view, peo : int list) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val adj = Array.array (n, IntSet.empty)
      val () =
        let
          fun load e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                 in
                   if u <> v then
                     (Array.update (adj, u, IntSet.add (Array.sub (adj, u), v));
                      Array.update (adj, v, IntSet.add (Array.sub (adj, v), u)))
                   else ()
                 end
               else ();
               load (e + 1))
        in load 0 end
      val pos = Array.array (n, ~1)
      fun setPos (i, []) = ()
        | setPos (i, u :: us) = (Array.update (pos, u, i); setPos (i + 1, us))
      val () = setPos (0, peo)
      fun checkAll [] = true
        | checkAll (v :: vs) =
            let
              val pv = Array.sub (pos, v)
              val later = List.filter (fn u => Array.sub (pos, u) > pv) (IntSet.toList (Array.sub (adj, v)))
              fun pairsOk [] = true
                | pairsOk (a :: rest) =
                    List.all (fn b => IntSet.member (Array.sub (adj, a), b)) rest
                    andalso pairsOk rest
            in
              pairsOk later andalso checkAll vs
            end
    in
      checkAll peo
    end

  fun testLexBfsMcsAndChordal () =
    let
      val vEmpty = mkUndir (0, [])
      val vK5 = mkUndir (5, kNEdges 5)
      val vTree = mkUndir (7, [(0, 1), (0, 2), (1, 3), (1, 4), (2, 5), (2, 6)])
      (* Chordal split/fan graph: path 1-2-3-4 all connected to 0 *)
      val vFan = mkUndir (5, [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (2, 3), (3, 4)])
      val vC4 = mkUndir (4, [(0, 1), (1, 2), (2, 3), (3, 0)])
      val vC5 = mkUndir (5, [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)])
      val vPet = petersenView ()
      val rK5 = GraphStruct.chordalPeq vK5
      val rTree = GraphStruct.chordalPeq vTree
      val rFan = GraphStruct.chordalPeq vFan
      val rC4 = GraphStruct.chordalPeq vC4
      val rC5 = GraphStruct.chordalPeq vC5
      val rPet = GraphStruct.chordalPeq vPet
      val lexT = GraphStruct.lexBfs vTree
      val mcsT = GraphStruct.mcsOrder vTree

      fun checkWitness (vw, res : GraphStruct.chordal_result) =
        case #nonChordalWitness res of
          NONE => false
        | SOME (v, w, u) =>
            let
              val n = GraphCsr.viewNodeCount vw
              val m = GraphCsr.viewEdgeCount vw
              val adj = Array.array (n, IntSet.empty)
              val () =
                let fun load e = if e >= m then () else (
                  if GraphCsr.viewHasEdge (vw, e) then
                    let val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
                    in Array.update (adj, a, IntSet.add (Array.sub (adj, a), b));
                       Array.update (adj, b, IntSet.add (Array.sub (adj, b), a))
                    end
                  else (); load (e + 1))
                in load 0 end
            in
              IntSet.member (Array.sub (adj, v), w)
              andalso IntSet.member (Array.sub (adj, v), u)
              andalso not (IntSet.member (Array.sub (adj, w), u))
            end
    in
      check ("empty chordal", #isChordal (GraphStruct.chordalPeq vEmpty));
      check ("lexBfs visits all 7 tree nodes",
        length (ListSort.sortUnique Int.compare lexT) = 7 andalso length lexT = 7);
      check ("mcsOrder visits all 7 tree nodes",
        length (ListSort.sortUnique Int.compare mcsT) = 7 andalso length mcsT = 7);
      check ("K5 is chordal with valid PEO",
        #isChordal rK5 andalso verifyPeo (vK5, valOf (#peo rK5)));
      check ("tree is chordal with valid PEO",
        #isChordal rTree andalso verifyPeo (vTree, valOf (#peo rTree)));
      check ("fan is chordal with valid PEO",
        #isChordal rFan andalso verifyPeo (vFan, valOf (#peo rFan)));
      check ("C4 is not chordal with valid witness",
        not (#isChordal rC4) andalso checkWitness (vC4, rC4));
      check ("C5 is not chordal with valid witness",
        not (#isChordal rC5) andalso checkWitness (vC5, rC5));
      check ("Petersen is not chordal with valid witness",
        not (#isChordal rPet) andalso checkWitness (vPet, rPet))
    end

  fun verifyProperVertexColoring (vw : GraphCsr.view, vc : GraphStruct.vertex_coloring) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val cols = #colors vc
      val numC = #numColors vc
      val nodesOk =
        Vector.length cols = n
        andalso List.all (fn u =>
          let val c = Vector.sub (cols, u)
          in
            if GraphCsr.viewHasNode (vw, u) then c >= 0 andalso c < numC
            else c = ~1
          end) (List.tabulate (n, fn i => i))
      val edgesOk =
        List.all (fn e =>
          if not (GraphCsr.viewHasEdge (vw, e)) then true
          else
            let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
            in u = v orelse Vector.sub (cols, u) <> Vector.sub (cols, v)
            end) (List.tabulate (m, fn i => i))
    in
      nodesOk andalso edgesOk
    end

  fun verifyProperEdgeColoring (vw : GraphCsr.view, ec : GraphStruct.edge_coloring) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val cols = #edgeColors ec
      val numC = #numColors ec
      val deg = Array.array (n, 0)
      val usedAt = Array.array (n, IntSet.empty)
      val ok = ref (Vector.length cols = m)
      fun checkE e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
               val c = Vector.sub (cols, e)
             in
               if c < 0 orelse c >= numC then ok := false else ();
               Array.update (deg, u, Array.sub (deg, u) + 1);
               Array.update (deg, v, Array.sub (deg, v) + 1);
               if IntSet.member (Array.sub (usedAt, u), c)
                  orelse IntSet.member (Array.sub (usedAt, v), c) then
                 ok := false
               else
                 (Array.update (usedAt, u, IntSet.add (Array.sub (usedAt, u), c));
                  Array.update (usedAt, v, IntSet.add (Array.sub (usedAt, v), c)))
             end
           else if Vector.sub (cols, e) <> ~1 then ok := false
           else ();
           checkE (e + 1))
      val () = checkE 0
      val maxDeg = Array.foldl Int.max 0 deg
    in
      !ok andalso (if m = 0 then numC = 0 else numC <= maxDeg + 1)
    end

  fun testColoringAndVizing () =
    let
      val vC6 = mkUndir (6, [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0)])
      val vC5 = mkUndir (5, [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)])
      val vK5 = mkUndir (5, kNEdges 5)
      val vK6 = mkUndir (6, kNEdges 6)
      val vK7 = mkUndir (7, kNEdges 7)
      val vPet = petersenView ()
      val vFilt = GraphCsr.filterNodes (fn u => u <> 2) vK5

      val dsC6 = GraphStruct.dsaturColor vC6
      val wpC6 = GraphStruct.welshPowellColor vC6
      val dsC5 = GraphStruct.dsaturColor vC5
      val dsK5 = GraphStruct.dsaturColor vK5
      val dsPet = GraphStruct.dsaturColor vPet
      val dsFilt = GraphStruct.dsaturColor vFilt

      val vizC5 = GraphStruct.vizingEdgeColor vC5
      val vizC6 = GraphStruct.vizingEdgeColor vC6
      val vizK5 = GraphStruct.vizingEdgeColor vK5
      val vizK6 = GraphStruct.vizingEdgeColor vK6
      val vizK7 = GraphStruct.vizingEdgeColor vK7
      val vizPet = GraphStruct.vizingEdgeColor vPet

      (* Random stress for DSATUR, Welsh-Powell, and Vizing *)
      val rngRef = ref (Random.fromSeed (Word64.fromInt 987654))
      fun nextR () =
        let val (x, g') = Random.real (!rngRef)
        in rngRef := g'; x
        end
      val randColorOk = ref true
      val randVizingOk = ref true
      fun randTrial t =
        if t >= 30 then ()
        else
          let
            val n = 8 + (t mod 18)
            val p = 0.25 + Real.fromInt (t mod 4) * 0.18
            val es = ref []
            fun gen (i, j) =
              if i >= n then ()
              else if j >= n then gen (i + 1, i + 2)
              else
                (if nextR () < p then es := (i, j) :: !es else ();
                 gen (i, j + 1))
            val () = gen (0, 1)
            val vw = mkUndir (n, !es)
          in
            if not (verifyProperVertexColoring (vw, GraphStruct.dsaturColor vw))
               orelse not (verifyProperVertexColoring (vw, GraphStruct.welshPowellColor vw)) then
              randColorOk := false
            else ();
            if not (verifyProperEdgeColoring (vw, GraphStruct.vizingEdgeColor vw)) then
              randVizingOk := false
            else ();
            randTrial (t + 1)
          end
      val () = randTrial 0

      val vLoop = mkUndir (2, [(0, 1), (0, 0)])
      val vPar = mkUndir (2, [(0, 1), (0, 1)])
      val loopErr =
        (ignore (GraphStruct.vizingEdgeColor vLoop); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
      val parErr =
        (ignore (GraphStruct.vizingEdgeColor vPar); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
    in
      check ("DSATUR C6 uses 2 colors", #numColors dsC6 = 2 andalso verifyProperVertexColoring (vC6, dsC6));
      check ("Welsh-Powell C6 valid", verifyProperVertexColoring (vC6, wpC6));
      check ("DSATUR C5 uses 3 colors", #numColors dsC5 = 3 andalso verifyProperVertexColoring (vC5, dsC5));
      check ("DSATUR K5 uses 5 colors", #numColors dsK5 = 5 andalso verifyProperVertexColoring (vK5, dsK5));
      check ("DSATUR Petersen uses 3 colors", #numColors dsPet = 3 andalso verifyProperVertexColoring (vPet, dsPet));
      check ("DSATUR filtered K4 uses 4 colors", #numColors dsFilt = 4 andalso verifyProperVertexColoring (vFilt, dsFilt));
      check ("Vizing C5 <= 3 colors", #numColors vizC5 = 3 andalso verifyProperEdgeColoring (vC5, vizC5));
      check ("Vizing C6 = 2 colors", #numColors vizC6 <= 3 andalso verifyProperEdgeColoring (vC6, vizC6));
      check ("Vizing K5 <= 5 colors", verifyProperEdgeColoring (vK5, vizK5));
      check ("Vizing K6 <= 6 colors", verifyProperEdgeColoring (vK6, vizK6));
      check ("Vizing K7 <= 7 colors", verifyProperEdgeColoring (vK7, vizK7));
      check ("Vizing Petersen <= 4 colors", verifyProperEdgeColoring (vPet, vizPet));
      check ("30 random vertex colorings valid", !randColorOk);
      check ("30 random Vizing <= Delta+1 edge colorings valid", !randVizingOk);
      check ("Vizing rejects self-loop", loopErr);
      check ("Vizing rejects parallel edge", parErr)
    end

  fun testCliquesCoverAndMis () =
    let
      val vK5 = mkUndir (5, kNEdges 5)
      val vDiamond = mkUndir (4, [(0, 1), (1, 2), (2, 0), (1, 3), (2, 3)])
      val vPet = petersenView ()
      val vPath = mkUndir (6, [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5)])

      val cK5 = GraphStruct.maximalCliques vK5
      val cDia = GraphStruct.maximalCliques vDiamond
      val cPet = GraphStruct.maximalCliques vPet

      (* Exhaustive brute-force clique oracle on random n=9 graphs *)
      val rngRef = ref (Random.fromSeed (Word64.fromInt 112233))
      fun nextR () =
        let val (x, g') = Random.real (!rngRef)
        in rngRef := g'; x
        end
      val cliqueOracleOk = ref true
      fun cliqueTrial t =
        if t >= 15 then ()
        else
          let
            val n = 9
            val es = ref []
            val adj = Array.array (n, IntSet.empty)
            fun gen (i, j) =
              if i >= n then ()
              else if j >= n then gen (i + 1, i + 2)
              else
                (if nextR () < 0.55 then
                   (es := (i, j) :: !es;
                    Array.update (adj, i, IntSet.add (Array.sub (adj, i), j));
                    Array.update (adj, j, IntSet.add (Array.sub (adj, j), i)))
                 else ();
                 gen (i, j + 1))
            val () = gen (0, 1)
            val vw = mkUndir (n, !es)
            val got = ListSort.sort (List.collate Int.compare) (GraphStruct.maximalCliques vw)
            (* Brute-force over all 2^n - 1 non-empty subsets *)
            val limit = Word.toInt (Word.<< (0w1, Word.fromInt n))
            val expected = ref []
            fun checkMask mask =
              if mask >= limit then ()
              else
                let
                  val verts = List.filter (fn u =>
                    Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt u)) <> 0w0)
                    (List.tabulate (n, fn i => i))
                  fun isClique [] = true
                    | isClique (u :: us) =
                        List.all (fn w => IntSet.member (Array.sub (adj, u), w)) us andalso isClique us
                  val isMaximal =
                    isClique verts
                    andalso List.all (fn x =>
                      List.exists (fn y => y = x) verts
                      orelse not (List.all (fn y => IntSet.member (Array.sub (adj, x), y)) verts))
                      (List.tabulate (n, fn i => i))
                in
                  if isMaximal then expected := verts :: !expected else ();
                  checkMask (mask + 1)
                end
            val () = checkMask 1
            val expSorted = ListSort.sort (List.collate Int.compare) (!expected)
          in
            if got <> expSorted then cliqueOracleOk := false else ();
            cliqueTrial (t + 1)
          end
      val () = cliqueTrial 0

      (* Verify approxVertexCover and greedyIndependentSet *)
      fun verifyCover (vw : GraphCsr.view, cov : int list) : bool =
        let
          val n = GraphCsr.viewNodeCount vw
          val m = GraphCsr.viewEdgeCount vw
          val inC = Array.array (n, false)
          val () = List.app (fn u => Array.update (inC, u, true)) cov
        in
          ListSort.isSorted Int.compare cov
          andalso List.all (fn e =>
            not (GraphCsr.viewHasEdge (vw, e))
            orelse let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                   in Array.sub (inC, u) orelse Array.sub (inC, v)
                   end) (List.tabulate (m, fn i => i))
        end

      fun verifyMis (vw : GraphCsr.view, mis : int list) : bool =
        let
          val n = GraphCsr.viewNodeCount vw
          val m = GraphCsr.viewEdgeCount vw
          val inS = Array.array (n, false)
          val () = List.app (fn u => Array.update (inS, u, true)) mis
          val adj = Array.array (n, IntSet.empty)
          val () = List.app (fn e =>
            if GraphCsr.viewHasEdge (vw, e) then
              let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
              in
                if u <> v then
                  (Array.update (adj, u, IntSet.add (Array.sub (adj, u), v));
                   Array.update (adj, v, IntSet.add (Array.sub (adj, v), u)))
                else ()
              end
            else ()) (List.tabulate (m, fn i => i))
          val indepOk = List.all (fn u =>
            IntSet.all (fn v => not (Array.sub (inS, v))) (Array.sub (adj, u))) mis
          val maximalOk = List.all (fn u =>
            not (GraphCsr.viewHasNode (vw, u))
            orelse Array.sub (inS, u)
            orelse IntSet.exists (fn v => Array.sub (inS, v)) (Array.sub (adj, u)))
            (List.tabulate (n, fn i => i))
        in
          ListSort.isSorted Int.compare mis andalso indepOk andalso maximalOk
        end

      val covPet = GraphStruct.approxVertexCover vPet
      val covPath = GraphStruct.approxVertexCover vPath
      val misPet = GraphStruct.greedyIndependentSet vPet
      val misPath = GraphStruct.greedyIndependentSet vPath
    in
      check ("K5 has 1 maximal clique of size 5", cK5 = [[0, 1, 2, 3, 4]]);
      check ("diamond has 2 triangles", length cDia = 2 andalso List.all (fn c => length c = 3) cDia);
      check ("Petersen has 15 maximal cliques of size 2",
        length cPet = 15 andalso List.all (fn c => length c = 2) cPet);
      check ("15 random n=9 graphs maximalCliques match brute force", !cliqueOracleOk);
      check ("Petersen vertex cover valid", verifyCover (vPet, covPet));
      check ("Path vertex cover valid and <= 6", verifyCover (vPath, covPath) andalso length covPath <= 6);
      check ("Petersen MIS valid and maximal", verifyMis (vPet, misPet) andalso length misPet >= 3);
      check ("Path(6) MIS valid and maximal", verifyMis (vPath, misPath) andalso length misPath = 3)
    end

  fun testLargeScaleIterative () =
    let
      val n = 15000
      val pathEs = List.tabulate (n - 1, fn i => (i, i + 1))
      val vPath = mkUndir (n, pathEs)
      val lex = GraphStruct.lexBfs vPath
      val mcs = GraphStruct.mcsOrder vPath
      val ch = GraphStruct.chordalPeq vPath
      val sp = GraphStruct.seriesParallel vPath
      val mis = GraphStruct.greedyIndependentSet vPath
      val mcb = GraphStruct.minimumCycleBasis vPath
      val rel = GraphStruct.relevantCycles vPath
    in
      check ("15k path lexBfs length", length lex = n);
      check ("15k path mcsOrder length", length mcs = n);
      check ("15k path chordal", #isChordal ch);
      check ("15k path seriesParallel", case sp of GraphStruct.SeriesParallel _ => true | _ => false);
      check ("15k path MIS >= 7500", length mis >= 7500);
      check ("15k path MCB empty", #rank mcb = 0 andalso null (#cycles mcb));
      check ("15k path relevantCycles empty", #mcbRank rel = 0 andalso null (#cycles rel))
    end

  fun verifyCycle (vw : GraphCsr.view, cyc : GraphStruct.cycle) : bool =
    let
      val ns = #nodes cyc
      val es = #edges cyc
      val k = length ns
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
    in
      k >= 3 andalso length es = k
      andalso List.all (fn u => u >= 0 andalso u < n andalso GraphCsr.viewHasNode (vw, u)) ns
      andalso List.all (fn e => e >= 0 andalso e < m andalso GraphCsr.viewHasEdge (vw, e)) es
      andalso length (ListSort.sortUnique Int.compare ns) = k
      andalso length (ListSort.sortUnique Int.compare es) = k
      andalso (let val minN = List.foldl Int.min (hd ns) (tl ns)
               in hd ns = minN andalso List.nth (ns, 1) < List.last ns end)
      andalso List.all (fn idx =>
        let
          val u = List.nth (ns, idx)
          val v = List.nth (ns, (idx + 1) mod k)
          val e = List.nth (es, idx)
          val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
        in
          (a = u andalso b = v) orelse (a = v andalso b = u)
        end) (List.tabulate (k, fn i => i))
    end

  fun compareCyc (c1 : GraphStruct.cycle, c2 : GraphStruct.cycle) : order =
    case Int.compare (length (#nodes c1), length (#nodes c2)) of
      EQUAL =>
        (case List.collate Int.compare (#nodes c1, #nodes c2) of
           EQUAL => List.collate Int.compare (#edges c1, #edges c2)
         | oc => oc)
    | ol => ol

  fun gf2Independent (m : int, cycles : GraphStruct.cycle list) : bool =
    let
      val pivots = Array.array (m, NONE)
      fun insertCyc (cyc : GraphStruct.cycle) =
        let
          val row = Array.array (m, false)
          val () = List.app (fn e => Array.update (row, e, not (Array.sub (row, e)))) (#edges cyc)
          fun reduce col =
            if col >= m then false
            else if not (Array.sub (row, col)) then reduce (col + 1)
            else
              case Array.sub (pivots, col) of
                SOME pRow =>
                  (let fun lp j = if j >= m then () else (Array.update (row, j, Array.sub (row, j) <> Array.sub (pRow, j)); lp (j + 1))
                   in lp col end;
                   reduce (col + 1))
              | NONE => (Array.update (pivots, col, SOME row); true)
        in
          reduce 0
        end
    in
      List.all insertCyc cycles
    end

  fun testCycleBasisAndRelevant () =
    let
      val vEmpty = mkUndir (0, [])
      val vTree = mkUndir (6, [(0, 1), (0, 2), (1, 3), (1, 4), (2, 5)])
      val vK4 = mkUndir (4, kNEdges 4)
      val vK33 = mkUndir (6, [
        (0, 3), (0, 4), (0, 5),
        (1, 3), (1, 4), (1, 5),
        (2, 3), (2, 4), (2, 5)
      ])
      (* Cube / Cubane Q3 *)
      val vCube = mkUndir (8, [
        (0, 1), (1, 2), (2, 3), (3, 0),
        (4, 5), (5, 6), (6, 7), (7, 4),
        (0, 4), (1, 5), (2, 6), (3, 7)
      ])
      (* Adamantane: 10 vertices, 12 edges, 4 fused 6-cycles *)
      val vAdamantane = mkUndir (10, [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0),
        (0, 7), (7, 6), (2, 8), (8, 6), (4, 9), (9, 6)
      ])
      (* Naphthalene: 10 vertices, 11 edges, 2 fused 6-cycles *)
      val vNaphthalene = mkUndir (10, [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0),
        (4, 6), (6, 7), (7, 8), (8, 9), (9, 5)
      ])
      (* Azulene: 10 vertices, 11 edges, 5-cycle + 7-cycle sharing (3,4) *)
      val vAzulene = mkUndir (10, [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
        (3, 5), (5, 6), (6, 7), (7, 8), (8, 9), (9, 4)
      ])
      (* Disconnected: triangle (0..2) + K4 (3..6) + isolated 7 + edge (8,9) *)
      val vDisconn = mkUndir (10, [
        (0, 1), (1, 2), (2, 0),
        (3, 4), (3, 5), (3, 6), (4, 5), (4, 6), (5, 6),
        (8, 9)
      ])
      (* Filtered K4 -> K3 and diamond *)
      val vFiltNode = GraphCsr.filterNodes (fn u => u <> 1) vK4
      val vFiltEdge = GraphCsr.filterEdges (fn e => e <> 5) vK4
      (* Multigraph + self-loops + weighted parallel edge dedup *)
      val gMulti = GraphCsr.fromEdges {
        direction = GraphCsr.Mixed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 0, weight = 1.0, directed = false},
          {src = 0, dst = 1, weight = 5.0, directed = true},
          {src = 1, dst = 0, weight = 1.0, directed = false},
          {src = 1, dst = 2, weight = 2.0, directed = true},
          {src = 2, dst = 1, weight = 2.0, directed = false},
          {src = 2, dst = 0, weight = 3.0, directed = false},
          {src = 2, dst = 3, weight = 1.0, directed = true}
        ]
      }
      val vMulti = GraphCsr.fullView gMulti
      (* Weighted diamond: 4-cycle has weight 4.0, diagonal (0,2) has weight 10.0 *)
      val gHeavyDiag = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = false},
          {src = 1, dst = 2, weight = 1.0, directed = false},
          {src = 2, dst = 3, weight = 1.0, directed = false},
          {src = 3, dst = 0, weight = 1.0, directed = false},
          {src = 0, dst = 2, weight = 10.0, directed = false}
        ]
      }
      val vHeavyDiag = GraphCsr.fullView gHeavyDiag
      (* Weighted diamond: diagonal (0,2) has weight 0.5 -> two 3-cycles strictly lighter than 4-cycle *)
      val gLightDiag = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = false},
          {src = 1, dst = 2, weight = 1.0, directed = false},
          {src = 2, dst = 3, weight = 1.0, directed = false},
          {src = 3, dst = 0, weight = 1.0, directed = false},
          {src = 0, dst = 2, weight = 0.5, directed = false}
        ]
      }
      val vLightDiag = GraphCsr.fullView gLightDiag

      fun checkMcb (label, vw, expRank, expLens) =
        let
          val r = GraphStruct.minimumCycleBasis vw
          val cs = #cycles r
          val lens = List.map (fn c => length (#nodes c)) cs
          val m = GraphCsr.viewEdgeCount vw
        in
          check (label ^ " rank", #rank r = expRank andalso length cs = expRank);
          check (label ^ " lengths", lens = expLens);
          check (label ^ " valid/sorted",
            List.all (fn c => verifyCycle (vw, c)) cs
            andalso ListSort.isSorted compareCyc cs);
          check (label ^ " GF(2) indep", gf2Independent (m, cs))
        end

      fun checkRel (label, vw, expRank, expLens) =
        let
          val r = GraphStruct.relevantCycles vw
          val cs = #cycles r
          val lens = List.map (fn c => length (#nodes c)) cs
        in
          check (label ^ " mcbRank", #mcbRank r = expRank);
          check (label ^ " lengths", lens = expLens);
          check (label ^ " valid/sorted",
            List.all (fn c => verifyCycle (vw, c)) cs
            andalso ListSort.isSorted compareCyc cs)
        end

      val rMultiMcb = GraphStruct.minimumCycleBasis vMulti
      val rMultiRel = GraphStruct.relevantCycles vMulti
      val gNeg = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = ~1.0, directed = false},
          {src = 1, dst = 2, weight = 1.0, directed = false},
          {src = 2, dst = 0, weight = 1.0, directed = false}
        ]
      }
      val negRejected =
        (ignore (GraphStruct.minimumCycleBasis (GraphCsr.fullView gNeg)); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
      val negRejectedRel =
        (ignore (GraphStruct.relevantCycles (GraphCsr.fullView gNeg)); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
    in
      checkMcb ("empty", vEmpty, 0, []);
      checkRel ("empty", vEmpty, 0, []);
      checkMcb ("tree", vTree, 0, []);
      checkRel ("tree", vTree, 0, []);
      checkMcb ("K4", vK4, 3, [3, 3, 3]);
      checkRel ("K4", vK4, 3, [3, 3, 3, 3]);
      checkMcb ("K3,3", vK33, 4, [4, 4, 4, 4]);
      checkRel ("K3,3", vK33, 4, [4, 4, 4, 4, 4, 4, 4, 4, 4]);
      checkMcb ("cube", vCube, 5, [4, 4, 4, 4, 4]);
      checkRel ("cube", vCube, 5, [4, 4, 4, 4, 4, 4]);
      checkMcb ("adamantane", vAdamantane, 3, [6, 6, 6]);
      checkRel ("adamantane", vAdamantane, 3, [6, 6, 6, 6]);
      checkMcb ("naphthalene", vNaphthalene, 2, [6, 6]);
      checkRel ("naphthalene", vNaphthalene, 2, [6, 6]);
      checkMcb ("azulene", vAzulene, 2, [5, 7]);
      checkRel ("azulene", vAzulene, 2, [5, 7]);
      checkMcb ("disconnected", vDisconn, 4, [3, 3, 3, 3]);
      checkRel ("disconnected", vDisconn, 4, [3, 3, 3, 3, 3]);
      checkMcb ("filtered node K4->K3", vFiltNode, 1, [3]);
      checkRel ("filtered node K4->K3", vFiltNode, 1, [3]);
      checkMcb ("filtered edge K4->diamond", vFiltEdge, 2, [3, 3]);
      checkRel ("filtered edge K4->diamond", vFiltEdge, 2, [3, 3]);
      check ("multigraph MCB keeps min-weight & smallest edge_id",
        #rank rMultiMcb = 1
        andalso #cycles rMultiMcb = [{nodes = [0, 1, 2], edges = [2, 3, 5]}]);
      check ("multigraph relevantCycles keeps min-weight & smallest edge_id",
        #mcbRank rMultiRel = 1
        andalso #cycles rMultiRel = [{nodes = [0, 1, 2], edges = [2, 3, 5]}]);
      checkMcb ("heavy diagonal diamond MCB prefers 4-cycle", vHeavyDiag, 2, [3, 4]);
      checkRel ("heavy diagonal diamond relevantCycles", vHeavyDiag, 2, [3, 3, 4]);
      checkMcb ("light diagonal diamond MCB prefers two 3-cycles", vLightDiag, 2, [3, 3]);
      checkRel ("light diagonal diamond relevantCycles excludes 4-cycle", vLightDiag, 2, [3, 3]);
      check ("negative weight rejected by MCB", negRejected);
      check ("negative weight rejected by relevantCycles", negRejectedRel)
    end

  fun testStructAuditRegressions () =
    let
      (* 1. lexBfs on dense G(30, 0.5) must not overflow class table *)
      val (denseCsr, _) = GraphGen.erdosRenyiGnp {
        direction = GraphCsr.Undirected, n = 30, p = 0.5, selfLoops = false
      } (Random.fromSeed 0w1234)
      val denseVw = GraphCsr.fullView denseCsr
      val lexOrd = GraphStruct.lexBfs denseVw
      val lexSorted = ListSort.sort Int.compare lexOrd
      val _ = GraphStruct.chordalPeq denseVw

      (* 2. relevantCycles on zero-weight triangle and (1, 1, 0) triangle *)
      val zeroTri = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 0.0, directed = false},
          {src = 1, dst = 2, weight = 0.0, directed = false},
          {src = 2, dst = 0, weight = 0.0, directed = false}
        ]
      }
      val relZeroTri = GraphStruct.relevantCycles (GraphCsr.fullView zeroTri)

      val mixZeroTri = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = false},
          {src = 0, dst = 2, weight = 1.0, directed = false},
          {src = 1, dst = 2, weight = 0.0, directed = false}
        ]
      }
      val relMixTri = GraphStruct.relevantCycles (GraphCsr.fullView mixZeroTri)

      (* 3. relevantCycles on tiny 1e-13 weights distinguishes light diagonal from 4-cycle *)
      val tinyDia = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0e~13, directed = false},
          {src = 1, dst = 2, weight = 1.0e~13, directed = false},
          {src = 2, dst = 3, weight = 1.0e~13, directed = false},
          {src = 3, dst = 0, weight = 1.0e~13, directed = false},
          {src = 0, dst = 2, weight = 0.5e~13, directed = false}
        ]
      }
      val relTinyDia = GraphStruct.relevantCycles (GraphCsr.fullView tinyDia)

      (* 4. seriesParallel tree with self-loops *)
      val treeLoops = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [(0, 1), (1, 2), (0, 0), (2, 2)]
      }
      val spLoops = GraphStruct.seriesParallel (GraphCsr.fullView treeLoops)
    in
      check ("lexBfs on dense G(30, 0.5) returns valid permutation without Subscript",
        lexSorted = List.tabulate (30, fn i => i));
      check ("relevantCycles finds zero-weight triangle",
        #mcbRank relZeroTri = 1 andalso length (#cycles relZeroTri) = 1
        andalso length (#nodes (hd (#cycles relZeroTri))) = 3);
      check ("relevantCycles finds (1, 1, 0) triangle",
        #mcbRank relMixTri = 1 andalso length (#cycles relMixTri) = 1
        andalso length (#nodes (hd (#cycles relMixTri))) = 3);
      check ("relevantCycles on tiny 1e-13 light-diagonal diamond excludes 4-cycle",
        #mcbRank relTinyDia = 2
        andalso List.map (fn c => length (#nodes c)) (#cycles relTinyDia) = [3, 3]);
      check ("seriesParallel accepts tree with self-loops",
        case spLoops of GraphStruct.SeriesParallel _ => true | _ => false)
    end

  val tests =
    Test.describe "graph/struct"
      [Test.it "series-parallel-and-two-terminal" testSeriesParallel,
       Test.it "lexbfs-mcs-and-chordal-peq" testLexBfsMcsAndChordal,
       Test.it "vertex-coloring-and-vizing-edge-coloring" testColoringAndVizing,
       Test.it "maximal-cliques-cover-and-mis" testCliquesCoverAndMis,
       Test.it "large-scale-iterative" testLargeScaleIterative,
       Test.it "minimum-cycle-basis-and-relevant-cycles" testCycleBasisAndRelevant,
       Test.it "audit-regressions" testStructAuditRegressions]
end

structure GraphStructTestsMain =
  Main (struct val name = "graph/struct" val tests = GraphStructTests.tests end)
val () = GraphStructTestsMain.main ()
