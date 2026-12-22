(* libraries: language/prolog test/unit unicode rational bdd simplex fd *)
(* Unit tests for Track 1B: live WamInterp session VM, incremental procedure
   loading & remapping, lazy interactive cursor, interrupt/abort escape,
   Byrd 6-port debugger engine, and REPL runtime built-ins
   (docs/plans/language/prolog-repl.md, M2, M7 engine, M9 builtins). *)
structure WamSessionTest =
struct
  val check = Expect.that

  fun z n = IntInf.fromInt n

  fun pi (m, n, a) : Wam.pi = {module = m, name = n, arity = a}

  fun atomT (st : PlTerm.state, s : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, s))

  fun str1 (st : PlTerm.state, name : string, a1 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 1)
    in
      PlTerm.Str1 (fid, a1)
    end

  fun str2 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun makeLiveVm (prog : Wam.program, swiMode : bool) : WamInterp.vm * PlBuiltins.runtime_env =
    let
      val envRef : PlBuiltins.runtime_env option ref = ref NONE
      fun ensureEnv (pst : PlTerm.state) : PlBuiltins.runtime_env =
        case !envRef of
          SOME e => e
        | NONE =>
            let val e = PlBuiltins.createEnvWithTerm (pst, swiMode) in
              envRef := SOME e;
              e
            end
      val builtins =
        List.map (fn nm => (nm, fn (pst, args) => PlBuiltins.dispatch (ensureEnv pst, nm, args)))
          PlBuiltins.allBuiltinNames
      val cfg : WamInterp.config = {
        steps = NONE,
        occurs_check = PlTerm.OccursFalse,
        builtins = builtins,
        wakeup = NONE,
        dynamic = NONE
      }
      val vm = WamInterp.create (prog, cfg)
      val env = ensureEnv (WamInterp.state vm)
      val () = WamInterp.setSolverTrail (vm, SOME (PlBuiltins.solverTrailHooks env))
      val () = PlBuiltins.setStatsProvider (env, SOME (fn () => {inferences = WamInterp.inferences vm}))
    in
      (vm, env)
    end

  fun compileSwi (src : string) : Wam.program =
    PlCompile.compileSourceWithExt (PlCompile.swiConfig, PlCompile.allExtFlags, "<test>", src)

  fun termToAtomName (st : PlTerm.state, t : PlTerm.term) : string option =
    case PlTerm.deref t of
      PlTerm.Atom aid => SOME (PlTerm.atomName (PlTerm.atoms st, aid))
    | _ => NONE

  fun termToInt (t : PlTerm.term) : int option =
    case PlTerm.deref t of
      PlTerm.Fix k => SOME k
    | PlTerm.Int k => SOME (IntInf.toInt k)
    | _ => NONE

  fun isInterDone WamInterp.InterDone = true | isInterDone _ = false
  fun isInterFailure WamInterp.InterFailure = true | isInterFailure _ = false
  fun isInterAborted WamInterp.InterAborted = true | isInterAborted _ = false
  fun isInterExit n (WamInterp.InterExit k) = n = k | isInterExit _ _ = false

  fun errorKind (st : PlTerm.state, ball : PlTerm.term) : string =
    case PlTerm.deref ball of
      PlTerm.Str2 (_, err, _) =>
        (case PlTerm.deref err of
           PlTerm.Atom aid => PlTerm.atomName (PlTerm.atoms st, aid)
         | PlTerm.Str1 (fid, a1) =>
             let
               val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
               val nm = PlTerm.atomName (PlTerm.atoms st, aid)
             in
               case PlTerm.deref a1 of
                 PlTerm.Atom a => nm ^ "(" ^ PlTerm.atomName (PlTerm.atoms st, a) ^ ")"
               | _ => nm
             end
         | PlTerm.Str2 (fid, a1, _) =>
             let
               val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
               val nm = PlTerm.atomName (PlTerm.atoms st, aid)
             in
               case PlTerm.deref a1 of
                 PlTerm.Atom a => nm ^ "(" ^ PlTerm.atomName (PlTerm.atoms st, a) ^ ")"
               | _ => nm
             end
         | _ => "other")
    | _ => "not_error"

  (* ---- 1. Incremental loadProcedures, remapping & hot-reload ---- *)

  fun testIncrementalLoadAndRemap () =
    let
      val prog1 = compileSwi "greet(hello).\nfiller_atoms(alpha, beta, gamma, delta).\n"
      val (vm, env) = makeLiveVm (prog1, true)
      val st = WamInterp.state vm

      (* Shift live atom & functor tables further and populate PlDb + flag state *)
      val _ = PlTerm.internAtom (PlTerm.atoms st, "extra_live_1")
      val _ = PlTerm.internAtom (PlTerm.atoms st, "extra_live_2")
      val _ = PlTerm.internAtom (PlTerm.atoms st, "extra_live_3")
      val notePi = pi ("user", "note", 1)
      val _ = PlDb.assertz ( #db env, st, notePi, str1 (st, "note", atomT (st, "keep_me")), PlTerm.Atom PlTerm.atomTrue)
      val () = PlBuiltins.setFlag (env, "unknown", atomT (st, "fail"))

      (* Initial greet(X) -> hello *)
      val g1 = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pi ("user", "greet", 1), [g1]) of
          WamInterp.Success [res] =>
            check ("initial greet -> hello", termToAtomName (st, res) = SOME "hello")
        | _ => Expect.fail "initial greet failed"

      (* Compile a separate unit with different atom/functor table indices:
         replaces greet/1, adds classify/2 (SwitchOnConst + SwitchOnStruct),
         and adds make_pt/3 (PutDict). *)
      val unit2 = compileSwi
        "greet(world).\n\
        \classify(zebra, animal).\n\
        \classify(oak, tree).\n\
        \classify(box(V), wrapped(V)).\n\
        \classify(pair(A, B), two(A, B)).\n\
        \make_pt(X, Y, pt{x:X, y:Y}).\n"

      val () = WamInterp.loadProcedures (vm, unit2)

      (* Verify hot-reload replaced greet/1 in place *)
      val g2 = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pi ("user", "greet", 1), [g2]) of
          WamInterp.Success [res] =>
            check ("hot-reloaded greet -> world", termToAtomName (st, res) = SOME "world")
        | _ => Expect.fail "reloaded greet failed"

      (* Verify SwitchOnConst & SwitchOnStruct & GetAtom & PutStr remapping *)
      val c1 = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pi ("user", "classify", 2), [atomT (st, "zebra"), c1]) of
          WamInterp.Success [_, res] =>
            check ("remapped SwitchOnConst zebra -> animal", termToAtomName (st, res) = SOME "animal")
        | _ => Expect.fail "classify(zebra, _) failed"

      val c2 = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pi ("user", "classify", 2), [str1 (st, "box", PlTerm.Int (z 77)), c2]) of
          WamInterp.Success [_, res] =>
            check ("remapped SwitchOnStruct box(77) -> wrapped(77)",
                   PlTerm.termEq (res, str1 (st, "wrapped", PlTerm.Int (z 77))))
        | _ => Expect.fail "classify(box(77), _) failed"

      val c3 = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pi ("user", "classify", 2), [str2 (st, "pair", atomT (st, "oak"), PlTerm.Int (z 3)), c3]) of
          WamInterp.Success [_, res] =>
            check ("remapped SwitchOnStruct pair(oak,3) -> two(oak,3)",
                   PlTerm.termEq (res, str2 (st, "two", atomT (st, "oak"), PlTerm.Int (z 3))))
        | _ => Expect.fail "classify(pair(oak,3), _) failed"

      (* Verify PutDict key atom remapping *)
      val dOut = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pi ("user", "make_pt", 3), [PlTerm.Int (z 10), PlTerm.Int (z 20), dOut]) of
          WamInterp.Success [_, _, dRes] =>
            let
              val xOut = PlTerm.freshVar st
              val yOut = PlTerm.freshVar st
              val r1 = PlBuiltins.dispatch (env, "get_dict", [atomT (st, "x"), dRes, xOut])
              val r2 = PlBuiltins.dispatch (env, "get_dict", [atomT (st, "y"), dRes, yOut])
            in
              check ("remapped PutDict x=10, y=20",
                     (case (r1, r2) of
                        (WamInterp.BuiltinOk _, WamInterp.BuiltinOk _) =>
                          termToInt xOut = SOME 10 andalso termToInt yOut = SOME 20
                      | _ => false))
            end
        | _ => Expect.fail "make_pt failed"

      (* Verify PlDb and flags were NOT disturbed by loadProcedures *)
      val snap = PlDb.snapshot (#db env, notePi, NONE)
      val () = check ("PlDb preserved across loadProcedures", List.length (#clauses snap) = 1)
      val () =
        check ("flag unknown=fail preserved across loadProcedures",
               case PlBuiltins.getFlag (env, "unknown") of
                 SOME t => termToAtomName (st, t) = SOME "fail"
               | NONE => false)

      (* Test hasProcedure, lookupProcedure, allProcedures, abolishProcedure, inferences *)
      val () = check ("hasProcedure classify/2", WamInterp.hasProcedure (vm, pi ("user", "classify", 2)))
      val () = check ("lookupProcedure SOME", Option.isSome (WamInterp.lookupProcedure (vm, pi ("user", "classify", 2))))
      val all1 = WamInterp.allProcedures vm
      val () =
        check ("allProcedures sorted deterministically",
               let
                 fun isSorted [] = true
                   | isSorted [_] = true
                   | isSorted (a :: b :: rest) = Wam.piCompare (a, b) <> GREATER andalso isSorted (b :: rest)
               in
                 isSorted all1 andalso List.exists (fn p => Wam.piEq (p, pi ("user", "classify", 2))) all1
               end)
      val () = WamInterp.abolishProcedure (vm, pi ("user", "classify", 2))
      val () = check ("abolishProcedure removes classify/2", not (WamInterp.hasProcedure (vm, pi ("user", "classify", 2))))
      val () = check ("lookupProcedure NONE after abolish", not (Option.isSome (WamInterp.lookupProcedure (vm, pi ("user", "classify", 2)))))

      (* Verify inferences counter *)
      val () = WamInterp.resetInferences vm
      val () = check ("resetInferences = 0", WamInterp.inferences vm = 0)
      val _ = WamInterp.runFirst (vm, pi ("user", "greet", 1), [PlTerm.freshVar st])
      val () = check ("inferences incremented >= 1", WamInterp.inferences vm >= 1)

      (* Verify loading attvar:'$run_attr_wakeup'/3 via loadProcedures enables in-place wakeup *)
      val wakePi = pi ("attvar", "$run_attr_wakeup", 3)
      val wakeUnit : Wam.program = {
        atoms = Vector.fromList ["[]", ".", ",", ";", "->", "!", "true", "fail", "false", "error",
                  ":", "{}", "user", ":-", "=", "attr", "woke_up"],
        functors = Vector.fromList [],
        procs = [{
          pi = wakePi,
          det = Wam.Semidet,
          shift_free = true,
          dynamic = false,
          arity = 3,
          nregs = 3,
          entry = 0,
          blocks = [{
            label = 0,
            instrs = [Wam.GetAtom (16, 2), Wam.Proceed]
          }]
        }],
        init = []
      }
      val () = WamInterp.loadProcedures (vm, wakeUnit)
      val () = check ("hasProcedure attvar:$run_attr_wakeup/3", WamInterp.hasProcedure (vm, wakePi))
      val () = WamInterp.abolishProcedure (vm, wakePi)
      val () = check ("abolished attvar:$run_attr_wakeup/3", not (WamInterp.hasProcedure (vm, wakePi)))
    in
      ()
    end

  (* ---- 2. Lazy runInteractive cursor, exact hasMore, choiceDepth & nested break ---- *)

  fun testInteractiveCursorAndBreak () =
    let
      val src =
        "det_p(42).\n\
        \cut_p(1) :- !.\n\
        \cut_p(2).\n\
        \a(1). a(2).\n\
        \b(x). b(y).\n\
        \ab(X, Y) :- a(X), b(Y).\n\
        \mem(X, [X|_]).\n\
        \mem(X, [_|T]) :- mem(X, T).\n"
      val prog = compileSwi src
      val (vm, _) = makeLiveVm (prog, true)
      val st = WamInterp.state vm

      (* Deterministic predicate: hasMore = false, choiceDepth = 0 *)
      val detSaw = ref NONE
      val resDet =
        WamInterp.runInteractive (vm, pi ("user", "det_p", 1), [PlTerm.freshVar st],
          fn {args, hasMore, choiceDepth} =>
            (detSaw := SOME (termToInt (List.hd args), hasMore, choiceDepth,
                             List.length (WamInterp.activeChoicepoints vm));
             WamInterp.SolStop))
      val () = check ("det_p InterDone", isInterDone resDet)
      val () = check ("det_p exact hasMore=false, depth=0", !detSaw = SOME (SOME 42, false, 0, 0))

      (* Cut clears choicepoint: hasMore = false, choiceDepth = 0 *)
      val cutSaw = ref NONE
      val resCut =
        WamInterp.runInteractive (vm, pi ("user", "cut_p", 1), [PlTerm.freshVar st],
          fn {args, hasMore, choiceDepth} =>
            (cutSaw := SOME (termToInt (List.hd args), hasMore, choiceDepth);
             WamInterp.SolStop))
      val () = check ("cut_p InterDone", isInterDone resCut)
      val () = check ("cut_p exact hasMore=false after cut", !cutSaw = SOME (SOME 1, false, 0))

      (* Nondeterministic ab(X, Y): 4 solutions with exact hasMore & choiceDepth *)
      val abLog : (int * string * bool * int) list ref = ref []
      val resAb =
        WamInterp.runInteractive (vm, pi ("user", "ab", 2), [PlTerm.freshVar st, PlTerm.freshVar st],
          fn {args, hasMore, choiceDepth} =>
            let
              val x = getOpt (termToInt (List.nth (args, 0)), ~1)
              val y = getOpt (termToAtomName (st, List.nth (args, 1)), "?")
            in
              abLog := (x, y, hasMore, choiceDepth) :: !abLog;
              if hasMore then WamInterp.SolRedo else WamInterp.SolStop
            end)
      val () = check ("ab InterDone on final deterministic sol", isInterDone resAb)
      val () =
        check ("ab exact (X, Y, hasMore, choiceDepth) trace",
               List.rev (!abLog) = [
                 (1, "x", true, 2),
                 (1, "y", true, 1),
                 (2, "x", true, 1),
                 (2, "y", false, 0)
               ])

      (* Early SolStop unwinds trail cleanly *)
      val vStop = PlTerm.freshVar st
      val resStop =
        WamInterp.runInteractive (vm, pi ("user", "a", 1), [vStop],
          fn {args, hasMore, ...} =>
            (check ("early stop sees live bound X=1", termToInt (List.hd args) = SOME 1 andalso hasMore);
             WamInterp.SolStop))
      val () = check ("early stop returns InterDone", isInterDone resStop)
      val () =
        check ("early stop unwound vStop back to unbound",
               case PlTerm.deref vStop of PlTerm.Var _ => true | _ => false)

      (* Exhaustion after SolRedo returns InterFailure *)
      val memSols : int list ref = ref []
      val lst = PlTerm.makeList [PlTerm.Int (z 10), PlTerm.Int (z 20)]
      val resMem =
        WamInterp.runInteractive (vm, pi ("user", "mem", 2), [PlTerm.freshVar st, lst],
          fn {args, ...} =>
            (memSols := getOpt (termToInt (List.hd args), ~1) :: !memSols;
             WamInterp.SolRedo))
      val () = check ("mem exhaustion returns InterFailure", isInterFailure resMem)
      val () = check ("mem collected [10, 20]", List.rev (!memSols) = [10, 20])

      (* Nested runInteractive (simulating break/0 while paused at a live choicepoint!) *)
      val outerSols : int list ref = ref []
      val innerSols : string list ref = ref []
      val resNested =
        WamInterp.runInteractive (vm, pi ("user", "a", 1), [PlTerm.freshVar st],
          fn {args, hasMore, ...} =>
            let
              val curA = getOpt (termToInt (List.hd args), ~1)
              val () = outerSols := curA :: !outerSols
              val () =
                if curA = 1 then
                  let
                    val rIn =
                      WamInterp.runInteractive (vm, pi ("user", "b", 1), [PlTerm.freshVar st],
                        fn {args = bArgs, hasMore = bMore, ...} =>
                          (innerSols := getOpt (termToAtomName (st, List.hd bArgs), "?") :: !innerSols;
                           if bMore then WamInterp.SolRedo else WamInterp.SolStop))
                  in
                    check ("nested break query succeeded", isInterDone rIn)
                  end
                else ()
            in
              if hasMore then WamInterp.SolRedo else WamInterp.SolStop
            end)
      val () = check ("outer query resumed cleanly after nested break",
                      isInterDone resNested
                      andalso List.rev (!outerSols) = [1, 2]
                      andalso List.rev (!innerSols) = ["x", "y"])

      (* SolTraceRedo enables debug_active and traces backtrack *)
      val traceEvents : WamInterp.debug_port list ref = ref []
      val () = WamInterp.setDebugActive (vm, false)
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, _, _) =>
        (traceEvents := port :: !traceEvents; WamInterp.DbgCreep)))
      val resTR =
        WamInterp.runInteractive (vm, pi ("user", "ab", 2), [PlTerm.freshVar st, PlTerm.freshVar st],
          fn {hasMore, ...} =>
            if not (WamInterp.isDebugActive vm) then WamInterp.SolTraceRedo
            else if hasMore then WamInterp.SolStop
            else WamInterp.SolStop)
      val () = check ("SolTraceRedo turned on debug_active", WamInterp.isDebugActive vm)
      val () = check ("SolTraceRedo returned InterDone", isInterDone resTR)
      val () = WamInterp.setDebugActive (vm, false)
      val () = WamInterp.setDebugHook (vm, NONE)
    in
      ()
    end

  (* ---- 3. Interrupt polling, IntContinue/IntAbort/IntTrace/IntExit, requestAbort/Exit ---- *)

  fun testInterruptAndAbort () =
    let
      val src =
        "spin(0) :- !.\n\
        \spin(N) :- N > 0, N1 is N - 1, spin(N1).\n\
        \bind_then_spin(X) :- X = bound_val, spin(500).\n"
      val prog = compileSwi src
      val (vm, _) = makeLiveVm (prog, true)
      val st = WamInterp.state vm

      (* IntContinue allows query to finish *)
      val intHits = ref 0
      val () = WamInterp.setInterruptHook (vm, SOME (fn () =>
        (intHits := !intHits + 1; WamInterp.IntContinue)))
      val () = WamInterp.requestInterrupt vm
      val rCont =
        WamInterp.runInteractive (vm, pi ("user", "spin", 1), [PlTerm.Int (z 5)],
          fn _ => WamInterp.SolStop)
      val () = check ("IntContinue completes with InterDone", isInterDone rCont andalso !intHits = 1)

      (* clearInterrupt prevents hook invocation *)
      val () = WamInterp.requestInterrupt vm
      val () = WamInterp.clearInterrupt vm
      val rClr =
        WamInterp.runInteractive (vm, pi ("user", "spin", 1), [PlTerm.Int (z 3)],
          fn _ => WamInterp.SolStop)
      val () = check ("clearInterrupt skipped hook", isInterDone rClr andalso !intHits = 1)

      (* IntAbort aborts execution and unwinds trail cleanly *)
      val vBind = PlTerm.freshVar st
      val () = WamInterp.setInterruptHook (vm, SOME (fn () => WamInterp.IntAbort))
      val () = WamInterp.requestInterrupt vm
      val rAbt =
        WamInterp.runInteractive (vm, pi ("user", "bind_then_spin", 1), [vBind],
          fn _ => WamInterp.SolStop)
      val () = check ("IntAbort returns InterAborted", isInterAborted rAbt)
      val () =
        check ("IntAbort unwound vBind to unbound",
               case PlTerm.deref vBind of PlTerm.Var _ => true | _ => false)

      (* IntExit returns InterExit 0 *)
      val () = WamInterp.setInterruptHook (vm, SOME (fn () => WamInterp.IntExit))
      val () = WamInterp.requestInterrupt vm
      val rExit =
        WamInterp.runInteractive (vm, pi ("user", "spin", 1), [PlTerm.Int (z 5)],
          fn _ => WamInterp.SolStop)
      val () = check ("IntExit returns InterExit 0", isInterExit 0 rExit)

      (* requestAbort & requestExit invoked synchronously from $repl_call *)
      val () = WamInterp.setInterruptHook (vm, NONE)
      val progRepl = compileSwi "do_abort :- '$repl_call'(abort, []).\ndo_exit :- '$repl_call'(exit, []).\n"
      val (vm2, env2) = makeLiveVm (progRepl, true)
      val () = PlBuiltins.setReplCallback (env2, SOME (fn (opNm, _) =>
        if opNm = "abort" then WamInterp.requestAbort vm2
        else if opNm = "exit" then WamInterp.requestExit (vm2, 7)
        else WamInterp.BuiltinFail))
      val rRa = WamInterp.runInteractive (vm2, pi ("user", "do_abort", 0), [], fn _ => WamInterp.SolStop)
      val rRe = WamInterp.runInteractive (vm2, pi ("user", "do_exit", 0), [], fn _ => WamInterp.SolStop)
      val () = check ("requestAbort via $repl_call -> InterAborted", isInterAborted rRa)
      val () = check ("requestExit(7) via $repl_call -> InterExit 7", isInterExit 7 rRe)
    in
      ()
    end

  (* ---- 4. Byrd 6-port debugger engine ---- *)

  fun portTag WamInterp.PortCall = "Call"
    | portTag WamInterp.PortExit = "Exit"
    | portTag WamInterp.PortRedo = "Redo"
    | portTag WamInterp.PortFail = "Fail"
    | portTag WamInterp.PortUnify = "Unify"
    | portTag WamInterp.PortException = "Exception"

  fun testByrd6PortDebugger () =
    let
      val src =
        "p(X) :- q(X).\n\
        \q(1).\n\
        \q(2).\n\
        \step_chain(X) :- helper(X), finish(X).\n\
        \helper(X) :- inner_h(X).\n\
        \inner_h(5).\n\
        \finish(5).\n\
        \outer_r(X) :- mid_r(X).\n\
        \mid_r(X) :- inner_r(X).\n\
        \inner_r(99).\n\
        \boom(X) :- (X = 1 -> throw(my_boom) ; true).\n\
        \safe_boom :- catch(boom(_), my_boom, true).\n"
      val prog = compileSwi src
      val (vm, _) = makeLiveVm (prog, true)
      val st = WamInterp.state vm

      (* A. Zero-overhead when debug_active = false *)
      val zeroHits = ref 0
      val () = WamInterp.setDebugHook (vm, SOME (fn _ => (zeroHits := !zeroHits + 1; WamInterp.DbgCreep)))
      val () = WamInterp.setDebugActive (vm, false)
      val _ = WamInterp.runInteractive (vm, pi ("user", "p", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)
      val () = check ("zero debugger calls when debug_active=false", !zeroHits = 0 andalso null (WamInterp.debugStack vm))

      (* B. Full 6-port sequence (Call/Unify/Exit/Redo/Fail) on p(X) :- q(X) *)
      val log : (string * string * int option) list ref = ref []
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, frame, _) =>
        (log := (portTag port, #name (#pi frame), #clauseIdx frame) :: !log;
         WamInterp.DbgCreep)))
      val () = WamInterp.setDebugActive (vm, true)
      val _ = WamInterp.runInteractive (vm, pi ("user", "p", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolRedo)
      val events = List.rev (!log)
      val () =
        check ("Byrd 6-port trace has Call, Unify(1), Exit, Redo, Unify(2), Fail",
               List.exists (fn (pt, nm, _) => pt = "Call" andalso nm = "p") events
               andalso List.exists (fn (pt, nm, ci) => pt = "Unify" andalso nm = "q" andalso ci = SOME 1) events
               andalso List.exists (fn (pt, nm, ci) => pt = "Unify" andalso nm = "q" andalso ci = SOME 2) events
               andalso List.exists (fn (pt, nm, _) => pt = "Exit" andalso nm = "q") events
               andalso List.exists (fn (pt, nm, _) => pt = "Redo" andalso nm = "q") events
               andalso List.exists (fn (pt, nm, _) => pt = "Fail" andalso nm = "p") events)
      val () =
        check ("No internal $ helpers emitted in trace",
               not (List.exists (fn (_, nm, _) => String.size nm > 0 andalso String.sub (nm, 0) = #"$") events))

      (* C. DbgSkip skips descendant inner_h while still stopping at helper's Exit *)
      val skipLog : (string * string) list ref = ref []
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, frame, _) =>
        let val nm = #name (#pi frame) in
          skipLog := (portTag port, nm) :: !skipLog;
          if port = WamInterp.PortCall andalso nm = "helper" then WamInterp.DbgSkip
          else WamInterp.DbgCreep
        end))
      val rSkip = WamInterp.runInteractive (vm, pi ("user", "step_chain", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)
      val skipEv = List.rev (!skipLog)
      val () = check ("DbgSkip query succeeds", isInterDone rSkip)
      val () = check ("DbgSkip suppressed inner_h", not (List.exists (fn (_, nm) => nm = "inner_h") skipEv))
      val () = check ("DbgSkip stopped at helper Exit and finish Call",
                      List.exists (fn (pt, nm) => pt = "Exit" andalso nm = "helper") skipEv
                      andalso List.exists (fn (pt, nm) => pt = "Call" andalso nm = "finish") skipEv)

      (* C2. DbgUp inside inner_h skips sibling finish until step_chain exits *)
      val upLog : (string * string) list ref = ref []
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, frame, _) =>
        let val nm = #name (#pi frame) in
          upLog := (portTag port, nm) :: !upLog;
          if port = WamInterp.PortCall andalso nm = "helper" then WamInterp.DbgUp
          else WamInterp.DbgCreep
        end))
      val rUp = WamInterp.runInteractive (vm, pi ("user", "step_chain", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)
      val upEv = List.rev (!upLog)
      val () = check ("DbgUp query succeeds", isInterDone rUp)
      val () = check ("DbgUp skipped finish and stopped at parent step_chain Exit",
                      not (List.exists (fn (_, nm) => nm = "finish") upEv)
                      andalso List.exists (fn (pt, nm) => pt = "Exit" andalso nm = "step_chain") upEv)

      (* D. DbgFail forces goal failure at PortCall *)
      val failSawFail = ref false
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, frame, _) =>
        if port = WamInterp.PortCall andalso #name (#pi frame) = "q" then WamInterp.DbgFail
        else (if port = WamInterp.PortFail andalso #name (#pi frame) = "q" then failSawFail := true else ();
              WamInterp.DbgCreep)))
      val rFail = WamInterp.runInteractive (vm, pi ("user", "p", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)
      val () = check ("DbgFail at Call forces failure and emits Fail", isInterFailure rFail andalso !failSawFail)

      (* E. DbgRetry NONE rewinds trail and re-executes current frame *)
      val retryDone = ref false
      val callCount = ref 0
      val secondCallWasUnbound = ref false
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, frame, _) =>
        if #name (#pi frame) = "inner_r" then
          (case port of
             WamInterp.PortCall =>
               (callCount := !callCount + 1;
                if !callCount = 2 then
                  (case PlTerm.strArg (#goal frame, 0) of
                     SOME a =>
                       (case PlTerm.deref a of
                          PlTerm.Var _ => secondCallWasUnbound := true
                        | _ => ())
                   | NONE => ())
                else ();
                WamInterp.DbgCreep)
           | WamInterp.PortExit =>
               if not (!retryDone) then (retryDone := true; WamInterp.DbgRetry NONE)
               else WamInterp.DbgCreep
           | _ => WamInterp.DbgCreep)
        else WamInterp.DbgCreep))
      val outR = ref NONE
      val rRetry =
        WamInterp.runInteractive (vm, pi ("user", "outer_r", 1), [PlTerm.freshVar st],
          fn {args, ...} => (outR := termToInt (List.hd args); WamInterp.SolStop))
      val () = check ("DbgRetry NONE re-executed inner_r with unwound unbound arg",
                      isInterDone rRetry
                      andalso !callCount = 2
                      andalso !secondCallWasUnbound
                      andalso !outR = SOME 99)

      (* F. DbgRetry (SOME ancestorInv) retries ancestor outer_r from inside inner_r *)
      val ancRetryDone = ref false
      val outerCalls = ref 0
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, frame, ancestors) =>
        let val nm = #name (#pi frame) in
          if port = WamInterp.PortCall andalso nm = "outer_r" then
            (outerCalls := !outerCalls + 1; WamInterp.DbgCreep)
          else if port = WamInterp.PortCall andalso nm = "inner_r" andalso not (!ancRetryDone) then
            (case List.find (fn f => #name (#pi f) = "outer_r") ancestors of
               SOME outF => (ancRetryDone := true; WamInterp.DbgRetry (SOME (#inv outF)))
             | NONE => WamInterp.DbgCreep)
          else WamInterp.DbgCreep
        end))
      val rAnc = WamInterp.runInteractive (vm, pi ("user", "outer_r", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)
      val () = check ("DbgRetry ancestor re-executed outer_r cleanly",
                      isInterDone rAnc andalso !outerCalls = 2)

      (* G. PortException fires with lastException recorded, and DbgRetry retries before throw *)
      val sawExPort = ref false
      val sawBall = ref NONE
      val exRetryDone = ref false
      val boomCalls = ref 0
      val () = WamInterp.setDebugHook (vm, SOME (fn (port, frame, _) =>
        let val nm = #name (#pi frame) in
          if port = WamInterp.PortCall andalso nm = "boom" then
            (boomCalls := !boomCalls + 1; WamInterp.DbgCreep)
          else if port = WamInterp.PortException then
            (sawExPort := true;
             sawBall := Option.mapPartial (fn b => termToAtomName (st, b)) (WamInterp.lastException vm);
             if not (!exRetryDone) then (exRetryDone := true; WamInterp.DbgRetry NONE)
             else WamInterp.DbgCreep)
          else WamInterp.DbgCreep
        end))
      val rEx = WamInterp.runInteractive (vm, pi ("user", "safe_boom", 0), [], fn _ => WamInterp.SolStop)
      val () = check ("PortException observed my_boom, retried boom once, and catch recovered",
                      isInterDone rEx andalso !sawExPort andalso !sawBall = SOME "my_boom" andalso !boomCalls = 2)

      (* H. DbgAbort, DbgNodebug, DbgExit *)
      val () = WamInterp.setDebugHook (vm, SOME (fn _ => WamInterp.DbgAbort))
      val () = check ("DbgAbort -> InterAborted",
                      isInterAborted (WamInterp.runInteractive (vm, pi ("user", "p", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)))

      val () = WamInterp.setDebugHook (vm, SOME (fn _ => WamInterp.DbgExit))
      val () = check ("DbgExit -> InterExit 0",
                      isInterExit 0 (WamInterp.runInteractive (vm, pi ("user", "p", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)))

      val ndCalls = ref 0
      val () = WamInterp.setDebugHook (vm, SOME (fn _ => (ndCalls := !ndCalls + 1; WamInterp.DbgNodebug)))
      val rNd = WamInterp.runInteractive (vm, pi ("user", "step_chain", 1), [PlTerm.freshVar st], fn _ => WamInterp.SolStop)
      val () = check ("DbgNodebug disables debug and finishes",
                      isInterDone rNd andalso not (WamInterp.isDebugActive vm) andalso !ndCalls = 1)
      val () = WamInterp.setDebugHook (vm, NONE)
    in
      ()
    end

  (* ---- 5. format/2,3, statistics/0,2, cwd, protocol/1, $repl_call/2, flags & ISO gating ---- *)

  fun testRuntimeBuiltinsAndFlags () =
    let
      val env = PlBuiltins.createSwiEnv ()
      val st = #term env
      val io = #io env
      fun call (nm, args) = PlBuiltins.dispatch (env, nm, args)
      fun isOk (WamInterp.BuiltinOk _) = true | isOk _ = false
      fun isFail WamInterp.BuiltinFail = true | isFail _ = false

      (* format/3 to atom/string and stream *)
      fun fmtAtom (fmt, args) =
        let val out = PlTerm.freshVar st in
          case call ("format", [str1 (st, "atom", out), atomT (st, fmt), PlTerm.makeList args]) of
            WamInterp.BuiltinOk _ => getOpt (termToAtomName (st, out), "<non-atom>")
          | _ => "<failed>"
        end

      val () = Expect.eq (fn s => s) ("format ~w ~q ~k ~a ~s", "hi 'A B' +(1,2) raw str",
        fn () => fmtAtom ("~w ~q ~k ~a ~s", [
          atomT (st, "hi"),
          atomT (st, "A B"),
          str2 (st, "+", PlTerm.Int (z 1), PlTerm.Int (z 2)),
          atomT (st, "raw"),
          PlTerm.String "str"
        ]))
      val () = Expect.eq (fn s => s) ("format ~d ~2d ~D ~2D", "42 123.45 0.05 1,234,567 -1,234.56",
        fn () => fmtAtom ("~d ~2d ~2d ~D ~2D", [
          PlTerm.Int (z 42),
          PlTerm.Int (z 12345),
          PlTerm.Int (z 5),
          PlTerm.Int (z 1234567),
          PlTerm.Int (z ~123456)
        ]))
      val () = Expect.eq (fn s => s) ("format ~2f ~16r ~16R ~2r ~i ~c ~~", "3.14 ff FF 1010 AAA ~",
        fn () => fmtAtom ("~2f ~16r ~16R ~2r ~i~3c ~~", [
          PlTerm.Float 3.14159,
          PlTerm.Int (z 255),
          PlTerm.Int (z 255),
          PlTerm.Int (z 10),
          atomT (st, "ignored"),
          PlTerm.Int (z 65)
        ]))
      val () = Expect.eq (fn s => s) ("format ~n ~N", "a\nb\n",
        fn () => fmtAtom ("a~n~Nb~N", []))
      val () = Expect.eq (fn s => s) ("format ~t ~| ~+ alignment", "k       v|     42|  hi  |0007",
        fn () => fmtAtom ("~w~t~8+~w|~t~w~17||~t~w~t~24||~`0t~d~29|", [
          atomT (st, "k"),
          atomT (st, "v"),
          PlTerm.Int (z 42),
          atomT (st, "hi"),
          PlTerm.Int (z 7)
        ]))
      val () = Expect.eq (fn s => s) ("format * width, ~3s, ~2e, ~2E, ~2g", "hel 1.25 1.50e+01 5.00e-02 1.50E+01 3.5",
        fn () => fmtAtom ("~*s ~*f ~2e ~2e ~2E ~2g", [
          PlTerm.Int (z 3), PlTerm.String "hello",
          PlTerm.Int (z 2), PlTerm.Float 1.25,
          PlTerm.Float 15.0,
          PlTerm.Float 0.05,
          PlTerm.Float 15.0,
          PlTerm.Float 3.5
        ]))

      (* portrayTerm + ~p + write_term([portray(true)]) *)
      val () = PlBuiltins.setPortrayCallback (env, SOME (fn t =>
        case PlTerm.deref t of
          PlTerm.Str1 (_, a1) => SOME ("<PORTRAYED:" ^ PlTerm.toString st a1 ^ ">")
        | _ => NONE))
      val () = Expect.eq (fn s => s) ("format ~p uses portrayCallback", "<PORTRAYED:7>",
        fn () => fmtAtom ("~p", [str1 (st, "box", PlTerm.Int (z 7))]))
      val sOut = PlIo.openStringOut (st, io, PlIo.defaultOpenOpts)
      val () =
        check ("write_term with portray(true) and spacing(next_argument)",
               isOk (call ("write_term", [
                 PlIo.streamTerm sOut,
                 str1 (st, "box", PlTerm.Int (z 9)),
                 PlTerm.makeList [
                   str1 (st, "portray", atomT (st, "true")),
                   str1 (st, "spacing", atomT (st, "next_argument"))
                 ]
               ])))
      val () = Expect.eq (fn s => s) ("write_term portrayed output", "<PORTRAYED:9>",
        fn () => PlIo.getStringOut (io, sOut))
      val () = PlBuiltins.setPortrayCallback (env, NONE)

      (* statistics/2 and statistics/0 *)
      val infCount = ref 1234
      val () = PlBuiltins.setStatsProvider (env, SOME (fn () => {inferences = !infCount}))
      fun statVal key =
        let val v = PlTerm.freshVar st in
          case call ("statistics", [atomT (st, key), v]) of
            WamInterp.BuiltinOk _ => SOME (PlTerm.deref v)
          | _ => NONE
        end
      val () = check ("statistics(inferences, 1234)",
                      case statVal "inferences" of SOME t => termToInt t = SOME 1234 | NONE => false)
      val () = check ("statistics(cputime, Float)",
                      case statVal "cputime" of SOME (PlTerm.Float r) => r >= 0.0 | _ => false)
      val () = check ("statistics(walltime, [T, D])",
                      case statVal "walltime" of SOME (PlTerm.List _) => true | _ => false)
      val () = check ("statistics(runtime, [T, D])",
                      case statVal "runtime" of SOME (PlTerm.List _) => true | _ => false)
      val () = check ("statistics(heapused, N)",
                      case Option.mapPartial termToInt (statVal "heapused") of SOME k => k >= 0 | NONE => false)
      val () = check ("statistics(globalused, N)",
                      case Option.mapPartial termToInt (statVal "globalused") of SOME k => k >= 0 | NONE => false)
      val () = check ("statistics(trailused, N)",
                      case Option.mapPartial termToInt (statVal "trailused") of SOME k => k >= 0 | NONE => false)
      val () = check ("statistics(clauses, N)",
                      case Option.mapPartial termToInt (statVal "clauses") of SOME k => k >= 0 | NONE => false)
      val () = check ("statistics(atoms, N > 0)",
                      case Option.mapPartial termToInt (statVal "atoms") of SOME k => k > 0 | NONE => false)
      val () = check ("statistics(functors, N)",
                      case Option.mapPartial termToInt (statVal "functors") of SOME k => k >= 0 | NONE => false)
      val () = check ("statistics(tables, N)",
                      case Option.mapPartial termToInt (statVal "tables") of SOME k => k >= 0 | NONE => false)
      val () = check ("statistics(gc, [C, R, M])",
                      case statVal "gc" of SOME (PlTerm.List _) => true | _ => false)
      val () = check ("statistics(unknown_key, _) fails",
                      isFail (call ("statistics", [atomT (st, "no_such_stat"), PlTerm.freshVar st])))

      val statOut = PlIo.openStringOut (st, io, PlIo.defaultOpenOpts)
      val prevOut = PlIo.currentOutput io
      val () = PlIo.setCurrentOutput (st, io, statOut)
      val () = check ("statistics/0 succeeds", isOk (call ("statistics", [])))
      val () = PlIo.setCurrentOutput (st, io, prevOut)
      val statTxt = PlIo.getStringOut (io, statOut)
      val () = check ("statistics/0 mentions inferences", String.isSubstring "1234 inferences" statTxt)

      (* working_directory/2, pwd/0, cd/1 *)
      val origDir = OS.FileSys.getDir ()
      val cwdVar = PlTerm.freshVar st
      val () = check ("working_directory(CWD, CWD)",
                      isOk (call ("working_directory", [cwdVar, cwdVar]))
                      andalso termToAtomName (st, cwdVar) = SOME origDir)
      val oldVar = PlTerm.freshVar st
      val () = check ("working_directory(Old, '/tmp')",
                      isOk (call ("working_directory", [oldVar, atomT (st, "/tmp")]))
                      andalso termToAtomName (st, oldVar) = SOME origDir)
      val () = check ("cd back to origDir", isOk (call ("cd", [atomT (st, origDir)])))
      val () = check ("dir restored", OS.FileSys.getDir () = origDir)
      val () =
        case call ("cd", [atomT (st, "/nonexistent_rprolog_dir_999999")]) of
          WamInterp.BuiltinThrow b =>
            Expect.eq (fn s => s) ("cd invalid dir error", "existence_error(directory)", fn () => errorKind (st, b))
        | _ => Expect.fail "expected existence_error for invalid cd"

      (* protocol/1, noprotocol/0, protocolWrite, stripAnsi *)
      val () = Expect.eq (fn s => s) ("stripAnsi CSI + OSC", "?- X = 1.\n",
        fn () => PlBuiltins.stripAnsi "\027]133;A\007\027[1;34m?- \027[0mX = 1.\n")
      val protoPath = "/tmp/rprolog_wam_session_proto_test.log"
      val () = check ("protocol/1 opens log", isOk (call ("protocol", [atomT (st, protoPath)])))
      val () = check ("isProtocolActive true", PlBuiltins.isProtocolActive env)
      val () = PlBuiltins.protocolWrite (env, "\027[32m?- \027[0mhello.\n")
      val () = check ("noprotocol/0 closes log", isOk (call ("noprotocol", [])))
      val () = check ("isProtocolActive false after noprotocol", not (PlBuiltins.isProtocolActive env))
      val protoRead =
        let
          val ins = TextIO.openIn protoPath
          val txt = TextIO.inputAll ins
          val () = TextIO.closeIn ins
          val () = OS.FileSys.remove protoPath handle _ => ()
        in
          txt
        end
      val () = Expect.eq (fn s => s) ("protocol file ANSI-stripped content", "?- hello.\n", fn () => protoRead)

      (* $repl_call/2 *)
      val () =
        case call ("$repl_call", [atomT (st, "ping"), PlTerm.Atom PlTerm.atomNil]) of
          WamInterp.BuiltinThrow b =>
            Expect.eq (fn s => s) ("$repl_call without callback throws existence_error",
              "existence_error(procedure)", fn () => errorKind (st, b))
        | _ => Expect.fail "expected existence_error without replCallback"
      val () = PlBuiltins.setReplCallback (env, SOME (fn (opNm, args) =>
        if opNm = "echo" then
          (case args of [a, b] => (ignore (PlTerm.unify st (a, b)); WamInterp.BuiltinOk NONE)
           | _ => WamInterp.BuiltinFail)
        else WamInterp.BuiltinFail))
      val echoOut = PlTerm.freshVar st
      val () = check ("$repl_call with callback succeeds",
                      isOk (call ("$repl_call", [atomT (st, "echo"), PlTerm.makeList [atomT (st, "pong"), echoOut]]))
                      andalso termToAtomName (st, echoOut) = SOME "pong")

      (* Top-level / debugger flags defaults & strict-ISO debug flag conformance *)
      fun getFlagAtom (e, nm) =
        case PlBuiltins.getFlag (e, nm) of
          SOME t => termToAtomName (#term e, t)
        | NONE => NONE
      val () = check ("toplevel_prompt default", getFlagAtom (env, "toplevel_prompt") = SOME "~m~d~l~! ?- ")
      val () = check ("toplevel_print_anon default", getFlagAtom (env, "toplevel_print_anon") = SOME "true")
      val () = check ("toplevel_print_factorized default", getFlagAtom (env, "toplevel_print_factorized") = SOME "false")
      val () = check ("toplevel_list_wfs_residual_program default", getFlagAtom (env, "toplevel_list_wfs_residual_program") = SOME "true")
      val () = check ("toplevel_bindings default", getFlagAtom (env, "toplevel_bindings") = SOME "true")
      val () = check ("rprolog_keys default", getFlagAtom (env, "rprolog_keys") = SOME "emacs")
      val () = check ("color_term default", getFlagAtom (env, "color_term") = SOME "true")
      val () = check ("toplevel_var_size default = 1000",
                      case PlBuiltins.getFlag (env, "toplevel_var_size") of
                        SOME t => termToInt t = SOME 1000
                      | NONE => false)
      val () = check ("answer_write_options default parses cleanly",
                      case PlBuiltins.getFlag (env, "answer_write_options") of
                        SOME opts => isOk (call ("write_term", [PlIo.streamTerm sOut, atomT (st, "ok"), opts]))
                      | NONE => false)
      val () = PlBuiltins.setFlag (env, "rprolog_keys", atomT (st, "vi"))
      val () = check ("rprolog_keys updated to vi", getFlagAtom (env, "rprolog_keys") = SOME "vi")

      (* Strict-ISO debug flag remains off/on and rejects bogus *)
      val isoEnv = PlBuiltins.createEnv ()
      val isoSt = #term isoEnv
      val () = check ("strict-ISO debug default off", getFlagAtom (isoEnv, "debug") = SOME "off")
      val () = PlBuiltins.setFlag (isoEnv, "debug", atomT (isoSt, "on"))
      val () = check ("strict-ISO debug set on", getFlagAtom (isoEnv, "debug") = SOME "on")
      val () =
        case PlBuiltins.dispatch (isoEnv, "set_prolog_flag", [atomT (isoSt, "debug"), atomT (isoSt, "bogus")]) of
          WamInterp.BuiltinThrow b =>
            Expect.eq (fn s => s) ("strict-ISO debug bogus throws domain_error",
              "domain_error(flag_value)", fn () => errorKind (isoSt, b))
        | _ => Expect.fail "expected domain_error for debug=bogus"

      (* Strict-ISO compile gating: format/2 is NOT a builtin under strictIsoExtFlags,
         whereas $format/2 and $repl_call/2 ARE, and format/2 IS under allExtFlags! *)
      val isoProg =
        PlCompile.compileSourceWithExt (PlCompile.defaultConfig, PlCompile.strictIsoExtFlags,
          "<iso>", "p :- format('hi', []).\nq(X) :- '$format'(atom(X), '~w', [42]).\n")
      fun procHasBuiltin (prog : Wam.program, piTarget : Wam.pi, bName : string) : bool =
        case Wam.findProc (prog, piTarget) of
          NONE => false
        | SOME pr =>
            List.exists (fn b =>
              List.exists (fn ins =>
                case ins of Wam.Builtin (nm, _, _) => nm = bName | _ => false) (#instrs b)) (#blocks pr)
      val () = check ("strict-ISO does NOT emit Builtin format for format/2",
                      not (procHasBuiltin (isoProg, pi ("user", "p", 0), "format")))
      val () = check ("strict-ISO DOES emit Builtin format for $format/3",
                      procHasBuiltin (isoProg, pi ("user", "q", 1), "format"))
      val swiProg = compileSwi "p(X) :- format(atom(X), '~d', [7]).\n"
      val () = check ("SWI mode DOES emit Builtin format for format/3",
                      procHasBuiltin (swiProg, pi ("user", "p", 1), "format"))
    in
      ()
    end

  val tests =
    Test.describe "prolog/wam_session" [
      Test.it "incremental-load-and-remap" testIncrementalLoadAndRemap,
      Test.it "interactive-cursor-and-break" testInteractiveCursorAndBreak,
      Test.it "interrupt-and-abort" testInterruptAndAbort,
      Test.it "byrd-6-port-debugger" testByrd6PortDebugger,
      Test.it "runtime-builtins-and-flags" testRuntimeBuiltinsAndFlags
    ]
end

structure WamSessionMain = Main (struct val name = "prolog/wam_session" val tests = WamSessionTest.tests end)
val () = WamSessionMain.main ()
