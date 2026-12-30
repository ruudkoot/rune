(* libraries: test/unit collections rational random math/algebra math/nt math/poly math/realinf sparse/exact math/linalg *)
(* Acceptance tests for Pillar 8 Milestone P8.M2a:
   LatticeExt (H31: root/Leech/K12/BW16 lattices, sublattices/overlays/duals,
   exact Voronoi cells, Conway-Sloane local Jordan & genus symbols, exact
   Smith-Minkowski-Siegel mass formula, Kneser p-neighbors & certified genus
   enumeration) and QuadFormExt (H34: quadratic forms over F_q including char 2
   and Arf invariants, Q_p, and Q with Hasse-Witt/Witt invariants and
   Hasse-Minkowski local-global isometry). *)

structure LatticeQformExtTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure LE = LatticeExt
  structure QE = QuadFormExt
  structure FF = FiniteField

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun ratVecI (xs : int list) : R.t vector =
    Vector.fromList (List.map R.fromInt xs)

  fun intMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map intVec rows))

  fun ratMatI (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map ratVecI rows))

  fun diagRat (xs : int list) : RatMat.t =
    let
      val n = List.length xs
      val v = Vector.fromList (List.map R.fromInt xs)
    in
      RatMat.fromRows (Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then Vector.sub (v, i) else R.zero)))
    end

  fun diagIntLat (xs : int list) : LE.t =
    LE.fromGram (IntMat.diagonal (intVec xs))

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong kind (" ^ msg ^ ")")

  fun canonicalUpperTri (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val n = Vector.length a
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if j < i then #zero r
          else if j = i then Vector.sub (Vector.sub (a, i), i)
          else #add r (Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (a, j), i))))
    end

  fun matEqF (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val eq = #equal (#ring ctx)
      val r = Vector.length a
    in
      r = Vector.length b andalso
      let
        fun goI i =
          if i >= r then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val c = Vector.length ra
              fun goJ j =
                if j >= c then true
                else eq (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goJ (j + 1)
            in
              c = Vector.length rb andalso goJ 0 andalso goI (i + 1)
            end
      in
        goI 0
      end
    end

  fun evalQuadF (ctx : 'a RC.field_ctx) (m : 'a MatCtx.mat, v : 'a vector) : 'a =
    let
      val r = #ring ctx
      val n = Vector.length m
      fun outer (i, acc) =
        if i >= n then acc
        else
          let
            val vi = Vector.sub (v, i)
            val row = Vector.sub (m, i)
            fun inner (j, s) =
              if j >= n then s
              else inner (j + 1, #add r (s, #mul r (Vector.sub (row, j), Vector.sub (v, j))))
          in
            outer (i + 1, #add r (acc, #mul r (vi, inner (0, #zero r))))
          end
    in
      outer (0, #zero r)
    end

  (* ================================================================ *)
  (* 1. Standard, Root, Leech, Coxeter-Todd K12, Barnes-Wall BW16     *)
  (* ================================================================ *)

  fun testStandardAndFamousLattices () =
    let
      (* Z^n *)
      val z0 = LE.standardLattice 0
      val z4 = LE.standardLattice 4
      val () = Expect.eq Int.toString ("z0-rank", 0, fn () => LE.rank z0)
      val () = Expect.eq R.toString ("z0-disc", R.one, fn () => LE.discriminant z0)
      val () = Expect.eq Int.toString ("z4-rank", 4, fn () => LE.rank z4)
      val () = Expect.that ("z4-integral", LE.isIntegral z4)
      val () = Expect.that ("z4-odd", not (LE.isEven z4))
      val () = Expect.that ("z4-unimodular", LE.isUnimodular z4)
      val () = Expect.eq IntInf.toString ("z4-level", z 2, fn () => LE.level z4)

      (* Root lattices A_n, D_n, E_6, E_7, E_8 *)
      val a2 = LE.rootLattice (LE.RootA 2)
      val a3 = LE.rootLattice (LE.RootA 3)
      val a4 = LE.rootLattice (LE.RootA 4)
      val d4 = LE.rootLattice (LE.RootD 4)
      val d5 = LE.rootLattice (LE.RootD 5)
      val e6 = LE.rootLattice LE.RootE6
      val e7 = LE.rootLattice LE.RootE7
      val e8 = LE.rootLattice LE.RootE8

      val () = Expect.eq R.toString ("a2-disc", R.fromInt 3, fn () => LE.discriminant a2)
      val () = Expect.eq IntInf.toString ("a2-level", z 3, fn () => LE.level a2)
      val () = Expect.that ("a2-even", LE.isEven a2)
      val () = Expect.eq R.toString ("a3-disc", R.fromInt 4, fn () => LE.discriminant a3)
      val () = Expect.eq R.toString ("a4-disc", R.fromInt 5, fn () => LE.discriminant a4)
      val () = Expect.eq IntInf.toString ("a4-level", z 5, fn () => LE.level a4)

      val () = Expect.eq R.toString ("d4-disc", R.fromInt 4, fn () => LE.discriminant d4)
      val () = Expect.eq IntInf.toString ("d4-level", z 2, fn () => LE.level d4)
      val () = Expect.that ("d4-even", LE.isEven d4)
      val d4Min = Lattice.qfMinim {gram = LE.intGramMatrix d4, boundOpt = NONE, maxVecsOpt = SOME 0}
      val () = Expect.eq R.toString ("d4-minNorm", R.fromInt 2, fn () => #maxNorm d4Min)
      val () = Expect.eq IntInf.toString ("d4-kissing", z 24, fn () => #count d4Min)

      val () = Expect.eq R.toString ("d5-disc", R.fromInt 4, fn () => LE.discriminant d5)
      val () = Expect.eq R.toString ("e6-disc", R.fromInt 3, fn () => LE.discriminant e6)
      val () = Expect.eq IntInf.toString ("e6-kissing", z 72,
        fn () => #count (Lattice.qfMinim {gram = LE.intGramMatrix e6, boundOpt = NONE, maxVecsOpt = SOME 0}))
      val () = Expect.eq R.toString ("e7-disc", R.fromInt 2, fn () => LE.discriminant e7)
      val () = Expect.eq IntInf.toString ("e7-kissing", z 126,
        fn () => #count (Lattice.qfMinim {gram = LE.intGramMatrix e7, boundOpt = NONE, maxVecsOpt = SOME 0}))

      (* E_8: rank 8, det 1, even, unimodular, level 1, min norm 2, kissing number 240 *)
      val () = Expect.eq Int.toString ("e8-rank", 8, fn () => LE.rank e8)
      val () = Expect.eq R.toString ("e8-disc", R.one, fn () => LE.discriminant e8)
      val () = Expect.that ("e8-even", LE.isEven e8)
      val () = Expect.that ("e8-unimodular", LE.isUnimodular e8)
      val () = Expect.eq IntInf.toString ("e8-level", z 1, fn () => LE.level e8)
      val e8Min = Lattice.qfMinim {gram = LE.intGramMatrix e8, boundOpt = NONE, maxVecsOpt = SOME 0}
      val () = Expect.eq R.toString ("e8-minNorm", R.fromInt 2, fn () => #maxNorm e8Min)
      val () = Expect.eq IntInf.toString ("e8-kissing", z 240, fn () => #count e8Min)

      (* Leech lattice Lambda_24: rank 24, det 1, even, unimodular, level 1, ZERO roots (min norm 4) *)
      val leech = LE.leechLattice ()
      val gLeech = LE.intGramMatrix leech
      val () = Expect.eq Int.toString ("leech-rank", 24, fn () => LE.rank leech)
      val () = Expect.eq R.toString ("leech-disc", R.one, fn () => LE.discriminant leech)
      val () = Expect.that ("leech-even", LE.isEven leech)
      val () = Expect.that ("leech-unimodular", LE.isUnimodular leech)
      val () = Expect.eq IntInf.toString ("leech-level", z 1, fn () => LE.level leech)
      val leechRoots = Lattice.qfMinim {gram = gLeech, boundOpt = SOME (z 2), maxVecsOpt = SOME 1}
      val () = Expect.eq IntInf.toString ("leech-zero-roots", z 0, fn () => #count leechRoots)
      val leechMinDiag =
        List.foldl IntInf.min (IntMat.sub (gLeech, 0, 0))
          (List.tabulate (24, fn i => IntMat.sub (gLeech, i, i)))
      val () = Expect.eq IntInf.toString ("leech-min-norm-4", z 4, fn () => leechMinDiag)

      (* Coxeter-Todd K_12: rank 12, det 729, even, level 3, min norm 4, kissing 756 *)
      val k12 = LE.coxeterToddK12 ()
      val gK12 = LE.intGramMatrix k12
      val () = Expect.eq Int.toString ("k12-rank", 12, fn () => LE.rank k12)
      val () = Expect.eq R.toString ("k12-disc", R.fromInt 729, fn () => LE.discriminant k12)
      val () = Expect.that ("k12-even", LE.isEven k12)
      val () = Expect.eq IntInf.toString ("k12-level", z 3, fn () => LE.level k12)
      val k12Norm2 = Lattice.qfMinim {gram = gK12, boundOpt = SOME (z 2), maxVecsOpt = SOME 0}
      val () = Expect.eq IntInf.toString ("k12-zero-roots", z 0, fn () => #count k12Norm2)
      val k12Min = Lattice.qfMinim {gram = gK12, boundOpt = SOME (z 4), maxVecsOpt = SOME 0}
      val () = Expect.eq IntInf.toString ("k12-kissing-756", z 756, fn () => #count k12Min)

      (* Barnes-Wall BW_16: rank 16, det 256, even, level 2, min norm 4, kissing 4320 *)
      val bw16 = LE.barnesWallBW16 ()
      val gBw16 = LE.intGramMatrix bw16
      val () = Expect.eq Int.toString ("bw16-rank", 16, fn () => LE.rank bw16)
      val () = Expect.eq R.toString ("bw16-disc", R.fromInt 256, fn () => LE.discriminant bw16)
      val () = Expect.that ("bw16-even", LE.isEven bw16)
      val () = Expect.eq IntInf.toString ("bw16-level", z 2, fn () => LE.level bw16)
      val bw16Norm2 = Lattice.qfMinim {gram = gBw16, boundOpt = SOME (z 2), maxVecsOpt = SOME 0}
      val () = Expect.eq IntInf.toString ("bw16-zero-roots", z 0, fn () => #count bw16Norm2)
      val bw16MinDiag =
        List.foldl IntInf.min (IntMat.sub (gBw16, 0, 0))
          (List.tabulate (16, fn i => IntMat.sub (gBw16, i, i)))
      val () = Expect.eq IntInf.toString ("bw16-min-norm-4", z 4, fn () => bw16MinDiag)
      val bw16Min = Lattice.qfMinim {gram = gBw16, boundOpt = SOME (z 4), maxVecsOpt = SOME 0}
      val () = Expect.eq IntInf.toString ("bw16-kissing-4320", z 4320, fn () => #count bw16Min)
    in
      ()
    end

  (* ================================================================ *)
  (* 2. Sublattices, Even Sublattice, Dual, Overlay, DirectSum, Index *)
  (* ================================================================ *)

  fun testLatticeConstructions () =
    let
      val z4 = LE.standardLattice 4
      val z4Even = LE.evenSublattice z4
      val d4 = LE.rootLattice (LE.RootD 4)
      val () = Expect.that ("z4Even-isEven", LE.isEven z4Even)
      val () = Expect.eq IntInf.toString ("z4-z4Even-index", z 2, fn () => LE.index (z4, z4Even))
      val () = Expect.eq R.toString ("z4Even-disc", R.fromInt 4, fn () => LE.discriminant z4Even)
      val d4Iso = Lattice.qfIsomInit (LE.intGramMatrix d4, NONE)
      val () = Expect.that ("z4Even-isom-D4", Option.isSome (Lattice.qfIsom (d4Iso, LE.intGramMatrix z4Even)))

      (* Overlay D_8 + Z*(1/2, ..., 1/2) -> E_8! *)
      val d8 = LE.rootLattice (LE.RootD 8)
      val halfRow = Vector.tabulate (8, fn _ => q (1, 2))
      val glueCoords =
        case RatMat.inverseImage (LE.basisMatrix d8, RatMat.fromRows (Vector.fromList [halfRow])) of
          SOME m => Vector.sub (RatMat.toRows m, 0)
        | NONE => Expect.fail "D8 glue solve failed"
      val d8Plus = LE.overlayLattice (d8, [glueCoords])
      val e8 = LE.rootLattice LE.RootE8
      val () = Expect.that ("d8Plus-even-unimodular", LE.isEven d8Plus andalso LE.isUnimodular d8Plus)
      val () = Expect.eq IntInf.toString ("d8Plus-d8-index", z 2, fn () => LE.index (d8Plus, d8))
      val e8Iso = Lattice.qfIsomInit (LE.intGramMatrix e8, NONE)
      val () = Expect.that ("d8Plus-isom-E8", Option.isSome (Lattice.qfIsom (e8Iso, LE.intGramMatrix d8Plus)))

      (* Dual lattice *)
      val a2 = LE.rootLattice (LE.RootA 2)
      val a2Dual = LE.dualLattice a2
      val () = Expect.eq R.toString ("a2Dual-disc", q (1, 3), fn () => LE.discriminant a2Dual)
      val () = Expect.that ("a2Dual-not-integral", not (LE.isIntegral a2Dual))
      val () = Expect.eq IntInf.toString ("a2Dual-a2-index", z 3, fn () => LE.index (a2Dual, a2))
      val a2Double = LE.dualLattice a2Dual
      val () = Expect.eq R.toString ("a2Double-disc", R.fromInt 3, fn () => LE.discriminant a2Double)
      val () = Expect.eq IntInf.toString ("a2Double-index-1", z 1, fn () => LE.index (a2Double, a2))

      (* Direct sum & tensor product *)
      val a2a2 = LE.directSum (a2, a2)
      val () = Expect.eq Int.toString ("a2a2-rank", 4, fn () => LE.rank a2a2)
      val () = Expect.eq R.toString ("a2a2-disc", R.fromInt 9, fn () => LE.discriminant a2a2)
      val tp = LE.tensorProduct (a2, LE.standardLattice 2)
      val () = Expect.eq Int.toString ("tp-rank", 4, fn () => LE.rank tp)
      val () = Expect.eq R.toString ("tp-disc", R.fromInt 9, fn () => LE.discriminant tp)

      (* Sublattice *)
      val sub2 = LE.sublattice (a2, intMat [[2, 0], [0, 3]])
      val () = Expect.eq IntInf.toString ("sub2-index", z 6, fn () => LE.index (a2, sub2))
      val () = Expect.eq R.toString ("sub2-disc", R.fromInt 108, fn () => LE.discriminant sub2)
    in
      ()
    end

  (* ================================================================ *)
  (* 3. Exact Voronoi Cells (Z^2, Z^3, A_2, A_3, D_4)                 *)
  (* ================================================================ *)

  fun testVoronoiCells () =
    let
      fun verifyVoronoi (label : string, l : LE.t, expRel : int, expVerts : int, expRhoSq : R.t) =
        let
          val vc = LE.voronoiCell l
          val g = LE.gramMatrix l
          val n = LE.rank l
          val half = q (1, 2)
          fun bil (x, y) = QuadForm.bil (g, x, y)
          val relRat = List.map (Vector.map R.fromIntInf) (#relevantVectors vc)
          (* Every vertex u must satisfy <u, v> <= (1/2) <v, v> for every relevant v, with >= n tight facets *)
          val allValid =
            List.all (fn u =>
              let
                val (ok, tight) =
                  List.foldl (fn (v, (isOk, cnt)) =>
                    let
                      val lhs = bil (u, v)
                      val rhs = R.* (half, bil (v, v))
                    in
                      if R.> (lhs, rhs) then (false, cnt)
                      else if lhs = rhs then (isOk, cnt + 1)
                      else (isOk, cnt)
                    end) (true, 0) relRat
              in
                ok andalso tight >= n
              end) (#vertices vc)
        in
          Expect.eq Int.toString (label ^ "-relevant-count", expRel, fn () => List.length (#relevantVectors vc));
          Expect.eq Int.toString (label ^ "-vertex-count", expVerts, fn () => List.length (#vertices vc));
          Expect.eq R.toString (label ^ "-covering-radius-sq", expRhoSq, fn () => #coveringRadiusSq vc);
          Expect.that (label ^ "-vertices-facet-valid", allValid)
        end

      val () = verifyVoronoi ("Z2", LE.standardLattice 2, 4, 4, q (1, 2))
      val () = verifyVoronoi ("Z3", LE.standardLattice 3, 6, 8, q (3, 4))
      val () = verifyVoronoi ("A2", LE.rootLattice (LE.RootA 2), 6, 6, q (2, 3))
      val () = verifyVoronoi ("A3", LE.rootLattice (LE.RootA 3), 12, 14, R.one)
      val () = verifyVoronoi ("D4", LE.rootLattice (LE.RootD 4), 24, 24, R.one)
    in
      ()
    end

  (* ================================================================ *)
  (* 4. Conway-Sloane Genus Symbols, Global Oddity, and Exact Mass    *)
  (* ================================================================ *)

  fun testGenusAndMass () =
    let
      (* Verify Conway-Sloane global oddity law: rank == oddity_2 - sum_{p odd} p-excess (mod 8) *)
      fun verifyOddityLaw (label : string, l : LE.t) =
        let
          val gs = LE.genusSymbol l
          val o2 =
            List.foldl (fn (b, acc) =>
              let
                val t = Option.getOpt (#oddity b, 0)
                val extra = if (#scale b) mod 2 = 1 andalso #sign b = ~1 then 4 else 0
              in
                (acc + t + extra) mod 8
              end) 0 (#twoAdicBlocks gs)
          val oddEx =
            List.foldl (fn (lj, acc) =>
              let
                val pMod8 = IntInf.toInt (IntInf.mod (#prime lj, z 8))
              in
                List.foldl (fn (b, a2) =>
                  let
                    val pqMod8 = if (#scale b) mod 2 = 0 then 1 else pMod8
                    val term = (#dim b) * (pqMod8 - 1)
                    val extra = if (#scale b) mod 2 = 1 andalso #sign b = ~1 then 4 else 0
                  in
                    (a2 + term + extra) mod 8
                  end) acc (#blocks lj)
              end) 0 (#oddSymbols gs)
          val lhs = (#rank gs) mod 8
          val rhs = ((o2 - oddEx) mod 8 + 8) mod 8
        in
          Expect.eq Int.toString (label ^ "-oddity-law", lhs, fn () => rhs)
        end

      val e8 = LE.rootLattice LE.RootE8
      val d4 = LE.rootLattice (LE.RootD 4)
      val d5 = LE.rootLattice (LE.RootD 5)
      val e6 = LE.rootLattice LE.RootE6
      val e7 = LE.rootLattice LE.RootE7
      val a2 = LE.rootLattice (LE.RootA 2)
      val a3 = LE.rootLattice (LE.RootA 3)
      val a4 = LE.rootLattice (LE.RootA 4)

      val () = List.app verifyOddityLaw
        [("A2", a2), ("A3", a3), ("A4", a4), ("D4", d4), ("D5", d5),
         ("E6", e6), ("E7", e7), ("E8", e8),
         ("Z3", LE.standardLattice 3), ("Z4", LE.standardLattice 4),
         ("1-2-7", diagIntLat [1, 2, 7]), ("1-1-11", diagIntLat [1, 1, 11]),
         ("A2+Z1", LE.directSum (a2, LE.standardLattice 1)),
         ("D4+2Z1", LE.directSum (d4, diagIntLat [2]))]

      (* Exact Smith-Minkowski-Siegel masses *)
      val () = Expect.eq R.toString ("mass-E8", R.make (z 1, z 696729600), fn () => LE.mass e8)
      val () = Expect.eq R.toString ("mass-D4", q (1, 1152), fn () => LE.mass d4)
      val () = Expect.eq R.toString ("mass-A2", q (1, 12), fn () => LE.mass a2)
      val () = Expect.eq R.toString ("mass-A3", q (1, 48), fn () => LE.mass a3)
      val () = Expect.eq R.toString ("mass-A4", q (1, 240), fn () => LE.mass a4)
      val () = Expect.eq R.toString ("mass-D5", q (1, 3840), fn () => LE.mass d5)
      val () = Expect.eq R.toString ("mass-E6", q (1, 103680), fn () => LE.mass e6)
      val () = Expect.eq R.toString ("mass-E7", q (1, 2903040), fn () => LE.mass e7)

      val () = Expect.eq R.toString ("mass-Z1", q (1, 2), fn () => LE.mass (LE.standardLattice 1))
      val () = Expect.eq R.toString ("mass-Z2", q (1, 8), fn () => LE.mass (LE.standardLattice 2))
      val () = Expect.eq R.toString ("mass-Z3", q (1, 48), fn () => LE.mass (LE.standardLattice 3))
      val () = Expect.eq R.toString ("mass-Z4", q (1, 384), fn () => LE.mass (LE.standardLattice 4))
      val () = Expect.eq R.toString ("mass-Z8", R.make (z 1, z 10321920), fn () => LE.mass (LE.standardLattice 8))
      val () = Expect.eq R.toString ("mass-Z9", R.make (z 17, zs "2786918400"), fn () => LE.mass (LE.standardLattice 9))

      (* Rank-16 even unimodular E8+E8 and Rank-24 even unimodular Leech / Niemeier mass *)
      val e8x2 = LE.directSum (e8, e8)
      val () = Expect.eq R.toString ("mass-E8+E8",
        R.make (z 691, zs "277667181515243520000"), fn () => LE.mass e8x2)
      val leechMassExpected =
        R.make (zs "1027637932586061520960267", zs "129477933340026851560636148613120000000")
      val () = Expect.eq R.toString ("mass-Niemeier24", leechMassExpected,
        fn () => LE.mass (LE.directSum (e8x2, e8)))

      (* Scaling invariance of mass *)
      val () = Expect.eq R.toString ("mass-scale-invariance", LE.mass a2,
        fn () => LE.mass (LE.scale (q (3, 5), a2)))

      (* Multi-class genus masses *)
      val () = Expect.eq R.toString ("mass-1-1-7", q (3, 16), fn () => LE.mass (diagIntLat [1, 1, 7]))
      val () = Expect.eq R.toString ("mass-1-1-11", q (5, 16), fn () => LE.mass (diagIntLat [1, 1, 11]))
      val () = Expect.eq R.toString ("mass-1-2-7", q (3, 16), fn () => LE.mass (diagIntLat [1, 2, 7]))
      val () = Expect.eq R.toString ("mass-1-1-1-11", q (7, 96), fn () => LE.mass (diagIntLat [1, 1, 1, 11]))

      (* isSameGenus checks: positive & subtle 2-adic negative checks *)
      val () = Expect.that ("sameGenus-Z9-vs-E8+Z1",
        LE.isSameGenus (LE.standardLattice 9, LE.directSum (e8, LE.standardLattice 1)))
      val () = Expect.that ("diffGenus-E8-vs-Z8",
        not (LE.isSameGenus (e8, LE.standardLattice 8)))
      val () = Expect.that ("sameGenus-1-1-7-vs-1+2114",
        LE.isSameGenus (diagIntLat [1, 1, 7],
          LE.fromGram (intMat [[1, 0, 0], [0, 2, 1], [0, 1, 4]])))
      val () = Expect.that ("diffGenus-1-6-vs-3-2",
        not (LE.isSameGenus (diagIntLat [1, 6], diagIntLat [3, 2])))
      val () = Expect.that ("diffGenus-1-28-vs-7-4",
        not (LE.isSameGenus (diagIntLat [1, 28], diagIntLat [7, 4])))
      val () = Expect.that ("sameGenus-1-14-vs-7-2",
        LE.isSameGenus (diagIntLat [1, 14], diagIntLat [7, 2]))
      val () = Expect.that ("diffGenus-1-5-vs-2113",
        not (LE.isSameGenus (diagIntLat [1, 5], LE.fromGram (intMat [[2, 1], [1, 3]]))))
    in
      ()
    end

  (* ================================================================ *)
  (* 5. Kneser p-Neighbors and Mass-Certified Genus Representatives   *)
  (* ================================================================ *)

  fun testKneserNeighboursAndGenera () =
    let
      fun verifyGenus (label : string, l : LE.t, expCount : int, expMass : R.t) =
        let
          val m = LE.mass l
          val () = Expect.eq R.toString (label ^ "-mass", expMass, fn () => m)
        in
          case LE.genusRepresentatives LE.defaultGenusOpts l of
            MathError.Undetermined {reason, ...} =>
              Expect.fail (label ^ ": undetermined (" ^ reason ^ ")")
          | MathError.Decided reps =>
              let
                val () = Expect.eq Int.toString (label ^ "-class-count", expCount, fn () => List.length reps)
                (* Verify every representative lies in the same genus and has same discriminant *)
                val allSame = List.all (fn r => LE.isSameGenus (l, r)) reps
                val () = Expect.that (label ^ "-all-same-genus", allSame)
                (* Verify pairwise non-isometry *)
                val gVec = Vector.fromList (List.map LE.intGramMatrix reps)
                val isoVec = Vector.map (fn g => Lattice.qfIsomInit (g, NONE)) gVec
                val k = Vector.length gVec
                fun checkDistinct (i, j) =
                  if i >= k then true
                  else if j >= k then checkDistinct (i + 1, i + 2)
                  else
                    not (Option.isSome (Lattice.qfIsom (Vector.sub (isoVec, i), Vector.sub (gVec, j))))
                    andalso checkDistinct (i, j + 1)
                val () = Expect.that (label ^ "-pairwise-non-isom", checkDistinct (0, 1))
                (* Verify exact mass sum: sum 1/|Aut(L_i)| = mass(L) *)
                val sumMass =
                  List.foldl (fn (r, acc) =>
                    let val aut = #order (Lattice.qfAuto (LE.intGramMatrix r, [])) in
                      R.+ (acc, R.make (z 1, aut))
                    end) R.zero reps
              in
                Expect.eq R.toString (label ^ "-mass-sum-certified", m, fn () => sumMass)
              end
        end

      (* Single-class root genera *)
      val e8 = LE.rootLattice LE.RootE8
      val d4 = LE.rootLattice (LE.RootD 4)
      val () = verifyGenus ("E8", e8, 1, R.make (z 1, z 696729600))
      val () = verifyGenus ("D4", d4, 1, q (1, 1152))
      val e8Nb2 = LE.pNeighbours (e8, z 2)
      val () = Expect.eq Int.toString ("E8-2neighbours-1", 1, fn () => List.length e8Nb2)
      val () = Expect.that ("E8-2neighbour-same-genus", LE.isSameGenus (e8, hd e8Nb2))

      (* Multi-class rank-2, rank-3, and rank-4 genera! *)
      val rk2d23 = LE.fromGram (intMat [[2, 1], [1, 12]])
      val () = verifyGenus ("rk2-det23", rk2d23, 2, q (3, 4))
      val () = verifyGenus ("diag-1-1-11", diagIntLat [1, 1, 11], 2, q (5, 16))
      val () = verifyGenus ("diag-1-2-7", diagIntLat [1, 2, 7], 2, q (3, 16))
      val () = verifyGenus ("diag-1-1-1-11", diagIntLat [1, 1, 1, 11], 2, q (7, 96))

      val rk4d49 = LE.fromGram (intMat [[2, 1, 0, 0], [1, 4, 0, 0], [0, 0, 2, 1], [0, 0, 1, 4]])
      val () = verifyGenus ("rk4-even-disc49", rk4d49, 1, q (1, 32))

      val rk4d121 = LE.fromGram (intMat [[2, 1, 0, 0], [1, 6, 0, 0], [0, 0, 2, 1], [0, 0, 1, 6]])
      val () = verifyGenus ("rk4-even-disc121", rk4d121, 3, q (25, 288))

      (* Direct pNeighbours check on [1, 1, 11] at p = 3:
         Aut([1, 1, 11]) acts transitively on all 4 isotropic lines mod 3, so all 3-neighbors
         of L1 lie in the unique OTHER class L2, while L2 has 3-neighbors in both classes! *)
      val l111 = diagIntLat [1, 1, 11]
      val nb111 = LE.pNeighbours (l111, z 3)
      val () = Expect.eq Int.toString ("1-1-11-3neighbours-1", 1, fn () => List.length nb111)
      val l111Other = hd nb111
      val () = Expect.that ("1-1-11-3neighbour-same-genus", LE.isSameGenus (l111, l111Other))
      val l111Iso = Lattice.qfIsomInit (LE.intGramMatrix l111, NONE)
      val () = Expect.that ("1-1-11-3neighbour-non-isom",
        not (Option.isSome (Lattice.qfIsom (l111Iso, LE.intGramMatrix l111Other))))
      val nb111Back = LE.pNeighbours (l111Other, z 3)
      val () = Expect.eq Int.toString ("1-1-11-other-3neighbours-2", 2, fn () => List.length nb111Back)

      (* Explicit budget cap returns MathError.Undetermined cleanly *)
      val tightOpts : LE.genus_opts = {maxReps = 1, maxSteps = 4, maxPrime = z 3}
      val () =
        case LE.genusRepresentatives tightOpts rk4d121 of
          MathError.Undetermined {partial, ...} =>
            Expect.that ("genus-budget-undetermined", not (List.null partial))
        | MathError.Decided _ => Expect.fail "expected Undetermined under tight budget"
    in
      ()
    end

  (* ================================================================ *)
  (* 6. QuadFormExt over Finite Fields (Odd Char + Char 2 / Arf)      *)
  (* ================================================================ *)

  fun testQuadFormFinite () =
    let
      (* Odd characteristic: F_5 *)
      val f5 = FF.init (z 5, 1)
      val ff5 = FF.finiteFieldCtx f5
      val ctx5 = #field ff5
      val r5 = #ring ctx5
      fun e5 k = FF.ofInt (f5, z k)
      fun mat5 rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map e5 r)) rows)

      (* Diagonalization including zero-diagonal symmetric form requiring shear *)
      val hyp5 = mat5 [[0, 1], [1, 0]]
      val {transform = p5, diag = d5} = QE.diagonalizeFinite (ff5, hyp5)
      val prod5 = MatCtx.mul r5 (MatCtx.mul r5 (p5, hyp5), MatCtx.transpose p5)
      val diagM5 = Vector.tabulate (2, fn i => Vector.tabulate (2, fn j => if i = j then Vector.sub (d5, i) else e5 0))
      val () = Expect.that ("f5-diag-hyp", matEqF ctx5 (prod5, diagM5))
      val () = Expect.that ("f5-diag-invertible", not (#isZero r5 (MatCtx.det ctx5 p5)))

      val sym5 = mat5 [[1, 2, 3], [2, 4, 1], [3, 1, 2]]
      val {transform = ps5, diag = ds5} = QE.diagonalizeFinite (ff5, sym5)
      val prods5 = MatCtx.mul r5 (MatCtx.mul r5 (ps5, sym5), MatCtx.transpose ps5)
      val diagMs5 = Vector.tabulate (3, fn i => Vector.tabulate (3, fn j => if i = j then Vector.sub (ds5, i) else e5 0))
      val () = Expect.that ("f5-diag-3x3", matEqF ctx5 (prods5, diagMs5))

      (* Isotropic vectors & Witt index over F_5 *)
      val aniso5 = mat5 [[1, 0], [0, 3]] (* -3 = 2 is non-square in F_5 *)
      val () = Expect.that ("f5-aniso-binary", not (Option.isSome (QE.isotropicVectorFinite (ff5, aniso5))))
      val () = Expect.eq Int.toString ("f5-witt-aniso2", 0, fn () => QE.wittIndexFinite (ff5, aniso5))
      val () = Expect.eq Int.toString ("f5-witt-hyp2", 1, fn () => QE.wittIndexFinite (ff5, hyp5))
      val () =
        case QE.isotropicVectorFinite (ff5, sym5) of
          SOME v =>
            Expect.that ("f5-iso-3d-valid",
              Vector.exists (fn x => not (#isZero r5 x)) v andalso
              #isZero r5 (evalQuadF ctx5 (sym5, v)))
        | NONE => Expect.fail "Chevalley-Warning: 3D form over F_5 must be isotropic"

      (* Isometry over F_5: rank + det squareclass *)
      val () = Expect.that ("f5-isom-1-vs-4", QE.isIsometricFinite (ff5, mat5 [[1]], mat5 [[4]]))
      val () = Expect.that ("f5-nonisom-1-vs-2", not (QE.isIsometricFinite (ff5, mat5 [[1]], mat5 [[2]])))
      val () = Expect.that ("f5-isom-hyp-vs-diag", QE.isIsometricFinite (ff5, hyp5, mat5 [[1, 0], [0, 4]]))
      val () = Expect.that ("f5-nonisom-hyp-vs-aniso", not (QE.isIsometricFinite (ff5, hyp5, aniso5)))
      val () = Expect.that ("f5-isom-3d-same-det",
        QE.isIsometricFinite (ff5, mat5 [[1, 0, 0], [0, 1, 0], [0, 0, 1]], mat5 [[2, 0, 0], [0, 2, 0], [0, 0, 1]]))

      (* Characteristic 2: F_2 and F_4 *)
      val ff2 = RC.gf2FiniteFieldCtx
      val ctx2 = #field ff2
      val r2 = #ring ctx2
      fun mat2 rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn x => x <> 0) r)) rows)

      val hyp2 = mat2 [[0, 1], [0, 0]]            (* x*y: Arf = 0 *)
      val ell2 = mat2 [[1, 1], [0, 1]]            (* x^2 + x*y + y^2: Arf = 1 *)
      val ell2x2 = mat2 [[1, 1, 0, 0], [0, 1, 0, 0], [0, 0, 1, 1], [0, 0, 0, 1]] (* Arf = 1 + 1 = 0 *)
      val hypEll2 = mat2 [[0, 1, 0, 0], [0, 0, 0, 0], [0, 0, 1, 1], [0, 0, 0, 1]] (* Arf = 0 + 1 = 1 *)
      val para3 = mat2 [[1, 1, 0], [0, 1, 0], [0, 0, 1]] (* 3D nonsingular parabolic *)

      val () = Expect.eq Int.toString ("f2-arf-hyp", 0, fn () => QE.arfInvariantFinite (ff2, hyp2))
      val () = Expect.eq Int.toString ("f2-arf-ell", 1, fn () => QE.arfInvariantFinite (ff2, ell2))
      val () = Expect.eq Int.toString ("f2-arf-ell+ell", 0, fn () => QE.arfInvariantFinite (ff2, ell2x2))
      val () = Expect.eq Int.toString ("f2-arf-hyp+ell", 1, fn () => QE.arfInvariantFinite (ff2, hypEll2))
      val () = expectMathError ("f2-arf-odd-dim", MathError.Domain, fn () => QE.arfInvariantFinite (ff2, para3))
      val () = expectMathError ("f2-diag-rejected", MathError.Domain, fn () => QE.diagonalizeFinite (ff2, hyp2))

      val can4 = QE.char2CanonicalFinite (ff2, ell2x2)
      val pulled4 = canonicalUpperTri ctx2 (MatCtx.mul r2 (MatCtx.mul r2 (#transform can4, ell2x2), MatCtx.transpose (#transform can4)))
      val () = Expect.that ("f2-can4-congruent", matEqF ctx2 (pulled4, #canonicalForm can4))
      val () = Expect.eq Int.toString ("f2-can4-hyps", 2, fn () => #hyperbolicPairs can4)
      val () = Expect.that ("f2-isom-ell2x2-vs-hyp2x2",
        QE.isIsometricFinite (ff2, ell2x2, mat2 [[0, 1, 0, 0], [0, 0, 0, 0], [0, 0, 0, 1], [0, 0, 0, 0]]))
      val () = Expect.that ("f2-nonisom-ell2x2-vs-hypEll2", not (QE.isIsometricFinite (ff2, ell2x2, hypEll2)))
      val () =
        case QE.isotropicVectorFinite (ff2, para3) of
          SOME v =>
            Expect.that ("f2-iso-3d-valid",
              Vector.exists (fn x => x) v andalso not (evalQuadF ctx2 (para3, v)))
        | NONE => Expect.fail "3D form over F_2 must be isotropic"

      (* F_4: x^2 + x*y + y^2 splits (Tr(1) = 0 -> Arf 0), while x^2 + x*y + alpha*y^2 has Tr(alpha) = 1 -> Arf 1 *)
      val f4 = FF.init (z 2, 2)
      val ff4 = FF.finiteFieldCtx f4
      val g4 = FF.gen f4
      val z4f = FF.zero f4
      val o4f = FF.one f4
      val f4Split = Vector.fromList [Vector.fromList [o4f, o4f], Vector.fromList [z4f, o4f]]
      val f4Ell = Vector.fromList [Vector.fromList [o4f, o4f], Vector.fromList [z4f, g4]]
      val () = Expect.eq Int.toString ("f4-arf-split", 0, fn () => QE.arfInvariantFinite (ff4, f4Split))
      val () = Expect.eq Int.toString ("f4-arf-ell", 1, fn () => QE.arfInvariantFinite (ff4, f4Ell))
      val () = Expect.eq Int.toString ("f4-witt-split", 1, fn () => QE.wittIndexFinite (ff4, f4Split))
      val () = Expect.eq Int.toString ("f4-witt-ell", 0, fn () => QE.wittIndexFinite (ff4, f4Ell))
      val () = Expect.that ("f4-nonisom-split-ell", not (QE.isIsometricFinite (ff4, f4Split, f4Ell)))
    in
      ()
    end

  (* ================================================================ *)
  (* 7. QuadFormExt over Q_p and Q (Hasse-Witt, Witt, Hasse-Minkowski)*)
  (* ================================================================ *)

  fun testQuadFormRat () =
    let
      (* Diagonalization P * G * P^T = diag(d) *)
      val gTest = ratMatI [[0, 1, 2], [1, 2, 3], [2, 3, 5]]
      val {transform = pMat, diag = dVec} = QE.diagonalizeRat gTest
      val prod = RatMat.mul (RatMat.mul (pMat, gTest), RatMat.transpose pMat)
      val dMat = RatMat.fromRows (Vector.tabulate (3, fn i =>
        Vector.tabulate (3, fn j => if i = j then Vector.sub (dVec, i) else R.zero)))
      val () = Expect.that ("rat-diag-exact", prod = dMat)

      (* Hilbert product formula: prod_v hasseWittInvariant(Q, v) = 1 and prod_v wittInvariant(Q, v) = 1 *)
      fun verifyProductFormula (label : string, g : RatMat.t) =
        let
          val ram = QE.ramifiedPrimes g
          val hwInf = QE.hasseWittInvariant (g, NONE)
          val prodHw = List.foldl (fn (p, acc) => acc * QE.hasseWittInvariant (g, SOME p)) hwInf ram
          (* Also check Witt invariant product over {oo, 2} U ramified U det primes *)
          val detN = IntInf.abs (R.num (RatMat.det g))
          val detD = R.den (RatMat.det g)
          val detPs =
            (if IntInf.> (detN, z 1) then List.map #1 (#factors (FactorInt.factorInt detN)) else []) @
            (if IntInf.> (detD, z 1) then List.map #1 (#factors (FactorInt.factorInt detD)) else [])
          fun dedup [] = []
            | dedup (x :: xs) = x :: dedup (List.filter (fn y => y <> x) xs)
          val allPs = dedup (z 2 :: ram @ detPs)
          val wInf = QE.wittInvariant (g, NONE)
          val prodW = List.foldl (fn (p, acc) => acc * QE.wittInvariant (g, SOME p)) wInf allPs
        in
          Expect.eq Int.toString (label ^ "-hilbert-prod-hw", 1, fn () => prodHw);
          Expect.eq Int.toString (label ^ "-hilbert-prod-witt", 1, fn () => prodW)
        end

      val q111 = diagRat [1, 1, 1]
      val q122 = diagRat [1, 2, 2]
      val q133 = diagRat [1, 3, 3]
      val qNeg = diagRat [~1, ~1, 1]
      val qMixed = diagRat [2, ~3, 5, ~7]
      val qHyp = diagRat [1, ~1]
      val qAniso4 = diagRat [1, 1, 1, 1]

      val () = List.app verifyProductFormula
        [("111", q111), ("122", q122), ("133", q133), ("neg", qNeg),
         ("mixed", qMixed), ("hyp", qHyp), ("aniso4", qAniso4), ("gTest", gTest)]

      (* Witt invariant invariance under adding hyperbolic plane H = <1, -1> *)
      val q133PlusH = RatMat.directSum [q133, qHyp]
      val () = List.app (fn pOpt =>
        let
          val lbl = case pOpt of NONE => "oo" | SOME p => IntInf.toString p
        in
          Expect.eq Int.toString ("witt-invariance-" ^ lbl,
            QE.wittInvariant (q133, pOpt),
            fn () => QE.wittInvariant (q133PlusH, pOpt))
        end) [NONE, SOME (z 2), SOME (z 3), SOME (z 5), SOME (z 7)]

      (* Hasse-Minkowski isometry tests *)
      val () = Expect.that ("hm-isom-111-vs-122", QE.isIsometricRat (q111, q122))
      val () = Expect.that ("hm-nonisom-111-vs-133", not (QE.isIsometricRat (q111, q133)))
      val () = Expect.that ("hm-nonisom-111-vs-neg", not (QE.isIsometricRat (q111, qNeg)))
      val () = Expect.eq Int.toString ("hw-133-at-3", ~1, fn () => QE.hasseWittInvariant (q133, SOME (z 3)))
      val () = Expect.eq Int.toString ("hw-133-at-2", ~1, fn () => QE.hasseWittInvariant (q133, SOME (z 2)))
      val () = Expect.eq Int.toString ("hw-111-at-3", 1, fn () => QE.hasseWittInvariant (q111, SOME (z 3)))
      val () = Expect.that ("hm-local-111-vs-133-at-5", QE.isIsometricPadic (q111, q133, SOME (z 5)))
      val () = Expect.that ("hm-local-111-vs-133-at-3-false", not (QE.isIsometricPadic (q111, q133, SOME (z 3))))

      (* Local & global isotropy + Witt decomposition over Q *)
      val () = Expect.that ("iso-111-false", not (QE.isIsotropicRat q111))
      val () = Expect.that ("iso-1111-p2-false", not (QE.isIsotropicPadic (qAniso4, SOME (z 2))))
      val () = Expect.that ("iso-1111-p3-true", QE.isIsotropicPadic (qAniso4, SOME (z 3)))
      val () = Expect.that ("iso-11-m2-true", QE.isIsotropicRat (diagRat [1, 1, ~2]))
      val () = Expect.that ("iso-11-m3-false", not (QE.isIsotropicRat (diagRat [1, 1, ~3])))
      val () = Expect.that ("iso-5d-indef-true", QE.isIsotropicRat (diagRat [1, 1, 1, 1, ~7]))

      val wdIndef = QE.wittDecompositionRat (diagRat [1, 1, ~2, 3, ~3])
      val () = Expect.eq Int.toString ("witt-idx-indef5", 2, fn () => List.length (#hyperbolicPairs wdIndef))
      val () = Expect.eq Int.toString ("witt-aniso-indef5", 1, fn () => Vector.length (#anisotropic wdIndef))
      val isoSub = QE.isotropicSubspaceRat (diagRat [1, 1, ~2, 3, ~3])
      val () = Expect.eq Int.toString ("iso-subspace-dim", 2, fn () => VecSpace.dimension isoSub)
      val () = Expect.that ("iso-subspace-all-isotropic",
        Vector.all (fn v => R.isZero (QuadForm.eval (diagRat [1, 1, ~2, 3, ~3], v))) (VecSpace.basis isoSub))
    in
      ()
    end

  val tests =
    Test.describe "math/linalg/lattice_qform_ext"
      [Test.it "standard-root-leech-k12-bw16" testStandardAndFamousLattices,
       Test.it "sublattices-duals-overlays" testLatticeConstructions,
       Test.it "voronoi-cells" testVoronoiCells,
       Test.it "genus-and-mass" testGenusAndMass,
       Test.it "kneser-neighbours-and-genera" testKneserNeighboursAndGenera,
       Test.it "quadform-finite" testQuadFormFinite,
       Test.it "quadform-rat" testQuadFormRat]
end

structure LatticeQformExtTestMain =
  Main (struct val name = "math/linalg/lattice_qform_ext" val tests = LatticeQformExtTest.tests end)
val () = LatticeQformExtTestMain.main ()
