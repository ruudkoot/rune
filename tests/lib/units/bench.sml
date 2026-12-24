(* libraries: test/unit units units/tensor rational tensor autograd math/float *)
(* M16 benchmark and fast smoke suite for `lib/units` & `lib/units/tensor`
   (docs/plans/lib/units.md):
   - Default invocation (no `--bench` arg) runs fast (< 1s) unit smoke checks
     under `Test.describe "units/bench"` + `Main` for `make test-lib`.
   - Passing `--bench` runs the full deterministic -O2 --count benchmark table
     across all 8 workloads:
     1. StaticQty kinematics loop (1,000,000 iters) vs raw real
     2. Quantity dynamic linear & affine conversions (100,000 convs)
     3. ExactQuantity rational conversions incl. deg -> turn (50,000 convs)
     4. QuantityVec bulk convert + dot/norm2 (100,000 elems) vs scalar Quantity loop
     5. UncertainQuantity correlated 5-var nonlinear propagation (10,000 evals)
     6. Ucum.parse + convert & Udunits.parse (10,000 expressions)
     7. DimAnalysis.buckinghamPi (1,000 8-var Rational.t matrices)
     8. UnitTensor.matmul (64x64) + UnitAutograd.gradTensor vs raw Tensor / Autograd *)
structure UnitsBench =
struct
  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun fmtRate (opsPerSec : real, unitLabel : string) : string =
    if opsPerSec >= 1.0e6 then
      fmt 2 (opsPerSec / 1.0e6) ^ " M " ^ unitLabel ^ "/s"
    else if opsPerSec >= 1.0e3 then
      fmt 1 (opsPerSec / 1.0e3) ^ " k " ^ unitLabel ^ "/s"
    else
      fmt 1 opsPerSec ^ " " ^ unitLabel ^ "/s"

  fun printMdHeader () : unit = (
    print "Physical Units Benchmark Suite (-O2)\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (24, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (26, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (24, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  (* 1. StaticQty tight kinematics loop vs raw real *)
  fun runStaticKinematics (n : int) : real =
    let
      val dt = StaticQty.seconds 0.01
      val g = StaticQty.metersPerSec2 9.80665
      fun loop (i, x, v) =
        if i >= n then StaticQty.inMeters x
        else
          let
            val dv = StaticQty.velocityFromAccelTime (g, dt)
            val v' = StaticQty.add (v, dv)
            val dx = StaticQty.lengthFromVelocityTime (v', dt)
            val x' = StaticQty.add (x, dx)
          in
            loop (i + 1, x', v')
          end
    in
      loop (0, StaticQty.meters 0.0, StaticQty.metersPerSec 0.0)
    end

  fun runRawKinematics (n : int) : real =
    let
      val dt = 0.01
      val g = 9.80665
      fun loop (i, x, v) =
        if i >= n then x
        else
          let
            val dv = g * dt
            val v' = v + dv
            val dx = v' * dt
            val x' = x + dx
          in
            loop (i + 1, x', v')
          end
    in
      loop (0, 0.0, 0.0)
    end

  (* 2. Quantity dynamic linear & affine conversions *)
  fun runDynamicConvs (n : int) : real =
    let
      val mph = Option.valOf (UnitRegistry.lookup (UnitRegistry.default, "mph"))
      val kmh = Unit.divOp (SiUnits.kilometer, SiUnits.hour)
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val x = Real.fromInt (i mod 100) + 1.0
            val v1 = Quantity.valueIn (Quantity.make (x, mph), kmh)
            val p1 = Quantity.pointValue (Quantity.pointTo (Quantity.point (x, SiUnits.degC), SiUnits.degF))
          in
            loop (i + 1, acc + v1 + p1)
          end
    in
      loop (0, 0.0)
    end

  (* 3. ExactQuantity rational conversions incl. deg -> turn pi-cancellation *)
  fun runExactConvs (n : int) : Rational.t =
    let
      val q360 = Rational.fromInt 360
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val q1 = ExactQuantity.make (Rational.fromInt (i mod 720 + 1), SiUnits.degree)
            val qTurn = ExactQuantity.to (q1, SiUnits.turn)
            val qFt = ExactQuantity.make (Rational.fromInt (i mod 50 + 1), SiUnits.foot)
            val qMi = ExactQuantity.to (qFt, SiUnits.mile)
            val s = Rational.+ (ExactQuantity.value qTurn, ExactQuantity.value qMi)
          in
            loop (i + 1, if i mod 64 = 0 then Rational.+ (acc, s) else acc)
          end
      val _ = q360
    in
      loop (0, Rational.zero)
    end

  (* 4. QuantityVec bulk convert + dot/norm2 vs scalar Quantity loop *)
  fun runQuantityVecKernel (n : int) : real =
    let
      val mph = Option.valOf (UnitRegistry.lookup (UnitRegistry.default, "mph"))
      val kmh = Unit.divOp (SiUnits.kilometer, SiUnits.hour)
      val mps = Unit.divOp (SiUnits.meter, SiUnits.second)
      val va = QuantityVec.tabulate (n, fn i => Real.fromInt (i mod 200) * 0.5 + 1.0, mps)
      val vb = QuantityVec.tabulate (n, fn i => Real.fromInt (i mod 150) * 0.25 + 0.5, mph)
      val vaKmh = QuantityVec.convert (va, kmh)
      val vbKmh = QuantityVec.convert (vb, kmh)
      val d = QuantityVec.dot (vaKmh, vbKmh)
      val nrm = QuantityVec.norm2 vaKmh
    in
      Quantity.value d + Quantity.value nrm
    end

  fun runScalarVecBaseline (n : int) : real =
    let
      val mph = Option.valOf (UnitRegistry.lookup (UnitRegistry.default, "mph"))
      val kmh = Unit.divOp (SiUnits.kilometer, SiUnits.hour)
      val mps = Unit.divOp (SiUnits.meter, SiUnits.second)
      fun loop (i, dotAcc, n2Acc) =
        if i >= n then dotAcc + Math.sqrt n2Acc
        else
          let
            val qa = Quantity.to (Quantity.make (Real.fromInt (i mod 200) * 0.5 + 1.0, mps), kmh)
            val qb = Quantity.to (Quantity.make (Real.fromInt (i mod 150) * 0.25 + 0.5, mph), kmh)
            val va = Quantity.value qa
            val vb = Quantity.value qb
          in
            loop (i + 1, dotAcc + va * vb, n2Acc + va * va)
          end
    in
      loop (0, 0.0, 0.0)
    end

  (* 5. UncertainQuantity correlated 5-variable nonlinear propagation *)
  fun runUncertain5Var (n : int) : real =
    let
      val cov = Vector.fromList [
        Vector.fromList [1.0, 0.2, 0.0, 0.1, 0.0],
        Vector.fromList [0.2, 1.5, 0.3, 0.0, 0.1],
        Vector.fromList [0.0, 0.3, 2.0, 0.2, 0.0],
        Vector.fromList [0.1, 0.0, 0.2, 1.2, 0.2],
        Vector.fromList [0.0, 0.1, 0.0, 0.2, 0.8]
      ]
      val xs = UncertainQuantity.fromCorrelated {
        means = Vector.fromList [10.0, 5.0, 2.0, 3.0, 0.5],
        covMatrix = cov,
        units = Vector.fromList [SiUnits.meter, SiUnits.second, SiUnits.kilogram, SiUnits.ampere, SiUnits.radian],
        tags = Vector.fromList [SOME "x0", SOME "x1", SOME "x2", SOME "x3", SOME "x4"]
      }
      val x0 = Vector.sub (xs, 0)
      val x1 = Vector.sub (xs, 1)
      val x2 = Vector.sub (xs, 2)
      val x3 = Vector.sub (xs, 3)
      val x4 = Vector.sub (xs, 4)
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val vel = UncertainQuantity.divOp (x0, x1)
            val ke = UncertainQuantity.scale (0.5, UncertainQuantity.mul (x2, UncertainQuantity.pow (vel, 2)))
            val modF = UncertainQuantity.mul (ke,
              UncertainQuantity.add (UncertainQuantity.exact (1.5, Unit.dimensionless),
                UncertainQuantity.sin x4))
            val curTerm = UncertainQuantity.divOp (UncertainQuantity.pow (x3, 2),
              UncertainQuantity.sqrt (UncertainQuantity.mul (x0, x2)))
            val _ = UncertainQuantity.stdUnc curTerm
          in
            loop (i + 1, acc + UncertainQuantity.stdUnc modF)
          end
    in
      loop (0, 0.0)
    end

  (* 6. Ucum.parse + Ucum.convert & Udunits.parse *)
  fun runStandardsBench (n : int) : real =
    let
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val v = Real.fromInt (i mod 50) + 1.0
            val _ = Ucum.parse "kg.m2/s2"
            val c1 = Ucum.convert {value = v, fromCode = "mg/dL", toCode = "g/L"}
            val _ = Udunits.parse "kg m2 s-2"
            val c2 = Udunits.convert {value = v, fromSpec = "degree_Celsius", toSpec = "degree_Fahrenheit"}
          in
            loop (i + 1, acc + c1 + c2)
          end
    in
      loop (0, 0.0)
    end

  (* 7. DimAnalysis.buckinghamPi (8-variable matrices over Rational.t) *)
  fun runDimAnalysisBench (n : int) : int =
    let
      val vars : DimAnalysis.var_spec list = [
        {name = "rho", dim = Dimension.density},
        {name = "v", dim = Dimension.velocity},
        {name = "L", dim = Dimension.length},
        {name = "mu", dim = Dimension.dynamicViscosity},
        {name = "g", dim = Dimension.acceleration},
        {name = "sigma", dim = Dimension.divOp (Dimension.force, Dimension.length)},
        {name = "c", dim = Dimension.velocity},
        {name = "dp", dim = Dimension.pressure}
      ]
      fun loop (i, acc) =
        if i >= n then acc
        else
          let val gs = DimAnalysis.buckinghamPi vars
          in loop (i + 1, acc + List.length gs) end
    in
      loop (0, 0)
    end

  (* 8. UnitTensor.matmul + UnitAutograd.gradTensor vs raw Tensor / Autograd *)
  fun runUnitTensorAutogradKernel (sz : int, reps : int) : real =
    let
      val aRaw = Tensor.tabulate TensorDtype.f64 ([sz, sz], fn [r, c] =>
        Real.fromInt ((r * 7 + c * 3) mod 13 + 1) * 0.1
      | _ => 0.0)
      val bRaw = Tensor.tabulate TensorDtype.f64 ([sz, sz], fn [r, c] =>
        Real.fromInt ((r * 5 + c * 11) mod 17 + 1) * 0.1
      | _ => 0.0)
      val aUt = UnitTensor.make (aRaw, SiUnits.newton)
      val bUt = UnitTensor.make (bRaw, SiUnits.meter)
      fun loop (i, acc) =
        if i >= reps then acc
        else
          let
            val prod = UnitTensor.matmul (aUt, bUt)
            val {loss, grad} = UnitAutograd.gradTensor (fn _ => fn x =>
              UnitAutograd.varSum (UnitAutograd.varMatmul (x, UnitAutograd.varConst bUt))) aUt
          in
            loop (i + 1, acc + Quantity.value (UnitTensor.sum prod)
                          + Quantity.value loss
                          + Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (UnitTensor.values grad)))
          end
    in
      loop (0, 0.0)
    end

  fun runRawTensorAutogradKernel (sz : int, reps : int) : real =
    let
      val aRaw = Tensor.tabulate TensorDtype.f64 ([sz, sz], fn [r, c] =>
        Real.fromInt ((r * 7 + c * 3) mod 13 + 1) * 0.1
      | _ => 0.0)
      val bRaw = Tensor.tabulate TensorDtype.f64 ([sz, sz], fn [r, c] =>
        Real.fromInt ((r * 5 + c * 11) mod 17 + 1) * 0.1
      | _ => 0.0)
      fun loop (i, acc) =
        if i >= reps then acc
        else
          let
            val prod = Blas.matmul (aRaw, bRaw)
            val (lossV, gradT) = Autograd.withTape (fn tape =>
              let
                val vx = Autograd.variable tape aRaw
                val vb = Autograd.const bRaw
                val l = Autograd.sum {axes = NONE, keepdims = false} (Autograd.matmul (vx, vb))
                val () = Autograd.backward tape l
              in
                (Tensor.item (Autograd.primal l), Autograd.gradOf tape vx)
              end)
          in
            loop (i + 1, acc + Tensor.item (Tensor.sum {axes = NONE, keepdims = false} prod)
                          + lossV
                          + Tensor.item (Tensor.sum {axes = NONE, keepdims = false} gradT))
          end
    in
      loop (0, 0.0)
    end

  (* ---- Fast Smoke Suite (< 1s) ---- *)

  fun smokeAllBenchKernels () : unit =
    let
      val rStatic = runStaticKinematics 100
      val rRaw = runRawKinematics 100
      val rDyn = runDynamicConvs 20
      val rEx = runExactConvs 20
      val rVec = runQuantityVecKernel 200
      val rVecBase = runScalarVecBaseline 200
      val rUnc = runUncertain5Var 20
      val rStd = runStandardsBench 10
      val rPi = runDimAnalysisBench 5
      val rUtAd = runUnitTensorAutogradKernel (8, 2)
      val rRawAd = runRawTensorAutogradKernel (8, 2)
    in
      Expect.that ("smoke StaticQty matches raw real",
        Real.abs (rStatic - rRaw) <= 1.0e~10);
      Expect.that ("smoke Quantity dynamic convs finite", Real.isFinite rDyn andalso rDyn > 0.0);
      Expect.that ("smoke ExactQuantity positive", Rational.sign rEx > 0);
      Expect.that ("smoke QuantityVec matches scalar loop",
        Real.abs (rVec - rVecBase) <= 1.0e~9 * (1.0 + Real.abs rVecBase));
      Expect.that ("smoke UncertainQuantity finite", Real.isFinite rUnc andalso rUnc > 0.0);
      Expect.that ("smoke Ucum+Udunits finite", Real.isFinite rStd andalso rStd > 0.0);
      Expect.eq Int.toString ("smoke DimAnalysis 5 * 5 = 25", 25, fn () => rPi);
      Expect.that ("smoke UnitTensor+Autograd matches raw",
        Real.abs (rUtAd - rRawAd) <= 1.0e~9 * (1.0 + Real.abs rRawAd))
    end

  val tests =
    Test.describe "units/bench"
      [Test.it "smoke/all-8-bench-kernels" smokeAllBenchKernels]

  (* ---- Full -O2 Benchmark Runner (`--bench`) ---- *)

  fun runBench () : unit =
    let
      val () = printMdHeader ()

      val (rStatic, msStatic) = timeMs (fn () => runStaticKinematics 1000000)
      val (rRaw, msRaw) = timeMs (fn () => runRawKinematics 1000000)
      val ratioStatic = if msRaw > 0.001 then msStatic / msRaw else 1.0
      val () = printMdRow ("1. StaticQty kinematics loop (1M iters)", "vs raw real", msStatic,
                           fmtRate (ratePerSec (1000000.0, msStatic), "step"),
                           "raw=" ^ fmt 1 msRaw ^ "ms (" ^ fmt 2 ratioStatic ^ "x), x=" ^ fmt 2 rStatic)

      val (rDyn, msDyn) = timeMs (fn () => runDynamicConvs 100000)
      val () = printMdRow ("2. Quantity linear + affine convs (100k)", "mph->km/h + C->F", msDyn,
                           fmtRate (ratePerSec (200000.0, msDyn), "conv"),
                           "sum=" ^ fmt 1 rDyn)

      val (rEx, msEx) = timeMs (fn () => runExactConvs 50000)
      val () = printMdRow ("3. ExactQuantity rational convs (50k)", "deg->turn + ft->mi", msEx,
                           fmtRate (ratePerSec (100000.0, msEx), "conv"),
                           "rat=" ^ Rational.toString rEx)

      val (rVec, msVec) = timeMs (fn () => runQuantityVecKernel 100000)
      val (rVecBase, msVecBase) = timeMs (fn () => runScalarVecBaseline 100000)
      val speedupVec = if msVec > 0.001 then msVecBase / msVec else 1.0
      val () = printMdRow ("4. QuantityVec convert+dot+norm2 (100k)", "vs scalar loop", msVec,
                           fmtRate (ratePerSec (100000.0, msVec), "elem"),
                           "scalar=" ^ fmt 1 msVecBase ^ "ms (" ^ fmt 2 speedupVec ^ "x), sum=" ^ fmt 2 rVec)

      val (rUnc, msUnc) = timeMs (fn () => runUncertain5Var 10000)
      val () = printMdRow ("5. UncertainQuantity 5-var GUM (10k)", "correlated Cholesky", msUnc,
                           fmtRate (ratePerSec (10000.0, msUnc), "eval"),
                           "sumUnc=" ^ fmt 2 rUnc)

      val (rStd, msStd) = timeMs (fn () => runStandardsBench 10000)
      val () = printMdRow ("6. Ucum + Udunits parse & convert (10k)", "standards codecs", msStd,
                           fmtRate (ratePerSec (40000.0, msStd), "op"),
                           "sum=" ^ fmt 1 rStd)

      val (rPi, msPi) = timeMs (fn () => runDimAnalysisBench 1000)
      val () = printMdRow ("7. DimAnalysis.buckinghamPi (1k)", "8-var Rational RREF", msPi,
                           fmtRate (ratePerSec (1000.0, msPi), "solve"),
                           "groups=" ^ Int.toString rPi)

      val (rUtAd, msUtAd) = timeMs (fn () => runUnitTensorAutogradKernel (64, 10))
      val (rRawAd, msRawAd) = timeMs (fn () => runRawTensorAutogradKernel (64, 10))
      val ratioAd = if msRawAd > 0.001 then msUtAd / msRawAd else 1.0
      val () = printMdRow ("8. UnitTensor matmul + gradTensor (64x64)", "vs raw Tensor+AD", msUtAd,
                           fmtRate (ratePerSec (10.0, msUtAd), "step"),
                           "raw=" ^ fmt 1 msRawAd ^ "ms (" ^ fmt 2 ratioAd ^ "x), sum=" ^ fmt 1 rUtAd)

      val total = msStatic + msDyn + msEx + msVec + msUnc + msStd + msPi + msUtAd
    in
      printMdRow ("TOTAL (all 8 unit benchmarks)", "M16 suite", total, "-",
                  "deterministic offline lib/units + lib/units/tensor")
    end
end

structure UnitsBenchMain =
  Main (struct val name = "units/bench" val tests = UnitsBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then UnitsBench.runBench ()
    else UnitsBenchMain.main ()
  end
