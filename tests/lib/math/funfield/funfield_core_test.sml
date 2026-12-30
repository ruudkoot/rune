(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/funfield *)
(* Pillar 5 P5.M0 + P5.M4 black-box acceptance and mathematical self-verifier tests:
   FunFieldBudget, RatFunField (univariate/multivariate K(t_1,...,t_n), partial
   fractions, PGL_2 automorphisms), AlgFunField (towers, exact constant fields,
   genus), FunOrder (finite/infinite Round-2 maximal orders, differents, ideals,
   Dedekind ctx), Places (decomposition, valuations, residue fields, Hensel-lifted
   local series embeddings, degree-d enumeration), and Divisor (principal/canonical
   divisors, differentials, Residue Theorem, Cartier operator). *)

structure FunFieldCoreTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure PC = PolyCtx
  structure RF = RatFunc
  structure MP = MPoly
  structure PS = PowerSeries
  structure Pui = PuiseuxSeries
  structure FFB = FunFieldBudget
  structure RFF = RatFunField
  structure AFF = AlgFunField
  structure FO = FunOrder
  structure PL = Places
  structure DV = Divisor

  val check = Expect.that
  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromIntInf (z n)
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises (label, fn MathError.Error {kind, ...} => kind = expected | _ => false, f)

  fun polyFromList (fctx : 'a RC.field_ctx) (cs : 'a list) : 'a PC.poly =
    PC.normalize (#ring fctx) (Vector.fromList cs)

  fun qPoly (cs : int list) : R.t PC.poly =
    polyFromList RC.ratFieldCtx (List.map qi cs)

  fun ffPoly (ff : FF.field) (cs : int list) : FF.elt PC.poly =
    polyFromList (FF.fieldCtx ff) (List.map (fn k => FF.ofInt (ff, z k)) cs)

  fun checkResidueTheorem
        (label : string, fld : 'a AFF.field, w : 'a DV.differential, extraPlaces : 'a PL.place list) : unit =
    let
      val r = #ring (AFF.baseCtx fld)
      val dW = DV.divisorOfDifferential w
      val polePlaces = DV.support (DV.polePart dW)
      fun addPlace (pl, acc) =
        if List.exists (fn q => PL.equal (pl, q)) acc then acc else pl :: acc
      val allPlaces = List.foldl addPlace polePlaces extraPlaces
      val total =
        List.foldl (fn (pl, acc) => #add r (acc, DV.residueTrace (w, pl))) (#zero r) allPlaces
    in
      check (label, #isZero r total)
    end

  fun testBudget () =
    let
      val b = FFB.strict16MiB
      val b2 = FFB.fromMathBudget MathBudget.strict16MiB
      val () = check ("FunFieldBudget.strict16MiB maxExtensionDegree <= 16", #maxExtensionDegree b <= 16)
      val () = check ("FunFieldBudget.fromMathBudget positive", #maxPlaces b2 > 0 andalso #maxWittLength b2 > 0)
      val () = FFB.checkExtensionDegree (b, "test", 4)
      val () = FFB.checkPolyDegree (b, "test", 10)
      val () = FFB.checkOrderIters (b, "test", 10)
      val () = FFB.checkPlaces (b, "test", 100)
      val () = FFB.checkSeriesPrec (b, "test", 32)
      val () = FFB.checkWittLength (b, "test", 4)
      val () = expectMathError ("budget ext deg overflow", MathError.Budget,
        fn () => FFB.checkExtensionDegree (b, "test", #maxExtensionDegree b + 1))
      val () = expectMathError ("budget series prec overflow", MathError.Budget,
        fn () => FFB.checkSeriesPrec (b, "test", #maxSeriesPrec b + 1))
      val () = expectMathError ("budget witt len 0", MathError.Budget,
        fn () => FFB.checkWittLength (b, "test", 0))
    in
      ()
    end

  fun testRatFunFieldUni () =
    let
      (* 1. Over Q: partial fractions with repeated linear + irreducible quadratic factors *)
      val qt = RFF.createUniRat "t"
      val qCtx = RC.ratFieldCtx
      val qR = #ring qCtx
      val pNum = qPoly [7, ~1, 0, 2, 0, 1] (* t^5 + 2*t^3 - t + 7 *)
      val tM1 = qPoly [~1, 1]
      val tP2 = qPoly [2, 1]
      val t2P1 = qPoly [1, 0, 1]
      val den = PC.mul qR (PC.mul qR (PC.mul qR (tM1, tM1), tP2), PC.mul qR (t2P1, t2P1))
      val f = RFF.uniMake (qt, pNum, den)
      val pf = RFF.partialFractions (qt, f)
      val pfSqf = RFF.partialFractionsSqf (qt, f)
      val () = check ("RatFunField Q partialFractions terms proper",
        List.all (fn (base, exp, num) =>
          exp >= 1 andalso PC.degree num < PC.degree base) (#terms pf))
      val () = check ("RatFunField Q partialFractions exact recombine",
        RFF.uniEqual (qt, RFF.recombinePartialFractions (qt, pf), f))
      val () = check ("RatFunField Q partialFractionsSqf exact recombine",
        RFF.uniEqual (qt, RFF.recombinePartialFractions (qt, pfSqf), f))
      val () = check ("RatFunField Q valAtPoly (t-1)", RFF.uniValuationAtPoly (qt, f, tM1) = ~2)
      val () = check ("RatFunField Q valAtPoly (t^2+1)", RFF.uniValuationAtPoly (qt, f, t2P1) = ~2)
      val () = check ("RatFunField Q valAtInf", RFF.uniValuationAtInf (qt, f) = 2)

      (* Derivative quotient rule and evaluation *)
      val g = RFF.uniMake (qt, qPoly [1, 2], qPoly [3, 1]) (* (2t + 1)/(t + 3) *)
      val df = RFF.uniDeriv (qt, f)
      val dg = RFF.uniDeriv (qt, g)
      val dProd = RFF.uniDeriv (qt, RFF.uniMul (qt, f, g))
      val leibniz = RFF.uniAdd (qt, RFF.uniMul (qt, df, g), RFF.uniMul (qt, f, dg))
      val () = check ("RatFunField Q deriv Leibniz rule", RFF.uniEqual (qt, dProd, leibniz))
      val () = check ("RatFunField Q evaluate g(2) = 1", RFF.uniEvaluate (qt, g, qi 2) = qi 1)

      (* PGL_2(Q) automorphisms *)
      val s1 = RFF.makeAuto (qt, {a = qi 2, b = qi 1, c = qi 1, d = qi 3})
      val s2 = RFF.makeAuto (qt, {a = qi 1, b = qi ~2, c = qi 3, d = qi 1})
      val s12 = RFF.composeAuto (qt, s1, s2)
      val s1Inv = RFF.invertAuto (qt, s1)
      val () = check ("PGL2 s1 * s1^-1 = id",
        RFF.autoEqual (qt, RFF.composeAuto (qt, s1, s1Inv), RFF.identityAuto qt))
      val () = check ("PGL2 composeAuto matches sequential applyAuto",
        RFF.uniEqual (qt, RFF.applyAuto (qt, s12, g),
          RFF.applyAuto (qt, s2, RFF.applyAuto (qt, s1, g))))
      val iso1 = RFF.autoToIso (qt, s1)
      val () = check ("PGL2 autoToIso verifyIsoOn",
        MathMap.verifyIsoOn (fn (x, y) => RFF.uniEqual (qt, x, y), fn (x, y) => RFF.uniEqual (qt, x, y))
          (iso1, [RFF.uniGen qt, g, f], [RFF.uniGen qt, g, f]))
      val () = expectMathError ("PGL2 singular raises Singular", MathError.Singular,
        fn () => RFF.makeAuto (qt, {a = qi 1, b = qi 2, c = qi 2, d = qi 4}))

      (* 2. Over F_5: partial fractions *)
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val f5R = #ring (#field f5Ff)
      val f5t = RFF.createUniFiniteField (f5Ff, "t")
      val p1 = ffPoly f5 [2, 0, 1] (* t^2 + 2 irred over F_5 *)
      val p2 = ffPoly f5 [4, 1]    (* t - 1 *)
      val num5 = ffPoly f5 [2, 3, 0, 0, 1] (* t^4 + 3t + 2 *)
      val den5 = PC.mul f5R (PC.mul f5R (p1, p1), PC.mul f5R (PC.mul f5R (p2, p2), p2))
      val elem5 = RFF.uniMake (f5t, num5, den5)
      val pf5 = RFF.partialFractions (f5t, elem5)
      val () = check ("RatFunField F_5 partialFractions exact recombine",
        RFF.uniEqual (f5t, RFF.recombinePartialFractions (f5t, pf5), elem5))

      (* 3. Over F_4 (char 2!): partial fractions with squared factors *)
      val f4 = FF.init (z 2, 2)
      val f4Ff = FF.finiteFieldCtx f4
      val f4R = #ring (#field f4Ff)
      val f4t = RFF.createUniFiniteField (f4Ff, "t")
      val q1 = ffPoly f4 [1, 1] (* t + 1 *)
      val a4 = FF.gen f4
      val q2 = polyFromList (#field f4Ff) [a4, FF.one f4] (* t + a4 *)
      val den4 = PC.mul f4R (PC.mul f4R (q1, q1), PC.mul f4R (q2, q2))
      val num4 = ffPoly f4 [1, 0, 0, 1] (* t^3 + 1 *)
      val elem4 = RFF.uniMake (f4t, num4, den4)
      val pf4 = RFF.partialFractions (f4t, elem4)
      val () = check ("RatFunField F_4 char-2 partialFractions exact recombine",
        RFF.uniEqual (f4t, RFF.recombinePartialFractions (f4t, pf4), elem4))
    in
      ()
    end

  fun testRatFunFieldMulti () =
    let
      val mq = RFF.createMultiRat (Vector.fromList ["x", "y"])
      val qR = #ring RC.ratFieldCtx
      val sp = RFF.multiSpec mq
      val x = MP.var qR (sp, 0)
      val y = MP.var qR (sp, 1)
      val x2My2 = MP.sub qR (MP.mul qR (x, x), MP.mul qR (y, y))
      val xPy = MP.add qR (x, y)
      val xMy = MP.sub qR (x, y)
      val xPy2 = MP.mul qR (xPy, xPy)
      (* (x^2 - y^2) / (x + y)^2 = (x - y) / (x + y) *)
      val r1 = RFF.multiMake (mq, x2My2, xPy2)
      val rExpected = RFF.multiMake (mq, xMy, xPy)
      val () = check ("RatFunField multi Q GCD normalization", RFF.multiEqual (mq, r1, rExpected))
      val () = check ("RatFunField multi Q totalDegree num = 1", MP.totalDegree (RFF.multiNumerator r1) = 1)
      val () = check ("RatFunField multi Q totalDegree den = 1", MP.totalDegree (RFF.multiDenominator r1) = 1)

      (* Mixed partials Schwarz symmetry d_x d_y (r1 * r2) = d_y d_x (r1 * r2) *)
      val r2 = RFF.multiMake (mq, MP.add qR (x, MP.const qR (sp, qi 1)), MP.add qR (MP.mul qR (y, y), MP.const qR (sp, qi 1)))
      val prod = RFF.multiMul (mq, r1, r2)
      val dxy = RFF.multiDeriv (mq, RFF.multiDeriv (mq, prod, 1), 0)
      val dyx = RFF.multiDeriv (mq, RFF.multiDeriv (mq, prod, 0), 1)
      val () = check ("RatFunField multi Q Schwarz symmetry", RFF.multiEqual (mq, dxy, dyx))
      val () = check ("RatFunField multi Q evaluate (3, 1) = 1/2",
        RFF.multiEvaluate (mq, r1, Vector.fromList [qi 3, qi 1]) = q (1, 2))

      (* Substitution: substitute (x, y) |-> (y, x) negates (x-y)/(x+y) *)
      val subSwap = RFF.multiSubstitute (mq, r1, Vector.fromList [RFF.multiGen (mq, 1), RFF.multiGen (mq, 0)])
      val () = check ("RatFunField multi Q substitute swap = -r1",
        RFF.multiEqual (mq, subSwap, RFF.multiNeg (mq, r1)))

      (* Multivariate over F_5 *)
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val f5R = #ring (#field f5Ff)
      val m5 = RFF.createMultiFiniteField (f5Ff, Vector.fromList ["u", "v"])
      val sp5 = RFF.multiSpec m5
      val u = MP.var f5R (sp5, 0)
      val v = MP.var f5R (sp5, 1)
      val u3Mv3 = MP.sub f5R (MP.pow f5R (u, 3), MP.pow f5R (v, 3))
      val u2Mv2 = MP.sub f5R (MP.pow f5R (u, 2), MP.pow f5R (v, 2))
      val frac5 = RFF.multiMake (m5, u3Mv3, u2Mv2)
      val () = check ("RatFunField multi F_5 GCD reduces degree to 2/1",
        MP.totalDegree (RFF.multiNumerator frac5) = 2 andalso MP.totalDegree (RFF.multiDenominator frac5) = 1)
      val m5Ctx = RFF.multiFieldCtx m5
      val () = check ("RatFunField multi F_5 inv * a = 1",
        #equal (#ring m5Ctx) (#mul (#ring m5Ctx) (frac5, #inv m5Ctx frac5), #one (#ring m5Ctx)))
    in
      ()
    end

  fun testEllipticF5 () =
    let
      (* E: y^2 = x^3 + x + 1 over F_5: g = 1, #E(F_5) = 9, #places(deg 2) = 9, Hasse invariant = 2 *)
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val f5Ctx = #field f5Ff
      val f5R = #ring f5Ctx
      val zeroP = Vector.fromList []
      val oneP = ffPoly f5 [1]
      val negRhs = ffPoly f5 [4, 4, 0, 4] (* -(x^3 + x + 1) mod 5 *)
      val defPoly = Vector.fromList [negRhs, zeroP, oneP]
      val fld = AFF.createFiniteFieldPoly (FFB.default, f5Ff, defPoly, {xName = "x", yName = "y"})
      val x = AFF.baseGen fld
      val y = AFF.gen fld
      val () = check ("Elliptic/F_5 degree = 2", AFF.degree fld = 2)
      val () = check ("Elliptic/F_5 isSeparable", AFF.isSeparable fld)
      val () = check ("Elliptic/F_5 isGlobal", AFF.isGlobal fld)
      val () = check ("Elliptic/F_5 exactConstantDegree = 1", AFF.exactConstantDegree fld = 1)
      val () = check ("Elliptic/F_5 genus = 1", AFF.genus fld = 1)

      (* Arithmetic, norm, trace, minPoly, derivBase *)
      val alpha = AFF.add (fld, y, AFF.add (fld, x, AFF.one fld)) (* y + x + 1 *)
      val alphaInv = AFF.inv (fld, alpha)
      val () = check ("Elliptic/F_5 alpha * alpha^-1 = 1", AFF.equal (fld, AFF.mul (fld, alpha, alphaInv), AFF.one fld))
      val trY = AFF.trace (fld, y)
      val nmY = AFF.norm (fld, y)
      val () = check ("Elliptic/F_5 Tr(y) = 0", Vector.length (RF.numerator trY) = 0)
      val () = check ("Elliptic/F_5 N(y) = -(x^3+x+1)",
        PC.degree (RF.numerator nmY) = 3 andalso PC.degree (RF.denominator nmY) = 0)
      val dyDx = AFF.derivBase (fld, y)
      (* 2*y * (dy/dx) = 3*x^2 + 1 *)
      val lhsDeriv = AFF.mul (fld, AFF.mul (fld, AFF.fromBase (fld, FF.ofInt (f5, z 2)), y), dyDx)
      val rhsDeriv = AFF.fromBasePoly (fld, ffPoly f5 [1, 0, 3])
      val () = check ("Elliptic/F_5 derivBase 2y*dy/dx = 3x^2+1", AFF.equal (fld, lhsDeriv, rhsDeriv))

      (* Finite and infinite maximal orders & ideals *)
      val ordFin = FO.maximalOrderFinite fld
      val ordInf = FO.maximalOrderInfinite fld
      val () = check ("Elliptic/F_5 disc(O_fin) deg = 3", PC.degree (FO.discriminant ordFin) = 3)
      val () = check ("Elliptic/F_5 disc(O_inf) v_u = 1",
        RFF.uniValuationAtPoly (RFF.createUniFiniteField (f5Ff, "u"),
          RFF.uniFromPoly (RFF.createUniFiniteField (f5Ff, "u"), FO.discriminant ordInf), ffPoly f5 [0, 1]) = 1)
      val diffFin = FO.different ordFin
      val idlAlpha = FO.principalIdeal (ordFin, y)
      val () = check ("Elliptic/F_5 ideal * idealInv = 1",
        FO.idealEqual (FO.idealMul (idlAlpha, FO.idealInv idlAlpha), FO.oneIdeal ordFin))
      val () = check ("Elliptic/F_5 different is integral", FO.idealIsIntegral diffFin)

      (* Places: infinite, rational (deg 1), deg 2, fundamental identity *)
      val infPls = PL.infinitePlaces fld
      val () = check ("Elliptic/F_5 1 infinite place", List.length infPls = 1)
      val pInf = hd infPls
      val () = check ("Elliptic/F_5 P_oo e=2, f=1, deg=1",
        PL.ramificationIndex pInf = 2 andalso PL.inertiaDegree pInf = 1 andalso PL.degree pInf = 1)
      val () = check ("Elliptic/F_5 v_oo(x) = -2, v_oo(y) = -3",
        PL.valuation (pInf, x) = ~2 andalso PL.valuation (pInf, y) = ~3)

      val ratPls = PL.rationalPlaces fld
      val () = check ("Elliptic/F_5 #rationalPlaces = 9", List.length ratPls = 9)
      val deg2Pls = PL.placesOfDegree (fld, 2)
      val () = check ("Elliptic/F_5 #placesOfDegree 2 = 9", List.length deg2Pls = 9)

      (* Fundamental identity sum e_P f_P = 2 at x - 1 (inert, f = 2) and x - 0 (split) *)
      val plsX1 = PL.placesAboveLinear (fld, FF.ofInt (f5, z 1))
      val efX1 = List.foldl (fn (p, a) => a + PL.ramificationIndex p * PL.inertiaDegree p) 0 plsX1
      val () = check ("Elliptic/F_5 sum e*f = 2 at x=1", efX1 = 2 andalso List.length plsX1 = 1)
      val pDeg2 = hd plsX1
      val () = check ("Elliptic/F_5 place at x=1 has deg=2", PL.degree pDeg2 = 2)

      (* Local power series expansion satisfies y(t)^2 = x(t)^3 + x(t) + 1 at P_oo AND at deg-2 place! *)
      fun verifyCurveSeries (lbl : string, pl : FF.elt PL.place, prec : int) =
        let
          val rCtx = PL.residueFieldCtx pl
          val rR = #ring rCtx
          val xs = PL.expandAtPlace (pl, x, prec)
          val ys = PL.expandAtPlace (pl, y, prec)
          val y2 = PS.mul rR (ys, ys)
          val x2 = PS.mul rR (xs, xs)
          val x3 = PS.mul rR (x2, xs)
          val oneS = PS.fromPoly rR (Vector.fromList [#one rR], prec)
          val rhs = PS.add rR (PS.add rR (x3, xs), oneS)
          val diff = PS.sub rR (y2, rhs)
          val diffVal = PS.valuation diff
        in
          check (lbl, PS.relPrec diff = 0 orelse diffVal >= prec - 4)
        end
      val () = verifyCurveSeries ("Elliptic/F_5 expandAtPlace curve eq at P_oo", pInf, 10)
      val () = verifyCurveSeries ("Elliptic/F_5 expandAtPlace curve eq at deg-2 place (x=1)", pDeg2, 8)
      val puiInf = PL.expandAtPlacePuiseux (pInf, y, 8)
      val () = check ("Elliptic/F_5 Puiseux valuation of y at P_oo = -3/2",
        Pui.valuation puiInf = q (~3, 2))

      (* Divisors: deg(div(a)) = 0, canonical divisor deg = 2g-2 = 0, holomorphic dx/y *)
      val divAlpha = DV.principalDivisor (fld, alpha)
      val () = check ("Elliptic/F_5 deg(div(alpha)) = 0", DV.degree divAlpha = 0)
      (* Element with cancelling norm at x = 0: (y - 1) / (y + 1) *)
      val cancelElt = AFF.divF (fld, AFF.sub (fld, y, AFF.one fld), AFF.add (fld, y, AFF.one fld))
      val divCancel = DV.principalDivisor (fld, cancelElt)
      val () = check ("Elliptic/F_5 deg(div((y-1)/(y+1))) = 0 and non-empty support",
        DV.degree divCancel = 0 andalso not (DV.isZero divCancel))
      val kDiv = DV.canonicalDivisor fld
      val () = check ("Elliptic/F_5 deg(K_F) = 2g - 2 = 0", DV.degree kDiv = 0)
      val omegaHol = DV.differential (fld, AFF.inv (fld, y)) (* dx / y *)
      val () = check ("Elliptic/F_5 div(dx/y) = 0", DV.isZero (DV.divisorOfDifferential omegaHol))

      (* Residue Theorem over F_5 (including poles at degree-2 place x=1 and P_oo!) *)
      val w1 = DV.differential (fld, AFF.inv (fld, x)) (* dx / x *)
      val w2 = DV.differential (fld, AFF.divF (fld, y, AFF.sub (fld, x, AFF.one fld))) (* y dx / (x - 1) *)
      val w3 = DV.differential (fld,
        AFF.divF (fld, AFF.add (fld, AFF.mul (fld, x, x), y),
          AFF.mul (fld, x, AFF.sub (fld, x, AFF.fromBase (fld, FF.ofInt (f5, z 2))))))
      val () = checkResidueTheorem ("Elliptic/F_5 Residue Theorem dx/x", fld, w1, [pInf])
      val () = checkResidueTheorem ("Elliptic/F_5 Residue Theorem y*dx/(x-1) (deg-2 pole!)", fld, w2, [pInf, pDeg2])
      val () = checkResidueTheorem ("Elliptic/F_5 Residue Theorem (x^2+y)dx/(x(x-2))", fld, w3, [pInf])

      (* Cartier operator: C(dx/y) = 2 * (dx/y) (Hasse invariant = 2), C(d(alpha)) = 0 *)
      val cOmega = DV.cartier omegaHol
      val ratio = DV.differentialRatio (cOmega, omegaHol)
      val () = check ("Elliptic/F_5 Cartier Hasse invariant C(dx/y) = 2*(dx/y)",
        AFF.equal (fld, ratio, AFF.fromBase (fld, FF.ofInt (f5, z 2))))
      val exactW = DV.exactDifferential (fld, alpha)
      val () = check ("Elliptic/F_5 Cartier kills exact differential C(d(alpha)) = 0",
        DV.differentialIsZero (DV.cartier exactW))
      val f5Pow = AFF.pow (fld, alpha, z 5)
      val lhsCart = DV.cartier (DV.differentialScale (f5Pow, omegaHol))
      val rhsCart = DV.differentialScale (alpha, cOmega)
      val () = check ("Elliptic/F_5 Cartier p^-1-linearity C(a^5 * w) = a * C(w)",
        DV.differentialEqual (lhsCart, rhsCart))
    in
      ()
    end

  fun testEllipticQ () =
    let
      (* E: y^2 = x^3 + x + 1 over Q: g = 1, deg(K) = 0, degree-2 place over x^2 + 1 *)
      val zeroP = Vector.fromList []
      val oneP = qPoly [1]
      val defPoly = Vector.fromList [qPoly [~1, ~1, 0, ~1], zeroP, oneP]
      val fld = AFF.createRatPoly (FFB.default, defPoly, {xName = "x", yName = "y"})
      val x = AFF.baseGen fld
      val y = AFF.gen fld
      val () = check ("Elliptic/Q degree = 2", AFF.degree fld = 2)
      val () = check ("Elliptic/Q exactConstantDegree = 1", AFF.exactConstantDegree fld = 1)
      val () = check ("Elliptic/Q genus = 1", AFF.genus fld = 1)
      val kDiv = DV.canonicalDivisor fld
      val () = check ("Elliptic/Q deg(K_F) = 0", DV.degree kDiv = 0)
      val omegaHol = DV.differential (fld, AFF.inv (fld, y))
      val () = check ("Elliptic/Q div(dx/y) = 0", DV.isZero (DV.divisorOfDifferential omegaHol))

      val plsX0 = PL.placesAboveLinear (fld, qi 0)
      val () = check ("Elliptic/Q 2 rational places above x=0", List.length plsX0 = 2)
      val x2P1 = qPoly [1, 0, 1]
      val plsX2P1 = PL.placesAbove (fld, x2P1)
      val ef = List.foldl (fn (p, a) => a + PL.ramificationIndex p * PL.inertiaDegree p) 0 plsX2P1
      val () = check ("Elliptic/Q sum e*f = 2 above x^2+1", ef = 2)

      (* Residue Theorem over Q with pole at irreducible quadratic x^2 + 1 *)
      val wQ = DV.differential (fld, AFF.divF (fld, AFF.add (fld, x, y), AFF.fromBasePoly (fld, x2P1)))
      val () = checkResidueTheorem ("Elliptic/Q Residue Theorem (x+y)dx/(x^2+1)", fld, wQ, plsX2P1)
    in
      ()
    end

  fun testHermitianCurves () =
    let
      (* 1. Hermitian curve y^2 + y = x^3 over F_4 (char 2, g = 1, #ratPlaces = 9 = 1 + 4 + 2*1*2) *)
      val f4 = FF.init (z 2, 2)
      val f4Ff = FF.finiteFieldCtx f4
      val defH2 = Vector.fromList [ffPoly f4 [0, 0, 0, 1], ffPoly f4 [1], ffPoly f4 [1]]
      val fldH2 = AFF.createFiniteFieldPoly (FFB.default, f4Ff, defH2, {xName = "x", yName = "y"})
      val () = check ("Hermitian/F_4 g = 1", AFF.genus fldH2 = 1)
      val () = check ("Hermitian/F_4 exactConstantDegree = 1", AFF.exactConstantDegree fldH2 = 1)
      val ratH2 = PL.rationalPlaces fldH2
      val () = check ("Hermitian/F_4 #rationalPlaces = 9 (Hasse-Weil max!)", List.length ratH2 = 9)
      val kH2 = DV.canonicalDivisor fldH2
      val () = check ("Hermitian/F_4 deg(K_F) = 0", DV.degree kH2 = 0)
      val () = check ("Hermitian/F_4 dx is holomorphic (div(dx) = 0)", DV.isZero kH2)
      val () = check ("Hermitian/F_4 supersingular C(dx) = 0",
        DV.differentialIsZero (DV.cartier (DV.differential (fldH2, AFF.one fldH2))))
      val wH2 = DV.differential (fldH2, AFF.divF (fldH2, AFF.mul (fldH2, AFF.baseGen fldH2, AFF.baseGen fldH2), AFF.gen fldH2))
      val () = checkResidueTheorem ("Hermitian/F_4 Residue Theorem x^2*dx/y (wild char 2!)", fldH2, wH2, [])

      (* 2. Hermitian curve y^3 + y = x^4 over F_9 (char 3, g = 3, #ratPlaces = 28 = 1 + 9 + 2*3*3) *)
      val f9 = FF.init (z 3, 2)
      val f9Ff = FF.finiteFieldCtx f9
      val zeroP9 = Vector.fromList []
      val defH3 = Vector.fromList [ffPoly f9 [0, 0, 0, 0, 2], ffPoly f9 [1], zeroP9, ffPoly f9 [1]]
      val fldH3 = AFF.createFiniteFieldPoly (FFB.default, f9Ff, defH3, {xName = "x", yName = "y"})
      val () = check ("Hermitian/F_9 degree = 3", AFF.degree fldH3 = 3)
      val () = check ("Hermitian/F_9 exactConstantDegree = 1", AFF.exactConstantDegree fldH3 = 1)
      val () = check ("Hermitian/F_9 genus = 3", AFF.genus fldH3 = 3)
      val ordInfH3 = FO.maximalOrderInfinite fldH3
      val () = check ("Hermitian/F_9 Round-2 enlarged O_oo with index = u (deg 1)",
        PC.degree (FO.index ordInfH3) = 1)
      val () = check ("Hermitian/F_9 v_u(disc(O_oo)) = 10",
        RFF.uniValuationAtPoly (RFF.createUniFiniteField (f9Ff, "u"),
          RFF.uniFromPoly (RFF.createUniFiniteField (f9Ff, "u"), FO.discriminant ordInfH3), ffPoly f9 [0, 1]) = 10)
      val ratH3 = PL.rationalPlaces fldH3
      val () = check ("Hermitian/F_9 #rationalPlaces = 28 (Hasse-Weil max!)", List.length ratH3 = 28)
      val kH3 = DV.canonicalDivisor fldH3
      val () = check ("Hermitian/F_9 deg(K_F) = 2*3 - 2 = 4", DV.degree kH3 = 4)
      (* Wild char-3 Residue Theorem: w = (x^3 / y) dx has res_{P_0} = 1, res_{P_oo} = -1! *)
      val x3 = AFF.pow (fldH3, AFF.baseGen fldH3, z 3)
      val wH3 = DV.differential (fldH3, AFF.divF (fldH3, x3, AFF.gen fldH3))
      val () = checkResidueTheorem ("Hermitian/F_9 Residue Theorem x^3*dx/y (wild char 3!)", fldH3, wH3, [])
      val pInfH3 = hd (PL.infinitePlaces fldH3)
      val resInfH3 = DV.residueTrace (wH3, pInfH3)
      val () = check ("Hermitian/F_9 res_{P_oo}(x^3*dx/y) = -1 in F_9",
        #equal (#ring (#field f9Ff)) (resInfH3, FF.ofInt (f9, z 2)))

      (* 3. Hermitian curve y^4 + y = x^5 over F_16 (char 2, g = 6, #ratPlaces = 65 = 1 + 16 + 2*6*4) *)
      val f16 = FF.init (z 2, 4)
      val f16Ff = FF.finiteFieldCtx f16
      val zeroP16 = Vector.fromList []
      val defH4 = Vector.fromList [ffPoly f16 [0, 0, 0, 0, 0, 1], ffPoly f16 [1], zeroP16, zeroP16, ffPoly f16 [1]]
      val fldH4 = AFF.createFiniteFieldPoly (FFB.default, f16Ff, defH4, {xName = "x", yName = "y"})
      val () = check ("Hermitian/F_16 degree = 4", AFF.degree fldH4 = 4)
      val () = check ("Hermitian/F_16 genus = 6", AFF.genus fldH4 = 6)
      val ordInfH4 = FO.maximalOrderInfinite fldH4
      val () = check ("Hermitian/F_16 Round-2 enlarged O_oo with index = u^3 (deg 3)",
        PC.degree (FO.index ordInfH4) = 3)
      val () = check ("Hermitian/F_16 v_u(disc(O_oo)) = 18",
        RFF.uniValuationAtPoly (RFF.createUniFiniteField (f16Ff, "u"),
          RFF.uniFromPoly (RFF.createUniFiniteField (f16Ff, "u"), FO.discriminant ordInfH4), ffPoly f16 [0, 1]) = 18)
      val ratH4 = PL.rationalPlaces fldH4
      val () = check ("Hermitian/F_16 #rationalPlaces = 65 (Hasse-Weil max!)", List.length ratH4 = 65)
      val kH4 = DV.canonicalDivisor fldH4
      val () = check ("Hermitian/F_16 deg(K_F) = 2*6 - 2 = 10", DV.degree kH4 = 10)
    in
      ()
    end

  fun testSingularOrdersAndConstants () =
    let
      (* 1. Singular genus-0 curve y^2 = x^3*(x - 1) over Q *)
      val zeroP = Vector.fromList []
      val oneP = qPoly [1]
      val defS1 = Vector.fromList [qPoly [0, 0, 0, 1, ~1], zeroP, oneP] (* y^2 - x^4 + x^3 = 0 *)
      val fldS1 = AFF.createRatPoly (FFB.default, defS1, {xName = "x", yName = "y"})
      val ordEq1 = FO.equationOrderFinite fldS1
      val ordMax1 = FO.maximalOrderFinite fldS1
      val () = check ("Singular y^2=x^3(x-1) eq order disc deg = 4", PC.degree (FO.discriminant ordEq1) = 4)
      val () = check ("Singular y^2=x^3(x-1) max order index deg = 1", PC.degree (FO.index ordMax1) = 1)
      val () = check ("Singular y^2=x^3(x-1) max order disc deg = 2", PC.degree (FO.discriminant ordMax1) = 2)
      val () = check ("Singular y^2=x^3(x-1) y/x is integral in O_fin",
        FO.isIntegral (ordMax1, AFF.divF (fldS1, AFF.gen fldS1, AFF.baseGen fldS1)))
      val () = check ("Singular y^2=x^3(x-1) genus = 0", AFF.genus fldS1 = 0)
      val () = check ("Singular y^2=x^3(x-1) 2 infinite places", List.length (PL.infinitePlaces fldS1) = 2)
      val () = check ("Singular y^2=x^3(x-1) deg(K_F) = -2", DV.degree (DV.canonicalDivisor fldS1) = ~2)

      (* 2. Singular genus-1 curve y^3 = x^2*(x - 1)^2 over Q (enlarges BOTH O_fin and O_oo!) *)
      val rhs2 = qPoly [0, 0, ~1, 2, ~1] (* -x^2(x-1)^2 = -x^4 + 2x^3 - x^2 *)
      val defS2 = Vector.fromList [rhs2, zeroP, zeroP, oneP]
      val fldS2 = AFF.createRatPoly (FFB.default, defS2, {xName = "x", yName = "y"})
      val ordMaxFin2 = FO.maximalOrderFinite fldS2
      val ordMaxInf2 = FO.maximalOrderInfinite fldS2
      val () = check ("Singular y^3=x^2(x-1)^2 O_fin index deg = 2", PC.degree (FO.index ordMaxFin2) = 2)
      val () = check ("Singular y^3=x^2(x-1)^2 O_fin disc deg = 4", PC.degree (FO.discriminant ordMaxFin2) = 4)
      val () = check ("Singular y^3=x^2(x-1)^2 O_oo index deg = 1", PC.degree (FO.index ordMaxInf2) = 1)
      val () = check ("Singular y^3=x^2(x-1)^2 genus = 1", AFF.genus fldS2 = 1)
      val () = check ("Singular y^3=x^2(x-1)^2 deg(K_F) = 0", DV.degree (DV.canonicalDivisor fldS2) = 0)
      val () = check ("Singular y^3=x^2(x-1)^2 deg(div(y)) = 0",
        DV.degree (DV.principalDivisor (fldS2, AFF.gen fldS2)) = 0)

      (* 3. Disguised constant field extension y^2 + x^2 = 0 over F_3 => F_9(x) *)
      val f3 = FF.init (z 3, 1)
      val f3Ff = FF.finiteFieldCtx f3
      val defConst = Vector.fromList [ffPoly f3 [0, 0, 1], Vector.fromList [], ffPoly f3 [1]]
      val fldConst = AFF.createFiniteFieldPoly (FFB.default, f3Ff, defConst, {xName = "x", yName = "y"})
      val cfInfo = AFF.exactConstantField fldConst
      val () = check ("Constant ext y^2+x^2=0/F_3 exactConstantDegree = 2", #degree cfInfo = 2)
      val () = check ("Constant ext y^2+x^2=0/F_3 minPoly deg = 2", PC.degree (#minPoly cfInfo) = 2)
      val () = check ("Constant ext y^2+x^2=0/F_3 genus = 0", AFF.genus fldConst = 0)
      val () = check ("Constant ext y^2+x^2=0/F_3 deg(K_F) = -2", DV.degree (DV.canonicalDivisor fldConst) = ~2)
    in
      ()
    end

  fun testTowerExtension () =
    let
      (* Tower E = Q(x)[y]/(y^2 - x), F = E[z]/(z^2 - (x + 1)) *)
      val zeroP = Vector.fromList []
      val oneP = qPoly [1]
      val defE = Vector.fromList [qPoly [0, ~1], zeroP, oneP]
      val eFld = AFF.createRatPoly (FFB.default, defE, {xName = "x", yName = "y"})
      val xE = AFF.baseGen eFld
      val negXp1 = AFF.neg (eFld, AFF.add (eFld, xE, AFF.one eFld))
      val relPoly = Vector.fromList [negXp1, AFF.zero eFld, AFF.one eFld]
      val tower = AFF.extend (eFld, relPoly, "w")
      val fFld = #extField tower
      val emb = #embed tower
      val zElt = #relGen tower
      val yInF = MathMap.applyHom (emb, AFF.gen eFld)
      val xInF = MathMap.applyHom (emb, xE)
      val () = check ("Tower relDegree = 2, abs degree = 4",
        #relDegree tower = 2 andalso AFF.degree fFld = 4)
      val () = check ("Tower yInF^2 = xInF", AFF.equal (fFld, AFF.mul (fFld, yInF, yInF), xInF))
      val () = check ("Tower z^2 = x + 1",
        AFF.equal (fFld, AFF.mul (fFld, zElt, zElt), AFF.add (fFld, xInF, AFF.one fFld)))
      val () = check ("Tower genus = 0", AFF.genus fFld = 0)
      (* Relative trace & norm transitivity: Tr_{E/K(x)}(Tr_{F/E}(a)) = Tr_{F/K(x)}(a) *)
      val elem = AFF.add (fFld, AFF.mul (fFld, yInF, zElt), AFF.add (fFld, yInF, AFF.one fFld))
      val relTr = AFF.relTrace (tower, elem)
      val relNm = AFF.relNorm (tower, zElt)
      val ktR = #ring (AFF.baseRatFuncCtx fFld)
      val () = check ("Tower Tr_{E/Q(x)}(Tr_{F/E}(a)) = Tr_{F/Q(x)}(a)",
        #equal ktR (AFF.trace (eFld, relTr), AFF.trace (fFld, elem)))
      val () = check ("Tower N_{F/E}(z) = -(x + 1)", AFF.equal (eFld, relNm, negXp1))
      val () = check ("Tower preimage(embed(y)) = SOME y",
        case MathMap.preimageHom (emb, yInF) of
          SOME yBack => AFF.equal (eFld, yBack, AFF.gen eFld)
        | NONE => false)
    in
      ()
    end

  fun testDedekindCtxAndBivariate () =
    let
      (* Build curve directly from bivariate MPoly: y^2 - x^3 - 1 over F_7 *)
      val f7 = FF.init (z 7, 1)
      val f7Ff = FF.finiteFieldCtx f7
      val f7R = #ring (#field f7Ff)
      val sp = {vars = Vector.fromList ["x", "y"]}
      val xM = MP.var f7R (sp, 0)
      val yM = MP.var f7R (sp, 1)
      val curvePoly = MP.sub f7R (MP.sub f7R (MP.pow f7R (yM, 2), MP.pow f7R (xM, 3)), MP.const f7R (sp, FF.one f7))
      val fld = AFF.fromBivariateFiniteField (FFB.default, f7Ff, curvePoly, {xVar = 0, yVar = 1})
      val () = check ("Bivariate y^2=x^3+1/F_7 genus = 1", AFF.genus fld = 1)
      val ordFin = FO.maximalOrderFinite fld
      val dCtx = FO.dedekindCtx ordFin
      val idl1 = (#idealFromGens dCtx) [AFF.baseGen fld, AFF.sub (fld, AFF.gen fld, AFF.one fld)]
      val facs = (#idealFactor dCtx) idl1
      val () = check ("DedekindCtx idealFactor non-empty", not (List.null facs))
      val recomb = List.foldl (fn ((pIdl, e), acc) =>
        (#idealMul dCtx) (acc, FO.idealPow (pIdl, e))) (FO.oneIdeal ordFin) facs
      val () = check ("DedekindCtx idealFactor reconstructs ideal", FO.idealEqual (recomb, idl1))
      (* Infinite order is a semilocal PID: isPrincipal succeeds *)
      val ordInf = FO.maximalOrderInfinite fld
      val dInf = FO.dedekindCtx ordInf
      val diffInf = FO.different ordInf
      val () = check ("DedekindCtx O_oo isPrincipal on different",
        Option.isSome ((#isPrincipal dInf) diffInf))
      (* Ideal lattice identities: (I cap J) <= I, I <= (I + J), (I : J) * J <= I *)
      val idl2 = FO.principalIdeal (ordFin, AFF.baseGen fld)
      val idlInter = FO.idealIntersect (idl1, idl2)
      val idlSum = FO.idealAdd (idl1, idl2)
      val idlCol = FO.idealColon (idl1, idl2)
      val () = check ("FunOrder idealIntersect subset both",
        FO.idealSubset (idlInter, idl1) andalso FO.idealSubset (idlInter, idl2))
      val () = check ("FunOrder idealAdd contains both",
        FO.idealSubset (idl1, idlSum) andalso FO.idealSubset (idl2, idlSum))
      val () = check ("FunOrder (I : J) * J <= I",
        FO.idealSubset (FO.idealMul (idlCol, idl2), idl1))
      val () = check ("FunOrder codifferent^-1 = different",
        FO.idealEqual (FO.idealInv (FO.codifferent ordFin), FO.different ordFin))
    in
      ()
    end

  fun testRationalCoeffAndCustomBase () =
    let
      (* 1. Non-integral rational-function defining polynomial: y^2 - (x^3 + 2)/(x + 1) = 0 over Q
         Substitute w = (x + 1)*y => w^2 = (x + 1)*(x^3 + 2), smooth genus-1 quartic with 2 oo-places! *)
      val qCtx = RC.ratFieldCtx
      val rfZero = RF.make qCtx (Vector.fromList [], qPoly [1])
      val rfOne = RF.make qCtx (qPoly [1], qPoly [1])
      val rfNegFrac = RF.make qCtx (qPoly [~2, 0, 0, ~1], qPoly [1, 1]) (* -(x^3 + 2)/(x + 1) *)
      val defRat = Vector.fromList [rfNegFrac, rfZero, rfOne]
      val fld = AFF.createRat (FFB.default, defRat, {xName = "x", yName = "y"})
      val () = check ("RatCoeff integralScale = x + 1 (deg 1)", PC.degree (AFF.integralScale fld) = 1)
      val () = check ("RatCoeff genus = 1", AFF.genus fld = 1)
      val () = check ("RatCoeff exactConstantDegree = 1", AFF.exactConstantDegree fld = 1)
      val infPls = PL.infinitePlaces fld
      val () = check ("RatCoeff 2 infinite places", List.length infPls = 2)
      val kDiv = DV.canonicalDivisor fld
      val () = check ("RatCoeff deg(K_F) = 0", DV.degree kDiv = 0)
      val x = AFF.baseGen fld
      val y = AFF.gen fld
      val () = check ("RatCoeff deg(div(y)) = 0", DV.degree (DV.principalDivisor (fld, y)) = 0)
      (* Residue theorem on w = dx / (x * y) *)
      val w = DV.differential (fld, AFF.inv (fld, AFF.mul (fld, x, y)))
      val () = checkResidueTheorem ("RatCoeff Residue Theorem dx/(x*y)", fld, w, infPls)

      (* 2. Custom base field K = Q(sqrt(2)) via AlgFunField.createWithFactor + Trager extension factoring *)
      val minSqrt2 = RatPoly.fromCoeffs (qPoly [~2, 0, 1]) (* s^2 - 2 *)
      val kCtx = PC.algExtFieldCtx qCtx (qPoly [~2, 0, 1], "s")
      val kR = #ring kCtx
      val s = qPoly [0, 1] (* sqrt(2) in Q(sqrt(2)) *)
      val kZero = #zero kR
      val kOne = #one kR
      fun factorK p = PolyFactor.factorAlgExtQ (minSqrt2, p)
      fun kRF cs = RF.make kCtx (PC.normalize kR (Vector.fromList cs), Vector.fromList [kOne])
      (* Elliptic curve y^2 = x^3 + sqrt(2)*x + 1 over Q(sqrt(2)) *)
      val defK = Vector.fromList [kRF [#neg kR kOne, #neg kR s, kZero, #neg kR kOne],
                                  RF.make kCtx (Vector.fromList [], Vector.fromList [kOne]),
                                  kRF [kOne]]
      val fldK = AFF.createWithFactor (FFB.default, kCtx, factorK, defK, {xName = "x", yName = "y"})
      val () = check ("Custom Q(sqrt(2)) elliptic genus = 1", AFF.genus fldK = 1)
      val () = check ("Custom Q(sqrt(2)) elliptic exactConstantDegree = 1", AFF.exactConstantDegree fldK = 1)
      val () = check ("Custom Q(sqrt(2)) elliptic deg(K_F) = 0", DV.degree (DV.canonicalDivisor fldK) = 0)
      (* Places above x^2 + 1 (irreducible over Q(sqrt(2))) exercise Trager over deg-4 field! *)
      val x2P1K = PC.normalize kR (Vector.fromList [kOne, kZero, kOne])
      val plsK = PL.placesAbove (fldK, x2P1K)
      val efK = List.foldl (fn (p, a) => a + PL.ramificationIndex p * PL.inertiaDegree p) 0 plsK
      val () = check ("Custom Q(sqrt(2)) sum e*f = 2 above x^2+1", efK = 2)
      val wK = DV.differential (fldK, AFF.divF (fldK, AFF.baseGen fldK, AFF.fromBasePoly (fldK, x2P1K)))
      val () = checkResidueTheorem ("Custom Q(sqrt(2)) Residue Theorem x*dx/(x^2+1)", fldK, wK, plsK)
    in
      ()
    end

  fun testInseparableErrorsAndDivisorLaws () =
    let
      (* 1. Reducible polynomial rejected *)
      val () = expectMathError ("AlgFunField reducible over Q raises NotIrreducible", MathError.NotIrreducible,
        fn () => AFF.createRatPoly (FFB.default, Vector.fromList [qPoly [0, 0, ~1], Vector.fromList [], qPoly [1]], {xName = "x", yName = "y"}))
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val () = expectMathError ("AlgFunField reducible over F_5 raises NotIrreducible", MathError.NotIrreducible,
        fn () => AFF.createFiniteFieldPoly (FFB.default, f5Ff, Vector.fromList [ffPoly f5 [4], Vector.fromList [], ffPoly f5 [1]], {xName = "x", yName = "y"}))

      (* 2. Inseparable extension y^2 - x = 0 over F_2(x) *)
      val f2 = FF.init (z 2, 1)
      val f2Ff = FF.finiteFieldCtx f2
      val defInsep = Vector.fromList [ffPoly f2 [0, 1], Vector.fromList [], ffPoly f2 [1]]
      val fldInsep = AFF.createFiniteFieldPoly (FFB.default, f2Ff, defInsep, {xName = "x", yName = "y"})
      val () = check ("Inseparable y^2=x/F_2 isSeparable = false", not (AFF.isSeparable fldInsep))
      val y2 = AFF.mul (fldInsep, AFF.gen fldInsep, AFF.gen fldInsep)
      val () = check ("Inseparable y^2 = x arithmetic exact", AFF.equal (fldInsep, y2, AFF.baseGen fldInsep))
      val () = expectMathError ("Inseparable genus raises Unsupported", MathError.Unsupported,
        fn () => AFF.genus fldInsep)
      val () = expectMathError ("Inseparable derivBase raises Unsupported", MathError.Unsupported,
        fn () => AFF.derivBase (fldInsep, AFF.gen fldInsep))

      (* 3. Divisor algebra & Places error paths on y^2 = x^3 + x + 1 over F_5 *)
      val defE = Vector.fromList [ffPoly f5 [4, 4, 0, 4], Vector.fromList [], ffPoly f5 [1]]
      val fld = AFF.createFiniteFieldPoly (FFB.default, f5Ff, defE, {xName = "x", yName = "y"})
      val pInf = hd (PL.infinitePlaces fld)
      val dX = DV.principalDivisor (fld, AFF.baseGen fld)
      val dY = DV.principalDivisor (fld, AFF.gen fld)
      val () = check ("Divisor d = effectivePart - polePart",
        DV.equal (dX, DV.sub (DV.effectivePart dX, DV.polePart dX)))
      val () = check ("Divisor d = finitePart + infinitePart",
        DV.equal (dY, DV.add (DV.finitePart dY, DV.infinitePart dY)))
      val () = check ("Divisor gcd + lcm = d1 + d2",
        DV.equal (DV.add (DV.gcd (dX, dY), DV.lcm (dX, dY)), DV.add (dX, dY)))
      val () = check ("Divisor gcd <= d1 and d1 <= lcm",
        DV.leq (DV.gcd (dX, dY), dX) andalso DV.leq (dX, DV.lcm (dX, dY)))
      val () = check ("Places.evaluateOpt at pole is NONE",
        not (Option.isSome (PL.evaluateOpt (pInf, AFF.baseGen fld))))
      val () = expectMathError ("Places.evaluate at pole raises DivByZero", MathError.DivByZero,
        fn () => PL.evaluate (pInf, AFF.baseGen fld))
      val () = expectMathError ("Places.valuation 0 raises DivByZero", MathError.DivByZero,
        fn () => PL.valuation (pInf, AFF.zero fld))
    in
      ()
    end

  val tests =
    Test.describe "math/funfield/core"
      [Test.it "budget" testBudget,
       Test.it "rat-fun-field-univariate" testRatFunFieldUni,
       Test.it "rat-fun-field-multivariate" testRatFunFieldMulti,
       Test.it "elliptic-f5" testEllipticF5,
       Test.it "elliptic-q" testEllipticQ,
       Test.it "hermitian-curves" testHermitianCurves,
       Test.it "singular-orders-and-constants" testSingularOrdersAndConstants,
       Test.it "tower-extension" testTowerExtension,
       Test.it "dedekind-ctx-and-bivariate" testDedekindCtxAndBivariate,
       Test.it "rational-coeff-and-custom-base" testRationalCoeffAndCustomBase,
       Test.it "inseparable-errors-and-divisor-laws" testInseparableErrorsAndDivisorLaws]
end

structure FunFieldCoreTestMain =
  Main (struct val name = "math/funfield/core" val tests = FunFieldCoreTest.tests end)
val () = FunFieldCoreTestMain.main ()
