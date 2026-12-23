(* libraries: test/unit rational random math/algebra math/float math/stats math/realinf math/nt math/poly math/padic math/linalg math/nf math/csa math/curve math/modform math/lfun compat/pari *)
(* M33 benchmark and fast smoke suite across all lib/math/* and lib/compat/pari
 * libraries (docs/plans/math/pari.md, M33):
 *
 * - Default invocation (no --bench arg) runs fast (< 5s) unit smoke checks
 *   under Test.describe "math/bench" + Main for `make test-lib`.
 * - Passing `--bench` runs the full -O2 benchmark table across:
 *   NT factoring/ECPP, Poly multiplication/factoring, p-adic arithmetic,
 *   Lattice/LLL/HNF, Number field/Class group, CSA, Elliptic curve
 *   SEA/height/BSD, Hyperelliptic/Genus-2, Modular forms/symbols,
 *   Motivic L-functions/HGM, and Pari facade dispatch.
 *)

structure MathBench =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure IP = IntPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure RM = RatMat
  structure PF = PolyFactor
  structure BA = BallAnalysis
  structure LS = LSeries
  structure MF = ModForm
  structure MS = ModSym
  structure PG = PariGen

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intPoly (cs : int list) : IP.t =
    IP.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPolyVec (cs : int list) : R.t vector =
    PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.fromList (List.map R.fromInt cs))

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
    print "Math & PARI Compatibility Benchmark Suite (-O2)\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (24, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Output / Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (26, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|------------------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (24, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Shared Benchmark Kernels ---- *)

  fun runNtKernel (nStr : string, primeStr : string, piBound : int) =
    let
      val nVal = Option.valOf (IntInf.fromString nStr)
      val pVal = Option.valOf (IntInf.fromString primeStr)
      val fac = FactorInt.factorInt nVal
      val certOpt = Prime.provePrime pVal
      val certOk =
        case certOpt of
          SOME c => Prime.verifyCert c
        | NONE => false
      val piVal = Prime.primePi (z piBound)
    in
      (fac, certOk, piVal)
    end

  fun runPolyKernel (deg : int, rootPrec : int) =
    let
      val a = IP.fromCoeffs (Vector.tabulate (deg + 1, fn i => z ((i * 7 + 3) mod 29 - 14)))
      val b = IP.fromCoeffs (Vector.tabulate (deg + 1, fn i => z ((i * 11 + 5) mod 31 - 15)))
      val prod = IP.mul (a, b)
      (* Swinnerton-Dyer-like / product polynomial for factoring + roots *)
      val f1 = intPoly [~2, 0, 1]
      val f2 = intPoly [~3, 0, 1]
      val f3 = intPoly [1, 1, 1, 0, 1]
      val comp = IP.mul (IP.mul (f1, f2), IP.add (f3, IP.x))
      val (_, facs) = PF.factorIntPoly comp
      val rts = PF.rootsComplex rootPrec (RP.fromIntPoly (intPoly [~1, 0, 0, 0, 1]))
    in
      (IP.degree prod, List.length facs, List.length rts)
    end

  fun runPadicKernel (relPrec : int) =
    let
      val f7 = Padic.makeField (z 7)
      val x = Padic.fromInt (f7, z 7, relPrec)
      val u = Padic.fromInt (f7, z 8, relPrec)
      val ex = Padic.exp (f7, x)
      val lg = Padic.log (f7, u)
      val sq = Padic.sqrtOpt (f7, Padic.fromInt (f7, z 2, relPrec))
      val gm = Padic.gamma (f7, Padic.fromInt (f7, z 10, relPrec))
      val p = intPoly [~2, 0, 1]
      val pFacs = PadicPoly.factorPadic (f7, p, relPrec)
    in
      (Padic.valuation ex, Padic.valuation lg, Option.isSome sq, Padic.valuation gm, List.length pFacs)
    end

  fun runLinalgKernel (dim : int) =
    let
      val m = IM.tabulate (dim, dim, fn (i, j) =>
        if i = j then z (i + 7)
        else if j = dim - 1 then z (100003 - i * 17)
        else z ((i * 3 + j * 5) mod 11 - 5))
      val h = IM.hnf m
      val u = Lattice.lll {delta = q (3, 4), removeDeps = false} m
      val gram = IM.mul (IM.transpose u, u)
      val minRes = Lattice.qfMinim {gram = gram, boundOpt = NONE, maxVecsOpt = SOME 16}
    in
      (IM.sub (h, 0, 0), #count minRes, #maxNorm minRes)
    end

  fun runNfKernel (prec : int) =
    let
      (* x^3 - x - 1 (disc = -23) and Q(sqrt(229)) *)
      val p3 = intPoly [~1, ~1, 0, 1]
      val k3 = Nf.init {poly = p3, prec = prec, partialMaxOrder = false}
      val (redP, _) = Nf.polRedAbs (intPoly [~1, ~2, 0, 1])
      val bQuad = Bnf.certify (Bnf.init {poly = intPoly [~229, 0, 1], prec = prec, tech = NONE})
      val {group = cl, ...} = Bnf.classGroup bQuad
      val reg = Bnf.regulator bQuad
    in
      (Nf.fieldDisc k3, IP.degree redP, AbelianGroup.order cl, reg)
    end

  fun runCsaKernel () =
    let
      val k = Nf.init {poly = intPoly [1, 0, 1], prec = 64, partialMaxOrder = false}
      val a = CsAlg.initQuaternion {
        center = k,
        a = Nf.algToBasis (k, RP.const (R.fromInt ~1)),
        b = Nf.algToBasis (k, RP.fromCoeffs (Vector.fromList [R.zero, R.fromInt 1])),
        maxOrder = true
      }
      val ram = CsAlg.ramifiedPlaces a
      val spl = CsAlg.isSplit a
      val disc = CsAlg.disc a
    in
      (List.length ram, spl, disc)
    end

  fun runEllKernel (pCard : IntInf.int, prec : int) =
    let
      (* Cremona 37a1: y^2 + y = x^3 - x (rank 1, generator (0, 0)) *)
      val e37 = Ell.initQ {
        model = {a1 = R.zero, a2 = R.zero, a3 = R.one, a4 = R.fromInt ~1, a6 = R.zero},
        prec = prec
      }
      val gr = Ell.globalRed e37
      val h = Ell.height prec (e37, Ell.Affine (R.zero, R.zero))
      val bsdVal = Ell.bsd prec e37
      val ar = Ell.analyticRank prec (e37, NONE)
      val fp = FiniteField.init (pCard, 1)
      val eFf = Ell.initFf (fp, {
        a1 = FiniteField.zero fp,
        a2 = FiniteField.zero fp,
        a3 = FiniteField.one fp,
        a4 = FiniteField.ofInt (fp, z ~1),
        a6 = FiniteField.zero fp
      })
      val card = Ell.cardFf (MathData.defaultConfig, eFf)
    in
      (#conductor gr, h, bsdVal, #rank (#value ar), card)
    end

  fun runHyperellKernel (pFrob : IntInf.int) =
    let
      (* Genus 2 curve y^2 + (x^3 + x + 1) y = x^5 + x^4 *)
      val c : R.t Hyperell.curve = {
        p = ratPolyVec [0, 0, 0, 0, 1, 1],
        q = ratPolyVec [1, 1, 0, 1]
      }
      val ig = Hyperell.genus2Igusa c
      val red = Hyperell.genus2Red (c, NONE)
      val cp = Hyperell.genus2CharPoly (c, pFrob)
    in
      (#j10 ig, #conductor red, IP.degree cp)
    end

  fun runModFormKernel (level : int, weight : int, nHecke : int) =
    let
      val g = ZnStar.init (z level)
      val chi = ZnStar.conreyChar (g, z 1)
      val sp = MF.init ({level = level, weight = R.fromInt weight, nebentypus = (g, chi)}, MF.NewCuspidal)
      val eigs = MF.eigenBasis sp
      val hm = MF.heckeMat (sp, nHecke)
      val ms = MS.init {level = level, weight = weight, sign = 1}
      val subs = MS.split (ms, SOME (MS.newSpace ms), NONE)
      val qExp =
        case subs of
          s :: _ => MS.qExpansion (ms, s, 8)
        | [] => Vector.fromList []
    in
      (List.length eigs, RM.rows hm, List.length subs, Vector.length qExp)
    end

  fun runLFunHgmKernel (prec : int, nTerms : int) =
    let
      val e11 = Ell.initQ {
        model = {a1 = R.zero, a2 = R.fromInt ~1, a3 = R.one, a4 = R.fromInt ~10, a6 = R.fromInt ~20},
        prec = prec
      }
      val lf = LFun.fromEll e11
      val sp = LFun.toSpec lf
      val box : LS.domain_box = {
        center = RB.one,
        halfWidth = RB.fromRational prec (q (1, 2)),
        tMax = RB.fromInt 2,
        derivOrder = 0
      }
      val ld = LS.init prec (sp, box)
      val l1 = LS.eval prec (ld, CB.one, 0)
      val h = Hgm.init ([4], [1, 1])
      val cs = Hgm.coefs (h, q (1, 2), nTerms)
      val ef = Hgm.eulerFactor (h, q (1, 2), z 7)
    in
      (#value l1, Vector.length cs, IP.degree ef)
    end

  fun runPariFacadeKernel (nStr : string) =
    let
      val ctx = PG.defaultCtx
      val nVal = Option.valOf (IntInf.fromString nStr)
      val fRes = Pari.factorint ctx [PG.GInt nVal]
      val eGen = Pari.ellinit ctx [PG.GVec (Vector.fromList [
        PG.GInt (z 0), PG.GInt (z ~1), PG.GInt (z 1), PG.GInt (z ~10), PG.GInt (z ~20)
      ])]
      val ap7 = Pari.ellap ctx [eGen, PG.GInt (z 7)]
    in
      (PG.typeName fRes, PG.toIntOpt ap7)
    end

  (* ---- Fast Smoke Tests (< 5s total in `make test-lib`) ---- *)

  fun smokeNtPolyPadic () =
    let
      val (fac, certOk, piVal) = runNtKernel ("600851475143", "1000003", 1000)
      val (pDeg, nFacs, nRoots) = runPolyKernel (32, 64)
      val (_, _, isSq, _, nPFacs) = runPadicKernel 8
    in
      Expect.eq IntInf.toString ("smoke factorBack",
        Option.valOf (IntInf.fromString "600851475143"),
        fn () => FactorInt.factorBack fac);
      Expect.that ("smoke ECPP cert valid", certOk);
      Expect.eq IntInf.toString ("smoke pi(1000)", z 168, fn () => piVal);
      Expect.eq Int.toString ("smoke poly mul deg", 64, fn () => pDeg);
      Expect.that ("smoke poly factors >= 3", nFacs >= 3);
      Expect.eq Int.toString ("smoke 4 complex roots", 4, fn () => nRoots);
      Expect.that ("smoke sqrt(2) in Q_7", isSq);
      Expect.that ("smoke padic factors >= 1", nPFacs >= 1)
    end

  fun smokeLinalgNfCsa () =
    let
      val (h00, mCnt, _) = runLinalgKernel 6
      val (discK, redDeg, clOrd, reg) = runNfKernel 64
      val (_, _, discA) = runCsaKernel ()
    in
      Expect.that ("smoke HNF positive pivot", IntInf.> (h00, z 0));
      Expect.that ("smoke qfMinim non-empty", IntInf.> (mCnt, z 0));
      Expect.eq IntInf.toString ("smoke disc(x^3-x-1)", z ~23, fn () => discK);
      Expect.eq Int.toString ("smoke polRedAbs deg", 3, fn () => redDeg);
      Expect.eq IntInf.toString ("smoke cl(Q(sqrt(229)))", z 3, fn () => clOrd);
      Expect.that ("smoke regulator finite", RB.isFinite reg);
      Expect.that ("smoke CSA disc nonzero", discA <> z 0)
    end

  fun smokeCurveModformLfun () =
    let
      val (condE, hPt, bsdV, rnk, card) = runEllKernel (z 101, 64)
      val (j10, condG2, degCp) = runHyperellKernel (z 11)
      val (nEigs, hRows, nSubs, qLen) = runModFormKernel (11, 2, 3)
      val (l1Val, nHgm, degEf) = runLFunHgmKernel (64, 15)
      val (tName, ap7Opt) = runPariFacadeKernel "1234567891"
    in
      Expect.eq IntInf.toString ("smoke Ell 37a1 conductor", z 37, fn () => condE);
      Expect.that ("smoke Ell height positive", RB.isPositive hPt);
      Expect.that ("smoke Ell BSD finite", RB.isFinite bsdV);
      Expect.eq Int.toString ("smoke Ell 37a1 rank", 1, fn () => rnk);
      Expect.that ("smoke Ell card F_101 Hasse", IntInf.> (card, z 80) andalso IntInf.< (card, z 123));
      Expect.that ("smoke Hyperell j10 nonzero", not (R.isZero j10));
      Expect.that ("smoke Hyperell conductor > 0", IntInf.> (condG2, z 0));
      Expect.eq Int.toString ("smoke Hyperell charpoly deg", 4, fn () => degCp);
      Expect.eq Int.toString ("smoke S_2(11) eigenforms", 1, fn () => nEigs);
      Expect.eq Int.toString ("smoke S_2(11) heckeMat", 1, fn () => hRows);
      Expect.that ("smoke ModSym split >= 1", nSubs >= 1 andalso qLen = 8);
      Expect.that ("smoke L(11a1, 1) finite", CB.isFinite l1Val);
      Expect.eq Int.toString ("smoke HGM coefs len", 15, fn () => nHgm);
      Expect.that ("smoke HGM eulerFactor deg >= 1", degEf >= 1);
      Expect.eq (fn s => s) ("smoke Pari.factorint t_MAT", "t_MAT", fn () => tName);
      Expect.eq IntInf.toString ("smoke Pari.ellap 11a1 at 7", z ~2, fn () => Option.valOf ap7Opt)
    end

  val tests =
    Test.describe "math/bench"
      [Test.it "smoke/nt-poly-padic" smokeNtPolyPadic,
       Test.it "smoke/linalg-nf-csa" smokeLinalgNfCsa,
       Test.it "smoke/curve-modform-lfun" smokeCurveModformLfun]

  (* ---- Full -O2 Benchmark Runner (`--bench`) ---- *)

  fun runBench () : unit =
    let
      val () = printMdHeader ()

      val ((fac, certOk, piVal), msNt) = timeMs (fn () =>
        runNtKernel ("1000000007000000021", "100000000000000003", 100000))
      val () = printMdRow ("1. NT factoring + ECPP + pi(1e5)", "60b factor / 57b ECPP", msNt,
                           fmtRate (ratePerSec (3.0, msNt), "op"),
                           "facs=" ^ Int.toString (List.length (#factors fac))
                           ^ ", ecpp=" ^ Bool.toString certOk
                           ^ ", pi=" ^ IntInf.toString piVal)

      val ((pDeg, nFacs, nRoots), msPoly) = timeMs (fn () => runPolyKernel (256, 96))
      val () = printMdRow ("2. Poly mul + Z[x] factor + roots", "deg 256 mul / 96b roots", msPoly,
                           fmtRate (ratePerSec (3.0, msPoly), "op"),
                           "deg=" ^ Int.toString pDeg
                           ^ ", facs=" ^ Int.toString nFacs
                           ^ ", roots=" ^ Int.toString nRoots)

      val ((vExp, vLog, isSq, _, nPFacs), msPadic) = timeMs (fn () => runPadicKernel 20)
      val () = printMdRow ("3. p-adic exp/log/gamma + factorPadic", "Q_7 precision O(7^20)", msPadic,
                           fmtRate (ratePerSec (5.0, msPadic), "op"),
                           "vExp=" ^ Int.toString vExp
                           ^ ", vLog=" ^ Int.toString vLog
                           ^ ", sq=" ^ Bool.toString isSq
                           ^ ", pfacs=" ^ Int.toString nPFacs)

      val ((h00, mCnt, _), msLat) = timeMs (fn () => runLinalgKernel 10)
      val () = printMdRow ("4. Lattice HNF + LLL + Fincke-Pohst", "10x10 matrix", msLat,
                           fmtRate (ratePerSec (3.0, msLat), "op"),
                           "hnf00=" ^ IntInf.toString h00
                           ^ ", minCnt=" ^ IntInf.toString mCnt)

      val ((discK, redDeg, clOrd, reg), msNf) = timeMs (fn () => runNfKernel 96)
      val () = printMdRow ("5. Number field + polRedAbs + Bnf.cert", "deg 3 & Q(sqrt(229))", msNf,
                           fmtRate (ratePerSec (3.0, msNf), "op"),
                           "disc=" ^ IntInf.toString discK
                           ^ ", cl=" ^ IntInf.toString clOrd
                           ^ ", reg=" ^ RB.toBallString (5, reg)
                           ^ ", redDeg=" ^ Int.toString redDeg)

      val ((nRam, spl, discA), msCsa) = timeMs runCsaKernel
      val () = printMdRow ("6. CSA quaternion + ramified + split", "over Q(i)", msCsa,
                           fmtRate (ratePerSec (3.0, msCsa), "op"),
                           "ram=" ^ Int.toString nRam
                           ^ ", split=" ^ Bool.toString spl
                           ^ ", disc=" ^ IntInf.toString discA)

      val ((condE, _, bsdV, rnk, card), msEll) = timeMs (fn () => runEllKernel (z 10007, 96))
      val () = printMdRow ("7. Elliptic SEA + height + BSD + rank", "37a1 / F_10007", msEll,
                           fmtRate (ratePerSec (5.0, msEll), "op"),
                           "N=" ^ IntInf.toString condE
                           ^ ", r=" ^ Int.toString rnk
                           ^ ", #E=" ^ IntInf.toString card
                           ^ ", bsd=" ^ RB.toBallString (5, bsdV))

      val ((_, condG2, degCp), msHyp) = timeMs (fn () => runHyperellKernel (z 17))
      val () = printMdRow ("8. Hyperelliptic Igusa + genus2red + Frob", "genus 2, p=17", msHyp,
                           fmtRate (ratePerSec (3.0, msHyp), "op"),
                           "N=" ^ IntInf.toString condG2
                           ^ ", cpDeg=" ^ Int.toString degCp)

      val ((nEigs, hRows, nSubs, qLen), msMf) = timeMs (fn () => runModFormKernel (23, 2, 5))
      val () = printMdRow ("9. ModForm eigenBasis + ModSym split", "S_2(Gamma_0(23))", msMf,
                           fmtRate (ratePerSec (4.0, msMf), "op"),
                           "eigs=" ^ Int.toString nEigs
                           ^ ", hMat=" ^ Int.toString hRows
                           ^ ", subs=" ^ Int.toString nSubs
                           ^ ", q=" ^ Int.toString qLen)

      val ((l1Val, nHgm, degEf), msLfun) = timeMs (fn () => runLFunHgmKernel (64, 30))
      val () = printMdRow ("10. LFun(11a1) + LSeries + HGM traces", "64b / 30 terms", msLfun,
                           fmtRate (ratePerSec (4.0, msLfun), "op"),
                           "L(1)=" ^ CB.toString {digits = 6, mode = RB.FmtMidpoint} l1Val
                           ^ ", hgm=" ^ Int.toString nHgm
                           ^ ", efDeg=" ^ Int.toString degEf)

      val ((tName, ap7Opt), msPari) = timeMs (fn () => runPariFacadeKernel "1000000007000000021")
      val () = printMdRow ("11. Pari facade factorint + ellap", "compat/pari dispatch", msPari,
                           fmtRate (ratePerSec (2.0, msPari), "op"),
                           "type=" ^ tName
                           ^ ", ap=" ^ IntInf.toString (Option.valOf ap7Opt))

      val total = msNt + msPoly + msPadic + msLat + msNf + msCsa + msEll + msHyp + msMf + msLfun + msPari
    in
      printMdRow ("TOTAL (all math benchmarks)", "M33 suite", total, "-",
                  "deterministic offline lib/math + compat/pari")
    end
end

structure MathBenchMain =
  Main (struct val name = "math/bench" val tests = MathBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then MathBench.runBench ()
    else MathBenchMain.main ()
  end
