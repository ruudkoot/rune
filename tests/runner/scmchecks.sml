(* rscheme test inventory, conformance audit, and differential oracle probes
   over lib/test/runner (docs/plans/language/scheme.md, M3-M28).

   Runs:
     - scm/conformance-audit: validates tests/scm/conformance.tsv,
       tests/scm/deviations.tsv, and tests/scm/readings.md.
       Defaults to --strict (zero Planned rows across all standards + srfi);
       supports --allow-planned and --strict-std=STD (ieee|r4rs|r5rs|r7rs|r6rs|srfi).
     - scm/oracles/smoke/*: verifies differential oracle binaries
       (chezscheme, plt-r5rs, plt-r6rs, guile; optional chibi-scheme via Test.requires).
     - the differential runs against those Schemes (scm/*/differential*,
       scm/r6rs/*_differential, scm/unit/*_differential, scm/r6rs/rejections
       and scm/oracles/smoke/NAME): host suites, tagged nightly and
       host:NAME, never check; a suite with such a test runs its others
       apart (runSuitePart).

   Every VM invocation enforces --heap-limit 536870912 and an explicit timeout. *)
structure ScmChecks =
struct
  structure S = Sh

  val heapLimit = "536870912"

  val capabilities =
    [{name = "chezscheme", probe = "command -v chezscheme",
      hint = "install Chez Scheme 9.x (apt: chezscheme) for R6RS/R5RS differential tests"},
     {name = "plt-r5rs", probe = "command -v plt-r5rs",
      hint = "install Racket (apt: racket) for strict R5RS differential tests"},
     {name = "plt-r6rs", probe = "command -v plt-r6rs",
      hint = "install Racket (apt: racket) for strict explicit-phasing R6RS differential tests"},
     {name = "guile", probe = "command -v guile",
      hint = "install GNU Guile 3.x (apt: guile-3.0) for R5RS/R6RS/R7RS/SRFI differential tests"},
     {name = "chibi-scheme", probe = "command -v chibi-scheme",
      hint = "install Chibi Scheme (apt: chibi-scheme) for strict R7RS-small differential tests"}]

  val confHeader =
    ["id", "section", "statement", "class", "test", "how", "source", "status", "reading", "deviation", "test_files"]
  val devHeader = ["id", "ground", "pin", "note"]
  val validClasses = ["lex", "syntax", "expand", "core", "dynamic", "arith", "unicode", "io", "library", "record", "ext"]
  val validTests = ["accept", "reject", "run", "none"]
  val validSources = ["hand", "generated", "corpus"]
  val validStatuses = ["Supported", "Deferred", "Planned"]
  val validGrounds = ["wrong", "contradictory", "ambiguous", "conceded by the Standard"]
  val validStds = ["ieee", "r4rs", "r5rs", "r7rs", "r6rs", "srfi"]

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun fail (msg : string) : unit =
    S.say ("FAIL " ^ msg ^ "\n")

  fun hasLine (file : string, prefix : string) : bool =
    List.exists (fn l => String.isPrefix prefix l) (S.lines (S.read file))

  fun cleanEnv (e : string list) : string list =
    S.setEnv ("RSCHEME_STORE", "") (S.unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"] e)

  fun compileEnv (e : string list) : string list =
    S.unsetEnv ["GC_STRESS"] (cleanEnv e)

  fun cleanEmulatorEnv (e : string list) : string list =
    S.setEnv ("TERM", "xterm-256color")
      (S.unsetEnv ["RUNE_BASIC_REPL", "INSIDE_EMACS", "NO_COLOR"] (cleanEnv e))

  (* args, the suite's own (a --filter of its tests, which then has to pass
     one at least), after the bytecode *)
  fun runRbcSuiteArgs (envFn : string list -> string list, label : string,
                       compileCmd : string list, runTimeout : int, args : string list) : unit =
    let
      val outDir = S.run ^ "/scm/" ^ String.translate (fn #"/" => "_" | c => String.str c) label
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
            {cmd = ["bin/runevm", "--heap-limit", heapLimit, rbc] @ args,
             dir = NONE, stdin = "", stdout = out, stderr = out, timeout = runTimeout}
          val ls = S.lines (S.read out)
          val failLs = List.filter (fn l => String.isPrefix "FAIL" l) ls
        in
          if rCode = 0 andalso (hasLine (out, "PASS") orelse (null args andalso hasLine (out, "SUMMARY")))
             andalso null failLs then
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

  (* the tests of a suite that make check runs where the nightly tier runs
     the whole (the testing-time roadmap's D10): those of the filter, under
     the label NAME@short *)
  fun runRbcSuiteShort (label : string, compileCmd : string list, runTimeout : int, filter : string) : unit =
    runRbcSuiteArgs (cleanEnv, label ^ "@short", compileCmd, runTimeout, ["--filter", filter])

  (* A suite of which one test compares with other Schemes, the test whose
     path has the word "differential": its part "rune" runs the others; its
     part "short" those of SHORT among them (NAME@short), where "rune" is
     nightly (D10); and its part "hosts" that test (NAME_differential), a
     host suite (D6 of docs/plans/testing/testing-time.md). *)
  fun runSuitePart (label : string, part : string, short : string option, compileCmd : string list, runTimeout : int) : unit =
    case (part, short) of
      ("rune", _) => runRbcSuiteArgs (cleanEnv, label, compileCmd, runTimeout, ["--filter", "!differential"])
    | ("short", SOME filter) => runRbcSuiteShort (label, compileCmd, runTimeout, filter)
    | ("hosts", _) => runRbcSuiteArgs (cleanEnv, label ^ "_differential", compileCmd, runTimeout, ["--filter", "differential"])
    | _ => fail (label ^ ": no part " ^ part)

  fun runOracleSmoke (which : string) : unit =
    case which of
      "required" =>
        runRbcSuite ("scm/oracles/smoke/required",
                     ["bin/rune", "--library", "test/unit",
                      "tests/scm/oracles/oracle_harness.sml",
                      "tests/scm/oracles/smoke_required.sml"],
                     120)
    | "chibi" =>
        runRbcSuite ("scm/oracles/smoke/chibi",
                     ["bin/rune", "--library", "test/unit",
                      "tests/scm/oracles/oracle_harness.sml",
                      "tests/scm/oracles/smoke_chibi.sml"],
                     120)
    | _ => fail ("scm/oracles/smoke/" ^ which ^ ": unknown smoke suite")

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

  datatype audit_mode =
      AllowPlanned of string list
    | StrictAll

  datatype mode_parse = ModeOk of audit_mode | ModeErr of string

  fun parseMode (args : string list) : mode_parse =
    let
      fun addStd (s, xs) = if member (s, xs) then xs else xs @ [s]
      fun go (mode, []) = ModeOk mode
        | go (AllowPlanned stds, "--allow-planned" :: rest) = go (AllowPlanned stds, rest)
        | go (StrictAll, "--allow-planned" :: rest) = go (AllowPlanned [], rest)
        | go (_, "--strict" :: rest) = go (StrictAll, rest)
        | go (mode, a :: rest) =
            if String.isPrefix "--strict-std=" a then
              let val std = String.extract (a, String.size "--strict-std=", NONE) in
                if member (std, validStds) then
                  let val prev = case mode of AllowPlanned stds => stds | StrictAll => [] in
                    go (AllowPlanned (addStd (std, prev)), rest)
                  end
                else ModeErr ("unknown standard for --strict-std: " ^ std)
              end
            else ModeErr ("unknown option: " ^ a)
    in
      case args of
        [] => ModeOk StrictAll
      | _ => go (StrictAll, args)
    end

  fun rowRequiresStrict (mode : audit_mode, id : string) : bool =
    case mode of
      StrictAll => true
    | AllowPlanned stds => List.exists (fn std => String.isPrefix (std ^ ".") id) stds

  fun modeLabel (mode : audit_mode) : string =
    case mode of
      StrictAll => "strict"
    | AllowPlanned [] => "allow-planned"
    | AllowPlanned [std] => "strict-std=" ^ std
    | AllowPlanned stds => "strict-stds=" ^ String.concatWith "," stds

  fun conformanceAudit (args : string list) : unit =
    case parseMode args of
      ModeErr msg => fail ("scm/conformance-audit: " ^ msg)
    | ModeOk mode =>
    let
      val errors : string list ref = ref []
      fun need (ok : bool, msg : string) : unit =
        if ok then () else errors := msg :: !errors

      val confPath = S.fromRoot "tests/scm/conformance.tsv"
      val devPath = S.fromRoot "tests/scm/deviations.tsv"
      val readPath = S.fromRoot "tests/scm/readings.md"

      val () = need (S.exists confPath, "missing tests/scm/conformance.tsv")
      val () = need (S.exists devPath, "missing tests/scm/deviations.tsv")
      val () = need (S.exists readPath, "missing tests/scm/readings.md")

      val readings = parseReadings readPath
      val () = need (not (null readings), "tests/scm/readings.md defines no ### Rn. headings")

      val devLines = splitLinesRaw (S.read devPath)
      val devRows : (string * string * string * string) list ref = ref []
      val () =
        case devLines of
          [] => need (false, "tests/scm/deviations.tsv is empty")
        | hdr :: body =>
            let
              val hcols = String.fields (fn c => c = #"\t") hdr
              val () = need (hcols = devHeader, "tests/scm/deviations.tsv header mismatch")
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
          [] => need (false, "tests/scm/conformance.tsv is empty")
        | hdr :: body =>
            let
              val hcols = String.fields (fn c => c = #"\t") hdr
              val () = need (hcols = confHeader, "tests/scm/conformance.tsv header mismatch")
              val () = need (List.length body >= 150,
                             "tests/scm/conformance.tsv has only " ^ Int.toString (List.length body) ^ " rows")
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
                             if rowRequiresStrict (mode, id) then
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
          need (member (r, !usedReadings), "tests/scm/readings.md heading " ^ r ^ " is not referenced by conformance.tsv"))
          readings
    in
      case List.rev (!errors) of
        [] =>
          S.say ("PASS scm/conformance-audit [" ^ modeLabel mode ^ "]: "
                 ^ Int.toString (List.length (!seenIds)) ^ " rows (Supported="
                 ^ Int.toString (!supportedCount) ^ ", Deferred=" ^ Int.toString (!deferredCount)
                 ^ ", Planned=" ^ Int.toString (!plannedCount) ^ "), "
                 ^ Int.toString (List.length readings) ^ " readings, "
                 ^ Int.toString (List.length (!devRows)) ^ " deviations\n")
      | errs =>
          List.app (fn m => fail ("scm/conformance-audit: " ^ m)) errs
    end

  val compilerMidAndLowerSrcs =
    ["lib/compiler/config.sml",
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
     "lib/compiler/core/irrules.sml",
     "lib/compiler/core/mid.sml",
     "lib/compiler/core/effects.sml",
     "lib/compiler/core/cse.sml",
     "lib/compiler/core/midlint.sml",
     "lib/compiler/core/midtext.sml",
     "lib/compiler/core/midcodec.sml",
     "lib/compiler/core/midcanon.sml",
     "lib/compiler/core/target.sml",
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
     "lib/compiler/driver/midsupport.sml",
     "lib/compiler/driver/midbuilder.sml",
     "lib/compiler/driver/sectionedstore.sml",
     "lib/compiler/driver/cli.sml",
     "lib/language/scheme/lower/support_abi_sig.sml",
     "lib/language/scheme/lower/support_abi.sml",
     "lib/language/scheme/lower/scm_opt_sig.sml",
     "lib/language/scheme/lower/scm_opt.sml",
     "lib/language/scheme/lower/scm_to_mid_sig.sml",
     "lib/language/scheme/lower/scm_to_mid.sml"]

  (* scm/unit/expand's compile, of its part rune and of its part hosts *)
  val expandCompile =
    ["bin/rune",
     "--library", "test/unit",
     "--library", "collections",
     "--library", "unicode",
     "--library", "rational",
     "--library", "math",
     "--library", "sexpr",
     "--library", "random",
     "lib/language/scheme/syntax/scm_source_sig.sml",
     "lib/language/scheme/syntax/scm_source.sml",
     "lib/language/scheme/syntax/scm_dialect_sig.sml",
     "lib/language/scheme/syntax/scm_dialect.sml",
     "lib/language/scheme/syntax/scm_datum_sig.sml",
     "lib/language/scheme/syntax/scm_datum.sml",
     "lib/language/scheme/syntax/scm_lexer_sig.sml",
     "lib/language/scheme/syntax/scm_lexer.sml",
     "lib/language/scheme/syntax/scm_reader_sig.sml",
     "lib/language/scheme/syntax/scm_reader.sml",
     "lib/language/scheme/syntax/scm_print_sig.sml",
     "lib/language/scheme/syntax/scm_print.sml",
     "lib/language/scheme/core/scm_core_sig.sml",
     "lib/language/scheme/core/scm_core.sml",
     "lib/language/scheme/core/scm_letrec_sig.sml",
     "lib/language/scheme/core/scm_letrec.sml",
     "lib/language/scheme/core/scm_assign_conv_sig.sml",
     "lib/language/scheme/core/scm_assign_conv.sml",
     "lib/language/scheme/core/scm_core_text_sig.sml",
     "lib/language/scheme/core/scm_core_text.sml",
     "lib/language/scheme/core/scm_core_lint_sig.sml",
     "lib/language/scheme/core/scm_core_lint.sml",
     "lib/language/scheme/core/scm_interp_sig.sml",
     "lib/language/scheme/core/scm_interp.sml",
     "lib/language/scheme/expand/scm_scopes_sig.sml",
     "lib/language/scheme/expand/scm_scopes.sml",
     "lib/language/scheme/expand/scm_syntax_obj_sig.sml",
     "lib/language/scheme/expand/scm_syntax_obj.sml",
     "lib/language/scheme/expand/scm_expand_sig.sml",
     "lib/language/scheme/expand/scm_expand.sml",
     "lib/language/scheme/expand/scm_expand_lint_sig.sml",
     "lib/language/scheme/expand/scm_expand_lint.sml",
     "tests/scm/unit/expand.sml"]

  (* scm/unit/library_r6rs's compile, of the whole and of @short *)
  val libraryR6rsCompile =
    ["bin/rune",
     "--library", "test/unit",
     "--library", "collections",
     "--library", "unicode",
     "--library", "rational",
     "--library", "math",
     "--library", "sexpr",
     "--library", "random",
     "lib/language/scheme/syntax/scm_source_sig.sml",
     "lib/language/scheme/syntax/scm_source.sml",
     "lib/language/scheme/syntax/scm_dialect_sig.sml",
     "lib/language/scheme/syntax/scm_dialect.sml",
     "lib/language/scheme/syntax/scm_datum_sig.sml",
     "lib/language/scheme/syntax/scm_datum.sml",
     "lib/language/scheme/syntax/scm_lexer_sig.sml",
     "lib/language/scheme/syntax/scm_lexer.sml",
     "lib/language/scheme/syntax/scm_reader_sig.sml",
     "lib/language/scheme/syntax/scm_reader.sml",
     "lib/language/scheme/syntax/scm_print_sig.sml",
     "lib/language/scheme/syntax/scm_print.sml",
     "lib/language/scheme/core/scm_core_sig.sml",
     "lib/language/scheme/core/scm_core.sml",
     "lib/language/scheme/core/scm_letrec_sig.sml",
     "lib/language/scheme/core/scm_letrec.sml",
     "lib/language/scheme/core/scm_assign_conv_sig.sml",
     "lib/language/scheme/core/scm_assign_conv.sml",
     "lib/language/scheme/core/scm_core_text_sig.sml",
     "lib/language/scheme/core/scm_core_text.sml",
     "lib/language/scheme/core/scm_core_lint_sig.sml",
     "lib/language/scheme/core/scm_core_lint.sml",
     "lib/language/scheme/core/scm_interp_sig.sml",
     "lib/language/scheme/core/scm_interp.sml",
     "lib/language/scheme/expand/scm_scopes_sig.sml",
     "lib/language/scheme/expand/scm_scopes.sml",
     "lib/language/scheme/expand/scm_syntax_obj_sig.sml",
     "lib/language/scheme/expand/scm_syntax_obj.sml",
     "lib/language/scheme/expand/scm_expand_sig.sml",
     "lib/language/scheme/expand/scm_expand.sml",
     "lib/language/scheme/expand/scm_expand_lint_sig.sml",
     "lib/language/scheme/expand/scm_expand_lint.sml",
     "lib/language/scheme/library/scm_library_sig.sml",
     "lib/language/scheme/library/scm_r6rs_lib_sig.sml",
     "lib/language/scheme/library/scm_r6rs_lib.sml",
     "lib/language/scheme/library/scm_library.sml",
     "tests/scm/unit/library_r6rs.sml"]

  fun runUnit (which : string) : unit =
    case which of
      "core" =>
        runRbcSuite ("scm/unit/core",
                     ["bin/rune",
                      "--library", "test/unit",
                      "--library", "collections",
                      "--library", "unicode",
                      "--library", "rational",
                      "--library", "math",
                      "--library", "sexpr",
                      "--library", "random",
                      "lib/language/scheme/core/scm_core_sig.sml",
                      "lib/language/scheme/core/scm_core.sml",
                      "lib/language/scheme/core/scm_letrec_sig.sml",
                      "lib/language/scheme/core/scm_letrec.sml",
                      "lib/language/scheme/core/scm_assign_conv_sig.sml",
                      "lib/language/scheme/core/scm_assign_conv.sml",
                      "lib/language/scheme/core/scm_core_text_sig.sml",
                      "lib/language/scheme/core/scm_core_text.sml",
                      "lib/language/scheme/core/scm_core_lint_sig.sml",
                      "lib/language/scheme/core/scm_core_lint.sml",
                      "lib/language/scheme/core/scm_interp_sig.sml",
                      "lib/language/scheme/core/scm_interp.sml",
                      "tests/scm/unit/core.sml"],
                     120)
    | "runtime" =>
        runRbcSuite ("scm/unit/runtime",
                     ["bin/rune",
                      "--library", "collections",
                      "--library", "binary",
                      "--library", "unicode",
                      "--library", "digest",
                      "--library", "rational",
                      "--library", "math",
                      "--library", "random",
                      "--library", "test/unit",
                      "--library", "test/property",
                      "lib/language/scheme/runtime/scm_val_sig.sml",
                      "lib/language/scheme/runtime/scm_val.sml",
                      "lib/language/scheme/runtime/scm_num_sig.sml",
                      "lib/language/scheme/runtime/scm_num.sml",
                      "lib/language/scheme/runtime/scm_equal_sig.sml",
                      "lib/language/scheme/runtime/scm_equal.sml",
                      "lib/language/scheme/runtime/scm_control_sig.sml",
                      "lib/language/scheme/runtime/scm_control.sml",
                      "lib/language/scheme/runtime/scm_records_sig.sml",
                      "lib/language/scheme/runtime/scm_records.sml",
                      "lib/language/scheme/runtime/scm_ports_sig.sml",
                      "lib/language/scheme/runtime/scm_ports.sml",
                      "lib/language/scheme/runtime/scm_bytevec_sig.sml",
                      "lib/language/scheme/runtime/scm_bytevec.sml",
                      "lib/language/scheme/runtime/scm_hashtab_sig.sml",
                      "lib/language/scheme/runtime/scm_hashtab.sml",
                      "lib/language/scheme/runtime/scm_enums_sig.sml",
                      "lib/language/scheme/runtime/scm_enums.sml",
                      "lib/language/scheme/runtime/scm_prims_sig.sml",
                      "lib/language/scheme/runtime/scm_prims.sml",
                      "lib/language/scheme/runtime/scm_support_sig.sml",
                      "lib/language/scheme/runtime/scm_support.sml",
                      "tests/scm/unit/runtime.sml"],
                     180)
    | "syntax" =>
        runRbcSuite ("scm/unit/syntax",
                     ["bin/rune",
                      "--library", "test/unit",
                      "--library", "test/property",
                      "--library", "collections",
                      "--library", "unicode",
                      "--library", "rational",
                      "--library", "math",
                      "lib/language/scheme/syntax/scm_source_sig.sml",
                      "lib/language/scheme/syntax/scm_source.sml",
                      "lib/language/scheme/syntax/scm_dialect_sig.sml",
                      "lib/language/scheme/syntax/scm_dialect.sml",
                      "lib/language/scheme/syntax/scm_datum_sig.sml",
                      "lib/language/scheme/syntax/scm_datum.sml",
                      "lib/language/scheme/syntax/scm_lexer_sig.sml",
                      "lib/language/scheme/syntax/scm_lexer.sml",
                      "lib/language/scheme/syntax/scm_reader_sig.sml",
                      "lib/language/scheme/syntax/scm_reader.sml",
                      "lib/language/scheme/syntax/scm_print_sig.sml",
                      "lib/language/scheme/syntax/scm_print.sml",
                      "tests/scm/unit/syntax.sml"],
                     120)
    (* its comparison with PLT and Chez Scheme apart: expand_differential,
       a host suite (runSuitePart) *)
    | "expand" => runSuitePart ("scm/unit/expand", "rune", NONE, expandCompile, 120)
    | "expand_differential" => runSuitePart ("scm/unit/expand", "hosts", NONE, expandCompile, 120)
    | "lower" =>
        runRbcSuite ("scm/unit/lower",
                     ["bin/rune",
                      "--library", "language/scheme",
                      "--library", "collections",
                      "--library", "binary",
                      "--library", "unicode",
                      "--library", "digest",
                      "--library", "rational",
                      "--library", "math",
                      "--library", "random",
                      "--library", "test/unit",
                      "lib/compiler/config.sml",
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
                      "lib/compiler/core/irrules.sml",
                      "lib/compiler/core/mid.sml",
                      "lib/compiler/core/effects.sml",
                      "lib/compiler/core/cse.sml",
                      "lib/compiler/core/midlint.sml",
                      "lib/compiler/core/midtext.sml",
                      "lib/compiler/core/midcodec.sml",
                      "lib/compiler/core/midcanon.sml",
                      "lib/compiler/core/target.sml",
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
                      "lib/compiler/driver/midsupport.sml",
                      "lib/compiler/driver/midbuilder.sml",
                      "lib/compiler/driver/sectionedstore.sml",
                      "lib/compiler/driver/cli.sml",
                      "lib/language/scheme/lower/support_abi_sig.sml",
                      "lib/language/scheme/lower/support_abi.sml",
                      "lib/language/scheme/lower/scm_opt_sig.sml",
                      "lib/language/scheme/lower/scm_opt.sml",
                      "lib/language/scheme/lower/scm_to_mid_sig.sml",
                      "lib/language/scheme/lower/scm_to_mid.sml",
                      "tests/scm/unit/lower.sml"],
                     480)
    | "driver" =>
        runRbcSuite ("scm/unit/driver",
                     ["bin/rune",
                      "--library", "test/unit",
                      "tests/scm/unit/driver.sml"],
                     600)
    (* its six tests of the command line, without the libraries' autoload
       and the challenger's regressions (200 and 140 s of the 390 it took) *)
    | "driver@short" =>
        runRbcSuiteShort ("scm/unit/driver",
                          ["bin/rune",
                           "--library", "test/unit",
                           "tests/scm/unit/driver.sml"],
                          300, "!autoload-and-libraries & !challenger-regressions")
    | "eval_layer" =>
        runRbcSuite ("scm/unit/eval_layer",
                     ["bin/rune",
                      "--library", "test/unit",
                      "tests/scm/unit/eval_layer.sml"],
                     240)
    (* without the static eval's reachability (32 of the 59 s it took) *)
    | "eval_layer@short" =>
        runRbcSuiteShort ("scm/unit/eval_layer",
                          ["bin/rune",
                           "--library", "test/unit",
                           "tests/scm/unit/eval_layer.sml"],
                          240, "!static-eval-reachability")
    | "store" =>
        runRbcSuite ("scm/unit/store",
                     ["bin/rune",
                      "--library", "test/unit",
                      "tests/scm/unit/store.sml"],
                     1080)
    | "library_r7rs" =>
        runRbcSuite ("scm/unit/library_r7rs",
                     ["bin/rune",
                      "--library", "test/unit",
                      "--library", "collections",
                      "--library", "unicode",
                      "--library", "rational",
                      "--library", "math",
                      "--library", "sexpr",
                      "--library", "random",
                      "lib/language/scheme/syntax/scm_source_sig.sml",
                      "lib/language/scheme/syntax/scm_source.sml",
                      "lib/language/scheme/syntax/scm_dialect_sig.sml",
                      "lib/language/scheme/syntax/scm_dialect.sml",
                      "lib/language/scheme/syntax/scm_datum_sig.sml",
                      "lib/language/scheme/syntax/scm_datum.sml",
                      "lib/language/scheme/syntax/scm_lexer_sig.sml",
                      "lib/language/scheme/syntax/scm_lexer.sml",
                      "lib/language/scheme/syntax/scm_reader_sig.sml",
                      "lib/language/scheme/syntax/scm_reader.sml",
                      "lib/language/scheme/syntax/scm_print_sig.sml",
                      "lib/language/scheme/syntax/scm_print.sml",
                      "lib/language/scheme/core/scm_core_sig.sml",
                      "lib/language/scheme/core/scm_core.sml",
                      "lib/language/scheme/core/scm_letrec_sig.sml",
                      "lib/language/scheme/core/scm_letrec.sml",
                      "lib/language/scheme/core/scm_assign_conv_sig.sml",
                      "lib/language/scheme/core/scm_assign_conv.sml",
                      "lib/language/scheme/core/scm_core_text_sig.sml",
                      "lib/language/scheme/core/scm_core_text.sml",
                      "lib/language/scheme/core/scm_core_lint_sig.sml",
                      "lib/language/scheme/core/scm_core_lint.sml",
                      "lib/language/scheme/core/scm_interp_sig.sml",
                      "lib/language/scheme/core/scm_interp.sml",
                      "lib/language/scheme/expand/scm_scopes_sig.sml",
                      "lib/language/scheme/expand/scm_scopes.sml",
                      "lib/language/scheme/expand/scm_syntax_obj_sig.sml",
                      "lib/language/scheme/expand/scm_syntax_obj.sml",
                      "lib/language/scheme/expand/scm_expand_sig.sml",
                      "lib/language/scheme/expand/scm_expand.sml",
                      "lib/language/scheme/expand/scm_expand_lint_sig.sml",
                      "lib/language/scheme/expand/scm_expand_lint.sml",
                      "lib/language/scheme/library/scm_library_sig.sml",
                      "lib/language/scheme/library/scm_r6rs_lib_sig.sml",
                      "lib/language/scheme/library/scm_r6rs_lib.sml",
                      "lib/language/scheme/library/scm_library.sml",
                      "tests/scm/unit/library_r7rs.sml"],
                     240)
    (* its comparison with PLT and Chez Scheme apart: library_r6rs_differential,
       a host suite (runSuitePart) *)
    | "library_r6rs" => runSuitePart ("scm/unit/library_r6rs", "rune", NONE, libraryR6rsCompile, 480)
    | "library_r6rs_differential" => runSuitePart ("scm/unit/library_r6rs", "hosts", NONE, libraryR6rsCompile, 480)
    (* without the phased imports and meta (122 of the 154 s of wall its six
       cases took), and the comparison *)
    | "library_r6rs@short" => runRbcSuiteShort ("scm/unit/library_r6rs", libraryR6rsCompile, 240, "!phased-imports & !differential")
    (* store/CASE: one of store.sml's cases (storeCases), each with its own
       directories and store, so that only the compile of store.sml is done
       again for each *)
    | _ =>
        if String.isPrefix "store/" which then
          runRbcSuiteArgs (cleanEnv, "scm/unit/" ^ which,
                           ["bin/rune", "--library", "test/unit", "tests/scm/unit/store.sml"],
                           1080, ["--filter", "scm-store/" ^ String.extract (which, 6, NONE)])
        else fail ("scm/unit/" ^ which ^ ": unknown unit suite")

  fun runSupportAbi () : unit =
    runRbcSuite ("scm/abi/support-abi",
                 ["bin/rune", "--build", "tests/scm/abi/support_abi.build"],
                 300)

  (* ---- Legacy Standards (IEEE 1178-1990, R4RS, R5RS) multi-engine & differential runners (M13) ---- *)

  fun legacyFileFor (std : string, name : string) : string option =
    case (std, name) of
      ("ieee", "core_forms") => SOME "tests/scm/ieee/core_forms.scm"
    | ("ieee", "data_types") => SOME "tests/scm/ieee/data_types.scm"
    | ("ieee", "numeric_tower") => SOME "tests/scm/ieee/numeric_tower.scm"
    | ("ieee", "io_and_syntax") => SOME "tests/scm/ieee/io_and_syntax.scm"
    | ("r4rs", "core_and_data") => SOME "tests/scm/r4rs/core_and_data.scm"
    | ("r4rs-macros", "macros_ext") => SOME "tests/scm/r4rs/macros_ext.scm"
    | ("r4rs", "r4rstest") => SOME "tests/scm/r4rs/r4rstest.scm"
    | ("r5rs", "core_r5rs") => SOME "tests/scm/r5rs/core_r5rs.scm"
    | ("r5rs", "macros_r5rs") => SOME "tests/scm/r5rs/macros_r5rs.scm"
    | ("r5rs", "control_eval_r5rs") => SOME "tests/scm/r5rs/control_eval_r5rs.scm"
    | ("r5rs", "r5rstest") => SOME "tests/scm/r5rs/r5rstest.scm"
    | ("r5rs", "diff_legacy") => SOME "tests/scm/r5rs/diff_legacy.scm"
    | _ => NONE

  (* with full false, the interpreter's run alone (NAME@interp): the
     suite's own checks, without the compiles and the engines' agreement *)
  fun runLegacyMultiEngine (stdArg : string, name : string, checkO0 : bool, full : bool) : unit =
    case legacyFileFor (stdArg, name) of
      NONE => fail ("scm/" ^ stdArg ^ "/" ^ name ^ ": unknown legacy test")
    | SOME relPath =>
        let
          val (langFlag, extFlags) =
            if stdArg = "r4rs-macros" then ("r4rs", ["--ext=r4rs-macros"])
            else (stdArg, [])
          val label = "scm/" ^ langFlag ^ "/" ^ name ^ (if full then "" else "@interp")
          val outDir = S.run ^ "/scm/legacy_" ^ langFlag ^ "_" ^ name ^ (if full then "" else "@interp")
          val () = S.rmTree outDir
          val () = S.mkdirs outDir
          val srcAbs = S.fromRoot relPath
          val rschemeExe = S.fromRoot "bin/rscheme"
          val runevmExe = S.fromRoot "bin/runevm"
          val runevmStkExe = S.fromRoot "bin/runevm-stack"
          val runeoptExe = S.fromRoot "bin/runeopt"

          val needsRootCwd = (name = "control_eval_r5rs")
          val interpDir = outDir ^ "/run_interp"
          val () = S.mkdirs interpDir
          val interpOut = outDir ^ "/interp.out"
          val interpErr = outDir ^ "/interp.err"
          val iCode = S.execEnv cleanEnv {
            cmd = [rschemeExe, "--language=" ^ langFlag] @ extFlags @ [srcAbs],
            dir = if needsRootCwd then NONE else SOME interpDir,
            stdin = "",
            stdout = interpOut,
            stderr = interpErr,
            timeout = 120
          }
          val interpText = S.read interpOut
          val failLs = List.filter (fn l => String.isPrefix "FAIL" l) (S.lines interpText)
        in
          if iCode <> 0 orelse not (null failLs) then
            fail (label ^ " [ScmInterp]: status " ^ Int.toString iCode ^ ": "
                  ^ (if not (null failLs) then String.concatWith " | " failLs else S.firstNonEmpty interpErr))
          else if name <> "diff_legacy" andalso not (hasLine (interpOut, "PASS")) then
            fail (label ^ " [ScmInterp]: missing PASS line (got: " ^ S.firstNonEmpty interpOut ^ ")")
          else if not full then (S.rmTree outDir; S.say ("PASS " ^ label ^ " (the interpreter)\n"))
          else
            let
              fun compile (tag : string, extra : string list, outPath : string) : bool =
                let
                  val log = outDir ^ "/compile_" ^ tag ^ ".log"
                  val code = S.execEnv compileEnv {
                    cmd = [rschemeExe, "--language=" ^ langFlag] @ extFlags @ extra @ [srcAbs, "-o", outPath],
                    dir = NONE,
                    stdin = "",
                    stdout = log,
                    stderr = log,
                    timeout = 300
                  }
                in
                  if code = 0 then true
                  else (fail (label ^ " [compile " ^ tag ^ "]: status " ^ Int.toString code ^ ": " ^ S.firstNonEmpty log); false)
                end

              val regO2 = outDir ^ "/reg_o2.rbc"
              val stkO2 = outDir ^ "/stk_o2.rbc"
              val regO0 = outDir ^ "/reg_o0.rbc"
              val stkO0 = outDir ^ "/stk_o0.rbc"
              val nativeExe = outDir ^ "/native"

              val okCompile =
                compile ("reg_o2", ["-O2"], regO2)
                andalso compile ("stk_o2", ["--target=stack", "-O2"], stkO2)
                andalso (not checkO0 orelse compile ("reg_o0", ["-O0"], regO0))
                andalso (not checkO0 orelse compile ("stk_o0", ["--target=stack", "-O0"], stkO0))
            in
              if not okCompile then ()
              else
                let
                  val optLog = outDir ^ "/runeopt.log"
                  val optCode = S.execEnv compileEnv {
                    cmd = [runeoptExe, stkO2, "-o", nativeExe],
                    dir = NONE,
                    stdin = "",
                    stdout = optLog,
                    stderr = optLog,
                    timeout = 300
                  }
                in
                  if optCode <> 0 then
                    fail (label ^ " [runeopt]: status " ^ Int.toString optCode ^ ": " ^ S.firstNonEmpty optLog)
                  else
                    let
                      val engines =
                        [("runevm-jit-off", [runevmExe, "--heap-limit", heapLimit, "--jit=off", regO2]),
                         ("runevm-jit-baseline", [runevmExe, "--heap-limit", heapLimit, "--jit=baseline", "--jit-calls=1", regO2]),
                         ("runevm-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO2]),
                         ("runevm-jit-opt", [runevmExe, "--heap-limit", heapLimit, regO2]),
                         ("runevm-jit-stress", [runevmExe, "--heap-limit", heapLimit, "--jit-stress=1", regO2]),
                         ("runevm-deopt-stress", [runevmExe, "--heap-limit", heapLimit, "--deopt-stress=1", regO2]),
                         ("runevm-stack-o2", [runevmStkExe, "--heap-limit", heapLimit, stkO2]),
                         ("runeopt-native", [nativeExe])]
                        @ (if checkO0 then
                             [("runevm-o0-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO0]),
                              ("runevm-stack-o0", [runevmStkExe, "--heap-limit", heapLimit, stkO0])]
                           else [])

                      fun runEng (engName, cmd) =
                        let
                          val engDir = outDir ^ "/run_" ^ engName
                          val () = S.mkdirs engDir
                          val out = outDir ^ "/" ^ engName ^ ".out"
                          val err = outDir ^ "/" ^ engName ^ ".err"
                          val code = S.execEnv cleanEnv {
                            cmd = cmd,
                            dir = if needsRootCwd then NONE else SOME engDir,
                            stdin = "",
                            stdout = out,
                            stderr = err,
                            timeout = 120
                          }
                          val got = S.read out
                        in
                          if code <> 0 then
                            SOME (engName ^ " exited " ^ Int.toString code ^ ": " ^ S.firstNonEmpty err)
                          else if got <> interpText then
                            SOME (engName ^ " output mismatch vs ScmInterp (got: " ^ S.firstNonEmpty out ^ ")")
                          else
                            NONE
                        end

                      val errs = List.mapPartial runEng engines
                    in
                      case errs of
                        [] => (S.rmTree outDir; S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length engines + 1) ^ " engines)\n"))
                      | _ => List.app (fn e => fail (label ^ ": " ^ e)) errs
                    end
                end
            end
        end

  fun runLegacyReject (std : string) : unit =
    let
      val cases =
        case std of
          "ieee" =>
            [("define-syntax", "(define-syntax m (syntax-rules () ((m x) x)))"),
             ("let-syntax", "(let-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"),
             ("letrec-syntax", "(letrec-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"),
             ("delay", "(delay 1)"),
             ("force", "(force (lambda () 1))"),
             ("load", "(load \"foo.scm\")"),
             ("char-ready?", "(char-ready?)"),
             ("transcript-on", "(transcript-on \"t.log\")"),
             ("transcript-off", "(transcript-off)"),
             ("with-input-from-file", "(with-input-from-file \"f\" (lambda () 1))"),
             ("with-output-to-file", "(with-output-to-file \"f\" (lambda () 1))"),
             ("block-comment", "#| comment |# 1"),
             ("datum-comment", "#;(+ 1 2) 3"),
             ("brackets", "[+ 1 2]"),
             ("pipe-symbol", "'|a b|"),
             ("long-bool-true", "#true"),
             ("long-bool-false", "#false"),
             ("bytevector-u8", "#u8(1 2 3)"),
             ("bytevector-vu8", "#vu8(1 2 3)"),
             ("unquoted-vector", "#(1 2 3)")]
        | "r4rs" =>
            [("define-syntax", "(define-syntax m (syntax-rules () ((m x) x)))"),
             ("let-syntax", "(let-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"),
             ("letrec-syntax", "(letrec-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"),
             ("block-comment", "#| comment |# 1"),
             ("datum-comment", "#;(+ 1 2) 3"),
             ("brackets", "[+ 1 2]"),
             ("pipe-symbol", "'|a b|"),
             ("long-bool-true", "#true"),
             ("unquoted-vector", "#(1 2 3)"),
             (* the appendix's macros, which need --ext=r4rs-macros *)
             ("macros-ext-without-ext", "(begin " ^ S.read (S.fromRoot "tests/scm/r4rs/macros_ext.scm") ^ ")")]
        | "r5rs" =>
            [("block-comment", "#| comment |# 1"),
             ("datum-comment", "#;(+ 1 2) 3"),
             ("brackets", "[+ 1 2]"),
             ("pipe-symbol", "'|a b|"),
             ("long-bool-true", "#true"),
             ("long-bool-false", "#false"),
             ("bytevector-u8", "#u8(1 2 3)"),
             ("bytevector-vu8", "#vu8(1 2 3)"),
             ("datum-label", "'#0=(1 . #0#)"),
             ("unquoted-vector", "#(1 2 3)"),
             ("custom-ellipsis", "(define-syntax m (syntax-rules ::: () ((m x :::) (list x :::))))"),
             ("guard", "(guard (e (else 1)) 2)"),
             ("define-library", "(define-library (foo) (export))"),
             ("define-record-type", "(define-record-type foo (make-foo) foo?)"),
             ("when", "(when #t 1)"),
             ("unless", "(unless #f 1)"),
             ("case-lambda", "(case-lambda ((x) x))"),
             ("letrec*", "(letrec* ((x 1)) x)"),
             ("let-values", "(let-values (((a b) (values 1 2))) (+ a b))"),
             ("define-values", "(define-values (a b) (values 1 2))"),
             ("make-parameter", "(make-parameter 1)"),
             ("parameterize", "(parameterize () 1)"),
             ("with-exception-handler", "(with-exception-handler (lambda (e) e) (lambda () 1))"),
             ("raise", "(raise 1)"),
             ("raise-continuable", "(raise-continuable 1)"),
             ("syntax-case", "(syntax-case 1 () (_ 2))"),
             ("syntax-error", "(syntax-error \"boom\")"),
             ("cond-expand", "(cond-expand (r7rs 1) (else 2))"),
             ("import-srfi-1", "(import (srfi 1))"),
             ("import-scheme-base", "(import (scheme base))"),
             ("import-rnrs-base", "(import (rnrs base))"),
             ("scheme-report-env-4", "(scheme-report-environment 4)"),
             ("null-env-4", "(null-environment 4)"),
             ("null-env-5-no-plus", "(eval '(+ 1 2) (null-environment 5))")]
        | _ => []
      val label = "scm/" ^ std ^ "/rejections"
      val outDir = S.run ^ "/scm/legacy_reject_" ^ std
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val rschemeExe = S.fromRoot "bin/rscheme"
      fun checkOne (cname, expr) =
        let
          val out = outDir ^ "/" ^ cname ^ ".out"
          val code = S.execEnv compileEnv {
            cmd = [rschemeExe, "--language=" ^ std, "-e", expr],
            dir = NONE,
            stdin = "",
            stdout = out,
            stderr = out,
            timeout = 60
          }
        in
          if code = 0 then SOME ("unexpectedly accepted " ^ cname) else NONE
        end
    in
      if null cases then fail (label ^ ": unknown standard")
      else
        case List.mapPartial checkOne cases of
          [] => (S.rmTree outDir; S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length cases) ^ " rejections)\n"))
        | errs => List.app (fn e => fail (label ^ ": " ^ e)) errs
    end

  fun runLegacyIoInterp (std : string, full : bool) : unit =
    let
      val label = "scm/" ^ std ^ "/io_interp" ^ (if full then "" else "@interp")
      val outDir = S.run ^ "/scm/legacy_io_interp_" ^ std ^ (if full then "" else "@interp")
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val progFile = outDir ^ "/io_interp.scm"
      val rschemeExe = S.fromRoot "bin/rscheme"
      val runevmExe = S.fromRoot "bin/runevm"
      val runevmStkExe = S.fromRoot "bin/runevm-stack"
      val runeoptExe = S.fromRoot "bin/runeopt"
      val src =
        "(define f \"_io_redirection.dat\")\n\
        \(define tf \"_io_transcript.log\")\n\
        \(define orig-in (current-input-port))\n\
        \(define orig-out (current-output-port))\n\
        \(with-output-to-file f (lambda () (write '(redirection 42)) (newline) (display \"hi\")))\n\
        \(define got\n\
        \  (with-input-from-file f\n\
        \    (lambda ()\n\
        \      (let* ((d (read)) (nl (read-char)) (c1 (read-char)) (c2 (read-char)))\n\
        \        (list d nl c1 c2)))))\n\
        \(if (not (and (eq? orig-in (current-input-port)) (eq? orig-out (current-output-port))))\n\
        \    (error \"ports not restored\"))\n\
        \(if (not (equal? got '((redirection 42) #\\newline #\\h #\\i)))\n\
        \    (error \"with-input-from-file mismatch\" got))\n\
        \(transcript-on tf)\n\
        \(display \"TR-LOG-LINE\")\n\
        \(newline)\n\
        \(transcript-off)\n\
        \(let ((logged (call-with-input-file tf read)))\n\
        \  (if (not (eq? logged 'tr-log-line))\n\
        \      (error \"transcript mismatch\" logged)))\n\
        \(display \"PASS " ^ std ^ "/io_interp\")\n\
        \(newline)\n"
      val () = S.write (progFile, src)
      val interpDir = outDir ^ "/run_interp"
      val () = S.mkdirs interpDir
      val interpOut = outDir ^ "/interp.out"
      val interpErr = outDir ^ "/interp.err"
      val iCode = S.execEnv cleanEnv {
        cmd = [rschemeExe, "--language=" ^ std, progFile],
        dir = SOME interpDir,
        stdin = "",
        stdout = interpOut,
        stderr = interpErr,
        timeout = 120
      }
      val interpText = S.read interpOut
      val failLs = List.filter (fn l => String.isPrefix "FAIL" l) (S.lines interpText)
    in
      if iCode <> 0 orelse not (null failLs) orelse not (hasLine (interpOut, "PASS " ^ std ^ "/io_interp")) then
        fail (label ^ " [ScmInterp]: status " ^ Int.toString iCode ^ ": " ^ S.firstNonEmpty interpErr ^ " / " ^ S.firstNonEmpty interpOut)
      else if not full then (S.rmTree outDir; S.say ("PASS " ^ label ^ " (the interpreter)\n"))
      else
        let
          fun compile (tag : string, extra : string list, outPath : string) : bool =
            let
              val log = outDir ^ "/compile_" ^ tag ^ ".log"
              val code = S.execEnv compileEnv {
                cmd = [rschemeExe, "--language=" ^ std] @ extra @ [progFile, "-o", outPath],
                dir = NONE,
                stdin = "",
                stdout = log,
                stderr = log,
                timeout = 300
              }
            in
              if code = 0 then true
              else (fail (label ^ " [compile " ^ tag ^ "]: status " ^ Int.toString code ^ ": " ^ S.firstNonEmpty log); false)
            end

          val regO2 = outDir ^ "/reg_o2.rbc"
          val stkO2 = outDir ^ "/stk_o2.rbc"
          val regO0 = outDir ^ "/reg_o0.rbc"
          val stkO0 = outDir ^ "/stk_o0.rbc"
          val nativeExe = outDir ^ "/native"

          val okCompile =
            compile ("reg_o2", ["-O2"], regO2)
            andalso compile ("stk_o2", ["--target=stack", "-O2"], stkO2)
            andalso compile ("reg_o0", ["-O0"], regO0)
            andalso compile ("stk_o0", ["--target=stack", "-O0"], stkO0)
        in
          if not okCompile then ()
          else
            let
              val optLog = outDir ^ "/runeopt.log"
              val optCode = S.execEnv compileEnv {
                cmd = [runeoptExe, stkO2, "-o", nativeExe],
                dir = NONE,
                stdin = "",
                stdout = optLog,
                stderr = optLog,
                timeout = 300
              }
            in
              if optCode <> 0 then
                fail (label ^ " [runeopt]: status " ^ Int.toString optCode ^ ": " ^ S.firstNonEmpty optLog)
              else
                let
                  val engines =
                    [("runevm-jit-off", [runevmExe, "--heap-limit", heapLimit, "--jit=off", regO2]),
                     ("runevm-jit-baseline", [runevmExe, "--heap-limit", heapLimit, "--jit=baseline", "--jit-calls=1", regO2]),
                     ("runevm-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO2]),
                     ("runevm-jit-opt", [runevmExe, "--heap-limit", heapLimit, regO2]),
                     ("runevm-jit-stress", [runevmExe, "--heap-limit", heapLimit, "--jit-stress=1", regO2]),
                     ("runevm-deopt-stress", [runevmExe, "--heap-limit", heapLimit, "--deopt-stress=1", regO2]),
                     ("runevm-stack-o2", [runevmStkExe, "--heap-limit", heapLimit, stkO2]),
                     ("runeopt-native", [nativeExe]),
                     ("runevm-o0-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO0]),
                     ("runevm-stack-o0", [runevmStkExe, "--heap-limit", heapLimit, stkO0])]

                  fun runEng (engName, cmd) =
                    let
                      val engDir = outDir ^ "/run_" ^ engName
                      val () = S.mkdirs engDir
                      val out = outDir ^ "/" ^ engName ^ ".out"
                      val err = outDir ^ "/" ^ engName ^ ".err"
                      val code = S.execEnv cleanEnv {
                        cmd = cmd,
                        dir = SOME engDir,
                        stdin = "",
                        stdout = out,
                        stderr = err,
                        timeout = 120
                      }
                      val got = S.read out
                    in
                      if code <> 0 then
                        SOME (engName ^ " exited " ^ Int.toString code ^ ": " ^ S.firstNonEmpty err)
                      else if got <> interpText then
                        SOME (engName ^ " output differs from ScmInterp (see " ^ out ^ " vs " ^ interpOut ^ ")")
                      else NONE
                    end

                  val errs = List.mapPartial runEng engines
                in
                  case errs of
                    [] => (S.rmTree outDir; S.say ("PASS " ^ label ^ " (11 engines match)\n"))
                  | _ => List.app (fn e => fail (label ^ ": " ^ e)) errs
                end
            end
        end
    end

  fun runLegacyDiff () : unit =
    let
      val label = "scm/r5rs/differential"
      val outDir = S.run ^ "/scm/legacy_diff"
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val diffFile = S.fromRoot "tests/scm/r5rs/diff_legacy.scm"

      val rsOut = outDir ^ "/rscheme.out"
      val pltOut = outDir ^ "/plt.out"
      val guileOut = outDir ^ "/guile.out"
      val chezOut = outDir ^ "/chez.out"
      val chezIn = outDir ^ "/chez.in"
      val errF = outDir ^ "/err.log"

      fun scmStr (s : string) : string =
        "\"" ^ String.translate (fn #"\\" => "\\\\" | #"\"" => "\\\"" | c => String.str c) s ^ "\""

      val () = S.write (chezIn, "(case-sensitive #f) (load " ^ scmStr diffFile ^ ")\n")

      val cRs = S.execEnv cleanEnv {
        cmd = [S.fromRoot "bin/rscheme", "--language=r5rs", diffFile],
        dir = NONE, stdin = "", stdout = rsOut, stderr = errF, timeout = 60
      }
      val cPlt = S.execEnv cleanEnv {
        cmd = ["plt-r5rs", diffFile],
        dir = NONE, stdin = "", stdout = pltOut, stderr = errF, timeout = 60
      }
      val cGuile = S.execEnv cleanEnv {
        cmd = ["guile", "--no-auto-compile", "-q", "-c",
               "(use-modules (ice-9 r5rs)) (read-enable (quote case-insensitive)) (load " ^ scmStr diffFile ^ ")"],
        dir = NONE, stdin = "", stdout = guileOut, stderr = errF, timeout = 60
      }
      val cChez = S.execEnv cleanEnv {
        cmd = ["chezscheme", "-q"],
        dir = NONE, stdin = chezIn, stdout = chezOut, stderr = errF, timeout = 60
      }

      (* Also verify (scheme-report-environment 5) + (null-environment 5) syntax-rules vs plt-r5rs & guile *)
      val evalMacroFile = outDir ^ "/eval_macros.scm"
      val () = S.write (evalMacroFile,
        "(write (list (eval '(let-syntax ((m (syntax-rules () ((m x) (+ x 1))))) (m 41)) (scheme-report-environment 5))\n\
        \             (eval '(let-syntax ((q (syntax-rules () ((q a) (quote a))))) (q ok)) (null-environment 5))))\n\
        \(newline)\n")
      val emRs = outDir ^ "/em_rs.out"
      val emPlt = outDir ^ "/em_plt.out"
      val emGuile = outDir ^ "/em_guile.out"
      val cEmRs = S.execEnv cleanEnv {
        cmd = [S.fromRoot "bin/rscheme", "--language=r5rs", evalMacroFile],
        dir = NONE, stdin = "", stdout = emRs, stderr = errF, timeout = 60
      }
      val cEmPlt = S.execEnv cleanEnv {
        cmd = ["plt-r5rs", evalMacroFile],
        dir = NONE, stdin = "", stdout = emPlt, stderr = errF, timeout = 60
      }
      val cEmGuile = S.execEnv cleanEnv {
        cmd = ["guile", "--no-auto-compile", "-q", "-c",
               "(use-modules (ice-9 r5rs)) (load " ^ scmStr evalMacroFile ^ ")"],
        dir = NONE, stdin = "", stdout = emGuile, stderr = errF, timeout = 60
      }

      (* Also verify Chez (import (rnrs) (rnrs r5rs)) agreement on R5RS compatibility procedures *)
      val chezRnrsFile = outDir ^ "/chez_rnrs_r5.scm"
      val () = S.write (chezRnrsFile,
        "#!r6rs\n(import (rnrs) (rnrs r5rs))\n\
        \(write (list (exact->inexact 3/4) (inexact->exact 0.75) (quotient -13 4)\n\
        \             (remainder -13 4) (modulo -13 4) (rationalize 3/10 1/10)\n\
        \             (force (delay (+ 20 22)))))\n(newline)\n")
      val chezRnrsOut = outDir ^ "/chez_rnrs.out"
      val rsRnrsOut = outDir ^ "/rs_rnrs.out"
      val cChezRnrs = S.execEnv cleanEnv {
        cmd = ["chezscheme", "--program", chezRnrsFile],
        dir = NONE, stdin = "", stdout = chezRnrsOut, stderr = errF, timeout = 60
      }
      val cRsRnrs = S.execEnv cleanEnv {
        cmd = [S.fromRoot "bin/rscheme", "--language=r5rs", "-e",
               "(write (list (exact->inexact 3/4) (inexact->exact 0.75) (quotient -13 4) (remainder -13 4) (modulo -13 4) (rationalize 3/10 1/10) (force (delay (+ 20 22))))) (newline)"],
        dir = NONE, stdin = "", stdout = rsRnrsOut, stderr = errF, timeout = 60
      }

      val rsText = S.read rsOut
    in
      if cRs <> 0 orelse cPlt <> 0 orelse cGuile <> 0 orelse cChez <> 0 then
        fail (label ^ ": oracle run exited non-zero (" ^ Int.toString cRs ^ "," ^ Int.toString cPlt
              ^ "," ^ Int.toString cGuile ^ "," ^ Int.toString cChez ^ "): " ^ S.firstNonEmpty errF)
      else if S.read pltOut <> rsText then
        fail (label ^ ": plt-r5rs mismatch (see " ^ pltOut ^ " vs " ^ rsOut ^ ")")
      else if S.read guileOut <> rsText then
        fail (label ^ ": guile mismatch (see " ^ guileOut ^ " vs " ^ rsOut ^ ")")
      else if S.read chezOut <> rsText then
        fail (label ^ ": chezscheme mismatch (see " ^ chezOut ^ " vs " ^ rsOut ^ ")")
      else if cEmRs <> 0 orelse cEmPlt <> 0 orelse cEmGuile <> 0
              orelse S.read emPlt <> S.read emRs orelse S.read emGuile <> S.read emRs then
        fail (label ^ ": eval syntax-rules mismatch across rscheme / plt-r5rs / guile")
      else if cChezRnrs <> 0 orelse cRsRnrs <> 0 orelse S.read chezRnrsOut <> S.read rsRnrsOut then
        fail (label ^ ": chezscheme (rnrs r5rs) mismatch")
      else
        (S.rmTree outDir; S.say ("PASS " ^ label ^ " (4-way plt-r5rs/guile/chezscheme)\n"))
    end

  (* ---- R7RS-small Conformance Sweep, Multi-Engine & Differential Runners (M17) ---- *)

  fun runR7rsCore () : unit =
    runRbcSuite ("scm/r7rs/core",
                 ["bin/rune",
                  "--library", "test/unit",
                  "--library", "language/scheme",
                  "--library", "collections",
                  "--library", "unicode",
                  "--library", "rational",
                  "--library", "math",
                  "--library", "random",
                  "tests/scm/r7rs/core/core_libs_test.sml"],
                 300)

  val r7rsLibsCompile =
    ["bin/rune",
     "--library", "test/unit",
     "--library", "language/scheme",
     "--library", "collections",
     "--library", "unicode",
     "--library", "rational",
     "--library", "math",
     "--library", "random",
     "tests/scm/r7rs/libs/libs_test.sml"]
  fun runR7rsLibs () : unit = runRbcSuite ("scm/r7rs/libs", r7rsLibsCompile, 600)
  (* the libraries' exports and their isolation alone, the cheapest of its
     six tests (30 to 100 s each) *)
  fun runR7rsLibsShort () : unit = runRbcSuiteShort ("scm/r7rs/libs", r7rsLibsCompile, 300, "exports")

  (* with engines false, the interpreter's run alone: its own checks of
     the suite, and none of the compiled engines' agreement with it *)
  fun runR7rsMultiEngineCapture (label : string, relPath : string, checkO0 : bool, requirePass : bool, engines : bool) : string option =
    let
      val outDir = S.run ^ "/scm/" ^ String.translate (fn #"/" => "_" | c => String.str c) label
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val srcAbs = S.fromRoot relPath
      val rschemeExe = S.fromRoot "bin/rscheme"
      val runevmExe = S.fromRoot "bin/runevm"
      val runevmStkExe = S.fromRoot "bin/runevm-stack"
      val runeoptExe = S.fromRoot "bin/runeopt"

      val interpDir = outDir ^ "/run_interp"
      val () = S.mkdirs interpDir
      val interpOut = outDir ^ "/interp.out"
      val interpErr = outDir ^ "/interp.err"
      val iCode = S.execEnv cleanEnv {
        cmd = [rschemeExe, "--language=r7rs-small", "--no-store", srcAbs],
        dir = SOME interpDir,
        stdin = "",
        stdout = interpOut,
        stderr = interpErr,
        timeout = 120
      }
      val interpText = S.read interpOut
      val failLs = List.filter (fn l => String.isPrefix "FAIL" l) (S.lines interpText)
    in
      if iCode <> 0 orelse not (null failLs) then
        (fail (label ^ " [ScmInterp]: status " ^ Int.toString iCode ^ ": "
               ^ (if not (null failLs) then String.concatWith " | " failLs else S.firstNonEmpty interpErr));
         NONE)
      else if requirePass andalso not (hasLine (interpOut, "PASS")) then
        (fail (label ^ " [ScmInterp]: missing PASS line (got: " ^ S.firstNonEmpty interpOut ^ ")");
         NONE)
      else if not engines then
        (S.rmTree outDir; S.say ("PASS " ^ label ^ " (the interpreter)\n"); SOME interpText)
      else
        let
          fun compile (tag : string, extra : string list, outPath : string) : bool =
            let
              val log = outDir ^ "/compile_" ^ tag ^ ".log"
              val code = S.execEnv compileEnv {
                cmd = [rschemeExe, "--language=r7rs-small", "--no-store"] @ extra @ [srcAbs, "-o", outPath],
                dir = NONE,
                stdin = "",
                stdout = log,
                stderr = log,
                timeout = 300
              }
            in
              if code = 0 then true
              else (fail (label ^ " [compile " ^ tag ^ "]: status " ^ Int.toString code ^ ": " ^ S.firstNonEmpty log); false)
            end

          val regO2 = outDir ^ "/reg_o2.rbc"
          val stkO2 = outDir ^ "/stk_o2.rbc"
          val regO0 = outDir ^ "/reg_o0.rbc"
          val stkO0 = outDir ^ "/stk_o0.rbc"
          val nativeExe = outDir ^ "/native"

          val okCompile =
            compile ("reg_o2", ["-O2"], regO2)
            andalso compile ("stk_o2", ["--target=stack", "-O2"], stkO2)
            andalso (not checkO0 orelse compile ("reg_o0", ["-O0"], regO0))
            andalso (not checkO0 orelse compile ("stk_o0", ["--target=stack", "-O0"], stkO0))
        in
          if not okCompile then NONE
          else
            let
              val optLog = outDir ^ "/runeopt.log"
              val optCode = S.execEnv compileEnv {
                cmd = [runeoptExe, stkO2, "-o", nativeExe],
                dir = NONE,
                stdin = "",
                stdout = optLog,
                stderr = optLog,
                timeout = 300
              }
            in
              if optCode <> 0 then
                (fail (label ^ " [runeopt]: status " ^ Int.toString optCode ^ ": " ^ S.firstNonEmpty optLog);
                 NONE)
              else
                let
                  val engines =
                    [("runevm-jit-off", [runevmExe, "--heap-limit", heapLimit, "--jit=off", regO2]),
                     ("runevm-jit-baseline", [runevmExe, "--heap-limit", heapLimit, "--jit=baseline", "--jit-calls=1", regO2]),
                     ("runevm-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO2]),
                     ("runevm-jit-opt", [runevmExe, "--heap-limit", heapLimit, regO2]),
                     ("runevm-jit-stress", [runevmExe, "--heap-limit", heapLimit, "--jit-stress=1", regO2]),
                     ("runevm-deopt-stress", [runevmExe, "--heap-limit", heapLimit, "--deopt-stress=1", regO2]),
                     ("runevm-stack-o2", [runevmStkExe, "--heap-limit", heapLimit, stkO2]),
                     ("runeopt-native", [nativeExe])]
                    @ (if checkO0 then
                         [("runevm-o0-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO0]),
                          ("runevm-stack-o0", [runevmStkExe, "--heap-limit", heapLimit, stkO0])]
                       else [])

                  fun runEng (engName, cmd) =
                    let
                      val engDir = outDir ^ "/run_" ^ engName
                      val () = S.mkdirs engDir
                      val out = outDir ^ "/" ^ engName ^ ".out"
                      val err = outDir ^ "/" ^ engName ^ ".err"
                      val code = S.execEnv cleanEnv {
                        cmd = cmd,
                        dir = SOME engDir,
                        stdin = "",
                        stdout = out,
                        stderr = err,
                        timeout = 120
                      }
                      val got = S.read out
                    in
                      if code <> 0 then
                        SOME (engName ^ " exited " ^ Int.toString code ^ ": " ^ S.firstNonEmpty err)
                      else if got <> interpText then
                        SOME (engName ^ " output mismatch vs ScmInterp (got: " ^ S.firstNonEmpty out ^ ")")
                      else
                        NONE
                    end

                  val errs = List.mapPartial runEng engines
                in
                  case errs of
                    [] => (S.rmTree outDir;
                           S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length engines + 1) ^ " engines)\n");
                           SOME interpText)
                  | _ => (List.app (fn e => fail (label ^ ": " ^ e)) errs; NONE)
                end
            end
        end
    end

  fun runR7rsTests () : unit =
    ignore (runR7rsMultiEngineCapture ("scm/r7rs/r7rs_tests", "tests/scm/r7rs/r7rs_tests.scm", true, true, true))

  fun runR7rsTestsInterp () : unit =
    ignore (runR7rsMultiEngineCapture ("scm/r7rs/r7rs_tests@interp", "tests/scm/r7rs/r7rs_tests.scm", true, true, false))

  (* with short, the rejections and include/sld alone, without the ten exit
     statuses (thirty of its 43 runs) *)
  fun runR7rsReject (short : bool) : unit =
    let
      val label = "scm/r7rs/rejections" ^ (if short then "@short" else "")
      val outDir = S.run ^ "/scm/r7rs_reject" ^ (if short then "@short" else "")
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val rschemeExe = S.fromRoot "bin/rscheme"
      val runevmExe = S.fromRoot "bin/runevm"

      val rejectCases =
        [("import-rnrs-base", "(import (rnrs base)) 1"),
         ("import-srfi-1", "(import (srfi 1)) 1"),
         ("cond-expand-srfi-1", "(import (scheme base)) (cond-expand (srfi-1 1))"),
         ("r6rs-bytevector-vu8", "#vu8(1 2 3)"),
         ("r6rs-brackets", "[+ 1 2]"),
         ("syntax-case", "(import (scheme base)) (syntax-case 1 () (_ 2))"),
         ("syntax-error", "(import (scheme base)) (syntax-error \"boom\")"),
         ("r5rs-env-4", "(import (scheme r5rs)) (scheme-report-environment 4)"),
         ("null-env-4", "(import (scheme r5rs)) (null-environment 4)"),
         ("bytevector-range", "#u8(256)")]

      fun checkReject (cname, expr) =
        let
          val out = outDir ^ "/rej_" ^ cname ^ ".out"
          val code = S.execEnv compileEnv {
            cmd = [rschemeExe, "--language=r7rs-small", "--no-store", "-e", expr],
            dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 60
          }
        in
          if code = 0 then SOME ("unexpectedly accepted " ^ cname) else NONE
        end

      val rejErrs = List.mapPartial checkReject rejectCases

      (* Check -I .sld resolution, include, include-ci, include-library-declarations across ScmInterp & runevm *)
      val libRoot = outDir ^ "/inc_proj"
      val () = S.mkdirs (libRoot ^ "/mylib")
      val () = S.write (libRoot ^ "/mylib/decls.scm",
                        "(export inc-val inc-ci-val)\n(import (scheme base))\n")
      val () = S.write (libRoot ^ "/mylib/part_ci.scm",
                        "(DEFINE CiMixedVar 40)\n")
      val () = S.write (libRoot ^ "/mylib/part_norm.scm",
                        "(define inc-val 2)\n")
      val () = S.write (libRoot ^ "/mylib/helper.sld",
                        "(define-library (mylib helper)\n\
                        \  (include-library-declarations \"decls.scm\")\n\
                        \  (begin\n\
                        \    (include \"part_norm.scm\")\n\
                        \    (include-ci \"part_ci.scm\")\n\
                        \    (define inc-ci-val cimixedvar)))\n")
      val incMain = libRoot ^ "/main.scm"
      val () = S.write (incMain,
                        "(import (scheme base) (scheme write) (mylib helper))\n\
                        \(write (+ inc-val inc-ci-val))\n(newline)\n")
      val incInterpOut = outDir ^ "/inc_interp.out"
      val incInterpErr = outDir ^ "/inc_interp.err"
      val cIncInterp = S.execEnv compileEnv {
        cmd = [rschemeExe, "--language=r7rs-small", "--no-store", "-I", libRoot, incMain],
        dir = NONE, stdin = "", stdout = incInterpOut, stderr = incInterpErr, timeout = 60
      }
      val incRbc = outDir ^ "/inc.rbc"
      val incCompLog = outDir ^ "/inc_comp.log"
      val cIncComp = S.execEnv compileEnv {
        cmd = [rschemeExe, "--language=r7rs-small", "--no-store", "-I", libRoot, incMain, "-o", incRbc],
        dir = NONE, stdin = "", stdout = incCompLog, stderr = incCompLog, timeout = 120
      }
      val incVmOut = outDir ^ "/inc_vm.out"
      val cIncVm =
        if cIncComp = 0 then
          S.execEnv cleanEnv {
            cmd = [runevmExe, "--heap-limit", heapLimit, incRbc],
            dir = NONE, stdin = "", stdout = incVmOut, stderr = incCompLog, timeout = 60
          }
        else 1
      val incErrs =
        if cIncInterp <> 0 orelse S.read incInterpOut <> "42\n" then
          ["include/sld interp failed: " ^ S.firstNonEmpty incInterpErr ^ " / " ^ S.firstNonEmpty incInterpOut]
        else if cIncComp <> 0 orelse cIncVm <> 0 orelse S.read incVmOut <> "42\n" then
          ["include/sld runevm failed: " ^ S.firstNonEmpty incCompLog ^ " / " ^ S.firstNonEmpty incVmOut]
        else []

      (* Check exit and emergency-exit status codes on ScmInterp and runevm *)
      val exitCases =
        [("exit-0", "(exit)", true),
         ("exit-zero", "(exit 0)", true),
         ("exit-true", "(exit #t)", true),
         ("exit-false", "(exit #f)", false),
         ("exit-one", "(exit 1)", false),
         ("emerg-0", "(emergency-exit)", true),
         ("emerg-zero", "(emergency-exit 0)", true),
         ("emerg-true", "(emergency-exit #t)", true),
         ("emerg-false", "(emergency-exit #f)", false),
         ("emerg-one", "(emergency-exit 1)", false)]

      fun checkExit (ename, expr, wantZero) =
        let
          val full = "(import (scheme base) (scheme process-context)) " ^ expr
          val out = outDir ^ "/exit_" ^ ename ^ ".out"
          val ci = S.execEnv compileEnv {
            cmd = [rschemeExe, "--language=r7rs-small", "--no-store", "-e", full],
            dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 60
          }
          val rbc = outDir ^ "/exit_" ^ ename ^ ".rbc"
          val cc = S.execEnv compileEnv {
            cmd = [rschemeExe, "--language=r7rs-small", "--no-store", "-e", full, "-o", rbc],
            dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 120
          }
          val cv =
            if cc = 0 then
              S.execEnv cleanEnv {
                cmd = [runevmExe, "--heap-limit", heapLimit, rbc],
                dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 60
              }
            else 99
          val okI = if wantZero then ci = 0 else ci <> 0
          val okV = if wantZero then cv = 0 else cv <> 0
        in
          if cc <> 0 then SOME ("exit check " ^ ename ^ " compile failed")
          else if not okI then SOME ("exit check " ^ ename ^ " ScmInterp bad status " ^ Int.toString ci)
          else if not okV then SOME ("exit check " ^ ename ^ " runevm bad status " ^ Int.toString cv)
          else NONE
        end

      val exitErrs = if short then [] else List.mapPartial checkExit exitCases
      val allErrs = rejErrs @ incErrs @ exitErrs
    in
      case allErrs of
        [] => (S.rmTree outDir;
               S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length rejectCases)
                      ^ " rejections, include/sld, " ^ Int.toString (if short then 0 else List.length exitCases) ^ " exit checks)\n"))
      | _ => List.app (fn e => fail (label ^ ": " ^ e)) allErrs
    end

  fun runR7rsDiff () : unit =
    let
      val label = "scm/r7rs/differential"
      val relPath = "tests/scm/r7rs/diff_r7rs.scm"
    in
      case runR7rsMultiEngineCapture (label ^ "/engines", relPath, true, false, true) of
        NONE => ()
      | SOME rsText =>
          let
            val outDir = S.run ^ "/scm/r7rs_diff_guile"
            val () = S.rmTree outDir
            val () = S.mkdirs outDir
            val guileDir = outDir ^ "/run_guile"
            val () = S.mkdirs guileDir
            val guileOut = outDir ^ "/guile.out"
            val guileErr = outDir ^ "/guile.err"
            val cGuile = S.execEnv cleanEnv {
              cmd = ["guile", "--no-auto-compile", "-q", "--r7rs", S.fromRoot relPath],
              dir = SOME guileDir,
              stdin = "",
              stdout = guileOut,
              stderr = guileErr,
              timeout = 60
            }
          in
            if cGuile <> 0 then
              fail (label ^ ": guile --r7rs exited " ^ Int.toString cGuile ^ ": " ^ S.firstNonEmpty guileErr)
            else if S.read guileOut <> rsText then
              fail (label ^ ": guile --r7rs mismatch (see " ^ guileOut ^ ")")
            else
              (S.rmTree outDir; S.say ("PASS " ^ label ^ " (11 rscheme engines == guile --r7rs)\n"))
          end
    end

  fun runR7rsDiffChibi () : unit =
    let
      val label = "scm/r7rs/differential-chibi"
      val outDir = S.run ^ "/scm/r7rs_diff_chibi"
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val relDiff = "tests/scm/r7rs/diff_r7rs.scm"
      val rsOut = outDir ^ "/rs_diff.out"
      val chibiOut = outDir ^ "/chibi_diff.out"
      val errF = outDir ^ "/err.log"
      val rsDir = outDir ^ "/run_rs"
      val chibiDir = outDir ^ "/run_chibi"
      val () = S.mkdirs rsDir
      val () = S.mkdirs chibiDir
      val cRs = S.execEnv cleanEnv {
        cmd = [S.fromRoot "bin/rscheme", "--language=r7rs-small", "--no-store", S.fromRoot relDiff],
        dir = SOME rsDir, stdin = "", stdout = rsOut, stderr = errF, timeout = 60
      }
      val cChibi = S.execEnv cleanEnv {
        cmd = ["chibi-scheme", S.fromRoot relDiff],
        dir = SOME chibiDir, stdin = "", stdout = chibiOut, stderr = errF, timeout = 60
      }

      (* Strict R7RS-small behaviors where chibi-scheme agrees with rscheme (cycles, CaseFolding, read-line CRLF, load) *)
      val extraProg = outDir ^ "/chibi_extra.scm"
      val () = S.write (extraProg,
        "(import (scheme base) (scheme char) (scheme load) (scheme eval) (scheme file) (scheme read) (scheme repl) (scheme write))\n\
        \(let* ((sub (list 1 2))\n\
        \       (dag (list sub sub))\n\
        \       (cyc (list 'a 'b))\n\
        \       (_ (set-cdr! (cdr cyc) cyc))\n\
        \       (s-ws (open-output-string))\n\
        \       (_ (write-shared dag s-ws))\n\
        \       (s-cw (open-output-string))\n\
        \       (_ (write cyc s-cw))\n\
        \       (ip (open-input-string \"line1\\r\\nline2\\rline3\"))\n\
        \       (l1 (read-line ip))\n\
        \       (l2 (read-line ip))\n\
        \       (l3 (read-line ip))\n\
        \       (ld-f \"_chibi_load_tmp.scm\")\n\
        \       (_ (when (file-exists? ld-f) (delete-file ld-f)))\n\
        \       (_ (with-output-to-file ld-f (lambda () (write '(define chibi-ld-x 55)) (newline))))\n\
        \       (_ (load ld-f))\n\
        \       (_ (delete-file ld-f))\n\
        \       (ld-v (eval 'chibi-ld-x (interaction-environment))))\n\
        \  (write (list\n\
        \           (equal? '#0=(x . #0#) '#1=(x x . #1#))\n\
        \           (get-output-string s-ws)\n\
        \           (get-output-string s-cw)\n\
        \           (string-foldcase \"Fu\\x00df;\\x03a3;\")\n\
        \           (string-ci=? \"Fu\\x00df;\" \"FUSS\")\n\
        \           (list l1 l2 l3)\n\
        \           ld-v))\n\
        \  (newline))\n")
      val exRsDir = outDir ^ "/ex_rs"
      val exVmDir = outDir ^ "/ex_vm"
      val exChibiDir = outDir ^ "/ex_chibi"
      val () = S.mkdirs exRsDir
      val () = S.mkdirs exVmDir
      val () = S.mkdirs exChibiDir
      val exRsOut = outDir ^ "/ex_rs.out"
      val exVmOut = outDir ^ "/ex_vm.out"
      val exChibiOut = outDir ^ "/ex_chibi.out"
      val exRbc = outDir ^ "/ex.rbc"
      val cExRs = S.execEnv cleanEnv {
        cmd = [S.fromRoot "bin/rscheme", "--language=r7rs-small", "--no-store", extraProg],
        dir = SOME exRsDir, stdin = "", stdout = exRsOut, stderr = errF, timeout = 60
      }
      val cExComp = S.execEnv compileEnv {
        cmd = [S.fromRoot "bin/rscheme", "--language=r7rs-small", "--no-store", extraProg, "-o", exRbc],
        dir = NONE, stdin = "", stdout = errF, stderr = errF, timeout = 120
      }
      val cExVm =
        if cExComp = 0 then
          S.execEnv cleanEnv {
            cmd = [S.fromRoot "bin/runevm", "--heap-limit", heapLimit, exRbc],
            dir = SOME exVmDir, stdin = "", stdout = exVmOut, stderr = errF, timeout = 60
          }
        else 1
      val cExChibi = S.execEnv cleanEnv {
        cmd = ["chibi-scheme", extraProg],
        dir = SOME exChibiDir, stdin = "", stdout = exChibiOut, stderr = errF, timeout = 60
      }
    in
      if cRs <> 0 orelse cChibi <> 0 then
        fail (label ^ ": diff_r7rs exited non-zero (" ^ Int.toString cRs ^ "," ^ Int.toString cChibi ^ "): " ^ S.firstNonEmpty errF)
      else if S.read chibiOut <> S.read rsOut then
        fail (label ^ ": diff_r7rs mismatch vs chibi-scheme (see " ^ chibiOut ^ " vs " ^ rsOut ^ ")")
      else if cExRs <> 0 orelse cExComp <> 0 orelse cExVm <> 0 orelse cExChibi <> 0 then
        fail (label ^ ": strict extra exited non-zero: " ^ S.firstNonEmpty errF)
      else if S.read exVmOut <> S.read exRsOut orelse S.read exChibiOut <> S.read exRsOut then
        fail (label ^ ": strict extra mismatch vs chibi-scheme (see " ^ exChibiOut ^ " vs " ^ exRsOut ^ ")")
      else
        (S.rmTree outDir; S.say ("PASS " ^ label ^ " (diff_r7rs + strict cycles/CaseFolding/CRLF/load == chibi-scheme)\n"))
    end

  (* ---- R6RS Conformance Sweep, Multi-Engine & 3-Way Differential Runners (M19-M23) ---- *)

  fun runR6rsCore (part : string) : unit =
    runSuitePart ("scm/r6rs/core", part, NONE,
                 ["bin/rune",
                  "--library", "test/unit",
                  "--library", "language/scheme",
                  "--library", "collections",
                  "--library", "binary",
                  "--library", "unicode",
                  "--library", "digest",
                  "--library", "rational",
                  "--library", "math",
                  "--library", "random"]
                 @ compilerMidAndLowerSrcs
                 @ ["tests/scm/r6rs/core/core_libs_test.sml"],
                 480)

  (* its part short, its exports, Unicode and fixnums alone (37 of the 81 s
     of CPU its five cases took but the differential), without the edge
     cases of bytevectors and flonums (34 and 25 s of wall) and the
     comparison with Chez Scheme and PLT, the part hosts *)
  fun runR6rsNumBvUni (part : string) : unit =
    runSuitePart ("scm/r6rs/num_bv_uni", part, SOME "export | unicode | fixnums",
                 ["bin/rune",
                  "--library", "test/unit",
                  "--library", "language/scheme",
                  "--library", "collections",
                  "--library", "binary",
                  "--library", "unicode",
                  "--library", "digest",
                  "--library", "rational",
                  "--library", "math",
                  "--library", "random",
                  "tests/scm/r6rs/num_bv_uni/r6rs_harness.sml",
                  "tests/scm/r6rs/num_bv_uni/num_bv_uni_test.sml"],
                 480)

  (* its part short, its ports alone, without the exports' completeness (101
     of the 128 s of wall its three cases took) and the comparison with Chez
     Scheme, PLT and guile, the part hosts *)
  fun runR6rsIo (part : string) : unit =
    runSuitePart ("scm/r6rs/io", part, SOME "!export & !differential",
                 ["bin/rune",
                  "--library", "test/unit",
                  "--library", "language/scheme",
                  "--library", "collections",
                  "--library", "binary",
                  "--library", "unicode",
                  "--library", "digest",
                  "--library", "rational",
                  "--library", "math",
                  "--library", "random",
                  "tests/scm/r6rs/io/io_test.sml"],
                 480)

  (* its part short, its call/cc and hashtables alone, without the exports'
     completeness and the comparison with Chez Scheme, PLT and guile, the
     part hosts (178 s of CPU the whole) *)
  fun runR6rsData (part : string) : unit =
    runSuitePart ("scm/r6rs/data", part, SOME "!export & !differential",
                 ["bin/rune",
                  "--library", "test/unit",
                  "--library", "language/scheme",
                  "--library", "collections",
                  "--library", "binary",
                  "--library", "unicode",
                  "--library", "digest",
                  "--library", "rational",
                  "--library", "math",
                  "--library", "random",
                  "tests/scm/r6rs/data/data_libs_test.sml"],
                 480)

  val r6rsVmEquivLibs =
    ["bin/rune",
     "--library", "test/unit",
     "--library", "language/scheme",
     "--library", "collections",
     "--library", "binary",
     "--library", "unicode",
     "--library", "digest",
     "--library", "rational",
     "--library", "math",
     "--library", "random"]
    @ compilerMidAndLowerSrcs

  fun runR6rsVmEquivNumBvUni () : unit =
    runRbcSuite ("scm/r6rs/vm_equiv_num_bv_uni",
                 r6rsVmEquivLibs
                 @ ["tests/scm/r6rs/num_bv_uni/r6rs_harness.sml",
                    "tests/scm/r6rs/num_bv_uni/vm_equiv_test.sml"],
                 600)

  fun runR6rsVmEquivIo () : unit =
    runRbcSuite ("scm/r6rs/vm_equiv_io",
                 r6rsVmEquivLibs @ ["tests/scm/r6rs/io/io_vm_equiv_test.sml"],
                 600)

  fun runR6rsVmEquivData () : unit =
    runRbcSuite ("scm/r6rs/vm_equiv_data",
                 r6rsVmEquivLibs @ ["tests/scm/r6rs/data/data_vm_equiv_test.sml"],
                 600)

  (* with engines false, the interpreter's run alone, as runR7rsMultiEngineCapture *)
  fun runR6rsMultiEngineCapture (label : string, relPath : string, extraArgs : string list, checkO0 : bool, requirePass : bool,
                                 engines : bool) : string option =
    let
      val outDir = S.run ^ "/scm/" ^ String.translate (fn #"/" => "_" | c => String.str c) label
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val srcAbs = S.fromRoot relPath
      val rschemeExe = S.fromRoot "bin/rscheme"
      val runevmExe = S.fromRoot "bin/runevm"
      val runevmStkExe = S.fromRoot "bin/runevm-stack"
      val runeoptExe = S.fromRoot "bin/runeopt"

      val interpDir = outDir ^ "/run_interp"
      val () = S.mkdirs interpDir
      val interpOut = outDir ^ "/interp.out"
      val interpErr = outDir ^ "/interp.err"
      val iCode = S.execEnv cleanEnv {
        cmd = [rschemeExe, "--language=r6rs", "--no-store"] @ extraArgs @ [srcAbs],
        dir = SOME interpDir,
        stdin = "",
        stdout = interpOut,
        stderr = interpErr,
        timeout = 180
      }
      val interpText = S.read interpOut
      val failLs = List.filter (fn l => String.isPrefix "FAIL" l) (S.lines interpText)
    in
      if iCode <> 0 orelse not (null failLs) then
        (fail (label ^ " [ScmInterp]: status " ^ Int.toString iCode ^ ": "
               ^ (if not (null failLs) then String.concatWith " | " failLs else S.firstNonEmpty interpErr));
         NONE)
      else if requirePass andalso not (hasLine (interpOut, "PASS")) then
        (fail (label ^ " [ScmInterp]: missing PASS line (got: " ^ S.firstNonEmpty interpOut ^ ")");
         NONE)
      else if not engines then
        (S.rmTree outDir; S.say ("PASS " ^ label ^ " (the interpreter)\n"); SOME interpText)
      else
        let
          fun compile (tag : string, extra : string list, outPath : string) : bool =
            let
              val log = outDir ^ "/compile_" ^ tag ^ ".log"
              val code = S.execEnv compileEnv {
                cmd = [rschemeExe, "--language=r6rs", "--no-store"] @ extraArgs @ extra @ [srcAbs, "-o", outPath],
                dir = NONE,
                stdin = "",
                stdout = log,
                stderr = log,
                timeout = 300
              }
            in
              if code = 0 then true
              else (fail (label ^ " [compile " ^ tag ^ "]: status " ^ Int.toString code ^ ": " ^ S.firstNonEmpty log); false)
            end

          val regO2 = outDir ^ "/reg_o2.rbc"
          val stkO2 = outDir ^ "/stk_o2.rbc"
          val regO0 = outDir ^ "/reg_o0.rbc"
          val stkO0 = outDir ^ "/stk_o0.rbc"
          val nativeExe = outDir ^ "/native"

          val okCompile =
            compile ("reg_o2", ["-O2"], regO2)
            andalso compile ("stk_o2", ["--target=stack", "-O2"], stkO2)
            andalso (not checkO0 orelse compile ("reg_o0", ["-O0"], regO0))
            andalso (not checkO0 orelse compile ("stk_o0", ["--target=stack", "-O0"], stkO0))
        in
          if not okCompile then NONE
          else
            let
              val optLog = outDir ^ "/runeopt.log"
              val optCode = S.execEnv compileEnv {
                cmd = [runeoptExe, stkO2, "-o", nativeExe],
                dir = NONE,
                stdin = "",
                stdout = optLog,
                stderr = optLog,
                timeout = 300
              }
            in
              if optCode <> 0 then
                (fail (label ^ " [runeopt]: status " ^ Int.toString optCode ^ ": " ^ S.firstNonEmpty optLog);
                 NONE)
              else
                let
                  val engines =
                    [("runevm-jit-off", [runevmExe, "--heap-limit", heapLimit, "--jit=off", regO2]),
                     ("runevm-jit-baseline", [runevmExe, "--heap-limit", heapLimit, "--jit=baseline", "--jit-calls=1", regO2]),
                     ("runevm-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO2]),
                     ("runevm-jit-opt", [runevmExe, "--heap-limit", heapLimit, regO2]),
                     ("runevm-jit-stress", [runevmExe, "--heap-limit", heapLimit, "--jit-stress=1", regO2]),
                     ("runevm-deopt-stress", [runevmExe, "--heap-limit", heapLimit, "--deopt-stress=1", regO2]),
                     ("runevm-stack-o2", [runevmStkExe, "--heap-limit", heapLimit, stkO2]),
                     ("runeopt-native", [nativeExe])]
                    @ (if checkO0 then
                         [("runevm-o0-jit-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", regO0]),
                          ("runevm-stack-o0", [runevmStkExe, "--heap-limit", heapLimit, stkO0])]
                       else [])

                  fun runEng (engName, cmd) =
                    let
                      val engDir = outDir ^ "/run_" ^ engName
                      val () = S.mkdirs engDir
                      val out = outDir ^ "/" ^ engName ^ ".out"
                      val err = outDir ^ "/" ^ engName ^ ".err"
                      val code = S.execEnv cleanEnv {
                        cmd = cmd,
                        dir = SOME engDir,
                        stdin = "",
                        stdout = out,
                        stderr = err,
                        timeout = 120
                      }
                      val got = S.read out
                    in
                      if code <> 0 then
                        SOME (engName ^ " exited " ^ Int.toString code ^ ": " ^ S.firstNonEmpty err)
                      else if got <> interpText then
                        SOME (engName ^ " output mismatch vs ScmInterp (got: " ^ S.firstNonEmpty out ^ ")")
                      else
                        NONE
                    end

                  val errs = List.mapPartial runEng engines
                in
                  case errs of
                    [] => (S.rmTree outDir;
                           S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length engines + 1) ^ " engines)\n");
                           SOME interpText)
                  | _ => (List.app (fn e => fail (label ^ ": " ^ e)) errs; NONE)
                end
            end
        end
    end

  fun runR6rsPltLarceny engines : unit =
    ignore (runR6rsMultiEngineCapture
              ("scm/r6rs/plt_larceny_r6rs" ^ (if engines then "" else "@interp"),
               "tests/scm/r6rs/plt_larceny_r6rs/main.scm",
               ["-I", S.fromRoot "tests/scm/r6rs/plt_larceny_r6rs"],
               true, true, engines))

  fun runR6rsReject () : unit =
    let
      val label = "scm/r6rs/rejections"
      val outDir = S.run ^ "/scm/r6rs_reject"
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val rschemeExe = S.fromRoot "bin/rscheme"
      val runevmExe = S.fromRoot "bin/runevm"

      val rejectCases =
        [("import-scheme-base", "#!r6rs (import (scheme base)) 1"),
         ("import-srfi-1", "#!r6rs (import (srfi 1)) 1"),
         ("r7rs-bytevector-u8", "#!r6rs (import (rnrs base)) #u8(1 2 3)"),
         ("unquoted-vector", "#!r6rs (import (rnrs base)) #(1 2 3)"),
         ("no-set-car-in-base", "#!r6rs (import (rnrs base)) (set-car! (cons 1 2) 3)"),
         ("no-set-cdr-in-base", "#!r6rs (import (rnrs base)) (set-cdr! (cons 1 2) 3)"),
         ("no-string-set-in-base", "#!r6rs (import (rnrs base)) (string-set! (string-copy \"a\") 0 #\\b)"),
         ("no-string-fill-in-base", "#!r6rs (import (rnrs base)) (string-fill! (string-copy \"a\") #\\b)"),
         ("no-eval-in-rnrs", "#!r6rs (import (rnrs (6))) (eval '(+ 1 2) (environment '(rnrs base)))"),
         ("no-set-car-in-rnrs", "#!r6rs (import (rnrs (6))) (set-car! (cons 1 2) 3)"),
         ("version-mismatch", "#!r6rs (import (rnrs base (99))) 1"),
         ("negative-version", "(library (bad (-1)) (export) (import)) (import (rnrs base)) 1"),
         ("set-imported-var", "#!r6rs (import (rnrs base) (rnrs lists)) (set! find (lambda x x))"),
         ("set-exported-var", "(library (imm a) (export v) (import (rnrs base)) (define v 1) (define (bump) (set! v 2))) (import (rnrs base) (imm a)) v"),
         ("explicit-phasing-missing-expand", "#!r6rs (import (rnrs base) (rnrs syntax-case)) (define-syntax m (lambda (s) (syntax-case s () ((_) #'42)))) (m)")]

      fun checkReject (cname, expr) =
        let
          val out = outDir ^ "/rej_" ^ cname ^ ".out"
          val code = S.execEnv compileEnv {
            cmd = [rschemeExe, "--language=r6rs", "--no-store", "-e", expr],
            dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 60
          }
        in
          if code = 0 then SOME ("unexpectedly accepted " ^ cname) else NONE
        end

      val rejErrs = List.mapPartial checkReject rejectCases

      (* Explicit phasing rejection vs plt-r6rs, and --phasing=implicit agreement vs chezscheme *)
      val phFile = outDir ^ "/phasing_check.scm"
      val () = S.write (phFile,
        "#!r6rs\n\
        \(import (rnrs base) (rnrs syntax-case) (rnrs io simple))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(write (m))\n(newline)\n")
      val phPltOut = outDir ^ "/ph_plt.out"
      val phRsExpOut = outDir ^ "/ph_rsexp.out"
      val phRsImpOut = outDir ^ "/ph_rsimp.out"
      val phChezOut = outDir ^ "/ph_chez.out"
      val phVmOut = outDir ^ "/ph_vm.out"
      val phRbc = outDir ^ "/ph_imp.rbc"
      val phErr = outDir ^ "/ph_err.log"

      val cPhRsExp = S.execEnv compileEnv {
        cmd = [rschemeExe, "--language=r6rs", "--phasing=explicit", "--no-store", phFile],
        dir = NONE, stdin = "", stdout = phRsExpOut, stderr = phRsExpOut, timeout = 60
      }
      val cPhPlt = S.execEnv cleanEnv {
        cmd = ["plt-r6rs", phFile],
        dir = NONE, stdin = "", stdout = phPltOut, stderr = phPltOut, timeout = 60
      }
      val cPhRsImp = S.execEnv compileEnv {
        cmd = [rschemeExe, "--language=r6rs", "--phasing=implicit", "--no-store", phFile],
        dir = NONE, stdin = "", stdout = phRsImpOut, stderr = phErr, timeout = 60
      }
      val cPhComp = S.execEnv compileEnv {
        cmd = [rschemeExe, "--language=r6rs", "--phasing=implicit", "--no-store", phFile, "-o", phRbc],
        dir = NONE, stdin = "", stdout = phErr, stderr = phErr, timeout = 120
      }
      val cPhVm =
        if cPhComp = 0 then
          S.execEnv cleanEnv {
            cmd = [runevmExe, "--heap-limit", heapLimit, phRbc],
            dir = NONE, stdin = "", stdout = phVmOut, stderr = phErr, timeout = 60
          }
        else 1
      val cPhChez = S.execEnv cleanEnv {
        cmd = ["chezscheme", "--program", phFile],
        dir = NONE, stdin = "", stdout = phChezOut, stderr = phErr, timeout = 60
      }
      val phErrs =
        (if cPhRsExp = 0 then ["rscheme --phasing=explicit unexpectedly accepted missing (for ... expand)"] else [])
        @ (if cPhPlt = 0 then ["plt-r6rs unexpectedly accepted missing (for ... expand)"] else [])
        @ (if cPhRsImp <> 0 orelse cPhComp <> 0 orelse cPhVm <> 0 orelse cPhChez <> 0 then
             ["implicit phasing exited non-zero: " ^ S.firstNonEmpty phErr]
           else if S.read phRsImpOut <> "42\n" orelse S.read phVmOut <> "42\n" orelse S.read phChezOut <> "42\n" then
             ["implicit phasing output mismatch vs chezscheme"]
           else [])

      (* Check (rnrs programs) exit status codes on ScmInterp and runevm *)
      val exitCases =
        [("exit-0", "(exit)", true),
         ("exit-zero", "(exit 0)", true),
         ("exit-true", "(exit #t)", true),
         ("exit-false", "(exit #f)", false),
         ("exit-one", "(exit 1)", false)]

      fun checkExit (ename, expr, wantZero) =
        let
          val full = "#!r6rs (import (rnrs base) (rnrs programs)) " ^ expr
          val out = outDir ^ "/exit_" ^ ename ^ ".out"
          val ci = S.execEnv compileEnv {
            cmd = [rschemeExe, "--language=r6rs", "--no-store", "-e", full],
            dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 60
          }
          val rbc = outDir ^ "/exit_" ^ ename ^ ".rbc"
          val cc = S.execEnv compileEnv {
            cmd = [rschemeExe, "--language=r6rs", "--no-store", "-e", full, "-o", rbc],
            dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 120
          }
          val cv =
            if cc = 0 then
              S.execEnv cleanEnv {
                cmd = [runevmExe, "--heap-limit", heapLimit, rbc],
                dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 60
              }
            else 99
          val okI = if wantZero then ci = 0 else ci <> 0
          val okV = if wantZero then cv = 0 else cv <> 0
        in
          if cc <> 0 then SOME ("exit check " ^ ename ^ " compile failed")
          else if not okI then SOME ("exit check " ^ ename ^ " ScmInterp bad status " ^ Int.toString ci)
          else if not okV then SOME ("exit check " ^ ename ^ " runevm bad status " ^ Int.toString cv)
          else NONE
        end

      val exitErrs = List.mapPartial checkExit exitCases
      val allErrs = rejErrs @ phErrs @ exitErrs
    in
      case allErrs of
        [] => (S.rmTree outDir;
               S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length rejectCases)
                      ^ " rejections, explicit==plt-r6rs, implicit==chezscheme, "
                      ^ Int.toString (List.length exitCases) ^ " exit checks)\n"))
      | _ => List.app (fn e => fail (label ^ ": " ^ e)) allErrs
    end

  fun runR6rsDiff () : unit =
    let
      val label = "scm/r6rs/differential"
      val relPath = "tests/scm/r6rs/diff_r6rs.scm"
    in
      case runR6rsMultiEngineCapture (label ^ "/engines", relPath, [], true, false, true) of
        NONE => ()
      | SOME rsText =>
          let
            val outDir = S.run ^ "/scm/r6rs_diff_oracles"
            val () = S.rmTree outDir
            val () = S.mkdirs outDir
            val chezDir = outDir ^ "/run_chez"
            val pltDir = outDir ^ "/run_plt"
            val guileDir = outDir ^ "/run_guile"
            val () = S.mkdirs chezDir
            val () = S.mkdirs pltDir
            val () = S.mkdirs guileDir
            val chezOut = outDir ^ "/chez.out"
            val chezErr = outDir ^ "/chez.err"
            val pltOut = outDir ^ "/plt.out"
            val pltErr = outDir ^ "/plt.err"
            val guileOut = outDir ^ "/guile.out"
            val guileErr = outDir ^ "/guile.err"
            val absDiff = S.fromRoot relPath

            val cChez = S.execEnv cleanEnv {
              cmd = ["chezscheme", "--program", absDiff],
              dir = SOME chezDir, stdin = "", stdout = chezOut, stderr = chezErr, timeout = 60
            }
            val cPlt = S.execEnv cleanEnv {
              cmd = ["plt-r6rs", absDiff],
              dir = SOME pltDir, stdin = "", stdout = pltOut, stderr = pltErr, timeout = 60
            }
            val cGuile = S.execEnv cleanEnv {
              cmd = ["guile", "--no-auto-compile", "-q", "--r6rs", absDiff],
              dir = SOME guileDir, stdin = "", stdout = guileOut, stderr = guileErr, timeout = 60
            }
          in
            if cChez <> 0 then
              fail (label ^ ": chezscheme exited " ^ Int.toString cChez ^ ": " ^ S.firstNonEmpty chezErr)
            else if cPlt <> 0 then
              fail (label ^ ": plt-r6rs exited " ^ Int.toString cPlt ^ ": " ^ S.firstNonEmpty pltErr)
            else if cGuile <> 0 then
              fail (label ^ ": guile --r6rs exited " ^ Int.toString cGuile ^ ": " ^ S.firstNonEmpty guileErr)
            else if S.read chezOut <> rsText then
              fail (label ^ ": chezscheme mismatch (see " ^ chezOut ^ ")")
            else if S.read pltOut <> rsText then
              fail (label ^ ": plt-r6rs mismatch (see " ^ pltOut ^ ")")
            else if S.read guileOut <> rsText then
              fail (label ^ ": guile --r6rs mismatch (see " ^ guileOut ^ ")")
            else
              (S.rmTree outDir;
               S.say ("PASS " ^ label ^ " (11 rscheme engines == chezscheme == plt-r6rs == guile --r6rs)\n"))
          end
    end

  (* ---- Opt-In 18-SRFI Core Bundle Runners (M25) ---- *)

  val allSrfis =
    ["1", "2", "6", "8", "9", "11", "13", "14", "16", "26", "27", "28", "39", "48", "69", "95", "111", "151"]

  (* with short, the leaks and each SRFI by itself for SRFIs 1 and 13 (whose
     flag names 14 too) alone, and cond-expand over all: 12 runs of rscheme
     for 76 *)
  fun runSrfiGating (short : bool) : unit =
    let
      val label = "scm/srfi/gating" ^ (if short then "@short" else "")
      val outDir = S.run ^ "/scm/srfi_gating" ^ (if short then "@short" else "")
      val each = if short then List.filter (fn n => n = "1" orelse n = "13") allSrfis else allSrfis
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val rschemeExe = S.fromRoot "bin/rscheme"
      val errs : string list ref = ref []
      fun addErr m = errs := m :: !errs

      fun checkNoLeak n =
        let
          val outR7 = outDir ^ "/noleak_r7_" ^ n ^ ".out"
          val cR7 = S.execEnv cleanEnv {
            cmd = [rschemeExe, "--language=r7rs-small", "--no-store", "-e",
                   "(import (scheme base) (srfi " ^ n ^ ")) #t"],
            dir = NONE, stdin = "", stdout = outR7, stderr = outR7, timeout = 60
          }
          val outR6 = outDir ^ "/noleak_r6_" ^ n ^ ".out"
          val cR6 = S.execEnv cleanEnv {
            cmd = [rschemeExe, "--language=r6rs", "--no-store", "-e",
                   "(import (rnrs base (6)) (srfi " ^ n ^ ")) #t"],
            dir = NONE, stdin = "", stdout = outR6, stderr = outR6, timeout = 60
          }
        in
          if cR7 = 0 then addErr ("r7rs zero-leakage: (srfi " ^ n ^ ") accepted without --ext") else ();
          if cR6 = 0 then addErr ("r6rs zero-leakage: (srfi " ^ n ^ ") accepted without --ext") else ()
        end

      val () = List.app checkNoLeak each

      val ceExpr =
        "(import (scheme base) (scheme write)) (write (list "
        ^ String.concatWith " " (List.map (fn n => "(cond-expand (srfi-" ^ n ^ " #t) (else #f))") allSrfis)
        ^ ")) (newline)"
      fun runCe (tag, extra, expected) =
        let
          val out = outDir ^ "/ce_" ^ tag ^ ".out"
          val err = outDir ^ "/ce_" ^ tag ^ ".err"
          val c = S.execEnv cleanEnv {
            cmd = [rschemeExe, "--language=r7rs-small", "--no-store"] @ extra @ ["-e", ceExpr],
            dir = NONE, stdin = "", stdout = out, stderr = err, timeout = 60
          }
          val got = String.translate (fn #"\n" => "" | #"\r" => "" | c => String.str c) (S.read out)
        in
          if c <> 0 then addErr ("cond-expand " ^ tag ^ " failed: " ^ S.firstNonEmpty err)
          else if got <> expected then addErr ("cond-expand " ^ tag ^ ": expected " ^ expected ^ ", got " ^ got)
          else ()
        end

      val expNone = "(" ^ String.concatWith " " (List.map (fn _ => "#f") allSrfis) ^ ")"
      val expAll = "(" ^ String.concatWith " " (List.map (fn _ => "#t") allSrfis) ^ ")"
      val expOne = "(" ^ String.concatWith " " (List.map (fn n => if n = "1" then "#t" else "#f") allSrfis) ^ ")"
      val expLast = "(" ^ String.concatWith " " (List.map (fn n => if n = "151" then "#t" else "#f") allSrfis) ^ ")"
      val () = runCe ("none", [], expNone)
      val () = runCe ("all", ["--ext=srfi"], expAll)
      val () = runCe ("srfi1", ["--ext=srfi-1"], expOne)
      val () = runCe ("srfi151", ["--ext=srfi-151"], expLast)

      fun checkIndividual n =
        let
          val extFlag = if n = "13" then "--ext=srfi-13,srfi-14" else "--ext=srfi-" ^ n
          val outR7 = outDir ^ "/ind_r7_" ^ n ^ ".out"
          val cR7 = S.execEnv cleanEnv {
            cmd = [rschemeExe, "--language=r7rs-small", extFlag, "--no-store", "-e",
                   "(import (only (scheme base) define) (srfi " ^ n ^ "))"],
            dir = NONE, stdin = "", stdout = outR7, stderr = outR7, timeout = 60
          }
          val outR6 = outDir ^ "/ind_r6_" ^ n ^ ".out"
          val cR6 = S.execEnv cleanEnv {
            cmd = [rschemeExe, "--language=r6rs", extFlag, "--no-store", "-e",
                   "(import (only (rnrs base (6)) define) (srfi " ^ n ^ ")) (define x 1)"],
            dir = NONE, stdin = "", stdout = outR6, stderr = outR6, timeout = 60
          }
        in
          if cR7 <> 0 then addErr ("r7rs " ^ extFlag ^ " failed: " ^ S.firstNonEmpty outR7) else ();
          if cR6 <> 0 then addErr ("r6rs " ^ extFlag ^ " failed: " ^ S.firstNonEmpty outR6) else ()
        end

      val () = List.app checkIndividual each
    in
      case List.rev (!errs) of
        [] => (S.rmTree outDir;
               S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length each * 4 + 4) ^ " gating checks)\n"))
      | es => List.app (fn m => fail (label ^ ": " ^ m)) es
    end

  (* with engines false, the interpreter's run alone, as runR7rsMultiEngineCapture *)
  fun runSrfiMultiEngineCapture (label : string, stdFlag : string, relPath : string, engines : bool) : string option =
    let
      val outDir = S.run ^ "/scm/" ^ String.translate (fn #"/" => "_" | c => String.str c) label
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val srcAbs = S.fromRoot relPath
      val rschemeExe = S.fromRoot "bin/rscheme"
      val runevmExe = S.fromRoot "bin/runevm"
      val runevmStkExe = S.fromRoot "bin/runevm-stack"
      val runeoptExe = S.fromRoot "bin/runeopt"

      val interpDir = outDir ^ "/run_interp"
      val () = S.mkdirs interpDir
      val interpOut = outDir ^ "/interp.out"
      val interpErr = outDir ^ "/interp.err"
      val iCode = S.execEnv cleanEnv {
        cmd = [rschemeExe, "--language=" ^ stdFlag, "--ext=srfi", "--no-store", srcAbs],
        dir = SOME interpDir, stdin = "", stdout = interpOut, stderr = interpErr, timeout = 180
      }
      val interpText = S.read interpOut
      val failLs = List.filter (fn l => String.isPrefix "FAIL" l) (S.lines interpText)
    in
      if iCode <> 0 orelse not (null failLs) then
        (fail (label ^ " [ScmInterp]: status " ^ Int.toString iCode ^ ": "
               ^ (if not (null failLs) then String.concatWith " | " failLs else S.firstNonEmpty interpErr));
         NONE)
      else if not engines then
        (S.rmTree outDir; S.say ("PASS " ^ label ^ " (the interpreter)\n"); SOME interpText)
      else
        let
          fun compile (tag : string, extra : string list, outPath : string) : bool =
            let
              val log = outDir ^ "/compile_" ^ tag ^ ".log"
              val code = S.execEnv compileEnv {
                cmd = [rschemeExe, "--language=" ^ stdFlag, "--ext=srfi", "--no-store"] @ extra @ [srcAbs, "-o", outPath],
                dir = NONE, stdin = "", stdout = log, stderr = log, timeout = 600
              }
            in
              if code = 0 then true
              else (fail (label ^ " [compile " ^ tag ^ "]: status " ^ Int.toString code ^ ": " ^ S.firstNonEmpty log); false)
            end

          val regO2 = outDir ^ "/reg_o2.rbc"
          val stkO2 = outDir ^ "/stk_o2.rbc"
          val nativeExe = outDir ^ "/native"
          val okCompile = compile ("reg_o2", ["-O2"], regO2) andalso compile ("stk_o2", ["--target=stack", "-O2"], stkO2)
        in
          if not okCompile then NONE
          else
            let
              val optLog = outDir ^ "/runeopt.log"
              val optCode = S.execEnv compileEnv {
                cmd = [runeoptExe, stkO2, "-o", nativeExe],
                dir = NONE, stdin = "", stdout = optLog, stderr = optLog, timeout = 600
              }
            in
              if optCode <> 0 then
                (fail (label ^ " [runeopt]: status " ^ Int.toString optCode ^ ": " ^ S.firstNonEmpty optLog);
                 NONE)
              else
                let
                  val engines =
                    [("runevm-jit-off", [runevmExe, "--heap-limit", heapLimit, "--jit=off", regO2]),
                     ("runevm-jit-opt", [runevmExe, "--heap-limit", heapLimit, regO2]),
                     ("runevm-tier2-all", [runevmExe, "--heap-limit", heapLimit, "--jit=all", "--jit-tier=2", regO2]),
                     ("runevm-stack", [runevmStkExe, "--heap-limit", heapLimit, stkO2]),
                     ("runeopt-native", [nativeExe])]
                  fun runEng (engName, cmd) =
                    let
                      val engDir = outDir ^ "/run_" ^ engName
                      val () = S.mkdirs engDir
                      val out = outDir ^ "/" ^ engName ^ ".out"
                      val err = outDir ^ "/" ^ engName ^ ".err"
                      val code = S.execEnv cleanEnv {
                        cmd = cmd, dir = SOME engDir, stdin = "", stdout = out, stderr = err, timeout = 120
                      }
                      val got = S.read out
                    in
                      if code <> 0 then
                        SOME (engName ^ " exited " ^ Int.toString code ^ ": " ^ S.firstNonEmpty err)
                      else if got <> interpText then
                        SOME (engName ^ " output mismatch vs ScmInterp (got: " ^ S.firstNonEmpty out ^ ")")
                      else NONE
                    end
                  val errs = List.mapPartial runEng engines
                in
                  case errs of
                    [] => (S.rmTree outDir;
                           S.say ("PASS " ^ label ^ " (" ^ Int.toString (List.length engines + 1) ^ " engines)\n");
                           SOME interpText)
                  | _ => (List.app (fn e => fail (label ^ ": " ^ e)) errs; NONE)
                end
            end
        end
    end

  fun runSrfiSuite (which : string, engines : bool) : unit =
    let val suffix = if engines then "" else "@interp"
    in
      case which of
        "r7rs" => ignore (runSrfiMultiEngineCapture ("scm/srfi/r7rs" ^ suffix, "r7rs-small", "tests/scm/srfi/srfi_all_r7rs.scm", engines))
      | "r6rs" => ignore (runSrfiMultiEngineCapture ("scm/srfi/r6rs" ^ suffix, "r6rs", "tests/scm/srfi/srfi_all_r6rs.scm", engines))
      | _ => fail ("scm/srfi/" ^ which ^ ": unknown SRFI suite")
    end

  fun runSrfiDiffGuile () : unit =
    let
      val label = "scm/srfi/differential"
      val relPath = "tests/scm/srfi/srfi_diff_guile.scm"
    in
      case runSrfiMultiEngineCapture (label ^ "/engines", "r7rs-small", relPath, true) of
        NONE => ()
      | SOME rsText =>
          let
            val outDir = S.run ^ "/scm/srfi_diff_guile"
            val () = S.rmTree outDir
            val () = S.mkdirs outDir
            val guileOut = outDir ^ "/guile.out"
            val guileErr = outDir ^ "/guile.err"
            val cGuile = S.execEnv cleanEnv {
              cmd = ["guile", "--no-auto-compile", "-q", "--r7rs", S.fromRoot relPath],
              dir = NONE, stdin = "", stdout = guileOut, stderr = guileErr, timeout = 60
            }
          in
            if cGuile <> 0 then
              fail (label ^ ": guile --r7rs exited " ^ Int.toString cGuile ^ ": " ^ S.firstNonEmpty guileErr)
            else if S.read guileOut <> rsText then
              fail (label ^ ": guile --r7rs mismatch (see " ^ guileOut ^ ")")
            else
              (S.rmTree outDir; S.say ("PASS " ^ label ^ " (6 rscheme engines == guile --r7rs)\n"))
          end
    end

  fun runSrfiDiffChibi () : unit =
    let
      val label = "scm/srfi/differential-chibi"
      val relPath = "tests/scm/srfi/srfi_diff_chibi.scm"
    in
      case runSrfiMultiEngineCapture (label ^ "/engines", "r7rs-small", relPath, true) of
        NONE => ()
      | SOME rsText =>
          let
            val outDir = S.run ^ "/scm/srfi_diff_chibi"
            val () = S.rmTree outDir
            val () = S.mkdirs outDir
            val chibiOut = outDir ^ "/chibi.out"
            val chibiErr = outDir ^ "/chibi.err"
            val cChibi = S.execEnv cleanEnv {
              cmd = ["chibi-scheme", S.fromRoot relPath],
              dir = NONE, stdin = "", stdout = chibiOut, stderr = chibiErr, timeout = 60
            }
          in
            if cChibi <> 0 then
              fail (label ^ ": chibi-scheme exited " ^ Int.toString cChibi ^ ": " ^ S.firstNonEmpty chibiErr)
            else if S.read chibiOut <> rsText then
              fail (label ^ ": chibi-scheme mismatch (see " ^ chibiOut ^ ")")
            else
              (S.rmTree outDir; S.say ("PASS " ^ label ^ " (6 rscheme engines == chibi-scheme)\n"))
          end
    end

  (* ---- Interactive REPL & Debugger Suites (M26-M28) ---- *)

  val scmReplEmulatorDeps : string list =
    ["src/rscheme/config.sml"]
    @ List.tl compilerMidAndLowerSrcs
    @ ["src/rscheme/options.sml",
       "src/rscheme/iface.sml",
       "src/rscheme/store.sml",
       "src/rscheme/units.sml",
       "src/repl/common/repl_util_sig.sml",
       "src/repl/common/repl_util.sml",
       "src/repl/common/repl_front_sig.sml",
       "src/repl/common/repl_front.sml",
       "src/rscheme/repl/repl_scan.sml",
       "src/rscheme/repl/repl_session.sml",
       "src/rscheme/repl/repl_print.sml",
       "src/rscheme/repl/repl_highlight.sml",
       "src/rscheme/repl/repl_complete.sml",
       "src/rscheme/repl/repl_debug.sml",
       "src/rscheme/repl/repl_commands.sml",
       "src/rscheme/repl/repl_loop.sml"]

  fun runRepl (which : string) : unit =
    case which of
      "emulator" =>
        let
          val cmd =
            ["bin/rune",
             "--library", "collections",
             "--library", "binary",
             "--library", "unicode",
             "--library", "io",
             "--library", "sexpr",
             "--library", "digest",
             "--library", "rational",
             "--library", "math",
             "--library", "random",
             "--library", "terminal",
             "--library", "pretty",
             "--library", "language/scheme",
             "--library", "test/unit"]
            @ scmReplEmulatorDeps
            @ ["tests/scm/repl/repl_emulator.sml"]
        in
          runRbcSuiteWithEnv (cleanEmulatorEnv, "scm/repl/emulator", cmd, 240)
        end
    | "transcript" =>
        runRbcSuite ("scm/repl/transcript",
                     ["bin/rune", "--library", "test/unit", "tests/scm/repl/repl_transcript.sml"],
                     360)
    | "pty" =>
        runRbcSuite ("scm/repl/pty",
                     ["bin/rune", "--library", "test/unit", "--library", "unicode",
                      "--library", "terminal", "tests/scm/repl/repl_pty.sml"],
                     180)
    | _ => fail ("scm/repl/" ^ which ^ ": unknown REPL suite")

  fun command (args : string list) : (unit -> unit) option =
    case args of
      "scm-conformance-audit" :: rest => SOME (fn () => conformanceAudit rest)
    | ["scm-oracle-smoke", which] => SOME (fn () => runOracleSmoke which)
    | ["scm-unit", which] => SOME (fn () => runUnit which)
    | ["scm-abi"] => SOME runSupportAbi
    | ["scm-legacy", std, name] => SOME (fn () => runLegacyMultiEngine (std, name, true, true))
    | ["scm-legacy-o2", std, name] => SOME (fn () => runLegacyMultiEngine (std, name, false, true))
    | ["scm-legacy", "--interp", std, name] => SOME (fn () => runLegacyMultiEngine (std, name, true, false))
    | ["scm-legacy-o2", "--interp", std, name] => SOME (fn () => runLegacyMultiEngine (std, name, false, false))
    | ["scm-legacy-reject", std] => SOME (fn () => runLegacyReject std)
    | ["scm-legacy-io-interp", std] => SOME (fn () => runLegacyIoInterp (std, true))
    | ["scm-legacy-io-interp", "--interp", std] => SOME (fn () => runLegacyIoInterp (std, false))
    | ["scm-legacy-diff"] => SOME runLegacyDiff
    | ["scm-r7rs-core"] => SOME runR7rsCore
    | ["scm-r7rs-libs"] => SOME runR7rsLibs
    | ["scm-r7rs-libs", "--short"] => SOME runR7rsLibsShort
    | ["scm-r7rs-tests"] => SOME runR7rsTests
    | ["scm-r7rs-tests", "--interp"] => SOME runR7rsTestsInterp
    | ["scm-r7rs-reject"] => SOME (fn () => runR7rsReject false)
    | ["scm-r7rs-reject", "--short"] => SOME (fn () => runR7rsReject true)
    | ["scm-r7rs-diff"] => SOME runR7rsDiff
    | ["scm-r7rs-diff-chibi"] => SOME runR7rsDiffChibi
    | ["scm-r6rs-core"] => SOME (fn () => runR6rsCore "rune")
    | ["scm-r6rs-core", "--hosts"] => SOME (fn () => runR6rsCore "hosts")
    | ["scm-r6rs-num-bv-uni"] => SOME (fn () => runR6rsNumBvUni "rune")
    | ["scm-r6rs-num-bv-uni", "--short"] => SOME (fn () => runR6rsNumBvUni "short")
    | ["scm-r6rs-num-bv-uni", "--hosts"] => SOME (fn () => runR6rsNumBvUni "hosts")
    | ["scm-r6rs-io"] => SOME (fn () => runR6rsIo "rune")
    | ["scm-r6rs-io", "--short"] => SOME (fn () => runR6rsIo "short")
    | ["scm-r6rs-io", "--hosts"] => SOME (fn () => runR6rsIo "hosts")
    | ["scm-r6rs-data"] => SOME (fn () => runR6rsData "rune")
    | ["scm-r6rs-data", "--short"] => SOME (fn () => runR6rsData "short")
    | ["scm-r6rs-data", "--hosts"] => SOME (fn () => runR6rsData "hosts")
    | ["scm-r6rs-vm-equiv-num-bv-uni"] => SOME runR6rsVmEquivNumBvUni
    | ["scm-r6rs-vm-equiv-io"] => SOME runR6rsVmEquivIo
    | ["scm-r6rs-vm-equiv-data"] => SOME runR6rsVmEquivData
    | ["scm-r6rs-plt-larceny"] => SOME (fn () => runR6rsPltLarceny true)
    | ["scm-r6rs-plt-larceny", "--interp"] => SOME (fn () => runR6rsPltLarceny false)
    | ["scm-r6rs-reject"] => SOME runR6rsReject
    | ["scm-r6rs-diff"] => SOME runR6rsDiff
    | ["scm-srfi-gating"] => SOME (fn () => runSrfiGating false)
    | ["scm-srfi-gating", "--short"] => SOME (fn () => runSrfiGating true)
    | ["scm-srfi-suite", which] => SOME (fn () => runSrfiSuite (which, true))
    | ["scm-srfi-suite", "--interp", which] => SOME (fn () => runSrfiSuite (which, false))
    | ["scm-srfi-diff-guile"] => SOME runSrfiDiffGuile
    | ["scm-srfi-diff-chibi"] => SOME runSrfiDiffChibi
    | ["scm-repl", which] => SOME (fn () => runRepl which)
    | _ => NONE

  fun tagged (tags : string list) (t : 'a Test.tree) : 'a Test.tree =
    List.foldl (fn (tag, acc) => Test.tag tag acc) t tags

  fun job (path : string, args : string list, memory : int, timeout : int) : Run.command Test.tree =
    Test.needs ["bin/rscheme", "bin/rune", "bin/runevm", "bin/runevm-stack", "bin/runeopt"] (Test.it path
      {program = "/bin/sh",
       args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map S.quote args)],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds (LargeInt.fromInt timeout), cap = 0, cpus = 1,
       memory = memory, pools = [], exclusive = false, after = [], judge = S.failLines})

  (* The suites that compare with other Schemes are host suites: they need
     a system outside Rune, so they run nightly and at a campaign's close,
     tagged host:NAME for each, and never in make check (D6 of
     docs/plans/testing/testing-time.md). *)
  fun hostSuite (hosts : string list) (t : Run.command Test.tree) : Run.command Test.tree =
    Test.requires hosts (tagged ("nightly" :: List.map (fn h => "host:" ^ h) hosts) t)

  (* a suite of make check's; and one whose whole, the compiled engines'
     agreement with the interpreter, is nightly (and the campaign's, the
     testing-time roadmap's M4), its interpreter's run alone, NAME@interp,
     make check's: the whole took 270 to 700 s of CPU (D10) *)
  val check = Test.tag "check"
  fun nightlyOnly t = tagged ["nightly", "campaign-only"] t

  (* the cases of tests/scm/unit/store.sml, a part each (scm/unit/store/CASE):
     whole, its 794 s of CPU of record took 1,085 s of wall under load on
     2026-12-13, past the 1,080 s its run has *)
  val storeCases = ["store-lifecycle", "isolation-and-invalidation", "r7rs-whole-vs-separate",
                    "r6rs-whole-vs-separate", "r6rs-challenger-regressions"]

  (* the suites of IEEE, R4RS and R5RS whose four compiles, runeopt and ten
     engines' runs took a minute of CPU or more under make check's load (60
     to 155 s, 2026-12-12; D10): the interpreter's run in check
     (STD/NAME@interp), the whole nightly. The others took 43 to 60 s, the
     same compiles and runs, each loading the Scheme runtime *)
  val legacyHeavy = ["ieee/io_and_syntax", "ieee/data_types", "r4rs/r4rstest", "r4rs/io_interp", "r5rs/core_r5rs",
                     "r5rs/control_eval_r5rs", "r5rs/r5rstest", "r5rs/diff_legacy", "r5rs/io_interp"]
  fun legacy std (name, args, memory, timeout) =
    if List.exists (fn n => n = std ^ "/" ^ name) legacyHeavy
    then [check (job (name ^ "@interp", hd args :: "--interp" :: tl args, memory, timeout)),
          nightlyOnly (job (name, args, memory, timeout))]
    else [check (job (name, args, memory, timeout))]

  fun tree () : Run.command Test.tree =
    tagged ["test-rscheme", "component:rscheme"]
      (Test.describe "scm"
         (check (Test.tag "quick" (job ("conformance-audit", ["scm-conformance-audit", "--strict"], 128, 60)))
          :: Test.describe "unit"
            (List.map check
            [job ("syntax", ["scm-unit", "syntax"], 512, 120),
             job ("expand", ["scm-unit", "expand"], 512, 120),
             job ("core", ["scm-unit", "core"], 512, 120),
             job ("runtime", ["scm-unit", "runtime"], 512, 180),
             job ("lower", ["scm-unit", "lower"], 1024, 540),
             job ("driver@short", ["scm-unit", "driver@short"], 1024, 600),
             job ("eval_layer@short", ["scm-unit", "eval_layer@short"], 512, 240),
             job ("library_r7rs", ["scm-unit", "library_r7rs"], 512, 240),
             job ("library_r6rs@short", ["scm-unit", "library_r6rs@short"], 512, 240)]
             @ List.map nightlyOnly
                 [job ("driver", ["scm-unit", "driver"], 1024, 660),
                  job ("eval_layer", ["scm-unit", "eval_layer"], 512, 240),
                  Test.describe "store"
                    (List.map (fn c => job (c, ["scm-unit", "store/" ^ c], 1536, 1140)) storeCases),
                  job ("library_r6rs", ["scm-unit", "library_r6rs"], 512, 600)]
             @ List.map (hostSuite ["chezscheme", "plt-r6rs"])
                 [job ("expand_differential", ["scm-unit", "expand_differential"], 512, 120),
                  job ("library_r6rs_differential", ["scm-unit", "library_r6rs_differential"], 512, 600)])
          :: [check (Test.describe "abi" [job ("support-abi", ["scm-abi"], 1024, 300)]),
          Test.describe "ieee"
            (List.concat (List.map (legacy "ieee")
               [("core_forms", ["scm-legacy", "ieee", "core_forms"], 1024, 300),
                ("data_types", ["scm-legacy", "ieee", "data_types"], 1024, 300),
                ("numeric_tower", ["scm-legacy", "ieee", "numeric_tower"], 1024, 300),
                ("io_and_syntax", ["scm-legacy", "ieee", "io_and_syntax"], 1024, 300),
                ("rejections", ["scm-legacy-reject", "ieee"], 512, 180)])),
          Test.describe "r4rs"
            (List.concat (List.map (legacy "r4rs")
               [("core_and_data", ["scm-legacy", "r4rs", "core_and_data"], 1024, 300),
                ("macros_ext", ["scm-legacy", "r4rs-macros", "macros_ext"], 1024, 300),
                ("r4rstest", ["scm-legacy", "r4rs", "r4rstest"], 1024, 300),
                ("io_interp", ["scm-legacy-io-interp", "r4rs"], 1024, 300),
                ("rejections", ["scm-legacy-reject", "r4rs"], 512, 180)])),
          Test.describe "r5rs"
            (List.concat (List.map (legacy "r5rs")
               [("core_r5rs", ["scm-legacy", "r5rs", "core_r5rs"], 1024, 300),
                ("macros_r5rs", ["scm-legacy", "r5rs", "macros_r5rs"], 1024, 300),
                ("control_eval_r5rs", ["scm-legacy-o2", "r5rs", "control_eval_r5rs"], 1024, 300),
                ("r5rstest", ["scm-legacy", "r5rs", "r5rstest"], 1024, 300),
                ("diff_legacy", ["scm-legacy", "r5rs", "diff_legacy"], 1024, 300),
                ("io_interp", ["scm-legacy-io-interp", "r5rs"], 1024, 300),
                ("rejections", ["scm-legacy-reject", "r5rs"], 512, 180)])
             @ [hostSuite ["plt-r5rs", "guile", "chezscheme"]
                  (job ("differential", ["scm-legacy-diff"], 512, 180))])]
          @ [Test.describe "r7rs"
            (List.map check
               [job ("core", ["scm-r7rs-core"], 1024, 300),
                job ("libs@short", ["scm-r7rs-libs", "--short"], 1024, 600),
                job ("r7rs_tests@interp", ["scm-r7rs-tests", "--interp"], 1024, 300),
                job ("rejections@short", ["scm-r7rs-reject", "--short"], 512, 300)]
             @ [hostSuite ["guile"]
                  (job ("differential", ["scm-r7rs-diff"], 1024, 600)),
                hostSuite ["chibi-scheme"]
                  (job ("differential-chibi", ["scm-r7rs-diff-chibi"], 512, 300))]
             @ List.map nightlyOnly
                 [job ("libs", ["scm-r7rs-libs"], 1024, 600),
                  job ("r7rs_tests", ["scm-r7rs-tests"], 1024, 600),
                  job ("rejections", ["scm-r7rs-reject"], 512, 300)]),
          Test.describe "r6rs"
            (List.map check
               [job ("core", ["scm-r6rs-core"], 1024, 540),
                job ("num_bv_uni@short", ["scm-r6rs-num-bv-uni", "--short"], 1024, 540),
                job ("io@short", ["scm-r6rs-io", "--short"], 1024, 540),
                job ("data@short", ["scm-r6rs-data", "--short"], 1024, 540),
                job ("vm_equiv_num_bv_uni", ["scm-r6rs-vm-equiv-num-bv-uni"], 1024, 660),
                job ("vm_equiv_io", ["scm-r6rs-vm-equiv-io"], 1024, 660),
                job ("vm_equiv_data", ["scm-r6rs-vm-equiv-data"], 1024, 660),
                job ("plt_larceny_r6rs@interp", ["scm-r6rs-plt-larceny", "--interp"], 1024, 600)]
             @ List.map (hostSuite ["chezscheme", "plt-r6rs", "guile"])
                 [job ("core_differential", ["scm-r6rs-core", "--hosts"], 1024, 540),
                  job ("io_differential", ["scm-r6rs-io", "--hosts"], 1024, 540),
                  job ("data_differential", ["scm-r6rs-data", "--hosts"], 1024, 540),
                  job ("differential", ["scm-r6rs-diff"], 1024, 1200)]
             @ List.map (hostSuite ["chezscheme", "plt-r6rs"])
                 [job ("rejections", ["scm-r6rs-reject"], 512, 600),
                  job ("num_bv_uni_differential", ["scm-r6rs-num-bv-uni", "--hosts"], 1024, 540)]
             @ List.map nightlyOnly
                 [job ("plt_larceny_r6rs", ["scm-r6rs-plt-larceny"], 1024, 1200),
                  job ("num_bv_uni", ["scm-r6rs-num-bv-uni"], 1024, 540),
                  job ("io", ["scm-r6rs-io"], 1024, 540),
                  job ("data", ["scm-r6rs-data"], 1024, 540)]),
          Test.describe "oracles"
            [Test.describe "smoke"
               [hostSuite ["chezscheme", "plt-r5rs", "plt-r6rs", "guile"]
                  (job ("required", ["scm-oracle-smoke", "required"], 512, 120)),
                hostSuite ["chibi-scheme"]
                  (job ("chibi", ["scm-oracle-smoke", "chibi"], 512, 120))]],
          Test.describe "srfi"
            (List.map check
               [job ("gating@short", ["scm-srfi-gating", "--short"], 512, 420),
                job ("r7rs@interp", ["scm-srfi-suite", "--interp", "r7rs"], 2048, 600),
                job ("r6rs@interp", ["scm-srfi-suite", "--interp", "r6rs"], 2048, 600)]
             @ [hostSuite ["guile"]
                  (job ("differential", ["scm-srfi-diff-guile"], 1536, 900)),
                hostSuite ["chibi-scheme"]
                  (job ("differential-chibi", ["scm-srfi-diff-chibi"], 1536, 900))]
             @ List.map nightlyOnly
                 [job ("gating", ["scm-srfi-gating"], 512, 420),
                  job ("r7rs", ["scm-srfi-suite", "r7rs"], 2048, 900),
                  job ("r6rs", ["scm-srfi-suite", "r6rs"], 2048, 1500)]),
          check
            (Test.describe "repl"
               [job ("emulator", ["scm-repl", "emulator"], 1024, 300),
                job ("transcript", ["scm-repl", "transcript"], 1024, 360),
                Test.requires ["pty"]
                  (job ("pty", ["scm-repl", "pty"], 512, 180))])]))
end
