(* libraries: test/unit unicode language/prolog *)
(* Comprehensive unit tests for Milestone M9a: PlCompile (AST / resolved
   PlModule -> WAM-lite Wam.program, first-argument indexing, ISO cut levels,
   control constructs, dynamic predicates, determinism & shift-freedom
   analysis, and DirectCall vs pure CPS equivalence). *)
structure PlCompileTest =
struct
  structure S = PlSource
  structure A = PlAst
  structure P = PlParser
  structure M = PlModule
  structure W = Wam
  structure WT = WamText
  structure WL = WamLint
  structure WI = WamInterp
  structure C = PlCompile

  val check = Expect.that

  fun z n = IntInf.fromInt n

  (* ---- Mini ISO integer arithmetic & helper builtins for self-contained tests ---- *)

  fun mkError (st : PlTerm.state, errAtom : string, ctxAtom : string) : PlTerm.term =
    let
      val at = PlTerm.atoms st
      val ft = PlTerm.functors st
      val fidErr = PlTerm.internFunctor (ft, PlTerm.atomError, 2)
      val inner = PlTerm.Atom (PlTerm.internAtom (at, errAtom))
      val ctx = PlTerm.Atom (PlTerm.internAtom (at, ctxAtom))
    in
      PlTerm.Str2 (fidErr, inner, ctx)
    end

  fun evalArith (st : PlTerm.state, t : PlTerm.term) : IntInf.int option =
    let
      val at = PlTerm.atoms st
      val ft = PlTerm.functors st
      fun eval x =
        case PlTerm.deref x of
          PlTerm.Fix k => SOME (IntInf.fromInt k)
        | PlTerm.Int k => SOME k
        | other =>
            (case (PlTerm.strFunctor other, PlTerm.strArgs other) of
               (SOME fid, SOME args) =>
                 let
                   val (aid, ar) = PlTerm.functorInfo (ft, fid)
                   val nm = PlTerm.atomName (at, aid)
                 in
                   case (nm, ar) of
                     ("+", 2) => bin (args, IntInf.+)
                   | ("-", 2) => bin (args, IntInf.-)
                   | ("*", 2) => bin (args, IntInf.*)
                   | ("//", 2) => binNZ (args, IntInf.quot)
                   | ("div", 2) => binNZ (args, IntInf.div)
                   | ("mod", 2) => binNZ (args, IntInf.mod)
                   | ("rem", 2) => binNZ (args, IntInf.rem)
                   | ("-", 1) => Option.map IntInf.~ (eval (Vector.sub (args, 0)))
                   | ("+", 1) => eval (Vector.sub (args, 0))
                   | ("abs", 1) => Option.map IntInf.abs (eval (Vector.sub (args, 0)))
                   | _ => NONE
                 end
             | _ => NONE)
      and bin (args, f) =
        case (eval (Vector.sub (args, 0)), eval (Vector.sub (args, 1))) of
          (SOME a, SOME b) => SOME (f (a, b))
        | _ => NONE
      and binNZ (args, f) =
        case (eval (Vector.sub (args, 0)), eval (Vector.sub (args, 1))) of
          (SOME a, SOME b) => if b = z 0 then NONE else SOME (f (a, b))
        | _ => NONE
    in
      eval t
    end

  val arithBuiltins : (string * WI.builtin_fn) list =
    let
      fun cmp pred (st, args) =
        case args of
          [a, b] =>
            (case (evalArith (st, a), evalArith (st, b)) of
               (SOME x, SOME y) =>
                 if pred (x, y) then WI.BuiltinOk (SOME (PlTerm.Atom PlTerm.atomTrue))
                 else WI.BuiltinFail
             | _ => WI.BuiltinThrow (mkError (st, "evaluation_error", "arith")))
        | _ => WI.BuiltinFail
      fun doIs (st, args) =
        case args of
          [lhs, rhs] =>
            (case evalArith (st, rhs) of
               SOME v =>
                 (case PlTerm.unify st (lhs, PlTerm.fromIntInf v) of
                    PlTerm.UnifyOk => WI.BuiltinOk NONE
                  | PlTerm.UnifyFail => WI.BuiltinFail
                  | PlTerm.UnifyOccursError => WI.BuiltinThrow (mkError (st, "occurs", "is")))
             | NONE => WI.BuiltinThrow (mkError (st, "evaluation_error", "is")))
        | _ => WI.BuiltinFail
    in
      [("is", doIs),
       ("arith_eq", cmp (fn (x, y) => x = y)),
       ("arith_neq", cmp (fn (x, y) => x <> y)),
       ("arith_lt", cmp IntInf.<),
       ("arith_le", cmp IntInf.<=),
       ("arith_gt", cmp IntInf.>),
       ("arith_ge", cmp IntInf.>=)]
    end

  fun interpCfgWith extraBuiltins : WI.config = {
    steps = SOME 500000,
    occurs_check = PlTerm.OccursFalse,
    builtins = extraBuiltins @ arithBuiltins,
    wakeup = NONE,
    dynamic = NONE
  }

  val interpCfg : WI.config = interpCfgWith []

  (* ---- Verification helpers ---- *)

  fun lintAndRoundTrip (label : string, prog : W.program) : W.program =
    let
      val () = WL.check prog
      val txt1 = WT.show prog
      val prog2 = WT.parse txt1
      val txt2 = WT.show prog2
      val () = check (label ^ ": WamText round-trip exact", txt1 = txt2)
      val () = WL.check prog2
    in
      prog2
    end

  fun runQueryAll (cfg : C.config, src : string, goal : string, limit : int option)
      : W.program * string list list =
    let
      val qp = C.compileSourceWithQuery (cfg, "test.pl", src, goal)
      val prog = lintAndRoundTrip ("compile:" ^ goal, #program qp)
      val vm = WI.create (prog, interpCfg)
      val st = WI.state vm
      val args = List.map (fn _ => PlTerm.freshVar st) (#vars qp)
      val strs =
        case WI.runAll (vm, #queryPi qp, args, limit) of
          WI.Solutions sols =>
            List.map (fn sol => List.map (fn t => PlTerm.toString st t) sol) sols
        | WI.AllUncaught (ball, _) =>
            raise Fail ("unexpected uncaught ball: " ^ PlTerm.toString st ball)
        | WI.AllStepLimit _ =>
            raise Fail ("step limit exceeded for query: " ^ goal)
    in
      (prog, strs)
    end

  fun runQueryFirst (cfg : C.config, src : string, goal : string)
      : W.program * string list option =
    let
      val qp = C.compileSourceWithQuery (cfg, "test.pl", src, goal)
      val prog = lintAndRoundTrip ("first:" ^ goal, #program qp)
      val vm = WI.create (prog, interpCfg)
      val st = WI.state vm
      val args = List.map (fn _ => PlTerm.freshVar st) (#vars qp)
      val res =
        case WI.runFirst (vm, #queryPi qp, args) of
          WI.Success sol => SOME (List.map (fn t => PlTerm.toString st t) sol)
        | WI.Failure => NONE
        | WI.Uncaught ball => raise Fail ("unexpected uncaught ball: " ^ PlTerm.toString st ball)
        | WI.StepLimit => raise Fail ("step limit exceeded for query: " ^ goal)
    in
      (prog, res)
    end

  fun runQueryUncaught (cfg : C.config, src : string, goal : string) : string option =
    let
      val qp = C.compileSourceWithQuery (cfg, "test.pl", src, goal)
      val prog = lintAndRoundTrip ("uncaught:" ^ goal, #program qp)
      val vm = WI.create (prog, interpCfg)
      val st = WI.state vm
      val args = List.map (fn _ => PlTerm.freshVar st) (#vars qp)
    in
      case WI.runFirst (vm, #queryPi qp, args) of
        WI.Uncaught ball => SOME (PlTerm.toString st ball)
      | _ => NONE
    end

  fun procHasInstr (p : W.proc, pred : W.instr -> bool) : bool =
    List.exists (fn (b : W.block) => List.exists pred (#instrs b)) (#blocks p)

  fun progHasInstr (prog : W.program, pred : W.instr -> bool) : bool =
    List.exists (fn p => procHasInstr (p, pred)) (#procs prog)

  fun solsEq (a : string list list, b : string list list) : bool = a = b

  val cfgCps : C.config = {
    moduleConfig = #moduleConfig C.defaultConfig,
    enableIndexing = true,
    enableDirectCalls = false,
    enableSpans = true,
    expandDcg = true,
    expandTable = true,
    expandChr = true,
    unknown = C.UnknownError
  }

  val cfgNoIdx : C.config = {
    moduleConfig = #moduleConfig C.defaultConfig,
    enableIndexing = false,
    enableDirectCalls = true,
    enableSpans = true,
    expandDcg = true,
    expandTable = true,
    expandChr = true,
    unknown = C.UnknownError
  }

  val cfgNoSpan : C.config = {
    moduleConfig = #moduleConfig C.defaultConfig,
    enableIndexing = true,
    enableDirectCalls = true,
    enableSpans = false,
    expandDcg = true,
    expandTable = true,
    expandChr = true,
    unknown = C.UnknownError
  }

  fun checkAllModes (label : string, src : string, goal : string, expected : string list list) : unit =
    let
      val (_, sDir) = runQueryAll (C.defaultConfig, src, goal, NONE)
      val (_, sCps) = runQueryAll (cfgCps, src, goal, NONE)
      val (_, sNoIdx) = runQueryAll (cfgNoIdx, src, goal, NONE)
    in
      check (label ^ " (direct+idx)", solsEq (sDir, expected));
      check (label ^ " (cps == direct)", solsEq (sCps, expected));
      check (label ^ " (noIdx == direct)", solsEq (sNoIdx, expected))
    end

  (* ---- 1. append/3 (forward & backward) and nrev/2 ---- *)

  fun testAppendAndNrev () =
    let
      val src = String.concatWith "\n" [
        "append([], Ys, Ys).",
        "append([X|Xs], Ys, [X|Zs]) :- append(Xs, Ys, Zs).",
        "nrev([], []).",
        "nrev([X|Xs], R) :- nrev(Xs, T), append(T, [X], R)."
      ]
      val (prog, fwd) = runQueryAll (C.defaultConfig, src, "append([1, 2], [3, 4], R)", NONE)
      val () = check ("append forward", fwd = [["[1, 2, 3, 4]"]])
      val () = checkAllModes ("append backward", src, "append(A, B, [1, 2, 3])", [
        ["[]", "[1, 2, 3]"],
        ["[1]", "[2, 3]"],
        ["[1, 2]", "[3]"],
        ["[1, 2, 3]", "[]"]
      ])
      val () = checkAllModes ("nrev 6", src, "nrev([1, 2, 3, 4, 5, 6], R)", [["[6, 5, 4, 3, 2, 1]"]])
      val appProc = valOf (W.findProc (prog, {module = "user", name = "append", arity = 3}))
      val () = check ("append emits SwitchOnTerm",
                      procHasInstr (appProc, fn W.SwitchOnTerm _ => true | _ => false))
      val () = check ("append is Nondet (backward mode)", #det appProc = W.Nondet)
      val () = check ("append is shift_free", #shift_free appProc)
    in
      ()
    end

  (* ---- 2. queens(4) and queens(5) ---- *)

  fun testQueens () =
    let
      val src = String.concatWith "\n" [
        "range(M, N, []) :- M > N, !.",
        "range(M, N, [M|Ns]) :- M =< N, M1 is M + 1, range(M1, N, Ns).",
        "select(X, [X|Xs], Xs).",
        "select(X, [Y|Ys], [Y|Zs]) :- select(X, Ys, Zs).",
        "perm([], []).",
        "perm(Xs, [Y|Ys]) :- select(Y, Xs, Zs), perm(Zs, Ys).",
        "safe([]).",
        "safe([Q|Qs]) :- no_attack(Q, Qs, 1), safe(Qs).",
        "no_attack(_, [], _).",
        "no_attack(Q, [Q1|Qs], D) :-",
        "  Q1 - Q =\\= D,",
        "  Q - Q1 =\\= D,",
        "  D1 is D + 1,",
        "  no_attack(Q, Qs, D1).",
        "queens(N, Qs) :- range(1, N, Ns), perm(Ns, Qs), safe(Qs)."
      ]
      val () = checkAllModes ("queens(4)", src, "queens(4, Q)", [
        ["[2, 4, 1, 3]"],
        ["[3, 1, 4, 2]"]
      ])
      val (_, q5Dir) = runQueryAll (C.defaultConfig, src, "queens(5, Q)", NONE)
      val (_, q5Cps) = runQueryAll (cfgCps, src, "queens(5, Q)", NONE)
      val () = check ("queens(5) has exactly 10 solutions", List.length q5Dir = 10)
      val () = check ("queens(5) direct == cps", q5Dir = q5Cps)
    in
      ()
    end

  (* ---- 3. factorial with cut, determinism classification, DirectCall ---- *)

  fun testFactorialDeterminismAndDirectCall () =
    let
      val src = String.concatWith "\n" [
        "fact(0, 1) :- !.",
        "fact(N, F) :- N > 0, N1 is N - 1, fact(N1, F1), F is N * F1.",
        "max3(X, Y, X) :- X >= Y, !.",
        "max3(_, Y, Y).",
        "noop(_) :- true.",
        "dbl(X, Y) :- Y is X * 2.",
        "quad(X, Z) :- dbl(X, Y), dbl(Y, Z).",
        "always(1).",
        "always(_).",
        "member(X, [X|_]).",
        "member(X, [_|T]) :- member(X, T)."
      ]
      val () = checkAllModes ("fact(0)", src, "fact(0, F)", [["1"]])
      val () = checkAllModes ("fact(5)", src, "fact(5, F)", [["120"]])
      val () = checkAllModes ("fact(10)", src, "fact(10, F)", [["3628800"]])
      val () = checkAllModes ("max3(7, 3)", src, "max3(7, 3, M)", [["7"]])
      val () = checkAllModes ("max3(2, 9)", src, "max3(2, 9, M)", [["9"]])
      val () = checkAllModes ("quad(6)", src, "quad(6, R)", [["24"]])

      val progDir = lintAndRoundTrip ("det-direct", C.compileSource (C.defaultConfig, "det.pl", src))
      val progCps = lintAndRoundTrip ("det-cps", C.compileSource (cfgCps, "det.pl", src))

      fun detOf (prog, nm, ar) =
        #det (valOf (W.findProc (prog, {module = "user", name = nm, arity = ar})))
      fun sfOf (prog, nm, ar) =
        #shift_free (valOf (W.findProc (prog, {module = "user", name = nm, arity = ar})))

      val () = check ("noop/1 is Det", detOf (progDir, "noop", 1) = W.Det)
      val () = check ("dbl/2 is Semidet", detOf (progDir, "dbl", 2) = W.Semidet)
      val () = check ("quad/2 is Semidet", detOf (progDir, "quad", 2) = W.Semidet)
      val () = check ("fact/2 is Semidet", detOf (progDir, "fact", 2) = W.Semidet)
      val () = check ("max3/3 is Semidet", detOf (progDir, "max3", 3) = W.Semidet)
      val () = check ("always/1 is Multi", detOf (progDir, "always", 1) = W.Multi)
      val () = check ("member/2 is Nondet", detOf (progDir, "member", 2) = W.Nondet)
      val () = check ("all pure procs are shift_free",
                      sfOf (progDir, "noop", 1) andalso sfOf (progDir, "dbl", 2)
                      andalso sfOf (progDir, "quad", 2) andalso sfOf (progDir, "fact", 2))

      val quadDir = valOf (W.findProc (progDir, {module = "user", name = "quad", arity = 2}))
      val quadCps = valOf (W.findProc (progCps, {module = "user", name = "quad", arity = 2}))
      val () = check ("quad emits DirectCall when enabled",
                      procHasInstr (quadDir, fn W.DirectCall _ => true | _ => false))
      val () = check ("quad emits NO DirectCall when disabled",
                      not (procHasInstr (quadCps, fn W.DirectCall _ => true | _ => false)))
    in
      ()
    end

  (* ---- 4. Control constructs: -> ;, ->, ;, \+, once, repeat, =, \= ---- *)

  fun testControlConstructs () =
    let
      val src = String.concatWith "\n" [
        "a(1). a(2).",
        "b(10). b(20).",
        "ite_ok(X, R) :- (a(X) -> R = ok(X) ; R = no).",
        "ite_outer(X, R) :- a(X), (X = 1 -> R = one ; R = two).",
        "ite_fail_cond(R) :- (X = 1, fail -> R = bad(X) ; X = 2, R = good(X)).",
        "ite_no_else(X, R) :- (X = 1 -> R = yes).",
        "ite_chain(X, R) :- (X = 1 -> R = one ; X = 2 -> R = two ; R = other).",
        "disj_shared(R) :- (X = 1 ; X = 2 ; X = 3), R = v(X).",
        "neg_basic(R) :- \\+ (X = 1, fail), X = 2, R = X.",
        "neg_fail :- \\+ (X = 1).",
        "once_test(X, Y) :- a(X), once(b(Y)).",
        "neq_ok :- 1 \\= 2.",
        "neq_fail :- 1 \\= 1.",
        "neq_var :- X \\= 1.",
        "rep_test(ok) :- repeat.",
        "cyclic_eq :- X = f(X), X = f(f(X))."
      ]
      val () = checkAllModes ("ite commits first cond", src, "ite_ok(X, R)", [["1", "ok(1)"]])
      val () = checkAllModes ("ite preserves outer choice", src, "ite_outer(X, R)", [
        ["1", "one"],
        ["2", "two"]
      ])
      val () = checkAllModes ("ite unwinds failed cond", src, "ite_fail_cond(R)", [["good(2)"]])
      val () = checkAllModes ("ite without else succeeds", src, "ite_no_else(1, R)", [["yes"]])
      val () = checkAllModes ("ite without else fails", src, "ite_no_else(2, R)", [])
      val () = checkAllModes ("ite chain 1", src, "ite_chain(1, R)", [["one"]])
      val () = checkAllModes ("ite chain 2", src, "ite_chain(2, R)", [["two"]])
      val () = checkAllModes ("ite chain 3", src, "ite_chain(9, R)", [["other"]])
      val () = checkAllModes ("disj shared var", src, "disj_shared(R)", [
        ["v(1)"], ["v(2)"], ["v(3)"]
      ])
      val () = checkAllModes ("neg basic unwinds", src, "neg_basic(R)", [["2"]])
      val () = checkAllModes ("neg fails on unify", src, "neg_fail", [])
      val () = checkAllModes ("once cuts inner preserves outer", src, "once_test(X, Y)", [
        ["1", "10"],
        ["2", "10"]
      ])
      val () = checkAllModes ("neq ok", src, "neq_ok", [[]])
      val () = checkAllModes ("neq fail", src, "neq_fail", [])
      val () = checkAllModes ("neq var fails", src, "neq_var", [])
      val (_, reps) = runQueryAll (C.defaultConfig, src, "rep_test(X)", SOME 3)
      val () = check ("repeat generates 3 solutions", reps = [["ok"], ["ok"], ["ok"]])
      val () = checkAllModes ("cyclic rational tree =", src, "cyclic_eq", [[]])
    in
      ()
    end

  (* ---- 5. Exact ISO cut scoping: transparency vs opacity ---- *)

  fun testIsoCutScoping () =
    let
      val src = String.concatWith "\n" [
        "a(1). a(2).",
        "b(10). b(20).",
        "% Transparent cut through ;",
        "cut_or(X) :- (X = 1, ! ; X = 2).",
        "cut_or(3).",
        "% Transparent cut through -> Then",
        "cut_then(X) :- a(X), (true -> ! ; fail).",
        "cut_then(99).",
        "% Transparent cut through -> Else",
        "cut_else(X) :- a(X), (fail -> true ; !).",
        "cut_else(99).",
        "% Opaque cut inside -> Condition (must NOT cut Else!)",
        "cut_cond(X) :- ((X = 1 ; X = 2), !, fail -> X = 3 ; X = 4).",
        "% Opaque cut inside -> Condition (must NOT cut outer a(X)!)",
        "cut_cond_outer(X) :- a(X), ((b(Y), !, Y = 99) -> true ; true).",
        "% Nested transparent cut inside opaque -> Condition",
        "cut_nested_cond(R) :- ((a(_) ; b(_)), (true -> !, fail ; true) -> R = then_b ; R = else_b).",
        "% Opaque cut inside \\+",
        "cut_neg(X) :- a(X), \\+ ((b(_), !, fail)).",
        "% Opaque cut inside once/1",
        "cut_once(X) :- a(X), once((b(_), !)).",
        "% Opaque cut inside static call/1",
        "cut_call_static(X) :- a(X), call((b(_), !)).",
        "% Opaque cut inside dynamic call/1",
        "cut_call_dyn(X) :- a(X), G = (b(_), !), call(G).",
        "% Opaque cut inside catch Goal & Recovery",
        "cut_catch_goal(X) :- a(X), catch((b(_), !), _, fail).",
        "cut_catch_rec(X) :- a(X), catch(throw(e), e, (b(_), !))."
      ]
      val () = checkAllModes ("cut transparent in ;", src, "cut_or(X)", [["1"]])
      val () = checkAllModes ("cut transparent in -> Then", src, "cut_then(X)", [["1"]])
      val () = checkAllModes ("cut transparent in -> Else", src, "cut_else(X)", [["1"]])
      val () = checkAllModes ("cut opaque in -> Cond (keeps Else)", src, "cut_cond(X)", [["4"]])
      val () = checkAllModes ("cut opaque in -> Cond (keeps outer)", src, "cut_cond_outer(X)", [["1"], ["2"]])
      val () = checkAllModes ("nested cut inside opaque -> Cond", src, "cut_nested_cond(R)", [["else_b"]])
      val () = checkAllModes ("cut opaque in \\+", src, "cut_neg(X)", [["1"], ["2"]])
      val () = checkAllModes ("cut opaque in once", src, "cut_once(X)", [["1"], ["2"]])
      val () = checkAllModes ("cut opaque in static call/1", src, "cut_call_static(X)", [["1"], ["2"]])
      val () = checkAllModes ("cut opaque in dynamic call/1", src, "cut_call_dyn(X)", [["1"], ["2"]])
      val () = checkAllModes ("cut opaque in catch Goal", src, "cut_catch_goal(X)", [["1"], ["2"]])
      val () = checkAllModes ("cut opaque in catch Recovery", src, "cut_catch_rec(X)", [["1"], ["2"]])
    in
      ()
    end

  (* ---- 6. catch/3 and throw/1 ---- *)

  fun testCatchAndThrow () =
    let
      val src = String.concatWith "\n" [
        "c_basic(R) :- catch(throw(boom(42)), boom(E), R = E).",
        "c_rethrow(R) :- catch(catch(throw(outer(7)), inner(_), R = bad), outer(N), R = N).",
        "c_unwind(X) :- catch((X = 1, throw(e)), e, X = 2).",
        "c_bt(R) :- catch((R = 1 ; throw(err)), err, R = 2).",
        "c_rec_fail :- catch(throw(e), e, fail).",
        "c_uncaught :- throw(unhandled(9))."
      ]
      val () = checkAllModes ("catch basic", src, "c_basic(R)", [["42"]])
      val () = checkAllModes ("catch rethrow to outer", src, "c_rethrow(R)", [["7"]])
      val () = checkAllModes ("catch trail unwind", src, "c_unwind(X)", [["2"]])
      val () = checkAllModes ("catch backtrack then throw", src, "c_bt(R)", [["1"], ["2"]])
      val () = checkAllModes ("catch recovery failure does not rethrow", src, "c_rec_fail", [])
      val () = check ("uncaught throw", runQueryUncaught (C.defaultConfig, src, "c_uncaught") = SOME "unhandled(9)")
    in
      ()
    end

  (* ---- 7. reset/3, shift/1, call_continuation/1, and shift-freedom ---- *)

  fun testResetShiftAndShiftFreedom () =
    let
      val src = String.concatWith "\n" [
        "normal_reset(X, C) :- reset(X = 1, _, C).",
        "yield(V) :- shift(V).",
        "gen :- yield(1), yield(2), yield(3).",
        "collect(G, Xs) :- reset(G, V, C), collect_step(C, V, Xs).",
        "collect_step(0, _, []) :- !.",
        "collect_step(C, V, [V|Rest]) :- collect(call_continuation(C), Rest).",
        "collect_call(G, Xs) :- reset(G, V, C), collect_call_step(C, V, Xs).",
        "collect_call_step(0, _, []) :- !.",
        "collect_call_step(C, V, [V|Rest]) :- collect_call(call(C), Rest).",
        "pure_add(X, Y) :- Y is X + 1."
      ]
      val () = checkAllModes ("reset normal completion", src, "normal_reset(X, C)", [["1", "0"]])
      val () = checkAllModes ("reset/shift coroutine via call_continuation", src,
                              "collect(gen, Xs)", [["[1, 2, 3]"]])
      val () = checkAllModes ("reset/shift coroutine via call(Cont)", src,
                              "collect_call(gen, Xs)", [["[1, 2, 3]"]])

      val prog = lintAndRoundTrip ("shift-free", C.compileSource (C.defaultConfig, "delim.pl", src))
      fun sfOf (nm, ar) =
        #shift_free (valOf (W.findProc (prog, {module = "user", name = nm, arity = ar})))
      val () = check ("yield/1 is NOT shift_free", not (sfOf ("yield", 1)))
      val () = check ("gen/0 is NOT shift_free", not (sfOf ("gen", 0)))
      val () = check ("normal_reset/2 IS shift_free (delimited by Reset)", sfOf ("normal_reset", 2))
      val () = check ("pure_add/2 IS shift_free", sfOf ("pure_add", 2))
      val () = check ("no DirectCall targets non-shift-free proc",
                      not (progHasInstr (prog, fn W.DirectCall (pi, _, _) =>
                             not (#shift_free (valOf (W.findProc (prog, pi))))
                           | _ => false)))
    in
      ()
    end

  (* ---- 8. DCG rules (sentence --> np, vp) and pushback ---- *)

  fun testDcgAndPushback () =
    let
      val src = String.concatWith "\n" [
        "sentence --> np, vp.",
        "np --> det, noun.",
        "vp --> verb, np.",
        "det --> [the] ; [a].",
        "noun --> [cat] ; [dog].",
        "verb --> [saw].",
        "peek(X), [X] --> [X].",
        "peek_then_take(X, Y) --> peek(X), [Y].",
        "guarded(N) --> [N], { N > 0 }."
      ]
      val () = checkAllModes ("dcg parse valid sentence", src,
                              "sentence([the, cat, saw, a, dog], [])", [[]])
      val () = checkAllModes ("dcg reject invalid sentence", src,
                              "sentence([the, saw, cat], [])", [])
      val (_, allSent) = runQueryAll (C.defaultConfig, src, "sentence(S, [])", NONE)
      val () = check ("dcg generates 2*2*1*2*2 = 16 sentences", List.length allSent = 16)
      val () = checkAllModes ("dcg pushback peek keeps token", src,
                              "peek_then_take(X, Y, [hello], [])", [["hello", "hello"]])
      val () = checkAllModes ("dcg {Goal} guard succeeds", src, "guarded(5, [5], [])", [[]])
      val () = checkAllModes ("dcg {Goal} guard fails", src, "guarded(0, [0], [])", [])
    in
      ()
    end

  (* ---- 9. ISO 13211-2:2000 Modules & Quintus Modules ---- *)

  fun testIsoAndQuintusModules () =
    let
      (* ISO 13211-2:2000 *)
      val isoSrc = String.concatWith "\n" [
        ":- module(math).",
        ":- export([dbl/2]).",
        ":- end_module(math).",
        ":- module(app).",
        ":- import(math, [dbl/2]).",
        ":- export([quad/2]).",
        ":- end_module(app).",
        ":- body(math).",
        "dbl(X, Y) :- secret_add(X, X, Y).",
        "secret_add(A, B, C) :- C is A + B.",
        ":- end_body(math).",
        ":- body(app).",
        "quad(X, Z) :- dbl(X, Y), math:dbl(Y, Z).",
        ":- end_body(app).",
        ":- import(app, [quad/2]).",
        "run_quad(X, R) :- quad(X, R)."
      ]
      val () = checkAllModes ("ISO module user:run_quad(5)", isoSrc, "run_quad(5, R)", [["20"]])
      val () = checkAllModes ("ISO module app:quad(5)", isoSrc, "app:quad(5, R)", [["20"]])
      val () = checkAllModes ("ISO module math:dbl(21)", isoSrc, "math:dbl(21, R)", [["42"]])
      val encapBlocked =
        (ignore (C.compileSourceWithQuery (C.defaultConfig, "iso.pl", isoSrc, "math:secret_add(1, 2, R)"));
         false)
        handle M.ModuleError {kind, ...} => kind = "permission_error"
      val () = check ("ISO encapsulation rejects private math:secret_add/3", encapBlocked)

      (* Quintus / SWI modules *)
      val listModSrc = String.concatWith "\n" [
        ":- module(m_lists, [rev/2]).",
        "rev(Xs, Ys) :- rev_acc(Xs, [], Ys).",
        "rev_acc([], Acc, Acc).",
        "rev_acc([X|Xs], Acc, Ys) :- rev_acc(Xs, [X|Acc], Ys)."
      ]
      val mainSrc = String.concatWith "\n" [
        ":- use_module('m_lists.pl', [rev/2 as my_rev]).",
        "run_rev(Xs, Ys) :- my_rev(Xs, Ys)."
      ]
      val qModCfg : M.config = {
        mode = M.Quintus,
        parserState = P.swiState,
        libraryPaths = [],
        loadFile = fn path => if path = "m_lists.pl" then SOME listModSrc else NONE
      }
      val qCfg : C.config = {
        moduleConfig = qModCfg,
        enableIndexing = true,
        enableDirectCalls = true,
        enableSpans = true,
        expandDcg = true,
        expandTable = true,
        expandChr = true,
        unknown = C.UnknownError
      }
      val (_, qRes1) = runQueryAll (qCfg, mainSrc, "run_rev([1, 2, 3], R)", NONE)
      val (_, qRes2) = runQueryAll (qCfg, mainSrc, "m_lists:rev([a, b], R)", NONE)
      val () = check ("Quintus aliased import my_rev", qRes1 = [["[3, 2, 1]"]])
      val () = check ("Quintus qualified call m_lists:rev", qRes2 = [["[b, a]"]])
    in
      ()
    end

  (* ---- 10. First-argument indexing verification ---- *)

  fun testFirstArgIndexing () =
    let
      val src = String.concatWith "\n" [
        "color(red, 1).",
        "color(green, 2).",
        "color(blue, 3).",
        "digit(0, zero).",
        "digit(1, one).",
        "digit(2, two).",
        "expr(lit(N), N).",
        "expr(add(A, B), R) :- expr(A, VA), expr(B, VB), R is VA + VB.",
        "expr(neg(A), R) :- expr(A, VA), R is 0 - VA.",
        "mix(a, 1).",
        "mix(b, 2).",
        "mix(_, 3).",
        "mix(a, 4)."
      ]
      val prog = lintAndRoundTrip ("indexing", C.compileSource (C.defaultConfig, "idx.pl", src))
      val colorP = valOf (W.findProc (prog, {module = "user", name = "color", arity = 2}))
      val digitP = valOf (W.findProc (prog, {module = "user", name = "digit", arity = 2}))
      val exprP = valOf (W.findProc (prog, {module = "user", name = "expr", arity = 2}))

      val () = check ("color/2 emits SwitchOnTerm",
                      procHasInstr (colorP, fn W.SwitchOnTerm _ => true | _ => false))
      val () = check ("color/2 emits SwitchOnConst(atoms)",
                      procHasInstr (colorP, fn W.SwitchOnConst {atoms, ...} => List.length atoms = 3 | _ => false))
      val () = check ("digit/2 emits SwitchOnConst(ints)",
                      procHasInstr (digitP, fn W.SwitchOnConst {ints, ...} => List.length ints = 3 | _ => false))
      val () = check ("expr/2 emits SwitchOnStruct",
                      procHasInstr (exprP, fn W.SwitchOnStruct {table, ...} => List.length table = 3 | _ => false))

      val () = checkAllModes ("color(green)", src, "color(green, N)", [["2"]])
      val () = checkAllModes ("color(X) all", src, "color(X, N)", [["red", "1"], ["green", "2"], ["blue", "3"]])
      val () = checkAllModes ("digit(2)", src, "digit(2, W)", [["two"]])
      val () = checkAllModes ("expr eval", src, "expr(add(lit(10), neg(lit(3))), R)", [["7"]])
      val () = checkAllModes ("mix(a) preserves ISO clause order", src, "mix(a, R)", [["1"], ["3"], ["4"]])
      val () = checkAllModes ("mix(b) preserves ISO clause order", src, "mix(b, R)", [["2"], ["3"]])
      val () = checkAllModes ("mix(c) hits var clause", src, "mix(c, R)", [["3"]])
      val (_, mixAll) = runQueryAll (C.defaultConfig, src, "mix(_, R)", NONE)
      val (_, mixAllNoIdx) = runQueryAll (cfgNoIdx, src, "mix(_, R)", NONE)
      val () = check ("mix(_, R) yields [1, 2, 3, 4] in exact order",
                      mixAll = [["1"], ["2"], ["3"], ["4"]])
      val () = check ("mix(_, R) indexed == unindexed", mixAll = mixAllNoIdx)
      val (_, mixXR) = runQueryAll (C.defaultConfig, src, "mix(X, R)", NONE)
      val () = check ("mix(X, R) has 4 solutions with X = a, b, var, a",
                      case mixXR of
                        [["a", "1"], ["b", "2"], [v, "3"], ["a", "4"]] =>
                          String.size v > 0 andalso String.sub (v, 0) = #"_"
                      | _ => false)
    in
      ()
    end

  (* ---- 11. Dynamic predicates, initialization, query report, spans, unknown ---- *)

  fun testDynamicInitQueryReportSpansAndUnknown () =
    let
      val src = String.concatWith "\n" [
        ":- dynamic(item/2).",
        "item(a, 1).",
        "item(b, 2).",
        ":- initialization(init_done).",
        "init_done :- print_term(init_ok)."
      ]
      val prog = lintAndRoundTrip ("dyn-init", C.compileSource (C.defaultConfig, "dyn.pl", src))
      val itemP = valOf (W.findProc (prog, {module = "user", name = "item", arity = 2}))
      val () = check ("dynamic proc marked dynamic = true", #dynamic itemP)
      val () = check ("dynamic proc is shift_free = false", not (#shift_free itemP))
      val () = check ("dynamic proc is Nondet", #det itemP = W.Nondet)
      val () = check ("init list has dyn hook before user init",
                      List.length (#init prog) = 2
                      andalso String.isPrefix "$init_dyn_" (#name (List.nth (#init prog, 0)))
                      andalso #name (List.nth (#init prog, 1)) = "$init_0")

      (* Execute runInit with mock dynamic DB and verify static facts are asserted in order *)
      val events : string list ref = ref []
      val storedClauses : (PlTerm.term * PlTerm.term) list ref = ref []
      val mockBuiltins : (string * WI.builtin_fn) list = [
        ("$db_declare_prop", fn (st, args) =>
           case args of
             [piT, propT] =>
               (events := ("decl:" ^ PlTerm.toString st piT ^ ":" ^ PlTerm.toString st propT) :: !events;
                WI.BuiltinOk NONE)
           | _ => WI.BuiltinFail),
        ("assertz", fn (st, args) =>
           case args of
             [modT, clT] =>
               (events := ("assertz:" ^ PlTerm.toString st modT ^ ":" ^ PlTerm.toString st clT) :: !events;
                storedClauses := !storedClauses @ [(modT, PlTerm.copyTerm st clT)];
                WI.BuiltinOk NONE)
           | _ => WI.BuiltinFail),
        ("print_term", fn (st, args) =>
           case args of
             [t] =>
               (events := ("init:" ^ PlTerm.toString st t) :: !events;
                WI.BuiltinOk NONE)
           | _ => WI.BuiltinFail)
      ]
      val dynHook : WI.dynamic_hook =
        fn (st, _, callArgs, sk, fk) =>
          let
            fun tryClauses [] = fk ()
              | tryClauses ((_, clT) :: rest) =
                  let
                    val clCopy = PlTerm.copyTerm st clT
                    (* Unwrap M:head if present *)
                    val headT =
                      case PlTerm.strArgs clCopy of
                        SOME v => if Vector.length v = 2 then Vector.sub (v, 1) else clCopy
                      | NONE => clCopy
                    val headArgs =
                      case PlTerm.strArgs headT of
                        SOME v => List.tabulate (Vector.length v, fn i => Vector.sub (v, i))
                      | NONE => []
                    val mark = PlTerm.trailMark st
                    val _ = PlTerm.bumpCpGen st
                    fun nextFk () = (PlTerm.trailUndo st mark; tryClauses rest)
                    fun unifyAll ([], []) = true
                      | unifyAll (a :: xs, b :: ys) =
                          PlTerm.unify st (a, b) = PlTerm.UnifyOk andalso unifyAll (xs, ys)
                      | unifyAll _ = false
                  in
                    if unifyAll (callArgs, headArgs) then sk nextFk else nextFk ()
                  end
          in
            tryClauses (!storedClauses)
          end
      val vm = WI.create (prog, {
        steps = SOME 100000,
        occurs_check = PlTerm.OccursFalse,
        builtins = mockBuiltins @ arithBuiltins,
        wakeup = NONE,
        dynamic = SOME dynHook
      })
      val initRes = WI.runInit vm
      val () = check ("runInit succeeds", case initRes of WI.Success [] => true | _ => false)
      val evs = List.rev (!events)
      val () = check ("dyn init runs declare_prop, assertz(a,1), assertz(b,2), then user init",
                      List.length evs = 4
                      andalso List.nth (evs, 3) = "init:init_ok")
      val st = WI.state vm
      val kVar = PlTerm.freshVar st
      val vVar = PlTerm.freshVar st
      val dynRes =
        case WI.runAll (vm, {module = "user", name = "item", arity = 2}, [kVar, vVar], NONE) of
          WI.Solutions sols =>
            List.map (fn s => List.map (fn t => PlTerm.toString st t) s) sols
        | _ => []
      val () = check ("dynamic predicate returns asserted static clauses in order",
                      dynRes = [["a", "1"], ["b", "2"]])

      (* Test compileWithQueryReport *)
      val appSrc = "append([], Y, Y). append([X|Xs], Y, [X|Zs]) :- append(Xs, Y, Zs)."
      val resolved = M.resolveSource (#moduleConfig C.defaultConfig, "app.pl", appSrc)
      val qr = C.compileWithQueryReport (C.defaultConfig, resolved, "append(A, B, [1, 2])")
      val qrProg = lintAndRoundTrip ("query-report", #program qr)
      val reported : (string * string) list ref = ref []
      val qrVm = WI.create (qrProg, interpCfgWith [
        ("$report_binding", fn (st, args) =>
           case args of
             [nmT, valT] =>
               (reported := (PlTerm.toString st nmT, PlTerm.toString st valT) :: !reported;
                WI.BuiltinOk NONE)
           | _ => WI.BuiltinFail)
      ])
      val _ = WI.runAll (qrVm, #queryPi qr, [], NONE)
      val () = check ("compileWithQueryReport reports all 3 solutions (6 bindings)",
                      List.rev (!reported) = [
                        ("A", "[]"), ("B", "[1, 2]"),
                        ("A", "[1]"), ("B", "[2]"),
                        ("A", "[1, 2]"), ("B", "[]")
                      ])

      (* Test Span emission toggle *)
      val progSpans = C.compileSource (C.defaultConfig, "sp.pl", "foo(1) :- true.")
      val progNoSpans = C.compileSource (cfgNoSpan, "sp.pl", "foo(1) :- true.")
      val () = check ("Span emitted when enableSpans = true",
                      progHasInstr (progSpans, fn W.Span ("sp.pl", _, _) => true | _ => false))
      val () = check ("Span omitted when enableSpans = false",
                      not (progHasInstr (progNoSpans, fn W.Span _ => true | _ => false)))

      (* Test UnknownError vs UnknownFail *)
      val unkSrc = "go :- missing_pred(1)."
      val cfgUnkFail : C.config = {
        moduleConfig = #moduleConfig C.defaultConfig,
        enableIndexing = true,
        enableDirectCalls = true,
        enableSpans = true,
        expandDcg = true,
        expandTable = true,
        expandChr = true,
        unknown = C.UnknownFail
      }
      val () = check ("UnknownError throws existence_error",
                      Option.isSome (runQueryUncaught (C.defaultConfig, unkSrc, "go")))
      val (_, unkFailRes) = runQueryFirst (cfgUnkFail, unkSrc, "go")
      val () = check ("UnknownFail fails cleanly", unkFailRes = NONE)
    in
      ()
    end

  (* ---- 12. Table & CHR expansion compilation integration ---- *)

  fun testTableAndChrCompilation () =
    let
      val tblSrc = String.concatWith "\n" [
        ":- table fib/2.",
        "fib(0, 1).",
        "fib(1, 1).",
        "fib(N, F) :- N > 1, N1 is N - 1, N2 is N - 2, fib(N1, F1), fib(N2, F2), F is F1 + F2."
      ]
      val tblProg = lintAndRoundTrip ("table-compile", C.compileSource (C.swiConfig, "tbl.pl", tblSrc))
      val fibP = valOf (W.findProc (tblProg, {module = "user", name = "fib", arity = 2}))
      val () = check ("tabled fib/2 is NOT shift_free", not (#shift_free fibP))
      val () = check ("tabled worker $tabled_worker$fib/2 exists",
                      Option.isSome (W.findProc (tblProg, {module = "user", name = "$tabled_worker$fib", arity = 2})))

      val chrSrc = String.concatWith "\n" [
        ":- chr_constraint leq/2.",
        "reflexivity @ leq(X, X) <=> true.",
        "antisymmetry @ leq(X, Y), leq(Y, X) <=> X = Y."
      ]
      val chrProg = lintAndRoundTrip ("chr-compile", C.compileSource (C.swiConfig, "chr.pl", chrSrc))
      val () = check ("CHR compiles leq/2 into valid WAM-lite",
                      Option.isSome (W.findProc (chrProg, {module = "user", name = "leq", arity = 2})))
    in
      ()
    end

  fun testM8ModesMultiIndexAndUnboxed () =
    let
      val modeSrc = String.concatWith "\n" [
        "app([], L, L) :- !.",
        "app([H|T], L, [H|R]) :- app(T, L, R).",
        "nrev([], []) :- !.",
        "nrev([H|T], R) :- nrev(T, R1), app(R1, [H], R).",
        "tak(X, Y, Z, A) :- X =< Y, !, A = Z.",
        "tak(X, Y, Z, A) :- X1 is X - 1, tak(X1, Y, Z, A1), Y1 is Y - 1, tak(Y1, Z, X, A2), Z1 is Z - 1, tak(Z1, X, Y, A3), tak(A1, A2, A3, A)."
      ]
      val prog = lintAndRoundTrip ("m8-modes", C.compileSource (C.defaultConfig, "modes.pl", modeSrc))
      val modes = C.inferModes prog
      fun findModes name ar =
        List.find (fn pm => #name (#pi pm) = name andalso #arity (#pi pm) = ar) modes
      val () = check ("inferModes app/3 = [In, In, Out]",
                      case findModes "app" 3 of
                        SOME {args = [C.ModeIn, C.ModeIn, C.ModeOut], ...} => true
                      | _ => false)
      val () = check ("inferModes nrev/2 = [In, Out]",
                      case findModes "nrev" 2 of
                        SOME {args = [C.ModeIn, C.ModeOut], ...} => true
                      | _ => false)
      val () = check ("inferModes tak/4 = [In, In, In, Out]",
                      case findModes "tak" 4 of
                        SOME {args = [C.ModeIn, C.ModeIn, C.ModeIn, C.ModeOut], ...} => true
                      | _ => false)

      (* Bound/already-instantiated output soundness *)
      val boundSrc = modeSrc ^ "\n" ^ String.concatWith "\n" [
        "ok_app_bound :- app([1, 2], [3], [1, 2, 3]).",
        "bad_app_bound :- app([1, 2], [3], [1, 9, 3]).",
        "ok_tak_bound :- tak(6, 4, 2, 3).",
        "bad_tak_bound :- tak(6, 4, 2, 99)."
      ]
      val (_, resOkA) = runQueryFirst (C.defaultConfig, boundSrc, "ok_app_bound")
      val (_, resBadA) = runQueryFirst (C.defaultConfig, boundSrc, "bad_app_bound")
      val (_, resOkT) = runQueryFirst (C.defaultConfig, boundSrc, "ok_tak_bound")
      val (_, resBadT) = runQueryFirst (C.defaultConfig, boundSrc, "bad_tak_bound")
      val () = check ("bound output app/3 succeeds on match", Option.isSome resOkA)
      val () = check ("bound output app/3 fails on mismatch", resBadA = NONE)
      val () = check ("bound output tak/4 succeeds on match", Option.isSome resOkT)
      val () = check ("bound output tak/4 fails on mismatch", resBadT = NONE)

      (* Multi-arg and nested-compound indexing preserving ISO order & cuts *)
      val idxSrc = String.concatWith "\n" [
        "p(_, a, 1).",
        "p(_, b, 2).",
        "p(_, c, 3).",
        "q(f(a), 10).",
        "q(f(b), 20).",
        "q(f(c), 30).",
        "cut_q(f(a), X) :- !, X = 100.",
        "cut_q(f(b), 200).",
        "go_p1(X) :- p(zz, b, X).",
        "go_p2(X) :- p(zz, _, X).",
        "go_q(X) :- q(f(b), X).",
        "go_cut(X) :- cut_q(f(a), X)."
      ]
      val idxProg = lintAndRoundTrip ("m8-multi-idx", C.compileSource (C.defaultConfig, "idx.pl", idxSrc))
      val pProc = valOf (W.findProc (idxProg, {module = "user", name = "p", arity = 3}))
      val () = check ("multi-arg p/3 switches on reg 1",
                      List.exists (fn (b : W.block) =>
                        List.exists (fn W.SwitchOnTerm {arg = 1, ...} => true
                                      | W.SwitchOnConst {arg = 1, ...} => true
                                      | _ => false) (#instrs b)) (#blocks pProc))
      val (_, rp1) = runQueryFirst (C.defaultConfig, idxSrc, "go_p1(X)")
      val (_, rq1) = runQueryFirst (C.defaultConfig, idxSrc, "go_q(X)")
      val (_, rc1) = runQueryFirst (C.defaultConfig, idxSrc, "go_cut(X)")
      val () = check ("multi-arg p(zz, b, X) = 2",
                      case rp1 of SOME ["2"] => true | _ => false)
      val () = check ("nested q(f(b), X) = 20",
                      case rq1 of SOME ["20"] => true | _ => false)
      val () = check ("cut_q(f(a), X) = 100",
                      case rc1 of SOME ["100"] => true | _ => false)
    in
      ()
    end

  val tests =
    Test.describe "prolog/compile" [
      Test.it "append-and-nrev" testAppendAndNrev,
      Test.it "queens-4-and-5" testQueens,
      Test.it "factorial-determinism-and-direct-call" testFactorialDeterminismAndDirectCall,
      Test.it "control-constructs" testControlConstructs,
      Test.it "iso-cut-scoping" testIsoCutScoping,
      Test.it "catch-and-throw" testCatchAndThrow,
      Test.it "reset-shift-and-shift-freedom" testResetShiftAndShiftFreedom,
      Test.it "dcg-and-pushback" testDcgAndPushback,
      Test.it "iso-and-quintus-modules" testIsoAndQuintusModules,
      Test.it "first-arg-indexing" testFirstArgIndexing,
      Test.it "dynamic-init-query-report-spans-unknown" testDynamicInitQueryReportSpansAndUnknown,
      Test.it "table-and-chr-compilation" testTableAndChrCompilation,
      Test.it "m8-modes-multi-index-and-unboxed" testM8ModesMultiIndexAndUnboxed
    ]
end

structure PlCompileMain =
  Main (struct val name = "prolog/compile" val tests = PlCompileTest.tests end)
val () = PlCompileMain.main ()
