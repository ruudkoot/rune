(* libraries: rational math/algebra test/unit *)
(* Unit tests for BallLinAlg (real & complex dense matrices, LU/Rump-verified
   solve/inv/det on Hilbert matrices, Berkowitz charPoly + Cayley-Hamilton,
   Householder QR, Cholesky, Jacobi, matEigen, norms, expMat, MathError bounds)
   and BallCalc (quadrature, Euler-Maclaurin, interval Newton/Krawczyk, Sturm). *)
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

  fun expectMathError (label : string, f : unit -> 'a) : unit =
    Expect.raises (label, fn MathError.Error _ => true | _ => false, f)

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

      (* MathError checks *)
      expectMathError ("empty-realMat", fn () => BL.realMat []);
      expectMathError ("ragged-realMat", fn () => BL.realMat [[RB.one], [RB.one, RB.zero]]);
      expectMathError ("oob-realSub", fn () => BL.realSub (m2, 2, 0));
      expectMathError ("mismatch-add", fn () => BL.realAdd 64 (m2, mRect));
      expectMathError ("mismatch-mul", fn () => BL.realMul 64 (mRect, m2));
      expectMathError ("nonsquare-trace", fn () => BL.realTrace 64 mRect);
      expectMathError ("nonsquare-det", fn () => BL.realDet 64 mRect);
      expectMathError ("over-maxMatrixDim", fn () => BL.realIdentity (BL.maxMatrixDim + 1))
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

      expectMathError ("c-empty", fn () => BL.complexMat [])
    end

  (* ---- 3. Relocated decompositions, eigensystems, and Lp norms ---- *)
  fun testDecompsAndNorms () =
    let
      val h4 = hilbertReal (256, 4)
      val nonSpd = BL.realMat [[RB.fromInt 1, RB.fromInt 2], [RB.fromInt 2, RB.fromInt 1]]
      val nonSym = BL.realMat [[RB.one, RB.fromInt 2], [RB.zero, RB.one]]
      val mRect = BL.realMat [[RB.one, RB.zero, RB.zero], [RB.zero, RB.one, RB.zero]]

      val sym3 = BL.realMat [[RB.fromInt 2, RB.negOne, RB.zero],
                             [RB.negOne, RB.fromInt 2, RB.negOne],
                             [RB.zero, RB.negOne, RB.fromInt 2]]
      val sq2 = RC.sqrt2 256
      val wantEigs3 = [RB.sub 256 (RB.fromInt 2, sq2), RB.fromInt 2, RB.add 256 (RB.fromInt 2, sq2)]
      val {values = jacVals, vectors = jacVecs} = BL.jacobi 256 sym3
      val jacVTV = BL.realMul 256 (BL.realTranspose jacVecs, jacVecs)
      val jacDiag = BL.realFromRows (Vector.tabulate (3, fn i =>
        Vector.tabulate (3, fn j => if i = j then Vector.sub (jacVals, i) else RB.zero)))

      val c4 = CB.fromInt 4
      val c1pI = CB.rect (RB.one, RB.one)
      val c1mI = CB.rect (RB.one, RB.negOne)
      val hpd = BL.complexMat [[c4, c1pI], [c1mI, CB.fromInt 3]]
      val {q = mq, r = mr} = BL.matQr 256 hpd
      val rhs2 = BL.complexMat [[CB.one], [CB.i]]
      val hh = BL.matHouseholder 256 (mq, rhs2)
      val hhWant = BL.complexMul 256 (BL.complexConjTranspose mq, rhs2)

      val rot2 = BL.complexMat [[CB.fromInt 2, CB.i], [CB.neg CB.i, CB.fromInt 2]]
      val {values = eigVals, vectors = eigVecs} = BL.matEigen 256 rot2
      val eigDiag = BL.complexFromRows (Vector.tabulate (2, fn i =>
        Vector.tabulate (2, fn j => if i = j then List.nth (eigVals, i) else CB.zero)))

      val xs = Vector.fromList [CB.rect (RB.fromInt 3, RB.fromInt 4),
                                CB.rect (RB.one, RB.negOne)]
      val ys = Vector.fromList [CB.rect (RB.one, RB.one),
                                CB.rect (RB.fromInt 3, RB.fromInt ~4)]
    in
      (* cholesky: upper-triangular R with R^T * R = g *)
      (case BL.cholesky 256 h4 of
         SOME rMat =>
           (expectRealMatOverlaps ("cholesky-RT*R=H4", BL.realMul 256 (BL.realTranspose rMat, rMat), h4);
            Expect.that ("cholesky-upper-tri",
              RB.containsZero (BL.realSub (rMat, 2, 0)) andalso
              RB.containsZero (BL.realSub (rMat, 3, 1))))
       | NONE => Expect.fail "cholesky H4 expected SOME");
      Expect.that ("cholesky-non-spd-NONE", not (Option.isSome (BL.cholesky 64 nonSpd)));
      expectMathError ("cholesky-nonsquare", fn () => ignore (BL.cholesky 64 mRect));

      (* jacobi *)
      Expect.eq Int.toString ("jacobi-len", 3, fn () => Vector.length jacVals);
      ListPair.appEq (fn (got, want) => Expect.that ("jacobi-eig", RB.overlaps (got, want)))
        (Vector.foldr op:: [] jacVals, wantEigs3);
      expectRealMatOverlaps ("jacobi-VTV=I", jacVTV, BL.realIdentity 3);
      expectRealMatOverlaps ("jacobi-GV=VD",
        BL.realMul 256 (sym3, jacVecs), BL.realMul 256 (jacVecs, jacDiag));
      expectMathError ("jacobi-nonsym", fn () => ignore (BL.jacobi 64 nonSym));
      expectMathError ("jacobi-nonsquare", fn () => ignore (BL.jacobi 64 mRect));

      (* matQr & matHouseholder *)
      expectComplexMatOverlaps ("matQr-QR=A", BL.complexMul 256 (mq, mr), hpd);
      expectComplexMatOverlaps ("matQr-QHQ=I",
        BL.complexMul 256 (BL.complexConjTranspose mq, mq), BL.complexIdentity 2);
      Expect.that ("matQr-R-upper", CB.containsZero (BL.complexSub (mr, 1, 0)));
      expectComplexMatOverlaps ("matHouseholder", hh, hhWant);
      expectMathError ("matHouseholder-mismatch",
        fn () => ignore (BL.matHouseholder 64 (mq, BL.complexIdentity 3)));

      (* matEigen *)
      Expect.eq Int.toString ("matEigen-len", 2, fn () => List.length eigVals);
      expectComplexMatOverlaps ("matEigen-AV=VD",
        BL.complexMul 256 (rot2, eigVecs), BL.complexMul 256 (eigVecs, eigDiag));
      Expect.that ("matEigen-col0-nonzero",
        RB.isPositive (BL.normL2 64 (Vector.tabulate (2, fn r => BL.complexSub (eigVecs, r, 0)))));
      Expect.that ("matEigen-col1-nonzero",
        RB.isPositive (BL.normL2 64 (Vector.tabulate (2, fn r => BL.complexSub (eigVecs, r, 1)))));
      expectMathError ("matEigen-nonsquare",
        fn () => ignore (BL.matEigen 64 (BL.complexZero (2, 3))));

      (* normL2 & normLp *)
      Expect.that ("normL2-empty=0", RB.isZero (BL.normL2 64 (Vector.fromList [])));
      Expect.that ("normL2=27", RB.containsInt (BL.normL2 128 xs, z 27));
      Expect.that ("normLp-inf=5", RB.containsInt (BL.normLp 128 (ys, NONE), z 5));
      Expect.that ("normLp-1=sqrt2+5",
        RB.overlaps (BL.normLp 128 (ys, SOME RB.one), RB.add 128 (RC.sqrt2 128, RB.fromInt 5)));
      Expect.that ("normLp-2=sqrt27",
        RB.overlaps (BL.normLp 128 (xs, SOME (RB.fromInt 2)), RB.sqrt 128 (RB.fromInt 27)));
      Expect.that ("normLp-4=(4+625)^(1/4)",
        RB.overlaps (BL.normLp 128 (ys, SOME (RB.fromInt 4)),
          RB.rootN 128 (4, RB.fromInt 629)));
      expectMathError ("normLp-nonpos-p",
        fn () => ignore (BL.normLp 64 (xs, SOME RB.zero)))
    end

  fun testCalcQuadAndSum () =
    let
      val p = 160
      val qOpts = {relTolBits = 100, absTolBits = 100, maxEvals = 16384, maxDepth = 16}
      val defQ = BC.defaultQuadOpts
      val _ = Expect.that ("defaultQuadOpts relTolBits > 0", #relTolBits defQ > 0)

      (* 1. integrateReal: 1/(1+z^2) on [0, 1] -> pi/4 *)
      fun fAtan p' z' = CB.inv p' (CB.add p' (CB.one, CB.sqr p' z'))
      val resAtan = BC.integrateReal p qOpts (fAtan, RB.zero, RB.one)
      val refPi4 = RB.mul p (RC.pi p, RB.fromRational p (q (1, 4)))

      (* 2. integrateReal: exp(-z^2) on [0, 1] -> sqrt(pi)/2 * erf(1) *)
      fun fGauss p' z' = CE.exp p' (CB.neg (CB.sqr p' z'))
      val resGauss = BC.integrateReal p qOpts (fGauss, RB.zero, RB.one)
      val refGauss = RB.mul p (RB.mul p (RC.sqrtPi p, RB.fromRational p (q (1, 2))),
                             SB.erfReal p RB.one)

      (* 3. integrateReal: Runge 1/(1 + 25 z^2) on [-1, 1] -> (2/5) * atan(5) *)
      val c25 = CB.fromInt 25
      fun fRunge p' z' = CB.inv p' (CB.add p' (CB.one, CB.mul p' (c25, CB.sqr p' z')))
      val resRunge = BC.integrateReal p qOpts (fRunge, RB.negOne, RB.one)
      val refRunge = RB.mul p (RB.fromRational p (q (2, 5)), RE.atan p (RB.fromInt 5))

      (* 4. integrateReal: oscillatory cos(20 z) on [0, 1] -> sin(20)/20 *)
      val c20 = CB.fromInt 20
      fun fOsc p' z' = CE.cos p' (CB.mul p' (c20, z'))
      val resOsc = BC.integrateReal p qOpts (fOsc, RB.zero, RB.one)
      val refOsc = RB.divide p (RE.sin p (RB.fromInt 20), RB.fromInt 20)

      (* 5. integrateReal budget exhaustion remains sound *)
      val tightBudget = {relTolBits = 50, absTolBits = 50, maxEvals = 4, maxDepth = 0}
      val resExhaust = BC.integrateReal 64 tightBudget (fRunge, RB.negOne, RB.one)

      (* 6. integrateRealTanhSinh: endpoint singularities *)
      val tsOpts = {relTolBits = 75, absTolBits = 75, maxEvals = 16384, maxDepth = 12}
      fun fInvSqrt p' x' = RB.rsqrt p' x'
      val resInvSqrt = BC.integrateRealTanhSinh 128 tsOpts (fInvSqrt, RB.zero, RB.one)

      fun fLn p' x' = RE.ln p' x'
      val resLn = BC.integrateRealTanhSinh 128 tsOpts (fLn, RB.zero, RB.one)

      fun fArcsin p' x' = RB.rsqrt p' (RB.sub p' (RB.one, RB.sqr p' x'))
      val resArcsin = BC.integrateRealTanhSinh 128 tsOpts (fArcsin, RB.negOne, RB.one)

      (* 7. integrateComplex: Cauchy integral oint dz/z = 2*pi*i around square *)
      val p1m1 = CB.rect (RB.one, RB.negOne)
      val p1p1 = CB.rect (RB.one, RB.one)
      val m1p1 = CB.rect (RB.negOne, RB.one)
      val m1m1 = CB.rect (RB.negOne, RB.negOne)
      fun invZ p' z' = CB.inv p' z'
      val s1 = BC.integrateComplex p qOpts (invZ, p1m1, p1p1)
      val s2 = BC.integrateComplex p qOpts (invZ, p1p1, m1p1)
      val s3 = BC.integrateComplex p qOpts (invZ, m1p1, m1m1)
      val s4 = BC.integrateComplex p qOpts (invZ, m1m1, p1m1)
      val cauchy1 = CB.add p (CB.add p (s1, s2), CB.add p (s3, s4))
      val ref2PiI = CB.rect (RB.zero, RB.mul p (RB.fromInt 2, RC.pi p))

      (* Holistic contour integral of entire exp(z^2) = 0 *)
      fun expZ2 p' z' = CE.exp p' (CB.sqr p' z')
      val c0 = CB.zero
      val c1 = CB.one
      val c1i = CB.rect (RB.one, RB.one)
      val ci = CB.i
      val e1 = BC.integrateComplex p qOpts (expZ2, c0, c1)
      val e2 = BC.integrateComplex p qOpts (expZ2, c1, c1i)
      val e3 = BC.integrateComplex p qOpts (expZ2, c1i, ci)
      val e4 = BC.integrateComplex p qOpts (expZ2, ci, c0)
      val cauchyZero = CB.add p (CB.add p (e1, e2), CB.add p (e3, e4))

      (* 8. sumEulerMaclaurin: Basel sum 1/n^2 = pi^2/6, 1/n^3 = zeta(3), 1/(n^2+1), and exp(-n^2) *)
      val emPrec = 96
      fun baselTerm p' s =
        let val n = BS.realLength s in BS.realInv p' (n, BS.realMul p' (n, s, s)) end
      fun baselTail p' k =
        if k <= 1 then RB.posInf
        else RB.inv p' (RB.powInt p' (RB.fromInt k, z 13))
      val baselSum = BC.sumEulerMaclaurin emPrec {maxTerms = 128}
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
      val aperySum = BC.sumEulerMaclaurin emPrec {maxTerms = 128}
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
      val lorentzSum = BC.sumEulerMaclaurin emPrec {maxTerms = 128}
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
      val gaussSum = BC.sumEulerMaclaurin 192 {maxTerms = 128}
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
      val _ = Expect.that ("defaultRootOpts tolBits > 0", #tolBits defR > 0)
      val rOpts128 = {tolBits = 130, maxIters = 128}
      val rOpts512 = {tolBits = 450, maxIters = 256}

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
      (case BC.findRootReal 160 rOpts128 (dottieJet, bracket01) of
         BC.UniqueRoot r =>
           Expect.that ("dottie residual contains zero",
             RB.containsZero (RB.sub 160 (RE.cos 160 r, r)))
       | _ => Expect.fail "findRootReal dottie expected UniqueRoot");

      (case BC.findRootReal 160 rOpts128 (cbrt2Jet, bracket12) of
         BC.UniqueRoot r =>
           Expect.that ("cbrt2 matches 2^(1/3)",
             RB.overlaps (r, RB.rootN 160 (3, RB.fromInt 2)))
       | _ => Expect.fail "findRootReal cbrt2 expected UniqueRoot");

      (case BC.findRootReal 160 rOpts128 (noRootJet, bracketM11) of
         BC.NoRoot => ()
       | _ => Expect.fail "findRootReal x^2+1 expected NoRoot");

      (case BC.findRootComplex 160 rOpts128 (cube1Jet, boxW3) of
         BC.UniqueRoot zr =>
           Expect.that ("cube1 matches omega", CB.overlaps (zr, refW3))
       | _ => Expect.fail "findRootComplex cube1 expected UniqueRoot");

      (case BC.findRootComplex 160 rOpts128 (expRootJet, boxExp) of
         BC.UniqueRoot zr =>
           Expect.that ("exp root residual contains zero",
             CB.containsZero (CB.sub 160 (CE.exp 160 zr, CB.add 160 (zr, CB.fromInt 2))))
       | _ => Expect.fail "findRootComplex exp expected UniqueRoot");

      (case BC.findRootComplex 160 rOpts128 (noCRootJet, boxNo) of
         BC.NoRoot => ()
       | _ => Expect.fail "findRootComplex NoRoot expected NoRoot");

      (case BC.refinePolyRootReal 512 rOpts512 (plasticPoly, plasticBracket) of
         BC.UniqueRoot rp =>
           let
             val res = RB.sub 512 (RB.sub 512 (RB.powInt 512 (rp, z 3), rp), RB.one)
           in
             Expect.that ("plastic residual 512 contains zero", RB.containsZero res);
             Expect.that ("plastic 512 acc >= 420", RB.relAccuracyBits rp >= 420)
           end
       | _ => Expect.fail "refinePolyRootReal plastic expected UniqueRoot");

      (case BC.refinePolyRootReal 512 rOpts512 (quinticPoly, plasticBracket) of
         BC.UniqueRoot rq =>
           let
             val res = RB.sub 512 (RB.sub 512 (RB.powInt 512 (rq, z 5), rq), RB.one)
           in
             Expect.that ("quintic residual 512 contains zero", RB.containsZero res);
             Expect.that ("quintic 512 acc >= 420", RB.relAccuracyBits rq >= 420)
           end
       | _ => Expect.fail "refinePolyRootReal quintic expected UniqueRoot");

      (case BC.refinePolyRootComplex 512 rOpts512 (cyclotomic4, boxCyc) of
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
           (case BC.refinePolyRootReal 96 {tolBits = 80, maxIters = 128}
                   (mignottePoly, r0) of
              BC.UniqueRoot rp =>
                let
                  val m50 = RB.sub 160 (RB.mul 160 (RB.fromInt 50, rp), RB.one)
                  val res = RB.sub 160 (RB.powInt 160 (rp, z 5), RB.sqr 160 m50)
                in
                  Expect.that ("Mignotte refined residual contains zero", RB.containsZero res)
                end
            | _ => Expect.fail "refinePolyRootReal Mignotte at lower prec=96 expected UniqueRoot")
       | [] => ());

      (* 571a1 cubic resolvent: 1 real root ~142.13737... and near-double complex conjugate roots *)
      let
        val cubic571a1 = [R.fromInt ~678064, R.fromInt ~14864, R.fromInt ~4, R.one]
        val rs571a1 = BC.isolateRealPolyRoots 128 cubic571a1
        val ref571a1 = RB.fromInterval 128 (BF.fromRealExact 142.137373, BF.fromRealExact 142.137374)
        val wideBracket = RB.fromInterval 128 (BF.fromInt ~1048576, BF.fromInt 1048576)
        val s571a1 = BS.realFromList (List.map (RB.fromRational 128) cubic571a1)
      in
        Expect.eq Int.toString ("isolate 571a1 cubic count", 1, fn () => List.length rs571a1);
        (case rs571a1 of
           [r] =>
             let
               val res = BS.realEval 128 (s571a1, r)
             in
               Expect.that ("isolate 571a1 rad < 1e-20",
                 M.compare (RB.rad r, M.from2Exp (z ~67)) = LESS);
               Expect.that ("isolate 571a1 encloses 142.13737...", RB.overlaps (r, ref571a1));
               Expect.that ("isolate 571a1 residual contains zero", RB.containsZero res)
             end
         | _ => ());
        (case BC.findRootReal 128 {tolBits = 128, maxIters = 128}
                (fn wp => fn x => BS.realEvalDeriv wp (s571a1, x), wideBracket) of
           BC.UniqueRoot r =>
             (Expect.that ("findRootReal 571a1 wide rad < 1e-20",
                M.compare (RB.rad r, M.from2Exp (z ~67)) = LESS);
              Expect.that ("findRootReal 571a1 wide encloses 142.13737...",
                RB.overlaps (r, ref571a1)))
         | _ => Expect.fail "findRootReal 571a1 on wide bracket expected UniqueRoot")
      end
    end

  (* ---- 6. Audit regressions: BallLinAlg, BallQuadInternal, BallCalc ---- *)
  fun testAuditRegressionsLinAlgCalc () =
    let
      (* 1. BallLinAlg.matEigen on diag(1, 2): must return linearly independent eigenvectors *)
      val diag12 = BL.complexMat [[CB.one, CB.zero], [CB.zero, CB.fromInt 2]]
      val {values = vals12, vectors = vecs12} = BL.matEigen 128 diag12
      val dMat12 = BL.complexFromRows (Vector.tabulate (2, fn i =>
        Vector.tabulate (2, fn j => if i = j then List.nth (vals12, i) else CB.zero)))
      val detVecs12 = BL.complexDet 128 vecs12

      (* 2. BallLinAlg.matEigen on non-normal [[1, 1000], [0, 2]] (Rump verification) *)
      val nonNorm2 = BL.complexMat [[CB.one, CB.fromInt 1000], [CB.zero, CB.fromInt 2]]
      val {values = valsNN, vectors = vecsNN} = BL.matEigen 128 nonNorm2
      val dMatNN = BL.complexFromRows (Vector.tabulate (2, fn i =>
        Vector.tabulate (2, fn j => if i = j then List.nth (valsNN, i) else CB.zero)))
      val detVecsNN = BL.complexDet 128 vecsNN

      (* 3. BallLinAlg.matEigen + complexEigenvalues on 3x3 non-normal complex matrix (Schur applyLeft bug) *)
      val cMat3 = BL.complexMat
        [[CB.one, CB.rect (RB.fromInt 2, RB.one), CB.fromInt 3],
         [CB.rect (RB.one, RB.negOne), CB.fromInt 4, CB.rect (RB.zero, RB.fromInt 2)],
         [CB.fromInt 2, CB.one, CB.rect (RB.fromInt 5, RB.one)]]
      val {values = vals3, vectors = vecs3} = BL.matEigen 128 cMat3
      val dMat3 = BL.complexFromRows (Vector.tabulate (3, fn i =>
        Vector.tabulate (3, fn j => if i = j then List.nth (vals3, i) else CB.zero)))
      val detVecs3 = BL.complexDet 128 vecs3
      val eigSum3 = List.foldl (fn (v, acc) => CB.add 128 (acc, v)) CB.zero vals3
      val eigProd3 = List.foldl (fn (v, acc) => CB.mul 128 (acc, v)) CB.one vals3
      val trCMat3 = BL.complexTrace 128 cMat3
      val detCMat3 = BL.complexDet 128 cMat3

      (* 4. BallLinAlg.jacobi on near-repeated [[1, 2^-400], [2^-400, 1]]: certified containment *)
      val tinyOff = RB.fromBigFloat (BF.from2Exp (z ~400))
      val nearRep = BL.realMat [[RB.one, tinyOff], [tinyOff, RB.one]]
      val {values = jacNRVals, vectors = jacNRVecs} = BL.jacobi 64 nearRep
      val invSqrt2 = RB.rsqrt 128 (RB.fromInt 2)
      val col0ContainsTrue =
        (RB.overlaps (BL.realSub (jacNRVecs, 0, 0), invSqrt2) andalso
         RB.overlaps (BL.realSub (jacNRVecs, 1, 0), RB.neg invSqrt2)) orelse
        (RB.overlaps (BL.realSub (jacNRVecs, 0, 0), RB.neg invSqrt2) andalso
         RB.overlaps (BL.realSub (jacNRVecs, 1, 0), invSqrt2))
      val col1ContainsTrue =
        (RB.overlaps (BL.realSub (jacNRVecs, 0, 1), invSqrt2) andalso
         RB.overlaps (BL.realSub (jacNRVecs, 1, 1), invSqrt2)) orelse
        (RB.overlaps (BL.realSub (jacNRVecs, 0, 1), RB.neg invSqrt2) andalso
         RB.overlaps (BL.realSub (jacNRVecs, 1, 1), RB.neg invSqrt2))

      (* Exact repeated diagonal I_2 stays tight *)
      val {vectors = jacIdVecs, ...} = BL.jacobi 128 (BL.realIdentity 2)

      (* 5. BallLinAlg.complexQr with zero x0 pivot (LAPACK zlarfg reflector) *)
      val mZeroX0 = BL.complexMat
        [[CB.zero, CB.one, CB.i],
         [CB.fromInt 3, CB.fromInt 2, CB.one],
         [CB.fromInt 4, CB.zero, CB.fromInt 2]]
      val {q = qZ0, r = rZ0} = BL.complexQr 128 mZeroX0
      val qhqZ0 = BL.complexMul 128 (BL.complexConjTranspose qZ0, qZ0)

      (* 6. realDet / complexDet with indeterminate + zero column (no 0*inf = 0) *)
      val detBadR = BL.realDet 64 (BL.realMat
        [[RB.zero, RB.one, RB.fromInt 2],
         [RB.zero, RB.indeterminate, RB.fromInt 3],
         [RB.zero, RB.fromInt 4, RB.fromInt 5]])
      val detBadC = BL.complexDet 64 (BL.complexMat
        [[CB.zero, CB.one, CB.fromInt 2],
         [CB.zero, CB.indeterminate, CB.fromInt 3],
         [CB.zero, CB.fromInt 4, CB.fromInt 5]])

      (* 7. realInv / complexInv 1x1 non-finite returns NONE *)
      val invInfR = BL.realInv 64 (BL.realMat [[RB.posInf]])
      val invIndC = BL.complexInv 64 (BL.complexMat [[CB.indeterminate]])

      (* 8. realExpMat huge norm returns non-finite cleanly (DoS cap) *)
      val expHuge = BL.realExpMat 64 (BL.realMat [[RB.fromBigFloat (BF.from2Exp (z 10000))]])

      (* 9. normLp on zero-straddling ball with p = 3 stays finite *)
      val stradVec = Vector.fromList
        [CB.rect (RB.fromMidRad (BF.zero, M.from2Exp (z ~40)), RB.zero), CB.fromInt 2]
      val lpStrad = BL.normLp 128 (stradVec, SOME (RB.fromInt 3))

      (* 10. BallCalc.sumEulerMaclaurin: high start & low prec must NOT drop integral *)
      fun baselTerm p' s =
        let val n = BS.realLength s in BS.realInv p' (n, BS.realMul p' (n, s, s)) end
      fun baselTail p' k =
        if k <= 1 then RB.posInf
        else RB.inv p' (RB.powInt p' (RB.fromInt k, z 13))
      val highStartSum = BC.sumEulerMaclaurin 16 {maxTerms = 64}
        {term = baselTerm, tailBound = baselTail, start = 2048, order = 6}
      val refHighStart = RB.fromInterval 64
        (BF.fromRealExact 0.0004884004, BF.fromRealExact 0.0004884006)

      (* sumEulerMaclaurin with nCut <= 0: sum_{k=-2}^inf 1/(k+10)^2 = zeta(2) - sum_{m=1}^7 1/m^2 *)
      fun shift10Term p' s =
        let
          val n = BS.realLength s
          val sh = BS.realAdd p' (s, BS.realConst (RB.fromInt 10))
        in
          BS.realInv p' (n, BS.realMul p' (n, sh, sh))
        end
      fun shift10Tail p' k =
        let val m = k + 10
        in if m <= 1 then RB.posInf else RB.inv p' (RB.powInt p' (RB.fromInt m, z 13)) end
      val negStartSum = BC.sumEulerMaclaurin 48 {maxTerms = 1}
        {term = shift10Term, tailBound = shift10Tail, start = ~2, order = 6}
      val refNegStart =
        let
          val z2 = RB.divide 128 (RB.sqr 128 (RC.pi 128), RB.fromInt 6)
          val p7 = List.foldl (fn (m, acc) => R.+ (acc, q (1, m * m))) R.zero [1, 2, 3, 4, 5, 6, 7]
        in
          RB.sub 128 (z2, RB.fromRational 128 p7)
        end

      (* 11. BallCalc.integrateRealTanhSinh interior singularity returns indeterminate *)
      val tsOpts = {relTolBits = 48, absTolBits = 48, maxEvals = 4096, maxDepth = 8}
      fun fInteriorSing p' x' =
        if RB.gt (x', RB.fromRational p' (q (3, 4))) = RB.SurelyTrue then RB.indeterminate
        else RB.one
      val resSingTs = BC.integrateRealTanhSinh 64 tsOpts (fInteriorSing, RB.zero, RB.one)

      (* 12. BallCalc.isolateRealPolyRoots: closely spaced roots x*(x - 10^-20)*(x - 1) at prec = 32 *)
      val eps20 = R.make (z 1, IntInf.pow (z 10, 20))
      (* x * (x - eps20) * (x - 1) = eps20 * x - (1 + eps20) * x^2 + x^3 *)
      val closePoly = [R.zero, eps20, R.~ (R.+ (R.one, eps20)), R.one]
      val closeRoots = BC.isolateRealPolyRoots 32 closePoly
    in
      expectComplexMatOverlaps ("audit-matEigen-diag12-AV=VD",
        BL.complexMul 128 (diag12, vecs12), BL.complexMul 128 (vecs12, dMat12));
      Expect.that ("audit-matEigen-diag12-detV-nonzero",
        CB.isFinite detVecs12 andalso not (CB.containsZero detVecs12));

      expectComplexMatOverlaps ("audit-matEigen-nonNorm2-AV=VD",
        BL.complexMul 128 (nonNorm2, vecsNN), BL.complexMul 128 (vecsNN, dMatNN));
      Expect.that ("audit-matEigen-nonNorm2-detV-nonzero",
        CB.isFinite detVecsNN andalso not (CB.containsZero detVecsNN));
      Expect.that ("audit-matEigen-nonNorm2-eigs-1-and-2",
        List.exists (fn v => CB.contains (v, CB.one)) valsNN andalso
        List.exists (fn v => CB.contains (v, CB.fromInt 2)) valsNN);

      expectComplexMatOverlaps ("audit-matEigen-3x3-AV=VD",
        BL.complexMul 128 (cMat3, vecs3), BL.complexMul 128 (vecs3, dMat3));
      Expect.that ("audit-matEigen-3x3-detV-nonzero",
        CB.isFinite detVecs3 andalso not (CB.containsZero detVecs3));
      Expect.that ("audit-matEigen-3x3-trace", CB.overlaps (eigSum3, trCMat3));
      Expect.that ("audit-matEigen-3x3-det", CB.overlaps (eigProd3, detCMat3));

      Expect.eq Int.toString ("audit-jacobi-nearRep-len", 2, fn () => Vector.length jacNRVals);
      Expect.that ("audit-jacobi-nearRep-col0-sound", col0ContainsTrue);
      Expect.that ("audit-jacobi-nearRep-col1-sound", col1ContainsTrue);
      expectRealMatOverlaps ("audit-jacobi-id2-tight", jacIdVecs, BL.realIdentity 2);

      expectComplexMatOverlaps ("audit-cQr-zeroX0-QR=A", BL.complexMul 128 (qZ0, rZ0), mZeroX0);
      expectComplexMatOverlaps ("audit-cQr-zeroX0-QHQ=I", qhqZ0, BL.complexIdentity 3);
      Expect.that ("audit-cQr-zeroX0-R-upper",
        CB.containsZero (BL.complexSub (rZ0, 1, 0)) andalso
        CB.containsZero (BL.complexSub (rZ0, 2, 0)) andalso
        CB.containsZero (BL.complexSub (rZ0, 2, 1)));
      Expect.that ("audit-cQr-zeroX0-R00-tight",
        CB.relAccuracyBits (BL.complexSub (rZ0, 0, 0)) >= 80);

      Expect.that ("audit-realDet-indeterminate-zero-col", not (RB.isFinite detBadR));
      Expect.that ("audit-complexDet-indeterminate-zero-col", not (CB.isFinite detBadC));
      Expect.that ("audit-realInv-1x1-inf-NONE", not (Option.isSome invInfR));
      Expect.that ("audit-complexInv-1x1-ind-NONE", not (Option.isSome invIndC));
      Expect.that ("audit-realExpMat-huge-nonfinite", not (RB.isFinite (BL.realSub (expHuge, 0, 0))));
      Expect.that ("audit-normLp-p3-straddling-zero",
        RB.isFinite lpStrad andalso RB.isNonNegative lpStrad andalso RB.overlaps (lpStrad, RB.fromInt 2));

      Expect.that ("audit-em-highStart-finite", RB.isFinite highStartSum);
      Expect.that ("audit-em-highStart-overlaps", RB.overlaps (highStartSum, refHighStart));
      Expect.that ("audit-em-negStart-finite", RB.isFinite negStartSum);
      Expect.that ("audit-em-negStart-overlaps", RB.overlaps (negStartSum, refNegStart));
      Expect.that ("audit-tanhSinh-interior-sing-indet", not (RB.isFinite resSingTs));

      Expect.eq Int.toString ("audit-isolate-close-count", 3, fn () => List.length closeRoots);
      (case closeRoots of
         [r0, r1, r2] =>
           (Expect.that ("audit-isolate-close-0<1", RB.lt (r0, r1) = RB.SurelyTrue);
            Expect.that ("audit-isolate-close-1<2", RB.lt (r1, r2) = RB.SurelyTrue);
            Expect.that ("audit-isolate-close-r0", RB.contains (r0, RB.zero));
            Expect.that ("audit-isolate-close-r1", RB.overlaps (r1, RB.fromRational 128 eps20));
            Expect.that ("audit-isolate-close-r2", RB.contains (r2, RB.one)))
       | _ => ())
    end

  val tests =
    Test.describe "realinf/linalg_calc"
      [Test.it "linalg/real" testRealMatrices,
       Test.it "linalg/complex" testComplexMatrices,
       Test.it "linalg/decomps-and-norms" testDecompsAndNorms,
       Test.it "calc/quadrature-and-sum" testCalcQuadAndSum,
       Test.it "calc/roots-and-isolation" testCalcRoots,
       Test.it "audit/regressions" testAuditRegressionsLinAlgCalc]
end

structure LinAlgCalcTestMain = Main (struct val name = "realinf/linalg_calc" val tests = LinAlgCalcTest.tests end)
val () = LinAlgCalcTestMain.main ()
