(* libraries: test/unit test/property test/property/basis *)
(* Property tests for lib/rational: canonical invariants, ordered field
   axioms, rounding invariants, exact binary64 round-trip, rationalization
   optimality (both real and exact), and text round-trip. *)
structure RationalProps =
struct
  structure R = Rational

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2

  fun gcdPos (a, b) =
    if IntInf.compare (b, z0) = EQUAL then a
    else gcdPos (b, IntInf.rem (a, b))

  val genSmallRat : R.t Gen.gen =
    Gen.map2
      (fn (p, q) =>
        let val d = if IntInf.compare (q, z0) = EQUAL then z1 else q
        in R.make (p, d) end)
      (Gen.intInfRange (IntInf.fromInt ~1000, IntInf.fromInt 1000),
       Gen.intInfRange (IntInf.fromInt ~1000, IntInf.fromInt 1000))

  val genRat : R.t Gen.gen =
    Gen.frequency
      [(3, genSmallRat),
       (1, Gen.map2
             (fn (p, q) =>
               let val d = if IntInf.compare (q, z0) = EQUAL then z1 else q
               in R.make (p, d) end)
             (Gen.intInf, Gen.intInf))]

  val arbRat : R.t Arb.arb =
    {gen = genRat,
     show = R.toString,
     co = fn r => Co.string (R.toString r),
     eq = SOME (op =)}

  fun propCanonical () =
    Prop.forAll (Arb.pair (Arb.intInf, Arb.intInf)) (fn (p, q) =>
      if IntInf.compare (q, z0) = EQUAL then Prop.holds true
      else
        let
          val r = R.make (p, q)
          val n = R.num r
          val d = R.den r
        in
          Prop.holds
            (IntInf.> (d, z0)
             andalso IntInf.compare (gcdPos (IntInf.abs n, d), z1) = EQUAL
             andalso (IntInf.compare (n, z0) <> EQUAL orelse IntInf.compare (d, z1) = EQUAL)
             andalso IntInf.compare (IntInf.* (n, q), IntInf.* (p, d)) = EQUAL)
        end)

  fun propAddComm () =
    Prop.forAll (Arb.pair (arbRat, arbRat)) (fn (a, b) =>
      Prop.holds (R.+ (a, b) = R.+ (b, a)))

  fun propAddAssoc () =
    Prop.forAll (Arb.triple (arbRat, arbRat, arbRat)) (fn (a, b, c) =>
      Prop.holds (R.+ (R.+ (a, b), c) = R.+ (a, R.+ (b, c))))

  fun propAddIdentityInverse () =
    Prop.forAll arbRat (fn a =>
      Prop.holds (R.+ (a, R.zero) = a
                  andalso R.+ (a, R.~ a) = R.zero
                  andalso R.- (a, a) = R.zero))

  fun propMulComm () =
    Prop.forAll (Arb.pair (arbRat, arbRat)) (fn (a, b) =>
      Prop.holds (R.* (a, b) = R.* (b, a)))

  fun propMulAssoc () =
    Prop.forAll (Arb.triple (arbRat, arbRat, arbRat)) (fn (a, b, c) =>
      Prop.holds (R.* (R.* (a, b), c) = R.* (a, R.* (b, c))))

  fun propDistrib () =
    Prop.forAll (Arb.triple (arbRat, arbRat, arbRat)) (fn (a, b, c) =>
      Prop.holds (R.* (a, R.+ (b, c)) = R.+ (R.* (a, b), R.* (a, c))))

  fun propMulInverse () =
    Prop.forAll (Arb.pair (arbRat, arbRat)) (fn (a, b) =>
      Prop.holds
        (R.* (a, R.one) = a
         andalso (R.isZero b orelse (R.* (b, R.inv b) = R.one andalso R.* (R./ (a, b), b) = a))))

  fun propPowLaws () =
    Prop.forAll (Arb.triple (arbRat, Arb.intRange (~6, 6), Arb.intRange (~6, 6))) (fn (a, m, n) =>
      if R.isZero a andalso (m < 0 orelse n < 0 orelse m + n < 0) then Prop.holds true
      else Prop.holds (R.* (R.pow (a, m), R.pow (a, n)) = R.pow (a, m + n)))

  fun propOrder () =
    Prop.forAll (Arb.triple (arbRat, arbRat, arbRat)) (fn (a, b, c) =>
      let
        val ab = R.compare (a, b)
        val ba = R.compare (b, a)
        val antisym =
          case ab of
            LESS => ba = GREATER andalso R.< (a, b) andalso R.<= (a, b) andalso not (R.> (a, b))
          | EQUAL => ba = EQUAL andalso a = b andalso R.<= (a, b) andalso R.>= (a, b)
          | GREATER => ba = LESS andalso R.> (a, b) andalso R.>= (a, b) andalso not (R.< (a, b))
        val trans =
          if R.<= (a, b) andalso R.<= (b, c) then R.<= (a, c) else true
        val addCompat =
          (R.<= (a, b)) = (R.<= (R.+ (a, c), R.+ (b, c)))
        val mulCompat =
          if R.> (c, R.zero) then (R.<= (a, b)) = (R.<= (R.* (a, c), R.* (b, c))) else true
      in
        Prop.holds (antisym andalso trans andalso addCompat andalso mulCompat)
      end)

  fun propRounding () =
    Prop.forAll arbRat (fn x =>
      let
        val fl = R.fromIntInf (R.floor x)
        val cl = R.fromIntInf (R.ceil x)
        val tr = R.trunc x
        val rd = R.round x
        val rdR = R.fromIntInf rd
        val half = R.make (z1, z2)
        val dist = R.abs (R.- (x, rdR))
      in
        Prop.holds
          (R.<= (fl, x) andalso R.< (x, R.+ (fl, R.one))
           andalso R.< (R.- (cl, R.one), x) andalso R.<= (x, cl)
           andalso IntInf.compare (R.trunc (R.~ x), IntInf.~ tr) = EQUAL
           andalso IntInf.compare (R.round (R.~ x), IntInf.~ rd) = EQUAL
           andalso R.<= (dist, half)
           andalso (dist <> half orelse IntInf.compare (IntInf.andb (rd, z1), z0) = EQUAL))
      end)

  fun propFromRealExactRoundTrip () =
    Prop.forAll Arb.real (fn x =>
      if not (Real.isFinite x) then
        Prop.holds (not (Option.isSome (R.fromRealExact x)))
      else
        case R.fromRealExact x of
          NONE => Prop.holds false
        | SOME r => Prop.holds (Real.== (R.toReal r, x)))

  fun propRationalizeOptimal () =
    let
      val genCase =
        Gen.pair
          (Gen.intRange (~200, 200),
           Gen.pair (Gen.intRange (1, 100), Gen.intRange (1, 20)))
    in
      Prop.forAllGen (genCase, fn (p, (q, e)) => Int.toString p ^ "/" ^ Int.toString q ^ " +- 1/" ^ Int.toString e)
        (fn (p, (q, e)) =>
          let
            val x = Real.fromInt p / Real.fromInt q
            val eps = 1.0 / Real.fromInt (e * 10)
          in
            case (R.fromRealExact x, R.fromRealExact eps, R.rationalize (x, eps)) of
              (SOME rx, SOME re, SOME best) =>
                let
                  val lo = R.- (rx, re)
                  val hi = R.+ (rx, re)
                  val inBounds = R.<= (lo, best) andalso R.<= (best, hi)
                  val bestDen = IntInf.toInt (R.den best)
                  (* Verify no strictly smaller positive denominator has a fraction in [lo, hi]. *)
                  fun smallerExists d =
                    if d >= bestDen then false
                    else
                      let
                        val dr = R.fromInt d
                        val minNum = R.ceil (R.* (lo, dr))
                        val maxNum = R.floor (R.* (hi, dr))
                      in
                        if IntInf.<= (minNum, maxNum) then true
                        else smallerExists (d + 1)
                      end
                in
                  Prop.holds (inBounds andalso not (smallerExists 1))
                end
            | _ => Prop.holds false
          end)
    end

  fun propRationalizeExactNegEps () =
    Prop.forAll (Arb.pair (arbRat, arbRat)) (fn (x, eps) =>
      if R.< (eps, R.zero) then Prop.holds (R.rationalizeExact (x, eps) = NONE)
      else Prop.holds (Option.isSome (R.rationalizeExact (x, eps))))

  fun propRationalizeExactZeroEps () =
    Prop.forAll arbRat (fn x =>
      Prop.holds (R.rationalizeExact (x, R.zero) = SOME x))

  fun propRationalizeExactOptimal () =
    let
      val genCase =
        Gen.pair
          (Gen.pair (Gen.intRange (~200, 200), Gen.intRange (1, 100)),
           Gen.pair (Gen.intRange (0, 200), Gen.intRange (1, 100)))
      fun show ((p, q), (ep, eq)) =
        Int.toString p ^ "/" ^ Int.toString q ^ " +- " ^ Int.toString ep ^ "/" ^ Int.toString eq
    in
      Prop.forAllGen (genCase, show) (fn ((p, q), (ep, eq)) =>
        let
          val x = R.make (IntInf.fromInt p, IntInf.fromInt q)
          val eps = R.make (IntInf.fromInt ep, IntInf.fromInt eq)
          val lo = R.- (x, eps)
          val hi = R.+ (x, eps)
        in
          case R.rationalizeExact (x, eps) of
            NONE => Prop.holds false
          | SOME best =>
              let
                val inBounds = R.<= (lo, best) andalso R.<= (best, hi)
                val bestDen = IntInf.toInt (R.den best)
                val bestAbsNum = IntInf.abs (R.num best)
                fun smallerDenExists d =
                  if d >= bestDen then false
                  else
                    let
                      val dr = R.fromInt d
                      val minNum = R.ceil (R.* (lo, dr))
                      val maxNum = R.floor (R.* (hi, dr))
                    in
                      if IntInf.<= (minNum, maxNum) then true
                      else smallerDenExists (d + 1)
                    end
                val tieOk =
                  let
                    val dr = R.fromInt bestDen
                    val minNum = R.ceil (R.* (lo, dr))
                    val maxNum = R.floor (R.* (hi, dr))
                    val minAbsNum =
                      if IntInf.<= (minNum, z0) andalso IntInf.<= (z0, maxNum) then z0
                      else if IntInf.< (maxNum, z0) then IntInf.abs maxNum
                      else minNum
                  in
                    IntInf.<= (bestAbsNum, minAbsNum)
                  end
              in
                Prop.holds (inBounds andalso not (smallerDenExists 1) andalso tieOk)
              end
        end)
    end

  fun propRationalizeExactFloatEquiv () =
    Prop.forAll (Arb.pair (RealArb.arb, RealArb.arb)) (fn (x, eps) =>
      let
        val viaExact =
          if not (Real.isFinite x) orelse not (Real.isFinite eps) orelse Real.< (eps, 0.0) then
            NONE
          else
            case (R.fromRealExact x, R.fromRealExact eps) of
              (SOME rx, SOME re) => R.rationalizeExact (rx, re)
            | _ => NONE
      in
        Prop.holds (R.rationalize (x, eps) = viaExact)
      end)

  fun propRationalizeExactLarge () =
    Prop.forAll (Arb.pair (arbRat, arbRat)) (fn (x, rawEps) =>
      let
        val eps = R.abs rawEps
        val lo = R.- (x, eps)
        val hi = R.+ (x, eps)
      in
        case R.rationalizeExact (x, eps) of
          NONE => Prop.holds false
        | SOME best =>
            let
              val inBounds = R.<= (lo, best) andalso R.<= (best, hi)
              val denNotLarger = IntInf.<= (R.den best, R.den x)
              val zeroOk =
                if R.<= (lo, R.zero) andalso R.<= (R.zero, hi) then best = R.zero else true
              val intOk =
                if IntInf.<= (R.ceil lo, R.floor hi) then R.isInt best else true
            in
              Prop.holds (inBounds andalso denNotLarger andalso zeroOk andalso intOk)
            end
      end)

  fun propTextRoundTrip () =
    Prop.forAll arbRat (fn r =>
      Prop.holds (R.fromString (R.toString r) = SOME r))

  fun propGcdLcm () =
    Prop.forAll (Arb.pair (Arb.intInf, Arb.intInf)) (fn (a, b) =>
      let
        val g = R.gcd (a, b)
        val l = R.lcm (a, b)
        val nonNeg = IntInf.>= (g, z0) andalso IntInf.>= (l, z0)
        val prodOk = IntInf.compare (IntInf.* (g, l), IntInf.abs (IntInf.* (a, b))) = EQUAL
        val divOk =
          if IntInf.compare (g, z0) = EQUAL then
            IntInf.compare (a, z0) = EQUAL andalso IntInf.compare (b, z0) = EQUAL
          else
            IntInf.compare (IntInf.rem (a, g), z0) = EQUAL
            andalso IntInf.compare (IntInf.rem (b, g), z0) = EQUAL
      in
        Prop.holds (nonNeg andalso prodOk andalso divOk)
      end)

  val arbReal32 : Real32.real Arb.arb =
    {gen =
       Gen.frequency
         [(3, Gen.map (fn x => Real32.fromLarge IEEEReal.TO_NEAREST (Real.toLarge x)) (#gen Arb.real)),
          (1, Gen.map2 (fn (m, e) =>
                Real32.fromLarge IEEEReal.TO_NEAREST
                  (Real.toLarge (Real.fromManExp {man = Real.fromInt m, exp = e})))
                (Gen.intRange (~16777215, 16777215), Gen.intRange (~150, 127)))],
     show = Real32.toString,
     co = fn f => Co.string (Real32.toString f),
     eq = SOME Real32.==}

  fun propToReal32Exact () =
    Prop.forAll arbReal32 (fn f =>
      if not (Real32.isFinite f) then Prop.holds true
      else
        case R.fromRealExact (Real.fromLarge IEEEReal.TO_NEAREST (Real32.toLarge f)) of
          NONE => Prop.holds false
        | SOME r => Prop.holds (Real32.== (R.toReal32 r, f)))

  val tests =
    Test.describe "rational/props"
      [Test.property "canonical" propCanonical,
       Test.property "gcd-lcm" propGcdLcm,
       Test.property "toReal32-exact" propToReal32Exact,
       Test.property "add-comm" propAddComm,
       Test.property "add-assoc" propAddAssoc,
       Test.property "add-id-inv" propAddIdentityInverse,
       Test.property "mul-comm" propMulComm,
       Test.property "mul-assoc" propMulAssoc,
       Test.property "distrib" propDistrib,
       Test.property "mul-inv" propMulInverse,
       Test.property "pow-laws" propPowLaws,
       Test.property "order" propOrder,
       Test.property "rounding" propRounding,
       Test.property "fromRealExact-roundtrip" propFromRealExactRoundTrip,
       Test.property "rationalize-optimal" propRationalizeOptimal,
       Test.property "rationalizeExact-neg-eps" propRationalizeExactNegEps,
       Test.property "rationalizeExact-zero-eps" propRationalizeExactZeroEps,
       Test.property "rationalizeExact-optimal" propRationalizeExactOptimal,
       Test.property "rationalizeExact-float-equiv" propRationalizeExactFloatEquiv,
       Test.property "rationalizeExact-large" propRationalizeExactLarge,
       Test.property "text-roundtrip" propTextRoundTrip]
end

structure RationalPropsMain = Main (struct val name = "rational/props" val tests = RationalProps.tests end)
val () = RationalPropsMain.main ()
