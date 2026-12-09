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
     Expect.eq R.toString ("sub-basic", q (1, 6), fn () => R.- (q (1, 2), q (1, 3)));
     Expect.eq R.toString ("mul-basic", q (3, 2), fn () => R.* (q (2, 3), q (9, 4)));
     Expect.eq R.toString ("mul-zero", R.zero, fn () => R.* (q (5, 7), R.zero));
     Expect.eq R.toString ("div-basic", q (3, 2), fn () => R./ (q (2, 3), q (4, 9)));
     Expect.raises ("div-by-zero", fn R.DivByZero => true | _ => false, fn () => R./ (R.one, R.zero));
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
     Expect.eq R.toString ("pow-pos", q (8, 27), fn () => R.pow (q (2, 3), 3));
     Expect.eq R.toString ("pow-neg", q (9, 4), fn () => R.pow (q (2, 3), ~2));
     Expect.eq R.toString ("pow-neg-odd", q (~27, 8), fn () => R.pow (q (~2, 3), ~3));
     (case Int.minInt of
        SOME m =>
          (Expect.eq R.toString ("pow-1-minInt", R.one, fn () => R.pow (R.one, m));
           Expect.eq R.toString ("pow-m1-minInt", if Int.rem (m, 2) = 0 then R.one else R.fromInt ~1,
                                 fn () => R.pow (R.fromInt ~1, m)))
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
     Expect.eq IntInf.toString ("round-~0.25", z 0, fn () => R.round (q (~1, 4))))

  fun testReals () =
    let
      val big = IntInf.<< (z 1, 0w3000)
      val bigRatio = R.make (IntInf.+ (IntInf.* (z 3, big), z 1), IntInf.* (z 2, big))
      val tiny = R.make (z 1, IntInf.<< (z 1, 0w1074))
      val halfMinPos = R.make (z 1, IntInf.<< (z 1, 0w1075))
      val aboveHalfMinPos = R.make (IntInf.+ (IntInf.<< (z 1, 0w20), z 1), IntInf.<< (z 1, 0w1095))
      val hugePos = R.fromIntInf (IntInf.<< (z 1, 0w1025))
      val hugeNeg = R.fromIntInf (IntInf.~ (IntInf.<< (z 1, 0w1025)))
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
        finiteCases
    end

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

  fun testText () =
    (Expect.eq (fn s => s) ("toString-int", "42", fn () => R.toString (R.fromInt 42));
     Expect.eq (fn s => s) ("toString-neg-int", "-42", fn () => R.toString (R.fromInt ~42));
     Expect.eq (fn s => s) ("toString-frac", "-3/4", fn () => R.toString (q (~3, 4)));
     Expect.eq R.toString ("fromString-int", R.fromInt 42, fn () => Option.valOf (R.fromString "42"));
     Expect.eq R.toString ("fromString-plus", R.fromInt 42, fn () => Option.valOf (R.fromString " +42 "));
     Expect.eq R.toString ("fromString-minus", R.fromInt ~7, fn () => Option.valOf (R.fromString "-7"));
     Expect.eq R.toString ("fromString-tilde", R.fromInt ~7, fn () => Option.valOf (R.fromString "~7"));
     Expect.eq R.toString ("fromString-slash", q (~3, 2), fn () => Option.valOf (R.fromString "-6/4"));
     Expect.eq R.toString ("fromString-tilde-slash", q (~3, 2), fn () => Option.valOf (R.fromString "~6/4"));
     Expect.eq R.toString ("fromString-r", q (1, 3), fn () => Option.valOf (R.fromString "1r3"));
     Expect.eq R.toString ("fromString-r-spaces", q (~1, 3), fn () => Option.valOf (R.fromString " -2 r 6 "));
     Expect.eq R.toString ("fromString-neg-den", q (1, 2), fn () => Option.valOf (R.fromString "-2/-4"));
     Expect.that ("fromString-empty", not (Option.isSome (R.fromString "")));
     Expect.that ("fromString-zero-den", not (Option.isSome (R.fromString "1/0")));
     Expect.that ("fromString-r-zero-den", not (Option.isSome (R.fromString "1r0")));
     Expect.that ("fromString-trailing", not (Option.isSome (R.fromString "1/2x")));
     Expect.that ("fromString-double-slash", not (Option.isSome (R.fromString "1/2/3"))))

  val tests =
    Test.describe "rational/unit"
      [Test.it "canonical" testCanonical,
       Test.it "arithmetic" testArithmetic,
       Test.it "ordering" testOrdering,
       Test.it "rounding" testRounding,
       Test.it "reals" testReals,
       Test.it "rationalize" testRationalize,
       Test.it "text" testText]
end

structure RationalTestMain = Main (struct val name = "rational/unit" val tests = RationalTest.tests end)
val () = RationalTestMain.main ()
