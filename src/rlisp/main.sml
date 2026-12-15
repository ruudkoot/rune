(* Top-level CLI entry point of rlisp (docs/plans/language/lisp.md, M9).

   Parses options, dispatches immediate administrative flags (`--help`,
   `--version`, `--identity`, `--prune-store`), validates `--dump-after`
   stages, invokes `ClDriver`, and renders all compiler, reader, package,
   readtable, lambda-list, expander, core, FASL, lowering, linker, and
   I/O errors cleanly on stderr. *)
structure ClMain =
struct
  structure O = ClOptions

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)
  fun flush () : unit = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr)

  fun printVersion () : unit =
    print ("rlisp " ^ Config.version ^ " (identity " ^ Config.identity ^ ")\n")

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
            let val n = ClStore.dropOthers (dir, Config.identity) in
              print ("rlisp: " ^ Int.toString n ^ " other configurations dropped from " ^ dir ^ "\n");
              0
            end
        | NONE =>
            let
              val () = validateDumpAfter ()
              val () = Pass.startup ()
              val status = ClDriver.run (opts, progName)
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
      (case OS.Process.getEnv "RLISP_INSTRUCTIONS" of
         SOME _ => eprint ("rlisp: " ^ Int.toString (!Pass.instructions () - i0) ^ " instructions\n")
       | NONE => ());
      status
    end

  fun main (progName : string, args : string list) : int =
    counted (progName, args)
    handle O.Usage msg =>
             (flush (); eprint ("rlisp: " ^ msg ^ "\n" ^ "rlisp --help lists supported options\n"); 1)
         | ClReader.ReadError err =>
             (flush (); eprint (ClReader.formatError err ^ "\n"); 1)
         | ClReadtable.ReadtableError msg =>
             (flush (); eprint ("rlisp: readtable error: " ^ msg ^ "\n"); 1)
         | ClPackage.PackageError {message, ...} =>
             (flush (); eprint ("rlisp: package error: " ^ message ^ "\n"); 1)
         | ClLambdaList.LambdaListError (sp, msg) =>
             (flush (); eprint (ClSource.formatDiagnostic (sp, "lambda-list error", msg) ^ "\n"); 1)
         | ClExpand.ExpandError err =>
             (flush (); eprint (ClExpand.formatError err ^ "\n"); 1)
         | ClExpandLint.LintError msg =>
             (flush (); eprint ("rlisp: expand lint error: " ^ msg ^ "\n"); 1)
         | ClLibrary.LibraryError msg =>
             (flush (); eprint ("rlisp: library error: " ^ msg ^ "\n"); 1)
         | ClCoreText.ParseError (off, msg) =>
             (flush (); eprint ("rlisp: offset " ^ Int.toString off ^ ": core syntax error: " ^ msg ^ "\n"); 1)
         | ClCoreLint.LintError msg =>
             (flush (); eprint ("rlisp: core lint error: " ^ msg ^ "\n"); 1)
         | ClFasl.FaslError msg =>
             (flush (); eprint ("rlisp: FASL error: " ^ msg ^ "\n"); 1)
         | ClToMid.LowerError msg =>
             (flush (); eprint ("rlisp: lowering error: " ^ msg ^ "\n"); 1)
         | ClSupportAbi.SupportError msg =>
             (flush (); eprint ("rlisp: support layer error: " ^ msg ^ "\n"); 1)
         | Link.Mismatch msg =>
             (flush (); eprint ("rlisp: link ABI mismatch: " ^ msg ^ "\n"); 1)
         | ClStore.Damaged dir =>
             (flush (); eprint ("rlisp: error: store " ^ dir ^ " contains a damaged entry; rebuild it\n"); 1)
         | ClIface.Bad msg =>
             (flush (); eprint ("rlisp: corrupt interface: " ^ msg ^ "\n"); 1)
         | ClUnits.Error msg =>
             (flush (); eprint ("rlisp: error: " ^ msg ^ "\n"); 1)
         | Error.Bug msg =>
             (flush (); eprint ("rlisp: internal error: " ^ msg ^ "\n"); 1)
         | IO.Io {name, function, cause} =>
             (flush ();
              eprint ("rlisp: " ^ name ^ ": " ^ function ^ ": "
                      ^ (case cause of OS.SysErr (msg, _) => msg | _ => exnMessage cause) ^ "\n");
              1)
end
