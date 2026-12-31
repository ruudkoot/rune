(* Standalone Rune-only example: Multi-Vehicle Pickup-and-Delivery with Time
   Windows (PDPTW), Capacity, Disjunction Penalties, Driver Breaks & Exact
   CP-SAT Verification (`lib/math/routing` + `lib/math/routing/io`):
     - Part 1: 11-node, 3-vehicle urban delivery fleet (Depot 0, 4 mandatory
       pickup-and-delivery pairs 1->2, 3->4, 5->6, 7->8, 1 high-value optional
       drop-off 9 with penalty 120, and 1 remote low-value optional stop 10
       with penalty 18), vehicle capacity = 12, service durations, hard time
       windows, soft upper-bound SLA penalty, and mandatory 10-minute driver
       rest breaks
     - Solved across Savings + GreedyDescent, ParallelCheapestInsertion + GLS,
       and BestInsertion + deterministic Iterated Local Search (ILS), with
       every solution independently verified by `RoutingChecker.verifyWithSchedules`
     - Part 2: 5-node, 2-vehicle PDPTW + mandatory break sub-instance solved
       to proven global optimality (`RoutingSolver.Optimal`, exact cost = 37)
       by `RoutingSat.solveExact` and `RoutingSolver.solveWithSat`, verified
       against GLS and `RoutingChecker.verifyWithSchedules`
     - Canonical route solution & Protobuf `RoutingSearchParameters` disk
       round-trips via `RoutingIo`
     - Optional `--out DIR` (or `--out=DIR`) writes `fleet_solution.txt`,
       `search_params.pb`, `results.json`, and `report.md`. *)
