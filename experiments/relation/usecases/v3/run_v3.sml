(* Runner for V3 (UC1..UC8, UC10, UC12a, UC12b): validates the bundle,
   prints pushdown telemetry, and writes v3_parity.json + v3_telemetry.json. *)
structure RunV3 =
struct
  val parityJsonPath : string = "experiments/relation/usecases/out/v3_parity.json"
  val telemetryJsonPath : string = "experiments/relation/usecases/out/v3_telemetry.json"

  (* ParityHarness.cellToJson uses Real.toString which formats negative numbers
     with '~'; normalize Number strings to RFC 8259 '-' for Json.encodeIndented. *)
  fun sanitizeJson (v : Json.value) : Json.value =
    case v of
      Json.Number s => Json.Number (String.map (fn #"~" => #"-" | c => c) s)
    | Json.Array xs => Json.Array (List.map sanitizeJson xs)
    | Json.Object kvs => Json.Object (List.map (fn (k, x) => (k, sanitizeJson x)) kvs)
    | other => other

  fun writeTextFile (path : string, content : string) : unit =
    let
      val () = UcData.ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, content);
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

  fun skippedToJson (w : string, r : string) : Json.value =
    Json.Object [
      ("workload", Json.String w),
      ("reason", Json.String r)
    ]

  fun main () : unit =
    let
      val rep = UcV3.report ()
      val res = #result rep
      val () = UcContract.validateBundle {allowSkipped = [UcContract.uc08Domains]} res
      val tables = #tables res
      val () = List.app (fn (t : UcContract.pushdown_telemetry) =>
        print ("[V3 telemetry] " ^ #workload t
               ^ ": fetchedRows=" ^ Int.toString (#fetchedRows t)
               ^ " vs totalDbRows=" ^ Int.toString (#totalDbRows t)
               ^ " (pushedDown=" ^ Bool.toString (#pushedDown t) ^ ")\n"))
        (#pushdowns rep)
      val () = List.app (fn (w, r) =>
        print ("[V3 skipped] " ^ w ^ ": " ^ r ^ "\n"))
        (#skipped rep)

      val push12b = List.find (fn t => #workload t = UcContract.uc12bPushdown) (#pushdowns rep)
      val () =
        case push12b of
          SOME t =>
            if #fetchedRows t <= 10 andalso #fetchedRows t > 0 andalso #pushedDown t then ()
            else raise Fail ("uc12b_pushdown fetchedRows expected in 1..10, got "
                             ^ Int.toString (#fetchedRows t))
        | NONE => raise Fail "missing uc12b_pushdown telemetry"

      val parityJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("tableCount", Json.int (List.length tables)),
          ("skipped", Json.Array (List.map skippedToJson (#skipped rep))),
          ("tables", Json.Array (List.map (fn (_, tbl) => sanitizeJson (ParityHarness.toJson tbl)) tables))
        ]
      val telemetryJson =
        Json.Object [
          ("variant", Json.String (#variant res)),
          ("pushdowns", Json.Array (List.map telemetryToJson (#pushdowns rep))),
          ("skipped", Json.Array (List.map skippedToJson (#skipped rep)))
        ]
    in
      writeTextFile (parityJsonPath, Json.encodeIndented 2 parityJson ^ "\n");
      writeTextFile (telemetryJsonPath, Json.encodeIndented 2 telemetryJson ^ "\n");
      print ("[V3 ok] validated " ^ Int.toString (List.length tables)
             ^ " tables, skipped " ^ Int.toString (List.length (#skipped rep))
             ^ ", wrote " ^ parityJsonPath ^ " and " ^ telemetryJsonPath ^ "\n")
    end
end

val () = RunV3.main ()
