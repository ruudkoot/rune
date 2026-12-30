(* The report: the status line, the failure blocks, the events and the
   summary. *)
structure Report :> REPORT =
struct
  datatype reader = Terminal | Log | Agent

  val agents = ["AI_AGENT", "CLAUDECODE", "CODEX_SANDBOX", "CURSOR_AGENT", "GEMINI_CLI"]

  fun reader () =
    if List.exists (fn v => isSome (OS.Process.getEnv v)) agents then Agent
    else if Posix.ProcEnv.isatty Posix.FileSys.stdout then Terminal
    else Log

  type ended = {path : string, suite : string, tags : string list, verdict : string, reason : string,
                wall : Time.time, user : Time.time, system : Time.time, peakResident : int, outputBytes : int,
                kept : string list, command : string, rerun : string}

  type report = {reader : reader, events : TextIO.outstream, eventsPath : string, total : int,
                 started : Time.time, done : int ref, failed : int ref, counts : int StringMap.map ref,
                 cpu : Time.time ref, slowest : (Time.time * string) list ref, lastDraw : Time.time ref,
                 lastBeat : Time.time ref, running : int ref, color : bool,
                 failures : (string * string * string * string list) list ref,
                 (* every test's suite, path, verdict, reason and seconds, for JUnit *)
                 all : (string * string * string * string * real) list ref}

  fun say s = (TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)
  fun cleanReal r = if Real.isFinite r andalso r >= 0.0 then r else 0.0
  fun fix (d, r) = Real.fmt (StringCvt.FIX (SOME d)) (cleanReal r)
  fun seconds t = fix (1, Time.toReal t)
  fun elapsed (now, startT) = if Time.>= (now, startT) then Time.- (now, startT) else Time.zeroTime

  fun json s = Json.encode (Json.String s)

  fun start {reader, events, total, about} =
    let
      val out = TextIO.openOut events
      val now = Runtime.clock ()
      val r = {reader = reader, events = out, eventsPath = events, total = total,
               started = now, done = ref 0, failed = ref 0, counts = ref StringMap.empty, cpu = ref Time.zeroTime,
               slowest = ref [], lastDraw = ref Time.zeroTime, lastBeat = ref now, running = ref 0,
               color = reader = Terminal andalso Style.enabled (Style.Auto, true), failures = ref [], all = ref []}
      val () =
        (case about of
           [] => ()
         | _ => (TextIO.output (out, "{\"run\":{" ^ String.concatWith "," (List.map (fn (k, v) => json k ^ ":" ^ json v) about)
                                     ^ "}}\n");
                 TextIO.flushOut out))
        handle e => (TextIO.closeOut out handle _ => (); raise e)
    in
      (case reader of
         Agent => say ("rune-test: " ^ Int.toString total ^ " tests; events in " ^ events
                       ^ "; a passing test prints nothing\n")
       | _ => ());
      r
    end

  fun status (r : report) =
    Int.toString (!(#done r)) ^ "/" ^ Int.toString (#total r) ^ " done, " ^ Int.toString (!(#failed r)) ^ " failed, "
    ^ Int.toString (!(#running r)) ^ " running, " ^ seconds (elapsed (Runtime.clock (), #started r)) ^ " s"

  fun clear (r : report) = if #reader r = Terminal then say "\r\027[K" else ()

  fun tick (r : report, running) =
    let val now = Runtime.clock ()
    in
      #running r := running;
      case #reader r of
        Terminal =>
          if Time.> (elapsed (now, !(#lastDraw r)), Time.fromMilliseconds 100)
          then (#lastDraw r := now; clear r; say (status r)) else ()
      | _ =>
          if Time.> (elapsed (now, !(#lastBeat r)), Time.fromSeconds 30)
          then (#lastBeat r := now; say ("... " ^ status r ^ "\n")) else ()
    end

  fun paint (r : report, verdict) =
    if #color r andalso verdict <> "PASS"
    then Style.sgr {fg = Style.Ansi 1, bg = Style.Default, bold = true, faint = false, italic = false,
                    underline = false, reverse = false, struck = false} ^ verdict ^ Style.sgr Style.plain
    else verdict

  (* the five slowest, slowest first *)
  fun top5 (x as (w, _), xs) =
    let fun go [] = [x] | go ((y as (v, _)) :: ys) = if Time.>= (w, v) then x :: y :: ys else y :: go ys
    in List.take (go xs, Int.min (5, 1 + length xs)) end

  fun test (r : report, e : ended) =
    let
      val {path, suite, tags, verdict, reason, wall, user, system, peakResident, outputBytes, kept, command, rerun} = e
      val prevCount = getOpt (StringMap.find (!(#counts r), verdict), 0)
    in
      #done r := !(#done r) + 1;
      #counts r := StringMap.insert (!(#counts r), verdict, prevCount + 1);
      #cpu r := Time.+ (!(#cpu r), Time.+ (user, system));
      #slowest r := top5 ((wall, path), !(#slowest r));
      #all r := (suite, path, verdict, reason, cleanReal (Time.toReal wall)) :: !(#all r);
      TextIO.output (#events r,
                     "{\"path\":" ^ json path ^ ",\"suite\":" ^ json suite
                     ^ ",\"tags\":[" ^ String.concatWith "," (List.map json tags) ^ "]"
                     ^ ",\"verdict\":" ^ json verdict ^ ",\"reason\":" ^ json reason
                     ^ ",\"wall\":" ^ fix (3, Time.toReal wall)
                     ^ ",\"user\":" ^ fix (3, Time.toReal user)
                     ^ ",\"system\":" ^ fix (3, Time.toReal system)
                     ^ ",\"peakResidentKB\":" ^ Int.toString peakResident
                     ^ ",\"outputBytes\":" ^ Int.toString outputBytes
                     ^ ",\"kept\":[" ^ String.concatWith "," (List.map json kept) ^ "]}\n");
      TextIO.flushOut (#events r);
      if verdict = "PASS" then ()
      (* a skip is a line with its reason: a requirement, a known gap, or a
         test it waits for that did not pass *)
      else if verdict = "SKIP" then (if reason = "" then () else (clear r; say ("SKIP " ^ path ^ ": " ^ reason ^ "\n")))
      else
        ((* a golden file written is told, and is no failure *)
         if List.exists (fn x => x = verdict) ["ACCEPTED", "FLAKY", "QUARANTINED"] then ()
         else (#failed r := !(#failed r) + 1; #failures r := (path, verdict, reason, kept) :: !(#failures r));
         clear r;
         say (paint (r, verdict) ^ " " ^ path ^ ": " ^ reason ^ "\n"
              ^ String.concat (List.map (fn d => "  kept:    " ^ d ^ "\n") kept)
              ^ (if command = "" then "" else "  command: " ^ command ^ "\n")
              ^ "  rerun:   " ^ rerun ^ "\n"))
    end

  (* the summary in Markdown, beside the events, and for GitHub's page of
     the job when it asks for one *)
  fun markdown (r : report, result, slowest) =
    let
      (* the reason's first lines, on one *)
      fun firstLine s =
        let
          val ls = String.fields (fn c => c = #"\n") s
          val l = String.concatWith "; " (List.take (ls, Int.min (3, length ls)))
        in if size l > 300 then String.substring (l, 0, 300) ^ "..." else l end
      fun cell s = String.translate (fn #"|" => "\\|" | #"\n" => " " | #"\r" => "" | c => str c) s
      val failures = rev (!(#failures r))
    in
      "# rune-test\n\n" ^ result ^ "\n\n"
      ^ (if null failures then ""
         else "| Test | Verdict | Why | Kept |\n|---|---|---|---|\n"
              ^ String.concat (List.map (fn (p, v, why, kept) =>
                                           "| " ^ cell p ^ " | " ^ cell v ^ " | " ^ cell (firstLine why) ^ " | "
                                           ^ cell (String.concatWith " " kept) ^ " |\n") failures)
              ^ "\n")
      ^ "Slowest: " ^ slowest ^ "\n"
    end

  fun append (file, text) =
    let
      val s = TextIO.openAppend file
      val () = TextIO.output (s, text) handle e => (TextIO.closeOut s handle _ => (); raise e)
      val () = TextIO.closeOut s
    in () end
    handle IO.Io _ => ()

  (* the run as JUnit's XML, which CI's tools read: a test case for each
     test, its class the test's suite *)
  fun xml s =
    String.translate
      (fn #"&" => "&amp;" | #"<" => "&lt;" | #">" => "&gt;" | #"\"" => "&quot;" | #"'" => "&apos;"
        | c =>
            let val o' = Char.ord c
            in if (o' < 32 andalso c <> #"\n" andalso c <> #"\t") orelse o' = 127 then "?" else str c end)
      s

  fun junit (r : report) =
    let
      val tests = rev (!(#all r))
      fun case' (suite, p, v, why, secs) =
        "    <testcase classname=\"" ^ xml suite ^ "\" name=\"" ^ xml p ^ "\" time=\""
        ^ fix (3, secs) ^ "\""
        ^ (case v of
             "PASS" => "/>\n"
           | "SKIP" => "><skipped message=\"" ^ xml why ^ "\"/></testcase>\n"
           | "ACCEPTED" => "/>\n"
           | "FLAKY" => "><system-out>" ^ xml why ^ "</system-out></testcase>\n"
           | "QUARANTINED" => "><skipped message=\"" ^ xml ("quarantined: " ^ why) ^ "\"/></testcase>\n"
           | _ => "><failure type=\"" ^ xml v ^ "\" message=\""
                  ^ xml (case String.fields (fn c => c = #"\n") why of l :: _ => l | [] => why)
                  ^ "\">" ^ xml why ^ "</failure></testcase>\n")
      val failures = length (List.filter (fn (_, _, v, _, _) => not (List.exists (fn x => x = v) ["PASS", "SKIP", "ACCEPTED", "FLAKY", "QUARANTINED"])) tests)
      val skipped = length (List.filter (fn (_, _, v, _, _) => v = "SKIP" orelse v = "QUARANTINED") tests)
    in
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<testsuites name=\"rune-test\" tests=\"" ^ Int.toString (length tests)
      ^ "\" failures=\"" ^ Int.toString failures ^ "\" skipped=\"" ^ Int.toString skipped ^ "\">\n"
      ^ "  <testsuite name=\"rune-test\" tests=\"" ^ Int.toString (length tests) ^ "\" failures=\"" ^ Int.toString failures
      ^ "\" skipped=\"" ^ Int.toString skipped ^ "\">\n"
      ^ String.concat (List.map case' tests) ^ "  </testsuite>\n</testsuites>\n"
    end

  fun finish (r : report, {cpus, freed, keptBytes}) =
    let
      val wall = elapsed (Runtime.clock (), #started r)
      val busy =
        if Time.toReal wall > 0.0 andalso cpus > 0
        then 100.0 * Time.toReal (!(#cpu r)) / (Time.toReal wall * real cpus)
        else 0.0
      val counts = String.concatWith ", " (List.map (fn (v, n) => Int.toString n ^ " " ^ v) (StringMap.toList (!(#counts r))))
      (* a run that was interrupted did not pass, whatever it ran *)
      val incomplete = !(#done r) < #total r
      val ok = !(#failed r) = 0 andalso not incomplete
      val slowest = String.concatWith ", " (List.map (fn (w, p) => p ^ " " ^ seconds w ^ " s") (!(#slowest r)))
      val result = "RESULT: " ^ (if ok then "PASS" else if !(#failed r) = 0 then "INCOMPLETE" else "FAIL") ^ " " ^ Int.toString (!(#done r)) ^ " of "
                   ^ Int.toString (#total r) ^ " tests (" ^ counts ^ "), " ^ seconds wall ^ " s wall, "
                   ^ seconds (!(#cpu r)) ^ " s CPU (" ^ fix (0, busy) ^ "% of "
                   ^ Int.toString cpus ^ ")"
      val summaryPath = OS.Path.concat (OS.Path.dir (#eventsPath r), "summary.md")
    in
      TextIO.closeOut (#events r);
      clear r;
      say ("slowest: " ^ slowest ^ "\n");
      say ("output: kept " ^ Int.toString keptBytes ^ " bytes, freed " ^ Int.toString freed ^ "; events in "
           ^ #eventsPath r ^ ", summary in " ^ summaryPath ^ "\n");
      say (result ^ "\n");
      append (summaryPath, markdown (r, result, slowest));
      (FileIo.writeTextAtomic (OS.Path.concat (OS.Path.dir (#eventsPath r), "junit.xml"), junit r)
       handle IO.Io _ => ());
      (case OS.Process.getEnv "GITHUB_STEP_SUMMARY" of
         SOME f => if f = "" then () else append (f, markdown (r, result, slowest))
       | NONE => ());
      ok
    end
end
