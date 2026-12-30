(* libraries: rational random collections math/algebra math/nt math/poly math/realinf math/linalg sparse/exact math/commalg math/funfield math/polytope *)
(* Comprehensive verification suite for Pillar 6 Milestone P6.M4b
   (`Scheme` H122, `SchemeMap` H122, `LinearSystem` H122, `Sheaf` H123),
   cross-checked against live Singular 4.3.2 ground-truth outputs and
   verified inside a 16 MiB fixed-heap VM. *)

structure SchemeSheafTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure PC = PolyCtx
  structure PF = PolyFactor
  structure IP = IntPoly
  structure RP = RatPoly
  structure AC = AlgClosure
  structure PI = PolyIdeal
  structure PM = PModule
  structure SC = Scheme
  structure SM = SchemeMap
  structure LS = LinearSystem
  structure SH = Sheaf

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

  val bdg : SC.budget = {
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
  fun qr (a : int, b : int) : R.t = R.make (z a, z b)

  fun factorUniQ (p : R.t PC.poly) : R.t * (R.t PC.poly * int) list =
    let
      val (lc, facs) = PF.factorRatPoly (RP.fromCoeffs p)
    in
      (lc, List.map (fn (g, e) => (RP.toCoeffs g, e)) facs)
    end

  (* Polynomial shorthand helpers over Q *)
  fun pAdd (a, b) = MP.add qR (a, b)
  fun pSub (a, b) = MP.sub qR (a, b)
  fun pMul (a, b) = MP.mul qR (a, b)
  fun pPow (a, e) = MP.pow qR (a, e)
  fun pScale (k, a) = MP.scale qR (qi k, a)
  fun pConst (sp, k) = MP.const qR (sp, qi k)
  fun pVar (sp, i) = MP.var qR (sp, i)

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  (* ---- 1. Scheme Ambients, Invariants, Singularities, Blowup, Decomposition ---- *)

  fun testSchemeCore (st : counts) : counts =
    let
      val p2 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val sp2 = SC.ambientRingSpec p2
      val x = pVar (sp2, 0)
      val y = pVar (sp2, 1)
      val zV = pVar (sp2, 2)

      val st = check (st, "P^2 ambientDim = 2", SC.ambientDim p2 = 2)
      val st = check (st, "P^2 isProjectiveAmbient", SC.isProjectiveAmbient p2)
      val st = check (st, "P^2 not isAffineAmbient", not (SC.isAffineAmbient p2))

      (* Smooth plane cubic: y^2*z - x^3 - x*z^2 - z^3 = 0 *)
      val cubicPoly =
        pSub (pMul (pPow (y, 2), zV),
          pAdd (pPow (x, 3), pAdd (pMul (x, pPow (zV, 2)), pPow (zV, 3))))
      val smoothCubic = SC.hypersurface (p2, cubicPoly)
      val st = check (st, "smooth cubic dim = 1", unwrap ("sc dim", SC.dimension bdg smoothCubic) = 1)
      val st = check (st, "smooth cubic codim = 1", unwrap ("sc codim", SC.codimension bdg smoothCubic) = 1)
      val st = check (st, "smooth cubic deg = 3", unwrap ("sc deg", SC.degree bdg smoothCubic) = z 3)
      val st = check (st, "smooth cubic p_a = 1", unwrap ("sc pa", SC.arithmeticGenus bdg smoothCubic) = 1)
      val st = check (st, "smooth cubic isHypersurface", SC.isHypersurface bdg smoothCubic)
      val st = check (st, "smooth cubic isCurve", SC.isCurve bdg smoothCubic)
      val st = check (st, "smooth cubic not isSurface", not (SC.isSurface bdg smoothCubic))
      val st = check (st, "smooth cubic isNonsingular", SC.isNonsingular bdg smoothCubic)
      val ptInf = Vector.fromList [qi 0, qi 1, qi 0]
      val st = check (st, "smooth cubic [0:1:0] on curve", SC.isPointOn (smoothCubic, ptInf))
      val st = check (st, "smooth cubic not singular at [0:1:0]", not (SC.isSingularAt bdg (smoothCubic, ptInf)))
      val tanInf = unwrap ("tanInf", SC.tangentSpace bdg (smoothCubic, ptInf))
      val lineZ = SC.hypersurface (p2, zV)
      val st = check (st, "smooth cubic tangent at [0:1:0] is z=0", SC.equal bdg (tanInf, lineZ))

      (* Cuspidal cubic: y^2*z - x^3 = 0 *)
      val cuspPoly = pSub (pMul (pPow (y, 2), zV), pPow (x, 3))
      val cuspCurve = SC.hypersurface (p2, cuspPoly)
      val ptCusp = Vector.fromList [qi 0, qi 0, qi 1]
      val ptSmooth = Vector.fromList [qi 1, qi 1, qi 1]
      val st = check (st, "cuspidal cubic dim = 1", unwrap ("cc dim", SC.dimension bdg cuspCurve) = 1)
      val st = check (st, "cuspidal cubic deg = 3", unwrap ("cc deg", SC.degree bdg cuspCurve) = z 3)
      val st = check (st, "cuspidal cubic p_a = 1", unwrap ("cc pa", SC.arithmeticGenus bdg cuspCurve) = 1)
      val st = check (st, "cuspidal cubic not nonsingular", not (SC.isNonsingular bdg cuspCurve))
      val st = check (st, "cuspidal cubic singular at [0:0:1]", SC.isSingularAt bdg (cuspCurve, ptCusp))
      val st = check (st, "cuspidal cubic smooth at [1:1:1]", not (SC.isSingularAt bdg (cuspCurve, ptSmooth)))
      val singCusp = unwrap ("singCusp", SC.singularSubscheme bdg cuspCurve)
      val st = check (st, "cusp singular locus dim = 0", unwrap ("sing dim", SC.dimension bdg singCusp) = 0)
      val st = check (st, "cusp [0:0:1] in singular locus", SC.isPointOn (singCusp, ptCusp))
      val st = check (st, "cusp [1:1:1] not in singular locus", not (SC.isPointOn (singCusp, ptSmooth)))

      (* Blowup of cuspidal cubic at [0:0:1] resolves the singularity! (Cross-checked with Singular) *)
      val centerCusp = SC.cluster (p2, [ptCusp])
      val blRes = unwrap ("blowup cusp", SC.blowup bdg (cuspCurve, centerCusp))
      val st = check (st, "blownUp cuspidal cubic dim = 1", unwrap ("bl dim", SC.dimension bdg (#blownUp blRes)) = 1)
      val st = check (st, "blownUp cuspidal cubic isNonsingular!", SC.isNonsingular bdg (#blownUp blRes))
      val st = check (st, "blowup ambient isProductProjective", SC.isProductProjective (#ambient blRes))
      val st = check (st, "blowup exceptional divisor dim = 0",
                      unwrap ("exc dim", SC.dimension bdg (#exceptionalDivisor blRes)) = 0)
      val st = check (st, "blowup exceptional divisor deg = 2 (mult 2 cusp)",
                      unwrap ("exc deg", SC.degree bdg (#exceptionalDivisor blRes)) = z 2)

      (* Affine patch & projective closure *)
      val patch2 = SC.affinePatch (cuspCurve, 2)
      val st = check (st, "affinePatch z=1 isAffine", SC.isAffine (#patchScheme patch2))
      val st = check (st, "affinePatch z=1 dim = 1", unwrap ("ap dim", SC.dimension bdg (#patchScheme patch2)) = 1)
      val st = check (st, "affinePatch z=1 deg = 3", unwrap ("ap deg", SC.degree bdg (#patchScheme patch2)) = z 3)
      val pClose = unwrap ("pClose", SC.projectiveClosure bdg (#patchScheme patch2))
      val st = check (st, "projectiveClosure dim = 1", unwrap ("pc dim", SC.dimension bdg pClose) = 1)
      val st = check (st, "projectiveClosure deg = 3", unwrap ("pc deg", SC.degree bdg pClose) = z 3)
      val st = check (st, "projectiveClosure p_a = 1", unwrap ("pc pa", SC.arithmeticGenus bdg pClose) = 1)

      (* Twisted cubic in P^3 *)
      val p3 = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3"])
      val sp3 = SC.ambientRingSpec p3
      val x0 = pVar (sp3, 0) val x1 = pVar (sp3, 1) val x2 = pVar (sp3, 2) val x3 = pVar (sp3, 3)
      val tcPolys = [
        pSub (pMul (x0, x2), pPow (x1, 2)),
        pSub (pMul (x1, x3), pPow (x2, 2)),
        pSub (pMul (x0, x3), pMul (x1, x2))
      ]
      val twistedCubic = SC.fromPolys (p3, tcPolys)
      val st = check (st, "twisted cubic dim = 1", unwrap ("tc dim", SC.dimension bdg twistedCubic) = 1)
      val st = check (st, "twisted cubic codim = 2", unwrap ("tc codim", SC.codimension bdg twistedCubic) = 2)
      val st = check (st, "twisted cubic deg = 3", unwrap ("tc deg", SC.degree bdg twistedCubic) = z 3)
      val st = check (st, "twisted cubic p_a = 0", unwrap ("tc pa", SC.arithmeticGenus bdg twistedCubic) = 0)
      val tcHP = unwrap ("tc hp", SC.hilbertPolynomial bdg twistedCubic)
      val expectedTcHP = RP.fromCoeffs (Vector.fromList [qi 1, qi 3])
      val st = check (st, "twisted cubic HilbertPoly = 3t + 1", tcHP = expectedTcHP)
      val st = check (st, "twisted cubic not hypersurface", not (SC.isHypersurface bdg twistedCubic))
      val st = check (st, "twisted cubic isNonsingular", SC.isNonsingular bdg twistedCubic)
      val st = check (st, "twisted cubic isReduced", SC.isReduced bdg factorUniQ twistedCubic)
      val st = check (st, "twisted cubic isIrreducible", SC.isIrreducible bdg factorUniQ twistedCubic)
      val st = check (st, "twisted cubic isIntegral", SC.isIntegral bdg factorUniQ twistedCubic)

      (* Weighted projective curve in P(1, 1, 2): z^2 - x^4 - y^4 = 0 *)
      val wp = SC.weightedProjectiveSpace (qF, Vector.fromList ["u", "v", "w"], Vector.fromList [1, 1, 2])
      val spW = SC.ambientRingSpec wp
      val uW = pVar (spW, 0) val vW = pVar (spW, 1) val wW = pVar (spW, 2)
      val wCurve = SC.hypersurface (wp, pSub (pPow (wW, 2), pAdd (pPow (uW, 4), pPow (vW, 4))))
      val st = check (st, "weighted P(1,1,2) isWeightedProjective", SC.isWeightedProjective wp)
      val st = check (st, "weighted curve dim = 1", unwrap ("wc dim", SC.dimension bdg wCurve) = 1)
      val st = check (st, "weighted curve deg = 2", unwrap ("wc deg", SC.degree bdg wCurve) = z 2)
      val st = check (st, "weighted curve p_a = 1", unwrap ("wc pa", SC.arithmeticGenus bdg wCurve) = 1)
      val st = check (st, "weighted curve isNonsingular", SC.isNonsingular bdg wCurve)

      (* Product-projective P^1 x P^1: (1,1)-curve s0*t1 - s1*t0 = 0 *)
      val p1p1 = SC.productProjectiveSpace (qF, Vector.fromList ["s0", "s1", "t0", "t1"], Vector.fromList [1, 1])
      val spPP = SC.ambientRingSpec p1p1
      val s0 = pVar (spPP, 0) val s1 = pVar (spPP, 1) val t0 = pVar (spPP, 2) val t1 = pVar (spPP, 3)
      val diagCurve = SC.hypersurface (p1p1, pSub (pMul (s0, t1), pMul (s1, t0)))
      val st = check (st, "P1xP1 whole dim = 2", unwrap ("pp dim", SC.dimension bdg (SC.ambientAsScheme p1p1)) = 2)
      val st = check (st, "P1xP1 whole deg = 2", unwrap ("pp deg", SC.degree bdg (SC.ambientAsScheme p1p1)) = z 2)
      val st = check (st, "P1xP1 (1,1)-curve dim = 1", unwrap ("dc dim", SC.dimension bdg diagCurve) = 1)
      val st = check (st, "P1xP1 (1,1)-curve deg = 2", unwrap ("dc deg", SC.degree bdg diagCurve) = z 2)
      val st = check (st, "P1xP1 (1,1)-curve p_a = 0", unwrap ("dc pa", SC.arithmeticGenus bdg diagCurve) = 0)
      val st = check (st, "P1xP1 (1,1)-curve isNonsingular", SC.isNonsingular bdg diagCurve)

      (* Set operations, saturation, non-reduced & reducible decomposition *)
      val lineX = SC.hypersurface (p2, x)
      val lineY = SC.hypersurface (p2, y)
      val unionXY = unwrap ("union", SC.union bdg (lineX, lineY))
      val interXY = unwrap ("inter", SC.intersection bdg (lineX, lineY))
      val diffXY = unwrap ("diff", SC.difference bdg (unionXY, lineX))
      val st = check (st, "union V(x) u V(y) = V(xy)", SC.equal bdg (unionXY, SC.hypersurface (p2, pMul (x, y))))
      val st = check (st, "inter V(x) n V(y) = [0:0:1]", SC.equal bdg (interXY, centerCusp))
      val st = check (st, "difference (V(xy) \\ V(x)) = V(y)", SC.equal bdg (diffXY, lineY))
      val st = check (st, "subscheme V(x) <= V(xy)", SC.isSubscheme bdg (lineX, unionXY))
      val st = check (st, "not subscheme V(xy) <= V(x)", not (SC.isSubscheme bdg (unionXY, lineX)))

      val nonRed = SC.hypersurface (p2, pMul (pPow (x, 2), y))
      val st = check (st, "V(x^2 y) not reduced", not (SC.isReduced bdg factorUniQ nonRed))
      val st = check (st, "V(x^2 y) not irreducible", not (SC.isIrreducible bdg factorUniQ nonRed))
      val redNR = unwrap ("redNR", SC.reducedSubscheme bdg factorUniQ nonRed)
      val st = check (st, "reducedSubscheme V(x^2 y) = V(xy)", SC.equal bdg (redNR, unionXY))
      val irComps = unwrap ("irComps", SC.irreducibleComponents bdg factorUniQ nonRed)
      val prComps = unwrap ("prComps", SC.primaryComponents bdg factorUniQ nonRed)
      val st = check (st, "V(x^2 y) has 2 irreducible components", List.length irComps = 2)
      val st = check (st, "V(x^2 y) has 2 primary components", List.length prComps = 2)

      (* Irrelevant ideal saturates to empty scheme *)
      val irrScheme = SC.fromPolys (p2, [pPow (x, 2), pMul (x, y), pMul (x, zV), pPow (y, 2), pMul (y, zV), pPow (zV, 2)])
      val st = check (st, "m^2 defines empty projective scheme", SC.isEmpty bdg irrScheme)
      val st = check (st, "empty projective scheme dim = ~1", unwrap ("emp dim", SC.dimension bdg irrScheme) = ~1)

      (* Cluster of 3 non-collinear points *)
      val pA = Vector.fromList [qi 1, qi 0, qi 0]
      val pB = Vector.fromList [qi 0, qi 1, qi 0]
      val pC = Vector.fromList [qi 0, qi 0, qi 1]
      val cl3 = SC.cluster (p2, [pA, pB, pC])
      val st = check (st, "cluster3 dim = 0", unwrap ("cl3 dim", SC.dimension bdg cl3) = 0)
      val st = check (st, "cluster3 deg = 3", unwrap ("cl3 deg", SC.degree bdg cl3) = z 3)
      val clPts = unwrap ("cl3 ratPts", SC.rationalPointsZeroDim bdg factorUniQ cl3)
      val st = check (st, "cluster3 rationalPointsZeroDim count = 3", List.length clPts = 3)

      (* Error checks *)
      val st = expectMathError (st, "inhomogeneous poly in P^2 raises Domain", MathError.Domain,
                 fn () => SC.fromPolys (p2, [pAdd (x, pConst (sp2, 1))]))
      val st = expectMathError (st, "hilbertPolynomial on affine raises Domain", MathError.Domain,
                 fn () => SC.hilbertPolynomial bdg (SC.ambientAsScheme (SC.affineSpace (qF, Vector.fromList ["a"]))))

      (* Extra coverage: hilbertSeries, jacobianMatrix, affine blowup, weighted cluster *)
      val tcHS = unwrap ("tc hs", SC.hilbertSeries bdg twistedCubic)
      val st = check (st, "twisted cubic hilbertSeries = (1 + 2t) / (1 - t)^2",
                      #denominatorExp tcHS = 2
                      andalso #numerator tcHS = IP.fromCoeffs (Vector.fromList [z 1, z 2]))
      val wcHS = unwrap ("wc hs", SC.hilbertSeries bdg wCurve)
      val st = check (st, "weighted curve hilbertSeries = (1 + t^2) / (1 - t)^2",
                      #denominatorExp wcHS = 2
                      andalso #numerator wcHS = IP.fromCoeffs (Vector.fromList [z 1, z 0, z 1]))
      val jacTC = SC.jacobianMatrix twistedCubic
      val st = check (st, "twisted cubic jacobianMatrix is 3x4",
                      Vector.length jacTC = 3 andalso Vector.length (Vector.sub (jacTC, 0)) = 4)
      val a2Aff = SC.affineSpace (qF, Vector.fromList ["xa", "ya"])
      val spA2 = SC.ambientRingSpec a2Aff
      val xa = pVar (spA2, 0) val ya = pVar (spA2, 1)
      val affCusp = SC.hypersurface (a2Aff, pSub (pPow (ya, 2), pPow (xa, 3)))
      val affOrig = SC.cluster (a2Aff, [Vector.fromList [qi 0, qi 0]])
      val blAff = unwrap ("blowup affine cusp", SC.blowup bdg (affCusp, affOrig))
      val st = check (st, "affine cuspidal cubic blowup resolves singularity!",
                      SC.isNonsingular bdg (#blownUp blAff))
      val wPt = SC.cluster (wp, [Vector.fromList [qi 1, qi 0, qi 1]])
      val st = check (st, "weighted P(1,1,2) cluster point dim = 0",
                      unwrap ("wPt dim", SC.dimension bdg wPt) = 0)
    in
      st
    end

  (* ---- 2. Rational Points (F_q, Q pointSearch, AlgClosure geometric points) ---- *)

  fun testSchemePoints (st : counts) : counts =
    let
      (* F_5 elliptic curve y^2*z = x^3 + x*z^2 + z^3 -> exact 9 projective points *)
      val gf5 = FF.init (z 5, 1)
      val ff5 = FF.finiteFieldCtx gf5
      val f5F = #field ff5
      val f5R = #ring f5F
      val p2F5 = SC.projectiveSpace (f5F, Vector.fromList ["x", "y", "z"])
      val sp5 = SC.ambientRingSpec p2F5
      val x5 = MP.var f5R (sp5, 0) val y5 = MP.var f5R (sp5, 1) val z5 = MP.var f5R (sp5, 2)
      val ec5Poly =
        MP.sub f5R (MP.mul f5R (MP.pow f5R (y5, 2), z5),
          MP.add f5R (MP.pow f5R (x5, 3),
            MP.add f5R (MP.mul f5R (x5, MP.pow f5R (z5, 2)), MP.pow f5R (z5, 3))))
      val ec5 = SC.hypersurface (p2F5, ec5Poly)
      val ptsF5 = unwrap ("ec5 rationalPoints", SC.rationalPoints bdg ff5 ec5)
      val st = check (st, "E(F_5): y^2 z = x^3 + x z^2 + z^3 has 9 projective points", List.length ptsF5 = 9)
      val st = check (st, "all 9 F_5 points lie on E", List.all (fn pt => SC.isPointOn (ec5, pt)) ptsF5)

      (* PointSearch over Q: unit conic x^2 + y^2 - z^2 = 0 with heightBound = 2 *)
      val p2Q = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val sp2 = SC.ambientRingSpec p2Q
      val x = pVar (sp2, 0) val y = pVar (sp2, 1) val zV = pVar (sp2, 2)
      val conicQ = SC.hypersurface (p2Q, pSub (pAdd (pPow (x, 2), pPow (y, 2)), pPow (zV, 2)))
      val qPts = unwrap ("pointSearch conic", SC.pointSearch bdg {heightBound = z 2} conicQ)
      val st = check (st, "pointSearch conic finds >= 4 points of height <= 2", List.length qPts >= 4)
      val st = check (st, "all searched Q points lie on conic", List.all (fn pt => SC.isPointOn (conicQ, pt)) qPts)

      (* pointsOverAlgebraicClosure on circle cap line (affine AND projective!) *)
      val a2Q = SC.affineSpace (qF, Vector.fromList ["x", "y"])
      val spA2 = SC.ambientRingSpec a2Q
      val ax = pVar (spA2, 0) val ay = pVar (spA2, 1)
      val circLineAff =
        SC.fromPolys (a2Q, [pSub (pAdd (pPow (ax, 2), pPow (ay, 2)), pConst (spA2, 1)), pSub (ax, ay)])
      val ac0 = AC.init (MathBudget.default, qF)
      val (ac1, algPtsAff) = unwrap ("algPts aff", SC.pointsOverAlgebraicClosure bdg (ac0, circLineAff))
      val st = check (st, "circle n line (affine) has 2 points over Qbar", List.length algPtsAff = 2)
      (* Verify 2*x^2 = 1 and x = y on each geometric point *)
      val affGeomOk =
        List.all (fn pt =>
          let
            val xv = Vector.sub (pt, 0)
            val yv = Vector.sub (pt, 1)
            val (_, eqXY) = AC.equal (ac1, xv, yv)
            val x2 = AC.mul (ac1, xv, xv)
            val twoX2 = AC.add (ac1, x2, x2)
            val (_, eqOne) = AC.equal (ac1, twoX2, AC.one ac1)
          in
            eqXY andalso eqOne
          end) algPtsAff
      val st = check (st, "circle n line (affine) Qbar points satisfy x=y, 2x^2=1", affGeomOk)

      val circLineProj =
        SC.fromPolys (p2Q, [pSub (pAdd (pPow (x, 2), pPow (y, 2)), pPow (zV, 2)), pSub (x, y)])
      val (ac2, algPtsProj) = unwrap ("algPts proj", SC.pointsOverAlgebraicClosure bdg (ac0, circLineProj))
      val st = check (st, "circle n line (projective) has 2 points over Qbar", List.length algPtsProj = 2)
      val projGeomOk =
        List.all (fn pt =>
          let
            val xv = Vector.sub (pt, 0)
            val yv = Vector.sub (pt, 1)
            val zv = Vector.sub (pt, 2)
            val (_, eqXY) = AC.equal (ac2, xv, yv)
            val lhs = AC.add (ac2, AC.mul (ac2, xv, xv), AC.mul (ac2, yv, yv))
            val rhs = AC.mul (ac2, zv, zv)
            val (_, eqCirc) = AC.equal (ac2, lhs, rhs)
          in
            eqXY andalso eqCirc
          end) algPtsProj
      val st = check (st, "circle n line (projective) Qbar points satisfy x^2+y^2=z^2, x=y", projGeomOk)

      (* Product-projective P^1 x P^1 diagonal curve over F_3: |P^1(F_3)| = 4 points! *)
      val gf3 = FF.init (z 3, 1)
      val ff3 = FF.finiteFieldCtx gf3
      val f3F = #field ff3
      val f3R = #ring f3F
      val pp3 = SC.productProjectiveSpace (f3F, Vector.fromList ["s0", "s1", "t0", "t1"], Vector.fromList [1, 1])
      val spPP3 = SC.ambientRingSpec pp3
      val diagF3 = SC.hypersurface (pp3,
        MP.sub f3R (MP.mul f3R (MP.var f3R (spPP3, 0), MP.var f3R (spPP3, 3)),
                    MP.mul f3R (MP.var f3R (spPP3, 1), MP.var f3R (spPP3, 2))))
      val ptsDiagF3 = unwrap ("diagF3 pts", SC.rationalPoints bdg ff3 diagF3)
      val st = check (st, "P^1 x P^1 diagonal curve over F_3 has 4 points", List.length ptsDiagF3 = 4)

      (* Weighted projective curve w^2 = u^4 + v^4 over F_3: check canonical points *)
      val wp3 = SC.weightedProjectiveSpace (f3F, Vector.fromList ["u", "v", "w"], Vector.fromList [1, 1, 2])
      val spWP3 = SC.ambientRingSpec wp3
      val wcF3 = SC.hypersurface (wp3,
        MP.sub f3R (MP.pow f3R (MP.var f3R (spWP3, 2), 2),
                    MP.add f3R (MP.pow f3R (MP.var f3R (spWP3, 0), 4),
                                MP.pow f3R (MP.var f3R (spWP3, 1), 4))))
      val ptsWcF3 = unwrap ("wcF3 pts", SC.rationalPoints bdg ff3 wcF3)
      (* Over F_3: u^4+v^4 at [1:0]=1 (w=+/-1 => 1 weighted pt [1:0:1] since (-1)^2=1 and (-1)^1=-1 gives [-1:0:1]=[1:0:1] wait: [1:0:1] and [1:0:-1] are distinct because lambda^1=1 => lambda=1 => w=1 vs -1!),
         at [0:1]=1 (2 pts: [0:1:1],[0:1:2]), at [1:1]=2 (nonsquare, 0 pts), at [1:2]=2 (0 pts) => exact 4 pts! *)
      val st = check (st, "P(1,1,2) curve w^2=u^4+v^4 over F_3 has 4 weighted points",
                      List.length ptsWcF3 = 4 andalso List.all (fn pt => SC.isPointOn (wcF3, pt)) ptsWcF3)
    in
      st
    end

  (* ---- 3. SchemeMap: Segre, Veronese, Cremona, ExtendCharts, Affine Iso ---- *)

  fun testSchemeMaps (st : counts) : counts =
    let
      (* A. Segre embedding: P^1 x P^1 -> P^3, image = V(x0*x3 - x1*x2), invertible! *)
      val p1p1 = SC.productProjectiveSpace (qF, Vector.fromList ["s0", "s1", "t0", "t1"], Vector.fromList [1, 1])
      val spPP = SC.ambientRingSpec p1p1
      val s0 = pVar (spPP, 0) val s1 = pVar (spPP, 1) val t0 = pVar (spPP, 2) val t1 = pVar (spPP, 3)

      val p3 = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3"])
      val sp3 = SC.ambientRingSpec p3
      val x0 = pVar (sp3, 0) val x1 = pVar (sp3, 1) val x2 = pVar (sp3, 2) val x3 = pVar (sp3, 3)

      val segreEqs = Vector.fromList [pMul (s0, t0), pMul (s0, t1), pMul (s1, t0), pMul (s1, t1)]
      val segreMap = SM.create (SC.ambientAsScheme p1p1, SC.ambientAsScheme p3, segreEqs)
      val st = check (st, "Segre map isRegular", SM.isRegular bdg segreMap)
      val segreImg = unwrap ("segre img", SM.image bdg segreMap)
      val quadric = SC.hypersurface (p3, pSub (pMul (x0, x3), pMul (x1, x2)))
      val st = check (st, "Segre image = V(x0*x3 - x1*x2)", SC.equal bdg (segreImg, quadric))

      val segreOntoQ = SM.restriction (segreMap, SC.ambientAsScheme p1p1, quadric)
      val (isInvSegre, invSegreOpt) = unwrap ("segre inv", SM.isInvertible bdg segreOntoQ)
      val st = check (st, "Segre P^1xP^1 -> Q isInvertible = true", isInvSegre)
      val invSegre = Option.valOf invSegreOpt
      val st = check (st, "Segre inverse isRegular (multi-chart!)", SM.isRegular bdg invSegre)
      val st = check (st, "Segre inv o fwd = id",
                      SM.equal bdg (SM.compose (segreOntoQ, invSegre), SM.identity (SC.ambientAsScheme p1p1)))
      val st = check (st, "Segre fwd o inv = id",
                      SM.equal bdg (SM.compose (invSegre, segreOntoQ), SM.identity quadric))
      val testPtPP = Vector.fromList [qi 1, qi 2, qi 1, qi 3]
      val evalImg = SM.evaluateExn (segreOntoQ, testPtPP)
      val evalBack = SM.evaluateExn (invSegre, evalImg)
      val st = check (st, "Segre evaluate round-trip on ([1:2],[1:3])",
                      List.all (fn i => Vector.sub (evalBack, i) = Vector.sub (testPtPP, i)) [0, 1, 2, 3])
      (* Also test point on line x0 = x2 = 0 of Q: ([0:1], [0:1]) -> [0:0:0:1] *)
      val cornerQ = Vector.fromList [qi 0, qi 0, qi 0, qi 1]
      val cornerBack = SM.evaluateExn (invSegre, cornerQ)
      val st = check (st, "Segre inverse evaluates at corner [0:0:0:1] via multi-chart",
                      R.isZero (Vector.sub (cornerBack, 0)) andalso Vector.sub (cornerBack, 1) = qi 1
                      andalso R.isZero (Vector.sub (cornerBack, 2)) andalso Vector.sub (cornerBack, 3) = qi 1)

      (* ExtendCharts test: projection Q -> P^1 initially given by single chart [x0 : x2] *)
      val p1 = SC.projectiveSpace (qF, Vector.fromList ["u", "v"])
      val projQ1 = SM.create (quadric, SC.ambientAsScheme p1, Vector.fromList [x0, x2])
      val st = check (st, "single-chart Q -> P^1 [x0:x2] not regular initially", not (SM.isRegular bdg projQ1))
      val projQ1Ext = unwrap ("extendCharts", SM.extendCharts bdg projQ1)
      val st = check (st, "extendCharts makes Q -> P^1 regular!", SM.isRegular bdg projQ1Ext)

      (* B. Veronese map: P^1 -> P^3, [s^3 : s^2*t : s*t^2 : t^3], image = twisted cubic! *)
      val sp1 = SC.ambientRingSpec p1
      val u1 = pVar (sp1, 0) val v1 = pVar (sp1, 1)
      val verEqs = Vector.fromList [pPow (u1, 3), pMul (pPow (u1, 2), v1), pMul (u1, pPow (v1, 2)), pPow (v1, 3)]
      val verMap = SM.create (SC.ambientAsScheme p1, SC.ambientAsScheme p3, verEqs)
      val verImg = unwrap ("veronese img", SM.image bdg verMap)
      val tcPolys = [
        pSub (pMul (x0, x2), pPow (x1, 2)),
        pSub (pMul (x1, x3), pPow (x2, 2)),
        pSub (pMul (x0, x3), pMul (x1, x2))
      ]
      val twistedCubic = SC.fromPolys (p3, tcPolys)
      val st = check (st, "Veronese image = twisted cubic", SC.equal bdg (verImg, twistedCubic))
      val verOntoTC = SM.restriction (verMap, SC.ambientAsScheme p1, twistedCubic)
      val (isInvVer, invVerOpt) = unwrap ("veronese inv", SM.isInvertible bdg verOntoTC)
      val st = check (st, "Veronese P^1 -> twisted cubic isInvertible", isInvVer)
      val st = check (st, "Veronese inverse isRegular", SM.isRegular bdg (Option.valOf invVerOpt))

      (* C. Cremona transformation [yz : xz : xy] on P^2 -> P^2 *)
      val p2 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val sp2 = SC.ambientRingSpec p2
      val x = pVar (sp2, 0) val y = pVar (sp2, 1) val zV = pVar (sp2, 2)
      val cremEqs = Vector.fromList [pMul (y, zV), pMul (x, zV), pMul (x, y)]
      val cremona = SM.create (SC.ambientAsScheme p2, SC.ambientAsScheme p2, cremEqs)
      val st = check (st, "Cremona not regular", not (SM.isRegular bdg cremona))
      val cremBase = unwrap ("crem base", SM.baseLocus bdg cremona)
      val st = check (st, "Cremona baseLocus dim = 0", unwrap ("cb dim", SC.dimension bdg cremBase) = 0)
      val st = check (st, "Cremona baseLocus deg = 3", unwrap ("cb deg", SC.degree bdg cremBase) = z 3)
      val crem2 = SM.compose (cremona, cremona)
      val st = check (st, "Cremona o Cremona = id", SM.equal bdg (crem2, SM.identity (SC.ambientAsScheme p2)))
      val (isInvCrem, invCremOpt) = unwrap ("crem inv", SM.isInvertible bdg cremona)
      val st = check (st, "Cremona isInvertible = true", isInvCrem)
      val st = check (st, "Cremona inverse = Cremona (self-inverse)", SM.equal bdg (Option.valOf invCremOpt, cremona))
      val cremGraph = unwrap ("crem graph", SM.graph bdg cremona)
      val st = check (st, "Cremona graph dim = 2", unwrap ("cg dim", SC.dimension bdg cremGraph) = 2)
      val pt123 = SC.cluster (p2, [Vector.fromList [qi 1, qi 2, qi 3]])
      val pbPt = unwrap ("crem pullback", SM.pullback bdg (cremona, pt123))
      val expPb = SC.cluster (p2, [Vector.fromList [qi 6, qi 3, qi 2]])
      val st = check (st, "Cremona pullback [1:2:3] = [6:3:2]", SC.equal bdg (pbPt, expPb))

      (* Non-invertible degree 2 cover P^1 -> P^1: [u^2 : v^2] *)
      val sqMap = SM.create (SC.ambientAsScheme p1, SC.ambientAsScheme p1, Vector.fromList [pPow (u1, 2), pPow (v1, 2)])
      val (isInvSq, _) = unwrap ("sq inv", SM.isInvertible bdg sqMap)
      val st = check (st, "[u^2:v^2] not invertible", not isInvSq)

      (* Affine triangular automorphism (a, b) |-> (a + b, b + (a + b)^2) -> polynomial inverse! *)
      val a2 = SC.affineSpace (qF, Vector.fromList ["a", "b"])
      val spA2 = SC.ambientRingSpec a2
      val aV = pVar (spA2, 0) val bV = pVar (spA2, 1)
      val uA = pAdd (aV, bV)
      val vA = pAdd (bV, pPow (uA, 2))
      val affAuto = SM.create (SC.ambientAsScheme a2, SC.ambientAsScheme a2, Vector.fromList [uA, vA])
      val (isInvAff, invAffOpt) = unwrap ("aff inv", SM.isInvertible bdg affAuto)
      val st = check (st, "affine triangular automorphism isInvertible", isInvAff)
      val mHom = SM.toMathMap (Option.valOf invAffOpt)
      val ptA = Vector.fromList [qi 2, qi 3]
      val imgA = SM.evaluateExn (affAuto, ptA)
      val backA = MathMap.applyHom (mHom, imgA)
      val st = check (st, "toMathMap affine inverse round-trip",
                      Vector.sub (backA, 0) = qi 2 andalso Vector.sub (backA, 1) = qi 3)

      (* Extra SchemeMap API coverage: createWithInverse, createWithCharts, inclusion, projection,
         pullbackPoly, imageOfSubscheme, evaluate NONE at base point, evaluateExn Domain *)
      val basePtCrem = Vector.fromList [qi 1, qi 0, qi 0]
      val st = check (st, "Cremona evaluate returns NONE at base point [1:0:0]",
                      not (Option.isSome (SM.evaluate (cremona, basePtCrem))))
      val st = expectMathError (st, "Cremona evaluateExn raises Domain at base point", MathError.Domain,
                 fn () => SM.evaluateExn (cremona, basePtCrem))
      val cremIso = SM.createWithInverse (SC.ambientAsScheme p2, SC.ambientAsScheme p2, cremEqs, cremEqs)
      val st = check (st, "createWithInverse on P^2 has Automorphism kind", SM.mapKind cremIso = SM.Automorphism)
      val projMap = SM.projection (SC.ambientAsScheme p3, SC.ambientAsScheme p2, Vector.fromList [0, 1, 2])
      val st = check (st, "projection definingEquations length = 3", Vector.length (SM.definingEquations projMap) = 3)
      val incTC = SM.inclusion (twistedCubic, SC.ambientAsScheme p3)
      val st = check (st, "inclusion has Morphism kind", SM.mapKind incTC = SM.Morphism)
      val pbLine = SM.pullbackPoly (cremona, pAdd (x, pAdd (y, zV)))
      val st = check (st, "pullbackPoly(Cremona, x+y+z) has totalDegree 2", MP.totalDegree pbLine = 2)
      val lineSubP1P1 = SC.hypersurface (p1p1, s0)
      val imgLineSegre = unwrap ("imgSub segre", SM.imageOfSubscheme bdg (segreMap, lineSubP1P1))
      val st = check (st, "Segre image of ruling {s0=0} has dim 1, deg 1 (a line in P^3!)",
                      unwrap ("ils dim", SC.dimension bdg imgLineSegre) = 1
                      andalso unwrap ("ils deg", SC.degree bdg imgLineSegre) = z 1)
      val multiC = SM.createWithCharts (quadric, SC.ambientAsScheme p1,
                     [Vector.fromList [x0, x2], Vector.fromList [x1, x3]])
      val st = check (st, "createWithCharts stores 2 charts and isRegular",
                      List.length (SM.allCharts multiC) = 2 andalso SM.isRegular bdg multiC)
    in
      st
    end

  (* ---- 4. LinearSystem: Cremona from 3 points, Double Points, Traces, Reduction ---- *)

  fun testLinearSystems (st : counts) : counts =
    let
      val p2 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val sp2 = SC.ambientRingSpec p2
      val x = pVar (sp2, 0) val y = pVar (sp2, 1) val zV = pVar (sp2, 2)

      (* Complete quadrics in P^2 *)
      val qSys = LS.complete (p2, 2)
      val st = check (st, "|O_{P^2}(2)| vectorSpaceDim = 6", LS.vectorSpaceDim qSys = 6)
      val st = check (st, "|O_{P^2}(2)| dimension = 5", LS.dimension qSys = 5)
      val st = check (st, "|O_{P^2}(2)| isBasePointFree", LS.isBasePointFree bdg qSys)

      (* Quadrics through 3 non-collinear points -> Cremona system of dim 2 *)
      val pA = Vector.fromList [qi 1, qi 0, qi 0]
      val pB = Vector.fromList [qi 0, qi 1, qi 0]
      val pC = Vector.fromList [qi 0, qi 0, qi 1]
      val cremSys = LS.throughPoints (qSys, [pA, pB, pC])
      val st = check (st, "quadrics through 3 pts dim = 2", LS.dimension cremSys = 2)
      val st = check (st, "quadrics through 3 pts vecDim = 3", LS.vectorSpaceDim cremSys = 3)
      val st = check (st, "quadrics through 3 pts not base-point-free", not (LS.isBasePointFree bdg cremSys))
      val cremSysBase = unwrap ("cs base", LS.baseLocus bdg cremSys)
      val st = check (st, "quadrics through 3 pts baseLocus = cluster3",
                      SC.equal bdg (cremSysBase, SC.cluster (p2, [pA, pB, pC])))
      val cremFromLS = LS.definingMap (cremSys, SC.ambientAsScheme p2)
      val (isInvLS, _) = unwrap ("cremFromLS inv", SM.isInvertible bdg cremFromLS)
      val st = check (st, "definingMap of quadrics through 3 pts is birational (Cremona!)", isInvLS)

      (* Cubics with double point (m = 2) and triple point (m = 3) at [0:0:1] *)
      val cubSys = LS.complete (p2, 3)
      val st = check (st, "|O_{P^2}(3)| vecDim = 10", LS.vectorSpaceDim cubSys = 10)
      val dblSys = LS.throughPointsWithMult (cubSys, [(pC, 2)])
      val st = check (st, "cubics with double point at [0:0:1] vecDim = 7", LS.vectorSpaceDim dblSys = 7)
      val st = check (st, "cubics with double point at [0:0:1] dim = 6", LS.dimension dblSys = 6)
      val st = check (st, "y^2*z - x^3 in double-point cubic system",
                      LS.containsSection (dblSys, pSub (pMul (pPow (y, 2), zV), pPow (x, 3))))
      val st = check (st, "z^3 not in double-point cubic system",
                      not (LS.containsSection (dblSys, pPow (zV, 3))))
      val st = check (st, "x*z^2 not in double-point cubic system",
                      not (LS.containsSection (dblSys, pMul (x, pPow (zV, 2)))))
      val trpSys = LS.throughPointsWithMult (cubSys, [(pC, 3)])
      val st = check (st, "cubics with triple point at [0:0:1] vecDim = 4", LS.vectorSpaceDim trpSys = 4)

      (* Hasse derivatives in char 2: cubics with double point at [0:0:1] over F_2 *)
      val f2F = #field RC.gf2FiniteFieldCtx
      val p2F2 = SC.projectiveSpace (f2F, Vector.fromList ["x", "y", "z"])
      val cubF2 = LS.complete (p2F2, 3)
      val dblF2 = LS.throughPointsWithMult (cubF2, [(Vector.fromList [false, false, true], 2)])
      val st = check (st, "char 2 cubics with double point vecDim = 7 (Hasse derivs)", LS.vectorSpaceDim dblF2 = 7)

      (* ContainingScheme and TraceOnScheme for quadrics on twisted cubic in P^3 *)
      val p3 = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3"])
      val sp3 = SC.ambientRingSpec p3
      val x0 = pVar (sp3, 0) val x1 = pVar (sp3, 1) val x2 = pVar (sp3, 2) val x3 = pVar (sp3, 3)
      val tc = SC.fromPolys (p3, [
        pSub (pMul (x0, x2), pPow (x1, 2)),
        pSub (pMul (x1, x3), pPow (x2, 2)),
        pSub (pMul (x0, x3), pMul (x1, x2))
      ])
      val q3 = LS.complete (p3, 2)
      val containTC = unwrap ("containTC", LS.containingScheme bdg (q3, tc))
      val traceTC = unwrap ("traceTC", LS.traceOnScheme bdg (q3, tc))
      val st = check (st, "quadrics containing twisted cubic vecDim = 3", LS.vectorSpaceDim containTC = 3)
      val st = check (st, "trace of quadrics on twisted cubic vecDim = 7 = h^0(O_C(2))", LS.vectorSpaceDim traceTC = 7)

      (* Reduction, sum, intersection, complement *)
      val lineX = SC.hypersurface (p2, x)
      val redQ = unwrap ("redQ", LS.reduction bdg (qSys, lineX))
      val st = check (st, "reduction of |O(2)| by V(x) has deg 1 and vecDim 3",
                      LS.degree redQ = 1 andalso LS.vectorSpaceDim redQ = 3)
      val compSys = LS.complement (qSys, cremSys)
      val st = check (st, "complement dim matches (6 - 3 = 3)", LS.vectorSpaceDim compSys = 3)
      val st = check (st, "sum(cremSys, compSys) = qSys", LS.equal (LS.sum (cremSys, compSys), qSys))
      val st = check (st, "intersection(cremSys, compSys) isEmpty", LS.isEmpty (LS.intersection (cremSys, compSys)))

      (* CompleteMultiDegree on P^1 x P^1 *)
      val p1p1 = SC.productProjectiveSpace (qF, Vector.fromList ["s0", "s1", "t0", "t1"], Vector.fromList [1, 1])
      val ls12 = LS.completeMultiDegree (p1p1, Vector.fromList [1, 2])
      val st = check (st, "P1xP1 |O(1,2)| vecDim = 6", LS.vectorSpaceDim ls12 = 6)
      val st = check (st, "P1xP1 |O(1,2)| total deg = 3", LS.degree ls12 = 3)
      val ls11 = LS.completeMultiDegree (p1p1, Vector.fromList [1, 1])
      val (img11, _) = unwrap ("imageOfMap segre", LS.imageOfMap bdg (ls11, SC.ambientAsScheme p1p1))
      val st = check (st, "imageOfMap |O(1,1)| on P1xP1 has dim 2, deg 2 (Segre quadric)",
                      unwrap ("i11 dim", SC.dimension bdg img11) = 2
                      andalso unwrap ("i11 deg", SC.degree bdg img11) = z 2)

      (* Extra LinearSystem API coverage: fromScheme, baseComponents, subsystem, completeWithBudget *)
      val fsTC = unwrap ("fromScheme TC", LS.fromScheme bdg (p3, 2, tc))
      val st = check (st, "fromScheme(P^3, 2, twistedCubic) vecDim = 3", LS.vectorSpaceDim fsTC = 3)
      val bcCrem = unwrap ("baseComps crem", LS.baseComponents bdg factorUniQ cremSys)
      val st = check (st, "baseComponents of Cremona quadrics has 3 irreducible points", List.length bcCrem = 3)
      val subQ = LS.subsystem (qSys, [pPow (x, 2), pPow (y, 2)])
      val st = check (st, "subsystem(|O(2)|, [x^2, y^2]) vecDim = 2", LS.vectorSpaceDim subQ = 2)
      val tinyBdg : SC.budget = {
        math = MathBudget.strict16MiB, maxAmbientDim = 4, maxDegree = 2, maxBasisSize = 16,
        maxBlowupSteps = 2, maxTwistRange = 4, maxPoints = 32, maxPrecisionBits = 64,
        maxQuadratureNodes = 16, maxFanCones = 16
      }
      val st = expectMathError (st, "completeWithBudget rejects deg > maxDegree", MathError.Budget,
                 fn () => LS.completeWithBudget tinyBdg (p2, 5))
    in
      st
    end

  (* ---- 5. Coherent Sheaves & Serre-Grothendieck Cohomology (Singular Cross-Checked!) ---- *)

  fun binom (n : int, k : int) : int =
    if k < 0 orelse n < k then 0
    else if k = 0 orelse k = n then 1
    else
      let
        val kk = Int.min (k, n - k)
        fun go (i, acc) = if i > kk then acc else go (i + 1, (acc * (n - kk + i)) div i)
      in
        go (1, 1)
      end

  fun checkEulerTable (st : counts, label : string, sh : R.t SH.sheaf, tbl : SH.cohomology_table) : counts =
    let
      val lo = #minTwist tbl
      val hi = #maxTwist tbl
      val entries = #entries tbl
      val nRows = Vector.length entries
      fun checkTwist (n, s) =
        if n > hi then s
        else
          let
            val col = n - lo
            val altSum =
              Vector.foldli (fn (i, row, acc) =>
                let val v = Vector.sub (row, col) in
                  if i mod 2 = 0 then acc + v else acc - v
                end) 0 entries
            val chi = unwrap (label ^ " chi", SH.eulerCharacteristic bdg (sh, n))
            val _ = nRows
          in
            checkTwist (n + 1, check (s, label ^ " chi(" ^ Int.toString n ^ ") = altSum", altSum = chi))
          end
    in
      checkTwist (lo, st)
    end

  fun testSheaves (st : counts) : counts =
    let
      (* A. O_{P^2}(n) for n in [-5, 3]: exact Bott formula + Singular cross-check *)
      val p2 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val sp2 = SC.ambientRingSpec p2
      val x = pVar (sp2, 0) val y = pVar (sp2, 1) val zV = pVar (sp2, 2)
      val oP2 = SH.structureSheaf (SC.ambientAsScheme p2)
      val tblP2 = unwrap ("tblP2", SH.cohomologyTable bdg (oP2, {minTwist = ~5, maxTwist = 3}))
      val st = check (st, "O_{P^2} table maxDegree = 2", #maxDegree tblP2 = 2)
      val st =
        let
          fun checkBott (n, s) =
            if n > 3 then s
            else
              let
                val col = n - (~5)
                val h0 = Vector.sub (Vector.sub (#entries tblP2, 0), col)
                val h1 = Vector.sub (Vector.sub (#entries tblP2, 1), col)
                val h2 = Vector.sub (Vector.sub (#entries tblP2, 2), col)
                val expH0 = if n >= 0 then binom (n + 2, 2) else 0
                val expH1 = 0
                val expH2 = if n <= ~3 then binom (~n - 1, 2) else 0
                val expChi = ((n + 1) * (n + 2)) div 2
                val chi = unwrap ("chi P2", SH.eulerCharacteristic bdg (oP2, n))
                val s = check (s, "O_{P^2}(" ^ Int.toString n ^ ") Bott (h0,h1,h2,chi)",
                               h0 = expH0 andalso h1 = expH1 andalso h2 = expH2 andalso chi = expChi)
              in
                checkBott (n + 1, s)
              end
        in
          checkBott (~5, st)
        end
      val secsP2_2 = unwrap ("secs P2(2)", SH.globalSections bdg (oP2, 2))
      val st = check (st, "globalSections(O_{P^2}, 2) count = 6", List.length secsP2_2 = 6)
      val st = check (st, "O_{P^2} isLocallyFree = (true, SOME 1)",
                      unwrap ("lf P2", SH.isLocallyFree bdg oP2) = (true, SOME 1))
      val st = check (st, "O_{P^2} isArithmeticallyCohenMacaulay = true",
                      unwrap ("acm P2", SH.isArithmeticallyCohenMacaulay bdg oP2))

      (* B. Twisted cubic C subset P^3: O_C(n), I_C(n), omega_C, Serre duality, ACM = true *)
      val p3 = SC.projectiveSpace (qF, Vector.fromList ["x0", "x1", "x2", "x3"])
      val sp3 = SC.ambientRingSpec p3
      val x0 = pVar (sp3, 0) val x1 = pVar (sp3, 1) val x2 = pVar (sp3, 2) val x3 = pVar (sp3, 3)
      val tcPolys = [
        pSub (pMul (x0, x2), pPow (x1, 2)),
        pSub (pMul (x1, x3), pPow (x2, 2)),
        pSub (pMul (x0, x3), pMul (x1, x2))
      ]
      val twistedCubic = SC.fromPolys (p3, tcPolys)
      val oTC = SH.structureSheaf twistedCubic
      val tblOTC = unwrap ("tblOTC", SH.cohomologyTable bdg (oTC, {minTwist = ~2, maxTwist = 2}))
      (* Singular verified: h^0 = [0, 0, 1, 4, 7], h^1 = [5, 2, 0, 0, 0] *)
      val st = check (st, "Twisted cubic O_C h^0(-2..2) = [0,0,1,4,7]",
                      equalIntVec (Vector.sub (#entries tblOTC, 0), Vector.fromList [0, 0, 1, 4, 7]))
      val st = check (st, "Twisted cubic O_C h^1(-2..2) = [5,2,0,0,0]",
                      equalIntVec (Vector.sub (#entries tblOTC, 1), Vector.fromList [5, 2, 0, 0, 0]))
      val st = checkEulerTable (st, "Twisted cubic O_C", oTC, tblOTC)
      val st = check (st, "Twisted cubic ACM = true",
                      unwrap ("acm TC", SH.isArithmeticallyCohenMacaulay bdg oTC))
      val st = check (st, "Twisted cubic O_C isLocallyFree = (true, SOME 1)",
                      unwrap ("lf TC", SH.isLocallyFree bdg oTC) = (true, SOME 1))

      (* Ideal sheaf I_C of twisted cubic on P^3: Singular verified h^0=[0,0,0,0,3], h^1=[0,0,0,0,0], h^2=[5,2,0,0,0] *)
      val iTC = SH.idealSheaf (SC.ambientAsScheme p3, SC.definingIdeal twistedCubic)
      val tblITC = unwrap ("tblITC", SH.cohomologyTable bdg (iTC, {minTwist = ~2, maxTwist = 2}))
      val st = check (st, "Twisted cubic I_C h^0(-2..2) = [0,0,0,0,3]",
                      equalIntVec (Vector.sub (#entries tblITC, 0), Vector.fromList [0, 0, 0, 0, 3]))
      val st = check (st, "Twisted cubic I_C h^1(-2..2) = [0,0,0,0,0]",
                      equalIntVec (Vector.sub (#entries tblITC, 1), Vector.fromList [0, 0, 0, 0, 0]))
      val st = check (st, "Twisted cubic I_C h^2(-2..2) = [5,2,0,0,0]",
                      equalIntVec (Vector.sub (#entries tblITC, 2), Vector.fromList [5, 2, 0, 0, 0]))
      val st = checkEulerTable (st, "Twisted cubic I_C", iTC, tblITC)

      (* Canonical sheaf omega_C of twisted cubic: h^0(omega_C) = 0, h^1(omega_C) = 1, Serre duality! *)
      val omegaTC = unwrap ("omegaTC", SH.canonicalSheaf bdg twistedCubic)
      val st = check (st, "Twisted cubic h^0(omega_C) = 0",
                      unwrap ("wTC h0", SH.cohomologyDim bdg (omegaTC, 0, 0)) = 0)
      val st = check (st, "Twisted cubic h^1(omega_C) = 1 (Serre duality)",
                      unwrap ("wTC h1", SH.cohomologyDim bdg (omegaTC, 1, 0)) = 1)
      val st = check (st, "Twisted cubic h^0(omega_C(1)) = 2 = h^1(O_C(-1))",
                      unwrap ("wTC(1) h0", SH.cohomologyDim bdg (omegaTC, 0, 1)) = 2)
      val st = check (st, "Twisted cubic h^0(omega_C(2)) = 5 = h^1(O_C(-2))",
                      unwrap ("wTC(2) h0", SH.cohomologyDim bdg (omegaTC, 0, 2)) = 5)
      val st = check (st, "Twisted cubic omega_C isLocallyFree = (true, SOME 1)",
                      unwrap ("lf wTC", SH.isLocallyFree bdg omegaTC) = (true, SOME 1))

      (* C. Smooth plane quartic C = V(x^4 + y^4 + z^4) subset P^2 (g = 3) *)
      val quarticPoly = pAdd (pPow (x, 4), pAdd (pPow (y, 4), pPow (zV, 4)))
      val planeQuartic = SC.hypersurface (p2, quarticPoly)
      val oQ4 = SH.structureSheaf planeQuartic
      val tblQ4 = unwrap ("tblQ4", SH.cohomologyTable bdg (oQ4, {minTwist = ~2, maxTwist = 3}))
      (* Singular verified: h^0 = [0, 0, 1, 3, 6, 10], h^1 = [10, 6, 3, 1, 0, 0] *)
      val st = check (st, "Plane quartic O_C h^0(-2..3) = [0,0,1,3,6,10]",
                      equalIntVec (Vector.sub (#entries tblQ4, 0), Vector.fromList [0, 0, 1, 3, 6, 10]))
      val st = check (st, "Plane quartic O_C h^1(-2..3) = [10,6,3,1,0,0]",
                      equalIntVec (Vector.sub (#entries tblQ4, 1), Vector.fromList [10, 6, 3, 1, 0, 0]))
      val st = checkEulerTable (st, "Plane quartic O_C", oQ4, tblQ4)
      val omegaQ4 = unwrap ("omegaQ4", SH.canonicalSheaf bdg planeQuartic)
      val oQ4_1 = SH.twistingSheaf (planeQuartic, 1)
      val st = check (st, "Plane quartic h^0(omega_C) = 3 = g",
                      unwrap ("wQ4 h0", SH.cohomologyDim bdg (omegaQ4, 0, 0)) = 3)
      val st = check (st, "Plane quartic h^1(omega_C) = 1",
                      unwrap ("wQ4 h1", SH.cohomologyDim bdg (omegaQ4, 1, 0)) = 1)
      val st = check (st, "Plane quartic h^1(O_C) = 3 = g",
                      unwrap ("oQ4 h1", SH.cohomologyDim bdg (oQ4, 1, 0)) = 3)
      val st = check (st, "Plane quartic omega_C ~= O_C(1)",
                      unwrap ("iso wQ4", SH.isIsomorphic bdg (omegaQ4, oQ4_1)))
      val st = check (st, "Plane quartic omega_C not ~= O_C(0)",
                      not (unwrap ("not iso wQ4", SH.isIsomorphic bdg (omegaQ4, oQ4))))
      val st = check (st, "Plane quartic globalHomSpace(O_C, omega_C) dim = 3",
                      #dim (unwrap ("homSpace Q4", SH.globalHomSpace bdg (oQ4, omegaQ4))) = 3)

      (* D. Non-ACM rational quartic curve in P^3: (t^4, t^3 u, t u^3, u^4)
         Defining ideal (Singular verified): <x1*x2 - x0*x3, x2^3 - x1*x3^2, x0*x2^2 - x1^2*x3, x1^3 - x0^2*x2> *)
      val rqPolys = [
        pSub (pMul (x1, x2), pMul (x0, x3)),
        pSub (pPow (x2, 3), pMul (x1, pPow (x3, 2))),
        pSub (pMul (x0, pPow (x2, 2)), pMul (pPow (x1, 2), x3)),
        pSub (pPow (x1, 3), pMul (pPow (x0, 2), x2))
      ]
      val ratQuartic = SC.fromPolys (p3, rqPolys)
      val oRQ = SH.structureSheaf ratQuartic
      val iRQ = SH.idealSheaf (SC.ambientAsScheme p3, SC.definingIdeal ratQuartic)
      val tblIRQ = unwrap ("tblIRQ", SH.cohomologyTable bdg (iRQ, {minTwist = ~2, maxTwist = 2}))
      (* Singular verified: h^0=[0,0,0,0,1], h^1=[0,0,0,1,0], h^2=[7,3,0,0,0] *)
      val st = check (st, "Rational quartic h^1(I_C(1)) = 1 != 0 (non-ACM!)",
                      unwrap ("iRQ h1(1)", SH.cohomologyDim bdg (iRQ, 1, 1)) = 1)
      val st = check (st, "Rational quartic I_C h^0(-2..2) = [0,0,0,0,1]",
                      equalIntVec (Vector.sub (#entries tblIRQ, 0), Vector.fromList [0, 0, 0, 0, 1]))
      val st = check (st, "Rational quartic I_C h^1(-2..2) = [0,0,0,1,0]",
                      equalIntVec (Vector.sub (#entries tblIRQ, 1), Vector.fromList [0, 0, 0, 1, 0]))
      val st = check (st, "Rational quartic I_C h^2(-2..2) = [7,3,0,0,0]",
                      equalIntVec (Vector.sub (#entries tblIRQ, 2), Vector.fromList [7, 3, 0, 0, 0]))
      val st = check (st, "Rational quartic O_C isArithmeticallyCohenMacaulay = false",
                      not (unwrap ("acm RQ", SH.isArithmeticallyCohenMacaulay bdg oRQ)))
      val st = check (st, "Rational quartic true h^0(O_C(1)) = 5 (matches sheafCohBGG!)",
                      unwrap ("oRQ h0(1)", SH.cohomologyDim bdg (oRQ, 0, 1)) = 5)
      val tblORQ = unwrap ("tblORQ", SH.cohomologyTable bdg (oRQ, {minTwist = ~2, maxTwist = 2}))
      val st = check (st, "Rational quartic O_C h^0(-2..2) = [0,0,1,5,9]",
                      equalIntVec (Vector.sub (#entries tblORQ, 0), Vector.fromList [0, 0, 1, 5, 9]))
      val st = checkEulerTable (st, "Rational quartic O_C", oRQ, tblORQ)
      (* SaturateSheaf discovers the missing degree-1 section via Hom_S(m, S/I_C)! *)
      val satORQ = unwrap ("satORQ", SH.saturateSheaf bdg oRQ)
      val st = check (st, "saturateSheaf(O_RQ) isSaturated = true", SH.isSaturated satORQ)
      val secsORQ1 = unwrap ("secsORQ1", SH.globalSections bdg (satORQ, 1))
      val st = check (st, "globalSections(O_RQ, 1) returns all 5 sections!", List.length secsORQ1 = 5)

      (* E. Cotangent & Tangent sheaves of P^2, ideal sheaf of point (non-locally-free!), divisorToSheaf *)
      val omega1P2 = unwrap ("omega1P2", SH.cotangentSheaf bdg (SC.ambientAsScheme p2))
      val tblOm1 = unwrap ("tblOm1", SH.cohomologyTable bdg (omega1P2, {minTwist = ~3, maxTwist = 3}))
      (* Singular verified: h^0=[0,0,0,0,0,3,8], h^1=[0,0,0,1,0,0,0], h^2=[8,3,0,0,0,0,0] *)
      val st = check (st, "Omega^1_{P^2} h^1 = 1 (Hodge h^{1,1})",
                      unwrap ("om1 h1", SH.cohomologyDim bdg (omega1P2, 1, 0)) = 1)
      val st = check (st, "Omega^1_{P^2} h^0(-3..3) = [0,0,0,0,0,3,8]",
                      equalIntVec (Vector.sub (#entries tblOm1, 0), Vector.fromList [0, 0, 0, 0, 0, 3, 8]))
      val st = check (st, "Omega^1_{P^2} h^2(-3..3) = [8,3,0,0,0,0,0]",
                      equalIntVec (Vector.sub (#entries tblOm1, 2), Vector.fromList [8, 3, 0, 0, 0, 0, 0]))
      val st = check (st, "Omega^1_{P^2} isLocallyFree = (true, SOME 2)",
                      unwrap ("lf om1", SH.isLocallyFree bdg omega1P2) = (true, SOME 2))
      val st = check (st, "Omega^1_{P^2} not ACM (h^1 != 0)",
                      not (unwrap ("acm om1", SH.isArithmeticallyCohenMacaulay bdg omega1P2)))

      val tanP2 = unwrap ("tanP2", SH.tangentSheaf bdg (SC.ambientAsScheme p2))
      val st = check (st, "T_{P^2} h^0 = 8 = dim pgl_3",
                      unwrap ("tanP2 h0", SH.cohomologyDim bdg (tanP2, 0, 0)) = 8)
      val st = check (st, "T_{P^2} isLocallyFree = (true, SOME 2)",
                      unwrap ("lf tanP2", SH.isLocallyFree bdg tanP2) = (true, SOME 2))

      (* Ideal sheaf of a point [0:0:1] on P^2 is NOT locally free *)
      val ptIdl = SC.definingIdeal (SC.cluster (p2, [Vector.fromList [qi 0, qi 0, qi 1]]))
      val iPt = SH.idealSheaf (SC.ambientAsScheme p2, ptIdl)
      val st = check (st, "I_P on P^2 isLocallyFree = (false, NONE)",
                      unwrap ("lf iPt", SH.isLocallyFree bdg iPt) = (false, NONE))

      (* DivisorToSheaf: O_{P^2}(2 * L) ~= O_{P^2}(2) *)
      val lineX = SC.hypersurface (p2, x)
      val sh2L = unwrap ("div2L", SH.divisorToSheaf bdg (SC.ambientAsScheme p2, [(lineX, 2)]))
      val st = check (st, "divisorToSheaf(P^2, 2*L) ~= O_{P^2}(2)",
                      unwrap ("iso 2L", SH.isIsomorphic bdg (sh2L, SH.twistingSheaf (SC.ambientAsScheme p2, 2))))

      (* DirectSum, TensorProduct, SerreTwist, Restriction, GlobalSectionSubmodule, Torsion Saturation *)
      val oP2_1 = SH.serreTwist (oP2, 1)
      val oP2_2 = SH.serreTwist (oP2, 2)
      val sumSh = SH.directSum (oP2, oP2_1)
      val st = check (st, "O(0) (+) O(1) h^0 = 4", unwrap ("sum h0", SH.cohomologyDim bdg (sumSh, 0, 0)) = 4)
      val tenSh = unwrap ("tenSh", SH.tensorProduct bdg (oP2_1, oP2_1))
      val st = check (st, "O(1) (x) O(1) ~= O(2)", unwrap ("iso ten", SH.isIsomorphic bdg (tenSh, oP2_2)))
      val resSh = unwrap ("resSh", SH.restriction bdg (oP2_1, lineX))
      val st = check (st, "O_{P^2}(1)|_L h^0 = 2", unwrap ("res h0", SH.cohomologyDim bdg (resSh, 0, 0)) = 2)
      val gss = unwrap ("gss", SH.globalSectionSubmodule bdg oP2_2)
      val st = check (st, "globalSectionSubmodule(O_{P^2}(2)) rank = 6", PM.rank gss = 6)

      (* Finite-length torsion removal: M = S / <x^2, xy, xz> has H^0_m = <x>/<x^2,xy,xz> != 0,
         sheafification equals O_{V(x)}! *)
      val mTors =
        PM.quotient (PM.free (qF, sp2, PM.TOP GC.GrevLex, Vector.fromList [0]),
                     [Vector.fromList [pPow (x, 2)], Vector.fromList [pMul (x, y)], Vector.fromList [pMul (x, zV)]])
      val shTors = SH.create (SC.ambientAsScheme p2, mTors)
      val st = check (st, "torsion sheaf h^0(0) = 1 (torsion killed!)",
                      unwrap ("tors h0", SH.cohomologyDim bdg (shTors, 0, 0)) = 1)
      val st = check (st, "torsion sheaf h^0(1) = 2 (line V(x)!)",
                      unwrap ("tors h0(1)", SH.cohomologyDim bdg (shTors, 0, 1)) = 2)
      val satTors = unwrap ("satTors", SH.saturateSheaf bdg shTors)
      val st = check (st, "saturateSheaf(S/<x^2,xy,xz>) ~= O_{V(x)} on P^2",
                      unwrap ("iso tors", SH.isIsomorphic bdg (satTors, SH.create (SC.ambientAsScheme p2,
                        SH.moduleOf (SH.structureSheaf lineX)))))

      (* Extra Sheaf API coverage: dual(O(1)) ~= O(-1), cotangent of smooth quartic ~= canonical,
         cotangent of cuspidal cubic NOT locally free, higher-rank non-isomorphic bundles on P^1
         with identical Hilbert polynomial 2t + 2, and budget/domain checks *)
      val dualO1 = unwrap ("dual O(1)", SH.dual bdg oP2_1)
      val st = check (st, "dual(O_{P^2}(1)) ~= O_{P^2}(-1)",
                      unwrap ("iso dual", SH.isIsomorphic bdg (dualO1, SH.twistingSheaf (SC.ambientAsScheme p2, ~1))))
      val cotQ4 = unwrap ("cotQ4", SH.cotangentSheaf bdg planeQuartic)
      val st = check (st, "Omega^1_{planeQuartic} ~= omega_{planeQuartic}",
                      unwrap ("iso cotQ4", SH.isIsomorphic bdg (cotQ4, omegaQ4)))
      val st = check (st, "Omega^1_{planeQuartic} isLocallyFree = (true, SOME 1)",
                      unwrap ("lf cotQ4", SH.isLocallyFree bdg cotQ4) = (true, SOME 1))
      val cuspCurve = SC.hypersurface (p2, pSub (pMul (pPow (y, 2), zV), pPow (x, 3)))
      val cotCusp = unwrap ("cotCusp", SH.cotangentSheaf bdg cuspCurve)
      val st = check (st, "Omega^1_{cuspidalCubic} isLocallyFree = (false, NONE) (singular!)",
                      unwrap ("lf cotCusp", SH.isLocallyFree bdg cotCusp) = (false, NONE))
      val p1 = SC.projectiveSpace (qF, Vector.fromList ["u", "v"])
      val p1S = SC.ambientAsScheme p1
      val bTriv = SH.directSum (SH.structureSheaf p1S, SH.structureSheaf p1S)
      val bSplit = SH.directSum (SH.twistingSheaf (p1S, ~1), SH.twistingSheaf (p1S, 1))
      val st = check (st, "O_{P^1}(+)O_{P^1} and O(-1)(+)O(1) have same HilbertPoly 2t+2",
                      unwrap ("hp triv", SH.hilbertPolynomial bdg bTriv)
                      = unwrap ("hp split", SH.hilbertPolynomial bdg bSplit))
      val st = check (st, "O_{P^1}(+)O_{P^1} ~= itself (rank 2 iso test)",
                      unwrap ("iso self rk2", SH.isIsomorphic bdg (bTriv, bTriv)))
      val st = check (st, "O_{P^1}(+)O_{P^1} NOT ~= O(-1)(+)O(1) (Grothendieck splitting!)",
                      not (unwrap ("not iso rk2", SH.isIsomorphic bdg (bTriv, bSplit))))
      val tinyBdg : SC.budget = {
        math = MathBudget.strict16MiB, maxAmbientDim = 4, maxDegree = 4, maxBasisSize = 16,
        maxBlowupSteps = 2, maxTwistRange = 3, maxPoints = 32, maxPrecisionBits = 64,
        maxQuadratureNodes = 16, maxFanCones = 16
      }
      val st = expectMathError (st, "cohomologyTable rejects span > maxTwistRange", MathError.Budget,
                 fn () => SH.cohomologyTable tinyBdg (oP2, {minTwist = ~5, maxTwist = 5}))
      val st = expectMathError (st, "cohomologyDim rejects i < 0", MathError.Domain,
                 fn () => SH.cohomologyDim bdg (oP2, ~1, 0))
    in
      st
    end

  fun runAll () =
    let
      val st = {passed = 0, failed = 0}
      val st = testSchemeCore st
      val st = testSchemePoints st
      val st = testSchemeMaps st
      val st = testLinearSystems st
      val st = testSheaves st
      val () =
        print ("=== SchemeSheafTest Summary: "
               ^ Int.toString (#passed st) ^ " passed, "
               ^ Int.toString (#failed st) ^ " failed ===\n")
    in
      if #failed st > 0 then
        raise Fail ("scheme_sheaf_test failed with " ^ Int.toString (#failed st) ^ " failures")
      else print "PASS scheme_sheaf_test\n"
    end
end

val () = SchemeSheafTest.runAll ()
