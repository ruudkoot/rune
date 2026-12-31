(* libraries: test/unit tensor sparse math/opt math/opt/io math/cpsat math/combopt compat/ortools/mathopt *)
(* End-to-end compatibility test suite for Pillar 4 Milestone P4.M4
   (`lib/compat/ortools/mathopt`: `OrToolsMathOpt` and `OrToolsLinearSolver`):
   - `OrToolsMathOpt`: pure immutable model builder (continuous/integer/binary
     variables, linear/quadratic/SOC/indicator/SOS1/SOS2 constraints, primary
     and prioritized auxiliary objectives, warm-start hints, incremental edits),
     multi-backend solving (`Auto`, `Glop`, `Pdlp`, `Ipm`, `MinCostFlow`,
     `Highs`, `Gscip`, `Milp`, `CpSat`, `Bop`, `Qp`, `Socp`), immutable
     incremental solver sessions, IIS extraction, and `ModelProto` /
     `ModelUpdateProto` / `SolveResultProto` / IIS Protobuf round-trips.
   - `OrToolsLinearSolver`: legacy immutable `MPSolver` / `model_builder` API
     for LP, MILP, binary, and network models, primal/dual/reduced-cost
     accessors, `.lp`/`.mps`/`MPModelProto` export and import, and IIS. *)
