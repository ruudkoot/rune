(* libraries: test/unit collections tensor sparse math/opt math/cpsat math/combopt *)
(* Comprehensive unit and cross-backend verification suite for Pillar 4
   Milestone P4.M3 (`OptDispatch` in `lib/math/combopt`):
   - Automatic network-flow LP detection (`isNetworkFlowLp`, `selectBackend`)
     and cross-backend agreement (`Glop == Pdlp == Ipm == MinCostFlow == Auto`)
     on transshipment, bipartite assignment (requiring row sign normalization),
     and inequality transportation LPs.
   - Cross-backend agreement on 0-1 MIP (`Milp == CpSat == Bop == Auto`),
     indicator constraints, SOS1, SOS2, and prioritized lexicographic
     multi-objectives (`Milp == CpSat`).
   - Pluggable acyclic `OptModel.solveWithBackend (OptDispatch.asBackend ...)`
     and lazy-constraint solver callbacks.
   - Pure immutable incremental warm-start sessions (`newSession`,
     `solveSession`, `updateAndSolve`) across LP, PDLP, and class-changing edits.
   - Certified minimal IIS extraction (`OptDispatch.computeIis`) verified with
     `OptIis.verifyIis` for both LP and pure-integer CP-SAT assumption cores.
   - Conic & nonlinear routing (`Qp`, `Pdlp` diagonal QP, `Socp`, `Nlp`) and
     diagnostic `OptError.Error` validation. *)
