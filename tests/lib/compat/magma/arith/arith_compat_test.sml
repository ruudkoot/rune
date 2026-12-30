(* libraries: test/unit rational math/algebra math/nt math/poly math/padic math/linalg math/realinf math/group math/nf math/funfield math/csa math/curve math/modform math/lfun compat/magma/arith *)
(* End-to-end acceptance suite exercising ALL 24 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/arith` across all 24 Pillar 7 chapters:
    1. MagmaAlgQuat       (H95)
    2. MagmaCrvCon        (H130)
    3. MagmaCrvEll        (H131)
    4. MagmaCrvEllFF      (H132)
    5. MagmaCrvEllQNF     (H133)
    6. MagmaCrvEllFun     (H134)
    7. MagmaCrvG1         (H135)
    8. MagmaCrvG3         (H136)
    9. MagmaCrvHyp        (H137)
   10. MagmaCrvMod        (H140)
   11. MagmaSmallModCrv   (H141)
   12. MagmaGrpPSL2       (H142)
   13. MagmaGrpPSL2Shim   (H143)
   14. MagmaModFrm        (H144)
   15. MagmaModSym        (H145)
   16. MagmaModBrdt       (H146)
   17. MagmaModSS         (H147)
   18. MagmaModAbVar      (H148)
   19. MagmaModFrmHil     (H149)
   20. MagmaModFrmBianchi (H150)
   21. MagmaModFrmAlg     (H151)
   22. MagmaRepLoc        (H152)
   23. MagmaHgm           (H138)
   24. MagmaLseries       (H139)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure ArithCompatTest =
struct
  structure Z = IntInf
  structure R = Rational
  structure CB = ComplexBall
  structure FF = FiniteField
  structure IP = IntPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure RM = RatMat

  fun z (n : int) : Z.int = Z.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)
  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun intMat (rows : int list list) : IM.t =
    IM.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun ratPolyFromInts (cs : int list) : R.t PolyCtx.poly =
    PolyCtx.normalize (#ring ratCtx) (Vector.fromList (List.map R.fromInt cs))

  fun ffPolyFromInts (ff : FF.field, cs : int list) : FF.elt PolyCtx.poly =
    PolyCtx.normalize (#ring (FF.fieldCtx ff)) (Vector.fromList (List.map (fn k => FF.ofInt (ff, z k)) cs))

  fun ratPolyConst (p : RP.t) : R.t =
    if RP.isZero p then R.zero else RP.coeff (p, 0)

  fun firstPrimeAbove (k : Nf.t, p : int) : Ideal.t =
    Ideal.fromPrime (k, hd (Ideal.primeDec (k, z p, NONE)))

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectZ (label : string, actual : Z.int, expected : Z.int) : unit =
    Expect.eq Z.toString (label, expected, fn () => actual)

  fun expectRat (label : string, actual : R.t, expected : R.t) : unit =
    Expect.eq R.toString (label, expected, fn () => actual)

  (* ---- 1-2. MagmaAlgQuat (H95) & MagmaCrvCon (H130) ---- *)

  fun testQuatAndConic () : unit =
    let
      (* H95: MagmaAlgQuat over Q, split M_2(Q), definite orders/classes/mass/theta, and CsAlg *)
      val b2 = MagmaAlgQuat.QuaternionAlgebra (R.fromInt ~1, R.fromInt ~1)
      val i = MagmaAlgQuat.IGen b2
      val j = MagmaAlgQuat.JGen b2
      val k = MagmaAlgQuat.KGen b2
      val () = expectZ ("Quat (-1,-1)_Q Discriminant = 2", MagmaAlgQuat.Discriminant b2, z 2)
      val () = Expect.that ("Quat (-1,-1)_Q IsDefinite", MagmaAlgQuat.IsDefinite b2)
      val () = Expect.that ("Quat (-1,-1)_Q not IsSplit", not (MagmaAlgQuat.IsSplit b2))
      val () = Expect.that ("Quat i*j = k", MagmaAlgQuat.Mul (b2, i, j) = k)
      val () = expectRat ("Quat Norm(1+i+j+k) = 4",
        MagmaAlgQuat.Norm (b2, MagmaAlgQuat.FromCoords (R.one, R.one, R.one, R.one)), R.fromInt 4)
      val oMax2 = MagmaAlgQuat.MaximalOrder b2
      val () = Expect.that ("Quat MaximalOrder IsMaximal & IsEichler",
        MagmaAlgQuat.IsMaximal oMax2 andalso MagmaAlgQuat.IsEichler oMax2)
      val () = expectInt ("Quat Hurwitz |O^*| = 24", MagmaAlgQuat.UnitGroupOrder oMax2, 24)
      val () = expectInt ("Quat Hurwitz ClassNumber = 1", MagmaAlgQuat.ClassNumber oMax2, 1)
      val () = expectRat ("Quat Hurwitz Mass = 1/12", MagmaAlgQuat.Mass oMax2, q (1, 12))
      val theta2 = MagmaAlgQuat.ThetaSeries (MagmaAlgQuat.IdealFromOrder oMax2, 3)
      val () = expectZ ("Quat Hurwitz theta[1] = 24", Vector.sub (theta2, 1), z 24)

      val b11 = MagmaAlgQuat.QuaternionAlgebraFromDisc ([z 11], true)
      val oMax11 = MagmaAlgQuat.MaximalOrder b11
      val () = expectInt ("Quat D=11 ClassNumber = 2", MagmaAlgQuat.ClassNumber oMax11, 2)
      val () = expectRat ("Quat D=11 Mass = 5/6", MagmaAlgQuat.Mass oMax11, q (5, 6))
      val classes11 = MagmaAlgQuat.LeftIdealClasses oMax11
      val () = expectInt ("Quat D=11 #LeftIdealClasses = 2", List.length classes11, 2)
      val (isIsoSelf, _) = MagmaAlgQuat.IsIsomorphic (hd classes11, hd classes11)
      val () = Expect.that ("Quat D=11 ideal isomorphic to itself", isIsoSelf)

      val bSplit = MagmaAlgQuat.QuaternionAlgebra (R.one, R.fromInt ~1)
      val (isMat, isoOpt) = MagmaAlgQuat.IsMatrixRing bSplit
      val () = Expect.that ("Quat (1,-1)_Q IsMatrixRing = true", isMat andalso Option.isSome isoOpt)
      val csa2 = MagmaAlgQuat.ToCsAlg b2
      val () = expectInt ("Quat ToCsAlg degree = 2", MagmaAlgQuat.CsAlgDegree csa2, 2)

      (* Function-field quaternion algebra over F_5(t) *)
      val f5 = FF.init (z 5, 1)
      val f5t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f5, "t")
      val tElt = RatFunField.uniFromPoly (f5t, ffPolyFromInts (f5, [0, 1]))
      val twoElt = RatFunField.uniFromPoly (f5t, ffPolyFromInts (f5, [2]))
      val qFun = MagmaAlgQuat.QuaternionAlgebraFunFF (f5t, FF.finiteFieldCtx f5, twoElt, tElt)
      val () = Expect.that ("Quat F_5(t) (2, t) not split", not (MagmaAlgQuat.IsSplitFun qFun))

      (* H130: MagmaCrvCon over Q and F_4 (char 2) *)
      val c3 = MagmaCrvCon.DiagonalConic (R.zero, R.one, R.one, R.fromInt ~3)
      val () = Expect.that ("Conic x^2+y^2-3z^2 nonsingular", MagmaCrvCon.IsNonsingular ratCtx c3)
      val () = Expect.that ("Conic x^2+y^2-3z^2 anisotropic over Q", not (MagmaCrvCon.HasRationalPoint c3))
      val bp3 = MagmaCrvCon.BadPrimes c3
      val () = Expect.that ("Conic x^2+y^2-3z^2 BadPrimes = [2, 3]",
        #finitePrimes bp3 = [z 2, z 3] andalso not (#atInfinity bp3))
      val c5 = MagmaCrvCon.DiagonalConic (R.zero, R.one, R.one, R.fromInt ~5)
      val () = Expect.that ("Conic x^2+y^2-5z^2 HasRationalPoint", MagmaCrvCon.HasRationalPoint c5)
      val pt5 = valOf (MagmaCrvCon.RationalPoint c5)
      val () = Expect.that ("Conic point lies on curve", MagmaCrvCon.IsOnConic ratCtx (c5, pt5))
      val par5 = MagmaCrvCon.Parametrization ratCtx (c5, pt5)
      val img5 = MagmaCrvCon.ApplyParametrization ratCtx (par5, (R.fromInt 2, R.fromInt 3))
      val (s', t') = MagmaCrvCon.InvertParametrization ratCtx (par5, img5)
      val () = Expect.that ("Conic parametrization roundtrip",
        MagmaCrvCon.IsOnConic ratCtx (c5, img5) andalso
        R.* (R.fromInt 2, t') = R.* (R.fromInt 3, s'))
      val leg5 = MagmaCrvCon.LegendrePolynomial ratCtx c5
      val () = expectRat ("Conic Legendre a = 1", #a leg5, R.one)
      val f4 = FF.init (z 2, 2)
      val w4 = FF.gen f4
      val o4 = FF.one f4
      val cF4 = MagmaCrvCon.Conic (o4, w4, o4, o4, w4, o4)
      val ptF4 = MagmaCrvCon.RationalPointFF (f4, cF4)
      val () = Expect.that ("Conic char-2 F_4 point on conic", MagmaCrvCon.IsOnConic (FF.fieldCtx f4) (cF4, ptF4))
    in
      ()
    end

  (* ---- 3-8. Elliptic Curves & Genus 1-3 Curves (H131-H136) ---- *)

  fun testEllAndGenus1To3 () : unit =
    let
      (* H131: MagmaCrvEll *)
      val w37 = MagmaCrvEll.EllipticCurve (R.zero, R.zero, R.one, R.fromInt ~1, R.zero)
      val p0 = Ell.Affine (R.zero, R.zero)
      val () = Expect.that ("CrvEll (0,0) on 37a1", MagmaCrvEll.IsOnCurve ratCtx (w37, p0))
      val p2 = MagmaCrvEll.Add ratCtx (w37, p0, p0)
      val p2Mul = MagmaCrvEll.ScalarMul ratCtx (w37, p0, z 2)
      val () = Expect.that ("CrvEll [2]P = P + P", p2 = p2Mul)
      val inv37 = MagmaCrvEll.Invariants ratCtx w37
      val () = expectRat ("CrvEll 37a1 disc = 37", #disc inv37, R.fromInt 37)
      val psi3 = MagmaCrvEll.DivisionPolynomial ratCtx (w37, 3)
      val () = Expect.that ("CrvEll psi_3 non-empty", Vector.length psi3 > 0)

      (* H132: MagmaCrvEllFF (SEA, Satoh char-2 & char-3, AbelianGroup, IsogenyGraph) *)
      val f25 = FF.init (z 2, 5)
      val w25 = MagmaCrvEll.EllipticCurve (FF.one f25, FF.zero f25, FF.zero f25, FF.zero f25, FF.gen f25)
      val satoh25 = MagmaCrvEllFF.SatohOrder (f25, w25)
      val () = expectZ ("CrvEllFF Satoh F_{2^5} order = 32", #order satoh25, z 32)
      val grp25 = MagmaCrvEllFF.AbelianGroupStructure (f25, w25)
      val () = Expect.that ("CrvEllFF AbelianGroupStructure F_{2^5} = [32]",
        AbelianGroup.invariants (#group grp25) = [z 32])
      val f17 = FF.init (z 17, 1)
      val w17 = MagmaCrvEll.ShortWeierstrass (FF.zero f17, FF.ofInt (f17, z ~1), FF.zero f17)
      val e17 = MagmaCrvEllFF.EllipticCurve (f17, w17)
      val () = expectZ ("CrvEllFF SEA y^2=x^3-x / F_17 = 16", MagmaCrvEllFF.SEA (NONE, e17), z 16)
      val iso17 = MagmaCrvEllFF.IsogenyGraph (f17, w17, 2, 16)
      val () = Expect.that ("CrvEllFF 2-isogeny graph non-empty", Vector.length (#jInvariants iso17) >= 2)

      (* H133: MagmaCrvEllQNF (11a1, 37a1, 960d1 2/4/8-descent + CT, 27a1 3-descent, y^2=x^3-2 integral pts, Cremona DB) *)
      val e11 = MagmaCrvEllQNF.EllipticCurveQ {
        model = MagmaCrvEll.EllipticCurve (R.zero, R.fromInt ~1, R.one, R.fromInt ~10, R.fromInt ~20),
        prec = 64
      }
      val () = expectZ ("CrvEllQNF 11a1 conductor = 11", #conductor (MagmaCrvEllQNF.ConductorInformation e11), z 11)
      val () = expectZ ("CrvEllQNF 11a1 |E(Q)_tors| = 5",
        AbelianGroup.order (#group (MagmaCrvEllQNF.TorsionSubgroup e11)), z 5)
      val () = expectZ ("CrvEllQNF 11a1 a_2 = -2", MagmaCrvEllQNF.TraceOfFrobenius (e11, z 2), z ~2)
      val ref11 = MagmaCrvEllQNF.CremonaReference (NONE, e11)
      val () = Expect.that ("CrvEllQNF CremonaReference = 11a1",
        case ref11 of SOME (ent, _) => #name ent = "11a1" | NONE => false)
      val parsed = MagmaCrvEllQNF.ParseCremonaLabel "37a1"
      val () = Expect.eq (fn s => s) ("CrvEllQNF FormatCremonaLabel", "37a1",
        fn () => MagmaCrvEllQNF.FormatCremonaLabel parsed)

      val e960 = MagmaCrvEllQNF.EllipticCurveQ {
        model = MagmaCrvEll.EllipticCurve (R.zero, R.fromInt ~1, R.zero, R.fromInt ~900, R.fromInt ~10098),
        prec = 64
      }
      val () = Expect.that ("CrvEllQNF 960d1 TwoIsogenyDescent succeeds",
        Option.isSome (MagmaCrvEllQNF.TwoIsogenyDescent e960))
      val ct960 = MagmaCrvEllQNF.CasselsTateMatrix e960
      val () = expectInt ("CrvEllQNF 960d1 CasselsTate sha2LowerDim = 2", #sha2LowerDim ct960, 2)
      val d4_960 = MagmaCrvEllQNF.FourDescent e960
      val () = expectInt ("CrvEllQNF 960d1 FourDescent rankUpper = 0", #rankUpper d4_960, 0)
      val d8_960 = MagmaCrvEllQNF.EightDescent (MathBudget.default, e960)
      val () = Expect.that ("CrvEllQNF 960d1 EightDescent decided rank 0",
        case d8_960 of MathError.Decided r => #rankUpper r = 0 | MathError.Undetermined _ => false)

      val em2 = MagmaCrvEllQNF.EllipticCurveQ {
        model = MagmaCrvEll.ShortWeierstrass (R.zero, R.zero, R.fromInt ~2),
        prec = 64
      }
      val d3_m2 = MagmaCrvEllQNF.ThreeDescent em2
      val () = Expect.that ("CrvEllQNF y^2=x^3-2 ThreeDescent rankUpper >= 1", #rankUpper d3_m2 >= 1)
      val ip_m2 = MagmaCrvEllQNF.IntegralPoints (MathBudget.default, em2,
        SOME [Ell.Affine (R.fromInt 3, R.fromInt 5)])
      val () = Expect.that ("CrvEllQNF y^2=x^3-2 IntegralPoints = {(3, +-5)}",
        case ip_m2 of
          MathError.Decided res => List.length (#points res) = 2
        | MathError.Undetermined _ => false)

      (* H134: MagmaCrvEllFun over F_5(t) *)
      val f5 = FF.init (z 5, 1)
      val f5t = RatFunField.createUniFiniteField (FF.finiteFieldCtx f5, "t")
      fun f5P cs = RatFunField.uniFromPoly (f5t, ffPolyFromInts (f5, cs))
      val z5 = RatFunField.uniZero f5t
      val eFun5 = MagmaCrvEllFun.EllipticCurveFF (f5, f5t,
        MagmaCrvEll.ShortWeierstrass (z5, f5P [0, 1], f5P [0, 0, 1]))
      val ptFun5 = Ell.Affine (z5, f5P [0, 1])
      val () = Expect.that ("CrvEllFun P=(0,t) on curve", MagmaCrvEllFun.IsOnCurve (eFun5, ptFun5))
      val () = expectRat ("CrvEllFun Shioda height(P) = 1/6", MagmaCrvEllFun.Height (eFun5, ptFun5), q (1, 6))
      val lfFun5 = MagmaCrvEllFun.LFunction eFun5
      val () = expectInt ("CrvEllFun L(E/F_5(t)) analyticRank = 1", #analyticRank lfFun5, 1)
      val () = Expect.that ("CrvEllFun functionalEqOk", #functionalEqOk lfFun5)

      (* H135: MagmaCrvG1 (degrees 2, 3, 4, 5 + Minimise + Reduce) *)
      val m2_17 = MagmaCrvG1.GenusOneModelDeg2 (R.one, R.zero, R.zero, R.zero, R.fromInt ~17)
      val () = expectInt ("CrvG1 deg2 degree = 2", MagmaCrvG1.Degree m2_17, 2)
      val inv17 = MagmaCrvG1.cInvariantsQ m2_17
      val () = expectRat ("CrvG1 y^2=x^4-17 c4 = -3264", #c4 inv17, R.fromInt ~3264)
      val m3Selmer = MagmaCrvG1.GenusOneModelDeg3 {
        a = R.fromInt 3, b = R.fromInt 4, c = R.fromInt 5,
        a2 = R.zero, a3 = R.zero, b1 = R.zero, b3 = R.zero, c1 = R.zero, c2 = R.zero, m = R.zero
      }
      val invSel = MagmaCrvG1.cInvariantsQ m3Selmer
      val () = expectRat ("CrvG1 Selmer cubic c4 = 0", #c4 invSel, R.zero)
      val wEll = MagmaCrvEll.ShortWeierstrass (R.zero, R.fromInt ~5, R.fromInt 7)
      val m5Ell = MagmaCrvG1.GenusOneModelFromEllipticCurve ratCtx (5, wEll)
      val () = expectInt ("CrvG1 deg5 degree = 5", MagmaCrvG1.Degree m5Ell, 5)
      val inv5 = MagmaCrvG1.cInvariantsQ m5Ell
      val eInvs = MagmaCrvEll.Invariants ratCtx wEll
      val () = expectRat ("CrvG1 deg5 c4 matches Ell", #c4 inv5, #c4 eInvs)
      val red2 = MagmaCrvG1.MinimiseAndReduce m2_17
      val () = expectRat ("CrvG1 MinimiseAndReduce preserves j", #j (#invariants red2), #j inv17)

      (* H136: MagmaCrvG3 (Klein & Fermat quartics, Dixmier-Ohno, bitangents, automorphisms) *)
      val qKlein = MagmaCrvG3.KleinQuartic ratCtx
      val qFermat = MagmaCrvG3.FermatQuartic ratCtx
      val () = Expect.that ("CrvG3 Klein nonsingular", MagmaCrvG3.IsNonsingular ratCtx qKlein)
      val () = expectRat ("CrvG3 |Disc(Klein)| = 7^7", R.abs (MagmaCrvG3.DiscriminantQ qKlein), R.fromInt 823543)
      val doKlein = MagmaCrvG3.DixmierOhnoInvariantsQ qKlein
      val doFermat = MagmaCrvG3.DixmierOhnoInvariantsQ qFermat
      val () = Expect.that ("CrvG3 Klein <> Fermat geometrically",
        not (MagmaCrvG3.DixmierOhnoInvariantsEqual ratCtx (doKlein, doFermat)))
      val () = Expect.that ("CrvG3 Klein bitangent x+y+z=0",
        MagmaCrvG3.IsBitangent ratCtx (qKlein, (R.one, R.one, R.one)))
      val autFermat = MagmaCrvG3.AutomorphismGroupQ qFermat
      val () = expectInt ("CrvG3 |Aut_Q(Fermat)| = 24", #order autFermat, 24)
      val () = expectZ ("CrvG3 PermGroup |Aut_Q(Fermat)| = 24", PermGroup.order (#permGroup autFermat), z 24)
    in
      ()
    end

  (* ---- 9-13. Hyperelliptic, Modular & Shimura Curves & PSL2 (H137, H140-H143) ---- *)

  fun testHypModAndShimura () : unit =
    let
      (* H137: MagmaCrvHyp (Cantor, Igusa-Clebsch, 2-Selmer, Chabauty0, Kummer, Richelot) *)
      val c0 = MagmaCrvHyp.HyperellipticCurve (ratPolyFromInts [0, ~1, 0, 0, 0, 1], Vector.fromList [])
      val () = expectInt ("CrvHyp y^2=x^5-x Genus = 2", MagmaCrvHyp.Genus c0, 2)
      val ic0 = MagmaCrvHyp.IgusaClebschInvariants c0
      val () = Expect.that ("CrvHyp y^2=x^5-x I10 <> 0", not (R.isZero (#i10 ic0)))
      val sel0 = MagmaCrvHyp.TwoSelmerGroup c0
      val () = expectInt ("CrvHyp y^2=x^5-x TwoSelmer rankUpper = 0", #rankUpper sel0, 0)
      val chab0 = MagmaCrvHyp.Chabauty0 c0
      val () = Expect.that ("CrvHyp y^2=x^5-x Chabauty0 proven 4 points",
        #proven chab0 andalso List.length (#points chab0) = 4)

      val g1 = RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 0, z 1]))
      val g2 = RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 1, z 0, z 1]))
      val g3 = RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 5, z 2, z 1]))
      val fRich = RP.mul (RP.mul (g1, g2), g3)
      val cRich = MagmaCrvHyp.HyperellipticCurve (RP.toCoeffs fRich, Vector.fromList [])
      val rich = MagmaCrvHyp.RichelotIsogenousSurfaces (cRich, (g1, g2, g3))
      val ptRich = MagmaCrvHyp.DivisorFromPoint ratCtx (cRich, Hyperell.Affine (R.one, R.fromInt 4))
      val backRich = #dualMapDivisor rich (#mapDivisor rich ptRich)
      val twiceRich = MagmaCrvHyp.DivisorMul ratCtx (cRich, ptRich, z 2)
      val () = Expect.that ("CrvHyp Richelot dual(phi(D)) = [2]D",
        MagmaCrvHyp.DivisorEqual ratCtx (backRich, twiceRich))
      val ksRich = MagmaCrvHyp.KummerSurface (64, cRich)
      val kPt = MagmaCrvHyp.ToKummer (cRich, ptRich)
      val () = Expect.that ("CrvHyp ToKummer lies on Kummer quartic", MagmaCrvHyp.IsOnKummer (ksRich, kPt))

      (* H140: MagmaCrvMod & H141: MagmaSmallModCrv *)
      val phi2 = MagmaCrvMod.ClassicalModularPolynomial 2
      val () = expectInt ("CrvMod Phi_2 degX = 3", #degX phi2, 3)
      val () = expectInt ("CrvMod X0Genus(11) = 1", MagmaCrvMod.X0Genus 11, 1)
      val () = expectInt ("CrvMod X0Genus(23) = 2", MagmaCrvMod.X0Genus 23, 2)
      val () = Expect.that ("SmallModCrv SupportedLevels non-empty",
        List.length MagmaSmallModCrv.SupportedLevels >= 20)
      val x0_2 = MagmaSmallModCrv.SmallModularCurve (NONE, 2)
      val j2a = valOf (MagmaSmallModCrv.jInvariant (x0_2, R.fromInt 16))
      val w2t = valOf (MagmaSmallModCrv.AtkinLehnerInvolution (x0_2, 2, R.fromInt 16))
      val j2b = valOf (MagmaSmallModCrv.jInvariant (x0_2, w2t))
      val () = Expect.that ("CrvMod Phi_2(j(16), j(w_2(16))) = 0",
        R.isZero (MagmaCrvMod.EvaluateModularPolynomialQ (phi2, j2a, j2b)))
      val x0_11 = MagmaSmallModCrv.SmallModularCurve (NONE, 11)
      val () = expectInt ("SmallModCrv X_0(11) genus = 1", #genus x0_11, 1)

      (* H142: MagmaGrpPSL2 *)
      val g11 = MagmaGrpPSL2.Gamma0 11
      val () = expectInt ("GrpPSL2 Gamma0(11) Index = 12", MagmaGrpPSL2.Index g11, 12)
      val () = expectInt ("GrpPSL2 Gamma0(11) Genus = 1", MagmaGrpPSL2.Genus g11, 1)
      val () = expectInt ("GrpPSL2 Gamma0(11) NumberOfCusps = 2", MagmaGrpPSL2.NumberOfCusps g11, 2)
      val m11 : MagmaGrpPSL2.mat = {u00 = z 1, u01 = z 1, u10 = z 11, u11 = z 12}
      val () = Expect.that ("GrpPSL2 Gamma0(11) Contains [1,1;11,12]", MagmaGrpPSL2.Contains (g11, m11))
      val w11 = MagmaGrpPSL2.FindWord (g11, m11)
      val m11Back = MagmaGrpPSL2.EvaluateWord (g11, w11)
      val () = Expect.that ("GrpPSL2 FindWord roundtrip mod +/-I",
        (#u00 m11Back = #u00 m11 andalso #u10 m11Back = #u10 m11) orelse
        (#u00 m11Back = Z.~ (#u00 m11) andalso #u10 m11Back = Z.~ (#u10 m11)))

      (* H143: MagmaGrpPSL2Shim *)
      val sc6 = MagmaGrpPSL2Shim.ShimuraCurve (z 6, z 1)
      val () = expectInt ("GrpPSL2Shim X_0^6(1) Genus = 0", MagmaGrpPSL2Shim.Genus sc6, 0)
      val () = expectRat ("GrpPSL2Shim X_0^6(1) Area/pi = 2/3",
        MagmaGrpPSL2Shim.ArithmeticVolumeOverPi sc6, q (2, 3))
      val fd6 = MagmaGrpPSL2Shim.FundamentalDomain (64, sc6)
      val () = Expect.that ("GrpPSL2Shim X_0^6(1) Gauss-Bonnet areaCertified", #areaCertified fd6)
      val pres6 = MagmaGrpPSL2Shim.Group fd6
      val () = Expect.that ("GrpPSL2Shim FpGroup generators > 0", FpGroup.numGenerators pres6 > 0)
    in
      ()
    end

  (* ---- 14-18. Modular Forms, Symbols, Brandt, ModSS, ModAbVar (H144-H148) ---- *)

  fun testModFormsAndAbVar () : unit =
    let
      (* H144: MagmaModFrm (Delta, newform 11a1, HalfIntegralWeightForms, KohnenPlusSpace, ShimuraLift) *)
      val delta = MagmaModFrm.Delta ()
      val () = expectRat ("ModFrm Delta tau(2) = -24",
        ratPolyConst (MagmaModFrm.Coefficient (delta, 2)), R.fromInt ~24)
      val g11 = ZnStar.init (z 11)
      val triv11 = ZnStar.conreyChar (g11, z 1)
      val sp11 = MagmaModFrm.ModularForms ({level = 11, weight = R.fromInt 2, nebentypus = (g11, triv11)}, ModForm.NewCuspidal)
      val f11 = hd (MagmaModFrm.Newforms sp11)
      val () = expectRat ("ModFrm 11a1 a_2 = -2",
        ratPolyConst (MagmaModFrm.Coefficient (f11, 2)), R.fromInt ~2)
      val th = MagmaModFrm.JacobiTheta ()
      val () = expectRat ("ModFrm JacobiTheta a_4 = 2",
        ratPolyConst (MagmaModFrm.Coefficient (th, 4)), R.fromInt 2)
      val h52 = MagmaModFrm.CohenEisenstein 5
      val () = expectRat ("ModFrm CohenEisenstein H_{5/2} a_0 = 1/120",
        ratPolyConst (MagmaModFrm.Coefficient (h52, 0)), q (1, 120))
      val () = expectInt ("ModFrm KohnenPlusDimension S^+_{13/2}(4) = 1",
        MagmaModFrm.KohnenPlusDimension {level4N = 4, twoWeight = 13, cuspidal = true}, 1)

      (* H145: MagmaModSym (ModularSymbols, Decomposition, Pollack-Stevens distribution, WindingElement, ModularDegree) *)
      val ms11 = MagmaModSym.ModularSymbols {level = 11, weight = 2, sign = 1}
      val () = expectInt ("ModSym M_2(11)^+ Level = 11", MagmaModSym.Level ms11, 11)
      val cusps11 = MagmaModSym.CuspidalSubspace ms11
      val decomp11 = MagmaModSym.Decomposition (ms11, SOME cusps11, NONE)
      val () = expectInt ("ModSym S_2(11)^+ 1 newform factor", List.length decomp11, 1)
      val wind11 = MagmaModSym.WindingElement (ms11, SOME cusps11)
      val () = expectZ ("ModSym S_2(11)^+ winding cuspidalOrder = 5", #cuspidalOrder wind11, z 5)
      val d0 = MagmaModSym.DistributionFromMoments {
        prime = z 5, weight = 2, prec = 3, moments = Vector.fromList [z 1, z 2, z 3]
      }
      val d2 = MagmaModSym.DistributionAdd (d0, d0)
      val () = expectZ ("ModSym DistributionAdd mu_0 = 2", Vector.sub (MagmaModSym.DistributionMoments d2, 0), z 2)
      val ms11_0 = MagmaModSym.ModularSymbols {level = 11, weight = 2, sign = 0}
      val cusps11_0 = MagmaModSym.CuspidalSubspace ms11_0
      val pair11 = MagmaModSym.IntersectionPairing (ms11_0, NONE)
      val () = expectZ ("ModSym 11a1 IntersectionPairing unimodular det = 1", IM.det pair11, z 1)
      val () = expectZ ("ModSym 11a1 ModularDegree = 1", MagmaModSym.ModularDegree (ms11_0, cusps11_0), z 1)

      (* H146: MagmaModBrdt (BrandtModule(11, 1), BrandtMatrix, EichlerTrace) *)
      val bm11 = MagmaModBrdt.BrandtModule {disc = z 11, level = z 1, weight = 2}
      val () = expectInt ("ModBrdt B(11,1) Dimension = 2", MagmaModBrdt.Dimension bm11, 2)
      val b2_11 = MagmaModBrdt.BrandtMatrix (bm11, 2)
      val () = expectRat ("ModBrdt B(11,1) tr(B(2)) matches EichlerTrace",
        R.fromIntInf (IM.trace b2_11), MagmaModBrdt.EichlerTrace (bm11, 2))
      val cusp11 = MagmaModBrdt.CuspidalSubspace bm11
      val t2Cusp11 = MagmaModBrdt.RestrictHeckeOperator (bm11, cusp11, 2)
      val () = expectRat ("ModBrdt B(11,1) cuspidal a_2 = -2", RM.sub (t2Cusp11, 0, 0), R.fromInt ~2)

      (* H147: MagmaModSS (SupersingularModule(11), mass, Hecke, ComponentGroup) *)
      val ss11 = MagmaModSS.SupersingularModule (z 11)
      val () = expectInt ("ModSS(11) Dimension = 2", MagmaModSS.Dimension ss11, 2)
      val () = expectRat ("ModSS(11) EichlerDeuringMass = 5/12", MagmaModSS.EichlerDeuringMass ss11, q (5, 12))
      val cg11 = MagmaModSS.ComponentGroup (ss11, NONE)
      val () = expectZ ("ModSS(11) Tamagawa c_11 = 5", #tamagawa cg11, z 5)
      val t2SS = MagmaModSS.HeckeOperator (ss11, 2)
      val () = Expect.eq (fn poly => IP.toString ("x", poly))
        ("ModSS(11) charpoly(T_2) = BrandtMod B(2)", IM.charPoly b2_11, fn () => IM.charPoly t2SS)

      (* H148: MagmaModAbVar (JZero(11) and JZero(37)) *)
      val j11 = MagmaModAbVar.JZero 11
      val () = expectInt ("ModAbVar J_0(11) Dimension = 1", MagmaModAbVar.Dimension j11, 1)
      val () = Expect.that ("ModAbVar J_0(11) IsSimple", MagmaModAbVar.IsSimple j11)
      val () = expectZ ("ModAbVar J_0(11) TorsionLowerBound = 5", MagmaModAbVar.TorsionLowerBound j11, z 5)
      val () = expectZ ("ModAbVar J_0(11) TorsionMultiple = 5", MagmaModAbVar.TorsionMultiple (j11, 29), z 5)
      val () = expectZ ("ModAbVar J_0(11) ModularDegree = 1", MagmaModAbVar.ModularDegree j11, z 1)
      val j37 = MagmaModAbVar.JZero 37
      val () = expectInt ("ModAbVar J_0(37) Dimension = 2", MagmaModAbVar.Dimension j37, 2)
      val () = expectInt ("ModAbVar J_0(37) 2 simple factors", List.length (MagmaModAbVar.Decomposition j37), 2)
    in
      ()
    end

  (* ---- 19-24. Hilbert, Bianchi, Algebraic MF, Local Rep, HGM, L-Series (H149-H152, H138-H139) ---- *)

  fun testHigherMFAndLFun () : unit =
    let
      val bud = MathBudget.default

      (* H149: MagmaModFrmHil over Q(sqrt(5)) level (1) *)
      val f5 = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val spHil1 = MagmaModFrmHil.HilbertCuspForms {
        field = f5, level = Ideal.fromInt (f5, z 1), weight = [2, 2], budget = bud
      }
      val () = expectInt ("ModFrmHil Q(sqrt(5)) level (1) LeftIdealClassCount = 1",
        MagmaModFrmHil.LeftIdealClassCount spHil1, 1)
      val () = expectInt ("ModFrmHil Q(sqrt(5)) level (1) CuspidalDimension = 0",
        MagmaModFrmHil.CuspidalDimension spHil1, 0)
      val () = expectRat ("ModFrmHil Q(sqrt(5)) level (1) Mass = 1/60",
        MagmaModFrmHil.Mass spHil1, q (1, 60))

      (* H150: MagmaModFrmBianchi over Q(sqrt(-7)) norm 28 (14a1 base change) *)
      val k7 = Nf.init {poly = QuadField.poly (z ~7), prec = 64, partialMaxOrder = false}
      val p7_7 = firstPrimeAbove (k7, 7)
      val p7_3 = firstPrimeAbove (k7, 3)
      val p7_28 = Ideal.mul (k7, Ideal.fromInt (k7, z 2), p7_7)
      val spBi = MagmaModFrmBianchi.BianchiCuspFormsFromField {
        field = k7, level = p7_28, weight = 2, budget = bud
      }
      val () = expectInt ("ModFrmBianchi D=-7 norm 28 Dimension = 1", MagmaModFrmBianchi.Dimension spBi, 1)
      val nfBi = hd (MagmaModFrmBianchi.NewformDecomposition (spBi, [p7_3]))
      val () = expectRat ("ModFrmBianchi D=-7 norm 28 a_p9 = -2 (14a1 BC)",
        valOf (#eigenvalue nfBi p7_3), R.fromInt ~2)

      (* H151: MagmaModFrmAlg (V2.29) disc 23 binary lattice & Gross ternary disc 11 *)
      val g23 = intMat [[2, 1], [1, 12]]
      val spAlg23 =
        case MagmaModFrmAlg.OrthogonalModularForms {gram = g23, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => Expect.fail "AlgMF disc 23 should be decided"
      val () = expectInt ("ModFrmAlg disc 23 GenusSize = 2", MagmaModFrmAlg.GenusSize spAlg23, 2)
      val () = expectRat ("ModFrmAlg disc 23 Mass = 3/4", MagmaModFrmAlg.Mass spAlg23, q (3, 4))
      val t23_2 = MagmaModFrmAlg.HeckeOperator (spAlg23, z 2)
      val () = Expect.that ("ModFrmAlg disc 23 T_2 IsSelfAdjoint", MagmaModFrmAlg.IsSelfAdjoint (spAlg23, t23_2))
      val eig23 = hd (MagmaModFrmAlg.Decomposition (spAlg23, [z 2]))
      val () = expectRat ("ModFrmAlg disc 23 a_2 = -1", valOf (#eigenvalue eig23 (z 2)), R.fromInt ~1)

      (* H152: MagmaRepLoc (11a1 at p = 11 Steinberg and p = 2 unramified PS) *)
      val g11 = ZnStar.init (z 11)
      val triv11 = ZnStar.conreyChar (g11, z 1)
      val sp11 = MagmaModFrm.ModularForms ({level = 11, weight = R.fromInt 2, nebentypus = (g11, triv11)}, ModForm.NewCuspidal)
      val f11 = hd (MagmaModFrm.Newforms sp11)
      val pi11_11 = MagmaRepLoc.LocalComponentFromModForm (sp11, f11, z 11)
      val () = Expect.that ("RepLoc 11a1 p=11 IsSteinberg", MagmaRepLoc.IsSteinberg pi11_11)
      val () = expectInt ("RepLoc 11a1 p=11 Conductor = 1", MagmaRepLoc.Conductor pi11_11, 1)
      val () = Expect.that ("RepLoc 11a1 p=11 HasNonzeroMonodromy", MagmaRepLoc.HasNonzeroMonodromy pi11_11)
      val wd11 = valOf (MagmaRepLoc.WeilDeligneRepresentation pi11_11)
      val () = expectInt ("RepLoc 11a1 p=11 WeilDeligne artinConductor = 1", LocalGalRep.artinConductor wd11, 1)
      val pi11_2 = MagmaRepLoc.LocalComponentFromModForm (sp11, f11, z 2)
      val () = Expect.that ("RepLoc 11a1 p=2 IsUnramified & IsPrincipalSeries",
        MagmaRepLoc.IsUnramified pi11_2 andalso MagmaRepLoc.IsPrincipalSeries pi11_2)

      (* H138: MagmaHgm (wild primes, elliptic curve ID, Artin rep ID, LSeries feq) *)
      val hLegDual = MagmaHgm.HypergeometricData ([1, 1], [2, 2])
      val () = Expect.that ("Hgm WildPrimes([1,1],[2,2]) = [2]", MagmaHgm.WildPrimes hLegDual = [z 2])
      val () = Expect.that ("Hgm TamePrimes(t=4) = [3]", MagmaHgm.TamePrimes (hLegDual, R.fromInt 4) = [z 3])
      val eLeg = valOf (MagmaHgm.EllipticCurve (hLegDual, R.fromInt 4))
      val () = expectZ ("Hgm EllipticCurve a_5 matches TraceOfFrobenius",
        MagmaCrvEllQNF.TraceOfFrobenius (eLeg, z 5), MagmaHgm.TraceOfFrobenius (hLegDual, R.fromInt 4, z 5))
      val hArt1 = MagmaHgm.HypergeometricData ([2], [1])
      val () = Expect.that ("Hgm ArtinRepresentation([2],[1], t=2) succeeds",
        Option.isSome (MagmaHgm.ArtinRepresentation (hArt1, R.fromInt 2)))
      val lHgm = MagmaHgm.LSeries (hLegDual, R.fromInt 4)
      val feqHgm = MagmaLseries.CheckFunctionalEquation (lHgm, 48)
      val () = Expect.that ("Hgm LSeries feq ok", #ok feqHgm)

      (* H139: MagmaLseries (RiemannZeta, LSeriesEllipticCurve, LSeriesModAbVar, SymmetricPower, TensorProduct, LTaylor, AnalyticRank, Zeros) *)
      val lZeta = MagmaLseries.RiemannZeta ()
      val feqZeta = MagmaLseries.CheckFunctionalEquation (lZeta, 48)
      val () = Expect.that ("Lseries RiemannZeta feq ok", #ok feqZeta)
      val zsZeta = MagmaLseries.Zeros (lZeta, R.fromInt 15, 48)
      val () = expectInt ("Lseries RiemannZeta 1 zero in [0, 15]", List.length zsZeta, 1)

      val e11 = MagmaCrvEllQNF.EllipticCurveQ {
        model = MagmaCrvEll.EllipticCurve (R.zero, R.fromInt ~1, R.one, R.fromInt ~10, R.fromInt ~20),
        prec = 64
      }
      val l11 = MagmaLseries.LSeriesEllipticCurve e11
      val () = expectInt ("Lseries 11a1 AnalyticRank = 0", MagmaLseries.AnalyticRank (l11, 48), 0)
      val l11Sym2 = MagmaLseries.SymmetricPower (l11, 2)
      val feqSym2 = MagmaLseries.CheckFunctionalEquation (l11Sym2, 40)
      val () = Expect.that ("Lseries Sym^2(11a1) feq ok", #ok feqSym2)
      val l11Tw = MagmaLseries.TwistByQuadratic (l11, z ~4)
      val feqTw = MagmaLseries.CheckFunctionalEquation (l11Tw, 40)
      val () = Expect.that ("Lseries TwistByQuadratic(11a1, -4) feq ok", #ok feqTw)
      val lJ11 = MagmaLseries.LSeriesModAbVar (MagmaModAbVar.JZero 11)
      val feqJ11 = MagmaLseries.CheckFunctionalEquation (lJ11, 48)
      val () = Expect.that ("Lseries LSeriesModAbVar(J_0(11)) feq ok", #ok feqJ11)

      val e37 = MagmaCrvEllQNF.EllipticCurveQ {
        model = MagmaCrvEll.EllipticCurve (R.zero, R.zero, R.one, R.fromInt ~1, R.zero),
        prec = 64
      }
      val l37 = MagmaLseries.LSeriesEllipticCurve e37
      val () = expectInt ("Lseries 37a1 AnalyticRank = 1", MagmaLseries.AnalyticRank (l37, 48), 1)
      val tay37 = MagmaLseries.LTaylor (l37, CB.one, 1, 48)
      val () = Expect.that ("Lseries 37a1 LTaylor[0] = 0 and LTaylor[1] <> 0",
        CB.containsZero (List.nth (tay37, 0)) andalso not (CB.containsZero (List.nth (tay37, 1))))
      val lead37 = MagmaLseries.LeadingCoefficient (l37, 48)
      val () = Expect.that ("Lseries 37a1 LeadingCoefficient <> 0", not (CB.containsZero lead37))
    in
      ()
    end

  val tests =
    Test.describe "compat/magma/arith"
      [Test.it "quat-conic-H95-H130" testQuatAndConic,
       Test.it "ell-genus1-3-H131-H136" testEllAndGenus1To3,
       Test.it "hyp-mod-shimura-H137-H140-H143" testHypModAndShimura,
       Test.it "modform-sym-brandt-ss-abvar-H144-H148" testModFormsAndAbVar,
       Test.it "higher-mf-reploc-hgm-lseries-H138-H139-H149-H152" testHigherMFAndLFun]
end

structure ArithCompatTestMain =
  Main (struct val name = "compat/magma/arith" val tests = ArithCompatTest.tests end)
val () = ArithCompatTestMain.main ()
