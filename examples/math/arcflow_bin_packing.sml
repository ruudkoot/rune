(* Standalone Rune-only example: Multi-Dimensional Cloud-VM & Cutting-Stock
   Brandao-Pedroso Arc-Flow Vector Bin Packing + 2D Orthogonal Packing over
   CP-SAT `NoOverlap2D` (`lib/math/combopt` + `lib/math/combopt/io`):
     - Part 1: 2D Cloud-VM Vector Bin Packing (12 vCPU, 12 GiB RAM servers,
       cost $100/server, 4 VM classes with `maxCopiesPerBin` anti-affinity and
       optional spot VMs with $45 skip penalty; exact optimum = $345.0 using
       3 fully utilized hosts + 1 skipped optional VM)
       * Builds compressed Brandao-Pedroso Arc-Flow DAG via `BinPack.buildArcFlowGraph`
       * Solves with BOTH `BinPack.VbpCpSat` and `BinPack.VbpMilp` backends
       * Independently verifies via `BinPack.checkVbpSolution`
     - Part 2: 1D Cutting-Stock Benchmark (stock roll = 20, exact optimum = 5 rolls)
       * Inspects Arc-Flow DAG state compression and VBP text codec round-trip
     - Part 3: 2D Orthogonal Rectangle Bin Packing with 90-degree rotation over
       CP-SAT `NoOverlap2D` (`BinPack.solve2d`, 10x10 sheets tiling 6 pieces
       with 100% area utilization into exact optimum = 2 bins), verified via
       `BinPack.check2dSolution`
     - VBP text, 2D-BP text, and binary Protobuf (`VectorBinPackingProblem`,
       `MultipleDimensionsBinPackingProblem`) disk round-trips via `CombOptIo`
     - Optional `--out DIR` (or `--out=DIR`) writes `cloud_vm.vbp`,
       `cloud_vm.pb`, `sheet_2d.bp`, `sheet_2d.pb`, `results.json`, and `report.md`. *)
