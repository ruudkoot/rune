(* libraries: test/unit *)
(* Unit tests for lib/rational: canonicalization, arithmetic, ordering,
   rounding modes, exact binary64 conversions, rationalization, and parsing. *)
structure RationalTest =
struct
  structure R = Rational

  fun z n = IntInf.fromInt n
  fun q (p, d) = R.make (z p, z d)

  fun testCanonical () =
    (Expect.eq R.toString ("zero", R.zero, fn () => q (0, 7));
     Expect.eq R.toString ("zero-neg-den", R.zero, fn () => q (0, ~5));
     Expect.eq IntInf.toString ("zero-num", z 0, fn () => R.num R.zero);
     Expect.eq IntInf.toString ("zero-den", z 1, fn () => R.den R.zero);
     Expect.eq R.toString ("reduce-pos", q (3, 4), fn () => q (18, 24));
     Expect.eq R.toString ("reduce-neg-den", q (~3, 2), fn () => q (6, ~4));
     Expect.eq R.toString ("reduce-both-neg", q (3, 2), fn () => q (~6, ~4));
     Expect.eq IntInf.toString ("num-neg", z ~3, fn () => R.num (q (6, ~4)));
     Expect.eq IntInf.toString ("den-pos", z 2, fn () => R.den (q (6, ~4)));
     Expect.that ("isInt-true", R.isInt (q (12, 4)));
     Expect.that ("isInt-false", not (R.isInt (q (12, 5))));
     Expect.that ("isZero-true", R.isZero (q (0, 99)));
     Expect.that ("isZero-false", not (R.isZero (q (~1, 99))));
     Expect.eq Int.toString ("sign-neg", ~1, fn () => R.sign (q (~1, 100)));
     Expect.eq Int.toString ("sign-zero", 0, fn () => R.sign R.zero);
     Expect.eq Int.toString ("sign-pos", 1, fn () => R.sign (q (1, 100)));
     Expect.raises ("make-div-zero", fn R.DivByZero => true | _ => false, fn () => q (1, 0));
     Expect.raises ("make-0-0", fn R.DivByZero => true | _ => false, fn () => q (0, 0)))

  fun testArithmetic () =
    (Expect.eq R.toString ("add-basic", q (5, 6), fn () => R.+ (q (1, 2), q (1, 3)));
     Expect.eq R.toString ("add-cancel", R.zero, fn () => R.+ (q (7, 12), q (~7, 12)));
     Expect.eq R.toString ("add-common-factor", q (7, 12), fn () => R.+ (q (1, 4), q (1, 3)));
     Expect.eq R.toString ("add-reduce-g", q (1, 2), fn () => R.+ (q (1, 6), q (1, 3)));
     Expect.eq R.toString ("add-int-frac", q (11, 3), fn () => R.+ (R.fromInt 3, q (2, 3)));
     Expect.eq R.toString ("add-frac-int", q (~7, 3), fn () => R.+ (q (2, 3), R.fromInt ~3));
     Expect.eq R.toString ("add-int-int-cancel", R.zero, fn () => R.+ (R.fromInt 5, R.fromInt ~5));
     Expect.eq R.toString ("sub-basic", q (1, 6), fn () => R.- (q (1, 2), q (1, 3)));
     Expect.eq R.toString ("mul-basic", q (3, 2), fn () => R.* (q (2, 3), q (9, 4)));
     Expect.eq R.toString ("mul-int-frac-reduce", q (3, 2), fn () => R.* (R.fromInt 6, q (1, 4)));
     Expect.eq R.toString ("mul-frac-int-reduce", q (~3, 2), fn () => R.* (q (1, 4), R.fromInt ~6));
     Expect.eq R.toString ("mul-int-frac-coprime", q (10, 7), fn () => R.* (R.fromInt 5, q (2, 7)));
     Expect.eq R.toString ("mul-zero", R.zero, fn () => R.* (q (5, 7), R.zero));
     Expect.eq R.toString ("div-basic", q (3, 2), fn () => R./ (q (2, 3), q (4, 9)));
     Expect.raises ("div-by-zero", fn R.DivByZero => true | _ => false, fn () => R./ (R.one, R.zero));
     Expect.raises ("div-zero-by-zero", fn R.DivByZero => true | _ => false, fn () => R./ (R.zero, R.zero));
     Expect.eq R.toString ("neg", q (~3, 5), fn () => R.~ (q (3, 5)));
     Expect.eq R.toString ("abs-neg", q (3, 5), fn () => R.abs (q (~3, 5)));
     Expect.eq R.toString ("abs-pos", q (3, 5), fn () => R.abs (q (3, 5)));
     Expect.eq R.toString ("inv-pos", q (5, 3), fn () => R.inv (q (3, 5)));
     Expect.eq R.toString ("inv-neg", q (~5, 3), fn () => R.inv (q (~3, 5)));
     Expect.raises ("inv-zero", fn R.DivByZero => true | _ => false, fn () => R.inv R.zero);
     Expect.eq R.toString ("pow-0", R.one, fn () => R.pow (q (5, 7), 0));
     Expect.eq R.toString ("pow-0-0", R.one, fn () => R.pow (R.zero, 0));
     Expect.eq R.toString ("pow-0-pos", R.zero, fn () => R.pow (R.zero, 5));
     Expect.raises ("pow-0-neg", fn R.DivByZero => true | _ => false, fn () => R.pow (R.zero, ~1));
     Expect.eq R.toString ("pow-1", q (~2, 3), fn () => R.pow (q (~2, 3), 1));
     Expect.eq R.toString ("pow-neg1", q (~3, 2), fn () => R.pow (q (~2, 3), ~1));
     Expect.eq R.toString ("pow-unit-num", q (1, 8), fn () => R.pow (q (1, 2), 3));
     Expect.eq R.toString ("pow-neg-unit-num-odd", q (~1, 8), fn () => R.pow (q (~1, 2), 3));
     Expect.eq R.toString ("pow-neg-unit-num-even", q (1, 16), fn () => R.pow (q (~1, 2), 4));
     Expect.eq R.toString ("pow-int-neg-exp", q (1, 8), fn () => R.pow (R.fromInt 2, ~3));
     Expect.eq R.toString ("pow-neg-int-neg-exp", q (~1, 8), fn () => R.pow (R.fromInt ~2, ~3));
     Expect.eq R.toString ("pow-pos", q (8, 27), fn () => R.pow (q (2, 3), 3));
     Expect.eq R.toString ("pow-neg", q (9, 4), fn () => R.pow (q (2, 3), ~2));
     Expect.eq R.toString ("pow-neg-odd", q (~27, 8), fn () => R.pow (q (~2, 3), ~3));
     (case Int.minInt of
        SOME m =>
          (Expect.eq R.toString ("pow-1-minInt", R.one, fn () => R.pow (R.one, m));
           Expect.eq R.toString ("pow-m1-minInt", if Int.rem (m, 2) = 0 then R.one else R.fromInt ~1,
                                 fn () => R.pow (R.fromInt ~1, m));
           Expect.raises ("pow-0-minInt", fn R.DivByZero => true | _ => false, fn () => R.pow (R.zero, m)))
      | NONE => ()))

  fun testOrdering () =
    (Expect.that ("lt-neg-pos", R.< (q (~1, 1000), q (1, 1000)));
     Expect.that ("lt-same-den", R.< (q (1, 7), q (2, 7)));
     Expect.that ("lt-diff-den", R.< (q (2, 5), q (3, 7)));
     Expect.that ("le-eq", R.<= (q (2, 4), q (3, 6)));
     Expect.that ("gt", R.> (q (3, 7), q (2, 5)));
     Expect.that ("ge-eq", R.>= (q (2, 4), q (1, 2)));
     Expect.eq R.toString ("min", q (~5, 2), fn () => R.min (q (~5, 2), q (~4, 2)));
     Expect.eq R.toString ("max", q (~4, 2), fn () => R.max (q (~5, 2), q (~4, 2))))

  fun testRounding () =
    (Expect.eq IntInf.toString ("floor-pos", z 3, fn () => R.floor (q (7, 2)));
     Expect.eq IntInf.toString ("floor-neg", z ~4, fn () => R.floor (q (~7, 2)));
     Expect.eq IntInf.toString ("floor-int", z ~3, fn () => R.floor (q (~6, 2)));
     Expect.eq IntInf.toString ("ceil-pos", z 4, fn () => R.ceil (q (7, 2)));
     Expect.eq IntInf.toString ("ceil-neg", z ~3, fn () => R.ceil (q (~7, 2)));
     Expect.eq IntInf.toString ("ceil-int", z 3, fn () => R.ceil (q (6, 2)));
     Expect.eq IntInf.toString ("trunc-pos", z 3, fn () => R.trunc (q (7, 2)));
     Expect.eq IntInf.toString ("trunc-neg", z ~3, fn () => R.trunc (q (~7, 2)));
     Expect.eq IntInf.toString ("trunc-frac", z 0, fn () => R.trunc (q (~1, 2)));
     (* Ties to even *)
     Expect.eq IntInf.toString ("round-0.5", z 0, fn () => R.round (q (1, 2)));
     Expect.eq IntInf.toString ("round-~0.5", z 0, fn () => R.round (q (~1, 2)));
     Expect.eq IntInf.toString ("round-1.5", z 2, fn () => R.round (q (3, 2)));
     Expect.eq IntInf.toString ("round-~1.5", z ~2, fn () => R.round (q (~3, 2)));
     Expect.eq IntInf.toString ("round-2.5", z 2, fn () => R.round (q (5, 2)));
     Expect.eq IntInf.toString ("round-~2.5", z ~2, fn () => R.round (q (~5, 2)));
     Expect.eq IntInf.toString ("round-3.5", z 4, fn () => R.round (q (7, 2)));
     Expect.eq IntInf.toString ("round-~3.5", z ~4, fn () => R.round (q (~7, 2)));
     Expect.eq IntInf.toString ("round-0.75", z 1, fn () => R.round (q (3, 4)));
     Expect.eq IntInf.toString ("round-~0.75", z ~1, fn () => R.round (q (~3, 4)));
     Expect.eq IntInf.toString ("round-0.25", z 0, fn () => R.round (q (1, 4)));
     Expect.eq IntInf.toString ("round-~0.25", z 0, fn () => R.round (q (~1, 4)));
     Expect.eq IntInf.toString ("round-int-zero", z 0, fn () => R.round R.zero);
     Expect.eq IntInf.toString ("round-int-neg", z ~42, fn () => R.round (R.fromInt ~42));
     let
       val b100 = IntInf.<< (z 1, 0w100)
       val b99 = IntInf.<< (z 1, 0w99)
     in
       Expect.eq IntInf.toString ("round-big-neg-tie-even-up", IntInf.~ b99,
         fn () => R.round (R.make (IntInf.~ (IntInf.+ (b100, z 1)), z 2)));
       Expect.eq IntInf.toString ("round-big-neg-tie-even-down", IntInf.- (IntInf.~ b99, z 2),
         fn () => R.round (R.make (IntInf.~ (IntInf.+ (b100, z 3)), z 2)))
     end)

  fun testReals () =
    let
      val big = IntInf.<< (z 1, 0w3000)
      val bigRatio = R.make (IntInf.+ (IntInf.* (z 3, big), z 1), IntInf.* (z 2, big))
      val tiny = R.make (z 1, IntInf.<< (z 1, 0w1074))
      val halfMinPos = R.make (z 1, IntInf.<< (z 1, 0w1075))
      val aboveHalfMinPos = R.make (IntInf.+ (IntInf.<< (z 1, 0w20), z 1), IntInf.<< (z 1, 0w1095))
      val hugePos = R.fromIntInf (IntInf.<< (z 1, 0w1025))
      val hugeNeg = R.fromIntInf (IntInf.~ (IntInf.<< (z 1, 0w1025)))
      fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST (Real.toLarge x)
      val tiny32 = R.make (z 1, IntInf.<< (z 1, 0w149))
      val halfMin32 = R.make (z 1, IntInf.<< (z 1, 0w150))
      val aboveHalfMin32 = R.make (IntInf.+ (IntInf.<< (z 1, 0w10), z 1), IntInf.<< (z 1, 0w160))
      val hugePos32 = R.fromIntInf (IntInf.<< (z 1, 0w129))
      val hugeNeg32 = R.fromIntInf (IntInf.~ (IntInf.<< (z 1, 0w129)))
      val tieMax32 = R.fromIntInf (IntInf.<< (IntInf.- (IntInf.<< (z 1, 0w25), z 1), 0w103))
      val justBelowTie32 = R.fromIntInf (IntInf.- (IntInf.<< (IntInf.- (IntInf.<< (z 1, 0w25), z 1), 0w103), z 1))
      (* Double-rounding trap: 1 + 2^-24 + 2^-60 rounds to 1 + 2^-24 in binary64, then down to 1 in binary32,
         whereas direct single rounding rounds up to 1 + 2^-23. *)
      val noDoubleRound = R.make (IntInf.+ (IntInf.+ (IntInf.<< (z 1, 0w60), IntInf.<< (z 1, 0w36)), z 1), IntInf.<< (z 1, 0w60))
      val tieEvenDown32 = R.make (IntInf.+ (IntInf.<< (z 1, 0w24), z 1), IntInf.<< (z 1, 0w24))
      val tieEvenUp32 = R.make (IntInf.+ (IntInf.<< (z 1, 0w24), z 3), IntInf.<< (z 1, 0w24))
      val onePlusUlp32 = r32 (1.0 + Math.pow (2.0, ~23.0))
      val onePlus2Ulp32 = r32 (1.0 + Math.pow (2.0, ~22.0))
      val tieMax64 = R.fromIntInf (IntInf.<< (IntInf.- (IntInf.<< (z 1, 0w54), z 1), 0w970))
      val justBelowTie64 = R.fromIntInf (IntInf.- (IntInf.<< (IntInf.- (IntInf.<< (z 1, 0w54), z 1), 0w970), z 1))
      val e0Over1024Finite = R.make (IntInf.+ (IntInf.<< (z 1, 0w1025), z 1), z 3)
      val subnormToNorm64 = R.make (IntInf.- (IntInf.<< (z 1, 0w53), z 1), IntInf.<< (z 1, 0w1075))
      val oneHalfMinPos64 = R.make (z 3, IntInf.<< (z 1, 0w1075))
      val twoHalfMinPos64 = R.make (z 5, IntInf.<< (z 1, 0w1075))
      val negUnderflow64 = R.make (z ~1, IntInf.<< (z 1, 0w2000))
      val e0Over128Finite32 = R.make (IntInf.+ (IntInf.<< (z 1, 0w129), z 1), z 3)
      val subnormToNorm32 = R.make (IntInf.- (IntInf.<< (z 1, 0w24), z 1), IntInf.<< (z 1, 0w150))
      val subnormNoDoubleRound32 =
        R.- (R.make (z 3, IntInf.<< (z 1, 0w150)), R.make (z 1, IntInf.<< (z 1, 0w220)))
      val finiteCases =
        [0.0, ~0.0, 1.0, ~1.0, 0.5, ~3.75, 0.1, ~0.3, 3.141592653589793,
         Real.minPos, Real.~ Real.minPos,
         Real.minNormalPos, Real.~ Real.minNormalPos,
         Real.maxFinite, Real.~ Real.maxFinite,
         Real.fromManExp {man = 0.75, exp = ~1040}]
    in
      Expect.equal (Real.==, Real.toString) ("toReal-big-ratio", 1.5, fn () => R.toReal bigRatio);
      Expect.equal (Real.==, Real.toString) ("toReal-minPos", Real.minPos, fn () => R.toReal tiny);
      Expect.equal (Real.==, Real.toString) ("toReal-half-minPos-even", 0.0, fn () => R.toReal halfMinPos);
      Expect.equal (Real.==, Real.toString) ("toReal-above-half-minPos", Real.minPos, fn () => R.toReal aboveHalfMinPos);
      Expect.equal (Real.==, Real.toString) ("toReal-overflow-pos", Real.posInf, fn () => R.toReal hugePos);
      Expect.equal (Real.==, Real.toString) ("toReal-overflow-neg", Real.negInf, fn () => R.toReal hugeNeg);
      Expect.that ("fromRealExact-nan", not (Option.isSome (R.fromRealExact (0.0 / 0.0))));
      Expect.that ("fromRealExact-posInf", not (Option.isSome (R.fromRealExact Real.posInf)));
      Expect.that ("fromRealExact-negInf", not (Option.isSome (R.fromRealExact Real.negInf)));
      Expect.eq R.toString ("fromRealExact-negZero", R.zero, fn () => Option.valOf (R.fromRealExact ~0.0));
      Expect.eq R.toString ("fromRealExact-minPos", tiny, fn () => Option.valOf (R.fromRealExact Real.minPos));
      List.app
        (fn x =>
          case R.fromRealExact x of
            NONE => Expect.fail ("expected SOME for " ^ Real.toString x)
          | SOME rx =>
              Expect.equal (Real.==, Real.toString) ("roundtrip-" ^ Real.toString x, x, fn () => R.toReal rx))
        finiteCases;
      Expect.equal (Real32.==, Real32.toString) ("toReal32-zero", Real32.fromInt 0, fn () => R.toReal32 R.zero);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-big-ratio", r32 1.5, fn () => R.toReal32 bigRatio);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-minPos", Real32.minPos, fn () => R.toReal32 tiny32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-half-minPos-even", Real32.fromInt 0, fn () => R.toReal32 halfMin32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-above-half-minPos", Real32.minPos, fn () => R.toReal32 aboveHalfMin32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-overflow-pos", Real32.posInf, fn () => R.toReal32 hugePos32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-overflow-neg", Real32.negInf, fn () => R.toReal32 hugeNeg32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-tie-to-inf", Real32.posInf, fn () => R.toReal32 tieMax32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-below-tie-maxFinite", Real32.maxFinite, fn () => R.toReal32 justBelowTie32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-no-double-rounding", onePlusUlp32, fn () => R.toReal32 noDoubleRound);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-tie-even-down", r32 1.0, fn () => R.toReal32 tieEvenDown32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-tie-even-up", onePlus2Ulp32, fn () => R.toReal32 tieEvenUp32);
      Expect.equal (Real.==, Real.toString) ("toReal-tie-to-inf", Real.posInf, fn () => R.toReal tieMax64);
      Expect.equal (Real.==, Real.toString) ("toReal-below-tie-maxFinite", Real.maxFinite, fn () => R.toReal justBelowTie64);
      Expect.that ("toReal-e0-1024-finite", Real.isFinite (R.toReal e0Over1024Finite));
      Expect.equal (Real.==, Real.toString) ("toReal-subnorm-to-norm", Real.minNormalPos, fn () => R.toReal subnormToNorm64);
      Expect.equal (Real.==, Real.toString) ("toReal-1.5-minPos-even", 2.0 * Real.minPos, fn () => R.toReal oneHalfMinPos64);
      Expect.equal (Real.==, Real.toString) ("toReal-2.5-minPos-even", 2.0 * Real.minPos, fn () => R.toReal twoHalfMinPos64);
      (let val r = R.toReal negUnderflow64
       in Expect.that ("toReal-neg-underflow-negZero", Real.== (r, 0.0) andalso Real.signBit r) end);
      Expect.that ("toReal32-e0-128-finite", Real32.isFinite (R.toReal32 e0Over128Finite32));
      Expect.equal (Real32.==, Real32.toString) ("toReal32-subnorm-to-norm", Real32.minNormalPos, fn () => R.toReal32 subnormToNorm32);
      Expect.equal (Real32.==, Real32.toString) ("toReal32-subnorm-no-double-round", Real32.minPos, fn () => R.toReal32 subnormNoDoubleRound32)
    end

  fun testGcdLcm () =
    (Expect.eq IntInf.toString ("gcd-0-0", z 0, fn () => R.gcd (z 0, z 0));
     Expect.eq IntInf.toString ("gcd-0-neg", z 15, fn () => R.gcd (z 0, z ~15));
     Expect.eq IntInf.toString ("gcd-neg-pos", z 6, fn () => R.gcd (z ~12, z 18));
     Expect.eq IntInf.toString ("gcd-both-neg", z 7, fn () => R.gcd (z ~21, z ~35));
     Expect.eq IntInf.toString ("lcm-0-x", z 0, fn () => R.lcm (z 0, z 42));
     Expect.eq IntInf.toString ("lcm-neg-pos", z 12, fn () => R.lcm (z ~4, z 6));
     Expect.eq IntInf.toString ("lcm-coprime", z 35, fn () => R.lcm (z 5, z 7));
     Expect.eq IntInf.toString ("gcd-big", IntInf.<< (z 1, 0w100),
       fn () => R.gcd (IntInf.* (z 3, IntInf.<< (z 1, 0w100)), IntInf.* (z 5, IntInf.<< (z 1, 0w100)))))

  fun testRationalize () =
    (Expect.eq R.toString ("pi-1e-6", q (355, 113), fn () => Option.valOf (R.rationalize (3.141592653589793, 1.0E~6)));
     Expect.eq R.toString ("pi-1e-2", q (22, 7), fn () => Option.valOf (R.rationalize (3.141592653589793, 1.0E~2)));
     Expect.eq R.toString ("0.1", q (1, 10), fn () => Option.valOf (R.rationalize (0.1, 1.0E~12)));
     Expect.eq R.toString ("neg-third", q (~1, 3), fn () => Option.valOf (R.rationalize (~0.3333333, 1.0E~5)));
     Expect.eq R.toString ("contains-zero", R.zero, fn () => Option.valOf (R.rationalize (0.25, 0.5)));
     Expect.eq R.toString ("contains-int", R.fromInt 3, fn () => Option.valOf (R.rationalize (3.1, 0.2)));
     Expect.eq R.toString ("exact-eps-0", Option.valOf (R.fromRealExact 0.1),
                           fn () => Option.valOf (R.rationalize (0.1, 0.0)));
     Expect.that ("neg-eps", not (Option.isSome (R.rationalize (1.0, ~0.1))));
     Expect.that ("nan-x", not (Option.isSome (R.rationalize (0.0 / 0.0, 0.1))));
     Expect.that ("inf-eps", not (Option.isSome (R.rationalize (1.0, Real.posInf)))))

  fun testRationalizeExact () =
    let
      fun eqOpt (name, want, gotFn) =
        Expect.equal
          (fn (NONE, NONE) => true
            | (SOME a, SOME b) => a = b
            | _ => false,
           fn NONE => "NONE"
            | SOME r => "SOME " ^ R.toString r)
          (name, want, gotFn)
      val big = IntInf.<< (z 1, 0w300)
      val tinyEps = R.make (z 1, IntInf.<< (z 1, 0w100))
      val hugeCloseThird = R.make (IntInf.+ (big, z 1), IntInf.* (z 3, big))
      val hugeNegCloseThird = R.make (IntInf.~ (IntInf.+ (big, z 1)), IntInf.* (z 3, big))
      val hugeIntPlus = R.+ (R.fromIntInf big, q (3, 10))
      fun fibPair (0, a, b) = (a, b)
        | fibPair (n, a, b) = fibPair (n - 1, b, IntInf.+ (a, b))
      val (f199, f200) = fibPair (199, z 0, z 1)
      val fibRat = R.make (f200, f199)
      val fibTiny = R.make (z 1, IntInf.<< (z 1, 0w500))
      val fibCoarse = R.make (z 1, IntInf.pow (z 10, 20))
      val (f1999, f2000) = fibPair (1999, z 0, z 1)
      val deepFibRat = R.make (f2000, f1999)
      val deepFibTiny = R.make (z 1, IntInf.<< (z 1, 0w5000))
      val deepFibCoarse = R.make (z 1, IntInf.pow (z 10, 40))
    in
      eqOpt ("3/10-1/10", SOME (q (1, 3)), fn () => R.rationalizeExact (q (3, 10), q (1, 10)));
      eqOpt ("neg-3/10-1/10", SOME (q (~1, 3)), fn () => R.rationalizeExact (q (~3, 10), q (1, 10)));
      eqOpt ("neg-5/7-1/20", SOME (q (~2, 3)), fn () => R.rationalizeExact (q (~5, 7), q (1, 20)));
      eqOpt ("neg-int-boundary", SOME (R.fromInt ~1), fn () => R.rationalizeExact (q (~3, 2), q (1, 2)));
      eqOpt ("pos-int-boundary", SOME (R.fromInt 1), fn () => R.rationalizeExact (q (3, 2), q (1, 2)));
      eqOpt ("pos-int-tie-smaller-abs", SOME (R.fromInt 2), fn () => R.rationalizeExact (q (5, 2), q (1, 2)));
      eqOpt ("neg-int-tie-smaller-abs", SOME (R.fromInt ~2), fn () => R.rationalizeExact (q (~5, 2), q (1, 2)));
      eqOpt ("neg-int-upper", SOME (R.fromInt ~2), fn () => R.rationalizeExact (q (~5, 3), q (1, 3)));
      eqOpt ("pos-int-lower", SOME (R.fromInt 2), fn () => R.rationalizeExact (q (5, 3), q (1, 3)));
      eqOpt ("neg-eps", NONE, fn () => R.rationalizeExact (q (3, 10), q (~1, 10)));
      eqOpt ("neg-eps-zero-x", NONE, fn () => R.rationalizeExact (R.zero, q (~1, 1000000)));
      eqOpt ("neg-eps-huge", NONE, fn () => R.rationalizeExact (q (~5, 2), R.make (z ~1, big)));
      eqOpt ("zero-eps-pos", SOME (q (3, 10)), fn () => R.rationalizeExact (q (3, 10), R.zero));
      eqOpt ("zero-eps-neg", SOME (q (~7, 13)), fn () => R.rationalizeExact (q (~7, 13), R.zero));
      eqOpt ("zero-eps-zero", SOME R.zero, fn () => R.rationalizeExact (R.zero, R.zero));
      eqOpt ("span-zero-pos", SOME R.zero, fn () => R.rationalizeExact (q (1, 4), q (1, 2)));
      eqOpt ("span-zero-neg", SOME R.zero, fn () => R.rationalizeExact (q (~1, 4), q (1, 2)));
      eqOpt ("span-zero-left-edge", SOME R.zero, fn () => R.rationalizeExact (q (1, 3), q (1, 3)));
      eqOpt ("span-zero-right-edge", SOME R.zero, fn () => R.rationalizeExact (q (~1, 3), q (1, 3)));
      eqOpt ("span-zero-centered", SOME R.zero, fn () => R.rationalizeExact (R.zero, q (1, 10)));
      eqOpt ("huge-near-third", SOME (q (1, 3)), fn () => R.rationalizeExact (hugeCloseThird, tinyEps));
      eqOpt ("huge-neg-near-third", SOME (q (~1, 3)), fn () => R.rationalizeExact (hugeNegCloseThird, tinyEps));
      eqOpt ("huge-int-plus", SOME (R.+ (R.fromIntInf big, q (1, 3))),
             fn () => R.rationalizeExact (hugeIntPlus, q (1, 10)));
      eqOpt ("fib-tiny-eps", SOME fibRat, fn () => R.rationalizeExact (fibRat, fibTiny));
      eqOpt ("deep-fib-2000-tiny", SOME deepFibRat, fn () => R.rationalizeExact (deepFibRat, deepFibTiny));
      (case R.rationalizeExact (fibRat, fibCoarse) of
         NONE => Expect.fail "fib-coarse: expected SOME"
       | SOME r =>
           (Expect.that ("fib-coarse-bounds",
                         R.<= (R.- (fibRat, fibCoarse), r) andalso R.<= (r, R.+ (fibRat, fibCoarse)));
            Expect.that ("fib-coarse-simpler", IntInf.< (R.den r, R.den fibRat))));
      (case R.rationalizeExact (deepFibRat, deepFibCoarse) of
         NONE => Expect.fail "deep-fib-coarse: expected SOME"
       | SOME r =>
           (Expect.that ("deep-fib-coarse-bounds",
                         R.<= (R.- (deepFibRat, deepFibCoarse), r) andalso R.<= (r, R.+ (deepFibRat, deepFibCoarse)));
            Expect.that ("deep-fib-coarse-simpler", IntInf.< (R.den r, R.den deepFibRat))))
    end

  fun testText () =
    let
      val bigNum = IntInf.+ (IntInf.pow (z 10, 2000), z 123456789)
      val bigDen = IntInf.+ (IntInf.pow (z 10, 1500), z 987654321)
      val bigRat = R.make (IntInf.~ bigNum, bigDen)
      val bigZeroDenStr = CharVector.tabulate (5000, fn _ => #"9") ^ "/0000"
      val chunk9 = R.fromInt 999999999
      val chunk10 = R.fromIntInf (IntInf.pow (z 10, 9))
      val chunk18 = R.fromIntInf (IntInf.- (IntInf.pow (z 10, 18), z 1))
      val chunk19 = R.fromIntInf (IntInf.pow (z 10, 18))
      val chunk27 = R.fromIntInf (IntInf.- (IntInf.pow (z 10, 27), z 1))
    in
      Expect.eq (fn s => s) ("toString-int", "42", fn () => R.toString (R.fromInt 42));
      Expect.eq (fn s => s) ("toString-neg-int", "-42", fn () => R.toString (R.fromInt ~42));
      Expect.eq (fn s => s) ("toString-frac", "-3/4", fn () => R.toString (q (~3, 4)));
      Expect.eq R.toString ("fromString-int", R.fromInt 42, fn () => Option.valOf (R.fromString "42"));
      Expect.eq R.toString ("fromString-plus", R.fromInt 42, fn () => Option.valOf (R.fromString " +42 "));
      Expect.eq R.toString ("fromString-minus", R.fromInt ~7, fn () => Option.valOf (R.fromString "-7"));
      Expect.eq R.toString ("fromString-tilde", R.fromInt ~7, fn () => Option.valOf (R.fromString "~7"));
      Expect.eq R.toString ("fromString-neg-zero", R.zero, fn () => Option.valOf (R.fromString "-0000"));
      Expect.eq R.toString ("fromString-leading-zeros", R.fromInt 3, fn () => Option.valOf (R.fromString "00042/00014"));
      Expect.eq R.toString ("fromString-zero-num", R.zero, fn () => Option.valOf (R.fromString "000/-5"));
      Expect.eq R.toString ("fromString-slash", q (~3, 2), fn () => Option.valOf (R.fromString "-6/4"));
      Expect.eq R.toString ("fromString-tilde-slash", q (~3, 2), fn () => Option.valOf (R.fromString "~6/4"));
      Expect.eq R.toString ("fromString-r", q (1, 3), fn () => Option.valOf (R.fromString "1r3"));
      Expect.eq R.toString ("fromString-r-spaces", q (~1, 3), fn () => Option.valOf (R.fromString " -2 r 6 "));
      Expect.eq R.toString ("fromString-neg-den", q (1, 2), fn () => Option.valOf (R.fromString "-2/-4"));
      Expect.eq R.toString ("fromString-chunk-9", chunk9, fn () => Option.valOf (R.fromString "999999999"));
      Expect.eq R.toString ("fromString-chunk-10", chunk10, fn () => Option.valOf (R.fromString "1000000000"));
      Expect.eq R.toString ("fromString-chunk-18", chunk18, fn () => Option.valOf (R.fromString "999999999999999999"));
      Expect.eq R.toString ("fromString-chunk-19", chunk19, fn () => Option.valOf (R.fromString "1000000000000000000"));
      Expect.eq R.toString ("fromString-chunk-27", chunk27, fn () => Option.valOf (R.fromString "999999999999999999999999999"));
      Expect.eq R.toString ("fromString-big-2000-roundtrip", bigRat, fn () => Option.valOf (R.fromString (R.toString bigRat)));
      Expect.that ("fromString-empty", not (Option.isSome (R.fromString "")));
      Expect.that ("fromString-spaces", not (Option.isSome (R.fromString "   ")));
      Expect.that ("fromString-sign-only", not (Option.isSome (R.fromString "-")));
      Expect.that ("fromString-space-after-sign", not (Option.isSome (R.fromString "- 1")));
      Expect.that ("fromString-zero-den", not (Option.isSome (R.fromString "1/0")));
      Expect.that ("fromString-neg-zero-den", not (Option.isSome (R.fromString "1/-0")));
      Expect.that ("fromString-tilde-zero-den", not (Option.isSome (R.fromString "1/~000")));
      Expect.that ("fromString-big-zero-den", not (Option.isSome (R.fromString bigZeroDenStr)));
      Expect.that ("fromString-r-zero-den", not (Option.isSome (R.fromString "1r0")));
      Expect.that ("fromString-trailing", not (Option.isSome (R.fromString "1/2x")));
      Expect.that ("fromString-double-slash", not (Option.isSome (R.fromString "1/2/3")));
      Expect.that ("fromString-decimal-rejected", not (Option.isSome (R.fromString "1.5")));
      Expect.that ("fromString-upper-R-rejected", not (Option.isSome (R.fromString "1R2")))
    end

  val tests =
    Test.describe "rational/unit"
      [Test.it "canonical" testCanonical,
       Test.it "gcd-lcm" testGcdLcm,
       Test.it "arithmetic" testArithmetic,
       Test.it "ordering" testOrdering,
       Test.it "rounding" testRounding,
       Test.it "reals" testReals,
       Test.it "rationalize" testRationalize,
       Test.it "rationalizeExact" testRationalizeExact,
       Test.it "text" testText]
end

structure RationalTestMain = Main (struct val name = "rational/unit" val tests = RationalTest.tests end)
val () = RationalTestMain.main ()
