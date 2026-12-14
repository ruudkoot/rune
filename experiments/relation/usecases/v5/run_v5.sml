(* Runner for V5 UC1-UC8, UC10, UC12a, UC12b canonical workload suite. *)
structure RunV5 =
struct
  fun writeTextFile (path : string, text : string) : unit =
    let
      val () = UcData.ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, text);
       TextIO.closeOut out)
      handle e => (TextIO.closeOut out handle _ => (); raise e)
    end

  fun telemetryToJson (t : UcContract.pushdown_telemetry) : Json.value =
    Json.Object [
      ("variant", Json.String (#variant t)),
      ("workload", Json.String (#workload t)),
      ("totalDbRows", Json.int (#totalDbRows t)),
      ("fetchedRows", Json.int (#fetchedRows t)),
      ("pushedDown", Json.Bool (#pushedDown t)),
      ("notes", Json.String (#notes t))
    ]

  fun sanitizeJson (v : Json.value) : Json.value =
    case v of
      Json.Number s => Json.Number (String.map (fn #"~" => #"-" | c => c) s)
    | Json.Array xs => Json.Array (List.map sanitizeJson xs)
    | Json.Object ms => Json.Object (List.map (fn (k, x) => (k, sanitizeJson x)) ms)
    | _ => v

  fun main () : unit =
    let
      val rep = UcV5.report ()
      val res = #result rep
      val () = UcContract.validateBundle {allowSkipped = []} res
      val tables = #tables res
      val () = print ("V5 bundle validated: " ^ Int.toString (List.length tables) ^ " tables\n")
      val () = List.app (fn (name, tbl : ParityHarness.table) =>
        print ("  " ^ name ^ ": " ^ Int.toString (List.length (#rows tbl)) ^ " rows\n")) tables
      val () = print "V5 pushdown telemetry:\n"
      val () = List.app (fn (t : UcContract.pushdown_telemetry) =>
        print ("  " ^ #workload t
               ^ ": totalDbRows=" ^ Int.toString (#totalDbRows t)
               ^ ", fetchedRows=" ^ Int.toString (#fetchedRows t)
               ^ ", pushedDown=" ^ Bool.toString (#pushedDown t)
               ^ " (" ^ #notes t ^ ")\n")) (#pushdowns rep)

      val parityJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("tableCount", Json.int (List.length tables)),
          ("tables", Json.Array (List.map (fn (_, tbl) => sanitizeJson (ParityHarness.toJson tbl)) tables))
        ]
      val telemetryJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("skipped", Json.Array (List.map (fn (w, r) =>
            Json.Object [("workload", Json.String w), ("reason", Json.String r)]) (#skipped rep))),
          ("pushdowns", Json.Array (List.map telemetryToJson (#pushdowns rep)))
        ]

      val parityPath = "experiments/relation/usecases/out/v5_parity.json"
      val telemetryPath = "experiments/relation/usecases/out/v5_telemetry.json"
    in
      writeTextFile (parityPath, Json.encodeIndented 2 parityJson ^ "\n");
      writeTextFile (telemetryPath, Json.encodeIndented 2 telemetryJson ^ "\n");
      print ("Wrote " ^ parityPath ^ " and " ^ telemetryPath ^ "\n")
    end
end

val () = RunV5.main ()
