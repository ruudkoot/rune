(* libraries: test/unit collections random tensor sparse fd logic/sat graph graph/exact math/opt math/cpsat math/cpsat/io math/routing math/combopt *)
(* Pillar 7 Milestone P7.M3 deterministic -O2 --count benchmark suite across
 * all 7 Google OR-Tools v10.0 optimization & combinatorial pillars
 * (docs/plans/math/or-tools/compat-oracle.md).
 *
 * Runs representative, self-verifying computational workloads across Pillars
 * P0-P6 inside a 16 MiB fixed heap (--heap-size 16777216 --heap-limit 16777216),
 * prints a clean deterministic Markdown table of workloads and verified
 * invariants, and asserts every mathematical invariant via `test/unit`.
 *)
structure OrToolsBench =
struct
  val ii : int -> IntInf.int = IntInf.fromInt
  val z0 : IntInf.int = ii 0
  val z1 : IntInf.int = ii 1

  val posInf : real = Real.posInf
  val negInf : real = Real.negInf

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun spMat (r : int, c : int, entries : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = entries}

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun fmtSci (x : real) : string = Real.fmt (StringCvt.SCI (SOME 2)) x
  fun fmtFix (x : real) : string = Real.fmt (StringCvt.FIX (SOME 2)) x

  fun printRow (pillar : string, workload : string, invariant : string) : unit =
    print ("| " ^ padR (12, pillar) ^ " | " ^ padR (46, workload) ^ " | " ^ invariant ^ " |\n")

  fun leD (a : int) : FdDomain.t = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (ii a))
  fun geD (a : int) : FdDomain.t = FdDomain.interval (FdDomain.Finite (ii a), FdDomain.PosInf)

  (* ---- P0: CDCL+DRAT/LRAT, OLL MaxSAT, MCF+LSA, FdSolver+Affine, Ranges+PWL ---- *)

  fun benchP0Foundations () : unit =
    let
      (* 8-Queens CDCL + verifyModel *)
      fun mkNQueens (n : int) : SatCore.cnf =
        let
          fun qv (r, c) = (r - 1) * n + c
          fun amo [] = []
            | amo (x :: xs) = List.map (fn y => Vector.fromList [~x, ~y]) xs @ amo xs
          val rows =
            List.concat (List.tabulate (n, fn r =>
              let val vs = List.tabulate (n, fn c => qv (r + 1, c + 1))
              in Vector.fromList vs :: amo vs end))
          val cols =
            List.concat (List.tabulate (n, fn c =>
              amo (List.tabulate (n, fn r => qv (r + 1, c + 1)))))
          val d1 =
            List.concat (List.tabulate (2 * n - 1, fn idx =>
              let
                val diff = idx - (n - 1)
                val vs = List.mapPartial (fn r0 =>
                  let val r = r0 + 1; val c = r - diff
                  in if c >= 1 andalso c <= n then SOME (qv (r, c)) else NONE end)
                  (List.tabulate (n, fn i => i))
              in amo vs end))
          val d2 =
            List.concat (List.tabulate (2 * n - 1, fn idx =>
              let
                val sum = idx + 2
                val vs = List.mapPartial (fn r0 =>
                  let val r = r0 + 1; val c = sum - r
                  in if c >= 1 andalso c <= n then SOME (qv (r, c)) else NONE end)
                  (List.tabulate (n, fn i => i))
              in amo vs end))
        in
          {numVars = n * n, clauses = Vector.fromList (rows @ cols @ d1 @ d2)}
        end
      val q8Cnf = mkNQueens 8
      val satOpts : SatCore.options = {
        restarts = SatCore.GlucoseLbd {window = 40, ratio = 0.8},
        inprocessing = true,
        phaseSaving = true,
        proofMode = SatCore.LogNone,
        limits = SatCore.strictLimits
      }
      val q8Ok =
        case SatCore.solve satOpts q8Cnf of
          SatCore.Sat {model, ...} => SatCore.verifyModel (q8Cnf, model)
        | _ => false

      (* PHP(5, 4) UNSAT with independent DRAT and LRAT proof checking *)
      fun mkPhp (pigeons : int, holes : int) : SatCore.cnf =
        let
          fun vid (p, h) = (p - 1) * holes + h
          val al = List.tabulate (pigeons, fn p =>
            Vector.fromList (List.tabulate (holes, fn h => vid (p + 1, h + 1))))
          val am =
            List.concat (List.tabulate (holes, fn h =>
              List.concat (List.tabulate (pigeons, fn p1 =>
                List.tabulate (pigeons - p1 - 1, fn d =>
                  Vector.fromList [~(vid (p1 + 1, h + 1)), ~(vid (p1 + 2 + d, h + 1))])))))
        in
          {numVars = pigeons * holes, clauses = Vector.fromList (al @ am)}
        end
      val php54 = mkPhp (5, 4)
      val dratOpts : SatCore.options = {
        restarts = SatCore.Luby 32, inprocessing = false, phaseSaving = true,
        proofMode = SatCore.LogDrat, limits = SatCore.strictLimits
      }
      val lratOpts : SatCore.options = {
        restarts = SatCore.Luby 32, inprocessing = false, phaseSaving = true,
        proofMode = SatCore.LogLrat, limits = SatCore.strictLimits
      }
      val dratOk =
        case SatCore.solve dratOpts php54 of
          SatCore.Unsat {proof = SatCore.ProofDrat steps, ...} =>
            (case SatProof.checkDrat (php54, steps) of SatProof.Valid _ => true | SatProof.Invalid _ => false)
        | _ => false
      val lratOk =
        case SatCore.solve lratOpts php54 of
          SatCore.Unsat {proof = SatCore.ProofLrat steps, ...} =>
            (case SatProof.checkLrat (php54, steps) of SatProof.Valid _ => true | SatProof.Invalid _ => false)
        | _ => false

      (* OLL Weighted Partial MaxSAT: exact optimum = 16 *)
      val wcnf : SatMax.wcnf = {
        numVars = 5,
        hard = Vector.fromList [
          Vector.fromList [1, 2],
          Vector.fromList [3, 4],
          Vector.fromList [~1, ~3],
          Vector.fromList [~2, ~4],
          Vector.fromList [~5, 1],
          Vector.fromList [~5, 3]
        ],
        soft = Vector.fromList [
          {weight = ii 10, clause = Vector.fromList [5]},
          {weight = ii 3, clause = Vector.fromList [~1]},
          {weight = ii 4, clause = Vector.fromList [~2]},
          {weight = ii 2, clause = Vector.fromList [~3]},
          {weight = ii 5, clause = Vector.fromList [~4]}
        ]
      }
      val maxRes = SatMax.solve {
        method = SatMax.Oll, stratify = true, minimizeCores = true, satOptions = satOpts
      } wcnf
      val maxOk =
        case maxRes of
          SatMax.Optimal {model, cost, ...} =>
            cost = ii 16 andalso SatMax.evaluateCost (wcnf, model) = SOME (ii 16)
        | _ => false

      (* Goldberg-Tarjan exact IntInf cost-scaling MinCostFlow + MaxFlow/MinCut *)
      val mcfArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = ii 15, unitCost = ii 4},
        {src = 0, dst = 2, capacity = ii 8, unitCost = ii 4},
        {src = 1, dst = 2, capacity = ii 20, unitCost = ii 2},
        {src = 1, dst = 3, capacity = ii 4, unitCost = ii 2},
        {src = 1, dst = 4, capacity = ii 10, unitCost = ii 6},
        {src = 2, dst = 3, capacity = ii 15, unitCost = ii 1},
        {src = 2, dst = 4, capacity = ii 4, unitCost = ii 3},
        {src = 3, dst = 4, capacity = ii 20, unitCost = ii 2},
        {src = 4, dst = 2, capacity = ii 5, unitCost = ii 3}
      ]
      val mcfSupply = Vector.fromList [ii 20, z0, z0, ii ~5, ii ~15]
      val mcfRes = GraphFlowInt.minCostFlow GraphLimits.strict {
        nodeCount = 5, arcs = mcfArcs, supply = mcfSupply, allowMaxFlow = false
      }
      (* Complementary slackness verification on mcfRes *)
      val mcfCsOk =
        #status mcfRes = GraphFlowInt.Optimal
        andalso #totalCost mcfRes = ii 150
        andalso
        let
          val m = Vector.length mcfArcs
          val pots = #potentials mcfRes
          val flows = #arcFlows mcfRes
          fun chkArc e =
            if e >= m then true
            else
              let
                val {src, dst, capacity, unitCost} = Vector.sub (mcfArcs, e)
                val fl = Vector.sub (flows, e)
                val rc = IntInf.- (IntInf.+ (unitCost, Vector.sub (pots, src)), Vector.sub (pots, dst))
              in
                IntInf.>= (fl, z0) andalso IntInf.<= (fl, capacity)
                andalso (if IntInf.< (fl, capacity) then IntInf.>= (rc, z0) else true)
                andalso (if IntInf.> (fl, z0) then IntInf.<= (rc, z0) else true)
                andalso chkArc (e + 1)
              end
        in chkArc 0 end

      (* Goldberg-Kennedy exact IntInf LinearSumAssignment (6x6) + strong duality *)
      val lsaN = 6
      val lsaArcs = Vector.fromList
        (List.concat (List.tabulate (lsaN, fn i =>
          List.tabulate (lsaN, fn j =>
            {left = i, right = j, cost = ii (((i * 11 + j * 7 + i * j * 5) mod 37) + 1)}))))
      val lsaRes = GraphMatchInt.linearSumAssignment GraphLimits.strict {
        nodeCount = lsaN, arcs = lsaArcs
      }
      val lsaDualSum =
        IntInf.+ (Vector.foldl IntInf.+ z0 (#leftDuals lsaRes),
                  Vector.foldl IntInf.+ z0 (#rightDuals lsaRes))
      val lsaOk =
        #status lsaRes = GraphMatchInt.Optimal
        andalso lsaDualSum = #totalCost lsaRes
        andalso List.length (#matchedArcs lsaRes) = lsaN

      (* FdSolver (6-Queens via allDistinct) + AffineRelation chain *)
      val fdSt = FdSolver.create ()
      val qDom = FdDomain.interval (FdDomain.Finite z1, FdDomain.Finite (ii 6))
      val qVars = List.tabulate (6, fn _ => FdSolver.freshVar (fdSt, qDom))
      val qDiag1 = List.tabulate (6, fn _ => FdSolver.freshVar (fdSt, FdDomain.interval (FdDomain.Finite z1, FdDomain.Finite (ii 12))))
      val qDiag2 = List.tabulate (6, fn _ => FdSolver.freshVar (fdSt, FdDomain.interval (FdDomain.Finite (ii ~6), FdDomain.Finite (ii 6))))
      val fdPosted =
        FdSolver.allDistinct (fdSt, qVars)
        andalso FdSolver.allDistinct (fdSt, qDiag1)
        andalso FdSolver.allDistinct (fdSt, qDiag2)
        andalso List.all (fn i =>
          let
            val qi = List.nth (qVars, i)
            val d1i = List.nth (qDiag1, i)
            val d2i = List.nth (qDiag2, i)
          in
            FdSolver.linear (fdSt, [(z1, d1i), (ii ~1, qi)], FdSolver.Eq, ii (i + 1))
            andalso FdSolver.linear (fdSt, [(z1, d2i), (ii ~1, qi)], FdSolver.Eq, ii (~(i + 1)))
          end) (List.tabulate (6, fn i => i))
      val fdFound = ref false
      val () =
        if fdPosted then
          FdSolver.label (fdSt, {
            vars = qVars, sel = FdSolver.FirstFail, ord = FdSolver.Up, obj = FdSolver.NoObj
          }) (fn sol => (fdFound := (List.length sol = 6); false))
        else ()

      val affOk =
        case AffineRelation.tryAdd (0, 1, ii 2, ii 3) AffineRelation.empty of
          AffineRelation.Added r1 =>
            (case AffineRelation.tryAdd (1, 2, ii 3, z1) r1 of
               AffineRelation.Added r2 =>
                 (case AffineRelation.tryAdd (3, 2, ii 2, ii 4) r2 of
                    AffineRelation.Added r3 =>
                      let
                        val impOk =
                          case AffineRelation.tryAdd (0, 2, ii 6, ii 5) r3 of
                            AffineRelation.AlreadyImplied => true
                          | _ => false
                        val confOk =
                          case AffineRelation.tryAdd (0, 2, ii 6, ii 6) r3 of
                            AffineRelation.Conflicting => true
                          | _ => false
                      in
                        impOk andalso confOk
                        andalso AffineRelation.numRelations r3 = 3
                        andalso AffineRelation.classSize (0, r3) = 4
                      end
                  | _ => false)
             | _ => false)
        | _ => false

      (* FenwickTree + SegmentTree + SparseTable + PiecewiseLinear *)
      val arr64 = Vector.tabulate (64, fn i => ((i * 19 + 7) mod 53) + 1)
      val fw = FenwickTree.fromVector {zero = 0, add = (op +)} arr64
      val () = FenwickTree.addAt (fw, 17, 10)
      val fwRange = FenwickTree.rangeSum (op -) (fw, 10, 40)
      val directSum =
        let
          fun lp (i, acc) =
            if i > 40 then acc
            else lp (i + 1, acc + Vector.sub (arr64, i) + (if i = 17 then 10 else 0))
        in lp (10, 0) end

      val st = SegmentTree.fromVector {identity = 1000000, combine = Int.min} arr64
      val () = SegmentTree.update (st, 23, 0)
      val stMin = SegmentTree.query (st, 15, 35)

      val spTbl = SparseTable.build Int.min arr64
      val spArgMin = SparseTable.buildArgMin Int.compare arr64
      val rmqVal = SparseTable.query (spTbl, 12, 48)
      val rmqIdx = SparseTable.query (spArgMin, 12, 48)
      val rmqDirect =
        let
          fun lp (i, best) =
            if i > 48 then best
            else lp (i + 1, Int.min (best, Vector.sub (arr64, i)))
        in lp (12, 1000000) end

      val pwl1 = PiecewiseLinear.fromPoints [(z0, ii 10), (ii 5, z0), (ii 10, ii 15)]
      val pwl2 = PiecewiseLinear.scaleY (ii 2, PiecewiseLinear.addConstantY (ii 3, pwl1))
      val pwlSum = PiecewiseLinear.add (pwl1, pwl2)
      val pwlOk =
        PiecewiseLinear.isConvex pwl1
        andalso PiecewiseLinear.isConvex pwlSum
        andalso PiecewiseLinear.eval (pwlSum, ii 5) = SOME (ii 6)
        andalso PiecewiseLinear.rangeBounds (pwl1, z0, ii 10) = SOME {minY = z0, maxY = ii 15}
    in
      Expect.that ("P0 SatCore 8-Queens verified", q8Ok);
      Expect.that ("P0 SatCore PHP(5,4) DRAT & LRAT verified", dratOk andalso lratOk);
      Expect.that ("P0 SatMax OLL exact cost = 16", maxOk);
      Expect.that ("P0 GraphFlowInt MCF cost = 150 + complementary slackness", mcfCsOk);
      Expect.that ("P0 GraphMatchInt 6x6 LSA exact strong duality", lsaOk);
      Expect.that ("P0 FdSolver 6-Queens & AffineRelation chain", !fdFound andalso affOk);
      Expect.that ("P0 Fenwick/Segment/SparseTable + PiecewiseLinear exact",
        fwRange = directSum andalso stMin = 0 andalso rmqVal = rmqDirect
        andalso Vector.sub (arr64, rmqIdx) = rmqDirect andalso pwlOk);
      printRow ("P0 base", "CDCL+DRAT/LRAT + OLL + MCF/LSA + FD + Ranges",
        "MaxSAT=16, MCF=150, LSA=" ^ IntInf.toString (#totalCost lsaRes))
    end

  (* ---- P1: Glop Primal/Dual/Sifting + WarmStart & Matrix-Free OptPdlp ---- *)

  fun benchP1GlopPdlp () : unit =
    let
      fun mkLpOpts (meth : OptLp.method) : OptLp.options = {
        method = meth, presolve = true, scale = true, crossover = false,
        tolFeas = 1.0e~9, tolOpt = 1.0e~9, tolGap = 1.0e~9,
        maxIter = 3000, refactorFreq = 40, limits = OptLimits.strict
      }

      (* 8-var 5-row refinery LP: Primal vs Dual agreement & KKT < 1e-8 *)
      val refLp : OptLp.problem = {
        sense = OptLp.Minimize,
        c = rv [12.0, 15.0, 10.0, 8.5, 14.0, 9.0, 11.5, 13.0],
        objOffset = 5.0,
        a = spMat (5, 8, [
          (0, 0, 1.0), (0, 1, 1.0), (0, 2, 1.0), (0, 3, 1.0),
          (1, 4, 1.0), (1, 5, 1.0), (1, 6, 1.0), (1, 7, 1.0),
          (2, 0, 0.04), (2, 1, 0.02), (2, 2, 0.05), (2, 3, 0.06),
          (2, 4, 0.03), (2, 5, 0.07), (2, 6, 0.02), (2, 7, 0.01),
          (3, 0, 0.90), (3, 1, 0.95), (3, 2, 0.85), (3, 3, 0.80),
          (3, 4, 0.92), (3, 5, 0.78), (3, 6, 0.94), (3, 7, 0.96),
          (4, 0, 1.0), (4, 2, 1.0), (4, 4, 1.0), (4, 6, 1.0)
        ]),
        rowLower = rv [100.0, 80.0, negInf, 160.0, negInf],
        rowUpper = rv [100.0, 80.0, 6.2, posInf, 110.0],
        colLower = rv [5.0, 0.0, 0.0, 10.0, 0.0, 5.0, 0.0, 0.0],
        colUpper = rv [50.0, 60.0, 40.0, 50.0, 45.0, 35.0, 50.0, 40.0]
      }
      val sPr = OptLp.solve (mkLpOpts OptLp.PrimalSimplex) refLp
      val sDu = OptLp.solve (mkLpOpts OptLp.DualSimplex) refLp

      (* Warm-start basis reuse on perturbed RHS *)
      val refLpPert : OptLp.problem = {
        sense = #sense refLp, c = #c refLp, objOffset = #objOffset refLp, a = #a refLp,
        rowLower = rv [100.0, 80.0, negInf, 161.0, negInf],
        rowUpper = rv [100.0, 80.0, 6.2, posInf, 112.0],
        colLower = #colLower refLp, colUpper = #colUpper refLp
      }
      val warmBasis : OptLp.warm_basis = {colStatus = #colStatus sDu, rowStatus = #rowStatus sDu}
      val sWarm = OptLp.solveWarmStart (mkLpOpts OptLp.DualSimplex) (SOME warmBasis) refLpPert

      (* Glop Sifting on wide sparse LP (m = 8, n = 80) vs DualSimplex *)
      val mW = 8
      val nW = 80
      val wideTrips =
        let
          fun lp (j, acc) =
            if j >= nW then acc
            else
              let
                val r1 = (j * 5 + 1) mod mW
                val r2 = (j * 7 + 3) mod mW
                val v1 = 0.5 + Real.fromInt ((j * 11 + 1) mod 7) * 0.25
                val v2 = 0.3 + Real.fromInt ((j * 13 + 2) mod 5) * 0.2
                val a1 = (r1, j, v1) :: acc
              in lp (j + 1, if r2 = r1 then a1 else (r2, j, v2) :: a1) end
        in lp (0, []) end
      val wideLp : OptLp.problem = {
        sense = OptLp.Maximize,
        c = RealVector.tabulate (nW, fn j => 1.0 + Real.fromInt ((j * 17 + 3) mod 13) * 0.5),
        objOffset = 0.0,
        a = spMat (mW, nW, wideTrips),
        rowLower = RealVector.tabulate (mW, fn _ => negInf),
        rowUpper = RealVector.tabulate (mW, fn i => 25.0 + Real.fromInt (i * 3)),
        colLower = RealVector.tabulate (nW, fn _ => 0.0),
        colUpper = RealVector.tabulate (nW, fn _ => 4.0)
      }
      val sSift = OptLp.solve (mkLpOpts OptLp.Sifting) wideLp
      val sWideDu = OptLp.solve (mkLpOpts OptLp.DualSimplex) wideLp

      (* Matrix-free OptPdlp on 5x5 sparse transportation LP vs OptLp *)
      val nSrc = 5
      val nDst = 5
      val nTr = nSrc * nDst
      val mTr = nSrc + nDst
      val supplies = Vector.fromList [12.0, 18.0, 15.0, 20.0, 15.0]
      val demands = Vector.fromList [16.0, 14.0, 18.0, 12.0, 20.0]
      val cTr = RealVector.tabulate (nTr, fn k =>
        let val i = k div nDst; val j = k mod nDst
        in Real.fromInt (((i * 7 + j * 11 + i * j * 3) mod 23) + 2) end)
      val trTrips =
        List.concat (List.tabulate (nTr, fn k =>
          [(k div nDst, k, 1.0), (nSrc + (k mod nDst), k, 1.0)]))
      val trRhs = RealVector.tabulate (mTr, fn r =>
        if r < nSrc then Vector.sub (supplies, r) else Vector.sub (demands, r - nSrc))
      val trLp : OptLp.problem = {
        sense = OptLp.Minimize, c = cTr, objOffset = 0.0,
        a = spMat (mTr, nTr, trTrips),
        rowLower = trRhs, rowUpper = trRhs,
        colLower = RealVector.tabulate (nTr, fn _ => 0.0),
        colUpper = RealVector.tabulate (nTr, fn _ => posInf)
      }
      val sTrRef = OptLp.solve (mkLpOpts OptLp.DualSimplex) trLp
      val sTrPdlp = OptPdlp.solveLp OptPdlp.defaultOptions trLp
    in
      Expect.that ("P1 Glop Primal == Dual at 2021.875 & KKT < 1e-8",
        #status sPr = OptLp.Optimal andalso #status sDu = OptLp.Optimal
        andalso approx (1.0e~6, #objVal sPr, 2021.875)
        andalso approx (1.0e~6, #objVal sDu, 2021.875)
        andalso #primalRes sPr < 1.0e~8 andalso #dualRes sPr < 1.0e~8);
      Expect.that ("P1 Glop warm-start optimal & KKT < 1e-8",
        #status sWarm = OptLp.Optimal andalso #primalRes sWarm < 1.0e~8 andalso #dualRes sWarm < 1.0e~8);
      Expect.that ("P1 Glop Sifting(8x80) == DualSimplex",
        #status sSift = OptLp.Optimal andalso #status sWideDu = OptLp.Optimal
        andalso approx (1.0e~6, #objVal sSift, #objVal sWideDu));
      Expect.that ("P1 OptPdlp(5x5 trans) matches OptLp & strong duality",
        #status sTrRef = OptLp.Optimal andalso #status sTrPdlp = OptLp.Optimal
        andalso approx (1.0e~2, #objVal sTrPdlp, #objVal sTrRef)
        andalso approx (1.0e~2, #objVal sTrPdlp, #dualObjVal sTrPdlp)
        andalso #primalRes sTrPdlp < 1.0e~3);
      printRow ("P1 glop/pdlp", "Primal/Dual + Warm + Sifting(8x80) + PDLP(5x5)",
        "ref=" ^ fmtFix (#objVal sPr) ^ ", sift=" ^ fmtFix (#objVal sSift)
        ^ ", pdlpGap=" ^ fmtSci (#dualityGap sTrPdlp))
    end

  (* ---- P2: CP-SAT Core (Presolve + Nauty Symmetry + LP Cuts + CpSatProto) ---- *)

  fun benchP2CpSatCore () : unit =
    let
      (* GraphIso.canonicalNauty on 3-cube Q3 -> |Aut(Q3)| = 48 *)
      val q3Edges =
        [(0, 1), (0, 2), (0, 4), (1, 3), (1, 5), (2, 3),
         (2, 6), (3, 7), (4, 5), (4, 6), (5, 7), (6, 7)]
      val q3G = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 8, edges = q3Edges}
      val nautyQ3 = GraphIso.canonicalNauty {limits = GraphLimits.strict, nodeColors = NONE} (GraphCsr.fullView q3G)

      (* CpPresolve + nauty symmetry breaking + postsolve on symmetric K3 3-coloring *)
      fun mkBools (0, acc, m) = (List.rev acc, m)
        | mkBools (k, acc, m) =
            let val (v, m') = CpModel.addBoolVar ("c" ^ Int.toString k) m
            in mkBools (k - 1, v :: acc, m') end
      val (kVars, k1) = mkBools (9, [], CpModel.withName ("K3-color", CpModel.empty ()))
      val kv = Vector.fromList kVars
      fun cv (u, col) = Vector.sub (kv, u * 3 + col)
      val (_, k2) = CpModel.addExactlyOne [cv (0, 0), cv (0, 1), cv (0, 2)] k1
      val (_, k3) = CpModel.addExactlyOne [cv (1, 0), cv (1, 1), cv (1, 2)] k2
      val (_, k4) = CpModel.addExactlyOne [cv (2, 0), cv (2, 1), cv (2, 2)] k3
      fun forbidEdge ((u, v), m) =
        let
          val (_, m1) = CpModel.addAtMostOne [cv (u, 0), cv (v, 0)] m
          val (_, m2) = CpModel.addAtMostOne [cv (u, 1), cv (v, 1)] m1
          val (_, m3) = CpModel.addAtMostOne [cv (u, 2), cv (v, 2)] m2
        in m3 end
      val kModel = List.foldl forbidEdge k4 [(0, 1), (1, 2), (0, 2)]
      val symInfo = CpPresolve.detectSymmetry CpSatLimits.strict kModel
      val presK = CpPresolve.presolve CpPresolve.defaultOptions kModel

      val fullCpOpts : CpSolver.options = {
        presolve = true, symmetry = true, probing = true,
        useLp = true, useCuts = true, maxCutRounds = 4,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE,
        fillTightenedDomains = false, randomSeed = 0w42,
        limits = CpSatLimits.strict
      }
      val noPreOpts : CpSolver.options = {
        presolve = false, symmetry = false, probing = false,
        useLp = true, useCuts = true, maxCutRounds = 4,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE,
        fillTightenedDomains = false, randomSeed = 0w42,
        limits = CpSatLimits.strict
      }
      val rKPres = CpSolver.solve noPreOpts (#model presK)
      val rKPost = CpPresolve.postsolve (#postsolve presK, #solution rKPres)

      (* 6-var 0-1 knapsack with LP + cuts -> exact opt = 21.0 + CpSatProto round-trip *)
      val (xVars, m1) = mkBools (6, [], CpModel.withName ("knap6-cuts", CpModel.empty ()))
      val (_, m2) = CpModel.addLinear {
        vars = xVars,
        coeffs = [ii 6, ii 5, ii 5, ii 4, ii 4, ii 3],
        domain = leD 12
      } m1
      val profits6 = [10, 9, 8, 7, 6, 5]
      val mKnap = CpModel.maximize
        (ListPair.map (fn (p, v) => (ii p, v)) (profits6, xVars), 0.0) m2
      val rKnap = CpSolver.solve fullCpOpts mKnap

      (* CpSatProto model & response wire round-trip *)
      val decModel = CpSatProto.decodeModel CpSatLimits.strict (CpSatProto.encodeModel mKnap)
      val rDec = CpSolver.solve fullCpOpts decModel
      val decResp = CpSatProto.decodeResponse CpSatLimits.strict (CpSatProto.encodeResponse rDec)
    in
      Expect.eq IntInf.toString ("P2 nauty |Aut(Q3)| = 48", ii 48, fn () => #groupSize nautyQ3);
      Expect.that ("P2 CpPresolve symmetry detected & postsolved K3 coloring valid",
        Vector.length (#permutations symInfo) >= 1
        andalso #status presK = CpPresolve.Reduced
        andalso #status rKPres = CpSolver.Optimal
        andalso CpModelChecker.checkSolution (kModel, rKPost) = NONE);
      Expect.that ("P2 CP-SAT LP+cuts knapsack exact opt = 21 & checked",
        #status rKnap = CpSolver.Optimal
        andalso approx (1.0e~9, #objectiveValue rKnap, 21.0)
        andalso CpModelChecker.checkSolution (mKnap, #solution rKnap) = NONE);
      Expect.that ("P2 CpSatProto model & response round-trip exact",
        #status decResp = CpSolver.Optimal
        andalso approx (1.0e~9, #objectiveValue decResp, 21.0)
        andalso CpModelChecker.checkSolution (decModel, #solution decResp) = NONE);
      printRow ("P2 cpsat-core", "Presolve + Nauty(Q3) + LP/Cuts + CpSatProto",
        "|Aut(Q3)|=48, sym=" ^ Int.toString (Vector.length (#permutations symInfo))
        ^ ", knap=21")
    end

  (* ---- P3: CP-SAT Globals/Scheduling, Portfolio, BOP, FlatZinc ---- *)

  fun benchP3CpSatGlobals () : unit =
    let
      val strictCpOpts : CpSolver.options = {
        presolve = true, symmetry = true, probing = true,
        useLp = true, useCuts = true, maxCutRounds = 4,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE,
        fillTightenedDomains = false, randomSeed = 0w42,
        limits = CpSatLimits.strict
      }
      val rawCpOpts : CpSolver.options = {
        presolve = false, symmetry = false, probing = false,
        useLp = true, useCuts = true, maxCutRounds = 4,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE,
        fillTightenedDomains = false, randomSeed = 0w42,
        limits = CpSatLimits.strict
      }

      (* 3x3 Job-Shop Scheduling (NoOverlap) -> exact makespan = 11 *)
      val jsspJobs = [
        [(0, 3), (1, 2), (2, 2)],
        [(0, 2), (2, 1), (1, 4)],
        [(1, 4), (2, 3)]
      ]
      val (mkJ, j1) = CpModel.addIntVar {name = "mk", min = z0, max = ii 25} (CpModel.withName ("jssp3x3", CpModel.empty ()))
      fun addJsspJob (ops, m, machLs) =
        let
          fun loop ([], _, curM, mLs) = (curM, mLs)
            | loop ((mach, dur) :: rest, prevEndOpt, curM, mLs) =
                let
                  val (sv, mA) = CpModel.addIntVar {name = "s", min = z0, max = ii (25 - dur)} curM
                  val (ev, mB) = CpModel.addIntVar {name = "e", min = ii dur, max = ii 25} mA
                  val (ivId, mC) = CpModel.addInterval {
                    name = "op", enforcementLiterals = [],
                    start = CpModel.varExpr sv, size = CpModel.constExpr (ii dur), endExpr = CpModel.varExpr ev
                  } mB
                  val mD =
                    case prevEndOpt of
                      NONE => mC
                    | SOME pe => #2 (CpModel.addLinear {vars = [pe, sv], coeffs = [z1, ii ~1], domain = leD 0} mC)
                  val mE = #2 (CpModel.addLinear {vars = [ev, mkJ], coeffs = [z1, ii ~1], domain = leD 0} mD)
                  val mLs' = List.tabulate (3, fn k =>
                    let val cur = List.nth (mLs, k)
                    in if k = mach then ivId :: cur else cur end)
                in loop (rest, SOME ev, mE, mLs') end
        in loop (ops, NONE, m, machLs) end
      val (j2, machIvs) = List.foldl (fn (ops, (m, ls)) => addJsspJob (ops, m, ls)) (j1, [[], [], []]) jsspJobs
      val j3 = List.foldl (fn (ivs, m) =>
        #2 (CpModel.addConstraintWith {
          name = "mach", enforcementLiterals = [], kind = CpModel.NoOverlap (Vector.fromList ivs)
        } m)) j2 machIvs
      val jsspModel = CpModel.minimize ([(z1, mkJ)], 0.0) j3
      val rJssp = CpSolver.solve rawCpOpts jsspModel

      (* RCPSP (Cumulative, C=4, tasks (3,3),(3,2),(2,2),(4,1)) -> exact makespan = 6 *)
      val (mkC, c1) = CpModel.addIntVar {name = "mkc", min = z0, max = ii 12} (CpModel.withName ("rcpsp4", CpModel.empty ()))
      val (c2, cIvs, cDems) =
        List.foldl (fn ((dur, dem), (m, is, ds)) =>
          let
            val (s, m1) = CpModel.addIntVar {name = "s", min = z0, max = ii (12 - dur)} m
            val (e, m2) = CpModel.addIntVar {name = "e", min = ii dur, max = ii 12} m1
            val (iv, m3) = CpModel.addInterval {
              name = "t", enforcementLiterals = [],
              start = CpModel.varExpr s, size = CpModel.constExpr (ii dur), endExpr = CpModel.varExpr e
            } m2
            val (_, m4) = CpModel.addLinear {vars = [e, mkC], coeffs = [z1, ii ~1], domain = leD 0} m3
          in (m4, iv :: is, CpModel.constExpr (ii dem) :: ds) end)
          (c1, [], []) [(3, 3), (3, 2), (2, 2), (4, 1)]
      val (_, c3) = CpModel.addConstraintWith {
        name = "cum", enforcementLiterals = [],
        kind = CpModel.Cumulative {
          capacity = CpModel.constExpr (ii 4),
          intervals = Vector.fromList cIvs,
          demands = Vector.fromList cDems
        }
      } c2
      val rcpspModel = CpModel.minimize ([(z1, mkC)], 0.0) c3
      val rRcpsp = CpSolver.solve rawCpOpts rcpspModel

      (* 2D Packing (NoOverlap2D: 3x3, 2x3, 2x2, 3x2 into width 5) -> exact height = 5 *)
      val (hVar, d1) = CpModel.addIntVar {name = "H", min = z0, max = ii 10} (CpModel.withName ("pack2d", CpModel.empty ()))
      val (d2, bXs, bYs) =
        List.foldl (fn ((w, h), (m, xs, ys)) =>
          let
            val (sx, m1) = CpModel.addIntVar {name = "sx", min = z0, max = ii (5 - w)} m
            val (ex, m2) = CpModel.addIntVar {name = "ex", min = ii w, max = ii 5} m1
            val (sy, m3) = CpModel.addIntVar {name = "sy", min = z0, max = ii (10 - h)} m2
            val (ey, m4) = CpModel.addIntVar {name = "ey", min = ii h, max = ii 10} m3
            val (ix, m5) = CpModel.addInterval {
              name = "ix", enforcementLiterals = [],
              start = CpModel.varExpr sx, size = CpModel.constExpr (ii w), endExpr = CpModel.varExpr ex
            } m4
            val (iy, m6) = CpModel.addInterval {
              name = "iy", enforcementLiterals = [],
              start = CpModel.varExpr sy, size = CpModel.constExpr (ii h), endExpr = CpModel.varExpr ey
            } m5
            val (_, m7) = CpModel.addLinear {vars = [ey, hVar], coeffs = [z1, ii ~1], domain = leD 0} m6
          in (m7, ix :: xs, iy :: ys) end)
          (d1, [], []) [(3, 3), (2, 3), (2, 2), (3, 2)]
      val (_, d3) = CpModel.addConstraintWith {
        name = "diffn", enforcementLiterals = [],
        kind = CpModel.NoOverlap2D {xIntervals = Vector.fromList bXs, yIntervals = Vector.fromList bYs}
      } d2
      val pack2dModel = CpModel.minimize ([(z1, hVar)], 0.0) d3
      val r2d = CpSolver.solve rawCpOpts pack2dModel

      (* Deterministic PortfolioSearch on 8-var weighted covering *)
      fun mkBools (0, acc, m) = (List.rev acc, m)
        | mkBools (k, acc, m) =
            let val (v, m') = CpModel.addBoolVar ("x" ^ Int.toString (8 - k)) m
            in mkBools (k - 1, v :: acc, m') end
      val (pXs, pm1) = mkBools (8, [], CpModel.withName ("port8", CpModel.empty ()))
      val pxv = Vector.fromList pXs
      fun px i = Vector.sub (pxv, i)
      val (_, pm2) = CpModel.addLinear {vars = [px 0, px 1], coeffs = [z1, z1], domain = geD 1} pm1
      val (_, pm3) = CpModel.addLinear {vars = [px 1, px 2, px 3], coeffs = [z1, z1, z1], domain = geD 2} pm2
      val (_, pm4) = CpModel.addLinear {vars = [px 3, px 4, px 5], coeffs = [z1, z1, z1], domain = geD 2} pm3
      val (_, pm5) = CpModel.addLinear {vars = [px 5, px 6, px 7], coeffs = [z1, z1, z1], domain = geD 2} pm4
      val (_, pm6) = CpModel.addLinear {vars = [px 0, px 2, px 4, px 6], coeffs = [z1, z1, z1, z1], domain = geD 2} pm5
      val w8 = [1, 2, 3, 5, 7, 11, 13, 17]
      val portModel = CpModel.minimize (List.tabulate (8, fn i => (ii (List.nth (w8, i)), px i)), 0.0) pm6
      val pOpts : CpSolver.portfolio_options = {
        enableCoreGuided = true, enableLbTree = true, enableLns = true,
        enableFeasibilityPump = true, enableViolationLs = true,
        quantumConflicts = 4, maxRounds = 10, maxSolutionPool = 6
      }
      val rPort1 = CpSolver.solvePortfolio rawCpOpts pOpts portModel
      val rPort2 = CpSolver.solvePortfolio rawCpOpts pOpts portModel

      (* BOP 0-1 MIP portfolio -> exact opt = 41.0 *)
      val bopProb : Bop.problem = {
        name = "bop6",
        numVars = 6,
        varNames = Vector.fromList ["x0", "x1", "x2", "x3", "x4", "x5"],
        constraints = [{
          name = "cap",
          literals = Vector.fromList [Bop.posLit 0, Bop.posLit 1, Bop.posLit 2, Bop.posLit 3, Bop.posLit 4, Bop.posLit 5],
          coefficients = Vector.fromList [ii 11, ii 15, ii 20, ii 35, ii 10, ii 33],
          lowerBound = NONE, upperBound = SOME (ii 47)
        }],
        objective = SOME {
          literals = Vector.fromList [Bop.posLit 0, Bop.posLit 1, Bop.posLit 2, Bop.posLit 3, Bop.posLit 4, Bop.posLit 5],
          coefficients = Vector.fromList [ii ~10, ii ~13, ii ~18, ii ~31, ii ~7, ii ~15],
          offset = 0.0, scalingFactor = ~1.0
        },
        assignment = NONE, originalNumVars = SOME 6
      }
      val bopSol = Bop.solve {
        maxConflicts = 2000, maxIterations = 500,
        useSat = true, useLp = true, useLocalSearch = true,
        useLns = true, useComplete = true, randomSeed = 0w42,
        limits = CpSatLimits.strict
      } bopProb

      (* FlatZinc 2.0 parse + solve + independent AST checkSolution *)
      val fznTxt = String.concatWith "\n" [
        "var -5..5: x :: output_var;",
        "var 1..5: y :: output_var;",
        "var 0..5: ax :: output_var;",
        "var 0..25: sq :: output_var;",
        "var bool: b :: output_var;",
        "constraint int_abs(x, ax);",
        "constraint int_pow(ax, 2, sq);",
        "constraint int_eq(b, true);",
        "constraint int_le_imp(x, -2, b);",
        "constraint int_lin_le([1, 1], [ax, y], 10);",
        "solve maximize sq;"
      ]
      val fznMdl = FlatZinc.parse CpSatLimits.strict fznTxt
      val fznSol = FlatZinc.solve strictCpOpts fznMdl
    in
      Expect.that ("P3 3x3 JSSP NoOverlap exact makespan = 11",
        #status rJssp = CpSolver.Optimal andalso approx (1.0e~9, #objectiveValue rJssp, 11.0)
        andalso CpModelChecker.checkSolution (jsspModel, #solution rJssp) = NONE);
      Expect.that ("P3 RCPSP Cumulative exact makespan = 6",
        #status rRcpsp = CpSolver.Optimal andalso approx (1.0e~9, #objectiveValue rRcpsp, 6.0)
        andalso CpModelChecker.checkSolution (rcpspModel, #solution rRcpsp) = NONE);
      Expect.that ("P3 2D Packing NoOverlap2D exact height = 5",
        #status r2d = CpSolver.Optimal andalso approx (1.0e~9, #objectiveValue r2d, 5.0)
        andalso CpModelChecker.checkSolution (pack2dModel, #solution r2d) = NONE);
      Expect.that ("P3 PortfolioSearch optimal & bit-for-bit deterministic",
        #status rPort1 = CpSolver.Optimal andalso #status rPort2 = CpSolver.Optimal
        andalso #solution rPort1 = #solution rPort2
        andalso CpModelChecker.checkSolution (portModel, #solution rPort1) = NONE);
      Expect.that ("P3 BOP 0-1 MIP optimal = 41 & checked",
        #status bopSol = Bop.Optimal andalso approx (1.0e~9, #objectiveValue bopSol, 41.0)
        andalso Bop.checkSolution (bopProb, #assignment bopSol) = NONE);
      Expect.that ("P3 FlatZinc solve optimal = 25 & AST-checked",
        #status fznSol = CpSolver.Optimal
        andalso (case #objectiveValue fznSol of SOME v => approx (1.0e~9, v, 25.0) | NONE => false)
        andalso FlatZinc.checkSolution (fznMdl, #values fznSol) = NONE);
      printRow ("P3 cpsat-glb", "JSSP(3x3) + RCPSP + 2D + Portfolio + BOP + FZN",
        "jssp=11, rcpsp=6, 2d=5, bop=41, fzn=25")
    end

  (* ---- P4: MathOpt (Indicator, SOS2, Multi-Obj, Lazy TSP, IIS, OptDispatch, Session) ---- *)

  fun benchP4MathOpt () : unit =
    let
      (* Indicator fixed-charge lot-sizing -> opt = 75.0 *)
      val mInd =
        OptModel.addIndicatorCon {
          name = "off_zero", indicatorVar = 1, activateOnZero = true,
          coeffs = [(0, 1.0)], lower = negInf, upper = 0.0
        }
        (OptModel.addIndicatorCon {
          name = "min_lot", indicatorVar = 1, activateOnZero = false,
          coeffs = [(0, 1.0)], lower = 6.0, upper = posInf
        }
        (OptModel.setLinObj {coeffs = rv [10.0, ~25.0], offset = 0.0}
        (OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        (OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        (OptModel.setSense (OptModel.Maximize, OptModel.empty ()))))))
      val sInd = OptModel.solve mInd

      (* SOS2 non-convex PWL at x = 1.5 -> exact f(1.5) = 6.0 *)
      val mSos2 =
        OptModel.setBounds {idx = 5, lower = 1.5, upper = 1.5}
        (OptModel.addSos2Con {
          name = "pwl_sos2",
          vars = Vector.fromList [0, 1, 2, 3, 4],
          weights = Vector.fromList [0.0, 1.0, 2.0, 3.0, 4.0]
        }
        (OptModel.addLinCon {
          name = "x_def",
          coeffs = [(0, 0.0), (1, 1.0), (2, 2.0), (3, 3.0), (4, 4.0), (5, ~1.0)],
          lower = 0.0, upper = 0.0
        }
        (OptModel.addLinCon {
          name = "conv",
          coeffs = [(0, 1.0), (1, 1.0), (2, 1.0), (3, 1.0), (4, 1.0)],
          lower = 1.0, upper = 1.0
        }
        (OptModel.setLinObj {coeffs = rv [10.0, 4.0, 8.0, 1.0, 6.0, 0.0], offset = 0.0}
        (OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 4.0, kind = OptModel.Continuous}
        (OptModel.addVars {count = 5, names = NONE, lower = 0.0, upper = 1.0, kind = OptModel.Continuous}
          (OptModel.empty ())))))))
      val sSos2 = OptModel.solve mSos2

      (* Lexicographic multi-objective with priority & absTol = 2.0 -> x=8, y=2, z=0 *)
      val mMo =
        OptModel.addAuxObjective {
          name = "pri1_x", priority = 1, sense = OptModel.Maximize,
          coeffs = [(0, 1.0)], offset = 0.0, absTol = 2.0, relTol = 0.0
        }
        (OptModel.addAuxObjective {
          name = "pri2_yz", priority = 2, sense = OptModel.Maximize,
          coeffs = [(1, 3.0), (2, 1.0)], offset = 0.0, absTol = 0.0, relTol = 0.0
        }
        (OptModel.addLinCon {name = "b", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)], lower = negInf, upper = 10.0}
        (OptModel.setLinObj {coeffs = rv [1.0, 1.0, 1.0], offset = 0.0}
        (OptModel.addVars {count = 3, names = NONE, lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        (OptModel.setSense (OptModel.Maximize, OptModel.empty ()))))))
      val sMo = OptModel.solve mMo

      (* 5-city asymmetric TSP via functional AddLazyConstraints callback -> opt = 10.0 *)
      val nC = 5
      val tspCosts = Vector.fromList [
        Vector.fromList [0.0, 1.0, 5.0, 9.0, 8.0],
        Vector.fromList [1.0, 0.0, 4.0, 7.0, 9.0],
        Vector.fromList [8.0, 7.0, 0.0, 1.0, 6.0],
        Vector.fromList [9.0, 8.0, 6.0, 0.0, 1.0],
        Vector.fromList [3.0, 9.0, 1.0, 7.0, 0.0]
      ]
      fun tspVar (i, j) = i * nC + j
      val mTsp0 =
        OptModel.setLinObj {
          coeffs = RealVector.tabulate (nC * nC, fn k =>
            Vector.sub (Vector.sub (tspCosts, k div nC), k mod nC)),
          offset = 0.0
        }
        (OptModel.addVars {count = nC * nC, names = NONE, lower = 0.0, upper = 1.0, kind = OptModel.Binary}
          (OptModel.empty ()))
      val mTsp1 =
        let
          fun fixD (i, m) =
            if i >= nC then m
            else fixD (i + 1, OptModel.setBounds {idx = tspVar (i, i), lower = 0.0, upper = 0.0} m)
        in fixD (0, mTsp0) end
      val mTsp =
        let
          fun addDeg (i, m) =
            if i >= nC then m
            else
              let
                val outT = List.mapPartial (fn j => if j = i then NONE else SOME (tspVar (i, j), 1.0))
                  (List.tabulate (nC, fn k => k))
                val inT = List.mapPartial (fn j => if j = i then NONE else SOME (tspVar (j, i), 1.0))
                  (List.tabulate (nC, fn k => k))
                val m1 = OptModel.addLinCon {name = "out" ^ Int.toString i, coeffs = outT, lower = 1.0, upper = 1.0} m
                val m2 = OptModel.addLinCon {name = "in" ^ Int.toString i, coeffs = inT, lower = 1.0, upper = 1.0} m1
              in addDeg (i + 1, m2) end
        in addDeg (0, mTsp1) end
      fun findCycles (x : RealVector.vector) : int list list =
        let
          val nxt = Array.array (nC, ~1)
          val () =
            List.app (fn i =>
              List.app (fn j =>
                if i <> j andalso RealVector.sub (x, tspVar (i, j)) > 0.5 then Array.update (nxt, i, j)
                else ()) (List.tabulate (nC, fn k => k))) (List.tabulate (nC, fn k => k))
          val vis = Array.array (nC, false)
          fun trace (st, cur, acc) =
            if Array.sub (vis, cur) then List.rev acc
            else
              (Array.update (vis, cur, true);
               let val w = Array.sub (nxt, cur)
               in if w < 0 orelse w = st then List.rev (cur :: acc) else trace (st, w, cur :: acc) end)
          fun collect (i, acc) =
            if i >= nC then List.rev acc
            else if Array.sub (vis, i) then collect (i + 1, acc)
            else collect (i + 1, trace (i, i, []) :: acc)
        in collect (0, []) end
      val lazyCount = ref 0
      fun tspCb (ev : OptModel.callback_event) : OptModel.callback_action =
        case ev of
          OptModel.MipSolution {x, ...} =>
            let val subs = List.filter (fn c => List.length c < nC) (findCycles x)
            in
              if List.null subs then OptModel.Continue
              else
                let
                  val cuts = List.map (fn cyc =>
                    let
                      val k = List.length cyc
                      val terms = List.concat (List.map (fn u =>
                        List.mapPartial (fn v => if u = v then NONE else SOME (tspVar (u, v), 1.0)) cyc) cyc)
                    in {name = "sec", coeffs = terms, lower = negInf, upper = Real.fromInt (k - 1)} end) subs
                  val () = lazyCount := !lazyCount + List.length cuts
                in OptModel.AddLazyConstraints cuts end
            end
        | _ => OptModel.Continue
      val sTsp = OptModel.solveWithCallback tspCb mTsp

      (* OptIis exact minimal IIS extraction + verifyIis *)
      val mInfLp =
        OptModel.addLinCon {name = "c2", coeffs = [(0, 1.0), (1, 1.0)], lower = negInf, upper = 8.0}
        (OptModel.addLinCon {name = "c1", coeffs = [(0, 1.0), (1, 1.0)], lower = 12.0, upper = posInf}
        (OptModel.addLinCon {name = "c0", coeffs = [(2, 1.0)], lower = 1.0, upper = 50.0}
        (OptModel.addVars {count = 3, names = NONE, lower = 0.0, upper = 100.0, kind = OptModel.Continuous}
          (OptModel.empty ()))))
      val iisRes = OptIis.compute {maxIter = 100, limits = OptLimits.strict} mInfLp

      (* OptDispatch cross-backend agreement (Glop == Pdlp == MinCostFlow == Auto) + immutable updateAndSolve *)
      val mTrans =
        OptModel.addLinCon {name = "n3", coeffs = [(3, ~1.0), (4, ~1.0)], lower = ~10.0, upper = ~10.0}
        (OptModel.addLinCon {name = "n2", coeffs = [(1, ~1.0), (2, ~1.0), (4, 1.0)], lower = 0.0, upper = 0.0}
        (OptModel.addLinCon {name = "n1", coeffs = [(0, ~1.0), (2, 1.0), (3, 1.0)], lower = 0.0, upper = 0.0}
        (OptModel.addLinCon {name = "n0", coeffs = [(0, 1.0), (1, 1.0)], lower = 10.0, upper = 10.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 2.0), (1, 5.0), (2, 1.0), (3, 6.0), (4, 1.0)], offset = 0.0}
        (OptModel.setBounds {idx = 3, lower = 0.0, upper = 8.0}
        (OptModel.setBounds {idx = 2, lower = 0.0, upper = 5.0}
        (OptModel.addVars {count = 5, names = NONE, lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
          (OptModel.empty ()))))))))
      fun dOpts b : OptDispatch.options = {
        backend = b, limits = OptLimits.strict, cpLimits = CpSatLimits.strict,
        maxTimeSteps = 5000, maxConflicts = 2000, scaleFactor = 1000,
        enableNetworkDetection = true, callback = NONE
      }
      val sGlop = OptDispatch.solve (dOpts OptDispatch.BackendGlop) mTrans
      val sPdlp = OptDispatch.solve (dOpts OptDispatch.BackendPdlp) mTrans
      val sMcf = OptDispatch.solve (dOpts OptDispatch.BackendMinCostFlow) mTrans
      val sAuto = OptDispatch.solve (dOpts OptDispatch.BackendAuto) mTrans

      val sess0 = OptDispatch.newSession (dOpts OptDispatch.BackendGlop) mTrans
      val (sSess0, sess1) = OptDispatch.solveSession sess0
      (* Increase cap of cheap arc 2 (1->2, cost 1) from 5 to 10 => flow shifts to [10,0,10,0,10], obj = 40.0 *)
      val (sSess1, _) = OptDispatch.updateAndSolve ([OptModel.UpdateVarBounds {idx = 2, lower = 0.0, upper = 10.0}], sess1)
    in
      Expect.that ("P4 Indicator optimal = 75.0", #status sInd = OptLp.Optimal andalso approx (1.0e~5, #objVal sInd, 75.0));
      Expect.that ("P4 SOS2 non-convex PWL exact f(1.5) = 6.0",
        #status sSos2 = OptLp.Optimal andalso approx (1.0e~5, #objVal sSos2, 6.0));
      Expect.that ("P4 Multi-objective absTol yields x=8, y=2, z=0",
        #status sMo = OptLp.Optimal
        andalso approx (1.0e~5, RealVector.sub (#x sMo, 0), 8.0)
        andalso approx (1.0e~5, RealVector.sub (#x sMo, 1), 2.0));
      Expect.that ("P4 Lazy-cut 5-city TSP exact opt = 10.0 & single cycle",
        #status sTsp = OptLp.Optimal andalso approx (1.0e~5, #objVal sTsp, 10.0)
        andalso !lazyCount >= 2 andalso List.length (findCycles (#x sTsp)) = 1);
      Expect.that ("P4 OptIis minimal [1, 2] verified",
        #isInfeasible iisRes andalso #isMinimal iisRes
        andalso #linCons iisRes = [1, 2] andalso OptIis.verifyIis (mInfLp, iisRes));
      Expect.that ("P4 OptDispatch Glop == Pdlp == MCF == Auto at 50.0",
        OptDispatch.selectBackend mTrans = OptDispatch.BackendMinCostFlow
        andalso approx (1.0e~6, #objVal sGlop, 50.0)
        andalso approx (1.0e~3, #objVal sPdlp, 50.0)
        andalso approx (1.0e~8, #objVal sMcf, 50.0)
        andalso approx (1.0e~8, #objVal sAuto, 50.0));
      Expect.that ("P4 Immutable session updateAndSolve 50.0 -> 40.0",
        approx (1.0e~6, #objVal sSess0, 50.0) andalso approx (1.0e~6, #objVal sSess1, 40.0));
      printRow ("P4 mathopt", "Ind + SOS2 + MultiObj + LazyTSP + IIS + Sess",
        "tsp=10, iis=[1,2], sess=50->40")
    end

  (* ---- P5: Vehicle Routing (TSP, CVRP, VRPTW, PDPTW + GLS/ILS + RoutingSat + Checker) ---- *)

  fun benchP5Routing () : unit =
    let
      fun distMatModel (nv : int, depot : int, mat : int list list) : RoutingIndex.t * RoutingModel.t =
        let
          val n = List.length mat
          val vmat = Vector.fromList (List.map (fn row => Vector.fromList (List.map ii row)) mat)
          val idx = RoutingIndex.createWithLimits RoutingLimits.strict {
            numNodes = n, numVehicles = nv,
            starts = Vector.tabulate (nv, fn _ => depot),
            ends = Vector.tabulate (nv, fn _ => depot)
          }
          fun arc (a, b) =
            Vector.sub (Vector.sub (vmat, RoutingIndex.indexToNode (idx, a)), RoutingIndex.indexToNode (idx, b))
          val m = RoutingModel.setArcCostEvaluatorOfAllVehicles arc (RoutingModel.emptyWithLimits RoutingLimits.strict idx)
        in (idx, m) end

      fun checkedOk (m : RoutingModel.t, sol : RoutingSolver.solution) : bool =
        let val rep = RoutingChecker.verifyWithSchedules (m, #routes sol, #schedules sol)
        in
          #feasible rep
          andalso (case #costs rep of SOME cb => #totalCost cb = #totalCost sol | NONE => false)
        end

      (* 5-node metric TSP: GLS vs RoutingSat exact vs GraphExact.exactTsp -> opt = 23 *)
      val tspMat = [
        [0, 5, 7, 5, 4],
        [5, 0, 5, 7, 4],
        [7, 5, 0, 5, 4],
        [5, 7, 5, 0, 4],
        [4, 4, 4, 4, 0]
      ]
      val (_, mTsp) = distMatModel (1, 0, tspMat)
      val glsParams : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.Savings,
        metaheuristic = RoutingSolver.GuidedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.1, glsResetOnNewBest = false,
        saInitialTemp = 0.0, saFinalTemp = 0.0, tabuTenure = 5,
        christofidesUseMinMatching = true, useCpSat = false,
        maxLsSteps = 600, maxSolutions = 80, seed = 0w42,
        limits = RoutingLimits.strict
      }
      val sTspGls = RoutingSolver.solve glsParams mTsp
      val sTspSat = RoutingSat.solveExact RoutingSat.strictOptions mTsp
      val tspEdges =
        let
          val vmat = Vector.fromList (List.map Vector.fromList tspMat)
        in
          List.concat (List.tabulate (5, fn u =>
            List.mapPartial (fn v =>
              if u = v then NONE
              else SOME {src = u, dst = v, weight = Real.fromInt (Vector.sub (Vector.sub (vmat, u), v)), directed = true})
              (List.tabulate (5, fn x => x))))
        end
      val tspG = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 5, edges = tspEdges}
      val tspExactOk =
        case GraphExact.exactTsp GraphLimits.strict (GraphCsr.fullView tspG) of
          SOME r => approx (1.0e~9, #cost r, 23.0)
        | NONE => false

      (* 6-node 2-vehicle CVRP with ParallelSavings + GLS *)
      val cvrpCoords = Vector.fromList [(0.0, 0.0), (2.0, 1.0), (3.0, 3.0), (1.0, 4.0), (~2.0, 2.0), (~3.0, ~1.0)]
      val idxCvrp = RoutingIndex.createWithLimits RoutingLimits.strict {
        numNodes = 6, numVehicles = 2,
        starts = Vector.fromList [0, 0], ends = Vector.fromList [0, 0]
      }
      fun cvrpDist (a, b) =
        let
          val (x1, y1) = Vector.sub (cvrpCoords, RoutingIndex.indexToNode (idxCvrp, a))
          val (x2, y2) = Vector.sub (cvrpCoords, RoutingIndex.indexToNode (idxCvrp, b))
          val dx = x1 - x2; val dy = y1 - y2
        in Real.toLargeInt IEEEReal.TO_NEAREST (10.0 * Math.sqrt (dx * dx + dy * dy)) end
      val cvrpDem = Vector.fromList [z0, ii 4, ii 5, ii 3, ii 4, ii 4]
      val mCvrp =
        RoutingModel.addDimension {
          name = "Capacity",
          transit = fn (a, _) => Vector.sub (cvrpDem, RoutingIndex.indexToNode (idxCvrp, a)),
          slackMax = z0, capacity = ii 12, fixStartCumulToZero = true
        }
        (RoutingModel.setArcCostEvaluatorOfAllVehicles cvrpDist
        (RoutingModel.setCoordinates cvrpCoords
          (RoutingModel.emptyWithLimits RoutingLimits.strict idxCvrp)))
      val sCvrp = RoutingSolver.solve {
        firstSolution = RoutingSolver.ParallelSavings,
        metaheuristic = RoutingSolver.GuidedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = NONE, glsLambda = 0.1, glsResetOnNewBest = false,
        saInitialTemp = 0.0, saFinalTemp = 0.0, tabuTenure = 5,
        christofidesUseMinMatching = true, useCpSat = false,
        maxLsSteps = 600, maxSolutions = 80, seed = 0w42,
        limits = RoutingLimits.strict
      } mCvrp

      (* 5-node 2-vehicle VRPTW + soft upper bound + span cost via ILS *)
      val twMat = [
        [0, 10, 15, 10, 15],
        [10, 0, 10, 20, 25],
        [15, 10, 0, 25, 20],
        [10, 20, 25, 0, 10],
        [15, 25, 20, 10, 0]
      ]
      val (idxTw, mTw0) = distMatModel (2, 0, twMat)
      val ti1 = valOf (RoutingIndex.nodeToIndex (idxTw, 1))
      val ti2 = valOf (RoutingIndex.nodeToIndex (idxTw, 2))
      val ti3 = valOf (RoutingIndex.nodeToIndex (idxTw, 3))
      val ti4 = valOf (RoutingIndex.nodeToIndex (idxTw, 4))
      val mVrptw =
        RoutingModel.setSpanCostCoefficientForAllVehicles ("Time", z1)
        (RoutingModel.setCumulSoftUpperBound ("Time", ti2, ii 25, ii 2)
        (RoutingModel.setCumulRange ("Time", ti4, ii 25, ii 60)
        (RoutingModel.setCumulRange ("Time", ti3, ii 10, ii 35)
        (RoutingModel.setCumulRange ("Time", ti2, ii 20, ii 50)
        (RoutingModel.setCumulRange ("Time", ti1, ii 10, ii 30)
        (RoutingModel.addDimension {
          name = "Time", transit = fn (a, b) => RoutingModel.arcCost (mTw0, 0, a, b),
          slackMax = ii 80, capacity = ii 100, fixStartCumulToZero = false
        } mTw0))))))
      val sVrptw = RoutingSolver.solve {
        firstSolution = RoutingSolver.Savings,
        metaheuristic = RoutingSolver.IteratedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = SOME {
          ruinStrategies = [RoutingSolver.RandomWalkRuin {numRemovedVisits = 2}],
          recreate = RoutingSolver.GlobalCheapestRecreate,
          improvePerturbed = true,
          acceptance = RoutingSolver.GreedyAcceptance {lateAcceptanceWindow = 2},
          maxIterations = 12
        },
        glsLambda = 0.1, glsResetOnNewBest = false,
        saInitialTemp = 0.0, saFinalTemp = 0.0, tabuTenure = 5,
        christofidesUseMinMatching = true, useCpSat = false,
        maxLsSteps = 400, maxSolutions = 60, seed = 0w19,
        limits = RoutingLimits.strict
      } mVrptw

      (* 5-node 2-vehicle PDPTW (LIFO + capacity): GLS vs exact RoutingSat *)
      val pdMat = [
        [0, 4, 8, 5, 9],
        [4, 0, 5, 3, 7],
        [8, 5, 0, 6, 4],
        [5, 3, 6, 0, 4],
        [9, 7, 4, 4, 0]
      ]
      val (idxPd, mPd0) = distMatModel (2, 0, pdMat)
      val p1 = valOf (RoutingIndex.nodeToIndex (idxPd, 1))
      val d1 = valOf (RoutingIndex.nodeToIndex (idxPd, 2))
      val p2 = valOf (RoutingIndex.nodeToIndex (idxPd, 3))
      val d2 = valOf (RoutingIndex.nodeToIndex (idxPd, 4))
      val pdDem = Vector.fromList [z0, ii 3, ii ~3, ii 4, ii ~4]
      val mPdptw =
        RoutingModel.setPickupAndDeliveryPolicyOfAllVehicles RoutingModel.PdLifo
        (RoutingModel.addPickupAndDelivery {pickup = p2, delivery = d2, policy = RoutingModel.PdLifo}
        (RoutingModel.addPickupAndDelivery {pickup = p1, delivery = d1, policy = RoutingModel.PdLifo}
        (RoutingModel.addDimension {
          name = "Cap",
          transit = fn (a, _) => Vector.sub (pdDem, RoutingIndex.indexToNode (idxPd, a)),
          slackMax = z0, capacity = ii 7, fixStartCumulToZero = true
        } mPd0)))
      val sPdGls = RoutingSolver.solve glsParams mPdptw
      val sPdSat = RoutingSat.solveExact RoutingSat.strictOptions mPdptw
    in
      Expect.that ("P5 TSP GLS == RoutingSat == GraphExact == 23 & checked",
        #status sTspSat = RoutingSolver.Optimal andalso tspExactOk
        andalso #totalCost sTspGls = ii 23 andalso #totalCost sTspSat = ii 23
        andalso checkedOk (mTsp, sTspGls) andalso checkedOk (mTsp, sTspSat));
      Expect.that ("P5 CVRP ParallelSavings+GLS checked", checkedOk (mCvrp, sCvrp));
      Expect.that ("P5 VRPTW ILS checked", checkedOk (mVrptw, sVrptw));
      Expect.that ("P5 PDPTW LIFO GLS >= exact RoutingSat & both checked",
        #status sPdSat = RoutingSolver.Optimal
        andalso checkedOk (mPdptw, sPdGls) andalso checkedOk (mPdptw, sPdSat)
        andalso IntInf.>= (#totalCost sPdGls, #totalCost sPdSat));
      printRow ("P5 routing", "TSP + CVRP + VRPTW(ILS) + PDPTW(GLS/Sat)",
        "tsp=23, cvrp=" ^ IntInf.toString (#totalCost sCvrp)
        ^ ", pdptw=" ^ IntInf.toString (#totalCost sPdSat))
    end

  (* ---- P6: CombOpt (Knapsack 6 algs, CFT SetCover, ArcFlow VBP+2D, Schedule, QAP) ---- *)

  fun benchP6CombOpt () : unit =
    let
      val strict = CombOptLimits.strict

      (* Knapsack: all 6 OR-Tools algorithms agree on 12-item 1D + 2D multi-dim *)
      val knap1d : Knapsack.problem = {
        profits = Vector.fromList (List.map ii [360, 83, 59, 130, 431, 67, 230, 52, 93, 125, 670, 892]),
        weights = Vector.fromList [Vector.fromList (List.map ii [7, 0, 30, 22, 80, 94, 11, 81, 70, 64, 59, 18])],
        capacities = Vector.fromList [ii 250]
      }
      val knapAlgs = [
        Knapsack.BruteForce,
        Knapsack.BranchAndBound64,
        Knapsack.DynamicProgramming,
        Knapsack.DivideAndConquer,
        Knapsack.MultiDimBranchAndBound,
        Knapsack.CpSat,
        Knapsack.Milp
      ]
      fun runK a = Knapsack.solve {algorithm = a, useReduction = true, maxNodes = 50000, limits = strict} knap1d
      val kRef = runK Knapsack.DynamicProgramming
      val allKAgree = List.all (fn a =>
        let
          val s = runK a
          val rep = Knapsack.checkSolution (knap1d, #selected s)
        in
          #status s = Knapsack.Optimal andalso #profit s = #profit kRef
          andalso #feasible rep andalso #profit rep = #profit kRef
        end) knapAlgs
      val knap2d : Knapsack.problem = {
        profits = Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
        weights = Vector.fromList [
          Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
          Vector.fromList (List.map ii [1, 1, 1, 1, 1, 1, 1, 1, 1])
        ],
        capacities = Vector.fromList [ii 34, ii 4]
      }
      val k2dBb = Knapsack.solve {algorithm = Knapsack.MultiDimBranchAndBound, useReduction = true, maxNodes = 20000, limits = strict} knap2d
      val k2dCp = Knapsack.solve {algorithm = Knapsack.CpSat, useReduction = true, maxNodes = 20000, limits = strict} knap2d
      val k2dOk =
        #status k2dBb = Knapsack.Optimal andalso #profit k2dBb = ii 30
        andalso #status k2dCp = Knapsack.Optimal andalso #profit k2dCp = ii 30
        andalso #feasible (Knapsack.checkSolution (knap2d, #selected k2dBb))

      (* SetCover: Caprara-Fischetti-Toth Lagrangian dual + exact MILP & CP-SAT *)
      val scModel = SetCover.fromSubsets strict {
        name = "bench_sc",
        numElements = SOME 6,
        subsets = [
          (4.0, [0, 1, 2]), (5.0, [2, 3, 4]), (3.0, [0, 3]),
          (3.0, [1, 4]), (2.0, [2, 5]), (4.0, [3, 4, 5]), (6.0, [0, 1, 5])
        ],
        capacities = []
      }
      fun runSc k = SetCover.solve {
        solver = k, maxIterations = 250, glsLambda = 0.25, tabuTenure = 5,
        pruneAfter = true, cft = SetCover.defaultCftOptions, limits = strict
      } scModel
      val scCft = runSc SetCover.Cft
      val scMip = runSc SetCover.ExactMilp
      val scCp = runSc SetCover.ExactCpSat
      val scCftRep = SetCover.checkSolution (scModel, #selected scCft)

      (* BinPack: Brandao-Pedroso Arc-Flow 2D VBP (CpSat == Milp) + 2D orthogonal packing *)
      val vbpProb : BinPack.vbp_problem = {
        name = "vbp2d",
        resourceCapacity = Vector.fromList [ii 10, ii 10],
        resourceNames = Vector.fromList ["cpu", "ram"],
        items = Vector.fromList [
          {name = "cpu", resourceUsage = Vector.fromList [ii 7, ii 2], numCopies = 2,
           numOptionalCopies = 0, maxCopiesPerBin = 1, penaltyPerMissingCopy = 0.0},
          {name = "ram", resourceUsage = Vector.fromList [ii 2, ii 7], numCopies = 2,
           numOptionalCopies = 1, maxCopiesPerBin = 1, penaltyPerMissingCopy = 0.5}
        ],
        maxBins = 0, costPerBin = SOME 1.0
      }
      val vbpCp = BinPack.solveVbp {backend = BinPack.VbpCpSat, limits = strict} vbpProb
      val vbpMip = BinPack.solveVbp {backend = BinPack.VbpMilp, limits = strict} vbpProb
      val vbpRep = BinPack.checkVbpSolution (vbpProb, #bins vbpCp)

      val p2dProb : BinPack.pack2d_problem = {
        name = "tile6x6", binWidth = ii 6, binHeight = ii 6,
        items = Vector.fromList [
          {shapes = Vector.fromList [{width = ii 4, height = ii 4}], value = z1, demand = 1},
          {shapes = Vector.fromList [{width = ii 6, height = ii 2}, {width = ii 2, height = ii 6}], value = z1, demand = 1},
          {shapes = Vector.fromList [{width = ii 4, height = ii 2}], value = z1, demand = 1}
        ],
        maxBins = SOME 2
      }
      val p2dSol = BinPack.solve2d {limits = strict} p2dProb
      val p2dRep = BinPack.check2dSolution (p2dProb, #placements p2dSol)

      (* Schedule: 3x3 JSSP (makespan 11) + multi-mode RCPSP (makespan 4) *)
      val jsspProb = CombOptCodec.parseJssp strict
        ("instance mini3x3\n3 3\n0 3 1 2 2 2\n0 2 2 1 1 4\n1 4 2 3 0 0\n")
      val jsspSol = Schedule.solveJobShop {horizonOverride = NONE, limits = strict} jsspProb
      val jsspRep = Schedule.checkJobShopSolution (jsspProb, jsspSol)

      val rcpspProb : Schedule.rcpsp_problem = {
        name = "rcpsp_mm4",
        resources = Vector.fromList [
          {maxCapacity = 4, minCapacity = 0, renewable = true, unitCost = 0},
          {maxCapacity = 5, minCapacity = 0, renewable = false, unitCost = 0}
        ],
        tasks = Vector.fromList [
          {successors = Vector.fromList [1, 2],
           recipes = Vector.fromList [{duration = 0, demands = Vector.fromList [], resources = Vector.fromList []}],
           successorDelays = Vector.fromList []},
          {successors = Vector.fromList [3],
           recipes = Vector.fromList [
             {duration = 2, demands = Vector.fromList [3, 4], resources = Vector.fromList [0, 1]},
             {duration = 4, demands = Vector.fromList [2, 1], resources = Vector.fromList [0, 1]}
           ],
           successorDelays = Vector.fromList []},
          {successors = Vector.fromList [3],
           recipes = Vector.fromList [
             {duration = 2, demands = Vector.fromList [3, 4], resources = Vector.fromList [0, 1]},
             {duration = 4, demands = Vector.fromList [2, 1], resources = Vector.fromList [0, 1]}
           ],
           successorDelays = Vector.fromList []},
          {successors = Vector.fromList [],
           recipes = Vector.fromList [{duration = 0, demands = Vector.fromList [], resources = Vector.fromList []}],
           successorDelays = Vector.fromList []}
        ],
        isConsumerProducer = false, isResourceInvestment = false, isRcpspMax = false,
        deadline = ~1, horizon = 20, releaseDate = 0, dueDate = 0, tardinessCost = 0,
        mpmTime = 0, seed = z0, basedata = ""
      }
      val rcpspSol = Schedule.solveRcpsp {horizonOverride = NONE, limits = strict} rcpspProb
      val rcpspRep = Schedule.checkRcpspSolution (rcpspProb, rcpspSol)

      (* QAP: 4-facility ExactCpSat == ExactMilp == RobustTabu *)
      val qapProb : Qap.problem = {
        name = "qap4", n = 4,
        weights = Vector.fromList [
          Vector.fromList [z0, ii 5, ii 2, z0],
          Vector.fromList [ii 5, z0, ii 3, z1],
          Vector.fromList [ii 2, ii 3, z0, ii 4],
          Vector.fromList [z0, z1, ii 4, z0]
        ],
        distances = Vector.fromList [
          Vector.fromList [z0, z1, ii 2, ii 3],
          Vector.fromList [z1, z0, z1, ii 2],
          Vector.fromList [ii 2, z1, z0, z1],
          Vector.fromList [ii 3, ii 2, z1, z0]
        ],
        bestKnown = NONE
      }
      val qCp = Qap.solve {
        algorithm = Qap.ExactCpSat, maxIterations = 5000,
        tabuMinTenure = 0, tabuMaxTenure = 0, numRestarts = 1, limits = strict
      } qapProb
      val qMip = Qap.solve {
        algorithm = Qap.ExactMilp, maxIterations = 5000,
        tabuMinTenure = 0, tabuMaxTenure = 0, numRestarts = 1, limits = strict
      } qapProb
      val (qTabu, _) = Qap.solveWithRng {
        algorithm = Qap.RobustTabu, maxIterations = 200,
        tabuMinTenure = 0, tabuMaxTenure = 0, numRestarts = 3, limits = strict
      } (Random.fromSeed 0w42) qapProb
    in
      Expect.that ("P6 Knapsack all 6 algorithms (1D & 2D) agree & verified", allKAgree andalso k2dOk);
      Expect.that ("P6 SetCover CFT dual <= ExactMilp == ExactCpSat & feasible",
        #status scMip = SetCover.Optimal andalso #status scCp = SetCover.Optimal
        andalso approx (1.0e~6, #cost scMip, #cost scCp)
        andalso #lowerBound scCft <= #cost scMip + 1.0e~6
        andalso #cost scCft + 1.0e~6 >= #cost scMip
        andalso #feasible scCftRep);
      Expect.that ("P6 BinPack ArcFlow VBP(CpSat==Milp=2.5) & 2D-BP(1 bin) verified",
        #status vbpCp = BinPack.Optimal andalso #status vbpMip = BinPack.Optimal
        andalso approx (1.0e~6, #objectiveValue vbpCp, 2.5)
        andalso approx (1.0e~6, #objectiveValue vbpMip, 2.5)
        andalso #feasible vbpRep
        andalso #status p2dSol = BinPack.Optimal andalso #numBinsUsed p2dSol = 1 andalso #feasible p2dRep);
      Expect.that ("P6 Schedule JSSP(11) & multi-mode RCPSP(4) verified",
        #status jsspSol = Schedule.Optimal andalso #makespan jsspSol = ii 11 andalso #feasible jsspRep
        andalso #status rcpspSol = Schedule.Optimal andalso #makespan rcpspSol = ii 4 andalso #feasible rcpspRep);
      Expect.that ("P6 QAP ExactCpSat == ExactMilp == RobustTabu & verified",
        #status qCp = Qap.Optimal andalso #status qMip = Qap.Optimal
        andalso #cost qCp = #cost qMip andalso #cost qCp = #cost qTabu
        andalso #feasible (Qap.checkSolution (qapProb, #permutation qCp)));
      printRow ("P6 combopt", "Knap(6) + CFT-SC + ArcFlow/2D + Sched + QAP",
        "knap=" ^ IntInf.toString (#profit kRef) ^ ", sc=" ^ fmtFix (#cost scMip)
        ^ ", vbp=2.5, qap=" ^ IntInf.toString (#cost qCp))
    end

  fun printHeader () : unit = (
    print "Google OR-Tools v10.0 Optimization Benchmark Suite (Deterministic -O2 --count)\n";
    print ("| " ^ padR (12, "Pillar") ^ " | " ^ padR (46, "Workload") ^ " | Verified Invariants |\n");
    print ("|" ^ CharVector.tabulate (14, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (48, fn _ => #"-")
           ^ "|-------------------------------------------------------|\n")
  )

  val tests =
    Test.describe "math/ortools_bench" [
      Test.it "header" printHeader,
      Test.it "p0/sat-flow-fd-ranges-pwl" benchP0Foundations,
      Test.it "p1/glop-sifting-warmstart-pdlp" benchP1GlopPdlp,
      Test.it "p2/cpsat-presolve-nauty-cuts-proto" benchP2CpSatCore,
      Test.it "p3/cpsat-jssp-rcpsp-2d-portfolio-bop-fzn" benchP3CpSatGlobals,
      Test.it "p4/mathopt-ind-sos2-multiobj-callback-iis-dispatch" benchP4MathOpt,
      Test.it "p5/routing-tsp-cvrp-vrptw-pdptw-sat-checker" benchP5Routing,
      Test.it "p6/combopt-knapsack-setcover-binpack-sched-qap" benchP6CombOpt
    ]
end

structure OrToolsBenchMain =
  Main (struct val name = "math/ortools_bench" val tests = OrToolsBench.tests end)

val () = OrToolsBenchMain.main ()
