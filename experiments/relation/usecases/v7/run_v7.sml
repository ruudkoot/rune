(* Runner for V7 UC1..UC8, UC10, UC12a, UC12b parity & pushdown telemetry. *)
structure RunV7 =
struct
  fun ensureParentDir (filePath : string) : unit =
    UcData.ensureParentDir filePath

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

  fun main () : unit =
    let
      val rep = UcV7.report ()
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

      val parityPath = "experiments/relation/usecases/out/v7_parity.json"
      val telemetryPath = "experiments/relation/usecases/out/v7_telemetry.json"
      val () = writeTextFile (parityPath, Json.encodeIndented 2 parityJson ^ "\n")
      val () = writeTextFile (telemetryPath, Json.encodeIndented 2 telemetryJson ^ "\n")
    in
      print ("V7 UcContract.validateBundle PASSED: " ^ Int.toString (List.length (#tables res)) ^ " tables\n");
      List.app (fn (name, tbl) =>
        print ("  " ^ name ^ ": " ^ Int.toString (List.length (#rows tbl)) ^ " rows\n")) (#tables res);
      print "V7 Pushdown Telemetry:\n";
      List.app (fn t =>
        print ("  " ^ #workload t ^ ": fetchedRows=" ^ Int.toString (#fetchedRows t)
               ^ " / totalDbRows=" ^ Int.toString (#totalDbRows t)
               ^ " pushedDown=" ^ Bool.toString (#pushedDown t) ^ "\n")) (#pushdowns rep);
      print ("Wrote " ^ parityPath ^ " and " ^ telemetryPath ^ "\n")
    end
end

val () = RunV7.main ()
