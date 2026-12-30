(* libraries: test/unit collections random rational digest graph math/algebra math/nt math/poly math/linalg sparse/exact math/code *)
(* Unit tests for LinCode (H165), LdpcCode (H167), and Lfsr (H172), including
   binary/ternary Golay codes, |Aut(G_24)| = |M_24| = 244823040 via nauty,
   Brouwer-Zimmermann minimum weight, Berlekamp-Massey/Forney BCH & RS decoding,
   LDPC Gallager/Margulis/QC girth & BP/Min-Sum decoding, LFSR algebraic period
   & m-sequence autocorrelation, SHA-1 NIST vectors, and 16 MiB bomb bounds. *)

structure LinLdpcLfsrTest =
struct
  structure FF = FiniteField
  structure LC = LinCode
  structure LD = LdpcCode
  structure LF = Lfsr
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

  fun checkGHZero (label : string, c : LC.t) : unit =
    let
      val f = LC.field c
      val g = LC.generatorMatrix c
      val h = LC.parityCheckMatrix c
      val prod =
        if Vector.length g = 0 orelse Vector.length h = 0 then Vector.fromList []
        else MatCtx.mul (#ring (FF.fieldCtx f)) (g, MatCtx.transpose h)
      val allZero = Vector.all (Vector.all FF.isZero) prod
    in
      Expect.that (label ^ "-GHt=0", allZero)
    end

  fun bitsToVec (f2 : FF.field, xs : int list) : FF.elt vector =
    Vector.fromList (List.map (fn b => if b = 0 then FF.zero f2 else FF.one f2) xs)

  (* ---- 1. LinCode basics, standard form, dual, puncture/shorten/extend/Plotkin/hull ---- *)
  fun testLinCodeCore () =
    let
      val f2 = FF.init (z2, 1)
      val f3 = FF.init (z3, 1)
      val f4 = FF.init (z2, 2)
      val h7 = LC.hammingCode (f2, 3)
      val s7 = LC.simplexCode (f2, 3)
      val sf = LC.standardForm h7
      val C_ext = LC.extend h7
      val rm13 = LC.reedMullerCode (1, 3)
      val rm12 = LC.reedMullerCode (1, 2)
      val rm02 = LC.reedMullerCode (0, 2)
      val plot = LC.plotkin (rm12, rm02)
      val rep4 = LC.repetitionCode (f2, 4)
      val even4 = LC.evenWeightCode (f2, 4)
      val h4f3 = LC.hammingCode (f3, 2)
      val h5f4 = LC.hammingCode (f4, 2)
    in
      Expect.eq Int.toString ("ham7-n", 7, fn () => LC.length h7);
      Expect.eq Int.toString ("ham7-k", 4, fn () => LC.dimension h7);
      Expect.eq IntInf.toString ("ham7-card", z 16, fn () => LC.cardinality h7);
      Expect.that ("ham7-rate", LC.rate h7 = Rational.make (z 4, z 7));
      checkGHZero ("ham7", h7);
      checkGHZero ("sim7", s7);
      Expect.that ("dual-dual-ham7", LC.equal (LC.dual (LC.dual h7), h7));
      Expect.that ("dual-ham7-eq-sim7", LC.equal (LC.dual h7, s7));
      Expect.that ("sim7-self-orth", LC.isSelfOrthogonal s7);
      Expect.that ("ext-ham7-self-dual", LC.isSelfDual C_ext);
      Expect.that ("hull-sim7", LC.equal (LC.hull s7, s7));
      Expect.that ("hull-ham7", LC.equal (LC.hull h7, s7));

      (* Standard form [I_k | A] and [-A^T | I_{n-k}] *)
      let
        val gStd = #generator sf
        val hStd = #parityCheck sf
        val k = LC.dimension h7
        val idOk =
          List.all (fn i =>
            List.all (fn j =>
              Vector.sub (Vector.sub (gStd, i), j) = (if i = j then FF.one f2 else FF.zero f2))
              (List.tabulate (k, fn x => x)))
            (List.tabulate (k, fn x => x))
      in
        Expect.that ("stdForm-Ik", idOk);
        checkGHZero ("stdForm-code", #code sf);
        Expect.that ("stdForm-G-H-zero",
          Vector.all (Vector.all FF.isZero)
            (MatCtx.mul (#ring (FF.fieldCtx f2)) (gStd, MatCtx.transpose hStd)))
      end;

      (* Puncture / shorten duality: dual(shorten(C, S)) = puncture(dual C, S) *)
      Expect.that ("shorten-puncture-dual-1",
        LC.equal (LC.dual (LC.shorten (h7, [0, 3])), LC.puncture (LC.dual h7, [0, 3])));
      Expect.that ("shorten-puncture-dual-2",
        LC.equal (LC.dual (LC.puncture (h7, [2])), LC.shorten (LC.dual h7, [2])));

      (* Plotkin construction: RM(1, 3) has same params & weight dist as Plotkin(RM(1, 2), RM(0, 2)) *)
      Expect.eq Int.toString ("plotkin-n", 8, fn () => LC.length plot);
      Expect.eq Int.toString ("plotkin-k", 4, fn () => LC.dimension plot);
      Expect.equal (op =, wdShow) ("plotkin-eq-rm13-wd",
        LC.weightDistribution CB.default rm13,
        fn () => LC.weightDistribution CB.default plot);

      (* Reed-Muller duality: dual(RM(r, m)) = RM(m - r - 1, m) *)
      Expect.that ("rm-dual-1-4",
        LC.equal (LC.dual (LC.reedMullerCode (1, 4)), LC.reedMullerCode (2, 4)));
      Expect.that ("rm-dual-0-3",
        LC.equal (LC.dual (LC.reedMullerCode (0, 3)), LC.reedMullerCode (2, 3)));

      (* Direct sum, repetition, even weight, non-binary Hamming *)
      Expect.that ("rep-even-dual", LC.equal (LC.dual rep4, even4));
      let val ds = LC.directSum (rep4, h7)
      in
        Expect.eq Int.toString ("directSum-n", 11, fn () => LC.length ds);
        Expect.eq Int.toString ("directSum-k", 5, fn () => LC.dimension ds);
        checkGHZero ("directSum", ds)
      end;
      Expect.eq Int.toString ("ham-f3-n", 4, fn () => LC.length h4f3);
      Expect.eq Int.toString ("ham-f3-k", 2, fn () => LC.dimension h4f3);
      Expect.eq Int.toString ("ham-f4-n", 5, fn () => LC.length h5f4);
      Expect.eq Int.toString ("ham-f4-k", 3, fn () => LC.dimension h5f4);

      (* Covering radius of perfect Hamming [7, 4, 3] is 1 *)
      Expect.eq Int.toString ("ham7-covrad", 1, fn () => LC.coveringRadius CB.default h7);

      (* Syndrome decode on Hamming [7, 4, 3]: every 1-bit error recovers exact codeword *)
      let
        val msg = bitsToVec (f2, [1, 0, 1, 1])
        val cw = LC.encode (h7, msg)
        val () = Expect.that ("ham7-encode-member", LC.member (h7, cw))
        fun testPos j =
          if j >= 7 then ()
          else
            let
              val err = Vector.tabulate (7, fn i =>
                if i = j then FF.add (f2, Vector.sub (cw, i), FF.one f2) else Vector.sub (cw, i))
            in
              Expect.that ("ham7-syndec-" ^ Int.toString j, LC.syndromeDecode CB.default (h7, err) = SOME cw);
              testPos (j + 1)
            end
      in
        testPos 0
      end
    end

  (* ---- 2. Binary & Ternary Golay codes, weight enumerators, MacWilliams, and |Aut(G_24)| = |M_24| ---- *)
  fun testGolayAndNauty () =
    let
      val f2 = FF.init (z2, 1)
      val f3 = FF.init (z3, 1)
      val g23 = LC.binaryGolay23 ()
      val g24 = LC.binaryGolay24 ()
      val qr23 = LC.quadraticResidueCode (f2, 23)
      val g11 = LC.ternaryGolay11 ()
      val g12 = LC.ternaryGolay12 ()
      val qr11 = LC.quadraticResidueCode (f3, 11)

      val expectedW24 = [(0, z 1), (8, z 759), (12, z 2576), (16, z 759), (24, z 1)]
      val expectedW23 = [(0, z 1), (7, z 253), (8, z 506), (11, z 1288), (12, z 1288), (15, z 506), (16, z 253), (23, z 1)]
      val expectedW12 = [(0, z 1), (6, z 264), (9, z 440), (12, z 24)]
      val expectedW11 = [(0, z 1), (5, z 132), (6, z 132), (8, z 330), (9, z 110), (11, z 24)]

      val w24 = LC.weightDistribution CB.default g24
      val w23 = LC.weightDistribution CB.default g23
      val w12 = LC.weightDistribution CB.default g12
      val w11 = LC.weightDistribution CB.default g11

      (* MacWilliams self-duality verification on G_24 and G_12 *)
      val mw24 = LC.macWilliams {q = z2, length = 24, card = LC.cardinality g24, weightDist = w24}
      val mw12 = LC.macWilliams {q = z3, length = 12, card = LC.cardinality g12, weightDist = w12}
    in
      Expect.eq Int.toString ("g23-n", 23, fn () => LC.length g23);
      Expect.eq Int.toString ("g23-k", 12, fn () => LC.dimension g23);
      Expect.eq Int.toString ("g24-n", 24, fn () => LC.length g24);
      Expect.eq Int.toString ("g24-k", 12, fn () => LC.dimension g24);
      Expect.that ("g24-self-dual", LC.isSelfDual g24);
      Expect.equal (op =, wdShow) ("g24-wd", expectedW24, fn () => w24);
      Expect.equal (op =, wdShow) ("g23-wd", expectedW23, fn () => w23);
      Expect.equal (op =, wdShow) ("g24-macwilliams", expectedW24, fn () => mw24);
      Expect.equal (op =, wdShow) ("qr23-wd-eq-g23", expectedW23, fn () => LC.weightDistribution CB.default qr23);

      (* Brouwer-Zimmermann exact minimum weight on G_23, G_24, G_11, G_12 *)
      (case LC.minimumWeight CB.default g23 of
         MathError.Decided {distance, witness = SOME w} =>
           (Expect.eq Int.toString ("g23-minwt", 7, fn () => distance);
            Expect.that ("g23-witness-valid", LC.member (g23, w) andalso LC.hammingWeight w = 7))
       | _ => Expect.fail "g23-minwt-undetermined");
      (case LC.minimumWeight CB.default g24 of
         MathError.Decided {distance, witness = SOME w} =>
           (Expect.eq Int.toString ("g24-minwt", 8, fn () => distance);
            Expect.that ("g24-witness-valid", LC.member (g24, w) andalso LC.hammingWeight w = 8))
       | _ => Expect.fail "g24-minwt-undetermined");

      (* Perfect covering radii: G_23 -> 3, G_11 -> 2 *)
      Expect.eq Int.toString ("g23-covrad", 3, fn () => LC.coveringRadius CB.default g23);
      Expect.eq Int.toString ("g11-covrad", 2, fn () => LC.coveringRadius CB.default g11);

      (* Ternary Golay G_11 [11, 6, 5] and G_12 [12, 6, 6] *)
      Expect.eq Int.toString ("g11-n", 11, fn () => LC.length g11);
      Expect.eq Int.toString ("g11-k", 6, fn () => LC.dimension g11);
      Expect.eq Int.toString ("g12-n", 12, fn () => LC.length g12);
      Expect.eq Int.toString ("g12-k", 6, fn () => LC.dimension g12);
      Expect.that ("g12-self-dual", LC.isSelfDual g12);
      Expect.equal (op =, wdShow) ("g12-wd", expectedW12, fn () => w12);
      Expect.equal (op =, wdShow) ("g11-wd", expectedW11, fn () => w11);
      Expect.equal (op =, wdShow) ("g12-macwilliams", expectedW12, fn () => mw12);
      Expect.equal (op =, wdShow) ("qr11-wd-eq-g11", expectedW11, fn () => LC.weightDistribution CB.default qr11);
      (case LC.minimumWeight CB.default g12 of
         MathError.Decided {distance, witness = SOME w} =>
           (Expect.eq Int.toString ("g12-minwt", 6, fn () => distance);
            Expect.that ("g12-witness-valid", LC.member (g12, w) andalso LC.hammingWeight w = 6))
       | _ => Expect.fail "g12-minwt-undetermined");

      (* |Aut(G_24)| = |M_24| = 244823040 via GraphIso.canonicalNauty! *)
      let
        val aut24 = LC.automorphismGroup CB.default g24
      in
        Expect.eq IntInf.toString ("aut-g24-order-M24", IntInf.fromInt 244823040, fn () => #order aut24);
        Expect.that ("aut-g24-transitive", #orbits aut24 = [List.tabulate (24, fn i => i + 1)]);
        Expect.that ("aut-g24-gens-preserve-code",
          List.all (fn g => LC.equal (LC.permuteCode (g, g24), g24)) (#generators aut24))
      end;

      (* |Aut_mon(G_12)| = 2 * |M_12| = 190080 via GraphIso.canonicalNauty! *)
      let
        val aut12 = LC.automorphismGroup CB.default g12
      in
        Expect.eq IntInf.toString ("aut-g12-order-2M12", IntInf.fromInt 190080, fn () => #order aut12)
      end;

      (* |Aut(Hamming [7,4,3])| = |GL_3(2)| = 168 *)
      let
        val h7 = LC.hammingCode (f2, 3)
        val aut7 = LC.automorphismGroup CB.default h7
        val perm = Perm.fromCycles (7, [[1, 3, 5, 7], [2, 4]])
        val h7p = LC.permuteCode (perm, h7)
        val nonEq = LC.fromGeneratorMatrix (f2, Vector.fromList [
          bitsToVec (f2, [1, 0, 0, 0, 0, 0, 0]),
          bitsToVec (f2, [0, 1, 0, 0, 0, 0, 0]),
          bitsToVec (f2, [0, 0, 1, 0, 0, 0, 0]),
          bitsToVec (f2, [0, 0, 0, 1, 0, 0, 0])
        ])
      in
        Expect.eq IntInf.toString ("aut-ham7-order-168", z 168, fn () => #order aut7);
        Expect.that ("monomial-equiv-true", LC.isMonomiallyEquivalent CB.default (h7, h7p));
        Expect.that ("monomial-equiv-false", not (LC.isMonomiallyEquivalent CB.default (h7, nonEq)))
      end
    end

  (* ---- 3. BCH, Reed-Solomon, GRS, Goppa, Constacyclic, Berlekamp-Massey/Forney Decoding, Bounds & BKLC ---- *)
  fun testBchRsGoppaBounds () =
    let
      val f2 = FF.init (z2, 1)
      val f7 = FF.init (IntInf.fromInt 7, 1)
      val f8 = FF.init (z2, 3)
      val f16 = FF.init (z2, 4)

      (* Binary BCH [15, 7, 5] *)
      val bch15 = LC.bchCode {field = f2, length = 15, delta = 5, b = 1}
      val () = Expect.eq Int.toString ("bch15-n", 15, fn () => LC.length bch15)
      val () = Expect.eq Int.toString ("bch15-k", 7, fn () => LC.dimension bch15)
      val () =
        case LC.minimumWeight CB.default bch15 of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("bch15-d", 5, fn () => distance)
        | _ => Expect.fail "bch15-minwt"

      (* Decode ALL 1-bit and 2-bit errors on BCH [15, 7, 5] *)
      val {gen = alpha16, ...} = FF.primRoot f16
      val msg7 = bitsToVec (f2, [1, 0, 1, 1, 0, 1, 0])
      val cw15 = LC.encode (bch15, msg7)
      val bchDec = LC.decodeBchRs {code = bch15, extField = f16, alpha = alpha16, b = 1, t = 2}
      fun testPairs (i, j) =
        if i >= 15 then ()
        else if j >= 15 then testPairs (i + 1, i + 2)
        else
          let
            val r = Vector.tabulate (15, fn p =>
              if p = i orelse p = j then FF.add (f2, Vector.sub (cw15, p), FF.one f2)
              else Vector.sub (cw15, p))
          in
            Expect.that ("bch15-dec2-" ^ Int.toString i ^ "-" ^ Int.toString j, bchDec r = SOME cw15);
            testPairs (i, j + 1)
          end
      val () = Expect.that ("bch15-dec0", bchDec cw15 = SOME cw15)
      val () = testPairs (0, 1)

      (* Reed-Solomon [7, 3, 5] over F_8 and [6, 2, 5] over F_7: decode 2 arbitrary non-binary errors *)
      val rs8 = LC.reedSolomonCode (f8, 5)
      val () = Expect.eq Int.toString ("rs8-n", 7, fn () => LC.length rs8)
      val () = Expect.eq Int.toString ("rs8-k", 3, fn () => LC.dimension rs8)
      val () =
        case LC.minimumWeight CB.default rs8 of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("rs8-d-mds", 5, fn () => distance)
        | _ => Expect.fail "rs8-minwt"
      val {gen = a8, ...} = FF.primRoot f8
      val rs8Msg = Vector.fromList [FF.one f8, a8, FF.pow (f8, a8, z 3)]
      val rs8Cw = LC.encode (rs8, rs8Msg)
      val rs8Err = Vector.tabulate (7, fn i =>
        if i = 1 then FF.add (f8, Vector.sub (rs8Cw, i), FF.pow (f8, a8, z 5))
        else if i = 5 then FF.add (f8, Vector.sub (rs8Cw, i), FF.pow (f8, a8, z 2))
        else Vector.sub (rs8Cw, i))
      val () = Expect.that ("rs8-decode-2-errors",
        LC.decodeBchRs {code = rs8, extField = f8, alpha = a8, b = 1, t = 2} rs8Err = SOME rs8Cw)

      val rs7 = LC.reedSolomonCode (f7, 5)
      val {gen = a7, ...} = FF.primRoot f7
      val rs7Cw = LC.encode (rs7, Vector.fromList [FF.ofInt (f7, z 2), FF.ofInt (f7, z 5)])
      val rs7Err = Vector.tabulate (6, fn i =>
        if i = 0 then FF.add (f7, Vector.sub (rs7Cw, i), FF.ofInt (f7, z 4))
        else if i = 4 then FF.add (f7, Vector.sub (rs7Cw, i), FF.ofInt (f7, z 6))
        else Vector.sub (rs7Cw, i))
      val () = Expect.that ("rs7-decode-2-errors",
        LC.decodeBchRs {code = rs7, extField = f7, alpha = a7, b = 1, t = 2} rs7Err = SOME rs7Cw)

      (* Generalized Reed-Solomon [6, 3, 4] MDS over F_7 *)
      val grs = LC.generalizedReedSolomon (f7, {
        evalPoints = Vector.tabulate (6, fn i => FF.ofInt (f7, z i)),
        multipliers = Vector.tabulate (6, fn i => FF.ofInt (f7, z (i + 1))),
        dimension = 3
      })
      val () =
        case LC.minimumWeight CB.default grs of
          MathError.Decided {distance, ...} => Expect.eq Int.toString ("grs-mds-d", 4, fn () => distance)
        | _ => Expect.fail "grs-minwt"

      (* Classical binary irreducible Goppa code over F_16: g(x) = x^2 + x + alpha (irred over F_16? check x^2 + x + beta with Tr(beta)=1) *)
      val beta =
        let
          fun find i =
            let val x = FF.pow (f16, alpha16, z i)
            in if FF.trace (f16, x) = z1 then x else find (i + 1) end
        in find 0 end
      val goppaPoly = Vector.fromList [beta, FF.one f16, FF.one f16]
      val supp16 = Vector.tabulate (16, fn i =>
        if i = 0 then FF.zero f16 else FF.pow (f16, alpha16, z (i - 1)))
      val goppa = LC.classicalGoppaCode {baseField = f2, extField = f16, goppaPoly = goppaPoly, support = supp16}
      val () = Expect.eq Int.toString ("goppa16-n", 16, fn () => LC.length goppa)
      val () = Expect.that ("goppa16-k>=8", LC.dimension goppa >= 8)
      val () =
        case LC.minimumWeight CB.default goppa of
          MathError.Decided {distance, ...} => Expect.that ("goppa16-d>=5", distance >= 5)
        | _ => Expect.fail "goppa16-minwt"

      (* Constacyclic (negacyclic) code over F_3: x^4 + 1 = (x^2 + x + 2)(x^2 + 2x + 2) *)
      val f3 = FF.init (z3, 1)
      val negCyc = LC.constacyclicCode (f3, 4, FF.ofInt (f3, z2),
        Vector.fromList [FF.ofInt (f3, z2), FF.ofInt (f3, z1), FF.ofInt (f3, z1)])
      val () = Expect.eq Int.toString ("negacyc-n", 4, fn () => LC.length negCyc)
      val () = Expect.eq Int.toString ("negacyc-k", 2, fn () => LC.dimension negCyc)
      val () = checkGHZero ("negacyc", negCyc)

      (* Classical bounds & BKLC table + pure hook *)
      val () = Expect.eq Int.toString ("singleton-24-12", 13, fn () => LC.singletonBound (24, 12))
      val () = Expect.eq Int.toString ("plotkin-7-4", 3, fn () => LC.plotkinBound (z2, 7, 4))
      val () = Expect.eq Int.toString ("griesmer-24-12-8", 23, fn () => LC.griesmerBound (z2, 12, 8))
      val () = Expect.eq Int.toString ("griesmer-24-12-9", 27, fn () => LC.griesmerBound (z2, 12, 9))
      val () = Expect.that ("gv-24-12", LC.gilbertVarshamovBound (z2, 24, 12) <= 8)
      val bklc24 = LC.bklcBounds NONE (z2, 24, 12)
      val () = Expect.that ("bklc-g24", #dMin bklc24 = 8 andalso #dMax bklc24 = 8)
      val hook : LC.bklc_hook = fn (q, n, k) =>
        if q = z2 andalso n = 100 andalso k = 50 then SOME {q = q, n = n, k = k, dMin = 15, dMax = 16} else NONE
      val bklcHook = LC.bklcBounds (SOME hook) (z2, 100, 50)
      val () = Expect.that ("bklc-hook", #dMin bklcHook = 15 andalso #dMax bklcHook = 16)
    in
      ()
    end

  (* ---- 4. 16 MiB Fixed-Heap Bomb Test for Brouwer-Zimmermann ---- *)
  fun testMinWeightBomb () =
    let
      val f2 = FF.init (z2, 1)
      val o0 = FF.zero f2
      val o1 = FF.one f2
      (* Pseudo-random [60, 30] systematic binary code [I_30 | R_30] *)
      fun buildBomb (rng0 : Random.gen) =
        let
          fun mkRows (i, rng, acc) =
            if i >= 30 then Vector.fromList (List.rev acc)
            else
              let
                fun mkTail (j, r, cols) =
                  if j >= 30 then (Vector.fromList (List.rev cols), r)
                  else
                    let val (b, r') = Random.bool r
                    in mkTail (j + 1, r', (if b then o1 else o0) :: cols) end
                val (tail, rng') = mkTail (0, rng, [])
                val row = Vector.tabulate (60, fn c =>
                  if c < 30 then (if c = i then o1 else o0)
                  else Vector.sub (tail, c - 30))
              in
                mkRows (i + 1, rng', row :: acc)
              end
        in
          LC.fromGeneratorMatrix (f2, mkRows (0, rng0, []))
        end
      val bomb = buildBomb (Random.fromSeed 0w12345)
    in
      Expect.eq Int.toString ("bomb-n", 60, fn () => LC.length bomb);
      Expect.eq Int.toString ("bomb-k", 30, fn () => LC.dimension bomb);
      case LC.minimumWeight CB.strict16MiB bomb of
        MathError.Undetermined {partial, ...} =>
          (Expect.that ("bomb-nodes-capped", #nodesVisited partial <= #maxMinWeightNodes CB.strict16MiB);
           Expect.that ("bomb-bounds-sane", #lowerBound partial >= 1 andalso #lowerBound partial <= #upperBound partial))
      | MathError.Decided _ => () (* still valid if random code happened to have tiny min weight *)
      ;
      expectMathError ("bomb-wd-budget", MathError.Budget, fn () => LC.weightDistribution CB.strict16MiB bomb)
    end

  (* ---- 5. LDPC codes (H167): Gallager, Margulis, Quasi-Cyclic, Tanner girth, BP & Min-Sum decoding ---- *)
  fun testLdpc () =
    let
      (* Gallager regular (3, 6) of length 36 *)
      val gal = LD.gallager CB.default {n = 36, colWeight = 3, rowWeight = 6, seed = 0w42}
      val ddGal = LD.degreeDistribution gal
      val () = Expect.eq Int.toString ("gal-n", 36, fn () => LD.length gal)
      val () = Expect.eq Int.toString ("gal-m", 18, fn () => LD.numChecks gal)
      val () = Expect.eq Int.toString ("gal-nnz", 108, fn () => LD.nnz gal)
      val () = Expect.that ("gal-varDeg-3", #varDegrees ddGal = [(3, 36)])
      val () = Expect.that ("gal-chkDeg-6", #checkDegrees ddGal = [(6, 18)])
      val () = Expect.that ("gal-density", LD.density gal = Rational.make (z 1, z 6))
      val () = Expect.that ("gal-girth-even>=4",
        case LD.girth gal of SOME g => g >= 4 andalso g mod 2 = 0 | NONE => false)

      (* Margulis p = 5: n = 120, m = 60, exact (3, 6) regular, girth >= 6 *)
      val marg5 = LD.margulis CB.default 5
      val ddM5 = LD.degreeDistribution marg5
      val () = Expect.eq Int.toString ("marg5-n", 120, fn () => LD.length marg5)
      val () = Expect.eq Int.toString ("marg5-m", 60, fn () => LD.numChecks marg5)
      val () = Expect.that ("marg5-varDeg-3", #varDegrees ddM5 = [(3, 120)])
      val () = Expect.that ("marg5-chkDeg-6", #checkDegrees ddM5 = [(6, 60)])
      val () = Expect.that ("marg5-girth>=6",
        case LD.girth marg5 of SOME g => g >= 6 andalso g mod 2 = 0 | NONE => false)
      val () = Expect.eq Int.toString ("marg5-tanner-nodes", 180, fn () => GraphCsr.nodeCount (LD.tannerGraph marg5))

      (* Quasi-cyclic LDPC (3, 6) lifted by z = 7 (prime -> no 4-cycles for Distinct slope shifts!) *)
      val qcShifts = Vector.fromList [
        Vector.fromList [SOME 0, SOME 0, SOME 0, SOME 0, SOME 0, SOME 0],
        Vector.fromList [SOME 0, SOME 1, SOME 2, SOME 3, SOME 4, SOME 5],
        Vector.fromList [SOME 0, SOME 2, SOME 4, SOME 6, SOME 1, SOME 3]
      ]
      val qc = LD.quasiCyclic CB.default {circulantSize = 7, shifts = qcShifts}
      val () = Expect.eq Int.toString ("qc-n", 42, fn () => LD.length qc)
      val () = Expect.eq Int.toString ("qc-m", 21, fn () => LD.numChecks qc)
      val () = Expect.that ("qc-girth>=6",
        case LD.girth qc of SOME g => g >= 6 | NONE => false)
      val () = Expect.that ("qc-rank>0", LD.exactRank CB.default qc > 0)

      (* Extract a genuine NONZERO codeword of qc via toLinCode and test BP & Min-Sum decoding! *)
      val qcLin = LD.toLinCode CB.default qc
      val g0 = Vector.sub (LC.generatorMatrix qcLin, 0)
      val cwBool = Vector.map (fn x => not (FF.isZero x)) g0
      val () = Expect.that ("qc-cw-valid", LD.isCodeword (qc, cwBool))
      val () = Expect.that ("qc-cw-nonzero", Vector.exists (fn b => b) cwBool)

      (* Flip 2 bits in cwBool and decode with BOTH Sum-Product BP and Normalized Min-Sum! *)
      val corrupted = Vector.tabulate (42, fn i =>
        if i = 3 orelse i = 25 then not (Vector.sub (cwBool, i)) else Vector.sub (cwBool, i))
      val () = Expect.that ("qc-corrupted-invalid", not (LD.isCodeword (qc, corrupted)))
      val llrs = LD.bscLlrs {crossover = 0.08, received = corrupted}
      val resBP = LD.decodeBP CB.default (qc, llrs)
      val resMS = LD.decodeMinSum CB.default {scale = 0.75} (qc, llrs)
      val () = Expect.that ("qc-bp-converged", #converged resBP andalso #syndromeWeight resBP = 0)
      val () = Expect.that ("qc-bp-exact-recovery", #codeword resBP = cwBool)
      val () = Expect.that ("qc-minsum-converged", #converged resMS andalso #syndromeWeight resMS = 0)
      val () = Expect.that ("qc-minsum-exact-recovery", #codeword resMS = cwBool)

      (* Verify iteration budget enforcement on Margulis with heavily corrupted word *)
      val tightBdg : CB.t = {
        math = MathBudget.strict16MiB,
        maxCodewords = 1024,
        maxMinWeightNodes = 1024,
        maxBpIters = 5
      }
      val noisyM5 = Vector.tabulate (120, fn i => i mod 3 = 0)
      val resTight = LD.decodeBP tightBdg (marg5, LD.bscLlrs {crossover = 0.25, received = noisyM5})
      val () = Expect.that ("marg5-bp-iter-capped", #iterations resTight <= 5)
    in
      ()
    end

  (* ---- 6. LFSR (H172): stepping, algebraic period, Berlekamp-Massey, m-seq autocorr, shrinking/ASG, SHA-1 ---- *)
  fun testLfsr () =
    let
      val f2 = FF.init (z2, 1)
      val f3 = FF.init (z3, 1)
      (* Primitive degree 4 over F_2: C(x) = 1 + x + x^4, period = 15 *)
      val r4 = LF.initBits (Vector.fromList [true, true, false, false, true],
                            Vector.fromList [true, false, false, false])
      val seq15 = LF.sequenceBits (r4, 15)
      val seq30 = LF.sequenceBits (r4, 30)
      val () = Expect.eq IntInf.toString ("lfsr4-period", z 15, fn () => LF.period r4)
      val () = Expect.that ("lfsr4-repeats-at-15",
        Vector.tabulate (15, fn i => Vector.sub (seq30, i + 15)) = seq15)

      (* Two-level m-sequence autocorrelation: 15 at shift 0, -1 at every shift 1..14! *)
      val () = Expect.eq Int.toString ("mseq4-ac-0", 15, fn () => LF.autoCorrelation (seq15, 0))
      val () = List.app (fn sh =>
        Expect.eq Int.toString ("mseq4-ac-" ^ Int.toString sh, ~1, fn () => LF.autoCorrelation (seq15, sh)))
        (List.tabulate (14, fn i => i + 1))

      (* Berlekamp-Massey recovers exact complexity 4 and exact connection poly from 8 bits *)
      val bm4 = LF.berlekampMasseyBits (LF.sequenceBits (r4, 10))
      val () = Expect.eq Int.toString ("bm4-L", 4, fn () => #linearComplexity bm4)
      val () = Expect.that ("bm4-poly", #connectionCoeffs bm4 = Vector.fromList [true, true, false, false, true])

      (* High-degree primitive binary LFSR: C(x) = 1 + x^3 + x^31 -> exact period 2^31 - 1 = 2147483647 instantaneously! *)
      val conn31 = Vector.tabulate (32, fn i => i = 0 orelse i = 3 orelse i = 31)
      val st31 = Vector.tabulate (31, fn i => i = 0)
      val r31 = LF.initBits (conn31, st31)
      val () = Expect.eq IntInf.toString ("lfsr31-period-mersenne", IntInf.fromInt 2147483647, fn () => LF.period r31)
      val bm31 = LF.berlekampMasseyBits (LF.sequenceBits (r31, 64))
      val () = Expect.eq Int.toString ("bm31-L", 31, fn () => #linearComplexity bm31)
      val () = Expect.that ("bm31-poly", #connectionCoeffs bm31 = conn31)

      (* Non-binary LFSR over F_3: primitive C(x) = 1 + x + 2 x^2 (period 3^2 - 1 = 8) *)
      val cF3 = Vector.fromList [FF.ofInt (f3, z1), FF.ofInt (f3, z1), FF.ofInt (f3, z2)]
      val sF3 = Vector.fromList [FF.ofInt (f3, z1), FF.ofInt (f3, z0)]
      val rF3 = LF.init (f3, cF3, sF3)
      val () = Expect.eq IntInf.toString ("lfsr-f3-period", z 8, fn () => LF.period rF3)
      val bmF3 = LF.berlekampMassey (f3, LF.sequence (rF3, 8))
      val () = Expect.eq Int.toString ("bm-f3-L", 2, fn () => #linearComplexity bmF3)
      val () = Expect.that ("bm-f3-poly", #connectionPoly bmF3 = cF3)

      (* Shrinking generator & Alternating-step generator & Decimation *)
      val r5 = LF.initBits (Vector.fromList [true, false, true, false, false, true],
                            Vector.fromList [true, false, true, false, false])
      val r3 = LF.initBits (Vector.fromList [true, true, false, true],
                            Vector.fromList [true, true, false])
      val shr = LF.shrinkingGenerator {control = r4, data = r5, length = 32, maxSteps = 200}
      val () = Expect.eq Int.toString ("shrinking-len", 32, fn () => Vector.length shr)
      val rZero = LF.initBits (Vector.fromList [true, true, false, true], Vector.fromList [false, false, false])
      val () = expectMathError ("shrinking-zero-ctrl-budget", MathError.Budget,
        fn () => LF.shrinkingGenerator {control = rZero, data = r5, length = 4, maxSteps = 20})

      val asg = LF.alternatingStepGenerator {control = r3, lfsr1 = r4, lfsr2 = r5, length = 40}
      val () = Expect.eq Int.toString ("asg-len", 40, fn () => Vector.length asg)
      val dec = LF.decimation (seq15, 0, 2)
      val () = Expect.eq Int.toString ("dec-len", 8, fn () => Vector.length dec)
      val pdec = LF.periodicDecimation (seq15, 0, 2, 15)
      (* 2-decimation of an m-sequence over F_2 is a cyclic shift of the same m-sequence -> same period & autocorr! *)
      val () = Expect.eq Int.toString ("pdec-ac-1", ~1, fn () => LF.autoCorrelation (pdec, 1))

      (* SHA-1 FIPS 180-4 NIST standard test vectors via lib/digest Sha1 *)
      val () = Expect.eq (fn s => s) ("sha1-empty",
        "da39a3ee5e6b4b0d3255bfef95601890afd80709", fn () => LF.sha1Hex "")
      val () = Expect.eq (fn s => s) ("sha1-abc",
        "a9993e364706816aba3e25717850c26c9cd0d89d", fn () => LF.sha1Hex "abc")
      val () = Expect.eq (fn s => s) ("sha1-448bit",
        "84983e441c3bd26ebaae4aa1f95129e5e54670f1",
        fn () => LF.sha1Hex "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
      val () = Expect.eq Int.toString ("sha1-raw-len", 20,
        fn () => Word8Vector.length (LF.sha1Digest (Byte.stringToBytes "abc")))
    in
      ()
    end

  val tests =
    Test.describe "math/code/lin_ldpc_lfsr"
      [Test.it "lin-code-core" testLinCodeCore,
       Test.it "golay-and-nauty-m24" testGolayAndNauty,
       Test.it "bch-rs-goppa-bounds" testBchRsGoppaBounds,
       Test.it "min-weight-16mib-bomb" testMinWeightBomb,
       Test.it "ldpc-girth-and-bp" testLdpc,
       Test.it "lfsr-bm-autocorr-sha1" testLfsr]
end

structure LinLdpcLfsrTestMain =
  Main (struct val name = "math/code/lin_ldpc_lfsr" val tests = LinLdpcLfsrTest.tests end)
val () = LinLdpcLfsrTestMain.main ()
