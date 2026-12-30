(* libraries: test/unit rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/funfield math/curve math/modform math/lfun *)
(* Pillar 7 Milestone P7.M6 acceptance tests for LFunExt (H139) and HgmExt (H138). *)

structure LFunHgmExtTest =
struct
  structure Z = IntInf
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure RB = RealBall
  structure CB = ComplexBall
  structure FF = FiniteField
  structure AR = ArtinRep
  structure GF = GaloisFk
  structure HM = HilbertMF
  structure BM = BianchiMF
  structure AM = AlgMF
  structure MV = ModAbVar
  structure MF = ModForm
  structure ZS = ZnStar
  structure LE = LFunExt
  structure HE = HgmExt

  fun z (n : int) : Z.int = Z.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun descPoly (cs : int list) : IP.t =
    IP.fromDescCoeffs (List.map z cs)

  fun ratPolyInts (cs : int list) : RP.t =
    RP.fromCoeffs (Vector.fromList (List.map R.fromInt cs))

  fun intMat (rows : int list list) : IM.t =
    IM.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun ffPolyFromInts (ff : FF.field, cs : int list) : FF.elt PolyCtx.poly =
    PolyCtx.normalize (#ring (FF.fieldCtx ff)) (Vector.fromList (List.map (fn k => FF.ofInt (ff, z k)) cs))

  fun firstPrimeAbove (k : Nf.t, p : int) : Ideal.t =
    Ideal.fromPrime (k, hd (Ideal.primeDec (k, z p, NONE)))

  fun parseRB (prec : int, s : string) : RB.t =
    case RB.fromString prec s of
      SOME b => b
    | NONE => Expect.fail ("bad RealBall literal: " ^ s)

  fun parseCB (prec : int, reStr : string, imStr : string) : CB.t =
    CB.rect (parseRB (prec, reStr), parseRB (prec, imStr))

  fun expectRBClose (label : string, prec : int, tolExp : int, actual : RB.t, expected : RB.t) : unit =
    let
      val diff = RB.abs (RB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      if RB.isFinite actual andalso RB.provablyLe (diff, tol) then
        Expect.that (label, true)
      else
        Expect.that
          (label ^ ": actual=" ^ RB.toString {digits = 16, mode = RB.FmtBall} actual ^
           ", expected=" ^ RB.toString {digits = 16, mode = RB.FmtBall} expected,
           false)
    end

  fun expectCBClose (label : string, prec : int, tolExp : int, actual : CB.t, expected : CB.t) : unit =
    let
      val diff = CB.abs prec (CB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      if CB.isFinite actual andalso RB.provablyLe (diff, tol) then
        Expect.that (label, true)
      else
        Expect.that
          (label ^ ": actual=" ^ CB.toString {digits = 16, mode = RB.FmtBall} actual ^
           ", expected=" ^ CB.toString {digits = 16, mode = RB.FmtBall} expected,
           false)
    end

  fun expectAnInts (label : string, prec : int, expected : int list, l : LFun.t) : unit =
    let
      val n = List.length expected
      val got = LFun.an prec (l, n)
      fun chk i =
        if i >= n then ()
        else
          (expectCBClose (label ^ "[" ^ Int.toString (i + 1) ^ "]", prec, ~36,
             Vector.sub (got, i), CB.fromInt (List.nth (expected, i)));
           chk (i + 1))
    in
      chk 0
    end

  fun expectErr (label : string, expectedKind : MathError.kind, thunk : unit -> 'a) : unit =
    let
      val ok =
        (ignore (thunk ()); false)
        handle MathError.Error {kind, ...} => kind = expectedKind
    in
      Expect.that (label, ok)
    end

  fun mkCurveQ (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : Ell.curve_q =
    Ell.initQ {
      model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
               a4 = R.fromInt a4, a6 = R.fromInt a6},
      prec = 64
    }

  (* ====================================================================== *)
  (* 1. LFunExt.fromArtinRep: S_3 (x^3 - 2) and Frohlich Q_8 (W = -1)       *)
  (* ====================================================================== *)

  fun testFromArtinRep () : unit =
    let
      val bdg = GF.strict16MiB

      (* 1A. S_3 (x^3 - 2): 2D irrep, cond 108, W = +1, order 0 at s = 1/2 *)
      val ctxS3 = AR.initField bdg 96 (descPoly [1, 0, 0, ~2])
      val rhoS3 = valOf (List.find (fn r => AR.degree r = 2) (AR.irredReps ctxS3))
      val lS3 = LE.fromArtinRep rhoS3
      val pS3 = LFun.params lS3
      val feqS3 = LE.verifyFunctionalEquation (lS3, 48)
      val ordS3 = LE.analyticOrderOfVanishing (lS3, 48)

      (* Also permRep = 1 + rhoS3 (has simple pole at s = 1, matches zeta_{Q(2^(1/3))}) *)
      val lPermS3 = LE.fromArtinRep (AR.permRep ctxS3)
      val feqPermS3 = LE.verifyFunctionalEquation (lPermS3, 24)

      (* 1B. Frohlich totally complex Q_8: x^8 + 72x^6 + 180x^4 + 144x^2 + 36
         2D symplectic irrep, cond 2304, gammaShifts = [1, 1], W = -1, central vanishing! *)
      val ctxQ8 = AR.initField bdg 96 (descPoly [1, 0, 72, 0, 180, 0, 144, 0, 36])
      val rhoQ8 = valOf (List.find (fn r => AR.degree r = 2) (AR.irredReps ctxQ8))
      val lQ8 = LE.fromArtinRep rhoQ8
      val pQ8 = LFun.params lQ8
      val feqQ8 = LE.verifyFunctionalEquation (lQ8, 32)
      val ordQ8 = LE.analyticOrderOfVanishing (lQ8, 16)
      val taylorQ8 = LE.taylorExpansion (lQ8, CB.fromRational 16 (q (1, 2)), 1, 16)
    in
      expectRBClose ("Artin S3 conductor = 108", 64, ~40, #conductor pS3, RB.fromInt 108);
      Expect.eq Int.toString ("Artin S3 weight = 1", 1, fn () => #weight pS3);
      expectAnInts ("Artin S3 an", 64, [1, 0, 0, 0, 0, 0, ~1, 0, 0, 0, 0, 0, ~1], lS3);
      Expect.that ("Artin S3 feq ok (< -20 bits, got " ^ Int.toString (#residualBits feqS3) ^ ")",
        #ok feqS3 andalso #residualBits feqS3 < ~20);
      Expect.eq Int.toString ("Artin S3 central vanishing = 0", 0, fn () => ordS3);

      Expect.that ("Artin S3 permRep feq ok (< -15 bits, got " ^ Int.toString (#residualBits feqPermS3) ^ ")",
        #ok feqPermS3 andalso #residualBits feqPermS3 < ~15);

      expectRBClose ("Frohlich Q8 conductor = 2304", 64, ~40, #conductor pQ8, RB.fromInt 2304);
      Expect.that ("Frohlich Q8 rootNumber = -1",
        case #rootNumber pQ8 of
          SOME w => CB.overlaps (w, CB.fromInt ~1)
        | NONE => false);
      Expect.that ("Frohlich Q8 feq ok (< -20 bits, got " ^ Int.toString (#residualBits feqQ8) ^ ")",
        #ok feqQ8 andalso #residualBits feqQ8 < ~20);
      Expect.eq Int.toString ("Frohlich Q8 central vanishing = 1 (symplectic W = -1)", 1, fn () => ordQ8);
      expectCBClose ("Frohlich Q8 L(1/2) = 0", 16, ~10, List.nth (taylorQ8, 0), CB.zero);
      Expect.that ("Frohlich Q8 L'(1/2) <> 0", not (CB.containsZero (List.nth (taylorQ8, 1))))
    end

  (* ====================================================================== *)
  (* 2. LFunExt.fromEllFun: F_5(t) curves (feq + analytic rank + Sturm RH)  *)
  (* ====================================================================== *)

  fun testFromEllFun () : unit =
    let
      val f5 = FF.init (z 5, 1)
      val f5t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f5, "t")
      fun fP cs = RatFunField.uniFromPoly (f5t, ffPolyFromInts (f5, cs))
      val z5 = RatFunField.uniZero f5t

      (* 2A. Rank-1 surface y^2 = x^3 + t*x + t^2 over F_5(t): L(E, T) = 1 - 5*T *)
      val eRank1 = EllFun.initFf (f5, f5t, {a1 = z5, a2 = z5, a3 = z5, a4 = fP [0, 1], a6 = fP [0, 0, 1]})
      val res1 = LE.fromEllFun eRank1

      (* 2B. Higher-degree non-isotrivial y^2 = x^3 + (t^2 + 1)*x + t over F_5(t) *)
      val eDeg = EllFun.initFf (f5, f5t, {a1 = z5, a2 = z5, a3 = z5, a4 = fP [1, 0, 1], a6 = fP [0, 1]})
      val resDeg = LE.fromEllFun eDeg

      (* 2C. Legendre y^2 = x(x - 1)(x - t) over F_5(t): L = 1 *)
      val eLeg = EllFun.initFf (f5, f5t, {a1 = z5, a2 = fP [4, 4], a3 = z5, a4 = fP [0, 1], a6 = z5})
      val resLeg = LE.fromEllFun eLeg
    in
      Expect.eq (fn p => RP.toString ("T", p)) ("EllFun rank-1 L-poly = 1 - 5T",
        ratPolyInts [1, ~5], fn () => #lPoly res1);
      Expect.eq Int.toString ("EllFun rank-1 degree = 1", 1, fn () => #degree res1);
      Expect.eq Int.toString ("EllFun rank-1 rootNumber = -1", ~1, fn () => #rootNumber res1);
      Expect.eq Int.toString ("EllFun rank-1 analyticRank = 1", 1, fn () => #analyticRank res1);
      Expect.that ("EllFun rank-1 functionalEqOk", #functionalEqOk res1);
      Expect.that ("EllFun rank-1 riemannHypothesisOk", #riemannHypothesisOk res1);
      Expect.eq Int.toString ("EllFun rank-1 rankBound = 1", 1, fn () => #rankBound res1);

      Expect.that ("EllFun higher-deg degree >= 2", #degree resDeg >= 2);
      Expect.that ("EllFun higher-deg functionalEqOk", #functionalEqOk resDeg);
      Expect.that ("EllFun higher-deg riemannHypothesisOk (Sturm certified)", #riemannHypothesisOk resDeg);
      Expect.that ("EllFun higher-deg rankBound >= 0", #rankBound resDeg >= 0);

      Expect.eq (fn p => RP.toString ("T", p)) ("EllFun Legendre L-poly = 1",
        RP.one, fn () => #lPoly resLeg);
      Expect.that ("EllFun Legendre functionalEqOk and RH ok",
        #functionalEqOk resLeg andalso #riemannHypothesisOk resLeg andalso #rankBound resLeg = 0)
    end

  (* ====================================================================== *)
  (* 3. LFunExt.fromHilbertNewform & fromBianchiNewform                     *)
  (* ====================================================================== *)

  fun testHilbertAndBianchi () : unit =
    let
      val bud = MathBudget.default

      (* 3A. Hilbert newform over Q(sqrt(5)), level p_31 (LMFDB 2.2.5.1-31.1-a):
         conductor = 5^2 * 31 = 775, degree 4, weight 2! *)
      val f5 = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val delta31 = Nf.algToBasis (f5, RP.fromCoeffs (Vector.fromList [R.fromInt 9, R.fromInt 16]))
      val p31 = Ideal.hnf (f5, [delta31])
      val spH31 = HM.hilbertSpace {field = f5, level = p31, weight = [2, 2], budget = bud}
      val nfH31 = hd (HM.newformDecomposition (spH31, []))
      val lH31 = LE.fromHilbertNewform (spH31, nfH31)
      val pH31 = LFun.params lH31
      val anH31 = LFun.an 48 (lH31, 5)
      val feqH31 = LE.verifyFunctionalEquation (lH31, 15)

      (* 3B. Hilbert newform over Q (odd degree 1), level (11) = 11a1: conductor 11 *)
      val fQ = Nf.init {poly = IP.fromCoeffs (Vector.fromList [z 0, z 1]), prec = 64, partialMaxOrder = false}
      val pQ11 = firstPrimeAbove (fQ, 11)
      val spHQ11 = HM.hilbertSpace {field = fQ, level = pQ11, weight = [2], budget = bud}
      val nfHQ11 = hd (HM.newformDecomposition (spHQ11, []))
      val lHQ11 = LE.fromHilbertNewform (spHQ11, nfHQ11)
      val feqHQ11 = LE.verifyFunctionalEquation (lHQ11, 24)

      (* 3C. Bianchi newform over Q(sqrt(-3)) norm 75 = (5)*p_3 (15a1 BC):
         conductor = (-3)^2 * 75 = 675, degree 4, gammaShifts = [0, 0, 1, 1] *)
      val k3 = Nf.init {poly = QuadField.poly (z ~3), prec = 64, partialMaxOrder = false}
      val p3_2 = firstPrimeAbove (k3, 2)
      val p3_3 = firstPrimeAbove (k3, 3)
      val p3_5 = firstPrimeAbove (k3, 5)
      val spB75 = BM.fromField {field = k3, level = Ideal.mul (k3, p3_5, p3_3), weight = 2, budget = bud}
      val nfB75 = hd (BM.newformDecomposition (spB75, [p3_2]))
      val lB75 = LE.fromBianchiNewform (spB75, nfB75)
      val pB75 = LFun.params lB75
      val anB75 = LFun.an 48 (lB75, 10)
      val feqB75 = LE.verifyFunctionalEquation (lB75, 24)

      (* 3D. Bianchi newform over Q(i) (D = -4) norm 98 = p_2 * (7) (14a1 BC):
         conductor = (-4)^2 * 98 = 1568; check split/inert/ramified Euler factors! *)
      val k4 = Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false}
      val p4_2 = firstPrimeAbove (k4, 2)
      val p4_5 = firstPrimeAbove (k4, 5)
      val p4_7 = firstPrimeAbove (k4, 7)
      val spB98 = BM.fromField {field = k4, level = Ideal.mul (k4, p4_2, p4_7), weight = 2, budget = bud}
      val nfB98 = hd (BM.newformDecomposition (spB98, [p4_5]))
      val lB98 = LE.fromBianchiNewform (spB98, nfB98)
      val pB98 = LFun.params lB98
      val anB98 = LFun.an 48 (lB98, 10)
    in
      expectRBClose ("Hilbert Q(sqrt(5)) p_31 conductor = 775", 64, ~40, #conductor pH31, RB.fromInt 775);
      Expect.eq Int.toString ("Hilbert Q(sqrt(5)) p_31 weight = 2", 2, fn () => #weight pH31);
      Expect.eq Int.toString ("Hilbert Q(sqrt(5)) p_31 degree = 4", 4, fn () => List.length (#gammaShifts pH31));
      expectCBClose ("Hilbert Q(sqrt(5)) p_31 a_4 = -3 (inert p_4)", 48, ~30,
        Vector.sub (anH31, 3), CB.fromInt ~3);
      expectCBClose ("Hilbert Q(sqrt(5)) p_31 a_5 = -2 (ramified p_5)", 48, ~30,
        Vector.sub (anH31, 4), CB.fromInt ~2);
      Expect.that ("Hilbert Q(sqrt(5)) p_31 feq ok (< -15 bits, got " ^ Int.toString (#residualBits feqH31) ^ ")",
        #ok feqH31 andalso #residualBits feqH31 < ~15);

      expectAnInts ("Hilbert Q level (11) an = 11a1", 48, [1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2], lHQ11);
      Expect.that ("Hilbert Q level (11) feq ok (< -20 bits, got " ^ Int.toString (#residualBits feqHQ11) ^ ")",
        #ok feqHQ11 andalso #residualBits feqHQ11 < ~20);

      expectRBClose ("Bianchi D=-3 norm 75 conductor = 675", 64, ~40, #conductor pB75, RB.fromInt 675);
      Expect.eq Int.toString ("Bianchi D=-3 norm 75 degree = 4", 4, fn () => List.length (#gammaShifts pB75));
      (* 2 inert -> a_2 = 0, a_4 = a_{p4} = -3; 7 splits (a_p7 = a_p7' = 0) -> a_7 = 0 *)
      expectCBClose ("Bianchi D=-3 norm 75 a_2 = 0 (inert)", 48, ~30, Vector.sub (anB75, 1), CB.zero);
      expectCBClose ("Bianchi D=-3 norm 75 a_4 = -3 (inert p_4)", 48, ~30, Vector.sub (anB75, 3), CB.fromInt ~3);
      expectCBClose ("Bianchi D=-3 norm 75 a_7 = 0 (split)", 48, ~30, Vector.sub (anB75, 6), CB.zero);
      Expect.that ("Bianchi D=-3 norm 75 feq ok (< -15 bits, got " ^ Int.toString (#residualBits feqB75) ^ ")",
        #ok feqB75 andalso #residualBits feqB75 < ~15);

      expectRBClose ("Bianchi D=-4 norm 98 conductor = 1568", 64, ~40, #conductor pB98, RB.fromInt 1568);
      (* 3 inert (norm 9): a_3 = 0, a_9 = -2; 5 splits (a_p5 = 0): a_5 = 0 *)
      expectCBClose ("Bianchi D=-4 norm 98 a_3 = 0 (inert)", 48, ~30, Vector.sub (anB98, 2), CB.zero);
      expectCBClose ("Bianchi D=-4 norm 98 a_5 = 0 (split)", 48, ~30, Vector.sub (anB98, 4), CB.zero);
      expectCBClose ("Bianchi D=-4 norm 98 a_9 = -2 (inert p_9)", 48, ~30, Vector.sub (anB98, 8), CB.fromInt ~2)
    end

  (* ====================================================================== *)
  (* 4. LFunExt.fromAlgNewform & fromModAbVar                               *)
  (* ====================================================================== *)

  fun testAlgMFAndModAbVar () : unit =
    let
      val bud = MathBudget.default

      (* 4A. AlgMF rank 2 binary disc 23: [[2,1],[1,12]] -> weight 1, cond 23, eta(q)*eta(q^23) *)
      val spAlg23 =
        case AM.orthogonalSpace {gram = intMat [[2, 1], [1, 12]], weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => Expect.fail "AlgMF disc 23 should be decided"
      val eig23 = hd (AM.eigenformDecomposition (spAlg23, [z 2]))
      val lAlg23 = LE.fromAlgNewform (spAlg23, eig23, z 23)
      val feqAlg23 = LE.verifyFunctionalEquation (lAlg23, 28)

      (* 4B. AlgMF rank 3 Gross ternary half-disc 11: [[2,0,0],[0,2,1],[0,1,6]] -> 11a1! *)
      val spGross11 =
        case AM.orthogonalSpace {gram = intMat [[2, 0, 0], [0, 2, 1], [0, 1, 6]], weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => Expect.fail "AlgMF Gross 11 should be decided"
      val eig11 = hd (AM.eigenformDecomposition (spGross11, [z 3]))
      val lAlg11 = LE.fromAlgNewform (spGross11, eig11, z 11)
      val feqAlg11 = LE.verifyFunctionalEquation (lAlg11, 28)

      (* 4C. ModAbVar: J_0(11) (dim 1, cond 11) and J_0(23) (dim 2, cond 529, degree 4) *)
      val lJ11 = LE.fromModAbVar (MV.jZero 11)
      val feqJ11 = LE.verifyFunctionalEquation (lJ11, 48)

      val lJ23 = LE.fromModAbVar (MV.jZero 23)
      val pJ23 = LFun.params lJ23
      val anJ23 = LFun.an 48 (lJ23, 8)
      val feqJ23 = LE.verifyFunctionalEquation (lJ23, 24)
    in
      expectRBClose ("AlgMF rk=2 disc 23 conductor = 23", 64, ~40, #conductor (LFun.params lAlg23), RB.fromInt 23);
      expectAnInts ("AlgMF rk=2 disc 23 an = eta(q)*eta(q^23)", 48, [1, ~1, ~1, 0, 0, 1, 0, 1], lAlg23);
      Expect.that ("AlgMF rk=2 disc 23 feq ok (< -20 bits, got " ^ Int.toString (#residualBits feqAlg23) ^ ")",
        #ok feqAlg23 andalso #residualBits feqAlg23 < ~20);

      expectRBClose ("AlgMF Gross rk=3 conductor = 11", 64, ~40, #conductor (LFun.params lAlg11), RB.fromInt 11);
      expectAnInts ("AlgMF Gross rk=3 an = 11a1 (incl. recovered a_2=-2, a_11=1)", 48,
        [1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2, 1], lAlg11);
      Expect.that ("AlgMF Gross rk=3 feq ok (< -20 bits, got " ^ Int.toString (#residualBits feqAlg11) ^ ")",
        #ok feqAlg11 andalso #residualBits feqAlg11 < ~20);

      expectRBClose ("ModAbVar J_0(11) conductor = 11", 64, ~40, #conductor (LFun.params lJ11), RB.fromInt 11);
      expectAnInts ("ModAbVar J_0(11) an = 11a1", 48, [1, ~2, ~1, 2, 1, 2, ~2], lJ11);
      Expect.that ("ModAbVar J_0(11) feq ok (< -20 bits, got " ^ Int.toString (#residualBits feqJ11) ^ ")",
        #ok feqJ11 andalso #residualBits feqJ11 < ~20);

      expectRBClose ("ModAbVar J_0(23) conductor = 529", 64, ~40, #conductor pJ23, RB.fromInt 529);
      Expect.eq Int.toString ("ModAbVar J_0(23) degree = 4", 4, fn () => List.length (#gammaShifts pJ23));
      expectCBClose ("ModAbVar J_0(23) a_2 = -1", 48, ~30, Vector.sub (anJ23, 1), CB.fromInt ~1);
      expectCBClose ("ModAbVar J_0(23) a_4 = -2", 48, ~30, Vector.sub (anJ23, 3), CB.fromInt ~2);
      Expect.that ("ModAbVar J_0(23) feq ok (< -15 bits, got " ^ Int.toString (#residualBits feqJ23) ^ ")",
        #ok feqJ23 andalso #residualBits feqJ23 < ~15)
    end

  (* ====================================================================== *)
  (* 5. Motivic Operations: symmetricPower, exteriorPower, tensorProduct,   *)
  (*    twists, product/quotient, Taylor, zeros                             *)
  (* ====================================================================== *)

  fun testMotivicOperationsAndZeros () : unit =
    let
      val e11 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val e14 = mkCurveQ (1, 0, 1, 4, ~6)
      val e37 = mkCurveQ (0, 0, 1, ~1, 0)
      val l11 = LFun.fromEll e11
      val l14 = LFun.fromEll e14
      val l37 = LFun.fromEll e37

      (* 5A. Sym^2(11a1): degree 3, weight 3 (motivic weight 2), cond 121, a_p = a_p^2 - p *)
      val lSym2 = LE.symmetricPower (l11, 2)
      val pSym2 = LFun.params lSym2
      val feqSym2 = LE.verifyFunctionalEquation (lSym2, 24)

      (* Also Sym^2 on ModForm f11 (tests general degree-2 symmetricPower path!) *)
      val g11 = ZS.init (z 11)
      val s11 = MF.init ({level = 11, weight = R.fromInt 2, nebentypus = (g11, ZS.conreyChar (g11, z 1))},
                         MF.NewCuspidal)
      val lMf11 = LFun.fromMf (s11, hd (MF.eigenBasis s11))
      val lSym2Mf = LE.symmetricPower (lMf11, 2)
      val feqSym2Mf = LE.verifyFunctionalEquation (lSym2Mf, 24)

      (* 5B. exteriorPower: Lambda^2(11a1) = zeta(s - 1), Lambda^2(S_3 rho2) = L(s, chi_{-3}) *)
      val lDet11 = LE.exteriorPower (l11, 2)
      val feqDet11 = LE.verifyFunctionalEquation (lDet11, 48)
      val ctxS3 = AR.initField GF.strict16MiB 96 (descPoly [1, 0, 0, ~2])
      val rhoS3 = valOf (List.find (fn r => AR.degree r = 2) (AR.irredReps ctxS3))
      val lDetS3 = LE.exteriorPower (LE.fromArtinRep rhoS3, 2)
      val feqDetS3 = LE.verifyFunctionalEquation (lDetS3, 48)

      (* 5C. tensorProduct:
         (i) chi_{-3} (x) chi_{-4} = chi_{12} (cond 12, checkFeq < -20)
         (ii) 11a1 (x) chi_{-4} (cond 176, checkFeq < -20)
         (iii) Rankin-Selberg 11a1 (x) 14a1 (deg 4, cond 23716, exact good & bad local factors!) *)
      val g3 = ZS.init (z 3)
      val lChi3 = LFun.fromDirichlet (g3, ZS.conreyChar (g3, z 2))
      val g4 = ZS.init (z 4)
      val chi4 = ZS.conreyChar (g4, z 3)
      val lChi4 = LFun.fromDirichlet (g4, chi4)

      val lChi12 = LE.tensorProduct (lChi3, lChi4)
      val pChi12 = LFun.params lChi12
      val feqChi12 = LE.verifyFunctionalEquation (lChi12, 48)

      val l11x4 = LE.tensorProduct (l11, lChi4)
      val p11x4 = LFun.params l11x4
      val feq11x4 = LE.verifyFunctionalEquation (l11x4, 48)
      val l11TwQ = LE.twistByQuadratic (l11, z ~4)
      val l11TwD = LE.twistByDirichlet (l11, g4, chi4)

      val lRS = LE.tensorProduct (l11, l14)
      val pRS = LFun.params lRS
      val anRS = LFun.an 48 (lRS, 14)

      (* 5D. product & quotient *)
      val lProd = LE.product (LFun.riemannZeta (), lChi4)
      val lQuot = LE.quotient (lProd, lChi4)
      val feqProd = LE.verifyFunctionalEquation (lProd, 48)
      val feqQuot = LE.verifyFunctionalEquation (lQuot, 48)

      (* 5E. taylorExpansion, analyticOrderOfVanishing, leadingCoefficient on 11a1 & 37a1 *)
      val tay11 = LE.taylorExpansion (l11, CB.one, 2, 48)
      val tay37 = LE.taylorExpansion (l37, CB.one, 2, 48)
      val ord11 = LE.analyticOrderOfVanishing (l11, 48)
      val ord37 = LE.analyticOrderOfVanishing (l37, 48)
      val lead11 = LE.leadingCoefficient (l11, 48)
      val lead37 = LE.leadingCoefficient (l37, 48)
      val ref11L1 = parseCB (48, "0.2538418608559106843377589233509", "0")
      val ref37L1p = parseCB (48, "0.3059997738340523018204836833217", "0")

      (* 5F. zerosUpTo: Riemann zeta first zero gamma_1 = 14.13472514173469379... *)
      val zsZeta = LE.zerosUpTo (LFun.riemannZeta (), R.fromInt 15, 48)
      val refGamma1 = parseRB (48, "14.13472514173469379045725198356")
    in
      expectRBClose ("Sym^2(11a1) conductor = 121", 64, ~40, #conductor pSym2, RB.fromInt 121);
      Expect.eq Int.toString ("Sym^2(11a1) degree = 3", 3, fn () => List.length (#gammaShifts pSym2));
      Expect.eq Int.toString ("Sym^2(11a1) weight = 3", 3, fn () => #weight pSym2);
      expectAnInts ("Sym^2(11a1) an", 48, [1, 2, ~2, 0, ~4, ~4, ~3, 0, 10, ~8, 1, 0], lSym2);
      Expect.that ("Sym^2(11a1) feq ok (< -15 bits, got " ^ Int.toString (#residualBits feqSym2) ^ ")",
        #ok feqSym2 andalso #residualBits feqSym2 < ~15);

      expectAnInts ("Sym^2(ModForm f11) matches Sym^2(11a1)", 48, [1, 2, ~2, 0, ~4, ~4, ~3, 0, 10, ~8, 1], lSym2Mf);
      Expect.that ("Sym^2(ModForm f11) feq ok (< -15 bits, got " ^ Int.toString (#residualBits feqSym2Mf) ^ ")",
        #ok feqSym2Mf andalso #residualBits feqSym2Mf < ~15);

      expectRBClose ("Lambda^2(11a1) = zeta(s-1) conductor = 1", 64, ~40, #conductor (LFun.params lDet11), RB.one);
      expectAnInts ("Lambda^2(11a1) an = n", 48, [1, 2, 3, 4, 5, 6, 7], lDet11);
      Expect.that ("Lambda^2(11a1) feq ok (< -20 bits)", #ok feqDet11 andalso #residualBits feqDet11 < ~20);

      expectRBClose ("Lambda^2(S3 rho2) = chi_{-3} conductor = 3", 64, ~40, #conductor (LFun.params lDetS3), RB.fromInt 3);
      expectAnInts ("Lambda^2(S3 rho2) an = chi_{-3}", 48, [1, ~1, 0, 1, ~1, 0, 1], lDetS3);
      Expect.that ("Lambda^2(S3 rho2) feq ok (< -20 bits)", #ok feqDetS3 andalso #residualBits feqDetS3 < ~20);

      expectRBClose ("chi_{-3} (x) chi_{-4} conductor = 12", 64, ~40, #conductor pChi12, RB.fromInt 12);
      expectAnInts ("chi_{-3} (x) chi_{-4} = chi_{12} an", 48, [1, 0, 0, 0, ~1, 0, ~1, 0, 0, 0, 1, 0, 1], lChi12);
      Expect.that ("chi_{12} feq ok (< -20 bits, got " ^ Int.toString (#residualBits feqChi12) ^ ")",
        #ok feqChi12 andalso #residualBits feqChi12 < ~20);

      expectRBClose ("11a1 (x) chi_{-4} conductor = 176", 64, ~40, #conductor p11x4, RB.fromInt 176);
      expectAnInts ("11a1 (x) chi_{-4} an", 48, [1, 0, 1, 0, 1, 0, 2, 0, ~2, 0, ~1], l11x4);
      expectAnInts ("twistByQuadratic(11a1, -4) matches tensorProduct", 48, [1, 0, 1, 0, 1, 0, 2, 0, ~2, 0, ~1], l11TwQ);
      expectAnInts ("twistByDirichlet(11a1, chi_{-4}) matches tensorProduct", 48, [1, 0, 1, 0, 1, 0, 2, 0, ~2, 0, ~1], l11TwD);
      Expect.that ("11a1 (x) chi_{-4} feq ok (< -20 bits, got " ^ Int.toString (#residualBits feq11x4) ^ ")",
        #ok feq11x4 andalso #residualBits feq11x4 < ~20);

      (* Rankin-Selberg 11a1 (x) 14a1:
         11a1: a_2=-2, a_3=-1, a_5=1, a_7=-2, a_11=1, a_13=4
         14a1: a_2=-1, a_3=-2, a_5=0, a_7=1,  a_11=0, a_13=-4
         Product at primes: a_2=(-2)(-1)=2, a_3=(-1)(-2)=2, a_5=0, a_7=(-2)(1)=-2, a_11=0, a_13=-16
         Check a_9: s1(11a1)=-1, s2(11a1)=-5; s1(14a1)=-2, s2(14a1)=-2 -> s1=2, s2=10 -> b2=(4+10)/2 = 7! *)
      expectRBClose ("RS 11a1 (x) 14a1 conductor = 23716", 64, ~40, #conductor pRS, RB.fromInt 23716);
      Expect.eq Int.toString ("RS 11a1 (x) 14a1 degree = 4", 4, fn () => List.length (#gammaShifts pRS));
      Expect.eq Int.toString ("RS 11a1 (x) 14a1 weight = 3", 3, fn () => #weight pRS);
      expectCBClose ("RS 11a1 (x) 14a1 a_2 = 2 (bad p=2)", 48, ~30, Vector.sub (anRS, 1), CB.fromInt 2);
      expectCBClose ("RS 11a1 (x) 14a1 a_3 = 2 (good p=3)", 48, ~30, Vector.sub (anRS, 2), CB.fromInt 2);
      expectCBClose ("RS 11a1 (x) 14a1 a_5 = 0", 48, ~30, Vector.sub (anRS, 4), CB.zero);
      expectCBClose ("RS 11a1 (x) 14a1 a_7 = -2 (bad p=7)", 48, ~30, Vector.sub (anRS, 6), CB.fromInt ~2);
      expectCBClose ("RS 11a1 (x) 14a1 a_9 = 7 (exact Schur-Newton p^2)", 48, ~30, Vector.sub (anRS, 8), CB.fromInt 7);
      expectCBClose ("RS 11a1 (x) 14a1 a_13 = -16", 48, ~30, Vector.sub (anRS, 12), CB.fromInt ~16);

      Expect.that ("product(zeta, chi4) feq ok", #ok feqProd andalso #residualBits feqProd < ~20);
      Expect.that ("quotient(zeta*chi4, chi4) feq ok", #ok feqQuot andalso #residualBits feqQuot < ~20);
      expectAnInts ("quotient(zeta*chi4, chi4) an = 1", 48, [1, 1, 1, 1, 1, 1, 1], lQuot);

      Expect.eq Int.toString ("11a1 analyticOrderOfVanishing = 0", 0, fn () => ord11);
      Expect.eq Int.toString ("37a1 analyticOrderOfVanishing = 1", 1, fn () => ord37);
      expectCBClose ("11a1 leadingCoefficient = L(11a1, 1)", 48, ~28, lead11, ref11L1);
      expectCBClose ("11a1 taylor[0] = L(11a1, 1)", 48, ~28, List.nth (tay11, 0), ref11L1);
      expectCBClose ("37a1 taylor[0] = 0", 48, ~28, List.nth (tay37, 0), CB.zero);
      expectCBClose ("37a1 taylor[1] = L'(37a1, 1)", 48, ~28, List.nth (tay37, 1), ref37L1p);
      expectCBClose ("37a1 leadingCoefficient = L'(37a1, 1)", 48, ~28, lead37, ref37L1p);

      Expect.eq Int.toString ("zerosUpTo(zeta, 15) count = 1", 1, fn () => List.length zsZeta);
      expectRBClose ("zerosUpTo(zeta, 15) gamma_1 = 14.13472514...", 48, ~24, hd zsZeta, refGamma1)
    end

  (* ====================================================================== *)
  (* 6. HgmExt (H138): wild/tame/bad primes, elliptic & Artin IDs, feq      *)
  (* ====================================================================== *)

  fun testHgmExt () : unit =
    let
      (* 6A. Prime classification *)
      val hLeg = Hgm.init ([2, 2], [1, 1])
      val hLegDual = Hgm.init ([1, 1], [2, 2])
      val h311 = Hgm.init ([3], [1, 1])
      val h411 = Hgm.init ([4], [1, 1])
      val h611 = Hgm.init ([6], [1, 1])
      val h43 = Hgm.init ([4], [3])
      val h63 = Hgm.init ([6], [3])

      fun infListStr xs = "[" ^ String.concatWith ", " (List.map Z.toString xs) ^ "]"

      (* Helper: check identifyEllipticCurveOpt matches Hgm.coef term-for-term AND passes feq *)
      fun checkEllFamily (tag : string, h : Hgm.t, tVal : R.t, checkPrimes : int list) : unit =
        let
          val eOpt = HE.identifyEllipticCurveOpt (h, tVal)
          val e =
            case eOpt of
              SOME ec => ec
            | NONE => Expect.fail (tag ^ ": identifyEllipticCurveOpt returned NONE")
          val () = List.app (fn pInt =>
            let val p = z pInt in
              Expect.eq Z.toString (tag ^ " a_" ^ Int.toString pInt ^ " matches Ell.ap",
                Hgm.coef (h, tVal, p), fn () => Ell.ap (e, p))
            end) checkPrimes
          val lWild = HE.lFunctionWithWildPrimes (h, tVal)
          val feq = LE.verifyFunctionalEquation (lWild, 48)
        in
          Expect.that (tag ^ " lFunctionWithWildPrimes feq ok (< -15 bits, got " ^
            Int.toString (#residualBits feq) ^ ")", #ok feq andalso #residualBits feq < ~15)
        end

      val () =
        (Expect.eq infListStr ("wildPrimes ([2,2],[1,1]) = [2]", [z 2], fn () => HE.wildPrimes hLeg);
         Expect.eq infListStr ("wildPrimes ([3],[1,1]) = [3]", [z 3], fn () => HE.wildPrimes h311);
         Expect.eq infListStr ("wildPrimes ([4],[1,1]) = [2]", [z 2], fn () => HE.wildPrimes h411);
         Expect.eq infListStr ("wildPrimes ([6],[1,1]) = [2, 3]", [z 2, z 3], fn () => HE.wildPrimes h611);
         Expect.eq infListStr ("tamePrimes Legendre(4) = [3]", [z 3], fn () => HE.tamePrimes (hLegDual, R.fromInt 4));
         Expect.eq infListStr ("badPrimes Legendre(4) = [2, 3]", [z 2, z 3], fn () => HE.badPrimes (hLegDual, R.fromInt 4)))

      (* 6B. Elliptic identifications on all classical families *)
      val () = checkEllFamily ("Legendre ([1,1],[2,2]) t=4", hLegDual, R.fromInt 4, [5, 7, 11, 13, 17, 19])
      val () = checkEllFamily ("Legendre ([2,2],[1,1]) t=1/4", hLeg, q (1, 4), [5, 7, 11, 13, 17, 19])
      val () = checkEllFamily ("Legendre ([1,1],[2,2]) t=2 (32a1 CM)", hLegDual, R.fromInt 2, [3, 5, 7, 11, 13, 17])
      val () = checkEllFamily ("Hesse ([3],[1,1]) t=24", h311, R.fromInt 24, [5, 7, 11, 13, 17, 19])
      val () = checkEllFamily ("Gamma0(2) ([4],[1,1]) t=3", h411, R.fromInt 3, [5, 7, 11, 13, 17, 19])
      val () = checkEllFamily ("Gamma0(1) ([6],[1,1]) t=3", h611, R.fromInt 3, [5, 7, 11, 13, 17, 19])
      val () = checkEllFamily ("([4],[3]) t=1/2", h43, q (1, 2), [5, 7, 11, 13, 17, 19])
      val () = checkEllFamily ("([6],[3]) t=2", h63, R.fromInt 2, [5, 7, 11, 13, 17, 19])

      (* 6C. wildLocalData on wild primes (Legendre t=4 at p=2 -> condExp 3, eulerFactor 1; t=2 -> 32a1 condExp 5) *)
      val wdLeg4_2 = HE.wildLocalData (hLegDual, R.fromInt 4, z 2)
      val wdLeg4_3 = HE.wildLocalData (hLegDual, R.fromInt 4, z 3)
      val wdLeg2_2 = HE.wildLocalData (hLegDual, R.fromInt 2, z 2)
      val wd311_24_2 = HE.wildLocalData (h311, R.fromInt 24, z 2)

      (* 6D. Weight-0 Artin identifications:
         - ([2],[1]) t=2 (C_2, cond 8)
         - ([3],[1,2]) t=1/2 (S_3, cond 216)
         - ([4],[1,2]) t=2 (D_4)
         - ([2,4],[1,3]) t=2 (S_4 3D) *)
      val hArt1 = Hgm.init ([2], [1])
      val hArtS3 = Hgm.init ([3], [1, 2])
      val hArtD4 = Hgm.init ([4], [1, 2])
      val hArtS4 = Hgm.init ([2, 4], [1, 3])

      fun checkArtinFamily (tag : string, h : Hgm.t, tVal : R.t, checkPrimes : int list, useWildWrapper : bool) : ArtinRep.t =
        let
          val r =
            case HE.identifyArtinRepOpt (h, tVal) of
              SOME rep => rep
            | NONE => Expect.fail (tag ^ ": identifyArtinRepOpt returned NONE")
          val () = List.app (fn pInt =>
            let
              val p = z pInt
              val efH = RP.fromIntPoly (Hgm.eulerFactor (h, tVal, p))
              val efA = valOf (AR.eulerFactorRatOpt (r, p))
            in
              Expect.eq (fn poly => RP.toString ("T", poly))
                (tag ^ " P_" ^ Int.toString pInt ^ "(T) matches ArtinRep", efH, fn () => efA)
            end) checkPrimes
          val lWild = if useWildWrapper then HE.lFunctionWithWildPrimes (h, tVal) else LE.fromArtinRep r
          val feq = LE.verifyFunctionalEquation (lWild, 28)
        in
          Expect.that (tag ^ " lFunctionWithWildPrimes feq ok (< -15 bits, got " ^
            Int.toString (#residualBits feq) ^ ")", #ok feq andalso #residualBits feq < ~15);
          r
        end

      val rArt1 = checkArtinFamily ("Artin C2 ([2],[1]) t=2", hArt1, R.fromInt 2, [3, 5, 7, 11, 13], true)
      val rArtS3 = checkArtinFamily ("Artin S3 ([3],[1,2]) t=1/2", hArtS3, q (1, 2), [5, 7, 11, 13, 17], true)
      val rArtD4 = checkArtinFamily ("Artin D4 ([4],[1,2]) t=1/2", hArtD4, q (1, 2), [5, 7, 11, 13, 17], false)
      val rArtC4 = checkArtinFamily ("Artin C4 ([4],[1,2]) t=2", hArtD4, R.fromInt 2, [5, 7, 11, 13, 17], true)
      val rArtS4 = checkArtinFamily ("Artin S4 ([2,4],[1,3]) t=27/256", hArtS4, q (27, 256), [5, 7, 11, 13, 17], false)

      (* 6E. eulerFactorTable including wild & tame primes *)
      val efTbl = HE.eulerFactorTable (hLegDual, R.fromInt 4, z 11)
      val wdS3_3 = HE.wildLocalData (hArtS3, q (1, 2), z 3)
    in
      Expect.eq Int.toString ("wildLocalData Legendre(4) p=2 condExp = 3 (24 = 2^3*3)", 3, fn () => #conductorExp wdLeg4_2);
      Expect.that ("wildLocalData Legendre(4) p=2 isWild and eulerFactor = 1",
        #isWild wdLeg4_2 andalso #eulerFactor wdLeg4_2 = RP.one);
      Expect.eq Int.toString ("wildLocalData Legendre(4) p=3 condExp = 1", 1, fn () => #conductorExp wdLeg4_3);
      Expect.that ("wildLocalData Legendre(4) p=3 tame eulerFactor = 1 + T",
        not (#isWild wdLeg4_3) andalso #eulerFactor wdLeg4_3 = ratPolyInts [1, 1]);
      Expect.eq Int.toString ("wildLocalData Legendre(2) p=2 condExp = 5 (32a1)", 5, fn () => #conductorExp wdLeg2_2);
      Expect.eq (fn p => RP.toString ("T", p)) ("wildLocalData ([3],[1,1])(24) p=2 eulerFactor = 1 + 2T^2",
        ratPolyInts [1, 0, 2], fn () => #eulerFactor wd311_24_2);

      Expect.eq Z.toString ("Artin C2 ([2],[1]) t=2 conductor = 8", z 8, fn () => AR.conductor rArt1);
      Expect.eq Z.toString ("Artin S3 ([3],[1,2]) t=1/2 conductor = 216", z 216, fn () => AR.conductor rArtS3);
      Expect.eq Int.toString ("Artin D4 ([4],[1,2]) t=1/2 degree = 2", 2, fn () => AR.degree rArtD4);
      Expect.eq Int.toString ("Artin C4 ([4],[1,2]) t=2 degree = 2", 2, fn () => AR.degree rArtC4);
      Expect.eq Int.toString ("Artin S4 ([2,4],[1,3]) t=27/256 degree = 3", 3, fn () => AR.degree rArtS4);
      Expect.eq Z.toString ("Artin S4 ([2,4],[1,3]) t=27/256 conductor = 229", z 229, fn () => AR.conductor rArtS4);
      Expect.eq Int.toString ("wildLocalData S3(1/2) p=3 condExp = 3", 3, fn () => #conductorExp wdS3_3);
      Expect.that ("wildLocalData S3(1/2) p=3 method = artin-ramification",
        #method wdS3_3 = "artin-ramification");

      Expect.eq Int.toString ("eulerFactorTable up to 11 has 5 primes", 5, fn () => List.length efTbl);
      Expect.eq (fn p => RP.toString ("T", p)) ("eulerFactorTable Legendre(4) p=2 = 1",
        RP.one, fn () => #2 (List.nth (efTbl, 0)));
      Expect.eq (fn p => RP.toString ("T", p)) ("eulerFactorTable Legendre(4) p=5 = 1 + 2T + 5T^2",
        ratPolyInts [1, 2, 5], fn () => #2 (List.nth (efTbl, 2)));
      Expect.eq (fn p => RP.toString ("T", p)) ("eulerFactorTable Legendre(4) p=11 = 1 - 4T + 11T^2",
        ratPolyInts [1, ~4, 11], fn () => #2 (List.nth (efTbl, 4)))
    end

  (* ====================================================================== *)
  (* 7. Boundary & Domain Error Guards                                      *)
  (* ====================================================================== *)

  fun testErrors () : unit =
    let
      val lz = LFun.riemannZeta ()
      val hLeg = Hgm.init ([1, 1], [2, 2])
    in
      expectErr ("symmetricPower m < 0 -> Domain", MathError.Domain, fn () => LE.symmetricPower (lz, ~1));
      expectErr ("exteriorPower m > deg -> Domain", MathError.Domain, fn () => LE.exteriorPower (lz, 2));
      expectErr ("twistByQuadratic disc = 0 -> Domain", MathError.Domain, fn () => LE.twistByQuadratic (lz, z 0));
      expectErr ("taylorExpansion order < 0 -> Domain", MathError.Domain, fn () => LE.taylorExpansion (lz, CB.fromInt 2, ~1, 48));
      expectErr ("verifyFunctionalEquation prec <= 0 -> Precision", MathError.Precision, fn () => LE.verifyFunctionalEquation (lz, 0));
      expectErr ("zerosUpTo tMax < 0 -> Domain", MathError.Domain, fn () => LE.zerosUpTo (lz, R.fromInt ~1, 48));
      expectErr ("fromModAbVar J_0(1) dim 0 -> Domain", MathError.Domain, fn () => LE.fromModAbVar (MV.jZero 1));
      expectErr ("HgmExt.tamePrimes t = 0 -> Domain", MathError.Domain, fn () => HE.tamePrimes (hLeg, R.zero));
      expectErr ("HgmExt.badPrimes t = 1 -> Domain", MathError.Domain, fn () => HE.badPrimes (hLeg, R.one));
      expectErr ("HgmExt.wildLocalData non-prime -> NotPrime", MathError.NotPrime, fn () => HE.wildLocalData (hLeg, R.fromInt 4, z 9));
      expectErr ("HgmExt.eulerFactorTable negative bound -> Domain", MathError.Domain, fn () => HE.eulerFactorTable (hLeg, R.fromInt 4, z ~1))
    end

  val tests =
    Test.describe "math/lfun/lfun_hgm_ext"
      [Test.it "from-artin-rep" testFromArtinRep,
       Test.it "from-ell-fun" testFromEllFun,
       Test.it "from-hilbert-and-bianchi" testHilbertAndBianchi,
       Test.it "from-alg-mf-and-mod-ab-var" testAlgMFAndModAbVar,
       Test.it "motivic-ops-and-zeros" testMotivicOperationsAndZeros,
       Test.it "hgm-ext" testHgmExt,
       Test.it "errors" testErrors]
end

structure LFunHgmExtTestMain =
  Main (struct val name = "math/lfun/lfun_hgm_ext" val tests = LFunHgmExtTest.tests end)
val () = LFunHgmExtTestMain.main ()
