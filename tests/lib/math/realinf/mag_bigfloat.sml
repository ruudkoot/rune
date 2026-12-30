(* libraries: rational math/algebra test/unit *)
(* Exhaustive unit tests for Mag and BigFloat (M1 of docs/plans/lib/realinf.md):
   30-bit mantissa normalization, strict outward/downward bounds, huge IntInf
   exponents, canonical odd-mantissa BigFloat representation, all 5 IEEE-754
   rounding modes (including ties and FMA double-rounding traps), sticky-bit
   misaligned ops, Newton isqrt, lossless Real/Rational/hex conversions, and
   MPFR 4.2.1 bit-for-bit rounding vectors. *)
structure MagBigFloatTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun zpow2 (e : int) : IntInf.int =
    IntInf.<< (z 1, Word.fromInt e)

  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun magEq (a : M.t, b : M.t) : bool = M.compare (a, b) = EQUAL

  fun expectMag (label : string, expected : M.t, f : unit -> M.t) : unit =
    Expect.equal (magEq, M.toString) (label, expected, f)

  fun bfShow (x : BF.t) : string =
    case BF.toManExp x of
      SOME {man, exp} => "Fin(" ^ IntInf.toString man ^ ", " ^ IntInf.toString exp ^ ")"
    | NONE =>
        (case BF.classOf x of
           BF.ClassZero => "Zero"
         | BF.ClassPosInf => "PosInf"
         | BF.ClassNegInf => "NegInf"
         | BF.ClassNan => "Nan"
         | BF.ClassFinite => "Finite?")

  fun expectBFSame (label : string, expected : BF.t, f : unit -> BF.t) : unit =
    Expect.equal (BF.same, bfShow) (label, expected, f)

  fun expectBFManExp (label : string, m : IntInf.int, e : IntInf.int, f : unit -> BF.t) : unit =
    expectBFSame (label, BF.fromManExp (m, e), f)

  fun expectBudgetError (label : string, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn MathError.Error {kind = MathError.Budget, ...} => true
       | MathError.Error {kind = MathError.Precision, ...} => true
       | _ => false,
      f)

  fun expectDomain (label : string, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn MathError.Error {kind = MathError.Domain, ...} => true
       | _ => false,
      f)

  (* Convert finite Mag.t with moderate exponent to exact Rational.t. *)
  fun magToRatOpt (r : M.t) : R.t option =
    if M.isZero r then SOME R.zero
    else if M.isInf r then NONE
    else
      case M.toManExp r of
        NONE => NONE
      | SOME {man, exp} =>
          let
            val shift = IntInf.- (exp, z 30)
            val m = IntInf.fromInt man
          in
            if IntInf.>= (shift, z 0) then
              SOME (R.fromIntInf (IntInf.<< (m, Word.fromInt (IntInf.toInt shift))))
            else
              SOME (R.make (m, zpow2 (IntInf.toInt (IntInf.~ shift))))
          end

  fun magToRat (r : M.t) : R.t =
    case magToRatOpt r of
      SOME v => v
    | NONE => Expect.fail ("expected finite Mag, got " ^ M.toString r)

  (* Compare two Mag values via exact rational bounds against a target Rational.t. *)
  fun assertMagBoundsRat (label : string, lo : M.t, exact : R.t, hi : M.t) : unit =
    let
      val rLo = magToRat lo
      val rHi = magToRat hi
    in
      Expect.that (label ^ "-lo", R.<= (rLo, exact));
      Expect.that (label ^ "-hi", R.<= (exact, rHi))
    end

  fun assertNormalizedManExp (label : string, r : M.t) : unit =
    case M.toManExp r of
      NONE => Expect.fail (label ^ ": expected SOME from toManExp")
    | SOME {man, exp = _} =>
        Expect.that (label ^ "-man-range", man >= 536870912 andalso man < 1073741824)

  val allModes : (string * BF.rounding) list =
    [("ToNearestEven", BF.ToNearestEven),
     ("ToPosInf", BF.ToPosInf),
     ("ToNegInf", BF.ToNegInf),
     ("ToZero", BF.ToZero),
     ("AwayFromZero", BF.AwayFromZero)]

  (* ---- 1. Mag: constants, constructors, 30-bit normalization, huge exponents ---- *)
  fun testMagBasics () =
    let
      val hugeExp = zpow2 100
      val negHugeExp = IntInf.~ hugeExp
      val mBig = M.from2Exp hugeExp
      val mTiny = M.from2Exp negHugeExp
      val nBig = IntInf.+ (zpow2 1000, z 12345)
      val nNegBig = IntInf.~ nBig
      val m30p1 = IntInf.+ (zpow2 30, z 1)
      val m100p1 = IntInf.+ (zpow2 100, z 1)
    in
      Expect.that ("zero-isZero", M.isZero M.zero);
      Expect.that ("zero-isFinite", M.isFinite M.zero);
      Expect.that ("zero-not-isInf", not (M.isInf M.zero));
      Expect.that ("zero-toManExp", not (Option.isSome (M.toManExp M.zero)));
      Expect.that ("one-not-zero", not (M.isZero M.one));
      Expect.that ("one-isFinite", M.isFinite M.one);
      assertNormalizedManExp ("one", M.one);
      Expect.that ("one-exact", R.compare (magToRat M.one, R.one) = EQUAL);

      Expect.that ("posInf-not-zero", not (M.isZero M.posInf));
      Expect.that ("posInf-not-finite", not (M.isFinite M.posInf));
      Expect.that ("posInf-isInf", M.isInf M.posInf);
      Expect.that ("posInf-toManExp", not (Option.isSome (M.toManExp M.posInf)));

      expectMag ("fromInt-0", M.zero, fn () => M.fromInt 0);
      expectMag ("fromInt-1", M.one, fn () => M.fromInt 1);
      expectMag ("fromInt-neg1", M.one, fn () => M.fromInt ~1);
      Expect.that ("fromInt-5", R.compare (magToRat (M.fromInt 5), R.fromInt 5) = EQUAL);
      Expect.that ("fromInt-neg42", R.compare (magToRat (M.fromInt ~42), R.fromInt 42) = EQUAL);
      (case Int.maxInt of
         SOME mx =>
           let
             val mMx = M.fromInt mx
           in
             assertNormalizedManExp ("fromInt-maxInt", mMx);
             Expect.that ("fromInt-maxInt-ge", R.<= (R.fromInt mx, magToRat mMx))
           end
       | NONE => ());
      (case Int.minInt of
         SOME mn =>
           let
             val mMn = M.fromInt mn
             val absMn = IntInf.abs (IntInf.fromInt mn)
           in
             assertNormalizedManExp ("fromInt-minInt", mMn);
             Expect.that ("fromInt-minInt-ge", R.<= (R.fromIntInf absMn, magToRat mMn))
           end
       | NONE => ());

      expectMag ("fromIntInf-0", M.zero, fn () => M.fromIntInf (z 0));
      expectMag ("fromIntInfLower-0", M.zero, fn () => M.fromIntInfLower (z 0));
      assertMagBoundsRat ("fromIntInf-2p30+1", M.fromIntInfLower m30p1, R.fromIntInf m30p1, M.fromIntInf m30p1);
      assertMagBoundsRat ("fromIntInf-2p100+1", M.fromIntInfLower m100p1, R.fromIntInf m100p1, M.fromIntInf m100p1);
      assertMagBoundsRat ("fromIntInf-neg-big", M.fromIntInfLower nNegBig, R.fromIntInf nBig, M.fromIntInf nNegBig);
      assertNormalizedManExp ("fromIntInf-big", M.fromIntInf nBig);
      assertNormalizedManExp ("fromIntInfLower-big", M.fromIntInfLower nBig);

      (* Huge IntInf exponents without overflowing or allocating huge shifts *)
      assertNormalizedManExp ("from2Exp-huge", mBig);
      assertNormalizedManExp ("from2Exp-tiny", mTiny);
      Expect.that ("huge-gt-one", M.compare (mBig, M.one) = GREATER);
      Expect.that ("tiny-lt-one", M.compare (mTiny, M.one) = LESS);
      Expect.that ("tiny-gt-zero", M.compare (mTiny, M.zero) = GREATER);
      Expect.that ("huge-lt-posInf", M.compare (mBig, M.posInf) = LESS);
      (case M.toManExp mBig of
         SOME {man, exp} =>
           (Expect.eq Int.toString ("from2Exp-huge-man", 536870912, fn () => man);
            Expect.eq IntInf.toString ("from2Exp-huge-exp", IntInf.+ (hugeExp, z 1), fn () => exp))
       | NONE => Expect.fail "from2Exp-huge expected SOME");

      (* from2Exp 100000 and -100000 *)
      (case M.toManExp (M.from2Exp (z 100000)) of
         SOME {man, exp} =>
           (Expect.eq Int.toString ("from2Exp-100k-man", 536870912, fn () => man);
            Expect.eq IntInf.toString ("from2Exp-100k-exp", z 100001, fn () => exp))
       | NONE => Expect.fail "from2Exp-100k expected SOME");
      (case M.toManExp (M.from2Exp (z ~100000)) of
         SOME {man, exp} =>
           (Expect.eq Int.toString ("from2Exp-neg100k-man", 536870912, fn () => man);
            Expect.eq IntInf.toString ("from2Exp-neg100k-exp", z ~99999, fn () => exp))
       | NONE => Expect.fail "from2Exp-neg100k expected SOME");

      (* fromReal *)
      expectMag ("fromReal-0", M.zero, fn () => M.fromReal 0.0);
      expectMag ("fromReal-neg0", M.zero, fn () => M.fromReal ~0.0);
      expectMag ("fromReal-posInf", M.posInf, fn () => M.fromReal Real.posInf);
      expectMag ("fromReal-negInf", M.posInf, fn () => M.fromReal Real.negInf);
      expectMag ("fromReal-nan", M.posInf, fn () => M.fromReal (0.0 / 0.0));
      Expect.that ("fromReal-neg3.5", R.compare (magToRat (M.fromReal ~3.5), q (7, 2)) = EQUAL);
      List.app
        (fn x =>
          let
            val m = M.fromReal x
            val rx = R.abs (Option.valOf (R.fromRealExact x))
          in
            assertNormalizedManExp ("fromReal-finite", m);
            Expect.that ("fromReal-upper-" ^ Real.toString x, R.<= (rx, magToRat m))
          end)
        [0.1, ~0.3, 1.0 + 1.0 / 4503599627370496.0, Real.minPos, Real.~ Real.minPos,
         Real.minNormalPos, Real.maxFinite, Real.~ Real.maxFinite,
         Real.fromManExp {man = 0.75, exp = ~1040}]
    end

  (* ---- 2. Mag: ordering, toReal upward rounding, toString ---- *)
  fun testMagOrderAndReal () =
    let
      val r55 = M.fromIntInf (IntInf.+ (zpow2 55, z 1))
      val rSub = M.from2Exp (z ~1075)
      val rTiny = M.from2Exp (z ~2000)
    in
      Expect.that ("cmp-zero-zero", M.compare (M.zero, M.zero) = EQUAL);
      Expect.that ("cmp-zero-one", M.compare (M.zero, M.one) = LESS);
      Expect.that ("cmp-one-zero", M.compare (M.one, M.zero) = GREATER);
      Expect.that ("cmp-one-inf", M.compare (M.one, M.posInf) = LESS);
      Expect.that ("cmp-inf-inf", M.compare (M.posInf, M.posInf) = EQUAL);
      expectMag ("min-zero-one", M.zero, fn () => M.min (M.zero, M.one));
      expectMag ("max-zero-one", M.one, fn () => M.max (M.zero, M.one));
      expectMag ("min-one-inf", M.one, fn () => M.min (M.one, M.posInf));
      expectMag ("max-one-inf", M.posInf, fn () => M.max (M.one, M.posInf));

      Expect.equal (Real.==, Real.toString) ("toReal-zero", 0.0, fn () => M.toReal M.zero);
      Expect.equal (Real.==, Real.toString) ("toReal-one", 1.0, fn () => M.toReal M.one);
      Expect.equal (Real.==, Real.toString) ("toReal-posInf", Real.posInf, fn () => M.toReal M.posInf);
      Expect.equal (Real.==, Real.toString) ("toReal-overflow", Real.posInf, fn () => M.toReal (M.from2Exp (z 1024)));
      Expect.that ("toReal-2p1023-finite", Real.isFinite (M.toReal (M.from2Exp (z 1023))));
      Expect.equal (Real.==, Real.toString) ("toReal-minPos", Real.minPos, fn () => M.toReal (M.from2Exp (z ~1074)));
      (* Strict upward rounding on sub-minPos *)
      Expect.that ("toReal-2p-1075-up", Real.>= (M.toReal rSub, Real.minPos));
      Expect.that ("toReal-2p-2000-up", Real.>= (M.toReal rTiny, Real.minPos));
      (* Strict upward rounding above 53 bits *)
      (case R.fromRealExact (M.toReal r55) of
         SOME rr => Expect.that ("toReal-r55-up", R.<= (magToRat r55, rr))
       | NONE => Expect.fail "toReal-r55 should be finite");

      Expect.eq (fn s => s) ("toString-zero", "0", fn () => M.toString M.zero);
      Expect.that ("toString-inf", String.isSubstring "inf" (M.toString M.posInf));
      Expect.that ("toString-finite-nonempty", size (M.toString (M.from2Exp (z ~20))) > 0)
    end

  (* ---- 3. Mag: arithmetic upward & lower bounds ---- *)
  fun testMagArithmetic () =
    let
      val hugeExp = zpow2 100
      val negHugeExp = IntInf.~ hugeExp
      val a = M.fromIntInf (IntInf.+ (zpow2 29, z 1))
      val b = M.fromIntInf (IntInf.- (zpow2 30, z 1))
      val c = M.inv (M.fromInt 7)
      val d = M.fromInt 3
      val samples = [M.from2Exp (z ~40), c, M.one, d, a, b]
    in
      (* mul2Exp *)
      expectMag ("mul2Exp-zero", M.zero, fn () => M.mul2Exp (M.zero, hugeExp));
      expectMag ("mul2Exp-inf", M.posInf, fn () => M.mul2Exp (M.posInf, negHugeExp));
      expectMag ("mul2Exp-cancel", M.one, fn () => M.mul2Exp (M.from2Exp hugeExp, negHugeExp));

      (* add & add2Exp *)
      expectMag ("add-zero-one", M.one, fn () => M.add (M.zero, M.one));
      expectMag ("add-inf-one", M.posInf, fn () => M.add (M.posInf, M.one));
      expectMag ("add2Exp-zero", M.from2Exp (z ~5), fn () => M.add2Exp (M.zero, z ~5));
      expectMag ("add2Exp-inf", M.posInf, fn () => M.add2Exp (M.posInf, z ~5));
      (* Disjoint exponents >= 30 bits must strictly bump upward *)
      Expect.that ("add-disjoint-30", M.compare (M.add (M.one, M.from2Exp (z ~30)), M.one) = GREATER);
      Expect.that ("add-disjoint-100k", M.compare (M.add (M.one, M.from2Exp (z ~100000)), M.one) = GREATER);
      Expect.that ("add2Exp-disjoint-100k", M.compare (M.add2Exp (M.one, z ~100000), M.one) = GREATER);
      Expect.that ("add-huge-tiny", M.compare (M.add (M.from2Exp hugeExp, M.from2Exp negHugeExp), M.from2Exp hugeExp) = GREATER);

      (* subLower *)
      expectMag ("subLower-0-1", M.zero, fn () => M.subLower (M.zero, M.one));
      expectMag ("subLower-1-1", M.zero, fn () => M.subLower (M.one, M.one));
      expectMag ("subLower-1-2", M.zero, fn () => M.subLower (M.one, M.fromInt 2));
      expectMag ("subLower-1-inf", M.zero, fn () => M.subLower (M.one, M.posInf));
      expectMag ("subLower-inf-1", M.posInf, fn () => M.subLower (M.posInf, M.one));
      Expect.that ("subLower-3-tiny-lt3", M.compare (M.subLower (d, M.from2Exp (z ~100)), d) = LESS);
      Expect.that ("subLower-near-cancel",
        R.<= (magToRat (M.subLower (M.fromInt 1000001, M.fromInt 1000000)), R.one));

      (* mul & mulLower (including 0 * inf = 0) *)
      expectMag ("mul-0-inf", M.zero, fn () => M.mul (M.zero, M.posInf));
      expectMag ("mul-inf-0", M.zero, fn () => M.mul (M.posInf, M.zero));
      expectMag ("mulLower-0-inf", M.zero, fn () => M.mulLower (M.zero, M.posInf));
      expectMag ("mul-inf-1", M.posInf, fn () => M.mul (M.posInf, M.one));
      expectMag ("mul-huge-tiny", M.one, fn () => M.mul (M.from2Exp hugeExp, M.from2Exp negHugeExp));

      (* divide, divideLower, inv, invLower *)
      expectMag ("div-1-0", M.posInf, fn () => M.divide (M.one, M.zero));
      expectMag ("div-0-0", M.posInf, fn () => M.divide (M.zero, M.zero));
      expectMag ("div-0-1", M.zero, fn () => M.divide (M.zero, M.one));
      expectMag ("div-1-inf", M.zero, fn () => M.divide (M.one, M.posInf));
      expectMag ("div-inf-1", M.posInf, fn () => M.divide (M.posInf, M.one));
      expectMag ("divLower-1-inf", M.zero, fn () => M.divideLower (M.one, M.posInf));
      expectMag ("divLower-0-1", M.zero, fn () => M.divideLower (M.zero, M.one));
      expectMag ("divLower-inf-1", M.posInf, fn () => M.divideLower (M.posInf, M.one));
      expectMag ("inv-0", M.posInf, fn () => M.inv M.zero);
      expectMag ("inv-inf", M.zero, fn () => M.inv M.posInf);
      expectMag ("invLower-inf", M.zero, fn () => M.invLower M.posInf);
      expectMag ("inv-1", M.one, fn () => M.inv M.one);
      expectMag ("invLower-1", M.one, fn () => M.invLower M.one);

      (* Exact rational invariant sweep on pairs *)
      List.app
        (fn x =>
          let
            val rx = magToRat x
          in
            assertMagBoundsRat ("inv", M.invLower x, R.inv rx, M.inv x);
            Expect.that ("sqr-ub", R.<= (R.* (rx, rx), magToRat (M.sqr x)));
            let
              val sl = magToRat (M.sqrtLower x)
              val su = magToRat (M.sqrt x)
              val rsq = magToRat (M.rsqrt x)
            in
              Expect.that ("sqrtLower-sq", R.<= (R.* (sl, sl), rx));
              Expect.that ("sqrt-sq", R.<= (rx, R.* (su, su)));
              Expect.that ("rsqrt-ub", R.<= (R.one, R.* (R.* (rsq, rsq), rx)))
            end;
            List.app
              (fn y =>
                let
                  val ry = magToRat y
                in
                  Expect.that ("add-ub", R.<= (R.+ (rx, ry), magToRat (M.add (x, y))));
                  Expect.that ("subLower-lb",
                    R.<= (magToRat (M.subLower (x, y)), if R.> (rx, ry) then R.- (rx, ry) else R.zero));
                  assertMagBoundsRat ("mul", M.mulLower (x, y), R.* (rx, ry), M.mul (x, y));
                  assertMagBoundsRat ("div", M.divideLower (x, y), R./ (rx, ry), M.divide (x, y))
                end)
              samples
          end)
        samples;

      (* sqrt & rsqrt boundary & odd/huge exponents *)
      expectMag ("sqrt-0", M.zero, fn () => M.sqrt M.zero);
      expectMag ("sqrt-inf", M.posInf, fn () => M.sqrt M.posInf);
      expectMag ("sqrtLower-0", M.zero, fn () => M.sqrtLower M.zero);
      expectMag ("sqrtLower-inf", M.posInf, fn () => M.sqrtLower M.posInf);
      expectMag ("rsqrt-0", M.posInf, fn () => M.rsqrt M.zero);
      expectMag ("rsqrt-inf", M.zero, fn () => M.rsqrt M.posInf);
      expectMag ("sqrt-2p100", M.from2Exp (z 50), fn () => M.sqrt (M.from2Exp (z 100)));
      Expect.that ("sqrt-2p101-lb", M.compare (M.sqrt (M.from2Exp (z 101)), M.from2Exp (z 50)) = GREATER);
      Expect.that ("sqrt-2p101-ub", M.compare (M.sqrt (M.from2Exp (z 101)), M.from2Exp (z 51)) = LESS);
      Expect.that ("sqrt-huge-even", M.compare (M.sqrt (M.from2Exp hugeExp), M.from2Exp (IntInf.div (hugeExp, z 2))) = EQUAL);

      (* pow *)
      expectMag ("pow-0-0", M.one, fn () => M.pow (M.zero, 0));
      expectMag ("pow-inf-0", M.one, fn () => M.pow (M.posInf, 0));
      expectMag ("pow-0-5", M.zero, fn () => M.pow (M.zero, 5));
      expectMag ("pow-inf-5", M.posInf, fn () => M.pow (M.posInf, 5));
      expectDomain ("pow-neg-exp", fn () => M.pow (M.one, ~1));
      List.app
        (fn n =>
          let
            val ra = magToRat a
            val rc = magToRat c
          in
            Expect.that ("pow-a-" ^ Int.toString n, R.<= (R.pow (ra, n), magToRat (M.pow (a, n))));
            Expect.that ("pow-c-" ^ Int.toString n, R.<= (R.pow (rc, n), magToRat (M.pow (c, n))))
          end)
        [0, 1, 2, 3, 7, 15]
    end

  (* ---- 4. Mag: transcendental error bounds ---- *)
  fun testMagTranscendental () =
    let
      val tiny = M.from2Exp (z ~100)
      val half = M.from2Exp (z ~1)
      val ten = M.fromInt 10
    in
      expectMag ("exp-0", M.one, fn () => M.exp M.zero);
      expectMag ("exp-inf", M.posInf, fn () => M.exp M.posInf);
      expectMag ("expm1-0", M.zero, fn () => M.expm1 M.zero);
      expectMag ("expm1-inf", M.posInf, fn () => M.expm1 M.posInf);
      expectMag ("expNeg-0", M.one, fn () => M.expNeg M.zero);
      expectMag ("expNeg-inf", M.zero, fn () => M.expNeg M.posInf);
      expectMag ("log1p-0", M.zero, fn () => M.log1p M.zero);
      expectMag ("log1p-inf", M.posInf, fn () => M.log1p M.posInf);

      (* exp(1) in [2.7182818, 2.75] and exp(10) in [22026, 22100] *)
      Expect.that ("exp-1-lb", R.<= (q (27182818, 10000000), magToRat (M.exp M.one)));
      Expect.that ("exp-1-ub", R.<= (magToRat (M.exp M.one), q (275, 100)));
      Expect.that ("exp-10-lb", R.<= (R.fromInt 22026, magToRat (M.exp ten)));
      Expect.that ("exp-10-ub", R.<= (magToRat (M.exp ten), R.fromInt 22500));
      Expect.that ("exp-100-lb", M.compare (M.exp (M.fromInt 100), M.from2Exp (z 144)) = GREATER);

      (* expm1 near zero must NOT suffer cancellation to ~2^-30 *)
      Expect.that ("expm1-tiny-lb", M.compare (M.expm1 tiny, tiny) = GREATER orelse magEq (M.expm1 tiny, tiny));
      Expect.that ("expm1-tiny-tight", M.compare (M.expm1 tiny, M.from2Exp (z ~99)) = LESS);
      Expect.that ("expm1-1-lb", R.<= (q (17182818, 10000000), magToRat (M.expm1 M.one)));

      (* expNeg *)
      Expect.that ("expNeg-1-lb", R.<= (q (367879, 1000000), magToRat (M.expNeg M.one)));
      Expect.that ("expNeg-1-ub", R.<= (magToRat (M.expNeg M.one), q (37, 100)));
      Expect.that ("expNeg-huge", M.compare (M.expNeg (M.from2Exp (z 30)), M.from2Exp (z ~1000)) = LESS);

      (* log1p near zero: ln(1+x) <= x, and log1p rounds up without cancellation *)
      Expect.that ("log1p-tiny-lb", R.<= (R.- (magToRat tiny, R.* (magToRat tiny, magToRat tiny)), magToRat (M.log1p tiny)));
      Expect.that ("log1p-tiny-tight", M.compare (M.log1p tiny, M.from2Exp (z ~99)) = LESS);
      Expect.that ("log1p-1-lb", R.<= (q (693147, 1000000), magToRat (M.log1p M.one)));
      Expect.that ("log1p-1-ub", R.<= (magToRat (M.log1p M.one), R.one));
      Expect.that ("log1p-1000-lb", R.<= (q (69, 10), magToRat (M.log1p (M.fromInt 1000))));
      Expect.that ("log1p-1000-ub", R.<= (magToRat (M.log1p (M.fromInt 1000)), R.fromInt 8));
      Expect.that ("log1p-half-lb", R.<= (q (405465, 1000000), magToRat (M.log1p half)));
      (* Regression: Mag.log1p(3) and Mag.expm1(2^-1) normalized and sound *)
      let
        val l1p3 = M.log1p (M.fromInt 3)
        val em1Half = M.expm1 half
        val em1Small = M.expm1 (M.from2Exp (z ~20))
      in
        assertNormalizedManExp ("log1p-3-norm", l1p3);
        Expect.that ("log1p-3-lb-ln4", R.<= (q (138629436, 100000000), magToRat l1p3));
        Expect.that ("log1p-3-ub", R.<= (magToRat l1p3, q (140, 100)));
        assertNormalizedManExp ("expm1-half-norm", em1Half);
        Expect.that ("expm1-half-lb", R.<= (q (64872127, 100000000), magToRat em1Half));
        Expect.that ("expm1-half-ub", R.<= (magToRat em1Half, q (66, 100)));
        assertNormalizedManExp ("expm1-2p-20-norm", em1Small);
        Expect.that ("expm1-2p-20-lb", R.<= (q (1, 1048576), magToRat em1Small))
      end;

      (* Monotonicity *)
      Expect.that ("exp-mono", M.compare (M.exp tiny, M.exp half) = LESS);
      Expect.that ("expm1-mono", M.compare (M.expm1 tiny, M.expm1 half) = LESS);
      Expect.that ("expNeg-anti-mono", M.compare (M.expNeg half, M.expNeg tiny) = LESS);
      Expect.that ("log1p-mono", M.compare (M.log1p tiny, M.log1p half) = LESS);

      (* geomSeries *)
      expectDomain ("geomSeries-neg-n", fn () => M.geomSeries (half, ~1));
      expectMag ("geomSeries-c-1", M.posInf, fn () => M.geomSeries (M.one, 0));
      expectMag ("geomSeries-c-2", M.posInf, fn () => M.geomSeries (M.fromInt 2, 5));
      expectMag ("geomSeries-c-inf", M.posInf, fn () => M.geomSeries (M.posInf, 5));
      expectMag ("geomSeries-0-0", M.one, fn () => M.geomSeries (M.zero, 0));
      expectMag ("geomSeries-0-3", M.zero, fn () => M.geomSeries (M.zero, 3));
      Expect.that ("geomSeries-half-0", R.<= (R.fromInt 2, magToRat (M.geomSeries (half, 0))));
      Expect.that ("geomSeries-half-10", R.<= (q (1, 512), magToRat (M.geomSeries (half, 10))));
      Expect.that ("geomSeries-half-10-tight", R.<= (magToRat (M.geomSeries (half, 10)), q (2, 512)));
      (* sum_{k>=5} (3/4)^k = (3/4)^5 / (1/4) = 243/256 *)
      Expect.that ("geomSeries-3/4-5", R.<= (q (243, 256), magToRat (M.geomSeries (M.divide (M.fromInt 3, M.fromInt 4), 5))))
    end

  (* ---- 5. BigFloat: constants, canonical odd mantissa, inspection, ordering ---- *)
  fun testBigFloatBasics () =
    let
      val hugeExp = zpow2 80
      val negHugeExp = IntInf.~ hugeExp
      val f24 = BF.fromManExp (z 24, z ~3)   (* 24 * 2^-3 = 3 * 2^0 *)
      val fNeg48 = BF.fromManExp (z ~48, z 10) (* -48 * 2^10 = -3 * 2^14 *)
      val f50p1 = BF.fromIntInf (IntInf.+ (zpow2 50, z 1))
    in
      Expect.eq Int.toString ("maxPrecBits", 1048576, fn () => BF.maxPrecBits);
      Expect.eq IntInf.toString ("maxExpBits", z 1000000000, fn () => BF.maxExpBits);

      Expect.that ("class-zero", BF.classOf BF.zero = BF.ClassZero);
      Expect.that ("class-one", BF.classOf BF.one = BF.ClassFinite);
      Expect.that ("class-negOne", BF.classOf BF.negOne = BF.ClassFinite);
      Expect.that ("class-posInf", BF.classOf BF.posInf = BF.ClassPosInf);
      Expect.that ("class-negInf", BF.classOf BF.negInf = BF.ClassNegInf);
      Expect.that ("class-nan", BF.classOf BF.nan = BF.ClassNan);

      Expect.that ("isZero-0", BF.isZero BF.zero andalso not (BF.isZero BF.one));
      Expect.that ("isFinite", BF.isFinite BF.zero andalso BF.isFinite BF.one andalso not (BF.isFinite BF.posInf) andalso not (BF.isFinite BF.nan));
      Expect.that ("isInf", BF.isInf BF.posInf andalso BF.isInf BF.negInf andalso not (BF.isInf BF.one) andalso not (BF.isInf BF.nan));
      Expect.that ("isNan", BF.isNan BF.nan andalso not (BF.isNan BF.posInf) andalso not (BF.isNan BF.zero));

      Expect.eq Int.toString ("sign-zero", 0, fn () => BF.sign BF.zero);
      Expect.eq Int.toString ("sign-one", 1, fn () => BF.sign BF.one);
      Expect.eq Int.toString ("sign-negOne", ~1, fn () => BF.sign BF.negOne);
      Expect.eq Int.toString ("sign-posInf", 1, fn () => BF.sign BF.posInf);
      Expect.eq Int.toString ("sign-negInf", ~1, fn () => BF.sign BF.negInf);
      expectDomain ("sign-nan", fn () => BF.sign BF.nan);

      (* Canonical odd-mantissa normalization *)
      expectBFSame ("fromManExp-0", BF.zero, fn () => BF.fromManExp (z 0, z 999));
      (case BF.toManExp f24 of
         SOME {man, exp} =>
           (Expect.eq IntInf.toString ("f24-man", z 3, fn () => man);
            Expect.eq IntInf.toString ("f24-exp", z 0, fn () => exp))
       | NONE => Expect.fail "f24 expected SOME");
      (case BF.toManExp fNeg48 of
         SOME {man, exp} =>
           (Expect.eq IntInf.toString ("fNeg48-man", z ~3, fn () => man);
            Expect.eq IntInf.toString ("fNeg48-exp", z 14, fn () => exp))
       | NONE => Expect.fail "fNeg48 expected SOME");
      (case BF.toManExp (BF.from2Exp hugeExp) of
         SOME {man, exp} =>
           (Expect.eq IntInf.toString ("2pHuge-man", z 1, fn () => man);
            Expect.eq IntInf.toString ("2pHuge-exp", hugeExp, fn () => exp))
       | NONE => Expect.fail "2pHuge expected SOME");
      (case BF.toManExp (BF.from2Exp negHugeExp) of
         SOME {man, exp} =>
           (Expect.eq IntInf.toString ("2pNegHuge-man", z 1, fn () => man);
            Expect.eq IntInf.toString ("2pNegHuge-exp", negHugeExp, fn () => exp))
       | NONE => Expect.fail "2pNegHuge expected SOME");
      Expect.that ("toManExp-zero", not (Option.isSome (BF.toManExp BF.zero)));
      Expect.that ("toManExp-posInf", not (Option.isSome (BF.toManExp BF.posInf)));
      Expect.that ("toManExp-negInf", not (Option.isSome (BF.toManExp BF.negInf)));
      Expect.that ("toManExp-nan", not (Option.isSome (BF.toManExp BF.nan)));

      (* bitLength *)
      Expect.eq Int.toString ("bitLen-0", 0, fn () => BF.bitLength BF.zero);
      Expect.eq Int.toString ("bitLen-1", 1, fn () => BF.bitLength BF.one);
      Expect.eq Int.toString ("bitLen-2phuge", 1, fn () => BF.bitLength (BF.from2Exp hugeExp));
      Expect.eq Int.toString ("bitLen-3", 2, fn () => BF.bitLength (BF.fromInt ~3));
      Expect.eq Int.toString ("bitLen-f50p1", 51, fn () => BF.bitLength f50p1);

      (* magUpper / magLower *)
      expectMag ("magUpper-0", M.zero, fn () => BF.magUpper BF.zero);
      expectMag ("magLower-0", M.zero, fn () => BF.magLower BF.zero);
      expectMag ("magUpper-posInf", M.posInf, fn () => BF.magUpper BF.posInf);
      expectMag ("magUpper-negInf", M.posInf, fn () => BF.magUpper BF.negInf);
      expectMag ("magUpper-nan", M.posInf, fn () => BF.magUpper BF.nan);
      expectMag ("magLower-posInf", M.posInf, fn () => BF.magLower BF.posInf);
      assertMagBoundsRat ("mag-f50p1", BF.magLower f50p1, Option.valOf (BF.toRational f50p1), BF.magUpper f50p1);

      (* equal, same, compare, lt/le/gt/ge, min/max *)
      Expect.that ("equal-0-0", BF.equal (BF.zero, BF.zero));
      Expect.that ("equal-nan-nan", not (BF.equal (BF.nan, BF.nan)));
      Expect.that ("same-nan-nan", BF.same (BF.nan, BF.nan));
      Expect.that ("same-posInf-negInf", not (BF.same (BF.posInf, BF.negInf)));
      Expect.that ("cmp-order",
        BF.compare (BF.negInf, BF.negOne) = LESS
        andalso BF.compare (BF.negOne, BF.zero) = LESS
        andalso BF.compare (BF.zero, BF.one) = LESS
        andalso BF.compare (BF.one, BF.posInf) = LESS);
      expectDomain ("cmp-nan-l", fn () => BF.compare (BF.nan, BF.zero));
      expectDomain ("cmp-nan-r", fn () => BF.compare (BF.zero, BF.nan));

      Expect.that ("lt-nan", not (BF.lt (BF.nan, BF.zero)) andalso not (BF.lt (BF.zero, BF.nan)));
      Expect.that ("le-nan", not (BF.le (BF.nan, BF.nan)));
      Expect.that ("gt-nan", not (BF.gt (BF.one, BF.nan)));
      Expect.that ("ge-nan", not (BF.ge (BF.nan, BF.one)));
      Expect.that ("lt-le-gt-ge",
        BF.lt (BF.negOne, BF.one) andalso BF.le (BF.one, BF.one)
        andalso BF.gt (BF.posInf, BF.one) andalso BF.ge (BF.zero, BF.negInf));

      expectBFSame ("min-1-neg1", BF.negOne, fn () => BF.min (BF.one, BF.negOne));
      expectBFSame ("max-1-neg1", BF.one, fn () => BF.max (BF.one, BF.negOne));
      Expect.that ("min-nan-l", BF.isNan (BF.min (BF.nan, BF.one)));
      Expect.that ("min-nan-r", BF.isNan (BF.min (BF.one, BF.nan)));
      Expect.that ("max-nan-l", BF.isNan (BF.max (BF.nan, BF.one)));
      Expect.that ("max-nan-r", BF.isNan (BF.max (BF.one, BF.nan)));

      (* neg, abs, mul2Exp *)
      expectBFSame ("neg-0", BF.zero, fn () => BF.neg BF.zero);
      expectBFSame ("neg-posInf", BF.negInf, fn () => BF.neg BF.posInf);
      expectBFSame ("neg-negInf", BF.posInf, fn () => BF.neg BF.negInf);
      Expect.that ("neg-nan", BF.isNan (BF.neg BF.nan));
      expectBFSame ("abs-negOne", BF.one, fn () => BF.abs BF.negOne);
      expectBFSame ("abs-negInf", BF.posInf, fn () => BF.abs BF.negInf);
      Expect.that ("abs-nan", BF.isNan (BF.abs BF.nan));
      expectBFSame ("mul2Exp-0", BF.zero, fn () => BF.mul2Exp (BF.zero, hugeExp));
      expectBFSame ("mul2Exp-inf", BF.posInf, fn () => BF.mul2Exp (BF.posInf, negHugeExp));
      Expect.that ("mul2Exp-nan", BF.isNan (BF.mul2Exp (BF.nan, z 5)));
      expectBFSame ("mul2Exp-cancel", BF.fromInt 3, fn () => BF.mul2Exp (BF.fromManExp (z 3, hugeExp), negHugeExp))
    end

  (* ---- 6. BigFloat: BudgetError and all 5 rounding modes on exact ties ---- *)
  fun testBigFloatRoundingModes () =
    let
      val overPrec = BF.maxPrecBits + 1
      val f1_5 = BF.fromManExp (z 3, z ~1)     (* 1.5 *)
      val fNeg1_5 = BF.fromManExp (z ~3, z ~1) (* -1.5 *)
      val f2_5 = BF.fromManExp (z 5, z ~1)     (* 2.5 *)
      val fNeg2_5 = BF.fromManExp (z ~5, z ~1) (* -2.5 *)
      val f3_5 = BF.fromManExp (z 7, z ~1)     (* 3.5 *)
      val fNeg3_5 = BF.fromManExp (z ~7, z ~1) (* -3.5 *)
      (* Big tie: 2^100 + 2^49 rounded to 50 bits: q = 2^50 (even) -> even stays 2^100 *)
      val tieEvenBig = BF.fromIntInf (IntInf.+ (zpow2 100, zpow2 49))
      (* Big tie: 2^100 + 2^50 + 2^49 rounded to 50 bits: q = 2^50 + 1 (odd) -> rounds up to 2^100 + 2^51 *)
      val tieOddBig = BF.fromIntInf (IntInf.+ (IntInf.+ (zpow2 100, zpow2 50), zpow2 49))
    in
      (* BudgetError checks *)
      expectBudgetError ("round-p0", fn () => BF.round (0, BF.ToNearestEven, BF.one));
      expectBudgetError ("round-neg", fn () => BF.round (~5, BF.ToNearestEven, BF.one));
      expectBudgetError ("round-over", fn () => BF.round (overPrec, BF.ToNearestEven, BF.one));
      expectBudgetError ("fromRat-p0", fn () => BF.fromRational (0, BF.ToNearestEven, R.one));
      expectBudgetError ("fromRat-over", fn () => BF.fromRational (overPrec, BF.ToNearestEven, R.one));
      expectBudgetError ("fromStr-p0", fn () => BF.fromString (0, BF.ToNearestEven, "1"));
      expectBudgetError ("add-p0", fn () => BF.add (0, BF.ToNearestEven, BF.one, BF.one));
      expectBudgetError ("sub-over", fn () => BF.sub (overPrec, BF.ToNearestEven, BF.one, BF.one));
      expectBudgetError ("mul-p0", fn () => BF.mul (0, BF.ToNearestEven, BF.one, BF.one));
      expectBudgetError ("div-p0", fn () => BF.divide (0, BF.ToNearestEven, BF.one, BF.one));
      expectBudgetError ("inv-p0", fn () => BF.inv (0, BF.ToNearestEven, BF.one));
      expectBudgetError ("sqr-p0", fn () => BF.sqr (0, BF.ToNearestEven, BF.one));
      expectBudgetError ("sqrt-p0", fn () => BF.sqrt (0, BF.ToNearestEven, BF.one));
      expectBudgetError ("fma-p0", fn () => BF.fma (0, BF.ToNearestEven, BF.one, BF.one, BF.one));

      (* Special values preserved by round *)
      List.app
        (fn (_, m) =>
          (expectBFSame ("round-0", BF.zero, fn () => BF.round (1, m, BF.zero));
           expectBFSame ("round-posInf", BF.posInf, fn () => BF.round (1, m, BF.posInf));
           expectBFSame ("round-negInf", BF.negInf, fn () => BF.round (1, m, BF.negInf));
           Expect.that ("round-nan", BF.isNan (BF.round (1, m, BF.nan)))))
        allModes;

      (* 1.5 at prec=1 (tie between 1 and 2; 2 = 1*2^1 has q=1? Wait: at prec=1, 1 is 1*2^0 (odd) and 2 is 1*2^1 (even at bit 0 = 2)) *)
      expectBFSame ("round-1.5-ne", BF.fromInt 2, fn () => BF.round (1, BF.ToNearestEven, f1_5));
      expectBFSame ("round-1.5-pi", BF.fromInt 2, fn () => BF.round (1, BF.ToPosInf, f1_5));
      expectBFSame ("round-1.5-ni", BF.fromInt 1, fn () => BF.round (1, BF.ToNegInf, f1_5));
      expectBFSame ("round-1.5-tz", BF.fromInt 1, fn () => BF.round (1, BF.ToZero, f1_5));
      expectBFSame ("round-1.5-afz", BF.fromInt 2, fn () => BF.round (1, BF.AwayFromZero, f1_5));

      expectBFSame ("round-neg1.5-ne", BF.fromInt ~2, fn () => BF.round (1, BF.ToNearestEven, fNeg1_5));
      expectBFSame ("round-neg1.5-pi", BF.fromInt ~1, fn () => BF.round (1, BF.ToPosInf, fNeg1_5));
      expectBFSame ("round-neg1.5-ni", BF.fromInt ~2, fn () => BF.round (1, BF.ToNegInf, fNeg1_5));
      expectBFSame ("round-neg1.5-tz", BF.fromInt ~1, fn () => BF.round (1, BF.ToZero, fNeg1_5));
      expectBFSame ("round-neg1.5-afz", BF.fromInt ~2, fn () => BF.round (1, BF.AwayFromZero, fNeg1_5));

      (* 2.5 at prec=2 (tie between 2 and 3; 2 is even) *)
      expectBFSame ("round-2.5-ne", BF.fromInt 2, fn () => BF.round (2, BF.ToNearestEven, f2_5));
      expectBFSame ("round-2.5-pi", BF.fromInt 3, fn () => BF.round (2, BF.ToPosInf, f2_5));
      expectBFSame ("round-2.5-ni", BF.fromInt 2, fn () => BF.round (2, BF.ToNegInf, f2_5));
      expectBFSame ("round-2.5-tz", BF.fromInt 2, fn () => BF.round (2, BF.ToZero, f2_5));
      expectBFSame ("round-2.5-afz", BF.fromInt 3, fn () => BF.round (2, BF.AwayFromZero, f2_5));

      expectBFSame ("round-neg2.5-ne", BF.fromInt ~2, fn () => BF.round (2, BF.ToNearestEven, fNeg2_5));
      expectBFSame ("round-neg2.5-pi", BF.fromInt ~2, fn () => BF.round (2, BF.ToPosInf, fNeg2_5));
      expectBFSame ("round-neg2.5-ni", BF.fromInt ~3, fn () => BF.round (2, BF.ToNegInf, fNeg2_5));
      expectBFSame ("round-neg2.5-tz", BF.fromInt ~2, fn () => BF.round (2, BF.ToZero, fNeg2_5));
      expectBFSame ("round-neg2.5-afz", BF.fromInt ~3, fn () => BF.round (2, BF.AwayFromZero, fNeg2_5));

      (* 3.5 at prec=2 (tie between 3 and 4; 4 is even) *)
      expectBFSame ("round-3.5-ne", BF.fromInt 4, fn () => BF.round (2, BF.ToNearestEven, f3_5));
      expectBFSame ("round-3.5-pi", BF.fromInt 4, fn () => BF.round (2, BF.ToPosInf, f3_5));
      expectBFSame ("round-3.5-ni", BF.fromInt 3, fn () => BF.round (2, BF.ToNegInf, f3_5));
      expectBFSame ("round-3.5-tz", BF.fromInt 3, fn () => BF.round (2, BF.ToZero, f3_5));
      expectBFSame ("round-3.5-afz", BF.fromInt 4, fn () => BF.round (2, BF.AwayFromZero, f3_5));

      expectBFSame ("round-neg3.5-ne", BF.fromInt ~4, fn () => BF.round (2, BF.ToNearestEven, fNeg3_5));
      expectBFSame ("round-neg3.5-pi", BF.fromInt ~3, fn () => BF.round (2, BF.ToPosInf, fNeg3_5));
      expectBFSame ("round-neg3.5-ni", BF.fromInt ~4, fn () => BF.round (2, BF.ToNegInf, fNeg3_5));
      expectBFSame ("round-neg3.5-tz", BF.fromInt ~3, fn () => BF.round (2, BF.ToZero, fNeg3_5));
      expectBFSame ("round-neg3.5-afz", BF.fromInt ~4, fn () => BF.round (2, BF.AwayFromZero, fNeg3_5));

      (* Multi-word big ties at p=50 *)
      expectBFSame ("round-big-tie-even", BF.from2Exp (z 100), fn () => BF.round (50, BF.ToNearestEven, tieEvenBig));
      expectBFSame ("round-big-tie-odd", BF.fromIntInf (IntInf.+ (zpow2 100, zpow2 51)),
                    fn () => BF.round (50, BF.ToNearestEven, tieOddBig))
    end

  (* ---- 7. BigFloat: arithmetic, sticky misaligned add/sub, FMA traps, Newton isqrt, MPFR vectors ---- *)
  fun testBigFloatArithmeticAndMpfr () =
    let
      val eBig = z 100000000
      val eTiny = z ~100000000
      val bigPos = BF.from2Exp eBig
      val bigNeg = BF.neg bigPos
      val tinyPos = BF.from2Exp eTiny
      (* ULP at p=64 for 2^100000000 is 2^(100000000 - 63); half-ULP below 2^100000000 is 2^(100000000 - 64) *)
      val bumpUp = BF.fromIntInf (IntInf.+ (zpow2 63, z 1))
      val expectedBigPlusTiny = BF.mul2Exp (bumpUp, IntInf.- (eBig, z 63))
      val dropDown = BF.fromIntInf (IntInf.- (zpow2 64, z 1))
      val expectedBigMinusTiny = BF.mul2Exp (dropDown, IntInf.- (eBig, z 64))

      (* FMA trap operands *)
      val onePlus2m52 = BF.fromManExp (IntInf.+ (zpow2 52, z 1), z ~52)
      val neg2m53 = BF.fromManExp (z ~1, z ~53)
      val fma3a = BF.fromManExp (z 11, z ~3) (* 1.375 *)
      val fma3b = BF.fromManExp (z 5, z ~2)  (* 1.25 *)
      val fma3c = BF.fromManExp (z ~3, z ~6) (* -3/64 *)

      (* Mul 64-bit operands *)
      val mulA = BF.fromIntInf (IntInf.+ (zpow2 63, z 1))
      val mulB = BF.fromIntInf (IntInf.+ (zpow2 63, z 3))

      (* Exact large square for Newton isqrt *)
      val root500 = IntInf.+ (zpow2 500, z 3)
      val sq500 = IntInf.* (root500, root500)
      val root2000 = IntInf.- (zpow2 2000, z 1)
      val sq2000 = IntInf.* (root2000, root2000)

      fun checkAllModes (label, f, expectedList) =
        ListPair.app
          (fn ((mName, mode), (mStr, expInt)) =>
            expectBFManExp (label ^ "-" ^ mName, zs mStr, z expInt, fn () => f mode))
          (allModes, expectedList)
    in
      (* IEEE-754 special operands *)
      Expect.that ("add-inf-negInf", BF.isNan (BF.add (53, BF.ToNearestEven, BF.posInf, BF.negInf)));
      expectBFSame ("add-inf-inf", BF.posInf, fn () => BF.add (53, BF.ToNearestEven, BF.posInf, BF.posInf));
      expectBFSame ("sub-inf-negInf", BF.posInf, fn () => BF.sub (53, BF.ToNearestEven, BF.posInf, BF.negInf));
      Expect.that ("sub-inf-inf", BF.isNan (BF.sub (53, BF.ToNearestEven, BF.posInf, BF.posInf)));
      Expect.that ("mul-0-inf", BF.isNan (BF.mul (53, BF.ToNearestEven, BF.zero, BF.posInf)));
      expectBFSame ("mul-posInf-negInf", BF.negInf, fn () => BF.mul (53, BF.ToNearestEven, BF.posInf, BF.negInf));
      expectBFSame ("div-1-0", BF.posInf, fn () => BF.divide (53, BF.ToNearestEven, BF.one, BF.zero));
      expectBFSame ("div-neg1-0", BF.negInf, fn () => BF.divide (53, BF.ToNearestEven, BF.negOne, BF.zero));
      Expect.that ("div-0-0", BF.isNan (BF.divide (53, BF.ToNearestEven, BF.zero, BF.zero)));
      Expect.that ("div-inf-inf", BF.isNan (BF.divide (53, BF.ToNearestEven, BF.posInf, BF.posInf)));
      expectBFSame ("div-1-posInf", BF.zero, fn () => BF.divide (53, BF.ToNearestEven, BF.one, BF.posInf));
      expectBFSame ("inv-0", BF.posInf, fn () => BF.inv (53, BF.ToNearestEven, BF.zero));
      expectBFSame ("inv-posInf", BF.zero, fn () => BF.inv (53, BF.ToNearestEven, BF.posInf));
      expectBFSame ("inv-negInf", BF.zero, fn () => BF.inv (53, BF.ToNearestEven, BF.negInf));
      expectBFSame ("sqrt-0", BF.zero, fn () => BF.sqrt (53, BF.ToNearestEven, BF.zero));
      expectBFSame ("sqrt-posInf", BF.posInf, fn () => BF.sqrt (53, BF.ToNearestEven, BF.posInf));
      Expect.that ("sqrt-neg1", BF.isNan (BF.sqrt (53, BF.ToNearestEven, BF.negOne)));
      Expect.that ("sqrt-negInf", BF.isNan (BF.sqrt (53, BF.ToNearestEven, BF.negInf)));
      Expect.that ("fma-0-inf-1", BF.isNan (BF.fma (53, BF.ToNearestEven, BF.zero, BF.posInf, BF.one)));
      expectBFSame ("fma-1-1-posInf", BF.posInf, fn () => BF.fma (53, BF.ToNearestEven, BF.one, BF.one, BF.posInf));
      Expect.that ("fma-posInf-1-negInf", BF.isNan (BF.fma (53, BF.ToNearestEven, BF.posInf, BF.one, BF.negInf)));

      (* Sticky-bit misaligned add/sub across 200 million bits of exponent gap *)
      expectBFSame ("sticky-add-ne", bigPos, fn () => BF.add (64, BF.ToNearestEven, bigPos, tinyPos));
      expectBFSame ("sticky-add-pi", expectedBigPlusTiny, fn () => BF.add (64, BF.ToPosInf, bigPos, tinyPos));
      expectBFSame ("sticky-add-ni", bigPos, fn () => BF.add (64, BF.ToNegInf, bigPos, tinyPos));
      expectBFSame ("sticky-add-tz", bigPos, fn () => BF.add (64, BF.ToZero, bigPos, tinyPos));
      expectBFSame ("sticky-add-afz", expectedBigPlusTiny, fn () => BF.add (64, BF.AwayFromZero, bigPos, tinyPos));

      expectBFSame ("sticky-sub-ne", bigPos, fn () => BF.sub (64, BF.ToNearestEven, bigPos, tinyPos));
      expectBFSame ("sticky-sub-pi", bigPos, fn () => BF.sub (64, BF.ToPosInf, bigPos, tinyPos));
      expectBFSame ("sticky-sub-ni", expectedBigMinusTiny, fn () => BF.sub (64, BF.ToNegInf, bigPos, tinyPos));
      expectBFSame ("sticky-sub-tz", expectedBigMinusTiny, fn () => BF.sub (64, BF.ToZero, bigPos, tinyPos));
      expectBFSame ("sticky-sub-afz", bigPos, fn () => BF.sub (64, BF.AwayFromZero, bigPos, tinyPos));

      expectBFSame ("sticky-neg-add-pi", BF.neg expectedBigMinusTiny, fn () => BF.add (64, BF.ToPosInf, bigNeg, tinyPos));
      expectBFSame ("sticky-neg-add-ni", bigNeg, fn () => BF.add (64, BF.ToNegInf, bigNeg, tinyPos));
      expectBFSame ("sticky-neg-sub-ni", BF.neg expectedBigPlusTiny, fn () => BF.sub (64, BF.ToNegInf, bigNeg, tinyPos));
      expectBFSame ("sticky-neg-sub-tz", bigNeg, fn () => BF.sub (64, BF.ToZero, bigNeg, tinyPos));

      (* Exact cancellation in add/sub *)
      expectBFSame ("cancel-sub", BF.from2Exp (z ~100),
        fn () => BF.sub (53, BF.ToNearestEven,
                         BF.add (200, BF.ToNearestEven, BF.one, BF.from2Exp (z ~100)),
                         BF.one));

      (* MPFR 4.2.1 bit-for-bit vectors: sqrt(2) across precisions 24, 53, 64, 128, 256, 512 *)
      checkAllModes ("mpfr-sqrt2-p24", fn m => BF.sqrt (24, m, BF.fromInt 2),
        [("11863283", ~23), ("2965821", ~21), ("11863283", ~23), ("11863283", ~23), ("2965821", ~21)]);
      checkAllModes ("mpfr-sqrt2-p53", fn m => BF.sqrt (53, m, BF.fromInt 2),
        [("6369051672525773", ~52), ("6369051672525773", ~52), ("1592262918131443", ~50),
         ("1592262918131443", ~50), ("6369051672525773", ~52)]);
      checkAllModes ("mpfr-sqrt2-p64", fn m => BF.sqrt (64, m, BF.fromInt 2),
        [("3260954456333195553", ~61), ("13043817825332782213", ~63), ("3260954456333195553", ~61),
         ("3260954456333195553", ~61), ("13043817825332782213", ~63)]);
      checkAllModes ("mpfr-sqrt2-p128", fn m => BF.sqrt (128, m, BF.fromInt 2),
        [("240615969168004511545033772477625056927", ~127),
         ("7519249036500140985782305389925783029", ~122),
         ("240615969168004511545033772477625056927", ~127),
         ("240615969168004511545033772477625056927", ~127),
         ("7519249036500140985782305389925783029", ~122)]);
      checkAllModes ("mpfr-sqrt2-p256", fn m => BF.sqrt (256, m, BF.fromInt 2),
        [("81877371507464127617551201542979628307507432471243237061821853600756754782485", ~255),
         ("40938685753732063808775600771489814153753716235621618530910926800378377391243", ~254),
         ("81877371507464127617551201542979628307507432471243237061821853600756754782485", ~255),
         ("81877371507464127617551201542979628307507432471243237061821853600756754782485", ~255),
         ("40938685753732063808775600771489814153753716235621618530910926800378377391243", ~254)]);
      checkAllModes ("mpfr-sqrt2-p512", fn m => BF.sqrt (512, m, BF.fromInt 2),
        [("9480751908109176726832526455652159260084541744031329863792443335050652303478140824795455728407420733006933090614179782624068317238241310650437075740534633", ~511),
         ("9480751908109176726832526455652159260084541744031329863792443335050652303478140824795455728407420733006933090614179782624068317238241310650437075740534633", ~511),
         ("1185093988513647090854065806956519907510567718003916232974055416881331537934767603099431966050927591625866636326772472828008539654780163831304634467566829", ~508),
         ("1185093988513647090854065806956519907510567718003916232974055416881331537934767603099431966050927591625866636326772472828008539654780163831304634467566829", ~508),
         ("9480751908109176726832526455652159260084541744031329863792443335050652303478140824795455728407420733006933090614179782624068317238241310650437075740534633", ~511)]);

      (* Newton isqrt exactness on large squares *)
      expectBFSame ("isqrt-exact-sq500", BF.fromIntInf root500, fn () => BF.sqrt (1024, BF.ToNearestEven, BF.fromIntInf sq500));
      expectBFSame ("isqrt-exact-sq2000", BF.fromIntInf root2000, fn () => BF.sqrt (4096, BF.ToNearestEven, BF.fromIntInf sq2000));
      expectBFSame ("isqrt-exact-4p500", BF.from2Exp (z 500), fn () => BF.sqrt (64, BF.ToNearestEven, BF.from2Exp (z 1000)));
      expectBFSame ("isqrt-exact-4p-500", BF.from2Exp (z ~500), fn () => BF.sqrt (64, BF.ToNearestEven, BF.from2Exp (z ~1000)));

      (* MPFR 4.2.1 division / inv vectors: 1/3, -1/7, 22/7 *)
      checkAllModes ("mpfr-inv3-p24", fn m => BF.inv (24, m, BF.fromInt 3),
        [("11184811", ~25), ("11184811", ~25), ("5592405", ~24), ("5592405", ~24), ("11184811", ~25)]);
      checkAllModes ("mpfr-div1_3-p53", fn m => BF.divide (53, m, BF.one, BF.fromInt 3),
        [("6004799503160661", ~54), ("3002399751580331", ~53), ("6004799503160661", ~54),
         ("6004799503160661", ~54), ("3002399751580331", ~53)]);
      checkAllModes ("mpfr-div-1_7-p53", fn m => BF.divide (53, m, BF.negOne, BF.fromInt 7),
        [("~2573485501354569", ~54), ("~2573485501354569", ~54), ("~5146971002709139", ~55),
         ("~2573485501354569", ~54), ("~5146971002709139", ~55)]);
      checkAllModes ("mpfr-div22_7-p53", fn m => BF.divide (53, m, BF.fromInt 22, BF.fromInt 7),
        [("7077085128725065", ~51), ("3538542564362533", ~50), ("7077085128725065", ~51),
         ("7077085128725065", ~51), ("3538542564362533", ~50)]);

      (* MPFR 4.2.1 multiplication vectors *)
      checkAllModes ("mpfr-mul64-pos", fn m => BF.mul (64, m, mulA, mulB),
        [("2305843009213693953", 65), ("9223372036854775813", 63), ("2305843009213693953", 65),
         ("2305843009213693953", 65), ("9223372036854775813", 63)]);
      checkAllModes ("mpfr-mul64-neg", fn m => BF.mul (64, m, BF.neg mulA, mulB),
        [("~2305843009213693953", 65), ("~2305843009213693953", 65), ("~9223372036854775813", 63),
         ("~2305843009213693953", 65), ("~9223372036854775813", 63)]);
      expectBFSame ("sqr-exact", BF.fromIntInf (IntInf.* (IntInf.+ (zpow2 63, z 1), IntInf.+ (zpow2 63, z 1))),
                    fn () => BF.sqr (200, BF.ToNearestEven, mulA));

      (* MPFR 4.2.1 FMA double-rounding traps *)
      checkAllModes ("mpfr-fma1", fn m => BF.fma (53, m, onePlus2m52, onePlus2m52, neg2m53),
        [("2251799813685249", ~51), ("2251799813685249", ~51), ("4503599627370497", ~52),
         ("4503599627370497", ~52), ("2251799813685249", ~51)]);
      checkAllModes ("mpfr-fma2", fn m => BF.fma (53, m, onePlus2m52, onePlus2m52, BF.negOne),
        [("1", ~51), ("4503599627370497", ~103), ("1", ~51), ("1", ~51), ("4503599627370497", ~103)]);
      checkAllModes ("mpfr-fma3-trap", fn m => BF.fma (4, m, fma3a, fma3b, fma3c),
        [("13", ~3), ("7", ~2), ("13", ~3), ("13", ~3), ("7", ~2)])
    end

  (* ---- 8. BigFloat: integral rounding, Rational/Real round-trips, decimal/hex codecs, pretty ---- *)
  fun testBigFloatConversionsAndCodecs () =
    let
      val half = BF.fromManExp (z 1, z ~1)
      val negHalf = BF.fromManExp (z ~1, z ~1)
      val f1_5 = BF.fromManExp (z 3, z ~1)
      val f2_5 = BF.fromManExp (z 5, z ~1)
      val tiny = BF.from2Exp (z ~200)
      val negTiny = BF.neg tiny
      val hugeHalf = BF.add (300, BF.ToNearestEven, BF.from2Exp (z 200), half)

      val realCases =
        [0.0, ~0.0, 1.0, ~1.0, 0.5, ~3.75, 0.1, ~0.3, 3.141592653589793,
         Real.minPos, Real.~ Real.minPos,
         Real.minNormalPos, Real.~ Real.minNormalPos,
         Real.maxFinite, Real.~ Real.maxFinite,
         Real.fromManExp {man = 0.75, exp = ~1040}]

      val overflowPos = BF.from2Exp (z 1024)
      val overflowNeg = BF.neg overflowPos
      val halfMinPos = BF.from2Exp (z ~1075)
      val negHalfMinPos = BF.neg halfMinPos
      val threeHalfMinPos = BF.fromManExp (z 3, z ~1075)

      fun checkAllModes (label, f, expectedList) =
        ListPair.app
          (fn ((mName, mode), (mStr, expInt)) =>
            expectBFManExp (label ^ "-" ^ mName, zs mStr, z expInt, fn () => f mode))
          (allModes, expectedList)

      fun checkRatNear (label, mode, exact : R.t, sigDigits : int, bf : BF.t) =
        let
          val s = BF.toDecimalString (sigDigits, mode, bf)
          val parsed =
            case BF.fromString (512, BF.ToNearestEven, s) of
              SOME v => v
            | NONE => Expect.fail (label ^ ": toDecimalString produced unparseable " ^ s)
          val rp = Option.valOf (BF.toRational parsed)
        in
          case mode of
            BF.ToPosInf => Expect.that (label ^ "-pi", R.<= (exact, rp))
          | BF.ToNegInf => Expect.that (label ^ "-ni", R.<= (rp, exact))
          | BF.ToZero => Expect.that (label ^ "-tz", R.<= (R.abs rp, R.abs exact))
          | BF.AwayFromZero => Expect.that (label ^ "-afz", R.<= (R.abs exact, R.abs rp))
          | BF.ToNearestEven => Expect.that (label ^ "-ne-finite", BF.isFinite parsed)
        end
    in
      (* floor, ceil, trunc, roundInt *)
      Expect.eq IntInf.toString ("floor-0", z 0, fn () => BF.floor BF.zero);
      Expect.eq IntInf.toString ("floor-tiny", z 0, fn () => BF.floor tiny);
      Expect.eq IntInf.toString ("floor-negTiny", z ~1, fn () => BF.floor negTiny);
      Expect.eq IntInf.toString ("ceil-tiny", z 1, fn () => BF.ceil tiny);
      Expect.eq IntInf.toString ("ceil-negTiny", z 0, fn () => BF.ceil negTiny);
      Expect.eq IntInf.toString ("trunc-neg1.5", z ~1, fn () => BF.trunc (BF.neg f1_5));
      Expect.eq IntInf.toString ("roundInt-0.5", z 0, fn () => BF.roundInt half);
      Expect.eq IntInf.toString ("roundInt-neg0.5", z 0, fn () => BF.roundInt negHalf);
      Expect.eq IntInf.toString ("roundInt-1.5", z 2, fn () => BF.roundInt f1_5);
      Expect.eq IntInf.toString ("roundInt-neg1.5", z ~2, fn () => BF.roundInt (BF.neg f1_5));
      Expect.eq IntInf.toString ("roundInt-2.5", z 2, fn () => BF.roundInt f2_5);
      Expect.eq IntInf.toString ("roundInt-hugeHalf", zpow2 200, fn () => BF.roundInt hugeHalf);
      expectDomain ("floor-posInf", fn () => BF.floor BF.posInf);
      expectDomain ("ceil-negInf", fn () => BF.ceil BF.negInf);
      expectDomain ("trunc-nan", fn () => BF.trunc BF.nan);
      expectDomain ("roundInt-nan", fn () => BF.roundInt BF.nan);

      (* toRational / fromRational *)
      Expect.eq (fn x => case x of NONE => "NONE" | SOME r => R.toString r)
        ("toRat-zero", SOME R.zero, fn () => BF.toRational BF.zero);
      Expect.eq (fn x => case x of NONE => "NONE" | SOME r => R.toString r)
        ("toRat-3/8", SOME (q (3, 8)), fn () => BF.toRational (BF.fromManExp (z 3, z ~3)));
      Expect.that ("toRat-posInf", not (Option.isSome (BF.toRational BF.posInf)));
      Expect.that ("toRat-negInf", not (Option.isSome (BF.toRational BF.negInf)));
      Expect.that ("toRat-nan", not (Option.isSome (BF.toRational BF.nan)));
      checkAllModes ("fromRat-1/3-p53", fn m => BF.fromRational (53, m, q (1, 3)),
        [("6004799503160661", ~54), ("3002399751580331", ~53), ("6004799503160661", ~54),
         ("6004799503160661", ~54), ("3002399751580331", ~53)]);

      (* Real.real lossless round-trips & edge rounding *)
      expectBFSame ("fromRealExact-0", BF.zero, fn () => BF.fromRealExact 0.0);
      expectBFSame ("fromRealExact-neg0", BF.zero, fn () => BF.fromRealExact ~0.0);
      expectBFSame ("fromRealExact-posInf", BF.posInf, fn () => BF.fromRealExact Real.posInf);
      expectBFSame ("fromRealExact-negInf", BF.negInf, fn () => BF.fromRealExact Real.negInf);
      Expect.that ("fromRealExact-nan", BF.isNan (BF.fromRealExact (0.0 / 0.0)));
      List.app
        (fn x =>
          let
            val bf = BF.fromRealExact x
          in
            Expect.equal (Real.==, Real.toString) ("real-roundtrip-" ^ Real.toString x, x,
              fn () => BF.toReal (BF.ToNearestEven, bf))
          end)
        realCases;
      Expect.that ("toReal-nan", Real.isNan (BF.toReal (BF.ToNearestEven, BF.nan)));
      Expect.equal (Real.==, Real.toString) ("toReal-posInf", Real.posInf, fn () => BF.toReal (BF.ToZero, BF.posInf));
      Expect.equal (Real.==, Real.toString) ("toReal-negInf", Real.negInf, fn () => BF.toReal (BF.ToZero, BF.negInf));
      Expect.equal (Real.==, Real.toString) ("toReal-ovf-pos-ne", Real.posInf, fn () => BF.toReal (BF.ToNearestEven, overflowPos));
      Expect.equal (Real.==, Real.toString) ("toReal-ovf-pos-tz", Real.maxFinite, fn () => BF.toReal (BF.ToZero, overflowPos));
      Expect.equal (Real.==, Real.toString) ("toReal-ovf-pos-ni", Real.maxFinite, fn () => BF.toReal (BF.ToNegInf, overflowPos));
      Expect.equal (Real.==, Real.toString) ("toReal-ovf-neg-pi", Real.~ Real.maxFinite, fn () => BF.toReal (BF.ToPosInf, overflowNeg));
      Expect.equal (Real.==, Real.toString) ("toReal-ovf-neg-ni", Real.negInf, fn () => BF.toReal (BF.ToNegInf, overflowNeg));
      Expect.equal (Real.==, Real.toString) ("toReal-unf-half-ne", 0.0, fn () => BF.toReal (BF.ToNearestEven, halfMinPos));
      Expect.equal (Real.==, Real.toString) ("toReal-unf-half-pi", Real.minPos, fn () => BF.toReal (BF.ToPosInf, halfMinPos));
      Expect.equal (Real.==, Real.toString) ("toReal-unf-half-afz", Real.minPos, fn () => BF.toReal (BF.AwayFromZero, halfMinPos));
      Expect.equal (Real.==, Real.toString) ("toReal-unf-negHalf-ni", Real.~ Real.minPos, fn () => BF.toReal (BF.ToNegInf, negHalfMinPos));
      Expect.equal (Real.==, Real.toString) ("toReal-unf-3half-ne", 2.0 * Real.minPos, fn () => BF.toReal (BF.ToNearestEven, threeHalfMinPos));

      (* fromString: MPFR decimal vectors, hex floats, special values, malformed & exponent bombs *)
      checkAllModes ("mpfr-fromStr-0.1-p53", fn m => Option.valOf (BF.fromString (53, m, "0.1")),
        [("3602879701896397", ~55), ("3602879701896397", ~55), ("7205759403792793", ~56),
         ("7205759403792793", ~56), ("3602879701896397", ~55)]);
      checkAllModes ("mpfr-fromStr-neg1e-20-p64", fn m => Option.valOf (BF.fromString (64, m, "-1e-20")),
        [("~13611294676837538539", ~130), ("~6805647338418769269", ~129), ("~13611294676837538539", ~130),
         ("~6805647338418769269", ~129), ("~13611294676837538539", ~130)]);
      checkAllModes ("mpfr-fromStr-bigdec-p128",
        fn m => Option.valOf (BF.fromString (128, m, "123456789012345678901234567890.987654321")),
        [("16570089727412400972741240097390114639", ~27),
         ("265121435638598415563859841558241834225", ~31),
         ("16570089727412400972741240097390114639", ~27),
         ("16570089727412400972741240097390114639", ~27),
         ("265121435638598415563859841558241834225", ~31)]);
      expectBFSame ("fromStr-hex-pos", BF.fromInt 3, fn () => Option.valOf (BF.fromString (64, BF.ToNearestEven, "0x1.8p+1")));
      expectBFSame ("fromStr-hex-neg", BF.fromManExp (z ~31, z ~14), fn () => Option.valOf (BF.fromString (64, BF.ToNearestEven, "-0x1.fp-10")));
      expectBFSame ("fromStr-0", BF.zero, fn () => Option.valOf (BF.fromString (64, BF.ToNearestEven, "0")));
      expectBFSame ("fromStr-inf", BF.posInf, fn () => Option.valOf (BF.fromString (64, BF.ToNearestEven, "inf")));
      expectBFSame ("fromStr-negInf", BF.negInf, fn () => Option.valOf (BF.fromString (64, BF.ToNearestEven, "-inf")));
      Expect.that ("fromStr-nan", BF.isNan (Option.valOf (BF.fromString (64, BF.ToNearestEven, "nan"))));

      List.app
        (fn bad => Expect.that ("fromStr-bad-" ^ bad, not (Option.isSome (BF.fromString (64, BF.ToNearestEven, bad)))))
        ["", "abc", "1.2.3", "1e", "0x", "1e10000000000", "1e-10000000000", "0x1p10000000000"];

      (* toDecimalString & toHexString *)
      Expect.eq (fn s => s) ("toDec-neg42", "-42", fn () => BF.toDecimalString (6, BF.ToNearestEven, BF.fromInt ~42));
      Expect.eq (fn s => s) ("toDec-0", "0", fn () => BF.toDecimalString (6, BF.ToNearestEven, BF.zero));
      Expect.that ("toDec-posInf", String.isSubstring "inf" (BF.toDecimalString (6, BF.ToNearestEven, BF.posInf)));
      Expect.that ("toDec-negInf", String.isSubstring "-inf" (BF.toDecimalString (6, BF.ToNearestEven, BF.negInf)));
      Expect.that ("toDec-nan", String.isSubstring "nan" (BF.toDecimalString (6, BF.ToNearestEven, BF.nan)));

      (* Exact tie-to-even at 1.25 -> 1.2 (2 sigDigits) and -1.25 -> -1.2 *)
      let
        val bf1_25 = BF.fromManExp (z 5, z ~2)
        val bfNeg1_25 = BF.neg bf1_25
        val sPosNe = BF.toDecimalString (2, BF.ToNearestEven, bf1_25)
        val sNegNe = BF.toDecimalString (2, BF.ToNearestEven, bfNeg1_25)
      in
        expectBFSame ("toDec-1.25-tie-even",
          Option.valOf (BF.fromString (128, BF.ToNearestEven, "1.2")),
          fn () => Option.valOf (BF.fromString (128, BF.ToNearestEven, sPosNe)));
        expectBFSame ("toDec-neg1.25-tie-even",
          Option.valOf (BF.fromString (128, BF.ToNearestEven, "-1.2")),
          fn () => Option.valOf (BF.fromString (128, BF.ToNearestEven, sNegNe)));
        List.app
          (fn (_, mode) =>
            (checkRatNear ("toDec-1.25", mode, q (5, 4), 2, bf1_25);
             checkRatNear ("toDec-neg1.25", mode, q (~5, 4), 2, bfNeg1_25);
             checkRatNear ("toDec-1/3", mode, Option.valOf (BF.toRational (BF.fromRational (128, BF.ToNearestEven, q (1, 3)))),
                           10, BF.fromRational (128, BF.ToNearestEven, q (1, 3)))))
          allModes
      end;

      (* toHexString lossless round-trip *)
      List.app
        (fn x =>
          let
            val h = BF.toHexString x
          in
            expectBFSame ("toHex-roundtrip-" ^ h, x,
              fn () => Option.valOf (BF.fromString (256, BF.ToNearestEven, h)))
          end)
        [BF.zero, BF.one, BF.negOne, BF.posInf, BF.negInf, BF.nan,
         BF.fromManExp (z 3, z ~4),
         BF.fromIntInf (IntInf.+ (zpow2 100, z 12345)),
         BF.fromManExp (z ~3, z ~1000),
         BF.fromRealExact Real.minPos,
         BF.fromRealExact Real.maxFinite];

      (* pretty renders cleanly *)
      List.app
        (fn x =>
          let
            val buf = ref ""
            val () = Compiler.prettyPrint (fn s => buf := !buf ^ s, 80) (BF.pretty (10, x))
          in
            Expect.that ("pretty-nonempty", size (!buf) > 0)
          end)
        [BF.zero, BF.fromInt ~42, BF.posInf, BF.negInf, BF.nan, BF.from2Exp (z 100)]
    end

  (* ---- 9. Audit regressions: Mag.toString upward rounding & BigFloat huge-exp/hex ---- *)
  fun testAuditRegressions () =
    let
      val e10_20 = IntInf.pow (z 10, 20)
      val e2_100 = zpow2 100
      val m1000Plus = M.add (M.fromInt 1000, M.from2Exp (z ~20))
      val m1Plus = M.add (M.one, M.from2Exp (z ~28))
      val mCheckList =
        [M.one, M.fromInt 1000, m1000Plus, m1Plus,
         M.add (M.fromInt 10000, M.from2Exp (z ~15)),
         M.inv (M.fromInt 1000),
         M.from2Exp (z ~500),
         M.from2Exp (z 500)]
      val zeros4000 = String.implode (List.tabulate (4000, fn _ => #"0"))
      val bigHex = "0x1" ^ zeros4000 ^ "p0"
      val fracHex = "0x0." ^ zeros4000 ^ "1p0"
      val tinyDec = "0." ^ zeros4000 ^ "1"
    in
      (* Mag.toString exactness & strict upward rounding *)
      Expect.eq (fn s => s) ("mag-toString-1", "1", fn () => M.toString M.one);
      Expect.eq (fn s => s) ("mag-toString-1000", "1000", fn () => M.toString (M.fromInt 1000));
      Expect.eq (fn s => s) ("mag-toString-1000+eps-up", "1001", fn () => M.toString m1000Plus);
      Expect.eq (fn s => s) ("mag-toString-1+eps-up", "1.001", fn () => M.toString m1Plus);
      List.app
        (fn r =>
          let
            val s = M.toString r
            val exactBf =
              case M.toManExp r of
                SOME {man, exp} => BF.fromManExp (z man, IntInf.- (exp, z 30))
              | NONE => BF.zero
          in
            case BF.fromString (128, BF.ToNegInf, s) of
              SOME parsedLo => Expect.that ("mag-toString-ge-exact-" ^ s, BF.ge (parsedLo, exactBf))
            | NONE => Expect.fail ("mag-toString unparseable: " ^ s)
          end)
        mCheckList;
      Expect.eq (fn s => s) ("mag-toString-2p(10^20)", "2.366e30102999566398119521",
        fn () => M.toString (M.from2Exp e10_20));
      Expect.eq (fn s => s) ("mag-toString-2p(-10^20)", "4.228e-30102999566398119522",
        fn () => M.toString (M.from2Exp (IntInf.~ e10_20)));
      Expect.eq (fn s => s) ("mag-toString-2p(2^100)", "2.286e381600854690147056244358827360",
        fn () => M.toString (M.from2Exp e2_100));
      Expect.eq (fn s => s) ("mag-toString-2p(-2^100)", "4.376e-381600854690147056244358827361",
        fn () => M.toString (M.from2Exp (IntInf.~ e2_100)));

      (* BigFloat.fromString O(n log n) hex & leading-zero decimal *)
      expectBFSame ("fromStr-hex-4000-zeros", BF.from2Exp (z 16000),
        fn () => Option.valOf (BF.fromString (64, BF.ToNearestEven, bigHex)));
      expectBFSame ("fromStr-hex-frac-4000-zeros", BF.from2Exp (z ~16004),
        fn () => Option.valOf (BF.fromString (64, BF.ToNearestEven, fracHex)));
      (case (BF.fromString (64, BF.ToNegInf, tinyDec), BF.fromString (64, BF.ToPosInf, tinyDec)) of
         (SOME lo, SOME hi) =>
           Expect.that ("fromStr-tinyDec-bracket",
             BF.isFinite lo andalso BF.isFinite hi andalso BF.gt (lo, BF.zero) andalso BF.le (lo, hi))
       | _ => Expect.fail "fromStr-tinyDec should parse");

      (* BigFloat.toDecimalString huge-exponent 128-bit & directed rounding *)
      Expect.eq (fn s => s) ("toDec-2p(10^20)-nearest", "2.36531765e30102999566398119521",
        fn () => BF.toDecimalString (9, BF.ToNearestEven, BF.from2Exp e10_20));
      Expect.eq (fn s => s) ("toDec-2p(10^20)-zero", "2.36531764e30102999566398119521",
        fn () => BF.toDecimalString (9, BF.ToZero, BF.from2Exp e10_20));
      Expect.eq (fn s => s) ("toDec-2p(10^20)-posInf", "2.36531765e30102999566398119521",
        fn () => BF.toDecimalString (9, BF.ToPosInf, BF.from2Exp e10_20));
      Expect.eq (fn s => s) ("toDec-neg2p(10^20)-posInf", "-2.36531764e30102999566398119521",
        fn () => BF.toDecimalString (9, BF.ToPosInf, BF.neg (BF.from2Exp e10_20)));
      Expect.eq (fn s => s) ("toDec-neg2p(10^20)-negInf", "-2.36531765e30102999566398119521",
        fn () => BF.toDecimalString (9, BF.ToNegInf, BF.neg (BF.from2Exp e10_20)));
      Expect.eq (fn s => s) ("toDec-2p(-10^20)-nearest", "4.22776197e-30102999566398119522",
        fn () => BF.toDecimalString (9, BF.ToNearestEven, BF.from2Exp (IntInf.~ e10_20)))
    end

  val tests =
    Test.describe "realinf/mag_bigfloat"
      [Test.it "mag/basics" testMagBasics,
       Test.it "mag/order-and-real" testMagOrderAndReal,
       Test.it "mag/arithmetic" testMagArithmetic,
       Test.it "mag/transcendental" testMagTranscendental,
       Test.it "bigfloat/basics" testBigFloatBasics,
       Test.it "bigfloat/rounding-modes" testBigFloatRoundingModes,
       Test.it "bigfloat/arithmetic-and-mpfr" testBigFloatArithmeticAndMpfr,
       Test.it "bigfloat/conversions-and-codecs" testBigFloatConversionsAndCodecs,
       Test.it "audit/regressions" testAuditRegressions]
end

structure MagBigFloatTestMain = Main (struct val name = "realinf/mag_bigfloat" val tests = MagBigFloatTest.tests end)
val () = MagBigFloatTestMain.main ()
