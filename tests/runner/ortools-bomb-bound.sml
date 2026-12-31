(* Pillar 7 (P7.M3) 16 MiB fixed-heap bomb-resistance proof for the Google
   OR-Tools v10.0 optimization & combinatorial roadmap (`math/@ortools-bomb-bound`):
   verifies all 6 adversarial bomb families across the new and extended
   OR-Tools libraries terminate cleanly with structured status values or typed
   `<Lib>Error` exceptions inside `--heap-size 16777216 --heap-limit 16777216`
   with zero uncaught exceptions and zero VM OOM aborts:
     1. logic-sat: huge DIMACS/OPB/WCNF byte & header var/clause bombs,
        pigeonhole PHP(16, 15) conflict cap (`maxConflicts`), malformed and
        out-of-range DRAT/LRAT proof steps & byte bombs
     2. graph-exact: oversized flow/matching/assignment node and arc counts
        guarded by `GraphLimits.strict`, negative-cost cycle min-cost flow
        inputs, invalid vertex indices and TSP / Hamiltonian-path /
        Christofides size & step caps in `GraphExact`
     3. math-opt-and-io: Klee-Minty / iteration-capped simplex (`OptLp`),
        tight PDLP KKT-pass cap (`OptPdlp`), oversized `.lp`/`.sol`/
        `MPModelProto`/`ModelProto`/`ModelUpdateProto` byte & length-prefix
        bombs (`OptCodec`/`OptProto`), contradictory IIS deletion budget cap
        (`OptIis`), and malformed `ModelUpdate` variable/constraint IDs
     4. math-cpsat-and-io: huge `CpModelProto` variable/constraint/table/
        domain & length-prefix bombs under `CpSatLimits.strict`, deeply nested
        FlatZinc `.fzn` expressions & huge byte/range/variable bombs
        (`FlatZinc.parse` / `FlatZinc.flatten`), hard unsatisfiable
        AllDifferent & scheduling instances capped by `maxConflicts`,
        zero-size 2D point/line-box corner cases (`NoOverlap2D`), and `Bop`
        oversized variable/constraint bombs
     5. math-routing-and-io: infeasible tight VRPTW and PDPTW precedence
        cycles & disjoint vehicle masks, oversized TSPLIB/CVRPLIB/Solomon
        byte & node bombs (`RoutingCodec`/`RoutingProto`), and bounded
        GLS/ILS step caps (`RoutingLimits.strict`)
     6. math-combopt-and-io: huge-capacity knapsack DP guarded by
        `CombOptLimits.strict.maxCapacityDp` and `maxBytes` (routing cleanly
        to `DivideAndConquer` / `Auto` or raising `LimitExceeded`),
        infeasible uncovered-element Set Cover, explosive multi-D Arc-Flow
        state spaces capped pre-allocation by `maxArcFlowStates`, cyclic
        RCPSP & JSSP precedence graphs (`CyclicGraph`), and oversized
        Beasley/PSPLIB/QAPLIB & `CombOptProto` byte & length-prefix bombs

   Exact `tests/runner/tools.sml` `boundSpecs` library list:
     ["collections", "tensor", "sparse", "fd", "logic/sat",
      "graph", "graph/exact", "math/opt", "math/opt/io",
      "math/cpsat", "math/cpsat/io", "math/routing", "math/routing/io",
      "math/combopt", "math/combopt/io"] *)
