(* libraries: test/unit unicode pretty random digest bdd logic rational math/algebra math/nt math/realinf math/poly *)
(* Milestone M14 security & DoS bomb-resistance negative test suite covering
   all 6 adversarial resource-exhaustion classes under a fixed 16 MiB VM heap
   (docs/plans/lib/logic.md, Security & M14). *)
structure LogicSecurityTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun addSym (s, name, argSorts, resultSort, props, syntax) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = props, syntax = syntax})

  fun repeatStr (0, _) = ""
    | repeatStr (n, s) =
        let
          fun go (0, acc) = String.concat acc
            | go (k, acc) = go (k - 1, s :: acc)
        in
          go (n, [])
        end

  (* ---- Class 1: Mixfix & Deep-Term AST Bombs ---- *)

  fun testClass1MixfixAndDeepTermBombs () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, aSym) = addSym (s, "a", [], iSort, [], NONE)
      val (s, fSym) = addSym (s, "f", [iSort, iSort], iSort, [], NONE)
      val (s, uSym) = addSym (s, "u", [iSort], iSort, [], SOME (Signature.prefixSpec ("-", 70)))
      val (s, _) = addSym (s, "plus", [iSort, iSort], iSort, [],
        SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (s, _) = addSym (s, "times", [iSort, iSort], iSort, [],
        SOME (Signature.infixSpec ("*", 50, Signature.AssocRight)))
      val (s, _) = addSym (s, "amb1", [iSort, iSort], iSort, [],
        SOME (Signature.infixSpec ("#", 50, Signature.AssocLeft)))
      val (s, _) = addSym (s, "amb2", [iSort, iSort], iSort, [],
        SOME (Signature.infixSpec ("#", 50, Signature.AssocLeft)))
      val (s, _) = addSym (s, "if1", [iSort, iSort], iSort, [],
        SOME {
          parts = [Signature.Token "if", Signature.Hole, Signature.Token "then", Signature.Hole],
          precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
        })
      val (s, _) = addSym (s, "if2", [iSort, iSort, iSort], iSort, [],
        SOME {
          parts = [Signature.Token "if", Signature.Hole, Signature.Token "then", Signature.Hole,
                   Signature.Token "else", Signature.Hole],
          precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
        })

      fun isLimit (Mixfix.ParseFailed (Mixfix.LimitExceeded _)) = true
        | isLimit _ = false

      fun isAmbig (Mixfix.ParseFailed (Mixfix.AmbiguousParse {readings, ...})) =
            List.length readings >= 2
        | isAmbig _ = false

      val baseOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME iSort, varEnv = []
      }

      (* 1a. maxInputBytes / maxTokens / maxChartItems for FO and HO *)
      val () = check ("FO maxInputBytes bomb rejected",
        isLimit (Mixfix.parseTerm
          {maxInputBytes = 16, maxTokens = 8192, maxChartItems = 200000,
           defaultSort = SOME iSort, varEnv = []}
          (s, "a + a + a + a + a + a + a")))

      val () = check ("FO maxTokens bomb rejected",
        isLimit (Mixfix.parseTerm
          {maxInputBytes = 65536, maxTokens = 6, maxChartItems = 200000,
           defaultSort = SOME iSort, varEnv = []}
          (s, "a + a + a + a")))

      val () = check ("FO maxChartItems bomb rejected",
        isLimit (Mixfix.parseTerm
          {maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 25,
           defaultSort = SOME iSort, varEnv = []}
          (s, "a + a + a + a + a + a")))

      val hs = HoTerm.fromFoSig s
      val tyI = HoTerm.Base iSort
      val () = check ("HO maxInputBytes bomb rejected",
        isLimit (Mixfix.parseHoTerm
          {maxInputBytes = 12, maxTokens = 8192, maxChartItems = 200000,
           defaultTy = SOME tyI, freeEnv = [], metaEnv = []}
          (hs, "a + a + a + a + a")))
      val () = check ("HO maxTokens bomb rejected",
        isLimit (Mixfix.parseHoTerm
          {maxInputBytes = 65536, maxTokens = 5, maxChartItems = 200000,
           defaultTy = SOME tyI, freeEnv = [], metaEnv = []}
          (hs, "a + a + a + a")))
      val () = check ("HO maxChartItems bomb rejected",
        isLimit (Mixfix.parseHoTerm
          {maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 25,
           defaultTy = SOME tyI, freeEnv = [], metaEnv = []}
          (hs, "a + a + a + a + a")))

      (* 1b. Exponentially ambiguous mixfix grammars *)
      val expAmb = "a" ^ repeatStr (14, " # a")
      val () = check ("exponentially ambiguous mixfix chain rejected with AmbiguousParse",
        isAmbig (Mixfix.parseTerm baseOpts (s, expAmb)))
      val () = check ("mixed assoc equal-precedence ambiguity detected",
        isAmbig (Mixfix.parseTerm baseOpts (s, "a * a + a")))
      val () = check ("dangling-else ambiguity detected",
        isAmbig (Mixfix.parseTerm baseOpts (s, "if a then if a then a else a")))

      (* 1c. Deep term AST > maxTermDepth = 512 *)
      val () = check ("Term.maxTermDepth = 512", Term.maxTermDepth = 512)
      val () = check ("Term.maxTermNodes = 200000", Term.maxTermNodes = 200000)

      fun mkDeepUnary (0, acc) = acc
        | mkDeepUnary (k, acc) = mkDeepUnary (k - 1, Term.App (uSym, [acc]))
      val deepTerm = mkDeepUnary (530, Term.mkConst aSym)
      val () = check ("depth > 512 rejected by Term.validate",
        raisesLogicError (fn () => Term.validate (s, deepTerm)))
      val () = check ("depth > 512 rejected by Term.sortOf",
        raisesLogicError (fn () => Term.sortOf (s, deepTerm)))

      val deepPrefixStr = repeatStr (530, "- ") ^ "a"
      val () = check ("depth > 512 mixfix input rejected cleanly",
        case Mixfix.parseTerm baseOpts (s, deepPrefixStr) of
          Mixfix.ParseFailed _ => true
        | Mixfix.Parsed _ => false)

      (* 1d. Exponential shared-DAG term f(t, t) iterated 30 times = 2^30 logical nodes *)
      fun mkDag (0, acc) = acc
        | mkDag (k, acc) = mkDag (k - 1, Term.App (fSym, [acc, acc]))
      val dag30 = mkDag (30, Term.mkConst aSym)
      val () = check ("2^30 shared-DAG term rejected by Term.validate in microseconds",
        raisesLogicError (fn () => Term.validate (s, dag30)))
      val () = check ("2^30 shared-DAG term rejected by Term.sortOf in microseconds",
        raisesLogicError (fn () => Term.sortOf (s, dag30)))

      (* 1e. Exponential HO inferred-type DAG bomb & 30-step Arrow type DAG bomb *)
      fun mkTyDag (0, acc) = acc
        | mkTyDag (k, acc) = mkTyDag (k - 1, HoTerm.Arrow (acc, acc))
      val tyDag30 = mkTyDag (30, tyI)
      val () = check ("2^30 Arrow type DAG bomb rejected by HoTerm.addConst",
        raisesLogicError (fn () =>
          HoTerm.addConst (hs, {name = "dagTy", ty = tyDag30, syntax = NONE, binder = NONE})))
      val () = check ("2^30 Arrow type DAG bomb rejected by HoTerm.typeOf",
        raisesLogicError (fn () =>
          HoTerm.typeOf (hs, HoTerm.Free {name = "v", index = 0, ty = tyDag30})))
      val tyBombParams = String.concatWith " " (List.tabulate (21, fn k => "x" ^ Int.toString k))
      val tyBombBody =
        String.concatWith " + "
          (List.tabulate (20, fn k =>
             let
               val cur = "x" ^ Int.toString (k + 1)
               val prev = "x" ^ Int.toString k
             in
               cur ^ " " ^ prev ^ " " ^ prev
             end))
      val tyBombInput = "\\" ^ tyBombParams ^ ". " ^ tyBombBody
      val () = check ("HO exponential type-inference bomb stopped cleanly with LimitExceeded",
        isLimit (Mixfix.parseHoTerm
          {maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
           defaultTy = SOME tyI, freeEnv = [], metaEnv = []}
          (hs, tyBombInput)))
    in
      ()
    end

  (* ---- Class 2: Non-Terminating Higher-Order Beta-Reduction Bombs ---- *)

  fun testClass2HoBetaReductionBombs () =
    let
      val () = check ("HoTerm.maxBetaSteps = 200000", HoTerm.maxBetaSteps = 200000)
      val uSort = #univSort Theories.untypedLambda
      val tyU = HoTerm.Base uSort

      (* 2a. Untyped Omega combinator: (\x. x x) (\x. x x) *)
      val selfApp = HoTerm.Lam ("x", tyU, HoTerm.App (HoTerm.Bound 0, HoTerm.Bound 0))
      val omega = HoTerm.App (selfApp, selfApp)
      val () = check ("Omega (\\x. x x)(\\x. x x) stopped by maxSteps",
        raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = 200} omega))

      (* 2b. Exponential Church-numeral tower: (c3_2 c3_1) c3_0 = 3^(3^3) = 3^27 steps/nodes *)
      val stHs = #hoSig Theories.simplyTypedLambda
      val tyA = HoTerm.Base (#sortA Theories.simplyTypedLambda)
      fun arrow (a, b) = HoTerm.Arrow (a, b)
      val tyD0 = tyA
      val tyD1 = arrow (tyA, tyA)
      val tyD2 = arrow (tyD1, tyD1)
      fun mkChurch (n : int, domTy : HoTerm.ty) : HoTerm.t =
        let
          fun iter 0 = HoTerm.Bound 0
            | iter k = HoTerm.App (HoTerm.Bound 1, iter (k - 1))
        in
          HoTerm.Lam ("f", arrow (domTy, domTy), HoTerm.Lam ("x", domTy, iter n))
        end
      val c3_0 = mkChurch (3, tyD0)
      val c3_1 = mkChurch (3, tyD1)
      val c3_2 = mkChurch (3, tyD2)
      (* (c3_2 c3_1) c3_0 computes 3^(3^3) = 3^27 = 7,625,597,484,987! *)
      val tower = HoTerm.App (HoTerm.App (c3_2, c3_1), c3_0)
      val () = check ("simply-typed Church tower 3^(3^3) well-typed",
        HoTerm.typeOf (stHs, tower) = tyD2)
      val () = check ("Church tower stopped cleanly by betaNormalize maxSteps",
        raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = 300} tower))
      val () = check ("Church tower stopped cleanly by betaEtaNormalize maxSteps",
        raisesLogicError (fn () => HoTerm.betaEtaNormalize {maxSteps = 300} (stHs, tower)))

      (* 2c. Negative/zero maxSteps and deep HO term rejected *)
      val () = check ("betaNormalize rejects negative maxSteps",
        raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = ~1} c3_0))
      fun mkDeepLam (0, body) = body
        | mkDeepLam (k, body) = mkDeepLam (k - 1, HoTerm.Lam ("x", tyA, body))
      val deepHo = mkDeepLam (530, HoTerm.Bound 0)
      val () = check ("deep HO lambda (> 512) rejected by typeOf",
        raisesLogicError (fn () => HoTerm.typeOf (stHs, deepHo)))
    in
      ()
    end

  (* ---- Class 3: AC / Diophantine & Syntactic Exponential Unifier Bombs ---- *)

  fun testClass3UnifierBombs () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, fSym) = addSym (s, "f", [iSort, iSort], iSort, [], NONE)
      val (s, zSym) = addSym (s, "0", [], iSort, [], NONE)
      val (s, plusSym) = addSym (s, "+", [iSort, iSort], iSort,
        [Signature.Associative, Signature.Commutative, Signature.Identity zSym], NONE)
      val (s, comSym) = addSym (s, "c", [iSort, iSort], iSort, [Signature.Commutative], NONE)

      (* 3a. 30-step exponential syntactic unifier DAG:
         x_1 = f(x_0, x_0), x_2 = f(x_1, x_1), ..., x_30 = f(x_29, x_29) *)
      fun xVar k = Term.mkVar ("x" ^ Int.toString k, iSort)
      val dagEqs =
        List.tabulate (30, fn k =>
          let val prev = Term.Var (xVar k)
          in (Term.Var (xVar (k + 1)), Term.App (fSym, [prev, prev])) end)
      val () = check ("30-step exponential syntactic unifier DAG stopped by maxTermNodes",
        raisesLogicError (fn () =>
          case Unify.unifyList (s, dagEqs) of
            NONE => ()
          | SOME sub => ignore (Term.applySubst (sub, Term.Var (xVar 30)))))

      fun yVar k = Term.mkVar ("y" ^ Int.toString k, iSort)
      val yDagEqs =
        List.tabulate (30, fn k =>
          let val prev = Term.Var (yVar k)
          in (Term.Var (yVar (k + 1)), Term.App (fSym, [prev, prev])) end)
      val z0 = Term.mkConst zSym
      val twinUnsatEqs =
        dagEqs @ yDagEqs
        @ [(Term.Var (xVar 30), Term.Var (yVar 30)),
           (Term.Var (xVar 0), z0),
           (Term.Var (yVar 0), Term.App (fSym, [z0, z0]))]
      val () = check ("30-step twin-DAG unsat unification returns NONE in linear time",
        not (Option.isSome (Unify.unifyList (s, twinUnsatEqs))))

      (* 3b. Massive AC Diophantine problem: x1+x2+x3+x4 = y1+y2+y3+y4+y5 *)
      fun plus (a, b) = Term.App (plusSym, [a, b])
      fun v nm = Term.Var (Term.mkVar (nm, iSort))
      val bigLhs = plus (v "x1", plus (v "x2", plus (v "x3", v "x4")))
      val bigRhs = plus (v "y1", plus (v "y2", plus (v "y3", plus (v "y4", v "y5"))))

      val () =
        case Unify.unifyAc
               {maxUnifiers = 12, maxSteps = 50000, maxDiophantineBasis = 40, maxTermNodes = 200000}
               (s, bigLhs, bigRhs) of
          Unify.Unifiers {unifiers, truncated} =>
            (check ("AC 4v5 bomb truncated under maxUnifiers=12", truncated);
             check ("AC 4v5 returned <= 12 unifiers", List.length unifiers <= 12);
             check ("AC 4v5 returned unifiers all verify",
                    List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryAc, [(bigLhs, bigRhs)], sub)) unifiers))
        | Unify.NotUnifiable => check ("AC 4v5 must truncate, not report NotUnifiable", false)

      val () =
        case Unify.unifyAc
               {maxUnifiers = 1000, maxSteps = 50000, maxDiophantineBasis = 4, maxTermNodes = 200000}
               (s, bigLhs, bigRhs) of
          Unify.Unifiers {truncated, ...} =>
            check ("AC 4v5 truncated by maxDiophantineBasis=4", truncated)
        | Unify.NotUnifiable => check ("AC 4v5 basis cap must truncate", false)

      val (s, c1Sym) = addSym (s, "c1", [], iSort, [], NONE)
      val (s, c2Sym) = addSym (s, "c2", [], iSort, [], NONE)
      val (s, c3Sym) = addSym (s, "c3", [], iSort, [], NONE)
      val (s, c4Sym) = addSym (s, "c4", [], iSort, [], NONE)
      val (s, c5Sym) = addSym (s, "c5", [], iSort, [], NONE)
      val ac1ConstsRhs =
        plus (Term.mkConst c1Sym,
          plus (Term.mkConst c2Sym,
            plus (Term.mkConst c3Sym,
              plus (Term.mkConst c4Sym, Term.mkConst c5Sym))))

      (* AC1 x1+x2+x3+x4 = c1+c2+c3+c4+c5 has 4^5 = 1024 minimal AC1 unifiers -> truncates cleanly *)
      val () =
        case Unify.unifyAc1
               {maxUnifiers = 10, maxSteps = 20000, maxDiophantineBasis = 40, maxTermNodes = 200000}
               (s, bigLhs, ac1ConstsRhs) of
          Unify.Unifiers {unifiers, truncated} =>
            (check ("AC1 4-var vs 5-const (1024 unifiers) truncated under maxUnifiers=10", truncated);
             check ("AC1 returned <= 10 verified unifiers",
                    List.length unifiers <= 10
                    andalso List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryAc1, [(bigLhs, ac1ConstsRhs)], sub)) unifiers))
        | Unify.NotUnifiable => check ("AC1 4v5 must truncate", false)

      val () =
        case Unify.unifyAc1
               {maxUnifiers = 100, maxSteps = 20000, maxDiophantineBasis = 4, maxTermNodes = 200000}
               (s, bigLhs, bigRhs) of
          Unify.Unifiers {truncated, ...} =>
            check ("AC1 4v5 truncated by maxDiophantineBasis=4", truncated)
        | Unify.NotUnifiable => check ("AC1 basis cap must truncate", false)

      (* 3c. Exponential C-unification chain bomb: nested commutative binary tree *)
      fun cTree (0, idx) = v ("u" ^ Int.toString idx)
        | cTree (d, idx) = Term.App (comSym, [cTree (d - 1, idx * 2), cTree (d - 1, idx * 2 + 1)])
      fun cTreeR (0, idx) = v ("w" ^ Int.toString idx)
        | cTreeR (d, idx) = Term.App (comSym, [cTreeR (d - 1, idx * 2), cTreeR (d - 1, idx * 2 + 1)])
      val cLhs = cTree (4, 1)
      val cRhs = cTreeR (4, 1)
      val () =
        case Unify.unifyC
               {maxUnifiers = 16, maxSteps = 2000, maxDiophantineBasis = 64, maxTermNodes = 200000}
               (s, cLhs, cRhs) of
          Unify.Unifiers {unifiers, truncated} =>
            (check ("C-unification 2^15 tree bomb truncated under maxUnifiers=16", truncated);
             check ("C-unification returned <= 16 valid unifiers",
                    List.length unifiers <= 16
                    andalso List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryC, [(cLhs, cRhs)], sub)) unifiers))
        | Unify.NotUnifiable => check ("C-unification tree bomb must truncate", false)

      (* 3d. Invalid budget rejected *)
      val () = check ("invalid maxUnifiers = 0 raises LogicError",
        raisesLogicError (fn () =>
          Unify.unifyAc {maxUnifiers = 0, maxSteps = 100, maxDiophantineBasis = 10, maxTermNodes = 1000}
            (s, plus (v "x", v "y"), plus (v "u", v "w"))))
    in
      ()
    end

  (* ---- Class 4: Diverging TRS, Completion & FOL Saturation Bombs ---- *)

  fun testClass4TrsCompletionFolBombs () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, oSort) = Signature.addSort (s, "o")
      val (s, aSym) = addSym (s, "a", [], iSort, [], NONE)
      val (s, bSym) = addSym (s, "b", [], iSort, [], NONE)
      val (s, fSym) = addSym (s, "f", [iSort], iSort, [], NONE)
      val (s, gSym) = addSym (s, "g", [iSort], iSort, [], NONE)
      val (s, dSym) = addSym (s, "d", [iSort], iSort, [], NONE)
      val (s, pairSym) = addSym (s, "pair", [iSort, iSort], iSort, [], NONE)
      val (s, plusSym) = addSym (s, "+", [iSort, iSort], iSort,
        [Signature.Associative, Signature.Commutative], NONE)
      val (s, pSym) = addSym (s, "P", [iSort], oSort, [], NONE)

      val vx = Term.mkVar ("x", iSort)
      val x = Term.Var vx
      val ta = Term.mkConst aSym
      val tb = Term.mkConst bSym
      fun f t = Term.App (fSym, [t])
      fun g t = Term.App (gSym, [t])

      (* 4a. Non-terminating rewrite rule f(x) -> f(f(x)) *)
      val loopTrs : Rewrite.trs = {
        sign = s,
        rules = [{name = "grow", lhs = f x, rhs = f (f x)}]
      }
      val () = check ("f(x) -> f(f(x)) stopped cleanly by Innermost maxSteps",
        raisesLogicError (fn () =>
          Rewrite.normalize {maxSteps = 50, maxTermNodes = 1000} Rewrite.Innermost (loopTrs, f ta)))
      val () = check ("f(x) -> f(f(x)) stopped cleanly by Outermost maxSteps",
        raisesLogicError (fn () =>
          Rewrite.normalize {maxSteps = 50, maxTermNodes = 1000} Rewrite.Outermost (loopTrs, f ta)))

      (* Exponential node-duplicating TRS: d(x) -> pair(d(x), d(x)) *)
      val dupTrs : Rewrite.trs = {
        sign = s,
        rules = [{name = "dup", lhs = Term.App (dSym, [x]),
                  rhs = Term.App (pairSym, [Term.App (dSym, [x]), Term.App (dSym, [x])])}]
      }
      val () = check ("duplicating TRS stopped cleanly by maxTermNodes",
        raisesLogicError (fn () =>
          Rewrite.normalize {maxSteps = 500, maxTermNodes = 128} Rewrite.Outermost
            (dupTrs, Term.App (dSym, [ta]))))

      (* Diverging AC rewrite rule: f(x) -> f(x + a) *)
      val acLoopTrs : Rewrite.trs = {
        sign = s,
        rules = [{name = "ac_grow", lhs = f x, rhs = f (Term.App (plusSym, [x, ta]))}]
      }
      val () = check ("diverging AC TRS stopped cleanly by normalizeAc budget",
        raisesLogicError (fn () =>
          Rewrite.normalizeAc {maxSteps = 40, maxTermNodes = 500} (acLoopTrs, f ta)))

      (* 4b. Diverging completion system: f(g(f(x))) = g(f(f(x))) under Lpo [f, g, ...] *)
      val divOrd = TermOrder.Lpo [fSym, gSym, pairSym, plusSym, dSym, aSym, bSym, pSym]
      val divEqs = [(f (g (f x)), g (f (f x)))]
      val tightComp : Completion.budget = {
        maxIterations = 35, maxRules = 16, maxEquations = 64,
        maxTermNodes = 2000, rewriteSteps = 200
      }
      val () = check ("classicKnuthBendix diverging system -> BudgetExhausted",
        case Completion.classicKnuthBendix tightComp (s, divOrd, divEqs) of
          Completion.BudgetExhausted _ => true
        | _ => false)
      val () = check ("huetCompletion diverging system -> BudgetExhausted",
        case Completion.huetCompletion tightComp (s, divOrd, divEqs) of
          Completion.BudgetExhausted _ => true
        | _ => false)
      val () = check ("orderedCompletion diverging system -> BudgetExhausted",
        case Completion.orderedCompletion tightComp (s, divOrd, divEqs) of
          Completion.BudgetExhausted _ => true
        | _ => false)
      val () = check ("petersonStickelAcCompletion diverging system -> BudgetExhausted",
        case Completion.petersonStickelAcCompletion tightComp (s, divOrd, divEqs) of
          Completion.BudgetExhausted _ => true
        | _ => false)

      (* 4c. Infinite Herbrand-universe FOL saturation loop *)
      val infAxioms = [
        Fol.FAtom (Fol.Pred (pSym, [ta])),
        Fol.FForall (vx, Fol.FImpl (Fol.FAtom (Fol.Pred (pSym, [x])),
                                    Fol.FAtom (Fol.Pred (pSym, [f x]))))
      ]
      val infGoal = Fol.FAtom (Fol.Pred (pSym, [tb]))
      val tightFol : Fol.prover_budget = {
        maxGivenClauses = 20, maxClauses = 120, maxClauseLiterals = 16, maxTermNodes = 1000
      }
      val kbo = TermOrder.defaultKbo s
      fun checkFolBudget (modeName, mode) =
        check ("FOL " ^ modeName ^ " infinite Herbrand loop -> BudgetExhausted",
          case Fol.proveEntailment tightFol {
                 sign = s, mode = mode, order = kbo, axioms = infAxioms, goal = infGoal
               } of
            Fol.BudgetExhausted _ => true
          | _ => false)
      val () = checkFolBudget ("PureBinaryResolution", Fol.PureBinaryResolution)
      val () = checkFolBudget ("OrderedResolution", Fol.OrderedResolution)
      val () = checkFolBudget ("Superposition", Fol.Superposition)
    in
      ()
    end

  (* ---- Class 5: Buchberger Doubly-Exponential Ideal & ROBDD Node Bombs ---- *)

  fun testClass5BuchbergerAndRobddBombs () =
    let
      fun ratI n = MathAlg.RatField.fromInt (IntInf.fromInt n)
      fun mkMono xs = Vector.fromList xs

      (* Cyclic-4 ideal over Q (non-trivial Buchberger expansion) *)
      val rC4 : RatGroebner.ring = {
        spec = {vars = Vector.fromList ["x", "y", "z", "w"]}, order = RatGroebner.Lex
      }
      val c4Gens = [
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 0, 0, 0]), (ratI 1, mkMono [0, 1, 0, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 0]), (ratI 1, mkMono [0, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 0, 0]), (ratI 1, mkMono [0, 1, 1, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 1]), (ratI 1, mkMono [1, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 0]), (ratI 1, mkMono [0, 1, 1, 1]),
                                     (ratI 1, mkMono [1, 0, 1, 1]), (ratI 1, mkMono [1, 1, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 1]), (ratI (~1), mkMono [0, 0, 0, 0])])
      ]

      fun isExhausted (RatGroebner.BudgetExhausted _) = true
        | isExhausted (RatGroebner.ReducedBasis _) = false

      (* 5a. Exercise each individual Buchberger budget guard *)
      val () = check ("Buchberger maxSPolys=2 cap triggers BudgetExhausted",
        isExhausted (RatGroebner.groebnerWith
          {maxSPolys = 2, maxBasisSize = 256, maxDegree = 64, maxTerms = 20000}
          (rC4, c4Gens)))

      val () = check ("Buchberger maxBasisSize=4 cap triggers BudgetExhausted",
        isExhausted (RatGroebner.groebnerWith
          {maxSPolys = 5000, maxBasisSize = 4, maxDegree = 64, maxTerms = 20000}
          (rC4, c4Gens)))

      val () = check ("Buchberger maxDegree=3 cap triggers BudgetExhausted",
        isExhausted (RatGroebner.groebnerWith
          {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 3, maxTerms = 20000}
          (rC4, c4Gens)))

      val () = check ("Buchberger maxTerms=6 cap triggers BudgetExhausted",
        isExhausted (RatGroebner.groebnerWith
          {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 64, maxTerms = 6}
          (rC4, c4Gens)))

      (* Also verify Gf2Groebner budget cap on a 6-var Boolean ideal *)
      val rGf2 : Gf2Groebner.ring = {
        spec = {vars = Vector.fromList ["x0", "x1", "x2", "x3", "x4", "x5"]}, order = Gf2Groebner.Lex
      }
      fun gf2Var i =
        Gf2Groebner.fromTerms (rGf2, [(MathAlg.Gf2Field.one, Vector.tabulate (6, fn k => if k = i then 1 else 0))])
      val gf2Gens =
        List.tabulate (6, fn i =>
          let val xi = gf2Var i
          in Gf2Groebner.add (Gf2Groebner.mul (xi, xi), xi) end)
        @ [Gf2Groebner.add
             (Gf2Groebner.mul (gf2Var 0, gf2Var 3),
              Gf2Groebner.add
                (Gf2Groebner.mul (gf2Var 1, gf2Var 4),
                 Gf2Groebner.mul (gf2Var 2, gf2Var 5)))]
      val () = check ("Gf2Groebner tight maxSPolys=1 cap triggers BudgetExhausted",
        case Gf2Groebner.groebnerWith
               {maxSPolys = 1, maxBasisSize = 128, maxDegree = 32, maxTerms = 5000}
               (rGf2, gf2Gens) of
          Gf2Groebner.BudgetExhausted _ => true
        | Gf2Groebner.ReducedBasis _ => false)

      (* 5b. Adversarial ROBDD node-explosion bomb:
         Interleaved equality comparator (x1 <-> x13) /\ ... /\ (x12 <-> x24)
         requires 2^12 = 4096 nodes in bad variable order 1..24 -> rejected at maxNodes = 256! *)
      val () = check ("ROBDD bad-order comparator bomb capped cleanly at maxNodes=256",
        (let
           val mgr = Bdd.createWithLimit {maxNodes = 256}
           fun build (i, acc) =
             if i > 12 then acc
             else
               let
                 val eqI = Bdd.iff (mgr, Bdd.var (mgr, i), Bdd.var (mgr, i + 12))
               in
                 build (i + 1, Bdd.conj (mgr, acc, eqI))
               end
         in
           ignore (build (1, Bdd.one mgr));
           false
         end) handle Bdd.NodeLimit => true)

      val () = check ("createWithLimit rejects non-positive maxNodes",
        (ignore (Bdd.createWithLimit {maxNodes = 0}); false) handle Domain => true)
    in
      ()
    end

  (* ---- Class 6: Malformed DIMACS / TPTP, Finite-Algebra & Modal World-Explosion Bombs ---- *)

  fun testClass6DimacsTptpAlgebraModalBombs () =
    let
      (* 6a. DIMACS header bombs & malformed CNFs *)
      val () = check ("Sat.maxDimacsClauses = 1000000", Sat.maxDimacsClauses = 1000000)
      val () = check ("oversized DIMACS header p cnf 100000000 100000000 rejected",
        raisesLogicError (fn () => Sat.parseDimacs "p cnf 100000000 100000000\n1 0\n"))
      val () = check ("negative DIMACS header rejected",
        raisesLogicError (fn () => Sat.parseDimacs "p cnf -5 1\n1 0\n"))
      val () = check ("out-of-range DIMACS literal rejected",
        raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n5 0\n"))
      val () = check ("malformed DIMACS non-integer rejected",
        raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\nabc 0\n"))
      val () = check ("validateCnf rejects zero literal",
        raisesLogicError (fn () =>
          Sat.validateCnf {numVars = 2, clauses = Vector.fromList [Vector.fromList [0]]}))
      val () = check ("validateCnf rejects out-of-range literal",
        raisesLogicError (fn () =>
          Sat.validateCnf {numVars = 2, clauses = Vector.fromList [Vector.fromList [~3]]}))
      val dimacsCommentBomb =
        "c " ^ CharVector.tabulate (Sat.maxDimacsBytes + 64, fn _ => #"x") ^ "\np cnf 1 1\n1 0\n"
      val () = check ("parseDimacs rejects giant comment-line bomb > maxDimacsBytes",
        raisesLogicError (fn () => Sat.parseDimacs dimacsCommentBomb))

      (* Hard PHP(6,5) under tiny conflict/decision cap -> Unknown cleanly *)
      fun mkPhp (pigeons : int, holes : int) : Sat.cnf =
        let
          fun v (p, h) = p * holes + h + 1
          val al =
            List.tabulate (pigeons, fn p =>
              Vector.fromList (List.tabulate (holes, fn h => v (p, h))))
          val am =
            List.concat
              (List.tabulate (holes, fn h =>
                List.concat
                  (List.tabulate (pigeons, fn p1 =>
                    List.tabulate (pigeons - p1 - 1, fn d =>
                      Vector.fromList [~(v (p1, h)), ~(v (p1 + 1 + d, h))])))))
        in
          {numVars = pigeons * holes, clauses = Vector.fromList (al @ am)}
        end
      val php65 = mkPhp (6, 5)
      val () = check ("CDCL on PHP(6,5) with maxConflicts=3 stops with CdclUnknown",
        case Sat.solveCdcl {maxConflicts = 3, maxDecisions = 50} php65 of
          Sat.CdclUnknown _ => true
        | _ => false)
      val () = check ("DPLL on PHP(6,5) with maxDecisions=10 stops with DpllUnknown",
        case Sat.solveDpll {maxConflicts = 10, maxDecisions = 10} php65 of
          Sat.DpllUnknown _ => true
        | _ => false)

      (* 6b. Malformed & deep-nesting TPTP bombs *)
      val () = check ("TPTP unterminated block comment rejected",
        raisesLogicError (fn () => Fol.parseTptp "/* never closed"))
      val () = check ("TPTP arity mismatch rejected",
        raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p(x) & p(x, y))."))
      val () = check ("TPTP pred/func clash rejected",
        raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p(a) & p(a) = b)."))
      val () = check ("TPTP duplicate conjecture rejected",
        raisesLogicError (fn () =>
          Fol.parseTptp "fof(c1, conjecture, p). fof(c2, conjecture, q)."))
      val deepTptp =
        "fof(bomb, axiom, " ^ repeatStr (300, "(") ^ "p" ^ repeatStr (300, ")") ^ ")."
      val () = check ("TPTP 300-deep paren nesting bomb rejected",
        raisesLogicError (fn () => Fol.parseTptp deepTptp))

      (* 6c. Huge finite-algebra carrier products > maxFiniteAssignments = 500000 *)
      val () = check ("UniversalAlgebra.maxFiniteAssignments = 500000",
        UniversalAlgebra.maxFiniteAssignments = 500000)
      val (sBig, dSort) = Signature.addSort (Signature.empty, "D")
      val (sBig, opSym) = addSym (sBig, "op", [dSort, dSort], dSort, [], NONE)
      val bigAlg = UniversalAlgebra.makeFiniteAlgebra {
        name = "Big10",
        sign = sBig,
        carriers = [(dSort, Vector.tabulate (10, Int.toString))],
        operations = [(opSym, fn [a, b] => (a + b) mod 10 | _ => ~1)]
      }
      fun mkVarChain 0 = Term.Var (Term.mkVar ("v0", dSort))
        | mkVarChain k = Term.App (opSym, [mkVarChain (k - 1), Term.Var (Term.mkVar ("v" ^ Int.toString k, dSort))])
      val () = check ("10^6 carrier product rejected by maxFiniteAssignments",
        raisesLogicError (fn () =>
          UniversalAlgebra.checkEquationFinite (bigAlg, (mkVarChain 5, mkVarChain 5))))
      val () = check ("10^20 carrier product rejected cleanly without Int overflow",
        raisesLogicError (fn () =>
          UniversalAlgebra.checkEquationFinite (bigAlg, (mkVarChain 19, mkVarChain 19))))

      (* Bounded countermodel finder respects tiny maxStates *)
      val gSign = #sign Theories.group
      val gSort = Signature.requireSort (gSign, "g")
      val gMul = Signature.requireSymbol (gSign, "*")
      val gx = Term.Var (Term.mkVar ("x", gSort))
      val gy = Term.Var (Term.mkVar ("y", gSort))
      val () = check ("findCountermodel respects tiny maxStates = 5",
        not (Option.isSome (UniversalAlgebra.findCountermodel {
          sign = gSign,
          axioms = List.map #2 (#axioms Theories.group),
          goal = (Term.App (gMul, [gx, gy]), Term.App (gMul, [gy, gx])),
          maxDomainSize = 6,
          maxStates = 5
        })))

      (* 6d. Modal world-explosion / node-explosion / depth bombs *)
      fun wideDiamonds (0, acc) = acc
        | wideDiamonds (k, acc) =
            wideDiamonds (k - 1,
              Modal.MAnd (Modal.MDiamond ("", Modal.MVar ("p" ^ Int.toString k)), acc))
      val wideFormula = Modal.MNot (wideDiamonds (12, Modal.MTop))
      val () = check ("modal wide diamond branching stopped by maxWorlds = 5",
        case Modal.decide {maxWorlds = 5, maxNodes = 50000, maxDepth = 256} (Modal.SysK, wideFormula) of
          Modal.BudgetExhausted _ => true
        | _ => false)

      fun deepDiamonds 0 = Modal.MVar "p"
        | deepDiamonds k = Modal.MDiamond ("", deepDiamonds (k - 1))
      val deepModal = Modal.MNot (deepDiamonds 12)
      val () = check ("modal deep diamond chain stopped by maxDepth = 4",
        case Modal.decide {maxWorlds = 256, maxNodes = 50000, maxDepth = 4} (Modal.SysK, deepModal) of
          Modal.BudgetExhausted _ => true
        | _ => false)

      val () = check ("modal branching formula stopped by maxNodes = 10",
        case Modal.decide {maxWorlds = 256, maxNodes = 10, maxDepth = 256} (Modal.SysK, wideFormula) of
          Modal.BudgetExhausted _ => true
        | _ => false)
    in
      ()
    end

  val tests =
    Test.describe "logic/security"
      [Test.it "class1-mixfix-and-deep-term-ast-bombs" testClass1MixfixAndDeepTermBombs,
       Test.it "class2-ho-beta-reduction-bombs" testClass2HoBetaReductionBombs,
       Test.it "class3-unify-syntactic-ac-diophantine-bombs" testClass3UnifierBombs,
       Test.it "class4-diverging-trs-completion-fol-bombs" testClass4TrsCompletionFolBombs,
       Test.it "class5-buchberger-and-robdd-bombs" testClass5BuchbergerAndRobddBombs,
       Test.it "class6-dimacs-tptp-algebra-modal-bombs" testClass6DimacsTptpAlgebraModalBombs]
end

structure LogicSecurityTestsMain =
  Main (struct val name = "logic/security" val tests = LogicSecurityTests.tests end)
val () = LogicSecurityTestsMain.main ()
