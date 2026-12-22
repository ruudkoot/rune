(* libraries: test/unit *)
(* ISO/IEC 13211-1..4 Conformance & Multi-Engine Differential Test Suite
   (Milestone M16 / Gate G3).

   Covers every normative area of tests/pl/conformance.tsv:
     - Clause 6: Syntax, Lexer, Operators, Escapes + Part 4 Unicode (WD TS 13211-4)
     - Clause 7: Execution Model, Control, Cut Scoping, Catch/Throw, Directives, LUV, Flags, Errors
     - Clause 8: All ISO Built-in Predicates (8.2-8.17)
     - Clause 9: Arithmetic & Bitwise Functors + Exact ISO Evaluation Errors
     - Part 2:   ISO/IEC 13211-2:2000 Modules (--modules=iso default)
     - Part 3:   ISO/IEC TS 13211-3:2025 Definite Clause Grammars (DCGs)
     - Multi-Engine Equivalence: WamInterp, runevm (Tiers 0/1/2), runevm-stack,
       -O0 vs -O1 vs -O2, native x86-64 (`--native`)
     - Differential Oracles: /usr/bin/swipl (double_quotes=codes) & /usr/bin/gprolog

   All VM runs enforce --heap-limit 536870912 and strict timeouts, with full
   cleanup of temporary scratch files. *)
