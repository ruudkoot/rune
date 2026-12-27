(* M15 capped-heap bomb-resistance proof: verifies all six lib/logic
   adversarial bomb classes are cleanly rejected or bounded inside a hard
   16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216) without
   OOM or stack overflow (docs/plans/lib/logic.md, M15):
     1. mixfix-and-term-ast-bombs: maxInputBytes / maxTokens / maxChartItems /
        AmbiguousParse caps, 30-step exponential shared-DAG term (2^31 - 1
        logical nodes), and linear chain exceeding maxTermDepth = 512
     2. ho-beta-reduction-bombs: untyped Omega (\x. x x)(\x. x x), exponential
        duplicating lambda chain, untyped & well-typed Church-numeral towers,
        and substFree exponential doubling bomb
     3. ac-diophantine-and-syntactic-unifier-bombs: 30-step exponential
        syntactic unifier DAG (forward, reversed, cyclic), massive AC / AC1
        Diophantine problem x1+x2+x3+x4 = y1+y2+y3+y4+y5 bounded by
        maxDiophantineBasis / maxUnifiers / maxSteps
     4. diverging-trs-completion-and-fol-bombs: non-terminating rewrite rule
        f(x) -> f(f(x)) and duplicating rule, diverging Knuth-Bendix / Huet /
        Ordered / AC completion, and infinite Herbrand-universe FOL saturation
     5. buchberger-ideal-and-robdd-bombs: doubly-exponential Cyclic-5 Lex and
        tight-capped Cyclic-4 / F2 ideals under maxSPolys / maxBasisSize /
        maxDegree / maxTerms, plus adversarial interleaved ROBDD node bombs
     6. dimacs-tptp-finite-alg-and-modal-bombs: oversized DIMACS headers
        (p cnf 100000000 100000000), malformed TPTP & out-of-range literals,
        huge finite-algebra carrier products (> maxFiniteAssignments), and
        exponential modal branching / world-explosion formulas *)
