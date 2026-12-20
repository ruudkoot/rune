(* libraries: rational test/unit *)
(* Unit tests for BallLinAlg (Part 1 / M10 of docs/plans/lib/realinf.md):
   real & complex dense matrices, LU/Rump-verified solve/inv/det on ill-conditioned
   Hilbert matrices, Berkowitz charPoly + Cayley-Hamilton, Householder QR,
   Cholesky, scaling-and-squaring expMat, certified eigenvalues, unimodular
   arbitrary-precision LLL lattice reduction, PSLQ integer relations (plastic
   number & Machin pi), and LinAlgError bounds. (Extended with BallCalc in M11.) *)
structure LinAlgCalcTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure BS = BallSeries
  structure BL = BallLinAlg
  structure BC = BallCalc
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun expectLinAlgError (label : string, f : unit -> 'a) : unit =
    Expect.raises (label, fn BL.LinAlgError _ => true | _ => false, f)

  fun expectRealMatOverlaps (label : string, a : BL.real_mat, b : BL.real_mat) : unit =
    let
      val rowsA = BL.realRows a and colsA = BL.realCols a
      val rowsB = BL.realRows b and colsB = BL.realCols b
    in
      Expect.eq Int.toString (label ^ "-rows", rowsB, fn () => rowsA);
      Expect.eq Int.toString (label ^ "-cols", colsB, fn () => colsA);
      ListPair.app
        (fn (ra, rb) =>
          ListPair.app
            (fn (ea, eb) =>
              Expect.that (label ^ " entry mismatch: " ^ RB.toBallString (10, ea)
                           ^ " vs " ^ RB.toBallString (10, eb),
                RB.overlaps (ea, eb)))
            (ra, rb))
        (BL.realToLists a, BL.realToLists b)
    end

  fun expectComplexMatOverlaps (label : string, a : BL.complex_mat, b : BL.complex_mat) : unit =
    let
      val rowsA = BL.complexRows a and colsA = BL.complexCols a
      val rowsB = BL.complexRows b and colsB = BL.complexCols b
    in
      Expect.eq Int.toString (label ^ "-rows", rowsB, fn () => rowsA);
      Expect.eq Int.toString (label ^ "-cols", colsB, fn () => colsA);
      ListPair.app
        (fn (ra, rb) =>
          ListPair.app
            (fn (ea, eb) =>
              Expect.that (label ^ " entry mismatch: " ^ CB.toBallString (10, ea)
                           ^ " vs " ^ CB.toBallString (10, eb),
                CB.overlaps (ea, eb)))
            (ra, rb))
        (BL.complexToLists a, BL.complexToLists b)
    end

  fun hilbertReal (prec : int, n : int) : BL.real_mat =
    BL.realMat
      (List.tabulate (n, fn i =>
         List.tabulate (n, fn j => RB.fromRational prec (q (1, i + j + 1)))))

  (* ---- 1. Real dense matrices: basics, Hilbert solve/inv/det, QR, Cholesky, expMat, eigenvalues ---- *)
  fun testRealMatrices () =
    let
      val m2 = BL.realMat [[RB.fromInt 2, RB.fromInt 1], [RB.fromInt 1, RB.fromInt 2]]
      val mRect = BL.realMat [[RB.fromInt 1, RB.fromInt 2, RB.fromInt 3],
                              [RB.fromInt 4, RB.fromInt 5, RB.fromInt 6]]
      val h4 = hilbertReal (256, 4)
      val h8 = hilbertReal (384, 8)
      val rhs8 = BL.realMat (List.tabulate (8, fn i =>
        let
          val s = List.foldl (fn (j, acc) => R.+ (acc, q (j + 1, i + j + 1))) R.zero (List.tabulate (8, fn j => j))
        in
          [RB.fromRational 384 s]
        end))
      val wantX8 = BL.realMat (List.tabulate (8, fn j => [RB.fromInt (j + 1)]))

      val nilp = BL.realMat [[RB.zero, RB.one, RB.zero],
                             [RB.zero, RB.zero, RB.one],
                             [RB.zero, RB.zero, RB.zero]]
      val expNilp = BL.realExpMat 256 nilp
      val wantExpNilp = BL.realMat [[RB.one, RB.one, RB.fromRational 256 (q (1, 2))],
                                    [RB.zero, RB.one, RB.one],
                                    [RB.zero, RB.zero, RB.one]]
      val half = RB.fromRational 256 (q (1, 2))
      val rot = BL.realMat [[RB.zero, RB.neg half], [half, RB.zero]]
      val expRot = BL.realExpMat 256 rot
      val expNegRot = BL.realExpMat 256 (BL.realScale 256 (RB.negOne, rot))
      val (sinHalf, cosHalf) = RE.sinCos 256 half
      val wantRot = BL.realMat [[cosHalf, RB.neg sinHalf], [sinHalf, cosHalf]]

      val sym3 = BL.realMat [[RB.fromInt 2, RB.negOne, RB.zero],
                             [RB.negOne, RB.fromInt 2, RB.negOne],
                             [RB.zero, RB.negOne, RB.fromInt 2]]
      val nonSpd = BL.realMat [[RB.fromInt 1, RB.fromInt 2], [RB.fromInt 2, RB.fromInt 1]]
      val eigs2 = BL.realEigenvaluesSym 256 m2
      val eigs3 = BL.realEigenvaluesSym 256 sym3
      val sq2 = RC.sqrt2 256
      val wantEigs3 = [RB.sub 256 (RB.fromInt 2, sq2), RB.fromInt 2, RB.add 256 (RB.fromInt 2, sq2)]

      val cp2 = BL.realCharPoly 256 m2
      val cpCoeffs = BS.realToList cp2
      val trM2 = BL.realTrace 256 m2
      val detM2 = BL.realDet 256 m2
      val c0 = List.nth (cpCoeffs, 0)
      val c1 = List.nth (cpCoeffs, 1)
      val c2 = List.nth (cpCoeffs, 2)
      val cayley =
        BL.realAdd 256
          (BL.realAdd 256 (BL.realScale 256 (c0, BL.realIdentity 2),
                           BL.realScale 256 (c1, m2)),
           BL.realScale 256 (c2, BL.realPow 256 (m2, 2)))
    in
      Expect.eq Int.toString ("maxMatrixDim", 512, fn () => BL.maxMatrixDim);
      Expect.eq Int.toString ("id-rows", 3, fn () => BL.realRows (BL.realIdentity 3));
      Expect.eq Int.toString ("zero-cols", 4, fn () => BL.realCols (BL.realZero (2, 4)));
      Expect.that ("sub-1-2", RB.containsInt (BL.realSub (mRect, 1, 2), z 6));
      Expect.eq Int.toString ("transpose-rows", 3, fn () => BL.realRows (BL.realTranspose mRect));
      Expect.that ("trace-m2", RB.containsInt (trM2, z 4));
      Expect.that ("det-m2", RB.containsInt (detM2, z 3));
      Expect.that ("det-h4", RB.overlaps (BL.realDet 256 h4, RB.fromRational 256 (q (1, 6048000))));

      (* Norms: ||m2||_F = sqrt(10), ||m2||_inf = 3 *)
      Expect.that ("frobNorm-m2", RB.containsInt (RB.sqr 256 (BL.realFrobeniusNorm 256 m2), z 10));
      Expect.that ("infNorm-m2", RB.containsInt (BL.realInfNorm 256 m2, z 3));

      (* Arithmetic & powers *)
      Expect.that ("add-sub-cancel",
        List.all (List.all RB.containsZero) (BL.realToLists (BL.realSubMat 64 (m2, m2))));
      Expect.that ("pow-0",
        ListPair.all (fn (a, b) => ListPair.all RB.overlaps (a, b))
          (BL.realToLists (BL.realPow 64 (m2, 0)), BL.realToLists (BL.realIdentity 2)));

      (* LU *)
      (case BL.realLu 256 h4 of
         SOME {perm, l, u, sign} =>
           let
             val lu = BL.realMul 256 (l, u)
             val pRows = List.map (fn idx => List.nth (BL.realToLists h4, idx)) perm
           in
             Expect.that ("lu-sign", sign = 1 orelse sign = ~1);
             expectRealMatOverlaps ("lu-PA=LU", BL.realMat pRows, lu)
           end
       | NONE => Expect.fail "realLu H4 expected SOME");

      (* Rump-verified solve and inv on ill-conditioned 8x8 Hilbert matrix *)
      (case BL.realSolve 384 (h8, rhs8) of
         SOME sol =>
           (expectRealMatOverlaps ("solve-h8", sol, wantX8);
            Expect.that ("solve-h8-tight",
              List.all (List.all (fn e => RB.relAccuracyBits e >= 200)) (BL.realToLists sol)))
       | NONE => Expect.fail "realSolve H8 expected SOME");

      (case BL.realInv 384 h8 of
         SOME h8Inv =>
           expectRealMatOverlaps ("h8*inv(h8)=I", BL.realMul 384 (h8, h8Inv), BL.realIdentity 8)
       | NONE => Expect.fail "realInv H8 expected SOME");

      (* CharPoly & Cayley-Hamilton *)
      Expect.eq Int.toString ("charPoly-len", 3, fn () => List.length cpCoeffs);
      Expect.that ("charPoly-0", RB.containsInt (c0, z 3));
      Expect.that ("charPoly-1", RB.containsInt (c1, z ~4));
      Expect.that ("charPoly-2", RB.containsInt (c2, z 1));
      Expect.that ("cayley-hamilton", List.all (List.all RB.containsZero) (BL.realToLists cayley));

      (* Householder QR *)
      let
        val {q = qMat, r = rMat} = BL.realQr 256 h4
        val qtq = BL.realMul 256 (BL.realTranspose qMat, qMat)
      in
        expectRealMatOverlaps ("qr-QR=H4", BL.realMul 256 (qMat, rMat), h4);
        expectRealMatOverlaps ("qr-QTQ=I", qtq, BL.realIdentity 4);
        Expect.that ("qr-R-upper-tri",
          RB.containsZero (BL.realSub (rMat, 2, 0))
          andalso RB.containsZero (BL.realSub (rMat, 3, 1)))
      end;

      (* Cholesky *)
      (case BL.realCholesky 256 h4 of
         SOME lMat =>
           expectRealMatOverlaps ("chol-LLT=H4", BL.realMul 256 (lMat, BL.realTranspose lMat), h4)
       | NONE => Expect.fail "realCholesky H4 expected SOME");
      Expect.that ("chol-non-spd-NONE", not (Option.isSome (BL.realCholesky 64 nonSpd)));

      (* Matrix exponential *)
      expectRealMatOverlaps ("expMat-nilpotent", expNilp, wantExpNilp);
      expectRealMatOverlaps ("expMat-rot", expRot, wantRot);
      expectRealMatOverlaps ("expMat-inv", BL.realMul 256 (expRot, expNegRot), BL.realIdentity 2);

      (* Symmetric eigenvalues *)
      Expect.eq Int.toString ("eigs2-len", 2, fn () => List.length eigs2);
      Expect.that ("eigs2-match",
        List.all (fn want => List.exists (fn got => RB.containsInt (got, z want)) eigs2) [1, 3]);
      Expect.eq Int.toString ("eigs3-len", 3, fn () => List.length eigs3);
      Expect.that ("eigs3-match",
        List.all (fn want => List.exists (fn got => RB.overlaps (got, want)) eigs3) wantEigs3);

      (* LinAlgError checks *)
      expectLinAlgError ("empty-realMat", fn () => BL.realMat []);
      expectLinAlgError ("ragged-realMat", fn () => BL.realMat [[RB.one], [RB.one, RB.zero]]);
      expectLinAlgError ("oob-realSub", fn () => BL.realSub (m2, 2, 0));
      expectLinAlgError ("mismatch-add", fn () => BL.realAdd 64 (m2, mRect));
      expectLinAlgError ("mismatch-mul", fn () => BL.realMul 64 (mRect, m2));
      expectLinAlgError ("nonsquare-trace", fn () => BL.realTrace 64 mRect);
      expectLinAlgError ("nonsquare-det", fn () => BL.realDet 64 mRect);
      expectLinAlgError ("over-maxMatrixDim", fn () => BL.realIdentity (BL.maxMatrixDim + 1))
    end

  (* ---- 2. Complex dense matrices ---- *)
  fun testComplexMatrices () =
    let
      val c4 = CB.fromInt 4
      val c1pI = CB.rect (RB.one, RB.one)
      val c1mI = CB.rect (RB.one, RB.negOne)
      val hpd = BL.complexMat [[c4, c1pI], [c1mI, CB.fromInt 3]]
      (* det([[4, 1+i], [1-i, 3]]) = 12 - 2 = 10, trace = 7 *)
      val rhs = BL.complexMat [[CB.fromInt 1], [CB.i]]
      val rot3 = BL.complexMat
        [[CB.zero, CB.fromInt ~1, CB.zero],
         [CB.one, CB.zero, CB.zero],
         [CB.zero, CB.zero, CB.fromInt 5]]
      val eigs3 = BL.complexEigenvalues 256 rot3
      val wantEigs3 = [CB.i, CB.neg CB.i, CB.fromInt 5]
      val mA = BL.complexMat [[CB.fromInt 1, CB.i], [CB.zero, CB.fromInt 2]]
      val expA = BL.complexExpMat 256 mA
      val expNegA = BL.complexExpMat 256 (BL.complexScale 256 (CB.fromInt ~1, mA))
      val nonHpd = BL.complexMat [[CB.one, CB.fromInt 3], [CB.fromInt 3, CB.one]]
    in
      Expect.eq Int.toString ("c-id-rows", 3, fn () => BL.complexRows (BL.complexIdentity 3));
      Expect.eq Int.toString ("c-zero-cols", 2, fn () => BL.complexCols (BL.complexZero (3, 2)));
      Expect.that ("c-sub", CB.contains (BL.complexSub (hpd, 0, 1), c1pI));
      Expect.that ("c-conjTranspose",
        CB.contains (BL.complexSub (BL.complexConjTranspose hpd, 1, 0), c1mI));
      Expect.that ("c-transpose",
        CB.contains (BL.complexSub (BL.complexTranspose hpd, 1, 0), c1pI));
      Expect.that ("c-trace", CB.contains (BL.complexTrace 256 hpd, CB.fromInt 7));
      Expect.that ("c-det", CB.contains (BL.complexDet 256 hpd, CB.fromInt 10));
      Expect.that ("c-infNorm", RB.isPositive (BL.complexInfNorm 64 hpd));
      Expect.that ("c-frobNorm", RB.isPositive (BL.complexFrobeniusNorm 64 hpd));

      Expect.that ("c-add-sub-zero",
        List.all (List.all CB.containsZero)
          (BL.complexToLists (BL.complexSubMat 64 (BL.complexAdd 64 (hpd, hpd),
                                                  BL.complexScale 64 (CB.fromInt 2, hpd)))));
      Expect.that ("c-pow-0",
        ListPair.all (fn (a, b) => ListPair.all CB.overlaps (a, b))
          (BL.complexToLists (BL.complexPow 64 (hpd, 0)), BL.complexToLists (BL.complexIdentity 2)));

      (case BL.complexLu 256 hpd of
         SOME {perm, l, u, sign} =>
           let
             val lu = BL.complexMul 256 (l, u)
             val pRows = List.map (fn idx => List.nth (BL.complexToLists hpd, idx)) perm
           in
             Expect.that ("c-lu-sign", sign = 1 orelse sign = ~1);
             expectComplexMatOverlaps ("c-lu", BL.complexMat pRows, lu)
           end
       | NONE => Expect.fail "complexLu expected SOME");

      (case (BL.complexSolve 256 (hpd, rhs), BL.complexInv 256 hpd) of
         (SOME x, SOME invH) =>
           (expectComplexMatOverlaps ("c-solve", BL.complexMul 256 (hpd, x), rhs);
            expectComplexMatOverlaps ("c-inv", BL.complexMul 256 (hpd, invH), BL.complexIdentity 2))
       | _ => Expect.fail "complexSolve/Inv expected SOME");

      let
        val cp = BS.complexToList (BL.complexCharPoly 256 hpd)
      in
        Expect.eq Int.toString ("c-charPoly-len", 3, fn () => List.length cp);
        Expect.that ("c-charPoly-0", CB.contains (List.nth (cp, 0), CB.fromInt 10));
        Expect.that ("c-charPoly-1", CB.contains (List.nth (cp, 1), CB.fromInt ~7));
        Expect.that ("c-charPoly-2", CB.contains (List.nth (cp, 2), CB.one))
      end;

      let
        val {q = cq, r = cr} = BL.complexQr 256 hpd
        val qhq = BL.complexMul 256 (BL.complexConjTranspose cq, cq)
      in
        expectComplexMatOverlaps ("c-qr-QR=A", BL.complexMul 256 (cq, cr), hpd);
        expectComplexMatOverlaps ("c-qr-QHQ=I", qhq, BL.complexIdentity 2);
        Expect.that ("c-qr-R-upper", CB.containsZero (BL.complexSub (cr, 1, 0)))
      end;

      (case BL.complexCholesky 256 hpd of
         SOME cl =>
           expectComplexMatOverlaps ("c-chol", BL.complexMul 256 (cl, BL.complexConjTranspose cl), hpd)
       | NONE => Expect.fail "complexCholesky HPD expected SOME");
      Expect.that ("c-chol-non-hpd", not (Option.isSome (BL.complexCholesky 64 nonHpd)));

      expectComplexMatOverlaps ("c-expMat-inv", BL.complexMul 256 (expA, expNegA), BL.complexIdentity 2);

      Expect.eq Int.toString ("c-eigs-len", 3, fn () => List.length eigs3);
      Expect.that ("c-eigs-match",
        List.all (fn want => List.exists (fn got => CB.overlaps (got, want)) eigs3) wantEigs3);

      expectLinAlgError ("c-empty", fn () => BL.complexMat [])
    end

  (* ---- 3. LLL lattice reduction & PSLQ integer relations ---- *)
  fun testLllAndPslq () =
    let
      val basis4 =
        [[z 1, z 0, z 0, z 10007],
         [z 0, z 1, z 0, z 20011],
         [z 0, z 0, z 1, z 30013],
         [z 0, z 0, z 0, z 40009]]
      val red4 = BL.lllReduce {prec = 256, delta = q (3, 4)} basis4
      fun toRealMat rows = BL.realMat (List.map (List.map RB.fromIntInf) rows)
      val detOrig = BL.realDet 256 (toRealMat basis4)
      val detRed = BL.realDet 256 (toRealMat red4)

      fun normSq row =
        List.foldl (fn (v, acc) => IntInf.+ (acc, IntInf.* (v, v))) (z 0) row

      (* Check unimodularity: red4 * basis4^{-1} has exact integer entries *)
      val unimodOk =
        case BL.realInv 256 (toRealMat basis4) of
          NONE => false
        | SOME invB =>
            let
              val u = BL.realMul 256 (toRealMat red4, invB)
            in
              List.all (List.all (fn entry => Option.isSome (RB.roundInt entry))) (BL.realToLists u)
            end

      (* PSLQ 1: plastic number root x^3 - x - 1 = 0 *)
      val plasticStr = "1.32471795724474602596090885447809734073440405690173336453401505030282785124554759405469935"
      val alpha = Option.valOf (RB.fromString 256 plasticStr)
      val alpha2 = RB.sqr 256 alpha
      val alpha3 = RB.mul 256 (alpha2, alpha)

      (* PSLQ 2: Machin pi/4 = 4*atan(1/5) - atan(1/239) *)
      val pi4 = RB.mul2Exp (RC.pi 256, z ~2)
      val atan1_5 = RE.atan 256 (RB.fromRational 256 (q (1, 5)))
      val atan1_239 = RE.atan 256 (RB.fromRational 256 (q (1, 239)))

      fun checkRelation (label : string, xs : RB.t list, rel : IntInf.int list, wantCanonical : IntInf.int list) : unit =
        let
          val nonzero = List.exists (fn m => IntInf.compare (m, z 0) <> EQUAL) rel
          val sum =
            ListPair.foldl (fn (m, x, acc) => RB.add 256 (acc, RB.mul 256 (RB.fromIntInf m, x)))
              RB.zero (rel, xs)
          val negWant = List.map IntInf.~ wantCanonical
          val eqDirect = ListPair.all (fn (a, b) => IntInf.compare (a, b) = EQUAL) (rel, wantCanonical)
          val eqNeg = ListPair.all (fn (a, b) => IntInf.compare (a, b) = EQUAL) (rel, negWant)
        in
          Expect.that (label ^ "-nonzero", nonzero);
          Expect.that (label ^ "-containsZero", RB.containsZero sum);
          Expect.that (label ^ "-exact-rel", eqDirect orelse eqNeg)
        end
    in
      Expect.eq Int.toString ("lll-4x4-rows", 4, fn () => List.length red4);
      Expect.that ("lll-det-preserved",
        RB.overlaps (RB.abs detRed, RB.abs detOrig));
      Expect.that ("lll-unimodular", unimodOk);
      Expect.that ("lll-short-first-vec",
        IntInf.<= (normSq (List.nth (red4, 0)), z 100));
      Expect.that ("lll-short-all-vecs",
        List.all (fn row => IntInf.< (normSq row, z 2000000)) red4);
      expectLinAlgError ("lll-bad-delta-quarter",
        fn () => BL.lllReduce {prec = 64, delta = q (1, 4)} basis4);
      expectLinAlgError ("lll-bad-delta-one",
        fn () => BL.lllReduce {prec = 64, delta = R.one} basis4);
      expectLinAlgError ("lll-ragged",
        fn () => BL.lllReduce {prec = 64, delta = q (3, 4)} [[z 1], [z 1, z 2]]);

      (case BL.pslq {prec = 256, maxSteps = 200, maxCoeffBits = 32}
              [RB.one, alpha, alpha2, alpha3] of
         SOME rel => checkRelation ("pslq-plastic", [RB.one, alpha, alpha2, alpha3], rel, [z ~1, z ~1, z 0, z 1])
       | NONE => Expect.fail "pslq plastic expected SOME");

      (case BL.pslq {prec = 256, maxSteps = 200, maxCoeffBits = 32}
              [pi4, atan1_5, atan1_239] of
         SOME rel => checkRelation ("pslq-machin", [pi4, atan1_5, atan1_239], rel, [z 1, z ~4, z 1])
       | NONE => Expect.fail "pslq machin expected SOME");

      Expect.that ("pslq-independent-none",
        not (Option.isSome (BL.pslq {prec = 128, maxSteps = 25, maxCoeffBits = 8}
                                    [RB.one, RC.pi 128, RC.e 128])))
    end

  fun testCalcQuadAndSum () =
    let
      val p = 160
      val qOpts = {prec = p, relTolBits = 100, absTolBits = 100, maxEvals = 16384, maxDepth = 16}
      val defQ = BC.defaultQuadOpts
      val _ = Expect.that ("defaultQuadOpts prec > 0", #prec defQ > 0)

      (* 1. integrateReal: 1/(1+z^2) on [0, 1] -> pi/4 *)
      fun fAtan p' z' = CB.inv p' (CB.add p' (CB.one, CB.sqr p' z'))
      val resAtan = BC.integrateReal qOpts (fAtan, RB.zero, RB.one)
      val refPi4 = RB.mul p (RC.pi p, RB.fromRational p (q (1, 4)))

      (* 2. integrateReal: exp(-z^2) on [0, 1] -> sqrt(pi)/2 * erf(1) *)
      fun fGauss p' z' = CE.exp p' (CB.neg (CB.sqr p' z'))
      val resGauss = BC.integrateReal qOpts (fGauss, RB.zero, RB.one)
      val refGauss = RB.mul p (RB.mul p (RC.sqrtPi p, RB.fromRational p (q (1, 2))),
                             SB.erfReal p RB.one)

      (* 3. integrateReal: Runge 1/(1 + 25 z^2) on [-1, 1] -> (2/5) * atan(5) *)
      val c25 = CB.fromInt 25
      fun fRunge p' z' = CB.inv p' (CB.add p' (CB.one, CB.mul p' (c25, CB.sqr p' z')))
      val resRunge = BC.integrateReal qOpts (fRunge, RB.negOne, RB.one)
      val refRunge = RB.mul p (RB.fromRational p (q (2, 5)), RE.atan p (RB.fromInt 5))

      (* 4. integrateReal: oscillatory cos(20 z) on [0, 1] -> sin(20)/20 *)
      val c20 = CB.fromInt 20
      fun fOsc p' z' = CE.cos p' (CB.mul p' (c20, z'))
      val resOsc = BC.integrateReal qOpts (fOsc, RB.zero, RB.one)
      val refOsc = RB.divide p (RE.sin p (RB.fromInt 20), RB.fromInt 20)

      (* 5. integrateReal budget exhaustion remains sound *)
      val tightBudget = {prec = 64, relTolBits = 50, absTolBits = 50, maxEvals = 4, maxDepth = 0}
      val resExhaust = BC.integrateReal tightBudget (fRunge, RB.negOne, RB.one)

      (* 6. integrateRealTanhSinh: endpoint singularities *)
      val tsOpts = {prec = 128, relTolBits = 75, absTolBits = 75, maxEvals = 16384, maxDepth = 12}
      fun fInvSqrt p' x' = RB.rsqrt p' x'
      val resInvSqrt = BC.integrateRealTanhSinh tsOpts (fInvSqrt, RB.zero, RB.one)

      fun fLn p' x' = RE.ln p' x'
      val resLn = BC.integrateRealTanhSinh tsOpts (fLn, RB.zero, RB.one)

      fun fArcsin p' x' = RB.rsqrt p' (RB.sub p' (RB.one, RB.sqr p' x'))
      val resArcsin = BC.integrateRealTanhSinh tsOpts (fArcsin, RB.negOne, RB.one)

      (* 7. integrateComplex: Cauchy integral oint dz/z = 2*pi*i around square *)
      val p1m1 = CB.rect (RB.one, RB.negOne)
      val p1p1 = CB.rect (RB.one, RB.one)
      val m1p1 = CB.rect (RB.negOne, RB.one)
      val m1m1 = CB.rect (RB.negOne, RB.negOne)
      fun invZ p' z' = CB.inv p' z'
      val s1 = BC.integrateComplex qOpts (invZ, p1m1, p1p1)
      val s2 = BC.integrateComplex qOpts (invZ, p1p1, m1p1)
      val s3 = BC.integrateComplex qOpts (invZ, m1p1, m1m1)
      val s4 = BC.integrateComplex qOpts (invZ, m1m1, p1m1)
      val cauchy1 = CB.add p (CB.add p (s1, s2), CB.add p (s3, s4))
      val ref2PiI = CB.rect (RB.zero, RB.mul p (RB.fromInt 2, RC.pi p))

      (* Holistic contour integral of entire exp(z^2) = 0 *)
      fun expZ2 p' z' = CE.exp p' (CB.sqr p' z')
      val c0 = CB.zero
      val c1 = CB.one
      val c1i = CB.rect (RB.one, RB.one)
      val ci = CB.i
      val e1 = BC.integrateComplex qOpts (expZ2, c0, c1)
      val e2 = BC.integrateComplex qOpts (expZ2, c1, c1i)
      val e3 = BC.integrateComplex qOpts (expZ2, c1i, ci)
      val e4 = BC.integrateComplex qOpts (expZ2, ci, c0)
      val cauchyZero = CB.add p (CB.add p (e1, e2), CB.add p (e3, e4))

      (* 8. sumEulerMaclaurin: Basel sum 1/n^2 = pi^2/6, 1/n^3 = zeta(3), 1/(n^2+1), and exp(-n^2) *)
      val emPrec = 96
      fun baselTerm p' s =
        let val n = BS.realLength s in BS.realInv p' (n, BS.realMul p' (n, s, s)) end
      fun baselTail p' k =
        if k <= 1 then RB.posInf
        else RB.inv p' (RB.powInt p' (RB.fromInt k, z 13))
      val baselSum = BC.sumEulerMaclaurin {prec = emPrec, maxTerms = 128}
        {term = baselTerm, tailBound = baselTail, start = 1, order = 6}
      val refBasel = RB.divide emPrec (RB.sqr emPrec (RC.pi emPrec), RB.fromInt 6)

      fun aperyTerm p' s =
        let
          val n = BS.realLength s
          val s2 = BS.realMul p' (n, s, s)
        in
          BS.realInv p' (n, BS.realMul p' (n, s2, s))
        end
      fun aperyTail p' k =
        if k <= 1 then RB.posInf
        else RB.mul p' (RB.fromInt 2, RB.inv p' (RB.powInt p' (RB.fromInt k, z 14)))
      val aperySum = BC.sumEulerMaclaurin {prec = emPrec, maxTerms = 128}
        {term = aperyTerm, tailBound = aperyTail, start = 1, order = 6}
      val refApery = SB.zetaReal emPrec (RB.fromInt 3)

      fun lorentzTerm p' s =
        let
          val n = BS.realLength s
          val s2 = BS.realMul p' (n, s, s)
        in
          BS.realInv p' (n, BS.realAdd p' (s2, BS.realConst RB.one))
        end
      fun lorentzTail p' k =
        if k <= 1 then RB.posInf
        else RB.mul p' (RB.fromInt 4, RB.inv p' (RB.powInt p' (RB.fromInt k, z 13)))
      val lorentzSum = BC.sumEulerMaclaurin {prec = emPrec, maxTerms = 128}
        {term = lorentzTerm, tailBound = lorentzTail, start = 1, order = 6}
      val piEm = RC.pi emPrec
      val refLorentz = RB.mul emPrec
        (RB.sub emPrec (RB.mul emPrec (piEm, RE.coth emPrec piEm), RB.one),
         RB.fromRational emPrec (q (1, 2)))

      (* Rapidly decaying sum_{n=1}^inf exp(-n^2) at prec = 192: (theta_3(0, i/pi) - 1)/2 *)
      fun gaussTerm p' s =
        let val n = BS.realLength s
        in BS.realExp p' (n, BS.realNeg (BS.realMul p' (n, s, s))) end
      fun gaussTail p' k =
        RB.mul p' (RB.fromInt 2, RE.exp p' (RB.fromInt (1 - k * k)))
      val gaussSum = BC.sumEulerMaclaurin {prec = 192, maxTerms = 128}
        {term = gaussTerm, tailBound = gaussTail, start = 1, order = 6}
      val tauGauss = CB.rect (RB.zero, RB.inv 192 (RC.pi 192))
      val thGauss = SB.jacobiTheta 192 (CB.zero, tauGauss)
      val refGaussSum = RB.mul 192 (RB.sub 192 (CB.re (#t3 thGauss), RB.one),
                                    RB.fromRational 192 (q (1, 2)))
    in
      Expect.that ("integrateReal atan finite", RB.isFinite resAtan);
      Expect.that ("integrateReal atan overlaps pi/4", RB.overlaps (resAtan, refPi4));
      Expect.that ("integrateReal atan acc >= 90", RB.relAccuracyBits resAtan >= 90);

      Expect.that ("integrateReal gauss finite", RB.isFinite resGauss);
      Expect.that ("integrateReal gauss overlaps erf", RB.overlaps (resGauss, refGauss));
      Expect.that ("integrateReal gauss acc >= 90", RB.relAccuracyBits resGauss >= 90);

      Expect.that ("integrateReal Runge finite", RB.isFinite resRunge);
      Expect.that ("integrateReal Runge overlaps", RB.overlaps (resRunge, refRunge));
      Expect.that ("integrateReal Runge acc >= 90", RB.relAccuracyBits resRunge >= 90);

      Expect.that ("integrateReal osc finite", RB.isFinite resOsc);
      Expect.that ("integrateReal osc overlaps", RB.overlaps (resOsc, refOsc));
      Expect.that ("integrateReal osc acc >= 90", RB.relAccuracyBits resOsc >= 90);

      Expect.that ("integrateReal budget exhaust sound",
        not (RB.isFinite resExhaust) orelse RB.overlaps (resExhaust, refRunge));

      Expect.that ("tanh-sinh 1/sqrt(x) finite", RB.isFinite resInvSqrt);
      Expect.that ("tanh-sinh 1/sqrt(x) = 2", RB.overlaps (resInvSqrt, RB.fromInt 2));
      Expect.that ("tanh-sinh 1/sqrt(x) acc >= 60", RB.relAccuracyBits resInvSqrt >= 60);

      Expect.that ("tanh-sinh ln(x) finite", RB.isFinite resLn);
      Expect.that ("tanh-sinh ln(x) = -1", RB.overlaps (resLn, RB.negOne));
      Expect.that ("tanh-sinh ln(x) acc >= 60", RB.relAccuracyBits resLn >= 60);

      Expect.that ("tanh-sinh 1/sqrt(1-x^2) finite", RB.isFinite resArcsin);
      Expect.that ("tanh-sinh 1/sqrt(1-x^2) = pi", RB.overlaps (resArcsin, RC.pi 128));
      Expect.that ("tanh-sinh 1/sqrt(1-x^2) acc >= 60", RB.relAccuracyBits resArcsin >= 60);

      Expect.that ("integrateComplex cauchy 1/z finite", CB.isFinite cauchy1);
      Expect.that ("integrateComplex cauchy 1/z = 2pi i", CB.overlaps (cauchy1, ref2PiI));
      Expect.that ("integrateComplex cauchy 1/z acc >= 80", CB.relAccuracyBits cauchy1 >= 80);

      Expect.that ("integrateComplex exp(z^2) finite", CB.isFinite cauchyZero);
      Expect.that ("integrateComplex exp(z^2) = 0", CB.containsZero cauchyZero);

      Expect.that ("sumEulerMaclaurin Basel finite", RB.isFinite baselSum);
      Expect.that ("sumEulerMaclaurin Basel = pi^2/6", RB.overlaps (baselSum, refBasel));
      Expect.that ("sumEulerMaclaurin Basel acc >= 85", RB.relAccuracyBits baselSum >= 85);

      Expect.that ("sumEulerMaclaurin Apery finite", RB.isFinite aperySum);
      Expect.that ("sumEulerMaclaurin Apery = zeta(3)", RB.overlaps (aperySum, refApery));
      Expect.that ("sumEulerMaclaurin Apery acc >= 85", RB.relAccuracyBits aperySum >= 85);

      Expect.that ("sumEulerMaclaurin Lorentz finite", RB.isFinite lorentzSum);
      Expect.that ("sumEulerMaclaurin Lorentz = (pi coth pi - 1)/2", RB.overlaps (lorentzSum, refLorentz));
      Expect.that ("sumEulerMaclaurin Lorentz acc >= 85", RB.relAccuracyBits lorentzSum >= 85);

      Expect.that ("sumEulerMaclaurin gaussSum finite", RB.isFinite gaussSum);
      Expect.that ("sumEulerMaclaurin gaussSum = (theta3(0,i/pi)-1)/2", RB.overlaps (gaussSum, refGaussSum));
      Expect.that ("sumEulerMaclaurin gaussSum acc >= 180", RB.relAccuracyBits gaussSum >= 180)
    end

  fun testCalcRoots () =
    let
      val defR = BC.defaultRootOpts
      val _ = Expect.that ("defaultRootOpts prec > 0", #prec defR > 0)
      val rOpts128 = {prec = 160, tolBits = 130, maxIters = 128}
      val rOpts512 = {prec = 512, tolBits = 450, maxIters = 256}

      (* 1. findRootReal: cos x - x = 0 on [0, 1] *)
      fun dottieJet p' x' =
        (RB.sub p' (RE.cos p' x', x'),
         RB.sub p' (RB.neg (RE.sin p' x'), RB.one))
      val bracket01 = RB.fromInterval 160 (BF.zero, BF.one)

      (* 2. findRootReal: x^3 - 2 = 0 on [1, 2] *)
      fun cbrt2Jet p' x' =
        (RB.sub p' (RB.powInt p' (x', z 3), RB.fromInt 2),
         RB.mul p' (RB.fromInt 3, RB.sqr p' x'))
      val bracket12 = RB.fromInterval 160 (BF.fromInt 1, BF.fromInt 2)

      (* 3. findRootReal: x^2 + 1 = 0 on [-1, 1] -> NoRoot *)
      fun noRootJet p' x' =
        (RB.add p' (RB.sqr p' x', RB.one),
         RB.mul p' (RB.fromInt 2, x'))
      val bracketM11 = RB.fromInterval 160 (BF.fromInt ~1, BF.fromInt 1)

      (* 4. findRootComplex: z^3 - 1 = 0 around -1/2 + 17/20 i *)
      fun cube1Jet p' z' =
        (CB.sub p' (CB.powInt p' (z', z 3), CB.one),
         CB.scale p' (RB.fromInt 3, CB.sqr p' z'))
      val boxW3 = CB.addError2Exp (CB.fromRationalPair 160 (q (~1, 2), q (17, 20)), z ~3)
      val refW3 = CB.rect (RB.fromRational 160 (q (~1, 2)),
                           RB.mul 160 (RB.sqrt 160 (RB.fromInt 3), RB.fromRational 160 (q (1, 2))))

      (* 5. findRootComplex: exp(z) - z - 2 = 0 around 1.15 + 0i *)
      fun expRootJet p' z' =
        let val ez = CE.exp p' z'
        in (CB.sub p' (ez, CB.add p' (z', CB.fromInt 2)), CB.sub p' (ez, CB.one)) end
      val boxExp = CB.addError2Exp (CB.fromRational 160 (q (23, 20)), z ~2)

      (* 6. findRootComplex NoRoot: z^2 + 10 around 0 with rad 1/2 *)
      fun noCRootJet p' z' = (CB.add p' (CB.sqr p' z', CB.fromInt 10), CB.mul2Exp (z', z 1))
      val boxNo = CB.addError2Exp (CB.zero, z ~1)

      (* 7. refinePolyRootReal: x^3 - x - 1 = 0 and x^5 - x - 1 = 0 at prec = 512 *)
      val plasticPoly = [R.fromInt ~1, R.fromInt ~1, R.zero, R.one]
      val plasticBracket = RB.fromInterval 512 (BF.fromInt 1, BF.fromInt 2)
      val quinticPoly = [R.fromInt ~1, R.fromInt ~1, R.zero, R.zero, R.zero, R.one]

      (* 8. refinePolyRootComplex: x^4 + 1 = 0 near 0.7 + 0.7i at prec = 512 *)
      val cyclotomic4 = [R.one, R.zero, R.zero, R.zero, R.one]
      val boxCyc = CB.addError2Exp (CB.fromRationalPair 512 (q (7, 10), q (7, 10)), z ~2)
      val invSqrt2 = RB.rsqrt 512 (RB.fromInt 2)
      val refCyc = CB.rect (invSqrt2, invSqrt2)

      (* 9. isolateRealPolyRoots *)
      val rootsSq2 = BC.isolateRealPolyRoots 128 [R.fromInt ~2, R.zero, R.one]
      val roots123 = BC.isolateRealPolyRoots 128 [R.fromInt ~6, R.fromInt 11, R.fromInt ~6, R.one]
      (* (x - 1)^2 (x - 2) = x^3 - 4x^2 + 5x - 2 *)
      val rootsMult = BC.isolateRealPolyRoots 128 [R.fromInt ~2, R.fromInt 5, R.fromInt ~4, R.one]
      (* Clustered: (x + 2)(x - 1)(x - 1001/1000) = x^3 - 1/1000 x^2 - 3001/1000 x + 2002/1000 *)
      val rootsCluster = BC.isolateRealPolyRoots 128
        [q (2002, 1000), q (~3001, 1000), q (~1, 1000), R.one]
      val rootsNone = BC.isolateRealPolyRoots 128 cyclotomic4
      (* Mignotte x^5 - (50x - 1)^2 = x^5 - 2500 x^2 + 100 x - 1 *)
      val mignottePoly = [R.fromInt ~1, R.fromInt 100, R.fromInt ~2500, R.zero, R.zero, R.one]
      val rootsMignotte = BC.isolateRealPolyRoots 160 mignottePoly

      fun checkStrictlyOrderedDisjoint (label, []) = Expect.that (label ^ " non-empty check", true)
        | checkStrictlyOrderedDisjoint (_, [_]) = ()
        | checkStrictlyOrderedDisjoint (label, a :: b :: rest) =
            (Expect.that (label ^ " strictly increasing & disjoint", RB.lt (a, b) = RB.SurelyTrue);
             checkStrictlyOrderedDisjoint (label, b :: rest))
    in
      (case BC.findRootReal rOpts128 (dottieJet, bracket01) of
         BC.UniqueRoot r =>
           Expect.that ("dottie residual contains zero",
             RB.containsZero (RB.sub 160 (RE.cos 160 r, r)))
       | _ => Expect.fail "findRootReal dottie expected UniqueRoot");

      (case BC.findRootReal rOpts128 (cbrt2Jet, bracket12) of
         BC.UniqueRoot r =>
           Expect.that ("cbrt2 matches 2^(1/3)",
             RB.overlaps (r, RB.rootN 160 (3, RB.fromInt 2)))
       | _ => Expect.fail "findRootReal cbrt2 expected UniqueRoot");

      (case BC.findRootReal rOpts128 (noRootJet, bracketM11) of
         BC.NoRoot => ()
       | _ => Expect.fail "findRootReal x^2+1 expected NoRoot");

      (case BC.findRootComplex rOpts128 (cube1Jet, boxW3) of
         BC.UniqueRoot zr =>
           Expect.that ("cube1 matches omega", CB.overlaps (zr, refW3))
       | _ => Expect.fail "findRootComplex cube1 expected UniqueRoot");

      (case BC.findRootComplex rOpts128 (expRootJet, boxExp) of
         BC.UniqueRoot zr =>
           Expect.that ("exp root residual contains zero",
             CB.containsZero (CB.sub 160 (CE.exp 160 zr, CB.add 160 (zr, CB.fromInt 2))))
       | _ => Expect.fail "findRootComplex exp expected UniqueRoot");

      (case BC.findRootComplex rOpts128 (noCRootJet, boxNo) of
         BC.NoRoot => ()
       | _ => Expect.fail "findRootComplex NoRoot expected NoRoot");

      (case BC.refinePolyRootReal rOpts512 (plasticPoly, plasticBracket) of
         BC.UniqueRoot rp =>
           let
             val res = RB.sub 512 (RB.sub 512 (RB.powInt 512 (rp, z 3), rp), RB.one)
           in
             Expect.that ("plastic residual 512 contains zero", RB.containsZero res);
             Expect.that ("plastic 512 acc >= 420", RB.relAccuracyBits rp >= 420)
           end
       | _ => Expect.fail "refinePolyRootReal plastic expected UniqueRoot");

      (case BC.refinePolyRootReal rOpts512 (quinticPoly, plasticBracket) of
         BC.UniqueRoot rq =>
           let
             val res = RB.sub 512 (RB.sub 512 (RB.powInt 512 (rq, z 5), rq), RB.one)
           in
             Expect.that ("quintic residual 512 contains zero", RB.containsZero res);
             Expect.that ("quintic 512 acc >= 420", RB.relAccuracyBits rq >= 420)
           end
       | _ => Expect.fail "refinePolyRootReal quintic expected UniqueRoot");

      (case BC.refinePolyRootComplex rOpts512 (cyclotomic4, boxCyc) of
         BC.UniqueRoot zc =>
           (Expect.that ("x^4+1 matches (1+i)/sqrt(2)", CB.overlaps (zc, refCyc));
            Expect.that ("x^4+1 512 acc >= 420", CB.relAccuracyBits zc >= 420))
       | _ => Expect.fail "refinePolyRootComplex x^4+1 expected UniqueRoot");

      Expect.eq Int.toString ("isolate x^2-2 count", 2, fn () => List.length rootsSq2);
      checkStrictlyOrderedDisjoint ("isolate x^2-2", rootsSq2);
      (case rootsSq2 of
         [r0, r1] =>
           (Expect.that ("isolate -sqrt2", RB.overlaps (r0, RB.neg (RB.sqrt 128 (RB.fromInt 2))));
            Expect.that ("isolate +sqrt2", RB.overlaps (r1, RB.sqrt 128 (RB.fromInt 2))))
       | _ => ());

      Expect.eq Int.toString ("isolate (x-1)(x-2)(x-3) count", 3, fn () => List.length roots123);
      checkStrictlyOrderedDisjoint ("isolate 1,2,3", roots123);
      (case roots123 of
         [r0, r1, r2] =>
           (Expect.that ("isolate root 1", RB.contains (r0, RB.one));
            Expect.that ("isolate root 2", RB.contains (r1, RB.fromInt 2));
            Expect.that ("isolate root 3", RB.contains (r2, RB.fromInt 3)))
       | _ => ());

      Expect.eq Int.toString ("isolate (x-1)^2(x-2) distinct count", 2, fn () => List.length rootsMult);
      checkStrictlyOrderedDisjoint ("isolate mult", rootsMult);
      (case rootsMult of
         [r0, r1] =>
           (Expect.that ("isolate mult root 1", RB.contains (r0, RB.one));
            Expect.that ("isolate mult root 2", RB.contains (r1, RB.fromInt 2)))
       | _ => ());

      Expect.eq Int.toString ("isolate clustered count", 3, fn () => List.length rootsCluster);
      checkStrictlyOrderedDisjoint ("isolate clustered", rootsCluster);
      (case rootsCluster of
         [r0, r1, r2] =>
           (Expect.that ("isolate cluster -2", RB.contains (r0, RB.fromInt ~2));
            Expect.that ("isolate cluster 1", RB.contains (r1, RB.one));
            Expect.that ("isolate cluster 1.001",
              RB.overlaps (r2, RB.fromRational 128 (q (1001, 1000)))))
       | _ => ());

      Expect.eq Int.toString ("isolate x^4+1 count", 0, fn () => List.length rootsNone);

      Expect.eq Int.toString ("isolate Mignotte x^5-(50x-1)^2 count", 3,
        fn () => List.length rootsMignotte);
      checkStrictlyOrderedDisjoint ("isolate Mignotte", rootsMignotte);
      (case rootsMignotte of
         r0 :: _ =>
           (case BC.refinePolyRootReal {prec = 96, tolBits = 80, maxIters = 128}
                   (mignottePoly, r0) of
              BC.UniqueRoot rp =>
                let
                  val m50 = RB.sub 160 (RB.mul 160 (RB.fromInt 50, rp), RB.one)
                  val res = RB.sub 160 (RB.powInt 160 (rp, z 5), RB.sqr 160 m50)
                in
                  Expect.that ("Mignotte refined residual contains zero", RB.containsZero res)
                end
            | _ => Expect.fail "refinePolyRootReal Mignotte at lower prec=96 expected UniqueRoot")
       | [] => ())
    end

  val tests =
    Test.describe "realinf/linalg_calc"
      [Test.it "linalg/real" testRealMatrices,
       Test.it "linalg/complex" testComplexMatrices,
       Test.it "linalg/lll-and-pslq" testLllAndPslq,
       Test.it "calc/quadrature-and-sum" testCalcQuadAndSum,
       Test.it "calc/roots-and-isolation" testCalcRoots]
end

structure LinAlgCalcTestMain = Main (struct val name = "realinf/linalg_calc" val tests = LinAlgCalcTest.tests end)
val () = LinAlgCalcTestMain.main ()
