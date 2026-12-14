(* Non-colliding `,commands` for the rscheme interactive REPL
   (docs/plans/language/scheme.md, D13 and M26).

   Handles `,help`, `,load`, `,import`, `,expand`, `,expand1`, `,core`,
   `,language`, `,ext`, `,time`, `,stats`, `,keys`, `,color`, `,clear`, `,quit`,
   and reserves clean stubs/hooks for M27's `,trace`, `,untrace`, `,break`,
   `,unbreak`, and `,bt`. *)
structure ReplCommands =
struct
  structure O = ScmOptions
  structure D = ScmDialect
  structure Da = ScmDatum
  structure R = ScmReader
  structure P = ScmPrint
  structure Stx = ScmSyntaxObj
  structure Ex = ScmExpand
  structure Lib = ScmLibrary
  structure C = ScmCore
  structure CT = ScmCoreText
  structure I = ScmInterp

  datatype result =
      CmdOk
    | CmdError
    | CmdQuit

  fun trim (s : string) : string =
    let
      val sub = Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s))
    in
      Substring.string sub
    end

  fun splitWords (s : string) : string list =
    String.tokens Char.isSpace s

  fun splitCsv (s : string) : string list =
    List.filter (fn x => x <> "") (String.fields (fn c => c = #",") s)

  fun keysName LineEdit.Emacs = "emacs"
    | keysName LineEdit.Vi = "vi"

  fun colorName Color.Always = "always"
    | colorName Color.Never = "never"
    | colorName Color.WhenTerminal = "auto"

  fun stripQuotes (s : string) : string =
    let val t = trim s in
      if String.size t >= 2
         andalso String.sub (t, 0) = #"\""
         andalso String.sub (t, String.size t - 1) = #"\""
      then String.substring (t, 1, String.size t - 2)
      else t
    end

  fun suppressPrefix (sess : ReplSession.session) : bool =
    !(#quiet sess) andalso not (ReplFront.isTty ())

  fun fmtMs (t : Time.time) : string =
    let
      val us = Time.toMicroseconds t
      val msInt = LargeInt.div (us, 1000)
      val frac = LargeInt.mod (us, 1000)
      fun pad3 n =
        let val s = LargeInt.toString n in
          if String.size s = 1 then "00" ^ s
          else if String.size s = 2 then "0" ^ s
          else s
        end
    in
      LargeInt.toString msInt ^ "." ^ pad3 frac
    end

  fun showHelpOverview () : unit =
    ReplFront.out
      (ReplFront.paint "help" "rscheme Interactive REPL Help" ^ "\n\n" ^
       ReplFront.paint "strong" "Expressions & Editing:" ^ "\n" ^
       "  Enter any Scheme expression or definition (multi-line S-expressions supported).\n" ^
       "  Previous results are bound to $1, $2, ... and cross-prompt call/cc works.\n" ^
       "  Tab completes bindings, libraries, file paths, and ,commands.\n\n" ^
       ReplFront.paint "strong" "Evaluation & Inspection Commands:" ^ "\n" ^
       "  ,help [TOPIC]         show this help or topic details\n" ^
       "  ,load FILE            load and evaluate a Scheme source file\n" ^
       "  ,import SPEC          import a library (e.g. ,import (scheme write))\n" ^
       "  ,expand EXPR          fully macro-expand EXPR and print syntax\n" ^
       "  ,expand1 EXPR         perform one macro-expansion step on EXPR\n" ^
       "  ,core EXPR            compile EXPR to ScmCore IR and print it\n" ^
       "  ,time EXPR            evaluate EXPR and print steps, CPU, and wall time\n" ^
       "  ,stats                show current session and interpreter statistics\n\n" ^
       ReplFront.paint "strong" "Dialect & Terminal Commands:" ^ "\n" ^
       "  ,language [LANG]      show or switch standard (ieee|r4rs|r5rs|r6rs|r7rs-small)\n" ^
       "  ,ext [EXTS]           show or update extensions (none|srfi|srfi-N|r4rs-macros|+E|-E)\n" ^
       "  ,keys [emacs|vi]      show or switch line-editing keymap\n" ^
       "  ,color [auto|always|never]  show or change color output mode\n" ^
       "  ,clear                clear the terminal screen\n" ^
       "  ,quit  (,q)           exit the REPL\n\n" ^
       ReplFront.paint "strong" "Interactive Debugger Commands:" ^ "\n" ^
       "  ,trace [PROC...]      trace procedure calls/returns or list traced procedures\n" ^
       "  ,untrace [PROC...]    stop tracing named procedures (or all)\n" ^
       "  ,break [PROC...]      set breakpoint on procedure(s) or list breakpoints\n" ^
       "  ,unbreak [PROC...]    clear procedure breakpoint(s) (or all)\n" ^
       "  ,bt                   show active continuation frames and 64-entry tail-call ring\n" ^
       "  ,debug [on|off]       show or toggle debug-on-uncaught-exception\n")

  fun showHelpTopic (topic : string) : bool =
    let
      val t = String.map Char.toLower (trim topic)
      val desc =
        case t of
          "load" => SOME (",load FILE", "Read, expand, and evaluate all forms from FILE in the live REPL session.")
        | "import" => SOME (",import SPEC", "Import library bindings into the live REPL (e.g. ,import (scheme write) or ,import (only (rnrs lists) filter)).")
        | "expand" => SOME (",expand EXPR", "Fully macro-expand EXPR using the live Flatt sets-of-scopes expander without executing it.")
        | "expand1" => SOME (",expand1 EXPR", "Perform a single outermost macro-expansion step on EXPR.")
        | "core" => SOME (",core EXPR", "Macro-expand EXPR, fix letrec*, convert assignments, and print ScmCore S-expression IR.")
        | "language" => SOME (",language [ieee|r4rs|r5rs|r6rs|r7rs-small]", "Inspect or switch the active Scheme standard and re-initialize the REPL environment while keeping $1/$2 history.")
        | "ext" => SOME (",ext [none|srfi|srfi-N|r4rs-macros|+EXT|-EXT]", "Inspect or toggle opt-in extensions (e.g. ,ext +srfi-1 or ,ext none).")
        | "time" => SOME (",time EXPR", "Evaluate EXPR and display ScmInterp step count, CPU time, and real wall time.")
        | "stats" => SOME (",stats", "Show active language, phasing, extensions, loaded libraries, definitions, result count, and tail-call trace depth.")
        | "keys" => SOME (",keys [emacs|vi]", "Switch LineEdit key bindings between Emacs (default) and Vi modes.")
        | "color" => SOME (",color [auto|always|never]", "Set terminal ANSI colorization mode.")
        | "clear" => SOME (",clear", "Clear the terminal screen.")
        | "quit" => SOME (",quit  |  ,q", "Exit the rscheme interactive REPL.")
        | "q" => SOME (",quit  |  ,q", "Exit the rscheme interactive REPL.")
        | "trace" => SOME (",trace [PROC...]", "Enable indented call/return tracing on PROC... (or list traced procedures).")
        | "untrace" => SOME (",untrace [PROC...]", "Disable tracing for named procedures (or all when omitted).")
        | "break" => SOME (",break [PROC...]", "Set breakpoint(s) on named procedures entering [debug N] > (or list active).")
        | "unbreak" => SOME (",unbreak [PROC...]", "Clear named procedure breakpoint(s) (or all when omitted).")
        | "bt" => SOME (",bt", "Display active continuation frames and the bounded 64-entry tail-call trace ring.")
        | "backtrace" => SOME (",bt", "Display active continuation frames and the bounded 64-entry tail-call trace ring.")
        | "debug" => SOME (",debug [on|off]", "Show or toggle automatic entry into [debug N] > on uncaught exceptions.")
        | "call/cc" => SOME ("Cross-prompt call/cc", "Continuations captured with call/cc in one prompt remain invokable across later REPL prompts, preserving dynamic-wind winders.")
        | "commands" => (showHelpOverview (); SOME ("", ""))
        | _ => NONE
    in
      case desc of
        NONE => false
      | SOME ("", "") => true
      | SOME (syn, body) =>
          (ReplFront.out (ReplFront.paint "help" syn ^ "\n  " ^ body ^ "\n");
           true)
    end

  fun runLoad (sess : ReplSession.session, argStr : string) : result =
    let val path = stripQuotes argStr in
      if path = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,load FILE" ^ "\n");
         CmdError)
      else
        let
          val () = ReplDebug.prepareEval sess
          val out =
            (ReplSession.loadFile (sess, path) before ReplDebug.finishEval sess)
            handle e => (ReplDebug.finishEval sess; raise e)
        in
          case out of
            I.Done v =>
              (ReplPrint.printResult (sess, v, suppressPrefix sess);
               if not (!(#quiet sess)) then
                 ReplFront.out (ReplFront.paint "repl.ui" (";; loaded " ^ path) ^ "\n")
               else ();
               CmdOk)
          | I.Uncaught ex =>
              (ReplFront.err (ReplFront.paint "repl.exception" ";; uncaught exception: "
                              ^ ReplPrint.formatValue (sess, ex) ^ "\n");
               CmdError)
          | I.StepLimit =>
              (ReplFront.err (ReplFront.paint "error" ";; step limit exceeded\n");
               CmdError)
        end
    end

  fun runImport (sess : ReplSession.session, argStr : string) : result =
    let
      val trimmed = trim argStr
      val cfg = ReplSession.dialectConfig sess
      val std = #std cfg
    in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,import SPEC..." ^ "\n");
         CmdError)
      else if std <> D.R7rsSmall andalso std <> D.R6rs then
        (ReplFront.err (ReplFront.paint "error" ("libraries are not supported in " ^ D.stdName std ^ " mode") ^ "\n");
         CmdError)
      else
        let
          val spanned = R.readSpanned (cfg, "<repl>", trimmed)
          val impStxs =
            case spanned of
              [] => []
            | first :: _ =>
                (case Da.toDatum first of
                   Da.DPair _ => List.map Stx.fromSpanned spanned
                 | _ => [Stx.makeList (List.map Stx.fromSpanned spanned, Da.spanOf first)])
          val impSets = List.map (fn s => Lib.parseImportSet (cfg, s)) impStxs
        in
          ReplSession.importSets (sess, impSets);
          if not (!(#quiet sess)) then
            ReplFront.out (ReplFront.paint "repl.ui" (";; imported " ^ trimmed) ^ "\n")
          else ();
          CmdOk
        end
    end

  fun runExpand (sess : ReplSession.session, argStr : string, singleStep : bool) : result =
    let
      val trimmed = trim argStr
      val cfg = ReplSession.dialectConfig sess
      val std = #std cfg
    in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" (if singleStep then "usage: ,expand1 EXPR" else "usage: ,expand EXPR") ^ "\n");
         CmdError)
      else
        let
          val spanned = R.readSpanned (cfg, "<repl>", trimmed)
          val stxs = List.map Stx.fromSpanned spanned
          val env = !(#expEnv sess)
        in
          if null stxs then CmdOk
          else
            (List.app (fn stx =>
               let
                 val outStx =
                   if singleStep then #1 (Ex.expand1 (env, stx))
                   else Ex.expandToSyntax (env, stx)
               in
                 ReplFront.out (P.formatDatumFor std P.Write (Stx.syntaxToDatum outStx) ^ "\n")
               end) stxs;
             CmdOk)
        end
    end

  fun runCore (sess : ReplSession.session, argStr : string) : result =
    let
      val trimmed = trim argStr
      val cfg = ReplSession.dialectConfig sess
    in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,core EXPR" ^ "\n");
         CmdError)
      else
        let
          val spanned = R.readSpanned (cfg, "<repl>", trimmed)
          val stxs = List.map Stx.fromSpanned spanned
          val res = Ex.expand (!(#expEnv sess), stxs)
          val conv = ScmAssignConv.convertProgram (ScmLetrec.fixProgram (#program res))
        in
          ReplFront.out (CT.show conv ^ "\n");
          CmdOk
        end
    end

  fun showLanguageInfo (sess : ReplSession.session) : unit =
    let
      val opts = ReplSession.currentOpts sess
      val ph = case #phasing opts of D.Explicit => "explicit" | D.Implicit => "implicit"
    in
      ReplFront.out
        (ReplFront.paint "repl.ui" (";; language: " ^ D.stdName (#std opts)
                                    ^ ", phasing: " ^ ph
                                    ^ ", ext: " ^ O.canonicalExtString opts) ^ "\n")
    end

  fun runLanguage (sess : ReplSession.session, args : string list) : result =
    case args of
      [] => (showLanguageInfo sess; CmdOk)
    | [lang] =>
        (case D.parseStd lang of
           SOME newStd =>
             (ReplSession.setLanguage (sess, newStd);
              if not (!(#quiet sess)) then showLanguageInfo sess else ();
              CmdOk)
         | NONE =>
             (ReplFront.err (ReplFront.paint "error"
                ("unknown language: " ^ lang ^ " (valid: ieee, r4rs, r5rs, r6rs, r7rs-small)") ^ "\n");
              CmdError))
    | _ =>
        (ReplFront.err (ReplFront.paint "error" "usage: ,language [ieee|r4rs|r5rs|r6rs|r7rs-small]" ^ "\n");
         CmdError)

  fun runExt (sess : ReplSession.session, args : string list) : result =
    case args of
      [] => (showLanguageInfo sess; CmdOk)
    | _ =>
        let
          val opts0 = ReplSession.currentOpts sess
          val curSrfis = ref (#srfi (#exts opts0))
          val curR4Mac = ref (#r4rsMacros (#exts opts0))
          val ok = ref true
          val tokens = List.concat (List.map splitCsv args)

          fun sortUniqueInts xs = O.sortUniqueInts xs

          fun applyTok tok =
            if tok = "none" orelse tok = "clear" then
              (curSrfis := []; curR4Mac := false)
            else if String.isPrefix "+" tok then
              let val sub = String.extract (tok, 1, NONE)
                  val (sfs', r4') = O.parseExtToken (sub, !curSrfis, !curR4Mac)
              in
                curSrfis := sfs';
                curR4Mac := r4'
              end
            else if String.isPrefix "-" tok then
              let val sub = String.extract (tok, 1, NONE) in
                if sub = "r4rs-macros" then curR4Mac := false
                else if sub = "srfi" then curSrfis := []
                else
                  let val (rem, _) = O.parseExtToken (sub, [], false) in
                    curSrfis := List.filter (fn n => not (List.exists (fn r => r = n) rem)) (!curSrfis)
                  end
              end
            else
              let val (sfs', r4') = O.parseExtToken (tok, !curSrfis, !curR4Mac) in
                curSrfis := sfs';
                curR4Mac := r4'
              end
        in
          (List.app applyTok tokens)
          handle O.Usage msg =>
            (ReplFront.err (ReplFront.paint "error" msg ^ "\n");
             ok := false);
          if !ok then
            (ReplSession.setExtensions (sess, {srfi = sortUniqueInts (!curSrfis), r4rsMacros = !curR4Mac});
             if not (!(#quiet sess)) then showLanguageInfo sess else ();
             CmdOk)
          else CmdError
        end

  fun runTime (sess : ReplSession.session, argStr : string) : result =
    let val trimmed = trim argStr in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,time EXPR" ^ "\n");
         CmdError)
      else
        let
          val cpuTimer = Timer.startCPUTimer ()
          val wallStart = Time.now ()
          val () = ReplDebug.prepareEval sess
          val out =
            (ReplSession.evalText (sess, "<repl>", trimmed) before ReplDebug.finishEval sess)
            handle e => (ReplDebug.finishEval sess; raise e)
          val wallElapsed = Time.- (Time.now (), wallStart)
          val {usr, sys} = Timer.checkCPUTimer cpuTimer
          val cpuElapsed = Time.+ (usr, sys)
          val steps = I.stepsUsed (#vm sess)
          val statsLine =
            ";; " ^ Int.toString steps ^ " steps, "
            ^ fmtMs cpuElapsed ^ " ms CPU, "
            ^ fmtMs wallElapsed ^ " ms real\n"
        in
          case out of
            I.Done v =>
              (ReplPrint.printResult (sess, v, suppressPrefix sess);
               ReplFront.out (ReplFront.paint "repl.timing" statsLine);
               CmdOk)
          | I.Uncaught ex =>
              (ReplFront.err (ReplFront.paint "repl.exception" ";; uncaught exception: "
                              ^ ReplPrint.formatValue (sess, ex) ^ "\n");
               ReplFront.out (ReplFront.paint "repl.timing" statsLine);
               CmdError)
          | I.StepLimit =>
              (ReplFront.err (ReplFront.paint "error" ";; step limit exceeded\n");
               ReplFront.out (ReplFront.paint "repl.timing" statsLine);
               CmdError)
        end
    end

  fun runStats (sess : ReplSession.session) : result =
    let
      val opts = ReplSession.currentOpts sess
      val loadedLibCnt = List.length (StringMap.listItems (!(#loadedLibs sess)))
      val topDefCnt = List.length (StringMap.listItems (!(#topSlots sess)))
      val resCnt = List.length (!(#resultHistory sess))
      val lastSteps = I.stepsUsed (#vm sess)
      val tailCnt = List.length (I.tailTrace (#vm sess))
    in
      ReplFront.out
        (ReplFront.paint "repl.ui"
           (";; language: " ^ D.stdName (#std opts) ^ "\n"
            ^ ";; extensions: " ^ O.canonicalExtString opts ^ "\n"
            ^ ";; loaded libraries: " ^ Int.toString loadedLibCnt ^ "\n"
            ^ ";; top-level definitions: " ^ Int.toString topDefCnt ^ "\n"
            ^ ";; saved results: " ^ Int.toString resCnt ^ "\n"
            ^ ";; last eval steps: " ^ Int.toString lastSteps ^ "\n"
            ^ ";; tail-call trace ring: " ^ Int.toString tailCnt ^ " entries\n"));
      CmdOk
    end

  fun runBacktrace (sess : ReplSession.session) : result =
    (ReplDebug.printBacktrace (sess, !ReplDebug.activeFrames, 0, I.tailTrace (#vm sess));
     CmdOk)

  fun runTraceCmd (sess : ReplSession.session, args : string list, remove : bool) : result =
    if remove then
      (ReplDebug.removeTrace (sess, args);
       if null args then
         ReplFront.out (ReplFront.paint "repl.ui" ";; cleared all traced procedures\n")
       else
         ReplDebug.showTraced sess;
       CmdOk)
    else if null args then
      (ReplDebug.showTraced sess; CmdOk)
    else
      (ReplDebug.addTrace (sess, args);
       ReplDebug.showTraced sess;
       CmdOk)

  fun runBreakCmd (sess : ReplSession.session, args : string list, remove : bool) : result =
    if remove then
      (ReplDebug.removeBreak (sess, args);
       if null args then
         ReplFront.out (ReplFront.paint "repl.ui" ";; cleared all breakpoints\n")
       else
         ReplDebug.showBreaks sess;
       CmdOk)
    else if null args then
      (ReplDebug.showBreaks sess; CmdOk)
    else
      (ReplDebug.addBreak (sess, args);
       ReplDebug.showBreaks sess;
       CmdOk)

  fun runDebugCmd (sess : ReplSession.session, args : string list) : result =
    case args of
      [] =>
        (ReplFront.out (ReplFront.paint "repl.ui"
           (";; debug-on-exception: " ^ (if !(#debugOnException sess) then "on" else "off") ^ "\n"));
         CmdOk)
    | ["on"] =>
        (#debugOnException sess := true;
         ReplDebug.syncHooks sess;
         ReplFront.out (ReplFront.paint "repl.ui" ";; debug-on-exception: on\n");
         CmdOk)
    | ["off"] =>
        (#debugOnException sess := false;
         ReplDebug.syncHooks sess;
         ReplFront.out (ReplFront.paint "repl.ui" ";; debug-on-exception: off\n");
         CmdOk)
    | _ =>
        (ReplFront.err (ReplFront.paint "error" "usage: ,debug [on|off]\n");
         CmdError)

  fun run (sess : ReplSession.session, line : string) : result =
    case ReplScan.splitCommand line of
      NONE => CmdOk
    | SOME (cmd, argStr) =>
        let val args = splitWords argStr in
          case cmd of
            ",quit" => CmdQuit
          | ",q" => CmdQuit
          | ",clear" =>
              (if ReplFront.isBasic () then ReplFront.out "\n"
               else Device.write "\027[2J\027[H";
               CmdOk)
          | ",help" =>
              (case args of
                 [] => (showHelpOverview (); CmdOk)
               | _ =>
                   let val topic = String.concatWith " " args in
                     if showHelpTopic topic then CmdOk
                     else
                       (ReplFront.out (ReplFront.paint "repl.ui" (";; no help available for '" ^ topic ^ "'") ^ "\n");
                        CmdOk)
                   end)
          | ",h" =>
              (case args of
                 [] => (showHelpOverview (); CmdOk)
               | _ =>
                   let val topic = String.concatWith " " args in
                     ignore (showHelpTopic topic);
                     CmdOk
                   end)
          | ",load" => runLoad (sess, argStr)
          | ",import" => runImport (sess, argStr)
          | ",expand" => runExpand (sess, argStr, false)
          | ",expand1" => runExpand (sess, argStr, true)
          | ",core" => runCore (sess, argStr)
          | ",language" => runLanguage (sess, args)
          | ",lang" => runLanguage (sess, args)
          | ",ext" => runExt (sess, args)
          | ",time" => runTime (sess, argStr)
          | ",stats" => runStats sess
          | ",bt" => runBacktrace sess
          | ",backtrace" => runBacktrace sess
          | ",trace" => runTraceCmd (sess, args, false)
          | ",untrace" => runTraceCmd (sess, args, true)
          | ",break" => runBreakCmd (sess, args, false)
          | ",unbreak" => runBreakCmd (sess, args, true)
          | ",debug" => runDebugCmd (sess, args)
          | ",keys" =>
              (case args of
                 [] =>
                   (ReplFront.out (ReplFront.paint "repl.ui" (";; keys: " ^ keysName (ReplFront.getKeys ())) ^ "\n");
                    CmdOk)
               | ["emacs"] =>
                   (ReplFront.setKeys LineEdit.Emacs;
                    ReplFront.out (ReplFront.paint "repl.ui" ";; keys set to emacs\n");
                    CmdOk)
               | ["vi"] =>
                   (ReplFront.setKeys LineEdit.Vi;
                    ReplFront.out (ReplFront.paint "repl.ui" ";; keys set to vi\n");
                    CmdOk)
               | _ =>
                   (ReplFront.err (ReplFront.paint "error" "usage: ,keys [emacs|vi]" ^ "\n");
                    CmdError))
          | ",color" =>
              (case args of
                 [] =>
                   (ReplFront.out (ReplFront.paint "repl.ui" (";; color: " ^ colorName (ReplFront.getColorChoice ())) ^ "\n");
                    CmdOk)
               | [w] =>
                   (case Color.choiceNamed w of
                      SOME c =>
                        (ReplFront.setColorChoice c;
                         ReplFront.out (ReplFront.paint "repl.ui" (";; color set to " ^ colorName c) ^ "\n");
                         CmdOk)
                    | NONE =>
                        (ReplFront.err (ReplFront.paint "error" "usage: ,color [auto|always|never]" ^ "\n");
                         CmdError))
               | _ =>
                   (ReplFront.err (ReplFront.paint "error" "usage: ,color [auto|always|never]" ^ "\n");
                    CmdError))
          | _ =>
              (ReplFront.err (ReplFront.paint "error" ("unknown command: " ^ cmd ^ " (try ,help)") ^ "\n");
               CmdError)
        end
end