structure OrToolsBombBound =
struct
  val ii : int -> IntInf.int = IntInf.fromInt
  val z0 : IntInf.int = ii 0
  val z1 : IntInf.int = ii 1

  val posInfVal : real = Real.posInf
  val negInfVal : real = Real.negInf
  val nanVal : real = 0.0 / 0.0

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun bytesOf (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  fun spMat (r : int, c : int, entries : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = entries}

  fun expectCond (label : string, cond : bool) : bool =
    if cond then true
    else (print ("FAIL " ^ label ^ ": condition false\n"); false)

  fun expectSat (label : string, codes : SatError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn SatError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectGraph (label : string, codes : GraphError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn GraphError.GraphError {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectOpt (label : string, codes : OptError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn OptError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectCpSat (label : string, codes : CpSatError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn CpSatError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectRouting (label : string, codes : RoutingError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn RoutingError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectCombOpt (label : string, codes : CombOptError.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn CombOptError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  (* ---- Bomb 1: lib/logic/sat ---- *)

  fun testBomb1LogicSat () : bool =
    let
      val tinySatLim : SatCore.limits = {
        maxVars = 16,
        maxClauses = 32,
        maxTotalLits = 128,
        maxConflicts = 64,
        maxDecisions = 256,
        maxBytes = ii 256
      }

      (* 1a. Huge DIMACS / OPB / WCNF byte bombs and header var/clause caps *)
      val bigDimacs = "p cnf 4 40\n" ^ BombHarness.repeatStr ("1 -2 3 0\n", 40)
      val c1 = expectSat ("sat-dimacs-maxBytes-bomb", [SatError.LimitExceeded],
        fn () => SatCore.parseDimacs tinySatLim bigDimacs)

      val c2 = expectSat ("sat-dimacs-strict-maxVars-header-bomb", [SatError.LimitExceeded],
        fn () => SatCore.parseDimacs SatCore.strictLimits "p cnf 10000000 1\n1 0\n")

      val c3 = expectSat ("sat-dimacs-strict-maxClauses-header-bomb", [SatError.LimitExceeded],
        fn () => SatCore.parseDimacs SatCore.strictLimits "p cnf 2 999999\n1 0\n")

      val bigOpb = "* #variable= 3 #constraint= 25\n" ^ BombHarness.repeatStr ("+1 x1 +1 x2 >= 1 ;\n", 25)
      val c4 = expectSat ("sat-opb-maxBytes-bomb", [SatError.LimitExceeded],
        fn () => SatPb.parseOpb tinySatLim bigOpb)

      val bigWcnf = "c wcnf bomb\n" ^ BombHarness.repeatStr ("1 1 -2 0\n", 40)
      val c5 = expectSat ("sat-wcnf-maxBytes-bomb", [SatError.LimitExceeded],
        fn () => SatMax.parseWcnf tinySatLim bigWcnf)

      val c6 = expectSat ("sat-validateCnf-strict-maxVars", [SatError.LimitExceeded],
        fn () => SatCore.validateCnf SatCore.strictLimits {numVars = 50000, clauses = Vector.fromList []})

      (* 1b. Pigeonhole PHP(16, 15) conflict cap (`maxConflicts = 40`) *)
      fun mkPhp (pigeons : int, holes : int) : SatCore.cnf =
        let
          fun vid (p, h) = (p - 1) * holes + h
          val al =
            List.tabulate (pigeons, fn p =>
              Vector.fromList (List.tabulate (holes, fn h => vid (p + 1, h + 1))))
          val am =
            List.concat
              (List.tabulate (holes, fn h =>
                List.concat
                  (List.tabulate (pigeons, fn p1 =>
                    List.tabulate (pigeons - p1 - 1, fn d =>
                      Vector.fromList [~(vid (p1 + 1, h + 1)), ~(vid (p1 + 2 + d, h + 1))])))))
        in
          {numVars = pigeons * holes, clauses = Vector.fromList (al @ am)}
        end
      val php1615 = mkPhp (16, 15)
      val phpOpts : SatCore.options = {
        restarts = SatCore.GlucoseLbd {window = 50, ratio = 0.8},
        inprocessing = false,
        phaseSaving = true,
        proofMode = SatCore.LogNone,
        limits = {
          maxVars = #maxVars SatCore.strictLimits,
          maxClauses = #maxClauses SatCore.strictLimits,
          maxTotalLits = #maxTotalLits SatCore.strictLimits,
          maxConflicts = 40,
          maxDecisions = 5000,
          maxBytes = #maxBytes SatCore.strictLimits
        }
      }
      val phpRes = SatCore.solve phpOpts php1615
      val c7 = expectCond ("sat-php16-15-maxConflicts-cap",
        case phpRes of
          SatCore.Unknown {conflicts, ...} => conflicts <= 45
        | SatCore.Unsat {conflicts, ...} => conflicts <= 45
        | SatCore.Sat _ => false)

      (* 1c. Malformed / out-of-range DRAT and LRAT proof steps & byte bombs *)
      val smallUnsat : SatCore.cnf = {
        numVars = 2,
        clauses = Vector.fromList [
          Vector.fromList [1, 2],
          Vector.fromList [1, ~2],
          Vector.fromList [~1, 2],
          Vector.fromList [~1, ~2]
        ]
      }
      val c8 = expectCond ("sat-drat-zero-and-oob-lit-rejected",
        (case SatProof.checkDrat (smallUnsat, [SatCore.DratAdd (Vector.fromList [0])]) of
           SatProof.Invalid _ => true
         | SatProof.Valid _ => false)
        andalso
        (case SatProof.checkDrat (smallUnsat, [SatCore.DratAdd (Vector.fromList [3000000]),
                                               SatCore.DratAdd (Vector.fromList [])]) of
           SatProof.Invalid _ => true
         | SatProof.Valid _ => false))

      val badLratNonMono : SatCore.lrat_step list = [
        SatCore.LratAdd {id = 2, clause = Vector.fromList [1], hints = [1, 2]},
        SatCore.LratAdd {id = 5, clause = Vector.fromList [], hints = [2, 3, 4]}
      ]
      val badLratOobHint : SatCore.lrat_step list = [
        SatCore.LratAdd {id = 5, clause = Vector.fromList [1], hints = [999999]},
        SatCore.LratAdd {id = 6, clause = Vector.fromList [], hints = [5, 3, 4]}
      ]
      val c9 = expectCond ("sat-lrat-bad-id-and-oob-hint-rejected",
        (case SatProof.checkLrat (smallUnsat, badLratNonMono) of
           SatProof.Invalid _ => true
         | SatProof.Valid _ => false)
        andalso
        (case SatProof.checkLrat (smallUnsat, badLratOobHint) of
           SatProof.Invalid _ => true
         | SatProof.Valid _ => false))

      val c10 = expectSat ("sat-drat-parse-maxBytes-and-syntax", [SatError.LimitExceeded],
        fn () => SatProof.parseDrat tinySatLim (BombHarness.repeatStr ("1 2 0\n", 60)))
        andalso expectSat ("sat-lrat-parse-maxBytes", [SatError.LimitExceeded],
        fn () => SatProof.parseLrat tinySatLim (BombHarness.repeatStr ("5 1 0 1 2 0\n", 30)))
        andalso expectSat ("sat-drat-parse-unterminated", [SatError.CodecError],
        fn () => SatProof.parseDrat SatCore.strictLimits "1 2\n")
        andalso expectSat ("sat-lrat-parse-unterminated", [SatError.CodecError],
        fn () => SatProof.parseLrat SatCore.strictLimits "5 1 0 1 2\n")
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9 andalso c10
    end

  (* ---- Bomb 2: lib/graph & lib/graph/exact ---- *)

  fun testBomb2GraphExact () : bool =
    let
      val strict = GraphLimits.strict
      val tightGraphLim : GraphLimits.limits = {
        maxNodes = 16,
        maxEdges = 8,
        maxCrossings = 16,
        maxIsoStates = 64,
        exactBudget = {maxNodes = 16, maxSteps = 50, maxPivots = 16}
      }

      (* 2a. Oversized nodeCount (> maxNodes = 50000) rejected pre-allocation *)
      val c1 = expectGraph ("graph-maxFlowPR-strict-maxNodes", [GraphError.LimitExceeded],
        fn () => GraphFlowInt.maxFlowPushRelabel strict {
          nodeCount = 100000, arcs = Vector.fromList [], source = 0, sink = 1
        })
        andalso expectGraph ("graph-maxFlowDinic-strict-maxNodes", [GraphError.LimitExceeded],
        fn () => GraphFlowInt.maxFlowDinic strict {
          nodeCount = 100000, arcs = Vector.fromList [], source = 0, sink = 1
        })
        andalso expectGraph ("graph-minCostFlow-strict-maxNodes", [GraphError.LimitExceeded],
        fn () => GraphFlowInt.minCostFlow strict {
          nodeCount = 100000, arcs = Vector.fromList [], supply = Vector.fromList [], allowMaxFlow = false
        })

      val c2 = expectGraph ("graph-lsa-strict-maxNodes", [GraphError.LimitExceeded],
        fn () => GraphMatchInt.linearSumAssignment strict {
          nodeCount = 100000, arcs = Vector.fromList []
        })
        andalso expectGraph ("graph-mcpm-strict-maxNodes", [GraphError.LimitExceeded],
        fn () => GraphMatchInt.minCostPerfectMatching strict {
          nodeCount = 100000, edges = Vector.fromList []
        })

      (* 2b. Oversized arc counts guarded by tight maxEdges *)
      val arcs12 = Vector.tabulate (12, fn i => {src = i mod 4, dst = (i + 1) mod 4, capacity = ii 5})
      val assignArcs12 = Vector.tabulate (12, fn i => {left = i mod 4, right = (i + 1) mod 4, cost = ii (i + 1)})
      val c3 = expectGraph ("graph-maxFlow-maxEdges-cap", [GraphError.LimitExceeded],
        fn () => GraphFlowInt.maxFlowPushRelabel tightGraphLim {
          nodeCount = 4, arcs = arcs12, source = 0, sink = 3
        })
        andalso expectGraph ("graph-lsa-maxEdges-cap", [GraphError.LimitExceeded],
        fn () => GraphMatchInt.linearSumAssignment tightGraphLim {
          nodeCount = 4, arcs = assignArcs12
        })

      (* 2c. Negative-cost cycle + negative self-loop min-cost flow terminates cleanly *)
      val negCycArcs = Vector.fromList [
        {src = 0, dst = 1, capacity = ii 5, unitCost = ii ~4},
        {src = 1, dst = 2, capacity = ii 4, unitCost = ii 1},
        {src = 2, dst = 0, capacity = ii 6, unitCost = ii 1},
        {src = 0, dst = 0, capacity = ii 3, unitCost = ii ~5}
      ]
      val rNegCyc = GraphFlowInt.minCostFlow strict {
        nodeCount = 3,
        arcs = negCycArcs,
        supply = Vector.fromList [z0, z0, z0],
        allowMaxFlow = false
      }
      val c4 = expectCond ("graph-mcf-neg-cycle-bounded-optimal",
        #status rNegCyc = GraphFlowInt.Optimal andalso #totalCost rNegCyc = ii ~23)

      val c5 = expectGraph ("graph-mcf-negative-capacity-rejected", [GraphError.InvalidArgument],
        fn () => GraphFlowInt.minCostFlow strict {
          nodeCount = 2,
          arcs = Vector.fromList [{src = 0, dst = 1, capacity = ii ~3, unitCost = z1}],
          supply = Vector.fromList [z0, z0],
          allowMaxFlow = false
        })
        andalso expectGraph ("graph-flow-oob-node-rejected", [GraphError.InvalidNode],
        fn () => GraphFlowInt.maxFlowPushRelabel strict {
          nodeCount = 3,
          arcs = Vector.fromList [{src = 0, dst = 9, capacity = ii 5}],
          source = 0, sink = 2
        })

      (* 2d. GraphExact invalid vertex indices, TSP step cap, HamPath vertex cap, Christofides cap *)
      val complete8Edges =
        List.concat (List.tabulate (8, fn u =>
          List.mapPartial (fn v =>
            if u = v then NONE
            else SOME {src = u, dst = v, weight = 1.0 + Real.fromInt ((u * 7 + v * 3) mod 11), directed = true})
            (List.tabulate (8, fn x => x))))
      val g8 = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 8, edges = complete8Edges}
      val vw8 = GraphCsr.fullView g8

      val c6 = expectGraph ("graphExact-hampath-oob-start", [GraphError.InvalidNode],
        fn () => GraphExact.exactHamiltonianPath strict (vw8, SOME 99, NONE))
        andalso expectGraph ("graphExact-hampath-neg-end", [GraphError.InvalidNode],
        fn () => GraphExact.exactHamiltonianPath strict (vw8, NONE, SOME ~1))

      val c7 = expectGraph ("graphExact-exactTsp-maxSteps-cap", [GraphError.BudgetExceeded],
        fn () => GraphExact.exactTsp tightGraphLim vw8)

      val cyc19Edges = List.tabulate (19, fn i => {src = i, dst = (i + 1) mod 19, weight = 1.0, directed = true})
      val g19 = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 19, edges = cyc19Edges}
      val c8 = expectGraph ("graphExact-hampath-19nodes-size-cap", [GraphError.BudgetExceeded],
        fn () => GraphExact.exactHamiltonianPath strict (GraphCsr.fullView g19, SOME 0, NONE))

      val c9 = expectGraph ("graphExact-christofides-2000-maxEdges-cap", [GraphError.LimitExceeded],
        fn () => GraphExact.christofides strict {useMinMatching = true} (2000, fn _ => 1.0))
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9
    end

  (* ---- Bomb 3: lib/math/opt & lib/math/opt/io ---- *)

  fun testBomb3MathOptAndIo () : bool =
    let
      (* 3a. Klee-Minty deformed cube (n = 10) capped by tight simplex maxIter = 3 *)
      val nKm = 10
      fun powReal (b : real, k : int) : real =
        if k <= 0 then 1.0 else b * powReal (b, k - 1)
      val kmTrips =
        let
          fun rowLoop (i, acc) =
            if i >= nKm then acc
            else
              let
                fun colLoop (j, a2) =
                  if j > i then a2
                  else if j = i then colLoop (j + 1, (i, j, 1.0) :: a2)
                  else colLoop (j + 1, (i, j, 2.0 * powReal (2.0, i - 1 - j)) :: a2)
              in rowLoop (i + 1, colLoop (0, acc)) end
        in rowLoop (0, []) end
      val lpKm : OptLp.problem = {
        sense = OptLp.Maximize,
        c = RealVector.tabulate (nKm, fn j => powReal (2.0, nKm - 1 - j)),
        objOffset = 0.0,
        a = spMat (nKm, nKm, kmTrips),
        rowLower = RealVector.tabulate (nKm, fn _ => negInfVal),
        rowUpper = RealVector.tabulate (nKm, fn i => powReal (5.0, i)),
        colLower = RealVector.tabulate (nKm, fn _ => 0.0),
        colUpper = RealVector.tabulate (nKm, fn _ => posInfVal)
      }
      val kmSol = OptLp.solve {
        method = OptLp.PrimalSimplex,
        presolve = false,
        scale = false,
        crossover = false,
        tolFeas = 1.0e~9,
        tolOpt = 1.0e~9,
        tolGap = 1.0e~9,
        maxIter = 3,
        refactorFreq = 20,
        limits = OptLimits.strict
      } lpKm
      val c1 = expectCond ("opt-lp-kleeminty-maxIter-cap",
        (#status kmSol = OptLp.MaxIter orelse #status kmSol = OptLp.Optimal)
        andalso #iterations kmSol <= 3)

      val c2 = expectOpt ("opt-lp-strict-maxVars-cap", [OptError.LimitExceeded],
        fn () => OptLp.solve {
          method = OptLp.DualSimplex, presolve = false, scale = false, crossover = false,
          tolFeas = 1.0e~8, tolOpt = 1.0e~8, tolGap = 1.0e~8,
          maxIter = 100, refactorFreq = 20, limits = OptLimits.strict
        } {
          sense = OptLp.Minimize,
          c = RealVector.tabulate (1200, fn _ => 1.0),
          objOffset = 0.0,
          a = spMat (1, 1200, [(0, 0, 1.0)]),
          rowLower = rv [0.0], rowUpper = rv [1.0],
          colLower = RealVector.tabulate (1200, fn _ => 0.0),
          colUpper = RealVector.tabulate (1200, fn _ => 1.0)
        })

      (* 3b. Tight PDLP KKT-pass cap & oversized variable cap *)
      val smallPdlp : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = rv [~3.0, ~2.0],
        objOffset = 0.0,
        a = spMat (3, 2, [(0, 0, 2.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.0), (2, 0, 1.0)]),
        rowLower = rv [negInfVal, negInfVal, negInfVal],
        rowUpper = rv [100.0, 80.0, 40.0],
        colLower = rv [0.0, 0.0],
        colUpper = rv [posInfVal, posInfVal]
      }
      val dPdlp = OptPdlp.defaultOptions
      val tightKktOpts : OptPdlp.options = {
        norm = #norm dPdlp,
        epsPrimalAbs = 1.0e~12,
        epsPrimalRel = 1.0e~12,
        epsDualAbs = 1.0e~12,
        epsDualRel = 1.0e~12,
        epsGapAbs = 1.0e~12,
        epsGapRel = 1.0e~12,
        epsPrimalInfeas = #epsPrimalInfeas dPdlp,
        epsDualInfeas = #epsDualInfeas dPdlp,
        stepRule = OptPdlp.ConstantStep,
        restartScheme = OptPdlp.NoRestart,
        ruizIters = 5,
        usePockChambolle = true,
        pockChambolleAlpha = 1.0,
        halpernWeight = 0.0,
        maxIter = 1000,
        maxKktPasses = 4,
        checkInterval = 64,
        limits = OptLimits.strict
      }
      val sKkt = OptPdlp.solve tightKktOpts smallPdlp
      val c3 = expectCond ("opt-pdlp-maxKktPasses-cap",
        #status sKkt = OptLp.MaxIter andalso #kktPasses sKkt <= 4)

      val c4 = expectOpt ("opt-pdlp-strict-maxVars-cap", [OptError.LimitExceeded],
        fn () => OptPdlp.solve {
          norm = #norm dPdlp,
          epsPrimalAbs = #epsPrimalAbs dPdlp, epsPrimalRel = #epsPrimalRel dPdlp,
          epsDualAbs = #epsDualAbs dPdlp, epsDualRel = #epsDualRel dPdlp,
          epsGapAbs = #epsGapAbs dPdlp, epsGapRel = #epsGapRel dPdlp,
          epsPrimalInfeas = #epsPrimalInfeas dPdlp, epsDualInfeas = #epsDualInfeas dPdlp,
          stepRule = #stepRule dPdlp, restartScheme = #restartScheme dPdlp,
          ruizIters = 2, usePockChambolle = true, pockChambolleAlpha = 1.0,
          halpernWeight = 0.0, maxIter = 50, maxKktPasses = 50, checkInterval = 16,
          limits = OptLimits.strict
        } {
          sense = OptLp.Minimize, q = NONE,
          c = RealVector.tabulate (1200, fn _ => 1.0),
          objOffset = 0.0,
          a = SparseMat.empty TensorDtype.f64 (1, 1200),
          rowLower = rv [0.0], rowUpper = rv [1.0],
          colLower = RealVector.tabulate (1200, fn _ => 0.0),
          colUpper = RealVector.tabulate (1200, fn _ => 1.0)
        })

      (* 3c. Oversized .lp / .sol / MPModelProto / ModelProto / ModelUpdateProto byte & length-prefix bombs *)
      val tinyOptLim : OptLimits.t = {
        maxVars = 64, maxCons = 64, maxNnz = 256, maxSdpDim = 8,
        maxIter = 100, maxFuncEvals = 100, maxBbNodes = 64,
        maxBytes = ii 128
      }
      val bigLpTxt = "Minimize\n obj: x0\nSubject To\n" ^ BombHarness.repeatStr (" c: x0 + x1 <= 10\n", 15) ^ "End\n"
      val bigSolTxt = "=obj= 42.0\n" ^ BombHarness.repeatStr ("x0 1.0\n", 30)
      val c5 = expectOpt ("optcodec-lp-maxBytes-bomb", [OptError.LimitExceeded],
        fn () => OptCodec.parseLp tinyOptLim bigLpTxt)
        andalso expectOpt ("optcodec-sol-maxBytes-bomb", [OptError.LimitExceeded],
        fn () => OptCodec.parseSol tinyOptLim bigSolTxt)

      val giantMpLenBomb = bytesOf [0x1A, 0x80, 0x80, 0x80, 0x80, 0x01]
      val giantMoLenBomb = bytesOf [0x12, 0x80, 0x80, 0x80, 0x80, 0x01]
      val c6 = expectOpt ("optproto-mpmodel-giant-len-bomb", [OptError.LimitExceeded],
        fn () => OptProto.decodeMpModel OptLimits.strict giantMpLenBomb)
        andalso expectOpt ("optproto-mathopt-model-giant-len-bomb", [OptError.LimitExceeded],
        fn () => OptProto.decodeMathOptModel OptLimits.strict giantMoLenBomb)
        andalso expectOpt ("optproto-mathopt-update-giant-len-bomb", [OptError.LimitExceeded],
        fn () => OptProto.decodeMathOptUpdateRaw OptLimits.strict giantMoLenBomb)
        andalso expectOpt ("optproto-mathopt-result-giant-len-bomb", [OptError.LimitExceeded],
        fn () => OptProto.decodeMathOptResult OptLimits.strict giantMoLenBomb)

      val mSmall =
        OptModel.addLinCon {name = "c0", coeffs = [(0, 1.0), (1, 1.0)], lower = negInfVal, upper = 10.0}
        (OptModel.setLinObj {coeffs = rv [1.0, 2.0], offset = 0.0}
        (OptModel.addVars {count = 2, names = SOME ["x0", "x1"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous}
          (OptModel.empty ())))
      val tiny10Lim : OptLimits.t = {
        maxVars = 64, maxCons = 64, maxNnz = 256, maxSdpDim = 8,
        maxIter = 100, maxFuncEvals = 100, maxBbNodes = 64,
        maxBytes = ii 10
      }
      val encMp = OptProto.encodeMpModel mSmall
      val encMo = OptProto.encodeMathOptModel mSmall
      val encUpd = OptProto.encodeMathOptUpdate (mSmall, [OptModel.UpdateVarBounds {idx = 0, lower = 1.0, upper = 4.0}])
      val c7 = expectOpt ("optproto-mpmodel-maxBytes", [OptError.LimitExceeded],
        fn () => OptProto.decodeMpModel tiny10Lim encMp)
        andalso expectOpt ("optproto-mathopt-model-maxBytes", [OptError.LimitExceeded],
        fn () => OptProto.decodeMathOptModel tiny10Lim encMo)
        andalso expectOpt ("optproto-mathopt-update-maxBytes", [OptError.LimitExceeded],
        fn () => OptProto.decodeMathOptUpdateRaw tiny10Lim encUpd)

      (* 3d. Contradictory IIS deletion budget cap (`OptIis`) *)
      val mInfMilp =
        OptModel.addLinCon {name = "r3", coeffs = [(0, 1.0), (1, 1.0)], lower = negInfVal, upper = 20.0}
        (OptModel.addLinCon {name = "le_half", coeffs = [(0, 2.0)], lower = negInfVal, upper = 1.0}
        (OptModel.addLinCon {name = "ge_half", coeffs = [(0, 2.0)], lower = 1.0, upper = posInfVal}
        (OptModel.addLinCon {name = "r0", coeffs = [(1, 1.0)], lower = 1.0, upper = posInfVal}
        (OptModel.addVars {count = 1, names = SOME ["x1"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        (OptModel.addVars {count = 1, names = SOME ["x0"], lower = 0.0, upper = 10.0, kind = OptModel.Integer}
          (OptModel.empty ()))))))
      val iisCap = OptIis.compute {maxIter = 2, limits = OptLimits.strict} mInfMilp
      val c8 = expectCond ("opt-iis-deletion-budget-cap",
        #isInfeasible iisCap andalso OptIis.verifyIis (mInfMilp, iisCap))
        andalso expectOpt ("opt-iis-zero-maxIter-rejected", [OptError.InvalidConfig],
        fn () => OptIis.compute {maxIter = 0, limits = OptLimits.strict} mInfMilp)

      (* 3e. Malformed ModelUpdate variable / constraint IDs *)
      val c9 = expectOpt ("opt-modelupdate-oob-var-id", [OptError.ShapeMismatch, OptError.InvalidModel],
        fn () => OptModel.applyEdits [OptModel.UpdateVarBounds {idx = 999, lower = 0.0, upper = 1.0}] mSmall)
        andalso expectOpt ("opt-modelupdate-oob-con-id", [OptError.ShapeMismatch, OptError.InvalidModel],
        fn () => OptModel.applyEdits [OptModel.UpdateLinConBounds {conIdx = 999, lower = 0.0, upper = 1.0}] mSmall)
        andalso expectOpt ("opt-modelupdate-neg-delete-var", [OptError.ShapeMismatch, OptError.InvalidModel],
        fn () => OptModel.applyEdits [OptModel.DeleteVar ~1] mSmall)
        andalso expectOpt ("opt-modelupdate-nonfinite-bound", [OptError.NonFiniteInput],
        fn () => OptModel.applyEdits [OptModel.UpdateVarBounds {idx = 0, lower = nanVal, upper = 5.0}] mSmall)
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5
      andalso c6 andalso c7 andalso c8 andalso c9
    end

  (* ---- Bomb 4: lib/math/cpsat & lib/math/cpsat/io ---- *)

  fun testBomb4MathCpSatAndIo () : bool =
    let
      val strict = CpSatLimits.strict
      val tightCpLim : CpSatLimits.t = {
        maxVars = 4,
        maxConstraints = 4,
        maxBoolLiterals = 64,
        maxDomainIntervals = 5,
        maxConflicts = 15,
        maxBranches = 200,
        maxLpSolves = 4,
        maxPresolvePasses = 2,
        maxBytes = ii 48
      }

      (* 4a. Huge CpModelProto length-prefix, var, constraint, domain, and table bombs *)
      val giantCpLenBomb = bytesOf [0x12, 0x80, 0x80, 0x80, 0x80, 0x01]
      val giantBopLenBomb = bytesOf [0x0A, 0x80, 0x80, 0x80, 0x80, 0x01]
      val c1 = expectCpSat ("cpsat-proto-model-giant-len-bomb", [CpSatError.LimitExceeded],
        fn () => CpSatProto.decodeModel strict giantCpLenBomb)
        andalso expectCpSat ("cpsat-proto-response-giant-len-bomb", [CpSatError.LimitExceeded],
        fn () => CpSatProto.decodeResponse strict giantCpLenBomb)
        andalso expectCpSat ("cpsat-proto-bop-giant-len-bomb", [CpSatError.LimitExceeded],
        fn () => CpSatProto.decodeBooleanProblem strict giantBopLenBomb)

      (* 6 empty IntegerVariableProto entries (tag 0x12 len 0) > maxVars = 4 *)
      val varBombBytes = bytesOf [0x12, 0x00, 0x12, 0x00, 0x12, 0x00, 0x12, 0x00, 0x12, 0x00, 0x12, 0x00]
      (* 6 empty ConstraintProto entries (tag 0x1A len 0) > maxConstraints = 4 *)
      val conBombBytes = bytesOf [0x1A, 0x00, 0x1A, 0x00, 0x1A, 0x00, 0x1A, 0x00, 0x1A, 0x00, 0x1A, 0x00]
      val varConLim : CpSatLimits.t = {
        maxVars = 4, maxConstraints = 4, maxBoolLiterals = 100,
        maxDomainIntervals = 5, maxConflicts = 50, maxBranches = 200,
        maxLpSolves = 4, maxPresolvePasses = 2, maxBytes = ii 4096
      }
      val c2 = expectCpSat ("cpsat-proto-maxVars-bomb", [CpSatError.LimitExceeded],
        fn () => CpSatProto.decodeModel varConLim varBombBytes)
        andalso expectCpSat ("cpsat-proto-maxConstraints-bomb", [CpSatError.LimitExceeded],
        fn () => CpSatProto.decodeModel varConLim conBombBytes)

      (* Domain interval bomb (20 disjoint intervals > maxDomainIntervals = 5) *)
      val dom20 = FdDomain.fromFlatIntervals
        (List.concat (List.tabulate (20, fn k => [ii (2 * k), ii (2 * k)])))
      val (_, mDom20) = CpModel.addVar {name = "d20", domain = dom20} (CpModel.empty ())
      val dom20Bytes = CpSatProto.encodeModel mDom20
      val c3 = expectCpSat ("cpsat-proto-maxDomainIntervals-bomb", [CpSatError.LimitExceeded],
        fn () => CpSatProto.decodeModel varConLim dom20Bytes)
        andalso expectCpSat ("cpsat-model-maxDomainIntervals-bomb", [CpSatError.LimitExceeded],
        fn () => CpModel.addVar {name = "d20", domain = dom20} (CpModel.withLimits (varConLim, CpModel.empty ())))

      (* Table constraint payload exceeding tight maxBytes *)
      val (tv0, tm1) = CpModel.addIntVar {name = "t0", min = z0, max = ii 100} (CpModel.empty ())
      val (tv1, tm2) = CpModel.addIntVar {name = "t1", min = z0, max = ii 100} tm1
      val tableVals = Vector.fromList (List.concat (List.tabulate (40, fn k => [ii k, ii (k + 1)])))
      val (_, tm3) = CpModel.addConstraintWith {
        name = "big_table", enforcementLiterals = [],
        kind = CpModel.Table {
          exprs = Vector.fromList [CpModel.varExpr tv0, CpModel.varExpr tv1],
          values = tableVals,
          negated = false
        }
      } tm2
      val tableBytes = CpSatProto.encodeModel tm3
      val c4 = expectCpSat ("cpsat-proto-table-maxBytes-bomb", [CpSatError.LimitExceeded],
        fn () => CpSatProto.decodeModel tightCpLim tableBytes)

      (* 4b. Deeply nested FlatZinc expressions & huge byte/range/var bombs *)
      val deepFzn = "array [1..1] of int: a = " ^ BombHarness.repeatStr ("[", 80) ^ "; solve satisfy;"
      val bigFznBytes = BombHarness.repeatStr ("var 0..1: x; ", 20) ^ "solve satisfy;"
      val hugeRangeFzn = "var set of 1..500000: s; solve satisfy;"
      val c5 = expectCpSat ("cpsat-flatzinc-deep-nesting", [CpSatError.LimitExceeded],
        fn () => FlatZinc.parse strict deepFzn)
        andalso expectCpSat ("cpsat-flatzinc-maxBytes-bomb", [CpSatError.LimitExceeded],
        fn () => FlatZinc.parse tightCpLim bigFznBytes)
        andalso expectCpSat ("cpsat-flatzinc-huge-set-range-bomb", [CpSatError.LimitExceeded],
        fn () => FlatZinc.flatten strict (FlatZinc.parse strict hugeRangeFzn))

      (* 4c. Hard unsatisfiable AllDifferent & scheduling instances capped by maxConflicts *)
      fun addIntVars (0, _, _, acc, m) = (List.rev acc, m)
        | addIntVars (k, lo, hi, acc, m) =
            let val (v, m') = CpModel.addIntVar {name = "v" ^ Int.toString k, min = ii lo, max = ii hi} m
            in addIntVars (k - 1, lo, hi, v :: acc, m') end
      val (adVs, adM1) = addIntVars (6, 1, 5, [], CpModel.empty ())
      val (_, adM2) = CpModel.addConstraintWith {
        name = "php_ad", enforcementLiterals = [],
        kind = CpModel.AllDiff (Vector.fromList (List.map CpModel.varExpr adVs))
      } adM1
      val capLim : CpSatLimits.t = {
        maxVars = #maxVars strict, maxConstraints = #maxConstraints strict,
        maxBoolLiterals = #maxBoolLiterals strict, maxDomainIntervals = #maxDomainIntervals strict,
        maxConflicts = 15, maxBranches = 200, maxLpSolves = 4, maxPresolvePasses = 2,
        maxBytes = #maxBytes strict
      }
      val capSolveOpts : CpSolver.options = {
        presolve = false, symmetry = false, probing = false,
        useLp = false, useCuts = false, maxCutRounds = 0,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE,
        fillTightenedDomains = false, randomSeed = 0w42,
        limits = capLim
      }
      val rAd = CpSolver.solve capSolveOpts adM2

      (* Tight-horizon unsatisfiable 4-job 2-machine scheduling instance *)
      fun buildHardUnsatSched () : CpModel.t =
        let
          fun addTask (dur, hi, m) =
            let
              val (s, m1) = CpModel.addIntVar {name = "s", min = z0, max = ii (hi - dur)} m
              val (e, m2) = CpModel.addIntVar {name = "e", min = ii dur, max = ii hi} m1
              val (iv, m3) = CpModel.addInterval {
                name = "iv", enforcementLiterals = [],
                start = CpModel.varExpr s, size = CpModel.constExpr (ii dur), endExpr = CpModel.varExpr e
              } m2
            in (s, e, iv, m3) end
          fun addJobs (0, m, m0Ivs, m1Ivs) = (m, m0Ivs, m1Ivs)
            | addJobs (j, m, m0Ivs, m1Ivs) =
                let
                  val (_, e0, iv0, m1) = addTask (3, 10, m)
                  val (s1, _, iv1, m2) = addTask (3, 10, m1)
                  val (_, m3) = CpModel.addLinear {
                    vars = [e0, s1], coeffs = [z1, ii ~1],
                    domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite z0)
                  } m2
                in addJobs (j - 1, m3, iv0 :: m0Ivs, iv1 :: m1Ivs) end
          val (sm1, m0Ivs, m1Ivs) = addJobs (4, CpModel.empty (), [], [])
          val (_, sm2) = CpModel.addConstraintWith {
            name = "mach0", enforcementLiterals = [], kind = CpModel.NoOverlap (Vector.fromList m0Ivs)
          } sm1
          val (_, sm3) = CpModel.addConstraintWith {
            name = "mach1", enforcementLiterals = [], kind = CpModel.NoOverlap (Vector.fromList m1Ivs)
          } sm2
        in sm3 end
      val rSched = CpSolver.solve capSolveOpts (buildHardUnsatSched ())

      (* Hard PHP(7, 6) BoolOr clauses in CpModel guaranteed to hit maxConflicts = 15 *)
      fun buildPhpCp (pigeons : int, holes : int) : CpModel.t =
        let
          fun addB (0, m) = m
            | addB (k, m) = addB (k - 1, #2 (CpModel.addBoolVar ("p" ^ Int.toString k) m))
          val m1 = addB (pigeons * holes, CpModel.empty ())
          fun vid (p, h) = p * holes + h
          fun addAl (p, m) =
            if p >= pigeons then m
            else addAl (p + 1, #2 (CpModel.addBoolOr (List.tabulate (holes, fn h => vid (p, h))) m))
          val m2 = addAl (0, m1)
          fun addAm (h, p1, p2, m) =
            if h >= holes then m
            else if p1 >= pigeons then addAm (h + 1, 0, 1, m)
            else if p2 >= pigeons then addAm (h, p1 + 1, p1 + 2, m)
            else
              addAm (h, p1, p2 + 1,
                #2 (CpModel.addBoolOr [CpModel.notLit (vid (p1, h)), CpModel.notLit (vid (p2, h))] m))
        in addAm (0, 0, 1, m2) end
      val rPhpCp = CpSolver.solve capSolveOpts (buildPhpCp (7, 6))
      val c6 = expectCond ("cpsat-alldiff-sched-php-unsat-capped",
        (#status rAd = CpSolver.Infeasible orelse #status rAd = CpSolver.Unknown)
        andalso (#status rSched = CpSolver.Infeasible orelse #status rSched = CpSolver.Unknown)
        andalso (#status rPhpCp = CpSolver.Unknown orelse #status rPhpCp = CpSolver.Infeasible)
        andalso IntInf.<= (#numConflicts (#stats rPhpCp), ii 25))

      (* 4d. Zero-size 2D point-box and line-box corner cases *)
      val (px, zp1) = CpModel.addIntVar {name = "px", min = z1, max = ii 4} (CpModel.empty ())
      val (bx, zp2) = CpModel.addInterval {
        name = "bx", enforcementLiterals = [],
        start = CpModel.constExpr z0, size = CpModel.constExpr (ii 4), endExpr = CpModel.constExpr (ii 4)
      } zp1
      val (by, zp3) = CpModel.addInterval {
        name = "by", enforcementLiterals = [],
        start = CpModel.constExpr z0, size = CpModel.constExpr (ii 4), endExpr = CpModel.constExpr (ii 4)
      } zp2
      val (ptx, zp4) = CpModel.addInterval {
        name = "ptx", enforcementLiterals = [],
        start = CpModel.varExpr px, size = CpModel.constExpr z0, endExpr = CpModel.varExpr px
      } zp3
      val (pty, zp5) = CpModel.addInterval {
        name = "pty", enforcementLiterals = [],
        start = CpModel.constExpr (ii 2), size = CpModel.constExpr z0, endExpr = CpModel.constExpr (ii 2)
      } zp4
      val (_, zp6) = CpModel.addConstraintWith {
        name = "pt2d", enforcementLiterals = [],
        kind = CpModel.NoOverlap2D {xIntervals = Vector.fromList [bx, ptx], yIntervals = Vector.fromList [by, pty]}
      } zp5
      val rPt = CpSolver.solve capSolveOpts zp6

      val (ly, zl1) = CpModel.addIntVar {name = "ly", min = z1, max = ii 3} (CpModel.empty ())
      val (lbx, zl2) = CpModel.addInterval {
        name = "lbx", enforcementLiterals = [],
        start = CpModel.constExpr z0, size = CpModel.constExpr (ii 4), endExpr = CpModel.constExpr (ii 4)
      } zl1
      val (lby, zl3) = CpModel.addInterval {
        name = "lby", enforcementLiterals = [],
        start = CpModel.constExpr z0, size = CpModel.constExpr (ii 4), endExpr = CpModel.constExpr (ii 4)
      } zl2
      val (lnx, zl4) = CpModel.addInterval {
        name = "lnx", enforcementLiterals = [],
        start = CpModel.constExpr z0, size = CpModel.constExpr (ii 4), endExpr = CpModel.constExpr (ii 4)
      } zl3
      val (lny, zl5) = CpModel.addInterval {
        name = "lny", enforcementLiterals = [],
        start = CpModel.varExpr ly, size = CpModel.constExpr z0, endExpr = CpModel.varExpr ly
      } zl4
      val (_, zl6) = CpModel.addConstraintWith {
        name = "line2d", enforcementLiterals = [],
        kind = CpModel.NoOverlap2D {xIntervals = Vector.fromList [lbx, lnx], yIntervals = Vector.fromList [lby, lny]}
      } zl5
      val rLine = CpSolver.solve capSolveOpts zl6
      val c7 = expectCond ("cpsat-zero-size-2d-point-and-line-corners",
        #status rPt = CpSolver.Optimal
        andalso Vector.sub (#solution rPt, px) = ii 4
        andalso CpModelChecker.checkSolution (zp6, #solution rPt) = NONE
        andalso #status rLine = CpSolver.Infeasible)

      (* 4e. BOP oversized variable and constraint bombs *)
      val bopStrictOpts : Bop.options = {
        maxConflicts = 200, maxIterations = 100,
        useSat = true, useLp = true, useLocalSearch = true,
        useLns = false, useComplete = true, randomSeed = 0w1,
        limits = strict
      }
      val bopHugeVars : Bop.problem = {
        name = "bop_huge_vars", numVars = 3000,
        varNames = Vector.fromList [], constraints = [],
        objective = NONE, assignment = NONE, originalNumVars = NONE
      }
      val bopTightOpts : Bop.options = {
        maxConflicts = 200, maxIterations = 100,
        useSat = true, useLp = true, useLocalSearch = true,
        useLns = false, useComplete = true, randomSeed = 0w1,
        limits = varConLim
      }
      val bopManyCons : Bop.problem = {
        name = "bop_many_cons", numVars = 2,
        varNames = Vector.fromList [],
        constraints = List.tabulate (8, fn i => {
          name = "c" ^ Int.toString i,
          literals = Vector.fromList [Bop.posLit 0, Bop.posLit 1],
          coefficients = Vector.fromList [z1, z1],
          lowerBound = SOME z1, upperBound = NONE
        }),
        objective = NONE, assignment = NONE, originalNumVars = NONE
      }
      val c8 = expectCpSat ("cpsat-bop-strict-maxVars-bomb", [CpSatError.LimitExceeded],
        fn () => Bop.solve bopStrictOpts bopHugeVars)
        andalso expectCpSat ("cpsat-bop-maxConstraints-bomb", [CpSatError.LimitExceeded],
        fn () => Bop.solve bopTightOpts bopManyCons)
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6 andalso c7 andalso c8
    end

  (* ---- Bomb 5: lib/math/routing & lib/math/routing/io ---- *)

  fun testBomb5MathRoutingAndIo () : bool =
    let
      val strict = RoutingLimits.strict

      (* 5a. Infeasible tight VRPTW & PDPTW precedence cycles *)
      val idx3 = RoutingIndex.createWithLimits strict {
        numNodes = 3, numVehicles = 1,
        starts = Vector.fromList [0], ends = Vector.fromList [0]
      }
      val v1 = valOf (RoutingIndex.nodeToIndex (idx3, 1))
      val v2 = valOf (RoutingIndex.nodeToIndex (idx3, 2))
      fun constArc (a, b) = if a = b then z0 else ii 20
      val mTightVrptw =
        RoutingModel.setCumulRange ("Time", v2, z0, ii 15)
        (RoutingModel.setCumulRange ("Time", v1, z0, ii 15)
        (RoutingModel.addDimension {
           name = "Time", transit = constArc, slackMax = ii 10,
           capacity = ii 50, fixStartCumulToZero = true
         }
        (RoutingModel.setArcCostEvaluatorOfAllVehicles constArc
          (RoutingModel.emptyWithLimits strict idx3))))
      val strictParams : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.Automatic,
        metaheuristic = RoutingSolver.GreedyDescent,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.1,
        glsResetOnNewBest = false,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 5,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 100,
        maxSolutions = 20,
        seed = 0w42,
        limits = strict
      }
      val sTight = RoutingSolver.solve strictParams mTightVrptw
      val c1 = expectCond ("routing-tight-vrptw-infeasible",
        #status sTight = RoutingSolver.Infeasible orelse #status sTight = RoutingSolver.Fail)

      (* Cyclic PDPTW precedence: v1 before v2 AND v2 before v1 *)
      val mPdCycle =
        RoutingModel.addPickupAndDelivery {pickup = v2, delivery = v1, policy = RoutingModel.PdNoOrder}
        (RoutingModel.addPickupAndDelivery {pickup = v1, delivery = v2, policy = RoutingModel.PdNoOrder}
        (RoutingModel.setArcCostEvaluatorOfAllVehicles constArc
          (RoutingModel.emptyWithLimits strict idx3)))
      val sCycle = RoutingSolver.solve strictParams mPdCycle
      val c2 = expectCond ("routing-pdptw-precedence-cycle-infeasible",
        #status sCycle = RoutingSolver.Infeasible orelse #status sCycle = RoutingSolver.Fail)

      (* Disjoint allowed vehicles on P&D pair *)
      val idx2v = RoutingIndex.createWithLimits strict {
        numNodes = 3, numVehicles = 2,
        starts = Vector.fromList [0, 0], ends = Vector.fromList [0, 0]
      }
      val p1 = valOf (RoutingIndex.nodeToIndex (idx2v, 1))
      val d1 = valOf (RoutingIndex.nodeToIndex (idx2v, 2))
      val mDisjointPd =
        RoutingModel.setAllowedVehiclesForIndex (d1, [1])
        (RoutingModel.setAllowedVehiclesForIndex (p1, [0])
        (RoutingModel.addPickupAndDelivery {pickup = p1, delivery = d1, policy = RoutingModel.PdNoOrder}
        (RoutingModel.setArcCostEvaluatorOfAllVehicles constArc
          (RoutingModel.emptyWithLimits strict idx2v))))
      val sDisj = RoutingSolver.solve strictParams mDisjointPd
      val c3 = expectCond ("routing-pdptw-disjoint-vehicles-infeasible",
        #status sDisj = RoutingSolver.Infeasible orelse #status sDisj = RoutingSolver.Fail)

      (* 5b. Oversized TSPLIB / CVRPLIB / Solomon byte & node bombs + RoutingProto length bomb *)
      val c4 = expectRouting ("routing-tsplib-strict-maxNodes-bomb", [RoutingError.LimitExceeded],
        fn () => RoutingCodec.parseTsplib strict "NAME : bomb\nDIMENSION : 100000\nEDGE_WEIGHT_TYPE : EUC_2D\nEOF\n")
        andalso expectRouting ("routing-cvrplib-strict-maxNodes-bomb", [RoutingError.LimitExceeded],
        fn () => RoutingCodec.parseCvrplib strict NONE
          "NAME : bomb-k2\nTYPE : CVRP\nDIMENSION : 100000\nEDGE_WEIGHT_TYPE : EUC_2D\nCAPACITY : 10\nEOF\n")

      val tinyRoutLim : RoutingLimits.t = {
        maxNodes = 4, maxVehicles = 4, maxDimensions = 4, maxDisjunctions = 4,
        maxLsSteps = 20, maxSolutions = 10, maxIlsIters = 3, maxBytes = ii 128
      }
      val bigSolText =
        "SOL_BOMB\n\nVEHICLE\nNUMBER CAPACITY\n2 20\n\nCUSTOMER\n"
        ^ "CUST NO. XCOORD. YCOORD. DEMAND READY TIME DUE DATE SERVICE TIME\n"
        ^ BombHarness.repeatStr ("1 2 3 4 0 100 5\n", 15)
      val c5 = expectRouting ("routing-solomon-maxBytes-bomb", [RoutingError.LimitExceeded],
        fn () => RoutingCodec.parseSolomon tinyRoutLim bigSolText)
        andalso expectRouting ("routing-index-strict-maxNodes-bomb", [RoutingError.LimitExceeded],
        fn () => RoutingIndex.createWithLimits strict {
          numNodes = 1000, numVehicles = 2,
          starts = Vector.fromList [0, 0], ends = Vector.fromList [0, 0]
        })

      val giantRoutLenBomb = bytesOf [0x12, 0x80, 0x80, 0x80, 0x80, 0x01]
      val encParams = RoutingProto.encodeSearchParameters strictParams
      val tinyBytesRoutLim : RoutingLimits.t = {
        maxNodes = 16, maxVehicles = 4, maxDimensions = 4, maxDisjunctions = 8,
        maxLsSteps = 20, maxSolutions = 10, maxIlsIters = 3, maxBytes = ii 8
      }
      val c6 = expectRouting ("routing-proto-params-giant-len-bomb", [RoutingError.LimitExceeded],
        fn () => RoutingProto.decodeSearchParameters strict giantRoutLenBomb)
        andalso expectRouting ("routing-proto-ils-giant-len-bomb", [RoutingError.LimitExceeded],
        fn () => RoutingProto.decodeIlsParameters strict giantRoutLenBomb)
        andalso expectRouting ("routing-proto-params-maxBytes-bomb", [RoutingError.LimitExceeded],
        fn () => RoutingProto.decodeSearchParameters tinyBytesRoutLim encParams)

      (* 5c. Bounded GLS & ILS step caps enforced by tight RoutingLimits.t *)
      val nTsp = 7
      val idx7 = RoutingIndex.createWithLimits strict {
        numNodes = nTsp, numVehicles = 1,
        starts = Vector.fromList [0], ends = Vector.fromList [0]
      }
      fun tspArc (a, b) =
        let
          val u = RoutingIndex.indexToNode (idx7, a)
          val w = RoutingIndex.indexToNode (idx7, b)
        in if u = w then z0 else ii (3 + ((u * 5 + w * 7) mod 19)) end
      val mTsp7 = RoutingModel.setArcCostEvaluatorOfAllVehicles tspArc
        (RoutingModel.emptyWithLimits strict idx7)
      val tightStepLim : RoutingLimits.t = {
        maxNodes = 16, maxVehicles = 4, maxDimensions = 4, maxDisjunctions = 8,
        maxLsSteps = 15, maxSolutions = 10, maxIlsIters = 2, maxBytes = ii 4096
      }
      val sGlsCap = RoutingSolver.solve {
        firstSolution = RoutingSolver.PathCheapestArc,
        metaheuristic = RoutingSolver.GuidedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.2, glsResetOnNewBest = false,
        saInitialTemp = 0.0, saFinalTemp = 0.0, tabuTenure = 5,
        christofidesUseMinMatching = true, useCpSat = false,
        maxLsSteps = 100000, maxSolutions = 1000, seed = 0w7,
        limits = tightStepLim
      } mTsp7
      val sIlsCap = RoutingSolver.solve {
        firstSolution = RoutingSolver.Savings,
        metaheuristic = RoutingSolver.IteratedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = SOME {
          ruinStrategies = [RoutingSolver.RandomWalkRuin {numRemovedVisits = 3}],
          recreate = RoutingSolver.LocalCheapestRecreate,
          improvePerturbed = true,
          acceptance = RoutingSolver.GreedyAcceptance {lateAcceptanceWindow = 1},
          maxIterations = 5000
        },
        glsLambda = 0.1, glsResetOnNewBest = false,
        saInitialTemp = 0.0, saFinalTemp = 0.0, tabuTenure = 5,
        christofidesUseMinMatching = true, useCpSat = false,
        maxLsSteps = 100000, maxSolutions = 1000, seed = 0w7,
        limits = tightStepLim
      } mTsp7
      val c7 = expectCond ("routing-gls-and-ils-step-caps",
        #feasible (RoutingChecker.verify (mTsp7, #routes sGlsCap))
        andalso #lsSteps sGlsCap <= 20
        andalso #feasible (RoutingChecker.verify (mTsp7, #routes sIlsCap)))
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6 andalso c7
    end

  (* ---- Bomb 6: lib/math/combopt & lib/math/combopt/io ---- *)

  fun testBomb6MathCombOptAndIo () : bool =
    let
      val strict = CombOptLimits.strict

      (* 6a. Huge-capacity knapsack DP guarded by maxCapacityDp & maxBytes, routing cleanly *)
      val hugeCapProb : Knapsack.problem = {
        profits = Vector.fromList [ii 10, ii 20, ii 30],
        weights = Vector.fromList [Vector.fromList [ii 100000, ii 200000, ii 300000]],
        capacities = Vector.fromList [ii 500000]
      }
      val c1 = expectCombOpt ("combopt-knapsack-dp-maxCapacityDp-cap", [CombOptError.LimitExceeded],
        fn () => Knapsack.solve {
          algorithm = Knapsack.DynamicProgramming, useReduction = true, maxNodes = 1000, limits = strict
        } hugeCapProb)
        andalso expectCombOpt ("combopt-knapsack-dc-maxCapacityDp-cap", [CombOptError.LimitExceeded],
        fn () => Knapsack.solve {
          algorithm = Knapsack.DivideAndConquer, useReduction = true, maxNodes = 1000, limits = strict
        } hugeCapProb)

      val autoHuge = Knapsack.solve {
        algorithm = Knapsack.Auto, useReduction = true, maxNodes = 10000, limits = strict
      } hugeCapProb
      (* Medium capacity where O(n*C) DP bit-table exceeds tight maxBytes = 1024 while O(C+n) DivideAndConquer succeeds *)
      val medBytesLim : CombOptLimits.t = {
        maxItems = 64, maxCapacityDp = 8000, maxArcFlowStates = 128,
        maxSubsets = 64, maxElements = 64, maxJobs = 32, maxTasks = 64,
        maxHorizon = 1000, maxQapN = 16, maxIterations = 5000, maxBytes = ii 1024
      }
      val medCapProb : Knapsack.problem = {
        profits = Vector.tabulate (16, fn i => ii (10 + i * 3)),
        weights = Vector.fromList [Vector.tabulate (16, fn i => ii (400 + i * 50))],
        capacities = Vector.fromList [ii 4000]
      }
      val dcSol = Knapsack.solve {
        algorithm = Knapsack.DivideAndConquer, useReduction = false, maxNodes = 1000, limits = medBytesLim
      } medCapProb
      val c2 = expectCond ("combopt-knapsack-auto-and-dc-safe",
        #status autoHuge = Knapsack.Optimal andalso #profit autoHuge = ii 50
        andalso #status dcSol = Knapsack.Optimal
        andalso #feasible (Knapsack.checkSolution (medCapProb, #selected dcSol)))
        andalso expectCombOpt ("combopt-knapsack-dp-table-maxBytes-cap", [CombOptError.LimitExceeded],
        fn () => Knapsack.solve {
          algorithm = Knapsack.DynamicProgramming, useReduction = false, maxNodes = 1000, limits = medBytesLim
        } medCapProb)

      (* 6b. Infeasible uncovered-element Set Cover *)
      val mUncov = SetCover.fromSubsets strict {
        name = "uncovered_elem",
        numElements = SOME 4,
        subsets = [(2.0, [0, 1]), (3.0, [1, 2])],
        capacities = []
      }
      val sUncov = SetCover.solve {
        solver = SetCover.Cft, maxIterations = 200, glsLambda = 0.25,
        tabuTenure = 5, pruneAfter = true, cft = SetCover.defaultCftOptions, limits = strict
      } mUncov
      val c3 = expectCond ("combopt-setcover-uncovered-infeasible",
        #status sUncov = SetCover.Infeasible)

      (* 6c. Explosive multi-D Arc-Flow state spaces capped pre-allocation by maxArcFlowStates *)
      val tinyAfLim : CombOptLimits.t = {
        maxItems = #maxItems strict, maxCapacityDp = #maxCapacityDp strict,
        maxArcFlowStates = 12,
        maxSubsets = #maxSubsets strict, maxElements = #maxElements strict,
        maxJobs = #maxJobs strict, maxTasks = #maxTasks strict,
        maxHorizon = #maxHorizon strict, maxQapN = #maxQapN strict,
        maxIterations = #maxIterations strict, maxBytes = #maxBytes strict
      }
      val afBomb2d : BinPack.vbp_problem = {
        name = "af_bomb_2d",
        resourceCapacity = Vector.fromList [ii 50, ii 50],
        resourceNames = Vector.fromList [],
        items = Vector.tabulate (10, fn i => {
          name = "", resourceUsage = Vector.fromList [ii (i + 3), ii (13 - i)],
          numCopies = 3, numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0
        }),
        maxBins = 0, costPerBin = NONE
      }
      val afBomb3d : BinPack.vbp_problem = {
        name = "af_bomb_3d",
        resourceCapacity = Vector.fromList [ii 40, ii 40, ii 40],
        resourceNames = Vector.fromList [],
        items = Vector.tabulate (12, fn i => {
          name = "",
          resourceUsage = Vector.fromList [ii (2 + (i mod 5)), ii (3 + ((i * 2) mod 5)), ii (2 + ((i * 3) mod 5))],
          numCopies = 5, numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0
        }),
        maxBins = 0, costPerBin = NONE
      }
      val c4 = expectCombOpt ("combopt-arcflow-2d-tiny-cap", [CombOptError.LimitExceeded],
        fn () => BinPack.buildArcFlowGraph tinyAfLim afBomb2d)
        andalso expectCombOpt ("combopt-arcflow-solveVbp-cap", [CombOptError.LimitExceeded],
        fn () => BinPack.solveVbp {backend = BinPack.VbpAuto, limits = tinyAfLim} afBomb2d)
        andalso expectCombOpt ("combopt-arcflow-3d-strict-cap", [CombOptError.LimitExceeded],
        fn () => BinPack.buildArcFlowGraph strict afBomb3d)

      (* 6d. Cyclic RCPSP & JSSP precedence graphs (`CyclicGraph`) *)
      val cyclicRcpsp : Schedule.rcpsp_problem = {
        name = "cyclic_rcpsp",
        resources = Vector.fromList [{maxCapacity = 4, minCapacity = 0, renewable = true, unitCost = 0}],
        tasks = Vector.fromList [
          {successors = Vector.fromList [1],
           recipes = Vector.fromList [{duration = 1, demands = Vector.fromList [], resources = Vector.fromList []}],
           successorDelays = Vector.fromList []},
          {successors = Vector.fromList [2],
           recipes = Vector.fromList [{duration = 1, demands = Vector.fromList [], resources = Vector.fromList []}],
           successorDelays = Vector.fromList []},
          {successors = Vector.fromList [0],
           recipes = Vector.fromList [{duration = 1, demands = Vector.fromList [], resources = Vector.fromList []}],
           successorDelays = Vector.fromList []}
        ],
        isConsumerProducer = false, isResourceInvestment = false, isRcpspMax = false,
        deadline = ~1, horizon = ~1, releaseDate = 0, dueDate = 0, tardinessCost = 0,
        mpmTime = 0, seed = z0, basedata = ""
      }
      val cyclicJssp : Schedule.jssp_problem = {
        name = "cyclic_jssp",
        jobs = Vector.fromList [
          {name = "J0",
           tasks = Vector.fromList [{alternatives = Vector.fromList [{machine = 0, duration = ii 2, cost = z0}]}],
           earliestStart = NONE, latestEnd = NONE, earlyDueDate = z0, lateDueDate = ii 10,
           earlinessCostPerUnit = z0, latenessCostPerUnit = z0},
          {name = "J1",
           tasks = Vector.fromList [{alternatives = Vector.fromList [{machine = 0, duration = ii 2, cost = z0}]}],
           earliestStart = NONE, latestEnd = NONE, earlyDueDate = z0, lateDueDate = ii 10,
           earlinessCostPerUnit = z0, latenessCostPerUnit = z0}
        ],
        machines = Vector.fromList [{name = "M0", transitionTimes = NONE}],
        precedences = Vector.fromList [
          {firstJob = 0, secondJob = 1, minDelay = z0},
          {firstJob = 1, secondJob = 0, minDelay = z0}
        ],
        makespanCostPerUnit = z1, scalingFactor = NONE, seed = 0
      }
      val c5 = expectCombOpt ("combopt-rcpsp-cyclic-validate", [CombOptError.CyclicGraph],
        fn () => Schedule.validateRcpsp strict cyclicRcpsp)
        andalso expectCombOpt ("combopt-rcpsp-cyclic-solve", [CombOptError.CyclicGraph],
        fn () => Schedule.solveRcpsp {horizonOverride = NONE, limits = strict} cyclicRcpsp)
        andalso expectCombOpt ("combopt-jssp-cyclic-validate", [CombOptError.CyclicGraph],
        fn () => Schedule.validateJobShop strict cyclicJssp)

      (* 6e. Oversized Beasley / PSPLIB / QAPLIB & CombOptProto byte & length-prefix bombs *)
      val tinyByteLim : CombOptLimits.t = {
        maxItems = 16, maxCapacityDp = 128, maxArcFlowStates = 16,
        maxSubsets = 16, maxElements = 16, maxJobs = 16, maxTasks = 16,
        maxHorizon = 100, maxQapN = 16, maxIterations = 100, maxBytes = ii 64
      }
      val c6 = expectCombOpt ("combopt-beasley-strict-maxElements", [CombOptError.LimitExceeded],
        fn () => CombOptCodec.parseSetCoverOrlib strict "100000 100000\n")
        andalso expectCombOpt ("combopt-qap-strict-maxQapN", [CombOptError.LimitExceeded],
        fn () => CombOptCodec.parseQap strict "5000\n")
        andalso expectCombOpt ("combopt-beasley-maxBytes", [CombOptError.LimitExceeded],
        fn () => CombOptCodec.parseSetCoverOrlib tinyByteLim ("3 20\n" ^ BombHarness.repeatStr ("1 ", 60)))
        andalso expectCombOpt ("combopt-psplib-maxBytes", [CombOptError.LimitExceeded],
        fn () => CombOptCodec.parseRcpspPsplib tinyByteLim (BombHarness.repeatStr ("* pad *\n", 20)))
        andalso expectCombOpt ("combopt-qap-maxBytes", [CombOptError.LimitExceeded],
        fn () => CombOptCodec.parseQap tinyByteLim ("4\n" ^ BombHarness.repeatStr ("0 1 2 3\n", 20)))

      val giantCoLenBomb = bytesOf [0x0A, 0x80, 0x80, 0x80, 0x80, 0x01]
      val encSc = CombOptProto.encodeSetCoverProto mUncov
      val tiny8Lim : CombOptLimits.t = {
        maxItems = 16, maxCapacityDp = 128, maxArcFlowStates = 16,
        maxSubsets = 16, maxElements = 16, maxJobs = 16, maxTasks = 16,
        maxHorizon = 100, maxQapN = 16, maxIterations = 100, maxBytes = ii 8
      }
      val c7 = expectCombOpt ("combopt-proto-setcover-giant-len-bomb", [CombOptError.LimitExceeded],
        fn () => CombOptProto.decodeSetCoverProto strict giantCoLenBomb)
        andalso expectCombOpt ("combopt-proto-vbp-giant-len-bomb", [CombOptError.LimitExceeded],
        fn () => CombOptProto.decodeVbpProblem strict giantCoLenBomb)
        andalso expectCombOpt ("combopt-proto-jssp-giant-len-bomb", [CombOptError.LimitExceeded],
        fn () => CombOptProto.decodeJsspProblem strict giantCoLenBomb)
        andalso expectCombOpt ("combopt-proto-rcpsp-giant-len-bomb", [CombOptError.LimitExceeded],
        fn () => CombOptProto.decodeRcpspProblem strict giantCoLenBomb)
        andalso expectCombOpt ("combopt-proto-setcover-maxBytes-bomb", [CombOptError.LimitExceeded],
        fn () => CombOptProto.decodeSetCoverProto tiny8Lim encSc)
    in
      c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6 andalso c7
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "ortools-bomb-bound",
      checks = [
        ("1-logic-sat-dimacs-opb-wcnf-php-proof", testBomb1LogicSat),
        ("2-graph-exact-flow-match-negcycle-tsp", testBomb2GraphExact),
        ("3-math-opt-klee-minty-pdlp-codec-proto-iis", testBomb3MathOptAndIo),
        ("4-math-cpsat-proto-flatzinc-conflicts-2d-bop", testBomb4MathCpSatAndIo),
        ("5-math-routing-infeasible-codecs-proto-caps", testBomb5MathRoutingAndIo),
        ("6-math-combopt-knapsack-arcflow-rcpsp-codecs-proto", testBomb6MathCombOptAndIo)
      ]
    }
end

val () = OrToolsBombBound.main ()
