(* Standalone Rune-only example: Weighted & Capacitated Crew/Facility Set Cover
   Across Heuristics, Caprara-Fischetti-Toth (`Cft`) Lagrangian Dual, and Exact
   `ExactMilp` / `ExactCpSat` Optimality Proofs (`lib/math/combopt` +
   `lib/math/combopt/io`):
     - Part 1: Airline Crew Pairing Weighted Set Cover (14 flight legs, 20
       candidate crew pairings) solved with `Greedy`, `ElementDegreeScaledGreedy`,
       `GuidedLocalSearch`, Caprara-Fischetti-Toth (`Cft`) Lagrangian dual lower
       bound + core pricing, and exact `ExactMilp` & `ExactCpSat` proving the
       exact optimality gap, all verified via `SetCover.checkSolution`
     - Part 2: Capacitated Crew Base Set Cover (8 flight legs, 9 pairings, two
       crew-base duty-hour side-constraints via `SetCover.addCapacityConstraint`):
       proves exact uncapacitated optimum = 20.0 vs capacitated optimum = 23.0
       across both `ExactMilp` and `ExactCpSat`, verified via `SetCover.checkSolution`
     - Beasley OR-Library (`.scp`), Italian Railway (`.rail`), and binary
       OR-Tools Protobuf (`SetCoverProto`, `SetCoverSolutionResponse`) export
       and reload round-trips via `CombOptCodec` and `CombOptIo`
     - Optional `--out DIR` (or `--out=DIR`) writes `crew_orlib.scp`,
       `crew_rail.txt`, `crew_model.pb`, `crew_solution.pb`, `results.json`,
       and `report.md`. *)
