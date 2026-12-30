(* libraries: test/unit unicode digest logic *)
(* Milestones M10-M11 unit test suite: Fol and Modal
   (docs/plans/lib/logic.md, M10-M11). *)
structure LogicFolModalTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun addSym (s, name, argSorts, resultSort) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = [], syntax = NONE})

  fun expectRefutedVerified (label : string,
                             bdg : Fol.prover_budget,
                             sign : Signature.t,
                             mode : Fol.prover_mode,
                             order : TermOrder.order_spec,
                             axioms : Fol.formula list,
                             goal : Fol.formula) : Fol.refutation_proof option =
    let
      val cs = Fol.clausify (sign, axioms @ [Fol.FNot goal])
      val res = Fol.proveEntailment bdg {sign = sign, mode = mode, order = order, axioms = axioms, goal = goal}
    in
      case res of
        Fol.Refuted pf =>
          (check (label ^ " (refuted & verified)", Fol.verifyRefutation (cs, pf));
           SOME pf)
      | Fol.Saturated _ =>
          (check (label ^ " (unexpectedly saturated)", false); NONE)
      | Fol.BudgetExhausted {reason, processedCount} =>
          (check (label ^ " (budget exhausted after " ^ Int.toString processedCount ^ ": " ^ reason ^ ")", false);
           NONE)
    end

  fun proofUsesWhy (pred : Fol.justification -> bool, pf : Fol.refutation_proof) : bool =
    let
      val steps = #steps pf
      val n = Vector.length steps
      fun go i =
        if i >= n then false
        else if pred (#why (Vector.sub (steps, i))) then true
        else go (i + 1)
    in
      go 0
    end

  (* ---- 1. Fol Clausification, Multi-Sorted Skolemization & HoTerm Bridge ---- *)

  fun testFolClausifyAndHoBridge () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, kSort) = Signature.addSort (s1, "k")
      val (s3, pSym) = addSym (s2, "P", [iSort], oSort)
      val (s4, rSym) = addSym (s3, "R", [iSort, iSort], oSort)
      val (s5, mSym) = addSym (s4, "M", [iSort, kSort], oSort)
      val (s6, fSym) = addSym (s5, "f", [iSort], iSort)
      val (s7, aSym) = addSym (s6, "a", [], iSort)

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vk = Term.mkVar ("z", kSort)
      val tx = Term.Var vx
      val ty = Term.Var vy
      val tk = Term.Var vk
      val ta = Term.mkConst aSym

      (* Doc example from fol_sig.sml *)
      val (sd, bd) = Signature.addSort (Signature.empty, "o")
      val (sd, pd) = addSym (sd, "p", [], bd)
      val csDoc = Fol.clausify (sd, [Fol.FAtom (Fol.Pred (pd, [])), Fol.FNot (Fol.FAtom (Fol.Pred (pd, [])))])
      val () = check ("clausify doc example length = 2", List.length (#clauses csDoc) = 2)

      (* Multi-sorted Skolemization: forall x:i. exists z:k. M(x, z) -> $sk_0 : i -> k *)
      val fSk = Fol.FForall (vx, Fol.FExists (vk, Fol.FAtom (Fol.Pred (mSym, [tx, tk]))))
      val csSk = Fol.clausify (s7, [fSk])
      val () = check ("multi-sorted skolemized formula yields 1 clause", List.length (#clauses csSk) = 1)
      val () =
        case Signature.findSymbol (#sign csSk, "$sk_0") of
          NONE => check ("skolem symbol $sk_0 created", false)
        | SOME sk =>
            let
              val info = Signature.symbolInfo (#sign csSk, sk)
            in
              check ("skolem $sk_0 has argSort [i]", #argSorts info = [iSort]);
              check ("skolem $sk_0 has resultSort k", #resultSort info = kSort)
            end

      (* Variable shadowing & free variables in clausify *)
      val shadowFormula =
        Fol.FForall (vx, Fol.FAnd (Fol.FAtom (Fol.Pred (pSym, [tx])),
                                   Fol.FExists (vx, Fol.FAtom (Fol.Pred (rSym, [tx, ta])))))
      val csShadow = Fol.clausify (s7, [shadowFormula])
      val () = check ("variable shadowing clausifies to 2 clauses", List.length (#clauses csShadow) = 2)

      (* Free variable in formula treated as universally quantified for Skolemization *)
      val freeVarEx = Fol.FExists (vy, Fol.FAtom (Fol.Pred (rSym, [tx, ty])))
      val csFree = Fol.clausify (s7, [freeVarEx])
      val () =
        case Signature.findSymbol (#sign csFree, "$sk_0") of
          SOME sk => check ("free var captured by Skolem arity = 1",
                            Signature.arity (#sign csFree, sk) = 1)
        | NONE => check ("free var Skolem created", false)

      (* Tautology deletion: P(x) \/ ~P(x) and a = a dropped *)
      val taut1 = Fol.FForall (vx, Fol.FOr (Fol.FAtom (Fol.Pred (pSym, [tx])),
                                            Fol.FNot (Fol.FAtom (Fol.Pred (pSym, [tx])))))
      val taut2 = Fol.FAtom (Fol.Eq (ta, ta))
      val csTaut = Fol.clausify (s7, [taut1, taut2, Fol.FTrue])
      val () = check ("clausify drops tautologies and FTrue", null (#clauses csTaut))

      (* FFalse produces empty clause; prove on empty clause refutes in 1 step *)
      val csBot = Fol.clausify (s7, [Fol.FFalse])
      val () = check ("clausify FFalse produces 1 empty clause",
                      case #clauses csBot of [{literals = [], ...}] => true | _ => false)
      val () =
        case Fol.prove Fol.defaultBudget
               {mode = Fol.Superposition, order = TermOrder.defaultKbo (#sign csBot), clauses = csBot} of
          Fol.Refuted pf =>
            (check ("empty input clause refutation length = 1", Vector.length (#steps pf) = 1);
             check ("empty input clause refutation verifies", Fol.verifyRefutation (csBot, pf)))
        | _ => check ("empty input clause refutation expected", false)

      (* Empty clause set saturates immediately *)
      val () =
        check ("empty clause set returns Saturated",
               case Fol.prove Fol.defaultBudget
                      {mode = Fol.Superposition, order = TermOrder.defaultKbo s7,
                       clauses = {sign = s7, clauses = []}} of
                 Fol.Saturated _ => true
               | _ => false)

      (* HoTerm <-> Fol.formula lossless bridge *)
      val hs0 = HoTerm.fromFoSig s7
      val tyO = HoTerm.Base oSort
      val tyI = HoTerm.Base iSort
      val tyK = HoTerm.Base kSort
      val tyBin = HoTerm.mkArrow ([tyO, tyO], tyO)
      val tyQuantI = HoTerm.Arrow (HoTerm.Arrow (tyI, tyO), tyO)
      val tyQuantK = HoTerm.Arrow (HoTerm.Arrow (tyK, tyO), tyO)
      val tyEqI = HoTerm.mkArrow ([tyI, tyI], tyO)
      fun addHo (hs, nm, t) = HoTerm.addConst (hs, {name = nm, ty = t, syntax = NONE, binder = NONE})
      val (hs1, topC) = addHo (hs0, "top", tyO)
      val (hs2, botC) = addHo (hs1, "bot", tyO)
      val (hs3, notC) = addHo (hs2, "not", HoTerm.Arrow (tyO, tyO))
      val (hs4, andC) = addHo (hs3, "and", tyBin)
      val (hs5, orC) = addHo (hs4, "or", tyBin)
      val (hs6, implC) = addHo (hs5, "impl", tyBin)
      val (hs7, iffC) = addHo (hs6, "iff", tyBin)
      val (hs8, faI) = addHo (hs7, "forall_i", tyQuantI)
      val (hs9, exI) = addHo (hs8, "exists_i", tyQuantI)
      val (hs10, exK) = addHo (hs9, "exists_k", tyQuantK)
      val (hs11, eqI) = addHo (hs10, "eq_i", tyEqI)

      val enc : Fol.ho_fol_encoding = {
        hoSig = hs11,
        propSort = oSort,
        topSym = topC,
        botSym = botC,
        notSym = notC,
        andSym = andC,
        orSym = orC,
        implSym = implC,
        iffSym = iffC,
        forallSyms = [(iSort, faI)],
        existsSyms = [(iSort, exI), (kSort, exK)],
        eqSyms = [(iSort, eqI)]
      }

      val richFormula =
        Fol.FForall (vx,
          Fol.FImpl
            (Fol.FAnd (Fol.FAtom (Fol.Pred (pSym, [tx])), Fol.FNot Fol.FFalse),
             Fol.FExists (vy,
               Fol.FExists (vk,
                 Fol.FOr (Fol.FIff (Fol.FAtom (Fol.Eq (Term.App (fSym, [tx]), ty)), Fol.FTrue),
                          Fol.FAnd (Fol.FAtom (Fol.Pred (rSym, [tx, ta])),
                                    Fol.FAtom (Fol.Pred (mSym, [ty, tk]))))))))

      val hoTm = Fol.toHoTerm (enc, richFormula)
      val () = check ("toHoTerm well-typed as o", HoTerm.typeOf (hs11, hoTm) = tyO)
      val roundTrip = Fol.fromHoTerm (enc, hoTm)
      val hoTm2 = Fol.toHoTerm (enc, roundTrip)
      val () = check ("HoTerm <-> Fol.formula multi-sorted alpha-equal round-trip",
                      HoTerm.alphaEqual (hoTm, hoTm2))
      val () = check ("fromHoTerm rejects non-propSort term",
                      raisesLogicError (fn () => Fol.fromHoTerm (enc, HoTerm.fromFoTerm (hs11, ta))))
      val () = check ("toHoTerm rejects unregistered sort quantifier",
                      raisesLogicError (fn () => Fol.toHoTerm (enc, Fol.FForall (vk, Fol.FTrue))))
    in
      ()
    end

  (* ---- 2. TPTP FOF & CNF Codec ---- *)

  fun testFolTptpCodec () =
    let
      val tptpFof =
        "% Classic syllogism in TPTP FOF\n"
        ^ "/* Block comment with symbols: ! ? & | => <=> */\n"
        ^ "fof(mortal_humans, axiom, ![X]: (human(X) => mortal(X))).\n"
        ^ "fof(socrates_human, hypothesis, human(socrates)).\n"
        ^ "fof(extra_lemma, lemma, ($true & (~$false))).\n"
        ^ "fof(socrates_mortal, conjecture, mortal(socrates)).\n"

      val parsed = Fol.parseTptp tptpFof
      val () = check ("TPTP FOF parsed 3 axioms", List.length (#axioms parsed) = 3)
      val () = check ("TPTP FOF parsed conjecture", Option.isSome (#conjecture parsed))

      val goal =
        case #conjecture parsed of
          SOME (_, g) => g
        | NONE => Fol.FFalse
      val _ =
        expectRefutedVerified
          ("TPTP FOF syllogism refutation",
           Fol.defaultBudget, #sign parsed, Fol.OrderedResolution,
           TermOrder.defaultKbo (#sign parsed),
           List.map #2 (#axioms parsed), goal)

      (* Round-trip toTptp -> parseTptp *)
      val emitted = Fol.toTptp parsed
      val () = check ("toTptp emits fof conjecture", String.isSubstring ", conjecture," emitted)
      val reparsed = Fol.parseTptp emitted
      val () = check ("TPTP round-trip preserves axiom count",
                      List.length (#axioms reparsed) = List.length (#axioms parsed))
      val () = check ("TPTP round-trip preserves conjecture", Option.isSome (#conjecture reparsed))
      val goal2 = case #conjecture reparsed of SOME (_, g) => g | NONE => Fol.FFalse
      val _ =
        expectRefutedVerified
          ("TPTP round-trip refutation",
           Fol.defaultBudget, #sign reparsed, Fol.Superposition,
           TermOrder.defaultKbo (#sign reparsed),
           List.map #2 (#axioms reparsed), goal2)

      (* Extended TPTP connectives (<=, <~>, ~&, ~|), quoted words, numeric names, source annotations *)
      val tptpExt =
        "fof(1, definition, 'pred_1'(a) <= 'pred_2'(a), file('demo.p', d1)).\n"
        ^ "fof(2, theorem, ('pred_2'(a) ~| $false) & ~('pred_2'(a) <~> 'pred_2'(a))).\n"
        ^ "fof(3, conjecture, ~('pred_1'(a) ~& $true) | 'pred_2'(a)).\n"
      val parsedExt = Fol.parseTptp tptpExt
      val () = check ("TPTP extended connectives & annotations parsed",
                      List.length (#axioms parsedExt) = 2 andalso Option.isSome (#conjecture parsedExt))

      (* TPTP CNF with equality and negated_conjecture *)
      val tptpCnf =
        "cnf(left_id, axiom, mul(e, X) = X).\n"
        ^ "cnf(left_inv, axiom, mul(inv(X), X) = e).\n"
        ^ "cnf(assoc, axiom, mul(mul(X, Y), Z) = mul(X, mul(Y, Z))).\n"
        ^ "cnf(goal, negated_conjecture, mul(a, inv(a)) != e).\n"
      val parsedCnf = Fol.parseTptp tptpCnf
      val csCnf = Fol.clausify (#sign parsedCnf, List.map #2 (#axioms parsedCnf))
      val resCnf =
        Fol.prove Fol.defaultBudget
          {mode = Fol.Superposition,
           order = TermOrder.defaultKbo (#sign csCnf),
           clauses = csCnf}
      val () =
        case resCnf of
          Fol.Refuted pf => check ("TPTP CNF group right-inverse refuted & verified",
                                   Fol.verifyRefutation (csCnf, pf))
        | _ => check ("TPTP CNF group right-inverse failed", false)

      (* Malformed & bomb TPTP rejection tests *)
      val () = check ("TPTP rejects unterminated block comment",
                      raisesLogicError (fn () => Fol.parseTptp "/* unclosed"))
      val () = check ("TPTP rejects arity mismatch",
                      raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p(x) & p(x, y))."))
      val () = check ("TPTP rejects pred/func clash",
                      raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p(a) & p(a) = b)."))
      val () = check ("TPTP rejects duplicate conjecture",
                      raisesLogicError (fn () =>
                        Fol.parseTptp "fof(c1, conjecture, p). fof(c2, conjecture, p)."))
      val () = check ("TPTP rejects bad syntax",
                      raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p => )."))
      val deepParens =
        "fof(deep, axiom, "
        ^ String.concat (List.tabulate (300, fn _ => "("))
        ^ "p"
        ^ String.concat (List.tabulate (300, fn _ => ")"))
        ^ ")."
      val () = check ("TPTP rejects excessive nesting depth bomb",
                      raisesLogicError (fn () => Fol.parseTptp deepParens))
    in
      ()
    end

  (* ---- 3. Pure Binary Resolution & Ordered Resolution (Pelletier & Steamroller) ---- *)

  fun testFolResolutionPelletier () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, pSym) = addSym (s1, "P", [iSort], oSort)
      val (s3, qSym) = addSym (s2, "Q", [iSort], oSort)
      val (s4, rSym) = addSym (s3, "R", [iSort], oSort)
      val (s5, sSym) = addSym (s4, "S", [iSort], oSort)
      val (s6, fSym) = addSym (s5, "F", [iSort], oSort)
      val (s7, shavesSym) = addSym (s6, "Shaves", [iSort, iSort], oSort)
      val (s8, q2Sym) = addSym (s7, "Q2", [iSort, iSort], oSort)
      val (s9, f2Sym) = addSym (s8, "F2", [iSort, iSort], oSort)
      val (s10, p0Sym) = addSym (s9, "p0", [], oSort)
      val (s11, aSym) = addSym (s10, "a", [], iSort)
      val (s12, r2Sym) = addSym (s11, "R2", [iSort, iSort], oSort)

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val vw = Term.mkVar ("w", iSort)
      val tx = Term.Var vx
      val ty = Term.Var vy
      val tz = Term.Var vz
      val tw = Term.Var vw
      val ta = Term.mkConst aSym

      fun P t = Fol.FAtom (Fol.Pred (pSym, [t]))
      fun Q t = Fol.FAtom (Fol.Pred (qSym, [t]))
      fun R t = Fol.FAtom (Fol.Pred (rSym, [t]))
      fun S t = Fol.FAtom (Fol.Pred (sSym, [t]))
      fun F t = Fol.FAtom (Fol.Pred (fSym, [t]))
      fun Shaves (u, v) = Fol.FAtom (Fol.Pred (shavesSym, [u, v]))
      fun Q2 (u, v) = Fol.FAtom (Fol.Pred (q2Sym, [u, v]))
      fun F2 (u, v) = Fol.FAtom (Fol.Pred (f2Sym, [u, v]))
      fun R2 (u, v) = Fol.FAtom (Fol.Pred (r2Sym, [u, v]))
      val p0 = Fol.FAtom (Fol.Pred (p0Sym, []))

      val kbo = TermOrder.defaultKbo s12

      (* Pelletier 18 (Drinker's paradox): exists y. forall x. (F(y) -> F(x)) *)
      val pel18 = Fol.FExists (vy, Fol.FForall (vx, Fol.FImpl (F ty, F tx)))
      val _ = expectRefutedVerified ("Pelletier 18 (PureBinary)", Fol.defaultBudget, s12, Fol.PureBinaryResolution, kbo, [], pel18)
      val _ = expectRefutedVerified ("Pelletier 18 (Ordered)", Fol.defaultBudget, s12, Fol.OrderedResolution, kbo, [], pel18)

      (* Pelletier 21 *)
      val pel21 =
        Fol.FImpl
          (Fol.FAnd (Fol.FExists (vx, Fol.FImpl (p0, F tx)),
                     Fol.FExists (vx, Fol.FImpl (F tx, p0))),
           Fol.FExists (vx, Fol.FIff (p0, F tx)))
      val _ = expectRefutedVerified ("Pelletier 21 (PureBinary)", Fol.defaultBudget, s12, Fol.PureBinaryResolution, kbo, [], pel21)
      val _ = expectRefutedVerified ("Pelletier 21 (Ordered)", Fol.defaultBudget, s12, Fol.OrderedResolution, kbo, [], pel21)

      (* Pelletier 24 *)
      val pel24Axioms = [
        Fol.FNot (Fol.FExists (vx, Fol.FAnd (S tx, Q tx))),
        Fol.FForall (vx, Fol.FImpl (P tx, Fol.FOr (Q tx, R tx))),
        Fol.FImpl (Fol.FNot (Fol.FExists (vx, P tx)), Fol.FExists (vx, Q tx)),
        Fol.FForall (vx, Fol.FImpl (Fol.FOr (Q tx, R tx), S tx))
      ]
      val pel24Goal = Fol.FExists (vx, Fol.FAnd (P tx, R tx))
      val _ = expectRefutedVerified ("Pelletier 24 (PureBinary)", Fol.defaultBudget, s12, Fol.PureBinaryResolution, kbo, pel24Axioms, pel24Goal)
      val _ = expectRefutedVerified ("Pelletier 24 (Ordered)", Fol.defaultBudget, s12, Fol.OrderedResolution, kbo, pel24Axioms, pel24Goal)

      (* Barber Paradox *)
      val barber = Fol.FNot (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (Shaves (tx, ty), Fol.FNot (Shaves (ty, ty))))))
      val _ = expectRefutedVerified ("Barber paradox (PureBinary)", Fol.defaultBudget, s12, Fol.PureBinaryResolution, kbo, [], barber)
      val _ = expectRefutedVerified ("Barber paradox (Ordered)", Fol.defaultBudget, s12, Fol.OrderedResolution, kbo, [], barber)

      (* Pelletier 34 (Andrews's Challenge: 7 nested <->!) *)
      val lhs34 =
        Fol.FIff
          (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (P tx, P ty))),
           Fol.FIff (Fol.FExists (vx, Q tx), Fol.FForall (vy, Q ty)))
      val rhs34 =
        Fol.FIff
          (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (Q tx, Q ty))),
           Fol.FIff (Fol.FExists (vx, P tx), Fol.FForall (vy, P ty)))
      val pel34 = Fol.FIff (lhs34, rhs34)
      val _ = expectRefutedVerified ("Pelletier 34 / Andrews (Ordered)", Fol.defaultBudget, s12, Fol.OrderedResolution, kbo, [], pel34)

      (* Pelletier 38 *)
      val exChain = Fol.FExists (vz, Fol.FExists (vw, Fol.FAnd (P tz, Fol.FAnd (R2 (tx, tw), R2 (tw, tz)))))
      val exStep = Fol.FExists (vy, Fol.FAnd (P ty, R2 (tx, ty)))
      val pel38L = Fol.FForall (vx, Fol.FImpl (Fol.FAnd (P ta, Fol.FImpl (P tx, exStep)), exChain))
      val pel38R =
        Fol.FForall (vx,
          Fol.FAnd (Fol.FOr (Fol.FNot (P ta), Fol.FOr (P tx, exChain)),
                    Fol.FOr (Fol.FNot (P ta), Fol.FOr (Fol.FNot exStep, exChain))))
      val pel38 = Fol.FIff (pel38L, pel38R)
      val _ = expectRefutedVerified ("Pelletier 38 (Ordered)", Fol.defaultBudget, s12, Fol.OrderedResolution, kbo, [], pel38)

      (* Pelletier 43 (Set equality symmetry) *)
      val pel43Ax =
        Fol.FForall (vx, Fol.FForall (vy,
          Fol.FIff (Q2 (tx, ty), Fol.FForall (vz, Fol.FIff (F2 (tz, tx), F2 (tz, ty))))))
      val pel43Goal = Fol.FForall (vx, Fol.FForall (vy, Fol.FImpl (Q2 (tx, ty), Q2 (ty, tx))))
      val _ = expectRefutedVerified ("Pelletier 43 (Ordered)", Fol.defaultBudget, s12, Fol.OrderedResolution, kbo, [pel43Ax], pel43Goal)

      (* Positive factoring required: {P(x) \/ P(y), ~P(u) \/ ~P(v)} *)
      val csFac : Fol.clause_set = {
        sign = s12,
        clauses = [
          {id = 0, literals = [{positive = true, atom = Fol.Pred (pSym, [tx])},
                               {positive = true, atom = Fol.Pred (pSym, [ty])}]},
          {id = 1, literals = [{positive = false, atom = Fol.Pred (pSym, [tx])},
                               {positive = false, atom = Fol.Pred (pSym, [ty])}]}
        ]
      }
      val () =
        case Fol.prove Fol.defaultBudget {mode = Fol.PureBinaryResolution, order = kbo, clauses = csFac} of
          Fol.Refuted pf =>
            (check ("factoring proof verifies", Fol.verifyRefutation (csFac, pf));
             check ("factoring proof uses JFactor",
                    proofUsesWhy (fn Fol.JFactor _ => true | _ => false, pf)))
        | _ => check ("factoring test expected Refuted", false)

      (* Schubert's Steamroller (Pelletier 47) via TPTP FOF! *)
      val steamrollerTptp =
        "fof(a1, axiom, ![X]: (wolf(X) => animal(X))).\n"
        ^ "fof(a2, axiom, ![X]: (fox(X) => animal(X))).\n"
        ^ "fof(a3, axiom, ![X]: (bird(X) => animal(X))).\n"
        ^ "fof(a4, axiom, ![X]: (caterpillar(X) => animal(X))).\n"
        ^ "fof(a5, axiom, ![X]: (snail(X) => animal(X))).\n"
        ^ "fof(a6, axiom, ?[X]: wolf(X)).\n"
        ^ "fof(a7, axiom, ?[X]: fox(X)).\n"
        ^ "fof(a8, axiom, ?[X]: bird(X)).\n"
        ^ "fof(a9, axiom, ?[X]: caterpillar(X)).\n"
        ^ "fof(a10, axiom, ?[X]: snail(X)).\n"
        ^ "fof(a11, axiom, ?[X]: grain(X)).\n"
        ^ "fof(a12, axiom, ![X]: (grain(X) => plant(X))).\n"
        ^ "fof(a13, axiom, ![X]: (animal(X) => ((![Y]: (plant(Y) => eats(X, Y))) | (![Y]: ((animal(Y) & smaller(Y, X) & (?[Z]: (plant(Z) & eats(Y, Z)))) => eats(X, Y)))))).\n"
        ^ "fof(a14, axiom, ![X, Y]: ((caterpillar(X) & bird(Y)) => smaller(X, Y))).\n"
        ^ "fof(a15, axiom, ![X, Y]: ((snail(X) & bird(Y)) => smaller(X, Y))).\n"
        ^ "fof(a16, axiom, ![X, Y]: ((bird(X) & fox(Y)) => smaller(X, Y))).\n"
        ^ "fof(a17, axiom, ![X, Y]: ((fox(X) & wolf(Y)) => smaller(X, Y))).\n"
        ^ "fof(a18, axiom, ![X, Y]: ((wolf(X) & fox(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a19, axiom, ![X, Y]: ((wolf(X) & grain(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a20, axiom, ![X, Y]: ((bird(X) & caterpillar(Y)) => eats(X, Y))).\n"
        ^ "fof(a21, axiom, ![X, Y]: ((bird(X) & snail(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a22, axiom, ![X]: (caterpillar(X) => (?[Y]: (plant(Y) & eats(X, Y))))).\n"
        ^ "fof(a23, axiom, ![X]: (snail(X) => (?[Y]: (plant(Y) & eats(X, Y))))).\n"
        ^ "fof(goal, conjecture, ?[X, Y]: (animal(X) & animal(Y) & (?[Z]: (grain(Z) & eats(Y, Z) & eats(X, Y))))).\n"
      val sr = Fol.parseTptp steamrollerTptp
      val srGoal = case #conjecture sr of SOME (_, g) => g | NONE => Fol.FFalse
      val _ =
        expectRefutedVerified
          ("Schubert's Steamroller / Pelletier 47 (Ordered)",
           Fol.defaultBudget, #sign sr, Fol.OrderedResolution,
           TermOrder.defaultKbo (#sign sr),
           List.map #2 (#axioms sr), srGoal)

      (* Satisfiable clause set saturates cleanly *)
      val satRes =
        Fol.proveEntailment Fol.defaultBudget
          {sign = s12, mode = Fol.OrderedResolution, order = kbo,
           axioms = [P ta], goal = Q ta}
      val () =
        check ("satisfiable FOL problem returns Saturated",
               case satRes of Fol.Saturated _ => true | _ => false)
    in
      ()
    end

  (* ---- 4. Superposition: Equality, Group Theory & All Term Orders ---- *)

  fun testFolSuperpositionAndGroups () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, eSym) = addSym (s1, "e", [], iSort)
      val (s3, invSym) = addSym (s2, "inv", [iSort], iSort)
      val (s4, mulSym) = addSym (s3, "mul", [iSort, iSort], iSort)
      val (s5, fSym) = addSym (s4, "f", [iSort], iSort)
      val (s6, aSym) = addSym (s5, "a", [], iSort)
      val (s7, bSym) = addSym (s6, "b", [], iSort)
      val (s8, cSym) = addSym (s7, "c", [], iSort)
      val (s9, dSym) = addSym (s8, "d", [], iSort)
      val (s10, pSym) = addSym (s9, "P", [iSort], oSort)

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val tx = Term.Var vx
      val ty = Term.Var vy
      val tz = Term.Var vz
      val te = Term.mkConst eSym
      val ta = Term.mkConst aSym
      val tb = Term.mkConst bSym
      val tc = Term.mkConst cSym
      val td = Term.mkConst dSym
      fun inv t = Term.App (invSym, [t])
      fun mul (u, v) = Term.App (mulSym, [u, v])
      fun f t = Term.App (fSym, [t])
      fun eq (u, v) = Fol.FAtom (Fol.Eq (u, v))
      fun P t = Fol.FAtom (Fol.Pred (pSym, [t]))

      val kbo = TermOrder.defaultKbo s10
      val lpo = TermOrder.Lpo [invSym, mulSym, fSym, pSym, aSym, bSym, cSym, dSym, eSym]
      val mpo = TermOrder.Mpo [invSym, mulSym, fSym, pSym, aSym, bSym, cSym, dSym, eSym]
      val kboZeroUnary =
        TermOrder.Kbo {
          precedence = [invSym, mulSym, fSym, pSym, aSym, bSym, cSym, dSym, eSym],
          weights = {varWeight = 1, symbolWeights = [(invSym, 0)], defaultWeight = 1}
        }

      (* Reflexivity, symmetry, transitivity, congruence *)
      val _ = expectRefutedVerified ("Eq reflexivity", Fol.defaultBudget, s10, Fol.Superposition, kbo, [], Fol.FForall (vx, eq (tx, tx)))
      val _ = expectRefutedVerified ("Eq symmetry", Fol.defaultBudget, s10, Fol.Superposition, kbo, [eq (ta, tb)], eq (tb, ta))
      val _ = expectRefutedVerified ("Eq transitivity", Fol.defaultBudget, s10, Fol.Superposition, kbo, [eq (ta, tb), eq (tb, tc)], eq (ta, tc))
      val _ = expectRefutedVerified ("Eq congruence (MPO)", Fol.defaultBudget, s10, Fol.Superposition, mpo, [eq (ta, tb), P (f ta)], P (f tb))

      (* Pelletier 48 and explicit JEqFactor test *)
      val pel48 =
        Fol.FImpl
          (Fol.FAnd (Fol.FOr (eq (ta, tb), eq (tc, td)),
                     Fol.FOr (eq (ta, tc), eq (tb, td))),
           Fol.FOr (eq (ta, td), eq (tb, tc)))
      val _ = expectRefutedVerified ("Pelletier 48 (Superposition)", Fol.defaultBudget, s10, Fol.Superposition, kbo, [], pel48)

      (* Explicitly exercise JEqFactor: {a = b \/ a = c, b != c, a != b, a != c} -> UNSAT *)
      val eqFacCs : Fol.clause_set = {
        sign = s10,
        clauses = [
          {id = 0, literals = [{positive = true, atom = Fol.Eq (ta, tb)},
                               {positive = true, atom = Fol.Eq (ta, tc)}]},
          {id = 1, literals = [{positive = false, atom = Fol.Eq (tb, tc)}]},
          {id = 2, literals = [{positive = false, atom = Fol.Eq (ta, tb)}]},
          {id = 3, literals = [{positive = false, atom = Fol.Eq (ta, tc)}]}
        ]
      }
      val () =
        case Fol.prove Fol.defaultBudget {mode = Fol.Superposition, order = lpo, clauses = eqFacCs} of
          Fol.Refuted pf => check ("non-unit eq factoring refutation verifies", Fol.verifyRefutation (eqFacCs, pf))
        | _ => check ("non-unit eq factoring expected Refuted", false)

      (* Classic Group Theory left axioms *)
      val groupAxioms = [
        Fol.FForall (vx, eq (mul (te, tx), tx)),
        Fol.FForall (vx, eq (mul (inv tx, tx), te)),
        Fol.FForall (vx, Fol.FForall (vy, Fol.FForall (vz, eq (mul (mul (tx, ty), tz), mul (tx, mul (ty, tz))))))
      ]

      val pfRInvOpt =
        expectRefutedVerified ("Group right-inverse (KBO): x * inv(x) = e",
                               Fol.defaultBudget, s10, Fol.Superposition, kbo,
                               groupAxioms, Fol.FForall (vx, eq (mul (tx, inv tx), te)))
      val () =
        case pfRInvOpt of
          SOME pf =>
            (check ("Group proof uses JSuperposition",
                    proofUsesWhy (fn Fol.JSuperposition _ => true | _ => false, pf));
             check ("Group proof uses JDemodulate",
                    proofUsesWhy (fn Fol.JDemodulate _ => true | _ => false, pf));
             check ("Group proof uses JEqResolution",
                    proofUsesWhy (fn Fol.JEqResolution _ => true | _ => false, pf)))
        | NONE => ()

      val _ = expectRefutedVerified ("Group right-inverse (LPO): x * inv(x) = e",
                                     Fol.defaultBudget, s10, Fol.Superposition, lpo,
                                     groupAxioms, Fol.FForall (vx, eq (mul (tx, inv tx), te)))
      val _ = expectRefutedVerified ("Group right-inverse (KBO unary w=0): x * inv(x) = e",
                                     Fol.defaultBudget, s10, Fol.Superposition, kboZeroUnary,
                                     groupAxioms, Fol.FForall (vx, eq (mul (tx, inv tx), te)))
      val _ = expectRefutedVerified ("Group right-identity: x * e = x",
                                     Fol.defaultBudget, s10, Fol.Superposition, kbo,
                                     groupAxioms, Fol.FForall (vx, eq (mul (tx, te), tx)))
      val _ = expectRefutedVerified ("Group double-inverse: inv(inv(x)) = x",
                                     Fol.defaultBudget, s10, Fol.Superposition, kbo,
                                     groupAxioms, Fol.FForall (vx, eq (inv (inv tx), tx)))

      (* Groups of exponent 2 (x * x = e) are Abelian *)
      val exp2Axioms = groupAxioms @ [Fol.FForall (vx, eq (mul (tx, tx), te))]
      val _ = expectRefutedVerified ("Exponent-2 group is Abelian: x * y = y * x",
                                     Fol.defaultBudget, s10, Fol.Superposition, kbo,
                                     exp2Axioms, Fol.FForall (vx, Fol.FForall (vy, eq (mul (tx, ty), mul (ty, tx)))))
    in
      ()
    end

  (* ---- 5. Fol Verifier Tampering (All Justification Kinds) & Budgets ---- *)

  fun testFolTamperingAndBudgets () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, pSym) = addSym (s1, "P", [iSort], oSort)
      val (s3, fSym) = addSym (s2, "f", [iSort], iSort)
      val (s4, eSym) = addSym (s3, "e", [], iSort)
      val (s5, invSym) = addSym (s4, "inv", [iSort], iSort)
      val (s6, mulSym) = addSym (s5, "mul", [iSort, iSort], iSort)
      val (s7, aSym) = addSym (s6, "a", [], iSort)
      val (s8, bSym) = addSym (s7, "b", [], iSort)

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val tx = Term.Var vx
      val ty = Term.Var vy
      val tz = Term.Var vz
      val te = Term.mkConst eSym
      val ta = Term.mkConst aSym
      val tb = Term.mkConst bSym
      fun P t = Fol.FAtom (Fol.Pred (pSym, [t]))
      fun f t = Term.App (fSym, [t])
      fun inv t = Term.App (invSym, [t])
      fun mul (u, v) = Term.App (mulSym, [u, v])
      fun eq (u, v) = Fol.FAtom (Fol.Eq (u, v))
      val kbo = TermOrder.defaultKbo s8

      (* Valid resolution proof for tampering tests *)
      val cs = Fol.clausify (s8, [P ta, Fol.FForall (vx, Fol.FImpl (P tx, P (f tx))), Fol.FNot (P (f ta))])
      val pf =
        case Fol.prove Fol.defaultBudget {mode = Fol.OrderedResolution, order = kbo, clauses = cs} of
          Fol.Refuted p => p
        | _ => raise Signature.LogicError "expected refutation for tampering base"
      val () = check ("base resolution refutation verifies", Fol.verifyRefutation (cs, pf))

      val () = check ("reject empty proof steps",
                      not (Fol.verifyRefutation (cs, {sign = #sign pf, steps = Vector.fromList []})))

      val nSteps = Vector.length (#steps pf)
      val truncSteps = Vector.fromList (List.tabulate (nSteps - 1, fn i => Vector.sub (#steps pf, i)))
      val () = check ("reject truncated proof without empty clause",
                      not (Fol.verifyRefutation (cs, {sign = #sign pf, steps = truncSteps})))

      val fakeInputPf : Fol.refutation_proof = {
        sign = #sign cs,
        steps = Vector.fromList [{clause = {id = 0, literals = []}, why = Fol.JInput "forged"}]
      }
      val () = check ("reject forged JInput empty clause",
                      not (Fol.verifyRefutation (cs, fakeInputPf)))

      val badSubstSteps =
        Vector.map
          (fn {clause, why} =>
             case why of
               Fol.JResolution (a, la, b, lb, _) =>
                 {clause = clause, why = Fol.JResolution (a, la, b, lb, Term.emptySubst)}
             | other => {clause = clause, why = other})
          (#steps pf)
      val () = check ("reject corrupted JResolution MGU",
                      not (Fol.verifyRefutation (cs, {sign = #sign pf, steps = badSubstSteps})))

      val dupIdSteps =
        Vector.map (fn {clause, why} => {clause = {id = 0, literals = #literals clause}, why = why}) (#steps pf)
      val () = check ("reject duplicate step IDs",
                      not (Fol.verifyRefutation (cs, {sign = #sign pf, steps = dupIdSteps})))

      (* Superposition + Demodulation proof tampering *)
      val gAx = [
        Fol.FForall (vx, eq (mul (te, tx), tx)),
        Fol.FForall (vx, eq (mul (inv tx, tx), te)),
        Fol.FForall (vx, Fol.FForall (vy, Fol.FForall (vz, eq (mul (mul (tx, ty), tz), mul (tx, mul (ty, tz))))))
      ]
      val gCs = Fol.clausify (s8, gAx @ [Fol.FNot (Fol.FForall (vx, eq (mul (tx, inv tx), te)))])
      val gPf =
        case Fol.prove Fol.defaultBudget
               {mode = Fol.Superposition, order = TermOrder.defaultKbo (#sign gCs), clauses = gCs} of
          Fol.Refuted p => p
        | _ => raise Signature.LogicError "expected group refutation"
      val () = check ("base group proof verifies", Fol.verifyRefutation (gCs, gPf))

      val badSupSteps =
        Vector.map
          (fn {clause, why} =>
             case why of
               Fol.JSuperposition {fromId, fromLit, fromLtr, intoId, intoLit, pos, subst} =>
                 {clause = clause,
                  why = Fol.JSuperposition {fromId = fromId, fromLit = fromLit,
                                            fromLtr = not fromLtr, intoId = intoId,
                                            intoLit = intoLit, pos = pos, subst = subst}}
             | other => {clause = clause, why = other})
          (#steps gPf)
      val () = check ("reject flipped JSuperposition direction",
                      not (Fol.verifyRefutation (gCs, {sign = #sign gPf, steps = badSupSteps})))

      val badDemodSteps =
        Vector.map
          (fn {clause, why} =>
             case why of
               Fol.JDemodulate (a, b, _, sub) =>
                 {clause = clause, why = Fol.JDemodulate (a, b, [99], sub)}
             | other => {clause = clause, why = other})
          (#steps gPf)
      val () = check ("reject corrupted JDemodulate pos",
                      not (Fol.verifyRefutation (gCs, {sign = #sign gPf, steps = badDemodSteps})))

      (* Budget exhaustion on infinite Herbrand universe *)
      val infAxioms = [P ta, Fol.FForall (vx, Fol.FImpl (P tx, P (f tx)))]
      val tightBdg : Fol.prover_budget = {
        maxGivenClauses = 15,
        maxClauses = 100,
        maxClauseLiterals = 16,
        maxTermNodes = 1000
      }
      val infRes =
        Fol.proveEntailment tightBdg
          {sign = s8, mode = Fol.OrderedResolution, order = kbo,
           axioms = infAxioms, goal = P tb}
      val () = check ("infinite Herbrand problem stops cleanly with BudgetExhausted",
                      case infRes of Fol.BudgetExhausted _ => true | _ => false)

      val () = check ("invalid FOL budget raises LogicError",
                      raisesLogicError (fn () =>
                        Fol.prove {maxGivenClauses = 0, maxClauses = 10, maxClauseLiterals = 4, maxTermNodes = 100}
                          {mode = Fol.OrderedResolution, order = kbo, clauses = cs}))
    in
      ()
    end

  (* ---- 6. Modal Cube Across All 8 Systems (K, T, D, B, K4, S4, S5, K_n) ---- *)

  fun testModalCubeAllSystems () =
    let
      val p = Modal.MVar "p"
      val q = Modal.MVar "q"
      fun box f = Modal.MBox ("", f)
      fun dia f = Modal.MDiamond ("", f)
      fun impl (a, b) = Modal.MImpl (a, b)

      val axK = impl (box (impl (p, q)), impl (box p, box q))
      val axT = impl (box p, p)
      val axD = impl (box p, dia p)
      val axB = impl (p, box (dia p))
      val ax4 = impl (box p, box (box p))
      val ax5 = impl (dia p, box (dia p))

      (* Doc example from modal_sig.sml *)
      val () =
        check ("modal_sig.sml doc example passes",
               case Modal.decide Modal.defaultBudget (Modal.SysT, impl (box p, p)) of
                 Modal.Valid _ => true
               | _ => false)

      fun checkDecision (label : string, sys : Modal.logic_system, phi : Modal.formula, expectValid : bool) =
        case Modal.decide Modal.defaultBudget (sys, phi) of
          Modal.Valid pf =>
            (check (label ^ " expected Valid", expectValid);
             check (label ^ " proof verifies", Modal.verifyTableauProof (sys, phi, pf)))
        | Modal.Countermodel m =>
            (check (label ^ " expected Countermodel", not expectValid);
             check (label ^ " frame verifies", Modal.verifyFrame (sys, m));
             check (label ^ " countermodel verifies", Modal.verifyCountermodel (sys, phi, m)))
        | Modal.BudgetExhausted msg =>
            check (label ^ " unexpected budget exhausted: " ^ msg, false)

      (* Axiom K: valid in ALL 7 mono-modal systems *)
      val () = List.app
        (fn (nm, sys) => checkDecision ("Axiom K in " ^ nm, sys, axK, true))
        [("K", Modal.SysK), ("T", Modal.SysT), ("D", Modal.SysD), ("B", Modal.SysB),
         ("K4", Modal.SysK4), ("S4", Modal.SysS4), ("S5", Modal.SysS5)]

      (* Axiom T: valid in T, B, S4, S5; invalid in K, D, K4 *)
      val () = List.app
        (fn (nm, sys, v) => checkDecision ("Axiom T in " ^ nm, sys, axT, v))
        [("K", Modal.SysK, false), ("D", Modal.SysD, false), ("K4", Modal.SysK4, false),
         ("T", Modal.SysT, true), ("B", Modal.SysB, true), ("S4", Modal.SysS4, true), ("S5", Modal.SysS5, true)]

      (* Axiom D: valid in D, T, B, S4, S5; invalid in K, K4 *)
      val () = List.app
        (fn (nm, sys, v) => checkDecision ("Axiom D in " ^ nm, sys, axD, v))
        [("K", Modal.SysK, false), ("K4", Modal.SysK4, false),
         ("D", Modal.SysD, true), ("T", Modal.SysT, true), ("B", Modal.SysB, true),
         ("S4", Modal.SysS4, true), ("S5", Modal.SysS5, true)]

      (* Axiom B: valid in B, S5; invalid in K, T, D, K4, S4 *)
      val () = List.app
        (fn (nm, sys, v) => checkDecision ("Axiom B in " ^ nm, sys, axB, v))
        [("K", Modal.SysK, false), ("T", Modal.SysT, false), ("D", Modal.SysD, false),
         ("K4", Modal.SysK4, false), ("S4", Modal.SysS4, false),
         ("B", Modal.SysB, true), ("S5", Modal.SysS5, true)]

      (* Axiom 4: valid in K4, S4, S5; invalid in K, T, D, B *)
      val () = List.app
        (fn (nm, sys, v) => checkDecision ("Axiom 4 in " ^ nm, sys, ax4, v))
        [("K", Modal.SysK, false), ("T", Modal.SysT, false), ("D", Modal.SysD, false),
         ("B", Modal.SysB, false),
         ("K4", Modal.SysK4, true), ("S4", Modal.SysS4, true), ("S5", Modal.SysS5, true)]

      (* Axiom 5: valid in S5 only; invalid in K, T, D, B, K4, S4 *)
      val () = List.app
        (fn (nm, sys, v) => checkDecision ("Axiom 5 in " ^ nm, sys, ax5, v))
        [("K", Modal.SysK, false), ("T", Modal.SysT, false), ("D", Modal.SysD, false),
         ("B", Modal.SysB, false), ("K4", Modal.SysK4, false), ("S4", Modal.SysS4, false),
         ("S5", Modal.SysS5, true)]

      (* Deep modal laws & subtle countermodels *)
      (* Lob's axiom GL: []([]p -> p) -> []p is INVALID in K4 (reflexive transitive countermodel!) *)
      val lobGl = impl (box (impl (box p, p)), box p)
      val () = checkDecision ("Lob GL invalid in K4 (cyclic countermodel)", Modal.SysK4, lobGl, false)

      (* McKinsey axiom M: []<>p -> <>[]p is invalid in both S4 and S5 *)
      val mckinsey = impl (box (dia p), dia (box p))
      val () = checkDecision ("McKinsey M invalid in S4", Modal.SysS4, mckinsey, false)
      val () = checkDecision ("McKinsey M invalid in S5", Modal.SysS5, mckinsey, false)

      (* Kuratowski S4 reduction: []<>[]<>p <-> []<>p valid in S4, invalid in T *)
      val kuratowski = Modal.MIff (box (dia (box (dia p))), box (dia p))
      val () = checkDecision ("Kuratowski S4 reduction valid in S4", Modal.SysS4, kuratowski, true)
      val () = checkDecision ("Kuratowski S4 reduction invalid in T", Modal.SysT, kuratowski, false)

      (* S5 reduction laws *)
      val () = checkDecision ("S5 <>[]p <-> []p valid in S5", Modal.SysS5, Modal.MIff (dia (box p), box p), true)
      val () = checkDecision ("S5 []<>p <-> <>p valid in S5", Modal.SysS5, Modal.MIff (box (dia p), dia p), true)
      val () = checkDecision ("<>[]p -> p valid in B", Modal.SysB, impl (dia (box p), p), true)
      val () = checkDecision ("<>[]p -> p invalid in S4", Modal.SysS4, impl (dia (box p), p), false)
      val () = checkDecision ("Deontic ~([]p /\\ []~p) valid in D", Modal.SysD,
                              Modal.MNot (Modal.MAnd (box p, box (Modal.MNot p))), true)

      (* Multi-modal K_n *)
      val kMultiValid =
        impl (Modal.MBox ("a", impl (p, q)),
              impl (Modal.MBox ("a", p), Modal.MBox ("a", q)))
      val kMultiInvalid = impl (Modal.MBox ("a", p), Modal.MBox ("b", p))
      val kMultiDist =
        Modal.MIff (Modal.MBox ("a", Modal.MAnd (p, q)),
                    Modal.MAnd (Modal.MBox ("a", p), Modal.MBox ("a", q)))
      val kMultiNested =
        impl (Modal.MBox ("a", Modal.MBox ("b", impl (p, q))),
              impl (Modal.MBox ("a", Modal.MBox ("b", p)),
                    Modal.MBox ("a", Modal.MBox ("b", q))))
      val kMultiComm = impl (Modal.MBox ("a", Modal.MBox ("b", p)), Modal.MBox ("b", Modal.MBox ("a", p)))
      val () = checkDecision ("MultiK axiom K for agent a", Modal.SysMultiK, kMultiValid, true)
      val () = checkDecision ("MultiK [a]p -> [b]p invalid", Modal.SysMultiK, kMultiInvalid, false)
      val () = checkDecision ("MultiK [a](p/\\q) <-> [a]p/\\[a]q", Modal.SysMultiK, kMultiDist, true)
      val () = checkDecision ("MultiK nested [a][b] K valid", Modal.SysMultiK, kMultiNested, true)
      val () = checkDecision ("MultiK [a][b]p -> [b][a]p invalid", Modal.SysMultiK, kMultiComm, false)

      (* Ancestor subset blocking in K4 / S4 / S5: satisfiable infinite-loop formulas *)
      val infLoopSat = Modal.MAnd (box (dia p), box (dia (Modal.MNot p)))
      val () = checkDecision ("K4 blocking on ~( []<>p /\\ []<>~p )", Modal.SysK4, Modal.MNot infLoopSat, false)
      val () = checkDecision ("S4 blocking on ~( []<>p /\\ []<>~p )", Modal.SysS4, Modal.MNot infLoopSat, false)
      val () = checkDecision ("S5 finite model on ~( []<>p /\\ []<>~p )", Modal.SysS5, Modal.MNot infLoopSat, false)

      (* S5 theorem that fails in S4: [](<>p -> q) -> (<>p -> []q) *)
      val s5Only = impl (box (impl (dia p, q)), impl (dia p, box q))
      val () = checkDecision ("[](<>p->q) -> (<>p->[]q) valid in S5", Modal.SysS5, s5Only, true)
      val () = checkDecision ("[](<>p->q) -> (<>p->[]q) invalid in S4", Modal.SysS4, s5Only, false)

      (* decideSatisfiable checks *)
      val () =
        case Modal.decideSatisfiable Modal.defaultBudget (Modal.SysS4, infLoopSat) of
          SOME m =>
            (check ("decideSatisfiable S4 model verifies frame", Modal.verifyFrame (Modal.SysS4, m));
             check ("decideSatisfiable S4 model satisfies formula", Modal.evalKripke (m, #rootWorld m, infLoopSat)))
        | NONE => check ("decideSatisfiable S4 expected SOME", false)
      val () = check ("decideSatisfiable returns NONE on unsatisfiable []p /\\ ~p in T",
                      not (Option.isSome (Modal.decideSatisfiable Modal.defaultBudget (Modal.SysT, Modal.MAnd (box p, Modal.MNot p)))))

      (* verifyFrame negative tests *)
      val emptyM : Modal.kripke_model = {worlds = [], relations = [], valuation = [], rootWorld = 0}
      val badEdgeM : Modal.kripke_model = {worlds = [0], relations = [("", 0, 9)], valuation = [], rootWorld = 0}
      val irreflM : Modal.kripke_model = {worlds = [0, 1], relations = [("", 0, 1)], valuation = [], rootWorld = 0}
      val nonTransM : Modal.kripke_model =
        {worlds = [0, 1, 2],
         relations = [("", 0, 0), ("", 1, 1), ("", 2, 2), ("", 0, 1), ("", 1, 0), ("", 1, 2), ("", 2, 1)],
         valuation = [], rootWorld = 0}
      val () = check ("verifyFrame rejects empty worlds", not (Modal.verifyFrame (Modal.SysK, emptyM)))
      val () = check ("verifyFrame rejects dangling edge endpoint", not (Modal.verifyFrame (Modal.SysK, badEdgeM)))
      val () = check ("verifyFrame SysT rejects irreflexive", not (Modal.verifyFrame (Modal.SysT, irreflM)))
      val () = check ("verifyFrame SysD rejects dead-end world 1", not (Modal.verifyFrame (Modal.SysD, irreflM)))
      val () = check ("verifyFrame SysB accepts refl+sym non-trans", Modal.verifyFrame (Modal.SysB, nonTransM))
      val () = check ("verifyFrame SysK4 rejects non-trans", not (Modal.verifyFrame (Modal.SysK4, nonTransM)))
      val () = check ("verifyFrame SysS5 rejects non-trans", not (Modal.verifyFrame (Modal.SysS5, nonTransM)))

      (* Cross-system & fabricated tableau proof rejection *)
      val pfT = case Modal.decide Modal.defaultBudget (Modal.SysT, axT) of Modal.Valid pf => pf | _ => Modal.TClosed {world = 0, atom = "x"}
      val pfB = case Modal.decide Modal.defaultBudget (Modal.SysB, axB) of Modal.Valid pf => pf | _ => Modal.TClosed {world = 0, atom = "x"}
      val pf4 = case Modal.decide Modal.defaultBudget (Modal.SysK4, ax4) of Modal.Valid pf => pf | _ => Modal.TClosed {world = 0, atom = "x"}
      val pf5 = case Modal.decide Modal.defaultBudget (Modal.SysS5, ax5) of Modal.Valid pf => pf | _ => Modal.TClosed {world = 0, atom = "x"}
      val () = check ("SysT proof of axT rejected in SysK", not (Modal.verifyTableauProof (Modal.SysK, axT, pfT)))
      val () = check ("SysB proof of axB rejected in SysT", not (Modal.verifyTableauProof (Modal.SysT, axB, pfB)))
      val () = check ("SysK4 proof of ax4 rejected in SysK", not (Modal.verifyTableauProof (Modal.SysK, ax4, pf4)))
      val () = check ("SysS5 proof of ax5 rejected in SysS4", not (Modal.verifyTableauProof (Modal.SysS4, ax5, pf5)))
      val () = check ("forged TClosed rejected", not (Modal.verifyTableauProof (Modal.SysK, axT, Modal.TClosed {world = 0, atom = "p"})))
      val () = check ("TBlocked leaf rejected as closed proof", not (Modal.verifyTableauProof (Modal.SysS4, ax4, Modal.TBlocked {world = 1, ancestor = 0})))
    in
      ()
    end

  (* ---- 7. Modal Standard Translation vs Fol.proveEntailment Parity ---- *)

  fun testModalStandardTranslationParity () =
    let
      val p = Modal.MVar "p"
      val q = Modal.MVar "q"
      fun box f = Modal.MBox ("", f)
      fun dia f = Modal.MDiamond ("", f)
      fun impl (a, b) = Modal.MImpl (a, b)

      val axK = impl (box (impl (p, q)), impl (box p, box q))
      val axT = impl (box p, p)
      val axD = impl (box p, dia p)
      val axB = impl (p, box (dia p))
      val ax4 = impl (box p, box (box p))
      val ax5 = impl (dia p, box (dia p))
      val multiK = impl (Modal.MBox ("a", impl (p, q)), impl (Modal.MBox ("a", p), Modal.MBox ("a", q)))

      fun checkStValid (label : string, sys : Modal.logic_system, phi : Modal.formula) =
        let
          val {sign, frameAxioms, translatedGoal} = Modal.standardTranslation (sys, phi)
          val ord = TermOrder.defaultKbo sign
        in
          ignore
            (expectRefutedVerified
               ("ST->FOL " ^ label, Fol.defaultBudget, sign, Fol.OrderedResolution, ord, frameAxioms, translatedGoal))
        end

      val () = checkStValid ("K: axK", Modal.SysK, axK)
      val () = checkStValid ("T: axT", Modal.SysT, axT)
      val () = checkStValid ("D: axD", Modal.SysD, axD)
      val () = checkStValid ("B: axB", Modal.SysB, axB)
      val () = checkStValid ("K4: ax4", Modal.SysK4, ax4)
      val () = checkStValid ("S4: ax4", Modal.SysS4, ax4)
      val () = checkStValid ("S5: ax5", Modal.SysS5, ax5)
      val () = checkStValid ("S5: axB", Modal.SysS5, axB)
      val () = checkStValid ("MultiK: axK_a", Modal.SysMultiK, multiK)

      (* Invalid modal formula does NOT refute under ST->FOL *)
      val {sign = sInv, frameAxioms = axInv, translatedGoal = gInv} =
        Modal.standardTranslation (Modal.SysK, axT)
      val resInv =
        Fol.proveEntailment Fol.defaultBudget
          {sign = sInv, mode = Fol.OrderedResolution,
           order = TermOrder.defaultKbo sInv,
           axioms = axInv, goal = gInv}
      val () = check ("ST->FOL K: axT saturates (not refuted)",
                      case resInv of Fol.Saturated _ => true | _ => false)
    in
      ()
    end

  (* ---- 8. Modal Term Bridge & Budget Guards ---- *)

  fun testModalTermBridgeAndBudgets () =
    let
      val (s0, pSort) = Signature.addSort (Signature.empty, "o")
      val (s1, topS) = addSym (s0, "top", [], pSort)
      val (s2, botS) = addSym (s1, "bot", [], pSort)
      val (s3, notS) = addSym (s2, "not", [pSort], pSort)
      val (s4, andS) = addSym (s3, "and", [pSort, pSort], pSort)
      val (s5, orS) = addSym (s4, "or", [pSort, pSort], pSort)
      val (s6, implS) = addSym (s5, "impl", [pSort, pSort], pSort)
      val (s7, iffS) = addSym (s6, "iff", [pSort, pSort], pSort)
      val (s8, boxA) = addSym (s7, "box_a", [pSort], pSort)
      val (s9, diaA) = addSym (s8, "dia_a", [pSort], pSort)
      val (s10, boxB) = addSym (s9, "box_b", [pSort], pSort)

      val enc : Modal.modal_encoding = {
        sign = s10,
        propSort = pSort,
        topSym = SOME topS,
        botSym = SOME botS,
        notSym = notS,
        andSym = andS,
        orSym = orS,
        implSym = SOME implS,
        iffSym = SOME iffS,
        boxSyms = [("a", boxA), ("b", boxB)],
        diamondSyms = [("a", diaA)]
      }

      val phi =
        Modal.MImpl
          (Modal.MBox ("a", Modal.MAnd (Modal.MVar "p", Modal.MNot Modal.MBot)),
           Modal.MIff (Modal.MDiamond ("a", Modal.MOr (Modal.MVar "q", Modal.MTop)),
                       Modal.MBox ("b", Modal.MVar "p")))
      val tm = Modal.toTerm (enc, phi)
      val phi2 = Modal.fromTerm (enc, tm)
      val () = check ("Modal toTerm/fromTerm exact round-trip", phi = phi2)

      (* Missing diamond for agent "b" desugars to ~[b]~p *)
      val tmDiaB = Modal.toTerm (enc, Modal.MDiamond ("b", Modal.MVar "p"))
      val phiDiaB = Modal.fromTerm (enc, tmDiaB)
      val () = check ("Modal diamond desugars via box",
                      phiDiaB = Modal.MNot (Modal.MBox ("b", Modal.MNot (Modal.MVar "p"))))

      (* Unknown agent raises LogicError *)
      val () = check ("Modal.toTerm unknown agent raises LogicError",
                      raisesLogicError (fn () => Modal.toTerm (enc, Modal.MBox ("z", Modal.MVar "p"))))

      (* Budget guard on deep diamond chain *)
      fun diaChain 0 = Modal.MVar "p"
        | diaChain n = Modal.MDiamond ("", diaChain (n - 1))
      val chainFormula = Modal.MNot (diaChain 12)
      val () = check ("Modal tight maxWorlds returns BudgetExhausted",
                      case Modal.decide {maxWorlds = 4, maxNodes = 1000, maxDepth = 100} (Modal.SysK, chainFormula) of
                        Modal.BudgetExhausted _ => true
                      | _ => false)
      val () = check ("Modal tight maxDepth returns BudgetExhausted",
                      case Modal.decide {maxWorlds = 100, maxNodes = 1000, maxDepth = 3} (Modal.SysK, chainFormula) of
                        Modal.BudgetExhausted _ => true
                      | _ => false)
      val () = check ("Modal invalid budget raises LogicError",
                      raisesLogicError (fn () =>
                        Modal.decide {maxWorlds = 0, maxNodes = 100, maxDepth = 10} (Modal.SysK, Modal.MTop)))
    in
      ()
    end

  (* ---- 9. Audit Regressions: FOL Variable Capture, CNF Splitting, TPTP, Orders, Modal ---- *)

  fun testAuditRegressions () =
    let
      (* 9a. Fol.clausify variable-capture regression *)
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, rSym) = addSym (s1, "R", [iSort, iSort], oSort)
      val (s3, fSym) = addSym (s2, "f", [iSort], iSort)
      val (s4, bSym) = addSym (s3, "b", [iSort, iSort], iSort)
      val (s5, aSym) = addSym (s4, "a", [], iSort)
      val (s6, cSym) = addSym (s5, "c", [], iSort)

      val y0 : Term.var = {name = "y", index = 0, sort = iSort}
      val y1 : Term.var = {name = "y", index = 1, sort = iSort}
      val ty0 = Term.Var y0
      val ty1 = Term.Var y1

      (* exists y0. y0 != y1 (y1 free) MUST stay satisfiable (Saturated, NOT Refuted!) *)
      val phiExistCap = Fol.FExists (y0, Fol.FNot (Fol.FAtom (Fol.Eq (ty0, ty1))))
      val csExistCap = Fol.clausify (s6, [phiExistCap])
      val () =
        check ("clausify avoids variable capture in exists y0. y0 != y1",
               case Fol.prove Fol.defaultBudget
                      {mode = Fol.Superposition,
                       order = TermOrder.defaultKbo (#sign csExistCap),
                       clauses = csExistCap} of
                 Fol.Saturated _ => true
               | _ => false)

      (* forall y0. R(y0, y1) (y1 free) MUST keep the two arguments distinct variables *)
      val phiForallCap = Fol.FForall (y0, Fol.FAtom (Fol.Pred (rSym, [ty0, ty1])))
      val csForallCap = Fol.clausify (s6, [phiForallCap])
      val () =
        check ("clausify preserves distinctness of bound y0 and free y1 in forall y0. R(y0, y1)",
               case #clauses csForallCap of
                 [{literals = [{positive = true, atom = Fol.Pred (_, [u, v])}], ...}] =>
                   not (Term.equal (u, v))
               | _ => false)

      (* 9b. Fol.clausify distributeCnf termination & equisatisfiability on wide FOr/FAnd *)
      fun addNullaryPreds (sig0, prefix, count) =
        let
          fun loop (k, s, revSyms) =
            if k >= count then (s, List.rev revSyms)
            else
              let
                val (s', sym) = addSym (s, prefix ^ Int.toString k, [], oSort)
              in
                loop (k + 1, s', sym :: revSyms)
              end
        in
          loop (0, sig0, [])
        end
      val (sWide0, pSyms) = addNullaryPreds (s6, "wp", 80)
      val (sWide1, qWideSym) = addSym (sWide0, "wq", [], oSort)
      val qWide = Fol.FAtom (Fol.Pred (qWideSym, []))
      val pAtoms = List.map (fn sym => Fol.FAtom (Fol.Pred (sym, []))) pSyms
      val conj80 =
        case pAtoms of
          [] => Fol.FTrue
        | h :: t => List.foldl (fn (a, acc) => Fol.FAnd (acc, a)) h t
      val pFirst = List.hd pAtoms
      val csWideL = Fol.clausify (sWide1, [Fol.FOr (conj80, qWide)])
      val csWideR = Fol.clausify (sWide1, [Fol.FOr (qWide, conj80)])
      val () = check ("clausify FOr(conj80, q) terminates cleanly", not (List.null (#clauses csWideL)))
      val () = check ("clausify FOr(q, conj80) terminates cleanly", not (List.null (#clauses csWideR)))
      val _ =
        expectRefutedVerified
          ("wide FOr(conj80, q) /\\ ~q |- wp0",
           Fol.defaultBudget, sWide1, Fol.OrderedResolution,
           TermOrder.defaultKbo sWide1,
           [Fol.FOr (conj80, qWide), Fol.FNot qWide], pFirst)

      (* 8-disjunct DNF exceeding 64-clause distributivity cap (2^8 = 256 > 64) *)
      val (sDnf0, aSyms) = addNullaryPreds (s6, "da", 8)
      val (sDnf1, bSyms) = addNullaryPreds (sDnf0, "db", 8)
      val aAtoms = List.map (fn sym => Fol.FAtom (Fol.Pred (sym, []))) aSyms
      val bAtoms = List.map (fn sym => Fol.FAtom (Fol.Pred (sym, []))) bSyms
      val dnfTerms = ListPair.map (fn (a, b) => Fol.FAnd (a, b)) (aAtoms, bAtoms)
      val dnf8 =
        case dnfTerms of
          [] => Fol.FFalse
        | h :: t => List.foldl (fn (d, acc) => Fol.FOr (acc, d)) h t
      val _ =
        expectRefutedVerified
          ("8-disjunct DNF with all ~a_i refutes",
           Fol.defaultBudget, sDnf1, Fol.OrderedResolution,
           TermOrder.defaultKbo sDnf1,
           dnf8 :: List.map Fol.FNot aAtoms, Fol.FFalse)

      (* 9c. Fol.parseTptp integer LHS of equality & delimiter-stack annotations *)
      val tptpIntEq = Fol.parseTptp "cnf(c1, axiom, 0 = 0).\ncnf(c2, axiom, 1 != 2).\nfof(c3, conjecture, 0 = 0).\n"
      val () = check ("TPTP parses integer LHS of = and !=",
                      List.length (#axioms tptpIntEq) = 2 andalso Option.isSome (#conjecture tptpIntEq))
      val tptpAnnOk = Fol.parseTptp "fof(a, axiom, p, src([x, y]))."
      val () = check ("TPTP accepts balanced nested annotation", List.length (#axioms tptpAnnOk) = 1)
      val () = check ("TPTP rejects mismatched annotation delimiters ([)]",
                      raisesLogicError (fn () => Fol.parseTptp "fof(a, axiom, p, src([x, y)])."))
      val deepAnn =
        "fof(a, axiom, p, "
        ^ String.concat (List.tabulate (300, fn _ => "("))
        ^ "x"
        ^ String.concat (List.tabulate (300, fn _ => ")"))
        ^ ")."
      val () = check ("TPTP rejects deep annotation nesting bomb",
                      raisesLogicError (fn () => Fol.parseTptp deepAnn))

      (* 9d. Memoized LPO/MPO on deep binary terms & IntInf KBO weight safety *)
      val ta = Term.mkConst aSym
      val tc = Term.mkConst cSym
      fun mkBinTree (0, leaf) = leaf
        | mkBinTree (k, leaf) =
            let val sub = mkBinTree (k - 1, leaf)
            in Term.App (bSym, [sub, sub]) end
      val deepA = mkBinTree (11, ta)
      val deepC = mkBinTree (11, tc)
      val lpoDeep = TermOrder.Lpo [bSym, fSym, rSym, aSym, cSym]
      val mpoDeep = TermOrder.Mpo [bSym, fSym, rSym, aSym, cSym]
      val _ =
        expectRefutedVerified
          ("memoized LPO on depth-11 binary trees",
           Fol.defaultBudget, s6, Fol.Superposition, lpoDeep,
           [Fol.FAtom (Fol.Eq (deepA, deepC))], Fol.FAtom (Fol.Eq (deepA, deepC)))
      val _ =
        expectRefutedVerified
          ("memoized MPO on depth-11 binary trees",
           Fol.defaultBudget, s6, Fol.Superposition, mpoDeep,
           [Fol.FAtom (Fol.Eq (deepA, deepC))], Fol.FAtom (Fol.Eq (deepA, deepC)))

      val bigW = case Int.maxInt of SOME m => m div 2 | NONE => 1000000000
      val bigKbo = TermOrder.Kbo {
        precedence = [bSym, fSym, rSym, aSym, cSym],
        weights = {varWeight = 1,
                   symbolWeights = [(fSym, bigW), (aSym, bigW), (cSym, bigW)],
                   defaultWeight = bigW}
      }
      val ffa = Term.App (fSym, [Term.App (fSym, [ta])])
      val ffc = Term.App (fSym, [Term.App (fSym, [tc])])
      val _ =
        expectRefutedVerified
          ("IntInf KBO weights avoid overflow on large weights",
           Fol.defaultBudget, s6, Fol.Superposition, bigKbo,
           [Fol.FAtom (Fol.Eq (ffa, ffc)), Fol.FAtom (Fol.Eq (ffc, ta))],
           Fol.FAtom (Fol.Eq (ffa, ta)))

      (* 9e. Modal nested MIff no-blowup, toTerm budget guard, verifyTableauProof overflow safety, evalKripke dup worlds *)
      fun mkIffChain (i : int, n : int) : Modal.formula =
        if i >= n then Modal.MVar ("p" ^ Int.toString i)
        else Modal.MIff (Modal.MVar ("p" ^ Int.toString i), mkIffChain (i + 1, n))
      val iffChain30 = mkIffChain (0, 29)
      val () =
        case Modal.decide Modal.defaultBudget (Modal.SysK, iffChain30) of
          Modal.Countermodel m =>
            check ("Modal 30-deep MIff countermodel verified without 2^30 blowup",
                   Modal.verifyCountermodel (Modal.SysK, iffChain30, m))
        | _ => check ("Modal 30-deep MIff expected Countermodel", false)

      (* Modal.toTerm rejects exponential MIff expansion cleanly when iffSym = NONE *)
      val (sm0, mpSort) = Signature.addSort (Signature.empty, "o")
      val (sm1, mNot) = addSym (sm0, "not", [mpSort], mpSort)
      val (sm2, mAnd) = addSym (sm1, "and", [mpSort, mpSort], mpSort)
      val (sm3, mOr) = addSym (sm2, "or", [mpSort, mpSort], mpSort)
      val (sm4, mBox) = addSym (sm3, "box", [mpSort], mpSort)
      val minModalEnc : Modal.modal_encoding = {
        sign = sm4, propSort = mpSort,
        topSym = NONE, botSym = NONE,
        notSym = mNot, andSym = mAnd, orSym = mOr,
        implSym = NONE, iffSym = NONE,
        boxSyms = [("", mBox)], diamondSyms = []
      }
      val () = check ("Modal.toTerm enforces maxTermNodes on nested MIff without iffSym",
                      raisesLogicError (fn () => Modal.toTerm (minModalEnc, mkIffChain (0, 24))))

      (* Modal.verifyTableauProof returns false cleanly on huge label ints and wNew = Int.maxInt *)
      val maxW = Option.getOpt (Int.maxInt, 1000000000)
      val () = check ("verifyTableauProof handles huge integer rule label without Overflow",
                      not (Modal.verifyTableauProof
                             (Modal.SysK, Modal.MTop,
                              Modal.TAlpha ("and:99999999999999999999999999999999:0",
                                            Modal.TClosed {world = 0, atom = "p"}))))
      val () = check ("verifyTableauProof handles dia wNew = Int.maxInt without Overflow",
                      not (Modal.verifyTableauProof
                             (Modal.SysK, Modal.MBox ("", Modal.MVar "p"),
                              Modal.TAlpha ("dia:0:" ^ Int.toString maxW ^ ":1",
                                            Modal.TClosed {world = 0, atom = "p"}))))

      (* Modal.evalKripke unions duplicate world entries in valuation *)
      val dupValModel : Modal.kripke_model = {
        worlds = [0],
        relations = [],
        valuation = [(0, ["p"]), (0, ["q"])],
        rootWorld = 0
      }
      val () = check ("evalKripke merges duplicate world valuation entries",
                      Modal.evalKripke (dupValModel, 0, Modal.MAnd (Modal.MVar "p", Modal.MVar "q")))
    in
      ()
    end

  val tests =
    Test.describe "logic/fol_modal"
      [Test.it "fol-clausify-and-ho-bridge" testFolClausifyAndHoBridge,
       Test.it "fol-tptp-codec" testFolTptpCodec,
       Test.it "fol-resolution-and-pelletier" testFolResolutionPelletier,
       Test.it "fol-superposition-and-group-theory" testFolSuperpositionAndGroups,
       Test.it "fol-verifier-tampering-and-budgets" testFolTamperingAndBudgets,
       Test.it "modal-cube-all-8-systems" testModalCubeAllSystems,
       Test.it "modal-standard-translation-parity" testModalStandardTranslationParity,
       Test.it "modal-term-bridge-and-budgets" testModalTermBridgeAndBudgets,
       Test.it "audit-regressions" testAuditRegressions]
end

structure LogicFolModalTestsMain =
  Main (struct val name = "logic/fol_modal" val tests = LogicFolModalTests.tests end)
val () = LogicFolModalTestsMain.main ()
