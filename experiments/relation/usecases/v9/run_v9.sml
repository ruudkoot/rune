(* Runner for V9 UC1..UC8, UC10, UC12a, UC12b parity & pushdown telemetry. *)
structure RunV9 =
struct
  fun ensureParentDir (filePath : string) : unit =
    UcData.ensureParentDir filePath

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val txt = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      txt
    end

  fun writeTextFile (path : string, text : string) : unit =
    let
      val () = ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, text);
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

  fun telemetryToJson (t : UcContract.pushdown_telemetry) : Json.value =
    Json.Object [
      ("variant", Json.String (#variant t)),
      ("workload", Json.String (#workload t)),
      ("totalDbRows", Json.int (#totalDbRows t)),
      ("fetchedRows", Json.int (#fetchedRows t)),
      ("pushedDown", Json.Bool (#pushedDown t)),
      ("notes", Json.String (#notes t))
    ]

  fun loadParityBundle (path : string) : UcContract.run_result =
    let
      val txt = readTextFile path
      val root = Json.decode txt
      val variant =
        case Json.member ("variant", root) of
          SOME (Json.String s) => s
        | _ => raise Fail ("RunV9: missing variant in " ^ path)
      val tblVals =
        case Json.member ("tables", root) of
          SOME (Json.Array xs) => xs
        | _ => raise Fail ("RunV9: missing tables in " ^ path)
      val tables = List.map ParityHarness.fromJson tblVals
      val namedTables = List.map (fn t => (#workload t, t)) tables
      val res : UcContract.run_result = {variant = variant, tables = namedTables}
      val () = UcContract.validateBundle {allowSkipped = []} res
    in
      res
    end

  fun projectUc10CheckPassed (t : ParityHarness.table) : ParityHarness.table =
    let
      val cols =
        case #columns t of
          c0 :: c1 :: _ => [c0, c1]
        | _ => raise Fail ("RunV9: uc10_fd expected >= 2 cols in " ^ #variant t)
      val rows =
        List.map (fn row =>
          case row of
            x0 :: x1 :: _ => [x0, x1]
          | _ => raise Fail ("RunV9: uc10_fd row arity < 2 in " ^ #variant t)) (#rows t)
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

  fun findTable (name : string, res : UcContract.run_result) : ParityHarness.table option =
    case List.find (fn (k, _) => k = name) (#tables res) of
      SOME (_, tbl) => SOME tbl
    | NONE => NONE

  fun verifyParityAgainst (v9Res : UcContract.run_result) (refPath : string) : unit =
    let
      val refRes = loadParityBundle refPath
      val exactCheck = UcContract.assertPairParity ParityHarness.defaultTol
                         (dropTable UcContract.uc10Fd v9Res, dropTable UcContract.uc10Fd refRes)
      val v9Fd = valOf (findTable (UcContract.uc10Fd, v9Res))
      val refFd = valOf (findTable (UcContract.uc10Fd, refRes))
      val () = ParityHarness.assertParity ParityHarness.defaultTol
                 [projectUc10CheckPassed v9Fd, projectUc10CheckPassed refFd]
      val exactFd =
        case ParityHarness.compareTables ParityHarness.defaultTol (v9Fd, refFd) of
          {equal = true, ...} => true
        | _ => false
    in
      print ("Parity vs " ^ #variant refRes ^ " (" ^ refPath ^ "): "
             ^ Int.toString (#checked exactCheck) ^ "/31 exact + uc10_fd (checkName,passed) PASSED"
             ^ (if exactFd then " (uc10_fd also 100% exact)" else " (uc10_fd detail differs)") ^ "\n")
    end

  fun main () : unit =
    let
      val rep = UcV9.report ()
      val res = #result rep
      val () = UcContract.validateBundle {allowSkipped = []} res

      val parityJson = sanitizeJson (Json.Object [
        ("variant", Json.String (#variant res)),
        ("tableCount", Json.int (List.length (#tables res))),
        ("skipped", Json.Array (List.map (fn (w, reason) =>
          Json.Object [("workload", Json.String w), ("reason", Json.String reason)]) (#skipped rep))),
        ("tables", Json.Array (List.map (fn (_, tbl) => ParityHarness.toJson tbl) (#tables res)))
      ])
      val telemetryJson = sanitizeJson (Json.Object [
        ("variant", Json.String (#variant res)),
        ("pushdowns", Json.Array (List.map telemetryToJson (#pushdowns rep)))
      ])

      val parityPath = "experiments/relation/usecases/out/v9_parity.json"
      val telemetryPath = "experiments/relation/usecases/out/v9_telemetry.json"
      val () = writeTextFile (parityPath, Json.encodeIndented 2 parityJson ^ "\n")
      val () = writeTextFile (telemetryPath, Json.encodeIndented 2 telemetryJson ^ "\n")
    in
      print ("V9 UcContract.validateBundle PASSED: " ^ Int.toString (List.length (#tables res)) ^ " tables\n");
      List.app (fn (name, tbl) =>
        print ("  " ^ name ^ ": " ^ Int.toString (List.length (#rows tbl)) ^ " rows\n")) (#tables res);
      print "V9 Pushdown Telemetry:\n";
      List.app (fn t =>
        print ("  " ^ #workload t ^ ": fetchedRows=" ^ Int.toString (#fetchedRows t)
               ^ " / totalDbRows=" ^ Int.toString (#totalDbRows t)
               ^ " pushedDown=" ^ Bool.toString (#pushedDown t) ^ "\n")) (#pushdowns rep);
      print ("Wrote " ^ parityPath ^ " and " ^ telemetryPath ^ "\n");
      verifyParityAgainst res "experiments/relation/usecases/out/v7_parity.json";
      verifyParityAgainst res "experiments/relation/usecases/out/v2_parity.json"
    end
end

val () = RunV9.main ()
