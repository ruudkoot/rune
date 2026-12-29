(* libraries: test/unit unicode digest logic *)
(* Milestones M7-M8 unit test suite: Rewrite and Completion
   (docs/plans/lib/logic.md, M7-M8). *)
structure LogicRewriteCompletionTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun addSym (s, name, argSorts, resultSort, props) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = props, syntax = NONE})

  fun variantRule (r1 : Rewrite.rule, lhs2 : Term.t, rhs2 : Term.t) : bool =
    let
      val (s0, i) = Signature.addSort (Signature.empty, "_p")
      val (s0, pairSym) = addSym (s0, "_pair", [i, i], i, [])
      val _ = (s0, pairSym)
      (* Exact simultaneous variant check via two-way matching *)
      fun matchBoth (a1, b1, a2, b2) =
        let
          fun goList ([], [], env) = SOME env
            | goList (x :: xs, y :: ys, env) =
                (case go (x, y, env) of
                   NONE => NONE
                 | SOME env' => goList (xs, ys, env'))
            | goList _ = NONE
          and go (Term.Var v1, Term.Var v2, (fwd, bwd)) =
                if #sort v1 <> #sort v2 then NONE
                else
                  let
                    fun findV ([], _) = NONE
                      | findV ((k, v) :: rest, target) =
                          if Term.compareVar (k, target) = EQUAL then SOME v
                          else findV (rest, target)
                  in
                    case (findV (fwd, v1), findV (bwd, v2)) of
                      (NONE, NONE) => SOME ((v1, v2) :: fwd, (v2, v1) :: bwd)
                    | (SOME u2, SOME u1) =>
                        if Term.compareVar (u2, v2) = EQUAL
                           andalso Term.compareVar (u1, v1) = EQUAL then
                          SOME (fwd, bwd)
                        else NONE
                    | _ => NONE
                  end
            | go (Term.App (f1, as1), Term.App (f2, as2), env) =
                if f1 = f2 then goList (as1, as2, env) else NONE
            | go _ = NONE
        in
          case go (a1, a2, ([], [])) of
            NONE => false
          | SOME env1 => Option.isSome (go (b1, b2, env1))
        end
    in
      matchBoth (#lhs r1, #rhs r1, lhs2, rhs2)
    end

  fun hasRuleVariant (rules : Rewrite.rule list, lhs : Term.t, rhs : Term.t) : bool =
    List.exists (fn r => variantRule (r, lhs, rhs)) rules

  (* ---- 1. Rewrite.validateTrs ---- *)

  fun testValidateTrs () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, b) = Signature.addSort (s, "b")
      val (s, a) = addSym (s, "a", [], i, [])
      val (s, c) = addSym (s, "c", [], b, [])
      val (s, f) = addSym (s, "f", [i], i, [])
      val (s, g) = addSym (s, "g", [i, i], i, [])
      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val z = Term.Var (Term.mkVar ("z", b))

      val () =
        Rewrite.validateTrs {
          sign = s,
          rules = [{name = "r1", lhs = Term.App (f, [x]), rhs = x},
                   {name = "r2", lhs = Term.App (g, [x, y]), rhs = Term.App (f, [x])}]
        }
      val () = check ("valid TRS accepted", true)

      val () =
        check ("empty rule name rejected",
               raisesLogicError (fn () =>
                 Rewrite.validateTrs {
                   sign = s,
                   rules = [{name = "", lhs = Term.App (f, [x]), rhs = x}]
                 }))

      val () =
        check ("duplicate rule name rejected",
               raisesLogicError (fn () =>
                 Rewrite.validateTrs {
                   sign = s,
                   rules = [{name = "dup", lhs = Term.App (f, [x]), rhs = x},
                            {name = "dup", lhs = Term.App (f, [Term.mkConst a]), rhs = Term.mkConst a}]
                 }))

      val () =
        check ("bare variable LHS rejected",
               raisesLogicError (fn () =>
                 Rewrite.validateTrs {
                   sign = s,
                   rules = [{name = "varlhs", lhs = x, rhs = Term.App (f, [x])}]
                 }))

      val () =
        check ("extra RHS variable rejected",
               raisesLogicError (fn () =>
                 Rewrite.validateTrs {
                   sign = s,
                   rules = [{name = "extra", lhs = Term.App (f, [x]), rhs = Term.App (g, [x, y])}]
                 }))

      val () =
        check ("LHS/RHS sort mismatch rejected",
               raisesLogicError (fn () =>
                 Rewrite.validateTrs {
                   sign = s,
                   rules = [{name = "sortmis", lhs = Term.App (f, [x]), rhs = Term.mkConst c}]
                 }))

      val () =
        check ("ill-sorted arg inside LHS rejected",
               raisesLogicError (fn () =>
                 Rewrite.validateTrs {
                   sign = s,
                   rules = [{name = "badarg", lhs = Term.App (f, [z]), rhs = x}]
                 }))
    in
      ()
    end

  (* ---- 2. Innermost vs Outermost & Proof Verification ---- *)

  fun testStrategiesAndProofs () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, a) = addSym (s, "a", [], i, [])
      val (s, b) = addSym (s, "b", [], i, [])
      val (s, d) = addSym (s, "d", [i], i, [])
      val (s, g) = addSym (s, "g", [i], i, [])
      val (s, k) = addSym (s, "k", [i, i], i, [])
      val (s, loop) = addSym (s, "loop", [i], i, [])
      val (s, pair) = addSym (s, "pair", [i, i], i, [])
      val (s, dup) = addSym (s, "dup", [i], i, [])
      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val ta = Term.mkConst a
      val tb = Term.mkConst b

      val trs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "k1", lhs = Term.App (k, [x, y]), rhs = x},
          {name = "d1", lhs = Term.App (d, [x]), rhs = Term.App (g, [x])},
          {name = "g1", lhs = Term.App (g, [ta]), rhs = tb}
        ]
      }
      val startTm = Term.App (k, [ta, Term.App (d, [ta])])

      val pfOut = Rewrite.normalize Rewrite.defaultBudget Rewrite.Outermost (trs, startTm)
      val pfIn = Rewrite.normalize Rewrite.defaultBudget Rewrite.Innermost (trs, startTm)

      val () = check ("Outermost finishes at a", Term.equal (#finish pfOut, ta))
      val () = check ("Outermost takes 1 step", List.length (#steps pfOut) = 1)
      val () = check ("Outermost step verified", Rewrite.verifyRewriteProof (trs, pfOut))

      val () = check ("Innermost finishes at a", Term.equal (#finish pfIn, ta))
      val () = check ("Innermost takes 3 steps", List.length (#steps pfIn) = 3)
      val () = check ("Innermost step 1 at [1]", #pos (List.hd (#steps pfIn)) = [1])
      val () = check ("Innermost steps verified", Rewrite.verifyRewriteProof (trs, pfIn))

      (* Non-terminating second argument: Outermost terminates, Innermost hits budget *)
      val loopTrs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "k1", lhs = Term.App (k, [x, y]), rhs = x},
          {name = "inf", lhs = Term.App (loop, [x]), rhs = Term.App (loop, [x])}
        ]
      }
      val loopTm = Term.App (k, [ta, Term.App (loop, [ta])])
      val pfLoopOut = Rewrite.normalize {maxSteps = 50, maxTermNodes = 1000} Rewrite.Outermost (loopTrs, loopTm)
      val () = check ("Outermost avoids non-terminating subterm",
                      Term.equal (#finish pfLoopOut, ta)
                      andalso Rewrite.verifyRewriteProof (loopTrs, pfLoopOut))
      val () = check ("Innermost hits maxSteps on loop",
                      raisesLogicError (fn () =>
                        Rewrite.normalize {maxSteps = 20, maxTermNodes = 1000} Rewrite.Innermost (loopTrs, loopTm)))

      (* Node explosion budget guard *)
      val blowTrs : Rewrite.trs = {
        sign = s,
        rules = [{name = "dup", lhs = Term.App (dup, [x]), rhs = Term.App (pair, [Term.App (dup, [x]), Term.App (dup, [x])])}]
      }
      val () = check ("Node budget exceeded caught cleanly",
                      raisesLogicError (fn () =>
                        Rewrite.normalize {maxSteps = 100, maxTermNodes = 100} Rewrite.Outermost (blowTrs, Term.App (dup, [ta]))))

      (* Tamper rejections in verifyRewriteProof *)
      val st0 = List.hd (#steps pfOut)
      val () = check ("tampered ruleName rejected",
                      not (Rewrite.verifyRewriteProof (trs, {
                        start = #start pfOut,
                        steps = [{ruleName = "d1", pos = #pos st0, subst = #subst st0, moduloAc = false, result = #result st0}],
                        finish = #finish pfOut
                      })))
      val () = check ("tampered pos rejected",
                      not (Rewrite.verifyRewriteProof (trs, {
                        start = #start pfOut,
                        steps = [{ruleName = #ruleName st0, pos = [1], subst = #subst st0, moduloAc = false, result = #result st0}],
                        finish = #finish pfOut
                      })))
      val () = check ("tampered result rejected",
                      not (Rewrite.verifyRewriteProof (trs, {
                        start = #start pfOut,
                        steps = [{ruleName = #ruleName st0, pos = #pos st0, subst = #subst st0, moduloAc = false, result = tb}],
                        finish = tb
                      })))
      val () = check ("tampered finish rejected",
                      not (Rewrite.verifyRewriteProof (trs, {
                        start = #start pfOut,
                        steps = #steps pfOut,
                        finish = tb
                      })))
      val () = check ("tampered subst rejected",
                      not (Rewrite.verifyRewriteProof (trs, {
                        start = #start pfOut,
                        steps = [{ruleName = #ruleName st0, pos = #pos st0, subst = Term.emptySubst, moduloAc = false, result = #result st0}],
                        finish = #finish pfOut
                      })))
      val () = check ("0-step proof with equal start/finish accepted",
                      Rewrite.verifyRewriteProof (trs, {start = ta, steps = [], finish = ta}))
      val () = check ("0-step proof with unequal start/finish rejected",
                      not (Rewrite.verifyRewriteProof (trs, {start = ta, steps = [], finish = tb})))
    in
      ()
    end

  (* ---- 3. Critical Pairs, Local Confluence & Newman's Lemma ---- *)

  fun testCriticalPairsAndNewman () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, mul) = addSym (s, "*", [i, i], i, [])
      val (s, e) = addSym (s, "e", [], i, [])
      val (s, a) = addSym (s, "a", [], i, [])
      val (s, b) = addSym (s, "b", [], i, [])
      val (s, c) = addSym (s, "c", [], i, [])
      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val z = Term.Var (Term.mkVar ("z", i))
      fun m (u, v) = Term.App (mul, [u, v])

      (* Confluent monoid TRS *)
      val monoidTrs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "assoc", lhs = m (m (x, y), z), rhs = m (x, m (y, z))},
          {name = "lid", lhs = m (Term.mkConst e, x), rhs = x},
          {name = "rid", lhs = m (x, Term.mkConst e), rhs = x}
        ]
      }
      val cps = Rewrite.criticalPairs monoidTrs
      val () = check ("monoid TRS has >= 3 nontrivial critical pairs", List.length cps >= 3)
      val lc = Rewrite.isLocallyConfluent Rewrite.defaultBudget monoidTrs
      val () = check ("monoid TRS is locally confluent", #joinable lc andalso List.null (#unjoined lc))

      val ordMon = TermOrder.Lpo [mul, e, a, b, c]
      val newmanMon = Rewrite.checkConfluenceByNewman Rewrite.defaultBudget (monoidTrs, ordMon)
      val () = check ("monoid TRS Newman confluent",
                      #terminatingUnderOrder newmanMon
                      andalso #locallyConfluent newmanMon
                      andalso #confluent newmanMon)

      (* Non-confluent terminating fork: a -> b, a -> c *)
      val forkTrs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "ab", lhs = Term.mkConst a, rhs = Term.mkConst b},
          {name = "ac", lhs = Term.mkConst a, rhs = Term.mkConst c}
        ]
      }
      val forkCps = Rewrite.criticalPairs forkTrs
      val () = check ("fork TRS has 1 deduplicated critical pair", List.length forkCps = 1)
      val forkLc = Rewrite.isLocallyConfluent Rewrite.defaultBudget forkTrs
      val () = check ("fork TRS not locally confluent",
                      not (#joinable forkLc) andalso List.length (#unjoined forkLc) = 1)
      val forkNewman = Rewrite.checkConfluenceByNewman Rewrite.defaultBudget (forkTrs, ordMon)
      val () = check ("fork TRS terminating but not confluent",
                      #terminatingUnderOrder forkNewman
                      andalso not (#locallyConfluent forkNewman)
                      andalso not (#confluent forkNewman))

      (* Non-terminating TRS: a -> b, b -> a *)
      val cycTrs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "ab", lhs = Term.mkConst a, rhs = Term.mkConst b},
          {name = "ba", lhs = Term.mkConst b, rhs = Term.mkConst a}
        ]
      }
      val cycNewman = Rewrite.checkConfluenceByNewman {maxSteps = 50, maxTermNodes = 1000} (cycTrs, ordMon)
      val () = check ("cyclic TRS not terminating under order",
                      not (#terminatingUnderOrder cycNewman) andalso not (#confluent cycNewman))
    in
      ()
    end

  (* ---- 4. AC/C Rewriting & AC Critical Pairs ---- *)

  fun testAcRewritingAndCriticalPairs () =
    let
      val (s, g) = Signature.addSort (Signature.empty, "g")
      val (s, zero) = addSym (s, "0", [], g, [])
      val (s, neg) = addSym (s, "-", [g], g, [])
      val (s, plus) = addSym (s, "+", [g, g], g, [Signature.Associative, Signature.Commutative])
      val (s, fC) = addSym (s, "fC", [g, g], g, [Signature.Commutative])
      val (s, h) = addSym (s, "h", [g], g, [])
      val (s, a) = addSym (s, "a", [], g, [])
      val (s, b) = addSym (s, "b", [], g, [])
      val (s, c) = addSym (s, "c", [], g, [])

      val x = Term.Var (Term.mkVar ("x", g))
      val y = Term.Var (Term.mkVar ("y", g))
      val z0 = Term.mkConst zero
      val ta = Term.mkConst a
      val tb = Term.mkConst b
      val tc = Term.mkConst c
      fun add (u, v) = Term.App (plus, [u, v])
      fun inv u = Term.App (neg, [u])

      val abTrs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "id0", lhs = add (z0, x), rhs = x},
          {name = "inv", lhs = add (inv x, x), rhs = z0},
          {name = "neg0", lhs = inv z0, rhs = z0},
          {name = "negneg", lhs = inv (inv x), rhs = x},
          {name = "negsum", lhs = inv (add (x, y)), rhs = add (inv x, inv y)},
          {name = "fc_ab", lhs = Term.App (fC, [ta, tb]), rhs = tc}
        ]
      }

      (* Direct C-modulo rewrite *)
      val pfC = Rewrite.normalizeAc Rewrite.defaultBudget (abTrs, Term.App (fC, [tb, ta]))
      val () = check ("C-modulo reduces fC(b, a) to c", Term.equal (#finish pfC, tc))
      val () = check ("C-modulo proof has moduloAc = true",
                      List.exists (fn st => #moduloAc st) (#steps pfC))
      val () = check ("C-modulo proof verified", Rewrite.verifyRewriteProof (abTrs, pfC))

      (* Direct AC rewrite: a + 0 -> a *)
      val pfId = Rewrite.normalizeAc Rewrite.defaultBudget (abTrs, add (ta, z0))
      val () = check ("AC direct reduces a + 0 to a", Term.equal (#finish pfId, ta))
      val () = check ("AC direct proof verified", Rewrite.verifyRewriteProof (abTrs, pfId))

      (* Peterson-Stickel extended AC rewrite: ((-a) + b) + a -> 0 + b -> b *)
      val extTm = add (add (inv ta, tb), ta)
      val pfExt = Rewrite.normalizeAc Rewrite.defaultBudget (abTrs, extTm)
      val () = check ("AC extended reduces ((-a) + b) + a to b", Term.equal (#finish pfExt, tb))
      val () = check ("AC extended uses moduloAc = true",
                      List.exists (fn st => #moduloAc st) (#steps pfExt))
      val () = check ("AC extended proof verified", Rewrite.verifyRewriteProof (abTrs, pfExt))

      (* Multi-summand cancellation: -(a + b) + (b + a) -> 0 *)
      val bigTm = add (inv (add (ta, tb)), add (tb, ta))
      val pfBig = Rewrite.normalizeAc Rewrite.defaultBudget (abTrs, bigTm)
      val () = check ("AC normalizes -(a + b) + (b + a) to 0", Term.equal (#finish pfBig, z0))
      val () = check ("AC big proof verified", Rewrite.verifyRewriteProof (abTrs, pfBig))

      (* Tamper rejection on moduloAc step *)
      val () =
        case #steps pfExt of
          st :: rest =>
            let
              val badNoAc = {ruleName = #ruleName st, pos = #pos st, subst = #subst st,
                             moduloAc = false, result = #result st}
              val badRes = {ruleName = #ruleName st, pos = #pos st, subst = #subst st,
                            moduloAc = true, result = tc}
            in
              check ("claiming moduloAc = false on AC step rejected",
                     not (Rewrite.verifyRewriteProof (abTrs, {start = extTm, steps = badNoAc :: rest, finish = tb})));
              check ("tampered AC step result rejected",
                     not (Rewrite.verifyRewriteProof (abTrs, {start = extTm, steps = badRes :: rest, finish = tb})))
            end
        | [] => check ("expected non-empty AC extended steps", false)

      (* Non-linear AC rule: x + x -> h(x) *)
      val nlTrs : Rewrite.trs = {
        sign = s,
        rules = [{name = "dbl", lhs = add (x, x), rhs = Term.App (h, [x])}]
      }
      val nlTm = add (add (ta, tb), add (tb, ta))
      val pfNl = Rewrite.normalizeAc Rewrite.defaultBudget (nlTrs, nlTm)
      val () = check ("non-linear AC direct match reduces (a+b)+(b+a)",
                      not (List.null (#steps pfNl))
                      andalso Rewrite.verifyRewriteProof (nlTrs, pfNl))
      val nlExtTm = add (add (ta, tc), ta)
      val pfNlExt = Rewrite.normalizeAc Rewrite.defaultBudget (nlTrs, nlExtTm)
      val () = check ("non-linear AC extended match reduces (a+c)+a to h(a)+c",
                      not (List.null (#steps pfNlExt))
                      andalso Rewrite.verifyRewriteProof (nlTrs, pfNlExt))

      (* acCriticalPairs on 2 base Abelian group rules *)
      val baseAbTrs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "id0", lhs = add (z0, x), rhs = x},
          {name = "inv", lhs = add (inv x, x), rhs = z0}
        ]
      }
      val acCps = Rewrite.acCriticalPairs Unify.defaultBudget baseAbTrs
      val () = check ("base Abelian AC-TRS produces >= 3 AC critical pairs", List.length acCps >= 3)

      (* acCriticalPairs extended subterm overlap: h(a + x) -> x, a + b -> c *)
      val extSubTrs : Rewrite.trs = {
        sign = s,
        rules = [
          {name = "r1", lhs = Term.App (h, [add (ta, x)]), rhs = x},
          {name = "r2", lhs = add (ta, tb), rhs = tc}
        ]
      }
      val extSubCps = Rewrite.acCriticalPairs Unify.defaultBudget extSubTrs
      val () = check ("AC extended subterm overlap finds >= 2 critical pairs (direct + extended)",
                      List.length extSubCps >= 2)
    in
      ()
    end

  (* ---- 5. Step-by-Step Abstract KB (`kbStep`) Trace ---- *)

  fun testKbStepTrace () =
    let
      val (s, g) = Signature.addSort (Signature.empty, "g")
      val (s, e) = addSym (s, "e", [], g, [])
      val (s, inv) = addSym (s, "i", [g], g, [])
      val (s, mul) = addSym (s, "*", [g, g], g, [])
      val x = Term.Var (Term.mkVar ("x", g))
      val y = Term.Var (Term.mkVar ("y", g))
      val z = Term.Var (Term.mkVar ("z", g))
      val te = Term.mkConst e
      fun m (u, v) = Term.App (mul, [u, v])
      fun iv u = Term.App (inv, [u])

      val ord = TermOrder.Lpo [inv, mul, e]

      (* Direct check of Compose transition: rule RHS reducible by another rule *)
      val (sC, cSort) = Signature.addSort (Signature.empty, "c")
      val (sC, ca) = addSym (sC, "a", [], cSort, [])
      val (sC, cb) = addSym (sC, "b", [], cSort, [])
      val (sC, cc) = addSym (sC, "c", [], cSort, [])
      val ordC = TermOrder.Lpo [ca, cb, cc]
      val composeState : Completion.kb_state = {
        sign = sC,
        order = ordC,
        equations = [],
        rules = [
          {name = "R1", lhs = Term.mkConst ca, rhs = Term.mkConst cb},
          {name = "R2", lhs = Term.mkConst cb, rhs = Term.mkConst cc}
        ]
      }
      val () =
        case Completion.kbStep composeState of
          SOME (Completion.Compose, st1) =>
            (check ("kbStep Compose updates RHS a -> c",
                    hasRuleVariant (#rules st1, Term.mkConst ca, Term.mkConst cc));
             check ("kbStep returns NONE once convergent",
                    not (Option.isSome (Completion.kbStep st1))))
        | _ => check ("kbStep fires Compose on reducible rule RHS", false)

      val initState : Completion.kb_state = {
        sign = s,
        order = ord,
        equations = [
          (m (te, x), x),
          (m (iv x, x), te),
          (m (m (x, y), z), m (x, m (y, z)))
        ],
        rules = []
      }

      val seenDelete : bool ref = ref false
      val seenSimplify : bool ref = ref false
      val seenCollapse : bool ref = ref false
      val seenOrient : bool ref = ref false
      val seenDeduce : bool ref = ref false

      fun runTrace (st : Completion.kb_state, steps : int) : Completion.kb_state * int =
        if steps > 400 then (st, steps)
        else
          case Completion.kbStep st of
            NONE => (st, steps)
          | SOME (kind, st') =>
              let
                val () =
                  case kind of
                    Completion.Delete => seenDelete := true
                  | Completion.Simplify => seenSimplify := true
                  | Completion.Compose => ()
                  | Completion.Collapse => seenCollapse := true
                  | Completion.Orient => seenOrient := true
                  | Completion.Deduce => seenDeduce := true
              in
                runTrace (st', steps + 1)
              end

      val (finalSt, totalSteps) = runTrace (initState, 0)
      val () = check ("kbStep trace converged within 400 steps", totalSteps <= 400)
      val () = check ("kbStep trace saw Delete", !seenDelete)
      val () = check ("kbStep trace saw Simplify", !seenSimplify)
      val () = check ("kbStep trace saw Collapse", !seenCollapse)
      val () = check ("kbStep trace saw Orient", !seenOrient)
      val () = check ("kbStep trace saw Deduce", !seenDeduce)
      val () = check ("kbStep final equations empty", List.null (#equations finalSt))
      val () = check ("kbStep final Group TRS has 10 rules", List.length (#rules finalSt) = 10)
      val newman =
        Rewrite.checkConfluenceByNewman
          Rewrite.defaultBudget
          ({sign = s, rules = #rules finalSt}, ord)
      val () = check ("kbStep final Group TRS is Newman confluent", #confluent newman)
    in
      ()
    end

  (* ---- 6. Classic KB & Huet's (1981) Group Completion ---- *)

  fun testGroupCompletionClassicAndHuet () =
    let
      val (s, g) = Signature.addSort (Signature.empty, "g")
      val (s, e) = addSym (s, "e", [], g, [])
      val (s, inv) = addSym (s, "i", [g], g, [])
      val (s, mul) = addSym (s, "*", [g, g], g, [])
      val x = Term.Var (Term.mkVar ("x", g))
      val y = Term.Var (Term.mkVar ("y", g))
      val z = Term.Var (Term.mkVar ("z", g))
      val te = Term.mkConst e
      fun m (u, v) = Term.App (mul, [u, v])
      fun iv u = Term.App (inv, [u])

      val ord = TermOrder.Lpo [inv, mul, e]
      val axioms = [
        (m (te, x), x),
        (m (iv x, x), te),
        (m (m (x, y), z), m (x, m (y, z)))
      ]

      val expected10 = [
        (m (te, x), x),
        (m (iv x, x), te),
        (m (m (x, y), z), m (x, m (y, z))),
        (m (iv x, m (x, y)), y),
        (iv te, te),
        (iv (iv x), x),
        (m (x, te), x),
        (m (x, iv x), te),
        (m (x, m (iv x, y)), y),
        (iv (m (x, y)), m (iv y, iv x))
      ]

      (* Classic Knuth-Bendix *)
      val () =
        case Completion.classicKnuthBendix Completion.defaultBudget (s, ord, axioms) of
          Completion.Convergent {rules, unorientable, ...} =>
            let
              val newman =
                Rewrite.checkConfluenceByNewman Rewrite.defaultBudget ({sign = s, rules = rules}, ord)
            in
              check ("classicKnuthBendix produces 10 Group rules", List.length rules = 10);
              check ("classicKnuthBendix has empty unorientable", List.null unorientable);
              check ("classicKnuthBendix has all 10 canonical Group rules",
                     List.all (fn (l, r) => hasRuleVariant (rules, l, r)) expected10);
              check ("classicKnuthBendix Group TRS Newman confluent", #confluent newman)
            end
        | _ => check ("classicKnuthBendix converged on Group axioms", false)

      (* Huet's (1981) Completion *)
      val huetRules =
        case Completion.huetCompletion Completion.defaultBudget (s, ord, axioms) of
          Completion.Convergent {rules, unorientable, ...} =>
            let
              val newman =
                Rewrite.checkConfluenceByNewman Rewrite.defaultBudget ({sign = s, rules = rules}, ord)
            in
              check ("huetCompletion produces 10 Group rules", List.length rules = 10);
              check ("huetCompletion has empty unorientable", List.null unorientable);
              check ("huetCompletion has all 10 canonical Group rules",
                     List.all (fn (l, r) => hasRuleVariant (rules, l, r)) expected10);
              check ("huetCompletion Group TRS Newman confluent", #confluent newman);
              rules
            end
        | _ => (check ("huetCompletion converged on Group axioms", false); [])

      (* Equational proofs of classic Group theorems *)
      val groupGoals = [
        ("x * i(x) = e", (m (x, iv x), te)),
        ("i(i(x)) = x", (iv (iv x), x)),
        ("i(x * y) = i(y) * i(x)", (iv (m (x, y)), m (iv y, iv x))),
        ("x * e = x", (m (x, te), x)),
        ("i(e) = e", (iv te, te)),
        ("(x * y) * (i(y) * i(x)) = e", (m (m (x, y), m (iv y, iv x)), te))
      ]
      val () =
        List.app
          (fn (label, gEq) =>
             case Completion.proveEquational Completion.defaultBudget {
                    sign = s, order = ord, axioms = axioms, goal = gEq,
                    useOrdered = false, moduloAc = false
                  } of
               SOME pf =>
                 check ("Group theorem proved & verified: " ^ label,
                        Completion.verifyEqProof (s, huetRules, [], pf))
             | NONE => check ("Group theorem proved: " ^ label, false))
          groupGoals

      (* Non-theorem in general groups: commutativity fails *)
      val () =
        check ("non-theorem x * y = y * x not proved in Group",
               not (Option.isSome
                      (Completion.proveEquational Completion.defaultBudget {
                         sign = s, order = ord, axioms = axioms, goal = (m (x, y), m (y, x)),
                         useOrdered = false, moduloAc = false
                       })))

      (* Tamper check on JoinProof *)
      val () =
        case Completion.proveEquational Completion.defaultBudget {
               sign = s, order = ord, axioms = axioms, goal = (m (x, iv x), te),
               useOrdered = false, moduloAc = false
             } of
          SOME (Completion.JoinProof {lhs, rhs, leftProof, rightProof, ...}) =>
            check ("tampered JoinProof joinTerm rejected",
                   not (Completion.verifyEqProof (s, huetRules, [],
                          Completion.JoinProof {
                            lhs = lhs, rhs = rhs, joinTerm = x,
                            leftProof = leftProof, rightProof = rightProof
                          })))
        | _ => check ("expected JoinProof for x * i(x) = e", false)

      (* Commutativity fails cleanly in Classic KB & Huet *)
      val commEqs = [(m (x, y), m (y, x))]
      val () =
        check ("classicKnuthBendix returns FailedUnorientable on commutativity",
               case Completion.classicKnuthBendix Completion.defaultBudget (s, ord, commEqs) of
                 Completion.FailedUnorientable _ => true
               | _ => false)
      val () =
        check ("huetCompletion returns FailedUnorientable on commutativity",
               case Completion.huetCompletion Completion.defaultBudget (s, ord, commEqs) of
                 Completion.FailedUnorientable _ => true
               | _ => false)
    in
      ()
    end

  (* ---- 7. Ordered / Unfailing Completion (Commutative Monoid & Abelian Group) ---- *)

  fun testOrderedCompletion () =
    let
      val (s, g) = Signature.addSort (Signature.empty, "g")
      val (s, e) = addSym (s, "e", [], g, [])
      val (s, inv) = addSym (s, "i", [g], g, [])
      val (s, mul) = addSym (s, "*", [g, g], g, [])
      val x = Term.Var (Term.mkVar ("x", g))
      val y = Term.Var (Term.mkVar ("y", g))
      val z = Term.Var (Term.mkVar ("z", g))
      val te = Term.mkConst e
      fun m (u, v) = Term.App (mul, [u, v])
      fun iv u = Term.App (inv, [u])

      val ord = TermOrder.Lpo [inv, mul, e]
      val kboOrd = TermOrder.defaultKbo s

      (* Commutative Monoid under LPO *)
      val cmAxioms = [
        (m (te, x), x),
        (m (m (x, y), z), m (x, m (y, z))),
        (m (x, y), m (y, x))
      ]
      val (cmRules, cmUnor) =
        case Completion.orderedCompletion Completion.defaultBudget (s, ord, cmAxioms) of
          Completion.Convergent {rules, unorientable, ...} =>
            (check ("orderedCompletion saturates Commutative Monoid (LPO)", true);
             check ("CM has right-identity rule x * e -> x", hasRuleVariant (rules, m (x, te), x));
             check ("CM retains unorientable commutativity equations", List.length unorientable >= 2);
             (rules, unorientable))
        | _ => (check ("orderedCompletion saturates Commutative Monoid (LPO)", false); ([], []))

      (* Also verify Commutative Monoid under KBO *)
      val () =
        case Completion.orderedCompletion Completion.defaultBudget (s, kboOrd, cmAxioms) of
          Completion.Convergent {unorientable, ...} =>
            check ("orderedCompletion saturates Commutative Monoid (KBO)", not (List.null unorientable))
        | _ => check ("orderedCompletion saturates Commutative Monoid (KBO)", false)

      (* Prove x * (y * e) = y * x via OrderedChain and verify! *)
      val cmGoal = (m (x, m (y, te)), m (y, x))
      val () =
        case Completion.proveEquational Completion.defaultBudget {
               sign = s, order = ord, axioms = cmAxioms, goal = cmGoal,
               useOrdered = true, moduloAc = false
             } of
          SOME (pf as Completion.OrderedChain {lhs, rhs, steps}) =>
            (check ("CM goal x * (y * e) = y * x proved by OrderedChain", not (List.null steps));
             check ("CM OrderedChain verified", Completion.verifyEqProof (s, cmRules, cmUnor, pf));
             (* Tamper checks on OrderedChain *)
             case steps of
               (f0, lbl0, fwd0, pos0, sub0, t0) :: rest =>
                 (check ("tampered OrderedChain U99 label rejected",
                         not (Completion.verifyEqProof (s, cmRules, cmUnor,
                                Completion.OrderedChain {
                                  lhs = lhs, rhs = rhs,
                                  steps = (f0, "U99", fwd0, pos0, sub0, t0) :: rest
                                })));
                  check ("tampered OrderedChain rhs rejected",
                         not (Completion.verifyEqProof (s, cmRules, cmUnor,
                                Completion.OrderedChain {lhs = lhs, rhs = te, steps = steps})));
                  check ("tampered OrderedChain broken step rejected",
                         not (Completion.verifyEqProof (s, cmRules, cmUnor,
                                Completion.OrderedChain {
                                  lhs = lhs, rhs = rhs,
                                  steps = (f0, lbl0, fwd0, pos0, sub0, te) :: rest
                                }))))
             | [] => ())
        | SOME pf =>
            check ("CM goal proved & verified", Completion.verifyEqProof (s, cmRules, cmUnor, pf))
        | NONE => check ("CM goal x * (y * e) = y * x proved", false)

      (* Prove 3-variable CM identity (x * y) * z = z * (y * x) *)
      val () =
        case Completion.proveEquational Completion.defaultBudget {
               sign = s, order = ord, axioms = cmAxioms,
               goal = (m (m (x, y), z), m (z, m (y, x))),
               useOrdered = true, moduloAc = false
             } of
          SOME pf =>
            check ("CM 3-var identity proved & verified",
                   Completion.verifyEqProof (s, cmRules, cmUnor, pf))
        | NONE => check ("CM 3-var identity proved", false)

      (* Abelian Group of exponent 2 (Boolean group): finitely ground-convergent under Ordered Completion *)
      val bgAxioms = [
        (m (te, x), x),
        (m (x, x), te),
        (m (m (x, y), z), m (x, m (y, z))),
        (m (x, y), m (y, x))
      ]
      val (bgRules, bgUnor) =
        case Completion.orderedCompletion Completion.defaultBudget (s, ord, bgAxioms) of
          Completion.Convergent {rules, unorientable, ...} =>
            (check ("orderedCompletion saturates Abelian Group of exponent 2", true);
             check ("Abelian Group exp-2 retains unorientable equations", not (List.null unorientable));
             (rules, unorientable))
        | _ => (check ("orderedCompletion saturates Abelian Group of exponent 2", false); ([], []))

      val bgGoals = [
        ("x * (y * x) = y", (m (x, m (y, x)), y)),
        ("(x * y) * (x * z) = y * z", (m (m (x, y), m (x, z)), m (y, z)))
      ]
      val () =
        List.app
          (fn (label, gEq) =>
             case Completion.proveEquational Completion.defaultBudget {
                    sign = s, order = ord, axioms = bgAxioms, goal = gEq,
                    useOrdered = true, moduloAc = false
                  } of
               SOME pf =>
                 check ("Ordered Abelian exp-2 theorem proved & verified: " ^ label,
                        Completion.verifyEqProof (s, bgRules, bgUnor, pf))
             | NONE => check ("Ordered Abelian exp-2 theorem proved: " ^ label, false))
          bgGoals

      (* General Abelian Group via Ordered Completion (unfailing refutation/proving without FailedUnorientable) *)
      val abAxioms = [
        (m (te, x), x),
        (m (iv x, x), te),
        (m (m (x, y), z), m (x, m (y, z))),
        (m (x, y), m (y, x))
      ]
      val abBdg : Completion.budget = {
        maxIterations = 160,
        maxRules = 64,
        maxEquations = 256,
        maxTermNodes = 10000,
        rewriteSteps = 500
      }
      val (abRules, abUnor) =
        case Completion.orderedCompletion abBdg (s, ord, abAxioms) of
          Completion.Convergent {rules, unorientable, ...} =>
            (check ("orderedCompletion on Abelian Group did not fail unorientable", true);
             (rules, unorientable))
        | Completion.BudgetExhausted {rules, pendingEquations, ...} =>
            (check ("orderedCompletion on Abelian Group avoids FailedUnorientable", true);
             (rules, pendingEquations))
        | Completion.FailedUnorientable _ =>
            (check ("orderedCompletion on Abelian Group must not return FailedUnorientable", false);
             ([], []))

      val abGoals = [
        ("x * (y * e) = y * x", (m (x, m (y, te)), m (y, x))),
        ("i(x * y) = i(x) * i(y)", (iv (m (x, y)), m (iv x, iv y))),
        ("i(x) * (y * x) = y", (m (iv x, m (y, x)), y)),
        ("(x * y) * (i(x) * i(y)) = e", (m (m (x, y), m (iv x, iv y)), te))
      ]
      val () =
        List.app
          (fn (label, gEq) =>
             case Completion.proveEquational abBdg {
                    sign = s, order = ord, axioms = abAxioms, goal = gEq,
                    useOrdered = true, moduloAc = false
                  } of
               SOME pf =>
                 check ("Ordered Abelian theorem proved & verified: " ^ label,
                        Completion.verifyEqProof (s, abRules, abUnor, pf))
             | NONE => check ("Ordered Abelian theorem proved: " ^ label, false))
          abGoals
    in
      ()
    end

  (* ---- 8. Peterson-Stickel AC-Completion (Abelian Group) ---- *)

  fun testPetersonStickelAcCompletion () =
    let
      val (s, g) = Signature.addSort (Signature.empty, "g")
      val (s, zero) = addSym (s, "0", [], g, [])
      val (s, neg) = addSym (s, "-", [g], g, [])
      val (s, plus) = addSym (s, "+", [g, g], g, [Signature.Associative, Signature.Commutative])
      val x = Term.Var (Term.mkVar ("x", g))
      val y = Term.Var (Term.mkVar ("y", g))
      val z = Term.Var (Term.mkVar ("z", g))
      val z0 = Term.mkConst zero
      fun add (u, v) = Term.App (plus, [u, v])
      fun inv u = Term.App (neg, [u])

      val mpoOrd = TermOrder.Mpo [neg, plus, zero]
      val abBaseAxioms = [
        (add (z0, x), x),
        (add (inv x, x), z0)
      ]
      (* Also test with explicit C and A axioms present (must be stripped cleanly!) *)
      val abFullAxioms = [
        (add (z0, x), x),
        (add (inv x, x), z0),
        (add (x, y), add (y, x)),
        (add (add (x, y), z), add (x, add (y, z)))
      ]

      val acRules =
        case Completion.petersonStickelAcCompletion Completion.defaultBudget (s, mpoOrd, abBaseAxioms) of
          Completion.Convergent {rules, unorientable, ...} =>
            (check ("Peterson-Stickel completes Abelian Group (MPO) to 5 rules",
                    List.length rules = 5);
             check ("Peterson-Stickel has empty unorientable", List.null unorientable);
             rules)
        | _ => (check ("Peterson-Stickel completes Abelian Group (MPO)", false); [])

      val () =
        case Completion.petersonStickelAcCompletion Completion.defaultBudget (s, mpoOrd, abFullAxioms) of
          Completion.Convergent {rules, ...} =>
            check ("Peterson-Stickel strips explicit A/C axioms cleanly (5 rules)",
                   List.length rules = 5)
        | _ => check ("Peterson-Stickel with explicit A/C axioms converged", false)

      (* Also verify with admissible weight-0 KBO: w(-) = 0, prec [-, +, 0] *)
      val kboAcOrd =
        TermOrder.Kbo {
          precedence = [neg, plus, zero],
          weights = {varWeight = 1, symbolWeights = [(neg, 0)], defaultWeight = 1}
        }
      val () =
        case Completion.petersonStickelAcCompletion Completion.defaultBudget (s, kboAcOrd, abBaseAxioms) of
          Completion.Convergent {rules, ...} =>
            check ("Peterson-Stickel completes Abelian Group with weight-0 KBO (5 rules)",
                   List.length rules = 5)
        | _ => check ("Peterson-Stickel completes Abelian Group with weight-0 KBO", false)

      (* Verify AC-joinability of all AC critical pairs of the completed 5-rule system *)
      val acTrs : Rewrite.trs = {sign = s, rules = acRules}
      val allAcCps = Rewrite.acCriticalPairs Unify.defaultBudget acTrs
      val allJoin =
        List.all
          (fn cp =>
             let
               val lp = Rewrite.normalizeAc Rewrite.defaultBudget (acTrs, #left cp)
               val rp = Rewrite.normalizeAc Rewrite.defaultBudget (acTrs, #right cp)
             in
               Unify.verifyEUnifier (s, Unify.TheoryAc, [(#finish lp, #finish rp)], Term.emptySubst)
             end)
          allAcCps
      val () = check ("all AC critical pairs of completed Abelian Group join modulo AC", allJoin)

      (* Prove Abelian Group goals modulo AC & verify *)
      val acGoals = [
        ("-(x + y) + (y + x) = 0", (add (inv (add (x, y)), add (y, x)), z0)),
        ("(-(x + y)) + y = -x", (add (inv (add (x, y)), y), inv x)),
        ("(x + 0) + y = y + x", (add (add (x, z0), y), add (y, x))),
        ("-(-(x + (-y))) + y = x", (add (inv (inv (add (x, inv y))), y), x))
      ]
      val () =
        List.app
          (fn (label, gEq) =>
             case Completion.proveEquational Completion.defaultBudget {
                    sign = s, order = mpoOrd, axioms = abBaseAxioms, goal = gEq,
                    useOrdered = false, moduloAc = true
                  } of
               SOME pf =>
                 check ("AC Abelian theorem proved & verified: " ^ label,
                        Completion.verifyEqProof (s, acRules, [], pf))
             | NONE => check ("AC Abelian theorem proved: " ^ label, false))
          acGoals

      (* Non-theorem in Abelian Group: x + x = 0 *)
      val () =
        check ("non-theorem x + x = 0 not proved in Abelian Group",
               not (Option.isSome
                      (Completion.proveEquational Completion.defaultBudget {
                         sign = s, order = mpoOrd, axioms = abBaseAxioms,
                         goal = (add (x, x), z0),
                         useOrdered = false, moduloAc = true
                       })))
    in
      ()
    end

  (* ---- 9. Diverging Completion Bombs & Resource Guards ---- *)

  fun testBudgetExhaustionAndBombs () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, f) = addSym (s, "f", [i], i, [])
      val (s, g) = addSym (s, "g", [i], i, [])
      val (s, h) = addSym (s, "h", [i, i], i, [])
      val (s, a) = addSym (s, "a", [], i, [])
      val (s, b) = addSym (s, "b", [], i, [])
      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val ta = Term.mkConst a
      val tb = Term.mkConst b

      (* Known diverging system under LPO [h, g, f, a, b]:
         f(g(f(x))) -> g(f(x))? No, use classic Hermann / Dershowitz diverging pair:
         h(a, x) = x and h(f(x), y) = h(x, g(y))? Wait: h(f(a), x) -> ...
         Classic infinite critical pair chain:
           r1: f(g(x)) -> g(f(x))  (with f > g)
           r2: f(f(x)) -> g(x) ... wait: f(g(x)) with f(g(x)) -> no self overlap.
         Guaranteed infinite diverging TRS (string rewriting `aba -> baa`, `b -> ...` -> `a(b(a(x))) -> b(a(a(x)))`?):
           r1: f(g(f(x))) -> g(f(f(x))) under Lpo [f, g]!
           Check: f(g(f(x))) >_LPO g(f(f(x))):
             f > g, and f(g(f(x))) > f(f(x)) since g(f(x)) > f(x) (subterm)!
           Self-overlap of f(g(f(x))) with f(g(f(y))) at [0, 0]:
             peak: f(g(f(g(f(x)))))
             left: g(f(f(g(f(x))))) -> g(f(g(f(f(x)))))
             right: f(g(g(f(f(x))))) -> infinite family f(g^n(f(x))) -> g(f(g^{n-1}(f(f(x)))))!! *)
      val divOrd = TermOrder.Lpo [h, f, g, a, b]
      val divEqs = [
        (Term.App (f, [Term.App (g, [Term.App (f, [x])])]),
         Term.App (g, [Term.App (f, [Term.App (f, [x])])])),
        (Term.App (h, [ta, x]), Term.App (h, [x, tb]))
      ]
      val divEqsPure = [
        (Term.App (f, [Term.App (g, [Term.App (f, [x])])]),
         Term.App (g, [Term.App (f, [Term.App (f, [x])])]))
      ]
      val tightBdg : Completion.budget = {
        maxIterations = 40,
        maxRules = 20,
        maxEquations = 64,
        maxTermNodes = 2000,
        rewriteSteps = 200
      }

      val () =
        check ("classicKnuthBendix hits BudgetExhausted on diverging system",
               case Completion.classicKnuthBendix tightBdg (s, divOrd, divEqsPure) of
                 Completion.BudgetExhausted _ => true
               | _ => false)

      val () =
        check ("huetCompletion hits BudgetExhausted on diverging system",
               case Completion.huetCompletion tightBdg (s, divOrd, divEqsPure) of
                 Completion.BudgetExhausted _ => true
               | _ => false)

      val () =
        check ("orderedCompletion hits BudgetExhausted on diverging system",
               case Completion.orderedCompletion tightBdg (s, divOrd, divEqs) of
                 Completion.BudgetExhausted _ => true
               | _ => false)

      (* Tight iteration budget = 1 on Group axioms cleanly returns BudgetExhausted *)
      val () =
        check ("huetCompletion hits BudgetExhausted when maxIterations = 1",
               case Completion.huetCompletion
                      {maxIterations = 1, maxRules = 64, maxEquations = 64,
                       maxTermNodes = 1000, rewriteSteps = 100}
                      (s, divOrd, [(Term.App (f, [Term.App (g, [x])]), Term.App (g, [Term.App (f, [x])])),
                                   (Term.App (f, [ta]), tb)]) of
                 Completion.BudgetExhausted _ => true
               | _ => false)

      (* Invalid budget raises LogicError *)
      val () =
        check ("invalid negative maxIterations raises LogicError",
               raisesLogicError (fn () =>
                 Completion.huetCompletion
                   {maxIterations = ~1, maxRules = 10, maxEquations = 10,
                    maxTermNodes = 100, rewriteSteps = 10}
                   (s, divOrd, [])))

      (* Verify empty equation list converges immediately *)
      val () =
        check ("empty axioms converge immediately in Huet & Ordered",
               (case Completion.huetCompletion Completion.defaultBudget (s, divOrd, []) of
                  Completion.Convergent {rules = [], unorientable = [], iterations = 0} => true
                | _ => false)
               andalso
               (case Completion.orderedCompletion Completion.defaultBudget (s, divOrd, []) of
                  Completion.Convergent {rules = [], unorientable = [], iterations = 0} => true
                | _ => false))
    in
      ()
    end

  (* ---- 10. Audit Regressions: Rename Capture, Overflow Label, Partial Order & 6-Summand AC ---- *)

  fun testAuditRegressions () =
    let
      (* 10A. verifyEqProof rejects huge U-index label cleanly without Overflow *)
      val (s0, i0) = Signature.addSort (Signature.empty, "i")
      val (s0, a0) = addSym (s0, "a", [], i0, [])
      val (s0, b0) = addSym (s0, "b", [], i0, [])
      val (s0, f0) = addSym (s0, "f", [i0], i0, [])
      val (s0, g0) = addSym (s0, "g", [i0, i0], i0, [])
      val ta0 = Term.mkConst a0
      val tb0 = Term.mkConst b0
      val hugeLabelPf =
        Completion.OrderedChain {
          lhs = ta0,
          rhs = tb0,
          steps = [(ta0, "U999999999999999999999999999999", true, [], Term.emptySubst, tb0)]
        }
      val () =
        check ("verifyEqProof rejects huge overflowing U-label without raising Overflow",
               not (Completion.verifyEqProof (s0, [], [(ta0, tb0)], hugeLabelPf)))

      (* 10B. renamePairApart must rename extra RHS variables in unorientable equations *)
      val vx0 : Term.var = {name = "x", index = 0, sort = i0}
      val vx1 : Term.var = {name = "x", index = 1, sort = i0}
      val ordFG = TermOrder.Lpo [f0, g0, a0, b0]
      val extraVarAxioms = [
        (Term.App (f0, [Term.Var vx0]), Term.App (g0, [Term.Var vx0, Term.Var vx1])),
        (Term.App (f0, [ta0]), tb0)
      ]
      val () =
        case Completion.proveEquational Completion.defaultBudget {
               sign = s0,
               order = ordFG,
               axioms = extraVarAxioms,
               goal = (Term.App (g0, [ta0, tb0]), tb0),
               useOrdered = true,
               moduloAc = false
             } of
          SOME _ => check ("ordered completion derives g(a, b) = b without extra-var collapse", true)
        | NONE => check ("ordered completion derives g(a, b) = b without extra-var collapse", false)

      (* 10C. Partial-precedence ordered completion must not falsely drop equations via ground-joinability *)
      val (sP, iP) = Signature.addSort (Signature.empty, "i")
      val (sP, aP) = addSym (sP, "a", [], iP, [])
      val (sP, bP) = addSym (sP, "b", [], iP, [])
      val (sP, mP) = addSym (sP, "m", [iP, iP], iP, [])
      val xp = Term.Var (Term.mkVar ("x", iP))
      val yp = Term.Var (Term.mkVar ("y", iP))
      val zp = Term.Var (Term.mkVar ("z", iP))
      fun mp (u, v) = Term.App (mP, [u, v])
      val partialOrd = TermOrder.Lpo [mP] (* aP, bP omitted -> incomparable ground terms *)
      val _ = (aP, bP)
      val partAxioms = [
        (mp (xp, yp), mp (yp, xp)),
        (mp (mp (xp, yp), zp), mp (xp, mp (yp, zp)))
      ]
      val () =
        case Completion.orderedCompletion
               {maxIterations = 40, maxRules = 32, maxEquations = 128,
                maxTermNodes = 5000, rewriteSteps = 200}
               (sP, partialOrd, partAxioms) of
          Completion.Convergent {unorientable, ...} =>
            check ("partial-precedence orderedCompletion preserves unorientable commutativity",
                   not (List.null unorientable))
        | Completion.BudgetExhausted {pendingEquations, ...} =>
            check ("partial-precedence orderedCompletion retains pending equations",
                   not (List.null pendingEquations))
        | Completion.FailedUnorientable _ =>
            check ("orderedCompletion must not return FailedUnorientable", false)

      (* 10D. 6-summand AC extended overlap (multiset-deduplicated splits) *)
      val (sAc, gAc) = Signature.addSort (Signature.empty, "g")
      val (sAc, aAc) = addSym (sAc, "a", [], gAc, [])
      val (sAc, bAc) = addSym (sAc, "b", [], gAc, [])
      val (sAc, cAc) = addSym (sAc, "c", [], gAc, [])
      val (sAc, dAc) = addSym (sAc, "d", [], gAc, [])
      val (sAc, pAc) = addSym (sAc, "+", [gAc, gAc], gAc,
                               [Signature.Associative, Signature.Commutative])
      fun addAc (u, v) = Term.App (pAc, [u, v])
      val ka = Term.mkConst aAc
      val kb = Term.mkConst bAc
      val kc = Term.mkConst cAc
      val kd = Term.mkConst dAc
      val a4 = addAc (addAc (ka, ka), addAc (ka, ka))
      val a6 = addAc (a4, addAc (ka, ka))
      val a4c2 = addAc (a4, addAc (kc, kc))
      val trs6 : Rewrite.trs = {
        sign = sAc,
        rules = [
          {name = "r6a", lhs = a6, rhs = kb},
          {name = "r4a2c", lhs = a4c2, rhs = kd}
        ]
      }
      val cps6 = Rewrite.acCriticalPairs Unify.defaultBudget trs6
      val () =
        check ("6-summand AC extended rules find nontrivial overlap critical pair",
               not (List.null cps6))
    in
      ()
    end

  val tests =
    Test.describe "logic/rewrite_completion"
      [Test.it "rewrite-validate-trs" testValidateTrs,
       Test.it "rewrite-strategies-and-proof-verification" testStrategiesAndProofs,
       Test.it "rewrite-critical-pairs-and-newman" testCriticalPairsAndNewman,
       Test.it "rewrite-ac-rewriting-and-ac-critical-pairs" testAcRewritingAndCriticalPairs,
       Test.it "completion-kb-step-trace" testKbStepTrace,
       Test.it "completion-group-classic-and-huet" testGroupCompletionClassicAndHuet,
       Test.it "completion-ordered-comm-monoid-and-abelian-group" testOrderedCompletion,
       Test.it "completion-peterson-stickel-ac-abelian-group" testPetersonStickelAcCompletion,
       Test.it "completion-bombs-and-budget-exhaustion" testBudgetExhaustionAndBombs,
       Test.it "audit-regressions-rename-overflow-partial-ac6" testAuditRegressions]
end

structure LogicRewriteCompletionTestsMain =
  Main (struct val name = "logic/rewrite_completion" val tests = LogicRewriteCompletionTests.tests end)
val () = LogicRewriteCompletionTestsMain.main ()
