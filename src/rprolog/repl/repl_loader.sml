(* Interactive code loader, live reloader (`make/0`), clause pretty-printer
   (`portray_clause/1,2`), `listing/0,1`, and `$EDITOR` launcher (`edit/0,1`)
   for the rprolog REPL (docs/plans/language/prolog-repl.md, M5 and D7). *)
structure ReplLoader =
struct
  structure U = RprologUnits
  structure O = RprologOptions
  structure M = PlModule
  structure C = PlCompile
  structure W = Wam
  structure WI = WamInterp
  structure A = PlAst

  (* Internal error carrying both an ISO exception ball and a human message. *)
  exception LoaderError of PlTerm.term * string

  val nextReplUnitId : int ref = ref 1

  fun allocUnitPrefix () : string =
    let val id = !nextReplUnitId in
      nextReplUnitId := id + 1;
      "$r" ^ Int.toString id ^ "$"
    end

  (* ---- Small deterministic helpers ---- *)

  fun trimSpaces (s : string) : string =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun left i = if i < n andalso isSp (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso isSp (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun strMember (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun piDedup (pis : W.pi list) : W.pi list =
    let
      fun go ([], acc) = List.rev acc
        | go (p :: rest, acc) =
            if U.piMember (p, acc) then go (rest, acc)
            else go (rest, p :: acc)
    in
      go (pis, [])
    end

  fun isInternalPi (pi : W.pi) : bool =
    String.size (#name pi) > 0 andalso String.sub (#name pi, 0) = #"$"

  fun expandHome (path : string) : string =
    if path = "~" then
      getOpt (OS.Process.getEnv "HOME", path)
    else if String.isPrefix "~/" path then
      case OS.Process.getEnv "HOME" of
        SOME h => h ^ String.extract (path, 1, NONE)
      | NONE => path
    else path

  fun shellQuote (s : string) : string =
    let
      fun esc c = if c = #"'" then "'\\''" else String.str c
    in
      "'" ^ String.translate esc s ^ "'"
    end

  (* ---- Term & ISO error helpers ---- *)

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

  fun errInst (st : PlTerm.state, ctx : string) : 'a =
    raise LoaderError (mkIsoError (st, atomT (st, "instantiation_error"), ctx),
                       ctx ^ ": arguments are not sufficiently instantiated")

  fun errType (st : PlTerm.state, expected : string, culprit : PlTerm.term, ctx : string) : 'a =
    raise LoaderError (mkIsoError (st, str2 (st, "type_error", atomT (st, expected), culprit), ctx),
                       ctx ^ ": type error (expected " ^ expected ^ ")")

  fun errDomain (st : PlTerm.state, dom : string, culprit : PlTerm.term, ctx : string) : 'a =
    raise LoaderError (mkIsoError (st, str2 (st, "domain_error", atomT (st, dom), culprit), ctx),
                       ctx ^ ": domain error (" ^ dom ^ ")")

  fun errExist (st : PlTerm.state, obj : string, culprit : PlTerm.term, ctx : string, msg : string) : 'a =
    raise LoaderError (mkIsoError (st, str2 (st, "existence_error", atomT (st, obj), culprit), ctx), msg)

  fun errSyntax (st : PlTerm.state, kind : string, ctx : string, msg : string) : 'a =
    raise LoaderError (mkIsoError (st, str1 (st, "syntax_error", atomT (st, kind)), ctx), msg)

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

  fun listToSml (st : PlTerm.state, t : PlTerm.term, ctx : string) : PlTerm.term list =
    let
      fun go (cur, acc) =
        case PlTerm.deref cur of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid =>
            if aid = PlTerm.atomNil then List.rev acc
            else errType (st, "list", t, ctx)
        | PlTerm.List (h, tl) => go (tl, h :: acc)
        | _ => errType (st, "list", t, ctx)
    in
      go (t, [])
    end

  fun unifyRes (st : PlTerm.state, a : PlTerm.term, b : PlTerm.term) : WI.builtin_result =
    case PlTerm.unify st (a, b) of
      PlTerm.UnifyOk => WI.BuiltinOk NONE
    | PlTerm.UnifyFail => WI.BuiltinFail
    | PlTerm.UnifyOccursError =>
        WI.BuiltinThrow (mkIsoError (st, str1 (st, "representation_error", atomT (st, "term")), "unify/2"))

  (* ---- Path resolution ---- *)

  fun userLibPaths (sess : ReplSession.session) : string list =
    let
      val opts = ReplSession.currentOpts sess
      val sd = #shareDir sess
    in
      if #moduleMode opts = M.Quintus orelse not (#strictIso opts) then
        [U.pathJoin (sd, "ext"), U.pathJoin (sd, "iso")]
      else [U.pathJoin (sd, "iso")]
    end

  fun resolveExistingPath (rawPath : string) : string option =
    let
      val expanded = expandHome rawPath
      val cwd = OS.FileSys.getDir () handle OS.SysErr _ => ""
      val baseCand =
        if OS.Path.isAbsolute expanded orelse cwd = "" then expanded
        else U.pathJoin (cwd, expanded)
      val candidates =
        if String.isSuffix ".pl" expanded then [baseCand, expanded]
        else [baseCand, baseCand ^ ".pl", expanded, expanded ^ ".pl"]
    in
      case List.find U.fileExists candidates of
        SOME p => SOME (U.canonFilePath p)
      | NONE => NONE
    end

  fun resolveLibraryPath (sess : ReplSession.session, libName : string) : string option =
    let
      val dirs = userLibPaths sess
      fun tryDir d =
        let
          val base = U.pathJoin (d, libName)
          val cands = if String.isSuffix ".pl" libName then [base] else [base ^ ".pl", base]
        in
          case List.find U.fileExists cands of
            SOME p => SOME (U.canonFilePath p)
          | NONE => NONE
        end
      fun loop [] = NONE
        | loop (d :: ds) =
            case tryDir d of
              SOME p => SOME p
            | NONE => loop ds
    in
      loop dirs
    end

  fun termToPathString (st : PlTerm.state, t : PlTerm.term, ctx : string) : string =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.Atom aid => atomNameOf (st, aid)
    | PlTerm.String s => s
    | _ =>
        (case compoundParts (st, t) of
           SOME ("/", 2, [a, b]) =>
             termToPathString (st, a, ctx) ^ "/" ^ termToPathString (st, b, ctx)
         | _ => errType (st, "atom", t, ctx))

  (* ---- WAM unit preparation for live WamInterp installation ---- *)

  val userCall1Pi : W.pi = {module = "user", name = "call", arity = 1}

  val builtinNameSet : unit StringMap.map =
    List.foldl (fn (nm, m) => StringMap.insert (m, nm, ()))
               StringMap.empty PlBuiltins.allBuiltinNames

  fun isKnownBuiltinName (nm : string) : bool =
    Option.isSome (StringMap.find (builtinNameSet, nm))

  (* Build a WAM procedure delegating a dynamic predicate to `user:'$call_dynamic'/2`. *)
  fun makeDynamicDelegate (atoms : PlTerm.atom_table, functors : PlTerm.functor_table,
                           pi : W.pi) : W.proc =
    let
      fun iAtom s = PlTerm.internAtom (atoms, s)
      fun iFun (nm, ar) = PlTerm.internFunctor (functors, iAtom nm, ar)
      val ar = #arity pi
      val rMod = ar
      val rGoal = ar + 1
      val mkGoal =
        if ar = 0 then W.PutAtom (rGoal, iAtom (#name pi))
        else if ar = 2 andalso #name pi = "." then W.PutList (rGoal, 0, 1)
        else W.PutStr (rGoal, iFun (#name pi, ar), List.tabulate (ar, fn i => i))
    in
      {pi = pi,
       det = W.Nondet,
       shift_free = false,
       dynamic = true,
       arity = ar,
       nregs = ar + 2,
       entry = 0,
       blocks = [{
         label = 0,
         instrs = [
           W.PutAtom (rMod, iAtom (#module pi)),
           mkGoal,
           W.Execute (U.callDynamic2Pi, [rMod, rGoal])
         ]
       }]}
    end

  fun makeTrampolineProc (pi : W.pi, target : W.pi) : W.proc =
    let val argRegs = List.tabulate (#arity pi, fn i => i) in
      {pi = pi,
       det = W.Nondet,
       shift_free = false,
       dynamic = false,
       arity = #arity pi,
       nregs = #arity pi,
       entry = 0,
       blocks = [{label = 0, instrs = [W.Execute (target, argRegs)]}]}
    end

  fun makeBuiltinBridgeProc (pi : W.pi, bName : string) : W.proc =
    let val argRegs = List.tabulate (#arity pi, fn i => i) in
      {pi = pi,
       det = W.Semidet,
       shift_free = true,
       dynamic = false,
       arity = #arity pi,
       nregs = #arity pi,
       entry = 0,
       blocks = [{label = 0, instrs = [W.Builtin (bName, argRegs, NONE), W.Proceed]}]}
    end

  fun makeFailStubProc (pi : W.pi) : W.proc =
    {pi = pi,
     det = W.Semidet,
     shift_free = true,
     dynamic = false,
     arity = #arity pi,
     nregs = #arity pi,
     entry = 0,
     blocks = [{label = 0, instrs = [W.Fail]}]}

  (* Dynamic-aware undefined-predicate stub: checks `$db_predicate_properties`
     for `dynamic` first (so predicates asserted later via `assertz/1` become
     immediately callable), then obeys the live `unknown` flag (`fail`/`error`). *)
  fun makeDynamicUnknownStub (atoms : PlTerm.atom_table, functors : PlTerm.functor_table,
                              hasCallDynamic : bool, pi : W.pi) : W.proc =
    let
      fun iAtom s = PlTerm.internAtom (atoms, s)
      fun iFun (nm, ar) = PlTerm.internFunctor (functors, iAtom nm, ar)
      val ar = #arity pi
      val nextReg = ref ar
      val nextLbl = ref 0
      val blocksRev : W.block list ref = ref []
      fun bReg () = let val r = !nextReg in nextReg := r + 1; r end
      fun bLbl () = let val l = !nextLbl in nextLbl := l + 1; l end
      fun addB (l, ins) = blocksRev := {label = l, instrs = ins} :: !blocksRev

      val lEntry = bLbl ()
      val lCheckUnk = bLbl ()
      val rName = bReg ()
      val rArity = bReg ()
      val rSlash = bReg ()
      val rMod = bReg ()
      val rQualPi = bReg ()
      val rFlagNm = bReg ()
      val rFlagVal = bReg ()
      val lUnkFail = bLbl ()
      val lUnkErr = bLbl ()
      val rProc = bReg ()
      val rInner = bReg ()
      val rCtx = bReg ()
      val rErr = bReg ()

      val setupPi = [
        W.PutAtom (rName, iAtom (#name pi)),
        W.PutInt (rArity, IntInf.fromInt ar),
        W.PutStr (rSlash, iFun ("/", 2), [rName, rArity]),
        W.PutAtom (rMod, iAtom (#module pi)),
        W.PutStr (rQualPi, iFun (":", 2), [rMod, rSlash])
      ]
      val () =
        if hasCallDynamic then
          let
            val rProps = bReg ()
            val rCur = bReg ()
            val rHd = bReg ()
            val rTl = bReg ()
            val rGoal = bReg ()
            val lDynLoop = bLbl ()
            val lDynCons = bLbl ()
            val lDynNext = bLbl ()
            val lRunDyn = bLbl ()
            val mkGoal =
              if ar = 0 then W.PutAtom (rGoal, iAtom (#name pi))
              else if ar = 2 andalso #name pi = "." then W.PutList (rGoal, 0, 1)
              else W.PutStr (rGoal, iFun (#name pi, ar), List.tabulate (ar, fn i => i))
          in
            addB (lEntry, setupPi @ [
              W.PutVar rProps,
              W.Builtin ("$db_predicate_properties", [rQualPi, rProps], NONE),
              W.GetVar (rCur, rProps),
              W.Jump lDynLoop
            ]);
            addB (lDynLoop, [
              W.SwitchOnTerm {
                arg = rCur,
                l_var = SOME lCheckUnk,
                l_atom = SOME lCheckUnk,
                l_int = SOME lCheckUnk,
                l_float = SOME lCheckUnk,
                l_list = SOME lDynCons,
                l_str = SOME lCheckUnk,
                l_other = SOME lCheckUnk
              }
            ]);
            addB (lDynCons, [
              W.GetList (rCur, rHd, rTl),
              W.SwitchOnConst {
                arg = rHd,
                atoms = [(iAtom "dynamic", lRunDyn)],
                ints = [],
                default = SOME lDynNext
              }
            ]);
            addB (lDynNext, [W.GetVar (rCur, rTl), W.Jump lDynLoop]);
            addB (lRunDyn, [mkGoal, W.Execute (U.callDynamic2Pi, [rMod, rGoal])])
          end
        else
          addB (lEntry, setupPi @ [W.Jump lCheckUnk])

      val rCulprit = if #module pi = "user" then rSlash else rQualPi
      val () =
        (addB (lCheckUnk, [
           W.PutAtom (rFlagNm, iAtom "unknown"),
           W.PutVar rFlagVal,
           W.Builtin ("current_prolog_flag", [rFlagNm, rFlagVal], NONE),
           W.SwitchOnConst {
             arg = rFlagVal,
             atoms = [(iAtom "fail", lUnkFail), (iAtom "warning", lUnkFail)],
             ints = [],
             default = SOME lUnkErr
           }
         ]);
         addB (lUnkFail, [W.Fail]);
         addB (lUnkErr, [
           W.PutAtom (rProc, iAtom "procedure"),
           W.PutStr (rInner, iFun ("existence_error", 2), [rProc, rCulprit]),
           W.PutAtom (rCtx, iAtom (#name pi ^ "/" ^ Int.toString ar)),
           W.PutStr (rErr, iFun ("error", 2), [rInner, rCtx]),
           W.Throw rErr
         ]))
    in
      {pi = pi,
       det = W.Nondet,
       shift_free = not hasCallDynamic,
       dynamic = false,
       arity = ar,
       nregs = !nextReg,
       entry = lEntry,
       blocks = List.rev (!blocksRev)}
    end

  fun renameProcCalls (renamePi : W.pi -> W.pi, p : W.proc) : W.proc =
    let
      fun renInstr ins =
        case ins of
          W.Call (q, rs, l) => W.Call (renamePi q, rs, l)
        | W.Execute (q, rs) => W.Execute (renamePi q, rs)
        | W.DirectCall (q, rs, d) => W.DirectCall (renamePi q, rs, d)
        | other => other
    in
      {pi = renamePi (#pi p),
       det = #det p,
       shift_free = #shift_free p,
       dynamic = #dynamic p,
       arity = #arity p,
       nregs = #nregs p,
       entry = #entry p,
       blocks = List.map (fn b => {label = #label b, instrs = List.map renInstr (#instrs b)}) (#blocks p)}
    end

  fun findLiveExtFallback (opts : O.options, vm : WI.vm, pi : W.pi) : W.pi option =
    if #strictIso opts then NONE
    else
      let
        fun tryMods [] = NONE
          | tryMods (m :: ms) =
              let val cand : W.pi = {module = m, name = #name pi, arity = #arity pi} in
                if U.extModAllowed (opts, m, #name pi, #arity pi) andalso WI.hasProcedure (vm, cand) then
                  SOME cand
                else tryMods ms
              end
      in
        tryMods U.autoExtMods
      end

  (* Prepare a compiled unit for installation into a live REPL VM:
     - namespaces private helper PIs (`$ite_*`, `$init_*`, ...) so units never collide
     - preserves live `system:$meta_call*`, `system:$repeat/0`, and `user:call/1`
     - routes `#dynamic = true` procedures through `user:'$call_dynamic'/2`
     - drops undefined stubs for procedures already loaded in `vm`
     - resolves remaining stubs via user/ext trampolines, `$`-builtin bridges, or
       dynamic-aware unknown stubs. *)
  fun prepareUnitForLiveVm
      (sess : ReplSession.session, rawProg : W.program, definedPis : W.pi list)
      : W.program * W.pi list * W.pi list =
    let
      val vm = #vm sess
      val opts = ReplSession.currentOpts sess
      val prefix = allocUnitPrefix ()
      val atoms = PlTerm.atomTableFromVector (#atoms rawProg)
      val functors = PlTerm.functorTableFromVector (#functors rawProg)
      val hasCallDynamic = WI.hasProcedure (vm, U.callDynamic2Pi)
      val hasRepeat = WI.hasProcedure (vm, U.repeatPi)
      val hasUserCall1 = WI.hasProcedure (vm, userCall1Pi)

      fun renamePi (pi : W.pi) : W.pi =
        if U.isPrivateHelperName (#name pi) then
          {module = #module pi, name = prefix ^ #name pi, arity = #arity pi}
        else pi

      fun keepOrTransform (p : W.proc) : W.proc option =
        let
          val pi = #pi p
          fun isBootOrReplUserPi (uPi : W.pi) : bool =
            not (List.exists (fn (e : ReplSession.clause_entry) => W.piEq (#pi e, uPi))
                             (!(#clauseStore sess)))
            andalso not (PlDb.isDynamic (#db (#env sess), uPi))
        in
          if U.isSystemMetaPi pi then NONE
          else if W.piEq (pi, U.repeatPi) andalso hasRepeat then NONE
          else if W.piEq (pi, U.callCompiled2Pi) then NONE
          else if W.piEq (pi, userCall1Pi) andalso hasUserCall1 then NONE
          else if U.piMember (pi, definedPis) orelse U.isPrivateHelperName (#name pi) then
            let val p' = renameProcCalls (renamePi, p) in
              if #dynamic p' andalso hasCallDynamic then
                SOME (makeDynamicDelegate (atoms, functors, #pi p'))
              else SOME p'
            end
          else
            (* Synthesized undefined-predicate stub *)
            if WI.hasProcedure (vm, pi) then NONE
            else
              let val userCand : W.pi = {module = "user", name = #name pi, arity = #arity pi} in
                if #module pi <> "user" andalso WI.hasProcedure (vm, userCand)
                   andalso (#moduleMode opts = M.Quintus orelse isBootOrReplUserPi userCand) then
                  SOME (makeTrampolineProc (pi, userCand))
                else
                  case findLiveExtFallback (opts, vm, pi) of
                    SOME tgt => SOME (makeTrampolineProc (pi, tgt))
                  | NONE =>
                      if String.size (#name pi) > 0
                         andalso String.sub (#name pi, 0) = #"$"
                         andalso isKnownBuiltinName (#name pi) then
                        SOME (makeBuiltinBridgeProc (pi, #name pi))
                      else
                        case #unknown opts of
                          C.UnknownFail => SOME (makeFailStubProc pi)
                        | C.UnknownError =>
                            SOME (makeDynamicUnknownStub (atoms, functors, hasCallDynamic, pi))
              end
        end

      val procs' = List.mapPartial keepOrTransform (#procs rawProg)
      val initPis' = List.map renamePi (#init rawProg)
      val publicDefinedPis =
        piDedup (List.filter (fn pi => not (U.isPrivateHelperName (#name pi))) definedPis)
      val cleanProg : W.program = {
        atoms = PlTerm.atomTableToVector atoms,
        functors = PlTerm.functorTableToVector functors,
        procs = procs',
        init = initPis'
      }
    in
      (cleanProg, initPis', publicDefinedPis)
    end

  fun isInternalSetupHook (pi : W.pi) : bool =
    String.isSubstring "$init_meta_" (#name pi)
    orelse String.isSubstring "$init_dyn_" (#name pi)
    orelse String.isSubstring "$init_tbl_" (#name pi)

  fun runInitProcs (sess : ReplSession.session, sourceLabel : string, initPis : W.pi list) : unit =
    let
      val vm = #vm sess
      fun runOne (pi : W.pi) : unit =
        let
          val wasDebug = WI.isDebugActive vm
          val suspendDebug = wasDebug andalso isInternalSetupHook pi
          val () = if suspendDebug then WI.setDebugActive (vm, false) else ()
          val outcome =
            (WI.runFirst (vm, pi, [])
             before (if suspendDebug then WI.setDebugActive (vm, wasDebug) else ()))
            handle ex => (if suspendDebug then WI.setDebugActive (vm, wasDebug) else (); raise ex)
        in
          case outcome of
            WI.Success _ => ()
          | WI.Failure =>
              ReplFront.err ("Warning: initialization goal failed in " ^ sourceLabel ^ "\n")
          | WI.Uncaught ball =>
              let
                val s = ReplSession.termToDisplayString (sess, ball, {quoted = true, portray = false, maxDepth = NONE})
              in
                ReplFront.err ("Warning: initialization goal threw " ^ s ^ " in " ^ sourceLabel ^ "\n")
              end
          | WI.StepLimit =>
              ReplFront.err ("Warning: initialization goal hit step limit in " ^ sourceLabel ^ "\n")
        end
    in
      List.app runOne initPis
    end

  fun syncModuleOps (sess : ReplSession.session, rm : M.resolved_module) : unit =
    let
      val env = #env sess
      fun applyOp (prio, fix, nm) =
        let
          val tbl' = PlOp.define (!(#ops env), prio, fix, nm)
                     handle PlOp.OpError _ => !(#ops env)
        in
          #ops env := tbl';
          #opTable sess := tbl'
        end
      fun applyDir (M.DirOp {priority, fixity, name, ...}) = applyOp (priority, fixity, name)
        | applyDir _ = ()
      fun applyImp (M.ImportOp {priority, fixity, name, ...}) = applyOp (priority, fixity, name)
        | applyImp _ = ()
    in
      List.app applyDir (#directives rm);
      if #name rm = "user" orelse #name rm = !(#typeInMod sess) then
        List.app applyImp (#imports rm)
      else ()
    end

  fun updateResolvedProgs (sess : ReplSession.session, canonPath : string, prog : M.resolved_program) : unit =
    let
      fun stripFile (p : M.resolved_program) : M.resolved_program option =
        let
          val kept =
            List.filter (fn (m : M.resolved_module) =>
              U.canonFilePath (#file m) <> canonPath) (#modules p)
        in
          if null kept then NONE
          else SOME {
            mode = #mode p,
            entryModule = #entryModule p,
            modules = kept,
            allClauses = List.concat (List.map #clauses kept),
            initGoals = #initGoals p
          }
        end
      val others = List.mapPartial stripFile (!(#resolvedProgs sess))
    in
      #resolvedProgs sess := others @ [prog]
    end

  fun findLoadedFile (sess : ReplSession.session, canonPath : string) : ReplSession.loaded_file option =
    List.find (fn (lf : ReplSession.loaded_file) => #path lf = canonPath) (!(#loadedFiles sess))

  fun upsertLoadedFile (sess : ReplSession.session, lf : ReplSession.loaded_file) : unit =
    let
      val others =
        List.filter (fn (x : ReplSession.loaded_file) => #path x <> #path lf) (!(#loadedFiles sess))
    in
      #loadedFiles sess := others @ [lf]
    end

  fun cleanupOldFileDefs (sess : ReplSession.session, canonPath : string,
                          oldModNames : string list, oldPis : W.pi list, newPis : W.pi list) : unit =
    let
      val vm = #vm sess
      val env = #env sess
      val db = #db env
      val st = #term env
      val tbl = #tabling env
      val removedFromStore = ReplSession.removeClausesForFile (sess, canonPath)
      val allOldPis = piDedup (oldPis @ removedFromStore)
      val allOldMods =
        List.foldl (fn (m, acc) => if strMember (m, acc) then acc else m :: acc)
                   oldModNames (List.map #module allOldPis)
    in
      List.app (fn pi =>
        (if PlDb.isDynamic (db, pi) andalso not (PlDb.isStatic (db, pi)) then
           (PlDb.abolish (db, st, pi) handle PlDb.DbError _ => ())
         else ();
         if not (U.piMember (pi, newPis)) then
           WI.abolishProcedure (vm, pi)
         else ();
         ignore (PlTabling.invalidatePi (tbl, pi)))) allOldPis;
      List.app (fn modName => PlTabling.abolishModule (tbl, modName)) allOldMods
    end

  (* ---- Core file consultation ---- *)

  fun consultFileCore (sess : ReplSession.session, rawPath : string,
                       displaySpec : PlTerm.term option, ctx : string,
                       silentOverride : bool) : unit =
    let
      val env = #env sess
      val st = #term env
      val opts = ReplSession.currentOpts sess
      val canonPath =
        case resolveExistingPath rawPath of
          SOME p => p
        | NONE =>
            let val culprit = getOpt (displaySpec, atomT (st, rawPath)) in
              errExist (st, "source_sink", culprit, ctx,
                        "source_sink `" ^ rawPath ^ "' does not exist")
            end
      val src =
        U.readFile canonPath
        handle IO.Io _ =>
          let val culprit = getOpt (displaySpec, atomT (st, rawPath)) in
            errExist (st, "source_sink", culprit, ctx,
                      "cannot read file `" ^ canonPath ^ "'")
          end
      val mtime = OS.FileSys.modTime canonPath handle OS.SysErr _ => Time.zeroTime
      val pState = ReplSession.parserState sess
      val libPaths = userLibPaths sess
      val modCfg : M.config = {
        mode = #moduleMode opts,
        parserState = pState,
        libraryPaths = libPaths,
        loadFile = U.tryReadFile
      }
      val modExt : M.ext_flags = {
        allowTabling = O.hasExt (opts, "tabling"),
        allowChr = O.hasExt (opts, "chr")
      }

      (* Parse & resolve FIRST so errors never corrupt already-loaded predicates *)
      val (rawItems, _) =
        PlParser.parseFile (pState, canonPath, src)
        handle PlSource.SyntaxError err =>
          let val msg = PlSource.formatError err in
            ReplFront.err ("ERROR: " ^ msg ^ "\n");
            errSyntax (st, #kind err, ctx, msg)
          end
      val resolved =
        M.resolveSourceWith (modCfg, modExt, canonPath, src)
        handle PlSource.SyntaxError err =>
                 let val msg = PlSource.formatError err in
                   ReplFront.err ("ERROR: " ^ msg ^ "\n");
                   errSyntax (st, #kind err, ctx, msg)
                 end
             | M.ModuleError err =>
                 let val msg = M.formatError err in
                   ReplFront.err ("ERROR: " ^ msg ^ "\n");
                   errSyntax (st, #kind err, ctx, msg)
                 end

      val sortedMods = U.topoSortModules (#modules resolved)
      val extDir = U.canonFilePath (U.pathJoin (#shareDir sess, "ext"))
      val isoDir = U.canonFilePath (U.pathJoin (#shareDir sess, "iso"))

      (* Compile all modules to be installed before mutating live VM state *)
      val compiledMods : (M.resolved_module * string * W.program * W.pi list * bool) list =
        List.mapPartial
          (fn (rm : M.resolved_module) =>
            let
              val rmPath = U.canonFilePath (#file rm)
              val isExt = extDir <> "" andalso String.isPrefix extDir rmPath
              val isIso = isoDir <> "" andalso String.isPrefix isoDir rmPath
              val isPrimary = (rmPath = canonPath) orelse (rmPath = "")
              val alreadyLoadedExt =
                (isExt orelse isIso) andalso not isPrimary
                andalso
                  let
                    val localPis =
                      List.mapPartial
                        (fn (pd : M.pred_def) =>
                          if not (null (#clauses pd)) orelse #isDynamic pd then
                            SOME {module = #module (#qualified pd),
                                  name = #name (#qualified pd),
                                  arity = #arity (#qualified pd)}
                          else NONE) (#preds rm)
                  in
                    not (null localPis)
                    andalso List.all (fn pi => WI.hasProcedure (#vm sess, pi)) localPis
                  end
            in
              if alreadyLoadedExt then NONE
              else
                let
                  val (rawWam, defPis) =
                    U.compileOneModule (opts, modCfg, rm, isIso, isExt)
                    handle C.CompileError err =>
                             let val msg = C.formatError err in
                               ReplFront.err ("ERROR: " ^ msg ^ "\n");
                               errSyntax (st, #kind err, ctx, msg)
                             end
                         | PlDcg.DcgError err =>
                             let val msg = PlDcg.formatError err in
                               ReplFront.err ("ERROR: " ^ msg ^ "\n");
                               errSyntax (st, #kind err, ctx, msg)
                             end
                         | PlTableExpand.TableError err =>
                             let val msg = PlTableExpand.formatError err in
                               ReplFront.err ("ERROR: " ^ msg ^ "\n");
                               errSyntax (st, #kind err, ctx, msg)
                             end
                         | PlChr.ChrError err =>
                             let val msg = PlChr.formatError err in
                               ReplFront.err ("ERROR: " ^ msg ^ "\n");
                               errSyntax (st, #kind err, ctx, msg)
                             end
                in
                  SOME (rm, rmPath, rawWam, defPis, isPrimary)
                end
            end)
          sortedMods

      (* Collect new PIs belonging to primary file *)
      val primaryNewPis =
        piDedup
          (List.concat
             (List.mapPartial
                (fn (_, _, _, defPis, isPrimary) =>
                  if isPrimary then
                    SOME (List.filter (fn pi => not (U.isPrivateHelperName (#name pi))) defPis)
                  else NONE)
                compiledMods))

      (* Clean up old definitions if reloading an already-loaded file *)
      val () =
        case findLoadedFile (sess, canonPath) of
          NONE => ()
        | SOME oldLf =>
            cleanupOldFileDefs (sess, canonPath, [#moduleName oldLf], #pis oldLf, primaryNewPis)

      (* Install each compiled module in dependency order *)
      val () =
        List.app
          (fn (rm, rmPath, rawWam, defPis, isPrimary) =>
            let
              val (cleanProg, initPis, pubPis) = prepareUnitForLiveVm (sess, rawWam, defPis)
              val () = syncModuleOps (sess, rm)
              val () =
                if not isPrimary andalso rmPath <> "" andalso U.fileExists rmPath then
                  (case findLoadedFile (sess, rmPath) of
                     SOME oldDep =>
                       cleanupOldFileDefs (sess, rmPath, [#moduleName oldDep], #pis oldDep, pubPis)
                   | NONE => ())
                else ()
              val () = WI.loadProcedures (#vm sess, cleanProg)
              val () = runInitProcs (sess, if rmPath = "" then canonPath else rmPath, initPis)
              val () =
                if not isPrimary andalso rmPath <> "" andalso U.fileExists rmPath then
                  let
                    val depMtime = OS.FileSys.modTime rmPath handle OS.SysErr _ => Time.zeroTime
                    val depSrcOpt = U.tryReadFile rmPath
                    val () =
                      case depSrcOpt of
                        SOME depSrc =>
                          ((let val (depItems, _) = PlParser.parseFile (pState, rmPath, depSrc) in
                              ReplSession.recordClauses (sess, rmPath, #name rm, depItems)
                            end) handle _ => ())
                      | NONE => ()
                  in
                    upsertLoadedFile (sess, {
                      path = rmPath,
                      mtime = depMtime,
                      moduleName = #name rm,
                      pis = pubPis
                    })
                  end
                else ()
            in
              ()
            end)
          compiledMods

      val entryMod = #entryModule resolved
      val () = ReplSession.recordClauses (sess, canonPath, entryMod, rawItems)
      val () = updateResolvedProgs (sess, canonPath, resolved)
      val () =
        upsertLoadedFile (sess, {
          path = canonPath,
          mtime = mtime,
          moduleName = entryMod,
          pis = primaryNewPis
        })
      val () = ReplSession.rebuildMetaCall sess
    in
      if not silentOverride andalso not (!(#quiet sess)) then
        ReplFront.out ("% " ^ canonPath ^ " compiled\n")
      else ()
    end

  fun consultFile (sess : ReplSession.session, path : string) : unit =
    consultFileCore (sess, path, NONE, "consult/1", false)
    handle LoaderError (_, msg) => ReplFront.err ("ERROR: " ^ msg ^ "\n")

  (* ---- Silent top-level REPL library loader (`share/rprolog/repl/toplevel.pl`) ---- *)

  fun loadToplevel (sess : ReplSession.session) : unit =
    let
      val path = U.pathJoin (#shareDir sess, "repl/toplevel.pl")
    in
      if not (U.fileExists path) then ()
      else
        let
          val src = U.readFile path
          val isoCfg : M.config = {
            mode = M.Iso13211_2,
            parserState = PlParser.strictIsoState,
            libraryPaths = [U.pathJoin (#shareDir sess, "iso")],
            loadFile = U.tryReadFile
          }
          val resolved = M.resolveSourceWith (isoCfg, M.strictIsoExtFlags, path, src)
          val opts = ReplSession.currentOpts sess
          val sortedMods = U.topoSortModules (#modules resolved)
          val () =
            List.app
              (fn rm =>
                let
                  val (rawWam, defPis) = U.compileOneModule (opts, isoCfg, rm, true, false)
                  val (cleanProg, initPis, _) = prepareUnitForLiveVm (sess, rawWam, defPis)
                in
                  WI.loadProcedures (#vm sess, cleanProg);
                  runInitProcs (sess, path, initPis)
                end)
              sortedMods
        in
          ReplSession.rebuildMetaCall sess
        end
    end

  (* ---- Interactive `[user]` / `consult(user)` ---- *)

  fun isEndOfFileTerm (pState : PlParser.state, text : string) : bool =
    (case PlParser.parseTerm (pState, "user", text) of
       A.Atom ("end_of_file", _) => true
     | _ => false)
    handle PlSource.SyntaxError _ => false

  fun existingExportsForModule (sess : ReplSession.session, modName : string) : string list =
    let
      val acc : string list ref = ref []
      fun add s = if strMember (s, !acc) then () else acc := s :: !acc
      fun scanProg (p : M.resolved_program) =
        case M.findModule (p, modName) of
          NONE => ()
        | SOME rm =>
            List.app (fn (pi : M.pi, _) =>
              add (PlPrint.quoteAtom (#name pi) ^ "/" ^ Int.toString (#arity pi)))
              (#exportedPreds (#iface rm))
    in
      List.app scanProg (!(#resolvedProgs sess));
      List.rev (!acc)
    end

  fun consultUser (sess : ReplSession.session) : unit =
    let
      val pState = ReplSession.parserState sess
      val lexCfg = #lexer pState
      val accClauses : string list ref = ref []

      fun readLoop (buf : string) : unit =
        let
          val prompt = if buf = "" then "|: " else "|  "
        in
          case ReplFront.readLineSimple prompt of
            NONE => ()
          | SOME line =>
              let
                val next = if buf = "" then line else buf ^ "\n" ^ line
                val trimmed = trimSpaces next
              in
                if trimmed = "" then readLoop ""
                else if ReplScan.isComplete (lexCfg, next) then
                  if isEndOfFileTerm (pState, trimmed) then ()
                  else (accClauses := trimmed :: !accClauses; readLoop "")
                else
                  readLoop next
              end
        end

      val () = readLoop ""
    in
      case List.rev (!accClauses) of
        [] => ()
      | chunks =>
          let
            val rawSrc = String.concatWith "\n" chunks ^ "\n"
            val opts = ReplSession.currentOpts sess
            val curMod = !(#typeInMod sess)
            val effectiveSrc =
              if curMod <> "user" andalso #moduleMode opts = M.Quintus
                 andalso not (String.isPrefix ":- module" (trimSpaces rawSrc)) then
                let
                  val exps = existingExportsForModule (sess, curMod)
                  val hdr = ":- module(" ^ PlPrint.quoteAtom curMod ^ ", [" ^ String.concatWith ", " exps ^ "]).\n"
                in
                  hdr ^ rawSrc
                end
              else rawSrc
            val modCfg : M.config = {
              mode = #moduleMode opts,
              parserState = pState,
              libraryPaths = userLibPaths sess,
              loadFile = U.tryReadFile
            }
            val modExt : M.ext_flags = {
              allowTabling = O.hasExt (opts, "tabling"),
              allowChr = O.hasExt (opts, "chr")
            }
            val (rawItems, _) = PlParser.parseFile (pState, "user", rawSrc)
            val resolved = M.resolveSourceWith (modCfg, modExt, "user", effectiveSrc)
            val sortedMods = U.topoSortModules (#modules resolved)
            val () =
              List.app
                (fn rm =>
                  let
                    val (rawWam, defPis) = U.compileOneModule (opts, modCfg, rm, false, false)
                    val (cleanProg, initPis, _) = prepareUnitForLiveVm (sess, rawWam, defPis)
                  in
                    syncModuleOps (sess, rm);
                    WI.loadProcedures (#vm sess, cleanProg);
                    runInitProcs (sess, "user", initPis)
                  end)
                sortedMods
            val () = ReplSession.recordClauses (sess, "user", #entryModule resolved, rawItems)
            val () = #resolvedProgs sess := !(#resolvedProgs sess) @ [resolved]
            val () = ReplSession.rebuildMetaCall sess
          in
            if not (!(#quiet sess)) then
              ReplFront.out "% user compiled\n"
            else ()
          end
          handle PlSource.SyntaxError err =>
                   ReplFront.err ("ERROR: " ^ PlSource.formatError err ^ "\n")
               | M.ModuleError err =>
                   ReplFront.err ("ERROR: " ^ M.formatError err ^ "\n")
               | C.CompileError err =>
                   ReplFront.err ("ERROR: " ^ C.formatError err ^ "\n")
               | PlDcg.DcgError err =>
                   ReplFront.err ("ERROR: " ^ PlDcg.formatError err ^ "\n")
               | PlTableExpand.TableError err =>
                   ReplFront.err ("ERROR: " ^ PlTableExpand.formatError err ^ "\n")
               | PlChr.ChrError err =>
                   ReplFront.err ("ERROR: " ^ PlChr.formatError err ^ "\n")
    end

  (* ---- `make/0` incremental mtime reloader ---- *)

  fun make (sess : ReplSession.session) : unit =
    let
      val snapshotFiles = !(#loadedFiles sess)
      val reloaded = ref 0
      fun checkOne (lf : ReplSession.loaded_file) : unit =
        let val p = #path lf in
          if p = "" orelse p = "user" then ()
          else
            let
              val curMtimeOpt =
                SOME (OS.FileSys.modTime p) handle OS.SysErr _ => NONE
            in
              case curMtimeOpt of
                NONE =>
                  ReplFront.err ("% Warning: loaded file no longer exists: " ^ p ^ "\n")
              | SOME curMtime =>
                  if Time.compare (curMtime, #mtime lf) <> EQUAL then
                    ((consultFileCore (sess, p, NONE, "make/0", false);
                      reloaded := !reloaded + 1)
                     handle LoaderError (_, msg) =>
                       ReplFront.err ("ERROR: " ^ msg ^ "\n"))
                  else ()
            end
        end
    in
      List.app checkOne snapshotFiles;
      if not (!(#quiet sess)) then
        if !reloaded = 0 then
          ReplFront.out "% make: all files up to date\n"
        else
          ReplFront.out ("% make: " ^ Int.toString (!reloaded) ^ " file(s) reloaded\n")
      else ()
    end

  (* ---- Clause pretty-printer (`portray_clause/1,2` & `listing/0,1`) ---- *)

  fun isGraphicChar (c : char) : bool =
    case c of
      #"#" => true | #"$" => true | #"&" => true | #"*" => true
    | #"+" => true | #"-" => true | #"." => true | #"/" => true
    | #":" => true | #"<" => true | #"=" => true | #">" => true
    | #"?" => true | #"@" => true | #"\\" => true | #"^" => true
    | #"~" => true
    | _ => false

  fun terminateClause (s : string) : string =
    let val n = String.size s in
      if n > 0 andalso isGraphicChar (String.sub (s, n - 1)) then s ^ " .\n"
      else s ^ ".\n"
    end

  fun spaces (n : int) : string =
    if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")

  fun varNameForIndex (idx : int) : string =
    let
      val letter = Char.chr (Char.ord #"A" + (idx mod 26))
      val suffix = idx div 26
    in
      if suffix = 0 then String.str letter
      else String.str letter ^ Int.toString suffix
    end

  (* Count unbound variable cell occurrences in a runtime term (cycle-safe). *)
  fun buildReadableVarNames (root : PlTerm.term) : (string * PlTerm.term) list =
    let
      val counts : (PlTerm.binding ref * int ref) list ref = ref []
      val orderRev : PlTerm.binding ref list ref = ref []

      fun findCount cell =
        List.find (fn (c, _) => c = cell) (!counts)

      fun bumpVar cell =
        case findCount cell of
          SOME (_, r) => r := !r + 1
        | NONE =>
            (counts := (cell, ref 1) :: !counts;
             orderRev := cell :: !orderRev)

      fun walk (depth : int, t : PlTerm.term) : unit =
        if depth > 256 then ()
        else
          case PlTerm.deref t of
            PlTerm.Var cell => bumpVar cell
          | PlTerm.List (h, tl) => (walk (depth + 1, h); walk (depth + 1, tl))
          | PlTerm.Str1 (_, a1) => walk (depth + 1, a1)
          | PlTerm.Str2 (_, a1, a2) => (walk (depth + 1, a1); walk (depth + 1, a2))
          | PlTerm.Str3 (_, a1, a2, a3) =>
              (walk (depth + 1, a1); walk (depth + 1, a2); walk (depth + 1, a3))
          | PlTerm.Str (_, args) =>
              Vector.app (fn a => walk (depth + 1, a)) args
          | PlTerm.Dict (tag, kvsRef) =>
              (walk (depth + 1, tag);
               Vector.app (fn (_, v) => walk (depth + 1, v)) (!kvsRef))
          | _ => ()

      val () = walk (0, root)
      val nextIdx = ref 0
      fun assign cell =
        let
          val cnt = case findCount cell of SOME (_, r) => !r | NONE => 1
        in
          if cnt <= 1 then ("_", PlTerm.Var cell)
          else
            let val idx = !nextIdx in
              nextIdx := idx + 1;
              (varNameForIndex idx, PlTerm.Var cell)
            end
        end
    in
      List.map assign (List.rev (!orderRev))
    end

  fun flattenDisj (t : A.term) : A.term list =
    case t of
      A.Compound (";", [a, b], _) => a :: flattenDisj b
    | other => [other]

  fun portrayClauseAst (opTable : PlOp.table, ast : A.term) : string =
    let
      val pOpts : PlPrint.options = {
        quoted = true,
        ignoreOps = false,
        numbervars = true,
        maxDepth = NONE,
        opTable = opTable
      }

      fun showSimple t =
        let val s = PlPrint.showTerm pOpts t in
          case t of
            A.Compound (":-", _, _) => "(" ^ s ^ ")"
          | A.Compound ("-->", _, _) => "(" ^ s ^ ")"
          | _ => s
        end

      fun fmtBody (col : int, g : A.term) : string =
        case g of
          A.Compound (",", [a, b], _) =>
            fmtConjItem (col, a) ^ ",\n" ^ spaces col ^ fmtBody (col, b)
        | A.Compound (";", _, _) =>
            fmtDisj (col, flattenDisj g)
        | A.Compound ("->", [cond, thenB], _) =>
            "(   " ^ fmtBody (col + 4, cond) ^ "\n"
            ^ spaces col ^ "->  " ^ fmtBody (col + 4, thenB) ^ "\n"
            ^ spaces col ^ ")"
        | _ => showSimple g

      and fmtConjItem (col : int, g : A.term) : string =
        case g of
          A.Compound (";", _, _) => fmtDisj (col, flattenDisj g)
        | A.Compound ("->", [cond, thenB], _) =>
            "(   " ^ fmtBody (col + 4, cond) ^ "\n"
            ^ spaces col ^ "->  " ^ fmtBody (col + 4, thenB) ^ "\n"
            ^ spaces col ^ ")"
        | A.Compound (",", _, _) => "(" ^ fmtBody (col + 1, g) ^ ")"
        | _ => showSimple g

      and fmtBranch (col : int, b : A.term) : string =
        case b of
          A.Compound ("->", [cond, thenB], _) =>
            fmtBody (col + 4, cond) ^ "\n"
            ^ spaces col ^ "->  " ^ fmtBody (col + 4, thenB)
        | _ => fmtBody (col + 4, b)

      and fmtDisj (col : int, branches : A.term list) : string =
        case branches of
          [] => "()"
        | b1 :: rest =>
            let
              val headStr = "(   " ^ fmtBranch (col, b1)
              val restStrs =
                List.map (fn br => "\n" ^ spaces col ^ ";   " ^ fmtBranch (col, br)) rest
            in
              headStr ^ String.concat restStrs ^ "\n" ^ spaces col ^ ")"
            end
    in
      case ast of
        A.Compound (":-", [goal], _) =>
          terminateClause (":- " ^ fmtBody (4, goal))
      | A.Compound (":-", [head, A.Atom ("true", _)], _) =>
          terminateClause (PlPrint.showTerm pOpts head)
      | A.Compound (":-", [head, body], _) =>
          terminateClause (PlPrint.showTerm pOpts head ^ " :-\n" ^ spaces 4 ^ fmtBody (4, body))
      | A.Compound ("-->", [head, body], _) =>
          terminateClause (PlPrint.showTerm pOpts head ^ " -->\n" ^ spaces 4 ^ fmtBody (4, body))
      | _ =>
          terminateClause (PlPrint.showTerm pOpts ast)
    end

  fun portrayClause (sess : ReplSession.session, term : PlTerm.term) : string =
    let
      val env = #env sess
      val st = #term env
      val ops = !(#ops env)
      val vnames = buildReadableVarNames term
      val wopts : PlIo.write_opts = {
        quoted = true,
        ignoreOps = false,
        numbervars = true,
        maxDepth = NONE,
        variableNames = vnames,
        opTable = ops
      }
      val ast = PlIo.termToAst (st, term, wopts)
    in
      portrayClauseAst (ops, ast)
    end

  (* ---- `listing/0,1` (static `PlAst` + dynamic `PlDb`) ---- *)

  type pred_filter = {
    module : string option,
    name : string option,
    arity : int option
  }

  fun parsePiString (s : string) : pred_filter =
    let
      val t = trimSpaces s
      val (modOpt, rest) =
        case String.fields (fn c => c = #":") t of
          [m, r] => if m <> "" andalso r <> "" then (SOME m, r) else (NONE, t)
        | _ => (NONE, t)
      (* Find last '/' for arity *)
      fun lastSlash i =
        if i < 0 then NONE
        else if String.sub (rest, i) = #"/" then SOME i
        else lastSlash (i - 1)
    in
      case lastSlash (String.size rest - 1) of
        SOME idx =>
          let
            val arStr = String.extract (rest, idx + 1, NONE)
            val isDcg = idx > 0 andalso String.sub (rest, idx - 1) = #"/"
            val nmPart =
              if isDcg then String.substring (rest, 0, idx - 1)
              else String.substring (rest, 0, idx)
          in
            case Int.fromString arStr of
              SOME a =>
                if a >= 0 andalso nmPart <> "" then
                  {module = modOpt, name = SOME nmPart, arity = SOME (if isDcg then a + 2 else a)}
                else {module = modOpt, name = SOME rest, arity = NONE}
            | NONE => {module = modOpt, name = SOME rest, arity = NONE}
          end
      | NONE =>
          if rest = "" then {module = modOpt, name = NONE, arity = NONE}
          else {module = modOpt, name = SOME rest, arity = NONE}
    end

  fun parsePiTermFilter (st : PlTerm.state, t : PlTerm.term, ctx : string) : pred_filter =
    let
      fun expectArity (arT : PlTerm.term) : int =
        case PlTerm.deref arT of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Int z =>
            let val n = IntInf.toInt z handle Overflow => ~1 in
              if n >= 0 then n else errDomain (st, "not_less_than_zero", arT, ctx)
            end
        | other => errType (st, "integer", other, ctx)

      fun go (modOpt : string option, cur : PlTerm.term) : pred_filter =
        case PlTerm.deref cur of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid =>
            {module = modOpt, name = SOME (atomNameOf (st, aid)), arity = NONE}
        | _ =>
            (case compoundParts (st, cur) of
               SOME (":", 2, [mT, inner]) =>
                 (case PlTerm.deref mT of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid => go (SOME (atomNameOf (st, aid)), inner)
                  | other => errType (st, "atom", other, ctx))
             | SOME ("/", 2, [nmT, arT]) =>
                 (case PlTerm.deref nmT of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid =>
                      {module = modOpt, name = SOME (atomNameOf (st, aid)),
                       arity = SOME (expectArity arT)}
                  | other => errType (st, "atom", other, ctx))
             | SOME ("//", 2, [nmT, arT]) =>
                 (case PlTerm.deref nmT of
                    PlTerm.Var _ => errInst (st, ctx)
                  | PlTerm.Atom aid =>
                      {module = modOpt, name = SOME (atomNameOf (st, aid)),
                       arity = SOME (expectArity arT + 2)}
                  | other => errType (st, "atom", other, ctx))
             | SOME (nm, ar, _) =>
                 (* Head template like `listing(foo(_, _))` *)
                 {module = modOpt, name = SOME nm, arity = SOME ar}
             | NONE => errType (st, "predicate_indicator", cur, ctx))
    in
      go (NONE, t)
    end

  fun filterMatchesPi (curMod : string, f : pred_filter, explicit : bool, pi : W.pi) : bool =
    let
      val modOk =
        case #module f of
          SOME m => #module pi = m
        | NONE => if explicit then true else #module pi = curMod
      val nameOk =
        case #name f of
          SOME nm => #name pi = nm
        | NONE => not (isInternalPi pi)
      val arOk =
        case #arity f of
          SOME a => #arity pi = a
        | NONE => true
    in
      modOk andalso nameOk andalso arOk
    end

  fun formatPiForMod (curMod : string, pi : W.pi) : string =
    let
      val base = PlPrint.quoteAtom (#name pi) ^ "/" ^ Int.toString (#arity pi)
    in
      if #module pi = curMod orelse #module pi = "user" then base
      else PlPrint.quoteAtom (#module pi) ^ ":" ^ base
    end

  fun listingWithFilter (sess : ReplSession.session, f : pred_filter, explicit : bool) : unit =
    let
      val env = #env sess
      val st = #term env
      val db = #db env
      val ops = !(#ops env)
      val curMod = !(#typeInMod sess)

      val staticEntries =
        List.filter (fn (e : ReplSession.clause_entry) =>
          filterMatchesPi (curMod, f, explicit, #pi e)) (ReplSession.allStaticClauses sess)
      val staticPis = List.map #pi staticEntries

      val dynPis =
        List.filter (fn pi =>
          PlDb.isDynamic (db, pi)
          andalso filterMatchesPi (curMod, f, explicit, pi)
          andalso (explicit orelse not (null (#clauses (PlDb.snapshot (db, pi, NONE))))))
          (PlDb.currentPredicates db)

      val allPis = U.sortBy W.piCompare (piDedup (staticPis @ dynPis))

      fun mkClauseTerm (c : PlDb.clause_rec) : PlTerm.term =
        let val (h, b) = PlDb.copyClause (st, c) in
          case PlTerm.deref b of
            PlTerm.Atom aid => if aid = PlTerm.atomTrue then h else str2 (st, ":-", h, b)
          | _ => str2 (st, ":-", h, b)
        end

      val firstRef = ref true
      fun emitPred (pi : W.pi) : unit =
        let
          val isDyn = PlDb.isDynamic (db, pi)
          val dynClauses = if isDyn then #clauses (PlDb.snapshot (db, pi, NONE)) else []
          val stClauses = ReplSession.clausesForPi (sess, pi)
          val hasContent = isDyn orelse not (null dynClauses) orelse not (null stClauses)
        in
          if not hasContent then ()
          else
            (if !firstRef then firstRef := false else ReplFront.out "\n";
             if #module pi <> curMod andalso #module pi <> "user" then
               ReplFront.out ("% module " ^ #module pi ^ "\n")
             else ();
             if isDyn then
               ReplFront.out (":- dynamic(" ^ formatPiForMod (curMod, pi) ^ ").\n\n")
             else ();
             if isDyn andalso not (null dynClauses) then
               List.app (fn c => ReplFront.out (portrayClause (sess, mkClauseTerm c))) dynClauses
             else if not (null stClauses) then
               List.app (fn (e : ReplSession.clause_entry) =>
                 case #item e of
                   A.Clause (t, _) => ReplFront.out (portrayClauseAst (ops, t))
                 | A.Directive (g, sp) =>
                     ReplFront.out (portrayClauseAst (ops, A.Compound (":-", [g], sp))))
                 stClauses
             else ())
        end
    in
      List.app emitPred allPis
    end

  fun listing (sess : ReplSession.session, specOpt : string option) : unit =
    case specOpt of
      NONE => listingWithFilter (sess, {module = NONE, name = NONE, arity = NONE}, false)
    | SOME s => listingWithFilter (sess, parsePiString s, true)

  (* ---- `edit/0,1` ($VISUAL / $EDITOR + automatic `make/0`) ---- *)

  fun editorSupportsPlusLine (editorCmd : string) : bool =
    let
      val toks = String.tokens (fn c => c = #" " orelse c = #"\t") editorCmd
      val bin = case toks of t :: _ => OS.Path.file t | [] => ""
    in
      strMember (bin, ["vi", "vim", "nvim", "nano", "emacs", "emacsclient", "hx", "micro", "joe", "less"])
    end

  fun launchEditor (sess : ReplSession.session, path : string, lineOpt : int option) : unit =
    let
      val editor =
        let
          fun nonEmptyEnv varName =
            case OS.Process.getEnv varName of
              SOME e =>
                let val t = trimSpaces e in
                  if t <> "" then SOME t else NONE
                end
            | NONE => NONE
        in
          case nonEmptyEnv "VISUAL" of
            SOME e => e
          | NONE =>
              (case nonEmptyEnv "EDITOR" of
                 SOME e => e
               | NONE => "vi")
        end
      val lineArg =
        case lineOpt of
          SOME n =>
            if n > 0 andalso editorSupportsPlusLine editor then " +" ^ Int.toString n ^ " "
            else " "
        | NONE => " "
      val cmd = editor ^ lineArg ^ shellQuote path
    in
      ReplFront.shellLike (fn () => ignore (OS.Process.system cmd));
      make sess
    end

  fun findLocByFilter (sess : ReplSession.session, f : pred_filter) : (string * int) option =
    let
      val curMod = !(#typeInMod sess)
      fun okPi (pi : W.pi) : bool =
        filterMatchesPi (curMod, f, true, pi)
      val exactOpt =
        case (#name f, #arity f) of
          (SOME nm, SOME ar) =>
            let val pi : W.pi = {module = getOpt (#module f, curMod), name = nm, arity = ar} in
              case ReplSession.sourceLocOf (sess, pi) of
                SOME loc => SOME loc
              | NONE =>
                  if #module pi <> "user" then
                    ReplSession.sourceLocOf (sess, {module = "user", name = nm, arity = ar})
                  else NONE
            end
        | _ => NONE
    in
      case exactOpt of
        SOME (p, ln) => if p <> "" andalso p <> "user" then SOME (p, ln) else NONE
      | NONE =>
          (case List.find (fn (pi, p, _) => p <> "" andalso p <> "user" andalso okPi pi)
                          (!(#sourceLocs sess)) of
             SOME (_, p, ln) => SOME (p, ln)
           | NONE =>
               case List.find (fn (e : ReplSession.clause_entry) =>
                                 #sourceFile e <> "" andalso #sourceFile e <> "user"
                                 andalso okPi (#pi e))
                              (!(#clauseStore sess)) of
                 SOME e => SOME (#sourceFile e, #line e)
               | NONE => NONE)
    end

  fun edit (sess : ReplSession.session, specOpt : string option) : unit =
    case specOpt of
      NONE =>
        (case List.rev (!(#loadedFiles sess)) of
           lf :: _ => launchEditor (sess, #path lf, NONE)
         | [] => ReplFront.out "% No loaded file to edit.\n")
    | SOME raw =>
        let val f = parsePiString raw in
          case findLocByFilter (sess, f) of
            SOME (p, ln) => launchEditor (sess, p, if ln > 0 then SOME ln else NONE)
          | NONE =>
              (case resolveExistingPath raw of
                 SOME p => launchEditor (sess, p, NONE)
               | NONE =>
                   if String.isSuffix ".pl" raw orelse String.isSubstring "/" raw then
                     launchEditor (sess, raw, NONE)
                   else
                     ReplFront.out ("% Cannot find source location for " ^ raw ^ "\n"))
        end

  (* ---- `$repl_call/2` loader dispatcher ---- *)

  fun loadSpecTerm (sess : ReplSession.session, spec : PlTerm.term,
                    ctx : string, onlyIfNotLoaded : bool, silent : bool) : unit =
    let
      val st = #term (#env sess)
      fun loadOne (t : PlTerm.term, forceReload : bool) : unit =
        case PlTerm.deref t of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid =>
            let val nm = atomNameOf (st, aid) in
              if nm = "[]" then ()
              else if nm = "user" then consultUser sess
              else
                let val canonOpt = resolveExistingPath nm in
                  case (onlyIfNotLoaded andalso not forceReload, canonOpt) of
                    (true, SOME cp) =>
                      (case findLoadedFile (sess, cp) of
                         SOME lf =>
                           let val curM = OS.FileSys.modTime cp handle OS.SysErr _ => #mtime lf in
                             if Time.compare (curM, #mtime lf) <> EQUAL then
                               consultFileCore (sess, cp, SOME t, ctx, silent)
                             else ()
                           end
                       | NONE => consultFileCore (sess, cp, SOME t, ctx, silent))
                  | _ => consultFileCore (sess, nm, SOME t, ctx, silent)
                end
            end
        | PlTerm.String s =>
            if s = "user" then consultUser sess
            else
              let val canonOpt = resolveExistingPath s in
                case (onlyIfNotLoaded andalso not forceReload, canonOpt) of
                  (true, SOME cp) =>
                    (case findLoadedFile (sess, cp) of
                       SOME lf =>
                         let val curM = OS.FileSys.modTime cp handle OS.SysErr _ => #mtime lf in
                           if Time.compare (curM, #mtime lf) <> EQUAL then
                             consultFileCore (sess, cp, SOME t, ctx, silent)
                           else ()
                         end
                     | NONE => consultFileCore (sess, cp, SOME t, ctx, silent))
                | _ => consultFileCore (sess, s, SOME t, ctx, silent)
              end
        | PlTerm.List (h, tl) =>
            (loadOne (h, forceReload); loadOne (tl, forceReload))
        | _ =>
            (case compoundParts (st, t) of
               SOME ("-", 1, [inner]) => loadOne (inner, true)
             | SOME ("library", 1, [inner]) =>
                 let val libNm = termToPathString (st, inner, ctx) in
                   case resolveLibraryPath (sess, libNm) of
                     SOME cp =>
                       if onlyIfNotLoaded andalso not forceReload
                          andalso Option.isSome (findLoadedFile (sess, cp)) then ()
                       else consultFileCore (sess, cp, SOME t, ctx, silent)
                   | NONE =>
                       errExist (st, "source_sink", t, ctx,
                                 "library(" ^ libNm ^ ") does not exist")
                 end
             | SOME ("/", 2, _) =>
                 let
                   val p = termToPathString (st, t, ctx)
                   val canonOpt = resolveExistingPath p
                 in
                   case (onlyIfNotLoaded andalso not forceReload, canonOpt) of
                     (true, SOME cp) =>
                       (case findLoadedFile (sess, cp) of
                          SOME lf =>
                            let val curM = OS.FileSys.modTime cp handle OS.SysErr _ => #mtime lf in
                              if Time.compare (curM, #mtime lf) <> EQUAL then
                                consultFileCore (sess, cp, SOME t, ctx, silent)
                              else ()
                            end
                        | NONE => consultFileCore (sess, cp, SOME t, ctx, silent))
                   | _ => consultFileCore (sess, p, SOME t, ctx, silent)
                 end
             | _ => errType (st, "source_sink", t, ctx))
    in
      loadOne (spec, false)
    end

  fun parseLoadFilesOpts (st : PlTerm.state, optsT : PlTerm.term) : {onlyIfNotLoaded : bool, silent : bool} =
    let
      val items = listToSml (st, optsT, "load_files/2")
      fun step (item, acc as {onlyIfNotLoaded, silent}) =
        case compoundParts (st, item) of
          SOME ("silent", 1, [v]) =>
            (case PlTerm.deref v of
               PlTerm.Atom aid =>
                 (case atomNameOf (st, aid) of
                    "true" => {onlyIfNotLoaded = onlyIfNotLoaded, silent = true}
                  | "false" => {onlyIfNotLoaded = onlyIfNotLoaded, silent = false}
                  | _ => errDomain (st, "load_option", item, "load_files/2"))
             | _ => errDomain (st, "load_option", item, "load_files/2"))
        | SOME ("if", 1, [v]) =>
            (case PlTerm.deref v of
               PlTerm.Atom aid =>
                 (case atomNameOf (st, aid) of
                    "not_loaded" => {onlyIfNotLoaded = true, silent = silent}
                  | "changed" => {onlyIfNotLoaded = true, silent = silent}
                  | "true" => {onlyIfNotLoaded = false, silent = silent}
                  | _ => errDomain (st, "load_option", item, "load_files/2"))
             | _ => errDomain (st, "load_option", item, "load_files/2"))
        | _ => acc
    in
      List.foldl step {onlyIfNotLoaded = false, silent = false} items
    end

  fun buildSourceFilePairs (sess : ReplSession.session) : PlTerm.term =
    let
      val st = #term (#env sess)
      fun piToHead (pi : W.pi) : PlTerm.term =
        let
          val raw =
            if #arity pi = 0 then atomT (st, #name pi)
            else
              let
                val aid = PlTerm.internAtom (PlTerm.atoms st, #name pi)
                val fid = PlTerm.internFunctor (PlTerm.functors st, aid, #arity pi)
                val args = Vector.tabulate (#arity pi, fn _ => PlTerm.freshVar st)
              in
                PlTerm.makeStr st (fid, args)
              end
        in
          if #module pi = "user" orelse #module pi = "" then raw
          else str2 (st, ":", atomT (st, #module pi), raw)
        end
      val pairs =
        List.concat
          (List.map (fn (lf : ReplSession.loaded_file) =>
            let val fileAtom = atomT (st, #path lf) in
              List.map (fn pi => str2 (st, "-", piToHead pi, fileAtom)) (#pis lf)
            end) (!(#loadedFiles sess)))
    in
      PlTerm.makeList pairs
    end

  fun resolveSpecTargetPath (sess : ReplSession.session, spec : PlTerm.term, ctx : string) : string option =
    let
      val st = #term (#env sess)
    in
      case PlTerm.deref spec of
        PlTerm.Atom aid => resolveExistingPath (atomNameOf (st, aid))
      | PlTerm.String s => resolveExistingPath s
      | _ =>
          (case compoundParts (st, spec) of
             SOME ("library", 1, [inner]) =>
               resolveLibraryPath (sess, termToPathString (st, inner, ctx))
           | SOME ("/", 2, _) =>
               resolveExistingPath (termToPathString (st, spec, ctx))
           | _ => NONE)
    end

  fun applyExportedOpsToSession (sess : ReplSession.session, ops : PlOp.entry list) : unit =
    let
      val env = #env sess
    in
      List.app (fn (e : PlOp.entry) =>
        let
          val tbl' = PlOp.define (!(#ops env), #priority e, #fixity e, #name e)
                     handle PlOp.OpError _ => !(#ops env)
        in
          #ops env := tbl';
          #opTable sess := tbl'
        end) ops
    end

  fun importModuleIntoTypeIn (sess : ReplSession.session, targetMod : M.resolved_module,
                              importsOpt : PlTerm.term option, ctx : string) : unit =
    let
      val env = #env sess
      val st = #term env
      val curMod = !(#typeInMod sess)
      val expPreds = #exportedPreds (#iface targetMod)
      val expOps = #exportedOps (#iface targetMod)

      fun parseImpFilter (t : PlTerm.term) : (string * int -> bool) * bool =
        case compoundParts (st, t) of
          SOME ("except", 1, [exclListT]) =>
            let
              val items = listToSml (st, exclListT, ctx)
              val excls =
                List.mapPartial (fn it =>
                  case compoundParts (st, it) of
                    SOME ("/", 2, [nT, aT]) =>
                      (case (PlTerm.deref nT, PlTerm.deref aT) of
                         (PlTerm.Atom aid, PlTerm.Int z) => SOME (atomNameOf (st, aid), IntInf.toInt z)
                       | _ => NONE)
                  | SOME ("//", 2, [nT, aT]) =>
                      (case (PlTerm.deref nT, PlTerm.deref aT) of
                         (PlTerm.Atom aid, PlTerm.Int z) => SOME (atomNameOf (st, aid), IntInf.toInt z + 2)
                       | _ => NONE)
                  | _ => NONE) items
            in
              (fn (nm, ar) => not (List.exists (fn (n, a) => n = nm andalso a = ar) excls), true)
            end
        | _ =>
            let
              val items = listToSml (st, t, ctx)
              val wanted =
                List.mapPartial (fn it =>
                  case compoundParts (st, it) of
                    SOME ("/", 2, [nT, aT]) =>
                      (case (PlTerm.deref nT, PlTerm.deref aT) of
                         (PlTerm.Atom aid, PlTerm.Int z) => SOME (atomNameOf (st, aid), IntInf.toInt z)
                       | _ => NONE)
                  | SOME ("//", 2, [nT, aT]) =>
                      (case (PlTerm.deref nT, PlTerm.deref aT) of
                         (PlTerm.Atom aid, PlTerm.Int z) => SOME (atomNameOf (st, aid), IntInf.toInt z + 2)
                       | _ => NONE)
                  | _ => NONE) items
              val wantedOps =
                List.mapPartial (fn it =>
                  case compoundParts (st, it) of
                    SOME ("op", 3, [_, _, nT]) =>
                      (case PlTerm.deref nT of
                         PlTerm.Atom aid => SOME (atomNameOf (st, aid))
                       | _ => NONE)
                  | _ => NONE) items
            in
              (fn (nm, ar) => List.exists (fn (n, a) => n = nm andalso a = ar) wanted,
               not (null wantedOps))
            end

      val (predAllowed, importOps) =
        case importsOpt of
          NONE => (fn _ => true, true)
        | SOME impT => parseImpFilter impT

      val () = if importOps then applyExportedOpsToSession (sess, expOps) else ()

      val newImps : M.import_spec list =
        List.mapPartial (fn (p : M.pi, orig : M.qual_pi) =>
          if predAllowed (#name p, #arity p) then
            SOME (M.ImportPred {
              fromModule = #name targetMod,
              origName = #name p,
              localName = #name p,
              arity = #arity p,
              origin = orig,
              span = PlSource.noSpan
            })
          else NONE) expPreds

      fun addImpsToProg (rp : M.resolved_program) : M.resolved_program * bool =
        let
          val found = ref false
          val mods' =
            List.map (fn (rm : M.resolved_module) =>
              if #name rm = curMod then
                (found := true;
                 {name = #name rm,
                  file = #file rm,
                  exports = #exports rm,
                  imports = newImps @ #imports rm,
                  ops = !(#opTable sess),
                  exportedOps = #exportedOps rm,
                  metaPreds = #metaPreds rm,
                  directives = #directives rm,
                  preds = #preds rm,
                  clauses = #clauses rm,
                  iface = #iface rm})
              else rm) (#modules rp)
        in
          ({mode = #mode rp,
            entryModule = #entryModule rp,
            modules = mods',
            allClauses = #allClauses rp,
            initGoals = #initGoals rp}, !found)
        end

      val updated = ref false
      val rps' =
        List.map (fn rp =>
          if !updated then rp
          else
            let val (rp', hit) = addImpsToProg rp in
              if hit then updated := true else ();
              rp'
            end) (!(#resolvedProgs sess))
      val () =
        if !updated then #resolvedProgs sess := rps'
        else
          let
            val opts = ReplSession.currentOpts sess
            val stubMod : M.resolved_module = {
              name = curMod,
              file = "<repl-imports:" ^ curMod ^ ">",
              exports = [],
              imports = newImps,
              ops = !(#opTable sess),
              exportedOps = [],
              metaPreds = [],
              directives = [],
              preds = [],
              clauses = [],
              iface = {
                name = curMod,
                mode = #moduleMode opts,
                exportedPreds = [],
                exportedOps = [],
                exportedMeta = [],
                dependencies = []
              }
            }
            val stubProg : M.resolved_program = {
              mode = #moduleMode opts,
              entryModule = curMod,
              modules = [stubMod],
              allClauses = [],
              initGoals = []
            }
          in
            #resolvedProgs sess := rps' @ [stubProg]
          end
    in
      ReplSession.rebuildMetaCall sess
    end

  fun useModuleSpec (sess : ReplSession.session, spec : PlTerm.term,
                     importsOpt : PlTerm.term option, ctx : string) : unit =
    let
      val () = loadSpecTerm (sess, spec, ctx, true, true)
      val targetPathOpt = resolveSpecTargetPath (sess, spec, ctx)
      val allMods : M.resolved_module list =
        List.concat (List.map #modules (!(#resolvedProgs sess)))
      val targetModOpt : M.resolved_module option =
        case targetPathOpt of
          SOME cp =>
            (case List.find (fn (rm : M.resolved_module) =>
                    U.canonFilePath (#file rm) = cp) (List.rev allMods) of
               SOME m => SOME m
             | NONE =>
                 (case findLoadedFile (sess, cp) of
                    SOME lf =>
                      List.find (fn (rm : M.resolved_module) => #name rm = #moduleName lf) (List.rev allMods)
                  | NONE => NONE))
        | NONE => NONE
    in
      case targetModOpt of
        SOME rm => importModuleIntoTypeIn (sess, rm, importsOpt, ctx)
      | NONE => ()
    end

  fun handleReplCall (sess : ReplSession.session, opName : string, args : PlTerm.term list)
      : WI.builtin_result option =
    let
      val env = #env sess
      val st = #term env
      val io = #io env
      fun ok () = SOME (WI.BuiltinOk NONE)
    in
      (case (opName, args) of
         ("consult", [spec]) =>
           (loadSpecTerm (sess, spec, "consult/1", false, false); ok ())
       | ("reconsult", [spec]) =>
           (loadSpecTerm (sess, spec, "reconsult/1", false, false); ok ())
       | ("ensure_loaded", [spec]) =>
           (loadSpecTerm (sess, spec, "ensure_loaded/1", true, false); ok ())
       | ("load_files", [spec, optsT]) =>
           let val {onlyIfNotLoaded, silent} = parseLoadFilesOpts (st, optsT) in
             loadSpecTerm (sess, spec, "load_files/2", onlyIfNotLoaded, silent);
             ok ()
           end
       | ("use_module", [spec]) =>
           (useModuleSpec (sess, spec, NONE, "use_module/1"); ok ())
       | ("use_module", [spec, importsT]) =>
           (useModuleSpec (sess, spec, SOME importsT, "use_module/2"); ok ())
       | ("make", []) => (make sess; ok ())
       | ("listing", []) => (listing (sess, NONE); ok ())
       | ("listing", [specT]) =>
           let val f = parsePiTermFilter (st, specT, "listing/1") in
             listingWithFilter (sess, f, true);
             ok ()
           end
       | ("portray_clause", [clauseT]) =>
           let
             val s = portrayClause (sess, clauseT)
             val sid = PlIo.currentOutput io
           in
             PlIo.putString (st, io, sid, s);
             if sid = PlIo.userOutputId orelse sid = PlIo.userErrorId then
               PlBuiltins.protocolWrite (env, s)
             else ();
             ok ()
           end
       | ("portray_clause", [streamT, clauseT]) =>
           let
             val sid = PlIo.resolveStream (st, io, streamT, "portray_clause/2")
             val s = portrayClause (sess, clauseT)
           in
             PlIo.putString (st, io, sid, s);
             if sid = PlIo.userOutputId orelse sid = PlIo.userErrorId then
               PlBuiltins.protocolWrite (env, s)
             else ();
             ok ()
           end
       | ("edit", []) => (edit (sess, NONE); ok ())
       | ("edit", [specT]) =>
           (case PlTerm.deref specT of
              PlTerm.Var _ => errInst (st, "edit/1")
            | PlTerm.Atom aid => (edit (sess, SOME (atomNameOf (st, aid))); ok ())
            | PlTerm.String s => (edit (sess, SOME s); ok ())
            | _ =>
                (case compoundParts (st, specT) of
                   SOME ("library", 1, [inner]) =>
                     let val libNm = termToPathString (st, inner, "edit/1") in
                       (case resolveLibraryPath (sess, libNm) of
                          SOME cp => launchEditor (sess, cp, NONE)
                        | NONE => ReplFront.out ("% Cannot find library(" ^ libNm ^ ")\n"));
                       ok ()
                     end
                 | _ =>
                     let val f = parsePiTermFilter (st, specT, "edit/1") in
                       (case findLocByFilter (sess, f) of
                          SOME (p, ln) => launchEditor (sess, p, if ln > 0 then SOME ln else NONE)
                        | NONE =>
                            ReplFront.out ("% Cannot find source location for "
                                           ^ ReplSession.termToDisplayString
                                               (sess, specT, {quoted = true, portray = false, maxDepth = NONE})
                                           ^ "\n"));
                       ok ()
                     end))
       | ("source_file_list", [outT]) =>
           let
             val files = List.map (fn (lf : ReplSession.loaded_file) => atomT (st, #path lf))
                                  (!(#loadedFiles sess))
           in
             SOME (unifyRes (st, outT, PlTerm.makeList files))
           end
       | ("source_file_pairs", [outT]) =>
           SOME (unifyRes (st, outT, buildSourceFilePairs sess))
       | ("choice_top", [outT]) =>
           let
             val topId =
               case WI.activeChoicepoints (#vm sess) of
                 (cid, _) :: _ => cid
               | [] => 0
           in
             SOME (unifyRes (st, outT, PlTerm.Int (IntInf.fromInt topId)))
           end
       | _ => NONE)
      handle LoaderError (ball, _) => SOME (WI.BuiltinThrow ball)
           | PlIo.IoError ball => SOME (WI.BuiltinThrow ball)
           | PlArith.IsoError ball => SOME (WI.BuiltinThrow ball)
    end
end
