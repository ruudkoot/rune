(* rlisp test inventory, conformance audit, unit/ABI/REPL runners,
   multi-engine equivalence, and differential oracle suites over lib/test/runner
   (docs/plans/language/lisp.md, M1-M33).

   Runs:
     - cl/conformance-audit: validates tests/cl/conformance.tsv,
       tests/cl/deviations.tsv, and tests/cl/readings.md (26 ANSI CL chapters,
       978 COMMON-LISP symbols, AMOP, and 5 opt-in extensions).
     - cl/unit/*: pkg, syntax, core, expand, runtime, subtypep, lower(@short),
       eval_layer, store(@short).
     - cl/abi/support-abi: frozen support ABI manifest and cross-unit Mid link.
     - cl/{ansi,clos,mop,ext}/*: @interp smoke checks in `check`, exhaustive
       multi-engine equivalence (ClInterp, runevm Tier 0/2/--jit-all/--jit-stress/
       --deopt-stress, -O0/-O2, runevm-stack, runeopt native) in `nightlyOnly`.
     - cl/repl/{emulator,transcript(@short),pty}: interactive REPL & debugger.
     - cl/oracles/*: differential oracle suites vs sbcl, clisp (-ansi), ecl.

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

  fun cleanEmulatorEnv (e : string list) : string list =
    S.setEnv ("TERM", "xterm-256color")
      (S.unsetEnv ["RUNE_BASIC_REPL", "INSIDE_EMACS", "NO_COLOR"] (cleanEnv e))

  fun sanitizeLabel (label : string) : string =
    String.translate (fn #"/" => "_" | #"@" => "_" | c => String.str c) label

  fun normalizeWs (s : string) : string =
    String.concatWith " " (String.tokens Char.isSpace s)

  fun runRbcSuiteFull (envFn : string list -> string list, label : string,
                       compileCmd : string list, vmArgs : string list,
                       runTimeout : int) : unit =
    let
      val outDir = S.run ^ "/cl/" ^ sanitizeLabel label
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
            {cmd = ["bin/runevm", "--heap-limit", heapLimit, rbc] @ vmArgs,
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

  fun runRbcSuiteWithEnv (envFn : string list -> string list, label : string,
                          compileCmd : string list, runTimeout : int) : unit =
    runRbcSuiteFull (envFn, label, compileCmd, [], runTimeout)

  fun runRbcSuite (label : string, compileCmd : string list, runTimeout : int) : unit =
    runRbcSuiteFull (cleanEnv, label, compileCmd, [], runTimeout)

  (* ---- SML compiler & runtime source lists ---- *)

  val pkgSrcs =
    ["lib/language/lisp/pkg/cl_sym_sig.sml",
     "lib/language/lisp/pkg/cl_sym.sml",
     "lib/language/lisp/pkg/cl_package_sig.sml",
     "lib/language/lisp/pkg/cl_package.sml"]

  val syntaxSrcs =
    ["lib/language/lisp/syntax/cl_source_sig.sml",
     "lib/language/lisp/syntax/cl_source.sml",
     "lib/language/lisp/syntax/cl_readtable_sig.sml",
     "lib/language/lisp/syntax/cl_readtable.sml",
     "lib/language/lisp/syntax/cl_reader_sig.sml",
     "lib/language/lisp/syntax/cl_reader.sml",
     "lib/language/lisp/syntax/cl_print_sig.sml",
     "lib/language/lisp/syntax/cl_print.sml"]

  val coreSrcs =
    ["lib/language/lisp/core/cl_core_sig.sml",
     "lib/language/lisp/core/cl_core.sml",
     "lib/language/lisp/core/cl_core_text_sig.sml",
     "lib/language/lisp/core/cl_core_text.sml",
     "lib/language/lisp/core/cl_core_lint_sig.sml",
     "lib/language/lisp/core/cl_core_lint.sml",
     "lib/language/lisp/core/cl_fasl_sig.sml",
     "lib/language/lisp/core/cl_fasl.sml",
     "lib/language/lisp/core/cl_interp_sig.sml",
     "lib/language/lisp/core/cl_interp.sml"]

  val expandSrcs =
    ["lib/language/lisp/expand/cl_lambda_list_sig.sml",
     "lib/language/lisp/expand/cl_lambda_list.sml",
     "lib/language/lisp/expand/cl_expand_sig.sml",
     "lib/language/lisp/expand/cl_expand.sml",
     "lib/language/lisp/expand/cl_expand_lint_sig.sml",
     "lib/language/lisp/expand/cl_expand_lint.sml"]

  val runtimeOnlySrcs =
    ["lib/language/lisp/runtime/cl_val_sig.sml",
     "lib/language/lisp/runtime/cl_val.sml",
     "lib/language/lisp/runtime/cl_num_sig.sml",
     "lib/language/lisp/runtime/cl_num.sml",
     "lib/language/lisp/runtime/cl_equal_sig.sml",
     "lib/language/lisp/runtime/cl_equal.sml",
     "lib/language/lisp/runtime/cl_special_sig.sml",
     "lib/language/lisp/runtime/cl_special.sml",
     "lib/language/lisp/runtime/cl_control_sig.sml",
     "lib/language/lisp/runtime/cl_control.sml",
     "lib/language/lisp/runtime/cl_array_sig.sml",
     "lib/language/lisp/runtime/cl_array.sml",
     "lib/language/lisp/runtime/cl_hashtab_sig.sml",
     "lib/language/lisp/runtime/cl_hashtab.sml",
     "lib/language/lisp/runtime/cl_subtype_sig.sml",
     "lib/language/lisp/runtime/cl_subtype.sml",
     "lib/language/lisp/runtime/cl_clos_rt_sig.sml",
     "lib/language/lisp/runtime/cl_clos_rt.sml",
     "lib/language/lisp/runtime/cl_pathname_sig.sml",
     "lib/language/lisp/runtime/cl_pathname.sml",
     "lib/language/lisp/runtime/cl_stream_sig.sml",
     "lib/language/lisp/runtime/cl_stream.sml",
     "lib/language/lisp/runtime/cl_prims_sig.sml",
     "lib/language/lisp/runtime/cl_prims.sml",
     "lib/language/lisp/runtime/cl_support_sig.sml",
     "lib/language/lisp/runtime/cl_support.sml"]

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
     "lib/language/lisp/lower/cl_support_abi_sig.sml",
     "lib/language/lisp/lower/cl_support_abi.sml",
     "lib/language/lisp/lower/cl_opt_sig.sml",
     "lib/language/lisp/lower/cl_opt.sml",
     "lib/language/lisp/lower/cl_to_mid_sig.sml",
     "lib/language/lisp/lower/cl_to_mid.sml"]

  val clReplEmulatorDeps =
    ["src/rlisp/config.sml"]
    @ List.tl compilerMidAndLowerSrcs
    @ ["src/rlisp/options.sml",
       "src/rlisp/iface.sml",
       "src/rlisp/store.sml",
       "src/rlisp/units.sml",
       "src/repl/common/repl_util_sig.sml",
       "src/repl/common/repl_util.sml",
       "src/repl/common/repl_front_sig.sml",
       "src/repl/common/repl_front.sml",
       "src/rlisp/repl/repl_scan.sml",
       "src/rlisp/repl/repl_session.sml",
       "src/rlisp/repl/repl_highlight.sml",
       "src/rlisp/repl/repl_complete.sml",
       "src/rlisp/repl/repl_print.sml",
       "src/rlisp/repl/repl_debug.sml",
       "src/rlisp/repl/repl_commands.sml",
       "src/rlisp/repl/repl_loop.sml"]

  val lowerEvalCompileBase =
    ["bin/rune", "--units", "--cache-dir", "lib/cache",
     "--library", "language/lisp", "--library", "collections",
     "--library", "binary", "--library", "unicode", "--library", "io",
     "--library", "sexpr", "--library", "digest",
     "--library", "rational", "--library", "math", "--library", "random",
     "--library", "bdd", "--library", "json", "--library", "test/unit"]
    @ compilerMidAndLowerSrcs

  fun runUnit (which : string) : unit =
    case which of
      "pkg" =>
        runRbcSuite ("cl/unit/pkg",
                     ["bin/rune", "--library", "test/unit", "--library", "collections", "--library", "unicode"]
                     @ pkgSrcs @ ["tests/cl/unit/pkg_tests.sml"],
                     120)
    | "syntax" =>
        runRbcSuite ("cl/unit/syntax",
                     ["bin/rune", "--library", "test/unit", "--library", "collections", "--library", "unicode",
                      "--library", "binary", "--library", "rational", "--library", "math"]
                     @ pkgSrcs @ syntaxSrcs @ ["tests/cl/unit/syntax_tests.sml"],
                     120)
    | "core" =>
        runRbcSuite ("cl/unit/core",
                     ["bin/rune", "--library", "test/unit", "--library", "collections", "--library", "unicode",
                      "--library", "io", "--library", "sexpr",
                      "--library", "rational", "--library", "math", "--library", "binary", "--library", "random"]
                     @ pkgSrcs @ syntaxSrcs @ coreSrcs @ ["tests/cl/unit/core_tests.sml"],
                     120)
    | "expand" =>
        runRbcSuite ("cl/unit/expand",
                     ["bin/rune", "--library", "test/unit", "--library", "collections", "--library", "unicode",
                      "--library", "io", "--library", "sexpr",
                      "--library", "rational", "--library", "math", "--library", "binary", "--library", "random"]
                     @ pkgSrcs @ syntaxSrcs @ coreSrcs @ expandSrcs @ ["tests/cl/unit/expand_tests.sml"],
                     120)
    | "runtime" =>
        runRbcSuite ("cl/unit/runtime",
                     ["bin/rune", "--library", "test/unit", "--library", "collections", "--library", "binary",
                      "--library", "unicode", "--library", "digest", "--library", "rational",
                      "--library", "math", "--library", "random", "--library", "bdd"]
                     @ pkgSrcs @ runtimeOnlySrcs @ ["tests/cl/unit/runtime_tests.sml"],
                     180)
    | "subtypep" =>
        runRbcSuite ("cl/unit/subtypep",
                     ["bin/rune", "--library", "test/unit", "--library", "language/lisp",
                      "--library", "collections", "--library", "binary", "--library", "unicode",
                      "--library", "digest", "--library", "rational", "--library", "math",
                      "--library", "random", "--library", "bdd",
                      "tests/cl/unit/subtypep_tests.sml"],
                     180)
    | "lower@short" =>
        runRbcSuiteFull (cleanEnv, "cl/unit/lower@short",
                         lowerEvalCompileBase @ ["tests/cl/unit/lower_tests.sml"],
                         ["--filter", "cl-opt"],
                         180)
    | "lower" =>
        runRbcSuite ("cl/unit/lower",
                     lowerEvalCompileBase @ ["tests/cl/unit/lower_tests.sml"],
                     600)
    | "eval_layer" =>
        runRbcSuite ("cl/unit/eval_layer",
                     lowerEvalCompileBase @ ["tests/cl/unit/eval_layer_tests.sml"],
                     2400)
    | "store@short" =>
        runRbcSuiteFull (cleanEnv, "cl/unit/store@short",
                         ["bin/rune", "--library", "test/unit", "--library", "collections", "--library", "json",
                          "tests/cl/unit/store_tests.sml"],
                         ["--short"],
                         300)
    | "store" =>
        runRbcSuite ("cl/unit/store",
                     ["bin/rune", "--library", "test/unit", "--library", "collections", "--library", "json",
                      "tests/cl/unit/store_tests.sml"],
                     2400)
    | _ => fail ("cl/unit/" ^ which ^ ": unknown unit suite")

  fun runAbi () : unit =
    runRbcSuite ("cl/abi/support-abi",
                 ["bin/rune", "--build", "tests/cl/abi/support_abi.build"],
                 300)

  fun runRepl (args : string list) : unit =
    let
      val emuCmd =
        ["bin/rune", "--units", "--cache-dir", "lib/cache",
         "--library", "collections", "--library", "binary",
         "--library", "unicode", "--library", "io", "--library", "sexpr", "--library", "digest",
         "--library", "rational", "--library", "math",
         "--library", "bdd", "--library", "random",
         "--library", "json", "--library", "terminal",
         "--library", "pretty", "--library", "language/lisp",
         "--library", "test/unit"]
        @ clReplEmulatorDeps @ ["tests/cl/repl/repl_emulator.sml"]
    in
      case args of
        ["emulator", "--short"] =>
          runRbcSuiteFull (cleanEmulatorEnv, "cl/repl/emulator@short", emuCmd,
                           ["--filter", "repl-scan-completeness | repl-highlight-spans | repl-complete-and-hints | headless-lineedit-emulator-and-typeahead"],
                           300)
      | ["emulator"] =>
          runRbcSuiteWithEnv (cleanEmulatorEnv, "cl/repl/emulator", emuCmd, 300)
      | ["transcript", "--short"] =>
        runRbcSuiteFull (cleanEnv, "cl/repl/transcript@short",
                         ["bin/rune", "--library", "test/unit", "tests/cl/repl/repl_transcript.sml"],
                         ["--filter", "core-commands-and-debugger"],
                         300)
    | ["transcript"] =>
        runRbcSuite ("cl/repl/transcript",
                     ["bin/rune", "--library", "test/unit", "tests/cl/repl/repl_transcript.sml"],
                     420)
    | ["pty"] =>
        runRbcSuite ("cl/repl/pty",
                     ["bin/rune", "--library", "test/unit", "--library", "unicode", "--library", "terminal",
                      "tests/cl/repl/repl_pty.sml"],
                     180)
      | _ => fail ("cl/repl: unknown suite arguments")
    end

  (* ---- Lisp suite runners (@interp and full multi-engine equivalence) ---- *)

  fun suiteFlags (cat : string, name : string) : string list =
    case cat of
      "ansi" => ["--language=ansi"]
    | "clos" => ["--language=ansi"]
    | "mop" => ["--ext=mop"]
    | "ext" =>
        (case name of
           "gray_streams" => ["--ext=gray-streams"]
         | "pln" => ["--ext=pln"]
         | "extensible_sequences" => ["--ext=extensible-sequences"]
         | "os" => ["--ext=os"]
         | _ => ["--extensions=modern"])
    | _ => []

  fun checkLispOut (label : string, code : int, outFile : string) : bool =
    let
      val ls = S.lines (S.read outFile)
      val failLs = List.filter (fn l => String.isPrefix "FAIL" l) ls
    in
      code = 0 andalso null failLs
    end

  fun runLispInterp (cat : string, name : string) : unit =
    let
      val label = "cl/" ^ cat ^ "/" ^ name ^ "@interp"
      val file = "tests/cl/" ^ cat ^ "/" ^ name ^ ".lisp"
      val outDir = S.run ^ "/cl/" ^ sanitizeLabel label
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val out = outDir ^ "/interp.out"
      val flags = suiteFlags (cat, name)
      val rCode = S.execEnv cleanEnv
        {cmd = ["bin/rlisp"] @ flags @ [file], dir = NONE, stdin = "", stdout = out, stderr = out, timeout = 540}
    in
      if checkLispOut (label, rCode, out) then
        S.say ("PASS " ^ label ^ "\n")
      else
        fail (label ^ ": ClInterp failed (status " ^ Int.toString rCode ^ "): " ^ S.firstNonEmpty out ^ " (see " ^ out ^ ")")
    end

  fun runLispEquiv (cat : string, name : string) : unit =
    let
      val label = "cl/" ^ cat ^ "/" ^ name
      val file = "tests/cl/" ^ cat ^ "/" ^ name ^ ".lisp"
      val outDir = S.run ^ "/cl/" ^ sanitizeLabel label
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val flags = suiteFlags (cat, name)
      val storeDir = outDir ^ "/store"
      val interpOut = outDir ^ "/interp.out"
      val iCode = S.execEnv cleanEnv
        {cmd = ["bin/rlisp"] @ flags @ [file], dir = NONE, stdin = "", stdout = interpOut, stderr = interpOut, timeout = 540}
    in
      if not (checkLispOut (label ^ "@interp", iCode, interpOut)) then
        fail (label ^ ": ClInterp failed (status " ^ Int.toString iCode ^ "): " ^ S.firstNonEmpty interpOut)
      else
        let
          val refText = S.read interpOut
          val regRbc = outDir ^ "/reg_O1.rbc"
          val regO0Rbc = outDir ^ "/reg_O0.rbc"
          val regO2Rbc = outDir ^ "/reg_O2.rbc"
          val stkRbc = outDir ^ "/stk_O1.rbc"
          val nativeExe = outDir ^ "/native_O1.exe"
          val cerr = outDir ^ "/compile.log"
          val errors : string list ref = ref []
          fun noteErr msg = errors := msg :: !errors

          fun compileAndCheck (tag : string, extra : string list, outRbc : string) : bool =
            let
              val cCode = S.execEnv compileEnv
                {cmd = ["bin/rlisp"] @ flags @ ["--store", storeDir] @ extra @ [file, "-o", outRbc],
                 dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 420}
            in
              if cCode = 0 then true
              else (noteErr (tag ^ " compile failed (" ^ Int.toString cCode ^ "): " ^ S.firstNonEmpty cerr); false)
            end

          fun runAndMatch (tag : string, cmd : string list) : unit =
            let
              val outF = outDir ^ "/" ^ sanitizeLabel tag ^ ".out"
              val code = S.execEnv cleanEnv
                {cmd = cmd, dir = NONE, stdin = "", stdout = outF, stderr = outF, timeout = 480}
            in
              if code <> 0 then
                noteErr (tag ^ " exited " ^ Int.toString code ^ ": " ^ S.firstNonEmpty outF)
              else if S.read outF <> refText then
                noteErr (tag ^ " output diverged from ClInterp (see " ^ outF ^ ")")
              else ()
            end
        in
          if compileAndCheck ("reg-O1", [], regRbc) then
            (runAndMatch ("runevm-default", ["bin/runevm", "--heap-limit", heapLimit, regRbc]);
             runAndMatch ("runevm-jit-off", ["bin/runevm", "--heap-limit", heapLimit, "--jit=off", regRbc]);
             runAndMatch ("runevm-jit-all-t2", ["bin/runevm", "--heap-limit", heapLimit, "--jit=all", "--jit-tier=2", regRbc]);
             runAndMatch ("runevm-jit-stress", ["bin/runevm", "--heap-limit", heapLimit, "--jit-stress=1", regRbc]);
             runAndMatch ("runevm-deopt-stress", ["bin/runevm", "--heap-limit", heapLimit, "--deopt-stress=1", regRbc]))
          else ();
          if compileAndCheck ("reg-O0", ["-O0"], regO0Rbc) then
            runAndMatch ("runevm-O0", ["bin/runevm", "--heap-limit", heapLimit, regO0Rbc])
          else ();
          if compileAndCheck ("reg-O2", ["-O2"], regO2Rbc) then
            runAndMatch ("runevm-O2", ["bin/runevm", "--heap-limit", heapLimit, regO2Rbc])
          else ();
          if compileAndCheck ("stack-O1", ["--target=stack"], stkRbc) then
            (runAndMatch ("runevm-stack", ["bin/runevm-stack", "--heap-limit", heapLimit, stkRbc]);
             let
               val oCode = S.execEnv compileEnv
                 {cmd = ["bin/runeopt", stkRbc, "-o", nativeExe],
                  dir = NONE, stdin = "", stdout = cerr, stderr = cerr, timeout = 480}
             in
               if oCode = 0 then
                 runAndMatch ("runeopt-native", [nativeExe])
               else
                 noteErr ("runeopt compile failed (" ^ Int.toString oCode ^ "): " ^ S.firstNonEmpty cerr)
             end)
          else ();
          case List.rev (!errors) of
            [] => S.say ("PASS " ^ label ^ " (9 engines agree)\n")
          | errs => List.app (fn e => fail (label ^ ": " ^ e)) errs
        end
    end

  (* ---- Differential Oracle Suites ---- *)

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

  (* Differential suites whose stdout (modulo whitespace/line-wrapping) agrees
     identically across rlisp, sbcl 2.2.9, and clisp 2.49.93 -ansi. *)
  val exactOracleSuites =
    [("ansi", "ch01_02_syntax"),
     ("ansi", "ch05_control"),
     ("ansi", "ch05_setf"),
     ("ansi", "ch06_loop"),
     ("ansi", "ch13_chars"),
     ("ansi", "ch15_arrays"),
     ("ansi", "ch17_sequences"),
     ("ansi", "ch18_hashtables"),
     ("ansi", "ch23_reader"),
     ("clos", "ch08_defstruct"),
     ("clos", "clos_part1"),
     ("clos", "clos_part2")]

  (* Additional ANSI suites where sbcl & clisp both exit 0 (minor reading
     differences on implementation-defined values per R1-R10). *)
  val exitZeroOracleSuites =
    [("ansi", "ch03_eval"),
     ("ansi", "ch04_types"),
     ("ansi", "ch10_symbols"),
     ("ansi", "ch11_packages"),
     ("ansi", "ch12_numbers"),
     ("ansi", "ch14_conses"),
     ("ansi", "ch16_strings"),
     ("ansi", "ch19_pathnames"),
     ("ansi", "ch20_files"),
     ("ansi", "ch21_streams"),
     ("ansi", "ch22_format"),
     ("ansi", "ch22_pprint")]

  fun runOracleDiffAnsi () : unit =
    let
      val outDir = S.run ^ "/cl/oracles_diff_ansi"
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val errors : string list ref = ref []
      fun checkOne (exact : bool) (cat, name) =
        let
          val file = "tests/cl/" ^ cat ^ "/" ^ name ^ ".lisp"
          val tag = cat ^ "_" ^ name
          val rOut = outDir ^ "/" ^ tag ^ ".rlisp.out"
          val sOut = outDir ^ "/" ^ tag ^ ".sbcl.out"
          val cOut = outDir ^ "/" ^ tag ^ ".clisp.out"
          val errF = outDir ^ "/" ^ tag ^ ".err"
          val rc = S.execEnv cleanEnv
            {cmd = ["bin/rlisp", "--language=ansi", file], dir = NONE, stdin = "", stdout = rOut, stderr = errF, timeout = 120}
          val sc = S.exec
            {cmd = ["sbcl", "--noinform", "--non-interactive", "--load", file], dir = NONE, stdin = "", stdout = sOut, stderr = errF, timeout = 60}
          val cc = S.exec
            {cmd = ["clisp", "-ansi", "-q", "-norc", file], dir = NONE, stdin = "", stdout = cOut, stderr = errF, timeout = 60}
        in
          if rc <> 0 orelse sc <> 0 orelse cc <> 0 then
            errors := (cat ^ "/" ^ name ^ ": exit codes rlisp=" ^ Int.toString rc
                       ^ " sbcl=" ^ Int.toString sc ^ " clisp=" ^ Int.toString cc) :: !errors
          else if exact then
            let
              val rn = normalizeWs (S.read rOut)
              val sn = normalizeWs (S.read sOut)
              val cn = normalizeWs (S.read cOut)
            in
              if rn = sn andalso rn = cn then ()
              else errors := (cat ^ "/" ^ name ^ ": normalized output mismatch across rlisp/sbcl/clisp") :: !errors
            end
          else ()
        end
    in
      List.app (checkOne true) exactOracleSuites;
      List.app (checkOne false) exitZeroOracleSuites;
      case List.rev (!errors) of
        [] => S.say ("PASS cl/oracles/differential/ansi ("
                     ^ Int.toString (List.length exactOracleSuites + List.length exitZeroOracleSuites)
                     ^ " suites)\n")
      | errs => List.app (fn e => fail ("cl/oracles/differential/ansi: " ^ e)) errs
    end

  fun runOracleDiffEcl () : unit =
    let
      val outDir = S.run ^ "/cl/oracles_diff_ecl"
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val errors : string list ref = ref []
      val eclSuites =
        [("ansi", "ch01_02_syntax"),
         ("ansi", "ch05_control"),
         ("ansi", "ch05_setf"),
         ("ansi", "ch13_chars"),
         ("ansi", "ch18_hashtables"),
         ("ansi", "ch23_reader"),
         ("clos", "clos_part1")]
      fun checkOne (cat, name) =
        let
          val file = "tests/cl/" ^ cat ^ "/" ^ name ^ ".lisp"
          val tag = cat ^ "_" ^ name
          val rOut = outDir ^ "/" ^ tag ^ ".rlisp.out"
          val eOut = outDir ^ "/" ^ tag ^ ".ecl.out"
          val errF = outDir ^ "/" ^ tag ^ ".err"
          val rc = S.execEnv cleanEnv
            {cmd = ["bin/rlisp", "--language=ansi", file], dir = NONE, stdin = "", stdout = rOut, stderr = errF, timeout = 120}
          val ec = S.exec
            {cmd = ["ecl", "-norc", "-shell", file], dir = NONE, stdin = "", stdout = eOut, stderr = errF, timeout = 60}
        in
          if rc <> 0 orelse ec <> 0 then
            errors := (cat ^ "/" ^ name ^ ": exit codes rlisp=" ^ Int.toString rc ^ " ecl=" ^ Int.toString ec) :: !errors
          else if normalizeWs (S.read rOut) <> normalizeWs (S.read eOut) then
            errors := (cat ^ "/" ^ name ^ ": output mismatch vs ecl") :: !errors
          else ()
        end
    in
      List.app checkOne eclSuites;
      case List.rev (!errors) of
        [] => S.say ("PASS cl/oracles/differential/ecl (" ^ Int.toString (List.length eclSuites) ^ " suites)\n")
      | errs => List.app (fn e => fail ("cl/oracles/differential/ecl: " ^ e)) errs
    end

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

  fun runOracleDiffOne (exact : bool, cat : string, name : string) : unit =
    let
      val outDir = S.run ^ "/cl/oracles_diff_" ^ cat ^ "_" ^ name
      val () = S.rmTree outDir
      val () = S.mkdirs outDir
      val file = "tests/cl/" ^ cat ^ "/" ^ name ^ ".lisp"
      val rOut = outDir ^ "/rlisp.out"
      val sOut = outDir ^ "/sbcl.out"
      val cOut = outDir ^ "/clisp.out"
      val errF = outDir ^ "/err.log"
      val rc = S.execEnv cleanEnv
        {cmd = ["bin/rlisp", "--language=ansi", file], dir = NONE, stdin = "", stdout = rOut, stderr = errF, timeout = 120}
      val sc = S.exec
        {cmd = ["sbcl", "--noinform", "--non-interactive", "--load", file], dir = NONE, stdin = "", stdout = sOut, stderr = errF, timeout = 60}
      val cc = S.exec
        {cmd = ["clisp", "-ansi", "-q", "-norc", file], dir = NONE, stdin = "", stdout = cOut, stderr = errF, timeout = 60}
    in
      if rc <> 0 orelse sc <> 0 orelse cc <> 0 then
        fail ("cl/oracles/differential/ansi/" ^ name ^ ": exit codes rlisp=" ^ Int.toString rc
              ^ " sbcl=" ^ Int.toString sc ^ " clisp=" ^ Int.toString cc)
      else if exact then
        let
          val rn = normalizeWs (S.read rOut)
          val sn = normalizeWs (S.read sOut)
          val cn = normalizeWs (S.read cOut)
        in
          if rn = sn andalso rn = cn then
            S.say ("PASS cl/oracles/differential/ansi/" ^ name ^ " (exact)\n")
          else
            fail ("cl/oracles/differential/ansi/" ^ name ^ ": normalized output mismatch across rlisp/sbcl/clisp")
        end
      else
        S.say ("PASS cl/oracles/differential/ansi/" ^ name ^ " (exit-0)\n")
    end

  fun command (args : string list) : (unit -> unit) option =
    case args of
      "cl-conformance-audit" :: rest => SOME (fn () => conformanceAudit rest)
    | ["cl-unit", "store", "--short"] => SOME (fn () => runUnit "store@short")
    | ["cl-unit", which] => SOME (fn () => runUnit which)
    | ["cl-abi"] => SOME runAbi
    | "cl-repl" :: rest => SOME (fn () => runRepl rest)
    | ["cl-lisp-interp", cat, name] => SOME (fn () => runLispInterp (cat, name))
    | ["cl-lisp-equiv", cat, name] => SOME (fn () => runLispEquiv (cat, name))
    | ["cl-oracle-smoke", which] => SOME (fn () => runOracleSmoke which)
    | ["cl-oracle-diff", "ansi"] => SOME runOracleDiffAnsi
    | ["cl-oracle-diff", "ansi-exact", cat, name] => SOME (fn () => runOracleDiffOne (true, cat, name))
    | ["cl-oracle-diff", "ansi-compat", cat, name] => SOME (fn () => runOracleDiffOne (false, cat, name))
    | ["cl-oracle-diff", "ecl"] => SOME runOracleDiffEcl
    | _ => NONE

  fun tagged (tags : string list) (t : 'a Test.tree) : 'a Test.tree =
    List.foldl (fn (tag, acc) => Test.tag tag acc) t tags

  fun rawJob (reqs : string list, path : string, args : string list, memory : int, timeout : int) : Run.command Test.tree =
    Test.needs reqs (Test.it path
      {program = "/bin/sh",
       args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map S.quote args)],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds (LargeInt.fromInt timeout), cap = 0, cpus = 1,
       memory = memory, pools = [], exclusive = false, after = [], judge = S.failLines})

  fun job (path : string, args : string list, memory : int, timeout : int) : Run.command Test.tree =
    rawJob (["bin/rlisp", "bin/rune", "bin/runevm", "bin/runevm-stack", "bin/runeopt"], path, args, memory, timeout)

  fun oracleJob (path : string, args : string list, memory : int, timeout : int) : Run.command Test.tree =
    rawJob (["bin/rune", "bin/runevm"], path, args, memory, timeout)

  val check = Test.tag "check"
  fun nightlyOnly t = tagged ["nightly", "campaign-only"] t

  fun hostSuite (hosts : string list) (t : Run.command Test.tree) : Run.command Test.tree =
    Test.requires hosts (tagged ("nightly" :: List.map (fn h => "host:" ^ h) hosts) t)

  val ansiSuites =
    ["strict_ansi", "ch01_02_syntax", "ch03_eval", "ch04_types", "ch05_control",
     "ch05_setf", "ch06_loop", "ch09_conditions", "ch10_symbols", "ch11_packages",
     "ch12_numbers", "ch13_chars", "ch14_conses", "ch15_arrays", "ch16_strings",
     "ch17_sequences", "ch18_hashtables", "ch19_pathnames", "ch20_files",
     "ch21_streams", "ch22_format", "ch22_pprint", "ch23_reader", "ch24_25_env"]

  val closSuites = ["ch08_defstruct", "clos_part1", "clos_part2"]
  val mopSuites = ["amop_metaobjects", "amop_slots", "amop_dispatch"]
  val extSuites = ["gray_streams", "pln", "extensible_sequences", "os", "modern"]

  val heavyInterpSuites =
    ["ch04_types", "ch05_control", "ch05_setf", "ch06_loop", "ch08_defstruct",
     "ch09_conditions", "ch12_numbers", "ch13_chars", "ch14_conses", "ch18_hashtables",
     "ch19_pathnames", "ch21_streams", "ch22_format", "ch22_pprint",
     "ch24_25_env", "clos_part1", "clos_part2",
     "amop_metaobjects", "amop_slots", "amop_dispatch",
     "gray_streams", "extensible_sequences", "os", "modern"]

  fun isHeavyInterp (name : string) : bool =
    List.exists (fn s => s = name) heavyInterpSuites

  fun lispPair (cat : string) (name : string) : Run.command Test.tree list =
    let
      val heavy = isHeavyInterp name
      val interpJob = job (name ^ "@interp", ["cl-lisp-interp", cat, name], 1024, if heavy then 600 else 300)
      val interpTree =
        if heavy then
          nightlyOnly interpJob
        else
          check (Test.tag "slow:cl-interp-stdlib-boot" interpJob)
    in
      [interpTree,
       nightlyOnly (job (name, ["cl-lisp-equiv", cat, name], 1024, 2400))]
    end

  fun tree () : Run.command Test.tree =
    tagged ["test-rlisp", "component:rlisp"]
      (Test.describe "cl"
         [check (Test.tag "quick" (job ("conformance-audit", ["cl-conformance-audit", "--strict"], 128, 60))),
          Test.describe "unit"
            [check (job ("pkg", ["cl-unit", "pkg"], 512, 120)),
             check (job ("syntax", ["cl-unit", "syntax"], 512, 120)),
             check (Test.tag "slow:cl-unit-compile" (job ("core", ["cl-unit", "core"], 512, 120))),
             check (Test.tag "slow:cl-unit-compile" (job ("expand", ["cl-unit", "expand"], 512, 120))),
             check (Test.tag "slow:cl-unit-compile" (job ("runtime", ["cl-unit", "runtime"], 512, 180))),
             check (Test.tag "slow:cl-unit-compile" (job ("subtypep", ["cl-unit", "subtypep"], 512, 180))),
             check (Test.tag "slow:units-lower-compile"
                      (job ("lower@short", ["cl-unit", "lower@short"], 1024, 180))),
             nightlyOnly (job ("lower", ["cl-unit", "lower"], 1024, 600)),
             nightlyOnly (job ("eval_layer", ["cl-unit", "eval_layer"], 1024, 2400)),
             check (Test.tag "slow:cold-store-e7"
                      (job ("store@short", ["cl-unit", "store", "--short"], 1024, 300))),
             nightlyOnly (job ("store", ["cl-unit", "store"], 1024, 2400))],
          Test.describe "abi"
            [check (Test.tag "slow:support-abi-cross-unit"
                      (job ("support-abi", ["cl-abi"], 768, 300)))],
          Test.describe "ansi" (List.concat (List.map (lispPair "ansi") ansiSuites)),
          Test.describe "clos" (List.concat (List.map (lispPair "clos") closSuites)),
          Test.describe "mop" (List.concat (List.map (lispPair "mop") mopSuites)),
          Test.describe "ext" (List.concat (List.map (lispPair "ext") extSuites)),
          Components.tag ["terminal"]
            (Test.describe "repl"
               [check (Test.tag "slow:repl-stdlib-boot"
                         (job ("emulator@short", ["cl-repl", "emulator", "--short"], 1024, 300))),
                nightlyOnly (job ("emulator", ["cl-repl", "emulator"], 1024, 300)),
                nightlyOnly (job ("transcript@short", ["cl-repl", "transcript", "--short"], 1024, 300)),
                nightlyOnly (job ("transcript", ["cl-repl", "transcript"], 1024, 420)),
                Test.requires ["pty"]
                  (check (Test.tag "slow:repl-stdlib-boot"
                            (job ("pty", ["cl-repl", "pty"], 512, 180))))]),
          Test.describe "oracles"
            [Test.describe "smoke"
               [hostSuite ["sbcl", "clisp"]
                  (oracleJob ("required", ["cl-oracle-smoke", "required"], 512, 120)),
                hostSuite ["ecl"]
                  (oracleJob ("ecl", ["cl-oracle-smoke", "ecl"], 512, 120))],
             Test.describe "differential"
               [Test.describe "ansi"
                  (List.map (fn (cat, nm) =>
                     hostSuite ["sbcl", "clisp"]
                       (job (nm, ["cl-oracle-diff", "ansi-exact", cat, nm], 1024, 300)))
                     exactOracleSuites
                   @ List.map (fn (cat, nm) =>
                     hostSuite ["sbcl", "clisp"]
                       (job (nm, ["cl-oracle-diff", "ansi-compat", cat, nm], 1024, 300)))
                     exitZeroOracleSuites),
                hostSuite ["ecl"]
                  (job ("ecl", ["cl-oracle-diff", "ecl"], 1024, 600))]]])
end
