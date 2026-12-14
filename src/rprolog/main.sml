(* Top-level CLI entry point of rprolog (docs/plans/language/prolog.md, M10
   and M15; docs/plans/language/prolog-repl.md, D3 and M3).

   Parses options, dispatches immediate administrative flags (`--help`,
   `--version`, `--identity`, `--prune-store`), validates `--dump-after`
   stages, enters `ReplLoop` for interactive sessions or `RprologDriver` for
   batch execution and bytecode compilation, and renders all compiler, module,
   WAM, lowering, linker, store, and I/O errors cleanly on stderr. *)
structure RprologMain =
struct
  structure O = RprologOptions

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)
  fun flush () : unit = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr)

  fun printVersion () : unit =
    print ("rprolog " ^ Config.version ^ " (identity " ^ Config.identity ^ ")\n")

  fun validateDumpAfter () : unit =
    List.app (fn s =>
      if s = "all" orelse List.exists (fn t => t = s) O.stages then ()
      else raise O.Usage ("--dump-after: unknown stage " ^ s
                          ^ " (valid: " ^ String.concatWith ", " O.stages ^ ")"))
      (!Pass.dumpAfter)

  fun hasBatchOnlyFlag (opts : O.options) : bool =
    Option.isSome (#output opts)
    orelse #checkOnly opts
    orelse #parseOnly opts
    orelse #printSrc opts
    orelse #printCanonical opts
    orelse #dumpTokens opts
    orelse #dumpAst opts
    orelse #dumpWam opts
    orelse #dumpIface opts
    orelse #dumpUsages opts
    orelse #verifyStore opts
    orelse not (null (#readWam opts))

  fun isInteractiveTty () : bool =
    ((Posix.ProcEnv.isatty Posix.FileSys.stdin handle _ => false)
     andalso (Posix.ProcEnv.isatty Posix.FileSys.stdout handle _ => false))

  fun shouldRunRepl (opts : O.options) : bool =
    if hasBatchOnlyFlag opts then false
    else if #repl opts then true
    else if Option.isSome (#goal opts) then false
    else if null (#files opts) then true
    else isInteractiveTty ()

  fun run (progName : string, args : string list) : int =
    let
      val opts = O.parse args
    in
      if #help opts then (print O.usage; 0)
      else if #version opts then (printVersion (); 0)
      else if #identity opts then (print (Config.identity ^ "\n"); 0)
      else
        case #pruneStore opts of
          SOME dir =>
            let val n = RprologStore.dropOthers (dir, Config.identity) in
              print ("rprolog: " ^ Int.toString n ^ " other configurations dropped from " ^ dir ^ "\n");
              0
            end
        | NONE =>
            let
              val () = validateDumpAfter ()
              val () = Pass.startup ()
              val status =
                if shouldRunRepl opts then ReplLoop.run (opts, progName)
                else RprologDriver.run (opts, progName)
              val () = Pass.finish ()
            in
              status
            end
    end

  fun counted (progName : string, args : string list) : int =
    let
      val i0 = !Pass.instructions ()
      val status = run (progName, args)
    in
      (case OS.Process.getEnv "RPROLOG_INSTRUCTIONS" of
         SOME _ => eprint ("rprolog: " ^ Int.toString (!Pass.instructions () - i0) ^ " instructions\n")
       | NONE => ());
      status
    end

  fun main (progName : string, args : string list) : int =
    counted (progName, args)
    handle O.Usage msg =>
             (flush (); eprint ("rprolog: " ^ msg ^ "\n" ^ "rprolog --help lists supported options\n"); 1)
         | PlSource.SyntaxError err =>
             (flush (); eprint (PlSource.formatError err ^ "\n"); 1)
         | PlModule.ModuleError err =>
             (flush (); eprint (PlModule.formatError err ^ "\n"); 1)
         | PlDcg.DcgError err =>
             (flush (); eprint (PlDcg.formatError err ^ "\n"); 1)
         | PlTableExpand.TableError err =>
             (flush (); eprint (PlTableExpand.formatError err ^ "\n"); 1)
         | PlChr.ChrError err =>
             (flush (); eprint (PlChr.formatError err ^ "\n"); 1)
         | PlCompile.CompileError err =>
             (flush (); eprint (PlCompile.formatError err ^ "\n"); 1)
         | WamText.ParseError (line, msg) =>
             (flush (); eprint ("rprolog: line " ^ Int.toString line ^ ": WAM syntax error: " ^ msg ^ "\n"); 1)
         | WamLint.LintError msg =>
             (flush (); eprint ("rprolog: WAM lint error: " ^ msg ^ "\n"); 1)
         | WamToMid.LowerError msg =>
             (flush (); eprint ("rprolog: lowering error: " ^ msg ^ "\n"); 1)
         | SupportAbi.SupportError msg =>
             (flush (); eprint ("rprolog: support layer error: " ^ msg ^ "\n"); 1)
         | Link.Mismatch msg =>
             (flush (); eprint ("rprolog: link ABI mismatch: " ^ msg ^ "\n"); 1)
         | RprologStore.Damaged dir =>
             (flush (); eprint ("rprolog: error: store " ^ dir ^ " contains a damaged entry; rebuild it\n"); 1)
         | RprologIface.Bad msg =>
             (flush (); eprint ("rprolog: corrupt interface: " ^ msg ^ "\n"); 1)
         | RprologUnits.Error msg =>
             (flush (); eprint ("rprolog: error: " ^ msg ^ "\n"); 1)
         | Error.Bug msg =>
             (flush (); eprint ("rprolog: internal error: " ^ msg ^ "\n"); 1)
         | IO.Io {name, function, cause} =>
             (flush ();
              eprint ("rprolog: " ^ name ^ ": " ^ function ^ ": "
                      ^ (case cause of OS.SysErr (msg, _) => msg | _ => exnMessage cause) ^ "\n");
              1)
end