structure LogicBombBound =
struct
  fun raisesLogicError (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "logic-error", run = f, isExpected = fn Signature.LogicError _ => true | _ => false}

  fun addSym (s, name, argSorts, resultSort, props, syntax) =
    Signature.addSymbol (s, {
      name = name,
      argSorts = argSorts,
      resultSort = resultSort,
      props = props,
      syntax = syntax
    })

  fun repeatStr (n : int, chunk : string) : string = BombHarness.repeatStr (chunk, n)

  fun isLimitExceeded (res : 'a Mixfix.parse_result) : bool =
    case res of
      Mixfix.ParseFailed (Mixfix.LimitExceeded _) => true
    | _ => false

  fun isAmbiguous (res : 'a Mixfix.parse_result) : bool =
    case res of
      Mixfix.ParseFailed (Mixfix.AmbiguousParse _) => true
    | _ => false

  fun isParseFailed (res : 'a Mixfix.parse_result) : bool =
    case res of
      Mixfix.ParseFailed _ => true
    | Mixfix.Parsed _ => false

  (* ---- Bomb 1: Mixfix & Deep-Term AST Bombs ---- *)

  fun testBomb1MixfixAndTermAst () : bool =
    let
      val constsOk =
        Term.maxTermDepth = 512
        andalso Term.maxTermNodes = 200000
        andalso Signature.maxSorts = 4096
        andalso Signature.maxSymbols = 16384

      (* Build deliberately ambiguous mixfix signature for chart & ambiguity bombs *)
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, _) = addSym (s0, "plus", [iSort, iSort], iSort, [],
                            SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (s2, _) = addSym (s1, "times", [iSort, iSort], iSort, [],
                            SOME (Signature.infixSpec ("*", 50, Signature.AssocRight)))
      val (s3, _) = addSym (s2, "uminus", [iSort], iSort, [],
                            SOME (Signature.prefixSpec ("-", 70)))
      val (s4, _) = addSym (s3, "op1", [iSort, iSort], iSort, [],
                            SOME (Signature.infixSpec ("#", 50, Signature.AssocLeft)))
      val (s5, _) = addSym (s4, "op2", [iSort, iSort], iSort, [],
                            SOME (Signature.infixSpec ("#", 50, Signature.AssocLeft)))
      val (s6, _) = addSym (s5, "if1", [iSort, iSort], iSort, [],
                            SOME {
                              parts = [Signature.Token "if", Signature.Hole,
                                       Signature.Token "then", Signature.Hole],
                              precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
                            })
      val (s7, _) = addSym (s6, "if2", [iSort, iSort, iSort], iSort, [],
                            SOME {
                              parts = [Signature.Token "if", Signature.Hole,
                                       Signature.Token "then", Signature.Hole,
                                       Signature.Token "else", Signature.Hole],
                              precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
                            })
      val (s8, f1Sym) = addSym (s7, "f1", [iSort], iSort, [], NONE)
      val (s9, f2Sym) = addSym (s8, "f2", [iSort, iSort], iSort, [], NONE)
      val (s10, c0Sym) = addSym (s9, "c0", [], iSort, [], NONE)

      val hsAmb = HoTerm.fromFoSig s10
      val defOpts : Mixfix.parse_options = {
        maxInputBytes = #maxInputBytes Mixfix.defaultParseOptions,
        maxTokens = #maxTokens Mixfix.defaultParseOptions,
        maxChartItems = #maxChartItems Mixfix.defaultParseOptions,
        defaultSort = SOME iSort,
        varEnv = []
      }
      val defHoOpts : Mixfix.ho_parse_options = {
        maxInputBytes = #maxInputBytes Mixfix.defaultHoParseOptions,
        maxTokens = #maxTokens Mixfix.defaultHoParseOptions,
        maxChartItems = #maxChartItems Mixfix.defaultHoParseOptions,
        defaultTy = SOME (HoTerm.Base iSort),
        freeEnv = [],
        metaEnv = []
      }

      (* 1a. Oversized input bytes (> default 65536 bytes and tight cap) *)
      val hugeBytesInput = repeatStr (17000, "a + ") ^ "a"
      val tightBytesOpts : Mixfix.parse_options = {
        maxInputBytes = 12, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME iSort, varEnv = []
      }
      val bytesOk =
        String.size hugeBytesInput > #maxInputBytes defOpts
        andalso isLimitExceeded (Mixfix.parseTerm defOpts (s10, hugeBytesInput))
        andalso raisesLogicError (fn () => Mixfix.parseTermExn defOpts (s10, hugeBytesInput))
        andalso isLimitExceeded (Mixfix.parseTerm tightBytesOpts (s10, "a + b + c + d + e"))
        andalso isLimitExceeded (Mixfix.parseHoTerm defHoOpts (hsAmb, hugeBytesInput))

      (* 1b. Oversized token stream (> default 8192 tokens and tight cap) *)
      val hugeTokensInput = repeatStr (4500, "a+") ^ "a"
      val tightTokOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 6, maxChartItems = 200000,
        defaultSort = SOME iSort, varEnv = []
      }
      val tokensOk =
        String.size hugeTokensInput < #maxInputBytes defOpts
        andalso isLimitExceeded (Mixfix.parseTerm defOpts (s10, hugeTokensInput))
        andalso raisesLogicError (fn () => Mixfix.parseTermExn defOpts (s10, hugeTokensInput))
        andalso isLimitExceeded (Mixfix.parseTerm tightTokOpts (s10, "a + b + c + d"))
        andalso isLimitExceeded (Mixfix.parseHoTerm defHoOpts (hsAmb, hugeTokensInput))

      (* 1c. Ambiguous & chart-exploding mixfix input *)
      val chartCapOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 30,
        defaultSort = SOME iSort, varEnv = []
      }
      val hoChartCapOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 30,
        defaultTy = SOME (HoTerm.Base iSort), freeEnv = [], metaEnv = []
      }
      val expAmbInput = "a # a # a # a # a # a # a # a # a # a"
      val deepPrefixInput = repeatStr (530, "- ") ^ "x"
      val chartAndAmbOk =
        isLimitExceeded (Mixfix.parseTerm chartCapOpts (s10, "a + b + c + d + e"))
        andalso isLimitExceeded (Mixfix.parseHoTerm hoChartCapOpts (hsAmb, "a + b + c + d + e"))
        andalso isAmbiguous (Mixfix.parseTerm defOpts (s10, "a * b + c"))
        andalso isAmbiguous (Mixfix.parseTerm defOpts (s10, "if a then if b then c else d"))
        andalso (case Mixfix.parseTerm defOpts (s10, expAmbInput) of
                   Mixfix.ParseFailed (Mixfix.AmbiguousParse {readings, ...}) =>
                     List.length readings >= 2 andalso List.length readings <= 4
                 | Mixfix.ParseFailed (Mixfix.LimitExceeded _) => true
                 | _ => false)
        andalso raisesLogicError (fn () => Mixfix.parseTermExn defOpts (s10, expAmbInput))
        andalso isParseFailed (Mixfix.parseTerm defOpts (s10, deepPrefixInput))

      (* 1d. Exponential shared-DAG term: f(t, t) iterated 30 times = 2^31 - 1 logical nodes *)
      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      fun makeDag (0, base) = base
        | makeDag (k, base) = makeDag (k - 1, Term.App (f2Sym, [base, base]))
      val dag30 = makeDag (30, Term.Var vx)
      val dag16 = makeDag (16, Term.mkConst c0Sym)
      val dagOk =
        raisesLogicError (fn () => Term.validate (s10, dag30))
        andalso raisesLogicError (fn () => Term.sortOf (s10, dag30))
        andalso raisesLogicError (fn () => Term.applySubst (Term.emptySubst, dag30))
        andalso raisesLogicError (fn () =>
                  Term.applySubst (Term.singletonSubst (vx, Term.mkConst c0Sym), dag30))
        andalso raisesLogicError (fn () =>
                  Term.applySubst (Term.singletonSubst (vx, dag16),
                                   Term.App (f2Sym, [Term.Var vx, Term.Var vx])))

      (* 1e. Linear chain exceeding maxTermDepth = 512 (and substitution-induced depth > 512) *)
      fun nestUnary (0, base) = base
        | nestUnary (k, base) = nestUnary (k - 1, Term.App (f1Sym, [base]))
      val depth513 = nestUnary (Term.maxTermDepth + 1, Term.Var vx)
      val depth600 = nestUnary (600, Term.Var vx)
      val depth300x = nestUnary (300, Term.Var vx)
      val depth300y = nestUnary (300, Term.Var vy)
      val depthOk =
        raisesLogicError (fn () => Term.validate (s10, depth513))
        andalso raisesLogicError (fn () => Term.sortOf (s10, depth600))
        andalso raisesLogicError (fn () => Term.applySubst (Term.emptySubst, depth513))
        andalso raisesLogicError (fn () =>
                  Term.applySubst (Term.singletonSubst (vx, depth300y), depth300x))
    in
      constsOk andalso bytesOk andalso tokensOk andalso chartAndAmbOk
      andalso dagOk andalso depthOk
    end

  (* ---- Bomb 2: Non-Terminating Higher-Order Beta-Reduction Bombs ---- *)

  fun testBomb2HoBetaReduction () : bool =
    let
      val constsOk = HoTerm.maxBetaSteps = 200000

      val (s0, uSort) = Signature.addSort (Signature.empty, "u")
      val hs0 = HoTerm.fromFoSig s0
      val tyU = HoTerm.Base uSort
      val tyUU = HoTerm.Arrow (tyU, tyU)
      val tyNat = HoTerm.Arrow (tyUU, tyUU)
      val tyNat1 = HoTerm.Arrow (tyNat, tyNat)
      val tyNat2 = HoTerm.Arrow (tyNat1, tyNat1)
      val (hs, gId) = HoTerm.addConst (hs0, {
        name = "g", ty = HoTerm.mkArrow ([tyU, tyU], tyU), syntax = NONE, binder = NONE
      })

      val va : HoTerm.ho_var = {name = "a", index = 0, ty = tyU}
      val vg : HoTerm.ho_var = {name = "g", index = 0, ty = HoTerm.mkArrow ([tyU, tyU], tyU)}

      (* 2a. Untyped Omega = (\x. x x)(\x. x x) *)
      val halfOmega = HoTerm.Lam ("x", tyU, HoTerm.App (HoTerm.Bound 0, HoTerm.Bound 0))
      val omega = HoTerm.App (halfOmega, halfOmega)
      val omegaOk =
        raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = 500} omega)
        andalso raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = 5000} omega)
        andalso raisesLogicError (fn () => HoTerm.betaEtaNormalize {maxSteps = 200} (hs, omega))

      (* 2b. Self-duplicating exponential lambda chain: (\x. g x x)^20 a -> 2^20 nodes *)
      val dupFn =
        HoTerm.Lam ("x", tyU, HoTerm.App (HoTerm.App (HoTerm.Free vg, HoTerm.Bound 0), HoTerm.Bound 0))
      fun chainDup (0, acc) = acc
        | chainDup (k, acc) = chainDup (k - 1, HoTerm.App (dupFn, acc))
      val dupOk =
        raisesLogicError (fn () =>
          HoTerm.betaNormalize {maxSteps = 5000} (chainDup (20, HoTerm.Free va)))

      (* 2c. Exponential Church-numeral tower (both untyped and well-typed beta-eta) *)
      fun churchUntyped (n : int) : HoTerm.t =
        let
          fun iter 0 = HoTerm.Bound 0
            | iter k = HoTerm.App (HoTerm.Bound 1, iter (k - 1))
        in
          HoTerm.Lam ("f", tyU, HoTerm.Lam ("x", tyU, iter n))
        end
      val c2u = churchUntyped 2
      (* c2 c2 c2 c2 c2 = 2^(2^(2^2)) = 65536 applications -> capped cleanly *)
      val untypedTower = HoTerm.mkApp (c2u, [c2u, c2u, c2u, c2u])

      fun churchAt (argTy : HoTerm.ty, n : int) : HoTerm.t =
        let
          fun iter 0 = HoTerm.Bound 0
            | iter k = HoTerm.App (HoTerm.Bound 1, iter (k - 1))
        in
          HoTerm.Lam ("f", HoTerm.Arrow (argTy, argTy), HoTerm.Lam ("x", argTy, iter n))
        end
      (* Well-typed 3^(3^3) = 3^27 = 7,625,597,484,987 via Church numerals at levels 0, 1, 2:
         (c3_2 c3_1) : tyNat -> tyNat represents 3^3 = 27 at level 1;
         ((c3_2 c3_1) c3_0) : tyNat represents 3^27! *)
      val c3Lvl0 = churchAt (tyU, 3)
      val c3Lvl1 = churchAt (tyUU, 3)
      val c3Lvl2 = churchAt (tyNat, 3)
      val _ = tyNat2
      val typedTower = HoTerm.App (HoTerm.App (c3Lvl2, c3Lvl1), c3Lvl0)
      val churchOk =
        HoTerm.typeOf (hs, typedTower) = tyNat
        andalso raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = 2000} untypedTower)
        andalso raisesLogicError (fn () => HoTerm.betaEtaNormalize {maxSteps = 1000} (hs, typedTower))

      (* 2d. Exponential substFree doubling bomb *)
      fun makeSubstBomb (0, acc) = acc
        | makeSubstBomb (k, acc) =
            makeSubstBomb (k - 1,
              HoTerm.substFree (va, HoTerm.mkApp (HoTerm.Const gId, [HoTerm.Free va, HoTerm.Free va]), acc))
      val substBombOk =
        raisesLogicError (fn () => makeSubstBomb (20, HoTerm.Free va))
    in
      constsOk andalso omegaOk andalso dupOk andalso churchOk andalso substBombOk
    end

  (* ---- Bomb 3: AC / Diophantine & Syntactic Exponential Unifier Bombs ---- *)

  fun testBomb3UnifierBombs () : bool =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, zSym) = addSym (s0, "0", [], iSort, [], NONE)
      val (s2, fSym) = addSym (s1, "f", [iSort, iSort], iSort, [], NONE)
      val (s3, pSym) = addSym (s2, "+", [iSort, iSort], iSort,
                               [Signature.Associative, Signature.Commutative, Signature.Identity zSym],
                               NONE)

      fun f (a, b) = Term.App (fSym, [a, b])
      fun plus (a, b) = Term.App (pSym, [a, b])
      fun mkV name = Term.Var (Term.mkVar (name, iSort))

      (* 3a. 30-step exponential syntactic unifier DAG: x1=f(x0,x0), ..., x30=f(x29,x29) *)
      fun makeSynBomb (n : int) : Term.equation list =
        List.tabulate (n, fn k =>
          let
            val prev = Term.Var {name = "x", index = k, sort = iSort}
            val cur = Term.Var {name = "x", index = k + 1, sort = iSort}
          in
            (cur, f (prev, prev))
          end)
      val bomb30 = makeSynBomb 30
      val cyclic30 =
        (Term.Var {name = "x", index = 0, sort = iSort},
         Term.Var {name = "x", index = 30, sort = iSort}) :: bomb30
      val synDagOk =
        raisesLogicError (fn () => Unify.unifyList (s3, bomb30))
        andalso raisesLogicError (fn () => Unify.unifyList (s3, List.rev bomb30))
        andalso not (Option.isSome (Unify.unifyList (s3, cyclic30)))

      (* 3b. Massive AC Diophantine problem: x1+x2+x3+x4 = y1+y2+y3+y4+y5 *)
      val bigLhs = plus (mkV "x1", plus (mkV "x2", plus (mkV "x3", mkV "x4")))
      val bigRhs = plus (mkV "y1", plus (mkV "y2", plus (mkV "y3", plus (mkV "y4", mkV "y5"))))

      val acBdg : Unify.budget = {
        maxUnifiers = 20,
        maxSteps = 20000,
        maxDiophantineBasis = 40,
        maxTermNodes = 50000
      }
      val acHugeOk =
        (case Unify.unifyAc acBdg (s3, bigLhs, bigRhs) of
           Unify.Unifiers {unifiers, truncated} =>
             truncated
             andalso List.length unifiers <= 20
             andalso List.all (fn sub => Unify.verifyEUnifier (s3, Unify.TheoryAc, [(bigLhs, bigRhs)], sub)) unifiers
         | Unify.NotUnifiable => false)
        handle Signature.LogicError _ => true

      (* 3c. Explicit maxDiophantineBasis cap on x+y = u+v and tight maxSteps cap *)
      val basisCapBdg : Unify.budget = {
        maxUnifiers = 100,
        maxSteps = 50000,
        maxDiophantineBasis = 3,
        maxTermNodes = 50000
      }
      val stepCapBdg : Unify.budget = {
        maxUnifiers = 100,
        maxSteps = 10,
        maxDiophantineBasis = 40,
        maxTermNodes = 50000
      }
      val acSmallLhs = plus (mkV "x", mkV "y")
      val acSmallRhs = plus (mkV "u", mkV "v")
      val basisCapOk =
        case Unify.unifyAc basisCapBdg (s3, acSmallLhs, acSmallRhs) of
          Unify.Unifiers {truncated, ...} => truncated
        | Unify.NotUnifiable => false
      val stepCapOk =
        (case Unify.unifyAc stepCapBdg (s3, bigLhs, bigRhs) of
           Unify.Unifiers {truncated, unifiers} => truncated andalso List.length unifiers <= 100
         | Unify.NotUnifiable => false)
        handle Signature.LogicError _ => true

      (* 3d. AC1 on massive equation also stays strictly bounded under 16 MiB *)
      val ac1Ok =
        (case Unify.unifyAc1 acBdg (s3, bigLhs, bigRhs) of
           Unify.Unifiers {unifiers, ...} =>
             List.length unifiers <= 20
             andalso List.all (fn sub => Unify.verifyEUnifier (s3, Unify.TheoryAc1, [(bigLhs, bigRhs)], sub)) unifiers
         | Unify.NotUnifiable => false)
        handle Signature.LogicError _ => true

      val badBdgOk =
        raisesLogicError (fn () =>
          Unify.unifyAc {maxUnifiers = 0, maxSteps = 100, maxDiophantineBasis = 10, maxTermNodes = 1000}
            (s3, acSmallLhs, acSmallRhs))
        andalso raisesLogicError (fn () =>
          Unify.unifyAc {maxUnifiers = 10, maxSteps = 0, maxDiophantineBasis = 10, maxTermNodes = 1000}
            (s3, acSmallLhs, acSmallRhs))
        andalso raisesLogicError (fn () =>
          Unify.unifyAc {maxUnifiers = 10, maxSteps = 100, maxDiophantineBasis = 0, maxTermNodes = 1000}
            (s3, acSmallLhs, acSmallRhs))
    in
      synDagOk andalso acHugeOk andalso basisCapOk andalso stepCapOk
      andalso ac1Ok andalso badBdgOk
    end

  (* ---- Bomb 4: Diverging TRS, Completion & FOL Saturation Bombs ---- *)

  fun testBomb4TrsCompletionFolBombs () : bool =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, aSym) = addSym (s1, "a", [], iSort, [], NONE)
      val (s3, bSym) = addSym (s2, "b", [], iSort, [], NONE)
      val (s4, fSym) = addSym (s3, "f", [iSort], iSort, [], NONE)
      val (s5, gSym) = addSym (s4, "g", [iSort], iSort, [], NONE)
      val (s6, pairSym) = addSym (s5, "pair", [iSort, iSort], iSort, [], NONE)
      val (s7, dupSym) = addSym (s6, "dup", [iSort], iSort, [], NONE)
      val (s8, plusSym) = addSym (s7, "+", [iSort, iSort], iSort,
                                  [Signature.Associative, Signature.Commutative], NONE)
      val (s9, pSym) = addSym (s8, "P", [iSort], oSort, [], NONE)

      val vx = Term.mkVar ("x", iSort)
      val tx = Term.Var vx
      val ta = Term.mkConst aSym
      val tb = Term.mkConst bSym
      fun f t = Term.App (fSym, [t])
      fun g t = Term.App (gSym, [t])
      fun pair (u, v) = Term.App (pairSym, [u, v])
      fun dup t = Term.App (dupSym, [t])
      fun plus (u, v) = Term.App (plusSym, [u, v])

      (* 4a. Non-terminating rewrite rule f(x) -> f(f(x)) and exponential blowup dup(x) -> pair(dup(x), dup(x)) *)
      val growTrs : Rewrite.trs = {
        sign = s9,
        rules = [{name = "grow", lhs = f tx, rhs = f (f tx)}]
      }
      val blowTrs : Rewrite.trs = {
        sign = s9,
        rules = [{name = "dup", lhs = dup tx, rhs = pair (dup tx, dup tx)}]
      }
      val rewBdg : Rewrite.rewrite_budget = {maxSteps = 40, maxTermNodes = 2000}
      val trsOk =
        raisesLogicError (fn () => Rewrite.normalize rewBdg Rewrite.Innermost (growTrs, f ta))
        andalso raisesLogicError (fn () => Rewrite.normalize rewBdg Rewrite.Outermost (growTrs, f ta))
        andalso raisesLogicError (fn () => Rewrite.normalizeAc rewBdg (growTrs, plus (f ta, tb)))
        andalso raisesLogicError (fn () =>
                  Rewrite.normalize {maxSteps = 200, maxTermNodes = 120} Rewrite.Outermost (blowTrs, dup ta))

      (* 4b. Diverging Knuth-Bendix / Huet / Ordered / AC Completion *)
      val divOrd = TermOrder.Lpo [fSym, gSym, plusSym, dupSym, pairSym, aSym, bSym, pSym]
      val divEqs = [(f (g (f tx)), g (f (f tx)))]
      val compBdg : Completion.budget = {
        maxIterations = 35,
        maxRules = 20,
        maxEquations = 64,
        maxTermNodes = 2000,
        rewriteSteps = 200
      }
      fun isCompExhausted r =
        case r of Completion.BudgetExhausted _ => true | _ => false
      val acDivEqs = [(plus (f (g (f tx)), ta), plus (g (f (f tx)), ta))]
      val compOk =
        isCompExhausted (Completion.classicKnuthBendix compBdg (s9, divOrd, divEqs))
        andalso isCompExhausted (Completion.huetCompletion compBdg (s9, divOrd, divEqs))
        andalso isCompExhausted (Completion.orderedCompletion compBdg (s9, divOrd, divEqs))
        andalso isCompExhausted
                  (Completion.petersonStickelAcCompletion
                     {maxIterations = 12, maxRules = 10, maxEquations = 32,
                      maxTermNodes = 1500, rewriteSteps = 100}
                     (s9, TermOrder.Mpo [fSym, gSym, plusSym, dupSym, pairSym, aSym, bSym, pSym],
                      divEqs @ acDivEqs))

      (* 4c. Infinite Herbrand-universe FOL saturation: P(a), forall x. P(x) -> P(f(x)), goal P(b) *)
      fun P t = Fol.FAtom (Fol.Pred (pSym, [t]))
      val infAxioms = [P ta, Fol.FForall (vx, Fol.FImpl (P tx, P (f tx)))]
      val folBdg : Fol.prover_budget = {
        maxGivenClauses = 20,
        maxClauses = 200,
        maxClauseLiterals = 16,
        maxTermNodes = 1000
      }
      val kbo = TermOrder.defaultKbo s9
      fun isFolExhausted r =
        case r of Fol.BudgetExhausted _ => true | _ => false
      val eqInfAxioms = [
        Fol.FAtom (Fol.Eq (f ta, g ta)),
        Fol.FForall (vx, Fol.FAtom (Fol.Eq (f (g (f tx)), g (f (f tx)))))
      ]
      val kboDivOrd =
        TermOrder.Kbo {
          precedence = [fSym, gSym, plusSym, dupSym, pairSym, aSym, bSym, pSym],
          weights = {varWeight = 1, symbolWeights = [], defaultWeight = 1}
        }
      val folOk =
        isFolExhausted (Fol.proveEntailment folBdg {
          sign = s9, mode = Fol.PureBinaryResolution, order = kbo, axioms = infAxioms, goal = P tb
        })
        andalso isFolExhausted (Fol.proveEntailment folBdg {
          sign = s9, mode = Fol.OrderedResolution, order = kbo, axioms = infAxioms, goal = P tb
        })
        andalso isFolExhausted (Fol.proveEntailment folBdg {
          sign = s9, mode = Fol.Superposition, order = kbo, axioms = infAxioms, goal = P tb
        })
        andalso isFolExhausted (Fol.proveEntailment folBdg {
          sign = s9, mode = Fol.Superposition, order = kboDivOrd,
          axioms = eqInfAxioms, goal = Fol.FAtom (Fol.Eq (ta, tb))
        })
    in
      trsOk andalso compOk andalso folOk
    end

  (* ---- Bomb 5: Buchberger Doubly-Exponential Ideal & ROBDD Node Bombs ---- *)

  fun testBomb5GroebnerAndRobddBombs () : bool =
    let
      fun ratI (n : int) : MathAlg.RatField.t = MathAlg.RatField.fromInt (IntInf.fromInt n)
      fun mkMono (exps : int list) : MPoly.mono = Vector.fromList exps
      fun ratVar (r : RatGroebner.ring, i : int) : RatGroebner.poly =
        let val n = Vector.length (#vars (#spec r))
        in RatGroebner.fromTerms (r, [(ratI 1, Vector.tabulate (n, fn k => if k = i then 1 else 0))]) end
      fun gf2Var (r : Gf2Groebner.ring, i : int) : Gf2Groebner.poly =
        let val n = Vector.length (#vars (#spec r))
        in Gf2Groebner.fromTerms (r, [(MathAlg.Gf2Field.one, Vector.tabulate (n, fn k => if k = i then 1 else 0))]) end

      (* 5a. Cyclic-5 Lex over Q (classic doubly-exponential growth ideal) *)
      val rCyc5 : RatGroebner.ring = {
        spec = {vars = Vector.fromList ["a", "b", "c", "d", "e"]},
        order = RatGroebner.Lex
      }
      val pa = ratVar (rCyc5, 0)
      val pb = ratVar (rCyc5, 1)
      val pc = ratVar (rCyc5, 2)
      val pd = ratVar (rCyc5, 3)
      val pe = ratVar (rCyc5, 4)
      fun sumPs [] = RatGroebner.zero rCyc5
        | sumPs (p :: ps) = List.foldl RatGroebner.add p ps
      fun prodPs [] = RatGroebner.one rCyc5
        | prodPs (p :: ps) = List.foldl RatGroebner.mul p ps
      val cyc5Gens = [
        sumPs [pa, pb, pc, pd, pe],
        sumPs [prodPs [pa, pb], prodPs [pb, pc], prodPs [pc, pd], prodPs [pd, pe], prodPs [pe, pa]],
        sumPs [prodPs [pa, pb, pc], prodPs [pb, pc, pd], prodPs [pc, pd, pe], prodPs [pd, pe, pa], prodPs [pe, pa, pb]],
        sumPs [prodPs [pa, pb, pc, pd], prodPs [pb, pc, pd, pe], prodPs [pc, pd, pe, pa], prodPs [pd, pe, pa, pb], prodPs [pe, pa, pb, pc]],
        RatGroebner.sub (prodPs [pa, pb, pc, pd, pe], RatGroebner.one rCyc5)
      ]
      val cyc5Bdg : RatGroebner.budget = {
        maxSPolys = 80, maxBasisSize = 24, maxDegree = 12, maxTerms = 1000
      }
      val cyc5Ok =
        case RatGroebner.groebnerWith cyc5Bdg (rCyc5, cyc5Gens) of
          RatGroebner.BudgetExhausted _ => true
        | RatGroebner.ReducedBasis _ => false

      (* 5b. Each individual Buchberger cap (maxSPolys, maxBasisSize, maxDegree, maxTerms) on Cyclic-4 *)
      val rCyc4 : RatGroebner.ring = {
        spec = {vars = Vector.fromList ["x", "y", "z", "w"]},
        order = RatGroebner.GrevLex
      }
      val cyc4Gens = [
        RatGroebner.fromTerms (rCyc4, [(ratI 1, mkMono [1, 0, 0, 0]), (ratI 1, mkMono [0, 1, 0, 0]),
                                       (ratI 1, mkMono [0, 0, 1, 0]), (ratI 1, mkMono [0, 0, 0, 1])]),
        RatGroebner.fromTerms (rCyc4, [(ratI 1, mkMono [1, 1, 0, 0]), (ratI 1, mkMono [0, 1, 1, 0]),
                                       (ratI 1, mkMono [0, 0, 1, 1]), (ratI 1, mkMono [1, 0, 0, 1])]),
        RatGroebner.fromTerms (rCyc4, [(ratI 1, mkMono [1, 1, 1, 0]), (ratI 1, mkMono [0, 1, 1, 1]),
                                       (ratI 1, mkMono [1, 0, 1, 1]), (ratI 1, mkMono [1, 1, 0, 1])]),
        RatGroebner.fromTerms (rCyc4, [(ratI 1, mkMono [1, 1, 1, 1]), (ratI (~1), mkMono [0, 0, 0, 0])])
      ]
      fun isRatExhausted bdg =
        case RatGroebner.groebnerWith bdg (rCyc4, cyc4Gens) of
          RatGroebner.BudgetExhausted _ => true
        | RatGroebner.ReducedBasis _ => false
      val indivCapsOk =
        isRatExhausted {maxSPolys = 2, maxBasisSize = 256, maxDegree = 64, maxTerms = 20000}
        andalso isRatExhausted {maxSPolys = 5000, maxBasisSize = 4, maxDegree = 64, maxTerms = 20000}
        andalso isRatExhausted {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 4, maxTerms = 20000}
        andalso isRatExhausted {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 64, maxTerms = 10}
        andalso BombHarness.expectReject {
                  name = "math-error-negative-budget",
                  run = fn () =>
                    RatGroebner.groebnerWith
                      {maxSPolys = ~1, maxBasisSize = 10, maxDegree = 10, maxTerms = 100}
                      (rCyc4, cyc4Gens),
                  isExpected = fn MathError.Error _ => true | _ => false
                }

      (* 5c. GF(2) high-variable ideal (PHP(4,3), 12 variables) capped strictly *)
      val rPhp43 : Gf2Groebner.ring = {
        spec = {vars = Vector.tabulate (12, fn i => "p" ^ Int.toString i)},
        order = Gf2Groebner.GrevLex
      }
      val f2One = Gf2Groebner.one rPhp43
      fun f2V (p, h) = gf2Var (rPhp43, p * 3 + h)
      fun f2Not q = Gf2Groebner.add (q, f2One)
      fun f2Or (u, v) = Gf2Groebner.add (Gf2Groebner.add (u, v), Gf2Groebner.mul (u, v))
      val php43Field =
        List.tabulate (12, fn i =>
          let val xi = gf2Var (rPhp43, i)
          in Gf2Groebner.add (Gf2Groebner.mul (xi, xi), xi) end)
      val php43Al =
        List.tabulate (4, fn p =>
          f2Not (f2Or (f2V (p, 0), f2Or (f2V (p, 1), f2V (p, 2)))))
      val php43Am =
        List.concat
          (List.tabulate (3, fn h =>
            [Gf2Groebner.mul (f2V (0, h), f2V (1, h)),
             Gf2Groebner.mul (f2V (0, h), f2V (2, h)),
             Gf2Groebner.mul (f2V (0, h), f2V (3, h)),
             Gf2Groebner.mul (f2V (1, h), f2V (2, h)),
             Gf2Groebner.mul (f2V (1, h), f2V (3, h)),
             Gf2Groebner.mul (f2V (2, h), f2V (3, h))]))
      val f2BombOk =
        case Gf2Groebner.groebnerWith
               {maxSPolys = 12, maxBasisSize = 18, maxDegree = 6, maxTerms = 150}
               (rPhp43, php43Field @ php43Al @ php43Am) of
          Gf2Groebner.BudgetExhausted _ => true
        | Gf2Groebner.ReducedBasis _ => false

      (* 5d. Adversarial ROBDD node bombs: interleaved /\_{i=1..k} (x_i <-> x_{i+k}) needs 2^k nodes *)
      fun buildInterleaved (mgr : Bdd.manager, k : int) : Bdd.node =
        let
          fun loop (i, acc) =
            if i > k then acc
            else
              let
                val eqi = Bdd.iff (mgr, Bdd.var (mgr, i), Bdd.var (mgr, i + k))
              in
                loop (i + 1, Bdd.conj (mgr, acc, eqi))
              end
        in
          loop (1, Bdd.one mgr)
        end
      fun raisesNodeLimit (f : unit -> 'a) : bool =
        (ignore (f ()); false) handle Bdd.NodeLimit => true
      fun raisesDomain (f : unit -> 'a) : bool =
        (ignore (f ()); false) handle Domain => true
      val mgr500 = Bdd.createWithLimit {maxNodes = 500}
      val mgr2000 = Bdd.createWithLimit {maxNodes = 2000}
      val bddOk =
        raisesNodeLimit (fn () => buildInterleaved (mgr500, 14))
        andalso Bdd.nodeCount mgr500 <= 500
        andalso raisesNodeLimit (fn () => buildInterleaved (mgr2000, 16))
        andalso Bdd.nodeCount mgr2000 <= 2000
        andalso raisesDomain (fn () => Bdd.createWithLimit {maxNodes = 0})
        andalso raisesDomain (fn () => Bdd.createWithLimit {maxNodes = 1})
    in
      cyc5Ok andalso indivCapsOk andalso f2BombOk andalso bddOk
    end

  (* ---- Bomb 6: Malformed DIMACS / TPTP, Finite-Algebra & Modal World-Explosion Bombs ---- *)

  fun testBomb6DimacsTptpAlgModalBombs () : bool =
    let
      val constsOk =
        Sat.maxDimacsClauses = 1000000
        andalso UniversalAlgebra.maxFiniteAssignments = 500000

      (* 6a. Oversized DIMACS header & malformed / out-of-range DIMACS *)
      val commentBomb = repeatStr (20000, "c 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n")
                        ^ "p cnf 1 1\n1 0\n"
      val smallDimacs = "c comment line padding 0123456789abcdef\np cnf 1 1\n1 0\n"
      val dimacsOk =
        Sat.maxDimacsBytes = 1048576
        andalso raisesLogicError (fn () => Sat.parseDimacs "p cnf 100000000 100000000\n")
        andalso raisesLogicError (fn () => Sat.parseDimacs "p cnf 10 2000000\n")
        andalso raisesLogicError (fn () => Sat.parseDimacs "p cnf 9999999999999999999999999 1\n")
        andalso raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n3 0\n")
        andalso raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n-3 0\n")
        andalso raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n-0\n")
        andalso raisesLogicError (fn () => Sat.parseDimacs "p sat 2 1\n1 2 0\n")
        andalso raisesLogicError (fn () => Sat.parseDimacs commentBomb)
        andalso raisesLogicError (fn () => Sat.parseDimacsWithLimit 32 smallDimacs)
        andalso raisesLogicError (fn () =>
                  Sat.validateCnf {numVars = 2, clauses = Vector.fromList [Vector.fromList [1, 0]]})
        andalso raisesLogicError (fn () =>
                  Sat.validateCnf {numVars = 10000000, clauses = Vector.fromList []})

      (* 6b. Malformed TPTP inputs & deep paren nesting bomb *)
      val deepTptp =
        "fof(deep, axiom, " ^ repeatStr (300, "(") ^ "p" ^ repeatStr (300, ")") ^ ")."
      val tptpOk =
        raisesLogicError (fn () => Fol.parseTptp "/* unterminated comment")
        andalso raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p => ).")
        andalso raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p(x) & p(x, y)).")
        andalso raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p(a) & p(a) = b).")
        andalso raisesLogicError (fn () => Fol.parseTptp "fof(c1, conjecture, p). fof(c2, conjecture, p).")
        andalso raisesLogicError (fn () => Fol.parseTptp deepTptp)

      (* 6c. Huge finite-algebra carrier product (> maxFiniteAssignments = 500000) *)
      val (sBig, dSort) = Signature.addSort (Signature.empty, "D")
      val (sBig, binSym) = addSym (sBig, "op", [dSort, dSort], dSort, [], NONE)
      val alg10 = UniversalAlgebra.makeFiniteAlgebra {
        name = "Carrier10",
        sign = sBig,
        carriers = [(dSort, Vector.tabulate (10, Int.toString))],
        operations = [(binSym, fn [a, b] => (a + b) mod 10 | _ => ~1)]
      }
      fun mkVarChain 0 = Term.Var (Term.mkVar ("v0", dSort))
        | mkVarChain k =
            Term.App (binSym, [mkVarChain (k - 1), Term.Var (Term.mkVar ("v" ^ Int.toString k, dSort))])
      val chain6 = mkVarChain 5   (* 6 vars -> 10^6 = 1,000,000 > 500,000 *)
      val chain20 = mkVarChain 19 (* 20 vars -> 10^20 (IntInf overflow-safe) *)
      val ualgOk =
        raisesLogicError (fn () => UniversalAlgebra.checkEquationFinite (alg10, (chain6, chain6)))
        andalso raisesLogicError (fn () => UniversalAlgebra.checkEquationFinite (alg10, (chain20, chain20)))

      (* 6d. Deep modal branching & world-explosion formulas *)
      fun diaChain 0 = Modal.MVar "p"
        | diaChain n = Modal.MDiamond ("", diaChain (n - 1))
      val deepDia = Modal.MNot (diaChain 20)

      (* Binary Kripke tree of depth d requiring 2^(d+1) - 1 worlds! *)
      fun modalBranchTree 0 = Modal.MVar "q"
        | modalBranchTree d =
            let
              val sub = modalBranchTree (d - 1)
              val pd = Modal.MVar ("p" ^ Int.toString d)
            in
              Modal.MAnd
                (Modal.MDiamond ("", Modal.MAnd (pd, sub)),
                 Modal.MDiamond ("", Modal.MAnd (Modal.MNot pd, sub)))
            end
      val expModalBomb = Modal.MNot (modalBranchTree 10)

      fun isModalExhausted r =
        case r of Modal.BudgetExhausted _ => true | _ => false
      val modalOk =
        isModalExhausted (Modal.decide {maxWorlds = 6, maxNodes = 5000, maxDepth = 100} (Modal.SysK, deepDia))
        andalso isModalExhausted (Modal.decide {maxWorlds = 100, maxNodes = 5000, maxDepth = 4} (Modal.SysK, deepDia))
        andalso isModalExhausted (Modal.decide Modal.defaultBudget (Modal.SysK, expModalBomb))
        andalso isModalExhausted (Modal.decide {maxWorlds = 64, maxNodes = 250, maxDepth = 64} (Modal.SysS4, expModalBomb))
        andalso raisesLogicError (fn () =>
                  Modal.decide {maxWorlds = 0, maxNodes = 100, maxDepth = 10} (Modal.SysK, Modal.MTop))
    in
      constsOk andalso dimacsOk andalso tptpOk andalso ualgOk andalso modalOk
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "logic-bomb-bound",
      checks = [
        ("mixfix-term-ast", testBomb1MixfixAndTermAst),
        ("ho-beta", testBomb2HoBetaReduction),
        ("unify-ac", testBomb3UnifierBombs),
        ("trs-comp-fol", testBomb4TrsCompletionFolBombs),
        ("groebner-robdd", testBomb5GroebnerAndRobddBombs),
        ("dimacs-tptp-alg-modal", testBomb6DimacsTptpAlgModalBombs)
      ]
    }
end

val () = LogicBombBound.main ()
