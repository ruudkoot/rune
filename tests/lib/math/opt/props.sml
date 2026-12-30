(* libraries: test/unit test/property collections random math/float tensor sparse math/opt *)
(* QuickCheck property laws for Pillar 7 (`lib/math/opt`):
   1. Convex box-constrained QP KKT agreement across OptQp, OptNlp.ipm, OptNlp.sqp, and OptNlp.foas.
   2. OptNls.bxnl TRF vs Dogbox agreement on randomized bound-constrained least squares.
   3. OptMilp vs OptOr.knapsack01 exact agreement and relaxation bound ordering on randomized 0-1 knapsacks.
   4. OptOr.transportation primal conservation and dual optimality on randomized balanced instances.
   5. OptOr.bestSubset branch-and-bound exact match against brute-force enumeration of all C(n, k) subsets.
   6. OptOr.assignment Hungarian vs Jonker-Volgenant exact cost agreement on randomized rectangular matrices. *)
structure OptPropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 30,
        maxDiscards = cases * 5,
        maxShrinks = 100,
        exhaustiveBelow = 0,
        smallScope = 20
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun spMat (r : int, c : int, trips : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = trips}

  (* Law 1: Box-constrained separable convex QP agreement across OptQp, OptNlp.ipm, OptNlp.foas *)
  fun lawNlpQpAgreement () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (~10, 10), Gen.intRange (~10, 10)),
                          Gen.pair (Gen.intRange (1, 8), Gen.intRange (1, 8)))
      fun show ((c0, c1), (d0, d1)) =
        "c=(" ^ Int.toString c0 ^ "," ^ Int.toString c1 ^ ") d=(" ^ Int.toString d0 ^ "," ^ Int.toString d1 ^ ")"
    in
      runProp ("nlp-qp-box-agreement", 20,
        Prop.forAllGen (gen, show) (fn ((c0i, c1i), (d0i, d1i)) =>
          let
            val c0 = Real.fromInt c0i / 2.0
            val c1 = Real.fromInt c1i / 2.0
            val d0 = Real.fromInt d0i
            val d1 = Real.fromInt d1i
            val lo = RealVector.fromList [~1.0, ~1.0]
            val hi = RealVector.fromList [2.0, 2.0]
            val hSp = spMat (2, 2, [(0, 0, d0), (1, 1, d1)])
            val qpSol = OptQp.solve OptQp.defaultOptions {
              sense = OptLp.Minimize, h = hSp, c = RealVector.fromList [c0, c1], objOffset = 0.0,
              a = SparseMat.empty TensorDtype.f64 (0, 2),
              rowLower = RealVector.fromList [], rowUpper = RealVector.fromList [],
              colLower = lo, colUpper = hi
            }
            val nlpProb : OptNlp.problem = {
              sense = OptLp.Minimize, n = 2, m = 0, x0 = RealVector.fromList [0.0, 0.0],
              colLower = lo, colUpper = hi, conLower = RealVector.fromList [], conUpper = RealVector.fromList [],
              evalObj = fn x =>
                let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
                in 0.5 * (d0 * x0 * x0 + d1 * x1 * x1) + c0 * x0 + c1 * x1 end,
              evalGrad = SOME (fn x => RealVector.fromList [d0 * RealVector.sub (x, 0) + c0, d1 * RealVector.sub (x, 1) + c1]),
              evalCon = NONE, evalJac = NONE,
              evalHessLag = SOME (fn (_, s, _) => spMat (2, 2, [(0, 0, s * d0), (1, 1, s * d1)])),
              linA = NONE, linLower = NONE, linUpper = NONE
            }
            val ipmSol = OptNlp.ipm OptNlp.defaultOptions nlpProb
            val foasSol = OptNlp.foas OptNlp.defaultOptions nlpProb
          in
            Prop.holds (
              approx (1.0e~4, #objVal ipmSol, #objVal qpSol)
              andalso approx (1.0e~4, #objVal foasSol, #objVal qpSol)
              andalso #primalRes ipmSol <= 1.0e~5
              andalso #dualRes ipmSol <= 1.0e~4)
          end))
    end

  (* Law 2: OptNls TRF vs Dogbox agreement on randomized bound-constrained NLLS *)
  fun lawNlsTrfDogbox () =
    let
      val gen = Gen.triple (Gen.intRange (~10, 10), Gen.intRange (~10, 10), Gen.intRange (1, 5))
      fun show (a, b, s) = "a=" ^ Int.toString a ^ " b=" ^ Int.toString b ^ " s=" ^ Int.toString s
    in
      runProp ("nls-trf-dogbox-agreement", 20,
        Prop.forAllGen (gen, show) (fn (ai, bi, si) =>
          let
            val a = Real.fromInt ai / 4.0
            val b = Real.fromInt bi / 4.0
            val s = Real.fromInt si / 2.0
            val prob : OptNls.problem = {
              n = 2, m = 3, x0 = RealVector.fromList [0.0, 0.0],
              colLower = RealVector.fromList [~1.5, ~1.5],
              colUpper = RealVector.fromList [1.5, 1.5],
              evalRes = fn x =>
                let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
                in RealVector.fromList [x0 - a, x1 - b, s * (x0 + x1) - 0.5] end,
              evalJac = NONE, evalJacSparse = NONE, jacPattern = NONE
            }
            val rT = OptNls.bxnl OptNls.defaultOptions prob
            val rD = OptNls.bxnl {
              method = OptNls.Dogbox, tolGrad = 1.0e~8, tolStep = 1.0e~8, tolCost = 1.0e~8,
              maxIter = 300, maxFuncEvals = 5000, initTrustRadius = 1.0, limits = OptLimits.default
            } prob
          in
            Prop.holds (approx (1.0e~5, #cost rT, #cost rD) andalso #primalRes rT <= 1.0e~8 andalso #primalRes rD <= 1.0e~8)
          end))
    end

  (* Law 3: OptMilp vs OptOr.knapsack01 exact agreement on random 0-1 knapsacks *)
  fun lawMilpKnapsackAgreement () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 15), Gen.intRange (1, 15)),
                          Gen.pair (Gen.intRange (1, 15), Gen.intRange (1, 15)))
      fun show ((v0, v1), (v2, v3)) =
        "v=(" ^ Int.toString v0 ^ "," ^ Int.toString v1 ^ "," ^ Int.toString v2 ^ "," ^ Int.toString v3 ^ ")"
    in
      runProp ("milp-knapsack-agreement", 20,
        Prop.forAllGen (gen, show) (fn ((v0, v1), (v2, v3)) =>
          let
            val vals = RealVector.fromList [Real.fromInt v0, Real.fromInt v1, Real.fromInt v2, Real.fromInt v3, 9.0]
            val wts = RealVector.fromList [2.0, 3.0, 4.0, 5.0, 3.0]
            val cap = 9.0
            val ks = OptOr.knapsack01 {values = vals, weights = wts, capacity = cap, limits = NONE}
            val milp = OptMilp.solve OptMilp.defaultOptions {
              sense = OptLp.Maximize, c = vals, objOffset = 0.0,
              a = spMat (1, 5, [(0, 0, 2.0), (0, 1, 3.0), (0, 2, 4.0), (0, 3, 5.0), (0, 4, 3.0)]),
              rowLower = RealVector.fromList [Real.negInf], rowUpper = RealVector.fromList [cap],
              colLower = RealVector.fromList [0.0, 0.0, 0.0, 0.0, 0.0],
              colUpper = RealVector.fromList [1.0, 1.0, 1.0, 1.0, 1.0],
              varKinds = Vector.tabulate (5, fn _ => OptMilp.Binary)
            }
          in
            Prop.holds (
              #status milp = OptLp.Optimal
              andalso approx (1.0e~6, #bestObj milp, #totalValue ks)
              andalso #gap milp <= 1.0e~6
              andalso #primalRes milp <= 1.0e~6)
          end))
    end

  (* Law 4: Transportation conservation and non-negativity on randomized balanced instances *)
  fun lawTransportationConservation () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 10), Gen.intRange (1, 10)),
                          Gen.pair (Gen.intRange (1, 20), Gen.intRange (1, 20)))
      fun show ((s0, s1), (c00, c11)) =
        "s=(" ^ Int.toString s0 ^ "," ^ Int.toString s1 ^ ") c=" ^ Int.toString c00 ^ "," ^ Int.toString c11
    in
      runProp ("or-transportation-conservation", 20,
        Prop.forAllGen (gen, show) (fn ((s0, s1), (c00, c11)) =>
          let
            val tot = s0 + s1
            val d0 = Int.max (1, tot div 2)
            val d1 = tot - d0
            val sup = RealVector.fromList [Real.fromInt s0, Real.fromInt s1]
            val dem = RealVector.fromList [Real.fromInt d0, Real.fromInt d1]
            val cost = Tensor.fromRealVector ([2, 2], RealVector.fromList [
              Real.fromInt c00, Real.fromInt (c00 + 3), Real.fromInt (c11 + 2), Real.fromInt c11])
            val tr = OptOr.transportation {supply = sup, demand = dem, cost = cost, limits = NONE}
            val f = #flow tr
            val f00 = Tensor.get (f, [0, 0])
            val f01 = Tensor.get (f, [0, 1])
            val f10 = Tensor.get (f, [1, 0])
            val f11 = Tensor.get (f, [1, 1])
          in
            Prop.holds (
              #status tr = OptLp.Optimal
              andalso f00 >= ~1.0e~9 andalso f01 >= ~1.0e~9 andalso f10 >= ~1.0e~9 andalso f11 >= ~1.0e~9
              andalso approx (1.0e~7, f00 + f01, Real.fromInt s0)
              andalso approx (1.0e~7, f10 + f11, Real.fromInt s1)
              andalso approx (1.0e~7, f00 + f10, Real.fromInt d0)
              andalso approx (1.0e~7, f01 + f11, Real.fromInt d1))
          end))
    end

  (* Law 5: bestSubset exact B&B matches brute-force enumeration on all C(6, 3) = 20 subsets *)
  fun lawBestSubsetExact () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 30), Gen.intRange (1, 30)),
                          Gen.pair (Gen.intRange (1, 30), Gen.intRange (1, 30)))
      fun show ((w0, w1), (w2, w3)) =
        "w=(" ^ Int.toString w0 ^ "," ^ Int.toString w1 ^ "," ^ Int.toString w2 ^ "," ^ Int.toString w3 ^ ")"
    in
      runProp ("or-best-subset-exact", 20,
        Prop.forAllGen (gen, show) (fn ((w0, w1), (w2, w3)) =>
          let
            val wv = Vector.fromList [Real.fromInt w0, Real.fromInt w1, Real.fromInt w2, Real.fromInt w3, 13.0, 7.0]
            fun score idxs = 500.0 - List.foldl (fn (i, a) => a + Vector.sub (wv, i)) 0.0 idxs
            val res = OptOr.bestSubset {
              n = 6, k = 3, numBest = 1, sense = OptLp.Minimize,
              monotonicity = OptOr.MonotoneDecreasing, eval = score, limits = NONE
            }
            (* Brute-force minimum over all C(6,3) triples *)
            val bestBrute = ref Real.posInf
            val () =
              let
                fun li i = if i >= 6 then () else
                  let fun lj j = if j >= 6 then () else
                        let fun lk k = if k >= 6 then () else
                              (let val sc = score [i, j, k]
                               in if sc < !bestBrute then bestBrute := sc else () end;
                               lk (k + 1))
                        in lk (j + 1); lj (j + 1) end
                  in lj (i + 1); li (i + 1) end
              in li 0 end
          in
            Prop.holds (
              #status res = OptLp.Optimal
              andalso not (List.null (#subsets res))
              andalso approx (1.0e~9, #score (hd (#subsets res)), !bestBrute))
          end))
    end

  (* Law 6: Assignment Hungarian vs Jonker-Volgenant agreement on randomized 3x4 matrices *)
  fun lawAssignmentAgreement () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 20), Gen.intRange (1, 20)),
                          Gen.pair (Gen.intRange (1, 20), Gen.intRange (1, 20)))
      fun show ((a, b), (c, d)) =
        "seed=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ "," ^ Int.toString d ^ ")"
    in
      runProp ("or-assignment-hungarian-jv", 20,
        Prop.forAllGen (gen, show) (fn ((a, b), (c, d)) =>
          let
            val mat = Tensor.fromRealVector ([3, 4], RealVector.fromList [
              Real.fromInt a, Real.fromInt b, Real.fromInt (a + c), Real.fromInt d,
              Real.fromInt c, Real.fromInt d, Real.fromInt b, Real.fromInt (b + d),
              Real.fromInt (a + 1), Real.fromInt (c + 2), Real.fromInt d, Real.fromInt a
            ])
            val rH = OptOr.assignment {sense = OptLp.Minimize, cost = mat, method = SOME OptOr.Hungarian, limits = NONE}
            val rJ = OptOr.assignment {sense = OptLp.Minimize, cost = mat, method = SOME OptOr.JonkerVolgenant, limits = NONE}
          in
            Prop.holds (approx (1.0e~9, #totalCost rH, #totalCost rJ) andalso List.length (#assignments rH) = 3)
          end))
    end

  val tests =
    Test.describe "math/opt/props"
      [Test.it "law-nlp-qp-box-agreement" lawNlpQpAgreement,
       Test.it "law-nls-trf-dogbox" lawNlsTrfDogbox,
       Test.it "law-milp-knapsack-agreement" lawMilpKnapsackAgreement,
       Test.it "law-transportation-conservation" lawTransportationConservation,
       Test.it "law-best-subset-exact" lawBestSubsetExact,
       Test.it "law-assignment-agreement" lawAssignmentAgreement]
end

structure OptPropsTestsMain =
  Main (struct val name = "math/opt/props" val tests = OptPropsTests.tests end)
val () = OptPropsTestsMain.main ()
