(* libraries: test/unit test/property rational math/float math/realinf math/poly *)
(* QuickCheck property laws for lib/math/float (plus PolyCtx FFT):
   1. Complex ring axioms, multiplicative modulus |z*w| = |z|*|w|, and exp(z+w) = exp(z)*exp(w).
   2. Ode linear harmonic system conservation (y1^2 + y2^2 = const) and exact accuracy.
   3. Optimize.brent root residual |f(r)| < eps on bracketed functions.
   4. Optimize.nelderMead minimum lower than or equal to bracket endpoints.
   5. BallAnalysis.fft / fftInv Parseval identity and roundtrip ifft(fft x) = x. *)
structure FloatPropsTests =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure BA = BallAnalysis

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approxRel (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso
    Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun approxCRel (rel : real, absTol : real, z : Complex.t, w : Complex.t) : bool =
    approxRel (rel, absTol, #re z, #re w) andalso
    approxRel (rel, absTol, #im z, #im w)

  (* Law 1: Complex ring axioms, |z*w| = |z|*|w|, and exp(z+w) = exp(z)*exp(w) *)
  fun lawComplexAxiomsAndExp () =
    let
      val genZ = Gen.pair (Gen.intRange (~250, 250), Gen.intRange (~250, 250))
      val gen = Gen.triple (genZ, genZ, genZ)
      fun toC (a, b) = Complex.rect (Real.fromInt a / 50.0, Real.fromInt b / 50.0)
      fun show ((a1, b1), (a2, b2), (a3, b3)) =
        "(" ^ Int.toString a1 ^ "," ^ Int.toString b1 ^ ") " ^
        "(" ^ Int.toString a2 ^ "," ^ Int.toString b2 ^ ") " ^
        "(" ^ Int.toString a3 ^ "," ^ Int.toString b3 ^ ")"
    in
      runProp ("float-complex-axioms", 120,
        Prop.forAllGen (gen, show) (fn (p1, p2, p3) =>
          let
            val z = toC p1
            val w = toC p2
            val u = toC p3
            val tol = 1.0e~12
            val addAssoc = approxCRel (tol, tol,
              Complex.add (Complex.add (z, w), u),
              Complex.add (z, Complex.add (w, u)))
            val addComm = approxCRel (tol, tol, Complex.add (z, w), Complex.add (w, z))
            val addInv = approxCRel (tol, tol, Complex.add (z, Complex.neg z), Complex.zero)
            val mulAssoc = approxCRel (tol, tol,
              Complex.mul (Complex.mul (z, w), u),
              Complex.mul (z, Complex.mul (w, u)))
            val mulComm = approxCRel (tol, tol, Complex.mul (z, w), Complex.mul (w, z))
            val distrib = approxCRel (tol, tol,
              Complex.mul (z, Complex.add (w, u)),
              Complex.add (Complex.mul (z, w), Complex.mul (z, u)))
            val invOk =
              Complex.abs z < 1.0e~12 orelse
              approxCRel (tol, tol, Complex.mul (z, Complex.divide (Complex.one, z)), Complex.one)
            val modMul = approxRel (tol, tol,
              Complex.abs (Complex.mul (z, w)),
              Complex.abs z * Complex.abs w)
            val expAdd = approxCRel (1.0e~11, 1.0e~11,
              Complex.exp (Complex.add (z, w)),
              Complex.mul (Complex.exp z, Complex.exp w))
          in
            Prop.holds (addAssoc andalso addComm andalso addInv andalso
                        mulAssoc andalso mulComm andalso distrib andalso
                        invOk andalso modMul andalso expAdd)
          end))
    end

  (* Law 2: Ode linear harmonic conservation and accuracy *)
  fun lawOdeLinearConservation () =
    let
      val gen = Gen.triple (
        Gen.pair (Gen.intRange (5, 30), Gen.intRange (5, 30)),
        Gen.pair (Gen.intRange (~20, 20), Gen.intRange (~20, 20)),
        Gen.intRange (0, 1)
      )
      fun show ((w10, t10), (x10, y10), mIdx) =
        "w=" ^ Real.toString (Real.fromInt w10 / 10.0) ^
        " t=" ^ Real.toString (Real.fromInt t10 / 10.0) ^
        " y0=(" ^ Int.toString x10 ^ "," ^ Int.toString y10 ^ ")" ^
        " m=" ^ Int.toString mIdx
    in
      runProp ("float-ode-linear-conservation", 50,
        Prop.forAllGen (gen, show) (fn ((w10, t10), (x10, y10), mIdx) =>
          let
            val w = Real.fromInt w10 / 10.0
            val tEnd = Real.fromInt t10 / 10.0
            val x0 = if x10 = 0 andalso y10 = 0 then 1.0 else Real.fromInt x10 / 10.0
            val y0 = Real.fromInt y10 / 10.0
            val m = if mIdx = 0 then Ode.DormandPrince45 else Ode.Rosenbrock23Stiff
            val opts : Ode.options = {
              method = m,
              rtol = 1.0e~7,
              atol = 1.0e~10,
              minStep = 1.0e~12,
              maxStep = NONE,
              initialStep = NONE,
              maxSteps = 40000
            }
            val sol = Ode.solveIvp opts {
              rhs = fn (_, y) => RealVector.fromList [w * RealVector.sub (y, 1), ~w * RealVector.sub (y, 0)],
              t0 = 0.0,
              t1 = tEnd,
              y0 = RealVector.fromList [x0, y0]
            }
            val yt = #eval sol tEnd
            val x1 = RealVector.sub (yt, 0)
            val y1 = RealVector.sub (yt, 1)
            val r2Init = x0 * x0 + y0 * y0
            val r2End = x1 * x1 + y1 * y1
            val exactX = x0 * Math.cos (w * tEnd) + y0 * Math.sin (w * tEnd)
            val exactY = ~x0 * Math.sin (w * tEnd) + y0 * Math.cos (w * tEnd)
            val consOk = approxRel (1.0e~4, 1.0e~5, r2End, r2Init)
            val accOk = approxRel (1.0e~4, 1.0e~4, x1, exactX) andalso
                        approxRel (1.0e~4, 1.0e~4, y1, exactY)
          in
            Prop.holds (#status sol = Ode.Completed andalso consOk andalso accOk)
          end))
    end

  (* Law 3: Optimize.brent root residual |f(r)| < eps *)
  fun lawRootBrentResidual () =
    let
      val gen = Gen.triple (
        Gen.pair (Gen.intRange (~50, 50), Gen.intRange (5, 80)),
        Gen.intRange (5, 95),
        Gen.pair (Gen.intRange (1, 30), Gen.intRange (0, 20))
      )
      fun show ((a10, span10), alpha100, (c10, d10)) =
        "a=" ^ Int.toString a10 ^ " span=" ^ Int.toString span10 ^
        " alpha=" ^ Int.toString alpha100 ^ " c=" ^ Int.toString c10 ^
        " d=" ^ Int.toString d10
    in
      runProp ("float-root-brent-residual", 100,
        Prop.forAllGen (gen, show) (fn ((a10, span10), alpha100, (c10, d10)) =>
          let
            val a = Real.fromInt a10 / 10.0
            val b = a + Real.fromInt span10 / 10.0
            val alpha = Real.fromInt alpha100 / 100.0
            val rTrue = a + alpha * (b - a)
            val c = Real.fromInt c10 / 10.0
            val d = Real.fromInt d10 / 10.0
            fun f x =
              let val dx = x - rTrue
              in dx * (c + d * dx * dx + 0.25 * Math.cos x * Math.cos x) end
            val eps = 1.0e~10
            val res = Optimize.brent {
              f = f,
              a = a,
              b = b,
              tol = 1.0e~12,
              maxIter = 200
            }
          in
            Prop.holds (#converged res andalso
                        #root res >= a andalso #root res <= b andalso
                        Real.abs (#value res) < eps andalso
                        Real.abs (f (#root res)) < eps andalso
                        Real.abs (#root res - rTrue) < 1.0e~9)
          end))
    end

  (* Law 4: Optimize.nelderMead minimum <= bracket endpoints *)
  fun lawOptMinimumBelowEndpoints () =
    let
      val gen = Gen.triple (
        Gen.pair (Gen.intRange (~40, 40), Gen.intRange (5, 60)),
        Gen.intRange (0, 100),
        Gen.pair (Gen.intRange (1, 20), Gen.intRange (0, 20))
      )
      fun show ((a10, span10), alpha100, (k10, w10)) =
        "a=" ^ Int.toString a10 ^ " span=" ^ Int.toString span10 ^
        " alpha=" ^ Int.toString alpha100 ^ " k=" ^ Int.toString k10 ^
        " w=" ^ Int.toString w10
    in
      runProp ("float-opt-below-endpoints", 80,
        Prop.forAllGen (gen, show) (fn ((a10, span10), alpha100, (k10, w10)) =>
          let
            val a = Real.fromInt a10 / 10.0
            val b = a + Real.fromInt span10 / 10.0
            val x0 = a + (Real.fromInt alpha100 / 100.0) * (b - a)
            val k = Real.fromInt k10 / 10.0
            val w = Real.fromInt w10 / 10.0
            fun f1 x =
              let val dx = x - x0
              in k * dx * dx + 0.5 * (1.0 - Math.cos (w * dx)) + 0.25 end
            val res = Optimize.nelderMead {
              objective = fn v => f1 (RealVector.sub (v, 0)),
              initial = RealVector.fromList [0.5 * (a + b)],
              step = RealVector.fromList [0.25 * (b - a)],
              tol = 1.0e~12,
              maxIter = 300
            }
            val xMin = RealVector.sub (#params res, 0)
            val fMin = #objective res
            val fEnd = Real.min (f1 a, f1 b)
          in
            Prop.holds (#converged res andalso
                        approxRel (1.0e~11, 1.0e~12, f1 xMin, fMin) andalso
                        fMin <= fEnd + 1.0e~10)
          end))
    end

  (* Law 5: BallAnalysis.fft / fftInv Parseval identity & roundtrip *)
  fun lawFftParsevalAndRoundtrip () =
    let
      val lens = Vector.fromList [2, 4, 8, 16]
      val gen = Gen.pair (Gen.elements lens, Gen.intRange (1, 100000))
      fun show (n, seed) = "N=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("float-fft-parseval-roundtrip", 60,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            val prec = 96
            val emptyRoots = Vector.fromList []
            fun mkCoord (idx, off) =
              let val v = ((seed * 37 + idx * 73 + off * 19) mod 41) - 20
              in RB.fromRational prec (R.make (IntInf.fromInt v, IntInf.fromInt 4)) end
            val xs = Vector.tabulate (n, fn j => CB.rect (mkCoord (j, 0), mkCoord (j, 1)))
            val ys = BA.fft prec (emptyRoots, xs)
            val xsBack = BA.fftInv prec (emptyRoots, ys)
            val roundtripOk =
              Vector.length xsBack = n andalso
              List.all (fn j =>
                CB.overlaps (Vector.sub (xsBack, j), Vector.sub (xs, j)) andalso
                CB.isFinite (Vector.sub (xsBack, j)))
                (List.tabulate (n, fn j => j))
            fun energy v =
              Vector.foldl (fn (z, acc) => RB.add prec (acc, CB.absSq prec z)) RB.zero v
            val ex = RB.mul prec (RB.fromInt n, energy xs)
            val ey = energy ys
            val parsevalOk = RB.overlaps (ex, ey)
          in
            Prop.holds (roundtripOk andalso parsevalOk)
          end))
    end

  val tests =
    Test.describe "math/float/props"
      [Test.it "law-complex-axioms-exp" lawComplexAxiomsAndExp,
       Test.it "law-ode-linear-conservation" lawOdeLinearConservation,
       Test.it "law-root-brent-residual" lawRootBrentResidual,
       Test.it "law-opt-below-endpoints" lawOptMinimumBelowEndpoints,
       Test.it "law-fft-parseval-roundtrip" lawFftParsevalAndRoundtrip]
end

structure FloatPropsTestsMain =
  Main (struct val name = "math/float/props" val tests = FloatPropsTests.tests end)
val () = FloatPropsTestsMain.main ()
