(* libraries: test/unit collections fd graph graph/exact math/opt compat/ortools/base *)
(* End-to-end acceptance suite exercising Pillar 0 Milestone P0.M5
   (`lib/compat/ortools/base`):
   - `OrToolsGraph`: `SimpleMaxFlow`, `SimpleMinCostFlow`,
     `solveMaxFlowWithMinCost`, `SimpleLinearSumAssignment`, and signed 64-bit
     overflow/input boundary statuses.
   - `OrToolsUtil`: `Domain`, `PiecewiseLinearFunction`, and `AffineRelation`.
   - `OrToolsCp`: immutable legacy `ortools/constraint_solver` facade over
     `FdSolver` (N-Queens, Sudoku/AllDiff, AllDifferentExcept0, Knapsack/Linear,
     Element, Pack, Diffn, Inverse, Allowed/ForbiddenAssignments, Cumulative,
     Circuit, Reservoir, Count, Deviation, Automaton, and validation). *)
structure OrToolsBaseCompatTest =
struct
  infix 1 |>
  fun x |> f = f x

  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0
  val z1 = ii 1
  val z2 = ii 2
  val int64Max : IntInf.int = IntInf.- (IntInf.pow (z2, 63), z1)
  val int64Min : IntInf.int = IntInf.~ (IntInf.pow (z2, 63))

  fun eqInt (label : string, expected : int, actual : int) : unit =
    check (label ^ " (expected " ^ Int.toString expected ^ ", got " ^ Int.toString actual ^ ")",
           expected = actual)

  fun eqInf (label : string, expected : IntInf.int, actual : IntInf.int) : unit =
    check (label ^ " (expected " ^ IntInf.toString expected ^ ", got " ^ IntInf.toString actual ^ ")",
           expected = actual)

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Domain => true

  fun raisesOptError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle OptError.Error _ => true

  fun listContains (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun allDistinctInf (xs : IntInf.int list) : bool =
    case xs of
      [] => true
    | x :: rest => (not (List.exists (fn y => y = x) rest)) andalso allDistinctInf rest

  (* ---- 1. OrToolsGraph ---- *)

  fun testOrToolsGraphMaxFlow () : unit =
    let
      (* Canonical OR-Tools 5-node max-flow example (0 -> 4, max flow = 60) *)
      val m0 = OrToolsGraph.emptyMaxFlow ()
      val (a0, m1) = OrToolsGraph.addArcWithCapacity (0, 1, ii 20) m0
      val (a1, m2) = OrToolsGraph.addArcWithCapacity (0, 2, ii 30) m1
      val (a2, m3) = OrToolsGraph.addArcWithCapacity (0, 3, ii 10) m2
      val (a3, m4) = OrToolsGraph.addArcWithCapacity (1, 2, ii 40) m3
      val (a4, m5) = OrToolsGraph.addArcWithCapacity (1, 4, ii 30) m4
      val (a5, m6) = OrToolsGraph.addArcWithCapacity (2, 3, ii 10) m5
      val (a6, m7) = OrToolsGraph.addArcWithCapacity (2, 4, ii 20) m6
      val (a7, m8) = OrToolsGraph.addArcWithCapacity (3, 2, ii 5) m7
      val (a8, m9) = OrToolsGraph.addArcWithCapacity (3, 4, ii 20) m8
      val () = check ("maxFlow arc ids sequential",
        a0 = 0 andalso a1 = 1 andalso a2 = 2 andalso a3 = 3 andalso a4 = 4
        andalso a5 = 5 andalso a6 = 6 andalso a7 = 7 andalso a8 = 8)

      (* Immutability: m0 is still empty *)
      val resEmpty = OrToolsGraph.solveMaxFlow (0, 4) m0
      val () = check ("empty maxFlow optimal=0",
        #status resEmpty = OrToolsGraph.MaxFlowOptimal
        andalso #optimalFlow resEmpty = z0
        andalso Vector.length (#flows resEmpty) = 0)

      val res = OrToolsGraph.solveMaxFlow (0, 4) m9
      val () = check ("maxFlow status Optimal", #status res = OrToolsGraph.MaxFlowOptimal)
      val () = eqInf ("maxFlow optimalFlow=60", ii 60, #optimalFlow res)
      val () = eqInt ("maxFlow flows length=9", 9, Vector.length (#flows res))
      val outSrc =
        IntInf.+ (IntInf.+ (Vector.sub (#flows res, 0), Vector.sub (#flows res, 1)),
                  Vector.sub (#flows res, 2))
      val inSink =
        IntInf.+ (IntInf.+ (Vector.sub (#flows res, 4), Vector.sub (#flows res, 6)),
                  Vector.sub (#flows res, 8))
      val () = eqInf ("maxFlow outflow at source=60", ii 60, outSrc)
      val () = eqInf ("maxFlow inflow at sink=60", ii 60, inSink)
      val () = check ("maxFlow min-cut separates 0 and 4",
        listContains (0, #sourceSideMinCut res)
        andalso listContains (4, #sinkSideMinCut res)
        andalso not (listContains (4, #sourceSideMinCut res))
        andalso not (listContains (0, #sinkSideMinCut res)))

      (* Parallel arcs + self-loop + non-trivial min-cut *)
      val (_, mp1) = OrToolsGraph.addArcWithCapacity (0, 1, ii 7) (OrToolsGraph.emptyMaxFlow ())
      val (_, mp2) = OrToolsGraph.addArcWithCapacity (0, 1, ii 5) mp1
      val (_, mp3) = OrToolsGraph.addArcWithCapacity (1, 1, ii 100) mp2
      val (_, mp4) = OrToolsGraph.addArcWithCapacity (1, 2, ii 9) mp3
      val resP = OrToolsGraph.solveMaxFlow (0, 2) mp4
      val () = check ("parallel+loop maxFlow=9",
        #status resP = OrToolsGraph.MaxFlowOptimal
        andalso #optimalFlow resP = ii 9
        andalso Vector.sub (#flows resP, 2) = z0
        andalso #sourceSideMinCut resP = [0, 1]
        andalso #sinkSideMinCut resP = [2])

      (* Bad inputs *)
      val resSame = OrToolsGraph.solveMaxFlow (1, 1) m9
      val resNegSrc = OrToolsGraph.solveMaxFlow (~1, 4) m9
      val (_, mNegCap) = OrToolsGraph.addArcWithCapacity (0, 1, ii ~5) (OrToolsGraph.emptyMaxFlow ())
      val resNegCap = OrToolsGraph.solveMaxFlow (0, 1) mNegCap
      val (_, mNegNode) = OrToolsGraph.addArcWithCapacity (~2, 1, ii 5) (OrToolsGraph.emptyMaxFlow ())
      val resNegNode = OrToolsGraph.solveMaxFlow (0, 1) mNegNode
      val () = check ("maxFlow bad inputs return MaxFlowBadInput",
        #status resSame = OrToolsGraph.MaxFlowBadInput
        andalso #status resNegSrc = OrToolsGraph.MaxFlowBadInput
        andalso #status resNegCap = OrToolsGraph.MaxFlowBadInput
        andalso #status resNegNode = OrToolsGraph.MaxFlowBadInput)

      (* Signed 64-bit boundary & overflow tests *)
      val (_, mExactMax) = OrToolsGraph.addArcWithCapacity (0, 1, int64Max) (OrToolsGraph.emptyMaxFlow ())
      val resExactMax = OrToolsGraph.solveMaxFlow (0, 1) mExactMax
      val () = check ("maxFlow exact int64Max succeeds",
        #status resExactMax = OrToolsGraph.MaxFlowOptimal
        andalso #optimalFlow resExactMax = int64Max)

      val (_, mCapOvf) =
        OrToolsGraph.addArcWithCapacity (0, 1, IntInf.+ (int64Max, z1)) (OrToolsGraph.emptyMaxFlow ())
      val resCapOvf = OrToolsGraph.solveMaxFlow (0, 1) mCapOvf
      val () = check ("maxFlow cap=2^63 -> MaxFlowPossibleOverflow",
        #status resCapOvf = OrToolsGraph.MaxFlowPossibleOverflow)

      val (_, mSumOvf1) = OrToolsGraph.addArcWithCapacity (0, 1, int64Max) (OrToolsGraph.emptyMaxFlow ())
      val (_, mSumOvf2) = OrToolsGraph.addArcWithCapacity (0, 1, z1) mSumOvf1
      val resSumOvf = OrToolsGraph.solveMaxFlow (0, 1) mSumOvf2
      val () = check ("maxFlow parallel flow sum=2^63 -> MaxFlowPossibleOverflow",
        #status resSumOvf = OrToolsGraph.MaxFlowPossibleOverflow)
    in () end

  fun testOrToolsGraphMinCostFlow () : unit =
    let
      (* Canonical OR-Tools SimpleMinCostFlow 5-node example: optimalCost = 150 *)
      val arcs = [
        (0, 1, 15, 4), (0, 2, 8, 4), (1, 2, 20, 2), (1, 3, 4, 2),
        (1, 4, 10, 6), (2, 3, 15, 1), (2, 4, 4, 3), (3, 4, 20, 2), (4, 2, 5, 3)
      ]
      fun addAll ([], m) = m
        | addAll ((u, v, cap, cost) :: rest, m) =
            let val (_, m') = OrToolsGraph.addArcWithCapacityAndUnitCost (u, v, ii cap, ii cost) m
            in addAll (rest, m') end
      val m0 = addAll (arcs, OrToolsGraph.emptyMinCostFlow ())
      val mBal =
        m0
        |> OrToolsGraph.setNodeSupply (0, ii 99) (* overwritten below *)
        |> OrToolsGraph.setNodeSupply (0, ii 20)
        |> OrToolsGraph.setNodeSupply (3, ii ~5)
        |> OrToolsGraph.setNodeSupply (4, ii ~15)
      val resBal = OrToolsGraph.solveMinCostFlow mBal
      val () = check ("mcf balanced Optimal", #status resBal = OrToolsGraph.McfOptimal)
      val () = eqInf ("mcf balanced optimalCost=150", ii 150, #optimalCost resBal)
      val () = eqInf ("mcf balanced maximumFlow=20", ii 20, #maximumFlow resBal)
      val () = eqInt ("mcf balanced flows length=9", 9, Vector.length (#flows resBal))

      (* Unbalanced supplies rejected by solveMinCostFlow *)
      val mUnbal = OrToolsGraph.setNodeSupply (0, ii 25) mBal
      val resUnbal = OrToolsGraph.solveMinCostFlow mUnbal
      val () = check ("mcf unbalanced -> McfUnbalanced",
        #status resUnbal = OrToolsGraph.McfUnbalanced)

      (* Infeasible balanced instance *)
      val (_, mi1) = OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, ii 5, ii 2) (OrToolsGraph.emptyMinCostFlow ())
      val mi2 = mi1 |> OrToolsGraph.setNodeSupply (0, ii 10) |> OrToolsGraph.setNodeSupply (1, ii ~10)
      val resInf = OrToolsGraph.solveMinCostFlow mi2
      val () = check ("mcf infeasible -> McfInfeasible",
        #status resInf = OrToolsGraph.McfInfeasible)

      (* solveMaxFlowWithMinCost on unbalanced + capacity-limited network *)
      val (_, mf1) = OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, ii 4, ii 10) (OrToolsGraph.emptyMinCostFlow ())
      val (_, mf2) = OrToolsGraph.addArcWithCapacityAndUnitCost (0, 2, ii 7, ii 2) mf1
      val (_, mf3) = OrToolsGraph.addArcWithCapacityAndUnitCost (1, 3, ii 6, ii 1) mf2
      val (_, mf4) = OrToolsGraph.addArcWithCapacityAndUnitCost (2, 3, ii 5, ii 3) mf3
      val mf5 =
        mf4
        |> OrToolsGraph.setNodeSupply (0, ii 20)
        |> OrToolsGraph.setNodeSupply (3, ii ~15)
      (* Max flow = min(4,6) + min(7,5) = 4 + 5 = 9; cost = 4*(10+1) + 5*(2+3) = 44 + 25 = 69 *)
      val resMax = OrToolsGraph.solveMaxFlowWithMinCost mf5
      val () = check ("solveMaxFlowWithMinCost Optimal",
        #status resMax = OrToolsGraph.McfOptimal)
      val () = eqInf ("solveMaxFlowWithMinCost maxFlow=9", ii 9, #maximumFlow resMax)
      val () = eqInf ("solveMaxFlowWithMinCost cost=69", ii 69, #optimalCost resMax)

      (* Negative unit costs (acyclic) *)
      val (_, mn1) = OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, ii 5, ii ~3) (OrToolsGraph.emptyMinCostFlow ())
      val (_, mn2) = OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, ii 5, ii 4) mn1
      val mn3 = mn2 |> OrToolsGraph.setNodeSupply (0, ii 6) |> OrToolsGraph.setNodeSupply (1, ii ~6)
      val resNeg = OrToolsGraph.solveMinCostFlow mn3
      (* 5 units at -3 (-15) + 1 unit at 4 (+4) = -11 *)
      val () = check ("mcf negative unit costs optimal=-11",
        #status resNeg = OrToolsGraph.McfOptimal
        andalso #optimalCost resNeg = ii ~11
        andalso #maximumFlow resNeg = ii 6)

      (* Signed 64-bit overflow boundaries *)
      val (_, mcOvf1) =
        OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, ii 1, IntInf.+ (int64Max, z1))
          (OrToolsGraph.emptyMinCostFlow ())
      val mcOvf2 = mcOvf1 |> OrToolsGraph.setNodeSupply (0, z1) |> OrToolsGraph.setNodeSupply (1, ii ~1)
      val () = check ("mcf unitCost=2^63 -> McfBadCostRange",
        #status (OrToolsGraph.solveMinCostFlow mcOvf2) = OrToolsGraph.McfBadCostRange)

      val scaledLimit = IntInf.div (int64Max, ii 6) (* n=2 => 2*(n+1)=6 *)
      val (_, msOvf1) =
        OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, ii 1, IntInf.+ (scaledLimit, z1))
          (OrToolsGraph.emptyMinCostFlow ())
      val msOvf2 = msOvf1 |> OrToolsGraph.setNodeSupply (0, z1) |> OrToolsGraph.setNodeSupply (1, ii ~1)
      val () = check ("mcf scaled cost overflow -> McfBadCostRange",
        #status (OrToolsGraph.solveMinCostFlow msOvf2) = OrToolsGraph.McfBadCostRange)

      (* Total cost overflow: unitCost <= scaledLimit, flow = 10 => unitCost * flow > int64Max *)
      val (_, mtOvf1) =
        OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, ii 10, scaledLimit)
          (OrToolsGraph.emptyMinCostFlow ())
      val mtOvf2 = mtOvf1 |> OrToolsGraph.setNodeSupply (0, ii 10) |> OrToolsGraph.setNodeSupply (1, ii ~10)
      val () = check ("mcf totalCost overflow -> McfBadCostRange",
        #status (OrToolsGraph.solveMinCostFlow mtOvf2) = OrToolsGraph.McfBadCostRange)

      (* Capacity / supply int64 boundary -> McfBadResult *)
      val (_, mCapBad) =
        OrToolsGraph.addArcWithCapacityAndUnitCost (0, 1, IntInf.+ (int64Max, z1), z1)
          (OrToolsGraph.emptyMinCostFlow ())
      val () = check ("mcf cap=2^63 -> McfBadResult",
        #status (OrToolsGraph.solveMinCostFlow mCapBad) = OrToolsGraph.McfBadResult)

      val mSupBad =
        OrToolsGraph.emptyMinCostFlow ()
        |> OrToolsGraph.setNodeSupply (0, IntInf.- (int64Min, z1))
      val () = check ("mcf supply < -2^63 -> McfBadResult",
        #status (OrToolsGraph.solveMinCostFlow mSupBad) = OrToolsGraph.McfBadResult)
    in () end

  fun testOrToolsGraphAssignment () : unit =
    let
      (* Canonical OR-Tools 4x4 assignment problem *)
      val costs = [
        (0, 0, 90), (0, 1, 76), (0, 2, 75), (0, 3, 70),
        (1, 0, 35), (1, 1, 85), (1, 2, 55), (1, 3, 65),
        (2, 0, 125), (2, 1, 95), (2, 2, 90), (2, 3, 105),
        (3, 0, 45), (3, 1, 110), (3, 2, 95), (3, 3, 115)
      ]
      fun build ([], m) = m
        | build ((l, r, c) :: rest, m) =
            let val (_, m') = OrToolsGraph.addAssignmentArc (l, r, ii c) m
            in build (rest, m') end
      val mEmpty = OrToolsGraph.emptyLinearSumAssignment ()
      val resEmpty = OrToolsGraph.solveLinearSumAssignment mEmpty
      val () = check ("assignment empty Optimal=0",
        #status resEmpty = OrToolsGraph.AssignOptimal
        andalso #optimalCost resEmpty = z0
        andalso Vector.length (#rightMate resEmpty) = 0)

      val m4 = build (costs, mEmpty)
      val res4 = OrToolsGraph.solveLinearSumAssignment m4
      (* Optimal: 0->3 (70), 1->2 (55), 2->1 (95), 3->0 (45) => total = 265 *)
      val () = check ("assignment 4x4 Optimal", #status res4 = OrToolsGraph.AssignOptimal)
      val () = eqInf ("assignment 4x4 optimalCost=265", ii 265, #optimalCost res4)
      val () = check ("assignment 4x4 rightMate bijection",
        Vector.sub (#rightMate res4, 0) = SOME 3
        andalso Vector.sub (#rightMate res4, 1) = SOME 2
        andalso Vector.sub (#rightMate res4, 2) = SOME 1
        andalso Vector.sub (#rightMate res4, 3) = SOME 0)

      (* Infeasible sparse assignment *)
      val (_, mi1) = OrToolsGraph.addAssignmentArc (0, 0, ii 10) mEmpty
      val (_, mi2) = OrToolsGraph.addAssignmentArc (1, 0, ii 20) mi1
      val (_, mi3) = OrToolsGraph.addAssignmentArc (0, 1, ii 30) mi2
      (* Wait: 0->1, 1->0 IS feasible! Make node 1 have no incident right edges other than 0, and 0 only to 0 *)
      val (_, mb1) = OrToolsGraph.addAssignmentArc (0, 0, ii 5) mEmpty
      val (_, mb2) = OrToolsGraph.addAssignmentArc (1, 0, ii 6) mb1
      val resInfeas = OrToolsGraph.solveLinearSumAssignment mb2
      val () = check ("assignment missing right node -> AssignInfeasible",
        #status resInfeas = OrToolsGraph.AssignInfeasible)
      val () = check ("assignment feasible sparse check",
        #status (OrToolsGraph.solveLinearSumAssignment mi3) = OrToolsGraph.AssignOptimal
        andalso #optimalCost (OrToolsGraph.solveLinearSumAssignment mi3) = ii 50)

      (* Negative node index -> AssignInfeasible *)
      val (_, mBadIdx) = OrToolsGraph.addAssignmentArc (~1, 0, ii 5) mEmpty
      val () = check ("assignment negative index -> AssignInfeasible",
        #status (OrToolsGraph.solveLinearSumAssignment mBadIdx) = OrToolsGraph.AssignInfeasible)

      (* Signed 64-bit overflow boundaries *)
      val (_, mo1) = OrToolsGraph.addAssignmentArc (0, 0, IntInf.+ (int64Max, z1)) mEmpty
      val () = check ("assignment cost=2^63 -> AssignPossibleOverflow",
        #status (OrToolsGraph.solveLinearSumAssignment mo1) = OrToolsGraph.AssignPossibleOverflow)

      val maxSafe2 = IntInf.div (int64Max, ii 3) (* n=2 => n+1=3 *)
      val (_, mo2a) = OrToolsGraph.addAssignmentArc (0, 0, IntInf.+ (maxSafe2, z1)) mEmpty
      val (_, mo2b) = OrToolsGraph.addAssignmentArc (1, 1, z0) mo2a
      val () = check ("assignment scaled cost overflow -> AssignPossibleOverflow",
        #status (OrToolsGraph.solveLinearSumAssignment mo2b) = OrToolsGraph.AssignPossibleOverflow)

      val (_, mo3a) = OrToolsGraph.addAssignmentArc (0, 0, IntInf.~ (IntInf.+ (maxSafe2, z1))) mEmpty
      val (_, mo3b) = OrToolsGraph.addAssignmentArc (1, 1, z0) mo3a
      val () = check ("assignment negative scaled cost overflow -> AssignPossibleOverflow",
        #status (OrToolsGraph.solveLinearSumAssignment mo3b) = OrToolsGraph.AssignPossibleOverflow)
    in () end

  (* ---- 2. OrToolsUtil ---- *)

  fun testOrToolsUtil () : unit =
    let
      (* Domain *)
      val d1 = OrToolsUtil.domainFromValues [ii 5, ii 1, ii 2, ii 3, ii 8]
      val d2 = OrToolsUtil.domainFromFlatIntervals [ii 2, ii 6, ii 10, ii 12]
      val () = check ("domainFlattenedIntervals d1",
        OrToolsUtil.domainFlattenedIntervals d1 = SOME [ii 1, ii 3, ii 5, ii 5, ii 8, ii 8])
      val dU = OrToolsUtil.domainUnion (d1, d2)
      val () = check ("domainUnion",
        OrToolsUtil.domainFlattenedIntervals dU = SOME [ii 1, ii 6, ii 8, ii 8, ii 10, ii 12])
      val dI = OrToolsUtil.domainIntersection (d1, d2)
      val () = check ("domainIntersection",
        OrToolsUtil.domainFlattenedIntervals dI = SOME [ii 2, ii 3, ii 5, ii 5])
      val dComp = OrToolsUtil.domainComplement d1
      val () = check ("domainComplement unbounded -> NONE",
        OrToolsUtil.domainFlattenedIntervals dComp = NONE
        andalso FdDomain.equal (OrToolsUtil.domainComplement dComp, d1))
      val dInv = OrToolsUtil.domainInverseMul (OrToolsUtil.domainFromFlatIntervals [ii 1, ii 7], ii 2)
      val () = check ("domainInverseMul [1,7] / 2 = [1,3]",
        OrToolsUtil.domainFlattenedIntervals dInv = SOME [ii 1, ii 3])
      val dInvNeg = OrToolsUtil.domainInverseMul (OrToolsUtil.domainFromFlatIntervals [ii 2, ii 6], ii ~2)
      val () = check ("domainInverseMul [2,6] / -2 = [-3,-1]",
        OrToolsUtil.domainFlattenedIntervals dInvNeg = SOME [ii ~3, ii ~1])
      val () = check ("domain odd flat list raises Domain",
        raisesDomain (fn () => OrToolsUtil.domainFromFlatIntervals [ii 1, ii 2, ii 3]))
      val () = check ("domainInverseMul by 0 raises Domain",
        raisesDomain (fn () => OrToolsUtil.domainInverseMul (d1, z0)))

      (* PiecewiseLinearFunction *)
      val f = OrToolsUtil.pwlFromPoints [(ii 0, ii 0), (ii 4, ii 8), (ii 10, ii 2)]
      val g = OrToolsUtil.pwlFromPoints [(ii 2, ii 10), (ii 8, ii 16)]
      val () = check ("pwlValue f(0)=0, f(2)=4, f(7)=5, f(11)=NONE",
        OrToolsUtil.pwlValue (f, ii 0) = SOME (ii 0)
        andalso OrToolsUtil.pwlValue (f, ii 2) = SOME (ii 4)
        andalso OrToolsUtil.pwlValue (f, ii 7) = SOME (ii 5)
        andalso OrToolsUtil.pwlValue (f, ii 11) = NONE)
      val h = OrToolsUtil.pwlAdd (f, g)
      (* On [2,4]: f(x)=2x, g(x)=x+8 => h(x)=3x+8; on [4,8]: f(x)=12-x, g(x)=x+8 => h(x)=20 *)
      val () = check ("pwlAdd domain intersection [2,8]",
        OrToolsUtil.pwlValue (h, ii 1) = NONE
        andalso OrToolsUtil.pwlValue (h, ii 2) = SOME (ii 14)
        andalso OrToolsUtil.pwlValue (h, ii 4) = SOME (ii 20)
        andalso OrToolsUtil.pwlValue (h, ii 6) = SOME (ii 20)
        andalso OrToolsUtil.pwlValue (h, ii 8) = SOME (ii 20)
        andalso OrToolsUtil.pwlValue (h, ii 9) = NONE)
      val () = check ("pwlFromPoints rejects non-integral slope",
        raisesOptError (fn () => OrToolsUtil.pwlFromPoints [(ii 0, ii 0), (ii 2, ii 1)]))

      (* AffineRelation *)
      val r0 = OrToolsUtil.affineEmpty
      val r1 =
        case OrToolsUtil.affineTryAdd (1, 0, ii 2, ii 3) r0 of
          AffineRelation.Added r => r
        | _ => (check ("affineTryAdd 1=2*0+3 added", false); r0)
      val r2 =
        case OrToolsUtil.affineTryAdd (2, 1, ii 3, ii ~5) r1 of
          AffineRelation.Added r => r
        | _ => (check ("affineTryAdd 2=3*1-5 added", false); r1)
      (* x2 = 3*(2*x0 + 3) - 5 = 6*x0 + 4 *)
      val rel2 = OrToolsUtil.affineGet (2, r2)
      val rel0 = OrToolsUtil.affineGet (0, r2)
      val () = check ("affineGet transitive chain",
        #representative rel2 = #representative rel0
        andalso #coeff rel2 = IntInf.* (ii 6, #coeff rel0)
        andalso #offset rel2 = IntInf.+ (IntInf.* (ii 6, #offset rel0), ii 4))
      val () = check ("affineTryAdd implied detected",
        case OrToolsUtil.affineTryAdd (2, 0, ii 6, ii 4) r2 of
          AffineRelation.AlreadyImplied => true
        | _ => false)
      val () = check ("affineTryAdd conflict detected",
        case OrToolsUtil.affineTryAdd (2, 0, ii 6, ii 5) r2 of
          AffineRelation.Conflicting => true
        | _ => false)
      val () = check ("affineEmpty unchanged (immutable)",
        #representative (OrToolsUtil.affineGet (2, r0)) = 2
        andalso #coeff (OrToolsUtil.affineGet (2, r0)) = z1
        andalso #offset (OrToolsUtil.affineGet (2, r0)) = z0)
    in () end

  (* ---- 3. OrToolsCp ---- *)

  fun makeVars (n : int, lo : IntInf.int, hi : IntInf.int, m : OrToolsCp.model)
      : OrToolsCp.int_var list * OrToolsCp.model =
    let
      fun loop (0, acc, cur) = (List.rev acc, cur)
        | loop (k, acc, cur) =
            let val (v, cur') = OrToolsCp.intVar (lo, hi) cur
            in loop (k - 1, v :: acc, cur') end
    in
      loop (n, [], m)
    end

  fun buildNQueens (n : int) : OrToolsCp.int_var list * OrToolsCp.model =
    let
      val (qs, m0) = makeVars (n, z0, ii (n - 1), OrToolsCp.empty ())
      val m1 = OrToolsCp.addAllDifferent qs m0
      fun addDiags (i, m) =
        if i >= n then m
        else
          let
            val qi = List.nth (qs, i)
            fun inner (j, cur) =
              if j >= n then cur
              else
                let
                  val qj = List.nth (qs, j)
                  val d = ii (j - i)
                  val cur1 = OrToolsCp.addLinear ([(z1, qi), (ii ~1, qj)], OrToolsCp.Neq, d) cur
                  val cur2 = OrToolsCp.addLinear ([(z1, qi), (ii ~1, qj)], OrToolsCp.Neq, IntInf.~ d) cur1
                in
                  inner (j + 1, cur2)
                end
          in
            addDiags (i + 1, inner (i + 1, m))
          end
    in
      (qs, addDiags (0, m1))
    end

  fun testCpNQueensAndSudoku () : unit =
    let
      (* 4-Queens: exactly 2 solutions *)
      val (q4, m4) = buildNQueens 4
      val res4All = OrToolsCp.solveAll m4
      val () = check ("4-Queens solveAll Optimal", #status res4All = OrToolsCp.Optimal)
      val () = eqInt ("4-Queens count=2", 2, List.length (#solutions res4All))
      val () = check ("4-Queens solutions valid",
        List.all (fn sol =>
          let val xs = List.map (fn v => OrToolsCp.value (sol, v)) q4
          in allDistinctInf xs end) (#solutions res4All))

      (* maxSolutions = SOME 1 caps at 1 and returns Feasible *)
      val capOpts : OrToolsCp.options = {
        varSel = OrToolsCp.FirstFailConstrained,
        valOrd = OrToolsCp.Up,
        budget = FdSolver.defaultBudget,
        maxSolutions = SOME 1
      }
      val res4Cap = OrToolsCp.solveAllWithOptions capOpts m4
      val () = check ("4-Queens maxSolutions=1 Feasible",
        #status res4Cap = OrToolsCp.Feasible andalso List.length (#solutions res4Cap) = 1)

      (* 8-Queens: 92 solutions and single solve *)
      val (q8, m8) = buildNQueens 8
      val res8One = OrToolsCp.solve m8
      val () = check ("8-Queens solve Optimal",
        #status res8One = OrToolsCp.Optimal andalso Option.isSome (#solution res8One))
      val () =
        case #solution res8One of
          NONE => ()
        | SOME sol =>
            let
              val xs = List.map (fn v => OrToolsCp.value (sol, v)) q8
              val diagP = List.tabulate (8, fn i => IntInf.+ (List.nth (xs, i), ii i))
              val diagM = List.tabulate (8, fn i => IntInf.- (List.nth (xs, i), ii i))
            in
              check ("8-Queens solution valid",
                allDistinctInf xs andalso allDistinctInf diagP andalso allDistinctInf diagM)
            end
      val res8All = OrToolsCp.solveAll m8
      val () = check ("8-Queens solveAll=92",
        #status res8All = OrToolsCp.Optimal andalso List.length (#solutions res8All) = 92)

      (* 4x4 Sudoku with unique solution *)
      val clues = [
        (0, 0, 1), (0, 3, 4),
        (1, 1, 4), (1, 2, 1),
        (2, 1, 2), (2, 2, 3),
        (3, 0, 3), (3, 3, 2)
      ]
      val (cells, ms0) = makeVars (16, z1, ii 4, OrToolsCp.empty ())
      fun cell (r, c) = List.nth (cells, r * 4 + c)
      val ms1 =
        List.foldl (fn ((r, c, v), m) =>
          OrToolsCp.addLinear ([(z1, cell (r, c))], OrToolsCp.Eq, ii v) m) ms0 clues
      val ms2 =
        List.foldl (fn (r, m) =>
          OrToolsCp.addAllDifferent (List.tabulate (4, fn c => cell (r, c))) m)
          ms1 [0, 1, 2, 3]
      val ms3 =
        List.foldl (fn (c, m) =>
          OrToolsCp.addAllDifferent (List.tabulate (4, fn r => cell (r, c))) m)
          ms2 [0, 1, 2, 3]
      val boxes = [(0, 0), (0, 2), (2, 0), (2, 2)]
      val ms4 =
        List.foldl (fn ((br, bc), m) =>
          OrToolsCp.addAllDifferent [cell (br, bc), cell (br, bc + 1),
                                     cell (br + 1, bc), cell (br + 1, bc + 1)] m)
          ms3 boxes
      val resSud = OrToolsCp.solveAll ms4
      val () = check ("4x4 Sudoku unique solution",
        #status resSud = OrToolsCp.Optimal andalso List.length (#solutions resSud) = 1)

      (* AllDifferentExcept0: 3 vars in 0..2, first two in 1..2 => third must be 0 *)
      val mE0 = OrToolsCp.empty ()
      val (e0, mE1) = OrToolsCp.intVar (z1, z2) mE0
      val (e1, mE2) = OrToolsCp.intVar (z1, z2) mE1
      val (e2, mE3) = OrToolsCp.intVar (z0, z2) mE2
      val mE4 = OrToolsCp.addAllDifferentExcept0 [e0, e1, e2] mE3
      val resE = OrToolsCp.solveAll mE4
      val () = check ("allDifferentExcept0 forces e2=0 (2 solutions)",
        #status resE = OrToolsCp.Optimal
        andalso List.length (#solutions resE) = 2
        andalso List.all (fn s => OrToolsCp.value (s, e2) = z0) (#solutions resE))
    in () end

  fun testCpKnapsackElementTableInverse () : unit =
    let
      (* 0-1 Knapsack via Linear + Maximize *)
      (* weights [2, 3, 4, 5], values [3, 4, 5, 8], cap = 7 => pick items 0 and 3 (w=7, v=11) *)
      val m0 = OrToolsCp.empty ()
      val (x0, m1) = OrToolsCp.boolVar m0
      val (x1, m2) = OrToolsCp.boolVar m1
      val (x2, m3) = OrToolsCp.boolVar m2
      val (x3, m4) = OrToolsCp.boolVar m3
      val (obj, m5) = OrToolsCp.intVar (z0, ii 30) m4
      val mKnap =
        m5
        |> OrToolsCp.addLinear ([(ii 2, x0), (ii 3, x1), (ii 4, x2), (ii 5, x3)], OrToolsCp.Le, ii 7)
        |> OrToolsCp.addLinear ([(ii 3, x0), (ii 4, x1), (ii 5, x2), (ii 8, x3), (ii ~1, obj)], OrToolsCp.Eq, z0)
        |> OrToolsCp.maximize obj
      val resK = OrToolsCp.solve mKnap
      val () = check ("knapsack Optimal=11",
        #status resK = OrToolsCp.Optimal andalso #objectiveValue resK = SOME (ii 11))
      val () =
        case #solution resK of
          NONE => check ("knapsack has solution", false)
        | SOME s =>
            check ("knapsack picks items 0 and 3",
              OrToolsCp.value (s, x0) = z1 andalso OrToolsCp.value (s, x1) = z0
              andalso OrToolsCp.value (s, x2) = z0 andalso OrToolsCp.value (s, x3) = z1)

      (* 0-based Element: arr = [10, 20, 30, 40], arr[idx] = valVar, valVar = 30 => idx = 2 *)
      val me0 = OrToolsCp.empty ()
      val (c0, me1) = OrToolsCp.intConst (ii 10) me0
      val (c1, me2) = OrToolsCp.intConst (ii 20) me1
      val (c2, me3) = OrToolsCp.intConst (ii 30) me2
      val (c3, me4) = OrToolsCp.intConst (ii 40) me3
      val (idx, me5) = OrToolsCp.intVar (z0, ii 3) me4
      val (valV, me6) = OrToolsCp.intVar (ii 25, ii 35) me5
      val me7 = OrToolsCp.addElement (idx, Vector.fromList [c0, c1, c2, c3], valV) me6
      val resEl = OrToolsCp.solveAll me7
      val () = check ("element 0-based resolves idx=2, val=30",
        #status resEl = OrToolsCp.Optimal
        andalso List.length (#solutions resEl) = 1
        andalso OrToolsCp.value (hd (#solutions resEl), idx) = z2
        andalso OrToolsCp.value (hd (#solutions resEl), valV) = ii 30)

      (* AllowedAssignments + ForbiddenAssignments *)
      val (tvs, mt0) = makeVars (2, z1, ii 3, OrToolsCp.empty ())
      val mt1 =
        mt0
        |> OrToolsCp.addAllowedAssignments (tvs, [[ii 1, ii 2], [ii 2, ii 3], [ii 3, ii 1]])
        |> OrToolsCp.addForbiddenAssignments (tvs, [[ii 2, ii 3]])
      val resTab = OrToolsCp.solveAll mt1
      val () = check ("table allowed+forbidden leaves 2 solutions",
        #status resTab = OrToolsCp.Optimal andalso List.length (#solutions resTab) = 2)

      (* 0-based Inverse: 3! = 6 bijections *)
      val (fs, mi0) = makeVars (3, z0, z2, OrToolsCp.empty ())
      val (invs, mi1) = makeVars (3, z0, z2, mi0)
      val fVec = Vector.fromList fs
      val invVec = Vector.fromList invs
      val mi2 = OrToolsCp.addInverse (fVec, invVec) mi1
      val resInv = OrToolsCp.solveAll mi2
      val () = check ("inverse 3-element has 6 bijections",
        #status resInv = OrToolsCp.Optimal
        andalso List.length (#solutions resInv) = 6
        andalso List.all (fn sol =>
          List.all (fn i =>
            let val j = IntInf.toInt (OrToolsCp.value (sol, Vector.sub (fVec, i)))
            in OrToolsCp.value (sol, Vector.sub (invVec, j)) = ii i end) [0, 1, 2])
          (#solutions resInv))
    in () end

  fun testCpPackDiffnCumulativeCircuit () : unit =
    let
      (* Pack: items with weights [4, 3, 2, 2, 1] (sum=12) into 2 bins of capacity 6 *)
      val (bins, mp0) = makeVars (5, z0, z1, OrToolsCp.empty ())
      val (loads, mp1) = makeVars (2, z0, ii 6, mp0)
      val weights = Vector.fromList [ii 4, ii 3, ii 2, ii 2, ii 1]
      val mp2 = OrToolsCp.addPack {
        bins = Vector.fromList bins,
        weights = weights,
        loads = Vector.fromList loads
      } mp1
      val resPack = OrToolsCp.solve mp2
      val () = check ("pack Optimal", #status resPack = OrToolsCp.Optimal)
      val () =
        case #solution resPack of
          NONE => check ("pack has solution", false)
        | SOME sol =>
            let
              fun sumFor b =
                let
                  fun loop (i, acc) =
                    if i >= 5 then acc
                    else if OrToolsCp.value (sol, List.nth (bins, i)) = ii b then
                      loop (i + 1, IntInf.+ (acc, Vector.sub (weights, i)))
                    else loop (i + 1, acc)
                in loop (0, z0) end
            in
              check ("pack bin loads match sum=6 each",
                sumFor 0 = ii 6 andalso sumFor 1 = ii 6
                andalso OrToolsCp.value (sol, List.nth (loads, 0)) = ii 6
                andalso OrToolsCp.value (sol, List.nth (loads, 1)) = ii 6)
            end

      (* Diffn: pack four 2x2 squares inside a 4x4 box -> exact tiling *)
      val md0 = OrToolsCp.empty ()
      val (d2, md1) = OrToolsCp.intConst z2 md0
      val (xs, md2) = makeVars (4, z0, z2, md1)
      val (ys, md3) = makeVars (4, z0, z2, md2)
      val rects = List.tabulate (4, fn i =>
        {x = List.nth (xs, i), dx = d2, y = List.nth (ys, i), dy = d2})
      val md4 = OrToolsCp.addDiffn rects md3
      val resDiffn = OrToolsCp.solve md4
      val () = check ("diffn four 2x2 squares in 4x4 Optimal",
        #status resDiffn = OrToolsCp.Optimal)
      val () =
        case #solution resDiffn of
          NONE => check ("diffn has solution", false)
        | SOME sol =>
            let
              fun disjointPair (i, j) =
                let
                  val xi = OrToolsCp.value (sol, List.nth (xs, i))
                  val yi = OrToolsCp.value (sol, List.nth (ys, i))
                  val xj = OrToolsCp.value (sol, List.nth (xs, j))
                  val yj = OrToolsCp.value (sol, List.nth (ys, j))
                in
                  IntInf.<= (IntInf.+ (xi, z2), xj)
                  orelse IntInf.<= (IntInf.+ (xj, z2), xi)
                  orelse IntInf.<= (IntInf.+ (yi, z2), yj)
                  orelse IntInf.<= (IntInf.+ (yj, z2), yi)
                end
            in
              check ("diffn pairwise non-overlapping",
                disjointPair (0, 1) andalso disjointPair (0, 2) andalso disjointPair (0, 3)
                andalso disjointPair (1, 2) andalso disjointPair (1, 3) andalso disjointPair (2, 3))
            end

      (* Cumulative: 3 tasks of (dur=2,h=1), (dur=2,h=1), (dur=3,h=2) on cap=2 => min makespan = 5 *)
      val mc0 = OrToolsCp.empty ()
      val (s0, mc1) = OrToolsCp.intVar (z0, ii 6) mc0
      val (e0, mc2) = OrToolsCp.intVar (z0, ii 8) mc1
      val (s1, mc3) = OrToolsCp.intVar (z0, ii 6) mc2
      val (e1, mc4) = OrToolsCp.intVar (z0, ii 8) mc3
      val (s2, mc5) = OrToolsCp.intVar (z0, ii 6) mc4
      val (e2, mc6) = OrToolsCp.intVar (z0, ii 8) mc5
      val (du2, mc7) = OrToolsCp.intConst z2 mc6
      val (du3, mc8) = OrToolsCp.intConst (ii 3) mc7
      val (h1, mc9) = OrToolsCp.intConst z1 mc8
      val (h2, mc10) = OrToolsCp.intConst z2 mc9
      val (cap, mc11) = OrToolsCp.intConst z2 mc10
      val (ms, mc12) = OrToolsCp.intVar (z0, ii 8) mc11
      val mCum =
        mc12
        |> OrToolsCp.addCumulative ([
             {start = s0, dur = du2, end_ = e0, height = h1},
             {start = s1, dur = du2, end_ = e1, height = h1},
             {start = s2, dur = du3, end_ = e2, height = h2}
           ], cap)
        |> OrToolsCp.addLinear ([(z1, e0), (ii ~1, ms)], OrToolsCp.Le, z0)
        |> OrToolsCp.addLinear ([(z1, e1), (ii ~1, ms)], OrToolsCp.Le, z0)
        |> OrToolsCp.addLinear ([(z1, e2), (ii ~1, ms)], OrToolsCp.Le, z0)
        |> OrToolsCp.minimize ms
      val resCum = OrToolsCp.solve mCum
      val () = check ("cumulative min makespan=5",
        #status resCum = OrToolsCp.Optimal andalso #objectiveValue resCum = SOME (ii 5))

      (* 0-based Circuit on 4 nodes: (4 - 1)! = 6 Hamiltonian cycles *)
      val (succs, mci0) = makeVars (4, z0, ii 3, OrToolsCp.empty ())
      val succVec = Vector.fromList succs
      val mci1 = OrToolsCp.addCircuit succVec mci0
      val resCirc = OrToolsCp.solveAll mci1
      val () = check ("circuit 4-node count=6",
        #status resCirc = OrToolsCp.Optimal andalso List.length (#solutions resCirc) = 6)
      val () = check ("circuit every solution is single 0-based 4-cycle",
        List.all (fn sol =>
          let
            fun step u = IntInf.toInt (OrToolsCp.value (sol, Vector.sub (succVec, u)))
            val u1 = step 0
            val u2 = step u1
            val u3 = step u2
            val u4 = step u3
          in
            u1 <> 0 andalso u2 <> 0 andalso u3 <> 0 andalso u4 = 0
            andalso u1 <> u2 andalso u1 <> u3 andalso u2 <> u3
          end) (#solutions resCirc))
    in () end

  fun testCpReservoirCountDeviationAutomaton () : unit =
    let
      (* Reservoir: bounds [0, 5], drain -3 at t=2, refill +4 at tRefill in 1..4 => tRefill <= 2 *)
      val mr0 = OrToolsCp.empty ()
      val (tDrain, mr1) = OrToolsCp.intConst z2 mr0
      val (tRefill, mr2) = OrToolsCp.intVar (z1, ii 4) mr1
      val (tOpt, mr3) = OrToolsCp.intConst (ii 3) mr2
      val (actOpt, mr4) = OrToolsCp.boolVar mr3
      val mr5 =
        OrToolsCp.addReservoir {
          minLevel = z0,
          maxLevel = ii 5,
          events = [
            {time = tDrain, change = ii ~3, active = NONE},
            {time = tRefill, change = ii 4, active = NONE},
            {time = tOpt, change = ii 5, active = SOME actOpt}
          ]
        } mr4
      val resRes = OrToolsCp.solveAll mr5
      (* Refill must occur at t=1 or t=2 (level 4-3=1 at t=2), and optional +5 at t=3 would reach 6>5 so actOpt=0 *)
      val () = check ("reservoir forces tRefill in {1,2} and actOpt=0",
        #status resRes = OrToolsCp.Optimal
        andalso List.length (#solutions resRes) = 2
        andalso List.all (fn s =>
          let val tr = OrToolsCp.value (s, tRefill)
          in (tr = z1 orelse tr = z2) andalso OrToolsCp.value (s, actOpt) = z0 end)
          (#solutions resRes))

      (* Count: 4 vars in 1..3, exactly 3 equal to 2 => 4 * 2 = 8 solutions *)
      val (cvs, mcnt0) = makeVars (4, z1, ii 3, OrToolsCp.empty ())
      val (cntV, mcnt1) = OrToolsCp.intConst (ii 3) mcnt0
      val mcnt2 = OrToolsCp.addCount (cvs, z2, cntV) mcnt1
      val resCnt = OrToolsCp.solveAll mcnt2
      val () = check ("count 3 twos in 4 vars = 8 solutions",
        #status resCnt = OrToolsCp.Optimal andalso List.length (#solutions resCnt) = 8)

      (* Deviation: 3 vars in 0..4, sum = 4, dev <= 4 => permutations of (1,1,2): 3 solutions *)
      val (dvs, mdev0) = makeVars (3, z0, ii 4, OrToolsCp.empty ())
      val (sumV, mdev1) = OrToolsCp.intConst (ii 4) mdev0
      val (devV, mdev2) = OrToolsCp.intVar (z0, ii 4) mdev1
      val mdev3 = OrToolsCp.addDeviation (dvs, sumV, devV) mdev2
      val resDev = OrToolsCp.solveAll mdev3
      val () = check ("deviation (n=3, sum=4, dev<=4) has 3 solutions",
        #status resDev = OrToolsCp.Optimal
        andalso List.length (#solutions resDev) = 3
        andalso List.all (fn s =>
          let
            val xs = List.map (fn v => OrToolsCp.value (s, v)) dvs
            val sm = List.foldl IntInf.+ z0 xs
            val dv = List.foldl (fn (x, a) =>
              IntInf.+ (a, IntInf.abs (IntInf.- (IntInf.* (ii 3, x), ii 4)))) z0 xs
          in sm = ii 4 andalso IntInf.<= (dv, OrToolsCp.value (s, devV)) end)
          (#solutions resDev))

      (* Automaton: binary strings of length 4 with no consecutive 1s => F_6 = 8 solutions *)
      val (avs, maut0) = makeVars (4, z0, z1, OrToolsCp.empty ())
      val trans = [(0, z0, 0), (0, z1, 1), (1, z0, 0)]
      val maut1 = OrToolsCp.addAutomaton (avs, 0, [0, 1], trans) maut0
      val resAut = OrToolsCp.solveAll maut1
      val () = check ("automaton no-consecutive-1s len=4 -> 8 solutions",
        #status resAut = OrToolsCp.Optimal andalso List.length (#solutions resAut) = 8)

      (* Validation & edge statuses: ModelInvalid, Infeasible, Unknown *)
      val (foreignV, _) = OrToolsCp.intVar (z0, z1) (OrToolsCp.empty ())
      val mBadVar = OrToolsCp.addAllDifferent [foreignV] (OrToolsCp.empty ())
      val () = check ("cp foreign var -> ModelInvalid",
        #status (OrToolsCp.solve mBadVar) = OrToolsCp.ModelInvalid)

      val (pb, mBadPack0) = OrToolsCp.intVar (z0, z1) (OrToolsCp.empty ())
      val (pl, mBadPack1) = OrToolsCp.intVar (z0, ii 5) mBadPack0
      val mBadPack = OrToolsCp.addPack {
        bins = Vector.fromList [pb],
        weights = Vector.fromList [z1, z2],
        loads = Vector.fromList [pl]
      } mBadPack1
      val () = check ("cp mismatched pack weights -> ModelInvalid",
        #status (OrToolsCp.solve mBadPack) = OrToolsCp.ModelInvalid)

      val (_, mEmptyDom) = OrToolsCp.intVar (ii 5, ii 3) (OrToolsCp.empty ())
      val () = check ("cp empty interval domain -> Infeasible",
        #status (OrToolsCp.solve mEmptyDom) = OrToolsCp.Infeasible)

      val zeroSolOpts : OrToolsCp.options = {
        varSel = OrToolsCp.FirstFail,
        valOrd = OrToolsCp.Up,
        budget = FdSolver.defaultBudget,
        maxSolutions = SOME 0
      }
      val () = check ("cp maxSolutions=0 -> Unknown",
        #status (OrToolsCp.solveAllWithOptions zeroSolOpts maut1) = OrToolsCp.Unknown)
    in () end

  val tests =
    Test.describe "compat/ortools/base"
      [Test.it "ortools-graph-max-flow" testOrToolsGraphMaxFlow,
       Test.it "ortools-graph-min-cost-flow" testOrToolsGraphMinCostFlow,
       Test.it "ortools-graph-assignment" testOrToolsGraphAssignment,
       Test.it "ortools-util-domain-pwl-affine" testOrToolsUtil,
       Test.it "ortools-cp-nqueens-sudoku" testCpNQueensAndSudoku,
       Test.it "ortools-cp-knapsack-element-table-inverse" testCpKnapsackElementTableInverse,
       Test.it "ortools-cp-pack-diffn-cumulative-circuit" testCpPackDiffnCumulativeCircuit,
       Test.it "ortools-cp-reservoir-count-deviation-automaton" testCpReservoirCountDeviationAutomaton]
end

structure OrToolsBaseCompatTestMain =
  Main (struct val name = "compat/ortools/base" val tests = OrToolsBaseCompatTest.tests end)
val () = OrToolsBaseCompatTestMain.main ()