structure VrptwDeliveryFleetExample =
struct
  val ii = IntInf.fromInt
  val z0 = ii 0

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("vrptw_delivery_fleet failed: " ^ msg)

  fun fmtIntInf (n : IntInf.int) : string =
    String.translate (fn #"~" => "-" | c => str c) (IntInf.toString n)

  fun isOkStatus (st : RoutingSolver.status) : bool =
    st = RoutingSolver.Optimal
    orelse st = RoutingSolver.Success
    orelse st = RoutingSolver.PartialLocalOptNotReached

  (* ---- Part 1: 11-Node, 3-Vehicle Urban PDPTW Fleet with Breaks & Disjunctions ---- *)

  val fleetCoords : (real * real) vector = Vector.fromList [
    (0.0, 0.0),      (* 0: Central Depot *)
    (6.0, 4.0),      (* 1: P1 North-East Warehouse *)
    (10.0, 9.0),     (* 2: D1 North-East Customer *)
    (~6.0, 5.0),     (* 3: P2 North-West Warehouse *)
    (~11.0, 10.0),   (* 4: D2 North-West Customer *)
    (7.0, ~5.0),     (* 5: P3 South-East Warehouse *)
    (12.0, ~10.0),   (* 6: D3 South-East Customer *)
    (~7.0, ~4.0),    (* 7: P4 South-West Warehouse *)
    (~10.0, ~9.0),   (* 8: D4 South-West Customer *)
    (3.0, 2.0),      (* 9: Optional Urgent Inner-City Drop (penalty 120) *)
    (35.0, 35.0)     (* 10: Optional Remote Outlier Drop (penalty 18) *)
  ]

  val fleetLabels : string vector = Vector.fromList [
    "Depot", "P1_NE", "D1_NE", "P2_NW", "D2_NW",
    "P3_SE", "D3_SE", "P4_SW", "D4_SW", "Opt9_Urgent", "Opt10_Remote"
  ]

  val fleetDemands : IntInf.int vector = Vector.fromList [
    z0, ii 4, ii ~4, ii 5, ii ~5, ii 4, ii ~4, ii 5, ii ~5, ii 2, ii 2
  ]

  val fleetService : IntInf.int vector = Vector.fromList [
    z0, ii 4, ii 4, ii 4, ii 4, ii 4, ii 4, ii 4, ii 4, ii 3, ii 3
  ]

  val fleetWindows : (IntInf.int * IntInf.int) vector = Vector.fromList [
    (z0, ii 200),
    (ii 5, ii 95),
    (ii 12, ii 140),
    (ii 5, ii 100),
    (ii 15, ii 150),
    (ii 8, ii 105),
    (ii 18, ii 155),
    (ii 8, ii 105),
    (ii 18, ii 155),
    (ii 6, ii 160),
    (z0, ii 180)
  ]

  fun eucDist (coords : (real * real) vector, u : int, v : int) : IntInf.int =
    let
      val (x1, y1) = Vector.sub (coords, u)
      val (x2, y2) = Vector.sub (coords, v)
      val dx = x1 - x2
      val dy = y1 - y2
    in
      IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST (Math.sqrt (dx * dx + dy * dy)))
    end

  fun buildFleetModel () : RoutingIndex.t * RoutingModel.t =
    let
      val nNodes = Vector.length fleetCoords
      val nVeh = 3
      val idx = RoutingIndex.create {numNodes = nNodes, numVehicles = nVeh, depot = 0}
      fun arcCostFn (a, b) =
        eucDist (fleetCoords, RoutingIndex.indexToNode (idx, a), RoutingIndex.indexToNode (idx, b))
      fun timeTransit (a, b) =
        let
          val u = RoutingIndex.indexToNode (idx, a)
          val v = RoutingIndex.indexToNode (idx, b)
        in
          IntInf.+ (Vector.sub (fleetService, u), eucDist (fleetCoords, u, v))
        end
      fun capTransit (a, _) =
        Vector.sub (fleetDemands, RoutingIndex.indexToNode (idx, a))

      fun idxOf node = Option.valOf (RoutingIndex.nodeToIndex (idx, node))
      val i1 = idxOf 1
      val i2 = idxOf 2
      val i3 = idxOf 3
      val i4 = idxOf 4
      val i5 = idxOf 5
      val i6 = idxOf 6
      val i7 = idxOf 7
      val i8 = idxOf 8
      val i9 = idxOf 9
      val i10 = idxOf 10

      val m0 = RoutingModel.withName ("urban_pdptw_fleet", RoutingModel.empty idx)
      val m1 = RoutingModel.setCoordinates fleetCoords m0
      val m2 = RoutingModel.setArcCostEvaluatorOfAllVehicles arcCostFn m1
      val m3 = RoutingModel.setFixedCostOfAllVehicles (ii 15) m2
      val m4 = RoutingModel.addDimension {
        name = "Capacity",
        transit = capTransit,
        slackMax = z0,
        capacity = ii 12,
        fixStartCumulToZero = true
      } m3
      val m5 = RoutingModel.addDimension {
        name = "Time",
        transit = timeTransit,
        slackMax = ii 120,
        capacity = ii 200,
        fixStartCumulToZero = true
      } m4

      fun applyWindows (node, mC) =
        if node >= nNodes then mC
        else
          let
            val (lo, hi) = Vector.sub (fleetWindows, node)
            val m' =
              if node = 0 then mC
              else RoutingModel.setCumulRange ("Time", idxOf node, lo, hi) mC
          in
            applyWindows (node + 1, m')
          end

      val m6 = applyWindows (1, m5)
      (* Soft SLA upper bound at urgent stop 9 (prefer arrival <= 60, penalty 1/min) *)
      val m7 = RoutingModel.setCumulSoftUpperBound ("Time", i9, ii 60, ii 1) m6

      fun applyBreaks (v, mC) =
        if v >= nVeh then mC
        else
          let
            val brk : RoutingModel.break_interval = {
              name = "DriverBreak_V" ^ Int.toString v,
              startMin = ii 25,
              startMax = ii 125,
              duration = ii 10,
              isOptional = false
            }
          in
            applyBreaks (v + 1, RoutingModel.setBreaksOfVehicle ("Time", v, [brk]) mC)
          end

      val m8 = applyBreaks (0, m7)
      val m9 = RoutingModel.addPickupAndDelivery {pickup = i1, delivery = i2, policy = RoutingModel.PdNoOrder} m8
      val m10 = RoutingModel.addPickupAndDelivery {pickup = i3, delivery = i4, policy = RoutingModel.PdNoOrder} m9
      val m11 = RoutingModel.addPickupAndDelivery {pickup = i5, delivery = i6, policy = RoutingModel.PdNoOrder} m10
      val m12 = RoutingModel.addPickupAndDelivery {pickup = i7, delivery = i8, policy = RoutingModel.PdNoOrder} m11
      val m13 = RoutingModel.addDisjunction {indices = [i9], penalty = SOME (ii 120), maxCardinality = 1} m12
      val m14 = RoutingModel.addDisjunction {indices = [i10], penalty = SOME (ii 18), maxCardinality = 1} m13
    in
      (idx, m14)
    end

  (* ---- Part 2: Exact CP-SAT Sub-Instance (5 nodes, 2 vehicles, P&D + Break, opt = 37) ---- *)

  fun buildExactSubModel () : RoutingIndex.t * RoutingModel.t =
    let
      val mat = Vector.fromList (List.map (fn row => Vector.fromList (List.map ii row)) [
        [ 0,  4,  7,  4,  7],
        [ 4,  0,  4,  6,  9],
        [ 7,  4,  0,  8, 11],
        [ 4,  6,  8,  0,  4],
        [ 7,  9, 11,  4,  0]
      ])
      val idx = RoutingIndex.create {numNodes = 5, numVehicles = 2, depot = 0}
      fun arcFn (a, b) =
        Vector.sub (Vector.sub (mat, RoutingIndex.indexToNode (idx, a)),
                    RoutingIndex.indexToNode (idx, b))
      val dems = Vector.fromList [z0, ii 5, ii ~5, ii 5, ii ~5]
      fun capFn (a, _) = Vector.sub (dems, RoutingIndex.indexToNode (idx, a))
      fun idxOf u = Option.valOf (RoutingIndex.nodeToIndex (idx, u))
      val i1 = idxOf 1
      val i2 = idxOf 2
      val i3 = idxOf 3
      val i4 = idxOf 4
      val brk : RoutingModel.break_interval = {
        name = "RestBreak",
        startMin = ii 10,
        startMax = ii 35,
        duration = ii 6,
        isOptional = false
      }
      val m0 = RoutingModel.withName ("pdptw_exact_sub5", RoutingModel.empty idx)
      val m1 = RoutingModel.setArcCostEvaluatorOfAllVehicles arcFn m0
      val m2 = RoutingModel.setFixedCostOfAllVehicles (ii 10) m1
      val m3 = RoutingModel.addDimension {
        name = "Capacity",
        transit = capFn,
        slackMax = z0,
        capacity = ii 10,
        fixStartCumulToZero = true
      } m2
      val m4 = RoutingModel.addDimension {
        name = "Time",
        transit = arcFn,
        slackMax = ii 40,
        capacity = ii 80,
        fixStartCumulToZero = true
      } m3
      val m5 = RoutingModel.setCumulRange ("Time", i1, ii 2, ii 20) m4
      val m6 = RoutingModel.setCumulRange ("Time", i2, ii 6, ii 40) m5
      val m7 = RoutingModel.setCumulRange ("Time", i3, ii 2, ii 25) m6
      val m8 = RoutingModel.setCumulRange ("Time", i4, ii 6, ii 45) m7
      val m9 = RoutingModel.setBreaksOfVehicle ("Time", 0, [brk]) m8
      val m10 = RoutingModel.setBreaksOfVehicle ("Time", 1, [brk]) m9
      val m11 = RoutingModel.addPickupAndDelivery {pickup = i1, delivery = i2, policy = RoutingModel.PdNoOrder} m10
      val m12 = RoutingModel.addPickupAndDelivery {pickup = i3, delivery = i4, policy = RoutingModel.PdNoOrder} m11
    in
      (idx, m12)
    end

  fun verifySol (lbl : string, m : RoutingModel.t, sol : RoutingSolver.solution)
      : RoutingChecker.report * RoutingChecker.cost_breakdown =
    let
      val rep = RoutingChecker.verifyWithSchedules (m, #routes sol, #schedules sol)
      val () = need (isOkStatus (#status sol),
                     lbl ^ " failed status=" ^ RoutingSolver.statusToString (#status sol))
      val () = need (#feasible rep,
                     lbl ^ " failed RoutingChecker.verifyWithSchedules: "
                     ^ String.concatWith "; " (#violations rep))
      val cb =
        case #costs rep of
          SOME c => c
        | NONE => raise Fail (lbl ^ ": missing cost breakdown")
      val () = need (#totalCost cb = #totalCost sol,
                     lbl ^ " cost mismatch: solver=" ^ fmtIntInf (#totalCost sol)
                     ^ " checker=" ^ fmtIntInf (#totalCost cb))
    in
      (rep, cb)
    end

  fun findSchedule (dimName : string, scheds : RoutingChecker.dim_schedule list)
      : RoutingChecker.dim_schedule option =
    List.find (fn s => #dimension s = dimName) scheds

  fun countActiveVehicles (routes : int list vector) : int =
    Vector.foldl (fn (r, acc) => if List.null r then acc else acc + 1) 0 routes

  (* ---- I/O & CLI helpers ---- *)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Multi-Vehicle PDPTW Fleet: Savings, GLS & Deterministic ILS     *)
      (* ================================================================== *)
      val (fleetIdx, fleetModel) = buildFleetModel ()
      val idx10 = Option.valOf (RoutingIndex.nodeToIndex (fleetIdx, 10))

      val savingsParams : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.Savings,
        metaheuristic = RoutingSolver.GreedyDescent,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.15,
        glsResetOnNewBest = false,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 6,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 400,
        maxSolutions = 100,
        seed = 0w20261231,
        limits = RoutingLimits.strict
      }
      val glsParams : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.ParallelCheapestInsertion,
        metaheuristic = RoutingSolver.GuidedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.15,
        glsResetOnNewBest = true,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 6,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 700,
        maxSolutions = 150,
        seed = 0w20261231,
        limits = RoutingLimits.strict
      }
      val ilsCfg : RoutingSolver.ils_options = {
        ruinStrategies = [
          RoutingSolver.SisrRuin {maxSequenceSize = 4, avgRemovedVisits = 4, bypassFactor = 0.05},
          RoutingSolver.RandomWalkRuin {numRemovedVisits = 3},
          RoutingSolver.WorstRemovalRuin {numRemovedVisits = 3}
        ],
        recreate = RoutingSolver.RegretInsertion {k = 2},
        improvePerturbed = true,
        acceptance = RoutingSolver.RecordToRecordAcceptance {deviation = ii 4},
        maxIterations = 12
      }
      val ilsParams : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.BestInsertion,
        metaheuristic = RoutingSolver.IteratedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = SOME ilsCfg,
        glsLambda = 0.15,
        glsResetOnNewBest = false,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 6,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 500,
        maxSolutions = 150,
        seed = 0w20261231,
        limits = RoutingLimits.strict
      }

      val solSavings = RoutingSolver.solve savingsParams fleetModel
      val solGls = RoutingSolver.solve glsParams fleetModel
      val solIls = RoutingSolver.solve ilsParams fleetModel
      val solIlsDet = RoutingSolver.solve ilsParams fleetModel

      val (_, _) = verifySol ("Fleet/Savings", fleetModel, solSavings)
      val (_, _) = verifySol ("Fleet/GLS", fleetModel, solGls)
      val (_, _) = verifySol ("Fleet/ILS", fleetModel, solIls)
      val () = need (#routes solIls = #routes solIlsDet
                     andalso #totalCost solIls = #totalCost solIlsDet,
                     "ILS search is not deterministic for identical seed")

      val bestFleetSol =
        let
          val b1 = if IntInf.<= (#totalCost solGls, #totalCost solSavings) then solGls else solSavings
        in
          if IntInf.<= (#totalCost solIls, #totalCost b1) then solIls else b1
        end
      val (bestRep, bestCosts) = verifySol ("Fleet/Best", fleetModel, bestFleetSol)

      (* Verify every active vehicle scheduled its mandatory driver break *)
      val timeSched =
        case findSchedule ("Time", #schedules bestRep) of
          SOME sc => sc
        | NONE => raise Fail "missing Time dimension schedule"
      val () =
        Vector.appi (fn (v, route) =>
          if List.null route then ()
          else
            need (List.length (Vector.sub (#breakStarts timeSched, v)) = 1,
                  "active vehicle " ^ Int.toString v ^ " missing mandatory driver break"))
          (#routes bestFleetSol)

      (* Verify remote low-penalty outlier stop 10 is economically dropped *)
      val () = need (List.exists (fn u => u = idx10) (#unperformed bestFleetSol),
                     "expected low-penalty remote outlier node 10 to be dropped")

      (* ================================================================== *)
      (* 2. Exact CP-SAT Verification on 5-Node PDPTW + Break Sub-Instance  *)
      (* ================================================================== *)
      val (_, subModel) = buildExactSubModel ()
      val subExact = RoutingSat.solveExact RoutingSat.strictOptions subModel
      val subGls = RoutingSolver.solve glsParams subModel
      val satHookParams : RoutingSolver.search_parameters = {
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
        useCpSat = true,
        maxLsSteps = 200,
        maxSolutions = 50,
        seed = 0w20261231,
        limits = RoutingLimits.strict
      }
      val subHookSol =
        RoutingSolver.solveWithSat (SOME (RoutingSat.satCallback RoutingSat.strictOptions))
          satHookParams subModel

      val (_, subExactCosts) = verifySol ("Sub/RoutingSat", subModel, subExact)
      val (_, _) = verifySol ("Sub/GLS", subModel, subGls)
      val (_, _) = verifySol ("Sub/solveWithSat", subModel, subHookSol)

      val () = need (#status subExact = RoutingSolver.Optimal
                     andalso #status subHookSol = RoutingSolver.Optimal,
                     "RoutingSat sub-instance did not prove Optimal")
      val () = need (#totalCost subExact = ii 37 andalso #totalCost subHookSol = ii 37,
                     "expected exact sub-instance optimum = 37, got "
                     ^ fmtIntInf (#totalCost subExact))
      val () = need (IntInf.>= (#totalCost subGls, #totalCost subExact),
                     "GLS cost below proven CP-SAT optimum")

      (* ================================================================== *)
      (* 3. Export Solution, SearchParams .pb, Schedule, JSON & Markdown    *)
      (* ================================================================== *)
      val solText = RoutingCodec.formatSolution (fleetModel, bestFleetSol)

      val (solSz, paramsSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSol = OS.Path.concat (dir, "fleet_solution.txt")
            val pParams = OS.Path.concat (dir, "search_params.pb")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")

            val () = RoutingIo.writeSolution {compress = false} (pSol, fleetModel, bestFleetSol)
            val parsedSol = RoutingIo.readSolution RoutingLimits.strict fleetIdx pSol
            fun nonEmptyRoutes (rs : int list vector) : int list list =
              List.filter (fn r => not (List.null r))
                (List.tabulate (Vector.length rs, fn v => Vector.sub (rs, v)))
            val parsedRep = RoutingChecker.verify (fleetModel, #routes parsedSol)
            val () = need (nonEmptyRoutes (#routes parsedSol) = nonEmptyRoutes (#routes bestFleetSol)
                           andalso #reportedCost parsedSol = SOME (#totalCost bestFleetSol)
                           andalso #feasible parsedRep,
                           "fleet_solution.txt round-trip mismatch")

            val () = RoutingIo.writeSearchParameters {compress = false} (pParams, ilsParams)
            val reloadParams = RoutingIo.readSearchParameters RoutingLimits.strict pParams
            val () = need (#metaheuristic reloadParams = RoutingSolver.IteratedLocalSearch
                           andalso #firstSolution reloadParams = RoutingSolver.BestInsertion,
                           "search_params.pb round-trip mismatch")

            val capSched =
              case findSchedule ("Capacity", #schedules bestRep) of
                SOME sc => sc
              | NONE => raise Fail "missing Capacity dimension schedule"

            fun routeJson (v : int) : Json.value =
              let
                val vis = Vector.sub (#routes bestFleetSol, v)
                val tCum = Vector.sub (#cumuls timeSched, v)
                val cCum = Vector.sub (#cumuls capSched, v)
                val brks = Vector.sub (#breakStarts timeSched, v)
                val nodes = List.map (fn i => RoutingIndex.indexToNode (fleetIdx, i)) vis
              in
                Json.Object [
                  ("vehicle", Json.int v),
                  ("stops", Json.Array (List.map (fn u => Json.String (Vector.sub (fleetLabels, u))) nodes)),
                  ("nodeIds", Json.Array (List.map Json.int nodes)),
                  ("arrivalTimes", Json.Array (List.tabulate (Vector.length tCum, fn k => Json.intInf (Vector.sub (tCum, k))))),
                  ("loadProfile", Json.Array (List.tabulate (Vector.length cCum, fn k => Json.intInf (Vector.sub (cCum, k))))),
                  ("breakStarts", Json.Array (List.map Json.intInf brks))
                ]
              end

            val reportJson = Json.Object [
              ("example", Json.String "vrptw_delivery_fleet"),
              ("fleet", Json.Object [
                ("numNodes", Json.int (RoutingIndex.numNodes fleetIdx)),
                ("numVehicles", Json.int (RoutingIndex.numVehicles fleetIdx)),
                ("activeVehicles", Json.int (countActiveVehicles (#routes bestFleetSol))),
                ("savingsCost", Json.intInf (#totalCost solSavings)),
                ("glsCost", Json.intInf (#totalCost solGls)),
                ("ilsCost", Json.intInf (#totalCost solIls)),
                ("bestTotalCost", Json.intInf (#totalCost bestFleetSol)),
                ("arcCost", Json.intInf (#arcCost bestCosts)),
                ("fixedCost", Json.intInf (#fixedCost bestCosts)),
                ("disjunctionPenalty", Json.intInf (#disjunctionPenalty bestCosts)),
                ("softBoundCost", Json.intInf (#softBoundCost bestCosts)),
                ("unperformedNodes", Json.Array (List.map (fn i => Json.int (RoutingIndex.indexToNode (fleetIdx, i))) (#unperformed bestFleetSol))),
                ("routes", Json.Array (List.tabulate (RoutingIndex.numVehicles fleetIdx, routeJson)))
              ]),
              ("exactSubInstance", Json.Object [
                ("routingSatStatus", Json.String (RoutingSolver.statusToString (#status subExact))),
                ("exactOptimalCost", Json.intInf (#totalCost subExact)),
                ("exactArcCost", Json.intInf (#arcCost subExactCosts)),
                ("exactFixedCost", Json.intInf (#fixedCost subExactCosts)),
                ("glsCost", Json.intInf (#totalCost subGls)),
                ("solveWithSatCost", Json.intInf (#totalCost subHookSol))
              ])
            ]
            val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
            val _ = Json.decode jsonText

            fun fmtRouteSchedule (v : int) : string =
              let
                val vis = Vector.sub (#routes bestFleetSol, v)
              in
                if List.null vis then
                  "- Vehicle " ^ Int.toString v ^ ": idle\n"
                else
                  let
                    val tCum = Vector.sub (#cumuls timeSched, v)
                    val cCum = Vector.sub (#cumuls capSched, v)
                    val brks = Vector.sub (#breakStarts timeSched, v)
                    val fullNodes = 0 :: List.map (fn i => RoutingIndex.indexToNode (fleetIdx, i)) vis @ [0]
                    val stopStrs =
                      List.tabulate (List.length fullNodes, fn k =>
                        let
                          val u = List.nth (fullNodes, k)
                          val t = Vector.sub (tCum, k)
                          val c = Vector.sub (cCum, k)
                        in
                          Vector.sub (fleetLabels, u) ^ "@t=" ^ fmtIntInf t ^ "(load=" ^ fmtIntInf c ^ ")"
                        end)
                    val brkStr = String.concatWith ", " (List.map fmtIntInf brks)
                  in
                    "- Vehicle " ^ Int.toString v ^ " (break@" ^ brkStr ^ "): "
                    ^ String.concatWith " -> " stopStrs ^ "\n"
                  end
              end

            val mdText = String.concat [
              "# Multi-Vehicle PDPTW Delivery Fleet Report\n\n",
              "## 1. 11-Node, 3-Vehicle PDPTW Fleet (Capacity, Time Windows, Disjunctions & Driver Breaks)\n",
              "- Savings + GreedyDescent: totalCost = ", fmtIntInf (#totalCost solSavings), "\n",
              "- ParallelCheapestInsertion + GLS: totalCost = ", fmtIntInf (#totalCost solGls), "\n",
              "- BestInsertion + ILS (deterministic): totalCost = ", fmtIntInf (#totalCost solIls), "\n",
              "- Best Verified Cost Breakdown: total=", fmtIntInf (#totalCost bestCosts),
              " (arc=", fmtIntInf (#arcCost bestCosts),
              ", fixed=", fmtIntInf (#fixedCost bestCosts),
              ", disjunction=", fmtIntInf (#disjunctionPenalty bestCosts),
              ", softSLA=", fmtIntInf (#softBoundCost bestCosts), ")\n\n",
              "### Verified Vehicle Schedules & Mandatory Driver Breaks\n",
              String.concat (List.tabulate (RoutingIndex.numVehicles fleetIdx, fmtRouteSchedule)),
              "\n```\n",
              RoutingPretty.solutionToString (fleetModel, bestFleetSol),
              "\n```\n\n",
              "## 2. Exact CP-SAT Verification (`RoutingSat.solveExact` & `solveWithSat`)\n",
              "- 5-node, 2-vehicle PDPTW + break sub-instance: status=",
              RoutingSolver.statusToString (#status subExact),
              ", exactOpt=", fmtIntInf (#totalCost subExact),
              " (arc=", fmtIntInf (#arcCost subExactCosts),
              ", fixed=", fmtIntInf (#fixedCost subExactCosts), "), GLS=",
              fmtIntInf (#totalCost subGls), "\n"
            ]

            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)

            val s1 = Position.toInt (OS.FileSys.fileSize pSol)
            val s2 = Position.toInt (OS.FileSys.fileSize pParams)
            val s3 = Position.toInt (OS.FileSys.fileSize pJson)
            val s4 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size solText andalso s2 > 0
                           andalso s3 = String.size jsonText
                           andalso s4 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2, s3, s4)
          end)
    in
      print "=== Multi-Vehicle PDPTW Fleet: Savings, GLS, ILS & RoutingSat ===\n";
      print ("  Fleet PDPTW:   Savings=" ^ fmtIntInf (#totalCost solSavings)
             ^ " GLS=" ^ fmtIntInf (#totalCost solGls)
             ^ " ILS=" ^ fmtIntInf (#totalCost solIls)
             ^ " best=" ^ fmtIntInf (#totalCost bestFleetSol)
             ^ " activeVeh=" ^ Int.toString (countActiveVehicles (#routes bestFleetSol)) ^ "\n");
      print ("  Costs/Checks:  arc=" ^ fmtIntInf (#arcCost bestCosts)
             ^ " fixed=" ^ fmtIntInf (#fixedCost bestCosts)
             ^ " disjPen=" ^ fmtIntInf (#disjunctionPenalty bestCosts)
             ^ " breaks=verified checker=OK\n");
      print ("  Exact Sub-5:   RoutingSat=" ^ fmtIntInf (#totalCost subExact)
             ^ " (" ^ RoutingSolver.statusToString (#status subExact) ^ ")"
             ^ " solveWithSat=" ^ fmtIntInf (#totalCost subHookSol)
             ^ " GLS=" ^ fmtIntInf (#totalCost subGls) ^ "\n");
      print ("  Artifacts:     fleet_solution.txt=" ^ Int.toString solSz
             ^ "B search_params.pb=" ^ Int.toString paramsSz
             ^ "B results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  Saved:         " ^ dir
                 ^ " (fleet_solution.txt, search_params.pb, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help =>
        print (String.concat [
          "Usage: vrptw_delivery_fleet [--out DIR] [--help]\n",
          "  Solves an 11-node, 3-vehicle PDPTW fleet with capacity, time windows,\n",
          "  disjunction penalties, and mandatory driver breaks using Savings, GLS,\n",
          "  and deterministic ILS, plus exact RoutingSat CP-SAT verification on a\n",
          "  5-node sub-instance, verified with RoutingChecker.verifyWithSchedules.\n"
        ])
    | Run outOpt => runExample outOpt
end

val () = VrptwDeliveryFleetExample.main ()
