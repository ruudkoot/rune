(* Core interactive REPL loop for rlisp
   (docs/plans/language/lisp.md, D13, D15, M29, and M30).

   Orchestrates both interactive TTY/line-editing mode (`LineEdit` +
   `TerminalSession` + `ReplHighlight` + `ReplComplete`) and non-TTY /
   piped / scripted basic mode, loading `~/.config/rlisp/init.lisp` and
   CLI `FILE...`/`-e EXPR` inputs, managing `SIGINT` interrupt polling,
   updating CL REPL history variables, and entering `ReplDebug` on
   unhandled conditions. *)
structure ReplLoop =
struct
  structure O = ClOptions
  structure U = ClUnits
  structure Lib = ClLibrary
  structure P = ClPackage
  structure R = ClReader
  structure Ex = ClExpand
  structure EL = ClExpandLint
  structure CL = ClCoreLint
  structure CT = ClCoreText
  structure I = ClInterp

  exception ExitReplLoop of int

  fun masked (f : unit -> 'a) : 'a =
    let val was = Runtime.maskInterrupt true in
      (f () before ignore (Runtime.maskInterrupt was))
      handle e => (ignore (Runtime.maskInterrupt was); raise e)
    end

  fun unmasked (f : unit -> 'a) : 'a =
    ((ignore (Runtime.maskInterrupt false); f ()) before ignore (Runtime.maskInterrupt true))
    handle e => (ignore (Runtime.maskInterrupt true); raise e)

  fun trim (s : string) : string =
    let
      val sub = Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s))
    in
      Substring.string sub
    end

  fun suppressPrefix (sess : ReplSession.session) : bool =
    !(#quiet sess) andalso not (ReplFront.isTty ())

  fun buildPrompt (sess : ReplSession.session) : string * string =
    if suppressPrefix sess then ("", "")
    else (ReplSession.packagePromptName sess ^ "> ", "... ")

  fun reportReplError (ex : exn) : unit =
    let
      val msg =
        case ex of
          R.ReadError err => R.formatError err
        | ClReadtable.ReadtableError m => "readtable error: " ^ m
        | P.PackageError {message, ...} => "package error: " ^ message
        | ClLambdaList.LambdaListError (sp, m) => ClSource.formatDiagnostic (sp, "lambda-list error", m)
        | Ex.ExpandError err => Ex.formatError err
        | EL.LintError m => "expand lint error: " ^ m
        | Lib.LibraryError m => "library error: " ^ m
        | CT.ParseError (off, m) => "offset " ^ Int.toString off ^ ": core syntax error: " ^ m
        | CL.LintError m => "core lint error: " ^ m
        | ClFasl.FaslError m => "FASL error: " ^ m
        | ReplSession.ReplError m => m
        | U.Error m => m
        | O.Usage m => m
        | IO.Io {name, function, cause} =>
            name ^ ": " ^ function ^ ": "
            ^ (case cause of OS.SysErr (m, _) => m | _ => General.exnMessage cause)
        | _ => General.exnMessage ex
    in
      ReplFront.freshLine ();
      ReplFront.err (ReplFront.paint "error" ("rlisp: " ^ msg) ^ "\n")
    end

  fun printBanner (sess : ReplSession.session) : unit =
    if !(#quiet sess) then ()
    else
      let
        val opts = ReplSession.currentOpts sess
        val langStr = Lib.dialectName (#dialect opts)
        val extStr = Lib.canonicalExtString (#exts opts)
        val info =
          if extStr = "none" then langStr
          else langStr ^ ", ext=" ^ extStr
      in
        ReplFront.out
          (ReplFront.paint "repl.ui"
             ("rlisp " ^ Config.version ^ " (" ^ info ^ ")\n"
              ^ "Type ,help for commands, ,quit or Ctrl-D to exit.\n\n"))
      end

  fun evalInput (sess : ReplSession.session, input : string) : int option =
    let val trimmed = trim input in
      if trimmed = "" then NONE
      else if ReplScan.isCommand trimmed then
        (case (ReplCommands.run (sess, trimmed))
               handle ReplDebug.DebugAbort =>
                        (ReplFront.freshLine ();
                         ReplFront.out (ReplFront.paint "repl.interrupt" "; Aborted to top-level.\n");
                         ReplCommands.CmdError)
                    | ExitReplLoop code => raise ExitReplLoop code
                    | ex => (reportReplError ex; ReplCommands.CmdError)
         of
           ReplCommands.CmdOk => (ReplFront.markPromptEnd true; NONE)
         | ReplCommands.CmdError => (ReplFront.markPromptEnd false; NONE)
         | ReplCommands.CmdQuit => SOME 0)
      else
        (let
           val () = ReplFront.noteRunning ()
           val (lastVals, out) =
             masked (fn () => ReplSession.evalReplText (sess, "<repl>", input))
         in
           case out of
             I.Done _ =>
               (ReplFront.freshLine ();
                ReplPrint.printValues (sess, lastVals);
                ReplFront.markPromptEnd true;
                NONE)
           | I.Uncaught cond =>
               (ReplFront.freshLine ();
                if !(#debugOnCondition sess) then
                  ReplDebug.enterPostMortemDebugger (sess, cond)
                else
                  ReplFront.err
                    (ReplFront.paint "repl.exception"
                       ("; unhandled condition: " ^ ReplPrint.conditionTypeName (sess, cond)
                        ^ ": " ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
                ReplFront.markPromptEnd false;
                NONE)
           | I.StepLimit =>
               (ReplFront.freshLine ();
                ReplFront.err (ReplFront.paint "error" "; step limit exceeded\n");
                ReplFront.markPromptEnd false;
                NONE)
         end)
        handle ReplDebug.DebugAbort =>
                 (ReplFront.freshLine ();
                  ReplFront.out (ReplFront.paint "repl.interrupt" "; Aborted to top-level.\n");
                  ReplFront.markPromptEnd false;
                  NONE)
             | SML90.Interrupt =>
                 (case ReplDebug.runInterruptMenu (sess, {canContinue = false}) of
                    ReplDebug.IntQuit => SOME 0
                  | _ =>
                      (ReplFront.freshLine ();
                       ReplFront.out (ReplFront.paint "repl.interrupt" "; Aborted to top-level.\n");
                       ReplFront.markPromptEnd false;
                       NONE))
             | ExitReplLoop code => raise ExitReplLoop code
             | ex =>
                 (reportReplError ex;
                  ReplFront.markPromptEnd false;
                  NONE)
    end

  fun preloadInputs (sess : ReplSession.session, opts : O.options) : bool =
    let
      fun loadAll [] = true
        | loadAll (f :: rest) =
            let
              val ok =
                (case ReplSession.loadFile (sess, f) of
                   I.Done _ => true
                 | I.Uncaught cond =>
                     (ReplFront.err (ReplFront.paint "repl.exception"
                        ("rlisp: uncaught condition: " ^ ReplPrint.conditionTypeName (sess, cond)
                         ^ ": " ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
                      false)
                 | I.StepLimit =>
                     (ReplFront.err (ReplFront.paint "error" "rlisp: step limit exceeded\n");
                      false))
                handle ReplDebug.DebugAbort => false
                     | ex => (reportReplError ex; false)
            in
              if ok then loadAll rest else false
            end

      fun evalAll [] = true
        | evalAll (e :: rest) =
            let
              val ok =
                (case ReplSession.evalText (sess, "<eval>", e) of
                   I.Done vs => (ReplPrint.printValues (sess, vs); true)
                 | I.Uncaught cond =>
                     (ReplFront.err (ReplFront.paint "repl.exception"
                        ("rlisp: uncaught condition: " ^ ReplPrint.conditionTypeName (sess, cond)
                         ^ ": " ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"));
                      false)
                 | I.StepLimit =>
                     (ReplFront.err (ReplFront.paint "error" "rlisp: step limit exceeded\n");
                      false))
                handle ReplDebug.DebugAbort => false
                     | ex => (reportReplError ex; false)
            in
              if ok then evalAll rest else false
            end
    in
      loadAll (#files opts) andalso evalAll (#evalExprs opts)
    end

  fun run (opts : O.options, progName : string) : int =
    let
      val histFile =
        if #noHistory opts then NONE
        else
          case #historyFile opts of
            SOME f => SOME f
          | NONE => ReplFront.defaultHistoryFile ()
      val () =
        ReplFront.start {
          quiet = #quiet opts,
          color = #color opts,
          basic = #basic opts,
          keys = #keys opts,
          historyFile = histFile
        }
      val sess = ReplSession.create (opts, progName)
      val () = ReplDebug.installHooks sess
      val () = ignore (Runtime.catchInterrupt ())
      val () = ignore (Runtime.maskInterrupt true)
      val () =
        I.setInterruptPollHook (ReplSession.currentVm sess, SOME (fn () =>
          (ignore (Runtime.maskInterrupt false); ignore (Runtime.maskInterrupt true))
          handle SML90.Interrupt =>
            (ignore (Runtime.maskInterrupt true);
             case ReplDebug.runInterruptMenu (sess, {canContinue = true}) of
               ReplDebug.IntContinue => ()
             | ReplDebug.IntAbort => raise ReplDebug.DebugAbort
             | ReplDebug.IntQuit => raise ExitReplLoop 0)))

      fun loop () : int =
        let
          val () = ReplFront.freshLine ()
          val (prompt, cont) = buildPrompt sess
          val rCfg = ReplSession.readerConfig sess
          val res =
            unmasked (fn () =>
              ReplFront.readExpr {
                prompt = prompt,
                continuation = cont,
                isComplete = fn txt => ReplScan.isComplete (rCfg, txt),
                complete = ReplComplete.complete sess,
                hint = ReplComplete.hint sess,
                highlight = ReplHighlight.highlight sess
              })
        in
          case res of
            LineEdit.End =>
              (if ReplFront.isTty () andalso not (!(#quiet sess)) then ReplFront.out "\n" else ();
               0)
          | LineEdit.Interrupted =>
              (ReplFront.out "\n";
               loop ())
          | LineEdit.Line line =>
              case evalInput (sess, line) of
                SOME code => code
              | NONE => loop ()
        end

      val exitCode =
        (let
           val () =
             if #noInit opts then ()
             else
               case ReplFront.defaultInitFile () of
                 SOME initPath =>
                   ((case ReplSession.loadFile (sess, initPath) of
                       I.Done _ => ()
                     | I.Uncaught cond =>
                         ReplFront.err (ReplFront.paint "repl.exception"
                           ("rlisp: init.lisp uncaught condition: "
                            ^ ReplPrint.conditionTypeName (sess, cond) ^ ": "
                            ^ ReplPrint.formatConditionReport (sess, cond) ^ "\n"))
                     | I.StepLimit =>
                         ReplFront.err (ReplFront.paint "error" "rlisp: init.lisp step limit exceeded\n"))
                    handle ReplDebug.DebugAbort => ()
                         | ex => reportReplError ex)
               | NONE => ()
           val ok = preloadInputs (sess, opts)
         in
           if not ok then 1
           else (printBanner sess; loop ())
         end)
        handle ExitReplLoop code => code
    in
      TextIO.flushOut TextIO.stdOut;
      TextIO.flushOut TextIO.stdErr;
      TerminalSession.release (ReplFront.session ());
      ignore (Runtime.maskInterrupt false);
      exitCode
    end
end
