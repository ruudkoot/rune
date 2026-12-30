(* libraries: test/unit unicode digest logic *)
(* Milestones M5-M6 unit test suite: TermOrder and Unify
   (docs/plans/lib/logic.md, M5-M6). *)
structure LogicUnifyOrderTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun addSym (s, name, argSorts, resultSort, props) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = props, syntax = NONE})

  fun eqSubst (a : Term.subst, b : Term.subst) : bool =
    let
      fun go ([], []) = true
        | go ((v1, t1) :: xs, (v2, t2) :: ys) =
            Term.compareVar (v1, v2) = EQUAL andalso Term.equal (t1, t2) andalso go (xs, ys)
        | go _ = false
    in
      go (Term.substToList a, Term.substToList b)
    end

  fun isIdempotentSubst (sub : Term.subst) : bool =
    eqSubst (Term.composeSubst (sub, sub), sub)

  (* ---- 1. TermOrder Validation & Admissibility ---- *)

  fun testTermOrderValidation () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, c1) = addSym (s, "c1", [], i, [])
      val (s, c2) = addSym (s, "c2", [], i, [])
      val (s, u1) = addSym (s, "u1", [i], i, [])
      val (s, u2) = addSym (s, "u2", [i], i, [])
      val (s, f) = addSym (s, "f", [i, i], i, [])

      val (sSmall, _) = Signature.addSort (Signature.empty, "i")

      val () = TermOrder.validateOrder (s, TermOrder.defaultKbo s)
      val () = TermOrder.validateOrder (s, TermOrder.defaultLpo s)
      val () = TermOrder.validateOrder (s, TermOrder.Mpo [f, u1, u2, c1, c2])

      (* Duplicate symbol in precedence rejected *)
      val () = check ("LPO duplicate precedence rejected",
                      raisesLogicError (fn () => TermOrder.validateOrder (s, TermOrder.Lpo [f, c1, f])))
      val () = check ("MPO duplicate precedence rejected",
                      raisesLogicError (fn () => TermOrder.validateOrder (s, TermOrder.Mpo [u1, u1])))
      val () = check ("LPO foreign symbol rejected",
                      raisesLogicError (fn () => TermOrder.validateOrder (sSmall, TermOrder.Lpo [f])))
      val () = check ("KBO foreign symbol in weights rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (sSmall, TermOrder.Kbo {precedence = [],
                                                  weights = {varWeight = 1, symbolWeights = [(f, 1)], defaultWeight = 1}})))

      (* KBO weight admissibility violations *)
      val () = check ("KBO varWeight = 0 rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = 0, symbolWeights = [], defaultWeight = 1}})))
      val () = check ("KBO varWeight < 0 rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = ~2, symbolWeights = [], defaultWeight = 1}})))
      val () = check ("KBO negative defaultWeight rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = 1, symbolWeights = [], defaultWeight = ~1}})))
      val () = check ("KBO negative symbol weight rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = 1, symbolWeights = [(f, ~1)], defaultWeight = 1}})))
      val () = check ("KBO duplicate symbolWeights rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = 1, symbolWeights = [(f, 1), (f, 2)], defaultWeight = 1}})))
      val () = check ("KBO constant weight < varWeight rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = 2, symbolWeights = [(c1, 1)], defaultWeight = 2}})))
      val () = check ("KBO defaultWeight < varWeight violates nullary constant",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = 2, symbolWeights = [(c1, 2)], defaultWeight = 1}})))

      (* Valid unary weight-0 symbol strictly maximal in full precedence *)
      val validZeroUnary =
        TermOrder.Kbo {
          precedence = [u1, f, u2, c1, c2],
          weights = {varWeight = 1, symbolWeights = [(u1, 0)], defaultWeight = 1}
        }
      val () = TermOrder.validateOrder (s, validZeroUnary)

      (* Valid binary weight-0 symbol (arity >= 2 allowed without maximality) *)
      val validZeroBinary =
        TermOrder.Kbo {
          precedence = [u1, u2, c1, c2, f],
          weights = {varWeight = 1, symbolWeights = [(f, 0)], defaultWeight = 1}
        }
      val () = TermOrder.validateOrder (s, validZeroBinary)

      (* Unary weight-0 NOT first in precedence -> rejected *)
      val () = check ("KBO unary weight-0 non-maximal rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [f, u1, u2, c1, c2],
                                             weights = {varWeight = 1, symbolWeights = [(u1, 0)], defaultWeight = 1}})))
      (* Unary weight-0 in partial precedence omitting c2 -> rejected *)
      val () = check ("KBO unary weight-0 partial precedence rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [u1, f, u2, c1],
                                             weights = {varWeight = 1, symbolWeights = [(u1, 0)], defaultWeight = 1}})))
      (* Two unary weight-0 symbols -> rejected *)
      val () = check ("KBO two unary weight-0 symbols rejected",
                      raisesLogicError (fn () =>
                        TermOrder.validateOrder
                          (s, TermOrder.Kbo {precedence = [u1, u2, f, c1, c2],
                                             weights = {varWeight = 1, symbolWeights = [(u1, 0), (u2, 0)], defaultWeight = 1}})))
    in
      ()
    end

  (* ---- 2. LPO, KBO & MPO Properties and Group Orientation ---- *)

  fun testLpoKboMpoOrders () =
    let
      (* Group signature: inv > mul > e *)
      val (s, g) = Signature.addSort (Signature.empty, "g")
      val (s, eSym) = addSym (s, "e", [], g, [])
      val (s, mulSym) = addSym (s, "mul", [g, g], g, [])
      val (s, invSym) = addSym (s, "inv", [g], g, [])
      val (s, aSym) = addSym (s, "a", [], g, [])
      val (s, bSym) = addSym (s, "b", [], g, [])
      val (s, hSym) = addSym (s, "h", [g, g, g], g, [])

      val vx = Term.mkVar ("x", g)
      val vy = Term.mkVar ("y", g)
      val vz = Term.mkVar ("z", g)
      val x = Term.Var vx
      val y = Term.Var vy
      val z = Term.Var vz
      val e = Term.mkConst eSym
      val a = Term.mkConst aSym
      val b = Term.mkConst bSym
      fun mul (u, v) = Term.App (mulSym, [u, v])
      fun inv u = Term.App (invSym, [u])
      fun h3 (u, v, w) = Term.App (hSym, [u, v, w])

      val prec = [invSym, mulSym, hSym, aSym, bSym, eSym]
      val lpo = TermOrder.Lpo prec
      val mpo = TermOrder.Mpo prec
      val kboUnit = TermOrder.Kbo {
        precedence = prec,
        weights = {varWeight = 1, symbolWeights = [], defaultWeight = 1}
      }
      val kboZeroInv = TermOrder.Kbo {
        precedence = prec,
        weights = {varWeight = 1, symbolWeights = [(invSym, 0)], defaultWeight = 1}
      }

      (* Subterm property across all orders *)
      val () =
        List.app
          (fn ord =>
             (check ("subterm inv(x) > x", TermOrder.greater (s, ord, inv x, x));
              check ("subterm inv(inv(x)) > x", TermOrder.greater (s, ord, inv (inv x), x));
              check ("subterm mul(x, y) > x", TermOrder.greater (s, ord, mul (x, y), x));
              check ("subterm mul(x, y) > y", TermOrder.greater (s, ord, mul (x, y), y));
              check ("equal reflexive", TermOrder.compare (s, ord, mul (x, e), mul (x, e)) = TermOrder.Equal);
              check ("x vs y incomparable", TermOrder.compare (s, ord, x, y) = TermOrder.Incomparable);
              check ("orient inv(x) vs x is LR",
                     TermOrder.orient (s, ord, (inv x, x)) = TermOrder.OrientLR);
              check ("orient x vs inv(x) is RL",
                     TermOrder.orient (s, ord, (x, inv x)) = TermOrder.OrientRL);
              check ("orient x vs y is Unorientable",
                     TermOrder.orient (s, ord, (x, y)) = TermOrder.Unorientable)))
          [lpo, mpo, kboUnit, kboZeroInv]

      (* Classic Group axioms oriented under LPO and KBO(w(inv)=0) *)
      val groupRules = [
        (mul (e, x), x),
        (mul (inv x, x), e),
        (mul (mul (x, y), z), mul (x, mul (y, z))),
        (inv (inv x), x),
        (inv e, e),
        (inv (mul (x, y)), mul (inv y, inv x))
      ]
      val () =
        List.app
          (fn eq =>
             (check ("LPO orients group rule LR",
                     TermOrder.orient (s, lpo, eq) = TermOrder.OrientLR);
              check ("KBO(w(inv)=0) orients group rule LR",
                     TermOrder.orient (s, kboZeroInv, eq) = TermOrder.OrientLR)))
          groupRules

      (* KBO(w(inv)=0) special unary zero-weight comparisons *)
      val () = check ("KBO(w(inv)=0): inv(b) > a despite a > b",
                      TermOrder.greater (s, kboZeroInv, inv b, a))
      val () = check ("KBO(w(inv)=0): inv(inv(b)) > inv(a)",
                      TermOrder.greater (s, kboZeroInv, inv (inv b), inv a))
      val () = check ("KBO(unit): inv(mul(x,y)) vs mul(inv(y),inv(x)) is Less (weight 4 < 5)",
                      TermOrder.compare (s, kboUnit, inv (mul (x, y)), mul (inv y, inv x)) = TermOrder.Less)

      (* LPO vs MPO distinction on argument permutations *)
      val () = check ("LPO: mul(a, b) > mul(b, a)",
                      TermOrder.compare (s, lpo, mul (a, b), mul (b, a)) = TermOrder.Greater)
      val () = check ("MPO: mul(a, b) vs mul(b, a) Incomparable (same multiset)",
                      TermOrder.compare (s, mpo, mul (a, b), mul (b, a)) = TermOrder.Incomparable)
      val () = check ("MPO: h(a, b, e) > h(b, b, b) because a > b",
                      TermOrder.greater (s, mpo, h3 (a, b, e), h3 (b, b, b)))
      val () = check ("MPO: h(inv(x), b, e) > h(b, x, e) via multiset cancellation",
                      TermOrder.greater (s, mpo, h3 (inv x, b, e), h3 (b, x, e)))

      (* Stability under substitution & monotonicity under context *)
      val subs = [
        Term.substFromList [(vx, mul (a, b)), (vy, inv a), (vz, e)],
        Term.substFromList [(vx, inv (mul (y, a))), (vy, mul (b, b)), (vz, inv x)]
      ]
      val () =
        List.app
          (fn ord =>
             List.app
               (fn (l, r) =>
                  if TermOrder.greater (s, ord, l, r) then
                    (check ("monotonicity inv(l) > inv(r)",
                            TermOrder.greater (s, ord, inv l, inv r));
                     check ("monotonicity mul(l, z) > mul(r, z)",
                            TermOrder.greater (s, ord, mul (l, z), mul (r, z)));
                     check ("monotonicity mul(z, l) > mul(z, r)",
                            TermOrder.greater (s, ord, mul (z, l), mul (z, r)));
                     List.app
                       (fn sub =>
                          check ("stability sigma(l) > sigma(r)",
                                 TermOrder.greater
                                   (s, ord, Term.applySubst (sub, l), Term.applySubst (sub, r))))
                       subs)
                  else ())
               groupRules)
          [lpo, kboZeroInv, kboUnit]
    in
      ()
    end

  (* ---- 3. Syntactic Unification, Bomb Guard, Matching & Plotkin Anti-Unification ---- *)

  fun testSyntacticMatchAndAntiUnify () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, b) = Signature.addSort (s, "b")
      val (s, aSym) = addSym (s, "a", [], i, [])
      val (s, bSym) = addSym (s, "b", [], i, [])
      val (s, cSym) = addSym (s, "c", [], i, [])
      val (s, dSym) = addSym (s, "d", [], i, [])
      val (s, fSym) = addSym (s, "f", [i, i], i, [])
      val (s, gSym) = addSym (s, "g", [i], i, [])
      val (s, hSym) = addSym (s, "h", [i, i, i], i, [])

      val vx = Term.mkVar ("x", i)
      val vy = Term.mkVar ("y", i)
      val vz = Term.mkVar ("z", i)
      val vp = Term.mkVar ("p", b)
      val x = Term.Var vx
      val y = Term.Var vy
      val z = Term.Var vz
      val p = Term.Var vp
      val a = Term.mkConst aSym
      val bb = Term.mkConst bSym
      val cc = Term.mkConst cSym
      val dd = Term.mkConst dSym
      fun f (u, v) = Term.App (fSym, [u, v])
      fun g u = Term.App (gSym, [u])
      fun h3 (u, v, w) = Term.App (hSym, [u, v, w])

      (* Positive syntactic unification *)
      val eq1 = (f (x, g y), f (g a, z))
      val () =
        case Unify.unify (s, #1 eq1, #2 eq1) of
          NONE => check ("eq1 should unify", false)
        | SOME mgu =>
            (check ("eq1 verified", Unify.verifySyntacticUnifier (s, [eq1], mgu));
             check ("eq1 idempotent", isIdempotentSubst mgu);
             check ("eq1 x = g(a)", Term.lookupSubst (mgu, vx) = SOME (g a));
             check ("eq1 z = g(y)", Term.lookupSubst (mgu, vz) = SOME (g y)))

      (* Simultaneous equations *)
      val eqs2 = [(f (x, y), f (g z, a)), (z, bb)]
      val () =
        case Unify.unifyList (s, eqs2) of
          NONE => check ("eqs2 should unify", false)
        | SOME mgu =>
            (check ("eqs2 verified", Unify.verifySyntacticUnifier (s, eqs2, mgu));
             check ("eqs2 idempotent", isIdempotentSubst mgu);
             check ("eqs2 x = g(b)", Term.lookupSubst (mgu, vx) = SOME (g bb));
             check ("eqs2 y = a", Term.lookupSubst (mgu, vy) = SOME a))

      (* Negative: symbol clash, occurs check, indirect occurs check, sort mismatch *)
      val () = check ("symbol clash", not (Option.isSome (Unify.unify (s, a, bb))))
      val () = check ("direct occurs check", not (Option.isSome (Unify.unify (s, x, g x))))
      val () = check ("indirect occurs check",
                      not (Option.isSome (Unify.unifyList (s, [(x, g y), (y, f (x, a))]))))
      val () = check ("sort mismatch returns NONE",
                      not (Option.isSome (Unify.unify (s, x, p))))
      val () = check ("ill-sorted input raises LogicError",
                      raisesLogicError (fn () => Unify.unify (s, Term.App (gSym, [p]), x)))

      (* Exponential DAG bomb: x1 = f(x0, x0), ..., x25 = f(x24, x24) *)
      fun makeBombEqs (n : int) : Term.equation list =
        List.tabulate
          (n, fn k =>
             let
               val prev = Term.Var {name = "b", index = k, sort = i}
               val cur = Term.Var {name = "b", index = k + 1, sort = i}
             in
               (cur, f (prev, prev))
             end)
      val bomb25 = makeBombEqs 25
      val () = check ("exponential DAG bomb rejected cleanly",
                      raisesLogicError (fn () => Unify.unifyList (s, bomb25)))
      val () = check ("reversed exponential DAG bomb rejected cleanly",
                      raisesLogicError (fn () => Unify.unifyList (s, List.rev bomb25)))

      (* Cyclic DAG bomb (occurs check must terminate in O(n), not O(2^n)) *)
      val cyclicBomb =
        (Term.Var {name = "b", index = 0, sort = i},
         Term.Var {name = "b", index = 25, sort = i}) :: bomb25
      val () = check ("cyclic DAG bomb returns NONE quickly",
                      not (Option.isSome (Unify.unifyList (s, cyclicBomb))))

      (* Syntactic matching (rigid target variables!) *)
      val () =
        case Unify.matchTerm (s, f (x, y), f (a, z)) of
          NONE => check ("match f(x,y) -> f(a,z)", false)
        | SOME sub =>
            check ("match applies to target",
                   Term.equal (Term.applySubst (sub, f (x, y)), f (a, z)))
      val () = check ("match rejects instantiating target var",
                      not (Option.isSome (Unify.matchTerm (s, f (a, z), f (x, y)))))
      val () = check ("match f(x, x) -> f(x, y) fails (x rigid in target)",
                      not (Option.isSome (Unify.matchTerm (s, f (x, x), f (x, y)))))
      val () =
        case Unify.matchTerm (s, f (x, x), f (x, x)) of
          NONE => check ("match f(x,x) -> f(x,x) succeeds", false)
        | SOME sub => check ("match identity is empty", eqSubst (sub, Term.emptySubst))
      val () =
        case Unify.matchTerm (s, f (x, y), f (y, x)) of
          NONE => check ("match swap f(x,y) -> f(y,x)", false)
        | SOME sub =>
            check ("match swap produces f(y,x)",
                   Term.equal (Term.applySubst (sub, f (x, y)), f (y, x)))
      val () = check ("match sort mismatch",
                      not (Option.isSome (Unify.matchTerm (s, x, p))))

      (* Plotkin Anti-Unification *)
      val (lgg1, subS1, subT1) = Unify.antiUnify (s, f (a, a), f (bb, bb))
      val () = check ("lgg1 reconstructs s", Term.equal (Term.applySubst (subS1, lgg1), f (a, a)))
      val () = check ("lgg1 reconstructs t", Term.equal (Term.applySubst (subT1, lgg1), f (bb, bb)))
      val () = check ("lgg1 shares same var for identical disagreements",
                      List.length (Term.vars lgg1) = 1)

      val (lgg2, subS2, subT2) = Unify.antiUnify (s, f (a, bb), f (bb, a))
      val () = check ("lgg2 reconstructs s", Term.equal (Term.applySubst (subS2, lgg2), f (a, bb)))
      val () = check ("lgg2 reconstructs t", Term.equal (Term.applySubst (subT2, lgg2), f (bb, a)))
      val () = check ("lgg2 distinguishes reversed disagreements",
                      List.length (Term.vars lgg2) = 2)

      val tmA = h3 (f (a, bb), f (a, cc), f (a, bb))
      val tmB = h3 (f (x, bb), f (x, dd), f (x, bb))
      val (lgg3, subS3, subT3) = Unify.antiUnify (s, tmA, tmB)
      val () = check ("lgg3 reconstructs tmA", Term.equal (Term.applySubst (subS3, lgg3), tmA))
      val () = check ("lgg3 reconstructs tmB", Term.equal (Term.applySubst (subT3, lgg3), tmB))
      val () = check ("lgg3 has exactly 2 disagreement vars (a/x and c/d)",
                      List.length (Term.vars lgg3) = 2)
      val () = check ("antiUnify sort mismatch raises LogicError",
                      raisesLogicError (fn () => Unify.antiUnify (s, x, p)))

      (* Verify verifier rejects bogus substitution *)
      val () = check ("verifySyntacticUnifier rejects wrong binding",
                      not (Unify.verifySyntacticUnifier (s, [(x, a)], Term.singletonSubst (vx, bb))))
      val () = check ("verifySyntacticUnifier rejects ill-sorted binding",
                      not (Unify.verifySyntacticUnifier (s, [(x, x)], Term.singletonSubst (vx, p))))
    in
      ()
    end

  (* ---- 4. C-Unification ---- *)

  fun testCUnification () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, aSym) = addSym (s, "a", [], i, [])
      val (s, bSym) = addSym (s, "b", [], i, [])
      val (s, dSym) = addSym (s, "d", [], i, [])
      val (s, cSym) = addSym (s, "c", [i, i], i, [Signature.Commutative])
      val (s, fSym) = addSym (s, "f", [i, i], i, [])
      val (s, gSym) = addSym (s, "g", [i], i, [])

      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val u = Term.Var (Term.mkVar ("u", i))
      val v = Term.Var (Term.mkVar ("v", i))
      val a = Term.mkConst aSym
      val bb = Term.mkConst bSym
      val dd = Term.mkConst dSym
      fun cc (p, q) = Term.App (cSym, [p, q])
      fun f (p, q) = Term.App (fSym, [p, q])
      fun g p = Term.App (gSym, [p])

      (* c(x, y) = c(a, b) -> 2 unifiers *)
      val () =
        case Unify.unifyC Unify.defaultBudget (s, cc (x, y), cc (a, bb)) of
          Unify.NotUnifiable => check ("c(x,y)=c(a,b) unifiable", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("c(x,y)=c(a,b) not truncated", not truncated);
             check ("c(x,y)=c(a,b) has 2 unifiers", List.length unifiers = 2);
             check ("all c(x,y)=c(a,b) verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryC, [(cc (x, y), cc (a, bb))], sub)) unifiers))

      (* c(x, y) = c(u, v) -> 2 unifiers *)
      val () =
        case Unify.unifyC Unify.defaultBudget (s, cc (x, y), cc (u, v)) of
          Unify.NotUnifiable => check ("c(x,y)=c(u,v) unifiable", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("c(x,y)=c(u,v) not truncated", not truncated);
             check ("c(x,y)=c(u,v) has 2 unifiers", List.length unifiers = 2);
             check ("all c(x,y)=c(u,v) verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryC, [(cc (x, y), cc (u, v))], sub)) unifiers))

      (* c(x, a) = c(a, x) -> 1 minimal unifier (emptySubst) *)
      val () =
        case Unify.unifyC Unify.defaultBudget (s, cc (x, a), cc (a, x)) of
          Unify.NotUnifiable => check ("c(x,a)=c(a,x) unifiable", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("c(x,a)=c(a,x) not truncated", not truncated);
             check ("c(x,a)=c(a,x) has 1 minimal unifier", List.length unifiers = 1);
             check ("c(x,a)=c(a,x) MGU is empty", eqSubst (List.hd unifiers, Term.emptySubst)))

      (* Occurs check pruned on direct branch, solved on swapped branch: c(x, g(x)) = c(g(y), y) *)
      val () =
        case Unify.unifyC Unify.defaultBudget (s, cc (x, g x), cc (g y, y)) of
          Unify.NotUnifiable => check ("c(x,g(x))=c(g(y),y) unifiable", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("c(x,g(x))=c(g(y),y) not truncated", not truncated);
             check ("c(x,g(x))=c(g(y),y) has 1 unifier", List.length unifiers = 1);
             check ("c(x,g(x))=c(g(y),y) verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryC, [(cc (x, g x), cc (g y, y))], sub)) unifiers))

      (* Mixed C + free symbol f *)
      val mixL = f (cc (x, a), cc (y, x))
      val mixR = f (cc (bb, a), cc (dd, bb))
      val () =
        case Unify.unifyC Unify.defaultBudget (s, mixL, mixR) of
          Unify.NotUnifiable => check ("mixed C+free unifiable", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("mixed C+free not truncated", not truncated);
             check ("mixed C+free has 1 unifier", List.length unifiers = 1);
             check ("mixed C+free verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryC, [(mixL, mixR)], sub)) unifiers))

      (* Unsatisfiable C *)
      val () = check ("c(a, b) = c(a, d) not unifiable",
                      case Unify.unifyC Unify.defaultBudget (s, cc (a, bb), cc (a, dd)) of
                        Unify.NotUnifiable => true
                      | _ => false)
    in
      ()
    end

  (* ---- 5. AC & AC1 Unification (Stickel + Contejean-Devie + Budgets) ---- *)

  fun testAcAndAc1Unification () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, zSym) = addSym (s, "0", [], i, [])
      val (s, aSym) = addSym (s, "a", [], i, [])
      val (s, bSym) = addSym (s, "b", [], i, [])
      val (s, cSym) = addSym (s, "c", [], i, [])
      val (s, pSym) =
        addSym (s, "+", [i, i], i,
                [Signature.Associative, Signature.Commutative, Signature.Identity zSym])
      val (s, fSym) = addSym (s, "f", [i, i], i, [])
      val (s, gSym) = addSym (s, "g", [i], i, [])

      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val z = Term.Var (Term.mkVar ("z", i))
      val u = Term.Var (Term.mkVar ("u", i))
      val v = Term.Var (Term.mkVar ("v", i))
      val zero = Term.mkConst zSym
      val a = Term.mkConst aSym
      val bb = Term.mkConst bSym
      val cc = Term.mkConst cSym
      fun plus (p, q) = Term.App (pSym, [p, q])
      fun f (p, q) = Term.App (fSym, [p, q])
      fun g p = Term.App (gSym, [p])

      fun checkAcCount (label, th, lhs, rhs, expectedCount) =
        case Unify.unifyModulo Unify.defaultBudget (s, th, [(lhs, rhs)]) of
          Unify.NotUnifiable => check (label ^ " should unify", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check (label ^ " not truncated", not truncated);
             check (label ^ " count = " ^ Int.toString expectedCount
                    ^ " (got " ^ Int.toString (List.length unifiers) ^ ")",
                    List.length unifiers = expectedCount);
             check (label ^ " all verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, th, [(lhs, rhs)], sub)) unifiers))

      fun checkNotUnif (label, th, eqs) =
        check (label ^ " not unifiable",
               case Unify.unifyModulo Unify.defaultBudget (s, th, eqs) of
                 Unify.NotUnifiable => true
               | _ => false)

      (* Classic Stickel AC counts *)
      val () = checkAcCount ("x+y =_AC u+v (Stickel 7)", Unify.TheoryAc, plus (x, y), plus (u, v), 7)
      val () = checkAcCount ("x+y =_AC1 u+v (unitary 1)", Unify.TheoryAc1, plus (x, y), plus (u, v), 1)
      val () = checkAcCount ("x+a =_AC y+b (2)", Unify.TheoryAc, plus (x, a), plus (y, bb), 2)
      val () = checkAcCount ("x+a =_AC1 y+b (1)", Unify.TheoryAc1, plus (x, a), plus (y, bb), 1)
      val () = checkAcCount ("2x =_AC y+z (5)", Unify.TheoryAc, plus (x, x), plus (y, z), 5)
      val () = checkAcCount ("2x =_AC1 y+z (1)", Unify.TheoryAc1, plus (x, x), plus (y, z), 1)
      val () = checkAcCount ("2x =_AC 3y (1)", Unify.TheoryAc, plus (x, x), plus (y, plus (y, y)), 1)
      val () = checkAcCount ("2x =_AC1 3y (1)", Unify.TheoryAc1, plus (x, x), plus (y, plus (y, y)), 1)
      val () = checkAcCount ("a+a =_AC x+y (1)", Unify.TheoryAc, plus (a, a), plus (x, y), 1)
      val () = checkAcCount ("a+a =_AC1 x+y (3)", Unify.TheoryAc1, plus (a, a), plus (x, y), 3)
      val () = checkAcCount ("x+a =_AC y+a (cancel -> 1)", Unify.TheoryAc, plus (x, a), plus (y, a), 1)
      val () = checkAcCount ("x+a =_AC1 a (x->0 -> 1)", Unify.TheoryAc1, plus (x, a), a, 1)
      val () = checkAcCount ("x+y =_AC1 0 (both 0 -> 1)", Unify.TheoryAc1, plus (x, y), zero, 1)
      val () = checkAcCount ("x+a =_AC1 y+z (2)", Unify.TheoryAc1, plus (x, a), plus (y, z), 2)

      (* Direct wrappers unifyAc and unifyAc1 *)
      val () =
        case Unify.unifyAc Unify.defaultBudget (s, plus (x, y), plus (u, v)) of
          Unify.Unifiers {unifiers, truncated = false} =>
            check ("unifyAc direct count = 7", List.length unifiers = 7)
        | _ => check ("unifyAc direct failed", false)
      val () =
        case Unify.unifyAc1 Unify.defaultBudget (s, plus (x, y), plus (u, v)) of
          Unify.Unifiers {unifiers, truncated = false} =>
            check ("unifyAc1 direct count = 1", List.length unifiers = 1)
        | _ => check ("unifyAc1 direct failed", false)

      (* Negative AC / AC1 cases *)
      val () = checkNotUnif ("x+a =_AC a", Unify.TheoryAc, [(plus (x, a), a)])
      val () = checkNotUnif ("x+a =_AC b", Unify.TheoryAc, [(plus (x, a), bb)])
      val () = checkNotUnif ("x+a =_AC1 b", Unify.TheoryAc1, [(plus (x, a), bb)])
      val () = checkNotUnif ("a =_AC1 x+x", Unify.TheoryAc1, [(a, plus (x, x))])
      val () = checkNotUnif ("a+b =_AC a+c", Unify.TheoryAc, [(plus (a, bb), plus (a, cc))])

      (* Baader-Schulz combination: AC / AC1 + uninterpreted free symbols f, g *)
      val () = checkAcCount ("f(x+y, z) =_AC f(a+b, x)",
                             Unify.TheoryAc,
                             f (plus (x, y), z), f (plus (a, bb), x), 2)
      val () = checkAcCount ("x+y =_AC g(a)+g(b)",
                             Unify.TheoryAc,
                             plus (x, y), plus (g a, g bb), 2)
      val () = checkAcCount ("x+x =_AC g(u)+g(v)",
                             Unify.TheoryAc,
                             plus (x, x), plus (g u, g v), 1)
      val () = checkAcCount ("x+y =_AC a+g(x)",
                             Unify.TheoryAc,
                             plus (x, y), plus (a, g x), 1)
      val () = checkNotUnif ("cross-theory cycle x=g(y), y=x+a",
                             Unify.TheoryAc,
                             [(x, g y), (y, plus (x, a))])
      val () = checkAcCount ("x+y =_AC1 g(a) (collapsing AC1 + free)",
                             Unify.TheoryAc1,
                             plus (x, y), g a, 2)
      val () = checkAcCount ("x+g(x) =_AC1 g(0) (identity collapse across free)",
                             Unify.TheoryAc1,
                             plus (x, g x), g zero, 1)

      (* Budget truncation on large AC Diophantine problem *)
      fun mkV name = Term.Var (Term.mkVar (name, i))
      val bigLhs = plus (mkV "x1", plus (mkV "x2", plus (mkV "x3", mkV "x4")))
      val bigRhs = plus (mkV "y1", plus (mkV "y2", plus (mkV "y3", plus (mkV "y4", mkV "y5"))))
      val tightBdg : Unify.budget = {
        maxUnifiers = 15,
        maxSteps = 50000,
        maxDiophantineBasis = 40,
        maxTermNodes = 200000
      }
      val () =
        case Unify.unifyAc tightBdg (s, bigLhs, bigRhs) of
          Unify.NotUnifiable => check ("large AC should not report NotUnifiable", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("large AC truncated under tight budget", truncated);
             check ("large AC returned <= maxUnifiers", List.length unifiers <= 15);
             check ("large AC returned unifiers are valid",
                    List.all (fn sub => Unify.verifyEUnifier (s, Unify.TheoryAc, [(bigLhs, bigRhs)], sub)) unifiers))

      (* Diophantine basis cap truncation check *)
      val tinyBasisBdg : Unify.budget = {
        maxUnifiers = 100,
        maxSteps = 50000,
        maxDiophantineBasis = 3,
        maxTermNodes = 200000
      }
      val () =
        case Unify.unifyAc tinyBasisBdg (s, plus (x, y), plus (u, v)) of
          Unify.Unifiers {truncated, ...} =>
            check ("basis cap = 3 truncates x+y=u+v", truncated)
        | Unify.NotUnifiable => check ("basis cap should truncate, not fail", false)
    in
      ()
    end

  (* ---- 6. Unitary Boolean Ring Unification (SVE / Loewenheim) & Combined ---- *)

  fun testBooleanRingUnification () =
    let
      val (s, b) = Signature.addSort (Signature.empty, "b")
      val (s, zeroSym) = addSym (s, "0", [], b, [])
      val (s, oneSym) = addSym (s, "1", [], b, [])
      val (s, xorSym) =
        addSym (s, "xor", [b, b], b,
                [Signature.Associative, Signature.Commutative, Signature.Identity zeroSym])
      val (s, andSym) =
        addSym (s, "and", [b, b], b,
                [Signature.Associative, Signature.Commutative, Signature.Identity oneSym, Signature.Idempotent])
      val (s, aSym) = addSym (s, "a", [], b, [])
      val (s, bSym) = addSym (s, "b", [], b, [])
      val (s, fSym) = addSym (s, "f", [b], b, [])

      val spec = {xorSym = xorSym, andSym = andSym, zeroSym = zeroSym, oneSym = oneSym}
      val thBr = Unify.TheoryBooleanRing spec

      val vx = Term.mkVar ("x", b)
      val vy = Term.mkVar ("y", b)
      val vz = Term.mkVar ("z", b)
      val x = Term.Var vx
      val y = Term.Var vy
      val z = Term.Var vz
      val zero = Term.mkConst zeroSym
      val one = Term.mkConst oneSym
      val a = Term.mkConst aSym
      val bb = Term.mkConst bSym
      fun bxor (p, q) = Term.App (xorSym, [p, q])
      fun band (p, q) = Term.App (andSym, [p, q])
      fun f p = Term.App (fSym, [p])

      (* Independent truth-table evaluator for pure Boolean ring terms with free constants a, b *)
      fun evalBr (env : (string * bool) list, tm : Term.t) : bool =
        case tm of
          Term.Var v =>
            (case List.find (fn (n, _) => n = #name v) env of
               SOME (_, bv) => bv
             | NONE => false)
        | Term.App (sym, []) =>
            if sym = zeroSym then false
            else if sym = oneSym then true
            else if sym = aSym then
              (case List.find (fn (n, _) => n = "a") env of SOME (_, bv) => bv | NONE => false)
            else if sym = bSym then
              (case List.find (fn (n, _) => n = "b") env of SOME (_, bv) => bv | NONE => false)
            else false
        | Term.App (sym, [p, q]) =>
            if sym = xorSym then evalBr (env, p) <> evalBr (env, q)
            else if sym = andSym then evalBr (env, p) andalso evalBr (env, q)
            else false
        | _ => false

      fun allTruthAssignments (names : string list) : (string * bool) list list =
        case names of
          [] => [[]]
        | n :: rest =>
            let
              val sub = allTruthAssignments rest
            in
              List.map (fn e => (n, false) :: e) sub @ List.map (fn e => (n, true) :: e) sub
            end

      fun checkBrMguTruth (label, lhs, rhs, names, checkRepro) =
        case Unify.unifyBooleanRing spec (s, lhs, rhs) of
          NONE => check (label ^ " should unify", false)
        | SOME mgu =>
            let
              val () = check (label ^ " verifyEUnifier",
                              Unify.verifyEUnifier (s, thBr, [(lhs, rhs)], mgu))
              val lSub = Term.applySubst (mgu, lhs)
              val rSub = Term.applySubst (mgu, rhs)
              val envs = allTruthAssignments names
              val soundAll =
                List.all (fn env => evalBr (env, lSub) = evalBr (env, rSub)) envs
              val () = check (label ^ " truth-table sound", soundAll)
              val () =
                if checkRepro then
                  let
                    val reproAll =
                      List.all
                        (fn env =>
                           if evalBr (env, lhs) <> evalBr (env, rhs) then true
                           else
                             List.all
                               (fn (v, vRhs) => evalBr (env, vRhs) = evalBr (env, Term.Var v))
                               (Term.substToList mgu))
                        envs
                  in
                    check (label ^ " Loewenheim reproductive MGU", reproAll)
                  end
                else ()
            in
              ()
            end

      (* Pure Boolean ring equations *)
      val () = checkBrMguTruth ("x xor y = 1", bxor (x, y), one, ["x", "y"], true)
      val () = checkBrMguTruth ("x and y = 0", band (x, y), zero, ["x", "y"], true)
      val () = checkBrMguTruth ("x or y = 1", bxor (bxor (x, y), band (x, y)), one, ["x", "y"], true)
      val () = checkBrMguTruth ("x and (x xor 1) = 0", band (x, bxor (x, one)), zero, ["x"], true)
      val () = checkBrMguTruth ("3-var linear", bxor (bxor (x, y), z), one, ["x", "y", "z"], true)

      (* Free constants as parameters *)
      val () = check ("a*x + b = 0 unsolvable over free constants",
                      not (Option.isSome (Unify.unifyBooleanRing spec (s, bxor (band (a, x), bb), zero))))
      val () = checkBrMguTruth ("a*x + a*b = 0 solvable",
                                bxor (band (a, x), band (a, bb)), zero, ["a", "b", "x"], true)
      val () = checkBrMguTruth ("x + a = y + b",
                                bxor (x, a), bxor (y, bb), ["a", "b", "x", "y"], true)

      (* Unsatisfiable Boolean equations *)
      val () = check ("x + (x + 1) = 0 unsatisfiable",
                      not (Option.isSome (Unify.unifyBooleanRing spec (s, bxor (x, bxor (x, one)), zero))))
      val () = check ("x*(x+1) = 1 unsatisfiable",
                      not (Option.isSome (Unify.unifyBooleanRing spec (s, band (x, bxor (x, one)), one))))

      (* Invalid Boolean ring specs raise LogicError *)
      val () = check ("duplicate BR symbol raises LogicError",
                      raisesLogicError (fn () =>
                        Unify.unifyBooleanRing
                          {xorSym = xorSym, andSym = xorSym, zeroSym = zeroSym, oneSym = oneSym}
                          (s, x, y)))

      (* Combined BooleanRing + free symbol f via Baader-Schulz *)
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s, thBr, [(bxor (f x, f y), bxor (f a, f bb))]) of
          Unify.NotUnifiable => check ("f(x)+f(y)=f(a)+f(b) unifiable", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("f(x)+f(y)=f(a)+f(b) not truncated", not truncated);
             check ("f(x)+f(y)=f(a)+f(b) has 2 unifiers", List.length unifiers = 2);
             check ("f(x)+f(y)=f(a)+f(b) verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, thBr, [(bxor (f x, f y), bxor (f a, f bb))], sub)) unifiers))

      val () =
        case Unify.unifyModulo Unify.defaultBudget (s, thBr, [(bxor (f x, f y), zero)]) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("f(x)+f(y)=0 has 1 unifier", List.length unifiers = 1);
             check ("f(x)+f(y)=0 verified",
                    Unify.verifyEUnifier (s, thBr, [(bxor (f x, f y), zero)], List.hd unifiers)))
        | _ => check ("f(x)+f(y)=0 should unify", false)

      (* Linear constant restriction in BR + free: x * f(x) = 0 -> x = 0! *)
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s, thBr, [(band (x, f x), zero)]) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("x * f(x) = 0 has >= 1 unifier", not (List.null unifiers));
             check ("x * f(x) = 0 verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, thBr, [(band (x, f x), zero)], sub)) unifiers))
        | _ => check ("x * f(x) = 0 should unify with x |-> 0", false)

      val () = check ("x xor f(x) = 0 has no solution",
                      case Unify.unifyModulo Unify.defaultBudget (s, thBr, [(bxor (x, f x), zero)]) of
                        Unify.NotUnifiable => true
                      | _ => false)
    in
      ()
    end

  (* ---- 7. Combined AC + C and E-Matching ---- *)

  fun testCombinedAndEMatching () =
    let
      val (s, i) = Signature.addSort (Signature.empty, "i")
      val (s, zSym) = addSym (s, "0", [], i, [])
      val (s, aSym) = addSym (s, "a", [], i, [])
      val (s, bSym) = addSym (s, "b", [], i, [])
      val (s, cSym) = addSym (s, "c", [], i, [])
      val (s, pSym) =
        addSym (s, "+", [i, i], i,
                [Signature.Associative, Signature.Commutative, Signature.Identity zSym])
      val (s, comSym) = addSym (s, "com", [i, i], i, [Signature.Commutative])
      val (s, fSym) = addSym (s, "f", [i], i, [])

      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val z = Term.Var (Term.mkVar ("z", i))
      val a = Term.mkConst aSym
      val bb = Term.mkConst bSym
      val cc = Term.mkConst cSym
      fun plus (p, q) = Term.App (pSym, [p, q])
      fun com (p, q) = Term.App (comSym, [p, q])
      fun f p = Term.App (fSym, [p])

      (* CombinedTheory [TheoryAc, TheoryC] *)
      val combTh = Unify.CombinedTheory [Unify.TheoryAc, Unify.TheoryC]
      val eqComb = (com (plus (x, a), y), com (bb, plus (z, a)))
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s, combTh, [eqComb]) of
          Unify.NotUnifiable => check ("Combined AC+C should unify", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("Combined AC+C not truncated", not truncated);
             check ("Combined AC+C has 1 unifier", List.length unifiers = 1);
             check ("Combined AC+C verified",
                    List.all (fn sub => Unify.verifyEUnifier (s, combTh, [eqComb], sub)) unifiers))

      (* AC-matching: x + y matching a + b + c yields ALL 6 non-empty binary partitions *)
      val tgt3 = plus (a, plus (bb, cc))
      val () =
        case Unify.matchModulo Unify.defaultBudget (s, Unify.TheoryAc, plus (x, y), tgt3) of
          Unify.NotUnifiable => check ("AC match x+y -> a+b+c should succeed", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("AC match not truncated", not truncated);
             check ("AC match x+y -> a+b+c has 6 partitions", List.length unifiers = 6);
             check ("all 6 AC matchers equate apply(m, x+y) =_AC a+b+c",
                    List.all
                      (fn m => Unify.verifyEUnifier (s, Unify.TheoryAc, [(Term.applySubst (m, plus (x, y)), tgt3)], Term.emptySubst))
                      unifiers))

      (* AC-matching with variable name collision between pattern and target: x+y -> x+a *)
      val () =
        case Unify.matchModulo Unify.defaultBudget (s, Unify.TheoryAc, plus (x, y), plus (x, a)) of
          Unify.NotUnifiable => check ("AC match x+y -> x+a should succeed", false)
        | Unify.Unifiers {unifiers, truncated} =>
            (check ("AC match x+y -> x+a not truncated", not truncated);
             check ("AC match x+y -> x+a has 2 matchers", List.length unifiers = 2);
             check ("both x+y -> x+a matchers valid",
                    List.all
                      (fn m => Unify.verifyEUnifier (s, Unify.TheoryAc, [(Term.applySubst (m, plus (x, y)), plus (x, a))], Term.emptySubst))
                      unifiers))

      (* AC1-matching: x + y matching a + b yields 4 partitions (including 0) *)
      val () =
        case Unify.matchModulo Unify.defaultBudget (s, Unify.TheoryAc1, plus (x, y), plus (a, bb)) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("AC1 match x+y -> a+b has 4 matchers", List.length unifiers = 4);
             check ("all 4 AC1 matchers valid",
                    List.all
                      (fn m => Unify.verifyEUnifier (s, Unify.TheoryAc1, [(Term.applySubst (m, plus (x, y)), plus (a, bb))], Term.emptySubst))
                      unifiers))
        | _ => check ("AC1 match x+y -> a+b failed", false)

      (* Mixed AC + Free matching with rigid target variable z: x + f(y) -> a + f(z) *)
      val () =
        case Unify.matchModulo Unify.defaultBudget (s, Unify.TheoryAc, plus (x, f y), plus (a, f z)) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("mixed AC+free match has 1 matcher", List.length unifiers = 1);
             check ("mixed AC+free matcher valid",
                    Unify.verifyEUnifier (s, Unify.TheoryAc, [(Term.applySubst (List.hd unifiers, plus (x, f y)), plus (a, f z))], Term.emptySubst)))
        | _ => check ("mixed AC+free match failed", false)

      (* Rigid target var cannot be instantiated *)
      val () = check ("matchModulo a -> x fails",
                      case Unify.matchModulo Unify.defaultBudget (s, Unify.TheoryAc, a, x) of
                        Unify.NotUnifiable => true
                      | _ => false)
    in
      ()
    end

  (* ---- 8. Miller L_lambda Higher-Order Pattern Unification ---- *)

  fun testMillerHoPatternUnification () =
    let
      val (fo0, iSort) = Signature.addSort (Signature.empty, "i")
      val (fo1, oSort) = Signature.addSort (fo0, "o")
      val hs0 = HoTerm.fromFoSig fo1

      val ti = HoTerm.Base iSort
      val to = HoTerm.Base oSort
      val tii = HoTerm.Arrow (ti, ti)
      val tiii = HoTerm.mkArrow ([ti, ti], ti)
      val tiiii = HoTerm.mkArrow ([ti, ti, ti], ti)

      val (hs, fSym) = HoTerm.addConst (hs0, {name = "f", ty = tiii, syntax = NONE, binder = NONE})
      val (hs, gSym) = HoTerm.addConst (hs, {name = "g", ty = tiii, syntax = NONE, binder = NONE})
      val (hs, hSym) = HoTerm.addConst (hs, {name = "h", ty = tii, syntax = NONE, binder = NONE})
      val (hs, kSym) = HoTerm.addConst (hs, {name = "k", ty = tii, syntax = NONE, binder = NONE})
      val (hs, pSym) = HoTerm.addConst (hs, {name = "p", ty = HoTerm.Arrow (tii, ti), syntax = NONE, binder = NONE})

      val fC = HoTerm.Const fSym
      val gC = HoTerm.Const gSym
      val hC = HoTerm.Const hSym
      val kC = HoTerm.Const kSym
      val pC = HoTerm.Const pSym

      val mF1 : HoTerm.meta_var = {name = "F", index = 0, ty = tii}
      val mF2 : HoTerm.meta_var = {name = "F2", index = 0, ty = tiii}
      val mF3 : HoTerm.meta_var = {name = "F3", index = 0, ty = tiiii}
      val mG2 : HoTerm.meta_var = {name = "G2", index = 0, ty = tiii}
      val mF0 : HoTerm.meta_var = {name = "F0", index = 0, ty = ti}
      val mFid : HoTerm.meta_var = {name = "Fid", index = 0, ty = tii}
      val mHo : HoTerm.meta_var = {name = "Ho", index = 0, ty = HoTerm.Arrow (tii, ti)}
      val mBad : HoTerm.meta_var = {name = "Bad", index = 0, ty = to}

      fun lam (n, ty, b) = HoTerm.Lam (n, ty, b)
      fun app2 (c, a, b) = HoTerm.App (HoTerm.App (c, a), b)
      fun app3 (c, a, b, d) = HoTerm.App (HoTerm.App (HoTerm.App (c, a), b), d)

      (* 1. \x. ?F x = \x. f x x  ==>  ?F |-> \x. f x x *)
      val eq1 = (lam ("x", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 0)),
                 lam ("x", ti, app2 (fC, HoTerm.Bound 0, HoTerm.Bound 0)))
      val () =
        case Unify.unifyHoPattern (hs, [eq1]) of
          Unify.HoNotUnifiable => check ("HO eq1 should unify", false)
        | Unify.HoUnifiable {subst, residualFlexFlex} =>
            (check ("HO eq1 no residual", List.null residualFlexFlex);
             check ("HO eq1 verified", Unify.verifyHoUnifier (hs, [eq1], subst));
             check ("HO eq1 ?F = \\x. f x x",
                    case HoTerm.lookupMetaSubst (subst, mF1) of
                      SOME rhs => HoTerm.alphaEqual (rhs, lam ("x", ti, app2 (fC, HoTerm.Bound 0, HoTerm.Bound 0)))
                    | NONE => false))

      (* 2. \x y. ?F x = \x y. g x y  ==>  HoNotUnifiable (escaping y!) *)
      val eq2 = (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 1))),
                 lam ("x", ti, lam ("y", ti, app2 (gC, HoTerm.Bound 1, HoTerm.Bound 0))))
      val () = check ("HO eq2 escaping bound var rejected",
                      case Unify.unifyHoPattern (hs, [eq2]) of
                        Unify.HoNotUnifiable => true
                      | _ => false)

      (* 3. Argument permutation: \x y. ?F2 y x = \x y. g x y  ==>  ?F2 |-> \a b. g b a *)
      val eq3 = (lam ("x", ti, lam ("y", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 0, HoTerm.Bound 1))),
                 lam ("x", ti, lam ("y", ti, app2 (gC, HoTerm.Bound 1, HoTerm.Bound 0))))
      val () =
        case Unify.unifyHoPattern (hs, [eq3]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO eq3 permutation verified", Unify.verifyHoUnifier (hs, [eq3], subst))
        | _ => check ("HO eq3 permutation failed", false)

      (* 4. Flex-rigid pruning: \x y. ?F1 x = \x y. h (?G2 x y)  ==>  prunes y from ?G2! *)
      val eq4 = (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 1))),
                 lam ("x", ti, lam ("y", ti, HoTerm.App (hC, app2 (HoTerm.Meta mG2, HoTerm.Bound 1, HoTerm.Bound 0)))))
      val () =
        case Unify.unifyHoPattern (hs, [eq4]) of
          Unify.HoNotUnifiable => check ("HO eq4 pruning should unify", false)
        | Unify.HoUnifiable {subst, residualFlexFlex} =>
            (check ("HO eq4 pruning no residual", List.null residualFlexFlex);
             check ("HO eq4 pruning verified", Unify.verifyHoUnifier (hs, [eq4], subst));
             check ("HO eq4 ?G2 bound (pruned)", Option.isSome (HoTerm.lookupMetaSubst (subst, mG2)));
             check ("HO eq4 ?F1 bound", Option.isSome (HoTerm.lookupMetaSubst (subst, mF1))))

      (* 5. Flex-flex same head: \x y. ?F2 x y = \x y. ?F2 y x *)
      val eq5 = (lam ("x", ti, lam ("y", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 1, HoTerm.Bound 0))),
                 lam ("x", ti, lam ("y", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 0, HoTerm.Bound 1))))
      val () =
        case Unify.unifyHoPattern (hs, [eq5]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO eq5 flex-flex same head verified", Unify.verifyHoUnifier (hs, [eq5], subst))
        | _ => check ("HO eq5 flex-flex same head failed", false)

      (* 6. Flex-flex same head partial match: \x y z. ?F3 x y z = \x y z. ?F3 x z y *)
      val eq6 = (lam ("x", ti, lam ("y", ti, lam ("z", ti, app3 (HoTerm.Meta mF3, HoTerm.Bound 2, HoTerm.Bound 1, HoTerm.Bound 0)))),
                 lam ("x", ti, lam ("y", ti, lam ("z", ti, app3 (HoTerm.Meta mF3, HoTerm.Bound 2, HoTerm.Bound 0, HoTerm.Bound 1)))))
      val () =
        case Unify.unifyHoPattern (hs, [eq6]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO eq6 partial same-head verified", Unify.verifyHoUnifier (hs, [eq6], subst))
        | _ => check ("HO eq6 partial same-head failed", false)

      (* 7. Flex-flex distinct heads: \x y z. ?F2 x y = \x y z. ?G2 y z *)
      val eq7 = (lam ("x", ti, lam ("y", ti, lam ("z", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 2, HoTerm.Bound 1)))),
                 lam ("x", ti, lam ("y", ti, lam ("z", ti, app2 (HoTerm.Meta mG2, HoTerm.Bound 1, HoTerm.Bound 0)))))
      val () =
        case Unify.unifyHoPattern (hs, [eq7]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO eq7 distinct-head intersection verified", Unify.verifyHoUnifier (hs, [eq7], subst))
        | _ => check ("HO eq7 distinct-head intersection failed", false)

      (* 8. Eta-expanded bound arg: \x : i->i. ?Ho (\z. x z) = \x. p x *)
      val eq8 = (lam ("x", tii, HoTerm.App (HoTerm.Meta mHo, lam ("z", ti, HoTerm.App (HoTerm.Bound 1, HoTerm.Bound 0)))),
                 lam ("x", tii, HoTerm.App (pC, HoTerm.Bound 0)))
      val () =
        case Unify.unifyHoPattern (hs, [eq8]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO eq8 eta-contracted pattern verified", Unify.verifyHoUnifier (hs, [eq8], subst))
        | _ => check ("HO eq8 eta-contracted pattern failed", false)

      (* 9. 0-arity meta escaping vs closed inner lambda *)
      val eq9Fail = (lam ("x", ti, HoTerm.Meta mF0), lam ("x", ti, HoTerm.Bound 0))
      val () = check ("HO eq9 0-arity escaping rejected",
                      case Unify.unifyHoPattern (hs, [eq9Fail]) of
                        Unify.HoNotUnifiable => true
                      | _ => false)
      val eq9Ok = (lam ("x", ti, HoTerm.Meta mFid), lam ("x", ti, lam ("z", ti, HoTerm.Bound 0)))
      val () =
        case Unify.unifyHoPattern (hs, [eq9Ok]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO eq9 0-arity inner binder verified", Unify.verifyHoUnifier (hs, [eq9Ok], subst))
        | _ => check ("HO eq9 0-arity inner binder failed", false)

      (* 10. Occurs check, rigid-rigid clash, type mismatch *)
      val eqOccurs = (lam ("x", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 0)),
                      lam ("x", ti, HoTerm.App (hC, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 0))))
      val () = check ("HO occurs check rejected",
                      case Unify.unifyHoPattern (hs, [eqOccurs]) of
                        Unify.HoNotUnifiable => true
                      | _ => false)
      val eqClash = (lam ("x", ti, HoTerm.App (hC, HoTerm.Bound 0)),
                     lam ("x", ti, HoTerm.App (kC, HoTerm.Bound 0)))
      val () = check ("HO rigid-rigid clash rejected",
                      case Unify.unifyHoPattern (hs, [eqClash]) of
                        Unify.HoNotUnifiable => true
                      | _ => false)
      val () = check ("HO type mismatch rejected",
                      case Unify.unifyHoPattern (hs, [(HoTerm.Meta mF0, HoTerm.Meta mBad)]) of
                        Unify.HoNotUnifiable => true
                      | _ => false)

      (* 11. Non-pattern deferred into residualFlexFlex: \x. ?F2 x x = \x. ?F1 x *)
      val eqNonPat = (lam ("x", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 0, HoTerm.Bound 0)),
                      lam ("x", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 0)))
      val () =
        case Unify.unifyHoPattern (hs, [eqNonPat]) of
          Unify.HoNotUnifiable => check ("HO non-pattern should defer, not fail", false)
        | Unify.HoUnifiable {residualFlexFlex, ...} =>
            (check ("HO non-pattern deferred (count = 1)", List.length residualFlexFlex = 1);
             let
               val (r1, r2) = List.hd residualFlexFlex
             in
               check ("HO residual pair well-typed and matching types",
                      HoTerm.typeOf (hs, r1) = HoTerm.typeOf (hs, r2))
             end)

      (* 12. Non-pattern resolved by second equation via fixpoint pass *)
      val eqFix1 = (lam ("x", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 0, HoTerm.Bound 0)),
                    lam ("x", ti, app2 (fC, HoTerm.Bound 0, HoTerm.Bound 0)))
      val eqFix2 = (HoTerm.Meta mF2, fC)
      val () =
        case Unify.unifyHoPattern (hs, [eqFix1, eqFix2]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO fixpoint resolves deferred non-pattern",
                   Unify.verifyHoUnifier (hs, [eqFix1, eqFix2], subst))
        | _ => check ("HO fixpoint resolution failed", false)

      (* 13. verifyHoUnifier rejects bogus substitution *)
      val () = check ("verifyHoUnifier rejects wrong binding",
                      not (Unify.verifyHoUnifier
                             (hs, [eq1], HoTerm.extendMetaSubst (HoTerm.emptyMetaSubst, mF1, hC))))

      (* 14. Nested lambda inside flex-rigid RHS with pruning:
             \x y. ?F_curried x = \x y. \z. g (?G3 x y z) z  ==>  prunes y, keeps x and local z *)
      val mFcur : HoTerm.meta_var = {name = "Fcur", index = 0, ty = HoTerm.Arrow (ti, tii)}
      val mG3 : HoTerm.meta_var = {name = "G3", index = 0, ty = tiiii}
      val eq14 =
        (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mFcur, HoTerm.Bound 1))),
         lam ("x", ti, lam ("y", ti,
           lam ("z", ti,
             app2 (gC, app3 (HoTerm.Meta mG3, HoTerm.Bound 2, HoTerm.Bound 1, HoTerm.Bound 0), HoTerm.Bound 0)))))
      val () =
        case Unify.unifyHoPattern (hs, [eq14]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            (check ("HO eq14 nested-binder pruning verified", Unify.verifyHoUnifier (hs, [eq14], subst));
             check ("HO eq14 ?G3 pruned", Option.isSome (HoTerm.lookupMetaSubst (subst, mG3)));
             check ("HO eq14 ?Fcur bound", Option.isSome (HoTerm.lookupMetaSubst (subst, mFcur))))
        | _ => check ("HO eq14 nested-binder pruning failed", false)

      (* 15. Higher-order function parameter + Free variable rigid atom *)
      val mChurch : HoTerm.meta_var = {name = "Ch", index = 0, ty = HoTerm.mkArrow ([tii, ti], ti)}
      val freeC : HoTerm.ho_var = {name = "c", index = 0, ty = ti}
      val eq15 =
        (lam ("fn", tii, lam ("x", ti, app2 (HoTerm.Meta mChurch, HoTerm.Bound 1, HoTerm.Bound 0))),
         lam ("fn", tii, lam ("x", ti,
           app2 (fC, HoTerm.App (HoTerm.Bound 1, HoTerm.App (HoTerm.Bound 1, HoTerm.Bound 0)),
                     HoTerm.Free freeC))))
      val () =
        case Unify.unifyHoPattern (hs, [eq15]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO eq15 higher-order arg + Free var verified",
                   Unify.verifyHoUnifier (hs, [eq15], subst))
        | _ => check ("HO eq15 higher-order arg + Free var failed", false)
    in
      ()
    end

  (* ---- 9. Advanced Multi-Theory, Many-Sorted, Higher-Coeff Diophantine & Order Edge Cases ---- *)

  fun testAdvancedEdgeCases () =
    let
      (* 9A. TermOrder subtle boundary cases *)
      val (s0, i) = Signature.addSort (Signature.empty, "i")
      val (s0, aSym) = addSym (s0, "a", [], i, [])
      val (s0, bSym) = addSym (s0, "b", [], i, [])
      val (s0, fSym) = addSym (s0, "f", [i, i], i, [])
      val (s0, gSym) = addSym (s0, "g", [i], i, [])
      val (s0, hSym) = addSym (s0, "h", [i, i, i], i, [])
      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val a = Term.mkConst aSym
      val bb = Term.mkConst bSym
      fun f (p, q) = Term.App (fSym, [p, q])
      fun g p = Term.App (gSym, [p])
      fun h3 (p, q, r) = Term.App (hSym, [p, q, r])

      val lpo = TermOrder.Lpo [fSym, gSym, hSym, aSym, bSym]
      val mpo = TermOrder.Mpo [fSym, gSym, hSym, aSym, bSym]
      val kboCustom = TermOrder.Kbo {
        precedence = [fSym, gSym, hSym, aSym, bSym],
        weights = {varWeight = 1, symbolWeights = [(gSym, 1), (aSym, 1), (bSym, 2)], defaultWeight = 1}
      }
      val kboHuge = TermOrder.Kbo {
        precedence = [],
        weights = {varWeight = 5, symbolWeights = [(fSym, 1000000000), (aSym, 5), (bSym, 10)], defaultWeight = 10}
      }
      val () = check ("LPO2c rejects when tail var y not dominated",
                      TermOrder.compare (s0, lpo, f (g a, x), f (a, y)) = TermOrder.Incomparable)
      val () = check ("KBO rejects when var count violated despite larger weight",
                      TermOrder.compare (s0, kboCustom, h3 (a, a, a), g x) = TermOrder.Incomparable)
      val () = check ("KBO equal weight lex tiebreak f(g(x),a) > f(x,b)",
                      TermOrder.compare (s0, kboCustom, f (g x, a), f (x, bb)) = TermOrder.Greater)
      val () = check ("KBO huge weights without int overflow",
                      TermOrder.greater (s0, kboHuge, f (a, a), h3 (bb, bb, bb)))
      val () = check ("MPO multiset duplicates h(a,a,b) > h(a,b,b)",
                      TermOrder.greater (s0, mpo, h3 (a, a, bb), h3 (a, bb, bb)))

      (* 9B. Two distinct AC symbols (+ and mul) combined via Baader-Schulz *)
      val (s1, i1) = Signature.addSort (Signature.empty, "i")
      val (s1, z1) = addSym (s1, "0", [], i1, [])
      val (s1, a1) = addSym (s1, "a", [], i1, [])
      val (s1, b1) = addSym (s1, "b", [], i1, [])
      val (s1, c1) = addSym (s1, "c", [], i1, [])
      val (s1, d1) = addSym (s1, "d", [], i1, [])
      val (s1, plusSym) =
        addSym (s1, "+", [i1, i1], i1,
                [Signature.Associative, Signature.Commutative, Signature.Identity z1])
      val (s1, mulSym) =
        addSym (s1, "*", [i1, i1], i1,
                [Signature.Associative, Signature.Commutative])

      val x1 = Term.Var (Term.mkVar ("x", i1))
      val y1 = Term.Var (Term.mkVar ("y", i1))
      val z1v = Term.Var (Term.mkVar ("z", i1))
      val w1 = Term.Var (Term.mkVar ("w", i1))
      val ta1 = Term.mkConst a1
      val tb1 = Term.mkConst b1
      val tc1 = Term.mkConst c1
      val td1 = Term.mkConst d1
      fun pl (p, q) = Term.App (plusSym, [p, q])
      fun ml (p, q) = Term.App (mulSym, [p, q])

      (* (x * y) + z = (a * b) + c  ==>  2 unifiers *)
      val eqTwoAc1 = (pl (ml (x1, y1), z1v), pl (ml (ta1, tb1), tc1))
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s1, Unify.TheoryAc, [eqTwoAc1]) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("two AC syms (x*y)+z=(a*b)+c has 2 unifiers", List.length unifiers = 2);
             check ("two AC syms eq1 verified",
                    List.all (fn sub => Unify.verifyEUnifier (s1, Unify.TheoryAc, [eqTwoAc1], sub)) unifiers))
        | _ => check ("two AC syms eq1 failed", false)

      (* (x * y) + w = (a * b) + z  ==>  4 minimal unifiers *)
      val eqTwoAc2 = (pl (ml (x1, y1), w1), pl (ml (ta1, tb1), z1v))
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s1, Unify.TheoryAc, [eqTwoAc2]) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("two AC syms (x*y)+w=(a*b)+z has 4 unifiers", List.length unifiers = 4);
             check ("two AC syms eq2 verified",
                    List.all (fn sub => Unify.verifyEUnifier (s1, Unify.TheoryAc, [eqTwoAc2], sub)) unifiers))
        | _ => check ("two AC syms eq2 failed", false)

      (* Simultaneous AC equation systems *)
      val acSysOk = [(pl (x1, y1), pl (ta1, tb1)), (pl (x1, z1v), pl (ta1, tc1))]
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s1, Unify.TheoryAc, acSysOk) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("AC system 2 eqs has 1 unifier", List.length unifiers = 1);
             check ("AC system 2 eqs verified",
                    Unify.verifyEUnifier (s1, Unify.TheoryAc, acSysOk, List.hd unifiers)))
        | _ => check ("AC system 2 eqs failed", false)

      val acSysBad = [(pl (x1, y1), pl (ta1, tb1)), (pl (x1, z1v), pl (tc1, td1))]
      val () = check ("inconsistent AC system returns NotUnifiable",
                      case Unify.unifyModulo Unify.defaultBudget (s1, Unify.TheoryAc, acSysBad) of
                        Unify.NotUnifiable => true
                      | _ => false)

      (* Higher Diophantine coefficients: 2x + 3y =_AC 5z (5 unifiers) & 2a + x =_AC1 3y (1 unifier) *)
      val eq235 = (pl (pl (x1, x1), pl (y1, pl (y1, y1))),
                   pl (z1v, pl (z1v, pl (z1v, pl (z1v, z1v)))))
      val () =
        case Unify.unifyAc Unify.defaultBudget (s1, #1 eq235, #2 eq235) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("2x+3y =_AC 5z has 5 unifiers", List.length unifiers = 5);
             check ("2x+3y =_AC 5z all verified",
                    List.all (fn sub => Unify.verifyEUnifier (s1, Unify.TheoryAc, [eq235], sub)) unifiers))
        | _ => check ("2x+3y =_AC 5z failed", false)

      val eq2a3y = (pl (pl (ta1, ta1), x1), pl (y1, pl (y1, y1)))
      val () =
        case Unify.unifyAc1 Unify.defaultBudget (s1, #1 eq2a3y, #2 eq2a3y) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("2a+x =_AC1 3y has 1 unifier", List.length unifiers = 1);
             check ("2a+x =_AC1 3y verified",
                    Unify.verifyEUnifier (s1, Unify.TheoryAc1, [eq2a3y], List.hd unifiers)))
        | _ => check ("2a+x =_AC1 3y failed", false)

      (* 9C. Many-sorted CombinedTheory [TheoryBooleanRing, TheoryAc] + cross-sort free symbol *)
      val (s2, iSort) = Signature.addSort (Signature.empty, "i")
      val (s2, bSort) = Signature.addSort (s2, "b")
      val (s2, zB) = addSym (s2, "0", [], bSort, [])
      val (s2, oB) = addSym (s2, "1", [], bSort, [])
      val (s2, xB) = addSym (s2, "xor", [bSort, bSort], bSort, [])
      val (s2, aB) = addSym (s2, "and", [bSort, bSort], bSort, [])
      val (s2, aI) = addSym (s2, "a", [], iSort, [])
      val (s2, bI) = addSym (s2, "b", [], iSort, [])
      val (s2, pI) = addSym (s2, "+", [iSort, iSort], iSort, [Signature.Associative, Signature.Commutative])
      val (s2, pairSym) = addSym (s2, "pair", [bSort, iSort], iSort, [])

      val vp = Term.Var (Term.mkVar ("p", bSort))
      val vq = Term.Var (Term.mkVar ("q", bSort))
      val vxI = Term.Var (Term.mkVar ("x", iSort))
      val vyI = Term.Var (Term.mkVar ("y", iSort))
      val combMs =
        Unify.CombinedTheory
          [Unify.TheoryBooleanRing {xorSym = xB, andSym = aB, zeroSym = zB, oneSym = oB},
           Unify.TheoryAc]
      val eqMs =
        (Term.App (pairSym, [Term.App (xB, [vp, vq]), Term.App (pI, [vxI, vyI])]),
         Term.App (pairSym, [Term.mkConst oB, Term.App (pI, [Term.mkConst aI, Term.mkConst bI])]))
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s2, combMs, [eqMs]) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("many-sorted BR+AC has 2 unifiers", List.length unifiers = 2);
             check ("many-sorted BR+AC all verified",
                    List.all (fn sub => Unify.verifyEUnifier (s2, combMs, [eqMs], sub)) unifiers))
        | _ => check ("many-sorted BR+AC failed", false)

      (* Multi-equation Boolean ring system via unifyModulo *)
      val brTh2 = Unify.TheoryBooleanRing {xorSym = xB, andSym = aB, zeroSym = zB, oneSym = oB}
      val brSysOk = [(Term.App (xB, [vp, vq]), Term.mkConst oB),
                     (Term.App (aB, [vp, vq]), Term.mkConst zB)]
      val () =
        case Unify.unifyModulo Unify.defaultBudget (s2, brTh2, brSysOk) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("BR 2-eq consistent system has 1 unifier", List.length unifiers = 1);
             check ("BR 2-eq consistent system verified",
                    Unify.verifyEUnifier (s2, brTh2, brSysOk, List.hd unifiers)))
        | _ => check ("BR 2-eq consistent system failed", false)

      val brSysBad = [(Term.App (xB, [vp, vq]), Term.mkConst oB),
                      (Term.App (aB, [vp, vq]), Term.mkConst oB)]
      val () = check ("BR 2-eq contradictory system NotUnifiable",
                      case Unify.unifyModulo Unify.defaultBudget (s2, brTh2, brSysBad) of
                        Unify.NotUnifiable => true
                      | _ => false)
    in
      ()
    end

  (* ---- 10. Audit Regressions: DAG Unification, Miller Pruning, BR Linear Orders & Sorts ---- *)

  fun testAuditRegressions () =
    let
      (* 10A. Twin-DAG unification bomb (syntactic & C) must not blow up O(2^n) *)
      val (sD, iD) = Signature.addSort (Signature.empty, "i")
      val (sD, aD) = addSym (sD, "a", [], iD, [])
      val (sD, bD) = addSym (sD, "b", [], iD, [])
      val (sD, fD) = addSym (sD, "f", [iD, iD], iD, [])
      val (sD, cD) = addSym (sD, "c", [iD, iD], iD, [Signature.Commutative])
      fun xv k = Term.Var {name = "x", index = k, sort = iD}
      fun yv k = Term.Var {name = "y", index = k, sort = iD}
      val xChain30 =
        List.tabulate (30, fn k => (xv (k + 1), Term.App (fD, [xv k, xv k])))
      val yChain30 =
        List.tabulate (30, fn k => (yv (k + 1), Term.App (fD, [yv k, yv k])))
      val twinUnsat =
        xChain30 @ yChain30 @ [(xv 30, yv 30), (xv 0, Term.mkConst aD), (yv 0, Term.mkConst bD)]
      val () = check ("30-step twin-DAG unsat syntactic unification returns NONE quickly",
                      not (Option.isSome (Unify.unifyList (sD, twinUnsat))))

      val xChain24 =
        List.tabulate (24, fn k => (xv (k + 1), Term.App (fD, [xv k, xv k])))
      val yChain24 =
        List.tabulate (24, fn k => (yv (k + 1), Term.App (fD, [yv k, yv k])))
      val twinCUnsat =
        xChain24 @ yChain24
        @ [(Term.App (cD, [xv 24, Term.mkConst aD]), Term.App (cD, [yv 24, Term.mkConst aD])),
           (xv 0, Term.mkConst aD),
           (yv 0, Term.mkConst bD)]
      val () = check ("24-step twin-DAG unsat C-unification returns NotUnifiable quickly",
                      case Unify.unifyModulo Unify.defaultBudget (sD, Unify.TheoryC, twinCUnsat) of
                        Unify.NotUnifiable => true
                      | _ => false)

      (* 10B. Miller L_lambda double-pruning soundness & prune-then-defer termination *)
      val (foH, iH) = Signature.addSort (Signature.empty, "i")
      val hs0 = HoTerm.fromFoSig foH
      val ti = HoTerm.Base iH
      val tii = HoTerm.Arrow (ti, ti)
      val tiii = HoTerm.mkArrow ([ti, ti], ti)
      val (hs, fHSym) = HoTerm.addConst (hs0, {name = "f", ty = tiii, syntax = NONE, binder = NONE})
      val (hs, hHSym) = HoTerm.addConst (hs, {name = "h", ty = tii, syntax = NONE, binder = NONE})
      val fHC = HoTerm.Const fHSym
      val hHC = HoTerm.Const hHSym
      val mF : HoTerm.meta_var = {name = "F", index = 0, ty = tii}
      val mG : HoTerm.meta_var = {name = "G", index = 0, ty = tiii}
      val mK : HoTerm.meta_var = {name = "K", index = 0, ty = tii}
      fun lam (n, ty, b) = HoTerm.Lam (n, ty, b)
      fun app2 (c, a, b) = HoTerm.App (HoTerm.App (c, a), b)

      val eqDoublePrune =
        (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mF, HoTerm.Bound 1))),
         lam ("x", ti, lam ("y", ti,
           app2 (fHC,
                 app2 (HoTerm.Meta mG, HoTerm.Bound 1, HoTerm.Bound 0),
                 app2 (HoTerm.Meta mG, HoTerm.Bound 0, HoTerm.Bound 1)))))
      val () =
        case Unify.unifyHoPattern (hs, [eqDoublePrune]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} =>
            check ("HO double-pruning produces sound verified MGU",
                   Unify.verifyHoUnifier (hs, [eqDoublePrune], subst))
        | _ => check ("HO double-pruning should succeed with empty residual", false)

      val eqPruneThenDefer =
        (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mF, HoTerm.Bound 1))),
         lam ("x", ti, lam ("y", ti,
           app2 (fHC,
                 app2 (HoTerm.Meta mG, HoTerm.Bound 1, HoTerm.Bound 0),
                 HoTerm.App (HoTerm.Meta mK, HoTerm.App (hHC, HoTerm.Bound 0))))))
      val () =
        case Unify.unifyHoPattern (hs, [eqPruneThenDefer]) of
          Unify.HoUnifiable {residualFlexFlex, ...} =>
            check ("HO partial-prune-then-defer terminates cleanly with 1 residual",
                   List.length residualFlexFlex = 1)
        | Unify.HoNotUnifiable =>
            check ("HO partial-prune-then-defer must defer, not fail", false)

      (* 10C. Many-sorted BR fast-path must not mix non-BR sort equations into ANF *)
      val (sB, bS) = Signature.addSort (Signature.empty, "b")
      val (sB, iS) = Signature.addSort (sB, "i")
      val (sB, zB) = addSym (sB, "0", [], bS, [])
      val (sB, oB) = addSym (sB, "1", [], bS, [])
      val (sB, xB) = addSym (sB, "xor", [bS, bS], bS, [])
      val (sB, aB) = addSym (sB, "and", [bS, bS], bS, [])
      val (sB, cI) = addSym (sB, "c1", [], iS, [])
      val (sB, fB) = addSym (sB, "f", [bS], bS, [])
      val (sB, gB) = addSym (sB, "g", [bS], bS, [])
      val (sB, hB) = addSym (sB, "h", [bS], bS, [])
      val brTh = Unify.TheoryBooleanRing {xorSym = xB, andSym = aB, zeroSym = zB, oneSym = oB}

      val bx = Term.Var (Term.mkVar ("x", bS))
      val by = Term.Var (Term.mkVar ("y", bS))
      val bz = Term.Var (Term.mkVar ("z", bS))
      val ui = Term.Var (Term.mkVar ("u", iS))
      fun bxor (p, q) = Term.App (xB, [p, q])
      fun band (p, q) = Term.App (aB, [p, q])
      fun fb p = Term.App (fB, [p])
      fun gb p = Term.App (gB, [p])
      fun hb p = Term.App (hB, [p])

      val msBrEqs = [(bxor (bx, by), Term.mkConst oB), (ui, Term.mkConst cI)]
      val () =
        case Unify.unifyModulo Unify.defaultBudget (sB, brTh, msBrEqs) of
          Unify.Unifiers {unifiers = u :: _, truncated = false} =>
            check ("many-sorted BR + unrelated sort const equation unifies & verifies",
                   Unify.verifyEUnifier (sB, brTh, msBrEqs, u))
        | _ => check ("many-sorted BR + unrelated sort const equation failed", false)

      (* 10D. Boolean ring + free symbols: asymmetric & symmetric linear constant restrictions *)
      val asym1 = [(by, fb bx), (band (bx, gb by), Term.mkConst zB)]
      val () =
        case Unify.unifyModulo Unify.defaultBudget (sB, brTh, asym1) of
          Unify.Unifiers {unifiers = u :: _, truncated = false} =>
            check ("BR+free asymmetric y=f(x), x*g(y)=0 unifies & verifies",
                   Unify.verifyEUnifier (sB, brTh, asym1, u))
        | _ => check ("BR+free asymmetric y=f(x), x*g(y)=0 should unify", false)

      val asym2 = [(bx, gb by), (band (by, fb bx), Term.mkConst zB)]
      val () =
        case Unify.unifyModulo Unify.defaultBudget (sB, brTh, asym2) of
          Unify.Unifiers {unifiers = u :: _, truncated = false} =>
            check ("BR+free reverse asymmetric x=g(y), y*f(x)=0 unifies & verifies",
                   Unify.verifyEUnifier (sB, brTh, asym2, u))
        | _ => check ("BR+free reverse asymmetric x=g(y), y*f(x)=0 should unify", false)

      val symBr = [(bxor (bxor (band (bx, fb bx), band (by, gb by)), band (fb bx, gb by)),
                    Term.mkConst zB)]
      val () =
        case Unify.unifyModulo Unify.defaultBudget (sB, brTh, symBr) of
          Unify.Unifiers {unifiers, truncated = false} =>
            (check ("BR+free symmetric x*f(x)+y*g(y)+f(x)*g(y)=0 finds both minimal unifiers",
                    List.length unifiers = 2);
             check ("BR+free symmetric unifiers all verify",
                    List.all (fn u => Unify.verifyEUnifier (sB, brTh, symBr, u)) unifiers))
        | _ => check ("BR+free symmetric equation should unify", false)

      val chain3 = [(bz, gb by), (by, fb bx), (band (bx, hb bz), Term.mkConst zB)]
      val () =
        case Unify.unifyModulo Unify.defaultBudget (sB, brTh, chain3) of
          Unify.Unifiers {unifiers = u :: _, truncated = false} =>
            check ("BR+free 3-var linear chain z=g(y), y=f(x), x*h(z)=0 unifies & verifies",
                   Unify.verifyEUnifier (sB, brTh, chain3, u))
        | _ => check ("BR+free 3-var linear chain should unify", false)
    in
      ()
    end

  val tests =
    Test.describe "logic/unify_order"
      [Test.it "term-order-validation-and-admissibility" testTermOrderValidation,
       Test.it "lpo-kbo-mpo-orders-and-group-orientation" testLpoKboMpoOrders,
       Test.it "syntactic-unify-bomb-match-and-anti-unify" testSyntacticMatchAndAntiUnify,
       Test.it "c-unification" testCUnification,
       Test.it "ac-ac1-unification-diophantine-and-baader-schulz" testAcAndAc1Unification,
       Test.it "boolean-ring-sve-and-combined-unification" testBooleanRingUnification,
       Test.it "combined-ac-c-and-e-matching" testCombinedAndEMatching,
       Test.it "miller-l-lambda-ho-pattern-unification" testMillerHoPatternUnification,
       Test.it "advanced-multi-theory-many-sorted-and-order-edges" testAdvancedEdgeCases,
       Test.it "audit-regressions-dag-miller-br-lcr" testAuditRegressions]
end

structure LogicUnifyOrderTestsMain =
  Main (struct val name = "logic/unify_order" val tests = LogicUnifyOrderTests.tests end)
val () = LogicUnifyOrderTestsMain.main ()
