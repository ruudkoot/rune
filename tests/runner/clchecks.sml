(* rlisp test inventory, conformance audit, and differential oracle probes
   over lib/test/runner (docs/plans/language/lisp.md, M1-M33).

   Runs:
     - cl/conformance-audit: validates tests/cl/conformance.tsv,
       tests/cl/deviations.tsv, and tests/cl/readings.md (26 ANSI CL chapters,
       978 COMMON-LISP symbols, AMOP, and 5 opt-in extensions).
       Defaults to --strict (zero Planned rows); supports --allow-planned.
     - cl/oracles/smoke/*: verifies differential oracle binaries
       (sbcl 2.2.9, clisp 2.49.93 -ansi; optional ecl via Test.requires).

   Every VM invocation enforces --heap-limit 536870912 and an explicit timeout. *)
structure ClChecks =
struct
  structure S = Sh

  val heapLimit = "536870912"

  val capabilities =
    [{name = "sbcl", probe = "command -v sbcl",
      hint = "install SBCL 2.2.x (apt: sbcl) for ANSI Common Lisp & MOP differential tests"},
     {name = "clisp", probe = "command -v clisp",
      hint = "install GNU CLISP 2.49.x (apt: clisp) for strict -ansi Common Lisp differential tests"},
     {name = "ecl", probe = "command -v ecl",
      hint = "install ECL (apt: ecl) for optional third ANSI Common Lisp differential oracle"},
     {name = "pty", probe = "bin/rune-terminal probe",
      hint = "build a VM with POSIX PTY support or Windows ConPTY"}]

  val confHeader =
    ["id", "chapter", "symbol_or_clause", "class", "test", "how", "source", "status", "reading", "deviation", "test_files"]
  val devHeader = ["id", "ground", "pin", "note"]
  val validClasses =
    ["lex", "eval", "types", "control", "loop", "clos", "struct", "condition",
     "symbol", "package", "arith", "char", "cons", "array", "string", "seq",
     "hash", "path", "file", "stream", "print", "reader", "sys", "env", "mop", "ext"]
  val validTests = ["accept", "reject", "run", "none"]
  val validSources = ["hand", "generated", "corpus"]
  val validStatuses = ["Supported", "Deferred", "Planned"]
  val validGrounds = ["wrong", "contradictory", "ambiguous", "conceded by the Standard"]

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun fail (msg : string) : unit =
    S.say ("FAIL " ^ msg ^ "\n")

  fun hasLine (file : string, prefix : string) : bool =
    List.exists (fn l => String.isPrefix prefix l) (S.lines (S.read file))

  fun cleanEnv (e : string list) : string list =
    S.setEnv ("RLISP_STORE", "") (S.unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"] e)

  fun compileEnv (e : string list) : string list =
    S.unsetEnv ["GC_STRESS"] (cleanEnv e)

  fun runRbcSuiteWithEnv (envFn : string list -> string list, label : string,
                          compileCmd : string list, runTimeout : int) : unit =
    let
      val outDir = S.run ^ "/cl/" ^ String.translate (fn #"/" => "_" | c => String.str c) label
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val rbc = outDir ^ "/test.rbc"
      val cerr = outDir ^ "/compile.log"
      val out = outDir ^ "/run.out"
      val cCode = S.execEnv compileEnv
        {cmd = compileCmd @ ["-o", rbc], dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 300}
    in
      if cCode <> 0 then
        fail (label ^ ": compile failed (status " ^ Int.toString cCode ^ "): " ^ S.firstNonEmpty cerr)
      else
        let
          val rCode = S.execEnv envFn
            {cmd = ["bin/runevm", "--heap-limit", heapLimit, rbc],
             dir = NONE, stdin = "", stdout = out, stderr = out, timeout = runTimeout}
          val ls = S.lines (S.read out)
          val failLs = List.filter (fn l => String.isPrefix "FAIL" l) ls
        in
          if rCode = 0 andalso (hasLine (out, "PASS") orelse hasLine (out, "SUMMARY")) andalso null failLs then
            S.say ("PASS " ^ label ^ "\n")
          else
            let
              val detail =
                if not (null failLs) then
                  String.concatWith " | " (List.take (failLs, Int.min (5, List.length failLs)))
                else
                  S.firstNonEmpty out
            in
              fail (label ^ ": status " ^ Int.toString rCode ^ ": " ^ detail ^ " (see " ^ out ^ ")")
            end
        end
    end

  fun runRbcSuite (label : string, compileCmd : string list, runTimeout : int) : unit =
    runRbcSuiteWithEnv (cleanEnv, label, compileCmd, runTimeout)

  fun runOracleSmoke (which : string) : unit =
    case which of
      "required" =>
        runRbcSuite ("cl/oracles/smoke/required",
                     ["bin/rune", "--library", "test/unit",
                      "tests/cl/oracles/oracle_harness.sml",
                      "tests/cl/oracles/smoke_required.sml"],
                     120)
    | "ecl" =>
        runRbcSuite ("cl/oracles/smoke/ecl",
                     ["bin/rune", "--library", "test/unit",
                      "tests/cl/oracles/oracle_harness.sml",
                      "tests/cl/oracles/smoke_ecl.sml"],
                     120)
    | _ => fail ("cl/oracles/smoke/" ^ which ^ ": unknown smoke suite")

  (* ---- Conformance table, readings, and deviations audit ---- *)

  fun splitLinesRaw (text : string) : string list =
    let
      val raw = String.fields (fn c => c = #"\n") text
      fun stripCr s =
        if String.size s > 0 andalso String.sub (s, String.size s - 1) = #"\r" then
          String.substring (s, 0, String.size s - 1)
        else s
      val cleaned = List.map stripCr raw
    in
      case List.rev cleaned of
        "" :: rest => List.rev rest
      | _ => cleaned
    end

  fun goodId (id : string) : bool =
    String.size id > 0
    andalso Char.isLower (String.sub (id, 0))
    andalso CharVector.all (fn c => Char.isLower c orelse Char.isDigit c orelse c = #"." orelse c = #"_") id

  fun parseReadings (path : string) : string list =
    let
      fun oneLine line =
        case String.tokens Char.isSpace line of
          "###" :: tag :: _ =>
            if String.size tag >= 3 andalso String.sub (tag, 0) = #"R" andalso String.isSuffix "." tag then
              let val num = String.substring (tag, 1, String.size tag - 2) in
                if CharVector.all Char.isDigit num then SOME ("R" ^ num) else NONE
              end
            else NONE
        | _ => NONE
    in
      List.mapPartial oneLine (splitLinesRaw (S.read path))
    end

  datatype audit_mode = AllowPlanned | StrictAll

  datatype mode_parse = ModeOk of audit_mode | ModeErr of string

  fun parseMode (args : string list) : mode_parse =
    let
      fun go (mode, []) = ModeOk mode
        | go (_, "--allow-planned" :: rest) = go (AllowPlanned, rest)
        | go (_, "--strict" :: rest) = go (StrictAll, rest)
        | go (_, a :: _) = ModeErr ("unknown option: " ^ a)
    in
      go (StrictAll, args)
    end

  fun modeLabel (mode : audit_mode) : string =
    case mode of
      StrictAll => "strict"
    | AllowPlanned => "allow-planned"

  fun conformanceAudit (args : string list) : unit =
    case parseMode args of
      ModeErr msg => fail ("cl/conformance-audit: " ^ msg)
    | ModeOk mode =>
    let
      val errors : string list ref = ref []
      fun need (ok : bool, msg : string) : unit =
        if ok then () else errors := msg :: !errors

      val confPath = S.fromRoot "tests/cl/conformance.tsv"
      val devPath = S.fromRoot "tests/cl/deviations.tsv"
      val readPath = S.fromRoot "tests/cl/readings.md"

      val () = need (S.exists confPath, "missing tests/cl/conformance.tsv")
      val () = need (S.exists devPath, "missing tests/cl/deviations.tsv")
      val () = need (S.exists readPath, "missing tests/cl/readings.md")

      val readings = parseReadings readPath
      val () = need (not (null readings), "tests/cl/readings.md defines no ### Rn. headings")

      val devLines = splitLinesRaw (S.read devPath)
      val devRows : (string * string * string * string) list ref = ref []
      val () =
        case devLines of
          [] => need (false, "tests/cl/deviations.tsv is empty")
        | hdr :: body =>
            let
              val hcols = String.fields (fn c => c = #"\t") hdr
              val () = need (hcols = devHeader, "tests/cl/deviations.tsv header mismatch")
              fun checkDev (idx, line) =
                if line = "" then ()
                else
                  case String.fields (fn c => c = #"\t") line of
                    [id, ground, pin, note] =>
                      (need (goodId id, "deviations.tsv line " ^ Int.toString idx ^ ": bad id " ^ id);
                       need (member (ground, validGrounds),
                             "deviations.tsv line " ^ Int.toString idx ^ ": invalid ground " ^ ground);
                       need (pin <> "" andalso S.exists (S.fromRoot pin),
                             "deviations.tsv line " ^ Int.toString idx ^ ": missing pin " ^ pin);
                       need (note <> "", "deviations.tsv line " ^ Int.toString idx ^ ": empty note");
                       devRows := (id, ground, pin, note) :: !devRows)
                  | _ => need (false, "deviations.tsv line " ^ Int.toString idx ^ ": expected 4 columns")
              fun walk (_, []) = ()
                | walk (i, l :: ls) = (checkDev (i, l); walk (i + 1, ls))
            in
              walk (2, body)
            end

      val confLines = splitLinesRaw (S.read confPath)
      val seenIds : string list ref = ref []
      val seenChapters : string list ref = ref []
      val usedReadings : string list ref = ref []
      val symCount = ref 0
      val supportedCount = ref 0
      val deferredCount = ref 0
      val plannedCount = ref 0
      val rowDevIds : string list ref = ref []

      val () =
        case confLines of
          [] => need (false, "tests/cl/conformance.tsv is empty")
        | hdr :: body =>
            let
              val hcols = String.fields (fn c => c = #"\t") hdr
              val () = need (hcols = confHeader, "tests/cl/conformance.tsv header mismatch")
              fun checkRow (idx, line) =
                let
                  val loc = "conformance.tsv line " ^ Int.toString idx
                  val cols = String.fields (fn c => c = #"\t") line
                in
                  case cols of
                    [id, chap, symOrClause, cls, testk, how, src, status, reading, dev, testFiles] =>
                      let
                        val () = need (goodId id, loc ^ ": bad id '" ^ id ^ "'")
                        val () = need (not (member (id, !seenIds)), loc ^ ": duplicate id " ^ id)
                        val () = seenIds := id :: !seenIds
                        val () = if String.isPrefix "cl.sym." id then symCount := !symCount + 1 else ()
                        val () = need (chap <> "", loc ^ " (" ^ id ^ "): empty chapter")
                        val () = if member (chap, !seenChapters) then () else seenChapters := chap :: !seenChapters
                        val () = need (symOrClause <> "", loc ^ " (" ^ id ^ "): empty symbol_or_clause")
                        val () = need (member (cls, validClasses), loc ^ " (" ^ id ^ "): invalid class " ^ cls)
                        val () = need (member (testk, validTests), loc ^ " (" ^ id ^ "): invalid test kind " ^ testk)
                        val () = need (how <> "", loc ^ " (" ^ id ^ "): empty how")
                        val () = need (member (src, validSources), loc ^ " (" ^ id ^ "): invalid source " ^ src)
                        val () =
                          if status = "Planned" then
                            (plannedCount := !plannedCount + 1;
                             if mode = StrictAll then
                               need (false, loc ^ " (" ^ id ^ "): status is still Planned")
                             else ())
                          else if status = "Supported" then
                            supportedCount := !supportedCount + 1
                          else if status = "Deferred" then
                            deferredCount := !deferredCount + 1
                          else
                            need (false, loc ^ " (" ^ id ^ "): invalid status " ^ status)
                        val rToks = String.tokens Char.isSpace reading
                        val () =
                          List.app (fn r =>
                            (need (member (r, readings), loc ^ " (" ^ id ^ "): unknown reading " ^ r);
                             if member (r, !usedReadings) then () else usedReadings := r :: !usedReadings))
                            rToks
                        val () =
                          if dev <> "" then
                            (rowDevIds := id :: !rowDevIds;
                             need (List.exists (fn (did, _, _, _) => did = id) (!devRows),
                                   loc ^ " (" ^ id ^ "): deviation not listed in deviations.tsv"))
                          else ()
                        val fileToks = String.tokens Char.isSpace testFiles
                        val () =
                          if status = "Supported" andalso testk <> "none" then
                            need (not (null fileToks), loc ^ " (" ^ id ^ "): Supported row has empty test_files")
                          else ()
                        val () =
                          List.app (fn p =>
                            need (S.exists (S.fromRoot p), loc ^ " (" ^ id ^ "): missing test file " ^ p))
                            fileToks
                      in
                        ()
                      end
                  | _ =>
                      need (false, loc ^ ": expected " ^ Int.toString (List.length confHeader)
                            ^ " columns, got " ^ Int.toString (List.length cols))
                end
              fun walk (_, []) = ()
                | walk (i, l :: ls) = (checkRow (i, l); walk (i + 1, ls))
              fun checkChapters i =
                if i > 26 then ()
                else
                  let val c = "CLHS " ^ Int.toString i in
                    need (member (c, !seenChapters), "missing ANSI chapter coverage: " ^ c);
                    checkChapters (i + 1)
                  end
            in
              walk (2, body);
              need (!symCount = 978,
                    "expected 978 CL symbol rows (cl.sym.*), got " ^ Int.toString (!symCount));
              checkChapters 1;
              List.app (fn pfx =>
                need (List.exists (fn id => String.isPrefix pfx id) (!seenIds),
                      "missing rows with prefix " ^ pfx))
                ["mop.", "ext.mop.", "ext.gray.", "ext.pln.", "ext.seq.", "ext.os."]
            end

      val () =
        List.app (fn (did, _, _, _) =>
          (need (member (did, !seenIds), "deviations.tsv id " ^ did ^ " not in conformance.tsv");
           need (member (did, !rowDevIds), "deviations.tsv id " ^ did ^ " lacks deviation column in conformance.tsv")))
          (!devRows)

      val () =
        List.app (fn r =>
          need (member (r, !usedReadings), "tests/cl/readings.md heading " ^ r ^ " is not referenced by conformance.tsv"))
          readings
    in
      case List.rev (!errors) of
        [] =>
          S.say ("PASS cl/conformance-audit [" ^ modeLabel mode ^ "]: "
                 ^ Int.toString (List.length (!seenIds)) ^ " rows (cl.sym="
                 ^ Int.toString (!symCount) ^ ", Supported="
                 ^ Int.toString (!supportedCount) ^ ", Deferred=" ^ Int.toString (!deferredCount)
                 ^ ", Planned=" ^ Int.toString (!plannedCount) ^ "), "
                 ^ Int.toString (List.length readings) ^ " readings, "
                 ^ Int.toString (List.length (!devRows)) ^ " deviations\n")
      | errs =>
          List.app (fn m => fail ("cl/conformance-audit: " ^ m)) errs
    end

  fun command (args : string list) : (unit -> unit) option =
    case args of
      "cl-conformance-audit" :: rest => SOME (fn () => conformanceAudit rest)
    | ["cl-oracle-smoke", which] => SOME (fn () => runOracleSmoke which)
    | _ => NONE

  fun tagged (tags : string list) (t : 'a Test.tree) : 'a Test.tree =
    List.foldl (fn (tag, acc) => Test.tag tag acc) t tags

  fun job (path : string, args : string list, memory : int, timeout : int) : Run.command Test.tree =
    Test.it path
      {program = "/bin/sh",
       args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map S.quote args)],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds (LargeInt.fromInt timeout), cap = 0, cpus = 1,
       memory = memory, pools = [], exclusive = false, after = [], judge = S.failLines}

  fun hostSuite (hosts : string list) (t : Run.command Test.tree) : Run.command Test.tree =
    Test.requires hosts (tagged ("nightly" :: List.map (fn h => "host:" ^ h) hosts) t)

  fun tree () : Run.command Test.tree =
    tagged ["test-rlisp", "component:rlisp"]
      (Test.describe "cl"
         [Test.tag "check" (Test.tag "quick" (job ("conformance-audit", ["cl-conformance-audit", "--allow-planned"], 128, 60))),
          Test.describe "oracles"
            [Test.describe "smoke"
               [Test.needs ["bin/rune", "bin/runevm"]
                  (hostSuite ["sbcl", "clisp"]
                     (job ("required", ["cl-oracle-smoke", "required"], 512, 120))),
                Test.needs ["bin/rune", "bin/runevm"]
                  (hostSuite ["ecl"]
                     (job ("ecl", ["cl-oracle-smoke", "ecl"], 512, 120)))]]])
end