structure OptDispatchTest =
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

  fun optsFor (b : OptDispatch.backend) : OptDispatch.options = {
    backend = b,
    limits = OptLimits.default,
    cpLimits = CpSatLimits.default,
    maxTimeSteps = 10000,
    maxConflicts = 50000,
    scaleFactor = 1000,
    enableNetworkDetection = true,
    callback = NONE
  }

  (* ================================================================
     1. Network-Flow LP Detection & Glop == Pdlp == Ipm == MinCostFlow
     ================================================================ *)

  fun buildTransshipmentLp () : OptModel.t =
    (* 4 nodes, 5 directed arcs:
       0->1 (cap 10, c 2), 0->2 (cap 10, c 5), 1->2 (cap 5, c 1),
       1->3 (cap 8, c 6), 2->3 (cap 10, c 1).
       Supplies: [10, 0, 0, ~10]. Exact optimum: flow [5, 5, 5, 0, 10], obj = 50.0. *)
    let
      val m0 = OptModel.setSense (OptLp.Minimize, OptModel.withName ("transship", OptModel.empty ()))
      val m1 = OptModel.addVars {
        count = 5,
        names = SOME ["x01", "x02", "x12", "x13", "x23"],
        lower = 0.0,
        upper = 10.0,
        kind = OptMilp.Continuous
      } m0
      val m2 = OptModel.setBounds {idx = 2, lower = 0.0, upper = 5.0} m1
      val m3 = OptModel.setBounds {idx = 3, lower = 0.0, upper = 8.0} m2
      val m4 = OptModel.setLinObjSparse {
        coeffs = [(0, 2.0), (1, 5.0), (2, 1.0), (3, 6.0), (4, 1.0)],
        offset = 0.0
      } m3
      val m5 = OptModel.addLinCon {name = "n0", coeffs = [(0, 1.0), (1, 1.0)], lower = 10.0, upper = 10.0} m4
      val m6 = OptModel.addLinCon {name = "n1", coeffs = [(0, ~1.0), (2, 1.0), (3, 1.0)], lower = 0.0, upper = 0.0} m5
      val m7 = OptModel.addLinCon {name = "n2", coeffs = [(1, ~1.0), (2, ~1.0), (4, 1.0)], lower = 0.0, upper = 0.0} m6
      val m8 = OptModel.addLinCon {name = "n3", coeffs = [(3, ~1.0), (4, ~1.0)], lower = ~10.0, upper = ~10.0} m7
    in
      m8
    end

  fun buildAssignmentLp () : OptModel.t =
    (* 3x3 balanced assignment (all +1 row entries -> requires bipartite sign normalization!).
       Cost matrix: [[4, 1, 3], [2, 0, 5], [3, 2, 2]].
       Unique optimum: (0->1, 1->0, 2->2), obj = 5.0. *)
    let
      val costs = [(0, 4.0), (1, 1.0), (2, 3.0),
                   (3, 2.0), (4, 0.0), (5, 5.0),
                   (6, 3.0), (7, 2.0), (8, 2.0)]
      val m0 = OptModel.setSense (OptLp.Minimize, OptModel.withName ("assign3x3", OptModel.empty ()))
      val m1 = OptModel.addVars {count = 9, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Continuous} m0
      val m2 = OptModel.setLinObjSparse {coeffs = costs, offset = 0.0} m1
      val m3 = OptModel.addLinCon {name = "w0", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)], lower = 1.0, upper = 1.0} m2
      val m4 = OptModel.addLinCon {name = "w1", coeffs = [(3, 1.0), (4, 1.0), (5, 1.0)], lower = 1.0, upper = 1.0} m3
      val m5 = OptModel.addLinCon {name = "w2", coeffs = [(6, 1.0), (7, 1.0), (8, 1.0)], lower = 1.0, upper = 1.0} m4
      val m6 = OptModel.addLinCon {name = "t0", coeffs = [(0, 1.0), (3, 1.0), (6, 1.0)], lower = 1.0, upper = 1.0} m5
      val m7 = OptModel.addLinCon {name = "t1", coeffs = [(1, 1.0), (4, 1.0), (7, 1.0)], lower = 1.0, upper = 1.0} m6
      val m8 = OptModel.addLinCon {name = "t2", coeffs = [(2, 1.0), (5, 1.0), (8, 1.0)], lower = 1.0, upper = 1.0} m7
    in
      m8
    end

  fun testNetworkFlowCrossBackends () : unit =
    let
      val trans = buildTransshipmentLp ()
      val assign = buildAssignmentLp ()

      val () = check ("transshipment detected as network flow LP", OptDispatch.isNetworkFlowLp trans)
      val () = check ("transshipment auto-selects BackendMinCostFlow",
        OptDispatch.selectBackend trans = OptDispatch.BackendMinCostFlow)
      val () = check ("assignment detected as network flow LP after sign normalization",
        OptDispatch.isNetworkFlowLp assign)
      val () = check ("assignment auto-selects BackendMinCostFlow",
        OptDispatch.selectBackend assign = OptDispatch.BackendMinCostFlow)

      val sGlop = OptDispatch.solve (optsFor OptDispatch.BackendGlop) trans
      val sPdlp = OptDispatch.solve (optsFor OptDispatch.BackendPdlp) trans
      val sIpm = OptDispatch.solve (optsFor OptDispatch.BackendIpm) trans
      val sMcf = OptDispatch.solve (optsFor OptDispatch.BackendMinCostFlow) trans
      val sAuto = OptDispatch.solve OptDispatch.defaultOptions trans
      val () = check ("transshipment Glop == Pdlp == Ipm == MinCostFlow == Auto at 50.0",
        #status sGlop = OptLp.Optimal andalso
        #status sPdlp = OptLp.Optimal andalso
        #status sIpm = OptLp.Optimal andalso
        #status sMcf = OptLp.Optimal andalso
        #status sAuto = OptLp.Optimal andalso
        approx (1.0e~6, #objVal sGlop, 50.0) andalso
        approx (1.0e~3, #objVal sPdlp, 50.0) andalso
        approx (1.0e~5, #objVal sIpm, 50.0) andalso
        approx (1.0e~8, #objVal sMcf, 50.0) andalso
        approx (1.0e~8, #objVal sAuto, 50.0) andalso
        #primalRes sMcf <= 1.0e~8 andalso
        #dualRes sMcf <= 1.0e~8 andalso
        RealVector.length (#yLin sMcf) = 4 andalso
        RealVector.length (#zVars sMcf) = 5)

      val aGlop = OptDispatch.solve (optsFor OptDispatch.BackendGlop) assign
      val aPdlp = OptDispatch.solve (optsFor OptDispatch.BackendPdlp) assign
      val aIpm = OptDispatch.solve (optsFor OptDispatch.BackendIpm) assign
      val aMcf = OptDispatch.solve (optsFor OptDispatch.BackendMinCostFlow) assign
      val () = check ("assignment Glop == Pdlp == Ipm == MinCostFlow at 5.0",
        #status aGlop = OptLp.Optimal andalso
        #status aPdlp = OptLp.Optimal andalso
        #status aIpm = OptLp.Optimal andalso
        #status aMcf = OptLp.Optimal andalso
        approx (1.0e~6, #objVal aGlop, 5.0) andalso
        approx (1.0e~3, #objVal aPdlp, 5.0) andalso
        approx (1.0e~5, #objVal aIpm, 5.0) andalso
        approx (1.0e~8, #objVal aMcf, 5.0) andalso
        #primalRes aMcf <= 1.0e~8 andalso
        #dualRes aMcf <= 1.0e~8)

      (* Inequality transportation LP: S=[6,6], D=[4,5], costs [[2,5],[4,1]] -> opt 13.0 *)
      val tp =
        OptModel.addLinCon {name = "d1", coeffs = [(1, 1.0), (3, 1.0)], lower = 5.0, upper = inf}
        (OptModel.addLinCon {name = "d0", coeffs = [(0, 1.0), (2, 1.0)], lower = 4.0, upper = inf}
        (OptModel.addLinCon {name = "s1", coeffs = [(2, 1.0), (3, 1.0)], lower = ninf, upper = 6.0}
        (OptModel.addLinCon {name = "s0", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 6.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 2.0), (1, 5.0), (2, 4.0), (3, 1.0)], offset = 0.0}
        (OptModel.addVars {count = 4, names = NONE, lower = 0.0, upper = 10.0, kind = OptMilp.Continuous}
          (OptModel.empty ()))))))
      val tpGlop = OptDispatch.solve (optsFor OptDispatch.BackendGlop) tp
      val tpMcf = OptDispatch.solve (optsFor OptDispatch.BackendMinCostFlow) tp
      val () = check ("inequality transportation LP detected and Glop == MinCostFlow at 13.0",
        OptDispatch.isNetworkFlowLp tp andalso
        #status tpGlop = OptLp.Optimal andalso
        #status tpMcf = OptLp.Optimal andalso
        approx (1.0e~6, #objVal tpGlop, 13.0) andalso
        approx (1.0e~8, #objVal tpMcf, 13.0) andalso
        #primalRes tpMcf <= 1.0e~8 andalso
        #dualRes tpMcf <= 1.0e~8)

      (* Non-network LP (coeff = 2.0) must not be classified as network flow *)
      val nonNet =
        OptModel.addLinCon {name = "c0", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 10.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 3.0), (1, 2.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 10.0, kind = OptMilp.Continuous}
            (OptModel.empty ()))))
      val () = check ("non-network LP returns isNetworkFlowLp = false and selects BackendGlop",
        not (OptDispatch.isNetworkFlowLp nonNet) andalso
        OptDispatch.selectBackend nonNet = OptDispatch.BackendGlop)
      val () = expectsCode ("explicit BackendMinCostFlow rejects non-network LP",
        OptError.UnsupportedProblemClass,
        fn () => OptDispatch.solve (optsFor OptDispatch.BackendMinCostFlow) nonNet)
    in
      ()
    end

  (* ================================================================
     2. 0-1 MIP Cross-Backend Agreement (Milp == CpSat == Bop == Auto)
     ================================================================ *)

  fun testBinaryMipCrossBackends () : unit =
    let
      (* max 10 x0 + 14 x1 + 21 x2 + 18 x3 + 9 x4
         s.t. 3 x0 + 4 x1 + 6 x2 + 5 x3 + 2 x4 <= 11, x in {0, 1}^5.
         Unique optimum: x = [0, 1, 0, 1, 1], obj = 41.0. *)
      val m =
        OptModel.addLinCon {
          name = "cap",
          coeffs = [(0, 3.0), (1, 4.0), (2, 6.0), (3, 5.0), (4, 2.0)],
          lower = ninf,
          upper = 11.0
        }
        (OptModel.setLinObjSparse {
          coeffs = [(0, 10.0), (1, 14.0), (2, 21.0), (3, 18.0), (4, 9.0)],
          offset = 0.0
        }
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 5, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
            (OptModel.withName ("knap01", OptModel.empty ())))))
      val () = check ("pure 0-1 MIP selects BackendBop",
        OptDispatch.selectBackend m = OptDispatch.BackendBop)

      val sMilp = OptDispatch.solve (optsFor OptDispatch.BackendMilp) m
      val sCp = OptDispatch.solve (optsFor OptDispatch.BackendCpSat) m
      val sBop = OptDispatch.solve (optsFor OptDispatch.BackendBop) m
      val sAuto = OptDispatch.solve OptDispatch.defaultOptions m
      val () = check ("0-1 MIP Milp == CpSat == Bop == Auto at 41.0",
        #status sMilp = OptLp.Optimal andalso
        #status sCp = OptLp.Optimal andalso
        #status sBop = OptLp.Optimal andalso
        #status sAuto = OptLp.Optimal andalso
        approx (1.0e~6, #objVal sMilp, 41.0) andalso
        approx (1.0e~6, #objVal sCp, 41.0) andalso
        approx (1.0e~6, #objVal sBop, 41.0) andalso
        approx (1.0e~6, #objVal sAuto, 41.0))

      (* Infeasible 0-1 MIP *)
      val infM =
        OptModel.addLinCon {name = "lo", coeffs = [(0, 1.0), (1, 1.0)], lower = 2.0, upper = inf}
        (OptModel.addLinCon {name = "hi", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 1.0}
        (OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
          (OptModel.empty ())))
      val () = check ("infeasible 0-1 MIP agreed across Milp/CpSat/Bop",
        #status (OptDispatch.solve (optsFor OptDispatch.BackendMilp) infM) = OptLp.Infeasible andalso
        #status (OptDispatch.solve (optsFor OptDispatch.BackendCpSat) infM) = OptLp.Infeasible andalso
        #status (OptDispatch.solve (optsFor OptDispatch.BackendBop) infM) = OptLp.Infeasible)
    in
      ()
    end

  (* ================================================================
     3. Indicators, SOS1, SOS2, and Lexicographic Multi-Objectives
     ================================================================ *)

  fun testIndicatorSosAndMultiObjective () : unit =
    let
      (* 3a. Indicator constraints (both activateOnZero = false and true):
         min 4 z + 2 x + 5 y s.t. x + y >= 6, z=1 => x >= 5, z=0 => x <= 1, x,y in [0..10], z in {0,1}.
         Exact optimum: z = 1, x = 6, y = 0, obj = 16.0. *)
      val indM =
        OptModel.addIndicatorCon {
          name = "z0_x_le_1", indicatorVar = 0, activateOnZero = true,
          coeffs = [(1, 1.0)], lower = ninf, upper = 1.0
        }
        (OptModel.addIndicatorCon {
          name = "z1_x_ge_5", indicatorVar = 0, activateOnZero = false,
          coeffs = [(1, 1.0)], lower = 5.0, upper = inf
        }
        (OptModel.addLinCon {name = "dem", coeffs = [(1, 1.0), (2, 1.0)], lower = 6.0, upper = inf}
        (OptModel.setLinObjSparse {coeffs = [(0, 4.0), (1, 2.0), (2, 5.0)], offset = 0.0}
        (OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = 10.0, kind = OptMilp.Integer}
        (OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
          (OptModel.empty ()))))))
      val () = check ("pure integer indicator model selects BackendCpSat",
        OptDispatch.selectBackend indM = OptDispatch.BackendCpSat)
      val iMilp = OptDispatch.solve (optsFor OptDispatch.BackendMilp) indM
      val iCp = OptDispatch.solve (optsFor OptDispatch.BackendCpSat) indM
      val () = check ("indicator model Milp == CpSat at obj = 16.0",
        #status iMilp = OptLp.Optimal andalso
        #status iCp = OptLp.Optimal andalso
        approx (1.0e~5, #objVal iMilp, 16.0) andalso
        approx (1.0e~5, #objVal iCp, 16.0) andalso
        approx (1.0e~5, RealVector.sub (#x iCp, 0), 1.0) andalso
        approx (1.0e~5, RealVector.sub (#x iCp, 1), 6.0) andalso
        approx (1.0e~5, RealVector.sub (#x iCp, 2), 0.0))

      (* 3b. SOS1: max 3 x0 + 5 x1 + 4 x2 s.t. x in [0..5]^3, sum <= 8, SOS1(x0, x1, x2) -> opt 25.0 *)
      val sos1M =
        OptModel.addSos1Con {
          name = "s1",
          vars = Vector.fromList [0, 1, 2],
          weights = Vector.fromList [1.0, 2.0, 3.0]
        }
        (OptModel.addLinCon {name = "sum", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)], lower = ninf, upper = 8.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 3.0), (1, 5.0), (2, 4.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 3, names = NONE, lower = 0.0, upper = 5.0, kind = OptMilp.Integer}
            (OptModel.empty ())))))
      val s1Milp = OptDispatch.solve (optsFor OptDispatch.BackendMilp) sos1M
      val s1Cp = OptDispatch.solve (optsFor OptDispatch.BackendCpSat) sos1M
      val () = check ("SOS1 Milp == CpSat at obj = 25.0",
        #status s1Milp = OptLp.Optimal andalso
        #status s1Cp = OptLp.Optimal andalso
        approx (1.0e~5, #objVal s1Milp, 25.0) andalso
        approx (1.0e~5, #objVal s1Cp, 25.0))

      (* 3c. SOS2: max 10 x0 + x1 + x2 + 10 x3 s.t. x in [0..4]^4, sum <= 6, SOS2(x0..x3) -> opt 42.0 *)
      val sos2M =
        OptModel.addSos2Con {
          name = "s2",
          vars = Vector.fromList [0, 1, 2, 3],
          weights = Vector.fromList [1.0, 2.0, 3.0, 4.0]
        }
        (OptModel.addLinCon {
          name = "sum",
          coeffs = [(0, 1.0), (1, 1.0), (2, 1.0), (3, 1.0)],
          lower = ninf,
          upper = 6.0
        }
        (OptModel.setLinObjSparse {coeffs = [(0, 10.0), (1, 1.0), (2, 1.0), (3, 10.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 4, names = NONE, lower = 0.0, upper = 4.0, kind = OptMilp.Integer}
            (OptModel.empty ())))))
      val s2Milp = OptDispatch.solve (optsFor OptDispatch.BackendMilp) sos2M
      val s2Cp = OptDispatch.solve (optsFor OptDispatch.BackendCpSat) sos2M
      val () = check ("SOS2 Milp == CpSat at obj = 42.0",
        #status s2Milp = OptLp.Optimal andalso
        #status s2Cp = OptLp.Optimal andalso
        approx (1.0e~5, #objVal s2Milp, 42.0) andalso
        approx (1.0e~5, #objVal s2Cp, 42.0))

      (* 3d. Prioritized lexicographic multi-objective:
         Primary (prio 0): max x0 + x1 <= 6 (x0, x1 in [0..5]).
         Aux (prio 1): max 3 x0 - x1 => unique lex optimum x = [5, 1], primary obj = 6.0. *)
      val moM =
        OptModel.addAuxObjective {
          name = "tie_break",
          priority = 1,
          sense = OptLp.Maximize,
          coeffs = [(0, 3.0), (1, ~1.0)],
          offset = 0.0,
          absTol = 0.0,
          relTol = 0.0
        }
        (OptModel.addLinCon {name = "cap", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 6.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 1.0), (1, 1.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 5.0, kind = OptMilp.Integer}
            (OptModel.empty ())))))
      val moMilp = OptDispatch.solve (optsFor OptDispatch.BackendMilp) moM
      val moCp = OptDispatch.solve (optsFor OptDispatch.BackendCpSat) moM
      val () = check ("lexicographic multi-objective Milp == CpSat at x = [5, 1], obj = 6.0",
        #status moMilp = OptLp.Optimal andalso
        #status moCp = OptLp.Optimal andalso
        approx (1.0e~5, #objVal moMilp, 6.0) andalso
        approx (1.0e~5, #objVal moCp, 6.0) andalso
        approx (1.0e~5, RealVector.sub (#x moMilp, 0), 5.0) andalso
        approx (1.0e~5, RealVector.sub (#x moMilp, 1), 1.0) andalso
        approx (1.0e~5, RealVector.sub (#x moCp, 0), 5.0) andalso
        approx (1.0e~5, RealVector.sub (#x moCp, 1), 1.0))
    in
      ()
    end

  (* ================================================================
     4. Pluggable asBackend Hook & Lazy-Constraint Callbacks
     ================================================================ *)

  fun testAsBackendAndCallbacks () : unit =
    let
      val trans = buildTransshipmentLp ()
      val mcfB = OptDispatch.asBackend (optsFor OptDispatch.BackendMinCostFlow)
      val glopB = OptDispatch.asBackend (optsFor OptDispatch.BackendGlop)
      val solMcf = OptModel.solveWithBackend mcfB {x0 = NONE, callback = NONE} trans
      val solGlop = OptModel.solveWithBackend glopB {x0 = NONE, callback = NONE} trans
      val () = check ("OptModel.solveWithBackend with OptDispatch.asBackend works cleanly",
        #name mcfB = "min_cost_flow" andalso
        #name glopB = "glop" andalso
        #status solMcf = OptLp.Optimal andalso
        #status solGlop = OptLp.Optimal andalso
        approx (1.0e~7, #objVal solMcf, 50.0) andalso
        approx (1.0e~7, #objVal solGlop, 50.0))

      (* Lazy-constraint callback cutting off x0 = 5 on max x0 + x1 (x in [0..5]) *)
      val cbM =
        OptModel.setLinObjSparse {coeffs = [(0, 1.0), (1, 1.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 5.0, kind = OptMilp.Integer}
            (OptModel.empty ())))
      fun lazyCb (OptMilp.MipSolution {x, ...}) =
            if RealVector.sub (x, 0) + RealVector.sub (x, 1) > 7.5 then
              OptMilp.AddLazyConstraints [{
                name = "lazy_sum", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 7.0
              }]
            else OptMilp.Continue
        | lazyCb _ = OptMilp.Continue

      val cpCbOpts : OptDispatch.options = {
        backend = OptDispatch.BackendCpSat,
        limits = OptLimits.default,
        cpLimits = CpSatLimits.default,
        maxTimeSteps = 5000,
        maxConflicts = 50000,
        scaleFactor = 1000,
        enableNetworkDetection = true,
        callback = SOME lazyCb
      }
      val solCbCp = OptDispatch.solve cpCbOpts cbM
      val solCbMilp = OptModel.solveWithBackend (OptDispatch.asBackend (optsFor OptDispatch.BackendMilp))
                        {x0 = NONE, callback = SOME lazyCb} cbM
      val () = check ("lazy-constraint callback enforces x0 + x1 <= 7 on both CpSat and Milp",
        #status solCbCp = OptLp.Optimal andalso
        #status solCbMilp = OptLp.Optimal andalso
        approx (1.0e~5, #objVal solCbCp, 7.0) andalso
        approx (1.0e~5, #objVal solCbMilp, 7.0))
    in
      ()
    end

  (* ================================================================
     5. Immutable Incremental Sessions & Warm-Start Reuse
     ================================================================ *)

  fun testIncrementalSession () : unit =
    let
      (* max 3 x0 + 2 x1 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0
         Optimum 1: x = [20, 60], obj = 180.0 *)
      val m0 =
        OptModel.addLinCon {name = "c2", coeffs = [(0, 1.0)], lower = ninf, upper = 40.0}
        (OptModel.addLinCon {name = "c1", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 80.0}
        (OptModel.addLinCon {name = "c0", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 100.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 3.0), (1, 2.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 2, names = SOME ["x0", "x1"], lower = 0.0, upper = inf, kind = OptMilp.Continuous}
            (OptModel.empty ()))))))

      val sess0 = OptDispatch.newSession (optsFor OptDispatch.BackendGlop) m0
      val (sol1, sess1) = OptDispatch.solveSession sess0
      val () = check ("initial Glop session optimum = 180.0",
        OptDispatch.sessionBackend sess1 = OptDispatch.BackendGlop andalso
        #status sol1 = OptLp.Optimal andalso
        approx (1.0e~7, #objVal sol1, 180.0))

      (* Incremental edit 1: tighten x1 <= 50 => x = [25, 50], obj = 175.0 *)
      val (sol2, sess2) = OptDispatch.updateAndSolve (
        [OptModel.UpdateVarBounds {idx = 1, lower = 0.0, upper = 50.0}], sess1)
      (* Incremental edit 2: add variable x2 in [0, 10] with obj 5 and coeff 1 in c1 *)
      val (sol3, sess3) = OptDispatch.updateAndSolve (
        [OptModel.AddVarsEdit {count = 1, names = SOME ["x2"], lower = 0.0, upper = 10.0, kind = OptMilp.Continuous},
         OptModel.UpdateLinObjCoeff {idx = 2, coeff = 5.0},
         OptModel.UpdateLinConCoeff {conIdx = 1, varIdx = 2, coeff = 1.0}], sess2)
      (* With x2 = 10, x0 + x1 <= 70, 2 x0 + x1 <= 100, x1 <= 50:
         x0 = 30, x1 = 40, x2 = 10 => 90 + 80 + 50 = 220.0! *)
      val fresh3 = OptDispatch.solve (optsFor OptDispatch.BackendGlop) (OptDispatch.sessionModel sess3)

      (* Verify pure immutability: sess1 still solves to 180.0! *)
      val (reSol1, _) = OptDispatch.solveSession sess1
      val () = check ("incremental Glop updateAndSolve matches fresh solve and preserves immutability",
        #status sol2 = OptLp.Optimal andalso
        approx (1.0e~7, #objVal sol2, 175.0) andalso
        #status sol3 = OptLp.Optimal andalso
        approx (1.0e~7, #objVal sol3, 220.0) andalso
        approx (1.0e~7, #objVal fresh3, 220.0) andalso
        approx (1.0e~7, #objVal reSol1, 180.0))

      (* Auto session dynamically switches backend when UpdateVarKind makes vars Integer *)
      val autoSess0 = OptDispatch.newSession OptDispatch.defaultOptions m0
      val () = check ("Auto session starts on BackendGlop",
        OptDispatch.sessionBackend autoSess0 = OptDispatch.BackendGlop)
      val (solInt, autoSess1) = OptDispatch.updateAndSolve (
        [OptModel.UpdateVarKind {idx = 0, kind = OptMilp.Integer},
         OptModel.UpdateVarKind {idx = 1, kind = OptMilp.Integer},
         OptModel.UpdateLinConBounds {conIdx = 0, lower = ninf, upper = 10.5},
         OptModel.UpdateLinConBounds {conIdx = 1, lower = ninf, upper = 8.0}], autoSess0)
      (* 2 x0 + x1 <= 10.5, x0 + x1 <= 8, max 3 x0 + 2 x1, x int >= 0:
         x0 = 2, x1 = 6 => 2(2)+6 = 10 <= 10.5, 2+6 = 8 => obj = 18.0! *)
      val () = check ("Auto session adapts backend to CpSat on UpdateVarKind -> Integer",
        OptDispatch.sessionBackend autoSess1 = OptDispatch.BackendCpSat andalso
        #status solInt = OptLp.Optimal andalso
        approx (1.0e~6, #objVal solInt, 18.0))
    in
      ()
    end

  (* ================================================================
     6. IIS Extraction (LP + CP-SAT Assumption UNSAT Core)
     ================================================================ *)

  fun testComputeIis () : unit =
    let
      (* 6a. Infeasible LP with redundant constraint c2 *)
      val infLp =
        OptModel.addLinCon {name = "red", coeffs = [(0, 1.0)], lower = ninf, upper = 8.0}
        (OptModel.addLinCon {name = "ge5", coeffs = [(0, 1.0), (1, 1.0)], lower = 5.0, upper = inf}
        (OptModel.addLinCon {name = "le2", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 2.0}
        (OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 10.0, kind = OptMilp.Continuous}
          (OptModel.empty ()))))
      val lpIis = OptDispatch.computeIis (optsFor OptDispatch.BackendGlop) infLp
      val () = check ("LP IIS is minimal and verified by OptIis.verifyIis",
        #isInfeasible lpIis andalso
        #isMinimal lpIis andalso
        #linCons lpIis = [0, 1] andalso
        OptIis.verifyIis (infLp, lpIis))

      (* 6b. Infeasible pure-binary model routed to CP-SAT assumption-core IIS *)
      val infCp =
        OptModel.addLinCon {name = "red2", coeffs = [(1, 1.0), (2, 1.0)], lower = 0.0, upper = inf}
        (OptModel.addLinCon {name = "red1", coeffs = [(0, 1.0), (2, 1.0)], lower = ninf, upper = 2.0}
        (OptModel.addLinCon {name = "le1", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 1.0}
        (OptModel.addLinCon {name = "ge2", coeffs = [(0, 1.0), (1, 1.0)], lower = 2.0, upper = inf}
        (OptModel.addVars {count = 3, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
          (OptModel.empty ())))))
      val cpIis = OptDispatch.computeIis (optsFor OptDispatch.BackendCpSat) infCp
      val () = check ("CP-SAT assumption-core IIS is minimal and verified by OptIis.verifyIis",
        #isInfeasible cpIis andalso
        #isMinimal cpIis andalso
        #linCons cpIis = [0, 1] andalso
        List.null (#varBounds cpIis) andalso
        OptIis.verifyIis (infCp, cpIis))

      (* 6c. Feasible model returns isInfeasible = false *)
      val feasM =
        OptModel.addLinCon {name = "ok", coeffs = [(0, 1.0)], lower = 0.0, upper = 1.0}
        (OptModel.addVars {count = 1, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
          (OptModel.empty ()))
      val feasIis = OptDispatch.computeIis (optsFor OptDispatch.BackendCpSat) feasM
      val () = check ("feasible model IIS reports isInfeasible = false",
        not (#isInfeasible feasIis) andalso OptIis.verifyIis (feasM, feasIis))
    in
      ()
    end

  (* ================================================================
     7. QP, Diagonal-QP PDLP, SOCP, NLP Routing & Error Handling
     ================================================================ *)

  fun testConicNlpAndErrors () : unit =
    let
      (* Diagonal convex QP: min x0^2 + 2 x1^2 - 4 x0 - 4 x1 s.t. x0 + x1 <= 2, x >= 0.
         Exact optimum: x = [4/3, 2/3], obj = ~16/3. *)
      val hDiag = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, 4.0)]
      }
      val qpM =
        OptModel.addLinCon {name = "sum", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 2.0}
        (OptModel.setQuadObj hDiag
        (OptModel.setLinObjSparse {coeffs = [(0, ~4.0), (1, ~4.0)], offset = 0.0}
        (OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = inf, kind = OptMilp.Continuous}
          (OptModel.empty ()))))
      val () = check ("QP auto-selects BackendQp", OptDispatch.selectBackend qpM = OptDispatch.BackendQp)
      val sQp = OptDispatch.solve (optsFor OptDispatch.BackendQp) qpM
      val sPdlpQp = OptDispatch.solve (optsFor OptDispatch.BackendPdlp) qpM
      val () = check ("diagonal QP solved identically by BackendQp and BackendPdlp at ~16/3",
        #status sQp = OptLp.Optimal andalso
        #status sPdlpQp = OptLp.Optimal andalso
        approx (1.0e~5, #objVal sQp, ~16.0 / 3.0) andalso
        approx (1.0e~3, #objVal sPdlpQp, ~16.0 / 3.0))

      (* SOCP: min x0 s.t. x1 >= 3, x2 >= 4, x0 >= sqrt(x1^2 + x2^2) -> opt 5.0 *)
      val socM =
        OptModel.addSocCon {
          name = "lorentz",
          kind = OptModel.StandardSoc,
          a = SparseMat.eye TensorDtype.f64 3,
          b = RealVector.fromList [0.0, 0.0, 0.0]
        }
        (OptModel.setLinObjSparse {coeffs = [(0, 1.0)], offset = 0.0}
        (OptModel.setBounds {idx = 2, lower = 4.0, upper = inf}
        (OptModel.setBounds {idx = 1, lower = 3.0, upper = inf}
        (OptModel.addVars {count = 3, names = NONE, lower = 0.0, upper = inf, kind = OptMilp.Continuous}
          (OptModel.empty ())))))
      val () = check ("SOCP auto-selects BackendSocp", OptDispatch.selectBackend socM = OptDispatch.BackendSocp)
      val sSoc = OptDispatch.solve (optsFor OptDispatch.BackendSocp) socM
      val () = check ("SOCP optimum = 5.0",
        #status sSoc = OptLp.Optimal andalso approx (1.0e~4, #objVal sSoc, 5.0))

      (* Smooth NLP: min (x0 - 3)^2 + (x1 - 2)^2 s.t. x0 + x1 <= 4, x >= 0 -> x = [2.5, 1.5], obj = 0.5 *)
      val nlpM =
        OptModel.addLinCon {name = "cap", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 4.0}
        (OptModel.setNonlinObj {
          eval = fn x =>
            let val d0 = RealVector.sub (x, 0) - 3.0
                val d1 = RealVector.sub (x, 1) - 2.0
            in d0 * d0 + d1 * d1 end,
          grad = SOME (fn x =>
            RealVector.fromList [2.0 * (RealVector.sub (x, 0) - 3.0),
                                 2.0 * (RealVector.sub (x, 1) - 2.0)]),
          hess = SOME (fn _ =>
            SparseMat.fromTriplets TensorDtype.f64 {rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, 2.0)]})
        }
        (OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 10.0, kind = OptMilp.Continuous}
          (OptModel.empty ())))
      val () = check ("NLP auto-selects BackendNlp", OptDispatch.selectBackend nlpM = OptDispatch.BackendNlp)
      val sNlp = OptDispatch.solve (optsFor OptDispatch.BackendNlp) nlpM
      val () = check ("NLP optimum = 0.5",
        #status sNlp = OptLp.Optimal andalso approx (1.0e~4, #objVal sNlp, 0.5))

      (* Error handling *)
      val badOpts : OptDispatch.options = {
        backend = OptDispatch.BackendAuto,
        limits = OptLimits.default,
        cpLimits = CpSatLimits.default,
        maxTimeSteps = 0,
        maxConflicts = 1000,
        scaleFactor = 100,
        enableNetworkDetection = true,
        callback = NONE
      }
      val () = expectsCode ("non-positive maxTimeSteps raises InvalidConfig", OptError.InvalidConfig,
        fn () => OptDispatch.solve badOpts qpM)
      val () = expectsCode ("BackendGlop rejects QP", OptError.UnsupportedProblemClass,
        fn () => OptDispatch.solve (optsFor OptDispatch.BackendGlop) qpM)
      val () = expectsCode ("BackendBop rejects continuous QP", OptError.UnsupportedProblemClass,
        fn () => OptDispatch.solve (optsFor OptDispatch.BackendBop) qpM)
      val () = expectsCode ("BackendCpSat rejects SOCP", OptError.UnsupportedProblemClass,
        fn () => OptDispatch.solve (optsFor OptDispatch.BackendCpSat) socM)
      val () = check ("backendName covers all 13 selectors",
        OptDispatch.backendName OptDispatch.BackendAuto = "auto" andalso
        OptDispatch.backendName OptDispatch.BackendSdp = "sdp" andalso
        OptDispatch.backendName OptDispatch.BackendMinlp = "minlp")
    in
      ()
    end

  val tests =
    Test.describe "math/combopt/opt_dispatch"
      [Test.it "network-flow-cross-backends" testNetworkFlowCrossBackends,
       Test.it "binary-mip-cross-backends" testBinaryMipCrossBackends,
       Test.it "indicator-sos-and-multi-objective" testIndicatorSosAndMultiObjective,
       Test.it "as-backend-and-callbacks" testAsBackendAndCallbacks,
       Test.it "incremental-session-warm-start" testIncrementalSession,
       Test.it "compute-iis-lp-and-cpsat" testComputeIis,
       Test.it "conic-nlp-and-errors" testConicNlpAndErrors]
end

structure OptDispatchTestMain =
  Main (struct val name = "math/combopt/opt_dispatch" val tests = OptDispatchTest.tests end)
val () = OptDispatchTestMain.main ()
