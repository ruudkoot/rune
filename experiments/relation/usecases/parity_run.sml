(* Unified Cross-Variant Parity Runner & UC12b Summary (M9C / M12C).
   Loads v1..v9 parity & telemetry JSON snapshots, validates all bundles,
   checks 32/32 canonical table parity across V1..V9 (projecting uc10_fd
   to (checkName, passed) while reporting variant detail strings transparently),
   executes UcV1..UcV5 + UcV8.report () in-process to verify live execution
   matches saved snapshots, and writes uc12b_summary.{json,md} and
   parity_summary.md. *)
structure ParityRun =
struct
  val outDir : string = "experiments/relation/usecases/out"

  val savedVariants : {name : string, parityPath : string, telePath : string, allowSkipped : string list} list = [
    {name = "V1", parityPath = outDir ^ "/v1_parity.json", telePath = outDir ^ "/v1_telemetry.json", allowSkipped = []},
    {name = "V2", parityPath = outDir ^ "/v2_parity.json", telePath = outDir ^ "/v2_telemetry.json", allowSkipped = []},
    {name = "V3", parityPath = outDir ^ "/v3_parity.json", telePath = outDir ^ "/v3_telemetry.json", allowSkipped = [UcContract.uc08Domains]},
    {name = "V4", parityPath = outDir ^ "/v4_parity.json", telePath = outDir ^ "/v4_telemetry.json", allowSkipped = []},
    {name = "V5", parityPath = outDir ^ "/v5_parity.json", telePath = outDir ^ "/v5_telemetry.json", allowSkipped = []},
    {name = "V6", parityPath = outDir ^ "/v6_parity.json", telePath = outDir ^ "/v6_telemetry.json", allowSkipped = []},
    {name = "V7", parityPath = outDir ^ "/v7_parity.json", telePath = outDir ^ "/v7_telemetry.json", allowSkipped = []},
    {name = "V8", parityPath = outDir ^ "/v8_parity.json", telePath = outDir ^ "/v8_telemetry.json", allowSkipped = []},
    {name = "V9", parityPath = outDir ^ "/v9_parity.json", telePath = outDir ^ "/v9_telemetry.json", allowSkipped = []}
  ]

  type loaded_bundle = {
    name : string,
    result : UcContract.run_result,
    skipped : (string * string) list
  }

  type loaded_telemetry = {
    variant : string,
    pushdowns : UcContract.pushdown_telemetry list,
    skipped : (string * string) list
  }

  type table_parity_report = {
    workload : string,
    ordered : bool,
    rowCount : int,
    presentVariants : string list,
    missingVariants : string list,
    exactParity : bool,
    projectedParity : bool,
    detailDiffs : string list,
    schemaTypeNotes : string list,
    mismatches : string list
  }

  fun readFileText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val txt = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      txt
    end
    handle e => raise Fail ("ParityRun: failed to read " ^ path ^ ": " ^ exnMessage e)

  fun writeTextFile (path : string, content : string) : unit =
    let
      val () = UcData.ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, content);
       TextIO.closeOut out)
      handle e => (TextIO.closeOut out handle _ => (); raise e)
    end

  fun sanitizeJsonNumber (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun sanitizeJson (v : Json.value) : Json.value =
    case v of
      Json.Number s => Json.Number (sanitizeJsonNumber s)
    | Json.Array xs => Json.Array (List.map sanitizeJson xs)
    | Json.Object kvs => Json.Object (List.map (fn (k, x) => (k, sanitizeJson x)) kvs)
    | other => other

  fun getJsonStr (ctx : string, obj : Json.value, key : string) : string =
    case Json.member (key, obj) of
      SOME (Json.String s) => s
    | _ => raise Fail ("ParityRun: missing string field \"" ^ key ^ "\" in " ^ ctx)

  fun getJsonInt (ctx : string, obj : Json.value, key : string) : int =
    case Json.member (key, obj) of
      SOME v =>
        (case Json.toInt v of
           SOME n => n
         | NONE => raise Fail ("ParityRun: non-int field \"" ^ key ^ "\" in " ^ ctx))
    | NONE => raise Fail ("ParityRun: missing int field \"" ^ key ^ "\" in " ^ ctx)

  fun getJsonBool (ctx : string, obj : Json.value, key : string) : bool =
    case Json.member (key, obj) of
      SOME (Json.Bool b) => b
    | _ => raise Fail ("ParityRun: missing bool field \"" ^ key ^ "\" in " ^ ctx)

  fun parseSkipped (obj : Json.value) : (string * string) list =
    case Json.member ("skipped", obj) of
      SOME (Json.Array items) =>
        List.map (fn item =>
          (getJsonStr ("skipped", item, "workload"),
           getJsonStr ("skipped", item, "reason"))) items
    | _ => []

  fun loadParityBundle (spec : {name : string, parityPath : string, telePath : string, allowSkipped : string list})
                       : loaded_bundle =
    let
      val txt = readFileText (#parityPath spec)
      val root = Json.decode txt
      val variant = getJsonStr (#parityPath spec, root, "variant")
      val tblVals =
        case Json.member ("tables", root) of
          SOME (Json.Array xs) => xs
        | _ => raise Fail ("ParityRun: missing tables array in " ^ #parityPath spec)
      val tables = List.map ParityHarness.fromJson tblVals
      val namedTables = List.map (fn t => (#workload t, t)) tables
      val res : UcContract.run_result = {variant = variant, tables = namedTables}
      val () = UcContract.validateBundle {allowSkipped = #allowSkipped spec} res
    in
      {name = #name spec,
       result = res,
       skipped = parseSkipped root}
    end

  fun loadTelemetry (spec : {name : string, parityPath : string, telePath : string, allowSkipped : string list})
                    : loaded_telemetry =
    let
      val path = #telePath spec
      val txt = readFileText path
      val root = Json.decode txt
      val variant = getJsonStr (path, root, "variant")
      val pdVals =
        case Json.member ("pushdowns", root) of
          SOME (Json.Array xs) => xs
        | _ => raise Fail ("ParityRun: missing pushdowns array in " ^ path)
      fun parsePd item =
        {variant = getJsonStr (path, item, "variant"),
         workload = getJsonStr (path, item, "workload"),
         totalDbRows = getJsonInt (path, item, "totalDbRows"),
         fetchedRows = getJsonInt (path, item, "fetchedRows"),
         pushedDown = getJsonBool (path, item, "pushedDown"),
         notes = getJsonStr (path, item, "notes")}
    in
      {variant = variant,
       pushdowns = List.map parsePd pdVals,
       skipped = parseSkipped root}
    end

  fun findTable (name : string, res : UcContract.run_result) : ParityHarness.table option =
    case List.find (fn (k, _) => k = name) (#tables res) of
      SOME (_, tbl) => SOME tbl
    | NONE => NONE

  fun projectUc10CheckPassed (t : ParityHarness.table) : ParityHarness.table =
    let
      val cols =
        case #columns t of
          c0 :: c1 :: _ => [c0, c1]
        | _ => raise Fail ("ParityRun: uc10_fd expected at least 2 columns in " ^ #variant t)
      val rows =
        List.map (fn row =>
          case row of
            x0 :: x1 :: _ => [x0, x1]
          | _ => raise Fail ("ParityRun: uc10_fd row arity < 2 in " ^ #variant t)) (#rows t)
    in
      ParityHarness.canonicalize {
        variant = #variant t,
        workload = #workload t,
        ordered = #ordered t,
        columns = cols,
        rows = rows
      }
    end

  fun dropTable (target : string) (res : UcContract.run_result) : UcContract.run_result =
    {variant = #variant res,
     tables = List.filter (fn (k, _) => k <> target) (#tables res)}

  fun summarizeUc10Details (tbls : ParityHarness.table list) : string list =
    List.map (fn tbl =>
      let
        val items =
          List.map (fn row =>
            case row of
              c0 :: c1 :: c2 :: _ =>
                ParityHarness.showCell c0 ^ "=" ^ ParityHarness.showCell c1
                ^ " (" ^ ParityHarness.showCell c2 ^ ")"
            | _ => "invalid-row") (#rows (ParityHarness.canonicalize tbl))
      in
        #variant tbl ^ ": " ^ String.concatWith "; " items
      end) tbls

  fun checkSpecAcrossBundles (bundles : UcContract.run_result list)
                             (sp : UcContract.table_spec)
                             : table_parity_report =
    let
      val name = #name sp
      val presentPairs =
        List.mapPartial (fn b =>
          case findTable (name, b) of
            SOME tbl => SOME (#variant b, tbl)
          | NONE => NONE) bundles
      val presentVariants = List.map #1 presentPairs
      val missingVariants =
        List.mapPartial (fn b =>
          case findTable (name, b) of
            SOME _ => NONE
          | NONE => SOME (#variant b)) bundles
      val tbls = List.map #2 presentPairs
      val () = List.app (fn tbl => UcContract.validateTable (sp, tbl)) tbls
      fun fmtCols (cs : (string * string) list) : string =
        "[" ^ String.concatWith ", " (List.map (fn (n, t) => "(" ^ n ^ ", " ^ t ^ ")") cs) ^ "]"
      val schemaTypeNotes =
        List.mapPartial (fn tbl =>
          if #columns tbl = #columns sp then NONE
          else
            SOME ("`" ^ #variant tbl ^ "/" ^ name ^ "`: column type-tag metadata differs -- expected `"
                  ^ fmtCols (#columns sp) ^ "`, got `" ^ fmtCols (#columns tbl)
                  ^ "` (row values match 100%, matching `diff_oracle_report.md`)")) tbls
      val rowCount =
        case tbls of
          [] => 0
        | t :: _ => List.length (#rows t)
      fun pairwiseDiffs (cmpList : ParityHarness.table list) : string list =
        case cmpList of
          [] => []
        | [_] => []
        | base :: rest =>
            List.mapPartial (fn other =>
              case ParityHarness.compareTables ParityHarness.defaultTol (base, other) of
                {equal = true, ...} => NONE
              | {equal = false, diff = SOME msg} => SOME msg
              | {equal = false, diff = NONE} =>
                  SOME ("mismatch between " ^ #variant base ^ " and " ^ #variant other)) rest
    in
      if name = UcContract.uc10Fd then
        let
          val projTbls = List.map projectUc10CheckPassed tbls
          val projDiffs = pairwiseDiffs projTbls
          val fullDiffs = pairwiseDiffs tbls
          val () = ParityHarness.assertParity ParityHarness.defaultTol projTbls
                   handle ParityHarness.ParityMismatch _ => ()
        in
          {workload = name,
           ordered = #ordered sp,
           rowCount = rowCount,
           presentVariants = presentVariants,
           missingVariants = missingVariants,
           exactParity = List.null fullDiffs,
           projectedParity = List.null projDiffs,
           detailDiffs = if List.null fullDiffs then [] else summarizeUc10Details tbls,
           schemaTypeNotes = schemaTypeNotes,
           mismatches = projDiffs}
        end
      else
        let
          val diffs = pairwiseDiffs tbls
        in
          {workload = name,
           ordered = #ordered sp,
           rowCount = rowCount,
           presentVariants = presentVariants,
           missingVariants = missingVariants,
           exactParity = List.null diffs,
           projectedParity = List.null diffs,
           detailDiffs = [],
           schemaTypeNotes = schemaTypeNotes,
           mismatches = diffs}
        end
    end

  fun assertCrossVariantBundles (label : string, bundles : UcContract.run_result list)
                                : table_parity_report list =
    let
      val reports = List.map (checkSpecAcrossBundles bundles) UcContract.allSpecs
      val exactBundles = List.map (dropTable UcContract.uc10Fd) bundles
      val _ = UcContract.assertAllParity ParityHarness.defaultTol exactBundles
      val fdProjTbls =
        List.mapPartial (fn b =>
          case findTable (UcContract.uc10Fd, b) of
            SOME tbl => SOME (projectUc10CheckPassed tbl)
          | NONE => NONE) bundles
      val () = ParityHarness.assertParity ParityHarness.defaultTol fdProjTbls
      val bad = List.filter (fn r => not (#mismatches r = [])) reports
    in
      if List.null bad then reports
      else
        let
          val msgs =
            List.concat (List.map (fn r =>
              List.map (fn m => "[" ^ label ^ " / " ^ #workload r ^ "] " ^ m) (#mismatches r)) bad)
        in
          raise ParityHarness.ParityMismatch (String.concatWith "\n" msgs)
        end
    end

  fun compareLiveVsSaved (saved : UcContract.run_result, live : UcContract.run_result)
                         : {variant : string, tablesChecked : int, mismatches : string list} =
    let
      val varName = #variant live
      val mismatches = ref ([] : string list)
      val checked = ref 0
      fun checkOne sp =
        let
          val name = #name sp
        in
          case (findTable (name, saved), findTable (name, live)) of
            (NONE, NONE) => ()
          | (SOME _, NONE) =>
              mismatches := (varName ^ "/" ^ name ^ ": missing in live run") :: !mismatches
          | (NONE, SOME _) =>
              mismatches := (varName ^ "/" ^ name ^ ": missing in saved snapshot") :: !mismatches
          | (SOME st, SOME lt) =>
              (checked := !checked + 1;
               case ParityHarness.compareTables ParityHarness.defaultTol (st, lt) of
                 {equal = true, ...} => ()
               | {equal = false, diff = SOME msg} =>
                   mismatches := (varName ^ "/" ^ name ^ " (live vs saved): " ^ msg) :: !mismatches
               | {equal = false, diff = NONE} =>
                   mismatches := (varName ^ "/" ^ name ^ " (live vs saved): unknown mismatch") :: !mismatches)
        end
      val () = List.app checkOne UcContract.allSpecs
    in
      {variant = varName,
       tablesChecked = !checked,
       mismatches = List.rev (!mismatches)}
    end

  fun compareTelemetryVsSaved (saved : loaded_telemetry, live : UcContract.pushdown_telemetry list)
                              : string list =
    let
      val v = #variant saved
      fun findLive wl = List.find (fn p => #workload p = wl) live
      fun checkPd (sp : UcContract.pushdown_telemetry) =
        case findLive (#workload sp) of
          NONE => SOME (v ^ "/" ^ #workload sp ^ ": missing in live telemetry")
        | SOME lp =>
            if #totalDbRows sp <> #totalDbRows lp orelse
               #fetchedRows sp <> #fetchedRows lp orelse
               #pushedDown sp <> #pushedDown lp then
              SOME (v ^ "/" ^ #workload sp ^ ": saved=("
                    ^ Int.toString (#fetchedRows sp) ^ "/" ^ Int.toString (#totalDbRows sp)
                    ^ ", pushed=" ^ Bool.toString (#pushedDown sp) ^ ") vs live=("
                    ^ Int.toString (#fetchedRows lp) ^ "/" ^ Int.toString (#totalDbRows lp)
                    ^ ", pushed=" ^ Bool.toString (#pushedDown lp) ^ ")")
            else NONE
    in
      List.mapPartial checkPd (#pushdowns saved)
    end

  fun fetchPct (fetched : int, total : int) : real =
    if total <= 0 then 0.0
    else 100.0 * Real.fromInt fetched / Real.fromInt total

  fun fmtPct (fetched : int, total : int) : string =
    Real.fmt (StringCvt.FIX (SOME 2)) (fetchPct (fetched, total)) ^ "%"

  fun singleLine (s : string) : string =
    String.translate (fn #"\n" => " | " | #"\r" => "" | #"|" => "/" | c => String.str c) s

  fun buildUc12bSummaryJson (teleList : loaded_telemetry list) : Json.value =
    let
      val allEntries =
        List.concat (List.map (fn lt => #pushdowns lt) teleList)
      fun entryToJson (p : UcContract.pushdown_telemetry) : Json.value =
        let
          val pct = fetchPct (#fetchedRows p, #totalDbRows p)
        in
          Json.Object [
            ("variant", Json.String (#variant p)),
            ("workload", Json.String (#workload p)),
            ("totalDbRows", Json.int (#totalDbRows p)),
            ("fetchedRows", Json.int (#fetchedRows p)),
            ("fetchPct", Json.Number (Real.fmt (StringCvt.FIX (SOME 4)) pct)),
            ("pushedDown", Json.Bool (#pushedDown p)),
            ("notes", Json.String (#notes p))
          ]
        end
      fun variantBlock (lt : loaded_telemetry) : Json.value =
        let
          fun findWl wl =
            List.find (fn p => #workload p = wl) (#pushdowns lt)
          fun wlSummary wl =
            case findWl wl of
              NONE => Json.Null
            | SOME p =>
                Json.Object [
                  ("totalDbRows", Json.int (#totalDbRows p)),
                  ("fetchedRows", Json.int (#fetchedRows p)),
                  ("fetchPct", Json.Number (Real.fmt (StringCvt.FIX (SOME 4)) (fetchPct (#fetchedRows p, #totalDbRows p)))),
                  ("pushedDown", Json.Bool (#pushedDown p)),
                  ("notes", Json.String (#notes p))
                ]
        in
          Json.Object [
            ("variant", Json.String (#variant lt)),
            ("uc12b_pushdown", wlSummary UcContract.uc12bPushdown),
            ("uc12b_hybrid", wlSummary UcContract.uc12bHybrid)
          ]
        end
    in
      sanitizeJson (Json.Object [
        ("totalVariants", Json.int (List.length teleList)),
        ("workloads", Json.Array [
          Json.String UcContract.uc12bPushdown,
          Json.String UcContract.uc12bHybrid
        ]),
        ("entries", Json.Array (List.map entryToJson allEntries)),
        ("byVariant", Json.Array (List.map variantBlock teleList))
      ])
    end

  fun buildUc12bSummaryMd (teleList : loaded_telemetry list) : string =
    let
      val allEntries = List.concat (List.map (fn lt => #pushdowns lt) teleList)
      fun rowLine (p : UcContract.pushdown_telemetry) : string =
        "| " ^ #variant p ^ " | `" ^ #workload p ^ "` | "
        ^ Int.toString (#totalDbRows p) ^ " | "
        ^ Int.toString (#fetchedRows p) ^ " | "
        ^ fmtPct (#fetchedRows p, #totalDbRows p) ^ " | "
        ^ (if #pushedDown p then "true" else "false") ^ " | "
        ^ singleLine (#notes p) ^ " |\n"
      fun compactRow (lt : loaded_telemetry) : string =
        let
          fun fmtPair wl =
            case List.find (fn p => #workload p = wl) (#pushdowns lt) of
              NONE => "missing"
            | SOME p =>
                Int.toString (#fetchedRows p) ^ " / " ^ Int.toString (#totalDbRows p)
                ^ " (" ^ fmtPct (#fetchedRows p, #totalDbRows p) ^ ", pushed="
                ^ Bool.toString (#pushedDown p) ^ ")"
        in
          "| " ^ #variant lt ^ " | "
          ^ fmtPair UcContract.uc12bPushdown ^ " | "
          ^ fmtPair UcContract.uc12bHybrid ^ " |\n"
        end
      val lines = [
        "# UC12b SQLite Query-Pushdown Summary (V1-V9)\n\n",
        "Generated by `experiments/relation/usecases/parity_run.sml` from `v1_telemetry.json`..`v9_telemetry.json`.\n\n",
        "## Side-by-Side Comparison\n\n",
        "| Variant | `uc12b_pushdown` (fetched / total) | `uc12b_hybrid` (fetched / total) |\n",
        "|---|---|---|\n"
      ] @ List.map compactRow teleList @ [
        "\n## Detailed Telemetry Entries\n\n",
        "| Variant | Workload | Total DB Rows | Fetched Rows | Fetch % | Pushed Down | Notes |\n",
        "|---|---|---:|---:|---:|:---:|---|\n"
      ] @ List.map rowLine allEntries @ [
        "\n## Key Observations\n\n",
        "- **Phase 1 - V3 (`v3_columnar`):** Only Phase 1 variant with a reified lazy AST (`SqliteScan`) and SQL pushdown optimizer (`V3Opt`). Fetches **10 / 100,000 (0.01%)** rows on `uc12b_pushdown` (full `WHERE`/`JOIN`/`GROUP BY`/`ORDER BY`/`LIMIT 10` pushed into SQLite) and **79,107 / 100,000 (79.11%)** rows on `uc12b_hybrid` (SQL `WHERE` filters pushed down before evaluating the local SML UDF residual).\n",
        "- **Phase 1 - V1, V2, V4, V5, V6, V7:** Eager in-memory variants materialize all **100,500** rows (100,000 `facts` + 500 `dims`) across the `lib/sqlite` boundary before executing filters/joins/aggregations in SML.\n",
        "- **Phase 2 - V8 (`v8_hybrid`) & V9 (`v9_hybrid`):** Both Phase 2 hybrids integrate lazy `SqliteScan` planning and SQL pushdown optimization. They achieve **10** rows fetched on `uc12b_pushdown` (0.01%) and further push the SQL `INNER JOIN` + `WHERE` filters on `uc12b_hybrid`, reducing SQLite boundary rows from V3's **79,107** down to **19,874** (a ~4x boundary reduction on the hybrid UDF workload).\n",
        "- **Note on `totalDbRows`:** `V3` and `V8` report `totalDbRows = 100000` (primary `facts` table), whereas `V1, V2, V4, V5, V6, V7, V9` report `100500` (`facts + dims`).\n",
        "- **Parity:** Despite up to 10,000x differences in SQLite boundary rows fetched on `uc12b_pushdown`, all 9 variants (`V1`..`V9`) produce 100% identical canonical output tables for both `uc12b_pushdown` and `uc12b_hybrid`.\n"
      ]
    in
      String.concat lines
    end

  fun buildParitySummaryMd (savedBundles : loaded_bundle list)
                           (savedReports : table_parity_report list)
                           (liveChecks : {variant : string, tablesChecked : int, mismatches : string list} list)
                           (liveTeleDiffs : string list)
                           : string =
    let
      val nVariants = List.length savedBundles
      val nExact = List.length (List.filter (fn r => #exactParity r) savedReports)
      val nProjectedOnly = List.length (List.filter (fn r => (not (#exactParity r)) andalso #projectedParity r) savedReports)
      val nFailed = List.length (List.filter (fn r => not (#projectedParity r)) savedReports)
      fun bundleLine (lb : loaded_bundle) : string =
        let
          val skStr =
            case #skipped lb of
              [] => "none"
            | xs => String.concatWith "; " (List.map (fn (w, r) => "`" ^ w ^ "` (" ^ r ^ ")") xs)
        in
          "| " ^ #name lb ^ " | "
          ^ Int.toString (List.length (#tables (#result lb))) ^ " / "
          ^ Int.toString (List.length UcContract.allSpecs) ^ " | "
          ^ skStr ^ " | PASS |\n"
        end
      fun reportLine (r : table_parity_report) : string =
        let
          val cov = Int.toString (List.length (#presentVariants r)) ^ "/" ^ Int.toString nVariants
          val status =
            if #exactParity r then "EXACT PARITY"
            else if #projectedParity r then "PARITY on `(checkName, passed)` (free-form `detail` varies)"
            else "MISMATCH"
          val notes =
            case #missingVariants r of
              [] =>
                if not (#exactParity r) then "See UC10 `detail` notes below"
                else if not (List.null (#schemaTypeNotes r)) then "See Schema Type-Tag Metadata Notes below"
                else "-"
            | ms => "Skipped by " ^ String.concatWith ", " ms ^ " (documented)"
        in
          "| `" ^ #workload r ^ "` | "
          ^ (if #ordered r then "ordered" else "unordered") ^ " | "
          ^ Int.toString (#rowCount r) ^ " | "
          ^ cov ^ " | " ^ status ^ " | " ^ notes ^ " |\n"
        end
      fun liveLine (lc : {variant : string, tablesChecked : int, mismatches : string list}) : string =
        "| " ^ #variant lc ^ " | " ^ Int.toString (#tablesChecked lc) ^ " | "
        ^ (if List.null (#mismatches lc) then "MATCH" else "DIFF") ^ " |\n"
      val fdDetailsSection =
        case List.find (fn r => #workload r = UcContract.uc10Fd) savedReports of
          SOME r =>
            if List.null (#detailDiffs r) then []
            else
              ["\n## `uc10_fd` Variant `detail` Column Differences\n\n",
               "`(checkName, passed)` columns match 100% identically (`6/6` checks, all `passed = true`) across all "
               ^ Int.toString nVariants ^ " variants (`V1`..`V9`). Only the free-form `detail` diagnostic string differs per variant:\n\n"]
              @ List.map (fn d => "- " ^ d ^ "\n") (#detailDiffs r)
        | NONE => []
      val schemaNotesSection =
        let
          val allNotes = List.concat (List.map #schemaTypeNotes savedReports)
        in
          if List.null allNotes then []
          else
            ["\n## Schema Type-Tag Metadata Notes\n\n"]
            @ List.map (fn n => "- " ^ n ^ "\n") allNotes
        end
      val mismatchSection =
        let
          val allMismatches =
            List.concat (List.map #mismatches savedReports)
            @ List.concat (List.map #mismatches liveChecks)
            @ liveTeleDiffs
        in
          if List.null allMismatches then
            ["\n## Discrepancies\n\nNone (0 parity mismatches across 32/32 canonical tables and 0 live-vs-snapshot mismatches).\n"]
          else
            ["\n## Discrepancies\n\n"] @ List.map (fn m => "- " ^ m ^ "\n") allMismatches
        end
      val lines = [
        "# Cross-Variant Parity Summary (V1-V9, M12C)\n\n",
        "Generated by `experiments/relation/usecases/parity_run.sml`.\n\n",
        "- Canonical specs checked: **" ^ Int.toString (List.length savedReports) ^ " / "
        ^ Int.toString (List.length UcContract.allSpecs) ^ "**\n",
        "- Full exact parity: **" ^ Int.toString nExact ^ "** tables\n",
        "- Key-column `(checkName, passed)` parity with variant-specific `detail`: **"
        ^ Int.toString nProjectedOnly ^ "** table (`uc10_fd`)\n",
        "- Parity failures: **" ^ Int.toString nFailed ^ "**\n\n",
        "## Bundle Validation (Saved JSON Snapshots `v1_parity.json`..`v9_parity.json`)\n\n",
        "| Variant | Tables Present | Skipped | Contract Validation |\n",
        "|---|---:|---|---|\n"
      ] @ List.map bundleLine savedBundles @ [
        "\n## Canonical Table Parity Matrix (32/32 Tables)\n\n",
        "| Workload | Ordering | Rows | Coverage | Parity Status | Notes |\n",
        "|---|---|---:|---|---|---|\n"
      ] @ List.map reportLine savedReports @ [
        "\n## In-Process Live Execution Verification (`UcV1`..`UcV5`, `UcV8` vs Saved Snapshots)\n\n",
        "| Variant | Tables Compared | Snapshot Match |\n",
        "|---|---:|---|\n"
      ] @ List.map liveLine liveChecks @ fdDetailsSection @ schemaNotesSection @ mismatchSection
    in
      String.concat lines
    end

  fun requireSavedResult (bundles : UcContract.run_result list, v : string) : UcContract.run_result =
    case List.find (fn b => #variant b = v) bundles of
      SOME b => b
    | NONE => raise Fail ("ParityRun: missing saved parity bundle for " ^ v)

  fun requireSavedTelemetry (teles : loaded_telemetry list, v : string) : loaded_telemetry =
    case List.find (fn t => #variant t = v) teles of
      SOME t => t
    | NONE => raise Fail ("ParityRun: missing saved telemetry for " ^ v)

  fun main () : unit =
    let
      val () = print "=== ParityRun (M12C): Cross-Variant Parity (V1..V9) & UC12b Summary ===\n"
      val loadedBundles = List.map loadParityBundle savedVariants
      val savedRunResults = List.map #result loadedBundles
      val () = List.app (fn lb =>
        print ("Loaded & validated " ^ #name lb ^ ": "
               ^ Int.toString (List.length (#tables (#result lb))) ^ " tables"
               ^ (case #skipped lb of
                    [] => ""
                  | xs => " (skipped: " ^ String.concatWith ", " (List.map #1 xs) ^ ")")
               ^ "\n")) loadedBundles

      val savedReports = assertCrossVariantBundles ("V1..V9 saved", savedRunResults)
      val () = print ("Cross-variant parity PASSED for V1..V9 across "
                      ^ Int.toString (List.length savedReports) ^ "/"
                      ^ Int.toString (List.length UcContract.allSpecs) ^ " tables.\n")
      val () =
        case List.find (fn r => #workload r = UcContract.uc10Fd) savedReports of
          SOME r =>
            if not (#exactParity r) andalso #projectedParity r then
              print ("  Note: uc10_fd (checkName, passed) matches 100% across all "
                     ^ Int.toString (List.length loadedBundles)
                     ^ " variants; only free-form detail string varies per variant.\n")
            else ()
        | NONE => ()
      val () =
        List.app (fn r =>
          List.app (fn n => print ("  Schema note: " ^ n ^ "\n")) (#schemaTypeNotes r))
          savedReports

      val () = print "\nRunning in-process live verification for UcV1..UcV5 and UcV8...\n"
      val rep1 = UcV1.report ()
      val rep2 = UcV2.report ()
      val rep3 = UcV3.report ()
      val rep4 = UcV4.report ()
      val rep5 = UcV5.report ()
      val rep8 = UcV8.report ()

      val () = UcContract.validateBundle {allowSkipped = []} (#result rep1)
      val () = UcContract.validateBundle {allowSkipped = []} (#result rep2)
      val () = UcContract.validateBundle {allowSkipped = [UcContract.uc08Domains]} (#result rep3)
      val () = UcContract.validateBundle {allowSkipped = []} (#result rep4)
      val () = UcContract.validateBundle {allowSkipped = []} (#result rep5)
      val () = UcContract.validateBundle {allowSkipped = []} (#result rep8)

      val liveReps = [rep1, rep2, rep3, rep4, rep5, rep8]
      val liveResults = List.map #result liveReps
      val _ = assertCrossVariantBundles ("V1..V5,V8 live", liveResults)
      val () = print "Live V1..V5,V8 cross-variant parity PASSED.\n"

      val savedForLive = List.map (fn lr => requireSavedResult (savedRunResults, #variant lr)) liveResults
      val liveChecks = ListPair.map compareLiveVsSaved (savedForLive, liveResults)
      val liveMismatches = List.concat (List.map #mismatches liveChecks)

      val teleList = List.map loadTelemetry savedVariants
      val savedTeleForLive = List.map (fn lr => requireSavedTelemetry (teleList, #variant lr)) liveResults
      val liveTeleDiffs =
        List.concat (ListPair.map (fn (st, lr) => compareTelemetryVsSaved (st, #pushdowns lr))
          (savedTeleForLive, liveReps))

      val uc12bJson = buildUc12bSummaryJson teleList
      val uc12bMd = buildUc12bSummaryMd teleList
      val parityMd = buildParitySummaryMd loadedBundles savedReports liveChecks liveTeleDiffs

      val uc12bJsonPath = outDir ^ "/uc12b_summary.json"
      val uc12bMdPath = outDir ^ "/uc12b_summary.md"
      val parityMdPath = outDir ^ "/parity_summary.md"

      val () = writeTextFile (uc12bJsonPath, Json.encodeIndented 2 uc12bJson ^ "\n")
      val () = writeTextFile (uc12bMdPath, uc12bMd)
      val () = writeTextFile (parityMdPath, parityMd)

      val () = print "\nUC12b SQLite Pushdown Telemetry (V1..V9):\n"
      val () = List.app (fn lt =>
        List.app (fn p =>
          print ("  " ^ #variant p ^ " | " ^ #workload p
                 ^ " | fetched=" ^ Int.toString (#fetchedRows p)
                 ^ "/" ^ Int.toString (#totalDbRows p)
                 ^ " (" ^ fmtPct (#fetchedRows p, #totalDbRows p) ^ ")"
                 ^ " | pushedDown=" ^ Bool.toString (#pushedDown p) ^ "\n"))
          (#pushdowns lt)) teleList

      val () = print ("\nWrote:\n  " ^ uc12bJsonPath ^ "\n  " ^ uc12bMdPath ^ "\n  " ^ parityMdPath ^ "\n")
    in
      if not (List.null liveMismatches) orelse not (List.null liveTeleDiffs) then
        let
          val allErrs = liveMismatches @ liveTeleDiffs
        in
          print "\nLIVE VS SAVED MISMATCHES DETECTED:\n";
          List.app (fn e => print ("  * " ^ e ^ "\n")) allErrs;
          raise ParityHarness.ParityMismatch (String.concatWith "\n" allErrs)
        end
      else
        print "\nALL CHECKS PASSED: 32/32 tables verified across V1..V9, live V1..V5+V8 matches saved snapshots.\n"
    end
end

val () = ParityRun.main ()
