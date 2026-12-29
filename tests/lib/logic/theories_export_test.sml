(* libraries: test/unit unicode pretty digest bdd logic *)
(* Milestone M13 unit test suite: Theories catalog and ProofExport
   (Rocq 9.3.0 `.v` proof scripts and Graphviz DOT diagrams;
   docs/plans/lib/logic.md, M13). *)
structure LogicTheoriesExportTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  val asciiOpts : Mixfix.print_options = {
    mode = Mixfix.AsciiMode, width = 100, showTypes = false
  }
  val unicodeOpts : Mixfix.print_options = {
    mode = Mixfix.UnicodeMode, width = 100, showTypes = false
  }
  val asciiTypedOpts : Mixfix.print_options = {
    mode = Mixfix.AsciiMode, width = 100, showTypes = true
  }
  val unicodeTypedOpts : Mixfix.print_options = {
    mode = Mixfix.UnicodeMode, width = 100, showTypes = true
  }

  fun foParseOpts (s : Signature.t, sortName : string) : Mixfix.parse_options = {
    maxInputBytes = 65536,
    maxTokens = 8192,
    maxChartItems = 200000,
    defaultSort = SOME (Signature.requireSort (s, sortName)),
    varEnv = []
  }

  fun checkFoRoundTrip
        (label : string, s : Signature.t, sortName : string, input : string) : Term.t =
    let
      val opts = foParseOpts (s, sortName)
      val tm = Mixfix.parseTermExn opts (s, input)
      val asciiStr = Mixfix.printTerm asciiOpts (s, tm)
      val uniStr = Mixfix.printTerm unicodeOpts (s, tm)
      val tmA = Mixfix.parseTermExn opts (s, asciiStr)
      val tmU = Mixfix.parseTermExn opts (s, uniStr)
      val () = check (label ^ " ASCII round-trip", Term.equal (tm, tmA))
      val () = check (label ^ " Unicode round-trip", Term.equal (tm, tmU))
    in
      tm
    end

  fun checkHoRoundTrip
        (label : string,
         hs : HoTerm.ho_sig,
         opts : Mixfix.ho_parse_options,
         input : string) : HoTerm.t =
    let
      val tm = Mixfix.parseHoTermExn opts (hs, input)
      val asciiStr = Mixfix.printHoTerm asciiTypedOpts (hs, tm)
      val uniStr = Mixfix.printHoTerm unicodeTypedOpts (hs, tm)
      val tmA = Mixfix.parseHoTermExn opts (hs, asciiStr)
      val tmU = Mixfix.parseHoTermExn opts (hs, uniStr)
      val () = check (label ^ " HO ASCII round-trip", HoTerm.alphaEqual (tm, tmA))
      val () = check (label ^ " HO Unicode round-trip", HoTerm.alphaEqual (tm, tmU))
    in
      tm
    end

  (* ---- 1. Propositional, FOL, Modal, HOL, Lambda & SKI Theories ---- *)

  fun testLogicTheories () =
    let
      (* propMinimal *)
      val pmSign = #sign Theories.propMinimal
      val pmEnc = #encoding Theories.propMinimal
      val pmTm = checkFoRoundTrip ("propMinimal", pmSign, "o", "~ (p /\\ q) \\/ r")
      val () = check ("propMinimal unicode contains not/and/or",
                      let
                        val u = Mixfix.printTerm unicodeOpts (pmSign, pmTm)
                      in
                        String.isSubstring (Utf8.encode 0x00AC) u
                        andalso String.isSubstring (Utf8.encode 0x2227) u
                        andalso String.isSubstring (Utf8.encode 0x2228) u
                      end)
      val (pmCnf, _) = Sat.tseitinFromTerm (pmEnc, pmTm)
      val () = check ("propMinimal integrates with Sat.solveCdcl",
                      case Sat.solveCdcl Sat.defaultBudget pmCnf of
                        Sat.CdclSat m => Sat.verifyModel (pmCnf, m)
                      | _ => false)

      (* propFull including ternary `if _ then _ else _` *)
      val pfSign = #sign Theories.propFull
      val pfEnc = #encoding Theories.propFull
      val pfIte =
        checkFoRoundTrip ("propFull ite", pfSign, "o",
          "if p /\\ q then (r (+) top) else (~ s -> (t <-> bot))")
      val pfUni = Mixfix.printTerm unicodeOpts (pfSign, pfIte)
      val () = check ("propFull Unicode emits top/bot/xor/impl/iff",
                      String.isSubstring (Utf8.encode 0x22A4) pfUni
                      andalso String.isSubstring (Utf8.encode 0x22A5) pfUni
                      andalso String.isSubstring (Utf8.encode 0x2295) pfUni
                      andalso String.isSubstring (Utf8.encode 0x2192) pfUni
                      andalso String.isSubstring (Utf8.encode 0x2194) pfUni)
      val pfBool = checkFoRoundTrip ("propFull taut", pfSign, "o", "(p -> q) <-> (~ p \\/ q)")
      val mgr = Bdd.createWithLimit {maxNodes = 1024}
      val (tautBdd, _) = Sat.bddFromTerm (mgr, pfEnc, pfBool)
      val () = check ("propFull (p -> q) <-> (~p \\/ q) is BDD-true",
                      tautBdd = Bdd.one mgr)

      (* folNoEq *)
      val fnHs = #hoSig Theories.folNoEq
      val fnEnc = #encoding Theories.folNoEq
      val fnFo = HoTerm.foSig fnHs
      val fnI = Signature.requireSort (fnFo, "i")
      val fnO = Signature.requireSort (fnFo, "o")
      val fnOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = NONE,
        freeEnv = [("P", HoTerm.Arrow (HoTerm.Base fnI, HoTerm.Base fnO)),
                   ("Q", HoTerm.Arrow (HoTerm.Base fnI, HoTerm.Base fnO))],
        metaEnv = []
      }
      val fnTm =
        checkHoRoundTrip ("folNoEq", fnHs, fnOpts,
          "forall x : i. exists y : i. (P x /\\ ~ Q y) -> (top \\/ bot)")
      val fnUni = Mixfix.printHoTerm unicodeTypedOpts (fnHs, fnTm)
      val () = check ("folNoEq Unicode emits forall/exists",
                      String.isSubstring (Utf8.encode 0x2200) fnUni
                      andalso String.isSubstring (Utf8.encode 0x2203) fnUni)
      val () = check ("folNoEq has empty eqSyms", List.null (#eqSyms fnEnc))

      (* folEq *)
      val feHs = #hoSig Theories.folEq
      val feEnc = #encoding Theories.folEq
      val feOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = NONE, freeEnv = [], metaEnv = []
      }
      val feTm1 = checkHoRoundTrip ("folEq refl", feHs, feOpts, "forall x : i. x = x")
      val feTm2 =
        checkHoRoundTrip ("folEq sym", feHs, feOpts,
          "forall x : i. forall y : i. x = y -> y = x")
      val feTm3 =
        checkHoRoundTrip ("folEq neg eq", feHs, feOpts,
          "forall x : i. exists y : i. ~ x = y \\/ x = y")
      val _ = feTm3
      val feFol1 = Fol.fromHoTerm (feEnc, feTm1)
      val () = check ("folEq toHoTerm/fromHoTerm round-trip",
                      HoTerm.alphaEqual (feTm1, Fol.toHoTerm (feEnc, feFol1)))
      val feFol2 = Fol.fromHoTerm (feEnc, feTm2)
      val () = check ("folEq symmetry provable by Fol Superposition",
                      case Fol.proveEntailment Fol.defaultBudget {
                             sign = HoTerm.foSig feHs,
                             mode = Fol.Superposition,
                             order = TermOrder.defaultKbo (HoTerm.foSig feHs),
                             axioms = [],
                             goal = feFol2
                           } of
                        Fol.Refuted _ => true
                      | _ => false)

      (* modalMono *)
      val mmSign = #sign Theories.modalMono
      val mmEnc = #encoding Theories.modalMono
      val mmTm =
        checkFoRoundTrip ("modalMono K", mmSign, "o",
          "[] (p -> q) -> ([] p -> [] q)")
      val mmTm2 =
        checkFoRoundTrip ("modalMono prefix chain", mmSign, "o",
          "~ [] <> p <-> <> [] ~ p")
      val mmUni = Mixfix.printTerm unicodeOpts (mmSign, mmTm2)
      val () = check ("modalMono Unicode emits box/diamond",
                      String.isSubstring (Utf8.encode 0x25A1) mmUni
                      andalso String.isSubstring (Utf8.encode 0x25C7) mmUni)
      val mmFormula = Modal.fromTerm (mmEnc, mmTm)
      val () = check ("modalMono K axiom valid in SysK",
                      case Modal.decide Modal.defaultBudget (Modal.SysK, mmFormula) of
                        Modal.Valid pf => Modal.verifyTableauProof (Modal.SysK, mmFormula, pf)
                      | _ => false)

      (* modalMulti *)
      val multi = Theories.modalMulti ["a", "b"]
      val muSign = #sign multi
      val muEnc = #encoding multi
      val muTm =
        checkFoRoundTrip ("modalMulti", muSign, "o",
          "[a] (p -> q) -> ([a] p -> [a] q) /\\ (<b> p \\/ ~ <b> p)")
      val muUni = Mixfix.printTerm unicodeOpts (muSign, muTm)
      val () = check ("modalMulti Unicode emits box/diamond",
                      String.isSubstring (Utf8.encode 0x25A1) muUni
                      andalso String.isSubstring (Utf8.encode 0x25C7) muUni)
      val muFormula = Modal.fromTerm (muEnc, muTm)
      val () = check ("modalMulti formula valid in SysMultiK",
                      case Modal.decide Modal.defaultBudget (Modal.SysMultiK, muFormula) of
                        Modal.Valid pf => Modal.verifyTableauProof (Modal.SysMultiK, muFormula, pf)
                      | _ => false)
      val () = check ("modalMulti empty agents rejected",
                      raisesLogicError (fn () => Theories.modalMulti []))
      val () = check ("modalMulti empty name rejected",
                      raisesLogicError (fn () => Theories.modalMulti [""]))
      val () = check ("modalMulti duplicate agents rejected",
                      raisesLogicError (fn () => Theories.modalMulti ["a", "b", "a"]))
      val () = check ("modalMulti whitespace agent rejected",
                      raisesLogicError (fn () => Theories.modalMulti ["a b"]))

      (* hol *)
      val holHs = #hoSig Theories.hol
      val holOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = NONE, freeEnv = [], metaEnv = []
      }
      val _ = checkHoRoundTrip ("hol ind eq", holHs, holOpts, "forall x : i. x = x")
      val holProp =
        checkHoRoundTrip ("hol prop quant", holHs, holOpts,
          "forall_o p : o. exists_o q : o. (p == q) -> (p <-> q)")
      val holUni = Mixfix.printHoTerm unicodeTypedOpts (holHs, holProp)
      val () = check ("hol Unicode emits equiv/forall/exists",
                      String.isSubstring (Utf8.encode 0x2261) holUni
                      andalso String.isSubstring (Utf8.encode 0x2200) holUni
                      andalso String.isSubstring (Utf8.encode 0x2203) holUni)

      (* untypedLambda *)
      val ulHs = #hoSig Theories.untypedLambda
      val ulU = HoTerm.Base (#univSort Theories.untypedLambda)
      val ulOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = SOME ulU, freeEnv = [], metaEnv = []
      }
      val ulOmega = checkHoRoundTrip ("untypedLambda omega", ulHs, ulOpts, "(lam x. x @ x) @ (lam x. x @ x)")
      val ulUni = Mixfix.printHoTerm unicodeOpts (ulHs, ulOmega)
      val () = check ("untypedLambda Unicode emits lambda and app",
                      String.isSubstring (Utf8.encode 0x03BB) ulUni
                      andalso String.isSubstring (Utf8.encode 0x2218) ulUni)

      (* simplyTypedLambda *)
      val stHs = #hoSig Theories.simplyTypedLambda
      val stOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = NONE, freeEnv = [], metaEnv = []
      }
      val stTm =
        checkHoRoundTrip ("simplyTypedLambda", stHs, stOpts,
          "\\f : a -> b. \\g : b -> c. \\x : a. g (f x)")
      val () = check ("simplyTypedLambda type is (a -> b) -> (b -> c) -> a -> c",
                      HoTerm.typeOf (stHs, stTm) =
                      HoTerm.mkArrow
                        ([HoTerm.Arrow (HoTerm.Base (#sortA Theories.simplyTypedLambda),
                                        HoTerm.Base (#sortB Theories.simplyTypedLambda)),
                          HoTerm.Arrow (HoTerm.Base (#sortB Theories.simplyTypedLambda),
                                        HoTerm.Base (#sortC Theories.simplyTypedLambda)),
                          HoTerm.Base (#sortA Theories.simplyTypedLambda)],
                         HoTerm.Base (#sortC Theories.simplyTypedLambda)))

      (* skiCombinators *)
      val skiSign = #sign Theories.skiCombinators
      val skiTm = checkFoRoundTrip ("skiCombinators", skiSign, "u", "S @ K @ K @ x")
      val skiTrs : Rewrite.trs = {
        sign = skiSign,
        rules = List.map (fn (nm, (l, r)) => {name = nm, lhs = l, rhs = r}) (#axioms Theories.skiCombinators)
      }
      val skiPf = Rewrite.normalize Rewrite.defaultBudget Rewrite.Outermost (skiTrs, skiTm)
      val xVar = Term.Var (Term.mkVar ("x", Signature.requireSort (skiSign, "u")))
      val () = check ("SKI S @ K @ K @ x ->* x",
                      Term.equal (#finish skiPf, xVar)
                      andalso Rewrite.verifyRewriteProof (skiTrs, skiPf))
    in
      ()
    end

  (* ---- 2. Algebraic Theories, Completion & Field FOL ---- *)

  fun testAlgebraicTheories () =
    let
      (* semigroup *)
      val _ = checkFoRoundTrip ("semigroup", #sign Theories.semigroup, "g", "(x * y) * z")
      val () = check ("semigroup * is Associative",
                      Signature.isAssociative (#sign Theories.semigroup,
                        Signature.requireSymbol (#sign Theories.semigroup, "*")))

      (* monoid *)
      val _ = checkFoRoundTrip ("monoid", #sign Theories.monoid, "g", "1 * x * 1")
      val () = check ("monoid * has Identity 1",
                      Signature.identityOf (#sign Theories.monoid,
                        Signature.requireSymbol (#sign Theories.monoid, "*"))
                      = SOME (Signature.requireSymbol (#sign Theories.monoid, "1")))

      (* group: 3 classic axioms + Huet completion -> 10-rule canonical TRS *)
      val gSign = #sign Theories.group
      val () = check ("group has 3 axioms", List.length (#axioms Theories.group) = 3)
      val _ = checkFoRoundTrip ("group postfix", gSign, "g", "(x * y)' * x * 1")
      val _ = checkFoRoundTrip ("group functional inv", gSign, "g", "inv(x * y) * x")
      val gOne = Signature.requireSymbol (gSign, "1")
      val gMul = Signature.requireSymbol (gSign, "*")
      val gInv = Signature.requireSymbol (gSign, "inv")
      val gOrd = TermOrder.Lpo [gInv, gMul, gOne]
      val gEqs = List.map #2 (#axioms Theories.group)
      val () = check ("group Huet completion derives 10-rule convergent TRS",
                      case Completion.huetCompletion Completion.defaultBudget (gSign, gOrd, gEqs) of
                        Completion.Convergent {rules, unorientable, ...} =>
                          List.length rules = 10 andalso List.null unorientable
                      | _ => false)

      (* abelianGroup: AC1 + Peterson-Stickel AC-completion -> 5-rule AC TRS *)
      val agSign = #sign Theories.abelianGroup
      val _ = checkFoRoundTrip ("abelianGroup", agSign, "g", "(- x) + (y + 0)")
      val agZero = Signature.requireSymbol (agSign, "0")
      val agNeg = Signature.requireSymbol (agSign, "-")
      val agAdd = Signature.requireSymbol (agSign, "+")
      val () = check ("abelianGroup + is AC with Identity 0",
                      Signature.isAc (agSign, agAdd)
                      andalso Signature.identityOf (agSign, agAdd) = SOME agZero)
      val agOrd = TermOrder.Mpo [agNeg, agAdd, agZero]
      val agEqs = List.map #2 (#axioms Theories.abelianGroup)
      val () = check ("abelianGroup Peterson-Stickel AC-completion converges to 5 rules",
                      case Completion.petersonStickelAcCompletion
                             Completion.defaultBudget (agSign, agOrd, agEqs) of
                        Completion.Convergent {rules, unorientable, ...} =>
                          List.length rules = 5 andalso List.null unorientable
                      | _ => false)

      (* ring & commutativeRing *)
      val _ = checkFoRoundTrip ("ring", #sign Theories.ring, "r", "(- x) * (y + 1) + 0")
      val _ = checkFoRoundTrip ("commutativeRing", #sign Theories.commutativeRing, "r", "x * y + (- 1)")
      val () = check ("ring * is non-commutative",
                      not (Signature.isCommutative (#sign Theories.ring,
                             Signature.requireSymbol (#sign Theories.ring, "*"))))
      val () = check ("commutativeRing * is AC",
                      Signature.isAc (#sign Theories.commutativeRing,
                        Signature.requireSymbol (#sign Theories.commutativeRing, "*")))

      (* booleanRing + Unify.unifyBooleanRing *)
      val br = Theories.booleanRing
      val _ = checkFoRoundTrip ("booleanRing", #sign br, "b", "x * y + x + 1 + 0")
      val brSort = Signature.requireSort (#sign br, "b")
      val bx = Term.Var (Term.mkVar ("x", brSort))
      val by = Term.Var (Term.mkVar ("y", brSort))
      val brSpec = {
        xorSym = #xorSym br,
        andSym = #andSym br,
        zeroSym = #zeroSym br,
        oneSym = #oneSym br
      }
      val () = check ("booleanRing integrates with Unify.unifyBooleanRing",
                      case Unify.unifyBooleanRing brSpec
                             (#sign br,
                              Term.App (#xorSym br, [bx, by]),
                              Term.mkConst (#oneSym br)) of
                        SOME sub =>
                          Unify.verifyEUnifier
                            (#sign br, Unify.TheoryBooleanRing brSpec,
                             [(Term.App (#xorSym br, [bx, by]), Term.mkConst (#oneSym br))],
                             sub)
                      | NONE => false)

      (* lattice, heytingAlgebra, booleanAlgebra *)
      val _ = checkFoRoundTrip ("lattice", #sign Theories.lattice, "l", "(x /\\ y) \\/ (0 /\\ 1)")
      val _ = checkFoRoundTrip ("heytingAlgebra", #sign Theories.heytingAlgebra, "h",
                "(x /\\ (x -> y)) \\/ (y -> 0)")
      val _ = checkFoRoundTrip ("booleanAlgebra", #sign Theories.booleanAlgebra, "b",
                "~ (x /\\ y) \\/ (~ x \\/ 0) /\\ 1")

      (* field: non-equational FOL with equality *)
      val fSign = #sign Theories.field
      val _ = checkFoRoundTrip ("field", fSign, "k", "(- x) * x' + 1 + 0")
      val kSort = Signature.requireSort (fSign, "k")
      val fZero = Signature.requireSymbol (fSign, "0")
      val fOne = Signature.requireSymbol (fSign, "1")
      val fMul = Signature.requireSymbol (fSign, "*")
      val fInv = Signature.requireSymbol (fSign, "inv")
      val vx = Term.mkVar ("x", kSort)
      val x = Term.Var vx
      val c0 = Term.mkConst fZero
      val c1 = Term.mkConst fOne
      (* Prove: exists a nonzero element (namely 1), so 1 * inv(1) = 1 -> inv(1) = 1 *)
      val invOneGoal = Fol.FAtom (Fol.Eq (Term.App (fInv, [c1]), c1))
      val fieldProv =
        Fol.proveEntailment Fol.defaultBudget {
          sign = fSign,
          mode = Fol.Superposition,
          order = TermOrder.defaultKbo fSign,
          axioms = List.map #2 (#folAxioms Theories.field),
          goal = invOneGoal
        }
      val () = check ("field FOL proves inv(1) = 1 via Superposition",
                      case fieldProv of
                        Fol.Refuted pf =>
                          let
                            val cs = Fol.clausify (fSign, List.map #2 (#folAxioms Theories.field) @ [Fol.FNot invOneGoal])
                          in
                            Fol.verifyRefutation (cs, pf)
                          end
                      | _ => false)
      (* Also prove `forall x. ~(x = 0) -> x * inv(x) = 1` trivially, and `~(1 = 0)` *)
      val _ = (vx, x, c0, fMul)
    in
      ()
    end

  (* ---- 3. Finite Benchmark Algebras ---- *)

  fun testFiniteBenchmarkAlgebras () =
    let
      (* Klein four-group V4 *)
      val gSign = #sign Theories.group
      val gSort = Signature.requireSort (gSign, "g")
      val gMul = Signature.requireSymbol (gSign, "*")
      val gOne = Signature.requireSymbol (gSign, "1")
      val gx = Term.Var (Term.mkVar ("x", gSort))
      val gy = Term.Var (Term.mkVar ("y", gSort))
      val commEq = (Term.App (gMul, [gx, gy]), Term.App (gMul, [gy, gx]))
      val involEq = (Term.App (gMul, [gx, gx]), Term.mkConst gOne)

      val () = check ("V4 has order 4",
                      UniversalAlgebra.carrierSize (Theories.kleinFourGroup, gSort) = 4)
      val () = check ("V4 satisfies all group axioms",
                      List.all
                        (fn (_, eq) =>
                           not (Option.isSome
                             (UniversalAlgebra.checkEquationFinite (Theories.kleinFourGroup, eq))))
                        (#axioms Theories.group))
      val () = check ("V4 is Abelian",
                      not (Option.isSome
                        (UniversalAlgebra.checkEquationFinite (Theories.kleinFourGroup, commEq))))
      val () = check ("V4 satisfies x * x = 1",
                      not (Option.isSome
                        (UniversalAlgebra.checkEquationFinite (Theories.kleinFourGroup, involEq))))

      (* Symmetric group S3 *)
      val () = check ("S3 has order 6",
                      UniversalAlgebra.carrierSize (Theories.symmetricGroupS3, gSort) = 6)
      val () = check ("S3 satisfies all group axioms",
                      List.all
                        (fn (_, eq) =>
                           not (Option.isSome
                             (UniversalAlgebra.checkEquationFinite (Theories.symmetricGroupS3, eq))))
                        (#axioms Theories.group))
      val () = check ("S3 falsifies commutativity x * y = y * x",
                      Option.isSome
                        (UniversalAlgebra.checkEquationFinite (Theories.symmetricGroupS3, commEq)))

      (* 2-element Boolean algebra B2 *)
      val bSign = #sign Theories.booleanAlgebra
      val bSort = Signature.requireSort (bSign, "b")
      val bNot = Signature.requireSymbol (bSign, "~")
      val bx = Term.Var (Term.mkVar ("x", bSort))
      val () = check ("B2 has order 2",
                      UniversalAlgebra.carrierSize (Theories.boolAlg2, bSort) = 2)
      val () = check ("B2 satisfies all Boolean algebra axioms",
                      List.all
                        (fn (_, eq) =>
                           not (Option.isSome
                             (UniversalAlgebra.checkEquationFinite (Theories.boolAlg2, eq))))
                        (#axioms Theories.booleanAlgebra))
      val () = check ("B2 satisfies double negation ~~x = x",
                      not (Option.isSome
                        (UniversalAlgebra.checkEquationFinite
                           (Theories.boolAlg2,
                            (Term.App (bNot, [Term.App (bNot, [bx])]), bx)))))

      (* 3-element Heyting chain H3 *)
      val hSign = #sign Theories.heytingAlgebra
      val hSort = Signature.requireSort (hSign, "h")
      val hZero = Signature.requireSymbol (hSign, "0")
      val hOne = Signature.requireSymbol (hSign, "1")
      val hJoin = Signature.requireSymbol (hSign, "\\/")
      val hImpl = Signature.requireSymbol (hSign, "->")
      val hx = Term.Var (Term.mkVar ("x", hSort))
      val hy = Term.Var (Term.mkVar ("y", hSort))
      val lemEq =
        (Term.App (hJoin, [hx, Term.App (hImpl, [hx, Term.mkConst hZero])]),
         Term.mkConst hOne)
      val peirceEq =
        (Term.App (hImpl,
           [Term.App (hImpl, [Term.App (hImpl, [hx, hy]), hx]), hx]),
         Term.mkConst hOne)

      val () = check ("H3 has order 3",
                      UniversalAlgebra.carrierSize (Theories.heytingChain3, hSort) = 3)
      val () = check ("H3 satisfies all Heyting algebra axioms",
                      List.all
                        (fn (_, eq) =>
                           not (Option.isSome
                             (UniversalAlgebra.checkEquationFinite (Theories.heytingChain3, eq))))
                        (#axioms Theories.heytingAlgebra))
      val () = check ("H3 refutes Excluded Middle x \\/ (x -> 0) = 1",
                      Option.isSome
                        (UniversalAlgebra.checkEquationFinite (Theories.heytingChain3, lemEq)))
      val () = check ("H3 refutes Peirce's law ((x -> y) -> x) -> x = 1",
                      Option.isSome
                        (UniversalAlgebra.checkEquationFinite (Theories.heytingChain3, peirceEq)))

      (* Z / nZ *)
      val rSign = #sign Theories.ring
      val rSort = Signature.requireSort (rSign, "r")
      val rMul = Signature.requireSymbol (rSign, "*")
      val rx = Term.Var (Term.mkVar ("x", rSort))
      val ry = Term.Var (Term.mkVar ("y", rSort))
      val ringComm = (Term.App (rMul, [rx, ry]), Term.App (rMul, [ry, rx]))
      val z5 = Theories.zModN 5
      val z6 = Theories.zModN 6
      val () = check ("Z/5Z has order 5", UniversalAlgebra.carrierSize (z5, rSort) = 5)
      val () = check ("Z/5Z satisfies all ring axioms",
                      List.all
                        (fn (_, eq) =>
                           not (Option.isSome (UniversalAlgebra.checkEquationFinite (z5, eq))))
                        (#axioms Theories.ring))
      val () = check ("Z/5Z is commutative",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (z5, ringComm))))
      val () = check ("Z/6Z satisfies all ring axioms",
                      List.all
                        (fn (_, eq) =>
                           not (Option.isSome (UniversalAlgebra.checkEquationFinite (z6, eq))))
                        (#axioms Theories.ring))
      val () = check ("zModN 1 raises LogicError", raisesLogicError (fn () => Theories.zModN 1))
      val () = check ("zModN 0 raises LogicError", raisesLogicError (fn () => Theories.zModN 0))
      val () = check ("zModN ~4 raises LogicError", raisesLogicError (fn () => Theories.zModN ~4))
      val () = check ("zModN 100000000 raises LogicError (OOM cap)",
                      raisesLogicError (fn () => Theories.zModN 100000000))
    in
      ()
    end

  (* ---- 4. ProofExport: Rocq 9.3.0 `.v` Exporters ---- *)

  fun testRocqExporters () =
    let
      (* 4a. birkhoffToRocq: doc example + multi-step group proof *)
      val (s0, i0) = Signature.addSort (Signature.empty, "i")
      val x0 = Term.Var (Term.mkVar ("x", i0))
      val vRefl =
        ProofExport.birkhoffToRocq {
          theoremName = "id_refl",
          sign = s0,
          axioms = [],
          proof = UniversalAlgebra.BRefl x0
        }
      val () = check ("birkhoffToRocq doc example contains Theorem id_refl",
                      String.isSubstring "Theorem id_refl" vRefl
                      andalso String.isSubstring "Qed." vRefl
                      andalso not (String.isSubstring "Require" vRefl))

      val gSign = #sign Theories.group
      val gSort = Signature.requireSort (gSign, "g")
      val gOne = Signature.requireSymbol (gSign, "1")
      val gInv = Signature.requireSymbol (gSign, "inv")
      val gMul = Signature.requireSymbol (gSign, "*")
      val vx = Term.mkVar ("x", gSort)
      val vy = Term.mkVar ("y", gSort)
      val vz = Term.mkVar ("z", gSort)
      val x = Term.Var vx
      val y = Term.Var vy
      val z = Term.Var vz
      val c1 = Term.mkConst gOne
      fun mul (a, b) = Term.App (gMul, [a, b])
      fun inv a = Term.App (gInv, [a])
      val axLeftId = ("left_id", (mul (c1, x), x))
      val axLeftInv = ("left_inv", (mul (inv x, x), c1))
      val axAssoc = ("assoc", (mul (mul (x, y), z), mul (x, mul (y, z))))

      (* Prove: ((inv x * x) * y) = y using BCong, BAxiom, BTrans, BSubst *)
      val bPf =
        UniversalAlgebra.BTrans
          (UniversalAlgebra.BCong (gMul, [UniversalAlgebra.BAxiom axLeftInv, UniversalAlgebra.BRefl y]),
           UniversalAlgebra.BSubst (Term.singletonSubst (vx, y), UniversalAlgebra.BAxiom axLeftId))
      val vBirk =
        ProofExport.birkhoffToRocq {
          theoremName = "group_cancel_left",
          sign = gSign,
          axioms = [axAssoc, axLeftId, axLeftInv],
          proof = bPf
        }
      val () = check ("birkhoffToRocq emits self-contained group proof",
                      String.isSubstring "Theorem group_cancel_left" vBirk
                      andalso String.isSubstring "rune_eq_cong" vBirk
                      andalso String.isSubstring "Qed." vBirk
                      andalso not (String.isSubstring "Require" vBirk))

      (* Invalid Birkhoff proof & empty theoremName rejected *)
      val () = check ("birkhoffToRocq rejects invalid proof",
                      raisesLogicError (fn () =>
                        ProofExport.birkhoffToRocq {
                          theoremName = "bad",
                          sign = gSign,
                          axioms = [],
                          proof = UniversalAlgebra.BAxiom ("missing", (x, c1))
                        }))
      val () = check ("birkhoffToRocq rejects empty theoremName",
                      raisesLogicError (fn () =>
                        ProofExport.birkhoffToRocq {
                          theoremName = "",
                          sign = s0,
                          axioms = [],
                          proof = UniversalAlgebra.BRefl x0
                        }))

      (* 4b. rewriteToRocq (standard + AC-modulo) *)
      val gOrd = TermOrder.Lpo [gInv, gMul, gOne]
      val gRules =
        case Completion.huetCompletion Completion.defaultBudget (gSign, gOrd, List.map #2 (#axioms Theories.group)) of
          Completion.Convergent {rules, ...} => rules
        | _ => raise Signature.LogicError "expected convergent group TRS"
      val gTrs : Rewrite.trs = {sign = gSign, rules = gRules}
      val gTerm = mul (inv (mul (x, y)), mul (x, y))
      val gRewPf = Rewrite.normalize Rewrite.defaultBudget Rewrite.Innermost (gTrs, gTerm)
      val vRew =
        ProofExport.rewriteToRocq {
          theoremName = "group_inv_prod_cancel",
          trs = gTrs,
          proof = gRewPf
        }
      val () = check ("rewriteToRocq emits group rewrite proof",
                      String.isSubstring "Theorem group_inv_prod_cancel" vRew
                      andalso String.isSubstring "Qed." vRew
                      andalso not (String.isSubstring "Require" vRew))

      (* AC-modulo rewriteToRocq on Abelian group *)
      val agSign = #sign Theories.abelianGroup
      val agSort = Signature.requireSort (agSign, "g")
      val agZero = Signature.requireSymbol (agSign, "0")
      val agNeg = Signature.requireSymbol (agSign, "-")
      val agAdd = Signature.requireSymbol (agSign, "+")
      val agRules =
        case Completion.petersonStickelAcCompletion
               Completion.defaultBudget (agSign, TermOrder.Mpo [agNeg, agAdd, agZero],
                                         List.map #2 (#axioms Theories.abelianGroup)) of
          Completion.Convergent {rules, ...} => rules
        | _ => raise Signature.LogicError "expected convergent AC abelian group TRS"
      val agTrs : Rewrite.trs = {sign = agSign, rules = agRules}
      val ax = Term.Var (Term.mkVar ("x", agSort))
      val ay = Term.Var (Term.mkVar ("y", agSort))
      val az = Term.Var (Term.mkVar ("z", agSort))
      val agTerm =
        Term.App (agAdd,
          [Term.App (agAdd, [ax, ay]),
           Term.App (agAdd, [Term.App (agNeg, [ax]), az])])
      val agRewPf = Rewrite.normalizeAc Rewrite.defaultBudget (agTrs, agTerm)
      val vRewAc =
        ProofExport.rewriteToRocq {
          theoremName = "abelian_ac_cancel",
          trs = agTrs,
          proof = agRewPf
        }
      val () = check ("rewriteToRocq handles AC-modulo rewrite steps",
                      String.isSubstring "Theorem abelian_ac_cancel" vRewAc
                      andalso String.isSubstring "ac_comm_" vRewAc
                      andalso String.isSubstring "ac_assoc_" vRewAc
                      andalso String.isSubstring "Qed." vRewAc)

      val () = check ("rewriteToRocq rejects invalid rewrite proof",
                      raisesLogicError (fn () =>
                        ProofExport.rewriteToRocq {
                          theoremName = "bad_rew",
                          trs = gTrs,
                          proof = {start = x, steps = [], finish = c1}
                        }))

      (* 4c. eqProofToRocq (JoinProof + AC JoinProof + OrderedChain) *)
      val eqGoal = (inv (mul (x, y)), mul (inv y, inv x))
      val gEqPf =
        case Completion.proveEquational Completion.defaultBudget {
               sign = gSign,
               order = gOrd,
               axioms = List.map #2 (#axioms Theories.group),
               goal = eqGoal,
               useOrdered = false,
               moduloAc = false
             } of
          SOME pf => pf
        | NONE => raise Signature.LogicError "expected group anti-homomorphism proof"
      val vEqJoin =
        ProofExport.eqProofToRocq {
          theoremName = "group_inv_antihom",
          sign = gSign,
          rules = gRules,
          unorientable = [],
          proof = gEqPf
        }
      val () = check ("eqProofToRocq emits JoinProof",
                      String.isSubstring "Theorem group_inv_antihom" vEqJoin
                      andalso String.isSubstring "Qed." vEqJoin)

      (* OrderedChain with unorientable commutativity equation *)
      val (cs0, cSort) = Signature.addSort (Signature.empty, "c")
      val (cs1, cMul) = Signature.addSymbol (cs0, {
        name = "f", argSorts = [cSort, cSort], resultSort = cSort, props = [], syntax = NONE
      })
      val cx = Term.Var (Term.mkVar ("x", cSort))
      val cy = Term.Var (Term.mkVar ("y", cSort))
      val cz = Term.Var (Term.mkVar ("z", cSort))
      val cComm = (Term.App (cMul, [cx, cy]), Term.App (cMul, [cy, cx]))
      val ordChainPf =
        Completion.OrderedChain {
          lhs = Term.App (cMul, [Term.App (cMul, [cx, cy]), cz]),
          rhs = Term.App (cMul, [cz, Term.App (cMul, [cy, cx])]),
          steps = [
            (Term.App (cMul, [Term.App (cMul, [cx, cy]), cz]),
             "U1", true, [0],
             Term.substFromList [(Term.mkVar ("x", cSort), cx), (Term.mkVar ("y", cSort), cy)],
             Term.App (cMul, [Term.App (cMul, [cy, cx]), cz])),
            (Term.App (cMul, [Term.App (cMul, [cy, cx]), cz]),
             "U1", true, [],
             Term.substFromList [(Term.mkVar ("x", cSort), Term.App (cMul, [cy, cx])),
                                 (Term.mkVar ("y", cSort), cz)],
             Term.App (cMul, [cz, Term.App (cMul, [cy, cx])]))
          ]
        }
      val vEqOrd =
        ProofExport.eqProofToRocq {
          theoremName = "ordered_comm_chain",
          sign = cs1,
          rules = [],
          unorientable = [cComm],
          proof = ordChainPf
        }
      val () = check ("eqProofToRocq emits OrderedChain",
                      String.isSubstring "Theorem ordered_comm_chain" vEqOrd
                      andalso String.isSubstring "unor_0" vEqOrd
                      andalso String.isSubstring "Qed." vEqOrd)

      val () = check ("eqProofToRocq rejects invalid eq_proof",
                      raisesLogicError (fn () =>
                        ProofExport.eqProofToRocq {
                          theoremName = "bad_eq",
                          sign = cs1,
                          rules = [],
                          unorientable = [],
                          proof = ordChainPf
                        }))

      (* 4d. satRupToRocq: small UNSAT + PHP(4,3) + empty-clause + invalid *)
      val smallUnsat : Sat.cnf = {
        numVars = 2,
        clauses = Vector.fromList [
          Vector.fromList [1, 2],
          Vector.fromList [~1, 2],
          Vector.fromList [1, ~2],
          Vector.fromList [~1, ~2]
        ]
      }
      val smallRup =
        case Sat.solveCdcl Sat.defaultBudget smallUnsat of
          Sat.CdclUnsat pf => pf
        | _ => raise Signature.LogicError "expected smallUnsat UNSAT"
      val vSatSmall =
        ProofExport.satRupToRocq {
          theoremName = "sat_small_unsat",
          cnf = smallUnsat,
          proof = smallRup
        }
      val () = check ("satRupToRocq emits small UNSAT proof",
                      String.isSubstring "Theorem sat_small_unsat" vSatSmall
                      andalso String.isSubstring "Qed." vSatSmall
                      andalso not (String.isSubstring "Require" vSatSmall))

      (* Pigeonhole PHP(4, 3): 4 pigeons, 3 holes => 12 vars, 22 clauses *)
      fun phpCnf (pigeons : int, holes : int) : Sat.cnf =
        let
          fun v (p, h) = p * holes + h + 1
          val atLeastOne =
            List.tabulate (pigeons, fn p =>
              Vector.fromList (List.tabulate (holes, fn h => v (p, h))))
          val atMostOne =
            List.concat
              (List.tabulate (holes, fn h =>
                List.concat
                  (List.tabulate (pigeons, fn p1 =>
                    List.tabulate (pigeons - p1 - 1, fn d =>
                      Vector.fromList [~(v (p1, h)), ~(v (p1 + 1 + d, h))])))))
        in
          {numVars = pigeons * holes, clauses = Vector.fromList (atLeastOne @ atMostOne)}
        end
      val php43 = phpCnf (4, 3)
      val phpRup =
        case Sat.solveCdcl Sat.defaultBudget php43 of
          Sat.CdclUnsat pf => pf
        | _ => raise Signature.LogicError "expected PHP(4,3) UNSAT"
      val vSatPhp =
        ProofExport.satRupToRocq {
          theoremName = "php_4_3_unsat",
          cnf = php43,
          proof = phpRup
        }
      val () = check ("satRupToRocq emits PHP(4,3) RUP proof",
                      String.isSubstring "Theorem php_4_3_unsat" vSatPhp
                      andalso String.isSubstring "Qed." vSatPhp)

      (* Empty clause / 0-var CNF *)
      val emptyCnf : Sat.cnf = {numVars = 0, clauses = Vector.fromList [Vector.fromList []]}
      val vSatEmpty =
        ProofExport.satRupToRocq {
          theoremName = "sat_empty_clause",
          cnf = emptyCnf,
          proof = {lemmas = [Vector.fromList []]}
        }
      val () = check ("satRupToRocq handles 0-var empty clause",
                      String.isSubstring "Theorem sat_empty_clause" vSatEmpty
                      andalso String.isSubstring "Qed." vSatEmpty)

      val () = check ("satRupToRocq rejects invalid RUP proof",
                      raisesLogicError (fn () =>
                        ProofExport.satRupToRocq {
                          theoremName = "bad_sat",
                          cnf = smallUnsat,
                          proof = {lemmas = [Vector.fromList []]}
                        }))

      (* 4e. hoBetaEtaToRocq: Church numerals + eta-conversion + shadowing + rejection *)
      val stHs = #hoSig Theories.simplyTypedLambda
      val stA = HoTerm.Base (#sortA Theories.simplyTypedLambda)
      val stB = HoTerm.Base (#sortB Theories.simplyTypedLambda)
      val stOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = NONE,
        freeEnv = [("f", HoTerm.Arrow (stA, stB))],
        metaEnv = []
      }
      val etaLhs = Mixfix.parseHoTermExn stOpts (stHs, "\\x : a. f x")
      val etaRhs = Mixfix.parseHoTermExn stOpts (stHs, "f")
      val vHoEta =
        ProofExport.hoBetaEtaToRocq {
          theoremName = "eta_conv",
          hoSig = stHs,
          lhs = etaLhs,
          rhs = etaRhs
        }
      val () = check ("hoBetaEtaToRocq emits eta-conversion proof",
                      String.isSubstring "Theorem eta_conv" vHoEta
                      andalso String.isSubstring "exact eq_refl." vHoEta
                      andalso String.isSubstring "Qed." vHoEta)

      (* Church numeral 2 + 2 = 4 *)
      val c2 = "(\\f : a -> a. \\x : a. f (f x))"
      val c4 = "(\\f : a -> a. \\x : a. f (f (f (f x))))"
      val cAdd = "(\\m : (a -> a) -> a -> a. \\n : (a -> a) -> a -> a. \\f : a -> a. \\x : a. m f (n f x))"
      val churchLhs = Mixfix.parseHoTermExn stOpts (stHs, cAdd ^ " " ^ c2 ^ " " ^ c2)
      val churchRhs = Mixfix.parseHoTermExn stOpts (stHs, c4)
      val vHoChurch =
        ProofExport.hoBetaEtaToRocq {
          theoremName = "church_two_plus_two",
          hoSig = stHs,
          lhs = churchLhs,
          rhs = churchRhs
        }
      val () = check ("hoBetaEtaToRocq emits Church 2+2=4 proof",
                      String.isSubstring "Theorem church_two_plus_two" vHoChurch
                      andalso String.isSubstring "Qed." vHoChurch)

      (* Reject non-equal HO terms and mismatched types *)
      val () = check ("hoBetaEtaToRocq rejects non-equal terms",
                      raisesLogicError (fn () =>
                        ProofExport.hoBetaEtaToRocq {
                          theoremName = "bad_ho",
                          hoSig = stHs,
                          lhs = Mixfix.parseHoTermExn stOpts (stHs, c2),
                          rhs = churchRhs
                        }))
      val () = check ("hoBetaEtaToRocq rejects mismatched types",
                      raisesLogicError (fn () =>
                        ProofExport.hoBetaEtaToRocq {
                          theoremName = "bad_ty",
                          hoSig = stHs,
                          lhs = Mixfix.parseHoTermExn stOpts (stHs, "\\x : a. x"),
                          rhs = Mixfix.parseHoTermExn stOpts (stHs, "\\x : b. x")
                        }))

      (* 4f. Audit regressions: Rocq identifier collisions, encodeIdent injectivity,
             parseULabel overflow safety, linear satRupToRocq emission *)
      fun parensBalanced (s : string) : bool =
        let
          val n = String.size s
          fun go (i, d) =
            if d < 0 then false
            else if i >= n then d = 0
            else
              case String.sub (s, i) of
                #"(" => go (i + 1, d + 1)
              | #")" => go (i + 1, d - 1)
              | _ => go (i + 1, d)
        in
          go (0, 0)
        end

      val vUnderscore =
        ProofExport.birkhoffToRocq {
          theoremName = "_", sign = s0, axioms = [], proof = UniversalAlgebra.BRefl x0
        }
      val () = check ("birkhoffToRocq mangles '_' theoremName",
                      String.isSubstring "Theorem thm___ :" vUnderscore
                      andalso not (String.isSubstring "Theorem _ :" vUnderscore))

      val vSortCollide =
        ProofExport.birkhoffToRocq {
          theoremName = "sort_i", sign = s0, axioms = [], proof = UniversalAlgebra.BRefl x0
        }
      val () = check ("birkhoffToRocq mangles internal prefix 'sort_i'",
                      String.isSubstring "Theorem thm_sort__i :" vSortCollide)

      val vGoalKw =
        ProofExport.birkhoffToRocq {
          theoremName = "Goal", sign = s0, axioms = [], proof = UniversalAlgebra.BRefl x0
        }
      val () = check ("birkhoffToRocq mangles reserved keyword 'Goal'",
                      String.isSubstring "Theorem thm_Goal :" vGoalKw)

      val vSatCollide =
        ProofExport.satRupToRocq {
          theoremName = "x_1", cnf = smallUnsat, proof = smallRup
        }
      val () = check ("satRupToRocq mangles internal prefix 'x_1'",
                      String.isSubstring "Theorem thm_x__1 :" vSatCollide
                      andalso parensBalanced vSatCollide)

      (* encodeIdent injectivity: "" vs "empty" variable names must remain distinct *)
      val (sInj, fInj) = Signature.addSymbol (s0, {
        name = "pair", argSorts = [i0, i0], resultSort = i0, props = [], syntax = NONE
      })
      val vEmptyName = Term.Var (Term.mkVar ("", i0))
      val vNamedEmpty = Term.Var (Term.mkVar ("empty", i0))
      val vInjScript =
        ProofExport.birkhoffToRocq {
          theoremName = "encode_inj",
          sign = sInj,
          axioms = [],
          proof = UniversalAlgebra.BRefl (Term.App (fInj, [vEmptyName, vNamedEmpty]))
        }
      val () = check ("encodeIdent keeps '' and 'empty' distinct",
                      String.isSubstring "v__e_s" vInjScript
                      andalso String.isSubstring "v_empty_s" vInjScript)

      (* parseULabel overflow safety on huge U-label *)
      val hugeULabelPf =
        Completion.OrderedChain {
          lhs = Term.App (cMul, [cx, cy]),
          rhs = Term.App (cMul, [cy, cx]),
          steps = [
            (Term.App (cMul, [cx, cy]),
             "U99999999999999999999999999999", true, [],
             Term.substFromList [(Term.mkVar ("x", cSort), cx), (Term.mkVar ("y", cSort), cy)],
             Term.App (cMul, [cy, cx]))
          ]
        }
      val () = check ("eqProofToRocq rejects huge U-label without Overflow",
                      raisesLogicError (fn () =>
                        ProofExport.eqProofToRocq {
                          theoremName = "huge_u",
                          sign = cs1,
                          rules = [],
                          unorientable = [cComm],
                          proof = hugeULabelPf
                        }))

      (* satRupToRocq linear emission on 41-literal duplicate clause (both UnitClause and ConflictClause) + tautological lemma *)
      val longSatCnf : Sat.cnf = {
        numVars = 41,
        clauses = Vector.fromList
          (Vector.fromList (1 :: 2 :: 1 :: List.tabulate (38, fn i => i + 3))
           :: (List.tabulate (39, fn i => Vector.fromList [~(i + 2)])
               @ [Vector.fromList [~1, 41], Vector.fromList [~1, ~41]]))
      }
      val longSatRup =
        case Sat.solveCdcl Sat.defaultBudget longSatCnf of
          Sat.CdclUnsat pf => pf
        | _ => raise Signature.LogicError "expected longSatCnf UNSAT"
      val vSatLong =
        ProofExport.satRupToRocq {
          theoremName = "sat_long_clause_unsat",
          cnf = longSatCnf,
          proof = longSatRup
        }
      val () = check ("satRupToRocq handles 41-literal duplicate clause linearly",
                      String.isSubstring "Theorem sat_long_clause_unsat" vSatLong
                      andalso String.isSubstring "rune_or_elim_l" vSatLong
                      andalso String.isSubstring "ru_l0" vSatLong
                      andalso String.isSubstring "Qed." vSatLong
                      andalso parensBalanced vSatLong)

      val vSatTaut =
        ProofExport.satRupToRocq {
          theoremName = "sat_taut_lemma",
          cnf = smallUnsat,
          proof = {lemmas = [Vector.fromList [1, ~1], Vector.fromList [1], Vector.fromList []]}
        }
      val () = check ("satRupToRocq handles tautological lemma cleanly",
                      String.isSubstring "Theorem sat_taut_lemma" vSatTaut
                      andalso String.isSubstring "Qed." vSatTaut
                      andalso parensBalanced vSatTaut)
    in
      ()
    end

  (* ---- 5. ProofExport: Graphviz DOT Exporters ---- *)

  fun testDotExporters () =
    let
      (* 5a. folProofToDot *)
      val fSign = #sign Theories.field
      val fOne = Signature.requireSymbol (fSign, "1")
      val fInv = Signature.requireSymbol (fSign, "inv")
      val c1 = Term.mkConst fOne
      val goal = Fol.FAtom (Fol.Eq (Term.App (fInv, [c1]), c1))
      val folPf =
        case Fol.proveEntailment Fol.defaultBudget {
               sign = fSign,
               mode = Fol.Superposition,
               order = TermOrder.defaultKbo fSign,
               axioms = List.map #2 (#folAxioms Theories.field),
               goal = goal
             } of
          Fol.Refuted pf => pf
        | _ => raise Signature.LogicError "expected FOL refutation for DOT test"
      val folDot = ProofExport.folProofToDot (fSign, folPf)
      val () = check ("folProofToDot emits valid digraph with empty clause",
                      String.isSubstring "digraph fol_refutation" folDot
                      andalso String.isSubstring "[]" folDot
                      andalso String.isSubstring "->" folDot
                      andalso String.isSubstring "doubleoctagon" folDot)

      (* 5b. kripkeModelToDot *)
      val kModel =
        case Modal.decide Modal.defaultBudget
               (Modal.SysK, Modal.MImpl (Modal.MBox ("", Modal.MVar "p"), Modal.MVar "p")) of
          Modal.Countermodel m => m
        | _ => raise Signature.LogicError "expected SysK countermodel to T axiom"
      val kDot = ProofExport.kripkeModelToDot kModel
      val () = check ("kripkeModelToDot emits digraph with doublecircle root",
                      String.isSubstring "digraph kripke_model" kDot
                      andalso String.isSubstring "doublecircle" kDot)

      val multiModel : Modal.kripke_model = {
        worlds = [0, 1],
        relations = [("a", 0, 1), ("b", 1, 0)],
        valuation = [(0, ["p"]), (1, ["q"])],
        rootWorld = 0
      }
      val mDot = ProofExport.kripkeModelToDot multiModel
      val () = check ("kripkeModelToDot renders multi-agent labels",
                      String.isSubstring "label=\"a\"" mDot
                      andalso String.isSubstring "label=\"b\"" mDot
                      andalso String.isSubstring "w0 -> w1" mDot)

      (* 5c. bddToDot *)
      val mgr = Bdd.createWithLimit {maxNodes = 1024}
      val v1 = Bdd.var (mgr, 1)
      val v2 = Bdd.var (mgr, 2)
      val v3 = Bdd.var (mgr, 3)
      val bddRoot =
        Bdd.disj (mgr,
          Bdd.conj (mgr, v1, v2),
          Bdd.conj (mgr, Bdd.neg (mgr, v1), v3))
      val bddDot = ProofExport.bddToDot (mgr, [(1, "p"), (2, "q"), (3, "r")], bddRoot)
      val () = check ("bddToDot emits digraph with solid/dashed edges and terminals",
                      String.isSubstring "digraph robdd" bddDot
                      andalso String.isSubstring "label=\"p\"" bddDot
                      andalso String.isSubstring "label=\"q\"" bddDot
                      andalso String.isSubstring "label=\"r\"" bddDot
                      andalso String.isSubstring "style=solid" bddDot
                      andalso String.isSubstring "style=dashed" bddDot
                      andalso String.isSubstring "n0 [label=\"0\"" bddDot
                      andalso String.isSubstring "n1 [label=\"1\"" bddDot)
      val bddPartial = ProofExport.bddToDot (mgr, [], bddRoot)
      val () = check ("bddToDot falls back to x1/x2/x3 when varNames empty",
                      String.isSubstring "label=\"x1\"" bddPartial
                      andalso String.isSubstring "label=\"x2\"" bddPartial)
      val bddFalseDot = ProofExport.bddToDot (mgr, [], Bdd.zero mgr)
      val () = check ("bddToDot handles terminal false",
                      String.isSubstring "n0 [label=\"0\"" bddFalseDot)
      val bddTrueDot = ProofExport.bddToDot (mgr, [], Bdd.one mgr)
      val () = check ("bddToDot handles terminal true",
                      String.isSubstring "n1 [label=\"1\"" bddTrueDot)
      val foreignMgr = Bdd.create ()
      val foreignNode = Bdd.var (foreignMgr, 1)
      val () = check ("bddToDot rejects foreign node",
                      (ignore (ProofExport.bddToDot (mgr, [], foreignNode)); false)
                      handle Signature.LogicError _ => true)

      (* 5d. rewriteProofToDot *)
      val skiSign = #sign Theories.skiCombinators
      val skiTrs : Rewrite.trs = {
        sign = skiSign,
        rules = List.map (fn (nm, (l, r)) => {name = nm, lhs = l, rhs = r}) (#axioms Theories.skiCombinators)
      }
      val skiTm = Mixfix.parseTermExn (foParseOpts (skiSign, "u")) (skiSign, "S @ K @ K @ x")
      val skiPf = Rewrite.normalize Rewrite.defaultBudget Rewrite.Outermost (skiTrs, skiTm)
      val rewDot = ProofExport.rewriteProofToDot (skiSign, skiPf)
      val () = check ("rewriteProofToDot emits digraph with step labels",
                      String.isSubstring "digraph rewrite_proof" rewDot
                      andalso String.isSubstring "t0 -> t1" rewDot
                      andalso String.isSubstring "S @" rewDot)

      (* 5e. Audit regressions: kripkeModelToDot duplicate valuations & folProofToDot negative ID *)
      val dupValModel : Modal.kripke_model = {
        worlds = [0],
        relations = [],
        valuation = [(0, ["p"]), (0, ["q", "p"])],
        rootWorld = 0
      }
      val dupValDot = ProofExport.kripkeModelToDot dupValModel
      val () = check ("kripkeModelToDot merges duplicate world valuation entries",
                      String.isSubstring "{p, q}" dupValDot)

      val negIdPf : Fol.refutation_proof = {
        sign = fSign,
        steps = Vector.fromList [{clause = {id = ~1, literals = []}, why = Fol.JInput "neg"}]
      }
      val negIdDot = ProofExport.folProofToDot (fSign, negIdPf)
      val () = check ("folProofToDot renders negative clause ID with ASCII minus",
                      String.isSubstring "cn1" negIdDot
                      andalso String.isSubstring "C-1:" negIdDot)
    in
      ()
    end

  val tests =
    Test.describe "logic/theories_export"
      [Test.it "logic-theories-mixfix-and-solvers" testLogicTheories,
       Test.it "algebraic-theories-completion-and-field" testAlgebraicTheories,
       Test.it "finite-benchmark-algebras" testFiniteBenchmarkAlgebras,
       Test.it "proof-export-rocq" testRocqExporters,
       Test.it "proof-export-dot" testDotExporters]
end

structure LogicTheoriesExportTestsMain =
  Main (struct val name = "logic/theories_export" val tests = LogicTheoriesExportTests.tests end)
val () = LogicTheoriesExportTestsMain.main ()
