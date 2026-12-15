(* Execution and compilation driver for rlisp (docs/plans/language/lisp.md, M9).

   Implements front-end inspection modes (`--parse-only`, `--print`,
   `--dump-tokens`, `--dump-ast`, `--expand-only`, `--dump-expanded`,
   `--dump-core`, `--check-only`), `--read-core` handling, `--compile-file`
   FASL emission, `ClInterp` execution, a minimal stdin line-at-a-time
   fallback loop (until M29/M30 REPL lands), and bytecode compilation via
   `ClToMid` and `ClSupportAbi`. *)
structure ClDriver =
struct
  structure O = ClOptions
  structure U = ClUnits
  structure S = ClSource
  structure R = ClReader
  structure P = ClPrint
  structure Ex = ClExpand
  structure EL = ClExpandLint
  structure C = ClCore
  structure CL = ClCoreLint
  structure CT = ClCoreText
  structure I = ClInterp

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)
  fun flush () : unit = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr)

  (* ---- Front-end inspection modes ---- *)

  fun defaultPrintConfig (rCfg : R.config) : P.config =
    P.defaultConfig (SOME (#pkgReg rCfg), SOME (!(#package rCfg)))

  fun dumpNode (pCfg : P.config, spn : R.spanned) : unit =
    let
      val sp = R.spanOf spn
      val txt = P.writeSpannedToString pCfg spn
    in
      print (S.formatRange sp ^ ": " ^ txt ^ "\n")
    end

  fun runDumpTokens (opts : O.options) : int =
    let
      val rCfg = U.makeReaderConfig opts
      val pCfg = defaultPrintConfig rCfg
      val chunks = U.readInputs opts
      fun walkSpanned (spn : R.spanned) : unit =
        case R.nodeOf spn of
          R.SCons (a, d) => (walkSpanned a; walkSpanned d)
        | R.SVec v => Vector.app walkSpanned v
        | R.SStruct {slots, ...} => (dumpNode (pCfg, spn); List.app (walkSpanned o #2) slots)
        | R.SArray {elems, ...} => (dumpNode (pCfg, spn); Vector.app walkSpanned elems)
        | R.SLabelDef (_, b) => (dumpNode (pCfg, spn); walkSpanned b)
        | _ => dumpNode (pCfg, spn)
      fun one ({file, text} : U.source_chunk) =
        let val strm = R.openString (rCfg, file, text)
            fun loop () =
              case R.read strm of
                NONE => ()
              | SOME spn => (walkSpanned spn; loop ())
        in
          loop ()
        end
    in
      List.app one chunks;
      0
    end

  fun runParseAndPrint (opts : O.options) : int =
    let
      val rCfg = U.makeReaderConfig opts
      val pCfg = defaultPrintConfig rCfg
      val chunks = U.readInputs opts
      fun one ({file, text} : U.source_chunk) =
        let val spanned = R.readAll (rCfg, file, text) in
          if #parseOnly opts then ()
          else if #printSrc opts then
            List.app (fn spn =>
              print (P.writeSpannedToString pCfg spn ^ "\n")) spanned
          else if #dumpAst opts then
            List.app (fn spn =>
              print (S.formatSpan (R.spanOf spn) ^ ": "
                     ^ P.writeSpannedToString pCfg spn ^ "\n")) spanned
          else ()
        end
    in
      List.app one chunks;
      0
    end

  (* ---- ClInterp execution ---- *)

  fun printResultValues (vs : I.value list) : unit =
    List.app (fn v => print (U.formatInterpSimple v ^ "\n")) vs

  fun interpretCore (opts : O.options, prog : C.program, printRes : bool, envOpt : Ex.env option) : int =
    let
      val vm = U.createInterpVmWithEnv (opts, prog, envOpt)
      val outcome =
        Pass.stage {name = "interpret", showIn = NONE, show = fn _ => "", check = fn _ => (), size = fn _ => 0}
                   I.run vm
    in
      flush ();
      case outcome of
        I.Done vs =>
          (if printRes then printResultValues vs else ();
           flush ();
           0)
      | I.Uncaught cond =>
          (eprint ("rlisp: uncaught condition: " ^ U.formatInterpSimple cond ^ "\n");
           1)
      | I.StepLimit =>
          (eprint ("rlisp: step limit exceeded ("
                   ^ Int.toString (getOpt (#steps opts, 0)) ^ ")\n");
           1)
    end

  (* ---- `--read-core FILE` workflow ---- *)

  fun mergeCorePrograms (progs : C.program list) : C.program =
    case progs of
      [] => raise U.Error "--read-core requires at least one file"
    | [p] => p
    | _ =>
        let
          val pkg = #package (List.last progs)
          val decls = List.concat (List.map #decls progs)
          val inits = List.map #init progs
        in
          {package = pkg, decls = decls, init = C.Progn inits}
        end

  fun runReadCore (opts : O.options, progName : string) : int =
    let
      fun parseOne f =
        CT.fromString (U.readFile f)
        handle CT.ParseError (off, msg) =>
          raise U.Error (f ^ ":" ^ Int.toString off ^ ": ClCore parse error: " ^ msg)
      val rawProg = mergeCorePrograms (List.map parseOne (#readCore opts))
      val () = CL.check rawProg
      val coreProg = U.checkCoreProgram rawProg
    in
      if #dumpCore opts then (print (CT.toString coreProg ^ "\n"); 0)
      else if #checkOnly opts then 0
      else
        case #output opts of
          SOME out =>
            (U.compileToBytecode {
               opts = opts,
               progName = progName,
               prog = coreProg,
               isExprEntry = false,
               out = out
             };
             0)
        | NONE => interpretCore (opts, coreProg, false, NONE)
    end

  (* ---- `--compile-file` FASL workflow ---- *)

  fun defaultFaslPath (inFile : string) : string =
    case OS.Path.splitBaseExt inFile of
      {base, ext = SOME _} => base ^ ".rlf"
    | {base, ext = NONE} => base ^ ".rlf"

  fun runCompileFile (opts : O.options, progName : string) : int =
    case #files opts of
      [] => raise O.Usage "--compile-file requires an input FILE.lisp"
    | [f] =>
        let val out = Option.getOpt (#output opts, defaultFaslPath f) in
          U.compileToFasl (opts, progName, f, out);
          0
        end
    | fs =>
        (case #output opts of
           SOME _ => raise O.Usage "-o cannot be used with multiple --compile-file inputs"
         | NONE =>
             (List.app (fn f => U.compileToFasl (opts, progName, f, defaultFaslPath f)) fs;
              0))

  (* ---- Minimal interactive stdin loop (before M29/M30 full REPL lands) ---- *)

  fun runMinimalRepl (opts : O.options, progName : string) : int =
    let
      val rCfg = U.makeReaderConfig opts
      val env0 = Ex.initialEnvWithReader rCfg
      val initProg : C.program = {
        package = SOME "COMMON-LISP-USER",
        decls = [],
        init = C.Progn []
      }
      val vm = U.createInterpVm (opts, initProg)
      fun reportOutcome (curEnv : Ex.env, nextEnv : Ex.env, out : I.outcome, showVals : bool) : Ex.env =
        case out of
          I.Done vs =>
            (if showVals then (printResultValues vs; flush ()) else ();
             nextEnv)
        | I.Uncaught cond =>
            (flush ();
             eprint ("condition: " ^ U.formatInterpSimple cond ^ "\n");
             curEnv)
        | I.StepLimit =>
            (flush ();
             eprint ("step limit exceeded\n");
             curEnv)
      val bootChunks = U.readManifestChunks (opts, progName)
      val env1 =
        List.foldl (fn ({file, text}, curEnv) =>
          let
            val res = Ex.expandStdlibSource (curEnv, file, text)
            val prog = #program res
          in
            reportOutcome (curEnv, #env res, I.loadProgram (vm, prog), false)
          end) env0 bootChunks
      val userChunks = U.readInputs opts
      val env2 =
        List.foldl (fn ({file, text}, curEnv) =>
          let
            val res = Ex.expandCompileFileSource (curEnv, file, text)
            val prog = #program res
          in
            reportOutcome (curEnv, #env res, I.loadProgram (vm, prog), false)
          end) env1 userChunks
      val () =
        if not (#quiet opts) then
          print ("rlisp " ^ Config.version ^ " (ANSI Common Lisp; minimal REPL)\n")
        else ()
      fun promptName curEnv =
        case ClPackage.packageName (Ex.currentPackage curEnv) of
          SOME nm => nm ^ "> "
        | NONE => "CL-USER> "
      fun loop (curEnv : Ex.env, buf : string) : int =
        let
          val () =
            if buf = "" then (print (promptName curEnv); flush ())
            else (print "  "; flush ())
        in
          case TextIO.inputLine TextIO.stdIn of
            NONE => (if buf = "" andalso not (#quiet opts) then print "\n" else (); 0)
          | SOME line =>
              let val nextBuf = buf ^ line in
                case R.completeness (rCfg, nextBuf) of
                  R.Incomplete => loop (curEnv, nextBuf)
                | R.Invalid (sp, msg) =>
                    (eprint (S.formatSpan sp ^ ": read error: " ^ msg ^ "\n");
                     loop (curEnv, ""))
                | R.Complete =>
                    let
                      val trimmed = Ascii.trimWith Char.isSpace nextBuf
                    in
                      if trimmed = "" then loop (curEnv, "")
                      else if trimmed = ",quit" orelse trimmed = "(quit)" then 0
                      else
                        let
                          val res = Ex.expandCompileFileSource (curEnv, "<repl>", nextBuf)
                          val prog = #program res
                          val env' = reportOutcome (curEnv, #env res, I.loadProgram (vm, prog), true)
                        in
                          loop (env', "")
                        end
                        handle R.ReadError err =>
                                 (eprint (R.formatError err ^ "\n"); loop (curEnv, ""))
                             | Ex.ExpandError err =>
                                 (eprint (Ex.formatError err ^ "\n"); loop (curEnv, ""))
                    end
              end
        end
    in
      loop (env2, "")
    end

  (* ---- Main Lisp source workflow ---- *)

  fun runLisp (opts : O.options, progName : string) : int =
    if #dumpTokens opts then runDumpTokens opts
    else if #parseOnly opts orelse #printSrc opts orelse #dumpAst opts then
      runParseAndPrint opts
    else
      let
        val isExprOnly = not (null (#evalExprs opts)) andalso null (#files opts)
      in
        case #output opts of
          SOME out =>
            if #expandOnly opts orelse #checkOnly opts then
              (ignore (U.checkInputsOnly (opts, progName)); 0)
            else if #dumpExpanded opts orelse #dumpCore opts then
              let val built = U.expandInputs (opts, progName) in
                print (CT.toString (#coreProg built) ^ "\n");
                0
              end
            else
              (U.compileInputToBytecode {
                 opts = opts,
                 progName = progName,
                 isExprEntry = isExprOnly,
                 out = out
               };
               0)
        | NONE =>
            if #expandOnly opts orelse #checkOnly opts then
              (ignore (U.checkInputsOnly (opts, progName)); 0)
            else
              let
                val built = U.expandInputs (opts, progName)
                val coreProg = #coreProg built
              in
                if #dumpExpanded opts orelse #dumpCore opts then
                  (print (CT.toString coreProg ^ "\n"); 0)
                else
                  interpretCore (opts, coreProg, isExprOnly, SOME (#env built))
              end
      end

  fun hasBatchOnlyFlag (opts : O.options) : bool =
    Option.isSome (#output opts)
    orelse Option.isSome (#emitStdlib opts)
    orelse #compileFile opts
    orelse #checkOnly opts
    orelse #parseOnly opts
    orelse #expandOnly opts
    orelse #printSrc opts
    orelse #dumpTokens opts
    orelse #dumpAst opts
    orelse #dumpExpanded opts
    orelse #dumpCore opts
    orelse #verifyStore opts
    orelse not (null (#readCore opts))

  fun run (opts : O.options, progName : string) : int =
    case #emitStdlib opts of
      SOME dir => (U.emitStdlib (opts, progName, dir); 0)
    | NONE =>
        if not (null (#readCore opts)) then runReadCore (opts, progName)
        else if #compileFile opts then runCompileFile (opts, progName)
        else if #repl opts andalso not (hasBatchOnlyFlag opts) then ReplLoop.run (opts, progName)
        else if null (#files opts) andalso null (#evalExprs opts) then
          if hasBatchOnlyFlag opts then
            raise O.Usage "nothing to do: specify FILE.lisp, -e EXPR, or --read-core FILE"
          else
            ReplLoop.run (opts, progName)
        else
          runLisp (opts, progName)
end
