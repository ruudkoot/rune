(* Executable runner for V6 (UC1..UC8, UC10, UC12a, UC12b). *)
structure RunV6 =
struct
  fun writeTextFile (path : string, content : string) : unit =
    let
      val () = UcData.ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, content);
       TextIO.closeOut out)
      handle e => (TextIO.closeOut out handle _ => (); raise e)
    end

  fun fixJsonValue (v : Json.value) : Json.value =
    case v of
      Json.Number s => Json.Number (String.map (fn #"~" => #"-" | c => c) s)
    | Json.Array xs => Json.Array (List.map fixJsonValue xs)
    | Json.Object fs => Json.Object (List.map (fn (k, x) => (k, fixJsonValue x)) fs)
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
      val rep = UcV6.report ()
      val res = #result rep
      val () = UcContract.validateBundle {allowSkipped = []} res
      val tables = #tables res

      val parityJson =
        fixJsonValue (Json.Object [
          ("variant", Json.String (#variant res)),
          ("tableCount", Json.int (List.length tables)),
          ("skipped", Json.Array (List.map (fn (w, reason) =>
            Json.Object [("workload", Json.String w), ("reason", Json.String reason)]) (#skipped rep))),
          ("tables", Json.Array (List.map (fn (_, tbl) => ParityHarness.toJson tbl) tables))
        ])
      val telemetryJson =
        fixJsonValue (Json.Object [
          ("variant", Json.String (#variant res)),
          ("pushdowns", Json.Array (List.map telemetryToJson (#pushdowns rep)))
        ])

      val parityPath = "experiments/relation/usecases/out/v6_parity.json"
      val telemPath = "experiments/relation/usecases/out/v6_telemetry.json"
      val () = writeTextFile (parityPath, Json.encodeIndented 2 parityJson ^ "\n")
      val () = writeTextFile (telemPath, Json.encodeIndented 2 telemetryJson ^ "\n")
    in
      print ("V6 validateBundle PASSED (" ^ Int.toString (List.length tables) ^ "/32 tables)\n");
      List.app (fn (name, tbl) =>
        print ("  " ^ name ^ ": " ^ Int.toString (List.length (#rows tbl)) ^ " rows\n")) tables;
      print "Pushdown telemetry:\n";
      List.app (fn t =>
        print ("  " ^ #workload t ^ ": fetchedRows=" ^ Int.toString (#fetchedRows t)
               ^ "/" ^ Int.toString (#totalDbRows t)
               ^ " pushedDown=" ^ Bool.toString (#pushedDown t) ^ "\n")) (#pushdowns rep);
      print ("Wrote " ^ parityPath ^ " and " ^ telemPath ^ "\n")
    end
end

val () = RunV6.main ()
