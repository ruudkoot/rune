(* libraries: test/unit rational *)
(* Performance benchmark and smoke-test suite for lib/realinf
 * (docs/plans/lib/realinf.md, M16):
 *
 * - Default invocation (no --bench arg) runs fast (< 5s) unit smoke checks
 *   under Test.describe "realinf/bench" + Main for `make test-lib`.
 * - Passing `--bench` runs the full -O2 benchmark workloads:
 *   1,000- and 10,000-digit pi/e/eulerGamma/zeta(3), 500-digit elementary &
 *   special functions + Weierstrass wp, 30x30 certified Hilbert matrix solve,
 *   LLL/PSLQ, and tanh-sinh singular quadrature.
 *)

structure RealInfBench =
struct
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure SB = SpecialBall
  structure BL = BallLinAlg
  structure BC = BallCalc
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  (* ---- Formatting and Timing Helpers ---- *)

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
    print "RealInf Benchmark Suite\n\n";
    print ("| " ^ padR (44, "Workload") ^ " | " ^ padR (22, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Output / Details |\n");
    print ("|" ^ CharVector.tabulate (46, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|------------------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (44, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Shared Benchmark Kernels ---- *)

  fun runConstantsKernel (prec : int) =
    let
      val () = RC.clearCache ()
      val p = RC.pi prec
      val e = RC.e prec
      val g = RC.eulerGamma prec
      val z3 = RC.apery prec
    in
      (p, e, g, z3)
    end

  fun runElemSpecialKernel (prec : int) =
    let
      val x = RB.fromRational prec (q (7, 10))
      val ex = RE.exp prec x
      val sx = RE.sin prec x
      val lx = RE.ln prec (RB.fromRational prec (q (17, 10)))
      val gm = SB.gammaReal prec x
      val bj = SB.besselJReal prec (RB.fromRational prec (q (3, 2)), RB.fromInt 5)
      val lw = SB.lambertWReal prec (0, RB.fromRational prec (q (5, 2)))
      val zw = CB.fromRationalPair prec (q (3, 10), q (1, 5))
      val tau = CB.fromRationalPair prec (q (1, 4), q (6, 5))
      val wp = SB.weierstrassP prec (zw, tau)
    in
      (ex, sx, lx, gm, bj, lw, wp)
    end

  fun makeHilbertMat (prec : int, n : int) : BL.real_mat * BL.real_mat =
    let
      val hRows = List.tabulate (n, fn i =>
        List.tabulate (n, fn j => RB.fromRational prec (q (1, i + j + 1))))
      val xTrue = List.tabulate (n, fn i => [RB.fromInt (i + 1)])
      val h = BL.realMat hRows
      val b = BL.realMul prec (h, BL.realMat xTrue)
    in
      (h, b)
    end

  fun runHilbertKernel (prec : int, n : int) : BL.real_mat option =
    let
      val (h, b) = makeHilbertMat (prec, n)
    in
      BL.realSolve prec (h, b)
    end

  fun runLllPslqKernel (lllPrec : int, pslqPrec : int) =
    let
      val basis =
        [[z 1, z 0, z 0, z 0, z 0, z 0, z 0, z 104729],
         [z 0, z 1, z 0, z 0, z 0, z 0, z 0, z 104723],
         [z 0, z 0, z 1, z 0, z 0, z 0, z 0, z 104717],
         [z 0, z 0, z 0, z 1, z 0, z 0, z 0, z 104711],
         [z 0, z 0, z 0, z 0, z 1, z 0, z 0, z 104707],
         [z 0, z 0, z 0, z 0, z 0, z 1, z 0, z 104701],
         [z 0, z 0, z 0, z 0, z 0, z 0, z 1, z 104693],
         [z 0, z 0, z 0, z 0, z 0, z 0, z 0, z 200003]]
      val red = BL.lllReduce {prec = lllPrec, delta = q (3, 4)} basis
      val pi4 = RB.mul pslqPrec (RC.pi pslqPrec, RB.fromRational pslqPrec (q (1, 4)))
      val a5 = RE.atan pslqPrec (RB.fromRational pslqPrec (q (1, 5)))
      val a239 = RE.atan pslqPrec (RB.fromRational pslqPrec (q (1, 239)))
      val rel = BL.pslq {prec = pslqPrec, maxSteps = 200, maxCoeffBits = 32} [pi4, a5, a239]
    in
      (red, rel)
    end

  fun runTanhSinhKernel (prec : int, tolBits : int) : RealBall.t =
    let
      val opts = {prec = prec, relTolBits = tolBits, absTolBits = tolBits,
                  maxEvals = 16384, maxDepth = 12}
      fun f p' x' = RB.mul p' (RE.ln p' x', RB.rsqrt p' x')
    in
      BC.integrateRealTanhSinh opts (f, RB.zero, RB.one)
    end

  (* ---- Fast Smoke Tests (< 5s total in `make test-lib`) ---- *)

  fun smokeConstants () =
    let
      val (p, e, g, z3) = runConstantsKernel 128
    in
      Expect.that ("smoke pi finite", RB.isFinite p andalso RB.relAccuracyBits p >= 110);
      Expect.that ("smoke e finite", RB.isFinite e andalso RB.relAccuracyBits e >= 110);
      Expect.that ("smoke gamma finite", RB.isFinite g andalso RB.relAccuracyBits g >= 110);
      Expect.that ("smoke zeta(3) finite", RB.isFinite z3 andalso RB.relAccuracyBits z3 >= 110)
    end

  fun smokeElemSpecial () =
    let
      val (ex, sx, lx, gm, bj, lw, wp) = runElemSpecialKernel 96
    in
      Expect.that ("smoke exp", RB.isFinite ex);
      Expect.that ("smoke sin", RB.isFinite sx);
      Expect.that ("smoke ln", RB.isFinite lx);
      Expect.that ("smoke gamma", RB.isFinite gm);
      Expect.that ("smoke besselJ", RB.isFinite bj);
      Expect.that ("smoke lambertW", RB.isFinite lw);
      Expect.that ("smoke weierstrassP", CB.isFinite wp)
    end

  fun smokeHilbertLllPslq () =
    let
      val solOpt = runHilbertKernel (128, 6)
      val (red, relOpt) = runLllPslqKernel (128, 192)
    in
      Expect.that ("smoke hilbert 6x6 solved", Option.isSome solOpt);
      Expect.eq Int.toString ("smoke lll 8x8 rows", 8, fn () => List.length red);
      Expect.that ("smoke pslq machin", Option.isSome relOpt)
    end

  fun smokeTanhSinh () =
    let
      val iv = runTanhSinhKernel (96, 60)
    in
      Expect.that ("smoke tanh-sinh ln(x)/sqrt(x) = -4",
        RB.isFinite iv andalso RB.contains (iv, RB.fromInt ~4))
    end

  val tests =
    Test.describe "realinf/bench"
      [Test.it "smoke/constants" smokeConstants,
       Test.it "smoke/elem-and-special" smokeElemSpecial,
       Test.it "smoke/hilbert-lll-pslq" smokeHilbertLllPslq,
       Test.it "smoke/tanh-sinh" smokeTanhSinh]

  (* ---- Full -O2 Benchmark Runner (`--bench`) ---- *)

  fun runBench () : unit =
    let
      val () = printMdHeader ()

      val (c1k, ms1k) = timeMs (fn () => runConstantsKernel 3322)
      val () =
        if not (RB.isFinite (#1 c1k) andalso RB.isFinite (#2 c1k) andalso
                RB.isFinite (#3 c1k) andalso RB.isFinite (#4 c1k)) then
          raise Fail "1k constants returned non-finite ball"
        else ()
      val () = printMdRow ("1a. RealConst (pi,e,gamma,zeta(3))", "1,000 digits (3322b)", ms1k,
                           fmtRate (ratePerSec (4.0, ms1k), "const"),
                           "acc=" ^ Int.toString (RB.relAccuracyBits (#1 c1k)) ^ "/"
                           ^ Int.toString (RB.relAccuracyBits (#4 c1k)) ^ "b")

      val (c10k, ms10k) = timeMs (fn () => runConstantsKernel 33220)
      val () =
        if not (RB.isFinite (#1 c10k) andalso RB.isFinite (#2 c10k) andalso
                RB.isFinite (#3 c10k) andalso RB.isFinite (#4 c10k)) then
          raise Fail "10k constants returned non-finite ball"
        else ()
      val () = printMdRow ("1b. RealConst (pi,e,gamma,zeta(3))", "10,000 digits (33220b)", ms10k,
                           fmtRate (ratePerSec (4.0, ms10k), "const"),
                           "acc=" ^ Int.toString (RB.relAccuracyBits (#1 c10k)) ^ "/"
                           ^ Int.toString (RB.relAccuracyBits (#4 c10k)) ^ "b")

      val (es500, msEs) = timeMs (fn () => runElemSpecialKernel 1661)
      val () = printMdRow ("2. elem + special + Weierstrass wp", "500 digits (1661b)", msEs,
                           fmtRate (ratePerSec (7.0, msEs), "eval"),
                           "wp acc=" ^ Int.toString (CB.relAccuracyBits (#7 es500)) ^ "b")

      val (h30, msH30) = timeMs (fn () => runHilbertKernel (384, 30))
      val h30Info =
        case h30 of
          SOME sol =>
            let val x0 = BL.realSub (sol, 0, 0)
            in "x0=" ^ RB.toBallString (6, x0) ^ ", acc=" ^ Int.toString (RB.relAccuracyBits x0) ^ "b" end
        | NONE => "NONE"
      val () = printMdRow ("3. Rump-verified Hilbert matrix solve", "30x30 at 384b", msH30,
                           fmtRate (ratePerSec (1.0, msH30), "solve"),
                           h30Info)

      val ((red8, relM), msLat) = timeMs (fn () => runLllPslqKernel (192, 256))
      val () = printMdRow ("4. LLL (8x8) + PSLQ (Machin)", "192b / 256b", msLat,
                           fmtRate (ratePerSec (2.0, msLat), "op"),
                           "rows=" ^ Int.toString (List.length red8) ^ ", pslq="
                           ^ (if Option.isSome relM then "ok" else "NONE"))

      val (tsVal, msTs) = timeMs (fn () => runTanhSinhKernel (160, 110))
      val () = printMdRow ("5. tanh-sinh int_0^1 ln(x)/sqrt(x)", "160b / 110b tol", msTs,
                           fmtRate (ratePerSec (1.0, msTs), "int"),
                           RB.toBallString (8, tsVal) ^ ", acc=" ^ Int.toString (RB.relAccuracyBits tsVal) ^ "b")

      val total = ms1k + ms10k + msEs + msH30 + msLat + msTs
    in
      printMdRow ("TOTAL (all realinf benchmarks)", "M16 suite", total, "-",
                  "deterministic offline lib/realinf")
    end
end

structure RealInfBenchMain =
  Main (struct val name = "realinf/bench" val tests = RealInfBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then RealInfBench.runBench ()
    else RealInfBenchMain.main ()
  end
