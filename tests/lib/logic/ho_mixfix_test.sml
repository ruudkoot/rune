(* libraries: test/unit unicode pretty digest source logic *)
(* Milestones M2-M3 unit test suite: HoTerm and Mixfix (docs/plans/lib/logic.md). *)
structure LogicHoMixfixTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun isParsed (Mixfix.Parsed _) = true
    | isParsed (Mixfix.ParseFailed _) = false

  fun isSyntaxError (Mixfix.ParseFailed (Mixfix.SyntaxError _)) = true
    | isSyntaxError _ = false

  fun isAmbiguous (Mixfix.ParseFailed (Mixfix.AmbiguousParse {readings, ...})) =
        List.length readings >= 2
    | isAmbiguous _ = false

  fun isLimitExceeded (Mixfix.ParseFailed (Mixfix.LimitExceeded _)) = true
    | isLimitExceeded _ = false

  fun allDistinct (xs : string list) : bool =
    case xs of
      [] => true
    | x :: rest => not (List.exists (fn y => x = y) rest) andalso allDistinct rest

  fun repeatStr (n : int, s : string) : string =
    let
      fun go (0, acc) = String.concat acc
        | go (k, acc) = go (k - 1, s :: acc)
    in
      go (n, [])
    end

  (* Unicode strings constructed via Utf8.encode to preserve pure 7-bit ASCII source *)
  val uNot : string = Utf8.encode 0x00AC
  val uAnd : string = Utf8.encode 0x2227
  val uOr : string = Utf8.encode 0x2228
  val uImp : string = Utf8.encode 0x2192
  val uIff : string = Utf8.encode 0x2194
  val uBot : string = Utf8.encode 0x22A5
  val uForall : string = Utf8.encode 0x2200
  val uExists : string = Utf8.encode 0x2203
  val uLambda : string = Utf8.encode 0x03BB

  (* ---- 1. HoTerm: Types, Signatures & Validation ---- *)

  fun testHoTypesAndSignatures () =
    let
      val () = check ("maxBetaSteps = 200000", HoTerm.maxBetaSteps = 200000)

      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, cSym) = Signature.addSymbol (s1, {
        name = "c", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s3, fSym) = Signature.addSymbol (s2, {
        name = "f", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft))
      })
      val (s4, pSym) = Signature.addSymbol (s3, {
        name = "P", argSorts = [iSort], resultSort = oSort, props = [], syntax = NONE
      })

      val tyI = HoTerm.Base iSort
      val tyO = HoTerm.Base oSort
      val tyII = HoTerm.Arrow (tyI, tyI)
      val tyIII = HoTerm.mkArrow ([tyI, tyI], tyI)
      val tyIO = HoTerm.mkArrow ([tyI], tyO)
      val tyBinder = HoTerm.Arrow (tyIO, tyO)

      val () = check ("mkArrow empty", HoTerm.mkArrow ([], tyI) = tyI)
      val () = check ("mkArrow right-assoc", tyIII = HoTerm.Arrow (tyI, HoTerm.Arrow (tyI, tyI)))
      val () = check ("splitArrow base", HoTerm.splitArrow tyI = ([], tyI))
      val () = check ("splitArrow binary", HoTerm.splitArrow tyIII = ([tyI, tyI], tyI))
      val () = check ("splitArrow binder", HoTerm.splitArrow tyBinder = ([tyIO], tyO))

      val () = check ("compareTy refl", HoTerm.compareTy (tyIII, tyIII) = EQUAL)
      val () = check ("compareTy base < arrow", HoTerm.compareTy (tyI, tyII) = LESS)
      val () = check ("compareTy arrow > base", HoTerm.compareTy (tyII, tyI) = GREATER)
      val () = check ("compareTy i < o", HoTerm.compareTy (tyI, tyO) = LESS)
      val () = check ("compareTy arrow domain", HoTerm.compareTy (tyII, HoTerm.Arrow (tyO, tyI)) = LESS)

      (* Lift FO signature *)
      val hs0 = HoTerm.fromFoSig s4
      val () = check ("foSig matches", Signature.fingerprint (HoTerm.foSig hs0) = Signature.fingerprint s4)
      val () = check ("lifted 3 consts", List.length (HoTerm.consts hs0) = 3)
      val cHo = HoTerm.requireConst (hs0, "c")
      val fHo = HoTerm.requireConst (hs0, "f")
      val pHo = HoTerm.requireConst (hs0, "P")
      val () = check ("lifted consts order", HoTerm.consts hs0 = [cHo, fHo, pHo])
      val () = check ("lifted c ty", #ty (HoTerm.constInfo (hs0, cHo)) = tyI)
      val () = check ("lifted f ty", #ty (HoTerm.constInfo (hs0, fHo)) = tyIII)
      val () = check ("lifted f syntax preserved", Option.isSome (#syntax (HoTerm.constInfo (hs0, fHo))))
      val () = check ("lifted P ty", #ty (HoTerm.constInfo (hs0, pHo)) = tyIO)
      val () = check ("compareSym order", HoTerm.compareSym (cHo, fHo) = LESS)
      val () = check ("findConst missing", not (Option.isSome (HoTerm.findConst (hs0, "nope"))))
      val () = check ("requireConst missing raises",
                      raisesLogicError (fn () => HoTerm.requireConst (hs0, "nope")))

      (* addSort + addConst + persistence *)
      val (hs1, kSort) = HoTerm.addSort (hs0, "k")
      val () = check ("addSort visible in hs1",
                      Signature.findSort (HoTerm.foSig hs1, "k") = SOME kSort)
      val () = check ("hs0 persistent",
                      not (Option.isSome (Signature.findSort (HoTerm.foSig hs0, "k"))))

      val (hs2, forallId) = HoTerm.addConst (hs1, {
        name = "forall",
        ty = tyBinder,
        syntax = NONE,
        binder = SOME {
          keyword = "forall",
          unicodeKeyword = SOME uForall,
          separator = ".",
          precedence = 10
        }
      })
      val () = check ("forall declared", HoTerm.findConst (hs2, "forall") = SOME forallId)
      val () = check ("forall binder stored",
                      Option.isSome (#binder (HoTerm.constInfo (hs2, forallId))))
      val () = check ("hs1 persistent", not (Option.isSome (HoTerm.findConst (hs1, "forall"))))

      (* addConst negative validation *)
      val (_, foreignSort) = Signature.addSort (Signature.empty, "foreign")
      val (_, foreignSort2) = Signature.addSort (Signature.empty, "foreign2")
      val _ = foreignSort
      val (sOther0, _) = Signature.addSort (Signature.empty, "s0")
      val (sOther1, _) = Signature.addSort (sOther0, "s1")
      val (sOther2, _) = Signature.addSort (sOther1, "s2")
      val (_, missingSortId) = Signature.addSort (sOther2, "s3")
      val _ = foreignSort2

      val () = check ("reject empty const name",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {name = "", ty = tyI, syntax = NONE, binder = NONE})))
      val () = check ("reject duplicate const name",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {name = "f", ty = tyI, syntax = NONE, binder = NONE})))
      val () = check ("reject unknown sort in ty",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {
                          name = "badSort", ty = HoTerm.Base missingSortId,
                          syntax = NONE, binder = NONE
                        })))
      val () = check ("reject mixfix hole mismatch",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {
                          name = "badSyn", ty = tyIO,
                          syntax = SOME (Signature.infixSpec ("@@", 50, Signature.AssocLeft)),
                          binder = NONE
                        })))
      val () = check ("reject binder with non-HO type (Base)",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {
                          name = "badB1", ty = tyO, syntax = NONE,
                          binder = SOME {keyword = "Q", unicodeKeyword = NONE, separator = ".", precedence = 10}
                        })))
      val () = check ("reject binder with first-order Arrow",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {
                          name = "badB2", ty = tyIO, syntax = NONE,
                          binder = SOME {keyword = "Q", unicodeKeyword = NONE, separator = ".", precedence = 10}
                        })))
      val () = check ("reject binder with empty keyword",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {
                          name = "badB3", ty = tyBinder, syntax = NONE,
                          binder = SOME {keyword = "", unicodeKeyword = NONE, separator = ".", precedence = 10}
                        })))
      val () = check ("reject binder with empty separator",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {
                          name = "badB4", ty = tyBinder, syntax = NONE,
                          binder = SOME {keyword = "Q", unicodeKeyword = NONE, separator = "", precedence = 10}
                        })))
      val () = check ("reject binder with empty unicodeKeyword",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hs2, {
                          name = "badB5", ty = tyBinder, syntax = NONE,
                          binder = SOME {keyword = "Q", unicodeKeyword = SOME "", separator = ".", precedence = 10}
                        })))
      val _ = (cSym, fSym, pSym)
    in
      ()
    end

  (* ---- 2. HoTerm: Locally Nameless, Typechecking & Substitutions ---- *)

  fun testHoLocallyNamelessAndSubst () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, _) = Signature.addSymbol (s1, {
        name = "g", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s3, _) = Signature.addSymbol (s2, {
        name = "a", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val hs = HoTerm.fromFoSig s3
      val gId = HoTerm.requireConst (hs, "g")
      val aId = HoTerm.requireConst (hs, "a")

      val tyI = HoTerm.Base iSort
      val tyO = HoTerm.Base oSort
      val tyII = HoTerm.Arrow (tyI, tyI)

      val vx : HoTerm.ho_var = {name = "x", index = 0, ty = tyI}
      val vy : HoTerm.ho_var = {name = "y", index = 0, ty = tyI}
      val vz : HoTerm.ho_var = {name = "z", index = 0, ty = tyI}
      val vf : HoTerm.ho_var = {name = "f", index = 0, ty = tyII}
      val mvM : HoTerm.meta_var = {name = "M", index = 0, ty = tyI}
      val mvN : HoTerm.meta_var = {name = "N", index = 0, ty = tyII}

      val () = check ("compareVar order", HoTerm.compareVar (vx, vy) = LESS)
      val () = check ("compareMeta order", HoTerm.compareMeta (mvM, mvN) = LESS)

      (* mkApp / stripApp *)
      val appTm = HoTerm.mkApp (HoTerm.Const gId, [HoTerm.Free vx, HoTerm.Free vy])
      val (hdTm, argTms) = HoTerm.stripApp appTm
      val () = check ("stripApp head", HoTerm.alphaEqual (hdTm, HoTerm.Const gId))
      val () = check ("stripApp args len", List.length argTms = 2)
      val () = check ("mkApp o stripApp", HoTerm.alphaEqual (HoTerm.mkApp (hdTm, argTms), appTm))

      (* openTerm / closeTerm round-trip *)
      val closed1 = HoTerm.closeTerm (vx, appTm)
      val opened1 = HoTerm.openTerm (closed1, HoTerm.Free vx)
      val () = check ("open o close on appTm", HoTerm.alphaEqual (opened1, appTm))

      (* openTerm / closeTerm with nested lambda & dangling Bound *)
      val openBody = HoTerm.Lam ("w", tyI, HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Bound 1), HoTerm.Free vx))
      val closedOpen = HoTerm.closeTerm (vx, openBody)
      val reopenedOpen = HoTerm.openTerm (closedOpen, HoTerm.Free vx)
      val () = check ("open o close preserves dangling Bound",
                      HoTerm.alphaEqual (reopenedOpen, openBody))

      (* mkLam multi-binder *)
      val lamXY = HoTerm.mkLam ([vx, vy], appTm)
      val expectedLam =
        HoTerm.Lam ("x", tyI,
          HoTerm.Lam ("y", tyI,
            HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Bound 1), HoTerm.Bound 0)))
      val () = check ("mkLam structure", HoTerm.alphaEqual (lamXY, expectedLam))

      (* alphaEqual ignores display hints *)
      val idX = HoTerm.Lam ("x", tyI, HoTerm.Bound 0)
      val idY = HoTerm.Lam ("y", tyI, HoTerm.Bound 0)
      val idO = HoTerm.Lam ("x", tyO, HoTerm.Bound 0)
      val () = check ("alphaEqual ignores hints", HoTerm.alphaEqual (idX, idY))
      val () = check ("alphaEqual checks domain type", not (HoTerm.alphaEqual (idX, idO)))

      (* typeOf *)
      val () = check ("typeOf lamXY",
                      HoTerm.typeOf (hs, lamXY) = HoTerm.mkArrow ([tyI, tyI], tyI))
      val () = check ("typeOf rejects dangling Bound",
                      raisesLogicError (fn () => HoTerm.typeOf (hs, HoTerm.Bound 0)))
      val () = check ("typeOf rejects negative Bound",
                      raisesLogicError (fn () =>
                        HoTerm.typeOf (hs, HoTerm.Lam ("x", tyI, HoTerm.Bound (~1)))))
      val () = check ("typeOf rejects base application",
                      raisesLogicError (fn () =>
                        HoTerm.typeOf (hs, HoTerm.App (HoTerm.Const aId, HoTerm.Const aId))))
      val () = check ("typeOf rejects arg type mismatch",
                      raisesLogicError (fn () =>
                        HoTerm.typeOf (hs, HoTerm.App (HoTerm.Free vf, HoTerm.Free {name = "p", index = 0, ty = tyO}))))

      (* freeVars / metaVars *)
      val mixedTm =
        HoTerm.Lam ("x", tyI,
          HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Free vy),
                      HoTerm.App (HoTerm.Meta mvN, HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Bound 0), HoTerm.Meta mvM))))
      val fvs = HoTerm.freeVars mixedTm
      val mvs = HoTerm.metaVars mixedTm
      val () = check ("freeVars single y", List.length fvs = 1 andalso HoTerm.compareVar (List.hd fvs, vy) = EQUAL)
      val () = check ("metaVars sorted [M, N]",
                      List.length mvs = 2
                      andalso HoTerm.compareMeta (List.nth (mvs, 0), mvM) = EQUAL
                      andalso HoTerm.compareMeta (List.nth (mvs, 1), mvN) = EQUAL)

      (* Capture-avoiding substFree *)
      val underLam = HoTerm.Lam ("z", tyI, HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Free vx), HoTerm.Bound 0))
      val substRes = HoTerm.substFree (vx, HoTerm.Free vz, underLam)
      val expectedSubst = HoTerm.Lam ("z", tyI, HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Free vz), HoTerm.Bound 0))
      val () = check ("substFree avoids binder capture", HoTerm.alphaEqual (substRes, expectedSubst))
      val () = check ("substFree keeps free z free",
                      List.length (HoTerm.freeVars substRes) = 1
                      andalso HoTerm.compareVar (List.hd (HoTerm.freeVars substRes), vz) = EQUAL)

      (* meta_subst & composition *)
      val sub1 = HoTerm.extendMetaSubst (HoTerm.emptyMetaSubst, mvM, HoTerm.App (HoTerm.Meta mvN, HoTerm.Const aId))
      val sub2 = HoTerm.extendMetaSubst (HoTerm.emptyMetaSubst, mvN, idX)
      val comp = HoTerm.composeMetaSubst (sub2, sub1)
      val () = check ("lookupMetaSubst", Option.isSome (HoTerm.lookupMetaSubst (sub1, mvM)))
      val () = check ("metaSubstToList len", List.length (HoTerm.metaSubstToList comp) = 2)
      val testMetaTm = HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Meta mvM), HoTerm.App (HoTerm.Meta mvN, HoTerm.Free vx))
      val lhsComp = HoTerm.applyMetaSubst (comp, testMetaTm)
      val rhsComp = HoTerm.applyMetaSubst (sub2, HoTerm.applyMetaSubst (sub1, testMetaTm))
      val () = check ("composeMetaSubst law", HoTerm.alphaEqual (lhsComp, rhsComp))

      (* Exponential substitution bomb guard *)
      fun makeBomb (0, acc) = acc
        | makeBomb (k, acc) =
            makeBomb (k - 1, HoTerm.substFree (vx, HoTerm.App (HoTerm.App (HoTerm.Const gId, HoTerm.Free vx), HoTerm.Free vx), acc))
      val () = check ("substFree exponential bomb caught",
                      raisesLogicError (fn () => makeBomb (20, HoTerm.Free vx)))
    in
      ()
    end

  (* ---- 3. HoTerm: Beta & Beta-Eta Normalization ---- *)

  fun testHoBetaEtaNormalization () =
    let
      val (s0, uSort) = Signature.addSort (Signature.empty, "u")
      val hs = HoTerm.fromFoSig s0
      val tyU = HoTerm.Base uSort
      val tyUU = HoTerm.Arrow (tyU, tyU)
      val tyNat = HoTerm.Arrow (tyUU, tyUU)

      (* SKI combinators in simply-typed form *)
      val combI = HoTerm.Lam ("x", tyU, HoTerm.Bound 0)
      val combK = HoTerm.Lam ("x", tyU, HoTerm.Lam ("y", tyU, HoTerm.Bound 1))
      val combK2 = HoTerm.Lam ("x", tyUU, HoTerm.Lam ("y", tyU, HoTerm.Bound 1))
      val combS =
        HoTerm.Lam ("x", HoTerm.Arrow (tyU, tyUU),
          HoTerm.Lam ("y", tyUU,
            HoTerm.Lam ("z", tyU,
              HoTerm.App (HoTerm.App (HoTerm.Bound 2, HoTerm.Bound 0),
                          HoTerm.App (HoTerm.Bound 1, HoTerm.Bound 0)))))

      val va : HoTerm.ho_var = {name = "a", index = 0, ty = tyU}
      val vb : HoTerm.ho_var = {name = "b", index = 0, ty = tyU}
      val vf : HoTerm.ho_var = {name = "f", index = 0, ty = tyUU}
      val vg : HoTerm.ho_var = {name = "g", index = 0, ty = HoTerm.Arrow (tyU, tyUU)}

      val () = check ("I a -> a",
                      HoTerm.alphaEqual
                        (HoTerm.betaNormalize {maxSteps = 100} (HoTerm.App (combI, HoTerm.Free va)),
                         HoTerm.Free va))
      val () = check ("K a b -> a",
                      HoTerm.alphaEqual
                        (HoTerm.betaNormalize {maxSteps = 100}
                           (HoTerm.mkApp (combK, [HoTerm.Free va, HoTerm.Free vb])),
                         HoTerm.Free va))
      val skkA = HoTerm.mkApp (combS, [combK, combI, HoTerm.Free va])
      (* S : (u->u->u) -> (u->u) -> u -> u, K : u -> u -> u, I : u -> u => S K I a -> a *)
      val () = check ("S K I a -> a",
                      HoTerm.alphaEqual
                        (HoTerm.betaNormalize {maxSteps = 100} skkA,
                         HoTerm.Free va))
      val _ = combK2

      (* Church numerals: c_n = \f : u->u. \x : u. f^n x *)
      fun church (n : int) : HoTerm.t =
        let
          fun iter 0 = HoTerm.Bound 0
            | iter k = HoTerm.App (HoTerm.Bound 1, iter (k - 1))
        in
          HoTerm.Lam ("f", tyUU, HoTerm.Lam ("x", tyU, iter n))
        end

      val cAdd =
        HoTerm.Lam ("m", tyNat,
          HoTerm.Lam ("n", tyNat,
            HoTerm.Lam ("f", tyUU,
              HoTerm.Lam ("x", tyU,
                HoTerm.App (HoTerm.App (HoTerm.Bound 3, HoTerm.Bound 1),
                            HoTerm.App (HoTerm.App (HoTerm.Bound 2, HoTerm.Bound 1),
                                        HoTerm.Bound 0))))))

      val cMul =
        HoTerm.Lam ("m", tyNat,
          HoTerm.Lam ("n", tyNat,
            HoTerm.Lam ("f", tyUU,
              HoTerm.App (HoTerm.Bound 2, HoTerm.App (HoTerm.Bound 1, HoTerm.Bound 0)))))

      val twoPlusThree = HoTerm.betaNormalize {maxSteps = 500} (HoTerm.mkApp (cAdd, [church 2, church 3]))
      val () = check ("Church 2 + 3 = 5", HoTerm.alphaEqual (twoPlusThree, church 5))

      val twoTimesThree = HoTerm.betaNormalize {maxSteps = 500} (HoTerm.mkApp (cMul, [church 2, church 3]))
      val () = check ("Church 2 * 3 = 6", HoTerm.alphaEqual (twoTimesThree, church 6))

      (* Church exponentiation: exp m n = n m, well-typed at tyNat -> (tyNat -> tyNat) -> tyNat *)
      val cExp =
        HoTerm.Lam ("m", tyNat,
          HoTerm.Lam ("n", HoTerm.Arrow (tyNat, tyNat),
            HoTerm.App (HoTerm.Bound 0, HoTerm.Bound 1)))
      fun churchHigher (n : int) : HoTerm.t =
        let
          fun iter 0 = HoTerm.Bound 0
            | iter k = HoTerm.App (HoTerm.Bound 1, iter (k - 1))
        in
          HoTerm.Lam ("f", tyNat, HoTerm.Lam ("x", tyUU, iter n))
        end
      val twoPowThree = HoTerm.betaEtaNormalize {maxSteps = 500} (hs, HoTerm.mkApp (cExp, [church 2, churchHigher 3]))
      val () = check ("Church 2 ^ 3 = 8 (beta-eta well-typed)", HoTerm.alphaEqual (twoPowThree, church 8))

      (* maxSteps = 0 on normal vs reducible terms *)
      val () = check ("betaNormalize maxSteps=0 accepts normal term",
                      HoTerm.alphaEqual (HoTerm.betaNormalize {maxSteps = 0} (HoTerm.Free va), HoTerm.Free va))
      val () = check ("betaNormalize maxSteps=0 rejects redex",
                      raisesLogicError (fn () =>
                        HoTerm.betaNormalize {maxSteps = 0} (HoTerm.App (combI, HoTerm.Free va))))

      (* Beta-eta normalization *)
      val etaSimple = HoTerm.Lam ("x", tyU, HoTerm.App (HoTerm.Free vf, HoTerm.Bound 0))
      val () = check ("betaEta: \\x. f x -> f",
                      HoTerm.alphaEqual
                        (HoTerm.betaEtaNormalize {maxSteps = 100} (hs, etaSimple),
                         HoTerm.Free vf))
      val () = check ("betaEta maxSteps=0 rejects eta redex",
                      raisesLogicError (fn () =>
                        HoTerm.betaEtaNormalize {maxSteps = 0} (hs, etaSimple)))

      val etaDouble =
        HoTerm.Lam ("x", tyU,
          HoTerm.Lam ("y", tyU,
            HoTerm.App (HoTerm.App (HoTerm.Free vg, HoTerm.Bound 1), HoTerm.Bound 0)))
      val () = check ("betaEta: \\x y. g x y -> g",
                      HoTerm.alphaEqual
                        (HoTerm.betaEtaNormalize {maxSteps = 100} (hs, etaDouble),
                         HoTerm.Free vg))

      val noEta = HoTerm.Lam ("x", tyU, HoTerm.App (HoTerm.App (HoTerm.Free vg, HoTerm.Bound 0), HoTerm.Bound 0))
      val () = check ("betaEta does NOT contract \\x. g x x",
                      HoTerm.alphaEqual
                        (HoTerm.betaEtaNormalize {maxSteps = 100} (hs, noEta),
                         noEta))

      val betaBeforeEta =
        HoTerm.Lam ("x", tyU,
          HoTerm.App (HoTerm.Lam ("y", tyU, HoTerm.Bound 1), HoTerm.Bound 0))
      val () = check ("betaEta: \\x. (\\y. x) x -> \\x. x",
                      HoTerm.alphaEqual
                        (HoTerm.betaEtaNormalize {maxSteps = 100} (hs, betaBeforeEta),
                         combI))

      val church1Eta = HoTerm.betaEtaNormalize {maxSteps = 100} (hs, church 1)
      val () = check ("betaEta contracts Church 1 to \\f. f",
                      HoTerm.alphaEqual (church1Eta, HoTerm.Lam ("f", tyUU, HoTerm.Bound 0)))

      val church2Eta = HoTerm.betaEtaNormalize {maxSteps = 100} (hs, church 2)
      val () = check ("betaEta preserves Church 2", HoTerm.alphaEqual (church2Eta, church 2))

      (* Untyped diverging Omega = (\x. x x)(\x. x x) *)
      val halfOmega = HoTerm.Lam ("x", tyU, HoTerm.App (HoTerm.Bound 0, HoTerm.Bound 0))
      val omega = HoTerm.App (halfOmega, halfOmega)
      val () = check ("Omega stopped cleanly by maxSteps",
                      raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = 500} omega))

      (* Exponential size blowup bomb: (\x. g x x) composed 20 times -> 2^20 nodes *)
      val dupFn = HoTerm.Lam ("x", tyU, HoTerm.App (HoTerm.App (HoTerm.Free vg, HoTerm.Bound 0), HoTerm.Bound 0))
      fun chainDup (0, acc) = acc
        | chainDup (k, acc) = chainDup (k - 1, HoTerm.App (dupFn, acc))
      val () = check ("betaNormalize exponential node bomb stopped cleanly",
                      raisesLogicError (fn () =>
                        HoTerm.betaNormalize {maxSteps = 1000} (chainDup (20, HoTerm.Free va))))

      (* Normal-order K a Omega -> a in 1 step *)
      val kAOmega = HoTerm.mkApp (combK, [HoTerm.Free va, omega])
      val () = check ("normal-order K a Omega -> a",
                      HoTerm.alphaEqual (HoTerm.betaNormalize {maxSteps = 5} kAOmega, HoTerm.Free va))

      (* betaEtaNormalize rejects ill-typed Omega *)
      val () = check ("betaEtaNormalize rejects ill-typed Omega",
                      raisesLogicError (fn () => HoTerm.betaEtaNormalize {maxSteps = 100} (hs, omega)))
      val () = check ("betaNormalize rejects negative maxSteps",
                      raisesLogicError (fn () => HoTerm.betaNormalize {maxSteps = ~1} (HoTerm.Free va)))
    in
      ()
    end

  (* ---- 4. HoTerm: Lossless FO <-> HO Embeddings ---- *)

  fun testHoFoEmbeddings () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, zeroSym) = Signature.addSymbol (s1, {
        name = "0", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s3, addSym) = Signature.addSymbol (s2, {
        name = "add", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft))
      })
      val (s4, eqSym) = Signature.addSymbol (s3, {
        name = "eq", argSorts = [iSort, iSort], resultSort = oSort, props = [], syntax = NONE
      })

      val hs0 = HoTerm.fromFoSig s4
      val (hs1, extraHoConst) = HoTerm.addConst (hs0, {
        name = "extra", ty = HoTerm.Base iSort, syntax = NONE, binder = NONE
      })

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val fo1 = Term.App (eqSym, [Term.App (addSym, [Term.Var vx, Term.mkConst zeroSym]), Term.Var vy])
      val ho1 = HoTerm.fromFoTerm (hs1, fo1)

      val () = check ("fromFoTerm type matches", HoTerm.typeOf (hs1, ho1) = HoTerm.Base oSort)
      val () = check ("toFoTerm o fromFoTerm round-trip",
                      case HoTerm.toFoTerm (hs1, ho1) of
                        SOME back => Term.equal (back, fo1)
                      | NONE => false)

      val hoZero = HoTerm.fromFoTerm (hs1, Term.mkConst zeroSym)
      val () = check ("nullary const round-trip",
                      case HoTerm.toFoTerm (hs1, hoZero) of
                        SOME back => Term.equal (back, Term.mkConst zeroSym)
                      | NONE => false)

      (* Rejections of non-FO terms in toFoTerm *)
      val addHo = HoTerm.requireConst (hs1, "add")
      val () = check ("toFoTerm rejects Lam",
                      not (Option.isSome (HoTerm.toFoTerm (hs1, HoTerm.Lam ("x", HoTerm.Base iSort, HoTerm.Bound 0)))))
      val () = check ("toFoTerm rejects Bound",
                      not (Option.isSome (HoTerm.toFoTerm (hs1, HoTerm.Bound 0))))
      val () = check ("toFoTerm rejects Meta",
                      not (Option.isSome (HoTerm.toFoTerm (hs1, HoTerm.Meta {name = "M", index = 0, ty = HoTerm.Base iSort}))))
      val () = check ("toFoTerm rejects HO arrow var",
                      not (Option.isSome (HoTerm.toFoTerm (hs1, HoTerm.Free {name = "f", index = 0, ty = HoTerm.Arrow (HoTerm.Base iSort, HoTerm.Base iSort)}))))
      val () = check ("toFoTerm rejects unapplied binary FO const",
                      not (Option.isSome (HoTerm.toFoTerm (hs1, HoTerm.Const addHo))))
      val () = check ("toFoTerm rejects partially applied binary FO const",
                      not (Option.isSome (HoTerm.toFoTerm (hs1, HoTerm.App (HoTerm.Const addHo, hoZero)))))
      val () = check ("toFoTerm rejects non-FO HO const",
                      not (Option.isSome (HoTerm.toFoTerm (hs1, HoTerm.Const extraHoConst))))
      val () = check ("toFoTerm rejects ill-sorted arg",
                      not (Option.isSome
                        (HoTerm.toFoTerm (hs1,
                           HoTerm.mkApp (HoTerm.Const addHo,
                             [hoZero, HoTerm.Free {name = "p", index = 0, ty = HoTerm.Base oSort}])))))
    in
      ()
    end

  (* ---- 5. Mixfix: Full FO Operator Classes, Precedence, Associativity & Equations ---- *)

  fun testMixfixFoOperatorsAndEquations () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, bSort) = Signature.addSort (s0, "bool")

      val (s2, zero) = Signature.addSymbol (s1, {
        name = "0", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s3, one) = Signature.addSymbol (s2, {
        name = "1", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s4, add) = Signature.addSymbol (s3, {
        name = "add", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft))
      })
      val (s5, sub) = Signature.addSymbol (s4, {
        name = "sub", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("-", 50, Signature.AssocLeft))
      })
      val (s6, mul) = Signature.addSymbol (s5, {
        name = "mul", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("*", 60, Signature.AssocLeft))
      })
      val (s7, pow) = Signature.addSymbol (s6, {
        name = "pow", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("^", 75, Signature.AssocRight))
      })
      val (s8, eqOp) = Signature.addSymbol (s7, {
        name = "eq", argSorts = [iSort, iSort], resultSort = bSort, props = [],
        syntax = SOME (Signature.infixSpec ("==", 25, Signature.AssocNone))
      })
      val (s9, neg) = Signature.addSymbol (s8, {
        name = "neg", argSorts = [iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.prefixSpec ("~", 70))
      })
      val (s10, prime) = Signature.addSymbol (s9, {
        name = "prime", argSorts = [iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.postfixSpec ("'", 80))
      })
      val (s11, inv) = Signature.addSymbol (s10, {
        name = "inv", argSorts = [iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.postfixSpec ("^-1", 80))
      })
      val (s12, absSym) = Signature.addSymbol (s11, {
        name = "abs", argSorts = [iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.outfixSpec ("|", "|"))
      })
      val (s13, indexSym) = Signature.addSymbol (s12, {
        name = "idx", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME {
          parts = [Signature.Hole, Signature.Token "[", Signature.Hole, Signature.Token "]"],
          precedence = 85,
          assoc = Signature.AssocNone,
          unicodeTokens = NONE
        }
      })
      val (s14, iteSym) = Signature.addSymbol (s13, {
        name = "ite", argSorts = [bSort, iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME {
          parts = [Signature.Token "if", Signature.Hole,
                   Signature.Token "then", Signature.Hole,
                   Signature.Token "else", Signature.Hole],
          precedence = 10,
          assoc = Signature.AssocNone,
          unicodeTokens = NONE
        }
      })
      val (s15, boxA) = Signature.addSymbol (s14, {
        name = "box_a", argSorts = [bSort], resultSort = bSort, props = [],
        syntax = SOME (Signature.prefixSpec ("[a]", 72))
      })
      val (s15b, boxB) = Signature.addSymbol (s15, {
        name = "box_b", argSorts = [bSort], resultSort = bSort, props = [],
        syntax = SOME (Signature.prefixSpec ("[b]", 72))
      })
      val (s15c, condSym) = Signature.addSymbol (s15b, {
        name = "cond", argSorts = [bSort, iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME {
          parts = [Signature.Hole, Signature.Token "?", Signature.Hole, Signature.Token ":", Signature.Hole],
          precedence = 12,
          assoc = Signature.AssocRight,
          unicodeTokens = NONE
        }
      })
      val (s16, notSym) = Signature.addSymbol (s15c, {
        name = "not", argSorts = [bSort], resultSort = bSort, props = [],
        syntax = SOME (Signature.prefixSpec ("not", 70))
      })
      val (s17, impSym) = Signature.addSymbol (s16, {
        name = "imp", argSorts = [bSort, bSort], resultSort = bSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("->", 20, Signature.AssocRight), [uImp]))
      })
      val (s18, andSym) = Signature.addSymbol (s17, {
        name = "and", argSorts = [bSort, bSort], resultSort = bSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("/\\", 40, Signature.AssocLeft), [uAnd]))
      })
      val (s19, eqBool) = Signature.addSymbol (s18, {
        name = "beq", argSorts = [bSort, bSort], resultSort = bSort, props = [],
        syntax = SOME (Signature.infixSpec ("<=>", 15, Signature.AssocNone))
      })

      val optsI : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME iSort,
        varEnv = [("p", bSort), ("q", bSort), ("r", bSort)]
      }
      val parse = Mixfix.parseTermExn optsI

      fun vi s = Term.Var (Term.mkVar (s, iSort))
      fun vb s = Term.Var (Term.mkVar (s, bSort))

      (* Left-associative infix *)
      val () = check ("a + b + c left-assoc",
                      Term.equal (parse (s19, "a + b + c"),
                                  Term.App (add, [Term.App (add, [vi "a", vi "b"]), vi "c"])))
      val () = check ("a - b + c left-assoc",
                      Term.equal (parse (s19, "a - b + c"),
                                  Term.App (add, [Term.App (sub, [vi "a", vi "b"]), vi "c"])))
      (* Precedence *)
      val () = check ("a + b * c prec",
                      Term.equal (parse (s19, "a + b * c"),
                                  Term.App (add, [vi "a", Term.App (mul, [vi "b", vi "c"])])))
      val () = check ("(a + b) * c parens",
                      Term.equal (parse (s19, "(a + b) * c"),
                                  Term.App (mul, [Term.App (add, [vi "a", vi "b"]), vi "c"])))
      (* Right-associative infix *)
      val () = check ("a ^ b ^ c right-assoc",
                      Term.equal (parse (s19, "a ^ b ^ c"),
                                  Term.App (pow, [vi "a", Term.App (pow, [vi "b", vi "c"])])))
      val () = check ("p -> q -> r right-assoc",
                      Term.equal (parse (s19, "p -> q -> r"),
                                  Term.App (impSym, [vb "p", Term.App (impSym, [vb "q", vb "r"])])))
      (* Non-associative infix *)
      val () = check ("p <=> q <=> r rejected (AssocNone)",
                      isSyntaxError (Mixfix.parseTerm optsI (s19, "p <=> q <=> r")))
      val () = check ("(p <=> q) <=> r accepted",
                      Term.equal (parse (s19, "(p <=> q) <=> r"),
                                  Term.App (eqBool, [Term.App (eqBool, [vb "p", vb "q"]), vb "r"])))
      (* Prefix & Postfix *)
      val () = check ("~ ~ x nested prefix",
                      Term.equal (parse (s19, "~ ~ x"),
                                  Term.App (neg, [Term.App (neg, [vi "x"])])))
      val () = check ("a + b ' postfix tighter than +",
                      Term.equal (parse (s19, "a + b '"),
                                  Term.App (add, [vi "a", Term.App (prime, [vi "b"])])))
      val () = check ("x ' ' chained postfix",
                      Term.equal (parse (s19, "x ' '"),
                                  Term.App (prime, [Term.App (prime, [vi "x"])])))
      val () = check ("x^-1 multi-char postfix",
                      Term.equal (parse (s19, "x^-1"),
                                  Term.App (inv, [vi "x"])))
      (* Closed outfix & nested identical delimiters *)
      val () = check ("| a + b | outfix",
                      Term.equal (parse (s19, "| a + b |"),
                                  Term.App (absSym, [Term.App (add, [vi "a", vi "b"])])))
      val () = check ("| | a | + b | nested identical delimiters",
                      Term.equal (parse (s19, "| | a | + b |"),
                                  Term.App (absSym, [Term.App (add, [Term.App (absSym, [vi "a"]), vi "b"])])))
      (* Postfix indexing _ [ _ ] *)
      val () = check ("a[i][j] chained indexing",
                      Term.equal (parse (s19, "a[i][j]"),
                                  Term.App (indexSym, [Term.App (indexSym, [vi "a", vi "i"]), vi "j"])))
      val () = check ("a[i + 1] internal expr in index",
                      Term.equal (parse (s19, "a[i + 1]"),
                                  Term.App (indexSym, [vi "a", Term.App (add, [vi "i", Term.mkConst one])])))
      (* Ternary prefix if _ then _ else _ & keyword boundary *)
      val () = check ("if p then a + b else c * d",
                      Term.equal (parse (s19, "if p then a + b else c * d"),
                                  Term.App (iteSym, [vb "p",
                                                     Term.App (add, [vi "a", vi "b"]),
                                                     Term.App (mul, [vi "c", vi "d"])])))
      val () = check ("nested if inside then",
                      Term.equal (parse (s19, "if p then if q then 0 else 1 else a"),
                                  Term.App (iteSym, [vb "p",
                                                     Term.App (iteSym, [vb "q", Term.mkConst zero, Term.mkConst one]),
                                                     vi "a"])))
      val () = check ("identifier boundary: ifx is var, not if + x",
                      Term.equal (parse (s19, "ifx + 1"),
                                  Term.App (add, [vi "ifx", Term.mkConst one])))
      (* Multi-modal [a] _ and [b] _ *)
      val () = check ("[a] [b] p multi-modal prefix",
                      Term.equal (parse (s19, "[a] [b] p"),
                                  Term.App (boxA, [Term.App (boxB, [vb "p"])])))
      val () = check ("[a] p /\\ q prec",
                      Term.equal (parse (s19, "[a] p /\\ q"),
                                  Term.App (andSym, [Term.App (boxA, [vb "p"]), vb "q"])))
      (* Ternary infix _ ? _ : _ (right-associative) *)
      val ternTm = parse (s19, "p ? a : q ? b : c")
      val () = check ("p ? a : q ? b : c right-assoc ternary infix",
                      Term.equal (ternTm,
                                  Term.App (condSym,
                                    [vb "p", vi "a", Term.App (condSym, [vb "q", vi "b", vi "c"])])))
      val () = check ("ternary infix print-parse round-trip",
                      Term.equal (parse (s19, Mixfix.printTerm Mixfix.defaultPrintOptions (s19, ternTm)),
                                  ternTm))
      (* Direct docTerm + Pretty.flat check & doc-comment example *)
      val () = check ("docTerm + Pretty.flat matches printTerm",
                      Pretty.flat (Mixfix.docTerm Mixfix.defaultPrintOptions (s19, vi "x")) = "x")
      val () = check ("printTerm bare var doc example",
                      Mixfix.printTerm Mixfix.defaultPrintOptions (s19, vi "x") = "x")
      (* Functional call fallback & not(p) deduplication *)
      val () = check ("functional call add(a, b * 1)",
                      Term.equal (parse (s19, "add(a, b * 1)"),
                                  Term.App (add, [vi "a", Term.App (mul, [vi "b", Term.mkConst one])])))
      val () = check ("not(p) parses unambiguously (same AST as not p)",
                      Term.equal (parse (s19, "not(p)"), Term.App (notSym, [vb "p"])))
      val () = check ("not p /\\ q prec",
                      Term.equal (parse (s19, "not p /\\ q"),
                                  Term.App (andSym, [Term.App (notSym, [vb "p"]), vb "q"])))

      (* Equations & automatic sort inference with defaultSort = NONE *)
      val () = check ("parseEquation infers sort of x from +",
                      case Mixfix.parseEquation Mixfix.defaultParseOptions (s19, "x + 0 = x") of
                        Mixfix.Parsed (l, r) =>
                          Term.equal (l, Term.App (add, [vi "x", Term.mkConst zero]))
                          andalso Term.equal (r, vi "x")
                      | Mixfix.ParseFailed _ => false)
      val () = check ("parseEquation does not split on ==",
                      case Mixfix.parseEquation optsI (s19, "a == b = p") of
                        Mixfix.Parsed (l, r) =>
                          Term.equal (l, Term.App (eqOp, [vi "a", vi "b"]))
                          andalso Term.equal (r, vb "p")
                      | Mixfix.ParseFailed _ => false)
      val () = check ("parseEquation rejects sort mismatch",
                      isSyntaxError (Mixfix.parseEquation optsI (s19, "a + 1 = p")))
      val () = check ("parseEquation rejects missing =",
                      isSyntaxError (Mixfix.parseEquation optsI (s19, "a + 1")))
      val () = check ("parseEquation rejects multiple top-level =",
                      isSyntaxError (Mixfix.parseEquation optsI (s19, "a = b = c")))
      val () = check ("parseEquation rejects missing RHS",
                      isSyntaxError (Mixfix.parseEquation optsI (s19, "a =")))

      (* printEquation round-trip *)
      val eq1 = (Term.App (add, [vi "x", Term.mkConst zero]), vi "x")
      val eqStr = Mixfix.printEquation Mixfix.defaultPrintOptions (s19, eq1)
      val () = check ("printEquation text", eqStr = "x + 0 = x")
      val () = check ("printEquation round-trip",
                      case Mixfix.parseEquation Mixfix.defaultParseOptions (s19, eqStr) of
                        Mixfix.Parsed (l, r) => Term.equal (l, #1 eq1) andalso Term.equal (r, #2 eq1)
                      | Mixfix.ParseFailed _ => false)

      (* Bare variable with defaultSort = NONE fails cleanly *)
      val () = check ("bare var without defaultSort fails cleanly",
                      isSyntaxError (Mixfix.parseTerm Mixfix.defaultParseOptions (s19, "x")))
    in
      ()
    end

  (* ---- 6. Mixfix: Parenthesis-Minimal Pretty.doc Printing & Unicode Aliases ---- *)

  fun testMixfixPrettyAndUnicode () =
    let
      val (s0, pSort) = Signature.addSort (Signature.empty, "prop")
      val (s1, botSym) = Signature.addSymbol (s0, {
        name = "bot", argSorts = [], resultSort = pSort, props = [],
        syntax = SOME {
          parts = [Signature.Token "bot"],
          precedence = 1000,
          assoc = Signature.AssocNone,
          unicodeTokens = SOME [uBot]
        }
      })
      val (s2, notSym) = Signature.addSymbol (s1, {
        name = "not", argSorts = [pSort], resultSort = pSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot]))
      })
      val (s3, andSym) = Signature.addSymbol (s2, {
        name = "and", argSorts = [pSort, pSort], resultSort = pSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd]))
      })
      val (s4, orSym) = Signature.addSymbol (s3, {
        name = "or", argSorts = [pSort, pSort], resultSort = pSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr]))
      })
      val (s5, impSym) = Signature.addSymbol (s4, {
        name = "imp", argSorts = [pSort, pSort], resultSort = pSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("->", 30, Signature.AssocRight), [uImp]))
      })
      val (s6, iffSym) = Signature.addSymbol (s5, {
        name = "iff", argSorts = [pSort, pSort], resultSort = pSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("<->", 20, Signature.AssocNone), [uIff]))
      })

      val pOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME pSort, varEnv = []
      }
      val asciiOpts = Mixfix.defaultPrintOptions
      val uniOpts : Mixfix.print_options = {mode = Mixfix.UnicodeMode, width = 80, showTypes = false}
      val narrowOpts : Mixfix.print_options = {mode = Mixfix.AsciiMode, width = 12, showTypes = false}

      fun vp s = Term.Var (Term.mkVar (s, pSort))
      val a = vp "a"
      val b = vp "b"
      val c = vp "c"

      (* Parenthesis minimality checks *)
      val tLeftAssoc = Term.App (andSym, [Term.App (andSym, [a, b]), c])
      val tRightInLeft = Term.App (andSym, [a, Term.App (andSym, [b, c])])
      val tHighInLow = Term.App (orSym, [a, Term.App (andSym, [b, c])])
      val tLowInHigh = Term.App (andSym, [Term.App (orSym, [a, b]), c])
      val tRightAssoc = Term.App (impSym, [a, Term.App (impSym, [b, c])])
      val tLeftInRight = Term.App (impSym, [Term.App (impSym, [a, b]), c])
      val tNonAssoc = Term.App (iffSym, [Term.App (iffSym, [a, b]), c])
      val tNonAssocR = Term.App (iffSym, [a, Term.App (iffSym, [b, c])])
      val tDblNot = Term.App (notSym, [Term.App (notSym, [a])])
      val tNotAnd = Term.App (notSym, [Term.App (andSym, [a, b])])
      val tNotLeftAnd = Term.App (andSym, [Term.App (notSym, [a]), b])

      val () = check ("(a /\\ b) /\\ c omits parens",
                      Mixfix.printTerm asciiOpts (s6, tLeftAssoc) = "a /\\ b /\\ c")
      val () = check ("a /\\ (b /\\ c) keeps parens",
                      Mixfix.printTerm asciiOpts (s6, tRightInLeft) = "a /\\ (b /\\ c)")
      val () = check ("a \\/ (b /\\ c) omits parens",
                      Mixfix.printTerm asciiOpts (s6, tHighInLow) = "a \\/ b /\\ c")
      val () = check ("(a \\/ b) /\\ c keeps parens",
                      Mixfix.printTerm asciiOpts (s6, tLowInHigh) = "(a \\/ b) /\\ c")
      val () = check ("a -> (b -> c) omits parens",
                      Mixfix.printTerm asciiOpts (s6, tRightAssoc) = "a -> b -> c")
      val () = check ("(a -> b) -> c keeps parens",
                      Mixfix.printTerm asciiOpts (s6, tLeftInRight) = "(a -> b) -> c")
      val () = check ("(a <-> b) <-> c keeps parens",
                      Mixfix.printTerm asciiOpts (s6, tNonAssoc) = "(a <-> b) <-> c")
      val () = check ("a <-> (b <-> c) keeps parens",
                      Mixfix.printTerm asciiOpts (s6, tNonAssocR) = "a <-> (b <-> c)")
      val () = check ("~ (~ a) omits parens",
                      Mixfix.printTerm asciiOpts (s6, tDblNot) = "~ ~ a")
      val () = check ("~ (a /\\ b) keeps parens",
                      Mixfix.printTerm asciiOpts (s6, tNotAnd) = "~ (a /\\ b)")
      val () = check ("(~ a) /\\ b omits parens",
                      Mixfix.printTerm asciiOpts (s6, tNotLeftAnd) = "~ a /\\ b")

      (* Unicode printing & parsing round-trips *)
      val bigProp =
        Term.App (impSym,
          [Term.App (andSym, [Term.App (notSym, [a]), Term.App (orSym, [b, Term.mkConst botSym])]),
           Term.App (iffSym, [a, c])])
      val uniStr = Mixfix.printTerm uniOpts (s6, bigProp)
      val () = check ("UnicodeMode emits uNot", String.isSubstring uNot uniStr)
      val () = check ("UnicodeMode emits uAnd", String.isSubstring uAnd uniStr)
      val () = check ("UnicodeMode emits uOr", String.isSubstring uOr uniStr)
      val () = check ("UnicodeMode emits uImp", String.isSubstring uImp uniStr)
      val () = check ("UnicodeMode emits uIff", String.isSubstring uIff uniStr)
      val () = check ("UnicodeMode emits uBot", String.isSubstring uBot uniStr)

      val () = check ("Unicode print-parse round-trip",
                      Term.equal (Mixfix.parseTermExn pOpts (s6, uniStr), bigProp))
      val () = check ("ASCII print-parse round-trip",
                      Term.equal (Mixfix.parseTermExn pOpts (s6, Mixfix.printTerm asciiOpts (s6, bigProp)), bigProp))
      val narrowStr = Mixfix.printTerm narrowOpts (s6, bigProp)
      val () = check ("narrow width wraps across lines", String.isSubstring "\n" narrowStr)
      val () = check ("narrow wrapped print-parse round-trip",
                      Term.equal (Mixfix.parseTermExn pOpts (s6, narrowStr), bigProp))

      (* Direct Unicode input without spaces around symbols *)
      val rawUni = uNot ^ "a " ^ uAnd ^ " b " ^ uImp ^ " " ^ uBot
      val expectedUni = Term.App (impSym, [Term.App (andSym, [Term.App (notSym, [a]), b]), Term.mkConst botSym])
      val () = check ("parse tight Unicode input",
                      Term.equal (Mixfix.parseTermExn pOpts (s6, rawUni), expectedUni))
    in
      ()
    end

  (* ---- 7. Mixfix: Higher-Order Juxtaposition, Lambdas, Binders & Metavariables ---- *)

  fun testMixfixHigherOrder () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, _) = Signature.addSymbol (s1, {
        name = "a", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s3, _) = Signature.addSymbol (s2, {
        name = "f", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s4, _) = Signature.addSymbol (s3, {
        name = "P", argSorts = [iSort], resultSort = oSort, props = [], syntax = NONE
      })
      val (s5, _) = Signature.addSymbol (s4, {
        name = "Q", argSorts = [iSort], resultSort = oSort, props = [], syntax = NONE
      })
      val (s6, _) = Signature.addSymbol (s5, {
        name = "R", argSorts = [iSort, iSort], resultSort = oSort, props = [], syntax = NONE
      })
      val (s7, _) = Signature.addSymbol (s6, {
        name = "not", argSorts = [oSort], resultSort = oSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot]))
      })
      val (s8, _) = Signature.addSymbol (s7, {
        name = "and", argSorts = [oSort, oSort], resultSort = oSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("/\\", 40, Signature.AssocLeft), [uAnd]))
      })
      val (s9, _) = Signature.addSymbol (s8, {
        name = "imp", argSorts = [oSort, oSort], resultSort = oSort, props = [],
        syntax = SOME (Signature.withUnicode (Signature.infixSpec ("->", 20, Signature.AssocRight), [uImp]))
      })

      val hs0 = HoTerm.fromFoSig s9
      val tyI = HoTerm.Base iSort
      val tyO = HoTerm.Base oSort
      val tyIO = HoTerm.Arrow (tyI, tyO)
      val tyBinder = HoTerm.Arrow (tyIO, tyO)

      val (hs1, forallId) = HoTerm.addConst (hs0, {
        name = "forall", ty = tyBinder, syntax = NONE,
        binder = SOME {
          keyword = "forall",
          unicodeKeyword = SOME uForall,
          separator = ".",
          precedence = 10
        }
      })
      val (hs2, existsId) = HoTerm.addConst (hs1, {
        name = "exists", ty = tyBinder, syntax = NONE,
        binder = SOME {
          keyword = "exists",
          unicodeKeyword = SOME uExists,
          separator = ".",
          precedence = 10
        }
      })

      val aId = HoTerm.requireConst (hs2, "a")
      val fId = HoTerm.requireConst (hs2, "f")
      val pId = HoTerm.requireConst (hs2, "P")
      val qId = HoTerm.requireConst (hs2, "Q")
      val rId = HoTerm.requireConst (hs2, "R")
      val notId = HoTerm.requireConst (hs2, "not")
      val andId = HoTerm.requireConst (hs2, "and")
      val impId = HoTerm.requireConst (hs2, "imp")

      val hoOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = NONE,
        freeEnv = [("x", tyI), ("y", tyI)],
        metaEnv = [("M", tyIO)]
      }
      val parseHo = Mixfix.parseHoTermExn hoOpts

      val fx = HoTerm.Free {name = "x", index = 0, ty = tyI}
      val fy = HoTerm.Free {name = "y", index = 0, ty = tyI}

      (* Curried juxtaposition & functional call parity *)
      val () = check ("HO curried juxtaposition f x y",
                      HoTerm.alphaEqual (parseHo (hs2, "f x y"),
                                         HoTerm.mkApp (HoTerm.Const fId, [fx, fy])))
      val () = check ("HO functional call f(x, y) = f x y",
                      HoTerm.alphaEqual (parseHo (hs2, "f(x, y)"),
                                         parseHo (hs2, "f x y")))
      val () = check ("HO nested f(f(x, a), y) unambiguous",
                      HoTerm.alphaEqual (parseHo (hs2, "f(f(x, a), y)"),
                                         HoTerm.mkApp (HoTerm.Const fId,
                                           [HoTerm.mkApp (HoTerm.Const fId, [fx, HoTerm.Const aId]), fy])))
      val () = check ("HO juxtaposition tighter than /\\ and ~",
                      HoTerm.alphaEqual (parseHo (hs2, "~ P x /\\ Q y"),
                                         HoTerm.mkApp (HoTerm.Const andId,
                                           [HoTerm.App (HoTerm.Const notId, HoTerm.App (HoTerm.Const pId, fx)),
                                            HoTerm.App (HoTerm.Const qId, fy)])))

      (* Lambda abstractions: typed, untyped inferred, arrow types, fun =>, Unicode *)
      val () = check ("typed lambda \\x : i. P x",
                      HoTerm.alphaEqual (parseHo (hs2, "\\x : i. P x"),
                                         HoTerm.Lam ("x", tyI, HoTerm.App (HoTerm.Const pId, HoTerm.Bound 0))))
      val () = check ("inferred untyped lambda \\x. P x",
                      HoTerm.alphaEqual (parseHo (hs2, "\\x. P x"),
                                         HoTerm.Lam ("x", tyI, HoTerm.App (HoTerm.Const pId, HoTerm.Bound 0))))
      val () = check ("fun => lambda syntax",
                      HoTerm.alphaEqual (parseHo (hs2, "fun x : i => P x"),
                                         HoTerm.Lam ("x", tyI, HoTerm.App (HoTerm.Const pId, HoTerm.Bound 0))))
      val () = check ("higher-order arrow type annotation \\h : i -> o. h a",
                      HoTerm.alphaEqual (parseHo (hs2, "\\h : i -> o. h a"),
                                         HoTerm.Lam ("h", tyIO, HoTerm.App (HoTerm.Bound 0, HoTerm.Const aId))))
      val () = check ("parenthesized arrow type annotation",
                      HoTerm.alphaEqual (parseHo (hs2, "\\k : (i -> o) -> o. k P"),
                                         HoTerm.Lam ("k", tyBinder, HoTerm.App (HoTerm.Bound 0, HoTerm.Const pId))))
      val () = check ("Unicode lambda with Unicode arrow",
                      HoTerm.alphaEqual (parseHo (hs2, uLambda ^ "h : i " ^ uImp ^ " o. h a"),
                                         HoTerm.Lam ("h", tyIO, HoTerm.App (HoTerm.Bound 0, HoTerm.Const aId))))
      val () = check ("lexical shadowing of constant a inside \\a : i. P a",
                      HoTerm.alphaEqual (parseHo (hs2, "\\a : i. P a"),
                                         HoTerm.Lam ("a", tyI, HoTerm.App (HoTerm.Const pId, HoTerm.Bound 0))))

      (* Declared binders: forall, exists, multi-var, untyped inferred, Unicode *)
      val expectedForall =
        HoTerm.App (HoTerm.Const forallId,
          HoTerm.Lam ("x", tyI,
            HoTerm.mkApp (HoTerm.Const impId,
              [HoTerm.App (HoTerm.Const pId, HoTerm.Bound 0),
               HoTerm.App (HoTerm.Const qId, HoTerm.Bound 0)])))
      val () = check ("forall x : i. P x -> Q x",
                      HoTerm.alphaEqual (parseHo (hs2, "forall x : i. P x -> Q x"), expectedForall))
      val () = check ("forall x. P x -> Q x (inferred domain)",
                      HoTerm.alphaEqual (parseHo (hs2, "forall x. P x -> Q x"), expectedForall))

      val expectedNestedBinders =
        HoTerm.App (HoTerm.Const forallId,
          HoTerm.Lam ("x", tyI,
            HoTerm.App (HoTerm.Const existsId,
              HoTerm.Lam ("y", tyI,
                HoTerm.mkApp (HoTerm.Const rId, [HoTerm.Bound 1, HoTerm.Bound 0])))))
      val () = check ("forall x : i. exists y : i. R x y",
                      HoTerm.alphaEqual (parseHo (hs2, "forall x : i. exists y : i. R x y"),
                                         expectedNestedBinders))
      val () = check ("Unicode forall/exists binders",
                      HoTerm.alphaEqual
                        (parseHo (hs2, uForall ^ "x : i. " ^ uExists ^ "y : i. R x y"),
                         expectedNestedBinders))
      val () = check ("multi-variable binder forall x y : i. R x y",
                      HoTerm.alphaEqual
                        (parseHo (hs2, "forall x y : i. R x y"),
                         HoTerm.App (HoTerm.Const forallId,
                           HoTerm.Lam ("x", tyI,
                             HoTerm.App (HoTerm.Const forallId,
                               HoTerm.Lam ("y", tyI,
                                 HoTerm.mkApp (HoTerm.Const rId, [HoTerm.Bound 1, HoTerm.Bound 0])))))))

      (* Metavariables *)
      val () = check ("metavariable ?M from metaEnv",
                      HoTerm.alphaEqual
                        (parseHo (hs2, "?M a"),
                         HoTerm.App (HoTerm.Meta {name = "M", index = 0, ty = tyIO}, HoTerm.Const aId)))
      val () = check ("metavariable ?G type inferred from context",
                      HoTerm.alphaEqual
                        (parseHo (hs2, "P (?G a)"),
                         HoTerm.App (HoTerm.Const pId,
                           HoTerm.App (HoTerm.Meta {name = "G", index = 0, ty = HoTerm.Arrow (tyI, tyI)},
                                       HoTerm.Const aId))))

      (* HO pretty printing & capture-avoiding binder renaming round-trip *)
      val showOpts : Mixfix.print_options = {mode = Mixfix.AsciiMode, width = 80, showTypes = true}
      val uniShowOpts : Mixfix.print_options = {mode = Mixfix.UnicodeMode, width = 80, showTypes = true}
      val printedForall = Mixfix.printHoTerm showOpts (hs2, expectedNestedBinders)
      val () = check ("HO printHoTerm ASCII round-trip",
                      HoTerm.alphaEqual (parseHo (hs2, printedForall), expectedNestedBinders))
      val printedUni = Mixfix.printHoTerm uniShowOpts (hs2, expectedNestedBinders)
      val () = check ("HO UnicodeMode emits uForall & uExists",
                      String.isSubstring uForall printedUni andalso String.isSubstring uExists printedUni)
      val () = check ("HO printHoTerm Unicode round-trip",
                      HoTerm.alphaEqual (parseHo (hs2, printedUni), expectedNestedBinders))

      (* Capture-avoiding display of same-hint nested lambdas *)
      val sameHint =
        HoTerm.Lam ("x", tyI,
          HoTerm.Lam ("x", tyI,
            HoTerm.mkApp (HoTerm.Const fId, [HoTerm.Bound 1, HoTerm.Bound 0])))
      val sameHintStr = Mixfix.printHoTerm showOpts (hs2, sameHint)
      val () = check ("same-hint nested lambda round-trips alpha-equally",
                      HoTerm.alphaEqual (parseHo (hs2, sameHintStr), sameHint))

      (* Type errors rejected cleanly *)
      val () = check ("HO rejects self-application \\x. x x (occurs check)",
                      isSyntaxError (Mixfix.parseHoTerm hoOpts (hs2, "\\x. x x")))
      val () = check ("HO rejects type mismatch P (P a)",
                      isSyntaxError (Mixfix.parseHoTerm hoOpts (hs2, "P (P a)")))
      val () = check ("HO rejects unconstrained bare lambda without defaultTy",
                      isSyntaxError (Mixfix.parseHoTerm hoOpts (hs2, "\\z. z")))

      (* defaultTy resolves unconstrained lambda; showTypes=false prints inferred binder cleanly *)
      val hoOptsDef : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = SOME tyI, freeEnv = [], metaEnv = []
      }
      val () = check ("HO defaultTy resolves \\z. z",
                      HoTerm.alphaEqual
                        (Mixfix.parseHoTermExn hoOptsDef (hs2, "\\z. z"),
                         HoTerm.Lam ("z", tyI, HoTerm.Bound 0)))
      val noTypeForall = Mixfix.printHoTerm Mixfix.defaultPrintOptions (hs2, expectedForall)
      val () = check ("HO showTypes=false omits : i on forall",
                      noTypeForall = "forall x. P x -> Q x")
      val () = check ("HO showTypes=false round-trips via binder domain inference",
                      HoTerm.alphaEqual (parseHo (hs2, noTypeForall), expectedForall))
      val () = check ("docHoTerm + Pretty.flat",
                      Pretty.flat (Mixfix.docHoTerm Mixfix.defaultPrintOptions (hs2, expectedForall)) = noTypeForall)

      (* Parse + betaNormalize integration *)
      val redexParsed = parseHo (hs2, "(\\x : i. f x a) a")
      val redexNorm = HoTerm.betaNormalize {maxSteps = 50} redexParsed
      val () = check ("parseHoTerm + betaNormalize (\\x:i. f x a) a = f a a",
                      HoTerm.alphaEqual (redexNorm, parseHo (hs2, "f a a")))
    in
      ()
    end

  (* ---- 8. Mixfix: Explicit Ambiguity Detection, Error Spans & DoS Caps ---- *)

  fun testMixfixAmbiguityAndDosCaps () =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      (* Deliberately ambiguous signature:
         + is AssocLeft prec 50, * is AssocRight prec 50 -> "a * b + c" is ambiguous!
         - is Prefix prec 70, ' is Postfix prec 70 -> "- x '" is ambiguous!
         op1 and op2 both declare _ # _ at prec 50 -> "a # b" is ambiguous!
         if1 ("if _ then _") and if2 ("if _ then _ else _") both at prec 10 -> dangling else! *)
      val (s1, _) = Signature.addSymbol (s0, {
        name = "plus", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft))
      })
      val (s2, _) = Signature.addSymbol (s1, {
        name = "times", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("*", 50, Signature.AssocRight))
      })
      val (s3, _) = Signature.addSymbol (s2, {
        name = "uminus", argSorts = [iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.prefixSpec ("-", 70))
      })
      val (s4, _) = Signature.addSymbol (s3, {
        name = "tick", argSorts = [iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.postfixSpec ("'", 70))
      })
      val (s5, _) = Signature.addSymbol (s4, {
        name = "op1", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("#", 50, Signature.AssocLeft))
      })
      val (s6, _) = Signature.addSymbol (s5, {
        name = "op2", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME (Signature.infixSpec ("#", 50, Signature.AssocLeft))
      })
      val (s7, _) = Signature.addSymbol (s6, {
        name = "if1", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME {
          parts = [Signature.Token "if", Signature.Hole, Signature.Token "then", Signature.Hole],
          precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
        }
      })
      val (s8, _) = Signature.addSymbol (s7, {
        name = "if2", argSorts = [iSort, iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME {
          parts = [Signature.Token "if", Signature.Hole, Signature.Token "then", Signature.Hole,
                   Signature.Token "else", Signature.Hole],
          precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
        }
      })

      val opts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME iSort, varEnv = []
      }

      (* 1. Mixed Left/Right at equal precedence *)
      val r1 = Mixfix.parseTerm opts (s8, "a * b + c")
      val () = check ("a * b + c detected as AmbiguousParse", isAmbiguous r1)
      val () = check ("a * b + c readings distinct",
                      case r1 of
                        Mixfix.ParseFailed (Mixfix.AmbiguousParse {readings, ...}) =>
                          List.length readings = 2 andalso allDistinct readings
                      | _ => false)

      (* 2. Prefix/Postfix at equal precedence *)
      val r2 = Mixfix.parseTerm opts (s8, "- x '")
      val () = check ("- x ' detected as AmbiguousParse", isAmbiguous r2)

      (* 3. Two distinct symbols sharing identical operator token *)
      val r3 = Mixfix.parseTerm opts (s8, "a # b")
      val () = check ("a # b detected as AmbiguousParse", isAmbiguous r3)
      val () = check ("a # b readings show distinct symbol names",
                      case r3 of
                        Mixfix.ParseFailed (Mixfix.AmbiguousParse {readings, ...}) =>
                          List.length readings = 2 andalso allDistinct readings
                      | _ => false)

      (* 4. Dangling else *)
      val r4 = Mixfix.parseTerm opts (s8, "if a then if b then c else d")
      val () = check ("dangling else detected as AmbiguousParse", isAmbiguous r4)

      (* 5. Exponentially ambiguous chain completes cleanly with capped readings *)
      val expInput = "a # a # a # a # a # a # a # a # a # a"
      val r5 = Mixfix.parseTerm opts (s8, expInput)
      val () = check ("exponentially ambiguous chain caught quickly",
                      case r5 of
                        Mixfix.ParseFailed (Mixfix.AmbiguousParse {readings, ...}) =>
                          List.length readings >= 2 andalso List.length readings <= 4
                      | _ => false)

      (* 6. HO AmbiguousParse *)
      val hsAmb = HoTerm.fromFoSig s8
      val hoOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = SOME (HoTerm.Base iSort), freeEnv = [], metaEnv = []
      }
      val () = check ("HO ambiguous parse detected",
                      isAmbiguous (Mixfix.parseHoTerm hoOpts (hsAmb, "a * b + c")))

      (* 7. Multi-line 1-based error span *)
      val rSpan = Mixfix.parseTerm opts (s8, "a +\n  )")
      val () = check ("multiline syntax error reports line 2 col 3",
                      case rSpan of
                        Mixfix.ParseFailed (Mixfix.SyntaxError {span, ...}) =>
                          #line (#startPos span) = 2 andalso #column (#startPos span) = 3
                      | _ => false)

      (* 8. DoS caps: maxInputBytes, maxTokens, maxChartItems, maxTermDepth *)
      val byteCapOpts : Mixfix.parse_options = {
        maxInputBytes = 10, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME iSort, varEnv = []
      }
      val () = check ("maxInputBytes DoS cap",
                      isLimitExceeded (Mixfix.parseTerm byteCapOpts (s8, "a + b + c + d")))

      val tokCapOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 4, maxChartItems = 200000,
        defaultSort = SOME iSort, varEnv = []
      }
      val () = check ("maxTokens DoS cap",
                      isLimitExceeded (Mixfix.parseTerm tokCapOpts (s8, "a + b + c")))

      val chartCapOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 30,
        defaultSort = SOME iSort, varEnv = []
      }
      val () = check ("maxChartItems DoS cap",
                      isLimitExceeded (Mixfix.parseTerm chartCapOpts (s8, "a + b + c + d + e")))

      val hoByteCap : Mixfix.ho_parse_options = {
        maxInputBytes = 8, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = SOME (HoTerm.Base iSort), freeEnv = [], metaEnv = []
      }
      val hoTokCap : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 3, maxChartItems = 200000,
        defaultTy = SOME (HoTerm.Base iSort), freeEnv = [], metaEnv = []
      }
      val hoChartCap : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 25,
        defaultTy = SOME (HoTerm.Base iSort), freeEnv = [], metaEnv = []
      }
      val () = check ("HO maxInputBytes DoS cap",
                      isLimitExceeded (Mixfix.parseHoTerm hoByteCap (hsAmb, "a + b + c")))
      val () = check ("HO maxTokens DoS cap",
                      isLimitExceeded (Mixfix.parseHoTerm hoTokCap (hsAmb, "a + b + c")))
      val () = check ("HO maxChartItems DoS cap",
                      isLimitExceeded (Mixfix.parseHoTerm hoChartCap (hsAmb, "a + b + c + d")))
      val () = check ("parseEquation detects AmbiguousParse on LHS",
                      isAmbiguous (Mixfix.parseEquation opts (s8, "a * b + c = d")))

      val deepPrefix = repeatStr (530, "- ") ^ "x"
      val () = check ("deep AST > maxTermDepth rejected cleanly",
                      not (isParsed (Mixfix.parseTerm opts (s8, deepPrefix))))

      (* 9. Exponential HO type-inference DAG bomb & shared Arrow type DAG bomb *)
      fun mkTyDag (0, acc) = acc
        | mkTyDag (k, acc) = mkTyDag (k - 1, HoTerm.Arrow (acc, acc))
      val tyDag30 = mkTyDag (30, HoTerm.Base iSort)
      val () = check ("HoTerm.addConst rejects 30-step Arrow type DAG bomb",
                      raisesLogicError (fn () =>
                        HoTerm.addConst (hsAmb, {name = "dagTy", ty = tyDag30, syntax = NONE, binder = NONE})))
      val () = check ("HoTerm.typeOf rejects 30-step Arrow type DAG bomb",
                      raisesLogicError (fn () =>
                        HoTerm.typeOf (hsAmb, HoTerm.Free {name = "v", index = 0, ty = tyDag30})))
      val () = check ("Mixfix.parseHoTerm rejects 30-step defaultTy DAG cleanly",
                      isSyntaxError (Mixfix.parseHoTerm
                        {maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
                         defaultTy = SOME tyDag30, freeEnv = [], metaEnv = []}
                        (hsAmb, "x")))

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
      val () = check ("Mixfix.parseHoTerm rejects exponential inferred-type bomb cleanly",
                      isLimitExceeded (Mixfix.parseHoTerm hoOpts (hsAmb, tyBombInput)))

      (* formatError & *Exn helpers *)
      val () = check ("formatError SyntaxError",
                      String.isSubstring "syntax error"
                        (Mixfix.formatError (Mixfix.SyntaxError {span = SourcePos.emptySpan, message = "bad"})))
      val () = check ("formatError AmbiguousParse",
                      String.isSubstring "ambiguous"
                        (Mixfix.formatError (Mixfix.AmbiguousParse {span = SourcePos.emptySpan, readings = ["a", "b"]})))
      val () = check ("formatError LimitExceeded",
                      String.isSubstring "limit exceeded"
                        (Mixfix.formatError (Mixfix.LimitExceeded "cap")))
      val () = check ("parseTermExn raises LogicError on ambiguity",
                      raisesLogicError (fn () => Mixfix.parseTermExn opts (s8, "a * b + c")))
      val () = check ("parseHoTermExn raises LogicError on bad input",
                      raisesLogicError (fn () => Mixfix.parseHoTermExn hoOpts (hsAmb, "")))
    in
      ()
    end

  val tests =
    Test.describe "logic/ho_mixfix"
      [Test.it "hoterm-types-and-signatures" testHoTypesAndSignatures,
       Test.it "hoterm-locally-nameless-and-subst" testHoLocallyNamelessAndSubst,
       Test.it "hoterm-beta-eta-normalization" testHoBetaEtaNormalization,
       Test.it "hoterm-fo-embeddings" testHoFoEmbeddings,
       Test.it "mixfix-fo-operators-and-equations" testMixfixFoOperatorsAndEquations,
       Test.it "mixfix-pretty-and-unicode" testMixfixPrettyAndUnicode,
       Test.it "mixfix-higher-order" testMixfixHigherOrder,
       Test.it "mixfix-ambiguity-and-dos-caps" testMixfixAmbiguityAndDosCaps]
end

structure LogicHoMixfixTestsMain =
  Main (struct val name = "logic/ho_mixfix" val tests = LogicHoMixfixTests.tests end)
val () = LogicHoMixfixTestsMain.main ()
