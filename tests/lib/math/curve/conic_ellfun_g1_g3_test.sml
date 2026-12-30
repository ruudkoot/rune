(* libraries: test/unit rational math/algebra math/poly math/linalg math/group math/nf math/funfield math/curve *)
(* Pillar 7 acceptance tests for Conic (H130), EllFun (H134), Genus1Model (H135), and PlaneQuartic (H136). *)

structure ConicEllFunG1G3Test =
struct
  structure R = Rational
  structure FF = FiniteField

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)
  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun matFromInts (ctx : 'a RingCtx.field_ctx, rows : int list list) : 'a MatCtx.mat =
    let val fromI = #fromInt (#ring ctx) in
      Vector.fromList (List.map (fn row =>
        Vector.fromList (List.map (fn k => fromI (z k)) row)) rows)
    end

  fun ratPolyFromInts (cs : int list) : R.t PolyCtx.poly =
    PolyCtx.normalize (#ring ratCtx) (Vector.fromList (List.map R.fromInt cs))

  fun ffPolyFromInts (ff : FF.field, cs : int list) : FF.elt PolyCtx.poly =
    PolyCtx.normalize (#ring (FF.fieldCtx ff)) (Vector.fromList (List.map (fn k => FF.ofInt (ff, z k)) cs))

  (* ====================================================================== *)
  (* 1. Conic (H130) Tests                                                  *)
  (* ====================================================================== *)

  fun testConicQ () =
    let
      (* x^2 + y^2 - 3*z^2 = 0: locally obstructed at 2 and 3 *)
      val c3 = Conic.fromDiagonal (R.zero, R.one, R.one, R.fromInt ~3)
      val bp3 = Conic.badPrimesQ c3
      (* x^2 + y^2 + z^2 = 0: Hamilton quaternions, obstructed at 2 and infinity *)
      val cHam = Conic.fromDiagonal (R.zero, R.one, R.one, R.one)
      val bpHam = Conic.badPrimesQ cHam
      (* x^2 + y^2 - 5*z^2 = 0: isotropic over Q *)
      val c5 = Conic.fromDiagonal (R.zero, R.one, R.one, R.fromInt ~5)
      val pt5Opt = Conic.rationalPointQ c5
      val pt5 = valOf pt5Opt
      val par5 = Conic.parametrization ratCtx (c5, pt5)
      val qa5 = Conic.quaternionAlgebra ratCtx c5
      (* Non-diagonal smooth conic: 2*x^2 + 3*y^2 - 7*z^2 + x*y - 5*x*z + 2*y*z = 0
         Check point: try x^2 + 2*x*y - 3*y^2 + x*z + 5*y*z - 6*z^2 = 0 (contains (1, 1, 1) since 1+2-3+1+5-6=0!) *)
      val cGen = Conic.make (R.one, R.fromInt ~3, R.fromInt ~6, R.fromInt 2, R.one, R.fromInt 5)
      val ptGenOpt = Conic.rationalPointQ cGen
      val ptGen = valOf ptGenOpt
      val parGen = Conic.parametrization ratCtx (cGen, ptGen)
      val legGen = Conic.legendreModel ratCtx cGen

      fun checkParamRoundTrip (cn, par, pairs) =
        List.all (fn (s, t) =>
          let
            val p = Conic.applyParam ratCtx (par, (s, t))
            val (s', t') = Conic.invertParam ratCtx (par, p)
            val pBack = Conic.applyParam ratCtx (par, (s', t'))
          in
            Conic.isOnConic ratCtx (cn, p) andalso
            R.* (s, t') = R.* (t, s') andalso
            Conic.pointsEqual ratCtx (p, pBack)
          end) pairs
      val testParams = [(R.one, R.zero), (R.zero, R.one), (R.one, R.one), (R.fromInt 3, R.fromInt ~2), #baseParam par5]
    in
      Expect.that ("x^2+y^2-3z^2 nonsingular", Conic.isNonsingular ratCtx c3);
      Expect.that ("x^2+y^2-3z^2 hasRationalPointQ = false", not (Conic.hasRationalPointQ c3));
      Expect.that ("x^2+y^2-3z^2 badPrimesQ = ([2,3], false)",
        #finitePrimes bp3 = [z 2, z 3] andalso not (#atInfinity bp3));
      Expect.that ("x^2+y^2-3z^2 rationalPointQ = NONE", not (Option.isSome (Conic.rationalPointQ c3)));

      Expect.that ("x^2+y^2+z^2 badPrimesQ = ([2], true)",
        #finitePrimes bpHam = [z 2] andalso #atInfinity bpHam);
      Expect.that ("x^2+y^2+z^2 hasRationalPointQ = false", not (Conic.hasRationalPointQ cHam));

      Expect.that ("x^2+y^2-5z^2 hasRationalPointQ = true", Conic.hasRationalPointQ c5);
      Expect.that ("x^2+y^2-5z^2 point on conic", Conic.isOnConic ratCtx (c5, pt5));
      Expect.that ("x^2+y^2-5z^2 quaternionAlgebra = (5, 5)",
        #a qa5 = R.fromInt 5 andalso #b qa5 = R.fromInt 5);
      Expect.that ("x^2+y^2-5z^2 parametrization roundtrip incl. baseParam",
        checkParamRoundTrip (c5, par5, testParams));

      Expect.that ("non-diagonal conic Legendre pullback diagonal",
        let
          val pulled = Conic.transform ratCtx (cGen, #toConic legGen)
        in
          R.isZero (#d pulled) andalso R.isZero (#e pulled) andalso R.isZero (#f pulled) andalso
          #a pulled = #a legGen andalso #b pulled = #b legGen andalso #c pulled = #c legGen
        end);
      Expect.that ("non-diagonal conic point on conic", Conic.isOnConic ratCtx (cGen, ptGen));
      Expect.that ("non-diagonal conic parametrization roundtrip",
        checkParamRoundTrip (cGen, parGen, [(R.one, R.zero), (R.fromInt 2, R.fromInt 3), #baseParam parGen]))
    end

  fun testConicFfNfFun () =
    let
      (* 1. Characteristic 2 finite field F_4 *)
      val f4 = FF.init (z 2, 2)
      val f4Ctx = FF.fieldCtx f4
      val w4 = FF.gen f4
      val one4 = FF.one f4
      val cF4 = Conic.make (one4, w4, one4, one4, w4, one4)
      val ptF4 = Conic.rationalPointFf (f4, cF4)
      val parF4 = Conic.parametrization f4Ctx (cF4, ptF4)
      val pCheckF4 = Conic.applyParam f4Ctx (parF4, (one4, w4))
      val (s4', t4') = Conic.invertParam f4Ctx (parF4, pCheckF4)

      (* 2. Odd prime-power finite field F_25 *)
      val f25 = FF.init (z 5, 2)
      val f25Ctx = FF.fieldCtx f25
      val g25 = FF.gen f25
      val cF25 = Conic.make (FF.one f25, g25, FF.ofInt (f25, z 3), FF.ofInt (f25, z 2), FF.one f25, g25)
      val ptF25 = Conic.rationalPointFf (f25, cF25)

      (* 3. Function field F_5(t) *)
      val f5 = FF.init (z 5, 1)
      val f5t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f5, "t")
      val f5tCtx = RatFunField.uniFieldCtx f5t
      fun f5Poly cs = RatFunField.uniFromPoly (f5t, ffPolyFromInts (f5, cs))
      val z5t = RatFunField.uniZero f5t
      (* Anisotropic over F_5(t): x^2 - 2*y^2 - t*z^2 = 0 (2 is non-square in F_5) *)
      val cFunNo = Conic.fromDiagonal (z5t, f5Poly [1], f5Poly [3], f5Poly [0, 4])
      (* Isotropic over F_5(t): x^2 - 2*y^2 - (t^2 - 2)*z^2 = 0 (deg 2, non-trivial!) *)
      val cFunYes = Conic.fromDiagonal (z5t, f5Poly [1], f5Poly [3], f5Poly [2, 0, 4])
      val ptFunOpt = Conic.rationalPointFunFf (f5, f5t, cFunYes)
      val ptFun = valOf ptFunOpt
      val parFun = Conic.parametrization f5tCtx (cFunYes, ptFun)
      val pFunParam = Conic.applyParam f5tCtx (parFun, (f5Poly [1], f5Poly [0, 1]))

      (* 4. Function field Q(t): (t + 1)*x^2 + (t + 2)*y^2 - (2*t + 3)*z^2 = 0 *)
      val qt = RatFunField.createUniRat "t"
      val qtCtx = RatFunField.uniFieldCtx qt
      fun qPoly cs = RatFunField.uniFromPoly (qt, ratPolyFromInts cs)
      val cQt = Conic.fromDiagonal (RatFunField.uniZero qt, qPoly [1, 1], qPoly [2, 1], qPoly [~3, ~2])
      val ptQtOpt = Conic.rationalPointFunQ (qt, cQt)

      (* 5. Number field K = Q(sqrt(5)) *)
      val poly5 = IntPoly.fromCoeffs (Vector.fromList [z ~5, z 0, z 1])
      val k5 = Nf.init {poly = poly5, prec = 64, partialMaxOrder = false}
      val k5Ctx = Nf.fieldCtx k5
      val zK = Nf.zero k5
      val oK = Nf.one k5
      val neg3K = Nf.algToBasis (k5, RatPoly.const (R.fromInt ~3))
      val sqrt5K = Nf.algToBasis (k5, RatPoly.x)
      (* x^2 + y^2 - 3*z^2 = 0 IS isotropic over Q(sqrt(5)) even though anisotropic over Q! *)
      val cNfYes = Conic.fromDiagonal (zK, oK, oK, neg3K)
      val ptNfYesOpt = Conic.rationalPointNf (k5, cNfYes)
      (* x^2 + y^2 + sqrt(5)*z^2 = 0 is anisotropic at the positive real embedding of Q(sqrt(5))! *)
      val cNfNo = Conic.fromDiagonal (zK, oK, oK, sqrt5K)
    in
      Expect.that ("F_4 (char 2) conic nonsingular", Conic.isNonsingular f4Ctx cF4);
      Expect.that ("F_4 (char 2) conic point lies on conic", Conic.isOnConic f4Ctx (cF4, ptF4));
      Expect.that ("F_4 (char 2) parametrization & inverse exact",
        Conic.isOnConic f4Ctx (cF4, pCheckF4) andalso
        FF.mul (f4, one4, t4') = FF.mul (f4, w4, s4'));
      Expect.that ("F_25 conic point lies on conic", Conic.isOnConic f25Ctx (cF25, ptF25));

      Expect.that ("F_5(t) x^2 - 2y^2 - t*z^2 hasRationalPointFunFf = false",
        not (Conic.hasRationalPointFunFf (f5, f5t, cFunNo)));
      Expect.that ("F_5(t) x^2 - 2y^2 - t*z^2 rationalPointFunFf = NONE",
        not (Option.isSome (Conic.rationalPointFunFf (f5, f5t, cFunNo))));
      Expect.that ("F_5(t) x^2 - 2y^2 - (t^2-2)*z^2 hasRationalPointFunFf = true",
        Conic.hasRationalPointFunFf (f5, f5t, cFunYes));
      Expect.that ("F_5(t) conic point lies on conic", Conic.isOnConic f5tCtx (cFunYes, ptFun));
      Expect.that ("F_5(t) parametrization point lies on conic", Conic.isOnConic f5tCtx (cFunYes, pFunParam));

      Expect.that ("Q(t) conic point found and on conic",
        case ptQtOpt of SOME pt => Conic.isOnConic qtCtx (cQt, pt) | NONE => false);

      Expect.that ("Q(sqrt(5)) x^2 + y^2 - 3*z^2 hasRationalPointNf = true",
        Conic.hasRationalPointNf (k5, cNfYes));
      Expect.that ("Q(sqrt(5)) x^2 + y^2 - 3*z^2 rationalPointNf on conic",
        case ptNfYesOpt of SOME pt => Conic.isOnConic k5Ctx (cNfYes, pt) | NONE => false);
      Expect.that ("Q(sqrt(5)) x^2 + y^2 + sqrt(5)*z^2 hasRationalPointNf = false",
        not (Conic.hasRationalPointNf (k5, cNfNo)));
      Expect.that ("Q(sqrt(5)) anisotropic conic has 1 bad real place",
        List.length (#realPlaces (Conic.badPrimesNf (k5, cNfNo))) = 1)
    end

  (* ====================================================================== *)
  (* 2. EllFun (H134) Tests                                                 *)
  (* ====================================================================== *)

  fun testEllFunLegendre () =
    let
      (* Legendre family E: y^2 = x*(x - 1)*(x - t) = x^3 - (t + 1)*x^2 + t*x over Q(t) and F_5(t) *)
      val qt = RatFunField.createUniRat "t"
      fun qP cs = RatFunField.uniFromPoly (qt, ratPolyFromInts cs)
      val zQ = RatFunField.uniZero qt
      val wLegQ : R.t RatFunField.uni_elt Ell.weierstrass =
        {a1 = zQ, a2 = qP [~1, ~1], a3 = zQ, a4 = qP [0, 1], a6 = zQ}
      val eLegQ = EllFun.initQ (qt, wLegQ)
      val pl0Q = EllFun.FinitePlace (ratPolyFromInts [0, 1])
      val pl1Q = EllFun.FinitePlace (ratPolyFromInts [~1, 1])
      val loc0Q = EllFun.localInformation (eLegQ, pl0Q)
      val loc1Q = EllFun.localInformation (eLegQ, pl1Q)
      val locInfQ = EllFun.localInformation (eLegQ, EllFun.InfPlace)
      val condQ = EllFun.conductor eLegQ
      val torsQ = EllFun.torsionSubgroup eLegQ
      val selQ = EllFun.twoSelmerRank eLegQ

      (* Same Legendre family over F_5(t) *)
      val f5 = FF.init (z 5, 1)
      val f5t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f5, "t")
      fun fP cs = RatFunField.uniFromPoly (f5t, ffPolyFromInts (f5, cs))
      val z5 = RatFunField.uniZero f5t
      val wLeg5 : FF.elt RatFunField.uni_elt Ell.weierstrass =
        {a1 = z5, a2 = fP [4, 4], a3 = z5, a4 = fP [0, 1], a6 = z5}
      val eLeg5 = EllFun.initFf (f5, f5t, wLeg5)
      val pl0_5 = EllFun.FinitePlace (ffPolyFromInts (f5, [0, 1]))
      val pl1_5 = EllFun.FinitePlace (ffPolyFromInts (f5, [4, 1]))
      val tors5 = EllFun.torsionSubgroup eLeg5
      val sel5 = EllFun.twoSelmerRank eLeg5
      val lfLeg5 = EllFun.lFunction eLeg5
    in
      Expect.that ("Legendre/Q(t) not isotrivial", not (EllFun.isIsotrivial eLegQ));
      Expect.that ("Legendre/Q(t) not constant", not (EllFun.isConstant eLegQ));
      Expect.eq Int.toString ("Legendre/Q(t) 3 bad places", 3, fn () => List.length (EllFun.badPlaces eLegQ));
      Expect.eq (fn s => s) ("Legendre/Q(t) Kodaira at 0 = I2", "I2", fn () => EllFun.kodairaToString (#kodairaSymbol loc0Q));
      Expect.eq (fn s => s) ("Legendre/Q(t) Kodaira at 1 = I2", "I2", fn () => EllFun.kodairaToString (#kodairaSymbol loc1Q));
      Expect.eq (fn s => s) ("Legendre/Q(t) Kodaira at oo = I2*", "I2*", fn () => EllFun.kodairaToString (#kodairaSymbol locInfQ));
      Expect.eq Int.toString ("Legendre/Q(t) conductor degree = 4 (f0=1, f1=1, foo=2)", 4, fn () => #degree condQ);
      Expect.eq Int.toString ("Legendre/Q(t) chi(S) = 1", 1, fn () => EllFun.geometricEulerChar eLegQ);
      Expect.eq Int.toString ("Legendre/Q(t) tamagawa at oo = 4", 4, fn () => #tamagawa locInfQ);
      Expect.that ("Legendre/Q(t) torsion = Z/2 x Z/2",
        AbelianGroup.invariants (#group torsQ) = [z 2, z 2] andalso List.length (#points torsQ) = 4);
      Expect.that ("Legendre/Q(t) torsion points have exact height 0",
        List.all (fn pt => EllFun.height (eLegQ, pt) = R.zero) (#points torsQ));
      Expect.eq Int.toString ("Legendre/Q(t) rankUpperBound = 0", 0, fn () => #rankUpperBound selQ);

      Expect.eq (fn s => s) ("Legendre/F_5(t) Kodaira at 0 = I2", "I2", fn () => EllFun.kodairaToString (EllFun.kodairaSymbol (eLeg5, pl0_5)));
      Expect.eq (fn s => s) ("Legendre/F_5(t) Kodaira at 1 = I2", "I2", fn () => EllFun.kodairaToString (EllFun.kodairaSymbol (eLeg5, pl1_5)));
      Expect.eq (fn s => s) ("Legendre/F_5(t) Kodaira at oo = I2*", "I2*", fn () => EllFun.kodairaToString (EllFun.kodairaSymbol (eLeg5, EllFun.InfPlace)));
      Expect.that ("Legendre/F_5(t) torsion = Z/2 x Z/2", AbelianGroup.invariants (#group tors5) = [z 2, z 2]);
      Expect.that ("Legendre/F_5(t) 2-isogeny descent used & rankUpperBound = 0",
        #usedTwoIsogeny sel5 andalso #rankUpperBound sel5 = 0);
      Expect.that ("Legendre/F_5(t) L-function = 1",
        #poly lfLeg5 = IntPoly.one andalso #analyticRank lfLeg5 = 0 andalso #functionalEqOk lfLeg5)
    end

  fun testEllFunRank1LFunctionAndChar2 () =
    let
      (* Rank-1 rational elliptic surface: E: y^2 = x^3 + t*x + t^2 with P = (0, t) *)
      val qt = RatFunField.createUniRat "t"
      fun qP cs = RatFunField.uniFromPoly (qt, ratPolyFromInts cs)
      val zQ = RatFunField.uniZero qt
      val eQ = EllFun.initQ (qt, {a1 = zQ, a2 = zQ, a3 = zQ, a4 = qP [0, 1], a6 = qP [0, 0, 1]})
      val ptP = Ell.Affine (zQ, qP [0, 1])
      val pt2P = EllFun.mul (eQ, ptP, z 2)
      val pt3P = EllFun.mul (eQ, ptP, z 3)
      val hP = EllFun.height (eQ, ptP)
      val h2P = EllFun.height (eQ, pt2P)
      val h3P = EllFun.height (eQ, pt3P)
      val pair12 = EllFun.heightPairing (eQ, ptP, pt2P)

      (* Same curve over F_5(t): L(E/F_5(t), T) = 1 - 5*T! *)
      val f5 = FF.init (z 5, 1)
      val f5t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f5, "t")
      fun fP cs = RatFunField.uniFromPoly (f5t, ffPolyFromInts (f5, cs))
      val z5 = RatFunField.uniZero f5t
      val e5 = EllFun.initFf (f5, f5t, {a1 = z5, a2 = z5, a3 = z5, a4 = fP [0, 1], a6 = fP [0, 0, 1]})
      val ptP5 = Ell.Affine (z5, fP [0, 1])
      val lf5 = EllFun.lFunction e5
      val expL5 = IntPoly.fromCoeffs (Vector.fromList [z 1, z ~5])

      (* Higher degree L-function over F_3(t): y^2 = x^3 + t*x^2 + (t + 1) (char 3!) *)
      val f3 = FF.init (z 3, 1)
      val f3t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f3, "t")
      fun f3P cs = RatFunField.uniFromPoly (f3t, ffPolyFromInts (f3, cs))
      val z3 = RatFunField.uniZero f3t
      val e3 = EllFun.initFf (f3, f3t, {a1 = z3, a2 = f3P [0, 1], a3 = z3, a4 = z3, a6 = f3P [1, 1]})
      val cond3 = EllFun.conductor e3

      (* Characteristic 2 elliptic curve over F_4(t): y^2 + t*x*y = x^3 + t^3 *)
      val f4 = FF.init (z 2, 2)
      val f4t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f4, "t")
      fun f4P cs = RatFunField.uniFromPoly (f4t, ffPolyFromInts (f4, cs))
      val z4 = RatFunField.uniZero f4t
      val e4 = EllFun.initFf (f4, f4t, {a1 = f4P [0, 1], a2 = z4, a3 = z4, a4 = z4, a6 = f4P [0, 0, 0, 1]})
      val cond4 = EllFun.conductor e4

      (* Curve over F_5(t) with deg L >= 2: y^2 = x^3 + (t^2 + 1)*x + t *)
      val e5Deg = EllFun.initFf (f5, f5t, {a1 = z5, a2 = z5, a3 = z5, a4 = fP [1, 0, 1], a6 = fP [0, 1]})
      val lf5Deg = EllFun.lFunction e5Deg

      (* Elliptic curve over an algebraic function field F = F_5(x)[y]/(y^2 - (x^3 + x + 1)) *)
      val f5Ctx = FF.fieldCtx f5
      val ff5Ctx = FF.finiteFieldCtx f5
      val zeroP5 : FF.elt PolyCtx.poly = Vector.fromList []
      val oneP5 : FF.elt PolyCtx.poly = Vector.fromList [FF.one f5]
      val defPolyAlg : FF.elt PolyCtx.poly PolyCtx.poly =
        Vector.fromList [ffPolyFromInts (f5, [4, 4, 0, 4]), zeroP5, oneP5]
      val algF = AlgFunField.createFiniteFieldPoly (FunFieldBudget.strict16MiB, ff5Ctx, defPolyAlg, {xName = "x", yName = "y"})
      val yGen = AlgFunField.gen algF
      val zAlg = AlgFunField.zero algF
      val oAlg = AlgFunField.one algF
      val eAlg = EllFun.initAlgFun (algF, {a1 = zAlg, a2 = zAlg, a3 = zAlg, a4 = yGen, a6 = oAlg})
      val algCond = EllFun.algConductor eAlg
    in
      Expect.that ("y^2=x^3+tx+t^2: P=(0,t) on curve", EllFun.isOnCurve (eQ, ptP));
      Expect.eq (fn s => s) ("y^2=x^3+tx+t^2: Kodaira at 0 = III", "III",
        fn () => EllFun.kodairaToString (EllFun.kodairaSymbol (eQ, EllFun.FinitePlace (ratPolyFromInts [0, 1]))));
      Expect.eq (fn s => s) ("y^2=x^3+tx+t^2: Kodaira at oo = IV*", "IV*",
        fn () => EllFun.kodairaToString (EllFun.kodairaSymbol (eQ, EllFun.InfPlace)));
      Expect.eq Int.toString ("y^2=x^3+tx+t^2: conductor degree = 5", 5, fn () => #degree (EllFun.conductor eQ));
      Expect.eq Int.toString ("y^2=x^3+tx+t^2: chi(S) = 1", 1, fn () => EllFun.geometricEulerChar eQ);
      Expect.eq R.toString ("y^2=x^3+tx+t^2: exact Shioda height(P) = 1/6", q (1, 6), fn () => hP);
      Expect.eq R.toString ("y^2=x^3+tx+t^2: exact Shioda height([2]P) = 2/3", q (2, 3), fn () => h2P);
      Expect.eq R.toString ("y^2=x^3+tx+t^2: exact Shioda height([3]P) = 3/2", q (3, 2), fn () => h3P);
      Expect.eq R.toString ("y^2=x^3+tx+t^2: exact heightPairing(P, [2]P) = 1/3", q (1, 3), fn () => pair12);

      Expect.eq R.toString ("y^2=x^3+tx+t^2 over F_5(t): height(P) = 1/6", q (1, 6), fn () => EllFun.height (e5, ptP5));
      Expect.that ("y^2=x^3+tx+t^2 over F_5(t): L(E, T) = 1 - 5*T", #poly lf5 = expL5);
      Expect.eq Int.toString ("y^2=x^3+tx+t^2 over F_5(t): analyticRank = 1 (BSD!)", 1, fn () => #analyticRank lf5);
      Expect.eq Int.toString ("y^2=x^3+tx+t^2 over F_5(t): rootNumber = -1", ~1, fn () => #rootNumber lf5);
      Expect.that ("y^2=x^3+tx+t^2 over F_5(t): functionalEqOk = true", #functionalEqOk lf5);

      Expect.that ("char 3 curve conductor degree > 0", #degree cond3 > 0);
      Expect.that ("char 2 curve conductor degree > 0", #degree cond4 > 0);
      Expect.that ("higher-degree L(E/F_5(t), T): degree >= 2 and functionalEqOk",
        #degree lf5Deg >= 2 andalso #functionalEqOk lf5Deg);
      Expect.that ("AlgFunField elliptic curve conductor is effective with degree > 0",
        Divisor.isEffective algCond andalso Divisor.degree algCond > 0)
    end

  (* ====================================================================== *)
  (* 3. Genus1Model (H135) Tests                                            *)
  (* ====================================================================== *)

  fun testGenus1Models () =
    let
      (* Degree 2: y^2 = x^4 - 17*z^4 *)
      val m2_17 = Genus1Model.makeDeg2 (R.one, R.zero, R.zero, R.zero, R.fromInt ~17)
      val ij17 = Genus1Model.invariantsDeg2IJ ratCtx {a = R.one, b = R.zero, c = R.zero, d = R.zero, e = R.fromInt ~17}
      val inv17 = Genus1Model.cInvariantsQ m2_17

      (* Degree 2 from Ell + 2-covering + minimise + reduce *)
      val wEll = {a1 = R.zero, a2 = R.zero, a3 = R.zero, a4 = R.fromInt ~5, a6 = R.fromInt 7}
      val eInvs = Ell.invariantsCtx ratCtx wEll
      val m2Ell = Genus1Model.fromEllipticCurve ratCtx (2, wEll)
      val inv2Ell = Genus1Model.cInvariantsQ m2Ell
      (* Point on y^2 = x^3 - 5*x + 7: x = 1 => y^2 = 3 (no); try y^2 = x^3 + 1 at (2, 3, 1)! *)
      val w1 = {a1 = R.zero, a2 = R.zero, a3 = R.zero, a4 = R.zero, a6 = R.one}
      val m2_1 = Genus1Model.fromEllipticCurve ratCtx (2, w1)
      val jac2_1 = Genus1Model.jacobian ratCtx m2_1
      val cov2Pt = Genus1Model.nCovering ratCtx (m2_1, Vector.fromList [R.fromInt 2, R.fromInt 3, R.one])
      (* Non-minimal degree-2: scale x -> 5*x and multiply by 25? Just scale by 9 (= 3^2) *)
      val m2NonMin = Genus1Model.makeDeg2 (R.fromInt 9, R.zero, R.zero, R.zero, R.fromInt (9 * ~17))
      val min2Res = Genus1Model.minimise m2NonMin
      (* Scramble by SL_2(Z) matrix [[5, 8], [3, 5]] *)
      val uSL2 = matFromInts (ratCtx, [[5, 8], [3, 5]])
      val m2Scr = Genus1Model.applyTransform ratCtx ({u = uSL2, g = NONE, scale = R.one}, m2_17)
      val red2Res = Genus1Model.reduce m2Scr

      (* Degree 3: Selmer's famous cubic 3*x^3 + 4*y^3 + 5*z^3 = 0 *)
      val m3Selmer = Genus1Model.makeDeg3 {
        a = R.fromInt 3, b = R.fromInt 4, c = R.fromInt 5,
        a2 = R.zero, a3 = R.zero, b1 = R.zero, b3 = R.zero, c1 = R.zero, c2 = R.zero, m = R.zero}
      val invSelmer = Genus1Model.cInvariantsQ m3Selmer
      val jacSelmer = Genus1Model.jacobianQ m3Selmer
      val refSelmer = Ell.initQ {model = {a1 = R.zero, a2 = R.zero, a3 = R.zero, a4 = R.zero, a6 = R.fromInt (~432 * 3600)}, prec = 64}
      (* Degree 3 from Ell + 3-covering + SL_3(Z) scramble + reduce *)
      val m3Ell = Genus1Model.fromEllipticCurve ratCtx (3, wEll)
      val inv3Ell = Genus1Model.cInvariantsQ m3Ell
      val m3_1 = Genus1Model.fromEllipticCurve ratCtx (3, w1)
      val jac3_1 = Genus1Model.jacobian ratCtx m3_1
      val cov3Pt = Genus1Model.nCovering ratCtx (m3_1, Vector.fromList [R.fromInt 2, R.fromInt 3, R.one])
      val uSL3Exact = matFromInts (ratCtx, [[1, 2, 1], [0, 1, 2], [0, 0, 1]]) (* upper triangular, det = 1! *)
      val m3Scr = Genus1Model.applyTransform ratCtx ({u = uSL3Exact, g = NONE, scale = R.one}, m3Selmer)
      val red3Res = Genus1Model.reduce m3Scr
      fun maxAbsCoeff (m : R.t Genus1Model.model) : R.t =
        let
          fun maxList xs = List.foldl (fn (x, acc) => let val ax = R.abs x in if R.> (ax, acc) then ax else acc end) R.zero xs
        in
          case m of
            Genus1Model.Deg2 {a, b, c, d, e} => maxList [a, b, c, d, e]
          | Genus1Model.Deg3 {a, b, c, a2, a3, b1, b3, c1, c2, m = mv} => maxList [a, b, c, a2, a3, b1, b3, c1, c2, mv]
          | _ => R.zero
        end

      (* Degree 4: fromEllipticCurve + SL_4 x SL_2 invariance + 4-covering + reduce *)
      val m4Ell = Genus1Model.fromEllipticCurve ratCtx (4, wEll)
      val inv4Ell = Genus1Model.cInvariantsQ m4Ell
      val uSL4 = matFromInts (ratCtx, [[1, 1, 0, 2], [0, 1, 1, 0], [0, 0, 1, 1], [0, 0, 0, 1]])
      val gSL2 = matFromInts (ratCtx, [[2, 1], [1, 1]])
      val m4Scr = Genus1Model.applyTransform ratCtx ({u = uSL4, g = SOME gSL2, scale = R.one}, m4Ell)
      val inv4Scr = Genus1Model.cInvariantsQ m4Scr
      val red4Res = Genus1Model.reduce m4Scr
      val m4_1 = Genus1Model.fromEllipticCurve ratCtx (4, w1)
      val jac4_1 = Genus1Model.jacobian ratCtx m4_1
      (* Point (1, x, y, x^2) = (1, 2, 3, 4) on y^2 = x^3 + 1 *)
      val cov4Pt = Genus1Model.nCovering ratCtx (m4_1, Vector.fromList [R.one, R.fromInt 2, R.fromInt 3, R.fromInt 4])

      (* Degree 5: fromEllipticCurve + Pfaffians + SL_5 x SL_5 invariance + reduce *)
      val m5Ell = Genus1Model.fromEllipticCurve ratCtx (5, wEll)
      val inv5Ell = Genus1Model.cInvariantsQ m5Ell
      val uSL5 = matFromInts (ratCtx, [[1, 1, 0, 0, 1], [0, 1, 1, 0, 0], [0, 0, 1, 1, 0], [0, 0, 0, 1, 1], [0, 0, 0, 0, 1]])
      val gSL5 = matFromInts (ratCtx, [[1, 0, 1, 0, 0], [0, 1, 0, 1, 0], [0, 0, 1, 0, 1], [0, 0, 0, 1, 0], [0, 0, 0, 0, 1]])
      val m5Scr = Genus1Model.applyTransform ratCtx ({u = uSL5, g = SOME gSL5, scale = R.one}, m5Ell)
      val inv5Scr = Genus1Model.cInvariantsQ m5Scr
      val red5Res = Genus1Model.reduce m5Scr
    in
      Expect.eq R.toString ("Deg2 y^2=x^4-17: I = -204", R.fromInt ~204, fn () => #i ij17);
      Expect.eq R.toString ("Deg2 y^2=x^4-17: J = 0", R.zero, fn () => #j ij17);
      Expect.eq R.toString ("Deg2 y^2=x^4-17: c4 = -3264", R.fromInt ~3264, fn () => #c4 inv17);
      Expect.that ("Deg2 fromEllipticCurve matches Ell invariants",
        #c4 inv2Ell = #c4 eInvs andalso #c6 inv2Ell = #c6 eInvs andalso #disc inv2Ell = #disc eInvs);
      Expect.that ("Deg2 2-covering image lies on Jacobian E",
        Ell.isOnCurveCtx ratCtx (jac2_1, cov2Pt));
      Expect.that ("Deg2 minimise reduces |Delta| while preserving j",
        R.< (R.abs (#disc (#invariants min2Res)), R.abs (#disc (Genus1Model.cInvariantsQ m2NonMin))) andalso
        #j (#invariants min2Res) = #j inv17);
      Expect.that ("Deg2 reduce preserves exact (c4, c6, Delta) and shrinks scrambled coeffs",
        #c4 (#invariants red2Res) = #c4 inv17 andalso #c6 (#invariants red2Res) = #c6 inv17 andalso
        #disc (#invariants red2Res) = #disc inv17 andalso
        R.< (maxAbsCoeff (#model red2Res), maxAbsCoeff m2Scr));

      Expect.eq R.toString ("Deg3 Selmer 3x^3+4y^3+5z^3: c4 = 0", R.zero, fn () => #c4 invSelmer);
      Expect.eq R.toString ("Deg3 Selmer 3x^3+4y^3+5z^3: c6 = 5832*60^2", R.fromInt (5832 * 3600), fn () => #c6 invSelmer);
      Expect.that ("Deg3 Selmer Jacobian Q-isomorphic to y^2 = x^3 - 432*60^2",
        Option.isSome (Ell.isIsomQ (jacSelmer, refSelmer)));
      Expect.that ("Deg3 fromEllipticCurve matches Ell invariants",
        #c4 inv3Ell = #c4 eInvs andalso #c6 inv3Ell = #c6 eInvs andalso #disc inv3Ell = #disc eInvs);
      Expect.that ("Deg3 3-covering of (2,3,1) on y^2=x^3+1 lands on (-36, 0) on Jacobian",
        Ell.isOnCurveCtx ratCtx (jac3_1, cov3Pt) andalso
        (case cov3Pt of Ell.Affine (xE, yE) => xE = R.fromInt ~36 andalso R.isZero yE | _ => false));
      Expect.that ("Deg3 reduce preserves Selmer invariants and shrinks scrambled coeffs",
        #c4 (#invariants red3Res) = #c4 invSelmer andalso #c6 (#invariants red3Res) = #c6 invSelmer andalso
        R.< (maxAbsCoeff (#model red3Res), maxAbsCoeff m3Scr));

      Expect.that ("Deg4 fromEllipticCurve matches Ell invariants",
        #c4 inv4Ell = #c4 eInvs andalso #c6 inv4Ell = #c6 eInvs andalso #disc inv4Ell = #disc eInvs);
      Expect.that ("Deg4 SL_4 x SL_2 invariance exact",
        #c4 inv4Scr = #c4 inv4Ell andalso #c6 inv4Scr = #c6 inv4Ell andalso #disc inv4Scr = #disc inv4Ell);
      Expect.that ("Deg4 4-covering image lies on Jacobian E",
        Ell.isOnCurveCtx ratCtx (jac4_1, cov4Pt));
      Expect.that ("Deg4 reduce preserves invariants",
        #c4 (#invariants red4Res) = #c4 inv4Ell andalso #c6 (#invariants red4Res) = #c6 inv4Ell);

      Expect.that ("Deg5 fromEllipticCurve matches Ell invariants",
        #c4 inv5Ell = #c4 eInvs andalso #c6 inv5Ell = #c6 eInvs andalso #disc inv5Ell = #disc eInvs);
      Expect.that ("Deg5 SL_5 x SL_5 invariance exact",
        #c4 inv5Scr = #c4 inv5Ell andalso #c6 inv5Scr = #c6 inv5Ell andalso #disc inv5Scr = #disc inv5Ell);
      Expect.that ("Deg5 reduce preserves invariants",
        #c4 (#invariants red5Res) = #c4 inv5Ell andalso #c6 (#invariants red5Res) = #c6 inv5Ell)
    end

  (* ====================================================================== *)
  (* 4. PlaneQuartic (H136) Tests                                           *)
  (* ====================================================================== *)

  fun testPlaneQuarticDixmierOhno () =
    let
      (* Generic smooth plane quartic with all 13 Dixmier-Ohno invariants nonzero *)
      val qGen = PlaneQuartic.fromTerms ratCtx [
        ((4, 0, 0), R.one), ((0, 4, 0), R.one), ((0, 0, 4), R.one),
        ((2, 2, 0), R.fromInt 2), ((0, 2, 2), R.fromInt 3), ((2, 0, 2), R.fromInt ~1),
        ((3, 1, 0), R.one), ((1, 2, 1), R.fromInt 2), ((1, 0, 3), R.fromInt ~2)]
      val doGen = PlaneQuartic.dixmierOhnoInvariantsQ qGen
      val doList = PlaneQuartic.dixmierOhnoToList doGen
      (* Unimodular SL_3(Z) transform (det = 1) *)
      val gSL = matFromInts (ratCtx, [[1, 2, ~1], [0, 1, 1], [1, 1, 1]]) (* det = 1*(1-1) - 2*(0-1) + (-1)*(0-1) = 3! *)
      val detG = MatCtx.det ratCtx gSL  (* det = 3 *)
      val qTr = PlaneQuartic.transform ratCtx (qGen, gSL)
      val doTr = PlaneQuartic.dixmierOhnoInvariantsQ qTr
      val doTrList = PlaneQuartic.dixmierOhnoToList doTr
      val weights4w3 = [4, 8, 12, 12, 16, 16, 20, 20, 24, 24, 28, 28, 36]
      fun checkAllWeights ([], [], []) = true
        | checkAllWeights (e :: es, a :: as', b :: bs) =
            b = R.* (R.pow (detG, e), a) andalso checkAllWeights (es, as', bs)
        | checkAllWeights _ = false

      (* Also verify Klein and Fermat discriminants and non-isomorphism *)
      val qKlein = PlaneQuartic.klein ratCtx
      val qFermat = PlaneQuartic.fermat ratCtx
      val discKlein = PlaneQuartic.discriminantQ qKlein
      val doKlein = PlaneQuartic.dixmierOhnoInvariantsQ qKlein
      val doFermat = PlaneQuartic.dixmierOhnoInvariantsQ qFermat

      (* Reconstruction test: symmetric Ciani (I6=0 AND I6<>0) + Klein + Fermat *)
      val qCiani = PlaneQuartic.fromTerms ratCtx [
        ((4, 0, 0), R.one), ((0, 4, 0), R.one), ((0, 0, 4), R.one),
        ((0, 2, 2), R.fromInt 6), ((2, 0, 2), R.fromInt 6), ((2, 2, 0), R.fromInt 6)]
      val qCianiScr = PlaneQuartic.transform ratCtx (qCiani, gSL)
      val doCianiScr = PlaneQuartic.dixmierOhnoInvariantsQ qCianiScr
      val recCianiOpt = PlaneQuartic.reconstructFromDixmierOhnoQ doCianiScr
      val qCiani2 = PlaneQuartic.fromTerms ratCtx [
        ((4, 0, 0), R.one), ((0, 4, 0), R.one), ((0, 0, 4), R.one),
        ((0, 2, 2), R.fromInt 12), ((2, 0, 2), R.fromInt 12), ((2, 2, 0), R.fromInt 12)]
      val qCiani2Scr = PlaneQuartic.transform ratCtx (qCiani2, gSL)
      val doCiani2Scr = PlaneQuartic.dixmierOhnoInvariantsQ qCiani2Scr
      val recCiani2Opt = PlaneQuartic.reconstructFromDixmierOhnoQ doCiani2Scr
      val recKleinOpt = PlaneQuartic.reconstructFromDixmierOhnoQ doKlein
    in
      Expect.that ("Generic quartic is nonsingular", PlaneQuartic.isNonsingular ratCtx qGen);
      Expect.that ("Generic quartic has all 13 Dixmier-Ohno invariants nonzero",
        List.all (fn x => not (R.isZero x)) doList);
      Expect.eq R.toString ("det(g) = 3", R.fromInt 3, fn () => detG);
      Expect.that ("ALL 13 Dixmier-Ohno invariants satisfy I_w(F^g) = det(g)^(4w/3) * I_w(F)",
        checkAllWeights (weights4w3, doList, doTrList));
      Expect.that ("isIsomorphicGeometric(F, F^g) = true",
        PlaneQuartic.isIsomorphicGeometric ratCtx (doGen, doTr));
      Expect.that ("isIsomorphicGeometric(Klein, Fermat) = false",
        not (PlaneQuartic.isIsomorphicGeometric ratCtx (doKlein, doFermat)));
      Expect.eq R.toString ("|Disc(Klein)| = 7^7 = 823543", R.fromInt 823543, fn () => R.abs discKlein);
      Expect.that ("Fermat I_6 = 0 (sum of 3 fourth powers)", R.isZero (#i6 doFermat));
      Expect.that ("Reconstruct scrambled Ciani(1,1,1) matches Dixmier-Ohno",
        case recCianiOpt of
          SOME qr => PlaneQuartic.isIsomorphicGeometric ratCtx (PlaneQuartic.dixmierOhnoInvariantsQ qr, doCianiScr)
        | NONE => false);
      Expect.that ("Reconstruct scrambled Ciani(2,2,2) (I6 <> 0) matches Dixmier-Ohno",
        not (R.isZero (#i6 doCiani2Scr)) andalso
        (case recCiani2Opt of
           SOME qr => PlaneQuartic.isIsomorphicGeometric ratCtx (PlaneQuartic.dixmierOhnoInvariantsQ qr, doCiani2Scr)
         | NONE => false));
      Expect.that ("Reconstruct Klein quartic matches Dixmier-Ohno",
        case recKleinOpt of
          SOME qr => PlaneQuartic.isIsomorphicGeometric ratCtx (PlaneQuartic.dixmierOhnoInvariantsQ qr, doKlein)
        | NONE => false)
    end

  fun testPlaneQuarticBitangentsAutosTwists () =
    let
      (* 1. Klein quartic (and GL_3-scrambled Klein!) over F_29: 28 bitangents AND |Aut| = 168 (PSL_2(F_7))! *)
      val f29 = FF.init (z 29, 1)
      val f29Ctx = FF.fieldCtx f29
      val qKlein29 = PlaneQuartic.klein f29Ctx
      val bits29 = PlaneQuartic.bitangentsFf (f29, qKlein29)
      val autKlein29 = PlaneQuartic.automorphismGroupFf (f29, qKlein29)
      val gScr29 = matFromInts (f29Ctx, [[1, 2, 1], [0, 1, 3], [2, 1, 5]])
      val qKlein29Scr = PlaneQuartic.transform f29Ctx (qKlein29, gScr29)
      val autKlein29Scr = PlaneQuartic.automorphismGroupFf (f29, qKlein29Scr)

      (* 2. Klein quartic over F_8 (char 2!): smooth and 7 bitangents! *)
      val f8 = FF.init (z 2, 3)
      val f8Ctx = FF.fieldCtx f8
      val qKlein8 = PlaneQuartic.klein f8Ctx
      val bits8 = PlaneQuartic.bitangentsFf (f8, qKlein8)

      (* 3. Klein quartic over Q: contains rational bitangent x + y + z = 0 *)
      val qKleinQ = PlaneQuartic.klein ratCtx

      (* 4. Fermat quartic over Q (|Aut_Q| = 24), scrambled Fermat over Q (|Aut_Q| = 24), and over F_5 (|Aut| = 96)! *)
      val qFermatQ = PlaneQuartic.fermat ratCtx
      val autFermatQ = PlaneQuartic.automorphismGroupQ qFermatQ
      val gScr = matFromInts (ratCtx, [[1, 1, 0], [0, 1, 1], [1, 0, 2]])
      val qFermatScr = PlaneQuartic.transform ratCtx (qFermatQ, gScr)
      val autFermatScr = PlaneQuartic.automorphismGroupQ qFermatScr

      val f5 = FF.init (z 5, 1)
      val f5Ctx = FF.fieldCtx f5
      val qFermat5 = PlaneQuartic.fermat f5Ctx
      val autFermat5 = PlaneQuartic.automorphismGroupFf (f5, qFermat5)

      (* 5. Quadratic twist of Fermat over Q and twists over F_7 *)
      val involZ = matFromInts (ratCtx, [[1, 0, 0], [0, 1, 0], [0, 0, ~1]])
      val qFermatTw = PlaneQuartic.quadraticTwist ratCtx (qFermatQ, involZ, R.fromInt 3)
      val f7 = FF.init (z 7, 1)
      val f7Ctx = FF.fieldCtx f7
      val qFermat7 = PlaneQuartic.fermat f7Ctx
      val twists7 = PlaneQuartic.twistsFf (f7, qFermat7)
    in
      Expect.eq Int.toString ("Klein/F_29 has exactly 28 bitangents", 28, fn () => List.length bits29);
      Expect.that ("Klein/F_29 all 28 bitangents satisfy isBitangent",
        List.all (fn ln => PlaneQuartic.isBitangent f29Ctx (qKlein29, ln)) bits29);
      Expect.eq Int.toString ("Klein/F_29 |Aut| = 168", 168, fn () => #order autKlein29);
      Expect.eq IntInf.toString ("Klein/F_29 PermGroup.order = 168", z 168, fn () => PermGroup.order (#permGroup autKlein29));
      Expect.eq Int.toString ("Scrambled Klein/F_29 |Aut| = 168", 168, fn () => #order autKlein29Scr);
      Expect.eq IntInf.toString ("Scrambled Klein/F_29 PermGroup.order = 168", z 168, fn () => PermGroup.order (#permGroup autKlein29Scr));

      Expect.that ("Klein/F_8 (char 2) is nonsingular", PlaneQuartic.isNonsingular f8Ctx qKlein8);
      Expect.eq Int.toString ("Klein/F_8 (char 2) has 7 bitangents", 7, fn () => List.length bits8);
      Expect.that ("Klein/F_8 all 7 bitangents satisfy isBitangent",
        List.all (fn ln => PlaneQuartic.isBitangent f8Ctx (qKlein8, ln)) bits8);
      Expect.that ("Klein/Q x + y + z = 0 is a bitangent",
        PlaneQuartic.isBitangent ratCtx (qKleinQ, (R.one, R.one, R.one)));

      Expect.eq Int.toString ("Fermat/Q |Aut| = 24", 24, fn () => #order autFermatQ);
      Expect.eq IntInf.toString ("Fermat/Q PermGroup.order = 24", z 24, fn () => PermGroup.order (#permGroup autFermatQ));
      Expect.eq Int.toString ("Scrambled Fermat/Q |Aut| = 24", 24, fn () => #order autFermatScr);
      Expect.eq Int.toString ("Fermat/F_5 |Aut| = 96", 96, fn () => #order autFermat5);
      Expect.eq IntInf.toString ("Fermat/F_5 PermGroup.order = 96", z 96, fn () => PermGroup.order (#permGroup autFermat5));

      Expect.that ("Quadratic twist of Fermat/Q is nonsingular and geometrically isomorphic",
        PlaneQuartic.isNonsingular ratCtx qFermatTw andalso
        PlaneQuartic.isIsomorphicGeometric ratCtx
          (PlaneQuartic.dixmierOhnoInvariantsQ qFermatQ, PlaneQuartic.dixmierOhnoInvariantsQ qFermatTw));
      Expect.that ("Twists of Fermat/F_7 are all smooth and geometrically isomorphic",
        List.length twists7 >= 2 andalso
        List.all (fn qt =>
          PlaneQuartic.isNonsingular f7Ctx qt andalso
          PlaneQuartic.isIsomorphicGeometric f7Ctx
            (PlaneQuartic.dixmierOhnoInvariants f7Ctx qFermat7, PlaneQuartic.dixmierOhnoInvariants f7Ctx qt)) twists7)
    end

  val tests =
    Test.describe "math/curve/conic_ellfun_g1_g3"
      [Test.it "conic-q" testConicQ,
       Test.it "conic-ff-nf-fun" testConicFfNfFun,
       Test.it "ellfun-legendre" testEllFunLegendre,
       Test.it "ellfun-rank1-lfun-char2" testEllFunRank1LFunctionAndChar2,
       Test.it "genus1-models-deg2-5" testGenus1Models,
       Test.it "plane-quartic-dixmier-ohno" testPlaneQuarticDixmierOhno,
       Test.it "plane-quartic-bitangents-autos-twists" testPlaneQuarticBitangentsAutosTwists]
end

structure ConicEllFunG1G3TestMain =
  Main (struct val name = "math/curve/conic_ellfun_g1_g3" val tests = ConicEllFunG1G3Test.tests end)
val () = ConicEllFunG1G3TestMain.main ()
