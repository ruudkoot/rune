(* libraries: test/unit collections random fd math/cpsat *)
(* Comprehensive unit and acceptance test suite for Pillar 3 CP-SAT globals,
   scheduling, 2D packing, routing cuts, and deterministic interleaved portfolio:
   1. `AllDifferent`: pigeonhole Hall-interval UNSAT, Regin SCC interior-hole
      Hall pruning, 4x4 Latin square, 4x4 Sudoku, and half-reification.
   2. `Element` (general affine expressions + half-reif) and `Inverse`
      (bidirectional channeling + contrapositive hole propagation).
   3. `Table` (positive Compact-Table & negated forbidden-tuple + half-reif)
      and `Automaton` (shift-scheduling DFA optimization & infeasibility).
   4. `Circuit` (exact 5-node asymmetric TSP with subtour cuts + optional-node
      self-loop circuit) and `Routes` (multi-vehicle CVRP with dimensions and
      rounded capacity cuts).
   5. `NoOverlap` (classic 3x3 Job-Shop Scheduling makespan = 11, Theta-Tree
      overload UNSAT, optional intervals, and zero-duration semantics).
   6. `Cumulative` (RCPSP makespan = 6 & energetic overload UNSAT),
      `NoOverlap2D` (5x5 2D rectangle packing, energetic UNSAT, and zero-size
      point/line corner cases), and `Reservoir` (inventory time tightening and
      optional event filtering).
   7. Deterministic interleaved `PortfolioSearch` / `CpSolver.solvePortfolio`
      (Core-Guided OLL, Objective-LB tree, LNS/RINS/RENS/Scheduling-LNS,
      Feasibility Pump, Violation-LS, solution pool, callbacks, and exact
      same-seed determinism).
   8. Verified UNSAT assumption cores (`sufficientAssumptions`) over
      `AllDifferent`, `NoOverlap` optional intervals, and `Circuit`. *)
