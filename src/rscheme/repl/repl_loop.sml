(* Core interactive REPL loop for rscheme
   (docs/plans/language/scheme.md, D13 and M26).

   Drives `ReplFront`, `ReplScan`, `ReplHighlight`, `ReplComplete`,
   `ReplPrint`, `ReplCommands`, and `ReplSession` with startup init-file
   loading, CLI `FILE...`/`-e EXPR` preloading for `-i`/`--repl`,
   signal-masked prompt/evaluation transitions, and clean terminal release. *)
structure ReplLoop =
struct
  structure O = ScmOptions
  structure U = ScmUnits
  structure D = ScmDialect
  structure L = ScmLexer
  structure R = ScmReader
  structure Stx = ScmSyntaxObj
  structure Ex = ScmExpand
  structure EL = ScmExpandLint
  structure Lib = ScmLibrary
  structure CT = ScmCoreText
  structure CL = ScmCoreLint
  structure I = ScmInterp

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

  fun stdPromptLabel (std : D.std) : string =
    case std of
      D.Ieee1178 => "ieee"
    | D.R4rs => "r4rs"
    | D.R5rs => "r5rs"
    | D.R6rs => "r6rs"
    | D.R7rsSmall => "r7rs"

  fun buildPrompt (sess : ReplSession.session) : string * string =
    if suppressPrefix sess then ("", "")
    else
      let
        val lbl = "[" ^ stdPromptLabel (ReplSession.currentStd sess) ^ "] > "
        val cont = CharVector.tabulate (Int.max (0, String.size lbl - 2), fn _ => #" ") ^ "> "
      in
        (lbl, cont)
      end

  fun reportReplError (ex : exn) : unit =
    let
      val msg =
        case ex of
          L.LexError (sp, m) => ScmSource.formatSpan sp ^ ": lex error: " ^ m
        | R.ReadError err => R.formatError err
        | Stx.SyntaxError (sp, m) => ScmSource.formatSpan sp ^ ": syntax error: " ^ m
        | Ex.ExpandError err => Ex.formatError err
        | Lib.LibraryError err => Lib.formatError err
        | EL.LintError m => "expand lint error: " ^ m
        | CT.ParseError (off, m) => "offset " ^ Int.toString off ^ ": core syntax error: " ^ m
        | CL.LintError m => "core lint error: " ^ m
        | ReplSession.ReplError m => m
        | U.Error m => m
        | O.Usage m => m
        | IO.Io {name, function, cause} =>
            name ^ ": " ^ function ^ ": "
            ^ (case cause of OS.SysErr (m, _) => m | _ => General.exnMessage cause)
        | _ => General.exnMessage ex
    in
      ReplFront.freshLine ();
      ReplFront.err (ReplFront.paint "error" ("rscheme: " ^ msg) ^ "\n")
    end

  fun printBanner (sess : ReplSession.session) : unit =
    if !(#quiet sess) then ()
    else
      let
        val opts = ReplSession.currentOpts sess
        val stdStr = D.stdName (#std opts)
        val extStr = O.canonicalExtString opts
        val info =
          if extStr = "none" then stdStr
          else stdStr ^ ", ext=" ^ extStr
      in
        ReplFront.out
          (ReplFront.paint "repl.ui"
             ("rscheme " ^ Config.version ^ " (" ^ info ^ ")\n"
              ^ "Type ,help for commands, ,quit or Ctrl-D to exit.\n\n"))
      end

  fun evalInput (sess : ReplSession.session, input : string) : int option =
    let val trimmed = trim input in
      if trimmed = "" then NONE
      else if ReplScan.isCommand trimmed then
        (case (ReplCommands.run (sess, trimmed))
               handle ReplDebug.DebugAbort =>
                        (ReplDebug.finishEval sess;
                         ReplFront.freshLine ();
                         ReplFront.out (ReplFront.paint "repl.interrupt" ";; aborted\n");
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
           val () = ReplDebug.prepareEval sess
           val out =
             (masked (fn () => ReplSession.evalText (sess, "<repl>", input))
              before ReplDebug.finishEval sess)
             handle e => (ReplDebug.finishEval sess; raise e)
         in
           case out of
             I.Done v =>
               (ReplFront.freshLine ();
                ReplPrint.printResult (sess, v, suppressPrefix sess);
                ReplFront.markPromptEnd true;
                NONE)
           | I.Uncaught ex =>
               (ReplFront.freshLine ();
                ReplFront.err
                  (ReplFront.paint "repl.exception" ";; uncaught exception: "
                   ^ ReplPrint.formatValue (sess, ex) ^ "\n");
                ReplFront.markPromptEnd false;
                NONE)
           | I.StepLimit =>
               (ReplFront.freshLine ();
                ReplFront.err (ReplFront.paint "error" ";; step limit exceeded\n");
                ReplFront.markPromptEnd false;
                NONE)
         end)
        handle ReplDebug.DebugAbort =>
                 (ReplDebug.finishEval sess;
                  ReplFront.freshLine ();
                  ReplFront.out (ReplFront.paint "repl.interrupt" ";; aborted\n");
                  ReplFront.markPromptEnd false;
                  NONE)
             | SML90.Interrupt =>
                 (ReplDebug.finishEval sess;
                  case ReplDebug.runInterruptMenu (sess, {canContinue = false}) of
                    ReplDebug.IntQuit => SOME 0
                  | _ =>
                      (ReplFront.freshLine ();
                       ReplFront.out (ReplFront.paint "repl.interrupt" ";; aborted\n");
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
                 | I.Uncaught ex =>
                     (ReplFront.err (ReplFront.paint "repl.exception" "rscheme: uncaught exception: "
                                     ^ ReplPrint.formatValue (sess, ex) ^ "\n");
                      false)
                 | I.StepLimit =>
                     (ReplFront.err (ReplFront.paint "error" "rscheme: step limit exceeded\n");
                      false))
                handle ex => (reportReplError ex; false)
            in
              if ok then loadAll rest else false
            end

      fun evalAll [] = true
        | evalAll (e :: rest) =
            let
              val ok =
                (case ReplSession.evalText (sess, "<eval>", e) of
                   I.Done v =>
                     (ReplPrint.printResult (sess, v, suppressPrefix sess);
                      true)
                 | I.Uncaught ex =>
                     (ReplFront.err (ReplFront.paint "repl.exception" "rscheme: uncaught exception: "
                                     ^ ReplPrint.formatValue (sess, ex) ^ "\n");
                      false)
                 | I.StepLimit =>
                     (ReplFront.err (ReplFront.paint "error" "rscheme: step limit exceeded\n");
                      false))
                handle ex => (reportReplError ex; false)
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
      val () = ignore (Runtime.catchInterrupt ())
      val () = ignore (Runtime.maskInterrupt true)
      val () =
        I.setInterruptPollHook (#vm sess, SOME (fn () =>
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
          val cfg = ReplSession.dialectConfig sess
          val res =
            unmasked (fn () =>
              ReplFront.readExpr {
                prompt = prompt,
                continuation = cont,
                isComplete = fn txt => ReplScan.isComplete (cfg, txt),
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
                     | I.Uncaught ex =>
                         ReplFront.err (ReplFront.paint "repl.exception" "rscheme: init.scm uncaught exception: "
                                        ^ ReplPrint.formatValue (sess, ex) ^ "\n")
                     | I.StepLimit =>
                         ReplFront.err (ReplFront.paint "error" "rscheme: init.scm step limit exceeded\n"))
                    handle ex => reportReplError ex)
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