structure SetCoverCrewExample =
struct
  val ii = IntInf.fromInt

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("set_cover_crew failed: " ^ msg)

  fun fmtReal (prec : int) (x : real) : string =
    let
      val v = if Real.abs x < 1.0e~15 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun jsonReal (x : real) : Json.value =
    let
      val v = if Real.abs x < 1.0e~300 then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 12)) v
    in
      Json.Number (String.translate (fn #"~" => "-" | c => str c) s)
    end

  (* ---- Part 1: 14-Leg, 20-Pairing Airline Crew Set Cover ---- *)

  fun buildCrewWeightedModel (lim : CombOptLimits.t) : SetCover.model =
    SetCover.fromSubsets lim {
      name = "airline_crew_pairing_14x20",
      numElements = SOME 14,
      subsets = [
        (18.0, [0, 1, 2]),
        (22.0, [1, 2, 3, 4]),
        (15.0, [0, 3, 5]),
        (19.0, [2, 4, 6]),
        (16.0, [4, 5, 7]),
        (21.0, [5, 6, 8, 9]),
        (14.0, [6, 7, 10]),
        (20.0, [7, 8, 11]),
        (17.0, [8, 9, 12]),
        (23.0, [9, 10, 11, 13]),
        (15.0, [10, 12, 13]),
        (13.0, [11, 13]),
        (24.0, [0, 1, 5, 6]),
        (25.0, [2, 3, 7, 8]),
        (22.0, [3, 4, 9, 10]),
        (26.0, [0, 4, 8, 12]),
        (27.0, [1, 6, 11, 13]),
        (18.0, [2, 5, 10]),
        (19.0, [3, 7, 12]),
        (28.0, [0, 1, 2, 11, 12, 13])
      ],
      capacities = []
    }

  (* ---- Part 2: Capacitated Crew Base Set Cover (uncap opt = 20.0, cap opt = 23.0) ---- *)

  fun buildCapacitatedCrewModels (lim : CombOptLimits.t) : SetCover.model * SetCover.model =
    let
      val baseSubsets = [
        (10.0, [0, 1, 2, 3]), (* 0: Hub A Express (6 duty hrs) *)
        (10.0, [4, 5, 6, 7]), (* 1: Hub A Express (6 duty hrs) *)
        (7.0,  [0, 1]),       (* 2: Hub A Short   (3 duty hrs) *)
        (7.0,  [2, 3]),       (* 3: Hub A Short   (3 duty hrs) *)
        (8.0,  [2, 3, 4]),    (* 4: Hub B Reg     (4 duty hrs) *)
        (9.0,  [4, 5, 6]),    (* 5: Hub B Reg     (4 duty hrs) *)
        (8.0,  [5, 6, 7]),    (* 6: Hub B Reg     (4 duty hrs) *)
        (12.0, [0, 1, 4, 5]), (* 7: Hub B Long    (5 duty hrs) *)
        (6.0,  [6, 7])        (* 8: Hub B Short   (2 duty hrs) *)
      ]
      val uncap = SetCover.fromSubsets lim {
        name = "crew_base_uncapacitated",
        numElements = SOME 8,
        subsets = baseSubsets,
        capacities = []
      }
      val capHubA : SetCover.capacity_constraint = {
        terms = Vector.fromList [
          {subset = 0, element = 0, weight = ii 6},
          {subset = 1, element = 4, weight = ii 6},
          {subset = 2, element = 0, weight = ii 3},
          {subset = 3, element = 2, weight = ii 3}
        ],
        minCapacity = SOME (ii 1),
        maxCapacity = SOME (ii 8)
      }
      val capHubB : SetCover.capacity_constraint = {
        terms = Vector.fromList [
          {subset = 4, element = 2, weight = ii 4},
          {subset = 5, element = 4, weight = ii 4},
          {subset = 6, element = 5, weight = ii 4},
          {subset = 7, element = 0, weight = ii 5},
          {subset = 8, element = 6, weight = ii 2}
        ],
        minCapacity = SOME (ii 2),
        maxCapacity = SOME (ii 9)
      }
      val capModel =
        SetCover.addCapacityConstraint capHubB
          (SetCover.addCapacityConstraint capHubA
            (SetCover.withName ("crew_base_capacitated", uncap)))
    in
      (uncap, capModel)
    end

  fun mkOpts (lim : CombOptLimits.t, kind : SetCover.solver_kind) : SetCover.options = {
    solver = kind,
    maxIterations = 400,
    glsLambda = 0.25,
    tabuTenure = 6,
    pruneAfter = true,
    cft = SetCover.defaultCftOptions,
    limits = lim
  }

  fun verifyCover (lbl : string, m : SetCover.model, sol : SetCover.solution) : SetCover.check_report =
    let
      val rep = SetCover.checkSolution (m, #selected sol)
      val () = need (#feasible rep
                     andalso List.null (#uncoveredElements rep)
                     andalso List.null (#violatedCapacities rep),
                     lbl ^ " failed SetCover.checkSolution: "
                     ^ String.concatWith "; " (#violations rep))
      val () = need (Real.abs (#cost sol - #cost rep) < 1.0e~6,
                     lbl ^ " cost mismatch vs independent checker")
    in
      rep
    end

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
      val lim = CombOptLimits.strict

      (* ================================================================== *)
      (* 1. Weighted Crew Pairing Set Cover (14 legs x 20 pairings)         *)
      (* ================================================================== *)
      val crewModel = buildCrewWeightedModel lim
      val solGreedy = SetCover.solve (mkOpts (lim, SetCover.Greedy)) crewModel
      val solScaled = SetCover.solve (mkOpts (lim, SetCover.ElementDegreeScaledGreedy)) crewModel
      val solGls = SetCover.solve (mkOpts (lim, SetCover.GuidedLocalSearch)) crewModel
      val solCft = SetCover.solve (mkOpts (lim, SetCover.Cft)) crewModel
      val solMilp = SetCover.solve (mkOpts (lim, SetCover.ExactMilp)) crewModel
      val solCpSat = SetCover.solve (mkOpts (lim, SetCover.ExactCpSat)) crewModel

      val _ = verifyCover ("Weighted/Greedy", crewModel, solGreedy)
      val _ = verifyCover ("Weighted/ScaledGreedy", crewModel, solScaled)
      val _ = verifyCover ("Weighted/GLS", crewModel, solGls)
      val _ = verifyCover ("Weighted/CFT", crewModel, solCft)
      val _ = verifyCover ("Weighted/ExactMilp", crewModel, solMilp)
      val _ = verifyCover ("Weighted/ExactCpSat", crewModel, solCpSat)

      val () = need (#status solMilp = SetCover.Optimal andalso #status solCpSat = SetCover.Optimal,
                     "ExactMilp or ExactCpSat did not prove Optimal")
      val exactOpt = #cost solMilp
      val () = need (Real.abs (#cost solMilp - #cost solCpSat) < 1.0e~6,
                     "ExactMilp and ExactCpSat disagree on weighted crew optimum")
      val () = need (#lowerBound solCft > 1.0 andalso #lowerBound solCft <= exactOpt + 1.0e~6,
                     "CFT Lagrangian dual lower bound invalid")
      val () = need (#cost solGreedy + 1.0e~6 >= exactOpt
                     andalso #cost solScaled + 1.0e~6 >= exactOpt
                     andalso #cost solGls + 1.0e~6 >= exactOpt
                     andalso #cost solCft + 1.0e~6 >= exactOpt,
                     "heuristic cover cost below exact optimum")

      (* Check redundant-subset pruning preserves feasibility without increasing cost *)
      val prunedGreedy = SetCover.pruneRedundant (crewModel, #selected solGreedy)
      val prunedRep = SetCover.checkSolution (crewModel, prunedGreedy)
      val () = need (#feasible prunedRep andalso #cost prunedRep <= #cost solGreedy + 1.0e~6,
                     "pruneRedundant violated feasibility or increased cost")

      val cftDualGapPct =
        if #cost solCft > 0.0 then 100.0 * (#cost solCft - #lowerBound solCft) / #cost solCft
        else 0.0
      val cftExactGapPct =
        if exactOpt > 0.0 then 100.0 * (#cost solCft - exactOpt) / exactOpt
        else 0.0

      (* ================================================================== *)
      (* 2. Capacitated Crew Base Set Cover (Hub A & Hub B Duty-Hour Caps)  *)
      (* ================================================================== *)
      val (uncapModel, capModel) = buildCapacitatedCrewModels lim
      val uncapSol = SetCover.solve (mkOpts (lim, SetCover.ExactCpSat)) uncapModel
      val capMilp = SetCover.solve (mkOpts (lim, SetCover.ExactMilp)) capModel
      val capCpSat = SetCover.solve (mkOpts (lim, SetCover.ExactCpSat)) capModel
      val capGreedy = SetCover.solve (mkOpts (lim, SetCover.Greedy)) capModel

      val _ = verifyCover ("Uncap/ExactCpSat", uncapModel, uncapSol)
      val _ = verifyCover ("Cap/ExactMilp", capModel, capMilp)
      val _ = verifyCover ("Cap/ExactCpSat", capModel, capCpSat)
      val _ = verifyCover ("Cap/Greedy", capModel, capGreedy)

      val () = need (#status uncapSol = SetCover.Optimal
                     andalso Real.abs (#cost uncapSol - 20.0) < 1.0e~6,
                     "expected uncapacitated crew base optimum = 20.0")
      val () = need (#status capMilp = SetCover.Optimal andalso #status capCpSat = SetCover.Optimal
                     andalso Real.abs (#cost capMilp - 23.0) < 1.0e~6
                     andalso Real.abs (#cost capCpSat - 23.0) < 1.0e~6,
                     "expected capacitated crew base optimum = 23.0 across ExactMilp and ExactCpSat")

      (* ================================================================== *)
      (* 3. Beasley OR-Library, Rail & Protobuf Round-Trips + Report Export *)
      (* ================================================================== *)
      val orlibText = CombOptCodec.formatSetCoverOrlib crewModel
      val railText = CombOptCodec.formatSetCoverRail crewModel

      val (orlibSz, railSz, pbModSz, pbSolSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pOrlib = OS.Path.concat (dir, "crew_orlib.scp")
            val pRail = OS.Path.concat (dir, "crew_rail.txt")
            val pPbMod = OS.Path.concat (dir, "crew_model.pb")
            val pPbSol = OS.Path.concat (dir, "crew_solution.pb")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")

            val () = CombOptIo.writeSetCoverOrlib {compress = false} (pOrlib, crewModel)
            val orlibReload = CombOptIo.readSetCoverOrlib lim pOrlib
            val orlibSol = SetCover.solve (mkOpts (lim, SetCover.ExactCpSat)) orlibReload
            val () = need (SetCover.numElements orlibReload = SetCover.numElements crewModel
                           andalso SetCover.numSubsets orlibReload = SetCover.numSubsets crewModel
                           andalso #status orlibSol = SetCover.Optimal
                           andalso Real.abs (#cost orlibSol - exactOpt) < 1.0e~6,
                           "Beasley OR-Library round-trip solve mismatch")

            val () = CombOptIo.writeSetCoverRail {compress = false} (pRail, crewModel)
            val railReload = CombOptIo.readSetCoverRail lim pRail
            val () = need (SetCover.numElements railReload = SetCover.numElements crewModel
                           andalso SetCover.numSubsets railReload = SetCover.numSubsets crewModel,
                           "Italian Railway codec round-trip dimension mismatch")

            val () = CombOptIo.writeSetCoverProto {compress = false} (pPbMod, capModel)
            val pbModReload = CombOptIo.readSetCoverProto lim pPbMod
            val () = need (SetCover.numElements pbModReload = SetCover.numElements capModel
                           andalso SetCover.numSubsets pbModReload = SetCover.numSubsets capModel,
                           "SetCoverProto round-trip dimension mismatch")

            val () = CombOptIo.writeSetCoverSolutionProto {compress = false}
                       (pPbSol, "airline_crew_pairing_14x20", solCft)
            val pbSolReload = CombOptIo.readSetCoverSolutionProto lim pPbSol
            val () = need (Real.abs (#cost pbSolReload - #cost solCft) < 1.0e~6
                           andalso #cardinality pbSolReload = #cardinality solCft,
                           "SetCoverSolutionResponse round-trip mismatch")

            fun solSummaryJson (s : SetCover.solution) : Json.value =
              Json.Object [
                ("algorithm", Json.String (#algorithmName s)),
                ("status", Json.String (SetCover.statusToString (#status s))),
                ("cost", jsonReal (#cost s)),
                ("lowerBound", jsonReal (#lowerBound s)),
                ("cardinality", Json.int (#cardinality s)),
                ("selectedSubsets", Json.Array (List.map Json.int (#selectedSubsets s))),
                ("iterations", Json.int (#iterations s))
              ]

            val reportJson = Json.Object [
              ("example", Json.String "set_cover_crew"),
              ("weightedCrew", Json.Object [
                ("numElements", Json.int (SetCover.numElements crewModel)),
                ("numSubsets", Json.int (SetCover.numSubsets crewModel)),
                ("numNonzeros", Json.int (SetCover.numNonzeros crewModel)),
                ("exactOptimalCost", jsonReal exactOpt),
                ("cftLagrangianLowerBound", jsonReal (#lowerBound solCft)),
                ("cftDualGapPercent", jsonReal cftDualGapPct),
                ("cftExactGapPercent", jsonReal cftExactGapPct),
                ("solvers", Json.Array [
                  solSummaryJson solGreedy,
                  solSummaryJson solScaled,
                  solSummaryJson solGls,
                  solSummaryJson solCft,
                  solSummaryJson solMilp,
                  solSummaryJson solCpSat
                ])
              ]),
              ("capacitatedCrew", Json.Object [
                ("uncapacitatedOptCost", jsonReal (#cost uncapSol)),
                ("capacitatedMilpCost", jsonReal (#cost capMilp)),
                ("capacitatedCpSatCost", jsonReal (#cost capCpSat)),
                ("capacitatedGreedyCost", jsonReal (#cost capGreedy)),
                ("capacitatedSelectedSubsets", Json.Array (List.map Json.int (#selectedSubsets capCpSat)))
              ])
            ]
            val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
            val _ = Json.decode jsonText

            val mdText = String.concat [
              "# Weighted & Capacitated Crew Set Cover Report\n\n",
              "## 1. Airline Crew Pairing Weighted Set Cover (14 legs x 20 pairings)\n",
              "- Greedy:               cost=", fmtReal 2 (#cost solGreedy),
              " (", Int.toString (#cardinality solGreedy), " pairings)\n",
              "- Degree-Scaled Greedy: cost=", fmtReal 2 (#cost solScaled),
              " (", Int.toString (#cardinality solScaled), " pairings)\n",
              "- Guided Local Search:  cost=", fmtReal 2 (#cost solGls),
              " (", Int.toString (#cardinality solGls), " pairings)\n",
              "- CFT Lagrangian Dual:  cost=", fmtReal 2 (#cost solCft),
              ", lowerBound=", fmtReal 2 (#lowerBound solCft),
              ", dualGap=", fmtReal 2 cftDualGapPct, "%\n",
              "- Exact MILP:           cost=", fmtReal 2 (#cost solMilp),
              " (", SetCover.statusToString (#status solMilp), ")\n",
              "- Exact CP-SAT:         cost=", fmtReal 2 (#cost solCpSat),
              " (", SetCover.statusToString (#status solCpSat), ")\n\n",
              "```\n",
              CombOptPretty.setCoverSolutionToString solCpSat,
              "\n```\n\n",
              "## 2. Capacitated Crew Base Set Cover (Hub A in [1, 8], Hub B in [2, 9])\n",
              "- Uncapacitated exact optimum = ", fmtReal 2 (#cost uncapSol), "\n",
              "- Capacitated ExactMilp = ", fmtReal 2 (#cost capMilp),
              ", ExactCpSat = ", fmtReal 2 (#cost capCpSat),
              ", Greedy = ", fmtReal 2 (#cost capGreedy), " (all verified)\n"
            ]

            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)

            val s1 = Position.toInt (OS.FileSys.fileSize pOrlib)
            val s2 = Position.toInt (OS.FileSys.fileSize pRail)
            val s3 = Position.toInt (OS.FileSys.fileSize pPbMod)
            val s4 = Position.toInt (OS.FileSys.fileSize pPbSol)
            val s5 = Position.toInt (OS.FileSys.fileSize pJson)
            val s6 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size orlibText andalso s2 = String.size railText
                           andalso s3 > 0 andalso s4 > 0
                           andalso s5 = String.size jsonText
                           andalso s6 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2, s3, s4, s5, s6)
          end)
    in
      print "=== Weighted & Capacitated Set Cover: Greedy, GLS, CFT Dual & Exact ===\n";
      print ("  Crew 14x20:    Greedy=" ^ fmtReal 2 (#cost solGreedy)
             ^ " GLS=" ^ fmtReal 2 (#cost solGls)
             ^ " CFT=" ^ fmtReal 2 (#cost solCft)
             ^ " (LB=" ^ fmtReal 2 (#lowerBound solCft)
             ^ ", gap=" ^ fmtReal 2 cftDualGapPct ^ "%)\n");
      print ("  Exact Proof:   ExactMilp=" ^ fmtReal 2 (#cost solMilp)
             ^ " ExactCpSat=" ^ fmtReal 2 (#cost solCpSat)
             ^ " (CFT vs Exact gap=" ^ fmtReal 2 cftExactGapPct ^ "%, verified)\n");
      print ("  Capacitated:   uncap=" ^ fmtReal 2 (#cost uncapSol)
             ^ " capMilp=" ^ fmtReal 2 (#cost capMilp)
             ^ " capCpSat=" ^ fmtReal 2 (#cost capCpSat)
             ^ " capGreedy=" ^ fmtReal 2 (#cost capGreedy) ^ " (verified)\n");
      print ("  Artifacts:     crew_orlib.scp=" ^ Int.toString orlibSz
             ^ "B crew_rail.txt=" ^ Int.toString railSz
             ^ "B crew_model.pb=" ^ Int.toString pbModSz
             ^ "B crew_solution.pb=" ^ Int.toString pbSolSz ^ "B\n");
      print ("  Reports:       results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  Saved:         " ^ dir
                 ^ " (crew_orlib.scp, crew_rail.txt, crew_model.pb, crew_solution.pb, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help =>
        print (String.concat [
          "Usage: set_cover_crew [--out DIR] [--help]\n",
          "  Solves weighted & capacitated crew pairing Set Cover using Greedy, GLS,\n",
          "  Caprara-Fischetti-Toth Lagrangian dual + core pricing, and exact MILP/CP-SAT\n",
          "  optimality proofs, with Beasley OR-Library, Rail, and Protobuf round-trips.\n"
        ])
    | Run outOpt => runExample outOpt
end

val () = SetCoverCrewExample.main ()
