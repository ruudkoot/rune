(* libraries: test/unit random rational tensor *)
(* Performance benchmark and smoke-test suite for `lib/tensor`
 * (docs/plans/lib/tensor.md, M15):
 *
 * - Default invocation (no `--bench` arg) runs fast (< 5s) unit smoke checks
 *   under `Test.describe "tensor/bench"` + `Main` for `bin/rune-test`.
 * - Passing `--bench` runs the full benchmark workloads:
 *   1. Contiguous ufuncs (`exp`, `sin`, `fma`) on `100,000` `f64` elements
 *   2. Blocked pure-SML `Blas.gemm` (`64^3`, `128^3`, `256^3`)
 *   3. `Lapack` factorizations (`lu`, `qr`, `svd`, `eigh` at `48x48`)
 *   4. `Einsum` (`Optimal` matrix-chain and batched attention contraction)
 *   5. `TensorOptimize` (`lbfgs` and `lbfgsB` on quadratic objectives)
 *)

structure TensorBench =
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
    if opsPerSec >= 1.0e9 then
      fmt 2 (opsPerSec / 1.0e9) ^ " G " ^ unitLabel ^ "/s"
    else if opsPerSec >= 1.0e6 then
      fmt 2 (opsPerSec / 1.0e6) ^ " M " ^ unitLabel ^ "/s"
    else if opsPerSec >= 1.0e3 then
      fmt 1 (opsPerSec / 1.0e3) ^ " k " ^ unitLabel ^ "/s"
    else
      fmt 1 opsPerSec ^ " " ^ unitLabel ^ "/s"

  fun printMdHeader () : unit = (
    print "Tensor Benchmark Suite\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (20, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (22, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (20, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Shared Benchmark Kernels ---- *)

  fun makeRandMat (seed : Word64.word, m : int, n : int) : Tensor.f64 =
    let
      val (t, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [m, n] (Random.fromSeed seed)
    in
      t
    end

  fun makeSpdMat (seed : Word64.word, n : int) : Tensor.f64 =
    let
      val a = makeRandMat (seed, n, n)
      val at = Tensor.transpose2d a
      val sym = Tensor.add (a, at)
      val diagShift = Tensor.map TensorDtype.f64 (fn x => x * Real.fromInt (2 * n)) (Tensor.identity TensorDtype.f64 n)
    in
      Tensor.add (Blas.matmul (sym, sym), diagShift)
    end

  fun runUfuncKernel (n : int) : real =
    let
      val (x, g1) = Tensor.randUniform {low = 0.1, high = 2.0} [n] (Random.fromSeed 0w11)
      val (y, _) = Tensor.randUniform {low = ~1.0, high = 1.0} [n] g1
      val z = Tensor.fma (Tensor.exp x, Tensor.sin y, x)
    in
      Tensor.item (Tensor.sum {axes = NONE, keepdims = false} z)
    end

  fun runGemmKernel (n : int) : Tensor.f64 =
    let
      val a = makeRandMat (0w21, n, n)
      val b = makeRandMat (0w22, n, n)
    in
      Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans,
                 alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}
    end

  fun runLapackKernel (n : int) =
    let
      val a = makeRandMat (0w31, n, n)
      val spd = makeSpdMat (0w32, n)
      val luRes = Lapack.lu a
      val qrRes = Lapack.qr {mode = Lapack.QrReduced} a
      val svdRes = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} a
      val eighRes = Lapack.eigh {uplo = Lapack.Upper} spd
    in
      (luRes, qrRes, svdRes, eighRes)
    end

  fun runEinsumKernel (b : int, h : int, s : int, d : int) : Tensor.f64 =
    let
      val (q, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [b, h, s, d] (Random.fromSeed 0w41)
      val (k, g2) = Tensor.randNormal {mean = 0.0, std = 1.0} [b, h, s, d] g1
      val (v, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [b, h, s, d] g2
    in
      Einsum.einsumWith {strategy = Einsum.Optimal} ("bhqd,bhkd,bhkv->bhqv", [q, k, v])
    end

  fun runOptimizeKernel (n : int) =
    let
      val target = makeRandMat (0w51, 1, n)
      fun obj x =
        let val d = Tensor.sub (x, target)
        in 0.5 * Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (d, d))) end
      fun grad x = Tensor.sub (x, target)
      val init = Tensor.zeros TensorDtype.f64 [1, n]
      val res = TensorOptimize.lbfgs {
        objective = obj, grad = grad, initial = init,
        historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~12, maxIter = 50
      }
      val svd3 = Lapack.svd3x3 (makeRandMat (0w52, 3, 3))
    in
      (res, svd3)
    end

  (* ---- Fast Smoke Checks (< 5s total in `bin/rune-test`) ---- *)

  fun smokeUfunc () =
    let
      val total = runUfuncKernel 1000
    in
      Expect.that ("smoke ufunc finite", Real.isFinite total)
    end

  fun smokeGemm () =
    let
      val c = runGemmKernel 32
    in
      Expect.that ("smoke dgemm 32x32 shape", Tensor.shape c = [32, 32]);
      Expect.that ("smoke dgemm 32x32 finite", Tensor.item (Tensor.all {axes = NONE, keepdims = false} (Tensor.isFinite c)))
    end

  fun smokeLapack () =
    let
      val (luR, qrR, svdR, eighR) = runLapackKernel 16
    in
      Expect.that ("smoke lu 16x16", Tensor.shape (#u luR) = [16, 16]);
      Expect.that ("smoke qr 16x16", Tensor.shape (#r qrR) = [16, 16]);
      Expect.that ("smoke svd 16x16", Tensor.shape (#s svdR) = [16]);
      Expect.that ("smoke eigh 16x16", Tensor.shape (#values eighR) = [16])
    end

  fun smokeEinsum () =
    let
      val out = runEinsumKernel (2, 2, 6, 4)
    in
      Expect.that ("smoke einsum attention shape", Tensor.shape out = [2, 2, 6, 4])
    end

  fun smokeOptimize () =
    let
      val (res, svd3) = runOptimizeKernel 4
    in
      Expect.that ("smoke lbfgs converged", #converged res);
      Expect.that ("smoke svd3x3 shape", Tensor.shape (#u svd3) = [3, 3])
    end

  val tests =
    Test.describe "tensor/bench"
      [Test.it "smoke/ufunc" smokeUfunc,
       Test.it "smoke/gemm" smokeGemm,
       Test.it "smoke/lapack" smokeLapack,
       Test.it "smoke/einsum" smokeEinsum,
       Test.it "smoke/optimize" smokeOptimize]

  (* ---- Full Benchmark Runner (`--bench`) ---- *)

  fun runBench () : unit =
    let
      val () = printMdHeader ()

      val (uVal, msU) = timeMs (fn () => runUfuncKernel 100000)
      val () = printMdRow ("1. Contiguous ufunc (exp,sin,fma)", "100k f64", msU,
                           fmtRate (ratePerSec (100000.0, msU), "elem"),
                           "sum=" ^ fmt 2 uVal)

      fun benchGemm n =
        let
          val a = makeRandMat (0w21, n, n)
          val b = makeRandMat (0w22, n, n)
          val (c, ms) = timeMs (fn () =>
            Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans,
                       alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE})
          val dn = Real.fromInt n
          val flops = 2.0 * dn * dn * dn
          val _ = c
        in
          printMdRow ("2. Blocked Blas.gemm", Int.toString n ^ "^3 f64", ms,
                      fmtRate (ratePerSec (flops, ms), "FLOP"),
                      "pure-SML 4x4 kernel");
          ms
        end
      val msG64 = benchGemm 64
      val msG128 = benchGemm 128
      val msG256 = benchGemm 256

      val (_, msLap) = timeMs (fn () => runLapackKernel 48)
      val () = printMdRow ("3. Lapack (lu, qr, svd, eigh)", "48x48 f64", msLap,
                           fmtRate (ratePerSec (4.0, msLap), "decomp"),
                           "all 4 factorizations")

      val (eOut, msEin) = timeMs (fn () => runEinsumKernel (4, 4, 16, 16))
      val () = printMdRow ("4. Einsum Optimal (attention)", "[4,4,16,16]", msEin,
                           fmtRate (ratePerSec (1.0, msEin), "contract"),
                           "out=" ^ Int.toString (Tensor.size eOut) ^ " elems")

      val ((optRes, _), msOpt) = timeMs (fn () => runOptimizeKernel 16)
      val () = printMdRow ("5. TensorOptimize (L-BFGS) + svd3x3", "16-D f64", msOpt,
                           fmtRate (ratePerSec (1.0, msOpt), "solve"),
                           "iters=" ^ Int.toString (#iterations optRes))

      val total = msU + msG64 + msG128 + msG256 + msLap + msEin + msOpt
    in
      printMdRow ("TOTAL (all tensor benchmarks)", "M15 suite", total, "-",
                  "pure-SML lib/tensor")
    end
end

structure TensorBenchMain =
  Main (struct val name = "tensor/bench" val tests = TensorBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then TensorBench.runBench ()
    else TensorBenchMain.main ()
  end
