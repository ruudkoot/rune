(* libraries: test/unit unicode pretty random digest bdd logic rational math/algebra math/nt math/realinf math/poly *)
(* Milestone M14 property-based test suite: deterministic Random.gen-seeded
   QuickCheck laws across Mixfix, Unify, TermOrder, Sat, Modal, Fol,
   Groebner, and UniversalAlgebra (docs/plans/lib/logic.md, M14). *)

structure LogicPropsGF17 = MathPrimeFieldFn (val modulus = IntInf.fromInt 17)
structure LogicPropsG17 = GroebnerFn (structure F = LogicPropsGF17)

structure LogicPropsTests =
struct
  val check = Expect.that

  fun randInt (lo : int, hi : int) (g : Random.gen) : int * Random.gen =
    Random.int (lo, hi) g

  fun randBool (g : Random.gen) : bool * Random.gen =
    Random.bool g

  fun pickFrom (xs : 'a list) (g : Random.gen) : 'a * Random.gen =
    let
      val n = List.length xs
      val (i, g1) = randInt (0, n - 1) g
    in
      (List.nth (xs, i), g1)
    end

  fun runTrials (n : int, g0 : Random.gen, f : int * Random.gen -> bool * Random.gen) : bool =
    let
      fun go (i, g) =
        if i >= n then true
        else
          let
            val (ok, g1) = f (i, g)
          in
            ok andalso go (i + 1, g1)
          end
    in
      go (0, g0)
    end

  fun addSym (s, name, argSorts, resultSort, props, syntax) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = props, syntax = syntax})

  (* ---- Shared Random First-Order Term Generator ---- *)

  fun mkTermFixture () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, aSym) = addSym (s, "a", [], iSort, [], NONE)
      val (s, bSym) = addSym (s, "b", [], iSort, [], NONE)
      val (s, gSym) = addSym (s, "g", [iSort], iSort, [], NONE)
      val (s, fSym) = addSym (s, "f", [iSort, iSort], iSort, [], NONE)
      val (s, hSym) = addSym (s, "h", [iSort, iSort, iSort], iSort, [], NONE)
      val vars = [
        Term.mkVar ("v0", iSort),
        Term.mkVar ("v1", iSort),
        Term.mkVar ("v2", iSort),
        Term.mkVar ("v3", iSort),
        Term.mkVar ("v4", iSort)
      ]
    in
      {sign = s, sort = iSort, a = aSym, b = bSym, g = gSym, f = fSym, h = hSym, vars = vars}
    end

  fun genFoTerm (fix : {sign : Signature.t, sort : Signature.sort_id,
                        a : Signature.symbol_id, b : Signature.symbol_id,
                        g : Signature.symbol_id, f : Signature.symbol_id,
                        h : Signature.symbol_id, vars : Term.var list},
                 maxDepth : int,
                 numVars : int)
                (gen : Random.gen) : Term.t * Random.gen =
    let
      val activeVars = List.take (#vars fix, numVars)
      fun go (d, r) =
        if d <= 0 then
          let
            val (k, r1) = randInt (0, 2) r
          in
            if k = 0 then (Term.mkConst (#a fix), r1)
            else if k = 1 then (Term.mkConst (#b fix), r1)
            else
              let val (v, r2) = pickFrom activeVars r1
              in (Term.Var v, r2) end
          end
        else
          let
            val (k, r1) = randInt (0, 6) r
          in
            if k = 0 then (Term.mkConst (#a fix), r1)
            else if k = 1 then (Term.mkConst (#b fix), r1)
            else if k <= 3 then
              let val (v, r2) = pickFrom activeVars r1
              in (Term.Var v, r2) end
            else if k = 4 then
              let val (t1, r2) = go (d - 1, r1)
              in (Term.App (#g fix, [t1]), r2) end
            else if k = 5 then
              let
                val (t1, r2) = go (d - 1, r1)
                val (t2, r3) = go (d - 1, r2)
              in
                (Term.App (#f fix, [t1, t2]), r3)
              end
            else
              let
                val (t1, r2) = go (d - 1, r1)
                val (t2, r3) = go (d - 1, r2)
                val (t3, r4) = go (d - 1, r3)
              in
                (Term.App (#h fix, [t1, t2, t3]), r4)
              end
          end
    in
      go (maxDepth, gen)
    end

  fun genSubst (fix, maxDepth : int, numVars : int) (gen : Random.gen) : Term.subst * Random.gen =
    let
      val activeVars = List.take (#vars fix, numVars)
      fun go ([], sub, r) = (sub, r)
        | go (v :: vs, sub, r) =
            let
              val (doBind, r1) = randBool r
            in
              if not doBind then go (vs, sub, r1)
              else
                let val (tm, r2) = genFoTerm (fix, maxDepth, numVars) r1
                in go (vs, Term.extendSubst (sub, v, tm), r2) end
            end
    in
      go (activeVars, Term.emptySubst, gen)
    end

  (* ---- 1. Mixfix Print-Parse Round-Trips (ASCII & Unicode) ---- *)

  fun genSigTerm (s : Signature.t, sortId : Signature.sort_id, maxDepth : int)
                 (gen : Random.gen) : Term.t * Random.gen =
    let
      val allSyms = Signature.symbols s
      val consts =
        List.filter
          (fn sym =>
             let val info = Signature.symbolInfo (s, sym)
             in #resultSort info = sortId andalso List.null (#argSorts info) end)
          allSyms
      val funcs =
        List.filter
          (fn sym =>
             let val info = Signature.symbolInfo (s, sym)
             in #resultSort info = sortId
                andalso not (List.null (#argSorts info))
                andalso List.all (fn a => a = sortId) (#argSorts info)
             end)
          allSyms
      val varPool = [
        Term.mkVar ("v0", sortId),
        Term.mkVar ("v1", sortId),
        Term.mkVar ("v2", sortId),
        Term.mkVar ("v3", sortId)
      ]
      fun go (d, r) =
        if d <= 0 orelse List.null funcs then
          let
            val (pickConst, r1) = randBool r
          in
            if pickConst andalso not (List.null consts) then
              let val (c, r2) = pickFrom consts r1
              in (Term.mkConst c, r2) end
            else
              let val (v, r2) = pickFrom varPool r1
              in (Term.Var v, r2) end
          end
        else
          let
            val (k, r1) = randInt (0, 4) r
          in
            if k = 0 andalso not (List.null consts) then
              let val (c, r2) = pickFrom consts r1
              in (Term.mkConst c, r2) end
            else if k = 1 then
              let val (v, r2) = pickFrom varPool r1
              in (Term.Var v, r2) end
            else
              let
                val (sym, r2) = pickFrom funcs r1
                val ar = Signature.arity (s, sym)
                fun genArgs (0, acc, r0) = (List.rev acc, r0)
                  | genArgs (m, acc, r0) =
                      let val (a, rNext) = go (d - 1, r0)
                      in genArgs (m - 1, a :: acc, rNext) end
                val (args, r3) = genArgs (ar, [], r2)
              in
                (Term.App (sym, args), r3)
              end
          end
    in
      go (maxDepth, gen)
    end

  fun testMixfixRoundTripLaws () =
    let
      val asciiOpts : Mixfix.print_options = {mode = Mixfix.AsciiMode, width = 100, showTypes = false}
      val unicodeOpts : Mixfix.print_options = {mode = Mixfix.UnicodeMode, width = 100, showTypes = false}

      (* Custom mixfix signature: outfix | _ |, indexing _ [ _ ], prefix !, postfix ?, infix + * *)
      val (sc, cSort) = Signature.addSort (Signature.empty, "e")
      val (sc, _) = addSym (sc, "zero", [], cSort, [], NONE)
      val (sc, _) = addSym (sc, "abs", [cSort], cSort, [], SOME (Signature.outfixSpec ("|", "|")))
      val (sc, _) = addSym (sc, "idx", [cSort, cSort], cSort, [],
        SOME {
          parts = [Signature.Hole, Signature.Token "[", Signature.Hole, Signature.Token "]"],
          precedence = 85, assoc = Signature.AssocLeft, unicodeTokens = NONE
        })
      val (sc, _) = addSym (sc, "neg", [cSort], cSort, [], SOME (Signature.prefixSpec ("-", 70)))
      val (sc, _) = addSym (sc, "fact", [cSort], cSort, [], SOME (Signature.postfixSpec ("!", 80)))
      val (sc, _) = addSym (sc, "plus", [cSort, cSort], cSort, [],
        SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (sc, _) = addSym (sc, "times", [cSort, cSort], cSort, [],
        SOME (Signature.withUnicode (Signature.infixSpec ("*", 60, Signature.AssocLeft), [Utf8.encode 0x00D7])))

      val sigs : (string * Signature.t * string) list = [
        ("propFull", #sign Theories.propFull, "o"),
        ("group", #sign Theories.group, "g"),
        ("ring", #sign Theories.ring, "r"),
        ("modalMono", #sign Theories.modalMono, "o"),
        ("customMixfix", sc, "e")
      ]

      fun checkSig (label : string, s : Signature.t, sortNm : string, seed : Word64.word) =
        let
          val sortId = Signature.requireSort (s, sortNm)
          val parseOpts : Mixfix.parse_options = {
            maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
            defaultSort = SOME sortId, varEnv = []
          }
          val okTerms =
            runTrials (25, Random.fromSeed seed, fn (_, g) =>
              let
                val (tm, g1) = genSigTerm (s, sortId, 3) g
                val sAscii = Mixfix.printTerm asciiOpts (s, tm)
                val sUni = Mixfix.printTerm unicodeOpts (s, tm)
                val okA =
                  case Mixfix.parseTerm parseOpts (s, sAscii) of
                    Mixfix.Parsed tmA => Term.equal (tm, tmA)
                  | Mixfix.ParseFailed _ => false
                val okU =
                  case Mixfix.parseTerm parseOpts (s, sUni) of
                    Mixfix.Parsed tmU => Term.equal (tm, tmU)
                  | Mixfix.ParseFailed _ => false
              in
                (okA andalso okU, g1)
              end)
          val okEqs =
            runTrials (10, Random.fromSeed (Word64.+ (seed, 0w777)), fn (_, g) =>
              let
                val (l, g1) = genSigTerm (s, sortId, 2) g
                val (r, g2) = genSigTerm (s, sortId, 2) g1
                val sEqA = Mixfix.printEquation asciiOpts (s, (l, r))
                val sEqU = Mixfix.printEquation unicodeOpts (s, (l, r))
                val okA =
                  case Mixfix.parseEquation parseOpts (s, sEqA) of
                    Mixfix.Parsed (lA, rA) => Term.equal (l, lA) andalso Term.equal (r, rA)
                  | Mixfix.ParseFailed _ => false
                val okU =
                  case Mixfix.parseEquation parseOpts (s, sEqU) of
                    Mixfix.Parsed (lU, rU) => Term.equal (l, lU) andalso Term.equal (r, rU)
                  | Mixfix.ParseFailed _ => false
              in
                (okA andalso okU, g2)
              end)
        in
          check ("mixfix ASCII+Unicode term round-trip (" ^ label ^ ", 25 trials)", okTerms);
          check ("mixfix ASCII+Unicode equation round-trip (" ^ label ^ ", 10 trials)", okEqs)
        end
    in
      List.app
        (fn ((lbl, s, sn), idx) => checkSig (lbl, s, sn, Word64.fromInt (1001 + idx * 97)))
        (ListPair.zip (sigs, [0, 1, 2, 3, 4]))
    end

  (* ---- 2. Syntactic Unification: Soundness, Idempotence, MGU Subsumption ---- *)

  fun testSyntacticUnifyLaws () =
    let
      val fix = mkTermFixture ()
      val s = #sign fix
      val iSort = #sort fix
      (* Tuple symbol for simultaneous matching of variable vectors in MGU subsumption check *)
      val (sExt, pair5) =
        addSym (s, "tup5", [iSort, iSort, iSort, iSort, iSort], iSort, [], NONE)
      val allVarTerms = List.map Term.Var (#vars fix)
      fun packVars (sub : Term.subst) : Term.t =
        Term.App (pair5, List.map (fn vt => Term.applySubst (sub, vt)) allVarTerms)

      val unifCount = ref 0
      val nonUnifCount = ref 0

      val ok =
        runTrials (80, Random.fromSeed 0w202601, fn (idx, g) =>
          let
            (* Mix arbitrary pairs and guaranteed-unifiable pairs *)
            val (t1, t2, knownUnifierOpt, gOut) =
              if idx mod 2 = 0 then
                let
                  val (u, g1) = genFoTerm (fix, 3, 4) g
                  val (v, g2) = genFoTerm (fix, 3, 4) g1
                in
                  (u, v, NONE, g2)
                end
              else
                let
                  val (base, g1) = genFoTerm (fix, 2, 3) g
                  val (rho1, g2) = genSubst (fix, 1, 4) g1
                  val (rho2, g3) = genSubst (fix, 1, 4) g2
                  (* Build two terms that share a common unifier tau = rho2 o rho1 *)
                  val tau = Term.composeSubst (rho2, rho1)
                  val (l, g4) = genFoTerm (fix, 2, 4) g3
                  val lhs = Term.App (#f fix, [base, l])
                  val rhs = Term.App (#f fix, [Term.applySubst (tau, base), Term.applySubst (tau, l)])
                  (* Rename RHS variables to fresh disjoint vars only via tau? Simpler:
                     apply tau to both sides of a small pair with shared base! *)
                  val _ = (lhs, rhs)
                  (* Guaranteed unifier tau: u = s1, v = apply(tau, s1) where dom(tau) disjoint from range(tau)
                     actually simplest: take random tau on v0..v2 -> terms over v3..v4, so tau is idempotent! *)
                  val (subL, g5) = genFoTerm (fix, 1, 2) g4
                  val (subR, g6) = genFoTerm (fix, 1, 2) g5
                  val v0 = List.nth (#vars fix, 0)
                  val v1 = List.nth (#vars fix, 1)
                  val v2 = List.nth (#vars fix, 2)
                  val v3 = List.nth (#vars fix, 3)
                  val v4 = List.nth (#vars fix, 4)
                  val tauSafe =
                    Term.substFromList [
                      (v0, Term.App (#g fix, [Term.Var v3])),
                      (v1, Term.App (#f fix, [Term.Var v4, Term.mkConst (#a fix)])),
                      (v2, Term.Var v3)
                    ]
                  val u = Term.App (#f fix, [Term.Var v0, Term.App (#f fix, [Term.Var v1, subL])])
                  val v = Term.App (#f fix, [Term.App (#g fix, [Term.Var v2]),
                                             Term.App (#f fix, [Term.App (#f fix, [Term.Var v4, Term.mkConst (#a fix)]),
                                                                Term.applySubst (tauSafe, subL)])])
                  val _ = subR
                in
                  (u, v, SOME tauSafe, g6)
                end
          in
            case Unify.unify (s, t1, t2) of
              NONE =>
                let
                  val () = nonUnifCount := !nonUnifCount + 1
                  (* Must not have a known unifier, and 8 random substitutions must not unify it *)
                  val noKnown = not (Option.isSome knownUnifierOpt)
                  fun checkNoRand (0, r) = (true, r)
                    | checkNoRand (k, r) =
                        let
                          val (rho, r1) = genSubst (fix, 1, 4) r
                          val okR = not (Term.equal (Term.applySubst (rho, t1), Term.applySubst (rho, t2)))
                          val (restOk, r2) = checkNoRand (k - 1, r1)
                        in
                          (okR andalso restOk, r2)
                        end
                  val (noRandOk, gFinal) = checkNoRand (8, gOut)
                in
                  (noKnown andalso noRandOk, gFinal)
                end
            | SOME sigma =>
                let
                  val () = unifCount := !unifCount + 1
                  (* 1. Soundness *)
                  val sound =
                    Term.equal (Term.applySubst (sigma, t1), Term.applySubst (sigma, t2))
                    andalso Unify.verifySyntacticUnifier (s, [(t1, t2)], sigma)
                  (* 2. Idempotence: sigma o sigma = sigma *)
                  val idemp =
                    List.all
                      (fn (_, rhs) => Term.equal (Term.applySubst (sigma, rhs), rhs))
                      (Term.substToList sigma)
                    andalso Term.equal (Term.applySubst (sigma, Term.applySubst (sigma, t1)),
                                        Term.applySubst (sigma, t1))
                  (* 3. MGU subsumption: any unifier tau factors through sigma *)
                  val (rhoRand, gFinal) = genSubst (fix, 1, 5) gOut
                  val tau1 = Term.composeSubst (rhoRand, sigma)
                  val subsume1 =
                    Option.isSome (Unify.matchTerm (sExt, packVars sigma, packVars tau1))
                  val subsumeKnown =
                    case knownUnifierOpt of
                      NONE => true
                    | SOME tau =>
                        if Term.equal (Term.applySubst (tau, t1), Term.applySubst (tau, t2)) then
                          Option.isSome (Unify.matchTerm (sExt, packVars sigma, packVars tau))
                        else true
                in
                  (sound andalso idemp andalso subsume1 andalso subsumeKnown, gFinal)
                end
          end)
    in
      check ("syntactic unify soundness/idempotence/MGU subsumption (80 trials)", ok);
      check ("syntactic unify exercised both unifiable and non-unifiable pairs",
             !unifCount >= 40 andalso !nonUnifCount >= 10)
    end

  (* ---- 3. Plotkin Anti-Unification: LGG Subsumption & Specificity ---- *)

  fun testAntiUnifyLaws () =
    let
      val fix = mkTermFixture ()
      val s = #sign fix

      val ok =
        runTrials (60, Random.fromSeed 0w202602, fn (_, g) =>
          let
            val (template, g1) = genFoTerm (fix, 2, 3) g
            val (rho1, g2) = genSubst (fix, 2, 4) g1
            val (rho2, g3) = genSubst (fix, 2, 4) g2
            val t1 = Term.applySubst (rho1, template)
            val t2 = Term.applySubst (rho2, template)
            val (lgg, sub1, sub2) = Unify.antiUnify (s, t1, t2)
            (* Subsumption: sub1(lgg) = t1 and sub2(lgg) = t2 *)
            val okSub =
              Term.equal (Term.applySubst (sub1, lgg), t1)
              andalso Term.equal (Term.applySubst (sub2, lgg), t2)
              andalso Option.isSome (Unify.matchTerm (s, lgg, t1))
              andalso Option.isSome (Unify.matchTerm (s, lgg, t2))
            (* Specificity (universal property): any common generalization template <= lgg *)
            val okSpec = Option.isSome (Unify.matchTerm (s, template, lgg))
            (* Symmetry up to variable renaming *)
            val (lggRev, _, _) = Unify.antiUnify (s, t2, t1)
            val okSym = Term.variant (lgg, lggRev)
            (* Idempotence: antiUnify(t, t) is a variant of t *)
            val (lggSelf, _, _) = Unify.antiUnify (s, t1, t1)
            val okSelf = Term.variant (lggSelf, t1)
          in
            (okSub andalso okSpec andalso okSym andalso okSelf, g3)
          end)
    in
      check ("Plotkin antiUnify subsumption, specificity, symmetry, idempotence (60 trials)", ok)
    end

  (* ---- 4. TermOrder: LPO, KBO, MPO Laws ---- *)

  fun testTermOrderLaws () =
    let
      val fix = mkTermFixture ()
      val s = #sign fix
      val prec = [#g fix, #h fix, #f fix, #a fix, #b fix]
      val orders : (string * TermOrder.order_spec) list = [
        ("LPO", TermOrder.Lpo prec),
        ("KBO-unit", TermOrder.Kbo {
          precedence = prec,
          weights = {varWeight = 1, symbolWeights = [], defaultWeight = 1}
        }),
        ("KBO-w0", TermOrder.Kbo {
          precedence = prec,
          weights = {varWeight = 1, symbolWeights = [(#g fix, 0)], defaultWeight = 1}
        }),
        ("MPO", TermOrder.Mpo prec)
      ]

      fun checkOrder (label : string, ord : TermOrder.order_spec, seed : Word64.word) =
        let
          val () = TermOrder.validateOrder (s, ord)
          val transWitnesses = ref 0
          val stabWitnesses = ref 0
          val ok =
            runTrials (50, Random.fromSeed seed, fn (_, g) =>
              let
                val (t1, g1) = genFoTerm (fix, 3, 3) g
                val (t2, g2) = genFoTerm (fix, 3, 3) g1
                val (t3, g3) = genFoTerm (fix, 3, 3) g2
                val (sub, g4) = genSubst (fix, 1, 3) g3
                (* 1. Irreflexivity *)
                val okIrref =
                  TermOrder.compare (s, ord, t1, t1) = TermOrder.Equal
                  andalso not (TermOrder.greater (s, ord, t1, t1))
                (* 2. Antisymmetry / duality *)
                val r12 = TermOrder.compare (s, ord, t1, t2)
                val r21 = TermOrder.compare (s, ord, t2, t1)
                val okDual =
                  case (r12, r21) of
                    (TermOrder.Greater, TermOrder.Less) => true
                  | (TermOrder.Less, TermOrder.Greater) => true
                  | (TermOrder.Equal, TermOrder.Equal) => Term.equal (t1, t2)
                  | (TermOrder.Incomparable, TermOrder.Incomparable) => true
                  | _ => false
                (* 3. Transitivity *)
                val okTrans =
                  if TermOrder.greater (s, ord, t1, t2) andalso TermOrder.greater (s, ord, t2, t3) then
                    (transWitnesses := !transWitnesses + 1;
                     TermOrder.greater (s, ord, t1, t3))
                  else true
                (* 4. Stability under substitution + Monotonicity (context closure) *)
                val okStabMono =
                  if TermOrder.greater (s, ord, t1, t2) then
                    (stabWitnesses := !stabWitnesses + 1;
                     TermOrder.greater (s, ord, Term.applySubst (sub, t1), Term.applySubst (sub, t2))
                     andalso TermOrder.greater (s, ord, Term.App (#g fix, [t1]), Term.App (#g fix, [t2]))
                     andalso TermOrder.greater (s, ord, Term.App (#f fix, [t1, t3]), Term.App (#f fix, [t2, t3]))
                     andalso TermOrder.greater (s, ord, Term.App (#f fix, [t3, t1]), Term.App (#f fix, [t3, t2])))
                  else true
                (* 5. Subterm property for every strict subterm position *)
                val strictPos = List.filter (fn p => not (List.null p)) (Term.positions t1)
                val okSubterm =
                  List.all
                    (fn p => TermOrder.greater (s, ord, t1, Term.subtermAt (t1, p)))
                    strictPos
              in
                (okIrref andalso okDual andalso okTrans andalso okStabMono andalso okSubterm, g4)
              end)
        in
          check ("TermOrder " ^ label ^ " irreflexive/antisym/trans/stable/monotone/subterm (50 trials)", ok);
          check ("TermOrder " ^ label ^ " exercised stability checks", !stabWitnesses >= 5)
        end
    in
      List.app
        (fn ((lbl, ord), idx) => checkOrder (lbl, ord, Word64.fromInt (2001 + idx * 131)))
        (ListPair.zip (orders, [0, 1, 2, 3]))
    end

  (* ---- 5. DPLL == CDCL (+RUP) == ROBDD == GF(2)-Groebner SAT Equivalence ---- *)

  fun cnfToBdd (mgr : Bdd.manager, {numVars = _, clauses} : Sat.cnf) : Bdd.node =
    let
      val n = Vector.length clauses
      fun litNode l =
        if l > 0 then Bdd.var (mgr, l)
        else Bdd.neg (mgr, Bdd.var (mgr, ~l))
      fun clNode cl =
        let
          val m = Vector.length cl
          fun go (j, acc) =
            if j >= m then acc
            else go (j + 1, Bdd.disj (mgr, acc, litNode (Vector.sub (cl, j))))
        in
          go (0, Bdd.zero mgr)
        end
      fun all (i, acc) =
        if i >= n then acc
        else all (i + 1, Bdd.conj (mgr, acc, clNode (Vector.sub (clauses, i))))
    in
      all (0, Bdd.one mgr)
    end

  (* Encode CNF satisfiability into GF(2)[x1..xn] ideal:
     field polynomials x_i^2 + x_i = 0, plus for each clause (l1 \/ ... \/ lk):
     clause is falsified iff prod_j (1 + val(lj)) = 1, so asserting clause = 1
     is equivalent to prod_j (1 + val(lj)) = 0!
     Specifically: positive lit +v -> (1 + x_v); negative lit ~v -> x_v. *)
  fun cnfSatViaGf2 (cnf : Sat.cnf) : bool * bool =
    let
      val nv = #numVars cnf
      val r : Gf2Groebner.ring = {
        spec = {vars = Vector.tabulate (nv, fn i => "x" ^ Int.toString (i + 1))},
        order = Gf2Groebner.GrevLex
      }
      val oneP = Gf2Groebner.one r
      fun gf2Var i =
        Gf2Groebner.fromTerms (r, [(MathAlg.Gf2Field.one, Vector.tabulate (nv, fn k => if k = i then 1 else 0))])
      val fieldPolys =
        List.tabulate (nv, fn i =>
          let val xi = gf2Var i
          in Gf2Groebner.add (Gf2Groebner.mul (xi, xi), xi) end)
      fun litFalsePoly (l : Sat.lit) : Gf2Groebner.poly =
        if l > 0 then Gf2Groebner.add (gf2Var (l - 1), oneP)
        else gf2Var ((~l) - 1)
      fun clausePoly (cl : Sat.clause) : Gf2Groebner.poly =
        Vector.foldl (fn (l, acc) => Gf2Groebner.mul (acc, litFalsePoly l)) oneP cl
      val clausePolys =
        List.tabulate (Vector.length (#clauses cnf), fn i => clausePoly (Vector.sub (#clauses cnf, i)))
      val gens = fieldPolys @ clausePolys
    in
      case Gf2Groebner.groebnerWith Gf2Groebner.defaultBudget (r, gens) of
        Gf2Groebner.BudgetExhausted _ => (false, false)
      | Gf2Groebner.ReducedBasis {basis, ...} =>
          let
            val isUnsat =
              case basis of
                [b] => Gf2Groebner.toTerms b = Gf2Groebner.toTerms oneP
              | _ => false
            val certOk =
              if isUnsat then
                let val cert = Gf2Groebner.divMod (oneP, basis)
                in
                  Gf2Groebner.isMember (basis, oneP)
                  andalso Gf2Groebner.verifyCofactor cert
                  andalso Gf2Groebner.isZero (#remainder cert)
                end
              else true
          in
            (not isUnsat, certOk)
          end
    end

  fun testSatFourWayEquivalence () =
    let
      val pfSign = #sign Theories.propFull
      val pfEnc = #encoding Theories.propFull
      val oSort = #propSort pfEnc
      val satCount = ref 0
      val unsatCount = ref 0

      (* 1. Random 3-SAT CNFs over 4 variables: DPLL == CDCL+RUP == ROBDD == GF(2)-Groebner *)
      val okCnf =
        runTrials (30, Random.fromSeed 0w202603, fn (idx, g) =>
          let
            val nv = 4
            val nc = 6 + (idx mod 16)
            fun genLit r =
              let
                val (v, r1) = randInt (1, nv) r
                val (pos, r2) = randBool r1
              in
                (if pos then v else ~v, r2)
              end
            fun genClause r =
              let
                val (l1, r1) = genLit r
                val (l2, r2) = genLit r1
                val (l3, r3) = genLit r2
              in
                (Vector.fromList [l1, l2, l3], r3)
              end
            fun genClauses (0, acc, r) = (Vector.fromList acc, r)
              | genClauses (k, acc, r) =
                  let val (cl, r1) = genClause r
                  in genClauses (k - 1, cl :: acc, r1) end
            val (cls, g1) = genClauses (nc, [], g)
            val cnf : Sat.cnf = {numVars = nv, clauses = cls}

            val (dpllSat, dpllOk) =
              case Sat.solveDpll Sat.defaultBudget cnf of
                Sat.DpllSat m => (true, Sat.verifyModel (cnf, m))
              | Sat.DpllUnsat pf => (false, Sat.verifyDpllProof (cnf, pf))
              | Sat.DpllUnknown _ => (false, false)

            val (cdclSat, cdclOk) =
              case Sat.solveCdcl Sat.defaultBudget cnf of
                Sat.CdclSat m => (true, Sat.verifyModel (cnf, m))
              | Sat.CdclUnsat pf => (false, Sat.verifyRupProof (cnf, pf))
              | Sat.CdclUnknown _ => (false, false)

            val mgr = Bdd.createWithLimit {maxNodes = 4096}
            val bdd = cnfToBdd (mgr, cnf)
            val cnt = Bdd.satCount (mgr, List.tabulate (nv, fn i => i + 1), bdd)
            val bddSat = IntInf.> (cnt, IntInf.fromInt 0)
            val bddOk =
              case Bdd.satOne (mgr, bdd) of
                SOME _ => bddSat
              | NONE => not bddSat

            val (gf2Sat, gf2Ok) = cnfSatViaGf2 cnf
            val () = if cdclSat then satCount := !satCount + 1 else unsatCount := !unsatCount + 1
          in
            (dpllOk andalso cdclOk andalso bddOk andalso gf2Ok
             andalso dpllSat = cdclSat andalso cdclSat = bddSat andalso bddSat = gf2Sat,
             g1)
          end)

      (* 2. Random propositional Term.t formulas via Tseitin vs ROBDD *)
      val okPropTerms =
        runTrials (25, Random.fromSeed 0w202604, fn (_, g) =>
          let
            val (tm, g1) = genSigTerm (pfSign, oSort, 3) g
            (* Replace any ternary `if _ then _ else _` since Sat.prop_encoding has standard connectives;
               use Theories.propMinimal + propFull connectives without ite by generating via explicit builder *)
            val _ = tm
            val vs = [Term.mkVar ("p", oSort), Term.mkVar ("q", oSort), Term.mkVar ("r", oSort)]
            val topS = Option.valOf (#topSym pfEnc)
            val botS = Option.valOf (#botSym pfEnc)
            val notS = #notSym pfEnc
            val andS = #andSym pfEnc
            val orS = #orSym pfEnc
            val xorS = Option.valOf (#xorSym pfEnc)
            val implS = Option.valOf (#implSym pfEnc)
            val iffS = Option.valOf (#iffSym pfEnc)
            fun genProp (0, r) =
                  let val (k, r1) = randInt (0, 4) r
                  in
                    if k = 0 then (Term.mkConst topS, r1)
                    else if k = 1 then (Term.mkConst botS, r1)
                    else
                      let val (v, r2) = pickFrom vs r1
                      in (Term.Var v, r2) end
                  end
              | genProp (d, r) =
                  let val (k, r1) = randInt (0, 7) r
                  in
                    if k = 0 then
                      let val (v, r2) = pickFrom vs r1
                      in (Term.Var v, r2) end
                    else if k = 1 then
                      let val (a, r2) = genProp (d - 1, r1)
                      in (Term.App (notS, [a]), r2) end
                    else
                      let
                        val (a, r2) = genProp (d - 1, r1)
                        val (b, r3) = genProp (d - 1, r2)
                        val sym =
                          case k of
                            2 => andS
                          | 3 => orS
                          | 4 => xorS
                          | 5 => implS
                          | _ => iffS
                      in
                        (Term.App (sym, [a, b]), r3)
                      end
                  end
            val (propTm, g2) = genProp (3, g1)
            val (cnf, _) = Sat.tseitinFromTerm (pfEnc, propTm)
            val cdclSat =
              case Sat.solveCdcl Sat.defaultBudget cnf of
                Sat.CdclSat m => Sat.verifyModel (cnf, m)
              | Sat.CdclUnsat pf =>
                  if Sat.verifyRupProof (cnf, pf) then false
                  else raise Signature.LogicError "invalid RUP proof"
              | Sat.CdclUnknown _ => raise Signature.LogicError "unexpected Unknown"
            val dpllSat =
              case Sat.solveDpll Sat.defaultBudget cnf of
                Sat.DpllSat m => Sat.verifyModel (cnf, m)
              | Sat.DpllUnsat pf =>
                  if Sat.verifyDpllProof (cnf, pf) then false
                  else raise Signature.LogicError "invalid DPLL proof"
              | Sat.DpllUnknown _ => raise Signature.LogicError "unexpected Unknown"
            val mgr = Bdd.createWithLimit {maxNodes = 4096}
            val (bdd, vmap) = Sat.bddFromTerm (mgr, pfEnc, propTm)
            val bddVars = List.tabulate (Int.max (1, List.length vmap), fn i => i + 1)
            val bddSat = IntInf.> (Bdd.satCount (mgr, bddVars, bdd), IntInf.fromInt 0)
            (* DIMACS round-trip preserves verdict *)
            val cnfRt = Sat.parseDimacs (Sat.toDimacs cnf)
            val rtSat =
              case Sat.solveCdcl Sat.defaultBudget cnfRt of
                Sat.CdclSat _ => true
              | Sat.CdclUnsat _ => false
              | Sat.CdclUnknown _ => raise Signature.LogicError "unexpected Unknown"
          in
            (cdclSat = dpllSat andalso dpllSat = bddSat andalso bddSat = rtSat, g2)
          end)
    in
      check ("4-way SAT parity DPLL==CDCL+RUP==ROBDD==GF(2)-Groebner (30 random CNFs)", okCnf);
      check ("4-way SAT exercised both SAT and UNSAT instances", !satCount >= 5 andalso !unsatCount >= 5);
      check ("Tseitin + DIMACS + ROBDD parity on 25 random propositional formulas", okPropTerms)
    end

  (* ---- 6. Modal Tableaux Validity/Countermodel == Standard Translation + FOL ---- *)

  fun genModalFormula (maxDepth : int) (gen : Random.gen) : Modal.formula * Random.gen =
    let
      val atoms = [Modal.MVar "p", Modal.MVar "q"]
      fun go (0, r) = pickFrom atoms r
        | go (d, r) =
            let val (k, r1) = randInt (0, 6) r
            in
              if k = 0 then pickFrom atoms r1
              else if k = 1 then
                let val (a, r2) = go (d - 1, r1)
                in (Modal.MNot a, r2) end
              else if k = 2 then
                let val (a, r2) = go (d - 1, r1)
                in (Modal.MBox ("", a), r2) end
              else if k = 3 then
                let val (a, r2) = go (d - 1, r1)
                in (Modal.MDiamond ("", a), r2) end
              else if k = 4 then
                let
                  val (a, r2) = go (d - 1, r1)
                  val (b, r3) = go (d - 1, r2)
                in (Modal.MImpl (a, b), r3) end
              else if k = 5 then
                let
                  val (a, r2) = go (d - 1, r1)
                  val (b, r3) = go (d - 1, r2)
                in (Modal.MAnd (a, b), r3) end
              else
                let
                  val (a, r2) = go (d - 1, r1)
                  val (b, r3) = go (d - 1, r2)
                in (Modal.MOr (a, b), r3) end
            end
    in
      go (maxDepth, gen)
    end

  fun testModalStandardTranslationLaws () =
    let
      val folBdg : Fol.prover_budget = {
        maxGivenClauses = 400,
        maxClauses = 4000,
        maxClauseLiterals = 32,
        maxTermNodes = 20000
      }
      val systems = [
        Modal.SysK, Modal.SysT, Modal.SysD, Modal.SysB,
        Modal.SysK4, Modal.SysS4, Modal.SysS5
      ]
      val validN = ref 0
      val invalidN = ref 0

      val ok =
        runTrials (35, Random.fromSeed 0w202605, fn (idx, g) =>
          let
            val sys = List.nth (systems, idx mod List.length systems)
            (* Mix random formulas with guaranteed-tautology/modal-scheme shape so both Valid and Countermodel fire *)
            val (phi, gOut) =
              if idx mod 3 = 0 then
                let
                  val (a, g1) = genModalFormula 1 g
                  val (b, g2) = genModalFormula 1 g1
                in
                  (Modal.MImpl (Modal.MBox ("", Modal.MImpl (a, b)),
                                Modal.MImpl (Modal.MBox ("", a), Modal.MBox ("", b))), g2)
                end
              else
                genModalFormula 2 g
            val decRes = Modal.decide Modal.defaultBudget (sys, phi)
            val {sign, frameAxioms, translatedGoal} = Modal.standardTranslation (sys, phi)
            val cs = Fol.clausify (sign, frameAxioms @ [Fol.FNot translatedGoal])
            val folRes =
              Fol.proveEntailment folBdg {
                sign = sign,
                mode = Fol.OrderedResolution,
                order = TermOrder.defaultKbo sign,
                axioms = frameAxioms,
                goal = translatedGoal
              }
          in
            case decRes of
              Modal.Valid pf =>
                let
                  val () = validN := !validN + 1
                  val tabOk = Modal.verifyTableauProof (sys, phi, pf)
                  val folOk =
                    case folRes of
                      Fol.Refuted folPf => Fol.verifyRefutation (cs, folPf)
                    | _ => false
                in
                  (tabOk andalso folOk, gOut)
                end
            | Modal.Countermodel m =>
                let
                  val () = invalidN := !invalidN + 1
                  val cmOk =
                    Modal.verifyFrame (sys, m)
                    andalso Modal.verifyCountermodel (sys, phi, m)
                  (* A formula with a verified Kripke countermodel must NEVER be refuted in FOL! *)
                  val folOk =
                    case folRes of
                      Fol.Refuted _ => false
                    | Fol.Saturated _ => true
                    | Fol.BudgetExhausted _ => true
                in
                  (cmOk andalso folOk, gOut)
                end
            | Modal.BudgetExhausted _ => (false, gOut)
          end)
    in
      check ("Modal tableaux <-> StandardTranslation+FOL parity (35 trials across 7 systems)", ok);
      check ("Modal property test exercised both Valid and Countermodel cases",
             !validN >= 10 andalso !invalidN >= 10)
    end

  (* ---- 7. Groebner Cofactor Identity & Monomial-Order Membership Invariance ---- *)

  fun testGroebnerLaws () =
    let
      fun ratI n = MathAlg.RatField.fromInt (IntInf.fromInt n)
      fun gf17I n = LogicPropsGF17.fromInt (IntInf.fromInt n)

      fun genRatPoly (r : RatGroebner.ring, maxTerms : int, maxDeg : int) (gen : Random.gen)
                     : RatGroebner.poly * Random.gen =
        let
          val (nt, g1) = randInt (1, maxTerms) gen
          fun go (0, acc, g) = (RatGroebner.fromTerms (r, acc), g)
            | go (k, acc, g) =
                let
                  val (c, g2) = randInt (~3, 3) g
                  val (e0, g3) = randInt (0, maxDeg) g2
                  val (e1, g4) = randInt (0, maxDeg - e0) g3
                in
                  go (k - 1, (ratI c, Vector.fromList [e0, e1]) :: acc, g4)
                end
        in
          go (nt, [], g1)
        end

      fun mapOrder (rDst : RatGroebner.ring, p : RatGroebner.poly) : RatGroebner.poly =
        RatGroebner.fromTerms (rDst, RatGroebner.toTerms p)

      val specXY : MPoly.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val rLex : RatGroebner.ring = {spec = specXY, order = RatGroebner.Lex}
      val rGr : RatGroebner.ring = {spec = specXY, order = RatGroebner.GrLex}
      val rGrev : RatGroebner.ring = {spec = specXY, order = RatGroebner.GrevLex}

      val memCount = ref 0
      val nonMemCount = ref 0

      fun ratIdealMem (r, gens, f) =
        case RatGroebner.groebnerWith RatGroebner.defaultBudget (r, gens) of
          RatGroebner.ReducedBasis {basis, ...} =>
            let
              val isM = RatGroebner.isMember (basis, f)
              val cert = RatGroebner.divMod (f, basis)
              val okC =
                RatGroebner.verifyCofactor cert
                andalso (RatGroebner.isZero (#remainder cert) = isM)
            in
              (isM, okC)
            end
        | RatGroebner.BudgetExhausted _ => (false, false)

      val okRat =
        runTrials (25, Random.fromSeed 0w202606, fn (_, g) =>
          let
            val (p1, g1) = genRatPoly (rGrev, 3, 2) g
            val (p2, g2) = genRatPoly (rGrev, 3, 2) g1
            val (h1, g3) = genRatPoly (rGrev, 2, 1) g2
            val (h2, g4) = genRatPoly (rGrev, 2, 1) g3
            val (fRand, g5) = genRatPoly (rGrev, 3, 2) g4
            val fMem = RatGroebner.add (RatGroebner.mul (h1, p1), RatGroebner.mul (h2, p2))

            val gensGrev = [p1, p2]
            val gensGr = List.map (fn p => mapOrder (rGr, p)) gensGrev
            val gensLex = List.map (fn p => mapOrder (rLex, p)) gensGrev

            (* 1. Direct divMod identity check *)
            val certDiv = RatGroebner.divMod (fRand, gensGrev)
            val okDiv = RatGroebner.verifyCofactor certDiv

            (* 2. Guaranteed ideal member across all 3 orders with verified cofactor cert *)
            val (mGrev, cGrev) = ratIdealMem (rGrev, gensGrev, fMem)
            val (mGr, cGr) = ratIdealMem (rGr, gensGr, mapOrder (rGr, fMem))
            val (mLex, cLex) = ratIdealMem (rLex, gensLex, mapOrder (rLex, fMem))
            val okMember =
              mGrev andalso mGr andalso mLex
              andalso cGrev andalso cGr andalso cLex

            (* 3. Ideal membership invariance for arbitrary fRand across Lex / GrLex / GrevLex *)
            val (rM1, c1) = ratIdealMem (rGrev, gensGrev, fRand)
            val (rM2, c2) = ratIdealMem (rGr, gensGr, mapOrder (rGr, fRand))
            val (rM3, c3) = ratIdealMem (rLex, gensLex, mapOrder (rLex, fRand))
            val okCertsRand = c1 andalso c2 andalso c3
            val () = if rM1 then memCount := !memCount + 1 else nonMemCount := !nonMemCount + 1
          in
            (okDiv andalso okMember andalso okCertsRand andalso rM1 = rM2 andalso rM2 = rM3, g5)
          end)

      (* Also verify MathPrimeFieldFn(17) Groebner cofactor identity & Lex/GrevLex invariance *)
      val r17Lex : LogicPropsG17.ring = {spec = specXY, order = LogicPropsG17.Lex}
      val r17Grev : LogicPropsG17.ring = {spec = specXY, order = LogicPropsG17.GrevLex}
      fun gf17IdealMem (r, gens, f) =
        case LogicPropsG17.groebnerWith LogicPropsG17.defaultBudget (r, gens) of
          LogicPropsG17.ReducedBasis {basis, ...} =>
            let
              val isM = LogicPropsG17.isMember (basis, f)
              val cert = LogicPropsG17.divMod (f, basis)
            in
              (isM, LogicPropsG17.verifyCofactor cert andalso (LogicPropsG17.isZero (#remainder cert) = isM))
            end
        | LogicPropsG17.BudgetExhausted _ => (false, false)
      val okGf17 =
        runTrials (15, Random.fromSeed 0w202607, fn (_, g) =>
          let
            fun gen17 (r, g0) =
              let
                fun go (0, acc, gA) = (LogicPropsG17.fromTerms (r, acc), gA)
                  | go (k, acc, gA) =
                      let
                        val (c, gB) = randInt (0, 16) gA
                        val (e0, gC) = randInt (0, 2) gB
                        val (e1, gD) = randInt (0, 2 - e0) gC
                      in
                        go (k - 1, (gf17I c, Vector.fromList [e0, e1]) :: acc, gD)
                      end
              in
                go (3, [], g0)
              end
            val (p1, g1) = gen17 (r17Grev, g)
            val (p2, g2) = gen17 (r17Grev, g1)
            val (f, g3) = gen17 (r17Grev, g2)
            val p1L = LogicPropsG17.fromTerms (r17Lex, LogicPropsG17.toTerms p1)
            val p2L = LogicPropsG17.fromTerms (r17Lex, LogicPropsG17.toTerms p2)
            val fL = LogicPropsG17.fromTerms (r17Lex, LogicPropsG17.toTerms f)
            val (b1, c1) = gf17IdealMem (r17Grev, [p1, p2], f)
            val (b2, c2) = gf17IdealMem (r17Lex, [p1L, p2L], fL)
          in
            (b1 = b2 andalso c1 andalso c2, g3)
          end)
    in
      check ("RatGroebner cofactor identity & Lex/GrLex/GrevLex membership invariance (25 trials)", okRat);
      check ("RatGroebner exercised both members and non-members", !memCount >= 1 andalso !nonMemCount >= 1);
      check ("MathPrimeFieldFn(17) Groebner cofactor identity & order invariance (15 trials)", okGf17)
    end

  (* ---- 8. Congruence Closure: Equivalence, Congruence & verifyCcProof Soundness ---- *)

  fun testCongruenceClosureLaws () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, c0) = addSym (s, "c0", [], iSort, [], NONE)
      val (s, c1) = addSym (s, "c1", [], iSort, [], NONE)
      val (s, c2) = addSym (s, "c2", [], iSort, [], NONE)
      val (s, c3) = addSym (s, "c3", [], iSort, [], NONE)
      val (s, c4) = addSym (s, "c4", [], iSort, [], NONE)
      val (s, fSym) = addSym (s, "f", [iSort], iSort, [], NONE)
      val (s, gSym) = addSym (s, "g", [iSort, iSort], iSort, [], NONE)
      val consts = List.map Term.mkConst [c0, c1, c2, c3, c4]

      fun genGround (0, r) = pickFrom consts r
        | genGround (d, r) =
            let val (k, r1) = randInt (0, 3) r
            in
              if k <= 1 then pickFrom consts r1
              else if k = 2 then
                let val (a, r2) = genGround (d - 1, r1)
                in (Term.App (fSym, [a]), r2) end
              else
                let
                  val (a, r2) = genGround (d - 1, r1)
                  val (b, r3) = genGround (d - 1, r2)
                in (Term.App (gSym, [a, b]), r3) end
            end

      val proofChecks = ref 0

      val ok =
        runTrials (30, Random.fromSeed 0w202608, fn (_, g) =>
          let
            fun genEqs (0, acc, r) = (List.rev acc, r)
              | genEqs (k, acc, r) =
                  let
                    val (a, r1) = genGround (2, r)
                    val (b, r2) = genGround (2, r1)
                  in
                    genEqs (k - 1, (a, b) :: acc, r2)
                  end
            val (eqs, g1) = genEqs (7, [], g)
            val inputs = Vector.fromList eqs
            val st =
              List.foldl (fn ((a, b), acc) => UniversalAlgebra.ccAssert (acc, a, b))
                         (UniversalAlgebra.ccEmpty s) eqs

            (* Sample ground universe: constants + f(c_i) + g(c_i, c_j) + endpoints *)
            val pool =
              consts
              @ List.map (fn c => Term.App (fSym, [c])) consts
              @ [Term.App (gSym, [Term.mkConst c0, Term.mkConst c1]),
                 Term.App (gSym, [Term.mkConst c1, Term.mkConst c2]),
                 Term.App (fSym, [Term.App (fSym, [Term.mkConst c0])])]

            (* 1. Reflexivity *)
            val okRefl =
              List.all
                (fn t =>
                   UniversalAlgebra.ccAreEqual (st, t, t)
                   andalso (case UniversalAlgebra.ccExplain (st, t, t) of
                              SOME pf =>
                                let val (l, r) = UniversalAlgebra.verifyCcProof (s, inputs, pf)
                                in Term.equal (l, t) andalso Term.equal (r, t) end
                            | NONE => false))
                pool

            (* 2. Symmetry + verifyCcProof soundness + congruence *)
            val okPairs =
              List.all
                (fn a =>
                   List.all
                     (fn b =>
                        let
                          val eqAB = UniversalAlgebra.ccAreEqual (st, a, b)
                          val eqBA = UniversalAlgebra.ccAreEqual (st, b, a)
                          val pfOk =
                            case UniversalAlgebra.ccExplain (st, a, b) of
                              SOME pf =>
                                if not eqAB then false
                                else
                                  let
                                    val () = proofChecks := !proofChecks + 1
                                    val (l, r) = UniversalAlgebra.verifyCcProof (s, inputs, pf)
                                  in
                                    Term.equal (l, a) andalso Term.equal (r, b)
                                  end
                            | NONE => not eqAB
                          val congOk =
                            if not eqAB then true
                            else
                              let
                                val fa = Term.App (fSym, [a])
                                val fb = Term.App (fSym, [b])
                              in
                                UniversalAlgebra.ccAreEqual (st, fa, fb)
                                andalso (case UniversalAlgebra.ccExplain (st, fa, fb) of
                                           SOME pf =>
                                             let val (l, r) = UniversalAlgebra.verifyCcProof (s, inputs, pf)
                                             in Term.equal (l, fa) andalso Term.equal (r, fb) end
                                         | NONE => false)
                              end
                        in
                          eqAB = eqBA andalso pfOk andalso congOk
                        end)
                     pool)
                pool

            (* 3. Transitivity on triples from consts *)
            val okTrans =
              List.all
                (fn a =>
                   List.all
                     (fn b =>
                        List.all
                          (fn c =>
                             if UniversalAlgebra.ccAreEqual (st, a, b)
                                andalso UniversalAlgebra.ccAreEqual (st, b, c) then
                               UniversalAlgebra.ccAreEqual (st, a, c)
                             else true)
                          consts)
                     consts)
                consts
          in
            (okRefl andalso okPairs andalso okTrans, g1)
          end)
    in
      check ("congruence closure refl/sym/trans/cong & verifyCcProof soundness (30 trials)", ok);
      check ("congruence closure verified >= 100 explain proofs", !proofChecks >= 100)
    end

  val tests =
    Test.describe "logic/props"
      [Test.it "mixfix-print-parse-roundtrips" testMixfixRoundTripLaws,
       Test.it "syntactic-unify-soundness-idempotence-mgu" testSyntacticUnifyLaws,
       Test.it "plotkin-anti-unify-lgg-subsumption-specificity" testAntiUnifyLaws,
       Test.it "term-order-lpo-kbo-mpo-laws" testTermOrderLaws,
       Test.it "sat-dpll-cdcl-bdd-gf2-equivalence" testSatFourWayEquivalence,
       Test.it "modal-tableaux-vs-fol-standard-translation" testModalStandardTranslationLaws,
       Test.it "groebner-cofactor-and-order-invariance" testGroebnerLaws,
       Test.it "congruence-closure-and-verify-cc-proof" testCongruenceClosureLaws]
end

structure LogicPropsTestsMain =
  Main (struct val name = "logic/props" val tests = LogicPropsTests.tests end)
val () = LogicPropsTestsMain.main ()