structure ArcFlowBinPackingExample =
struct
  val ii = IntInf.fromInt

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("arcflow_bin_packing failed: " ^ msg)

  fun fmtIntInf (n : IntInf.int) : string =
    String.translate (fn #"~" => "-" | c => str c) (IntInf.toString n)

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

  (* ---- Part 1: 2D Cloud-VM Vector Bin Packing (exact optimum = 345.0, 3 hosts) ---- *)

  val cloudVmProblem : BinPack.vbp_problem = {
    name = "cloud_vm_2d_cluster",
    resourceCapacity = Vector.fromList [ii 12, ii 12],
    resourceNames = Vector.fromList ["vcpu", "ram_gib"],
    items = Vector.fromList [
      {name = "compute_xl",
       resourceUsage = Vector.fromList [ii 7, ii 2],
       numCopies = 2,
       numOptionalCopies = 0,
       maxCopiesPerBin = 1,
       penaltyPerMissingCopy = 0.0},
      {name = "memory_xl",
       resourceUsage = Vector.fromList [ii 2, ii 7],
       numCopies = 2,
       numOptionalCopies = 0,
       maxCopiesPerBin = 1,
       penaltyPerMissingCopy = 0.0},
      {name = "balanced_md",
       resourceUsage = Vector.fromList [ii 4, ii 4],
       numCopies = 3,
       numOptionalCopies = 0,
       maxCopiesPerBin = 0,
       penaltyPerMissingCopy = 0.0},
      {name = "batch_spot",
       resourceUsage = Vector.fromList [ii 3, ii 3],
       numCopies = 1,
       numOptionalCopies = 2,
       maxCopiesPerBin = 2,
       penaltyPerMissingCopy = 45.0}
    ],
    maxBins = 6,
    costPerBin = SOME 100.0
  }

  (* ---- Part 2: 1D Cutting-Stock Benchmark (stock roll = 20, exact opt = 5 rolls) ---- *)

  val cuttingStockProblem : BinPack.vbp_problem = {
    name = "cutting_stock_roll20",
    resourceCapacity = Vector.fromList [ii 20],
    resourceNames = Vector.fromList ["length_cm"],
    items = Vector.fromList [
      {name = "cut_9", resourceUsage = Vector.fromList [ii 9], numCopies = 3,
       numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0},
      {name = "cut_7", resourceUsage = Vector.fromList [ii 7], numCopies = 3,
       numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0},
      {name = "cut_6", resourceUsage = Vector.fromList [ii 6], numCopies = 3,
       numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0},
      {name = "cut_4", resourceUsage = Vector.fromList [ii 4], numCopies = 4,
       numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0}
    ],
    maxBins = 0,
    costPerBin = SOME 1.0
  }

  (* ---- Part 3: 2D Orthogonal Packing with 90-Degree Rotation (10x10 sheets, exact opt = 2) ---- *)

  val sheet2dProblem : BinPack.pack2d_problem = {
    name = "sheet_metal_10x10",
    binWidth = ii 10,
    binHeight = ii 10,
    items = Vector.fromList [
      {shapes = Vector.fromList [{width = ii 6, height = ii 6}], value = ii 36, demand = 1},
      {shapes = Vector.fromList [{width = ii 10, height = ii 4}, {width = ii 4, height = ii 10}],
       value = ii 40, demand = 1},
      {shapes = Vector.fromList [{width = ii 6, height = ii 4}, {width = ii 4, height = ii 6}],
       value = ii 24, demand = 1},
      {shapes = Vector.fromList [{width = ii 5, height = ii 5}], value = ii 25, demand = 2},
      {shapes = Vector.fromList [{width = ii 10, height = ii 5}, {width = ii 5, height = ii 10}],
       value = ii 50, demand = 1}
    ],
    maxBins = SOME 3
  }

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
      (* 1. 2D Cloud-VM Vector Bin Packing via Brandao-Pedroso Arc-Flow     *)
      (* ================================================================== *)
      val () = BinPack.validateVbpProblem lim cloudVmProblem
      val vmGraph = BinPack.buildArcFlowGraph lim cloudVmProblem
      val vmNodes = Vector.length (#nodes vmGraph)
      val vmArcs = Vector.length (#arcs vmGraph)
      val () = need (vmNodes >= 2 andalso vmArcs >= 1,
                     "cloud-VM Arc-Flow DAG must be non-empty")

      val vmSolCp = BinPack.solveVbp {backend = BinPack.VbpCpSat, limits = lim} cloudVmProblem
      val vmSolMip = BinPack.solveVbp {backend = BinPack.VbpMilp, limits = lim} cloudVmProblem
      val vmRepCp = BinPack.checkVbpSolution (cloudVmProblem, #bins vmSolCp)
      val vmRepMip = BinPack.checkVbpSolution (cloudVmProblem, #bins vmSolMip)

      val () = need (#status vmSolCp = BinPack.Optimal andalso #status vmSolMip = BinPack.Optimal,
                     "cloud-VM Arc-Flow CP-SAT or MILP did not prove Optimal")
      val () = need (#feasible vmRepCp andalso #feasible vmRepMip,
                     "cloud-VM solution failed BinPack.checkVbpSolution")
      val () = need (#numBinsUsed vmSolCp = 3 andalso #numBinsUsed vmSolMip = 3
                     andalso #numBinsUsed vmRepCp = 3,
                     "expected exact 3 cloud hosts")
      val () = need (Real.abs (#objectiveValue vmSolCp - 345.0) < 1.0e~6
                     andalso Real.abs (#objectiveValue vmSolMip - 345.0) < 1.0e~6
                     andalso Real.abs (#objectiveValue vmRepCp - 345.0) < 1.0e~6,
                     "expected exact cloud-VM cost = 345.0")

      (* ================================================================== *)
      (* 2. 1D Cutting-Stock Arc-Flow + VBP Text Codec Round-Trip           *)
      (* ================================================================== *)
      val csGraph = BinPack.buildArcFlowGraph lim cuttingStockProblem
      val csSol = BinPack.solveVbp {backend = BinPack.VbpAuto, limits = lim} cuttingStockProblem
      val csRep = BinPack.checkVbpSolution (cuttingStockProblem, #bins csSol)
      val () = need (#status csSol = BinPack.Optimal andalso #feasible csRep
                     andalso #numBinsUsed csSol = 5 andalso #numBinsUsed csRep = 5,
                     "cutting-stock Arc-Flow expected optimal 5 rolls")

      (* ================================================================== *)
      (* 3. 2D Orthogonal Packing with 90-Degree Rotation (NoOverlap2D)     *)
      (* ================================================================== *)
      val () = BinPack.validatePack2dProblem lim sheet2dProblem
      val p2dSol = BinPack.solve2d {limits = lim} sheet2dProblem
      val p2dRep = BinPack.check2dSolution (sheet2dProblem, #placements p2dSol)
      val () = need (#status p2dSol = BinPack.Optimal andalso #feasible p2dRep
                     andalso #numBinsUsed p2dSol = 2 andalso #numBinsUsed p2dRep = 2,
                     "2D orthogonal packing expected optimal 2 sheets (100% area utilization)")
      val () = need (Vector.length (#placements p2dSol) = 6,
                     "expected 6 placed 2D rectangles")

      (* ================================================================== *)
      (* 4. Export VBP, 2D-BP, Protobuf .pb, JSON & Markdown + Round-Trips  *)
      (* ================================================================== *)
      val vbpText = CombOptCodec.formatVbp cloudVmProblem
      val p2dText = CombOptCodec.formatPack2d sheet2dProblem

      val (vbpSz, vbpPbSz, p2dSz, p2dPbSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pVbp = OS.Path.concat (dir, "cloud_vm.vbp")
            val pVbpPb = OS.Path.concat (dir, "cloud_vm.pb")
            val p2d = OS.Path.concat (dir, "sheet_2d.bp")
            val p2dPb = OS.Path.concat (dir, "sheet_2d.pb")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")

            val () = CombOptIo.writeVbp {compress = false} (pVbp, cloudVmProblem)
            val vbpReload = CombOptIo.readVbp lim pVbp
            val () = need (Vector.length (#items vbpReload) = Vector.length (#items cloudVmProblem)
                           andalso Vector.length (#resourceCapacity vbpReload) = 2,
                           "cloud_vm.vbp round-trip mismatch")

            val () = CombOptIo.writeVbpProto {compress = false} (pVbpPb, cloudVmProblem)
            val vbpPbReload = CombOptIo.readVbpProto lim pVbpPb
            val vbpPbSol = BinPack.solveVbp {backend = BinPack.VbpCpSat, limits = lim} vbpPbReload
            val () = need (#status vbpPbSol = BinPack.Optimal
                           andalso Real.abs (#objectiveValue vbpPbSol - 345.0) < 1.0e~6,
                           "cloud_vm.pb round-trip re-solve mismatch")

            (* UNIBO 2D-BP text and OR-Tools MultipleDimensionsBinPackingProblem
               expand multi-copy demands into individual rectangle items (6 total). *)
            val () = CombOptIo.writePack2d {compress = false} (p2d, sheet2dProblem)
            val p2dReload = CombOptIo.readPack2d lim 1 p2d
            val () = need (#binWidth p2dReload = ii 10 andalso #binHeight p2dReload = ii 10
                           andalso Vector.length (#items p2dReload) = 6,
                           "sheet_2d.bp round-trip mismatch")

            val () = CombOptIo.writePack2dProto {compress = false} (p2dPb, sheet2dProblem)
            val p2dPbReload = CombOptIo.readPack2dProto lim p2dPb
            val () = need (#binWidth p2dPbReload = ii 10 andalso #binHeight p2dPbReload = ii 10
                           andalso Vector.length (#items p2dPbReload) = 6,
                           "sheet_2d.pb round-trip mismatch")

            val vmBinsJson = Json.Array (List.tabulate (Vector.length (#bins vmSolCp), fn bIdx =>
              let val b = Vector.sub (#bins vmSolCp, bIdx)
              in
                Json.Object [
                  ("bin", Json.int bIdx),
                  ("items", Json.Array (List.tabulate (Vector.length (#itemIndices b), fn k =>
                    let
                      val itIdx = Vector.sub (#itemIndices b, k)
                      val cnt = Vector.sub (#itemCopies b, k)
                      val nm = #name (Vector.sub (#items cloudVmProblem, itIdx))
                    in
                      Json.Object [("name", Json.String nm), ("copies", Json.int cnt)]
                    end)))
                ]
              end))

            val p2dJson = Json.Array (List.tabulate (Vector.length (#placements p2dSol), fn k =>
              let val pl = Vector.sub (#placements p2dSol, k)
              in
                Json.Object [
                  ("itemIndex", Json.int (#itemIndex pl)),
                  ("copyIndex", Json.int (#copyIndex pl)),
                  ("binIndex", Json.int (#binIndex pl)),
                  ("shapeIndex", Json.int (#shapeIndex pl)),
                  ("x", Json.intInf (#x pl)),
                  ("y", Json.intInf (#y pl)),
                  ("width", Json.intInf (#width pl)),
                  ("height", Json.intInf (#height pl))
                ]
              end))

            val reportJson = Json.Object [
              ("example", Json.String "arcflow_bin_packing"),
              ("cloudVmVbp", Json.Object [
                ("statusCpSat", Json.String (BinPack.statusToString (#status vmSolCp))),
                ("statusMilp", Json.String (BinPack.statusToString (#status vmSolMip))),
                ("numBinsUsed", Json.int (#numBinsUsed vmSolCp)),
                ("objectiveValue", jsonReal (#objectiveValue vmSolCp)),
                ("dpStatesExplored", Json.int (#numDpStates vmGraph)),
                ("compressedNodes", Json.int vmNodes),
                ("compressedArcs", Json.int vmArcs),
                ("bins", vmBinsJson)
              ]),
              ("cuttingStock1d", Json.Object [
                ("status", Json.String (BinPack.statusToString (#status csSol))),
                ("numBinsUsed", Json.int (#numBinsUsed csSol)),
                ("dpStatesExplored", Json.int (#numDpStates csGraph)),
                ("compressedNodes", Json.int (Vector.length (#nodes csGraph))),
                ("compressedArcs", Json.int (Vector.length (#arcs csGraph)))
              ]),
              ("orthogonal2d", Json.Object [
                ("status", Json.String (BinPack.statusToString (#status p2dSol))),
                ("binWidth", Json.intInf (#binWidth sheet2dProblem)),
                ("binHeight", Json.intInf (#binHeight sheet2dProblem)),
                ("numBinsUsed", Json.int (#numBinsUsed p2dSol)),
                ("placements", p2dJson)
              ])
            ]
            val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
            val _ = Json.decode jsonText

            fun fmtPlacement (pl : BinPack.pack2d_placement) : string =
              "- Sheet " ^ Int.toString (#binIndex pl)
              ^ ": item " ^ Int.toString (#itemIndex pl)
              ^ " (copy " ^ Int.toString (#copyIndex pl) ^ ", orient " ^ Int.toString (#shapeIndex pl) ^ ")"
              ^ " at (" ^ fmtIntInf (#x pl) ^ ", " ^ fmtIntInf (#y pl) ^ ")"
              ^ " size " ^ fmtIntInf (#width pl) ^ "x" ^ fmtIntInf (#height pl) ^ "\n"

            val mdText = String.concat [
              "# Brandao-Pedroso Arc-Flow Vector Bin Packing & 2D Orthogonal Packing Report\n\n",
              "## 1. 2D Cloud-VM Vector Bin Packing (12 vCPU, 12 GiB RAM)\n",
              "- Compressed Arc-Flow DAG: ", Int.toString (#numDpStates vmGraph), " DP states -> ",
              Int.toString vmNodes, " nodes, ", Int.toString vmArcs, " arcs\n",
              "- CP-SAT Arc-Flow: status=", BinPack.statusToString (#status vmSolCp),
              ", hosts=", Int.toString (#numBinsUsed vmSolCp),
              ", cost=", fmtReal 2 (#objectiveValue vmSolCp), "\n",
              "- MILP Arc-Flow:   status=", BinPack.statusToString (#status vmSolMip),
              ", hosts=", Int.toString (#numBinsUsed vmSolMip),
              ", cost=", fmtReal 2 (#objectiveValue vmSolMip), "\n",
              "- Independent `BinPack.checkVbpSolution`: feasible=true\n\n",
              "```\n",
              CombOptPretty.vbpSolutionToString vmSolCp,
              "\n```\n\n",
              "## 2. 1D Cutting-Stock Benchmark (Roll Length = 20)\n",
              "- Compressed Arc-Flow DAG: ", Int.toString (#numDpStates csGraph), " DP states -> ",
              Int.toString (Vector.length (#nodes csGraph)), " nodes, ",
              Int.toString (Vector.length (#arcs csGraph)), " arcs\n",
              "- Optimal rolls = ", Int.toString (#numBinsUsed csSol), " (verified)\n\n",
              "## 3. 2D Orthogonal Rectangle Bin Packing with Rotation (`NoOverlap2D`)\n",
              "- 10x10 sheets: optimal bins = ", Int.toString (#numBinsUsed p2dSol),
              " (6 rectangles, 100% area utilization, verified)\n",
              String.concat (List.tabulate (Vector.length (#placements p2dSol), fn k =>
                fmtPlacement (Vector.sub (#placements p2dSol, k))))
            ]

            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)

            val s1 = Position.toInt (OS.FileSys.fileSize pVbp)
            val s2 = Position.toInt (OS.FileSys.fileSize pVbpPb)
            val s3 = Position.toInt (OS.FileSys.fileSize p2d)
            val s4 = Position.toInt (OS.FileSys.fileSize p2dPb)
            val s5 = Position.toInt (OS.FileSys.fileSize pJson)
            val s6 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size vbpText andalso s2 > 0
                           andalso s3 = String.size p2dText andalso s4 > 0
                           andalso s5 = String.size jsonText
                           andalso s6 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2, s3, s4, s5, s6)
          end)
    in
      print "=== Arc-Flow Vector Bin Packing & 2D Orthogonal Packing ===\n";
      print ("  Cloud-VM 2D:   hosts=" ^ Int.toString (#numBinsUsed vmSolCp)
             ^ " cost=" ^ fmtReal 2 (#objectiveValue vmSolCp)
             ^ " (VbpCpSat == VbpMilp, DAG " ^ Int.toString (#numDpStates vmGraph)
             ^ "dp->" ^ Int.toString vmNodes ^ "n/" ^ Int.toString vmArcs ^ "a)\n");
      print ("  Cutting-1D:    rolls=" ^ Int.toString (#numBinsUsed csSol)
             ^ " (DAG " ^ Int.toString (#numDpStates csGraph)
             ^ "dp->" ^ Int.toString (Vector.length (#nodes csGraph)) ^ "n/"
             ^ Int.toString (Vector.length (#arcs csGraph)) ^ "a, verified)\n");
      print ("  2D NoOverlap:  sheets=" ^ Int.toString (#numBinsUsed p2dSol)
             ^ " placements=" ^ Int.toString (Vector.length (#placements p2dSol))
             ^ " (10x10 exact tiling, verified)\n");
      print ("  Artifacts:     cloud_vm.vbp=" ^ Int.toString vbpSz
             ^ "B cloud_vm.pb=" ^ Int.toString vbpPbSz
             ^ "B sheet_2d.bp=" ^ Int.toString p2dSz
             ^ "B sheet_2d.pb=" ^ Int.toString p2dPbSz ^ "B\n");
      print ("  Reports:       results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  Saved:         " ^ dir
                 ^ " (cloud_vm.vbp, cloud_vm.pb, sheet_2d.bp, sheet_2d.pb, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help =>
        print (String.concat [
          "Usage: arcflow_bin_packing [--out DIR] [--help]\n",
          "  Solves 2D Cloud-VM Vector Bin Packing and 1D Cutting-Stock via\n",
          "  Brandao-Pedroso Arc-Flow (CP-SAT & MILP) plus 2D orthogonal rectangle\n",
          "  packing over CP-SAT NoOverlap2D, verified with BinPack checkers.\n"
        ])
    | Run outOpt => runExample outOpt
end

val () = ArcFlowBinPackingExample.main ()