structure IsoConformanceTest =
struct
  val check = Expect.that
  val heapLimit = "536870912"

  fun fileExists (p : string) : bool =
    (OS.FileSys.access (p, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun readFile (p : string) : string =
    let val ins = TextIO.openIn p in
      TextIO.inputAll ins before TextIO.closeIn ins
    end

  fun writeFile (p : string, content : string) : unit =
    let val outs = TextIO.openOut p in
      TextIO.output (outs, content);
      TextIO.closeOut outs
    end

  fun writeBytes (p : string, bytes : int list) : unit =
    let
      val outs = BinIO.openOut p
      val vec = Word8Vector.fromList (List.map Word8.fromInt bytes)
    in
      BinIO.output (outs, vec);
      BinIO.closeOut outs
    end

  fun shellQuote (s : string) : string =
    let
      fun esc #"'" = "'\\''"
        | esc c = String.str c
    in
      "'" ^ String.translate esc s ^ "'"
    end

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun left i = if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso isWs (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if j <= i then "" else String.substring (s, i, j - i)
    end

  fun contains (hay : string, needle : string) : bool =
    let
      val nh = String.size hay
      val nn = String.size needle
      fun go i =
        if i + nn > nh then false
        else if String.substring (hay, i, nn) = needle then true
        else go (i + 1)
    in
      nn = 0 orelse go 0
    end

  fun mkTempDir (tag : string) : string =
    let
      val base = OS.FileSys.tmpName () ^ "." ^ tag
      val () = (OS.FileSys.remove base) handle OS.SysErr _ => ()
      val () = OS.FileSys.mkDir base
    in
      base
    end

  fun rmTree (dir : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ shellQuote dir))

  fun cleanIsoScratch () : unit =
    ignore (OS.Process.system "rm -f /tmp/rprolog_iso_*.tmp /tmp/rprolog_iso_syn_tmp.pl")

  fun splitLines (s : string) : string list =
    String.fields (fn c => c = #"\n") s

  fun extractBetween (text : string, startMarker : string, endMarker : string) : string option =
    let
      val lines = splitLines text
      fun findStart [] = NONE
        | findStart (l :: ls) =
            if trim l = startMarker then collect (ls, [startMarker])
            else findStart ls
      and collect ([], _) = NONE
        | collect (l :: ls, acc) =
            let val tl = trim l in
              if tl = endMarker then
                SOME (String.concatWith "\n" (List.rev (endMarker :: acc)) ^ "\n")
              else
                collect (ls, l :: acc)
            end
    in
      findStart lines
    end

  type run_result = {code : int, ok : bool, stdout : string, stderr : string}

  fun runCmd (cmd : string, dir : string, timeoutSec : int) : run_result =
    let
      val outF = OS.Path.joinDirFile {dir = dir, file = "stdout.txt"}
      val errF = OS.Path.joinDirFile {dir = dir, file = "stderr.txt"}
      val rcF = OS.Path.joinDirFile {dir = dir, file = "rc.txt"}
      val full =
        "timeout " ^ Int.toString timeoutSec ^ " " ^ cmd ^
        " < /dev/null > " ^ shellQuote outF ^
        " 2> " ^ shellQuote errF ^
        "; printf '%d' \"$?\" > " ^ shellQuote rcF
      val _ = OS.Process.system full
      val outS = if fileExists outF then readFile outF else ""
      val errS = if fileExists errF then readFile errF else ""
      val rcS = if fileExists rcF then trim (readFile rcF) else "1"
      val code = Option.getOpt (Int.fromString rcS, 1)
    in
      {code = code, ok = code = 0, stdout = outS, stderr = errS}
    end

  fun rprologBaseArgs () : string list =
    ["bin/runevm", "--heap-limit", heapLimit, "bin/rprolog.rbc",
     "--share", "share/rprolog",
     "--support", "bin/rprolog.support.layer",
     "--snapshot", "bin/rprolog.layer",
     "--no-store"]

  fun runRprolog (dir : string, args : string list) : run_result =
    let
      val cmd = String.concatWith " " (List.map shellQuote (rprologBaseArgs () @ args))
    in
      runCmd (cmd, dir, 30)
    end

  fun runRprologStandalone (dir : string, args : string list) : run_result =
    let
      val base = ["bin/runevm", "--heap-limit", heapLimit, "bin/rprolog.rbc",
                  "--no-store", "--standalone"]
      val cmd = String.concatWith " " (List.map shellQuote (base @ args))
    in
      runCmd (cmd, dir, 30)
    end

  fun runRbc (dir : string, vmFlags : string list, rbcPath : string) : run_result =
    let
      val all = ["bin/runevm", "--heap-limit", heapLimit] @ vmFlags @ [rbcPath]
      val cmd = String.concatWith " " (List.map shellQuote all)
    in
      runCmd (cmd, dir, 30)
    end

  fun runRbcStack (dir : string, rbcPath : string) : run_result =
    let
      val all = ["bin/runevm-stack", "--heap-limit", heapLimit, rbcPath]
      val cmd = String.concatWith " " (List.map shellQuote all)
    in
      runCmd (cmd, dir, 30)
    end

  (* a native executable that rprolog made (`--native -o PROG`) *)
  fun runNative (dir : string, exe : string) : run_result =
    runCmd ("env RUNEVM_OPTIONS=" ^ shellQuote ("--heap-limit " ^ heapLimit) ^ " " ^ shellQuote exe, dir, 30)

  (* Parse PASS/FAIL lines emitted by thematic ISO .pl test files and record
     an Expect.that check for every individual ISO test case. *)
  fun checkSuiteLines (engineTag : string, stdout : string) : int =
    let
      fun step (line, n) =
        let val s = trim line in
          if String.isPrefix "PASS " s then
            let val id = String.extract (s, 5, NONE) in
              check (engineTag ^ ":" ^ id, true);
              n + 1
            end
          else if String.isPrefix "FAIL " s then
            let val rest = String.extract (s, 5, NONE) in
              check (engineTag ^ ":" ^ rest, false);
              n + 1
            end
          else
            n
        end
    in
      List.foldl step 0 (splitLines stdout)
    end

  (* Run a thematic ISO .pl suite on BOTH WamInterp and compiled .rbc,
     plus optional extra JIT tier checks on the compiled .rbc. *)
  fun runThematicSuite (suiteName : string, plPath : string, goal : string,
                        extraTiers : string list) : unit =
    let
      val dir = mkTempDir ("iso_" ^ suiteName)
      val rbcPath = OS.Path.joinDirFile {dir = dir, file = suiteName ^ ".rbc"}
    in
      (let
         val () = cleanIsoScratch ()
         val rWam = runRprolog (dir, [plPath, "-g", goal])
         val () = check (suiteName ^ ":WamInterp exits 0", #ok rWam)
         val nWam = checkSuiteLines ("WamInterp", #stdout rWam)
         val () = check (suiteName ^ ":WamInterp executed tests", nWam > 0)

         val rComp = runRprolog (dir, [plPath, "-g", goal, "-o", rbcPath])
         val () = check (suiteName ^ ":compile -o exits 0 (" ^ trim (#stderr rComp) ^ ")", #ok rComp)
         val () =
           if #ok rComp then
             let
               val () = cleanIsoScratch ()
               val rRun = runRbc (dir, [], rbcPath)
               val () = check (suiteName ^ ":runevm exits 0 (" ^ trim (#stderr rRun) ^ ")", #ok rRun)
               val nRbc = checkSuiteLines ("runevm", #stdout rRun)
               val () = check (suiteName ^ ":runevm executed same test count", nRbc = nWam)
               val () = check (suiteName ^ ":WamInterp == runevm stdout", #stdout rWam = #stdout rRun)
               val () =
                 List.app (fn tierFlag =>
                   let
                     val () = cleanIsoScratch ()
                     val rTier = runRbc (dir, [tierFlag], rbcPath)
                   in
                     check (suiteName ^ ":runevm " ^ tierFlag ^ " exits 0", #ok rTier);
                     check (suiteName ^ ":runevm " ^ tierFlag ^ " == default stdout",
                            #stdout rTier = #stdout rRun)
                   end) extraTiers
             in
               ()
             end
           else ()
       in
         ()
       end)
      before (cleanIsoScratch (); rmTree dir)
    end

  (* ---- 1-7. Thematic ISO 13211-1..4 Suites ---- *)

  fun testClause6AndPart4Unicode () =
    runThematicSuite ("clause6_unicode", "tests/pl/iso/clause6_syntax_unicode.pl", "run_all", [])

  fun testClause7ControlLuvFlags () =
    runThematicSuite ("clause7_control_luv", "tests/pl/iso/clause7_control_luv.pl", "run_all", [])

  fun testClause8TermsDbAllsol () =
    runThematicSuite ("clause8_terms_db", "tests/pl/iso/clause8_terms_db_allsol.pl", "run_all", [])

  fun testClause8Io () =
    runThematicSuite ("clause8_io", "tests/pl/iso/clause8_io.pl", "run_all", [])

  fun testClause9Arith () =
    runThematicSuite ("clause9_arith", "tests/pl/iso/clause9_arith.pl", "run_all",
                      ["--jit=off", "--jit=baseline", "--jit=all"])

  fun testPart2Modules () =
    runThematicSuite ("part2_modules", "tests/pl/iso/part2_modules.pl", "run_all", [])

  fun testPart3Dcg () =
    runThematicSuite ("part3_dcg", "tests/pl/iso/part3_dcg.pl", "run_all",
                      ["--jit=off", "--jit=baseline", "--jit=all"])

  (* ---- 8. Compile/Parse Reject Tests, Halt Exit Codes & Resource Limits ---- *)

  fun testRejectHaltAndResource () =
    let
      val dir = mkTempDir "iso_reject"
      val rejectCases : (string * string * string * string) list = [
        ("iso1.syn.term.nonassoc",       "--parse-only", "tests/pl/iso/reject/syn_nonassoc.pl",         "syntax_error"),
        ("iso1.syn.term.arg999",         "--parse-only", "tests/pl/iso/reject/syn_arg999.pl",           "syntax_error"),
        ("iso1.syn.term.list.tail",      "--parse-only", "tests/pl/iso/reject/syn_list_tail.pl",        "syntax_error"),
        ("iso1.syn.term.nospace",        "--parse-only", "tests/pl/iso/reject/syn_nospace.pl",          "syntax_error"),
        ("iso1.syn.term.op_as_atom",     "--parse-only", "tests/pl/iso/reject/syn_bare_comma.pl",       "syntax_error"),
        ("iso1.lex.comment.block",       "--parse-only", "tests/pl/iso/reject/lex_unclosed_comment.pl", "syntax_error"),
        ("iso1.lex.quoted.esc.oct",      "--parse-only", "tests/pl/iso/reject/lex_unterm_oct.pl",       "syntax_error"),
        ("iso1.lex.quoted.esc.hex",      "--parse-only", "tests/pl/iso/reject/lex_unterm_hex.pl",       "syntax_error"),
        ("iso1.lex.quoted.raw_nl",       "--parse-only", "tests/pl/iso/reject/lex_raw_nl.pl",           "syntax_error"),
        ("iso2.mod.name_match",          "--check-only", "tests/pl/iso/reject/mod_bad_end.pl",          "module_domain_error"),
        ("iso2.mod.import_private",      "--check-only", "tests/pl/iso/reject/mod_bad_import_priv.pl",  "module_permission_error"),
        ("iso2.mod.import_clash",        "--check-only", "tests/pl/iso/reject/mod_bad_clash.pl",        "module_permission_error"),
        ("iso2.mod.encapsulation.static","--check-only", "tests/pl/iso/reject/mod_bad_encap.pl",        "module_permission_error"),
        ("iso3.dcg.head_errors.head",    "--check-only", "tests/pl/iso/reject/dcg_bad_head.pl",         "dcg_type_error"),
        ("iso3.dcg.head_errors.pushback","--check-only", "tests/pl/iso/reject/dcg_bad_pushback.pl",     "dcg_type_error"),
        ("iso4.uni.reject_surr.source",  "--parse-only", "tests/pl/iso/reject/uni_surrogate.pl",        "syntax_error"),
        ("iso4.uni.reject_range.source", "--parse-only", "tests/pl/iso/reject/uni_range.pl",            "syntax_error"),
        ("iso4.uni.esc_u4.source",       "--parse-only", "tests/pl/iso/reject/uni_short_u4.pl",         "syntax_error"),
        ("iso4.uni.esc_u8.source",       "--parse-only", "tests/pl/iso/reject/uni_short_u8.pl",         "syntax_error"),
        ("ext.strict_iso.gating.dict",   "--check-only", "tests/pl/iso/reject/strict_iso_dict_reject.pl", "syntax_error"),
        ("ext.strict_iso.gating.rat",    "--check-only", "tests/pl/iso/reject/strict_iso_rat_reject.pl",  "syntax_error"),
        ("ext.strict_iso.gating.table",  "--check-only", "tests/pl/iso/reject/strict_iso_ext_reject.pl",  "error")
      ]
    in
      (let
         val () =
           List.app (fn (id, modeFlag, path, expectDiag) =>
             let
               val r = runRprolog (dir, [modeFlag, path])
             in
               check ("reject:" ^ id ^ " exits non-zero", not (#ok r));
               check ("reject:" ^ id ^ " mentions " ^ expectDiag ^ " (got: " ^ trim (#stderr r) ^ ")",
                      contains (#stderr r, expectDiag) orelse contains (#stdout r, expectDiag))
             end) rejectCases

         (* Invalid raw UTF-8 source bytes (iso4.uni.invalid_utf8) *)
         val badUtf8 = OS.Path.joinDirFile {dir = dir, file = "bad_utf8.pl"}
         val () = writeBytes (badUtf8, [112, 40, 39, 255, 254, 39, 41, 46, 10])
         val rUtf8 = runRprolog (dir, ["--parse-only", badUtf8])
         val () = check ("reject:iso4.uni.invalid_utf8.source exits non-zero", not (#ok rUtf8))

         (* halt/0 and halt/1 exact exit codes *)
         val rHalt0 = runRprolog (dir, ["-g", "halt"])
         val () = check ("iso1.bi.8_17_3.halt0 exits with status 0", #code rHalt0 = 0)

         val rHalt7 = runRprolog (dir, ["-g", "halt(7)"])
         val () = check ("iso1.bi.8_17_4.halt1 exits with status 7 (got " ^ Int.toString (#code rHalt7) ^ ")",
                         #code rHalt7 = 7)

         (* Resource limit (iso1.err.resource) *)
         val infF = OS.Path.joinDirFile {dir = dir, file = "inf.pl"}
         val () = writeFile (infF, "inf :- inf.\n")
         val rRes = runRprologStandalone (dir, ["--steps=200", infF, "-g", "inf"])
         val () = check ("iso1.err.resource step limit exits non-zero", not (#ok rRes))
         val () = check ("iso1.err.resource reports step limit", contains (#stderr rRes, "step limit"))
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 9. Multi-Engine (-O0/-O1/-O2, JIT Tiers 0/1/2, Stack VM, Native x86-64)
            & Live Differential Oracles (swipl 9.0.4, gprolog 1.4.5) ---- *)

  fun testMultiEngineAndDifferential () =
    let
      val dir = mkTempDir "iso_diff"
      val diffPl = "tests/pl/iso/diff_core.pl"
      val swiPl = "tests/pl/iso/diff_swi.pl"
      val benchPl = "tests/pl/iso/bench_native.pl"
    in
      (let
         (* A. Pure ISO Core 3-way differential + full Rune engine matrix *)
         val rWam = runRprolog (dir, [diffPl, "-g", "diff_main"])
         val () = check ("diff_core:WamInterp exits 0", #ok rWam)
         val wamBlock = extractBetween (#stdout rWam, "BEGIN_DIFF", "END_DIFF")
         val () = check ("diff_core:WamInterp emitted BEGIN_DIFF..END_DIFF", Option.isSome wamBlock)
         val expectedCore = Option.getOpt (wamBlock, "")

         val o0Rbc = OS.Path.joinDirFile {dir = dir, file = "diff_o0.rbc"}
         val o1Rbc = OS.Path.joinDirFile {dir = dir, file = "diff_o1.rbc"}
         val o2Rbc = OS.Path.joinDirFile {dir = dir, file = "diff_o2.rbc"}
         val stkRbc = OS.Path.joinDirFile {dir = dir, file = "diff_stack.rbc"}

         val cO0 = runRprolog (dir, ["-O0", diffPl, "-g", "diff_main", "-o", o0Rbc])
         val () = check ("diff_core:-O0 compiles", #ok cO0)
         val () =
           if #ok cO0 then
             let val r = runRbc (dir, [], o0Rbc) in
               check ("diff_core:-O0 runevm exits 0", #ok r);
               check ("diff_core:-O0 == WamInterp", #stdout r = #stdout rWam)
             end
           else ()

         val cO1 = runRprolog (dir, ["-O1", diffPl, "-g", "diff_main", "-o", o1Rbc])
         val () = check ("diff_core:-O1 compiles", #ok cO1)
         val () =
           if #ok cO1 then
             List.app (fn (label, flags) =>
               let val r = runRbc (dir, flags, o1Rbc) in
                 check ("diff_core:-O1 " ^ label ^ " exits 0", #ok r);
                 check ("diff_core:-O1 " ^ label ^ " == WamInterp", #stdout r = #stdout rWam)
               end)
               [("tier2-default", []),
                ("tier0-jit-off", ["--jit=off"]),
                ("tier1-jit-baseline", ["--jit=baseline"]),
                ("tier2-jit-all", ["--jit=all"])]
           else ()

         val cO2 = runRprolog (dir, ["-O2", diffPl, "-g", "diff_main", "-o", o2Rbc])
         val () = check ("diff_core:-O2 compiles", #ok cO2)
         val () =
           if #ok cO2 then
             let val r = runRbc (dir, [], o2Rbc) in
               check ("diff_core:-O2 runevm exits 0", #ok r);
               check ("diff_core:-O2 == WamInterp", #stdout r = #stdout rWam)
             end
           else ()

         val cStk = runRprolog (dir, ["--target=stack", diffPl, "-g", "diff_main", "-o", stkRbc])
         val () = check ("diff_core:--target=stack compiles", #ok cStk)
         val () =
           if #ok cStk then
             let val r = runRbcStack (dir, stkRbc) in
               check ("diff_core:runevm-stack exits 0", #ok r);
               check ("diff_core:runevm-stack == WamInterp", #stdout r = #stdout rWam)
             end
           else ()

         (* the program's own unit in native code, the support layer's the JIT's *)
         val natExe = OS.Path.joinDirFile {dir = dir, file = "diff_core_native"}
         val cNat = runRprolog (dir, ["--native", diffPl, "-g", "diff_main", "-o", natExe])
         val () = check ("diff_core:--native compiles (" ^ trim (#stderr cNat) ^ ")", #ok cNat)
         val () =
           if #ok cNat then
             let val r = runNative (dir, natExe) in
               check ("diff_core:native code exits 0", #ok r);
               check ("diff_core:native code == WamInterp", #stdout r = #stdout rWam)
             end
           else ()

         (* Live external oracle 1: /usr/bin/swipl (double_quotes = codes) *)
         val () =
           if fileExists "/usr/bin/swipl" then
             let
               val swiGoal =
                 "set_prolog_flag(double_quotes, codes), consult('" ^ diffPl ^ "'), diff_main, halt."
               val cmd = String.concatWith " " (List.map shellQuote ["/usr/bin/swipl", "-q", "-g", swiGoal])
               val rSwi = runCmd (cmd, dir, 15)
               val swiBlock = extractBetween (#stdout rSwi, "BEGIN_DIFF", "END_DIFF")
             in
               check ("diff_core:swipl exits 0", #ok rSwi);
               check ("diff_core:rprolog == swipl (byte-for-byte)", swiBlock = SOME expectedCore)
             end
           else ()

         (* Live external oracle 2: /usr/bin/gprolog *)
         val () =
           if fileExists "/usr/bin/gprolog" then
             let
               val cmd =
                 String.concatWith " "
                   (List.map shellQuote ["/usr/bin/gprolog", "--consult-file", diffPl,
                                         "--query-goal", "diff_main, halt"])
               val rGp = runCmd (cmd, dir, 15)
               val gpBlock = extractBetween (#stdout rGp, "BEGIN_DIFF", "END_DIFF")
             in
               check ("diff_core:gprolog exits 0", #ok rGp);
               check ("diff_core:rprolog == gprolog (byte-for-byte)", gpBlock = SOME expectedCore)
             end
           else ()

         (* B. ISO TC2 + Part 4 Unicode + Bignums + Cyclic Rational Trees vs swipl *)
         val rSwiWam = runRprolog (dir, [swiPl, "-g", "diff_swi_main"])
         val () = check ("diff_swi:WamInterp exits 0", #ok rSwiWam)
         val swiWamBlock = extractBetween (#stdout rSwiWam, "BEGIN_SWI_DIFF", "END_SWI_DIFF")
         val () = check ("diff_swi:WamInterp emitted BEGIN_SWI_DIFF..END_SWI_DIFF",
                         Option.isSome swiWamBlock)

         val swiRbc = OS.Path.joinDirFile {dir = dir, file = "diff_swi.rbc"}
         val cSwiRbc = runRprolog (dir, [swiPl, "-g", "diff_swi_main", "-o", swiRbc])
         val () = check ("diff_swi:compile -o exits 0", #ok cSwiRbc)
         val () =
           if #ok cSwiRbc then
             let val r = runRbc (dir, [], swiRbc) in
               check ("diff_swi:runevm exits 0 (" ^ trim (#stderr r) ^ ")", #ok r);
               check ("diff_swi:runevm == WamInterp", #stdout r = #stdout rSwiWam)
             end
           else ()

         val () =
           if fileExists "/usr/bin/swipl" then
             let
               val swiGoal =
                 "set_prolog_flag(double_quotes, codes), consult('" ^ swiPl ^ "'), diff_swi_main, halt."
               val cmd = String.concatWith " " (List.map shellQuote ["/usr/bin/swipl", "-q", "-g", swiGoal])
               val rSwi = runCmd (cmd, dir, 15)
               val swiRefBlock = extractBetween (#stdout rSwi, "BEGIN_SWI_DIFF", "END_SWI_DIFF")
             in
               check ("diff_swi:swipl exits 0", #ok rSwi);
               check ("diff_swi:rprolog WamInterp == swipl (byte-for-byte)", swiWamBlock = swiRefBlock)
             end
           else ()

         (* C. Standalone ISO kernel, whose native code is of the whole program *)
         val bnWam = runRprologStandalone (dir, [benchPl, "-g", "bench_go(R, S, C)"])
         val () = check ("bench_native:WamInterp exits 0", #ok bnWam)
         val bnStkRbc = OS.Path.joinDirFile {dir = dir, file = "bench_stk.rbc"}
         val bnComp = runRprologStandalone (dir, ["--target=stack", benchPl,
                                                  "-g", "bench_go(R, S, C)", "-o", bnStkRbc])
         val () = check ("bench_native:--standalone --target=stack compiles", #ok bnComp)
         val () =
           if #ok bnComp then
             let
               val bnStkRun = runRbcStack (dir, bnStkRbc)
               val () = check ("bench_native:runevm-stack exits 0", #ok bnStkRun)
               val () = check ("bench_native:runevm-stack == WamInterp",
                               #stdout bnStkRun = #stdout bnWam)
             in
               ()
             end
           else ()
         val bnNative = OS.Path.joinDirFile {dir = dir, file = "bench_native_bin"}
         val bnNatComp = runRprologStandalone (dir, ["--native", benchPl, "-g", "bench_go(R, S, C)", "-o", bnNative])
         val () = check ("bench_native:--standalone --native compiles (" ^ trim (#stderr bnNatComp) ^ ")", #ok bnNatComp)
         val () =
           if #ok bnNatComp then
             let val bnNatRun = runNative (dir, bnNative) in
               check ("bench_native:native x86-64 exits 0", #ok bnNatRun);
               check ("bench_native:native x86-64 == WamInterp",
                      #stdout bnNatRun = #stdout bnWam)
             end
           else ()
       in
         ()
       end)
      before rmTree dir
    end

  val tests =
    Test.describe "prolog/iso" [
      Test.it "clause6-syntax-and-part4-unicode" testClause6AndPart4Unicode,
      Test.it "clause7-control-directives-luv-flags" testClause7ControlLuvFlags,
      Test.it "clause8-terms-db-allsol-atoms" testClause8TermsDbAllsol,
      Test.it "clause8-streams-and-io" testClause8Io,
      Test.it "clause9-arithmetic" testClause9Arith,
      Test.it "part2-iso-modules" testPart2Modules,
      Test.it "part3-iso-dcgs" testPart3Dcg,
      Test.it "reject-halt-and-resource-limits" testRejectHaltAndResource,
      Test.it "multi-engine-and-differential" testMultiEngineAndDifferential
    ]
end

structure IsoConformanceMain = Main (struct val name = "prolog/iso" val tests = IsoConformanceTest.tests end)
val () = IsoConformanceMain.main ()
