(* libraries: test/unit *)
(* Comprehensive differential SLG tabling test suite for Milestones M24, M25,
   and M26 (Gate G6).

   Tests every SWI-Prolog 9.0.4 parity tabling feature across:
     1. `/usr/bin/swipl` (SWI-Prolog 9.0.4 reference oracle)
     2. `rprolog` `WamInterp` (`bin/runevm --heap-limit 536870912`)
     3. Compiled register bytecode (`rprolog -o ...` on `bin/runevm --heap-limit 536870912`)
     4. Compiled stack bytecode (`rprolog --target=stack -o ...` on `bin/runevm-stack --heap-limit 536870912`) *)
structure ExtTablingTest =
struct
  val check = Expect.that

  val heapLimit = "536870912"
  val tablingDir = "tests/pl/ext/tabling"
  val swiplPath = "/usr/bin/swipl"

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

  fun shellQuote (s : string) : string =
    let
      fun esc #"'" = "'\\''"
        | esc c = String.str c
    in
      "'" ^ String.translate esc s ^ "'"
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

  fun startsWith (s : string, pfx : string) : bool =
    let
      val ns = String.size s
      val np = String.size pfx
    in
      ns >= np andalso String.substring (s, 0, np) = pfx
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

  fun runCmd (timeoutSec : int, cmd : string, dir : string, tag : string)
      : {ok : bool, stdout : string, stderr : string} =
    let
      val outF = OS.Path.joinDirFile {dir = dir, file = tag ^ ".out"}
      val errF = OS.Path.joinDirFile {dir = dir, file = tag ^ ".err"}
      val full =
        "timeout " ^ Int.toString timeoutSec ^ " " ^ cmd
        ^ " > " ^ shellQuote outF ^ " 2> " ^ shellQuote errF
      val st = OS.Process.system full
      val outS = if fileExists outF then readFile outF else ""
      val errS = if fileExists errF then readFile errF else ""
    in
      {ok = OS.Process.isSuccess st, stdout = outS, stderr = errS}
    end

  fun runRprolog (timeoutSec : int, dir : string, tag : string, args : string list)
      : {ok : bool, stdout : string, stderr : string} =
    let
      val stdlibArgs =
        if (OS.FileSys.isDir "bin/rprolog.stdlib.layer" handle _ => false)
        then ["--stdlib", "bin/rprolog.stdlib.layer"]
        else []
      val baseArgs =
        ["bin/runevm", "--heap-limit", heapLimit, "bin/rprolog.rbc",
         "--share", "share/rprolog",
         "--support", "bin/rprolog.support.layer",
         "--snapshot", "bin/rprolog.layer"] @ stdlibArgs
      val cmd = String.concatWith " " (List.map shellQuote (baseArgs @ args))
    in
      runCmd (timeoutSec, cmd, dir, tag)
    end

  fun runCompiledReg (timeoutSec : int, dir : string, tag : string, rbcPath : string)
      : {ok : bool, stdout : string, stderr : string} =
    let
      val cmd = String.concatWith " " (List.map shellQuote ["bin/runevm", "--heap-limit", heapLimit, rbcPath])
    in
      runCmd (timeoutSec, cmd, dir, tag)
    end

  fun runCompiledStk (timeoutSec : int, dir : string, tag : string, rbcPath : string)
      : {ok : bool, stdout : string, stderr : string} =
    let
      val cmd = String.concatWith " " (List.map shellQuote ["bin/runevm-stack", "--heap-limit", heapLimit, rbcPath])
    in
      runCmd (timeoutSec, cmd, dir, tag)
    end

  fun runSwipl (dir : string, tag : string, plFile : string, goal : string)
      : {ok : bool, stdout : string, stderr : string} =
    let
      val cmd =
        String.concatWith " "
          (List.map shellQuote [swiplPath, "-q", "-f", plFile, "-g", goal, "-t", "halt"])
    in
      runCmd (15, cmd, dir, tag)
    end

  fun plPath (name : string) : string =
    OS.Path.joinDirFile {dir = tablingDir, file = name}

  (* Parse `CASE <id>: <val>` lines from stdout. *)
  fun parseCases (out : string) : (string * string) list =
    let
      val lines = String.tokens (fn c => c = #"\n" orelse c = #"\r") out
      fun parseLine line =
        if not (startsWith (line, "CASE ")) then NONE
        else
          let
            val rest = String.extract (line, 5, NONE)
            val n = String.size rest
            fun findColon i =
              if i + 1 >= n then NONE
              else if String.sub (rest, i) = #":" andalso String.sub (rest, i + 1) = #" " then
                SOME i
              else findColon (i + 1)
          in
            case findColon 0 of
              NONE => NONE
            | SOME idx =>
                SOME (String.substring (rest, 0, idx),
                      String.extract (rest, idx + 2, NONE))
          end
    in
      List.mapPartial parseLine lines
    end

  fun findCase (cases : (string * string) list, key : string) : string option =
    case List.find (fn (k, _) => k = key) cases of
      SOME (_, v) => SOME v
    | NONE => NONE

  (* Normalize purely syntactic `write/1` formatting differences between SWI 9.0.4
     and rprolog:
       1. `tnot(X)` -> `tnot X` (matching SWI's prefix-operator printing)
       2. Remove ASCII spaces (SWI prints `[a,b]` / `a-b`, rprolog prints `[a, b]` / `a - b`)
     Does NOT alter variable names, numbers, atoms, or list structure. *)
  fun stripTnotParens (s : string) : string =
    let
      val n = String.size s
      fun findClose (i, depth) =
        if i >= n then NONE
        else
          case String.sub (s, i) of
            #"(" => findClose (i + 1, depth + 1)
          | #")" => if depth = 0 then SOME i else findClose (i + 1, depth - 1)
          | _ => findClose (i + 1, depth)
      fun go (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if i + 5 <= n andalso String.substring (s, i, 5) = "tnot(" then
          (case findClose (i + 5, 0) of
             SOME closeIdx =>
               let
                 val inner = stripTnotParens (String.substring (s, i + 5, closeIdx - (i + 5)))
               in
                 go (closeIdx + 1, inner :: "tnot " :: acc)
               end
           | NONE => go (i + 1, String.str (String.sub (s, i)) :: acc))
        else
          go (i + 1, String.str (String.sub (s, i)) :: acc)
    in
      go (0, [])
    end

  fun normOut (s : string) : string =
    let
      val s1 = stripTnotParens s
      val chars = List.filter (fn c => c <> #" " andalso c <> #"\t") (String.explode s1)
    in
      String.implode chars
    end

  (* Normalize anonymous generated variable IDs (`_<digits>` -> `_V`) ONLY when
     comparing two `rprolog` backends (`WamInterp` vs `runevm` vs `runevm-stack`)
     so identical variable-containing terms do not fail on counter offsets. *)
  fun normVarIds (s : string) : string =
    let
      val n = String.size s
      fun skipDigits i =
        if i < n andalso Char.isDigit (String.sub (s, i)) then skipDigits (i + 1) else i
      fun go (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if String.sub (s, i) = #"_" andalso i + 1 < n andalso Char.isDigit (String.sub (s, i + 1)) then
          let
            val prevIsIdent =
              i > 0 andalso (Char.isAlphaNum (String.sub (s, i - 1)) orelse String.sub (s, i - 1) = #"_")
          in
            if prevIsIdent then go (i + 1, "_" :: acc)
            else go (skipDigits (i + 1), "_V" :: acc)
          end
        else
          go (i + 1, String.str (String.sub (s, i)) :: acc)
    in
      go (0, [])
    end

  (* Build one combined `.pl` file in `dir` from the five main milestone files,
     deduplicating `:- use_module(...)` directives so compiled `runevm` and
     `runevm-stack` verify every M24/M25/M26 case in two fast compilations. *)
  fun buildCombinedPl (dir : string) : string =
    let
      val helperAbs = OS.FileSys.fullPath (plPath "m24_mod_helper.pl")
      val files = [
        "m24_variant.pl",
        "m24_subsumption.pl",
        "m24_manage.pl",
        "m25_wfs.pl",
        "m26_incremental.pl"
      ]
      fun stripUseModules content =
        let
          val lines = String.fields (fn c => c = #"\n") content
          val kept = List.filter (fn l => not (startsWith (l, ":- use_module("))) lines
        in
          String.concatWith "\n" kept
        end
      val header =
        ":- use_module(library(lists)).\n"
        ^ ":- use_module(library(tables)).\n"
        ^ ":- use_module(library(increval)).\n"
        ^ ":- use_module(" ^ shellQuote helperAbs ^ ").\n\n"
      val bodies = List.map (fn f => "% --- " ^ f ^ " ---\n" ^ stripUseModules (readFile (plPath f))) files
      val driver =
        "\ncombined_run_all :-\n"
        ^ "    m24v_run_all, abolish_all_tables,\n"
        ^ "    m24s_run_all, abolish_all_tables,\n"
        ^ "    m24m_run_all, abolish_all_tables,\n"
        ^ "    m25_run_all, abolish_all_tables,\n"
        ^ "    m26_run_all.\n"
      val outPath = OS.Path.joinDirFile {dir = dir, file = "combined_tabling.pl"}
    in
      writeFile (outPath, header ^ String.concatWith "\n\n" bodies ^ driver);
      outPath
    end

  type suite_data = {
    swiCases : (string * string) list,
    wamCases : (string * string) list,
    regCases : (string * string) list,
    stkCases : (string * string) list,
    wamOk : bool,
    regCompOk : bool,
    regRunOk : bool,
    stkCompOk : bool,
    stkRunOk : bool
  }

  (* Cached execution of the 5 main suites across SWI 9.0.4, WamInterp,
     compiled runevm, and compiled runevm-stack so all tests share one run. *)
  val cachedSuite : suite_data option ref = ref NONE

  fun ensureSuiteData () : suite_data =
    case !cachedSuite of
      SOME d => d
    | NONE =>
        let
          val dir = mkTempDir "ext_tabling"
          val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}
          val suites = [
            ("m24_variant", "m24_variant.pl", "m24v_run_all"),
            ("m24_subsumption", "m24_subsumption.pl", "m24s_run_all"),
            ("m24_manage", "m24_manage.pl", "m24m_run_all"),
            ("m25_wfs", "m25_wfs.pl", "m25_run_all"),
            ("m26_incremental", "m26_incremental.pl", "m26_run_all")
          ]
          val swiAll =
            List.concat (List.map (fn (tag, f, g) =>
              let val r = runSwipl (dir, "swi_" ^ tag, plPath f, g) in
                parseCases (#stdout r)
              end) suites)
          val wamResList =
            List.map (fn (tag, f, g) =>
              runRprolog (30, dir, "wam_" ^ tag,
                          ["--store", storeD, "--extensions=swi", plPath f, "-g", g]))
              suites
          val wamOk = List.all #ok wamResList
          val wamAll = List.concat (List.map (fn r => parseCases (#stdout r)) wamResList)

          val combinedPl = buildCombinedPl dir
          val regRbc = OS.Path.joinDirFile {dir = dir, file = "combined_reg.rbc"}
          val stkRbc = OS.Path.joinDirFile {dir = dir, file = "combined_stk.rbc"}
          val cReg =
            runRprolog (30, dir, "comp_reg",
                        ["--store", storeD, "--extensions=swi", combinedPl,
                         "-g", "combined_run_all", "-o", regRbc])
          val rReg =
            if #ok cReg then runCompiledReg (30, dir, "run_reg", regRbc)
            else {ok = false, stdout = "", stderr = #stderr cReg}
          val cStk =
            runRprolog (30, dir, "comp_stk",
                        ["--store", storeD, "--target=stack", "--extensions=swi", combinedPl,
                         "-g", "combined_run_all", "-o", stkRbc])
          val rStk =
            if #ok cStk then runCompiledStk (30, dir, "run_stk", stkRbc)
            else {ok = false, stdout = "", stderr = #stderr cStk}

          val data : suite_data = {
            swiCases = swiAll,
            wamCases = wamAll,
            regCases = parseCases (#stdout rReg),
            stkCases = parseCases (#stdout rStk),
            wamOk = wamOk,
            regCompOk = #ok cReg,
            regRunOk = #ok rReg,
            stkCompOk = #ok cStk,
            stkRunOk = #ok rStk
          }
          val () = rmTree dir
          val () = cachedSuite := SOME data
        in
          data
        end

  fun checkCaseAcrossBackends (d : suite_data, caseId : string) : unit =
    let
      val swiVal =
        case findCase (#swiCases d, caseId) of
          SOME v => v
        | NONE => "<missing-swi>"
      val swiNorm = normOut swiVal
      fun checkBackend (bName, cases) =
        case findCase (cases, caseId) of
          NONE =>
            Expect.eq (fn s => s) (bName ^ " == swipl [" ^ caseId ^ "]", swiNorm, fn () => "<missing>")
        | SOME actual =>
            Expect.eq (fn s => s) (bName ^ " == swipl [" ^ caseId ^ "]", swiNorm, fn () => normOut actual)
      val () = checkBackend ("WamInterp", #wamCases d)
      val () = checkBackend ("runevm", #regCases d)
      val () = checkBackend ("runevm-stack", #stkCases d)
      val () =
        case (findCase (#regCases d, caseId), findCase (#stkCases d, caseId)) of
          (SOME rv, SOME sv) =>
            Expect.eq (fn s => s) ("runevm == runevm-stack [" ^ caseId ^ "]",
                                   normVarIds rv, fn () => normVarIds sv)
        | _ => ()
    in
      ()
    end

  (* ---- 1. M24: Variant Tabling ---- *)

  fun testM24Variant () =
    let
      val d = ensureSuiteData ()
      val () = check ("all 5 main WamInterp runs exit 0", #wamOk d)
      val () = check ("combined registers -o compiles cleanly", #regCompOk d)
      val () = check ("combined registers .rbc exits 0", #regRunOk d)
      val () = check ("combined stack -o compiles cleanly", #stkCompOk d)
      val () = check ("combined stack .rbc exits 0", #stkRunOk d)
      val ids = [
        "path_cycle_a",
        "path_diamond_d1",
        "path_self_loop",
        "path_all_pairs",
        "path_ground",
        "dpath_double_rec",
        "scc_3node",
        "scc_2node_even_odd",
        "fib_30",
        "variant_canon",
        "as_variant_and_dcg"
      ]
    in
      List.app (fn id => checkCaseAcrossBackends (d, id)) ids
    end

  (* ---- 2. M24: Answer Subsumption ---- *)

  fun testM24Subsumption () =
    let
      val d = ensureSuiteData ()
      val ids = [
        "min_sp_right_rec_bound",
        "min_sp_left_rec_open",
        "min_sp_left_rec_bound",
        "min_max_numeric",
        "max_dag_right_rec_bound",
        "sum_bound_keys",
        "sum_open_key",
        "mode_first",
        "mode_last",
        "lattice_flat",
        "lattice_cyclic",
        "po_user_pred",
        "po_builtin_lt",
        "po_pareto"
      ]
      val () = List.app (fn id => checkCaseAcrossBackends (d, id)) ids

      (* Isolated check for left-recursive max DAG (tight timeout in case of non-termination) *)
      val dir = mkTempDir "ext_tbl_maxdag"
    in
      (let
         val swi = runSwipl (dir, "swi_maxdag", plPath "m24_subsumption.pl", "m24s_run_longest_open")
         val wam = runRprolog (5, dir, "wam_maxdag",
                               ["--no-store", "--extensions=swi", plPath "m24_subsumption.pl",
                                "-g", "m24s_run_longest_open"])
         val swiV = case findCase (parseCases (#stdout swi), "max_dag_left_rec_open") of SOME v => normOut v | NONE => "<missing-swi>"
         val wamV =
           if not (#ok wam) then "<timeout-or-error>"
           else (case findCase (parseCases (#stdout wam), "max_dag_left_rec_open") of SOME v => normOut v | NONE => "<missing>")
       in
         Expect.eq (fn s => s) ("WamInterp == swipl [max_dag_left_rec_open]", swiV, fn () => wamV)
       end)
      before rmTree dir
    end

  (* ---- 3. M24: Table Management & library(tables) ---- *)

  fun testM24ManageAndTablesLib () =
    let
      val d = ensureSuiteData ()
      val ids = [
        "abolish_all",
        "abolish_subgoals",
        "abolish_module",
        "current_table",
        "tables_get_returns",
        "tables_get_calls",
        "tables_abolish_call_pred",
        "untable_lifecycle",
        "predicate_properties",
        "tabled_call_basic"
      ]
      val () = List.app (fn id => checkCaseAcrossBackends (d, id)) ids

      (* Isolated checks: meta-only current_table/2 inside findall/3 and cyclic tabled_call/1 *)
      val dir = mkTempDir "ext_tbl_mgmt"
    in
      (let
         val swiMeta = runSwipl (dir, "swi_ctmeta", plPath "m24_current_table_meta.pl", "m24ct_run")
         val wamMeta = runRprolog (10, dir, "wam_ctmeta",
                                   ["--no-store", "--extensions=swi", plPath "m24_current_table_meta.pl",
                                    "-g", "m24ct_run"])
         val swiMV = case findCase (parseCases (#stdout swiMeta), "current_table_meta_only") of SOME v => normOut v | NONE => "<missing-swi>"
         val wamMV =
           if not (#ok wamMeta) then "<error: " ^ #stderr wamMeta ^ ">"
           else (case findCase (parseCases (#stdout wamMeta), "current_table_meta_only") of SOME v => normOut v | NONE => "<missing>")
         val () = Expect.eq (fn s => s) ("WamInterp == swipl [current_table_meta_only]", swiMV, fn () => wamMV)

         val swiTc = runSwipl (dir, "swi_tc", plPath "m24_manage.pl", "m24m_run_tabled_call_cyclic")
         val wamTc = runRprolog (5, dir, "wam_tc",
                                 ["--no-store", "--extensions=swi", plPath "m24_manage.pl",
                                  "-g", "m24m_run_tabled_call_cyclic"])
         val swiTV = case findCase (parseCases (#stdout swiTc), "tabled_call_cyclic") of SOME v => normOut v | NONE => "<missing-swi>"
         val wamTV =
           if not (#ok wamTc) then "<timeout-or-error>"
           else (case findCase (parseCases (#stdout wamTc), "tabled_call_cyclic") of SOME v => normOut v | NONE => "<missing>")
         val () = Expect.eq (fn s => s) ("WamInterp == swipl [tabled_call_cyclic]", swiTV, fn () => wamTV)
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 4. M24: Attributed Variables, D14 Rejection, & Strict-ISO Gating ---- *)

  fun testM24AttvarAndRejections () =
    let
      val dir = mkTempDir "ext_tbl_attvar"
    in
      (let
         (* D14: `:- table p/1 as subsumptive` MUST be rejected at compile time *)
         val d14 = runRprolog (10, dir, "d14",
                               ["--no-store", "--extensions=swi", "--check-only",
                                plPath "m24_d14_subsumptive.pl"])
         val () = check ("D14 subsumptive rejected with non-zero exit", not (#ok d14))
         val () = check ("D14 error mentions subsumptive / not_supported",
                         contains (#stderr d14, "subsumptive")
                         andalso contains (#stderr d14, "table_not_supported"))

         (* D7: `:- table p/1` MUST be rejected under default --strict-iso *)
         val strict = runRprolog (10, dir, "strict",
                                  ["--no-store", "--check-only", plPath "m24_strict_iso.pl"])
         val () = check ("strict-iso rejects :- table directive", not (#ok strict))

         (* Conflicting table directives MUST be rejected at compile time *)
         val conf = runRprolog (10, dir, "conf",
                                ["--no-store", "--extensions=swi", "--check-only",
                                 plPath "m24_conflict.pl"])
         val () = check ("conflicting table directives rejected", not (#ok conf))
         val () = check ("conflicting directive reports table_permission_error",
                         contains (#stderr conf, "table_permission_error"))

         (* Attributed variables interaction *)
         val swiA = runSwipl (dir, "swi_att", plPath "m24_attvar.pl", "m24a_run_all")
         val wamA = runRprolog (15, dir, "wam_att",
                                ["--no-store", "--extensions=swi", plPath "m24_attvar.pl",
                                 "-g", "m24a_run_all"])
         val swiAC = parseCases (#stdout swiA)
         val wamAC = parseCases (#stdout wamA)

         (* Explicit copy_term/3 round-trip through a table *)
         val swiC3 = case findCase (swiAC, "attvar_copy_term3_roundtrip") of SOME v => normOut v | NONE => "<missing-swi>"
         val wamC3 = case findCase (wamAC, "attvar_copy_term3_roundtrip") of SOME v => normOut v | NONE => "<missing>"
         val () = Expect.eq (fn s => s) ("WamInterp == swipl [attvar_copy_term3_roundtrip]", swiC3, fn () => wamC3)

         (* Calling with constrained attvar MUST NOT corrupt subsequent unconstrained path(1, Y) *)
         val wamNoCorrupt = case findCase (wamAC, "attvar_call_no_corrupt") of SOME v => normOut v | NONE => "<missing>"
         val () = check ("attvar call does not corrupt unconstrained path(1,Y) ([1,2,3,4])",
                         contains (wamNoCorrupt, ",[1,2,3,4])"))

         (* Returning attvar must EITHER preserve constraint cleanly OR throw SWI's type_error(free_of_attvar,_) *)
         val wamDif = case findCase (wamAC, "attvar_dif_answer") of SOME v => normOut v | NONE => "<missing>"
         val () = check ("attvar dif answer preserves constraint or throws free_of_attvar (not silently leaked)",
                         wamDif = "ok(preserved,preserved,ok2)" orelse contains (wamDif, "free_of_attvar"))

         val wamFd = case findCase (wamAC, "attvar_clpfd_answer") of SOME v => normOut v | NONE => "<missing>"
         val () = check ("attvar clpfd answer preserves [1,3] or throws free_of_attvar (not instantiation_error)",
                         wamFd = "ok([1,3],[1,3])" orelse contains (wamFd, "free_of_attvar"))

         val wamPut = case findCase (wamAC, "attvar_put_attr_answer") of SOME v => normOut v | NONE => "<missing>"
         val () = check ("attvar put_attr answer preserves token or throws free_of_attvar (not lost)",
                         wamPut = "ok(ok(token),ok(token))" orelse contains (wamPut, "free_of_attvar"))
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 5. M25: Well-Founded Semantics (WFS) ---- *)

  fun testM25Wfs () =
    let
      val d = ensureSuiteData ()
      val ids = [
        "wfs_stratified",
        "wfs_odd_delays",
        "wfs_odd_drp",
        "wfs_odd_crp",
        "wfs_odd_tvs",
        "wfs_odd_get_residual",
        "wfs_2cycle_delays",
        "wfs_2cycle_drp",
        "wfs_2cycle_crp",
        "wfs_win_ground",
        "wfs_win_reverse_order",
        "wfs_win_nonground",
        "wfs_barber",
        "wfs_pos_simp_true",
        "wfs_neg_simp_false",
        "wfs_pos_simp_false",
        "wfs_mix_call_delays"
      ]
      val () = List.app (fn id => checkCaseAcrossBackends (d, id)) ids

      (* rprolog residual_goals/1 check *)
      val dir = mkTempDir "ext_tbl_rg"
    in
      (let
         val wamRg = runRprolog (10, dir, "wam_rg",
                                 ["--no-store", "--extensions=swi", plPath "m25_wfs.pl",
                                  "-g", "m25_run_residual_goals"])
         val rgVal =
           case findCase (parseCases (#stdout wamRg), "wfs_residual_goals") of
             SOME v => normOut v
           | NONE => "<missing>"
       in
         Expect.eq (fn s => s) ("WamInterp [wfs_residual_goals]", "[m25_odd]", fn () => rgVal)
       end)
      before rmTree dir
    end

  (* ---- 6. M26: Incremental Tabling, IDG, library(increval), & Composition ---- *)

  fun testM26Incremental () =
    let
      val d = ensureSuiteData ()
      val ids = [
        "incr_basic_crud",
        "incr_idg_api",
        "incr_layered",
        "increval_mutators",
        "increval_explicit_inval_prop",
        "incr_plus_subsumption",
        "incr_plus_wfs"
      ]
      val () = List.app (fn id => checkCaseAcrossBackends (d, id)) ids

      (* Isolated check for self-recursive explicit incr_invalidate_call re-evaluation *)
      val dir = mkTempDir "ext_tbl_selfreeval"
    in
      (let
         val swi = runSwipl (dir, "swi_self", plPath "m26_incremental.pl", "m26_run_self_reeval")
         val wam = runRprolog (5, dir, "wam_self",
                               ["--no-store", "--extensions=swi", plPath "m26_incremental.pl",
                                "-g", "m26_run_self_reeval"])
         val swiV = case findCase (parseCases (#stdout swi), "incr_self_reeval") of SOME v => normOut v | NONE => "<missing-swi>"
         val wamV =
           if not (#ok wam) then "<timeout-or-error>"
           else (case findCase (parseCases (#stdout wam), "incr_self_reeval") of SOME v => normOut v | NONE => "<missing>")
       in
         Expect.eq (fn s => s) ("WamInterp == swipl [incr_self_reeval]", swiV, fn () => wamV)
       end)
      before rmTree dir
    end

  val tests =
    Test.describe "prolog/ext/tabling" [
      Test.it "m24-variant-tabling" testM24Variant,
      Test.it "m24-answer-subsumption" testM24Subsumption,
      Test.it "m24-management-and-tables-lib" testM24ManageAndTablesLib,
      Test.it "m24-attvar-d14-and-strict-iso" testM24AttvarAndRejections,
      Test.it "m25-well-founded-semantics" testM25Wfs,
      Test.it "m26-incremental-idg-and-composition" testM26Incremental
    ]
end

structure ExtTablingMain = Main (struct val name = "prolog/ext/tabling" val tests = ExtTablingTest.tests end)
val () = ExtTablingMain.main ()
