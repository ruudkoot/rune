(* Runner for V4 UC1..UC8, UC10, UC12a, UC12b workloads: validates all 32
   canonical tables, prints row counts & pushdown telemetry, and writes
   v4_parity.json and v4_telemetry.json. *)
structure RunV4 =
struct
  fun writeTextFile (path : string, content : string) : unit =
    let
      val () = UcData.ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, content); TextIO.closeOut out)
      handle e => (TextIO.closeOut out handle _ => (); raise e)
    end

  fun sanitizeJson (v : Json.value) : Json.value =
    case v of
      Json.Number s => Json.Number (String.map (fn #"~" => #"-" | c => c) s)
    | Json.Array xs => Json.Array (List.map sanitizeJson xs)
    | Json.Object ms => Json.Object (List.map (fn (k, x) => (k, sanitizeJson x)) ms)
    | _ => v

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
      val rep = UcV4.report ()
      val res = #result rep
      val () = UcContract.validateBundle {allowSkipped = []} res
      val tables = #tables res
      val pushdowns = #pushdowns rep
      val skipped = #skipped rep

      val () = print ("V4 bundle validated: " ^ Int.toString (List.length tables) ^ " tables\n")
      val () =
        List.app (fn (name, tbl) =>
          print ("  " ^ name ^ ": " ^ Int.toString (List.length (#rows tbl)) ^ " rows\n"))
          tables
      val () = print "V4 pushdown telemetry:\n"
      val () =
        List.app (fn t =>
          print ("  " ^ #workload t ^ ": fetched=" ^ Int.toString (#fetchedRows t)
                 ^ "/" ^ Int.toString (#totalDbRows t)
                 ^ " pushedDown=" ^ Bool.toString (#pushedDown t)
                 ^ " (" ^ #notes t ^ ")\n"))
          pushdowns

      val parityJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("tableCount", Json.int (List.length tables)),
          ("skipped", Json.Array (List.map (fn (w, r) =>
            Json.Object [("workload", Json.String w), ("reason", Json.String r)]) skipped)),
          ("tables", Json.Array (List.map (fn (_, tbl) => ParityHarness.toJson tbl) tables))
        ]

      val telemetryJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("tableCount", Json.int (List.length tables)),
          ("rowCounts", Json.Object (List.map (fn (w, tbl) =>
            (w, Json.int (List.length (#rows tbl)))) tables)),
          ("skipped", Json.Array (List.map (fn (w, r) =>
            Json.Object [("workload", Json.String w), ("reason", Json.String r)]) skipped)),
          ("pushdowns", Json.Array (List.map telemetryToJson pushdowns))
        ]

      val parityPath = "experiments/relation/usecases/out/v4_parity.json"
      val telemetryPath = "experiments/relation/usecases/out/v4_telemetry.json"
    in
      writeTextFile (parityPath, Json.encode (sanitizeJson parityJson) ^ "\n");
      writeTextFile (telemetryPath, Json.encodeIndented 2 (sanitizeJson telemetryJson) ^ "\n");
      print ("Wrote " ^ parityPath ^ " and " ^ telemetryPath ^ "\n")
    end
end

val () = RunV4.main ()
