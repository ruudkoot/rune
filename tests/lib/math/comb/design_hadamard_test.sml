(* libraries: test/unit collections random rational graph graph/exact math/algebra math/nt math/poly math/linalg sparse/exact math/comb *)
(* Comprehensive unit tests for lib/math/comb Design (H160) and Hadamard (H161):
   t-designs, BIBDs, STS (Bose & Skolem), Witt designs S(5,6,12)..S(2,3,9) and
   S(5,8,24)..S(2,5,21), PG(2,q), AG(2,q), difference sets, derived/residual/
   dual/complement/restriction, Levi/block/point graphs, resolutions, nauty
   automorphism groups with explicit 1-based right-action verification,
   Hadamard Sylvester/Paley I/Paley II/Williamson/Kronecker, normalization,
   4-profiles, McKay canonical form, equivalence witnesses, and Hadamard 2-designs. *)

structure DesignHadamardTest =
struct
  structure D = Design
  structure H = Hadamard

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (a :: sa, b :: sb) =
        case Int.compare (a, b) of
          EQUAL => cmpIntList (sa, sb)
        | ord => ord

  fun sortBlocks (bs : int list list) : int list list =
    ListSort.sort cmpIntList (List.map (ListSort.sort Int.compare) bs)

  (* Apply 1-based right-action Perm.t to every point of a design's blocks. *)
  fun permuteDesign (d : D.t, p : Perm.t) : D.t =
    D.fromBlocks (D.numPoints d,
      List.map (fn blk => List.map (fn x => Perm.apply (p, x)) blk) (D.blocks d))

  (* Check that p is a right-action isomorphism d1 -> d2. *)
  fun isDesignIso (d1 : D.t, d2 : D.t, p : Perm.t) : bool =
    D.numPoints d1 = D.numPoints d2
    andalso sortBlocks (D.blocks (permuteDesign (d1, p))) = sortBlocks (D.blocks d2)

  (* Verify every generator in aut_group fixes d under 1-based right action,
     and that products of generators also fix d. *)
  fun verifyDesignAutGens (label : string, d : D.t, aut : D.aut_group) : unit =
    let
      val gens = #generators aut
      val () = List.app (fn g =>
        (Expect.eq Int.toString (label ^ "-gen-deg", D.numPoints d, fn () => Perm.degree g);
         Expect.that (label ^ "-gen-preserves", isDesignIso (d, d, g)))) gens
      val () =
        case gens of
          g1 :: g2 :: _ =>
            Expect.that (label ^ "-gen-prod-preserves",
              isDesignIso (d, d, Perm.compose (g1, g2)))
        | _ => ()
    in
      ()
    end

  (* Verify a Hadamard equivalence transform satisfies:
       H2[i^rowPerm - 1, j^colPerm - 1] = rowSigns[i-1] * H1[i-1, j-1] * colSigns[j-1] *)
  fun verifyHadamardTransform (h1 : H.t, h2 : H.t, tr : H.equiv_transform) : bool =
    let
      val n = H.order h1
      val m1 = H.toIntMat h1
      val m2 = H.toIntMat h2
      val rp = #rowPerm tr
      val cp = #colPerm tr
      val rs = #rowSigns tr
      val cs = #colSigns tr
      fun check (i, j) =
        if i > n then true
        else if j > n then check (i + 1, 1)
        else
          let
            val i' = Perm.apply (rp, i)
            val j' = Perm.apply (cp, j)
            val lhs = IntMat.sub (m2, i' - 1, j' - 1)
            val rhs =
              IntInf.* (IntInf.* (z (Vector.sub (rs, i - 1)), IntMat.sub (m1, i - 1, j - 1)),
                        z (Vector.sub (cs, j - 1)))
          in
            lhs = rhs andalso check (i, j + 1)
          end
    in
      n = H.order h2 andalso Vector.length rs = n andalso Vector.length cs = n
      andalso Perm.degree rp = n andalso Perm.degree cp = n
      andalso check (1, 1)
    end

  (* Verify a degree-2n right-action Perm.t is a genuine signed-row automorphism of H:
     1..n = +row_1..+row_n, n+1..2n = -row_1..-row_n. *)
  fun verifyHadamardRowAut (h : H.t, p : Perm.t) : bool =
    let
      val n = H.order h
      val m = H.toIntMat h
      (* Check antipodal pairing: (n + i)^p = antipode(i^p) *)
      fun anti u = if u <= n then u + n else u - n
      fun checkAnti i =
        if i > n then true
        else Perm.apply (p, n + i) = anti (Perm.apply (p, i)) andalso checkAnti (i + 1)
      (* Form P * H where row i' gets sr * row_i *)
      val ph =
        let
          val grid = Array.tabulate (n, fn _ => Array.array (n, z 0))
          fun fill i =
            if i > n then ()
            else
              let
                val img = Perm.apply (p, i)
                val (i', sr) = if img <= n then (img, z 1) else (img - n, z ~1)
                fun fillCol j =
                  if j >= n then ()
                  else (Array.update (Array.sub (grid, i' - 1), j,
                                      IntInf.* (sr, IntMat.sub (m, i - 1, j)));
                        fillCol (j + 1))
              in
                fillCol 0; fill (i + 1)
              end
          val () = fill 1
        in
          Vector.tabulate (n, fn r => Array.vector (Array.sub (grid, r)))
        end
      (* Check columns of P*H are a signed permutation of columns of H *)
      fun colVec (rowsV : IntInf.int vector vector, j : int) : int list =
        List.tabulate (n, fn i => IntInf.toInt (Vector.sub (Vector.sub (rowsV, i), j)))
      fun normCol (xs : int list) : int list =
        case xs of
          [] => []
        | x :: _ => if x < 0 then List.map Int.~ xs else xs
      val origRows = IntMat.toRows m
      val origCols = ListSort.sort cmpIntList (List.tabulate (n, fn j => normCol (colVec (origRows, j))))
      val newCols = ListSort.sort cmpIntList (List.tabulate (n, fn j => normCol (colVec (ph, j))))
    in
      Perm.degree p = 2 * n andalso checkAnti 1 andalso origCols = newCols
    end

  (* ---- 1. Designs: construction, incidence matrices, difference sets, STS, PG, AG ---- *)
  fun testDesignConstructions () =
    let
      (* Fano plane via difference set {0, 1, 3} mod 7 and via PG(2, 2) *)
      val fanoDiff = D.differenceSet {modulus = 7, blocks = [[0, 1, 3]]}
      val fanoPg = D.projectivePlane 2
      val () = Expect.eq Int.toString ("fano-v", 7, fn () => D.numPoints fanoDiff)
      val () = Expect.eq Int.toString ("fano-b", 7, fn () => D.numBlocks fanoDiff)
      val () = Expect.eq Bool.toString ("fano-simple", true, fn () => D.isSimple fanoDiff)
      val () = Expect.that ("fano-uniform", D.isUniform fanoDiff = SOME 3)
      val () = Expect.that ("fano-isDesign2",
        D.isDesign (fanoDiff, 2) = SOME {t = 2, v = 7, k = 3, lambda = 1})
      val () = Expect.that ("fano-isBalanced",
        D.isBalanced fanoDiff = SOME {t = 2, v = 7, k = 3, lambda = 1})
      val () = Expect.eq Bool.toString ("fano-isSymmetric", true, fn () => D.isSymmetric fanoDiff)
      val () = Expect.eq Bool.toString ("fano-isSteiner2", true, fn () => D.isSteiner (fanoDiff, 2))
      val () = Expect.eq Bool.toString ("fano-not-Steiner3", false, fn () => D.isSteiner (fanoDiff, 3))
      val () = Expect.that ("fano-params",
        D.designParameters fanoDiff = SOME {t = 2, v = 7, k = 3, lambda = 1})
      val () = Expect.equal (op =, intListShow) ("fano-degs", [3, 3, 3, 3, 3, 3, 3],
        fn () => D.pointDegrees fanoDiff)
      val () = Expect.equal (op =, intListShow) ("fano-bsizes", [3, 3, 3, 3, 3, 3, 3],
        fn () => D.blockSizes fanoDiff)

      (* Incidence matrix round-trip *)
      val m = D.incidenceMatrix fanoDiff
      val () = Expect.that ("fano-inc-roundtrip", D.fromIncidenceMatrix m = fanoDiff)
      val () = Expect.that ("fano-dual-inc",
        D.incidenceMatrix (D.dual fanoDiff) = IntMat.transpose m)

      (* Fano from differenceSet is isomorphic to PG(2, 2) and to STS(7) *)
      val sts7 = D.steinerTriple 7
      val () =
        case D.isIsomorphic (fanoDiff, fanoPg) of
          SOME p => Expect.that ("fano-diff-iso-pg2", isDesignIso (fanoDiff, fanoPg, p))
        | NONE => Expect.fail "fanoDiff should be isomorphic to PG(2, 2)"
      val () =
        case D.isIsomorphic (fanoPg, sts7) of
          SOME p => Expect.that ("fano-pg2-iso-sts7", isDesignIso (fanoPg, sts7, p))
        | NONE => Expect.fail "PG(2, 2) should be isomorphic to STS(7)"

      (* PG(2, q) and AG(2, q) across primes and prime powers q = 2, 3, 4, 5, 7, 8, 9 *)
      val () = List.app (fn q =>
        let
          val pg = D.projectivePlane q
          val ag = D.affinePlane q
          val vPg = q * q + q + 1
          val vAg = q * q
        in
          Expect.eq Int.toString ("pg-v-" ^ Int.toString q, vPg, fn () => D.numPoints pg);
          Expect.eq Int.toString ("pg-b-" ^ Int.toString q, vPg, fn () => D.numBlocks pg);
          Expect.that ("pg-isDesign2-" ^ Int.toString q,
            D.isDesign (pg, 2) = SOME {t = 2, v = vPg, k = q + 1, lambda = 1});
          Expect.eq Bool.toString ("pg-sym-" ^ Int.toString q, true, fn () => D.isSymmetric pg);
          Expect.eq Int.toString ("ag-v-" ^ Int.toString q, vAg, fn () => D.numPoints ag);
          Expect.eq Int.toString ("ag-b-" ^ Int.toString q, q * q + q, fn () => D.numBlocks ag);
          Expect.that ("ag-isDesign2-" ^ Int.toString q,
            D.isDesign (ag, 2) = SOME {t = 2, v = vAg, k = q, lambda = 1})
        end) [2, 3, 4, 5, 7, 8, 9]

      (* Deleting one line from PG(2, 3) via restriction yields AG(2, 3) *)
      val pg3 = D.projectivePlane 3
      val ag3 = D.affinePlane 3
      val line0 = List.hd (D.blocks pg3)
      val keepPts = List.filter (fn p => not (List.exists (fn x => x = p) line0))
                                (List.tabulate (D.numPoints pg3, fn i => i + 1))
      val restPg3 = D.restriction (pg3, keepPts)
      val () =
        case D.isIsomorphic (restPg3, ag3) of
          SOME p => Expect.that ("pg3-minus-line-iso-ag3", isDesignIso (restPg3, ag3, p))
        | NONE => Expect.fail "PG(2,3) minus a line must be isomorphic to AG(2,3)"

      (* Bose & Skolem Steiner Triple Systems STS(v) for v in {1, 3, 7, 9, 13, 15, 19, 21, 25, 27} *)
      val () = List.app (fn v =>
        let
          val sts = D.steinerTriple v
          val expB = (v * (v - 1)) div 6
        in
          Expect.eq Int.toString ("sts-v-" ^ Int.toString v, v, fn () => D.numPoints sts);
          Expect.eq Int.toString ("sts-b-" ^ Int.toString v, expB, fn () => D.numBlocks sts);
          Expect.eq Bool.toString ("sts-simple-" ^ Int.toString v, true, fn () => D.isSimple sts);
          if v >= 3 then
            Expect.eq Bool.toString ("sts-isSteiner2-" ^ Int.toString v, true,
              fn () => D.isSteiner (sts, 2))
          else ()
        end) [1, 3, 7, 9, 13, 15, 19, 21, 25, 27]

      (* Complement, derived, residual, and associated graphs *)
      val fanoComp = D.complement fanoPg
      val () = Expect.that ("fano-comp-params",
        D.isDesign (fanoComp, 2) = SOME {t = 2, v = 7, k = 4, lambda = 2})
      val fanoRes = D.residual (fanoPg, 1)
      val () = Expect.eq Int.toString ("fano-res-v", 6, fn () => D.numPoints fanoRes)
      val () = Expect.eq Int.toString ("fano-res-b", 4, fn () => D.numBlocks fanoRes)
      val fanoDer = D.derived (fanoPg, 1)
      val () = Expect.eq Int.toString ("fano-der-v", 6, fn () => D.numPoints fanoDer)
      val () = Expect.eq Int.toString ("fano-der-b", 3, fn () => D.numBlocks fanoDer)

      (* Associated graphs of Fano plane:
         - pointGraph = K_7 (21 edges)
         - blockGraph = K_7 (21 edges)
         - incidenceGraph = Heawood graph (14 vertices, 21 edges, bipartite 3-regular) *)
      val pg = D.pointGraph fanoPg
      val bg = D.blockGraph fanoPg
      val ig = D.incidenceGraph fanoPg
      val () = Expect.eq Int.toString ("fano-ptGraph-n", 7, fn () => GraphCsr.nodeCount pg)
      val () = Expect.eq Int.toString ("fano-ptGraph-m", 21, fn () => GraphCsr.edgeCount pg)
      val () = Expect.eq Int.toString ("fano-blkGraph-n", 7, fn () => GraphCsr.nodeCount bg)
      val () = Expect.eq Int.toString ("fano-blkGraph-m", 21, fn () => GraphCsr.edgeCount bg)
      val () = Expect.eq Int.toString ("fano-incGraph-n", 14, fn () => GraphCsr.nodeCount ig)
      val () = Expect.eq Int.toString ("fano-incGraph-m", 21, fn () => GraphCsr.edgeCount ig)

      (* Non-simple design detection & faithful automorphism group *)
      val dupD = D.fromBlocks (4, [[1, 2], [1, 2], [3, 4]])
      val () = Expect.eq Bool.toString ("dup-not-simple", false, fn () => D.isSimple dupD)
      val dupAut = D.automorphismGroup dupD
      (* Point group swaps {1,2} (2) and {3,4} (2), cannot swap {1,2} with {3,4} because mult 2 <> 1! *)
      val () = Expect.eq IntInf.toString ("dup-aut-order", z 4, fn () => #order dupAut)
      val () = verifyDesignAutGens ("dup", dupD, dupAut)

      (* Error paths *)
      val () = expectMathError ("fromBlocks-neg-v", MathError.Domain, fn () => D.fromBlocks (~1, []))
      val () = expectMathError ("fromBlocks-oob", MathError.Domain, fn () => D.fromBlocks (3, [[1, 4]]))
      val () = expectMathError ("fromInc-bad-entry", MathError.Domain,
        fn () => D.fromIncidenceMatrix (IntMat.fromRows (Vector.fromList [Vector.fromList [z 2]])))
      val () = expectMathError ("diffSet-zero-mod", MathError.Domain,
        fn () => D.differenceSet {modulus = 0, blocks = []})
      val () = expectMathError ("sts-bad-v", MathError.Domain, fn () => D.steinerTriple 5)
      val () = expectMathError ("sts-budget", MathError.Budget, fn () => D.steinerTriple 601)
      val () = expectMathError ("witt-bad-n", MathError.Domain, fn () => D.wittDesign 13)
      val () = expectMathError ("pg-non-pp", MathError.Domain, fn () => D.projectivePlane 6)
      val () = expectMathError ("ag-non-pp", MathError.Domain, fn () => D.affinePlane 6)
      val () = expectMathError ("isDesign-neg", MathError.Domain, fn () => D.isDesign (fanoPg, ~1))
      val () = expectMathError ("isSteiner-zero", MathError.Domain, fn () => D.isSteiner (fanoPg, 0))
      val () = expectMathError ("derived-oob", MathError.Domain, fn () => D.derived (fanoPg, 8))
      val () = expectMathError ("residual-oob", MathError.Domain, fn () => D.residual (fanoPg, 0))
      val () = expectMathError ("restriction-oob", MathError.Domain, fn () => D.restriction (fanoPg, [1, 9]))
    in
      ()
    end

  (* ---- 2. Witt designs, resolutions, and nauty automorphism groups ---- *)
  fun testWittResolutionsAndAut () =
    let
      (* All 8 classical Witt designs verified for exact (t, v, k, lambda) and block counts! *)
      val wittSpecs = [
        (12, 5, 6, 132),
        (11, 4, 5, 66),
        (10, 3, 4, 30),
        (9,  2, 3, 12),
        (24, 5, 8, 759),
        (23, 4, 7, 253),
        (22, 3, 6, 77),
        (21, 2, 5, 21)
      ]
      val () = List.app (fn (n, tExp, kExp, bExp) =>
        let val w = D.wittDesign n
        in
          Expect.eq Int.toString ("witt-v-" ^ Int.toString n, n, fn () => D.numPoints w);
          Expect.eq Int.toString ("witt-b-" ^ Int.toString n, bExp, fn () => D.numBlocks w);
          Expect.eq Bool.toString ("witt-simple-" ^ Int.toString n, true, fn () => D.isSimple w);
          Expect.that ("witt-params-" ^ Int.toString n,
            D.isDesign (w, tExp) = SOME {t = tExp, v = n, k = kExp, lambda = 1});
          Expect.eq Bool.toString ("witt-steiner-" ^ Int.toString n, true,
            fn () => D.isSteiner (w, tExp))
        end) wittSpecs

      (* Witt 21 is isomorphic to PG(2, 4); Witt 9 is isomorphic to AG(2, 3) *)
      val w21 = D.wittDesign 21
      val pg4 = D.projectivePlane 4
      val () =
        case D.isIsomorphic (w21, pg4) of
          SOME p => Expect.that ("witt21-iso-pg4", isDesignIso (w21, pg4, p))
        | NONE => Expect.fail "Witt S(2,5,21) must be isomorphic to PG(2,4)"

      val w9 = D.wittDesign 9
      val ag3 = D.affinePlane 3
      val () =
        case D.isIsomorphic (w9, ag3) of
          SOME p => Expect.that ("witt9-iso-ag3", isDesignIso (w9, ag3, p))
        | NONE => Expect.fail "Witt S(2,3,9) must be isomorphic to AG(2,3)"

      (* Automorphism groups cross-checked with local nauty (dreadnaut):
         - Fano PG(2, 2): |PSL(3, 2)| = 168
         - AG(2, 3): |AGL(2, 3)| = 432
         - Witt S(3, 4, 10): |PGammaL(2, 9)| = 1440
         - Witt S(4, 5, 11): |M_11| = 7920
         - Witt S(5, 6, 12): |M_12| = 95040 *)
      val fano = D.projectivePlane 2
      val fanoAut = D.automorphismGroup fano
      val () = Expect.eq IntInf.toString ("fano-aut-order", z 168, fn () => #order fanoAut)
      val () = Expect.eq Int.toString ("fano-transitive", 1, fn () => List.length (#orbits fanoAut))
      val () = verifyDesignAutGens ("fano", fano, fanoAut)

      val ag3Aut = D.automorphismGroup ag3
      val () = Expect.eq IntInf.toString ("ag3-aut-order", z 432, fn () => #order ag3Aut)
      val () = verifyDesignAutGens ("ag3", ag3, ag3Aut)

      val w10 = D.wittDesign 10
      val w10Aut = D.automorphismGroup w10
      val () = Expect.eq IntInf.toString ("witt10-aut-order", z 1440, fn () => #order w10Aut)
      val () = verifyDesignAutGens ("witt10", w10, w10Aut)

      val w11 = D.wittDesign 11
      val w11Aut = D.automorphismGroup w11
      val () = Expect.eq IntInf.toString ("witt11-aut-order", z 7920, fn () => #order w11Aut)
      val () = verifyDesignAutGens ("witt11", w11, w11Aut)

      val w12 = D.wittDesign 12
      val w12Aut = D.automorphismGroup w12
      val () = Expect.eq IntInf.toString ("witt12-aut-order", z 95040, fn () => #order w12Aut)
      val () = Expect.eq Int.toString ("witt12-5-transitive", 1, fn () => List.length (#orbits w12Aut))
      val () = verifyDesignAutGens ("witt12", w12, w12Aut)

      (* Canonical form idempotence & invariance under arbitrary relabeling *)
      val perm12 = Perm.fromCycles (12, [[1, 5, 9, 2, 12], [3, 7, 11], [4, 10]])
      val w12Perm = permuteDesign (w12, perm12)
      val (c1, p1) = D.canonicalForm w12
      val (c2, p2) = D.canonicalForm w12Perm
      val () = Expect.that ("witt12-canon-eq", c1 = c2)
      val () = Expect.that ("witt12-canon-p1", isDesignIso (w12, c1, p1))
      val () = Expect.that ("witt12-canon-p2", isDesignIso (w12Perm, c2, p2))
      val () = Expect.that ("witt12-canon-idem", #1 (D.canonicalForm c1) = c1)

      (* Resolutions and parallel classes *)
      (* AG(2, 3) has 4 parallel classes and is resolvable *)
      val ag3Pcs = D.parallelClasses ag3
      val () = Expect.eq Int.toString ("ag3-num-pclasses", 4, fn () => List.length ag3Pcs)
      val () = Expect.eq Bool.toString ("ag3-resolvable", true, fn () => D.isResolvable ag3)
      val () =
        case D.resolution ag3 of
          NONE => Expect.fail "AG(2,3) must have a resolution"
        | SOME res =>
            let
              val flat = List.concat res
            in
              Expect.eq Int.toString ("ag3-res-classes", 4, fn () => List.length res);
              Expect.that ("ag3-res-all-blocks", sortBlocks flat = sortBlocks (D.blocks ag3));
              List.app (fn cls =>
                Expect.equal (op =, intListShow) ("ag3-res-part", [1, 2, 3, 4, 5, 6, 7, 8, 9],
                  fn () => ListSort.sort Int.compare (List.concat cls))) res
            end

      (* AG(2, 4) has 5 parallel classes and is resolvable *)
      val ag4 = D.affinePlane 4
      val () = Expect.eq Int.toString ("ag4-num-pclasses", 5, fn () => List.length (D.parallelClasses ag4))
      val () = Expect.eq Bool.toString ("ag4-resolvable", true, fn () => D.isResolvable ag4)

      (* Fano plane is NOT resolvable (3 does not divide 7, and 0 parallel classes) *)
      val () = Expect.eq Int.toString ("fano-num-pclasses", 0, fn () => List.length (D.parallelClasses fano))
      val () = Expect.eq Bool.toString ("fano-not-resolvable", false, fn () => D.isResolvable fano)

      (* K_6 (2-(6, 2, 1) complete graph design) has 15 parallel classes (perfect matchings) and 1-factorization *)
      val k6Pairs =
        let
          fun go (i, j, acc) =
            if i > 6 then List.rev acc
            else if j > 6 then go (i + 1, i + 2, acc)
            else go (i, j + 1, [i, j] :: acc)
        in
          D.fromBlocks (6, go (1, 2, []))
        end
      val () = Expect.eq Int.toString ("k6-pclasses", 15, fn () => List.length (D.parallelClasses k6Pairs))
      val () = Expect.eq Bool.toString ("k6-resolvable", true, fn () => D.isResolvable k6Pairs)
      val () =
        case D.resolution k6Pairs of
          NONE => Expect.fail "K_6 must admit a 1-factorization resolution"
        | SOME res =>
            (Expect.eq Int.toString ("k6-res-count", 5, fn () => List.length res);
             Expect.that ("k6-res-exact-blocks", sortBlocks (List.concat res) = sortBlocks (D.blocks k6Pairs)))
    in
      ()
    end

  (* ---- 3. Hadamard matrices: constructions, normalization, 4-profiles, McKay canon & auts ---- *)
  fun testHadamard () =
    let
      (* Sylvester H_1, H_2, H_4, H_8, H_16 *)
      val () = List.app (fn k =>
        let
          val h = H.sylvester k
          val m = H.toIntMat h
          val n = H.order h
        in
          Expect.eq Bool.toString ("sylv-valid-" ^ Int.toString k, true, fn () => H.isHadamard m);
          Expect.eq Bool.toString ("sylv-norm-" ^ Int.toString k, true, fn () => H.isNormalized h);
          Expect.that ("sylv-orth-" ^ Int.toString k,
            IntMat.mul (m, IntMat.transpose m) = IntMat.scale (z n, IntMat.identity n));
          Expect.that ("sylv-roundtrip-" ^ Int.toString k, H.fromIntMat m = h)
        end) [0, 1, 2, 3, 4]

      (* Paley Type I: q = 3 (n=4), 7 (n=8), 11 (n=12), 19 (n=20), 23 (n=24), 27=3^3 (n=28) *)
      val () = List.app (fn q =>
        let
          val h = H.paley1 (z q)
          val m = H.toIntMat h
        in
          Expect.eq Int.toString ("paley1-ord-" ^ Int.toString q, q + 1, fn () => H.order h);
          Expect.eq Bool.toString ("paley1-valid-" ^ Int.toString q, true, fn () => H.isHadamard m);
          Expect.eq Bool.toString ("paley1-norm-" ^ Int.toString q, true, fn () => H.isNormalized h)
        end) [3, 7, 11, 19, 23, 27]

      (* Paley Type II: q = 5 (n=12), 9=3^2 (n=20), 13 (n=28), 17 (n=36) *)
      val () = List.app (fn q =>
        let
          val h = H.paley2 (z q)
          val m = H.toIntMat h
        in
          Expect.eq Int.toString ("paley2-ord-" ^ Int.toString q, 2 * (q + 1), fn () => H.order h);
          Expect.eq Bool.toString ("paley2-valid-" ^ Int.toString q, true, fn () => H.isHadamard m)
        end) [5, 9, 13, 17]

      (* Williamson construction for m = 3 -> H_12!
         Classic circulant symmetric Williamson matrices of order 3:
           A = [[1,1,1],[1,1,1],[1,1,1]] (J_3),
           B = C = D = [[1,-1,-1],[-1,1,-1],[-1,-1,1]] (2*I_3 - J_3).
         Check: A^2 = 3*J_3; B^2 = (2I - J)^2 = 4I - 4J + 3J = 4I - J.
         A^2 + B^2 + C^2 + D^2 = 3J + 3*(4I - J) = 12*I_3! *)
      val j3 = IntMat.tabulate (3, 3, fn _ => z 1)
      val w3 = IntMat.tabulate (3, 3, fn (i, j) => if i = j then z 1 else z ~1)
      val h12Will = H.williamson (j3, w3, w3, w3)
      val () = Expect.eq Int.toString ("will12-ord", 12, fn () => H.order h12Will)
      val () = Expect.eq Bool.toString ("will12-valid", true, fn () => H.isHadamard (H.toIntMat h12Will))

      (* Unique equivalence class of order 12: Paley I(11) ~ Paley II(5) ~ Williamson(3) ~ transpose! *)
      val h12P1 = H.paley1 (z 11)
      val h12P2 = H.paley2 (z 5)
      val () = Expect.eq Bool.toString ("h12-p1-eq-p2", true, fn () => H.isEquivalent (h12P1, h12P2))
      val () = Expect.eq Bool.toString ("h12-p1-eq-will", true, fn () => H.isEquivalent (h12P1, h12Will))
      val () = Expect.eq Bool.toString ("h12-p1-eq-trans", true, fn () => H.isEquivalent (h12P1, H.transpose h12P1))
      val () = Expect.that ("h12-canon-p1-eq-p2", H.canonicalForm h12P1 = H.canonicalForm h12P2)
      val () = Expect.that ("h12-canon-p1-eq-will", H.canonicalForm h12P1 = H.canonicalForm h12Will)
      val () = Expect.that ("h12-canon-idem", H.canonicalForm (H.canonicalForm h12P1) = H.canonicalForm h12P1)
      val () = Expect.eq Bool.toString ("h12-canon-normalized", true, fn () => H.isNormalized (H.canonicalForm h12P1))

      (* Verify explicit signed-permutation equivalence witnesses! *)
      val () =
        case H.equivalenceTransform (h12P1, h12P2) of
          SOME tr => Expect.that ("h12-p1-p2-witness", verifyHadamardTransform (h12P1, h12P2, tr))
        | NONE => Expect.fail "H12 Paley I and Paley II must be equivalent"
      val () =
        case H.equivalenceTransform (h12P1, h12Will) of
          SOME tr => Expect.that ("h12-p1-will-witness", verifyHadamardTransform (h12P1, h12Will, tr))
        | NONE => Expect.fail "H12 Paley I and Williamson must be equivalent"

      (* 4-profiles:
         - H_12 has unique 4-profile [(4, 495)] (C(12, 4) = 495)
         - H_16 Sylvester (Hall class I) has [(0, 1680), (16, 140)]
         - H_16 Hall class II (multiplying col 0 of block-row 3 by -1 in H_4 (x) H_4) is INEQUIVALENT! *)
      val () = Expect.that ("h12-profile4", H.profile4 h12P1 = [(4, 495)])
      val h16Class1 = H.sylvester 4
      val () = Expect.that ("h16-sylv-profile4", H.profile4 h16Class1 = [(0, 1680), (16, 140)])

      val h16Class1Mat = H.toIntMat h16Class1
      val h16Class2Mat =
        IntMat.tabulate (16, 16, fn (i, j) =>
          let val v = IntMat.sub (h16Class1Mat, i, j)
          in if i >= 12 andalso (j mod 4 = 0) then IntInf.~ v else v end)
      val h16Class2 = H.fromIntMat h16Class2Mat
      val () = Expect.eq Bool.toString ("h16-class2-valid", true, fn () => H.isHadamard h16Class2Mat)
      val () = Expect.that ("h16-profiles-differ", H.profile4 h16Class1 <> H.profile4 h16Class2)
      val () = Expect.eq Bool.toString ("h16-class1-neq-class2", false,
        fn () => H.isEquivalent (h16Class1, h16Class2))
      val () = Expect.that ("h16-equiv-NONE",
        not (Option.isSome (H.equivalenceTransform (h16Class1, h16Class2))))
      val () = Expect.that ("h16-canon-differ",
        H.canonicalForm h16Class1 <> H.canonicalForm h16Class2)

      (* Kronecker product check: H_2 (x) H_4 ~ H_8 *)
      val h8Kron = H.kronecker (H.sylvester 1, H.sylvester 2)
      val () = Expect.eq Bool.toString ("h8-kron-eq-sylv3", true,
        fn () => H.isEquivalent (h8Kron, H.sylvester 3))

      (* Normalization preserves equivalence and sets row 0 & col 0 to +1 *)
      val h12P2Norm = H.normalize h12P2
      val () = Expect.eq Bool.toString ("h12-p2-norm-ok", true, fn () => H.isNormalized h12P2Norm)
      val () = Expect.eq Bool.toString ("h12-p2-norm-equiv", true, fn () => H.isEquivalent (h12P2, h12P2Norm))

      (* Hadamard automorphism groups cross-checked with local nauty (dreadnaut) & bliss:
         - H_1: |Aut| = 2
         - H_2: |Aut| = 8
         - H_4: |Aut| = 192
         - H_8: |Aut| = 21504
         - H_12: |Aut| = 190080 (= 2 * |M_12|) *)
      val autCases = [
        ("H1", H.sylvester 0, z 2),
        ("H2", H.sylvester 1, z 8),
        ("H4", H.sylvester 2, z 192),
        ("H8", H.sylvester 3, z 21504),
        ("H12", h12P1, z 190080)
      ]
      val () = List.app (fn (name, h, expOrd) =>
        let val aut = H.automorphismGroup h
        in
          Expect.eq IntInf.toString (name ^ "-aut-order", expOrd, fn () => #order aut);
          List.app (fn g =>
            Expect.that (name ^ "-gen-valid", verifyHadamardRowAut (h, g))) (#generators aut)
        end) autCases

      (* Hadamard 2-designs:
         - H_8 -> Fano plane 2-(7, 3, 1), |Aut| = 168
         - H_12 -> Paley biplane 2-(11, 5, 2), |Aut| = |PSL(2, 11)| = 660 *)
      val d7 = D.fromIncidenceMatrix (H.toDesignIncidence (H.sylvester 3))
      val () = Expect.that ("h8-design-params",
        D.isDesign (d7, 2) = SOME {t = 2, v = 7, k = 3, lambda = 1})
      val () = Expect.that ("h8-design-iso-fano",
        Option.isSome (D.isIsomorphic (d7, D.projectivePlane 2)))

      val d11 = D.fromIncidenceMatrix (H.toDesignIncidence h12P1)
      val () = Expect.that ("h12-design-params",
        D.isDesign (d11, 2) = SOME {t = 2, v = 11, k = 5, lambda = 2})
      val () = Expect.eq IntInf.toString ("h12-design-aut", z 660,
        fn () => #order (D.automorphismGroup d11))

      (* Error paths *)
      val () = expectMathError ("fromIntMat-not-had", MathError.Domain,
        fn () => H.fromIntMat (IntMat.identity 4))
      val () = expectMathError ("sylv-neg", MathError.Domain, fn () => H.sylvester ~1)
      val () = expectMathError ("sylv-budget", MathError.Budget, fn () => H.sylvester 12)
      val () = expectMathError ("paley1-bad-mod", MathError.Domain, fn () => H.paley1 (z 5))
      val () = expectMathError ("paley1-not-pp", MathError.Domain, fn () => H.paley1 (z 15))
      val () = expectMathError ("paley1-budget", MathError.Budget, fn () => H.paley1 (z 1019))
      val () = expectMathError ("paley2-bad-mod", MathError.Domain, fn () => H.paley2 (z 7))
      val () = expectMathError ("paley2-not-pp", MathError.Domain, fn () => H.paley2 (z 21))
      val () = expectMathError ("paley2-budget", MathError.Budget, fn () => H.paley2 (z 509))
      val () = expectMathError ("will-mismatch", MathError.DimensionMismatch,
        fn () => H.williamson (j3, w3, w3, IntMat.identity 2))
      val () = expectMathError ("will-bad-id", MathError.Domain,
        fn () => H.williamson (j3, j3, j3, j3))
      val () = expectMathError ("toDesign-small", MathError.Domain,
        fn () => H.toDesignIncidence (H.sylvester 1))
    in
      ()
    end

  val tests =
    Test.describe "math/comb/design-hadamard"
      [Test.it "design-constructions-and-invariants" testDesignConstructions,
       Test.it "witt-resolutions-and-automorphisms" testWittResolutionsAndAut,
       Test.it "hadamard-constructions-profiles-and-mckay" testHadamard]
end

structure DesignHadamardTestMain =
  Main (struct val name = "math/comb/design-hadamard" val tests = DesignHadamardTest.tests end)
val () = DesignHadamardTestMain.main ()
