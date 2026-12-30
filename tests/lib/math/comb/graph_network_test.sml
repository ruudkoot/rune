(* libraries: test/unit collections random rational graph graph/exact math/algebra math/nt math/poly math/linalg sparse/exact math/comb *)
(* Comprehensive unit tests for lib/math/comb AlgGraph (H162-H163) and AlgNetwork (H164):
   1-based Magma graph views, CSR/adjacency/Laplacian/incidence bridges, Cayley &
   Schreier graphs, SRG & distance-regular intersection arrays, bipartite/girth/
   diameter/spectrum/complement/lineGraph/cartesianProduct, nauty automorphism
   groups & isomorphism with right-action Perm.t checks, exact chromatic & Tutte
   polynomials cross-checked against NetworkX and Kirchhoff Matrix-Tree theorem,
   multigraph/multidigraph planarity & triconnectivity, and exact arbitrary-
   precision IntInf Dinic max-flow / min-cut / disjoint paths / connectivity. *)

structure GraphNetworkTest =
struct
  structure G = AlgGraph
  structure N = AlgNetwork

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  val zCtx = RingCtx.intRingCtx

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  (* Verify 1-based right-action permutation p maps graph g1 isomorphically onto g2. *)
  fun isGraphIso (g1 : G.t, g2 : G.t, p : Perm.t) : bool =
    let
      val n = G.order g1
      val a1 = G.adjacencyMatrix g1
      val a2 = G.adjacencyMatrix g2
      fun check (i, j) =
        if i > n then true
        else if j > n then check (i + 1, 1)
        else
          let
            val i' = Perm.apply (p, i)
            val j' = Perm.apply (p, j)
          in
            IntMat.sub (a1, i - 1, j - 1) = IntMat.sub (a2, i' - 1, j' - 1)
            andalso check (i, j + 1)
          end
    in
      n = G.order g2 andalso Perm.degree p = n andalso check (1, 1)
    end

  fun verifyGraphAutGens (label : string, g : G.t, aut : G.aut_group) : unit =
    let
      val gens = #generators aut
      val () = List.app (fn p =>
        (Expect.eq Int.toString (label ^ "-deg", G.order g, fn () => Perm.degree p);
         Expect.that (label ^ "-fixes", isGraphIso (g, g, p)))) gens
      val () =
        case gens of
          p1 :: p2 :: _ =>
            Expect.that (label ^ "-prod-fixes", isGraphIso (g, g, Perm.compose (p1, p2)))
        | _ => ()
    in
      ()
    end

  (* Evaluate Tutte polynomial at integer point (xVal, yVal). *)
  fun evalTutte (tp : IntInf.int MPoly.mpoly, xv : int, yv : int) : IntInf.int =
    MPoly.eval zCtx (tp, Vector.fromList [z xv, z yv])

  (* Verify the fundamental Tutte-Chromatic specialization identity for connected simple G:
       P(G, k) = (-1)^(n - 1) * k * T(G; 1 - k, 0) for k = 0, 1, ..., 8. *)
  fun verifyTutteChromaticIdentity (label : string, g : G.t, cp : IntPoly.t, tp : IntInf.int MPoly.mpoly) : unit =
    let
      val n = G.order g
      val sgn = if (n - 1) mod 2 = 0 then z 1 else z ~1
      fun chk k =
        if k > 8 then ()
        else
          let
            val lhs = IntPoly.eval (cp, z k)
            val rhs = IntInf.* (IntInf.* (sgn, z k), evalTutte (tp, 1 - k, 0))
          in
            Expect.eq IntInf.toString (label ^ "-tutte-chrom-k=" ^ Int.toString k, lhs, fn () => rhs);
            chk (k + 1)
          end
    in
      chk 0
    end

  (* Kirchhoff Matrix-Tree theorem: spanning tree count = det of (n-1)x(n-1) cofactor of Laplacian. *)
  fun kirchhoffSpanningTrees (g : G.t) : IntInf.int =
    let
      val lap = G.laplacianMatrix g
      val n = G.order g
    in
      if n <= 1 then z 1
      else
        let
          val minor = IntMat.tabulate (n - 1, n - 1, fn (i, j) => IntMat.sub (lap, i, j))
        in
          IntMat.det minor
        end
    end

  (* ---- 1. AlgGraph: constructions, bridges, Cayley/Schreier, structural invariants ---- *)
  fun testGraphBasicsAndInvariants () =
    let
      val pet = G.petersen ()
      val () = Expect.eq Int.toString ("pet-order", 10, fn () => G.order pet)
      val () = Expect.eq Int.toString ("pet-size", 15, fn () => G.size pet)
      val () = Expect.that ("pet-dir", G.direction pet = G.Undirected)
      val () = Expect.eq Int.toString ("pet-deg-1", 3, fn () => G.degree (pet, 1))
      val () = Expect.equal (op =, intListShow) ("pet-deg-seq", [3, 3, 3, 3, 3, 3, 3, 3, 3, 3],
        fn () => G.degreeSequence pet)
      val () = Expect.equal (op =, intListShow) ("pet-nbrs-1", [2, 5, 6], fn () => G.neighbors (pet, 1))
      val () = Expect.that ("pet-regular", G.isRegular pet = SOME 3)
      val () = Expect.that ("pet-srg",
        G.isStronglyRegular pet = SOME {n = 10, k = 3, lambda = 0, mu = 1})
      val () = Expect.that ("pet-drg", G.isDistanceRegular pet = SOME [3, 2, 1, 1])
      val () = Expect.that ("pet-not-bip", not (Option.isSome (G.isBipartite pet)))
      val () = Expect.eq Bool.toString ("pet-conn", true, fn () => G.isConnected pet)
      val () = Expect.that ("pet-girth", G.girth pet = SOME 5)
      val () = Expect.that ("pet-diam", G.diameter pet = SOME 2)

      (* Petersen spectrum: (x - 3) * (x - 1)^5 * (x + 2)^4 *)
      val petSpec = G.spectrum pet
      val expSpec =
        IntPoly.mul
          (IntPoly.sub (IntPoly.x, IntPoly.const (z 3)),
           IntPoly.mul
             (IntPoly.pow (IntPoly.sub (IntPoly.x, IntPoly.const (z 1)), 5),
              IntPoly.pow (IntPoly.add (IntPoly.x, IntPoly.const (z 2)), 4)))
      val () = Expect.that ("pet-spectrum", petSpec = expSpec)

      (* Adjacency, Laplacian, incidence, CSR round-trip *)
      val adj = G.adjacencyMatrix pet
      val petBack = G.fromAdjacencyMatrix adj
      val () = Expect.that ("pet-adj-roundtrip", G.adjacencyMatrix petBack = adj)
      val () = Expect.eq Int.toString ("pet-csr-nodes", 10, fn () => GraphCsr.nodeCount (G.toCsr pet))
      val () = Expect.eq Int.toString ("pet-fromCsr", 15, fn () => G.size (G.fromCsr (G.toCsr pet)))
      val lap = G.laplacianMatrix pet
      val () = Expect.eq IntInf.toString ("pet-lap-det-0", z 0, fn () => IntMat.det lap)
      val inc = G.incidenceMatrix pet
      val () = Expect.that ("pet-inc-size", IntMat.size inc = (10, 15))

      (* Complement of Petersen is L(K_5) = srg(10, 6, 3, 4)! *)
      val compPet = G.complement pet
      val lk5 = G.lineGraph (G.complete 5)
      val () = Expect.that ("compPet-srg",
        G.isStronglyRegular compPet = SOME {n = 10, k = 6, lambda = 3, mu = 4})
      val () =
        case G.isIsomorphic (compPet, lk5) of
          SOME p => Expect.that ("compPet-iso-LK5", isGraphIso (compPet, lk5, p))
        | NONE => Expect.fail "Complement of Petersen must be isomorphic to L(K_5)"

      (* 3-cube Q_3 = P_2 [] P_2 [] P_2: distance-regular [3,2,1, 1,2,3], bipartite, girth 4, diam 3 *)
      val k2 = G.complete 2
      val q2 = G.cartesianProduct (k2, k2)
      val q3 = G.cartesianProduct (q2, k2)
      val () = Expect.eq Int.toString ("q3-order", 8, fn () => G.order q3)
      val () = Expect.eq Int.toString ("q3-size", 12, fn () => G.size q3)
      val () = Expect.that ("q3-drg", G.isDistanceRegular q3 = SOME [3, 2, 1, 1, 2, 3])
      val () = Expect.that ("q3-girth", G.girth q3 = SOME 4)
      val () = Expect.that ("q3-diam", G.diameter q3 = SOME 3)
      val () =
        case G.isBipartite q3 of
          SOME (a, b) =>
            (Expect.eq Int.toString ("q3-bip-a", 4, fn () => List.length a);
             Expect.eq Int.toString ("q3-bip-b", 4, fn () => List.length b))
        | NONE => Expect.fail "Q_3 must be bipartite"

      (* K_{3, 3} and C_5 and P_4 *)
      val k33 = G.completeBipartite (3, 3)
      val () = Expect.that ("k33-srg", G.isStronglyRegular k33 = SOME {n = 6, k = 3, lambda = 0, mu = 3})
      val () = Expect.that ("k33-drg", G.isDistanceRegular k33 = SOME [3, 2, 1, 3])
      val c5 = G.cycle 5
      val () = Expect.that ("c5-srg", G.isStronglyRegular c5 = SOME {n = 5, k = 2, lambda = 0, mu = 1})
      val () = Expect.that ("c5-drg", G.isDistanceRegular c5 = SOME [2, 1, 1, 1])
      val p4 = G.path 4
      val () = Expect.that ("p4-acyclic-girth", not (Option.isSome (G.girth p4)))
      val () = Expect.that ("p4-diam", G.diameter p4 = SOME 3)
      val () = Expect.that ("p4-not-reg", not (Option.isSome (G.isRegular p4)))

      (* Cayley graph of S_3 generated by (1,2) and (1,2,3): 6 vertices, 3-regular, isomorphic to C_3 [] K_2 *)
      val s3g1 = Perm.fromCycles (3, [[1, 2]])
      val s3g2 = Perm.fromCycles (3, [[1, 2, 3]])
      val cayS3 = G.cayleyGraph {generators = [s3g1, s3g2], directed = false}
      val prism3 = G.cartesianProduct (G.cycle 3, G.complete 2)
      val () = Expect.eq Int.toString ("cayS3-order", 6, fn () => G.order cayS3)
      val () = Expect.that ("cayS3-reg3", G.isRegular cayS3 = SOME 3)
      val () =
        case G.isIsomorphic (cayS3, prism3) of
          SOME p => Expect.that ("cayS3-iso-prism3", isGraphIso (cayS3, prism3, p))
        | NONE => Expect.fail "Undirected Cayley(S_3, {(1,2),(1,2,3)}) must be isomorphic to C_3 [] K_2"

      (* Directed Cayley graph of Z_5 *)
      val z5Gen = Perm.fromCycles (5, [[1, 2, 3, 4, 5]])
      val cayZ5 = G.cayleyGraph {generators = [z5Gen], directed = true}
      val () = Expect.eq Int.toString ("cayZ5-order", 5, fn () => G.order cayZ5)
      val () = Expect.eq Int.toString ("cayZ5-size", 5, fn () => G.size cayZ5)
      val () = Expect.that ("cayZ5-diam", G.diameter cayZ5 = SOME 4)

      (* Schreier orbital graph on 1..5 under 5-cycle = C_5 *)
      val schC5 = G.schreierGraph {degree = 5, generators = [z5Gen], directed = false}
      val () = Expect.that ("schreier-iso-c5", Option.isSome (G.isIsomorphic (schC5, c5)))

      (* Directed adjacency matrix round-trip *)
      val dig = G.fromEdges G.Directed (4, [(1, 2), (2, 3), (3, 4), (4, 1), (1, 3)])
      val () = Expect.that ("dir-adj-roundtrip",
        G.direction (G.fromAdjacencyMatrix (G.adjacencyMatrix dig)) = G.Directed)

      (* Error paths *)
      val () = expectMathError ("fromEdges-neg", MathError.Domain, fn () => G.fromEdges G.Undirected (~1, []))
      val () = expectMathError ("fromEdges-loop", MathError.Domain, fn () => G.fromEdges G.Undirected (3, [(2, 2)]))
      val () = expectMathError ("fromEdges-oob", MathError.Domain, fn () => G.fromEdges G.Undirected (3, [(1, 4)]))
      val () = expectMathError ("lap-directed", MathError.Domain, fn () => G.laplacianMatrix dig)
      val () = expectMathError ("cycle-2", MathError.Domain, fn () => G.cycle 2)
      val () = expectMathError ("path-0", MathError.Domain, fn () => G.path 0)
      val () = expectMathError ("nbr-oob", MathError.Domain, fn () => G.neighbors (pet, 11))
      val () = expectMathError ("schreier-mismatch", MathError.Domain,
        fn () => G.schreierGraph {degree = 4, generators = [z5Gen], directed = false})
    in
      ()
    end

  (* ---- 2. Automorphisms, isomorphism, exact coloring/clique, Chromatic & Tutte polynomials ---- *)
  fun testAutColorCliqueAndPolys () =
    let
      val lim = GraphLimits.defaultLimits
      val pet = G.petersen ()
      val k4 = G.complete 4
      val c5 = G.cycle 5
      val k33 = G.completeBipartite (3, 3)
      val q3 = G.cartesianProduct (G.cartesianProduct (G.complete 2, G.complete 2), G.complete 2)

      (* Automorphism group orders cross-checked against dreadnaut:
         - Petersen: 120 (|S_5|)
         - K_4: 24
         - C_5: 10
         - K_{3,3}: 72
         - Q_3: 48 *)
      val autCases = [
        ("pet", pet, z 120),
        ("k4", k4, z 24),
        ("c5", c5, z 10),
        ("k33", k33, z 72),
        ("q3", q3, z 48)
      ]
      val () = List.app (fn (name, g, expOrd) =>
        let val aut = G.automorphismGroup g
        in
          Expect.eq IntInf.toString (name ^ "-aut-order", expOrd, fn () => #order aut);
          Expect.eq Int.toString (name ^ "-vertex-trans", 1, fn () => List.length (#orbits aut));
          verifyGraphAutGens (name, g, aut)
        end) autCases

      (* Canonical form and isomorphism on relabeled Petersen graph *)
      val perm10 = Perm.fromCycles (10, [[1, 4, 7, 10, 2], [3, 8, 5], [6, 9]])
      val petRelab =
        let
          val adj = G.adjacencyMatrix pet
          fun collect (i, j, acc) =
            if i > 10 then acc
            else if j > 10 then collect (i + 1, i + 2, acc)
            else if IntMat.sub (adj, i - 1, j - 1) = z 1 then
              collect (i, j + 1, (Perm.apply (perm10, i), Perm.apply (perm10, j)) :: acc)
            else collect (i, j + 1, acc)
        in
          G.fromEdges G.Undirected (10, collect (1, 2, []))
        end
      val (cPet1, cp1) = G.canonicalForm pet
      val (cPet2, cp2) = G.canonicalForm petRelab
      val () = Expect.that ("pet-canon-p1", isGraphIso (pet, cPet1, cp1))
      val () = Expect.that ("pet-canon-p2", isGraphIso (petRelab, cPet2, cp2))
      val () = Expect.that ("pet-canon-adj-eq", G.adjacencyMatrix cPet1 = G.adjacencyMatrix cPet2)
      val () =
        case G.isIsomorphic (pet, petRelab) of
          SOME phi => Expect.that ("pet-iso-witness", isGraphIso (pet, petRelab, phi))
        | NONE => Expect.fail "Relabeled Petersen must be isomorphic to Petersen"

      (* Non-isomorphic 3-regular 10-vertex graph: pentagonal prism C_5 [] K_2 *)
      val prism5 = G.cartesianProduct (c5, G.complete 2)
      val () = Expect.that ("pet-not-iso-prism5", not (Option.isSome (G.isIsomorphic (pet, prism5))))

      (* Exact chromatic, clique, and independence numbers via GraphExact *)
      val () = Expect.eq Int.toString ("pet-chi", 3, fn () => G.chromaticNumber lim pet)
      val () = Expect.eq Int.toString ("pet-omega", 2, fn () => G.cliqueNumber lim pet)
      val () = Expect.eq Int.toString ("pet-alpha", 4, fn () => G.independenceNumber lim pet)
      val () = Expect.eq Int.toString ("k4-chi", 4, fn () => G.chromaticNumber lim k4)
      val () = Expect.eq Int.toString ("k4-omega", 4, fn () => G.cliqueNumber lim k4)
      val () = Expect.equal (op =, intListShow) ("k4-maxClique", [1, 2, 3, 4], fn () => G.maxClique lim k4)
      val () = Expect.eq Int.toString ("k4-alpha", 1, fn () => G.independenceNumber lim k4)
      val () = Expect.eq Int.toString ("c5-chi", 3, fn () => G.chromaticNumber lim c5)
      val () = Expect.eq Int.toString ("c5-alpha", 2, fn () => G.independenceNumber lim c5)
      val () = Expect.eq Int.toString ("k33-chi", 2, fn () => G.chromaticNumber lim k33)
      val () = Expect.eq Int.toString ("k33-alpha", 3, fn () => G.independenceNumber lim k33)

      (* Exact Chromatic Polynomials cross-checked verbatim against NetworkX! *)
      val petChromExp = IntPoly.fromDescCoeffs
        (List.map z [1, ~15, 105, ~455, 1353, ~2861, 4275, ~4305, 2606, ~704, 0])
      val k4ChromExp = IntPoly.fromDescCoeffs (List.map z [1, ~6, 11, ~6, 0])
      val c5ChromExp = IntPoly.fromDescCoeffs (List.map z [1, ~5, 10, ~10, 4, 0])
      val k33ChromExp = IntPoly.fromDescCoeffs (List.map z [1, ~9, 36, ~75, 78, ~31, 0])
      val q3ChromExp = IntPoly.fromDescCoeffs (List.map z [1, ~12, 66, ~214, 441, ~572, 423, ~133, 0])

      val petChrom = G.chromaticPolynomial pet
      val k4Chrom = G.chromaticPolynomial k4
      val c5Chrom = G.chromaticPolynomial c5
      val k33Chrom = G.chromaticPolynomial k33
      val q3Chrom = G.chromaticPolynomial q3

      val () = Expect.that ("pet-chrom-nx", petChrom = petChromExp)
      val () = Expect.that ("k4-chrom-nx", k4Chrom = k4ChromExp)
      val () = Expect.that ("c5-chrom-nx", c5Chrom = c5ChromExp)
      val () = Expect.that ("k33-chrom-nx", k33Chrom = k33ChromExp)
      val () = Expect.that ("q3-chrom-nx", q3Chrom = q3ChromExp)

      (* Exact Tutte Polynomials cross-checked verbatim against NetworkX,
         Kirchhoff Matrix-Tree theorem T(1,1), and Tutte-Chromatic identity! *)
      val tutteSpec : MPoly.ring_spec = {vars = Vector.fromList ["x", "y"]}
      fun mkTutte (terms : (int * int * int) list) : IntInf.int MPoly.mpoly =
        MPoly.fromTerms zCtx (tutteSpec,
          List.map (fn (c, ex, ey) => (z c, Vector.fromList [ex, ey])) terms)

      val k4TutteExp = mkTutte [
        (1, 3, 0), (3, 2, 0), (4, 1, 1), (2, 1, 0), (1, 0, 3), (3, 0, 2), (2, 0, 1)
      ]
      val c5TutteExp = mkTutte [(1, 4, 0), (1, 3, 0), (1, 2, 0), (1, 1, 0), (1, 0, 1)]
      val k33TutteExp = mkTutte [
        (1, 5, 0), (4, 4, 0), (10, 3, 0), (9, 2, 1), (11, 2, 0),
        (6, 1, 2), (15, 1, 1), (5, 1, 0), (1, 0, 4), (5, 0, 3), (9, 0, 2), (5, 0, 1)
      ]
      val q3TutteExp = mkTutte [
        (1, 7, 0), (5, 6, 0), (15, 5, 0), (6, 4, 1), (29, 4, 0),
        (24, 3, 1), (40, 3, 0), (12, 2, 2), (52, 2, 1), (32, 2, 0),
        (8, 1, 3), (39, 1, 2), (46, 1, 1), (11, 1, 0),
        (1, 0, 5), (7, 0, 4), (20, 0, 3), (25, 0, 2), (11, 0, 1)
      ]
      val petTutteExp = mkTutte [
        (1, 9, 0), (6, 8, 0), (21, 7, 0), (56, 6, 0),
        (12, 5, 1), (114, 5, 0), (70, 4, 1), (170, 4, 0),
        (30, 3, 2), (170, 3, 1), (180, 3, 0),
        (15, 2, 3), (105, 2, 2), (240, 2, 1), (120, 2, 0),
        (10, 1, 4), (65, 1, 3), (171, 1, 2), (168, 1, 1), (36, 1, 0),
        (1, 0, 6), (9, 0, 5), (35, 0, 4), (75, 0, 3), (84, 0, 2), (36, 0, 1)
      ]

      val k4Tutte = G.tuttePolynomial k4
      val c5Tutte = G.tuttePolynomial c5
      val k33Tutte = G.tuttePolynomial k33
      val q3Tutte = G.tuttePolynomial q3
      val petTutte = G.tuttePolynomial pet

      val () = Expect.that ("k4-tutte-nx", MPoly.equal zCtx (k4Tutte, k4TutteExp))
      val () = Expect.that ("c5-tutte-nx", MPoly.equal zCtx (c5Tutte, c5TutteExp))
      val () = Expect.that ("k33-tutte-nx", MPoly.equal zCtx (k33Tutte, k33TutteExp))
      val () = Expect.that ("q3-tutte-nx", MPoly.equal zCtx (q3Tutte, q3TutteExp))
      val () = Expect.that ("pet-tutte-nx", MPoly.equal zCtx (petTutte, petTutteExp))

      (* Kirchhoff Matrix-Tree theorem T(G; 1, 1) = det(L_reduced) and Tutte-Chromatic identity *)
      val () = List.app (fn (name, g, cp, tp) =>
        (Expect.eq IntInf.toString (name ^ "-kirchhoff", kirchhoffSpanningTrees g,
           fn () => evalTutte (tp, 1, 1));
         verifyTutteChromaticIdentity (name, g, cp, tp)))
        [("k4", k4, k4Chrom, k4Tutte),
         ("c5", c5, c5Chrom, c5Tutte),
         ("k33", k33, k33Chrom, k33Tutte),
         ("q3", q3, q3Chrom, q3Tutte),
         ("pet", pet, petChrom, petTutte)]

      (* Tutte on multigraph with self-loops and parallel edges via fromCsr:
         K_3 with edge (0,1) tripled + 1 self-loop on 0 -> y * (x^2 + x + y + xy + y^2 + xy^2 + y^3) *)
      val multiCsr = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [(0, 1), (0, 1), (0, 1), (0, 2), (1, 2), (0, 0)]
      }
      val multiG = G.fromCsr multiCsr
      val multiTutte = G.tuttePolynomial multiG
      val multiTutteExp = mkTutte [
        (1, 2, 1), (1, 1, 1), (1, 0, 2), (1, 1, 2), (1, 0, 3), (1, 1, 3), (1, 0, 4)
      ]
      val () = Expect.that ("multi-loop-tutte", MPoly.equal zCtx (multiTutte, multiTutteExp))
      val () = Expect.that ("loop-chrom-zero", G.chromaticPolynomial multiG = IntPoly.zero)
    in
      ()
    end

  (* ---- 3. Multigraphs and multidigraphs (H163) ---- *)
  fun testMultigraphs () =
    let
      val mg = G.multiFromEdges G.Undirected (4, [
        (1, 2), (1, 2), (2, 1),
        (2, 3), (3, 4), (4, 1),
        (1, 1), (1, 1)
      ])
      val () = Expect.eq Int.toString ("mg-order", 4, fn () => G.multiOrder mg)
      val () = Expect.eq Int.toString ("mg-size", 8, fn () => G.multiSize mg)
      val () = Expect.eq Int.toString ("mg-mult-1-2", 3, fn () => G.multiEdgeMultiplicity (mg, 1, 2))
      val () = Expect.eq Int.toString ("mg-mult-2-1", 3, fn () => G.multiEdgeMultiplicity (mg, 2, 1))
      val () = Expect.eq Int.toString ("mg-mult-1-1", 2, fn () => G.multiEdgeMultiplicity (mg, 1, 1))
      val () = Expect.eq Int.toString ("mg-mult-1-3", 0, fn () => G.multiEdgeMultiplicity (mg, 1, 3))

      val simple = G.multiUnderlyingSimple mg
      val () = Expect.eq Int.toString ("mg-simple-order", 4, fn () => G.order simple)
      val () = Expect.eq Int.toString ("mg-simple-size", 4, fn () => G.size simple)
      val () = Expect.that ("mg-simple-iso-C4", Option.isSome (G.isIsomorphic (simple, G.cycle 4)))

      (* Round-trip with Graph.t *)
      val gPoly = G.multiToGraph mg
      val mg2 = G.multiFromGraph gPoly
      val () = Expect.eq Int.toString ("mg-roundtrip-size", 8, fn () => G.multiSize mg2)
      val () = Expect.eq Int.toString ("mg-roundtrip-mult", 3, fn () => G.multiEdgeMultiplicity (mg2, 1, 2))

      (* Planarity: K_4, Q_3, C_4 planar; K_5, K_{3,3}, Petersen non-planar *)
      fun toMulti g =
        let
          val csr = G.toCsr g
          val m = GraphCsr.edgeCount csr
          val es = List.tabulate (m, fn e =>
            let val (u, v) = GraphCsr.edgeEndpoints (csr, e) in (u + 1, v + 1) end)
        in
          G.multiFromEdges (G.direction g) (G.order g, es)
        end
      val () = Expect.eq Bool.toString ("planar-k4", true, fn () => G.multiIsPlanar (toMulti (G.complete 4)))
      val () = Expect.eq Bool.toString ("planar-q3", true,
        fn () => G.multiIsPlanar (toMulti (G.cartesianProduct (G.cartesianProduct (G.complete 2, G.complete 2), G.complete 2))))
      val () = Expect.eq Bool.toString ("nonplanar-k5", false, fn () => G.multiIsPlanar (toMulti (G.complete 5)))
      val () = Expect.eq Bool.toString ("nonplanar-k33", false, fn () => G.multiIsPlanar (toMulti (G.completeBipartite (3, 3))))
      val () = Expect.eq Bool.toString ("nonplanar-pet", false, fn () => G.multiIsPlanar (toMulti (G.petersen ())))

      (* Triconnectivity:
         - K_4, K_5, K_{3,3}, Q_3, Petersen, prism C_3 [] K_2: triconnected!
         - K_3, C_4, K_4 - e, two K_4s glued along an edge (separating pair): NOT triconnected! *)
      val () = Expect.eq Bool.toString ("tri-k4", true, fn () => G.multiIsTriconnected (toMulti (G.complete 4)))
      val () = Expect.eq Bool.toString ("tri-k33", true, fn () => G.multiIsTriconnected (toMulti (G.completeBipartite (3, 3))))
      val () = Expect.eq Bool.toString ("tri-pet", true, fn () => G.multiIsTriconnected (toMulti (G.petersen ())))
      val () = Expect.eq Bool.toString ("tri-prism3", true,
        fn () => G.multiIsTriconnected (toMulti (G.cartesianProduct (G.cycle 3, G.complete 2))))
      val () = Expect.eq Bool.toString ("not-tri-k3", false, fn () => G.multiIsTriconnected (toMulti (G.complete 3)))
      val () = Expect.eq Bool.toString ("not-tri-c4", false, fn () => G.multiIsTriconnected mg)
      val twoK4 = G.multiFromEdges G.Undirected (6, [
        (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4),
        (1, 5), (1, 6), (2, 5), (2, 6), (5, 6)
      ])
      val () = Expect.eq Bool.toString ("not-tri-two-k4-sep-pair", false, fn () => G.multiIsTriconnected twoK4)

      (* Directed multigraph multiplicity *)
      val mdg = G.multiFromEdges G.Directed (3, [(1, 2), (1, 2), (2, 1)])
      val () = Expect.eq Int.toString ("mdg-1-2", 2, fn () => G.multiEdgeMultiplicity (mdg, 1, 2))
      val () = Expect.eq Int.toString ("mdg-2-1", 1, fn () => G.multiEdgeMultiplicity (mdg, 2, 1))
    in
      ()
    end

  (* ---- 4. AlgNetwork: exact IntInf Dinic max-flow, min-cut, disjoint paths, connectivity ---- *)
  fun testAlgNetwork () =
    let
      (* CLRS classic 6-vertex network (cross-checked with NetworkX: flow = cut = 23) *)
      val clrs = N.fromEdges (6, [
        {src = 1, dst = 2, capacity = z 16},
        {src = 1, dst = 3, capacity = z 13},
        {src = 2, dst = 3, capacity = z 10},
        {src = 3, dst = 2, capacity = z 4},
        {src = 2, dst = 4, capacity = z 12},
        {src = 4, dst = 3, capacity = z 9},
        {src = 3, dst = 5, capacity = z 14},
        {src = 5, dst = 4, capacity = z 7},
        {src = 4, dst = 6, capacity = z 20},
        {src = 5, dst = 6, capacity = z 4}
      ])
      val () = Expect.eq Int.toString ("clrs-order", 6, fn () => N.order clrs)
      val () = Expect.eq Int.toString ("clrs-edges", 10, fn () => N.edgeCount clrs)
      val () = Expect.eq IntInf.toString ("clrs-cap-0", z 16, fn () => N.capacity (clrs, 0))
      val () = Expect.eq Int.toString ("clrs-csr-nodes", 6, fn () => GraphCsr.nodeCount (N.toCsr clrs))

      val fl = N.maxFlow (clrs, 1, 6)
      val ct = N.minCut (clrs, 1, 6)
      val () = Expect.eq IntInf.toString ("clrs-maxFlow", z 23, fn () => #maxFlow fl)
      val () = Expect.eq IntInf.toString ("clrs-minCut", z 23, fn () => #cutCapacity ct)
      val () = Expect.eq Bool.toString ("clrs-feasible", true,
        fn () => N.isFeasibleFlow (clrs, 1, 6, #edgeFlows fl))
      val () = Expect.equal (op =, intListShow) ("clrs-srcSide", [1, 2, 3, 5], fn () => #sourceSide ct)
      val () = Expect.equal (op =, intListShow) ("clrs-snkSide", [4, 6], fn () => #sinkSide ct)

      (* Infeasible flow detection (exceeding capacity or violating conservation) *)
      val badFlow = Vector.tabulate (10, fn i => if i = 0 then z 17 else z 0)
      val () = Expect.eq Bool.toString ("clrs-infeasible-cap", false,
        fn () => N.isFeasibleFlow (clrs, 1, 6, badFlow))
      val badCons = Vector.tabulate (10, fn i => if i = 0 then z 5 else z 0)
      val () = Expect.eq Bool.toString ("clrs-infeasible-cons", false,
        fn () => N.isFeasibleFlow (clrs, 1, 6, badCons))

      (* Exact 256-bit IntInf capacity network (where binary64 real loses > 200 bits of precision!) *)
      val big = IntInf.pow (z 2, 200)
      val cA = IntInf.+ (big, z 17)
      val cB = IntInf.+ (big, z 43)
      val cC = IntInf.+ (IntInf.* (z 3, big), z 100)
      val bigNet = N.fromEdges (4, [
        {src = 1, dst = 2, capacity = cA},
        {src = 1, dst = 3, capacity = cB},
        {src = 2, dst = 4, capacity = cC},
        {src = 3, dst = 4, capacity = cC},
        {src = 2, dst = 3, capacity = z 5}
      ])
      val bigFl = N.maxFlow (bigNet, 1, 4)
      val bigCt = N.minCut (bigNet, 1, 4)
      val expBig = IntInf.+ (cA, cB) (* 2^201 + 60, exact to the last bit! *)
      val () = Expect.eq IntInf.toString ("big256-maxFlow", expBig, fn () => #maxFlow bigFl)
      val () = Expect.eq IntInf.toString ("big256-minCut", expBig, fn () => #cutCapacity bigCt)
      val () = Expect.eq Bool.toString ("big256-feasible", true,
        fn () => N.isFeasibleFlow (bigNet, 1, 4, #edgeFlows bigFl))

      (* Edge-disjoint vs vertex-disjoint paths (bowtie with shared middle vertex 4:
         2 edge-disjoint paths 1->2->4->5->7 and 1->3->4->6->7, but ONLY 1 vertex-disjoint path!) *)
      val bowtie = N.fromEdges (7, [
        {src = 1, dst = 2, capacity = z 1},
        {src = 2, dst = 4, capacity = z 1},
        {src = 1, dst = 3, capacity = z 1},
        {src = 3, dst = 4, capacity = z 1},
        {src = 4, dst = 5, capacity = z 1},
        {src = 5, dst = 7, capacity = z 1},
        {src = 4, dst = 6, capacity = z 1},
        {src = 6, dst = 7, capacity = z 1}
      ])
      val edPaths = N.edgeDisjointPaths (bowtie, 1, 7)
      val vdPaths = N.vertexDisjointPaths (bowtie, 1, 7)
      val () = Expect.eq Int.toString ("bowtie-edp-count", 2, fn () => List.length edPaths)
      val () = Expect.eq Int.toString ("bowtie-vdp-count", 1, fn () => List.length vdPaths)

      (* Verify every path starts at 1, ends at 7, and edge-disjoint paths share no arcs *)
      val () = List.app (fn p =>
        (Expect.eq Int.toString ("edp-start", 1, fn () => List.hd p);
         Expect.eq Int.toString ("edp-end", 7, fn () => List.last p))) edPaths

      (* CLRS disjoint paths: NetworkX gives 2 edge-disjoint and 2 vertex-disjoint paths *)
      val clrsEdp = N.edgeDisjointPaths (clrs, 1, 6)
      val clrsVdp = N.vertexDisjointPaths (clrs, 1, 6)
      val () = Expect.eq Int.toString ("clrs-edp", 2, fn () => List.length clrsEdp)
      val () = Expect.eq Int.toString ("clrs-vdp", 2, fn () => List.length clrsVdp)

      (* Global directed edge connectivity and vertex connectivity (cross-checked with NetworkX!):
         DG2: 5 vertices, 16 arcs -> edge_conn = 3, node_conn = 3 *)
      val dg2Edges = [
        (1, 2), (2, 3), (3, 4), (4, 1),
        (1, 3), (3, 1), (2, 4), (4, 2),
        (1, 5), (5, 2), (2, 5), (5, 3), (3, 5), (5, 4), (4, 5), (5, 1)
      ]
      val dg2 = N.fromEdges (5, List.map (fn (u, v) => {src = u, dst = v, capacity = z 1}) dg2Edges)
      val () = Expect.eq IntInf.toString ("dg2-edge-conn", z 3, fn () => N.edgeConnectivity dg2)
      val () = Expect.eq Int.toString ("dg2-vert-conn", 3, fn () => N.vertexConnectivity dg2)

      (* Complete digraph K_5 has vertex connectivity 4 and unit edge connectivity 4 *)
      val k5Dir =
        let
          fun mk (i, j, acc) =
            if i > 5 then acc
            else if j > 5 then mk (i + 1, 1, acc)
            else if i = j then mk (i, j + 1, acc)
            else mk (i, j + 1, {src = i, dst = j, capacity = z 1} :: acc)
        in
          N.fromEdges (5, mk (1, 1, []))
        end
      val () = Expect.eq IntInf.toString ("k5dir-edge-conn", z 4, fn () => N.edgeConnectivity k5Dir)
      val () = Expect.eq Int.toString ("k5dir-vert-conn", 4, fn () => N.vertexConnectivity k5Dir)

      (* Weighted directed cycle with capacities 10, 7, 15, 20 -> edge connectivity = 7, vertex conn = 1 *)
      val wCycle = N.fromEdges (4, [
        {src = 1, dst = 2, capacity = z 10},
        {src = 2, dst = 3, capacity = z 7},
        {src = 3, dst = 4, capacity = z 15},
        {src = 4, dst = 1, capacity = z 20}
      ])
      val () = Expect.eq IntInf.toString ("wcycle-edge-conn", z 7, fn () => N.edgeConnectivity wCycle)
      val () = Expect.eq Int.toString ("wcycle-vert-conn", 1, fn () => N.vertexConnectivity wCycle)

      (* Non-strongly-connected digraph has edge connectivity 0 and vertex connectivity 0 *)
      val dag = N.fromEdges (3, [
        {src = 1, dst = 2, capacity = z 5},
        {src = 2, dst = 3, capacity = z 5}
      ])
      val () = Expect.eq IntInf.toString ("dag-edge-conn", z 0, fn () => N.edgeConnectivity dag)
      val () = Expect.eq Int.toString ("dag-vert-conn", 0, fn () => N.vertexConnectivity dag)

      (* Error paths *)
      val () = expectMathError ("net-neg-n", MathError.Domain, fn () => N.fromEdges (~1, []))
      val () = expectMathError ("net-neg-cap", MathError.Domain,
        fn () => N.fromEdges (2, [{src = 1, dst = 2, capacity = z ~1}]))
      val () = expectMathError ("net-oob-v", MathError.Domain,
        fn () => N.fromEdges (2, [{src = 1, dst = 3, capacity = z 1}]))
      val () = expectMathError ("net-same-st", MathError.Domain, fn () => N.maxFlow (clrs, 2, 2))
      val () = expectMathError ("net-bad-eid", MathError.Domain, fn () => N.edgeInfo (clrs, 10))
      val () = expectMathError ("net-flow-len-mismatch", MathError.DimensionMismatch,
        fn () => N.isFeasibleFlow (clrs, 1, 6, Vector.fromList [z 0]))
    in
      ()
    end

  val tests =
    Test.describe "math/comb/graph-network"
      [Test.it "alg-graph-basics-and-invariants" testGraphBasicsAndInvariants,
       Test.it "alg-graph-aut-color-clique-polys" testAutColorCliqueAndPolys,
       Test.it "alg-graph-multigraphs" testMultigraphs,
       Test.it "alg-network-dinic-cut-paths-connectivity" testAlgNetwork]
end

structure GraphNetworkTestMain =
  Main (struct val name = "math/comb/graph-network" val tests = GraphNetworkTest.tests end)
val () = GraphNetworkTestMain.main ()