structure OrToolsMathOptCompatTest =
struct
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

  (* ================================================================
     1. OrToolsMathOpt: Builder, Multi-Backend LP/MIP/QP/SOCP
     ================================================================ *)

  fun testMathOptMultiBackendAndConic () : unit =
    let
      val m0 = OrToolsMathOpt.withName ("prod_lp", OrToolsMathOpt.empty ())
      val (x0, m1) = OrToolsMathOpt.addContinuousVariable {name = "x0", lower = 0.0, upper = inf} m0
      val (x1, m2) = OrToolsMathOpt.addContinuousVariable {name = "x1", lower = 0.0, upper = inf} m1
      val (_, m3) = OrToolsMathOpt.addLinearConstraint {
        name = "c0", coeffs = [(x0, 2.0), (x1, 1.0)], lower = ninf, upper = 100.0
      } m2
      val (_, m4) = OrToolsMathOpt.addLinearConstraint {
        name = "c1", coeffs = [(x0, 1.0), (x1, 1.0)], lower = ninf, upper = 80.0
      } m3
      val (_, m5) = OrToolsMathOpt.addLinearConstraint {
        name = "c2", coeffs = [(x0, 1.0)], lower = ninf, upper = 40.0
      } m4
      val lpM = OrToolsMathOpt.maximize {coeffs = [(x0, 3.0), (x1, 2.0)], offset = 5.0} m5

      val () = check ("OrToolsMathOpt model handle is immutable",
        OrToolsMathOpt.numVariables m0 = 0 andalso
        OrToolsMathOpt.numVariables lpM = 2 andalso
        OrToolsMathOpt.numLinearConstraints lpM = 3)

      val p = OrToolsMathOpt.defaultSolveParams
      val rGlop = OrToolsMathOpt.solve OrToolsMathOpt.Glop p lpM
      val rPdlp = OrToolsMathOpt.solve OrToolsMathOpt.Pdlp p lpM
      val rIpm = OrToolsMathOpt.solve OrToolsMathOpt.Ipm p lpM
      val rHighs = OrToolsMathOpt.solve OrToolsMathOpt.Highs p lpM
      val rGscip = OrToolsMathOpt.solve OrToolsMathOpt.Gscip p lpM
      val () = check ("MathOpt LP agrees across Glop/Pdlp/Ipm/Highs/Gscip at 185.0",
        #status rGlop = OrToolsMathOpt.Optimal andalso
        #status rPdlp = OrToolsMathOpt.Optimal andalso
        #status rIpm = OrToolsMathOpt.Optimal andalso
        #status rHighs = OrToolsMathOpt.Optimal andalso
        #status rGscip = OrToolsMathOpt.Optimal andalso
        approx (1.0e~6, #objVal rGlop, 185.0) andalso
        approx (1.0e~3, #objVal rPdlp, 185.0) andalso
        approx (1.0e~5, #objVal rIpm, 185.0) andalso
        approx (1.0e~6, #objVal rHighs, 185.0) andalso
        approx (1.0e~6, #objVal rGscip, 185.0))

      (* SOCP model via OrToolsMathOpt.addSocConstraint *)
      val (t, s1) = OrToolsMathOpt.addContinuousVariable {name = "t", lower = 0.0, upper = inf} (OrToolsMathOpt.empty ())
      val (u, s2) = OrToolsMathOpt.addContinuousVariable {name = "u", lower = 3.0, upper = inf} s1
      val (v, s3) = OrToolsMathOpt.addContinuousVariable {name = "v", lower = 4.0, upper = inf} s2
      val (_, s4) = OrToolsMathOpt.addSocConstraint {
        name = "cone", kind = OrToolsMathOpt.StandardSoc,
        a = SparseMat.eye TensorDtype.f64 3,
        b = RealVector.fromList [0.0, 0.0, 0.0]
      } s3
      val socM = OrToolsMathOpt.minimize {coeffs = [(t, 1.0)], offset = 0.0} s4
      val rSoc = OrToolsMathOpt.solve OrToolsMathOpt.Socp p socM
      val () = check ("MathOpt SOCP optimum = 5.0",
        #status rSoc = OrToolsMathOpt.Optimal andalso
        approx (1.0e~4, #objVal rSoc, 5.0) andalso
        approx (1.0e~4, RealVector.sub (#x rSoc, u), 3.0) andalso
        approx (1.0e~4, RealVector.sub (#x rSoc, v), 4.0))

      (* QP model via OrToolsMathOpt.setQuadraticObjective *)
      val (q0, qm1) = OrToolsMathOpt.addContinuousVariable {name = "q0", lower = 0.0, upper = inf} (OrToolsMathOpt.empty ())
      val (q1, qm2) = OrToolsMathOpt.addContinuousVariable {name = "q1", lower = 0.0, upper = inf} qm1
      val (_, qm3) = OrToolsMathOpt.addLinearConstraint {
        name = "cap", coeffs = [(q0, 1.0), (q1, 1.0)], lower = ninf, upper = 2.0
      } qm2
      val qpM =
        OrToolsMathOpt.setQuadraticObjective
          (SparseMat.fromTriplets TensorDtype.f64 {rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, 4.0)]})
          (OrToolsMathOpt.minimize {coeffs = [(q0, ~4.0), (q1, ~4.0)], offset = 0.0} qm3)
      val rQp = OrToolsMathOpt.solve OrToolsMathOpt.Qp p qpM
      val () = check ("MathOpt QP optimum = ~16/3",
        #status rQp = OrToolsMathOpt.Optimal andalso approx (1.0e~5, #objVal rQp, ~16.0 / 3.0))
    in
      ()
    end

  (* ================================================================
     2. OrToolsMathOpt: Indicators, SOS1/2, Multi-Obj & Incremental
     ================================================================ *)

  fun testMathOptAdvancedAndIncremental () : unit =
    let
      val p = OrToolsMathOpt.defaultSolveParams

      (* Indicator + SOS1 + AuxObjective model *)
      val (z, m1) = OrToolsMathOpt.addBinaryVariable "z" (OrToolsMathOpt.withName ("ind_mo", OrToolsMathOpt.empty ()))
      val (x, m2) = OrToolsMathOpt.addIntegerVariable {name = "x", lower = 0.0, upper = 10.0} m1
      val (y, m3) = OrToolsMathOpt.addIntegerVariable {name = "y", lower = 0.0, upper = 10.0} m2
      val (_, m4) = OrToolsMathOpt.addLinearConstraint {
        name = "dem", coeffs = [(x, 1.0), (y, 1.0)], lower = 6.0, upper = inf
      } m3
      val (_, m5) = OrToolsMathOpt.addIndicatorConstraint {
        name = "ind1", indicatorVar = z, activateOnZero = false,
        coeffs = [(x, 1.0)], lower = 5.0, upper = inf
      } m4
      val (_, m6) = OrToolsMathOpt.addIndicatorConstraint {
        name = "ind0", indicatorVar = z, activateOnZero = true,
        coeffs = [(x, 1.0)], lower = ninf, upper = 1.0
      } m5
      val m7 = OrToolsMathOpt.minimize {coeffs = [(z, 4.0), (x, 2.0), (y, 5.0)], offset = 0.0} m6
      val indM = OrToolsMathOpt.addAuxiliaryObjective {
        name = "aux_x", priority = 1, sense = OptLp.Minimize,
        coeffs = [(x, 1.0)], offset = 0.0, absTol = 0.0, relTol = 0.0
      } m7

      val rCp = OrToolsMathOpt.solve OrToolsMathOpt.CpSat p indM
      val rMilp = OrToolsMathOpt.solve OrToolsMathOpt.Milp p indM
      val () = check ("MathOpt indicator + aux objective agrees on CpSat and Milp at 16.0",
        #status rCp = OrToolsMathOpt.Optimal andalso
        #status rMilp = OrToolsMathOpt.Optimal andalso
        approx (1.0e~5, #objVal rCp, 16.0) andalso
        approx (1.0e~5, #objVal rMilp, 16.0))

      (* SOS1 + SOS2 via OrToolsMathOpt *)
      val (a0, s1) = OrToolsMathOpt.addIntegerVariable {name = "a0", lower = 0.0, upper = 4.0} (OrToolsMathOpt.empty ())
      val (a1, s2) = OrToolsMathOpt.addIntegerVariable {name = "a1", lower = 0.0, upper = 4.0} s1
      val (a2, s3) = OrToolsMathOpt.addIntegerVariable {name = "a2", lower = 0.0, upper = 4.0} s2
      val (a3, s4) = OrToolsMathOpt.addIntegerVariable {name = "a3", lower = 0.0, upper = 4.0} s3
      val (_, s5) = OrToolsMathOpt.addLinearConstraint {
        name = "cap", coeffs = [(a0, 1.0), (a1, 1.0), (a2, 1.0), (a3, 1.0)], lower = ninf, upper = 6.0
      } s4
      val (_, s6) = OrToolsMathOpt.addSos2Constraint {
        name = "sos2", vars = Vector.fromList [a0, a1, a2, a3],
        weights = Vector.fromList [1.0, 2.0, 3.0, 4.0]
      } s5
      val sos2M = OrToolsMathOpt.maximize {
        coeffs = [(a0, 10.0), (a1, 1.0), (a2, 1.0), (a3, 10.0)], offset = 0.0
      } s6
      val rSos2 = OrToolsMathOpt.solve OrToolsMathOpt.CpSat p sos2M
      val () = check ("MathOpt SOS2 optimum = 42.0",
        #status rSos2 = OrToolsMathOpt.Optimal andalso approx (1.0e~5, #objVal rSos2, 42.0))

      (* Immutable Incremental Solver *)
      val (v0, im1) = OrToolsMathOpt.addContinuousVariable {name = "v0", lower = 0.0, upper = 10.0} (OrToolsMathOpt.empty ())
      val (v1, im2) = OrToolsMathOpt.addContinuousVariable {name = "v1", lower = 0.0, upper = 10.0} im1
      val (cid, im3) = OrToolsMathOpt.addLinearConstraint {
        name = "sum", coeffs = [(v0, 1.0), (v1, 1.0)], lower = ninf, upper = 8.0
      } im2
      val incM = OrToolsMathOpt.maximize {coeffs = [(v0, 3.0), (v1, 1.0)], offset = 0.0} im3
      val inc0 = OrToolsMathOpt.newIncrementalSolver OrToolsMathOpt.Glop p incM
      val (ir1, inc1) = OrToolsMathOpt.solveIncremental inc0
      (* Initial: v0 = 8, v1 = 0, obj = 24.0 *)
      val (ir2, inc2) = OrToolsMathOpt.updateAndSolve (
        [OrToolsMathOpt.UpdateLinConBounds {conIdx = cid, lower = ninf, upper = 12.0}], inc1)
      (* Updated: v0 = 10, v1 = 2, obj = 32.0 *)
      val (ir1Again, _) = OrToolsMathOpt.solveIncremental inc1
      val () = check ("MathOpt incremental solver warm-starts and keeps prior session immutable",
        #status ir1 = OrToolsMathOpt.Optimal andalso
        approx (1.0e~6, #objVal ir1, 24.0) andalso
        #status ir2 = OrToolsMathOpt.Optimal andalso
        approx (1.0e~6, #objVal ir2, 32.0) andalso
        approx (1.0e~6, #objVal ir1Again, 24.0) andalso
        OrToolsMathOpt.numVariables (OrToolsMathOpt.incrementalModel inc2) = 2)
    in
      ()
    end

  (* ================================================================
     3. OrToolsMathOpt: IIS & ModelProto / Update / Result Round-Trips
     ================================================================ *)

  fun testMathOptIisAndProtos () : unit =
    let
      val p = OrToolsMathOpt.defaultSolveParams

      (* ModelProto + SolveResultProto round-trip *)
      val (x0, m1) = OrToolsMathOpt.addBinaryVariable "x0" (OrToolsMathOpt.withName ("proto_bin", OrToolsMathOpt.empty ()))
      val (x1, m2) = OrToolsMathOpt.addBinaryVariable "x1" m1
      val (_, m3) = OrToolsMathOpt.addLinearConstraint {
        name = "c0", coeffs = [(x0, 2.0), (x1, 3.0)], lower = ninf, upper = 4.0
      } m2
      val m = OrToolsMathOpt.maximize {coeffs = [(x0, 5.0), (x1, 6.0)], offset = 1.0} m3

      val mBytes = OrToolsMathOpt.exportModelProto m
      val mDec = OrToolsMathOpt.importModelProto OptLimits.default mBytes
      val rOrig = OrToolsMathOpt.solve OrToolsMathOpt.Bop p m
      val rDec = OrToolsMathOpt.solve OrToolsMathOpt.CpSat p mDec
      val resBytes = OrToolsMathOpt.exportResultProto rOrig
      val rRound = OrToolsMathOpt.importResultProto OptLimits.default mDec resBytes
      val () = check ("MathOpt ModelProto & SolveResultProto round-trip cleanly at obj = 7.0",
        Word8Vector.length mBytes > 0 andalso
        Word8Vector.length resBytes > 0 andalso
        #status rOrig = OrToolsMathOpt.Optimal andalso
        #status rDec = OrToolsMathOpt.Optimal andalso
        #status rRound = OrToolsMathOpt.Optimal andalso
        approx (1.0e~6, #objVal rOrig, 7.0) andalso
        approx (1.0e~6, #objVal rDec, 7.0) andalso
        approx (1.0e~6, #objVal rRound, 7.0) andalso
        approx (1.0e~6, RealVector.sub (#x rRound, x1), 1.0))

      (* ModelUpdateProto round-trip *)
      val updBytes = OrToolsMathOpt.exportUpdateProto (m, [OrToolsMathOpt.UpdateLinObjCoeff {idx = x0, coeff = 10.0}])
      val updEdits = OrToolsMathOpt.importUpdateProto OptLimits.default m updBytes
      val mUpd = OrToolsMathOpt.applyEdits updEdits m
      val rUpd = OrToolsMathOpt.solve OrToolsMathOpt.Bop p mUpd
      val () = check ("MathOpt ModelUpdateProto round-trip updates optimum to 11.0",
        #status rUpd = OrToolsMathOpt.Optimal andalso approx (1.0e~6, #objVal rUpd, 11.0))

      (* IIS + ComputeInfeasibleSubsystemResultProto round-trip *)
      val (b0, i1) = OrToolsMathOpt.addBinaryVariable "b0" (OrToolsMathOpt.empty ())
      val (b1, i2) = OrToolsMathOpt.addBinaryVariable "b1" i1
      val (_, i3) = OrToolsMathOpt.addLinearConstraint {name = "ge2", coeffs = [(b0, 1.0), (b1, 1.0)], lower = 2.0, upper = inf} i2
      val (_, i4) = OrToolsMathOpt.addLinearConstraint {name = "le1", coeffs = [(b0, 1.0), (b1, 1.0)], lower = ninf, upper = 1.0} i3
      val (_, infM) = OrToolsMathOpt.addLinearConstraint {name = "red", coeffs = [(b0, 1.0)], lower = 0.0, upper = 1.0} i4
      val iis = OrToolsMathOpt.computeInfeasibleSubsystem OrToolsMathOpt.CpSat p infM
      val iisBytes = OrToolsMathOpt.exportIisProto iis
      val iisDec = OrToolsMathOpt.importIisProto OptLimits.default iisBytes
      val () = check ("MathOpt IIS & IIS Proto round-trip verified minimal",
        #isInfeasible iis andalso
        #isMinimal iis andalso
        #linCons iis = [0, 1] andalso
        #isInfeasible iisDec andalso
        #linCons iisDec = [0, 1] andalso
        OptIis.verifyIis (OrToolsMathOpt.toOptModel infM, iis))
    in
      ()
    end

  (* ================================================================
     4. OrToolsLinearSolver (Legacy MPSolver / model_builder)
     ================================================================ *)

  fun testLegacyLinearSolver () : unit =
    let
      val s0 = OrToolsLinearSolver.withName ("mps_prod", OrToolsLinearSolver.createSolverFromName "GLOP")
      val (x, s1) = OrToolsLinearSolver.makeNumVar {name = "x", lower = 0.0, upper = inf} s0
      val (y, s2) = OrToolsLinearSolver.makeNumVar {name = "y", lower = 0.0, upper = inf} s1
      val (c0, s3) = OrToolsLinearSolver.addConstraint {name = "c0", lower = ninf, upper = 100.0} s2
      val (c1, s4) = OrToolsLinearSolver.addConstraint {name = "c1", lower = ninf, upper = 80.0} s3
      val s5 = OrToolsLinearSolver.setCoefficient {con = c0, var = x, coeff = 99.0} s4
      (* Verify setCoefficient overwrites prior entry cleanly *)
      val s6 = OrToolsLinearSolver.setCoefficient {con = c0, var = x, coeff = 2.0} s5
      val s7 = OrToolsLinearSolver.setCoefficient {con = c0, var = y, coeff = 1.0} s6
      val s8 = OrToolsLinearSolver.setCoefficient {con = c1, var = x, coeff = 1.0} s7
      val s9 = OrToolsLinearSolver.setCoefficient {con = c1, var = y, coeff = 1.0} s8
      val s10 = OrToolsLinearSolver.setObjectiveCoefficient {var = x, coeff = 3.0} s9
      val s11 = OrToolsLinearSolver.setObjectiveCoefficient {var = y, coeff = 2.0} s10
      val s12 = OrToolsLinearSolver.setObjectiveOffset 10.0 s11
      val sLp = OrToolsLinearSolver.setMaximization s12

      val sol = OrToolsLinearSolver.solve sLp
      (* 2 x + y <= 100, x + y <= 80 => x = 20, y = 60, obj = 60 + 120 + 10 = 190.0 *)
      val () = check ("MPSolver Glop LP solves to 190.0 with exact primal/dual/reducedCost accessors",
        #status sol = OrToolsLinearSolver.Optimal andalso
        approx (1.0e~6, OrToolsLinearSolver.objectiveValue sol, 190.0) andalso
        approx (1.0e~6, OrToolsLinearSolver.variableValue (sol, x), 20.0) andalso
        approx (1.0e~6, OrToolsLinearSolver.variableValue (sol, y), 60.0) andalso
        approx (1.0e~6, OrToolsLinearSolver.dualValue (sol, c0), 1.0) andalso
        approx (1.0e~6, OrToolsLinearSolver.dualValue (sol, c1), 1.0) andalso
        approx (1.0e~6, OrToolsLinearSolver.reducedCost (sol, x), 0.0) andalso
        approx (1.0e~6, OrToolsLinearSolver.reducedCost (sol, y), 0.0))

      (* Export LP, MPS, and MPModelProto + loadModelFromProto round-trip *)
      val lpText = OrToolsLinearSolver.exportModelAsLpFormat sLp
      val mpsText = OrToolsLinearSolver.exportModelAsMpsFormat sLp
      val protoBytes = OrToolsLinearSolver.exportModelToProto sLp
      val sReloaded =
        OrToolsLinearSolver.loadModelFromProto OptLimits.default protoBytes
          (OrToolsLinearSolver.createSolver OrToolsLinearSolver.Pdlp)
      val solReloaded = OrToolsLinearSolver.solve sReloaded
      val () = check ("MPSolver LP/MPS/MPModelProto exports and PDLP reload agree at 190.0",
        String.size lpText > 20 andalso
        String.size mpsText > 20 andalso
        Word8Vector.length protoBytes > 0 andalso
        #status solReloaded = OrToolsLinearSolver.Optimal andalso
        approx (1.0e~3, OrToolsLinearSolver.objectiveValue solReloaded, 190.0))

      (* MILP / SAT / BOP via MPSolver *)
      val m0 = OrToolsLinearSolver.createSolver OrToolsLinearSolver.Scip
      val (ix, m1) = OrToolsLinearSolver.makeIntVar {name = "ix", lower = 0.0, upper = 10.0} m0
      val (bz, m2) = OrToolsLinearSolver.makeBoolVar "bz" m1
      val (mc0, m3) = OrToolsLinearSolver.addConstraint {name = "cap", lower = ninf, upper = 7.5} m2
      val m4 = OrToolsLinearSolver.setCoefficient {con = mc0, var = ix, coeff = 2.0} m3
      val m5 = OrToolsLinearSolver.setCoefficient {con = mc0, var = bz, coeff = 3.0} m4
      val m6 = OrToolsLinearSolver.setObjectiveCoefficient {var = ix, coeff = 5.0} m5
      val m7 = OrToolsLinearSolver.setObjectiveCoefficient {var = bz, coeff = 8.0} m6
      val mScip = OrToolsLinearSolver.setMaximization m7
      val mSat = OrToolsLinearSolver.fromOptModel (OrToolsLinearSolver.Sat, OrToolsLinearSolver.toOptModel mScip)
      val sScip = OrToolsLinearSolver.solve mScip
      val sSat = OrToolsLinearSolver.solve mSat
      (* 2 ix + 3 bz <= 7.5:
         bz = 0 => ix = 3 -> 15; bz = 1 => 2 ix <= 4.5 => ix = 2 -> 10 + 8 = 18! *)
      val () = check ("MPSolver Scip and Sat agree on MILP at obj = 18.0",
        #status sScip = OrToolsLinearSolver.Optimal andalso
        #status sSat = OrToolsLinearSolver.Optimal andalso
        approx (1.0e~5, OrToolsLinearSolver.objectiveValue sScip, 18.0) andalso
        approx (1.0e~5, OrToolsLinearSolver.objectiveValue sSat, 18.0) andalso
        approx (1.0e~5, OrToolsLinearSolver.variableValue (sSat, ix), 2.0) andalso
        approx (1.0e~5, OrToolsLinearSolver.variableValue (sSat, bz), 1.0))

      (* MPSolver IIS and error diagnostics *)
      val (ux, u1) = OrToolsLinearSolver.makeNumVar {name = "ux", lower = 0.0, upper = 10.0}
                       (OrToolsLinearSolver.createSolver OrToolsLinearSolver.Glop)
      val (uc0, u2) = OrToolsLinearSolver.addConstraint {name = "hi", lower = ninf, upper = 2.0} u1
      val (uc1, u3) = OrToolsLinearSolver.addConstraint {name = "lo", lower = 5.0, upper = inf} u2
      val uInf =
        OrToolsLinearSolver.setCoefficient {con = uc1, var = ux, coeff = 1.0}
        (OrToolsLinearSolver.setCoefficient {con = uc0, var = ux, coeff = 1.0} u3)
      val uIis = OrToolsLinearSolver.computeInfeasibleSubsystem uInf
      val () = check ("MPSolver computeInfeasibleSubsystem verified minimal",
        #isInfeasible uIis andalso #isMinimal uIis andalso
        OptIis.verifyIis (OrToolsLinearSolver.toOptModel uInf, uIis))

      val () = expectsCode ("unknown solver name raises InvalidConfig", OptError.InvalidConfig,
        fn () => OrToolsLinearSolver.createSolverFromName "NO_SUCH_SOLVER")
      val () = expectsCode ("out-of-range variableValue raises ShapeMismatch", OptError.ShapeMismatch,
        fn () => OrToolsLinearSolver.variableValue (sol, 99))
    in
      ()
    end

  val tests =
    Test.describe "compat/ortools/mathopt"
      [Test.it "mathopt-multi-backend-and-conic" testMathOptMultiBackendAndConic,
       Test.it "mathopt-indicators-sos-multiobj-incremental" testMathOptAdvancedAndIncremental,
       Test.it "mathopt-iis-and-proto-roundtrips" testMathOptIisAndProtos,
       Test.it "legacy-mpsolver-lp-milp-codecs-iis" testLegacyLinearSolver]
end

structure OrToolsMathOptCompatTestMain =
  Main (struct val name = "compat/ortools/mathopt" val tests = OrToolsMathOptCompatTest.tests end)
val () = OrToolsMathOptCompatTestMain.main ()
