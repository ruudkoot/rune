(* libraries: rational math/algebra test/unit *)
(* Unit tests for RealBall, ComplexBall, and RealConst (M2 & M3 of
   docs/plans/lib/realinf.md): midpoint-radius enclosures, three-valued tri
   comparisons, cancellation & Rump's polynomial via refine, sqrt/cbrt/rootN/
   powInt/hypot/fma, complex arithmetic, overflow-safe abs/divide, NIST DLMF
   branch-cut crossing detection on arg/sqrt, ball/complex string parsing,
   formatting, Arb cross-checks, and all 15 RealConst constants to >1,000
   decimal digits with monotonic precision caching. *)
structure BallsConstTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun zpow2 (e : int) : IntInf.int =
    IntInf.<< (z 1, Word.fromInt e)

  fun ratBall (prec : int, r : R.t) : RB.t = RB.fromRational prec r

  fun magToRat (r : M.t) : R.t =
    case M.toManExp r of
      NONE => R.zero
    | SOME {man, exp} =>
        let
          val shift = IntInf.- (exp, z 30)
          val m = IntInf.fromInt man
        in
          if IntInf.>= (shift, z 0) then
            R.fromIntInf (IntInf.<< (m, Word.fromInt (IntInf.toInt shift)))
          else
            R.make (m, zpow2 (IntInf.toInt (IntInf.~ shift)))
        end

  fun containsRat (b : RB.t, r : R.t) : bool =
    if not (RB.isFinite b) then RB.contains (b, RB.fromRational 64 r)
    else if M.isZero (RB.rad b) then
      (case BF.toRational (RB.mid b) of
         SOME qm => R.compare (qm, r) = EQUAL
       | NONE => false)
    else
      case BF.toRational (RB.mid b) of
        SOME qm => R.<= (R.abs (R.- (qm, r)), magToRat (RB.rad b))
      | NONE => false

  fun expectContainsRat (label : string, b : RB.t, r : R.t) : unit =
    Expect.that (label ^ " (got " ^ RB.toBallString (12, b) ^ ", expected " ^ R.toString r ^ ")",
      containsRat (b, r))

  fun expectCBContainsRat (label : string, c : CB.t, reR : R.t, imR : R.t) : unit =
    (expectContainsRat (label ^ ".re", CB.re c, reR);
     expectContainsRat (label ^ ".im", CB.im c, imR))

  fun expectOptNone (label : string, opt : 'a option) : unit =
    Expect.that (label, not (Option.isSome opt))

  (* ---- 1. RealBall: constructors, inspection, bounds, trim, addError ---- *)
  fun testRealBallBasics () =
    let
      val r1_3 = RB.fromRational 64 (q (1, 3))
      val bInt = RB.fromInterval 64 (BF.fromInt 1, BF.fromInt 3)
      val bMid = RB.fromMidRad (BF.fromInt 2, M.one)
      val lo = RB.lower 32 r1_3
      val hi = RB.upper 32 r1_3
      val hugeExp = zpow2 60
      val negHugeExp = IntInf.~ hugeExp
      val bHuge = RB.mul2Exp (RB.one, hugeExp)
      val bTiny = RB.mul2Exp (RB.one, negHugeExp)
      val bErr = RB.addError (RB.one, M.from2Exp (z ~20))
      val bErr2 = RB.addError2Exp (RB.one, z ~20)
      val bWide = RB.fromMidRad (BF.fromRational (200, BF.ToNearestEven, q (1, 3)), M.from2Exp (z ~10))
      val bTrimmed = RB.trim bWide
    in
      Expect.that ("zero-isZero", RB.isZero RB.zero);
      Expect.that ("zero-isExact", RB.isExact RB.zero);
      Expect.that ("zero-isFinite", RB.isFinite RB.zero);
      Expect.that ("zero-containsZero", RB.containsZero RB.zero);
      Expect.that ("zero-nonNeg", RB.isNonNegative RB.zero);
      Expect.that ("zero-nonPos", RB.isNonPositive RB.zero);
      Expect.that ("zero-not-pos", not (RB.isPositive RB.zero));
      Expect.that ("zero-not-neg", not (RB.isNegative RB.zero));
      Expect.that ("zero-not-nonzero", not (RB.isNonzero RB.zero));

      Expect.that ("one-exact", RB.isExact RB.one andalso RB.isPositive RB.one andalso RB.isNonzero RB.one);
      Expect.that ("negOne-neg", RB.isExact RB.negOne andalso RB.isNegative RB.negOne andalso RB.isNonzero RB.negOne);
      Expect.that ("posInf-not-finite", not (RB.isFinite RB.posInf) andalso RB.isPositive RB.posInf);
      Expect.that ("negInf-not-finite", not (RB.isFinite RB.negInf) andalso RB.isNegative RB.negInf);
      Expect.that ("indet-not-finite", not (RB.isFinite RB.indeterminate));
      Expect.that ("indet-not-exact", not (RB.isExact RB.indeterminate));
      Expect.that ("indet-contains-all",
        RB.contains (RB.indeterminate, RB.zero)
        andalso RB.contains (RB.indeterminate, RB.posInf)
        andalso RB.contains (RB.indeterminate, RB.negInf));
      Expect.that ("finite-not-contain-indet", not (RB.contains (RB.one, RB.indeterminate)));

      Expect.that ("fromInt-7", RB.isExact (RB.fromInt 7) andalso RB.containsInt (RB.fromInt 7, z 7));
      Expect.that ("fromIntInf", RB.containsInt (RB.fromIntInf (zpow2 100), zpow2 100));
      Expect.that ("fromBigFloat", RB.isExact (RB.fromBigFloat (BF.fromInt ~9)));
      Expect.that ("fromRealExact-0.5", RB.containsBigFloat (RB.fromRealExact 0.5, BF.fromManExp (z 1, z ~1)));
      Expect.that ("fromRealExact-nan", not (RB.isFinite (RB.fromRealExact (0.0 / 0.0))));
      Expect.that ("fromMidRad-nan", not (RB.isFinite (RB.fromMidRad (BF.nan, M.zero))));

      expectContainsRat ("fromRational-1/3", r1_3, q (1, 3));
      Expect.that ("lower-le-1/3", R.<= (Option.valOf (BF.toRational lo), q (1, 3)));
      Expect.that ("upper-ge-1/3", R.>= (Option.valOf (BF.toRational hi), q (1, 3)));
      Expect.that ("fromInterval-contains-r1_3", RB.contains (RB.fromInterval 64 (lo, hi), r1_3));
      Expect.that ("fromInterval-1-3", RB.contains (bInt, bMid) andalso RB.contains (bMid, bInt));
      Expect.that ("fromInterval-inverted", not (RB.isFinite (RB.fromInterval 64 (BF.fromInt 3, BF.fromInt 1))));

      Expect.that ("mid-one", BF.same (RB.mid RB.one, BF.one));
      Expect.that ("rad-one", M.isZero (RB.rad RB.one));
      Expect.that ("addError-contains", RB.contains (bErr, RB.one) andalso not (RB.isExact bErr));
      Expect.that ("addError2Exp-eq", M.compare (RB.rad bErr, RB.rad bErr2) = EQUAL);
      Expect.that ("mul2Exp-cancel", RB.eq (RB.mul2Exp (bHuge, negHugeExp), RB.one) = RB.SurelyTrue);
      Expect.that ("mul2Exp-tiny-pos", RB.isPositive bTiny);

      Expect.that ("trim-preserves", RB.contains (bTrimmed, bWide));
      Expect.that ("trim-shrinks-mid", BF.bitLength (RB.mid bTrimmed) < BF.bitLength (RB.mid bWide));

      Expect.that ("relAcc-1/3", RB.relAccuracyBits r1_3 >= 60);
      Expect.that ("relAcc-zero-ball", RB.relAccuracyBits (RB.fromMidRad (BF.zero, M.from2Exp (z ~20))) < 0);
      (case RB.absAccuracyBits bErr of
         SOME bits => Expect.that ("absAcc-20", bits >= 19 andalso bits <= 21)
       | NONE => Expect.fail "absAccuracyBits expected SOME for positive rad");
      expectOptNone ("absAcc-exact", RB.absAccuracyBits RB.one)
    end

  (* ---- 2. RealBall: three-valued tri comparisons, overlaps, integral rounding ---- *)
  fun testRealBallComparisons () =
    let
      val b1 = RB.fromMidRad (BF.fromInt 1, M.from2Exp (z ~1))   (* [0.5, 1.5] *)
      val b2 = RB.fromMidRad (BF.fromInt 2, M.from2Exp (z ~1))   (* [1.5, 2.5] touching at 1.5 *)
      val b3 = RB.fromMidRad (BF.fromInt 4, M.from2Exp (z ~1))   (* [3.5, 4.5] disjoint *)
      val b1Open = RB.fromMidRad (BF.fromInt 1, M.from2Exp (z ~2)) (* [0.75, 1.25] *)
      val bTouchZero = RB.fromMidRad (BF.fromInt 1, M.one)       (* [0, 2] *)
    in
      Expect.that ("overlaps-touch", RB.overlaps (b1, b2));
      Expect.that ("not-overlaps-disjoint", not (RB.overlaps (b1, b3)));
      Expect.that ("contains-sub", RB.contains (b1, b1Open) andalso not (RB.contains (b1Open, b1)));
      Expect.that ("nonNeg-touch-0", RB.isNonNegative bTouchZero andalso not (RB.isPositive bTouchZero));
      Expect.that ("containsZero-touch-0", RB.containsZero bTouchZero);

      (* Disjoint ordering *)
      Expect.that ("compare-disjoint", RB.compare (b1, b3) = SOME LESS);
      Expect.that ("compare-rev", RB.compare (b3, b1) = SOME GREATER);
      Expect.that ("compare-exact-eq", RB.compare (RB.one, RB.one) = SOME EQUAL);
      expectOptNone ("compare-overlap", RB.compare (b1, b2));
      expectOptNone ("compare-indet", RB.compare (RB.indeterminate, RB.one));

      (* tri comparisons *)
      Expect.that ("lt-disjoint", RB.lt (b1, b3) = RB.SurelyTrue andalso RB.provablyLt (b1, b3));
      Expect.that ("lt-touch-false", RB.lt (b1, b2) = RB.Unknown andalso not (RB.provablyLt (b1, b2)));
      Expect.that ("le-touch-true", RB.le (b1, b2) = RB.SurelyTrue andalso RB.provablyLe (b1, b2));
      Expect.that ("lt-rev-false", RB.lt (b3, b1) = RB.SurelyFalse);
      Expect.that ("gt-disjoint", RB.gt (b3, b1) = RB.SurelyTrue andalso RB.provablyGt (b3, b1));
      Expect.that ("ge-touch", RB.ge (b2, b1) = RB.SurelyTrue andalso RB.provablyGe (b2, b1));
      Expect.that ("eq-exact", RB.eq (RB.one, RB.one) = RB.SurelyTrue);
      Expect.that ("eq-disjoint", RB.eq (b1, b3) = RB.SurelyFalse andalso RB.provablyNe (b1, b3));
      Expect.that ("eq-inexact-same-mid", RB.eq (b1, b1) = RB.Unknown);
      Expect.that ("ne-touch", RB.ne (b1, b2) = RB.Unknown);
      Expect.that ("lt-indet", RB.lt (RB.indeterminate, RB.one) = RB.Unknown);

      (* floor / ceil / trunc / roundInt *)
      Expect.eq (fn x => case x of NONE => "NONE" | SOME n => IntInf.toString n)
        ("floor-1.25-1.75", SOME (z 1),
         fn () => RB.floor (RB.fromInterval 64 (BF.fromManExp (z 5, z ~2), BF.fromManExp (z 7, z ~2))));
      expectOptNone ("floor-straddle", RB.floor (RB.fromMidRad (BF.fromInt 2, M.from2Exp (z ~4))));
      Expect.eq (fn x => case x of NONE => "NONE" | SOME n => IntInf.toString n)
        ("ceil-1.25-1.75", SOME (z 2),
         fn () => RB.ceil (RB.fromInterval 64 (BF.fromManExp (z 5, z ~2), BF.fromManExp (z 7, z ~2))));
      Expect.eq (fn x => case x of NONE => "NONE" | SOME n => IntInf.toString n)
        ("trunc-around-0", SOME (z 0),
         fn () => RB.trunc (RB.fromMidRad (BF.zero, M.from2Exp (z ~2))));
      expectOptNone ("trunc-neg-straddle", RB.trunc (RB.fromMidRad (BF.negOne, M.from2Exp (z ~2))));
      Expect.eq (fn x => case x of NONE => "NONE" | SOME n => IntInf.toString n)
        ("roundInt-1.1-1.4", SOME (z 1),
         fn () => RB.roundInt (RB.fromMidRad (BF.fromManExp (z 5, z ~2), M.from2Exp (z ~3))));
      expectOptNone ("roundInt-1.5-straddle",
        RB.roundInt (RB.fromMidRad (BF.fromManExp (z 3, z ~1), M.from2Exp (z ~4))))
    end

  (* ---- 3. RealBall: arithmetic, roots, powers, hypot, fma, min/max/union/intersect ---- *)
  fun testRealBallArithmetic () =
    let
      val r1_3 = ratBall (64, q (1, 3))
      val r2_5 = ratBall (64, q (2, 5))
      val bZeroRad = RB.fromMidRad (BF.zero, M.fromInt 2)
      val sqZero = RB.sqr 64 bZeroRad
      val sqrHalf = RB.sqrt 64 (RB.fromMidRad (BF.zero, M.from2Exp (z ~20)))
      val bA = RB.fromInterval 64 (BF.fromInt 1, BF.fromInt 3)
      val bB = RB.fromInterval 64 (BF.fromInt 2, BF.fromInt 5)
      val bC = RB.fromInterval 64 (BF.fromInt 4, BF.fromInt 6)
    in
      expectContainsRat ("add", RB.add 64 (r1_3, r2_5), q (11, 15));
      expectContainsRat ("sub", RB.sub 64 (r1_3, r2_5), q (~1, 15));
      (* Low-precision 4-bit add/sub rounding error must widen radius cleanly *)
      let
        val a0 = RB.add 4 (RB.zero, RB.fromInt 17)
        val a1 = RB.add 4 (RB.fromInt 15, RB.fromInt 2)
        val s1 = RB.sub 4 (RB.fromInt 15, RB.fromInt ~2)
      in
        Expect.that ("add-4-zero-17-contains", RB.containsInt (a0, z 17));
        Expect.that ("add-4-zero-17-rad-pos", M.compare (RB.rad a0, M.zero) = GREATER);
        Expect.that ("add-4-15-2-contains", RB.containsInt (a1, z 17));
        Expect.that ("add-4-15-2-rad-pos", M.compare (RB.rad a1, M.zero) = GREATER);
        Expect.that ("sub-4-15-neg2-contains", RB.containsInt (s1, z 17));
        Expect.that ("sub-4-15-neg2-rad-pos", M.compare (RB.rad s1, M.zero) = GREATER)
      end;
      expectContainsRat ("mul", RB.mul 64 (r1_3, r2_5), q (2, 15));
      expectContainsRat ("div", RB.divide 64 (r1_3, r2_5), q (5, 6));
      expectContainsRat ("inv", RB.inv 64 r1_3, R.fromInt 3);
      expectContainsRat ("fma", RB.fma 64 (r1_3, r2_5, ratBall (64, q (1, 6))), q (3, 10));

      (* Division containing zero returns indeterminate *)
      Expect.that ("div-by-0-ball", not (RB.isFinite (RB.divide 64 (RB.one, bZeroRad))));
      Expect.that ("inv-0-ball", not (RB.isFinite (RB.inv 64 bZeroRad)));

      (* neg, abs, sqr *)
      Expect.that ("neg-contains", containsRat (RB.neg r1_3, q (~1, 3)));
      Expect.that ("abs-straddle",
        RB.isNonNegative (RB.abs bZeroRad)
        andalso RB.containsZero (RB.abs bZeroRad)
        andalso RB.containsInt (RB.abs bZeroRad, z 2));
      Expect.that ("sqr-nonNeg", RB.isNonNegative sqZero andalso RB.containsInt (sqZero, z 4));

      (* sqrt, rsqrt, cbrt, rootN *)
      expectContainsRat ("sqrt-4", RB.sqrt 64 (RB.fromInt 4), R.fromInt 2);
      expectContainsRat ("sqrt-9/4", RB.sqrt 64 (ratBall (64, q (9, 4))), q (3, 2));
      Expect.that ("sqrt-2-bounds",
        let
          val s2 = RB.sqrt 128 (RB.fromInt 2)
          val sq = RB.sqr 128 s2
        in
          RB.isPositive s2 andalso containsRat (sq, R.fromInt 2)
        end);
      Expect.that ("sqrt-neg", not (RB.isFinite (RB.sqrt 64 RB.negOne)));
      Expect.that ("sqrt-straddle-neg", not (RB.isFinite (RB.sqrt 64 (RB.fromInterval 64 (BF.fromInt ~2, BF.fromInt ~1)))));
      (* sqrt([0 +/- 2^-20]): if finite, must enclose [0, 2^-10] *)
      Expect.that ("sqrt-zero-ball",
        not (RB.isFinite sqrHalf)
        orelse (RB.containsZero sqrHalf andalso RB.containsBigFloat (sqrHalf, BF.from2Exp (z ~10))));

      expectContainsRat ("rsqrt-4", RB.rsqrt 64 (RB.fromInt 4), q (1, 2));
      Expect.that ("rsqrt-0", not (RB.isFinite (RB.rsqrt 64 RB.zero)));

      expectContainsRat ("cbrt-8", RB.cbrt 64 (RB.fromInt 8), R.fromInt 2);
      expectContainsRat ("cbrt-neg8", RB.cbrt 64 (RB.fromInt ~8), R.fromInt ~2);
      expectContainsRat ("cbrt-neg27", RB.cbrt 64 (RB.fromInt ~27), R.fromInt ~3);
      Expect.that ("cbrt-straddle-0",
        let
          val c = RB.cbrt 64 (RB.fromInterval 64 (BF.negOne, BF.one))
        in
          RB.containsInt (c, z ~1) andalso RB.containsZero c andalso RB.containsInt (c, z 1)
        end);

      expectContainsRat ("rootN-4-16", RB.rootN 64 (4, RB.fromInt 16), R.fromInt 2);
      expectContainsRat ("rootN-3-neg27", RB.rootN 64 (3, RB.fromInt ~27), R.fromInt ~3);
      expectContainsRat ("rootN-1", RB.rootN 64 (1, r1_3), q (1, 3));
      Expect.that ("rootN-4-neg16-indet", not (RB.isFinite (RB.rootN 64 (4, RB.fromInt ~16))));
      Expect.raises ("rootN-0-domain",
        fn MathError.Error {kind = MathError.Domain, ...} => true | _ => false,
        fn () => RB.rootN 64 (0, RB.one));

      (* powInt *)
      expectContainsRat ("powInt-0", RB.powInt 64 (RB.zero, z 0), R.one);
      expectContainsRat ("powInt-neg2", RB.powInt 64 (RB.fromInt 2, z ~2), q (1, 4));
      expectContainsRat ("powInt-neg2-3", RB.powInt 64 (RB.fromInt ~2, z 3), R.fromInt ~8);
      Expect.that ("powInt-zero-neg1", not (RB.isFinite (RB.powInt 64 (RB.zero, z ~1))));
      Expect.that ("powInt-huge-exp-1", RB.eq (RB.powInt 64 (RB.one, zpow2 80), RB.one) = RB.SurelyTrue);
      Expect.that ("powInt-even-encloses",
        let val p2 = RB.powInt 64 (bZeroRad, z 2)
        in RB.containsInt (p2, z 0) andalso RB.containsInt (p2, z 4) end);

      (* hypot overflow-safe at huge/tiny scales *)
      expectContainsRat ("hypot-3-4", RB.hypot 64 (RB.fromInt 3, RB.fromInt 4), R.fromInt 5);
      Expect.that ("hypot-huge",
        let
          val h = RB.hypot 64 (RB.mul2Exp (RB.fromInt 3, z 2000), RB.mul2Exp (RB.fromInt 4, z 2000))
        in
          RB.isFinite h andalso RB.containsBigFloat (h, BF.mul2Exp (BF.fromInt 5, z 2000))
        end);
      Expect.that ("hypot-tiny",
        let
          val h = RB.hypot 64 (RB.mul2Exp (RB.fromInt 3, z ~2000), RB.mul2Exp (RB.fromInt 4, z ~2000))
        in
          RB.isFinite h andalso RB.containsBigFloat (h, BF.mul2Exp (BF.fromInt 5, z ~2000))
        end);

      (* min, max, union, intersect *)
      Expect.that ("min-interval",
        let val m = RB.min 64 (bA, bB)
        in RB.containsInt (m, z 1) andalso RB.containsInt (m, z 3) andalso not (RB.containsInt (m, z 4)) end);
      Expect.that ("max-interval",
        let val m = RB.max 64 (bA, bB)
        in RB.containsInt (m, z 2) andalso RB.containsInt (m, z 5) andalso not (RB.containsInt (m, z 1)) end);
      Expect.that ("union",
        let val u = RB.union 64 (bA, bC)
        in RB.contains (u, bA) andalso RB.contains (u, bC) end);
      (case RB.intersect 64 (bA, bB) of
         SOME ix => Expect.that ("intersect-overlap", RB.containsInt (ix, z 2) andalso RB.containsInt (ix, z 3))
       | NONE => Expect.fail "intersect-overlap expected SOME");
      expectOptNone ("intersect-disjoint", RB.intersect 64 (bA, bC));

      Expect.equal (Real.==, Real.toString) ("toReal-one", 1.0, fn () => RB.toReal RB.one)
    end

  (* ---- 4. RealBall: Rump's polynomial, refine, fromString, formatting ---- *)
  fun testRealBallRefineAndText () =
    let
      (* Rump's polynomial at a = 77617, b = 33096:
         333.75 b^6 + a^2 (11 a^2 b^2 - b^6 - 121 b^4 - 2) + 5.5 b^8 + a / (2 b)
         Exact value = -54767 / 66192 *)
      fun rump (p : int) : RB.t =
        let
          val a = RB.fromInt 77617
          val b = RB.fromInt 33096
          val a2 = RB.powInt p (a, z 2)
          val b2 = RB.powInt p (b, z 2)
          val b4 = RB.powInt p (b, z 4)
          val b6 = RB.powInt p (b, z 6)
          val b8 = RB.powInt p (b, z 8)
          val c333_75 = RB.fromRational p (q (1335, 4))
          val c5_5 = RB.fromRational p (q (11, 2))
          val t1 = RB.mul p (c333_75, b6)
          val inner =
            RB.sub p (RB.sub p (RB.sub p (RB.mul p (RB.fromInt 11, RB.mul p (a2, b2)), b6),
                                RB.mul p (RB.fromInt 121, b4)),
                      RB.fromInt 2)
          val t2 = RB.mul p (a2, inner)
          val t3 = RB.mul p (c5_5, b8)
          val t4 = RB.divide p (a, RB.mul p (RB.fromInt 2, b))
        in
          RB.add p (RB.add p (t1, t2), RB.add p (t3, t4))
        end

      val rumpExact = q (~54767, 66192)
      val rump64 = rump 64
      val parsedForms =
        ["3.14159",
         "[3.14 +/- 0.01]",
         "(1.5 +/- 0.25)",
         "[1.5 \194\177 0.25]",
         "(1.5 \194\177 0.25)",
         "1.5 \194\177 0.25"]
      val bPiApprox = RB.fromMidRad (BF.fromRational (128, BF.ToNearestEven, q (355, 113)), M.from2Exp (z ~20))
    in
      (* At 64 bits, cancellation hides the sign cleanly without lying *)
      expectContainsRat ("rump-64-sound", rump64, rumpExact);
      Expect.that ("rump-64-uncertain", RB.containsZero rump64);

      (* refine doubles precision until 50 relative accuracy bits *)
      (case RB.refine {initPrec = 64, maxPrec = 1024} rump (fn r => RB.relAccuracyBits r >= 50) of
         SOME refined =>
           (Expect.that ("rump-refined-neg", RB.isNegative refined);
            expectContainsRat ("rump-refined-exact", refined, rumpExact))
       | NONE => Expect.fail "rump refine failed to converge by 1024 bits");

      (* refine returns NONE when predicate never succeeds *)
      expectOptNone ("refine-fails",
        RB.refine {initPrec = 16, maxPrec = 64} (fn p => RB.fromRational p (q (1, 3))) (fn _ => false));

      (* fromString parses decimal, [m +/- r], (m +/- r), and UTF-8 plus-minus *)
      List.app
        (fn s =>
          case RB.fromString 64 s of
            SOME b => Expect.that ("fromString-ok-" ^ s, RB.isFinite b)
          | NONE => Expect.fail ("fromString failed on " ^ s))
        parsedForms;
      (case RB.fromString 64 "[1.5 +/- 0.25]" of
         SOME b => (expectContainsRat ("fromStr-lo", b, q (5, 4));
                    expectContainsRat ("fromStr-hi", b, q (7, 4)))
       | NONE => Expect.fail "fromString [1.5 +/- 0.25] returned NONE");
      List.app
        (fn bad => expectOptNone ("fromString-bad-" ^ bad, RB.fromString 64 bad))
        ["", "abc", "1e999999999999", "[1 +/- -0.5]"];

      (* Formatting and pretty *)
      Expect.that ("toString-ball", String.isSubstring "+/-" (RB.toString {digits = 10, mode = RB.FmtBall} bPiApprox));
      Expect.that ("toString-mid", size (RB.toString {digits = 10, mode = RB.FmtMidpoint} bPiApprox) > 0);
      Expect.that ("toString-interval", String.isSubstring "," (RB.toString {digits = 10, mode = RB.FmtInterval} bPiApprox));
      Expect.that ("toBallString", String.isSubstring "+/-" (RB.toBallString (10, bPiApprox)));
      Expect.that ("toIntervalString", String.isSubstring "[" (RB.toIntervalString (10, bPiApprox)));
      let
        val buf = ref ""
        val () = Compiler.prettyPrint (fn s => buf := !buf ^ s, 80) (RB.pretty (10, bPiApprox))
      in
        Expect.that ("pretty-nonempty", size (!buf) > 0)
      end
    end

  (* ---- 5. ComplexBall: arithmetic, overflow-safe abs/divide, branch cuts ---- *)
  fun testComplexBall () =
    let
      val z1 = CB.rect (RB.fromInt 3, RB.fromInt 4)    (* 3 + 4i *)
      val z2 = CB.rect (RB.fromInt 1, RB.fromInt ~2)   (* 1 - 2i *)
      val zNeg3p4i = CB.rect (RB.fromInt ~3, RB.fromInt 4)
      val zNeg3m4i = CB.rect (RB.fromInt ~3, RB.fromInt ~4)
      (* Cut-crossing ball: [-4 +/- 0.1] + [0 +/- 0.1]i *)
      val tenth = M.fromReal 0.1
      val zCut = CB.rect (RB.fromMidRad (BF.fromInt ~4, tenth), RB.fromMidRad (BF.zero, tenth))
      (* Ball containing 0: [0 +/- 0.1] + [0 +/- 0.1]i *)
      val zOrig = CB.rect (RB.fromMidRad (BF.zero, tenth), RB.fromMidRad (BF.zero, tenth))
      (* Huge/tiny scaled balls for overflow safety *)
      val zHuge = CB.mul2Exp (z1, z 2000)
      val zTiny = CB.mul2Exp (z2, z ~2000)
      val zDivScaled = CB.divide 64 (zHuge, CB.mul2Exp (z2, z 2000))
      val zDivTiny = CB.divide 64 (CB.mul2Exp (z1, z ~2000), zTiny)
      (* High-precision Gauss 3-mul test (> 512 bits) *)
      val g1 = CB.fromRationalPair 600 (q (1, 3), q (2, 7))
      val g2 = CB.fromRationalPair 600 (q (5, 11), q (~3, 13))
      val gProd = CB.mul 600 (g1, g2)
      (* (1/3 + 2/7 i)(5/11 - 3/13 i) = (5/33 + 6/91) + (10/77 - 3/39)i = 653/3003 + 158/3003 i? Wait:
         re = 5/33 + 6/91 = (455 + 198)/3003 = 653/3003
         im = 10/77 - 1/13 = (130 - 77)/1001 = 53/1001 = 159/3003 *)
      val z1_i = CB.rect (RB.fromInt 1, RB.fromInt 1)
    in
      Expect.that ("zero", CB.isZero CB.zero andalso CB.isExact CB.zero andalso CB.isReal CB.zero);
      Expect.that ("one", CB.isExact CB.one andalso CB.isReal CB.one);
      Expect.that ("i", CB.isExact CB.i andalso not (CB.isReal CB.i));
      Expect.that ("indet", not (CB.isFinite CB.indeterminate));
      Expect.that ("fromInt-5", CB.isReal (CB.fromInt 5) andalso RB.containsInt (CB.re (CB.fromInt 5), z 5));
      Expect.that ("fromIntInf", RB.containsInt (CB.re (CB.fromIntInf (zpow2 90)), zpow2 90));
      Expect.that ("fromRealBall", CB.isReal (CB.fromRealBall RB.one));
      expectCBContainsRat ("fromRat", CB.fromRational 64 (q (1, 3)), q (1, 3), R.zero);
      expectCBContainsRat ("fromRatPair", CB.fromRationalPair 64 (q (1, 3), q (~2, 5)), q (1, 3), q (~2, 5));

      expectCBContainsRat ("conj", CB.conj z1, R.fromInt 3, R.fromInt ~4);
      expectCBContainsRat ("neg", CB.neg z1, R.fromInt ~3, R.fromInt ~4);
      expectCBContainsRat ("mulI", CB.mulI z1, R.fromInt ~4, R.fromInt 3);
      expectCBContainsRat ("divI", CB.divI z1, R.fromInt 4, R.fromInt ~3);

      (* Arithmetic *)
      expectCBContainsRat ("add", CB.add 64 (z1, z2), R.fromInt 4, R.fromInt 2);
      expectCBContainsRat ("sub", CB.sub 64 (z1, z2), R.fromInt 2, R.fromInt 6);
      (* (3+4i)*(1-2i) = 11 - 2i *)
      expectCBContainsRat ("mul", CB.mul 64 (z1, z2), R.fromInt 11, R.fromInt ~2);
      expectCBContainsRat ("mul-gauss-600", gProd, q (653, 3003), q (53, 1001));
      (* (3+4i)/(1-2i) = -1 + 2i (matches Arb acb_div probe) *)
      expectCBContainsRat ("div", CB.divide 64 (z1, z2), R.fromInt ~1, R.fromInt 2);
      expectCBContainsRat ("inv", CB.inv 64 z2, q (1, 5), q (2, 5));
      expectCBContainsRat ("sqr", CB.sqr 64 z1, R.fromInt ~7, R.fromInt 24);
      expectCBContainsRat ("scale", CB.scale 64 (ratBall (64, q (1, 2)), z1), q (3, 2), R.fromInt 2);
      expectCBContainsRat ("powInt-0", CB.powInt 64 (CB.zero, z 0), R.one, R.zero);
      expectCBContainsRat ("powInt-4", CB.powInt 64 (z1_i, z 4), R.fromInt ~4, R.zero);
      expectCBContainsRat ("powInt-neg2", CB.powInt 64 (z1_i, z ~2), R.zero, q (~1, 2));
      Expect.that ("div-by-0-indet", not (CB.isFinite (CB.divide 64 (CB.one, zOrig))));
      Expect.that ("inv-0-indet", not (CB.isFinite (CB.inv 64 zOrig)));

      (* Overflow-safe abs & divide *)
      expectContainsRat ("abs-3+4i", CB.abs 64 z1, R.fromInt 5);
      expectContainsRat ("absSq-3+4i", CB.absSq 64 z1, R.fromInt 25);
      Expect.that ("abs-huge-finite",
        let val a = CB.abs 64 zHuge
        in RB.isFinite a andalso RB.containsBigFloat (a, BF.mul2Exp (BF.fromInt 5, z 2000)) end);
      Expect.that ("abs-tiny-finite",
        let val a = CB.abs 64 zTiny
        in RB.isFinite a andalso RB.gt (a, RB.zero) = RB.SurelyTrue end);
      expectCBContainsRat ("div-huge-scaled", zDivScaled, R.fromInt ~1, R.fromInt 2);
      expectCBContainsRat ("div-tiny-scaled", zDivTiny, R.fromInt ~1, R.fromInt 2);

      (* Branch-cut & principal sqrt (cross-checked vs FLINT/Arb) *)
      expectCBContainsRat ("sqrt-3+4i", CB.sqrt 128 z1, R.fromInt 2, R.fromInt 1);
      expectCBContainsRat ("sqrt--3+4i", CB.sqrt 128 zNeg3p4i, R.fromInt 1, R.fromInt 2);
      expectCBContainsRat ("sqrt--3-4i", CB.sqrt 128 zNeg3m4i, R.fromInt 1, R.fromInt ~2);
      expectCBContainsRat ("sqrt--4", CB.sqrt 128 (CB.fromInt ~4), R.zero, R.fromInt 2);
      (* Cut-crossing sqrt([-4 +/- 0.1] + [0 +/- 0.1]i) must enclose both +2i and -2i *)
      let
        val sw = CB.sqrt 64 zCut
      in
        Expect.that ("sqrt-cut-finite", CB.isFinite sw);
        Expect.that ("sqrt-cut-re-nonNeg-or-contains0", RB.containsZero (CB.re sw));
        Expect.that ("sqrt-cut-encloses-+2i", RB.containsInt (CB.im sw, z 2));
        Expect.that ("sqrt-cut-encloses--2i", RB.containsInt (CB.im sw, z ~2))
      end;

      (* rsqrt *)
      expectCBContainsRat ("rsqrt-3+4i", CB.rsqrt 128 z1, q (2, 5), q (~1, 5));
      Expect.that ("rsqrt-0", not (CB.isFinite (CB.rsqrt 64 CB.zero)));

      (* arg: exact axes and cut-crossing widening *)
      Expect.that ("arg-1", RB.containsZero (CB.arg 64 CB.one));
      Expect.that ("arg-i",
        let val a = CB.arg 64 CB.i
        in RB.isPositive a andalso RB.provablyLt (a, RB.fromInt 2) andalso RB.provablyGt (a, RB.one) end);
      Expect.that ("arg--1",
        let val a = CB.arg 64 (CB.fromInt ~1)
        in RB.provablyGt (a, RB.fromInt 3) andalso RB.provablyLt (a, RB.fromInt 4) end);
      Expect.that ("arg--i",
        let val a = CB.arg 64 (CB.neg CB.i)
        in RB.isNegative a andalso RB.provablyGt (a, RB.fromInt ~2) andalso RB.provablyLt (a, RB.negOne) end);
      (* Cut-crossing arg([-4 +/- 0.1] + [0 +/- 0.1]i) must enclose [-pi, pi] (cf. Arb [+/- 3.15]) *)
      let
        val ac = CB.arg 64 zCut
      in
        Expect.that ("arg-cut-encloses-+pi", RB.contains (ac, RB.fromRational 64 (q (314159, 100000))));
        Expect.that ("arg-cut-encloses--pi", RB.contains (ac, RB.fromRational 64 (q (~314159, 100000))));
        Expect.that ("arg-cut-containsZero", RB.containsZero ac)
      end;

      (* Predicates, union, intersect, trim, addError, addError2Exp *)
      Expect.that ("contains-overlaps", CB.contains (zCut, CB.fromInt ~4) andalso CB.overlaps (zCut, CB.fromInt ~4));
      Expect.that ("containsZero", CB.containsZero zOrig andalso not (CB.containsZero z1));
      Expect.that ("eq-exact", CB.eq (z1, z1) = RB.SurelyTrue);
      Expect.that ("ne-disjoint", CB.ne (z1, z2) = RB.SurelyTrue andalso CB.provablyNe (z1, z2));
      Expect.that ("eq-inexact", CB.eq (zCut, zCut) = RB.Unknown);
      Expect.that ("relAcc", CB.relAccuracyBits (CB.fromRationalPair 64 (q (1, 3), q (1, 5))) >= 60);
      Expect.that ("trim", CB.contains (CB.trim gProd, gProd));
      Expect.that ("addError", CB.contains (CB.addError (z1, tenth), z1));
      Expect.that ("addError2Exp", CB.contains (CB.addError2Exp (z1, z ~10), z1));
      Expect.that ("union", CB.contains (CB.union 64 (z1, z2), z1) andalso CB.contains (CB.union 64 (z1, z2), z2));
      (case CB.intersect 64 (zCut, CB.rect (RB.fromMidRad (BF.fromInt ~4, tenth), RB.fromMidRad (BF.zero, tenth))) of
         SOME ix => Expect.that ("intersect-some", CB.contains (ix, CB.fromInt ~4))
       | NONE => Expect.fail "complex intersect expected SOME");
      expectOptNone ("intersect-none", CB.intersect 64 (z1, z2));

      (* fromString, formatting, pretty, refine *)
      List.app
        (fn s =>
          case CB.fromString 64 s of
            SOME c => Expect.that ("cb-fromString-" ^ s, CB.isFinite c)
          | NONE => Expect.fail ("CB.fromString failed on " ^ s))
        ["3.5", "2i", "-3*i", "3 + 4i", "3 - 4*i",
         "(1.5 +/- 0.25) + (2.5 +/- 0.25)i",
         "[1 +/- 0.1] + [2 +/- 0.1]i",
         "(1.5 \194\177 0.25) + (2.5 \194\177 0.25)i"];
      (case CB.fromString 64 "3 + 4i" of
         SOME c => expectCBContainsRat ("cb-fromStr-3+4i", c, R.fromInt 3, R.fromInt 4)
       | NONE => Expect.fail "CB.fromString 3 + 4i returned NONE");
      List.app
        (fn bad => expectOptNone ("cb-fromString-bad-" ^ bad, CB.fromString 64 bad))
        ["", "abc", "1 + 2j"];

      Expect.that ("cb-toString", size (CB.toString {digits = 8, mode = RB.FmtBall} zCut) > 0);
      Expect.that ("cb-toBallString", String.isSubstring "+/-" (CB.toBallString (8, zCut)));
      let
        val buf = ref ""
        val () = Compiler.prettyPrint (fn s => buf := !buf ^ s, 80) (CB.pretty (8, zCut))
      in
        Expect.that ("cb-pretty", size (!buf) > 0)
      end;

      (case CB.refine {initPrec = 16, maxPrec = 256}
              (fn p => CB.divide p (CB.fromInt 1, CB.fromRationalPair p (q (3, 1), q (4, 1))))
              (fn c => CB.relAccuracyBits c >= 64) of
         SOME c => expectCBContainsRat ("cb-refine", c, q (3, 25), q (~4, 25))
       | NONE => Expect.fail "CB.refine failed")
    end

  (* ---- 6. RealConst: all 15 constants at 64, 256, and 3500 bits (>1,000 digits) ---- *)
  fun testRealConstValues () =
    let
      val ref_pi = "3.141592653589793238462643383279502884197169399375105820974944592307816406286208998628034825342117067982148086513282306647093844609550582231725359408128481117450284102701938521105559644622948954930381964428810975665933446128475648233786783165271201909145648566923460348610454326648213393607260249141273724587006606315588174881520920962829254091715364367892590360011330530548820466521384146951941511609433057270365759591953092186117381932611793105118548074462379962749567351885752724891227938183011949129833673362440656643086021394946395224737190702179860943702770539217176293176752384674818467669405132000568127145263560827785771342757789609173637178721468440901224953430146549585371050792279689258923542019956112129021960864034418159813629774771309960518707211349999998372978049951059731732816096318595024459455346908302642522308253344685035261931188171010003137838752886587533208381420617177669147303598253490428755468731159562863882353787593751957781857780532171226806613001927876611195909216420198938095257201065485863278865936153381827968230301952035301853"
      val ref_tau = "6.283185307179586476925286766559005768394338798750211641949889184615632812572417997256069650684234135964296173026564613294187689219101164463450718816256962234900568205403877042211119289245897909860763928857621951331866892256951296467573566330542403818291297133846920697220908653296426787214520498282547449174013212631176349763041841925658508183430728735785180720022661061097640933042768293903883023218866114540731519183906184372234763865223586210237096148924759925499134703771505449782455876366023898259667346724881313286172042789892790449474381404359721887405541078434352586353504769349636935338810264001136254290527121655571542685515579218347274357442936881802449906860293099170742101584559378517847084039912224258043921728068836319627259549542619921037414422699999996745956099902119463465632192637190048918910693816605285044616506689370070523862376342020006275677505773175066416762841234355338294607196506980857510937462319125727764707575187503915563715561064342453613226003855753222391818432840397876190514402130971726557731872306763655936460603904070603706"
      val ref_halfPi = "1.570796326794896619231321691639751442098584699687552910487472296153908203143104499314017412671058533991074043256641153323546922304775291115862679704064240558725142051350969260552779822311474477465190982214405487832966723064237824116893391582635600954572824283461730174305227163324106696803630124570636862293503303157794087440760460481414627045857682183946295180005665265274410233260692073475970755804716528635182879795976546093058690966305896552559274037231189981374783675942876362445613969091505974564916836681220328321543010697473197612368595351089930471851385269608588146588376192337409233834702566000284063572631780413892885671378894804586818589360734220450612476715073274792685525396139844629461771009978056064510980432017209079906814887385654980259353605674999999186489024975529865866408048159297512229727673454151321261154126672342517630965594085505001568919376443293766604190710308588834573651799126745214377734365579781431941176893796875978890928890266085613403306500963938305597954608210099469047628600532742931639432968076690913984115150976017650926"
      val ref_e = "2.718281828459045235360287471352662497757247093699959574966967627724076630353547594571382178525166427427466391932003059921817413596629043572900334295260595630738132328627943490763233829880753195251019011573834187930702154089149934884167509244761460668082264800168477411853742345442437107539077744992069551702761838606261331384583000752044933826560297606737113200709328709127443747047230696977209310141692836819025515108657463772111252389784425056953696770785449969967946864454905987931636889230098793127736178215424999229576351482208269895193668033182528869398496465105820939239829488793320362509443117301238197068416140397019837679320683282376464804295311802328782509819455815301756717361332069811250996181881593041690351598888519345807273866738589422879228499892086805825749279610484198444363463244968487560233624827041978623209002160990235304369941849146314093431738143640546253152096183690888707016768396424378140592714563549061303107208510383750510115747704171898610687396965521267154688957035035402123407849819334321068170121005627880235193033224745015854"
      val ref_ln2 = "0.6931471805599453094172321214581765680755001343602552541206800094933936219696947156058633269964186875420014810205706857336855202357581305570326707516350759619307275708283714351903070386238916734711233501153644979552391204751726815749320651555247341395258829504530070953263666426541042391578149520437404303855008019441706416715186447128399681717845469570262716310645461502572074024816377733896385506952606683411372738737229289564935470257626520988596932019650585547647033067936544325476327449512504060694381471046899465062201677204245245296126879465461931651746813926725041038025462596568691441928716082938031727143677826548775664850856740776484514644399404614226031930967354025744460703080960850474866385231381816767514386674766478908814371419854942315199735488037516586127535291661000710535582498794147295092931138971559982056543928717000721808576102523688921324497138932037843935308877482597017155910708823683627589842589185353024363421436706118923678919237231467232172053401649256872747782344535347648114941864238677677440606956265737960086707625719918473402"
      val ref_ln10 = "2.302585092994045684017991454684364207601101488628772976033327900967572609677352480235997205089598298341967784042286248633409525465082806756666287369098781689482907208325554680843799894826233198528393505308965377732628846163366222287698219886746543667474404243274365155048934314939391479619404400222105101714174800368808401264708068556774321622835522011480466371565912137345074785694768346361679210180644507064800027750268491674655058685693567342067058113642922455440575892572420824131469568901675894025677631135691929203337658714166023010570308963457207544037084746994016826928280848118428931484852494864487192780967627127577539702766860595249671667418348570442250719796500471495105049221477656763693866297697952211071826454973477266242570942932258279850258550978526538320760672631716430950599508780752371033310119785754733154142180842754386359177811705430982748238504564801909561029929182431823752535770975053956518769751037497088869218020518933950723853920514463419726528728696511086257149219884997874887377134568620916705849807828059751193854445009978131147"
      val ref_eulerGamma = "0.5772156649015328606065120900824024310421593359399235988057672348848677267776646709369470632917467495146314472498070824809605040144865428362241739976449235362535003337429373377376739427925952582470949160087352039481656708532331517766115286211995015079847937450857057400299213547861466940296043254215190587755352673313992540129674205137541395491116851028079842348775872050384310939973613725530608893312676001724795378367592713515772261027349291394079843010341777177808815495706610750101619166334015227893586796549725203621287922655595366962817638879272680132431010476505963703947394957638906572967929601009015125195950922243501409349871228247949747195646976318506676129063811051824197444867836380861749455169892792301877391072945781554316005002182844096053772434203285478367015177394398700302370339518328690001558193988042707411542227819716523011073565833967348717650491941812300040654693142999297779569303100503086303418569803231083691640025892970890985486825777364288253954925873629596133298574739302373438847070370284412920166417850248733379080562754998434591"
      val ref_catalan = "0.9159655941772190150546035149323841107741493742816721342664981196217630197762547694793565129261151062485744226191961995790358988033258590594315947374811584069953320287733194605190387274781640878659090247064841521630002287276409423882599577415088163974702524820115607076448838078733704899008647751132259971343407485407553230768565335768095835260219382323950800720680355761048235733942319149829836189977069036404180862179411019175327431499782339761055122477953032487537187866582808236057022559419481809753509711315712615804242723636439850017382875977976530683700929808738874956108936597719409687268444416680462162433986483891628044828150627302274207388431172218272190472255870531908685735423498539498309919115967388464508615152499624237043745177737235177544070853846440132174839299994757244619975496197587064007474870701490937678873045869979860644874974643872062385137123927363049985035392239287879790633644032354784535851927777787270906083031994301332316712476158709792455479119092126201854803963934243495653759673949435473001438518070505125074886132856412934496"
      val ref_apery = "1.202056903159594285399738161511449990764986292340498881792271555341838205786313090186455873609335258146199157795260719418491995998673283213776396837207900161453941782949360066719191575522242494243961563909664103291159095780965514651279918405105715255988015437109781102039827532566787603522336984941661811057014715778639499737523785277937030956025701853182790003076547107563048843320869711573742380793445031607625317714535444411831178182249718526357091824489987962035083357561720226033937858703281312678079900541773486911525370656237057440966221712902627320732361492242913040528555372341033077577798064242024304882815210009146026538220696271552020822743350010152948011986901176259516763669981718355752348807037195557423472940835952088616662025728537558130792825864872821737055661968989526620187768106292008177923381358768284264124324314802821736745067206935076268953043459393750329663637757506247332399234828831077339052768020075798435679371150509005027366047114008533503436467224856531518117766181092227919102248839680026660656870519062759738773535744447877538"
      val ref_goldenRatio = "1.618033988749894848204586834365638117720309179805762862135448622705260462818902449707207204189391137484754088075386891752126633862223536931793180060766726354433389086595939582905638322661319928290267880675208766892501711696207032221043216269548626296313614438149758701220340805887954454749246185695364864449241044320771344947049565846788509874339442212544877066478091588460749988712400765217057517978834166256249407589069704000281210427621771117778053153171410117046665991466979873176135600670874807101317952368942752194843530567830022878569978297783478458782289110976250030269615617002504643382437764861028383126833037242926752631165339247316711121158818638513316203840052221657912866752946549068113171599343235973494985090409476213222981017261070596116456299098162905552085247903524060201727997471753427775927786256194320827505131218156285512224809394712341451702237358057727861600868838295230459264787801788992199027077690389532196819861514378031499741106926088674296226757560523172777520353613936210767389376455606060592165894667595519004005559089502295309"
      val ref_sqrt2 = "1.41421356237309504880168872420969807856967187537694807317667973799073247846210703885038753432764157273501384623091229702492483605585073721264412149709993583141322266592750559275579995050115278206057147010955997160597027453459686201472851741864088919860955232923048430871432145083976260362799525140798968725339654633180882964062061525835239505474575028775996172983557522033753185701135437460340849884716038689997069900481503054402779031645424782306849293691862158057846311159666871301301561856898723723528850926486124949771542183342042856860601468247207714358548741556570696776537202264854470158588016207584749226572260020855844665214583988939443709265918003113882464681570826301005948587040031864803421948972782906410450726368813137398552561173220402450912277002269411275736272804957381089675040183698683684507257993647290607629969413804756548237289971803268024744206292691248590521810044598421505911202494413417285314781058036033710773091828693147101711116839165817268894197587165821521282295184884720896946338628915628827659526351405422676532396946175112916"
      val ref_sqrtPi = "1.772453850905516027298167483341145182797549456122387128213807789852911284591032181374950656738544665416226823624282570666236152865724422602525093709602787068462037698653105122849925173028950826228932095379267962800174639015351479720516700190185234018585446974494912640313921775525906216405419332500906398407613733477475153433667989789365851836408795451165161738760059067393431791332809854846248184902054654852195613251561647467515042738761056107996127107210060372044483672365296613708094323498831668424213845709609120420427785778068694766570005218305685125413396636944654181510716693883321942929357062268865224420542149948049920756486398874838505930640218214029285811233064978945203621149078962287389403245978198513134871266512506293260044656382109675026812496930595420461560761952217391525070207792758099054332900662223067614469661248188743069978835205061464443854185307973574257179185635959749959952263849242203889103966406447293972841345043002140564233433039261756134176336320017037654163476320669276541812835762490326904508485320134192435989730871193799483"
      val ref_lnPi = "1.144729885849400174143427351353058711647294812915311571513623071472137769884826079783623270275489707702009812228697989159048205527923456587279081078810286825276393914266345902902484773358869937789203119630824756794011916028217227379888126563178049823697313310695003600064405487263880223270096433504959511815066237252468343391269896579751404777038577995399825842566022848501481362179159252505670763868602807634568897505123343607814399141442642959671289778113652645234504105900716081857082498118818318689767284592811025765687517242233833718927304328821734865104276153237516102839222134014369671758561644247371878050604669205628337731013362162745158987520151299654546573969152825239169585245379359460140037995651966603653800011265985850012976569906074466745547267104508495066855874339077425134159241265231777178491779958809576788051029644475090150891140327808076833733793894948807515289009187536376608670743583334510813923253557406768432743119804963399976180304622128636159585983640475800986179993826462927764627594848489641410748313259346205363507304605503076822"
      val ref_glaisher = "1.282427129100622636875342568869791727767688927325001192063740021740406308858826461129736491958202374394206461203990007489331577913627752804041590725738617275221433432714343978733506791525736685690787656114668644999778496275451817431239465276128213808180219264516851546143919901083573730703504903888123418813674978133050937708336822224941158748373480643999788300701255670012869941577054320539275854058173158815548176297038474325046777514737460003161602304661329634299155809587929336343887288701988953460725233184702489001091776941712153569193674967261270398013526526688689782188974017293758407501674721148952888159966687431645138903069626455987046954374025309960680084244741755406149018944413938619608912968217352879862988434220366989900606980888785849587494085307347117090132667567503310523405221054141767761563081919199971852370477613123153741353047258198147974517610275408349431438496523413945337306583232567395495760169225642773692635882169215987077585827469575162841550648585890834128227556209547002918593263079373376942077522290940187086951957378071130967"
      val ref_khinchin = "2.685452001065306445309714835481795693820382293994462953051152345557218859537152002801141174931847697995153465905288090082897677716410963051792533483259668381852315421332119499626039328522044819409618068664166428930847788062036073705350103367263357728904990427070272345170262523702354581068631850103237465580377502644252485286946823418994915730661898720799413723550005793573669893395087902124464207528974145914769301844905060179349938522547040420337798563983101570902223391000022077250965133246044443919169146085968234821283246228292710126906974182348477675457348986254203392662351862086778136650969658314699527183744805401219536666604964826989082754811525472117733031967594738371939357810605923040189071134962467370684122179468107406089182766956671171668374059047393688095345048999704717639045134323237715103219651503824698888324870935399469608264781812056634946712578436664579740977848366204977774868276569708716319293851289931419951861167379265462056350595138571376169712687229980532767327871051376395637190231452890030581369109047996727575713850435650506416"

      fun checkConst (name : string, f : int -> RB.t, refStr : string) : unit =
        let
          val refB = RB.addError2Exp (Option.valOf (RB.fromString 3600 refStr), z ~3515)
          val b64 = f 64
          val b256 = f 256
          val b3500 = f 3500
          val pref20 = String.substring (refStr, 0, 20)
          val midStr = RB.toString {digits = 25, mode = RB.FmtMidpoint} b256
        in
          Expect.that (name ^ "-64-finite", RB.isFinite b64);
          Expect.that (name ^ "-64-acc", RB.relAccuracyBits b64 >= 56);
          Expect.that (name ^ "-64-overlaps", RB.overlaps (b64, refB));
          Expect.that (name ^ "-256-finite", RB.isFinite b256);
          Expect.that (name ^ "-256-acc", RB.relAccuracyBits b256 >= 248);
          Expect.that (name ^ "-256-overlaps", RB.overlaps (b256, refB) andalso RB.overlaps (b64, b256));
          Expect.that (name ^ "-256-prefix20", String.isPrefix pref20 midStr);
          Expect.that (name ^ "-3500-finite", RB.isFinite b3500);
          Expect.that (name ^ "-3500-acc", RB.relAccuracyBits b3500 >= 3480);
          Expect.that (name ^ "-3500-overlaps", RB.overlaps (b3500, refB) andalso RB.overlaps (b256, b3500))
        end

      val consts =
        [("pi", RC.pi, ref_pi),
         ("tau", RC.tau, ref_tau),
         ("halfPi", RC.halfPi, ref_halfPi),
         ("e", RC.e, ref_e),
         ("ln2", RC.ln2, ref_ln2),
         ("ln10", RC.ln10, ref_ln10),
         ("eulerGamma", RC.eulerGamma, ref_eulerGamma),
         ("catalan", RC.catalan, ref_catalan),
         ("apery", RC.apery, ref_apery),
         ("goldenRatio", RC.goldenRatio, ref_goldenRatio),
         ("sqrt2", RC.sqrt2, ref_sqrt2),
         ("sqrtPi", RC.sqrtPi, ref_sqrtPi),
         ("lnPi", RC.lnPi, ref_lnPi),
         ("glaisher", RC.glaisher, ref_glaisher),
         ("khinchin", RC.khinchin, ref_khinchin)]

      val p512 = RC.pi 512
      val phi512 = RC.goldenRatio 512
      val sq2_512 = RC.sqrt2 512
      val sqPi_512 = RC.sqrtPi 512
    in
      List.app checkConst consts;
      (* Exact identities across constants *)
      Expect.that ("tau=2pi", RB.overlaps (RC.tau 512, RB.mul2Exp (p512, z 1)));
      Expect.that ("halfPi=pi/2", RB.overlaps (RC.halfPi 512, RB.mul2Exp (p512, z ~1)));
      Expect.that ("phi^2-phi-1=0",
        RB.containsZero (RB.sub 512 (RB.sub 512 (RB.sqr 512 phi512, phi512), RB.one)));
      Expect.that ("sqrt2^2=2", RB.containsInt (RB.sqr 512 sq2_512, z 2));
      Expect.that ("sqrtPi^2=pi", RB.overlaps (RB.sqr 512 sqPi_512, p512))
    end

  fun testRealConstCache () =
    let
      val () = RC.clearCache ()
      val () = Expect.eq Int.toString ("clearCache-pi-0", 0, fn () => RC.cachedPrec "pi")
      val () = Expect.eq Int.toString ("clearCache-e-0", 0, fn () => RC.cachedPrec "e")
      val () = Expect.eq Int.toString ("unknown-const-0", 0, fn () => RC.cachedPrec "unknown")
      val p128 = RC.pi 128
      val c1 = RC.cachedPrec "pi"
      val p512 = RC.pi 512
      val c2 = RC.cachedPrec "pi"
      val p64 = RC.pi 64
      val c3 = RC.cachedPrec "pi"
    in
      Expect.that ("cachedPrec-after-128", c1 >= 128);
      Expect.that ("cachedPrec-after-512", c2 >= 512 andalso c2 >= c1);
      Expect.that ("cachedPrec-monotonic-64", c3 = c2 andalso c3 >= 512);
      Expect.that ("pi-64-still-valid", RB.relAccuracyBits p64 >= 56 andalso RB.overlaps (p64, p512) andalso RB.overlaps (p128, p512));
      RC.clearCache ();
      Expect.eq Int.toString ("clearCache-resets-pi", 0, fn () => RC.cachedPrec "pi")
    end

  fun testAuditRegressions () =
    let
      val eps = BF.from2Exp (z ~200)
      val negEps = BF.neg eps
      val bEpsPlus1 = RB.fromMidRad (eps, M.one)
      val bUnit = RB.fromMidRad (BF.zero, M.one)
      val bOnePmOne = RB.fromMidRad (BF.one, M.one)
      val big = BF.from2Exp (z 200)
      val bBigPmBig = RB.fromMidRad (big, M.from2Exp (z 200))
      val xWide = RB.fromInterval 64 (BF.from2Exp (z ~30), BF.fromInt 1000)
      val r3 = RB.rootN 64 (3, xWide)
      val r5 = RB.rootN 64 (5, xWide)
      val r10 = RB.rootN 64 (10, xWide)
      val hugeRadBall = RB.fromMidRad (BF.fromRealExact 1.5, M.from2Exp (z 2000000))
      val cDen = CB.rect (RB.fromMidRad (BF.one, M.fromReal 0.1),
                          RB.fromMidRad (BF.from2Exp (z ~1000), M.from2Exp (z 10)))
      val cQuot = CB.divide 64 (CB.one, cDen)
    in
      (* Exact exponent-gap ball comparisons *)
      Expect.that ("le-eps-gap-unknown", RB.le (bEpsPlus1, RB.one) = RB.Unknown);
      Expect.that ("lt-eps-gap-unknown", RB.lt (RB.one, bEpsPlus1) = RB.Unknown);
      Expect.that ("contains-eps-gap-false", not (RB.contains (bUnit, bEpsPlus1)));
      Expect.that ("containsBF-negEps-false", not (RB.containsBigFloat (bOnePmOne, negEps)));
      Expect.that ("overlaps-negEps-false", not (RB.overlaps (bOnePmOne, RB.fromBigFloat negEps)));
      Expect.that ("compare-negEps-less", RB.compare (RB.fromBigFloat negEps, bOnePmOne) = SOME LESS);
      Expect.that ("containsBF-bigGap-false", not (RB.containsBigFloat (bBigPmBig, BF.negOne)));
      Expect.that ("overlaps-bigGap-false", not (RB.overlaps (bBigPmBig, RB.negOne)));
      Expect.that ("compare-bigGap-less", RB.compare (RB.negOne, bBigPmBig) = SOME LESS);
      Expect.that ("containsBF-bigGap-zero-true", RB.containsBigFloat (bBigPmBig, BF.zero));
      Expect.that ("le-zero-bigGap-surelyTrue", RB.le (RB.zero, bBigPmBig) = RB.SurelyTrue);
      Expect.that ("lt-bigGap-zero-surelyFalse", RB.lt (bBigPmBig, RB.zero) = RB.SurelyFalse);

      (* Wide positive ball rootN enclosure *)
      Expect.that ("rootN-wide-3",
        RB.isFinite r3 andalso RB.containsBigFloat (r3, BF.from2Exp (z ~10)) andalso RB.containsInt (r3, z 10));
      Expect.that ("rootN-wide-5",
        RB.isFinite r5 andalso RB.containsBigFloat (r5, BF.from2Exp (z ~6)) andalso RB.containsInt (r5, z 3));
      Expect.that ("rootN-wide-10",
        RB.isFinite r10 andalso RB.containsBigFloat (r10, BF.from2Exp (z ~3)) andalso RB.containsInt (r10, z 1));

      (* Huge-radius floor/ceil/trunc/roundInt return NONE without raising Budget *)
      Expect.that ("floor-huge-rad-none", not (Option.isSome (RB.floor hugeRadBall)));
      Expect.that ("ceil-huge-rad-none", not (Option.isSome (RB.ceil hugeRadBall)));
      Expect.that ("trunc-huge-rad-none", not (Option.isSome (RB.trunc hugeRadBall)));
      Expect.that ("roundInt-huge-rad-none", not (Option.isSome (RB.roundInt hugeRadBall)));

      (* RealBall.fromString rejects NaN endpoints in interval syntax *)
      Expect.that ("fromString-interval-hi-nan", not (Option.isSome (RB.fromString 64 "[1.5, NaN]")));
      Expect.that ("fromString-interval-lo-nan", not (Option.isSome (RB.fromString 64 "[NaN, 1.5]")));

      (* ComplexBall.fromString handles spaced unary sign after binary +/- *)
      (case CB.fromString 64 "1 + -2i" of
         SOME c => Expect.that ("cb-parse-1+-2i", CB.eq (c, CB.rect (RB.one, RB.fromInt ~2)) = RB.SurelyTrue)
       | NONE => Expect.fail "ComplexBall.fromString failed on \"1 + -2i\"");
      (case CB.fromString 64 "1 - -2i" of
         SOME c => Expect.that ("cb-parse-1--2i", CB.eq (c, CB.rect (RB.one, RB.fromInt 2)) = RB.SurelyTrue)
       | NONE => Expect.fail "ComplexBall.fromString failed on \"1 - -2i\"");
      (case CB.fromString 64 "1.5 + -2.5i" of
         SOME c => Expect.that ("cb-parse-1.5+-2.5i",
           CB.contains (c, CB.fromRationalPair 64 (q (3, 2), q (~5, 2))))
       | NONE => Expect.fail "ComplexBall.fromString failed on \"1.5 + -2.5i\"");

      (* ComplexBall.divide with tiny-mid/huge-rad component *)
      Expect.that ("cb-divide-tiny-mid-huge-rad", CB.isFinite cQuot andalso CB.contains (cQuot, CB.one))
    end

  val tests =
    Test.describe "realinf/balls_const"
      [Test.it "realball/basics" testRealBallBasics,
       Test.it "realball/comparisons" testRealBallComparisons,
       Test.it "realball/arithmetic" testRealBallArithmetic,
       Test.it "realball/refine-and-text" testRealBallRefineAndText,
       Test.it "complexball/all" testComplexBall,
       Test.it "realconst/values-1000digits" testRealConstValues,
       Test.it "realconst/cache" testRealConstCache,
       Test.it "audit/regressions" testAuditRegressions]
end

structure BallsConstTestMain = Main (struct val name = "realinf/balls_const" val tests = BallsConstTest.tests end)
val () = BallsConstTestMain.main ()
