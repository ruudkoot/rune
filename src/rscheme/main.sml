(* Top-level CLI entry point of rscheme (docs/plans/language/scheme.md, M9).

   Parses options, dispatches immediate administrative flags (`--help`,
   `--version`, `--identity`, `--prune-store`), validates `--dump-after`
   stages, invokes `ScmDriver`, and renders all compiler, lexer, reader,
   expander, core, lowering, linker, and I/O errors cleanly on stderr. *)
structure ScmMain =
struct
  structure O = ScmOptions

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)
  fun flush () : unit = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr)

  fun printVersion () : unit =
    print ("rscheme " ^ Config.version ^ " (identity " ^ Config.identity ^ ")\n")

  fun validateDumpAfter () : unit =
    List.app (fn s =>
      if s = "all" orelse List.exists (fn t => t = s) O.stages then ()
      else raise O.Usage ("--dump-after: unknown stage " ^ s
                          ^ " (valid: " ^ String.concatWith ", " O.stages ^ ")"))
      (!Pass.dumpAfter)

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
            let val n = ScmStore.dropOthers (dir, Config.identity) in
              print ("rscheme: " ^ Int.toString n ^ " other configurations dropped from " ^ dir ^ "\n");
              0
            end
        | NONE =>
            let
              val () = validateDumpAfter ()
              val () = Pass.startup ()
              val status = ScmDriver.run (opts, progName)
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
      (case OS.Process.getEnv "RSCHEME_INSTRUCTIONS" of
         SOME _ => eprint ("rscheme: " ^ Int.toString (!Pass.instructions () - i0) ^ " instructions\n")
       | NONE => ());
      status
    end

  fun main (progName : string, args : string list) : int =
    counted (progName, args)
    handle O.Usage msg =>
             (flush (); eprint ("rscheme: " ^ msg ^ "\n" ^ "rscheme --help lists supported options\n"); 1)
         | ScmLexer.LexError (sp, msg) =>
             (flush (); eprint (ScmSource.formatSpan sp ^ ": lex error: " ^ msg ^ "\n"); 1)
         | ScmReader.ReadError err =>
             (flush (); eprint (ScmReader.formatError err ^ "\n"); 1)
         | ScmSyntaxObj.SyntaxError (sp, msg) =>
             (flush (); eprint (ScmSource.formatSpan sp ^ ": syntax error: " ^ msg ^ "\n"); 1)
         | ScmExpand.ExpandError err =>
             (flush (); eprint (ScmExpand.formatError err ^ "\n"); 1)
         | ScmLibrary.LibraryError err =>
             (flush (); eprint (ScmLibrary.formatError err ^ "\n"); 1)
         | ScmExpandLint.LintError msg =>
             (flush (); eprint ("rscheme: expand lint error: " ^ msg ^ "\n"); 1)
         | ScmCoreText.ParseError (off, msg) =>
             (flush (); eprint ("rscheme: offset " ^ Int.toString off ^ ": core syntax error: " ^ msg ^ "\n"); 1)
         | ScmCoreLint.LintError msg =>
             (flush (); eprint ("rscheme: core lint error: " ^ msg ^ "\n"); 1)
         | ScmToMid.LowerError msg =>
             (flush (); eprint ("rscheme: lowering error: " ^ msg ^ "\n"); 1)
         | ScmSupportAbi.SupportError msg =>
             (flush (); eprint ("rscheme: support layer error: " ^ msg ^ "\n"); 1)
         | Link.Mismatch msg =>
             (flush (); eprint ("rscheme: link ABI mismatch: " ^ msg ^ "\n"); 1)
         | ScmStore.Damaged dir =>
             (flush (); eprint ("rscheme: error: store " ^ dir ^ " contains a damaged entry; rebuild it\n"); 1)
         | ScmIface.Bad msg =>
             (flush (); eprint ("rscheme: corrupt interface: " ^ msg ^ "\n"); 1)
         | ScmUnits.Error msg =>
             (flush (); eprint ("rscheme: error: " ^ msg ^ "\n"); 1)
         | Error.Bug msg =>
             (flush (); eprint ("rscheme: internal error: " ^ msg ^ "\n"); 1)
         | IO.Io {name, function, cause} =>
             (flush ();
              eprint ("rscheme: " ^ name ^ ": " ^ function ^ ": "
                      ^ (case cause of OS.SysErr (msg, _) => msg | _ => exnMessage cause) ^ "\n");
              1)
end
