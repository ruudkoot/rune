(* libraries: test/unit graph collections random *)
(* Unit, permutation-invariance, strongly-regular, and error tests for GraphIso:
   VF2/VF2++ isomorphism & subgraph isomorphism, 1-WL hashing, and McKay nauty
   canonical labeling with Schreier-Sims automorphism group order & orbits. *)
structure GraphIsoTests =
struct
  val check = Expect.that

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun permuteCsr (g : GraphCsr.t, perm : int vector) : GraphCsr.t =
    let
      val n = GraphCsr.nodeCount g
      val m = GraphCsr.edgeCount g
      val dir = GraphCsr.direction g
      val edges = List.tabulate (m, fn e =>
        let
          val (u, v) = GraphCsr.edgeEndpoints (g, e)
          val w = GraphCsr.edgeWeight (g, e)
          val d = GraphCsr.edgeDirected (g, e)
        in
          {src = Vector.sub (perm, u), dst = Vector.sub (perm, v), weight = w, directed = d}
        end)
    in
      GraphCsr.fromEdges {direction = dir, nodeCount = n, edges = edges}
    end

  fun randomPerm (n : int, rng0 : Random.gen) : int vector * Random.gen =
    let
      val arr = Array.tabulate (n, fn i => i)
      fun shuf (i, r) =
        if i <= 0 then r
        else
          let
            val (j, r') = Random.int (0, i) r
            val t = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, t);
            shuf (i - 1, r')
          end
      val rng1 = shuf (n - 1, rng0)
    in
      (Array.vector arr, rng1)
    end

  fun csrByteEqual (a : GraphCsr.t, b : GraphCsr.t) : bool =
    GraphCsr.direction a = GraphCsr.direction b
    andalso GraphCsr.nodeCount a = GraphCsr.nodeCount b
    andalso GraphCsr.edgeCount a = GraphCsr.edgeCount b
    andalso GraphCsr.outPtr a = GraphCsr.outPtr b
    andalso GraphCsr.outDst a = GraphCsr.outDst b
    andalso GraphCsr.outEdge a = GraphCsr.outEdge b
    andalso Vector.tabulate (GraphCsr.edgeCount a, fn e => GraphCsr.edgeEndpoints (a, e))
            = Vector.tabulate (GraphCsr.edgeCount b, fn e => GraphCsr.edgeEndpoints (b, e))

  fun factorial (n : int) : IntInf.int =
    if n <= 1 then 1 else IntInf.* (IntInf.fromInt n, factorial (n - 1))

  fun verifyIsoMapping (pat : GraphCsr.view, tgt : GraphCsr.view, mapVec : int vector) : bool =
    let
      val np = GraphCsr.viewNodeCount pat
      val nt = GraphCsr.viewNodeCount tgt
      val used = Array.array (nt, false)
      fun checkNodes u =
        if u >= np then true
        else if not (GraphCsr.viewHasNode (pat, u)) then
          Vector.sub (mapVec, u) = ~1 andalso checkNodes (u + 1)
        else
          let val v = Vector.sub (mapVec, u)
          in
            v >= 0 andalso v < nt andalso GraphCsr.viewHasNode (tgt, v)
            andalso not (Array.sub (used, v))
            andalso (Array.update (used, v, true); checkNodes (u + 1))
          end
      val mp = GraphCsr.viewEdgeCount pat
      val mt = GraphCsr.viewEdgeCount tgt
      fun hasTgtEdge (u', v', d') =
        let
          fun lp e =
            if e >= mt then false
            else if GraphCsr.viewHasEdge (tgt, e) then
              let
                val (a, b) = GraphCsr.viewEdgeEndpoints (tgt, e)
                val td = GraphCsr.viewEdgeDirected (tgt, e)
              in
                if td = d' andalso ((a = u' andalso b = v') orelse (not d' andalso a = v' andalso b = u')) then true
                else lp (e + 1)
              end
            else lp (e + 1)
        in lp 0 end
      fun checkEdges e =
        if e >= mp then true
        else if not (GraphCsr.viewHasEdge (pat, e)) then checkEdges (e + 1)
        else
          let
            val (u, v) = GraphCsr.viewEdgeEndpoints (pat, e)
            val d = GraphCsr.viewEdgeDirected (pat, e)
          in
            hasTgtEdge (Vector.sub (mapVec, u), Vector.sub (mapVec, v), d) andalso checkEdges (e + 1)
          end
    in
      Vector.length mapVec = np andalso checkNodes 0 andalso checkEdges 0
    end

  fun testVf2IsoAndSubgraph () =
    let
      val pet = GraphGen.petersen GraphCsr.Undirected
      val perm = Vector.fromList [5, 0, 7, 2, 9, 4, 6, 1, 8, 3]
      val petPerm = permuteCsr (pet, perm)
      val isoOpt = GraphIso.vf2Iso GraphIso.defaultVf2Options
        (GraphCsr.fullView pet, GraphCsr.fullView petPerm)

      (* Non-isomorphic 3-regular 6-node graphs: K3,3 vs prism (K3 x K2) *)
      val k33 = GraphGen.completeBipartite (GraphCsr.Undirected, 3, 3)
      val prism = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 6,
        edges = [(0, 1), (1, 2), (2, 0), (3, 4), (4, 5), (5, 3), (0, 3), (1, 4), (2, 5)]
      }
      val noIso = GraphIso.vf2Iso GraphIso.defaultVf2Options
        (GraphCsr.fullView k33, GraphCsr.fullView prism)

      (* Induced vs Monomorphic subgraph: C4 in K4 *)
      val c4 = GraphGen.cycle (GraphCsr.Undirected, 4)
      val k4 = GraphGen.complete (GraphCsr.Undirected, 4)
      val indC4 = GraphIso.vf2SubgraphIso GraphIso.Induced GraphIso.defaultVf2Options
        (GraphCsr.fullView c4, GraphCsr.fullView k4)
      val monoC4 = GraphIso.vf2SubgraphIso GraphIso.Monomorphic GraphIso.defaultVf2Options
        (GraphCsr.fullView c4, GraphCsr.fullView k4)

      (* Labeled node/edge predicate matching on directed graph *)
      val pDir = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [{src = 0, dst = 1, weight = 2.0, directed = true},
                 {src = 1, dst = 2, weight = 5.0, directed = true}]
      }
      val tDir = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [{src = 0, dst = 1, weight = 2.0, directed = true},
                 {src = 1, dst = 2, weight = 9.0, directed = true},
                 {src = 1, dst = 3, weight = 5.0, directed = true}]
      }
      val predOpts = {
        limits = GraphLimits.defaultLimits,
        predicates = {
          nodeMatch = SOME (fn (u, v) => (u = 0 andalso v = 0) orelse u > 0),
          edgeMatch = SOME (fn (e1, e2) =>
            Real.== (GraphCsr.edgeWeight (pDir, e1), GraphCsr.edgeWeight (tDir, e2)))
        },
        maxMatches = NONE
      }
      val predMatches = GraphIso.vf2SubgraphIso GraphIso.Induced predOpts
        (GraphCsr.fullView pDir, GraphCsr.fullView tDir)

      (* Mixed graph with self-loop and parallel edge *)
      val mix1 = GraphCsr.fromEdges {
        direction = GraphCsr.Mixed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 0, weight = 1.0, directed = true},
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 1, dst = 2, weight = 1.0, directed = false},
          {src = 1, dst = 2, weight = 1.0, directed = false}
        ]
      }
      val mix2 = permuteCsr (mix1, Vector.fromList [2, 0, 1])
      val mixIso = GraphIso.vf2Iso GraphIso.defaultVf2Options
        (GraphCsr.fullView mix1, GraphCsr.fullView mix2)

      (* maxIsoStates limit enforcement *)
      val tightLim = {
        maxNodes = 1000,
        maxEdges = 10000,
        maxCrossings = 1000,
        maxIsoStates = 2,
        exactBudget = {maxNodes = 100, maxSteps = 100, maxPivots = 100}
      }
      val tightOpts = {limits = tightLim, predicates = GraphIso.defaultMatchPredicates, maxMatches = NONE}
      val k6 = GraphGen.complete (GraphCsr.Undirected, 6)
    in
      check ("VF2 finds Petersen isomorphism",
        case isoOpt of
          SOME m => verifyIsoMapping (GraphCsr.fullView pet, GraphCsr.fullView petPerm, m)
        | NONE => false);
      check ("VF2 distinguishes K3,3 from prism", not (Option.isSome noIso));
      check ("VF2 Induced C4 in K4 is empty", null indC4);
      check ("VF2 Monomorphic C4 in K4 has 24 matches", length monoC4 = 24);
      check ("VF2 predicate match finds exact [0, 1, 3]",
        case predMatches of
          [m] => Vector.sub (m, 0) = 0 andalso Vector.sub (m, 1) = 1 andalso Vector.sub (m, 2) = 3
        | _ => false);
      check ("VF2 mixed multigraph with self-loop",
        case mixIso of
          SOME m => verifyIsoMapping (GraphCsr.fullView mix1, GraphCsr.fullView mix2, m)
        | NONE => false);
      check ("VF2 enforces maxIsoStates",
        raisesCode GraphError.LimitExceeded (fn () =>
          GraphIso.vf2AllIso tightOpts (GraphCsr.fullView k6, GraphCsr.fullView k6)))
    end

  fun testWl1Hash () =
    let
      val c6 = GraphGen.cycle (GraphCsr.Undirected, 6)
      val c6Perm = permuteCsr (c6, Vector.fromList [3, 1, 5, 0, 4, 2])
      val twoTri = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 6,
        edges = [(0, 1), (1, 2), (2, 0), (3, 4), (4, 5), (5, 3)]
      }
      val w1 = GraphIso.wl1Hash {rounds = 5, nodeColors = NONE} (GraphCsr.fullView c6)
      val w2 = GraphIso.wl1Hash {rounds = 5, nodeColors = NONE} (GraphCsr.fullView c6Perm)
      val wTwo = GraphIso.wl1Hash {rounds = 5, nodeColors = NONE} (GraphCsr.fullView twoTri)

      val p4a = GraphGen.path (GraphCsr.Undirected, 5)
      val star5 = GraphGen.star (GraphCsr.Undirected, 5)
      val wp = GraphIso.wl1Hash {rounds = 4, nodeColors = NONE} (GraphCsr.fullView p4a)
      val ws = GraphIso.wl1Hash {rounds = 4, nodeColors = NONE} (GraphCsr.fullView star5)

      val c6Col1 = GraphIso.wl1Hash {rounds = 4, nodeColors = SOME (Vector.fromList [1, 0, 0, 0, 0, 0])}
        (GraphCsr.fullView c6)
      val c6Col2 = GraphIso.wl1Hash {rounds = 4, nodeColors = SOME (Vector.fromList [0, 0, 0, 1, 0, 0])}
        (GraphCsr.fullView c6)
    in
      check ("WL-1 identical across permutation", #hash w1 = #hash w2);
      check ("WL-1 distinguishes P5 from Star5", #hash wp <> #hash ws);
      check ("WL-1 same hash on 2-regular 6-node graphs (expected 1-WL limit)", #hash w1 = #hash wTwo);
      check ("WL-1 identical under vertex-transitive coloring", #hash c6Col1 = #hash c6Col2)
    end

  fun testNautyGroupOrdersAndPermutations () =
    let
      val opts = {limits = GraphLimits.defaultLimits, nodeColors = NONE}
      fun checkGraph (name, g, expectedOrder, expectedOrbitCount) =
        let
          val vw = GraphCsr.fullView g
          val res = GraphIso.canonicalNauty opts vw
          val canon0 = GraphIso.canonicalForm (vw, #canonicalOrder res)
          val n = GraphCsr.nodeCount g
          val rngRef = ref (Random.fromSeed 0w42)
          fun checkPerms 0 = true
            | checkPerms k =
                let
                  val (perm, r') = randomPerm (n, !rngRef)
                  val () = rngRef := r'
                  val gp = permuteCsr (g, perm)
                  val vwp = GraphCsr.fullView gp
                  val resp = GraphIso.canonicalNauty opts vwp
                  val canonP = GraphIso.canonicalForm (vwp, #canonicalOrder resp)
                in
                  #groupSize resp = expectedOrder
                  andalso csrByteEqual (canon0, canonP)
                  andalso checkPerms (k - 1)
                end
          val uniqOrbs =
            IntSet.size (Vector.foldl (fn (oId, s) => if oId >= 0 then IntSet.add (s, oId) else s)
              IntSet.empty (#orbits res))
        in
          check (name ^ " groupSize = " ^ IntInf.toString expectedOrder, #groupSize res = expectedOrder);
          check (name ^ " orbitCount = " ^ Int.toString expectedOrbitCount, uniqOrbs = expectedOrbitCount);
          check (name ^ " byte-identical canonicalForm across 6 random perms", checkPerms 6)
        end
    in
      checkGraph ("K5", GraphGen.complete (GraphCsr.Undirected, 5), factorial 5, 1);
      checkGraph ("K8", GraphGen.complete (GraphCsr.Undirected, 8), factorial 8, 1);
      checkGraph ("C7", GraphGen.cycle (GraphCsr.Undirected, 7), 14, 1);
      checkGraph ("C10", GraphGen.cycle (GraphCsr.Undirected, 10), 20, 1);
      checkGraph ("Petersen", GraphGen.petersen GraphCsr.Undirected, 120, 1);
      checkGraph ("Q3 Cube", GraphGen.hypercube (GraphCsr.Undirected, 3), 48, 1);
      checkGraph ("Tetrahedron", GraphGen.platonic (GraphCsr.Undirected, GraphGen.Tetrahedron), 24, 1);
      checkGraph ("Octahedron", GraphGen.platonic (GraphCsr.Undirected, GraphGen.Octahedron), 48, 1);
      checkGraph ("Icosahedron", GraphGen.platonic (GraphCsr.Undirected, GraphGen.Icosahedron), 120, 1);
      checkGraph ("Dodecahedron", GraphGen.platonic (GraphCsr.Undirected, GraphGen.Dodecahedron), 120, 1);
      checkGraph ("Directed C5", GraphGen.cycle (GraphCsr.Directed, 5), 5, 1);
      checkGraph ("Wheel W6", GraphGen.wheel (GraphCsr.Undirected, 6), 10, 2)
    end

  fun testStronglyRegularAndColoredNauty () =
    let
      val opts = {limits = GraphLimits.defaultLimits, nodeColors = NONE}

      (* 1. Rook's 4x4 graph: K4 x K4, srg(16, 6, 2, 2), |Aut| = 2 * (4!)^2 = 1152 *)
      val rook4 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 16,
        edges =
          let
            fun idx (r, c) = r * 4 + c
            val acc = ref []
            fun lp r1 c1 r2 c2 =
              let val u = idx (r1, c1) val v = idx (r2, c2)
              in if u < v andalso (r1 = r2 orelse c1 = c2) then acc := (u, v) :: !acc else () end
            fun f r1 c1 =
              if r1 >= 4 then ()
              else if c1 >= 4 then f (r1 + 1) 0
              else
                (let fun g r2 c2 =
                   if r2 >= 4 then ()
                   else if c2 >= 4 then g (r2 + 1) 0
                   else (lp r1 c1 r2 c2; g r2 (c2 + 1))
                 in g 0 0 end;
                 f r1 (c1 + 1))
          in f 0 0; !acc end
      }

      (* 2. Shrikhande graph: srg(16, 6, 2, 2) on Z4 x Z4 with diff {+-(1,0), +-(0,1), +-(1,1)}, |Aut| = 192 *)
      val shrikhande = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 16,
        edges =
          let
            fun idx (x, y) = ((x mod 4 + 4) mod 4) * 4 + ((y mod 4 + 4) mod 4)
            val deltas = [(1, 0), (0, 1), (1, 1)]
            val acc = ref []
            fun f x y =
              if x >= 4 then ()
              else if y >= 4 then f (x + 1) 0
              else
                (List.app (fn (dx, dy) =>
                  let val u = idx (x, y) val v = idx (x + dx, y + dy)
                  in acc := (if u < v then (u, v) else (v, u)) :: !acc end) deltas;
                 f x (y + 1))
          in f 0 0; !acc end
      }

      (* 3. Paley(13): srg(13, 6, 2, 3), quadratic residues mod 13 = {1, 3, 4, 9, 10, 12}, |Aut| = 78 *)
      val paley13 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 13,
        edges =
          let
            val qr = IntSet.fromList [1, 3, 4, 9, 10, 12]
            val acc = ref []
            fun lp i j =
              if i >= 13 then ()
              else if j >= 13 then lp (i + 1) (i + 2)
              else (if IntSet.member (qr, (j - i) mod 13) then acc := (i, j) :: !acc else ();
                    lp i (j + 1))
          in lp 0 1; !acc end
      }

      val resRook = GraphIso.canonicalNauty opts (GraphCsr.fullView rook4)
      val resShrik = GraphIso.canonicalNauty opts (GraphCsr.fullView shrikhande)
      val resPaley = GraphIso.canonicalNauty opts (GraphCsr.fullView paley13)
      val canonRook = GraphIso.canonicalForm (GraphCsr.fullView rook4, #canonicalOrder resRook)
      val canonShrik = GraphIso.canonicalForm (GraphCsr.fullView shrikhande, #canonicalOrder resShrik)

      (* Permuted Paley(13) *)
      val (p13, _) = randomPerm (13, Random.fromSeed 0w999)
      val paley13P = permuteCsr (paley13, p13)
      val resPaleyP = GraphIso.canonicalNauty opts (GraphCsr.fullView paley13P)
      val canonPaley = GraphIso.canonicalForm (GraphCsr.fullView paley13, #canonicalOrder resPaley)
      val canonPaleyP = GraphIso.canonicalForm (GraphCsr.fullView paley13P, #canonicalOrder resPaleyP)

      (* Vertex coloring breaks Petersen symmetry: fix vertex 0 -> |Aut| = 24?
         Wait: Petersen stabilizer of 1 vertex in S5-action on 2-subsets is S3 x Z2 = 12! *)
      val pet = GraphGen.petersen GraphCsr.Undirected
      val colRes = GraphIso.canonicalNauty
        {limits = GraphLimits.defaultLimits,
         nodeColors = SOME (Vector.fromList [1, 0, 0, 0, 0, 0, 0, 0, 0, 0])}
        (GraphCsr.fullView pet)

      (* Filtered view & empty/singleton views *)
      val emptyRes = GraphIso.canonicalNauty opts (GraphCsr.fullView (GraphCsr.empty GraphCsr.Undirected))
      val filtVw = GraphCsr.filterNodes (fn u => u < 4) (GraphCsr.fullView (GraphGen.cycle (GraphCsr.Undirected, 6)))
      val filtRes = GraphIso.canonicalNauty opts filtVw
    in
      check ("Rook 4x4 |Aut| = 1152", #groupSize resRook = 1152);
      check ("Shrikhande |Aut| = 192", #groupSize resShrik = 192);
      check ("Rook 4x4 and Shrikhande have distinct canonical forms", not (csrByteEqual (canonRook, canonShrik)));
      check ("Paley(13) |Aut| = 78", #groupSize resPaley = 78);
      check ("Paley(13) canonicalForm invariant under perm", csrByteEqual (canonPaley, canonPaleyP));
      check ("Colored Petersen stabilizer of 1 vertex has |Aut| = 12", #groupSize colRes = 12);
      check ("Empty graph |Aut| = 1", #groupSize emptyRes = 1);
      check ("Filtered P4 subgraph has |Aut| = 2", #groupSize filtRes = 2)
    end

  fun testAuditRegressions () =
    let
      (* 1. 1-WL hash must be strictly permutation-invariant at rounds = 0, 1, 2 before stabilization *)
      val p5 = GraphGen.path (GraphCsr.Undirected, 5)
      val p5Swap12 = permuteCsr (p5, Vector.fromList [0, 2, 1, 3, 4])
      fun wlEq r =
        #hash (GraphIso.wl1Hash {rounds = r, nodeColors = NONE} (GraphCsr.fullView p5))
        = #hash (GraphIso.wl1Hash {rounds = r, nodeColors = NONE} (GraphCsr.fullView p5Swap12))

      (* 2. Disjoint 2-regular union C3 U C4 U C5: all 12 vertices in 1 initial cell, |Aut| = 6*8*10 = 480 *)
      val c345 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 12,
        edges = [
          (0, 1), (1, 2), (2, 0),
          (3, 4), (4, 5), (5, 6), (6, 3),
          (7, 8), (8, 9), (9, 10), (10, 11), (11, 7)
        ]
      }
      val opts = {limits = GraphLimits.defaultLimits, nodeColors = NONE}
      val r345 = GraphIso.canonicalNauty opts (GraphCsr.fullView c345)
      val c345P = permuteCsr (c345, Vector.fromList [7, 3, 0, 11, 8, 4, 1, 9, 5, 2, 10, 6])
      val r345P = GraphIso.canonicalNauty opts (GraphCsr.fullView c345P)
      val cf345 = GraphIso.canonicalForm (GraphCsr.fullView c345, #canonicalOrder r345)
      val cf345P = GraphIso.canonicalForm (GraphCsr.fullView c345P, #canonicalOrder r345P)

      (* 3. Self-loops and multi-edges in nauty canonical labeling *)
      val multiLoop = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 0), (1, 1), (0, 1), (0, 1), (2, 3), (2, 3), (0, 2), (1, 3)]
      }
      val mlP = permuteCsr (multiLoop, Vector.fromList [3, 2, 1, 0])
      val rMl = GraphIso.canonicalNauty opts (GraphCsr.fullView multiLoop)
      val rMlP = GraphIso.canonicalNauty opts (GraphCsr.fullView mlP)
      val cfMl = GraphIso.canonicalForm (GraphCsr.fullView multiLoop, #canonicalOrder rMl)
      val cfMlP = GraphIso.canonicalForm (GraphCsr.fullView mlP, #canonicalOrder rMlP)

      (* 4. Disjoint 6*K2: |Aut| = 6! * 2^6 = 46080, verifies fast orbit pruning *)
      val k2x6 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 12,
        edges = [(0, 1), (2, 3), (4, 5), (6, 7), (8, 9), (10, 11)]
      }
      val rK2x6 = GraphIso.canonicalNauty opts (GraphCsr.fullView k2x6)
    in
      check ("WL-1 permutation-invariant on P5 at rounds 0, 1, 2 (pre-stabilization)",
        wlEq 0 andalso wlEq 1 andalso wlEq 2);
      check ("nauty on C3 U C4 U C5 gives |Aut| = 480 and canonicalForm invariant under perm",
        #groupSize r345 = 480 andalso #groupSize r345P = 480 andalso csrByteEqual (cf345, cf345P));
      check ("nauty on multigraph with self-loops gives |Aut| = 2 and invariant canonicalForm",
        #groupSize rMl = 2 andalso #groupSize rMlP = 2 andalso csrByteEqual (cfMl, cfMlP));
      check ("nauty on 6*K2 gives exact |Aut| = 46080",
        #groupSize rK2x6 = 46080)
    end

  val tests =
    Test.describe "graph/iso_nauty"
      [Test.it "vf2-iso-and-subgraph" testVf2IsoAndSubgraph,
       Test.it "wl1-hash" testWl1Hash,
       Test.it "nauty-group-orders-and-canonical-forms" testNautyGroupOrdersAndPermutations,
       Test.it "nauty-strongly-regular-and-colored" testStronglyRegularAndColoredNauty,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GraphIsoTestsMain =
  Main (struct val name = "graph/iso_nauty" val tests = GraphIsoTests.tests end)
val () = GraphIsoTestsMain.main ()
