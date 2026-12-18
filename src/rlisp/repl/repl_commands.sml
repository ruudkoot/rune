(* Non-colliding `,commands` for the rlisp interactive REPL
   (docs/plans/language/lisp.md, D13, D15, M29, and M30).

   Handles `,help`, `,quit`/`,exit`, `,in-package`/`,pkg`, `,cd`, `,pwd`,
   `,load`, `,compile-file`, `,macroexpand`/`,me1`, `,core`, `,describe`,
   `,apropos`, `,time`, `,features`, `,stats`, `,trace`, `,untrace`, `,step`,
   `,restarts`, `,bt`/`,backtrace`, `,frame`, `,locals`, `,eval`, `,keys`,
   `,color`, and `,clear`. *)
structure ReplCommands =
struct
  structure O = ClOptions
  structure U = ClUnits
  structure Lib = ClLibrary
  structure P = ClPackage
  structure R = ClReader
  structure Pr = ClPrint
  structure Ex = ClExpand
  structure C = ClCore
  structure CT = ClCoreText
  structure I = ClInterp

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

  fun stripQuotes (s : string) : string =
    let val t = trim s in
      if String.size t >= 2
         andalso String.sub (t, 0) = #"\""
         andalso String.sub (t, String.size t - 1) = #"\""
      then String.substring (t, 1, String.size t - 2)
      else t
    end

  fun keysName LineEdit.Emacs = "emacs"
    | keysName LineEdit.Vi = "vi"

  fun colorName Color.Always = "always"
    | colorName Color.Never = "never"
    | colorName Color.WhenTerminal = "auto"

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
      (ReplFront.paint "help" "rlisp Interactive REPL Help" ^ "\n\n" ^
       ReplFront.paint "strong" "Expressions & Editing:" ^ "\n" ^
       "  Enter any ANSI Common Lisp expression or definition (multi-line supported).\n" ^
       "  History variables: -, +, ++, +++, *, **, ***, /, //, ///.\n" ^
       "  Tab completes symbols in *package*, pkg:ext, pkg::int, :keywords, paths, and ,commands.\n\n" ^
       ReplFront.paint "strong" "Package, Files & Inspection Commands:" ^ "\n" ^
       "  ,help [TOPIC]         show this help or topic details\n" ^
       "  ,in-package PKG (,pkg) show or switch active *package*\n" ^
       "  ,cd [DIR] / ,pwd      change or print working directory\n" ^
       "  ,load FILE            load and evaluate a Common Lisp source file\n" ^
       "  ,compile-file FILE    compile FILE to a portable .rlf FASL unit\n" ^
       "  ,macroexpand FORM     fully macro-expand FORM and print result\n" ^
       "  ,me1 FORM             perform one macro-expansion step on FORM\n" ^
       "  ,core FORM            expand FORM to ClCore IR and print it\n" ^
       "  ,describe FORM        evaluate FORM and describe the resulting object\n" ^
       "  ,apropos STR [PKG]    search symbols matching STR\n" ^
       "  ,time FORM            evaluate FORM and print steps, CPU, and wall time\n" ^
       "  ,features             print active *features*\n" ^
       "  ,stats                show session and interpreter statistics\n\n" ^
       ReplFront.paint "strong" "Debugger, Tracing & Terminal Commands:" ^ "\n" ^
       "  ,trace [FN...]        trace calls/returns or list traced functions\n" ^
       "  ,untrace [FN...]      stop tracing named functions (or all)\n" ^
       "  ,step FORM            evaluate FORM under the interactive stepper\n" ^
       "  ,restarts             list currently active restarts\n" ^
       "  ,bt  (,backtrace)     show active call-stack frames\n" ^
       "  ,frame N / ,locals    select or inspect stack frames\n" ^
       "  ,eval FORM            evaluate FORM\n" ^
       "  ,keys [emacs|vi]      show or switch line-editing keymap\n" ^
       "  ,color [auto|always|never]  show or change color output mode\n" ^
       "  ,clear                clear the terminal screen\n" ^
       "  ,quit  (,q, ,exit)    exit the REPL\n")

  fun showHelpTopic (topic : string) : bool =
    let
      val t = String.map Char.toLower (trim topic)
      val desc =
        case t of
          "load" => SOME (",load FILE", "Read, expand, and evaluate all forms from FILE in the live REPL session.")
        | "compile-file" => SOME (",compile-file FILE [OUT]", "Compile FILE.lisp into a portable .rlf FASL file.")
        | "in-package" => SOME (",in-package PKG  |  ,pkg [PKG]", "Display or switch the active Common Lisp package (*package*).")
        | "pkg" => SOME (",in-package PKG  |  ,pkg [PKG]", "Display or switch the active Common Lisp package (*package*).")
        | "cd" => SOME (",cd [DIR]", "Change the current working directory (defaults to $HOME when omitted).")
        | "pwd" => SOME (",pwd", "Print the current working directory.")
        | "macroexpand" => SOME (",macroexpand FORM", "Fully macro-expand FORM in the active expander environment.")
        | "me1" => SOME (",macroexpand1 FORM  |  ,me1 FORM", "Perform a single macro-expansion step on FORM.")
        | "macroexpand1" => SOME (",macroexpand1 FORM  |  ,me1 FORM", "Perform a single macro-expansion step on FORM.")
        | "expand" => SOME (",macroexpand FORM", "Fully macro-expand FORM in the active expander environment.")
        | "core" => SOME (",core FORM", "Expand FORM into ClCore S-expression IR and print it.")
        | "describe" => SOME (",describe FORM", "Evaluate FORM and print detailed information about the object.")
        | "apropos" => SOME (",apropos STR [PKG]", "List all symbols whose names contain STR (case-insensitive).")
        | "time" => SOME (",time FORM", "Evaluate FORM and display ClInterp step count, CPU time, and wall time.")
        | "features" => SOME (",features", "Print the active *features* list for the current dialect and extensions.")
        | "stats" => SOME (",stats", "Show active dialect, extensions, package, loaded files, and traced functions.")
        | "trace" => SOME (",trace [FN...]", "Enable indented call/return tracing for FN... (or list traced functions).")
        | "untrace" => SOME (",untrace [FN...]", "Disable tracing for named functions (or all when omitted).")
        | "step" => SOME (",step FORM", "Evaluate FORM interactively (s=step-into, n=step-over, c=continue, q=abort).")
        | "restarts" => SOME (",restarts", "Display active restarts in the live interpreter.")
        | "bt" => SOME (",bt  |  ,backtrace", "Display active call-stack frames.")
        | "backtrace" => SOME (",bt  |  ,backtrace", "Display active call-stack frames.")
        | "frame" => SOME (",frame N", "Select stack frame N inside the debugger.")
        | "locals" => SOME (",locals", "Show lexical local bindings in the selected debugger frame.")
        | "eval" => SOME (",eval FORM", "Evaluate FORM (inside the selected frame when debugging).")
        | "keys" => SOME (",keys [emacs|vi]", "Switch LineEdit key bindings between Emacs and Vi modes.")
        | "color" => SOME (",color [auto|always|never]", "Set terminal ANSI colorization mode.")
        | "clear" => SOME (",clear", "Clear the terminal screen.")
        | "quit" => SOME (",quit  |  ,q  |  ,exit", "Exit the rlisp interactive REPL.")
        | "q" => SOME (",quit  |  ,q  |  ,exit", "Exit the rlisp interactive REPL.")
        | "exit" => SOME (",quit  |  ,q  |  ,exit", "Exit the rlisp interactive REPL.")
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

  fun parsePkgDesignator (raw : string) : string =
    let
      val t = stripQuotes raw
      val t2 = if String.isPrefix ":" t then String.extract (t, 1, NONE) else t
    in
      if String.isPrefix "|" t2 andalso String.isSuffix "|" t2 andalso String.size t2 >= 2 then
        String.substring (t2, 1, String.size t2 - 2)
      else t2
    end

  fun runInPackage (sess : ReplSession.session, argStr : string) : result =
    let val trimmed = trim argStr in
      if trimmed = "" then
        let
          val pkg = ReplSession.currentPackage sess
          val nm = Option.getOpt (P.packageName pkg, "CL-USER")
          val nicks = P.packageNicknames pkg
          val nickPart =
            if null nicks then ""
            else " (nicknames: " ^ String.concatWith ", " nicks ^ ")"
        in
          ReplFront.out (ReplFront.paint "repl.ui" ("; *package* = " ^ nm ^ nickPart ^ "\n"));
          CmdOk
        end
      else
        let val target = parsePkgDesignator trimmed in
          if ReplSession.setPackage (sess, target) then
            (if not (!(#quiet sess)) then
               ReplFront.out (ReplFront.paint "repl.ui"
                 ("; switched package to " ^ ReplSession.packagePromptName sess ^ "\n"))
             else ();
             CmdOk)
          else
            (ReplFront.err (ReplFront.paint "error" ("no such package: " ^ target ^ "\n"));
             CmdError)
        end
    end

  fun runCd (argStr : string) : result =
    let
      val target =
        let val t = stripQuotes argStr in
          if t = "" then
            Option.getOpt (OS.Process.getEnv "HOME", ".")
          else t
        end
    in
      OS.FileSys.chDir target;
      ReplFront.out (ReplFront.paint "repl.ui" ("; " ^ OS.FileSys.getDir () ^ "\n"));
      CmdOk
    end
    handle OS.SysErr (msg, _) =>
      (ReplFront.err (ReplFront.paint "error" ("cd: " ^ msg ^ "\n"));
       CmdError)

  fun runPwd () : result =
    (ReplFront.out (OS.FileSys.getDir () ^ "\n");
     CmdOk)

  fun runLoad (sess : ReplSession.session, argStr : string) : result =
    let val path = stripQuotes argStr in
      if path = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,load FILE\n");
         CmdError)
      else
        case ReplSession.loadFile (sess, path) of
          I.Done vs =>
            (ReplPrint.printValues (sess, vs);
             if not (!(#quiet sess)) then
               ReplFront.out (ReplFront.paint "repl.ui" ("; loaded " ^ path ^ "\n"))
             else ();
             CmdOk)
        | I.Uncaught cond =>
            (ReplFront.err (ReplFront.paint "repl.exception"
               ("; uncaught condition: " ^ ReplPrint.conditionTypeName (sess, cond)
                ^ ": " ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
             CmdError)
        | I.StepLimit =>
            (ReplFront.err (ReplFront.paint "error" "; step limit exceeded\n");
             CmdError)
    end

  fun defaultFaslPath (inFile : string) : string =
    case OS.Path.splitBaseExt inFile of
      {base, ...} => base ^ ".rlf"

  fun runCompileFile (sess : ReplSession.session, argStr : string) : result =
    case splitWords (trim argStr) of
      [] =>
        (ReplFront.err (ReplFront.paint "error" "usage: ,compile-file FILE [OUT.rlf]\n");
         CmdError)
    | [fArg] =>
        let
          val inPath = stripQuotes fArg
          val outPath = defaultFaslPath inPath
        in
          U.compileToFasl (ReplSession.currentOpts sess, #progName sess, inPath, outPath);
          ReplFront.out (ReplFront.paint "repl.ui" ("; wrote " ^ outPath ^ "\n"));
          CmdOk
        end
    | [fArg, oArg] =>
        let
          val inPath = stripQuotes fArg
          val outPath = stripQuotes oArg
        in
          U.compileToFasl (ReplSession.currentOpts sess, #progName sess, inPath, outPath);
          ReplFront.out (ReplFront.paint "repl.ui" ("; wrote " ^ outPath ^ "\n"));
          CmdOk
        end
    | _ =>
        (ReplFront.err (ReplFront.paint "error" "usage: ,compile-file FILE [OUT.rlf]\n");
         CmdError)

  fun runMacroexpand (sess : ReplSession.session, argStr : string, singleStep : bool) : result =
    let val trimmed = trim argStr in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error"
           (if singleStep then "usage: ,me1 FORM\n" else "usage: ,macroexpand FORM\n"));
         CmdError)
      else
        let
          val () = ReplSession.syncReaderAndExpander sess
          val rCfg = ReplSession.readerConfig sess
          val pCfg = Pr.defaultConfig (SOME (ReplSession.pkgRegistry sess),
                                       SOME (ReplSession.currentPackage sess))
          val forms = R.readAll (rCfg, "<repl>", trimmed)
          val env = !(#expEnv sess)
        in
          List.app (fn spForm =>
            let
              val (expanded, did) =
                if singleStep then Ex.macroexpand1 (env, spForm)
                else Ex.macroexpand (env, spForm)
              val txt = Pr.writeSpannedToString pCfg expanded
            in
              ReplFront.out (txt ^ "\n");
              if not (!(#quiet sess)) then
                ReplFront.out (ReplFront.paint "repl.ui"
                  ("; " ^ (if did then "T" else "NIL") ^ "\n"))
              else ()
            end) forms;
          CmdOk
        end
    end

  fun runCore (sess : ReplSession.session, argStr : string) : result =
    let val trimmed = trim argStr in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,core FORM\n");
         CmdError)
      else
        let
          val () = ReplSession.syncReaderAndExpander sess
          val forms = R.readAll (ReplSession.readerConfig sess, "<repl>", trimmed)
          val res = Ex.expandCompileFile (!(#expEnv sess), forms)
        in
          ReplFront.out (CT.toString (#program res) ^ "\n");
          CmdOk
        end
    end

  fun describeValue (sess : ReplSession.session, v : I.value) : unit =
    let
      val vm = ReplSession.currentVm sess
      val descFnOpt = I.getFun (vm, C.FunSym {pkg = SOME "COMMON-LISP", name = "DESCRIBE"})
      val handledByLisp =
        case descFnOpt of
          NONE => false
        | SOME descFn =>
            (case I.apply (vm, descFn, [v]) of
               I.Done _ => true
             | _ => false)
    in
      if handledByLisp then ()
      else
        let
          val txt = ReplPrint.formatValue (sess, v)
        in
          ReplFront.out (txt ^ "\n");
          case v of
            I.VNil => ReplFront.out "  [symbol NIL / empty list / boolean false]\n"
          | I.VT => ReplFront.out "  [symbol T / boolean true]\n"
          | I.VFix z => ReplFront.out ("  [integer " ^ LargeInt.toString z ^ "]\n")
          | I.VRat _ => ReplFront.out "  [ratio]\n"
          | I.VSFloat _ => ReplFront.out "  [single-float]\n"
          | I.VDFloat _ => ReplFront.out "  [double-float]\n"
          | I.VComp _ => ReplFront.out "  [complex]\n"
          | I.VChar cp => ReplFront.out ("  [character code " ^ Int.toString cp ^ "]\n")
          | I.VSym {pkg, name, uninterned, ...} =>
              (ReplFront.out ("  [symbol name=" ^ name
                              ^ ", package=" ^ Option.getOpt (pkg, if uninterned then "<uninterned>" else "<none>")
                              ^ "]\n");
               case pkg of
                 SOME pn =>
                   let val sr = {pkg = SOME pn, name = name} in
                     (case I.getSpecial (vm, sr) of
                        SOME sv => ReplFront.out ("  value: " ^ ReplPrint.formatValue (sess, sv) ^ "\n")
                      | NONE => ());
                     (case I.getFun (vm, C.FunSym sr) of
                        SOME fv => ReplFront.out ("  function: " ^ ReplPrint.formatValue (sess, fv) ^ "\n")
                      | NONE => ())
                   end
               | NONE => ())
          | I.VStr (arr, _) => ReplFront.out ("  [string length=" ^ Int.toString (Array.length arr) ^ "]\n")
          | I.VCons _ => ReplFront.out "  [cons cell]\n"
          | I.VVec {elems, ...} => ReplFront.out ("  [simple-vector length=" ^ Int.toString (Array.length elems) ^ "]\n")
          | I.VBitVec {bits, ...} => ReplFront.out ("  [bit-vector length=" ^ Int.toString (Array.length bits) ^ "]\n")
          | I.VArray {dims, ...} =>
              ReplFront.out ("  [array dimensions=(" ^ String.concatWith " " (List.map Int.toString dims) ^ ")]\n")
          | I.VHashTab {test, entries, ...} =>
              ReplFront.out ("  [hash-table test=" ^ test ^ " count=" ^ Int.toString (List.length (!entries)) ^ "]\n")
          | I.VFun (I.FClosure {name, span, ...}) =>
              ReplFront.out ("  [closure "
                             ^ (case name of SOME nm => C.funNameToString nm | NONE => "<lambda>")
                             ^ " at " ^ C.formatSpan span ^ "]\n")
          | I.VFun (I.FPrim nm) => ReplFront.out ("  [primitive " ^ nm ^ "]\n")
          | I.VCondition {condType, message, ...} =>
              ReplFront.out ("  [condition " ^ C.symRefToString condType ^ ": " ^ message ^ "]\n")
          | I.VPath s => ReplFront.out ("  [pathname " ^ s ^ "]\n")
          | I.VOpaque _ => ReplFront.out "  [runtime object]\n"
        end
    end

  fun runDescribe (sess : ReplSession.session, argStr : string) : result =
    let val trimmed = trim argStr in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,describe FORM\n");
         CmdError)
      else
        case ReplSession.evalText (sess, "<describe>", trimmed) of
          I.Done [] => CmdOk
        | I.Done (v :: _) => (describeValue (sess, v); CmdOk)
        | I.Uncaught cond =>
            (ReplFront.err (ReplFront.paint "repl.exception"
               ("; condition: " ^ ReplPrint.conditionTypeName (sess, cond) ^ ": "
                ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
             CmdError)
        | I.StepLimit =>
            (ReplFront.err (ReplFront.paint "error" "; step limit exceeded\n");
             CmdError)
    end

  fun runApropos (sess : ReplSession.session, args : string list) : result =
    case args of
      [] =>
        (ReplFront.err (ReplFront.paint "error" "usage: ,apropos SUBSTR [PKG]\n");
         CmdError)
    | rawNeedle :: pkgRest =>
        let
          val needle = String.map Char.toUpper (stripQuotes rawNeedle)
          val reg = ReplSession.pkgRegistry sess
          val curPkg = ReplSession.currentPackage sess
          val vm = ReplSession.currentVm sess
          val pCfg = Pr.defaultConfig (SOME reg, SOME curPkg)
          val pkgs =
            case pkgRest of
              [] => P.listAllPackages reg
            | pTok :: _ =>
                let val pNm = String.map Char.toUpper (parsePkgDesignator pTok) in
                  case P.findPackageIn (reg, curPkg, pNm) of
                    SOME p => [p]
                  | NONE => []
                end
          val seen : IntSet.set ref = ref IntSet.empty
          val matches : ClSym.sym list ref = ref []
          fun collectSym s =
            let val sid = ClSym.id s in
              if IntSet.member (!seen, sid) then ()
              else if String.isSubstring needle (String.map Char.toUpper (ClSym.name s)) then
                (seen := IntSet.add (!seen, sid);
                 matches := s :: !matches)
              else ()
            end
          val () =
            List.app (fn p =>
              List.app (fn (s, _) => collectSym s) (P.presentSymbols p)) pkgs
          val sorted =
            ListSort.sort (fn (a, b) =>
              String.compare (ClSym.name a, ClSym.name b)) (!matches)
          fun symPkgName s =
            case ClSym.homePkgId s of
              NONE => NONE
            | SOME pid =>
                if pid = ClSym.clPkgId then SOME "COMMON-LISP"
                else if pid = ClSym.clUserPkgId then SOME "COMMON-LISP-USER"
                else if pid = ClSym.keywordPkgId then SOME "KEYWORD"
                else
                  case List.find (fn p => P.packageId p = pid) (P.listAllPackages reg) of
                    SOME p => P.packageName p
                  | NONE => NONE
        in
          if null sorted then
            ReplFront.out (ReplFront.paint "repl.ui" "; no matching symbols\n")
          else
            List.app (fn s =>
              let
                val sr = {pkg = symPkgName s, name = ClSym.name s}
                val tag =
                  if ClSym.isSpecialOp s then " (special-operator)"
                  else if ClSym.isMacro s then " (macro)"
                  else if Option.isSome (I.getFun (vm, C.FunSym sr)) then " (fbound)"
                  else if Option.isSome (I.getSpecial (vm, sr)) then " (bound)"
                  else ""
              in
                ReplFront.out (Pr.formatSym pCfg s ^ tag ^ "\n")
              end) sorted;
          CmdOk
        end

  fun runTime (sess : ReplSession.session, argStr : string) : result =
    let val trimmed = trim argStr in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,time FORM\n");
         CmdError)
      else
        let
          val cpuTimer = Timer.startCPUTimer ()
          val wallStart = Time.now ()
          val out = ReplSession.evalText (sess, "<time>", trimmed)
          val wallElapsed = Time.- (Time.now (), wallStart)
          val {usr, sys} = Timer.checkCPUTimer cpuTimer
          val cpuElapsed = Time.+ (usr, sys)
          val steps = I.stepsUsed (ReplSession.currentVm sess)
          val statsLine =
            "; " ^ Int.toString steps ^ " steps, "
            ^ fmtMs cpuElapsed ^ " ms CPU, "
            ^ fmtMs wallElapsed ^ " ms real\n"
        in
          case out of
            I.Done vs =>
              (ReplPrint.printValues (sess, vs);
               ReplFront.out (ReplFront.paint "repl.timing" statsLine);
               CmdOk)
          | I.Uncaught cond =>
              (ReplFront.err (ReplFront.paint "repl.exception"
                 ("; uncaught condition: " ^ ReplPrint.conditionTypeName (sess, cond)
                  ^ ": " ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
               ReplFront.out (ReplFront.paint "repl.timing" statsLine);
               CmdError)
          | I.StepLimit =>
              (ReplFront.err (ReplFront.paint "error" "; step limit exceeded\n");
               ReplFront.out (ReplFront.paint "repl.timing" statsLine);
               CmdError)
        end
    end

  fun runFeatures (sess : ReplSession.session) : result =
    let
      val rCfg = ReplSession.readerConfig sess
      val feats = !(#features rCfg)
      val names = List.map (fn s => ":" ^ ClSym.name s) feats
    in
      ReplFront.out ("(" ^ String.concatWith " " names ^ ")\n");
      CmdOk
    end

  fun runStats (sess : ReplSession.session) : result =
    let
      val opts = ReplSession.currentOpts sess
      val loadedCnt = List.length (!(#loadedFiles sess))
      val tracedCnt = List.length (I.tracedFuns (ReplSession.currentVm sess))
      val lastSteps = I.stepsUsed (ReplSession.currentVm sess)
      val pkgCnt = List.length (P.listAllPackages (ReplSession.pkgRegistry sess))
    in
      ReplFront.out
        (ReplFront.paint "repl.ui"
           ("; language: " ^ Lib.dialectName (#dialect opts) ^ "\n"
            ^ "; extensions: " ^ Lib.canonicalExtString (#exts opts) ^ "\n"
            ^ "; *package*: " ^ ReplSession.packagePromptName sess ^ "\n"
            ^ "; packages: " ^ Int.toString pkgCnt ^ "\n"
            ^ "; loaded files: " ^ Int.toString loadedCnt ^ "\n"
            ^ "; traced functions: " ^ Int.toString tracedCnt ^ "\n"
            ^ "; last eval steps: " ^ Int.toString lastSteps ^ "\n"));
      CmdOk
    end

  fun runStepCmd (sess : ReplSession.session, argStr : string) : result =
    let val trimmed = trim argStr in
      if trimmed = "" then
        (ReplFront.err (ReplFront.paint "error" "usage: ,step FORM\n");
         CmdError)
      else
        case ReplDebug.runStep (sess, trimmed) of
          I.Done vs => (ReplPrint.printValues (sess, vs); CmdOk)
        | I.Uncaught cond =>
            (ReplFront.err (ReplFront.paint "repl.exception"
               ("; " ^ ReplPrint.conditionTypeName (sess, cond) ^ ": "
                ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
             CmdError)
        | I.StepLimit =>
            (ReplFront.err (ReplFront.paint "error" "; step limit exceeded\n");
             CmdError)
    end

  fun run (sess : ReplSession.session, line : string) : result =
    case ReplScan.splitCommand line of
      NONE => CmdOk
    | SOME (rawCmd, argStr) =>
        let
          val cmd = String.map Char.toLower rawCmd
          val args = splitWords argStr
        in
          case cmd of
            ",quit" => CmdQuit
          | ",q" => CmdQuit
          | ",exit" => CmdQuit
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
                       (ReplFront.out (ReplFront.paint "repl.ui" ("; no help available for '" ^ topic ^ "'\n"));
                        CmdOk)
                   end)
          | ",h" =>
              (case args of
                 [] => (showHelpOverview (); CmdOk)
               | _ =>
                   (ignore (showHelpTopic (String.concatWith " " args));
                    CmdOk))
          | ",in-package" => runInPackage (sess, argStr)
          | ",pkg" => runInPackage (sess, argStr)
          | ",package" => runInPackage (sess, argStr)
          | ",cd" => runCd argStr
          | ",pwd" => runPwd ()
          | ",load" => runLoad (sess, argStr)
          | ",compile-file" => runCompileFile (sess, argStr)
          | ",cf" => runCompileFile (sess, argStr)
          | ",macroexpand" => runMacroexpand (sess, argStr, false)
          | ",me" => runMacroexpand (sess, argStr, false)
          | ",expand" => runMacroexpand (sess, argStr, false)
          | ",macroexpand1" => runMacroexpand (sess, argStr, true)
          | ",me1" => runMacroexpand (sess, argStr, true)
          | ",expand1" => runMacroexpand (sess, argStr, true)
          | ",core" => runCore (sess, argStr)
          | ",describe" => runDescribe (sess, argStr)
          | ",inspect" => runDescribe (sess, argStr)
          | ",apropos" => runApropos (sess, args)
          | ",time" => runTime (sess, argStr)
          | ",features" => runFeatures sess
          | ",ext" =>
              (ReplFront.out (ReplFront.paint "repl.ui"
                 ("; extensions: " ^ Lib.canonicalExtString (#exts (ReplSession.currentOpts sess)) ^ "\n"));
               CmdOk)
          | ",stats" => runStats sess
          | ",trace" =>
              if null args then (ReplDebug.showTraced sess; CmdOk)
              else (ReplDebug.addTrace (sess, args); ReplDebug.showTraced sess; CmdOk)
          | ",untrace" =>
              (ReplDebug.removeTrace (sess, args);
               if null args then ReplFront.out (ReplFront.paint "repl.ui" "; cleared all traced functions\n")
               else ReplDebug.showTraced sess;
               CmdOk)
          | ",step" => runStepCmd (sess, argStr)
          | ",restarts" =>
              let
                val vm = ReplSession.currentVm sess
                val rs = ReplDebug.collectRestarts (sess, [], I.activeRestarts vm, false, "Return to top-level REPL.")
              in
                ReplDebug.printRestarts rs;
                CmdOk
              end
          | ",bt" =>
              (ReplDebug.printBacktrace (sess, I.backtrace (ReplSession.currentVm sess), 0);
               CmdOk)
          | ",backtrace" =>
              (ReplDebug.printBacktrace (sess, I.backtrace (ReplSession.currentVm sess), 0);
               CmdOk)
          | ",frame" =>
              (ReplDebug.printBacktrace (sess, I.backtrace (ReplSession.currentVm sess), 0);
               CmdOk)
          | ",locals" =>
              (ReplDebug.printLocals (sess, I.backtrace (ReplSession.currentVm sess), 0);
               CmdOk)
          | ",eval" =>
              let val trimmed = trim argStr in
                if trimmed = "" then
                  (ReplFront.err (ReplFront.paint "error" "usage: ,eval FORM\n");
                   CmdError)
                else
                  case ReplSession.evalText (sess, "<eval>", trimmed) of
                    I.Done vs => (ReplPrint.printValues (sess, vs); CmdOk)
                  | I.Uncaught cond =>
                      (ReplFront.err (ReplFront.paint "repl.exception"
                         ("; uncaught condition: " ^ ReplPrint.conditionTypeName (sess, cond)
                          ^ ": " ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
                       CmdError)
                  | I.StepLimit =>
                      (ReplFront.err (ReplFront.paint "error" "; step limit exceeded\n");
                       CmdError)
              end
          | ",keys" =>
              (case args of
                 [] =>
                   (ReplFront.out (ReplFront.paint "repl.ui" ("; keys: " ^ keysName (ReplFront.getKeys ()) ^ "\n"));
                    CmdOk)
               | ["emacs"] =>
                   (ReplFront.setKeys LineEdit.Emacs;
                    ReplFront.out (ReplFront.paint "repl.ui" "; keys set to emacs\n");
                    CmdOk)
               | ["vi"] =>
                   (ReplFront.setKeys LineEdit.Vi;
                    ReplFront.out (ReplFront.paint "repl.ui" "; keys set to vi\n");
                    CmdOk)
               | _ =>
                   (ReplFront.err (ReplFront.paint "error" "usage: ,keys [emacs|vi]\n");
                    CmdError))
          | ",color" =>
              (case args of
                 [] =>
                   (ReplFront.out (ReplFront.paint "repl.ui" ("; color: " ^ colorName (ReplFront.getColorChoice ()) ^ "\n"));
                    CmdOk)
               | [w] =>
                   (case Color.choiceNamed w of
                      SOME c =>
                        (ReplFront.setColorChoice c;
                         ReplFront.out (ReplFront.paint "repl.ui" ("; color set to " ^ colorName c ^ "\n"));
                         CmdOk)
                    | NONE =>
                        (ReplFront.err (ReplFront.paint "error" "usage: ,color [auto|always|never]\n");
                         CmdError))
               | _ =>
                   (ReplFront.err (ReplFront.paint "error" "usage: ,color [auto|always|never]\n");
                    CmdError))
          | _ =>
              (ReplFront.err (ReplFront.paint "error" ("unknown command: " ^ rawCmd ^ " (try ,help)\n"));
               CmdError)
        end
end
