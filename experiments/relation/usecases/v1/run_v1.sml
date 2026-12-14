(* Standalone runner for V1 UC1..UC8, UC10, UC12a, UC12b workloads. *)
structure RunV1 =
struct
  fun writeTextFile (path : string, txt : string) : unit =
    let
      val () = UcData.ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, txt);
       TextIO.closeOut out)
      handle e => (TextIO.closeOut out handle _ => (); raise e)
    end

  fun sanitizeJsonNumber (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun sanitizeJson (v : Json.value) : Json.value =
    case v of
      Json.Null => Json.Null
    | Json.Bool b => Json.Bool b
    | Json.Number s => Json.Number (sanitizeJsonNumber s)
    | Json.String s => Json.String s
    | Json.Array xs => Json.Array (List.map sanitizeJson xs)
    | Json.Object kvs => Json.Object (List.map (fn (k, x) => (k, sanitizeJson x)) kvs)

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
      val rep = UcV1.report ()
      val res = #result rep
      val () = UcContract.validateBundle {allowSkipped = []} res
      val tables = #tables res
      val () = print ("V1 validateBundle PASSED (" ^ Int.toString (List.length tables) ^ " tables)\n")
      val () = List.app (fn (name, tbl) =>
        print ("  " ^ name ^ ": " ^ Int.toString (List.length (#rows tbl)) ^ " rows\n")) tables
      val () = print "V1 UC12b pushdown telemetry:\n"
      val () = List.app (fn p =>
        print ("  " ^ #workload p ^ ": fetched=" ^ Int.toString (#fetchedRows p)
               ^ " / totalDbRows=" ^ Int.toString (#totalDbRows p)
               ^ " pushedDown=" ^ Bool.toString (#pushedDown p) ^ "\n")) (#pushdowns rep)

      val parityJson = Json.Object [
        ("variant", Json.String (#variant res)),
        ("tableCount", Json.int (List.length tables)),
        ("skipped", Json.Array (List.map (fn (w, reason) =>
          Json.Object [("workload", Json.String w), ("reason", Json.String reason)]) (#skipped rep))),
        ("tables", Json.Array (List.map (fn (_, tbl) => sanitizeJson (ParityHarness.toJson tbl)) tables))
      ]
      val teleJson = Json.Object [
        ("variant", Json.String (#variant res)),
        ("pushdowns", Json.Array (List.map telemetryToJson (#pushdowns rep)))
      ]
      val parityPath = "experiments/relation/usecases/out/v1_parity.json"
      val telePath = "experiments/relation/usecases/out/v1_telemetry.json"
    in
      writeTextFile (parityPath, Json.encodeIndented 2 parityJson ^ "\n");
      writeTextFile (telePath, Json.encodeIndented 2 teleJson ^ "\n");
      print ("Wrote " ^ parityPath ^ " and " ^ telePath ^ "\n")
    end
end

val () = RunV1.main ()
