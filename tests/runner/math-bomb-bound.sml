(* Pillar 9 (P9.M3) 16 MiB fixed-heap bomb-resistance proof: verifies all 19
   adversarial bomb classes across ALL 24 lib/math/* libraries,
   lib/sparse/exact, and lib/compat/pari/plot are cleanly rejected
   (MathError.Error / DrawRaster.RasterLimitError / GraphError.GraphError)
   or strictly bounded (MathError.Undetermined / LpBridge.Undetermined) inside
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
    11. Pillar 0 GaloisRing / AlgClosure tower / SparseExactCore fill-limit bomb
    12. Pillar 1 group: degree-10^6 perm, infinite TC, non-terminating RWS,
        deep LowIndexSubgroups / FpQuotients budget exhaustion
    13. Pillar 2 ncalg + rep: non-terminating FpAlg Bergman GB, oversized
        CliffordAlg dim, MeatAxe / CharTable / SymRep / ModAlg budget caps
    14. Pillar 3 lie: high-weight LieReps / crystalGraph, deep FP-Lie
        LieAlg.fpTruncate, QuantumGrp.canonicalElements, KacMoody height caps
    15. Pillar 4 commalg: Cyclic-6 F4.groebner, Fglm, InvarRing, PModule
        minimal resolution, and DiffRing budget exhaustion
    16. Pillar 5 funfield + padic + nf: AlgFunField, RiemannRoch,
        FunClassGroup, WittRing, DrinfeldMod, GaloisFk, Montes, LocalField
    17. Pillar 6 topology + polytope + scheme: SimplicialCpx, DD Polytope,
        Cone Hilbert basis, LpBridge MILP cap, ResGraph, RiemannSurf,
        ToricVar, and Scheme budget exhaustion
    18. Pillar 7 csa + curve + modform: QuatAlg, EllDescent, JacHyp,
        ShimuraCurve, BrandtMod, HilbertMF, BianchiMF, and AlgMF Kneser caps
    19. Pillar 8 linalg + comb + code (+ float): LatticeExt genus/Voronoi,
        SymFn plethysm, AlgGraph, Design/Hadamard, LinCode BZ min-weight,
        LdpcCode BP cap, QuantumCode, and Integrate/Optimize domain caps *)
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

  fun raisesGraphBudget (label : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn GraphError.GraphError {code = GraphError.BudgetExceeded, ...} => true
                    | GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
                    | _ => false
    }

  fun isUndetermined (d : ('a, 'b) MathError.decision) : bool =
    case d of
      MathError.Undetermined _ => true
    | MathError.Decided _ => false

  fun expectCond (label : string, cond : bool) : bool =
    if cond then true
    else (print ("FAIL " ^ label ^ ": condition false\n"); false)

  fun intMatRows (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun zVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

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

  (* ---- Bomb 12: Pillar 1 group (degree-10^6 perm, infinite TC, non-terminating RWS, LIS/FpQuotients) ---- *)

  fun testBomb12GroupBombs () : bool =
    let
      val s10 = PermGroup.sym 10
      val c6 = PermGroup.cyclic 6
      val fg2 = FreeGroup.makeNamed ["a", "b"]
      val ga = FreeGroup.generator (fg2, 1)
      val gb = FreeGroup.generator (fg2, 2)
      val f2 = FpGroup.make (fg2, [])
      val z2Grp = FpGroup.make (fg2, [FreeGroup.commutator (ga, gb)])
      val cox237 =
        FpGroup.make (fg2, [
          FreeGroup.pow (ga, z 2),
          FreeGroup.pow (gb, z 3),
          FreeGroup.pow (FreeGroup.mul (ga, gb), z 7)
        ])
      val tightTcBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 200,
        maxBacktrackNodes = 128,
        maxRewriteRules = 8,
        maxFsaStates = 64,
        maxSubgroups = 3,
        maxCompTreeDepth = 4
      }
      val tightBtBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 200,
        maxBacktrackNodes = 5,
        maxRewriteRules = 8,
        maxFsaStates = 64,
        maxSubgroups = 3,
        maxCompTreeDepth = 4
      }
      val tcF2 = ToddCoxeter.enumerate tightTcBdg
        {strategy = ToddCoxeter.Hlt, standardize = false} (f2, [])
      val tcZ2 = ToddCoxeter.index tightTcBdg (z2Grp, [])
      val ord237 = FpGroup.order tightTcBdg cox237
      (* B_3^+ monoid <a, b | aba = bab> diverges under ShortLex *)
      val divMon = RwsMonoid.fromRelations (2, RwsMonoid.ShortLex,
        [(Vector.fromList [1, 2, 1], Vector.fromList [2, 1, 2])])
      val rwsMonRes = RwsMonoid.knuthBendix tightTcBdg divMon
      (* Infinite (2, 3, 7) triangle group diverges under ShortLex with maxRewriteRules = 8 *)
      val divGrp = RwsGroup.fromFpGroup (cox237, RwsGroup.ShortLex)
      val rwsGrpRes = RwsGroup.knuthBendix tightTcBdg divGrp
      (* LowIndexSubgroups cap on free group F_2 *)
      val lisRes = ToddCoxeter.lowIndexSubgroups tightTcBdg
        {minIndex = 1, maxIndex = 5, normalOnly = false} f2
      (* Soluble quotient cap on free group F_2 (implicit order/round budget -> Undetermined) *)
      val sqRes = FpQuotients.solubleQuotient tightTcBdg
        {orderBound = NONE, primes = SOME [z 2, z 3]} f2
    in
      raisesMathKind ("group-deg1e6-wreath-product-action", MathError.Budget,
        fn () => PermGroup.wreathProductProductAction GroupBudget.strict16MiB (s10, c6))
      andalso raisesMathKind ("group-deg1m-elem-abelian", MathError.Budget,
        fn () => PermGroup.elementaryAbelian (2, 20))
      andalso raisesMathKind ("group-regular-action-s10", MathError.Budget,
        fn () => PermGroup.regularAction GroupBudget.strict16MiB s10)
      andalso raisesMathKind ("group-elements-s10", MathError.Budget,
        fn () => PermGroup.elements GroupBudget.strict16MiB s10)
      andalso expectCond ("group-tc-f2-undetermined",
        case tcF2 of
          MathError.Undetermined {partial, ...} => #activeCosets partial <= 200
        | MathError.Decided _ => false)
      andalso expectCond ("group-tc-z2-undetermined", isUndetermined tcZ2)
      andalso expectCond ("group-fp-order-237-undetermined", isUndetermined ord237)
      andalso expectCond ("group-rwsmon-b3-undetermined",
        case rwsMonRes of
          MathError.Undetermined {partial, ...} =>
            not (RwsMonoid.isConfluent (#system partial))
            andalso RwsMonoid.numRules (#system partial) <= 8
        | MathError.Decided _ => false)
      andalso expectCond ("group-rwsgrp-237-undetermined", isUndetermined rwsGrpRes)
      andalso expectCond ("group-lis-f2-undetermined", isUndetermined lisRes)
      andalso expectCond ("group-sq-f2-undetermined", isUndetermined sqRes)
      andalso raisesMathKind ("group-fpquot-pquot-prime-budget", MathError.Budget,
        fn () => FpQuotients.pQuotient GroupBudget.strict16MiB
          {prime = z 100003, pClass = 2, exponentBound = NONE} f2)
      andalso raisesMathKind ("group-fpquot-gquot-backtrack-budget", MathError.Budget,
        fn () => FpQuotients.gQuotients tightBtBdg (f2, PermGroup.sym 5))
      andalso raisesMathKind ("group-fpquot-simple-domain", MathError.Domain,
        fn () => FpQuotients.simpleQuotients GroupBudget.strict16MiB
          {minOrder = z 1, maxOrder = z 60} f2)
    end

  (* ---- Bomb 13: Pillar 2 ncalg + rep (FpAlg Bergman, CliffordAlg, MeatAxe, CharTable, SymRep) ---- *)

  fun testBomb13NcalgAndRepBombs () : bool =
    let
      val qCtx = RingCtx.ratFieldCtx
      val sBdg = NcalgBudget.strict16MiB
      val tightNcBdg : NcalgBudget.t = {
        math = MathBudget.strict16MiB,
        maxAlgDim = 8,
        maxGbDegree = 5,
        maxGbPolys = 16,
        maxGbOverlaps = 64,
        maxResolutionDeg = 4,
        maxCliffordDim = 6,
        maxGroupOrder = 100
      }
      (* Genuine infinite NC Groebner basis <x*y*x - x*y> in Q<x, y> *)
      val fa = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegLex)
      val xF = FpAlg.var (fa, 0)
      val yF = FpAlg.var (fa, 1)
      val xy = FpAlg.mul (fa, xF, yF)
      val relInf = FpAlg.sub (fa, FpAlg.mul (fa, xy, xF), xy)
      val gbInfRes = FpAlg.groebnerBasis tightNcBdg (fa, [relInf])

      (* MeatAxe submodule lattice cap on 4-dim trivial F_2-module (has 67 subspaces > maxAlgDim 8) *)
      val f2 = FiniteField.init (z 2, 1)
      val ff2Ctx = FiniteField.finiteFieldCtx f2
      val f2Ctx = #field ff2Ctx
      val id4 = Vector.tabulate (4, fn i =>
        Vector.tabulate (4, fn j =>
          if i = j then FiniteField.one f2 else FiniteField.zero f2))
      val triv4 = ModAlg.fromGroupActionMatrices (f2Ctx, 4, [id4])
      val (latRes, _) = MeatAxe.submoduleLattice tightNcBdg ff2Ctx (Random.fromSeed 0w7, triv4)
      val permMod8 = ModAlg.permutationModule (qCtx, 8, [Perm.fromCycles (8, [[1, 2, 3, 4, 5, 6, 7, 8]])])
    in
      (case gbInfRes of
         MathError.Undetermined {partial, ...} => List.length (#partialBasis partial) >= 2
       | MathError.Decided _ => false)
      andalso raisesMathKind ("ncalg-fpalg-deg-budget", MathError.Budget,
        fn () => FpAlg.groebnerBasisToDegree sBdg (fa, [relInf], #maxGbDegree sBdg + 1))
      andalso raisesMathKind ("ncalg-exterior-dim20-budget", MathError.Budget,
        fn () => FpAlg.exteriorAlgebra sBdg (qCtx, 20))
      andalso raisesMathKind ("ncalg-clifford-dim20-budget", MathError.Budget,
        fn () => CliffordAlg.fromDiagonal sBdg (qCtx, Vector.tabulate (20, fn _ => R.one)))
      andalso isUndetermined latRes
      andalso raisesMathKind ("rep-chartable-s6-order-budget", MathError.Budget,
        fn () => CharTable.fromPermGroupGens tightNcBdg (PermGroup.generators (PermGroup.sym 6)))
      andalso raisesMathKind ("rep-symrep-tableaux-budget", MathError.Budget,
        fn () => SymRep.standardTableaux tightNcBdg [4, 3, 2, 1])
      andalso raisesMathKind ("rep-symrep-youngnat-budget", MathError.Budget,
        fn () => SymRep.youngNatural tightNcBdg [4, 3, 2])
      andalso raisesMathKind ("rep-symrep-chartbl-budget", MathError.Budget,
        fn () => SymRep.symmetricCharacterTable tightNcBdg 20)
      andalso raisesMathKind ("rep-modalg-extpow-budget", MathError.Budget,
        fn () => ModAlg.exteriorPower tightNcBdg (permMod8, 4))
    end

  (* ---- Bomb 14: Pillar 3 lie (LieReps, LieAlg.fpTruncate, QuantumGrp, KacMoody) ---- *)

  fun testBomb14LieBombs () : bool =
    let
      val qCtx = RingCtx.ratFieldCtx
      val sBdg = LieBudget.strict16MiB
      val tinyLieBdg : LieBudget.t = {
        math = MathBudget.strict16MiB,
        maxLieDim = 10,
        maxRoots = 32,
        maxWeylOrder = 32,
        maxPbwDegree = 2,
        maxWeightDim = 5,
        maxKlLength = 4,
        maxKmHeight = 3
      }
      val tinyLieDimBdg : LieBudget.t = {
        math = MathBudget.strict16MiB,
        maxLieDim = 10,
        maxRoots = 32,
        maxWeylOrder = 32,
        maxPbwDegree = 6,
        maxWeightDim = 5,
        maxKlLength = 4,
        maxKmHeight = 3
      }
      val a2 = RootDatum.fromName sBdg ("A2", RootDatum.SC)
      val domRes = LieReps.dominantWeights tinyLieBdg (a2, zVec [4, 4])
      val crysRes = LieReps.crystalGraph tinyLieBdg (a2, zVec [1, 1])
      val tpRes = LieReps.tensorProductWeights tinyLieBdg (a2, zVec [1, 1], zVec [1, 1])

      val free3 = LieAlg.freeLie (qCtx, Vector.fromList ["x", "y", "z"])
      val fpDimRes = LieAlg.fpTruncate tinyLieDimBdg (free3, 5)

      val uqA2 = QuantumGrp.fromName sBdg "A2"
      val canRes = QuantumGrp.canonicalElements tinyLieBdg (uqA2, zVec [2, 2])
      val qRepRes = QuantumGrp.highestWeightRep tinyLieBdg (uqA2, zVec [1, 1])

      val hyp23 = KacMoody.fromGCM sBdg (intMatRows [[2, ~3], [~3, 2]])
      val kmPosRes = KacMoody.positiveRootsUpToHeight tinyLieBdg (hyp23, 8)
      val kmMultRes = KacMoody.rootMultiplicity tinyLieBdg (hyp23, zVec [3, 3])
    in
      expectCond ("lie-domweights-undetermined", isUndetermined domRes)
      andalso expectCond ("lie-crystal-undetermined", isUndetermined crysRes)
      andalso expectCond ("lie-tensorprod-undetermined", isUndetermined tpRes)
      andalso raisesMathKind ("lie-fplie-pbwdeg-budget", MathError.Budget,
        fn () => LieAlg.fpTruncate tinyLieBdg (free3, 5))
      andalso expectCond ("lie-fplie-dim-undetermined", isUndetermined fpDimRes)
      andalso raisesMathKind ("lie-hallbasis-pbw-budget", MathError.Budget,
        fn () => LieAlg.hallBasis tinyLieBdg (3, 10))
      andalso raisesMathKind ("lie-gl50-dim-budget", MathError.Budget,
        fn () => LieAlg.gl sBdg (qCtx, 50))
      andalso expectCond ("lie-quantum-canon-undetermined", isUndetermined canRes)
      andalso expectCond ("lie-quantum-rep-undetermined", isUndetermined qRepRes)
      andalso expectCond ("lie-kacmoody-posroots-undetermined", isUndetermined kmPosRes)
      andalso expectCond ("lie-kacmoody-mult-undetermined", isUndetermined kmMultRes)
    end

  (* ---- Bomb 15: Pillar 4 commalg (F4 Cyclic-6, Fglm, InvarRing, PModule, DiffRing) ---- *)

  fun testBomb15CommAlgBombs () : bool =
    let
      val qCtx = RingCtx.ratFieldCtx
      val qR = #ring qCtx
      val ff32003 = FiniteField.finiteFieldCtx (FiniteField.init (z 32003, 1))
      val f32003 = #field ff32003
      val r32003 = #ring f32003

      val tightCommBdg : CommAlgBudget.t = {
        math = MathBudget.strict16MiB,
        maxSPolys = 4,
        maxMatrixRows = 16,
        maxMatrixCols = 16,
        maxNnz = 64,
        maxBasisSize = 6,
        maxDegree = 4,
        maxTerms = 32
      }
      fun pFF (r : GroebnerCtx.ring, terms : (int * int list) list) =
        GroebnerCtx.fromTerms r32003 (r,
          List.map (fn (c, es) => (#fromInt r32003 (z c), Vector.fromList es)) terms)
      val sp6 : MPoly.ring_spec = {vars = Vector.fromList ["x1", "x2", "x3", "x4", "x5", "x6"]}
      val r6dp : GroebnerCtx.ring = {spec = sp6, order = GroebnerCtx.GrevLex}
      val cyc6 = [
        pFF (r6dp, [(1,[1,0,0,0,0,0]), (1,[0,1,0,0,0,0]), (1,[0,0,1,0,0,0]),
                    (1,[0,0,0,1,0,0]), (1,[0,0,0,0,1,0]), (1,[0,0,0,0,0,1])]),
        pFF (r6dp, [(1,[1,1,0,0,0,0]), (1,[0,1,1,0,0,0]), (1,[0,0,1,1,0,0]),
                    (1,[0,0,0,1,1,0]), (1,[0,0,0,0,1,1]), (1,[1,0,0,0,0,1])]),
        pFF (r6dp, [(1,[1,1,1,0,0,0]), (1,[0,1,1,1,0,0]), (1,[0,0,1,1,1,0]),
                    (1,[0,0,0,1,1,1]), (1,[1,0,0,0,1,1]), (1,[1,1,0,0,0,1])]),
        pFF (r6dp, [(1,[1,1,1,1,0,0]), (1,[0,1,1,1,1,0]), (1,[0,0,1,1,1,1]),
                    (1,[1,0,0,1,1,1]), (1,[1,1,0,0,1,1]), (1,[1,1,1,0,0,1])]),
        pFF (r6dp, [(1,[1,1,1,1,1,0]), (1,[0,1,1,1,1,1]), (1,[1,0,1,1,1,1]),
                    (1,[1,1,0,1,1,1]), (1,[1,1,1,0,1,1]), (1,[1,1,1,1,0,1])]),
        pFF (r6dp, [(1,[1,1,1,1,1,1]), (~1,[0,0,0,0,0,0])])
      ]
      val f4Res = F4.groebnerFiniteField tightCommBdg F4.defaultOptions ff32003 (r6dp, cyc6)

      (* FGLM budget exhaustion on zero-dimensional <x^4 - 1, y^4 - 1> *)
      val sp2 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val r2dp : GroebnerCtx.ring = {spec = sp2, order = GroebnerCtx.GrevLex}
      fun pQ2 terms =
        GroebnerCtx.fromTerms qR (r2dp, List.map (fn (c, es) => (R.fromInt c, Vector.fromList es)) terms)
      val gbZeroDim = [pQ2 [(1, [4, 0]), (~1, [0, 0])], pQ2 [(1, [0, 4]), (~1, [0, 0])]]
      val tinyFglmBdg : CommAlgBudget.t = {
        math = MathBudget.strict16MiB,
        maxSPolys = 4,
        maxMatrixRows = 8,
        maxMatrixCols = 8,
        maxNnz = 32,
        maxBasisSize = 1,
        maxDegree = 2,
        maxTerms = 16
      }
      val fglmRes = Fglm.convertToLex tinyFglmBdg qCtx gbZeroDim

      (* InvarRing degree budget exhaustion *)
      val sp3 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
      val irS3 = InvarRing.init (qCtx, sp3, InvarRing.PermGroup [
        Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])
      ])
      val invarDegRes = InvarRing.invariantsOfDegree tightCommBdg (irS3, 12)

      (* PModule minimal free resolution budget exhaustion *)
      val fMod = PModule.free (qCtx, sp3, PModule.TOP GroebnerCtx.GrevLex, Vector.fromList [0])
      fun mpQ3 terms =
        MPoly.fromTerms qR (sp3, List.map (fn (c, es) => (R.fromInt c, Vector.fromList es)) terms)
      val pMod = PModule.quotient (fMod, [
        Vector.fromList [mpQ3 [(1, [3, 0, 0]), (~1, [0, 1, 2])]],
        Vector.fromList [mpQ3 [(1, [0, 3, 0]), (~1, [2, 0, 1])]],
        Vector.fromList [mpQ3 [(1, [0, 0, 3]), (~1, [1, 2, 0])]]
      ])
      val tinyPModBdg : CommAlgBudget.t = {
        math = MathBudget.strict16MiB,
        maxSPolys = 1,
        maxMatrixRows = 4,
        maxMatrixCols = 4,
        maxNnz = 16,
        maxBasisSize = 1,
        maxDegree = 1,
        maxTerms = 8
      }
      val pModRes = PModule.minimalFreeResolution tinyPModBdg pMod

      (* DiffRing symmetricPower and formalSolutions budget exhaustion *)
      val df = DiffRing.ratFuncDiffField qCtx
      val dfRing = #ring (DiffRing.baseField df)
      val rfZero = #zero dfRing
      val rfOne = #one dfRing
      val lop2 = DiffRing.opFromCoeffs (df, Vector.fromList [rfOne, rfZero, rfOne]) (* D^2 + 1 *)
      val symPowRes = DiffRing.symmetricPower tightCommBdg (df, lop2, 20)
      val acQ = AlgClosure.init (MathBudget.strict16MiB, qCtx)
      val formSolRes = DiffRing.formalSolutions tightCommBdg (acQ, lop2, SOME R.zero, 500)
    in
      isUndetermined f4Res
      andalso raisesMathKind ("commalg-budget-matdim", MathError.Budget,
        fn () => CommAlgBudget.checkMatrixDim (CommAlgBudget.strict16MiB, "bomb15", 9999, 10))
      andalso isUndetermined fglmRes
      andalso isUndetermined invarDegRes
      andalso isUndetermined pModRes
      andalso isUndetermined symPowRes
      andalso isUndetermined formSolRes
    end

  (* ---- Bomb 16: Pillar 5 funfield + padic + nf (AlgFunField, RR, FunClassGroup, Witt, Drinfeld, GaloisFk, Montes, LocalField) ---- *)

  fun testBomb16FunFieldPadicNfBombs () : bool =
    let
      val bStrict = FunFieldBudget.strict16MiB
      val f5 = FiniteField.init (z 5, 1)
      val f5Ff = FiniteField.finiteFieldCtx f5
      val f5Ctx = #field f5Ff
      val f5R = #ring f5Ctx
      fun ffPoly5 cs =
        PolyCtx.normalize f5R (Vector.fromList (List.map (fn k => FiniteField.ofInt (f5, z k)) cs))

      (* Degree 20 defining polynomial > strict16MiB maxExtensionDegree (16) *)
      val qPZero : R.t PolyCtx.poly = Vector.fromList []
      val qPOne : R.t PolyCtx.poly = Vector.fromList [R.one]
      val qPX : R.t PolyCtx.poly = Vector.fromList [R.zero, R.one]
      val deg20Def = Vector.tabulate (21, fn i =>
        if i = 20 then qPOne
        else if i = 0 then PolyCtx.neg (#ring RingCtx.ratFieldCtx) qPX
        else qPZero)
      val p1Strict = AlgFunField.createFiniteFieldPoly (bStrict, f5Ff,
        Vector.fromList [ffPoly5 [0, ~1], ffPoly5 [1]], {xName = "x", yName = "y"})
      val pInfS = List.hd (Places.infinitePlaces p1Strict)
      val cm5 = DrinfeldMod.carlitz (f5Ff, "T")

      (* GaloisFk tight coset budget on 7T5 = PSL_2(7) requiring index-15 Stauduhar descent *)
      val tinyGalBdg : GaloisFk.budget = {
        math = MathBudget.strict16MiB,
        maxCosets = 2,
        maxBacktrackNodes = 16,
        maxRewriteRules = 8,
        maxFsaStates = 16,
        maxSubgroups = 4,
        maxCompTreeDepth = 4
      }
      val polyPsl27 = IntPoly.fromDescCoeffs (List.map z [1, 0, 0, 0, 0, 0, ~7, 3])
      val polyRed = intPoly [~1, 0, 1] (* x^2 - 1 reducible *)
      val polyQuad = intPoly [~2, 0, 1] (* x^2 - 2 irreducible over Q_5 *)
      val lf5 = LocalField.fromIntPoly (z 5, polyQuad, PadicExt.FixedPrec 8)
    in
      raisesMathKind ("funfield-algff-deg20-budget", MathError.Budget,
        fn () => AlgFunField.createRatPoly (bStrict, deg20Def, {xName = "x", yName = "y"}))
      andalso raisesMathKind ("funfield-rr-dim-budget", MathError.Budget,
        fn () => RiemannRoch.riemannRochSpace
          (Divisor.scale (#maxRiemannRochDim bStrict + 5, Divisor.fromPlace pInfS)))
      andalso raisesMathKind ("funfield-classgrp-places-budget", MathError.Budget,
        fn () => FunClassGroup.numberOfPlacesOfDegree (p1Strict, 8))
      andalso raisesMathKind ("funfield-witt-len-budget", MathError.Budget,
        fn () => WittRing.create (bStrict, f5R, z 5, #maxWittLength bStrict + 1))
      andalso raisesMathKind ("funfield-drinfeld-torsion-budget", MathError.Budget,
        fn () => DrinfeldMod.torsionPoly (bStrict, cm5, ffPoly5 [1, 0, 0, 0, 1]))
      andalso raisesMathKind ("funfield-drinfeld-raycf-budget", MathError.Budget,
        fn () => DrinfeldMod.carlitzRayClassField (bStrict, f5Ff, ffPoly5 [2, 1, 0, 1],
          {xName = "T", yName = "lam"}))
      andalso raisesMathKind ("nf-galoisfk-cosets-budget", MathError.Budget,
        fn () => GaloisFk.galoisGroupQ tinyGalBdg polyPsl27)
      andalso raisesMathKind ("nf-galoisfk-reducible", MathError.NotIrreducible,
        fn () => GaloisFk.galoisGroupQ GaloisFk.strict16MiB polyRed)
      andalso raisesMathKind ("nf-montes-nonprime", MathError.NotPrime,
        fn () => Montes.pMaximalOrder (polyQuad, z 4))
      andalso raisesMathKind ("nf-montes-reducible", MathError.NotIrreducible,
        fn () => Montes.omTypes (polyRed, z 5))
      andalso raisesMathKind ("padic-localfield-nonprime", MathError.NotPrime,
        fn () => LocalField.fromIntPoly (z 4, polyQuad, PadicExt.FixedPrec 8))
      andalso raisesMathKind ("padic-localfield-reducible", MathError.NotIrreducible,
        fn () => LocalField.fromIntPoly (z 5, polyRed, PadicExt.FixedPrec 8))
      andalso raisesMathKind ("padic-localfield-herbrand-domain", MathError.Domain,
        fn () => LocalField.herbrandPhi (lf5, R.fromInt ~2))
    end

  (* ---- Bomb 17: Pillar 6 topology + polytope + scheme ---- *)

  fun testBomb17TopologyPolytopeSchemeBombs () : bool =
    let
      val tinyPolyBdg : PolytopeBudget.t = {
        math = MathBudget.strict16MiB,
        maxVertices = 10,
        maxFacets = 10,
        maxLatticePoints = 15,
        maxHilbertBasis = 5,
        maxBranchNodes = 2
      }
      val cube4Ineqs =
        List.concat (List.tabulate (4, fn i =>
          [{normal = Vector.tabulate (4, fn j => if i = j then R.one else R.zero), bound = R.zero},
           {normal = Vector.tabulate (4, fn j => if i = j then R.~ R.one else R.zero), bound = R.~ R.one}]))
      val cross4Verts =
        List.tabulate (4, fn i => Vector.tabulate (4, fn j => if i = j then z 1 else z 0))
        @ List.tabulate (4, fn i => Vector.tabulate (4, fn j => if i = j then z ~1 else z 0))
      (* Classic Chvatal-Gomory odd-RHS 0-1 knapsack bomb: max sum x_i s.t. sum 2*x_i <= 11
         requires > 900 B&B nodes (exceeding simplexBudgetOf floor maxNodes = 100) *)
      val hard01 =
        LpBridge.addConstraint
          (LpBridge.setObjective (LpBridge.create 12, Vector.tabulate (12, fn _ => R.one)),
           Vector.tabulate (12, fn _ => R.fromInt 2), LpBridge.Le, R.fromInt 11)
      val lpRes = LpBridge.maximalZeroOneSolutionWithBudget tinyPolyBdg hard01

      (* Scheme / ResGraph / RiemannSurf / ToricVar tight budgets *)
      val tinySchemeBdg : SchemeBudget.t = {
        math = MathBudget.strict16MiB,
        maxAmbientDim = 4,
        maxDegree = 6,
        maxBasisSize = 16,
        maxBlowupSteps = 2,
        maxTwistRange = 4,
        maxPoints = 5,
        maxPrecisionBits = 64,
        maxQuadratureNodes = 16,
        maxFanCones = 2
      }
      val qR = #ring RingCtx.ratFieldCtx
      val xySpec : MPoly.ring_spec = {vars = Vector.fromList ["x", "y"]}
      (* High-order cusp y^2 - x^11 exceeds maxDegree 6 (Budget), and y^2 - x^5 needs > 2 blowups (Undetermined) *)
      val cusp11 = MPoly.fromTerms qR (xySpec,
        [(R.one, Vector.fromList [0, 2]), (R.fromInt ~1, Vector.fromList [11, 0])])
      val cusp5 = MPoly.fromTerms qR (xySpec,
        [(R.one, Vector.fromList [0, 2]), (R.fromInt ~1, Vector.fromList [5, 0])])
      val ac0 = AlgClosure.init (MathBudget.strict16MiB, RingCtx.ratFieldCtx)
      val resBlowup = ResGraph.fromBivariateAtOrigin tinySchemeBdg
        (ac0, {poly = cusp5, xVar = 0, yVar = 1})

      (* Singular weighted projective space P(1, 2, 3) needs > 2 cones for smooth resolution *)
      val wp123 = ToricVar.weightedProjectiveSpace (Vector.fromList [1, 2, 3])

      (* Scheme.rationalPoints capped at maxPoints = 5 on P^2(F_11) *)
      val f11 = FiniteField.init (z 11, 1)
      val ff11 = FiniteField.finiteFieldCtx f11
      val p2F11 = Scheme.ambientAsScheme (Scheme.projectiveSpace (#field ff11, Vector.fromList ["X", "Y", "Z"]))
      val ptsRes = Scheme.rationalPoints tinySchemeBdg ff11 p2F11
    in
      raisesMathKind ("topology-fvector-simplex25-budget", MathError.Budget,
        fn () => SimplicialCpx.fVector (SimplicialCpx.simplex 25))
      andalso raisesMathKind ("topology-barycentric-budget", MathError.Budget,
        fn () => SimplicialCpx.barycentricSubdivision (SimplicialCpx.simplex 10))
      andalso raisesMathKind ("topology-lens1000-budget", MathError.Budget,
        fn () => SimplicialCpx.lensSpace 1000)
      andalso raisesMathKind ("polytope-dd-vertices-budget", MathError.Budget,
        fn () => Polytope.fromHalfspacesWithBudget tinyPolyBdg
          {ambientDim = 4, inequalities = cube4Ineqs, equations = []})
      andalso raisesMathKind ("polytope-dd-facets-budget", MathError.Budget,
        fn () => Polytope.fromIntVerticesWithBudget tinyPolyBdg (4, cross4Verts))
      andalso raisesMathKind ("polytope-cone-hilbert-3d-budget", MathError.Budget,
        fn () => Cone.hilbertBasisWithBudget PolytopeBudget.strict16MiB
          (Cone.fromIntRays (3, [zVec [1, 0, 0], zVec [0, 1, 0], zVec [1, 1, 1000000]])))
      andalso expectCond ("polytope-lpbridge-bb-undetermined",
        #status lpRes = LpBridge.Undetermined)
      andalso raisesMathKind ("scheme-resgraph-deg-budget", MathError.Budget,
        fn () => ResGraph.fromBivariateAtOrigin tinySchemeBdg
          (ac0, {poly = cusp11, xVar = 0, yVar = 1}))
      andalso expectCond ("scheme-resgraph-blowup-undetermined", isUndetermined resBlowup)
      andalso raisesMathKind ("scheme-riemannsurf-prec-budget", MathError.Budget,
        fn () => RiemannSurf.fromHyperelliptic tinySchemeBdg
          {poly = RatPoly.fromCoeffs (Vector.fromList (List.map R.fromInt [0, ~1, 0, 1])), prec = 256})
      andalso raisesMathKind ("scheme-toric-resolution-cones-budget", MathError.Budget,
        fn () => ToricVar.resolution tinySchemeBdg wp123)
      andalso expectCond ("scheme-rationalpoints-undetermined", isUndetermined ptsRes)
      andalso raisesMathKind ("scheme-ambient-dim-budget", MathError.Budget,
        fn () => SchemeBudget.checkAmbientDim (SchemeBudget.strict16MiB, "bomb17", 100))
    end

  (* ---- Bomb 18: Pillar 7 csa + curve + modform ---- *)

  fun testBomb18CsaCurveModformBombs () : bool =
    let
      (* Indefinite quaternion algebra B_6 over Q: leftIdealClassesQ rejects with Domain *)
      val qIndef = QuatAlg.fromDiscQ ([z 2, z 3], false)
      val oIndef = QuatAlg.maximalOrderQ qIndef

      (* EllDescent tight bit budget on 8-descent & S-integral points *)
      val tinyBitsBdg : MathBudget.t = {
        maxBits = 32, maxDegree = 8, maxMatrixDim = 1, maxSeriesTerms = 16,
        maxIters = 1, maxFactorWork = 8, maxDataBytes = 1024
      }
      val e37 = Ell.initQ {
        model = {a1 = R.zero, a2 = R.zero, a3 = R.one, a4 = R.fromInt ~1, a6 = R.zero},
        prec = 64
      }
      val cSingG2 : R.t Hyperell.curve = {
        p = ratPolyVec [0, 0, ~6, 11, ~6, 1],
        q = ratPolyVec []
      }
      val c3233 : R.t Hyperell.curve = {p = ratPolyVec [1, 0, 0, 1, 0, 1], q = ratPolyVec []}
      val gen3233 = JacHyp.fromPoint RingCtx.ratFieldCtx (c3233, Hyperell.Affine (R.zero, R.one))
      val sc6 = ShimuraCurve.fromDiscLevel (z 6, z 1)

      (* HilbertMF tight budget on Q(sqrt(5)) level p_31 *)
      val f5Nf = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val delta31 = Nf.algToBasis (f5Nf, RatPoly.fromCoeffs (Vector.fromList [R.fromInt 9, R.fromInt 16]))
      val p31 = Ideal.hnf (f5Nf, [delta31])

      (* BianchiMF high-level budget check over Q(i) *)
      val kI = Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false}
      val bigLvlI = Ideal.fromInt (kI, z 503)

      (* AlgMF tight budget on quaternary disc 121 lattice -> Undetermined *)
      val g121 = intMatRows [
        [2, 1, 0, 0],
        [1, 6, 0, 0],
        [0, 0, 2, 1],
        [0, 0, 1, 6]
      ]
      val algMfRes = AlgMF.orthogonalSpace {
        gram = g121, weight = 0, character = NONE, budget = tinyBitsBdg
      }
    in
      raisesMathKind ("csa-quat-indef-classes-domain", MathError.Domain,
        fn () => QuatAlg.leftIdealClassesQ oIndef)
      andalso raisesMathKind ("csa-quat-odd-ram-domain", MathError.Domain,
        fn () => QuatAlg.fromDiscQ ([z 2, z 3], true))
      andalso raisesMathKind ("csa-quat-nonprime", MathError.NotPrime,
        fn () => QuatAlg.fromDiscQ ([z 4], true))
      andalso raisesMathKind ("curve-elldescent-8desc-budget", MathError.Budget,
        fn () => EllDescent.eightDescent (tinyBitsBdg, e37))
      andalso raisesMathKind ("curve-elldescent-sintegral-budget", MathError.Budget,
        fn () => EllDescent.sIntegralPoints (tinyBitsBdg, e37, [z 2], NONE))
      andalso raisesMathKind ("curve-jachyp-2selmer-singular", MathError.Singular,
        fn () => JacHyp.twoSelmerGroup cSingG2)
      andalso raisesMathKind ("curve-jachyp-chabauty-prec", MathError.Precision,
        fn () => JacHyp.chabautyColeman (c3233, gen3233, SOME (z 7), SOME 2))
      andalso raisesMathKind ("curve-shimura-bad-gcd-domain", MathError.Domain,
        fn () => ShimuraCurve.fromDiscLevel (z 6, z 2))
      andalso raisesMathKind ("curve-shimura-fd-prec", MathError.Precision,
        fn () => ShimuraCurve.fundamentalDomain (16, sc6))
      andalso raisesMathKind ("modform-brandt-indef-domain", MathError.Domain,
        fn () => BrandtMod.init {disc = z 6, level = z 1, weight = 2})
      andalso raisesMathKind ("modform-brandt-oddwt-domain", MathError.Domain,
        fn () => BrandtMod.init {disc = z 11, level = z 1, weight = 3})
      andalso raisesMathKind ("modform-hilbert-budget", MathError.Budget,
        fn () => HilbertMF.hilbertSpace {field = f5Nf, level = p31, weight = [2, 2], budget = tinyBitsBdg})
      andalso raisesMathKind ("modform-bianchi-budget", MathError.Budget,
        fn () => BianchiMF.bianchiSpace {disc = z ~4, level = bigLvlI, weight = 2, budget = tinyBitsBdg})
      andalso isUndetermined algMfRes
    end

  (* ---- Bomb 19: Pillar 8 linalg + comb + code (+ math/float) ---- *)

  fun testBomb19LinalgCombCodeBombs () : bool =
    let
      (* LatticeExt.genusRepresentatives tight budget -> Undetermined *)
      val g121Lat = LatticeExt.fromGram (intMatRows [
        [2, 1, 0, 0],
        [1, 6, 0, 0],
        [0, 0, 2, 1],
        [0, 0, 1, 6]
      ])
      val genRes = LatticeExt.genusRepresentatives
        {maxReps = 1, maxSteps = 2, maxPrime = z 5} g121Lat

      (* SymFn high-degree plethysm > 20 -> Budget *)
      val s5 = SymFn.basisElem RingCtx.intRingCtx (SymFn.Schur, [5])

      (* AlgGraph tight GraphLimits + chromaticPolynomial deg-5000 + Cayley/adjMatrix budget *)
      val tightGraphLim : GraphLimits.limits = {
        maxNodes = 100,
        maxEdges = 500,
        maxCrossings = 100,
        maxIsoStates = 100,
        exactBudget = {maxNodes = 2, maxSteps = 2, maxPivots = 2}
      }

      (* LinCode [60, 30] systematic binary code for Brouwer-Zimmermann cap *)
      val f2 = FiniteField.init (z 2, 1)
      val o0 = FiniteField.zero f2
      val o1 = FiniteField.one f2
      fun mkBombCode (rng0 : Random.gen) =
        let
          fun mkRows (i, rng, acc) =
            if i >= 30 then Vector.fromList (List.rev acc)
            else
              let
                fun mkTail (j, r, cols) =
                  if j >= 30 then (Vector.fromList (List.rev cols), r)
                  else
                    let val (b, r') = Random.bool r
                    in mkTail (j + 1, r', (if b then o1 else o0) :: cols) end
                val (tail, rng') = mkTail (0, rng, [])
                val row = Vector.tabulate (60, fn c =>
                  if c < 30 then (if c = i then o1 else o0)
                  else Vector.sub (tail, c - 30))
              in
                mkRows (i + 1, rng', row :: acc)
              end
        in
          LinCode.fromGeneratorMatrix (f2, mkRows (0, rng0, []))
        end
      val bomb60 = mkBombCode (Random.fromSeed 0w12345)
      val tightCodeBdg : CodeBudget.t = {
        math = MathBudget.strict16MiB,
        maxCodewords = 64,
        maxMinWeightNodes = 64,
        maxBpIters = 5
      }
      val badBpBdg : CodeBudget.t = {
        math = MathBudget.strict16MiB,
        maxCodewords = 64,
        maxMinWeightNodes = 64,
        maxBpIters = 0
      }
      val bzRes = LinCode.minimumWeight tightCodeBdg bomb60

      (* LdpcCode BP iteration cap on Margulis p = 5 *)
      val marg5 = LdpcCode.margulis CodeBudget.strict16MiB 5
      val noisyLlrs = LdpcCode.bscLlrs {
        crossover = 0.25,
        received = Vector.tabulate (120, fn i => i mod 3 = 0)
      }
      val bpRes = LdpcCode.decodeBP tightCodeBdg (marg5, noisyLlrs)

      (* QuantumCode oversized toric code + weightDistributions + minimumDistance cap *)
      val tor6 = QuantumCode.toricCode 6
      val qGolay = QuantumCode.golayQuantumCode ()
      val qMinRes = QuantumCode.minimumDistance tightCodeBdg qGolay
    in
      isUndetermined genRes
      andalso raisesMathKind ("linalg-voronoi-rk9-budget", MathError.Budget,
        fn () => LatticeExt.voronoiCell (LatticeExt.standardLattice 9))
      andalso raisesMathKind ("comb-symfn-plethysm-deg25-budget", MathError.Budget,
        fn () => SymFn.plethysm RingCtx.intRingCtx (s5, s5))
      andalso raisesMathKind ("comb-alggraph-chrompoly-deg5000-budget", MathError.Budget,
        fn () => AlgGraph.chromaticPolynomial (AlgGraph.path 5000))
      andalso raisesMathKind ("comb-alggraph-adjmat-600-budget", MathError.Budget,
        fn () => AlgGraph.adjacencyMatrix (AlgGraph.path 600))
      andalso raisesMathKind ("comb-alggraph-cayley-s8-budget", MathError.Budget,
        fn () => AlgGraph.cayleyGraph {generators = PermGroup.generators (PermGroup.sym 8), directed = false})
      andalso raisesGraphBudget ("comb-alggraph-chromnum-exact-budget",
        fn () => AlgGraph.chromaticNumber tightGraphLim (AlgGraph.petersen ()))
      andalso raisesMathKind ("comb-design-sts601-budget", MathError.Budget,
        fn () => Design.steinerTriple 601)
      andalso raisesMathKind ("comb-hadamard-sylv12-budget", MathError.Budget,
        fn () => Hadamard.sylvester 12)
      andalso (case bzRes of
                 MathError.Undetermined {partial, ...} => #nodesVisited partial <= 64
               | MathError.Decided _ => false)
      andalso raisesMathKind ("code-lincode-wd-budget", MathError.Budget,
        fn () => LinCode.weightDistribution CodeBudget.strict16MiB bomb60)
      andalso #iterations bpRes <= 5
      andalso raisesMathKind ("code-ldpc-bp-0iters-budget", MathError.Budget,
        fn () => LdpcCode.decodeBP badBpBdg (marg5, noisyLlrs))
      andalso raisesMathKind ("code-quantum-toric25-budget", MathError.Budget,
        fn () => QuantumCode.toricCode 25)
      andalso raisesMathKind ("code-quantum-tor6-wd-budget", MathError.Budget,
        fn () => QuantumCode.weightDistributions CodeBudget.strict16MiB tor6)
      andalso isUndetermined qMinRes
      andalso raisesMathKind ("float-integrate-gauss-n0-domain", MathError.Domain,
        fn () => Integrate.gaussLegendre 0)
      andalso raisesMathKind ("float-optimize-brent-negiter-domain", MathError.Domain,
        fn () => Optimize.brent {f = fn x => x, a = ~1.0, b = 1.0, tol = 1.0e~6, maxIter = ~1})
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
        ("pillar0-galoisring-algclosure-sparse-exact", testBomb11Pillar0GaloisClosureSparseExact),
        ("pillar1-group-perm-tc-rws-quotients", testBomb12GroupBombs),
        ("pillar2-ncalg-rep-bergman-clifford-meataxe", testBomb13NcalgAndRepBombs),
        ("pillar3-lie-reps-fplie-quantum-kacmoody", testBomb14LieBombs),
        ("pillar4-commalg-f4-fglm-invar-pmod-diff", testBomb15CommAlgBombs),
        ("pillar5-funfield-padic-nf-rr-witt-galois", testBomb16FunFieldPadicNfBombs),
        ("pillar6-topology-polytope-scheme-dd-milp", testBomb17TopologyPolytopeSchemeBombs),
        ("pillar7-csa-curve-modform-kneser-hilbert", testBomb18CsaCurveModformBombs),
        ("pillar8-linalg-comb-code-float-bz-bp-qecc", testBomb19LinalgCombCodeBombs)
      ]
    }
end

val () = MathBombBound.main ()
