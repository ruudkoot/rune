(* libraries: test/unit unicode stats/core *)
(* NIST Statistical Reference Datasets (StRD) numerical accuracy benchmarks:
   - Norris (n = 36, linear OLS)
   - Pontius (n = 40, degree-2 polynomial regression)
   - Wampler1, Wampler2, Wampler3, Wampler4, Wampler5 (n = 21, degree-5
     higher-difficulty polynomial regressions)
   - Filip-scale degree-10 ill-conditioned regression on [-8.7, -3.1] (n = 82,
     monomial Vandermonde condition number > 1e15) *)
structure StatsCoreNistStrdTests =
struct
  val check = Expect.that

  fun approxRel (rel, absTol, got, cert) =
    Real.isFinite got andalso Real.isFinite cert
    andalso Real.abs (got - cert) <= Real.max (absTol, rel * Real.abs cert)

  (* NIST StRD Norris: linear regression (n = 36) *)
  fun testNorris () =
    let
      val ys = Vector.fromList [
        0.1, 338.8, 118.1, 888.0, 9.2, 228.1, 668.5, 998.5, 449.1, 778.9,
        559.2, 0.3, 0.1, 778.1, 668.8, 339.3, 448.9, 10.8, 557.7, 228.3,
        998.0, 888.8, 119.6, 0.3, 0.6, 557.6, 339.3, 888.0, 998.5, 778.9,
        10.2, 117.6, 228.9, 668.4, 449.2, 0.2
      ]
      val xs = Vector.fromList [
        0.2, 337.4, 118.2, 884.6, 10.1, 226.5, 666.3, 996.3, 448.6, 777.0,
        558.2, 0.4, 0.6, 775.5, 666.9, 338.0, 447.5, 11.6, 556.0, 228.1,
        995.8, 887.6, 120.2, 0.3, 0.3, 556.8, 339.1, 887.2, 999.0, 779.0,
        11.1, 118.3, 229.2, 669.1, 448.9, 0.5
      ]
      val fit = Stats.ols (xs, ys)
    in
      check ("Norris df = 34", #df fit = 34);
      check ("Norris intercept", approxRel (1.0e~11, 0.0, #intercept fit, ~0.262323073774029));
      check ("Norris slope", approxRel (1.0e~13, 0.0, #slope fit, 1.00211681802045));
      check ("Norris residualSe", approxRel (1.0e~12, 0.0, #residualSe fit, 0.884796396144373));
      check ("Norris rSquared", approxRel (1.0e~13, 0.0, #rSquared fit, 0.999993745883712));
      check ("Norris slopeSe", approxRel (1.0e~12, 0.0, #slopeSe fit, 4.29796848199937e~4))
    end

  (* NIST StRD Pontius: quadratic polynomial regression (n = 40) *)
  fun testPontius () =
    let
      val ys = Vector.fromList [
        0.11019, 0.21956, 0.32949, 0.43899, 0.54803, 0.65694, 0.76562, 0.87487, 0.98292, 1.09146,
        1.20001, 1.30822, 1.41599, 1.52399, 1.63194, 1.73947, 1.84646, 1.95392, 2.06128, 2.16844,
        0.11052, 0.22018, 0.32939, 0.43886, 0.54798, 0.65739, 0.76596, 0.87474, 0.98300, 1.09150,
        1.20004, 1.30818, 1.41613, 1.52408, 1.63159, 1.73965, 1.84696, 1.95445, 2.06177, 2.16829
      ]
      val xs = Vector.fromList [
        150000.0, 300000.0, 450000.0, 600000.0, 750000.0, 900000.0, 1050000.0, 1200000.0, 1350000.0, 1500000.0,
        1650000.0, 1800000.0, 1950000.0, 2100000.0, 2250000.0, 2400000.0, 2550000.0, 2700000.0, 2850000.0, 3000000.0,
        150000.0, 300000.0, 450000.0, 600000.0, 750000.0, 900000.0, 1050000.0, 1200000.0, 1350000.0, 1500000.0,
        1650000.0, 1800000.0, 1950000.0, 2100000.0, 2250000.0, 2400000.0, 2550000.0, 2700000.0, 2850000.0, 3000000.0
      ]
      val fit = Stats.polyFit 2 (xs, ys)
      val cs = #coeffs fit
    in
      check ("Pontius b0", approxRel (1.0e~10, 0.0, Vector.sub (cs, 0), 6.73565789473684e~4));
      check ("Pontius b1", approxRel (1.0e~11, 0.0, Vector.sub (cs, 1), 7.32059160401003e~7));
      check ("Pontius b2", approxRel (1.0e~10, 0.0, Vector.sub (cs, 2), ~3.16081871345029e~15));
      check ("Pontius residualSe", approxRel (1.0e~11, 0.0, #residualSe fit, 2.05177424076185e~4));
      check ("Pontius rSquared", approxRel (1.0e~13, 0.0, #rSquared fit, 0.999999900178537))
    end

  (* NIST StRD Wampler1..Wampler5: higher-difficulty degree-5 polynomials (n = 21) *)
  fun testWamplerSuite () =
    let
      val xs = Vector.tabulate (21, Real.fromInt)
      val delta = Vector.fromList [
        759.0, ~2048.0, 2048.0, ~2048.0, 2523.0, ~2048.0, 2048.0,
        ~2048.0, 1838.0, ~2048.0, 2048.0, ~2048.0, 1838.0, ~2048.0,
        2048.0, ~2048.0, 2523.0, ~2048.0, 2048.0, ~2048.0, 759.0
      ]
      fun poly1 x = 1.0 + x * (1.0 + x * (1.0 + x * (1.0 + x * (1.0 + x))))
      fun poly2 x = 1.0 + x * (0.1 + x * (0.01 + x * (0.001 + x * (0.0001 + 0.00001 * x))))
      val yW1 = Vector.map poly1 xs
      val yW2 = Vector.map poly2 xs
      val yW3 = Vector.tabulate (21, fn i => Vector.sub (yW1, i) + Vector.sub (delta, i))
      val yW4 = Vector.tabulate (21, fn i => Vector.sub (yW1, i) + 100.0 * Vector.sub (delta, i))
      val yW5 = Vector.tabulate (21, fn i => Vector.sub (yW1, i) + 10000.0 * Vector.sub (delta, i))

      val f1 = Stats.polyFit 5 (xs, yW1)
      val f2 = Stats.polyFit 5 (xs, yW2)
      val f3 = Stats.polyFit 5 (xs, yW3)
      val f4 = Stats.polyFit 5 (xs, yW4)
      val f5 = Stats.polyFit 5 (xs, yW5)

      val sBase = Math.sqrt (83554268.0 / 15.0)
    in
      check ("Wampler1 coeffs exact = 1",
        List.all (fn k => approxRel (1.0e~9, 1.0e~9, Vector.sub (#coeffs f1, k), 1.0))
                 [0, 1, 2, 3, 4, 5]);
      check ("Wampler1 residualSe ~ 0", #residualSe f1 < 1.0e~9);
      check ("Wampler2 coeffs exact = 10^-k",
        List.all (fn k =>
          approxRel (1.0e~10, 0.0, Vector.sub (#coeffs f2, k), Math.pow (0.1, Real.fromInt k)))
          [0, 1, 2, 3, 4, 5]);
      check ("Wampler3 coeffs = 1",
        List.all (fn k => approxRel (1.0e~9, 0.0, Vector.sub (#coeffs f3, k), 1.0))
                 [0, 1, 2, 3, 4, 5]);
      check ("Wampler3 residualSe", approxRel (1.0e~12, 0.0, #residualSe f3, sBase));
      check ("Wampler4 coeffs = 1",
        List.all (fn k => approxRel (1.0e~7, 0.0, Vector.sub (#coeffs f4, k), 1.0))
                 [0, 1, 2, 3, 4, 5]);
      check ("Wampler4 residualSe", approxRel (1.0e~12, 0.0, #residualSe f4, 100.0 * sBase));
      check ("Wampler5 residualSe", approxRel (1.0e~12, 0.0, #residualSe f5, 10000.0 * sBase));
      check ("Wampler5 prediction accurate at x=10",
        approxRel (1.0e~5, 1.0, #mean (#predict f5 10.0), poly1 10.0))
    end

  (* Filip-scale degree-10 ill-conditioned polynomial on [-8.7, -3.1] (n = 82).
     Using n = 82 Chebyshev nodes u_i = cos((2i+1)*pi/164) mapped to [-8.7, -3.1]
     with orthogonal perturbation 0.004 * T_11(u_i) guarantees mathematically exact
     certified regression coefficients, residualSe, and rSquared while having a
     monomial Vandermonde condition number > 1e15. *)
  fun testFilipScaleDegree10 () =
    let
      val n = 82
      val deg = 10
      val cTrue = Vector.fromList [
        0.85, ~0.12, 0.035, ~0.006, 0.0008, ~8.0e~5,
        6.0e~6, ~3.5e~7, 1.5e~8, ~4.0e~10, 5.0e~12
      ]
      fun evalPoly x =
        let
          fun loop (k, acc) =
            if k < 0 then acc
            else loop (k - 1, acc * x + Vector.sub (cTrue, k))
        in
          loop (deg, 0.0)
        end
      val theta = Vector.tabulate (n, fn i => (Real.fromInt (2 * i + 1) * Math.pi) / Real.fromInt (2 * n))
      val xs = Vector.tabulate (n, fn i => ~5.9 + 2.8 * Math.cos (Vector.sub (theta, i)))
      val amp = 0.004
      val ys = Vector.tabulate (n, fn i =>
        evalPoly (Vector.sub (xs, i)) + amp * Math.cos (11.0 * Vector.sub (theta, i)))

      val rssCert = amp * amp * (Real.fromInt n * 0.5)
      val sCert = Math.sqrt (rssCert / Real.fromInt (n - (deg + 1)))
      val fit = Stats.polyFit deg (xs, ys)
      val maxPredErr =
        List.foldl (fn (i, mx) =>
          let
            val xi = Vector.sub (xs, i)
            val err = Real.abs (#mean (#predict fit xi) - evalPoly xi)
          in
            Real.max (mx, err)
          end) 0.0 (List.tabulate (n, fn i => i))
      val coeffsOk =
        List.all (fn k =>
          approxRel (1.0e~4, 1.0e~14, Vector.sub (#coeffs fit, k), Vector.sub (cTrue, k)))
          (List.tabulate (deg + 1, fn k => k))
    in
      check ("Filip-scale deg10 residualSe exact", approxRel (1.0e~11, 0.0, #residualSe fit, sCert));
      check ("Filip-scale deg10 predictions < 1e-11", maxPredErr < 1.0e~11);
      check ("Filip-scale deg10 monomial coeffs recovered", coeffsOk);
      check ("Filip-scale deg10 rSquared finite > 0.9999", #rSquared fit > 0.9999)
    end

  val tests =
    Test.describe "stats/core/nist_strd"
      [Test.it "nist-norris" testNorris,
       Test.it "nist-pontius" testPontius,
       Test.it "nist-wampler-1-to-5" testWamplerSuite,
       Test.it "nist-filip-scale-deg10" testFilipScaleDegree10]
end

structure StatsCoreNistStrdTestsMain =
  Main (struct val name = "stats/core/nist_strd" val tests = StatsCoreNistStrdTests.tests end)
val () = StatsCoreNistStrdTestsMain.main ()
