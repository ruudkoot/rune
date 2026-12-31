(* libraries: test/unit collections random fd math/cpsat math/cpsat/io *)
(* Comprehensive unit test suite for `lib/math/cpsat` and `lib/math/cpsat/io`:
   1. Immutable `CpModel` construction, negative literal/var refs, and `CpModelChecker` validation/checking.
   2. LCG Boolean, XOR, AMO/EO, linear (with holes & GCD), half-reification, and arithmetic (`int_prod`, `int_div`, `int_mod`, `lin_max`).
   3. Exact `IntObjective` (minimize/maximize/target domain/callback) and `FloatObjective` optimization.
   4. `CpPresolve` on-vs-off parity, affine substitution, 2-SAT SCC collapsing, domination, probing, and `postsolve` reconstruction.
   5. `GraphIso.canonicalNauty` symmetry detection, orbitopes, and lex-leader breaking (pigeonhole, graph coloring).
   6. LP relaxation and MIR/CG/Zero-Half/Knapsack-Cover cuts on integer knapsack and MIP instances.
   7. Assumptions and verified UNSAT core extraction (`sufficientAssumptions`).
   8. Solution enumeration (`enumerateAllSolutions`, `DecisionStrategy` branching, solution hints).
   9. `CpSatProto` / `CpSatIo` binary `.pb` & `.pb.gz` round-trip, `CpSatPretty`, and `CpSatLimits.strict` bombs. *)
