(* Runner for V2 canonical workload suite: validates all 32 tables,
   prints pushdown telemetry & row counts, and writes v2_parity.json
   and v2_telemetry.json. *)
structure RunV2 =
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

  fun fixJsonNumber (v : Json.value) : Json.value =
    case v of
      Json.Number s =>
        Json.Number (String.translate (fn #"~" => "-" | c => String.str c) s)
    | Json.Array xs => Json.Array (List.map fixJsonNumber xs)
    | Json.Object ms => Json.Object (List.map (fn (k, x) => (k, fixJsonNumber x)) ms)
    | _ => v

  fun telemetryToJson (p : UcContract.pushdown_telemetry) : Json.value =
    Json.Object [
      ("variant", Json.String (#variant p)),
      ("workload", Json.String (#workload p)),
      ("totalDbRows", Json.int (#totalDbRows p)),
      ("fetchedRows", Json.int (#fetchedRows p)),
      ("pushedDown", Json.Bool (#pushedDown p)),
      ("notes", Json.String (#notes p))
    ]

  fun main () : unit =
    let
      val rep = UcV2.report ()
      val res = #result rep
      val () = UcContract.validateBundle {allowSkipped = []} res
      val tables = #tables res
      val pushdowns = #pushdowns rep

      val () = print ("V2 validated " ^ Int.toString (List.length tables) ^ " canonical tables (0 skipped).\n")
      val () = List.app (fn (wl, tbl) =>
        print ("  table " ^ wl ^ ": " ^ Int.toString (List.length (#rows tbl)) ^ " rows\n")) tables
      val () = List.app (fn p =>
        print ("  telemetry " ^ #workload p
               ^ ": fetchedRows=" ^ Int.toString (#fetchedRows p)
               ^ " / totalDbRows=" ^ Int.toString (#totalDbRows p)
               ^ " pushedDown=" ^ Bool.toString (#pushedDown p) ^ "\n")) pushdowns

      val parityJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("tableCount", Json.int (List.length tables)),
          ("tables", Json.Array (List.map (fn (_, tbl) => fixJsonNumber (ParityHarness.toJson tbl)) tables))
        ]
      val telemetryJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("skipped", Json.Array (List.map (fn (w, rsn) =>
            Json.Object [("workload", Json.String w), ("reason", Json.String rsn)]) (#skipped rep))),
          ("rowCounts", Json.Array (List.map (fn (wl, tbl) =>
            Json.Object [("workload", Json.String wl), ("rows", Json.int (List.length (#rows tbl)))]) tables)),
          ("pushdowns", Json.Array (List.map telemetryToJson pushdowns))
        ]
      val parityPath = "experiments/relation/usecases/out/v2_parity.json"
      val telemetryPath = "experiments/relation/usecases/out/v2_telemetry.json"
    in
      writeTextFile (parityPath, Json.encode parityJson ^ "\n");
      writeTextFile (telemetryPath, Json.encodeIndented 2 telemetryJson ^ "\n");
      print ("Wrote " ^ parityPath ^ " and " ^ telemetryPath ^ "\n")
    end
end

val () = RunV2.main ()