structure CpSatGlobalsTests =
struct
  structure M = CpModel
  structure C = CpModelChecker
  structure S = CpSolver
  structure L = CpSatLimits

  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0
  val z1 = ii 1

  fun eqD (a : int) : FdDomain.t = FdDomain.singleton (ii a)
  fun leD (a : int) : FdDomain.t = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (ii a))
  fun geD (a : int) : FdDomain.t = FdDomain.interval (FdDomain.Finite (ii a), FdDomain.PosInf)

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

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

  val lpNoPresolveOpts : S.options = {
    presolve = false,
    symmetry = false,
    probing = false,
    useLp = true,
    useCuts = true,
    maxCutRounds = 5,
    searchBranching = S.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w42,
    limits = L.strict
  }

  val portfolioOpts : S.options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = S.PortfolioSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w12345,
    limits = L.strict
  }

  (* ---- 1. AllDifferent: Pigeonhole, Hall Intervals, Regin SCC, Latin Square, Sudoku ---- *)

  fun testAllDifferent () =
    let
      (* 1a. Pigeonhole UNSAT: 5 vars in [1, 4] *)
      val p0 = M.empty ()
      fun addVars (0, _, _, acc, m) = (List.rev acc, m)
        | addVars (k, lo, hi, acc, m) =
            let val (v, m') = M.addIntVar {name = "p" ^ Int.toString k, min = ii lo, max = ii hi} m
            in addVars (k - 1, lo, hi, v :: acc, m') end
      val (pvs, p1) = addVars (5, 1, 4, [], p0)
      val (_, p2) = M.addConstraintWith {
        name = "php_alldiff", enforcementLiterals = [],
        kind = M.AllDiff (Vector.fromList (List.map M.varExpr pvs))
      } p1
      val rp = S.solve noPresolveOpts p2
      val () = check ("AllDiff pigeonhole 5 in [1..4] is Infeasible", #status rp = S.Infeasible)
      val () = check ("AllDiff pigeonhole resolved at root (0 conflicts)", #numConflicts (#stats rp) = z0)

      (* 1b. Regin SCC Hall-set interior-hole pruning:
         x0 in [2,3], x1 in [2,3], x2 in [1,4], x2 >= 2 -> {x0,x1} consume {2,3}, forcing x2 = 4! *)
      val h0 = M.empty ()
      val (hx0, h1) = M.addIntVar {name = "hx0", min = ii 2, max = ii 3} h0
      val (hx1, h2) = M.addIntVar {name = "hx1", min = ii 2, max = ii 3} h1
      val (hx2, h3) = M.addIntVar {name = "hx2", min = ii 2, max = ii 4} h2
      val (_, h4) = M.addConstraintWith {
        name = "hall_ad", enforcementLiterals = [],
        kind = M.AllDiff (Vector.fromList [M.varExpr hx0, M.varExpr hx1, M.varExpr hx2])
      } h3
      val h5 = M.minimize ([(z1, hx2)], 0.0) h4
      val rh = S.solve noPresolveOpts h5
      val () = check ("AllDiff Hall set forces hx2 = 4",
        #status rh = S.Optimal andalso Vector.sub (#solution rh, hx2) = ii 4
        andalso C.checkSolution (h5, #solution rh) = NONE)

      (* 1c. 4x4 Sudoku with AllDiff on rows, columns, and 2x2 boxes *)
      val s0 = M.withName ("sudoku-4x4", M.empty ())
      val (cells, s1) = addVars (16, 1, 4, [], s0)
      val cellVec = Vector.fromList cells
      fun cell (r, c) = Vector.sub (cellVec, r * 4 + c)
      fun addGroup (idxs, m) =
        #2 (M.addConstraintWith {
          name = "", enforcementLiterals = [],
          kind = M.AllDiff (Vector.fromList (List.map (fn v => M.varExpr v) idxs))
        } m)
      val s2 =
        List.foldl (fn (r, m) => addGroup ([cell (r, 0), cell (r, 1), cell (r, 2), cell (r, 3)], m)) s1 [0, 1, 2, 3]
      val s3 =
        List.foldl (fn (c, m) => addGroup ([cell (0, c), cell (1, c), cell (2, c), cell (3, c)], m)) s2 [0, 1, 2, 3]
      val s4 =
        List.foldl (fn ((br, bc), m) =>
          addGroup ([cell (br, bc), cell (br, bc + 1), cell (br + 1, bc), cell (br + 1, bc + 1)], m))
          s3 [(0, 0), (0, 2), (2, 0), (2, 2)]
      (* Clues from valid 4x4 Sudoku: (0,0)=1, (0,3)=4, (1,2)=1, (2,1)=1, (3,0)=4, (3,3)=1 *)
      val clues = [((0, 0), 1), ((0, 3), 4), ((1, 2), 1), ((2, 1), 1), ((3, 0), 4), ((3, 3), 1)]
      val s5 =
        List.foldl (fn (((r, c), v), m) => M.setVarDomain (cell (r, c), eqD v) m) s4 clues
      val rs = S.solve noPresolveOpts s5
      val () = check ("4x4 Sudoku solved Optimal", #status rs = S.Optimal)
      val () = check ("4x4 Sudoku verified by CpModelChecker", C.checkSolution (s5, #solution rs) = NONE)

      (* 1d. Half-reified AllDiff back-propagation *)
      val r0 = M.empty ()
      val (rb, r1) = M.addBoolVar "rb" r0
      val (rx, r2) = M.addIntVar {name = "rx", min = ii 2, max = ii 2} r1
      val (ry, r3) = M.addIntVar {name = "ry", min = ii 2, max = ii 2} r2
      val (_, r4) = M.addConstraintWith {
        name = "reif_ad", enforcementLiterals = [rb],
        kind = M.AllDiff (Vector.fromList [M.varExpr rx, M.varExpr ry])
      } r3
      val r5 = M.maximize ([(z1, rb)], 0.0) r4
      val rr = S.solve noPresolveOpts r5
      val () = check ("half-reified AllDiff forces rb = 0",
        #status rr = S.Optimal andalso Vector.sub (#solution rr, rb) = z0
        andalso C.checkSolution (r5, #solution rr) = NONE)
    in
      ()
    end

  (* ---- 2. Element (Affine) & Inverse ---- *)

  fun testElementAndInverse () =
    let
      (* 2a. Affine Element: tgt = [2*a + 1, 3*a, a + 10, 4*a - 2][idx], a in [1,5], tgt = 13 *)
      val e0 = M.empty ()
      val (idx, e1) = M.addIntVar {name = "idx", min = ii 0, max = ii 3} e0
      val (a, e2) = M.addIntVar {name = "a", min = ii 1, max = ii 5} e1
      val (tgt, e3) = M.addIntVar {name = "tgt", min = ii 13, max = ii 13} e2
      val (_, e4) = M.addConstraintWith {
        name = "elem_affine", enforcementLiterals = [],
        kind = M.Element {
          index = M.varExpr idx,
          target = M.varExpr tgt,
          exprs = Vector.fromList [
            M.affineExpr (ii 2, a, ii 1),
            M.termExpr (ii 3, a),
            M.affineExpr (z1, a, ii 10),
            M.affineExpr (ii 4, a, ii ~2)
          ]
        }
      } e3
      val re = S.solve noPresolveOpts e4
      val () = check ("affine Element unique solution idx=2, a=3",
        #status re = S.Optimal andalso Vector.sub (#solution re, idx) = ii 2
        andalso Vector.sub (#solution re, a) = ii 3
        andalso C.checkSolution (e4, #solution re) = NONE)
      (* Restricting idx <= 1 makes it Infeasible *)
      val eInf = M.setVarDomain (idx, FdDomain.interval (FdDomain.Finite z0, FdDomain.Finite z1)) e4
      val () = check ("affine Element infeasible when idx <= 1",
        #status (S.solve noPresolveOpts eInf) = S.Infeasible)

      (* 2b. Inverse bidirectional channeling + contrapositive hole propagation *)
      val i0 = M.empty ()
      val (d0, i1) = M.addIntVar {name = "d0", min = ii 2, max = ii 2} i0
      val (d1, i2) = M.addIntVar {name = "d1", min = ii 0, max = ii 3} i1
      val (d2, i3) = M.addIntVar {name = "d2", min = ii 0, max = ii 3} i2
      val (d3, i4) = M.addIntVar {name = "d3", min = ii 1, max = ii 3} i3
      val (v0, i5) = M.addIntVar {name = "v0", min = ii 0, max = ii 3} i4
      val (v1, i6) = M.addIntVar {name = "v1", min = ii 0, max = ii 2} i5 (* v1 <> 3 => d3 <> 1 *)
      val (v2, i7) = M.addIntVar {name = "v2", min = ii 0, max = ii 3} i6
      val (v3, i8) = M.addIntVar {name = "v3", min = ii 0, max = ii 3} i7
      val (_, i9) = M.addConstraintWith {
        name = "inv", enforcementLiterals = [],
        kind = M.Inverse {
          direct = Vector.fromList [M.varExpr d0, M.varExpr d1, M.varExpr d2, M.varExpr d3],
          inverse = Vector.fromList [M.varExpr v0, M.varExpr v1, M.varExpr v2, M.varExpr v3]
        }
      } i8
      val i10 = M.minimize ([(z1, d3), (ii 10, v2)], 0.0) i9
      val ri = S.solve noPresolveOpts i10
      val () = check ("Inverse channeling + contrapositive forces d3=3, v2=0, opt=3",
        #status ri = S.Optimal andalso approx (1.0e~9, #objectiveValue ri, 3.0)
        andalso Vector.sub (#solution ri, d3) = ii 3
        andalso Vector.sub (#solution ri, v2) = z0
        andalso C.checkSolution (i10, #solution ri) = NONE)
    in
      ()
    end

  (* ---- 3. Table (Positive CT & Negated + Half-Reif) & Automaton ---- *)

  fun testTableAndAutomaton () =
    let
      (* 3a. Positive Compact-Table *)
      val t0 = M.empty ()
      val (x, t1) = M.addIntVar {name = "x", min = ii 0, max = ii 4} t0
      val (y, t2) = M.addIntVar {name = "y", min = ii 2, max = ii 4} t1
      val (z, t3) = M.addIntVar {name = "z", min = ii 0, max = ii 4} t2
      val (_, t4) = M.addConstraintWith {
        name = "pos_table", enforcementLiterals = [],
        kind = M.Table {
          exprs = Vector.fromList [M.varExpr x, M.varExpr y, M.varExpr z],
          values = Vector.fromList [
            ii 0, ii 1, ii 4,
            ii 1, ii 3, ii 2,
            ii 2, ii 1, ii 0,
            ii 3, ii 4, ii 3,
            ii 4, ii 2, ii 1
          ],
          negated = false
        }
      } t3
      val t5 = M.maximize ([(z1, x), (z1, z)], 0.0) t4
      val rt = S.solve noPresolveOpts t5
      val () = check ("Positive Compact-Table optimal = 6 at (3,4,3)",
        #status rt = S.Optimal andalso approx (1.0e~9, #objectiveValue rt, 6.0)
        andalso Vector.sub (#solution rt, x) = ii 3
        andalso Vector.sub (#solution rt, y) = ii 4
        andalso Vector.sub (#solution rt, z) = ii 3
        andalso C.checkSolution (t5, #solution rt) = NONE)

      (* 3b. Half-reified positive table *)
      val hr0 = M.empty ()
      val (hb, hr1) = M.addBoolVar "hb" hr0
      val (hx, hr2) = M.addIntVar {name = "hx", min = ii 0, max = ii 0} hr1
      val (hy, hr3) = M.addIntVar {name = "hy", min = ii 1, max = ii 1} hr2
      val (_, hr4) = M.addConstraintWith {
        name = "hr_tbl", enforcementLiterals = [hb],
        kind = M.Table {
          exprs = Vector.fromList [M.varExpr hx, M.varExpr hy],
          values = Vector.fromList [ii 0, ii 0, ii 1, ii 1],
          negated = false
        }
      } hr3
      val hr5 = M.maximize ([(z1, hb)], 0.0) hr4
      val rhr = S.solve noPresolveOpts hr5
      val () = check ("half-reified positive Table forces hb = 0",
        #status rhr = S.Optimal andalso Vector.sub (#solution rhr, hb) = z0)

      (* 3c. Negated Table forbidding (1,1), (1,0), (0,1) *)
      val n0 = M.empty ()
      val (nx, n1) = M.addBoolVar "nx" n0
      val (ny, n2) = M.addBoolVar "ny" n1
      val (_, n3) = M.addConstraintWith {
        name = "neg_tbl", enforcementLiterals = [],
        kind = M.Table {
          exprs = Vector.fromList [M.varExpr nx, M.varExpr ny],
          values = Vector.fromList [ii 1, ii 1, ii 1, ii 0, ii 0, ii 1],
          negated = true
        }
      } n2
      val n4 = M.maximize ([(z1, nx), (z1, ny)], 0.0) n3
      val rn = S.solve noPresolveOpts n4
      val () = check ("Negated Table forces (0, 0) optimal = 0",
        #status rn = S.Optimal andalso approx (1.0e~9, #objectiveValue rn, 0.0)
        andalso C.checkSolution (n4, #solution rn) = NONE)

      (* 3d. Automaton: 5-day shift schedule forbidding >= 3 consecutive work days, >= 1 work day *)
      val a0 = M.withName ("shift-dfa", M.empty ())
      val (d0, a1) = M.addBoolVar "d0" a0
      val (d1, a2) = M.addBoolVar "d1" a1
      val (d2, a3) = M.addBoolVar "d2" a2
      val (d3, a4) = M.addBoolVar "d3" a3
      val (d4, a5) = M.addBoolVar "d4" a4
      val ds = [d0, d1, d2, d3, d4]
      val (_, a6) = M.addConstraintWith {
        name = "shift_dfa", enforcementLiterals = [],
        kind = M.Automaton {
          startingState = ii 0,
          finalStates = Vector.fromList [ii 1, ii 2, ii 3],
          transitionTail  = Vector.fromList [ii 0, ii 0, ii 1, ii 1, ii 2, ii 3, ii 3],
          transitionLabel = Vector.fromList [ii 0, ii 1, ii 0, ii 1, ii 0, ii 0, ii 1],
          transitionHead  = Vector.fromList [ii 0, ii 1, ii 3, ii 2, ii 3, ii 3, ii 1],
          exprs = Vector.fromList (List.map M.varExpr ds)
        }
      } a5
      val a7 = M.maximize (List.map (fn v => (z1, v)) ds, 0.0) a6
      val ra1 = S.solve noPresolveOpts a7
      val ra2 = S.solve fullOpts a7
      val () = check ("Automaton shift schedule max work days = 4 (no presolve)",
        #status ra1 = S.Optimal andalso approx (1.0e~9, #objectiveValue ra1, 4.0)
        andalso C.checkSolution (a7, #solution ra1) = NONE)
      val () = check ("Automaton shift schedule max work days = 4 (presolve)",
        #status ra2 = S.Optimal andalso approx (1.0e~9, #objectiveValue ra2, 4.0)
        andalso C.checkSolution (a7, #solution ra2) = NONE)
      val (_, aInf) = M.addLinear {vars = ds, coeffs = [z1, z1, z1, z1, z1], domain = geD 5} a6
      val () = check ("Automaton requiring 5 consecutive work days is Infeasible",
        #status (S.solve noPresolveOpts aInf) = S.Infeasible)
    in
      ()
    end

  (* ---- 4. Circuit (Exact TSP) & Routes (Multi-Vehicle CVRP w/ Capacity Cuts) ---- *)

  fun testCircuitAndRoutes () =
    let
      (* 4a. Exact 5-node asymmetric TSP with tempting cheap subtours {0,1} and {2,3,4}.
         Optimal Hamiltonian tour 0->1->2->3->4->0 has cost 1+5+1+1+5 = 13. *)
      fun tspCost (u, v) =
        if (u = 0 andalso v = 1) orelse (u = 1 andalso v = 0) then 1
        else if (u = 2 andalso v = 3) orelse (u = 3 andalso v = 4) orelse (u = 4 andalso v = 2) then 1
        else if (u = 1 andalso v = 2) orelse (u = 4 andalso v = 0) then 5
        else 20

      val c0 = M.withName ("tsp-5", M.empty ())
      fun buildTspArcs (u, v, m, ts, hs, ls, obj) =
        if u >= 5 then (m, List.rev ts, List.rev hs, List.rev ls, obj)
        else if v >= 5 then buildTspArcs (u + 1, 0, m, ts, hs, ls, obj)
        else if u = v then buildTspArcs (u, v + 1, m, ts, hs, ls, obj)
        else
          let val (av, m') = M.addBoolVar ("e_" ^ Int.toString u ^ "_" ^ Int.toString v) m
          in buildTspArcs (u, v + 1, m', u :: ts, v :: hs, av :: ls, (ii (tspCost (u, v)), av) :: obj) end
      val (c1, tspT, tspH, tspL, tspObj) = buildTspArcs (0, 0, c0, [], [], [], [])
      val (_, c2) = M.addConstraintWith {
        name = "tsp_circuit", enforcementLiterals = [],
        kind = M.Circuit {
          tails = Vector.fromList tspT,
          heads = Vector.fromList tspH,
          literals = Vector.fromList tspL
        }
      } c1
      val c3 = M.minimize (tspObj, 0.0) c2
      val rTsp = S.solve lpNoPresolveOpts c3
      val () = check ("5-node TSP exact optimal cost = 13",
        #status rTsp = S.Optimal andalso approx (1.0e~9, #objectiveValue rTsp, 13.0)
        andalso C.checkSolution (c3, #solution rTsp) = NONE)
      val () = check ("5-node TSP separated LP subtour cuts", #numCutsAdded (#stats rTsp) >= 1)

      (* 4b. Optional-node Circuit with self-loops: force 0, 1 active, skip 2, 3 -> opt = 4 *)
      val o0 = M.empty ()
      fun buildOptArcs (u, v, m, ts, hs, ls, obj, selfs) =
        if u >= 4 then (m, List.rev ts, List.rev hs, List.rev ls, obj, selfs)
        else if v >= 4 then buildOptArcs (u + 1, 0, m, ts, hs, ls, obj, selfs)
        else
          let
            val (av, m') = M.addBoolVar ("o_" ^ Int.toString u ^ "_" ^ Int.toString v) m
            val cost =
              if u = v then 0
              else if (u = 0 andalso v = 1) orelse (u = 1 andalso v = 0) then 2
              else 10
            val selfs' = if u = v then (u, av) :: selfs else selfs
          in buildOptArcs (u, v + 1, m', u :: ts, v :: hs, av :: ls, (ii cost, av) :: obj, selfs') end
      val (o1, oT, oH, oL, oObj, oSelfs) = buildOptArcs (0, 0, o0, [], [], [], [], [])
      val s0Var = #2 (valOf (List.find (fn (u, _) => u = 0) oSelfs))
      val s1Var = #2 (valOf (List.find (fn (u, _) => u = 1) oSelfs))
      val o2 = M.setVarDomain (s1Var, eqD 0) (M.setVarDomain (s0Var, eqD 0) o1)
      val (_, o3) = M.addConstraintWith {
        name = "opt_circuit", enforcementLiterals = [],
        kind = M.Circuit {tails = Vector.fromList oT, heads = Vector.fromList oH, literals = Vector.fromList oL}
      } o2
      val o4 = M.minimize (oObj, 0.0) o3
      val ro = S.solve noPresolveOpts o4
      val () = check ("optional-node Circuit optimal = 4",
        #status ro = S.Optimal andalso approx (1.0e~9, #objectiveValue ro, 4.0)
        andalso C.checkSolution (o4, #solution ro) = NONE)

      (* 4c. Multi-vehicle CVRP via Routes + dimensions + capacity cuts:
         Depot 0, 4 customers 1..4 with demand 2, capacity 4 -> 2 routes: 0->1->2->0 and 0->3->4->0, opt = 42. *)
      fun vrpCost (u, v) =
        if u = 0 orelse v = 0 then 10
        else if (u = 1 andalso v = 2) orelse (u = 2 andalso v = 1) then 1
        else if (u = 3 andalso v = 4) orelse (u = 4 andalso v = 3) then 1
        else 10

      val v0 = M.withName ("cvrp-4", M.empty ())
      val (ld0, v1) = M.addIntVar {name = "ld0", min = ii 0, max = ii 0} v0
      val (ld1, v2) = M.addIntVar {name = "ld1", min = ii 0, max = ii 4} v1
      val (ld2, v3) = M.addIntVar {name = "ld2", min = ii 0, max = ii 4} v2
      val (ld3, v4) = M.addIntVar {name = "ld3", min = ii 0, max = ii 4} v3
      val (ld4, v5) = M.addIntVar {name = "ld4", min = ii 0, max = ii 4} v4
      val loads = Vector.fromList [ld0, ld1, ld2, ld3, ld4]
      fun buildVrp (u, v, m, ts, hs, ls, obj) =
        if u >= 5 then (m, List.rev ts, List.rev hs, List.rev ls, obj)
        else if v >= 5 then buildVrp (u + 1, 0, m, ts, hs, ls, obj)
        else if u = v then buildVrp (u, v + 1, m, ts, hs, ls, obj)
        else
          let
            val (av, m1) = M.addBoolVar ("r_" ^ Int.toString u ^ "_" ^ Int.toString v) m
            val m2 =
              if v >= 1 then
                (* Half-reified load accumulation: av => load[v] - load[u] >= 2 *)
                #2 (M.addConstraintWith {
                  name = "", enforcementLiterals = [av],
                  kind = M.Linear {
                    vars = Vector.fromList [Vector.sub (loads, v), Vector.sub (loads, u)],
                    coeffs = Vector.fromList [z1, ii ~1],
                    domain = geD 2
                  }
                } m1)
              else m1
          in buildVrp (u, v + 1, m2, u :: ts, v :: hs, av :: ls, (ii (vrpCost (u, v)), av) :: obj) end
      val (v6, vT, vH, vL, vObj) = buildVrp (0, 0, v5, [], [], [], [])
      val (_, v7) = M.addConstraintWith {
        name = "cvrp_routes", enforcementLiterals = [],
        kind = M.Routes {
          tails = Vector.fromList vT,
          heads = Vector.fromList vH,
          literals = Vector.fromList vL,
          dimensions = Vector.fromList [Vector.map M.varExpr loads]
        }
      } v6
      val v8 = M.minimize (vObj, 0.0) v7
      val rVrp = S.solve lpNoPresolveOpts v8
      val () = check ("CVRP 4-customer Routes optimal = 42",
        #status rVrp = S.Optimal andalso approx (1.0e~9, #objectiveValue rVrp, 42.0)
        andalso C.checkSolution (v8, #solution rVrp) = NONE)
      val rVrpPort = S.solve portfolioOpts v8
      val () = check ("CVRP 4-customer PortfolioSearch optimal = 42",
        #status rVrpPort = S.Optimal andalso approx (1.0e~9, #objectiveValue rVrpPort, 42.0)
        andalso C.checkSolution (v8, #solution rVrpPort) = NONE)
    in
      ()
    end

  (* ---- 5. NoOverlap (3x3 Job-Shop, Overload Check, Optional & Zero-Duration Intervals) ---- *)

  fun buildJssp3x3 () : M.t =
    let
      (* Classic Google OR-Tools 3x3 Job-Shop benchmark (exact optimal makespan = 11):
         Job 0: (M0, 3) -> (M1, 2) -> (M2, 2)
         Job 1: (M0, 2) -> (M2, 1) -> (M1, 4)
         Job 2: (M1, 4) -> (M2, 3) *)
      val jobs = [
        [(0, 3), (1, 2), (2, 2)],
        [(0, 2), (2, 1), (1, 4)],
        [(1, 4), (2, 3)]
      ]
      val horizon = 21
      val m0 = M.withName ("jssp-3x3", M.empty ())
      val (mkspan, m1) = M.addIntVar {name = "makespan", min = ii 0, max = ii horizon} m0
      fun addJob (jIdx, ops, m, machLists) =
        let
          fun loop ([], _, mCur, mLs) = (mCur, mLs)
            | loop ((mach, dur) :: rest, prevEndOpt, mCur, mLs) =
                let
                  val tag = "j" ^ Int.toString jIdx ^ "_m" ^ Int.toString mach
                  val (sv, mA) = M.addIntVar {name = "s_" ^ tag, min = ii 0, max = ii (horizon - dur)} mCur
                  val (ev, mB) = M.addIntVar {name = "e_" ^ tag, min = ii dur, max = ii horizon} mA
                  val (ivId, mC) = M.addInterval {
                    name = "iv_" ^ tag, enforcementLiterals = [],
                    start = M.varExpr sv, size = M.constExpr (ii dur), endExpr = M.varExpr ev
                  } mB
                  val mD =
                    case prevEndOpt of
                      NONE => mC
                    | SOME pe => #2 (M.addLinear {vars = [pe, sv], coeffs = [z1, ii ~1], domain = leD 0} mC)
                  val mE = #2 (M.addLinear {vars = [ev, mkspan], coeffs = [z1, ii ~1], domain = leD 0} mD)
                  val mLs' =
                    List.tabulate (3, fn k =>
                      let val cur = List.nth (mLs, k)
                      in if k = mach then ivId :: cur else cur end)
                in loop (rest, SOME ev, mE, mLs') end
        in loop (ops, NONE, m, machLists) end
      fun addAllJobs (_, [], m, mLs) = (m, mLs)
        | addAllJobs (j, ops :: rs, m, mLs) =
            let val (m', mLs') = addJob (j, ops, m, mLs)
            in addAllJobs (j + 1, rs, m', mLs') end
      val (m2, machIvs) = addAllJobs (0, jobs, m1, [[], [], []])
      val m3 =
        List.foldl (fn (ivs, m) =>
          #2 (M.addConstraintWith {
            name = "machine", enforcementLiterals = [],
            kind = M.NoOverlap (Vector.fromList ivs)
          } m)) m2 machIvs
    in
      M.minimize ([(z1, mkspan)], 0.0) m3
    end

  fun testNoOverlapAndIntervals () =
    let
      (* 5a. Classic 3x3 JSSP optimal makespan = 11 (LCG+LP, noPresolve, and Portfolio) *)
      val jssp = buildJssp3x3 ()
      val rJ1 = S.solve noPresolveOpts jssp
      val rJ2 = S.solve lpNoPresolveOpts jssp
      val rJ3 = S.solve portfolioOpts jssp
      val () = check ("3x3 JSSP optimal makespan = 11 (no presolve)",
        #status rJ1 = S.Optimal andalso approx (1.0e~9, #objectiveValue rJ1, 11.0)
        andalso C.checkSolution (jssp, #solution rJ1) = NONE)
      val () = check ("3x3 JSSP optimal makespan = 11 (LP+cuts)",
        #status rJ2 = S.Optimal andalso approx (1.0e~9, #objectiveValue rJ2, 11.0)
        andalso C.checkSolution (jssp, #solution rJ2) = NONE)
      val () = check ("3x3 JSSP optimal makespan = 11 (PortfolioSearch)",
        #status rJ3 = S.Optimal andalso approx (1.0e~9, #objectiveValue rJ3, 11.0)
        andalso C.checkSolution (jssp, #solution rJ3) = NONE)

      (* 5b. Theta-Tree Overload Check UNSAT at root (0 conflicts): 3 tasks dur 4+4+3=11 in [0,10] *)
      val ov0 = M.empty ()
      fun mkMandIv (dur, hi, m) =
        let
          val (s, m1) = M.addIntVar {name = "s", min = ii 0, max = ii (hi - dur)} m
          val (e, m2) = M.addIntVar {name = "e", min = ii dur, max = ii hi} m1
          val (iv, m3) = M.addInterval {
            name = "iv", enforcementLiterals = [],
            start = M.varExpr s, size = M.constExpr (ii dur), endExpr = M.varExpr e
          } m2
        in (iv, m3) end
      val (ia, ov1) = mkMandIv (4, 10, ov0)
      val (ib, ov2) = mkMandIv (4, 10, ov1)
      val (ic, ov3) = mkMandIv (3, 10, ov2)
      val (_, ov4) = M.addConstraintWith {
        name = "overload", enforcementLiterals = [],
        kind = M.NoOverlap (Vector.fromList [ia, ib, ic])
      } ov3
      val rOv = S.solve noPresolveOpts ov4
      val () = check ("NoOverlap Theta-Tree overload proven Infeasible at root",
        #status rOv = S.Infeasible andalso #numConflicts (#stats rOv) = z0)

      (* 5c. Optional intervals selection: durations 4,4,3 values 10,9,8 in [0,7] -> opt = 18 *)
      val op0 = M.empty ()
      fun mkOptIv (dur, hi, m) =
        let
          val (p, m1) = M.addBoolVar "p" m
          val (s, m2) = M.addIntVar {name = "s", min = ii 0, max = ii (hi - dur)} m1
          val (e, m3) = M.addIntVar {name = "e", min = ii dur, max = ii hi} m2
          val (iv, m4) = M.addInterval {
            name = "opt_iv", enforcementLiterals = [p],
            start = M.varExpr s, size = M.constExpr (ii dur), endExpr = M.varExpr e
          } m3
        in (p, iv, m4) end
      val (pA, ivA, op1) = mkOptIv (4, 7, op0)
      val (pB, ivB, op2) = mkOptIv (4, 7, op1)
      val (pC, ivC, op3) = mkOptIv (3, 7, op2)
      val (_, op4) = M.addConstraintWith {
        name = "opt_noov", enforcementLiterals = [],
        kind = M.NoOverlap (Vector.fromList [ivA, ivB, ivC])
      } op3
      val op5 = M.maximize ([(ii 10, pA), (ii 9, pB), (ii 8, pC)], 0.0) op4
      val rOpt = S.solve noPresolveOpts op5
      val () = check ("optional Interval selection optimal = 18",
        #status rOpt = S.Optimal andalso approx (1.0e~9, #objectiveValue rOpt, 18.0)
        andalso Vector.sub (#solution rOpt, pA) = z1
        andalso Vector.sub (#solution rOpt, pB) = z0
        andalso Vector.sub (#solution rOpt, pC) = z1
        andalso C.checkSolution (op5, #solution rOpt) = NONE)

      (* 5d. Zero-duration interval semantics: A=[2,6], Z size 0 in [3,6] => Z=6 *)
      val z0m = M.empty ()
      val (zs, z1m) = M.addIntVar {name = "zs", min = ii 3, max = ii 6} z0m
      val (ivPos, z2m) = M.addInterval {
        name = "pos", enforcementLiterals = [],
        start = M.constExpr (ii 2), size = M.constExpr (ii 4), endExpr = M.constExpr (ii 6)
      } z1m
      val (ivZero, z3m) = M.addInterval {
        name = "zero", enforcementLiterals = [],
        start = M.varExpr zs, size = M.constExpr z0, endExpr = M.varExpr zs
      } z2m
      val (_, z4m) = M.addConstraintWith {
        name = "zero_noov", enforcementLiterals = [],
        kind = M.NoOverlap (Vector.fromList [ivPos, ivZero])
      } z3m
      val rZ = S.solve noPresolveOpts z4m
      val () = check ("zero-duration interval forced to boundary 6",
        #status rZ = S.Optimal andalso Vector.sub (#solution rZ, zs) = ii 6
        andalso C.checkSolution (z4m, #solution rZ) = NONE)
    in
      ()
    end

  (* ---- 6. Cumulative, NoOverlap2D (diffn), and Reservoir ---- *)

  fun testCumulativeDiffnReservoir () =
    let
      (* 6a. Cumulative RCPSP: C=4, tasks (3,3), (3,2), (2,2), (4,1) -> optimal makespan = 6 *)
      val cm0 = M.withName ("rcpsp", M.empty ())
      val (mk, cm1) = M.addIntVar {name = "mk", min = ii 0, max = ii 12} cm0
      fun addCumTask (dur, dem, m, ivs, dems) =
        let
          val (s, m1) = M.addIntVar {name = "s", min = ii 0, max = ii (12 - dur)} m
          val (e, m2) = M.addIntVar {name = "e", min = ii dur, max = ii 12} m1
          val (iv, m3) = M.addInterval {
            name = "t", enforcementLiterals = [],
            start = M.varExpr s, size = M.constExpr (ii dur), endExpr = M.varExpr e
          } m2
          val (_, m4) = M.addLinear {vars = [e, mk], coeffs = [z1, ii ~1], domain = leD 0} m3
        in (m4, iv :: ivs, M.constExpr (ii dem) :: dems) end
      val (cm2, cIvs, cDems) =
        List.foldl (fn ((d, q), (m, is, ds)) => addCumTask (d, q, m, is, ds))
          (cm1, [], []) [(3, 3), (3, 2), (2, 2), (4, 1)]
      val (_, cm3) = M.addConstraintWith {
        name = "cumul", enforcementLiterals = [],
        kind = M.Cumulative {
          capacity = M.constExpr (ii 4),
          intervals = Vector.fromList cIvs,
          demands = Vector.fromList cDems
        }
      } cm2
      val cm4 = M.minimize ([(z1, mk)], 0.0) cm3
      val rCum1 = S.solve noPresolveOpts cm4
      val rCum2 = S.solve lpNoPresolveOpts cm4
      val () = check ("Cumulative RCPSP optimal makespan = 6 (no presolve)",
        #status rCum1 = S.Optimal andalso approx (1.0e~9, #objectiveValue rCum1, 6.0)
        andalso C.checkSolution (cm4, #solution rCum1) = NONE)
      val () = check ("Cumulative RCPSP optimal makespan = 6 (LP+cuts)",
        #status rCum2 = S.Optimal andalso approx (1.0e~9, #objectiveValue rCum2, 6.0)
        andalso C.checkSolution (cm4, #solution rCum2) = NONE)

      (* Cumulative energetic overload UNSAT: C=3, horizon 4 (area 12), 3 tasks of 3x2=6 (energy 18) *)
      val ce0 = M.empty ()
      fun addE (m, is, ds) =
        let
          val (s, m1) = M.addIntVar {name = "s", min = ii 0, max = ii 1} m
          val (e, m2) = M.addIntVar {name = "e", min = ii 3, max = ii 4} m1
          val (iv, m3) = M.addInterval {
            name = "t", enforcementLiterals = [],
            start = M.varExpr s, size = M.constExpr (ii 3), endExpr = M.varExpr e
          } m2
        in (m3, iv :: is, M.constExpr (ii 2) :: ds) end
      val (ce1, eIs, eDs) = addE (ce0, [], [])
      val (ce2, eIs2, eDs2) = addE (ce1, eIs, eDs)
      val (ce3, eIs3, eDs3) = addE (ce2, eIs2, eDs2)
      val (_, ce4) = M.addConstraintWith {
        name = "cum_overload", enforcementLiterals = [],
        kind = M.Cumulative {
          capacity = M.constExpr (ii 3),
          intervals = Vector.fromList eIs3,
          demands = Vector.fromList eDs3
        }
      } ce3
      val rCe = S.solve noPresolveOpts ce4
      val () = check ("Cumulative energetic overload proven Infeasible at root",
        #status rCe = S.Infeasible andalso #numConflicts (#stats rCe) = z0)

      (* 6b. NoOverlap2D (diffn): pack 3x3, 2x3, 2x2, 3x2 into width 5, minimize height -> opt = 5 *)
      val d0 = M.withName ("pack-2d", M.empty ())
      val (hVar, d1) = M.addIntVar {name = "H", min = ii 0, max = ii 10} d0
      fun addBox ((w, h), (m, xs, ys)) =
        let
          val (sx, m1) = M.addIntVar {name = "sx", min = ii 0, max = ii (5 - w)} m
          val (ex, m2) = M.addIntVar {name = "ex", min = ii w, max = ii 5} m1
          val (sy, m3) = M.addIntVar {name = "sy", min = ii 0, max = ii (10 - h)} m2
          val (ey, m4) = M.addIntVar {name = "ey", min = ii h, max = ii 10} m3
          val (ix, m5) = M.addInterval {
            name = "ix", enforcementLiterals = [],
            start = M.varExpr sx, size = M.constExpr (ii w), endExpr = M.varExpr ex
          } m4
          val (iy, m6) = M.addInterval {
            name = "iy", enforcementLiterals = [],
            start = M.varExpr sy, size = M.constExpr (ii h), endExpr = M.varExpr ey
          } m5
          val (_, m7) = M.addLinear {vars = [ey, hVar], coeffs = [z1, ii ~1], domain = leD 0} m6
        in (m7, ix :: xs, iy :: ys) end
      val (d2, bXs, bYs) =
        List.foldl addBox (d1, [], []) [(3, 3), (2, 3), (2, 2), (3, 2)]
      val (_, d3) = M.addConstraintWith {
        name = "diffn", enforcementLiterals = [],
        kind = M.NoOverlap2D {xIntervals = Vector.fromList bXs, yIntervals = Vector.fromList bYs}
      } d2
      val d4 = M.minimize ([(z1, hVar)], 0.0) d3
      val r2d = S.solve lpNoPresolveOpts d4
      val () = check ("NoOverlap2D 5x5 packing optimal height = 5",
        #status r2d = S.Optimal andalso approx (1.0e~9, #objectiveValue r2d, 5.0)
        andalso C.checkSolution (d4, #solution r2d) = NONE)
      (* Tightening H <= 4 triggers 2D energetic UNSAT (25 > 20) *)
      val dInf = M.setVarDomain (hVar, FdDomain.interval (FdDomain.Finite z0, FdDomain.Finite (ii 4))) d3
      val () = check ("NoOverlap2D 25 > 20 energetic UNSAT",
        #status (S.solve noPresolveOpts dInf) = S.Infeasible)

      (* Zero-size 2D point forced onto box boundary *)
      val zp0 = M.empty ()
      val (px, zp1) = M.addIntVar {name = "px", min = ii 1, max = ii 4} zp0
      val (bx, zp2) = M.addInterval {name = "bx", enforcementLiterals = [],
        start = M.constExpr z0, size = M.constExpr (ii 4), endExpr = M.constExpr (ii 4)} zp1
      val (by, zp3) = M.addInterval {name = "by", enforcementLiterals = [],
        start = M.constExpr z0, size = M.constExpr (ii 4), endExpr = M.constExpr (ii 4)} zp2
      val (ptx, zp4) = M.addInterval {name = "ptx", enforcementLiterals = [],
        start = M.varExpr px, size = M.constExpr z0, endExpr = M.varExpr px} zp3
      val (pty, zp5) = M.addInterval {name = "pty", enforcementLiterals = [],
        start = M.constExpr (ii 2), size = M.constExpr z0, endExpr = M.constExpr (ii 2)} zp4
      val (_, zp6) = M.addConstraintWith {
        name = "pt2d", enforcementLiterals = [],
        kind = M.NoOverlap2D {xIntervals = Vector.fromList [bx, ptx], yIntervals = Vector.fromList [by, pty]}
      } zp5
      val rZp = S.solve noPresolveOpts zp6
      val () = check ("NoOverlap2D zero-size point forced to boundary px = 4",
        #status rZp = S.Optimal andalso Vector.sub (#solution rZp, px) = ii 4
        andalso C.checkSolution (zp6, #solution rZp) = NONE)

      (* 6c. Reservoir: time tightening & optional event filtering *)
      val rs0 = M.empty ()
      val (t1, rs1) = M.addIntVar {name = "t1", min = ii 2, max = ii 6} rs0
      val (_, rs2) = M.addConstraintWith {
        name = "res_time", enforcementLiterals = [],
        kind = M.Reservoir {
          minLevel = z0,
          maxLevel = ii 5,
          timeExprs = Vector.fromList [M.constExpr z1, M.varExpr t1, M.constExpr (ii 4)],
          levelChanges = Vector.fromList [M.constExpr (ii 4), M.constExpr (ii 4), M.constExpr (ii ~3)],
          activeLiterals = Vector.fromList []
        }
      } rs1
      val rs3 = M.minimize ([(z1, t1)], 0.0) rs2
      val rRs = S.solve noPresolveOpts rs3
      val () = check ("Reservoir tightens fill time t1 = 4",
        #status rRs = S.Optimal andalso Vector.sub (#solution rRs, t1) = ii 4
        andalso C.checkSolution (rs3, #solution rRs) = NONE)

      val ro0 = M.empty ()
      val (act, ro1) = M.addBoolVar "act" ro0
      val (alwaysOn, ro2) = M.addIntVar {name = "on", min = z1, max = z1} ro1
      val (_, ro3) = M.addConstraintWith {
        name = "res_opt", enforcementLiterals = [],
        kind = M.Reservoir {
          minLevel = z0,
          maxLevel = ii 3,
          timeExprs = Vector.fromList [M.constExpr z1, M.constExpr (ii 2), M.constExpr (ii 5)],
          levelChanges = Vector.fromList [M.constExpr (ii 3), M.constExpr (ii 2), M.constExpr (ii ~2)],
          activeLiterals = Vector.fromList [alwaysOn, act, alwaysOn]
        }
      } ro2
      val ro4 = M.maximize ([(z1, act)], 0.0) ro3
      val rRo = S.solve noPresolveOpts ro4
      val () = check ("Reservoir optional overflow event forced inactive (act = 0)",
        #status rRo = S.Optimal andalso Vector.sub (#solution rRo, act) = z0
        andalso C.checkSolution (ro4, #solution rRo) = NONE)
    in
      ()
    end

  (* ---- 7. Deterministic Interleaved Portfolio (OLL, LB-Tree, LNS, FP, Violation-LS) ---- *)

  fun testDeterministicPortfolio () =
    let
      (* Weighted combinatorial optimization model exercising OLL, LB-Tree, LNS, FP, Violation-LS *)
      val m0 = M.withName ("portfolio-wpm", M.empty ())
      fun mkBools (0, acc, m) = (List.rev acc, m)
        | mkBools (k, acc, m) =
            let val (v, m') = M.addBoolVar ("x" ^ Int.toString (8 - k)) m
            in mkBools (k - 1, v :: acc, m') end
      val (xs, m1) = mkBools (8, [], m0)
      val xv = Vector.fromList xs
      fun x i = Vector.sub (xv, i)
      val (_, m2) = M.addLinear {vars = [x 0, x 1], coeffs = [z1, z1], domain = geD 1} m1
      val (_, m3) = M.addLinear {vars = [x 1, x 2, x 3], coeffs = [z1, z1, z1], domain = geD 2} m2
      val (_, m4) = M.addLinear {vars = [x 3, x 4, x 5], coeffs = [z1, z1, z1], domain = geD 2} m3
      val (_, m5) = M.addLinear {vars = [x 5, x 6, x 7], coeffs = [z1, z1, z1], domain = geD 2} m4
      val (_, m6) = M.addLinear {vars = [x 0, x 2, x 4, x 6], coeffs = [z1, z1, z1, z1], domain = geD 2} m5
      val weights = [1, 2, 3, 5, 7, 11, 13, 17]
      val objTerms = List.tabulate (8, fn i => (ii (List.nth (weights, i)), x i))
      val m7 = M.minimize (objTerms, 0.0) m6

      val rRef = S.solve fullOpts m7
      val rPort1 = S.solve portfolioOpts m7
      val rPort2 = S.solve portfolioOpts m7

      val ollOnlyOpts : S.portfolio_options = {
        enableCoreGuided = true,
        enableLbTree = false,
        enableLns = false,
        enableFeasibilityPump = false,
        enableViolationLs = false,
        quantumConflicts = 4,
        maxRounds = 10,
        maxSolutionPool = 5
      }
      val rOll = S.solvePortfolio noPresolveOpts ollOnlyOpts m7

      val allSubOpts : S.portfolio_options = {
        enableCoreGuided = true,
        enableLbTree = true,
        enableLns = true,
        enableFeasibilityPump = true,
        enableViolationLs = true,
        quantumConflicts = 4,
        maxRounds = 10,
        maxSolutionPool = 8
      }
      val rAll1 = S.solvePortfolio lpNoPresolveOpts allSubOpts m7
      val rAll2 = S.solvePortfolio lpNoPresolveOpts allSubOpts m7

      val () = check ("reference solve Optimal", #status rRef = S.Optimal)
      val () = check ("PortfolioSearch matches reference exact optimum",
        #status rPort1 = S.Optimal
        andalso approx (1.0e~9, #objectiveValue rPort1, #objectiveValue rRef)
        andalso C.checkSolution (m7, #solution rPort1) = NONE)
      val () = check ("Core-Guided OLL portfolio matches reference exact optimum",
        #status rOll = S.Optimal
        andalso approx (1.0e~9, #objectiveValue rOll, #objectiveValue rRef)
        andalso C.checkSolution (m7, #solution rOll) = NONE)
      val () = check ("Full 5-subsolver portfolio matches reference exact optimum",
        #status rAll1 = S.Optimal
        andalso approx (1.0e~9, #objectiveValue rAll1, #objectiveValue rRef)
        andalso C.checkSolution (m7, #solution rAll1) = NONE)
      val () = check ("Solution pool entries all pass CpModelChecker",
        Vector.all (fn s => C.checkSolution (m7, s) = NONE) (#additionalSolutions rAll1))
      val () = check ("Bit-for-bit determinism with same seed (PortfolioSearch)",
        #status rPort1 = #status rPort2
        andalso #solution rPort1 = #solution rPort2
        andalso #numConflicts (#stats rPort1) = #numConflicts (#stats rPort2)
        andalso #numBranches (#stats rPort1) = #numBranches (#stats rPort2))
      val () = check ("Bit-for-bit determinism with same seed (solvePortfolio)",
        #status rAll1 = #status rAll2
        andalso #solution rAll1 = #solution rAll2
        andalso #additionalSolutions rAll1 = #additionalSolutions rAll2
        andalso #numConflicts (#stats rAll1) = #numConflicts (#stats rAll2))

      (* Callback early stop in solvePortfolioWithCallback *)
      val cbHits = ref 0
      val rCb =
        S.solvePortfolioWithCallback lpNoPresolveOpts allSubOpts (fn (sol, _) =>
          (cbHits := !cbHits + 1;
           if C.checkSolution (m7, sol) = NONE then S.Stop else S.Continue)) m7
      val () = check ("solvePortfolioWithCallback stops cleanly on Stop",
        !cbHits = 1 andalso (#status rCb = S.Feasible orelse #status rCb = S.Optimal)
        andalso C.checkSolution (m7, #solution rCb) = NONE)
    in
      ()
    end

  (* ---- 8. Verified UNSAT Assumption Cores on Globals & Scheduling ---- *)

  fun testUnsatAssumptionCores () =
    let
      (* 8a. AllDifferent UNSAT assumption core *)
      val a0 = M.empty ()
      val (enAd, a1) = M.addBoolVar "en_ad" a0
      val (enIr1, a2) = M.addBoolVar "en_ir1" a1
      val (enIr2, a3) = M.addBoolVar "en_ir2" a2
      val (x0, a4) = M.addIntVar {name = "x0", min = ii 1, max = ii 2} a3
      val (x1, a5) = M.addIntVar {name = "x1", min = ii 1, max = ii 2} a4
      val (x2, a6) = M.addIntVar {name = "x2", min = ii 1, max = ii 2} a5
      val (y, a7) = M.addIntVar {name = "y", min = ii 0, max = ii 5} a6
      val (_, a8) = M.addConstraintWith {
        name = "ad_core", enforcementLiterals = [enAd],
        kind = M.AllDiff (Vector.fromList [M.varExpr x0, M.varExpr x1, M.varExpr x2])
      } a7
      val (_, a9) = M.addConstraintWith {
        name = "ir1", enforcementLiterals = [enIr1],
        kind = M.Linear {vars = Vector.fromList [y], coeffs = Vector.fromList [z1], domain = geD 1}
      } a8
      val (_, a10) = M.addConstraintWith {
        name = "ir2", enforcementLiterals = [enIr2],
        kind = M.Linear {vars = Vector.fromList [y], coeffs = Vector.fromList [z1], domain = leD 4}
      } a9
      val rAd = S.solve fullOpts (M.setAssumptions [enAd, enIr1, enIr2] a10)
      val coreAd = Vector.foldr (op ::) [] (#sufficientAssumptions rAd)
      val () = check ("AllDiff assumption model Infeasible", #status rAd = S.Infeasible)
      val () = check ("AllDiff UNSAT core is exact [enAd]", coreAd = [enAd])
      val () = check ("AllDiff re-solve with core is Infeasible",
        #status (S.solve fullOpts (M.setAssumptions coreAd a10)) = S.Infeasible)

      (* 8b. NoOverlap optional-interval overload UNSAT assumption core *)
      val s0 = M.empty ()
      val (p0, s1) = M.addBoolVar "p0" s0
      val (p1, s2) = M.addBoolVar "p1" s1
      val (p2, s3) = M.addBoolVar "p2" s2
      val (pIrr, s4) = M.addBoolVar "p_irr" s3
      val (zVar, s5) = M.addIntVar {name = "z", min = ii 0, max = ii 5} s4
      fun mkOpt (pLit, m) =
        let
          val (sv, m1) = M.addIntVar {name = "s", min = ii 0, max = ii 3} m
          val (ev, m2) = M.addIntVar {name = "e", min = ii 3, max = ii 6} m1
          val (iv, m3) = M.addInterval {
            name = "iv", enforcementLiterals = [pLit],
            start = M.varExpr sv, size = M.constExpr (ii 3), endExpr = M.varExpr ev
          } m2
        in (iv, m3) end
      val (iv0, s6) = mkOpt (p0, s5)
      val (iv1, s7) = mkOpt (p1, s6)
      val (iv2, s8) = mkOpt (p2, s7)
      val (_, s9) = M.addConstraintWith {
        name = "sched_core", enforcementLiterals = [],
        kind = M.NoOverlap (Vector.fromList [iv0, iv1, iv2])
      } s8
      val (_, s10) = M.addConstraintWith {
        name = "irr", enforcementLiterals = [pIrr],
        kind = M.Linear {vars = Vector.fromList [zVar], coeffs = Vector.fromList [z1], domain = geD 2}
      } s9
      val rSc = S.solve fullOpts (M.setAssumptions [p0, p1, p2, pIrr] s10)
      val coreSc = Vector.foldr (op ::) [] (#sufficientAssumptions rSc)
      val () = check ("NoOverlap optional assumption model Infeasible", #status rSc = S.Infeasible)
      val () = check ("NoOverlap UNSAT core excludes irrelevant pIrr",
        not (List.exists (fn l => l = pIrr) coreSc) andalso List.length coreSc >= 1)
      val () = check ("NoOverlap re-solve with core is Infeasible",
        #status (S.solve fullOpts (M.setAssumptions coreSc s10)) = S.Infeasible)
      val () = check ("NoOverlap dropping first core assumption restores feasibility",
        #status (S.solve fullOpts (M.setAssumptions (tl coreSc) s10)) = S.Optimal)

      (* 8c. Circuit subtour UNSAT assumption core *)
      val c0 = M.empty ()
      val (e01, c1) = M.addBoolVar "e01" c0
      val (e10, c2) = M.addBoolVar "e10" c1
      val (e12, c3) = M.addBoolVar "e12" c2
      val (e20, c4) = M.addBoolVar "e20" c3
      val (e02, c5) = M.addBoolVar "e02" c4
      val (e21, c6) = M.addBoolVar "e21" c5
      val (cIrr, c7) = M.addBoolVar "c_irr" c6
      val (_, c8) = M.addConstraintWith {
        name = "cir_core", enforcementLiterals = [],
        kind = M.Circuit {
          tails = Vector.fromList [0, 1, 1, 2, 0, 2],
          heads = Vector.fromList [1, 0, 2, 0, 2, 1],
          literals = Vector.fromList [e01, e10, e12, e20, e02, e21]
        }
      } c7
      val rCir = S.solve fullOpts (M.setAssumptions [e01, e10, cIrr] c8)
      val coreCir = Vector.foldr (op ::) [] (#sufficientAssumptions rCir)
      val () = check ("Circuit subtour assumption model Infeasible", #status rCir = S.Infeasible)
      val () = check ("Circuit UNSAT core excludes irrelevant cIrr",
        not (List.exists (fn l => l = cIrr) coreCir) andalso List.length coreCir >= 1)
      val () = check ("Circuit re-solve with core is Infeasible",
        #status (S.solve fullOpts (M.setAssumptions coreCir c8)) = S.Infeasible)
      val () = check ("Circuit dropping first core assumption restores feasibility",
        #status (S.solve fullOpts (M.setAssumptions (tl coreCir) c8)) = S.Optimal)
    in
      ()
    end

  val tests =
    Test.describe "math/cpsat/globals"
      [Test.it "all-different-hall-regin-sudoku" testAllDifferent,
       Test.it "element-affine-and-inverse" testElementAndInverse,
       Test.it "table-ct-negated-and-automaton" testTableAndAutomaton,
       Test.it "circuit-tsp-and-routes-cvrp" testCircuitAndRoutes,
       Test.it "no-overlap-jssp-optional-zero-dur" testNoOverlapAndIntervals,
       Test.it "cumulative-diffn-and-reservoir" testCumulativeDiffnReservoir,
       Test.it "deterministic-interleaved-portfolio" testDeterministicPortfolio,
       Test.it "unsat-assumption-cores-globals-scheduling" testUnsatAssumptionCores]
end

structure CpSatGlobalsTestsMain =
  Main (struct val name = "math/cpsat/globals" val tests = CpSatGlobalsTests.tests end)
val () = CpSatGlobalsTestsMain.main ()
