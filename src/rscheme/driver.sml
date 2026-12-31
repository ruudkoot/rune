(* Execution and compilation driver for rscheme (docs/plans/language/scheme.md, M9, M26).

   Implements front-end inspection modes (`--parse-only`, `--print`,
   `--dump-tokens`, `--dump-ast`, `--expand-only`, `--dump-expanded`,
   `--dump-core`, `--check-only`), `--read-core` handling, `ScmInterp`
   execution with boot primitives, interactive REPL entry via `ReplLoop`,
   and bytecode compilation via `ScmToMid` and `ScmSupportAbi`. *)
structure ScmDriver =
struct
  (* many lines, so into the block of stdOut: print would write each *)
  fun print s = TextIO.output (TextIO.stdOut, s)

  structure O = ScmOptions
  structure U = ScmUnits
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure L = ScmLexer
  structure R = ScmReader
  structure P = ScmPrint
  structure Stx = ScmSyntaxObj
  structure Ex = ScmExpand
  structure EL = ScmExpandLint
  structure C = ScmCore
  structure CL = ScmCoreLint
  structure CT = ScmCoreText
  structure I = ScmInterp

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)
  fun flush () : unit = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr)

  (* ---- Front-end inspection modes ---- *)

  fun runDumpTokens (opts : O.options) : int =
    let
      val cfg = O.dialectConfig opts
      val chunks = U.readInputs opts
      fun one ({file, text} : U.source_chunk) =
        let val toks = L.tokenize (cfg, file, text) in
          List.app (fn tok =>
            print (S.formatSpan (#span tok) ^ ": " ^ L.tokenToString tok ^ "\n")) toks
        end
    in
      List.app one chunks;
      0
    end

  fun runParseAndPrint (opts : O.options) : int =
    let
      val cfg = O.dialectConfig opts
      val std = #std opts
      val chunks = U.readInputs opts
      fun one ({file, text} : U.source_chunk) =
        let val spanned = R.readSpanned (cfg, file, text) in
          if #parseOnly opts then ()
          else if #printSrc opts then
            List.app (fn spn =>
              print (P.formatDatumFor std P.Write (Da.toDatum spn) ^ "\n")) spanned
          else if #dumpAst opts then
            List.app (fn spn =>
              print (S.formatSpan (Da.spanOf spn) ^ ": "
                     ^ P.formatDatumFor std P.Write (Da.toDatum spn) ^ "\n")) spanned
          else ()
        end
    in
      List.app one chunks;
      0
    end

  fun runDumpExpanded (opts : O.options, progName : string) : int =
    let
      val cfg = O.dialectConfig opts
      val std = #std opts
      val userChunks = U.readInputs opts
      val userSpanned =
        List.concat (List.map (fn {file, text} => R.readSpanned (cfg, file, text)) userChunks)
      val userStxs = List.map Stx.fromSpanned userSpanned
    in
      if (std = D.R7rsSmall orelse std = D.R6rs) andalso U.spannedUsesLibrarySystem userSpanned then
        let val built = U.expandInputs (opts, progName) in
          print (CT.show (#coreProg built) ^ "\n");
          0
        end
      else
        let
          val env0 = U.extendExpandEnv (cfg, Ex.initialEnv cfg)
          val envPre =
            if std = D.Ieee1178 orelse std = D.R4rs orelse std = D.R5rs then
              let
                val mChunks = U.readManifestChunks (opts, progName)
                val mSpanned =
                  List.concat (List.map (fn {file, text} => R.readSpanned (cfg, file, text)) mChunks)
                val mStxs = List.map Stx.fromSpanned mSpanned
              in
                if null mStxs then env0
                else #env (Ex.expand (env0, mStxs))
              end
            else env0
          val res = Ex.expand (envPre, userStxs)
          val () = if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res) else ()
          val envAfter = #env res
          fun showOne s =
            let val expStx = Ex.expandToSyntax (envAfter, s) in
              print (P.formatDatumFor std P.Write (Stx.syntaxToDatum expStx) ^ "\n")
            end
        in
          List.app showOne userStxs;
          0
        end
    end

  (* ---- ScmInterp execution ---- *)

  fun printResultValue (std : D.std, v : I.value) : unit =
    case v of
      I.VVoid => ()
    | I.VMulti vec =>
        Vector.app (fn x =>
          case x of
            I.VVoid => ()
          | _ => print (U.formatInterpValue (std, P.Write, x) ^ "\n")) vec
    | _ => print (U.formatInterpValue (std, P.Write, v) ^ "\n")

  fun interpretCore (opts : O.options, progName : string, prog : C.program, printRes : bool) : int =
    let
      val sess = U.createInterpSession (opts, progName, prog)
      val vm = U.sessionVm sess
      val () = U.installBootGlobalsInSession (sess, prog)
      val outcome =
        Pass.stage {name = "interpret", showIn = NONE, show = fn _ => "", check = fn _ => (), size = fn _ => 0}
                   I.run vm
    in
      flush ();
      case outcome of
        I.Done v =>
          (if printRes then printResultValue (#std opts, v) else ();
           flush ();
           0)
      | I.Uncaught ex =>
          (eprint ("rscheme: uncaught exception: "
                   ^ U.formatInterpValue (#std opts, P.Write, ex) ^ "\n");
           1)
      | I.StepLimit =>
          (eprint ("rscheme: step limit exceeded ("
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
          val seen : unit StringMap.map ref = ref StringMap.empty
          val globsRev : (C.lib_ref * int * string) list ref = ref []
          val initsRev : C.core_exp list ref = ref []
          fun addGlob (g as (lib, slot, _)) =
            let val k = C.libRefToString lib ^ "#" ^ Int.toString slot in
              if StringMap.member (!seen, k) then ()
              else (seen := StringMap.insert (!seen, k, ()); globsRev := g :: !globsRev)
            end
        in
          List.app (fn p : C.program =>
            (List.app addGlob (#globals p);
             initsRev := #init p :: !initsRev)) progs;
          {globals = List.rev (!globsRev), init = C.Begin (List.rev (!initsRev))}
        end

  fun runReadCore (opts : O.options, progName : string) : int =
    let
      fun parseOne f =
        CT.parse (U.readFile f)
        handle CT.ParseError (off, msg) =>
          raise U.Error (f ^ ":" ^ Int.toString off ^ ": ScmCore parse error: " ^ msg)
      val rawProg = mergeCorePrograms (List.map parseOne (#readCore opts))
      val () = CL.check rawProg
      val coreProg =
        Pass.stage {
          name = "core",
          showIn = NONE,
          show = CT.show,
          check = fn p => if Pass.linting' 0 then CL.checkPhase CL.PostLower p else (),
          size = fn p => String.size (CT.show p)
        } (fn p => ScmAssignConv.convertProgram (ScmLetrec.fixProgram p)) rawProg
    in
      if #dumpCore opts then (print (CT.show coreProg ^ "\n"); 0)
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
        | NONE => interpretCore (opts, progName, coreProg, false)
    end

  (* ---- Main Scheme source workflow ---- *)

  fun runScheme (opts : O.options, progName : string) : int =
    if #dumpTokens opts then runDumpTokens opts
    else if #parseOnly opts orelse #printSrc opts orelse #dumpAst opts then
      runParseAndPrint opts
    else if #dumpExpanded opts then
      runDumpExpanded (opts, progName)
    else
      let
        val isExprOnly = not (null (#evalExprs opts)) andalso null (#files opts)
      in
        if #expandOnly opts orelse #dumpCore opts orelse #checkOnly opts then
          let
            val built = U.expandInputs (opts, progName)
            val coreProg = #coreProg built
          in
            if #expandOnly opts then 0
            else if #dumpCore opts then (print (CT.show coreProg ^ "\n"); 0)
            else 0
          end
        else
          case #output opts of
            SOME out =>
              (U.compileInputToBytecode {
                 opts = opts,
                 progName = progName,
                 isExprEntry = isExprOnly,
                 out = out
               };
               0)
          | NONE =>
              let
                val built = U.expandInputs (opts, progName)
                val coreProg = #coreProg built
              in
                interpretCore (opts, progName, coreProg, isExprOnly)
              end
      end

  fun hasBatchOnlyFlag (opts : O.options) : bool =
    Option.isSome (#output opts)
    orelse Option.isSome (#emitStdlib opts)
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
        else if #repl opts andalso not (hasBatchOnlyFlag opts) then ReplLoop.run (opts, progName)
        else if null (#files opts) andalso null (#evalExprs opts) then
          if hasBatchOnlyFlag opts then
            raise O.Usage "nothing to do: specify FILE.scm, -e EXPR, or --read-core FILE"
          else
            ReplLoop.run (opts, progName)
        else
          runScheme (opts, progName)
end
