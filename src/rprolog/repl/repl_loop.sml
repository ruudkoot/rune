(* Core interactive REPL loop, query compilation/execution, `break/0` nested
   levels, `abort/0`, `Ctrl-C` interrupt action menu, and `$repl_call` session
   dispatcher for rprolog (docs/plans/language/prolog-repl.md, M3, M8, M9). *)
structure ReplLoop =
struct
  structure O = RprologOptions
  structure U = RprologUnits
  structure M = PlModule
  structure C = PlCompile
  structure W = Wam
  structure WI = WamInterp

  exception AbortToTopLevel
  exception ExitReplLoop of int

  (* ---- Interrupt masking helpers (matching src/repl/repl.sml) ---- *)

  fun masked (f : unit -> 'a) : 'a =
    let val was = Runtime.maskInterrupt true in
      (f () before ignore (Runtime.maskInterrupt was))
      handle e => (ignore (Runtime.maskInterrupt was); raise e)
    end

  fun unmasked (f : unit -> 'a) : 'a =
    ((ignore (Runtime.maskInterrupt false); f ()) before ignore (Runtime.maskInterrupt true))
    handle e => (ignore (Runtime.maskInterrupt true); raise e)

  (* ---- Formatting helpers ---- *)

  fun trim (s : string) : string =
    let
      val sub = Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s))
    in
      Substring.string sub
    end

  fun ensureFullStop (s : string) : string =
    let val t = trim s in
      if String.isSuffix "." t then t else t ^ " ."
    end

  fun formatBall (sess : ReplSession.session, ball : PlTerm.term) : string =
    let
      val st = WI.state (#vm sess)
      val wopts : PlIo.write_opts = {
        quoted = true,
        ignoreOps = false,
        numbervars = true,
        maxDepth = NONE,
        variableNames = [],
        opTable = !(#opTable sess)
      }
    in
      PlIo.formatTerm (st, ball, wopts)
      handle _ => PlTerm.toString st ball
    end

  fun reportReplError (ex : exn) : unit =
    let
      val msg =
        case ex of
          PlSource.SyntaxError err => PlSource.formatError err
        | PlModule.ModuleError err => PlModule.formatError err
        | PlDcg.DcgError err => PlDcg.formatError err
        | PlTableExpand.TableError err => PlTableExpand.formatError err
        | PlChr.ChrError err => PlChr.formatError err
        | PlCompile.CompileError err => PlCompile.formatError err
        | WamText.ParseError (line, m) => "line " ^ Int.toString line ^ ": WAM syntax error: " ^ m
        | WamLint.LintError m => "WAM lint error: " ^ m
        | WI.Stuck m => "WAM interpreter stuck: " ^ m
        | U.Error m => m
        | O.Usage m => m
        | IO.Io {name, function, cause} =>
            name ^ ": " ^ function ^ ": "
            ^ (case cause of OS.SysErr (m, _) => m | _ => General.exnMessage cause)
        | _ => General.exnMessage ex
    in
      ReplFront.freshLine ();
      ReplFront.err (ReplFront.paint "error" ("ERROR: " ^ msg) ^ "\n")
    end

  (* ---- Prompt expansion (`toplevel_prompt`) ---- *)

  fun collapseLeadingSpaces (s : string) : string =
    let
      val n = String.size s
      fun skip i = if i < n andalso String.sub (s, i) = #" " then skip (i + 1) else i
      val s1 = String.extract (s, skip 0, NONE)
      (* Collapse runs of multiple spaces into one space (preserving trailing space) *)
      val m = String.size s1
      fun go (i, prevSp, acc) =
        if i >= m then String.implode (List.rev acc)
        else
          let val c = String.sub (s1, i) in
            if c = #" " andalso prevSp then go (i + 1, true, acc)
            else go (i + 1, c = #" ", c :: acc)
          end
    in
      go (0, false, [])
    end

  fun buildPrompt (sess : ReplSession.session, histNum : int) : string =
    let
      val st = WI.state (#vm sess)
      val tmpl =
        case ReplSession.getFlag (sess, "toplevel_prompt") of
          SOME (PlTerm.Atom aid) => PlTerm.atomName (PlTerm.atoms st, aid)
        | SOME (PlTerm.String s) => s
        | _ => "~m~d~l~! ?- "
      val modPart =
        let val m = !(#typeInMod sess) in
          if m = "user" orelse m = "" then "" else m ^ ": "
        end
      val dbgPart =
        if ReplDebug.isTracing sess then "[trace] "
        else if ReplDebug.isDebugging sess then "[debug] "
        else ""
      val lvlPart =
        let val lv = !(#breakLevel sess) in
          if lv > 0 then "[" ^ Int.toString lv ^ "] " else ""
        end
      val n = String.size tmpl
      fun expand (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if String.sub (tmpl, i) = #"~" andalso i + 1 < n then
          let
            val code = String.sub (tmpl, i + 1)
            val rep =
              case code of
                #"m" => modPart
              | #"d" => dbgPart
              | #"l" => lvlPart
              | #"!" => ""
              | #"n" => Int.toString histNum
              | #"~" => "~"
              | c => "~" ^ String.str c
          in
            expand (i + 2, rep :: acc)
          end
        else
          expand (i + 1, String.str (String.sub (tmpl, i)) :: acc)
    in
      collapseLeadingSpaces (expand (0, []))
    end

  (* ---- Synchronize Prolog flags that affect terminal UI ---- *)

  fun syncUiFlags (sess : ReplSession.session) : unit =
    let val st = WI.state (#vm sess) in
      (case ReplSession.getFlag (sess, "rprolog_keys") of
         SOME (PlTerm.Atom aid) =>
           (case PlTerm.atomName (PlTerm.atoms st, aid) of
              "vi" => ReplFront.setKeys LineEdit.Vi
            | "emacs" => ReplFront.setKeys LineEdit.Emacs
            | _ => ())
       | _ => ());
      (case ReplSession.getFlag (sess, "color_term") of
         SOME (PlTerm.Atom aid) =>
           (case PlTerm.atomName (PlTerm.atoms st, aid) of
              "false" =>
                if ReplFront.getColorChoice () <> Color.Never then
                  ReplFront.setColorChoice Color.Never
                else ()
            | "true" =>
                if ReplFront.getColorChoice () = Color.Never then
                  ReplFront.setColorChoice Color.WhenTerminal
                else ()
            | _ => ())
       | _ => ());
      (case ReplSession.getFlag (sess, "debug") of
         SOME (PlTerm.Atom aid) =>
           (case PlTerm.atomName (PlTerm.atoms st, aid) of
              "on" =>
                if not (ReplDebug.isDebugging sess) andalso not (ReplDebug.isTracing sess) then
                  ReplDebug.enableDebug sess
                else ()
            | "true" =>
                if not (ReplDebug.isDebugging sess) andalso not (ReplDebug.isTracing sess) then
                  ReplDebug.enableDebug sess
                else ()
            | "off" =>
                if ReplDebug.isDebugging sess orelse ReplDebug.isTracing sess then
                  ReplDebug.disableDebug sess
                else ()
            | "false" =>
                if ReplDebug.isDebugging sess orelse ReplDebug.isTracing sess then
                  ReplDebug.disableDebug sess
                else ()
            | _ => ())
       | _ => ())
    end

  (* ---- Query compilation & temporary-proc cleanup ---- *)

  val querySeq : int ref = ref 0

  fun buildQueryResolved (sess : ReplSession.session, curMod : string) : M.resolved_program =
    let
      val opts = ReplSession.currentOpts sess
      val vm = #vm sess
      val allPis = WI.allProcedures vm
      val dynPis = PlDb.currentPredicates (#db (#env sess))
      val combinedPis = allPis @ dynPis

      (* Collect resolved modules & meta declarations already in the session *)
      val existingMods : M.resolved_module list =
        List.concat (List.map #modules (!(#resolvedProgs sess)))

      fun findExistingMod nm =
        List.find (fn (rm : M.resolved_module) => #name rm = nm) existingMods

      val allModNames : string list =
        let
          fun add (m, acc) = if List.exists (fn x => x = m) acc then acc else m :: acc
          val m0 = add (curMod, ["user"])
          val m1 = List.foldl (fn (pi : W.pi, acc) => add (#module pi, acc)) m0 combinedPis
          val m2 = List.foldl (fn (rm : M.resolved_module, acc) => add (#name rm, acc)) m1 existingMods
        in
          List.filter (fn m => m <> "" andalso m <> "system") m2
        end

      fun pisInMod (m : string) : W.pi list =
        let
          fun dedup ([], acc) = List.rev acc
            | dedup (p :: ps, acc) =
                if List.exists (fn q => W.piEq (p, q)) acc then dedup (ps, acc)
                else dedup (ps, p :: acc)
        in
          dedup (List.filter (fn (pi : W.pi) =>
            #module pi = m andalso not (String.isPrefix "$rq_" (#name pi))
            andalso not (U.isPrivateHelperName (#name pi))) combinedPis, [])
        end

      (* Auto-imports visible unqualified at the REPL prompt:
         1. `toplevel` exported/public predicates (available even in strict ISO REPL)
         2. `user` ISO boot predicates when `curMod <> "user"`
         3. Enabled `autoExtMods` exported predicates when not strict ISO *)
      val toplevelImps : M.import_spec list =
        let
          val fromMod =
            case findExistingMod "toplevel" of
              SOME rm =>
                List.map (fn (p : M.pi, orig : M.qual_pi) =>
                  M.ImportPred {
                    fromModule = "toplevel",
                    origName = #name p,
                    localName = #name p,
                    arity = #arity p,
                    origin = orig,
                    span = PlSource.noSpan
                  }) (#exportedPreds (#iface rm))
            | NONE => []
        in
          if not (null fromMod) then fromMod
          else
            List.mapPartial (fn (pi : W.pi) =>
              if #module pi = "toplevel" andalso not (String.isPrefix "$" (#name pi)) then
                SOME (M.ImportPred {
                  fromModule = "toplevel",
                  origName = #name pi,
                  localName = #name pi,
                  arity = #arity pi,
                  origin = {module = "toplevel", name = #name pi, arity = #arity pi},
                  span = PlSource.noSpan
                })
              else NONE) combinedPis
        end

      val extAutoImps : M.import_spec list =
        if #strictIso opts then []
        else
          let
            val fromBoot =
              List.concat (List.mapPartial (fn (u : U.built_unit) =>
                if List.exists (fn m => m = #moduleName u) U.autoExtMods
                   orelse #moduleName u = "lists" then
                  SOME (List.mapPartial (fn (p : M.pi, orig : M.qual_pi) =>
                    if #moduleName u = "lists"
                       orelse U.extModAllowed (opts, #moduleName u, #name p, #arity p) then
                      SOME (M.ImportPred {
                        fromModule = #moduleName u,
                        origName = #name p,
                        localName = #name p,
                        arity = #arity p,
                        origin = orig,
                        span = PlSource.noSpan
                      })
                    else NONE) (#exportedPreds (#iface u)))
                else NONE) (ReplSession.bootUnits sess))
            val fromMods =
              List.concat (List.mapPartial (fn (rm : M.resolved_module) =>
                if List.exists (fn m => m = #name rm) U.autoExtMods
                   orelse #name rm = "lists" then
                  SOME (List.mapPartial (fn (p : M.pi, orig : M.qual_pi) =>
                    if #name rm = "lists"
                       orelse U.extModAllowed (opts, #name rm, #name p, #arity p) then
                      SOME (M.ImportPred {
                        fromModule = #name rm,
                        origName = #name p,
                        localName = #name p,
                        arity = #arity p,
                        origin = orig,
                        span = PlSource.noSpan
                      })
                    else NONE) (#exportedPreds (#iface rm)))
                else NONE) existingMods)
          in
            fromMods @ fromBoot
          end

      val userFallbackImps : M.import_spec list =
        if curMod = "user" then []
        else
          List.mapPartial (fn (pi : W.pi) =>
            if #module pi = "user" andalso not (String.isPrefix "$" (#name pi)) then
              SOME (M.ImportPred {
                fromModule = "user",
                origName = #name pi,
                localName = #name pi,
                arity = #arity pi,
                origin = {module = "user", name = #name pi, arity = #arity pi},
                span = PlSource.noSpan
              })
            else NONE) combinedPis

      fun makePredDef (localName : string, ar : int, orig : M.qual_pi,
                       impOpt : M.qual_pi option, metaOpt : M.meta_spec option) : M.pred_def =
        {pi = {name = localName, arity = ar},
         qualified = orig,
         exported = false,
         importedFrom = impOpt,
         isDynamic = false,
         isMultifile = false,
         isDiscontiguous = false,
         isTransparent = false,
         meta = metaOpt,
         clauses = []}

      val curOps = !(#opTable sess)

      val timeMetaSpec : M.meta_spec = {
        name = "time",
        arity = 1,
        args = [M.MetaGoal 0],
        span = PlSource.noSpan
      }

      fun buildStubMod (m : string) : M.resolved_module =
        let
          val baseOpt = findExistingMod m
          val baseImps = case baseOpt of SOME rm => #imports rm | NONE => []
          val baseMeta0 = case baseOpt of SOME rm => #metaPreds rm | NONE => []
          val baseMeta =
            if m = "user" andalso not (List.exists (fn (ms : M.meta_spec) => #name ms = "time" andalso #arity ms = 1) baseMeta0) then
              timeMetaSpec :: baseMeta0
            else baseMeta0
          val baseExps = case baseOpt of SOME rm => #exports rm | NONE => []
          val baseExpPreds = case baseOpt of SOME rm => #exportedPreds (#iface rm) | NONE => []
          val localPis = pisInMod m

          fun findMeta (nm, ar) =
            List.find (fn (ms : M.meta_spec) => #name ms = nm andalso #arity ms = ar) baseMeta

          val localPreds =
            List.map (fn (pi : W.pi) =>
              makePredDef (#name pi, #arity pi,
                           {module = #module pi, name = #name pi, arity = #arity pi},
                           NONE, findMeta (#name pi, #arity pi))) localPis

          val allImps =
            if m = curMod then baseImps @ toplevelImps @ extAutoImps @ userFallbackImps
            else baseImps

          fun hasPred (nm, ar, ps : M.pred_def list) =
            List.exists (fn p => #name (#pi p) = nm andalso #arity (#pi p) = ar) ps

          val mergedPreds =
            List.foldl (fn (imp, acc) =>
              case imp of
                M.ImportOp _ => acc
              | M.ImportPred ip =>
                  if hasPred (#localName ip, #arity ip, acc) then acc
                  else
                    let
                      val origMeta =
                        if #module (#origin ip) = "user" andalso #name (#origin ip) = "time" andalso #arity (#origin ip) = 1 then
                          SOME timeMetaSpec
                        else
                          case findExistingMod (#module (#origin ip)) of
                            SOME orm =>
                              List.find (fn (ms : M.meta_spec) =>
                                #name ms = #name (#origin ip) andalso #arity ms = #arity (#origin ip))
                                (#metaPreds orm @ #exportedMeta (#iface orm))
                          | NONE => NONE
                    in
                      acc @ [makePredDef (#localName ip, #arity ip, #origin ip, SOME (#origin ip), origMeta)]
                    end) localPreds allImps

          val iface : M.iface =
            case baseOpt of
              SOME rm => #iface rm
            | NONE =>
                {name = m,
                 mode = #moduleMode opts,
                 exportedPreds = baseExpPreds,
                 exportedOps = [],
                 exportedMeta = baseMeta,
                 dependencies = []}
        in
          {name = m,
           file = "",
           exports = baseExps,
           imports = allImps,
           ops = if m = curMod then curOps else #ops (O.parserState opts),
           exportedOps = #exportedOps iface,
           metaPreds = baseMeta,
           directives = [],
           preds = mergedPreds,
           clauses = [],
           iface = iface}
        end

      val stubMods = List.map buildStubMod allModNames
    in
      {mode = #moduleMode opts,
       entryModule = curMod,
       modules = stubMods,
       allClauses = [],
       initGoals = []}
    end

  (* Build a temporary trampoline stub that routes calls to an unknown or
     runtime-dynamic predicate through `system:$meta_call_opaque/2`, so
     loading a query never pollutes `vm`'s procedure table with fake stubs. *)
  fun makeMetaForwardStub (atoms : PlTerm.atom_table, functors : PlTerm.functor_table,
                           tempPi : W.pi, origPi : W.pi) : W.proc =
    let
      val pb = U.newBuild tempPi
      val ar = #arity origPi
      val rMod = U.bReg pb
      val rGoal = U.bReg pb
      val mkGoal =
        if ar = 0 then W.PutAtom (rGoal, PlTerm.internAtom (atoms, #name origPi))
        else if ar = 2 andalso #name origPi = "." then W.PutList (rGoal, 0, 1)
        else
          let
            val aid = PlTerm.internAtom (atoms, #name origPi)
            val fid = PlTerm.internFunctor (functors, aid, ar)
          in
            W.PutStr (rGoal, fid, List.tabulate (ar, fn i => i))
          end
      val metaOp2 : W.pi = {module = "system", name = "$meta_call_opaque", arity = 2}
    in
      U.bAddBlock (pb, 0, [
        W.PutAtom (rMod, PlTerm.internAtom (atoms, #module origPi)),
        mkGoal,
        W.Execute (metaOp2, [rMod, rGoal])
      ]);
      U.bFinish (pb, 0, W.Nondet, false, false)
    end

  fun compileAndLoadQuery (sess : ReplSession.session, querySrc : string)
                          : W.pi * string list * W.pi list =
    let
      val opts = ReplSession.currentOpts sess
      val vm = #vm sess
      val curMod = !(#typeInMod sess)
      val basePst = ReplSession.parserState sess
      val qResolved = buildQueryResolved (sess, curMod)

      val qCfg : C.config = {
        moduleConfig = {
          mode = #moduleMode opts,
          parserState = basePst,
          libraryPaths = [],
          loadFile = fn _ => NONE
        },
        enableIndexing = true,
        enableDirectCalls = false,
        enableSpans = false,
        expandDcg = true,
        expandTable = false,
        expandChr = false,
        unknown = C.UnknownError
      }
      val qExt = U.userCompileExtFlags (opts, false)
      val qr = C.compileWithQueryExt (qCfg, qExt, qResolved, querySrc)
      val qProg = #program qr
      val rawQPi = #queryPi qr

      val seq = !querySeq
      val () = querySeq := seq + 1
      val pfx = "$rq_" ^ Int.toString seq ^ "_"

      val atoms = PlTerm.atomTableFromVector (#atoms qProg)
      val functors = PlTerm.functorTableFromVector (#functors qProg)

      (* Identify private helpers vs unknown stubs emitted by `PlCompile`. *)
      val stubOriginals : (W.pi * W.pi) list ref = ref []
      val stubIdx = ref 0

      fun isQueryOwned (pi : W.pi) : bool =
        W.piEq (pi, rawQPi) orelse U.isPrivateHelperName (#name pi)

      val () =
        List.app (fn (p : W.proc) =>
          let val pi = #pi p in
            if U.isSystemMetaPi pi orelse W.piEq (pi, U.repeatPi)
               orelse isQueryOwned pi orelse WI.hasProcedure (vm, pi) then ()
            else
              let
                val idx = !stubIdx
                val () = stubIdx := idx + 1
                val tmpPi : W.pi = {
                  module = #module pi,
                  name = pfx ^ "u" ^ Int.toString idx ^ "_" ^ #name pi,
                  arity = #arity pi
                }
              in
                stubOriginals := (pi, tmpPi) :: !stubOriginals
              end
          end) (#procs qProg)

      fun renamePi (pi : W.pi) : W.pi =
        if isQueryOwned pi then
          {module = #module pi, name = pfx ^ #name pi, arity = #arity pi}
        else
          case List.find (fn (orig, _) => W.piEq (orig, pi)) (!stubOriginals) of
            SOME (_, tmp) => tmp
          | NONE => pi

      val atomIdMap = Vector.tabulate (Vector.length (#atoms qProg), fn i => i)
      val funIdMap = Vector.tabulate (Vector.length (#functors qProg), fn i => i)

      val keptProcs =
        List.mapPartial (fn (p : W.proc) =>
          let val pi = #pi p in
            if U.isSystemMetaPi pi orelse W.piEq (pi, U.repeatPi) then NONE
            else if isQueryOwned pi then
              SOME (U.remapProc (atomIdMap, funIdMap, renamePi, p))
            else NONE
          end) (#procs qProg)

      val forwardStubs =
        List.map (fn (origPi, tmpPi) => makeMetaForwardStub (atoms, functors, tmpPi, origPi))
                 (List.rev (!stubOriginals))

      val loadProcs = keptProcs @ forwardStubs
      val loadProg : W.program = {
        atoms = PlTerm.atomTableToVector atoms,
        functors = PlTerm.functorTableToVector functors,
        procs = loadProcs,
        init = []
      }
      val () = WI.loadProcedures (vm, loadProg)
      val tempPis = List.map #pi loadProcs
    in
      (renamePi rawQPi, #vars qr, tempPis)
    end

  fun cleanupTempPis (sess : ReplSession.session, pis : W.pi list) : unit =
    List.app (fn pi => WI.abolishProcedure (#vm sess, pi)) pis

  (* ---- Interrupt action menu (`Ctrl-C`) ---- *)

  fun printInterruptHelp () : unit =
    ReplFront.out
      (ReplFront.paint "help" "Interrupt actions:" ^ "\n" ^
       "  a  abort execution to top-level\n" ^
       "  b  enter nested break level\n" ^
       "  c  continue execution\n" ^
       "  d  enable debug mode and continue\n" ^
       "  t  enable trace mode and continue\n" ^
       "  e  exit rprolog\n" ^
       "  h  show this help\n")

  fun runInterruptMenu (sess : ReplSession.session, runBreak : unit -> unit, canContinue : bool)
                       : WI.interrupt_action =
    masked (fn () =>
      let
        fun loop () =
          case ReplFront.readKey {prompt = "\nAction (h for help) ? ", promptRole = "repl.interrupt"} of
            LineEdit.KeyInterrupted => (ReplFront.out "abort\n"; WI.IntAbort)
          | LineEdit.KeyEnd => (ReplFront.out "exit\n"; WI.IntExit)
          | LineEdit.KeyEvent ev =>
              (case ev of
                 Key.Char (97 (* a *), _) => (ReplFront.out "abort\n"; WI.IntAbort)
               | Key.Char (98 (* b *), _) =>
                   (ReplFront.out "break\n";
                    runBreak ();
                    if canContinue then WI.IntBreak else WI.IntAbort)
               | Key.Char (99 (* c *), _) => (ReplFront.out "continue\n"; WI.IntContinue)
               | Key.Char (100 (* d *), _) =>
                   (ReplFront.out "debug\n";
                    ReplDebug.enableDebug sess;
                    WI.IntDebug)
               | Key.Char (116 (* t *), _) =>
                   (ReplFront.out "trace\n";
                    ReplDebug.enableTrace sess;
                    WI.IntTrace)
               | Key.Char (101 (* e *), _) => (ReplFront.out "exit\n"; WI.IntExit)
               | Key.Char (104 (* h *), _) => (ReplFront.out "help\n"; printInterruptHelp (); loop ())
               | Key.Char (63 (* ? *), _) => (ReplFront.out "help\n"; printInterruptHelp (); loop ())
               | _ => (ReplFront.out "\n"; printInterruptHelp (); loop ()))
      in
        loop ()
      end)

  (* ---- `$repl_call(Op, Args)` utility dispatcher ---- *)

  fun expectAtomArg (st : PlTerm.state, t : PlTerm.term) : string option =
    case PlTerm.deref t of
      PlTerm.Atom aid => SOME (PlTerm.atomName (PlTerm.atoms st, aid))
    | _ => NONE

  fun expectTextArg (st : PlTerm.state, t : PlTerm.term) : string option =
    case PlTerm.deref t of
      PlTerm.Atom aid => SOME (PlTerm.atomName (PlTerm.atoms st, aid))
    | PlTerm.String s => SOME s
    | _ => NONE

  fun expectIntInfArg (t : PlTerm.term) : IntInf.int option =
    case PlTerm.deref t of
      PlTerm.Int z => SOME z
    | _ => NONE

  fun unifyOk (st : PlTerm.state, a : PlTerm.term, b : PlTerm.term) : bool =
    PlTerm.unify st (a, b) = PlTerm.UnifyOk

  fun fmtFixed3 (r : real) : string =
    let val s = Real.fmt (StringCvt.FIX (SOME 3)) r in
      String.translate (fn #"~" => "-" | c => String.str c) s
    end

  type print_term_opts = {
    quoted : bool,
    portray : bool,
    maxDepth : int option,
    stream : PlIo.stream_id option
  }

  fun parsePrintTermOpts (sess : ReplSession.session, optsT : PlTerm.term) : print_term_opts =
    let
      val st = WI.state (#vm sess)
      val io = #io (#env sess)
      fun listElems t =
        let
          fun go (cur, acc) =
            case PlTerm.deref cur of
              PlTerm.Atom aid => if aid = PlTerm.atomNil then List.rev acc else List.rev acc
            | PlTerm.List (h, tl) => go (tl, h :: acc)
            | _ => List.rev acc
        in go (t, []) end
      fun cParts t =
        case PlTerm.deref t of
          PlTerm.Str1 (fid, a1) =>
            SOME (PlTerm.atomName (PlTerm.atoms st, #1 (PlTerm.functorInfo (PlTerm.functors st, fid))), a1)
        | _ => NONE
      fun boolOf (a, d) =
        case expectAtomArg (st, a) of
          SOME "true" => true
        | SOME "false" => false
        | _ => d
      val init : print_term_opts = {quoted = true, portray = true, maxDepth = NONE, stream = NONE}
      fun step (item : PlTerm.term, acc : print_term_opts) : print_term_opts =
        case cParts item of
          SOME ("quoted", a) =>
            {quoted = boolOf (a, #quoted acc), portray = #portray acc, maxDepth = #maxDepth acc, stream = #stream acc}
        | SOME ("portray", a) =>
            {quoted = #quoted acc, portray = boolOf (a, #portray acc), maxDepth = #maxDepth acc, stream = #stream acc}
        | SOME ("max_depth", a) =>
            (case expectIntInfArg a of
               SOME z =>
                 let val d = IntInf.toInt z handle Overflow => 0 in
                   {quoted = #quoted acc, portray = #portray acc,
                    maxDepth = if d <= 0 then NONE else SOME d, stream = #stream acc}
                 end
             | NONE => acc)
        | SOME ("output", a) =>
            let val sid = SOME (PlIo.resolveStream (st, io, a, "print_term/2")) handle _ => #stream acc in
              {quoted = #quoted acc, portray = #portray acc, maxDepth = #maxDepth acc, stream = sid}
            end
        | _ => acc
    in
      List.foldl step init (listElems optsT)
    end

  fun makeReplCallback (sess : ReplSession.session, runBreak : unit -> unit)
                       (opName : string, args : PlTerm.term list) : WI.builtin_result =
    case ReplLoader.handleReplCall (sess, opName, args) of
      SOME res => res
    | NONE =>
    case ReplDebug.handleReplCall (sess, opName, args) of
      SOME res => res
    | NONE =>
    case ReplHelp.handleReplOp (sess, opName, args) of
      SOME res => res
    | NONE =>
        let
          val vm = #vm sess
          val env = #env sess
          val st = WI.state vm
          val io = #io env
          fun atomT s = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, s))
          fun str1 (nm, a) =
            PlTerm.Str1 (PlTerm.internFunctor (PlTerm.functors st, PlTerm.internAtom (PlTerm.atoms st, nm), 1), a)
          fun str2 (nm, a, b) =
            PlTerm.Str2 (PlTerm.internFunctor (PlTerm.functors st, PlTerm.internAtom (PlTerm.atoms st, nm), 2), a, b)
          fun writeToSid (sid, text) =
            (PlIo.putString (st, io, sid, text);
             if sid = PlIo.userOutputId orelse sid = PlIo.userErrorId then
               PlBuiltins.protocolWrite (env, text)
             else ())
        in
          case (opName, args) of
            ("break", []) => (runBreak (); WI.BuiltinOk NONE)
          | ("abort", []) => WI.requestAbort vm
          | ("module", [modT]) =>
              (case PlTerm.deref modT of
                 PlTerm.Var _ =>
                   WI.BuiltinThrow (str2 ("error", atomT "instantiation_error", atomT "module/1"))
               | PlTerm.Atom aid =>
                   let val nm = PlTerm.atomName (PlTerm.atoms st, aid) in
                     #typeInMod sess := nm;
                     WI.BuiltinOk NONE
                   end
               | other =>
                   WI.BuiltinThrow (str2 ("error", str2 ("type_error", atomT "atom", other), atomT "module/1")))
          | ("current_module_out", [modOut]) =>
              if unifyOk (st, modOut, atomT (!(#typeInMod sess))) then WI.BuiltinOk NONE
              else WI.BuiltinFail
          | ("print", [term]) =>
              let
                val s = ReplSession.termToDisplayString (sess, term, {quoted = false, portray = true, maxDepth = NONE})
                val sid = PlIo.currentOutput io
              in
                writeToSid (sid, s);
                WI.BuiltinOk NONE
              end
          | ("print", [streamT, term]) =>
              (let
                 val sid = PlIo.resolveStream (st, io, streamT, "print/2")
                 val s = ReplSession.termToDisplayString (sess, term, {quoted = false, portray = true, maxDepth = NONE})
               in
                 writeToSid (sid, s);
                 WI.BuiltinOk NONE
               end
               handle PlIo.IoError ball => WI.BuiltinThrow ball)
          | ("print_term", [term, optsT]) =>
              let
                val {quoted, portray, maxDepth, stream} = parsePrintTermOpts (sess, optsT)
                val s = ReplSession.termToDisplayString (sess, term, {quoted = quoted, portray = portray, maxDepth = maxDepth})
                val sid = getOpt (stream, PlIo.currentOutput io)
              in
                writeToSid (sid, s);
                WI.BuiltinOk NONE
              end
          | ("time_now", [infsOut, cpuMsOut, wallMsOut]) =>
              let
                val infs = IntInf.fromInt (WI.inferences vm)
                val {usr, sys} = Timer.checkCPUTimer (#startCpu env)
                val cpuMs = Time.toMilliseconds (Time.+ (usr, sys))
                val wallMs = Time.toMilliseconds (Timer.checkRealTimer (#startReal env))
              in
                if unifyOk (st, infsOut, PlTerm.Int infs)
                   andalso unifyOk (st, cpuMsOut, PlTerm.Int cpuMs)
                   andalso unifyOk (st, wallMsOut, PlTerm.Int wallMs)
                then WI.BuiltinOk NONE
                else WI.BuiltinFail
              end
          | ("print_time_stats", [infsDiffT, cpuMsDiffT, wallMsDiffT]) =>
              let
                val z0 = IntInf.fromInt 0
                val infs = getOpt (expectIntInfArg infsDiffT, z0)
                val cpuMs = getOpt (expectIntInfArg cpuMsDiffT, z0)
                val wallMs = getOpt (expectIntInfArg wallMsDiffT, z0)
                val cpuSec = Real.fromLargeInt cpuMs / 1000.0
                val wallSec = Real.fromLargeInt wallMs / 1000.0
                val pct =
                  if IntInf.> (wallMs, z0) then
                    IntInf.div (IntInf.* (cpuMs, IntInf.fromInt 100), wallMs)
                  else if IntInf.> (cpuMs, z0) then IntInf.fromInt 100
                  else z0
                val lips =
                  if IntInf.> (cpuMs, z0) then
                    IntInf.div (IntInf.* (infs, IntInf.fromInt 1000), cpuMs)
                  else if IntInf.> (wallMs, z0) then
                    IntInf.div (IntInf.* (infs, IntInf.fromInt 1000), wallMs)
                  else infs
                val line =
                  "% " ^ IntInf.toString infs ^ " inferences, "
                  ^ fmtFixed3 cpuSec ^ " CPU in " ^ fmtFixed3 wallSec
                  ^ " seconds (" ^ IntInf.toString pct ^ "% CPU, "
                  ^ IntInf.toString lips ^ " Lips)\n"
              in
                PlIo.flushAll io;
                ReplFront.out (ReplFront.paint "repl.timing" line);
                WI.BuiltinOk NONE
              end
          | ("shell", []) =>
              let
                val sh = getOpt (OS.Process.getEnv "SHELL", "/bin/sh")
                val _ = ReplFront.shellLike (fn () => OS.Process.system sh)
              in
                WI.BuiltinOk NONE
              end
          | ("shell", [cmdT]) =>
              (case expectTextArg (st, cmdT) of
                 SOME cmd =>
                   let val status = ReplFront.shellLike (fn () => OS.Process.system cmd) in
                     if OS.Process.isSuccess status then WI.BuiltinOk NONE else WI.BuiltinFail
                   end
               | NONE =>
                   WI.BuiltinThrow (str2 ("error", str2 ("type_error", atomT "text", cmdT), atomT "shell/1")))
          | ("shell", [cmdT, statusOut]) =>
              (case expectTextArg (st, cmdT) of
                 SOME cmd =>
                   let
                     val status = ReplFront.shellLike (fn () => OS.Process.system cmd)
                     val code = if OS.Process.isSuccess status then 0 else 1
                   in
                     if unifyOk (st, statusOut, PlTerm.Int (IntInf.fromInt code)) then WI.BuiltinOk NONE
                     else WI.BuiltinFail
                   end
               | NONE =>
                   WI.BuiltinThrow (str2 ("error", str2 ("type_error", atomT "text", cmdT), atomT "shell/2")))
          | _ =>
              WI.BuiltinThrow (str2 ("error",
                str2 ("existence_error", atomT "procedure", str1 ("$repl_call", atomT opName)),
                atomT "$repl_call/2"))
        end

  (* ---- Execute one interactive query string ---- *)

  datatype exec_status =
      ExecOk
    | ExecFail
    | ExecEof
    | ExecExit of int

  fun execGoalText (sess : ReplSession.session, runBreak : unit -> unit,
                    rawText : string, initMode : ReplAnswer.answer_mode) : exec_status =
    let
      val trimmed = trim rawText
    in
      if trimmed = "" then ExecOk
      else if ReplScan.isCommand trimmed then
        (case ReplCommands.run (sess, trimmed) of
           ReplCommands.CmdOk => ExecOk
         | ReplCommands.CmdError => ExecFail
         | ReplCommands.CmdQuit => ExecExit 0)
      else
        let
          val basePst = ReplSession.parserState sess
          (* Allow `$Var` prefix syntax in interactive queries without altering `current_op/3`. *)
          val queryOps =
            case PlOp.lookupPrefix (#ops basePst, "$") of
              SOME _ => #ops basePst
            | NONE => PlOp.defineUnchecked (#ops basePst, 1, PlOp.FX, "$")
          val parsePst : PlParser.state = {ops = queryOps, lexer = #lexer basePst}
          val parsedAst = PlParser.parseTerm (parsePst, "<query>", ensureFullStop trimmed)
        in
          case parsedAst of
            PlAst.Atom ("end_of_file", _) => ExecEof
          | _ =>
              let
                val unwrappedAst =
                  case parsedAst of
                    PlAst.Compound (":-", [g], _) => g
                  | PlAst.Compound ("?-", [g], _) => g
                  | g => g
                val substAst = ReplAnswer.substituteTopVars (sess, unwrappedAst)
                val printOpts : PlPrint.options = {
                  quoted = true,
                  ignoreOps = false,
                  numbervars = false,
                  maxDepth = NONE,
                  opTable = #ops basePst
                }
                val finalGoalSrc = PlPrint.showTerm printOpts substAst ^ " ."
                val (qPi, varNames, tempPis) = compileAndLoadQuery (sess, finalGoalSrc)
                val vm = #vm sess
                val st = WI.state vm
                val argVars = List.map (fn _ => PlTerm.freshVar st) varNames
                val modeRef = ref initMode
                val () = ReplDebug.resetForQuery sess
                val () = ReplFront.noteRunning ()

                fun runQuery () =
                  WI.runInteractive (vm, qPi, argVars, fn {args, hasMore, choiceDepth = _} =>
                    (PlIo.flushAll (#io (#env sess));
                     ReplFront.freshLine ();
                     ReplAnswer.displayAndPrompt (sess, {
                       varNames = varNames,
                       values = args,
                       hasMore = hasMore,
                       modeRef = modeRef
                     })))

                val outcome =
                  (unmasked runQuery
                   handle SML90.Interrupt =>
                     (WI.clearInterrupt vm;
                      case runInterruptMenu (sess, runBreak, false) of
                        WI.IntExit => WI.InterExit 0
                      | _ => WI.InterAborted))
                  before (PlIo.flushAll (#io (#env sess)); cleanupTempPis (sess, tempPis))
              in
                syncUiFlags sess;
                case outcome of
                  WI.InterDone => ExecOk
                | WI.InterFailure =>
                    (ReplFront.freshLine ();
                     ReplFront.out (ReplFront.paint "error" "false" ^ ".\n");
                     ExecFail)
                | WI.InterUncaught ball =>
                    (ReplFront.freshLine ();
                     ReplFront.err
                       (ReplFront.paint "repl.exception" "ERROR: Unhandled exception: "
                        ^ formatBall (sess, ball) ^ "\n");
                     ExecFail)
                | WI.InterStepLimit =>
                    (ReplFront.freshLine ();
                     ReplFront.err (ReplFront.paint "error" "ERROR: Step limit exceeded\n");
                     ExecFail)
                | WI.InterAborted =>
                    (ReplFront.freshLine ();
                     if !(#breakLevel sess) > 0 then raise AbortToTopLevel
                     else (ReplFront.out (ReplFront.paint "repl.interrupt" "% Execution Aborted" ^ "\n"); ExecFail))
                | WI.InterExit code => ExecExit code
              end
              handle PlBuiltins.Halted code => (PlIo.flushAll (#io (#env sess)); ExecExit code)
                   | AbortToTopLevel => (PlIo.flushAll (#io (#env sess)); raise AbortToTopLevel)
                   | ExitReplLoop code => (PlIo.flushAll (#io (#env sess)); ExecExit code)
        end
        handle PlBuiltins.Halted code => ExecExit code
             | AbortToTopLevel => raise AbortToTopLevel
             | ExitReplLoop code => ExecExit code
             | ex => (reportReplError ex; ExecFail)
    end

  (* ---- Startup banner ---- *)

  fun printBanner (sess : ReplSession.session) : unit =
    if !(#quiet sess) then ()
    else
      let
        val opts = ReplSession.currentOpts sess
        val modeInfo =
          if #strictIso opts then
            "strict ISO 13211-1..4; use :ext swi for SWI extensions"
          else
            "SWI extensions (" ^ O.moduleModeString (#moduleMode opts) ^ " modules)"
      in
        ReplFront.out
          (ReplFront.paint "repl.ui"
             ("Welcome to rprolog " ^ Config.version ^ " (" ^ modeInfo ^ ")\n"
              ^ "Type help. or :help for instructions; Ctrl-D or halt. to exit.\n\n"))
      end

  (* ---- Main REPL entry point ---- *)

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
      val () = ReplFront.setProtocolEnv (SOME (#env sess))
      val () = ReplAnswer.showChoicepointsHook := ReplDebug.showChoicepoints

      val histCounter = ref 1

      fun runLevel (level : int) : int =
        let
          fun loop () : int =
            let
              val () = ReplFront.freshLine ()
              val prompt = buildPrompt (sess, !histCounter)
              val lexCfg = #lexer (ReplSession.parserState sess)
              val res =
                unmasked (fn () =>
                  ReplFront.readQuery {
                    prompt = prompt,
                    continuation = "|    ",
                    isComplete = fn txt => ReplScan.isComplete (lexCfg, txt),
                    complete = ReplComplete.complete sess,
                    hint = ReplComplete.hint sess,
                    highlight = ReplHighlight.highlight sess
                  })
            in
              case res of
                LineEdit.End =>
                  (if level = 0 then ReplFront.out "\n" else ();
                   0)
              | LineEdit.Interrupted =>
                  (ReplFront.out "\n";
                   loop ())
              | LineEdit.Line line =>
                  let
                    val () = if trim line <> "" then histCounter := !histCounter + 1 else ()
                    val status = execGoalText (sess, runBreakLevel, line, ReplAnswer.ModePrompt)
                  in
                    case status of
                      ExecOk => (ReplFront.markPromptEnd true; loop ())
                    | ExecFail => (ReplFront.markPromptEnd false; loop ())
                    | ExecEof => 0
                    | ExecExit code => raise ExitReplLoop code
                  end
            end
        in
          loop ()
        end

      and runBreakLevel () : unit =
        let
          val prev = !(#breakLevel sess)
          val next = prev + 1
        in
          #breakLevel sess := next;
          ReplFront.freshLine ();
          ReplFront.out (ReplFront.paint "note" ("% Break level " ^ Int.toString next) ^ "\n");
          let
            val _ =
              (runLevel next)
              handle ex => (#breakLevel sess := prev; raise ex)
          in
            #breakLevel sess := prev;
            ReplFront.freshLine ();
            ReplFront.out (ReplFront.paint "note" ("% Exit break (level " ^ Int.toString next ^ ")") ^ "\n")
          end
        end

      val () = #onBreak sess := runBreakLevel
      val () = #onConsult sess := (fn (path, _) => ReplLoader.consultFile (sess, path))
      val () = PlBuiltins.setReplCallback (#env sess, SOME (makeReplCallback (sess, runBreakLevel)))
      val () = ReplDebug.installHook (sess, runBreakLevel)
      val () = WI.setInterruptHook (#vm sess, SOME (fn () => runInterruptMenu (sess, runBreakLevel, true)))

      val () = ReplLoader.loadToplevel sess

      val () = ignore (Runtime.catchInterrupt ())
      val () = ignore (Runtime.maskInterrupt true)

      fun topLoop () : int =
        (runLevel 0)
        handle AbortToTopLevel =>
          (#breakLevel sess := 0;
           ReplFront.freshLine ();
           ReplFront.out (ReplFront.paint "repl.interrupt" "% Execution Aborted" ^ "\n");
           topLoop ())

      val exitCode =
        (let
           (* Load ~/.config/rprolog/init.pl unless --no-init *)
           val () =
             if #noInit opts then ()
             else
               case ReplFront.defaultInitFile () of
                 SOME initPath =>
                   (ReplLoader.consultFile (sess, initPath)
                    handle PlBuiltins.Halted code => raise ExitReplLoop code
                         | ex => reportReplError ex)
               | NONE => ()

           (* Consult CLI input files *)
           val () =
             List.app (fn f =>
               (ReplLoader.consultFile (sess, f)
                handle PlBuiltins.Halted code => raise ExitReplLoop code
                     | ex => reportReplError ex)) (#files opts)

           (* Execute optional CLI `-g GOAL` before entering the prompt loop *)
           val earlyExit : int option =
             case #goal opts of
               NONE => NONE
             | SOME goalStr =>
                 let
                   val initMode =
                     if #allSolutions opts then ReplAnswer.ModeAll else ReplAnswer.ModePrompt
                   val st =
                     execGoalText (sess, runBreakLevel, goalStr, initMode)
                     handle AbortToTopLevel => ExecFail
                 in
                   case st of
                     ExecExit code => SOME code
                   | _ => NONE
                 end
         in
           case earlyExit of
             SOME code => code
           | NONE => (printBanner sess; topLoop ())
         end)
        handle ExitReplLoop code => code
             | PlBuiltins.Halted code => code
    in
      PlIo.flushAll (#io (#env sess));
      PlBuiltins.closeProtocol (#env sess);
      TerminalSession.release (ReplFront.session ());
      ignore (Runtime.maskInterrupt false);
      exitCode
    end
end
