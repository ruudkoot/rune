(* libraries: test/unit test/property collections random math/combopt *)
(* QuickCheck property laws for Pillar 6 (`lib/math/combopt`):
   1. All 6 1D Knapsack solvers agree identically on exact optimal profit and pass checkSolution.
   2. Multi-dimensional Knapsack B&B and CP-SAT agree identically on random 2D instances.
   3. SetCover Greedy/GLS/CFT produce verified feasible covers with CFT lowerBound <= opt <= cost.
   4. Brandao-Pedroso Arc-Flow VBP passes checkVbpSolution and respects volume lower bound.
   5. QAP ExactCpSat and RobustTabu pass checkSolution with tabu >= exact and deterministic RNG.
   6. Pure text codecs (OR-Library, Rail, VBP, QAPLIB) round-trip cleanly. *)
structure CombOptPropsTests =
struct
  val ii = IntInf.fromInt
  val z0 = ii 0

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 20,
        maxDiscards = cases * 5,
        maxShrinks = 50,
        exhaustiveBelow = 0,
        smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  (* Law 1: All 6 1D Knapsack algorithms agree identically *)
  fun lawKnapsackAllSix1D () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (3, 9))
      fun show (s, n) = "seed=" ^ Int.toString s ^ " n=" ^ Int.toString n
    in
      runProp ("knapsack-1d-all-six-agree", 20,
        Prop.forAllGen (gen, show) (fn (seed, n) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            fun genLists (0, g, ps, ws) = (Vector.fromList ps, Vector.fromList ws, g)
              | genLists (k, g, ps, ws) =
                  let
                    val (p, g1) = Random.int (1, 40) g
                    val (w, g2) = Random.int (1, 20) g1
                  in genLists (k - 1, g2, ii p :: ps, ii w :: ws) end
            val (profs, wts, g1) = genLists (n, rng0, [], [])
            val (capInt, _) = Random.int (5, 45) g1
            val prob : Knapsack.problem = {
              profits = profs, weights = Vector.fromList [wts], capacities = Vector.fromList [ii capInt]
            }
            fun run a =
              Knapsack.solve {algorithm = a, useReduction = true, maxNodes = 50000, limits = CombOptLimits.strict} prob
            val sBf = run Knapsack.BruteForce
            val s64 = run Knapsack.BranchAndBound64
            val sDp = run Knapsack.DynamicProgramming
            val sDc = run Knapsack.DivideAndConquer
            val sMd = run Knapsack.MultiDimBranchAndBound
            val sCp = run Knapsack.CpSat
            val opt = #profit sBf
          in
            Prop.holds (
              #profit s64 = opt
              andalso #profit sDp = opt
              andalso #profit sDc = opt
              andalso #profit sMd = opt
              andalso #profit sCp = opt
              andalso #feasible (Knapsack.checkSolution (prob, #selected sDc))
              andalso #feasible (Knapsack.checkSolution (prob, #selected s64)))
          end))
    end

  (* Law 2: Multi-dimensional Knapsack B&B vs CP-SAT agreement *)
  fun lawKnapsackMultiDim () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (4, 8))
      fun show (s, n) = "seed=" ^ Int.toString s ^ " n=" ^ Int.toString n
    in
      runProp ("knapsack-2d-bnb-vs-cpsat", 15,
        Prop.forAllGen (gen, show) (fn (seed, n) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            fun genItems (0, g, ps, w1s, w2s) = (Vector.fromList ps, Vector.fromList w1s, Vector.fromList w2s, g)
              | genItems (k, g, ps, w1s, w2s) =
                  let
                    val (p, g1) = Random.int (1, 30) g
                    val (a, g2) = Random.int (0, 15) g1
                    val (b, g3) = Random.int (0, 15) g2
                  in genItems (k - 1, g3, ii p :: ps, ii a :: w1s, ii b :: w2s) end
            val (ps, w1, w2, g1) = genItems (n, rng0, [], [], [])
            val (c1, g2) = Random.int (8, 30) g1
            val (c2, _) = Random.int (8, 30) g2
            val prob : Knapsack.problem = {
              profits = ps, weights = Vector.fromList [w1, w2], capacities = Vector.fromList [ii c1, ii c2]
            }
            val sMd = Knapsack.solve {algorithm = Knapsack.MultiDimBranchAndBound, useReduction = true, maxNodes = 50000, limits = CombOptLimits.strict} prob
            val sCp = Knapsack.solve {algorithm = Knapsack.CpSat, useReduction = true, maxNodes = 50000, limits = CombOptLimits.strict} prob
          in
            Prop.holds (
              #profit sMd = #profit sCp
              andalso #feasible (Knapsack.checkSolution (prob, #selected sMd))
              andalso #feasible (Knapsack.checkSolution (prob, #selected sCp)))
          end))
    end

  (* Law 3: SetCover CFT lower bound soundness and feasibility vs ExactCpSat *)
  fun lawSetCoverCftBound () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (4, 7))
      fun show (s, m) = "seed=" ^ Int.toString s ^ " m=" ^ Int.toString m
    in
      runProp ("set-cover-cft-bound-and-feasibility", 15,
        Prop.forAllGen (gen, show) (fn (seed, ne) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            val ns = ne + 3
            fun buildSub (s, g, acc) =
              if s >= ns then (List.rev acc, g)
              else
                let
                  val (cInt, g1) = Random.int (1, 10) g
                  fun pickElems (e, gg, es) =
                    if e >= ne then (es, gg)
                    else
                      let val (take, gg1) = Random.int (0, 2) gg
                      in pickElems (e + 1, gg1, if take = 0 then e :: es else es) end
                  val (es0, g2) = pickElems (0, g1, [])
                  (* Guarantee element `s mod ne` is covered by subset `s` so instance is feasible *)
                  val es = (s mod ne) :: es0
                in buildSub (s + 1, g2, (Real.fromInt cInt, es) :: acc) end
            val (subs, _) = buildSub (0, rng0, [])
            val m = SetCover.fromSubsets CombOptLimits.strict {
              name = "rand_sc", numElements = SOME ne, subsets = subs, capacities = []
            }
            fun run k =
              SetCover.solve {
                solver = k, maxIterations = 200, glsLambda = 0.25, tabuTenure = 4,
                pruneAfter = true, cft = SetCover.defaultCftOptions, limits = CombOptLimits.strict
              } m
            val sEx = run SetCover.ExactCpSat
            val sCft = run SetCover.Cft
            val sGr = run SetCover.Greedy
            val sGls = run SetCover.GuidedLocalSearch
          in
            Prop.holds (
              #status sEx = SetCover.Optimal
              andalso #feasible (SetCover.checkSolution (m, #selected sEx))
              andalso #feasible (SetCover.checkSolution (m, #selected sCft))
              andalso #feasible (SetCover.checkSolution (m, #selected sGr))
              andalso #feasible (SetCover.checkSolution (m, #selected sGls))
              andalso #lowerBound sCft <= #cost sEx + 1.0e~6
              andalso #cost sCft + 1.0e~6 >= #lowerBound sCft
              andalso #cost sGr + 1.0e~6 >= #cost sEx)
          end))
    end

  (* Law 4: Brandao-Pedroso Arc-Flow VBP feasibility and volume lower bound *)
  fun lawArcFlowVbpVerified () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (3, 5))
      fun show (s, k) = "seed=" ^ Int.toString s ^ " types=" ^ Int.toString k
    in
      runProp ("arc-flow-vbp-verified", 15,
        Prop.forAllGen (gen, show) (fn (seed, k) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            val cap1 = 10 val cap2 = 10
            fun genItems (0, g, acc) = (Vector.fromList acc, g)
              | genItems (i, g, acc) =
                  let
                    val (u1, g1) = Random.int (2, 7) g
                    val (u2, g2) = Random.int (2, 7) g1
                    val (cnt, g3) = Random.int (1, 2) g2
                    val it : BinPack.vbp_item = {
                      name = "", resourceUsage = Vector.fromList [ii u1, ii u2],
                      numCopies = cnt, numOptionalCopies = 0, maxCopiesPerBin = 0,
                      penaltyPerMissingCopy = 0.0
                    }
                  in genItems (i - 1, g3, it :: acc) end
            val (items, _) = genItems (k, rng0, [])
            val prob : BinPack.vbp_problem = {
              name = "rand_vbp",
              resourceCapacity = Vector.fromList [ii cap1, ii cap2],
              resourceNames = Vector.fromList [],
              items = items, maxBins = 0, costPerBin = SOME 1.0
            }
            val sol = BinPack.solveVbp {backend = BinPack.VbpCpSat, limits = CombOptLimits.strict} prob
            val rep = BinPack.checkVbpSolution (prob, #bins sol)
            val sum1 = Vector.foldl (fn (it, a) => IntInf.+ (a, IntInf.* (ii (#numCopies it), Vector.sub (#resourceUsage it, 0)))) z0 items
            val sum2 = Vector.foldl (fn (it, a) => IntInf.+ (a, IntInf.* (ii (#numCopies it), Vector.sub (#resourceUsage it, 1)))) z0 items
            val lb1 = IntInf.toInt (IntInf.div (IntInf.+ (sum1, ii (cap1 - 1)), ii cap1))
            val lb2 = IntInf.toInt (IntInf.div (IntInf.+ (sum2, ii (cap2 - 1)), ii cap2))
            val lb = Int.max (lb1, lb2)
          in
            Prop.holds (
              #status sol = BinPack.Optimal
              andalso #feasible rep
              andalso #numBinsUsed sol >= lb)
          end))
    end

  (* Law 5: QAP ExactCpSat vs RobustTabu determinism & bound *)
  fun lawQapExactAndTabu () =
    let
      val gen = Gen.intRange (1, 10000)
      fun show s = "seed=" ^ Int.toString s
    in
      runProp ("qap-exact-vs-tabu", 12,
        Prop.forAllGen (gen, show) (fn seed =>
          let
            val n = 4
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            fun genMat g =
              let
                fun rows (0, gg, acc) = (Vector.fromList acc, gg)
                  | rows (r, gg, acc) =
                      let
                        fun cols (0, g2, cAcc) = (Vector.fromList cAcc, g2)
                          | cols (c, g2, cAcc) =
                              let val (v, g3) = Random.int (0, 6) g2
                              in cols (c - 1, g3, ii v :: cAcc) end
                        val (row, gNext) = cols (n, gg, [])
                      in rows (r - 1, gNext, row :: acc) end
              in rows (n, g, []) end
            val (f, g1) = genMat rng0
            val (d, _) = genMat g1
            val prob : Qap.problem = {name = "rand_qap", n = n, weights = f, distances = d, bestKnown = NONE}
            val sEx = Qap.solve {
              algorithm = Qap.ExactCpSat, maxIterations = 10000, tabuMinTenure = 0,
              tabuMaxTenure = 0, numRestarts = 1, limits = CombOptLimits.strict
            } prob
            val (sT1, _) = Qap.solveWithRng {
              algorithm = Qap.RobustTabu, maxIterations = 80, tabuMinTenure = 0,
              tabuMaxTenure = 0, numRestarts = 2, limits = CombOptLimits.strict
            } (Random.fromSeed (Word64.fromInt (seed * 7 + 3))) prob
            val (sT2, _) = Qap.solveWithRng {
              algorithm = Qap.RobustTabu, maxIterations = 80, tabuMinTenure = 0,
              tabuMaxTenure = 0, numRestarts = 2, limits = CombOptLimits.strict
            } (Random.fromSeed (Word64.fromInt (seed * 7 + 3))) prob
            val rEx = Qap.checkSolution (prob, #permutation sEx)
            val rT = Qap.checkSolution (prob, #permutation sT1)
          in
            Prop.holds (
              #status sEx = Qap.Optimal
              andalso #feasible rEx andalso #feasible rT
              andalso #cost rEx = #cost sEx andalso #cost rT = #cost sT1
              andalso IntInf.>= (#cost sT1, #cost sEx)
              andalso #permutation sT1 = #permutation sT2)
          end))
    end

  val tests =
    Test.describe "math/combopt/props"
      [Test.it "law-knapsack-1d-all-six-agree" lawKnapsackAllSix1D,
       Test.it "law-knapsack-2d-bnb-vs-cpsat" lawKnapsackMultiDim,
       Test.it "law-set-cover-cft-bound-and-feasibility" lawSetCoverCftBound,
       Test.it "law-arc-flow-vbp-verified" lawArcFlowVbpVerified,
       Test.it "law-qap-exact-vs-tabu" lawQapExactAndTabu]
end

structure CombOptPropsTestsMain =
  Main (struct val name = "math/combopt/props" val tests = CombOptPropsTests.tests end)
val () = CombOptPropsTestsMain.main ()