structure CpSatCoreTests =
struct
  structure M = CpModel
  structure C = CpModelChecker
  structure P = CpPresolve
  structure S = CpSolver
  structure E = CpSatError
  structure L = CpSatLimits

  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0
  val z1 = ii 1

  fun iv (a : int, b : int) : FdDomain.t =
    FdDomain.interval (FdDomain.Finite (ii a), FdDomain.Finite (ii b))

  fun eqD (a : int) : FdDomain.t = FdDomain.singleton (ii a)
  fun leD (a : int) : FdDomain.t = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (ii a))
  fun geD (a : int) : FdDomain.t = FdDomain.interval (FdDomain.Finite (ii a), FdDomain.PosInf)

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun raisesCode (want : E.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle E.Error {code, ...} => code = want

  val noPresolveOpts : S.options = {
    presolve = false,
    symmetry = false,
    probing = false,
    useLp = false,
    useCuts = false,
    maxCutRounds = 0,
    searchBranching = S.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w42,
    limits = L.strict
  }

  val fullOpts : S.options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = S.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w42,
    limits = L.strict
  }

  (* ---- 1. Immutable CpModel & CpModelChecker ---- *)

  fun testModelAndChecker () =
    let
      (* Immutability check: two branches from one base model stay independent *)
      val m0 = M.withName ("base", M.empty ())
      val (x, m1) = M.addIntVar {name = "x", min = ii 0, max = ii 10} m0
      val (y, m2) = M.addIntVar {name = "y", min = ii 0, max = ii 10} m1
      val (_, branchA) = M.addLinear {vars = [x, y], coeffs = [ii 1, ii 1], domain = eqD 5} m2
      val (_, branchB) = M.addLinear {vars = [x, y], coeffs = [ii 1, ii 1], domain = eqD 15} m2
      val () = check ("immutable base unchanged", M.numConstraints m2 = 0)
      val () = check ("branchA has 1 constraint", M.numConstraints branchA = 1)
      val () = check ("branchB has 1 constraint", M.numConstraints branchB = 1)
      val () = check ("branchA valid", C.validateModel branchA = NONE)
      val () = check ("branchA checker accepts (2,3)", C.checkSolution (branchA, Vector.fromList [ii 2, ii 3]) = NONE)
      val () = check ("branchA checker rejects (7,8)", isSome (C.checkSolution (branchA, Vector.fromList [ii 7, ii 8])))
      val () = check ("branchB checker accepts (7,8)", C.checkSolution (branchB, Vector.fromList [ii 7, ii 8]) = NONE)

      (* Validation error checks *)
      val (_, badEmpty) = M.addVar {name = "e", domain = FdDomain.empty} (M.empty ())
      val () = check ("validate rejects empty domain", isSome (C.validateModel badEmpty))

      val (dv0, dm0) = M.addIntVar {name = "a", min = ii ~5, max = ii 5} (M.empty ())
      val (dv1, dm1) = M.addIntVar {name = "b", min = ii ~2, max = ii 2} dm0
      val (dv2, dm2) = M.addIntVar {name = "t", min = ii ~5, max = ii 5} dm1
      val (_, badDiv) = M.addIntDiv {target = M.varExpr dv2, exprs = Vector.fromList [M.varExpr dv0, M.varExpr dv1]} dm2
      val () = check ("validate rejects int_div with 0 in divisor", isSome (C.validateModel badDiv))

      val (_, badMod) = M.addIntMod {target = M.varExpr dv2, exprs = Vector.fromList [M.varExpr dv0, M.varExpr dv1]} dm2
      val () = check ("validate rejects int_mod with non-positive divisor", isSome (C.validateModel badMod))

      val (nv0, nm0) = M.addIntVar {name = "nonbool", min = ii 0, max = ii 3} (M.empty ())
      val (_, badBool) = M.addBoolOr [nv0] nm0
      val () = check ("validate rejects non-boolean literal", isSome (C.validateModel badBool))

      val (_, badDum) = M.addConstraintWith {name = "d", enforcementLiterals = [], kind = M.Dummy (Vector.fromList [nv0])} nm0
      val () = check ("validate rejects dummy constraint", isSome (C.validateModel badDum))

      (* NoOverlap2D zero-size corner cases per cp_model.proto *)
      val q0 = M.empty ()
      val (sx1, q1) = M.addIntVar {name = "sx1", min = ii 0, max = ii 10} q0
      val (ex1, q2) = M.addIntVar {name = "ex1", min = ii 0, max = ii 10} q1
      val (sy1, q3) = M.addIntVar {name = "sy1", min = ii 0, max = ii 10} q2
      val (ey1, q4) = M.addIntVar {name = "ey1", min = ii 0, max = ii 10} q3
      val (sx2, q5) = M.addIntVar {name = "sx2", min = ii 0, max = ii 10} q4
      val (ex2, q6) = M.addIntVar {name = "ex2", min = ii 0, max = ii 10} q5
      val (sy2, q7) = M.addIntVar {name = "sy2", min = ii 0, max = ii 10} q6
      val (ey2, q8) = M.addIntVar {name = "ey2", min = ii 0, max = ii 10} q7
      val (ix1, q9) = M.addInterval {name = "ix1", enforcementLiterals = [],
        start = M.varExpr sx1, size = M.addExpr (M.varExpr ex1, M.negExpr (M.varExpr sx1)), endExpr = M.varExpr ex1} q8
      val (iy1, q10) = M.addInterval {name = "iy1", enforcementLiterals = [],
        start = M.varExpr sy1, size = M.addExpr (M.varExpr ey1, M.negExpr (M.varExpr sy1)), endExpr = M.varExpr ey1} q9
      val (ix2, q11) = M.addInterval {name = "ix2", enforcementLiterals = [],
        start = M.varExpr sx2, size = M.addExpr (M.varExpr ex2, M.negExpr (M.varExpr sx2)), endExpr = M.varExpr ex2} q10
      val (iy2, q12) = M.addInterval {name = "iy2", enforcementLiterals = [],
        start = M.varExpr sy2, size = M.addExpr (M.varExpr ey2, M.negExpr (M.varExpr sy2)), endExpr = M.varExpr ey2} q11
      val (_, q2d) = M.addConstraintWith {
        name = "no2d", enforcementLiterals = [],
        kind = M.NoOverlap2D {xIntervals = Vector.fromList [ix1, ix2], yIntervals = Vector.fromList [iy1, iy2]}
      } q12
      val () = check ("no_overlap_2d model valid", C.validateModel q2d = NONE)
      (* Point (2,2) strictly inside box [0,4]x[0,4] -> violates! *)
      val () = check ("no_overlap_2d rejects point inside box",
        isSome (C.checkSolution (q2d, Vector.fromList [ii 0, ii 4, ii 0, ii 4, ii 2, ii 2, ii 2, ii 2])))
      (* Point (0,2) on boundary of box [0,4]x[0,4] -> allowed! *)
      val () = check ("no_overlap_2d allows point on boundary",
        C.checkSolution (q2d, Vector.fromList [ii 0, ii 4, ii 0, ii 4, ii 0, ii 0, ii 2, ii 2]) = NONE)
      (* Vertical line x=2, y in [0,4] crossing horizontal line x in [0,4], y=2 -> violates! *)
      val () = check ("no_overlap_2d rejects crossing zero-area lines",
        isSome (C.checkSolution (q2d, Vector.fromList [ii 2, ii 2, ii 0, ii 4, ii 0, ii 4, ii 2, ii 2])))
      (* Two coinciding points (2,2) and (2,2) -> allowed per cp_model.proto! *)
      val () = check ("no_overlap_2d allows coinciding points",
        C.checkSolution (q2d, Vector.fromList [ii 2, ii 2, ii 2, ii 2, ii 2, ii 2, ii 2, ii 2]) = NONE)

      (* ModelInvalid response from solver *)
      val respBad = S.solve fullOpts badDiv
      val () = check ("solver returns ModelInvalid on invalid model", #status respBad = S.ModelInvalid)
      val () = check ("ModelInvalid includes solutionInfo", String.size (#solutionInfo respBad) > 0)
    in
      ()
    end

  (* ---- 2. Boolean, XOR, AMO/EO, Half-Reification, Linear with Holes ---- *)

  fun testBooleanLinearAndReif () =
    let
      (* XOR + AMO + EO + BoolAnd + BoolOr + half-reification *)
      val m0 = M.empty ()
      val (b0, m1) = M.addBoolVar "b0" m0
      val (b1, m2) = M.addBoolVar "b1" m1
      val (b2, m3) = M.addBoolVar "b2" m2
      val (b3, m4) = M.addBoolVar "b3" m3
      val (x, m5) = M.addVar {name = "x", domain = FdDomain.fromList [ii 1, ii 2, ii 5, ii 6]} m4
      val (_, m6) = M.addBoolXor [b0, b1, b2] m5              (* odd number true *)
      val (_, m7) = M.addExactlyOne [b0, b1, M.notLit b3] m6
      val (_, m8) = M.addAtMostOne [b2, b3] m7
      (* Half-reified: b3 => x >= 5; ~b3 => x <= 2 *)
      val (_, m9) = M.addConstraintWith {
        name = "reif_hi", enforcementLiterals = [b3],
        kind = M.Linear {vars = Vector.fromList [x], coeffs = Vector.fromList [z1], domain = geD 5}
      } m8
      val (_, m10) = M.addConstraintWith {
        name = "reif_lo", enforcementLiterals = [M.notLit b3],
        kind = M.Linear {vars = Vector.fromList [x], coeffs = Vector.fromList [z1], domain = leD 2}
      } m9
      (* Force b3 = 1 via objective maximize x + 2*b3 *)
      val m11 = M.maximize ([(ii 1, x), (ii 2, b3)], 0.0) m10
      val r1 = S.solve fullOpts m11
      val r2 = S.solve noPresolveOpts m11
      val () = check ("bool+reif optimal (presolve)", #status r1 = S.Optimal)
      val () = check ("bool+reif optimal (no presolve)", #status r2 = S.Optimal)
      val () = check ("bool+reif exact obj = 8.0", approx (1.0e~9, #objectiveValue r1, 8.0))
      val () = check ("bool+reif parity", approx (1.0e~9, #objectiveValue r1, #objectiveValue r2))
      val () = check ("bool+reif solution verified", C.checkSolution (m11, #solution r1) = NONE)

      (* Half-reification back-propagation: b => x >= 10 when x in [0, 5] forces b = 0 *)
      val h0 = M.empty ()
      val (hb, h1) = M.addBoolVar "hb" h0
      val (hx, h2) = M.addIntVar {name = "hx", min = ii 0, max = ii 5} h1
      val (_, h3) = M.addConstraintWith {
        name = "imposs", enforcementLiterals = [hb],
        kind = M.Linear {vars = Vector.fromList [hx], coeffs = Vector.fromList [z1], domain = geD 10}
      } h2
      val h4 = M.maximize ([(ii 1, hb)], 0.0) h3
      val rh = S.solve noPresolveOpts h4
      val () = check ("half-reif backprop forces hb = 0",
        #status rh = S.Optimal andalso Vector.sub (#solution rh, hb) = z0)

      (* Multi-interval linear domain with hole: x + y in {2, 6}, x,y in [1,4], minimize x + y -> 2;
         add x >= 2 -> x + y >= 3 -> must jump over hole {3,4,5} to 6! *)
      val g0 = M.empty ()
      val (gx, g1) = M.addIntVar {name = "gx", min = ii 2, max = ii 4} g0
      val (gy, g2) = M.addIntVar {name = "gy", min = ii 1, max = ii 4} g1
      val (_, g3) = M.addLinear {
        vars = [gx, gy], coeffs = [z1, z1],
        domain = FdDomain.fromList [ii 2, ii 6]
      } g2
      val g4 = M.minimize ([(z1, gx), (z1, gy)], 0.0) g3
      val rg = S.solve noPresolveOpts g4
      val () = check ("linear hole jumps to 6",
        #status rg = S.Optimal andalso approx (1.0e~9, #objectiveValue rg, 6.0)
        andalso C.checkSolution (g4, #solution rg) = NONE)

      (* Diophantine GCD infeasibility: 4x + 6y = 5 *)
      val d0 = M.empty ()
      val (dx, d1) = M.addIntVar {name = "dx", min = ii 0, max = ii 10} d0
      val (dy, d2) = M.addIntVar {name = "dy", min = ii 0, max = ii 10} d1
      val (_, d3) = M.addLinear {vars = [dx, dy], coeffs = [ii 4, ii 6], domain = eqD 5} d2
      val () = check ("GCD infeas (presolve)", #status (S.solve fullOpts d3) = S.Infeasible)
      val () = check ("GCD infeas (no presolve)", #status (S.solve noPresolveOpts d3) = S.Infeasible)

      (* Large AtMostOne (> 8 lits) exercising native PropAmo *)
      val a0 = M.empty ()
      fun addNBools (0, acc, m) = (List.rev acc, m)
        | addNBools (k, acc, m) =
            let val (v, m') = M.addBoolVar ("a" ^ Int.toString k) m
            in addNBools (k - 1, v :: acc, m') end
      val (avars, a1) = addNBools (10, [], a0)
      val (_, a2) = M.addAtMostOne avars a1
      val a3 = M.maximize (List.map (fn v => (z1, v)) avars, 0.0) a2
      val ra = S.solve noPresolveOpts a3
      val () = check ("large AMO max sum = 1",
        #status ra = S.Optimal andalso approx (1.0e~9, #objectiveValue ra, 1.0))
    in
      ()
    end

  (* ---- 3. Arithmetic Propagators: IntProd, IntDiv, IntMod, LinMax ---- *)

  fun testArithmeticPropagators () =
    let
      (* IntProd: x * y = 12, x in [-6, 6], y in [-6, 6], minimize x + y -> (-3) + (-4) = -7?
         Wait: (-1) + (-12) out of domain; (-2)+(-6) = -8! *)
      val p0 = M.empty ()
      val (px, p1) = M.addIntVar {name = "x", min = ii ~6, max = ii 6} p0
      val (py, p2) = M.addIntVar {name = "y", min = ii ~6, max = ii 6} p1
      val (_, p3) = M.addIntProd {target = M.constExpr (ii 12),
                                  exprs = Vector.fromList [M.varExpr px, M.varExpr py]} p2
      val p4 = M.minimize ([(z1, px), (z1, py)], 0.0) p3
      val rp1 = S.solve fullOpts p4
      val rp2 = S.solve noPresolveOpts p4
      val () = check ("int_prod optimal -8 (presolve)",
        #status rp1 = S.Optimal andalso approx (1.0e~9, #objectiveValue rp1, ~8.0)
        andalso C.checkSolution (p4, #solution rp1) = NONE)
      val () = check ("int_prod optimal -8 (no presolve)",
        #status rp2 = S.Optimal andalso approx (1.0e~9, #objectiveValue rp2, ~8.0))

      (* IntDiv truncated toward zero: q = trunc(a / b), a = -10, b = 3 => q = -3;
         also find a in [-15, -8] s.t. trunc(a / 3) = -3, maximize a => a = -9 *)
      val d0 = M.empty ()
      val (da, d1) = M.addIntVar {name = "a", min = ii ~15, max = ii ~8} d0
      val (dq, d2) = M.addIntVar {name = "q", min = ii ~3, max = ii ~3} d1
      val (_, d3) = M.addIntDiv {target = M.varExpr dq,
                                 exprs = Vector.fromList [M.varExpr da, M.constExpr (ii 3)]} d2
      val d4 = M.maximize ([(z1, da)], 0.0) d3
      val rd = S.solve fullOpts d4
      val () = check ("int_div trunc toward zero max a = -9",
        #status rd = S.Optimal andalso Vector.sub (#solution rd, da) = ii ~9
        andalso C.checkSolution (d4, #solution rd) = NONE)

      (* IntDiv quotient=0 edge case: trunc(a / 3) = 0 with a in [-5, -1] => min a = -2 *)
      val dz0 = M.empty ()
      val (dza, dz1) = M.addIntVar {name = "a", min = ii ~5, max = ii ~1} dz0
      val (dzq, dz2) = M.addIntVar {name = "q", min = ii 0, max = ii 0} dz1
      val (_, dz3) = M.addIntDiv {target = M.varExpr dzq,
                                  exprs = Vector.fromList [M.varExpr dza, M.constExpr (ii 3)]} dz2
      val dz4 = M.minimize ([(z1, dza)], 0.0) dz3
      val rdz = S.solve noPresolveOpts dz4
      val () = check ("int_div trunc quotient=0 negative numerator min a = -2",
        #status rdz = S.Optimal andalso Vector.sub (#solution rdz, dza) = ii ~2
        andalso C.checkSolution (dz4, #solution rdz) = NONE)

      (* IntMod truncated semantics: r = rem(a, 5) = -2, a in [-14, 14], minimize a => a = -12 *)
      val m0 = M.empty ()
      val (ma, m1) = M.addIntVar {name = "a", min = ii ~14, max = ii 14} m0
      val (mr, m2) = M.addIntVar {name = "r", min = ii ~2, max = ii ~2} m1
      val (_, m3) = M.addIntMod {target = M.varExpr mr,
                                 exprs = Vector.fromList [M.varExpr ma, M.constExpr (ii 5)]} m2
      val m4 = M.minimize ([(z1, ma)], 0.0) m3
      val rm = S.solve fullOpts m4
      val () = check ("int_mod neg rem min a = -12",
        #status rm = S.Optimal andalso Vector.sub (#solution rm, ma) = ii ~12
        andalso C.checkSolution (m4, #solution rm) = NONE)

      (* LinMax: t = max(2*x - 3, 5 - x), x in [0, 6], minimize t.
         x=0: max(-3, 5)=5; x=1: max(-1, 4)=4; x=2: max(1, 3)=3; x=3: max(3, 2)=3; x=4: max(5, 1)=5 => min t = 3! *)
      val l0 = M.empty ()
      val (lx, l1) = M.addIntVar {name = "x", min = ii 0, max = ii 6} l0
      val (lt, l2) = M.addIntVar {name = "t", min = ii ~10, max = ii 20} l1
      val (_, l3) = M.addLinMax {
        target = M.varExpr lt,
        exprs = Vector.fromList [M.affineExpr (ii 2, lx, ii ~3), M.affineExpr (ii ~1, lx, ii 5)]
      } l2
      val l4 = M.minimize ([(z1, lt)], 0.0) l3
      val rl = S.solve fullOpts l4
      val () = check ("lin_max minimax opt = 3",
        #status rl = S.Optimal andalso approx (1.0e~9, #objectiveValue rl, 3.0)
        andalso C.checkSolution (l4, #solution rl) = NONE)
    in
      ()
    end

  (* ---- 4. IntObjective, FloatObjective, Callback, and Presolve/Postsolve ---- *)

  fun testObjectivesAndPresolve () =
    let
      (* FloatObjective: maximize 1.5*x + 2.25*y + 0.5 s.t. x + 2*y <= 7, x,y in [0, 5]
         x=5, y=1 => 7.5 + 2.25 + 0.5 = 10.25; x=3, y=2 => 4.5 + 4.5 + 0.5 = 9.5; x=1, y=3 => 1.5 + 6.75 + 0.5 = 8.75 *)
      val f0 = M.empty ()
      val (fx, f1) = M.addIntVar {name = "x", min = ii 0, max = ii 5} f0
      val (fy, f2) = M.addIntVar {name = "y", min = ii 0, max = ii 5} f1
      val (_, f3) = M.addLinear {vars = [fx, fy], coeffs = [ii 1, ii 2], domain = leD 7} f2
      val f4 = M.setFloatObjective {
        vars = Vector.fromList [fx, fy],
        coeffs = Vector.fromList [1.5, 2.25],
        offset = 0.5,
        maximize = true
      } f3
      val rf1 = S.solve fullOpts f4
      val rf2 = S.solve noPresolveOpts f4
      val () = check ("FloatObjective optimal = 10.25 (presolve)",
        #status rf1 = S.Optimal andalso approx (1.0e~6, #objectiveValue rf1, 10.25))
      val () = check ("FloatObjective optimal = 10.25 (no presolve)",
        #status rf2 = S.Optimal andalso approx (1.0e~6, #objectiveValue rf2, 10.25))

      (* Presolve affine + 2-SAT SCC + unused/dominated variable elimination + postsolve *)
      val p0 = M.empty ()
      val (x, p1) = M.addIntVar {name = "x", min = ii 0, max = ii 10} p0
      val (y, p2) = M.addIntVar {name = "y", min = ii 0, max = ii 30} p1
      val (z, p3) = M.addIntVar {name = "z_unused", min = ii 2, max = ii 9} p2
      val (a, p4) = M.addBoolVar "a" p3
      val (b, p5) = M.addBoolVar "b" p4
      val (c, p6) = M.addBoolVar "c" p5
      (* y = 2*x + 3 *)
      val (_, p7) = M.addLinear {vars = [y, x], coeffs = [ii 1, ii ~2], domain = eqD 3} p6
      (* 2-SAT SCC: a <=> b <=> ~c *)
      val (_, p8) = M.addBoolOr [M.notLit a, b] p7
      val (_, p9) = M.addBoolOr [M.notLit b, M.notLit c] p8
      val (_, p10) = M.addBoolOr [c, a] p9
      (* x + y <= 20 => 3x + 3 <= 20 => x <= 5 *)
      val (_, p11) = M.addLinear {vars = [x, y], coeffs = [z1, z1], domain = leD 20} p10
      val p12 = M.maximize ([(ii 1, x), (ii 1, y), (ii 2, z), (ii 3, a)], 0.0) p11
      val presRes = P.presolve P.defaultOptions p12
      val () = check ("presolve status Reduced", #status presRes = P.Reduced)
      val () = check ("presolve substituted affine/2SAT vars", #substitutedVars (#stats presRes) >= 2)
      val () = check ("presolve eliminated unused var", #eliminatedVars (#stats presRes) >= 1)
      val () = check ("presolve reduced variable count", M.numVars (#model presRes) < M.numVars p12)

      val rOn = S.solve fullOpts p12
      val rOff = S.solve noPresolveOpts p12
      (* Max: x=5, y=13, z=9, a=1 => 5 + 13 + 18 + 3 = 39 *)
      val () = check ("presolve on/off exact opt = 39",
        #status rOn = S.Optimal andalso #status rOff = S.Optimal
        andalso approx (1.0e~9, #objectiveValue rOn, 39.0)
        andalso approx (1.0e~9, #objectiveValue rOff, 39.0)
        andalso C.checkSolution (p12, #solution rOn) = NONE)

      (* solveWithCallback early stop *)
      val seenCb = ref 0
      val rCb =
        S.solveWithCallback noPresolveOpts (fn (sol, _) =>
          (seenCb := !seenCb + 1;
           if C.checkSolution (p12, sol) = NONE then S.Stop else S.Continue)) p12
      val () = check ("solveWithCallback invoked and stopped early",
        !seenCb = 1 andalso (#status rCb = S.Feasible orelse #status rCb = S.Optimal)
        andalso C.checkSolution (p12, #solution rCb) = NONE)
    in
      ()
    end

  (* ---- 5. Symmetry Detection & Breaking via GraphIso.canonicalNauty ---- *)

  fun mkPhpModel (pigeons : int, holes : int) : M.t =
    let
      val m0 = M.withName ("PHP", M.empty ())
      fun mkVars (i, m) =
        if i >= pigeons * holes then m
        else
          let val (_, m') = M.addBoolVar ("x_" ^ Int.toString i) m
          in mkVars (i + 1, m') end
      val m1 = mkVars (0, m0)
      fun vid (p, h) = p * holes + h
      (* Each pigeon in at least one hole *)
      fun addPigeons (p, m) =
        if p >= pigeons then m
        else
          let
            val lits = List.tabulate (holes, fn h => vid (p, h))
            val (_, m') = M.addBoolOr lits m
          in addPigeons (p + 1, m') end
      val m2 = addPigeons (0, m1)
      (* Each hole has at most one pigeon *)
      fun addHoles (h, m) =
        if h >= holes then m
        else
          let
            val lits = List.tabulate (pigeons, fn p => vid (p, h))
            val (_, m') = M.addAtMostOne lits m
          in addHoles (h + 1, m') end
    in
      addHoles (0, m2)
    end

  fun testSymmetryAndOrbitopes () =
    let
      val php43 = mkPhpModel (4, 3)
      val sym = P.detectSymmetry L.strict php43
      val () = check ("PHP(4,3) detects symmetry generators via nauty",
        Vector.length (#permutations sym) >= 1)
      val () = check ("PHP(4,3) detects orbitopes",
        Vector.length (#orbitopes sym) >= 1)
      val presPhp = P.presolve P.defaultOptions php43
      val () = check ("PHP(4,3) presolve adds symmetry-breaking constraints",
        #symmetryClausesAdded (#stats presPhp) >= 1)
      val rPhp = S.solve fullOpts php43
      val () = check ("PHP(4,3) proven Infeasible", #status rPhp = S.Infeasible)

      (* Symmetric 3-coloring of K3 (solvable!) with symmetry breaking *)
      val k0 = M.withName ("K3-color", M.empty ())
      fun mkV (i, m) = if i >= 9 then m else let val (_, m') = M.addBoolVar ("c" ^ Int.toString i) m in mkV (i + 1, m') end
      val k1 = mkV (0, k0)
      fun cv (node, col) = node * 3 + col
      (* Each node has exactly one color *)
      val (_, k2) = M.addExactlyOne [cv (0, 0), cv (0, 1), cv (0, 2)] k1
      val (_, k3) = M.addExactlyOne [cv (1, 0), cv (1, 1), cv (1, 2)] k2
      val (_, k4) = M.addExactlyOne [cv (2, 0), cv (2, 1), cv (2, 2)] k3
      (* Adjacent nodes cannot share a color *)
      fun forbidEdge ((u, v), m) =
        let
          val (_, m1) = M.addAtMostOne [cv (u, 0), cv (v, 0)] m
          val (_, m2) = M.addAtMostOne [cv (u, 1), cv (v, 1)] m1
          val (_, m3) = M.addAtMostOne [cv (u, 2), cv (v, 2)] m2
        in m3 end
      val k5 = List.foldl forbidEdge k4 [(0, 1), (1, 2), (0, 2)]
      val symK3 = P.detectSymmetry L.strict k5
      val () = check ("K3 3-coloring detects symmetries", Vector.length (#permutations symK3) >= 1)
      val rK3 = S.solve fullOpts k5
      val () = check ("K3 3-coloring solved Optimal with symmetry breaking",
        #status rK3 = S.Optimal andalso C.checkSolution (k5, #solution rK3) = NONE)
    in
      ()
    end

  (* ---- 6. LP Relaxation & Cutting Planes on Integer Knapsack / MIP ---- *)

  fun testLpAndCuts () =
    let
      (* Classic 0-1 Knapsack with fractional LP optimum & cover cut opportunity:
         max 10 x0 + 9 x1 + 8 x2 + 7 x3 + 6 x4
         s.t. 6 x0 + 5 x1 + 5 x2 + 4 x3 + 4 x4 <= 12, x_i in {0, 1}.
         Best integer subsets of weight <= 12:
         {0,1} w=11 v=19; {0,2} w=11 v=18; {1,2} w=10 v=17; {1,3} w=9 v=16;
         {3,4} w=8 v=13; {2,3} w=9 v=15; {0,3} w=10 v=17; {0,4} w=10 v=16.
         3 items? min 3 weights = 5+4+4 = 13 > 12! So NO 3 items fit!
         LP relaxation gives x0=1, x1=1, x2=0.2 => LP val = 20.6, while IP opt = 19!
         Knapsack cover cuts immediately separate x_i + x_j + x_k <= 2! *)
      val m0 = M.withName ("knapsack-cuts", M.empty ())
      val (x0, m1) = M.addBoolVar "x0" m0
      val (x1, m2) = M.addBoolVar "x1" m1
      val (x2, m3) = M.addBoolVar "x2" m2
      val (x3, m4) = M.addBoolVar "x3" m3
      val (x4, m5) = M.addBoolVar "x4" m4
      val (_, m6) = M.addLinear {
        vars = [x0, x1, x2, x3, x4],
        coeffs = [ii 6, ii 5, ii 5, ii 4, ii 4],
        domain = leD 12
      } m5
      val m7 = M.maximize ([(ii 10, x0), (ii 9, x1), (ii 8, x2), (ii 7, x3), (ii 6, x4)], 0.0) m6
      val lpOpts : S.options = {
        presolve = false, symmetry = false, probing = false,
        useLp = true, useCuts = true, maxCutRounds = 4,
        searchBranching = S.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE,
        fillTightenedDomains = false, randomSeed = 0w1, limits = L.strict
      }
      val rLp = S.solve lpOpts m7
      val rNoLp = S.solve noPresolveOpts m7
      val () = check ("knapsack LP+cuts optimal = 19",
        #status rLp = S.Optimal andalso approx (1.0e~9, #objectiveValue rLp, 19.0)
        andalso C.checkSolution (m7, #solution rLp) = NONE)
      val () = check ("knapsack no-LP optimal = 19",
        #status rNoLp = S.Optimal andalso approx (1.0e~9, #objectiveValue rNoLp, 19.0))
      val () = check ("knapsack LP separated cuts", #numCutsAdded (#stats rLp) >= 1)

      (* Pure IP with MIR cut: max x + y s.t. 2x + 2y <= 5, x,y in [0, 5] -> opt = 2 *)
      val i0 = M.empty ()
      val (ix, i1) = M.addIntVar {name = "ix", min = ii 0, max = ii 5} i0
      val (iy, i2) = M.addIntVar {name = "iy", min = ii 0, max = ii 5} i1
      val (_, i3) = M.addLinear {vars = [ix, iy], coeffs = [ii 2, ii 2], domain = leD 5} i2
      val i4 = M.maximize ([(z1, ix), (z1, iy)], 0.0) i3
      val rIp = S.solve lpOpts i4
      val () = check ("2x+2y<=5 IP optimal = 2",
        #status rIp = S.Optimal andalso approx (1.0e~9, #objectiveValue rIp, 2.0))
    in
      ()
    end

  (* ---- 7. Assumptions & Verified UNSAT Core ---- *)

  fun testAssumptionsAndCore () =
    let
      (* 4 half-reified constraints guarded by assumptions a0, a1, a2, a3:
         a0 => x >= 5
         a1 => x <= 3
         a2 => y >= 1  (irrelevant!)
         a3 => y <= 5  (irrelevant!)
         Assumptions [a0, a1, a2, a3] => UNSAT with core subset of {a0, a1}! *)
      val m0 = M.empty ()
      val (a0, m1) = M.addBoolVar "a0" m0
      val (a1, m2) = M.addBoolVar "a1" m1
      val (a2, m3) = M.addBoolVar "a2" m2
      val (a3, m4) = M.addBoolVar "a3" m3
      val (x, m5) = M.addIntVar {name = "x", min = ii 0, max = ii 10} m4
      val (y, m6) = M.addIntVar {name = "y", min = ii 0, max = ii 10} m5
      val (_, m7) = M.addConstraintWith {
        name = "c0", enforcementLiterals = [a0],
        kind = M.Linear {vars = Vector.fromList [x], coeffs = Vector.fromList [z1], domain = geD 5}
      } m6
      val (_, m8) = M.addConstraintWith {
        name = "c1", enforcementLiterals = [a1],
        kind = M.Linear {vars = Vector.fromList [x], coeffs = Vector.fromList [z1], domain = leD 3}
      } m7
      val (_, m9) = M.addConstraintWith {
        name = "c2", enforcementLiterals = [a2],
        kind = M.Linear {vars = Vector.fromList [y], coeffs = Vector.fromList [z1], domain = geD 1}
      } m8
      val (_, m10) = M.addConstraintWith {
        name = "c3", enforcementLiterals = [a3],
        kind = M.Linear {vars = Vector.fromList [y], coeffs = Vector.fromList [z1], domain = leD 5}
      } m9
      val mAssump = M.setAssumptions [a0, a1, a2, a3] m10
      val resp = S.solve fullOpts mAssump
      val core = #sufficientAssumptions resp
      val coreList = Vector.foldr (op ::) [] core
      val () = check ("assumptions proven Infeasible", #status resp = S.Infeasible)
      val () = check ("UNSAT core non-empty and smaller than all assumptions",
        List.length coreList >= 1 andalso List.length coreList <= 2)
      (* Re-solve with ONLY the extracted core -> must still be Infeasible! *)
      val rCore = S.solve fullOpts (M.setAssumptions coreList m10)
      val () = check ("re-solving with sufficientAssumptions is Infeasible", #status rCore = S.Infeasible)
      (* Dropping first core element makes model feasible! *)
      val rDrop = S.solve fullOpts (M.setAssumptions (tl coreList) m10)
      val () = check ("dropping a core assumption restores feasibility", #status rDrop = S.Optimal)
    in
      ()
    end

  (* ---- 8. Solution Enumeration, DecisionStrategy, SolutionHint, Globals ---- *)

  fun testEnumerationStrategiesAndGlobals () =
    let
      (* 4-Queens using AllDiff + linear diagonal offsets: exactly 2 solutions! *)
      val m0 = M.withName ("4-queens", M.empty ())
      val (q0, m1) = M.addIntVar {name = "q0", min = ii 0, max = ii 3} m0
      val (q1, m2) = M.addIntVar {name = "q1", min = ii 0, max = ii 3} m1
      val (q2, m3) = M.addIntVar {name = "q2", min = ii 0, max = ii 3} m2
      val (q3, m4) = M.addIntVar {name = "q3", min = ii 0, max = ii 3} m3
      val qs = [q0, q1, q2, q3]
      val (_, m5) = M.addConstraintWith {
        name = "cols", enforcementLiterals = [],
        kind = M.AllDiff (Vector.fromList (List.map M.varExpr qs))
      } m4
      val (_, m6) = M.addConstraintWith {
        name = "diag1", enforcementLiterals = [],
        kind = M.AllDiff (Vector.fromList [
          M.affineExpr (z1, q0, ii 0), M.affineExpr (z1, q1, ii 1),
          M.affineExpr (z1, q2, ii 2), M.affineExpr (z1, q3, ii 3)
        ])
      } m5
      val (_, m7) = M.addConstraintWith {
        name = "diag2", enforcementLiterals = [],
        kind = M.AllDiff (Vector.fromList [
          M.affineExpr (z1, q0, ii 0), M.affineExpr (z1, q1, ii ~1),
          M.affineExpr (z1, q2, ii ~2), M.affineExpr (z1, q3, ii ~3)
        ])
      } m6
      val m8 = M.addDecisionStrategy {
        variables = Vector.fromList qs,
        exprs = Vector.fromList [],
        varSelection = M.ChooseMinDomainSize,
        domainReduction = M.SelectMinValue
      } m7

      val sols = ref ([] : IntInf.int vector list)
      val rEnum =
        S.enumerateAllSolutions {
          presolve = true, symmetry = false, probing = false,
          useLp = false, useCuts = false, maxCutRounds = 0,
          searchBranching = S.FixedSearch,
          enumerateAllSolutions = true, maxSolutions = NONE,
          fillTightenedDomains = false, randomSeed = 0w7, limits = L.strict
        } (fn s => (sols := s :: !sols; S.Continue)) m8
      val () = check ("4-queens enumeration status Optimal", #status rEnum = S.Optimal)
      val () = check ("4-queens has exactly 2 solutions",
        List.length (!sols) = 2 andalso Vector.length (#additionalSolutions rEnum) = 2)
      val () = check ("4-queens solutions all pass CpModelChecker",
        List.all (fn s => C.checkSolution (m8, s) = NONE) (!sols))
      val () = check ("4-queens solutions are distinct",
        let val sA = hd (!sols) val sB = hd (tl (!sols))
        in Vector.sub (sA, 0) <> Vector.sub (sB, 0) end)

      (* Capped enumeration returns Feasible *)
      val rCap =
        S.enumerateAllSolutions {
          presolve = false, symmetry = false, probing = false,
          useLp = false, useCuts = false, maxCutRounds = 0,
          searchBranching = S.AutomaticSearch,
          enumerateAllSolutions = true, maxSolutions = SOME 1,
          fillTightenedDomains = false, randomSeed = 0w1, limits = L.strict
        } (fn _ => S.Continue) m8
      val () = check ("capped enumeration returns Feasible with 1 solution",
        #status rCap = S.Feasible andalso Vector.length (#additionalSolutions rCap) = 1)

      (* Solution hint + Table + Element + Inverse *)
      val t0 = M.empty ()
      val (tx, t1) = M.addIntVar {name = "tx", min = ii 0, max = ii 2} t0
      val (ty, t2) = M.addIntVar {name = "ty", min = ii 0, max = ii 2} t1
      val (tv, t3) = M.addIntVar {name = "tv", min = ii 0, max = ii 30} t2
      val (_, t4) = M.addConstraintWith {
        name = "tbl", enforcementLiterals = [],
        kind = M.Table {
          exprs = Vector.fromList [M.varExpr tx, M.varExpr ty],
          values = Vector.fromList [ii 0, ii 2, ii 1, ii 0, ii 2, ii 1],
          negated = false
        }
      } t3
      val (_, t5) = M.addConstraintWith {
        name = "elem", enforcementLiterals = [],
        kind = M.Element {
          index = M.varExpr ty,
          target = M.varExpr tv,
          exprs = Vector.fromList [M.constExpr (ii 10), M.constExpr (ii 20), M.constExpr (ii 30)]
        }
      } t4
      val t6 = M.setSolutionHint [(tx, ii 0), (ty, ii 2), (tv, ii 30)] t5
      val t7 = M.maximize ([(z1, tv)], 0.0) t6
      val rt = S.solve fullOpts t7
      val () = check ("Table+Element+Hint optimal = 30",
        #status rt = S.Optimal andalso approx (1.0e~9, #objectiveValue rt, 30.0)
        andalso C.checkSolution (t7, #solution rt) = NONE)
    in
      ()
    end

  (* ---- 9. Protobuf Wire Round-Trip, File/.gz I/O, Pretty, & Strict Bombs ---- *)

  fun testProtoIoPrettyAndBombs () =
    let
      val m0 = M.withName ("proto-full", M.empty ())
      val (b0, m1) = M.addBoolVar "b0" m0
      val (b1, m2) = M.addBoolVar "b1" m1
      val (x, m3) = M.addVar {name = "x", domain = FdDomain.fromFlatIntervals [ii ~5, ii ~1, ii 2, ii 8]} m2
      val (y, m4) = M.addIntVar {name = "y", min = ii 1, max = ii 10} m3
      val (_, m5) = M.addBoolOr [b0, M.notLit b1] m4
      val (_, m6) = M.addBoolXor [b0, b1] m5
      val (_, m7) = M.addConstraintWith {
        name = "lin_enforced", enforcementLiterals = [M.notLit b1],
        kind = M.Linear {
          vars = Vector.fromList [x, M.notLit y],
          coeffs = Vector.fromList [ii 2, ii 3],
          domain = FdDomain.fromFlatIntervals [ii ~10, ii 12]
        }
      } m6
      val (_, m8) = M.addLinMax {
        target = M.varExpr y,
        exprs = Vector.fromList [M.varExpr x, M.constExpr (ii 3)]
      } m7
      val m9 = M.addDecisionStrategy {
        variables = Vector.fromList [x, y],
        exprs = Vector.fromList [],
        varSelection = M.ChooseLowestMin,
        domainReduction = M.SelectLowerHalf
      } m8
      val m10 = M.setSolutionHint [(b0, z1), (b1, z0), (x, ii 3), (y, ii 3)] m9
      val m11 = M.maximize ([(ii 3, x), (ii ~1, y)], 2.5) m10

      val bytes = CpSatProto.encodeModel m11
      val dec = CpSatProto.decodeModel L.default bytes
      val () = check ("CpModelProto round-trip valid", C.validateModel dec = NONE)
      val rOrig = S.solve fullOpts m11
      val rDec = S.solve fullOpts dec
      val () = check ("CpModelProto round-trip solves identically",
        #status rOrig = S.Optimal andalso #status rDec = S.Optimal
        andalso approx (1.0e~9, #objectiveValue rOrig, #objectiveValue rDec)
        andalso C.checkSolution (m11, #solution rDec) = NONE)

      (* CpSolverResponse binary round-trip *)
      val respBytes = CpSatProto.encodeResponse rOrig
      val respDec = CpSatProto.decodeResponse L.default respBytes
      val () = check ("CpSolverResponse round-trip status/obj/sol match",
        #status respDec = #status rOrig
        andalso approx (1.0e~9, #objectiveValue respDec, #objectiveValue rOrig)
        andalso #solution respDec = #solution rOrig)

      (* CpSatIo plain & .gz file round-trip *)
      val pPlain = "/tmp/rune-cpsat-test-model.pb"
      val pGz = "/tmp/rune-cpsat-test-model.pb.gz"
      val pRespGz = "/tmp/rune-cpsat-test-resp.pb.gz"
      val () = CpSatIo.writeModelProto {compress = false} (pPlain, m11)
      val () = CpSatIo.writeModelProto {compress = true} (pGz, m11)
      val () = CpSatIo.writeResponseProto {compress = true} (pRespGz, rOrig)
      val mPlain = CpSatIo.readModelProto L.default pPlain
      val mGz = CpSatIo.readModelProto L.default pGz
      val rGz = CpSatIo.readResponseProto L.default pRespGz
      val () = check ("CpSatIo plain .pb matches", M.numVars mPlain = M.numVars m11 andalso M.numConstraints mPlain = M.numConstraints m11)
      val () = check ("CpSatIo .pb.gz matches", M.numVars mGz = M.numVars m11 andalso M.numConstraints mGz = M.numConstraints m11)
      val () = check ("CpSatIo response .pb.gz matches", #status rGz = #status rOrig andalso #solution rGz = #solution rOrig)

      (* CpSatIo maxBytes bomb protection *)
      val tinyLim : L.t = {
        maxVars = 10, maxConstraints = 10, maxBoolLiterals = 100,
        maxDomainIntervals = 10, maxConflicts = 10, maxBranches = 10,
        maxLpSolves = 1, maxPresolvePasses = 1, maxBytes = ii 8
      }
      val () = check ("CpSatIo rejects file exceeding maxBytes",
        raisesCode (E.LimitExceeded, fn () => CpSatIo.readModelProto tinyLim pGz))
      val () = check ("CpSatProto rejects payload exceeding maxBytes",
        raisesCode (E.LimitExceeded, fn () => CpSatProto.decodeModel tinyLim bytes))
      val () = check ("CpSatProto rejects truncated bytes with CodecError",
        raisesCode (E.CodecError, fn () =>
          CpSatProto.decodeModel L.strict (Word8Vector.fromList [0wx12, 0wx20, 0wx01])))

      (* Clean up temporary files *)
      val () = (OS.FileSys.remove pPlain handle OS.SysErr _ => ())
      val () = (OS.FileSys.remove pGz handle OS.SysErr _ => ())
      val () = (OS.FileSys.remove pRespGz handle OS.SysErr _ => ())

      (* CpSatLimits.strict resource bombs *)
      val () = check ("CpSatLimits.validate rejects non-positive",
        raisesCode (E.LimitExceeded, fn () =>
          L.validate {
            maxVars = 0, maxConstraints = 1, maxBoolLiterals = 1,
            maxDomainIntervals = 1, maxConflicts = 1, maxBranches = 1,
            maxLpSolves = 1, maxPresolvePasses = 1, maxBytes = z1
          }))
      val capModel = M.withLimits (tinyLim, M.empty ())
      val () = check ("CpModel enforces maxVars limit",
        raisesCode (E.LimitExceeded, fn () =>
          let
            fun addMany (0, m) = m
              | addMany (k, m) = addMany (k - 1, #2 (M.addBoolVar "v" m))
          in addMany (11, capModel) end))

      (* Conflict-budget cap returns Unknown cleanly on hard PHP(7, 6) without symmetry *)
      val phpHard = mkPhpModel (7, 6)
      val tightOpts : S.options = {
        presolve = false, symmetry = false, probing = false,
        useLp = false, useCuts = false, maxCutRounds = 0,
        searchBranching = S.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE,
        fillTightenedDomains = false, randomSeed = 0w1,
        limits = {
          maxVars = 1000, maxConstraints = 1000, maxBoolLiterals = 5000,
          maxDomainIntervals = 100, maxConflicts = 25, maxBranches = 1000,
          maxLpSolves = 1, maxPresolvePasses = 1, maxBytes = ii 65536
        }
      }
      val rTight = S.solve tightOpts phpHard
      val () = check ("PHP(7,6) capped cleanly at maxConflicts -> Unknown",
        #status rTight = S.Unknown)

      (* CpSatPretty smoke checks *)
      val mStr = CpSatPretty.modelToString m11
      val rStr = CpSatPretty.responseToString rOrig
      val () = check ("CpSatPretty.modelToString non-empty", String.size mStr > 20)
      val () = check ("CpSatPretty.responseToString contains OPTIMAL",
        String.isSubstring "OPTIMAL" rStr)
    in
      ()
    end

  val tests =
    Test.describe "math/cpsat/core"
      [Test.it "immutable-model-and-checker" testModelAndChecker,
       Test.it "boolean-linear-holes-and-half-reif" testBooleanLinearAndReif,
       Test.it "arithmetic-prod-div-mod-linmax" testArithmeticPropagators,
       Test.it "objectives-callback-and-presolve-postsolve" testObjectivesAndPresolve,
       Test.it "nauty-symmetry-orbitopes-and-breaking" testSymmetryAndOrbitopes,
       Test.it "lp-relaxation-and-cutting-planes" testLpAndCuts,
       Test.it "assumptions-and-verified-unsat-core" testAssumptionsAndCore,
       Test.it "enumeration-strategies-hints-and-globals" testEnumerationStrategiesAndGlobals,
       Test.it "proto-io-pretty-and-strict-bombs" testProtoIoPrettyAndBombs]
end

structure CpSatCoreTestsMain =
  Main (struct val name = "math/cpsat/core" val tests = CpSatCoreTests.tests end)
val () = CpSatCoreTestsMain.main ()
