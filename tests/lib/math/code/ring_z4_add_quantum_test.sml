(* libraries: test/unit collections random rational digest graph math/algebra math/nt math/poly math/linalg sparse/exact math/code *)
(* Unit tests for RingCode (H168), Z4Code (H169), AddCode (H170), and
   QuantumCode (H171), verifying row-Howell forms over Z/mZ and GaloisRing,
   exact cyclotomic CWE MacWilliams, Octacode/Nordstrom-Robinson Gray isometry,
   Kerdock/Preparata/Z4-RM/Z4-Hadamard, additive trace/Hermitian/symplectic
   duals, CRSS 5-qubit/Steane/Shor/Golay/Toric/Surface/QC quantum codes,
   Pauli commutation, quantum MacWilliams, and 16 MiB bomb bounds. *)

structure RingZ4AddQuantumTest =
struct
  structure FF = FiniteField
  structure GR = GaloisRing
  structure RC = RingCode
  structure Z4 = Z4Code
  structure AC = AddCode
  structure QC = QuantumCode
  structure CB = CodeBudget

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val z3 = IntInf.fromInt 3

  fun z n = IntInf.fromInt n

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun wdShow (wd : (int * IntInf.int) list) : string =
    "[" ^ String.concatWith ", " (List.map (fn (w, c) => "(" ^ Int.toString w ^ "," ^ IntInf.toString c ^ ")") wd) ^ "]"

  fun intMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  (* ---- 1. RingCode (H168) over Z/mZ and GaloisRing GR(p^k, r) ---- *)
  fun testRingCode () =
    let
      (* Composite non-prime-power ring Z/6Z *)
      val z6 = Zn.make (z 6)
      val c6 = RC.fromZnMatrix (z6, intMat [[1, 2, 3], [0, 3, 3]])
      val d6 = RC.dual c6
      val () = Expect.eq IntInf.toString ("z6-card-prod", z 216, fn () => IntInf.* (RC.cardinality c6, RC.cardinality d6))
      val () = Expect.that ("z6-dual-dual", RC.equal (RC.dual d6, c6))
      val () = Expect.eq IntInf.toString ("z6-enum-count", RC.cardinality c6, fn () => z (List.length (RC.codewords CB.default c6)))
      val () = Expect.that ("z6-all-members", List.all (fn cw => RC.member (c6, cw)) (RC.codewords CB.default c6))
      (* Hamming MacWilliams over Z/6Z *)
      val hwd6 = RC.hammingWeightDistribution CB.default c6
      val hwd6Dual = RC.hammingWeightDistribution CB.default d6
      val mw6 = RC.macWilliamsHamming {ringOrder = z 6, length = 3, card = RC.cardinality c6, weightDist = hwd6}
      val () = Expect.equal (op =, wdShow) ("z6-hamming-macwilliams", hwd6Dual, fn () => mw6)
      (* Exact complete weight enumerator MacWilliams in Z[zeta_6] *)
      val () = Expect.that ("z6-cwe-macwilliams", RC.verifyMacWilliamsComplete CB.default (c6, d6))

      (* Z/8Z code with mixed torsion *)
      val z8 = Zn.make (z 8)
      val c8 = RC.fromZnMatrix (z8, intMat [[1, 1, 2, 4], [0, 2, 4, 2]])
      val d8 = RC.dual c8
      val () = Expect.eq IntInf.toString ("z8-card-prod", z (8 * 8 * 8 * 8), fn () => IntInf.* (RC.cardinality c8, RC.cardinality d8))
      val () = Expect.that ("z8-dual-dual", RC.equal (RC.dual d8, c8))
      val () = Expect.equal (op =, wdShow) ("z8-hamming-macwilliams",
        RC.hammingWeightDistribution CB.default d8,
        fn () => RC.macWilliamsHamming {ringOrder = z 8, length = 4, card = RC.cardinality c8,
                                        weightDist = RC.hammingWeightDistribution CB.default c8})
      val () = Expect.that ("z8-lee-min>0", RC.minimumLeeWeight CB.default c8 > 0)
      val () = Expect.that ("z8-eucl-min>0", RC.minimumEuclideanWeight CB.default c8 > 0)

      (* Z/5Z exact CWE MacWilliams in Z[zeta_5] *)
      val z5 = Zn.make (z 5)
      val c5 = RC.fromZnMatrix (z5, intMat [[1, 2, 3, 4], [0, 1, 1, 2]])
      val d5 = RC.dual c5
      val () = Expect.that ("z5-cwe-macwilliams", RC.verifyMacWilliamsComplete CB.default (c5, d5))

      (* GaloisRing GR(4, 2) (|R| = 16): chain-ring row-Howell, exact dual, MacWilliams *)
      val gr42 = GR.init (z2, 2, 2)
      val e0 = GR.zero gr42
      val e1 = GR.one gr42
      val e2 = GR.ofInt (gr42, z2)
      val t = GR.gen gr42
      val gGR = Vector.fromList [
        Vector.fromList [e1, t, GR.add (gr42, e1, t)],
        Vector.fromList [e0, e2, GR.mul (gr42, e2, t)]
      ]
      val cGR = RC.fromGRMatrix (gr42, gGR)
      val dGR = RC.dual cGR
      (* |GR(4, 2)|^3 = 16^3 = 4096; |cGR| = 16 * 4 = 64; |dGR| = 64 *)
      val () = Expect.eq IntInf.toString ("gr42-card", z 64, fn () => RC.cardinality cGR)
      val () = Expect.eq IntInf.toString ("gr42-dual-card", z 64, fn () => RC.cardinality dGR)
      val () = Expect.that ("gr42-dual-dual", RC.equal (RC.dual dGR, cGR))
      val () = Expect.eq IntInf.toString ("gr42-enum-count", z 64, fn () => z (List.length (RC.codewords CB.default cGR)))
      val () = Expect.that ("gr42-all-members", List.all (fn cw => RC.member (cGR, cw)) (RC.codewords CB.default cGR))
      val hwdGR = RC.hammingWeightDistribution CB.default cGR
      val hwdGRDual = RC.hammingWeightDistribution CB.default dGR
      val mwGR = RC.macWilliamsHamming {ringOrder = z 16, length = 3, card = z 64, weightDist = hwdGR}
      val () = Expect.equal (op =, wdShow) ("gr42-hamming-macwilliams", hwdGRDual, fn () => mwGR)

      (* Check Howell closure triggers properly on GR(4, 2): row [2, 1, 0] implies 2*[2, 1, 0] = [0, 2, 0]! *)
      val closureCode = RC.fromGRMatrix (gr42, Vector.fromList [Vector.fromList [e2, e1, e0]])
      val () = Expect.eq IntInf.toString ("gr42-closure-card", z 16, fn () => RC.cardinality closureCode)
      val () = Expect.that ("gr42-closure-contains-020", RC.member (closureCode, Vector.fromList [RC.GRElem e0, RC.GRElem e2, RC.GRElem e0]))
      val () = Expect.that ("gr42-closure-dual-dual", RC.equal (RC.dual (RC.dual closureCode), closureCode))
    in
      ()
    end

  (* ---- 2. Z4Code (H169): Octacode/Nordstrom-Robinson, Kerdock, Preparata, Z4-RM, Z4-Hadamard, nauty ---- *)
  fun testZ4Code () =
    let
      (* Octacode O_8 *)
      val oct = Z4.octacode ()
      val expectedOctLee = [(0, z 1), (6, z 112), (8, z 30), (10, z 112), (16, z 1)]
      val () = Expect.eq Int.toString ("oct-n", 8, fn () => Z4.length oct)
      val () = Expect.that ("oct-type-4-0", Z4.z4Type oct = (4, 0))
      val () = Expect.eq IntInf.toString ("oct-card", z 256, fn () => Z4.cardinality oct)
      val () = Expect.that ("oct-self-dual", Z4.isSelfDual oct)
      val () = Expect.that ("oct-nonlinear-gray", not (Z4.hasLinearGrayImage oct))
      val () = Expect.equal (op =, wdShow) ("oct-lee-dist", expectedOctLee, fn () => Z4.leeWeightDistribution CB.default oct)
      val () = Expect.eq Int.toString ("oct-min-lee", 6, fn () => Z4.minimumLeeWeight CB.default oct)
      val () = Expect.equal (op =, wdShow) ("oct-lee-macwilliams", expectedOctLee,
        fn () => Z4.macWilliamsLee {length = 8, card = z 256, leeDist = expectedOctLee})

      (* Gray image of Octacode = Nordstrom-Robinson (16, 256, 6): verify ALL pairwise Hamming distances >= 6 and min = 6! *)
      val nrVec = Vector.fromList (Z4.grayImage CB.default oct)
      val () = Expect.eq Int.toString ("nr-size", 256, fn () => Vector.length nrVec)
      val () = Expect.eq Int.toString ("nr-len", 16, fn () => Vector.length (Vector.sub (nrVec, 0)))
      fun binDist (a, b) =
        let
          fun go (i, acc) =
            if i >= 16 then acc
            else go (i + 1, if Vector.sub (a, i) = Vector.sub (b, i) then acc else acc + 1)
        in go (0, 0) end
      val minNrDist =
        let
          fun outer (i, best) =
            if i >= 256 then best
            else
              let
                val ai = Vector.sub (nrVec, i)
                fun inner (j, b) =
                  if j >= 256 then b
                  else inner (j + 1, Int.min (b, binDist (ai, Vector.sub (nrVec, j))))
              in outer (i + 1, inner (i + 1, best)) end
        in outer (0, 17) end
      val () = Expect.eq Int.toString ("nr-min-hamming-dist", 6, fn () => minNrDist)

      (* Standard form of Octacode *)
      val sf = Z4.standardForm oct
      val () = Expect.that ("oct-std-type", #k1 sf = 4 andalso #k2 sf = 0)
      val () = Expect.that ("oct-std-self-dual", Z4.isSelfDual (#code sf))

      (* Z_4 permutation and signed monomial automorphism groups of Octacode via nauty *)
      val autPermOct = Z4.permutationAutomorphismGroup CB.default oct
      val autMonOct = Z4.monomialAutomorphismGroup CB.default oct
      val () = Expect.that ("oct-aut-perm-order>1", IntInf.> (#order autPermOct, z1))
      val () = Expect.that ("oct-aut-mon-divides-perm",
        IntInf.>= (#order autMonOct, #order autPermOct) andalso
        IntInf.mod (#order autMonOct, #order autPermOct) = z0)
      (* Verify known |Aut_mon(O_8)| = 2 * 1344 = 2688? Actually check exact group order: O_8 has monomial group of order 2688! *)
      val () = Expect.eq IntInf.toString ("oct-aut-mon-order", z 2688, fn () => #order autMonOct)

      (* Kerdock K(3) and K(5), Preparata P(3) and P(5) via GaloisRing GR(4, m) *)
      val k3 = Z4.kerdockCode 3
      val p3 = Z4.preparataCode 3
      val () = Expect.eq Int.toString ("k3-n", 8, fn () => Z4.length k3)
      val () = Expect.that ("k3-type-4-0", Z4.z4Type k3 = (4, 0))
      val () = Expect.that ("k3-self-dual", Z4.isSelfDual k3)
      val () = Expect.equal (op =, wdShow) ("k3-lee-eq-oct", expectedOctLee, fn () => Z4.leeWeightDistribution CB.default k3)
      val () = Expect.that ("p3-eq-k3", Z4.equal (p3, k3))

      val k5 = Z4.kerdockCode 5
      val p5 = Z4.preparataCode 5
      val () = Expect.eq Int.toString ("k5-n", 32, fn () => Z4.length k5)
      val () = Expect.that ("k5-type-6-0", Z4.z4Type k5 = (6, 0))
      val () = Expect.eq Int.toString ("k5-min-lee-28", 28, fn () => Z4.minimumLeeWeight CB.default k5)
      val () = Expect.eq Int.toString ("p5-n", 32, fn () => Z4.length p5)
      val () = Expect.that ("p5-type-26-0", Z4.z4Type p5 = (26, 0))
      (* Lee MacWilliams via dual K(5) computes exact min Lee weight 6 of P(5) (size 4^26) in milliseconds! *)
      val () = Expect.eq Int.toString ("p5-min-lee-6", 6, fn () => Z4.minimumLeeWeight CB.default p5)

      (* Z_4 Reed-Muller ZRM(r, m): duality ZRM(r, m)^perp = ZRM(m - 2 - r, m), min Lee weight 2^(m - r) *)
      val zrm03 = Z4.reedMullerZ4 (0, 3)
      val zrm13 = Z4.reedMullerZ4 (1, 3)
      val zrm02 = Z4.reedMullerZ4 (0, 2)
      val () = Expect.that ("zrm02-self-dual", Z4.isSelfDual zrm02)
      val () = Expect.that ("zrm03-dual-zrm13", Z4.equal (Z4.dual zrm03, zrm13))
      val () = Expect.eq Int.toString ("zrm03-min-lee-8", 8, fn () => Z4.minimumLeeWeight CB.default zrm03)
      val () = Expect.eq Int.toString ("zrm13-min-lee-4", 4, fn () => Z4.minimumLeeWeight CB.default zrm13)
      val () = Expect.that ("zrm03-linear-gray", Z4.hasLinearGrayImage zrm03)

      (* Z_4 Hadamard codes: hadamardZ4 (delta, m) -> length 2^(m-1), card 2^(m+1), min Lee weight 2^(m-1) *)
      val had14 = Z4.hadamardZ4 (1, 4)
      val had24 = Z4.hadamardZ4 (2, 4)
      val had35 = Z4.hadamardZ4 (3, 5)
      val () = Expect.that ("had14-type", Z4.z4Type had14 = (1, 3))
      val () = Expect.eq Int.toString ("had14-min-lee", 8, fn () => Z4.minimumLeeWeight CB.default had14)
      val () = Expect.that ("had24-type", Z4.z4Type had24 = (2, 1))
      val () = Expect.eq Int.toString ("had24-min-lee", 8, fn () => Z4.minimumLeeWeight CB.default had24)
      val () = Expect.that ("had35-type", Z4.z4Type had35 = (3, 0))
      val () = Expect.eq Int.toString ("had35-min-lee", 16, fn () => Z4.minimumLeeWeight CB.default had35)
      val () = Expect.that ("had35-nonlinear-gray", not (Z4.hasLinearGrayImage had35))
    in
      ()
    end

  (* ---- 3. AddCode (H170): F_4/F_2, F_9/F_3, Hexacode, 5-qubit additive, 3 inner products, nauty ---- *)
  fun testAddCode () =
    let
      val f2 = FF.init (z2, 1)
      val f4 = FF.init (z2, 2)
      val w = FF.gen f4
      val w2 = FF.mul (f4, w, w)
      val o0 = FF.zero f4
      val o1 = FF.one f4

      (* 5-qubit additive F_4 code: cyclic shifts of (w, 1, 0, 1, w) *)
      val c5 = AC.fromGenerators {
        extField = f4, baseField = f2, length = 5,
        gens = [
          Vector.fromList [w, o1, o0, o1, w],
          Vector.fromList [w, w, o1, o0, o1],
          Vector.fromList [o1, w, w, o1, o0],
          Vector.fromList [o0, o1, w, w, o1]
        ]
      }
      val () = Expect.eq Int.toString ("add5-kDim", 4, fn () => AC.kDimension c5)
      val () = Expect.eq IntInf.toString ("add5-card", z 16, fn () => AC.cardinality c5)
      val () = Expect.that ("add5-symp-self-orth", AC.isSelfOrthogonal (AC.Symplectic, c5))
      val () = Expect.that ("add5-herm-self-orth", AC.isSelfOrthogonal (AC.TraceHermitian, c5))
      val () = Expect.that ("add5-dual-dual-te", AC.equal (AC.dual (AC.TraceEuclidean, AC.dual (AC.TraceEuclidean, c5)), c5))
      val () = Expect.that ("add5-dual-dual-symp", AC.equal (AC.dual (AC.Symplectic, AC.dual (AC.Symplectic, c5)), c5))
      val wd5 = AC.weightDistribution CB.default c5
      val wd5Dual = AC.weightDistribution CB.default (AC.dual (AC.Symplectic, c5))
      val () = Expect.equal (op =, wdShow) ("add5-wd", [(0, z 1), (4, z 15)], fn () => wd5)
      val () = Expect.equal (op =, wdShow) ("add5-dual-wd", [(0, z 1), (3, z 30), (4, z 15), (5, z 18)], fn () => wd5Dual)
      val () =
        case AC.minimumWeight CB.default c5 of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("add5-minwt", 4, fn () => distance)
        | _ => Expect.fail "add5-minwt"
      (* Coordinate automorphism group of cyclic 5-qubit F_4 code: dihedral D_5 of order 10! *)
      val aut5 = AC.automorphismGroup CB.default c5
      val () = Expect.eq IntInf.toString ("add5-aut-D5", z 10, fn () => #order aut5)

      (* Hexacode [6, 3, 4] over F_4 viewed as F_2-additive code (k_K = 6, symplectic self-dual) *)
      val hexLin = LinCode.fromGeneratorMatrix (f4, Vector.fromList [
        Vector.fromList [o1, o0, o0, o1, w, w],
        Vector.fromList [o0, o1, o0, w, o1, w],
        Vector.fromList [o0, o0, o1, w, w, o1]
      ])
      val hexAdd = AC.fromLinearCode (f2, hexLin)
      val () = Expect.eq Int.toString ("hex-kDim", 6, fn () => AC.kDimension hexAdd)
      val () = Expect.that ("hex-symp-self-dual", AC.isSelfDual (AC.Symplectic, hexAdd))
      val () = Expect.equal (op =, wdShow) ("hex-wd", [(0, z 1), (4, z 45), (6, z 18)],
        fn () => AC.weightDistribution CB.default hexAdd)

      (* Odd characteristic: F_3-additive code over F_9 (r = 2), test all 3 distinct inner products *)
      val f3 = FF.init (z3, 1)
      val f9 = FF.init (z3, 2)
      val g9 = FF.gen f9
      val c9 = AC.fromGenerators {
        extField = f9, baseField = f3, length = 3,
        gens = [
          Vector.fromList [FF.one f9, g9, FF.add (f9, FF.one f9, g9)],
          Vector.fromList [FF.zero f9, FF.one f9, FF.mul (f9, g9, g9)]
        ]
      }
      val () = List.app (fn (name, ip) =>
        let
          val d = AC.dual (ip, c9)
        in
          Expect.eq IntInf.toString ("f9-dual-prod-" ^ name, z (9 * 9 * 9),
            fn () => IntInf.* (AC.cardinality c9, AC.cardinality d));
          Expect.that ("f9-dual-dual-" ^ name, AC.equal (AC.dual (ip, d), c9))
        end) [("te", AC.TraceEuclidean), ("th", AC.TraceHermitian), ("symp", AC.Symplectic)]
    in
      ()
    end

  (* ---- 4. QuantumCode (H171): CRSS, CSS, 5-qubit, Steane, Shor, Golay, Toric, Surface, QC, MacWilliams ---- *)
  fun testQuantumCode () =
    let
      val f2 = FF.init (z2, 1)
      val f3 = FF.init (z3, 1)

      (* Non-commuting stabilizer rejected cleanly *)
      val () = expectMathError ("qc-noncommuting", MathError.Domain, fn () =>
        QC.fromStabilizer (f2,
          Vector.fromList [Vector.fromList [FF.one f2, FF.zero f2], Vector.fromList [FF.zero f2, FF.zero f2]],
          Vector.fromList [Vector.fromList [FF.zero f2, FF.zero f2], Vector.fromList [FF.one f2, FF.zero f2]]))

      (* Brute-force normalizer symplectic weight verifier for small binary codes *)
      fun bruteNormalizerDist (qc : QC.t) : (int * IntInf.int) list =
        let
          val f = QC.field qc
          val n = QC.length qc
          val (nx, nz) = QC.normalizerMatrix qc
          val r = Vector.length nx
          val counts = Array.array (n + 1, z0)
          val zeroE = FF.zero f
          fun enum (idx, cx, cz) =
            if idx >= r then
              let val w = QC.symplecticWeight (cx, cz)
              in Array.update (counts, w, IntInf.+ (Array.sub (counts, w), z1)) end
            else
              let
                val rx = Vector.sub (nx, idx)
                val rz = Vector.sub (nz, idx)
                val cx1 = Vector.tabulate (n, fn j => FF.add (f, Vector.sub (cx, j), Vector.sub (rx, j)))
                val cz1 = Vector.tabulate (n, fn j => FF.add (f, Vector.sub (cz, j), Vector.sub (rz, j)))
              in
                enum (idx + 1, cx, cz);
                enum (idx + 1, cx1, cz1)
              end
          val () = enum (0, Vector.tabulate (n, fn _ => zeroE), Vector.tabulate (n, fn _ => zeroE))
          fun collect (w, acc) =
            if w > n then List.rev acc
            else
              let val c = Array.sub (counts, w)
              in if c = z0 then collect (w + 1, acc) else collect (w + 1, (w, c) :: acc) end
        in
          collect (0, [])
        end

      (* 5-qubit [[5, 1, 3]]_2 *)
      val q5 = QC.fiveQubitCode ()
      val wd5 = QC.weightDistributions CB.default q5
      val () = Expect.eq Int.toString ("q5-n", 5, fn () => QC.length q5)
      val () = Expect.eq Int.toString ("q5-k", 1, fn () => QC.dimension q5)
      val () = Expect.that ("q5-not-css", not (QC.isCss q5))
      val () = Expect.equal (op =, wdShow) ("q5-A", [(0, z 1), (4, z 15)], fn () => #aDist wd5)
      val () = Expect.equal (op =, wdShow) ("q5-B-macwilliams", [(0, z 1), (3, z 30), (4, z 15), (5, z 18)], fn () => #bDist wd5)
      val () = Expect.equal (op =, wdShow) ("q5-B-matches-brute", bruteNormalizerDist q5, fn () => #bDist wd5)
      val () =
        case QC.minimumDistance CB.default q5 of
          MathError.Decided {distance, isPure, witness = SOME wit} =>
            (Expect.eq Int.toString ("q5-d", 3, fn () => distance);
             Expect.that ("q5-pure", isPure);
             Expect.that ("q5-wit-valid",
               QC.symplecticWeight wit = 3 andalso QC.inNormalizer (q5, wit) andalso not (QC.inStabilizer (q5, wit))))
        | _ => Expect.fail "q5-mindist"
      (* Additive F_4 round-trip on 5-qubit code *)
      val q5Add = QC.toAdditiveCode q5
      val q5Back = QC.fromAdditiveCode q5Add
      val () = Expect.equal (op =, wdShow) ("q5-add-roundtrip", #aDist wd5, fn () => #aDist (QC.weightDistributions CB.default q5Back))

      (* Steane [[7, 1, 3]]_2 *)
      val st = QC.steaneCode ()
      val wdSt = QC.weightDistributions CB.default st
      val () = Expect.eq Int.toString ("steane-n", 7, fn () => QC.length st)
      val () = Expect.eq Int.toString ("steane-k", 1, fn () => QC.dimension st)
      val () = Expect.that ("steane-css", QC.isCss st)
      val () = Expect.equal (op =, wdShow) ("steane-A", [(0, z 1), (4, z 21), (6, z 42)], fn () => #aDist wdSt)
      val () = Expect.equal (op =, wdShow) ("steane-B-matches-brute", bruteNormalizerDist st, fn () => #bDist wdSt)
      val () =
        case QC.minimumDistance CB.default st of
          MathError.Decided {distance, isPure, witness = SOME wit} =>
            (Expect.eq Int.toString ("steane-d", 3, fn () => distance);
             Expect.that ("steane-pure", isPure);
             Expect.that ("steane-wit-valid",
               QC.symplecticWeight wit = 3 andalso QC.inNormalizer (st, wit) andalso not (QC.inStabilizer (st, wit))))
        | _ => Expect.fail "steane-mindist"

      (* Shor [[9, 1, 3]]_2 (degenerate: isPure = false!) *)
      val sh = QC.shorCode ()
      val wdSh = QC.weightDistributions CB.default sh
      val () = Expect.eq Int.toString ("shor-n", 9, fn () => QC.length sh)
      val () = Expect.eq Int.toString ("shor-k", 1, fn () => QC.dimension sh)
      val () = Expect.that ("shor-css", QC.isCss sh)
      val () = Expect.equal (op =, wdShow) ("shor-B-matches-brute", bruteNormalizerDist sh, fn () => #bDist wdSh)
      val () =
        case QC.minimumDistance CB.default sh of
          MathError.Decided {distance, isPure, witness = SOME wit} =>
            (Expect.eq Int.toString ("shor-d", 3, fn () => distance);
             Expect.that ("shor-degenerate", not isPure);
             Expect.that ("shor-wit-valid",
               QC.symplecticWeight wit = 3 andalso QC.inNormalizer (sh, wit) andalso not (QC.inStabilizer (sh, wit))))
        | _ => Expect.fail "shor-mindist"

      (* Quantum Golay [[23, 1, 7]]_2 *)
      val qg = QC.golayQuantumCode ()
      val () = Expect.eq Int.toString ("qgolay-n", 23, fn () => QC.length qg)
      val () = Expect.eq Int.toString ("qgolay-k", 1, fn () => QC.dimension qg)
      val () =
        case QC.minimumDistance CB.default qg of
          MathError.Decided {distance, isPure, ...} =>
            (Expect.eq Int.toString ("qgolay-d", 7, fn () => distance);
             Expect.that ("qgolay-pure", isPure))
        | _ => Expect.fail "qgolay-mindist"

      (* Kitaev Toric codes [[8, 2, 2]] and [[18, 2, 3]] *)
      val tor2 = QC.toricCode 2
      val tor3 = QC.toricCode 3
      val () = Expect.eq Int.toString ("tor2-n", 8, fn () => QC.length tor2)
      val () = Expect.eq Int.toString ("tor2-k", 2, fn () => QC.dimension tor2)
      val () =
        case QC.minimumDistance CB.default tor2 of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("tor2-d", 2, fn () => distance)
        | _ => Expect.fail "tor2-mindist"
      val () = Expect.eq Int.toString ("tor3-n", 18, fn () => QC.length tor3)
      val () = Expect.eq Int.toString ("tor3-k", 2, fn () => QC.dimension tor3)
      val () =
        case QC.minimumDistance CB.default tor3 of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("tor3-d", 3, fn () => distance)
        | _ => Expect.fail "tor3-mindist"

      (* Planar Surface codes [[5, 1, 2]] and [[13, 1, 3]] *)
      val sur2 = QC.surfaceCode 2
      val sur3 = QC.surfaceCode 3
      val () = Expect.eq Int.toString ("sur2-n", 5, fn () => QC.length sur2)
      val () = Expect.eq Int.toString ("sur2-k", 1, fn () => QC.dimension sur2)
      val () =
        case QC.minimumDistance CB.default sur2 of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("sur2-d", 2, fn () => distance)
        | _ => Expect.fail "sur2-mindist"
      val () = Expect.eq Int.toString ("sur3-n", 13, fn () => QC.length sur3)
      val () = Expect.eq Int.toString ("sur3-k", 1, fn () => QC.dimension sur3)
      val () =
        case QC.minimumDistance CB.default sur3 of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("sur3-d", 3, fn () => distance)
        | _ => Expect.fail "sur3-mindist"

      (* Generalized-bicycle quasi-cyclic quantum CSS code over F_2 and F_3 *)
      val qcyc2 = QC.quasiCyclicQuantum {
        field = f2, circulantSize = 7,
        polyA = Vector.fromList [FF.one f2, FF.one f2, FF.zero f2, FF.one f2],
        polyB = Vector.fromList [FF.one f2, FF.zero f2, FF.one f2, FF.one f2]
      }
      val (qcx, qcz) = QC.stabilizerMatrix qcyc2
      val () = Expect.that ("qcyc2-commutes", QC.isCommuting (f2, qcx, qcz))
      val () = Expect.eq Int.toString ("qcyc2-n", 14, fn () => QC.length qcyc2)

      (* Nonbinary [[5, 1, 3]]_3 ternary stabilizer code & F_9 additive round-trip! *)
      val e0 = FF.ofInt (f3, z0) val e1 = FF.ofInt (f3, z1) val e2 = FF.ofInt (f3, z2)
      val q5f3 = QC.fromStabilizer (f3,
        Vector.fromList [
          Vector.fromList [e1, e0, e0, e1, e0],
          Vector.fromList [e0, e1, e0, e0, e1],
          Vector.fromList [e1, e0, e1, e0, e0],
          Vector.fromList [e0, e1, e0, e1, e0]
        ],
        Vector.fromList [
          Vector.fromList [e0, e1, e1, e0, e0],
          Vector.fromList [e0, e0, e1, e1, e0],
          Vector.fromList [e0, e0, e0, e1, e1],
          Vector.fromList [e1, e0, e0, e0, e1]
        ])
      val () = Expect.eq Int.toString ("q5f3-k", 1, fn () => QC.dimension q5f3)
      val () =
        case QC.minimumDistance CB.default q5f3 of
          MathError.Decided {distance, isPure, ...} =>
            (Expect.eq Int.toString ("q5f3-d", 3, fn () => distance);
             Expect.that ("q5f3-pure", isPure))
        | _ => Expect.fail "q5f3-mindist"
      val q5f3Back = QC.fromAdditiveCode (QC.toAdditiveCode q5f3)
      val () = Expect.equal (op =, wdShow) ("q5f3-add-roundtrip",
        #aDist (QC.weightDistributions CB.default q5f3),
        fn () => #aDist (QC.weightDistributions CB.default q5f3Back))

      (* Quantum bounds & BKQC table *)
      val () = Expect.eq Int.toString ("qsing-5-1", 3, fn () => QC.quantumSingletonBound (5, 1))
      val () = Expect.eq Int.toString ("qham-5-1", 3, fn () => QC.quantumHammingBound (z2, 5, 1))
      val bk5 = QC.bkqcBounds (z2, 5, 1)
      val () = Expect.that ("bkqc-5-1", #dMin bk5 = 3 andalso #dMax bk5 = 3)
      val bk23 = QC.bkqcBounds (z2, 23, 1)
      val () = Expect.that ("bkqc-23-1", #dMin bk23 = 7 andalso #dMax bk23 = 9)

      (* 16 MiB budget cap on oversized toric code weightDistributions *)
      val tor6 = QC.toricCode 6 (* n = 72, s = 70 -> 2^70 stabilizers *)
      val () = expectMathError ("tor6-wd-budget", MathError.Budget, fn () => QC.weightDistributions CB.strict16MiB tor6)
    in
      ()
    end

  val tests =
    Test.describe "math/code/ring_z4_add_quantum"
      [Test.it "ring-code-zn-and-galois-ring" testRingCode,
       Test.it "z4-octacode-kerdock-preparata-rm-hadamard" testZ4Code,
       Test.it "add-code-duals-and-nauty" testAddCode,
       Test.it "quantum-code-crss-css-macwilliams" testQuantumCode]
end

structure RingZ4AddQuantumTestMain =
  Main (struct val name = "math/code/ring_z4_add_quantum" val tests = RingZ4AddQuantumTest.tests end)
val () = RingZ4AddQuantumTestMain.main ()
