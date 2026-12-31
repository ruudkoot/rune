(* Execution and compilation driver for rprolog
   (docs/plans/language/prolog.md, M10 and M15).

   Implements front-end inspection modes (`--parse-only`, `--print`,
   `--print-canonical`, `--dump-tokens`, `--dump-ast`, `--dump-iface`,
   `--dump-usages`, `--dump-wam`, `--check-only`), direct `--read-wam`
   handling, `WamInterp` reference execution with synchronized `PlBuiltins`
   and solver/dict trails, and bytecode compilation via `WamToMid` and
   `SupportAbi`. *)
structure RprologDriver =
struct
  (* many lines, so into the block of stdOut: print would write each *)
  fun print s = TextIO.output (TextIO.stdOut, s)

  structure O = RprologOptions
  structure I = RprologIface
  structure U = RprologUnits
  structure W = Wam
  structure WT = WamText
  structure WL = WamLint
  structure WI = WamInterp

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)
  fun flush () : unit = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr)

  (* ---- WAM stage wrapper (`--dump-after=wam`, `--lint=0..3`, `--pass-stats`) ---- *)

  fun wamRoundTrip (prog : W.program) : unit =
    let
      val s1 = WT.show prog
      val p2 = WT.parse s1
               handle WT.ParseError (line, msg) =>
                 raise Error.Bug ("WamText round-trip parse error at line " ^ Int.toString line ^ ": " ^ msg)
      val s2 = WT.show p2
    in
      if s1 = s2 then ()
      else raise Error.Bug "WamText round-trip is not idempotent"
    end

  fun wamSize (prog : W.program) : int =
    List.foldl (fn (p : W.proc, acc) =>
      List.foldl (fn (b : W.block, a) => a + List.length (#instrs b)) acc (#blocks p))
      0 (#procs prog)

  fun checkWam (prog : W.program) : unit =
    (if Pass.linting' 0 then WL.check prog else ();
     Pass.checkAt ("wam-roundtrip", 3) wamRoundTrip prog)

  fun wamStage (f : unit -> W.program) : W.program =
    Pass.stage {
      name = "wam",
      showIn = NONE,
      show = WT.show,
      check = checkWam,
      size = wamSize
    } f ()

  (* ---- Front-end inspection modes ---- *)

  fun runDumpTokens (opts : O.options) : int =
    let
      val lexCfg = #lexer (O.parserState opts)
      fun one file =
        let
          val src = U.readFile file
          val toks = PlLexer.tokenizeString (lexCfg, file, src)
        in
          List.app (fn {token, span} =>
            print (PlSource.formatSpan span ^ ": " ^ PlToken.show token ^ "\n")) toks
        end
    in
      List.app one (#files opts);
      0
    end

  fun runParseAndPrint (opts : O.options) : int =
    let
      val initSt = O.parserState opts
      fun one file =
        let
          val src = U.readFile file
          val (items, finalSt) = PlParser.parseFile (initSt, file, src)
          val printOpts : PlPrint.options = {
            quoted = false,
            ignoreOps = false,
            numbervars = false,
            maxDepth = NONE,
            opTable = #ops finalSt
          }
        in
          if #parseOnly opts then ()
          else if #printCanonical opts then
            List.app (fn it => print (PlPrint.showItem PlPrint.canonicalOptions it ^ "\n")) items
          else if #printSrc opts then
            List.app (fn it => print (PlPrint.showItem printOpts it ^ "\n")) items
          else if #dumpAst opts then
            List.app (fn it => print (PlPrint.showItemAst it ^ "\n")) items
          else ()
        end
    in
      List.app one (#files opts);
      0
    end

  (* ---- WamInterp execution with full PlBuiltins & solver trail ---- *)

  fun interpretWam (opts : O.options, prog : W.program) : int =
    let
      val swiMode = O.isSwiRuntime opts
      val standalone = #standalone opts
      val envRef : PlBuiltins.runtime_env option ref = ref NONE

      fun ensureEnv (pst : PlTerm.state) : PlBuiltins.runtime_env =
        case !envRef of
          SOME e => e
        | NONE =>
            let
              val e = PlBuiltins.createEnvWithTerm (pst, swiMode)
            in
              List.app (fn ext => PlBuiltins.enableExtension (e, ext)) (#extensions opts);
              #unknown e := O.unknownModeString (#unknown opts);
              #haltHook e := SOME (fn code => raise PlBuiltins.Halted code);
              envRef := SOME e;
              e
            end

      fun writeStrOut (pst : PlTerm.state, s : string) : unit =
        if standalone then TextIO.output (TextIO.stdOut, s)
        else
          let val e = ensureEnv pst in
            PlIo.putString (pst, #io e, PlIo.currentOutput (#io e), s)
          end

      fun formatTermStandalone (pst : PlTerm.state, t : PlTerm.term) : string =
        let
          val atoms = PlTerm.atoms pst
          val functors = PlTerm.functors pst
          fun fmtSign s =
            if String.size s > 0 andalso String.sub (s, 0) = #"~" then
              "-" ^ String.extract (s, 1, NONE)
            else s
          fun go tm =
            case PlTerm.deref tm of
              PlTerm.Atom aid => PlTerm.atomName (atoms, aid)
            | PlTerm.Fix n => fmtSign (Int.toString n)
            | PlTerm.Int z => fmtSign (IntInf.toString z)
            | PlTerm.Float r => String.translate (fn #"~" => "-" | c => String.str c) (Real.toString r)
            | PlTerm.String s => s
            | PlTerm.Var r =>
                (case !r of
                   PlTerm.Unbound (vid, _, _) => "_" ^ Int.toString vid
                 | PlTerm.Bound _ => "_?")
            | PlTerm.List (h, tl) => "[" ^ go h ^ "|" ^ go tl ^ "]"
            | PlTerm.Str1 (fid, a1) =>
                let val (aid, _) = PlTerm.functorInfo (functors, fid) in
                  PlTerm.atomName (atoms, aid) ^ "(" ^ go a1 ^ ")"
                end
            | PlTerm.Str2 (fid, a1, a2) =>
                let val (aid, _) = PlTerm.functorInfo (functors, fid) in
                  PlTerm.atomName (atoms, aid) ^ "(" ^ go a1 ^ "," ^ go a2 ^ ")"
                end
            | PlTerm.Str3 (fid, a1, a2, a3) =>
                let val (aid, _) = PlTerm.functorInfo (functors, fid) in
                  PlTerm.atomName (atoms, aid) ^ "(" ^ go a1 ^ "," ^ go a2 ^ "," ^ go a3 ^ ")"
                end
            | PlTerm.Str (fid, args) =>
                let
                  val (aid, _) = PlTerm.functorInfo (functors, fid)
                  val elems = List.tabulate (Vector.length args, fn i => go (Vector.sub (args, i)))
                in
                  PlTerm.atomName (atoms, aid) ^ "(" ^ String.concatWith "," elems ^ ")"
                end
            | _ => "<term>"
        in
          go t
        end

      val extraBuiltins : (string * WI.builtin_fn) list = [
        ("print_string", fn (pst, args) =>
          case args of
            [a] =>
              (case PlTerm.deref a of
                 PlTerm.String s => (writeStrOut (pst, s); WI.BuiltinOk NONE)
               | PlTerm.Atom aid =>
                   (writeStrOut (pst, PlTerm.atomName (PlTerm.atoms pst, aid));
                    WI.BuiltinOk NONE)
               | other =>
                   if standalone then
                     (writeStrOut (pst, formatTermStandalone (pst, other)); WI.BuiltinOk NONE)
                   else
                     PlBuiltins.dispatch (ensureEnv pst, "write", [other]))
          | _ => WI.BuiltinFail),
        ("print_term", fn (pst, args) =>
          case args of
            [a] =>
              if standalone then
                (TextIO.output (TextIO.stdOut, formatTermStandalone (pst, a)); WI.BuiltinOk NONE)
              else
                PlBuiltins.dispatch (ensureEnv pst, "write", [a])
          | _ => WI.BuiltinFail),
        ("$report_binding", fn (pst, args) =>
          case args of
            [nmT, valT] =>
              let
                val nm =
                  case PlTerm.deref nmT of
                    PlTerm.String s => s
                  | PlTerm.Atom aid => PlTerm.atomName (PlTerm.atoms pst, aid)
                  | _ => "_"
                val formatted =
                  if standalone then formatTermStandalone (pst, valT)
                  else
                    let
                      val e = ensureEnv pst
                      val wopts : PlIo.write_opts = {
                        quoted = true,
                        ignoreOps = false,
                        numbervars = true,
                        maxDepth = NONE,
                        variableNames = [],
                        opTable = !(#ops e)
                      }
                    in
                      PlIo.formatTerm (pst, valT, wopts)
                    end
              in
                writeStrOut (pst, nm ^ " = " ^ formatted ^ "\n");
                WI.BuiltinOk NONE
              end
          | _ => WI.BuiltinFail)
      ]

      val builtinTable : (string * WI.builtin_fn) list =
        extraBuiltins
        @ List.map (fn nm => (nm, fn (pst, args) => PlBuiltins.dispatch (ensureEnv pst, nm, args)))
                   PlBuiltins.allBuiltinNames

      val cfg : WI.config = {
        steps = #steps opts,
        occurs_check = #occursCheck opts,
        builtins = builtinTable,
        wakeup = NONE,
        dynamic = NONE
      }

      val vm = WI.create (prog, cfg)
      val env = ensureEnv (WI.state vm)
      val () = WI.setSolverTrail (vm, SOME (PlBuiltins.solverTrailHooks env))

      fun flushAll () = (PlIo.flushAll (#io env); flush ())

      fun formatBall (ball : PlTerm.term) : string =
        let
          val wopts : PlIo.write_opts = {
            quoted = true,
            ignoreOps = false,
            numbervars = true,
            maxDepth = NONE,
            variableNames = [],
            opTable = !(#ops env)
          }
        in
          PlIo.formatTerm (WI.state vm, ball, wopts)
          handle _ => PlTerm.toString (WI.state vm) ball
        end
    in
      let
        val outcome =
          Pass.stage {name = "interpret", showIn = NONE, show = fn _ => "", check = fn _ => (), size = fn _ => 0}
                     WI.runInit vm
      in
        flushAll ();
        case outcome of
          WI.Success _ => 0
        | WI.Failure => (eprint "rprolog: initialization goal failed\n"; 1)
        | WI.Uncaught ball => (eprint ("rprolog: uncaught exception: " ^ formatBall ball ^ "\n"); 1)
        | WI.StepLimit =>
            (eprint ("rprolog: step limit exceeded (" ^ Int.toString (getOpt (#steps opts, 0)) ^ ")\n"); 1)
      end
      handle PlBuiltins.Halted code => (flushAll (); code)
           | WI.Stuck msg => (flushAll (); eprint ("rprolog: WAM interpreter stuck: " ^ msg ^ "\n"); 1)
    end

  (* ---- `--read-wam FILE` workflow ---- *)

  fun runReadWam (opts : O.options, progName : string) : int =
    let
      val wamFiles = #readWam opts
      fun parseOne f =
        WT.parse (U.readFile f)
        handle WT.ParseError (line, msg) =>
          raise U.Error (f ^ ":" ^ Int.toString line ^ ": WAM parse error: " ^ msg)
      val prog =
        wamStage (fn () =>
          case wamFiles of
            [f] => parseOne f
          | f :: _ =>
              (* Multiple WAM files: parse each and merge deterministically *)
              let
                val progs = List.map parseOne wamFiles
                val fakeUnits : U.built_unit list =
                  List.map (fn (w, idx) =>
                    {name = "wam:" ^ Int.toString idx,
                     moduleName = "user",
                     iface = {name = "user", mode = #moduleMode opts, exportedPreds = [],
                              exportedOps = [], exportedMeta = [], dependencies = []},
                     usages = [],
                     wam = w,
                     definedPis = List.map #pi (#procs w),
                     sum = "", cached = false})
                    (ListPair.zip (progs, List.tabulate (List.length progs, fn i => i)))
              in
                #1 (U.joinWamPrograms (opts, fakeUnits, "user", #ops (O.parserState opts), [], []))
              end
          | [] => raise U.Error "--read-wam requires at least one file")
    in
      if #dumpWam opts then (print (WT.show prog); 0)
      else if #checkOnly opts then 0
      else
        case #output opts of
          SOME out =>
            (U.compileToBytecode {
               opts = opts,
               progName = progName,
               entryModule = "user",
               prog = prog,
               storeDir = NONE,
               readLayers = [],
               out = out
             };
             0)
        | NONE => interpretWam (opts, prog)
    end

  (* ---- Main Prolog source workflow ---- *)

  fun runProlog (opts : O.options, progName : string) : int =
    if #dumpTokens opts then runDumpTokens opts
    else if #parseOnly opts orelse #printSrc opts orelse #printCanonical opts orelse #dumpAst opts then
      runParseAndPrint opts
    else if not (#standalone opts) andalso Option.isSome (#output opts)
            andalso not (#dumpIface opts orelse #dumpUsages opts orelse #dumpWam opts orelse #checkOnly opts)
            andalso not (Pass.asked (Pass.dumpAfter, "wam")) then
      (U.compileInputToBytecode {
         opts = opts,
         progName = progName,
         files = #files opts,
         out = valOf (#output opts)
       };
       0)
    else
      let
        val built = U.buildProgram (opts, progName, #files opts)
        val prog = wamStage (fn () => #program built)
      in
        if #dumpIface opts then
          (List.app (fn iface => print (I.show iface)) (#allIfaces built); 0)
        else if #dumpUsages opts then
          (List.app (fn (u : U.built_unit) => print (I.showUsages (#name u, #usages u))) (#units built); 0)
        else if #dumpWam opts then
          (print (WT.show prog); 0)
        else if #checkOnly opts then
          0
        else
          case #output opts of
            SOME out =>
              (U.compileToBytecode {
                 opts = opts,
                 progName = progName,
                 entryModule = #entryModule built,
                 prog = prog,
                 storeDir = #storeDir built,
                 readLayers = #readLayers built,
                 out = out
               };
               0)
          | NONE =>
              interpretWam (opts, prog)
      end

  fun run (opts : O.options, progName : string) : int =
    case #emitStdlib opts of
      SOME dir => (U.emitStdlib (opts, progName, dir); 0)
    | NONE =>
        if not (null (#readWam opts)) then runReadWam (opts, progName)
        else if null (#files opts) andalso Option.isSome (#goal opts) then
          (* Allow running a standalone `-g GOAL` without an explicit `.pl` file! *)
          runProlog (opts, progName)
        else if null (#files opts) then
          raise O.Usage "nothing to do: specify FILE.pl, -g GOAL, or --read-wam FILE"
        else
          runProlog (opts, progName)
end
