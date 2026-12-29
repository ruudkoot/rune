(* M33 / Pillar 0 16 MiB fixed-heap bomb-resistance proof: verifies all 11
   adversarial bomb classes across lib/math/*, lib/sparse/exact, and
   lib/compat/pari/plot are cleanly rejected (MathError.Error /
   DrawRaster.RasterLimitError) or strictly bounded inside
   --heap-size 16777216 --heap-limit 16777216 without OOM or stack overflow:
     1. Giant-exponent factoring / ECPP / MathBudget exhaustion bomb
     2. Degree-10,000 polynomial / oversized matrix DoS bomb
     3. Deeply nested / malformed GP data-file bomb (MathData)
     4. Huge numbPart / partitions cap bomb
     5. Singular / degenerate elliptic curve (Ell) bomb
     6. Singular / degenerate genus-2 hyperelliptic curve (Hyperell) bomb
     7. High-level / high-weight ModForm / ModSym dimension bomb
     8. Unseparated BallAnalysis / LSeries / LFun divergence bomb
     9. Huge Ideal.list / NfTables enumeration cap bomb
    10. PariPlot extreme-sample / huge-dimension graphic bomb
    11. Pillar 0 GaloisRing / AlgClosure tower / SparseExactCore fill-limit bomb *)
structure MathBombBound =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure BF = BigFloat

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPolyVec (cs : int list) : R.t vector =
    PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.fromList (List.map R.fromInt cs))

  fun raisesMathKind (label : string, expected : MathError.kind, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn MathError.Error {kind, ...} => kind = expected | _ => false
    }

  fun raisesMathAny (label : string, kinds : MathError.kind list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn MathError.Error {kind, ...} => List.exists (fn k => k = kind) kinds
                    | _ => false
    }

  fun raisesRasterLimit (label : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn DrawRaster.RasterLimitError _ => true | _ => false
    }

  (* ---- Bomb 1: Giant-exponent factoring / ECPP / MathBudget exhaustion ---- *)

  fun testBomb1FactorAndEcppBudget () : bool =
    let
      val giant = IntInf.<< (z 1, Word.fromInt 70000)
      val optsStrict : FactorInt.opts = {
        prove = false,
        trialLimit = NONE,
        extraPrimes = [],
        budget = MathBudget.strict16MiB
      }
      val tightWorkBudget : MathBudget.t = {
        maxBits = 65536,
        maxDegree = 256,
        maxMatrixDim = 128,
        maxSeriesTerms = 256,
        maxIters = 100000,
        maxFactorWork = 5,
        maxDataBytes = 524288
      }
      val optsTightWork : FactorInt.opts = {
        prove = true,
        trialLimit = NONE,
        extraPrimes = [],
        budget = tightWorkBudget
      }
      (* 120-bit semiprime requiring ECM/rho work beyond maxFactorWork = 5 *)
      val p1 = Option.valOf (IntInf.fromString "1099511627791")
      val p2 = Option.valOf (IntInf.fromString "1099511627803")
      val p3 = Option.valOf (IntInf.fromString "1099511627813")
      val hardComp = IntInf.* (p1, IntInf.* (p2, p3))
      (* Fermat F_7 = 2^128 + 1 is composite: provePrime must return NONE cleanly *)
      val f7 = IntInf.+ (IntInf.<< (z 1, Word.fromInt 128), z 1)
      val certOpt = Prime.provePrime f7
    in
      raisesMathKind ("factor-70k-bits", MathError.Budget, fn () => FactorInt.factor optsStrict giant)
      andalso raisesMathKind ("factor-work-budget", MathError.Budget, fn () => FactorInt.factor optsTightWork hardComp)
      andalso raisesMathKind ("check-bits-16mib", MathError.Budget,
                fn () => MathBudget.checkBits (MathBudget.strict16MiB, "bomb1", 100000))
      andalso not (Option.isSome certOpt)
      andalso raisesMathKind ("regular-prime-nonprime", MathError.NotPrime, fn () => Prime.isRegularPrime (z 4))
      andalso raisesMathKind ("regular-prime-budget", MathError.Budget, fn () => Prime.isRegularPrime (z 1000003))
    end

  (* ---- Bomb 2: Degree-10,000 polynomial / oversized matrix DoS ---- *)

  fun testBomb2PolyAndMatrixDos () : bool =
    let
      val p5000 = IntPoly.fromCoeffs (Vector.tabulate (5001, fn i =>
        if i = 0 orelse i = 5000 then z 1 else z 0))
    in
      raisesMathKind ("intpoly-deg10000-mul", MathError.Budget, fn () => IntPoly.mul (p5000, p5000))
      andalso raisesMathKind ("check-degree-strict", MathError.Budget,
                fn () => MathBudget.checkDegree (MathBudget.strict16MiB, "bomb2", 10000))
      andalso raisesMathKind ("intmat-identity-600", MathError.Budget, fn () => IntMat.identity 600)
      andalso raisesMathKind ("intmat-zero-600", MathError.Budget, fn () => IntMat.zero (600, 600))
      andalso raisesMathKind ("ratmat-identity-600", MathError.Budget, fn () => RatMat.identity 600)
      andalso raisesMathKind ("ratmat-hilbert-600", MathError.Budget, fn () => RatMat.hilbert 600)
      andalso raisesMathKind ("intmat-permanent-35", MathError.Budget,
                fn () => IntMat.permanent (IntMat.identity 35))
      andalso raisesMathKind ("check-matdim-strict", MathError.Budget,
                fn () => MathBudget.checkMatrixDim (MathBudget.strict16MiB, "bomb2", 200, 200))
    end

  (* ---- Bomb 3: Deeply nested / malformed GP data-file bomb (MathData) ---- *)

  fun testBomb3MathDataBombs () : bool =
    let
      val deepVec = BombHarness.repeatStr ("[", 300) ^ "1" ^ BombHarness.repeatStr ("]", 300)
      val deepParens = BombHarness.repeatStr ("(", 300) ^ "1" ^ BombHarness.repeatStr (")", 300)
      val hugeText = BombHarness.repeatStr ("1+", 270000) ^ "1"
      val missingCfg : MathData.config = {
        dataDir = SOME "/nonexistent/rune-pari-data-bomb",
        budget = MathBudget.strict16MiB
      }
    in
      raisesMathKind ("mathdata-deep-vec", MathError.Budget,
        fn () => MathData.parseDatum (MathBudget.strict16MiB, deepVec))
      andalso raisesMathKind ("mathdata-deep-parens", MathError.Budget,
        fn () => MathData.parseDatum (MathBudget.strict16MiB, deepParens))
      andalso raisesMathKind ("mathdata-oversized-text", MathError.Budget,
        fn () => MathData.parseDatum (MathBudget.strict16MiB, hugeText))
      andalso raisesMathKind ("mathdata-empty", MathError.Domain,
        fn () => MathData.parseDatum (MathBudget.strict16MiB, ""))
      andalso raisesMathKind ("mathdata-unclosed-vec", MathError.Domain,
        fn () => MathData.parseDatum (MathBudget.strict16MiB, "[1, 2"))
      andalso raisesMathKind ("mathdata-unclosed-comment", MathError.Domain,
        fn () => MathData.parseDatum (MathBudget.strict16MiB, "/* unterminated"))
      andalso raisesMathKind ("mathdata-divzero", MathError.DivByZero,
        fn () => MathData.parseDatum (MathBudget.strict16MiB, "1/0"))
      andalso raisesMathKind ("mathdata-missing-pkg", MathError.DataMissing,
        fn () => MathData.loadPackageFile (missingCfg, MathData.EllData, "ell0"))
    end

  (* ---- Bomb 4: Huge numbPart / partitions cap bomb ---- *)

  fun testBomb4PartitionsAndBernoulli () : bool =
    let
      val p1000 = Comb.numbPart 1000
      val pNeg = Comb.numbPart ~1
      val prunedHuge = Comb.partitions {
        minPart = SOME 1,
        maxPart = SOME 5,
        minLen = SOME 1,
        maxLen = SOME 10
      } 1000000
      val badMinPart : Comb.part_opts = {
        minPart = SOME 0,
        maxPart = NONE,
        minLen = NONE,
        maxLen = NONE
      }
      val badMaxPart : Comb.part_opts = {
        minPart = NONE,
        maxPart = SOME ~1,
        minLen = NONE,
        maxLen = NONE
      }
    in
      IntInf.> (p1000, z 0)
      andalso pNeg = z 0
      andalso List.null prunedHuge
      andalso raisesMathKind ("partitions-minpart-0", MathError.Domain,
                fn () => Comb.partitions badMinPart 10)
      andalso raisesMathKind ("partitions-maxpart-neg", MathError.Domain,
                fn () => Comb.partitions badMaxPart 10)
      andalso raisesMathKind ("bernfrac-1000000", MathError.Budget, fn () => Comb.bernFrac 1000000)
      andalso raisesMathKind ("bernreal-neg", MathError.Domain, fn () => Comb.bernReal 64 ~1)
      andalso raisesMathKind ("factorial-neg", MathError.Domain, fn () => Comb.factorial ~1)
      andalso raisesMathKind ("harmonic-r0", MathError.Domain, fn () => Comb.harmonic (10, 0))
    end

  (* ---- Bomb 5: Singular / degenerate elliptic curve (Ell) bomb ---- *)

  fun testBomb5SingularElliptic () : bool =
    let
      val wZero : R.t Ell.weierstrass = {
        a1 = R.zero, a2 = R.zero, a3 = R.zero, a4 = R.zero, a6 = R.zero
      }
      val wNodal : R.t Ell.weierstrass = {
        a1 = R.zero, a2 = R.one, a3 = R.zero, a4 = R.zero, a6 = R.zero
      }
      val wDegenerate : R.t Ell.weierstrass = {
        a1 = R.zero, a2 = R.zero, a3 = R.zero, a4 = R.fromInt ~3, a6 = R.fromInt 2
      }
      val f101 = FiniteField.init (z 101, 1)
      val zF = FiniteField.zero f101
      val wFfZero : FiniteField.elt Ell.weierstrass = {
        a1 = zF, a2 = zF, a3 = zF, a4 = zF, a6 = zF
      }
      val wCZero : CB.t Ell.weierstrass = {
        a1 = CB.zero, a2 = CB.zero, a3 = CB.zero, a4 = CB.zero, a6 = CB.zero
      }
      val e11a = Ell.initQ {
        model = {a1 = R.zero, a2 = R.fromInt ~1, a3 = R.one, a4 = R.fromInt ~10, a6 = R.fromInt ~20},
        prec = 64
      }
    in
      raisesMathKind ("ell-cuspidal-q", MathError.Singular, fn () => Ell.initQ {model = wZero, prec = 64})
      andalso raisesMathKind ("ell-nodal-q", MathError.Singular, fn () => Ell.initQ {model = wNodal, prec = 64})
      andalso raisesMathKind ("ell-double-root-q", MathError.Singular, fn () => Ell.initQ {model = wDegenerate, prec = 64})
      andalso raisesMathKind ("ell-singular-ff", MathError.Singular, fn () => Ell.initFf (f101, wFfZero))
      andalso raisesMathKind ("ell-singular-c", MathError.Singular, fn () => Ell.initC 64 wCZero)
      andalso raisesMathKind ("ell-bad-red-padic", MathError.Domain, fn () => Ell.padicFrobenius (e11a, z 11, 5))
    end

  (* ---- Bomb 6: Singular / degenerate genus-2 hyperelliptic curve (Hyperell) bomb ---- *)

  fun testBomb6SingularHyperell () : bool =
    let
      (* x^2 * (x - 1) * (x - 2) * (x - 3) = x^5 - 6x^4 + 11x^3 - 6x^2 *)
      val cSingG2 : R.t Hyperell.curve = {
        p = ratPolyVec [0, 0, ~6, 11, ~6, 1],
        q = ratPolyVec []
      }
      val cCuspG2 : R.t Hyperell.curve = {
        p = ratPolyVec [0, 0, 0, 0, 0, 1],
        q = ratPolyVec []
      }
      val cGenus1 : R.t Hyperell.curve = {
        p = ratPolyVec [0, 1, 0, 1],
        q = ratPolyVec []
      }
      val cGoodG2 : R.t Hyperell.curve = {
        p = ratPolyVec [1, 1, 0, 0, 0, 1],
        q = ratPolyVec []
      }
      val singChange : R.t Hyperell.change = {
        m00 = R.one, m01 = R.zero, m10 = R.zero, m11 = R.zero,
        e = R.one, h = ratPolyVec []
      }
    in
      Hyperell.discQ cSingG2 = R.zero
      andalso raisesMathKind ("hyperell-genus2red-sing", MathError.Singular,
                fn () => Hyperell.genus2Red (cSingG2, NONE))
      andalso raisesMathKind ("hyperell-minimal-sing", MathError.Singular,
                fn () => Hyperell.minimalModel cCuspG2)
      andalso raisesMathKind ("hyperell-extremal-sing", MathError.Singular,
                fn () => Hyperell.extremalModels (cCuspG2, z 5))
      andalso raisesMathKind ("hyperell-igusa-genus1", MathError.Domain,
                fn () => Hyperell.genus2Igusa cGenus1)
      andalso raisesMathKind ("hyperell-change-sing", MathError.Singular,
                fn () => Hyperell.changeCurveCtx RingCtx.ratFieldCtx (cGoodG2, singChange))
      andalso raisesMathKind ("hyperell-padic-p2", MathError.Domain,
                fn () => Hyperell.padicFrobenius (cGoodG2, z 2, 5))
      andalso raisesMathKind ("hyperell-padic-nonprime", MathError.NotPrime,
                fn () => Hyperell.padicFrobenius (cGoodG2, z 4, 5))
      andalso raisesMathKind ("hyperell-padic-budget", MathError.Budget,
                fn () => Hyperell.padicFrobenius (cGoodG2, z 1000003, 5))
    end

  (* ---- Bomb 7: High-level / high-weight ModForm / ModSym dimension bomb ---- *)

  fun testBomb7ModFormAndModSym () : bool =
    let
      val g1 = ZnStar.init (z 1)
      val triv1 = (g1, ZnStar.conreyChar (g1, z 1))
      val gBig = ZnStar.init (z 1000000)
      val trivBig = (gBig, ZnStar.conreyChar (gBig, z 1))
      val bigDim = ModForm.dim ({level = 1000000, weight = R.fromInt 10000, nebentypus = trivBig}, ModForm.FullSpace)
      val bigSturm = ModForm.sturm ({level = 1000000, weight = R.fromInt 10000, nebentypus = trivBig}, ModForm.FullSpace)
      val ms11 = ModSym.init {level = 11, weight = 2, sign = 0}
    in
      bigDim > 1000000
      andalso bigSturm > 1000000
      andalso raisesMathKind ("modform-level0", MathError.Domain,
                fn () => ModForm.dim ({level = 0, weight = R.fromInt 2, nebentypus = triv1}, ModForm.FullSpace))
      andalso raisesMathKind ("modform-bad-weight", MathError.Domain,
                fn () => ModForm.dim ({level = 1, weight = q (1, 3), nebentypus = triv1}, ModForm.FullSpace))
      andalso raisesMathKind ("modform-dihedral-w2", MathError.Unsupported,
                fn () => ModForm.dim ({level = 1, weight = R.fromInt 2, nebentypus = triv1}, ModForm.DihedralWeight1))
      andalso raisesMathKind ("modform-ek-odd", MathError.Domain, fn () => ModForm.ek 1)
      andalso raisesMathKind ("modform-eh-int", MathError.Domain, fn () => ModForm.eh (R.fromInt 2))
      andalso raisesMathKind ("modform-etaquo-empty", MathError.Domain, fn () => ModForm.fromEtaQuo [])
      andalso raisesMathKind ("modsym-level0", MathError.Domain,
                fn () => ModSym.init {level = 0, weight = 2, sign = 0})
      andalso raisesMathKind ("modsym-weight1", MathError.Domain,
                fn () => ModSym.init {level = 1, weight = 1, sign = 0})
      andalso raisesMathKind ("modsym-bad-sign", MathError.Domain,
                fn () => ModSym.init {level = 1, weight = 2, sign = 2})
      andalso raisesMathKind ("modsym-hecke-0", MathError.Domain,
                fn () => ModSym.hecke (ms11, 0, NONE))
      andalso raisesMathKind ("modsym-atkin-bad-q", MathError.Domain,
                fn () => ModSym.atkinLehner (ms11, 3, NONE))
    end

  (* ---- Bomb 8: Unseparated BallAnalysis / LSeries / LFun divergence bomb ---- *)

  fun testBomb8AnalysisAndLFunDivergence () : bool =
    let
      val zSpec = LFun.toSpec (LFun.riemannZeta ())
      val box : LSeries.domain_box = {
        center = RB.fromRational 64 (q (1, 2)),
        halfWidth = RB.fromInt 1,
        tMax = RB.fromInt 4,
        derivOrder = 0
      }
      val badEmptyGamma : LSeries.spec = {
        an = #an zSpec,
        dualAn = #dualAn zSpec,
        gammaShifts = [],
        weight = 1,
        conductor = RB.one,
        rootNumber = SOME CB.one,
        poles = []
      }
      val badZeroCond : LSeries.spec = {
        an = #an zSpec,
        dualAn = #dualAn zSpec,
        gammaShifts = #gammaShifts zSpec,
        weight = 1,
        conductor = RB.zero,
        rootNumber = SOME CB.one,
        poles = []
      }
    in
      raisesMathKind ("sumeulerrat-divergent", MathError.Domain,
        fn () => BallAnalysis.sumEulerRat 64 (Vector.fromList [R.one], Vector.fromList [R.zero, R.one], z 2))
      andalso raisesMathKind ("prodeulerrat-divergent", MathError.Domain,
        fn () => BallAnalysis.prodEulerRat 64 (Vector.fromList [R.one, R.one], Vector.fromList [R.zero, R.one], z 2))
      andalso raisesMathKind ("sumeulerrat-budget", MathError.Budget,
        fn () => BallAnalysis.sumEulerRat 64 (Vector.fromList [R.one], Vector.fromList [R.zero, R.zero, R.one], z 300000))
      andalso raisesMathKind ("prodeuler-budget", MathError.Budget,
        fn () => BallAnalysis.prodEuler 64 (fn _ => fn _ => CB.one, z 2, z 3000000))
      andalso raisesMathKind ("solvestep-budget", MathError.Budget,
        fn () => BallAnalysis.solveStep 64 (fn _ => fn x => x, RB.zero, RB.fromInt 1000, RB.fromRational 64 (q (1, 1000))))
      andalso raisesMathKind ("solvereal-no-bracket", MathError.Domain,
        fn () => BallAnalysis.solveReal 64 (fn p => fn x => RB.add p (RB.sqr p x, RB.one), RB.zero, RB.fromInt 2))
      andalso raisesMathKind ("lseries-prec-budget", MathError.Budget,
        fn () => LSeries.init (BF.maxPrecBits + 1) (zSpec, box))
      andalso raisesMathKind ("lseries-prec-0", MathError.Precision,
        fn () => LSeries.init 0 (zSpec, box))
      andalso raisesMathKind ("lseries-empty-gamma", MathError.Domain,
        fn () => LSeries.init 64 (badEmptyGamma, box))
      andalso raisesMathKind ("lseries-zero-cond", MathError.Domain,
        fn () => LSeries.init 64 (badZeroCond, box))
      andalso raisesMathKind ("lfun-prec-budget", MathError.Budget,
        fn () => LFun.an (BF.maxPrecBits + 1) (LFun.riemannZeta (), 5))
      andalso raisesMathKind ("lfun-sympow-neg", MathError.Domain,
        fn () => LFun.symPow (LFun.riemannZeta (), ~1))
    end

  (* ---- Bomb 9: Huge Ideal.list / NfTables enumeration cap bomb ---- *)

  fun testBomb9IdealListAndNfTables () : bool =
    let
      val nfQsqrt5 = Nf.init {poly = intPoly [~1, ~1, 1], prec = 64, partialMaxOrder = false}
      val ideals64 = Ideal.list (nfQsqrt5, 64)
      val cfgStrict : MathData.config = {dataDir = NONE, budget = MathBudget.strict16MiB}
      val cfgMissing : MathData.config = {
        dataDir = SOME "/nonexistent/rune-pari-data-bomb",
        budget = MathBudget.strict16MiB
      }
      val emptyRange = NfTables.nfList {
        groupName = "C3",
        discMin = z 1000,
        discMax = z 100,
        onlyReal = NONE,
        dataHook = SOME (MathTables.nfHook cfgStrict)
      }
      val m11Capped = NfTables.nfList {
        groupName = "M11",
        discMin = z 1,
        discMax = z 1000,
        onlyReal = NONE,
        dataHook = SOME (MathTables.nfHook cfgMissing)
      }
      val trivSub : AbelianGroup.subgroup = {index = SOME (z 1), hnfRows = Vector.fromList []}
      val g5 = ZnStar.abelianGroup (ZnStar.init (z 5))
      val subs5 = AbelianGroup.subgroupList {bound = SOME (z 4), exactIndex = true} g5
      val sub5 = List.hd subs5
    in
      Vector.length ideals64 = 64
      andalso List.null emptyRange
      andalso List.null m11Capped
      andalso raisesMathKind ("ideal-list-neg", MathError.Domain, fn () => Ideal.list (nfQsqrt5, ~1))
      andalso raisesMathKind ("nftables-bad-group", MathError.Unsupported,
                fn () => NfTables.nfList {
                  groupName = "UNKNOWN_GROUP_X99",
                  discMin = z 1,
                  discMax = z 100,
                  onlyReal = NONE,
                  dataHook = SOME (MathTables.nfHook cfgStrict)
                })
      andalso raisesMathKind ("nftables-subcyclo-mod0", MathError.Domain,
                fn () => NfTables.subcycloHMinus (z 0, trivSub))
      andalso raisesMathKind ("nftables-iwasawa-nonprime", MathError.NotPrime,
                fn () => NfTables.subcycloIwasawa (z 4, z 5, sub5))
      andalso raisesMathKind ("nftables-missing-file", MathError.DataMissing,
                fn () => MathData.loadPackageFile (cfgMissing, MathData.NfTables, "nf3"))
    end

  (* ---- Bomb 10: PariPlot extreme-sample / huge-dimension graphic bomb ---- *)

  fun testBomb10PariPlotBombs () : bool =
    let
      val ctx = PariGen.defaultCtx
      val cvHuge = PariPlot.plotinit (PariPlot.emptyCanvas, 0, SOME 100000, SOME 100000, 0)
      val cvHugeLine = PariPlot.plotlines (cvHuge, 0, Vector.fromList [0.0, 1.0], Vector.fromList [0.0, 1.0], false)
      val hugePdf = PariPlot.plotexport (PariPlot.FmtPdf, cvHugeLine, [(0, 0.0, 0.0)], 0)
      val cvOk = PariPlot.plotinit (PariPlot.emptyCanvas, 0, SOME 120, SOME 80, 0)

      fun oscFn (g : PariGen.gen) : PariGen.gen =
        let
          val x = PariGen.toRealBall (ctx, g)
          val invX = RB.inv 64 x
        in
          if RB.isFinite invX then PariGen.GReal (RealElem.sin 64 invX)
          else PariGen.GReal (RB.fromRealExact (0.0 / 0.0))
        end

      fun idFn (g : PariGen.gen) : PariGen.gen = g
      fun badFn (_ : PariGen.gen) : PariGen.gen = PariGen.GStr "not-a-number"

      val (_, boundsOsc) = PariPlot.ploth ctx (oscFn, PariGen.GInt (z ~1), PariGen.GInt (z 1), 0, 0)
      val v1 = PariGen.GVec (Vector.fromList [PariGen.GInt (z 1)])
      val v2 = PariGen.GVec (Vector.fromList [PariGen.GInt (z 1), PariGen.GInt (z 2)])
    in
      raisesRasterLimit ("pariplot-png-100000x100000",
        fn () => PariPlot.plotexport (PariPlot.FmtPng, cvHugeLine, [(0, 0.0, 0.0)], 0))
      andalso Word8Vector.length hugePdf > 0
      andalso Word8Vector.length hugePdf < 16384
      andalso Real.isFinite (#xmin boundsOsc)
      andalso Real.isFinite (#xmax boundsOsc)
      andalso raisesMathKind ("pariplot-neg-win", MathError.Domain,
                fn () => PariPlot.plotinit (PariPlot.emptyCanvas, ~1, NONE, NONE, 0))
      andalso raisesMathKind ("pariplot-zero-dim", MathError.Domain,
                fn () => PariPlot.plotinit (PariPlot.emptyCanvas, 0, SOME 0, SOME 100, 0))
      andalso raisesMathKind ("pariplot-bad-scale", MathError.Domain,
                fn () => PariPlot.plotscale (cvOk, 0, 1.0, 1.0, 0.0, 1.0))
      andalso raisesMathKind ("pariplot-inverted-domain", MathError.Domain,
                fn () => PariPlot.ploth ctx (idFn, PariGen.GInt (z 1), PariGen.GInt (z ~1), 0, 10))
      andalso raisesMathKind ("pariplot-neg-npts", MathError.Domain,
                fn () => PariPlot.ploth ctx (idFn, PariGen.GInt (z 0), PariGen.GInt (z 1), 0, ~1))
      andalso raisesMathKind ("pariplot-mismatched-raw", MathError.Domain,
                fn () => PariPlot.plothraw ctx (v1, v2, 0))
      andalso raisesMathKind ("pariplot-bad-ascii-fn", MathError.Domain,
                fn () => PariPlot.plot ctx (badFn, PariGen.GInt (z 0), PariGen.GInt (z 1),
                  {ymin = NONE, ymax = NONE, width = 40, height = 12}))
    end

  (* ---- Bomb 11: Pillar 0 GaloisRing / AlgClosure / SparseExactCore fill-limit bomb ---- *)

  fun testBomb11Pillar0GaloisClosureSparseExact () : bool =
    let
      (* 11a. GaloisRing domain, irreducibility, and zero-divisor negative power bombs *)
      val gr25 = GaloisRing.init (z 5, 2, 2)
      val zd5 = GaloisRing.ofInt (gr25, z 5)

      (* 11b. AlgClosure degree cap and exponential tower-degree explosion bombs *)
      val ac0 = AlgClosure.init (MathBudget.strict16MiB, RingCtx.ratFieldCtx)
      val deg300Poly =
        Vector.tabulate (301, fn i =>
          if i = 0 then AlgClosure.fromBase (ac0, R.fromInt ~2)
          else if i = 300 then AlgClosure.one ac0
          else AlgClosure.zero ac0)
      val tightAcBudget : MathBudget.t = {
        maxBits = 65536,
        maxDegree = 8,
        maxMatrixDim = 128,
        maxSeriesTerms = 256,
        maxIters = 100000,
        maxFactorWork = 64,
        maxDataBytes = 524288
      }
      val acT0 = AlgClosure.init (tightAcBudget, RingCtx.ratFieldCtx)
      fun quadPoly (ac, n) =
        Vector.fromList [AlgClosure.fromBase (ac, R.fromInt (~n)), AlgClosure.zero ac, AlgClosure.one ac]
      val (acT1, _) = AlgClosure.adjoinRoot (acT0, quadPoly (acT0, 2))
      val (acT2, _) = AlgClosure.adjoinRoot (acT1, quadPoly (acT1, 3))
      val (acT3, _) = AlgClosure.adjoinRoot (acT2, quadPoly (acT2, 5))

      (* 11c. SparseExactCore dimension, fill-limit, and iteration budget bombs *)
      val dense10Entries =
        let
          fun loopI (i, acc) =
            if i >= 10 then acc
            else
              let
                fun loopJ (j, a) =
                  if j >= 10 then a
                  else
                    let val v = 2 * (i + 1) * (j + 1) + (if i = j then 11 else 0)
                    in loopJ (j + 1, (i, j, q (v, 1)) :: a) end
              in
                loopI (i + 1, loopJ (0, acc))
              end
        in
          loopI (0, [])
        end
      val dense10Q = SparseExactCore.fromTriplets (#ring RingCtx.ratFieldCtx) {
        rows = 10, cols = 10, entries = dense10Entries
      }
      val dense10Z = SparseExactCore.fromTriplets RingCtx.intRingCtx {
        rows = 10, cols = 10,
        entries = List.map (fn (r, c, qv) => (r, c, R.num qv)) dense10Entries
      }
      val rhs10Q = Vector.tabulate (10, fn i => q (i + 1, 1))
      val tightFill : SparseExactCore.budget = {maxNnz = 8, maxFillFactor = 1, maxIters = 10000}
      val tightIter : SparseExactCore.budget = {maxNnz = 100000, maxFillFactor = 100, maxIters = 2}
      val negBdg : SparseExactCore.budget = {maxNnz = ~1, maxFillFactor = 10, maxIters = 10}
    in
      raisesMathKind ("galoisring-nonprime", MathError.NotPrime,
        fn () => GaloisRing.init (z 4, 2, 2))
      andalso raisesMathKind ("galoisring-k0", MathError.Domain,
        fn () => GaloisRing.init (z 5, 0, 2))
      andalso raisesMathKind ("galoisring-r0", MathError.Domain,
        fn () => GaloisRing.init (z 5, 2, 0))
      andalso raisesMathKind ("galoisring-nonunit-lc", MathError.Domain,
        fn () => GaloisRing.fromPoly (z 5, 2, Vector.fromList [z 1, z 0, z 5]))
      andalso raisesMathKind ("galoisring-reducible", MathError.NotIrreducible,
        fn () => GaloisRing.fromPoly (z 5, 2, Vector.fromList [z 4, z 0, z 1]))
      andalso raisesMathKind ("galoisring-zerodiv-negpow", MathError.DivByZero,
        fn () => GaloisRing.pow (gr25, zd5, z ~1))
      andalso raisesMathKind ("algclosure-const-poly", MathError.Domain,
        fn () => AlgClosure.adjoinRoot (ac0, Vector.fromList [AlgClosure.one ac0]))
      andalso raisesMathKind ("algclosure-zero-roots", MathError.Domain,
        fn () => AlgClosure.roots (ac0, Vector.fromList []))
      andalso raisesMathKind ("algclosure-inv-zero", MathError.DivByZero,
        fn () => AlgClosure.inv (ac0, AlgClosure.zero ac0))
      andalso raisesMathKind ("algclosure-deg300-budget", MathError.Budget,
        fn () => AlgClosure.adjoinRoot (ac0, deg300Poly))
      andalso raisesMathKind ("algclosure-tower-explosion-budget", MathError.Budget,
        fn () => AlgClosure.adjoinRoot (acT3, quadPoly (acT3, 7)))
      andalso raisesMathKind ("sparse-exact-dim-budget", MathError.Budget,
        fn () => SparseExactCore.fromTriplets RingCtx.intRingCtx {
          rows = 100000001, cols = 100000001, entries = []
        })
      andalso raisesMathKind ("sparse-exact-neg-dim", MathError.Domain,
        fn () => SparseExactCore.fromTriplets RingCtx.intRingCtx {
          rows = ~1, cols = 4, entries = []
        })
      andalso raisesMathKind ("sparse-exact-neg-budget", MathError.Domain,
        fn () => SparseExactCore.rank negBdg RingCtx.ratFieldCtx dense10Q)
      andalso raisesMathKind ("sparse-exact-lu-fill-bomb", MathError.Budget,
        fn () => SparseExactCore.markowitzLu tightFill RingCtx.ratFieldCtx dense10Q)
      andalso raisesMathKind ("sparse-exact-rref-fill-bomb", MathError.Budget,
        fn () => SparseExactCore.echelonForm tightFill RingCtx.ratFieldCtx dense10Q)
      andalso raisesMathKind ("sparse-exact-hnf-fill-bomb", MathError.Budget,
        fn () => SparseExactCore.sparseHnfInt tightFill dense10Z)
      andalso raisesMathKind ("sparse-exact-snf-iter-bomb", MathError.Budget,
        fn () => SparseExactCore.sparseSnfInt tightIter dense10Z)
      andalso raisesMathKind ("sparse-exact-wiedemann-iter-bomb", MathError.Budget,
        fn () => SparseExactCore.wiedemannSolveLeft tightIter RingCtx.ratFieldCtx
          (Random.fromSeed 0w1, dense10Q, rhs10Q))
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "math-bomb-bound",
      checks = [
        ("giant-exp-factor-ecpp", testBomb1FactorAndEcppBudget),
        ("poly-deg10000-oversized-mat", testBomb2PolyAndMatrixDos),
        ("mathdata-nested-malformed", testBomb3MathDataBombs),
        ("comb-numbpart-partitions-cap", testBomb4PartitionsAndBernoulli),
        ("ell-singular-degenerate", testBomb5SingularElliptic),
        ("hyperell-singular-genus2", testBomb6SingularHyperell),
        ("modform-modsym-dim-bomb", testBomb7ModFormAndModSym),
        ("analysis-lseries-lfun-div", testBomb8AnalysisAndLFunDivergence),
        ("ideal-list-nftables-cap", testBomb9IdealListAndNfTables),
        ("pariplot-extreme-bomb", testBomb10PariPlotBombs),
        ("pillar0-galoisring-algclosure-sparse-exact", testBomb11Pillar0GaloisClosureSparseExact)
      ]
    }
end

val () = MathBombBound.main ()
