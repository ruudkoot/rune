(* Live interactive Prolog REPL session state (docs/plans/language/prolog-repl.md,
   M3, M5, M7).

   Owns the live `WamInterp.vm`, synchronized `PlBuiltins.runtime_env`,
   incremental loaded-file registry, retained `PlAst.program_item` clause
   store for `listing/0,1` and `edit/0,1`, `$Var` top-level bindings,
   active operator table, extension state, debugger flags/spy points, and
   live unified meta-call re-synthesis (`rebuildMetaCall`). *)
structure ReplSession =
struct
  structure O = RprologOptions
  structure U = RprologUnits
  structure M = PlModule
  structure C = PlCompile
  structure W = Wam
  structure WI = WamInterp

  type loaded_file = {
    path : string,
    mtime : Time.time,
    moduleName : string,
    pis : Wam.pi list
  }

  type clause_entry = {
    pi : Wam.pi,
    sourceFile : string,
    line : int,
    item : PlAst.program_item
  }

  type binding_entry = {
    name : string,
    value : PlTerm.term
  }

  type session = {
    opts : RprologOptions.options ref,
    progName : string,
    shareDir : string,
    vm : WamInterp.vm,
    env : PlBuiltins.runtime_env,
    typeInMod : string ref,
    breakLevel : int ref,
    loadedFiles : loaded_file list ref,
    clauseStore : clause_entry list ref,
    sourceLocs : (Wam.pi * string * int) list ref,
    varBindings : binding_entry list ref,
    opTable : PlOp.table ref,
    resolvedProgs : PlModule.resolved_program list ref,
    debugMode : bool ref,
    traceMode : bool ref,
    debugEnabled : bool ref,
    traceEnabled : bool ref,
    spies : (string * int) list ref,
    leash : string list ref,
    visible : string list ref,
    quiet : bool ref,
    basic : bool ref,
    onBreak : (unit -> unit) ref,
    onConsult : (string * bool -> unit) ref
  }

  (* Per-session base stdlib units (keyed by `#opts sess` ref identity) so
     `rebuildMetaCall` and `setExtensions` preserve boot/ext interface metadata. *)
  val bootUnitsTable : (RprologOptions.options ref * U.built_unit list ref) list ref = ref []

  fun getBootUnitsRef (optsRef : RprologOptions.options ref) : U.built_unit list ref =
    case List.find (fn (r, _) => r = optsRef) (!bootUnitsTable) of
      SOME (_, ur) => ur
    | NONE =>
        let val ur = ref [] in
          bootUnitsTable := (optsRef, ur) :: !bootUnitsTable;
          ur
        end

  val portrayPi : W.pi = {module = "user", name = "portray", arity = 1}
  val callDynamic2Pi : W.pi = {module = "user", name = "$call_dynamic", arity = 2}
  val metaCall1Pi : W.pi = {module = "system", name = "$meta_call", arity = 1}
  val metaCallOpaque2Pi : W.pi = {module = "system", name = "$meta_call_opaque", arity = 2}
  val userCall1Pi : W.pi = {module = "user", name = "call", arity = 1}

  fun strMember (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun currentOpts (sess : session) : O.options = !(#opts sess)

  fun activeExtensions (sess : session) : string list =
    #extensions (!(#opts sess))

  fun getFlag (sess : session, name : string) : PlTerm.term option =
    PlBuiltins.getFlag (#env sess, name)

  fun parserState (sess : session) : PlParser.state =
    PlBuiltins.parserState (#env sess)

  (* ---- Portray detection & invocation ---- *)

  fun hasUserPortray (vm : WI.vm, env : PlBuiltins.runtime_env) : bool =
    let
      val dynClauses = #clauses (PlDb.snapshot (#db env, portrayPi, NONE))
    in
      if not (null dynClauses) then true
      else
        case WI.lookupProcedure (vm, portrayPi) of
          SOME p => not (#dynamic p)
        | NONE => false
    end

  fun makePortrayRunner (vm : WI.vm, env : PlBuiltins.runtime_env) : PlTerm.term -> string option =
    let
      val depthRef = ref 0
    in
      fn term =>
        if !depthRef >= 8 orelse not (hasUserPortray (vm, env)) then NONE
        else
          let
            val st = WI.state vm
            val io = #io env
            val savedOut = PlIo.currentOutput io
            val savedDbg = WI.isDebugActive vm
            val sid = PlIo.openStringOut (st, io, PlIo.defaultOpenOpts)
            val tCopy = PlTerm.copyTerm st term
            fun cleanup () =
              (PlIo.setCurrentOutput (st, io, savedOut) handle _ => ();
               WI.setDebugActive (vm, savedDbg);
               PlIo.close (st, io, sid, true) handle _ => ();
               depthRef := !depthRef - 1)
          in
            depthRef := !depthRef + 1;
            WI.setDebugActive (vm, false);
            PlIo.setCurrentOutput (st, io, sid);
            let
              val outcome =
                if WI.hasProcedure (vm, portrayPi) then
                  WI.runFirst (vm, portrayPi, [tCopy])
                else if WI.hasProcedure (vm, callDynamic2Pi) then
                  let
                    val modA = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, "user"))
                    val fid = PlTerm.internFunctor (PlTerm.functors st,
                                PlTerm.internAtom (PlTerm.atoms st, "portray"), 1)
                    val goalT = PlTerm.Str1 (fid, tCopy)
                  in
                    WI.runFirst (vm, callDynamic2Pi, [modA, goalT])
                  end
                else WI.Failure
              val result =
                case outcome of
                  WI.Success _ => SOME (PlIo.getStringOut (io, sid))
                | _ => NONE
            in
              cleanup ();
              result
            end
            handle _ => (cleanup (); NONE)
          end
    end

  (* ---- Term display with portray and max_depth ---- *)

  fun replaceAll (hay : string, needle : string, repl : string) : string =
    let
      val hn = String.size hay
      val nn = String.size needle
      fun go (i, acc) =
        if i + nn > hn then
          String.concat (List.rev (String.extract (hay, i, NONE) :: acc))
        else if String.substring (hay, i, nn) = needle then
          go (i + nn, repl :: acc)
        else
          go (i + 1, String.str (String.sub (hay, i)) :: acc)
    in
      if nn = 0 then hay else go (0, [])
    end

  fun termToDisplayString
      (sess : session, t : PlTerm.term,
       {quoted : bool, portray : bool, maxDepth : int option}) : string =
    let
      val st = WI.state (#vm sess)
      val env = #env sess
      val effMaxDepth =
        case maxDepth of
          SOME d => if d <= 0 then NONE else SOME d
        | NONE => NONE
      val wopts : PlIo.write_opts = {
        quoted = quoted,
        ignoreOps = false,
        numbervars = true,
        maxDepth = effMaxDepth,
        variableNames = [],
        opTable = !(#ops env)
      }
      fun plainFmt tm =
        PlIo.formatTerm (st, tm, wopts)
        handle _ => PlTerm.toString st tm
    in
      if not portray orelse not (hasUserPortray (#vm sess, env)) then
        plainFmt t
      else
        case PlBuiltins.portrayTerm (env, t) of
          SOME s => s
        | NONE =>
            (* Check compound/list subterms for portray/1 hooks safely using
               cycle-safe traversal and sentinel atom substitution. *)
            let
              val subs : (string * string) list ref = ref []
              val nextId = ref 0
              fun derefLast tm =
                case tm of
                  PlTerm.Var c =>
                    (case !c of
                       PlTerm.Bound (v as PlTerm.Var _) => derefLast v
                     | _ => tm)
                | _ => tm
              fun mkPlaceholder s =
                let
                  val id = !nextId
                  val () = nextId := id + 1
                  val tok = "rplPortrayTok" ^ Int.toString id ^ "x"
                  val () = subs := (tok, s) :: !subs
                in
                  PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, tok))
                end
              fun depthHit d =
                case effMaxDepth of
                  NONE => false
                | SOME lim => d >= lim
              fun walk (d : int, active : PlTerm.binding ref list) (tm : PlTerm.term) : PlTerm.term =
                if d > 0 then
                  (case PlTerm.deref tm of
                     PlTerm.Var _ => tm
                   | _ =>
                       case PlBuiltins.portrayTerm (env, tm) of
                         SOME s => mkPlaceholder s
                       | NONE => walkChildren (d, active) tm)
                else walkChildren (d, active) tm
              and walkChildren (d : int, active : PlTerm.binding ref list) (tm : PlTerm.term) : PlTerm.term =
                if depthHit d then tm
                else
                  case derefLast tm of
                    PlTerm.Var cell =>
                      (case !cell of
                         PlTerm.Unbound _ => tm
                       | PlTerm.Bound inner =>
                           if List.exists (fn c => c = cell) active then tm
                           else walk (d, cell :: active) inner)
                  | PlTerm.List (h, tl) => PlTerm.List (walk (d + 1, active) h, walk (d + 1, active) tl)
                  | PlTerm.Str1 (fid, a1) => PlTerm.Str1 (fid, walk (d + 1, active) a1)
                  | PlTerm.Str2 (fid, a1, a2) => PlTerm.Str2 (fid, walk (d + 1, active) a1, walk (d + 1, active) a2)
                  | PlTerm.Str3 (fid, a1, a2, a3) =>
                      PlTerm.Str3 (fid, walk (d + 1, active) a1, walk (d + 1, active) a2, walk (d + 1, active) a3)
                  | PlTerm.Str (fid, args) => PlTerm.Str (fid, Vector.map (walk (d + 1, active)) args)
                  | other => other
              val rewritten = walk (0, []) t
              val rendered = plainFmt rewritten
            in
              List.foldl (fn ((tok, rep), acc) => replaceAll (acc, tok, rep)) rendered (!subs)
            end
    end

  (* ---- Unified meta-call re-synthesis on live VM ---- *)

  fun rebuildMetaCall (sess : session) : unit =
    let
      val opts = !(#opts sess)
      val vm = #vm sess
      val allPis = WI.allProcedures vm
      val liveProcs =
        List.mapPartial (fn pi =>
          if U.isSystemMetaPi pi orelse W.piEq (pi, U.callCompiled2Pi)
             orelse W.piEq (pi, U.repeatPi)
          then NONE
          else WI.lookupProcedure (vm, pi)) allPis

      val bootUnits = !(getBootUnitsRef (#opts sess))
      val emptyWam : W.program = {
        atoms = Vector.fromList [],
        functors = Vector.fromList [],
        procs = [],
        init = []
      }
      val resolvedUnits : U.built_unit list =
        List.concat (List.map (fn (rp : M.resolved_program) =>
          List.map (fn (rm : M.resolved_module) =>
            {name = "mod:" ^ #name rm,
             moduleName = #name rm,
             iface = #iface rm,
             usages = [],
             wam = emptyWam,
             definedPis = U.localDefinedPisOfModule rm,
             sum = "", cached = false}) (#modules rp)) (!(#resolvedProgs sess)))

      val allUnits = bootUnits @ resolvedUnits

      (* Collect exported/public predicates from module `toplevel` so they are
         callable via `call/1` in `user` and the active type-in module. *)
      val toplevelImports : M.import_spec list =
        let
          val fromIface =
            List.concat (List.mapPartial (fn (u : U.built_unit) =>
              if #moduleName u = "toplevel" then
                SOME (List.map (fn (p : M.pi, orig : M.qual_pi) =>
                  M.ImportPred {
                    fromModule = "toplevel",
                    origName = #name p,
                    localName = #name p,
                    arity = #arity p,
                    origin = orig,
                    span = PlSource.noSpan
                  }) (#exportedPreds (#iface u)))
              else NONE) allUnits)
        in
          if not (null fromIface) then fromIface
          else
            List.mapPartial (fn (p : W.proc) =>
              let val pi = #pi p in
                if #module pi = "toplevel" andalso not (String.isPrefix "$" (#name pi)) then
                  SOME (M.ImportPred {
                    fromModule = "toplevel",
                    origName = #name pi,
                    localName = #name pi,
                    arity = #arity pi,
                    origin = {module = "toplevel", name = #name pi, arity = #arity pi},
                    span = PlSource.noSpan
                  })
                else NONE
              end) liveProcs
        end

      val autoExtImports : M.import_spec list =
        if #strictIso opts then []
        else
          List.concat (List.mapPartial (fn (u : U.built_unit) =>
            if strMember (#moduleName u, U.autoExtMods) orelse #moduleName u = "lists" then
              SOME (List.mapPartial (fn (p : M.pi, orig : M.qual_pi) =>
                if #moduleName u = "lists" orelse U.extModAllowed (opts, #moduleName u, #name p, #arity p) then
                  SOME (M.ImportPred {
                    fromModule = #moduleName u,
                    origName = #name p,
                    localName = #name p,
                    arity = #arity p,
                    origin = orig,
                    span = PlSource.noSpan
                  })
                else NONE) (#exportedPreds (#iface u)))
            else NONE) allUnits)

      val baseModImports : (string * M.import_spec list) list =
        List.concat (List.map (fn (rp : M.resolved_program) =>
          List.map (fn (rm : M.resolved_module) => (#name rm, #imports rm)) (#modules rp))
          (!(#resolvedProgs sess)))

      val extraUserImps = toplevelImports @ autoExtImports
      val modImports : (string * M.import_spec list) list =
        ("user", extraUserImps)
        :: (if !(#typeInMod sess) <> "user" then [( !(#typeInMod sess), extraUserImps)] else [])
        @ baseModImports

      val atoms = PlTerm.newAtomTable ()
      val functors = PlTerm.newFunctorTable ()
      val hasBootCallDynamic = WI.hasProcedure (vm, callDynamic2Pi)

      val metaProcs =
        U.synthesizeUnifiedMetaCall
          (opts, atoms, functors, !(#typeInMod sess), allUnits, modImports,
           liveProcs, hasBootCallDynamic, true)

      val userCallProc : W.proc =
        let val pb = U.newBuild userCall1Pi in
          U.bAddBlock (pb, 0, [W.Execute (metaCall1Pi, [0])]);
          U.bFinish (pb, 0, W.Nondet, false, false)
        end

      val metaProg : W.program = {
        atoms = PlTerm.atomTableToVector atoms,
        functors = PlTerm.functorTableToVector functors,
        procs = metaProcs @ [userCallProc, U.makeRepeatProc ()],
        init = []
      }
    in
      WI.loadProcedures (vm, metaProg)
    end

  (* ---- Runtime extension loading helper ---- *)

  fun loadExtLibIfMissing (sess : session, unitName : string, modName : string, relPath : string) : unit =
    let
      val bootRef = getBootUnitsRef (#opts sess)
      val already = List.exists (fn (u : U.built_unit) => #name u = unitName) (!bootRef)
    in
      if already then ()
      else
        let
          val fullPath = U.pathJoin (#shareDir sess, relPath)
        in
          if not (U.fileExists fullPath) then ()
          else
            let
              val extModCfg : M.config = {
                mode = M.Quintus,
                parserState = PlParser.swiState,
                libraryPaths = [U.pathJoin (#shareDir sess, "ext"), U.pathJoin (#shareDir sess, "iso")],
                loadFile = U.tryReadFile
              }
              val src = U.readFile fullPath
              val res = M.resolveSourceWith (extModCfg, M.allExtFlags, fullPath, src)
              val rmOpt =
                case M.findModule (res, modName) of
                  SOME m => SOME m
                | NONE => (case #modules res of m :: _ => SOME m | [] => NONE)
            in
              case rmOpt of
                NONE => ()
              | SOME rm =>
                  let
                    val (wam, defPis) = U.compileOneModule (!(#opts sess), extModCfg, rm, false, true)
                    val unitRec : U.built_unit = {
                      name = unitName,
                      moduleName = modName,
                      iface = #iface rm,
                      usages = [],
                      wam = wam,
                      definedPis = defPis,
                      sum = "",
                      cached = false
                    }
                    (* Filter out system meta-call & undefined stubs before loading into live VM *)
                    val realProcs =
                      List.filter (fn (p : W.proc) =>
                        not (U.isSystemMetaPi (#pi p))
                        andalso not (W.piEq (#pi p, U.repeatPi))
                        andalso (U.piMember (#pi p, defPis) orelse U.isPrivateHelperName (#name (#pi p))))
                        (#procs wam)
                    val loadProg : W.program = {
                      atoms = #atoms wam,
                      functors = #functors wam,
                      procs = realProcs,
                      init = #init wam
                    }
                  in
                    WI.loadProcedures (#vm sess, loadProg);
                    bootRef := !bootRef @ [unitRec];
                    List.app (fn initPi => ignore (WI.runFirst (#vm sess, initPi, []))) (#init wam)
                  end
            end
        end
    end

  (* ---- Session creation ---- *)

  fun create (opts : O.options, progName : string) : session =
    let
      val shareDir = U.findShareDir (opts, progName)
      val bootOpts = O.forReplBoot opts
      val built = U.buildUnits (bootOpts, progName, [])
      val (prog, _) =
        U.joinWamPrograms
          (bootOpts, #units built, #entryModule built, #entryOps built,
           #entryImports built, #modImports built)
      val swiMode = O.isSwiRuntime opts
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
              (case #keys opts of
                 LineEdit.Vi =>
                   (PlBuiltins.setFlag (e, "rprolog_keys",
                      PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms pst, "vi")))
                    handle _ => ())
               | LineEdit.Emacs => ());
              (case #color opts of
                 Color.Never =>
                   (PlBuiltins.setFlag (e, "color_term",
                      PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms pst, "false")))
                    handle _ => ())
               | _ => ());
              envRef := SOME e;
              e
            end

      val extraBuiltins : (string * WI.builtin_fn) list = [
        ("print_string", fn (pst, args) =>
          case args of
            [a] =>
              let val e = ensureEnv pst in
                case PlTerm.deref a of
                  PlTerm.String s =>
                    (PlIo.putString (pst, #io e, PlIo.currentOutput (#io e), s);
                     WI.BuiltinOk NONE)
                | PlTerm.Atom aid =>
                    (PlIo.putString (pst, #io e, PlIo.currentOutput (#io e),
                                     PlTerm.atomName (PlTerm.atoms pst, aid));
                     WI.BuiltinOk NONE)
                | other => PlBuiltins.dispatch (e, "write", [other])
              end
          | _ => WI.BuiltinFail),
        ("print_term", fn (pst, args) =>
          case args of
            [a] => PlBuiltins.dispatch (ensureEnv pst, "write", [a])
          | _ => WI.BuiltinFail),
        ("$report_binding", fn (pst, args) =>
          case args of
            [nmT, valT] =>
              let
                val e = ensureEnv pst
                val nm =
                  case PlTerm.deref nmT of
                    PlTerm.String s => s
                  | PlTerm.Atom aid => PlTerm.atomName (PlTerm.atoms pst, aid)
                  | _ => "_"
                val wopts : PlIo.write_opts = {
                  quoted = true,
                  ignoreOps = false,
                  numbervars = true,
                  maxDepth = NONE,
                  variableNames = [],
                  opTable = !(#ops e)
                }
                val formatted = PlIo.formatTerm (pst, valT, wopts)
              in
                PlIo.putString (pst, #io e, PlIo.currentOutput (#io e), nm ^ " = " ^ formatted ^ "\n");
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
      val () = PlBuiltins.setStatsProvider (env, SOME (fn () => {inferences = WI.inferences vm}))
      val () = PlBuiltins.setPortrayCallback (env, SOME (makePortrayRunner (vm, env)))

      val () =
        (case WI.runInit vm of
           WI.Success _ => ()
         | WI.Failure => TextIO.output (TextIO.stdErr, "rprolog: warning: boot initialization failed\n")
         | WI.Uncaught ball =>
             TextIO.output (TextIO.stdErr,
               "rprolog: warning: boot uncaught exception: " ^ PlTerm.toString (WI.state vm) ball ^ "\n")
         | WI.StepLimit => TextIO.output (TextIO.stdErr, "rprolog: warning: boot step limit exceeded\n"))
        handle _ => ()

      val optsRef = ref opts
      val bootUnitsRef = getBootUnitsRef optsRef
      val () = bootUnitsRef := #units built

      val debugRef = ref false
      val traceRef = ref false
      val sess : session = {
        opts = optsRef,
        progName = progName,
        shareDir = shareDir,
        vm = vm,
        env = env,
        typeInMod = ref "user",
        breakLevel = ref 0,
        loadedFiles = ref [],
        clauseStore = ref [],
        sourceLocs = ref [],
        varBindings = ref [],
        opTable = #ops env,
        resolvedProgs = ref [],
        debugMode = debugRef,
        traceMode = traceRef,
        debugEnabled = debugRef,
        traceEnabled = traceRef,
        spies = ref [],
        leash = ref ["call", "exit", "redo", "fail", "exception"],
        visible = ref ["call", "exit", "redo", "fail", "unify", "exception"],
        quiet = ref (#quiet opts),
        basic = ref (#basic opts),
        onBreak = ref (fn () => ()),
        onConsult = ref (fn _ => ())
      }
      val () =
        if not (#strictIso opts) then
          loadExtLibIfMissing (sess, "ext/lists", "lists", "ext/lists.pl")
        else ()
      val () = rebuildMetaCall sess
    in
      sess
    end

  fun bootUnits (sess : session) : U.built_unit list =
    !(getBootUnitsRef (#opts sess))

  (* ---- Runtime extension switching (`:ext`) ---- *)

  fun setExtensions (sess : session, exts : string list, mode : M.module_mode, strict : bool) : unit =
    let
      val nextOpts = O.withExtensions (!(#opts sess), exts, mode, strict)
      val () = #opts sess := nextOpts
      val env = #env sess
      val () = #strictIso env := strict
      val () = #extensions env := #extensions nextOpts
      val pst = O.parserState nextOpts
      val () = #ops env := #ops pst
      val () = #doubleQuotes env := #doubleQuotes (#lexer pst)
      val () =
        if not strict then
          loadExtLibIfMissing (sess, "ext/lists", "lists", "ext/lists.pl")
        else ()
      val () =
        if O.needsAttvar nextOpts then
          (loadExtLibIfMissing (sess, "ext/attvar", "attvar", "ext/attvar.pl");
           loadExtLibIfMissing (sess, "ext/coroutining", "coroutining", "ext/coroutining.pl"))
        else ()
      val () =
        if O.hasExt (nextOpts, "tabling") then
          loadExtLibIfMissing (sess, "ext/tabling", "tabling", "ext/tabling.pl")
        else ()
      val () =
        if O.hasExt (nextOpts, "chr") then
          loadExtLibIfMissing (sess, "ext/chr", "chr", "ext/chr.pl")
        else ()
      val () =
        if O.hasExt (nextOpts, "swi-strings") orelse O.hasExt (nextOpts, "swi-dicts")
           orelse O.hasExt (nextOpts, "rationals") then
          loadExtLibIfMissing (sess, "ext/swi", "swi", "ext/swi.pl")
        else ()
    in
      rebuildMetaCall sess
    end

  (* ---- Top-level `$Var` binding store ---- *)

  fun lookupVarBinding (sess : session, name : string) : PlTerm.term option =
    case List.find (fn (e : binding_entry) => #name e = name) (!(#varBindings sess)) of
      SOME e => SOME (#value e)
    | NONE => NONE

  fun boundedTermSize (t : PlTerm.term, limit : int) : int =
    let
      val count = ref 0
      val visited : (PlTerm.binding ref * PlTerm.binding) list ref = ref []
      fun restoreAll [] = ()
        | restoreAll ((c, b) :: rest) = (c := b; restoreAll rest)
      fun derefLast tm =
        case tm of
          PlTerm.Var c =>
            (case !c of
               PlTerm.Bound (v as PlTerm.Var _) => derefLast v
             | _ => tm)
        | _ => tm
      fun walk tm =
        if limit > 0 andalso !count > limit then ()
        else
          (count := !count + 1;
           case derefLast tm of
             PlTerm.Var cell =>
               (case !cell of
                  PlTerm.Unbound _ => ()
                | old as PlTerm.Bound inner =>
                    (visited := (cell, old) :: !visited;
                     cell := PlTerm.Unbound (0, ~1, PlTerm.AttrNil);
                     walk inner;
                     cell := old))
           | PlTerm.List (h, tl) => (walk h; walk tl)
           | PlTerm.Str1 (_, a1) => walk a1
           | PlTerm.Str2 (_, a1, a2) => (walk a1; walk a2)
           | PlTerm.Str3 (_, a1, a2, a3) => (walk a1; walk a2; walk a3)
           | PlTerm.Str (_, args) => Vector.app walk args
           | PlTerm.Dict (tg, kvsRef) => (walk tg; Vector.app (fn (_, v) => walk v) (!kvsRef))
           | _ => ())
      val () = (walk t) handle ex => (restoreAll (!visited); raise ex)
      val () = restoreAll (!visited)
    in
      !count
    end

  fun varSizeLimit (sess : session) : int =
    case Option.map PlTerm.deref (getFlag (sess, "toplevel_var_size")) of
      SOME (PlTerm.Fix n) => n
    | SOME (PlTerm.Int z) => (IntInf.toInt z handle Overflow => 1000)
    | _ => 1000

  fun setVarBinding (sess : session, name : string, value : PlTerm.term) : unit =
    let
      val lim = varSizeLimit sess
      val sz = boundedTermSize (value, lim)
    in
      if lim > 0 andalso sz > lim then ()
      else
        let
          val st = WI.state (#vm sess)
          val copy = PlTerm.copyTerm st value
          val filtered = List.filter (fn (e : binding_entry) => #name e <> name) (!(#varBindings sess))
        in
          #varBindings sess := {name = name, value = copy} :: filtered
        end
    end

  fun clearVarBindings (sess : session) : unit =
    #varBindings sess := []

  (* ---- Clause store and source-location registry ---- *)

  fun headPiOfAst (defaultMod : string, t : PlAst.term) : W.pi option =
    let
      fun stripMod (m, tm) =
        case tm of
          PlAst.Compound (":", [PlAst.Atom (m', _), inner], _) => stripMod (m', inner)
        | _ => (m, tm)
      val (m0, raw) = stripMod (defaultMod, t)
      val (headTerm, extraArity) =
        case raw of
          PlAst.Compound (":-", [h, _], _) => (h, 0)
        | PlAst.Compound ("-->", [PlAst.Compound (",", [h, _], _), _], _) => (h, 2)
        | PlAst.Compound ("-->", [h, _], _) => (h, 2)
        | _ => (raw, 0)
      val (m, h) = stripMod (m0, headTerm)
    in
      case h of
        PlAst.Atom (nm, _) => SOME {module = m, name = nm, arity = extraArity}
      | PlAst.Compound (nm, args, _) => SOME {module = m, name = nm, arity = List.length args + extraArity}
      | _ => NONE
    end

  fun recordClauses (sess : session, file : string, modName : string, items : PlAst.program_item list) : unit =
    let
      val newEntries : clause_entry list ref = ref []
      fun addLoc (pi : W.pi, f : string, ln : int) =
        if List.exists (fn (p, _, _) => W.piEq (p, pi)) (!(#sourceLocs sess)) then ()
        else #sourceLocs sess := !(#sourceLocs sess) @ [(pi, f, ln)]
      fun one it =
        case it of
          PlAst.Directive _ => ()
        | PlAst.Clause (tm, sp) =>
            (case headPiOfAst (modName, tm) of
               NONE => ()
             | SOME pi =>
                 let val ln = #line sp in
                   newEntries := {pi = pi, sourceFile = file, line = ln, item = it} :: !newEntries;
                   if file <> "" andalso file <> "user" then addLoc (pi, file, ln) else ()
                 end)
    in
      List.app one items;
      #clauseStore sess := !(#clauseStore sess) @ List.rev (!newEntries)
    end

  fun removeClausesForFile (sess : session, file : string) : W.pi list =
    let
      val removedPis : W.pi list ref = ref []
      fun addPi pi =
        if List.exists (fn q => W.piEq (q, pi)) (!removedPis) then ()
        else removedPis := pi :: !removedPis
      val kept =
        List.filter (fn (e : clause_entry) =>
          if #sourceFile e = file then (addPi (#pi e); false) else true)
          (!(#clauseStore sess))
    in
      #clauseStore sess := kept;
      #sourceLocs sess := List.filter (fn (_, f, _) => f <> file) (!(#sourceLocs sess));
      List.rev (!removedPis)
    end

  fun clausesForPi (sess : session, pi : W.pi) : clause_entry list =
    List.filter (fn (e : clause_entry) => W.piEq (#pi e, pi)) (!(#clauseStore sess))

  fun allStaticClauses (sess : session) : clause_entry list =
    !(#clauseStore sess)

  fun sourceLocOf (sess : session, pi : W.pi) : (string * int) option =
    case List.find (fn (p, _, _) => W.piEq (p, pi)) (!(#sourceLocs sess)) of
      SOME (_, f, ln) => SOME (f, ln)
    | NONE => NONE

  (* ---- Simple single-solution goal evaluation ---- *)

  fun evalSimpleGoal (sess : session, goalTerm : PlTerm.term) : bool =
    let
      val vm = #vm sess
      val st = WI.state vm
      val modAtom = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, !(#typeInMod sess)))
    in
      if not (WI.hasProcedure (vm, metaCallOpaque2Pi)) then false
      else
        case WI.runFirst (vm, metaCallOpaque2Pi, [modAtom, goalTerm]) of
          WI.Success [_, solGoal] =>
            (ignore (PlTerm.unify st (goalTerm, solGoal)); true)
        | WI.Success _ => true
        | _ => false
    end

  (* ---- Shared Term & ISO error helpers for ReplDebug / ReplLoader / ReplLoop ---- *)

  fun atomT (st : PlTerm.state, nm : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, nm))

  fun atomNameOf (st : PlTerm.state, aid : int) : string =
    PlTerm.atomName (PlTerm.atoms st, aid)

  fun str1 (st : PlTerm.state, nm : string, a1 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, nm)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 1)
    in
      PlTerm.Str1 (fid, a1)
    end

  fun str2 (st : PlTerm.state, nm : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, nm)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun mkIsoError (st : PlTerm.state, errTerm : PlTerm.term, ctx : string) : PlTerm.term =
    str2 (st, "error", errTerm, atomT (st, ctx))

  fun compoundParts (st : PlTerm.state, t : PlTerm.term)
      : (string * int * PlTerm.term list) option =
    case PlTerm.deref t of
      PlTerm.List (h, tl) => SOME (".", 2, [h, tl])
    | PlTerm.Str1 (fid, a1) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), 1, [a1])
        end
    | PlTerm.Str2 (fid, a1, a2) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), 2, [a1, a2])
        end
    | PlTerm.Str3 (fid, a1, a2, a3) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), 3, [a1, a2, a3])
        end
    | PlTerm.Str (fid, args) =>
        let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (atomNameOf (st, aid), ar, Vector.foldr op :: [] args)
        end
    | _ => NONE

  fun listToSmlWith (onInst : PlTerm.state * string -> PlTerm.term list,
                     onType : PlTerm.state * string * PlTerm.term * string -> PlTerm.term list)
                    (st : PlTerm.state, t : PlTerm.term, ctx : string) : PlTerm.term list =
    let
      fun go (cur, acc) =
        case PlTerm.deref cur of
          PlTerm.Var _ => onInst (st, ctx)
        | PlTerm.Atom aid =>
            if aid = PlTerm.atomNil then List.rev acc
            else onType (st, "list", t, ctx)
        | PlTerm.List (h, tl) => go (tl, h :: acc)
        | _ => onType (st, "list", t, ctx)
    in
      go (t, [])
    end
end
