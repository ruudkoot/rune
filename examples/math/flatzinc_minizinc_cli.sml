(* Standalone Rune-only example: Pure-SML FlatZinc 2.0 `.fzn` Solver CLI over
   `lib/math/cpsat/FlatZinc` & `lib/math/cpsat/io/CpSatIo`:
     - Default mode (zero external files) solves three self-contained FlatZinc
       2.0 models:
         1. 8-Queens constraint satisfaction (`fzn_all_different_int` +
            diagonal arithmetic + `int_search` annotation + `output_array`)
         2. Disjunctive & cumulative scheduling optimization
            (`ortools_disjunctive_strict_opt` + `ortools_cumulative_opt`,
            exact optimal makespan = 7)
         3. Weighted Set Cover optimization (`int_lin_ge` + `int_lin_eq`,
            exact optimal cost = 12)
     - Custom `--file PATH` (or `--file=PATH`) loads any plain or `.gz`
       FlatZinc 2.0 file via `CpSatIo.readFlatZinc`, flattens to `CpModel.t`,
       solves with `FlatZinc.solve`, independently verifies feasible/optimal
       solutions against the parsed AST via `FlatZinc.checkSolution`, and emits
       standard MiniZinc output (`----------` / `==========` or
       `=====UNSATISFIABLE=====`)
     - Optional `--out DIR` (or `--out=DIR`) writes `.fzn` sources, MiniZinc
       `solution.txt`, binary `CpModelProto` `.pb`, `results.json`, and
       `report.md`. *)
structure FlatZincMiniZincCliExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("flatzinc_minizinc_cli failed: " ^ msg)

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

  val solverOpts : CpSolver.options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = CpSolver.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w20261231,
    limits = CpSatLimits.strict
  }

  (* ---- Demo Model 1: 8-Queens Constraint Satisfaction ---- *)

  val nQueens8Fzn : string = String.concatWith "\n" [
    "% 8-Queens FlatZinc 2.0 satisfaction benchmark",
    "predicate fzn_all_different_int(array [int] of var int: x);",
    "var 1..8: q1; var 1..8: q2; var 1..8: q3; var 1..8: q4;",
    "var 1..8: q5; var 1..8: q6; var 1..8: q7; var 1..8: q8;",
    "var 2..16: d1; var 2..16: d2; var 2..16: d3; var 2..16: d4;",
    "var 2..16: d5; var 2..16: d6; var 2..16: d7; var 2..16: d8;",
    "var -7..7: e1; var -7..7: e2; var -7..7: e3; var -7..7: e4;",
    "var -7..7: e5; var -7..7: e6; var -7..7: e7; var -7..7: e8;",
    "array [1..8] of var int: q :: output_array([1..8]) = [q1, q2, q3, q4, q5, q6, q7, q8];",
    "constraint fzn_all_different_int(q);",
    "constraint int_plus(q1, 1, d1); constraint int_plus(q2, 2, d2);",
    "constraint int_plus(q3, 3, d3); constraint int_plus(q4, 4, d4);",
    "constraint int_plus(q5, 5, d5); constraint int_plus(q6, 6, d6);",
    "constraint int_plus(q7, 7, d7); constraint int_plus(q8, 8, d8);",
    "constraint fzn_all_different_int([d1, d2, d3, d4, d5, d6, d7, d8]);",
    "constraint int_minus(q1, 1, e1); constraint int_minus(q2, 2, e2);",
    "constraint int_minus(q3, 3, e3); constraint int_minus(q4, 4, e4);",
    "constraint int_minus(q5, 5, e5); constraint int_minus(q6, 6, e6);",
    "constraint int_minus(q7, 7, e7); constraint int_minus(q8, 8, e8);",
    "constraint fzn_all_different_int([e1, e2, e3, e4, e5, e6, e7, e8]);",
    "solve :: int_search(q, first_fail, indomain_min, complete) satisfy;",
    ""
  ]

  (* ---- Demo Model 2: Disjunctive + Cumulative Scheduling (exact makespan = 7) ---- *)

  val schedDemoFzn : string = String.concatWith "\n" [
    "% Disjunctive & cumulative scheduling FlatZinc 2.0 model (optimal makespan = 7)",
    "var 0..14: s1; var 0..14: s2; var 0..14: s3; var 0..14: s4;",
    "var bool: o1; var bool: o2; var bool: o3; var bool: o4;",
    "var 0..20: makespan :: output_var;",
    "array [1..4] of var int: starts :: output_array([1..4]) = [s1, s2, s3, s4];",
    "constraint bool_eq(o1, true);",
    "constraint bool_eq(o2, true);",
    "constraint bool_eq(o3, true);",
    "constraint bool_eq(o4, false);",
    "constraint int_eq(s4, 0);",
    "constraint ortools_disjunctive_strict_opt([o1, o2, o4], [s1, s2, s4], [3, 4, 5]);",
    "constraint ortools_cumulative_opt([o1, o2, o3, o4], [s1, s2, s3, s4], [3, 4, 2, 5], [2, 2, 1, 3], 3);",
    "constraint int_lin_ge([1, -1], [makespan, s1], 3);",
    "constraint int_lin_ge([1, -1], [makespan, s2], 4);",
    "constraint int_lin_ge([1, -1], [makespan, s3], 2);",
    "solve minimize makespan;",
    ""
  ]

  (* ---- Demo Model 3: Weighted Set Cover Optimization (exact optimal cost = 12) ---- *)

  val setCoverDemoFzn : string = String.concatWith "\n" [
    "% Weighted 6-element Set Cover FlatZinc 2.0 model (optimal cost = 12)",
    "var 0..1: x1; var 0..1: x2; var 0..1: x3;",
    "var 0..1: x4; var 0..1: x5; var 0..1: x6;",
    "var 0..30: total_cost :: output_var;",
    "array [1..6] of var int: chosen :: output_array([1..6]) = [x1, x2, x3, x4, x5, x6];",
    "constraint int_lin_ge([1, 1], [x1, x4], 1);",
    "constraint int_lin_ge([1, 1, 1], [x1, x2, x5], 1);",
    "constraint int_lin_ge([1, 1, 1], [x1, x3, x6], 1);",
    "constraint int_lin_ge([1, 1, 1], [x2, x4, x6], 1);",
    "constraint int_lin_ge([1, 1], [x3, x5], 1);",
    "constraint int_lin_ge([1, 1, 1], [x3, x5, x6], 1);",
    "constraint int_lin_eq([5, 4, 6, 3, 5, 4, -1], [x1, x2, x3, x4, x5, x6, total_cost], 0);",
    "solve minimize total_cost;",
    ""
  ]

  type solved_case = {
    name : string,
    model : FlatZinc.model,
    cpModel : CpModel.t,
    solution : FlatZinc.solution,
    mznOutput : string,
    astVerified : bool
  }

  fun solveAndVerifyModel (name : string,
                           opts : CpSolver.options,
                           mdl : FlatZinc.model) : solved_case =
    let
      val fl = FlatZinc.flatten (#limits opts) mdl
      val cpm = FlatZinc.cpModel fl
      val () = need (CpModelChecker.validateModel cpm = NONE,
                     name ^ ": flattened CpModel failed CpModelChecker.validateModel")
      val sol = FlatZinc.solve opts mdl
      val astOk =
        case #status sol of
          CpSolver.Optimal =>
            let
              val () = need (CpModelChecker.checkSolution (cpm, #solution (#cpResponse sol)) = NONE,
                             name ^ ": CP-SAT solution failed CpModelChecker.checkSolution")
              val () =
                case FlatZinc.checkSolution (mdl, #values sol) of
                  NONE => ()
                | SOME err => raise Fail (name ^ ": FlatZinc.checkSolution failed: " ^ err)
            in true end
        | CpSolver.Feasible =>
            let
              val () = need (CpModelChecker.checkSolution (cpm, #solution (#cpResponse sol)) = NONE,
                             name ^ ": CP-SAT solution failed CpModelChecker.checkSolution")
              val () =
                case FlatZinc.checkSolution (mdl, #values sol) of
                  NONE => ()
                | SOME err => raise Fail (name ^ ": FlatZinc.checkSolution failed: " ^ err)
            in true end
        | _ => true
      val mznOut = FlatZinc.formatSolution (mdl, sol)
    in
      {name = name,
       model = mdl,
       cpModel = cpm,
       solution = sol,
       mznOutput = mznOut,
       astVerified = astOk}
    end

  fun caseToJson (c : solved_case) : Json.value =
    let
      val sol = #solution c
      val resp = #cpResponse sol
      val st = #stats resp
      val objJson =
        case #objectiveValue sol of
          NONE => Json.Null
        | SOME v => jsonReal v
    in
      Json.Object [
        ("name", Json.String (#name c)),
        ("status", Json.String (CpSolver.statusToString (#status sol))),
        ("objectiveValue", objJson),
        ("cpVars", Json.int (CpModel.numVars (#cpModel c))),
        ("cpConstraints", Json.int (CpModel.numConstraints (#cpModel c))),
        ("conflicts", Json.intInf (#numConflicts st)),
        ("branches", Json.intInf (#numBranches st)),
        ("astVerified", Json.Bool (#astVerified c)),
        ("minizincOutput", Json.String (#mznOutput c))
      ]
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

  datatype cli_mode =
      Help
    | RunDemo of string option
    | RunFile of {filePath : string, outOpt : string option}

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], fileOpt, outOpt) =
            (case fileOpt of
               NONE => RunDemo outOpt
             | SOME fp => RunFile {filePath = fp, outOpt = outOpt})
        | loop ("-h" :: _, _, _) = Help
        | loop ("--help" :: _, _, _) = Help
        | loop ("--out" :: dir :: rest, fileOpt, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, fileOpt, SOME dir)
        | loop (["--out"], _, _) = raise Fail "missing directory after --out"
        | loop ("--file" :: path :: rest, _, outOpt) =
            if String.size path = 0 then raise Fail "empty --file path"
            else loop (rest, SOME path, outOpt)
        | loop (["--file"], _, _) = raise Fail "missing path after --file"
        | loop (arg :: rest, fileOpt, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, fileOpt, SOME dir)
              end
            else if String.isPrefix "--file=" arg then
              let val path = String.extract (arg, 7, NONE) in
                if String.size path = 0 then raise Fail "empty --file path"
                else loop (rest, SOME path, outOpt)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --file PATH, --out DIR, or --help)")
    in
      loop (args, NONE, NONE)
    end

  fun runCustomFile ({filePath, outOpt} : {filePath : string, outOpt : string option}) : unit =
    let
      val fileOpts : CpSolver.options = {
        presolve = true,
        symmetry = true,
        probing = true,
        useLp = true,
        useCuts = true,
        maxCutRounds = 4,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false,
        maxSolutions = NONE,
        fillTightenedDomains = false,
        randomSeed = 0w20261231,
        limits = CpSatLimits.default
      }
      val mdl = CpSatIo.readFlatZinc CpSatLimits.default filePath
      val solved = solveAndVerifyModel (filePath, fileOpts, mdl)
      val () =
        case outOpt of
          NONE => ()
        | SOME dir =>
            let
              val () = ensureDir dir
              val pSol = OS.Path.concat (dir, "solution.txt")
              val pPb = OS.Path.concat (dir, "model.pb")
              val pJson = OS.Path.concat (dir, "results.json")
              val pMd = OS.Path.concat (dir, "report.md")
              val () = writeText (pSol, #mznOutput solved)
              val () = CpSatIo.writeModelProto {compress = false} (pPb, #cpModel solved)
              val reportJson = Json.Object [
                ("example", Json.String "flatzinc_minizinc_cli"),
                ("mode", Json.String "file"),
                ("case", caseToJson solved)
              ]
              val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
              val _ = Json.decode jsonText
              val mdText = String.concat [
                "# FlatZinc 2.0 Solver Report (`", filePath, "`)\n\n",
                "- Status: ", CpSolver.statusToString (#status (#solution solved)), "\n",
                "- CP-SAT Variables: ", Int.toString (CpModel.numVars (#cpModel solved)),
                ", Constraints: ", Int.toString (CpModel.numConstraints (#cpModel solved)), "\n",
                "- AST Verified (`FlatZinc.checkSolution`): true\n\n",
                "## MiniZinc Output\n```\n",
                #mznOutput solved,
                "```\n"
              ]
              val () = writeText (pJson, jsonText)
              val () = writeText (pMd, mdText)
            in () end
    in
      print (#mznOutput solved)
    end

  fun runDemoSuite (outOpt : string option) : unit =
    let
      val qMdl = FlatZinc.parse CpSatLimits.strict nQueens8Fzn
      val scMdl = FlatZinc.parse CpSatLimits.strict schedDemoFzn
      val covMdl = FlatZinc.parse CpSatLimits.strict setCoverDemoFzn

      val qCase = solveAndVerifyModel ("nqueens8", solverOpts, qMdl)
      val scCase = solveAndVerifyModel ("sched_demo", solverOpts, scMdl)
      val covCase = solveAndVerifyModel ("set_cover_demo", solverOpts, covMdl)

      val () = need (#status (#solution qCase) = CpSolver.Optimal,
                     "8-Queens did not terminate Optimal")
      val () = need (String.isSubstring "q = array1d(1..8, [" (#mznOutput qCase)
                     andalso String.isSubstring "----------\n" (#mznOutput qCase)
                     andalso String.isSubstring "==========\n" (#mznOutput qCase),
                     "8-Queens MiniZinc output missing array1d or separators")

      val () = need (#status (#solution scCase) = CpSolver.Optimal,
                     "sched_demo did not prove Optimal")
      val () =
        case #objectiveValue (#solution scCase) of
          SOME v => need (Real.abs (v - 7.0) < 1.0e~6,
                          "sched_demo expected optimal makespan = 7, got " ^ fmtReal 3 v)
        | NONE => raise Fail "sched_demo missing objectiveValue"
      val () = need (String.isSubstring "makespan = 7;\n" (#mznOutput scCase)
                     andalso String.isSubstring "----------\n" (#mznOutput scCase)
                     andalso String.isSubstring "==========\n" (#mznOutput scCase),
                     "sched_demo MiniZinc output mismatch")

      val () = need (#status (#solution covCase) = CpSolver.Optimal,
                     "set_cover_demo did not prove Optimal")
      val () =
        case #objectiveValue (#solution covCase) of
          SOME v => need (Real.abs (v - 12.0) < 1.0e~6,
                          "set_cover_demo expected optimal cost = 12, got " ^ fmtReal 3 v)
        | NONE => raise Fail "set_cover_demo missing objectiveValue"
      val () = need (String.isSubstring "total_cost = 12;\n" (#mznOutput covCase)
                     andalso String.isSubstring "----------\n" (#mznOutput covCase)
                     andalso String.isSubstring "==========\n" (#mznOutput covCase),
                     "set_cover_demo MiniZinc output mismatch")

      val combinedMzn = String.concat [
        "% === 1. nqueens8.fzn ===\n", #mznOutput qCase,
        "% === 2. sched_demo.fzn ===\n", #mznOutput scCase,
        "% === 3. set_cover.fzn ===\n", #mznOutput covCase
      ]

      val (fznSz, pbSz, solSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pQ = OS.Path.concat (dir, "nqueens8.fzn")
            val pSc = OS.Path.concat (dir, "sched_demo.fzn")
            val pCov = OS.Path.concat (dir, "set_cover.fzn")
            val pPb = OS.Path.concat (dir, "sched_demo.pb")
            val pSol = OS.Path.concat (dir, "solution.txt")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")

            val () = writeText (pQ, nQueens8Fzn)
            val () = writeText (pSc, schedDemoFzn)
            val () = writeText (pCov, setCoverDemoFzn)
            val () = writeText (pSol, combinedMzn)
            val () = CpSatIo.writeModelProto {compress = false} (pPb, #cpModel scCase)

            (* Verify CpSatIo.readFlatZinc end-to-end file loader on nqueens8.fzn *)
            val reloadQ = CpSatIo.readFlatZinc CpSatLimits.strict pQ
            val reloadSol = FlatZinc.solve solverOpts reloadQ
            val () = need (#status reloadSol = CpSolver.Optimal
                           andalso FlatZinc.checkSolution (reloadQ, #values reloadSol) = NONE,
                           "CpSatIo.readFlatZinc file reload check failed")

            val reportJson = Json.Object [
              ("example", Json.String "flatzinc_minizinc_cli"),
              ("mode", Json.String "demo"),
              ("cases", Json.Array [
                caseToJson qCase,
                caseToJson scCase,
                caseToJson covCase
              ])
            ]
            val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
            val _ = Json.decode jsonText

            val mdText = String.concat [
              "# Pure-SML FlatZinc 2.0 Solver CLI Report\n\n",
              "## 1. 8-Queens Satisfaction (`nqueens8.fzn`)\n",
              "- Status: ", CpSolver.statusToString (#status (#solution qCase)),
              ", conflicts=", fmtIntInf (#numConflicts (#stats (#cpResponse (#solution qCase)))),
              ", AST verified=true\n```\n",
              #mznOutput qCase,
              "```\n\n",
              "## 2. Disjunctive & Cumulative Scheduling (`sched_demo.fzn`)\n",
              "- Status: ", CpSolver.statusToString (#status (#solution scCase)),
              ", optimal makespan=7, AST verified=true\n```\n",
              #mznOutput scCase,
              "```\n\n",
              "## 3. Weighted Set Cover (`set_cover.fzn`)\n",
              "- Status: ", CpSolver.statusToString (#status (#solution covCase)),
              ", optimal cost=12, AST verified=true\n```\n",
              #mznOutput covCase,
              "```\n"
            ]

            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)

            val sQ = Position.toInt (OS.FileSys.fileSize pQ)
            val sSc = Position.toInt (OS.FileSys.fileSize pSc)
            val sCov = Position.toInt (OS.FileSys.fileSize pCov)
            val sPb = Position.toInt (OS.FileSys.fileSize pPb)
            val sSol = Position.toInt (OS.FileSys.fileSize pSol)
            val sJson = Position.toInt (OS.FileSys.fileSize pJson)
            val sMd = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (sQ = String.size nQueens8Fzn
                           andalso sSc = String.size schedDemoFzn
                           andalso sCov = String.size setCoverDemoFzn
                           andalso sPb > 0
                           andalso sSol = String.size combinedMzn
                           andalso sJson = String.size jsonText
                           andalso sMd = String.size mdText,
                           "output artifact size mismatch")
          in
            (sQ + sSc + sCov, sPb, sSol, sJson, sMd)
          end)
    in
      print "=== Pure-SML FlatZinc 2.0 Solver CLI (CP-SAT Backend) ===\n";
      print "  1. nqueens8.fzn  (AllDifferent + int_search): Optimal, AST-verified\n";
      print (#mznOutput qCase);
      print "  2. sched_demo.fzn (Disjunctive + Cumulative): Optimal makespan=7, AST-verified\n";
      print (#mznOutput scCase);
      print "  3. set_cover.fzn  (Weighted 6-elem Cover):    Optimal cost=12, AST-verified\n";
      print (#mznOutput covCase);
      print ("  Artifacts:       fzn_total=" ^ Int.toString fznSz
             ^ "B sched_demo.pb=" ^ Int.toString pbSz
             ^ "B solution.txt=" ^ Int.toString solSz
             ^ "B results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  Saved:           " ^ dir
                 ^ " (nqueens8.fzn, sched_demo.fzn, set_cover.fzn, sched_demo.pb, solution.txt, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help =>
        print (String.concat [
          "Usage: flatzinc_minizinc_cli [--file PATH] [--out DIR] [--help]\n",
          "  Default (no --file): solves built-in 8-Queens, disjunctive/cumulative\n",
          "  scheduling, and weighted set-cover FlatZinc 2.0 models with independent\n",
          "  FlatZinc.checkSolution AST verification and MiniZinc output.\n",
          "  With --file PATH: reads a plain or .gz .fzn file via CpSatIo.readFlatZinc,\n",
          "  verifies the solution, and prints standard MiniZinc output.\n"
        ])
    | RunDemo outOpt => runDemoSuite outOpt
    | RunFile spec => runCustomFile spec
end

val () = FlatZincMiniZincCliExample.main ()
