(* libraries: rational random collections math/algebra math/nt math/poly math/realinf math/linalg sparse/exact math/commalg math/funfield math/polytope *)
(* Comprehensive verification suite for Pillar 6 Milestones P6.M5a (`AlgCurve` H124)
   and P6.M6 (`AlgSurface` H126), verifying every signature member, exact invariants,
   singularities, Riemann-Roch, canonical embeddings, Weierstrass points, automorphisms,
   rational parametrizations, zeta L-polynomials, formal desingularization, Kodaira-Enriques
   classification, Del Pezzo 1..9 (27 lines on cubics, 16 lines on deg-4), and K3 models
   inside a 16 MiB fixed-heap VM. *)

structure CurveSurfaceTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure PC = PolyCtx
  structure PF = PolyFactor
  structure IP = IntPoly
  structure RP = RatPoly
  structure AC = AlgClosure
  structure SC = Scheme
  structure SM = SchemeMap
  structure LS = LinearSystem
  structure AF = AlgFunField
  structure PL = Places
  structure DV = Divisor
  structure RR = RiemannRoch
  structure C = AlgCurve
  structure S = AlgSurface
  structure PM = Perm

  type counts = {passed : int, failed : int}

  fun check (st : counts, label : string, cond : bool) : counts =
    if cond then {passed = #passed st + 1, failed = #failed st}
    else
      (print ("FAIL: " ^ label ^ "\n");
       {passed = #passed st, failed = #failed st + 1})

  fun expectMathError (st : counts, label : string, expected : MathError.kind, f : unit -> 'a) : counts =
    let
      val ok =
        (ignore (f ()); false)
        handle MathError.Error {kind, ...} => kind = expected
             | _ => false
    in
      check (st, label, ok)
    end

  fun unwrap (label : string, d : ('a, 'p) MathError.decision) : 'a =
    case d of
      MathError.Decided v => v
    | MathError.Undetermined {reason, ...} =>
        raise Fail ("Unexpected Undetermined in " ^ label ^ ": " ^ reason)

  val bdg : C.budget = {
    math = MathBudget.default,
    maxAmbientDim = 16,
    maxDegree = 32,
    maxBasisSize = 128,
    maxBlowupSteps = 16,
    maxTwistRange = 32,
    maxPoints = 4096,
    maxPrecisionBits = 256,
    maxQuadratureNodes = 64,
    maxFanCones = 256
  }

  val qF : R.t RC.field_ctx = RC.ratFieldCtx
  val qR : R.t RC.ring_ctx = #ring qF

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n

  fun factorUniQ (p : R.t PC.poly) : R.t * (R.t PC.poly * int) list =
    let val (lc, facs) = PF.factorRatPoly (RP.fromCoeffs p) in
      (lc, List.map (fn (g, e) => (RP.toCoeffs g, e)) facs)
    end

  fun pAdd r (a, b) = MP.add r (a, b)
  fun pSub r (a, b) = MP.sub r (a, b)
  fun pMul r (a, b) = MP.mul r (a, b)
  fun pPow r (a, e) = MP.pow r (a, e)
  fun pScale r (k, a) = MP.scale r (#fromInt r (z k), a)
  fun pConst r (sp, k) = MP.const r (sp, #fromInt r (z k))
  fun pVar r (sp, i) = MP.var r (sp, i)

  fun verifyMapPullbackZero (phi : 'a SM.scheme_map) : bool =
    let
      val dstPolys = SC.definingPolys (SM.codomain phi)
    in
      List.all (fn g => MP.isZero (SM.pullbackPoly (phi, g))) dstPolys
    end

  fun verifyMapOnDomain (phi : 'a SM.scheme_map) : bool =
    let
      val dom = SM.domain phi
      val fctx = SC.ambientField (SC.ambientOf dom)
      val cBdg = SchemeBudget.toCommAlgBudget bdg
      val domId = SC.definingIdeal dom
      val dstPolys = SC.definingPolys (SM.codomain phi)
    in
      List.all (fn g => PolyIdeal.isMember cBdg fctx (domId, SM.pullbackPoly (phi, g))) dstPolys
    end

  (* ====================================================================== *)
  (* Part 1: AlgCurve (H124) Verification                                   *)
  (* ====================================================================== *)

  fun testCurveConicsAndRational (st : counts) : counts =
    let
      val () = print "[AlgCurve] Conics, cuspidal/nodal cubics, rational parametrization...\n"
      val p2 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val sp2 = SC.ambientRingSpec p2
      val x = pVar qR (sp2, 0)
      val y = pVar qR (sp2, 1)
      val zV = pVar qR (sp2, 2)

      (* 1. Smooth conic: x^2 + y^2 - z^2 = 0 *)
      val conicF = pSub qR (pAdd qR (pPow qR (x, 2), pPow qR (y, 2)), pPow qR (zV, 2))
      val conic = C.projectivePlaneCurve (qF, Vector.fromList ["x", "y", "z"], conicF)
      val st = check (st, "conic isPlaneCurve", C.isPlaneCurve conic)
      val st = check (st, "conic degree = 2", unwrap ("c deg", C.degree bdg conic) = z 2)
      val st = check (st, "conic p_a = 0", unwrap ("c pa", C.arithmeticGenus bdg conic) = 0)
      val st = check (st, "conic g = 0", unwrap ("c g", C.geometricGenus bdg conic) = 0)
      val st = check (st, "conic isNonsingular", C.isNonsingular bdg conic)
      val st = check (st, "conic isGeometricallyIrreducible",
                      C.isGeometricallyIrreducible bdg factorUniQ conic)
      val st = check (st, "conic singularPoints = []",
                      List.null (unwrap ("c sp", C.singularPoints bdg factorUniQ conic)))
      val st = check (st, "conic multiplicityAt [1,0,1] = 1",
                      C.multiplicityAt (conic, Vector.fromList [qi 1, qi 0, qi 1]) = 1)
      val st = check (st, "conic multiplicityAt [1,1,1] = 0",
                      C.multiplicityAt (conic, Vector.fromList [qi 1, qi 1, qi 1]) = 0)

      val conicParamOpt = unwrap ("conic param", C.parametrizeRational bdg (conic, NONE))
      val st = check (st, "conic parametrizeRational is SOME", Option.isSome conicParamOpt)
      val st =
        case conicParamOpt of
          SOME phi =>
            let
              val st = check (st, "conic param pulls back defining poly to 0", verifyMapPullbackZero phi)
              val img = unwrap ("conic param img", SM.image bdg phi)
              val st = check (st, "conic param image = conic", SC.equal bdg (img, C.toScheme conic))
              val (invOk, _) = unwrap ("conic param inv", SM.isInvertible bdg phi)
              val st = check (st, "conic param isInvertible", invOk)
              val ptImg = SM.evaluateExn (phi, Vector.fromList [qi 2, qi 3])
              val st = check (st, "conic param evaluates onto conic", SC.isPointOn (C.toScheme conic, ptImg))
            in
              st
            end
        | NONE => st

      (* Nontrivial conic over Q requiring Simon's QuadForm.solve: x^2 + 7*y^2 - 23*z^2 = 0 *)
      val qfConicF = pSub qR (pAdd qR (pPow qR (x, 2), pScale qR (7, pPow qR (y, 2))), pScale qR (23, pPow qR (zV, 2)))
      val qfConic = C.planeCurve (p2, qfConicF)
      val qfParamOpt = unwrap ("qf conic param", C.parametrizeRational bdg (qfConic, NONE))
      val st = check (st, "x^2 + 7y^2 - 23z^2 = 0 solved via QuadForm.solve", Option.isSome qfParamOpt)
      val st =
        case qfParamOpt of
          SOME phi => check (st, "x^2 + 7y^2 - 23z^2 param pulls back to 0", verifyMapPullbackZero phi)
        | NONE => st
      (* Explicit basePtOpt on conic + invalid basePtOpt error check *)
      val conicPtParam = unwrap ("conic basePt", C.parametrizeRational bdg (conic, SOME (Vector.fromList [qi 3, qi 4, qi 5])))
      val st = check (st, "conic parametrizeRational with SOME [3,4,5] succeeds", Option.isSome conicPtParam)
      val st = expectMathError (st, "conic parametrizeRational rejects off-curve basePt", MathError.Domain,
                 fn () => C.parametrizeRational bdg (conic, SOME (Vector.fromList [qi 1, qi 1, qi 1])))

      (* Pointless conic over Q: x^2 + y^2 + z^2 = 0 -> parametrizeRational = NONE! *)
      val pointlessF = pAdd qR (pPow qR (x, 2), pAdd qR (pPow qR (y, 2), pPow qR (zV, 2)))
      val pointless = C.planeCurve (p2, pointlessF)
      val st = check (st, "pointless conic g = 0", unwrap ("pl g", C.geometricGenus bdg pointless) = 0)
      val st = check (st, "pointless conic parametrizeRational = NONE",
                      not (Option.isSome (unwrap ("pl param", C.parametrizeRational bdg (pointless, NONE)))))

      (* Reducible over Qbar: x^2 + y^2 = 0 is NOT geometrically irreducible over Q *)
      val notGeomF = pAdd qR (pPow qR (x, 2), pPow qR (y, 2))
      val notGeom = C.planeCurve (p2, notGeomF)
      val st = check (st, "x^2 + y^2 = 0 not geometrically irreducible over Q",
                      not (C.isGeometricallyIrreducible bdg factorUniQ notGeom))

      (* 2. Cuspidal cubic: y^2*z - x^3 = 0 *)
      val cuspF = pSub qR (pMul qR (pPow qR (y, 2), zV), pPow qR (x, 3))
      val cusp = C.planeCurve (p2, cuspF)
      val st = check (st, "cuspidal cubic p_a = 1", unwrap ("cusp pa", C.arithmeticGenus bdg cusp) = 1)
      val st = check (st, "cuspidal cubic g = 0", unwrap ("cusp g", C.geometricGenus bdg cusp) = 0)
      val st = check (st, "cuspidal cubic not isNonsingular", not (C.isNonsingular bdg cusp))
      val cuspSings = unwrap ("cusp sings", C.singularPoints bdg factorUniQ cusp)
      val st = check (st, "cuspidal cubic has 1 singular point", List.length cuspSings = 1)
      val st =
        case cuspSings of
          [sp] =>
            let
              val st = check (st, "cusp mult = 2", #multiplicity sp = 2)
              val st = check (st, "cusp isCusp = true", #isCusp sp)
              val st = check (st, "cusp isNode = false", not (#isNode sp))
              val st = check (st, "cusp delta = 1", #deltaInvariant sp = 1)
            in st end
        | _ => st
      val ptOrigin = Vector.fromList [qi 0, qi 0, qi 1]
      val tcCusp = C.tangentCone (cusp, ptOrigin)
      val st = check (st, "cusp tangentCone = y^2", MP.equal qR (tcCusp, pPow qR (y, 2)))
      (* Intersection multiplicities at cusp [0:0:1]: line y = 0 meets with mult 3, line x = 0 meets with mult 2 *)
      val lineY = C.planeCurve (p2, y)
      val lineX = C.planeCurve (p2, x)
      val st = check (st, "I(0; cusp, y=0) = 3",
                      unwrap ("int cusp y", C.intersectionNumber bdg (cusp, lineY, ptOrigin)) = 3)
      val st = check (st, "I(0; cusp, x=0) = 2",
                      unwrap ("int cusp x", C.intersectionNumber bdg (cusp, lineX, ptOrigin)) = 2)
      (* Degree-1 adjoint linear system of cuspidal cubic has vector dim 2 (projective dim 1) *)
      val adjCusp1 = unwrap ("adj cusp 1", C.adjointLinearSystem bdg (cusp, 1))
      val st = check (st, "cusp deg-1 adjoint vdim = 2", LS.vectorSpaceDim adjCusp1 = 2)
      (* Parametrization of cuspidal cubic *)
      val cuspParamOpt = unwrap ("cusp param", C.parametrizeRational bdg (cusp, NONE))
      val st = check (st, "cuspidal cubic parametrizeRational is SOME", Option.isSome cuspParamOpt)
      val st =
        case cuspParamOpt of
          SOME phi =>
            let
              val st = check (st, "cusp param pulls back defining poly to 0", verifyMapPullbackZero phi)
              val img = unwrap ("cusp param img", SM.image bdg phi)
              val st = check (st, "cusp param image = cusp", SC.equal bdg (img, C.toScheme cusp))
              val (invOk, _) = unwrap ("cusp param inv", SM.isInvertible bdg phi)
              val st = check (st, "cusp param isInvertible", invOk)
              val pt = SM.evaluateExn (phi, Vector.fromList [qi 2, qi 3])
              val st = check (st, "cusp param evaluates onto cusp", SC.isPointOn (C.toScheme cusp, pt))
            in st end
        | NONE => st

      (* 3. Nodal cubic: y^2*z - x^2*(x + z) = 0 *)
      val nodeF = pSub qR (pMul qR (pPow qR (y, 2), zV), pMul qR (pPow qR (x, 2), pAdd qR (x, zV)))
      val node = C.planeCurve (p2, nodeF)
      val st = check (st, "nodal cubic p_a = 1", unwrap ("node pa", C.arithmeticGenus bdg node) = 1)
      val st = check (st, "nodal cubic g = 0", unwrap ("node g", C.geometricGenus bdg node) = 0)
      val nodeSings = unwrap ("node sings", C.singularPoints bdg factorUniQ node)
      val st = check (st, "nodal cubic has 1 singular point", List.length nodeSings = 1)
      val st =
        case nodeSings of
          [sp] =>
            let
              val st = check (st, "node mult = 2", #multiplicity sp = 2)
              val st = check (st, "node isNode = true", #isNode sp)
              val st = check (st, "node isCusp = false", not (#isCusp sp))
              val st = check (st, "node delta = 1", #deltaInvariant sp = 1)
            in st end
        | _ => st
      (* Places above the node: 2 rational branches! *)
      val nodePls = unwrap ("node places", C.placesAtPoint bdg (node, ptOrigin))
      val st = check (st, "nodal cubic has 2 places centered at node", List.length nodePls = 2)
      val cuspPls = unwrap ("cusp places", C.placesAtPoint bdg (cusp, ptOrigin))
      val st = check (st, "cuspidal cubic has 1 place centered at cusp", List.length cuspPls = 1)

      val nodeParamOpt = unwrap ("node param", C.parametrizeRational bdg (node, NONE))
      val st = check (st, "nodal cubic parametrizeRational is SOME", Option.isSome nodeParamOpt)
      val st =
        case nodeParamOpt of
          SOME phi =>
            let
              val st = check (st, "node param pulls back defining poly to 0", verifyMapPullbackZero phi)
              val img = unwrap ("node param img", SM.image bdg phi)
              val st = check (st, "node param image = node", SC.equal bdg (img, C.toScheme node))
            in st end
        | NONE => st

      (* 4. Higher-delta singularity: ramphoid cusp y^2*z^3 - x^5 = 0 has delta(0) = 2, delta(inf) = 4, p_a = 6, g = 0 *)
      val ramphF = pSub qR (pMul qR (pPow qR (y, 2), pPow qR (zV, 3)), pPow qR (x, 5))
      val ramph = C.planeCurve (p2, ramphF)
      val st = check (st, "y^2*z^3 - x^5 p_a = 6", unwrap ("ramph pa", C.arithmeticGenus bdg ramph) = 6)
      val st = check (st, "y^2*z^3 - x^5 g = 0", unwrap ("ramph g", C.geometricGenus bdg ramph) = 0)
      val ramphSings = unwrap ("ramph sings", C.singularPoints bdg factorUniQ ramph)
      val sumDelta = List.foldl (fn (s, acc) => acc + #deltaInvariant s) 0 ramphSings
      val st = check (st, "y^2*z^3 - x^5 sum(delta) = p_a - g = 6", sumDelta = 6)

      (* 4b. 3-nodal rational plane quartic: x^2*y^2 + y^2*z^2 - z^2*x^2 = 0 (p_a = 3, g = 0, even degree -> L(-K_C) conic!) *)
      val q3NodeF = pSub qR (pAdd qR (pMul qR (pPow qR (x, 2), pPow qR (y, 2)),
                                      pMul qR (pPow qR (y, 2), pPow qR (zV, 2))),
                             pMul qR (pPow qR (zV, 2), pPow qR (x, 2)))
      val q3Node = C.planeCurve (p2, q3NodeF)
      val st = check (st, "3-nodal quartic p_a = 3", unwrap ("q3n pa", C.arithmeticGenus bdg q3Node) = 3)
      val st = check (st, "3-nodal quartic g = 0", unwrap ("q3n g", C.geometricGenus bdg q3Node) = 0)
      val q3nSings = unwrap ("q3n sings", C.singularPoints bdg factorUniQ q3Node)
      val st = check (st, "3-nodal quartic has 3 ordinary nodes",
                      List.length q3nSings = 3 andalso List.all (fn sp => #isNode sp andalso #deltaInvariant sp = 1) q3nSings)
      val q3nParamOpt = unwrap ("q3n param", C.parametrizeRational bdg (q3Node, NONE))
      val st = check (st, "3-nodal quartic parametrizeRational via L(-K_C) conic is SOME", Option.isSome q3nParamOpt)
      val st =
        case q3nParamOpt of
          SOME phi => check (st, "3-nodal quartic param pulls back quartic to 0", verifyMapPullbackZero phi)
        | NONE => st

      (* 5. Isomorphism: smooth conic ~= nodal cubic (both birational to P^1 over Q!) *)
      val (isoOk, isoOpt) = unwrap ("conic iso node", C.isIsomorphic bdg (conic, node))
      val st = check (st, "conic isIsomorphic to nodal cubic = true", isoOk andalso Option.isSome isoOpt)
      val (notIsoPl, _) = unwrap ("conic not iso pointless", C.isIsomorphic bdg (conic, pointless))
      val st = check (st, "conic NOT isomorphic to pointless conic over Q", not notIsoPl)

      (* 6. Space curve: twisted cubic in P^3 *)
      val p3 = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3"])
      val sp3 = SC.ambientRingSpec p3
      val x0 = pVar qR (sp3, 0) val x1 = pVar qR (sp3, 1) val x2 = pVar qR (sp3, 2) val x3 = pVar qR (sp3, 3)
      val tcSch = SC.fromPolys (p3, [
        pSub qR (pMul qR (x0, x2), pPow qR (x1, 2)),
        pSub qR (pMul qR (x1, x3), pPow qR (x2, 2)),
        pSub qR (pMul qR (x0, x3), pMul qR (x1, x2))
      ])
      val twCubic = unwrap ("twCubic fromScheme", C.fromScheme bdg tcSch)
      val st = check (st, "twisted cubic not isPlaneCurve", not (C.isPlaneCurve twCubic))
      val st = check (st, "twisted cubic degree = 3", unwrap ("tc deg", C.degree bdg twCubic) = z 3)
      val st = check (st, "twisted cubic g = 0", unwrap ("tc g", C.geometricGenus bdg twCubic) = 0)
    in
      st
    end

  fun testCurveEllipticAndFiniteFields (st : counts) : counts =
    let
      val () = print "[AlgCurve] Elliptic curve / F_5, zetaNumerator, Riemann-Roch, Places...\n"
      val f5 = FF.init (z 5, 1)
      val ff5 = FF.finiteFieldCtx f5
      val f5Ctx = #field ff5
      val f5R = #ring f5Ctx
      val p2 = SC.projectiveSpace (f5Ctx, Vector.fromList ["x", "y", "z"])
      val sp2 = SC.ambientRingSpec p2
      val x = pVar f5R (sp2, 0)
      val y = pVar f5R (sp2, 1)
      val zV = pVar f5R (sp2, 2)

      (* Elliptic curve E / F_5: y^2*z = x^3 + x*z^2 + z^3 *)
      val ellF =
        pSub f5R (pMul f5R (pPow f5R (y, 2), zV),
          pAdd f5R (pPow f5R (x, 3), pAdd f5R (pMul f5R (x, pPow f5R (zV, 2)), pPow f5R (zV, 3))))
      val ell = C.planeCurve (p2, ellF)
      val st = check (st, "E/F_5 p_a = 1", unwrap ("e pa", C.arithmeticGenus bdg ell) = 1)
      val st = check (st, "E/F_5 g = 1", unwrap ("e g", C.geometricGenus bdg ell) = 1)
      val st = check (st, "E/F_5 isNonsingular", C.isNonsingular bdg ell)
      val pts = unwrap ("e pts", C.rationalPoints bdg ff5 ell)
      val st = check (st, "E/F_5 has 9 rational points", List.length pts = 9)
      val pls1 = unwrap ("e places 1", C.places bdg (ell, 1))
      val st = check (st, "E/F_5 has 9 places of degree 1", List.length pls1 = 9)

      (* L-polynomial L_E(T) = 1 + 3*T + 5*T^2 *)
      val lPoly = unwrap ("e zeta", C.zetaNumerator bdg ff5 ell)
      val expectedL = IP.fromCoeffs (Vector.fromList [z 1, z 3, z 5])
      val st = check (st, "E/F_5 zetaNumerator = 1 + 3T + 5T^2", lPoly = expectedL)

      (* Divisor group & Riemann-Roch spaces l(n * P_inf) = n for n = 1, 2, 3, 4 *)
      val dg = unwrap ("e divGrp", C.divisorGroup bdg ell)
      val st = check (st, "E/F_5 deg(K_E) = 0", DV.degree (#canonicalDivisor dg) = 0)
      val ptInf = Vector.fromList [#fromInt f5R (z 0), #fromInt f5R (z 1), #fromInt f5R (z 0)]
      val plsInf = unwrap ("e plsInf", C.placesAtPoint bdg (ell, ptInf))
      val st = check (st, "E/F_5 has 1 place at infinity [0:1:0]", List.length plsInf = 1)
      val pInf = List.hd plsInf
      val rr1 = unwrap ("rr 1*P", C.riemannRochSpace bdg (ell, C.divisorFromPlaces (dg, [(pInf, 1)])))
      val rr2 = unwrap ("rr 2*P", C.riemannRochSpace bdg (ell, C.divisorFromPlaces (dg, [(pInf, 2)])))
      val rr3 = unwrap ("rr 3*P", C.riemannRochSpace bdg (ell, C.divisorFromPlaces (dg, [(pInf, 3)])))
      val st = check (st, "E/F_5 l(1*P_inf) = 1", #dim rr1 = 1)
      val st = check (st, "E/F_5 l(2*P_inf) = 2", #dim rr2 = 2)
      val st = check (st, "E/F_5 l(3*P_inf) = 3", #dim rr3 = 3)
      val xDiv = C.principalDivisor (dg, AF.baseGen (#funField dg))
      val st = check (st, "E/F_5 deg(div(x)) = 0", DV.degree xDiv = 0)

      (* Canonical map for g = 1 -> P^0; canonicalImage & automorphismGroup raise Domain *)
      val cmapE = unwrap ("e cmap", C.canonicalMap bdg ell)
      val st = check (st, "E/F_5 canonicalMap targets P^0",
                      SC.ambientDim (SC.ambientOf (SM.codomain cmapE)) = 0)
      val st = check (st, "E/F_5 parametrizeRational = NONE",
                      not (Option.isSome (unwrap ("e param", C.parametrizeRational bdg (ell, NONE)))))
      val st = expectMathError (st, "E/F_5 canonicalImage raises Domain (g < 2)", MathError.Domain,
                 fn () => C.canonicalImage bdg ell)
      val st = expectMathError (st, "E/F_5 automorphismGroup raises Domain (g < 2)", MathError.Domain,
                 fn () => C.automorphismGroup bdg ell)

      (* Round-trip fromFunctionField *)
      val fldE = unwrap ("e fld", C.functionField bdg ell)
      val ellRT = unwrap ("e fromFF", C.fromFunctionField bdg fldE)
      val st = check (st, "fromFunctionField preserves genus = 1",
                      unwrap ("e rt g", C.geometricGenus bdg ellRT) = 1)
    in
      st
    end

  fun testCurveHigherGenus (st : counts) : counts =
    let
      val () = print "[AlgCurve] Smooth plane quartic (g=3) & hyperelliptic genus-2 / F_5...\n"
      (* 1. Smooth plane quartic over Q: Fermat x^4 + y^4 + z^4 = 0 *)
      val p2Q = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val sp2Q = SC.ambientRingSpec p2Q
      val xQ = pVar qR (sp2Q, 0) val yQ = pVar qR (sp2Q, 1) val zQ = pVar qR (sp2Q, 2)
      val fermatQ = pAdd qR (pPow qR (xQ, 4), pAdd qR (pPow qR (yQ, 4), pPow qR (zQ, 4)))
      val qCurve = C.planeCurve (p2Q, fermatQ)
      val st = check (st, "Fermat quartic p_a = 3", unwrap ("q4 pa", C.arithmeticGenus bdg qCurve) = 3)
      val st = check (st, "Fermat quartic g = 3", unwrap ("q4 g", C.geometricGenus bdg qCurve) = 3)
      val st = check (st, "Fermat quartic isNonsingular", C.isNonsingular bdg qCurve)
      val hypQ4 = unwrap ("q4 isHyp", C.isHyperelliptic bdg qCurve)
      val st = check (st, "Fermat quartic isHyperelliptic = false", not (#isHyperelliptic hypQ4))
      val (canImgQ4, _) = unwrap ("q4 canImg", C.canonicalImage bdg qCurve)
      val st = check (st, "Fermat quartic canonicalImage ambientDim = 2 (P^2)",
                      SC.ambientDim (C.ambientOf canImgQ4) = 2)
      val st = check (st, "Fermat quartic canonicalImage degree = 4",
                      unwrap ("q4 canImg deg", C.degree bdg canImgQ4) = z 4)
      val autQ4 = unwrap ("q4 aut", C.automorphismGroup bdg qCurve)
      val st = check (st, "Fermat quartic / Q |Aut| = 24 (S_4)", #order autQ4 = z 24)
      val st = check (st, "Fermat quartic / Q permAction non-empty", not (List.null (#permAction autQ4)))

      (* 1b. Klein quartic over Q: x^3*y + y^3*z + z^3*x = 0 *)
      val kleinF = pAdd qR (pMul qR (pPow qR (xQ, 3), yQ),
                     pAdd qR (pMul qR (pPow qR (yQ, 3), zQ), pMul qR (pPow qR (zQ, 3), xQ)))
      val klein = C.planeCurve (p2Q, kleinF)
      val st = check (st, "Klein quartic p_a = 3", unwrap ("kl pa", C.arithmeticGenus bdg klein) = 3)
      val st = check (st, "Klein quartic g = 3", unwrap ("kl g", C.geometricGenus bdg klein) = 3)
      val st = check (st, "Klein quartic isHyperelliptic = false",
                      not (#isHyperelliptic (unwrap ("kl isHyp", C.isHyperelliptic bdg klein))))
      val (canKlein, _) = unwrap ("kl canImg", C.canonicalImage bdg klein)
      val st = check (st, "Klein quartic canonicalImage degree = 4",
                      unwrap ("kl canImg deg", C.degree bdg canKlein) = z 4)

      (* 1c. Isomorphic Weierstrass elliptic curves & coordinate-permuted plane quartics over Q *)
      val e1F = pSub qR (pMul qR (pPow qR (yQ, 2), zQ),
                  pAdd qR (pPow qR (xQ, 3), pAdd qR (pMul qR (xQ, pPow qR (zQ, 2)), pPow qR (zQ, 3))))
      val e2F = pSub qR (pMul qR (pPow qR (yQ, 2), zQ),
                  pAdd qR (pPow qR (xQ, 3), pAdd qR (pScale qR (16, pMul qR (xQ, pPow qR (zQ, 2))),
                                                     pScale qR (64, pPow qR (zQ, 3)))))
      val e3F = pSub qR (pMul qR (pPow qR (yQ, 2), zQ),
                  pAdd qR (pPow qR (xQ, 3), pAdd qR (pScale qR (2, pMul qR (xQ, pPow qR (zQ, 2))), pPow qR (zQ, 3))))
      val (eIsoOk, eIsoOpt) = unwrap ("E1 iso E2", C.isIsomorphic bdg (C.planeCurve (p2Q, e1F), C.planeCurve (p2Q, e2F)))
      val st = check (st, "scaled Weierstrass elliptic curves E1 ~= E2 over Q",
                      eIsoOk andalso Option.isSome eIsoOpt
                      andalso verifyMapOnDomain (Option.valOf eIsoOpt)
                      andalso #1 (unwrap ("E1 iso inv", SM.isInvertible bdg (Option.valOf eIsoOpt))))
      val (eNotIso, _) = unwrap ("E1 not iso E3", C.isIsomorphic bdg (C.planeCurve (p2Q, e1F), C.planeCurve (p2Q, e3F)))
      val st = check (st, "non-isomorphic elliptic curves E1 !~= E3 over Q", not eNotIso)
      val qPerm1 = pAdd qR (pPow qR (xQ, 4), pAdd qR (pScale qR (2, pPow qR (yQ, 4)), pScale qR (3, pPow qR (zQ, 4))))
      val qPerm2 = pAdd qR (pScale qR (2, pPow qR (xQ, 4)), pAdd qR (pScale qR (3, pPow qR (yQ, 4)), pPow qR (zQ, 4)))
      val (qpIsoOk, qpIsoOpt) = unwrap ("Q1 iso Q2", C.isIsomorphic bdg (C.planeCurve (p2Q, qPerm1), C.planeCurve (p2Q, qPerm2)))
      val st = check (st, "coordinate-permuted plane quartics isomorphic over Q",
                      qpIsoOk andalso Option.isSome qpIsoOpt
                      andalso verifyMapOnDomain (Option.valOf qpIsoOpt)
                      andalso #1 (unwrap ("Q1 iso inv", SM.isInvertible bdg (Option.valOf qpIsoOpt))))

      (* 2. Hyperelliptic genus-2 curve over F_5: y^2 = x^5 + x + 1 *)
      val f5 = FF.init (z 5, 1)
      val ff5 = FF.finiteFieldCtx f5
      val f5Ctx = #field ff5
      val f5R = #ring f5Ctx
      val a2F5 = SC.affineSpace (f5Ctx, Vector.fromList ["x", "y"])
      val spA2 = SC.ambientRingSpec a2F5
      val xa = pVar f5R (spA2, 0) val ya = pVar f5R (spA2, 1)
      val hypAffF =
        pSub f5R (pPow f5R (ya, 2),
          pAdd f5R (pPow f5R (xa, 5), pAdd f5R (xa, pConst f5R (spA2, 1))))
      val hypAff = C.affinePlaneCurve (f5Ctx, Vector.fromList ["x", "y"], hypAffF)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 geometricGenus = 2",
                      unwrap ("h2 g", C.geometricGenus bdg hypAff) = 2)
      val hypInfo = unwrap ("h2 isHyp", C.isHyperelliptic bdg hypAff)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 isHyperelliptic = true", #isHyperelliptic hypInfo)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 builds Weierstrass model",
                      Option.isSome (#weierstrassModel hypInfo) andalso Option.isSome (#isomorphism hypInfo))
      val (canImgH2, _) = unwrap ("h2 canImg", C.canonicalImage bdg hypAff)
      val st = check (st, "hyperelliptic g=2 canonicalImage has degree 1 (P^1)",
                      unwrap ("h2 canImg deg", C.degree bdg canImgH2) = z 1)
      val wpsH2 = unwrap ("h2 wps", C.weierstrassPoints bdg hypAff)
      val totalWpDeg = List.foldl (fn (wp, acc) => acc + PL.degree (#place wp)) 0 wpsH2
      val totalWpWeight = List.foldl (fn (wp, acc) => acc + PL.degree (#place wp) * (#weight wp)) 0 wpsH2
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 has 6 geometric Weierstrass points (sum deg = 6)",
                      totalWpDeg = 6)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 total Weierstrass weight = g(g^2-1) = 6",
                      totalWpWeight = 6)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 Weierstrass gaps = [1, 3]",
                      List.all (fn wp => #gaps wp = [1, 3]) wpsH2)
      val lPolyH2 = unwrap ("h2 zeta", C.zetaNumerator bdg ff5 hypAff)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 L-poly degree = 4 (= 2g)", IP.degree lPolyH2 = 4)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 L-poly constant term = 1", IP.coeff (lPolyH2, 0) = z 1)
      val st = check (st, "y^2 = x^5 + x + 1 / F_5 L-poly leading coeff = q^g = 25", IP.coeff (lPolyH2, 4) = z 25)

      (* Also split genus-2 over F_5: y^2 = x^5 - x has 6 degree-1 Weierstrass places! *)
      val hypSplitF = pSub f5R (pPow f5R (ya, 2), pSub f5R (pPow f5R (xa, 5), xa))
      val hypSplit = C.affinePlaneCurve (f5Ctx, Vector.fromList ["x", "y"], hypSplitF)
      val wpsSplit = unwrap ("h2split wps", C.weierstrassPoints bdg hypSplit)
      val st = check (st, "y^2 = x^5 - x / F_5 has exactly 6 degree-1 Weierstrass places",
                      List.length wpsSplit = 6 andalso List.all (fn wp => PL.degree (#place wp) = 1) wpsSplit)
      val autSplit = unwrap ("h2split aut", C.automorphismGroup bdg hypSplit)
      val st = check (st, "y^2 = x^5 - x / F_5 |Aut| >= 2 (contains hyperelliptic involution)",
                      IntInf.>= (#order autSplit, z 2))

      (* 3. Hyperelliptic genus-3 curve over F_7: y^2 = x^7 - x -> canonicalImage is a smooth CONIC (deg g-1 = 2 in P^2)! *)
      val f7 = FF.init (z 7, 1)
      val ff7 = FF.finiteFieldCtx f7
      val f7Ctx = #field ff7
      val f7R = #ring f7Ctx
      val a2F7 = SC.affineSpace (f7Ctx, Vector.fromList ["x", "y"])
      val spA27 = SC.ambientRingSpec a2F7
      val x7 = pVar f7R (spA27, 0) val y7 = pVar f7R (spA27, 1)
      val hyp3F = pSub f7R (pPow f7R (y7, 2), pSub f7R (pPow f7R (x7, 7), x7))
      val hyp3 = C.affinePlaneCurve (f7Ctx, Vector.fromList ["x", "y"], hyp3F)
      val st = check (st, "y^2 = x^7 - x / F_7 geometricGenus = 3", unwrap ("h3 g", C.geometricGenus bdg hyp3) = 3)
      val (canImgH3, _) = unwrap ("h3 canImg", C.canonicalImage bdg hyp3)
      val st = check (st, "hyperelliptic g=3 canonicalImage is a conic (deg = g - 1 = 2 in P^2)",
                      SC.ambientDim (C.ambientOf canImgH3) = 2
                      andalso unwrap ("h3 canImg deg", C.degree bdg canImgH3) = z 2)
      val hyp3Info = unwrap ("h3 isHyp", C.isHyperelliptic bdg hyp3)
      val st = check (st, "y^2 = x^7 - x / F_7 isHyperelliptic = true with Weierstrass model",
                      #isHyperelliptic hyp3Info andalso Option.isSome (#weierstrassModel hyp3Info))

      (* Error checks *)
      val st = expectMathError (st, "fromScheme rejects P^2 (dim 2)", MathError.Domain,
                 fn () => C.fromScheme bdg (SC.ambientAsScheme p2Q))
      val st = expectMathError (st, "functionField rejects reducible x^2 - y^2 = 0", MathError.Domain,
                 fn () => C.functionField bdg (C.planeCurve (p2Q, pSub qR (pPow qR (xQ, 2), pPow qR (yQ, 2)))))
      val st = expectMathError (st, "places rejects infinite base field Q", MathError.Unsupported,
                 fn () => C.places bdg (qCurve, 1))
    in
      st
    end

  (* ====================================================================== *)
  (* Part 2: AlgSurface (H126) Verification                                 *)
  (* ====================================================================== *)

  fun testSurfaceP2QuadricK3Quintic (st : counts) : counts =
    let
      val () = print "[AlgSurface] P^2, smooth quadric, quartic K3, (2,3) K3, weighted K3, smooth quintic...\n"
      (* 1. P^2 *)
      val p2 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val surfP2 = unwrap ("P^2 surface", S.fromScheme bdg (SC.ambientAsScheme p2))
      val invP2 = unwrap ("P^2 inv", S.invariants bdg surfP2)
      val st = check (st, "P^2 (p_g, q, K^2, chi) = (0, 0, 9, 1)",
                      #geometricGenus invP2 = 0 andalso #irregularity invP2 = 0
                      andalso #canonicalSelfInt invP2 = 9 andalso #eulerChar invP2 = 1)
      val st = check (st, "P^2 kodairaEnriquesType = (Rational, ~1)",
                      unwrap ("P^2 ke", S.kodairaEnriquesType bdg surfP2) = (S.Rational, ~1))
      val st = check (st, "P^2 isMinimal = true", #isMinimal invP2)
      val st = check (st, "P^2 isRational = true", unwrap ("P^2 rat", S.isRational bdg surfP2))
      val st = check (st, "P^2 isDelPezzo = (true, SOME 9)", unwrap ("P^2 dp", S.isDelPezzo bdg surfP2) = (true, SOME 9))
      val st = check (st, "P^2 isK3Surface = false", not (unwrap ("P^2 k3", S.isK3Surface bdg surfP2)))
      val st = check (st, "P^2 parametrizeDelPezzo is SOME",
                      Option.isSome (unwrap ("P^2 dpParam", S.parametrizeDelPezzo bdg surfP2)))
      val st = expectMathError (st, "P^2 canonicalMap raises Domain (p_g = 0)", MathError.Domain,
                 fn () => S.canonicalMap bdg surfP2)

      (* 2. Smooth quadric in P^3: x0*x3 - x1*x2 = 0 *)
      val p3 = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3"])
      val sp3 = SC.ambientRingSpec p3
      val x0 = pVar qR (sp3, 0) val x1 = pVar qR (sp3, 1) val x2 = pVar qR (sp3, 2) val x3 = pVar qR (sp3, 3)
      val quadF = pSub qR (pMul qR (x0, x3), pMul qR (x1, x2))
      val quad = S.hypersurfaceP3 (qF, Vector.fromList ["x0", "x1", "x2", "x3"], quadF)
      val invQ = unwrap ("quad inv", S.invariants bdg quad)
      val st = check (st, "Quadric (p_g, q, K^2, chi) = (0, 0, 8, 1)",
                      #geometricGenus invQ = 0 andalso #irregularity invQ = 0
                      andalso #canonicalSelfInt invQ = 8 andalso #eulerChar invQ = 1)
      val st = check (st, "Quadric isDelPezzo = (true, SOME 8)",
                      unwrap ("quad dp", S.isDelPezzo bdg quad) = (true, SOME 8))
      val st = check (st, "Quadric isNonsingular", S.isNonsingular bdg quad)
      val quadParamOpt = unwrap ("quad param", S.parametrizeDelPezzo bdg quad)
      val st = check (st, "Quadric parametrizeDelPezzo is SOME", Option.isSome quadParamOpt)
      val st =
        case quadParamOpt of
          SOME phi =>
            let
              val st = check (st, "Quadric param pulls back x0*x3-x1*x2 to 0", verifyMapPullbackZero phi)
              val (invOk, _) = unwrap ("quad param inv", SM.isInvertible bdg phi)
              val st = check (st, "Quadric param isInvertible", invOk)
            in st end
        | NONE => st
      (* Pointless quadric x0^2 + x1^2 + x2^2 + x3^2 = 0 / Q -> parametrizeDelPezzo = NONE *)
      val anisoQ = S.hypersurfaceP3 (qF, Vector.fromList ["x0", "x1", "x2", "x3"],
        pAdd qR (pPow qR (x0, 2), pAdd qR (pPow qR (x1, 2), pAdd qR (pPow qR (x2, 2), pPow qR (x3, 2)))))
      val st = check (st, "Anisotropic quadric / Q parametrizeDelPezzo = NONE",
                      not (Option.isSome (unwrap ("aniso param", S.parametrizeDelPezzo bdg anisoQ))))

      (* 3. Smooth quartic K3 surface: x0^4 + x1^4 + x2^4 + x3^4 = 0 in P^3 *)
      val k3F = pAdd qR (pPow qR (x0, 4), pAdd qR (pPow qR (x1, 4), pAdd qR (pPow qR (x2, 4), pPow qR (x3, 4))))
      val k3 = unwrap ("k3Surface", S.k3Surface bdg (qF, [k3F]))
      val invK3 = unwrap ("k3 inv", S.invariants bdg k3)
      val st = check (st, "Quartic K3 (p_g, q, K^2, chi) = (1, 0, 0, 2)",
                      #geometricGenus invK3 = 1 andalso #irregularity invK3 = 0
                      andalso #canonicalSelfInt invK3 = 0 andalso #eulerChar invK3 = 2)
      val st = check (st, "Quartic K3 kodairaEnriquesType = (K3, 0)",
                      unwrap ("k3 ke", S.kodairaEnriquesType bdg k3) = (S.K3, 0))
      val st = check (st, "Quartic K3 isK3Surface = true", unwrap ("k3 chk", S.isK3Surface bdg k3))
      val st = check (st, "Quartic K3 isRational = false", not (unwrap ("k3 rat", S.isRational bdg k3)))
      val st = check (st, "Quartic K3 P_2 = 1", unwrap ("k3 p2", S.plurigenus bdg (k3, 2)) = 1)
      val cmapK3 = unwrap ("k3 cmap", S.canonicalMap bdg k3)
      val st = check (st, "Quartic K3 canonicalMap targets P^0",
                      SC.ambientDim (SC.ambientOf (SM.codomain cmapK3)) = 0)

      (* (2, 3) Complete intersection K3 in P^4 *)
      val p4 = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3", "x4"])
      val sp4 = SC.ambientRingSpec p4
      val y0 = pVar qR (sp4, 0) val y1 = pVar qR (sp4, 1) val y2 = pVar qR (sp4, 2)
      val y3 = pVar qR (sp4, 3) val y4 = pVar qR (sp4, 4)
      val k3Q2 = pAdd qR (pPow qR (y0, 2), pAdd qR (pPow qR (y1, 2), pAdd qR (pPow qR (y2, 2), pAdd qR (pPow qR (y3, 2), pPow qR (y4, 2)))))
      val k3C3 = pAdd qR (pPow qR (y0, 3), pAdd qR (pScale qR (2, pPow qR (y1, 3)),
                   pAdd qR (pScale qR (3, pPow qR (y2, 3)), pAdd qR (pScale qR (5, pPow qR (y3, 3)), pScale qR (7, pPow qR (y4, 3))))))
      val k3CI = unwrap ("(2,3) K3", S.k3Surface bdg (qF, [k3Q2, k3C3]))
      val st = check (st, "(2,3) CI in P^4 isK3Surface = true", unwrap ("ci k3", S.isK3Surface bdg k3CI))
      val st = check (st, "(2,3) CI in P^4 degree = 6", unwrap ("ci deg", S.degree bdg k3CI) = z 6)

      (* Weighted K3 in P(1, 1, 1, 3): x3^2 - x0^6 - x1^6 - x2^6 = 0 *)
      val wK3F = pSub qR (pPow qR (x3, 2), pAdd qR (pPow qR (x0, 6), pAdd qR (pPow qR (x1, 6), pPow qR (x2, 6))))
      val wK3 = unwrap ("weighted K3", S.k3Surface bdg (qF, [wK3F]))
      val st = check (st, "Weighted K3 in P(1,1,1,3) isK3Surface = true", unwrap ("wk3 chk", S.isK3Surface bdg wK3))

      (* (2, 2, 2) Complete intersection K3 in P^5 *)
      val p5 = SC.projectiveSpace (qF, Vector.fromList ["z0", "z1", "z2", "z3", "z4", "z5"])
      val sp5 = SC.ambientRingSpec p5
      val z0 = pVar qR (sp5, 0) val z1 = pVar qR (sp5, 1) val z2 = pVar qR (sp5, 2)
      val z3 = pVar qR (sp5, 3) val z4 = pVar qR (sp5, 4) val z5 = pVar qR (sp5, 5)
      val k3_222_1 = pAdd qR (pPow qR (z0, 2), pAdd qR (pPow qR (z1, 2), pAdd qR (pPow qR (z2, 2),
                       pAdd qR (pPow qR (z3, 2), pAdd qR (pPow qR (z4, 2), pPow qR (z5, 2))))))
      val k3_222_2 = pAdd qR (pPow qR (z1, 2), pAdd qR (pScale qR (2, pPow qR (z2, 2)),
                       pAdd qR (pScale qR (3, pPow qR (z3, 2)), pAdd qR (pScale qR (5, pPow qR (z4, 2)),
                                                                         pScale qR (7, pPow qR (z5, 2))))))
      val k3_222_3 = pAdd qR (pPow qR (z0, 2), pAdd qR (pScale qR (3, pPow qR (z1, 2)),
                       pAdd qR (pScale qR (7, pPow qR (z2, 2)), pAdd qR (pScale qR (11, pPow qR (z3, 2)),
                                                                         pAdd qR (pScale qR (13, pPow qR (z4, 2)),
                                                                                  pScale qR (17, pPow qR (z5, 2)))))))
      val k3CI222 = unwrap ("(2,2,2) K3", S.k3Surface bdg (qF, [k3_222_1, k3_222_2, k3_222_3]))
      val st = check (st, "(2,2,2) CI in P^5 isK3Surface = true", unwrap ("222 k3", S.isK3Surface bdg k3CI222))
      val st = check (st, "(2,2,2) CI in P^5 degree = 8", unwrap ("222 deg", S.degree bdg k3CI222) = z 8)

      (* Product-projective P^1 x P^1 surface *)
      val p1xp1 = SC.productProjectiveSpace (qF, Vector.fromList ["a0", "a1", "b0", "b1"], Vector.fromList [1, 1])
      val sP1xP1 = unwrap ("P1xP1 surf", S.fromScheme bdg (SC.ambientAsScheme p1xp1))
      val st = check (st, "P^1 x P^1 isDelPezzo = (true, SOME 8)",
                      unwrap ("p1xp1 dp", S.isDelPezzo bdg sP1xP1) = (true, SOME 8))
      val st = check (st, "P^1 x P^1 parametrizeDelPezzo is SOME",
                      Option.isSome (unwrap ("p1xp1 param", S.parametrizeDelPezzo bdg sP1xP1)))

      (* 4. Smooth quintic surface in P^3: x0^5 + x1^5 + x2^5 + x3^5 = 0 *)
      val q5F = pAdd qR (pPow qR (x0, 5), pAdd qR (pPow qR (x1, 5), pAdd qR (pPow qR (x2, 5), pPow qR (x3, 5))))
      val q5 = S.hypersurfaceP3 (qF, Vector.fromList ["x0", "x1", "x2", "x3"], q5F)
      val invQ5 = unwrap ("q5 inv", S.invariants bdg q5)
      val st = check (st, "Smooth quintic (p_g, q, K^2, chi) = (4, 0, 5, 5)",
                      #geometricGenus invQ5 = 4 andalso #irregularity invQ5 = 0
                      andalso #canonicalSelfInt invQ5 = 5 andalso #eulerChar invQ5 = 5)
      val st = check (st, "Smooth quintic kodairaEnriquesType = (GeneralType, 2)",
                      unwrap ("q5 ke", S.kodairaEnriquesType bdg q5) = (S.GeneralType, 2))
      val st = check (st, "Smooth quintic P_2 = 10", unwrap ("q5 p2", S.plurigenus bdg (q5, 2)) = 10)
      val adjQ5 = unwrap ("q5 adj(1,0)", S.adjointLinearSystem bdg (q5, 1, 0))
      val st = check (st, "Smooth quintic |K_S| has 4 sections", LS.vectorSpaceDim adjQ5 = 4)
      val cmapQ5 = unwrap ("q5 cmap", S.canonicalMap bdg q5)
      val st = check (st, "Smooth quintic canonicalMap targets P^3",
                      SC.ambientDim (SC.ambientOf (SM.codomain cmapQ5)) = 3)
      val p2mapQ5 = unwrap ("q5 p2map", S.pluricanonicalMap bdg (q5, 2))
      val st = check (st, "Smooth quintic pluricanonicalMap(2) targets P^9",
                      SC.ambientDim (SC.ambientOf (SM.codomain p2mapQ5)) = 9)
    in
      st
    end

  fun testSurfaceDelPezzoAllDegrees (st : counts) : counts =
    let
      val () = print "[AlgSurface] Del Pezzo surfaces (deg 1, 2, 3 with 27 lines, 4 with 16 lines)...\n"
      (* 1. Fermat cubic over F_7: x^3 + y^3 + z^3 + w^3 = 0 has ALL 27 rational lines! *)
      val f7 = FF.init (z 7, 1)
      val ff7 = FF.finiteFieldCtx f7
      val f7Ctx = #field ff7
      val f7R = #ring f7Ctx
      val p3F7 = SC.projectiveSpace (f7Ctx, Vector.fromList ["x", "y", "z", "w"])
      val sp3F7 = SC.ambientRingSpec p3F7
      val xf = pVar f7R (sp3F7, 0) val yf = pVar f7R (sp3F7, 1) val zf = pVar f7R (sp3F7, 2) val wf = pVar f7R (sp3F7, 3)
      val fermatCub7F = pAdd f7R (pPow f7R (xf, 3), pAdd f7R (pPow f7R (yf, 3), pAdd f7R (pPow f7R (zf, 3), pPow f7R (wf, 3))))
      val fermatCub7 = S.hypersurfaceP3 (f7Ctx, Vector.fromList ["x", "y", "z", "w"], fermatCub7F)
      val invC7 = unwrap ("cub7 inv", S.invariants bdg fermatCub7)
      val st = check (st, "Fermat cubic / F_7 (p_g, q, K^2, chi) = (0, 0, 3, 1)",
                      #geometricGenus invC7 = 0 andalso #irregularity invC7 = 0
                      andalso #canonicalSelfInt invC7 = 3 andalso #eulerChar invC7 = 1)
      val st = check (st, "Fermat cubic / F_7 isDelPezzo = (true, SOME 3)",
                      unwrap ("cub7 dp", S.isDelPezzo bdg fermatCub7) = (true, SOME 3))
      val dp7Info = unwrap ("cub7 dpAnalysis", S.delPezzoAnalysis bdg fermatCub7)
      val st = check (st, "Fermat cubic / F_7 has EXACTLY 27 rational lines!",
                      List.length (#lines dp7Info) = 27)
      val st = check (st, "Fermat cubic / F_7 every line is a subscheme of S_3",
                      List.all (fn ln => SC.isSubscheme bdg (ln, S.toScheme fermatCub7)) (#lines dp7Info))
      val cub7ParamOpt = unwrap ("cub7 param", S.parametrizeDelPezzo bdg fermatCub7)
      val st = check (st, "Fermat cubic / F_7 parametrizeDelPezzo is SOME", Option.isSome cub7ParamOpt)
      val st =
        case cub7ParamOpt of
          SOME phi => check (st, "Fermat cubic / F_7 param pulls back cubic to 0", verifyMapPullbackZero phi)
        | NONE => st
      val minC7 = unwrap ("cub7 contract", S.contractMinusOneCurves bdg fermatCub7)
      val st = check (st, "Fermat cubic / F_7 contractMinusOneCurves contracts 5 (-1)-lines",
                      List.length (#contractedCurves minC7) = 5)
      val st = check (st, "Fermat cubic / F_7 minimal model has K^2 = 8 (smooth quadric)",
                      unwrap ("minC7 k2", S.canonicalSelfIntersection bdg (#minimalSurface minC7)) = 8)

      (* 2. Clebsch diagonal cubic over Q: x^3 + y^3 + z^3 + w^3 - (x+y+z+w)^3 = 0 *)
      val p3Q = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z", "w"])
      val sp3Q = SC.ambientRingSpec p3Q
      val xq = pVar qR (sp3Q, 0) val yq = pVar qR (sp3Q, 1) val zq = pVar qR (sp3Q, 2) val wq = pVar qR (sp3Q, 3)
      val sumQ = pAdd qR (xq, pAdd qR (yq, pAdd qR (zq, wq)))
      val clebschF =
        pSub qR (pAdd qR (pPow qR (xq, 3), pAdd qR (pPow qR (yq, 3), pAdd qR (pPow qR (zq, 3), pPow qR (wq, 3)))),
                 pPow qR (sumQ, 3))
      val clebsch = unwrap ("clebsch delPezzo", S.delPezzo bdg (qF, 3, [clebschF]))
      val clebInfo = unwrap ("clebsch analysis", S.delPezzoAnalysis bdg clebsch)
      val st = check (st, "Clebsch cubic / Q finds all 15 Q-rational lines",
                      List.length (#lines clebInfo) = 15)
      val clebParamOpt = unwrap ("clebsch param", S.parametrizeDelPezzo bdg clebsch)
      val st = check (st, "Clebsch cubic / Q parametrizeDelPezzo is SOME", Option.isSome clebParamOpt)
      val st =
        case clebParamOpt of
          SOME phi => check (st, "Clebsch cubic / Q param pulls back cubic to 0", verifyMapPullbackZero phi)
        | NONE => st

      (* 3. Fermat cubic & Clebsch cubic over Q with AlgClosure: delPezzoLines finds ALL 27 geometric lines! *)
      val fermatCubQF = pAdd qR (pPow qR (xq, 3), pAdd qR (pPow qR (yq, 3), pAdd qR (pPow qR (zq, 3), pPow qR (wq, 3))))
      val fermatCubQ = S.hypersurfaceP3 (qF, Vector.fromList ["x", "y", "z", "w"], fermatCubQF)
      val acQ = AC.init (#math bdg, qF)
      val (acQ1, geomLines27) = unwrap ("fermat27", S.delPezzoLines bdg (acQ, fermatCubQ))
      val st = check (st, "Fermat cubic / Q delPezzoLines over AlgClosure finds EXACTLY 27 lines!",
                      List.length geomLines27 = 27
                      andalso List.all (fn eqs => List.length eqs = 2) geomLines27)
      val _ = acQ1
      val acCleb = AC.init (#math bdg, qF)
      val (_, clebLines27) = unwrap ("clebsch27", S.delPezzoLines bdg (acCleb, clebsch))
      val st = check (st, "Clebsch cubic / Q delPezzoLines over AlgClosure finds EXACTLY 27 lines!",
                      List.length clebLines27 = 27
                      andalso List.all (fn eqs => List.length eqs = 2) clebLines27)

      (* 4. Degree-4 Del Pezzo in P^4: V(Q1, Q2) -> EXACTLY 16 geometric lines over AlgClosure! *)
      val p4Q = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3", "x4"])
      val sp4Q = SC.ambientRingSpec p4Q
      val u0 = pVar qR (sp4Q, 0) val u1 = pVar qR (sp4Q, 1) val u2 = pVar qR (sp4Q, 2)
      val u3 = pVar qR (sp4Q, 3) val u4 = pVar qR (sp4Q, 4)
      val dp4Q1 = pAdd qR (pPow qR (u0, 2), pAdd qR (pPow qR (u1, 2), pAdd qR (pPow qR (u2, 2), pAdd qR (pPow qR (u3, 2), pPow qR (u4, 2)))))
      val dp4Q2 = pAdd qR (pPow qR (u1, 2), pAdd qR (pScale qR (2, pPow qR (u2, 2)),
                    pAdd qR (pScale qR (3, pPow qR (u3, 2)), pScale qR (4, pPow qR (u4, 2)))))
      val dp4 = unwrap ("dp4", S.delPezzo bdg (qF, 4, [dp4Q1, dp4Q2]))
      val invDP4 = unwrap ("dp4 inv", S.invariants bdg dp4)
      val st = check (st, "Del Pezzo deg 4 (p_g, q, K^2, chi) = (0, 0, 4, 1)",
                      #geometricGenus invDP4 = 0 andalso #irregularity invDP4 = 0
                      andalso #canonicalSelfInt invDP4 = 4 andalso #eulerChar invDP4 = 1)
      val acQ4 = AC.init (#math bdg, qF)
      val (_, geomLines16) = unwrap ("dp4 lines16", S.delPezzoLines bdg (acQ4, dp4))
      val st = check (st, "Del Pezzo deg 4 delPezzoLines over AlgClosure finds EXACTLY 16 lines!",
                      List.length geomLines16 = 16
                      andalso List.all (fn eqs => List.length eqs = 3) geomLines16)

      (* 4b. Degree-5 Del Pezzo in P^5 (NOT a complete intersection: 5 quadrics! Bl_{4 pts}(P^2)!) *)
      val f5 = FF.init (z 5, 1)
      val ff5 = FF.finiteFieldCtx f5
      val f5Ctx = #field ff5
      val f5R = #ring f5Ctx
      val p5F5 = SC.projectiveSpace (f5Ctx, Vector.fromList ["z0", "z1", "z2", "z3", "z4", "z5"])
      val sp5F5 = SC.ambientRingSpec p5F5
      val w0 = pVar f5R (sp5F5, 0) val w1 = pVar f5R (sp5F5, 1) val w2 = pVar f5R (sp5F5, 2)
      val w3 = pVar f5R (sp5F5, 3) val w4 = pVar f5R (sp5F5, 4) val w5 = pVar f5R (sp5F5, 5)
      val dp5Eqs = [
        pAdd f5R (pMul f5R (w3, pSub f5R (w0, w1)), pMul f5R (w1, w2)),
        pSub f5R (pMul f5R (w5, pSub f5R (w0, w1)), pMul f5R (w0, w4)),
        pAdd f5R (pMul f5R (w2, w5), pMul f5R (w0, pSub f5R (w3, w5))),
        pSub f5R (pMul f5R (w4, w3), pMul f5R (w1, pSub f5R (w3, w5))),
        pAdd f5R (pMul f5R (w4, pSub f5R (w0, w2)), pMul f5R (w1, w2))
      ]
      val dp5 = unwrap ("dp5", S.delPezzo bdg (f5Ctx, 5, dp5Eqs))
      val invDP5 = unwrap ("dp5 inv", S.invariants bdg dp5)
      val st = check (st, "Del Pezzo deg 5 non-CI (p_g, q, K^2, chi) = (0, 0, 5, 1)",
                      #geometricGenus invDP5 = 0 andalso #irregularity invDP5 = 0
                      andalso #canonicalSelfInt invDP5 = 5 andalso #eulerChar invDP5 = 1)
      val dp5Info = unwrap ("dp5 analysis", S.delPezzoAnalysis bdg dp5)
      val st = check (st, "Del Pezzo deg 5 / F_5 finds EXACTLY 10 rational (-1)-lines!",
                      List.length (#lines dp5Info) = 10)

      (* Degree-4 Del Pezzo with rational line over F_7: parametrizeDelPezzo works! *)
      val p4F7 = SC.projectiveSpace (f7Ctx, Vector.fromList ["x0", "x1", "x2", "x3", "x4"])
      val sp4F7 = SC.ambientRingSpec p4F7
      val v0 = pVar f7R (sp4F7, 0) val v1 = pVar f7R (sp4F7, 1) val v2 = pVar f7R (sp4F7, 2)
      val v3 = pVar f7R (sp4F7, 3) val v4 = pVar f7R (sp4F7, 4)
      val q1F7 = pAdd f7R (pMul f7R (v0, v1), pAdd f7R (pMul f7R (v2, v3), pPow f7R (v4, 2)))
      val q2F7 = pAdd f7R (pMul f7R (v0, v2), pAdd f7R (pMul f7R (v1, v4), pAdd f7R (pMul f7R (v2, v4), pPow f7R (v3, 2))))
      val dp4F7 = unwrap ("dp4 F7", S.delPezzo bdg (f7Ctx, 4, [q1F7, q2F7]))
      val dp4ParamOpt = unwrap ("dp4 F7 param", S.parametrizeDelPezzo bdg dp4F7)
      val st = check (st, "Del Pezzo deg 4 / F_7 parametrizeDelPezzo is SOME", Option.isSome dp4ParamOpt)
      val st =
        case dp4ParamOpt of
          SOME phi => check (st, "Del Pezzo deg 4 / F_7 param pulls back Q1, Q2 to 0", verifyMapPullbackZero phi)
        | NONE => st

      (* 5. Weighted Del Pezzo degree 2 in P(1,1,1,2) and degree 1 in P(1,1,2,3) *)
      val dp2F = pSub qR (pPow qR (wq, 2), pAdd qR (pPow qR (xq, 4), pAdd qR (pPow qR (yq, 4), pPow qR (zq, 4))))
      val dp2 = unwrap ("dp2", S.delPezzo bdg (qF, 2, [dp2F]))
      val st = check (st, "Weighted Del Pezzo deg 2 isDelPezzo = (true, SOME 2)",
                      unwrap ("dp2 chk", S.isDelPezzo bdg dp2) = (true, SOME 2))
      val st = check (st, "Weighted Del Pezzo deg 2 K^2 = 2",
                      unwrap ("dp2 k2", S.canonicalSelfIntersection bdg dp2) = 2)

      val dp1F = pSub qR (pPow qR (wq, 2), pAdd qR (pPow qR (zq, 3), pAdd qR (pPow qR (xq, 6), pPow qR (yq, 6))))
      val dp1 = unwrap ("dp1", S.delPezzo bdg (qF, 1, [dp1F]))
      val st = check (st, "Weighted Del Pezzo deg 1 isDelPezzo = (true, SOME 1)",
                      unwrap ("dp1 chk", S.isDelPezzo bdg dp1) = (true, SOME 1))
      val st = check (st, "Weighted Del Pezzo deg 1 K^2 = 1",
                      unwrap ("dp1 k2", S.canonicalSelfIntersection bdg dp1) = 1)
    in
      st
    end

  fun testSurfaceSingularitiesAndDesing (st : counts) : counts =
    let
      val () = print "[AlgSurface] ADE singularities, Beck-Schicho resolveSing, cones, monoid quartics...\n"
      val p3 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z", "w"])
      val sp3 = SC.ambientRingSpec p3
      val x = pVar qR (sp3, 0) val y = pVar qR (sp3, 1) val zV = pVar qR (sp3, 2) val w = pVar qR (sp3, 3)

      (* 1. Cayley nodal cubic: x*y*z + x*y*w + x*z*w + y*z*w = 0 (4 A1 nodes!) *)
      val cayleyF =
        pAdd qR (pMul qR (x, pMul qR (y, zV)),
          pAdd qR (pMul qR (x, pMul qR (y, w)),
            pAdd qR (pMul qR (x, pMul qR (zV, w)), pMul qR (y, pMul qR (zV, w)))))
      val cayley = S.hypersurfaceP3 (qF, Vector.fromList ["x", "y", "z", "w"], cayleyF)
      val st = check (st, "Cayley cubic not isNonsingular", not (S.isNonsingular bdg cayley))
      val (simpleOk, adeTypes) = unwrap ("cayley simple", S.isOnlySimpleSingularities bdg cayley)
      val st = check (st, "Cayley cubic has only simple (ADE) singularities", simpleOk)
      val st = check (st, "Cayley cubic has 4 A1 singularities",
                      adeTypes = ["A1", "A1", "A1", "A1"])
      val desCayley = unwrap ("cayley desing", S.resolveSing bdg cayley)
      val st = check (st, "Cayley cubic resolveSing has 4 components with canonicalOrder = 0",
                      List.length (#components desCayley) = 4
                      andalso #isOnlySimpleSing desCayley
                      andalso List.all (fn comp => #canonicalOrder comp = 0) (#components desCayley))

      (* 1b. A2, D4, and E6 Du Val surface singularities *)
      val a2F = pAdd qR (pMul qR (w, pMul qR (x, y)),
                  pAdd qR (pPow qR (zV, 3), pAdd qR (pPow qR (x, 3), pPow qR (y, 3))))
      val a2Surf = S.hypersurfaceP3 (qF, Vector.fromList ["x", "y", "z", "w"], a2F)
      val (a2Ok, a2Types) = unwrap ("a2 simple", S.isOnlySimpleSingularities bdg a2Surf)
      val st = check (st, "w*x*y + z^3 + x^3 + y^3 has simple A2 singularity",
                      a2Ok andalso List.exists (fn t => t = "A2") a2Types)

      val d4F = pAdd qR (pMul qR (w, pPow qR (zV, 2)),
                  pAdd qR (pPow qR (x, 3), pAdd qR (pPow qR (y, 3), pPow qR (zV, 3))))
      val d4Surf = S.hypersurfaceP3 (qF, Vector.fromList ["x", "y", "z", "w"], d4F)
      val (d4Ok, d4Types) = unwrap ("d4 simple", S.isOnlySimpleSingularities bdg d4Surf)
      val st = check (st, "w*z^2 + x^3 + y^3 + z^3 has simple D4 singularity",
                      d4Ok andalso List.exists (fn t => t = "D4") d4Types)

      val e6F = pAdd qR (pMul qR (pPow qR (w, 2), pPow qR (zV, 2)),
                  pAdd qR (pMul qR (w, pPow qR (x, 3)),
                    pAdd qR (pPow qR (y, 4), pAdd qR (pPow qR (x, 4), pPow qR (zV, 4)))))
      val e6Surf = S.hypersurfaceP3 (qF, Vector.fromList ["x", "y", "z", "w"], e6F)
      val (e6Ok, e6Types) = unwrap ("e6 simple", S.isOnlySimpleSingularities bdg e6Surf)
      val st = check (st, "w^2*z^2 + w*x^3 + y^4 + x^4 + z^4 has simple E6 singularity",
                      e6Ok andalso List.exists (fn t => t = "E6") e6Types)

      (* 2. Cubic cone: x^3 + y^3 + z^3 = 0 (elliptic triple point at [0:0:0:1], ruled over elliptic curve!) *)
      val coneF = pAdd qR (pPow qR (x, 3), pAdd qR (pPow qR (y, 3), pPow qR (zV, 3)))
      val cone = S.hypersurfaceP3 (qF, Vector.fromList ["x", "y", "z", "w"], coneF)
      val (coneSimple, _) = unwrap ("cone simple", S.isOnlySimpleSingularities bdg cone)
      val st = check (st, "Cubic cone NOT simple singularities", not coneSimple)
      val desCone = unwrap ("cone desing", S.resolveSing bdg cone)
      val st = check (st, "Cubic cone resolveSing canonicalOrder = ~1",
                      not (#isOnlySimpleSing desCone)
                      andalso List.exists (fn comp => #canonicalOrder comp = ~1) (#components desCone))
      val st = check (st, "Cubic cone kodairaEnriquesType = (Ruled {baseGenus = 1}, ~1)",
                      unwrap ("cone ke", S.kodairaEnriquesType bdg cone) = (S.Ruled {baseGenus = 1}, ~1))
      val st = check (st, "Cubic cone isDelPezzo = (false, NONE)",
                      unwrap ("cone dp", S.isDelPezzo bdg cone) = (false, NONE))

      (* 3. Monoid quartic with a triple point: w*(x^3 + y^3 + z^3) + x^4 + y^4 + z^4 = 0 -> Rational! *)
      val monoidF =
        pAdd qR (pMul qR (w, pAdd qR (pPow qR (x, 3), pAdd qR (pPow qR (y, 3), pPow qR (zV, 3)))),
                 pAdd qR (pPow qR (x, 4), pAdd qR (pPow qR (y, 4), pPow qR (zV, 4))))
      val monoid = S.hypersurfaceP3 (qF, Vector.fromList ["x", "y", "z", "w"], monoidF)
      val st = check (st, "Monoid quartic desingularized p_g = 0",
                      unwrap ("monoid pg", S.geometricGenus bdg monoid) = 0)
      val st = check (st, "Monoid quartic isRational = true",
                      unwrap ("monoid rat", S.isRational bdg monoid))
      val st = check (st, "Monoid quartic isK3Surface = false",
                      not (unwrap ("monoid k3", S.isK3Surface bdg monoid)))
      val monParamOpt = unwrap ("monoid param", S.parametrizeRational bdg monoid)
      val st =
        case monParamOpt of
          SOME (S.P2Param phi) =>
            check (st, "Monoid quartic parametrizeRational returns verified P2Param", verifyMapPullbackZero phi)
        | _ => check (st, "Monoid quartic parametrizeRational returns P2Param", false)
    in
      st
    end

  fun runAll () =
    let
      val st = {passed = 0, failed = 0}
      val st = testCurveConicsAndRational st
      val st = testCurveEllipticAndFiniteFields st
      val st = testCurveHigherGenus st
      val st = testSurfaceP2QuadricK3Quintic st
      val st = testSurfaceDelPezzoAllDegrees st
      val st = testSurfaceSingularitiesAndDesing st
      val () =
        print ("=== CurveSurfaceTest Summary: "
               ^ Int.toString (#passed st) ^ " passed, "
               ^ Int.toString (#failed st) ^ " failed ===\n")
    in
      if #failed st > 0 then
        raise Fail ("curve_surface_test failed with " ^ Int.toString (#failed st) ^ " failures")
      else print "PASS curve_surface_test\n"
    end
end

val () = CurveSurfaceTest.runAll ()
