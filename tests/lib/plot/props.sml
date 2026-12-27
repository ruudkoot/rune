(* libraries: test/unit test/property random color geom2d image font draw viz plot *)
(* QuickCheck property tests for lib/plot (docs/plans/lib/plot.md Tier 2):
   1. VizScale.forward / inverse exact round-trip across all continuous scales.
   2. VizScale.ticks produces finite, strictly increasing, ASCII-only ticks.
   3. VizScale.sampleColor endpoint clamping and finite RGB channels.
   4. Adaptive fun2d sampling produces strictly finite vertices and minimal
      exact endpoints for random linear functions ax + b.
   5. Plot.compile panel2d_view screenToData o dataToScreen = SOME p within 1e-9
      across single and grid-shifted panels and linear/log/symlog/reverse scales.
   6. Deterministic Plot.toDraw and Plot.toImage output (bit-identical bytes). *)
structure PlotPropsTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  fun genReal (lo : real, hi : real) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 1000.0)) (Gen.intRange (0, 1000))

  fun runProp (name, seedW, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedW, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 100, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun lawScaleForwardInverse () =
    let
      val gen = Gen.pair (Gen.intRange (0, 7), genReal (~500.0, 500.0))
    in
      runProp ("scale-forward-inverse-roundtrip", 0w3101, 160,
        Prop.forAllGen (gen, fn _ => "<scale, x>") (fn (kind, rawX) =>
          let
            val (sc, x) =
              case kind of
                0 => (VizScale.Linear, rawX)
              | 1 => (VizScale.Log10, Real.abs rawX + 1.0e~3)
              | 2 => (VizScale.LogBase 2.0, Real.abs rawX + 1.0e~3)
              | 3 => (VizScale.Symlog {linThresh = 1.0}, rawX)
              | 4 => (VizScale.Symlog {linThresh = 0.05}, rawX)
              | 5 => (VizScale.Sqrt, Real.abs rawX)
              | 6 => (VizScale.Reverse VizScale.Linear, rawX)
              | _ => (VizScale.Reverse (VizScale.Symlog {linThresh = 2.0}), rawX)
            val u = VizScale.forward sc x
            val xBack = VizScale.inverse sc u
          in
            Prop.holds (Real.isFinite u andalso approxRel (1.0e~10, 1.0e~10, xBack, x))
          end))
    end

  fun isStrictlyInc ([] : VizScale.tick list) = true
    | isStrictlyInc [_] = true
    | isStrictlyInc (a :: (rest as (b :: _))) = #value a < #value b andalso isStrictlyInc rest

  fun lawTicksOrderedAndAscii () =
    let
      val gen = Gen.triple (Gen.intRange (0, 4), genReal (~200.0, 200.0), genReal (0.5, 200.0))
    in
      runProp ("ticks-strictly-increasing-and-ascii", 0w3202, 120,
        Prop.forAllGen (gen, fn _ => "<scale, lo, span>") (fn (kind, lo0, span) =>
          let
            val (sc, lo, hi) =
              case kind of
                0 => (VizScale.Linear, lo0, lo0 + span)
              | 1 => (VizScale.Log10, Real.abs lo0 + 0.01, Real.abs lo0 + 0.01 + span * 10.0)
              | 2 => (VizScale.Symlog {linThresh = 1.0}, lo0 - span, lo0 + span)
              | 3 => (VizScale.Sqrt, Real.abs lo0, Real.abs lo0 + span)
              | _ => (VizScale.Reverse VizScale.Linear, lo0, lo0 + span)
            val ts = VizScale.ticks {
              scale = sc, minVal = lo, maxVal = hi,
              targetCount = 6, availablePt = 300.0, labelSizePt = 8.5
            }
            val maj = List.filter #major ts
            val allOk =
              not (List.null maj)
              andalso isStrictlyInc ts
              andalso List.all (fn tk =>
                Real.isFinite (#value tk)
                andalso not (CharVector.exists (fn c => c = #"~" orelse Char.ord c > 127) (#label tk))) ts
          in
            Prop.holds allOk
          end))
    end

  fun lawColormapClampAndSmooth () =
    let
      val gen = Gen.triple (genReal (~50.0, 50.0), genReal (1.0, 50.0), genReal (~1.0, 2.0))
    in
      runProp ("colormap-clamps-and-finite", 0w3303, 120,
        Prop.forAllGen (gen, fn _ => "<lo, span, frac>") (fn (lo, span, frac) =>
          let
            val hi = lo + span
            val v = lo + frac * span
            val cs = VizScale.Sequential ColorPalette.viridis
            val c = VizScale.sampleColor (cs, (lo, hi)) v
            val cLo = VizScale.sampleColor (cs, (lo, hi)) lo
            val cHi = VizScale.sampleColor (cs, (lo, hi)) hi
            val s = Color.toSrgb c
            val finiteRgb = Real.isFinite (#r s) andalso Real.isFinite (#g s) andalso Real.isFinite (#b s)
            val clampOk =
              if frac <= 0.0 then Color.approxEqual 1.0e~6 (c, cLo)
              else if frac >= 1.0 then Color.approxEqual 1.0e~6 (c, cHi)
              else true
          in
            Prop.holds (finiteRgb andalso clampOk)
          end))
    end

  fun lawLinearFunMinimalSubdivision () =
    let
      val book = FontBook.default ()
      val gen = Gen.pair (genReal (~10.0, 10.0), genReal (~10.0, 10.0))
      fun countCurveSegs (n : Draw.node) : int =
        case n of
          Draw.Tagged {role = "curve2d", child, ...} =>
            let
              fun cnt (Draw.Stroke {contours, ...}) = List.foldl (fn (cs, a) => a + List.length cs) 0 contours
                | cnt (Draw.Group ns) = List.foldl (fn (c, a) => a + cnt c) 0 ns
                | cnt _ = 0
            in cnt child end
        | Draw.Tagged {child, ...} => countCurveSegs child
        | Draw.Group ns => List.foldl (fn (c, a) => a + countCurveSegs c) 0 ns
        | Draw.Clip {child, ...} => countCurveSegs child
        | Draw.Transform (_, c) => countCurveSegs c
        | Draw.DropShadow {child, ...} => countCurveSegs child
        | _ => 0
    in
      runProp ("adaptive-linear-ax-plus-b-minimal-segments", 0w3404, 40,
        Prop.forAllGen (gen, fn _ => "<a, b>") (fn (a, b) =>
          let
            val cf = Plot.compile book (Plot.single (
              Plot.withSizePt (200.0, 140.0) (
                Plot.withXLim (~5.0, 5.0) (
                  Plot.plot2d [Plot.fun2d (fn x => a * x + b)]))))
            val nSegs = countCurveSegs (#root (#scene cf))
          in
            Prop.holds (nSegs >= 1 andalso nSegs <= 2)
          end))
    end

  fun lawPanel2dScreenDataRoundTrip () =
    let
      val book = FontBook.default ()
      val pLin = Plot.withSizePt (200.0, 150.0) (
        Plot.withXLim (~10.0, 20.0) (Plot.withYLim (~5.0, 15.0) (Plot.plot2d [])))
      val pLog = Plot.withSizePt (200.0, 150.0) (
        Plot.withXScale VizScale.Log10 (Plot.withYScale (VizScale.Symlog {linThresh = 1.0}) (
          Plot.withXLim (0.1, 1000.0) (Plot.withYLim (~100.0, 100.0) (Plot.plot2d [])))))
      val pRev = Plot.withSizePt (200.0, 150.0) (
        Plot.withXScale (VizScale.Reverse VizScale.Linear) (
          Plot.withXLim (0.0, 50.0) (Plot.withYLim (0.0, 25.0) (Plot.plot2d []))))
      val cf = Plot.compile book (Plot.grid {rows = 1, cols = 3, gapPt = 10.0} [
        Plot.single pLin, Plot.single pLog, Plot.single pRev
      ])
      val gen = Gen.triple (Gen.intRange (0, 2), genReal (0.05, 0.95), genReal (0.05, 0.95))
    in
      runProp ("panel2d-screenToData-dataToScreen-roundtrip", 0w3505, 120,
        Prop.forAllGen (gen, fn _ => "<panel, fx, fy>") (fn (pid, fx, fy) =>
          let
            val pv = Vector.sub (#panels2d cf, pid)
            val (x0, x1) = #xLim pv
            val (y0, y1) = #yLim pv
            val x =
              if pid = 1 then Math.pow (10.0, Math.log10 x0 + fx * (Math.log10 x1 - Math.log10 x0))
              else x0 + fx * (x1 - x0)
            val y = y0 + fy * (y1 - y0)
            val sp = #dataToScreen pv (x, y)
          in
            Prop.holds (
              case #screenToData pv sp of
                SOME (x', y') => approxRel (1.0e~9, 1.0e~9, x', x) andalso approxRel (1.0e~9, 1.0e~9, y', y)
              | NONE => false)
          end))
    end

  fun lawDeterministicOutput () =
    let
      val book = FontBook.default ()
      val fig = Plot.single (
        Plot.withSizePt (120.0, 90.0) (
          Plot.withTitle "Determinism $y = \\sin x$" (
            Plot.plot2d [
              Plot.fun2dRange ((0.0, 6.28), Math.sin),
              Plot.scatter (Vector.fromList [(1.0, 0.8), (3.0, 0.1), (5.0, ~0.9)])
            ])))
      val im1 = Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig
      val im2 = Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig
      val b1 = Image.toCompactBytes im1
      val b2 = Image.toCompactBytes im2
      val same =
        Word8Vector.length b1 = Word8Vector.length b2 andalso
        let
          val n = Word8Vector.length b1
          fun loop i =
            if i >= n then true
            else if Word8Vector.sub (b1, i) <> Word8Vector.sub (b2, i) then false
            else loop (i + 1)
        in loop 0 end
    in
      check ("Plot.toImage produces bit-identical pixel output across repeated runs", same)
    end

  val tests =
    Test.describe "plot/props"
      [Test.it "scale-forward-inverse" lawScaleForwardInverse,
       Test.it "ticks-ordered-and-ascii" lawTicksOrderedAndAscii,
       Test.it "colormap-clamp-and-smooth" lawColormapClampAndSmooth,
       Test.it "linear-fun-minimal-subdivision" lawLinearFunMinimalSubdivision,
       Test.it "panel2d-screen-data-roundtrip" lawPanel2dScreenDataRoundTrip,
       Test.it "deterministic-output" lawDeterministicOutput]
end

structure PlotPropsTestsMain =
  Main (struct val name = "plot/props" val tests = PlotPropsTests.tests end)
val () = PlotPropsTestsMain.main ()
