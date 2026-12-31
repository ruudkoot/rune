(* libraries: test/unit math/opt tensor sparse *)
(* Comprehensive unit tests for Pillar 4 Milestones P4.M1 and P4.M2:
   - Indicator constraints (activateOnZero=false/true, impossible implied con,
     unbounded-variable direct indicator branching)
   - SOS1 constraints (facility choice, weighted/default/unsorted weights)
   - SOS2 constraints (exact non-convex piecewise-linear optimization)
   - Lexicographic multi-objective optimization (priorities, absTol, relTol, MILP tie-breaking)
   - Incremental model edits (`applyEdits`) with stable IDs, variable/constraint
     deletion (including deleted indicator var semantics), and `warmHint` basis reuse
   - Functional solver callbacks (`solveWithCallback`): exact 5-node TSP subtour
     elimination via `AddLazyConstraints`, `AddUserCuts`, `AddHint`, `Terminate`
   - Pluggable acyclic backend hook (`solveWithBackend`)
   - Irreducible Infeasible Subsystems (`OptIis.compute` & `OptIis.verifyIis`)
     on feasible and infeasible LP, integer-infeasible MILP, indicator-infeasible
     MILP, `BothBounds`, bounded non-minimal IIS, and error checks. *)
structure MathOptModelIisTest =
struct
  infix 1 |>
  fun x |> f = f x

  val check = Expect.that
  val inf = Real.posInf
  val ninf = Real.negInf

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : OptError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle OptError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ OptError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected OptError." ^ OptError.codeToString expected)
    end

  fun vec (xs : real list) : RealVector.vector = RealVector.fromList xs

  (* ---- 1. Indicator Constraints ---- *)

  fun testIndicatorConstraints () =
    let
      (* 1a. Bounded fixed-charge + minimum lot size:
         Maximize 10*x - 25*z
         s.t. 0 <= x <= 10, z in {0, 1}
              z = 1 => x >= 6   (activateOnZero = false)
              z = 0 => x <= 0   (activateOnZero = true)
         If z = 0: x = 0, obj = 0.
         If z = 1: x in [6, 10], best x = 10, obj = 100 - 25 = 75. *)
      val m1 =
        OptModel.empty ()
        |> (fn m => OptModel.withName ("ind-bounded", m))
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.setLinObj {coeffs = vec [10.0, ~25.0], offset = 0.0}
        |> OptModel.addIndicatorCon {
             name = "min_lot", indicatorVar = 1, activateOnZero = false,
             coeffs = [(0, 1.0)], lower = 6.0, upper = inf
           }
        |> OptModel.addIndicatorCon {
             name = "off_zero", indicatorVar = 1, activateOnZero = true,
             coeffs = [(0, 1.0)], lower = ninf, upper = 0.0
           }
      val () = check ("ind1 classify MILP", OptModel.classify m1 = OptModel.ClassMilp)
      val () = check ("ind1 accessor count", Vector.length (OptModel.indicatorCons m1) = 2)
      val s1 = OptModel.solve m1
      val () = check ("ind1 optimal", #status s1 = OptLp.Optimal)
      val () = check ("ind1 obj=75", approx (1.0e~5, #objVal s1, 75.0))
      val () = check ("ind1 x=10", approx (1.0e~5, RealVector.sub (#x s1, 0), 10.0))
      val () = check ("ind1 z=1", approx (1.0e~5, RealVector.sub (#x s1, 1), 1.0))

      (* 1b. Same model with high fixed cost (-120*z) -> optimal turns z = 0, x = 0, obj = 0 *)
      val m2 = OptModel.setLinObj {coeffs = vec [10.0, ~120.0], offset = 0.0} m1
      val s2 = OptModel.solve m2
      val () = check ("ind2 optimal", #status s2 = OptLp.Optimal)
      val () = check ("ind2 obj=0", approx (1.0e~5, #objVal s2, 0.0))
      val () = check ("ind2 x=0", approx (1.0e~5, RealVector.sub (#x s2, 0), 0.0))
      val () = check ("ind2 z=0", approx (1.0e~5, RealVector.sub (#x s2, 1), 0.0))

      (* 1c. Unbounded variable indicator branching (no finite big-M possible!):
         Minimize x + 5*z
         s.t. x in (-inf, +inf), z in {0, 1}
              z = 1 => x >= 2   (activateOnZero = false)
              z = 0 => x >= 10  (activateOnZero = true)
         LP relaxation is UNBOUNDED; indicator branching evaluates:
           z = 1 => x >= 2  -> x = 2, obj = 7
           z = 0 => x >= 10 -> x = 10, obj = 10
         Exact optimum: x = 2, z = 1, obj = 7! *)
      val mUnb =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Minimize, m))
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = ninf, upper = inf, kind = OptModel.Continuous}
        |> OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.setLinObj {coeffs = vec [1.0, 5.0], offset = 0.0}
        |> OptModel.addIndicatorCon {
             name = "branch_z1", indicatorVar = 1, activateOnZero = false,
             coeffs = [(0, 1.0)], lower = 2.0, upper = inf
           }
        |> OptModel.addIndicatorCon {
             name = "branch_z0", indicatorVar = 1, activateOnZero = true,
             coeffs = [(0, 1.0)], lower = 10.0, upper = inf
           }
      val sUnb = OptModel.solve mUnb
      val () = check ("indUnb optimal", #status sUnb = OptLp.Optimal)
      val () = check ("indUnb obj=7", approx (1.0e~5, #objVal sUnb, 7.0))
      val () = check ("indUnb x=2", approx (1.0e~5, RealVector.sub (#x sUnb, 0), 2.0))
      val () = check ("indUnb z=1", approx (1.0e~5, RealVector.sub (#x sUnb, 1), 1.0))

      (* 1d. Unbounded indicator where z = 0 wins (Minimize x + 20*z -> z = 0, x = 10, obj = 10) *)
      val mUnb2 = OptModel.setLinObj {coeffs = vec [1.0, 20.0], offset = 0.0} mUnb
      val sUnb2 = OptModel.solve mUnb2
      val () = check ("indUnb2 optimal", #status sUnb2 = OptLp.Optimal)
      val () = check ("indUnb2 obj=10", approx (1.0e~5, #objVal sUnb2, 10.0))
      val () = check ("indUnb2 x=10", approx (1.0e~5, RealVector.sub (#x sUnb2, 0), 10.0))
      val () = check ("indUnb2 z=0", approx (1.0e~5, RealVector.sub (#x sUnb2, 1), 0.0))

      (* 1e. Indicator with impossible implied constraint (lower > upper) forces indicator inactive *)
      val mImp =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous}
        |> OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.setLinObj {coeffs = vec [1.0, 100.0], offset = 0.0}
        |> OptModel.addIndicatorCon {
             name = "impossible", indicatorVar = 1, activateOnZero = false,
             coeffs = [(0, 1.0)], lower = 3.0, upper = 2.0
           }
      val sImp = OptModel.solve mImp
      val () = check ("indImp optimal", #status sImp = OptLp.Optimal)
      val () = check ("indImp z forced 0", approx (1.0e~5, RealVector.sub (#x sImp, 1), 0.0))
      val () = check ("indImp obj=5", approx (1.0e~5, #objVal sImp, 5.0))
    in
      ()
    end

  (* ---- 2. SOS1 and SOS2 Constraints ---- *)

  fun testSos1AndSos2 () =
    let
      (* 2a. SOS1: Choose at most one of 4 continuous production modes x0..x3
         Maximize 3*x0 + 5*x1 + 4*x2 + 6*x3
         s.t. 0 <= x0 <= 4 (max 12), 0 <= x1 <= 3 (max 15),
              0 <= x2 <= 5 (max 20), 0 <= x3 <= 2 (max 12),
              x0 + x1 + x2 + x3 <= 6,
              SOS1(x0, x1, x2, x3) with weights [10, 20, 30, 40].
         Without SOS1: x3=2 (12), x1=3 (15), x2=1 (4) -> obj=31.
         With SOS1: single best variable is x2 = 5 -> obj = 20! *)
      val mSos1 =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 4, names = SOME ["x0", "x1", "x2", "x3"],
                             lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.setAllBounds {lower = vec [0.0, 0.0, 0.0, 0.0], upper = vec [4.0, 3.0, 5.0, 2.0]}
        |> OptModel.setLinObj {coeffs = vec [3.0, 5.0, 4.0, 6.0], offset = 0.0}
        |> OptModel.addLinCon {name = "cap", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0), (3, 1.0)],
                               lower = ninf, upper = 6.0}
        |> OptModel.addSos1Con {
             name = "mode_choice",
             vars = Vector.fromList [0, 1, 2, 3],
             weights = Vector.fromList [10.0, 20.0, 30.0, 40.0]
           }
      val () = check ("sos1 classify MILP", OptModel.classify mSos1 = OptModel.ClassMilp)
      val () = check ("sos1 accessor count", Vector.length (OptModel.sos1Cons mSos1) = 1)
      val sSos1 = OptModel.solve mSos1
      val () = check ("sos1 optimal", #status sSos1 = OptLp.Optimal)
      val () = check ("sos1 obj=20", approx (1.0e~5, #objVal sSos1, 20.0))
      val () = check ("sos1 x2=5", approx (1.0e~5, RealVector.sub (#x sSos1, 2), 5.0))
      val () = check ("sos1 others 0",
        approx (1.0e~5, RealVector.sub (#x sSos1, 0), 0.0) andalso
        approx (1.0e~5, RealVector.sub (#x sSos1, 1), 0.0) andalso
        approx (1.0e~5, RealVector.sub (#x sSos1, 3), 0.0))

      (* 2b. SOS2: Exact non-convex piecewise-linear function evaluation & optimization!
         Knots: (0, 10), (1, 4), (2, 8), (3, 1), (4, 6)  (peak at x=2 => strongly non-convex)
         Variables: lambda0..lambda4 in [0, 1] (indices 0..4), x in [0, 4] (index 5).
         Constraints: sum lambda_i = 1, x - sum i*lambda_i = 0, SOS2(lambda0..lambda4).
         Case A: fix x = 1.5 -> convex hull would give 0.75*4 + 0.25*1 = 3.25 (non-adjacent!),
                 true SOS2 gives 0.5*4 + 0.5*8 = 6.0 (lambda1 = 0.5, lambda2 = 0.5)! *)
      val mPwlBase =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Minimize, m))
        |> OptModel.addVars {count = 5, names = SOME ["l0", "l1", "l2", "l3", "l4"],
                             lower = 0.0, upper = 1.0, kind = OptModel.Continuous}
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 4.0, kind = OptModel.Continuous}
        |> OptModel.setLinObj {coeffs = vec [10.0, 4.0, 8.0, 1.0, 6.0, 0.0], offset = 0.0}
        |> OptModel.addLinCon {name = "convexity",
                               coeffs = [(0, 1.0), (1, 1.0), (2, 1.0), (3, 1.0), (4, 1.0)],
                               lower = 1.0, upper = 1.0}
        |> OptModel.addLinCon {name = "x_def",
                               coeffs = [(0, 0.0), (1, 1.0), (2, 2.0), (3, 3.0), (4, 4.0), (5, ~1.0)],
                               lower = 0.0, upper = 0.0}
        |> OptModel.addSos2Con {
             name = "pwl_sos2",
             (* Test unsorted weights to verify weight-based sorting! *)
             vars = Vector.fromList [4, 2, 0, 3, 1],
             weights = Vector.fromList [4.0, 2.0, 0.0, 3.0, 1.0]
           }
      val () = check ("sos2 accessor count", Vector.length (OptModel.sos2Cons mPwlBase) = 1)

      val mPwlAt15 = OptModel.setBounds {idx = 5, lower = 1.5, upper = 1.5} mPwlBase
      val sPwl15 = OptModel.solve mPwlAt15
      val () = check ("sos2 x=1.5 optimal", #status sPwl15 = OptLp.Optimal)
      val () = check ("sos2 x=1.5 exact f=6.0 (not convex hull 3.25)", approx (1.0e~5, #objVal sPwl15, 6.0))
      val () = check ("sos2 x=1.5 l1=0.5, l2=0.5",
        approx (1.0e~5, RealVector.sub (#x sPwl15, 1), 0.5) andalso
        approx (1.0e~5, RealVector.sub (#x sPwl15, 2), 0.5) andalso
        approx (1.0e~5, RealVector.sub (#x sPwl15, 3), 0.0))

      (* Case B: minimize f(x) over x in [0.5, 2.5].
         Convex hull gives 2.5 at x=2 (l1=0.5, l3=0.5).
         True non-convex minimum on [0.5, 2.5] is x = 1.0 with f(1.0) = 4.0! *)
      val mPwlRange = OptModel.setBounds {idx = 5, lower = 0.5, upper = 2.5} mPwlBase
      val sPwlRange = OptModel.solve mPwlRange
      val () = check ("sos2 [0.5,2.5] optimal", #status sPwlRange = OptLp.Optimal)
      val () = check ("sos2 [0.5,2.5] exact f=4.0", approx (1.0e~5, #objVal sPwlRange, 4.0))
      val () = check ("sos2 [0.5,2.5] x=1.0", approx (1.0e~5, RealVector.sub (#x sPwlRange, 5), 1.0))

      (* Duplicate SOS weights rejected *)
      val () = expectsCode ("sos duplicate weights rejected", OptError.InvalidModel, fn () =>
        OptModel.addSos1Con {
          name = "bad_sos", vars = Vector.fromList [0, 1], weights = Vector.fromList [1.0, 1.0]
        } mSos1)
    in
      ()
    end

  (* ---- 3. Lexicographic Multi-Objective with Priorities & Tolerances ---- *)

  fun testMultiObjective () =
    let
      (* 3-level lexicographic LP (with aux priorities added out of order!):
         Variables: x, y, z in [0, 10], constraint: x + y + z <= 10.
         Primary (priority 0): Maximize x + y + z -> optimal 10.0
         Aux A (priority 2, added first): Maximize 3*y + z (absTol=0, relTol=0)
         Aux B (priority 1, added second): Maximize x (absTol=2.0, relTol=0.0)
         Stage 0: x+y+z = 10
         Stage 1 (priority 1): max x => 10, degraded by absTol=2.0 => x >= 8
         Stage 2 (priority 2): max 3*y + z s.t. x+y+z=10, x>=8 => x=8, y=2, z=0! *)
      val mMo =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 3, names = SOME ["x", "y", "z"],
                             lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.setLinObj {coeffs = vec [1.0, 1.0, 1.0], offset = 0.0}
        |> OptModel.addLinCon {name = "budget", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)],
                               lower = ninf, upper = 10.0}
        |> OptModel.addAuxObjective {
             name = "pri2_yz", priority = 2, sense = OptModel.Maximize,
             coeffs = [(1, 3.0), (2, 1.0)], offset = 0.0, absTol = 0.0, relTol = 0.0
           }
        |> OptModel.addAuxObjective {
             name = "pri1_x", priority = 1, sense = OptModel.Maximize,
             coeffs = [(0, 1.0)], offset = 0.0, absTol = 2.0, relTol = 0.0
           }
      val () = check ("auxObjectives accessor count", Vector.length (OptModel.auxObjectives mMo) = 2)
      val sMo = OptModel.solve mMo
      val () = check ("mo absTol optimal", #status sMo = OptLp.Optimal)
      val () = check ("mo absTol primary obj=10", approx (1.0e~5, #objVal sMo, 10.0))
      val () = check ("mo absTol x=8", approx (1.0e~5, RealVector.sub (#x sMo, 0), 8.0))
      val () = check ("mo absTol y=2", approx (1.0e~5, RealVector.sub (#x sMo, 1), 2.0))
      val () = check ("mo absTol z=0", approx (1.0e~5, RealVector.sub (#x sMo, 2), 0.0))

      (* Relative tolerance test: relTol = 0.3 on priority 1 (z1*=10 => x >= 7 => x=7, y=3, z=0) *)
      val mRel =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 3, names = SOME ["x", "y", "z"],
                             lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.setLinObj {coeffs = vec [1.0, 1.0, 1.0], offset = 0.0}
        |> OptModel.addLinCon {name = "budget", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)],
                               lower = ninf, upper = 10.0}
        |> OptModel.addAuxObjective {
             name = "pri1_x_rel", priority = 1, sense = OptModel.Maximize,
             coeffs = [(0, 1.0)], offset = 0.0, absTol = 0.0, relTol = 0.3
           }
        |> OptModel.addAuxObjective {
             name = "pri2_y", priority = 2, sense = OptModel.Maximize,
             coeffs = [(1, 1.0)], offset = 0.0, absTol = 0.0, relTol = 0.0
           }
      val sRel = OptModel.solve mRel
      val () = check ("mo relTol optimal", #status sRel = OptLp.Optimal)
      val () = check ("mo relTol x=7", approx (1.0e~5, RealVector.sub (#x sRel, 0), 7.0))
      val () = check ("mo relTol y=3", approx (1.0e~5, RealVector.sub (#x sRel, 1), 3.0))

      (* Strict lexicographic MILP tie-breaking:
         Binary x0, x1, x2: Primary Maximize x0 + x1 + x2 s.t. x0 + x1 + x2 <= 2.
         Aux (priority 1): Minimize 5*x0 + 2*x1 + 3*x2 -> picks x1=1, x2=1, x0=0! *)
      val mMilpMo =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 3, names = SOME ["b0", "b1", "b2"],
                             lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.setLinObj {coeffs = vec [1.0, 1.0, 1.0], offset = 0.0}
        |> OptModel.addLinCon {name = "pick2", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)],
                               lower = ninf, upper = 2.0}
        |> OptModel.addAuxObjective {
             name = "min_cost", priority = 1, sense = OptModel.Minimize,
             coeffs = [(0, 5.0), (1, 2.0), (2, 3.0)], offset = 0.0, absTol = 0.0, relTol = 0.0
           }
      val sMilpMo = OptModel.solve mMilpMo
      val () = check ("mo milp optimal", #status sMilpMo = OptLp.Optimal)
      val () = check ("mo milp primary=2", approx (1.0e~5, #objVal sMilpMo, 2.0))
      val () = check ("mo milp picks b0=0,b1=1,b2=1",
        approx (1.0e~5, RealVector.sub (#x sMilpMo, 0), 0.0) andalso
        approx (1.0e~5, RealVector.sub (#x sMilpMo, 1), 1.0) andalso
        approx (1.0e~5, RealVector.sub (#x sMilpMo, 2), 1.0))
    in
      ()
    end

  (* ---- 4. Incremental Model Edits (`applyEdits`) & `warmHint` Basis Reuse ---- *)

  fun testIncrementalEditsAndWarmHint () =
    let
      (* Base LP: Maximize 3*x0 + 2*x1
         s.t. c0: x0 + x1 <= 4
              c1: 2*x0 + x1 <= 6
              x0, x1 >= 0
         Optimal: x0 = 2, x1 = 2, obj = 10. *)
      val m0 =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 2, names = SOME ["x0", "x1"],
                             lower = 0.0, upper = inf, kind = OptModel.Continuous}
        |> OptModel.setLinObj {coeffs = vec [3.0, 2.0], offset = 0.0}
        |> OptModel.addLinCon {name = "c0", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 4.0}
        |> OptModel.addLinCon {name = "c1", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 6.0}

      (* Solve via OptLp directly to obtain exact optimal warm basis *)
      val a0 = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2, cols = 2, entries = [(0, 0, 1.0), (0, 1, 1.0), (1, 0, 2.0), (1, 1, 1.0)]
      }
      val lp0 = OptLp.solve OptLp.defaultOptions {
        sense = OptLp.Maximize, c = vec [3.0, 2.0], objOffset = 0.0,
        a = a0, rowLower = vec [ninf, ninf], rowUpper = vec [4.0, 6.0],
        colLower = vec [0.0, 0.0], colUpper = vec [inf, inf]
      }
      val basis0 : OptLp.warm_basis = {colStatus = #colStatus lp0, rowStatus = #rowStatus lp0}
      val mWarm = OptModel.setWarmHint {primal = SOME (#x lp0), basis = SOME basis0} m0
      val () = check ("warmHint stored", isSome (OptModel.warmHint mWarm))

      (* Perturb RHS slightly via applyEdits: c0 <= 4.5, c1 <= 6.5 -> x0 = 2, x1 = 2.5, obj = 11 *)
      val m1 = OptModel.applyEdits [
        OptModel.UpdateLinConBounds {conIdx = 0, lower = ninf, upper = 4.5},
        OptModel.UpdateLinConBounds {conIdx = 1, lower = ninf, upper = 6.5}
      ] mWarm
      val s1 = OptModel.solve m1
      val () = check ("warm edited LP optimal", #status s1 = OptLp.Optimal)
      val () = check ("warm edited LP obj=11", approx (1.0e~6, #objVal s1, 11.0))
      val () = check ("warm edited LP fast iterations", #iterations s1 <= 2)

      (* Apply AddVarsEdit, UpdateLinObjCoeff, UpdateLinConCoeff, AddLinConEdit, DeleteLinCon *)
      val m2 = OptModel.applyEdits [
        OptModel.AddVarsEdit {count = 1, names = SOME ["x2"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous},
        OptModel.UpdateLinObjCoeff {idx = 2, coeff = 10.0},
        OptModel.UpdateLinConCoeff {conIdx = 0, varIdx = 2, coeff = 1.0},
        OptModel.DeleteLinCon 1,
        OptModel.AddLinConEdit {name = "c2", coeffs = [(2, 1.0)], lower = ninf, upper = 3.0}
      ] m1
      (* Now c0: x0 + x1 + x2 <= 4.5, c1 deleted, c2: x2 <= 3.
         Max 3*x0 + 2*x1 + 10*x2 -> x2 = 3, x0 = 1.5, x1 = 0 -> obj = 30 + 4.5 = 34.5 *)
      val s2 = OptModel.solve m2
      val () = check ("multi-edit LP optimal", #status s2 = OptLp.Optimal)
      val () = check ("multi-edit LP obj=34.5", approx (1.0e~5, #objVal s2, 34.5))
      val () = check ("multi-edit x0=1.5, x2=3.0",
        approx (1.0e~5, RealVector.sub (#x s2, 0), 1.5) andalso
        approx (1.0e~5, RealVector.sub (#x s2, 2), 3.0))

      (* UpdateVarKind to Integer -> x0 becomes 1.0, x1 becomes 0.5 -> obj = 30 + 3 + 1 = 34.0 *)
      val m3 = OptModel.applyEdits [
        OptModel.UpdateVarKind {idx = 0, kind = OptModel.Integer}
      ] m2
      val () = check ("edit varKind classifies MILP", OptModel.classify m3 = OptModel.ClassMilp)
      val s3 = OptModel.solve m3
      val () = check ("edit varKind MILP optimal", #status s3 = OptLp.Optimal)
      val () = check ("edit varKind MILP obj=34.0", approx (1.0e~5, #objVal s3, 34.0))

      (* DeleteVar preserves stable IDs (x2 stays at index 2!) and fixes deleted x0 to 0 *)
      val m4 = OptModel.applyEdits [OptModel.DeleteVar 0] m3
      (* Remaining: x0 = 0, x1 + x2 <= 4.5, x2 <= 3, max 2*x1 + 10*x2 -> x2=3, x1=1.5, obj=33.0 *)
      val s4 = OptModel.solve m4
      val () = check ("DeleteVar optimal", #status s4 = OptLp.Optimal)
      val () = check ("DeleteVar obj=33.0", approx (1.0e~5, #objVal s4, 33.0))
      val () = check ("DeleteVar x0=0, x1=1.5, x2=3.0",
        approx (1.0e~5, RealVector.sub (#x s4, 0), 0.0) andalso
        approx (1.0e~5, RealVector.sub (#x s4, 1), 1.5) andalso
        approx (1.0e~5, RealVector.sub (#x s4, 2), 3.0))

      (* Deleting indicator variable: activateOnZero=true becomes unconditional linear constraint,
         activateOnZero=false becomes vacuous (matching model.proto!) *)
      val mDelInd =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.setLinObj {coeffs = vec [1.0, 0.0], offset = 0.0}
        |> OptModel.addIndicatorCon {
             name = "on_zero", indicatorVar = 1, activateOnZero = true,
             coeffs = [(0, 1.0)], lower = ninf, upper = 4.0
           }
        |> OptModel.addIndicatorCon {
             name = "on_one", indicatorVar = 1, activateOnZero = false,
             coeffs = [(0, 1.0)], lower = ninf, upper = 1.0
           }
        |> OptModel.applyEdits [OptModel.DeleteVar 1]
      val sDelInd = OptModel.solve mDelInd
      val () = check ("deleted ind var optimal", #status sDelInd = OptLp.Optimal)
      val () = check ("deleted ind var enforces activateOnZero=true (x=4)",
        approx (1.0e~5, #objVal sDelInd, 4.0))

      (* Updating a deleted var or constraint raises InvalidModel *)
      val () = expectsCode ("update deleted var rejected", OptError.InvalidModel, fn () =>
        OptModel.applyEdits [OptModel.UpdateVarBounds {idx = 0, lower = 0.0, upper = 1.0}] m4)
      val () = expectsCode ("update deleted con rejected", OptError.InvalidModel, fn () =>
        OptModel.applyEdits [OptModel.UpdateLinConBounds {conIdx = 1, lower = 0.0, upper = 1.0}] m4)
    in
      ()
    end

  (* ---- 5. Lazy-Constraint Callback: Exact 5-Node TSP Subtour Elimination ---- *)

  fun testTspLazyConstraintCallback () =
    let
      val nCities = 5
      (* Directed cost matrix where assignment prefers two subtours:
         Subtour A: 0 -> 1 -> 0 (cost 1 + 1 = 2)
         Subtour B: 2 -> 3 -> 4 -> 2 (cost 1 + 1 + 1 = 3)
         Assignment relaxation cost = 5 (2 disjoint subtours).
         Cross-cluster arcs cost 4..9 so optimal 5-node tour requires crossing! *)
      val costMat = Vector.fromList [
        Vector.fromList [ 0.0,  1.0,  5.0,  9.0,  8.0],
        Vector.fromList [ 1.0,  0.0,  4.0,  7.0,  9.0],
        Vector.fromList [ 8.0,  7.0,  0.0,  1.0,  6.0],
        Vector.fromList [ 9.0,  8.0,  6.0,  0.0,  1.0],
        Vector.fromList [ 3.0,  9.0,  1.0,  7.0,  0.0]
      ]
      fun arcCost (i, j) = Vector.sub (Vector.sub (costMat, i), j)
      fun varIdx (i, j) = i * nCities + j

      (* Independently compute exact optimal 5-node TSP tour by checking all 4! = 24 tours *)
      fun permutations [] = [[]]
        | permutations xs =
            List.concat (List.map (fn x =>
              let val rest = List.filter (fn y => y <> x) xs
              in List.map (fn p => x :: p) (permutations rest) end) xs)
      val allTours = List.map (fn p => 0 :: p) (permutations [1, 2, 3, 4])
      fun tourCost [] = 0.0
        | tourCost (first :: rest) =
            let
              fun go (u, [], acc) = acc + arcCost (u, first)
                | go (u, v :: vs, acc) = go (v, vs, acc + arcCost (u, v))
            in go (first, rest, 0.0) end
      val exactOptCost = List.foldl (fn (t, best) => Real.min (best, tourCost t)) inf allTours

      (* Build 5-node assignment MILP WITHOUT any subtour elimination constraints *)
      val m0 =
        OptModel.empty ()
        |> (fn m => OptModel.withName ("tsp5-lazy", m))
        |> (fn m => OptModel.setSense (OptModel.Minimize, m))
        |> OptModel.addVars {count = nCities * nCities, names = NONE,
                             lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.setLinObj {
             coeffs = RealVector.tabulate (nCities * nCities, fn k =>
               arcCost (k div nCities, k mod nCities)),
             offset = 0.0
           }
      (* Fix self-loops x_{i,i} = 0 *)
      val m1 =
        let
          fun fixDiag (i, acc) =
            if i >= nCities then acc
            else fixDiag (i + 1, OptModel.setBounds {idx = varIdx (i, i), lower = 0.0, upper = 0.0} acc)
        in fixDiag (0, m0) end
      (* Out-degree = 1 and In-degree = 1 for every city *)
      val mTsp =
        let
          fun addDeg (i, acc) =
            if i >= nCities then acc
            else
              let
                val outTerms = List.mapPartial (fn j => if j = i then NONE else SOME (varIdx (i, j), 1.0))
                                 (List.tabulate (nCities, fn k => k))
                val inTerms = List.mapPartial (fn j => if j = i then NONE else SOME (varIdx (j, i), 1.0))
                                (List.tabulate (nCities, fn k => k))
                val a1 = OptModel.addLinCon {name = "out_" ^ Int.toString i, coeffs = outTerms, lower = 1.0, upper = 1.0} acc
                val a2 = OptModel.addLinCon {name = "in_" ^ Int.toString i, coeffs = inTerms, lower = 1.0, upper = 1.0} a1
              in addDeg (i + 1, a2) end
        in addDeg (0, m1) end

      (* Pure functional cycle finder on integer assignment solution x *)
      fun findCycles (x : RealVector.vector) : int list list =
        let
          val nextCity = Array.array (nCities, ~1)
          val () =
            let
              fun row i =
                if i >= nCities then ()
                else
                  let
                    fun col j =
                      if j >= nCities then ()
                      else (if i <> j andalso RealVector.sub (x, varIdx (i, j)) > 0.5 then
                              Array.update (nextCity, i, j)
                            else ();
                            col (j + 1))
                  in col 0; row (i + 1) end
            in row 0 end
          val visited = Array.array (nCities, false)
          fun trace (start, cur, acc) =
            if Array.sub (visited, cur) then List.rev acc
            else
              (Array.update (visited, cur, true);
               let val nxt = Array.sub (nextCity, cur)
               in if nxt < 0 orelse nxt = start then List.rev (cur :: acc)
                  else trace (start, nxt, cur :: acc) end)
          fun collect (i, acc) =
            if i >= nCities then List.rev acc
            else if Array.sub (visited, i) then collect (i + 1, acc)
            else collect (i + 1, trace (i, i, []) :: acc)
        in collect (0, []) end

      val mipNodeSeen = ref 0
      val mipSolSeen = ref 0
      val lazyCutsEmitted = ref 0
      val msgSeen = ref 0

      fun subtourCallback (ev : OptModel.callback_event) : OptModel.callback_action =
        case ev of
          OptModel.MipNode _ =>
            (mipNodeSeen := !mipNodeSeen + 1; OptModel.Continue)
        | OptModel.SolverMessage _ =>
            (msgSeen := !msgSeen + 1; OptModel.Continue)
        | OptModel.MipSolution {x, ...} =>
            let
              val () = mipSolSeen := !mipSolSeen + 1
              val cycles = findCycles x
              val subtours = List.filter (fn c => List.length c < nCities) cycles
            in
              if List.null subtours then OptModel.Continue
              else
                let
                  val cuts = List.map (fn cyc =>
                    let
                      val k = List.length cyc
                      val terms = List.concat (List.map (fn u =>
                        List.mapPartial (fn v =>
                          if u = v then NONE else SOME (varIdx (u, v), 1.0)) cyc) cyc)
                    in
                      {name = "subtour_elim", coeffs = terms, lower = ninf, upper = Real.fromInt (k - 1)}
                    end) subtours
                  val () = lazyCutsEmitted := !lazyCutsEmitted + List.length cuts
                in
                  OptModel.AddLazyConstraints cuts
                end
            end

      val solTsp = OptModel.solveWithCallback subtourCallback mTsp
      val () = check ("tsp5 optimal", #status solTsp = OptLp.Optimal)
      val () = check ("tsp5 exact optimal tour cost (0->1->2->3->4->0 = 10)",
        approx (1.0e~5, #objVal solTsp, exactOptCost))
      val finalCycles = findCycles (#x solTsp)
      val () = check ("tsp5 single Hamiltonian 5-cycle",
        List.length finalCycles = 1 andalso List.length (hd finalCycles) = nCities)
      val () = check ("tsp5 lazy cuts separated", !lazyCutsEmitted >= 2)
      val () = check ("tsp5 MipNode and MipSolution invoked", !mipNodeSeen >= 1 andalso !mipSolSeen >= 2)

      (* Also verify AddUserCuts, AddHint, and Terminate callback actions *)
      val mKnap =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 4, names = NONE, lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.setLinObj {coeffs = vec [6.0, 5.0, 4.0, 3.0], offset = 0.0}
        |> OptModel.addLinCon {name = "wt", coeffs = [(0, 4.0), (1, 3.0), (2, 3.0), (3, 2.0)],
                               lower = ninf, upper = 6.0}
      val cutSent = ref false
      val solCut = OptModel.solveWithCallback (fn ev =>
        case ev of
          OptModel.MipNode _ =>
            if not (!cutSent) then
              (cutSent := true;
               (* Valid cover cut: x0 + x1 <= 1 since 4 + 3 = 7 > 6 *)
               OptModel.AddUserCuts [{name = "cover", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 1.0}])
            else OptModel.Continue
        | _ => OptModel.Continue) mKnap
      val () = check ("user cut callback optimal", #status solCut = OptLp.Optimal)
      val () = check ("user cut callback obj=9", approx (1.0e~5, #objVal solCut, 9.0))

      val hintSent = ref false
      val solTerm = OptModel.solveWithCallback (fn ev =>
        case ev of
          OptModel.MipNode _ =>
            if not (!hintSent) then
              (hintSent := true; OptModel.AddHint (vec [1.0, 0.0, 0.0, 1.0]))
            else OptModel.Terminate
        | OptModel.MipSolution _ => OptModel.Terminate
        | OptModel.SolverMessage _ => OptModel.Continue) mKnap
      val () = check ("callback hint+terminate finds valid solution",
        (#status solTerm = OptLp.Optimal orelse #status solTerm = OptLp.Suboptimal) andalso
        #objVal solTerm >= 9.0 - 1.0e~5)
    in
      ()
    end

  (* ---- 6. Pluggable Backend Hook (`solveWithBackend`) ---- *)

  fun testSolveWithBackend () =
    let
      val m =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptModel.Minimize, m))
        |> OptModel.addVars {count = 2, names = SOME ["x", "y"],
                             lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.setLinObj {coeffs = vec [2.0, 3.0], offset = 1.0}
        |> OptModel.addLinCon {name = "sum", coeffs = [(0, 1.0), (1, 1.0)], lower = 4.0, upper = inf}

      val sawName = ref ""
      val sawX0 = ref false
      val customBackend : OptModel.backend = {
        name = "test-delegate-backend",
        solve = fn (model, args) =>
          (sawName := "test-delegate-backend";
           sawX0 := isSome (#x0 args);
           case #callback args of
             SOME cb => OptModel.solveWithCallback cb model
           | NONE => OptModel.solve model)
      }
      val sol = OptModel.solveWithBackend customBackend {
        x0 = SOME (vec [2.0, 2.0]),
        callback = NONE
      } m
      val () = check ("backend invoked", !sawName = "test-delegate-backend" andalso !sawX0)
      val () = check ("backend optimal obj=9", #status sol = OptLp.Optimal andalso approx (1.0e~6, #objVal sol, 9.0))
      val () = expectsCode ("backend validates x0 shape", OptError.ShapeMismatch, fn () =>
        OptModel.solveWithBackend customBackend {x0 = SOME (vec [1.0]), callback = NONE} m)
      val () = expectsCode ("backend validates x0 finite", OptError.NonFiniteInput, fn () =>
        OptModel.solveWithBackend customBackend {x0 = SOME (vec [0.0 / 0.0, 1.0]), callback = NONE} m)
    in
      ()
    end

  (* ---- 7. Irreducible Infeasible Subsystems (`OptIis`) ---- *)

  fun testOptIis () =
    let
      (* 7a. Feasible LP -> isInfeasible = false, verifyIis = true *)
      val mFeasLp =
        OptModel.empty ()
        |> OptModel.addVars {count = 2, names = SOME ["x", "y"],
                             lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.addLinCon {name = "c0", coeffs = [(0, 1.0), (1, 1.0)], lower = 2.0, upper = 8.0}
      val iisFeas = OptIis.compute OptIis.defaultOptions mFeasLp
      val () = check ("feasible LP isInfeasible=false", not (#isInfeasible iisFeas))
      val () = check ("feasible LP empty IIS",
        List.null (#varBounds iisFeas) andalso List.null (#linCons iisFeas) andalso List.null (#indicatorCons iisFeas))
      val () = check ("feasible LP verifyIis=true", OptIis.verifyIis (mFeasLp, iisFeas))

      (* 7b. Infeasible LP with many redundant rows/bounds:
         x0, x1, x2, x3 in [0, 100],
         c0..c4: harmless feasible constraints,
         c5: x0 + x1 >= 12
         c6: x0 + x1 <= 8   (direct contradiction with c5!)
         c7: x2 + x3 <= 50 *)
      val mInfLp =
        OptModel.empty ()
        |> OptModel.addVars {count = 4, names = SOME ["x0", "x1", "x2", "x3"],
                             lower = 0.0, upper = 100.0, kind = OptModel.Continuous}
        |> OptModel.addLinCon {name = "c0", coeffs = [(2, 1.0)], lower = 1.0, upper = 50.0}
        |> OptModel.addLinCon {name = "c1", coeffs = [(3, 1.0)], lower = 1.0, upper = 50.0}
        |> OptModel.addLinCon {name = "c2", coeffs = [(0, 1.0), (2, 1.0)], lower = ninf, upper = 150.0}
        |> OptModel.addLinCon {name = "c3", coeffs = [(1, 1.0), (3, 1.0)], lower = ninf, upper = 150.0}
        |> OptModel.addLinCon {name = "c4", coeffs = [(2, 1.0), (3, 1.0)], lower = 2.0, upper = 90.0}
        |> OptModel.addLinCon {name = "c5_ge12", coeffs = [(0, 1.0), (1, 1.0)], lower = 12.0, upper = inf}
        |> OptModel.addLinCon {name = "c6_le8", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 8.0}
        |> OptModel.addLinCon {name = "c7", coeffs = [(2, 1.0), (3, ~1.0)], lower = ~40.0, upper = 40.0}
      val iisLp = OptIis.compute OptIis.defaultOptions mInfLp
      val () = check ("inf LP isInfeasible=true", #isInfeasible iisLp)
      val () = check ("inf LP isMinimal=true", #isMinimal iisLp)
      val () = check ("inf LP isolates exact rows [5, 6]", #linCons iisLp = [5, 6] andalso List.null (#varBounds iisLp))
      val () = check ("inf LP verifyIis=true", OptIis.verifyIis (mInfLp, iisLp))

      (* Verify `verifyIis` rejects non-minimal or feasible fake IIS *)
      val fakeNonMin = {
        isInfeasible = true, isMinimal = true,
        varBounds = #varBounds iisLp, linCons = 0 :: #linCons iisLp,
        indicatorCons = [], iterations = 1
      }
      val () = check ("verifyIis rejects non-minimal IIS claiming isMinimal=true",
        not (OptIis.verifyIis (mInfLp, fakeNonMin)))
      val fakeSub = {
        isInfeasible = true, isMinimal = false,
        varBounds = [], linCons = [5], indicatorCons = [], iterations = 1
      }
      val () = check ("verifyIis rejects feasible subset",
        not (OptIis.verifyIis (mInfLp, fakeSub)))

      (* 7c. Infeasible LP involving variable bounds + linear constraint:
         x0 >= 5, x1 >= 6, x0 + x1 <= 9 -> IIS needs (0, LowerBound), (1, LowerBound), linCon 0 *)
      val mInfBnd =
        OptModel.empty ()
        |> OptModel.addVars {count = 2, names = SOME ["x0", "x1"],
                             lower = 0.0, upper = 50.0, kind = OptModel.Continuous}
        |> OptModel.setBounds {idx = 0, lower = 5.0, upper = 50.0}
        |> OptModel.setBounds {idx = 1, lower = 6.0, upper = 50.0}
        |> OptModel.addLinCon {name = "sum_le9", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 9.0}
        |> OptModel.addLinCon {name = "redundant", coeffs = [(0, 1.0)], lower = ninf, upper = 40.0}
      val iisBnd = OptIis.compute OptIis.defaultOptions mInfBnd
      val () = check ("inf LP bounds isInfeasible & isMinimal", #isInfeasible iisBnd andalso #isMinimal iisBnd)
      val () = check ("inf LP bounds exact members",
        #linCons iisBnd = [0] andalso
        #varBounds iisBnd = [(0, OptIis.LowerBound), (1, OptIis.LowerBound)])
      val () = check ("inf LP bounds verifyIis=true", OptIis.verifyIis (mInfBnd, iisBnd))

      (* 7d. Single-variable contradictory BothBounds: x0 in [5, 2] *)
      val mBoth =
        OptModel.empty ()
        |> OptModel.addVars {count = 2, names = SOME ["x0", "x1"],
                             lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.setBounds {idx = 0, lower = 5.0, upper = 2.0}
        |> OptModel.addLinCon {name = "ok", coeffs = [(1, 1.0)], lower = 1.0, upper = 5.0}
      val iisBoth = OptIis.compute OptIis.defaultOptions mBoth
      val () = check ("BothBounds IIS exact",
        #isInfeasible iisBoth andalso #isMinimal iisBoth andalso
        #varBounds iisBoth = [(0, OptIis.BothBounds)] andalso
        List.null (#linCons iisBoth))
      val () = check ("BothBounds verifyIis=true", OptIis.verifyIis (mBoth, iisBoth))

      (* 7e. LP-feasible, Integer-infeasible MILP IIS:
         x0 Integer in [0, 10], x1 Continuous in [0, 10],
         c0: x1 >= 1 (redundant),
         c1: 2*x0 >= 1 (x0 >= 0.5),
         c2: 2*x0 <= 1 (x0 <= 0.5),
         c3: x0 + x1 <= 20 (redundant).
         LP relaxation IS feasible (x0 = 0.5), MILP is INFEASIBLE -> exact IIS is linCons = [1, 2]! *)
      val mInfMilp =
        OptModel.empty ()
        |> OptModel.addVars {count = 1, names = SOME ["x0"], lower = 0.0, upper = 10.0, kind = OptModel.Integer}
        |> OptModel.addVars {count = 1, names = SOME ["x1"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.addLinCon {name = "r0", coeffs = [(1, 1.0)], lower = 1.0, upper = inf}
        |> OptModel.addLinCon {name = "ge_half", coeffs = [(0, 2.0)], lower = 1.0, upper = inf}
        |> OptModel.addLinCon {name = "le_half", coeffs = [(0, 2.0)], lower = ninf, upper = 1.0}
        |> OptModel.addLinCon {name = "r3", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 20.0}
      val iisMilp = OptIis.compute OptIis.defaultOptions mInfMilp
      val () = check ("inf MILP isInfeasible & isMinimal", #isInfeasible iisMilp andalso #isMinimal iisMilp)
      val () = check ("inf MILP exact linCons=[1, 2]",
        #linCons iisMilp = [1, 2] andalso List.null (#varBounds iisMilp))
      val () = check ("inf MILP verifyIis=true", OptIis.verifyIis (mInfMilp, iisMilp))

      (* 7f. Indicator-infeasible MILP IIS:
         x Continuous in [0, 5], z Binary fixed to 1 (z >= 1), y Continuous in [0, 10],
         c0 (redundant): y <= 8,
         ind0: z = 1 => x >= 10.
         IIS MUST contain (x, UpperBound), (z, LowerBound), and indicatorCons = [0]! *)
      val mInfInd =
        OptModel.empty ()
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous}
        |> OptModel.addVars {count = 1, names = SOME ["z"], lower = 1.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.addVars {count = 1, names = SOME ["y"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.addLinCon {name = "red_y", coeffs = [(2, 1.0)], lower = ninf, upper = 8.0}
        |> OptModel.addIndicatorCon {
             name = "ind_ge10", indicatorVar = 1, activateOnZero = false,
             coeffs = [(0, 1.0)], lower = 10.0, upper = inf
           }
      val iisInd = OptIis.compute OptIis.defaultOptions mInfInd
      val () = check ("inf ind MILP isInfeasible & isMinimal", #isInfeasible iisInd andalso #isMinimal iisInd)
      val () = check ("inf ind MILP exact members",
        #indicatorCons iisInd = [0] andalso
        List.null (#linCons iisInd) andalso
        #varBounds iisInd = [(0, OptIis.UpperBound), (1, OptIis.LowerBound)])
      val () = check ("inf ind MILP verifyIis=true", OptIis.verifyIis (mInfInd, iisInd))

      (* 7g. Feasible MILP returns isInfeasible=false and verifyIis=true *)
      val mFeasMilp = OptModel.setBounds {idx = 1, lower = 0.0, upper = 1.0} mInfInd
      val iisFeasMilp = OptIis.compute OptIis.defaultOptions mFeasMilp
      val () = check ("feasible MILP isInfeasible=false", not (#isInfeasible iisFeasMilp))
      val () = check ("feasible MILP verifyIis=true", OptIis.verifyIis (mFeasMilp, iisFeasMilp))

      (* 7h. Bounded maxIter stops cleanly and returns verifiable (possibly non-minimal) IIS *)
      val iisBounded = OptIis.compute {maxIter = 2, limits = OptLimits.strict} mInfMilp
      val () = check ("bounded IIS isInfeasible=true", #isInfeasible iisBounded)
      val () = check ("bounded IIS verifyIis=true", OptIis.verifyIis (mInfMilp, iisBounded))

      (* 7i. Validation errors *)
      val () = expectsCode ("OptIis maxIter <= 0 rejected", OptError.InvalidConfig, fn () =>
        OptIis.compute {maxIter = 0, limits = OptLimits.default} mFeasLp)
      val mQp =
        OptModel.setQuadObj
          (SparseMat.fromTriplets TensorDtype.f64 {rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, 2.0)]})
          mFeasLp
      val () = expectsCode ("OptIis rejects QP", OptError.UnsupportedProblemClass, fn () =>
        OptIis.compute OptIis.defaultOptions mQp)
    in
      ()
    end

  val tests =
    Test.describe "math/opt (mathopt model + milp extensions + iis)"
      [Test.it "indicator-constraints-bounded-and-unbounded" testIndicatorConstraints,
       Test.it "sos1-and-sos2-nonconvex-pwl" testSos1AndSos2,
       Test.it "lexicographic-multi-objective" testMultiObjective,
       Test.it "incremental-edits-and-warm-hint" testIncrementalEditsAndWarmHint,
       Test.it "tsp5-lazy-constraint-and-mip-callbacks" testTspLazyConstraintCallback,
       Test.it "pluggable-backend-hook" testSolveWithBackend,
       Test.it "opt-iis-lp-and-milp" testOptIis]
end

structure MathOptModelIisTestMain =
  Main (struct val name = "math/opt/mathopt-model-iis" val tests = MathOptModelIisTest.tests end)
val () = MathOptModelIisTestMain.main ()
