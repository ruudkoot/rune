(* libraries: test/unit language/prolog *)
(* Unit tests for Milestone M7: PlTerm, Wam, WamText, WamLint, and WamInterp
   (docs/plans/language/prolog.md). *)
structure WamTest =
struct
  val check = Expect.that

  fun z n = IntInf.fromInt n

  fun pi (m, n, a) : Wam.pi = {module = m, name = n, arity = a}

  fun listToInts (t : PlTerm.term) : int list option =
    case PlTerm.deref t of
      PlTerm.Atom a => if a = PlTerm.atomNil then SOME [] else NONE
    | PlTerm.List (h, tl) =>
        (case (PlTerm.deref h, listToInts tl) of
           (PlTerm.Fix k, SOME rest) => SOME (k :: rest)
         | (PlTerm.Int k, SOME rest) => SOME (IntInf.toInt k :: rest)
         | _ => NONE)
    | _ => NONE

  fun intsToTerm (xs : int list) : PlTerm.term =
    PlTerm.makeList (List.map (fn n => PlTerm.Int (z n)) xs)

  fun lintRoundTrip (prog : Wam.program) : Wam.program =
    let
      val () = WamLint.check prog
      val txt1 = WamText.show prog
      val prog2 = WamText.parse txt1
      val txt2 = WamText.show prog2
      val () = check ("WamText round-trip exact", txt1 = txt2)
      val () = WamLint.check prog2
    in
      prog2
    end

  (* ---- 1. PlTerm tests ---- *)

  fun testTables () =
    let
      val at = PlTerm.newAtomTable ()
      val ft = PlTerm.newFunctorTable ()
      val () = check ("atom 0 is []", PlTerm.atomName (at, PlTerm.atomNil) = "[]")
      val () = check ("atom 1 is .", PlTerm.atomName (at, PlTerm.atomCons) = ".")
      val () = check ("atom 5 is !", PlTerm.atomName (at, PlTerm.atomCut) = "!")
      val () = check ("atom 6 is true", PlTerm.atomName (at, PlTerm.atomTrue) = "true")
      val () = check ("atom 12 is user", PlTerm.atomName (at, PlTerm.atomUser) = "user")
      val aFoo = PlTerm.internAtom (at, "foo")
      val aBar = PlTerm.internAtom (at, "bar")
      val aFoo2 = PlTerm.internAtom (at, "foo")
      val () = check ("internAtom idempotent", aFoo = aFoo2 andalso aFoo <> aBar)
      val () = check ("lookupAtom finds foo", PlTerm.lookupAtom (at, "foo") = SOME aFoo)
      val () = check ("lookupAtom missing", PlTerm.lookupAtom (at, "nope") = NONE)
      val vec = PlTerm.atomTableToVector at
      val at2 = PlTerm.atomTableFromVector vec
      val () = check ("atom vector round-trip", PlTerm.atomName (at2, aBar) = "bar")
      val f1 = PlTerm.internFunctor (ft, aFoo, 2)
      val f2 = PlTerm.internFunctor (ft, aFoo, 3)
      val f1b = PlTerm.internFunctor (ft, aFoo, 2)
      val () = check ("internFunctor idempotent", f1 = f1b andalso f1 <> f2)
      val () = check ("functorInfo", PlTerm.functorInfo (ft, f1) = (aFoo, 2))
      val fvec = PlTerm.functorTableToVector ft
      val ft2 = PlTerm.functorTableFromVector fvec
      val () = check ("functor vector round-trip", PlTerm.functorInfo (ft2, f2) = (aFoo, 3))
    in
      ()
    end

  fun testTrailAndForwardSlice () =
    let
      val st = PlTerm.newState ()
      (* Conditional trailing: var created at cp_gen = 0, bound at cp_gen = 0 -> not trailed *)
      val v0 = PlTerm.freshVar st
      val m0 = PlTerm.trailMark st
      val () = check ("unify v0 = 1", PlTerm.unify st (v0, PlTerm.Int (z 1)) = PlTerm.UnifyOk)
      val () = check ("conditional trail skipped at same gen", PlTerm.trailMark st = m0)

      (* Now create var, bump cp_gen, bind -> trailed and undone *)
      val v1 = PlTerm.freshVar st
      val m1 = PlTerm.trailMark st
      val _ = PlTerm.bumpCpGen st
      val () = check ("unify v1 = 2", PlTerm.unify st (v1, PlTerm.Int (z 2)) = PlTerm.UnifyOk)
      val () = check ("trailed when vgen < cp_gen", PlTerm.trailMark st > m1)
      val () = PlTerm.trailUndo st m1
      val () =
        check ("v1 restored unbound",
          case PlTerm.deref v1 of PlTerm.Var _ => true | _ => false)

      (* Partial unification failure rolls back even at same cp_gen *)
      val v2 = PlTerm.freshVar st
      val aA = PlTerm.internAtom (PlTerm.atoms st, "a")
      val aB = PlTerm.internAtom (PlTerm.atoms st, "b")
      val fPair = PlTerm.internFunctor (PlTerm.functors st, PlTerm.internAtom (PlTerm.atoms st, "p"), 2)
      val t1 = PlTerm.Str (fPair, Vector.fromList [v2, PlTerm.Atom aA])
      val t2 = PlTerm.Str (fPair, Vector.fromList [PlTerm.Int (z 99), PlTerm.Atom aB])
      val () = check ("partial unify fails", PlTerm.unify st (t1, t2) = PlTerm.UnifyFail)
      val () =
        check ("v2 rolled back on partial unify fail",
          case PlTerm.deref v2 of PlTerm.Var _ => true | _ => false)

      (* Forward trail slice & replay inside prompt_depth > 0 *)
      val () = PlTerm.enterPrompt st
      val v3 = PlTerm.freshVar st
      val v4 = PlTerm.freshVar st
      val mp = PlTerm.trailMark st
      val () = check ("bind v3 inside prompt", PlTerm.unify st (v3, PlTerm.Int (z 77)) = PlTerm.UnifyOk)
      val () = check ("bind v4 inside prompt", PlTerm.unify st (v4, PlTerm.Int (z 88)) = PlTerm.UnifyOk)
      val slice = PlTerm.trailSlice st mp
      val () = PlTerm.leavePrompt st
      val () = PlTerm.trailUndo st mp
      val () =
        check ("v3 unbound after undo",
          case PlTerm.deref v3 of PlTerm.Var _ => true | _ => false)
      val mReplay = PlTerm.trailMark st
      val () = PlTerm.trailReplay st slice
      val () = check ("v3 restored by trailReplay", PlTerm.termEq (v3, PlTerm.Int (z 77)))
      val () = check ("v4 restored by trailReplay", PlTerm.termEq (v4, PlTerm.Int (z 88)))
      val () = PlTerm.trailUndo st mReplay
      val () =
        check ("v3 unbound after undoing replay",
          case PlTerm.deref v3 of PlTerm.Var _ => true | _ => false)
    in
      ()
    end

  fun testCyclicUnificationAndOccurs () =
    let
      val st = PlTerm.newState ()
      val f1 = PlTerm.internFunctor (PlTerm.functors st, PlTerm.internAtom (PlTerm.atoms st, "f"), 1)
      val f2 = PlTerm.internFunctor (PlTerm.functors st, PlTerm.internAtom (PlTerm.atoms st, "f"), 2)
      val g1 = PlTerm.internFunctor (PlTerm.functors st, PlTerm.internAtom (PlTerm.atoms st, "g"), 1)
      val h1 = PlTerm.internFunctor (PlTerm.functors st, PlTerm.internAtom (PlTerm.atoms st, "h"), 1)
      val aA = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, "a"))
      val aB = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, "b"))
      fun F x = PlTerm.Str (f1, Vector.fromList [x])
      fun F2 (x, y) = PlTerm.Str (f2, Vector.fromList [x, y])
      fun G x = PlTerm.Str (g1, Vector.fromList [x])
      fun H x = PlTerm.Str (h1, Vector.fromList [x])

      (* X = f(X), Y = f(f(Y)), X = Y *)
      val x = PlTerm.freshVar st
      val y = PlTerm.freshVar st
      val () = check ("X = f(X)", PlTerm.unify st (x, F x) = PlTerm.UnifyOk)
      val () = check ("Y = f(f(Y))", PlTerm.unify st (y, F (F y)) = PlTerm.UnifyOk)
      val () = check ("acyclicTerm false on X", not (PlTerm.acyclicTerm x))
      val () = check ("ground true on cyclic X", PlTerm.ground x)
      val () = check ("termVariables empty on cyclic ground X", List.null (PlTerm.termVariables x))
      val () = check ("termEq (X, Y)", PlTerm.termEq (x, y))
      val () = check ("termCompare (X, Y) = EQUAL", PlTerm.termCompare st (x, y) = EQUAL)
      val () = check ("unify (X, Y) succeeds", PlTerm.unify st (x, y) = PlTerm.UnifyOk)

      (* Coprime cycle periods: A = f(f(A)), B = f(f(f(B))), A = B *)
      val a = PlTerm.freshVar st
      val b = PlTerm.freshVar st
      val () = check ("A = f(f(A))", PlTerm.unify st (a, F (F a)) = PlTerm.UnifyOk)
      val () = check ("B = f(f(f(B)))", PlTerm.unify st (b, F (F (F b))) = PlTerm.UnifyOk)
      val () = check ("coprime unify (A, B)", PlTerm.unify st (a, b) = PlTerm.UnifyOk)
      val () = check ("coprime termEq (A, B)", PlTerm.termEq (a, b))

      (* Cyclic unification binding embedded unbound variables *)
      val c1 = PlTerm.freshVar st
      val c2 = PlTerm.freshVar st
      val z1 = PlTerm.freshVar st
      val w1 = PlTerm.freshVar st
      val () = check ("c1 = f(z1, c1)", PlTerm.unify st (c1, F2 (z1, c1)) = PlTerm.UnifyOk)
      val () = check ("c2 = f(42, f(w1, c2))",
                      PlTerm.unify st (c2, F2 (PlTerm.Int (z 42), F2 (w1, c2))) = PlTerm.UnifyOk)
      val () = check ("unify cyclic with vars", PlTerm.unify st (c1, c2) = PlTerm.UnifyOk)
      val () = check ("z1 bound to 42", PlTerm.termEq (z1, PlTerm.Int (z 42)))
      val () = check ("w1 bound to 42", PlTerm.termEq (w1, PlTerm.Int (z 42)))

      (* Mismatched cyclic terms fail cleanly and compare consistently *)
      val m1 = PlTerm.freshVar st
      val m2 = PlTerm.freshVar st
      val () = check ("m1 = f(m1, a)", PlTerm.unify st (m1, F2 (m1, aA)) = PlTerm.UnifyOk)
      val () = check ("m2 = f(m2, b)", PlTerm.unify st (m2, F2 (m2, aB)) = PlTerm.UnifyOk)
      val () = check ("mismatched cycles fail unify", PlTerm.unify st (m1, m2) = PlTerm.UnifyFail)
      val () = check ("cyclic compare LESS", PlTerm.termCompare st (m1, m2) = LESS)
      val () = check ("cyclic compare GREATER", PlTerm.termCompare st (m2, m1) = GREATER)

      (* Mutual cycle under OccursFalse, OccursTrue, OccursError *)
      val u1 = PlTerm.freshVar st
      val u2 = PlTerm.freshVar st
      val () = check ("unifyWithOccursCheck rejects X = f(X)",
                      PlTerm.unifyWithOccursCheck st (u1, F u1) = PlTerm.UnifyFail)
      val () = check ("unifyWithOccursCheck rejects mutual cycle",
                      PlTerm.unifyWithOccursCheck st (F2 (u1, u2), F2 (G u2, H u1)) = PlTerm.UnifyFail)
      val () =
        check ("u1 still unbound after mutual occurs fail",
          case PlTerm.deref u1 of PlTerm.Var _ => true | _ => false)
      val () = PlTerm.setOccursCheck (st, PlTerm.OccursError)
      val () = check ("OccursError raises UnifyOccursError",
                      PlTerm.unify st (u1, F u1) = PlTerm.UnifyOccursError)
      val () = PlTerm.setOccursCheck (st, PlTerm.OccursFalse)
      val () = check ("mutual cycle ok under OccursFalse",
                      PlTerm.unify st (F2 (u1, u2), F2 (G u2, H u1)) = PlTerm.UnifyOk)
      val () = check ("mutual cycle is not acyclic", not (PlTerm.acyclicTerm u1))

      (* copyTerm preserves sharing and cycles *)
      val xCopy = PlTerm.copyTerm st x
      val () = check ("copyTerm cyclic preserves structure", PlTerm.termEq (x, xCopy))
      val () = check ("copyTerm cyclic is cyclic", not (PlTerm.acyclicTerm xCopy))
      val sVar = PlTerm.freshVar st
      val shared = F2 (sVar, sVar)
      val sharedCopy = PlTerm.copyTerm st shared
      val () =
        case sharedCopy of
          PlTerm.Str (_, args) =>
            (check ("copyTerm preserves sharing",
                    PlTerm.termEq (Vector.sub (args, 0), Vector.sub (args, 1)));
             check ("copyTerm uses fresh var",
                    not (PlTerm.termEq (Vector.sub (args, 0), sVar))))
        | _ => Expect.fail "expected Str from copyTerm"
    in
      ()
    end

  fun testTermOrderAndAttributes () =
    let
      val st = PlTerm.newState ()
      val atoms = PlTerm.atoms st
      val functors = PlTerm.functors st
      val v0 = PlTerm.freshVar st
      val v1 = PlTerm.freshVar st
      val negZero = Real.copySign (0.0, ~1.0)
      val aBang = PlTerm.internAtom (atoms, "!")
      val aA = PlTerm.internAtom (atoms, "a")
      val aB = PlTerm.internAtom (atoms, "b")
      val aTag = PlTerm.internAtom (atoms, "tag")
      val aKey = PlTerm.internAtom (atoms, "k")
      val fF1 = PlTerm.internFunctor (functors, PlTerm.internAtom (atoms, "f"), 1)
      val fBang2 = PlTerm.internFunctor (functors, aBang, 2)
      val fA2 = PlTerm.internFunctor (functors, aA, 2)
      val fF3 = PlTerm.internFunctor (functors, PlTerm.internAtom (atoms, "f"), 3)

      val chain = [
        v0,
        v1,
        PlTerm.Float negZero,
        PlTerm.Float 0.0,
        PlTerm.Float 1.5,
        PlTerm.Int (z ~5),
        PlTerm.Int (z 10),
        PlTerm.Rat (z 1, z 3),
        PlTerm.Rat (z 1, z 2),
        PlTerm.Atom aA,
        PlTerm.Atom aB,
        PlTerm.String "a",
        PlTerm.String "b",
        PlTerm.Blob (0, 1),
        PlTerm.Blob (1, 0),
        PlTerm.Dict (PlTerm.Atom aTag, ref (Vector.fromList [(aKey, PlTerm.Int (z 1))])),
        PlTerm.Str (fF1, Vector.fromList [PlTerm.Int (z 1)]),
        PlTerm.Str (fBang2, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2)]),
        PlTerm.List (PlTerm.Int (z 1), PlTerm.Int (z 2)),
        PlTerm.Str (fA2, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2)]),
        PlTerm.Str (fF3, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2), PlTerm.Int (z 3)])
      ]
      fun checkChain (a :: (rest as b :: _)) =
            (check ("order " ^ PlTerm.toString st a ^ " @< " ^ PlTerm.toString st b,
                    PlTerm.termCompare st (a, b) = LESS);
             check ("anti-sym " ^ PlTerm.toString st b ^ " @> " ^ PlTerm.toString st a,
                    PlTerm.termCompare st (b, a) = GREATER);
             check ("reflexive " ^ PlTerm.toString st a,
                    PlTerm.termCompare st (a, a) = EQUAL);
             checkChain rest)
        | checkChain _ = ()
      val () = checkChain chain
      val () = check ("-0.0 == 0.0 is false", not (PlTerm.termEq (PlTerm.Float negZero, PlTerm.Float 0.0)))

      (* Attributed variable & copyTerm3 *)
      val av = PlTerm.freshVar st
      val bv = PlTerm.freshVar st
      val mId = PlTerm.internAtom (atoms, "my_mod")
      val () = check ("putAttr succeeds", PlTerm.putAttr st (av, mId, PlTerm.List (bv, PlTerm.Atom PlTerm.atomNil)))
      val () = check ("getAttr finds value", Option.isSome (PlTerm.getAttr (av, mId)))
      val (copied, attrs) = PlTerm.copyTerm3 st (PlTerm.List (av, bv))
      val () = check ("copyTerm3 extracted 1 attr", List.length attrs = 1)
      val () =
        case (copied, attrs) of
          (PlTerm.List (cAv, cBv), [(aVar, aMod, PlTerm.List (aBv, _))]) =>
            (check ("copyTerm3 attr module matches", aMod = mId);
             check ("copyTerm3 attr var matches copied var", PlTerm.termEq (aVar, cAv));
             check ("copyTerm3 shares vars with attr value", PlTerm.termEq (aBv, cBv));
             check ("copyTerm3 stripped attr from copy", not (Option.isSome (PlTerm.getAttr (cAv, mId)))))
        | _ => Expect.fail "unexpected copyTerm3 output"

      (* Binding attributed variable queues wakeup *)
      val () = check ("no wakeups before bind", not (PlTerm.hasWakeups st))
      val () = check ("bind attributed var", PlTerm.unify st (av, PlTerm.Int (z 123)) = PlTerm.UnifyOk)
      val () = check ("wakeup queued after bind", PlTerm.hasWakeups st)
      val ws = PlTerm.takeWakeups st
      val () = check ("1 wakeup drained", List.length ws = 1)
      val () = check ("wakeups empty after take", not (PlTerm.hasWakeups st))
    in
      ()
    end

  (* ---- 2. WamText round-trip across ALL 40 instructions ---- *)

  fun testWamTextAllInstrs () =
    let
      val atoms = Vector.fromList [
        "[]", ".", ",", ";", "->", "!", "true", "fail",
        "false", "error", ":", "{}", "user", ":-", "=", "attr",
        "foo", "bar\"baz\\line\n\t\001\255", "k1"
      ]
      val functors = Vector.fromList [(1, 2), (16, 2)]
      val pMain = pi ("user", "main", 0)
      val pHelper = pi ("user", "helper", 2)
      val pShift = pi ("user", "shifter", 1)
      val negZero = Real.copySign (0.0, ~1.0)
      val bigInt = IntInf.* (IntInf.fromInt 1000000000, IntInf.fromInt 1000000000)
      val prog : Wam.program = {
        atoms = atoms,
        functors = functors,
        init = [pMain],
        procs = [
          {pi = pMain, det = Wam.Nondet, shift_free = true, dynamic = false,
           arity = 0, nregs = 6, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.Span ("demo.pl", 10, 4),
                Wam.PutVar 0,
                Wam.PutAtom (1, 16),
                Wam.PutInt (2, bigInt),
                Wam.PutFloat (3, 1.0 / 3.0),
                Wam.PutString (4, "hello\n\"world\"\\!"),
                Wam.PutRat (5, z ~7, z 3),
                Wam.GetVar (0, 1),
                Wam.GetVal (0, 1),
                Wam.GetAtom (17, 1),
                Wam.GetInt (IntInf.~ bigInt, 2),
                Wam.GetFloat (negZero, 3),
                Wam.GetString ("a\tb\rc", 4),
                Wam.GetRat (z 5, z 2, 5),
                Wam.PutList (0, 1, 2),
                Wam.GetList (0, 3, 4),
                Wam.PutStr (0, 1, [1, 2]),
                Wam.GetStr (1, 2, 0, [3, 4]),
                Wam.PutDict (0, 1, [(18, 2)]),
                Wam.GetLevel 5,
                Wam.NeckCut,
                Wam.Cut 5,
                Wam.DirectCall (pHelper, [0, 1], NONE),
                Wam.DirectCall (pHelper, [0, 1], SOME 2),
                Wam.Builtin ("int_add", [2, 3], SOME 4),
                Wam.Builtin ("unify", [0, 1], NONE),
                Wam.BranchBool (2, 1, 2)
              ]},
             {label = 1, instrs = [
                Wam.SwitchOnTerm {
                  arg = 0, l_var = SOME 2, l_atom = SOME 3, l_int = SOME 4,
                  l_float = SOME 5, l_list = SOME 6, l_str = SOME 7, l_other = SOME 8
                }
              ]},
             {label = 2, instrs = [
                Wam.SwitchOnConst {
                  arg = 0, atoms = [(16, 3), (17, 4)], ints = [(z ~1, 5), (z 42, 6)],
                  default = SOME 7
                }
              ]},
             {label = 3, instrs = [
                Wam.SwitchOnStruct {
                  arg = 0, table = [(0, 4), (1, 5)], default = SOME 6
                }
              ]},
             {label = 4, instrs = [Wam.Try (5, 6)]},
             {label = 5, instrs = [Wam.Retry (6, 7)]},
             {label = 6, instrs = [Wam.Trust 7]},
             {label = 7, instrs = [Wam.Catch (8, 3, 9)]},
             {label = 8, instrs = [Wam.Reset (10, 4, 5, 9)]},
             {label = 9, instrs = [Wam.Call (pHelper, [0, 1], 11)]},
             {label = 10, instrs = [Wam.Execute (pShift, [0])]},
             {label = 11, instrs = [Wam.Jump 12]},
             {label = 12, instrs = [Wam.PutFloat (0, Real.posInf), Wam.PutFloat (1, Real.negInf), Wam.Throw 0]}
           ]},
          {pi = pHelper, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 2, entry = 0,
           blocks = [{label = 0, instrs = [Wam.Proceed]}]},
          {pi = pShift, det = Wam.Multi, shift_free = false, dynamic = true,
           arity = 1, nregs = 1, entry = 0,
           blocks = [{label = 0, instrs = [Wam.Shift 0, Wam.Fail]}]}
        ]
      }
      val _ = lintRoundTrip prog
      (* Comments and malformed syntax *)
      val withComments = "; leading comment\n" ^ WamText.show prog ^ "; trailing comment\n"
      val parsed = WamText.parse withComments
      val () = check ("WamText ignores comments", WamText.show parsed = WamText.show prog)
      val () = Expect.raises ("WamText rejects unclosed paren",
        fn WamText.ParseError _ => true | _ => false,
        fn () => WamText.parse "(wam (atoms)")
      val () = Expect.raises ("WamText rejects bad float",
        fn WamText.ParseError _ => true | _ => false,
        fn () => WamText.parse "(wam (atoms) (functors) (init) (proc (pi \"u\" \"p\" 0) (det det) (shift-free true) (dynamic false) (arity 0) (nregs 1) (entry 0) (block 0 (put-float 0 1.2abc) (proceed))))")
    in
      ()
    end

  (* ---- 3. WamLint fault-injection tests ---- *)

  fun expectLint (label : string, rule : string, prog : Wam.program) : unit =
    let
      val prefix = "[" ^ rule ^ "]"
    in
      Expect.raises (label,
        fn WamLint.LintError msg => String.isPrefix prefix msg | _ => false,
        fn () => WamLint.check prog)
    end

  fun testWamLint () =
    let
      val baseAtoms = Vector.fromList ["[]", ".", "a", "b"]
      val baseFunctors = Vector.fromList [(1, 2), (2, 1)]
      val p0 = pi ("user", "p", 0)
      val q1 = pi ("user", "q", 1)
      val s1 = pi ("user", "s", 1)
      fun okProc (p, det, sf, ar, nr, bs) : Wam.proc =
        {pi = p, det = det, shift_free = sf, dynamic = false,
         arity = ar, nregs = nr, entry = 0, blocks = bs}
      fun progWith (atoms, functors, procs, init) : Wam.program =
        {atoms = atoms, functors = functors, procs = procs, init = init}

      val () = expectLint ("bad functor atom", "functors",
        progWith (baseAtoms, Vector.fromList [(99, 1)], [], []))
      val () = expectLint ("negative functor arity", "functors",
        progWith (baseAtoms, Vector.fromList [(1, ~1)], [], []))
      val () = expectLint ("dup proc", "dup-proc",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.Proceed]}]),
           okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.Proceed]}])], []))
      val () = expectLint ("nregs < arity", "dup-proc",
        progWith (baseAtoms, baseFunctors,
          [okProc (q1, Wam.Det, true, 1, 0, [{label = 0, instrs = [Wam.Proceed]}])], []))
      val () = expectLint ("undefined init", "init",
        progWith (baseAtoms, baseFunctors, [], [p0]))
      val () = expectLint ("non-zero arity init", "init",
        progWith (baseAtoms, baseFunctors,
          [okProc (q1, Wam.Det, true, 1, 1, [{label = 0, instrs = [Wam.Proceed]}])], [q1]))
      val () = expectLint ("dup block", "dup-block",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1,
            [{label = 0, instrs = [Wam.Proceed]}, {label = 0, instrs = [Wam.Fail]}])], []))
      val () = expectLint ("missing entry", "entry",
        progWith (baseAtoms, baseFunctors,
          [{pi = p0, det = Wam.Det, shift_free = true, dynamic = false,
            arity = 0, nregs = 1, entry = 5, blocks = [{label = 0, instrs = [Wam.Proceed]}]}], []))
      val () = expectLint ("empty block", "empty-block",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = []}])], []))
      val () = expectLint ("missing terminator", "terminator",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.PutVar 0]}])], []))
      val () = expectLint ("interior terminator", "terminator",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.Proceed, Wam.PutVar 0, Wam.Proceed]}])], []))
      val () = expectLint ("missing target label", "label",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.Jump 9]}])], []))
      val () = expectLint ("register out of range", "reg",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 2, [{label = 0, instrs = [Wam.PutVar 2, Wam.Proceed]}])], []))
      val () = expectLint ("atom id out of range", "atom",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.PutAtom (0, 50), Wam.Proceed]}])], []))
      val () = expectLint ("functor arity mismatch", "functor",
        progWith (baseAtoms, baseFunctors,
          [okProc (q1, Wam.Det, true, 1, 2, [{label = 0, instrs = [Wam.PutStr (1, 1, [0, 1]), Wam.Proceed]}])], []))
      val () = expectLint ("bad rational den", "rat",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.PutRat (0, z 1, z 0), Wam.Proceed]}])], []))
      val () = expectLint ("duplicate switch atom", "switch",
        progWith (baseAtoms, baseFunctors,
          [okProc (q1, Wam.Det, true, 1, 1,
            [{label = 0, instrs = [Wam.SwitchOnConst {arg = 0, atoms = [(0, 1), (0, 1)], ints = [], default = NONE}]},
             {label = 1, instrs = [Wam.Proceed]}])], []))
      val () = expectLint ("undefined callee", "callee",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.Execute (q1, [0])]}])], []))
      val () = expectLint ("wrong callee arg count", "callee",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1, [{label = 0, instrs = [Wam.Execute (q1, [])]}]),
           okProc (q1, Wam.Det, true, 1, 1, [{label = 0, instrs = [Wam.Proceed]}])], []))
      val () = expectLint ("direct-call nondet rejected", "direct-call",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, true, 0, 1,
            [{label = 0, instrs = [Wam.PutVar 0, Wam.DirectCall (q1, [0], NONE), Wam.Proceed]}]),
           okProc (q1, Wam.Nondet, true, 1, 1, [{label = 0, instrs = [Wam.Proceed]}])], []))
      val () = expectLint ("direct-call non-shift-free rejected", "direct-call",
        progWith (baseAtoms, baseFunctors,
          [okProc (p0, Wam.Det, false, 0, 1,
            [{label = 0, instrs = [Wam.PutVar 0, Wam.DirectCall (s1, [0], NONE), Wam.Proceed]}]),
           okProc (s1, Wam.Det, false, 1, 1, [{label = 0, instrs = [Wam.Shift 0, Wam.Proceed]}])], []))
      val () = expectLint ("shift-free with unenclosed shift", "shift-free",
        progWith (baseAtoms, baseFunctors,
          [okProc (s1, Wam.Det, true, 1, 1, [{label = 0, instrs = [Wam.Shift 0, Wam.Proceed]}])], []))
      val () = expectLint ("shift-free calling shifting proc", "shift-free",
        progWith (baseAtoms, baseFunctors,
          [okProc (q1, Wam.Det, true, 1, 1, [{label = 0, instrs = [Wam.Execute (s1, [0])]}]),
           okProc (s1, Wam.Det, false, 1, 1, [{label = 0, instrs = [Wam.Shift 0, Wam.Proceed]}])], []))
      (* Shift inside Reset IS allowed in a shift_free = true procedure *)
      val () = WamLint.check (progWith (baseAtoms, baseFunctors,
        [okProc (p0, Wam.Det, true, 0, 3,
          [{label = 0, instrs = [Wam.PutVar 0, Wam.Reset (1, 1, 2, 2)]},
           {label = 1, instrs = [Wam.Shift 0, Wam.Proceed]},
           {label = 2, instrs = [Wam.Proceed]}])], []))
    in
      ()
    end

  (* ---- 4. WamInterp end-to-end programs ---- *)

  val stdAtoms : string vector = PlTerm.atomTableToVector (PlTerm.newAtomTable ())

  (* append/3 + nrev/2 *)
  fun appendAndNrevProgram () : Wam.program =
    let
      val pAppend = pi ("user", "append", 3)
      val pNrev = pi ("user", "nrev", 2)
      (* append([], Y, Y).
         append([H|T], Y, [H|R]) :- append(T, Y, R).
         regs: 0=A0, 1=A1, 2=A2, 3=H, 4=T, 5=H2, 6=R *)
      val appendProc : Wam.proc = {
        pi = pAppend, det = Wam.Nondet, shift_free = true, dynamic = false,
        arity = 3, nregs = 7, entry = 0,
        blocks = [
          {label = 0, instrs = [
             Wam.SwitchOnTerm {
               arg = 0, l_var = SOME 1, l_atom = SOME 2, l_int = NONE,
               l_float = NONE, l_list = SOME 3, l_str = NONE, l_other = NONE
             }
           ]},
          {label = 1, instrs = [Wam.Try (2, 3)]},
          {label = 2, instrs = [
             Wam.GetAtom (PlTerm.atomNil, 0),
             Wam.GetVal (1, 2),
             Wam.Proceed
           ]},
          {label = 3, instrs = [
             Wam.GetList (0, 3, 4),
             Wam.GetList (2, 5, 6),
             Wam.GetVal (3, 5),
             Wam.Execute (pAppend, [4, 1, 6])
           ]}
        ]
      }
      (* nrev([], []).
         nrev([H|T], R) :- nrev(T, RT), append(RT, [H], R).
         regs: 0=A0, 1=A1, 2=H, 3=T, 4=RT, 5=Nil, 6=Singleton *)
      val nrevProc : Wam.proc = {
        pi = pNrev, det = Wam.Semidet, shift_free = true, dynamic = false,
        arity = 2, nregs = 7, entry = 0,
        blocks = [
          {label = 0, instrs = [
             Wam.SwitchOnTerm {
               arg = 0, l_var = SOME 1, l_atom = SOME 2, l_int = NONE,
               l_float = NONE, l_list = SOME 3, l_str = NONE, l_other = NONE
             }
           ]},
          {label = 1, instrs = [Wam.Try (2, 3)]},
          {label = 2, instrs = [
             Wam.GetAtom (PlTerm.atomNil, 0),
             Wam.GetAtom (PlTerm.atomNil, 1),
             Wam.Proceed
           ]},
          {label = 3, instrs = [
             Wam.GetList (0, 2, 3),
             Wam.PutVar 4,
             Wam.Call (pNrev, [3, 4], 4)
           ]},
          {label = 4, instrs = [
             Wam.PutAtom (5, PlTerm.atomNil),
             Wam.PutList (6, 2, 5),
             Wam.Execute (pAppend, [4, 6, 1])
           ]}
        ]
      }
    in
      {atoms = stdAtoms, functors = Vector.fromList [(PlTerm.atomCons, 2)],
       procs = [appendProc, nrevProc], init = []}
    end

  fun testAppendAndNrev () =
    let
      val prog = lintRoundTrip (appendAndNrevProgram ())
      val vm = WamInterp.create (prog, WamInterp.defaultConfig)
      val st = WamInterp.state vm
      val pAppend = pi ("user", "append", 3)
      val pNrev = pi ("user", "nrev", 2)

      (* Forward append *)
      val r = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pAppend, [intsToTerm [1, 2], intsToTerm [3, 4], r]) of
          WamInterp.Success [_, _, res] =>
            check ("append([1,2],[3,4],R)", listToInts res = SOME [1, 2, 3, 4])
        | _ => Expect.fail "append forward failed"

      (* Backtracking split: append(X, Y, [1,2,3]) -> 4 solutions *)
      val x = PlTerm.freshVar st
      val y = PlTerm.freshVar st
      val () =
        case WamInterp.runAll (vm, pAppend, [x, y, intsToTerm [1, 2, 3]], NONE) of
          WamInterp.Solutions sols =>
            let
              val pairs = List.map (fn [a, b, _] => (valOf (listToInts a), valOf (listToInts b))
                                     | _ => raise Match) sols
            in
              check ("append split yields 4 pairs",
                     pairs = [([], [1, 2, 3]), ([1], [2, 3]), ([1, 2], [3]), ([1, 2, 3], [])])
            end
        | _ => Expect.fail "append split failed"

      (* nrev([1,2,3,4,5], R) *)
      val revOut = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pNrev, [intsToTerm [1, 2, 3, 4, 5], revOut]) of
          WamInterp.Success [_, res] =>
            check ("nrev([1,2,3,4,5], R)", listToInts res = SOME [5, 4, 3, 2, 1])
        | _ => Expect.fail "nrev failed"
    in
      ()
    end

  (* 4-Queens solver in WAM-lite *)
  fun queensProgram () : Wam.program =
    let
      val pSelect = pi ("user", "select", 3)
      val pSafe = pi ("user", "safe", 3)
      val pQueensLoop = pi ("user", "queens_loop", 3)
      val pQueens = pi ("user", "queens", 2)

      (* select(X, [X|T], T).
         select(X, [H|T], [H|R]) :- select(X, T, R).
         regs: 0=X, 1=List, 2=Rest, 3=H, 4=T, 5=R *)
      val selectProc : Wam.proc = {
        pi = pSelect, det = Wam.Nondet, shift_free = true, dynamic = false,
        arity = 3, nregs = 6, entry = 0,
        blocks = [
          {label = 0, instrs = [Wam.Try (1, 2)]},
          {label = 1, instrs = [
             Wam.GetList (1, 3, 4),
             Wam.GetVal (0, 3),
             Wam.GetVal (2, 4),
             Wam.Proceed
           ]},
          {label = 2, instrs = [
             Wam.GetList (1, 3, 4),
             Wam.PutVar 5,
             Wam.PutList (3, 3, 5),
             Wam.GetVal (2, 3),
             Wam.Execute (pSelect, [0, 4, 5])
           ]}
        ]
      }

      (* safe(_, [], _).
         safe(Q, [Q1|Qs], D) :-
           D1 is Q - Q1, D1 =\= D, D2 is Q1 - Q, D2 =\= D,
           DNext is D + 1, safe(Q, Qs, DNext).
         regs: 0=Q, 1=Placed, 2=D, 3=Q1, 4=Qs, 5=Diff, 6=One, 7=DNext *)
      val safeProc : Wam.proc = {
        pi = pSafe, det = Wam.Semidet, shift_free = true, dynamic = false,
        arity = 3, nregs = 8, entry = 0,
        blocks = [
          {label = 0, instrs = [
             Wam.SwitchOnTerm {
               arg = 1, l_var = NONE, l_atom = SOME 1, l_int = NONE,
               l_float = NONE, l_list = SOME 2, l_str = NONE, l_other = NONE
             }
           ]},
          {label = 1, instrs = [Wam.GetAtom (PlTerm.atomNil, 1), Wam.Proceed]},
          {label = 2, instrs = [
             Wam.GetList (1, 3, 4),
             Wam.Builtin ("int_sub", [0, 3], SOME 5),
             Wam.Builtin ("int_neq", [5, 2], NONE),
             Wam.Builtin ("int_sub", [3, 0], SOME 5),
             Wam.Builtin ("int_neq", [5, 2], NONE),
             Wam.PutInt (6, z 1),
             Wam.Builtin ("int_add", [2, 6], SOME 7),
             Wam.Execute (pSafe, [0, 4, 7])
           ]}
        ]
      }

      (* queens_loop([], Acc, Acc).
         queens_loop(Unplaced, Acc, Sol) :-
           select(Q, Unplaced, Rest),
           safe(Q, Acc, 1),
           queens_loop(Rest, [Q|Acc], Sol).
         regs: 0=Unplaced, 1=Acc, 2=Sol, 3=Q, 4=Rest, 5=One, 6=NewAcc *)
      val loopProc : Wam.proc = {
        pi = pQueensLoop, det = Wam.Nondet, shift_free = true, dynamic = false,
        arity = 3, nregs = 7, entry = 0,
        blocks = [
          {label = 0, instrs = [
             Wam.SwitchOnTerm {
               arg = 0, l_var = NONE, l_atom = SOME 1, l_int = NONE,
               l_float = NONE, l_list = SOME 2, l_str = NONE, l_other = NONE
             }
           ]},
          {label = 1, instrs = [
             Wam.GetAtom (PlTerm.atomNil, 0),
             Wam.GetVal (1, 2),
             Wam.Proceed
           ]},
          {label = 2, instrs = [
             Wam.PutVar 3,
             Wam.PutVar 4,
             Wam.Call (pSelect, [3, 0, 4], 3)
           ]},
          {label = 3, instrs = [
             Wam.PutInt (5, z 1),
             Wam.DirectCall (pSafe, [3, 1, 5], NONE),
             Wam.PutList (6, 3, 1),
             Wam.Execute (pQueensLoop, [4, 6, 2])
           ]}
        ]
      }

      (* queens(Cols, Sol) :- queens_loop(Cols, [], Sol). *)
      val queensProc : Wam.proc = {
        pi = pQueens, det = Wam.Nondet, shift_free = true, dynamic = false,
        arity = 2, nregs = 3, entry = 0,
        blocks = [
          {label = 0, instrs = [
             Wam.PutAtom (2, PlTerm.atomNil),
             Wam.Execute (pQueensLoop, [0, 2, 1])
           ]}
        ]
      }
    in
      {atoms = stdAtoms, functors = Vector.fromList [(PlTerm.atomCons, 2)],
       procs = [selectProc, safeProc, loopProc, queensProc], init = []}
    end

  fun testQueens () =
    let
      val prog = lintRoundTrip (queensProgram ())
      val vm = WamInterp.create (prog, WamInterp.defaultConfig)
      val st = WamInterp.state vm
      val pQueens = pi ("user", "queens", 2)
      val sol = PlTerm.freshVar st
      val () =
        case WamInterp.runAll (vm, pQueens, [intsToTerm [1, 2, 3, 4], sol], NONE) of
          WamInterp.Solutions sols =>
            let
              val boards = List.map (fn [_, s] => valOf (listToInts s) | _ => raise Match) sols
            in
              check ("4-queens finds 2 solutions", List.length boards = 2);
              check ("4-queens exact solutions",
                     boards = [[3, 1, 4, 2], [2, 4, 1, 3]]
                     orelse boards = [[2, 4, 1, 3], [3, 1, 4, 2]])
            end
        | _ => Expect.fail "4-queens failed"
    in
      ()
    end

  (* Cut tests: NeckCut and deep GetLevel/Cut *)
  fun testCut () =
    let
      val pMax = pi ("user", "max", 3)
      val pGen = pi ("user", "gen", 1)
      val pOk = pi ("user", "ok", 1)
      val pDeep = pi ("user", "deep_cut", 1)
      val prog : Wam.program = {
        atoms = stdAtoms, functors = Vector.fromList [], init = [],
        procs = [
          (* max(X, Y, X) :- X >= Y, !.  max(_, Y, Y). *)
          {pi = pMax, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 3, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 2)]},
             {label = 1, instrs = [
                Wam.Builtin ("int_ge", [0, 1], NONE),
                Wam.NeckCut,
                Wam.GetVal (2, 0),
                Wam.Proceed
              ]},
             {label = 2, instrs = [Wam.GetVal (2, 1), Wam.Proceed]}
           ]},
          (* gen(1). gen(2). *)
          {pi = pGen, det = Wam.Multi, shift_free = true, dynamic = false,
           arity = 1, nregs = 1, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 2)]},
             {label = 1, instrs = [Wam.GetInt (z 1, 0), Wam.Proceed]},
             {label = 2, instrs = [Wam.GetInt (z 2, 0), Wam.Proceed]}
           ]},
          (* ok(2). *)
          {pi = pOk, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 1, nregs = 1, entry = 0,
           blocks = [{label = 0, instrs = [Wam.GetInt (z 2, 0), Wam.Proceed]}]},
          (* deep_cut(X) :- gen(X), !, ok(X).   deep_cut(99). *)
          {pi = pDeep, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 1, nregs = 2, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 3)]},
             {label = 1, instrs = [
                Wam.GetLevel 1,
                Wam.Call (pGen, [0], 2)
              ]},
             {label = 2, instrs = [
                Wam.Cut 1,
                Wam.Execute (pOk, [0])
              ]},
             {label = 3, instrs = [Wam.GetInt (z 99, 0), Wam.Proceed]}
           ]}
        ]
      }
      val prog' = lintRoundTrip prog
      val vm = WamInterp.create (prog', WamInterp.defaultConfig)
      val st = WamInterp.state vm
      val r = PlTerm.freshVar st
      val () =
        case WamInterp.runAll (vm, pMax, [PlTerm.Int (z 5), PlTerm.Int (z 3), r], NONE) of
          WamInterp.Solutions [[_, _, v]] => check ("max(5,3) deterministic 5", PlTerm.termEq (v, PlTerm.Int (z 5)))
        | _ => Expect.fail "max(5,3) should yield exactly 1 solution"
      val () =
        case WamInterp.runAll (vm, pMax, [PlTerm.Int (z 2), PlTerm.Int (z 7), r], NONE) of
          WamInterp.Solutions [[_, _, v]] => check ("max(2,7) deterministic 7", PlTerm.termEq (v, PlTerm.Int (z 7)))
        | _ => Expect.fail "max(2,7) should yield exactly 1 solution"
      val () =
        check ("deep_cut commits to gen(1), cuts gen(2) and clause 2",
               case WamInterp.runFirst (vm, pDeep, [r]) of WamInterp.Failure => true | _ => false)
    in
      ()
    end

  (* Catch / Throw + DirectCall escape + Cut barrier *)
  fun testCatchThrowAndDirectCall () =
    let
      val atoms = Vector.fromList [
        "[]", ".", ",", ";", "->", "!", "true", "fail",
        "false", "error", ":", "{}", "user", ":-", "=", "attr",
        "boom", "other", "caught", "ok"
      ]
      val aBoom = 16
      val aOther = 17
      val aCaught = 18
      val aOk = 19
      val pThrower = pi ("user", "thrower", 1)
      val pInnerCatch = pi ("user", "inner_catch", 2)
      val pOuterCatch = pi ("user", "outer_catch", 2)
      val pIsEven = pi ("user", "is_even", 1)
      val pDirectTest = pi ("user", "direct_test", 2)
      val pDirectThrow = pi ("user", "direct_throw_catch", 1)
      val prog : Wam.program = {
        atoms = atoms, functors = Vector.fromList [], init = [],
        procs = [
          (* thrower(X) :- X = 123, throw(boom). *)
          {pi = pThrower, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 1, nregs = 2, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.GetInt (z 123, 0),
                Wam.PutAtom (1, aBoom),
                Wam.Throw 1
              ]}
           ]},
          (* inner_catch(X, Out): catches `other` only; re-throws `boom` *)
          {pi = pInnerCatch, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Catch (1, 2, 2)]},
             {label = 1, instrs = [Wam.Execute (pThrower, [0])]},
             {label = 2, instrs = [Wam.Try (3, 4)]},
             {label = 3, instrs = [
                Wam.GetAtom (aOther, 2),
                Wam.GetAtom (aOk, 1),
                Wam.Proceed
              ]},
             {label = 4, instrs = [Wam.Throw 2]}
           ]},
          (* outer_catch(X, Out): catches re-thrown `boom`; verifies X was unwound! *)
          {pi = pOuterCatch, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Catch (1, 2, 2)]},
             {label = 1, instrs = [Wam.Execute (pInnerCatch, [0, 1])]},
             {label = 2, instrs = [
                Wam.GetAtom (aBoom, 2),
                Wam.Builtin ("var", [0], NONE),
                Wam.GetAtom (aCaught, 1),
                Wam.Proceed
              ]}
           ]},
          (* is_even(N): Semidet shift_free *)
          {pi = pIsEven, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 1, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutInt (1, z 2),
                Wam.Builtin ("int_mod", [0, 1], SOME 2),
                Wam.PutInt (1, z 0),
                Wam.Builtin ("int_eq", [2, 1], NONE),
                Wam.Proceed
              ]}
           ]},
          (* direct_test(N, Out): uses DirectCall + BranchBool *)
          {pi = pDirectTest, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 2, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.DirectCall (pIsEven, [0], SOME 2),
                Wam.BranchBool (2, 1, 2)
              ]},
             {label = 1, instrs = [Wam.GetAtom (aOk, 1), Wam.Proceed]},
             {label = 2, instrs = [Wam.GetAtom (aOther, 1), Wam.Proceed]}
           ]},
          (* direct_throw_catch(Out): DirectCall to thrower inside Catch *)
          {pi = pDirectThrow, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 1, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Catch (1, 2, 2)]},
             {label = 1, instrs = [
                Wam.PutVar 1,
                Wam.DirectCall (pThrower, [1], SOME 2),
                Wam.GetAtom (aOther, 0),
                Wam.Proceed
              ]},
             {label = 2, instrs = [
                Wam.GetAtom (aBoom, 2),
                Wam.GetAtom (aCaught, 0),
                Wam.Proceed
              ]}
           ]}
        ]
      }
      val prog' = lintRoundTrip prog
      val vm = WamInterp.create (prog', WamInterp.defaultConfig)
      val st = WamInterp.state vm
      val x = PlTerm.freshVar st
      val out = PlTerm.freshVar st

      val () =
        case WamInterp.runFirst (vm, pOuterCatch, [x, out]) of
          WamInterp.Success [_, res] =>
            check ("outer catch caught re-thrown boom with unwound X",
                   PlTerm.termEq (res, PlTerm.Atom aCaught))
        | _ => Expect.fail "outer_catch failed"

      val () =
        case WamInterp.runFirst (vm, pThrower, [x]) of
          WamInterp.Uncaught ball =>
            check ("uncaught throw returns ball", PlTerm.termEq (ball, PlTerm.Atom aBoom))
        | _ => Expect.fail "expected Uncaught"

      val () =
        case WamInterp.runFirst (vm, pDirectTest, [PlTerm.Int (z 4), out]) of
          WamInterp.Success [_, res] => check ("direct_test(4) -> ok", PlTerm.termEq (res, PlTerm.Atom aOk))
        | _ => Expect.fail "direct_test(4) failed"

      val () =
        case WamInterp.runFirst (vm, pDirectTest, [PlTerm.Int (z 5), out]) of
          WamInterp.Success [_, res] => check ("direct_test(5) -> other", PlTerm.termEq (res, PlTerm.Atom aOther))
        | _ => Expect.fail "direct_test(5) failed"

      val () =
        case WamInterp.runFirst (vm, pDirectThrow, [out]) of
          WamInterp.Success [res] => check ("throw inside DirectCall caught cleanly", PlTerm.termEq (res, PlTerm.Atom aCaught))
        | _ => Expect.fail "direct_throw_catch failed"
    in
      ()
    end

  (* Reset / Shift: normal return, chained shifts, forward trail, multi-shot, backtracking *)
  fun testResetShift () =
    let
      val pNormal = pi ("user", "reset_normal", 2)
      val pTwoShifts = pi ("user", "two_shifts", 1)
      val pRunTwo = pi ("user", "run_two_shifts", 4)
      val pMultiShot = pi ("user", "multi_shot", 2)
      val pChoiceShift = pi ("user", "choice_shift", 1)
      val prog : Wam.program = {
        atoms = stdAtoms, functors = Vector.fromList [], init = [],
        procs = [
          (* reset_normal(Ball, Cont): reset(true, Ball, Cont) -> Cont = 0, Ball unbound *)
          {pi = pNormal, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 2, nregs = 4, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Reset (1, 2, 3, 2)]},
             {label = 1, instrs = [Wam.Proceed]},
             {label = 2, instrs = [
                Wam.GetVal (0, 2),
                Wam.GetVal (1, 3),
                Wam.Proceed
              ]}
           ]},
          (* two_shifts(X): X = 42, shift(10), shift(X) *)
          {pi = pTwoShifts, det = Wam.Det, shift_free = false, dynamic = false,
           arity = 1, nregs = 2, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.GetInt (z 42, 0),
                Wam.PutInt (1, z 10),
                Wam.Shift 1,
                Wam.Shift 0,
                Wam.Proceed
              ]}
           ]},
          (* run_two_shifts(B1, B2, K3, X):
             reset(two_shifts(X), B1, K1),
             reset(call_continuation(K1), B2, K2),
             reset(call_continuation(K2), _, K3).
             regs: 0=B1, 1=B2, 2=K3, 3=X, 4=tb, 5=K1, 6=K2, 7=tb2 *)
          {pi = pRunTwo, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 4, nregs = 8, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Reset (1, 4, 5, 2)]},
             {label = 1, instrs = [Wam.Execute (pTwoShifts, [3])]},
             {label = 2, instrs = [
                Wam.GetVal (0, 4),
                Wam.Reset (3, 4, 6, 4)
              ]},
             {label = 3, instrs = [
                Wam.Builtin ("call_continuation", [5], NONE),
                Wam.Proceed
              ]},
             {label = 4, instrs = [
                Wam.GetVal (1, 4),
                Wam.Reset (5, 7, 4, 6)
              ]},
             {label = 5, instrs = [
                Wam.Builtin ("call_continuation", [6], NONE),
                Wam.Proceed
              ]},
             {label = 6, instrs = [
                Wam.GetVal (2, 4),
                Wam.Proceed
              ]}
           ]},
          (* multi_shot(R1, R2):
             Captures continuation K = (shift(Out), Out = 100 or ...),
             resumes K TWICE with two different fresh result slots!
             Specifically: body has shift(tag(V)), V = R_slot -> wait:
             body: X = 7, shift(X), R_res := ...
             Here: body binds shared var S = 7 before shift, shifts S,
             then after resume succeeds. Resuming K in branch 1 returns R1=7,
             and resuming K again after backtracking/independently returns R2=7! *)
          {pi = pMultiShot, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 2, nregs = 7, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutVar 2,           (* S *)
                Wam.Reset (1, 3, 4, 2)
              ]},
             {label = 1, instrs = [
                Wam.GetInt (z 7, 2),    (* S = 7 before shift *)
                Wam.Shift 2,            (* shift(7) *)
                Wam.PutInt (5, z 1),
                Wam.Builtin ("int_add", [2, 5], SOME 6),
                Wam.Shift 6,            (* shift(8) on resume! *)
                Wam.Proceed
              ]},
             {label = 2, instrs = [
                (* First resume of K (in reg 4) inside reset -> B1 = 8 *)
                Wam.Reset (3, 5, 6, 4)
              ]},
             {label = 3, instrs = [
                Wam.Builtin ("call_continuation", [4], NONE),
                Wam.Proceed
              ]},
             {label = 4, instrs = [
                Wam.GetVal (0, 5),
                (* Second resume of the SAME K (reg 4) inside a second reset -> B2 = 8 *)
                Wam.Reset (5, 5, 6, 6)
              ]},
             {label = 5, instrs = [
                Wam.Builtin ("call_continuation", [4], NONE),
                Wam.Proceed
              ]},
             {label = 6, instrs = [
                Wam.GetVal (1, 5),
                Wam.Proceed
              ]}
           ]},
          (* choice_shift(Ball): reset((X = 1 ; X = 2), shift(X), Ball, _) -> 2 solutions! *)
          {pi = pChoiceShift, det = Wam.Nondet, shift_free = true, dynamic = false,
           arity = 1, nregs = 4, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Reset (1, 2, 3, 5)]},
             {label = 1, instrs = [Wam.Try (2, 3)]},
             {label = 2, instrs = [Wam.PutInt (1, z 1), Wam.Jump 4]},
             {label = 3, instrs = [Wam.PutInt (1, z 2), Wam.Jump 4]},
             {label = 4, instrs = [Wam.Shift 1, Wam.Proceed]},
             {label = 5, instrs = [Wam.GetVal (0, 2), Wam.Proceed]}
           ]}
        ]
      }
      val prog' = lintRoundTrip prog
      val vm = WamInterp.create (prog', WamInterp.defaultConfig)
      val st = WamInterp.state vm

      val b = PlTerm.freshVar st
      val c = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pNormal, [b, c]) of
          WamInterp.Success [bOut, cOut] =>
            (check ("reset normal leaves Ball unbound",
                    case PlTerm.deref bOut of PlTerm.Var _ => true | _ => false);
             check ("reset normal sets Cont = 0", PlTerm.termEq (cOut, PlTerm.Int (z 0))))
        | _ => Expect.fail "reset_normal failed"

      val b1 = PlTerm.freshVar st
      val b2 = PlTerm.freshVar st
      val k3 = PlTerm.freshVar st
      val x = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pRunTwo, [b1, b2, k3, x]) of
          WamInterp.Success [rb1, rb2, rk3, rx] =>
            (check ("chained shift 1 = 10", PlTerm.termEq (rb1, PlTerm.Int (z 10)));
             check ("chained shift 2 = 42", PlTerm.termEq (rb2, PlTerm.Int (z 42)));
             check ("chained final Cont = 0", PlTerm.termEq (rk3, PlTerm.Int (z 0)));
             check ("chained X = 42", PlTerm.termEq (rx, PlTerm.Int (z 42))))
        | _ => Expect.fail "run_two_shifts failed"

      val r1 = PlTerm.freshVar st
      val r2 = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pMultiShot, [r1, r2]) of
          WamInterp.Success [m1, m2] =>
            (check ("multi-shot resume 1 = 8", PlTerm.termEq (m1, PlTerm.Int (z 8)));
             check ("multi-shot resume 2 = 8", PlTerm.termEq (m2, PlTerm.Int (z 8))))
        | _ => Expect.fail "multi_shot failed"

      val cb = PlTerm.freshVar st
      val () =
        case WamInterp.runAll (vm, pChoiceShift, [cb], NONE) of
          WamInterp.Solutions [[v1], [v2]] =>
            (check ("choice_shift sol 1 = 1", PlTerm.termEq (v1, PlTerm.Int (z 1)));
             check ("choice_shift sol 2 = 2", PlTerm.termEq (v2, PlTerm.Int (z 2))))
        | _ => Expect.fail "choice_shift expected 2 solutions"
    in
      ()
    end

  (* Wakeup hook, StepLimit, and runInit *)
  fun testHooksAndBudget () =
    let
      val pBind = pi ("user", "bind_head", 1)
      val pLoop = pi ("user", "loop", 0)
      val pInit = pi ("user", "init_goal", 0)
      val fF = 0
      val atoms = Vector.fromList [
        "[]", ".", ",", ";", "->", "!", "true", "fail",
        "false", "error", ":", "{}", "user", ":-", "=", "attr",
        "f", "good", "bad", "dom"
      ]
      val prog : Wam.program = {
        atoms = atoms,
        functors = Vector.fromList [(16, 1)],
        init = [pInit],
        procs = [
          (* bind_head(f(good)). *)
          {pi = pBind, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 1, nregs = 2, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.GetStr (fF, 1, 0, [1]),
                Wam.GetAtom (17, 1),
                Wam.Proceed
              ]}
           ]},
          (* loop :- loop. *)
          {pi = pLoop, det = Wam.Nondet, shift_free = true, dynamic = false,
           arity = 0, nregs = 0, entry = 0,
           blocks = [{label = 0, instrs = [Wam.Execute (pLoop, [])]}]},
          (* init_goal :- true. *)
          {pi = pInit, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 0, nregs = 0, entry = 0,
           blocks = [{label = 0, instrs = [Wam.Proceed]}]}
        ]
      }
      val prog' = lintRoundTrip prog

      (* Wakeup hook verifies head unification completed atomically to f(good) *)
      val seenVal : string ref = ref ""
      val rejectWakeup : bool ref = ref false
      fun hook (st, ws, sk, fk) =
        case ws of
          [(_, _, v)] =>
            (seenVal := PlTerm.toString st v;
             if !rejectWakeup then fk () else sk fk)
        | _ => fk ()
      val cfg : WamInterp.config = {
        steps = SOME 50,
        occurs_check = PlTerm.OccursFalse,
        builtins = [],
        wakeup = SOME hook,
        dynamic = NONE
      }
      val vm = WamInterp.create (prog', cfg)
      val () =
        check ("runInit succeeds",
               case WamInterp.runInit vm of WamInterp.Success [] => true | _ => false)

      val st = WamInterp.state vm
      val v = PlTerm.freshVar st
      val () = check ("attach dom attr", PlTerm.putAttr st (v, 19, PlTerm.Int (z 1)))
      val () =
        case WamInterp.runFirst (vm, pBind, [v]) of
          WamInterp.Success [_] =>
            check ("wakeup saw complete head term f(good)", !seenVal = "f(good)")
        | _ => Expect.fail "bind_head with accepting wakeup failed"

      val () = rejectWakeup := true
      val () =
        check ("rejecting wakeup causes failure",
               case WamInterp.runFirst (vm, pBind, [v]) of WamInterp.Failure => true | _ => false)

      (* StepLimit terminates infinite loop *)
      val () =
        check ("StepLimit stops infinite loop",
               case WamInterp.runFirst (vm, pLoop, []) of WamInterp.StepLimit => true | _ => false)
      val () = check ("stepsUsed > 50", WamInterp.stepsUsed vm > 50)
    in
      ()
    end

  (* Extra edge cases: forward-trail replay across backtracking, nested reset,
     cut barrier in catch, SwitchOnConst/Struct, PutDict/GetRat/GetFloat,
     OccursError in GetVal, dynamic hook, cyclic lists, 5-queens *)
  fun testAdvancedEdgeCases () =
    let
      (* 1. Cyclic list unification: L1 = [1|L1], L2 = [1,1|L2], L1 = L2 *)
      val st0 = PlTerm.newState ()
      val l1 = PlTerm.freshVar st0
      val l2 = PlTerm.freshVar st0
      val () = check ("L1 = [1|L1]", PlTerm.unify st0 (l1, PlTerm.List (PlTerm.Int (z 1), l1)) = PlTerm.UnifyOk)
      val () = check ("L2 = [1,1|L2]",
                      PlTerm.unify st0 (l2, PlTerm.List (PlTerm.Int (z 1), PlTerm.List (PlTerm.Int (z 1), l2)))
                      = PlTerm.UnifyOk)
      val () = check ("cyclic list unify L1 = L2", PlTerm.unify st0 (l1, l2) = PlTerm.UnifyOk)
      val () = check ("cyclic list termEq", PlTerm.termEq (l1, l2))

      (* 2. 5-Queens has exactly 10 solutions *)
      val qProg = lintRoundTrip (queensProgram ())
      val qVm = WamInterp.create (qProg, WamInterp.defaultConfig)
      val qSt = WamInterp.state qVm
      val qSol = PlTerm.freshVar qSt
      val () =
        case WamInterp.runAll (qVm, pi ("user", "queens", 2), [intsToTerm [1, 2, 3, 4, 5], qSol], NONE) of
          WamInterp.Solutions sols => check ("5-queens finds 10 solutions", List.length sols = 10)
        | _ => Expect.fail "5-queens failed"

      (* 3. Forward trail replay after backtracking + nested reset + catch cut barrier
            + SwitchOnConst/Struct + PutDict/GetRat/GetString/GetFloat + dynamic hook *)
      val atoms = Vector.fromList [
        "[]", ".", ",", ";", "->", "!", "true", "fail",
        "false", "error", ":", "{}", "user", ":-", "=", "attr",
        "alpha", "beta", "tag", "k1", "f", "g", "dyn_ok"
      ]
      val functors = Vector.fromList [(PlTerm.atomCons, 2), (20, 1), (21, 1)]
      val pBackReplay = pi ("user", "backtrack_replay", 2)
      val pNestedReset = pi ("user", "nested_reset", 3)
      val pCatchCut = pi ("user", "catch_cut_barrier", 1)
      val pGen = pi ("user", "gen", 1)
      val pSwitch = pi ("user", "switch_test", 2)
      val pExtras = pi ("user", "extras", 4)
      val pOccurs = pi ("user", "occurs_fail", 0)
      val pDyn = pi ("user", "dyn_pred", 1)

      val storedCont : PlTerm.term option ref = ref NONE
      fun saveContBuiltin (_, [k]) = (storedCont := SOME k; WamInterp.BuiltinOk NONE)
        | saveContBuiltin _ = WamInterp.BuiltinFail
      fun loadContBuiltin (_, []) =
            (case !storedCont of
               SOME k => WamInterp.BuiltinOk (SOME k)
             | NONE => WamInterp.BuiltinFail)
        | loadContBuiltin _ = WamInterp.BuiltinFail

      val prog : Wam.program = {
        atoms = atoms, functors = functors, init = [],
        procs = [
          (* backtrack_replay(X, Out):
             Branch 1: reset((X = 42, shift(1), Out = X), _, K), save_cont(K), fail.
             Branch 2: var(X), load_cont(K), call_continuation(K).
             Proves trailReplay re-binds X = 42 after Branch 1 unwound X! *)
          {pi = pBackReplay, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 6, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 4)]},
             {label = 1, instrs = [Wam.Reset (2, 3, 4, 3)]},
             {label = 2, instrs = [
                Wam.GetInt (z 42, 0),
                Wam.PutInt (5, z 1),
                Wam.Shift 5,
                Wam.GetVal (1, 0),
                Wam.Proceed
              ]},
             {label = 3, instrs = [
                Wam.Builtin ("save_cont", [4], NONE),
                Wam.Fail
              ]},
             {label = 4, instrs = [
                Wam.Builtin ("var", [0], NONE),
                Wam.Builtin ("load_cont", [], SOME 4),
                Wam.Builtin ("call_continuation", [4], NONE),
                Wam.Proceed
              ]}
           ]},
          (* nested_reset(B1, B2, K2):
             outer reset wraps: inner reset((shift(11), shift(22)), B1, K1), call_continuation(K1).
             Proves K1's second shift(22) escapes to outer reset, and resuming K2 finishes both! *)
          {pi = pNestedReset, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 3, nregs = 8, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Reset (1, 4, 5, 5)]},
             {label = 1, instrs = [Wam.Reset (2, 6, 7, 3)]},
             {label = 2, instrs = [
                Wam.PutInt (3, z 11),
                Wam.Shift 3,
                Wam.PutInt (3, z 22),
                Wam.Shift 3,
                Wam.Proceed
              ]},
             {label = 3, instrs = [
                Wam.GetVal (0, 6),
                Wam.Builtin ("call_continuation", [7], NONE),
                Wam.Proceed
              ]},
             {label = 5, instrs = [
                Wam.GetVal (1, 4),
                Wam.Reset (6, 6, 7, 7)
              ]},
             {label = 6, instrs = [
                Wam.Builtin ("call_continuation", [5], NONE),
                Wam.Proceed
              ]},
             {label = 7, instrs = [
                Wam.GetVal (2, 7),
                Wam.Proceed
              ]}
           ]},
          {pi = pGen, det = Wam.Multi, shift_free = true, dynamic = false,
           arity = 1, nregs = 1, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 2)]},
             {label = 1, instrs = [Wam.GetInt (z 1, 0), Wam.Proceed]},
             {label = 2, instrs = [Wam.GetInt (z 2, 0), Wam.Proceed]}
           ]},
          (* catch_cut_barrier(X): (catch((gen(X), !), _, fail) ; X = 99) -> sols 1 and 99! *)
          {pi = pCatchCut, det = Wam.Nondet, shift_free = true, dynamic = false,
           arity = 1, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 5)]},
             {label = 1, instrs = [Wam.Catch (2, 2, 4)]},
             {label = 2, instrs = [Wam.GetLevel 1, Wam.Call (pGen, [0], 3)]},
             {label = 3, instrs = [Wam.Cut 1, Wam.Proceed]},
             {label = 4, instrs = [Wam.Fail]},
             {label = 5, instrs = [Wam.GetInt (z 99, 0), Wam.Proceed]}
           ]},
          (* switch_test(In, Out): tests SwitchOnConst + SwitchOnStruct *)
          {pi = pSwitch, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.SwitchOnTerm {
                  arg = 0, l_var = NONE, l_atom = SOME 1, l_int = SOME 1,
                  l_float = NONE, l_list = SOME 2, l_str = SOME 2, l_other = NONE
                }
              ]},
             {label = 1, instrs = [
                Wam.SwitchOnConst {
                  arg = 0, atoms = [(16, 3), (17, 4)], ints = [(z 7, 5)], default = SOME 6
                }
              ]},
             {label = 2, instrs = [
                Wam.SwitchOnStruct {
                  arg = 0, table = [(0, 7), (1, 8), (2, 9)], default = SOME 6
                }
              ]},
             {label = 3, instrs = [Wam.GetInt (z 101, 1), Wam.Proceed]},
             {label = 4, instrs = [Wam.GetInt (z 102, 1), Wam.Proceed]},
             {label = 5, instrs = [Wam.GetInt (z 103, 1), Wam.Proceed]},
             {label = 6, instrs = [Wam.GetInt (z 199, 1), Wam.Proceed]},
             {label = 7, instrs = [Wam.GetInt (z 200, 1), Wam.Proceed]},
             {label = 8, instrs = [Wam.GetInt (z 201, 1), Wam.Proceed]},
             {label = 9, instrs = [Wam.GetInt (z 202, 1), Wam.Proceed]}
           ]},
          (* extras(R, S, F, D): exercises PutRat/GetRat, PutString/GetString, PutFloat/GetFloat, PutDict *)
          {pi = pExtras, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 4, nregs = 7, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.GetRat (z 1, z 3, 0),
                Wam.GetString ("swi7", 1),
                Wam.GetFloat (Real.copySign (0.0, ~1.0), 2),
                Wam.PutAtom (4, 18),
                Wam.PutInt (5, z 55),
                Wam.PutDict (6, 4, [(19, 5)]),
                Wam.GetVal (3, 6),
                Wam.Proceed
              ]}
           ]},
          (* occurs_fail: binds X = f(X) via GetVal under OccursError *)
          {pi = pOccurs, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 0, nregs = 2, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutVar 0,
                Wam.PutStr (1, 1, [0]),
                Wam.GetVal (0, 1),
                Wam.Proceed
              ]}
           ]},
          (* dyn_pred(X): dynamic = true delegated to config.dynamic hook *)
          {pi = pDyn, det = Wam.Nondet, shift_free = false, dynamic = true,
           arity = 1, nregs = 1, entry = 0,
           blocks = [{label = 0, instrs = [Wam.Fail]}]}
        ]
      }
      val prog' = lintRoundTrip prog
      fun dynHook (st, _, [arg], sk, fk) =
            (case PlTerm.unify st (arg, PlTerm.Atom 22) of
               PlTerm.UnifyOk => sk fk
             | _ => fk ())
        | dynHook (_, _, _, _, fk) = fk ()
      val cfg : WamInterp.config = {
        steps = NONE,
        occurs_check = PlTerm.OccursFalse,
        builtins = [("save_cont", saveContBuiltin), ("load_cont", loadContBuiltin)],
        wakeup = NONE,
        dynamic = SOME dynHook
      }
      val vm = WamInterp.create (prog', cfg)
      val st = WamInterp.state vm

      (* Forward trail replay after backtracking *)
      val bx = PlTerm.freshVar st
      val bout = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pBackReplay, [bx, bout]) of
          WamInterp.Success [rx, rout] =>
            (check ("backtrack_replay restored X = 42", PlTerm.termEq (rx, PlTerm.Int (z 42)));
             check ("backtrack_replay produced Out = 42", PlTerm.termEq (rout, PlTerm.Int (z 42))))
        | _ => Expect.fail "backtrack_replay failed"

      (* Nested reset *)
      val nb1 = PlTerm.freshVar st
      val nb2 = PlTerm.freshVar st
      val nk2 = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pNestedReset, [nb1, nb2, nk2]) of
          WamInterp.Success [rb1, rb2, rk2] =>
            (check ("nested reset B1 = 11", PlTerm.termEq (rb1, PlTerm.Int (z 11)));
             check ("nested reset B2 = 22", PlTerm.termEq (rb2, PlTerm.Int (z 22)));
             check ("nested reset final K2 = 0", PlTerm.termEq (rk2, PlTerm.Int (z 0))))
        | _ => Expect.fail "nested_reset failed"

      (* Catch cut barrier *)
      val cx = PlTerm.freshVar st
      val () =
        case WamInterp.runAll (vm, pCatchCut, [cx], NONE) of
          WamInterp.Solutions [[v1], [v2]] =>
            (check ("catch cut sol 1 = 1", PlTerm.termEq (v1, PlTerm.Int (z 1)));
             check ("catch cut sol 2 = 99 (outer branch preserved)", PlTerm.termEq (v2, PlTerm.Int (z 99))))
        | _ => Expect.fail "catch_cut_barrier expected 2 solutions"

      (* SwitchOnConst & SwitchOnStruct *)
      fun runSwitch (input, expected) =
        let val out = PlTerm.freshVar st
        in
          case WamInterp.runFirst (vm, pSwitch, [input, out]) of
            WamInterp.Success [_, res] =>
              check ("switch -> " ^ Int.toString expected, PlTerm.termEq (res, PlTerm.Int (z expected)))
          | _ => Expect.fail ("switch failed for " ^ Int.toString expected)
        end
      val () = runSwitch (PlTerm.Atom 16, 101)
      val () = runSwitch (PlTerm.Atom 17, 102)
      val () = runSwitch (PlTerm.Int (z 7), 103)
      val () = runSwitch (PlTerm.Int (z 999), 199)
      val () = runSwitch (PlTerm.List (PlTerm.Int (z 1), PlTerm.Atom 0), 200)
      val () = runSwitch (PlTerm.Str (1, Vector.fromList [PlTerm.Int (z 1)]), 201)
      val () = runSwitch (PlTerm.Str (2, Vector.fromList [PlTerm.Int (z 1)]), 202)

      (* PutDict / GetRat / GetString / GetFloat (-0.0 vs +0.0) *)
      val er = PlTerm.freshVar st
      val es = PlTerm.freshVar st
      val ef = PlTerm.freshVar st
      val ed = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pExtras, [er, es, ef, ed]) of
          WamInterp.Success [rr, rs, rf, rd] =>
            (check ("GetRat produced 1/3", PlTerm.termEq (rr, PlTerm.Rat (z 1, z 3)));
             check ("GetString produced swi7", PlTerm.termEq (rs, PlTerm.String "swi7"));
             check ("GetFloat produced -0.0", PlTerm.termEq (rf, PlTerm.Float (Real.copySign (0.0, ~1.0))));
             check ("PutDict produced tag{k1:55}",
                    PlTerm.termEq (rd, PlTerm.Dict (PlTerm.Atom 18, ref (Vector.fromList [(19, PlTerm.Int (z 55))])))))
        | _ => Expect.fail "extras failed"
      val () =
        check ("GetFloat rejects +0.0 against -0.0",
               case WamInterp.runFirst (vm, pExtras, [er, es, PlTerm.Float 0.0, ed]) of
                 WamInterp.Failure => true | _ => false)

      (* Dynamic hook *)
      val dx = PlTerm.freshVar st
      val () =
        case WamInterp.runFirst (vm, pDyn, [dx]) of
          WamInterp.Success [res] => check ("dynamic hook ran", PlTerm.termEq (res, PlTerm.Atom 22))
        | _ => Expect.fail "dynamic hook failed"

      (* OccursError thrown by GetVal *)
      val vmErr = WamInterp.create (prog', {
        steps = NONE, occurs_check = PlTerm.OccursError,
        builtins = [], wakeup = NONE, dynamic = NONE
      })
      val () =
        check ("OccursError in GetVal yields Uncaught error(...)",
               case WamInterp.runFirst (vmErr, pOccurs, []) of
                 WamInterp.Uncaught (PlTerm.Str2 _) => true
               | _ => false)
    in
      ()
    end

  (* D20 (Str1/Str2/Str3) and D21 (tidyTrail bounded 10,000-step tail-cut loop) *)
  fun testFlatStrsAndTidyTrail () =
    let
      (* ---- Part A: D20 Str1/Str2/Str3 helpers, unification, order, cycles ---- *)
      val st = PlTerm.newState ()
      val atoms = PlTerm.atoms st
      val functors = PlTerm.functors st
      val f0 = PlTerm.internFunctor (functors, PlTerm.internAtom (atoms, "z0"), 0)
      val f1 = PlTerm.internFunctor (functors, PlTerm.internAtom (atoms, "u1"), 1)
      val f2 = PlTerm.internFunctor (functors, PlTerm.internAtom (atoms, "p2"), 2)
      val f3 = PlTerm.internFunctor (functors, PlTerm.internAtom (atoms, "t3"), 3)
      val f4 = PlTerm.internFunctor (functors, PlTerm.internAtom (atoms, "q4"), 4)
      val fCons = PlTerm.internFunctor (functors, PlTerm.atomCons, 2)

      val t0 = PlTerm.mkStr (f0, Vector.fromList [])
      val t1 = PlTerm.mkStr (f1, Vector.fromList [PlTerm.Int (z 1)])
      val t2 = PlTerm.mkStr (f2, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2)])
      val t3 = PlTerm.mkStr (f3, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2), PlTerm.Int (z 3)])
      val t4 = PlTerm.mkStr (f4, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2), PlTerm.Int (z 3), PlTerm.Int (z 4)])
      val tCons = PlTerm.makeStr st (fCons, Vector.fromList [PlTerm.Int (z 1), PlTerm.Atom PlTerm.atomNil])

      val () = check ("mkStr 0 -> Str", case t0 of PlTerm.Str _ => true | _ => false)
      val () = check ("mkStr 1 -> Str1", case t1 of PlTerm.Str1 _ => true | _ => false)
      val () = check ("mkStr 2 -> Str2", case t2 of PlTerm.Str2 _ => true | _ => false)
      val () = check ("mkStr 3 -> Str3", case t3 of PlTerm.Str3 _ => true | _ => false)
      val () = check ("mkStr 4 -> Str", case t4 of PlTerm.Str _ => true | _ => false)
      val () = check ("makeStr ./2 -> List", case tCons of PlTerm.List _ => true | _ => false)

      val () = check ("strFunctor Str1", PlTerm.strFunctor t1 = SOME f1)
      val () = check ("strFunctor Str2", PlTerm.strFunctor t2 = SOME f2)
      val () = check ("strFunctor Str3", PlTerm.strFunctor t3 = SOME f3)
      val () = check ("strFunctor Str", PlTerm.strFunctor t4 = SOME f4)
      val () = check ("strArity Str1..4",
                      PlTerm.strArity t1 = SOME 1 andalso PlTerm.strArity t2 = SOME 2
                      andalso PlTerm.strArity t3 = SOME 3 andalso PlTerm.strArity t4 = SOME 4)
      val () = check ("strArg Str3 index 2",
                      case PlTerm.strArg (t3, 2) of
                        SOME v => PlTerm.termEq (v, PlTerm.Int (z 3))
                      | NONE => false)
      val () = check ("strArg out of bounds", not (Option.isSome (PlTerm.strArg (t2, 2))))
      val () = check ("strArgs Str2 len",
                      case PlTerm.strArgs t2 of SOME v => Vector.length v = 2 | NONE => false)

      (* Cross-representation interoperability: Str1/2/3 <-> Str *)
      val s1Vec = PlTerm.Str (f1, Vector.fromList [PlTerm.Int (z 1)])
      val s2Vec = PlTerm.Str (f2, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2)])
      val s3Vec = PlTerm.Str (f3, Vector.fromList [PlTerm.Int (z 1), PlTerm.Int (z 2), PlTerm.Int (z 3)])
      val () = check ("termEq Str1 vs Str", PlTerm.termEq (t1, s1Vec))
      val () = check ("termEq Str2 vs Str", PlTerm.termEq (t2, s2Vec))
      val () = check ("termEq Str3 vs Str", PlTerm.termEq (t3, s3Vec))
      val () = check ("termCompare Str1 vs Str = EQUAL", PlTerm.termCompare st (t1, s1Vec) = EQUAL)
      val () = check ("termCompare Str2 vs Str = EQUAL", PlTerm.termCompare st (t2, s2Vec) = EQUAL)
      val () = check ("termCompare Str3 vs Str = EQUAL", PlTerm.termCompare st (t3, s3Vec) = EQUAL)
      val () = check ("termCompare Str1 < Str2 < Str3 < Str4",
                      PlTerm.termCompare st (t1, t2) = LESS
                      andalso PlTerm.termCompare st (t2, t3) = LESS
                      andalso PlTerm.termCompare st (t3, t4) = LESS)

      val vx = PlTerm.freshVar st
      val vy = PlTerm.freshVar st
      val () = check ("unify Str3 with Str binds vars",
                      PlTerm.unify st (PlTerm.Str3 (f3, vx, PlTerm.Int (z 20), vy),
                                       PlTerm.Str (f3, Vector.fromList [PlTerm.Int (z 10), PlTerm.Int (z 20), PlTerm.Int (z 30)]))
                      = PlTerm.UnifyOk)
      val () = check ("vx = 10 and vy = 30",
                      PlTerm.termEq (vx, PlTerm.Int (z 10)) andalso PlTerm.termEq (vy, PlTerm.Int (z 30)))

      (* Cyclic Str1 unification & copyTerm *)
      val cx = PlTerm.freshVar st
      val cy = PlTerm.freshVar st
      val () = check ("cx = Str1(f1, cx)", PlTerm.unify st (cx, PlTerm.Str1 (f1, cx)) = PlTerm.UnifyOk)
      val () = check ("cy = Str1(f1, Str1(f1, cy))",
                      PlTerm.unify st (cy, PlTerm.Str1 (f1, PlTerm.Str1 (f1, cy))) = PlTerm.UnifyOk)
      val () = check ("cyclic Str1 unify", PlTerm.unify st (cx, cy) = PlTerm.UnifyOk)
      val () = check ("cyclic Str1 termEq", PlTerm.termEq (cx, cy))
      val () = check ("cyclic Str1 acyclicTerm false", not (PlTerm.acyclicTerm cx))
      val () = check ("cyclic Str1 ground true", PlTerm.ground cx)
      val cxCopy = PlTerm.copyTerm st cx
      val () = check ("cyclic Str1 copyTerm preserves Str1",
                      case PlTerm.deref cxCopy of PlTerm.Str1 _ => true | _ => false)
      val () = check ("toString Str2", PlTerm.toString st t2 = "p2(1, 2)")

      (* ---- Part B: Direct tidyTrail unit checks ---- *)
      val stT = PlTerm.newState ()
      val vOld = PlTerm.freshVar stT       (* vgen = 0 *)
      val g1 = PlTerm.bumpCpGen stT        (* cp_gen = 1 *)
      val m1 = PlTerm.trailMark stT
      val vNew = PlTerm.freshVar stT       (* vgen = 1 *)
      val _ = PlTerm.bumpCpGen stT         (* cp_gen = 2 *)
      val () = check ("bind vOld", PlTerm.unify stT (vOld, PlTerm.Int (z 11)) = PlTerm.UnifyOk)
      val () = check ("bind vNew", PlTerm.unify stT (vNew, PlTerm.Int (z 22)) = PlTerm.UnifyOk)
      val () = check ("both trailed (depth 2)", PlTerm.trailMark stT - m1 = 2)
      (* Inside a prompt, tidyTrail must be a no-op *)
      val () = PlTerm.enterPrompt stT
      val () = PlTerm.tidyTrail (stT, m1, g1)
      val () = check ("tidyTrail no-op inside prompt", PlTerm.trailMark stT - m1 = 2)
      val () = PlTerm.leavePrompt stT
      (* Outside prompt: drops vNew (vgen=1 >= g1=1), keeps vOld (vgen=0 < g1=1) *)
      val () = PlTerm.tidyTrail (stT, m1, g1)
      val () = check ("tidyTrail kept 1 old entry and dropped 1 new entry", PlTerm.trailMark stT - m1 = 1)
      val () = PlTerm.trailUndo stT m1
      val () = check ("vOld still cleanly unwound after tidyTrail",
                      case PlTerm.deref vOld of PlTerm.Var _ => true | _ => false)

      (* ---- Part C: WamInterp PutStr/GetStr/SwitchOnStruct on Str1/2/3/4
                      + 10,000-step tail-cut loop with O(1) bounded trail ---- *)
      val wAtoms = Vector.fromList [
        "[]", ".", ",", ";", "->", "!", "true", "fail",
        "false", "error", ":", "{}", "user", ":-", "=", "attr",
        "s1", "s2", "s3", "s4"
      ]
      val wFunctors = Vector.fromList [(16, 1), (17, 2), (18, 3), (19, 4)]
      val pStruct = pi ("user", "struct_roundtrip", 4)
      val pStep = pi ("user", "step_bind", 2)
      val pTailLoop = pi ("user", "tail_cut_loop", 3)
      val pOuterSound = pi ("user", "outer_cp_sound", 2)

      val peakTrail : int ref = ref 0
      fun recordTrailBuiltin (s, []) =
            let val cur = PlTerm.trailMark s
            in
              if cur > !peakTrail then peakTrail := cur else ();
              WamInterp.BuiltinOk NONE
            end
        | recordTrailBuiltin _ = WamInterp.BuiltinFail

      val prog : Wam.program = {
        atoms = wAtoms, functors = wFunctors, init = [],
        procs = [
          (* struct_roundtrip(A1, A2, A3, A4): builds & matches Str1/2/3/4 + SwitchOnStruct *)
          {pi = pStruct, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 4, nregs = 9, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutInt (4, z 1),
                Wam.PutInt (5, z 2),
                Wam.PutInt (6, z 3),
                Wam.PutInt (7, z 4),
                Wam.PutStr (8, 0, [4]),
                Wam.GetVal (0, 8),
                Wam.PutStr (8, 1, [4, 5]),
                Wam.GetVal (1, 8),
                Wam.PutStr (8, 2, [4, 5, 6]),
                Wam.GetVal (2, 8),
                Wam.PutStr (8, 3, [4, 5, 6, 7]),
                Wam.GetVal (3, 8),
                Wam.Builtin ("compound", [0], NONE),
                Wam.Builtin ("compound", [1], NONE),
                Wam.Builtin ("compound", [2], NONE),
                Wam.Builtin ("compound", [3], NONE),
                Wam.SwitchOnStruct {arg = 2, table = [(0, 2), (1, 2), (2, 1)], default = SOME 2}
              ]},
             {label = 1, instrs = [
                Wam.GetStr (2, 3, 2, [4, 5, 6]),
                Wam.GetInt (z 1, 4),
                Wam.GetInt (z 2, 5),
                Wam.GetInt (z 3, 6),
                Wam.Proceed
              ]},
             {label = 2, instrs = [Wam.Fail]}
           ]},
          (* step_bind(N, Out): nondeterministic Try binding Out to Str1(0, N) *)
          {pi = pStep, det = Wam.Nondet, shift_free = true, dynamic = false,
           arity = 2, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 2)]},
             {label = 1, instrs = [
                Wam.GetStr (0, 1, 1, [2]),
                Wam.GetVal (2, 0),
                Wam.Proceed
              ]},
             {label = 2, instrs = [Wam.Fail]}
           ]},
          (* tail_cut_loop(0, Acc, Acc) :- !.
             tail_cut_loop(N, Acc, Out) :-
               step_bind(N, LocalVar), !, record_trail,
               Acc1 is Acc + N, N1 is N - 1, tail_cut_loop(N1, Acc1, Out).
             regs: 0=N, 1=Acc, 2=Out, 3=LocalVar, 4=CutLvl, 5=One, 6=Acc1, 7=N1 *)
          {pi = pTailLoop, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 3, nregs = 8, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.SwitchOnConst {arg = 0, atoms = [], ints = [(z 0, 1)], default = SOME 2}
              ]},
             {label = 1, instrs = [
                Wam.NeckCut,
                Wam.GetVal (1, 2),
                Wam.Proceed
              ]},
             {label = 2, instrs = [
                Wam.GetLevel 4,
                Wam.PutVar 3,
                Wam.Call (pStep, [0, 3], 3)
              ]},
             {label = 3, instrs = [
                Wam.Cut 4,
                Wam.Builtin ("record_trail", [], NONE),
                Wam.Builtin ("int_add", [1, 0], SOME 6),
                Wam.PutInt (5, z 1),
                Wam.Builtin ("int_sub", [0, 5], SOME 7),
                Wam.Execute (pTailLoop, [7, 6, 2])
              ]}
           ]},
          (* outer_cp_sound(Shared, Out):
             Branch 1: binds Shared = 55, runs tail_cut_loop(100, 0, _), then FAILS!
             Branch 2: checks var(Shared) is still true and sets Out = 777!
             Proves tidyTrail during cuts never drops older outer choice-point bindings! *)
          {pi = pOuterSound, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 5, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 3)]},
             {label = 1, instrs = [
                Wam.GetInt (z 55, 0),
                Wam.PutInt (2, z 100),
                Wam.PutInt (3, z 0),
                Wam.PutVar 4,
                Wam.Call (pTailLoop, [2, 3, 4], 2)
              ]},
             {label = 2, instrs = [Wam.Fail]},
             {label = 3, instrs = [
                Wam.Builtin ("var", [0], NONE),
                Wam.GetInt (z 777, 1),
                Wam.Proceed
              ]}
           ]}
        ]
      }
      val prog' = lintRoundTrip prog
      val vm = WamInterp.create (prog', {
        steps = NONE,
        occurs_check = PlTerm.OccursFalse,
        builtins = [("record_trail", recordTrailBuiltin)],
        wakeup = NONE,
        dynamic = NONE
      })
      val stW = WamInterp.state vm

      (* Verify WamInterp PutStr/GetStr emits flat Str1/Str2/Str3 and Str for arity 4 *)
      val r1 = PlTerm.freshVar stW
      val r2 = PlTerm.freshVar stW
      val r3 = PlTerm.freshVar stW
      val r4 = PlTerm.freshVar stW
      val () =
        case WamInterp.runFirst (vm, pStruct, [r1, r2, r3, r4]) of
          WamInterp.Success [o1, o2, o3, o4] =>
            (check ("WamInterp PutStr 1 -> Str1", case PlTerm.deref o1 of PlTerm.Str1 _ => true | _ => false);
             check ("WamInterp PutStr 2 -> Str2", case PlTerm.deref o2 of PlTerm.Str2 _ => true | _ => false);
             check ("WamInterp PutStr 3 -> Str3", case PlTerm.deref o3 of PlTerm.Str3 _ => true | _ => false);
             check ("WamInterp PutStr 4 -> Str", case PlTerm.deref o4 of PlTerm.Str _ => true | _ => false))
        | _ => Expect.fail "struct_roundtrip failed"

      (* 10,000-step tail-cut loop: verify sum(1..10000) = 50005000 AND O(1) bounded trail! *)
      val () = peakTrail := 0
      val outSum = PlTerm.freshVar stW
      val () =
        case WamInterp.runFirst (vm, pTailLoop, [PlTerm.Int (z 10000), PlTerm.Int (z 0), outSum]) of
          WamInterp.Success [_, _, res] =>
            (check ("10,000-step tail-cut sum = 50005000",
                    PlTerm.termEq (res, PlTerm.Int (IntInf.fromInt 50005000)));
             check ("tidyTrail keeps 10,000-step trail depth O(1) (<= 4)", !peakTrail <= 4))
        | _ => Expect.fail "10,000-step tail-cut loop failed"

      (* Soundness check: outer choice-point variable survives tidyTrail and unwinds cleanly *)
      val sh = PlTerm.freshVar stW
      val outS = PlTerm.freshVar stW
      val () =
        case WamInterp.runFirst (vm, pOuterSound, [sh, outS]) of
          WamInterp.Success [_, res] =>
            check ("outer_cp_sound unwound Shared cleanly after 100 tidyTrail cuts",
                   PlTerm.termEq (res, PlTerm.Int (z 777)))
        | _ => Expect.fail "outer_cp_sound failed"
    in
      ()
    end

  (* Solver trail synchronization & in-place attributed-variable wakeup dispatch *)
  fun testSolverTrailAndInPlaceWakeup () =
    let
      (* ---- Part A: Solver trail mark/restore on Try, Catch, DirectCall, runAll ---- *)
      val solverStack : int list ref = ref []
      fun sMark () = List.length (!solverStack)
      fun sRestore m =
        let
          fun drop (0, xs) = xs
            | drop (_, []) = []
            | drop (k, _ :: xs) = drop (k - 1, xs)
          val cur = List.length (!solverStack)
        in
          if cur > m then solverStack := drop (cur - m, !solverStack) else ()
        end
      val sTrail : WamInterp.solver_trail = {mark = sMark, restore = sRestore}
      fun pushSolverBuiltin (_, [v]) =
            (case PlTerm.deref v of
               PlTerm.Fix k => (solverStack := k :: !solverStack; WamInterp.BuiltinOk NONE)
             | PlTerm.Int k => (solverStack := IntInf.toInt k :: !solverStack; WamInterp.BuiltinOk NONE)
             | _ => WamInterp.BuiltinFail)
        | pushSolverBuiltin _ = WamInterp.BuiltinFail
      fun solverLenBuiltin (_, []) =
            WamInterp.BuiltinOk (SOME (PlTerm.Int (z (List.length (!solverStack)))))
        | solverLenBuiltin _ = WamInterp.BuiltinFail
      fun solverSumBuiltin (_, []) =
            let val s = List.foldl (op +) 0 (!solverStack)
            in WamInterp.BuiltinOk (SOME (PlTerm.Int (z s))) end
        | solverSumBuiltin _ = WamInterp.BuiltinFail

      val pTrySolver = pi ("user", "try_solver", 1)
      val pCatchSolver = pi ("user", "catch_solver", 1)
      val pSemiSolver = pi ("user", "semi_solver", 0)
      val pDirSolver = pi ("user", "dir_solver", 1)
      val sProg : Wam.program = {
        atoms = stdAtoms, functors = Vector.fromList [], init = [],
        procs = [
          (* try_solver(Sum):
             Branch 1: push(10), push(5), read sum (=15)
             Branch 2: push(20), read sum (=20 — proving 10 & 5 were rewound!) *)
          {pi = pTrySolver, det = Wam.Multi, shift_free = true, dynamic = false,
           arity = 1, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 2)]},
             {label = 1, instrs = [
                Wam.PutInt (1, z 10),
                Wam.Builtin ("solver_push", [1], NONE),
                Wam.PutInt (1, z 5),
                Wam.Builtin ("solver_push", [1], NONE),
                Wam.Builtin ("solver_sum", [], SOME 2),
                Wam.GetVal (0, 2),
                Wam.Proceed
              ]},
             {label = 2, instrs = [
                Wam.PutInt (1, z 20),
                Wam.Builtin ("solver_push", [1], NONE),
                Wam.Builtin ("solver_sum", [], SOME 2),
                Wam.GetVal (0, 2),
                Wam.Proceed
              ]}
           ]},
          (* catch_solver(Len): push(999) inside Catch, throw, handler observes len = 0 *)
          {pi = pCatchSolver, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 1, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Catch (1, 1, 2)]},
             {label = 1, instrs = [
                Wam.PutInt (2, z 999),
                Wam.Builtin ("solver_push", [2], NONE),
                Wam.Throw 2
              ]},
             {label = 2, instrs = [
                Wam.Builtin ("solver_len", [], SOME 2),
                Wam.GetVal (0, 2),
                Wam.Proceed
              ]}
           ]},
          (* semi_solver: pushes 777 then fails *)
          {pi = pSemiSolver, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 0, nregs = 1, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutInt (0, z 777),
                Wam.Builtin ("solver_push", [0], NONE),
                Wam.Fail
              ]}
           ]},
          (* dir_solver(Len): DirectCall semi_solver -> false, checks solver len = 0 *)
          {pi = pDirSolver, det = Wam.Det, shift_free = true, dynamic = false,
           arity = 1, nregs = 2, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.DirectCall (pSemiSolver, [], SOME 1),
                Wam.Builtin ("solver_len", [], SOME 1),
                Wam.GetVal (0, 1),
                Wam.Proceed
              ]}
           ]}
        ]
      }
      val sProg' = lintRoundTrip sProg
      val sCfg : WamInterp.config = {
        steps = NONE,
        occurs_check = PlTerm.OccursFalse,
        builtins = [
          ("solver_push", pushSolverBuiltin),
          ("solver_len", solverLenBuiltin),
          ("solver_sum", solverSumBuiltin)
        ],
        wakeup = NONE,
        dynamic = NONE
      }
      val sVm = WamInterp.createWithSolverTrail (sProg', sCfg, sTrail)
      val sSt = WamInterp.state sVm
      val sOut = PlTerm.freshVar sSt
      val () =
        case WamInterp.runAll (sVm, pTrySolver, [sOut], NONE) of
          WamInterp.Solutions [[v1], [v2]] =>
            (check ("solverTrail branch 1 sum = 15", PlTerm.termEq (v1, PlTerm.Int (z 15)));
             check ("solverTrail branch 2 rewound -> sum = 20", PlTerm.termEq (v2, PlTerm.Int (z 20)));
             check ("solverTrail unwound after runAll", List.null (!solverStack)))
        | _ => Expect.fail "try_solver failed"
      val () =
        case WamInterp.runFirst (sVm, pCatchSolver, [sOut]) of
          WamInterp.Success [v] =>
            (check ("solverTrail unwound on Throw -> len = 0", PlTerm.termEq (v, PlTerm.Int (z 0)));
             check ("solverStack empty after Catch", List.null (!solverStack)))
        | _ => Expect.fail "catch_solver failed"
      val () =
        case WamInterp.runFirst (sVm, pDirSolver, [sOut]) of
          WamInterp.Success [v] =>
            check ("solverTrail unwound on failed DirectCall -> len = 0", PlTerm.termEq (v, PlTerm.Int (z 0)))
        | _ => Expect.fail "dir_solver failed"

      (* ---- Part B: In-place Mod:attr_unify_hook/2 binding persists into caller ---- *)
      val aAtoms = Vector.fromList [
        "[]", ".", ",", ";", "->", "!", "true", "fail",
        "false", "error", ":", "{}", "user", ":-", "=", "attr",
        "my_att"
      ]
      val aMyAtt = 16
      val pHook = pi ("my_att", "attr_unify_hook", 2)
      val pTrigger = pi ("user", "trigger_hook", 3)
      val pCutFallback = pi ("user", "cut_fallback", 2)
      val aProg : Wam.program = {
        atoms = aAtoms, functors = Vector.fromList [], init = [],
        procs = [
          (* my_att:attr_unify_hook(TargetVar, Val):
             Val > 0, Res is Val + 10, TargetVar = Res. *)
          {pi = pHook, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 4, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutInt (2, z 0),
                Wam.Builtin ("int_gt", [1, 2], NONE),
                Wam.PutInt (2, z 10),
                Wam.Builtin ("int_add", [1, 2], SOME 3),
                Wam.GetVal (0, 3),
                Wam.Proceed
              ]}
           ]},
          (* trigger_hook(ValIn, X, Y):
             put_attr(X, my_att, Y), X = ValIn, nonvar(Y).
             Verifies in-place hook binds Y = ValIn + 10 AND persists into caller! *)
          {pi = pTrigger, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 3, nregs = 4, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutAtom (3, aMyAtt),
                Wam.Builtin ("put_attr", [1, 3, 2], NONE),
                Wam.Builtin ("unify", [1, 0], NONE),
                Wam.Builtin ("nonvar", [2], NONE),
                Wam.Proceed
              ]}
           ]},
          (* cut_fallback(X, Y):
             Clause 1: X = -3, !, Y = 111.  (fails in attr_unify_hook BEFORE NeckCut!)
             Clause 2: Y = 999. *)
          {pi = pCutFallback, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 2, nregs = 3, entry = 0,
           blocks = [
             {label = 0, instrs = [Wam.Try (1, 2)]},
             {label = 1, instrs = [
                Wam.GetInt (z ~3, 0),
                Wam.NeckCut,
                Wam.GetInt (z 111, 1),
                Wam.Proceed
              ]},
             {label = 2, instrs = [
                Wam.GetInt (z 999, 1),
                Wam.Proceed
              ]}
           ]}
        ]
      }
      val aProg' = lintRoundTrip aProg
      val aVm = WamInterp.create (aProg', WamInterp.defaultConfig)
      val aSt = WamInterp.state aVm
      val ax = PlTerm.freshVar aSt
      val ay = PlTerm.freshVar aSt
      val () =
        case WamInterp.runFirst (aVm, pTrigger, [PlTerm.Int (z 5), ax, ay]) of
          WamInterp.Success [_, rx, ry] =>
            (check ("in-place hook kept X = 5", PlTerm.termEq (rx, PlTerm.Int (z 5)));
             check ("in-place hook bound Y = 15 persisting to caller", PlTerm.termEq (ry, PlTerm.Int (z 15))))
        | _ => Expect.fail "trigger_hook failed"
      val () =
        check ("in-place hook failing on -3 rejects trigger_hook",
               case WamInterp.runFirst (aVm, pTrigger, [PlTerm.Int (z ~3), ax, ay]) of
                 WamInterp.Failure => true | _ => false)
      (* Failing hook before NeckCut must backtrack to clause 2 *)
      val bx = PlTerm.freshVar aSt
      val by = PlTerm.freshVar aSt
      val () = check ("attach my_att on bx", PlTerm.putAttr aSt (bx, aMyAtt, by))
      val () =
        case WamInterp.runFirst (aVm, pCutFallback, [bx, by]) of
          WamInterp.Success [rbx, rby] =>
            (check ("bx still unbound after hook rejected -3 before NeckCut",
                    case PlTerm.deref rbx of PlTerm.Var _ => true | _ => false);
             check ("fallback clause 2 bound Y = 999", PlTerm.termEq (rby, PlTerm.Int (z 999))))
        | _ => Expect.fail "cut_fallback failed"

      (* ---- Part C: attvar:'$run_attr_wakeup'/3 takes priority in place ---- *)
      val pRunAttrWakeup = pi ("attvar", "$run_attr_wakeup", 3)
      val wProg : Wam.program = {
        atoms = aAtoms, functors = Vector.fromList [], init = [],
        procs = [
          (* attvar:'$run_attr_wakeup'(_Mod, TargetVar, Val): Res is Val * 2, TargetVar = Res. *)
          {pi = pRunAttrWakeup, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 3, nregs = 5, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutInt (3, z 2),
                Wam.Builtin ("int_mul", [2, 3], SOME 4),
                Wam.GetVal (1, 4),
                Wam.Proceed
              ]}
           ]},
          {pi = pTrigger, det = Wam.Semidet, shift_free = true, dynamic = false,
           arity = 3, nregs = 4, entry = 0,
           blocks = [
             {label = 0, instrs = [
                Wam.PutAtom (3, aMyAtt),
                Wam.Builtin ("put_attr", [1, 3, 2], NONE),
                Wam.Builtin ("unify", [1, 0], NONE),
                Wam.Builtin ("nonvar", [2], NONE),
                Wam.Proceed
              ]}
           ]}
        ]
      }
      val wProg' = lintRoundTrip wProg
      val wVm = WamInterp.create (wProg', WamInterp.defaultConfig)
      val wSt = WamInterp.state wVm
      val wx = PlTerm.freshVar wSt
      val wy = PlTerm.freshVar wSt
      val () =
        case WamInterp.runFirst (wVm, pTrigger, [PlTerm.Int (z 21), wx, wy]) of
          WamInterp.Success [_, _, ry] =>
            check ("attvar:'$run_attr_wakeup'/3 ran in place -> Y = 42",
                   PlTerm.termEq (ry, PlTerm.Int (z 42)))
        | _ => Expect.fail "attvar:'$run_attr_wakeup'/3 test failed"
    in
      ()
    end

  fun testFix63AndOverflow () =
    let
      val maxF = PlTerm.fixMax
      val minF = PlTerm.fixMin
      val overMax = IntInf.+ (maxF, z 1)
      val underMin = IntInf.- (minF, z 1)
      val tMax = PlTerm.fromIntInf maxF
      val tMin = PlTerm.fromIntInf minF
      val tOver = PlTerm.fromIntInf overMax
      val tUnder = PlTerm.fromIntInf underMin
      val () = check ("fixMax maps to Fix",
                      case tMax of PlTerm.Fix _ => true | _ => false)
      val () = check ("fixMin maps to Fix",
                      case tMin of PlTerm.Fix _ => true | _ => false)
      val () = check ("fixMax + 1 maps to Int",
                      case tOver of PlTerm.Int k => k = overMax | _ => false)
      val () = check ("fixMin - 1 maps to Int",
                      case tUnder of PlTerm.Int k => k = underMin | _ => false)
      val st = PlTerm.newState ()
      val () = check ("mixed Fix 42 == Int 42",
                      PlTerm.termEq (PlTerm.Fix 42, PlTerm.Int (z 42)))
      val () = check ("mixed Fix 42 compare Int 42 = EQUAL",
                      PlTerm.termCompare st (PlTerm.Fix 42, PlTerm.Int (z 42)) = EQUAL)
      val v = PlTerm.freshVar st
      val () = check ("unify Fix 42 with Int 42",
                      PlTerm.unify st (PlTerm.Fix 42, PlTerm.Int (z 42)) = PlTerm.UnifyOk)
      val () = check ("unify var = Fix 42 then == Int 42",
                      PlTerm.unify st (v, PlTerm.Fix 42) = PlTerm.UnifyOk
                      andalso PlTerm.termEq (v, PlTerm.Int (z 42)))

      (* Interpreter Fix63 overflow & re-canonicalization check *)
      val atoms = PlTerm.newAtomTable ()
      val pMain = pi ("user", "fix_ov", 4)
      val prog : Wam.program = {
        atoms = PlTerm.atomTableToVector atoms,
        functors = Vector.fromList [],
        init = [],
        procs = [{
          pi = pMain, det = Wam.Det, shift_free = true, dynamic = false,
          arity = 4, nregs = 10, entry = 0,
          blocks = [{
            label = 0,
            instrs = [
              Wam.PutInt (4, maxF),
              Wam.PutInt (5, z 1),
              Wam.Builtin ("int_add", [4, 5], SOME 6),
              Wam.Builtin ("int_sub", [6, 5], SOME 7),
              Wam.PutInt (4, minF),
              Wam.Builtin ("int_sub", [4, 5], SOME 8),
              Wam.Builtin ("int_add", [8, 5], SOME 9),
              Wam.GetVal (0, 6),
              Wam.GetVal (1, 7),
              Wam.GetVal (2, 8),
              Wam.GetVal (3, 9),
              Wam.Proceed
            ]
          }]
        }]
      }
      val vm = WamInterp.create (lintRoundTrip prog, WamInterp.defaultConfig)
      val stVm = WamInterp.state vm
      val (r0, r1, r2, r3) =
        (PlTerm.freshVar stVm, PlTerm.freshVar stVm, PlTerm.freshVar stVm, PlTerm.freshVar stVm)
    in
      case WamInterp.runFirst (vm, pMain, [r0, r1, r2, r3]) of
        WamInterp.Success [a0, a1, a2, a3] =>
          (check ("interp fixMax + 1 promoted to Int",
                  case PlTerm.deref a0 of PlTerm.Int k => k = overMax | _ => false);
           check ("interp (fixMax + 1) - 1 re-canonicalized to Fix",
                  case PlTerm.deref a1 of PlTerm.Fix _ => PlTerm.termEq (a1, tMax) | _ => false);
           check ("interp fixMin - 1 promoted to Int",
                  case PlTerm.deref a2 of PlTerm.Int k => k = underMin | _ => false);
           check ("interp (fixMin - 1) + 1 re-canonicalized to Fix",
                  case PlTerm.deref a3 of PlTerm.Fix _ => PlTerm.termEq (a3, tMin) | _ => false))
      | _ => Expect.fail "fix63 interpreter overflow test failed"
    end

  val tests =
    Test.describe "prolog/wam" [
      Test.it "pl-term-tables" testTables,
      Test.it "pl-term-trail-and-forward-slice" testTrailAndForwardSlice,
      Test.it "pl-term-cyclic-unify-and-occurs" testCyclicUnificationAndOccurs,
      Test.it "pl-term-order-and-attrs" testTermOrderAndAttributes,
      Test.it "wam-text-all-instrs" testWamTextAllInstrs,
      Test.it "wam-lint-faults" testWamLint,
      Test.it "wam-interp-append-nrev" testAppendAndNrev,
      Test.it "wam-interp-4queens" testQueens,
      Test.it "wam-interp-cut" testCut,
      Test.it "wam-interp-catch-throw-direct" testCatchThrowAndDirectCall,
      Test.it "wam-interp-reset-shift" testResetShift,
      Test.it "wam-interp-hooks-and-budget" testHooksAndBudget,
      Test.it "advanced-edge-cases" testAdvancedEdgeCases,
      Test.it "flat-strs-and-tidy-trail" testFlatStrsAndTidyTrail,
      Test.it "solver-trail-and-in-place-wakeup" testSolverTrailAndInPlaceWakeup,
      Test.it "m8-fix63-and-overflow" testFix63AndOverflow
    ]
end

structure WamMain = Main (struct val name = "prolog/wam" val tests = WamTest.tests end)
val () = WamMain.main ()
