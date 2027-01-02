(* rprolog test inventory and conformance audit over lib/test/runner
   (docs/plans/language/prolog.md, M16-M27;
    docs/plans/language/prolog-repl.md, M1-M10).

   Runs:
     - pl/conformance-audit: validates tests/pl/conformance.tsv,
       tests/pl/deviations.tsv, and tests/pl/readings.md (zero Planned rows,
       valid schema, every referenced test path exists on disk).
     - pl/unit/*: in-tree SML unit & QuickCheck suites (syntax, wam,
       wam_session, modules_expand, compile, runtime, driver).
     - pl/repl/*: interactive REPL & Byrd 6-port debugger suites (headless
       Emulator/LineEditFn, scripted --basic transcript + swipl differential
       oracle, and real PTY raw-key + Ctrl-C signal tests).
     - pl/abi/support-abi: WamToMid & frozen SML support-layer ABI checks.
     - pl/iso/conformance: full ISO/IEC 13211-1..4 multi-engine and live
       differential suite (gated on swipl & gprolog; a host suite, nightly).
     - pl/ext/*: M17-M26 extension differential suites against SWI-Prolog
       (gated on swipl; host suites, nightly).

   Every VM invocation enforces --heap-limit 536870912 and an explicit timeout. *)
structure PlChecks =
struct
  structure S = Sh

  val heapLimit = "536870912"

  val capabilities =
    [{name = "swipl", probe = "command -v swipl",
      hint = "install SWI-Prolog 9.x (apt: swi-prolog-nox) for Prolog differential tests"},
     {name = "gprolog", probe = "command -v gprolog",
      hint = "install GNU Prolog (apt: gprolog) for ISO Prolog differential tests"}]

  val unitSuites = ["syntax", "wam", "wam_session", "modules_expand", "compile", "runtime", "driver"]
  val extSuites = ["ext_quintus_swi7", "ext_delimited_attvar", "ext_chr", "ext_clp", "ext_tabling"]
  val replSuites = ["emulator", "transcript", "transcript_differential", "pty"]

  (* Ordered source dependencies matching rprolog.plan up through ReplComplete,
     used to compile tests/pl/repl/repl_emulator.sml directly. *)
  val replEmulatorDeps : string list = [
    "src/rprolog/config.sml",
    "lib/compiler/util/scon.sml",
    "lib/compiler/util/stamp_table.sml",
    "lib/compiler/state_sig.sml",
    "lib/compiler/state.sml",
    "lib/compiler/util/stamp.sml",
    "lib/compiler/util/literal.sml",
    "lib/compiler/util/ident.sml",
    "lib/compiler/util/source.sml",
    "lib/compiler/util/error.sml",
    "lib/compiler/util/jsonemit.sml",
    "lib/compiler/util/color.sml",
    "lib/compiler/util/diagnostic.sml",
    "lib/compiler/util/pass.sml",
    "lib/compiler/util/usage.sml",
    "lib/compiler/util/pickle.sml",
    "lib/compiler/elab/types.sml",
    "lib/compiler/core/ty.sml",
    "lib/compiler/backend/opcodes.sml",
    "lib/compiler/backend/prims.sml",
    "lib/compiler/settings.sml",
    "lib/compiler/driver/unitstore.sml",
    "lib/compiler/driver/storepolicy.sml",
    "lib/compiler/core/lambda.sml",
    "lib/compiler/core/target.sml",
    "lib/compiler/core/irrules.sml",
    "lib/compiler/core/mid.sml",
    "lib/compiler/core/effects.sml",
    "lib/compiler/core/cse.sml",
    "lib/compiler/core/midlint.sml",
    "lib/compiler/core/midtext.sml",
    "lib/compiler/core/midcodec.sml",
    "lib/compiler/core/midcanon.sml",
    "lib/compiler/core/shake.sml",
    "lib/compiler/core/lift.sml",
    "lib/compiler/core/simplify.sml",
    "lib/compiler/core/mono.sml",
    "lib/compiler/core/workers.sml",
    "lib/compiler/core/refs.sml",
    "lib/compiler/backend/code.sml",
    "lib/compiler/backend/low.sml",
    "lib/compiler/backend/target.sml",
    "lib/compiler/backend/lowlint.sml",
    "lib/compiler/backend/rep.sml",
    "lib/compiler/backend/results.sml",
    "lib/compiler/backend/lower.sml",
    "lib/compiler/backend/lowshapes.sml",
    "lib/compiler/backend/gvn.sml",
    "lib/compiler/backend/hoist.sml",
    "lib/compiler/backend/vmfuncs.sml",
    "lib/compiler/backend/fault.sml",
    "lib/compiler/backend/stack.sml",
    "lib/compiler/backend/regcodes.sml",
    "lib/compiler/backend/regs.sml",
    "lib/compiler/backend/regverify.sml",
    "lib/compiler/backend/emit.sml",
    "lib/compiler/backend/link.sml",
    "lib/compiler/backend/unitfile.sml",
    "lib/compiler/driver/midpipeline.sml",
    "lib/compiler/backend/rlb1.sml",
    "lib/compiler/driver/midnative.sml",
    "lib/compiler/driver/midsupport.sml",
    "lib/compiler/driver/midbuilder.sml",
    "lib/compiler/driver/sectionedstore.sml",
    "lib/compiler/driver/cli.sml",
    "lib/language/prolog/lower/support_abi_sig.sml",
    "lib/language/prolog/lower/support_abi.sml",
    "lib/language/prolog/lower/wam_to_mid_sig.sml",
    "lib/language/prolog/lower/wam_to_mid.sml",
    "src/repl/common/repl_util_sig.sml",
    "src/repl/common/repl_util.sml",
    "src/repl/common/repl_front_sig.sml",
    "src/repl/common/repl_front.sml",
    "src/rprolog/options.sml",
    "src/rprolog/iface.sml",
    "src/rprolog/store.sml",
    "src/rprolog/units.sml",
    "src/rprolog/repl/repl_session.sml",
    "src/rprolog/repl/repl_scan.sml",
    "src/rprolog/repl/repl_highlight.sml",
    "src/rprolog/repl/repl_complete.sml"
  ]

  val confHeader =
    ["id", "section", "statement", "class", "test", "how", "source", "status", "reading", "deviation", "test_files"]
  val devHeader = ["id", "ground", "pin", "note"]
  val validClasses = ["syntax", "lex", "dynamic", "static", "builtin", "arith", "module", "dcg", "unicode", "ext"]
  val validTests = ["accept", "reject", "run", "none"]
  val validSources = ["hand", "generated", "corpus"]
  val validStatuses = ["Supported", "Deferred"]
  val validGrounds = ["wrong", "contradictory", "ambiguous", "conceded by the Standard"]

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun fail (msg : string) : unit =
    S.say ("FAIL " ^ msg ^ "\n")

  fun hasLine (file : string, prefix : string) : bool =
    List.exists (fn l => String.isPrefix prefix l) (S.lines (S.read file))

  fun cleanEnv (e : string list) : string list =
    S.setEnv ("RPROLOG_STORE", "") (S.unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"] e)

  fun cleanEmulatorEnv (e : string list) : string list =
    S.setEnv ("TERM", "xterm-256color")
      (S.unsetEnv ["RUNE_BASIC_REPL", "INSIDE_EMACS", "NO_COLOR"] (cleanEnv e))

  (* a suite compiled and run, with `args` after the program (`--filter F`
     to run a part of it) *)
  fun runRbcSuiteArgs (envFn : string list -> string list, label : string,
                       compileCmd : string list, runTimeout : int, args : string list) : unit =
    let
      val outDir = S.run ^ "/pl/" ^ String.translate (fn #"/" => "_" | c => String.str c) label
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val rbc = outDir ^ "/test.rbc"
      val cerr = outDir ^ "/compile.log"
      val out = outDir ^ "/run.out"
      val cCode = S.execEnv cleanEnv
        {cmd = compileCmd @ ["-o", rbc], dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 300}
    in
      if cCode <> 0 then
        fail (label ^ ": compile failed (status " ^ Int.toString cCode ^ "): " ^ S.firstNonEmpty cerr)
      else
        let
          val rCode = S.execEnv envFn
            {cmd = ["bin/runevm", "--heap-limit", heapLimit, rbc] @ args,
             dir = NONE, stdin = "", stdout = out, stderr = out, timeout = runTimeout}
          val ls = S.lines (S.read out)
          val failLs = List.filter (fn l => String.isPrefix "FAIL" l) ls
        in
          if rCode = 0 andalso hasLine (out, "PASS") andalso null failLs then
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

  fun runRbcSuiteWithEnv (envFn, label, compileCmd, runTimeout) = runRbcSuiteArgs (envFn, label, compileCmd, runTimeout, [])

  fun runRbcSuite (label : string, compileCmd : string list, runTimeout : int) : unit =
    runRbcSuiteWithEnv (cleanEnv, label, compileCmd, runTimeout)

  fun runUnit (name : string) : unit =
    if not (member (name, unitSuites)) then
      fail ("pl/unit/" ^ name ^ ": unknown unit suite")
    else
      let
        val libs =
          if name = "driver" then ["--library", "test/unit"]
          else
            ["--library", "unicode", "--library", "rational", "--library", "bdd",
             "--library", "simplex", "--library", "fd", "--library", "language/prolog",
             "--library", "test/unit", "--library", "test/property"]
        val src = "tests/pl/unit/" ^ name ^ ".sml"
      in
        runRbcSuite ("pl/unit/" ^ name, ["bin/rune"] @ libs @ [src], 300)
      end

  fun runAbi () : unit =
    runRbcSuite ("pl/abi/support-abi", ["bin/rune", "--build", "tests/pl/abi/support_abi.build"], 600)

  fun runIso () : unit =
    runRbcSuite ("pl/iso/conformance", ["bin/rune", "--library", "test/unit", "tests/pl/iso/run_iso.sml"], 600)

  fun runExt (name : string) : unit =
    if not (member (name, extSuites)) then
      fail ("pl/ext/" ^ name ^ ": unknown extension suite")
    else
      let
        val src = "tests/pl/ext/" ^ name ^ ".sml"
      in
        runRbcSuite ("pl/ext/" ^ name, ["bin/rune", "--library", "test/unit", src], 600)
      end

  fun runRepl (name : string) : unit =
    if not (member (name, replSuites)) then
      fail ("pl/repl/" ^ name ^ ": unknown REPL suite")
    else
      case name of
        "emulator" =>
          let
            val cmd =
              ["bin/rune",
               "--library", "collections", "--library", "unicode", "--library", "io",
               "--library", "source", "--library", "terminal", "--library", "pretty",
               "--library", "rational", "--library", "bdd", "--library", "simplex",
               "--library", "fd", "--library", "language/prolog", "--library", "test/unit"]
              @ replEmulatorDeps
              @ ["tests/pl/repl/repl_emulator.sml"]
          in
            runRbcSuiteWithEnv (cleanEmulatorEnv, "pl/repl/emulator", cmd, 240)
          end
      (* the transcript but its comparison with swipl, and that alone, the
         host suite's (transcript_differential) *)
      | "transcript" =>
          runRbcSuiteArgs (cleanEnv, "pl/repl/transcript",
                           ["bin/rune", "--library", "test/unit", "tests/pl/repl/repl_transcript.sml"],
                           360, ["--filter", "!differential"])
      | "transcript_differential" =>
          runRbcSuiteArgs (cleanEnv, "pl/repl/transcript_differential",
                           ["bin/rune", "--library", "test/unit", "tests/pl/repl/repl_transcript.sml"],
                           360, ["--filter", "differential"])
      | "pty" =>
          runRbcSuite ("pl/repl/pty",
                       ["bin/rune", "--library", "test/unit", "--library", "unicode",
                        "--library", "terminal", "tests/pl/repl/repl_pty.sml"],
                       150)
      | _ => fail ("pl/repl/" ^ name ^ ": unknown REPL suite")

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

  fun conformanceAudit () : unit =
    let
      val errors : string list ref = ref []
      fun need (ok : bool, msg : string) : unit =
        if ok then () else errors := msg :: !errors

      val confPath = S.fromRoot "tests/pl/conformance.tsv"
      val devPath = S.fromRoot "tests/pl/deviations.tsv"
      val readPath = S.fromRoot "tests/pl/readings.md"

      val () = need (S.exists confPath, "missing tests/pl/conformance.tsv")
      val () = need (S.exists devPath, "missing tests/pl/deviations.tsv")
      val () = need (S.exists readPath, "missing tests/pl/readings.md")

      val readings = parseReadings readPath
      val () = need (not (null readings), "tests/pl/readings.md defines no ### Rn. headings")

      val devLines = splitLinesRaw (S.read devPath)
      val devRows : (string * string * string * string) list ref = ref []
      val () =
        case devLines of
          [] => need (false, "tests/pl/deviations.tsv is empty")
        | hdr :: body =>
            let
              val hcols = String.fields (fn c => c = #"\t") hdr
              val () = need (hcols = devHeader, "tests/pl/deviations.tsv header mismatch")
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
      val usedReadings : string list ref = ref []
      val supportedCount = ref 0
      val deferredCount = ref 0
      val plannedCount = ref 0
      val rowDevIds : string list ref = ref []

      val () =
        case confLines of
          [] => need (false, "tests/pl/conformance.tsv is empty")
        | hdr :: body =>
            let
              val hcols = String.fields (fn c => c = #"\t") hdr
              val () = need (hcols = confHeader, "tests/pl/conformance.tsv header mismatch")
              val () = need (List.length body >= 380,
                             "tests/pl/conformance.tsv has only " ^ Int.toString (List.length body) ^ " rows")
              fun checkRow (idx, line) =
                let
                  val loc = "conformance.tsv line " ^ Int.toString idx
                  val cols = String.fields (fn c => c = #"\t") line
                in
                  case cols of
                    [id, sec, stmt, cls, testk, how, src, status, reading, dev, testFiles] =>
                      let
                        val () = need (goodId id, loc ^ ": bad id '" ^ id ^ "'")
                        val () = need (not (member (id, !seenIds)), loc ^ ": duplicate id " ^ id)
                        val () = seenIds := id :: !seenIds
                        val () = need (sec <> "", loc ^ " (" ^ id ^ "): empty section")
                        val () = need (stmt <> "", loc ^ " (" ^ id ^ "): empty statement")
                        val () = need (member (cls, validClasses), loc ^ " (" ^ id ^ "): invalid class " ^ cls)
                        val () = need (member (testk, validTests), loc ^ " (" ^ id ^ "): invalid test kind " ^ testk)
                        val () = need (how <> "", loc ^ " (" ^ id ^ "): empty how")
                        val () = need (member (src, validSources), loc ^ " (" ^ id ^ "): invalid source " ^ src)
                        val () =
                          if status = "Planned" then
                            (plannedCount := !plannedCount + 1;
                             need (false, loc ^ " (" ^ id ^ "): status is still Planned"))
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
            in
              walk (2, body)
            end

      val () =
        List.app (fn (did, _, _, _) =>
          (need (member (did, !seenIds), "deviations.tsv id " ^ did ^ " not in conformance.tsv");
           need (member (did, !rowDevIds), "deviations.tsv id " ^ did ^ " lacks deviation column in conformance.tsv")))
          (!devRows)

      val () =
        List.app (fn r =>
          need (member (r, !usedReadings), "tests/pl/readings.md heading " ^ r ^ " is not referenced by conformance.tsv"))
          readings
    in
      case List.rev (!errors) of
        [] =>
          S.say ("PASS pl/conformance-audit: "
                 ^ Int.toString (List.length (!seenIds)) ^ " rows (Supported="
                 ^ Int.toString (!supportedCount) ^ ", Deferred=" ^ Int.toString (!deferredCount)
                 ^ ", Planned=" ^ Int.toString (!plannedCount) ^ "), "
                 ^ Int.toString (List.length readings) ^ " readings, "
                 ^ Int.toString (List.length (!devRows)) ^ " deviations\n")
      | errs =>
          List.app (fn m => fail ("pl/conformance-audit: " ^ m)) errs
    end

  fun command (args : string list) : (unit -> unit) option =
    case args of
      ["pl-unit", name] => SOME (fn () => runUnit name)
    | ["pl-repl", name] => SOME (fn () => runRepl name)
    | ["pl-abi"] => SOME runAbi
    | ["pl-conformance-audit"] => SOME conformanceAudit
    | ["pl-iso"] => SOME runIso
    | ["pl-ext", name] => SOME (fn () => runExt name)
    | _ => NONE

  fun tagged (tags : string list) (t : 'a Test.tree) : 'a Test.tree =
    List.foldl (fn (tag, acc) => Test.tag tag acc) t tags

  fun job (path : string, args : string list, memory : int, timeout : int) : Run.command Test.tree =
    Test.needs ["bin/rprolog", "bin/rune", "bin/runevm", "build/librunevm.a", "build/native-link.txt"] (Test.it path
      {program = "/bin/sh",
       args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map S.quote args)],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds (LargeInt.fromInt timeout), cap = 0, cpus = 1,
       memory = memory, pools = [], exclusive = false, after = [], judge = S.failLines})

  (* The suites that compare with another Prolog are host suites: they need
     a system outside Rune, so they run nightly and at a campaign's close,
     tagged host:NAME for each, and never in make check (D6 of
     docs/plans/testing/testing-time.md). *)
  fun hostSuite (hosts : string list) (t : Run.command Test.tree) : Run.command Test.tree =
    Test.requires hosts (tagged ("nightly" :: List.map (fn h => "host:" ^ h) hosts) t)

  fun tree () : Run.command Test.tree =
    tagged ["test-rprolog", "component:rprolog"]
      (Test.describe "pl"
         (List.map (Test.tag "check")
           [Test.tag "quick" (job ("conformance-audit", ["pl-conformance-audit"], 128, 60)),
            Test.describe "unit"
              (List.map (fn n => job (n, ["pl-unit", n], 600, 360)) unitSuites),
            Components.tag ["terminal"]
              (Test.describe "repl"
                 [job ("emulator", ["pl-repl", "emulator"], 600, 300),
                  job ("transcript", ["pl-repl", "transcript"], 600, 420),
                  Test.requires ["pty"] (job ("pty", ["pl-repl", "pty"], 600, 180))]),
            Test.describe "abi"
              [job ("support-abi", ["pl-abi"], 768, 660)]]
          @ [hostSuite ["swipl", "gprolog"]
               (Test.describe "iso"
                  [job ("conformance", ["pl-iso"], 768, 660)]),
             hostSuite ["swipl"]
               (Test.describe "ext"
                  (List.map (fn n => job (n, ["pl-ext", n], 768, 660)) extSuites)),
             Components.tag ["terminal"]
               (hostSuite ["swipl"]
                  (Test.describe "repl" [job ("transcript_differential", ["pl-repl", "transcript_differential"], 600, 420)]))]))
end
