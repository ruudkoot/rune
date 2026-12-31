(* libraries: test/unit math/opt math/opt/io compat/ortools/lp *)
(* End-to-end compatibility test suite for Pillar 1 Milestone P1.M4
   (`lib/compat/ortools/lp`: `OrToolsGlop` and `OrToolsPdlp`):
   - `OrToolsGlop`: immutable handle-passing `LinearProgram`, primal/dual/auto
     simplex, wide-LP sifting, warm-start basis reuse, block decomposition,
     infeasible/unbounded certificates, `.lp` text & `MPModelProto`/`GlopParameters`/
     `MPSolutionResponse` wire round-trips.
   - `OrToolsPdlp`: immutable handle-passing `QuadraticProgram`, LP and diagonal
     convex/concave QP, L2/LInf/LInfComponentwise norms, AdaptiveLinesearch/
     MalitskyPock/ConstantStep, warm-start, Farkas & recession rays, and
     `PrimalDualHybridGradientParams`/`MPModelProto` wire round-trips. *)
structure OrToolsLpCompatTest =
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

  fun glopOpts (m : OrToolsGlop.method) : OrToolsGlop.params = {
    method = m,
    presolve = true,
    scale = true,
    crossover = false,
    tolFeas = 1.0e~9,
    tolOpt = 1.0e~9,
    tolGap = 1.0e~9,
    maxIter = 5000,
    refactorFreq = 40,
    limits = OptLimits.default
  }

  (* ================================================================
     1. OrToolsGlop: Immutable Builder, Primal/Dual/Auto & Overwrite
     ================================================================ *)

  fun testGlopPrimalDualAndBuilder () : unit =
    let
      (* max 3 x0 + 2 x1 + 5 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0
         Exact optimum: x = [20, 60], obj = 185.0 *)
      val lp0 = OrToolsGlop.withName ("prod", OrToolsGlop.empty ())
      val (x0, lp1) = OrToolsGlop.addVariable {name = "x0", lower = 0.0, upper = inf} lp0
      val (x1, lp2) = OrToolsGlop.addVariable {name = "x1", lower = 0.0, upper = inf} lp1
      val (r0, lp3) = OrToolsGlop.addConstraint {name = "wood", lower = ninf, upper = 100.0} lp2
      val (r1, lp4) = OrToolsGlop.addConstraint {name = "labor", lower = ninf, upper = 80.0} lp3
      val (r2, lp5) = OrToolsGlop.addConstraint {name = "cap", lower = ninf, upper = 40.0} lp4
      val lp6 = OrToolsGlop.setCoefficient {row = r0, col = x0, coeff = 999.0} lp5
      (* Verify setCoefficient overwrites prior value rather than summing *)
      val lp7 = OrToolsGlop.setCoefficient {row = r0, col = x0, coeff = 2.0} lp6
      val lp8 = OrToolsGlop.setCoefficient {row = r0, col = x1, coeff = 1.0} lp7
      val lp9 = OrToolsGlop.setCoefficient {row = r1, col = x0, coeff = 1.0} lp8
      val lp10 = OrToolsGlop.setCoefficient {row = r1, col = x1, coeff = 1.0} lp9
      val lp11 = OrToolsGlop.setCoefficient {row = r2, col = x0, coeff = 1.0} lp10
      val lp12 = OrToolsGlop.setCoefficient {row = r2, col = x1, coeff = 5.0} lp11
      (* Setting coeff to 0.0 removes the entry *)
      val lp13 = OrToolsGlop.setCoefficient {row = r2, col = x1, coeff = 0.0} lp12
      val lp14 = OrToolsGlop.setObjectiveCoefficient {col = x0, coeff = 3.0} lp13
      val lp15 = OrToolsGlop.setObjectiveCoefficient {col = x1, coeff = 2.0} lp14
      val lp16 = OrToolsGlop.setObjectiveOffset 5.0 lp15
      val lp = OrToolsGlop.setMaximization true lp16

      (* Immutability check: lp0 still empty *)
      val () = check ("OrToolsGlop handle is pure immutable",
        OrToolsGlop.numVariables lp0 = 0 andalso
        OrToolsGlop.numConstraints lp0 = 0 andalso
        OrToolsGlop.numVariables lp = 2 andalso
        OrToolsGlop.numConstraints lp = 3)

      val sAuto = OrToolsGlop.solve lp
      val sPr = OrToolsGlop.solveWithParams (glopOpts OrToolsGlop.PrimalSimplex) lp
      val sDu = OrToolsGlop.solveWithParams (glopOpts OrToolsGlop.DualSimplex) lp
      val () = check ("OrToolsGlop Auto/Primal/Dual agree at obj = 185.0, x = [20, 60]",
        #status sAuto = OrToolsGlop.Optimal andalso
        #status sPr = OrToolsGlop.Optimal andalso
        #status sDu = OrToolsGlop.Optimal andalso
        approx (1.0e~7, #objVal sAuto, 185.0) andalso
        approx (1.0e~7, #objVal sPr, 185.0) andalso
        approx (1.0e~7, #objVal sDu, 185.0) andalso
        approx (1.0e~7, RealVector.sub (#x sPr, x0), 20.0) andalso
        approx (1.0e~7, RealVector.sub (#x sPr, x1), 60.0) andalso
        #primalRes sPr < 1.0e~8 andalso #dualRes sPr < 1.0e~8)

      (* Bounds update via setVariableBounds & setConstraintBounds *)
      val lpTight = OrToolsGlop.setVariableBounds {col = x1, lower = 0.0, upper = 50.0} lp
      val sTight = OrToolsGlop.solve lpTight
      (* x1 <= 50, 2 x0 + 50 <= 100 => x0 = 25, x1 = 50 => obj = 75 + 100 + 5 = 180.0 *)
      val () = check ("OrToolsGlop setVariableBounds updates immutable copy cleanly",
        #status sTight = OrToolsGlop.Optimal andalso
        approx (1.0e~7, #objVal sTight, 180.0) andalso
        approx (1.0e~7, #objVal (OrToolsGlop.solve lp), 185.0))
    in
      ()
    end

  (* ================================================================
     2. OrToolsGlop: Sifting, Warm-Start, Decomposition, Infeasible/Unbounded
     ================================================================ *)

  fun testGlopSiftingWarmDecompAndRays () : unit =
    let
      (* Wide LP (m = 10, n = 150) for Glop Sifting *)
      val m = 10
      val n = 150
      fun addVars (j, acc) =
        if j >= n then acc
        else
          let
            val (col, acc1) = OrToolsGlop.addVariable {name = "", lower = 0.0, upper = 4.0} acc
            val cj = Real.fromInt (((j * 31 + 7) mod 61) - 30) * 0.25
            val acc2 = OrToolsGlop.setObjectiveCoefficient {col = col, coeff = cj} acc1
          in addVars (j + 1, acc2) end
      fun addRows (i, acc) =
        if i >= m then acc
        else
          let val (_, acc1) = OrToolsGlop.addConstraint {name = "", lower = ninf, upper = 15.0 + Real.fromInt (i * 2)} acc
          in addRows (i + 1, acc1) end
      fun addEntries (j, acc) =
        if j >= n then acc
        else
          let
            val r1 = (j * 3 + 1) mod m
            val r2 = (j * 7 + 4) mod m
            val a1 = OrToolsGlop.setCoefficient {row = r1, col = j, coeff = 0.5 + Real.fromInt (j mod 5) * 0.2} acc
            val a2 = if r2 <> r1 then
                       OrToolsGlop.setCoefficient {row = r2, col = j, coeff = 0.3 + Real.fromInt (j mod 4) * 0.15} a1
                     else a1
          in addEntries (j + 1, a2) end
      val wideLp = addEntries (0, addRows (0, addVars (0, OrToolsGlop.empty ())))
      val sSift = OrToolsGlop.solveWithParams (glopOpts OrToolsGlop.Sifting) wideLp
      val sDual = OrToolsGlop.solveWithParams (glopOpts OrToolsGlop.DualSimplex) wideLp
      val () = check ("OrToolsGlop Sifting matches DualSimplex on 10x150 wide LP",
        #status sSift = OrToolsGlop.Optimal andalso
        #status sDual = OrToolsGlop.Optimal andalso
        approx (1.0e~6, #objVal sSift, #objVal sDual))

      (* Warm-start basis reuse on perturbed RHS *)
      val noPreDual : OrToolsGlop.params = {
        method = OrToolsGlop.DualSimplex, presolve = false, scale = true, crossover = false,
        tolFeas = 1.0e~9, tolOpt = 1.0e~9, tolGap = 1.0e~9, maxIter = 5000, refactorFreq = 40,
        limits = OptLimits.default
      }
      val sBase = OrToolsGlop.solveWithParams noPreDual wideLp
      val wb : OrToolsGlop.warm_basis = {colStatus = #colStatus sBase, rowStatus = #rowStatus sBase}
      val widePert = OrToolsGlop.setConstraintBounds {row = 0, lower = ninf, upper = 14.5} wideLp
      val sCold = OrToolsGlop.solveWithParams noPreDual widePert
      val sWarm = OrToolsGlop.solveWarmStart noPreDual (SOME wb) widePert
      val sWarmNone = OrToolsGlop.solveWarmStart noPreDual NONE widePert
      val () = check ("OrToolsGlop solveWarmStart optimal, matches cold & reduces iterations",
        #status sWarm = OrToolsGlop.Optimal andalso
        approx (1.0e~6, #objVal sWarm, #objVal sCold) andalso
        approx (1.0e~6, #objVal sWarmNone, #objVal sCold) andalso
        #iterations sWarm <= #iterations sCold)

      (* Block decomposition: 2 disjoint blocks + 1 isolated variable *)
      val d0 = OrToolsGlop.setMaximization true (OrToolsGlop.withName ("blocks", OrToolsGlop.empty ()))
      val (u0, d1) = OrToolsGlop.addVariable {name = "u0", lower = 0.0, upper = inf} d0
      val (u1, d2) = OrToolsGlop.addVariable {name = "u1", lower = 0.0, upper = inf} d1
      val (v0, d3) = OrToolsGlop.addVariable {name = "v0", lower = 0.0, upper = inf} d2
      val (v1, d4) = OrToolsGlop.addVariable {name = "v1", lower = 0.0, upper = inf} d3
      val (w0, d5) = OrToolsGlop.addVariable {name = "w0", lower = 0.0, upper = 3.0} d4
      val (c0, d6) = OrToolsGlop.addConstraint {name = "b0", lower = ninf, upper = 10.0} d5
      val (c1, d7) = OrToolsGlop.addConstraint {name = "b1", lower = ninf, upper = 6.0} d6
      val dLp =
        OrToolsGlop.setObjectiveCoefficient {col = w0, coeff = 5.0}
        (OrToolsGlop.setObjectiveCoefficient {col = v1, coeff = 4.0}
        (OrToolsGlop.setObjectiveCoefficient {col = v0, coeff = 1.0}
        (OrToolsGlop.setObjectiveCoefficient {col = u1, coeff = 2.0}
        (OrToolsGlop.setObjectiveCoefficient {col = u0, coeff = 3.0}
        (OrToolsGlop.setCoefficient {row = c1, col = v1, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = c1, col = v0, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = c0, col = u1, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = c0, col = u0, coeff = 1.0} d7))))))))
      val {blocks} = OrToolsGlop.decompose dLp
      val sDecomp = OrToolsGlop.solveDecomposed OrToolsGlop.defaultParams dLp
      val sMono = OrToolsGlop.solve dLp
      (* Block 0: max 3 u0 + 2 u1 s.t. u0+u1<=10 => 30; Block 1: max v0 + 4 v1 s.t. v0+v1<=6 => 24; w0=3 => 15; total=69 *)
      val () = check ("OrToolsGlop decompose finds 3 blocks & solveDecomposed = 69.0",
        List.length blocks = 3 andalso
        #status sDecomp = OrToolsGlop.Optimal andalso
        approx (1.0e~7, #objVal sDecomp, 69.0) andalso
        approx (1.0e~7, #objVal sDecomp, #objVal sMono))

      (* Infeasible LP *)
      val (ix, i1) = OrToolsGlop.addVariable {name = "x", lower = 0.0, upper = inf} (OrToolsGlop.empty ())
      val (ir0, i2) = OrToolsGlop.addConstraint {name = "lo", lower = 5.0, upper = inf} i1
      val (ir1, i3) = OrToolsGlop.addConstraint {name = "hi", lower = ninf, upper = 2.0} i2
      val infLp =
        OrToolsGlop.setObjectiveCoefficient {col = ix, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = ir1, col = ix, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = ir0, col = ix, coeff = 1.0} i3))
      val sInf = OrToolsGlop.solveWithParams (glopOpts OrToolsGlop.DualSimplex) infLp
      val () = check ("OrToolsGlop detects Infeasible + Farkas ray",
        #status sInf = OrToolsGlop.Infeasible andalso isSome (#infeasibleRay sInf))

      (* Unbounded LP *)
      val (ux, u1b) = OrToolsGlop.addVariable {name = "x", lower = 0.0, upper = inf} (OrToolsGlop.empty ())
      val (uy, u2b) = OrToolsGlop.addVariable {name = "y", lower = 0.0, upper = inf} u1b
      val (ur0, u3b) = OrToolsGlop.addConstraint {name = "c", lower = ninf, upper = 2.0} u2b
      val unbLp =
        OrToolsGlop.setObjectiveCoefficient {col = uy, coeff = ~2.0}
        (OrToolsGlop.setObjectiveCoefficient {col = ux, coeff = ~1.0}
        (OrToolsGlop.setCoefficient {row = ur0, col = uy, coeff = ~1.0}
        (OrToolsGlop.setCoefficient {row = ur0, col = ux, coeff = 1.0} u3b)))
      val sUnb = OrToolsGlop.solveWithParams (glopOpts OrToolsGlop.PrimalSimplex) unbLp
      val () = check ("OrToolsGlop detects Unbounded + recession ray",
        #status sUnb = OrToolsGlop.Unbounded andalso isSome (#unboundedRay sUnb))
    in
      ()
    end

  (* ================================================================
     3. OrToolsGlop: .lp Text, MPModelProto, Params & Solution Codecs
     ================================================================ *)

  fun testGlopCodecs () : unit =
    let
      val lp0 = OrToolsGlop.setMaximization true (OrToolsGlop.withName ("codec_lp", OrToolsGlop.empty ()))
      val (x0, lp1) = OrToolsGlop.addVariable {name = "a", lower = 0.0, upper = 10.0} lp0
      val (x1, lp2) = OrToolsGlop.addVariable {name = "b", lower = ~2.0, upper = 8.0} lp1
      val (r0, lp3) = OrToolsGlop.addConstraint {name = "sum", lower = 1.0, upper = 9.0} lp2
      val lp =
        OrToolsGlop.setObjectiveOffset 3.0
        (OrToolsGlop.setObjectiveCoefficient {col = x1, coeff = 4.0}
        (OrToolsGlop.setObjectiveCoefficient {col = x0, coeff = 2.0}
        (OrToolsGlop.setCoefficient {row = r0, col = x1, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = r0, col = x0, coeff = 1.0} lp3))))
      val sRef = OrToolsGlop.solve lp

      (* .lp text round-trip *)
      val lpText = OrToolsGlop.toLpString lp
      val lpFromText = OrToolsGlop.fromLpString OptLimits.default lpText
      val sText = OrToolsGlop.solve lpFromText
      val () = check ("OrToolsGlop toLpString/fromLpString round-trip solves identically",
        #status sText = OrToolsGlop.Optimal andalso approx (1.0e~7, #objVal sText, #objVal sRef))

      (* MPModelProto round-trip *)
      val pbBytes = OrToolsGlop.toMpModelProto lp
      val lpFromPb = OrToolsGlop.fromMpModelProto OptLimits.default pbBytes
      val sPb = OrToolsGlop.solve lpFromPb
      val () = check ("OrToolsGlop toMpModelProto/fromMpModelProto round-trip solves identically",
        #status sPb = OrToolsGlop.Optimal andalso approx (1.0e~7, #objVal sPb, #objVal sRef))

      (* GlopParameters & MPSolutionResponse round-trips *)
      val pIn = glopOpts OrToolsGlop.Sifting
      val pOut = OrToolsGlop.decodeParams OptLimits.default (OrToolsGlop.encodeParams pIn)
      val () = check ("OrToolsGlop encodeParams/decodeParams preserves method & tolerances",
        #method pOut = OrToolsGlop.Sifting andalso
        approx (1.0e~15, #tolFeas pOut, #tolFeas pIn) andalso
        #maxIter pOut = #maxIter pIn)

      val sDec = OrToolsGlop.decodeSolution OptLimits.default (OrToolsGlop.encodeSolution sRef)
      val () = check ("OrToolsGlop encodeSolution/decodeSolution preserves status, objVal & x",
        #status sDec = OrToolsGlop.Optimal andalso
        approx (1.0e~12, #objVal sDec, #objVal sRef) andalso
        RealVector.length (#x sDec) = 2 andalso
        approx (1.0e~12, RealVector.sub (#x sDec, 0), RealVector.sub (#x sRef, 0)))
    in
      ()
    end

  (* ================================================================
     4. OrToolsPdlp: LP, Diagonal QP, Norms, Rays & Params Round-Trip
     ================================================================ *)

  fun testPdlpFacade () : unit =
    let
      (* LP: max 3 x0 + 2 x1 + 5 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0 => 185.0 *)
      val lp0 = OrToolsPdlp.setMaximization true (OrToolsPdlp.withName ("pdlp_lp", OrToolsPdlp.empty ()))
      val (x0, lp1) = OrToolsPdlp.addVariable {name = "x0", lower = 0.0, upper = inf} lp0
      val (x1, lp2) = OrToolsPdlp.addVariable {name = "x1", lower = 0.0, upper = inf} lp1
      val (r0, lp3) = OrToolsPdlp.addConstraint {name = "r0", lower = ninf, upper = 100.0} lp2
      val (r1, lp4) = OrToolsPdlp.addConstraint {name = "r1", lower = ninf, upper = 80.0} lp3
      val (r2, lp5) = OrToolsPdlp.addConstraint {name = "r2", lower = ninf, upper = 40.0} lp4
      val pdlpLp =
        OrToolsPdlp.setObjectiveOffset 5.0
        (OrToolsPdlp.setObjectiveCoefficient {col = x1, coeff = 2.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = x0, coeff = 3.0}
        (OrToolsPdlp.setCoefficient {row = r2, col = x0, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = r1, col = x1, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = r1, col = x0, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = r0, col = x1, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = r0, col = x0, coeff = 2.0} lp5)))))))

      fun withNorm (n : OrToolsPdlp.optimality_norm, sr : OrToolsPdlp.step_rule) : OrToolsPdlp.params =
        let val d = OrToolsPdlp.defaultParams
        in {
          norm = n, epsPrimalAbs = #epsPrimalAbs d, epsPrimalRel = #epsPrimalRel d,
          epsDualAbs = #epsDualAbs d, epsDualRel = #epsDualRel d,
          epsGapAbs = #epsGapAbs d, epsGapRel = #epsGapRel d,
          epsPrimalInfeas = #epsPrimalInfeas d, epsDualInfeas = #epsDualInfeas d,
          stepRule = sr, restartScheme = #restartScheme d,
          ruizIters = #ruizIters d, usePockChambolle = #usePockChambolle d,
          pockChambolleAlpha = #pockChambolleAlpha d, halpernWeight = #halpernWeight d,
          maxIter = #maxIter d, maxKktPasses = #maxKktPasses d, checkInterval = #checkInterval d,
          limits = #limits d
        } end

      val sL2 = OrToolsPdlp.solve pdlpLp
      val sLInf = OrToolsPdlp.primalDualHybridGradient (withNorm (OrToolsPdlp.LInf, OrToolsPdlp.MalitskyPock)) pdlpLp
      val sComp = OrToolsPdlp.primalDualHybridGradient (withNorm (OrToolsPdlp.LInfComponentwise, OrToolsPdlp.ConstantStep)) pdlpLp
      val () = check ("OrToolsPdlp LP optimal across L2, LInf (MalitskyPock), and LInfComponentwise (ConstantStep)",
        #status sL2 = OrToolsPdlp.Optimal andalso approx (1.0e~2, #objVal sL2, 185.0) andalso
        #status sLInf = OrToolsPdlp.Optimal andalso approx (1.0e~2, #objVal sLInf, 185.0) andalso
        #status sComp = OrToolsPdlp.Optimal andalso approx (1.0e~2, #objVal sComp, 185.0))

      (* Diagonal convex QP:
         Min 0.5*(2 x0^2 + 4 x1^2 + 6 x2^2) - 6 x0 - 10 x1 + 5 x2
         s.t. x0 + x1 + x2 = 3, x0 + 2 x1 <= 4, 0 <= x <= 5
         Exact analytical optimum: x = [2, 1, 0], obj = -16.0 *)
      val q0 = OrToolsPdlp.withName ("diag_qp", OrToolsPdlp.empty ())
      val (qx0, q1) = OrToolsPdlp.addVariable {name = "x0", lower = 0.0, upper = 5.0} q0
      val (qx1, q2) = OrToolsPdlp.addVariable {name = "x1", lower = 0.0, upper = 5.0} q1
      val (qx2, q3) = OrToolsPdlp.addVariable {name = "x2", lower = 0.0, upper = 5.0} q2
      val (qr0, q4) = OrToolsPdlp.addConstraint {name = "eq", lower = 3.0, upper = 3.0} q3
      val (qr1, q5) = OrToolsPdlp.addConstraint {name = "ub", lower = ninf, upper = 4.0} q4
      val diagQp =
        OrToolsPdlp.setObjectiveDiagonalQuad {col = qx2, coeff = 6.0}
        (OrToolsPdlp.setObjectiveDiagonalQuad {col = qx1, coeff = 4.0}
        (OrToolsPdlp.setObjectiveDiagonalQuad {col = qx0, coeff = 2.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = qx2, coeff = 5.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = qx1, coeff = ~10.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = qx0, coeff = ~6.0}
        (OrToolsPdlp.setCoefficient {row = qr1, col = qx1, coeff = 2.0}
        (OrToolsPdlp.setCoefficient {row = qr1, col = qx0, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = qr0, col = qx2, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = qr0, col = qx1, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = qr0, col = qx0, coeff = 1.0} q5))))))))))
      val sQp = OrToolsPdlp.solve diagQp
      val () = check ("OrToolsPdlp diagonal convex QP solves to obj = -16.0, x = [2, 1, 0]",
        #status sQp = OrToolsPdlp.Optimal andalso
        approx (1.0e~3, #objVal sQp, ~16.0) andalso
        approx (1.0e~3, RealVector.sub (#x sQp, 0), 2.0) andalso
        approx (1.0e~3, RealVector.sub (#x sQp, 1), 1.0) andalso
        approx (1.0e~3, RealVector.sub (#x sQp, 2), 0.0))

      (* Warm-start at exact optimum terminates in 0 iterations *)
      val sWarm = OrToolsPdlp.primalDualHybridGradientFromStart OrToolsPdlp.defaultParams
                    {x0 = RealVector.fromList [2.0, 1.0, 0.0],
                     y0 = RealVector.fromList [2.0, ~4.0]} diagQp
      val () = check ("OrToolsPdlp warm-start at optimum terminates in 0 iterations",
        #status sWarm = OrToolsPdlp.Optimal andalso #iterations sWarm = 0)

      (* MPModelProto round-trip on diagonal QP *)
      val qpPb = OrToolsPdlp.toMpModelProto diagQp
      val diagQpRt = OrToolsPdlp.fromMpModelProto OptLimits.default qpPb
      val sQpRt = OrToolsPdlp.solve diagQpRt
      val () = check ("OrToolsPdlp diagonal QP MPModelProto round-trip solves to -16.0",
        #status sQpRt = OrToolsPdlp.Optimal andalso approx (1.0e~3, #objVal sQpRt, ~16.0))

      (* Params encode/decode round-trip & live solve *)
      val pCustom = withNorm (OrToolsPdlp.LInf, OrToolsPdlp.AdaptiveLinesearch)
      val pRt = OrToolsPdlp.decodeParams OptLimits.default (OrToolsPdlp.encodeParams pCustom)
      val sRtP = OrToolsPdlp.primalDualHybridGradient pRt diagQp
      val () = check ("OrToolsPdlp encodeParams/decodeParams round-trip solves QP cleanly",
        #norm pRt = OrToolsPdlp.LInf andalso
        #status sRtP = OrToolsPdlp.Optimal andalso approx (1.0e~3, #objVal sRtP, ~16.0))

      (* Primal infeasible LP -> Farkas dual ray *)
      val (ix0, pi1) = OrToolsPdlp.addVariable {name = "x", lower = 0.0, upper = inf} (OrToolsPdlp.empty ())
      val (ir0, pi2) = OrToolsPdlp.addConstraint {name = "lo", lower = 6.0, upper = inf} pi1
      val (ir1, pi3) = OrToolsPdlp.addConstraint {name = "hi", lower = ninf, upper = 2.0} pi2
      val infQp =
        OrToolsPdlp.setObjectiveCoefficient {col = ix0, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = ir1, col = ix0, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = ir0, col = ix0, coeff = 1.0} pi3))
      val sInf = OrToolsPdlp.solve infQp
      val () = check ("OrToolsPdlp detects Infeasible + Farkas dual ray",
        #status sInf = OrToolsPdlp.Infeasible andalso isSome (#infeasibleRay sInf))

      (* Unbounded LP -> recession ray *)
      val (ux0, pu1) = OrToolsPdlp.addVariable {name = "x", lower = 0.0, upper = inf} (OrToolsPdlp.empty ())
      val (ux1, pu2) = OrToolsPdlp.addVariable {name = "y", lower = 0.0, upper = inf} pu1
      val (ur0, pu3) = OrToolsPdlp.addConstraint {name = "c", lower = ninf, upper = 1.0} pu2
      val unbQp =
        OrToolsPdlp.setObjectiveCoefficient {col = ux1, coeff = ~2.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = ux0, coeff = ~1.0}
        (OrToolsPdlp.setCoefficient {row = ur0, col = ux1, coeff = ~1.0}
        (OrToolsPdlp.setCoefficient {row = ur0, col = ux0, coeff = 1.0} pu3)))
      val sUnb = OrToolsPdlp.solve unbQp
      val () = check ("OrToolsPdlp detects Unbounded + primal recession ray",
        #status sUnb = OrToolsPdlp.Unbounded andalso isSome (#unboundedRay sUnb))

      (* Non-diagonal QP rejected cleanly with UnsupportedProblemClass *)
      val nonDiagModel = OptCodec.parseLp OptLimits.default (String.concatWith "\n" [
        "Minimize",
        "  obj: [ 2 x ^ 2 + 2 x * y + 2 y ^ 2 ] / 2",
        "End"
      ])
      val () = expectsCode ("OrToolsPdlp rejects off-diagonal QP", OptError.UnsupportedProblemClass,
        fn () => OrToolsPdlp.fromOptModel nonDiagModel)
      val () = expectsCode ("OrToolsGlop rejects QP model", OptError.UnsupportedProblemClass,
        fn () => OrToolsGlop.fromOptModel nonDiagModel)
    in
      ()
    end

  val tests =
    Test.describe "compat/ortools/lp"
      [Test.it "ortools-glop-primal-dual-builder" testGlopPrimalDualAndBuilder,
       Test.it "ortools-glop-sifting-warm-decomp-rays" testGlopSiftingWarmDecompAndRays,
       Test.it "ortools-glop-lp-proto-codecs" testGlopCodecs,
       Test.it "ortools-pdlp-lp-qp-norms-rays-params" testPdlpFacade]
end

structure OrToolsLpCompatTestMain =
  Main (struct val name = "compat/ortools/lp" val tests = OrToolsLpCompatTest.tests end)
val () = OrToolsLpCompatTestMain.main ()
